import Combine
import SwiftUI

/// Chi tiêu hằng ngày — GET/PUT/DELETE /api/ChiTieuHangNgay. List theo ngày (DayNavBar) + search.
/// Bấm vào dòng mở sheet chi tiết (Sửa/Xoá qua ActionButtonView + confirmationDialog trước khi xoá)
/// — khớp phong cách HoaDonDetailView, thay cho swipeActions xoá thẳng không xác nhận trước đây. Nút
/// "+" thêm chi tiêu nằm ở footer, khớp bố cục HoaDonListView (nút tròn cạnh tổng tiền).
struct ChiTieuListView: View {
    let notificationBell: AnyView
    @State private var currentDate = Date()
    @State private var items: [ChiTieuHangNgayDto] = []
    @State private var hasLoaded = false
    /// Xem HoaDonListView: banner thử lại khi tải lỗi (giữ danh sách cũ), chặn lượt load cũ ghi đè.
    @State private var loadFailed = false
    @State private var loadGeneration = 0
    @State private var loadedKey = ""
    /// Tự sang ngày mới khi app mở qua đêm — Ở TAB NÀY là chuyện dữ liệu, không chỉ hiển thị: form
    /// "Thêm chi tiêu"/"Thêm từ ảnh" ghi vào `currentDate`, để nguyên hôm qua thì khoản chi sáng nay
    /// rơi nhầm vào ngày hôm trước.
    @State private var lastSeenToday = Date()
    @Environment(\.scenePhase) private var scenePhase
    private let dayRolloverTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    @State private var searchText = ""
    @State private var selectedItem: ChiTieuHangNgayDto?
    @State private var showAdd = false

    private var filteredItems: [ChiTieuHangNgayDto] {
        items.filter { anyMatchesSearch(searchText, $0.ten, $0.ghiChu) }
    }

    var body: some View {
        // Tính 1 lần cho cả list lẫn 3 con số tổng — filteredItems là computed, mỗi lần đọc chạy lại
        // search từ đầu.
        let rows = filteredItems
        let tongNgay = rows.filter { !$0.billThang }.reduce(0) { $0 + $1.thanhTien }
        let tongThang = rows.filter { $0.billThang }.reduce(0) { $0 + $1.thanhTien }
        return NavigationStack {
            VStack(spacing: 0) {
                DaySearchBar(
                    date: $currentDate, searchText: $searchText,
                    placeholder: "Tìm nguyên liệu, ghi chú...",
                    trailing: AnyView(notificationBell),
                    tinted: true
                ) { Task { await load() } }

                if !hasLoaded {
                    fullScreenLoading()
                } else {
                    if loadFailed {
                        ThongKeLoadErrorBanner(text: "Chưa tải được danh sách chi tiêu") { Task { await load() } }
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                    }
                    List {
                        if rows.isEmpty {
                            Text("Chưa có chi tiêu nào")
                                .foregroundColor(.textMuted)
                                .frame(maxWidth: .infinity)
                                .listRowSeparator(.hidden)
                        } else {
                            ForEach(rows) { item in
                                ChiTieuRowView(item: item, onSelect: { selectedItem = item })
                                    .listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                    .refreshable { await load() }
                }

                Divider()
                HStack(spacing: 12) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus").font(.system(size: 26, weight: .semibold))
                    }
                    .foregroundColor(.brandPrimary)

                    // "Thêm từ ảnh" — chọn ảnh hoá đơn mua hàng, Gemini đọc + tự gợi ý map nguyên
                    // liệu, mở form duyệt trước khi lưu thật. Xem ReceiptImportView.swift.
                    ReceiptImportButton(date: currentDate) { Task { await load() } }

                    // "Nhập từ Shopee" — đọc đơn giao thành công ngay trong trang Shopee (tự đăng
                    // nhập 1 lần), chọn đơn của quán rồi duyệt như ảnh hoá đơn. Xem ShopeeImportView.swift.
                    ShopeeImportButton { Task { await load() } }

                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 8) {
                            Text("Ngày: \(HoaDonFormatting.money(tongNgay))")
                                .font(.caption2).foregroundColor(.successColor)
                            Text("Tháng: \(HoaDonFormatting.money(tongThang))")
                                .font(.caption2).foregroundColor(.brandPrimary)
                        }
                        Text(HoaDonFormatting.money(tongNgay + tongThang)).font(.headline)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .frame(minHeight: FooterBarMetrics.minHeight)
            }
        }
        .task { await load() }
        // Máy khác thêm/sửa/xoá chi tiêu (ChiTieuHangNgayController bắn EntityChanged) — trước đây
        // tab này không nghe, phải kéo refresh tay.
        .onEntityChanged(["ChiTieuHangNgay"], tab: .chiTieu) { Task { await load() } }
        .onReceive(dayRolloverTimer) { _ in rollOverIfNewDay() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { rollOverIfNewDay() }
        }
        .sheet(item: $selectedItem) { item in
            ChiTieuDetailSheet(item: item) {
                Task { await load() }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddExpenseSheet(date: currentDate) {
                Task { await load() }
            }
        }
    }

    private func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        let dateIso = DateNavFormat.queryDate.string(from: currentDate)

        // Sang ngày khác: dòng ngày cũ không được ở lại dưới tiêu đề ngày mới. Cùng ngày (refresh /
        // EntityChanged / thử lại): giữ danh sách đang có trong lúc chờ.
        // 09/11/2026: quay lại tab cùng ngày → hiện ngay số liệu lần trước (BoNhoTam), vẫn tải lại bên dưới.
        if dateIso != loadedKey, let daCo: [ChiTieuHangNgayDto] = BoNhoTam.lay("chiTieu|\(dateIso)") {
            items = daCo
            loadedKey = dateIso
            hasLoaded = true
        }
        if dateIso != loadedKey {
            items = []
            hasLoaded = false
        }

        let fetched = await APIClient.shared.getChiTieuByDay(dateIso)
        guard generation == loadGeneration else { return }   // đã có lượt load mới hơn — bỏ kết quả cũ

        if let fetched { items = fetched; BoNhoTam.luu("chiTieu|\(dateIso)", fetched) }
        loadFailed = fetched == nil
        loadedKey = dateIso
        hasLoaded = true
    }

    /// Xem HoaDonListView.rollOverIfNewDay — đang xem "hôm nay" cũ thì tự nhảy sang hôm nay mới; đang
    /// chủ động xem 1 ngày cũ (vd nhập bù chi tiêu) thì KHÔNG đụng.
    private func rollOverIfNewDay() {
        let cal = Calendar.current
        let today = Date()
        guard !cal.isDate(lastSeenToday, inSameDayAs: today) else { return }
        let dangXemHomNayCu = cal.isDate(currentDate, inSameDayAs: lastSeenToday)
        lastSeenToday = today
        guard dangXemHomNayCu else { return }
        currentDate = today
        Task { await load() }
    }
}

private struct ChiTieuRowView: View {
    let item: ChiTieuHangNgayDto
    var onSelect: (() -> Void)? = nil
    /// 23/12/2026 chủ quán: giống thẻ tab Đơn/Tiền — giờ nhập dưới icon, cột icon rộng cố định để tên thẳng hàng.
    @ScaledMetric(relativeTo: .caption) private var rongCotIcon: CGFloat = 44

