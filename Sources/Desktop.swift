import UIKit
import WebKit

final class IconView: Tappable {
    private let g = CAGradientLayer(), shine = CAGradientLayer(), glyph = UIImageView(), letter = UILabel()
    init(symbol: String, colors: [UIColor], letter l: String? = nil) {
        super.init(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        g.colors = colors.map { $0.cgColor }; g.startPoint = CGPoint(x: 0.5, y: 0); g.endPoint = CGPoint(x: 0.5, y: 1)
        shine.colors = [UIColor.white.withAlphaComponent(0.38).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        shine.startPoint = CGPoint(x: 0.5, y: 0); shine.endPoint = CGPoint(x: 0.5, y: 0.55)
        layer.insertSublayer(g, at: 0); layer.insertSublayer(shine, at: 1)
        layer.cornerRadius = 14; layer.cornerCurve = .continuous; clipsToBounds = true
        layer.borderWidth = 0.5; layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        glyph.tintColor = .white; glyph.contentMode = .center; addSubview(glyph)
        letter.textColor = .white; letter.textAlignment = .center; letter.font = .systemFont(ofSize: 34, weight: .heavy); letter.text = l; addSubview(letter)
        if l == nil { setSymbol(symbol) }
    }
    convenience init(kind: Kind) { self.init(symbol: kind.symbol, colors: kind.colors, letter: kind.letter) }
    required init?(coder: NSCoder) { fatalError() }
    func setSymbol(_ s: String) { glyph.image = UIImage(systemName: s, withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .medium)) }
    override func layoutSubviews() { super.layoutSubviews(); g.frame = bounds; shine.frame = bounds; glyph.frame = bounds; letter.frame = bounds }
}

/// Ícone no ambiente de trabalho (pastas e ficheiros de "Ambiente de Trabalho").
private final class DeskIcon: Tappable {
    let url: URL
    private let img = UIImageView(), label = UILabel()
    init(url: URL) {
        self.url = url
        super.init(frame: CGRect(x: 0, y: 0, width: 92, height: 98))
        layer.cornerRadius = 10; layer.cornerCurve = .continuous
        let (sym, col) = FileStore.look(url)
        img.image = UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .regular)); img.tintColor = col; img.contentMode = .center
        img.layer.shadowOpacity = 0.5; img.layer.shadowRadius = 4; img.layer.shadowOffset = CGSize(width: 0, height: 2)
        label.textColor = .white; label.font = .systemFont(ofSize: 12, weight: .medium); label.textAlignment = .center; label.numberOfLines = 2
        label.layer.shadowOpacity = 0.9; label.layer.shadowRadius = 2; label.layer.shadowOffset = .zero
        [img, label].forEach { addSubview($0) }
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(selected: Bool, text: String) { backgroundColor = selected ? UIColor.white.withAlphaComponent(0.22) : .clear; label.text = text }
    override func layoutSubviews() { super.layoutSubviews(); img.frame = CGRect(x: 0, y: 6, width: bounds.width, height: 52); label.frame = CGRect(x: 4, y: 60, width: bounds.width - 8, height: 34) }
}

