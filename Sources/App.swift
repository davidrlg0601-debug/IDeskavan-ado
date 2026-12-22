import UIKit
import GameController

extension Notification.Name {
    static let wallpaperChanged = Notification.Name("wallpaperChanged")
    static let displayChanged = Notification.Name("displayChanged")
    static let filesChanged = Notification.Name("filesChanged")
    static let refocusKeys = Notification.Name("refocusKeys")
    static let prefsChanged = Notification.Name("prefsChanged")
    static let remoteChanged = Notification.Name("remoteChanged")
}

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FileStore.prepare(); Input.start()
        // iPhone sempre ligado: o ecrã não bloqueia sozinho e o sistema não cai
        UIApplication.shared.isIdleTimerDisabled = Prefs.keepAwake
        let nc = NotificationCenter.default
        nc.addObserver(forName: .prefsChanged, object: nil, queue: .main) { _ in UIApplication.shared.isIdleTimerDisabled = Prefs.keepAwake }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in UIApplication.shared.isIdleTimerDisabled = Prefs.keepAwake }
        if UserDefaults.standard.bool(forKey: "rauto") { RemoteLink.shared.connect() }
        return true
    }
}

final class PhoneSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ s: UIScene, willConnectTo: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = s as? UIWindowScene else { return }
        window = UIWindow(windowScene: ws)
        window?.rootViewController = PhoneViewController()
        window?.makeKeyAndVisible()
    }
}

/// Ecrã externo (HDMI ou AirPlay): caixa preta que contém o desktop, para podermos mudar a escala.
final class ExternalSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?, overlay: UIWindow?
    func scene(_ s: UIScene, willConnectTo: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = s as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        w.frame = ws.coordinateSpace.bounds
        let vc = UIViewController(), box = UIView(frame: w.bounds)
        box.backgroundColor = .black; box.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        vc.view = box
        let d = DesktopView(frame: box.bounds)
        box.addSubview(d)
        w.rootViewController = vc; w.isHidden = false; window = w
        // O ponteiro vive numa janela própria, por cima de tudo (menus, pop-ups) e que não recebe cliques.
        let ow = PassWindow(windowScene: ws)
        ow.frame = ws.coordinateSpace.bounds; ow.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 100)
        ow.backgroundColor = .clear; ow.rootViewController = PassController(); ow.isHidden = false
        overlay = ow
        d.attachCursor(to: ow.rootViewController!.view)
        Desktop.shared.pcMode = false   // um ecrã externo ligado tem prioridade sobre o Modo PC
        Desktop.shared.view = d
        if Prefs.autoResolution { Prefs.logicalWidth = Prefs.recommendedWidth(native: ws.screen.nativeBounds.width) }
        Desktop.shared.applyScale()
        d.layoutIfNeeded(); d.restoreSession()   // memória de sessão: volta a abrir as janelas como estavam
    }
    func sceneDidDisconnect(_ scene: UIScene) { Desktop.shared.view?.saveSession(); Desktop.shared.view = nil; window = nil; overlay = nil }
}

/// Janela e vista que deixam os cliques passar (a "área não clicável" do ponteiro).
final class PassWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
}
final class PassView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}
final class PassController: UIViewController {
    override func loadView() { view = PassView(); view.backgroundColor = .clear; view.isUserInteractionEnabled = false }
}

final class Desktop {
    static let shared = Desktop()
    var importFiles: (() -> Void)?, pickPhoto: (() -> Void)?
    /// Modo PC: o desktop aparece no ecrã do iPhone, sem monitor.
    var pcMode = false
    weak var view: DesktopView? { didSet { NotificationCenter.default.post(name: .displayChanged, object: nil) } }
    /// "Resolução": muda o tamanho lógico do desktop (menor escala = mais espaço no ecrã)
    func applyScale() {
        guard let d = view, let box = d.superview else { return }
        let ix = box.bounds.width * CGFloat(Prefs.overscan), iy = box.bounds.height * CGFloat(Prefs.overscan)
        let availW = box.bounds.width - 2 * ix, availH = box.bounds.height - 2 * iy
        let s = Prefs.logicalWidth > 0 ? availW / CGFloat(Prefs.logicalWidth) : CGFloat(Prefs.uiScale)
        d.transform = .identity
        d.bounds = CGRect(x: 0, y: 0, width: availW / s, height: availH / s)
        d.center = CGPoint(x: box.bounds.midX + CGFloat(Prefs.offsetX), y: box.bounds.midY + CGFloat(Prefs.offsetY))
        d.transform = CGAffineTransform(scaleX: s, y: s)
        DispatchQueue.main.async { d.refreshCrispness() }
    }
}

