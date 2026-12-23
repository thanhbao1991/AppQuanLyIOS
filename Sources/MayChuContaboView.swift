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

/// Lịch trừ tiền Contabo — nhập tay (Contabo không có API hoá đơn). Mặc định theo trang Billing 23/12/2026.
struct ContaboThanhToan: Codable, Equatable {
    var giaThang = "9,70 USD"
    var ngayTru = 23
    var phuongThuc = "Visa •••• 2608"
    var hanTheThang = 2
    var hanTheNam = 2030

    private static let key = "contaboThanhToan"
    static func lay() -> ContaboThanhToan {
        guard let d = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode(ContaboThanhToan.self, from: d) else { return ContaboThanhToan() }
        return v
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
    var lanTruKeTiep: Date {
        let cal = Calendar.current
        let hom = cal.startOfDay(for: Date())
        var c = cal.dateComponents([.year, .month], from: hom)
        c.day = ngayTru
        if let d = cal.date(from: c), d >= hom { return d }
        c.month = (c.month ?? 1) + 1
        return cal.date(from: c) ?? hom
    }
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

/// Tên miền denncoffee.com (chủ quán 23/12/2026: hiện ra ngoài như máy chủ, chữ đơn giản cho vợ đọc; "tên miền ko có
/// kiểm tra à" → hỏi ngày hết hạn THẬT ở RDAP công khai của Verisign (cơ quan quản lý .com, không cần khoá, không qua
/// backend/Cloudflare). Mua qua Cloudflare, tự gia hạn mỗi năm khoảng 30/09, trừ thẻ Visa ••2608.
enum TenMien {
    static let ten = "denncoffee.com"
    static let gia = "khoảng 10,5 USD (≈ 281.000đ)"
    static let the = "Visa •••• 2608"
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
}

@MainActor
final class TenMienKiemTra: ObservableObject {
    @Published var daKiemTra = false
    @Published var hetHan: Date?

    func tai() async {
        hetHan = await TenMien.ngayHetHan()
        daKiemTra = true
    }

    var soNgayCon: Int? {
        guard let h = hetHan else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: h).day
    }
    var hetHanChu: String {
        guard let h = hetHan else { return "" }
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy"; f.timeZone = TimeZone(secondsFromGMT: 7 * 3600)
        return f.string(from: h)
    }
    /// Cloudflare tự gia hạn trước hạn vài tuần; còn < 30 ngày mà chưa gia hạn = có thể thẻ bị từ chối.
    var mau: Color {
        guard daKiemTra else { return .orange }
        guard let n = soNgayCon else { return .gray }
        return n < 0 ? .red : (n < 30 ? .orange : .green)
    }
    var dongPhu: String {
        guard daKiemTra else { return "Đang kiểm tra…" }
        guard let n = soNgayCon else { return "Chưa kiểm tra được (mạng yếu?). Tự gia hạn mỗi năm khoảng 30/09." }
        if n < 0 { return "ĐÃ HẾT HẠN từ \(hetHanChu) — app khách sẽ không vào được. Nạp tiền vào thẻ rồi nhờ người kỹ thuật." }
        if n < 30 { return "Còn \(n) ngày là hết hạn (\(hetHanChu)) mà chưa tự gia hạn — kiểm tra tiền trong thẻ." }
        return "Còn hạn đến \(hetHanChu), tự gia hạn, không cần làm gì."
    }
}

/// Một dòng tên miền: chấm màu + câu ngắn (kiểm tra thật mỗi lần mở).
struct TenMienDong: View {
    @StateObject private var kt = TenMienKiemTra()

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(kt.mau).frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text("Tên miền \(TenMien.ten)").font(.headline)
                Text(kt.dongPhu)
                    .font(.subheadline)
                    .foregroundColor((kt.mau == .red || (kt.mau == .orange && kt.daKiemTra)) ? kt.mau : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .task { await kt.tai() }
    }
}

/// Màn chi tiết tên miền — tách riêng khỏi màn Máy chủ (chủ quán 23/12/2026).
struct TenMienView: View {
    @Environment(\.openURL) private var openURL
    private static let trangCloudflare = URL(string: "https://dash.cloudflare.com/")!

