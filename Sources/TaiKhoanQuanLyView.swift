import SwiftUI

/// Menu > Quản lý tài khoản (16/12/2026) — gộp "Thiết bị đăng nhập" + "Đổi mật khẩu" cũ: danh sách tài khoản → mỗi tài
/// khoản xem thông tin đăng nhập, máy đang đăng nhập (ngắt kết nối từng máy hoặc tất cả) và đổi mật khẩu.
/// Quyền do backend quyết: tài khoản "admin" xem/ngắt được phiên của mọi tài khoản, tài khoản khác chỉ của chính mình
/// (AuthService.GetSessionsAsync/RevokeSessionAsync); đổi mật khẩu + cảnh báo mật khẩu dễ đoán chỉ vai trò Admin.
@MainActor
final class TaiKhoanQuanLyStore: ObservableObject {
    @Published private(set) var taiKhoans: [TaiKhoanDto] = []
    @Published private(set) var phiens: [PhienDangNhapDto] = []
    /// id chữ thường các tài khoản mật khẩu dễ đoán; nil = chưa biết (đang kiểm, không phải admin, backend cũ).
    @Published private(set) var matKhauDeDoan: Set<String>? = nil
    @Published private(set) var daTai = false
    @Published private(set) var taiLoi = false
    /// Bản app nhân viên (30/12/2026): mới nhất + mức đang bắt; nil = không phải admin / backend cũ.
    @Published private(set) var phienBanNV: TrangThaiPhienBanNhanVienDto? = nil

    nonisolated static let bundleNhanVien = "com.denncoffee.appnhanvien"

    func taiLai() async {
        async let dsTaiKhoan = APIClient.shared.getTaiKhoanOrNil()
        async let dsPhien = APIClient.shared.getSessionsOrNil()
        let (tk, ph) = await (dsTaiKhoan, dsPhien)
        // Tài khoản đã khoá không đăng nhập được (vd người giao chưa cấp đăng nhập) — không có gì để quản lý ở đây.
        if let tk { taiKhoans = tk.filter(\.isActive) }
        if let ph { phiens = ph }
        taiLoi = tk == nil || ph == nil
        daTai = true
        // Máy chủ thử BCrypt từng tài khoản (~1 giây) — danh sách hiện trước, cảnh báo hiện sau.
        if laAdmin {
            async let pb = APIClient.shared.getPhienBanNhanVienOrNil()
            async let mk = APIClient.shared.getMatKhauDeDoanOrNil()
            phienBanNV = await pb
            matKhauDeDoan = await mk
        }
    }

    /// Máy chạy app nhân viên bản cũ: chưa báo số bản (bản trước 30/12/2026) hoặc thấp hơn bản mới nhất.
    func laBanCu(_ p: PhienDangNhapDto) -> Bool {
        guard p.maUngDung == Self.bundleNhanVien else { return false }
        guard let ban = p.banApp else { return true }
        guard let moi = phienBanNV?.moiNhat else { return false }
        return ban < moi
    }

    var soMayBanCu: Int { phiens.filter(laBanCu).count }

    /// Máy app nhân viên đã báo số bản mà thấp hơn `ban` — bị chặn ngay nếu bắt cập nhật lên `ban`.
    func soMayDuoi(_ ban: Int) -> Int {
        phiens.filter { $0.maUngDung == Self.bundleNhanVien && ($0.banApp ?? Int.max) < ban }.count
    }

    func datToiThieu(_ ban: Int?) async -> ActionResult {
        let kq = await APIClient.shared.datToiThieuPhienBanNhanVien(ban)
        await taiLai()
        return kq
    }

    /// Tài khoản của máy này: theo phiên "thiết bị này" (chắc chắn), chưa có thì theo lần đăng nhập gần nhất.
    var taiKhoanMayNay: String {
        (phiens.first(where: \.laThietBiHienTai)?.tenTaiKhoan ?? Prefs.lastTaiKhoan).lowercased()
    }

    /// Backend chỉ cho tài khoản "admin" xem phiên của tài khoản khác.
    var laAdmin: Bool { taiKhoanMayNay == "admin" }

    func laMayNay(_ tk: TaiKhoanDto) -> Bool { tk.tenDangNhap.lowercased() == taiKhoanMayNay }

