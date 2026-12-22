import UIKit

/// Teclado remoto: liga a um site (WebSocket) para usares o teclado/rato de outro PC ou telemóvel no Desk.
/// Mensagens JSON recebidas: {"t":"peer","n":1} · {"t":"key","s":"a"} · {"t":"special","k":"Enter|Backspace|Tab|Escape|ArrowUp..."}
/// {"t":"move","dx":5,"dy":-3} · {"t":"down"} · {"t":"up"} · {"t":"click"} · {"t":"rclick"} · {"t":"scroll","dx":0,"dy":10}
final class RemoteLink: NSObject {
    static let shared = RemoteLink()
    private let d = UserDefaults.standard
    private var task: URLSessionWebSocketTask?
    private let streamer = ScreenStreamer()
    private(set) var status = "Desligado" { didSet { NotificationCenter.default.post(name: .remoteChanged, object: nil) } }
    var connected: Bool { task != nil }

    var host: String {
        get { d.string(forKey: "rhost") ?? "tecladodex.dcreated.workers.dev" }
        set { d.set(newValue.trimmingCharacters(in: .whitespaces), forKey: "rhost") }
    }
    var code: String {
        get {
            if let c = d.string(forKey: "rcode"), c.count == 6 { return c }
            let c = String(format: "%06d", Int.random(in: 0...999_999)); d.set(c, forKey: "rcode"); return c
        }
        set { d.set(newValue, forKey: "rcode") }
    }
    var auto: Bool { get { d.bool(forKey: "rauto") } set { d.set(newValue, forKey: "rauto") } }

    func newCode() {
        code = String(format: "%06d", Int.random(in: 0...999_999))
        if connected { connect() } else { NotificationCenter.default.post(name: .remoteChanged, object: nil) }
    }

    func connect() {
        disconnect(quiet: true)
        guard let url = URL(string: "wss://\(host)/ws?room=\(code)&role=device") else { status = "Endereço inválido"; return }
        let t = URLSession.shared.webSocketTask(with: url)
        task = t; t.resume(); status = "A ligar…"
        t.sendPing { [weak self] err in
            DispatchQueue.main.async {
                guard let s = self, s.task === t else { return }
                if err == nil { s.status = "Ligado — à espera do PC" } else { s.task = nil; s.status = "Falha na ligação" }
            }
        }
        listen(t)
    }

    func disconnect(quiet: Bool = false) {
        task?.cancel(with: .goingAway, reason: nil); task = nil; streamer.stop()
        if !quiet { status = "Desligado" }
    }

    func sendFrame(_ d: Data, done: @escaping () -> Void) {
        guard let t = task else { done(); return }
        t.send(.data(d)) { _ in DispatchQueue.main.async(execute: done) }
    }

    private func listen(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] res in
            DispatchQueue.main.async {
                guard let s = self, s.task === t else { return }
                switch res {
                case .failure: s.task = nil; s.streamer.stop(); s.status = "Ligação perdida"
                case .success(let m): s.handle(m); s.listen(t) }
            }
        }
    }

    private func handle(_ m: URLSessionWebSocketTask.Message) {
        var text: String?
        switch m { case .string(let s): text = s; case .data(let d): text = String(data: d, encoding: .utf8); @unknown default: break }
        guard let raw = text, let data = raw.data(using: .utf8),
              let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let kind = j["t"] as? String else { return }
        let v = Desktop.shared.view
        let dx = CGFloat(j["dx"] as? Double ?? 0), dy = CGFloat(j["dy"] as? Double ?? 0)
        switch kind {
        case "peer":
            let n = j["n"] as? Int ?? 0
            status = n > 0 ? "Ligado — PC ligado" : "Ligado — à espera do PC"
            if n == 0 { streamer.stop() }
        case "watch":   // o site pede o ecrã (ou deixa de pedir)
            if j["on"] as? Bool ?? false {
                streamer.start(fps: j["fps"] as? Int ?? 6, width: CGFloat(j["w"] as? Double ?? 960), quality: CGFloat(j["q"] as? Double ?? 0.55))
            } else { streamer.stop() }
        case "pos": if let v = v { v.setCursor(CGPoint(x: CGFloat(j["x"] as? Double ?? 0) * v.bounds.width, y: CGFloat(j["y"] as? Double ?? 0) * v.bounds.height)) }
        case "key": if let s = j["s"] as? String { v?.type(s) }
        case "special":
            let k = j["k"] as? String ?? ""
            if k == "Backspace" { v?.backspace() } else if k == "Enter" { v?.enter() } else { v?.special(k) }
        case "move": v?.moveCursor(dx, -dy)
        case "down": v?.mouseDown()
        case "up": v?.mouseUp()
        case "click": v?.click()
        case "rclick": v?.rightClick()
        case "scroll": v?.scroll(dx, dy)
        default: break }
    }
}

/// Envia o ecrã do Desk, em JPEG, para o site (só enquanto o site o pede).
final class ScreenStreamer {
    private var timer: Timer?
    private var busy = false
    private var width: CGFloat = 960, quality: CGFloat = 0.55

    func start(fps: Int, width: CGFloat, quality: CGFloat) {
        stop()
        self.width = min(1920, max(320, width)); self.quality = min(0.9, max(0.2, quality))
        timer = Timer.scheduledTimer(withTimeInterval: 1 / Double(min(12, max(1, fps))), repeats: true) { [weak self] _ in self?.tick() }
    }
    func stop() { timer?.invalidate(); timer = nil; busy = false }

    private func tick() {
        guard !busy, let v = Desktop.shared.view, v.window != nil else { return }
        busy = true
        let img = v.snapshot(width: width), q = quality
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let data = img.jpegData(compressionQuality: q) else { DispatchQueue.main.async { self?.busy = false }; return }
            DispatchQueue.main.async { RemoteLink.shared.sendFrame(data) { self?.busy = false } }
        }
    }
}
