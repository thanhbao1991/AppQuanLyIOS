import SwiftUI
import Security

// Ô "Máy chủ Contabo" trong Trợ lý ảo (chủ quán 23/12/2026): xem trạng thái VPS lấy THẲNG từ Contabo API (không qua
// backend — backend chết vẫn xem được), nút bật lại khi Contabo tắt máy, lịch trừ tiền + nhắc thẻ sắp hết hạn, nút mở
// trang thanh toán (Contabo không có API thanh toán — chủ quán tự đăng nhập, tự trả). Chỉ hiện cho tài khoản admin.
// Bộ canh tự bật chạy luân phiên ở laptop quầy + máy dev (scripts/canh-vps-contabo.ps1); ô này là chốt chặn thứ 3.

/// Thông tin Contabo API, nhập 1 lần, cất Keychain (chỉ máy này, không iCloud). Toàn quyền tài khoản Contabo —
/// chủ quán chấp nhận rủi ro (23/12/2026).
struct ContaboApiInfo: Codable, Equatable {
    var clientId = "INT-15329552"
    var clientSecret = ""
    var apiUser = "thanhbaomail@gmail.com"
    var apiPassword = ""
    var daDu: Bool { !clientId.isEmpty && !clientSecret.isEmpty && !apiUser.isEmpty && !apiPassword.isEmpty }

    private static let service = "com.denncoffee.appquanly.contabo"
    private static var truyVan: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "api"]
    }

    static func lay() -> ContaboApiInfo? {
        var q = truyVan
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var kq: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &kq) == errSecSuccess, let d = kq as? Data else { return nil }
        return try? JSONDecoder().decode(ContaboApiInfo.self, from: d)
    }

    func luu() {
        SecItemDelete(Self.truyVan as CFDictionary)
        var q = Self.truyVan
        q[kSecValueData as String] = try? JSONEncoder().encode(self)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func xoa() { SecItemDelete(truyVan as CFDictionary) }
}

/// Thẻ trả tiền DÙNG CHUNG cho máy chủ (Contabo), tên miền (Cloudflare) và Apple — sửa một chỗ đổi cả ba
/// (chủ quán 23/12/2026). Lần đầu đọc từ khoá cũ "contaboThanhToan" (trước đây thẻ nằm trong lịch Contabo).
struct TheThanhToan: Codable, Equatable {
    var ten = "Visa •••• 2608"
    var hanTheThang = 2
    var hanTheNam = 2030

    private static let key = "theThanhToan"
    static func lay() -> TheThanhToan {
        if let d = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode(TheThanhToan.self, from: d) { return v }
        struct Cu: Codable { var phuongThuc: String; var hanTheThang: Int; var hanTheNam: Int }
        if let d = UserDefaults.standard.data(forKey: "contaboThanhToan"),
           let c = try? JSONDecoder().decode(Cu.self, from: d) {
            return TheThanhToan(ten: c.phuongThuc, hanTheThang: c.hanTheThang, hanTheNam: c.hanTheNam)
        }
        return TheThanhToan()
    }
    func luu() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    /// Ngày cuối cùng thẻ còn dùng được (cuối tháng hết hạn).
    var ngayHetHanThe: Date? {
        var c = DateComponents(); c.year = hanTheNam; c.month = hanTheThang + 1; c.day = 1
        return Calendar.current.date(from: c)?.addingTimeInterval(-1)
    }
    var soNgayConThe: Int? {
        guard let h = ngayHetHanThe else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: h).day
    }
    var hanChu: String { String(format: "%02d/%d", hanTheThang, hanTheNam) }
    /// Dòng đỏ khi thẻ sắp/đã hết hạn (< 60 ngày); nil khi ổn.
    func canhBao(trang: String) -> String? {
        guard let n = soNgayConThe, n < 60 else { return nil }
        return n < 0 ? "Thẻ đã HẾT HẠN — phải đổi thẻ trên trang \(trang)."
                     : "Thẻ còn \(n) ngày là hết hạn — nhờ người kỹ thuật đổi thẻ trên trang \(trang)."
    }
}

/// Lịch trừ tiền máy chủ — nhập tay (Contabo không có API hoá đơn). Mặc định theo trang Billing 23/12/2026 (9,70 USD).
struct ContaboThanhToan: Codable, Equatable {
    var gia = "254.000đ"
    var ngayTru = 23

    private static let key = "contaboLichTru"
    static func lay() -> ContaboThanhToan {
        guard let d = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode(ContaboThanhToan.self, from: d) else { return ContaboThanhToan() }
        return v
    }
    func luu() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
}

/// Lịch trừ tiền tên miền — nhập tay. Mặc định: Cloudflare gia hạn 31/08 (hoá đơn .com 10,46 USD ≈ 281.000đ).
struct TenMienThanhToan: Codable, Equatable {
    var gia = "281.000đ"
    var ngayTru = 31
    var thangTru = 8

    private static let key = "tenMienLichTru"
    static func lay() -> TenMienThanhToan {
        guard let d = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode(TenMienThanhToan.self, from: d) else { return TenMienThanhToan() }
        return v
    }
    func luu() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
}

struct ContaboTrangThai: Equatable {
    var status: String
    var ip: String?
    var tenGoi: String?
    var cancelDate: String?
}

enum ContaboAPI {
    static let instanceId = 203530069
    /// Contabo (WAF) trả 403 với User-Agent mặc định của một số client — đặt UA riêng như bộ canh PowerShell.
    private static let ua = "TraSuaWatchdog/1.0"

    struct Loi: LocalizedError { let errorDescription: String? }

