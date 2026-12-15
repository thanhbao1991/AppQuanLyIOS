import SwiftUI

/// Menu > Đổi mật khẩu (16/12/2026): đổi mật khẩu tài khoản nhân viên ngay trong app. Chọn tài khoản, gõ mật khẩu mới
/// 2 lần → PUT /api/TaiKhoan/{id} (backend chỉ cho Admin). Backend thu hồi MỌI phiên của tài khoản đó: máy khác phải đăng nhập lại;
/// đổi chính tài khoản đang dùng thì máy này tự đăng nhập lại bằng mật khẩu mới. Mật khẩu mới lưu Keychain
/// (MatKhauDaLuu) cho màn đăng nhập + nút chuyển nhanh admin ↔ ty.
struct DoiMatKhauView: View {
    @State private var taiKhoans: [TaiKhoanDto] = []
    @State private var daTai = false
    @State private var taiLoi = false
    @State private var chonId: String?
    @State private var matKhau = ""
    @State private var nhapLai = ""
    @State private var hienMatKhau = false
    @State private var dangDoi = false
    @State private var hoiXacNhan = false
    @State private var ketQua: KetQua?

    private struct KetQua {
        let tieuDe: String
        let noiDung: String
    }

    private var dangChon: TaiKhoanDto? { taiKhoans.first { $0.id == chonId } }

    /// Lỗi hiện dưới ô nhập: luật mật khẩu trước, rồi mới tới 2 ô chưa khớp (chỉ khi đã gõ ô nhập lại).
    private var loiHienThi: String? {
        if !matKhau.isEmpty, let loi = KiemTraMatKhau.loi(matKhau, tenDangNhap: dangChon?.tenDangNhap ?? "") {
            return loi
        }
        if !nhapLai.isEmpty && nhapLai != matKhau { return "Hai ô chưa giống nhau." }
        return nil
    }

    private var doiDuoc: Bool {
        dangChon != nil && !matKhau.isEmpty && nhapLai == matKhau && loiHienThi == nil && !dangDoi
    }

    private func laMayNay(_ tk: TaiKhoanDto) -> Bool {
        tk.tenDangNhap.lowercased() == Prefs.lastTaiKhoan.lowercased()
    }

    /// Hậu quả của việc đổi — hiện dưới nút và trong hộp xác nhận.
    private var ghiChu: String {
        guard let tk = dangChon else { return "" }
        let ten = tk.tenHienThiHoacDangNhap
        var s = laMayNay(tk)
            ? "Máy này tự đăng nhập lại bằng mật khẩu mới. Máy khác đang dùng \(ten) (máy quầy, điện thoại khác…) bị đăng xuất ngay, phải đăng nhập lại."
            : "Mọi máy đang dùng \(ten) bị đăng xuất ngay, phải đăng nhập lại bằng mật khẩu mới."
        if tk.vaiTro?.lowercased() == "shipper" {
            s += " Máy shipper phải cài APK mới (có ô nhập mật khẩu) TRƯỚC — bản cũ ghi sẵn mật khẩu cũ, đổi xong là không vào được."
        }
        return s
    }

