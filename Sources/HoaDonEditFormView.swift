import SwiftUI

/// Sửa hoá đơn đã có — tái dùng ProductPickerPanel/DraftChiTiet + toàn bộ luồng chọn/sửa/tạo khách
/// hàng từ HoaDonCreateFormView (copy có chủ đích, không tách chung — 2 form khác nhau đủ nhiều chỗ
/// nhỏ nhặt là dễ vỡ nếu ép dùng chung 1 component). Gửi PUT /api/HoaDon/{id} cùng shape body với
/// tạo mới (HoaDonCrudService.UpdateAsync xoá sạch ChiTietHoaDons/Toppings cũ rồi AddAsync lại từ
/// dto — khớp cách Desktop HoaDonEditWindow.Save ghi đè toàn bộ chứ không diff từng dòng).
struct HoaDonEditFormView: View {
    let hoaDonId: String
    let onUpdated: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var loading = true
    @State private var loadError: String?
    @State private var originalGhiChu: String?

    @State private var phanLoai = ""
    @State private var tenBan = ""
    @State private var items: [DraftChiTiet] = []
    @State private var pickerTarget: PickerTarget? = PickerTarget(itemId: nil)
    @State private var sanPhamList: [SanPhamDto] = []
    @State private var toppingList: [ToppingDto] = []
    @State private var giaRiengList: [KhachHangGiaBanDto] = []
    @State private var unmatchedNames: [String] = []

    // Khách hàng — copy nguyên luồng từ HoaDonCreateFormView.
    @State private var selectedKhach: KhachHangDto?
    @State private var tenKhach = ""
    @State private var sdt = ""
    @State private var diaChi = ""
    @State private var khachSearchText = ""
    @FocusState private var khachSearchFocused: Bool
    @State private var khachSearchResults: [KhachHangDto] = []
    @State private var khachSearchTask: Task<Void, Never>?
    @State private var khachInfo: KhachHangInfoDto?
    @State private var showEditKhachHang = false
    @State private var showNewKhachForm = false
    @State private var newKhachTen = ""
    @State private var newKhachSdt = ""
    @State private var newKhachDiaChi = ""
    @State private var newKhachVoucher = false
    @State private var newKhachSaving = false
    @State private var newKhachError: String?
    @State private var editTen = ""
    @State private var editPhoneRows: [EditContactRow] = []
    @State private var editAddressRows: [EditContactRow] = []
    @State private var editVoucher = false
    @State private var editSaving = false
    @State private var editError: String?

    /// Phần nhân viên giảm tay — voucher tháng tách riêng ở `voucher`.
    @State private var giamGia: Double = 0
    /// Voucher tháng của khách, áp/gỡ ngay ở đây (01/01/2027), cùng nút với màn Tạo đơn.
    @State private var voucher = VoucherThangForm()
    @State private var cauHoiVoucher: String?
    /// Đơn mang voucher mà màn này không tách riêng ra được (voucher khách tự chọn trong app, voucher áp từ tháng trước, hỏi máy chủ
    /// không được) hoặc loại đơn không áp hộ: không hiện nút, lưu y như trước, không đụng tới voucher.
    @State private var khongDungVoucher = false
    @State private var daThu: Double = 0

    @State private var saving = false
    @State private var errorMessage: String?
    @State private var showDiscardConfirm = false

    /// Snapshot dữ liệu ngay sau load() — so với currentSnapshot để biết người dùng đã sửa gì chưa,
    /// đổi màu nút Lưu gây chú ý (nil trong lúc đang tải/lỗi thì hasChanges luôn false).
    @State private var initialSnapshot: FormSnapshot?

    private struct ItemSnapshot: Equatable {
        let sanPhamBienTheId: String
        let soLuong: Int
        let donGia: Double
        let noteText: String
        let toppings: [DraftTopping]
    }

    private struct FormSnapshot: Equatable {
        let tenBan: String
        let khachId: String?
        let sdt: String
        let diaChi: String
        let giamGia: Double
        let apVoucher: Bool
        let items: [ItemSnapshot]
    }

