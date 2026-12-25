import UIKit
import UserNotifications

/// Cầu nối APNs — SwiftUI App không có hook nhận device token, phải qua UIApplicationDelegate.
/// Chỉ lo phần đăng ký/nhận token; xin quyền + gọi registerForRemoteNotifications() nằm ở
/// LoginView (sau khi đăng nhập) và ContentView (khi mở app với phiên cũ còn hiệu lực).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Phải có ngay lúc mở app — app bị VoIP push (quầy gọi) đánh thức thì nhận push qua registry này.
        CuocGoiQuay.shared.batDau()
        // Vùng 100m quanh nhà (tự bật công tắc): iOS đánh thức app đã tắt khi chạm vòng, delegate phải có sẵn từ lúc mở.
        if !RuntimeEnv.isRunningUnitTests { NhaGeofence.shared.khoiDong() }
        return true
    }

    // Không có hàm này thì iOS im lặng nuốt push khi app đang mở — cần để vẫn đọc tiêu đề (âm tts_*.wav).
    // Push là kênh chính cho thông báo nội bộ; signal ThongBaoNoiBo trong EntityChangeBus không toast/kêu nữa để khỏi trùng.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.content.userInfo["mo"] as? String == "troLy" {
            Task { await CanhBaoBadge.shared.refresh() }
        }
        return [.banner, .list, .sound]
    }

    // Bấm vào push: "mo" = việc cần làm (backend ApnsPushService): "troLy" mở Trợ lý ảo; "moiApp" (đơn đang giao của khách
    // chưa có app) hiện 3 nút Business Suite / Messenger / Zalo để mời cài app.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let mo = info["mo"] as? String, hoaDonId = info["hoaDonId"] as? String
        if mo == "troLy" {
            await MainActor.run { DeepLinkRouter.shared.moTroLy = true }
        } else if mo == "moiApp", let hoaDonId {
            await MoiCaiApp.hienChonKenh(hoaDonId: hoaDonId)
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task {
            _ = await APIClient.shared.registerApnsDeviceToken(token)
        }
    }

    // Silent push (backend vừa sinh âm báo tên khách mới) → tải file về Library/Sounds.
    // nonisolated(nonsending): SDK iOS 26 khai báo hàm này chạy theo ngữ cảnh của bên gọi — viết đúng như vậy thì
    // userInfo ([AnyHashable: Any], không Sendable) không phải chuyển qua ranh giới actor (Swift 6 báo lỗi cả bản
    // main actor lẫn bản nonisolated thường, Xcode 26.3). TtsSoundSync.sync() là @MainActor nên tự về main thread.
    nonisolated(nonsending) func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard userInfo["ttsSync"] != nil else { return .noData }
        await TtsSoundSync.sync()
        return .newData
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("[APNs] Đăng ký remote notification thất bại: \(error)")
    }
}

enum PushNotifications {
    /// Xin quyền (lần đầu) rồi đăng ký remote notification — gọi mỗi khi app vào trạng thái đã đăng
    /// nhập (login mới + mở app với phiên cũ còn hiệu lực), vì token APNs có thể đổi giữa các lần.
    /// Không chặn luồng gọi (fire-and-forget) — không có gì để người dùng chờ ở đây.
    static func requestAndRegister() {
        CuocGoiQuay.shared.guiTokenLenServer()
        Task {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else { return }
            await MainActor.run {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }
}