    /// Admin thấy mọi tài khoản; tài khoản khác chỉ thấy chính mình (phiên của người khác backend không trả). Tài khoản
    /// máy này lên đầu, rồi theo vai trò.
    var hienThi: [TaiKhoanDto] {
        let ds = laAdmin ? taiKhoans : taiKhoans.filter { laMayNay($0) }
        return ds.sorted { a, b in
            if laMayNay(a) != laMayNay(b) { return laMayNay(a) }
            let ta = Self.thuTuVaiTro(a.vaiTro), tb = Self.thuTuVaiTro(b.vaiTro)
            if ta != tb { return ta < tb }
            return a.tenDangNhap.lowercased() < b.tenDangNhap.lowercased()
        }
    }

    func taiKhoan(id: String) -> TaiKhoanDto? { taiKhoans.first { $0.id == id } }

    func phien(cua tk: TaiKhoanDto) -> [PhienDangNhapDto] { Self.phien(cua: tk, trong: phiens) }

    /// true = dễ đoán, false = không, nil = chưa biết.
    func deDoan(_ tk: TaiKhoanDto) -> Bool? { matKhauDeDoan.map { $0.contains(tk.id.lowercased()) } }

    /// Ngắt mọi máy của tài khoản, trừ máy này (máy này dùng Menu > Đăng xuất). Trả số máy chưa ngắt được.
    func ngatTatCa(_ tk: TaiKhoanDto) async -> Int {
        var loi = 0
        for p in phien(cua: tk) where !p.laThietBiHienTai {
            if !(await APIClient.shared.revokeSession(id: p.id)).success { loi += 1 }
        }
        await taiLai()
        return loi
    }

    /// Phiên của 1 tài khoản: khớp TaiKhoanId (backend từ 16/12/2026), thiếu thì khớp tên đăng nhập. Máy này lên đầu,
    /// rồi máy hoạt động gần nhất.
    nonisolated static func phien(cua tk: TaiKhoanDto, trong ds: [PhienDangNhapDto]) -> [PhienDangNhapDto] {
        ds.filter { p in
            if let id = p.taiKhoanId, !id.isEmpty { return id.lowercased() == tk.id.lowercased() }
            return (p.tenTaiKhoan ?? "").lowercased() == tk.tenDangNhap.lowercased()
        }
        .sorted { a, b in
            if a.laThietBiHienTai != b.laThietBiHienTai { return a.laThietBiHienTai }
            // Cùng định dạng ISO, cùng múi giờ → so chuỗi cũng là so thời gian.
            return (a.lanCuoiHoatDong ?? a.ngayTao) > (b.lanCuoiHoatDong ?? b.ngayTao)
        }
    }

    nonisolated static func thuTuVaiTro(_ v: String?) -> Int {
        switch v?.lowercased() {
        case "admin": return 0
        case "nhanvien": return 1
        case "shipper": return 2
        default: return 3
        }
    }

    nonisolated static func tenVaiTro(_ v: String?) -> String {
        switch v?.lowercased() {
        case "admin": return "Admin"
        case "nhanvien": return "Nhân viên"
        case "shipper": return "Shipper"
        default: return (v?.isEmpty == false) ? v! : "Chưa rõ vai trò"
        }
    }
}

/// Giờ của phiên đăng nhập: backend trả "yyyy-MM-ddTHH:mm:ss.fffffff" KHÔNG kèm múi giờ nhưng thật ra là UTC — cắt phần
/// lẻ của giây rồi đọc theo UTC (đọc theo giờ máy là lệch 7 tiếng).
enum GioPhien {
    static func date(_ iso: String?) -> Date? {
        guard let iso, iso.count >= 19 else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        return f.date(from: String(iso.prefix(19)))
    }

    /// "14:02 15/12" theo giờ máy.
    static func gio(_ iso: String?) -> String {
        guard let d = date(iso) else { return "--:-- --/--" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm dd/MM"
        f.locale = Locale(identifier: "vi_VN")
        return f.string(from: d)
    }

    /// "5 phút trước", "2 ngày trước"…; dưới 1 phút là "vừa xong".
    static func truoc(_ iso: String?, so bayGio: Date = Date()) -> String? {
        guard let d = date(iso) else { return nil }
        if bayGio.timeIntervalSince(d) < 60 { return "vừa xong" }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: bayGio)
    }
}

struct TaiKhoanQuanLyView: View {
    @StateObject private var store = TaiKhoanQuanLyStore()
    @State private var hoiBatBan: Int?
    @State private var dangDat = false
    @State private var thongBaoBan: String?

