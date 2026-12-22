import UIKit
import WebKit

enum Kind: CaseIterable { case browser, files, trash, notes, pdf, calc, settings, search, photos, word, excel, ppt, apps }

extension UIColor {
    convenience init(hex: UInt32) { self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
}

extension Kind {
    var title: String {
        switch self {
        case .browser: return "Navegador"
        case .files: return "Ficheiros"
        case .trash: return "Lixeira"
        case .notes: return "Notas"
        case .pdf: return "PDF"
        case .calc: return "Calculadora"
        case .settings: return "Definições"
        case .search: return "Pesquisa"
        case .photos: return "Fotos"
        case .word: return "Word"
        case .excel: return "Excel"
        case .ppt: return "PowerPoint"
        case .apps: return "Apps" }
    }
    var symbol: String {
        switch self {
        case .browser: return "safari.fill"
        case .files: return "folder.fill"
        case .trash: return "trash"
        case .notes: return "note.text"
        case .pdf: return "doc.richtext.fill"
        case .calc: return "plus.forwardslash.minus"
        case .settings: return "gearshape.fill"
        case .search: return "magnifyingglass"
        case .photos: return "photo.on.rectangle.angled"
        case .word, .excel, .ppt: return "doc.fill"
        case .apps: return "square.grid.2x2.fill" }
    }
    /// Letra grande nos ícones do Office
    var letter: String? { self == .word ? "W" : (self == .excel ? "X" : (self == .ppt ? "P" : nil)) }
    var colors: [UIColor] {
        switch self {
        case .browser: return [UIColor(hex: 0x5AC8FA), UIColor(hex: 0x0A64F0)]
        case .files: return [UIColor(hex: 0xFFD60A), UIColor(hex: 0xFF9F0A)]
        case .trash: return [UIColor(hex: 0x8E8E93), UIColor(hex: 0x48484A)]
        case .notes: return [UIColor(hex: 0xFFE66D), UIColor(hex: 0xFFC400)]
        case .pdf: return [UIColor(hex: 0xFF5A4F), UIColor(hex: 0xC51F1A)]
        case .calc: return [UIColor(hex: 0x5A5A5E), UIColor(hex: 0x1C1C1E)]
        case .settings: return [UIColor(hex: 0xA1A1A6), UIColor(hex: 0x58585C)]
        case .search: return [UIColor(hex: 0xBF5AF2), UIColor(hex: 0x5E5CE6)]
        case .photos: return [UIColor(hex: 0xFF9F0A), UIColor(hex: 0xFF375F), UIColor(hex: 0xBF5AF2)]
        case .word: return [UIColor(hex: 0x2B7BE5), UIColor(hex: 0x1A4FB0)]
        case .excel: return [UIColor(hex: 0x27B06A), UIColor(hex: 0x0F7A40)]
        case .ppt: return [UIColor(hex: 0xFF7A45), UIColor(hex: 0xD3401E)]
        case .apps: return [UIColor(hex: 0x34C759), UIColor(hex: 0x248A3D)] }
    }
}

/// Zoom deslizável, num canto da janela (glass).
final class WinSlider: Tappable {
    var value: CGFloat = 0.5 { didSet { setNeedsLayout() } }
    var onChange: ((CGFloat) -> Void)?
    private let fx = UIVisualEffectView(effect: Glass.effect(.systemMaterialDark))
    private let track = UIView(), fill = UIView(), knob = UIView(), lo = UIImageView(), hi = UIImageView()
    init(_ v: CGFloat, _ change: @escaping (CGFloat) -> Void) {
        super.init(frame: .zero); value = v; onChange = change
        fx.layer.cornerRadius = 20; fx.layer.cornerCurve = .continuous; fx.clipsToBounds = true; addSubview(fx)
        track.backgroundColor = UIColor(white: 1, alpha: 0.25); track.layer.cornerRadius = 2
        fill.backgroundColor = .systemBlue; fill.layer.cornerRadius = 2
        knob.backgroundColor = .white; knob.layer.cornerRadius = 9
        knob.layer.shadowOpacity = 0.4; knob.layer.shadowRadius = 3; knob.layer.shadowOffset = CGSize(width: 0, height: 1)
        lo.image = UIImage(systemName: "minus.magnifyingglass"); hi.image = UIImage(systemName: "plus.magnifyingglass")
        for i in [lo, hi] { i.tintColor = UIColor(white: 1, alpha: 0.75); i.contentMode = .scaleAspectFit }
        [track, fill, knob, lo, hi].forEach { fx.contentView.addSubview($0) }
    }
    required init?(coder: NSCoder) { fatalError() }
    private var trackW: CGFloat { max(10, bounds.width - 72) }
    override func layoutSubviews() {
        super.layoutSubviews()
        fx.frame = bounds
        lo.frame = CGRect(x: 10, y: 10, width: 20, height: 20); hi.frame = CGRect(x: bounds.width - 30, y: 10, width: 20, height: 20)
        track.frame = CGRect(x: 36, y: 18, width: trackW, height: 4); fill.frame = CGRect(x: 36, y: 18, width: trackW * value, height: 4)
        knob.frame = CGRect(x: 36 + trackW * value - 9, y: 11, width: 18, height: 18)
    }
    func pressed(at p: CGPoint) { value = min(1, max(0, (p.x - 36) / trackW)); onChange?(value) }
}

/// Ecrã inicial das apps de Office: novo documento + ficheiros recentes.
final class WelcomeView: UIView {
    private let ext: String
    private let icon: IconView
    private let titleL = UILabel(), recentL = UILabel(), newBtn = Tappable()
    private var rows: [Tappable] = []
    var onNew: (() -> Void)?, onOpen: ((URL) -> Void)?

