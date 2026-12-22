import UIKit
import WebKit

/// Mostra o documento tal como ele é (layout, tipos de letra, tabelas, imagens) com o visualizador do iOS.
final class DocViewer: UIView {
    let web: WKWebView
    private var last: URL?
    override init(frame: CGRect) {
        web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.14, alpha: 1)
        web.isOpaque = false; web.backgroundColor = .clear; web.scrollView.backgroundColor = .clear
        addSubview(web)
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ data: Data, ext: String) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("desk-view", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let l = last { try? FileManager.default.removeItem(at: l) }
        let u = dir.appendingPathComponent(UUID().uuidString + "." + ext)
        guard (try? data.write(to: u)) != nil else { return }
        last = u; web.loadFileURL(u, allowingReadAccessTo: dir)
    }
    override func layoutSubviews() { super.layoutSubviews(); web.frame = bounds }
    func scroll(_ y: CGFloat) {
        let s = findScroll(web) ?? web.scrollView
        let m = max(0, s.contentSize.height - s.bounds.height)
        s.contentOffset.y = min(max(0, s.contentOffset.y - y * 30), m)
    }
}

/// Base comum ao Word e ao PowerPoint: lista de parágrafos editáveis (clica num, escreve; Enter cria novo; Backspace em vazio apaga).
class ParaEditor: DeskWindow {
    var doc: TextDoc?
    var texts: [String] = [], sel: Int?, buffer = ""
    var rows: [Tappable] = []
    let host = UIView()
    var zoom: CGFloat = 1
    private var pending = false

    func font(_ i: Int) -> UIFont { .systemFont(ofSize: 15 * zoom) }

    func loadParas() {
        guard let d = doc else { texts = []; sel = nil; rebuild(); return }
        texts = d.paragraphs().map { d.text(of: $0) }
        sel = nil; rebuild()
    }
    func rebuild() {
        rows.forEach { $0.removeFromSuperview() }; rows = []
        for i in 0..<texts.count {
            let r = Tappable(); let l = UILabel(); l.numberOfLines = 0; l.textColor = .black; l.tag = 1
            r.addSubview(l); r.layer.cornerRadius = 4; r.onTap = { [weak self] in self?.select(i) }
            host.addSubview(r); rows.append(r)
        }
        restyle(); setNeedsLayout()
    }
    func restyle() {
        for (i, r) in rows.enumerated() where i < texts.count {
            let l = r.viewWithTag(1) as? UILabel
            l?.font = font(i); l?.text = i == sel ? buffer + "│" : texts[i]
            r.backgroundColor = i == sel ? UIColor(red: 0.84, green: 0.91, blue: 1, alpha: 1) : .clear
        }
    }
    func layoutRows(width: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        for r in rows {
            guard let l = r.viewWithTag(1) as? UILabel else { continue }
            let h = max(28 * zoom, l.sizeThatFits(CGSize(width: width - 16, height: .greatestFiniteMagnitude)).height + 10)
            r.frame = CGRect(x: 0, y: y, width: width, height: h); l.frame = CGRect(x: 8, y: 5, width: width - 16, height: h - 10); y += h
        }
        return y
    }

    func commit() { if pending, let s = sel, s < texts.count { doc?.setText(texts[s], at: s); pending = false } }
    func select(_ i: Int) { commit(); guard i < texts.count else { return }; sel = i; buffer = texts[i]; restyle(); setNeedsLayout() }
    func reloadKeeping(_ i: Int) {
        loadParas()
        if !texts.isEmpty { let k = min(max(0, i), texts.count - 1); sel = k; buffer = texts[k] }
        restyle(); setNeedsLayout()
    }
    func insertAfterSel() { commit(); guard let i = sel, doc != nil else { return }; doc?.insertParagraph(after: i, text: ""); reloadKeeping(i + 1) }
    func deleteSel() { commit(); guard let i = sel, doc != nil else { return }; doc?.deleteParagraph(at: i); reloadKeeping(i - 1) }