    private var borderColor: Color {
        item.billThang ? .brandPrimary : .successColor
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                IconBadge(symbol: item.nguonShopeeOrderId != nil ? "bag.fill" : (item.billThang ? "calendar" : "doc.text.fill"),
                          color: borderColor)
                Text(HoaDonFormatting.time(item.ngayGio))
                    .font(.caption).foregroundColor(.textMuted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: rongCotIcon)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.ten).font(.subheadline.bold())
                    if item.nguonShopeeOrderId != nil {
                        Text("Shopee")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15))
                            .foregroundColor(.orange)
                            .clipShape(Capsule())
                    }
                    if let ghiChu = item.ghiChu, !ghiChu.isEmpty {
                        Text(ghiChu).font(.footnote).foregroundColor(.textMuted).lineLimit(1)
                    }
                }
                Text("\(HoaDonFormatting.money(item.donGia)) × \(item.soLuong.formatted())")
                    .font(.footnote).foregroundColor(.textMuted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(HoaDonFormatting.money(item.thanhTien)).font(.subheadline.bold())
                Text(item.billThang ? "#tháng" : "#ngày")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(borderColor.opacity(0.15))
                    .foregroundColor(borderColor)
                    .clipShape(Capsule())
            }
        }
        .padding(12)
        // 02/11/2026: cả thẻ đổ màu (đúng màu nền tròn icon cũ), đồng bộ tab Đơn. 09/11: thẻ bo 18 có bóng.
        .background(TheNen(phu: borderColor.opacity(0.14)))
        .contentShape(Rectangle())
        .onTapGesture { onSelect?() }
    }
}

