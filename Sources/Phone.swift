import UIKit
import PhotosUI
import GameController
import UniformTypeIdentifiers

/// Recebe o teclado físico (e, se pedido, mostra o teclado do iPhone) e reencaminha para a janela ativa do desktop.
final class KeyCatcher: UIView, UIKeyInput {
    private let empty = UIView()
    override var canBecomeFirstResponder: Bool { true }
    var systemKeyboard = false
    var autocorrectionType: UITextAutocorrectionType = .no
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    override var inputView: UIView? { systemKeyboard ? nil : empty }
    override var inputAccessoryView: UIView? { systemKeyboard ? accessory : nil }
    private lazy var accessory: UIView = {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 48)); v.autoresizingMask = .flexibleWidth
        let st = UIStackView(frame: v.bounds.insetBy(dx: 8, dy: 4)); st.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        st.distribution = .fillEqually; st.spacing = 6
        for (t, k) in [("esc", "Escape"), ("tab", "Tab"), ("◀", "ArrowLeft"), ("▲", "ArrowUp"), ("▼", "ArrowDown"), ("▶", "ArrowRight")] {
            var c = UIButton.Configuration.gray(); c.title = t
            st.addArrangedSubview(UIButton(configuration: c, primaryAction: UIAction { _ in Desktop.shared.view?.special(k) }))
        }
        v.addSubview(st); return v
    }()
    var hasText: Bool { true }
    func insertText(_ t: String) { t == "\n" ? Desktop.shared.view?.enter() : Desktop.shared.view?.type(t) }
    func deleteBackward() { Desktop.shared.view?.backspace() }
}

// MARK: - Peças visuais (Liquid Glass)
private func glassCard(_ views: [UIView], spacing: CGFloat = 12) -> UIVisualEffectView {
    let c = UIVisualEffectView(effect: Glass.effect(.systemThinMaterialDark))
    c.layer.cornerRadius = 26; c.layer.cornerCurve = .continuous; c.clipsToBounds = true
    let st = UIStackView(arrangedSubviews: views); st.axis = .vertical; st.spacing = spacing
    st.isLayoutMarginsRelativeArrangement = true; st.layoutMargins = UIEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
    st.translatesAutoresizingMaskIntoConstraints = false; c.contentView.addSubview(st)
    NSLayoutConstraint.activate([st.topAnchor.constraint(equalTo: c.contentView.topAnchor), st.bottomAnchor.constraint(equalTo: c.contentView.bottomAnchor),
                                 st.leadingAnchor.constraint(equalTo: c.contentView.leadingAnchor), st.trailingAnchor.constraint(equalTo: c.contentView.trailingAnchor)])
    return c
}
private func label(_ t: String, _ style: UIFont.TextStyle, _ alpha: CGFloat = 1, bold: Bool = false) -> UILabel {
    let l = UILabel(); l.text = t; l.numberOfLines = 0; l.textColor = UIColor(white: 1, alpha: alpha)
    l.font = bold ? .systemFont(ofSize: UIFont.preferredFont(forTextStyle: style).pointSize, weight: .bold) : .preferredFont(forTextStyle: style); return l
}
private func section(_ t: String) -> UILabel { label(t.uppercased(), .footnote, 0.55, bold: true) }
private func glassButton(_ title: String, _ symbol: String, subtitle: String? = nil, prominent: Bool = false, tile: Bool = false, _ act: @escaping () -> Void) -> UIButton {
    var c = Glass.button(prominent); c.title = title.isEmpty ? nil : title; c.subtitle = subtitle; c.image = UIImage(systemName: symbol); c.imagePadding = 8; c.buttonSize = .large
    if tile { c.imagePlacement = .top; c.imagePadding = 10 }
    let b = UIButton(configuration: c, primaryAction: UIAction { _ in act() })
    if tile { b.heightAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true }
    return b
}