    private static func token(_ i: ContaboApiInfo) async throws -> String {
        var r = URLRequest(url: URL(string: "https://auth.contabo.com/auth/realms/contabo/protocol/openid-connect/token")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 30
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var cs = URLComponents()
        cs.queryItems = [
            URLQueryItem(name: "client_id", value: i.clientId),
            URLQueryItem(name: "client_secret", value: i.clientSecret),
            URLQueryItem(name: "username", value: i.apiUser),
            URLQueryItem(name: "password", value: i.apiPassword),
            URLQueryItem(name: "grant_type", value: "password"),
        ]
        // percentEncodedQuery không mã hoá "+" — mật khẩu có "+" sẽ bị server đọc thành dấu cách.
        r.httpBody = (cs.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let (d, resp) = try await URLSession.shared.data(for: r)
        let ma = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard ma == 200,
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let t = j["access_token"] as? String else {
            throw Loi(errorDescription: ma == 401 ? "Contabo từ chối thông tin API (sai mật khẩu / Client Secret?)"
                                                  : "Không lấy được quyền Contabo (mã \(ma))")
        }
        return t
    }

    private static func goi(_ path: String, post: Bool = false, token t: String) async throws -> Data {
        var r = URLRequest(url: URL(string: "https://api.contabo.com/v1/compute/instances/\(instanceId)\(path)")!)
        r.httpMethod = post ? "POST" : "GET"
        r.timeoutInterval = 30
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        r.setValue(UUID().uuidString, forHTTPHeaderField: "x-request-id")
        if post { r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = Data("{}".utf8) }
        let (d, resp) = try await URLSession.shared.data(for: r)
        let ma = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(ma) else { throw Loi(errorDescription: "Contabo trả lỗi \(ma)") }
        return d
    }

    static func trangThai(_ i: ContaboApiInfo) async throws -> ContaboTrangThai {
        let d = try await goi("", token: try await token(i))
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let inst = (j["data"] as? [[String: Any]])?.first else { throw Loi(errorDescription: "Contabo trả dữ liệu lạ") }
        let ip = ((inst["ipConfig"] as? [String: Any])?["v4"] as? [String: Any])?["ip"] as? String
        return ContaboTrangThai(status: inst["status"] as? String ?? "?", ip: ip,
                                tenGoi: inst["productName"] as? String, cancelDate: inst["cancelDate"] as? String)
    }

    static func bat(_ i: ContaboApiInfo) async throws {
        _ = try await goi("/actions/start", post: true, token: try await token(i))
    }

    /// Backend có trả lời không (.uk đã tắt 23/12/2026).
    static func backendSong() async -> Bool {
        for u in ["https://api.denncoffee.com/health"] {
            var r = URLRequest(url: URL(string: u)!)
            r.timeoutInterval = 10
            r.cachePolicy = .reloadIgnoringLocalCacheData
            if let kq = try? await URLSession.shared.data(for: r),
               (kq.1 as? HTTPURLResponse)?.statusCode == 200 { return true }
        }
        return false
    }

    static func tenTrangThai(_ s: String) -> String {
        switch s.lowercased() {
        case "running": return "Đang chạy"
        case "stopped": return "ĐANG TẮT"
        case "provisioning", "installing", "pending_payment", "starting", "rescue": return "Đang xử lý (\(s))"
        default: return s
        }
    }
}

/// Kiểm tra + bật máy chủ, dùng chung cho màn đăng nhập, dòng Trợ lý ảo và màn chi tiết.
/// Chữ viết cho người không rành kỹ thuật (chủ quán 23/12/2026: "vợ tôi phải hiểu được").
@MainActor
final class MayChuKiemTra: ObservableObject {
    @Published var backendSong: Bool?
    @Published var trangThai: ContaboTrangThai?
    @Published var loi: String?
    @Published var thongBao: String?
    @Published var dangBat = false

    var coThongTinApi: Bool { ContaboApiInfo.lay()?.daDu == true }
    var on: Bool { backendSong == true }
    var dangTat: Bool { trangThai?.status.lowercased() == "stopped" }
    var biHuy: Bool { !(trangThai?.cancelDate ?? "").isEmpty }

    var tieuDe: String {
        if dangBat { return "Đang bật máy chủ…" }
        if backendSong == nil { return "Đang kiểm tra máy chủ…" }
        if on { return "Máy chủ đang chạy bình thường" }
        return dangTat ? "Máy chủ đang TẮT" : "Máy chủ KHÔNG trả lời"
    }

    var mau: Color { backendSong == nil || dangBat ? .orange : (on ? .green : .red) }

    func tai() async {
        loi = nil
        async let song = ContaboAPI.backendSong()
        if let i = ContaboApiInfo.lay(), i.daDu {
            do { trangThai = try await ContaboAPI.trangThai(i) } catch { loi = error.localizedDescription }
        }
        backendSong = await song
    }

    func bat() async {
        guard let i = ContaboApiInfo.lay(), i.daDu else { return }
        dangBat = true
        thongBao = nil
        loi = nil
        defer { dangBat = false }
        await tai()
        if on { thongBao = "Máy chủ đã chạy lại rồi."; return }
        if !dangTat {
            // Contabo báo máy vẫn bật — chỉ phần mềm chưa trả lời; gửi lệnh bật cũng vô ích.
            thongBao = "Máy chủ vẫn đang bật, chỉ phần mềm chưa trả lời. Chờ khoảng 5 phút rồi xem lại; vẫn vậy thì nhờ người kỹ thuật."
            return
        }
        do { try await ContaboAPI.bat(i) } catch { loi = error.localizedDescription; return }
        thongBao = "Đã gửi lệnh bật. Chờ 2–5 phút, máy sẽ tự báo khi xong."
        // Tự hỏi lại mỗi 20 giây trong ~6 phút — không bắt người dùng phải biết kéo để tải lại.
        for _ in 0..<18 {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            await tai()
            if on { thongBao = "Máy chủ đã chạy lại."; return }
        }
        thongBao = "Đã chờ 6 phút mà máy chủ chưa trả lời. Bấm Bật lần nữa hoặc nhờ người kỹ thuật."
    }
}

/// Thẻ trạng thái + nút Bật. Nút sáng (đỏ) khi máy chủ có vấn đề, mờ khi máy ổn.
struct MayChuTrangThaiCard: View {
    @ObservedObject var kt: MayChuKiemTra
    /// Chưa nhập thông tin Contabo API mà bấm Bật → mở chỗ nhập.
    var canNhapApi: () -> Void = {}
    @State private var hoiBat = false

    private var nutSang: Bool { kt.backendSong == false && !kt.dangBat }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle().fill(kt.mau).frame(width: 14, height: 14)
                Text(kt.tieuDe).font(.headline)
                Spacer(minLength: 0)
            }
            if kt.biHuy {
                Text("Contabo báo hợp đồng thuê bị HUỶ — nhờ người kỹ thuật ngay.")
                    .font(.subheadline.weight(.semibold)).foregroundColor(.red)
            }
            Button {
                if kt.coThongTinApi { hoiBat = true } else { canNhapApi() }
            } label: {
                HStack {
                    if kt.dangBat { ProgressView().tint(.white) } else { Image(systemName: "power") }
                    Text(kt.dangBat ? "Đang bật…" : "Bật máy chủ")
                }
                .font(.headline)
                // Mờ = nền xám chữ xám vẫn đọc được (bản đầu chữ trắng trên nền hồng nhạt gần như vô hình).
                .foregroundColor(nutSang ? .white : Color(.secondaryLabel))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(nutSang ? Color.red : Color(.systemGray5), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(!nutSang)
            if let t = kt.thongBao { Text(t).font(.subheadline).foregroundColor(.secondary) }
            if let l = kt.loi, !kt.on { Text(l).font(.footnote).foregroundColor(.red) }
        }
        .confirmationDialog("Bật máy chủ?", isPresented: $hoiBat, titleVisibility: .visible) {
            Button("Bật máy chủ") { Task { await kt.bat() } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Máy chủ mất khoảng 2–5 phút để chạy lại.")
        }
    }
}

/// Tên miền denncoffee.com (chủ quán 23/12/2026: hiện ra ngoài như máy chủ, chữ đơn giản cho vợ đọc).
/// Kiểm tra 2 thứ:
///  1. Hạn: ngày hết hạn THẬT ở RDAP công khai của Verisign (cơ quan quản lý .com, không cần khoá).
///  2. Bản ghi DNS (chủ quán: "kiểm tra có trỏ đến IP máy chủ ko, các record có ổn ko, ko ổn có button set lại"):
///     api / appdathang / open phải là bản ghi A → IP máy chủ (Contabo báo), bật proxy Cloudflare. Đọc + sửa bằng
///     Cloudflare API token (Zone Read + DNS Edit, chỉ zone denncoffee.com) cất Keychain máy này. Bản ghi đang là
///     CNAME tới tunnel (*.cfargotunnel.com) = đang chạy DỰ PHÒNG trên máy dev (RECOVERY.md) → cố ý, KHÔNG sửa.
///     Laptop quầy + máy dev làm cùng việc luân phiên (scripts/canh-vps-contabo.ps1).
/// Mua qua Cloudflare, tự gia hạn ~1 tháng trước hạn (trang Cloudflare ghi Renews 31/08/2027), trừ thẻ Visa ••2608.
enum TenMien {
    static let ten = "denncoffee.com"
    /// Các tên phải trỏ về máy chủ (A, proxied). `dr` là tunnel dự phòng — cloudflared tự quản, không đụng.
    static let banGhiMayChu = ["api", "appdathang", "open"].map { "\($0).denncoffee.com" }
    private static let rdap = URL(string: "https://rdap.verisign.com/com/v1/domain/denncoffee.com")!

    /// Ngày hết hạn theo cơ quan quản lý .com; nil nếu không hỏi được.
    static func ngayHetHan() async -> Date? {
        var r = URLRequest(url: rdap)
        r.timeoutInterval = 15
        r.cachePolicy = .reloadIgnoringLocalCacheData
        guard let kq = try? await URLSession.shared.data(for: r),
              (kq.1 as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSONSerialization.jsonObject(with: kq.0) as? [String: Any],
              let events = j["events"] as? [[String: Any]],
              let s = events.first(where: { ($0["eventAction"] as? String) == "expiration" })?["eventDate"] as? String
        else { return nil }
        return ISO8601DateFormatter().date(from: s)
    }

    /// Không có token Cloudflare: ít nhất hỏi DNS công khai xem api.denncoffee.com còn phân giải được không.
    static func phanGiaiDuoc() async -> Bool? {
        var c = URLComponents(string: "https://cloudflare-dns.com/dns-query")!
        c.queryItems = [URLQueryItem(name: "name", value: "api.denncoffee.com"), URLQueryItem(name: "type", value: "A")]
        var r = URLRequest(url: c.url!)
        r.timeoutInterval = 10
        r.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        guard let kq = try? await URLSession.shared.data(for: r),
              let j = try? JSONSerialization.jsonObject(with: kq.0) as? [String: Any] else { return nil }
        return !((j["Answer"] as? [Any]) ?? []).isEmpty
    }

    /// Tên này có đang chạy không: api = /health trả 200; còn lại = có trả lời với mã < 500 (open trả 401 vẫn là chạy).
    /// Không phân giải được / Cloudflare báo 52x (không tới được máy chủ) = hỏng. Giống Test-TenChay của bộ canh.
    static func dangChay(_ ten: String) async -> Bool {
        let api = ten.hasPrefix("api.")
        var r = URLRequest(url: URL(string: "https://\(ten)\(api ? "/health" : "/")")!)
        r.timeoutInterval = 15
        r.cachePolicy = .reloadIgnoringLocalCacheData
        guard let kq = try? await URLSession.shared.data(for: r), let http = kq.1 as? HTTPURLResponse else { return false }
        return api ? http.statusCode == 200 : http.statusCode < 500
    }

    /// Máy dev đang chạy backend dự phòng (route tunnel cố định dr.denncoffee.com → 127.0.0.1:8081 trả 200; bình thường
    /// 502). RECOVERY.md D.1 bước 3 xoá bản ghi A rồi mới thêm route — sửa tên miền trong khoảng hở đó sẽ phá việc chuyển.
    static func dangDuPhong() async -> Bool {
        var r = URLRequest(url: URL(string: "https://dr.denncoffee.com/health")!)
        r.timeoutInterval = 15
        r.cachePolicy = .reloadIgnoringLocalCacheData
        guard let kq = try? await URLSession.shared.data(for: r) else { return false }
        return (kq.1 as? HTTPURLResponse)?.statusCode == 200
    }
}

/// Cloudflare API token (Keychain, chỉ máy này).
enum CloudflareToken {
    private static var truyVan: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.denncoffee.appquanly.cloudflare",
         kSecAttrAccount as String: "dns"]
    }
    static func lay() -> String? {
        var q = truyVan
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var kq: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &kq) == errSecSuccess, let d = kq as? Data,
              let s = String(data: d, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }
    static func luu(_ s: String) {
        SecItemDelete(truyVan as CFDictionary)
        var q = truyVan
        q[kSecValueData as String] = Data(s.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
    static func xoa() { SecItemDelete(truyVan as CFDictionary) }
}

enum CloudflareDNS {
    struct Loi: LocalizedError { let errorDescription: String? }

    private static func goi(_ path: String, method: String = "GET", body: [String: Any]? = nil,
                            token: String) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: "https://api.cloudflare.com/client/v4\(path)")!)
        r.httpMethod = method
        r.timeoutInterval = 20
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (d, resp) = try await URLSession.shared.data(for: r)
        let ma = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], (j["success"] as? Bool) == true else {
            throw Loi(errorDescription: ma == 401 || ma == 403 ? "Cloudflare từ chối token (sai hoặc thiếu quyền)"
                                                              : "Cloudflare trả lỗi \(ma)")
        }
        return j
    }

    static func zoneId(_ token: String) async throws -> String {
        let j = try await goi("/zones?name=\(TenMien.ten)", token: token)
        guard let id = (j["result"] as? [[String: Any]])?.first?["id"] as? String else {
            throw Loi(errorDescription: "Token không thấy tên miền \(TenMien.ten)")
        }
        return id
    }

    static func banGhi(_ token: String, zone: String) async throws -> [[String: Any]] {
        let j = try await goi("/zones/\(zone)/dns_records?per_page=100", token: token)
        return j["result"] as? [[String: Any]] ?? []
    }

    struct Sai { let ten: String; let lyDo: String }

    /// Tên nào khác chuẩn (mỗi tên 1 lý do) + có tên nào đang trỏ tunnel dự phòng không. Giống Get-DnsSai của bộ canh.
    static func kiemTra(_ ds: [[String: Any]], ip: String) -> (sai: [Sai], duPhong: Bool) {
        var sai: [Sai] = [], duPhong = false
        for ten in TenMien.banGhiMayChu {
            let ngan = ten.replacingOccurrences(of: ".denncoffee.com", with: "")
            guard let b = ds.first(where: { ($0["name"] as? String) == ten }) else {
                sai.append(Sai(ten: ten, lyDo: "\(ngan): bị mất")); continue
            }
            let loai = b["type"] as? String ?? "", nd = b["content"] as? String ?? ""
            if loai == "CNAME" && nd.hasSuffix(".cfargotunnel.com") { duPhong = true; continue }
            if loai != "A" { sai.append(Sai(ten: ten, lyDo: "\(ngan): sai loại (\(loai))")) }
            else if nd != ip { sai.append(Sai(ten: ten, lyDo: "\(ngan): trỏ sai địa chỉ (\(nd))")) }
            else if (b["proxied"] as? Bool) != true { sai.append(Sai(ten: ten, lyDo: "\(ngan): tắt bảo vệ Cloudflare")) }
        }
        return (sai, duPhong)
    }

    /// Đặt lại như chuẩn các tên trong `chiTen`: tạo bản ghi mất, sửa bản ghi sai. Không đụng tunnel dự phòng.
    static func datLai(_ token: String, zone: String, ds: [[String: Any]], ip: String, chiTen: Set<String>) async throws {
        for ten in TenMien.banGhiMayChu where chiTen.contains(ten) {
            let body: [String: Any] = ["type": "A", "name": ten, "content": ip, "proxied": true, "ttl": 1]
            if let b = ds.first(where: { ($0["name"] as? String) == ten }) {
                let loai = b["type"] as? String ?? "", nd = b["content"] as? String ?? ""
                if loai == "CNAME" && nd.hasSuffix(".cfargotunnel.com") { continue }
                if loai == "A" && nd == ip && (b["proxied"] as? Bool) == true { continue }
                guard let id = b["id"] as? String else { continue }
                _ = try await goi("/zones/\(zone)/dns_records/\(id)", method: "PUT", body: body, token: token)
            } else {
                _ = try await goi("/zones/\(zone)/dns_records", method: "POST", body: body, token: token)
            }
        }
    }
}

