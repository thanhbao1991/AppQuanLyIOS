import CoreLocation
import MapLibre
import SwiftUI
import UIKit

// BẢN SAO bản đồ quán của APP KHÁCH (AppDatHangIOS/Sources/BanDoQuan.swift, 20/12/2026 — chủ quán: màn "Chỗ giao đã ghim"
// dùng bản đồ 7,5 km giống app đặt hàng, không dùng bản đồ 15 km của "Bản đồ khách hàng"). Sửa kiểu vẽ bên app khách
// thì sửa cả đây. Khác bản gốc: tên đường lấy qua /api/Map/ban-do/khach (nhân viên), không đóng gói nền, không chọn điểm.
// Gốc: bản đồ CỦA QUÁN cho khách chọn chỗ giao (17/12/2026, thay Apple Maps — chủ quán: "map của tôi đầy đủ hơn, lại
// còn offline"). Cùng nguồn với "Bản đồ khách hàng" của app quản lý (AppQuanLyIOS/BanDoOfflineView.swift):
// - Nền (hình đường, sông, khu dân cư) dựng từ OpenStreetMap: /ban-do/nen-khach.geojson (7,5 km quanh quán; app quản lý dùng nen.geojson 15 km) — ĐÓNG GÓI SẴN trong app
//   (Resources/ban-do-nen.geojson) để mở là có, mất mạng vẫn dùng; có bản mới (ETag đổi) thì tải về thay.
// - Tên đường quán gắn + địa danh (trường, UBND, cây xăng, bưu điện…): /api/dat-hang/ban-do (ETag), lưu máy.
// Khách CHẠM vào bản đồ để đặt ghim (kéo ghim trên Apple Maps quá khó thao tác).

/// Toạ độ quán — trùng ShippingFeeHelper.ShopLat/ShopLong ở backend.
let toaDoQuan = CLLocationCoordinate2D(latitude: 12.7095521, longitude: 108.3016576)

/// Thuộc tính @Published chỉ đổi trong các hàm @MainActor.
final class BanDoQuanDuLieu: ObservableObject {
    static let shared = BanDoQuanDuLieu()

    /// Nền đã bỏ các khúc quán xoá (GeoJSON).
    @Published private(set) var nen: Data?
    /// Lớp tên đường + địa danh (GeoJSON).
    @Published private(set) var ten: Data?
    /// Tăng mỗi lần dữ liệu đổi — bản đồ nạp lại source.
    @Published private(set) var phienBan = 0

    private var nenGoc: Data?
    private var xoa: Set<Int64> = []
    private var duongCoTen: [(ten: String, line: [CLLocationCoordinate2D])] = []
    private var daNapMay = false
    private var dangTai = false
    private var lanTaiCuoi: Date?

    private static let nenURL = URL(string: "https://api.denncoffee.com/ban-do/nen-khach.geojson")!
    /// ETag của bản nền đóng gói trong app (lúc build 17/12/2026) — máy chủ chưa đổi thì khỏi tải lại ~5MB.
    private static let etagNenDongGoi = "\"1dd783bbad39672\""
    private static let khoaEtagNen = "banDoQuan.nen.etag"
    private static let khoaEtagTen = "banDoQuan.ten.etag"

    private static var thuMuc: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ban-do-quan", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    private static func doc(_ ten: String) -> Data? { try? Data(contentsOf: thuMuc.appendingPathComponent(ten)) }
    private static func ghi(_ data: Data, _ ten: String) { try? data.write(to: thuMuc.appendingPathComponent(ten), options: .atomic) }

    /// Mở màn có bản đồ: hiện ngay bản trên máy, rồi làm mới từ mạng (tối đa 10 phút/lần).
    @MainActor
    func napNeuCan() async {
        if !daNapMay {
            daNapMay = true
            let (n, t) = await Task.detached(priority: .userInitiated) { () -> (Data?, Data?) in
                let n = Self.doc("nen.geojson")
                    ?? Bundle.main.url(forResource: "ban-do-nen", withExtension: "geojson").flatMap { try? Data(contentsOf: $0) }
                return (n, Self.doc("ten.geojson"))
            }.value
            nenGoc = n
            if let t { await datTen(t) }
            await locNen()
            phienBan += 1
        }
        if let l = lanTaiCuoi, Date().timeIntervalSince(l) < 600 { return }
        guard !dangTai else { return }
        dangTai = true
        defer { dangTai = false }
        lanTaiCuoi = Date()
        async let nMoi = Self.taiNen(coTrenMay: Self.doc("nen.geojson") != nil)
        async let tMoi = Self.taiTen()
        let (n, t) = await (nMoi, tMoi)
        var doi = false
        if let n { nenGoc = n; doi = true }
        if let t { await datTen(t); doi = true }
        if doi {
            await locNen()
            phienBan += 1
        }
    }