/// Cartão pequeno de estado: ícone, nome, valor e bolinha verde/cinzenta.
final class DeviceTile: UIView {
    private let dot = UIView(), value = UILabel()
    init(_ symbol: String, _ title: String) {
        super.init(frame: .zero)
        let c = UIVisualEffectView(effect: Glass.effect(.systemThinMaterialDark)); c.layer.cornerRadius = 22; c.layer.cornerCurve = .continuous; c.clipsToBounds = true
        c.translatesAutoresizingMaskIntoConstraints = false; addSubview(c)
        let i = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .medium))); i.tintColor = .white; i.contentMode = .left
        let t = label(title, .subheadline, 1, bold: true)
        value.font = .preferredFont(forTextStyle: .caption1); value.textColor = UIColor(white: 1, alpha: 0.6); value.numberOfLines = 2
        let top = UIStackView(arrangedSubviews: [i, UIView(), dot]); top.alignment = .center
        dot.layer.cornerRadius = 4; dot.widthAnchor.constraint(equalToConstant: 8).isActive = true; dot.heightAnchor.constraint(equalToConstant: 8).isActive = true
        let st = UIStackView(arrangedSubviews: [top, t, value]); st.axis = .vertical; st.spacing = 4
        st.isLayoutMarginsRelativeArrangement = true; st.layoutMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        st.translatesAutoresizingMaskIntoConstraints = false; c.contentView.addSubview(st)
        NSLayoutConstraint.activate([c.topAnchor.constraint(equalTo: topAnchor), c.bottomAnchor.constraint(equalTo: bottomAnchor), c.leadingAnchor.constraint(equalTo: leadingAnchor), c.trailingAnchor.constraint(equalTo: trailingAnchor),
            st.topAnchor.constraint(equalTo: c.contentView.topAnchor), st.bottomAnchor.constraint(equalTo: c.contentView.bottomAnchor),
            st.leadingAnchor.constraint(equalTo: c.contentView.leadingAnchor), st.trailingAnchor.constraint(equalTo: c.contentView.trailingAnchor)])
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ v: String, _ on: Bool) { value.text = v; dot.backgroundColor = on ? .systemGreen : .systemGray3 }
}

/// Etiqueta de estado no topo ("● Ligado").
private final class StatusChip: UIVisualEffectView {
    private let l = UILabel()
    init() {
        super.init(effect: Glass.effect(.systemThinMaterialDark))
        layer.cornerRadius = 16; layer.cornerCurve = .continuous; clipsToBounds = true
        l.font = .systemFont(ofSize: 13, weight: .semibold); l.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview(l)
        NSLayoutConstraint.activate([l.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 7), l.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -7),
                                     l.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14), l.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14)])
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ text: String, _ color: UIColor) { l.text = "●  " + text; l.textColor = color }
}

// MARK: - Ecrã principal ("centro de comando")
final class PhoneViewController: UIViewController, PHPickerViewControllerDelegate, UIDocumentPickerDelegate {
    private let keys = KeyCatcher(), bg = UIImageView()
    private let chip = StatusChip()
    private let tileScreen = DeviceTile("display", "Ecrã"), tileMouse = DeviceTile("computermouse.fill", "Rato"), tileKeys = DeviceTile("keyboard", "Teclado")
    private let heroIcon = UIImageView(), heroTitle = UILabel(), heroSub = UILabel(), hint = UILabel()
    private let remoteStatus = UILabel(), remoteCode = UILabel()
    private var remoteBtn: UIButton!
    private var lastHover: CGPoint?
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        bg.contentMode = .scaleAspectFill; bg.clipsToBounds = true; bg.image = Wallpaper.current; bg.frame = view.bounds
        bg.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(bg)
        let dim = UIView(frame: view.bounds); dim.backgroundColor = UIColor(white: 0, alpha: 0.4); dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(dim)
        view.addSubview(keys)

        // 1. Cabeçalho: nome + estado
        let head = UIStackView(arrangedSubviews: [label("Desk", .largeTitle, bold: true), UIView(), chip]); head.alignment = .center

        // 2. Painel de comando: estado grande + botão principal
        heroIcon.contentMode = .scaleAspectFit; heroIcon.widthAnchor.constraint(equalToConstant: 46).isActive = true
        heroTitle.font = .systemFont(ofSize: 24, weight: .bold); heroTitle.textColor = .white
        heroSub.font = .preferredFont(forTextStyle: .footnote); heroSub.textColor = UIColor(white: 1, alpha: 0.7); heroSub.numberOfLines = 0
        let texts = UIStackView(arrangedSubviews: [heroTitle, heroSub]); texts.axis = .vertical; texts.spacing = 3
        let heroRow = UIStackView(arrangedSubviews: [heroIcon, texts]); heroRow.spacing = 14; heroRow.alignment = .center
        let hero = glassCard([heroRow, glassButton("Trackpad e teclado", "hand.point.up.left.fill", prominent: true) { [weak self] in self?.openControl() }], spacing: 16)

