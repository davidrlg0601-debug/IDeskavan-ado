import UIKit

enum FileStore {
    static let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let root = docs.appendingPathComponent("Ficheiros")
    static let trash = docs.appendingPathComponent("Lixeira")
    static let notes = root.appendingPathComponent("Notas")
    static let desktop = root.appendingPathComponent("Ambiente de Trabalho")
    static var importTarget = root
    /// Caminhos guardados sem a parte do contentor (muda quando a app é reinstalada).
    static func rel(_ u: URL) -> String { u.path.replacingOccurrences(of: docs.path, with: "") }
    static func abs(_ s: String) -> URL { URL(fileURLWithPath: docs.path + s) }
    static var clipboard: URL?
    static func prepare() {
        for u in [root, trash, notes, desktop] + ["Documentos", "Imagens", "PDFs"].map({ root.appendingPathComponent($0) }) {
            try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        }
    }
    static func unique(_ name: String, in dir: URL) -> URL {
        var u = dir.appendingPathComponent(name), n = 1
        let ext = (name as NSString).pathExtension, stem = (name as NSString).deletingPathExtension
        while FileManager.default.fileExists(atPath: u.path) { n += 1; u = dir.appendingPathComponent(ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)") }
        return u
    }
    static func isDir(_ u: URL) -> Bool { (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false }
    static func look(_ u: URL) -> (String, UIColor) {
        if isDir(u) { return ("folder.fill", .systemBlue) }
        switch u.pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "gif", "heic", "webp": return ("photo.fill", .systemPink)
        case "pdf": return ("doc.richtext.fill", .systemRed)
        case "txt", "md": return ("note.text", .systemYellow)
        case "docx", "doc": return ("doc.text.fill", UIColor(hex: 0x4C9AFF))
        case "xlsx", "csv": return ("tablecells.fill", UIColor(hex: 0x32D583))
        case "pptx": return ("play.rectangle.fill", UIColor(hex: 0xFF8A5C))
        case "html": return ("safari.fill", .systemTeal)
        case "mp4", "mov", "m4v": return ("film.fill", .systemPurple)
        case "mp3", "m4a", "wav": return ("music.note", .systemOrange)
        default: return ("doc.fill", .systemGray) }
    }
}

/// Gestor de ficheiros (e Lixeira, com trash = true). Os ficheiros também aparecem na app Ficheiros do iPhone > No meu iPhone > Desk.
final class FilesWindow: DeskWindow {
    override var appName: String { isTrash ? "Lixeira" : "Ficheiros" }
    var onOpen: ((URL) -> Void)?
    private let isTrash: Bool
    private var dir: URL
    private var items: [URL] = [], rows: [Tappable] = [], side: [(Tappable, URL)] = []
    private var selected: URL?, lastURL: URL?, lastTime = Date.distantPast
    private var renaming = false, typed = ""
    private let list = UIScrollView(), sidebar = UIView(), empty = UILabel()
    private var labels: [URL: UILabel] = [:]
    private var sideW: CGFloat { isTrash ? 0 : 150 }