    /// Tên đường gần điểm nhất (≤ 60 m) — hiện "Gần: …" cho khách biết mình chọn đúng chỗ chưa.
    func tenDuongGan(_ c: CLLocationCoordinate2D) -> String? {
        var tot: (ten: String, kc: Double)?
        for d in duongCoTen {
            let kc = Self.khoangCach(c, d.line)
            if kc <= 60, tot == nil || kc < tot!.kc { tot = (d.ten, kc) }
        }
        return tot?.ten
    }

    // MARK: - Tải / xử lý

    private static func taiNen(coTrenMay: Bool) async -> Data? {
        var req = URLRequest(url: nenURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 60
        let etag = coTrenMay ? UserDefaults.standard.string(forKey: khoaEtagNen) : etagNenDongGoi
        if let etag { req.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        guard let kq = try? await URLSession.shared.data(for: req), let http = kq.1 as? HTTPURLResponse,
              http.statusCode == 200, !kq.0.isEmpty else { return nil }
        let data = kq.0
        ghi(data, "nen.geojson")
        if let e = http.value(forHTTPHeaderField: "ETag") { UserDefaults.standard.set(e, forKey: khoaEtagNen) }
        return data
    }

    private static func taiTen() async -> Data? {
        let daCo = doc("ten.geojson") != nil
        let kq = await APIClient.shared.getBanDoKhach(etag: daCo ? UserDefaults.standard.string(forKey: khoaEtagTen) : nil)
        guard let data = kq.data else { return nil }
        ghi(data, "ten.geojson")
        if let e = kq.etag { UserDefaults.standard.set(e, forKey: khoaEtagTen) }
        return data
    }

    @MainActor
    private func datTen(_ data: Data) async {
        let kq = await Task.detached(priority: .userInitiated) { Self.docTen(data) }.value
        ten = data
        xoa = kq.xoa
        duongCoTen = kq.duong
    }

    private static func docTen(_ data: Data) -> (xoa: Set<Int64>, duong: [(ten: String, line: [CLLocationCoordinate2D])]) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return ([], []) }
        let xoa = Set(((obj["xoa"] as? [NSNumber]) ?? []).map { $0.int64Value })
        var duong: [(ten: String, line: [CLLocationCoordinate2D])] = []
        for f in (obj["features"] as? [[String: Any]]) ?? [] {
            guard let p = f["properties"] as? [String: Any], let n = p["n"] as? String,
                  let g = p["g"] as? String, ["tay", "nhan-tay", "nhan-osm"].contains(g),
                  let geo = f["geometry"] as? [String: Any], let cs = geo["coordinates"] as? [[Double]] else { continue }
            let line = cs.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) : nil }
            if !line.isEmpty { duong.append((n, line)) }
        }
        return (xoa, duong)
    }

    @MainActor
    private func locNen() async {
        guard let goc = nenGoc else { nen = nil; return }
        let xoa = self.xoa
        if xoa.isEmpty { nen = goc; return }
        nen = await Task.detached(priority: .userInitiated) { () -> Data? in
            guard var obj = try? JSONSerialization.jsonObject(with: goc) as? [String: Any],
                  let fs = obj["features"] as? [[String: Any]] else { return goc }
            obj["features"] = fs.filter { f in
                guard let w = ((f["properties"] as? [String: Any])?["w"] as? NSNumber)?.int64Value else { return true }
                return !xoa.contains(w)
            }
            return (try? JSONSerialization.data(withJSONObject: obj)) ?? goc
        }.value
    }

    /// Khoảng cách (m) từ điểm tới đường gấp khúc (xấp xỉ phẳng — đủ cho vài trăm mét).
    static func khoangCach(_ c: CLLocationCoordinate2D, _ pts: [CLLocationCoordinate2D]) -> Double {
        let kx = cos(c.latitude * .pi / 180) * 111_320, ky = 110_574.0
        func xy(_ q: CLLocationCoordinate2D) -> (Double, Double) { ((q.longitude - c.longitude) * kx, (q.latitude - c.latitude) * ky) }
        if pts.count == 1 { let a = xy(pts[0]); return hypot(a.0, a.1) }
        var best = Double.infinity
        for i in 0..<(pts.count - 1) {
            let a = xy(pts[i]), b = xy(pts[i + 1])
            let dx = b.0 - a.0, dy = b.1 - a.1
            let len2 = dx * dx + dy * dy
            let t = len2 == 0 ? 0 : max(0, min(1, -(a.0 * dx + a.1 * dy) / len2))
            best = min(best, hypot(a.0 + t * dx, a.1 + t * dy))
        }
        return best
    }
}

