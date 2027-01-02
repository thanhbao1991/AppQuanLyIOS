import SwiftUI

// Nạp Xu qua nhân viên khi SePay dừng (26/12/2026). Máy chủ tự bật khi SePay ngắt kết nối / đối soát hỏng, chủ quán bật tay
// được. Lúc bật: Khách hàng › "..." có mục "Nạp Xu"; tiền mặt cộng ngay, chuyển khoản chờ chủ quán duyệt ở Cần xử lý
// (NapXuDuyetList). App khách lúc này tự hiện câu tạm ngưng (backend trả).

struct NapXuNhanVienTrangThaiDto: Decodable {
    let dangBat: Bool
    let tuDong: Bool
    let batTay: Bool
    let lyDo: String?
}

struct NapXuGoiDto: Decodable, Hashable {
    let soTien: Double
    let phanTramTang: Int
    let soXuTang: Double
    let tongXuNhan: Double
}

struct NapXuNhanVienGoiDto: Decodable {
    let dangBat: Bool
    let lanDau: Bool
    let tenKhach: String
    let soDu: Double
    let goi: [NapXuGoiDto]
}

struct NapXuNhanVienKetQuaDto: Decodable {
    let id: String
    let trangThai: String
    let tenKhach: String
    let soTien: Double
    let thongBao: String
}

struct NapXuChoDuyetDto: Decodable, Identifiable {
    let id: String
    let khachHangId: String
    let tenKhach: String
    let soDienThoai: String?
    let soTien: Double
    let taoBoiTen: String
    let taoLuc: String
}

extension APIClient {
    func getNapXuTrangThai() async -> NapXuNhanVienTrangThaiDto? {
        await layData("/api/nap-xu-nhan-vien/trang-thai")
    }

    func getNapXuGoi(khachHangId: String) async -> NapXuNhanVienGoiDto? {
        await layData("/api/nap-xu-nhan-vien/goi/\(khachHangId)")
    }

    /// (kết quả, câu lỗi) — lỗi lấy nguyên message máy chủ (vd SePay đã chạy lại, số tiền không phải gói).
    func napXuNhanVien(khachHangId: String, soTien: Double, hinhThuc: String) async -> (NapXuNhanVienKetQuaDto?, String?) {
        struct Body: Encodable { let khachHangId: String; let soTien: Double; let hinhThuc: String }
        return await guiData("/api/nap-xu-nhan-vien", method: "POST",
                             body: Body(khachHangId: khachHangId, soTien: soTien, hinhThuc: hinhThuc))
    }

    func getNapXuChoDuyet() async -> [NapXuChoDuyetDto]? {
        await layData("/api/nap-xu-duyet")
    }

    func duyetNapXu(id: String, dongY: Bool) async -> (NapXuNhanVienKetQuaDto?, String?) {
        struct Body: Encodable { let dongY: Bool }
        return await guiData("/api/nap-xu-duyet/\(id)", method: "POST", body: Body(dongY: dongY))
    }

    func batTayNapXu(_ bat: Bool) async -> (NapXuNhanVienTrangThaiDto?, String?) {
        struct Body: Encodable { let bat: Bool }
        return await guiData("/api/nap-xu-duyet/bat-tay", method: "PUT", body: Body(bat: bat))
    }
}

private func tien(_ v: Double) -> String { HoaDonFormatting.money(v) }

/// Màn nạp của nhân viên: chọn gói + tiền mặt / chuyển khoản → xác nhận.
struct NapXuNhanVienSheet: View {
    let khachHangId: String
    let tenKhach: String
    var onXong: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var thongTin: NapXuNhanVienGoiDto?
    @State private var daTai = false
    @State private var goiChon: NapXuGoiDto?
    @State private var hinhThuc = "TienMat"
    @State private var hoiXacNhan = false
    @State private var dangGui = false
    @State private var loi: String?
    @State private var ketQua: NapXuNhanVienKetQuaDto?

