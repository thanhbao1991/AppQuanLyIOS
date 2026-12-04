import SwiftUI
import UIKit

/// Poll CHỈ khi sheet "Xem màn hình" đang mở VÀ app đang mở (start/stop theo `isLoggedIn`/scenePhase ở
/// ContentView, batDauXem/thoiXem theo sheet). Đây là store dùng chung DUY NHẤT — `DesktopScreenView`
/// chỉ đọc `@Published`, không tự poll riêng. Ảnh lần xem trước được giữ lại để mở sheet có hình ngay.
@MainActor
final class DesktopScreenStore: ObservableObject {
    static let shared = DesktopScreenStore()
    private init() {}

    /// Tên máy cố định — đúng máy POS thật đang chạy Desktop client (xem memory
    /// `feedback_138_kill_no_ask`), không còn cho chọn máy khác nữa.
    private let targetLabel = "DESKTOP-118TMVD"

    @Published var image: UIImage?
    /// Quá lâu không có khung hình mới (Desktop tắt/mất mạng) — server trả kèm tuổi khung hình qua
    /// header, không đo timestamp cục bộ để tránh lệch đồng hồ máy.
    @Published var isStale = false

    private var pollTask: Task<Void, Never>?
    /// App đang mở (đã đăng nhập, ở foreground) — ContentView gọi start()/stop().
    private var appHoatDong = false
    /// Sheet "Xem màn hình" đang hiện. 05/12/2026: trước đây poll 2 lần/giây SUỐT lúc mở app dù không ai xem —
    /// mỗi GET frame làm backend tưởng "có người xem" (DesktopScreenController, xem 10 giây) nên máy quầy đẩy ảnh
    /// 2 lần/giây cả ngày. Giờ chỉ hỏi khi sheet đang mở; mở sheet thấy ảnh cũ ~1–2 giây rồi mới có ảnh tươi.
    private var dangXem = false

    func start() { appHoatDong = true; capNhatPoll() }
    func stop() { appHoatDong = false; capNhatPoll() }
    func batDauXem() {
        dangXem = true
        if image != nil { isStale = true }   // ảnh lần xem trước — báo "đang kết nối" tới khi có ảnh tươi
        capNhatPoll()
    }
    func thoiXem() { dangXem = false; capNhatPoll() }

