import Combine
import Photos
import PhotosUI
import SwiftUI
import UIKit

/// Ep popover khong bung thanh sheet tren iPhone — presentationCompactAdaptation chi co tu iOS 16.4,
/// deploymentTarget cua app la 16.0 nen phai gate qua #available, khong the goi thang.
private struct CompactPopoverModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.presentationCompactAdaptation(.popover)
        } else {
            content
        }
    }
}

struct HoaDonListView: View {
    let notificationBell: AnyView
    @ObservedObject private var deepLink = DeepLinkRouter.shared
    @State private var currentDate = Date()
    @State private var items: [HoaDonListDto] = []
    @State private var hasLoaded = false
    /// Lượt tải gần nhất bị lỗi — hiện banner "Thử lại", GIỮ danh sách đang có (không xoá trắng).
    @State private var loadFailed = false
    /// Số thứ tự lượt `load()` — lượt cũ về sau lượt mới (đổi ngày nhanh) phải bị bỏ.
    @State private var loadGeneration = 0
    /// Ngày (yyyy-MM-dd) mà `items` đang giữ thuộc về.
    @State private var loadedKey = ""
    /// Ngày thật gần nhất app còn đang chạy — để phát hiện đã qua nửa đêm (xem rollOverIfNewDay).
    @State private var lastSeenToday = Date()
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedId: String?
    @State private var searchText = ""
    @State private var showAddSheet = false
    @State private var showDesktopSheet = false
    @State private var creatingPending: PendingCreate?
    /// Tick định kỳ để buộc SwiftUI vẽ lại badge "chờ" trên các card — nếu không có state nào đổi,
    /// waitingMinutes chỉ tính 1 lần lúc load rồi đứng yên mãi (không tự cập nhật theo thời gian thực).
    @State private var now = Date()
    @State private var activeFilter: HoaDonQuickFilter?
    /// Hàng icon phân loại (🛵 203k, 🪑 230k...) mặc định ẩn — chỉ hiện khi bấm vào tổng tiền, đỡ
    /// chiếm chỗ thanh dưới cùng lúc bình thường không cần xem chi tiết theo từng loại.
    @State private var showPhanLoaiTotals = false
    private let clockTimer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    /// Danh sách đã áp search nhưng CHƯA áp activeFilter — dùng để đếm số dòng theo từng filter
    /// trong menu (đếm trên tập đang xem, không phải đếm trên tập đã bị 1 filter khác thu hẹp).
    private var searchFilteredItems: [HoaDonListDto] {
        // soDienThoaiText: hoá đơn khách app giờ in tên khách tự đặt thay vì SĐT — vẫn tìm được bằng số.
        items.filter { anyMatchesSearch(searchText, $0.tenKhachHangText, $0.soDienThoaiText, $0.tenBan, $0.ghiChu, $0.ghiChuShipper, $0.tenMonSummary, $0.nguoiShip) }
    }

    /// sortedItems là computed property nên MỖI LẦN được đọc lại chạy lại toàn bộ filter+search+sort —
    /// trước đây bị đọc 3 lần riêng biệt mỗi lần body vẽ lại (ForEach + totalText + phanLoaiTotals),
    /// kể cả khi chỉ đồng hồ `now` tick 20s (không đổi items/searchText/activeFilter). Cache lại 1 lần
    /// vào cachedSorted, chỉ tính lại đúng lúc items/searchText/activeFilter thực sự đổi — đỡ giật khi
    /// danh sách dài (list hay bị coi "chậm" ở máy nhân viên là do việc này).
    @State private var cachedSorted: [HoaDonListDto] = []
    /// Số đơn khớp từng filter (trên tập đã áp search) — tính 1 lần cùng cachedSorted thay vì chạy
    /// lại search 12 lần mỗi lần body vẽ lại.
    @State private var filterCounts: [HoaDonQuickFilter: Int] = [:]

    private func recomputeSorted() {
        let searched = searchFilteredItems
        var counts: [HoaDonQuickFilter: Int] = [:]
        for filter in HoaDonQuickFilter.allCases {
            counts[filter] = searched.filter { filter.matches($0) }.count
        }
        filterCounts = counts
        cachedSorted = searched
            .filter { item in activeFilter?.matches(item) ?? true }
            .sorted {
                // Đang lọc: xếp thuần theo giờ (mới → cũ), bỏ nhóm ưu tiên — user 02/11/2026. Không lọc giữ như cũ.
                if activeFilter != nil { return ($0.ngayGio ?? "") > ($1.ngayGio ?? "") }
                let p0 = HoaDonFormatting.sortPriority($0)
                let p1 = HoaDonFormatting.sortPriority($1)
                if p0 != p1 { return p0 < p1 }
                return ($0.ngayGio ?? "") > ($1.ngayGio ?? "")
            }
    }

    private var totalText: String {
        HoaDonFormatting.money(cachedSorted.reduce(0) { $0 + $1.thanhTien })
    }

    /// Phần khách trả bằng Xu QUÁN TẶNG trong các đơn đang hiện — quán không thu được tiền, nên doanh thu
    /// thật = tổng − phần này (cùng luật tab Thống kê, backend trả sẵn `xuQuanTang`, đã chặn ≤ giá đơn).
    private var xuTangTotal: Double {
        cachedSorted.reduce(0) { $0 + ($1.xuQuanTang ?? 0) }
    }

    private var doanhThuThucText: String {
        HoaDonFormatting.money(cachedSorted.reduce(0) { $0 + $1.thanhTien } - xuTangTotal)
    }