    override func keyType(_ s: String) {
        guard let i = sel, i < texts.count else { return }
        buffer += s; texts[i] = buffer; pending = true; restyle(); setNeedsLayout()
    }
    override func keyBackspace() {
        guard let i = sel, i < texts.count else { return }
        if buffer.isEmpty { deleteSel() } else { buffer.removeLast(); texts[i] = buffer; pending = true; restyle(); setNeedsLayout() }
    }
    override func keyEnter() { if sel != nil { insertAfterSel() } }
    override func keySpecial(_ k: String) {
        guard let i = sel else { return }
        if k == "ArrowDown" { select(min(i + 1, texts.count - 1)) } else if k == "ArrowUp" { select(max(i - 1, 0)) }
    }
}

// MARK: - Word (.docx)
final class WordWindow: ParaEditor {
    override var appName: String { "Word" }
    private var zip: ZipArchive?, url: URL?, heads: [Bool] = [], bolds: [Bool] = [], italics: [Bool] = []
    private let viewer = DocViewer()
    private var rendered = true
    private var modeTool: Tappable?
    private let sc = UIScrollView(), page = UIView()
    private let welcome = WelcomeView(kind: .word, ext: "docx", newTitle: "Novo documento")

    init(frame: CGRect) {
        super.init(kind: .word, frame: frame)
        titleLabel.text = "Word"
        body.backgroundColor = UIColor(white: 0.14, alpha: 1)
        page.backgroundColor = .white; page.layer.cornerRadius = 4; page.layer.shadowOpacity = 0.4; page.layer.shadowRadius = 12
        body.addSubview(viewer); body.addSubview(sc); sc.addSubview(page); page.addSubview(host); body.addSubview(welcome)
        welcome.onNew = { [weak self] in self?.newDoc() }; welcome.onOpen = { [weak self] u in self?.openFile(u) }; welcome.refresh()
        addTool("doc.badge.plus", "Novo") { [weak self] in self?.newDoc() }
        modeTool = addTool("pencil", "Editar") { [weak self] in self?.toggleMode() }
        addTool("square.and.arrow.down.fill", "Guardar", tint: .systemGreen) { [weak self] in self?.save() }
        addTool("bold", "Negrito") { [weak self] in self?.fmt("b") }
        addTool("italic", "Itálico") { [weak self] in self?.fmt("i") }
        addTool("underline", "Sublinhado") { [weak self] in self?.fmt("u") }
        addTool("text.insert", "Parágrafo") { [weak self] in self?.edit { $0.insertAfterSel() } }
        addTool("text.badge.minus", "Apagar", tint: .systemRed) { [weak self] in self?.edit { $0.deleteSel() } }
        setToolsHidden(true)
        NotificationCenter.default.addObserver(forName: .filesChanged, object: nil, queue: .main) { [weak self] _ in self?.welcome.refresh() }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func openFile(_ u: URL) {
        guard let d = try? Data(contentsOf: u), let z = ZipArchive(data: d), let x = z.readString("word/document.xml") else { return }
        zip = z; url = u; doc = TextDoc(xml: x, p: "w:p", t: "w:t", preserve: true); finish()
    }
    override var sessionState: [String: String] { url.map { ["file": FileStore.rel($0)] } ?? [:] }
    override func restoreSession(_ s: [String: String]) { if let f = s["file"], FileManager.default.fileExists(atPath: FileStore.abs(f).path) { openFile(FileStore.abs(f)) } }
    private func newDoc() {
        guard let z = ZipArchive.template("docx"), let x = z.readString("word/document.xml") else { return }
        zip = z; url = nil; doc = TextDoc(xml: x, p: "w:p", t: "w:t", preserve: true); finish()
    }
    private func finish() {
        titleLabel.text = url?.lastPathComponent ?? "Documento novo"
        loadParas(); setToolsHidden(false); rendered = true; syncMode(); refreshView(); setNeedsLayout()
    }
    private func syncMode() { if let t = modeTool { setTool(t, title: rendered ? "Editar" : "Ver", symbol: rendered ? "pencil" : "eye") } }
    private func toggleMode() { rendered.toggle(); syncMode(); if rendered { refreshView() }; setNeedsLayout() }
    private func ensureEditing() { if rendered { rendered = false; syncMode(); setNeedsLayout() } }
    private func edit(_ f: (ParaEditor) -> Void) { ensureEditing(); f(self) }
    private func fmt(_ n: String) { ensureEditing(); commit(); guard let i = sel else { return }; doc?.toggleFormat(n, at: i); reloadKeeping(i) }
    private func refreshView() {
        guard rendered, let z = zip, let d = doc else { return }
        commit(); z.set("word/document.xml", string: d.xml); viewer.show(z.data(), ext: "docx")
    }
    override func loadParas() {
        super.loadParas()
        guard let d = doc else { heads = []; bolds = []; italics = []; return }
        let ps = d.paragraphs()
        heads = ps.map { d.isHeading($0) }
        bolds = ps.map { d.xml[$0].contains("<w:b/>") }
        italics = ps.map { d.xml[$0].contains("<w:i/>") }
    }
    override func font(_ i: Int) -> UIFont {
        if i < heads.count && heads[i] { return .systemFont(ofSize: 24 * zoom, weight: .bold) }
        if i < bolds.count && bolds[i] { return .systemFont(ofSize: 15 * zoom, weight: .bold) }
        if i < italics.count && italics[i] { return .italicSystemFont(ofSize: 15 * zoom) }
        return .systemFont(ofSize: 15 * zoom)
    }
    override func keyType(_ s: String) { if !rendered { super.keyType(s) } }
    override func keyBackspace() { if !rendered { super.keyBackspace() } }
    override func keyEnter() { if !rendered { super.keyEnter() } }

    private func save() {
        commit()
        guard let z = zip, let d = doc else { return }
        z.set("word/document.xml", string: d.xml)
        let u = url ?? FileStore.unique("Documento.docx", in: FileStore.root.appendingPathComponent("Documentos"))
        try? z.data().write(to: u); url = u; titleLabel.text = u.lastPathComponent
        NotificationCenter.default.post(name: .filesChanged, object: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        welcome.frame = body.bounds; welcome.isHidden = doc != nil
        viewer.frame = body.bounds; viewer.isHidden = doc == nil || !rendered
        sc.frame = body.bounds; sc.isHidden = doc == nil || rendered
        let w = min(max(300, sc.bounds.width - 60), 820)
        let h = layoutRows(width: w - 60)
        host.frame = CGRect(x: 30, y: 24, width: w - 60, height: h)
        page.frame = CGRect(x: (sc.bounds.width - w) / 2, y: 24, width: w, height: max(h + 48, w * 1.2))
        sc.contentSize = CGSize(width: sc.bounds.width, height: page.frame.maxY + 110)
    }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        if rendered { viewer.scroll(y); return }
        let m = max(0, sc.contentSize.height - sc.bounds.height)
        sc.contentOffset.y = min(max(0, sc.contentOffset.y - y * 30), m)
    }
}

// MARK: - PowerPoint (.pptx)
final class PptxWindow: ParaEditor {
    override var appName: String { "PowerPoint" }
    private var zip: ZipArchive?, url: URL?, slides: [String] = [], cur = 0
    private let viewer = DocViewer()
    private var rendered = true
    private var modeTool: Tappable?
    private let list = UIScrollView(), card = UIView()
    private var thumbs: [Tappable] = []
    private let welcome = WelcomeView(kind: .ppt, ext: "pptx", newTitle: "Nova apresentação")

