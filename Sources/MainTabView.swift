import SwiftUI
import UIKit

/// 7 mục: Thống kê + 4 tab dùng hàng ngày (Hoá đơn/Thanh toán/Công nợ/Chi tiêu) + Công việc + Menu.
/// Dùng thanh tab TỰ VẼ (không phải SwiftUI `TabView`) vì `TabView` trên iPhone kế thừa hành vi
/// `UITabBarController`: quá 5 mục sẽ tự gộp mục thứ 5 trở đi vào 1 tab "More" do hệ thống sinh ra
/// (chỉ hiện 4 icon + "More"), không cách nào tắt được từ SwiftUI. Với 7 mục cần hiện ĐỦ cùng lúc,
/// phải tự vẽ thanh tab để né giới hạn cứng đó.
/// Menu (Công cụ/Tài khoản/Danh mục quản trị) là tab thứ 7 — trước đây mở bằng vuốt từ cạnh phải
/// (drawer/side-menu), đã bỏ vuốt (khó phát hiện, hay đụng gesture khác) và chuyển hẳn thành tab
/// bình thường (2026-09-30).
/// Không có tab "Tạo hoá đơn" (bỏ qua theo yêu cầu — làm sau cùng CreatePlus).
enum MainTab: CaseIterable {
    case thongKe, hoaDon, thanhToan, congNo, chiTieu, congViec, menu

    /// Rút ngắn còn 1 từ mỗi tab (2026-09-30) — 7 tab chen thanh tab tự vẽ, tên dài 2 từ bị chật/xuống dòng.
    var label: String {
        switch self {
        case .thongKe: "Kê"
        case .hoaDon: "Đơn"
        case .thanhToan: "Tiền"
        case .congNo: "Nợ"
        case .chiTieu: "Chi"
        case .congViec: "Việc"
        case .menu: "Menu"
        }
    }

    /// Đổi lại SF Symbol (revert 2026-09-15, đợt đổi sang emoji 2026-09-13 chỉ áp dụng phần còn lại
    /// của app) — cho phép tint theo .foregroundColor để đánh dấu tab đang chọn (xem tabBar).
    var icon: String {
        switch self {
        case .thongKe: "chart.pie"
        case .hoaDon: "doc.text"
        case .thanhToan: "creditcard"
        case .congNo: "exclamationmark.circle"
        case .chiTieu: "banknote"
        // "checklist" (không có ".fill") từng làm icon BIẾN MẤT khi chọn tab — iconFilled tự nối
        // ".fill" nhưng symbol đó không tồn tại nên Image render rỗng. checkmark.square/.fill có
        // từ iOS 13, chắc chắn có cả 2 biến thể.
        case .congViec: "checkmark.square"
        case .menu: "line.3.horizontal.circle"
        }
    }

    /// Bản .fill cùng tên — hiện khi tab đang được chọn, để khớp cảm giác native TabView.
    var iconFilled: String { "\(icon).fill" }
}

