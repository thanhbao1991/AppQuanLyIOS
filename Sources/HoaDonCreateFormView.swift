import SwiftUI
import AVFoundation

/// Form thêm hoá đơn mới — port HoaDonEditWindow (Desktop) trừ phần đổi phân loại/bàn giữa chừng
/// (phân loại đã chốt từ lúc bấm "+" trên danh sách, xem HoaDonListView.AddHoaDonSheet). Có đủ:
/// thêm/sửa/xoá món (size, topping, ghi chú + quick-note chips), giảm giá (preset + tự động theo
/// phân loại + tuỳ chỉnh), khách hàng (tìm/tạo mới, nhiều SĐT/địa chỉ, giá riêng tự áp, điểm/nợ/ví/
/// voucher/món yêu thích). Giao diện tự thiết kế lại cho hợp iOS, không rập khuôn theo layout panel
/// 2 cột của Desktop.
struct HoaDonCreateFormView: View {
    let phanLoai: String
    /// Preset từ "Đơn 7h" (xem HoaDonListView.KhachGoiSomSheet) — mở form đã chọn sẵn khách + món
    /// cuối họ từng gọi, khớp OpenKhachGoiSom (Desktop): SetPhanLoai(Ship) + PreFillKhachHang.
    var presetKhachHangId: String? = nil
    var presetTenSanPham: String? = nil
    var presetTenBienThe: String? = nil
    /// Preset từ "Bắt đơn App" (xem HoaDonListView.AppOrderPickerSheet) — món đã map sẵn
    /// SanPhamBienTheId thật từ server (AppOrderService.ParseHoaDon), khớp GetDonAsync (Desktop).
    var presetItems: [DraftChiTiet] = []
    var presetGhiChu: String? = nil
    var presetWarnings: [String] = []
    /// Mã đơn store khi bắt đơn App — gửi kèm lúc tạo để backend đánh dấu "Đã bắt đơn".
    var presetMaHoaDon: String? = nil
    /// Khách thật của đơn store — gửi kèm để backend tự thêm khách + toạ độ (AppOrderDetailDto.khachPhone).
    var presetKhachStore: AppOrderKhachStore? = nil
    /// Preset từ "Bắt đơn từ ảnh" (xem HoaDonListView.ImageOrderPickerSheet) — điền sẵn Ô NHẬP TAY
    /// (khác presetKhachHangId là 1 KhachHang có sẵn), vì AI chỉ đọc text thô từ ảnh chat, không tự
    /// khớp/tạo KhachHang — HoaDonKhachHangService tự lo khớp SĐT/tạo mới lúc lưu đơn. Riêng
    /// presetTenKhach (25/9): tự đổ vào ô tìm kiếm khách hàng (applyPresets) để hiện sẵn ứng viên
    /// trùng tên — vẫn cần nhân viên bấm chọn, không tự gán KhachHangId (tránh gán nhầm khách trùng
    /// tên, xem cảnh báo công nợ ở KhachHangSearchHelper).
    var presetTenKhach: String? = nil
    var presetSdt: String? = nil
    var presetDiaChi: String? = nil
    /// Món "Bắt đơn AI" đọc được nhưng chưa có món thật (khách nhờ quán chọn / không ghép được) — 04/12/2026 hiện
    /// ngay trong danh sách món + hỏi lại trước khi tạo đơn, thay cho dòng cảnh báo nhỏ dễ bỏ sót.
    var presetChuaChon: [String] = []
    let onCreated: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    // Bàn (chỉ Tại Chỗ)
    @State private var tenBan = ""

    // Món
    @State private var items: [DraftChiTiet] = []
    @State private var pickerTarget: PickerTarget? = PickerTarget(itemId: nil)
    @State private var sanPhamList: [SanPhamDto] = []
    @State private var toppingList: [ToppingDto] = []
    @State private var giaRiengList: [KhachHangGiaBanDto] = []

    // Khách hàng
    @State private var selectedKhach: KhachHangDto?
    @State private var tenKhach = ""
    @State private var sdt = ""
    @State private var diaChi = ""
    @State private var showAddressPicker = false
    @State private var khachSearchText = ""
    @FocusState private var khachSearchFocused: Bool
    @State private var khachSearchResults: [KhachHangDto] = []
    @State private var khachSearchTask: Task<Void, Never>?
    @State private var khachInfo: KhachHangInfoDto?
    @State private var giaRiengBanner: String?
    @State private var presetWarningBanner: String?
    @State private var chuaChon: [String] = []
    @State private var hoiMonChuaChon = false
    /// Sau khi chọn khách, ẩn bớt 3 ô tên/SĐT/địa chỉ (thông tin đã có sẵn trong "selectedKhachInfo")
    /// — chỉ hiện lại khi bấm "Sửa" để chỉnh SĐT/địa chỉ riêng cho đơn này.
    @State private var showEditKhachHang = false
    @State private var showNewKhachForm = false
    @State private var newKhachTen = ""
    @State private var newKhachSdt = ""
    @State private var newKhachDiaChi = ""
    @State private var newKhachVoucher = false
    @State private var newKhachSaving = false
    @State private var newKhachError: String?
    // Sửa hồ sơ khách đã chọn (nhiều SĐT/địa chỉ) — khớp EditKhachPanel (Desktop,
    // HoaDonEditWindow.KhachHang.cs)
    @State private var editTen = ""
    @State private var editPhoneRows: [EditContactRow] = []
    @State private var editAddressRows: [EditContactRow] = []
    @State private var editVoucher = false
    @State private var editSaving = false
    @State private var editError: String?

    // Giảm giá
    @State private var giamGia: Double = 0
    @State private var giamGiaManual = false
    /// Voucher tháng của khách, bấm áp ngay ở đây (01/01/2027) — KHÔNG nằm trong giamGia.
    @State private var voucher = VoucherThangForm()
    @State private var cauHoiVoucher: String?

    // Ghi chú đơn + trạng thái lưu
    @State private var ghiChuDon = ""
    @State private var saving = false
    @State private var errorMessage: String?
    /// true cho tới khi applyPresets() (gọi getKhachHangById cho preset "Bắt đơn App"/"Đơn 7h") xong
    /// — khoá nút "Tạo đơn" trong lúc này, tránh bấm lưu quá nhanh trước khi selectedKhach kịp gán
    /// (đơn App tạo ra thiếu KhachHangId, xem incident 7/9).
    @State private var applyingPresets = true
    /// .task có lúc chạy lại (xem loadCatalog) — món "Đơn 7h" chỉ được thêm 1 lần.
    @State private var daThemMonDon7h = false

    private struct PickerTarget: Identifiable {
        let itemId: String?  // nil = thêm mới, có giá trị = sửa món có DraftChiTiet.id này
        var id: String { itemId ?? "new" }
    }

    /// Dòng SĐT/địa chỉ đang sửa trong editKhachForm — id giữ nguyên của KhachHangPhone/AddressDto
    /// gốc để server nhận diện sửa-tại-chỗ; dòng vừa "Thêm" có id mới nên server sẽ INSERT
    /// (khớp KhachHangCrudService.UpdateAsync: so Id trùng thì sửa, không có thì thêm mới).
    private struct EditContactRow: Identifiable {
        var id: String
        var value: String
        var isDefault: Bool = false
    }

    private var tongTien: Double { items.reduce(0) { $0 + $1.thanhTien } }
    private var giamVoucher: Double { voucher.giam(tongTien: tongTien, giamGia: giamGia) }
    private var thanhTien: Double { max(0, tongTien - giamGia - giamVoucher) }
    private var tongLy: Int { items.reduce(0) { $0 + $1.soLuong } }

