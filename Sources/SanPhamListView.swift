import SwiftUI

/// Quản trị danh mục sản phẩm (Menu > Sản phẩm) — thêm/sửa/xoá + đẩy/đồng bộ store, thay cho phải
/// mở Desktop (SanPhamWindow) mỗi khi cần chỉnh sửa. GET/POST/PUT/DELETE /api/SanPham +
/// /api/AppOrder/{sync-store-status,push-san-pham,dong-bo-mon,store-visibility,push-topping,push-size-xl},
/// bố cục list + sheet sửa giống VoucherListView.
struct SanPhamListView: View {
    // 09/11/2026: mở lại màn hiện ngay danh sách lần trước (BoNhoTam), load() vẫn tải lại rồi thay vào.
    @State private var items: [SanPhamAdminDto] = BoNhoTam.lay("sanPham") ?? []
    @State private var nhoms: [NhomSanPhamDto] = BoNhoTam.lay("nhomSanPham") ?? []
    @State private var hasLoaded = BoNhoTam.lay("sanPham") as [SanPhamAdminDto]? != nil
    @State private var searchText = ""
    @State private var showNgungBan = false
    @State private var showAdd = false
    @State private var editing: SanPhamAdminDto?
    @State private var deleting: SanPhamAdminDto?
    @State private var loadFailed = false
    @State private var isSyncingStore = false
    @State private var isPushingToppingAll = false
    @State private var isPushingSizeXLAll = false
    @State private var toastMessage: String?
    @State private var showPushToppingAllConfirm = false
    @State private var showPushSizeXLAllConfirm = false

    private var filteredItems: [SanPhamAdminDto] {
        var source = items
        if !showNgungBan { source = source.filter { !$0.ngungBan } }
        let sorted = source.sorted { $0.ten.localizedStandardCompare($1.ten) == .orderedAscending }
        guard !searchText.isEmpty else { return sorted }
        return sorted.filter { anyMatchesSearch(searchText, $0.ten, $0.vietTat, $0.tenNhomSanPham) }
    }