    var body: some View {
        Group {
            if !store.daTai {
                fullScreenLoading()
            } else if store.hienThi.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    if store.taiLoi {
                        ThongKeLoadErrorBanner(text: "Chưa tải được danh sách tài khoản") { Task { await store.taiLai() } }
                            .padding(.horizontal, 12)
                    } else {
                        Text("Không có tài khoản nào đăng nhập được").foregroundColor(.textMuted)
                    }
                    Spacer()
                }
            } else {
                List {
                    if store.taiLoi {
                        ThongKeLoadErrorBanner(text: "Chưa tải được đủ thông tin") { Task { await store.taiLai() } }
                            .listRowSeparator(.hidden)
                    }
                    if store.laAdmin, let pb = store.phienBanNV {
                        phienBanSection(pb)
                    }
                    Section {
                        ForEach(store.hienThi) { tk in
                            NavigationLink {
                                TaiKhoanChiTietView(store: store, taiKhoanId: tk.id)
                            } label: {
                                TaiKhoanRow(taiKhoan: tk, soMay: store.phien(cua: tk).count,
                                            laMayNay: store.laMayNay(tk), deDoan: store.deDoan(tk) == true,
                                            banCu: store.phien(cua: tk).contains(where: store.laBanCu))
                            }
                        }
                    } footer: {
                        Text(store.laAdmin
                             ? "Chạm vào tài khoản để xem máy đang đăng nhập, ngắt kết nối hoặc đổi mật khẩu."
                             : "Đăng nhập tài khoản admin để xem và quản lý mọi tài khoản.")
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Color.appNen)
                .tint(.brandPrimary)
                .refreshable { await store.taiLai() }
            }
        }
        .navigationTitle("Quản lý tài khoản")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await store.taiLai() }
        .popupHost { host in
            host
                .confirmationDialog(hoiBatBan.map { "Bắt cập nhật lên bản \($0)?" } ?? "",
                                    isPresented: Binding(get: { hoiBatBan != nil }, set: { if !$0 { hoiBatBan = nil } }),
                                    titleVisibility: .visible, presenting: hoiBatBan) { ban in
                    Button("Bắt cập nhật") { Task { await datToiThieu(ban) } }
                    Button("Huỷ", role: .cancel) {}
                } message: { ban in
                    let n = store.soMayDuoi(ban)
                    Text((n > 0 ? "\(n) máy đang dùng bản thấp hơn sẽ bị chặn ngay khi mở app" : "Máy nào dùng bản thấp hơn sẽ bị chặn khi mở app")
                         + ", tới khi vào TestFlight cập nhật.")
                }
                .alert("App nhân viên", isPresented: Binding(get: { thongBaoBan != nil }, set: { if !$0 { thongBaoBan = nil } })) {
                    Button("OK") { thongBaoBan = nil }
                } message: {
                    Text(thongBaoBan ?? "")
                }
        }
    }

    private func phienBanSection(_ pb: TrangThaiPhienBanNhanVienDto) -> some View {
        let soCu = store.soMayBanCu
        return Section {
            LabeledContent("Bản mới nhất", value: pb.moiNhat.map { "\($0)" } ?? "Chưa có máy báo")
            LabeledContent("Máy dùng bản cũ") {
                Text(soCu == 0 ? "Không có" : "\(soCu) máy")
                    .foregroundStyle(soCu > 0 ? Color.orange : Color.secondary)
            }
            LabeledContent("Bắt cập nhật", value: pb.toiThieu.map { "Đang bắt từ bản \($0)" } ?? "Không bắt")
            if let moi = pb.moiNhat, (pb.toiThieu ?? 0) < moi {
                Button {
                    hoiBatBan = moi
                } label: {
                    HStack {
                        Label("Bắt cập nhật lên bản \(moi)", systemImage: "arrow.down.app")
                        Spacer()
                        if dangDat { ProgressView() }
                    }
                }
                .disabled(dangDat)
            }
            if pb.toiThieu != nil {
                Button(role: .destructive) {
                    Task { await datToiThieu(nil) }
                } label: {
                    Text("Bỏ bắt cập nhật")
                }
                .disabled(dangDat)
            }
        } header: {
            Text("App nhân viên")
        } footer: {
            Text("Bắt cập nhật: máy dùng bản thấp hơn hiện màn \"Cần cập nhật\", phải vào TestFlight cập nhật mới dùng tiếp. Máy ghi \"bản cũ\" không có số là bản trước 30/12, chưa chặn được: nhắc nhân viên tự cập nhật một lần.")
        }
    }

    private func datToiThieu(_ ban: Int?) async {
        dangDat = true
        let kq = await store.datToiThieu(ban)
        dangDat = false
        if !kq.success { thongBaoBan = kq.message ?? "Chưa lưu được, thử lại sau." }
    }
}

struct TaiKhoanChiTietView: View {
    @ObservedObject var store: TaiKhoanQuanLyStore
    let taiKhoanId: String

