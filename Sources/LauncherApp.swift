import UIKit

private extension UIColor {
    func darker() -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return UIColor(hue: h, saturation: s, brightness: b * 0.72, alpha: a)
    }
}

/// Apps: atalhos para sites e apps web. Tudo abre no navegador do próprio ambiente.
final class AppsWindow: DeskWindow {
    override var appName: String { "Apps" }
    private let sc = UIScrollView()
    private var lastW: CGFloat = 0
    private var adding = false, buffer = ""
    private let web: [(String, String, String, UInt32)] = [
        ("Classroom", "https://classroom.google.com", "C", 0x1E8E3E), ("Kahoot!", "https://kahoot.it", "K", 0x46178F),
        ("Google Docs", "https://docs.google.com", "D", 0x4285F4), ("Gmail", "https://mail.google.com", "M", 0xEA4335),
        ("Drive", "https://drive.google.com", "▲", 0x1FA463), ("YouTube", "https://www.youtube.com", "▶", 0xFF0000),
        ("WhatsApp", "https://web.whatsapp.com", "W", 0x25D366), ("Meet", "https://meet.google.com", "M", 0x00897B),
        ("Canva", "https://www.canva.com", "C", 0x00C4CC), ("Office", "https://www.office.com", "O", 0xD83B01),
        ("Wikipédia", "https://pt.wikipedia.org", "W", 0x636466), ("Claude", "https://claude.ai", "C", 0xD97757)]
    private var custom: [String] {
        get { UserDefaults.standard.stringArray(forKey: "customLinks") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "customLinks") }
    }

    init(frame: CGRect) {
        super.init(kind: .apps, frame: frame)
        titleLabel.text = "Apps"
        body.backgroundColor = UIColor(white: 0.1, alpha: 1)
        body.addSubview(sc)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        sc.frame = body.bounds
        if abs(lastW - body.bounds.width) > 1 { lastW = body.bounds.width; build() }
    }

    private func header(_ t: String, _ sub: String, _ y: CGFloat) -> CGFloat {
        let l = UILabel(frame: CGRect(x: 20, y: y, width: sc.bounds.width - 40, height: 20)); l.text = t.uppercased()
        l.font = .systemFont(ofSize: 12, weight: .semibold); l.textColor = .secondaryLabel; sc.addSubview(l)
        let s = UILabel(frame: CGRect(x: 20, y: y + 20, width: sc.bounds.width - 40, height: 34)); s.text = sub; s.numberOfLines = 2
        s.font = .systemFont(ofSize: 12); s.textColor = UIColor(white: 1, alpha: 0.45); sc.addSubview(s)
        return y + 62
    }

    private func grid(_ items: [(String, String, String, UInt32)], _ y: CGFloat, _ act: @escaping (String) -> Void) -> CGFloat {
        let cols = max(1, Int((sc.bounds.width - 20) / 116))
        for (i, it) in items.enumerated() {
            let t = Tappable(frame: CGRect(x: 20 + CGFloat(i % cols) * 116, y: y + CGFloat(i / cols) * 116, width: 104, height: 104)); t.layer.cornerRadius = 14
            let c = UIColor(hex: it.3)
            let ic = IconView(symbol: "", colors: [c, c.darker()], letter: it.2); ic.isUserInteractionEnabled = false; ic.frame = CGRect(x: 20, y: 4, width: 64, height: 64)
            let l = UILabel(frame: CGRect(x: 0, y: 72, width: 104, height: 28)); l.text = it.0; l.textColor = .white; l.font = .systemFont(ofSize: 12, weight: .medium); l.textAlignment = .center
            t.addSubview(ic); t.addSubview(l); t.onTap = { act(it.1) }; sc.addSubview(t)
        }
        return y + CGFloat((items.count + cols - 1) / cols) * 116 + 8
    }

    private func normalize(_ s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.contains("."), !t.contains(" ") else { return nil }
        return URL(string: t.hasPrefix("http") ? t : "https://" + t)
    }

    private func build() {
        sc.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 20
        y = header("Sites e apps web", "Abrem aqui, no ambiente, num separador do navegador.", y)
        y = grid(web, y) { url in if let u = URL(string: url) { Desktop.shared.view?.openURL(u) } }

        y = header("Os teus links", adding ? "Escreve o endereço e carrega em Enter (ex.: kahoot.it)." : "Guarda os teus sites favoritos para os abrir com um clique.", y)
        var mine: [(String, String, String, UInt32)] = custom.map { u in
            let host = URL(string: u)?.host?.replacingOccurrences(of: "www.", with: "") ?? u
            let palette: [UInt32] = [0x0A84FF, 0xBF5AF2, 0xFF9F0A, 0x30D158, 0xFF375F, 0x64D2FF]
            return (host, u, String(host.prefix(1)).uppercased(), palette[abs(host.hashValue) % palette.count])
        }
        mine.append((adding ? buffer + "│" : "Adicionar", "", "＋", 0x636366))
        y = grid(mine, y) { [weak self] url in
            guard let s = self else { return }
            if url.isEmpty { s.adding = true; s.buffer = ""; s.build() }
            else if let u = URL(string: url) { Desktop.shared.view?.openURL(u) }
        }
        if !custom.isEmpty {
            let clear = Tappable(frame: CGRect(x: 20, y: y, width: 160, height: 34)); clear.backgroundColor = UIColor(white: 0.24, alpha: 1); clear.layer.cornerRadius = 17
            let l = UILabel(frame: clear.bounds); l.text = "Limpar os meus links"; l.textColor = .white; l.font = .systemFont(ofSize: 13, weight: .medium); l.textAlignment = .center; clear.addSubview(l)
            clear.onTap = { [weak self] in self?.custom = []; self?.build() }; sc.addSubview(clear); y += 50
        }
        sc.contentSize = CGSize(width: sc.bounds.width, height: y + 40)
    }

    override func blur() { if adding { adding = false; build() } }
    override func keyType(_ s: String) { if adding { buffer += s; build() } }
    override func keyBackspace() { if adding { _ = buffer.popLast(); build() } }
    override func keyEnter() {
        guard adding else { return }
        adding = false
        if let u = normalize(buffer) { custom = custom + [u.absoluteString] }
        build()
    }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        let m = max(0, sc.contentSize.height - sc.bounds.height)
        sc.contentOffset.y = min(max(0, sc.contentOffset.y - y * 30), m)
    }
}