    var body: some View {
        VStack(spacing: 0) {
            SearchBar(text: $searchText, placeholder: "Tìm sản phẩm, nhóm...")

            Toggle("Hiện sản phẩm ngừng bán", isOn: $showNgungBan)
                .font(.caption)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)

            if !hasLoaded {
                fullScreenLoading()
            } else {
                if loadFailed {
                    ThongKeLoadErrorBanner(text: "Chưa tải được danh sách sản phẩm") { Task { await load() } }
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                }
                List {
                    ForEach(filteredItems) { item in
                        SanPhamRowView(item: item) {
                            editing = item
                        } onDelete: {
                            deleting = item
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .background(Color.appNen)
                .softScrollEdgeTop()
                .refreshable { await load() }
            }
        }
        .navigationTitle("Sản phẩm")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    PopoverMenu(width: 260) {
                        PopoverMenuItem("Kiểm tra Store", systemImage: "arrow.triangle.2.circlepath") {
                            Task { await syncStore() }
                        }
                        PopoverMenuItem("Đẩy topping hàng loạt", systemImage: "text.badge.plus") {
                            showPushToppingAllConfirm = true
                        }
                        PopoverMenuItem("Đẩy Size XL hàng loạt", systemImage: "arrow.up.circle") {
                            showPushSizeXLAllConfirm = true
                        }
                    } label: {
                        if isSyncingStore || isPushingToppingAll || isPushingSizeXLAll {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "storefront")
                        }
                    }
                    .disabled(isSyncingStore || isPushingToppingAll || isPushingSizeXLAll)
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .task { await load() }
        .confirmDelete($deleting, name: { $0.ten }, perform: { await APIClient.shared.deleteSanPham(id: $0.id) }, onDone: load)
        .sheet(isPresented: $showAdd) {
            SanPhamEditSheet(existing: nil, allItems: items, nhoms: nhoms) { Task { await load() } }
        }
        .sheet(item: $editing) { item in
            SanPhamEditSheet(existing: item, allItems: items, nhoms: nhoms) { Task { await load() } }
        }
        .popupHost { host in
        host
        .alert("Store", isPresented: Binding(get: { toastMessage != nil }, set: { if !$0 { toastMessage = nil } })) {
            Button("OK") { toastMessage = nil }
        } message: {
            Text(toastMessage ?? "")
        }
        .confirmationDialog(
            "Đẩy mọi topping vào TẤT CẢ món trên store (thiếu thì tạo, lệch giá thì sửa)?\n\nChạy nền vài chục phút, xong báo ở chuông.",
            isPresented: $showPushToppingAllConfirm, titleVisibility: .visible
        ) {
            Button("Đẩy hàng loạt", role: .destructive) { Task { await pushToppingAll() } }
            Button("Huỷ", role: .cancel) {}
        }
        .confirmationDialog(
            "Đẩy Size XL lên TẤT CẢ món trên store đã có Size XL nội bộ?\n\nChạy nền, xong báo ở chuông.",
            isPresented: $showPushSizeXLAllConfirm, titleVisibility: .visible
        ) {
            Button("Đẩy hàng loạt", role: .destructive) { Task { await pushSizeXLAll() } }
            Button("Huỷ", role: .cancel) {}
        }
        }
    }

    private func load() async {
        async let itemsTask = APIClient.shared.getSanPhamAdminOrNil()
        async let nhomsTask = APIClient.shared.getNhomSanPhamOrNil()
        let (freshItems, freshNhoms) = await (itemsTask, nhomsTask)
        if let freshItems { items = freshItems; BoNhoTam.luu("sanPham", freshItems) }
        if let freshNhoms {
            nhoms = freshNhoms.sorted { $0.ten.localizedStandardCompare($1.ten) == .orderedAscending }
            BoNhoTam.luu("nhomSanPham", nhoms)
        }
        loadFailed = freshItems == nil || freshNhoms == nil
        hasLoaded = true
    }


    private func syncStore() async {
        isSyncingStore = true
        let result = await APIClient.shared.syncSanPhamStoreStatus()
        isSyncingStore = false
        toastMessage = result.message ?? (result.success ? "Đã kiểm tra xong." : "Kiểm tra Store thất bại.")
        await load()
    }

    private func pushToppingAll() async {
        isPushingToppingAll = true
        let result = await APIClient.shared.pushToppingAllToStore()
        isPushingToppingAll = false
        toastMessage = result.message ?? (result.success ? "Đang đẩy topping hàng loạt." : "Không gửi được yêu cầu.")
    }

    private func pushSizeXLAll() async {
        isPushingSizeXLAll = true
        let result = await APIClient.shared.pushSizeXLAllToStore()
        isPushingSizeXLAll = false
        toastMessage = result.message ?? (result.success ? "Đang đẩy Size XL hàng loạt." : "Không gửi được yêu cầu.")
    }
}

private struct SanPhamRowView: View {
    let item: SanPhamAdminDto
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var giaHienThi: String {
        guard !item.bienThe.isEmpty else { return "" }
        let prices = item.bienThe.map(\.giaBan).sorted()
        guard let min = prices.first, let max = prices.last else { return "" }
        return min == max ? HoaDonFormatting.money(min) : "\(HoaDonFormatting.money(min)) - \(HoaDonFormatting.money(max))"
    }

    var body: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.ten)
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .strikethrough(item.ngungBan)
                    if item.ngungBan {
                        Text("Ngừng bán")
                            .font(.caption2).fontWeight(.semibold)
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.textMuted)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    Text(giaHienThi)
                        .font(.caption).fontWeight(.bold)
                        .foregroundColor(.brandPrimary)
                }
                HStack {
                    if let nhom = item.tenNhomSanPham, !nhom.isEmpty {
                        Text(nhom)
                            .font(.caption2).fontWeight(.semibold)
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.blue)
                            .clipShape(Capsule())
                    }
                    if let store = item.storeStatus, !store.isEmpty {
                        Text(store).font(.caption2).foregroundColor(.textMuted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(action: onDelete) {
                Label("Xoá", systemImage: "trash")
            }
            .tint(.dangerColor)
        }
    }
}

/// Danh tính riêng cho SwiftUI ForEach (localId: UUID luôn duy nhất) — TÁCH khỏi serverId vì nhiều
/// biến thể MỚI thêm cùng lúc đều có serverId rỗng ("00000000-...") giống hệt nhau, nếu dùng
/// serverId làm id cho ForEach sẽ đụng identity, sửa 1 dòng lại ảnh hưởng nhầm dòng khác.
private struct BienTheEditRow: Identifiable {
    let localId = UUID()
    var serverId: String = "00000000-0000-0000-0000-000000000000"
    var tenBienThe: String
    var giaBan: Double
    var macDinh: Bool
    var id: UUID { localId }
}