struct MainTabView: View {
    @Binding var isLoggedIn: Bool
    @ObservedObject private var activeTab = ActiveTab.shared
    @ObservedObject private var deepLink = DeepLinkRouter.shared
    @ObservedObject private var congViecBadge = CongViecBadge.shared
    @ObservedObject private var thongBaoBadge = ThongBaoBadge.shared
    @ObservedObject private var canhBaoBadge = CanhBaoBadge.shared
    @State private var showThongBaoSheet = false
    @State private var showTroLySheet = false
    /// Mặc định Hoá đơn dù Thống kê xếp trước về vị trí hiển thị — mở app luôn vào tab Hoá đơn
    /// theo yêu cầu, thứ tự khai báo trong MainTab không nhất thiết khớp mục mặc định.
    @State private var selection: MainTab = .hoaDon
    /// Cổng vào tab Kê/Tiền/Việc (user 01/11/2026): còn món L/XL chưa duyệt công thức thì phải duyệt xong
    /// 1 món mới được vào. Model riêng, không dùng chung với TroLyView.
    @StateObject private var duyetCongThuc = DuyetCongThucSizeModel()
    /// Ảnh menu chờ chọn món — đứng TRƯỚC duyệt công thức ở cùng cổng (user 17/11/2026).
    @StateObject private var duyetAnh = DuyetAnhMenuModel()
    @State private var anhVuaMo: String?
    @State private var tabChoDuyet: MainTab?
    @State private var monVuaMo: String?
    @State private var dangMoTab = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch selection {
                case .thongKe: ThongKeView(notificationBell: AnyView(notificationBell))
                case .hoaDon: HoaDonListView(notificationBell: AnyView(notificationBell))
                case .thanhToan: ThanhToanListView(notificationBell: AnyView(notificationBell))
                case .congNo: CongNoListView(notificationBell: AnyView(notificationBell))
                case .chiTieu: ChiTieuListView(notificationBell: AnyView(notificationBell))
                case .congViec: CongViecListView(notificationBell: AnyView(notificationBell))
                case .menu: MoreMenuView(isLoggedIn: $isLoggedIn)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            tabBar
        }
        .sheet(isPresented: $showThongBaoSheet) {
            ThongBaoNoiBoListView()
        }
        .sheet(isPresented: $showTroLySheet) {
            NavigationStack {
                TroLyView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Xong") { showTroLySheet = false }.foregroundColor(.white)
                        }
                    }
            }
        }
        .task { await thongBaoBadge.refresh() }
        .task { await canhBaoBadge.refresh() }
        .onChange(of: showTroLySheet) { dangMo in
            if !dangMo { Task { await canhBaoBadge.refresh() } }
        }
        // Bấm push "Trợ lý: cần xử lý" — onAppear cho trường hợp app mở nguội từ push (cờ bật trước khi view có).
        .onChange(of: deepLink.moTroLy) { mo in if mo { moTroLyTuPush() } }
        .onAppear { if deepLink.moTroLy { moTroLyTuPush() } }
        .onChange(of: selection) { newValue in
            switch newValue {
            case .hoaDon: activeTab.tab = .hoaDon
            case .thanhToan: activeTab.tab = .thanhToan
            case .congNo: activeTab.tab = .congNo
            case .chiTieu: activeTab.tab = .chiTieu
            case .congViec: activeTab.tab = .congViec
            default: activeTab.tab = .other
            }
            // Rời tab Công việc (vừa tick/thêm xong) hoặc mở lại app — làm mới số badge luôn khớp,
            // không chỉ dựa vào CongViecListView.load() (không mở tab đó lần nào sau khi mở app
            // thì vẫn cần 1 lần tải để có số ban đầu).
            Task { await congViecBadge.refresh() }
        }
        // Link "trasuaapp://khachhang/{id}" bấm từ Danh bạ chỉ mang được khách đến app qua tab Hoá
        // đơn (nơi có sheet tạo đơn) — chuyển tab trước, HoaDonListView tự đọc deepLink để mở sheet.
        .onChange(of: deepLink.khachHangIdToOrder) { id in
            if id != nil { selection = .hoaDon }
        }
        .task { await congViecBadge.refresh() }
        // Gắn ở cấp màn hình, không gắn trong nội dung tab: sheet gắn trong List bị đóng ngay khi List
        // vẽ lại (gặp thật 23/10).
        .sheet(item: Binding(get: { duyetCongThuc.dangSua }, set: { duyetCongThuc.dangSua = $0 }),
               onDismiss: xongDuyetCongThuc) { mon in
            duyetCongThucMonSheet(mon: mon, model: duyetCongThuc)
        }
        .sheet(item: Binding(get: { duyetAnh.dangDuyet }, set: { duyetAnh.dangDuyet = $0 }),
               onDismiss: xongDuyetAnh) { anh in
            DuyetAnhMenuSheet(anh: anh, model: duyetAnh)
        }
        .modifier(HoiNgayNghiModifier())
    }

    /// Kê + Việc phải duyệt xong mới vào (user 22/11/2026: bỏ "Duyệt sau"; Chi bỏ cổng cùng ngày); mỗi lần duyệt mở khoá 60 phút (90 → 60 ngày 20/12/2026 để duyệt nhanh hơn).
    /// Đơn, Tiền, Nợ, Chi, Menu vào thẳng.
    private static let tabCanDuyet: Set<MainTab> = [.thongKe, .congViec]
    private static let moKhoaKey = "duyetCongThucMoKhoaDen"
    private static let moKhoaGiay: TimeInterval = 3600
    private var dangMoKhoa: Bool { Date().timeIntervalSince1970 < UserDefaults.standard.double(forKey: Self.moKhoaKey) }

    /// Bấm tab Kê: còn món chưa duyệt thì mở bảng duyệt món đầu (vừa bán gần nhất),
    /// duyệt xong mới chuyển tab. Tải lỗi / hết món thì vào thẳng — đừng khoá nhân viên vì mạng.
    private func chonTab(_ tab: MainTab) {
        guard Self.tabCanDuyet.contains(tab), tab != selection, !dangMoKhoa else {
            selection = tab
            return
        }
        guard !dangMoTab else { return }
        dangMoTab = true
        Task {
            // Còn ảnh menu chờ chọn món thì duyệt ảnh trước; hết ảnh (hoặc tải lỗi) mới tới duyệt công thức.
            if await duyetAnh.load(), let anh = duyetAnh.items.first {
                dangMoTab = false
                tabChoDuyet = tab
                anhVuaMo = anh.ma
                duyetAnh.dangDuyet = anh
                return
            }
            // Luôn tải lại: định lượng cũ mà mở sửa rồi Lưu sẽ tạo trùng dòng (xem DuyetCongThucSizeModel.load).
            let taiDuoc = await duyetCongThuc.load()
            dangMoTab = false
            guard taiDuoc, let mon = duyetCongThuc.monChuaDuyet.first else {
                selection = tab
                return
            }
            tabChoDuyet = tab
            monVuaMo = mon.id
            duyetCongThuc.dangSua = mon
        }
    }

    /// Sheet duyệt đóng: món vừa mở đã hết trong danh sách chưa duyệt (Lưu & duyệt gọi load lại trước
    /// khi đóng) thì cho vào tab; bấm Huỷ thì ở lại tab cũ.
    private func xongDuyetCongThuc() {
        guard let tab = tabChoDuyet, let monId = monVuaMo else { return }
        tabChoDuyet = nil
        monVuaMo = nil
        if !duyetCongThuc.monChuaDuyet.contains(where: { $0.id == monId }) {
            UserDefaults.standard.set(Date().timeIntervalSince1970 + Self.moKhoaGiay, forKey: Self.moKhoaKey)
            selection = tab
        }
    }

    /// Sheet ảnh đóng: chỉ cho vào tab khi đã duyệt HẾT ảnh chờ (chủ quán 17/11/2026). Bấm Huỷ giữa chừng = ở lại.
    private func xongDuyetAnh() {
        guard let tab = tabChoDuyet, anhVuaMo != nil else { return }
        tabChoDuyet = nil
        anhVuaMo = nil
        if duyetAnh.items.isEmpty { selection = tab }
    }

    /// Icon chuông đặt làm trailing TRONG header riêng của 6 tab (Thống kê/Hoá đơn/Thanh toán/Công
    /// nợ/Chi tiêu/Công việc — khớp pattern AppDatHangIOS/MainTabView.swift, notificationBell truyền
    /// AnyView xuống qua init) — thay cho bản nổi cố định .overlay(alignment: .topTrailing) trên
    /// toàn màn hình trước đây (2026-10-03). Overlay nổi tự nó vẫn bấm được (verify qua test tay),
    /// nhưng không cần thiết: AppDatHangIOS chưa bao giờ cần nổi, và tự tính padding theo chiều cao
    /// header (topSafeAreaInset + HeaderBarMetrics...) dễ lệch mỗi khi 1 tab đổi layout header — đặt
    /// thẳng vào HStack header của từng tab (view con tự layout, không phải tính tay) bền hơn. Icon
    /// trắng không cần nền tròn riêng vì 6 tab này đều có header tinted brandPrimary. Riêng tab Menu
    /// (thứ 7) KHÔNG có chuông — không có header riêng, theo yêu cầu không cần thêm cho tab đó.
    /// Nút ✨ Trợ lý ảo + chuông — gắn chung vào thanh tiêu đề mọi tab, nên trợ lý mở được từ bất kỳ đâu
    /// (18/10/2026, user không muốn phải vào Menu > Trợ lý ảo).
    private var notificationBell: some View {
        HStack(spacing: 14) {
            Button { showTroLySheet = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 18))
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30)
                    // Số việc "Cần xử lý" chưa tick (chỉ Admin thấy).
                    if canhBaoBadge.soViec > 0 {
                        Text(canhBaoBadge.soViec > 99 ? "99+" : "\(canhBaoBadge.soViec)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.dangerColor)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white, lineWidth: 1.2))
                            .offset(x: 6, y: -4)
                    }
                }
            }
            .accessibilityLabel("Trợ lý ảo")
            chuong
        }
    }

    private func moTroLyTuPush() {
        deepLink.moTroLy = false
        showThongBaoSheet = false
        showTroLySheet = true
    }

    private var chuong: some View {
        Button { showThongBaoSheet = true } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.white)
                    .frame(width: 30, height: 30)
                if thongBaoBadge.unreadCount > 0 {
                    Text(thongBaoBadge.unreadCount > 99 ? "99+" : "\(thongBaoBadge.unreadCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.dangerColor)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white, lineWidth: 1.2))
                        .offset(x: 6, y: -4)
                }
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Button {
                    chonTab(tab)
                } label: {
                    VStack(spacing: 3) {
                        // Khung cố định 22x22 cho icon — ZStack không có frame rõ ràng khiến badge
                        // (đặt lệch ra ngoài bằng .offset) trồi hẳn lên khỏi hàng tab, đè lên vùng
                        // nội dung phía trên (2026-09-28, phản hồi "layout vỡ trận"). Có frame cố
                        // định thì badge dù lệch ra ngoài vẫn tính từ đúng góc icon, không bay lung tung.
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: selection == tab ? tab.iconFilled : tab.icon)
                                .font(.system(size: 20))
                                .frame(width: 22, height: 22)
                            if tab == .congViec, congViecBadge.pendingCount > 0 {
                                Text(congViecBadge.pendingCount > 99 ? "99+" : "\(congViecBadge.pendingCount)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 3)
                                    .padding(.vertical, 1)
                                    .background(Color.dangerColor)
                                    .clipShape(Capsule())
                                    .offset(x: 6, y: -4)
                            }
                        }
                        .frame(width: 22, height: 22)
                        Text(tab.label)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundColor(selection == tab ? .brandPrimary : .textMuted)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
        // Trước 2026-10-03 root ignoresSafeArea(edges: .bottom) nên phải tự cộng tay safe area đáy
        // vào đây (xem AppMobileIOSApp.swift) — đã bỏ, giờ để SwiftUI tự đẩy VStack lên khỏi vùng
        // safe area đáy/home indicator, chỉ cần padding nhỏ cho thoáng.
        .padding(.bottom, 4)
        .background(.bar)
    }
}