enum Prefs {
    private static let d = UserDefaults.standard
    static var mouseSpeed: Double { get { let v = d.double(forKey: "speed"); return v == 0 ? 1.6 : v } set { d.set(newValue, forKey: "speed") } }
    /// Perfis de ligação: 0 = cabo HDMI, 1 = AirPlay, 2 = Modo PC (no próprio iPhone). Cada um guarda a sua resolução e margens.
    static var profile: Int { get { d.integer(forKey: "profile") } set { d.set(min(1, max(0, newValue)), forKey: "profile"); NotificationCenter.default.post(name: .prefsChanged, object: nil) } }
    static var active: Int { Desktop.shared.pcMode ? 2 : min(1, max(0, profile)) }
    private static func key(_ k: String) -> String { "\(k)_\(active)" }
    static var uiScale: Double {
        get { let v = d.double(forKey: key("scale")); return v == 0 ? 1 : v }
        set { d.set(newValue, forKey: key("scale")); d.set(0, forKey: key("lw")) }
    }
    /// Resolução lógica (largura em pixéis do desktop). 0 = usar a escala.
    static var logicalWidth: Double {
        get {
            let v = d.double(forKey: key("lw")); if v > 0 { return v }
            return active == 2 && d.object(forKey: key("scale")) == nil ? 1280 : 0
        }
        set { d.set(newValue, forKey: key("lw")) }
    }
    static func recommendedWidth(native: CGFloat) -> Double {
        if active == 2 { return 1280 }
        let n = Double(native); if n <= 0 { return 1920 }
        return min(active == 1 ? 1600 : 1920, n)   // na TV (AirPlay) a interface fica maior, para ler ao longe
    }
    static var dockSize: Int { get { d.integer(forKey: "dock") } set { d.set(newValue, forKey: "dock"); NotificationCenter.default.post(name: .prefsChanged, object: nil) } }
    static var cursorSize: Double { get { let v = d.double(forKey: "cursor"); return v == 0 ? 26 : v } set { d.set(newValue, forKey: "cursor"); NotificationCenter.default.post(name: .prefsChanged, object: nil) } }
    /// Negativo = preencher (ecrãs com barras pretas); positivo = margem (TVs que cortam as bordas).
    static var overscan: Double { get { d.double(forKey: key("overscan")) } set { d.set(newValue, forKey: key("overscan")) } }
    static var offsetX: Double { get { d.double(forKey: key("ox")) } set { d.set(newValue, forKey: key("ox")) } }
    static var offsetY: Double { get { d.double(forKey: key("oy")) } set { d.set(newValue, forKey: key("oy")) } }
    static var rememberSession: Bool { get { !d.bool(forKey: "noSession") } set { d.set(!newValue, forKey: "noSession") } }
    static var keepAwake: Bool { get { !d.bool(forKey: "noAwake") } set { d.set(!newValue, forKey: "noAwake"); NotificationCenter.default.post(name: .prefsChanged, object: nil) } }
    static var autoResolution: Bool { get { d.bool(forKey: "autoRes") } set { d.set(newValue, forKey: "autoRes") } }
    static var invertScroll: Bool { get { !d.bool(forKey: "noInvert") } set { d.set(!newValue, forKey: "noInvert") } }
}

class Tappable: UIView {
    var onTap: (() -> Void)?
    func pulse() {
        let b = transform
        UIView.animate(withDuration: 0.1, animations: { self.transform = b.scaledBy(x: 0.92, y: 0.92) }) { _ in
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0) { self.transform = b } }
    }
}

/// Liquid Glass (iOS 26+) com alternativa em blur para versões antigas.
enum Glass {
    static func effect(_ fallback: UIBlurEffect.Style = .systemThinMaterialDark) -> UIVisualEffect {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return UIGlassEffect(style: .regular) }
        #endif
        return UIBlurEffect(style: fallback)
    }
    static func button(_ prominent: Bool = false) -> UIButton.Configuration {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return prominent ? .prominentGlass() : .glass() }
        #endif
        return prominent ? .filled() : .tinted()
    }
}

enum Input {
    static var lastGC = Date.distantPast
    static var gcActive: Bool { Date().timeIntervalSince(lastGC) < 1 }
    static func start() {
        NotificationCenter.default.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { n in
            if let m = n.object as? GCMouse { attach(m) }
        }
        GCMouse.mice().forEach(attach)
    }
    static func attach(_ m: GCMouse) {
        guard let i = m.mouseInput else { return }
        i.mouseMovedHandler = { _, dx, dy in
            Input.lastGC = Date(); let k = CGFloat(Prefs.mouseSpeed)
            Desktop.shared.view?.moveCursor(CGFloat(dx) * k, CGFloat(dy) * k)
        }
        i.leftButton.pressedChangedHandler = { _, _, p in
            Input.lastGC = Date()
            if p { Desktop.shared.view?.mouseDown() } else { Desktop.shared.view?.mouseUp() }
        }
        i.rightButton?.pressedChangedHandler = { _, _, p in Input.lastGC = Date(); if p { Desktop.shared.view?.rightClick() } }
        i.scroll.valueChangedHandler = { _, x, y in
            Input.lastGC = Date(); let s: CGFloat = Prefs.invertScroll ? -1 : 1
            Desktop.shared.view?.scroll(s * CGFloat(x), s * CGFloat(y))
        }
    }
}

enum Wallpaper {
    static let presets: [(String, [UIColor])] = [
        ("Aurora", [.systemIndigo, .systemPurple, .systemPink]),
        ("Oceano", [.systemTeal, .systemBlue, .systemIndigo]),
        ("Pôr do sol", [.systemYellow, .systemOrange, .systemPink]),
        ("Grafite", [.darkGray, .black])]
    static var fileURL: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("wallpaper.jpg") }
    static var index: Int { UserDefaults.standard.integer(forKey: "wp") % presets.count }
    static var current: UIImage {
        if let d = try? Data(contentsOf: fileURL), let i = UIImage(data: d) { return i }
        return gradient(presets[index].1)
    }
    static func gradient(_ colors: [UIColor]) -> UIImage {
        let size = CGSize(width: 1920, height: 1080)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { $0.cgColor } as CFArray, locations: nil)!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
        }
    }
    static func choose(_ i: Int) {
        try? FileManager.default.removeItem(at: fileURL)
        UserDefaults.standard.set(i, forKey: "wp")
        NotificationCenter.default.post(name: .wallpaperChanged, object: nil)
    }
    static func set(_ image: UIImage) {
        try? image.jpegData(compressionQuality: 0.9)?.write(to: fileURL)
        NotificationCenter.default.post(name: .wallpaperChanged, object: nil)
    }
}