private struct SanPhamEditSheet: View {
    let existing: SanPhamAdminDto?
    let allItems: [SanPhamAdminDto]
    let nhoms: [NhomSanPhamDto]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var ten: String
    @State private var vietTat: String
    @State private var nhomSanPhamId: String?
    @State private var ngungBan: Bool
    @State private var khongLenStore: Bool
    /// Đơn vị tính khi đếm trong đơn ("điếu", "gói"…). Để trống = "ly". Backend ghép tên đơn "Mv 2 ly + 4 điếu".
    @State private var donViTinh: String
    @State private var bienThe: [BienTheEditRow]
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var storeActionMessage: String?
    @State private var storeActionRunning = false
    /// Thao tác store đang chờ xác nhận — mấy nút này chạy thẳng lên store THẬT (khách đang thấy),
    /// chạm nhầm "Ngừng bán trên store" là món biến khỏi store ngay.
    @State private var pendingStoreAction: PendingStoreAction?

    init(existing: SanPhamAdminDto?, allItems: [SanPhamAdminDto], nhoms: [NhomSanPhamDto], onSaved: @escaping () -> Void) {
        self.existing = existing
        self.allItems = allItems
        self.nhoms = nhoms
        self.onSaved = onSaved
        _ten = State(initialValue: existing?.ten ?? "")
        _vietTat = State(initialValue: existing?.vietTat ?? "")
        _nhomSanPhamId = State(initialValue: existing?.nhomSanPhamId)
        _ngungBan = State(initialValue: existing?.ngungBan ?? false)
        _khongLenStore = State(initialValue: existing?.khongLenStore ?? false)
        _donViTinh = State(initialValue: existing?.donViTinh ?? "")
        _bienThe = State(initialValue: existing?.bienThe.isEmpty == false
            ? existing!.bienThe
                .sorted { $0.macDinh && !$1.macDinh }
                .map { BienTheEditRow(serverId: $0.id, tenBienThe: $0.tenBienThe, giaBan: $0.giaBan, macDinh: $0.macDinh) }
            : [BienTheEditRow(tenBienThe: "Size chuẩn", giaBan: 0, macDinh: true)])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin") {
                    TextField("Tên sản phẩm", text: $ten)
                    TextField("Viết tắt (VD: ts, cfk...)", text: $vietTat)
                    Picker("Nhóm sản phẩm", selection: $nhomSanPhamId) {
                        Text("Chưa chọn").tag(String?.none)
                        ForEach(nhoms) { nhom in
                            Text(nhom.ten).tag(String?.some(nhom.id))
                        }
                    }
                    LabeledContent("Đơn vị tính") {
                        TextField("ly", text: $donViTinh)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                    }
                }

                Section {
                    Toggle("Ngừng bán", isOn: $ngungBan)
                    Toggle("Không lên store", isOn: $khongLenStore)
                }

                Section("Biến thể") {
                    ForEach($bienThe) { $row in
                        bienTheRow($row)
                    }
                    Button {
                        bienThe.append(BienTheEditRow(tenBienThe: "Size", giaBan: 0, macDinh: bienThe.isEmpty))
                    } label: {
                        Label("Thêm biến thể", systemImage: "plus")
                    }
                }

