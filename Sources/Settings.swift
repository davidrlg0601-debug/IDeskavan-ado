import UIKit

/// Definições, organizadas por categorias (barra lateral à esquerda).
final class SettingsWindow: DeskWindow {
    override var appName: String { "Definições" }
    private let cats: [(String, String)] = [("paintbrush.fill", "Aparência"), ("display", "Ecrã"), ("computermouse.fill", "Rato e teclado"), ("wifi", "Ligações"), ("gearshape.2.fill", "Sistema"), ("info.circle.fill", "Sobre")]
    private var idx = 0, lastW: CGFloat = 0
    private let side = UIView(), sc = UIScrollView()
    private var sideRows: [Tappable] = []
    private var editingHost = false, hostBuffer = ""
    private let sideW: CGFloat = 176

    init(frame: CGRect) {
        super.init(kind: .settings, frame: frame)
        titleLabel.text = "Definições"
        side.backgroundColor = UIColor(white: 1, alpha: 0.04); body.addSubview(side); body.addSubview(sc)
        for (i, c) in cats.enumerated() {
            let t = Tappable(); t.layer.cornerRadius = 9; t.layer.cornerCurve = .continuous
            let iv = UIImageView(image: UIImage(systemName: c.0)); iv.tintColor = .systemBlue; iv.contentMode = .center; iv.frame = CGRect(x: 6, y: 0, width: 28, height: 38)
            let l = UILabel(frame: CGRect(x: 40, y: 0, width: 126, height: 38)); l.text = c.1; l.textColor = .white; l.font = .systemFont(ofSize: 14, weight: .medium)
            t.addSubview(iv); t.addSubview(l)
            t.onTap = { [weak self] in self?.idx = i; self?.editingHost = false; self?.build() }
            side.addSubview(t); sideRows.append(t)
        }
        NotificationCenter.default.addObserver(forName: .remoteChanged, object: nil, queue: .main) { [weak self] _ in if self?.idx == 3 { self?.build() } }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        side.frame = CGRect(x: 0, y: 0, width: sideW, height: body.bounds.height)
        for (i, r) in sideRows.enumerated() { r.frame = CGRect(x: 8, y: 12 + CGFloat(i) * 44, width: sideW - 16, height: 38) }
        sc.frame = CGRect(x: sideW, y: 0, width: body.bounds.width - sideW, height: body.bounds.height)
        if abs(lastW - body.bounds.width) > 1 { lastW = body.bounds.width; build() }
    }

    // MARK: Peças
    private func header(_ t: String, _ y: CGFloat) -> CGFloat {
        let l = UILabel(frame: CGRect(x: 20, y: y, width: sc.bounds.width - 40, height: 18)); l.text = t.uppercased()
        l.font = .systemFont(ofSize: 12, weight: .semibold); l.textColor = .secondaryLabel; sc.addSubview(l); return y + 26
    }
    private func note(_ t: String, _ y: CGFloat) -> CGFloat {
        let l = UILabel(); l.text = t; l.numberOfLines = 0; l.textColor = UIColor(white: 1, alpha: 0.6); l.font = .systemFont(ofSize: 13)
        let h = l.sizeThatFits(CGSize(width: sc.bounds.width - 40, height: .greatestFiniteMagnitude)).height
        l.frame = CGRect(x: 20, y: y, width: sc.bounds.width - 40, height: h); sc.addSubview(l); return y + h + 18
    }
    private func pill(_ title: String, _ on: Bool, _ act: @escaping () -> Void) -> Tappable {
        let p = Tappable(); p.backgroundColor = on ? .systemBlue : UIColor(white: 0.24, alpha: 1)
        p.layer.cornerRadius = 17; p.layer.cornerCurve = .continuous
        let l = UILabel(); l.text = title; l.textColor = .white; l.font = .systemFont(ofSize: 14, weight: .medium); l.textAlignment = .center; l.tag = 7
        p.addSubview(l); p.onTap = { [weak self] in act(); self?.build() }; return p
    }
    private func pills(_ items: [(String, Bool, () -> Void)], _ y: CGFloat) -> CGFloat {
        var x: CGFloat = 20, yy = y
        for it in items {
            let w = CGFloat(it.0.count) * 9 + 36
            if x + w > sc.bounds.width - 20 { x = 20; yy += 42 }
            let t = pill(it.0, it.1, it.2); t.frame = CGRect(x: x, y: yy, width: w, height: 34)
            t.viewWithTag(7)?.frame = t.bounds; sc.addSubview(t); x += w + 8
        }
        return yy + 54
    }