    init(frame: CGRect, trash: Bool) {
        isTrash = trash; dir = trash ? FileStore.trash : FileStore.root
        super.init(kind: trash ? .trash : .files, frame: frame)
        body.addSubview(list); body.addSubview(sidebar)
        sidebar.backgroundColor = UIColor(white: 1, alpha: 0.04)
        empty.text = isTrash ? "A lixeira está vazia" : "Pasta vazia\nUsa o botão de importar"; empty.numberOfLines = 0; empty.textAlignment = .center
        empty.textColor = UIColor(white: 1, alpha: 0.35); empty.font = .systemFont(ofSize: 15)
        if isTrash {
            addTool("arrow.uturn.backward", "Restaurar") { [weak self] in self?.restoreItem() }
            addTool("xmark.circle", "Apagar", tint: .systemRed) { [weak self] in self?.deleteForever() }
            addTool("trash.slash", "Esvaziar", tint: .systemOrange) { [weak self] in self?.emptyTrash() }
        } else {
            addTool("chevron.left", "Voltar") { [weak self] in self?.up() }
            addTool("folder.badge.plus", "Nova pasta") { [weak self] in self?.newFolder() }
            addTool("pencil", "Renomear") { [weak self] in self?.startRename() }
            addTool("doc.on.doc", "Copiar") { [weak self] in FileStore.clipboard = self?.selected }
            addTool("doc.on.clipboard", "Colar") { [weak self] in self?.paste() }
            addTool("trash", "Lixeira", tint: .systemRed) { [weak self] in self?.moveToTrash() }
            addTool("square.and.arrow.down", "Importar", tint: .systemGreen) { Desktop.shared.importFiles?() }
            let places: [(String, String, URL)] = [("house.fill", "Início", FileStore.root), ("doc.fill", "Documentos", FileStore.root.appendingPathComponent("Documentos")),
                ("photo.fill", "Imagens", FileStore.root.appendingPathComponent("Imagens")), ("doc.richtext.fill", "PDFs", FileStore.root.appendingPathComponent("PDFs")), ("note.text", "Notas", FileStore.notes)]
            for (sym, name, url) in places {
                let t = Tappable(); t.layer.cornerRadius = 8; t.layer.cornerCurve = .continuous
                let i = UIImageView(image: UIImage(systemName: sym)); i.tintColor = .systemBlue; i.contentMode = .center; i.frame = CGRect(x: 6, y: 0, width: 26, height: 34)
                let l = UILabel(); l.text = name; l.textColor = .white; l.font = .systemFont(ofSize: 14); l.frame = CGRect(x: 38, y: 0, width: 100, height: 34)
                t.addSubview(i); t.addSubview(l); t.onTap = { [weak self] in self?.go(url) }
                sidebar.addSubview(t); side.append((t, url))
            }
        }
        NotificationCenter.default.addObserver(forName: .filesChanged, object: nil, queue: .main) { [weak self] _ in self?.reload() }
        reload()
    }
    required init?(coder: NSCoder) { fatalError() }

