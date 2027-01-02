import SwiftUI

/// Quản trị voucher app khách (AppDatHangIOS) — GET/POST/PUT/DELETE /api/Voucher. Áp dụng thật (kiểm
/// tra điều kiện, trừ giá trị đơn) nằm bên Backend (DatHangService), màn này chỉ tạo/sửa/bật-tắt.
/// Khớp VoucherMucDich bên Backend. Thứ tự = thứ tự nhóm hiển thị.
enum VoucherPhanLoai {
    static let tatCa: [(String, String)] = [
        ("ChaoMung", "Chào mừng"),
        ("TinhNang", "Tính năng"),
        ("GiamTheoDon", "Giảm theo đơn"),
        ("KhungGio", "Khung giờ"),
        ("MonMoi", "Món mới"),
        ("SinhNhat", "Sinh nhật"),
        ("LeTet", "Lễ tết"),
    ]
}

struct VoucherListView: View {
    @State private var items: [VoucherDto] = []
    @State private var hasLoaded = false
    @State private var showAdd = false
    @State private var editing: VoucherDto?
    @State private var deleting: VoucherDto?
    @State private var loadFailed = false
    @State private var actionError: String?
    @State private var showSapXep = false

    var body: some View {
        Group {
            if !hasLoaded {
                fullScreenLoading()
            } else {
                List {
                    if loadFailed {
                        ThongKeLoadErrorBanner(text: "Chưa tải được danh sách voucher") { Task { await load() } }
                            .listRowSeparator(.hidden)
                    }
                    NavigationLink { VoucherDangGiuView() } label: {
                        IconLabel("Khách đang giữ voucher", "person.2")
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    if items.isEmpty && loadFailed {
                        EmptyView()
                    } else if items.isEmpty {
                        Text("Chưa có voucher nào")
                            .foregroundColor(.textMuted)
                            .frame(maxWidth: .infinity)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(nhomVoucher, id: \.key) { nhom in
                            Section {
                                ForEach(nhom.items) { item in
                                    VoucherRowView(item: item) {
                                        Task { await toggle(item) }
                                    } onEdit: {
                                        editing = item
                                    } onDelete: {
                                        deleting = item
                                    }
                                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                }
                            } header: {
                                Text("\(nhom.nhan) (\(nhom.items.count))")
                                    .font(.subheadline).fontWeight(.bold)
                                    .foregroundColor(.brandPrimary)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.appNen)
                .softScrollEdgeTop()
                .refreshable { await load() }
            }
        }
        .navigationTitle("Voucher")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showSapXep = true } label: { Image(systemName: "arrow.up.arrow.down") }
                    .disabled(items.isEmpty)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showSapXep) {
            VoucherSapXepSheet(items: items) { await load() }
        }
        .task { await load() }
        .confirmDelete($deleting, name: { $0.ten }, perform: { await APIClient.shared.deleteVoucher(id: $0.id) }, onDone: load)
        .actionErrorAlert($actionError)
        .sheet(isPresented: $showAdd) {
            VoucherEditSheet(existing: nil) { await load() }
        }
        .sheet(item: $editing) { item in
            VoucherEditSheet(existing: item) { await load() }
        }
    }

    /// Nhóm theo phân loại (VoucherPhanLoai.tatCa thứ tự cố định), voucher chưa gắn nhãn xuống cuối.
    /// Trong mỗi nhóm giữ nguyên thứ tự server trả (số thứ tự → ngày tạo).
    private var nhomVoucher: [(key: String, nhan: String, items: [VoucherDto])] {
        var kq: [(key: String, nhan: String, items: [VoucherDto])] = []
        for (value, nhan) in VoucherPhanLoai.tatCa {
            let ds = items.filter { ($0.mucDich ?? "") == value }
            if !ds.isEmpty { kq.append((value, nhan, ds)) }
        }
        let biet = Set(VoucherPhanLoai.tatCa.map(\.0))
        let khac = items.filter { !biet.contains($0.mucDich ?? "") }
        if !khac.isEmpty { kq.append(("", "Chưa phân loại", khac)) }
        return kq
    }

    private func load() async {
        let fresh = await APIClient.shared.getVoucherListOrNil()
        if let fresh { items = fresh }
        loadFailed = fresh == nil
        hasLoaded = true
    }

    private func toggle(_ item: VoucherDto) async {
        let result = await APIClient.shared.updateVoucher(id: item.id, VoucherRequest(
            ma: item.ma, ten: item.ten, moTa: item.moTa, soTienGiam: item.soTienGiam,
            loaiGiam: item.loaiGiam, phanTramGiam: item.phanTramGiam, giamToiDa: item.giamToiDa,
            donToiThieu: item.donToiThieu,
            dieuKien: item.dieuKien, soDonApDung: item.soDonApDung,
            gioBatDau: item.gioBatDau, gioKetThuc: item.gioKetThuc, thuTrongTuan: item.thuTrongTuan,
            soLuongToiThieu: item.soLuongToiThieu,
            yeuCauSizeL: item.yeuCauSizeL,
            mucDich: item.mucDich,
            hangToiThieu: item.hangToiThieu, dangHoatDong: !item.dangHoatDong,
            ngayBatDau: item.ngayBatDau, ngayKetThuc: item.ngayKetThuc,
            soNgayHienTruoc: item.soNgayHienTruoc, lapLaiHangNam: item.lapLaiHangNam,
            thuTu: item.thuTu))
        if !result.success { actionError = result.message ?? "Chưa bật/tắt được voucher." }
        await load()
    }

}

/// Kéo-thả sắp xếp voucher (chủ quán 2026-11-17) — thứ tự lưu ở đây (ThuTu 1..N) cũng là thứ tự hiện ở app khách (sheet
/// "Chọn voucher", tab Voucher). Danh sách phẳng, không chia nhóm phân loại, để thấy đúng thứ tự khách thấy.
private struct VoucherSapXepSheet: View {
    let onSaved: () async -> Void
    @State private var ds: [VoucherDto]
    @State private var daDoi = false
    @State private var dangLuu = false
    @State private var loi: String?
    @Environment(\.dismiss) private var dismiss

    init(items: [VoucherDto], onSaved: @escaping () async -> Void) {
        self.onSaved = onSaved
        _ds = State(initialValue: items)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(ds.enumerated()), id: \.element.id) { i, v in
                        HStack(spacing: 12) {
                            Text("\(i + 1)")
                                .font(.subheadline.monospacedDigit()).fontWeight(.semibold)
                                .foregroundColor(.textMuted)
                                .frame(minWidth: 24, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(v.ten).font(.subheadline).fontWeight(.semibold)
                                    .foregroundColor(v.dangHoatDong ? .primary : .textMuted)
                                Text(v.dangHoatDong ? "Mã \(v.ma)" : "Mã \(v.ma) · Đã tắt")
                                    .font(.caption).foregroundColor(.textMuted)
                            }
                        }
                    }
                    .onMove { tu, den in
                        ds.move(fromOffsets: tu, toOffset: den)
                        daDoi = true
                    }
                } footer: {
                    Text("Kéo ≡ để đổi thứ tự (cũng là thứ tự ở app khách).")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Sắp xếp voucher")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if dangLuu {
                        ProgressView()
                    } else {
                        Button("Lưu") { Task { await luu() } }
                            .fontWeight(.semibold)
                            .disabled(!daDoi)
                    }
                }
            }
            .actionErrorAlert($loi)
        }
        .interactiveDismissDisabled(daDoi)
    }

    private func luu() async {
        dangLuu = true
        let kq = await APIClient.shared.sapXepVoucher(ids: ds.map(\.id))
        dangLuu = false
        guard kq.success else { loi = kq.message ?? "Chưa lưu được thứ tự."; return }
        await onSaved()
        dismiss()
    }
}