@MainActor
final class TenMienKiemTra: ObservableObject {
    @Published var daKiemTra = false
    @Published var hetHan: Date?
    /// nil = chưa biết / không kiểm tra được.
    @Published var dnsOn: Bool?
    @Published var dnsLoi: [String] = []
    @Published var duPhong = false
    @Published var loi: String?
    @Published var thongBao: String?
    @Published var dangSua = false
    /// Khác chuẩn nhưng mọi tên vẫn chạy (vd đã chuyển sang máy chủ mới) → không báo đỏ, không sửa.
    @Published var khacChuanVanChay = false
    @Published private(set) var ip: String?
    /// Tên khác chuẩn VÀ đang hỏng thật — chỉ những tên này được sửa.
    private var tenHong: Set<String> = []

    var coToken: Bool { CloudflareToken.lay() != nil }

    /// IP máy chủ: Contabo báo (đúng nhất); không có thông tin Contabo thì lấy IP mà đa số bản ghi đang trỏ.
    private func layIp(_ ds: [[String: Any]]) async -> String? {
        if let i = ContaboApiInfo.lay(), i.daDu, let t = try? await ContaboAPI.trangThai(i), let ip = t.ip { return ip }
        let cac = ds.filter { TenMien.banGhiMayChu.contains($0["name"] as? String ?? "") && ($0["type"] as? String) == "A" }
            .compactMap { $0["content"] as? String }
        return Dictionary(grouping: cac, by: { $0 }).max(by: { $0.value.count < $1.value.count })?.key
    }