/// Dòng Menu có biểu tượng màu thương hiệu ĐẶT CỨNG. Trước đây biểu tượng chỉ nhận màu từ `.tint(.brandPrimary)` gắn ngoài List,
/// nhưng List tạo dòng lười (lúc cuộn tới) và đôi lúc dòng mới tạo chưa nhận tint → hiện xanh dương mặc định của iOS cho tới khi
/// List vẽ lại (20/11/2026, chủ quán gửi 2 ảnh lệch màu).
private struct MenuLabel: View {
    let tieuDe: String
    let icon: String
    init(_ tieuDe: String, _ icon: String) { self.tieuDe = tieuDe; self.icon = icon }
    var body: some View {
        // Cùng kiểu icon, chữ, khoảng cách với các dòng Trợ lý ảo (02/01/2027).
        HStack(spacing: 12) {
            Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(Color.brandPrimary).frame(width: 24)
            Text(tieuDe).font(.body.weight(.medium))
        }
        .padding(.vertical, 4)
    }
}

private struct MoreMenuView: View {
    @Binding var isLoggedIn: Bool
    @State private var isSyncingContacts = false
    @AppStorage(ContactSyncService.khoaLanChay) private var danhBaLanChay = ""
    @State private var syncResultMessage: String?
    @State private var showAccessDeniedAlert = false
    @State private var showLogoutConfirm = false
    @State private var showSwitchConfirm = false
    @State private var isSwitchingAccount = false
    @State private var switchError: String?

