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

/// Dòng tóm tắt trong Trợ lý ảo.
struct MayChuContaboRow: View {
    @State private var backendSong: Bool?
    @State private var tt = ContaboThanhToan.lay()

    var body: some View {
        NavigationLink { MayChuContaboView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "server.rack")
                    .font(.title3)
                    .foregroundColor(mau)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Máy chủ Contabo").font(.subheadline.weight(.semibold))
                    Text(dongPhu).font(.caption).foregroundColor(backendSong == false || theSapHet ? .red : .secondary)
                }
            }
        }
        .task {
            tt = ContaboThanhToan.lay()
            backendSong = await ContaboAPI.backendSong()
        }
    }

    private var theSapHet: Bool { (tt.soNgayConThe ?? 999) < 60 }
    private var mau: Color { backendSong == false || theSapHet ? .red : (backendSong == true ? .green : .secondary) }
    private var dongPhu: String {
        if backendSong == false { return "Máy chủ KHÔNG trả lời — bấm để xem / bật lại" }
        if theSapHet { return "Thẻ trừ tiền sắp hết hạn — đổi thẻ ngay" }
        let f = DateFormatter(); f.dateFormat = "dd/MM"
        return (backendSong == true ? "Đang chạy" : "Đang kiểm tra…") + " · trừ \(tt.giaThang) ngày \(f.string(from: tt.lanTruKeTiep))"
    }
}

struct MayChuContaboView: View {
    @Environment(\.openURL) private var openURL
    @State private var info = ContaboApiInfo.lay()
    @State private var tt = ContaboThanhToan.lay()
    @State private var trangThai: ContaboTrangThai?
    @State private var backendSong: Bool?
    @State private var loi: String?
    @State private var dangTai = false
    @State private var dangBat = false
    @State private var hoiBat = false
    @State private var thongBao: String?
    @State private var suaApi = false
    @State private var suaThanhToan = false

    private static let trangThanhToan = URL(string: "https://my.contabo.com/account/billing/invoices")!

    var body: some View {
        List {
            Section("Trạng thái") {
                dong("Backend (api.denncoffee.com)",
                     backendSong == nil ? "Đang kiểm tra…" : (backendSong! ? "Trả lời bình thường" : "KHÔNG trả lời"),
                     do_: backendSong == false)
                if info?.daDu != true {
                    Button("Nhập thông tin Contabo API") { suaApi = true }
                } else if let t = trangThai {
                    dong("VPS (Contabo báo)", ContaboAPI.tenTrangThai(t.status), do_: t.status.lowercased() != "running")
                    if let ip = t.ip { dong("Địa chỉ", ip, do_: false) }
                    if let g = t.tenGoi { dong("Gói", g, do_: false) }
                    if let c = t.cancelDate, !c.isEmpty {
                        dong("Hợp đồng bị HUỶ từ", c, do_: true)
                    }
                    if t.status.lowercased() == "stopped" {
                        Button {
                            hoiBat = true
                        } label: {
                            Label(dangBat ? "Đang gửi lệnh bật…" : "Bật lại máy chủ", systemImage: "power")
                                .font(.headline)
                                .foregroundColor(.red)
                        }
                        .disabled(dangBat)
                    }
                } else if dangTai {
                    HStack { ProgressView(); Text("Đang hỏi Contabo…").foregroundColor(.secondary) }
                }
                if let loi { Text(loi).font(.footnote).foregroundColor(.red) }
                if let thongBao { Text(thongBao).font(.footnote).foregroundColor(.green) }
            }

            Section {
                dong("Giá", "\(tt.giaThang)/tháng", do_: false)
                dong("Trừ tự động", "ngày \(tt.ngayTru) hằng tháng — lần tới \(Self.ngay(tt.lanTruKeTiep))", do_: false)
                dong("Phương thức", tt.phuongThuc, do_: false)
                dong("Thẻ hết hạn", String(format: "%02d/%d", tt.hanTheThang, tt.hanTheNam) + conLai,
                     do_: (tt.soNgayConThe ?? 999) < 60)
                Button {
                    openURL(Self.trangThanhToan)
                } label: {
                    Label("Mở trang thanh toán Contabo", systemImage: "creditcard")
                }
                Button("Sửa lịch trừ tiền / thẻ") { suaThanhToan = true }
            } header: {
                Text("Thanh toán")
            } footer: {
                Text("Contabo tự trừ tiền mỗi tháng, không có API trả tiền: trang thanh toán mở trong Safari, bạn tự đăng nhập. " +
                     "Ở đó có Top Up Balance (nạp sẵn số dư, VD 120 USD ≈ 1 năm — thẻ bị khoá máy chủ vẫn chạy) và " +
                     "Add new Payment Method (thêm PayPal làm phương thức dự phòng). Đổi thẻ thì sửa lại ô trên.")
            }

            Section {
                Button("Sửa thông tin Contabo API") { suaApi = true }
                if info != nil {
                    Button("Xoá thông tin API khỏi máy này", role: .destructive) {
                        ContaboApiInfo.xoa(); info = nil; trangThai = nil
                    }
                }
            } footer: {
                Text("Laptop quầy và máy dev tự bật lại máy chủ khi Contabo tắt (5 phút/lần, luân phiên). " +
                     "Nút ở đây dùng khi cả hai máy đó không chạy.")
            }
        }
        .navigationTitle("Máy chủ Contabo")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await tai() }
        .task { await tai() }
        .confirmationDialog("Bật lại máy chủ VPS?", isPresented: $hoiBat, titleVisibility: .visible) {
            Button("Bật máy chủ") { Task { await bat() } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Contabo đang báo VPS tắt. Khởi động mất khoảng 2–5 phút.")
        }
        .sheet(isPresented: $suaApi) {
            ContaboApiForm(info: info ?? ContaboApiInfo()) { moi in
                moi.luu(); info = moi
                Task { await tai() }
            }
        }
        .sheet(isPresented: $suaThanhToan) {
            ContaboThanhToanForm(tt: tt) { moi in moi.luu(); tt = moi }
        }
    }

    private var conLai: String {
        guard let n = tt.soNgayConThe else { return "" }
        return n < 0 ? " — ĐÃ HẾT HẠN" : (n < 60 ? " — còn \(n) ngày" : "")
    }

    private static func ngay(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy"; return f.string(from: d)
    }

    private func dong(_ trai: String, _ phai: String, do_: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(trai).foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(phai).multilineTextAlignment(.trailing).foregroundColor(do_ ? .red : .primary)
                .fontWeight(do_ ? .semibold : .regular)
        }
        .font(.subheadline)
    }

    private func tai() async {
        dangTai = true
        defer { dangTai = false }
        async let song = ContaboAPI.backendSong()
        loi = nil
        if let i = info, i.daDu {
            do { trangThai = try await ContaboAPI.trangThai(i) } catch { loi = error.localizedDescription }
        }
        backendSong = await song
    }

    private func bat() async {
        guard let i = info else { return }
        dangBat = true
        defer { dangBat = false }
        do {
            try await ContaboAPI.bat(i)
            thongBao = "Đã gửi lệnh bật. Chờ 2–5 phút rồi kéo xuống để tải lại."
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            await tai()
        } catch { loi = error.localizedDescription }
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
                        .textContentType(.oneTimeCode)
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
