import SwiftUI

/// Chọn loại đơn nào báo sang AppNhanVienIOS (app "Nhân Viên") — cả push lẫn chuông xem lại. AppQuanLy (app này) không bị
/// ảnh hưởng, vẫn nhận đủ. Bật/tắt là lưu luôn. Từ 30/12/2026 chỉnh RIÊNG từng nhân viên (chủ quán: "Hân và Nhã cũng cần cài
/// đặt riêng"): chọn tên ở trên; "Khác" = bộ chung cho tài khoản khác (chủ quán, người mới) và người chưa chỉnh riêng.
/// GET/PUT api/cau-hinh/thong-bao-nhan-vien[?taiKhoan=], GET …/tai-khoan.
struct CauHinhAppNhanVienView: View {
    @State private var config: CauHinhThongBaoNhanVienDto?
    @State private var hasLoaded = false
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var nhanVien: [TaiKhoanThongBaoNhanVienDto] = []
    /// Tên đăng nhập đang chỉnh; nil = "Khác" (bộ chung).
    @State private var dangChon: String?
    @State private var lanTai = 0
    /// Đang tải bộ của người vừa chọn — khoá công tắc để không lưu nhầm bộ người trước sang người mới.
    @State private var dangTai = false

    private var tenDangChon: String {
        nhanVien.first { $0.tenDangNhap == dangChon }?.ten ?? "người này"
    }

    /// Khớp CauHinhThongBaoNhanVienDto.TatCaPhanLoai bên Backend (thứ tự hiện).
    private static let phanLoai: [(khoa: String, ten: String)] = [
        ("Ship", "Ship"),
        ("AppDatHang", "App Đenn"),
        ("App", "Đơn App"),
        ("Mh", "Mua hộ"),
        ("Mv", "Mua về"),
        ("TaiCho", "Tại chỗ"),
        ("Khac", "Khác"),
    ]

    var body: some View {
        Group {
            if !hasLoaded {
                fullScreenLoading()
            } else if config != nil {
                form
            } else {
                VStack(spacing: 12) {
                    Text("Không tải được cấu hình").font(.headline)
                    Button("Thử lại") {
                        Task {
                            hasLoaded = false
                            await loadLanDau()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brandPrimary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Cấu hình App nhân viên")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if saving {
                ToolbarItem(placement: .navigationBarTrailing) { ProgressView().tint(.white) }
            }
        }
        .task { await loadLanDau() }
    }

    private var form: some View {
        Form {
            if !nhanVien.isEmpty {
                Section {
                    Picker("Người", selection: chonBinding) {
                        ForEach(nhanVien, id: \.tenDangNhap) { nv in
                            Text(nv.ten).tag(Optional(nv.tenDangNhap))
                        }
                        Text("Khác").tag(String?.none)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(chuThich)
                }
            }

            Section {
                ForEach(Self.phanLoai, id: \.khoa) { item in
                    Toggle(isOn: phanLoaiBinding(item.khoa)) {
                        IconLabel(item.ten, AppIcon.phanLoai(item.khoa))
                    }
                }
            } header: {
                Text("Loại đơn")
            } footer: {
                Text("Tắt loại nào thì App nhân viên không nhận push/chuông loại đó.")
            }
            .disabled(dangTai)

            Section {
                Toggle(isOn: boolBinding(\.tao)) { IconLabel("Đơn mới", "plus.circle") }
                Toggle(isOn: boolBinding(\.sua)) { IconLabel("Sửa đơn", AppIcon.sua) }
                Toggle(isOn: boolBinding(\.xoa)) { IconLabel("Xoá đơn", AppIcon.xoa) }
            } header: {
                Text("Báo khi")
            } footer: {
                Text(dangChon == nil ? "App quản lý (app này) vẫn nhận đủ." : "Áp cho mọi máy \(tenDangChon) đăng nhập; app quản lý vẫn nhận đủ.")
            }
            .disabled(dangTai)

            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundColor(.red)
                }
            }
        }
        .tint(.brandPrimary)
    }

    private func phanLoaiBinding(_ khoa: String) -> Binding<Bool> {
        Binding(
            get: { config?.phanLoai.contains(khoa) ?? false },
            set: { bat in
                guard var cfg = config else { return }
                cfg.phanLoai.removeAll { $0 == khoa }
                if bat { cfg.phanLoai.append(khoa) }
                apply(cfg)
            }
        )
    }

    private func boolBinding(_ path: WritableKeyPath<CauHinhThongBaoNhanVienDto, Bool>) -> Binding<Bool> {
        Binding(
            get: { config?[keyPath: path] ?? false },
            set: { value in
                guard var cfg = config else { return }
                cfg[keyPath: path] = value
                apply(cfg)
            }
        )
    }

    private var chuThich: String {
        guard dangChon != nil else {
            return "Khác: tài khoản không có tên ở trên (chủ quán, người mới) và người chưa chỉnh riêng."
        }
        return config?.rieng == true
            ? "Đang chỉnh riêng cho \(tenDangChon)."
            : "\(tenDangChon) chưa chỉnh riêng — đang theo mục Khác. Bật/tắt dưới đây là tách riêng cho \(tenDangChon)."
    }

    private var chonBinding: Binding<String?> {
        Binding(
            get: { dangChon },
            set: { moi in
                guard moi != dangChon else { return }
                dangChon = moi
                Task { await load() }
            }
        )
    }

    /// Đổi ngay trên màn rồi lưu; lưu lỗi thì trả lại trạng thái cũ để màn không nói dối.
    private func apply(_ moi: CauHinhThongBaoNhanVienDto) {
        let cu = config
        let taiKhoan = dangChon
        let lan = lanTai
        config = moi
        Task {
            saving = true
            errorMessage = nil
            let result = await APIClient.shared.saveCauHinhThongBaoNhanVien(moi, taiKhoan: taiKhoan)
            saving = false
            guard lan == lanTai else { return } // đã chuyển sang người khác trong lúc lưu
            if result.success {
                if taiKhoan != nil { config?.rieng = true }
            } else {
                config = cu
                errorMessage = result.message ?? "Không lưu được, thử lại."
            }
        }
    }

    private func loadLanDau() async {
        if let ds = await APIClient.shared.getTaiKhoanThongBaoNhanVien() {
            nhanVien = ds
            if dangChon == nil { dangChon = ds.first?.tenDangNhap }
        }
        await load()
    }

    private func load() async {
        lanTai += 1
        let lan = lanTai
        errorMessage = nil
        dangTai = true
        let moi = await APIClient.shared.getCauHinhThongBaoNhanVien(taiKhoan: dangChon)
        guard lan == lanTai else { return }
        config = moi
        dangTai = false
        hasLoaded = true
    }
}