    func reload() {
        if !isTrash { FileStore.importTarget = dir }
        list.subviews.forEach { $0.removeFromSuperview() }; rows = []; labels = [:]
        items = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: .skipsHiddenFiles)) ?? [])
            .sorted { a, b in FileStore.isDir(a) != FileStore.isDir(b) ? FileStore.isDir(a) : a.lastPathComponent.localizedCaseInsensitiveCompare(b.lastPathComponent) == .orderedAscending }
        titleLabel.text = isTrash ? "Lixeira" : (dir == FileStore.root ? "Ficheiros" : dir.lastPathComponent)
        if items.isEmpty { list.addSubview(empty) }
        for u in items {
            let r = Tappable(); r.layer.cornerRadius = 8; r.layer.cornerCurve = .continuous; r.onTap = { [weak self] in self?.tap(u) }
            let (sym, col) = FileStore.look(u)
            let ic = UIImageView(image: UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular))); ic.tintColor = col; ic.contentMode = .center; ic.frame = CGRect(x: 10, y: 6, width: 32, height: 32)
            let n = UILabel(); n.text = u.lastPathComponent; n.textColor = .white; n.font = .systemFont(ofSize: 15); n.tag = 1
            let sz = UILabel(); sz.textColor = .secondaryLabel; sz.font = .systemFont(ofSize: 13); sz.textAlignment = .right; sz.tag = 2
            let bytes = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            sz.text = FileStore.isDir(u) ? "—" : ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
            [ic, n, sz].forEach { r.addSubview($0) }
            labels[u] = n; list.addSubview(r); rows.append(r)
        }
        paint(); setNeedsLayout()
    }

    private func paint() {
        for (i, r) in rows.enumerated() { r.backgroundColor = items[i] == selected ? UIColor.systemBlue.withAlphaComponent(0.4) : .clear }
        for (t, u) in side { t.backgroundColor = u == dir ? UIColor.systemBlue.withAlphaComponent(0.35) : .clear }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        sidebar.frame = CGRect(x: 0, y: 0, width: sideW, height: body.bounds.height)
        for (i, s) in side.enumerated() { s.0.frame = CGRect(x: 8, y: 10 + CGFloat(i) * 38, width: sideW - 16, height: 34) }
        list.frame = CGRect(x: sideW, y: 0, width: body.bounds.width - sideW, height: body.bounds.height)
        empty.frame = CGRect(x: 0, y: 60, width: list.bounds.width, height: 60)
        for (i, r) in rows.enumerated() {
            r.frame = CGRect(x: 8, y: 8 + CGFloat(i) * 44, width: list.bounds.width - 16, height: 44)
            r.viewWithTag(1)?.frame = CGRect(x: 52, y: 0, width: max(40, r.bounds.width - 170), height: 44)
            r.viewWithTag(2)?.frame = CGRect(x: r.bounds.width - 110, y: 0, width: 98, height: 44)
        }
        list.contentSize = CGSize(width: list.bounds.width, height: 96 + CGFloat(rows.count) * 44)
    }

    private func tap(_ u: URL) {
        let now = Date()
        if lastURL == u, now.timeIntervalSince(lastTime) < 0.5 { lastURL = nil; open(u); return }
        lastURL = u; lastTime = now; renaming = false; selected = u; paint()
    }
    private func open(_ u: URL) { if FileStore.isDir(u) { go(u) } else { onOpen?(u) } }
    override func openFile(_ u: URL) { if FileStore.isDir(u) { go(u) } }
    override var sessionState: [String: String] { ["dir": FileStore.rel(dir)] }
    override func restoreSession(_ s: [String: String]) { if let d = s["dir"], FileStore.isDir(FileStore.abs(d)) { go(FileStore.abs(d)) } }
    func go(_ u: URL) { dir = u; selected = nil; reload() }
    private func up() { if dir != FileStore.root { go(dir.deletingLastPathComponent()) } }
    private func newFolder() {
        let u = FileStore.unique("Nova pasta", in: dir)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: false)
        reload(); selected = u; paint()
    }
    private func paste() {
        guard let c = FileStore.clipboard else { return }
        let d = FileStore.unique(c.lastPathComponent, in: dir)
        try? FileManager.default.copyItem(at: c, to: d); reload(); selected = d; paint()
    }
    private func moveToTrash() {
        guard let s = selected else { return }
        try? FileManager.default.moveItem(at: s, to: FileStore.unique(s.lastPathComponent, in: FileStore.trash))
        selected = nil; NotificationCenter.default.post(name: .filesChanged, object: nil)
    }
    private func restoreItem() {
        guard let s = selected else { return }
        try? FileManager.default.moveItem(at: s, to: FileStore.unique(s.lastPathComponent, in: FileStore.root))
        selected = nil; NotificationCenter.default.post(name: .filesChanged, object: nil)
    }
    private func deleteForever() {
        guard let s = selected else { return }
        try? FileManager.default.removeItem(at: s); selected = nil; NotificationCenter.default.post(name: .filesChanged, object: nil)
    }
    private func emptyTrash() {
        for u in items { try? FileManager.default.removeItem(at: u) }
        selected = nil; NotificationCenter.default.post(name: .filesChanged, object: nil)
    }
    private func startRename() { if let s = selected { renaming = true; typed = s.lastPathComponent; showName() } }
    private func showName() { if let s = selected { labels[s]?.text = renaming ? typed + "│" : s.lastPathComponent } }

    override func blur() { if renaming { renaming = false; reload() } }
    override func keyType(_ s: String) { if renaming { typed += s; showName() } }
    override func keyBackspace() { if renaming { _ = typed.popLast(); showName() } }
    override func keyEnter() {
        guard let s = selected else { return }
        if renaming {
            renaming = false
            let d = dir.appendingPathComponent(typed)
            if !typed.isEmpty, d != s { try? FileManager.default.moveItem(at: s, to: d); selected = d }
            reload()
        } else { open(s) }
    }
    override func keySpecial(_ k: String) {
        guard !items.isEmpty, !renaming else { return }
        let i = selected.flatMap { items.firstIndex(of: $0) } ?? -1
        if k == "ArrowDown" { selected = items[min(i + 1, items.count - 1)] } else if k == "ArrowUp" { selected = items[max(i - 1, 0)] }
        paint()
    }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        let maxY = max(0, list.contentSize.height - list.bounds.height)
        list.contentOffset.y = min(max(0, list.contentOffset.y - y * 30), maxY)
    }
}