/// Mở khi bấm vào 1 dòng chi tiêu — khớp phong cách HoaDonDetailView: xem thông tin trước, Sửa/Xoá
/// là 2 nút ActionButtonView riêng bên dưới (không còn swipeActions xoá thẳng không xác nhận), Xoá
/// bắt buộc qua confirmationDialog trước khi gọi API (khớp nguyên tắc "mọi thao tác đụng tiền/dữ
/// liệu thật đều phải qua bước Xác nhận" — xem HoaDonDetailView.PendingAction).
private struct ChiTieuDetailSheet: View {
    let item: ChiTieuHangNgayDto
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showEditForm = false
    @State private var showDeleteConfirm = false
    @State private var deleting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.ten).font(.title3.bold())
                    if let ghiChu = item.ghiChu, !ghiChu.isEmpty {
                        Text(ghiChu).font(.subheadline).foregroundColor(.textMuted)
                    }
                }

                VStack(spacing: 10) {
                    infoRow("Số lượng", item.soLuong.formatted())
                    infoRow("Đơn giá", HoaDonFormatting.money(item.donGia))
                    infoRow("Thành tiền", HoaDonFormatting.money(item.thanhTien))
                    infoRow("Loại", item.billThang ? "Bill tháng" : "Chi ngày")
                    if let orderId = item.nguonShopeeOrderId {
                        infoRow("Nguồn", "Shopee #\(orderId)")
                    }
                    if let tk = item.tenTaiKhoan, !tk.isEmpty {
                        infoRow("Người thêm", tk)
                    }
                }

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundColor(.dangerColor)
                }

                Spacer()

                HStack(spacing: 12) {
                    ActionButtonView(icon: AppIcon.sua, code: nil, caption: "Sửa", color: .warningColor) {
                        showEditForm = true
                    }
                    ActionButtonView(icon: AppIcon.xoa, code: nil, caption: "Xoá", color: .dangerColor) {
                        showDeleteConfirm = true
                    }
                }
            }
            .padding()
            .navigationTitle("Chi tiết chi tiêu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .overlay { if deleting { ProgressView() } }
        }
        .sheet(isPresented: $showEditForm) {
            EditExpenseSheet(item: item) {
                onChanged()
                dismiss()
            }
        }
        .popupHost { host in
            host.confirmationDialog("Xoá chi tiêu", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("Xoá", role: .destructive) { Task { await delete() } }
                Button("Huỷ", role: .cancel) {}
            } message: {
                Text("Xoá \"\(item.ten)\"? Không thể hoàn tác.")
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundColor(.textMuted)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private func delete() async {
        deleting = true
        errorMessage = nil
        let result = await APIClient.shared.deleteChiTieu(id: item.id)
        deleting = false
        if result.success {
            onChanged()
            dismiss()
        } else {
            errorMessage = result.message ?? "Không xoá được."
        }
    }
}

/// Sửa 1 dòng chi tiêu — số lượng/đơn giá/ghi chú/loại đều sửa được, khớp bố cục "Thêm chi tiêu"
/// (AddExpenseSheet) thay vì trước đây chỉ cho đổi Ghi chú (quá hẹp so với form Thêm). Tên nguyên
/// liệu giữ cố định — đổi nguyên liệu thực chất là 1 dòng chi tiêu khác, không phải "sửa".
private struct EditExpenseSheet: View {
    let item: ChiTieuHangNgayDto
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var soLuong: Double
    @State private var thanhTien: Double
    @State private var ghiChu: String
    @State private var billThang: Bool
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var warningAlertText: String?

    /// Tự tính ngược từ Thành tiền/Số lượng — xem QuantityPriceRow.
    private var donGia: Double { soLuong > 0 ? thanhTien / soLuong : 0 }

    init(item: ChiTieuHangNgayDto, onSaved: @escaping () -> Void) {
        self.item = item
        self.onSaved = onSaved
        _soLuong = State(initialValue: item.soLuong)
        _thanhTien = State(initialValue: item.thanhTien)
        _ghiChu = State(initialValue: item.ghiChu ?? "")
        _billThang = State(initialValue: item.billThang)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Số lượng & thành tiền") {
                    QuantityPriceRow(soLuong: $soLuong, thanhTien: $thanhTien, donGia: donGia)
                }

                Section(item.ten) {
                    TextField("Ghi chú", text: $ghiChu)
                    Toggle("Bill tháng", isOn: $billThang)
                }

                if let errorMessage {
                    Text(errorMessage).foregroundColor(.dangerColor)
                }
            }
            .navigationTitle("Sửa chi tiêu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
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
                .disabled(thanhTien <= 0 || soLuong <= 0 || saving)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                // Color(.systemBackground) thay vì .background(.bar) — xem HoaDonEditFormView.
                .background(Color(.systemBackground))
                .overlay(Divider(), alignment: .top)
            }
        }
        // Backend đã lưu nhưng đơn giá mới lệch lớn so với lần mua gần nhất — chỉ cảnh báo, không chặn.
        .alert("Giá bất thường", isPresented: Binding(
            get: { warningAlertText != nil },
            set: { if !$0 { warningAlertText = nil } }
        )) {
            Button("Đã hiểu") { onSaved(); dismiss() }
        } message: {
            Text(warningAlertText ?? "")
        }
    }

    private func save() async {
        saving = true
        errorMessage = nil
        let ngayIso = (item.ngay ?? item.ngayGio) ?? ""
        let ngayGioIso = item.ngayGio ?? ngayIso
        let body = ChiTieuHangNgayCreateRequest(
            ten: item.ten, soLuong: soLuong, donGia: donGia, thanhTien: thanhTien,
            ghiChu: ghiChu.isEmpty ? nil : ghiChu, ngay: ngayIso, ngayGio: ngayGioIso,
            nguyenLieuId: item.nguyenLieuId, billThang: billThang
        )
        let result = await APIClient.shared.updateChiTieu(id: item.id, body)
        saving = false
        if result.success {
            if let warning = result.warnings.first {
                warningAlertText = warning
            } else {
                onSaved()
                dismiss()
            }
        } else {
            errorMessage = result.message ?? "Không lưu được."
        }
    }
}