                if existing != nil {
                    Section("Store") {
                        if let storeStatus = existing?.storeStatus, !storeStatus.isEmpty {
                            Text(storeStatus).font(.caption).foregroundColor(.textMuted)
                        }
                        storeActionButton("Đẩy lên store", icon: "icloud.and.arrow.up") { await pushToStore() }
                        storeActionButton("Đồng bộ tên, giá, hình ảnh lên store", icon: "arrow.triangle.2.circlepath") { await dongBoLenStore() }
                        storeActionButton("Ngừng bán trên store", icon: "storefront", destructive: true) { await toggleStoreVisibility(ngungBan: true) }
                        storeActionButton("Bán lại trên store", icon: "storefront.fill") { await toggleStoreVisibility(ngungBan: false) }
                        storeActionButton("Đẩy topping lên store", icon: "plus.circle") { await pushToppingToStore() }
                        if bienThe.contains(where: { $0.tenBienThe == "Size XL" }) {
                            storeActionButton("Đẩy Size XL lên store", icon: "arrow.up.circle") { await pushSizeXLToStore() }
                        }
                        if storeActionRunning { ProgressView() }
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundColor(.dangerColor)
                }
            }
            .navigationTitle(existing == nil ? "Thêm sản phẩm" : "Sửa sản phẩm")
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
                .disabled(ten.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Color(.systemBackground))
                .overlay(Divider(), alignment: .top)
            }
            .popupHost { host in
                host.alert("Store", isPresented: Binding(get: { storeActionMessage != nil }, set: { if !$0 { storeActionMessage = nil } })) {
                    Button("OK") { storeActionMessage = nil }
                } message: {
                    Text(storeActionMessage ?? "")
                }
                .confirmationDialog(
                    pendingStoreAction?.title ?? "",
                    isPresented: Binding(get: { pendingStoreAction != nil }, set: { if !$0 { pendingStoreAction = nil } }),
                    titleVisibility: .visible,
                    presenting: pendingStoreAction
                ) { pending in
                    Button(pending.title, role: pending.destructive ? .destructive : nil) {
                        Task { await pending.run() }
                    }
                    Button("Huỷ", role: .cancel) {}
                } message: { _ in
                    Text("Thao tác chạy ngay trên store thật cho \"\(existing?.ten ?? "")\".")
                }
            }
        }
    }

    private func bienTheRow(_ row: Binding<BienTheEditRow>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Tên biến thể", text: row.tenBienThe)
            }
            HStack {
                TextField("Giá bán", value: row.giaBan, format: .number)
                    .keyboardType(.numberPad)
                // Toggle "Mặc định" đã BỎ 28/9 — macDinh giờ tự động gán cho biến thể rẻ nhất lúc
                // save() (xem comment ở đó), staff không tự chọn tay được nữa để tránh gán nhầm.
            }
        }
        .padding(.vertical, 2)
        // Xoá biến thể bằng vuốt trái (quy ước mọi màn trong Menu) — nút thùng rác cũ dễ chạm nhầm.
        // Luôn giữ lại ít nhất 1 biến thể.
        .swipeActions(edge: .trailing) {
            if bienThe.count > 1 {
                Button(role: .destructive) {
                    bienThe.removeAll { $0.id == row.wrappedValue.id }
                } label: {
                    Label("Xoá", systemImage: "trash")
                }
            }
        }
    }

    private func storeActionButton(_ title: String, icon: String, destructive: Bool = false, action: @escaping () async -> Void) -> some View {
        Button {
            pendingStoreAction = PendingStoreAction(title: title, destructive: destructive, run: action)
        } label: {
            Label(title, systemImage: icon)
        }
        .disabled(storeActionRunning)
    }

    private func save() async {
        saving = true
        errorMessage = nil

        let rows = bienThe.filter { !$0.tenBienThe.trimmingCharacters(in: .whitespaces).isEmpty || $0.giaBan > 0 }
        guard !rows.isEmpty else {
            errorMessage = "Thêm ít nhất 1 biến thể (để lấy giá bán)."
            saving = false
            return
        }
        for row in rows where row.giaBan <= 0 {
            errorMessage = "Giá biến thể \"\(row.tenBienThe)\" không hợp lệ."
            saving = false
            return
        }
        // macDinh KHÔNG còn cho staff tự chọn tay (đã ẩn Toggle ở bienTheRow) — luôn tự động gán cho
        // biến thể RẺ NHẤT, tránh lặp lại anomaly 28/9: nhiều món bị gán nhầm "Size L" làm mặc định
        // (giá cao hơn "Size Chuẩn"), gây giá/định lượng hiển thị sai chỗ khắp app.
        var finalBienThe = rows
        if let cheapestIdx = finalBienThe.indices.min(by: { finalBienThe[$0].giaBan < finalBienThe[$1].giaBan }) {
            for i in finalBienThe.indices { finalBienThe[i].macDinh = (i == cheapestIdx) }
        }
        let bienTheDtos = finalBienThe.map {
            SanPhamBienTheAdminDto(id: $0.serverId, tenBienThe: $0.tenBienThe.trimmingCharacters(in: .whitespaces), giaBan: $0.giaBan, macDinh: $0.macDinh)
        }

        let thuTu = existing?.thuTu ?? ((allItems.map(\.thuTu).max() ?? 0) + 1)

        let body = SanPhamAdminDto(
            id: existing?.id ?? "00000000-0000-0000-0000-000000000000",
            ten: ten.trimmingCharacters(in: .whitespaces),
            vietTat: vietTat.trimmingCharacters(in: .whitespaces).isEmpty ? nil : vietTat.trimmingCharacters(in: .whitespaces),
            thuTu: thuTu,
            ngungBan: ngungBan,
            khongLenStore: khongLenStore,
            // Luôn gửi chuỗi (kể cả "") — backend hiểu null là "client cũ, giữ nguyên", "" là xoá về "ly".
            donViTinh: donViTinh.trimmingCharacters(in: .whitespaces),
            nhomSanPhamId: nhomSanPhamId,
            tenNhomSanPham: nil,
            storeStatus: nil,
            bienThe: bienTheDtos
        )

        let result: ActionResult
        if let existing {
            result = await APIClient.shared.updateSanPham(id: existing.id, body)
        } else {
            result = await APIClient.shared.createSanPham(body)
        }

        saving = false
        if result.success {
            onSaved()
            dismiss()
        } else {
            errorMessage = result.message ?? "Không lưu được."
        }
    }

    // ── Store ────────────────────────────────────────

    private struct PendingStoreAction {
        let title: String
        let destructive: Bool
        let run: () async -> Void
    }

    private func runStoreAction(_ action: () async -> ActionResult) async {
        guard let existing else { return }
        _ = existing
        storeActionRunning = true
        let result = await action()
        storeActionRunning = false
        storeActionMessage = result.message ?? (result.success ? "Xong." : "Thất bại.")
        // Nạp lại danh sách để badge Store ở màn ngoài cập nhật theo trạng thái mới (existing?.storeStatus
        // trong sheet này giữ nguyên vì được chụp lúc mở sheet, không tự đổi theo).
        // Lỗi 1 phần (vd ảnh) thì phần tên/giá có thể đã đổi → vẫn nạp lại.
        onSaved()
    }

    private func pushToStore() async {
        guard let existing else { return }
        let gia = existing.bienThe.map(\.giaBan).min() ?? 0
        guard gia > 0 else {
            storeActionMessage = "Sản phẩm chưa có giá hợp lệ."
            return
        }
        let req = PushSanPhamToStoreRequest(
            sanPhamId: existing.id, ten: existing.ten.trimmingCharacters(in: .whitespaces),
            finalPrice: gia, tenNhomSanPham: existing.tenNhomSanPham
        )
        await runStoreAction { await APIClient.shared.pushSanPhamToStore(req) }
    }

    /// Store lấy dữ liệu ĐÃ LƯU — đang sửa dở tên/giá mà bấm thì store vẫn nhận số cũ, nên bắt Lưu trước.
    private var coTenGiaChuaLuu: Bool {
        guard let existing else { return true }
        if ten.trimmingCharacters(in: .whitespaces) != existing.ten.trimmingCharacters(in: .whitespaces) { return true }
        let cu = Dictionary(existing.bienThe.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if bienThe.count != existing.bienThe.count { return true }
        return bienThe.contains { row in
            guard let b = cu[row.serverId] else { return true }
            return b.giaBan != row.giaBan || b.tenBienThe != row.tenBienThe
        }
    }

    private func dongBoLenStore() async {
        guard let existing else { return }
        guard !coTenGiaChuaLuu else {
            storeActionMessage = "Tên hoặc giá đang sửa chưa lưu. Bấm Lưu trước, rồi mở lại món để đồng bộ."
            return
        }
        await runStoreAction { await APIClient.shared.dongBoMonLenStore(id: existing.id) }
    }

    private func toggleStoreVisibility(ngungBan: Bool) async {
        guard let existing else { return }
        await runStoreAction { await APIClient.shared.toggleSanPhamStoreVisibility(id: existing.id, ngungBan: ngungBan) }
    }

    private func pushToppingToStore() async {
        guard let existing else { return }
        await runStoreAction { await APIClient.shared.pushToppingToStore(id: existing.id) }
    }

    private func pushSizeXLToStore() async {
        guard let existing else { return }
        await runStoreAction { await APIClient.shared.pushSizeXLToStore(id: existing.id) }
    }
}