    // Chạm tên tài khoản ở Menu là đổi qua tài khoản còn lại (admin ↔ ty), khỏi đăng xuất rồi gõ
    // lại. Mật khẩu lấy từ Keychain (MatKhauDaLuu) — tài khoản đó phải đăng nhập tay trên máy này
    // ít nhất 1 lần.
    private static let taiKhoanChuyenNhanh = ["admin", "ty"]

    private var taiKhoanKhac: String {
        Prefs.lastTaiKhoan.lowercased() == "ty" ? "admin" : "ty"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // Công tắc đứng đầu Menu, trên Trợ lý ảo (chủ quán chốt 20/11/2026).
                    NavigationLink {
                        CongTacView()
                    } label: {
                        MenuLabel("Công tắc", "lightbulb")
                    }

                    NavigationLink {
                        TroLyView()
                    } label: {
                        MenuLabel("Trợ lý ảo", "sparkles")
                    }
                }

                Section("Bán hàng") {
                    NavigationLink {
                        SanPhamListView()
                    } label: {
                        MenuLabel("Sản phẩm", "cup.and.saucer")
                    }
                    NavigationLink {
                        ToppingListView()
                    } label: {
                        MenuLabel("Topping", "birthday.cake")
                    }
                    NavigationLink {
                        CongThucListView()
                    } label: {
                        MenuLabel("Công thức", "list.clipboard")
                    }
                    NavigationLink {
                        GiaRiengListView()
                    } label: {
                        MenuLabel("Giá riêng", "tag")
                    }
                    // "Ảnh menu" hiện lại 20/11/2026: chỉ lấy ảnh của món khác (không chụp/chọn từ thư viện).
                    NavigationLink {
                        SanPhamHinhAnhListView()
                    } label: {
                        MenuLabel("Ảnh menu", "photo")
                    }
                }