// MARK: - Bản đồ

/// Bản đồ quán (MapLibre). `tuongTac = false`: ô xem trước ở trang Thanh toán (không kéo/chạm được).
/// `yeuCauCanGiua` đổi → đưa bản đồ về giữa ghim (vd vừa lấy GPS); khách chạm đặt ghim thì KHÔNG nhảy bản đồ.
struct BanDoQuanMapView: UIViewRepresentable {
    @ObservedObject var duLieu = BanDoQuanDuLieu.shared
    var ghim: CLLocationCoordinate2D?
    /// Chưa có ghim thì canh giữa ở đây (đường của địa chỉ khi không ra số nhà — 18/12/2026), không vẽ ghim.
    var tam: CLLocationCoordinate2D? = nil
    /// Ghim MỜ 50% (chủ quán 19/12/2026): đầu hẻm của "Hẻm N đường X" — gợi ý, chưa phải chỗ giao. Có ghim thật thì ẩn.
    var ghimMo: CLLocationCoordinate2D? = nil
    var tuongTac: Bool = true
    /// Chữ dưới ghim (ô xem trước ở trang Thanh toán: tên đường của địa chỉ đang chọn — 18/12/2026).
    var tenGhim: String? = nil
    var yeuCauCanGiua: Int = 0
    var onCham: ((CLLocationCoordinate2D) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(frame: .zero, styleURL: Self.styleURL())
        map.delegate = context.coordinator
        map.setCenter(ghim ?? tam ?? toaDoQuan, zoomLevel: ghim == nil && tam == nil ? 15 : 16.5, animated: false)
        map.minimumZoomLevel = 11
        map.maximumZoomLevel = 19
        map.allowsRotating = false
        map.allowsTilting = false
        map.isUserInteractionEnabled = tuongTac
        map.logoView.isHidden = true
        map.attributionButtonPosition = .bottomLeft
        if tuongTac, onCham != nil {
            let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.cham(_:)))
            // Chạm đúp để phóng to không bị tính là chạm đặt ghim.
            for g in map.gestureRecognizers ?? [] {
                if let t = g as? UITapGestureRecognizer, t.numberOfTapsRequired == 2 { tap.require(toFail: t) }
            }
            map.addGestureRecognizer(tap)
        }
        if tuongTac {
            // Chấm vị trí của khách: xanh dương kiểu Bản đồ Apple (17/12: chấm mặc định ăn màu tint trắng
            // của thanh điều hướng → thành chấm tròn trắng khó hiểu).
            map.tintColor = .systemBlue
            map.showsUserLocation = CLLocationManager().authorizationStatus == .authorizedWhenInUse
                || CLLocationManager().authorizationStatus == .authorizedAlways
        }
        context.coordinator.daCanGiua = yeuCauCanGiua
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        context.coordinator.cha = self
        context.coordinator.capNhat(map)
        if context.coordinator.daCanGiua != yeuCauCanGiua {
            context.coordinator.daCanGiua = yeuCauCanGiua
            if let ghim { map.setCenter(ghim, zoomLevel: max(map.zoomLevel, 16.5), animated: true) }
        } else if !tuongTac {
            // Ô xem trước: luôn giữ ghim (hoặc đường của địa chỉ, không có thì QUÁN) ở giữa.
            map.setCenter(ghim ?? tam ?? toaDoQuan, zoomLevel: 16, animated: false)
        }
    }

    static func styleURL() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ban-do-quan-style-v1.json")
        try? kieuBanDoQuan.data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var cha: BanDoQuanMapView
        var daCanGiua = 0
        private var styleSanSang = false
        private var phienDaNap = -1

        init(_ cha: BanDoQuanMapView) { self.cha = cha }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            for l in BieuTuongDiaDanh.tatCaMa { style.setImage(BieuTuongDiaDanh.anh(l), forName: "dd-\(l)") }
            style.setImage(BieuTuongDiaDanh.ghimGiao(), forName: "ghim-giao")
            styleSanSang = true
            phienDaNap = -1
            // setCenter lúc tạo (khung còn 0×0) bị lệch khi bản đồ có kích thước thật → canh giữa lại
            // (chủ quán 18/12/2026: quán không nằm giữa ô xem trước).
            mapView.setCenter(cha.ghim ?? cha.tam ?? toaDoQuan, animated: false)
            capNhat(mapView)
        }

        func capNhat(_ map: MLNMapView) {
            guard styleSanSang, let style = map.style else { return }
            if phienDaNap != cha.duLieu.phienBan {
                phienDaNap = cha.duLieu.phienBan
                datShape(style, "nen", cha.duLieu.nen)
                datShape(style, "ten", cha.duLieu.ten)
                BieuTuongDiaDanh.dangKyTheoDuLieu(style, cha.duLieu.ten)
                let q = MLNPointFeature()
                q.coordinate = toaDoQuan
                q.attributes = ["n": "Đenn Coffee"]
                (style.source(withIdentifier: "quan") as? MLNShapeSource)?.shape = q
            }
            var ds: [MLNShape & MLNFeature] = []
            if let g = cha.ghim {
                let f = MLNPointFeature()
                f.coordinate = g
                if let t = cha.tenGhim { f.attributes = ["n": t] }
                ds.append(f)
            } else if let m = cha.ghimMo {
                let f = MLNPointFeature()
                f.coordinate = m
                f.attributes = ["mo": 1]
                ds.append(f)
            }
            (style.source(withIdentifier: "ghim") as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: ds)
        }

        private func datShape(_ style: MLNStyle, _ id: String, _ data: Data?) {
            guard let src = style.source(withIdentifier: id) as? MLNShapeSource, let data,
                  let shape = try? MLNShape(data: data, encoding: String.Encoding.utf8.rawValue) else { return }
            src.shape = shape
        }

        @objc func cham(_ g: UITapGestureRecognizer) {
            guard g.state == .ended, let map = g.view as? MLNMapView else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            cha.onCham?(map.convert(g.location(in: map), toCoordinateFrom: map))
        }
    }
}