    init(kind: Kind, ext: String, newTitle: String) {
        self.ext = ext; icon = IconView(kind: kind)
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0.1, alpha: 1)
        titleL.text = kind.title; titleL.font = .systemFont(ofSize: 28, weight: .bold); titleL.textColor = .white; titleL.textAlignment = .center
        newBtn.backgroundColor = .systemBlue; newBtn.layer.cornerRadius = 22; newBtn.layer.cornerCurve = .continuous
        let l = UILabel(); l.text = "＋  " + newTitle; l.textColor = .white; l.font = .systemFont(ofSize: 16, weight: .semibold); l.textAlignment = .center; l.tag = 1; newBtn.addSubview(l)
        newBtn.onTap = { [weak self] in self?.onNew?() }
        recentL.text = "RECENTES"; recentL.font = .systemFont(ofSize: 12, weight: .semibold); recentL.textColor = .secondaryLabel
        [icon, titleL, newBtn, recentL].forEach { addSubview($0) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        rows.forEach { $0.removeFromSuperview() }; rows = []
        var found: [URL] = []
        if let en = FileManager.default.enumerator(at: FileStore.root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) {
            for case let u as URL in en where u.pathExtension.lowercased() == ext { found.append(u); if found.count >= 6 { break } }
        }
        for u in found {
            let r = Tappable(); r.backgroundColor = UIColor(white: 1, alpha: 0.07); r.layer.cornerRadius = 10; r.layer.cornerCurve = .continuous
            let l = UILabel(); l.text = u.lastPathComponent; l.textColor = .white; l.font = .systemFont(ofSize: 14); l.tag = 1; r.addSubview(l)
            r.onTap = { [weak self] in self?.onOpen?(u) }; addSubview(r); rows.append(r)
        }
        recentL.isHidden = found.isEmpty; setNeedsLayout()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let cx = bounds.midX, w = min(380, bounds.width - 40)
        var y = max(20, bounds.height * 0.5 - 150 - CGFloat(rows.count) * 22)
        icon.bounds = CGRect(x: 0, y: 0, width: 60, height: 60); icon.center = CGPoint(x: cx, y: y + 30); y += 74
        titleL.frame = CGRect(x: cx - w / 2, y: y, width: w, height: 36); y += 50
        newBtn.frame = CGRect(x: cx - 120, y: y, width: 240, height: 44); newBtn.viewWithTag(1)?.frame = newBtn.bounds; y += 70
        recentL.frame = CGRect(x: cx - w / 2 + 4, y: y, width: w, height: 18); y += 24
        for r in rows { r.frame = CGRect(x: cx - w / 2, y: y, width: w, height: 38); r.viewWithTag(1)?.frame = CGRect(x: 12, y: 0, width: w - 24, height: 38); y += 44 }
    }
}

func findScroll(_ v: UIView) -> UIScrollView? {
    if let s = v as? UIScrollView, s.contentSize.height > 0 { return s }
    for c in v.subviews { if let s = findScroll(c) { return s } }
    return nil
}

/// Janela base: barra de título com botões e zoom, sombra, cantos suaves e ganchos de rato/teclado.
class DeskWindow: UIView {
    let kind: Kind
    var appName: String { "" }
    let content = UIView(), bar = UIView(), body = UIView(), titleLabel = UILabel()
    private(set) var lights: [Tappable] = []
    private(set) var barButtons: [Tappable] = []
    var onClose: (() -> Void)?, onMinimize: (() -> Void)?, onZoom: (() -> Void)?
    var minimized = false, snapped = false
    private var lightsHover = false
    var restoreFrame: CGRect?
    private var palette: UIVisualEffectView?
    private(set) var tools: [Tappable] = []
    /// Zoom em TODAS as janelas, sempre na barra de título (0.6 a 1.8): muda o tamanho do conteúdo.
    let zoomSlider: WinSlider
    private var zoomLevel: CGFloat
    var barButtonsEnd: CGFloat { 96 + CGFloat(barButtons.count) * 34 }
    /// Espaço que o zoom ocupa à direita da barra (para as apps não passarem por cima).
    var barRightInset: CGFloat { zoomSlider.isHidden ? 16 : zoomSlider.frame.width + 24 }

