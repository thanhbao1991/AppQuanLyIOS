import AudioToolbox
import Combine
import Foundation
import SwiftUI

/// Tab hiện đang xem — set bởi MainTabView, đọc bởi các List view để quyết định có tự làm mới khi
/// nhận signal hay không (chỉ tab đang xem mới reload, tab khác chờ đến khi user chuyển sang).
enum AppTab { case hoaDon, thanhToan, congNo, chiTieu, congViec, other }

@MainActor
final class ActiveTab: ObservableObject {
    static let shared = ActiveTab()
    @Published var tab: AppTab = .hoaDon
}

/// Số việc nội bộ CHƯA hoàn thành — hiện badge đỏ trên icon tab Công việc (MainTabView.tabBar).
/// Không có SignalR broadcast riêng cho CongViecNoiBo, nên tự refresh() ở vài điểm: MainTabView
/// mở app/đổi tab, và CongViecListView.load() (sau khi thêm/tick xong 1 việc) — đủ để badge luôn
/// khớp thực tế mà không cần polling nền.
@MainActor
final class CongViecBadge: ObservableObject {
    static let shared = CongViecBadge()
    @Published var pendingCount: Int = 0

    func refresh() async {
        // Tải lỗi thì GIỮ số cũ — không được về 0 (nhìn như đã làm hết việc) chỉ vì rớt mạng.
        guard let items = await APIClient.shared.getCongViecList() else { return }
        pendingCount = items.filter { !$0.daHoanThanh }.count
    }
}

/// Số thông báo nội bộ CHƯA XEM — hiện badge đỏ trên icon chuông (HoaDonListView). Tự refresh khi
/// nhận SignalR "ThongBaoNoiBo" bất kể tab đang xem (khác CongViecBadge, không cần ai gọi tay) —
/// InternalNotificationService (Backend) bắn signal này ngay sau khi lưu xong, xem ThongBaoNoiBoService.
@MainActor
final class ThongBaoBadge: ObservableObject {
    static let shared = ThongBaoBadge()
    @Published var unreadCount: Int = 0
    private var cancellable: AnyCancellable?

    private init() {
        cancellable = EntityChangeBus.shared.$lastEvent.sink { [weak self] event in
            guard let event, event.entityName.lowercased() == "thongbaonoibo" else { return }
            Task { await self?.refresh() }
        }
    }

    func refresh() async {
        unreadCount = await APIClient.shared.getThongBaoUnreadCount()
    }
}

struct EntityChangedEvent: Equatable {
    let entityName: String
    let action: String
    let id: String
    let ts = Date()

    static func == (lhs: EntityChangedEvent, rhs: EntityChangedEvent) -> Bool { lhs.ts == rhs.ts }
}

/// Cầu nối SignalRClient → SwiftUI. Mỗi List view subscribe qua .onChange(of: bus.lastEvent) và tự
/// lọc theo entityName + ActiveTab.shared.tab liên quan đến mình.
@MainActor
final class EntityChangeBus: ObservableObject {
    static let shared = EntityChangeBus()
    @Published var lastEvent: EntityChangedEvent?
    /// Câu ngắn giải thích tại sao vừa rung — hiện qua ToastBannerView (xem ContentView) rồi tự tắt.
    /// Trước đây rung/"ting" xong không hiện gì, nhân viên không biết vừa có chuyện gì mà phải tự mở
    /// app dò từng tab.
    @Published var toastText: String?
    /// Nhãn ngắn đứng đầu banner (vd "Thu tiền mặt", "Xoá đơn") — TÁCH riêng khỏi toastText để hiện
    /// đậm/khác cỡ chữ với phần chi tiết, khớp phản hồi "đọc khó hiểu" (trước đây chỉ có mỗi phần
    /// chi tiết "Bàn 5 120.000" không nói rõ vừa xảy ra chuyện gì).
    @Published var toastLabel: String = ""
    @Published var toastColor: Color = .brandPrimary
    @Published var toastIcon: String = "bell.fill"
    private var toastDismissTask: Task<Void, Never>?

    func post(_ entityName: String, _ action: String, _ id: String, voice: String = "") {
        if ["sanpham", "nhomsanpham", "topping"].contains(entityName.lowercased()) {
            Task { await APIClient.shared.xoaCacheSanPham() }
        }
        lastEvent = EntityChangedEvent(entityName: entityName, action: action, id: id)
        notifyReceived(entityName: entityName, action: action, voice: voice)
    }

    /// Vuốt lên để tắt SỚM banner đang hiện (SignalToastBanner) — chỉ tắt cái đang hiện, không tắt
    /// cơ chế thông báo nói chung, signal tiếp theo vẫn hiện bình thường.
    func dismissToast() {
        toastDismissTask?.cancel()
        toastText = nil
    }

    /// Rung + "ting" mỗi khi app đang mở nhận signal real-time (bất kể entity nào) — cho nhân viên
    /// biết có cập nhật mới mà không cần dán mắt vào màn hình. post() chỉ được gọi từ callback
    /// SignalRClient (xem ContentView) nên chỉ kêu khi kết nối đang sống, tức app đang mở.
    private func notifyReceived(entityName: String, action: String, voice: String) {
        // Signal ThongBaoNoiBo đã có push APNs (banner + đọc tiêu đề tts_*.wav) — không toast/ting/rung nữa.
        // lastEvent vẫn đã được post ở trên nên badge chuông vẫn tự cập nhật.
        if entityName.lowercased() == "thongbaonoibo" { return }

        // Chỉ rung + toast, không "ting": tiếng dành riêng cho push (đọc tiêu đề).
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)