// MARK: - Biểu tượng

/// Biểu tượng địa danh — mã loại khớp backend (BanDoOsmService.LoaiDiaDanh), màu giống app quản lý.
enum BieuTuongDiaDanh {
    private static let kieu: [String: (String, Int)] = [
        "cong-an": ("shield.fill", 0x1E3A8A), "ubnd": ("building.columns.fill", 0xB91C1C),
        "xang": ("fuelpump.fill", 0xEA580C), "cho": ("basket.fill", 0x92400E),
        "truong": ("graduationcap.fill", 0x2563EB), "y-te": ("cross.case.fill", 0xDC2626),
        "ton-giao": ("bell.fill", 0x7C3AED), "ngan-hang": ("banknote.fill", 0x047857),
        "sieu-thi": ("cart.fill", 0x15803D), "dien-thoai": ("iphone", 0xCA8A04),
        "dien-may": ("tv.fill", 0x0369A1), "nha-thuoc": ("pills.fill", 0x0E7490),
        "me-be": ("figure.and.child.holdinghands", 0xDB2777), "thoi-trang": ("tshirt.fill", 0xA16207),
        "the-thao": ("sportscourt.fill", 0x16A34A), "nha-sach": ("book.fill", 0x9333EA), "xe-may": ("scooter", 0x4338CA),
        "khach-san": ("bed.double.fill", 0x0F766E), "khac": ("mappin", 0x4B5563),
    ]

    static var tatCaMa: [String] { Array(kieu.keys) }