    init(frame: CGRect) {
        super.init(kind: .ppt, frame: frame)
        titleLabel.text = "PowerPoint"
        body.backgroundColor = UIColor(white: 0.14, alpha: 1)
        list.backgroundColor = UIColor(white: 0.1, alpha: 1)
        card.backgroundColor = .white; card.layer.cornerRadius = 6; card.layer.shadowOpacity = 0.4; card.layer.shadowRadius = 14
        body.addSubview(list); body.addSubview(card); card.addSubview(host); body.addSubview(viewer); body.addSubview(welcome)
        welcome.onNew = { [weak self] in self?.newDeck() }; welcome.onOpen = { [weak self] u in self?.openFile(u) }; welcome.refresh()
        addTool("rectangle.badge.plus", "Novo") { [weak self] in self?.newDeck() }
        modeTool = addTool("pencil", "Editar") { [weak self] in self?.toggleMode() }
        addTool("square.and.arrow.down.fill", "Guardar", tint: .systemGreen) { [weak self] in self?.save() }
        addTool("chevron.left", "Anterior") { [weak self] in self?.step(-1) }
        addTool("chevron.right", "Seguinte") { [weak self] in self?.step(1) }
        addTool("text.insert", "Linha") { [weak self] in self?.edit { $0.insertAfterSel() } }
        addTool("eraser", "Limpar", tint: .systemRed) { [weak self] in self?.edit { $0.deleteSel() } }
        setToolsHidden(true)
        NotificationCenter.default.addObserver(forName: .filesChanged, object: nil, queue: .main) { [weak self] _ in self?.welcome.refresh() }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func openFile(_ u: URL) {
        guard let d = try? Data(contentsOf: u), let z = ZipArchive(data: d) else { return }
        zip = z; url = u; setup()
    }
    override var sessionState: [String: String] { url.map { ["file": FileStore.rel($0)] } ?? [:] }
    override func restoreSession(_ s: [String: String]) { if let f = s["file"], FileManager.default.fileExists(atPath: FileStore.abs(f).path) { openFile(FileStore.abs(f)) } }
    private func newDeck() { guard let z = ZipArchive.template("pptx") else { return }; zip = z; url = nil; setup() }

    private func setup() {
        guard let z = zip else { return }
        slides = z.names().filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
            .sorted { (Int($0.filter { $0.isNumber }) ?? 0) < (Int($1.filter { $0.isNumber }) ?? 0) }
        guard !slides.isEmpty else { return }
        titleLabel.text = url?.lastPathComponent ?? "Apresentação nova"
        thumbs.forEach { $0.removeFromSuperview() }; thumbs = []
        for (i, name) in slides.enumerated() {
            let d = TextDoc(xml: z.readString(name) ?? "", p: "a:p", t: "a:t", preserve: false)
            let first = d.paragraphs().map { d.text(of: $0) }.first { !$0.isEmpty } ?? "(vazio)"
            let t = Tappable(); t.layer.cornerRadius = 8; t.layer.cornerCurve = .continuous
            let l = UILabel(); l.text = "\(i + 1)  " + first; l.numberOfLines = 2; l.font = .systemFont(ofSize: 12, weight: .medium); l.textColor = .white; l.tag = 1; t.addSubview(l)
            t.onTap = { [weak self] in self?.goTo(i) }; list.addSubview(t); thumbs.append(t)
        }
        setToolsHidden(false); cur = -1; goTo(0)
        rendered = true; syncMode(); refreshView()
    }
    private func syncMode() { if let t = modeTool { setTool(t, title: rendered ? "Editar" : "Ver", symbol: rendered ? "pencil" : "eye") } }
    private func toggleMode() { rendered.toggle(); syncMode(); if rendered { refreshView() }; setNeedsLayout() }
    private func ensureEditing() { if rendered { rendered = false; syncMode(); setNeedsLayout() } }
    private func edit(_ f: (ParaEditor) -> Void) { ensureEditing(); f(self) }
    private func step(_ d: Int) { ensureEditing(); let n = cur + d; if n >= 0, n < slides.count { goTo(n) } }
    private func refreshView() {
        guard rendered, let z = zip else { return }
        flush(); viewer.show(z.data(), ext: "pptx")
    }
    override func keyType(_ s: String) { if !rendered { super.keyType(s) } }
    override func keyBackspace() { if !rendered { super.keyBackspace() } }
    override func keyEnter() { if !rendered { super.keyEnter() } }
    private func flush() { if let d = doc, let z = zip, cur >= 0, cur < slides.count { commit(); z.set(slides[cur], string: d.xml) } }
    private func goTo(_ i: Int) {
        flush(); cur = i
        doc = TextDoc(xml: zip?.readString(slides[i]) ?? "", p: "a:p", t: "a:t", preserve: false)
        loadParas()
        for (k, t) in thumbs.enumerated() { t.backgroundColor = k == i ? UIColor.systemBlue.withAlphaComponent(0.45) : UIColor(white: 1, alpha: 0.07) }
        setNeedsLayout()
    }
    override func font(_ i: Int) -> UIFont { i == 0 ? .systemFont(ofSize: 26 * zoom, weight: .bold) : .systemFont(ofSize: 17 * zoom) }

    private func save() {
        flush()
        guard let z = zip else { return }
        let u = url ?? FileStore.unique("Apresentação.pptx", in: FileStore.root.appendingPathComponent("Documentos"))
        try? z.data().write(to: u); url = u; titleLabel.text = u.lastPathComponent
        NotificationCenter.default.post(name: .filesChanged, object: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let has = !slides.isEmpty
        welcome.frame = body.bounds; welcome.isHidden = has
        viewer.frame = body.bounds; viewer.isHidden = !has || !rendered
        list.isHidden = !has || rendered; card.isHidden = !has || rendered
        list.frame = CGRect(x: 0, y: 0, width: 160, height: body.bounds.height)
        for (i, t) in thumbs.enumerated() { t.frame = CGRect(x: 8, y: 10 + CGFloat(i) * 56, width: 144, height: 50); t.viewWithTag(1)?.frame = CGRect(x: 8, y: 0, width: 128, height: 50) }
        list.contentSize = CGSize(width: 160, height: 20 + CGFloat(thumbs.count) * 56 + 90)
        let avail = body.bounds.width - 160 - 40, cw = min(max(240, avail), 900)
        let h = layoutRows(width: cw - 48)
        host.frame = CGRect(x: 24, y: 20, width: cw - 48, height: h)
        card.frame = CGRect(x: 160 + (body.bounds.width - 160 - cw) / 2, y: 24, width: cw, height: max(h + 40, cw * 9 / 16))
    }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        if rendered { viewer.scroll(y); return }
        let m = max(0, list.contentSize.height - list.bounds.height)
        list.contentOffset.y = min(max(0, list.contentOffset.y - y * 30), m)
    }
}

// MARK: - Excel (.xlsx)
final class GridView: UIView {
    var text: (Int, Int) -> String = { _, _ in "" }
    var rows = 40, cols = 12, selR = 1, selC = 1
    var z: CGFloat = 1 { didSet { setNeedsDisplay() } }
    var cw: CGFloat { 96 * z }
    var ch: CGFloat { 28 * z }
    var hw: CGFloat { 48 * z }
    var hh: CGFloat { 28 * z }
    var size: CGSize { CGSize(width: hw + CGFloat(cols) * cw, height: hh + CGFloat(rows) * ch) }
    override init(frame: CGRect) { super.init(frame: frame); backgroundColor = .white; contentMode = .redraw }
    required init?(coder: NSCoder) { fatalError() }