        // 3. Modo PC
        let pc = glassCard([label("Modo PC", .headline, 1, bold: true),
            label("Sem monitor nem cabos: o iPhone vira um computador, com o desktop no próprio ecrã. Põe-no na horizontal e toca para controlar.", .subheadline, 0.7),
            glassButton("Entrar no Modo PC", "iphone.gen3.landscape") { [weak self] in self?.enterPC() }], spacing: 10)

        // 4. Dispositivos
        let tiles = UIStackView(arrangedSubviews: [tileScreen, tileMouse, tileKeys]); tiles.spacing = 10; tiles.distribution = .fillEqually
        hint.numberOfLines = 0; hint.font = .preferredFont(forTextStyle: .footnote); hint.textColor = UIColor(white: 1, alpha: 0.6)

        // 5. Ações
        let acts = UIStackView(arrangedSubviews: [
            glassButton("Importar ficheiros", "square.and.arrow.down", tile: true) { [weak self] in self?.importFiles() },
            glassButton("Foto de fundo", "photo.on.rectangle", tile: true) { [weak self] in self?.pickPhoto() }])
        acts.spacing = 10; acts.distribution = .fillEqually

        // 6. Ligações
        let airplay = glassCard([label("AirPlay · sem cabos", .headline, 1, bold: true),
            label("Centro de Controlo → Espelhar ecrã → escolhe a tua TV ou monitor. O Desk aparece lá como com o cabo HDMI.", .subheadline, 0.7)], spacing: 6)
        remoteCode.font = .monospacedSystemFont(ofSize: 32, weight: .bold); remoteCode.textColor = .white
        remoteStatus.font = .preferredFont(forTextStyle: .subheadline); remoteStatus.textColor = UIColor(white: 1, alpha: 0.7)
        remoteBtn = glassButton("Ligar", "wifi", prominent: true) { [weak self] in self?.toggleRemote() }
        let newCode = glassButton("Novo código", "arrow.triangle.2.circlepath") { RemoteLink.shared.newCode() }
        let rbtns = UIStackView(arrangedSubviews: [remoteBtn, newCode]); rbtns.spacing = 10; rbtns.distribution = .fillEqually
        let remote = glassCard([label("PC virtual · teclado remoto", .headline, 1, bold: true), remoteCode, remoteStatus,
            label("No PC, abre \(RemoteLink.shared.host) e escreve o código: vês o Desk numa janela e podes usar o teclado e o rato de lá.", .footnote, 0.6), rbtns], spacing: 8)