    private func capNhatPoll() {
        if appHoatDong && dangXem {
            if pollTask == nil { pollTask = Task { await pollLoop() } }
        } else {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    private let intervalNs: UInt64 = 500_000_000
    /// Máy quầy tắt / chưa mở Desktop (404 hoặc ảnh cũ hơn 10 giây): hỏi thưa 3 giây/lần thay vì 2 lần/giây.
    private let intervalThuaNs: UInt64 = 3_000_000_000

    /// Poll mỗi 500ms tới khi bị stop() — khớp Desktop up mỗi 500ms (xem `DesktopScreenUploader.cs`).
    /// Không tìm thấy khung (Desktop chưa mở app, chưa từng POST lần nào) hay lỗi mạng chỉ giữ
    /// nguyên spinner, không báo lỗi cho người dùng — máy POS thật hay khởi động Desktop client trễ
    /// hơn lúc mở app này.
    /// Nhịp tự bù (đo elapsed thật, chỉ đợi phần còn thiếu) — trước đây `sleep` 500ms CỐ ĐỊNH sau
    /// mỗi request khiến khoảng cách thật giữa 2 lần fetch trôi dần lên >1s khi request nào đó chậm
    /// (mạng chờn), biểu hiện thành đồng hồ "Chờ" hiển thị nhảy 2 giây thay vì 1.
    private func pollLoop() async {
        let moLuc = DispatchTime.now()
        while !Task.isCancelled {
            let start = DispatchTime.now()
            var mayTat = true
            if let result = await APIClient.shared.getDesktopScreenFrame(label: targetLabel),
               let decoded = UIImage(data: result.data) {
                image = decoded
                isStale = result.ageMs > 2000
                mayTat = result.ageMs > 10_000
            } else if image != nil {
                isStale = true
            }
            // 5 giây đầu luôn hỏi nhanh: máy quầy đang rảnh (1 ảnh/phút) cần ~2 giây mới chuyển sang đẩy nhanh.
            let moChuaLau = DispatchTime.now().uptimeNanoseconds - moLuc.uptimeNanoseconds < 5_000_000_000
            let nhip = mayTat && !moChuaLau ? intervalThuaNs : intervalNs
            let elapsedNs = DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds
            let remainingNs = elapsedNs < nhip ? nhip - elapsedNs : 0
            if remainingNs > 0 {
                try? await Task.sleep(nanoseconds: remainingNs)
            }
        }
    }
}

/// Xem cửa sổ app Desktop client (POS) đang chạy trên máy — chỉ mở từ icon cạnh nút "+" ở tab
/// Hoá đơn (`HoaDonListView`, dạng sheet giống form thêm hoá đơn). Ảnh lấy thẳng từ
/// `DesktopScreenStore.shared` (chỉ poll khi sheet đang mở, xem trên) — mở sheet là có ảnh lần trước
/// ngay, không phải chờ request đầu tiên.
/// (2026-08-27: đổi hẳn từ SignalR push sang HTTP GET polling — Desktop tự POST ảnh HoaDonGrid lên
/// Backend mỗi 500ms (xem `DesktopScreenUploader.cs`). Không còn khái niệm "kết nối"/connectionId gì
/// để bị lệch — mỗi request độc lập, request trước rớt không ảnh hưởng request sau. Trước đây qua
/// SignalR hub (StartWatchingDesktop/GetConnectedDesktops) đã gặp nhiều bug do phải khớp đúng 1
/// connectionId đang sống tại đúng thời điểm — xem lịch sử trong memory `project_desktop_screen_view_ios`.)
/// READ-ONLY thuần. Desktop chỉ chụp đúng vùng `HoaDonGrid` (control luôn Visibility=Visible +
/// RenderTargetBitmap) chứ không phải toàn màn hình — nhận được dù Desktop đang xem tab khác. Ảnh
/// hiển thị NGUYÊN TỈ LỆ (`.scaledToFit`, không crop/pan/zoom) để khỏi méo hình.
struct DesktopScreenView: View {
    @ObservedObject private var store = DesktopScreenStore.shared

    @Environment(\.dismiss) private var dismiss

    /// Chiều cao sheet tính THẲNG từ chiều rộng màn hình — xem giải thích trong bản gốc trước đây:
    /// `presentationDetents` phải đặt NGOÀI `NavigationStack` mới được SwiftUI áp dụng đúng.
    private let navBarHeightEstimate: CGFloat = 44
    private var contentHeight: CGFloat { screenWidth / screenAspectRatio }

    var body: some View {
        NavigationStack {
            screenArea
                .background(Color(.systemBackground))
                .navigationTitle("Xem màn hình")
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
        .presentationDetents([.height(contentHeight + navBarHeightEstimate)])
        .presentationDragIndicator(.visible)
        .onAppear { store.batDauXem() }
        .onDisappear { store.thoiXem() }
    }

    /// Khung đen chỉ cao vừa đúng theo tỉ lệ ảnh nhận được (Desktop chụp `HoaDonGrid` — thường lùn,
    /// rộng hơn nhiều so với màn hình dọc điện thoại).
    @ViewBuilder
    private var screenArea: some View {
        ZStack {
            Color.black

            if let image = store.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView().tint(.white)
            }

            if store.isStale {
                VStack(spacing: 8) {
                    ProgressView().tint(.white)
                    Text("Đang kết nối lại...")
                        .foregroundStyle(.white)
                }
                .padding(20)
                .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(width: screenWidth, height: screenWidth / screenAspectRatio)
    }

    private var screenWidth: CGFloat { UIScreen.main.bounds.width }

    private var screenAspectRatio: CGFloat {
        guard let image = store.image, image.size.height > 0 else { return 16.0 / 9.0 }
        return image.size.width / image.size.height
    }
}
