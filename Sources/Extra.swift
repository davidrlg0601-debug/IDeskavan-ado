import UIKit
import WebKit
import Network

/// Wi‑Fi / dados e bateria na barra de menus.
final class StatusLabel: UILabel {
    private let monitor = NWPathMonitor()
    private var net = "…"
    func start() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        monitor.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async {
                self?.net = p.status != .satisfied ? "Sem net" : (p.usesInterfaceType(.wifi) ? "Wi‑Fi" : "Dados"); self?.update()
            }
        }
        monitor.start(queue: .global())
        for n in [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.update() }
        }
    }
    private func update() {
        let d = UIDevice.current, pct = d.batteryLevel < 0 ? "" : "\(Int(d.batteryLevel * 100))%"
        text = "\(net)    \(d.batteryState == .charging ? "⚡︎ " : "")\(pct) 🔋"
    }
}

/// Grelha de apps Craft: o primeiro clique transfere, o seguinte abre.
final class Launchpad: UIView {
    var onOpen: ((URL) -> Void)?, onClose: (() -> Void)?, onDock: (() -> Void)?
    private var chips: [Tappable] = []
    private let apps = [("WordCraft", "wordcraft", UIColor.systemBlue), ("GridCraft", "gridcraft", UIColor.systemGreen), ("DeckCraft", "deckcraft", UIColor.systemOrange), ("FilmCraft", "filmcraft", UIColor.systemPurple)]
    private var tiles: [Tappable] = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0, alpha: 0.7)
        LocalServer.shared.start()
        for (i, a) in apps.enumerated() {
            let t = Tappable(frame: CGRect(x: 0, y: 0, width: 140, height: 150))
            let icon = UILabel(frame: CGRect(x: 20, y: 0, width: 100, height: 100))
            icon.text = String(a.0.prefix(1)); icon.font = .systemFont(ofSize: 52, weight: .bold); icon.textAlignment = .center
            icon.textColor = .white; icon.backgroundColor = a.2; icon.layer.cornerRadius = 22; icon.clipsToBounds = true
            let l = UILabel(frame: CGRect(x: 0, y: 108, width: 140, height: 40)); l.tag = 1; l.numberOfLines = 2
            l.font = .systemFont(ofSize: 13); l.textColor = .white; l.textAlignment = .center
            l.text = CraftStore.isInstalled(a.1) ? a.0 : a.0 + "\n↓ Transferir"
            t.addSubview(icon); t.addSubview(l); t.onTap = { [weak self] in self?.tap(i) }
            addSubview(t); tiles.append(t)
        }
        let x = Tappable(frame: CGRect(x: 20, y: 44, width: 90, height: 32))
        let xl = UILabel(frame: x.bounds); xl.text = "‹ Fechar"; xl.textColor = .white; x.addSubview(xl)
        x.onTap = { [weak self] in self?.onClose?() }; addSubview(x)
        for k in Kind.allCases where k != .trash {
            let c = Tappable(frame: CGRect(x: 0, y: 0, width: 86, height: 28)); c.layer.cornerRadius = 8
            let l = UILabel(frame: c.bounds); l.text = k.title; l.font = .systemFont(ofSize: 11); l.textColor = .white; l.textAlignment = .center; c.addSubview(l)
            let key = "\(k)", def = ["browser", "files", "photos", "notes", "settings"]
            func list() -> [String] { UserDefaults.standard.stringArray(forKey: "dock") ?? def }
            c.backgroundColor = UIColor(white: 1, alpha: list().contains(key) ? 0.35 : 0.08)
            c.onTap = { [weak self, weak c] in
                var a = list(); if a.contains(key) { a.removeAll { $0 == key } } else { a.append(key) }
                UserDefaults.standard.set(a, forKey: "dock"); c?.backgroundColor = UIColor(white: 1, alpha: a.contains(key) ? 0.35 : 0.08); self?.onDock?()
            }
            addSubview(c); chips.append(c)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let cols = max(3, min(8, Int(bounds.width / 110)))
        for (i, t) in tiles.enumerated() {
            t.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
            t.center = CGPoint(x: bounds.midX + (CGFloat(i % cols) - CGFloat(cols - 1) / 2) * 110, y: 130 + CGFloat(i / cols) * 112)
        }
        let n = max(1, Int((bounds.width - 40) / 92))
        for (i, c) in chips.enumerated() { c.frame.origin = CGPoint(x: 20 + CGFloat(i % n) * 92, y: bounds.height - 110 - CGFloat((chips.count - 1) / n - i / n) * 34) }
    }
    private var busy = false
    private func label(_ i: Int, _ s: String) { (tiles[i].viewWithTag(1) as? UILabel)?.text = apps[i].0 + s }
    private func tap(_ i: Int) {
        let id = apps[i].1
        if CraftStore.isInstalled(id) {
            if let u = CraftStore.url(id) { onOpen?(u) } else { label(i, "\nA iniciar… tenta já") }
            return
        }
        // "CRAFT_BASE" é substituído pelo GitHub Actions pelo endereço do teu GitHub Pages.
        guard !busy, let base = URL(string: "CRAFT_BASE/\(id)/"), base.scheme == "https" else { return }
        busy = true; label(i, "\nA preparar…")
        Task {
            do {
                try await CraftStore.install(id, base) { n, t in self.label(i, "\n\(n)/\(t)") }
                label(i, "\n✓ Abrir")
            } catch { label(i, "\nFalhou, tenta de novo") }
            busy = false
        }
    }
}