        let foot = label("Desk 0.7 · as definições completas estão na app Definições, no ecrã grande ou no Modo PC.", .caption1, 0.4)
        let stack = UIStackView(arrangedSubviews: [head, hero, pc, section("Dispositivos"), tiles, hint, section("Ações"), acts, section("Ligações"), airplay, remote, foot])
        stack.axis = .vertical; stack.spacing = 12
        stack.setCustomSpacing(18, after: head); stack.setCustomSpacing(24, after: pc); stack.setCustomSpacing(24, after: hint); stack.setCustomSpacing(24, after: acts)
        let sc = UIScrollView(); sc.alwaysBounceVertical = true; sc.showsVerticalScrollIndicator = false
        sc.translatesAutoresizingMaskIntoConstraints = false; stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sc); sc.addSubview(stack)
        NSLayoutConstraint.activate([
            sc.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), sc.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            sc.leadingAnchor.constraint(equalTo: view.leadingAnchor), sc.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: sc.contentLayoutGuide.topAnchor, constant: 12), stack.bottomAnchor.constraint(equalTo: sc.contentLayoutGuide.bottomAnchor, constant: -30),
            stack.leadingAnchor.constraint(equalTo: sc.frameLayoutGuide.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: sc.frameLayoutGuide.trailingAnchor, constant: -20)])

        // Plano B para ratos que o GameController não vê: eventos do ponteiro do sistema (AssistiveTouch)
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
        let click = UITapGestureRecognizer(target: self, action: #selector(pointerClick))
        click.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(pointerScroll(_:)))
        scroll.allowedScrollTypesMask = .all; scroll.allowedTouchTypes = []
        [hover, click, scroll].forEach { view.addGestureRecognizer($0) }

        let nc = NotificationCenter.default
        for n in [Notification.Name.displayChanged, .GCMouseDidConnect, .GCMouseDidDisconnect, .GCKeyboardDidConnect, .GCKeyboardDidDisconnect, .prefsChanged] {
            nc.addObserver(self, selector: #selector(refresh), name: n, object: nil)
        }
        nc.addObserver(self, selector: #selector(refreshRemote), name: .remoteChanged, object: nil)
        nc.addObserver(self, selector: #selector(focusKeys), name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(focusKeys), name: .refocusKeys, object: nil)
        nc.addObserver(self, selector: #selector(newWallpaper), name: .wallpaperChanged, object: nil)
        Desktop.shared.importFiles = { [weak self] in self?.importFiles() }
        Desktop.shared.pickPhoto = { [weak self] in self?.pickPhoto() }
        refresh(); refreshRemote()
    }

    override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); focusKeys() }
    @objc private func focusKeys() { keys.becomeFirstResponder() }
    @objc private func newWallpaper() { UIView.transition(with: bg, duration: 0.5, options: .transitionCrossDissolve) { self.bg.image = Wallpaper.current } }

    private func openControl() {
        let v = ControlViewController(); v.modalPresentationStyle = .overFullScreen; v.modalTransitionStyle = .crossDissolve
        present(v, animated: true)
    }
    private func enterPC() {
        if Desktop.shared.view != nil && !Desktop.shared.pcMode {
            let a = UIAlertController(title: "Há um ecrã ligado", message: "O Desk já está no ecrã externo. Desliga o cabo ou o AirPlay para usar o Modo PC no iPhone.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true); return
        }
        let v = PCModeViewController(); v.modalPresentationStyle = .fullScreen; v.modalTransitionStyle = .crossDissolve
        present(v, animated: true)
    }
    private func toggleRemote() {
        let r = RemoteLink.shared
        if r.connected { r.auto = false; r.disconnect() } else { r.auto = true; r.connect() }
    }

    @objc private func hovered(_ g: UIHoverGestureRecognizer) {
        let p = g.location(in: view)
        if g.state == .changed, let l = lastHover, !Input.gcActive {
            let k = CGFloat(Prefs.mouseSpeed)
            Desktop.shared.view?.moveCursor((p.x - l.x) * k, -(p.y - l.y) * k)
        }
        lastHover = g.state == .ended || g.state == .cancelled ? nil : p
    }
    @objc private func pointerClick() { if !Input.gcActive { Desktop.shared.view?.click() } }
    @objc private func pointerScroll(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view); g.setTranslation(.zero, in: view)
        if !Input.gcActive { Desktop.shared.view?.scroll(t.x / 30, t.y / 30) }
    }

    @objc private func refresh() {
        let d = Desktop.shared.view, ext = d != nil && !Desktop.shared.pcMode, mice = GCMouse.mice(), kb = GCKeyboard.coalesced != nil
        let px = d?.window?.windowScene?.screen.nativeBounds.size ?? .zero
        let cls = px.width >= 3800 ? "4K" : (px.width >= 2500 ? "2K" : (px.width >= 1900 ? "Full HD" : "HD"))
        heroIcon.image = UIImage(systemName: ext ? "checkmark.circle.fill" : "display", withConfiguration: UIImage.SymbolConfiguration(pointSize: 38))
        heroIcon.tintColor = ext ? .systemGreen : UIColor(white: 1, alpha: 0.6)
        heroTitle.text = ext ? "Estás no comando" : "À espera de um ecrã"
        if ext, let d = d {
            heroSub.text = "\(Int(px.width))×\(Int(px.height)) px (\(cls)) · interface \(Int(d.bounds.width))×\(Int(d.bounds.height)) · perfil \(Prefs.profile == 1 ? "AirPlay" : "HDMI")"
        } else { heroSub.text = "Liga um cabo HDMI, usa o AirPlay (Espelhar ecrã) ou entra no Modo PC aqui por baixo." }
        chip.set(ext ? "Ligado" : "À espera", ext ? .systemGreen : .systemOrange)
        tileScreen.set(ext ? "Ligado" : "Sem ecrã", ext)
        tileMouse.set(mice.isEmpty ? "Não detetado" : (mice.first?.vendorName ?? "Ligado"), !mice.isEmpty)
        tileKeys.set(kb ? "Ligado" : "Não detetado", kb)
        hint.text = mice.isEmpty ? "Rato não detetado? Liga o AssistiveTouch em Definições → Acessibilidade → Toque → AssistiveTouch, ou usa o Trackpad." : nil
        hint.isHidden = !mice.isEmpty
    }

    @objc private func refreshRemote() {
        let r = RemoteLink.shared
        remoteStatus.text = r.status; remoteCode.text = String(r.code.prefix(3)) + " " + String(r.code.suffix(3))
        var c = remoteBtn.configuration; c?.title = r.connected ? "Desligar" : "Ligar"; remoteBtn.configuration = c
    }

    private var top: UIViewController { var t: UIViewController = self; while let n = t.presentedViewController { t = n }; return t }
    private func importFiles() {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        p.allowsMultipleSelection = true; p.delegate = self; top.present(p, animated: true)
    }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        for u in urls { try? FileManager.default.copyItem(at: u, to: FileStore.unique(u.lastPathComponent, in: FileStore.importTarget)) }
        NotificationCenter.default.post(name: .filesChanged, object: nil); focusKeys()
    }
    func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { focusKeys() }

    private func pickPhoto() {
        var c = PHPickerConfiguration(); c.filter = .images; c.selectionLimit = 1
        let p = PHPickerViewController(configuration: c); p.delegate = self; top.present(p, animated: true)
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true) { self.focusKeys() }
        results.first?.itemProvider.loadObject(ofClass: UIImage.self) { o, _ in
            if let i = o as? UIImage { DispatchQueue.main.async { Wallpaper.set(i) } }
        }
    }
}