    func tai() async {
        loi = nil
        async let han = TenMien.ngayHetHan()
        if let tk = CloudflareToken.lay() {
            do {
                let z = try await CloudflareDNS.zoneId(tk)
                let ds = try await CloudflareDNS.banGhi(tk, zone: z)
                if let ip = await layIp(ds) {
                    self.ip = ip
                    let kq = CloudflareDNS.kiemTra(ds, ip: ip)
                    // Chỉ coi là SAI những tên đang hỏng thật; khác chuẩn mà vẫn chạy thì để yên (giống bộ canh).
                    var hong: Set<String> = []
                    for s in kq.sai {
                        let chay = await TenMien.dangChay(s.ten)
                        if !chay { hong.insert(s.ten) }
                    }
                    var dangChuyenDuPhong = false
                    if !hong.isEmpty { dangChuyenDuPhong = await TenMien.dangDuPhong() }
                    dnsLoi = kq.sai.map(\.lyDo)
                    tenHong = dangChuyenDuPhong ? [] : hong
                    duPhong = kq.duPhong || dangChuyenDuPhong
                    khacChuanVanChay = !kq.sai.isEmpty && hong.isEmpty
                    dnsOn = dangChuyenDuPhong ? nil : hong.isEmpty
                } else { dnsOn = nil; loi = "Không biết IP máy chủ để so" }
            } catch { dnsOn = nil; loi = error.localizedDescription }
        } else {
            let ok = await TenMien.phanGiaiDuoc()
            dnsOn = ok == false ? false : nil
            dnsLoi = ok == false ? ["api: không tìm thấy địa chỉ"] : []
            tenHong = []; khacChuanVanChay = false
        }
        hetHan = await han
        daKiemTra = true
    }