    /// Tổng tiền theo từng phân loại đơn, gộp trên 1 dòng gọn — icon thay chữ để đỡ tốn ngang, khỏi
    /// bị xuống 2 dòng như bản text cũ ("Ship 203k, T.chỗ 230k...").
    private var phanLoaiTotals: [(phanLoai: String, icon: String, color: Color, text: String)] {
        // Thiếu AppDatHang ở đây thì doanh thu đơn app khách biến mất khỏi thanh tổng, dù vẫn còn
        // trong cachedSorted — mirror đúng lỗi đã sửa ở ThongKeService (Backend, thêm nhãn "App Đenn").
        let order: [(code: String, icon: String)] = [
            ("Ship", AppIcon.ship), ("Tại Chỗ", AppIcon.taiCho), ("Mv", AppIcon.muaVe),
            ("Mh", AppIcon.muaHo), ("App", AppIcon.app), ("AppDatHang", AppIcon.appDatHang),
        ]
        return order.compactMap { entry in
            let total = cachedSorted.filter { $0.phanLoai == entry.code }.reduce(0) { $0 + $1.thanhTien }
            guard total > 0 else { return nil }
            let text = "\(Int((total / 1000).rounded()))"
            return (entry.code, entry.icon, HoaDonFormatting.phanLoaiColor(entry.code), text)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DaySearchBar(
                    date: $currentDate, searchText: $searchText,
                    placeholder: "Tìm khách, món, ghi chú...",
                    trailing: AnyView(
                        HStack(spacing: 14) {
                        // PopoverMenu thay `Menu` hệ thống (2026-10-19) — UIMenu iOS 26+ cắt mất
                        // "App Đenn" dù còn chỗ. Chỉ lọc 1 loại tại 1 thời điểm: chọn lại đúng filter
                        // đang bật để tắt, chọn filter khác để thay hẳn. Chia 3 cụm theo `group`
                        // (4 filter Khánh / 2 filter Nhã / 6 filter theo PhanLoai).
                        PopoverMenu {
                            ForEach(HoaDonQuickFilter.allCases, id: \.self) { filter in
                                let count = filterCounts[filter] ?? 0
                                if filter.isFirstInGroup { PopoverMenuDivider() }
                                PopoverMenuItem("\(count) \(filter.label)", isSelected: activeFilter == filter,
                                                isDimmed: count == 0) {
                                    activeFilter = (activeFilter == filter) ? nil : filter
                                } icon: {
                                    QuickFilterIcon(avatarName: filter.avatarName, emoji: filter.systemIcon)
                                }
                            }
                            if activeFilter != nil {
                                PopoverMenuDivider()
                                PopoverMenuItem("Bỏ lọc", role: .destructive) { activeFilter = nil }
                            }
                        } label: {
                            // Đổi lại SF Symbol (revert 2026-09-15) — bản .fill khi đang lọc để phân
                            // biệt trạng thái, cộng badge số đếm góc trên-phải.
                            Image(systemName: activeFilter != nil ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                                .font(.title3)
                                .foregroundColor(.white)
                                .overlay(alignment: .topTrailing) {
                                    if activeFilter != nil {
                                        Text("\(cachedSorted.count)")
                                            .font(.caption2.bold())
                                            .foregroundColor(.brandPrimary)
                                            .padding(4)
                                            .frame(minWidth: 18, minHeight: 18)
                                            .background(Color.white)
                                            .clipShape(Circle())
                                            .offset(x: 8, y: -8)
                                    }
                                }
                        }
                        notificationBell
                        }
                    ),
                    tinted: true
                ) { Task { await load() } }

                if !hasLoaded {
                    fullScreenLoading()
                } else {
                    if loadFailed {
                        ThongKeLoadErrorBanner(text: "Chưa tải được danh sách đơn") { Task { await load() } }
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                    }
                    List {
                        if cachedSorted.isEmpty {
                            Text("Không có hoá đơn nào")
                                .foregroundColor(.textMuted)
                                .frame(maxWidth: .infinity)
                                .listRowSeparator(.hidden)
                        } else {
                            ForEach(cachedSorted) { item in
                                HoaDonRowView(item: item, now: now, showMon: !searchText.isEmpty)
                                    .contentShape(Rectangle())
                                    .onTapGesture { selectedId = item.id }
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
                    Button { showAddSheet = true } label: {
                        Image(systemName: "plus").font(.system(size: 26, weight: .semibold))
                    }
                    .foregroundColor(.brandPrimary)

                    Button { showDesktopSheet = true } label: {
                        Image(systemName: "desktopcomputer").font(.system(size: 26, weight: .semibold))
                    }
                    .foregroundColor(.brandPrimary)

                    BoDamButton()

                    Button {
                        showPhanLoaiTotals = true
                    } label: {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(totalText).font(.headline)
                            if xuTangTotal > 0 {
                                // Doanh thu thật = tổng − Xu quán tặng (07/12/2026, chủ quán muốn nhìn ngay ở tab Đơn).
                                Text("Xu tặng −\(HoaDonFormatting.money(xuTangTotal)) · Thực \(doanhThuThucText)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                    }
                    .foregroundColor(.primary)
                    .disabled(phanLoaiTotals.isEmpty)
                    .popover(isPresented: $showPhanLoaiTotals) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(phanLoaiTotals, id: \.phanLoai) { item in
                                HStack(spacing: 6) {
                                    Image(systemName: item.icon).foregroundColor(item.color).frame(width: 22)
                                    Text(HoaDonFormatting.phanLoaiLabel(item.phanLoai))
                                    Spacer(minLength: 16)
                                    Text("\(item.text)k").foregroundColor(item.color).fontWeight(.semibold)
                                }
                            }
                            if xuTangTotal > 0 {
                                Divider()
                                HStack(spacing: 6) {
                                    Image(systemName: "gift.fill").foregroundColor(.orange).frame(width: 22)
                                    Text("Xu quán tặng")
                                    Spacer(minLength: 16)
                                    Text("−\(HoaDonFormatting.money(xuTangTotal))").foregroundColor(.orange).fontWeight(.semibold)
                                }
                                HStack(spacing: 6) {
                                    Image(systemName: "banknote.fill").foregroundColor(.green).frame(width: 22)
                                    Text("Doanh thu thực")
                                    Spacer(minLength: 16)
                                    Text(doanhThuThucText).fontWeight(.bold)
                                }
                            }
                        }
                        .padding()
                        .modifier(CompactPopoverModifier())
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .frame(minHeight: FooterBarMetrics.minHeight)
            }
        }
        .task {
            await load()
            openPendingDeepLink()
        }
        .onReceive(clockTimer) {
            now = $0
            rollOverIfNewDay()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { rollOverIfNewDay() }
        }
        .onEntityChanged(["HoaDon"], tab: .hoaDon) { Task { await load() } }
        .onChange(of: deepLink.khachHangIdToOrder) { _ in openPendingDeepLink() }
        .onChange(of: searchText) { _ in recomputeSorted() }
        .onChange(of: activeFilter) { _ in recomputeSorted() }
        .sheet(item: Binding(
            get: { selectedId.map { IdentifiableId($0) } },
            set: { selectedId = $0?.value }
        )) { wrapped in
            HoaDonDetailView(hoaDonId: wrapped.value) {
                Task { await load() }
            }
        }
        .sheet(isPresented: $showDesktopSheet) {
            DesktopScreenView()
        }
        .sheet(isPresented: $showAddSheet) {
            AddHoaDonSheet(
                onPick: { code in
                    Task {
                        // Đợi sheet "+" đóng xong hẳn rồi mới mở form thêm hoá đơn — mở đồng thời 2
                        // sheet trên cùng view dễ bị SwiftUI bỏ qua sheet thứ hai (race giữa 2 lần
                        // dismiss/present).
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        creatingPending = PendingCreate(phanLoai: code)
                    }
                },
                onPickGoiSom: { khachHangId, tenSanPham, tenBienThe in
                    Task {
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        creatingPending = PendingCreate(
                            phanLoai: "Ship",
                            presetKhachHangId: khachHangId,
                            presetTenSanPham: tenSanPham,
                            presetTenBienThe: tenBienThe
                        )
                    }
                },
                onPickAppOrder: { items, ghiChu, warnings, khachHangId, maHoaDon, khachStore in
                    Task {
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        creatingPending = PendingCreate(
                            phanLoai: "App",
                            presetKhachHangId: khachHangId,
                            presetItems: items,
                            presetGhiChu: ghiChu,
                            presetWarnings: warnings,
                            presetMaHoaDon: maHoaDon,
                            presetKhachStore: khachStore
                        )
                    }
                },
                onPickFromImage: { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                    Task {
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        creatingPending = PendingCreate(
                            phanLoai: "Ship",
                            presetKhachHangId: khachHangId,
                            presetItems: items,
                            presetGhiChu: ghiChu,
                            presetWarnings: warnings,
                            presetTenKhach: tenKhach,
                            presetSdt: sdt,
                            presetDiaChi: diaChi,
                            presetChuaChon: chuaChon
                        )
                    }
                }
            )
        }
        .sheet(item: $creatingPending) { pending in
            HoaDonCreateFormView(
                phanLoai: pending.phanLoai,
                presetKhachHangId: pending.presetKhachHangId,
                presetTenSanPham: pending.presetTenSanPham,
                presetTenBienThe: pending.presetTenBienThe,
                presetItems: pending.presetItems,
                presetGhiChu: pending.presetGhiChu,
                presetWarnings: pending.presetWarnings,
                presetMaHoaDon: pending.presetMaHoaDon,
                presetKhachStore: pending.presetKhachStore,
                presetTenKhach: pending.presetTenKhach,
                presetSdt: pending.presetSdt,
                presetDiaChi: pending.presetDiaChi,
                presetChuaChon: pending.presetChuaChon
            ) { newId in
                Task {
                    await load()
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    selectedId = newId
                }
            }
        }
    }

    private func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        let dateIso = DateNavFormat.queryDate.string(from: currentDate)

        // Sang ngày khác: đơn ngày cũ không được ở lại dưới tiêu đề ngày mới. Cùng ngày (refresh /
        // EntityChanged / thử lại): giữ danh sách đang có trong lúc chờ.
        // 09/11/2026: quay lại tab cùng ngày → hiện ngay số liệu lần trước (BoNhoTam), vẫn tải lại bên dưới.
        if dateIso != loadedKey, let daCo: [HoaDonListDto] = BoNhoTam.lay("hoaDon|\(dateIso)") {
            items = daCo
            loadedKey = dateIso
            hasLoaded = true
            recomputeSorted()
        }
        if dateIso != loadedKey {
            items = []
            recomputeSorted()
            hasLoaded = false
        }

        let fetched = await APIClient.shared.getHoaDonListByDay(dateIso)
        guard generation == loadGeneration else { return }   // đã có lượt load mới hơn — bỏ kết quả cũ

        if let fetched { items = fetched; BoNhoTam.luu("hoaDon|\(dateIso)", fetched) }
        loadFailed = fetched == nil
        loadedKey = dateIso
        hasLoaded = true
        recomputeSorted()
    }

    /// App để mở qua đêm (máy POS) thì `currentDate` vẫn là hôm qua — nếu đang xem đúng "hôm nay"
    /// của lúc trước thì tự nhảy sang hôm nay mới. Đang chủ động xem 1 ngày cũ khác thì KHÔNG đụng.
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

    /// Mở sheet tạo đơn Ship prefill khách từ link Danh bạ (DeepLinkRouter) — bỏ qua nếu đang có
    /// sheet tạo đơn khác dở dang (creatingPending != nil) để không mất dữ liệu nhân viên đang nhập.
    private func openPendingDeepLink() {
        guard let id = deepLink.khachHangIdToOrder else { return }
        deepLink.khachHangIdToOrder = nil
        guard creatingPending == nil else { return }
        creatingPending = PendingCreate(phanLoai: "Ship", presetKhachHangId: id)
    }
}

/// Avatar tròn khớp Desktop (NhanVienGiaoCache): Khánh/Nhã có ảnh sẵn trong app; người giao khác (tài khoản DiGiao,
/// vd Hân 03/12/2026) dùng link AnhDaiDien nếu có, không thì chữ cái đầu trên nền màu; tên lạ không thuộc danh sách
/// người giao (vd shipper bên Store) giữ ảnh "ship" chung như trước.
struct ShipperAvatarView: View {
    let name: String
    var size: CGFloat = 36

    private var assetName: String? {
        switch name {
        case "Khánh": return "shipper_khanh"
        case "Nhã": return "shipper_nha"
        default: return nil
        }
    }

    private static let mau: [Color] = [
        Color(red: 0.91, green: 0.12, blue: 0.39), Color(red: 0.56, green: 0.14, blue: 0.67),
        Color(red: 0.12, green: 0.53, blue: 0.90), Color(red: 0.0, green: 0.54, blue: 0.48),
        Color(red: 0.96, green: 0.32, blue: 0.12), Color(red: 0.43, green: 0.30, blue: 0.25),
    ]

    var body: some View {
        Group {
            if let assetName {
                Image(assetName).resizable().scaledToFill()
            } else if let nv = NhanVienGiaoStore.shared.nguoi(name) {
                if let s = nv.anhDaiDien, let url = URL(string: s) {
                    AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { chuCai }
                } else {
                    chuCai
                }
            } else {
                Image("shipper_generic").resizable().scaledToFill()
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private var chuCai: some View { Self.chuCai(name, size: size) }

    static func chuCai(_ name: String, size: CGFloat) -> some View {
        let idx = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff } % mau.count
        return ZStack {
            mau[idx]
            Text(String(name.prefix(1)).uppercased())
                .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
    }
}

/// Ảnh tròn trước tên khách (31/12/2026, chủ quán: "dễ nhận ra khách hơn so với việc phải đọc tên"). Ảnh thật của khách
/// hay hình con vật do máy chủ chọn; chưa tải được thì chữ cái đầu trên nền màu.
struct KhachAvatarView: View {
    let ten: String
    let anh: String?
    var size: CGFloat = 40
    /// AsyncImage trong List hay bị huỷ tải khi cuộn rồi kẹt ở trạng thái lỗi → đổi id để tải lại, tối đa 2 lần.
    @State private var lanThu = 0

    var body: some View {
        Group {
            if let anh, let url = URL(string: anh) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img): img.resizable().scaledToFill()
                    case .failure:
                        ShipperAvatarView.chuCai(ten, size: size)
                            .onAppear { if lanThu < 2 { lanThu += 1 } }
                    default: ShipperAvatarView.chuCai(ten, size: size)
                    }
                }
                .id(lanThu)
            } else {
                ShipperAvatarView.chuCai(ten, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// Icon ô trái của mục lọc nhanh (tab Đơn + tab Tiền): avatar shipper nếu có, không thì emoji PhanLoai.
struct QuickFilterIcon: View {
    let avatarName: String?
    let emoji: String?

    var body: some View {
        if let avatarName {
            ShipperAvatarView(name: avatarName, size: 26)
        } else if let emoji {
            Image(systemName: emoji).font(.system(size: 17, weight: .semibold)).foregroundColor(.brandPrimary)
        }
    }
}

/// Lọc nhanh trên tab Hoá đơn — chỉ chọn được 1 filter tại 1 thời điểm, nil = không lọc gì. Thứ tự
/// khai báo = thứ tự hiện trong menu, chia 3 nhóm cách nhau bằng Divider (xem `group`).
/// - 4 filter đầu (avatar Khánh) port 1:1 từ ShipperDuyKhanhAndroid (statusOf/HoaDonStatus trong
///   HoaDonAdapter.kt + check "trả nợ" riêng trong MainActivity.renderList) — chỉ áp dụng đơn Ship
///   của Khánh, đọc tiền tố GhiChuShipper y hệt app đó.
/// - 2 filter kế (avatar Nhã) là filter chung của quán (không riêng shipper nào, không port từ
///   app nào) — dùng ConLai/NgayNo trực tiếp trên HoaDon, khác hẳn logic đọc GhiChuShipper ở trên.
/// - 6 filter cuối lọc theo PhanLoai (icon hệ thống, không phải avatar) — khớp bộ icon dùng ở
///   AddHoaDonSheet.categories, để nhân viên lọc nhanh theo loại đơn không cần mở phần thống kê.
enum HoaDonQuickFilter: CaseIterable, Hashable {
    case tiNuaChuyenKhoan, ghiNo, traNo, chuaChon
    case chuaThanhToan, daGhiNo
    case ship, taiCho, muaVe, muaHo, app, appDatHang

    /// Nhóm để chèn Divider giữa các cụm filter trong menu — đổi giá trị này thì đổi luôn vị trí
    /// đường phân cách, không cần sửa view.
    var group: Int {
        switch self {
        case .tiNuaChuyenKhoan, .ghiNo, .traNo, .chuaChon: return 0
        case .chuaThanhToan, .daGhiNo: return 1
        case .taiCho, .ship, .muaVe, .muaHo, .app, .appDatHang: return 2
        }
    }

    /// True cho case đầu tiên của mỗi cụm (group > 0) — dùng để chèn Divider trước case đó trong menu.
    var isFirstInGroup: Bool {
        guard group > 0 else { return false }
        let index = Self.allCases.firstIndex(of: self)!
        return Self.allCases[Self.allCases.index(before: index)].group != group
    }

    var label: String {
        switch self {
        case .tiNuaChuyenKhoan: return "Tí nữa CK"   // cùng chữ với nhãn trên card (HoaDonRowView)
        case .ghiNo: return "Ghi nợ"
        case .traNo: return "Trả nợ"
        case .chuaChon: return "Chưa chọn"
        case .chuaThanhToan: return "Chưa thanh toán"
        case .daGhiNo: return "Đã ghi nợ"
        case .taiCho: return "Tại chỗ"
        case .ship: return "Ship"
        case .muaVe: return "Mua về"
        case .muaHo: return "Mua hộ"
        case .app: return "App"
        case .appDatHang: return "App Đenn"
        }
    }

    /// Avatar hiện trong menu — 4 filter theo shipper Khánh dùng ảnh Khánh, 2 filter chung quán
    /// dùng ảnh Nhã (chỉ để phân biệt nhóm bằng hình, không có nghĩa 2 filter đó thuộc về Nhã).
    /// nil cho nhóm PhanLoai (dùng `systemIcon` thay avatar).
    var avatarName: String? {
        switch self {
        case .tiNuaChuyenKhoan, .ghiNo, .traNo, .chuaChon: return "Khánh"
        case .chuaThanhToan, .daGhiNo: return "Nhã"
        case .taiCho, .ship, .muaVe, .muaHo, .app, .appDatHang: return nil
        }
    }

    /// Emoji cho nhóm PhanLoai — khớp bộ emoji AddHoaDonSheet.categories/phanLoaiTotals để nhất
    /// quán trong app (đổi từ SF Symbol 2026-09-12, khớp phong cách AppDatHangIOS).
    var systemIcon: String? {
        switch self {
        case .taiCho: return AppIcon.taiCho
        case .ship: return AppIcon.ship
        case .muaVe: return AppIcon.muaVe
        case .muaHo: return AppIcon.muaHo
        case .app: return AppIcon.app
        case .appDatHang: return AppIcon.appDatHang
        default: return nil
        }
    }

    private var phanLoaiCode: String? {
        switch self {
        case .taiCho: return "Tại Chỗ"
        case .ship: return "Ship"
        case .muaVe: return "Mv"
        case .muaHo: return "Mh"
        case .app: return "App"
        case .appDatHang: return "AppDatHang"
        default: return nil
        }
    }

    func matches(_ item: HoaDonListDto) -> Bool {
        switch self {
        case .tiNuaChuyenKhoan, .ghiNo, .traNo, .chuaChon:
            // AppDatHang cùng bản chất giao hàng với Ship — ShipperQueryService (Backend) giờ trả cả
            // 2 loại cho app shipper (fix 2026-09-06), nên bộ lọc ghi chú shipper ở đây cũng phải
            // khớp cả AppDatHang, không chỉ Ship.
            guard item.phanLoai == "Ship" || item.phanLoai == "AppDatHang", item.nguoiShip == "Khánh" else { return false }
            let note = (item.ghiChuShipper ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            switch self {
            case .tiNuaChuyenKhoan:
                // Khớp nhánh TI_NUA trong renderList (Android): thêm 2 điều kiện conLai>0 + chưa
                // ghi nợ ngoài prefix — đơn đã thu đủ/đã chuyển ghi nợ thì không còn "chờ CK" nữa.
                let chuaGhiNo = item.ngayNo?.isEmpty ?? true
                return note.hasPrefix("tí nữa") && item.conLai > 0 && chuaGhiNo
            case .ghiNo:
                return note.hasPrefix("ghi nợ")
            case .traNo:
                return note.contains("trả nợ")
            default: // .chuaChon
                let knownPrefixes = ["tiền mặt", "chuyển khoản", "ghi nợ", "tí nữa"]
                return !knownPrefixes.contains { note.hasPrefix($0) }
            }
        case .chuaThanhToan, .daGhiNo:
            // conLai<=0 loại trừ trước — khớp logic statusText ở HoaDonRowView (ngayNo cũ vẫn còn
            // giá trị dù đã thu đủ, không tự xoá). .chuaThanhToan KHÔNG gồm đơn đã ghi nợ.
            let daGhiNoFlag = !(item.ngayNo?.isEmpty ?? true)
            return self == .daGhiNo
                ? item.conLai > 0 && daGhiNoFlag
                : item.conLai > 0 && !daGhiNoFlag
        case .appDatHang:
            // "App Đenn" = mọi đơn đặt qua app, gồm cả Mua hộ shipper tự đặt (datQuaApp) — khớp đơn
            // được tính hạng. Thẻ đơn Mua hộ vẫn giữ nhãn "Mua hộ" (kèm 🛒, xem HoaDonRowView).
            return item.phanLoai == phanLoaiCode || item.datQuaApp == true
        case .taiCho, .ship, .muaVe, .muaHo, .app:
            return item.phanLoai == phanLoaiCode
        }
    }
}

struct IdentifiableId: Identifiable {
    let value: String
    var id: String { value }
    init(_ value: String) { self.value = value }
}

/// Tham số mở HoaDonCreateFormView — "Đơn 7h" chốt sẵn phanLoai=Ship + preset khách/món.
private struct PendingCreate: Identifiable {
    let phanLoai: String
    var presetKhachHangId: String? = nil
    var presetTenSanPham: String? = nil
    var presetTenBienThe: String? = nil
    var presetItems: [DraftChiTiet] = []
    var presetGhiChu: String? = nil
    var presetWarnings: [String] = []
    var presetMaHoaDon: String? = nil
    var presetKhachStore: AppOrderKhachStore? = nil
    /// "Bắt đơn từ ảnh" — điền sẵn vào Ô NHẬP TAY (khác presetKhachHangId là 1 KhachHang CÓ SẴN),
    /// vì AI chỉ đọc được text thô từ ảnh chat, không tự khớp/tạo KhachHang — HoaDonKhachHangService
    /// tự lo khớp SĐT/tạo mới lúc lưu đơn y hệt khi nhân viên gõ tay.
    var presetTenKhach: String? = nil
    var presetSdt: String? = nil
    var presetDiaChi: String? = nil
    var presetChuaChon: [String] = []
    var id: String { phanLoai + (presetKhachHangId ?? "") + String(presetItems.count) }
}

private struct HoaDonRowView: View {
    let item: HoaDonListDto
    let now: Date
    /// Chỉ hiện dòng tên món khi đang tìm kiếm (để thấy đơn khớp vì món nào) — bình thường thẻ đơn
    /// giữ gọn như cũ.
    var showMon = false
    /// 23/12/2026 chủ quán "canh thẳng hàng": cột phải (tiền + nhãn) rộng CỐ ĐỊNH, cột trái giãn hết phần
    /// còn lại → mốc "x phút" mọi thẻ thẳng một cột. Trước cột phải co theo nhãn ("Chuyển khoản" rộng hơn
    /// "Chưa thoát") và cột trái co theo tên/địa chỉ nên "x phút" lệch từng thẻ. Chữ dài (nhãn, dòng đã
    /// trả) tự co chữ (minimumScaleFactor) để vừa cột.
    @ScaledMetric(relativeTo: .subheadline) private var rongCotPhai: CGFloat = 100
    /// Cột avatar + giờ đặt bên dưới (avatar 36, chữ "10:20" ~32).
    @ScaledMetric(relativeTo: .caption2) private var rongCotAvatar: CGFloat = 44

    /// Chỉ 3 trạng thái đã-xử-lý — "Chưa thu" bị bỏ hẳn (không mang thông tin gì mới, phần lớn đơn
    /// đang ở trạng thái này nên hiện lên toàn màn hình đầy badge xám vô nghĩa).
    /// conLai<=0 phải check TRƯỚC ngayNo: khách ghi nợ rồi trả xong, ngayNo vẫn còn giá trị cũ
    /// (backend không xoá), nên nếu check ngayNo trước sẽ hiện "Ghi nợ" sai dù đã thu đủ.

    /// Đơn đặt qua app khách (CHỈ AppDatHang — Ship tạo tay ở quầy không có khái niệm "xác nhận
    /// online") mà quán CHƯA bấm xác nhận — khớp TrangThai=ChoXacNhan bên Backend
    /// (GetDonCuaToiAsync). Trước đây field NgayXacNhanOnline không được client giải mã nên trạng
    /// thái này không bao giờ hiện ở tab Hoá đơn, dù đơn vẫn nằm trong danh sách.
    private var laChoXacNhan: Bool {
        item.phanLoai == "AppDatHang"
            && item.conLai > 0
            && (item.ngayXacNhanOnline?.isEmpty ?? true)
    }

    /// Thứ tự ưu tiên: đơn ĐÃ KẾT THÚC (thu tiền mặt/chuyển khoản, hoặc đã ghi nợ) luôn hiện 1 trong
    /// 3 badge đó — "Chờ xác nhận"/"Chưa thoát" chỉ là badge dự phòng khi CHƯA có mốc kết thúc nào,
    /// không được đè lên Ghi nợ. Mọi phân loại đều hiện "Chưa thoát" khi chưa thu/chưa ghi nợ; riêng
    /// AppDatHang có thêm nhánh "Chờ xác nhận" (chưa bấm xác nhận online) trước khi thành "Chưa
    /// thoát". Trước đây check laChoXacNhan trước ngayNo nên đơn Ship tạo tay ở quầy (không qua app,
    /// NgayXacNhanOnline luôn NULL) dù đã ghi nợ/đã giao ship từ lâu vẫn hiện "Chờ xác nhận".
    private var statusText: String? {
        if item.conLai <= 0.0 {
            // 09/12/2026 chủ quán chọn "Kiểu 2": nhãn giữ chữ gọn (Tiền mặt / Chuyển khoản / Ví Xu), trả từ 2
            // khoản trở lên thì số tiền từng khoản ở dòng xám nhỏ bên dưới (daTraText). Trả đúng 1 loại Xu
            // thì nhãn ghi rõ "Xu nạp" / "Xu tặng".
            if let p = cacKhoanDaTra, p.count == 1, p[0].1 == "nạp" || p[0].1 == "tặng" {
                return "Xu " + p[0].1
            }
            if item.isBank == true { return "Chuyển khoản" }
            return item.isXu == true ? "Ví Xu" : "Tiền mặt"
        }
        if !(item.ngayNo?.isEmpty ?? true) { return "Ghi nợ" }
        // 09/12/2026 chủ quán: chưa thoát mà đã trả một phần (thường là Xu trừ lúc đặt app) → nhãn
        // "Còn lại: 25.600", các khoản đã trả ở dòng xám nhỏ — trước chỉ "Chưa thoát" nên Xu tặng ở footer
        // không thấy trên thẻ nào.
        if daTraText != nil { return "Còn lại: " + Self.so(item.conLai) }
        return laChoXacNhan ? "Chờ xác nhận" : "Chưa thoát"
    }

    /// Các khoản đã trả (số tiền, tên): toàn Xu → "nạp"/"tặng"; lẫn tiền → "TM"/"CK"/"Xu nạp"/"Xu tặng".
    /// nil khi backend cũ chưa trả số tiền từng phương thức.
    private var cacKhoanDaTra: [(Double, String)]? {
        guard let tm = item.tienMatThu, let ck = item.chuyenKhoanThu, let xu = item.xuThu else { return nil }
        let tang = min(item.xuQuanTang ?? 0, xu)
        let toanXu = tm <= 0 && ck <= 0
        return [(tm, "TM"), (ck, "CK"), (xu - tang, toanXu ? "nạp" : "Xu nạp"), (tang, toanXu ? "tặng" : "Xu tặng")]
            .filter { $0.0 > 0 }
    }

    /// Dòng xám nhỏ dưới nhãn: "15.000 nạp + 5.400 tặng", "46.700 CK + 3.300 Xu tặng". Đơn chưa thoát (không
    /// ghi nợ, không chờ xác nhận) đã trả ≥1 khoản, hoặc đơn đã thoát trả từ 2 khoản trở lên.
    private var daTraText: String? {
        guard let p = cacKhoanDaTra, !p.isEmpty else { return nil }
        if item.conLai > 0 {
            guard item.ngayNo?.isEmpty ?? true, !laChoXacNhan else { return nil }
        } else if p.count < 2 {
            return nil
        }
        return p.map { "\(Self.so($0.0)) \($0.1)" }.joined(separator: " + ")
    }

    /// 25600 → "25.600" (bỏ "đ").
    private static func so(_ v: Double) -> String { String(HoaDonFormatting.money(v).dropLast()) }

    private var statusColor: Color {
        if item.conLai <= 0.0 { return (item.isBank == true) ? .brandPrimary : .successColor }
        if !(item.ngayNo?.isEmpty ?? true) { return .dangerColor }
        return laChoXacNhan ? .warningColor : .dangerColor
    }

    private var waitingMinutes: Int? {
        HoaDonFormatting.minutesSince(item.ngayGio, now: HoaDonFormatting.waitingEndDate(item, now: now))
    }

    private var waitingColor: Color { .textMuted }

    /// Shipper đánh dấu "Tí nữa chuyển khoản" (GhiChuShipper == chuỗi cố định, xem
    /// ShipperActionService.TiNuaChuyenKhoanAsync) — set được cho Ship/AppDatHang (ShipperQueryService
    /// trả cả 2 loại cho app shipper từ 2026-09-06), Mv không bao giờ có giá trị này.
    private var shipTiNuaChuyenKhoan: Bool {
        (item.phanLoai == "Ship" || item.phanLoai == "AppDatHang") && item.ghiChuShipper == "Tí nữa chuyển khoản" && item.conLai > 0
    }

    private var avatarShipper: String? {
        guard item.phanLoai == "Ship" || item.phanLoai == "AppDatHang",
              let n = item.nguoiShip, !n.isEmpty else { return nil }
        return n
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 21/11/2026: đơn đã có shipper → avatar shipper thay icon loại đơn (bỏ avatar nhỏ ở dòng tiêu đề).
            // 23/12/2026 chủ quán: giờ đặt đơn (10:20) chuyển xuống dưới avatar (trước đứng đầu dòng phân
            // loại). Cột avatar rộng cố định để tên khách các thẻ thẳng hàng.
            VStack(spacing: 4) {
                if let nguoiShip = avatarShipper {
                    ShipperAvatarView(name: nguoiShip, size: 36)
                } else {
                    IconBadge(symbol: AppIcon.phanLoai(item.phanLoai), color: HoaDonFormatting.phanLoaiColor(item.phanLoai))
                }
                Text(HoaDonFormatting.time(item.ngayGio))
                    .font(.caption).foregroundColor(.textMuted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: rongCotAvatar)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    // Dòng chật (cột phải "Chuyển khoản" rộng, cỡ chữ lớn): nhãn co chữ lại chứ không
                    // xuống dòng thành "App / Đenn".
                    Text(HoaDonFormatting.phanLoaiLabel(item.phanLoai))
                        .font(.caption.bold())
                        .foregroundColor(HoaDonFormatting.phanLoaiTextColor(item.phanLoai))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    // Mua hộ shipper tự đặt qua app — phân biệt với Mua hộ nhân viên nhập ở quầy.
                    if item.phanLoai == "Mh", item.datQuaApp == true {
                        Image(systemName: AppIcon.appDatHang).font(.caption2)
                    }
                    Spacer(minLength: 0)
                    // Mép phải cột trái — cột phải rộng cố định nên mốc này thẳng một cột mọi thẻ.
                    if let waitingMinutes {
                        HStack(spacing: 3) {
                            Image(systemName: "clock").font(.caption2)
                            Text(HoaDonFormatting.waitingText(waitingMinutes)).font(.caption2.bold())
                        }
                        .lineLimit(1)
                        .fixedSize()   // dòng tiêu đề chật (đơn App Đenn) từng bẻ badge thành "0 / phút"
                        // Không nền — chỉ chữ đổi màu theo mức chờ (xám / vàng ≥15p / đỏ ≥30p).
                        .foregroundColor(waitingColor)
                    }
                }
                Text(item.tenKhachHangText?.isEmpty == false ? item.tenKhachHangText! : (item.tenBan.map { "Bàn \($0)" } ?? "Khách lẻ"))
                    .font(.subheadline.bold())
                if (item.phanLoai == "Ship" || item.phanLoai == "AppDatHang"), let diaChi = item.diaChiText, !diaChi.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse").font(.caption2).foregroundColor(.textMuted)
                        Text(diaChi).font(.footnote).foregroundColor(.textMuted).lineLimit(1)
                    }
                }
                if showMon, let mon = item.tenMonSummary, !mon.isEmpty {
                    Text(mon).font(.footnote).foregroundColor(.textMuted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                if shipTiNuaChuyenKhoan {
                    HStack(spacing: 3) {
                        Image(systemName: "bell.fill").font(.caption2)
                        Text("Tí nữa CK").font(.caption2.bold())
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.warningColor)
                    .clipShape(Capsule())
                }
                Text(HoaDonFormatting.money(item.thanhTien)).font(.subheadline.bold())
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let statusText {
                    HStack(spacing: 3) {
                        if item.isBank == true, item.isAutoBank == true {
                            Image(systemName: AppIcon.tuDong).font(.caption2)
                        }
                        Text(statusText).font(.caption2.bold())
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(statusColor)
                    .clipShape(Capsule())
                }
                if let daTraText {
                    Text(daTraText).font(.caption2).foregroundColor(.textMuted)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(width: rongCotPhai, alignment: .trailing)
        }
        .padding(12)
        // 02/11/2026: cả thẻ đổ màu phân loại (đúng màu nền tròn icon cũ: 16% trên nền trắng) — icon
        // tròn bỏ nền riêng vì giờ trùng màu thẻ.
        // 09/11/2026: thẻ trắng bo 18 có bóng nhẹ (style app khách), vẫn phủ màu phân loại.
        .background(TheNen(phu: HoaDonFormatting.phanLoaiColor(item.phanLoai).opacity(0.16)))
    }
}

/// Khung chọn phân loại đơn khi bấm "+" — chọn xong đóng sheet này và mở HoaDonCreateFormView
/// (form đầy đủ: món/khách/giảm giá, xem HoaDonCreateFormView.swift). Phân loại chốt tại đây,
/// không đổi được nữa trong form (khớp yêu cầu "không cần" phần đổi phân loại/bàn giữa chừng).
private struct AddHoaDonSheet: View {
    let onPick: (String) -> Void
    let onPickGoiSom: (String, String, String) -> Void
    /// (items, ghiChu, warnings, khachHangId, maHoaDon, khachStore) — đơn đã map sẵn món từ store, xem AppOrderPickerSheet.
    let onPickAppOrder: ([DraftChiTiet], String, [String], String?, String?, AppOrderKhachStore) -> Void
    /// (items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId) — xem ImageOrderPickerSheet.
    /// khachHangId khớp qua alias đã học (KhachHangController.LearnAlias) khi khác nil.
    let onPickFromImage: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showGoiSom = false
    @State private var showAppOrder = false
    @State private var showImageOrder = false
    @State private var showTextOrder = false
    @State private var showPageOrder = false

    // Không có "App" ở đây: đơn App chỉ được tạo qua "Bắt đơn App" (nút riêng bên dưới, lấy từ store).
    private let categories: [(code: String, icon: String)] = [
        ("Ship", AppIcon.ship),
        ("Tại Chỗ", AppIcon.taiCho),
        ("Mv", AppIcon.muaVe),
        ("Mh", AppIcon.muaHo),
    ]

    var body: some View {
        NavigationStack {
            Group {
                VStack(spacing: 16) {
                    // Gom 4 phân loại về 1 hàng ngang (24/9, trước là 4 dòng riêng dài dòng) — mỗi ô
                    // icon + tên ngắn, vẫn giữ đúng màu/nhãn khớp HoaDonFormatting.
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.code) { cat in
                            Button { dismiss(); onPick(cat.code) } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: cat.icon).font(.title3)
                                    Text(HoaDonFormatting.phanLoaiLabel(cat.code)).font(.caption)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.roundedRectangle(radius: 12))
                            .tint(HoaDonFormatting.phanLoaiColor(cat.code))
                        }
                    }

                    Button { showGoiSom = true } label: {
                        HStack {
                            Image(systemName: "clock")
                            Text("Đơn 7h — khách hay gọi sớm")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(.brandPrimary)

                    Button { showAppOrder = true } label: {
                        HStack {
                            // Icon app Store (chủ quán gửi 20/12).
                            Image("IconStore")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                            Text("Bắt đơn App — lấy đơn từ store")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(.dangerColor)

                    // 19/12/2026: đọc thẳng tin nhắn Page Facebook (PageOrderPickerSheet) — khỏi chụp màn hình.
                    Button { showPageOrder = true } label: {
                        HStack {
                            // Icon app quản lý Page (chủ quán gửi 19/12) — nhân viên nhận ra ngay là tin nhắn Page.
                            Image("IconPage")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                            Text("Bắt đơn Page — lấy đơn từ FB")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(.brandPrimary)

                    Button { showImageOrder = true } label: {
                        HStack {
                            // Icon Messenger (chủ quán gửi 20/12) — ảnh chụp chat Messenger cá nhân là nguồn chính của nút này.
                            Image("IconMessenger")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                            Text("Bắt đơn từ ảnh — chat khách đặt món")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(.brandPrimary)

                    // Tạm ẩn (25/9, theo yêu cầu user) — giữ nguyên state/sheet/TextOrderPickerSheet
                    // bên dưới để bật lại dễ, chỉ bỏ nút bấm kích hoạt.
                    // Button { showTextOrder = true } label: {
                    //     HStack {
                    //         Text("💬")
                    //         Text("Bắt đơn từ tin nhắn — dán từ clipboard")
                    //         Spacer()
                    //         Image(systemName: "chevron.right").font(.caption)
                    //     }
                    // }
                    // .buttonStyle(.bordered)
                    // .buttonBorderShape(.roundedRectangle(radius: 12))
                    // .tint(.brandPrimary)

                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Thêm hoá đơn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showGoiSom) {
            KhachGoiSomSheet { khachHangId, tenSanPham, tenBienThe in
                showGoiSom = false
                dismiss()
                onPickGoiSom(khachHangId, tenSanPham, tenBienThe)
            }
        }
        .sheet(isPresented: $showAppOrder) {
            AppOrderPickerSheet { items, ghiChu, warnings, khachHangId, maHoaDon, khachStore in
                showAppOrder = false
                dismiss()
                onPickAppOrder(items, ghiChu, warnings, khachHangId, maHoaDon, khachStore)
            }
        }
        .sheet(isPresented: $showImageOrder) {
            ImageOrderPickerSheet { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                showImageOrder = false
                dismiss()
                onPickFromImage(items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon)
            }
        }
        .sheet(isPresented: $showPageOrder) {
            PageOrderPickerSheet { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                showPageOrder = false
                dismiss()
                onPickFromImage(items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon)
            }
        }
        .sheet(isPresented: $showTextOrder) {
            TextOrderPickerSheet { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                showTextOrder = false
                dismiss()
                onPickFromImage(items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// "Bắt đơn từ ảnh" — chọn/chụp 1-nhiều ảnh màn hình chat khách đặt món, gửi AI đọc (xem
/// OrderFromImageService, Backend). Chỉ những món khớp được SanPhamBienThe thật mới đưa vào draft —
/// món không khớp bị bỏ (giữ nguyên convention của "Bắt đơn App"), chỉ còn lại trong warnings để nhân
/// viên tự thêm tay bên form tạo đơn. tenKhach/sdt/diaChi chỉ là gợi ý điền sẵn ô nhập tay, KHÔNG tự
/// tạo/khớp KhachHang ở đây.
private struct ImageOrderPickerSheet: View {
    /// (items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId)
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [Data] = []
    @State private var loading = false
    @State private var loadError: String?
    // Mở thẳng picker ảnh ngay khi sheet hiện ra, khỏi bắt bấm thêm 1 lần "Chọn ảnh" thừa.
    @State private var pickerPresented = false
    @State private var tuLayAnh = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if loading {
                    Spacer()
                    if let d = images.first, let ui = UIImage(data: d) {
                        Image(uiImage: ui).resizable().scaledToFit()
                            .frame(maxHeight: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        if tuLayAnh {
                            Text("Ảnh chụp màn hình mới nhất").font(.footnote).foregroundColor(.textMuted)
                        }
                    }
                    ProgressView("Đang đọc ảnh bằng AI...")
                    Spacer()
                } else if images.isEmpty {
                    Text("Chọn ảnh chụp tin nhắn đặt món.")
                        .font(.subheadline)
                        .foregroundColor(.textMuted)
                        .multilineTextAlignment(.center)
                        .padding()
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(images.indices, id: \.self) { i in
                                if let ui = UIImage(data: images[i]) {
                                    ZStack(alignment: .topTrailing) {
                                        Image(uiImage: ui).resizable().scaledToFill()
                                            .frame(width: 90, height: 90).clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        Button { images.remove(at: i) } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.white)
                                                .background(Circle().fill(Color.black.opacity(0.6)))
                                        }
                                        .padding(4)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    .frame(height: 100)
                }

                if !loading {
                    Button { pickerPresented = true } label: {
                        Label("Chọn ảnh", systemImage: "photo.on.rectangle")
                    }

                    if let loadError {
                        Text(loadError).foregroundColor(.dangerColor).font(.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Spacer()

                    // Nút dự phòng khi AI đọc lỗi (loadError khác nil) — bấm chọn xong TỰ ĐỘNG xử lý
                    // luôn (xem loadPicked), nút này chỉ cần khi muốn thử lại đúng bộ ảnh đã chọn mà
                    // không chọn lại.
                    if !images.isEmpty {
                        Button {
                            Task { await process() }
                        } label: {
                            Text("Xử lý lại (\(images.count) ảnh)")
                                .fontWeight(.bold)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.brandPrimary)
                        .controlSize(.large)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    }
                }
            }
            .padding(.top)
            .navigationTitle("Bắt đơn từ ảnh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }.disabled(loading)
                }
            }
            // Chỉ 1 ảnh — user báo chọn nhiều ảnh thừa thao tác, chat mới nhất chụp 1 ảnh cuộn xuống
            // là đủ; giới hạn cứng luôn ở picker để chọn xong là xử lý ngay, khỏi phải bấm "Thêm" nếu
            // trót chọn quá 1 tấm.
            .photosPicker(isPresented: $pickerPresented, selection: $pickerItems, maxSelectionCount: 1, matching: .images)
            .onChange(of: pickerItems) { items in
                Task { await loadPicked(items) }
            }
            .task {
                // 20/12/2026 (chủ quán: khách nhắn Messenger cá nhân trên điện thoại): có ảnh chụp màn hình trong 15 phút
                // chưa đọc → lấy luôn, khỏi mở thư viện chọn ảnh. Không có / chỉ cho phép ảnh chọn lọc → mở picker như cũ.
                guard images.isEmpty else { return }
                if let anh = await AnhChupManHinh.moiNhat() {
                    tuLayAnh = true
                    images = [anh]
                    await process()
                } else {
                    pickerPresented = true
                }
            }
        }
    }

    private func loadPicked(_ items: [PhotosPickerItem]) async {
        // `pickerItems = []` bên dưới làm .onChange chạy lại với mảng rỗng — không chặn thì lần đó vẫn thấy
        // `images` còn ảnh và gọi AI lần 2 cho cùng ảnh (05/12/2026: BatDonAiLogs mỗi ảnh 2 dòng, tốn gấp đôi).
        guard !items.isEmpty else { return }
        for item in items {
            // Thư viện ảnh trả nguyên định dạng gốc (thường PNG cho screenshot) nhưng ta luôn khai
            // "image/jpeg" khi upload (APIClient.parseOrderImages) — Claude (khác gpt-5-nano) kiểm
            // tra khớp media type/byte thật rất chặt, lệch là 400 luôn. Ép về JPEG thật ngay khi
            // nạp, khỏi phải dò định dạng lúc build multipart.
            if let raw = try? await item.loadTransferable(type: Data.self),
               let ui = UIImage(data: raw), let jpeg = ui.jpegData(compressionQuality: 0.9) {
                images.append(jpeg)
            }
        }
        pickerItems = []

        // Chọn xong là xử lý luôn, khỏi bắt bấm thêm nút "Xử lý" — user chỉ cần thao tác đúng 1 lần
        // "Bắt đơn từ ảnh" → chọn ảnh xong tự chạy AI.
        if !images.isEmpty {
            await process()
        }
    }

    private func process() async {
        guard !loading else { return }
        loading = true
        loadError = nil
        defer { loading = false }
        let (result, message) = await APIClient.shared.parseOrderImages(images: images)
        guard let result, !result.items.isEmpty else {
            loadError = message ?? "Không đọc được đơn nào từ ảnh."
            return
        }

        // Món đã khớp vào draft (kèm topping có giá); món chưa có món thật (khách nhờ chọn…) hiện riêng trong form
        // tạo đơn để nhân viên chọn, không chỉ nằm ở dòng cảnh báo nhỏ (04/12/2026).
        let draftItems = result.draftItems
        if draftItems.isEmpty && result.chuaChon.isEmpty {
            loadError = "Không khớp được món nào với thực đơn — thử ảnh rõ hơn hoặc thêm tay."
            return
        }

        dismiss()
        onPick(draftItems, result.ghiChu ?? "", result.canhBaoKhac, result.tenKhach, result.soDienThoai, result.diaChi,
               result.khachHangId, result.chuaChon)
    }
}

/// "Bắt đơn từ tin nhắn" — text nhân viên đã copy sẵn từ Messenger/Zalo nằm trong clipboard hệ
/// thống (UIPasteboard), gửi thẳng AI đọc (xem OrderFromImageService.ParseFromTextAsync, Backend) mà
/// không cần chụp/chọn ảnh. Tự đọc clipboard + xử lý ngay khi sheet hiện ra — cùng 1 thao tác như
/// ImageOrderPickerSheet (bấm nút → xong).
private struct TextOrderPickerSheet: View {
    /// (items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId)
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var loading = false
    @State private var loadError: String?
    @State private var hasClipboardText = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if loading {
                    Spacer()
                    ProgressView("Đang đọc tin nhắn bằng AI...")
                    Spacer()
                } else {
                    Spacer()
                    Text(hasClipboardText
                         ? "Không đọc được đơn nào từ tin nhắn đã copy."
                         : "Clipboard trống — copy tin nhắn đặt món rồi bấm lại.")
                        .font(.subheadline)
                        .foregroundColor(.textMuted)
                        .multilineTextAlignment(.center)
                        .padding()

                    if let loadError {
                        Text(loadError).foregroundColor(.dangerColor).font(.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Button {
                        Task { await process() }
                    } label: {
                        Text("Thử lại")
                            .fontWeight(.bold)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brandPrimary)
                    .controlSize(.large)
                    .padding(.horizontal)
                    Spacer()
                }
            }
            .padding(.top)
            .navigationTitle("Bắt đơn từ tin nhắn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }.disabled(loading)
                }
            }
            .task { await process() }
        }
    }

    private func process() async {
        let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        hasClipboardText = !text.isEmpty
        guard !text.isEmpty else { return }

        loading = true
        loadError = nil
        defer { loading = false }
        let (result, message) = await APIClient.shared.parseOrderText(text)
        guard let result, !result.items.isEmpty else {
            loadError = message ?? "Không đọc được đơn nào từ tin nhắn."
            return
        }

        // Cùng cách "Bắt đơn từ ảnh": món đã khớp vào draft (kèm topping), món chưa chọn hiện riêng trong form.
        let draftItems = result.draftItems
        if draftItems.isEmpty && result.chuaChon.isEmpty {
            loadError = "Không khớp được món nào với thực đơn — thử thêm tay."
            return
        }

        dismiss()
        onPick(draftItems, result.ghiChu ?? "", result.canhBaoKhac, result.tenKhach, result.soDienThoai, result.diaChi,
               result.khachHangId, result.chuaChon)
    }
}

/// "Bắt đơn App" — danh sách đơn đang chờ từ store (shippershipping), chọn 1 đơn để tải chi tiết
/// (món đã map sẵn SanPhamBienTheId thật) rồi mở form tạo đơn App đã điền sẵn. Khớp GetDonAsync
/// (Desktop, HoaDonTabControl.Board.cs).
private struct AppOrderPickerSheet: View {
    /// (items, ghiChu, warnings, khachHangId, maHoaDon, khachStore)
    let onPick: ([DraftChiTiet], String, [String], String?, String?, AppOrderKhachStore) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var orders: [AppOrderSummaryDto] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var fetchingId: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    fullScreenLoading()
                } else if let loadError {
                    Text(loadError).foregroundColor(.dangerColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if orders.isEmpty {
                    Text("Không tìm thấy đơn nào.").foregroundColor(.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(orders) { order in
                        Button { Task { await pick(order) } } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(order.customerName.isEmpty ? order.code : order.customerName)
                                        .font(.subheadline.bold())
                                    if order.isImported {
                                        Text("Đã bắt đơn")
                                            .font(.caption2.bold())
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.successColor)
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                    Text(HoaDonFormatting.money(order.total))
                                        .font(.subheadline.bold()).foregroundColor(.primary)
                                }
                                if !order.address.isEmpty {
                                    Text(order.address).font(.caption).foregroundColor(.textMuted).lineLimit(1)
                                }
                                HStack {
                                    Text(order.displayTime).font(.caption2).foregroundColor(.textMuted)
                                    Spacer()
                                    if let shipperName = order.shipperName, !shipperName.isEmpty {
                                        Text(shipperName).font(.caption.bold()).foregroundColor(.brandPrimary)
                                    }
                                    if fetchingId == order.id { ProgressView().scaleEffect(0.7) }
                                }
                            }
                        }
                        .disabled(fetchingId != nil)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                }
            }
            .navigationTitle("Bắt đơn App")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .task {
            let result = await APIClient.shared.getAppOrderList()
            orders = result.orders
            loadError = result.message
            loading = false
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func pick(_ order: AppOrderSummaryDto) async {
        fetchingId = order.id
        let result = await APIClient.shared.getAppOrderDetail(order.id)
        fetchingId = nil
        guard let detail = result.detail else {
            loadError = result.message ?? "Không lấy được chi tiết đơn."
            return
        }
        // Fallback order.code nếu server cũ chưa trả maHoaDon trong detail.
        onPick(buildDraftItems(from: detail), detail.ghiChu ?? "", result.warnings, detail.khachHangId,
               detail.maHoaDon ?? order.code, detail.khachStore)
    }

    /// Guid rỗng = server không khớp được topping theo tên (MapBienThe/ToppingDtos phía server) —
    /// bỏ qua, không gửi lên vì backend AddAsync sẽ insert ToppingId rỗng gây lỗi FK.
    private func buildDraftItems(from detail: AppOrderDetailDto) -> [DraftChiTiet] {
        (detail.chiTietHoaDons ?? []).map { ct in
            let toppings = (ct.toppingDtos ?? [])
                .filter { $0.soLuong > 0 && $0.id != "00000000-0000-0000-0000-000000000000" }
                .map { DraftTopping(toppingId: $0.id, ten: $0.ten, gia: $0.gia, soLuong: $0.soLuong) }
            return DraftChiTiet(
                sanPhamBienTheId: ct.sanPhamBienTheId, tenSanPham: ct.tenSanPham, tenBienThe: ct.tenBienThe,
                soLuong: ct.soLuong, donGia: ct.donGia, toppings: toppings
            )
        }
    }
}

/// "Đơn 7h" — danh sách khách hay gọi trước 7h sáng, chọn 1 khách để mở form tạo đơn Ship đã
/// điền sẵn khách + món cuối họ từng gọi. Khớp KhachGoiSomAsync/OpenKhachGoiSom (Desktop,
/// HoaDonTabControl.Board.cs) — server đã gộp sẵn 70% khách quen/30% khách mới, sort theo SoLan.
private struct KhachGoiSomSheet: View {
    /// (khachHangId, tenSanPham, tenBienThe)
    let onPick: (String, String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var items: [KhachHangGoiSomDto] = []
    @State private var loading = true

    private var regulars: [KhachHangGoiSomDto] { items.filter { !$0.laKhachMoi } }
    private var moi: [KhachHangGoiSomDto] { items.filter { $0.laKhachMoi } }

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    fullScreenLoading()
                } else if items.isEmpty {
                    Text("Chưa có dữ liệu khách hay gọi trước 7h.")
                        .foregroundColor(.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        if !regulars.isEmpty {
                            Section {
                                ForEach(regulars) { row($0) }
                            }
                        }
                        if !moi.isEmpty {
                            Section("Khách mới") {
                                ForEach(moi) { row($0) }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                }
            }
            .navigationTitle("Khách hay gọi trước 7h")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
        .task {
            items = await APIClient.shared.getKhachHangHayGoiSom()
            loading = false
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ item: KhachHangGoiSomDto) -> some View {
        Button {
            onPick(item.khachHangId, item.tenSanPham, item.tenBienThe)
        } label: {
            HStack(spacing: 12) {
                KhachAvatarView(ten: item.ten, anh: item.anh)
                Text(item.ten).font(.subheadline.bold())
                    // không ghim thì đường kẻ bám chữ cái tạm của ảnh đang tải → mỗi dòng dài ngắn khác nhau
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer()
                Text(monText(item)).font(.caption).foregroundColor(.textMuted).lineLimit(1)
            }
        }
    }

    private func monText(_ item: KhachHangGoiSomDto) -> String {
        guard !item.tenSanPham.isEmpty else { return "" }
        if item.tenBienThe.isEmpty || item.tenBienThe == "Mặc định" || item.tenBienThe == "Size Chuẩn" {
            return item.tenSanPham
        }
        return "\(item.tenSanPham) (\(item.tenBienThe))"
    }
}

/// Ảnh chụp màn hình mới nhất (≤ 15 phút, chưa đọc lần nào) cho "Bắt đơn từ ảnh". Cần quyền Ảnh "Toàn bộ" (tự xin ở
/// đây); quyền "Ảnh đã chọn" thì trả nil để mở picker.
enum AnhChupManHinh {
    private static let khoaDaDung = "batDonAnh.anhChupDaDung"

    static func moiNhat() async -> Data? {
        var quyen = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if quyen == .notDetermined { quyen = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
        guard quyen == .authorized else { return nil }

        let opts = PHFetchOptions()
        opts.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0 AND creationDate > %@",
                                     PHAssetMediaSubtype.photoScreenshot.rawValue, Date().addingTimeInterval(-15 * 60) as NSDate)
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: .image, options: opts).firstObject,
              asset.localIdentifier != UserDefaults.standard.string(forKey: khoaDaDung) else { return nil }

        let data: Data? = await withCheckedContinuation { cont in
            let ro = PHImageRequestOptions()
            ro.isNetworkAccessAllowed = true
            ro.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: ro) { d, _, _, _ in cont.resume(returning: d) }
        }
        // Ép JPEG thật (Claude kiểm media type khớp byte) — như loadPicked.
        guard let data, let ui = UIImage(data: data), let jpeg = ui.jpegData(compressionQuality: 0.9) else { return nil }
        // Đánh dấu đã dùng: mở lại "Bắt đơn từ ảnh" không đọc lại đúng ảnh này (tránh đơn trùng + tốn AI).
        UserDefaults.standard.set(asset.localIdentifier, forKey: khoaDaDung)
        return jpeg
    }
}
