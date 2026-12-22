import UIKit
import Photos

/// Fotos: pede acesso à biblioteca e deixa escolher fotos diretamente aqui (fundo de ecrã, guardar nos Ficheiros).
final class PhotosWindow: DeskWindow {
    override var appName: String { "Fotos" }
    private var assets: [PHAsset] = [], thumbs: [Tappable] = []
    private var sel: Int?, lastIdx: Int?, lastTime = Date.distantPast
    private var viewing = false, current: UIImage?
    private var thumbSize: CGFloat = 130
    private let sc = UIScrollView(), msg = UILabel(), allow = Tappable(), viewer = UIImageView()
    private let mgr = PHCachingImageManager()

    init(frame: CGRect) {
        super.init(kind: .photos, frame: frame)
        titleLabel.text = "Fotos"
        body.backgroundColor = UIColor(white: 0.08, alpha: 1)
        sc.contentInset.bottom = 90
        msg.numberOfLines = 0; msg.textAlignment = .center; msg.textColor = UIColor(white: 1, alpha: 0.6); msg.font = .systemFont(ofSize: 16)
        allow.backgroundColor = .systemBlue; allow.layer.cornerRadius = 22; allow.layer.cornerCurve = .continuous
        let l = UILabel(); l.text = "Permitir acesso às Fotos"; l.textColor = .white; l.font = .systemFont(ofSize: 16, weight: .semibold); l.textAlignment = .center; l.tag = 1; allow.addSubview(l)
        allow.onTap = { [weak self] in PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in DispatchQueue.main.async { self?.check() } } }
        viewer.contentMode = .scaleAspectFit; viewer.isHidden = true
        [sc, msg, allow, viewer].forEach { body.addSubview($0) }
        addTool("photo.fill", "Fundo", tint: .systemPink) { [weak self] in self?.withImage { Wallpaper.set($0) } }
        addTool("square.and.arrow.down", "Guardar", tint: .systemGreen) { [weak self] in self?.withImage { self?.saveCopy($0) } }
        addTool("square.grid.3x3.fill", "Grelha") { [weak self] in self?.viewing = false; self?.setNeedsLayout() }
        check()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func check() {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized, .limited: msg.text = nil; allow.isHidden = true; loadAssets()
        case .notDetermined: msg.text = "Permite o acesso para veres e escolheres fotos aqui, no ecrã grande."; allow.isHidden = false
        default: msg.text = "Sem acesso às Fotos.\nAtiva em Definições do iPhone → Desk → Fotos."; allow.isHidden = true }
        setNeedsLayout()
    }

    private func loadAssets() {
        let o = PHFetchOptions(); o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]; o.fetchLimit = 300
        assets = []; PHAsset.fetchAssets(with: .image, options: o).enumerateObjects { a, _, _ in self.assets.append(a) }
        thumbs.forEach { $0.removeFromSuperview() }; thumbs = []
        let ro = PHImageRequestOptions(); ro.deliveryMode = .opportunistic; ro.isNetworkAccessAllowed = true; ro.resizeMode = .fast
        for (i, a) in assets.enumerated() {
            let t = Tappable(); t.backgroundColor = UIColor(white: 1, alpha: 0.06); t.layer.cornerRadius = 8; t.layer.cornerCurve = .continuous; t.clipsToBounds = true
            let iv = UIImageView(); iv.contentMode = .scaleAspectFill; iv.clipsToBounds = true; iv.tag = 1; t.addSubview(iv)
            mgr.requestImage(for: a, targetSize: CGSize(width: 320, height: 320), contentMode: .aspectFill, options: ro) { img, _ in iv.image = img }
            t.onTap = { [weak self] in self?.tap(i) }
            sc.addSubview(t); thumbs.append(t)
        }
        if assets.isEmpty { msg.text = "Sem fotos para mostrar." }
        setNeedsLayout()
    }

    private func tap(_ i: Int) {
        let now = Date()
        if lastIdx == i, now.timeIntervalSince(lastTime) < 0.5 { lastIdx = nil; open(i); return }
        lastIdx = i; lastTime = now; sel = i
        for (k, t) in thumbs.enumerated() { t.layer.borderWidth = k == i ? 3 : 0; t.layer.borderColor = UIColor.systemBlue.cgColor }
    }

    private func fullImage(_ i: Int, _ done: @escaping (UIImage) -> Void) {
        let o = PHImageRequestOptions(); o.deliveryMode = .highQualityFormat; o.isNetworkAccessAllowed = true
        mgr.requestImage(for: assets[i], targetSize: CGSize(width: 2400, height: 2400), contentMode: .aspectFit, options: o) { img, _ in
            if let img { DispatchQueue.main.async { done(img) } } }
    }
    private func open(_ i: Int) {
        sel = i
        fullImage(i) { [weak self] img in self?.current = img; self?.viewer.image = img; self?.viewing = true; self?.setNeedsLayout() }
    }
    private func withImage(_ use: @escaping (UIImage) -> Void) {
        if viewing, let c = current { use(c) } else if let i = sel { fullImage(i, use) }
    }
    private func saveCopy(_ img: UIImage) {
        let u = FileStore.unique("Foto.jpg", in: FileStore.root.appendingPathComponent("Imagens"))
        try? img.jpegData(compressionQuality: 0.92)?.write(to: u)
        NotificationCenter.default.post(name: .filesChanged, object: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        msg.frame = CGRect(x: 30, y: body.bounds.midY - 70, width: body.bounds.width - 60, height: 70)
        allow.frame = CGRect(x: body.bounds.midX - 130, y: body.bounds.midY + 10, width: 260, height: 44); allow.viewWithTag(1)?.frame = allow.bounds
        sc.frame = body.bounds; sc.isHidden = viewing || assets.isEmpty
        viewer.frame = body.bounds; viewer.isHidden = !viewing
        let cols = max(2, Int(body.bounds.width / (thumbSize + 8))), size = (body.bounds.width - CGFloat(cols + 1) * 8) / CGFloat(cols)
        for (i, t) in thumbs.enumerated() {
            t.frame = CGRect(x: 8 + CGFloat(i % cols) * (size + 8), y: 8 + CGFloat(i / cols) * (size + 8), width: size, height: size)
            t.viewWithTag(1)?.frame = t.bounds
        }
        sc.contentSize = CGSize(width: body.bounds.width, height: 16 + CGFloat((thumbs.count + cols - 1) / cols) * (size + 8))
    }
    override func keySpecial(_ k: String) { if k == "Escape" { viewing = false; setNeedsLayout() } }
    override func scrolled(_ x: CGFloat, _ y: CGFloat) {
        let m = max(0, sc.contentSize.height + 90 - sc.bounds.height)
        sc.contentOffset.y = min(max(0, sc.contentOffset.y - y * 30), m)
    }
}
