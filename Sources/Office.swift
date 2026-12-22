import Foundation
import Compression

private let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
    var c = UInt32(i); for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }; return c }
func crc32(_ d: Data) -> UInt32 {
    var c: UInt32 = 0xFFFFFFFF
    for b in d { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
    return c ^ 0xFFFFFFFF
}

/// Leitor/escritor mínimo de ZIP (docx, xlsx e pptx são ZIPs). Só as partes alteradas são reescritas; o resto fica igual.
final class ZipArchive {
    struct Entry { var name: String; var method: UInt16; var crc: UInt32; var usize: UInt32; var raw: Data }
    var entries: [Entry] = []

    init() {}
    init?(data raw: Data) {
        let data = Data(raw), n = data.count
        guard n > 22 else { return nil }
        func u16(_ o: Int) -> Int { Int(data[o]) | Int(data[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        var eocd = -1, i = n - 22
        while i >= max(0, n - 70000) { if u32(i) == 0x06054b50 { eocd = i; break }; i -= 1 }
        guard eocd >= 0 else { return nil }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        for _ in 0..<count {
            guard p + 46 <= n, u32(p) == 0x02014b50 else { return nil }
            let method = u16(p + 10), crc = u32(p + 16), cs = u32(p + 20), us = u32(p + 24)
            let nl = u16(p + 28), el = u16(p + 30), cl = u16(p + 32), lo = u32(p + 42)
            guard p + 46 + nl <= n, let name = String(data: data.subdata(in: (p + 46)..<(p + 46 + nl)), encoding: .utf8) else { return nil }
            guard lo + 30 <= n, u32(lo) == 0x04034b50 else { return nil }
            let ds = lo + 30 + u16(lo + 26) + u16(lo + 28)
            guard ds + cs <= n else { return nil }
            entries.append(Entry(name: name, method: UInt16(method), crc: UInt32(crc), usize: UInt32(us), raw: data.subdata(in: ds..<(ds + cs))))
            p += 46 + nl + el + cl
        }
    }

    func names() -> [String] { entries.map { $0.name } }

    func read(_ name: String) -> Data? {
        guard let e = entries.first(where: { $0.name == name }) else { return nil }
        if e.method == 0 { return e.raw }
        guard e.method == 8 else { return nil }
        if e.usize == 0 { return Data() }
        var out = Data(count: Int(e.usize))
        let n = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            e.raw.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.baseAddress, let s = src.baseAddress else { return 0 }
                return compression_decode_buffer(d.assumingMemoryBound(to: UInt8.self), Int(e.usize), s.assumingMemoryBound(to: UInt8.self), e.raw.count, nil, COMPRESSION_ZLIB)
            }
        }
        return n == Int(e.usize) ? out : nil
    }
    func readString(_ name: String) -> String? { read(name).flatMap { String(data: $0, encoding: .utf8) } }

    func set(_ name: String, _ d: Data) {
        let e = Entry(name: name, method: 0, crc: crc32(d), usize: UInt32(d.count), raw: d)
        if let i = entries.firstIndex(where: { $0.name == name }) { entries[i] = e } else { entries.append(e) }
    }
    func set(_ name: String, string: String) { set(name, Data(string.utf8)) }

    func data() -> Data {
        var out = Data(), cd = Data()
        func w16(_ d: inout Data, _ v: Int) { d.append(UInt8(v & 255)); d.append(UInt8((v >> 8) & 255)) }
        func w32(_ d: inout Data, _ v: Int) { w16(&d, v & 0xFFFF); w16(&d, (v >> 16) & 0xFFFF) }
        for e in entries {
            let nm = Data(e.name.utf8), off = out.count
            w32(&out, 0x04034b50); w16(&out, 20); w16(&out, 0x0800); w16(&out, Int(e.method)); w16(&out, 0); w16(&out, 0x21)
            w32(&out, Int(e.crc)); w32(&out, e.raw.count); w32(&out, Int(e.usize)); w16(&out, nm.count); w16(&out, 0)
            out.append(nm); out.append(e.raw)
            w32(&cd, 0x02014b50); w16(&cd, 20); w16(&cd, 20); w16(&cd, 0x0800); w16(&cd, Int(e.method)); w16(&cd, 0); w16(&cd, 0x21)
            w32(&cd, Int(e.crc)); w32(&cd, e.raw.count); w32(&cd, Int(e.usize)); w16(&cd, nm.count)
            w16(&cd, 0); w16(&cd, 0); w16(&cd, 0); w16(&cd, 0); w32(&cd, 0); w32(&cd, off)
            cd.append(nm)
        }
        let cdOff = out.count
        out.append(cd)
        w32(&out, 0x06054b50); w16(&out, 0); w16(&out, 0); w16(&out, entries.count); w16(&out, entries.count)
        w32(&out, cd.count); w32(&out, cdOff); w16(&out, 0)
        return out
    }

    static func template(_ ext: String) -> ZipArchive? {
        let b64 = ext == "docx" ? Templates.docx : (ext == "xlsx" ? Templates.xlsx : Templates.pptx)
        return Data(base64Encoded: b64).flatMap { ZipArchive(data: $0) }
    }
}

func xmlEscape(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
}
func xmlUnescape(_ s: String) -> String {
    s.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
        .replacingOccurrences(of: "&apos;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
}

/// Edição só do texto dos parágrafos (Word: w:p/w:t, PowerPoint: a:p/a:t). A formatação original mantém-se.
struct TextDoc {
    var xml: String
    let p: String, t: String, preserve: Bool

    private func findTag(_ tag: String, in s: String, from: String.Index) -> (Range<String.Index>, Bool)? {
        var i = from
        while i < s.endIndex, let r = s.range(of: "<" + tag, range: i..<s.endIndex) {
            let after = r.upperBound
            guard after < s.endIndex else { return nil }
            let c = s[after]
            if c == ">" || c == " " || c == "/" {
                guard let gt = s.range(of: ">", range: after..<s.endIndex) else { return nil }
                return (r.lowerBound..<gt.upperBound, s[s.index(before: gt.lowerBound)] == "/")
            }
            i = after
        }
        return nil
    }

    func paragraphs() -> [Range<String.Index>] {
        var out: [Range<String.Index>] = [], i = xml.startIndex
        while let (open, sc) = findTag(p, in: xml, from: i) {
            if sc { out.append(open); i = open.upperBound; continue }
            guard let close = xml.range(of: "</\(p)>", range: open.upperBound..<xml.endIndex) else { break }
            out.append(open.lowerBound..<close.upperBound); i = close.upperBound
        }
        return out
    }

    private func nodes(in para: String) -> [(open: Range<String.Index>, content: Range<String.Index>)] {
        var out: [(open: Range<String.Index>, content: Range<String.Index>)] = [], i = para.startIndex
        while let (open, sc) = findTag(t, in: para, from: i) {
            if sc { i = open.upperBound; continue }
            guard let close = para.range(of: "</\(t)>", range: open.upperBound..<para.endIndex) else { break }
            out.append((open, open.upperBound..<close.lowerBound)); i = close.upperBound
        }
        return out
    }

    func text(of r: Range<String.Index>) -> String {
        let para = String(xml[r])
        return nodes(in: para).map { xmlUnescape(String(para[$0.content])) }.joined()
    }
    func isHeading(_ r: Range<String.Index>) -> Bool {
        let s = xml[r]; return s.contains("w:val=\"Heading") || s.contains("w:val=\"Title\"") || s.contains("type=\"title\"") || s.contains("type=\"ctrTitle\"")
    }

    private func rewrite(_ para: String, _ text: String) -> String {
        let ns = nodes(in: para), esc = xmlEscape(text)
        let openTag = preserve ? "<\(t) xml:space=\"preserve\">" : "<\(t)>"
        let kind = String(p.prefix(1))   // "w" ou "a"
        if ns.isEmpty {
            let run = "<\(kind):r>\(openTag)\(esc)</\(t)></\(kind):r>"
            if para.hasSuffix("/>") && !para.contains("</\(p)>") { return String(para.dropLast(2)) + ">" + run + "</\(p)>" }
            let out = NSMutableString(string: para)
            if let e = para.range(of: "<a:endParaRPr", options: .backwards) { out.insert(run, at: NSRange(e, in: para).location) }
            else if let c = para.range(of: "</\(p)>", options: .backwards) { out.insert(run, at: NSRange(c, in: para).location) }
            return out as String
        }
        let out = NSMutableString(string: para)
        for (k, n) in ns.enumerated().reversed() {
            if k == 0 { out.replaceCharacters(in: NSRange(n.open.lowerBound..<n.content.upperBound, in: para), with: openTag + esc) }
            else { out.replaceCharacters(in: NSRange(n.content, in: para), with: "") }
        }
        return out as String
    }

    mutating func setText(_ s: String, at idx: Int) {
        let ps = paragraphs(); guard idx >= 0, idx < ps.count else { return }
        xml.replaceSubrange(ps[idx], with: rewrite(String(xml[ps[idx]]), s))
    }
    mutating func insertParagraph(after idx: Int, text: String) {
        let ps = paragraphs(); guard idx >= 0, idx < ps.count else { return }
        let kind = String(p.prefix(1)), openTag = preserve ? "<\(t) xml:space=\"preserve\">" : "<\(t)>"
        xml.insert(contentsOf: "<\(p)><\(kind):r>\(openTag)\(xmlEscape(text))</\(t)></\(kind):r></\(p)>", at: ps[idx].upperBound)
    }
    private func inCell(_ r: Range<String.Index>) -> Bool {
        let before = xml[..<r.lowerBound], k = String(p.prefix(1))
        let o1 = before.range(of: "<\(k):tc>", options: .backwards), o2 = before.range(of: "<\(k):tc ", options: .backwards)
        let open = [o1, o2].compactMap { $0 }.max { $0.lowerBound < $1.lowerBound }
        guard let o = open else { return false }
        if let c = before.range(of: "</\(k):tc>", options: .backwards) { return c.lowerBound < o.lowerBound }
        return true
    }
    /// No Word apaga o parágrafo; no PowerPoint e em tabelas só limpa o texto.
    mutating func deleteParagraph(at idx: Int) {
        let ps = paragraphs(); guard idx >= 0, idx < ps.count else { return }
        if !preserve || inCell(ps[idx]) { setText("", at: idx) } else { xml.removeSubrange(ps[idx]) }
    }
}

enum Ref {
    /// "B3" -> (linha 3, coluna 2)
    static func parse(_ s: String) -> (Int, Int)? {
        var col = 0, digits = ""
        for ch in s.uppercased() {
            if let a = ch.asciiValue, a >= 65, a <= 90, digits.isEmpty { col = col * 26 + Int(a) - 64 }
            else if ch.isNumber { digits.append(ch) } else { return nil }
        }
        guard col > 0, let r = Int(digits) else { return nil }
        return (r, col)
    }
    static func name(_ col: Int) -> String {
        var c = col, s = ""
        while c > 0 { let m = (c - 1) % 26; s = String(UnicodeScalar(UInt8(65 + m))) + s; c = (c - 1) / 26 }
        return s
    }
}

final class SheetModel {
    struct Cell { var s: String?; var t: String?; var f: String?; var v: String?; var inline: String? }
    var cells: [Int: [Int: Cell]] = [:]
    var rowAttrs: [Int: [String: String]] = [:]
    var shared: [String] = []

    var maxRow: Int { cells.filter { !$0.value.isEmpty }.keys.max() ?? 0 }
    var maxCol: Int { cells.values.flatMap { $0.keys }.max() ?? 0 }

    func display(_ r: Int, _ c: Int) -> String {
        guard let cell = cells[r]?[c] else { return "" }
        if let i = cell.inline { return i }
        if cell.t == "s", let v = cell.v, let i = Int(v), i < shared.count { return shared[i] }
        if cell.t == "b" { return cell.v == "1" ? "TRUE" : "FALSE" }
        if let v = cell.v, !v.isEmpty { return v }
        if let f = cell.f { return "=" + f }
        return ""
    }
    func raw(_ r: Int, _ c: Int) -> String {
        if let f = cells[r]?[c]?.f { return "=" + f }
        return display(r, c)
    }
    private func num(_ r: Int, _ c: Int) -> Double? {
        guard let cell = cells[r]?[c], cell.t == nil || cell.t == "n" else { return nil }
        return Double(cell.v ?? "")
    }
    private func fmt(_ v: Double) -> String { v == v.rounded() && abs(v) < 1e12 ? String(Int(v)) : String(format: "%.10g", v) }
    private func operand(_ s: String) -> Double? {
        if let d = Double(s) { return d }
        if let (r, c) = Ref.parse(s) { return num(r, c) ?? 0 }
        return nil
    }
    /// Avalia SUM/AVERAGE/MIN/MAX/COUNT e contas simples (A1+B1, A1*2).
    func eval(_ f: String) -> String? {
        let u = f.uppercased().replacingOccurrences(of: " ", with: "")
        for fn in ["SUM", "AVERAGE", "MIN", "MAX", "COUNT"] where u.hasPrefix(fn + "(") && u.hasSuffix(")") {
            var nums: [Double] = []
            for part in u.dropFirst(fn.count + 1).dropLast().split(separator: ",") {
                let ps = part.split(separator: ":").map(String.init)
                if ps.count == 2, let a = Ref.parse(ps[0]), let b = Ref.parse(ps[1]) {
                    for r in min(a.0, b.0)...max(a.0, b.0) { for c in min(a.1, b.1)...max(a.1, b.1) { if let v = num(r, c) { nums.append(v) } } }
                } else if let a = Ref.parse(String(part)) { if let v = num(a.0, a.1) { nums.append(v) } }
                else if let d = Double(part) { nums.append(d) }
            }
            switch fn {
            case "SUM": return fmt(nums.reduce(0, +))
            case "AVERAGE": return fmt(nums.isEmpty ? 0 : nums.reduce(0, +) / Double(nums.count))
            case "MIN": return fmt(nums.min() ?? 0)
            case "MAX": return fmt(nums.max() ?? 0)
            default: return fmt(Double(nums.count)) }
        }
        for op in ["+", "-", "*", "/"] {
            let parts = u.components(separatedBy: op)
            if parts.count == 2, let x = operand(parts[0]), let y = operand(parts[1]) {
                switch op { case "+": return fmt(x + y); case "-": return fmt(x - y); case "*": return fmt(x * y); default: return y == 0 ? nil : fmt(x / y) }
            }
        }
        return nil
    }
    func set(_ r: Int, _ c: Int, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { cells[r]?[c] = nil; return }
        var cell = cells[r]?[c] ?? Cell(s: nil, t: nil, f: nil, v: nil, inline: nil)
        cell.f = nil; cell.inline = nil; cell.t = nil; cell.v = nil
        if t.hasPrefix("=") { cell.f = String(t.dropFirst()); cell.v = eval(cell.f ?? "") }
        else if Double(t) != nil { cell.v = t }
        else { cell.t = "inlineStr"; cell.inline = t }
        cells[r, default: [:]][c] = cell
    }

    func sheetDataXML() -> String {
        var s = "<sheetData>"
        for r in Set(cells.keys).union(rowAttrs.keys).sorted() {
            let row = cells[r] ?? [:]
            if row.isEmpty && rowAttrs[r] == nil { continue }
            let attrs = (rowAttrs[r] ?? [:]).map { " \($0.key)=\"\(xmlEscape($0.value))\"" }.joined()
            s += "<row r=\"\(r)\"\(attrs)>"
            for c in row.keys.sorted() {
                let cell = row[c]!
                s += "<c r=\"\(Ref.name(c))\(r)\"" + (cell.s.map { " s=\"\($0)\"" } ?? "") + (cell.t.map { " t=\"\($0)\"" } ?? "") + ">"
                s += (cell.f.map { "<f>\(xmlEscape($0))</f>" } ?? "")
                s += (cell.inline.map { "<is><t xml:space=\"preserve\">\(xmlEscape($0))</t></is>" } ?? "")
                s += (cell.v.map { "<v>\(xmlEscape($0))</v>" } ?? "") + "</c>"
            }
            s += "</row>"
        }
        return s + "</sheetData>"
    }

    /// Troca o <sheetData> do XML original, mantendo colunas, estilos e o resto.
    func apply(to xml: String) -> String {
        guard let a = xml.range(of: "<sheetData") else { return xml }
        let newData = sheetDataXML()
        guard let gt = xml.range(of: ">", range: a.upperBound..<xml.endIndex) else { return xml }
        if xml[xml.index(before: gt.lowerBound)] == "/" { return xml.replacingCharacters(in: a.lowerBound..<gt.upperBound, with: newData) }
        guard let e = xml.range(of: "</sheetData>", range: gt.upperBound..<xml.endIndex) else { return xml }
        return xml.replacingCharacters(in: a.lowerBound..<e.upperBound, with: newData)
    }

    static func load(sheet: String, shared sst: String?) -> SheetModel {
        let m = SheetModel()
        if let sst, let d = sst.data(using: .utf8) { let p = SSParser(); let x = XMLParser(data: d); x.delegate = p; x.parse(); m.shared = p.items }
        if let d = sheet.data(using: .utf8) { let p = SheetParser(m); let x = XMLParser(data: d); x.delegate = p; x.parse() }
        return m
    }
}

private final class SSParser: NSObject, XMLParserDelegate {
    var items: [String] = [], cur = "", text = ""
    func parser(_ p: XMLParser, didStartElement n: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) { if n == "si" { cur = "" }; text = "" }
    func parser(_ p: XMLParser, foundCharacters s: String) { text += s }
    func parser(_ p: XMLParser, didEndElement n: String, namespaceURI: String?, qualifiedName: String?) {
        if n == "t" { cur += text } else if n == "si" { items.append(cur) }
    }
}

private final class SheetParser: NSObject, XMLParserDelegate {
    let m: SheetModel
    var cur: (r: Int, c: Int, cell: SheetModel.Cell)?, text = "", inIs = false
    init(_ m: SheetModel) { self.m = m }
    func parser(_ p: XMLParser, didStartElement n: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        switch n {
        case "row": if let r = Int(a["r"] ?? "") { var at = a; at["r"] = nil; at["spans"] = nil; m.rowAttrs[r] = at }
        case "c": if let (r, c) = Ref.parse(a["r"] ?? "") { cur = (r, c, SheetModel.Cell(s: a["s"], t: a["t"], f: nil, v: nil, inline: nil)) }
        case "is": inIs = true
        default: break }
        text = ""
    }
    func parser(_ p: XMLParser, foundCharacters s: String) { text += s }
    func parser(_ p: XMLParser, didEndElement n: String, namespaceURI: String?, qualifiedName: String?) {
        guard cur != nil else { return }
        switch n {
        case "v": cur!.cell.v = text
        case "f": cur!.cell.f = text
        case "t": if inIs { cur!.cell.inline = (cur!.cell.inline ?? "") + text }
        case "is": inIs = false
        case "c": if let c = cur { m.cells[c.r, default: [:]][c.c] = c.cell }; cur = nil
        default: break }
    }
}

extension TextDoc {
    private static let rOrder = ["rStyle", "rFonts", "b", "bCs", "i", "iCs", "caps", "smallCaps", "strike", "dstrike", "outline", "shadow", "emboss", "imprint",
        "noProof", "snapToGrid", "vanish", "webHidden", "color", "spacing", "w", "kern", "position", "sz", "szCs", "highlight", "u", "effect", "bdr", "shd",
        "fitText", "vertAlign", "rtl", "cs", "em", "lang", "eastAsianLayout", "specVanish", "oMath"]

    private func removeEl(_ s: String, _ name: String) -> String {
        var out = s
        while let (open, sc) = findTag("w:" + name, in: out, from: out.startIndex) {
            if sc { out.removeSubrange(open) }
            else if let c = out.range(of: "</w:\(name)>", range: open.upperBound..<out.endIndex) { out.removeSubrange(open.lowerBound..<c.upperBound) }
            else { break }
        }
        return out
    }
    /// Mete o elemento na posição que o esquema do Word exige dentro de <w:rPr>.
    private func insertEl(_ s: String, _ el: String, _ name: String) -> String {
        let mine = TextDoc.rOrder.firstIndex(of: name) ?? TextDoc.rOrder.count
        var i = s.startIndex
        while let r = s.range(of: "<w:", range: i..<s.endIndex) {
            var j = r.upperBound, n = ""
            while j < s.endIndex, s[j].isLetter || s[j].isNumber { n.append(s[j]); j = s.index(after: j) }
            if let k = TextDoc.rOrder.firstIndex(of: n), k > mine { var o = s; o.insert(contentsOf: el, at: r.lowerBound); return o }
            i = r.upperBound
        }
        return s + el
    }
    private func formatRun(_ run: String, _ name: String, _ on: Bool) -> String {
        let el = name == "u" ? "<w:u w:val=\"single\"/>" : "<w:\(name)/>"
        var r = run
        if let a = r.range(of: "<w:rPr>"), let b = r.range(of: "</w:rPr>", range: a.upperBound..<r.endIndex) {
            var inner = removeEl(String(r[a.upperBound..<b.lowerBound]), name)
            if on { inner = insertEl(inner, el, name) }
            r.replaceSubrange(a.upperBound..<b.lowerBound, with: inner)
            return r
        }
        if on, let gt = r.range(of: ">") { r.insert(contentsOf: "<w:rPr>\(el)</w:rPr>", at: gt.upperBound) }
        return r
    }

    /// Liga/desliga negrito ("b"), itálico ("i") ou sublinhado ("u") em todo o texto do parágrafo.
    mutating func toggleFormat(_ name: String, at idx: Int) {
        let ps = paragraphs(); guard preserve, idx >= 0, idx < ps.count else { return }
        let para = String(xml[ps[idx]])
        let on = !(para.contains("<w:\(name)/>") || para.contains("<w:\(name) "))
        var runs: [Range<String.Index>] = [], i = para.startIndex
        while let (open, sc) = findTag("w:r", in: para, from: i) {
            if sc { i = open.upperBound; continue }
            guard let close = para.range(of: "</w:r>", range: open.upperBound..<para.endIndex) else { break }
            runs.append(open.lowerBound..<close.upperBound); i = close.upperBound
        }
        let out = NSMutableString(string: para)
        for r in runs.reversed() { out.replaceCharacters(in: NSRange(r, in: para), with: formatRun(String(para[r]), name, on)) }
        xml.replaceSubrange(ps[idx], with: out as String)
    }
}