    func datLai() async {
        guard let tk = CloudflareToken.lay() else { return }
        dangSua = true; thongBao = nil; loi = nil
        defer { dangSua = false }
        do {
            if await TenMien.dangDuPhong() {
                loi = "Máy dev đang chạy máy chủ dự phòng — không sửa tên miền lúc này."; return
            }
            if let i = ContaboApiInfo.lay(), i.daDu, let t = try? await ContaboAPI.trangThai(i),
               t.status.lowercased() != "running" {
                loi = "Máy chủ đang tắt — bấm Bật máy chủ trước, chạy lại rồi mới sửa tên miền."; return
            }
            let z = try await CloudflareDNS.zoneId(tk)
            let ds = try await CloudflareDNS.banGhi(tk, zone: z)
            guard let ipMoi = await layIp(ds) ?? self.ip else { loi = "Không biết IP máy chủ"; return }
            try await CloudflareDNS.datLai(tk, zone: z, ds: ds, ip: ipMoi, chiTen: tenHong)
            await tai()
            thongBao = dnsOn == true ? "Đã sửa xong. App sẽ chạy lại sau vài phút." : nil
        } catch { loi = error.localizedDescription }
    }

    var soNgayCon: Int? {
        guard let h = hetHan else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: h).day
    }
    /// Một chữ cho dòng "Cloudflare báo" trong mục kỹ thuật.
    var dnsChu: String {
        if !coToken { return "Chưa nhập token" }
        if duPhong { return "Đang trỏ máy dự phòng" }
        if dnsOn == false { return "Sai" }
        if khacChuanVanChay { return "Khác lúc đầu, vẫn chạy" }
        if dnsOn == true { return "Đúng" }
        return loi == nil ? "Đang kiểm tra…" : "Không đọc được"
    }
    var hetHanChu: String {
        guard let h = hetHan else { return "" }
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy"; f.timeZone = TimeZone(secondsFromGMT: 7 * 3600)
        return f.string(from: h)
    }
    /// Cloudflare gia hạn ~30 ngày trước hạn; còn < 25 ngày mà chưa gia hạn = có thể thẻ bị từ chối.
    var mau: Color {
        guard daKiemTra else { return .orange }
        if dnsOn == false || (soNgayCon ?? 1) < 0 { return .red }
        if let n = soNgayCon, n < 25 { return .orange }
        if duPhong || khacChuanVanChay { return .orange }
        return dnsOn == true || soNgayCon != nil ? .green : .gray
    }
    /// Dòng đậm, gom trạng thái vào một câu giống thẻ máy chủ (chủ quán 23/12/2026).
    var tieuDe: String {
        guard daKiemTra else { return "Đang kiểm tra tên miền…" }
        if dnsOn == false { return "Tên miền đang bị SAI" }
        if duPhong { return "Tên miền đang trỏ máy dự phòng" }
        if khacChuanVanChay { return "Tên miền khác lúc đầu, vẫn chạy" }
        if dnsOn == true { return "Tên miền đang trỏ đúng máy chủ" }
        return "Tên miền \(TenMien.ten)"
    }
    /// Dòng giải thích — chỉ khi có chuyện cần nói.
    var dongDns: String? {
        guard daKiemTra else { return nil }
        if dnsOn == false { return "Bấm Sửa lại tên miền." }
        if duPhong { return "Đang chạy máy chủ dự phòng (máy dev) — cố ý, không cần sửa." }
        if khacChuanVanChay { return "App vẫn chạy — không cần làm gì." }
        return nil
    }
    /// "denncoffee.com — còn hạn đến …" (chữ thường sau gạch, trừ câu IN HOA cảnh báo).
    var dongHanCoTen: String {
        let h = dongHan
        let sau = h.hasPrefix("Còn") || h.hasPrefix("Chưa") ? h.prefix(1).lowercased() + String(h.dropFirst()) : h
        return "\(TenMien.ten) — \(sau)"
    }
    var dongHan: String {
        guard daKiemTra else { return "" }
        guard let n = soNgayCon else { return "Chưa kiểm tra được hạn (mạng yếu?)." }
        if n < 0 { return "ĐÃ HẾT HẠN từ \(hetHanChu) — nạp tiền vào thẻ rồi nhờ người kỹ thuật." }
        if n < 25 { return "Còn \(n) ngày là hết hạn (\(hetHanChu)) mà chưa tự gia hạn — kiểm tra tiền trong thẻ." }
        return "Còn hạn đến \(hetHanChu), tự gia hạn."
    }
}