    var body: some View {
        NavigationStack {
            List {
                if let kq = ketQua {
                    Section {
                        Label(kq.thongBao, systemImage: kq.trangThai == "ChoDuyet" ? "hourglass" : "checkmark.circle.fill")
                            .foregroundColor(kq.trangThai == "ChoDuyet" ? .orange : .green)
                    }
                } else if let tt = thongTin {
                    Section {
                        HStack {
                            Text(tt.tenKhach).font(.headline)
                            Spacer()
                            Text("Số dư \(tien(tt.soDu))").font(.subheadline).foregroundColor(.textMuted)
                        }
                        if tt.lanDau {
                            Text("Khách nạp lần đầu: tặng x2.").font(.caption).foregroundColor(.brandPrimary)
                        }
                        if !tt.dangBat {
                            Text("SePay đã chạy lại — khách tự nạp trong app, không nạp qua nhân viên được.")
                                .font(.caption).foregroundColor(.dangerColor)
                        }
                    }
                    Section("Khách trả bằng") {
                        Picker("Hình thức", selection: $hinhThuc) {
                            Text("Tiền mặt").tag("TienMat")
                            Text("Chuyển khoản").tag("ChuyenKhoan")
                        }
                        .pickerStyle(.segmented)
                        Text(hinhThuc == "TienMat"
                             ? "Nhận tiền mặt rồi mới bấm nạp — Xu vào ví khách ngay."
                             : "Chủ quán xem app ngân hàng thấy tiền về rồi duyệt, Xu mới vào ví khách.")
                            .font(.caption).foregroundColor(.textMuted)
                    }
                    Section("Gói nạp") {
                        ForEach(tt.goi, id: \.self) { g in
                            Button { goiChon = g } label: {
                                HStack {
                                    Image(systemName: goiChon == g ? "largecircle.fill.circle" : "circle")
                                        .foregroundColor(.brandPrimary)
                                    Text(tien(g.soTien)).font(.body.weight(.semibold)).foregroundColor(.primary)
                                    Spacer()
                                    Text("nhận \(tien(g.tongXuNhan)) Xu").font(.subheadline).foregroundColor(.textMuted)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if let loi { Section { Text(loi).foregroundColor(.dangerColor).font(.subheadline) } }
                } else if daTai {
                    Text("Chưa tải được, đóng lại mở lại thử.").foregroundColor(.textMuted)
                } else {
                    ProgressView()
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Nạp Xu — \(tenKhach)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ketQua == nil ? "Đóng" : "Xong") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if ketQua == nil {
                        Button("Nạp") { hoiXacNhan = true }
                            .disabled(goiChon == nil || dangGui || thongTin?.dangBat != true)
                    }
                }
            }
            .confirmationDialog(cauXacNhan, isPresented: $hoiXacNhan, titleVisibility: .visible) {
                Button(hinhThuc == "TienMat" ? "Đã nhận tiền mặt, nạp" : "Gửi chủ quán duyệt") { Task { await nap() } }
                Button("Thôi", role: .cancel) {}
            }
            .task {
                thongTin = await APIClient.shared.getNapXuGoi(khachHangId: khachHangId)
                daTai = true
            }
        }
    }

    private var cauXacNhan: String {
        guard let g = goiChon else { return "" }
        return "Nạp \(tien(g.soTien)) (\(hinhThuc == "TienMat" ? "tiền mặt" : "chuyển khoản")) cho \(thongTin?.tenKhach ?? tenKhach)?"
    }

    private func nap() async {
        guard let g = goiChon else { return }
        dangGui = true
        let (kq, l) = await APIClient.shared.napXuNhanVien(khachHangId: khachHangId, soTien: g.soTien, hinhThuc: hinhThuc)
        dangGui = false
        if let kq {
            ketQua = kq
            loi = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onXong()
        } else {
            loi = l ?? "Chưa nạp được, thử lại."
        }
    }
}

/// Cần xử lý › "Duyệt nạp Xu chuyển khoản" (chỉ chủ quán): mỗi yêu cầu 2 nút.
struct NapXuDuyetList: View {
    var onXong: () -> Void
    @State private var ds: [NapXuChoDuyetDto]?
    @State private var dangLuu: Set<String> = []
    @State private var loi: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let ds {
                if ds.isEmpty { Text("Đã duyệt hết.").font(.caption).foregroundColor(.textMuted) }
                ForEach(ds) { y in
                    dong(y)
                    Divider()
                }
            } else if loi == nil {
                ProgressView().padding(.vertical, 6)
            }
            if let loi { Text(loi).font(.caption).foregroundColor(.dangerColor).padding(.vertical, 6) }
        }
        .task {
            ds = await APIClient.shared.getNapXuChoDuyet()
            loi = ds == nil ? "Chưa tải được, đóng lại rồi mở ra thử lại." : nil
        }
    }

    private func dong(_ y: NapXuChoDuyetDto) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(y.tenKhach)\(y.soDienThoai.map { " · \($0)" } ?? "") — \(tien(y.soTien))")
                .font(.subheadline.weight(.medium))
            Text("\(y.taoBoiTen) nhập lúc \(HoaDonFormatting.congNoTime(y.taoLuc))").font(.caption).foregroundColor(.textMuted)
            HStack(spacing: 8) {
                Button("Đã nhận tiền") { Task { await quyet(y, dongY: true) } }
                    .buttonStyle(.borderedProminent)
                Button("Không thấy tiền") { Task { await quyet(y, dongY: false) } }
                    .buttonStyle(.bordered)
            }
            .controlSize(.small)
            .lineLimit(1)
            .disabled(dangLuu.contains(y.id))
        }
        .padding(.vertical, 6)
    }

    private func quyet(_ y: NapXuChoDuyetDto, dongY: Bool) async {
        dangLuu.insert(y.id)
        let (kq, l) = await APIClient.shared.duyetNapXu(id: y.id, dongY: dongY)
        dangLuu.remove(y.id)
        guard kq != nil else { loi = l ?? "Chưa lưu được, thử lại."; return }
        loi = nil
        ds?.removeAll { $0.id == y.id }
        onXong()
    }
}