    private var giaRiengMap: [String: Double] {
        guard let kh = selectedKhach else { return [:] }
        var map: [String: Double] = [:]
        // Giá riêng chỉ lưu ở Size Chuẩn; Size L/XL luôn theo giá menu (không có dòng giá riêng).
        for g in giaRiengList where g.khachHangId == kh.id { map[g.sanPhamBienTheId] = g.giaBan }
        return map
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let errorMessage {
                        Text(errorMessage).foregroundColor(.dangerColor).font(.footnote)
                    }
                    if let giaRiengBanner {
                        Text("Đã áp giá riêng:\n\(giaRiengBanner)")
                            .font(.footnote).foregroundColor(.brandPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color.brandPrimary.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    if let presetWarningBanner {
                        Text("Lưu ý khi bắt đơn:\n\(presetWarningBanner)")
                            .font(.footnote).foregroundColor(.warningColor)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color.warningColor.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    if phanLoai == "Tại Chỗ" { tenBanCard }
                    khachHangCard
                    monCard
                    summaryCard
                    discountCard
                }
                .padding()
            }
            .background(Color.appNen)
            .navigationTitle(HoaDonFormatting.phanLoaiLabel(phanLoai))
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Giao đến địa chỉ nào?", isPresented: $showAddressPicker, titleVisibility: .visible) {
                ForEach(selectedKhach?.addresses ?? [], id: \.id) { a in
                    Button(a.diaChi) {
                        diaChi = a.diaChi
                        Task { await save() }
                    }
                }
                Button("Huỷ", role: .cancel) {}
            }
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }.disabled(saving)
                }
            }
            .alert("Còn món chưa chọn", isPresented: $hoiMonChuaChon) {
                Button("Quay lại chọn", role: .cancel) {}
                Button("Vẫn tạo đơn") { Task { await save() } }
            } message: {
                Text(chuaChon.joined(separator: "\n"))
            }
            // safeAreaInset (không phải VStack + Button sibling) để hợp tác đúng với keyboard
            // avoidance — sibling VStack từng làm nút nhấp nháy mỗi lần gõ phím.
            .safeAreaInset(edge: .bottom) {
                Button {
                    if chuaChon.isEmpty { Task { await save() } } else { hoiMonChuaChon = true }
                } label: {
                    Text(saving ? "Đang tạo..." : (applyingPresets ? "Đang tải..." : "Tạo đơn"))
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.gradientProminent)
                .disabled(saving || applyingPresets || items.isEmpty)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                // Nền đặc (không .bar) — xem HoaDonEditFormView. 09/11/2026: cùng nền xám màn, nút gradient (style app khách).
                .background(Color.appNen)
            }
        }
        .task {
            async let catalog: Void = loadCatalog()
            await applyPresets()
            applyingPresets = false
            await catalog
            apGiaRiengDonAI()
            themMonDon7h()
            if selectedKhach == nil && (phanLoai == "Mh" || phanLoai == "Ship") {
                khachSearchFocused = true
            }
        }
        .hoiVoucherDu($cauHoiVoucher, voucher: $voucher) { Task { await save(daHoiVoucher: true) } }
    }

    // ══════════════════════════════════════════════
    // Bàn
    // ══════════════════════════════════════════════

    /// Khớp SlotLists.TaiCho (Desktop, HoaDonDomain.cs) — danh sách bàn cố định, chọn chứ không gõ
    /// tay để tránh gõ sai/trùng tên bàn đang có người khác dùng.
    private let banSlots = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "13", "Sân 1", "Sân 2"]

    private var tenBanCard: some View {
        DetailCard {
            Text("Số bàn").font(.headline)
            chipsRow(banSlots, active: tenBan) { tenBan = $0 }
        }
    }

    // ══════════════════════════════════════════════
    // Khách hàng
    // ══════════════════════════════════════════════

    private var khachHangCard: some View {
        DetailCard {
            HStack {
                IconLabel("Khách hàng", "person").font(.headline)
                Spacer()
                if selectedKhach != nil && !showEditKhachHang {
                    Button("Sửa") { beginEditKhach() }.font(.caption)
                    Spacer().frame(width: 20)
                    Button("Bỏ chọn") { clearKhach() }.font(.caption)
                }
            }

            if selectedKhach == nil {
                if showNewKhachForm {
                    newKhachForm
                } else {
                    TextField("Tìm khách theo tên/SĐT...", text: $khachSearchText)
                        .textFieldStyle(.oNhap)
                        .focused($khachSearchFocused)
                        .onChange(of: khachSearchText) { q in scheduleKhachSearch(q) }

                    if !khachSearchResults.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(khachSearchResults) { kh in
                                Button { selectKhach(kh) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(kh.tenHienThiUuTien).font(.subheadline.bold())
                                            if let dt = kh.phones.first?.soDienThoai {
                                                Text(dt).font(.caption).foregroundColor(.textMuted)
                                            }
                                            if let dc = kh.addresses.first?.diaChi, !dc.isEmpty {
                                                Text(dc).font(.caption).foregroundColor(.textMuted)
                                            }
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }

                    Button { showNewKhachForm = true } label: {
                        IconLabel("Khách mới", "person.badge.plus")
                    }
                    .font(.subheadline)
                }
            } else if !showEditKhachHang {
                selectedKhachInfo(selectedKhach!)
            }

            // Chưa chọn khách: KHÔNG hiện ô gõ tay tên/SĐT/địa chỉ nữa — khớp Desktop
            // (PhanLoai.NeedKhachHang chỉ dùng để ép focus ô tìm kiếm, không có đường nhập tay song
            // song; đơn Ship/Mh/App bắt buộc tìm/chọn khách có sẵn hoặc bấm "Khách mới"). Đã chọn
            // khách: ẩn (thông tin hiện gọn trong selectedKhachInfo), bấm "Sửa" mở editKhachForm —
            // sửa thẳng hồ sơ khách, đủ nhiều SĐT/địa chỉ như Desktop.
            if selectedKhach != nil && showEditKhachHang {
                editKhachForm
            }
        }
    }

    private func fieldLabel(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.bold())
            .foregroundColor(.textMuted)
    }

    /// Form sửa hồ sơ khách — khớp EditKhachPanel (Desktop): tên + nhiều SĐT/địa chỉ (thêm/xoá dòng),
    /// voucher, Lưu (PUT /api/KhachHang/{id}) / Huỷ. Dòng đầu mỗi danh sách tự thành mặc định
    /// (IsDefault = i == 0), khớp SaveKhachContactBtn_Click.
    private var editKhachForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            fieldLabel("Tên khách", icon: "person")
            TextField("Tên khách", text: $editTen)
                .textFieldStyle(.oNhap)

            fieldLabel("Số điện thoại", icon: "phone")
            contactRowsEditor($editPhoneRows, placeholder: "Số điện thoại", keyboard: .phonePad)
            Button {
                editPhoneRows.append(EditContactRow(id: UUID().uuidString, value: "", isDefault: editPhoneRows.isEmpty))
            } label: {
                IconLabel("Thêm SĐT", AppIcon.them)
            }.font(.caption)

            fieldLabel("Địa chỉ", icon: "location")
            contactRowsEditor($editAddressRows, placeholder: "Địa chỉ", keyboard: .default, useTenDuongSuggest: true)
            Button {
                editAddressRows.append(EditContactRow(id: UUID().uuidString, value: "", isDefault: editAddressRows.isEmpty))
            } label: {
                IconLabel("Thêm địa chỉ", AppIcon.them)
            }.font(.caption)

            // Từ 29/10/2026 không ai được bật "Được nhận voucher" nữa (chủ quán) — khách cũ đang bật chỉ còn tắt được,
            // backend cũng chặn (KhachHangCrudService.UpdateAsync).
            if selectedKhach?.duocNhanVoucher == true {
                Toggle("Được nhận voucher", isOn: $editVoucher)
                    .font(.subheadline)
            }

            if let editError {
                Text(editError).font(.caption).foregroundColor(.dangerColor)
            }

            HStack(spacing: 16) {
                Button(editSaving ? "Đang lưu..." : "Lưu") { Task { await saveEditKhach() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(editSaving)
                Button("Huỷ") { showEditKhachHang = false }
                    .foregroundColor(.textMuted)
                    .disabled(editSaving)
            }
            .font(.subheadline.bold())
        }
    }

    /// Nút ⭐ đầu mỗi dòng chọn tay dòng nào là mặc định (khớp Desktop EditKhachPanel) — thay quy
    /// tắc ngầm cũ "dòng đầu luôn là mặc định" mà không có chỗ nào cho user thay đổi.
    private func contactRowsEditor(_ rows: Binding<[EditContactRow]>, placeholder: String, keyboard: UIKeyboardType, useTenDuongSuggest: Bool = false) -> some View {
        VStack(spacing: 6) {
            ForEach(rows.wrappedValue.indices, id: \.self) { i in
                HStack(alignment: .top) {
                    Button {
                        for j in rows.wrappedValue.indices { rows.wrappedValue[j].isDefault = (j == i) }
                    } label: {
                        Image(systemName: rows.wrappedValue[i].isDefault ? "star.fill" : "star")
                            .foregroundColor(rows.wrappedValue[i].isDefault ? .brandPrimary : .textMuted)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)

                    if useTenDuongSuggest {
                        TenDuongTextField(text: rows[i].value, placeholder: placeholder, keyboard: keyboard)
                    } else {
                        TextField(placeholder, text: rows[i].value)
                            .textFieldStyle(.oNhap)
                            .keyboardType(keyboard)
                    }
                    Button {
                        let wasDefault = rows.wrappedValue[i].isDefault
                        rows.wrappedValue.remove(at: i)
                        if wasDefault, !rows.wrappedValue.isEmpty {
                            rows.wrappedValue[0].isDefault = true
                        }
                    } label: {
                        Image(systemName: "trash").foregroundColor(.dangerColor)
                    }
                }
            }
        }
    }

    private func selectedKhachInfo(_ kh: KhachHangDto) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kh.tenHienThiUuTien).font(.subheadline.bold())
                if let info = khachInfo, info.tongNo > 0 {
                    infoBadge("Nợ \(HoaDonFormatting.money(info.tongNo))", color: .dangerColor)
                }
                Spacer()
                // Bỏ nhãn "Không tích điểm" (19/12): tích điểm quầy đã bỏ 16/12 — backend luôn trả false nên khách nào cũng hiện.
            }

            if voucher.hienNut(tongTien: tongTien, giamGia: giamGia) {
                NutVoucherThang(daAp: voucher.bat, soTien: voucher.bat ? giamVoucher : voucher.giaTri) { voucher.bat.toggle() }
            }

            if kh.phones.count > 1 {
                chipsRow(kh.phones.map(\.soDienThoai), active: sdt) { sdt = $0 }
            }
            if kh.addresses.count > 1 {
                chipsRow(kh.addresses.map(\.diaChi), active: diaChi) { diaChi = $0 }
            }

            if let info = khachInfo {
                khachInfoBadges(info)
                if !info.monGanDay.isEmpty || !info.monHayMua.isEmpty {
                    favoriteChips(info)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func chipsRow(_ values: [String], active: String, onSelect: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(values, id: \.self) { v in
                    // Label closure riêng + .contentShape() NGAY TRONG label, .buttonStyle(.plain) áp
                    // SAU CÙNG — Button(String title){} chain thẳng modifier không cho vùng chạm đáng
                    // tin, bấm trúng phần đệm quanh chip dễ trượt (xác nhận qua test thật).
                    Button { onSelect(v) } label: {
                        Text(v)
                            .font(.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(v == active ? Color.brandPrimary : Color.textMuted.opacity(0.12))
                            .foregroundColor(v == active ? .white : .primary)
                            .clipShape(Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func khachInfoBadges(_ info: KhachHangInfoDto) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if info.soDu > 0 {
                infoBadge("Ví \(HoaDonFormatting.money(info.soDu))", color: .brandPrimary)
            }
            if info.donKhac > 0 {
                infoBadge("Đơn khác chưa trả \(HoaDonFormatting.money(info.donKhac))", color: .warningColor)
            }
            HStack(spacing: 8) {
                if info.duocNhanVoucher {
                    if info.daNhanVoucher {
                        infoBadge("Đã nhận voucher", color: .successColor)
                    } else if info.diemThangTruoc >= 3000 {
                        let soVoucher = info.diemThangTruoc / 3000
                        infoBadge("Voucher \(HoaDonFormatting.money(Double(soVoucher) * 10000))", color: .pinkColor)
                    }
                }
                if info.diemThangNay > 0 || info.diemThangTruoc > 0 {
                    Text("\(HoaDonFormatting.diemDisplay(info.diemThangNay)) th.này · \(HoaDonFormatting.diemDisplay(info.diemThangTruoc)) th.trước")
                        .font(.caption2).foregroundColor(.textMuted)
                }
            }
        }
    }

    private func infoBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.bold())
            .foregroundColor(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func favoriteChips(_ info: KhachHangInfoDto) -> some View {
        let all = (info.monGanDay + info.monHayMua).reduce(into: [KhachHangFavoriteItemDto]()) { acc, item in
            if !acc.contains(where: { $0.id == item.id }) { acc.append(item) }
        }
        return VStack(alignment: .leading, spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(all) { fav in
                        Button {
                            quickAddFavorite(fav)
                        } label: {
                            Text(["", "Mặc định", "Size Chuẩn", "Chuẩn"].contains(fav.tenBienThe) ? fav.tenSanPham : "\(fav.tenSanPham) (\(fav.tenBienThe))")
                                .font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Color.successColor.opacity(0.12))
                                .foregroundColor(.successColor)
                                .clipShape(Capsule())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var newKhachForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Tên khách", text: $newKhachTen).textFieldStyle(.oNhap)
            TextField("Số điện thoại (không bắt buộc)", text: $newKhachSdt).textFieldStyle(.oNhap).keyboardType(.phonePad)
            TenDuongTextField(text: $newKhachDiaChi)
            if let newKhachError {
                Text(newKhachError).foregroundColor(.dangerColor).font(.caption)
            }
            HStack {
                Button("Huỷ") {
                    showNewKhachForm = false
                    newKhachTen = ""; newKhachSdt = ""; newKhachDiaChi = ""; newKhachVoucher = false
                    newKhachError = nil
                }
                .buttonStyle(.bordered)
                Spacer()
                Button(newKhachSaving ? "Đang tạo..." : "Tạo khách") { Task { await createNewKhach() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(newKhachSaving)
            }
        }
    }

    // ══════════════════════════════════════════════
    // Món
    // ══════════════════════════════════════════════

    private var monCard: some View {
        DetailCard {
            HStack {
                IconLabel("Món", "cup.and.saucer").font(.headline)
                Spacer()
                if tongLy > 0 {
                    Text("\(tongLy) ly")
                        .font(.caption.bold()).foregroundColor(.brandPrimary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.brandPrimary.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

            ForEach(Array(chuaChon.enumerated()), id: \.offset) { i, mon in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundColor(.dangerColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Chưa chọn món: \(mon)").font(.subheadline.bold()).foregroundColor(.dangerColor)
                        Text("Thêm món ở ô tìm bên dưới, xong bấm ✓").font(.caption).foregroundColor(.textMuted)
                    }
                    Spacer()
                    Button { chuaChon.remove(at: i) } label: {
                        Image(systemName: "checkmark.circle").font(.title3).foregroundColor(.brandPrimary)
                    }
                }
                .padding(10)
                .background(Color.dangerColor.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            if items.isEmpty {
                if chuaChon.isEmpty { Text("Chưa có món nào").foregroundColor(.textMuted).font(.subheadline) }
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider() }
                    draftItemRow(item, index: index)
                }
            }

            // Panel chọn/sửa món nằm NGAY TRONG monCard — không mở sheet riêng nữa (2 sheet chồng
            // nhau: sheet "Tạo đơn" + sheet "Chọn món" vẫn tạo cảm giác 2 màn hình dù bên trong đã
            // gộp list+cấu hình). Ô tìm món luôn hiện sẵn (không cần bấm "Thêm món" mở ra), chạm 1
            // dòng món chỉ mở rộng panel tại chỗ sang chế độ sửa, cùng cuộn chung với phần còn lại
            // của form.
            if let pickerTarget {
                // Trỏ món đang sửa theo id, không theo số thứ tự: xoá dòng (nút thùng rác) khi panel
                // đang mở sửa làm số thứ tự cũ vượt mảng → văng "Index out of range" (crash 07/12/2026).
                let editingId = pickerTarget.itemId.flatMap { id in items.contains { $0.id == id } ? id : nil }
                Divider()
                ProductPickerPanel(
                    sanPhamList: sanPhamList,
                    toppingList: toppingList,
                    giaRiengMap: giaRiengMap,
                    editingItem: editingId.flatMap { id in items.first { $0.id == id } },
                    autoFocusSearchOnAppear: !(phanLoai == "Mh" || phanLoai == "Ship"),
                    onAdd: { draft in
                        items.append(draft)
                        recalcGiamGia()
                        // KHÔNG tự mở panel sửa món vừa thêm — chọn liên tiếp nhiều món phổ biến
                        // hơn hẳn việc cần sửa ngay, panel tự quay về search (xem addDefaultDraft)
                        // để chọn món tiếp theo nhanh. Cần sửa thì tự bấm vào dòng món trong danh
                        // sách bên trên.
                    },
                    onSaveEdit: editingId.map { eid -> (DraftChiTiet) -> Void in
                        { draft in
                            guard let idx = items.firstIndex(where: { $0.id == eid }) else { return }
                            items[idx] = draft
                            recalcGiamGia()
                        }
                    },
                    onDelete: editingId.map { eid -> () -> Void in
                        {
                            items.removeAll { $0.id == eid }
                            recalcGiamGia()
                        }
                    },
                    onClose: { self.pickerTarget = PickerTarget(itemId: nil) }
                )
                .id(pickerTarget.id)
            }
        }
    }

    private func draftItemRow(_ item: DraftChiTiet, index: Int) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(item.soLuong)")
                .font(.caption.bold()).foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.brandPrimary))
            VStack(alignment: .leading, spacing: 2) {
                Text(["", "Mặc định", "Size Chuẩn", "Chuẩn"].contains(item.tenBienThe)
                     ? item.tenSanPham : "\(item.tenSanPham) (\(item.tenBienThe))")
                    .font(.subheadline.bold())
                if giaRiengMap[item.sanPhamBienTheId] == item.donGia {
                    Text("Giá riêng").font(.caption2.bold()).foregroundColor(.pinkColor)
                }
                if !item.toppingText.isEmpty {
                    Text(item.toppingText).font(.caption).foregroundColor(.brandPrimary)
                }
                if !item.noteText.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(item.noteText).font(.caption).italic().foregroundColor(.orange)
                }
            }
            Spacer()
            HStack(spacing: 8) {
                Text(HoaDonFormatting.moneyFormatter.string(from: NSNumber(value: item.thanhTien)) ?? "\(Int(item.thanhTien))")
                    .font(.subheadline.bold())
                Button {
                    if pickerTarget?.itemId == item.id { pickerTarget = PickerTarget(itemId: nil) }
                    items.removeAll { $0.id == item.id }
                    recalcGiamGia()
                } label: {
                    Image(systemName: "trash").foregroundColor(.dangerColor).font(.caption)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { pickerTarget = PickerTarget(itemId: item.id) }
    }

    // ══════════════════════════════════════════════
    // Giảm giá
    // ══════════════════════════════════════════════

    private let discountPresets: [Double] = [0, 10_000, 20_000, 30_000, 40_000, 50_000, 60_000, 70_000, 80_000, 90_000, 100_000]

    private var discountCard: some View {
        DetailCard {
            HStack {
                IconLabel("Giảm giá", "tag").font(.headline)
                Spacer()
                Button("Tự động") { applyAutoGiamGia() }.font(.caption)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(discountPresets, id: \.self) { v in
                        let active = giamGiaManual && giamGia == v
                        Button {
                            giamGiaManual = true
                            giamGia = v
                            recalcGiamGia()
                        } label: {
                            Text(v == 0 ? "Không" : HoaDonFormatting.moneyShort(v))
                                .font(.caption.bold())
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(active ? Color.brandPrimary : Color.textMuted.opacity(0.12))
                                .foregroundColor(active ? .white : .primary)
                                .clipShape(Capsule())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack {
                Text("Tuỳ chỉnh").font(.subheadline)
                Spacer()
                TextField("0", value: Binding(
                    get: { giamGia },
                    set: { giamGiaManual = true; giamGia = $0; recalcGiamGia() }
                ), format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 100)
                    .textFieldStyle(.oNhap)
                Text("đ")
            }
        }
    }

    // ══════════════════════════════════════════════
    // Ghi chú + tổng kết
    // ══════════════════════════════════════════════

    private var summaryCard: some View {
        DetailCard {
            HStack {
                Text("Tổng tiền").foregroundColor(.textMuted)
                Spacer()
                Text(HoaDonFormatting.money(tongTien))
            }
            .font(.subheadline)
            if giamGia > 0 {
                HStack {
                    Text("Giảm giá").foregroundColor(.textMuted)
                    Spacer()
                    Text("-\(HoaDonFormatting.money(giamGia))")
                }
                .font(.subheadline)
            }
            if giamVoucher > 0 {
                HStack {
                    Text("Voucher tháng").foregroundColor(.textMuted)
                    Spacer()
                    Text("-\(HoaDonFormatting.money(giamVoucher))")
                }
                .font(.subheadline)
            }
            Divider()
            HStack {
                Text("THÀNH TIỀN").font(.caption.bold()).foregroundColor(.textMuted)
                Spacer()
                Text(HoaDonFormatting.money(thanhTien)).font(.title3.bold())
            }
        }
    }

    // ══════════════════════════════════════════════
    // Logic
    // ══════════════════════════════════════════════

    /// 07/12/2026: .task có lúc chạy lại ngay khi màn vừa mở (log nginx: /api/Topping 499 rồi 200 cùng giây) —
    /// lượt bị huỷ KHÔNG được ghi gì (trước đây nó ghi [] đè lên kết quả của lượt sau → mất tab Topping),
    /// và tải lỗi (nil) thì giữ nguyên danh sách đang có.
    private func loadCatalog() async {
        async let sp = APIClient.shared.getSanPhamListOrNil()
        async let tp = APIClient.shared.getToppingListOrNil()
        async let gr = APIClient.shared.getKhachHangGiaBanListOrNil()
        let (spKq, tpKq, grKq) = await (sp, tp, gr)
        if Task.isCancelled { return }
        if let spKq { sanPhamList = spKq }
        if let tpKq { toppingList = tpKq }
        if let grKq { giaRiengList = grKq }
    }

    private func applyPresets() async {
        if let presetKhachHangId, let kh = await APIClient.shared.getKhachHangById(presetKhachHangId) {
            // Khách do hệ thống tự nhận (SĐT/QR/liên kết Page) — nhân viên chưa xác nhận → KHÔNG học alias.
            selectKhach(kh, hocAlias: false)
        }
        if !presetItems.isEmpty {
            items = presetItems
            recalcGiamGia()
        }
        chuaChon = presetChuaChon
        if let presetGhiChu, !presetGhiChu.isEmpty {
            ghiChuDon = presetGhiChu
        }
        if !presetWarnings.isEmpty {
            presetWarningBanner = presetWarnings.joined(separator: "\n")
        }
        // Chỉ điền khi CHƯA chọn 1 KhachHang có sẵn (presetKhachHangId) — 2 nguồn preset không xảy
        // ra cùng lúc trong thực tế (khác nút bấm ở AddHoaDonSheet) nhưng giữ điều kiện cho chắc.
        if selectedKhach == nil {
            if let presetTenKhach, !presetTenKhach.isEmpty {
                tenKhach = presetTenKhach
                // 25/9: "Bắt đơn từ ảnh" đọc được tên trên tiêu đề chat (thường là tên Messenger/Zalo
                // của khách quen) nhưng KHÔNG tự khớp KhachHang — tự động điền vào ô tìm kiếm để hiện
                // sẵn danh sách ứng viên trùng tên, nhân viên chỉ cần xác nhận đúng người thay vì gõ
                // lại tay. Set khachSearchText (không gọi thẳng scheduleKhachSearch) để đi đúng
                // đường debounce/onChange sẵn có, không tạo 2 luồng tìm kiếm song song.
                khachSearchText = presetTenKhach
            }
            if let presetSdt, !presetSdt.isEmpty { sdt = presetSdt }
            if let presetDiaChi, !presetDiaChi.isEmpty { diaChi = presetDiaChi }
        }
    }

    /// "Bắt đơn AI" tự nhận ra khách quen: máy chủ trả món theo giá MENU, mà selectKhach chạy trước khi có món nên giá
    /// riêng chưa bao giờ được áp (31/12/2026; Desktop vẫn áp qua AddChiTiet). Gọi SAU loadCatalog (cần giaRiengList).
    /// Đơn App bỏ qua: giá do store gửi, khách gắn trên đơn không quyết định giá.
    private func apGiaRiengDonAI() {
        guard !Task.isCancelled, !presetItems.isEmpty, phanLoai != "App" else { return }
        applyGiaRiengToExistingItems()
    }

    /// "Đơn 7h": thêm món khách hay gọi. PHẢI gọi SAU khi loadCatalog xong (cần danh mục món + giá riêng) — trước
    /// 31/12/2026 nằm trong applyPresets chạy song song với loadCatalog, khách về trước danh mục nên món bị bỏ qua
    /// không báo gì (chủ quán: "chọn ra khách ko ra món").
    private func themMonDon7h() {
        guard !Task.isCancelled, !daThemMonDon7h, let presetTenSanPham, !presetTenSanPham.isEmpty else { return }
        daThemMonDon7h = true
        if !quickAddFavorite(KhachHangFavoriteItemDto(tenSanPham: presetTenSanPham, tenBienThe: presetTenBienThe ?? "")) {
            presetWarningBanner = "Chưa thêm được món \(presetTenSanPham), chọn món bằng tay."
        }
    }

    /// Số tiền voucher khách đang đủ điều kiện nhận (nil nếu chưa đủ điều kiện/đã nhận rồi) — khớp
    /// điều kiện hiện badge "Voucher ..." trong khachInfoBadges.
    private var voucherGiamGia: Double? {
        guard let info = khachInfo, info.duocNhanVoucher, !info.daNhanVoucher, info.diemThangTruoc >= 3000 else { return nil }
        let soVoucher = info.diemThangTruoc / 3000
        return Double(soVoucher) * 10000
    }

    private func applyAutoGiamGia() {
        if let voucher = voucherGiamGia {
            giamGiaManual = true
            giamGia = voucher
        } else {
            giamGiaManual = false
        }
        recalcGiamGia()
    }

    private func recalcGiamGia() {
        if let auto = HoaDonFormatting.autoGiamGia(phanLoai: phanLoai, tongTien: tongTien, manual: giamGiaManual) {
            giamGia = auto
        }
        giamGia = min(giamGia, tongTien)
    }

    private func scheduleKhachSearch(_ q: String) {
        khachSearchTask?.cancel()
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else {
            khachSearchResults = []
            return
        }
        khachSearchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let result = await APIClient.shared.searchKhachHang(q)
            guard !Task.isCancelled else { return }
            khachSearchResults = result
        }
    }

    private func selectKhach(_ kh: KhachHangDto, hocAlias: Bool = true) {
        // 25/9: nếu đang chọn từ danh sách gợi ý tự động của "Bắt đơn từ ảnh" (khachSearchText vẫn
        // còn nguyên = presetTenKhach, user chưa tự gõ tìm lại) VÀ tên thật khác tên AI đọc được
        // (khách đổi tên hiển thị Messenger/Zalo) — học alias để lần sau AI đọc đúng tên hiển thị đó
        // là gợi ý thẳng đúng khách này luôn. Chạy nền, không chặn UI, không quan tâm kết quả.
        // 21/12/2026: chỉ học khi NHÂN VIÊN bấm chọn — khách tự điền sẵn từng là liên kết Page sai (Kim Huê) và
        // alias "Nguyễn Thanh Thảo" = Kim Huê tự sinh lại, xoá liên kết rồi vẫn hiện sai.
        if hocAlias, let presetTenKhach, !presetTenKhach.isEmpty,
           khachSearchText == presetTenKhach, presetTenKhach != kh.ten {
            Task { await APIClient.shared.learnKhachHangAlias(rawText: presetTenKhach, khachHangId: kh.id) }
        }

        selectedKhach = kh
        showEditKhachHang = false
        tenKhach = kh.ten
        sdt = kh.phones.first(where: { $0.isDefault })?.soDienThoai ?? kh.phones.first?.soDienThoai ?? ""
        // Khách nhiều địa chỉ: không đoán, để trống — chọn bằng chip, hoặc đơn Ship sẽ hỏi lúc lưu.
        diaChi = kh.addresses.count > 1 ? "" : (kh.diaChiCuNhat ?? "")
        khachSearchText = ""
        khachSearchResults = []
        khachInfo = nil
        voucher = VoucherThangForm()
        applyGiaRiengToExistingItems()
        let khId = kh.id
        let loaiDon = phanLoai
        Task {
            async let info = APIClient.shared.getKhachHangInfo(khachHangId: khId)
            async let vc = VoucherThangForm.tai(khachHangId: khId, phanLoai: loaiDon)
            // Chờ cả hai rồi hiện một lượt: nút voucher chen vào sau sẽ đẩy hàng món gợi ý chạy dưới ngón tay.
            let kq = await (info, vc)
            guard selectedKhach?.id == khId else { return }   // đã chọn khách khác trong lúc tải
            khachInfo = kq.0
            voucher = kq.1
            if voucherGiamGia != nil {
                VoiceAnnouncer.say("Khách có voucher", sound: "khach_co_voucher")
            }
        }
    }

    private func clearKhach() {
        selectedKhach = nil
        showEditKhachHang = false
        khachInfo = nil
        voucher = VoucherThangForm()
        tenKhach = ""
        sdt = ""
        diaChi = ""
    }

    private func beginEditKhach() {
        guard let kh = selectedKhach else { return }
        editTen = kh.ten
        editVoucher = kh.duocNhanVoucher
        editPhoneRows = kh.phones.map { EditContactRow(id: $0.id, value: $0.soDienThoai, isDefault: $0.isDefault) }
        editAddressRows = kh.addresses.map { EditContactRow(id: $0.id, value: $0.diaChi, isDefault: $0.isDefault) }
        ensureSingleDefault(&editPhoneRows)
        ensureSingleDefault(&editAddressRows)
        editError = nil
        showEditKhachHang = true
    }

    /// Đảm bảo luôn có đúng 1 dòng mặc định (dòng đầu nếu server chưa đánh dấu, hoặc sau khi xoá
    /// dòng đang là mặc định) — thay quy tắc cũ "dòng đầu luôn là mặc định" bằng chọn tay qua nút sao.
    private func ensureSingleDefault(_ rows: inout [EditContactRow]) {
        guard !rows.isEmpty, !rows.contains(where: { $0.isDefault }) else { return }
        rows[0].isDefault = true
    }

    /// Lọc dòng trống rồi build DTO, ép dòng đầu còn lại làm mặc định nếu chưa dòng nào được chọn
    /// (phòng hờ — UI luôn giữ đúng 1 dòng mặc định, đây chỉ là an toàn khi lưu).
    private func buildContactDtos<T>(_ rows: [EditContactRow], _ makeDto: (EditContactRow) -> T) -> [T] {
        var kept = rows.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        if !kept.isEmpty, !kept.contains(where: { $0.isDefault }) {
            kept[0].isDefault = true
        }
        return kept.map(makeDto)
    }

    private func saveEditKhach() async {
        guard let kh = selectedKhach else { return }
        let tenMoi = editTen.trimmingCharacters(in: .whitespaces)
        guard !tenMoi.isEmpty else { editError = "Tên khách không được để trống."; return }

        editSaving = true
        editError = nil

        let phones = buildContactDtos(editPhoneRows) { KhachHangPhoneDto(id: $0.id, soDienThoai: $0.value.trimmingCharacters(in: .whitespaces), isDefault: $0.isDefault) }
        let addresses = buildContactDtos(editAddressRows) { KhachHangAddressDto(id: $0.id, diaChi: $0.value.trimmingCharacters(in: .whitespaces), isDefault: $0.isDefault) }

        // Giữ nguyên SĐT/địa chỉ đang gán cho đơn nếu dòng đó (theo Id) vẫn còn sau khi sửa — khớp
        // SaveKhachContactBtn_Click (Desktop): so previousPhoneId/previousAddrId theo Id, không theo text.
        let previousPhoneId = kh.phones.first(where: { $0.soDienThoai == sdt })?.id
        let previousAddrId  = kh.addresses.first(where: { $0.diaChi == diaChi })?.id

        let payload = KhachHangDto(
            id: kh.id, ten: tenMoi, tenHienThi: kh.tenHienThi, soDu: kh.soDu, duocNhanVoucher: editVoucher,
            phones: phones, addresses: addresses, facebookThreadId: kh.facebookThreadId
        )
        let result = await APIClient.shared.updateKhachHang(payload)
        editSaving = false
        if result.success, let updated = result.khach {
            selectedKhach = updated
            tenKhach = updated.ten
            sdt = updated.phones.first(where: { $0.id == previousPhoneId })?.soDienThoai
                ?? updated.phones.first?.soDienThoai ?? ""
            diaChi = updated.addresses.first(where: { $0.id == previousAddrId })?.diaChi
                ?? updated.addresses.first?.diaChi ?? ""
            showEditKhachHang = false
            applyGiaRiengToExistingItems()
        } else {
            editError = result.message ?? "Lưu thất bại."
        }
    }

    private func applyGiaRiengToExistingItems() {
        let map = giaRiengMap
        guard !map.isEmpty else { return }
        var changed: [String] = []
        for i in items.indices {
            if let gia = map[items[i].sanPhamBienTheId], gia != items[i].donGia {
                changed.append("\(items[i].tenSanPham): \(HoaDonFormatting.money(items[i].donGia)) → \(HoaDonFormatting.money(gia))")
                items[i].donGia = gia
            }
        }
        guard !changed.isEmpty else { return }
        giaRiengBanner = changed.joined(separator: "\n")
        recalcGiamGia()
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            giaRiengBanner = nil
        }
    }

    /// false = món không còn trong danh mục (đổi tên/ngừng bán) hoặc danh mục chưa tải được.
    @discardableResult
    private func quickAddFavorite(_ fav: KhachHangFavoriteItemDto) -> Bool {
        guard let sp = sanPhamList.first(where: { $0.ten == fav.tenSanPham }) else { return false }
        let bt = sp.bienThe.first(where: { $0.tenBienThe == fav.tenBienThe })
            ?? sp.bienThe.first(where: { $0.macDinh })
            ?? sp.bienThe.first
        guard let bt else { return false }
        var draft = DraftChiTiet(sanPhamBienTheId: bt.id, tenSanPham: sp.ten, tenBienThe: bt.tenBienThe, soLuong: 1, donGia: bt.giaBan)
        if let gia = giaRiengMap[bt.id], gia != bt.giaBan { draft.donGia = gia }
        items.append(draft)
        recalcGiamGia()
        return true
    }

    private func createNewKhach() async {
        let ten = newKhachTen.trimmingCharacters(in: .whitespaces)
        let sdtVal = newKhachSdt.trimmingCharacters(in: .whitespaces)
        let diaChiVal = newKhachDiaChi.trimmingCharacters(in: .whitespaces)
        guard !ten.isEmpty else { newKhachError = "Vui lòng nhập tên khách."; return }
        guard !diaChiVal.isEmpty else { newKhachError = "Vui lòng nhập địa chỉ."; return }

        newKhachSaving = true
        newKhachError = nil
        // Khách không cho SĐT thì để trống hẳn (server chấp nhận Phones rỗng) — không ép nhập
        // đại số giả để qua validate. Nếu CÓ nhập, server sẽ tự chặn nếu sai định dạng.
        let body = KhachHangCreateRequest(
            ten: ten, duocNhanVoucher: newKhachVoucher,
            phones: sdtVal.isEmpty ? [] : [KhachHangPhoneDto(soDienThoai: sdtVal, isDefault: true)],
            addresses: [KhachHangAddressDto(diaChi: diaChiVal, isDefault: true)]
        )
        let result = await APIClient.shared.createKhachHang(body)
        newKhachSaving = false
        if result.success, let khach = result.khach {
            selectKhach(khach)
            showNewKhachForm = false
            newKhachTen = ""; newKhachSdt = ""; newKhachDiaChi = ""; newKhachVoucher = false
        } else {
            newKhachError = result.message ?? "Tạo khách thất bại."
        }
    }

    private func save(daHoiVoucher: Bool = false) async {
        guard !items.isEmpty else { errorMessage = "Chưa có món nào."; return }
        if phanLoai == "Tại Chỗ" && tenBan.trimmingCharacters(in: .whitespaces).isEmpty {
            errorMessage = "Đơn tại chỗ phải chọn bàn trước khi lưu."
            return
        }
        // Khớp HoaDonCrudService (backend chặn từ 14/10): Mua hộ phải biết shipper nào lấy hàng.
        if phanLoai == "Mh" && selectedKhach == nil {
            errorMessage = "Đơn Mua hộ phải chọn shipper trước khi lưu."
            khachSearchFocused = true
            return
        }
        if phanLoai == "Ship", diaChi.trimmingCharacters(in: .whitespaces).isEmpty,
           let kh = selectedKhach, kh.addresses.count > 1 {
            showAddressPicker = true
            return
        }
        if !daHoiVoucher, let hoi = voucher.hoi, let mat = voucher.phanMat(khiGiam: giamVoucher) {
            let cau = hoi.cau(ten: selectedKhach?.tenHienThiUuTien ?? "khách", tien: HoaDonFormatting.money(mat))
            // Hộp chọn địa chỉ / "Còn món chưa chọn" vừa bấm phải đóng hẳn thì hộp này mới hiện được.
            cauHoiVoucher = nil
            try? await Task.sleep(nanoseconds: 400_000_000)
            cauHoiVoucher = cau
            return
        }
        saving = true
        errorMessage = nil

        let chiTietDtos = items.map { item in
            ChiTietHoaDonCreateDto(
                id: item.id,
                sanPhamBienTheId: item.sanPhamBienTheId,
                soLuong: item.soLuong,
                donGia: item.donGia,
                tenSanPham: item.tenSanPham,
                tenBienThe: item.tenBienThe,
                toppingText: item.toppingText.isEmpty ? nil : item.toppingText,
                noteText: item.noteText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : item.noteText
            )
        }
        let toppingDtos = items.flatMap { item in
            item.toppings.filter { $0.soLuong > 0 }.map { t in
                ChiTietHoaDonToppingCreateDto(chiTietHoaDonId: item.id, toppingId: t.toppingId, ten: t.ten, soLuong: t.soLuong, gia: t.gia)
            }
        }
        var body = HoaDonFullCreateRequest(
            phanLoai: phanLoai,
            maHoaDon: presetMaHoaDon?.isEmpty == false ? presetMaHoaDon : nil,
            tenBan: phanLoai == "Tại Chỗ" ? tenBan.trimmingCharacters(in: .whitespaces) : nil,
            khachHangId: selectedKhach?.id,
            tenKhachHangText: tenKhach.trimmingCharacters(in: .whitespaces).isEmpty ? nil : tenKhach,
            soDienThoaiText: sdt.trimmingCharacters(in: .whitespaces).isEmpty ? nil : sdt,
            diaChiText: diaChi.trimmingCharacters(in: .whitespaces).isEmpty ? nil : diaChi,
            ghiChu: ghiChuDon.trimmingCharacters(in: .whitespaces).isEmpty ? nil : ghiChuDon,
            giamGia: giamGia,
            chiTietHoaDons: chiTietDtos,
            chiTietHoaDonToppings: toppingDtos
        )
        if phanLoai == "App", let k = presetKhachStore {
            body.khachPhone = k.khachPhone
            body.khachTen = k.khachTen
            body.khachDiaChi = k.khachDiaChi
            body.khachLat = k.khachLat
            body.khachLong = k.khachLong
        }
        if giamVoucher > 0 { body.apVoucherThang = true }

        let result = await APIClient.shared.createHoaDonFull(body)
        saving = false
        if result.success, let id = result.id {
            dismiss()
            onCreated(id)
        } else {
            errorMessage = result.message ?? "Tạo hoá đơn thất bại."
        }
    }
}

// ══════════════════════════════════════════════
// Model nháp cho món đang thêm/sửa trong form
// ══════════════════════════════════════════════

struct DraftTopping: Identifiable, Hashable {
    let toppingId: String
    let ten: String
    let gia: Double
    var soLuong: Int
    var id: String { toppingId }
}

struct DraftChiTiet: Identifiable {
    var id: String = UUID().uuidString
    var sanPhamBienTheId: String
    var tenSanPham: String
    var tenBienThe: String
    var soLuong: Int
    var donGia: Double
    var noteText: String = ""
    var toppings: [DraftTopping] = []

    var toppingTien: Double { toppings.reduce(0) { $0 + $1.gia * Double($1.soLuong) } }
    var thanhTien: Double { donGia * Double(soLuong) + toppingTien }
    var toppingText: String {
        toppings.filter { $0.soLuong > 0 }
            .map { $0.soLuong > 1 ? "\($0.ten) x\($0.soLuong)" : $0.ten }
            .joined(separator: ", ")
    }
}

/// Chuẩn hoá chuỗi tìm món — khớp StringHelper.MyNormalizeText (Desktop/Backend): hạ chữ thường,
/// bỏ dấu (đ/Đ → d/D riêng vì không tách được qua NFD), bỏ ký tự không phải chữ/số/khoảng trắng,
/// gộp nhiều khoảng trắng liên tiếp. Dùng chung với TimKiem (SanPhamMatchHelper.Search: Contains
/// đơn giản trên TimKiem) để "cfk" khớp được "Cà Phê Kem" nếu sản phẩm có VietTat="cfk".
private enum SanPhamSearch {
    static func normalize(_ s: String) -> String {
        let ascii = BillTextBuilder.toAsciiNoDiacritics(s, upper: false)
        let filtered = ascii.filter { $0.isLetter || $0.isNumber || $0 == " " }
        return filtered
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }
}

// ══════════════════════════════════════════════
// Panel chọn/sửa món — chọn sản phẩm → size/topping/số lượng/ghi chú → thêm hoặc lưu. Nhúng THẲNG
// vào monCard (KHÔNG mở sheet riêng) — mở sheet lồng trên sheet "Tạo đơn" vẫn tạo cảm giác 2 màn
// hình dù nội dung bên trong đã gộp list+cấu hình vào 1 khối.
// ══════════════════════════════════════════════

struct ProductPickerPanel: View {
    let sanPhamList: [SanPhamDto]
    let toppingList: [ToppingDto]
    let giaRiengMap: [String: Double]
    let editingItem: DraftChiTiet?
    var autoFocusSearchOnAppear: Bool = true
    let onAdd: (DraftChiTiet) -> Void
    let onSaveEdit: ((DraftChiTiet) -> Void)?
    let onDelete: (() -> Void)?
    let onClose: () -> Void

    @State private var searchText = ""
    @State private var picking: SanPhamBienTheDto?
    @State private var pickingSanPham: SanPhamDto?
    @State private var soLuong = 1
    @State private var donGia: Double = 0
    @State private var noteText = ""
    @State private var toppingQty: [String: Int] = [:]
    /// 0 = tab Ghi chú, 1 = tab Topping.
    @State private var detailTab = 0
    @FocusState private var searchFocused: Bool

    private let quickNoteGroups: [(title: String, notes: [String])] = [
        ("Đường", ["Không đường", "Ít ngọt", "Ngọt", "Nhiều ngọt", "Đường riêng", "Đắng"]),
        ("Đá", ["Không đá", "Ít đá", "Vừa đá", "Nhiều đá", "Đá riêng", "Chua"]),
        ("Trà", ["Không trà", "Trà nóng", "Trà đá", "Chỉ TCĐĐ"]),
        ("Khác", ["Size L", "Size XL", "Sài gòn", "Chỉ TCOL", "Chỉ TCT"]),
    ]

    /// Khớp SanPhamMatchHelper.Search (Desktop): Contains đơn giản trên TimKiem (đã token hoá sẵn ở
    /// server — tên không dấu, tên liền không cách, viết tắt tự nhận diện, VietTat tự đặt tay), KHÔNG
    /// so trực tiếp `ten` có dấu (bỏ sót các kiểu gõ tắt như "cfk" cho "Cà Phê Kem" nếu chỉ so `ten`).
    private var filteredProducts: [SanPhamDto] {
        let keyword = SanPhamSearch.normalize(searchText)
        guard !keyword.isEmpty else { return sanPhamList }
        return sanPhamList
            .filter { ($0.timKiem ?? "").contains(keyword) }
            .sorted { $0.thuTu > $1.thuTu }
    }

    private var activeNotes: Set<String> {
        Set(noteText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    private var toppingCount: Int { toppingQty.values.reduce(0) { $0 + $1 } }

    /// Thành tiền tạm tính của dòng đang cấu hình (chưa thêm vào đơn) — khớp DraftChiTiet.thanhTien.
    private var thanhTienDraft: Double {
        let toppingTien = toppingQty.reduce(0.0) { sum, kv in
            guard let top = toppingList.first(where: { $0.id == kv.key }) else { return sum }
            return sum + top.gia * Double(kv.value)
        }
        return donGia * Double(soLuong) + toppingTien
    }

    /// Ô nhập đơn giá hiện theo NGHÌN (vd donGia=25000 -> hiện "25") — donGia thật (VNĐ) không đổi,
    /// chỉ đổi CÁCH HIỂN THỊ/NHẬP cho gọn.
    private var donGiaNghinBinding: Binding<Double> {
        Binding(get: { donGia / 1000 }, set: { donGia = $0 * 1000 })
    }

    /// Nhúng trực tiếp trong monCard, KHÔNG NavigationStack/sheet riêng — cùng cuộn với phần còn lại
    /// của form "Tạo đơn" nên chỉ còn đúng 1 sheet duy nhất. Ô tìm luôn hiện (kể cả sau khi đã chọn
    /// món, để đổi món không cần nút riêng), gõ tìm hiện dropdown kết quả bên dưới (KHÔNG liệt kê cả
    /// catalog — danh sách món quá dài để cuộn hết), chọn 1 món thì dropdown ẩn đi còn phần cấu hình
    /// số lượng/đơn giá/ghi chú/topping hiện ngay bên dưới.
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if editingItem == nil && pickingSanPham == nil {
                TextField("Tìm món để thêm...", text: $searchText)
                    .textFieldStyle(.oNhap)
                    .focused($searchFocused)
                    .onSubmit {
                        if let first = filteredProducts.first(where: { !$0.bienThe.isEmpty }) {
                            selectProduct(first)
                        }
                    }
                if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    productListSection
                }
            }

            if let pickingSanPham, let picking {
                configSection(pickingSanPham, picking)
            }
        }
        .padding(12)
        .background(editingItem != nil ? Color.orange.opacity(0.15) : Color.brandPrimary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onAppear {
            preloadEditing()
            if editingItem == nil && autoFocusSearchOnAppear { searchFocused = true }
        }
        // Đang sửa món có sẵn (onSaveEdit != nil) — áp mọi chỉnh sửa vào items[] ngay khi thay đổi,
        // khỏi cần bấm "Lưu" trong panel rồi lại bấm "Lưu thay đổi" ở cuối form mới ghi nhận. Không
        // áp cho món MỚI (onSaveEdit nil) — món nửa vời chưa cấu hình xong không nên lọt vào đơn.
        .onChange(of: soLuong) { _ in liveSyncIfEditing() }
        .onChange(of: donGia) { _ in liveSyncIfEditing() }
        .onChange(of: noteText) { _ in liveSyncIfEditing() }
        .onChange(of: toppingQty) { _ in liveSyncIfEditing() }
        .onChange(of: picking?.id) { _ in liveSyncIfEditing() }
    }

    private func liveSyncIfEditing() {
        guard let onSaveEdit, let editingItem, let sp = pickingSanPham, let bt = picking else { return }
        let toppings = toppingList.compactMap { top -> DraftTopping? in
            let qty = toppingQty[top.id] ?? 0
            guard qty > 0 else { return nil }
            return DraftTopping(toppingId: top.id, ten: top.ten, gia: top.gia, soLuong: qty)
        }
        // Giữ nguyên id gốc — DraftChiTiet.id mặc định tự sinh UUID mới mỗi lần khởi tạo, nếu để
        // vậy thì mỗi lần sync (mỗi keystroke ghi chú) sẽ đổi identity của dòng trong ForEach, làm
        // SwiftUI coi như xoá/thêm dòng mới thay vì cập nhật tại chỗ.
        onSaveEdit(DraftChiTiet(
            id: editingItem.id, sanPhamBienTheId: bt.id, tenSanPham: sp.ten, tenBienThe: bt.tenBienThe,
            soLuong: soLuong, donGia: donGia, noteText: noteText, toppings: toppings
        ))
    }

    private var productListSection: some View {
        LazyVStack(spacing: 0) {
            ForEach(filteredProducts.prefix(30)) { sp in
                let sizeL = sp.bienThe.first { $0.tenBienThe == "Size L" }
                let sizeXL = sp.bienThe.first { $0.tenBienThe == "Size XL" }
                HStack {
                    Button { selectProduct(sp) } label: {
                        Text(sp.ten)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(sp.bienThe.isEmpty)

                    if let sizeL {
                        Button {
                            selectProduct(sp, variant: sizeL)
                        } label: {
                            Text("L \(HoaDonFormatting.moneyShort(sizeL.giaBan).uppercased())")
                                .font(.caption.bold())
                                .foregroundColor(.brandPrimary)
                        }
                        .buttonStyle(.plain)
                    }

                    if let sizeXL {
                        Button {
                            selectProduct(sp, variant: sizeXL)
                        } label: {
                            Text("XL \(HoaDonFormatting.moneyShort(sizeXL.giaBan).uppercased())")
                                .font(.caption.bold())
                                .foregroundColor(.brandPrimary)
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 6)
                    }
                }
                .padding(.vertical, 8)
                Divider()
            }
        }
    }

    private func selectProduct(_ sp: SanPhamDto) {
        guard let bt = sp.bienThe.first(where: { $0.macDinh }) ?? sp.bienThe.first else { return }
        addDefaultDraft(sp, bt)
    }

    private func selectProduct(_ sp: SanPhamDto, variant: SanPhamBienTheDto) {
        addDefaultDraft(sp, variant)
    }

    /// Chọn món = thêm ngay vào đơn với cấu hình mặc định (số lượng 1, giá gốc/giá riêng, chưa
    /// ghi chú/topping) — khớp yêu cầu "chọn xong là thêm", không cần bấm "Xong" riêng. Panel quay
    /// lại search NGAY sau đó (không tự mở chế độ sửa) — chọn liên tiếp nhiều món phổ biến hơn
    /// hẳn việc cần sửa ngay; muốn sửa (size/số lượng/ghi chú/topping) thì tự bấm vào dòng món.
    private func addDefaultDraft(_ sp: SanPhamDto, _ bt: SanPhamBienTheDto) {
        onAdd(DraftChiTiet(
            sanPhamBienTheId: bt.id, tenSanPham: sp.ten, tenBienThe: bt.tenBienThe,
            soLuong: 1, donGia: giaRiengMap[bt.id] ?? bt.giaBan, noteText: "", toppings: []
        ))
        pickingSanPham = nil
        picking = nil
        searchText = ""
        searchFocused = true
    }

    private func configSection(_ sp: SanPhamDto, _ bt: SanPhamBienTheDto) -> some View {
        // Size L/XL không cho sửa giá tay — chỉ Size Chuẩn mới sửa được.
        let khoaSuaGia = ["Size L", "Size XL"].contains(bt.tenBienThe)
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(sp.ten).font(.headline)
                Spacer()
                // Chọn món = thêm vào đơn NGAY (xem selectProduct), mọi chỉnh sửa sau đó (size/số
                // lượng/ghi chú/topping) tự áp live vào items[] qua liveSyncIfEditing() — không còn
                // bước "Xong" xác nhận riêng. Đổi ý thì "Bỏ chọn" xoá hẳn món khỏi đơn, "Đóng" chỉ
                // gập panel lại, món vẫn giữ nguyên trong đơn.
                Button("Bỏ chọn") {
                    onDelete?()
                    onClose()
                }
                .font(.caption)
                .foregroundColor(.dangerColor)
                Spacer().frame(width: 20)
                Button("Đóng") { onClose() }
                    .font(.subheadline)
            }

            if sp.bienThe.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sp.bienThe.sorted(by: { $0.giaBan < $1.giaBan })) { variant in
                            let active = variant.id == bt.id
                            // Button(String title) { } rồi chain modifier KHÔNG cho vùng chạm đáng tin
                            // — vùng chạm thật co về bounding box CHỮ, bấm trúng phần đệm/nền quanh chip
                            // thì trượt (xác nhận qua test thật bên AppDatHangIOS, cùng 1 mẫu code port
                            // từ đây sang). Dùng label closure riêng, .contentShape() NGAY TRONG label,
                            // .buttonStyle(.plain) áp SAU CÙNG ở ngoài Button.
                            Button {
                                picking = variant
                                // Khớp resetDetailState (chọn sản phẩm MỚI) — đổi size cũng phải tự
                                // áp Giá riêng nếu có, tránh đổi qua đổi lại size ra giá không nhất
                                // quán với giá gốc trên hoá đơn.
                                donGia = giaRiengMap[variant.id] ?? variant.giaBan
                            } label: {
                                Text("\(variant.tenBienThe.replacingOccurrences(of: "Size ", with: "")) \(HoaDonFormatting.moneyShort(variant.giaBan))")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(active ? Color.brandPrimary : Color.textMuted.opacity(0.12))
                                    .foregroundColor(active ? .white : .primary)
                                    .clipShape(Capsule())
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if giaRiengMap[bt.id] == donGia {
                Text("Giá riêng").font(.caption2.bold()).foregroundColor(.pinkColor)
            }

            // Số lượng/đơn giá/thành tiền chung 1 hàng thay vì xếp chồng — nhìn thấy ngay thành tiền
            // của dòng đang cấu hình mà không cần thêm vào đơn rồi mới biết.
            GeometryReader { geo in
                let spacing: CGFloat = 8
                let unit = (geo.size.width - spacing * 2) / 3.3
                HStack(spacing: spacing) {
                    HStack(spacing: 4) {
                        Button {
                            if soLuong > 1 { soLuong -= 1 }
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.system(size: 20))
                        }
                        .disabled(soLuong <= 1)
                        Text("\(soLuong)").font(.subheadline.bold()).frame(minWidth: 16)
                        Button {
                            if soLuong < 50 { soLuong += 1 }
                        } label: {
                            Image(systemName: "plus.circle.fill").font(.system(size: 20))
                        }
                        .disabled(soLuong >= 50)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.brandPrimary)
                    .frame(width: unit, alignment: .leading)

                    HStack(spacing: 4) {
                        Button {
                            donGia = max(0, donGia - 5000)
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.system(size: 20))
                        }
                        .disabled(donGia <= 0 || khoaSuaGia)
                        // Hiện theo NGHÌN (vd "25" thay vì "25.000") cho gọn, đủ chỗ hiện hết số
                        // không bị cắt "25.0..." như field rộng cũ — donGia thật vẫn full VNĐ.
                        TextField("0", value: donGiaNghinBinding, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.oNhap)
                            .disabled(khoaSuaGia)
                        Button {
                            donGia += 5000
                        } label: {
                            Image(systemName: "plus.circle.fill").font(.system(size: 20))
                        }
                        .disabled(khoaSuaGia)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.brandPrimary)
                    .frame(width: unit * 1.3, alignment: .center)

                    Text(HoaDonFormatting.money(thanhTienDraft))
                        .font(.subheadline.bold())
                        .foregroundColor(.brandPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: unit, alignment: .trailing)
                }
            }
            .frame(height: 34)

            // Ghi chú/Topping đặt ngang hàng qua tab thay vì xếp chồng — đỡ cuộn dài khi có nhiều
            // topping. Tab "Ghi chú" trước vì hầu như món nào cũng cần chỉnh đường/đá, topping
            // chỉ áp dụng một số món.
            if !toppingList.isEmpty {
                Picker("", selection: $detailTab) {
                    Text("Ghi chú").tag(0)
                    Text("Topping\(toppingCount > 0 ? " (\(toppingCount))" : "")").tag(1)
                }
                .pickerStyle(.segmented)
            }

            if detailTab == 1 && !toppingList.isEmpty {
                toppingSection
            } else {
                noteSection
            }
        }
    }

    private var toppingSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(toppingList.sorted(by: { $0.gia > $1.gia })) { top in
                HStack {
                    Text(top.ten)
                    Spacer()
                    Text(HoaDonFormatting.money(top.gia)).font(.caption).foregroundColor(.textMuted)
                    Stepper(value: Binding(
                        get: { toppingQty[top.id] ?? 0 },
                        set: { toppingQty[top.id] = $0 }
                    ), in: 0...20) {
                        Text("\(toppingQty[top.id] ?? 0)").font(.system(size: 17, weight: .bold))
                    }
                    .fixedSize()
                }
            }
        }
    }

    /// Nhãn rút gọn cho nút — vẫn toggle đúng ghi chú đầy đủ (activeNotes/noteText không đổi). Chỉ
    /// rút "Không" → "Ko", còn lại giữ nguyên chữ đầy đủ theo yêu cầu.
    private static let shortNoteLabels: [String: String] = [
        "Không đường": "Ko đường", "Không đá": "Ko đá", "Không trà": "Ko trà",
    ]

    /// Lưới 4 cột (Đường/Đá/Trà/Khác cùng 1 hàng), mỗi nhóm xếp DỌC bên trong cột — khớp bố cục
    /// HoaDonEditWindow.xaml bên Desktop mà nhân viên đã quen mắt. Chip cao + cách nhau rộng hơn để
    /// dễ bấm trúng bằng ngón tay.
    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Ghi chú món...", text: $noteText)
                .textFieldStyle(.oNhap)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: 4), spacing: 10) {
                ForEach(quickNoteGroups, id: \.title) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.title).font(.caption2).foregroundColor(.textMuted)
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(group.notes, id: \.self) { note in
                                let active = activeNotes.contains(note)
                                // minHeight 44 = ngưỡng tối thiểu Apple HIG cho vùng chạm (34 cũ nhỏ
                                // hơn hẳn). Label closure riêng + .contentShape() NGAY TRONG label,
                                // .buttonStyle(.plain) áp SAU CÙNG — Button(String title){} chain thẳng
                                // modifier KHÔNG cho vùng chạm đáng tin, xác nhận qua test thật bên
                                // AppDatHangIOS (cùng 1 mẫu code port từ đây sang).
                                Button {
                                    toggleNote(note)
                                } label: {
                                    Text(Self.shortNoteLabels[note] ?? note)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 6)
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .background(active ? Color.brandPrimary : Color.textMuted.opacity(0.1))
                                        .foregroundColor(active ? .white : .textMuted)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private func toggleNote(_ note: String) {
        var notes = noteText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let idx = notes.firstIndex(of: note) { notes.remove(at: idx) } else { notes.append(note) }
        noteText = notes.joined(separator: ", ")
    }

    private func preloadEditing() {
        guard let editingItem else { return }
        guard let sp = sanPhamList.first(where: { $0.bienThe.contains { $0.id == editingItem.sanPhamBienTheId } }) else { return }
        pickingSanPham = sp
        picking = sp.bienThe.first { $0.id == editingItem.sanPhamBienTheId }
        soLuong = editingItem.soLuong
        donGia = editingItem.donGia
        noteText = editingItem.noteText
        toppingQty = Dictionary(uniqueKeysWithValues: editingItem.toppings.map { ($0.toppingId, $0.soLuong) })
        detailTab = toppingQty.values.contains(where: { $0 > 0 }) ? 1 : 0
    }
}

/// Phát file giọng Google TTS đã tải sẵn (Sources/Sounds), không cần mạng; thiếu file thì đọc bằng giọng iOS.
enum VoiceAnnouncer {
    private static let synthesizer = AVSpeechSynthesizer()
    private static var player: AVAudioPlayer?

    static func say(_ text: String, sound: String? = nil) {
        if let sound, let url = Bundle.main.url(forResource: sound, withExtension: "mp3") {
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            player = try? AVAudioPlayer(contentsOf: url)
            if player?.play() == true { return }
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "vi-VN")
        synthesizer.speak(utterance)
    }
}