                Section("Kho") {
                    NavigationLink {
                        GiaNguyenLieuView()
                    } label: {
                        MenuLabel("Nguyên liệu & giá", "leaf")
                    }
                    NavigationLink {
                        TonKhoListView()
                    } label: {
                        MenuLabel("Tồn kho", "shippingbox")
                    }
                    NavigationLink {
                        LayHangManView()
                    } label: {
                        MenuLabel("Lên đơn lấy hàng", "cart.badge.plus")
                    }
                }

                Section("Khách hàng") {
                    NavigationLink {
                        KhachHangListView()
                    } label: {
                        MenuLabel("Khách hàng", "person.2")
                    }
                    // Graylist (25/12/2026): khách bị hạn chế Xu hộp quà. Chỉ chủ quán thấy, máy chủ cũng chỉ cho Admin.
                    if Prefs.lastTaiKhoan.lowercased() == "admin" {
                        NavigationLink {
                            GraylistView()
                        } label: {
                            MenuLabel("Graylist", "hand.raised")
                        }
                    }
                    NavigationLink {
                        TenDuongListView()
                    } label: {
                        MenuLabel("Tên đường", "signpost.right")
                    }
                    // Bản đồ offline; bản Apple Maps cũ mở bằng nút quả táo trên thanh tiêu đề của màn này.
                    NavigationLink {
                        BanDoOfflineView()
                    } label: {
                        MenuLabel("Bản đồ khách hàng", "map")
                    }
                    NavigationLink {
                        VoucherListView()
                    } label: {
                        MenuLabel("Voucher", "ticket")
                    }
                    NavigationLink {
                        ThongBaoQuanListView()
                    } label: {
                        MenuLabel("Thông báo/Khuyến mãi", "megaphone")
                    }
                    NavigationLink {
                        GamificationConfigView()
                    } label: {
                        MenuLabel("Cấu hình App khách", "gift")
                    }
                    NapXuCheDoRow()
                }

                Section("Hệ thống") {
                    NavigationLink {
                        ThongBaoMayView()
                    } label: {
                        MenuLabel("Thông báo trên máy này", "bell")
                    }
                    NavigationLink {
                        CauHinhAppNhanVienView()
                    } label: {
                        MenuLabel("Cấu hình App nhân viên", "bell.badge")
                    }
                    // Bật lại máy chủ, sửa DNS, nhập khoá API (02/01/2027). Trợ lý ảo chỉ hiện tình trạng, chạm cũng vào màn này.
                    if Prefs.lastTaiKhoan.lowercased() == "admin" {
                        NavigationLink {
                            MayChuContaboView()
                        } label: {
                            MenuLabel("Máy chủ", "server.rack")
                        }
                        NavigationLink {
                            TenMienView()
                        } label: {
                            MenuLabel("Tên miền", "globe")
                        }
                    }
                }