    func cell(at p: CGPoint) -> (Int, Int)? {
        guard p.x >= hw, p.y >= hh else { return nil }
        let c = Int((p.x - hw) / cw) + 1, r = Int((p.y - hh) / ch) + 1
        return r <= rows && c <= cols ? (r, c) : nil
    }
    func rect(_ r: Int, _ c: Int) -> CGRect { CGRect(x: hw + CGFloat(c - 1) * cw, y: hh + CGFloat(r - 1) * ch, width: cw, height: ch) }

    override func draw(_ rect0: CGRect) {
        guard let g = UIGraphicsGetCurrentContext() else { return }
        let r0 = max(1, Int((rect0.minY - hh) / ch)), r1 = min(rows, Int((rect0.maxY - hh) / ch) + 1)
        let c0 = max(1, Int((rect0.minX - hw) / cw)), c1 = min(cols, Int((rect0.maxX - hw) / cw) + 1)
        let font = UIFont.systemFont(ofSize: 13 * z), hfont = UIFont.systemFont(ofSize: 12 * z, weight: .semibold)
        UIColor(white: 0.94, alpha: 1).setFill()
        g.fill(CGRect(x: 0, y: 0, width: bounds.width, height: hh)); g.fill(CGRect(x: 0, y: 0, width: hw, height: bounds.height))
        guard r0 <= r1, c0 <= c1 else { return }
        UIColor(white: 0.85, alpha: 1).setStroke(); g.setLineWidth(0.5)
        for r in r0...r1 { let y = hh + CGFloat(r) * ch; g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: bounds.width, y: y)) }
        for c in c0...c1 { let x = hw + CGFloat(c) * cw; g.move(to: CGPoint(x: x, y: 0)); g.addLine(to: CGPoint(x: x, y: bounds.height)) }
        g.strokePath()
        let center = NSMutableParagraphStyle(); center.alignment = .center
        for c in c0...c1 {
            let on = c == selC
            if on { UIColor(red: 0.8, green: 0.9, blue: 1, alpha: 1).setFill(); g.fill(CGRect(x: hw + CGFloat(c - 1) * cw, y: 0, width: cw, height: hh)) }
            (Ref.name(c) as NSString).draw(in: CGRect(x: hw + CGFloat(c - 1) * cw, y: (hh - hfont.lineHeight) / 2, width: cw, height: hfont.lineHeight),
                withAttributes: [.font: hfont, .foregroundColor: UIColor.darkGray, .paragraphStyle: center])
        }
        for r in r0...r1 {
            let y = hh + CGFloat(r - 1) * ch
            if r == selR { UIColor(red: 0.8, green: 0.9, blue: 1, alpha: 1).setFill(); g.fill(CGRect(x: 0, y: y, width: hw, height: ch)) }
            ("\(r)" as NSString).draw(in: CGRect(x: 0, y: y + (ch - hfont.lineHeight) / 2, width: hw, height: hfont.lineHeight),
                withAttributes: [.font: hfont, .foregroundColor: UIColor.darkGray, .paragraphStyle: center])
            for c in c0...c1 {
                let s = text(r, c); if s.isEmpty { continue }
                let rr = rect(r, c), para = NSMutableParagraphStyle(); para.lineBreakMode = .byClipping
                para.alignment = Double(s) != nil ? .right : .left
                g.saveGState(); g.clip(to: rr.insetBy(dx: 1, dy: 1))
                (s as NSString).draw(in: CGRect(x: rr.minX + 5, y: rr.minY + (ch - font.lineHeight) / 2, width: cw - 10, height: font.lineHeight),
                    withAttributes: [.font: font, .foregroundColor: UIColor.black, .paragraphStyle: para])
                g.restoreGState()
            }
        }
        UIColor.systemBlue.setStroke(); g.setLineWidth(2); g.stroke(rect(selR, selC).insetBy(dx: 1, dy: 1))
    }
}