        let style = Self.style(entityName: entityName, action: action)
        toastLabel = style.label
        toastColor = style.color
        toastIcon = style.icon
        toastText = Self.reasonText(voice: voice)
        toastDismissTask?.cancel()
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled else { return }
            self?.toastText = nil
        }
    }

    /// voice là chuỗi "hiển thị||đọc" backend gửi kèm (xem BaseApiController.NotifyEntityChanged) —
    /// lấy phần hiển thị làm dòng chi tiết bên dưới nhãn đậm (toastLabel). Rỗng nếu backend không
    /// gửi voice riêng cho signal này (vd ROLLBACK/PRINT) — banner chỉ còn icon + nhãn, khỏi lặp lại
    /// ý ("Hoàn tác thanh toán" + "Hoá đơn hoàn tác" trùng nghĩa).
    private static func reasonText(voice: String) -> String {
        voice.components(separatedBy: "||").first?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    /// Nhãn + màu + icon theo (entityName, action) — quyết định nền banner và chữ đậm đầu dòng.
    /// Màu khớp bộ token dùng xuyên suốt app (HoaDonFormatting.swift): xanh dương = tạo/thu CK, xanh
    /// lá = thu tiền mặt, đỏ = xoá/ghi nợ, vàng = sửa/hoàn tác, hồng = ship, xám = khác.
    private static func style(entityName: String, action: String) -> (label: String, color: Color, icon: String) {
        if entityName.lowercased() == "hoadon" {
            switch action {
            case "CREATE": return ("Đơn mới", .brandPrimary, "plus.circle.fill")
            case "UPDATE": return ("Sửa đơn", .warningColor, AppIcon.sua)
            case "DEL": return ("Xoá đơn", .dangerColor, AppIcon.xoa)
            case "F1": return ("Thu tiền mặt", .successColor, AppIcon.tienMat)
            case "F4": return ("Thu chuyển khoản", .brandPrimary, AppIcon.chuyenKhoan)
            case "F4Auto": return ("Tự thu chuyển khoản", .brandPrimary, AppIcon.tuDong)
            case "F12": return ("Ghi nợ", .dangerColor, AppIcon.ghiNo)
            case "ESC", "ESC_KHANH": return ("Chuyển đi ship", .pinkColor, AppIcon.ship)
            case "ROLLBACK": return ("Hoàn tác thanh toán", .warningColor, "↩️")
            case "PRINT": return ("Yêu cầu in", .textMuted, "printer.fill")
            default: break
            }
        }
        switch action {
        case "created": return ("\(entityLabel(entityName)) mới", .brandPrimary, "plus.circle.fill")
        case "updated": return ("\(entityLabel(entityName)) cập nhật", .warningColor, AppIcon.sua)
        case "deleted": return ("\(entityLabel(entityName)) đã xoá", .dangerColor, AppIcon.xoa)
        case "reordered": return ("\(entityLabel(entityName)) sắp xếp lại", .textMuted, "arrow.up.arrow.down")
        default: return (entityLabel(entityName), .textMuted, "bell.fill")
        }
    }

    private static func entityLabel(_ entityName: String) -> String {
        switch entityName.lowercased() {
        case "hoadon": return "Hoá đơn"
        case "khachhang": return "Khách hàng"
        case "chitiethoadonthanhtoan": return "Thanh toán"
        case "chitieuhangngay": return "Chi tiêu"
        case "congviecnoibo": return "Công việc"
        case "phiendangnhap": return "Đăng nhập"
        case "thongbaonoibo": return "Thông báo"
        case "sanpham": return "Sản phẩm"
        case "nguyenlieu": return "Nguyên liệu"
        default: return entityName
        }
    }

}

private struct EntityChangeListener: ViewModifier {
    let entityNames: Set<String>
    let tab: AppTab
    let action: () -> Void
    @ObservedObject private var bus = EntityChangeBus.shared
    @ObservedObject private var activeTab = ActiveTab.shared
    /// Debounce: giờ cao điểm nhiều hoá đơn/thanh toán dồn dập bắn liên tiếp nhiều signal, mỗi signal
    /// trước đây gọi action() (thường là load() — 1 lượt fetch + rebuild toàn bộ list) riêng lẻ, gây
    /// giật khi nhân viên đang thao tác trên tab đó. Gộp các signal đến trong vòng 1.2s thành 1 lần
    /// gọi action() duy nhất (huỷ hẹn giờ cũ, đặt lại mỗi lần có signal mới).
    @State private var debounceTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content.onChange(of: bus.lastEvent) { event in
            guard let event, entityNames.contains(event.entityName), activeTab.tab == tab else { return }
            debounceTask?.cancel()
            debounceTask = Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled else { return }
                action()
            }
        }
    }
}

extension View {
    /// Tự làm mới khi nhận signal thuộc 1 trong entityNames, CHỈ khi tab đang xem (activeTab) trùng tab.
    func onEntityChanged(_ entityNames: Set<String>, tab: AppTab, perform: @escaping () -> Void) -> some View {
        modifier(EntityChangeListener(entityNames: entityNames, tab: tab, action: perform))
    }
}