                // Quy tắc 02/01/2027: Trợ lý ảo chỉ để xem (trừ Cần xử lý), việc sửa/cấu hình/bật tắt nằm ở Menu.
                Section("Công cụ kỹ thuật") {
                    NavigationLink {
                        VideoThoaiView()
                    } label: {
                        MenuLabel("Video Thoại", "film")
                    }

                    NavigationLink {
                        TtsSoundsView()
                    } label: {
                        MenuLabel("Âm báo đã tải", "speaker.wave.2")
                    }

                    // Chỉ Admin dùng được (backend tự chặn role khác) — vẫn hiện link cho mọi tài
                    // khoản, bấm vào mới báo lỗi nếu không phải Admin (giống các màn khác, không gài
                    // thêm cổng client-side).
                    NavigationLink {
                        AdminQueryView()
                    } label: {
                        MenuLabel("SQL nhanh", "terminal")
                    }

                    // Chat với Gemini (agy) trên máy dev qua wifi quán — cần địa chỉ bí mật, chỉ chủ quán có.
                    NavigationLink {
                        GeminiMayDevView()
                    } label: {
                        MenuLabel("Gemini máy dev", "sparkles")
                    }

                    // Bot voucher Shopee của chủ quán (27/12/2026): gạt là lưu luôn. Chỉ chủ quán thấy, máy chủ cũng chỉ cho Admin.
                    if Prefs.lastTaiKhoan.lowercased() == "admin" {
                        BotVoucherRow()
                    }
                }