    // MARK: Conteúdo por categoria
    private func build() {
        sc.subviews.forEach { $0.removeFromSuperview() }
        for (i, r) in sideRows.enumerated() { r.backgroundColor = i == idx ? UIColor.systemBlue.withAlphaComponent(0.3) : .clear }
        var y: CGFloat = 20
        switch idx {
        case 0: y = appearance(y)
        case 1: y = screen(y)
        case 2: y = inputs(y)
        case 3: y = links(y)
        case 4: y = systemPane(y)
        default: y = about(y) }
        sc.contentSize = CGSize(width: sc.bounds.width, height: y + 40)
    }

    private func appearance(_ y0: CGFloat) -> CGFloat {
        var y = header("Fundo de ecrã", y0), x: CGFloat = 20
        let custom = FileManager.default.fileExists(atPath: Wallpaper.fileURL.path)
        for (i, p) in Wallpaper.presets.enumerated() {
            let t = Tappable(frame: CGRect(x: x, y: y, width: 96, height: 58)); t.layer.cornerRadius = 12; t.layer.cornerCurve = .continuous; t.clipsToBounds = true
            let iv = UIImageView(image: Wallpaper.gradient(p.1)); iv.contentMode = .scaleAspectFill; iv.frame = t.bounds; t.addSubview(iv)
            if i == Wallpaper.index && !custom { t.layer.borderWidth = 2.5; t.layer.borderColor = UIColor.systemBlue.cgColor }
            t.onTap = { [weak self] in Wallpaper.choose(i); self?.build() }; sc.addSubview(t); x += 106
            if x + 96 > sc.bounds.width - 10 { x = 20; y += 68 }
        }
        y += 70
        let photo: [(String, Bool, () -> Void)] = [("Escolher nas Fotos", custom, { Desktop.shared.view?.openApp(.photos) }), ("Do iPhone…", false, { Desktop.shared.pickPhoto?() })]
        y = pills(photo, y)
        y = header("Tamanho da dock", y)
        let docks: [(String, Bool, () -> Void)] = [("Pequena", Prefs.dockSize == 0, { Prefs.dockSize = 0 }), ("Média", Prefs.dockSize == 1, { Prefs.dockSize = 1 }), ("Grande", Prefs.dockSize == 2, { Prefs.dockSize = 2 })]
        y = pills(docks, y)
        y = header("Tamanho do cursor", y)
        let curs: [(String, Double)] = [("Pequeno", 20), ("Médio", 26), ("Grande", 38)]
        var items: [(String, Bool, () -> Void)] = []
        for c in curs { items.append((c.0, abs(Prefs.cursorSize - c.1) < 0.5, { Prefs.cursorSize = c.1 })) }
        return pills(items, y)
    }

    private func sizeClass(_ w: CGFloat) -> String { w >= 3800 ? "4K" : (w >= 2500 ? "2K / 1440p" : (w >= 1900 ? "Full HD" : (w >= 1200 ? "HD" : "pequeno"))) }

    private func onOff(_ on: Bool, _ set: @escaping (Bool) -> Void, _ y: CGFloat) -> CGFloat {
        pills([("Ligado", on, { set(true) }), ("Desligado", !on, { set(false) })], y)
    }