// MARK: - Modo PC: o desktop no próprio ecrã do iPhone (horizontal, controlado com o dedo)
final class PCModeViewController: UIViewController {
    private let hw = KeyCatcher(), soft = KeyCatcher()
    private let box = UIView()
    private var desk: DesktopView?
    private var closing = false
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        box.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(box)
        // o desktop encolhe quando o teclado aparece, e os botões ficam sempre por cima do teclado
        NSLayoutConstraint.activate([box.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), box.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
                                     box.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), box.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)])
        soft.systemKeyboard = true; [hw, soft].forEach { view.addSubview($0) }

        let kb = glassButton("", "keyboard") { [weak self] in self?.toggleKeyboard() }
        let x = glassButton("", "xmark") { [weak self] in self?.close() }
        let btns = UIStackView(arrangedSubviews: [kb, x]); btns.spacing = 8; btns.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(btns)
        NSLayoutConstraint.activate([btns.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -10),
                                     btns.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -10)])

        let touch = UILongPressGestureRecognizer(target: self, action: #selector(touched(_:))); touch.minimumPressDuration = 0; touch.allowableMovement = 10000
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:))); scroll.minimumNumberOfTouches = 2; scroll.maximumNumberOfTouches = 2
        let right = UITapGestureRecognizer(target: self, action: #selector(rightTapped)); right.numberOfTouchesRequired = 2
        [touch, scroll, right].forEach { box.addGestureRecognizer($0) }
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged), name: .displayChanged, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if desk == nil, box.bounds.width > 100 {
            Desktop.shared.pcMode = true
            let d = DesktopView(frame: box.bounds); d.touchMode = true
            box.addSubview(d); desk = d; Desktop.shared.view = d
            Desktop.shared.applyScale(); d.layoutIfNeeded(); d.restoreSession()
        }
        Desktop.shared.applyScale()
    }
    override func viewDidAppear(_ a: Bool) {
        super.viewDidAppear(a)
        setNeedsUpdateOfSupportedInterfaceOrientations()
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
        hw.becomeFirstResponder()
    }

    private func toggleKeyboard() {
        if soft.isFirstResponder {
            soft.resignFirstResponder(); view.endEditing(true)
            DispatchQueue.main.async { self.hw.becomeFirstResponder() }
        } else { soft.becomeFirstResponder() }
    }
    @objc private func displayChanged() { if !closing, desk != nil, Desktop.shared.view !== desk { close() } }   // chegou um ecrã externo
    private func close() {
        guard !closing else { return }; closing = true
        desk?.saveSession()
        if Desktop.shared.view === desk { Desktop.shared.pcMode = false; Desktop.shared.view = nil }
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        dismiss(animated: true) { NotificationCenter.default.post(name: .refocusKeys, object: nil) }
    }

    @objc private func touched(_ g: UILongPressGestureRecognizer) {
        guard let d = desk else { return }
        let p = g.location(in: d)
        switch g.state {
        case .began: d.setCursor(p); d.mouseDown()
        case .changed: d.setCursor(p)
        default: d.mouseUp() }
    }
    @objc private func scrolled(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: box); g.setTranslation(.zero, in: box)
        desk?.scroll(t.x / 30, t.y / 30)
    }
    @objc private func rightTapped() {
        guard let d = desk else { return }
        d.setCursor(box.convert(CGPoint(x: box.bounds.midX, y: box.bounds.midY), to: d)); d.rightClick()
    }
}