private struct VoucherRowView: View {
    let item: VoucherDto
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.ten)
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundColor(.primary)
                    if let stt = item.thuTu {
                        Text("#\(stt)").font(.caption2).fontWeight(.semibold).foregroundColor(.textMuted)
                    }
                    Spacer()
                    Text(item.dangHoatDong ? "Đang hoạt động" : "Đã tắt")
                        .font(.caption2).fontWeight(.semibold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(item.dangHoatDong ? Color.successColor : Color.textMuted)
                        .clipShape(Capsule())
                }
                HStack {
                    Text("Mã \(item.ma)").font(.caption).foregroundColor(.textMuted)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(item.nhanGiam ?? nhanUuDai(item)).font(.caption).fontWeight(.bold).foregroundColor(.dangerColor)
                        if let giamToiDa = item.giamToiDa, giamToiDa > 0 {
                            Text("Tối đa \(Int(giamToiDa).formatted())đ").font(.caption2).foregroundColor(.textMuted)
                        }
                    }
                }
                if let moTa = item.moTa, !moTa.isEmpty {
                    Text(moTa).font(.caption).foregroundColor(.textMuted).lineLimit(2)
                }
                Text(item.giaiThichDieuKien ?? "Điều kiện: \(item.dieuKien)").font(.caption2).foregroundColor(.brandPrimary)
                if let hangToiThieu = item.hangToiThieu, !hangToiThieu.isEmpty {
                    Text("Chỉ hạng \(hangToiThieu) trở lên").font(.caption2).foregroundColor(.dangerColor)
                }
                if let ngayHieuLuc = nhanNgayHieuLuc(item) {
                    Label(ngayHieuLuc, systemImage: "calendar").font(.caption2).foregroundColor(.dangerColor)
                }
                if item.yeuCauSizeL {
                    Text("Chỉ áp dụng khi đơn có Size L").font(.caption2).foregroundColor(.dangerColor)
                }
                if let canhBao = item.canhBaoSoLan {
                    Text(canhBao).font(.caption2).fontWeight(.semibold)
                        .foregroundColor(canhBao.contains("KHÔNG GIỚI HẠN") ? .dangerColor : .textMuted)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // 09/11/2026: thẻ trắng bo 18 có bóng (style app khách).
            .background(TheNen(phu: Color.brandPrimary.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(action: onDelete) {
                Label("Xoá", systemImage: "trash")
            }
            .tint(.dangerColor)
            Button(action: onToggle) {
                Label(item.dangHoatDong ? "Tắt" : "Bật", systemImage: item.dangHoatDong ? "pause.circle" : "play.circle")
            }
            .tint(.brandPrimary)
        }
    }

    // Mô tả điều kiện + cảnh báo số lần dùng lại KHÔNG còn hardcode switch ở đây (bỏ 2026-09-28) — cả
    // 2 giờ do Backend tính sẵn và trả về qua VoucherDto.giaiThichDieuKien/canhBaoSoLan (xem
    // VoucherService.GiaiThichDieuKienChoStaff/CanhBaoSoLanChoStaff), tránh lặp lại đúng bug từng xảy
    // ra: bản Swift cũ tự ghi tay các mô tả này, lệch khỏi logic thật ở Backend sau khi DonToiThieu/
    // DonThuN/ToppingMienPhi đổi hành vi mà quên sửa theo ở đây.

    // Hiển thị khoảng ngày hiệu lực (nil nếu không giới hạn) — dùng dd/MM cho lặp hằng năm vì năm vô
    // nghĩa, yyyy-MM-dd cho khoảng tuyệt đối.
    private func nhanNgayHieuLuc(_ item: VoucherDto) -> String? {
        guard let batDau = item.ngayBatDau, let date = DateNavFormat.queryDate.date(from: batDau) else { return nil }
        let formatter = item.lapLaiHangNam ? DateNavFormat.dayTitle : DateNavFormat.queryDate
        var text = "Từ \(formatter.string(from: date))"
        if let ketThucStr = item.ngayKetThuc, let ketThuc = DateNavFormat.queryDate.date(from: ketThucStr) {
            text += " đến \(formatter.string(from: ketThuc))"
        }
        if item.lapLaiHangNam { text += " (lặp hằng năm)" }
        return text
    }

    /// Chỉ dùng khi máy chủ chưa gửi nhanGiam (bản Backend cũ).
    private func nhanUuDai(_ item: VoucherDto) -> String {
        if item.loaiGiam == "PhanTram" {
            return "-\(Int(item.phanTramGiam ?? 0))%"
        }
        return "-\(Int(item.soTienGiam).formatted())đ"
    }
}