enum CraftStore {
    static let root: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Craft")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }()
    static func isInstalled(_ id: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(id + "/index.html").path) }
    static func url(_ id: String) -> URL? { LocalServer.shared.port.flatMap { URL(string: "http://127.0.0.1:\($0)/\(id)/index.html") } }
    @MainActor static func install(_ id: String, _ base: URL, _ progress: @MainActor (Int, Int) -> Void) async throws {
        let fm = FileManager.default
        let (md, _) = try await URLSession.shared.data(from: base.appendingPathComponent("manifest.json"))
        let files = try JSONDecoder().decode([String].self, from: md)
        let tmp = root.appendingPathComponent(id + ".tmp"); try? fm.removeItem(at: tmp)
        for (n, f) in files.enumerated() {
            let (d, r) = try await URLSession.shared.data(from: base.appendingPathComponent(f))
            guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let dest = tmp.appendingPathComponent(f)
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true); try d.write(to: dest)
            progress(n + 1, files.count)
        }
        let final = root.appendingPathComponent(id); try? fm.removeItem(at: final); try fm.moveItem(at: tmp, to: final)
    }
}

/// Servidor local (127.0.0.1) que serve as apps transferidas ao navegador interno.
final class LocalServer {
    static let shared = LocalServer()
    var port: UInt16?
    private var listener: NWListener?
    private let types = ["html": "text/html", "js": "text/javascript", "wasm": "application/wasm", "css": "text/css", "json": "application/json", "png": "image/png", "svg": "image/svg+xml", "ttf": "font/ttf", "woff2": "font/woff2"]
    func start() {
        guard listener == nil else { return }
        let p = NWParameters.tcp; p.requiredInterfaceType = .loopback
        guard let l = try? NWListener(using: p) else { return }
        listener = l
        l.stateUpdateHandler = { [weak self, weak l] st in if case .ready = st { self?.port = l?.port?.rawValue } }
        l.newConnectionHandler = { [weak self] c in self?.serve(c) }
        l.start(queue: .global())
    }
    private func serve(_ c: NWConnection) {
        c.start(queue: .global())
        c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, _ in
            guard let self, let data, let req = String(data: data, encoding: .utf8), let line = req.components(separatedBy: "\r\n").first else { c.cancel(); return }
            let parts = line.split(separator: " ")
            var path = parts.count > 1 ? String(parts[1]) : "/"
            path = (path.components(separatedBy: "?")[0]).removingPercentEncoding ?? path
            let file = CraftStore.root.appendingPathComponent(path)
            var head = "HTTP/1.1 404 Not Found\r\n", body = Data()
            if !path.contains(".."), let d = try? Data(contentsOf: file) { body = d; head = "HTTP/1.1 200 OK\r\n" }
            head += "Content-Type: \(self.types[file.pathExtension] ?? "application/octet-stream")\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            c.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in c.cancel() })
        }
    }
}

enum History {
    static var items: [[String]] { UserDefaults.standard.array(forKey: "history") as? [[String]] ?? [] }
    static var favs: [[String]] { UserDefaults.standard.array(forKey: "favs") as? [[String]] ?? [] }
    static var downloads: [[String]] { UserDefaults.standard.array(forKey: "downloads") as? [[String]] ?? [] }
    static func add(_ key: String, _ title: String, _ url: String) {
        var a = UserDefaults.standard.array(forKey: key) as? [[String]] ?? []
        a.insert([title, url], at: 0); UserDefaults.standard.set(Array(a.prefix(200)), forKey: key)
    }
}

extension BrowserWindow: WKDownloadDelegate {
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename n: String, completionHandler: @escaping (URL?) -> Void) {
        var u = FileStore.root.appendingPathComponent(n)
        if FileManager.default.fileExists(atPath: u.path) { u = FileStore.root.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-\(n)") }
        History.add("downloads", u.lastPathComponent + " (nos Ficheiros)", d.originalRequest?.url?.absoluteString ?? "")
        completionHandler(u)
    }
}

enum AdBlock {
    static func apply(_ w: WKWebView) {
        let c = w.configuration.userContentController
        guard UserDefaults.standard.bool(forKey: "adblock") else { c.removeAllContentRuleLists(); return }
        let hosts = ["doubleclick.net", "googlesyndication.com", "googleadservices.com", "adnxs.com", "taboola.com", "outbrain.com"]
        let rules = "[" + hosts.map { "{\"trigger\":{\"url-filter\":\"\($0.replacingOccurrences(of: ".", with: "[.]"))\"},\"action\":{\"type\":\"block\"}}" }.joined(separator: ",") + "]"
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "ads", encodedContentRuleList: rules) { l, _ in if let l { c.add(l) } }
    }
}