    @State private var ngatPhien: PhienDangNhapDto?
    @State private var hoiNgatTatCa = false
    @State private var dangNgatTatCa = false
    @State private var thongBao: String?

    private static let ghiChuNgat = "Máy đó bị đăng xuất ngay, muốn dùng tiếp phải đăng nhập lại (mật khẩu giữ nguyên)."

    var body: some View {
        Group {
            if let tk = store.taiKhoan(id: taiKhoanId) {
                noiDung(tk)
            } else {
                VStack {
                    Spacer()
                    Text("Tài khoản này không còn đăng nhập được").foregroundColor(.textMuted)
                    Spacer()
                }
            }
        }
        .navigationTitle("Tài khoản")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .confirmDelete(
            $ngatPhien,
            title: "Ngắt kết nối",
            confirmLabel: "Ngắt kết nối",
            name: { PhienRow.ten($0) },
            note: Self.ghiChuNgat,
            perform: { await APIClient.shared.revokeSession(id: $0.id) },
            onDone: { await store.taiLai() }
        )
        .popupHost { host in
            host
                .confirmationDialog(tieuDeNgatTatCa, isPresented: $hoiNgatTatCa, titleVisibility: .visible) {
                    Button("Ngắt kết nối", role: .destructive) { Task { await ngatTatCa() } }
                    Button("Huỷ", role: .cancel) {}
                } message: {
                    Text("Các máy đó bị đăng xuất ngay, muốn dùng tiếp phải đăng nhập lại (mật khẩu giữ nguyên).")
                }
                .alert("Ngắt kết nối", isPresented: Binding(get: { thongBao != nil }, set: { if !$0 { thongBao = nil } })) {
                    Button("OK") { thongBao = nil }
                } message: {
                    Text(thongBao ?? "")
                }
        }
    }

