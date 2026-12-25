import Foundation
import SwiftUI

/// Quản trị Khách hàng (Menu > Khách hàng) — thêm/sửa/xoá, gộp khách trùng, xem Ví/lịch sử mua
/// hàng, thay cho phải mở Desktop (KhachHangWindow + KhachHangLichSuWindow). GET/POST/PUT/DELETE
/// /api/KhachHang (Create/Update tái dùng APIClient.createKhachHang/updateKhachHang đã có sẵn cho
/// flow sửa khách trong HoaDonCreateFormView).
struct KhachHangListView: View {
    // 09/11/2026: mở lại màn hiện ngay danh sách lần trước (BoNhoTam), load() vẫn tải lại rồi thay vào.
    @State private var items: [KhachHangDto] = BoNhoTam.lay("khachHang") ?? []
    @State private var hasLoaded = BoNhoTam.lay("khachHang") as [KhachHangDto]? != nil
    @State private var searchText = ""
    @State private var showAdd = false
    @State private var editing: KhachHangDto?
    @State private var deleting: KhachHangDto?
    @State private var loadFailed = false
    @State private var viTienFor: KhachHangDto?
    @State private var lichSuFor: KhachHangDto?
    // SePay dừng → mở nạp Xu qua nhân viên (26/12/2026); tải mỗi lần vào màn.
    @State private var napXuBat = false
    @State private var napXuFor: KhachHangDto?

    @State private var isMergeMode = false
    @State private var mergeSelection: [KhachHangDto] = []
    @State private var showMergeReview = false