/// Hàng Số lượng/Thành tiền/Đơn giá — khớp bố cục `configSection` bên HoaDonCreateFormView.ProductPickerSheet
/// (nút tròn -/+ cho số lượng) nhưng đảo vai trò Đơn giá↔Thành tiền: nhân viên hay nhập gộp nhiều lần
/// mua thành 1 lần thanh toán, biết chắc tổng tiền hơn đơn giá từng đơn vị — nên chỉ nhập Số lượng +
/// Thành tiền (đều bắt buộc), Đơn giá tự tính ngược = Thành tiền/Số lượng, hiển thị read-only. Dùng
/// chung cho cả AddExpenseSheet lẫn EditExpenseSheet để 2 form luôn khớp nhau.
private struct QuantityPriceRow: View {
    @Binding var soLuong: Double
    @Binding var thanhTien: Double
    var donGia: Double

    var body: some View {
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
                    // Gõ thẳng được số lượng (kể cả số lẻ 0,3 kg / số lớn 24 hộp) — trước đây chỉ có
                    // nút −/+ từng 1 đơn vị và − dừng ở 1.
                    TextField("1", value: $soLuong, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.subheadline.bold())
                        .frame(minWidth: 28, maxWidth: .infinity)
                    Button {
                        soLuong += 1
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 20))
                    }
                }
                .buttonStyle(.plain)
                .foregroundColor(.brandPrimary)
                .frame(width: unit, alignment: .leading)

                TextField("0", value: $thanhTien, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.oNhap)
                    .frame(width: unit * 1.3, alignment: .center)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(HoaDonFormatting.money(donGia))
                        .font(.subheadline.bold())
                        .foregroundColor(.textMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("đơn giá").font(.caption2).foregroundColor(.textMuted)
                }
                .frame(width: unit, alignment: .trailing)
            }
        }
        .frame(height: 34)
    }
}

struct AddExpenseSheet: View {
    let date: Date
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var nguyenLieuList: [NguyenLieuDto] = []
    @State private var searchText = ""
    @State private var selected: NguyenLieuDto?
    @State private var soLuong: Double = 1
    @State private var thanhTien: Double = 0
    @State private var ghiChu = ""
    @State private var billThang = false
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var addingNguyenLieu = false
    @State private var warningAlertText: String?

    /// Rỗng khi chưa gõ gì — danh sách nguyên liệu quá dài để liệt kê hết như dropdown, phải gõ
    /// tìm mới hiện kết quả (khớp cách sửa "Thêm món" bên HoaDonCreateFormView.ProductPickerSheet).
    private var filteredList: [NguyenLieuDto] {
        guard !searchText.isEmpty else { return [] }
        return nguyenLieuList.filter { !$0.ngungSuDung && $0.ten.matchesSearch(searchText) }
    }