    private func noiDung(_ tk: TaiKhoanDto) -> some View {
        let phiens = store.phien(cua: tk)
        let coMayKhac = phiens.contains { !$0.laThietBiHienTai }
        let laMayNay = store.laMayNay(tk)
        return List {
            Section {
                HStack(spacing: 14) {
                    ChuCaiDau(ten: tk.tenHienThiHoacDangNhap, co: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(tk.tenHienThiHoacDangNhap).font(.title3.bold())
                            if laMayNay { NhanMayNay() }
                        }
                        Text(TaiKhoanQuanLyStore.tenVaiTro(tk.vaiTro))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Thông tin đăng nhập") {
                LabeledContent("Tên đăng nhập", value: tk.tenDangNhap)
                LabeledContent("Mật khẩu") { trangThaiMatKhau(tk) }
                NavigationLink {
                    DoiMatKhauView(taiKhoan: tk, doiChinhMinh: laMayNay) { await store.taiLai() }
                } label: {
                    Label("Đổi mật khẩu", systemImage: "key")
                }
            }

            Section {
                if phiens.isEmpty {
                    Text("Không có máy nào đang đăng nhập").foregroundColor(.textMuted)
                }
                ForEach(phiens) { p in
                    if p.laThietBiHienTai {
                        PhienRow(phien: p, banCu: store.laBanCu(p))
                    } else {
                        Button {
                            ngatPhien = p
                        } label: {
                            PhienRow(phien: p, banCu: store.laBanCu(p))
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing) {
                            Button {
                                ngatPhien = p
                            } label: {
                                Label("Ngắt", systemImage: "xmark.circle")
                            }
                            .tint(.dangerColor)
                        }
                    }
                }
                if coMayKhac {
                    Button(role: .destructive) {
                        hoiNgatTatCa = true
                    } label: {
                        HStack {
                            Text(laMayNay ? "Ngắt kết nối mọi máy khác" : "Ngắt kết nối tất cả")
                            Spacer()
                            if dangNgatTatCa { ProgressView() }
                        }
                    }
                    .disabled(dangNgatTatCa)
                }
            } header: {
                Text("Đang đăng nhập · \(phiens.count) máy")
            } footer: {
                Text("Chạm vào một máy để ngắt kết nối: máy đó bị đăng xuất ngay, mật khẩu giữ nguyên. Nghi lộ mật khẩu thì Đổi mật khẩu — mọi máy bị đăng xuất cùng lúc.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.appNen)
        .tint(.brandPrimary)
        .refreshable { await store.taiLai() }
    }

    @ViewBuilder
    private func trangThaiMatKhau(_ tk: TaiKhoanDto) -> some View {
        switch store.deDoan(tk) {
        case .some(true):
            Label("Dễ đoán, nên đổi", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        case .some(false):
            Label("Không dễ đoán", systemImage: "checkmark.shield.fill")
                .foregroundStyle(Color.successColor)
        case .none:
            Text("••••••••").foregroundStyle(.secondary)
        }
    }

    private var tieuDeNgatTatCa: String {
        guard let tk = store.taiKhoan(id: taiKhoanId) else { return "Ngắt kết nối?" }
        let n = store.phien(cua: tk).filter { !$0.laThietBiHienTai }.count
        return store.laMayNay(tk)
            ? "Ngắt kết nối \(n) máy khác?"
            : "Ngắt kết nối cả \(n) máy của \(tk.tenHienThiHoacDangNhap)?"
    }

    private func ngatTatCa() async {
        guard let tk = store.taiKhoan(id: taiKhoanId) else { return }
        dangNgatTatCa = true
        let loi = await store.ngatTatCa(tk)
        dangNgatTatCa = false
        if loi > 0 { thongBao = "Còn \(loi) máy chưa ngắt được — kéo xuống để tải lại rồi thử lần nữa." }
    }
}

private struct TaiKhoanRow: View {
    let taiKhoan: TaiKhoanDto
    let soMay: Int
    let laMayNay: Bool
    let deDoan: Bool
    let banCu: Bool

    var body: some View {
        HStack(spacing: 12) {
            ChuCaiDau(ten: taiKhoan.tenHienThiHoacDangNhap, co: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(taiKhoan.tenHienThiHoacDangNhap).font(.body.weight(.medium))
                    if laMayNay { NhanMayNay() }
                }
                Text("\(taiKhoan.tenDangNhap) · \(TaiKhoanQuanLyStore.tenVaiTro(taiKhoan.vaiTro))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if deDoan {
                    Label("Mật khẩu dễ đoán, nên đổi", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                }
                if banCu {
                    Label("App nhân viên bản cũ", systemImage: "arrow.down.app")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            Text(soMay == 0 ? "Chưa đăng nhập" : "\(soMay) máy")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

private struct PhienRow: View {
    let phien: PhienDangNhapDto
    var banCu: Bool = false

    /// "App Nhân viên · bản 85" / "· bản cũ"; nil = không phải app nhân viên.
    private var dongBan: String? {
        guard phien.maUngDung == TaiKhoanQuanLyStore.bundleNhanVien else { return nil }
        if let b = phien.banApp { return "App Nhân viên · bản \(b)" + (banCu ? " (cũ)" : "") }
        return "App Nhân viên · bản cũ"
    }

    static func ten(_ p: PhienDangNhapDto) -> String {
        if let t = p.thietBi, !t.isEmpty { return t }
        return "Máy không tên"
    }

    private var icon: String {
        switch phien.nenTang {
        case "Desktop": return "desktopcomputer"
        case "Android": return "candybarphone"
        case "iOS": return "iphone"
        default: return "questionmark"
        }
    }

    private var loaiMay: String {
        switch phien.nenTang {
        case "Desktop": return "Máy tính"
        case "Android": return "Android"
        case "iOS": return "iPhone"
        default: return "Không rõ loại máy"
        }
    }

    private var mau: Color { phien.laThietBiHienTai ? .successColor : .brandPrimary }

    private var dongHoatDong: String {
        if phien.laThietBiHienTai { return "\(loaiMay) · đang dùng" }
        if let t = GioPhien.truoc(phien.lanCuoiHoatDong) { return "\(loaiMay) · hoạt động \(t)" }
        return loaiMay
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(mau)
                .frame(width: 36, height: 36)
                .background(mau.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(Self.ten(phien))
                    if phien.laThietBiHienTai { NhanMayNay() }
                }
                Text(dongHoatDong).font(.caption).foregroundStyle(.secondary)
                if let dongBan {
                    Text(dongBan)
                        .font(.caption.weight(banCu ? .semibold : .regular))
                        .foregroundStyle(banCu ? Color.orange : Color.secondary)
                }
                Text("Đăng nhập \(GioPhien.gio(phien.ngayTao))").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if !phien.laThietBiHienTai {
                Image(systemName: "xmark.circle").foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

private struct ChuCaiDau: View {
    let ten: String
    let co: CGFloat

    var body: some View {
        Text(String(ten.prefix(1)).uppercased())
            .font(.system(size: co * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: co, height: co)
            .background(Color.brandPrimary, in: Circle())
    }
}

private struct NhanMayNay: View {
    var body: some View {
        Text("Máy này")
            .font(.caption2.bold())
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.successColor, in: Capsule())
            .foregroundStyle(.white)
    }
}