/// Trackpad + teclado do iPhone num só menu. Toque longo = vibração e arrastar.
final class ControlViewController: UIViewController {
    private let keys = KeyCatcher()
    private var lastDrag = CGPoint.zero
    private let heavy = UIImpactFeedbackGenerator(style: .heavy), light = UIImpactFeedbackGenerator(style: .light)
    private let hint = UILabel()
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(white: 0.06, alpha: 1)
        keys.systemKeyboard = true; view.addSubview(keys)
        hint.text = "Desliza para mover\nToca para clicar · dois dedos = botão direito\nDois dedos a deslizar = scroll\nSegura e arrasta (vibra) para mover janelas"
        hint.numberOfLines = 0; hint.textAlignment = .center; hint.textColor = UIColor(white: 1, alpha: 0.3); hint.font = .systemFont(ofSize: 16, weight: .medium)
        let kb = glassButton("Teclado", "keyboard") { [weak self] in self?.toggleKeyboard() }
        let x = glassButton("Fechar", "xmark") { [weak self] in
            self?.dismiss(animated: true) { NotificationCenter.default.post(name: .refocusKeys, object: nil) } }
        let bar = UIStackView(arrangedSubviews: [kb, UIView(), x]); bar.spacing = 10
        [hint, bar].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; view.addSubview($0) }
        NSLayoutConstraint.activate([hint.centerXAnchor.constraint(equalTo: view.centerXAnchor), hint.centerYAnchor.constraint(equalTo: view.centerYAnchor), hint.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40),
            bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16), bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16)])
        let move = UIPanGestureRecognizer(target: self, action: #selector(moved(_:))); move.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:))); scroll.minimumNumberOfTouches = 2; scroll.maximumNumberOfTouches = 2
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        let right = UITapGestureRecognizer(target: self, action: #selector(rightTapped)); right.numberOfTouchesRequired = 2
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(dragged(_:))); hold.minimumPressDuration = 0.35; hold.allowableMovement = 10000
        [move, scroll, tap, right, hold].forEach { view.addGestureRecognizer($0) }
        heavy.prepare(); light.prepare()
    }
    private func toggleKeyboard() {
        if keys.isFirstResponder { keys.resignFirstResponder(); NotificationCenter.default.post(name: .refocusKeys, object: nil) }
        else { keys.becomeFirstResponder() }
    }
    @objc private func moved(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view); g.setTranslation(.zero, in: view)
        let k = CGFloat(Prefs.mouseSpeed) * (0.9 + min(hypot(t.x, t.y) / 10, 2.2))
        Desktop.shared.view?.moveCursor(t.x * k, -t.y * k)
    }
    @objc private func scrolled(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view); g.setTranslation(.zero, in: view)
        Desktop.shared.view?.scroll(t.x / 30, t.y / 30)
    }
    @objc private func tapped() { light.impactOccurred(); Desktop.shared.view?.click() }
    @objc private func rightTapped() { light.impactOccurred(); Desktop.shared.view?.rightClick() }
    @objc private func dragged(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: view), k = CGFloat(Prefs.mouseSpeed) * 1.1
        switch g.state {
        case .began: heavy.impactOccurred(); lastDrag = p; Desktop.shared.view?.mouseDown()   // vibração: estás a segurar
        case .changed: Desktop.shared.view?.moveCursor((p.x - lastDrag.x) * k, -(p.y - lastDrag.y) * k); lastDrag = p
        default: light.impactOccurred(); Desktop.shared.view?.mouseUp()
        }
    }
}