                Section {
                    if let name = Prefs.displayName, !name.isEmpty {
                        Button {
                            showSwitchConfirm = true
                        } label: {
                            HStack {
                                MenuLabel(name, "person.circle")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if isSwitchingAccount {
                                    ProgressView()
                                } else {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(isSwitchingAccount)
                    }
                    // Gộp "Thiết bị đăng nhập" + "Đổi mật khẩu" (16/12/2026): tài khoản → máy đang đăng nhập, ngắt kết
                    // nối, đổi mật khẩu.
                    NavigationLink {
                        TaiKhoanQuanLyView()
                    } label: {
                        MenuLabel("Quản lý tài khoản", "person.badge.key")
                    }
                    Button {
                        Task { await syncContacts() }
                    } label: {
                        HStack {
                            HStack(spacing: 12) {
                                Image(systemName: "person.crop.rectangle.stack").font(.body.weight(.semibold))
                                    .foregroundStyle(Color.brandPrimary).frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Đồng bộ danh bạ").font(.body.weight(.medium))
                                    if !danhBaLanChay.isEmpty {
                                        Text(danhBaLanChay).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer()
                            if isSyncingContacts {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isSyncingContacts)
                    Button(role: .destructive) {
                        showLogoutConfirm = true
                    } label: {
                        MenuLabel("Đăng xuất", "rectangle.portrait.and.arrow.right")
                    }
                } footer: {
                    Text("Đưa tên khách vào Danh bạ để hiện tên khi gọi đến.\nPhiên bản \(appVersionString)")
                }
            }
            // Bỏ hẳn thanh tiêu đề "Menu" phía trên (không cần vùng top màu như các tab khác, và
            // không cần chuông thông báo ở đây theo yêu cầu) — tabBar bên dưới đã tự có nhãn "Menu"
            // rồi (2026-09-28).
            .scrollContentBackground(.hidden)
            .background(Color.appNen)
            .navigationBarHidden(true)
            .tint(.brandPrimary)
            .popupHost { host in
                host
                    .alert("Đồng bộ danh bạ", isPresented: Binding(get: { syncResultMessage != nil }, set: { if !$0 { syncResultMessage = nil } })) {
                        Button("OK") { syncResultMessage = nil }
                    } message: {
                        Text(syncResultMessage ?? "")
                    }
                    // Hỏi lại trước khi đăng xuất — trước đây chạm 1 lần là văng ra màn đăng nhập.
                    .confirmationDialog("Đăng xuất khỏi thiết bị này?", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
                        Button("Đăng xuất", role: .destructive) {
                            Prefs.clear()
                            Prefs.manualLogout = true
                            isLoggedIn = false
                        }
                        Button("Huỷ", role: .cancel) {}
                    }
                    .confirmationDialog("Chuyển sang tài khoản \(taiKhoanKhac)?", isPresented: $showSwitchConfirm, titleVisibility: .visible) {
                        Button("Chuyển sang \(taiKhoanKhac)") {
                            Task { await switchAccount() }
                        }
                        Button("Huỷ", role: .cancel) {}
                    }
                    .alert("Không chuyển được tài khoản", isPresented: Binding(get: { switchError != nil }, set: { if !$0 { switchError = nil } })) {
                        Button("OK") { switchError = nil }
                    } message: {
                        Text(switchError ?? "")
                    }
                    .alert("Chưa cấp quyền Danh bạ", isPresented: $showAccessDeniedAlert) {
                        Button("Mở Cài đặt") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        Button("Huỷ", role: .cancel) {}
                    } message: {
                        Text("Vào Cài đặt > ĐENN > Danh bạ để bật quyền truy cập trước khi đồng bộ.")
                    }
            }
        }
    }

    // CI stamp gitSha vào CFBundleShortVersionString + build time (UTC) vào CFBundleVersion (xem
    // .github/workflows/build-ios.yml) — hiện ra đây để biết chắc điện thoại đang chạy bản build
    // nào, tránh nhầm "chưa cài bản mới" khi test tính năng vừa sửa.
    private var appVersionString: String {
        let sha = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let buildTime = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(sha) (\(buildTime))"
    }

    private func switchAccount() async {
        let target = taiKhoanKhac
        guard Self.taiKhoanChuyenNhanh.contains(target) else { return }
        guard let matKhau = MatKhauDaLuu.lay(target) else {
            switchError = "Máy này chưa lưu mật khẩu tài khoản \(target). Đăng xuất rồi đăng nhập \(target) bằng tay 1 lần, lần sau chạm tên là chuyển được."
            return
        }
        isSwitchingAccount = true
        defer { isSwitchingAccount = false }

        // Gỡ APNs token khỏi phiên CŨ trước (vẫn đang dùng token cũ) — backend push tới mọi phiên
        // nhân viên có token, phiên cũ giữ token thì máy này nhận mỗi thông báo 2 lần.
        _ = await APIClient.shared.registerApnsDeviceToken(nil)

        switch await APIClient.shared.login(taiKhoan: target, matKhau: matKhau) {
        case .success(let resp):
            guard let token = resp.token else {
                switchError = "Phản hồi từ server không hợp lệ."
                PushNotifications.requestAndRegister()
                return
            }
            // clear() trước: saveSession bỏ qua displayName/refreshToken rỗng, không clear thì có
            // thể giữ nhầm tên/refresh token của tài khoản cũ.
            Prefs.clear()
            Prefs.lastTaiKhoan = target
            Prefs.saveSession(token: token, refreshToken: resp.refreshToken, displayName: resp.tenHienThi ?? target)
            NotificationCenter.default.post(name: .accountSwitched, object: nil)
        case .rejected(let message):
            // Mật khẩu đã lưu sai (vừa đổi mật khẩu) — bỏ đi để lần sau báo rõ "chưa lưu".
            MatKhauDaLuu.xoa(target)
            switchError = message
            PushNotifications.requestAndRegister()
        case .networkError:
            switchError = "Không kết nối được server, thử lại sau."
            PushNotifications.requestAndRegister()
        }
    }

    private func syncContacts() async {
        isSyncingContacts = true
        defer { isSyncingContacts = false }

        // Tải lỗi thì DỪNG và báo rõ — trước đây coi như 0 khách, báo "Tạo mới 0, cập nhật 0" như
        // thể đồng bộ xong.
        guard let khachHangs = await APIClient.shared.getAllKhachHangOrNil() else {
            syncResultMessage = "Không tải được danh sách khách hàng — kiểm tra mạng rồi thử lại."
            return
        }
        do {
            let result = try await ContactSyncService.sync(khachHangs: khachHangs)
            if result.failed == 0 { ContactSyncService.luuVanTay(khachHangs) }
            ContactSyncService.ghiLanChay(result.summary.lowercased())
            syncResultMessage = result.summary
        } catch ContactSyncService.SyncError.accessDenied {
            showAccessDeniedAlert = true
        } catch {
            syncResultMessage = "Đồng bộ thất bại: \(error.localizedDescription)"
        }
    }
}