    var body: some View {
        Group {
            if !daTai {
                fullScreenLoading()
            } else if taiKhoans.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    if taiLoi {
                        ThongKeLoadErrorBanner(text: "Chưa tải được danh sách tài khoản") { Task { await taiDanhSach() } }
                            .padding(.horizontal, 12)
                    } else {
                        Text("Không có tài khoản nào đang hoạt động").foregroundColor(.textMuted)
                    }
                    Spacer()
                }
            } else {
                danhSach
            }
        }
        .navigationTitle("Đổi mật khẩu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await taiDanhSach() }
        .popupHost { host in
            host
                .confirmationDialog("Đổi mật khẩu \(dangChon?.tenHienThiHoacDangNhap ?? "")?", isPresented: $hoiXacNhan, titleVisibility: .visible) {
                    Button("Đổi mật khẩu", role: .destructive) { Task { await doi() } }
                    Button("Huỷ", role: .cancel) {}
                } message: {
                    Text(ghiChu)
                }
                .alert(ketQua?.tieuDe ?? "", isPresented: Binding(get: { ketQua != nil }, set: { if !$0 { ketQua = nil } })) {
                    Button("OK") { ketQua = nil }
                } message: {
                    Text(ketQua?.noiDung ?? "")
                }
        }
    }

    private var danhSach: some View {
        List {
            Section("Tài khoản") {
                ForEach(taiKhoans) { tk in
                    Button {
                        chonId = tk.id
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tk.tenHienThiHoacDangNhap).foregroundStyle(.primary)
                                Text(moTa(tk)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if tk.id == chonId {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.brandPrimary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                oNhap("Mật khẩu mới", $matKhau)
                oNhap("Nhập lại mật khẩu mới", $nhapLai)
                Toggle("Hiện mật khẩu", isOn: $hienMatKhau)
            } header: {
                Text("Mật khẩu mới")
            } footer: {
                if let loi = loiHienThi {
                    Text(loi).foregroundStyle(Color.dangerColor)
                } else {
                    Text("Ít nhất \(KiemTraMatKhau.toiThieu) ký tự: chữ không dấu, số, ký hiệu. Đừng dùng 123456, ngày sinh, số điện thoại hay tên quán.")
                }
            }

            Section {
                Button {
                    hoiXacNhan = true
                } label: {
                    HStack {
                        Spacer()
                        if dangDoi {
                            ProgressView()
                        } else {
                            Text("Đổi mật khẩu").fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(!doiDuoc)
            } footer: {
                Text(ghiChu)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.appNen)
        .scrollDismissesKeyboard(.interactively)
        .tint(.brandPrimary)
    }

    @ViewBuilder
    private func oNhap(_ nhan: String, _ text: Binding<String>) -> some View {
        Group {
            if hienMatKhau {
                TextField(nhan, text: text)
            } else {
                SecureField(nhan, text: text)
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }

    private func moTa(_ tk: TaiKhoanDto) -> String {
        var s = "\(tk.tenDangNhap) · \(Self.tenVaiTro(tk.vaiTro))"
        if laMayNay(tk) { s += " · đang dùng máy này" }
        return s
    }

    private static func tenVaiTro(_ v: String?) -> String {
        switch v?.lowercased() {
        case "admin": return "Admin"
        case "nhanvien": return "Nhân viên"
        case "shipper": return "Shipper"
        default: return v ?? "?"
        }
    }

    private static func thuTuVaiTro(_ v: String?) -> Int {
        switch v?.lowercased() {
        case "admin": return 0
        case "nhanvien": return 1
        case "shipper": return 2
        default: return 3
        }
    }

    private func taiDanhSach() async {
        guard let ds = await APIClient.shared.getTaiKhoanOrNil() else {
            taiLoi = true
            daTai = true
            return
        }
        taiLoi = false
        // Tài khoản đang dùng máy này lên đầu (hay đổi nhất), rồi theo vai trò; tài khoản đã khoá không đăng nhập
        // được nên bỏ.
        taiKhoans = ds.filter(\.isActive).sorted { a, b in
            if laMayNay(a) != laMayNay(b) { return laMayNay(a) }
            let ta = Self.thuTuVaiTro(a.vaiTro), tb = Self.thuTuVaiTro(b.vaiTro)
            if ta != tb { return ta < tb }
            return a.tenDangNhap.lowercased() < b.tenDangNhap.lowercased()
        }
        if chonId == nil || !taiKhoans.contains(where: { $0.id == chonId }) {
            chonId = taiKhoans.first?.id
        }
        daTai = true
    }

    private func doi() async {
        guard let tk = dangChon, doiDuoc else { return }
        let moi = matKhau
        let ten = tk.tenHienThiHoacDangNhap
        let doiChinhMinh = laMayNay(tk)
        dangDoi = true
        defer { dangDoi = false }

        let kq = await APIClient.shared.doiMatKhau(tk, matKhauMoi: moi)
        guard kq.success else {
            ketQua = KetQua(tieuDe: "Chưa đổi được", noiDung: kq.message ?? "Thử lại sau.")
            return
        }
        // Lưu TRƯỚC khi đăng nhập lại: phiên cũ đã bị thu hồi, request nào lỡ chạy trước sẽ đưa app về màn đăng nhập —
        // màn đó tự đăng nhập bằng mật khẩu lưu ở đây.
        MatKhauDaLuu.luu(moi, cho: tk.tenDangNhap)
        matKhau = ""
        nhapLai = ""

        if !doiChinhMinh {
            ketQua = KetQua(tieuDe: "Đã đổi mật khẩu \(ten)",
                            noiDung: "Mọi máy đang dùng \(ten) đã bị đăng xuất, đăng nhập lại bằng mật khẩu mới. Máy này đã nhớ mật khẩu mới.")
        } else if await dangNhapLai(tk.tenDangNhap, moi) {
            ketQua = KetQua(tieuDe: "Đã đổi mật khẩu \(ten)",
                            noiDung: "Máy này đã đăng nhập lại bằng mật khẩu mới. Máy khác đang dùng \(ten) phải đăng nhập lại.")
        } else {
            ketQua = KetQua(tieuDe: "Đã đổi mật khẩu \(ten)",
                            noiDung: "Mạng chập chờn nên máy này chưa vào lại được — app sẽ về màn đăng nhập, mật khẩu mới đã điền sẵn.")
        }
    }

    /// Phiên máy này vừa bị thu hồi (đổi chính tài khoản đang dùng) — đăng nhập lại ngay, giống nút chuyển nhanh.
    private func dangNhapLai(_ taiKhoan: String, _ matKhau: String) async -> Bool {
        guard case .success(let resp) = await APIClient.shared.login(taiKhoan: taiKhoan, matKhau: matKhau),
              let token = resp.token else { return false }
        // clear() trước: saveSession bỏ qua refreshToken/tên rỗng — không clear thì có thể giữ refresh token đã thu hồi.
        Prefs.clear()
        Prefs.lastTaiKhoan = taiKhoan
        Prefs.saveSession(token: token, refreshToken: resp.refreshToken, displayName: resp.tenHienThi ?? taiKhoan)
        NotificationCenter.default.post(name: .phienLamMoi, object: nil)
        return true
    }
}

/// Luật mật khẩu tài khoản nhân viên (màn Đổi mật khẩu) — tách riêng để unit test. Chặn đúng mấy kiểu kẻ dò mật khẩu
/// thử đầu tiên + mấy thứ làm máy khác không đăng nhập được; không ép hoa/thường/ký hiệu.
enum KiemTraMatKhau {
    static let toiThieu = 8
    /// TaiKhoanDto.MatKhau bên backend: [StringLength(200)].
    static let toiDa = 200

    private static let chuoiDeDoan = ["123456", "654321", "111111", "000000", "password", "matkhau", "qwerty", "abc123", "denn"]

    /// nil = dùng được; khác nil = lý do (hiện dưới ô nhập).
    static func loi(_ mk: String, tenDangNhap: String) -> String? {
        if mk.count < toiThieu { return "Cần ít nhất \(toiThieu) ký tự." }
        if mk.count > toiDa { return "Dài quá (tối đa \(toiDa) ký tự)." }
        if mk.first?.isWhitespace == true || mk.last?.isWhitespace == true {
            return "Bỏ khoảng trắng ở đầu và cuối (máy tính quầy tự cắt đi, sẽ không đăng nhập được)."
        }
        // Chữ có dấu: điện thoại và máy tính có thể gõ ra mã Unicode khác nhau (dựng sẵn/tổ hợp) → cùng một mật khẩu
        // mà máy này vào được, máy kia không.
        if mk.unicodeScalars.contains(where: { !$0.isASCII || $0.value < 0x20 || $0.value == 0x7F }) {
            return "Dùng chữ không dấu, số và ký hiệu (chữ có dấu gõ trên máy khác có thể không khớp)."
        }
        let thuong = mk.lowercased()
        if Set(thuong).count <= 2 { return "Dễ đoán quá: toàn ký tự lặp lại." }
        if "01234567890123456789".contains(thuong) || "98765432109876543210".contains(thuong) {
            return "Dễ đoán quá: dãy số liên tiếp."
        }
        let ten = tenDangNhap.lowercased()
        if ten.count >= 3 && thuong.contains(ten) { return "Đừng để tên đăng nhập trong mật khẩu." }
        if let chuoi = chuoiDeDoan.first(where: { thuong.contains($0) }) { return "Dễ đoán quá: có \"\(chuoi)\"." }
        return nil
    }
}