    init(kind: Kind, frame: CGRect) {
        self.kind = kind
        let saved = UserDefaults.standard.double(forKey: "zoom_\(kind)")
        let z = saved > 0 ? CGFloat(saved) : (kind == .browser ? 0.85 : 1)   // as páginas web começam mais pequenas
        zoomLevel = z
        zoomSlider = WinSlider((z - 0.6) / 1.2) { _ in }
        super.init(frame: frame)
        zoomSlider.onChange = { [weak self] v in self?.setZoom(0.6 + v * 1.2) }
        overrideUserInterfaceStyle = .dark
        layer.shadowOpacity = 0.45; layer.shadowRadius = 30; layer.shadowOffset = CGSize(width: 0, height: 14)
        content.layer.cornerRadius = 14; content.layer.cornerCurve = .continuous; content.clipsToBounds = true
        content.backgroundColor = UIColor(white: 0.1, alpha: 1); bar.backgroundColor = UIColor(white: 0.17, alpha: 1)
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold); titleLabel.textColor = .white; titleLabel.textAlignment = .center
        addSubview(content); content.addSubview(body); content.addSubview(bar); bar.addSubview(titleLabel); bar.addSubview(zoomSlider); zoomSlider.isHidden = true
        let syms = ["xmark", "minus", "arrow.up.left.and.arrow.down.right"]
        lights = [UIColor.systemRed, .systemYellow, .systemGreen].enumerated().map { (i, c) in
            let t = Tappable(); let d = UIView(frame: CGRect(x: 3, y: 3, width: 12, height: 12))
            d.backgroundColor = c; d.layer.cornerRadius = 6; t.addSubview(d)
            // símbolo que aparece quando o rato passa por cima (como no macOS)
            let g = UIImageView(image: UIImage(systemName: syms[i], withConfiguration: UIImage.SymbolConfiguration(pointSize: 7, weight: .heavy)))
            g.tintColor = UIColor(white: 0, alpha: 0.65); g.contentMode = .center; g.frame = CGRect(x: 0, y: 0, width: 18, height: 18); g.alpha = 0; g.tag = 99
            t.addSubview(g); bar.addSubview(t); return t }
        lights[0].onTap = { [weak self] in self?.onClose?() }
        lights[1].onTap = { [weak self] in self?.onMinimize?() }
        lights[2].onTap = { [weak self] in self?.onZoom?() }
    }
    required init?(coder: NSCoder) { fatalError() }

    func setZoom(_ z: CGFloat) {
        zoomLevel = z; UserDefaults.standard.set(Double(z), forKey: "zoom_\(kind)")
        setNeedsLayout(); layoutIfNeeded()
        DispatchQueue.main.async { Desktop.shared.view?.refreshCrispness() }
    }