/// Chấm màu + tên + 1–2 dòng ngắn.
struct TenMienDong: View {
    @ObservedObject var kt: TenMienKiemTra

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(kt.mau).frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(kt.tieuDe).font(.headline)
                if let d = kt.dongDns {
                    Text(d).font(.subheadline).foregroundColor(kt.dnsOn == false ? .red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Bình thường không hiện hạn (chủ quán 23/12/2026: "bỏ … còn hạn đến"); chỉ hiện khi sắp/đã hết hạn.
                if let n = kt.soNgayCon, n < 25 {
                    Text(kt.dongHanCoTen).font(.subheadline)
                        .foregroundColor((kt.soNgayCon ?? 999) < 25 && kt.hetHan != nil ? .red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Thẻ tên miền + nút "Sửa lại tên miền" (sáng khi bản ghi sai, mờ khi ổn) — giống thẻ máy chủ.
struct TenMienTrangThaiCard: View {
    @ObservedObject var kt: TenMienKiemTra
    /// Chưa có token Cloudflare mà bấm Sửa → mở chỗ nhập.
    var canNhapToken: () -> Void = {}
    @State private var hoi = false

    private var nutSang: Bool { kt.dnsOn == false && !kt.dangSua }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TenMienDong(kt: kt)
            Button {
                if kt.coToken { hoi = true } else { canNhapToken() }
            } label: {
                HStack {
                    if kt.dangSua { ProgressView().tint(.white) } else { Image(systemName: "arrow.triangle.2.circlepath") }
                    Text(kt.dangSua ? "Đang sửa…" : "Sửa lại tên miền")
                }
                .font(.headline)
                .foregroundColor(nutSang ? .white : Color(.secondaryLabel))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(nutSang ? Color.red : Color(.systemGray5), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(!nutSang)
            if let t = kt.thongBao { Text(t).font(.subheadline).foregroundColor(.secondary) }
            if let l = kt.loi { Text(l).font(.footnote).foregroundColor(.red) }
        }
        .confirmationDialog("Sửa lại tên miền?", isPresented: $hoi, titleVisibility: .visible) {
            Button("Sửa lại như chuẩn") { Task { await kt.datLai() } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Đặt lại api, appdathang, open trỏ về máy chủ như lúc đang chạy bình thường.")
        }
    }
}

/// Màn chi tiết tên miền — tách riêng khỏi màn Máy chủ (chủ quán 23/12/2026).
struct TenMienView: View {
    @Environment(\.openURL) private var openURL
    @StateObject private var kt = TenMienKiemTra()
    @State private var nhapToken = false
    @State private var coToken = CloudflareToken.lay() != nil
    @State private var lich = TenMienThanhToan.lay()
    @State private var the = TheThanhToan.lay()
    @State private var suaThanhToan = false
    private static let trangCloudflare = URL(string: "https://dash.cloudflare.com/")!
    private static let trangThanhToan = URL(string: "https://dash.cloudflare.com/?to=/:account/billing/invoices")!

    var body: some View {
        List {
            Section {
                TenMienTrangThaiCard(kt: kt) { nhapToken = true }.padding(.vertical, 6)
            }

            Section("Tiền tên miền") {
                Text("\(lich.gia) mỗi năm, tự trừ thẻ \(the.ten) ngày \(lich.ngayTru)/\(lich.thangTru).")
                    .font(.subheadline)
                if let c = the.canhBao(trang: "Cloudflare") {
                    Text(c).font(.subheadline.weight(.semibold)).foregroundColor(.red)
                }
                // Trang hoá đơn Cloudflare (chủ quán 23/12/2026). Dạng ?to=/:account/… để không ghi mã tài khoản vào repo công khai.
                Button {
                    openURL(Self.trangThanhToan)
                } label: {
                    Label("Mở trang thanh toán Cloudflare", systemImage: "creditcard")
                }
            }

            Section {
                // Cùng khung với màn Máy chủ (chủ quán 23/12/2026: "hai bên chưa đồng bộ"):
                // dòng thông tin → mở trang → Sửa/Xoá API → ghi chú ngắn.
                DisclosureGroup("Dành cho người kỹ thuật") {
                    dongKyThuat("Cloudflare báo", kt.dnsChu)
                    if let ip = kt.ip { dongKyThuat("Trỏ tới", ip) }
                    if !kt.hetHanChu.isEmpty { dongKyThuat("Tên miền hết hạn", kt.hetHanChu) }
                    dongKyThuat("Thẻ hết hạn", the.hanChu)
                    Button {
                        openURL(Self.trangCloudflare)
                    } label: {
                        Label("Mở trang Cloudflare", systemImage: "globe")
                    }
                    Button(coToken ? "Sửa Cloudflare API" : "Nhập Cloudflare API") { nhapToken = true }
                    if coToken {
                        Button("Xoá Cloudflare API khỏi máy này", role: .destructive) {
                            CloudflareToken.xoa(); coToken = false
                            Task { await kt.tai() }
                        }
                    }
                    Button("Sửa lịch trừ tiền / thẻ") { suaThanhToan = true }
                    // Quy tắc sửa chi tiết: đầu file scripts/canh-vps-contabo.ps1 (repo chính).
                    Text("Laptop quầy và máy dev tự kiểm tra và sửa tên miền (5 phút/lần). " +
                         "Token Cloudflare cần quyền Zone Read + DNS Edit cho denncoffee.com.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Tên miền")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await kt.tai() }
        .task { await kt.tai() }
        .sheet(isPresented: $nhapToken) {
            CloudflareTokenForm { tk in
                CloudflareToken.luu(tk); coToken = true
                Task { await kt.tai() }
            }
        }
        .sheet(isPresented: $suaThanhToan) {
            LichTruTienForm(laMayChu: false) { lich = TenMienThanhToan.lay(); the = TheThanhToan.lay() }
        }
    }
}

struct CloudflareTokenForm: View {
    @Environment(\.dismiss) private var dismiss
    @State private var token = ""
    let luu: (String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Dán Cloudflare API token", text: $token)
                } footer: {
                    Text("Tạo ở dash.cloudflare.com → My Profile → API Tokens, quyền Zone Read + DNS Edit cho denncoffee.com. " +
                         "Chỉ lưu trong Keychain của iPhone này.")
                }
            }
            .navigationTitle("Cloudflare")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") { luu(token); dismiss() }.disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Dòng tên miền trong Trợ lý ảo.
struct TenMienRow: View {
    @StateObject private var kt = TenMienKiemTra()
    var body: some View {
        NavigationLink { TenMienView() } label: { TenMienDong(kt: kt) }
            .task { await kt.tai() }
    }
}


/// Nhắc giữ tiền trong thẻ (chủ quán 23/12/2026: "nhắc vợ tôi nhớ duy trì tiền trong thẻ").
/// Thẻ Visa ••2608 bị trừ tự động: máy chủ Contabo ~254.000đ/tháng (ngày 23), tên miền ~281.000đ/năm (cuối tháng 8),
/// Apple Developer ~2.299.000đ/năm (cuối tháng 9) → tháng 9 trừ nhiều nhất ~2,6 triệu; để 3 triệu cho dư.
struct NhacTienTheDong: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "creditcard.fill").foregroundColor(.orange)
            VStack(alignment: .leading, spacing: 4) {
                // Giữ mọi thứ đơn giản nhất (chủ quán 23/12/2026): 1 câu việc cần làm + 1 câu lý do.
                Text("Giữ ít nhất 3 triệu trong thẻ \(TheThanhToan.lay().ten)").font(.headline)
                Text("Máy chủ, tên miền, Apple tự trừ tiền ở thẻ này.")
                    .font(.subheadline).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Dòng tóm tắt trong Trợ lý ảo.
struct MayChuContaboRow: View {
    @StateObject private var kt = MayChuKiemTra()
    @State private var tt = TheThanhToan.lay()

    var body: some View {
        NavigationLink { MayChuContaboView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "server.rack")
                    .font(.title3)
                    .foregroundColor(theSapHet ? .red : kt.mau)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Máy chủ").font(.subheadline.weight(.semibold))
                    Text(dongPhu).font(.caption).foregroundColor(kt.backendSong == false || theSapHet ? .red : .secondary)
                }
            }
        }
        .task {
            tt = TheThanhToan.lay()
            await kt.tai()
        }
    }

    private var theSapHet: Bool { (tt.soNgayConThe ?? 999) < 60 }
    private var dongPhu: String {
        if kt.backendSong == false { return kt.tieuDe + " — bấm để bật lại" }
        if theSapHet { return "Thẻ trả tiền sắp hết hạn" }
        return kt.tieuDe
    }
}

struct MayChuContaboView: View {
    @Environment(\.openURL) private var openURL
    @StateObject private var kt = MayChuKiemTra()
    @State private var info = ContaboApiInfo.lay()
    @State private var tt = ContaboThanhToan.lay()
    @State private var the = TheThanhToan.lay()
    @State private var suaApi = false
    @State private var suaThanhToan = false

    private static let trangContabo = URL(string: "https://my.contabo.com/")!
    private static let trangThanhToan = URL(string: "https://my.contabo.com/account/billing/invoices")!

    var body: some View {
        List {
            Section {
                MayChuTrangThaiCard(kt: kt) { suaApi = true }
                    .padding(.vertical, 6)
            }

            Section("Tiền thuê máy chủ") {
                Text("\(tt.gia) mỗi tháng, tự trừ thẻ \(the.ten) ngày \(tt.ngayTru).")
                    .font(.subheadline)
                if let c = the.canhBao(trang: "Contabo") {
                    Text(c).font(.subheadline.weight(.semibold)).foregroundColor(.red)
                }
                // Cùng chỗ với nút thanh toán Cloudflare ở màn Tên miền (chủ quán 23/12/2026: "bên có bên ko").
                Button {
                    openURL(Self.trangThanhToan)
                } label: {
                    Label("Mở trang thanh toán Contabo", systemImage: "creditcard")
                }
            }

            Section {
                DisclosureGroup("Dành cho người kỹ thuật") {
                    if let t = kt.trangThai {
                        dong("Contabo báo", ContaboAPI.tenTrangThai(t.status))
                        if let ip = t.ip { dong("Địa chỉ", ip) }
                        if let g = t.tenGoi { dong("Gói", g) }
                    }
                    dong("Thẻ hết hạn", the.hanChu)
                    Button {
                        openURL(Self.trangContabo)
                    } label: {
                        Label("Mở trang Contabo", systemImage: "globe")
                    }
                    Button(info?.daDu == true ? "Sửa Contabo API" : "Nhập Contabo API") { suaApi = true }
                    if info != nil {
                        Button("Xoá Contabo API khỏi máy này", role: .destructive) {
                            ContaboApiInfo.xoa(); info = nil; kt.trangThai = nil
                        }
                    }
                    Button("Sửa lịch trừ tiền / thẻ") { suaThanhToan = true }
                    Text("Laptop quầy và máy dev tự kiểm tra và bật lại máy chủ (5 phút/lần). " +
                         "Trang thanh toán: Top Up Balance để nạp sẵn số dư, Add new Payment Method để thêm thẻ dự phòng.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Máy chủ")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await kt.tai() }
        .task { await kt.tai() }
        .sheet(isPresented: $suaApi) {
            ContaboApiForm(info: info ?? ContaboApiInfo()) { moi in
                moi.luu(); info = moi
                Task { await kt.tai() }
            }
        }
        .sheet(isPresented: $suaThanhToan) {
            LichTruTienForm(laMayChu: true) { tt = ContaboThanhToan.lay(); the = TheThanhToan.lay() }
        }
    }

    private func dong(_ trai: String, _ phai: String) -> some View { dongKyThuat(trai, phai) }
}

/// Dòng "nhãn — giá trị" trong mục "Dành cho người kỹ thuật" (dùng chung màn Máy chủ + Tên miền).
func dongKyThuat(_ trai: String, _ phai: String) -> some View {
    HStack(alignment: .firstTextBaseline) {
        Text(trai).foregroundColor(.secondary)
        Spacer(minLength: 12)
        Text(phai).multilineTextAlignment(.trailing)
    }
    .font(.subheadline)
}


private struct ContaboApiForm: View {
    @Environment(\.dismiss) private var dismiss
    @State var info: ContaboApiInfo
    let luu: (ContaboApiInfo) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Client ID", text: $info.clientId).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Client Secret (dán từ Contabo)", text: $info.clientSecret)
                    TextField("Email đăng nhập Contabo", text: $info.apiUser)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textContentType(.username)
                    // .password → iOS hiện "Mật khẩu" trên bàn phím để chọn mật khẩu Contabo đã lưu (iCloud Keychain/Chrome).
                    SecureField("Mật khẩu đăng nhập Contabo", text: $info.apiPassword)
                        .textContentType(.password)
                } footer: {
                    Text("Lấy ở my.contabo.com → Access & Security → API credentials. Mật khẩu là mật khẩu đăng nhập Contabo. " +
                         "Chỉ lưu trong Keychain của iPhone này. Đổi mật khẩu Contabo thì nhập lại ở đây (và nhờ sửa file của laptop quầy, máy dev).")
                }
            }
            .navigationTitle("Contabo API")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") { luu(info); dismiss() }.disabled(!info.daDu)
                }
            }
        }
    }
}