final class XlsxWindow: DeskWindow {
    override var appName: String { "Excel" }
    private var zip: ZipArchive?, url: URL?, sheetPath = "", sheetXML = ""
    private var model = SheetModel()
    private let sc = UIScrollView(), grid = GridView(), fx = UILabel()
    private let welcome = WelcomeView(kind: .excel, ext: "xlsx", newTitle: "Nova folha de cálculo")
    private var selR = 1, selC = 1, editing = false, buffer = "", loaded = false
    private let viewer = DocViewer()
    private var rendered = true
    private var modeTool: Tappable?
    private static var clip = ""

    init(frame: CGRect) {
        super.init(kind: .excel, frame: frame)
        titleLabel.text = "Excel"
        body.backgroundColor = .white
        fx.backgroundColor = UIColor(white: 0.96, alpha: 1); fx.textColor = .black; fx.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        body.addSubview(viewer); body.addSubview(sc); sc.addSubview(grid); body.addSubview(fx); body.addSubview(welcome)
        sc.contentInset.bottom = 90
        grid.text = { [weak self] r, c in
            guard let s = self else { return "" }
            if s.editing && r == s.selR && c == s.selC { return s.buffer + "│" }
            return s.model.display(r, c)
        }
        welcome.onNew = { [weak self] in self?.newSheet() }; welcome.onOpen = { [weak self] u in self?.openFile(u) }; welcome.refresh()
        addTool("doc.badge.plus", "Novo") { [weak self] in self?.newSheet() }
        modeTool = addTool("pencil", "Editar") { [weak self] in self?.toggleMode() }
        addTool("square.and.arrow.down.fill", "Guardar", tint: .systemGreen) { [weak self] in self?.save() }
        addTool("sum", "Soma") { [weak self] in self?.ensureEditing(); self?.autoSum() }
        addTool("doc.on.doc", "Copiar") { [weak self] in self?.ensureEditing(); if let s = self { XlsxWindow.clip = s.model.raw(s.selR, s.selC) } }
        addTool("doc.on.clipboard", "Colar") { [weak self] in self?.ensureEditing(); self?.pasteCell() }
        addTool("eraser", "Limpar", tint: .systemRed) { [weak self] in self?.ensureEditing(); self?.editing = false; self?.model.set(self?.selR ?? 1, self?.selC ?? 1, ""); self?.refresh() }
        setToolsHidden(true)
        NotificationCenter.default.addObserver(forName: .filesChanged, object: nil, queue: .main) { [weak self] _ in self?.welcome.refresh() }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func openFile(_ u: URL) {
        guard let d = try? Data(contentsOf: u), let z = ZipArchive(data: d) else { return }
        zip = z; url = u; load()
    }
    override var sessionState: [String: String] { url.map { ["file": FileStore.rel($0)] } ?? [:] }
    override func restoreSession(_ s: [String: String]) { if let f = s["file"], FileManager.default.fileExists(atPath: FileStore.abs(f).path) { openFile(FileStore.abs(f)) } }
    private func newSheet() { guard let z = ZipArchive.template("xlsx") else { return }; zip = z; url = nil; load() }
    private func load() {
        guard let z = zip, let path = z.names().filter({ $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }).sorted().first,
              let xml = z.readString(path) else { return }
        sheetPath = path; sheetXML = xml
        model = SheetModel.load(sheet: xml, shared: z.readString("xl/sharedStrings.xml"))
        grid.rows = max(model.maxRow + 15, 40); grid.cols = min(26, max(model.maxCol + 3, 12))
        selR = 1; selC = 1; editing = false; loaded = true
        titleLabel.text = url?.lastPathComponent ?? "Folha nova"
        rendered = true; syncMode(); setToolsHidden(false); refresh(); refreshView(); setNeedsLayout()
    }
    private func syncMode() { if let t = modeTool { setTool(t, title: rendered ? "Editar" : "Ver", symbol: rendered ? "pencil" : "eye") } }
    private func toggleMode() { rendered.toggle(); syncMode(); if rendered { refreshView() }; setNeedsLayout() }
    private func ensureEditing() { if rendered { rendered = false; syncMode(); setNeedsLayout() } }
    private func pasteCell() { commit(); model.set(selR, selC, XlsxWindow.clip); refresh() }
    private func refreshView() {
        guard rendered, let z = zip else { return }
        commit(); sheetXML = model.apply(to: sheetXML); z.set(sheetPath, string: sheetXML); viewer.show(z.data(), ext: "xlsx")
    }

    private func refresh() {
        fx.text = "  \(Ref.name(selC))\(selR)    ƒ  " + (editing ? buffer : model.raw(selR, selC))
        grid.selR = selR; grid.selC = selC; grid.setNeedsDisplay()
        sc.scrollRectToVisible(grid.rect(selR, selC).insetBy(dx: -grid.cw, dy: -grid.ch), animated: false)
    }
    private func commit() { if editing { model.set(selR, selC, buffer); editing = false } }
    private func move(_ dr: Int, _ dc: Int) {
        commit(); selR = max(1, selR + dr); selC = min(max(1, selC + dc), 26)
        if selR > grid.rows { grid.rows = selR + 10; setNeedsLayout() }
        if selC > grid.cols { grid.cols = selC; setNeedsLayout() }
        refresh()
    }
    private func autoSum() {
        commit(); var top = selR - 1
        while top >= 1, let v = model.cells[top]?[selC], v.t == nil, Double(v.v ?? "") != nil { top -= 1 }
        if top < selR - 1 { model.set(selR, selC, "=SUM(\(Ref.name(selC))\(top + 1):\(Ref.name(selC))\(selR - 1))") }
        refresh()
    }

    private func save() {
        commit()
        guard let z = zip else { return }
        sheetXML = model.apply(to: sheetXML); z.set(sheetPath, string: sheetXML)
        // Sem cadeia de cálculo antiga: o Excel recalcula tudo ao abrir.
        if z.names().contains("xl/calcChain.xml") {
            z.entries.removeAll { $0.name == "xl/calcChain.xml" }
            if var ct = z.readString("[Content_Types].xml"), let r = ct.range(of: "calcChain.xml"),
               let a = ct.range(of: "<Override", options: .backwards, range: ct.startIndex..<r.lowerBound), let b = ct.range(of: "/>", range: r.upperBound..<ct.endIndex) {
                ct.removeSubrange(a.lowerBound..<b.upperBound); z.set("[Content_Types].xml", string: ct) }
            if var rel = z.readString("xl/_rels/workbook.xml.rels"), let r = rel.range(of: "calcChain.xml"),
               let a = rel.range(of: "<Relationship ", options: .backwards, range: rel.startIndex..<r.lowerBound), let b = rel.range(of: "/>", range: r.upperBound..<rel.endIndex) {
                rel.removeSubrange(a.lowerBound..<b.upperBound); z.set("xl/_rels/workbook.xml.rels", string: rel) }
        }
        let u = url ?? FileStore.unique("Folha.xlsx", in: FileStore.root.appendingPathComponent("Documentos"))
        try? z.data().write(to: u); url = u; titleLabel.text = u.lastPathComponent
        NotificationCenter.default.post(name: .filesChanged, object: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        welcome.frame = body.bounds; welcome.isHidden = loaded
        viewer.frame = body.bounds; viewer.isHidden = !loaded || !rendered
        sc.isHidden = !loaded || rendered; fx.isHidden = !loaded || rendered
        fx.frame = CGRect(x: 0, y: 0, width: body.bounds.width, height: 34)
        sc.frame = CGRect(x: 0, y: 34, width: body.bounds.width, height: max(0, body.bounds.height - 34))
        grid.frame = CGRect(origin: .zero, size: grid.size); sc.contentSize = grid.size; grid.setNeedsDisplay()
    }

    override func contentClick(_ p: CGPoint) {
        guard !rendered else { return }
        let q = grid.convert(p, from: self)
        if let (r, c) = grid.cell(at: q) { commit(); selR = r; selC = c; refresh() }
    }
    override func keyType(_ s: String) { guard loaded, !rendered else { return }; if !editing { editing = true; buffer = "" }; buffer += s; refresh() }
    override func keyBackspace() {
        guard loaded, !rendered else { return }
        if editing { _ = buffer.popLast() } else { model.set(selR, selC, "") }
        refresh()
    }
    override func keyEnter() { if loaded && !rendered { move(1, 0) } }
    override func keySpecial(_ k: String) {
        switch k { case "ArrowDown": move(1, 0); case "ArrowUp": move(-1, 0); case "ArrowLeft": move(0, -1); case "ArrowRight", "Tab": move(0, 1); default: break }
    }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        if rendered { viewer.scroll(y); return }
        let m = max(0, sc.contentSize.height + 90 - sc.bounds.height)
        sc.contentOffset.y = min(max(0, sc.contentOffset.y - y * 30), m)
    }
}