    private static func mau(_ v: Int) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    static func anh(_ loai: String) -> UIImage {
        let (icon, m) = kieu[loai] ?? kieu["khac"]!
        let co: CGFloat = 24
        return UIGraphicsImageRenderer(size: CGSize(width: co, height: co)).image { _ in
            let vong = UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: co - 2, height: co - 2))
            mau(m).setFill()
            vong.fill()
            UIColor.white.setStroke()
            vong.lineWidth = 1.5
            vong.stroke()
            let cfg = UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            if let a = (UIImage(systemName: icon, withConfiguration: cfg) ?? UIImage(systemName: "mappin", withConfiguration: cfg))?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                a.draw(in: CGRect(x: (co - a.size.width) / 2, y: (co - a.size.height) / 2, width: a.size.width, height: a.size.height))
            }
        }
    }

    /// Icon theo KIỂU ĐI KÈM DỮ LIỆU (backend KieuLoaiDiaDanh gắn "ic"/"mau" vào từng địa danh — 20/12/2026): loại mới
    /// thêm ở backend là hiện đúng icon/màu, không cần ra bản app. Thiếu thì dùng bảng cũ theo mã loại.
    static func anh(icon: String, mauHex: String) -> UIImage {
        var v: UInt64 = 0
        Scanner(string: mauHex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
        let m = UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        let co: CGFloat = 24
        return UIGraphicsImageRenderer(size: CGSize(width: co, height: co)).image { _ in
            let vong = UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: co - 2, height: co - 2))
            m.setFill()
            vong.fill()
            UIColor.white.setStroke()
            vong.lineWidth = 1.5
            vong.stroke()
            let cfg = UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            if let a = (UIImage(systemName: icon, withConfiguration: cfg) ?? UIImage(systemName: "mappin", withConfiguration: cfg))?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                a.draw(in: CGRect(x: (co - a.size.width) / 2, y: (co - a.size.height) / 2, width: a.size.width, height: a.size.height))
            }
        }
    }

    /// Đăng ký ảnh "dd-<loại>" cho mọi loại có trong lớp tên (g = "dd") theo ic/mau backend gửi.
    static func dangKyTheoDuLieu(_ style: MLNStyle, _ data: Data?) {
        guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        var da = Set<String>()
        for f in (obj["features"] as? [[String: Any]]) ?? [] {
            guard let p = f["properties"] as? [String: Any], (p["g"] as? String) == "dd",
                  let l = p["l"] as? String, let ic = p["ic"] as? String, let mau = p["mau"] as? String,
                  da.insert(l).inserted else { continue }
            style.setImage(anh(icon: ic, mauHex: mau), forName: "dd-\(l)")
        }
    }

    /// Ghim giao hàng: giọt đỏ, mũi nhọn ở đáy ảnh (style đặt icon-anchor = bottom).
    static func ghimGiao() -> UIImage {
        let w: CGFloat = 34, h: CGFloat = 46
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { _ in
            let p = UIBezierPath()
            let r = w / 2 - 2
            let tam = CGPoint(x: w / 2, y: r + 2)
            p.addArc(withCenter: tam, radius: r, startAngle: .pi * 0.8, endAngle: .pi * 0.2, clockwise: true)
            p.addLine(to: CGPoint(x: w / 2, y: h - 1))
            p.close()
            UIColor(red: 0xE5 / 255, green: 0x39 / 255, blue: 0x35 / 255, alpha: 1).setFill()
            p.fill()
            UIColor.white.setStroke()
            p.lineWidth = 2
            p.stroke()
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: tam.x - 5.5, y: tam.y - 5.5, width: 11, height: 11)).fill()
        }
    }
}

// MARK: - Style