    @discardableResult func addBarButton(_ symbol: String, _ act: @escaping () -> Void) -> Tappable {
        let t = Tappable(); t.onTap = act
        let i = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)))
        i.tintColor = .lightGray; i.contentMode = .center; i.frame = CGRect(x: 0, y: 0, width: 28, height: 28)
        t.addSubview(i); bar.addSubview(t); barButtons.append(t); return t
    }
    /// Ferramentas da app: barra flutuante (glass) com ícone + nome, em baixo ao centro.
    @discardableResult func addTool(_ symbol: String, _ title: String, tint: UIColor = .systemBlue, _ act: @escaping () -> Void) -> Tappable {
        if palette == nil {
            let p = UIVisualEffectView(effect: Glass.effect(.systemMaterialDark))
            p.layer.cornerRadius = 24; p.layer.cornerCurve = .continuous; p.clipsToBounds = true
            p.layer.borderWidth = 0.5; p.layer.borderColor = UIColor.white.withAlphaComponent(0.2).cgColor
            content.addSubview(p); palette = p
        }
        let t = Tappable(); t.onTap = act; t.layer.cornerRadius = 16; t.layer.cornerCurve = .continuous
        let i = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)))
        i.tintColor = tint; i.contentMode = .center; i.frame = CGRect(x: 0, y: 6, width: 68, height: 26)
        let l = UILabel(frame: CGRect(x: 0, y: 34, width: 68, height: 14)); l.text = title
        l.font = .systemFont(ofSize: 10.5, weight: .medium); l.textColor = UIColor(white: 1, alpha: 0.85); l.textAlignment = .center
        t.addSubview(i); t.addSubview(l); palette?.contentView.addSubview(t); tools.append(t); return t
    }
    /// Rato por cima dos botões: crescem e mostram o símbolo.
    func setLightsHover(_ on: Bool) {
        guard on != lightsHover else { return }
        lightsHover = on
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0, options: .allowUserInteraction) {
            for l in self.lights { l.transform = on ? CGAffineTransform(scaleX: 1.45, y: 1.45) : .identity; l.viewWithTag(99)?.alpha = on ? 1 : 0 }
        }
    }
    func setTool(_ t: Tappable, title: String, symbol: String) {
        (t.subviews.first as? UIImageView)?.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium))
        (t.subviews.last as? UILabel)?.text = title
    }
    func setToolsHidden(_ h: Bool) { palette?.isHidden = h }
    func toolActive(_ t: Tappable, _ on: Bool) { t.backgroundColor = on ? UIColor.systemBlue.withAlphaComponent(0.35) : .clear }
    func tint(_ b: Tappable, _ on: Bool) { (b.subviews.first as? UIImageView)?.tintColor = on ? .systemBlue : .lightGray }

    override func layoutSubviews() {
        super.layoutSubviews()
        content.frame = bounds
        bar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 52)
        // o conteúdo é desenhado num espaço lógico maior/menor e depois escalado: é o zoom da janela
        let bh = max(0, bounds.height - 52), z = zoomLevel
        body.transform = .identity
        body.bounds = CGRect(x: 0, y: 0, width: bounds.width / z, height: bh / z)
        body.center = CGPoint(x: bounds.width / 2, y: 52 + bh / 2)
        body.transform = CGAffineTransform(scaleX: z, y: z)
        for (i, l) in lights.enumerated() { l.frame = CGRect(x: 14 + CGFloat(i) * 24, y: 17, width: 18, height: 18) }
        for (i, b) in barButtons.enumerated() { b.frame = CGRect(x: 96 + CGFloat(i) * 34, y: 12, width: 28, height: 28) }
        let zw = min(150, max(96, bounds.width * 0.3))
        zoomSlider.frame = CGRect(x: bounds.width - zw - 12, y: 6, width: zw, height: 40)
        titleLabel.frame = CGRect(x: barButtonsEnd + 8, y: 0, width: max(40, bounds.width - barButtonsEnd - 8 - barRightInset), height: 52)
        if let p = palette {
            let w = CGFloat(tools.count) * 72 + 12
            p.frame = CGRect(x: max(8, (bounds.width - w) / 2), y: bounds.height - 76, width: min(w, bounds.width - 16), height: 62)
            for (i, t) in tools.enumerated() { t.frame = CGRect(x: 6 + CGFloat(i) * 72, y: 6, width: 68, height: 50) }
            content.bringSubviewToFront(p)
        }
    }

    // Ganchos
    func blur() {}
    func contentClick(_ p: CGPoint) {}
    func contentDrag(_ p: CGPoint) {}
    func contentUp() {}
    func keyType(_ s: String) {}
    func keyBackspace() {}
    func keyEnter() {}
    func keySpecial(_ k: String) {}
    func scrolled(_ x: CGFloat, _ y: CGFloat) {}
    func openFile(_ u: URL) {}
    /// Memória de sessão: o que a janela precisa de guardar para voltar como estava.
    var sessionState: [String: String] { [:] }
    func restoreSession(_ s: [String: String]) {}
}