private struct VoucherEditSheet: View {
    let existing: VoucherDto?
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var ma: String
    @State private var ten: String
    @State private var moTa: String
    @State private var soTienGiam: Double
    @State private var loaiGiam: String
    @State private var phanTramGiam: Double
    @State private var giamToiDa: Double
    @State private var donToiThieu: Double
    @State private var dieuKien: String
    @State private var soDonApDung: Int
    @State private var gioBatDau: Int
    @State private var gioKetThuc: Int
    /// Rỗng = áp dụng MỌI thứ trong tuần. Khớp Voucher.ThuTrongTuan ("1,3,5" = T2/T4/T6).
    @State private var thuChon: Set<Int>
    @State private var showGioThapDiem = false
    /// Chỉ có ý nghĩa khi dieuKien == "SoLuongToiThieu".
    @State private var soLuongToiThieu: Int
    /// Điều kiện PHỤ, áp được cho bất kỳ dieuKien nào (KhungGioThapDiem/DonThuN/DonDauTien...).
    @State private var yeuCauSizeL: Bool
    @State private var hangToiThieu: String
    @State private var mucDich: String
    @State private var dangHoatDong: Bool
    /// Voucher lễ tết: giới hạn theo khoảng ngày — false = không giới hạn (mặc định, khớp voucher
    /// thường xuyên như APPFIRST/HAPPYHOUR...).
    @State private var coNgayHieuLuc: Bool
    @State private var ngayBatDau: Date
    @State private var ngayKetThuc: Date
    /// true = chỉ ngày/tháng của ngayBatDau/ngayKetThuc có nghĩa, năm bị bỏ qua bên Backend — dùng cho
    /// lễ dương lịch cố định ngày (NOEL, TETDUONG...). Lễ âm lịch (TRUNGTHU, TETAL) phải để false, tự
    /// sửa tay ngày dương mỗi năm.
    @State private var lapLaiHangNam: Bool
    @State private var soNgayHienTruoc: Int
    @State private var thuTuText: String
    @State private var saving = false
    @State private var errorMessage: String?