/// Trạng thái chế độ nạp qua nhân viên. Menu › Khách hàng: chủ quán bật/tắt tay; Trợ lý ảo (chiXem): chỉ báo Đang mở/Tắt.
struct NapXuCheDoRow: View {
    var chiXem = false
    @State private var tt: NapXuNhanVienTrangThaiDto?
    @State private var dangLuu = false
    @State private var loi: String?
    private var laAdmin: Bool { Prefs.lastTaiKhoan.lowercased() == "admin" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Image(systemName: "person.badge.plus")
                    .font(.body.weight(.semibold)).foregroundColor(.brandPrimary).frame(width: 24)
                Text("Nạp Xu qua nhân viên").font(.body.weight(.medium))
                Spacer()
                if let tt {
                    if laAdmin && !chiXem {
                        Toggle("", isOn: Binding(get: { tt.batTay }, set: { v in Task { await batTay(v) } }))
                            .labelsHidden().disabled(dangLuu)
                    } else {
                        Text(tt.dangBat ? "Đang mở" : "Tắt").foregroundColor(tt.dangBat ? .orange : .textMuted)
                    }
                } else {
                    ProgressView()
                }
            }
            if let tt {
                Text(moTa(tt)).font(.caption).foregroundColor(tt.dangBat ? .orange : .textMuted)
            }
            if let loi { Text(loi).font(.caption).foregroundColor(.dangerColor) }
        }
        .padding(.vertical, 4)
        .task { tt = await APIClient.shared.getNapXuTrangThai() }
    }

    private func moTa(_ t: NapXuNhanVienTrangThaiDto) -> String {
        if t.tuDong { return "Tự mở vì: \(t.lyDo ?? "SePay dừng"). SePay chạy lại thì tự tắt." }
        if t.batTay { return "Chủ quán đang bật tay — nhớ tắt khi SePay chạy lại." }
        return "Chỉ mở khi SePay dừng. App khách lúc mở hiện \"nạp tại quán\"."
    }

    private func batTay(_ bat: Bool) async {
        dangLuu = true
        let (kq, l) = await APIClient.shared.batTayNapXu(bat)
        dangLuu = false
        if let kq { tt = kq; loi = nil } else { loi = l ?? "Chưa lưu được." }
    }
}