    var body: some View {
        List {
            Section {
                TenMienDong().padding(.vertical, 6)
            } footer: {
                Text("Tên miền là địa chỉ để app khách, app quản lý và máy quầy tìm tới máy chủ. Hết hạn thì mọi app ngừng chạy.")
            }

            Section("Tiền tên miền") {
                Text("Trả qua Cloudflare, mỗi năm \(TenMien.gia), tự trừ thẻ \(TenMien.the) khoảng ngày 30/09. Không cần làm gì.")
                    .font(.subheadline)
            }

            Section {
                DisclosureGroup("Dành cho người kỹ thuật") {
                    Button {
                        openURL(Self.trangCloudflare)
                    } label: {
                        Label("Mở trang tên miền Cloudflare", systemImage: "globe")
                    }
                    Text("Ngày hết hạn lấy trực tiếp từ cơ quan quản lý .com (RDAP Verisign). Cloudflare tự gia hạn; " +
                         "hoá đơn ở Manage Account → Billing → Invoices.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Tên miền")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Dòng tên miền trong Trợ lý ảo.
struct TenMienRow: View {
    var body: some View {
        NavigationLink { TenMienView() } label: { TenMienDong() }
    }
}

/// Nhắc giữ tiền trong thẻ (chủ quán 23/12/2026: "nhắc vợ tôi nhớ duy trì tiền trong thẻ").
/// Thẻ Visa ••2608 bị trừ tự động: máy chủ Contabo ~254.000đ/tháng (ngày 23), tên miền ~281.000đ/năm (30/09),
/// Apple Developer ~2.299.000đ/năm (cuối tháng 9) → tháng 9 trừ nhiều nhất ~2,9 triệu.
struct NhacTienTheDong: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "creditcard.fill").foregroundColor(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Nhớ giữ tiền trong thẻ Visa •••• 2608").font(.headline)
                Text("Máy chủ, tên miền và Apple đều tự trừ tiền vào thẻ này. Luôn để trong thẻ ít nhất 3 triệu " +
                     "(cuối tháng 9 trừ nhiều nhất, khoảng 2,9 triệu). Thẻ hết tiền thì app sẽ ngừng chạy.")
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
    @State private var tt = ContaboThanhToan.lay()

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
            tt = ContaboThanhToan.lay()
            await kt.tai()
        }
    }

    private var theSapHet: Bool { (tt.soNgayConThe ?? 999) < 60 }
    private var dongPhu: String {
        if kt.backendSong == false { return kt.tieuDe + " — bấm để bật lại" }
        if theSapHet { return "Thẻ trả tiền máy chủ sắp hết hạn" }
        return kt.tieuDe
    }
}

struct MayChuContaboView: View {
    @Environment(\.openURL) private var openURL
    @StateObject private var kt = MayChuKiemTra()
    @State private var info = ContaboApiInfo.lay()
    @State private var tt = ContaboThanhToan.lay()
    @State private var suaApi = false
    @State private var suaThanhToan = false

    private static let trangThanhToan = URL(string: "https://my.contabo.com/account/billing/invoices")!

    var body: some View {
        List {
            Section {
                MayChuTrangThaiCard(kt: kt) { suaApi = true }
                    .padding(.vertical, 6)
            }

            Section("Tiền thuê máy chủ") {
                Text("Tự trừ \(tt.giaThang) vào thẻ \(tt.phuongThuc) ngày \(tt.ngayTru) hằng tháng. Không cần làm gì.")
                    .font(.subheadline)
                if let n = tt.soNgayConThe, n < 60 {
                    Text(n < 0 ? "Thẻ đã HẾT HẠN — phải đổi thẻ trên trang Contabo, không máy chủ sẽ bị tắt."
                               : "Thẻ còn \(n) ngày là hết hạn — nhờ người kỹ thuật đổi thẻ trên trang Contabo.")
                        .font(.subheadline.weight(.semibold)).foregroundColor(.red)
                }
            }

            Section {
                DisclosureGroup("Dành cho người kỹ thuật") {
                    if let t = kt.trangThai {
                        dong("Contabo báo", ContaboAPI.tenTrangThai(t.status))
                        if let ip = t.ip { dong("Địa chỉ", ip) }
                        if let g = t.tenGoi { dong("Gói", g) }
                    }
                    dong("Thẻ hết hạn", String(format: "%02d/%d", tt.hanTheThang, tt.hanTheNam))
                    Button {
                        openURL(Self.trangThanhToan)
                    } label: {
                        Label("Mở trang thanh toán Contabo", systemImage: "creditcard")
                    }
                    Button("Sửa lịch trừ tiền / thẻ") { suaThanhToan = true }
                    Button(info?.daDu == true ? "Sửa thông tin Contabo API" : "Nhập thông tin Contabo API") { suaApi = true }
                    if info != nil {
                        Button("Xoá thông tin API khỏi máy này", role: .destructive) {
                            ContaboApiInfo.xoa(); info = nil; kt.trangThai = nil
                        }
                    }
                    Text("Laptop quầy và máy dev tự bật lại máy chủ khi Contabo tắt (5 phút/lần). Trang thanh toán: " +
                         "Top Up Balance để nạp sẵn số dư, Add new Payment Method để thêm thẻ/PayPal dự phòng.")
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
            ContaboThanhToanForm(tt: tt) { moi in moi.luu(); tt = moi }
        }
    }

    private func dong(_ trai: String, _ phai: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(trai).foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(phai).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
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

private struct ContaboThanhToanForm: View {
    @Environment(\.dismiss) private var dismiss
    @State var tt: ContaboThanhToan
    let luu: (ContaboThanhToan) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Giá mỗi tháng", text: $tt.giaThang)
                Stepper("Trừ tiền ngày \(tt.ngayTru)", value: $tt.ngayTru, in: 1...28)
                TextField("Phương thức (VD Visa •••• 2608)", text: $tt.phuongThuc)
                Stepper("Thẻ hết hạn tháng \(tt.hanTheThang)", value: $tt.hanTheThang, in: 1...12)
                Stepper("Năm \(String(tt.hanTheNam))", value: $tt.hanTheNam, in: 2025...2045)
            }
            .navigationTitle("Lịch trừ tiền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Lưu") { luu(tt); dismiss() } }
            }
        }
    }
}