/// Sửa lịch trừ tiền (máy chủ hoặc tên miền) + thẻ dùng chung — cùng một form cho hai màn.
private struct LichTruTienForm: View {
    @Environment(\.dismiss) private var dismiss
    let laMayChu: Bool
    let xong: () -> Void
    @State private var mc = ContaboThanhToan.lay()
    @State private var tm = TenMienThanhToan.lay()
    @State private var the = TheThanhToan.lay()

    var body: some View {
        NavigationStack {
            Form {
                if laMayChu {
                    Section("Tiền máy chủ") {
                        TextField("Giá mỗi tháng (VD 254.000đ)", text: $mc.gia)
                        Stepper("Trừ tiền ngày \(mc.ngayTru) hằng tháng", value: $mc.ngayTru, in: 1...28)
                    }
                } else {
                    Section("Tiền tên miền") {
                        TextField("Giá mỗi năm (VD 281.000đ)", text: $tm.gia)
                        Stepper("Trừ tiền ngày \(tm.ngayTru)", value: $tm.ngayTru, in: 1...31)
                        Stepper("Tháng \(tm.thangTru) hằng năm", value: $tm.thangTru, in: 1...12)
                    }
                }
                Section {
                    TextField("Thẻ (VD Visa •••• 2608)", text: $the.ten)
                    Stepper("Thẻ hết hạn tháng \(the.hanTheThang)", value: $the.hanTheThang, in: 1...12)
                    Stepper("Năm \(String(the.hanTheNam))", value: $the.hanTheNam, in: 2025...2045)
                } header: {
                    Text("Thẻ trả tiền")
                } footer: {
                    Text("Dùng chung cho máy chủ, tên miền và Apple — sửa ở đây là đổi cả ba chỗ.")
                }
            }
            .navigationTitle("Lịch trừ tiền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        if laMayChu { mc.luu() } else { tm.luu() }
                        the.luu(); xong(); dismiss()
                    }
                }
            }
        }
    }
}