    private var currentSnapshot: FormSnapshot {
        FormSnapshot(
            tenBan: tenBan,
            khachId: selectedKhach?.id,
            sdt: sdt,
            diaChi: diaChi,
            giamGia: giamGia,
            apVoucher: voucher.bat,
            items: items.map {
                ItemSnapshot(sanPhamBienTheId: $0.sanPhamBienTheId, soLuong: $0.soLuong,
                             donGia: $0.donGia, noteText: $0.noteText, toppings: $0.toppings)
            }
        )
    }

    private var hasChanges: Bool {
        guard let initialSnapshot else { return false }
        return currentSnapshot != initialSnapshot
    }

    private struct PickerTarget: Identifiable {
        let itemId: String?  // nil = thêm mới, có giá trị = sửa món có DraftChiTiet.id này
        var id: String { itemId ?? "new" }
    }

    private struct EditContactRow: Identifiable {
        var id: String
        var value: String
        var isDefault: Bool = false
    }

    private let banSlots = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "13", "Sân 1", "Sân 2"]
    private let discountPresets: [Double] = [0, 10_000, 20_000, 30_000, 40_000, 50_000, 60_000, 70_000, 80_000, 90_000, 100_000]

    private var tongTien: Double { items.reduce(0) { $0 + $1.thanhTien } }
    private var giamVoucher: Double { voucher.giam(tongTien: tongTien, giamGia: giamGia, daThu: daThu) }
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
            Group {
                if loading {
                    fullScreenLoading()
                } else if let loadError {
                    Text(loadError).foregroundColor(.dangerColor)
                } else {
                    ScrollView {
                        VStack(spacing: 14) {
                            if let errorMessage {
                                Text(errorMessage).foregroundColor(.dangerColor).font(.footnote)
                            }
                            if !unmatchedNames.isEmpty {
                                Text("Không ghép được với thực đơn hiện tại: \(unmatchedNames.joined(separator: ", ")).\nLưu ở đây sẽ làm mất phần này nên đã khoá nút Lưu — sửa đơn này trên máy quầy.")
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
                    .disabled(saving)
                    .overlay { if saving { ProgressView() } }
                    // safeAreaInset (không phải VStack + Button sibling) để hợp tác đúng với
                    // keyboard avoidance — sibling VStack từng làm nút Lưu nhấp nháy mỗi lần gõ
                    // phím vì ScrollView bên trong NavigationStack và VStack ngoài cùng tranh nhau
                    // né bàn phím.
                    .safeAreaInset(edge: .bottom) {
                        Button {
                            Task { await save() }
                        } label: {
                            Text(saving ? "Đang lưu..." : (hasChanges ? "Lưu thay đổi" : "Lưu"))
                                .fontWeight(.bold)
                                .frame(maxWidth: .infinity)
                                // warningColor sáng, chữ trắng mặc định của borderedProminent khó
                                // đọc — ép đen khi đang ở trạng thái highlight này.
                                .foregroundColor(hasChanges && !saving ? .black : .white)
                        }
                        .buttonStyle(.borderedProminent)
                        // Đổi màu warningColor khi có sửa đổi chưa lưu để gây chú ý, so với
                        // brandPrimary mặc định lúc chưa đụng gì tới hoá đơn.
                        .tint(hasChanges ? .warningColor : .brandPrimary)
                        .controlSize(.large)
                        .buttonBorderShape(.roundedRectangle(radius: 14))
                        .disabled(saving || items.isEmpty || !unmatchedNames.isEmpty)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                        // Color(.systemBackground) thay vì .background(.bar) — Material vẽ lại theo
                        // thời gian thực nên nhấp nháy mỗi lần view re-render (sửa bàn/khách/món/giảm
                        // giá đều đổi state cả màn hình), màu đặc không có vấn đề này.
                        .background(Color.appNen)
                    }
                }
            }
            .navigationTitle("Sửa hoá đơn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        if hasChanges { showDiscardConfirm = true } else { dismiss() }
                    }
                    .disabled(saving)
                }
            }
        }
        // Có thay đổi chưa lưu (nút Lưu đang vàng) thì chặn vuốt xuống để đóng — bắt phải bấm
        // "Đóng" (rơi vào confirmationDialog xác nhận huỷ) hoặc bấm "Lưu" tường minh.
        .interactiveDismissDisabled(hasChanges)
        .popupHost { host in
            host.confirmationDialog("Huỷ thay đổi chưa lưu?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
                Button("Thoát không lưu", role: .destructive) { dismiss() }
                Button("Tiếp tục sửa", role: .cancel) {}
            }
        }
        .hoiVoucherDu($cauHoiVoucher, voucher: $voucher) { Task { await save(daHoiVoucher: true) } }
        .task { await load() }
    }

    // ══════════════════════════════════════════════
    // Bàn
    // ══════════════════════════════════════════════

    private var tenBanCard: some View {
        DetailCard {
            Text("Số bàn").font(.headline)
            chipsRow(banSlots, active: tenBan) { tenBan = $0 }
        }
    }

    // ══════════════════════════════════════════════
    // Khách hàng (copy 1:1 từ HoaDonCreateFormView)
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

            if voucher.hienNut(tongTien: tongTien, giamGia: giamGia, daThu: daThu) {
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

            if items.isEmpty {
                Text("Chưa có món nào").foregroundColor(.textMuted).font(.subheadline)
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider() }
                    draftItemRow(item, index: index)
                }
            }

            // Ô tìm món luôn hiện sẵn (không ẩn sau nút "Thêm món") — khớp form Tạo đơn.
            if let pickerTarget {
                // Trỏ món đang sửa theo id, không theo số thứ tự: xoá dòng (nút thùng rác) khi panel
                // đang mở sửa làm số thứ tự cũ vượt mảng → văng "Index out of range" (crash 07/12/2026).
                let editingId = pickerTarget.itemId.flatMap { id in items.contains { $0.id == id } ? id : nil }
                Divider()
                ProductPickerPanel(
                    sanPhamList: sanPhamList,
                    toppingList: toppingList,
                    // Sửa đơn không tự áp giá riêng khi thêm/đổi món — giá riêng chỉ áp lúc tạo đơn mới.
                    giaRiengMap: [:],
                    editingItem: editingId.flatMap { id in items.first { $0.id == id } },
                    autoFocusSearchOnAppear: false,
                    onAdd: { draft in
                        items.append(draft)
                        // KHÔNG tự mở panel sửa món vừa thêm — chọn liên tiếp nhiều món phổ biến
                        // hơn hẳn việc cần sửa ngay, panel tự quay về search (xem addDefaultDraft)
                        // để chọn món tiếp theo nhanh. Cần sửa thì tự bấm vào dòng món trong danh
                        // sách bên trên.
                    },
                    onSaveEdit: editingId.map { eid -> (DraftChiTiet) -> Void in
                        { draft in
                            guard let idx = items.firstIndex(where: { $0.id == eid }) else { return }
                            items[idx] = draft
                        }
                    },
                    onDelete: editingId.map { eid -> () -> Void in
                        { items.removeAll { $0.id == eid } }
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
                Text(HoaDonFormatting.money(item.thanhTien))
                    .font(.subheadline.bold())
                Button {
                    if pickerTarget?.itemId == item.id { pickerTarget = PickerTarget(itemId: nil) }
                    items.removeAll { $0.id == item.id }
                } label: {
                    Image(systemName: "trash").foregroundColor(.dangerColor).font(.caption)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { pickerTarget = PickerTarget(itemId: item.id) }
    }

    // ══════════════════════════════════════════════
    // Giảm giá + tổng kết
    // ══════════════════════════════════════════════

    private var discountCard: some View {
        DetailCard {
            IconLabel("Giảm giá", "tag").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(discountPresets, id: \.self) { v in
                        let active = giamGia == v
                        Button {
                            giamGia = min(v, tongTien)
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
                TextField("0", value: $giamGia, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 100)
                    .textFieldStyle(.oNhap)
                Text("đ")
            }
        }
    }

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

    private func load() async {
        async let d = APIClient.shared.getHoaDonDetail(hoaDonId)
        // Lấy cả món ĐÃ NGỪNG BÁN để ghép được dòng cũ của đơn; ô chọn món bên dưới vẫn chỉ hiện món đang bán.
        async let sp = APIClient.shared.getSanPhamListOrNil(includeNgungBan: true)
        async let tp = APIClient.shared.getToppingListOrNil()
        async let gr = APIClient.shared.getKhachHangGiaBanListOrNil()
        let (detailResult, spResult, tpResult, grResult) = await (d, sp, tp, gr)
        // Lượt bị huỷ (.task chạy lại) không ghi gì — xem HoaDonCreateFormView.loadCatalog() (07/12/2026).
        if Task.isCancelled { return }

        guard let detailResult else {
            loadError = "Không tải được hoá đơn."
            loading = false
            return
        }
        // Món/topping của đơn được dựng lại từ thực đơn — thiếu thực đơn mà vẫn mở form thì lưu sẽ XOÁ món/topping.
        guard let spResult, let tpResult else {
            loadError = "Không tải được thực đơn — đóng rồi mở lại đơn."
            loading = false
            return
        }
        sanPhamList = spResult.filter { !$0.ngungBan }
        toppingList = tpResult
        if let grResult { giaRiengList = grResult }

        phanLoai = detailResult.phanLoai ?? ""
        tenBan = detailResult.tenBan ?? ""
        daThu = detailResult.daThu
        originalGhiChu = detailResult.ghiChu
        tenKhach = detailResult.tenKhachHangText ?? ""
        sdt = detailResult.soDienThoaiText ?? ""
        diaChi = detailResult.diaChiText ?? ""

        // Dòng/topping không ghép được thì KHÔNG có trong `items` → lưu sẽ xoá chúng (backend ghi đè toàn bộ chi
        // tiết) → báo + khoá nút Lưu. Trước 09/12/2026 ghép theo TÊN nên món/topping đổi tên bị rơi âm thầm.
        var unmatched: [String] = []
        items = (detailResult.chiTietHoaDons ?? []).compactMap { ct -> DraftChiTiet? in
            guard let mon = Self.ghepMon(ct, thucDon: spResult) else {
                unmatched.append(ct.tenSanPham)
                return nil
            }
            let toppings: [DraftTopping]
            if let tps = ct.toppingDtos {
                toppings = Self.ghepTopping(tps, catalog: tpResult)
            } else {
                // Backend cũ chưa trả mã topping → ghép theo tên như trước.
                let (ds, thieu) = parseToppingText(ct.toppingText, catalog: tpResult)
                toppings = ds
                unmatched += thieu.map { "\($0) (topping của \(ct.tenSanPham))" }
            }
            return DraftChiTiet(
                sanPhamBienTheId: mon.bt.id, tenSanPham: mon.sp.ten, tenBienThe: mon.bt.tenBienThe,
                soLuong: ct.soLuong, donGia: ct.donGia, noteText: ct.noteText ?? "", toppings: toppings
            )
        }
        unmatchedNames = unmatched

        var vc = VoucherThangForm()
        if let khId = detailResult.khachHangId {
            let loaiDon = detailResult.phanLoai ?? ""
            async let kh = APIClient.shared.getKhachHangById(khId)
            async let vcDon = VoucherThangForm.tai(khachHangId: khId, phanLoai: loaiDon, hoaDonId: hoaDonId)
            let kq = await (kh, vcDon)
            if Task.isCancelled { return }
            if let kh = kq.0 {
                selectKhach(kh, overwriteContact: false)
                vc = kq.1
            }
        }
        khongDungVoucher = !VoucherThangForm.loaiDonApDuoc(detailResult.phanLoai ?? "")
            || (vc.daGiam == nil && detailResult.lyDoGiamGia?.hasPrefix("Voucher") == true)
        if khongDungVoucher { vc = VoucherThangForm() }
        voucher = vc
        // giamGia của đơn gồm cả voucher tháng → tách ra, ô Giảm giá chỉ còn phần giảm tay.
        giamGia = max(0, detailResult.giamGia - (vc.daGiam ?? 0))

        initialSnapshot = currentSnapshot
        loading = false
    }

    /// Ghép 1 dòng đơn với thực đơn: theo MÃ size trước (món đổi tên vẫn ghép được); backend cũ chưa trả mã thì
    /// mới theo tên như trước 09/12/2026.
    private static func ghepMon(_ ct: ChiTietHoaDonResponseDto, thucDon: [SanPhamDto]) -> (sp: SanPhamDto, bt: SanPhamBienTheDto)? {
        if let ma = ct.sanPhamBienTheId?.lowercased() {
            for sp in thucDon {
                if let bt = sp.bienThe.first(where: { $0.id.lowercased() == ma }) { return (sp, bt) }
            }
        }
        guard let sp = thucDon.first(where: { $0.ten == ct.tenSanPham }),
              let bt = sp.bienThe.first(where: { $0.tenBienThe == ct.tenBienThe })
                ?? sp.bienThe.first(where: { $0.macDinh }) ?? sp.bienThe.first
        else { return nil }
        return (sp, bt)
    }

    /// Topping của dòng theo MÃ (không bao giờ bỏ): tên/giá theo thực đơn hiện tại — backend cũng tính lại giá
    /// topping theo thực đơn khi lưu (HoaDonChiTietService.AddAsync); topping đã ngừng bán thì giữ tên/giá lúc bán.
    private static func ghepTopping(_ tps: [ChiTietToppingDongDto], catalog: [ToppingDto]) -> [DraftTopping] {
        tps.compactMap { t -> DraftTopping? in
            guard let ma = t.id, let sl = t.soLuong, sl > 0 else { return nil }
            let tp = catalog.first { $0.id.lowercased() == ma.lowercased() }
            return DraftTopping(toppingId: tp?.id ?? ma, ten: tp?.ten ?? t.ten ?? "", gia: tp?.gia ?? t.gia ?? 0, soLuong: sl)
        }
    }

    /// toppingText dạng "Trân châu, Thạch x2" (BuildToppingText Desktop) — parse lại theo tên để khớp toppingId
    /// trong catalog hiện tại. Chỉ dùng khi backend cũ chưa trả `toppingDtos`. Trả kèm tên KHÔNG ghép được.
    private func parseToppingText(_ text: String?, catalog: [ToppingDto]) -> ([DraftTopping], [String]) {
        guard let text, !text.isEmpty else { return ([], []) }
        var thieu: [String] = []
        let ds = text.split(separator: ",").compactMap { part -> DraftTopping? in
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            var name = trimmed
            var qty = 1
            if let range = trimmed.range(of: #"\s+x(\d+)$"#, options: .regularExpression) {
                name = String(trimmed[trimmed.startIndex..<range.lowerBound])
                qty = Int(trimmed[range].trimmingCharacters(in: CharacterSet(charactersIn: " x"))) ?? 1
            }
            guard let top = catalog.first(where: { $0.ten == name }) else {
                thieu.append(name)
                return nil
            }
            return DraftTopping(toppingId: top.id, ten: top.ten, gia: top.gia, soLuong: qty)
        }
        return (ds, thieu)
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

    private func selectKhach(_ kh: KhachHangDto, overwriteContact: Bool = true) {
        selectedKhach = kh
        showEditKhachHang = false
        tenKhach = kh.ten
        if overwriteContact {
            sdt = kh.phones.first(where: { $0.isDefault })?.soDienThoai ?? kh.phones.first?.soDienThoai ?? sdt
            diaChi = kh.diaChiCuNhat ?? diaChi
        }
        khachSearchText = ""
        khachSearchResults = []
        khachInfo = nil
        voucher = VoucherThangForm()
        let khId = kh.id
        let loaiDon = phanLoai
        // Lúc mở màn (overwriteContact = false) load() tự điền voucher của đơn.
        let taiVoucher = overwriteContact && !khongDungVoucher
        Task {
            async let info = APIClient.shared.getKhachHangInfo(khachHangId: khId, excludeHoaDonId: hoaDonId)
            var vc: VoucherThangForm?
            if taiVoucher { vc = await VoucherThangForm.tai(khachHangId: khId, phanLoai: loaiDon, hoaDonId: hoaDonId) }
            let infoKq = await info
            guard selectedKhach?.id == khId else { return }   // đã chọn khách khác trong lúc tải
            khachInfo = infoKq
            if let vc { voucher = vc }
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
        } else {
            editError = result.message ?? "Lưu thất bại."
        }
    }

    private func quickAddFavorite(_ fav: KhachHangFavoriteItemDto) {
        guard let sp = sanPhamList.first(where: { $0.ten == fav.tenSanPham }) else { return }
        let bt = sp.bienThe.first(where: { $0.tenBienThe == fav.tenBienThe })
            ?? sp.bienThe.first(where: { $0.macDinh })
            ?? sp.bienThe.first
        guard let bt else { return }
        let draft = DraftChiTiet(sanPhamBienTheId: bt.id, tenSanPham: sp.ten, tenBienThe: bt.tenBienThe, soLuong: 1, donGia: bt.giaBan)
        items.append(draft)
    }

    private func createNewKhach() async {
        let ten = newKhachTen.trimmingCharacters(in: .whitespaces)
        let sdtVal = newKhachSdt.trimmingCharacters(in: .whitespaces)
        let diaChiVal = newKhachDiaChi.trimmingCharacters(in: .whitespaces)
        guard !ten.isEmpty else { newKhachError = "Vui lòng nhập tên khách."; return }
        guard !diaChiVal.isEmpty else { newKhachError = "Vui lòng nhập địa chỉ."; return }

        newKhachSaving = true
        newKhachError = nil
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
        // Phần không ghép được với thực đơn không nằm trong `items` — lưu là backend xoá mất (ghi đè toàn bộ chi tiết).
        guard unmatchedNames.isEmpty else {
            errorMessage = "Đơn có món/topping không ghép được với thực đơn — sửa đơn này trên máy quầy."
            return
        }
        if phanLoai == "Tại Chỗ" && tenBan.trimmingCharacters(in: .whitespaces).isEmpty {
            errorMessage = "Đơn tại chỗ phải chọn bàn trước khi lưu."
            return
        }
        // Khớp HoaDonCrudService (backend chặn từ 14/10): Mua hộ phải biết shipper nào lấy hàng.
        if phanLoai == "Mh" && selectedKhach == nil {
            errorMessage = "Đơn Mua hộ phải chọn shipper trước khi lưu."
            return
        }
        if !daHoiVoucher, let hoi = voucher.hoi, let mat = voucher.phanMat(khiGiam: giamVoucher) {
            cauHoiVoucher = hoi.cau(ten: selectedKhach?.tenHienThiUuTien ?? "khách", tien: HoaDonFormatting.money(mat))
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
            tenBan: phanLoai == "Tại Chỗ" ? tenBan.trimmingCharacters(in: .whitespaces) : nil,
            khachHangId: selectedKhach?.id,
            tenKhachHangText: tenKhach.trimmingCharacters(in: .whitespaces).isEmpty ? nil : tenKhach,
            soDienThoaiText: sdt.trimmingCharacters(in: .whitespaces).isEmpty ? nil : sdt,
            diaChiText: diaChi.trimmingCharacters(in: .whitespaces).isEmpty ? nil : diaChi,
            ghiChu: originalGhiChu,
            giamGia: giamGia,
            chiTietHoaDons: chiTietDtos,
            chiTietHoaDonToppings: toppingDtos
        )
        // Luôn nói rõ có/không: máy khác vừa áp hay gỡ voucher trên đơn này thì đơn lưu ra vẫn đúng như màn hình đang hiện.
        if !khongDungVoucher { body.apVoucherThang = giamVoucher > 0 }

        let result = await APIClient.shared.updateHoaDonFull(id: hoaDonId, body)
        saving = false
        if result.success {
            dismiss()
            onUpdated()
        } else {
            errorMessage = result.message ?? "Sửa hoá đơn thất bại."
        }
    }
}