    private func screen(_ y0: CGFloat) -> CGFloat {
        let native = window?.windowScene?.screen.nativeBounds.size ?? .zero
        let aspect = native.width > 0 ? native.height / native.width : 9.0 / 16
        var y = header("Perfil de ligação", y0)
        if Desktop.shared.pcMode {
            y = note("Modo PC ativo: o desktop está no ecrã do iPhone. O que mudares aqui vale só para o Modo PC.", y)
        } else {
            let prof: [(String, Bool, () -> Void)] = [
                ("Cabo HDMI", Prefs.profile == 0, { Prefs.profile = 0; Desktop.shared.applyScale() }),
                ("AirPlay (sem fios)", Prefs.profile == 1, { Prefs.profile = 1; Desktop.shared.applyScale() })]
            y = pills(prof, y)
        }
        y = note("Ecrã detetado: \(Int(native.width)) × \(Int(native.height)) px (\(sizeClass(native.width))). Cada perfil guarda a sua resolução, margens e posição.", y)

        let rec = Prefs.recommendedWidth(native: native.width)
        y = header("Resolução da interface", y)
        var items: [(String, Bool, () -> Void)] = [("Recomendada · \(Int(rec))", abs(Prefs.logicalWidth - rec) < 1, { Prefs.logicalWidth = rec; Desktop.shared.applyScale() })]
        for w in [1024.0, 1280, 1366, 1600, 1920, 2048, 2560, 3440, 3840] {
            items.append(("\(Int(w))×\(Int((w * aspect).rounded()))", abs(Prefs.logicalWidth - w) < 1, { Prefs.logicalWidth = w; Desktop.shared.applyScale() }))
        }
        y = pills(items, y)
        y = header("Ou escolhe a escala", y)
        var sItems: [(String, Bool, () -> Void)] = []
        for s in [0.5, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5] {
            sItems.append(("\(Int((s * 100).rounded()))%", Prefs.logicalWidth == 0 && abs(Prefs.uiScale - s) < 0.01, { Prefs.uiScale = s; Desktop.shared.applyScale() }))
        }
        y = pills(sItems, y)

        y = header("Barras pretas e margens", y)
        y = note("Ecrã com barras pretas? Escolhe \"Preencher\" até a interface chegar às bordas. Se a TV corta as bordas, usa \"Margem\".", y)
        var m: [(String, Bool, () -> Void)] = []
        for k in [-0.12, -0.10, -0.08, -0.06, -0.04, -0.02, 0.0, 0.02, 0.04, 0.06, 0.08, 0.10] {
            let label = k == 0 ? "Normal" : (k < 0 ? "Preencher \(Int((-k * 100).rounded()))%" : "Margem \(Int((k * 100).rounded()))%")
            m.append((label, abs(Prefs.overscan - k) < 0.001, { Prefs.overscan = k; Desktop.shared.applyScale() }))
        }
        y = pills(m, y)

        y = header("Posição horizontal (pixéis)", y)
        var px: [(String, Bool, () -> Void)] = []
        for k in [-40.0, -20, -10, 0, 10, 20, 40] { px.append((k == 0 ? "Centro" : (k > 0 ? "+\(Int(k))" : "\(Int(k))"), abs(Prefs.offsetX - k) < 0.5, { Prefs.offsetX = k; Desktop.shared.applyScale() })) }
        y = pills(px, y)
        y = header("Posição vertical (pixéis)", y)
        var py: [(String, Bool, () -> Void)] = []
        for k in [-40.0, -20, -10, 0, 10, 20, 40] { py.append((k == 0 ? "Centro" : (k > 0 ? "+\(Int(k))" : "\(Int(k))"), abs(Prefs.offsetY - k) < 0.5, { Prefs.offsetY = k; Desktop.shared.applyScale() })) }
        y = pills(py, y)
        return note("O iOS decide a resolução real do ecrã. Aqui escolhes quanto espaço de trabalho a interface tem: mais pixéis = janelas e texto mais pequenos.", y)
    }

    private func systemPane(_ y0: CGFloat) -> CGFloat {
        var y = header("Memória de sessão", y0)
        y = note("Guarda as janelas abertas (posição, ficheiros e separadores) e abre-as como estavam da próxima vez que ligares o Desk.", y)
        y = onOff(Prefs.rememberSession, { Prefs.rememberSession = $0 }, y)
        let forget: [(String, Bool, () -> Void)] = [("Esquecer as janelas guardadas", false, { for k in ["session_0", "session_1", "session_2"] { UserDefaults.standard.removeObject(forKey: k) } })]
        y = pills(forget, y)
        y = header("iPhone sempre ligado", y)
        y = note("Impede que o iPhone bloqueie sozinho e o ecrã grande caia. Põe o iPhone a carregar. Se o bloqueares à mão ou saíres do Desk, o sistema para.", y)
        y = onOff(Prefs.keepAwake, { Prefs.keepAwake = $0 }, y)
        y = header("Resolução automática", y)
        y = note("Ao ligar um ecrã, aplicar logo a resolução recomendada para ele.", y)
        return onOff(Prefs.autoResolution, { Prefs.autoResolution = $0 }, y)
    }