    // Điều kiện NHÂN VIÊN TẠO ĐƯỢC (VoucherDieuKien bên Backend). Voucher máy chủ tự phát — LiXiTet, RotChuanTuan,
    // ThuongThang, TopThang, MoiBan, DiemDanh7Ngay — cố ý KHÔNG có ở đây: sửa voucher đó thì form hiện câu mô tả máy chủ
    // gửi (giaiThichDieuKien) thay cho Picker (28/12/2026: trước Picker hiện trống vì không có dòng khớp).
    private let dieuKienOptions = [
        ("DonDauTien", "Đơn app đầu tiên"),
        ("SinhNhat", "Sinh nhật (1 lần/năm)"),
        ("DonToiThieu", "Đơn tối thiểu (dùng lại sau 30 ngày)"),
        ("KhongDieuKien", "Không điều kiện (dịp/lễ — tự bật tắt)"),
        ("DonThuN", "Ưu đãi cho khách quen (1 lần/tài khoản)"),
        ("QuayLai", "Khách lâu không mua quay lại (không dùng liên tiếp)"),
        ("KhungGioThapDiem", "Khung giờ thấp điểm"),
        ("SoLuongToiThieu", "Số lượng ly tối thiểu (1 lần/tài khoản)"),
        ("UpsizeL", "Size L miễn phí (dùng lại sau 30 ngày)"),
        ("UpsizeXL", "Size XL miễn phí (dùng lại sau 30 ngày)"),
        ("ToppingMienPhi", "Topping miễn phí (1 lần/tài khoản)"),
        ("MonMoiTraiNghiem", "Thử món mới (dùng lại sau 30 ngày)"),
        ("DatLai", "Dùng thử Đặt lại (1 lần/tài khoản)"),
        ("LenHangBac", "Lên hạng Bạc"),
        ("LenHangVang", "Lên hạng Vàng"),
        ("LenHangKimCuong", "Lên hạng Kim Cương"),
    ]
    // Khớp VoucherLoaiGiam bên Backend.
    private let loaiGiamOptions = [
        ("SoTien", "Giảm số tiền cố định"),
        ("PhanTram", "Giảm theo %"),
    ]
    // "" = không giới hạn hạng. Khớp HangKhachHang bên Backend (Kim Cương cao nhất).
    private let hangOptions = [
        ("", "Không giới hạn hạng"),
        ("Bạc", "Bạc trở lên"),
        ("Vàng", "Vàng trở lên"),
        ("Kim Cương", "Chỉ Kim Cương"),
    ]
    private let mucDichOptions = [("", "Chưa phân loại")] + VoucherPhanLoai.tatCa