    private var filteredItems: [KhachHangDto] {
        guard !searchText.isEmpty else { return items }
        return items.filter {
            anyMatchesSearch(searchText, $0.ten, $0.tenHienThi ?? "",
                              $0.phones.map(\.soDienThoai).joined(separator: " "),
                              $0.addresses.map(\.diaChi).joined(separator: " "))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SearchBar(text: $searchText, placeholder: "Tìm khách theo tên/SĐT...")

            if isMergeMode {
                mergeBanner
            }
            if napXuBat && !isMergeMode {
                Label("SePay đang dừng — nạp Xu cho khách: bấm \"...\" › Nạp Xu", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundColor(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(Color.orange.opacity(0.12))
            }

            if !hasLoaded {
                fullScreenLoading()
            } else {
                if loadFailed {
                    ThongKeLoadErrorBanner(text: "Chưa tải được danh sách khách hàng") { Task { await load() } }
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                }
                List {
                    ForEach(filteredItems) { item in
                        KhachHangRowView(
                            item: item,
                            isMergeMode: isMergeMode,
                            isSelected: mergeSelection.contains(where: { $0.id == item.id }),
                            onTap: { handleRowTap(item) },
                            onDelete: { deleting = item },
                            onViTien: { viTienFor = item },
                            onLichSu: { lichSuFor = item },
                            onNapXu: napXuBat ? { napXuFor = item } : nil
                        )
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .background(Color.appNen)
                .softScrollEdgeTop()
                .refreshable { await load() }
            }
        }
        .navigationTitle("Khách hàng")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    Button {
                        isMergeMode.toggle()
                        mergeSelection = []
                    } label: {
                        Image(systemName: isMergeMode ? "person.2.slash" : "person.2")
                    }
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                        .disabled(isMergeMode)
                }
            }
        }
        .task { await load() }
        .confirmDelete($deleting, name: { $0.ten }, perform: { await APIClient.shared.deleteKhachHang(id: $0.id) }, onDone: load)
        .sheet(isPresented: $showAdd) {
            KhachHangEditSheet(existing: nil) { Task { await load() } }
        }
        .sheet(item: $editing) { item in
            KhachHangEditSheet(existing: item) { Task { await load() } }
        }
        .sheet(item: $viTienFor) { item in
            ViTienHistoryView(khach: item)
        }
        .sheet(item: $lichSuFor) { item in
            KhachHangLichSuView(khach: item)
        }
        .sheet(item: $napXuFor) { item in
            NapXuNhanVienSheet(khachHangId: item.id, tenKhach: item.tenHienThiUuTien) { Task { await load() } }
        }
        .sheet(isPresented: $showMergeReview) {
            MergeReviewSheet(selection: mergeSelection) {
                isMergeMode = false
                mergeSelection = []
                Task { await load() }
            }
        }
    }

    private var mergeBanner: some View {
        HStack {
            Text(mergeSelection.isEmpty ? "Chọn ít nhất 2 khách để gộp" : "Đã chọn \(mergeSelection.count) khách")
                .font(.caption).foregroundColor(.textMuted)
            Spacer()
            Button("Tiếp tục") { showMergeReview = true }
                .font(.caption).fontWeight(.bold)
                .disabled(mergeSelection.count < 2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Color.brandPrimary.pastelBackground(0.9))
    }

    private func handleRowTap(_ item: KhachHangDto) {
        if isMergeMode {
            if let idx = mergeSelection.firstIndex(where: { $0.id == item.id }) {
                mergeSelection.remove(at: idx)
            } else {
                mergeSelection.append(item)
            }
        } else {
            editing = item
        }
    }

    private func load() async {
        napXuBat = await APIClient.shared.getNapXuTrangThai()?.dangBat ?? false
        let fresh = await APIClient.shared.getAllKhachHangOrNil()
        if let fresh { items = fresh; BoNhoTam.luu("khachHang", fresh) }
        loadFailed = fresh == nil
        hasLoaded = true
    }

}

private struct KhachHangRowView: View {
    let item: KhachHangDto
    let isMergeMode: Bool
    let isSelected: Bool
    let onTap: () -> Void
    let onDelete: () -> Void
    let onViTien: () -> Void
    let onLichSu: () -> Void
    var onNapXu: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            // Vùng bấm để chọn/sửa KHÔNG được lồng Menu bên trong (SwiftUI không cho 2 control
            // tương tác lồng nhau đáng tin cậy) — Menu "..." đặt làm sibling ở ngoài Button này.
            Button(action: onTap) {
                HStack(spacing: 10) {
                    if isMergeMode {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(isSelected ? .brandPrimary : .textMuted)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.tenHienThiUuTien)
                                .font(.subheadline).fontWeight(.semibold)
                                .foregroundColor(.primary)
                            NhanNguonKhach(nguon: item.nguonKhach, kenh: item.kenhDat)
                        }
                        if !item.phones.isEmpty {
                            Text(item.phones.map(\.soDienThoai).joined(separator: ", "))
                                .font(.caption).foregroundColor(.textMuted)
                        }
                        if !item.addresses.isEmpty {
                            Text(item.addresses.map(\.diaChi).joined(separator: " | "))
                                .font(.caption2).foregroundColor(.textMuted)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if item.soDu > 0 {
                        Text(HoaDonFormatting.money(item.soDu))
                            .font(.caption2).fontWeight(.bold)
                            .foregroundColor(.brandPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isMergeMode {
                PopoverMenu(width: 240) {
                    PopoverMenuItem("Ví tiền", systemImage: "wallet.pass") { onViTien() }
                    PopoverMenuItem("Lịch sử mua hàng", systemImage: "clock.arrow.circlepath") { onLichSu() }
                    if let onNapXu {
                        PopoverMenuItem("Nạp Xu", systemImage: "plus.circle") { onNapXu() }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundColor(.textMuted)
                }
                // Borderless: Button thường trong dòng List làm cả dòng bấm được — chạm tên khách lại
                // mở popover thay vì chọn khách.
                .buttonStyle(.borderless)
            }
        }
        .listRowBackground(isSelected ? Color.brandPrimary.opacity(0.12) : Color.white)
        .swipeActions(edge: .trailing) {
            if !isMergeMode {
                Button(action: onDelete) {
                    Label("Xoá", systemImage: "trash")
                }
                .tint(.dangerColor)
            }
        }
    }
}

/// Nhãn nguồn khách (chủ quán 17/11/2026 — để làm marketing sau): Store = tự thêm khi bắt đơn store,
/// Quầy = nhân viên thêm, App = khách tự đăng ký app, Shipper = tài xế store. Khách trước 17/11 là nguồn suy từ dữ liệu.
private struct NhanNguonKhach: View {
    let nguon: String?
    /// Zalo/Messenger/Page/Gọi điện là nhóm con của Quầy (chủ quán 24/12/2026) → "Quầy · Zalo".
    var kenh: String? = nil

    private static let tenKenh = ["Zalo": "Zalo", "GoiDien": "Gọi điện", "Messenger": "Messenger", "Page": "Page", "App": "App Đenn"]

    var body: some View {
        if let k = Self.kieu(nguon) {
            let ten = nguon == "Quay" ? kenh.flatMap { Self.tenKenh[$0] } : nil
            Text(ten.map { "\(k.chu) · \($0)" } ?? k.chu)
                .lineLimit(1).fixedSize()
                .font(.caption2).fontWeight(.semibold)
                .foregroundColor(k.mau)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(k.mau.opacity(0.12), in: Capsule())
        }
    }

    private static func kieu(_ nguon: String?) -> (chu: String, mau: Color)? {
        switch nguon {
        case "Store": return ("Store", .orange)
        case "Quay": return ("Quầy", .brandPrimary)
        case "App": return ("App", .blue)
        case "Shipper": return ("Shipper", .gray)
        default: return nil
        }
    }
}

// MARK: - Thêm / sửa

private struct EditContactRow: Identifiable {
    let id: String
    var value: String
    var isDefault: Bool = false
}

/// Ép dòng đầu làm mặc định nếu chưa dòng nào được chọn (server chưa đánh dấu, hoặc vừa xoá dòng
/// đang là mặc định) — thay quy tắc ngầm cũ "dòng đầu luôn là mặc định".
private func ensureSingleDefaultRow(_ rows: inout [EditContactRow]) {
    guard !rows.isEmpty, !rows.contains(where: { $0.isDefault }) else { return }
    rows[0].isDefault = true
}

/// Nút ⭐ đầu mỗi dòng SĐT/địa chỉ để chọn tay dòng nào là mặc định.
private struct ContactRowEditor: View {
    @Binding var rows: [EditContactRow]
    let placeholder: String
    let keyboard: UIKeyboardType
    let allowEmpty: Bool
    /// Ô địa chỉ: gợi ý tên đường chuẩn (TenDuongTextField) để bớt gõ sai chính tả (rà 13/11/2026: 161 địa chỉ sai).
    var goiYTenDuong: Bool = false

    var body: some View {
        ForEach($rows) { $row in
            HStack {
                Button {
                    for j in rows.indices { rows[j].isDefault = (rows[j].id == row.id) }
                } label: {
                    Image(systemName: row.isDefault ? "star.fill" : "star")
                        .foregroundColor(row.isDefault ? .brandPrimary : .textMuted)
                }
                .buttonStyle(.plain)

                if goiYTenDuong {
                    TenDuongTextField(text: $row.value, placeholder: placeholder, keyboard: keyboard, kieuForm: true)
                } else {
                    TextField(placeholder, text: $row.value)
                        .keyboardType(keyboard)
                }
            }
            // Xoá dòng bằng vuốt trái (quy ước mọi màn trong Menu) — nút thùng rác cũ dễ chạm nhầm.
            .swipeActions(edge: .trailing) {
                if allowEmpty || rows.count > 1 {
                    Button(role: .destructive) {
                        let wasDefault = row.isDefault
                        rows.removeAll { $0.id == row.id }
                        if wasDefault, !rows.isEmpty { rows[0].isDefault = true }
                    } label: {
                        Label("Xoá", systemImage: "trash")
                    }
                }
            }
        }
    }
}

private struct KhachHangEditSheet: View {
    let existing: KhachHangDto?
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var ten: String
    @State private var phoneRows: [EditContactRow]
    @State private var addressRows: [EditContactRow]
    @State private var saving = false
    @State private var errorMessage: String?

    init(existing: KhachHangDto?, onSaved: @escaping () -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        _ten = State(initialValue: existing?.ten ?? "")
        var phones = existing?.phones.map { EditContactRow(id: $0.id, value: $0.soDienThoai, isDefault: $0.isDefault) } ?? [EditContactRow(id: UUID().uuidString, value: "", isDefault: true)]
        var addresses = existing?.addresses.map { EditContactRow(id: $0.id, value: $0.diaChi, isDefault: $0.isDefault) } ?? []
        ensureSingleDefaultRow(&phones)
        ensureSingleDefaultRow(&addresses)
        _phoneRows = State(initialValue: phones)
        _addressRows = State(initialValue: addresses)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin") {
                    TextField("Tên khách hàng", text: $ten)
                }

                Section("Số điện thoại") {
                    ContactRowEditor(rows: $phoneRows, placeholder: "Số điện thoại", keyboard: .phonePad, allowEmpty: false)
                    Button {
                        phoneRows.append(EditContactRow(id: UUID().uuidString, value: "", isDefault: phoneRows.isEmpty))
                    } label: {
                        Label("Thêm SĐT", systemImage: "plus")
                    }
                }

                Section("Địa chỉ") {
                    ContactRowEditor(rows: $addressRows, placeholder: "Địa chỉ", keyboard: .default, allowEmpty: true, goiYTenDuong: true)
                    Button {
                        addressRows.append(EditContactRow(id: UUID().uuidString, value: "", isDefault: addressRows.isEmpty))
                    } label: {
                        Label("Thêm địa chỉ", systemImage: "plus")
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundColor(.dangerColor)
                }
            }
            .navigationTitle(existing == nil ? "Thêm khách hàng" : "Sửa khách hàng")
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
        }
    }

    private func save() async {
        saving = true
        errorMessage = nil

        let tenMoi = ten.trimmingCharacters(in: .whitespaces)
        var keptPhones = phoneRows.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        var keptAddresses = addressRows.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        ensureSingleDefaultRow(&keptPhones)
        ensureSingleDefaultRow(&keptAddresses)
        let phones = keptPhones.map { KhachHangPhoneDto(id: $0.id, soDienThoai: $0.value.trimmingCharacters(in: .whitespaces), isDefault: $0.isDefault) }
        let addresses = keptAddresses.map { KhachHangAddressDto(id: $0.id, diaChi: $0.value.trimmingCharacters(in: .whitespaces), isDefault: $0.isDefault) }

        if let existing {
            // duocNhanVoucher KHÔNG có UI chỉnh ở đây — giữ nguyên giá trị hiện tại, khớp Desktop
            // (SaveEditAsync cũng chỉ giữ nguyên, không cho sửa). Cờ này do rollout app kiểm soát
            // (bật hàng loạt khi publish App Store), không phải nhân viên tự bật/tắt từng khách.
            let payload = KhachHangDto(
                id: existing.id, ten: tenMoi, tenHienThi: existing.tenHienThi, soDu: existing.soDu, duocNhanVoucher: existing.duocNhanVoucher,
                phones: phones, addresses: addresses, facebookThreadId: existing.facebookThreadId
            )
            let result = await APIClient.shared.updateKhachHang(payload)
            saving = false
            if result.success {
                onSaved(); dismiss()
            } else {
                errorMessage = result.message ?? "Lưu thất bại."
            }
        } else {
            let body = KhachHangCreateRequest(ten: tenMoi, duocNhanVoucher: false, phones: phones, addresses: addresses)
            let result = await APIClient.shared.createKhachHang(body)
            saving = false
            if result.success {
                onSaved(); dismiss()
            } else {
                errorMessage = result.message ?? "Lưu thất bại."
            }
        }
    }
}

// MARK: - Ví tiền (chỉ đọc)

private struct ViTienHistoryView: View {
    let khach: KhachHangDto
    @Environment(\.dismiss) private var dismiss
    @State private var items: [ViGiaoDichDto] = []
    @State private var hasLoaded = false

    var body: some View {
        NavigationStack {
            Group {
                if !hasLoaded {
                    fullScreenLoading()
                } else if items.isEmpty {
                    ContentUnavailableViewCompat(title: "Chưa có giao dịch ví", systemImage: "wallet.pass")
                } else {
                    List(items) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.tenLoai).font(.subheadline).fontWeight(.semibold)
                                Spacer()
                                Text((item.soTienThayDoi >= 0 ? "+" : "") + HoaDonFormatting.money(item.soTienThayDoi))
                                    .font(.subheadline).fontWeight(.bold)
                                    .foregroundColor(item.soTienThayDoi >= 0 ? .brandPrimary : .dangerColor)
                            }
                            Text("\(HoaDonFormatting.money(item.soDuTruoc)) → \(HoaDonFormatting.money(item.soDuSau))")
                                .font(.caption2).foregroundColor(.textMuted)
                            HStack {
                                Text(HoaDonFormatting.congNoTime(item.thoiGian)).font(.caption2).foregroundColor(.textMuted)
                                if let ghiChu = item.ghiChu, !ghiChu.isEmpty {
                                    Text(ghiChu).font(.caption2).foregroundColor(.textMuted)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                }
            }
            .navigationTitle("Ví — \(khach.ten)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .task {
                items = await APIClient.shared.getViGiaoDich(khachHangId: khach.id)
                hasLoaded = true
            }
        }
    }
}

// MARK: - Lịch sử mua hàng

private struct KhachHangLichSuView: View {
    let khach: KhachHangDto
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0 // 0 = tháng này, 1 = tháng trước, 2 = tất cả
    @State private var items: [KhachHangLichSuItemDto] = []
    @State private var hasLoaded = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("Tháng này").tag(0)
                    Text("Tháng trước").tag(1)
                    Text("Tất cả").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(12)
                .onChange(of: tab) { _ in Task { await load() } }

                if !hasLoaded {
                    fullScreenLoading()
                } else if items.isEmpty {
                    ContentUnavailableViewCompat(title: "Chưa có lịch sử mua hàng", systemImage: "clock.arrow.circlepath")
                } else {
                    List(items) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text([item.tenSanPham, item.tenBienThe].filter { !$0.isEmpty }.joined(separator: "  "))
                                    .font(.subheadline).fontWeight(.semibold)
                                Spacer()
                                Text(HoaDonFormatting.money(item.thanhTien))
                                    .font(.subheadline).fontWeight(.bold)
                                    .foregroundColor(.brandPrimary)
                            }
                            HStack {
                                Text("SL \(Int(item.soLuong)) × \(HoaDonFormatting.money(item.donGia))")
                                    .font(.caption2).foregroundColor(.textMuted)
                                Spacer()
                                Text(HoaDonFormatting.congNoTime(item.ngayGio)).font(.caption2).foregroundColor(.textMuted)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                }
            }
            .navigationTitle("Lịch sử — \(khach.ten)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        hasLoaded = false
        let now = Date()
        let cal = Calendar.current
        var nam = 0, thang = 0
        if tab == 0 {
            nam = cal.component(.year, from: now); thang = cal.component(.month, from: now)
        } else if tab == 1 {
            let prev = cal.date(byAdding: .month, value: -1, to: now) ?? now
            nam = cal.component(.year, from: prev); thang = cal.component(.month, from: prev)
        }
        items = await APIClient.shared.getKhachHangLichSu(khachHangId: khach.id, nam: nam, thang: thang)
        hasLoaded = true
    }
}

/// iOS 17 có `ContentUnavailableView` sẵn — viết tay bản tối giản để tương thích iOS 16.
private struct ContentUnavailableViewCompat: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage).font(.largeTitle).foregroundColor(.textMuted)
            Text(title).font(.subheadline).foregroundColor(.textMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Gộp khách

private struct MergeReviewSheet: View {
    let selection: [KhachHangDto]
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var ten: String
    @State private var phoneRows: [EditContactRow]
    @State private var addressRows: [EditContactRow]
    @State private var errorMessage: String?
    @State private var saving = false
    @State private var showConfirm = false
    @State private var countdown = 5
    @State private var countdownTimer: Timer?

    init(selection: [KhachHangDto], onDone: @escaping () -> Void) {
        self.selection = selection
        self.onDone = onDone
        let first = selection.first
        let others = selection.dropFirst()
        _ten = State(initialValue: [first?.ten].compactMap { $0 }.joined() + (others.isEmpty ? "" : " (\(others.map(\.ten).joined(separator: ", ")))"))
        _phoneRows = State(initialValue: MergeReviewSheet.unionValues(selection.flatMap { $0.phones.map(\.soDienThoai) }).map { EditContactRow(id: UUID().uuidString, value: $0) })
        _addressRows = State(initialValue: MergeReviewSheet.unionValues(selection.flatMap { $0.addresses.map(\.diaChi) }).map { EditContactRow(id: UUID().uuidString, value: $0) })
    }

    private static func unionValues(_ items: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for v in items {
            let t = v.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, !seen.contains(t) else { continue }
            seen.insert(t)
            result.append(t)
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Gộp \(selection.count) khách vào \(selection.first?.ten ?? "") — các khách khác bị XOÁ, không hoàn tác.")
                        .font(.caption).foregroundColor(.dangerColor)
                }

                Section("Tên sau khi gộp") {
                    TextField("Tên", text: $ten)
                }

                Section("Số điện thoại") {
                    ForEach($phoneRows) { $row in
                        TextField("SĐT", text: $row.value)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { phoneRows.removeAll { $0.id == row.id } } label: {
                                    Label("Xoá", systemImage: "trash")
                                }
                            }
                    }
                }

                Section("Địa chỉ") {
                    ForEach($addressRows) { $row in
                        TenDuongTextField(text: $row.value, kieuForm: true)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { addressRows.removeAll { $0.id == row.id } } label: {
                                    Label("Xoá", systemImage: "trash")
                                }
                            }
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundColor(.dangerColor)
                }
            }
            .navigationTitle("Gộp khách hàng")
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
                    startCountdown()
                } label: {
                    Text("Gộp khách")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.dangerColor)
                .controlSize(.large)
                .disabled(ten.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Color(.systemBackground))
                .overlay(Divider(), alignment: .top)
            }
            .overlay {
                if showConfirm {
                    ZStack {
                        Color.black.opacity(0.35).ignoresSafeArea()
                        VStack(spacing: 16) {
                            Text("Xác nhận gộp khách").font(.headline)
                            Text("Thao tác KHÔNG THỂ HOÀN TÁC. Kiểm tra lại thông tin trước khi tiếp tục.")
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                                .foregroundColor(.textMuted)
                            HStack(spacing: 12) {
                                Button("Huỷ") {
                                    countdownTimer?.invalidate()
                                    showConfirm = false
                                }
                                .buttonStyle(.bordered)
                                .frame(maxWidth: .infinity)

                                Button(countdown > 0 ? "Gộp sau \(countdown)s..." : "Gộp ngay") {
                                    guard countdown <= 0 else { return }
                                    showConfirm = false
                                    Task { await doMerge() }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.dangerColor)
                                .disabled(countdown > 0)
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(20)
                        .background(Color(.systemBackground))
                        .cornerRadius(16)
                        .shadow(radius: 20)
                        .padding(.horizontal, 40)
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private func startCountdown() {
        countdown = 5
        showConfirm = true
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            DispatchQueue.main.async {
                if countdown > 0 { countdown -= 1 }
                if countdown <= 0 { timer.invalidate() }
            }
        }
    }

    private func doMerge() async {
        guard let keep = selection.first else { return }
        saving = true
        errorMessage = nil

        let body = MergeKhachHangRequest(
            keepId: keep.id,
            mergeIds: selection.dropFirst().map(\.id),
            ten: ten.trimmingCharacters(in: .whitespaces),
            soDienThoais: phoneRows.map(\.value).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            diaChis: addressRows.map(\.value).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        )
        let result = await APIClient.shared.mergeKhachHang(body)
        saving = false
        if result.success {
            onDone(); dismiss()
        } else {
            errorMessage = result.message ?? "Gộp khách thất bại."
        }
    }
}