/// Rút từ style "Bản đồ khách hàng" của app quản lý: chỉ nền + tên đường + địa danh + quán + ghim giao.
private let kieuBanDoQuan = #"""
{
  "version": 8,
  "name": "denn-ban-do-khach",
  "glyphs": "https://api.denncoffee.com/ban-do/fonts/{fontstack}/{range}.pbf",
  "sources": {
    "nen": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []},
            "attribution": "© OpenStreetMap contributors"},
    "ten": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "quan": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "ghim": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}}
  },
  "layers": [
    {"id": "nen-mau", "type": "background", "paint": {"background-color": "#F2EFE9"}},
    {"id": "vung", "type": "fill", "source": "nen", "filter": ["==", ["get", "k"], "landuse"],
     "paint": {"fill-color": ["match", ["get", "c"], ["forest", "wood"], "#DCE9CF", "residential", "#E9E5DC", "#ECEAD8"], "fill-opacity": 0.7}},
    {"id": "nuoc", "type": "fill", "source": "nen", "filter": ["==", ["get", "k"], "water"],
     "paint": {"fill-color": "#AAD3DF"}},
    {"id": "song", "type": "line", "source": "nen", "filter": ["==", ["get", "k"], "waterway"],
     "paint": {"line-color": "#AAD3DF", "line-width": ["interpolate", ["linear"], ["zoom"], 12, 1, 17, 3]}},
    {"id": "duong-vien", "type": "line", "source": "nen",
     "filter": ["all", ["==", ["get", "k"], "road"], ["!", ["in", ["get", "c"], ["literal", ["track", "path", "footway", "steps", "cycleway", "bridleway"]]]]],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#D6CEC0",
               "line-width": ["interpolate", ["exponential", 1.6], ["zoom"],
                 12, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 3.5, ["secondary", "tertiary"], 2.5, 1.2],
                 18, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 26, ["secondary", "tertiary"], 22, 16]]}},
    {"id": "duong-ve-vien", "type": "line", "source": "ten", "filter": ["==", ["get", "g"], "ve"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#D6CEC0", "line-width": ["interpolate", ["exponential", 1.6], ["zoom"], 12, 1.2, 18, 16]}},
    {"id": "duong", "type": "line", "source": "nen", "filter": ["==", ["get", "k"], "road"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": ["match", ["get", "c"],
                 ["motorway", "motorway_link"], "#E892A2",
                 ["trunk", "trunk_link", "primary", "primary_link"], "#FCD6A4",
                 ["secondary", "secondary_link"], "#F7FABF",
                 ["track", "path", "footway", "steps", "cycleway", "bridleway"], "#B9A68C",
                 "#FFFFFF"],
               "line-width": ["interpolate", ["exponential", 1.6], ["zoom"],
                 12, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 2.5, ["secondary", "tertiary"], 1.8, ["track", "path", "footway"], 0.6, 0.8],
                 18, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 22, ["secondary", "tertiary"], 18, ["track", "path", "footway"], 3, 13]]}},
    {"id": "duong-ve", "type": "line", "source": "ten", "filter": ["==", ["get", "g"], "ve"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#FFFFFF", "line-width": ["interpolate", ["exponential", 1.6], ["zoom"], 12, 0.8, 18, 13]}},
    {"id": "ten-khu", "type": "symbol", "source": "ten", "minzoom": 12, "filter": ["==", ["get", "g"], "khu"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Italic"], "text-size": 12},
     "paint": {"text-color": "#6B5B8A", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dia-danh", "type": "symbol", "source": "nen", "filter": ["==", ["get", "k"], "place"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Italic"],
                "text-size": ["match", ["get", "c"], "town", 15, ["village", "suburb"], 13, 11]},
     "paint": {"text-color": "#6B5B8A", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "so-nha", "type": "symbol", "source": "ten", "minzoom": 15.5, "filter": ["==", ["get", "g"], "sn"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Regular"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 15.5, 9, 18, 12]},
     "paint": {"text-color": "#1B6B5F", "text-halo-color": "#FFFFFF", "text-halo-width": 1.4}},
    {"id": "dd-osm-nho", "type": "symbol", "source": "nen", "minzoom": 16, "filter": ["all", ["==", ["get", "k"], "dd"], ["!", ["in", ["get", "l"], ["literal", ["cho", "ubnd", "truong", "cong-an", "the-thao", "ngan-hang", "xang"]]]]],
     "layout": {"icon-image": ["concat", "dd-", ["get", "l"]], "icon-size": ["interpolate", ["linear"], ["zoom"], 12.5, 0.7, 16, 1],
                "icon-allow-overlap": true, "icon-ignore-placement": true,
                "text-field": ["get", "n"], "text-font": ["Noto Sans Regular"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 5, 14, 6.5, 16, 8, 18, 10],
                "text-offset": [0, 1.6], "text-anchor": "top", "text-max-width": 9, "text-optional": true},
     "paint": {"text-color": ["coalesce", ["get", "mau"], ["match", ["get", "l"], "cong-an", "#1E3A8A", "ubnd", "#B91C1C", "xang", "#C2410C", "cho", "#92400E", "truong", "#2563EB", "y-te", "#DC2626", "ton-giao", "#7C3AED", "ngan-hang", "#047857", "sieu-thi", "#15803D", "dien-thoai", "#A16207", "dien-may", "#0369A1", "nha-thuoc", "#0E7490", "me-be", "#DB2777", "thoi-trang", "#A16207", "the-thao", "#16A34A", "nha-sach", "#9333EA", "xe-may", "#4338CA", "khach-san", "#0F766E", "#4B5563"]], "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dd-quan-nho", "type": "symbol", "source": "ten", "minzoom": 16, "filter": ["all", ["==", ["get", "g"], "dd"], ["!=", ["coalesce", ["get", "lon"], 0], 1]],
     "layout": {"icon-image": ["concat", "dd-", ["get", "l"]], "icon-size": ["interpolate", ["linear"], ["zoom"], 12.5, 0.7, 16, 1],
                "icon-allow-overlap": true, "icon-ignore-placement": true,
                "text-field": ["step", ["zoom"], ["get", "n"], 17, ["format", ["get", "n"], {}, ["case", ["has", "dc"], ["concat", "\n", ["get", "dc"]], ""], {"font-scale": 0.8, "text-font": ["literal", ["Noto Sans Regular"]]}]], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 5, 14, 6.5, 16, 8, 18, 10],
                "text-offset": [0, 1.6], "text-anchor": "top", "text-max-width": 9, "text-optional": true},
     "paint": {"text-color": ["coalesce", ["get", "mau"], ["match", ["get", "l"], "cong-an", "#1E3A8A", "ubnd", "#B91C1C", "xang", "#C2410C", "cho", "#92400E", "truong", "#2563EB", "y-te", "#DC2626", "ton-giao", "#7C3AED", "ngan-hang", "#047857", "sieu-thi", "#15803D", "dien-thoai", "#A16207", "dien-may", "#0369A1", "nha-thuoc", "#0E7490", "me-be", "#DB2777", "thoi-trang", "#A16207", "the-thao", "#16A34A", "nha-sach", "#9333EA", "xe-may", "#4338CA", "khach-san", "#0F766E", "#4B5563"]], "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dd-osm-lon-ten", "type": "symbol", "source": "nen", "minzoom": 13.5, "filter": ["all", ["==", ["get", "k"], "dd"], ["in", ["get", "l"], ["literal", ["cho", "ubnd", "truong", "cong-an", "the-thao", "ngan-hang", "xang"]]]],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Regular"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 5, 14, 6.5, 16, 8, 18, 10],
                "text-variable-anchor": ["top", "bottom", "right", "left"], "text-radial-offset": 1.5, "text-max-width": 9},
     "paint": {"text-color": ["coalesce", ["get", "mau"], ["match", ["get", "l"], "cong-an", "#1E3A8A", "ubnd", "#B91C1C", "xang", "#C2410C", "cho", "#92400E", "truong", "#2563EB", "y-te", "#DC2626", "ton-giao", "#7C3AED", "ngan-hang", "#047857", "sieu-thi", "#15803D", "dien-thoai", "#A16207", "dien-may", "#0369A1", "nha-thuoc", "#0E7490", "me-be", "#DB2777", "thoi-trang", "#A16207", "the-thao", "#16A34A", "nha-sach", "#9333EA", "xe-may", "#4338CA", "khach-san", "#0F766E", "#4B5563"]], "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dd-quan-lon-ten", "type": "symbol", "source": "ten", "minzoom": 13.5, "filter": ["all", ["==", ["get", "g"], "dd"], ["==", ["coalesce", ["get", "lon"], 0], 1]],
     "layout": {"text-field": ["step", ["zoom"], ["get", "n"], 17, ["format", ["get", "n"], {}, ["case", ["has", "dc"], ["concat", "\n", ["get", "dc"]], ""], {"font-scale": 0.8, "text-font": ["literal", ["Noto Sans Regular"]]}]], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 5, 14, 6.5, 16, 8, 18, 10],
                "text-variable-anchor": ["top", "bottom", "right", "left"], "text-radial-offset": 1.5, "text-max-width": 9},
     "paint": {"text-color": ["coalesce", ["get", "mau"], ["match", ["get", "l"], "cong-an", "#1E3A8A", "ubnd", "#B91C1C", "xang", "#C2410C", "cho", "#92400E", "truong", "#2563EB", "y-te", "#DC2626", "ton-giao", "#7C3AED", "ngan-hang", "#047857", "sieu-thi", "#15803D", "dien-thoai", "#A16207", "dien-may", "#0369A1", "nha-thuoc", "#0E7490", "me-be", "#DB2777", "thoi-trang", "#A16207", "the-thao", "#16A34A", "nha-sach", "#9333EA", "xe-may", "#4338CA", "khach-san", "#0F766E", "#4B5563"]], "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "ten-hem-nho", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["all", ["in", ["get", "g"], ["literal", ["nhand-tay", "nhand-osm"]]], ["!=", ["coalesce", ["get", "d"], 0], 1], ["==", ["coalesce", ["get", "h"], 0], 1]],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 4.5, 14, 5.5, 16, 6.5, 18, 8],
                "text-rotate": ["get", "r"], "text-rotation-alignment": "map", "text-padding": 1},
     "paint": {"text-color": "#44403C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "ten-hem", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["all", ["in", ["get", "g"], ["literal", ["nhand-tay", "nhand-osm"]]], ["!=", ["coalesce", ["get", "d"], 0], 1], ["==", ["coalesce", ["get", "h"], 0], 1]],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 5.5, 14, 7, 16, 8.5, 18, 10.5],
                "text-rotate": ["get", "r"], "text-rotation-alignment": "map", "text-padding": 4},
     "paint": {"text-color": "#44403C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "ten-duong", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["all", ["in", ["get", "g"], ["literal", ["nhand-tay", "nhand-osm"]]], ["!=", ["coalesce", ["get", "d"], 0], 1], ["!=", ["coalesce", ["get", "h"], 0], 1]],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 6.5, 14, 8, 16, 9.5, 18, 12],
                "text-rotate": ["get", "r"], "text-rotation-alignment": "map", "text-padding": 4},
     "paint": {"text-color": "#44403C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "ten-hem-doc", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["all", ["in", ["get", "g"], ["literal", ["nhan-tay", "nhan-osm"]]], ["==", ["coalesce", ["get", "h"], 0], 1]],
     "layout": {"symbol-placement": "line", "symbol-spacing": 220, "text-max-angle": 40,
                "text-field": ["coalesce", ["get", "nk"], ["get", "n"]], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 5.5, 14, 7, 16, 8.5, 18, 10.5], "text-padding": 4},
     "paint": {"text-color": "#44403C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "ten-duong-doc", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["all", ["in", ["get", "g"], ["literal", ["nhan-tay", "nhan-osm"]]], ["!=", ["coalesce", ["get", "h"], 0], 1]],
     "layout": {"symbol-placement": "line", "symbol-spacing": 220, "text-max-angle": 40,
                "text-field": ["get", "n"], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 6.5, 14, 8, 16, 9.5, 18, 12], "text-padding": 4},
     "paint": {"text-color": "#44403C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dd-osm-lon", "type": "symbol", "source": "nen", "minzoom": 12.5, "filter": ["all", ["==", ["get", "k"], "dd"], ["in", ["get", "l"], ["literal", ["cho", "ubnd", "truong", "cong-an", "the-thao", "ngan-hang", "xang"]]]],
     "layout": {"icon-image": ["concat", "dd-", ["get", "l"]], "icon-size": ["interpolate", ["linear"], ["zoom"], 12.5, 0.7, 16, 1],
                "icon-padding": 1}},
    {"id": "dd-quan-lon", "type": "symbol", "source": "ten", "minzoom": 12.5, "filter": ["all", ["==", ["get", "g"], "dd"], ["==", ["coalesce", ["get", "lon"], 0], 1]],
     "layout": {"icon-image": ["concat", "dd-", ["get", "l"]], "icon-size": ["interpolate", ["linear"], ["zoom"], 12.5, 0.7, 16, 1],
                "icon-padding": 1}},
    {"id": "quan", "type": "circle", "source": "quan",
     "paint": {"circle-color": "#1E4E8C", "circle-radius": 9, "circle-stroke-color": "#FFFFFF", "circle-stroke-width": 2.5}},
    {"id": "quan-ten", "type": "symbol", "source": "quan",
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"], "text-size": 12,
                "text-offset": [0, 1.3], "text-anchor": "top", "text-allow-overlap": true},
     "paint": {"text-color": "#1E4E8C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.8}},
    {"id": "ghim", "type": "symbol", "source": "ghim",
     "layout": {"icon-image": "ghim-giao", "icon-anchor": "bottom", "icon-allow-overlap": true, "icon-ignore-placement": true, "text-ignore-placement": true,
                "text-field": ["coalesce", ["get", "n"], ""], "text-font": ["Noto Sans Bold"], "text-size": 12.5,
                "text-anchor": "top", "text-offset": [0, 0.35], "text-allow-overlap": true, "text-max-width": 14},
     "paint": {"text-color": "#1F2937", "text-halo-color": "#FFFFFF", "text-halo-width": 2,
               "icon-opacity": ["case", ["has", "mo"], 0.5, 1]}}
  ]
}
"""#
