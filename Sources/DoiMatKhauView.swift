import SwiftUI

/// Đổi mật khẩu 1 tài khoản nhân viên — Menu > Quản lý tài khoản > (tài khoản) > Đổi mật khẩu (16/12/2026).
/// PUT /api/TaiKhoan/{id} (backend chỉ cho Admin) → backend thu hồi MỌI phiên của tài khoản đó: máy khác phải đăng nhập
/// lại; đổi chính tài khoản đang dùng thì máy này tự đăng nhập lại bằng mật khẩu mới. Mật khẩu mới lưu Keychain
/// (MatKhauDaLuu) cho màn đăng nhập + nút chuyển nhanh admin ↔ ty.
struct DoiMatKhauView: View {
    let taiKhoan: TaiKhoanDto
    /// Tài khoản đang dùng trên máy này — đổi xong phải đăng nhập lại ngay (phiên cũ bị thu hồi).
    let doiChinhMinh: Bool
    /// Chạy sau khi đổi xong (tải lại màn tài khoản).
    var onDoiXong: () async -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var matKhau = ""
    @State private var nhapLai = ""
    @State private var hienMatKhau = false
    @State private var dangDoi = false
    @State private var hoiXacNhan = false
    @State private var ketQua: KetQua?

    private struct KetQua {
        let thanhCong: Bool
        let tieuDe: String
        let noiDung: String
    }

    private var ten: String { taiKhoan.tenHienThiHoacDangNhap }

    /// Lỗi hiện dưới ô nhập: luật mật khẩu trước, rồi mới tới 2 ô chưa khớp (chỉ khi đã gõ ô nhập lại).
    private var loiHienThi: String? {
        if !matKhau.isEmpty, let loi = KiemTraMatKhau.loi(matKhau, tenDangNhap: taiKhoan.tenDangNhap) {
            return loi
        }
        if !nhapLai.isEmpty && nhapLai != matKhau { return "Hai ô chưa giống nhau." }
        return nil
    }

    private var doiDuoc: Bool {
        !matKhau.isEmpty && nhapLai == matKhau && loiHienThi == nil && !dangDoi
    }

    /// Hậu quả của việc đổi — hiện dưới nút và trong hộp xác nhận.
    private var ghiChu: String {
        var s = doiChinhMinh
            ? "Máy này tự đăng nhập lại bằng mật khẩu mới. Máy khác đang dùng \(ten) (máy quầy, điện thoại khác…) bị đăng xuất ngay, phải đăng nhập lại."
            : "Mọi máy đang dùng \(ten) bị đăng xuất ngay, phải đăng nhập lại bằng mật khẩu mới."
        if taiKhoan.vaiTro?.lowercased() == "shipper" {
            s += " Máy shipper phải cài APK mới (có ô nhập mật khẩu) TRƯỚC — bản cũ ghi sẵn mật khẩu cũ, đổi xong là không vào được."
        }
        return s
    }

    var body: some View {
        List {
            Section {
                oNhap("Mật khẩu mới", $matKhau)
                oNhap("Nhập lại mật khẩu mới", $nhapLai)
                Toggle("Hiện mật khẩu", isOn: $hienMatKhau)
            } header: {
                Text("Mật khẩu mới cho \(taiKhoan.tenDangNhap)")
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
        .navigationTitle("Đổi mật khẩu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .popupHost { host in
            host
                .confirmationDialog("Đổi mật khẩu \(ten)?", isPresented: $hoiXacNhan, titleVisibility: .visible) {
                    Button("Đổi mật khẩu", role: .destructive) { Task { await doi() } }
                    Button("Huỷ", role: .cancel) {}
                } message: {
                    Text(ghiChu)
                }
                .alert(ketQua?.tieuDe ?? "", isPresented: Binding(get: { ketQua != nil }, set: { if !$0 { ketQua = nil } })) {
                    Button("OK") {
                        let xong = ketQua?.thanhCong == true
                        ketQua = nil
                        if xong {
                            dismiss()
                            Task { await onDoiXong() }
                        }
                    }
                } message: {
                    Text(ketQua?.noiDung ?? "")
                }
        }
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

    private func doi() async {
        guard doiDuoc else { return }
        let moi = matKhau
        dangDoi = true
        defer { dangDoi = false }

        let kq = await APIClient.shared.doiMatKhau(taiKhoan, matKhauMoi: moi)
        guard kq.success else {
            ketQua = KetQua(thanhCong: false, tieuDe: "Chưa đổi được", noiDung: kq.message ?? "Thử lại sau.")
            return
        }
        // Lưu TRƯỚC khi đăng nhập lại: phiên cũ đã bị thu hồi, request nào lỡ chạy trước sẽ đưa app về màn đăng nhập —
        // màn đó tự đăng nhập bằng mật khẩu lưu ở đây.
        MatKhauDaLuu.luu(moi, cho: taiKhoan.tenDangNhap)
        matKhau = ""
        nhapLai = ""

        if !doiChinhMinh {
            ketQua = KetQua(thanhCong: true, tieuDe: "Đã đổi mật khẩu \(ten)",
                            noiDung: "Mọi máy đang dùng \(ten) đã bị đăng xuất, đăng nhập lại bằng mật khẩu mới. Máy này đã nhớ mật khẩu mới.")
        } else if await dangNhapLai(taiKhoan.tenDangNhap, moi) {
            ketQua = KetQua(thanhCong: true, tieuDe: "Đã đổi mật khẩu \(ten)",
                            noiDung: "Máy này đã đăng nhập lại bằng mật khẩu mới. Máy khác đang dùng \(ten) phải đăng nhập lại.")
        } else {
            ketQua = KetQua(thanhCong: true, tieuDe: "Đã đổi mật khẩu \(ten)",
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