/// Navegador com separadores (abas). Cada separador tem a sua própria página.
final class BrowserWindow: DeskWindow {
    override var appName: String { "Navegador" }
    private final class Tab {
        let web: WKWebView
        var obs: [NSKeyValueObservation] = []
        init(_ w: WKWebView) { web = w }
    }
    private var tabs: [Tab] = []
    private var cur = 0
    /// A página do separador ativo.
    var web: WKWebView { tabs[min(cur, tabs.count - 1)].web }
    private let address = Tappable(), addressLabel = UILabel(), tabBar = UIView(), plus = Tappable()
    private var tabViews: [Tappable] = []
    private let menuBtn = Tappable()
    private var menu: UIView?
    private var userZoom: CGFloat = 1
    private var typed = "", editing = false, webFocus = false

    // Cliques completos, escrita e teclas especiais injetados nas páginas. k = escala entre pontos do ecrã e px CSS.
    private static let js = #"""
    window.__dk={
    click:function(x,y,w){var k=w?window.innerWidth/w:1;x=x*k;y=y*k;var e=document.elementFromPoint(x,y);if(!e)return;
     var o={bubbles:true,cancelable:true,clientX:x,clientY:y,view:window,button:0};
     ['pointerdown'].forEach(function(t){e.dispatchEvent(new PointerEvent(t,Object.assign({pointerId:1,pointerType:'mouse',isPrimary:true},o)));e.dispatchEvent(new MouseEvent(t.replace('pointer','mouse'),o))});
     var f=e.closest('input,textarea,select,[contenteditable],button,a')||e;if(f.focus)f.focus();
     e.dispatchEvent(new PointerEvent('pointerup',Object.assign({pointerId:1,pointerType:'mouse',isPrimary:true},o)));['mouseup','click'].forEach(function(t){e.dispatchEvent(new MouseEvent(t,o))});},
    set:function(a,v,p){Object.getOwnPropertyDescriptor(a.tagName=='INPUT'?HTMLInputElement.prototype:HTMLTextAreaElement.prototype,'value').set.call(a,v);
     try{a.setSelectionRange(p,p)}catch(x){}a.dispatchEvent(new InputEvent('input',{bubbles:true}));},
    type:function(s){var a=document.activeElement;if(!a)return;
     if(a.tagName=='INPUT'||a.tagName=='TEXTAREA'){var st=a.selectionStart==null?a.value.length:a.selectionStart,en=a.selectionEnd==null?st:a.selectionEnd;
      this.set(a,a.value.slice(0,st)+s+a.value.slice(en),st+s.length);}else document.execCommand('insertText',false,s);},
    del:function(){var a=document.activeElement;if(!a)return;
     if(a.tagName=='INPUT'||a.tagName=='TEXTAREA'){var st=a.selectionStart==null?a.value.length:a.selectionStart,en=a.selectionEnd==null?st:a.selectionEnd;
      if(st==en&&st>0)st--;this.set(a,a.value.slice(0,st)+a.value.slice(en),st);}else document.execCommand('delete');},
    enter:function(){var a=document.activeElement;
     if(a&&a.form&&a.tagName!='TEXTAREA'){a.form.requestSubmit?a.form.requestSubmit():a.form.submit();}
     else if(a&&a.tagName=='TEXTAREA'){this.type('\n');}else{this.key('Enter');}},
    key:function(k){var a=document.activeElement||document.body;var c={Enter:13,Tab:9,Escape:27,ArrowLeft:37,ArrowUp:38,ArrowRight:39,ArrowDown:40}[k]||0;
     ['keydown','keyup'].forEach(function(t){a.dispatchEvent(new KeyboardEvent(t,{key:k,code:k,keyCode:c,which:c,bubbles:true}))});
     if(k=='ArrowDown')window.scrollBy(0,60);if(k=='ArrowUp')window.scrollBy(0,-60);}
    };
    """#

    private static func q(_ s: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data()
        return String(String(data: d, encoding: .utf8)?.dropFirst().dropLast() ?? "\"\"")
    }

    init(frame: CGRect) {
        super.init(kind: .browser, frame: frame)
        tabBar.backgroundColor = UIColor(white: 0.12, alpha: 1); body.addSubview(tabBar)
        let pi = UIImageView(image: UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
        pi.tintColor = .lightGray; pi.contentMode = .center; pi.frame = CGRect(x: 0, y: 0, width: 28, height: 28); plus.addSubview(pi)
        plus.onTap = { [weak self] in self?.newBlankTab() }; tabBar.addSubview(plus)
        addBarButton("chevron.left") { [weak self] in self?.web.goBack() }
        addBarButton("chevron.right") { [weak self] in self?.web.goForward() }
        addBarButton("arrow.clockwise") { [weak self] in self?.web.reload() }
        address.backgroundColor = UIColor(white: 0.26, alpha: 1); address.layer.cornerRadius = 9; address.layer.cornerCurve = .continuous
        address.onTap = { [weak self] in self?.editing = true; self?.typed = ""; self?.webFocus = false; self?.refresh() }
        addressLabel.font = .systemFont(ofSize: 13); addressLabel.textColor = .white
        address.addSubview(addressLabel); bar.addSubview(address)
        menuBtn.frame = CGRect(x: 0, y: 0, width: 30, height: 30); let mi = UIImageView(image: UIImage(systemName: "ellipsis.circle"))
        mi.frame = menuBtn.bounds; mi.contentMode = .center; mi.tintColor = .white; menuBtn.addSubview(mi); bar.addSubview(menuBtn)
        menuBtn.onTap = { [weak self] in self?.toggleMenu() }
        _ = addTab(); load("google.com")
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Separadores
    private func makeWeb(_ given: WKWebViewConfiguration?) -> WKWebView {
        let cfg: WKWebViewConfiguration
        if let g = given { cfg = g } else {
            cfg = WKWebViewConfiguration()
            cfg.defaultWebpagePreferences.preferredContentMode = .desktop
            cfg.allowsInlineMediaPlayback = true
            cfg.mediaTypesRequiringUserActionForPlayback = []          // vídeos e sons arrancam sem pedir toque
            cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
            cfg.preferences.isElementFullscreenEnabled = true           // vídeo em ecrã inteiro
            cfg.userContentController.addUserScript(WKUserScript(source: BrowserWindow.js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.uiDelegate = self; w.navigationDelegate = self
        w.configuration.userContentController.addUserScript(WKUserScript(source: "Object.defineProperty(Navigator.prototype,'platform',{get:()=>'MacIntel'});Object.defineProperty(Navigator.prototype,'maxTouchPoints',{get:()=>0});", injectionTime: .atDocumentStart, forMainFrameOnly: false))
        AdBlock.apply(w)
        // O motor é o WebKit do iOS (atualiza com o sistema). Muitos sites rejeitavam a identificação por defeito da WebView,
        // por isso apresentamo-nos como o Safari da mesma versão do iOS.
        let ver = UIDevice.current.systemVersion.split(separator: ".").prefix(2).joined(separator: ".")
        w.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(ver) Safari/605.1.15"
        return w
    }
    private func addTab(config: WKWebViewConfiguration? = nil) -> Tab {
        let t = Tab(makeWeb(config))
        t.obs.append(t.web.observe(\.url) { [weak self] _, _ in self?.refresh() })
        t.obs.append(t.web.observe(\.title) { [weak self] _, _ in self?.rebuildTabs() })
        tabs.append(t); body.addSubview(t.web); select(tabs.count - 1)
        return t
    }
    private func showList(_ title: String, _ items: [[String]]) {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "\"", with: "&quot;") }
        let rows = items.map { "<p><a href=\"\(esc($0[1]))\">\(esc($0[0]))</a></p>" }.joined()
        _ = addTab()
        web.loadHTMLString("<meta charset=utf-8><style>body{font:16px -apple-system;background:#1e1e1e;color:#eee;padding:32px}a{color:#6cf}</style><h2>\(title)</h2>" + (rows.isEmpty ? "Ainda vazio." : rows), baseURL: nil)
    }
    private func toggleMenu() {
        if let m = menu { m.removeFromSuperview(); menu = nil; return }
        let block = UserDefaults.standard.bool(forKey: "adblock")
        let rows: [(String, () -> Void)] = [
            ("Novo separador", { [weak self] in self?.newBlankTab() }),
            ("Separador privado", { [weak self] in
                let c = WKWebViewConfiguration(); c.websiteDataStore = .nonPersistent()
                c.userContentController.addUserScript(WKUserScript(source: BrowserWindow.js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
                _ = self?.addTab(config: c); self?.load("duckduckgo.com") }),
            ("☆ Guardar favorito", { [weak self] in if let w = self?.web, let u = w.url { History.add("favs", w.title ?? u.absoluteString, u.absoluteString) } }),
            ("Favoritos", { [weak self] in self?.showList("Favoritos", History.favs) }),
            ("Histórico", { [weak self] in self?.showList("Histórico", History.items) }),
            ("Transferências", { [weak self] in self?.showList("Transferências", History.downloads) }),
            ("Aumentar zoom", { [weak self] in self?.userZoom += 0.1; self?.setNeedsLayout() }),
            ("Diminuir zoom", { [weak self] in self?.userZoom = max(0.5, (self?.userZoom ?? 1) - 0.1); self?.setNeedsLayout() }),
            (block ? "Bloquear anúncios ✓" : "Bloquear anúncios", { [weak self] in UserDefaults.standard.set(!block, forKey: "adblock"); if let w = self?.web { AdBlock.apply(w) } }),
            ("Limpar histórico", { UserDefaults.standard.removeObject(forKey: "history") })
        ]
        let m = UIView(frame: CGRect(x: body.bounds.width - 232, y: 4, width: 224, height: CGFloat(rows.count) * 34 + 8))
        m.backgroundColor = UIColor(white: 0.16, alpha: 0.98); m.layer.cornerRadius = 12
        for (i, r) in rows.enumerated() {
            let t = Tappable(frame: CGRect(x: 0, y: 4 + CGFloat(i) * 34, width: 224, height: 34))
            let l = UILabel(frame: CGRect(x: 14, y: 0, width: 200, height: 34)); l.text = r.0; l.textColor = .white; l.font = .systemFont(ofSize: 14)
            t.addSubview(l); t.onTap = { [weak self] in self?.toggleMenu(); r.1() }; m.addSubview(t)
        }
        body.addSubview(m); menu = m
    }
    private func newBlankTab() { _ = addTab(); load("google.com") }
    /// Abre um link num separador novo.
    func openInNewTab(_ u: URL) { _ = addTab(); web.load(URLRequest(url: u)) }
    private func select(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        cur = i; editing = false; webFocus = false
        rebuildTabs(); refresh(); setNeedsLayout()
    }
    private func closeTab(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        if tabs.count == 1 { onClose?(); return }
        let t = tabs.remove(at: i); t.web.removeFromSuperview()
        if i < cur { cur -= 1 }
        select(min(cur, tabs.count - 1))
    }
    private func rebuildTabs() {
        tabViews.forEach { $0.removeFromSuperview() }; tabViews = []
        for (i, t) in tabs.enumerated() {
            let v = Tappable(); v.layer.cornerRadius = 8; v.layer.cornerCurve = .continuous
            v.backgroundColor = UIColor(white: 1, alpha: i == cur ? 0.16 : 0.05)
            let l = UILabel(); l.tag = 1; l.font = .systemFont(ofSize: 12, weight: .medium); l.textColor = .white
            let title = t.web.title ?? ""
            l.text = title.isEmpty ? (t.web.url?.host ?? "Nova aba") : title
            let x = Tappable(); x.tag = 2
            let xi = UIImageView(image: UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)))
            xi.tintColor = .lightGray; xi.contentMode = .center; xi.frame = CGRect(x: 0, y: 0, width: 22, height: 22); x.addSubview(xi)
            x.onTap = { [weak self] in self?.closeTab(i) }
            v.addSubview(l); v.addSubview(x); v.onTap = { [weak self] in self?.select(i) }
            tabBar.addSubview(v); tabViews.append(v)
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let tbH: CGFloat = 36, w = body.bounds.width
        tabBar.frame = CGRect(x: 0, y: 0, width: w, height: tbH)
        let tw = min(220, (w - 44) / CGFloat(max(1, tabs.count)))
        for (i, v) in tabViews.enumerated() {
            v.frame = CGRect(x: 6 + CGFloat(i) * (tw + 4), y: 4, width: tw, height: 28)
            v.viewWithTag(1)?.frame = CGRect(x: 10, y: 0, width: max(10, tw - 40), height: 28)
            v.viewWithTag(2)?.frame = CGRect(x: tw - 26, y: 3, width: 22, height: 22)
        }
        plus.frame = CGRect(x: 6 + CGFloat(tabViews.count) * (tw + 4), y: 4, width: 28, height: 28)
        for (i, t) in tabs.enumerated() {
            t.web.frame = CGRect(x: 0, y: tbH, width: w, height: max(0, body.bounds.height - tbH)); t.web.isHidden = i != cur
        }
        address.frame = CGRect(x: barButtonsEnd + 8, y: 11, width: max(80, bounds.width - barButtonsEnd - 8 - barRightInset - 40), height: 30)
        menuBtn.frame.origin = CGPoint(x: bounds.width - 44, y: 11)
        for t in tabs { t.web.pageZoom = min(1, max(0.5, w / 1440)) * userZoom }
        addressLabel.frame = address.bounds.insetBy(dx: 10, dy: 0)
    }

    private func refresh() {
        addressLabel.textAlignment = editing ? .left : .center
        addressLabel.text = editing ? typed + "│" : (web.url?.host ?? "Pesquisar ou escrever endereço")
    }

    func load(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        var u: URL?
        if t.contains(".") && !t.contains(" ") { u = URL(string: t.hasPrefix("http") ? t : "https://" + t) }
        if u == nil { u = URL(string: "https://www.google.com/search?q=" + (t.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) }
        if let u { web.load(URLRequest(url: u)) }
    }
    func loadURL(_ u: URL) { web.load(URLRequest(url: u)) }
    override func openFile(_ u: URL) { web.loadFileURL(u, allowingReadAccessTo: FileStore.docs) }

    override var sessionState: [String: String] {
        let urls = tabs.compactMap { $0.web.url?.absoluteString }.filter { !$0.hasPrefix("file:") }
        guard !urls.isEmpty, let d = try? JSONSerialization.data(withJSONObject: urls), let s = String(data: d, encoding: .utf8) else { return [:] }
        return ["tabs": s, "cur": String(cur)]
    }
    override func restoreSession(_ st: [String: String]) {
        guard let s = st["tabs"], let d = s.data(using: .utf8), let urls = (try? JSONSerialization.jsonObject(with: d)) as? [String], !urls.isEmpty else { return }
        for (i, u) in urls.enumerated() {
            guard let url = URL(string: u) else { continue }
            if i > 0 { _ = addTab() }
            web.load(URLRequest(url: url))
        }
        select(min(Int(st["cur"] ?? "0") ?? 0, tabs.count - 1))
    }

    override func blur() { if editing { editing = false; refresh() }; webFocus = false }
    override func contentClick(_ p: CGPoint) {
        let q = web.convert(p, from: self)
        guard web.bounds.contains(q) else { return }
        webFocus = true
        web.evaluateJavaScript("__dk.click(\(q.x),\(q.y),\(web.bounds.width))")
    }
    override func keyType(_ s: String) {
        if editing { typed += s; refresh() } else if webFocus { web.evaluateJavaScript("__dk.type(\(BrowserWindow.q(s)))") }
    }
    override func keyBackspace() {
        if editing { _ = typed.popLast(); refresh() } else if webFocus { web.evaluateJavaScript("__dk.del()") }
    }
    override func keyEnter() {
        if editing { editing = false; load(typed); refresh(); webFocus = true } else if webFocus { web.evaluateJavaScript("__dk.enter()") }
    }
    override func keySpecial(_ k: String) { if !editing { web.evaluateJavaScript("__dk.key('\(k)')") } }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) { web.evaluateJavaScript("window.scrollBy(\(-x * 30),\(-y * 30))") }
}

extension BrowserWindow: WKNavigationDelegate {
    // Tudo abre aqui dentro: esquemas de outras apps (intent://, itms://...) são ignorados.
    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        if w.configuration.websiteDataStore.isPersistent, let u = w.url, u.scheme?.hasPrefix("http") == true { History.add("history", w.title ?? u.absoluteString, u.absoluteString) }
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let att = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") ?? false
        decisionHandler(att || !r.canShowMIMEType ? .download : .allow)
    }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if a.shouldPerformDownload { decisionHandler(.download); return }
        let s = a.request.url?.scheme?.lowercased() ?? ""
        decisionHandler(["http", "https", "file", "about", "blob", "data"].contains(s) ? .allow : .cancel)
    }
}

extension BrowserWindow: WKUIDelegate {
    // Links que abrem em "nova janela" abrem num separador novo
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        addTab(config: c).web
    }
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping () -> Void) { completionHandler() }
    // Câmara e microfone (Meet, Kahoot...): o iOS pergunta ao utilizador.
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) { decisionHandler(.prompt) }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) { completionHandler(true) }
}