final class DesktopView: UIView {
    private struct DockItem { let kind: Kind; let icon: IconView; let dot: UIView }
    private let wallpaper = UIImageView(image: Wallpaper.current)
    private let snapView = UIView()
    private let menuBar = UIVisualEffectView(effect: Glass.effect(.systemUltraThinMaterialDark))
    private let status = StatusLabel()
    private var launchpad: Launchpad?
    private let dock = UIVisualEffectView(effect: Glass.effect())
    private let divider = UIView()
    private let appLabel = UILabel(), clock = UILabel()
    private let searchBtn = Tappable()
    private let cursor = UIImageView(image: UIImage(systemName: "cursorarrow"))
    private let menu = UIVisualEffectView(effect: Glass.effect(.systemMaterialDark))
    private let assist = UIVisualEffectView(effect: Glass.effect(.systemMaterialDark))
    private var menuRows: [Tappable] = []
    private var dockItems: [DockItem] = []
    private var windows: [DeskWindow] = []
    private var active: DeskWindow?
    private var drag: DeskWindow?, dragOff = CGPoint.zero, snapTarget: CGRect?
    private weak var pressWin: DeskWindow?
    private weak var sliderDrag: WinSlider?
    private var deskIcons: [DeskIcon] = []
    private var deskSel: URL?, deskRename: String?, lastIcon: URL?, lastIconTime = Date.distantPast
    private var pos = CGPoint.zero, placed = false
    private var timer: Timer?, sessionTimer: Timer?
    private var dockHidden = false, dockPeek = false, restored = false
    private var dockKinds: [Kind] {
        let chosen = UserDefaults.standard.stringArray(forKey: "dock") ?? ["browser", "files", "photos", "notes", "settings"]
        return Kind.allCases.filter { $0 != .trash && chosen.contains("\($0)") } + [.trash]
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        wallpaper.contentMode = .scaleAspectFill; wallpaper.clipsToBounds = true
        snapView.backgroundColor = UIColor.white.withAlphaComponent(0.16); snapView.alpha = 0
        snapView.layer.cornerRadius = 16; snapView.layer.cornerCurve = .continuous
        snapView.layer.borderWidth = 1; snapView.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        [wallpaper, snapView, menuBar, dock].forEach { addSubview($0) }
        for v in [menu, assist] { v.layer.cornerRadius = 16; v.layer.cornerCurve = .continuous; v.clipsToBounds = true; v.isHidden = true; addSubview(v) }
        appLabel.font = .systemFont(ofSize: 14, weight: .bold); appLabel.textColor = .white
        clock.font = .systemFont(ofSize: 14, weight: .medium); clock.textColor = .white; clock.textAlignment = .right
        let si = UIImageView(image: UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
        si.tintColor = .white; si.contentMode = .center; si.frame = CGRect(x: 0, y: 0, width: 30, height: 30); searchBtn.addSubview(si)
        searchBtn.onTap = { [weak self] in self?.dockTap(.search) }
        let apps = Tappable(), ai = UIImageView(image: UIImage(systemName: "square.grid.3x3.fill"))
        ai.tintColor = .white; ai.contentMode = .center; ai.frame = CGRect(x: 0, y: 0, width: 34, height: 30); apps.addSubview(ai)
        apps.frame = ai.frame.offsetBy(dx: 8, dy: 0); apps.onTap = { [weak self] in self?.toggleLaunchpad() }
        status.font = .systemFont(ofSize: 12, weight: .medium); status.textColor = .white; status.textAlignment = .right
        status.start()
        [apps, status, appLabel, clock, searchBtn].forEach { menuBar.contentView.addSubview($0) }
        dock.layer.cornerRadius = 30; dock.layer.cornerCurve = .continuous; dock.clipsToBounds = true
        dock.layer.borderWidth = 0.5; dock.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        divider.backgroundColor = UIColor.white.withAlphaComponent(0.25); dock.contentView.addSubview(divider)
        buildDock()
        cursor.tintColor = .white; cursor.contentMode = .scaleAspectFit; cursor.isUserInteractionEnabled = false
        cursor.layer.shadowOpacity = 0.6; cursor.layer.shadowRadius = 2; cursor.layer.shadowOffset = .zero
        addSubview(cursor); applyPrefs()
        let nc = NotificationCenter.default
        nc.addObserver(forName: .wallpaperChanged, object: nil, queue: .main) { [weak self] _ in
            guard let s = self else { return }
            UIView.transition(with: s.wallpaper, duration: 0.6, options: .transitionCrossDissolve) { s.wallpaper.image = Wallpaper.current }
        }
        nc.addObserver(forName: .filesChanged, object: nil, queue: .main) { [weak self] _ in self?.updateTrashIcon(); self?.reloadDesktop() }
        nc.addObserver(forName: .prefsChanged, object: nil, queue: .main) { [weak self] _ in self?.applyPrefs(); self?.setNeedsLayout() }
        tick(); updateChrome(); updateTrashIcon(); reloadDesktop()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.tick() }
        sessionTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.saveSession() }
        nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.saveSession() }
        dock.transform = CGAffineTransform(translationX: 0, y: 140); menuBar.alpha = 0
        UIView.animate(withDuration: 0.8, delay: 0.1, usingSpringWithDamping: 0.75, initialSpringVelocity: 0) { self.dock.transform = .identity; self.menuBar.alpha = 1 }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func applyPrefs() { let s = CGFloat(Prefs.cursorSize); cursor.bounds = CGRect(x: 0, y: 0, width: s, height: s); cursor.layer.anchorPoint = .zero; placeCursor() }

    /// O cursor passa para uma janela por cima de tudo (menus e pop-ups ficam por baixo dele).
    func attachCursor(to v: UIView) { v.addSubview(cursor); placeCursor() }
    private func placeCursor() {
        if let o = cursor.superview, o !== self { cursor.layer.position = convert(pos, to: o) } else { cursor.layer.position = pos }
    }

    private func tick() {
        let f = DateFormatter(); f.locale = Locale(identifier: "pt_PT"); f.dateFormat = "EEE d MMM  HH:mm"
        clock.text = f.string(from: Date())
    }
    private func updateTrashIcon() {
        let n = (try? FileManager.default.contentsOfDirectory(at: FileStore.trash, includingPropertiesForKeys: nil, options: .skipsHiddenFiles))?.count ?? 0
        dockItems.first { $0.kind == .trash }?.icon.setSymbol(n > 0 ? "trash.fill" : "trash")
    }

    private var usable: CGRect { CGRect(x: 0, y: 30, width: bounds.width, height: bounds.height - 30) }
    private var dockScale: CGFloat { [0.8, 1.0, 1.25][min(2, max(0, Prefs.dockSize))] }

    override func layoutSubviews() {
        super.layoutSubviews()
        wallpaper.frame = bounds
        menuBar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 30)
        appLabel.frame = CGRect(x: 50, y: 0, width: 300, height: 30)
        clock.frame = CGRect(x: bounds.width - 216, y: 0, width: 200, height: 30)
        searchBtn.frame = CGRect(x: bounds.width - 250, y: 0, width: 30, height: 30)
        status.frame = CGRect(x: bounds.width - 440, y: 0, width: 180, height: 30)
        launchpad?.frame = bounds
        let s = dockScale, n = CGFloat(dockItems.count), step = 74 * s, icon = 60 * s
        let w = n * step + 28
        dock.bounds = CGRect(x: 0, y: 0, width: w, height: 92 * s); dock.center = CGPoint(x: bounds.midX, y: bounds.height - 14 - 46 * s)
        for (i, it) in dockItems.enumerated() {
            let cx = 14 + step / 2 + CGFloat(i) * step + (i == dockItems.count - 1 ? 14 : 0)
            it.icon.bounds = CGRect(x: 0, y: 0, width: icon, height: icon); it.icon.center = CGPoint(x: cx, y: 41 * s)
            it.dot.center = CGPoint(x: cx, y: 80 * s)
        }
        divider.frame = CGRect(x: 14 + step * (n - 1) + 7, y: 18 * s, width: 1, height: 56 * s)
        if !placed { placed = true; pos = CGPoint(x: bounds.midX, y: bounds.midY) }
        pos.x = min(pos.x, bounds.width); pos.y = min(pos.y, bounds.height); placeCursor()
        // ícones do ambiente de trabalho: em colunas, da esquerda para a direita
        let perCol = max(1, Int((bounds.height - 44 - 130) / 108))
        for (i, ic) in deskIcons.enumerated() { ic.frame = CGRect(x: 20 + CGFloat(i / perCol) * 100, y: 44 + CGFloat(i % perCol) * 108, width: 92, height: 98) }
    }

    // MARK: Ambiente de trabalho
    private func reloadDesktop() {
        deskIcons.forEach { $0.removeFromSuperview() }; deskIcons = []
        let items = ((try? FileManager.default.contentsOfDirectory(at: FileStore.desktop, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        for u in items {
            let ic = DeskIcon(url: u); ic.onTap = { [weak self] in self?.iconTap(u) }
            insertSubview(ic, aboveSubview: wallpaper); deskIcons.append(ic)
        }
        refreshIcons(); setNeedsLayout()
    }
    private func refreshIcons() {
        for ic in deskIcons {
            let sel = ic.url == deskSel
            ic.set(selected: sel, text: sel && deskRename != nil ? (deskRename ?? "") + "│" : ic.url.lastPathComponent)
        }
    }
    private func iconTap(_ u: URL) {
        let now = Date()
        if lastIcon == u, now.timeIntervalSince(lastIconTime) < 0.5 { lastIcon = nil; openItem(u); return }
        lastIcon = u; lastIconTime = now; deskSel = u; refreshIcons()
    }
    private func openItem(_ u: URL) { if FileStore.isDir(u) { openIn(.files, u) } else { openFile(u) } }
    private func cancelRename() { if deskRename != nil { deskRename = nil; refreshIcons() } }
    private func startRename(_ u: URL) { deskSel = u; deskRename = u.lastPathComponent; active = nil; updateChrome(); refreshIcons() }

    private func newItem(_ name: String, ext: String?) {
        let dir = FileStore.desktop
        let u = FileStore.unique(ext.map { name + "." + $0 } ?? name, in: dir)
        switch ext {
        case nil: try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: false)
        case "txt": try? "".write(to: u, atomically: true, encoding: .utf8)
        default: if let e = ext, let z = ZipArchive.template(e) { try? z.data().write(to: u) } }
        NotificationCenter.default.post(name: .filesChanged, object: nil)
        startRename(u)
    }

    func rightClick() {
        cancelRename(); hideAssist(); windows.forEach { $0.blur() }
        var v = hitTest(pos, with: nil), icon: DeskIcon?
        while let c = v {
            if let i = c as? DeskIcon { icon = i; break }
            if c is DeskWindow || c === dock || c === menuBar || c === menu { return }
            v = c.superview
        }
        if let i = icon {
            let u = i.url; deskSel = u; refreshIcons()
            showMenu([("arrow.up.right.square", "Abrir", { [weak self] in self?.openItem(u) }),
                      ("pencil", "Renomear", { [weak self] in self?.startRename(u) }),
                      ("trash", "Mover para a lixeira", {
                          try? FileManager.default.moveItem(at: u, to: FileStore.unique(u.lastPathComponent, in: FileStore.trash))
                          NotificationCenter.default.post(name: .filesChanged, object: nil) })])
        } else {
            showMenu([("folder.badge.plus", "Nova pasta", { [weak self] in self?.newItem("Nova pasta", ext: nil) }),
                      ("note.text", "Nova nota de texto", { [weak self] in self?.newItem("Nota", ext: "txt") }),
                      ("doc.text", "Novo documento Word", { [weak self] in self?.newItem("Documento", ext: "docx") }),
                      ("tablecells", "Nova folha Excel", { [weak self] in self?.newItem("Folha", ext: "xlsx") }),
                      ("play.rectangle", "Nova apresentação", { [weak self] in self?.newItem("Apresentação", ext: "pptx") }),
                      ("photo", "Mudar fundo…", { [weak self] in self?.dockTap(.settings) }),
                      ("gearshape", "Definições", { [weak self] in self?.dockTap(.settings) })])
        }
    }

    private func showMenu(_ items: [(String, String, () -> Void)]) {
        menuRows.forEach { $0.removeFromSuperview() }; menuRows = []
        let w: CGFloat = 250, rh: CGFloat = 36
        for (i, it) in items.enumerated() {
            let r = Tappable(frame: CGRect(x: 6, y: 6 + CGFloat(i) * rh, width: w - 12, height: rh)); r.layer.cornerRadius = 8
            let iv = UIImageView(image: UIImage(systemName: it.0)); iv.tintColor = .white; iv.contentMode = .center; iv.frame = CGRect(x: 4, y: 0, width: 28, height: rh)
            let l = UILabel(frame: CGRect(x: 38, y: 0, width: w - 60, height: rh)); l.text = it.1; l.textColor = .white; l.font = .systemFont(ofSize: 14)
            r.addSubview(iv); r.addSubview(l)
            r.onTap = { [weak self] in it.2(); self?.hideMenu() }
            menu.contentView.addSubview(r); menuRows.append(r)
        }
        let h = CGFloat(items.count) * rh + 12
        menu.transform = .identity
        menu.frame = CGRect(x: min(pos.x, bounds.width - w - 8), y: min(pos.y, bounds.height - h - 8), width: w, height: h)
        bringSubviewToFront(menu); menu.isHidden = false; menu.alpha = 0; menu.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        UIView.animate(withDuration: 0.2) { self.menu.alpha = 1; self.menu.transform = .identity }
    }
    private func hideMenu() { menu.isHidden = true }

    // MARK: Janelas
    private func updateChrome() {
        appLabel.text = active?.appName ?? "Desk"
        for it in dockItems { it.dot.isHidden = !windows.contains { $0.kind == it.kind } }
    }

    private func bounce(_ k: Kind) {
        guard let ic = dockItems.first(where: { $0.kind == k })?.icon else { return }
        UIView.animate(withDuration: 0.18, delay: 0, options: .curveEaseOut, animations: { ic.transform = CGAffineTransform(translationX: 0, y: -18) }) { _ in
            UIView.animate(withDuration: 0.55, delay: 0, usingSpringWithDamping: 0.35, initialSpringVelocity: 0) { ic.transform = .identity } }
    }

    private func toggleLaunchpad() {
        if let l = launchpad { l.removeFromSuperview(); launchpad = nil; return }
        let l = Launchpad(frame: bounds)
        l.onOpen = { [weak self] u in self?.toggleLaunchpad(); self?.openURL(u, newWindow: true) }
        l.onClose = { [weak self] in self?.toggleLaunchpad() }
        l.onDock = { [weak self] in self?.buildDock(); self?.setNeedsLayout(); self?.updateDock() }
        launchpad = l; insertSubview(l, belowSubview: menuBar)
    }
    private func buildDock() {
        dockItems.forEach { $0.icon.removeFromSuperview(); $0.dot.removeFromSuperview() }; dockItems = []
        for k in dockKinds {
            let ic = IconView(kind: k); ic.onTap = { [weak self] in self?.dockTap(k) }
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: 5, height: 5)); dot.backgroundColor = UIColor(white: 1, alpha: 0.85); dot.layer.cornerRadius = 2.5; dot.isHidden = true
            dock.contentView.addSubview(ic); dock.contentView.addSubview(dot)
            dockItems.append(DockItem(kind: k, icon: ic, dot: dot))
        }
    }
    private func dockTap(_ kind: Kind) {
        let ws = windows.filter { $0.kind == kind }
        if ws.isEmpty { bounce(kind); open(kind) }
        else if let m = ws.first(where: { $0.minimized }), ws.allSatisfy({ $0.minimized }) { restore(m); activate(m) }
        else if let w = ws.last { activate(w) }
    }

    private func frame(for kind: Kind) -> CGRect {
        let W = bounds.width, H = bounds.height, n = CGFloat(windows.count % 5) * 28
        switch kind {
        case .browser: return CGRect(x: 8, y: 34, width: W - 16, height: H - 150)
        case .calc: return CGRect(x: W - 380 - n, y: 80 + n, width: 320, height: 500)
        case .notes: return CGRect(x: W * 0.15 + n, y: 70 + n, width: min(W * 0.5, 700), height: H - 230)
        case .settings: return CGRect(x: (W - 760) / 2, y: 70, width: min(760, W - 40), height: min(H - 200, 580))
        case .search: return CGRect(x: (W - 600) / 2, y: 90, width: 600, height: min(H - 220, 440))
        case .trash: return CGRect(x: W * 0.2 + n, y: 80 + n, width: min(W * 0.6, 820), height: min(H - 220, 520))
        default: return CGRect(x: W * 0.1 + n, y: 56 + n, width: W * 0.72, height: H - 200)
        }
    }

    private func make(_ kind: Kind, _ f: CGRect) -> DeskWindow {
        switch kind {
        case .browser: let b = BrowserWindow(frame: f); b.load("google.com"); return b
        case .files: let w = FilesWindow(frame: f, trash: false); w.onOpen = { [weak self] u in self?.openFile(u) }; return w
        case .trash: return FilesWindow(frame: f, trash: true)
        case .notes: return NotesWindow(frame: f)
        case .calc: return CalcWindow(frame: f)
        case .pdf: return PDFWindow(frame: f)
        case .photos: return PhotosWindow(frame: f)
        case .word: return WordWindow(frame: f)
        case .excel: return XlsxWindow(frame: f)
        case .ppt: return PptxWindow(frame: f)
        case .settings: return SettingsWindow(frame: f)
        case .apps: return AppsWindow(frame: f)
        case .search:
            let s = SearchWindow(frame: f)
            s.onApp = { [weak self] k in self?.dockTap(k) }
            s.onFile = { [weak self] u in self?.openFile(u) }
            s.onURL = { [weak self] u in self?.openURL(u) }
            return s
        }
    }

    @discardableResult
    private func open(_ kind: Kind, file: URL? = nil, frame f0: CGRect? = nil, state: [String: String]? = nil, animated: Bool = true) -> DeskWindow {
        let w = make(kind, f0 ?? frame(for: kind))
        if let file { w.openFile(file) }
        if let state { w.restoreSession(state) }
        w.onClose = { [weak self, weak w] in if let w { self?.close(w) } }
        w.onMinimize = { [weak self, weak w] in if let w { self?.minimize(w) } }
        w.onZoom = { [weak self, weak w] in if let w { self?.toggleZoom(w) } }
        windows.append(w); insertSubview(w, belowSubview: menuBar)
        if animated {
            w.alpha = 0; w.transform = CGAffineTransform(scaleX: 0.88, y: 0.88).translatedBy(x: 0, y: 30)
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0) { w.alpha = 1; w.transform = .identity }
        }
        activate(w)
        DispatchQueue.main.async { [weak self] in self?.refreshCrispness() }
        return w
    }

    /// Links e sites abrem sempre no navegador do próprio ambiente.
    func openURL(_ u: URL, newWindow: Bool = false) {
        if !newWindow, let b = windows.first(where: { $0.kind == .browser }) as? BrowserWindow {
            b.openInNewTab(u); if b.minimized { restore(b) }; activate(b); return
        }
        bounce(.browser); open(.browser)
        if let b = windows.last as? BrowserWindow { b.loadURL(u) }
    }
    func openApp(_ k: Kind) { dockTap(k) }

    private func openIn(_ kind: Kind, _ u: URL) {
        if let w = windows.first(where: { $0.kind == kind }) { w.openFile(u); if w.minimized { restore(w) }; activate(w) }
        else { bounce(kind); open(kind, file: u) }
    }

    /// Abre cada ficheiro na app certa.
    private func openFile(_ u: URL) {
        switch u.pathExtension.lowercased() {
        case "pdf": openIn(.pdf, u)
        case "txt", "md": openIn(.notes, u)
        case "docx": openIn(.word, u)
        case "xlsx": openIn(.excel, u)
        case "pptx": openIn(.ppt, u)
        default: openIn(.browser, u) }
    }

    private func activate(_ w: DeskWindow) { active = w; insertSubview(w, belowSubview: menuBar); updateChrome(); updateDock() }

    private func close(_ w: DeskWindow) {
        windows.removeAll { $0 === w }
        if active === w { active = windows.last { !$0.minimized } }
        updateChrome(); updateDock()
        UIView.animate(withDuration: 0.22, animations: { w.alpha = 0; w.transform = CGAffineTransform(scaleX: 0.9, y: 0.9) }) { _ in w.removeFromSuperview() }
    }

    private func minimize(_ w: DeskWindow) {
        guard let it = dockItems.first(where: { $0.kind == w.kind }) ?? dockItems.last else { return }
        let c = dock.convert(it.icon.center, to: self)
        w.minimized = true
        if active === w { active = windows.last { !$0.minimized && $0 !== w } }
        updateChrome(); updateDock()
        UIView.animate(withDuration: 0.45, delay: 0, options: .curveEaseIn, animations: {
            w.transform = CGAffineTransform(translationX: c.x - w.center.x, y: c.y - w.center.y).scaledBy(x: 0.08, y: 0.08); w.alpha = 0
        }) { _ in w.isHidden = true }
    }

    private func restore(_ w: DeskWindow) {
        w.minimized = false; w.isHidden = false; updateDock()
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) { w.transform = .identity; w.alpha = 1 }
    }

    private func toggleZoom(_ w: DeskWindow) {
        let target: CGRect
        if w.snapped, let r = w.restoreFrame { target = r; w.snapped = false }
        else { w.restoreFrame = w.frame; target = usable; w.snapped = true }
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: [], animations: { w.frame = target }, completion: { _ in self.updateDock() })
    }

    // MARK: Encaixe (cantos, metades) e assistente de duas janelas
    private func snapRect(_ p: CGPoint) -> CGRect? {
        let u = usable, t: CGFloat = 26, hw = u.width / 2, hh = u.height / 2
        let l = p.x < t, r = p.x > bounds.width - t, tp = p.y < 30 + t, bt = p.y > bounds.height - t
        if l && tp { return CGRect(x: 0, y: u.minY, width: hw, height: hh) }
        if r && tp { return CGRect(x: hw, y: u.minY, width: hw, height: hh) }
        if l && bt { return CGRect(x: 0, y: u.minY + hh, width: hw, height: hh) }
        if r && bt { return CGRect(x: hw, y: u.minY + hh, width: hw, height: hh) }
        if tp { return u }
        if l { return CGRect(x: 0, y: u.minY, width: hw, height: u.height) }
        if r { return CGRect(x: hw, y: u.minY, width: hw, height: u.height) }
        return nil
    }

    private func snap(_ w: DeskWindow, to r: CGRect) {
        if !w.snapped { w.restoreFrame = w.frame }
        w.snapped = true
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: [], animations: { w.frame = r }, completion: { _ in self.updateDock() })
    }

    /// Depois de encaixar uma janela numa metade, oferece as outras janelas para a outra metade.
    private func showAssist(_ first: DeskWindow, other r: CGRect) {
        let cands = windows.filter { $0 !== first && !$0.minimized }
        guard !cands.isEmpty else { return }
        assist.contentView.subviews.forEach { $0.removeFromSuperview() }
        assist.frame = r.insetBy(dx: 10, dy: 10)
        let title = UILabel(frame: CGRect(x: 20, y: 16, width: assist.bounds.width - 40, height: 24)); title.text = "Escolhe uma janela para este lado"
        title.textColor = .white; title.font = .systemFont(ofSize: 16, weight: .semibold); assist.contentView.addSubview(title)
        for (i, w) in cands.enumerated() {
            let c = Tappable(frame: CGRect(x: 20, y: 56 + CGFloat(i) * 76, width: assist.bounds.width - 40, height: 66))
            c.backgroundColor = UIColor.white.withAlphaComponent(0.12); c.layer.cornerRadius = 14; c.layer.cornerCurve = .continuous
            let ic = IconView(kind: w.kind); ic.isUserInteractionEnabled = false; ic.frame = CGRect(x: 10, y: 8, width: 50, height: 50)
            let l = UILabel(frame: CGRect(x: 74, y: 0, width: c.bounds.width - 90, height: 66)); l.text = w.appName; l.textColor = .white; l.font = .systemFont(ofSize: 16, weight: .medium)
            [ic, l].forEach { c.addSubview($0) }
            c.onTap = { [weak self, weak w] in
                guard let s = self, let w = w else { return }
                s.snap(w, to: r); s.activate(w); s.hideAssist() }
            assist.contentView.addSubview(c)
        }
        bringSubviewToFront(assist); assist.isHidden = false; assist.alpha = 0
        UIView.animate(withDuration: 0.3) { self.assist.alpha = 1 }
    }
    private func hideAssist() { if !assist.isHidden { assist.isHidden = true } }

    private func startDrag(_ w: DeskWindow) {
        hideAssist()
        if w.snapped, let r = w.restoreFrame {
            w.frame = CGRect(x: pos.x - r.width / 2, y: w.frame.minY, width: r.width, height: r.height); w.snapped = false
        }
        drag = w; dragOff = CGPoint(x: pos.x - w.frame.minX, y: pos.y - w.frame.minY)
        w.layer.shadowOpacity = 0.7
    }

    private func updateSnap() {
        snapTarget = snapRect(pos)
        if let r = snapTarget { snapView.frame = r.insetBy(dx: 8, dy: 8); UIView.animate(withDuration: 0.25) { self.snapView.alpha = 1 } }
        else { UIView.animate(withDuration: 0.25) { self.snapView.alpha = 0 } }
    }

    // MARK: Rato / trackpad
    func moveCursor(_ dx: CGFloat, _ dy: CGFloat) {
        pos.x = min(max(0, pos.x + dx), bounds.width)
        pos.y = min(max(0, pos.y - dy), bounds.height)   // se o rato andar ao contrário na vertical, troca para + dy
        didMove()
    }

    /// Posição absoluta: toque no Modo PC, ou o rato do PC no site.
    func setCursor(_ p: CGPoint) {
        pos = CGPoint(x: min(max(0, p.x), bounds.width), y: min(max(0, p.y), bounds.height)); didMove()
    }

    private func didMove() {
        placeCursor()
        // dock escondida (janela em ecrã inteiro): aparece quando o cursor toca na borda de baixo
        if dockHidden { if pos.y > bounds.height - 6 { dockPeek = true; updateDock() } }
        else if dockPeek && pos.y < bounds.height - (dock.bounds.height + 40) { dockPeek = false; updateDock() }
        if let s = sliderDrag { s.pressed(at: s.convert(pos, from: self)); return }
        if let w = pressWin { w.contentDrag(w.convert(pos, from: self)) }
        if let d = drag {
            d.frame.origin = CGPoint(x: pos.x - dragOff.x, y: max(30, pos.y - dragOff.y)); updateSnap(); return
        }
        var hov: IconView?, top: DeskWindow?, v = hitTest(pos, with: nil)
        while let c = v {
            if hov == nil, let i = c as? IconView { hov = i }
            if let w = c as? DeskWindow { top = w; break }
            v = c.superview
        }
        for w in windows {   // botões vermelho/amarelo/verde crescem e mostram símbolos
            let p = w.convert(pos, from: self)
            w.setLightsHover(w === top && p.x >= 0 && p.x < 96 && p.y >= 0 && p.y < 52)
        }
        for it in dockItems {
            let s: CGFloat = it.icon === hov ? 1.2 : 1
            if it.icon.transform.a != s {
                UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: .allowUserInteraction) { it.icon.transform = CGAffineTransform(scaleX: s, y: s) }
            }
        }
    }

    func mouseDown() {
        if dockHidden && pos.y > bounds.height - 16 { dockPeek = true; updateDock() }   // toque na borda de baixo
        cancelRename()
        windows.forEach { $0.blur() }
        var tap: Tappable?, win: DeskWindow?, v = hitTest(pos, with: nil)
        while let c = v {
            if tap == nil, let t = c as? Tappable { tap = t }
            if let w = c as? DeskWindow { win = w; break }
            v = c.superview
        }
        if !menu.isHidden, !(tap?.isDescendant(of: menu) ?? false) { hideMenu() }
        if !assist.isHidden, !(tap?.isDescendant(of: assist) ?? false) { hideAssist() }
        if let w = win { activate(w) }
        if let s = tap as? WinSlider { s.pressed(at: s.convert(pos, from: self)); sliderDrag = s; return }
        if let t = tap { if !(t is IconView) { t.pulse() }; t.onTap?(); return }
        guard let w = win else { active = nil; deskSel = nil; refreshIcons(); updateChrome(); return }
        let p = w.convert(pos, from: self)
        if w.bar.frame.contains(p) { startDrag(w) } else { pressWin = w; w.contentClick(p) }
    }

    func mouseUp() {
        sliderDrag = nil
        pressWin?.contentUp(); pressWin = nil
        guard let d = drag else { return }
        drag = nil; d.layer.shadowOpacity = 0.45
        UIView.animate(withDuration: 0.25) { self.snapView.alpha = 0 }
        if let r = snapTarget {
            snap(d, to: r)
            let u = usable
            if r.width < u.width * 0.6 && r.height > u.height * 0.9 {   // metade do ecrã: oferece outra janela para o outro lado
                showAssist(d, other: CGRect(x: r.minX < 1 ? u.width / 2 : 0, y: u.minY, width: u.width / 2, height: u.height))
            }
        }
        snapTarget = nil
    }

    func click() { mouseDown(); mouseUp() }

    func scroll(_ x: CGFloat, _ y: CGFloat) {
        var v = hitTest(pos, with: nil)
        while let c = v { if let w = c as? DeskWindow { w.scrolled(x, y); return }; v = c.superview }
    }

    // MARK: Teclado (renomear no ambiente de trabalho ou janela ativa)
    func type(_ s: String) { if deskRename != nil { deskRename! += s; refreshIcons() } else { active?.keyType(s) } }
    func backspace() { if deskRename != nil { _ = deskRename!.popLast(); refreshIcons() } else { active?.keyBackspace() } }
    func enter() {
        if let n = deskRename, let u = deskSel {
            deskRename = nil
            let d = FileStore.desktop.appendingPathComponent(n)
            if !n.isEmpty, d != u { try? FileManager.default.moveItem(at: u, to: d); deskSel = d }
            NotificationCenter.default.post(name: .filesChanged, object: nil)
        } else { active?.keyEnter() }
    }
    func special(_ k: String) { if deskRename == nil { active?.keySpecial(k) } }

    // MARK: Dock automática: esconde-se quando uma janela ocupa o ecrã todo
    private func updateDock() {
        let u = usable
        let full = windows.contains { !$0.minimized && $0.bounds.width >= u.width - 2 && $0.bounds.height >= u.height - 2 }
        let hide = full && !dockPeek
        guard hide != dockHidden else { return }
        dockHidden = hide
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: .allowUserInteraction) {
            self.dock.transform = hide ? CGAffineTransform(translationX: 0, y: self.dock.bounds.height + 40) : .identity
        }
    }

    // MARK: Memória de sessão (janelas abertas, posição, ficheiros e separadores)
    private var sessionKey: String { "session_\(Prefs.active)" }

    func saveSession() {
        guard restored, Prefs.rememberSession else { return }
        var list: [[String: Any]] = []
        for w in subviews.compactMap({ $0 as? DeskWindow }) {   // por ordem de empilhamento, de trás para a frente
            var it: [String: Any] = ["kind": String(describing: w.kind), "x": Double(w.center.x - w.bounds.width / 2), "y": Double(w.center.y - w.bounds.height / 2),
                                     "w": Double(w.bounds.width), "h": Double(w.bounds.height), "min": w.minimized, "snap": w.snapped, "state": w.sessionState]
            if let r = w.restoreFrame { it["rf"] = [Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)] }
            list.append(it)
        }
        let root: [String: Any] = ["dw": Double(bounds.width), "dh": Double(bounds.height), "windows": list]
        if let d = try? JSONSerialization.data(withJSONObject: root) { UserDefaults.standard.set(d, forKey: sessionKey) }
    }

    func restoreSession() {
        defer { restored = true }
        guard Prefs.rememberSession, let data = UserDefaults.standard.data(forKey: sessionKey),
              let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let list = j["windows"] as? [[String: Any]], !list.isEmpty else { return }
        let sx = bounds.width / CGFloat(j["dw"] as? Double ?? Double(bounds.width)), sy = bounds.height / CGFloat(j["dh"] as? Double ?? Double(bounds.height))
        func num(_ it: [String: Any], _ k: String) -> CGFloat { CGFloat(it[k] as? Double ?? 0) }
        for it in list {
            guard let ks = it["kind"] as? String, let kind = Kind.allCases.first(where: { String(describing: $0) == ks }) else { continue }
            var f = CGRect(x: num(it, "x") * sx, y: num(it, "y") * sy, width: num(it, "w") * sx, height: num(it, "h") * sy)
            f.size.width = min(f.width, bounds.width); f.size.height = min(f.height, bounds.height - 30)
            f.origin.x = min(max(0, f.minX), bounds.width - f.width); f.origin.y = min(max(30, f.minY), bounds.height - f.height)
            let w = open(kind, frame: f, state: it["state"] as? [String: String] ?? [:], animated: false)
            if let rf = it["rf"] as? [Double], rf.count == 4 {
                w.restoreFrame = CGRect(x: CGFloat(rf[0]) * sx, y: CGFloat(rf[1]) * sy, width: CGFloat(rf[2]) * sx, height: CGFloat(rf[3]) * sy)
            }
            w.snapped = it["snap"] as? Bool ?? false
            if it["min"] as? Bool ?? false { w.minimized = true; w.isHidden = true; w.alpha = 0 }
        }
        active = windows.last { !$0.minimized }; updateChrome(); updateDock()
    }

    /// Texto e ícones nítidos mesmo quando a interface está ampliada (escala ou zoom da janela).
    func refreshCrispness() {
        let base = window?.windowScene?.screen.scale ?? 2
        func apply(_ v: UIView, _ acc: CGFloat) {
            let a = acc * (v.transform.a > 0 ? v.transform.a : 1)
            if v is WKWebView { return }
            if !(v is UIVisualEffectView) { v.contentScaleFactor = base * max(1, a) }
            v.subviews.forEach { apply($0, a) }
        }
        apply(self, 1)
    }

    /// No Modo PC controlas com o dedo: o cursor fica escondido.
    var touchMode = false { didSet { cursor.isHidden = touchMode } }

    /// Imagem do ecrã (para o site mostrar o Desk num PC), já com o cursor desenhado.
    func snapshot(width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: (width * bounds.height / max(1, bounds.width)).rounded())
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let k = size.width / max(1, bounds.width)
            ctx.cgContext.scaleBy(x: k, y: k)
            drawHierarchy(in: bounds, afterScreenUpdates: true)
            if !touchMode, let c = UIImage(systemName: "cursorarrow")?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                c.draw(in: CGRect(x: pos.x, y: pos.y, width: 22, height: 22))
            }
        }
    }
}