    /// Tự tính ngược từ Thành tiền/Số lượng — xem QuantityPriceRow.
    private var donGia: Double { soLuong > 0 ? thanhTien / soLuong : 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nguyên liệu") {
                    TextField("Tìm nguyên liệu...", text: $searchText)
                    if let selected {
                        HStack {
                            Text(selected.ten).bold()
                            Spacer()
                            Button("Đổi") { self.selected = nil }.font(.footnote)
                        }
                    } else {
                        ForEach(filteredList.prefix(30)) { nl in
                            Button {
                                selected = nl
                                searchText = ""
                                Task { await prefillFromLastEntry(nl) }
                            } label: {
                                Text(nl.ten)
                            }
                        }

                        // Gõ tên không khớp nguyên liệu nào có sẵn (VD "Dao Thái Lan" lần đầu mua) —
                        // cho thêm mới ngay tại đây thay vì phải mở Desktop/web quản lý danh mục.
                        if !searchText.isEmpty && filteredList.isEmpty {
                            Button {
                                Task { await addNewNguyenLieu() }
                            } label: {
                                if addingNguyenLieu {
                                    ProgressView()
                                } else {
                                    IconLabel("Thêm nguyên liệu mới \"\(searchText)\"", AppIcon.them)
                                }
                            }
                            .disabled(addingNguyenLieu)
                        }
                    }
                }

                // Khớp hàng Số lượng/Đơn giá/Thành tiền bên "Thêm món"
                // (HoaDonCreateFormView.ProductPickerSheet.configSection) qua QuantityPriceRow dùng chung.
                Section("Số lượng & thành tiền") {
                    QuantityPriceRow(soLuong: $soLuong, thanhTien: $thanhTien, donGia: donGia)
                }

                Section {
                    TextField("Ghi chú", text: $ghiChu)
                    Toggle("Bill tháng", isOn: $billThang)
                }

                if let errorMessage {
                    Text(errorMessage).foregroundColor(.dangerColor)
                }
            }
            .navigationTitle("Thêm chi tiêu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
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
                .disabled(selected == nil || thanhTien <= 0 || soLuong <= 0 || saving)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                // Color(.systemBackground) thay vì .background(.bar) — xem HoaDonEditFormView.
                .background(Color(.systemBackground))
                .overlay(Divider(), alignment: .top)
            }
        }
        .task { nguyenLieuList = await APIClient.shared.getNguyenLieu() }
        // Backend đã lưu thành công nhưng phát hiện giá lệch lớn so với lần mua gần nhất (xem
        // CheckGiaBatThuongAsync/ChiTieuHangNgayService) — chỉ cảnh báo, không chặn, đóng sheet
        // sau khi người dùng bấm xác nhận đã đọc.
        .popupHost { host in
            host.alert("Giá bất thường", isPresented: Binding(
                get: { warningAlertText != nil },
                set: { if !$0 { warningAlertText = nil } }
            )) {
                Button("Đã hiểu") { onSaved(); dismiss() }
            } message: {
                Text(warningAlertText ?? "")
            }
        }
    }

    /// Lấy lần mua gần nhất của nguyên liệu vừa chọn để điền sẵn Số lượng/Đơn giá/Thành tiền/Bill
    /// tháng — chỉ là điểm khởi đầu, người dùng sửa lại nếu lần này khác lần trước.
    private func prefillFromLastEntry(_ nl: NguyenLieuDto) async {
        guard let last = await APIClient.shared.getGiaNguyenLieuGanDay(nguyenLieuId: nl.id, soLan: 1).first else { return }
        soLuong = last.soLuong
        thanhTien = last.thanhTien
        billThang = last.billThang
    }

    private func addNewNguyenLieu() async {
        let ten = searchText.trimmingCharacters(in: .whitespaces)
        guard !ten.isEmpty else { return }
        addingNguyenLieu = true
        errorMessage = nil
        let result = await APIClient.shared.createNguyenLieu(ten: ten)
        addingNguyenLieu = false
        if result.success, let nl = result.nguyenLieu {
            nguyenLieuList.append(nl)
            selected = nl
            searchText = ""
        } else {
            errorMessage = result.message ?? "Không thêm được nguyên liệu."
        }
    }

    private func save() async {
        guard let selected else { return }
        saving = true
        errorMessage = nil
        let dateIso = DateNavFormat.queryDate.string(from: date) + "T00:00:00"
        let body = ChiTieuHangNgayCreateRequest(
            ten: selected.ten, soLuong: soLuong, donGia: donGia, thanhTien: thanhTien,
            ghiChu: ghiChu.isEmpty ? nil : ghiChu,
            // NgayGio do server quyết định (VietnamTime.Now) — giá trị gửi đây không được server dùng.
            ngay: dateIso, ngayGio: dateIso, nguyenLieuId: selected.id, billThang: billThang
        )
        let result = await APIClient.shared.createChiTieu(body)
        saving = false
        if result.success {
            if let warning = result.warnings.first {
                warningAlertText = warning
            } else {
                onSaved()
                dismiss()
            }
        } else {
            errorMessage = result.message ?? "Không thêm được chi tiêu."
        }
    }
}