    private func inputs(_ y0: CGFloat) -> CGFloat {
        var y = header("Velocidade do rato", y0)
        let speeds: [(String, Double)] = [("Lenta", 1.0), ("Normal", 1.6), ("Rápida", 2.4), ("Muito rápida", 3.4)]
        var items: [(String, Bool, () -> Void)] = []
        for s in speeds { items.append((s.0, abs(Prefs.mouseSpeed - s.1) < 0.01, { Prefs.mouseSpeed = s.1 })) }
        y = pills(items, y)
        y = header("Scroll do rato", y)
        let sc2: [(String, Bool, () -> Void)] = [("Natural", Prefs.invertScroll, { Prefs.invertScroll = true }), ("Clássico", !Prefs.invertScroll, { Prefs.invertScroll = false })]
        y = pills(sc2, y)
        y = header("Gestos do trackpad", y)
        return note("Desliza para mover · toca para clicar · toque com dois dedos = botão direito · dois dedos a deslizar = scroll · toque longo e arrasta = mover janelas (com vibração).", y)
    }

    private func links(_ y0: CGFloat) -> CGFloat {
        var y = header("AirPlay (sem cabos)", y0)
        y = note("Centro de Controlo → Espelhar ecrã → escolhe a tua TV ou monitor AirPlay. O Desk aparece lá como com HDMI.", y)
        y = header("Teclado remoto", y)
        let r = RemoteLink.shared
        y = note("Estado: \(r.status)\nCódigo de ligação: \(r.code)", y)
        let field = Tappable(frame: CGRect(x: 20, y: y, width: sc.bounds.width - 40, height: 36)); field.backgroundColor = UIColor(white: 0.22, alpha: 1)
        field.layer.cornerRadius = 10; field.layer.cornerCurve = .continuous
        let fl = UILabel(frame: field.bounds.insetBy(dx: 12, dy: 0)); fl.textColor = .white; fl.font = .systemFont(ofSize: 14)
        fl.text = editingHost ? hostBuffer + "│" : r.host; field.addSubview(fl)
        field.onTap = { [weak self] in self?.editingHost = true; self?.hostBuffer = RemoteLink.shared.host; self?.build() }
        sc.addSubview(field); y += 50
        let acts: [(String, Bool, () -> Void)] = [
            (r.connected ? "Desligar" : "Ligar", r.connected, { if RemoteLink.shared.connected { RemoteLink.shared.auto = false; RemoteLink.shared.disconnect() } else { RemoteLink.shared.auto = true; RemoteLink.shared.connect() } }),
            ("Novo código", false, { RemoteLink.shared.newCode() })]
        y = pills(acts, y)
        return note("Abre o site no PC ou telemóvel, escreve o código e verás o Desk numa janela, com teclado e rato. Escolhe a qualidade no site se ficar lento.", y)
    }

    private func about(_ y0: CGFloat) -> CGFloat {
        var y = header("Desk", y0)
        y = note("Versão 0.5\nFicheiros: Documentos do iPhone → Desk (na app Ficheiros do iPhone, em \"No meu iPhone\").\nAs apps Word, Excel e PowerPoint editam o texto e mantêm a formatação original.", y)
        return y
    }

    override func blur() { if editingHost { editingHost = false; build() } }
    override func keyType(_ s: String) { if editingHost { hostBuffer += s; build() } }
    override func keyBackspace() { if editingHost { _ = hostBuffer.popLast(); build() } }
    override func keyEnter() { if editingHost { RemoteLink.shared.host = hostBuffer; editingHost = false; build() } }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        let m = max(0, sc.contentSize.height - sc.bounds.height)
        sc.contentOffset.y = min(max(0, sc.contentOffset.y - y * 30), m)
    }
}