    /// Voucher máy chủ tự phát (điều kiện không có trong danh sách chọn): không đổi điều kiện, hạng, Size L ở đây.
    private var dieuKienMayChu: Bool { !dieuKienOptions.contains { $0.0 == dieuKien } }
    /// Mức giảm do máy chủ quyết — tiền riêng từng khách hoặc giảm theo bậc giá trị đơn: form chỉ hiện, Lưu gửi lại NGUYÊN
    /// giá trị cũ (voucher tiền riêng lưu 0đ — trước nút Lưu bị khoá vì "số tiền phải > 0").
    private var khoaMucGiam: Bool { existing?.soTienTheoKhach == true || !(existing?.bacGiam ?? []).isEmpty }
    /// Có ngưỡng giá trị đơn (Backend VoucherDieuKien.CoDonToiThieu): "Đơn tối thiểu" và Voucher Tết một mức.
    private var coNguongDon: Bool { dieuKien == "DonToiThieu" || dieuKien == "LiXiTet" }
    private var moTaDieuKienMayChu: String {
        let s = existing?.giaiThichDieuKien ?? dieuKien
        return s.hasPrefix("Điều kiện: ") ? String(s.dropFirst("Điều kiện: ".count)) : s
    }

    init(existing: VoucherDto?, onSaved: @escaping () async -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        _ma = State(initialValue: existing?.ma ?? "")
        _ten = State(initialValue: existing?.ten ?? "")
        _moTa = State(initialValue: existing?.moTa ?? "")
        _soTienGiam = State(initialValue: existing?.soTienGiam ?? 5000)
        _loaiGiam = State(initialValue: existing?.loaiGiam ?? "SoTien")
        _phanTramGiam = State(initialValue: existing?.phanTramGiam ?? 10)
        _giamToiDa = State(initialValue: existing?.giamToiDa ?? 0)
        _donToiThieu = State(initialValue: existing?.donToiThieu ?? 100000)
        _dieuKien = State(initialValue: existing?.dieuKien ?? "DonDauTien")
        _soDonApDung = State(initialValue: existing?.soDonApDung ?? 2)
        _gioBatDau = State(initialValue: existing?.gioBatDau ?? 14)
        _gioKetThuc = State(initialValue: existing?.gioKetThuc ?? 16)
        _thuChon = State(initialValue: Set((existing?.thuTrongTuan ?? "").split(separator: ",").compactMap { Int($0) }))
        _soLuongToiThieu = State(initialValue: existing?.soLuongToiThieu ?? 2)
        _yeuCauSizeL = State(initialValue: existing?.yeuCauSizeL ?? false)
        _hangToiThieu = State(initialValue: existing?.hangToiThieu ?? "")
        _mucDich = State(initialValue: existing?.mucDich ?? "")
        _dangHoatDong = State(initialValue: existing?.dangHoatDong ?? true)
        let batDauParsed = existing?.ngayBatDau.flatMap { DateNavFormat.queryDate.date(from: $0) }
        let ketThucParsed = existing?.ngayKetThuc.flatMap { DateNavFormat.queryDate.date(from: $0) }
        _coNgayHieuLuc = State(initialValue: batDauParsed != nil)
        _ngayBatDau = State(initialValue: batDauParsed ?? Date())
        _ngayKetThuc = State(initialValue: ketThucParsed ?? Date())
        _lapLaiHangNam = State(initialValue: existing?.lapLaiHangNam ?? false)
        _soNgayHienTruoc = State(initialValue: existing?.soNgayHienTruoc ?? 3)
        _thuTuText = State(initialValue: existing?.thuTu.map(String.init) ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Mã voucher") {
                    TextField("Vd: APPFIRST", text: $ma)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                }
                Section("Tên hiển thị") {
                    TextField("Vd: Đơn App Đầu Tiên", text: $ten)
                }
                Section("Mô tả (không bắt buộc)") {
                    TextField("Hiện cho khách khi chọn voucher", text: $moTa, axis: .vertical)
                        .lineLimit(2...4)
                }
                if khoaMucGiam {
                    Section {
                        Text(existing?.nhanGiam ?? "Theo từng khách")
                            .fontWeight(.bold).foregroundColor(.dangerColor)
                        ForEach(existing?.bacGiam ?? [], id: \.self) { bac in
                            Text("Đơn từ \(Int(bac.donTu).formatted())đ giảm \(Int(bac.giam).formatted())đ")
                        }
                    } header: {
                        Text("Mức giảm")
                    } footer: {
                        Text((existing?.bacGiam ?? []).isEmpty
                             ? "Máy chủ gán mức giảm riêng cho từng khách lúc phát voucher — không sửa ở đây."
                             : "Các bậc giảm đặt trên máy chủ — không sửa ở đây.")
                    }
                } else {
                    Section("Loại giảm") {
                        Picker("Loại giảm", selection: $loaiGiam) {
                            ForEach(loaiGiamOptions, id: \.0) { value, label in
                                Text(label).tag(value)
                            }
                        }
                    }
                    if loaiGiam == "PhanTram" {
                        Section("Phần trăm giảm") {
                            HStack {
                                TextField("0", value: $phanTramGiam, format: .number)
                                    .keyboardType(.numberPad)
                                Text("%").foregroundColor(.textMuted)
                            }
                        }
                        Section("Trần giảm tối đa (0 = không giới hạn)") {
                            HStack {
                                TextField("0", value: $giamToiDa, format: .number)
                                    .keyboardType(.numberPad)
                                Text("đ").foregroundColor(.textMuted)
                            }
                        }
                    } else {
                        Section("Số tiền giảm") {
                            HStack {
                                TextField("0", value: $soTienGiam, format: .number)
                                    .keyboardType(.numberPad)
                                Text("đ").foregroundColor(.textMuted)
                            }
                        }
                    }
                }
                Section {
                    if dieuKienMayChu {
                        Text(moTaDieuKienMayChu)
                    } else {
                        Picker("Điều kiện", selection: $dieuKien) {
                            ForEach(dieuKienOptions, id: \.0) { value, label in
                                Text(label).tag(value)
                            }
                        }
                    }
                } header: {
                    Text("Điều kiện áp dụng")
                } footer: {
                    if dieuKienMayChu {
                        Text("Voucher do máy chủ tự phát — không đổi điều kiện ở đây.")
                    }
                }
                if coNguongDon && !khoaMucGiam {
                    Section("Ngưỡng giá trị đơn tối thiểu") {
                        HStack {
                            TextField("0", value: $donToiThieu, format: .number)
                                .keyboardType(.numberPad)
                            Text("đ").foregroundColor(.textMuted)
                        }
                    }
                }
                if dieuKien == "DonThuN" {
                    Section("Áp dụng đúng đơn thứ") {
                        HStack {
                            TextField("2", value: $soDonApDung, format: .number)
                                .keyboardType(.numberPad)
                            Text("của khách (N ≥ 2)").foregroundColor(.textMuted)
                        }
                    }
                }
                if dieuKien == "KhungGioThapDiem" {
                    Section("Khung giờ áp dụng") {
                        Stepper("Bắt đầu: \(gioBatDau)h", value: $gioBatDau, in: 0...22)
                        Stepper("Kết thúc: \(gioKetThuc)h", value: $gioKetThuc, in: (gioBatDau + 1)...23)
                        Text("Áp cho MỌI đơn trong khung giờ — nên giảm ít + trần thấp.")
                            .font(.caption2).foregroundColor(.textMuted)
                    }
                    Section {
                        thuChonRow
                        Button {
                            showGioThapDiem = true
                        } label: {
                            Label("Xem giờ vắng khách của quán", systemImage: "chart.bar")
                        }
                    } header: {
                        Text("Thứ trong tuần áp dụng")
                    } footer: {
                        Text(thuChon.isEmpty ? "Đang áp dụng mọi ngày trong tuần." : "Chỉ áp dụng vào: \(thuChon.sorted().compactMap { tenThuTrongTuan[$0] }.joined(separator: ", "))")
                    }
                }
                if dieuKien == "SoLuongToiThieu" {
                    Section {
                        Stepper("Từ \(soLuongToiThieu) ly trở lên", value: $soLuongToiThieu, in: 2...10)
                    } header: {
                        Text("Số lượng áp dụng")
                    } footer: {
                        Text("Chỉ cho khách CHƯA TỪNG mua đủ số lượng này — dùng đúng 1 lần.")
                    }
                }
                if dieuKien != "UpsizeL" && dieuKien != "UpsizeXL" && dieuKien != "ToppingMienPhi" && !dieuKienMayChu {
                    Section {
                        Toggle("Chỉ áp dụng khi đơn có Size L", isOn: $yeuCauSizeL)
                    } footer: {
                        Text("Phải chọn Size L mới được giảm.")
                    }
                }
                if !dieuKienMayChu {
                    Section("Hạng khách yêu cầu (cộng thêm vào điều kiện trên)") {
                        Picker("Hạng tối thiểu", selection: $hangToiThieu) {
                            ForEach(hangOptions, id: \.0) { value, label in
                                Text(label).tag(value)
                            }
                        }
                    }
                }
                Section("Phân loại (chỉ để nhóm)") {
                    Picker("Phân loại", selection: $mucDich) {
                        ForEach(mucDichOptions, id: \.0) { value, label in
                            Text(label).tag(value)
                        }
                    }
                }
                Section {
                    Toggle("Giới hạn theo khoảng ngày (voucher lễ/tết)", isOn: $coNgayHieuLuc)
                    if coNgayHieuLuc {
                        DatePicker("Bắt đầu", selection: $ngayBatDau, displayedComponents: .date)
                        DatePicker("Kết thúc", selection: $ngayKetThuc, displayedComponents: .date)
                        Toggle("Lặp lại hằng năm (bỏ qua năm, chỉ tính ngày/tháng)", isOn: $lapLaiHangNam)
                        Stepper("Hiện trước: \(soNgayHienTruoc) ngày", value: $soNgayHienTruoc, in: 0...14)
                    }
                } footer: {
                    if coNgayHieuLuc {
                        Text("Ngoài khoảng ngày thì không áp dụng; lễ âm lịch không bật lặp.")
                    } else {
                        Text("Không bật = voucher dùng được mọi lúc (miễn \"Đang hoạt động\" bật), phù hợp voucher thường xuyên.")
                    }
                }
                Section {
                    HStack {
                        Text("Số thứ tự")
                        Spacer()
                        TextField("Để trống", text: $thuTuText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: thuTuText) { thuTuText = String($0.filter(\.isNumber).prefix(4)) }
                    }
                } header: {
                    Text("Thứ tự hiển thị ở tab Ưu đãi")
                } footer: {
                    Text("Số nhỏ lên trước, trống xếp sau.")
                }
                Section {
                    Toggle("Đang hoạt động (hiện cho khách)", isOn: $dangHoatDong)
                }
                if let errorMessage {
                    Text(errorMessage).foregroundColor(.dangerColor)
                }
            }
            .navigationTitle(existing == nil ? "Thêm voucher" : "Sửa voucher")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showGioThapDiem) {
                GioThapDiemView { batDau, ketThuc, thu in
                    gioBatDau = batDau
                    gioKetThuc = ketThuc
                    thuChon = thu
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task { await save() }
                } label: {
                    Text(saving ? "Đang lưu..." : "Lưu")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.brandPrimary)
                .controlSize(.large)
                .disabled(ma.trimmingCharacters(in: .whitespaces).isEmpty
                    || ten.trimmingCharacters(in: .whitespaces).isEmpty
                    || (!khoaMucGiam && (loaiGiam == "PhanTram" ? (phanTramGiam <= 0 || phanTramGiam > 100) : soTienGiam <= 0))
                    || (dieuKien == "DonToiThieu" && donToiThieu <= 0)
                    || (dieuKien == "DonThuN" && soDonApDung < 2)
                    || (dieuKien == "KhungGioThapDiem" && gioBatDau >= gioKetThuc)
                    || saving)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Color(.systemBackground))
                .overlay(Divider(), alignment: .top)
            }
        }
    }

    /// 7 chip bật/tắt T2..CN — rỗng = mọi thứ (không phải "không thứ nào", tránh voucher vô nghĩa
    /// không bao giờ áp dụng được).
    private var thuChonRow: some View {
        HStack(spacing: 6) {
            ForEach(1...7, id: \.self) { thu in
                let daChon = thuChon.contains(thu)
                Button {
                    if daChon { thuChon.remove(thu) } else { thuChon.insert(thu) }
                } label: {
                    Text(tenThuNganGon[thu] ?? "?")
                        .font(.caption).fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(daChon ? Color.brandPrimary : Color.brandPrimary.pastelBackground())
                        .foregroundColor(daChon ? .white : .brandPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func save() async {
        saving = true
        errorMessage = nil
        // Mức giảm do máy chủ quyết (khoaMucGiam): gửi lại NGUYÊN giá trị đang có — form không có ô nào để sửa.
        let giu = khoaMucGiam ? existing : nil
        let req = VoucherRequest(
            ma: ma.trimmingCharacters(in: .whitespaces),
            ten: ten.trimmingCharacters(in: .whitespaces),
            moTa: moTa.trimmingCharacters(in: .whitespaces).isEmpty ? nil : moTa.trimmingCharacters(in: .whitespaces),
            soTienGiam: giu?.soTienGiam ?? soTienGiam,
            loaiGiam: giu?.loaiGiam ?? loaiGiam,
            phanTramGiam: giu != nil ? giu?.phanTramGiam : (loaiGiam == "PhanTram" ? phanTramGiam : nil),
            giamToiDa: giu != nil ? giu?.giamToiDa : (loaiGiam == "PhanTram" && giamToiDa > 0 ? giamToiDa : nil),
            donToiThieu: giu != nil ? giu?.donToiThieu : (coNguongDon ? donToiThieu : nil),
            dieuKien: dieuKien,
            soDonApDung: dieuKien == "DonThuN" ? soDonApDung : nil,
            gioBatDau: dieuKien == "KhungGioThapDiem" ? gioBatDau : nil,
            gioKetThuc: dieuKien == "KhungGioThapDiem" ? gioKetThuc : nil,
            thuTrongTuan: dieuKien == "KhungGioThapDiem" && !thuChon.isEmpty ? thuChon.sorted().map(String.init).joined(separator: ",") : nil,
            soLuongToiThieu: dieuKien == "SoLuongToiThieu" ? soLuongToiThieu : nil,
            yeuCauSizeL: dieuKien != "UpsizeL" && dieuKien != "UpsizeXL" && dieuKien != "ToppingMienPhi" && yeuCauSizeL,
            mucDich: mucDich.isEmpty ? nil : mucDich,
            hangToiThieu: hangToiThieu.isEmpty ? nil : hangToiThieu,
            dangHoatDong: dangHoatDong,
            ngayBatDau: coNgayHieuLuc ? DateNavFormat.queryDate.string(from: ngayBatDau) : nil,
            ngayKetThuc: coNgayHieuLuc ? DateNavFormat.queryDate.string(from: ngayKetThuc) : nil,
            soNgayHienTruoc: coNgayHieuLuc ? soNgayHienTruoc : nil,
            lapLaiHangNam: coNgayHieuLuc && lapLaiHangNam,
            thuTu: Int(thuTuText))
        let result: ActionResult
        if let existing {
            result = await APIClient.shared.updateVoucher(id: existing.id, req)
        } else {
            result = await APIClient.shared.createVoucher(req)
        }
        saving = false
        if result.success {
            // Đợi list nạp lại XONG rồi mới đóng sheet — nếu đóng trước, bấm "Sửa" lại đúng voucher
            // đó trong lúc GET còn chạy nền sẽ lấy nhầm `items` cũ (chưa refresh), làm toggle/field
            // vừa lưu hiện lại như CHƯA lưu.
            await onSaved()
            dismiss()
        } else {
            errorMessage = result.message ?? "Không lưu được."
        }
    }
}
