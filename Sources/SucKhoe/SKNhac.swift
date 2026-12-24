import Foundation
import UserNotifications

/// Thông báo cục bộ của Sổ sức khoẻ (không qua máy chủ push): tái khám, hẹn tiêm, giờ uống thuốc. Mỗi lần mở mini app /
/// sửa dữ liệu thì xoá hết thông báo "sk." cũ rồi đặt lại từ danh sách nhắc của máy chủ. iOS giữ tối đa 64 thông báo chờ
/// cho cả app — mini app dùng tối đa 40, chừa phần cho tính năng khác.
enum SKNhac {
    static let tienTo = "sk."
    private static let khoaBat = "sk.nhacBat"
    static let toiDa = 40

    static var bat: Bool {
        get { UserDefaults.standard.object(forKey: khoaBat) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: khoaBat) }
    }

    private struct YeuCau {
        let id: String
        let tieuDe: String
        let noiDung: String
        let luc: DateComponents
        let lap: Bool
        let sapXep: Date
    }

    static func dongBo(_ ds: [SKNhacHen]) async {
        let tt = UNUserNotificationCenter.current()
        let cho = await tt.pendingNotificationRequests()
        let cu = cho.map { $0.identifier }.filter { $0.hasPrefix(tienTo) }
        if !cu.isEmpty { tt.removePendingNotificationRequests(withIdentifiers: cu) }
        guard bat, !ds.isEmpty else { return }

        var caiDat = await tt.notificationSettings()
        if caiDat.authorizationStatus == .notDetermined {
            _ = try? await tt.requestAuthorization(options: [.alert, .sound, .badge])
            caiDat = await tt.notificationSettings()
        }
        guard caiDat.authorizationStatus == .authorized || caiDat.authorizationStatus == .provisional else { return }

        let ds = lapDanhSach(ds, bay: Date())
        for y in ds.prefix(toiDa) {
            let nd = UNMutableNotificationContent()
            nd.title = y.tieuDe
            nd.body = y.noiDung
            nd.sound = .default
            nd.threadIdentifier = "suc-khoe"
            let kichHoat = UNCalendarNotificationTrigger(dateMatching: y.luc, repeats: y.lap)
            try? await tt.add(UNNotificationRequest(identifier: y.id, content: nd, trigger: kichHoat))
        }
    }

    /// Số thông báo sẽ đặt (để hiện ở màn Nhắc hẹn).
    static func soSeDat(_ ds: [SKNhacHen]) -> Int { min(lapDanhSach(ds, bay: Date()).count, toiDa) }

    private static func lapDanhSach(_ ds: [SKNhacHen], bay: Date) -> [YeuCau] {
        let lich = SKNgay.lich
        var henNgay: [YeuCau] = []
        var thuoc: [YeuCau] = []

        func tp(_ d: Date, gio: Int, phut: Int) -> (DateComponents, Date)? {
            var c = lich.dateComponents([.year, .month, .day], from: d)
            c.hour = gio
            c.minute = phut
            c.timeZone = SKNgay.vn
            guard let luc = lich.date(from: c), luc > bay else { return nil }
            return (c, luc)
        }

        for n in ds where n.loai != "thuoc" {
            guard let ngay = SKNgay.doc(n.thoiGian) else { continue }
            let tieuDe = n.loai == "tiem" ? "Hẹn tiêm chủng" : "Tái khám"
            if let truoc = lich.date(byAdding: .day, value: -1, to: ngay), let (c, luc) = tp(truoc, gio: 19, phut: 0) {
                henNgay.append(YeuCau(id: "\(tienTo)\(n.loai).\(n.id).truoc", tieuDe: "Ngày mai — \(tieuDe)",
                                      noiDung: n.tieuDe + (n.noiDung.map { " · \($0)" } ?? ""), luc: c, lap: false, sapXep: luc))
            }
            if let (c, luc) = tp(ngay, gio: 7, phut: 0) {
                henNgay.append(YeuCau(id: "\(tienTo)\(n.loai).\(n.id).ngay", tieuDe: "Hôm nay — \(tieuDe)",
                                      noiDung: n.tieuDe + (n.noiDung.map { " · \($0)" } ?? ""), luc: c, lap: false, sapXep: luc))
            }
        }

        let homNay = lich.startOfDay(for: bay)
        for n in ds where n.loai == "thuoc" {
            let batDau = SKNgay.doc(n.thoiGian).map { lich.startOfDay(for: $0) } ?? homNay
            let ketThuc = SKNgay.doc(n.ngayKetThuc).map { lich.startOfDay(for: $0) }
            let noiDung = (n.noiDung?.isEmpty == false ? n.noiDung! : "Đến giờ uống thuốc")
            for g in n.gioUong {
                let p = g.split(separator: ":").compactMap { Int($0) }
                guard p.count == 2 else { continue }
                if ketThuc == nil && batDau <= homNay {
                    // Uống dài ngày: 1 thông báo lặp mỗi ngày.
                    var c = DateComponents()
                    c.hour = p[0]
                    c.minute = p[1]
                    let luc = tp(homNay, gio: p[0], phut: p[1])?.1 ?? (lich.date(byAdding: .day, value: 1, to: homNay) ?? bay)
                    thuoc.append(YeuCau(id: "\(tienTo)thuoc.\(n.id).\(p[0]).\(p[1])", tieuDe: n.tieuDe, noiDung: noiDung,
                                        luc: c, lap: true, sapXep: luc))
                } else {
                    // Có ngày kết thúc / chưa tới ngày bắt đầu: đặt từng ngày (tối đa 14 ngày tới, mở app là đặt tiếp).
                    let tu = max(batDau, homNay)
                    let gioiHan = lich.date(byAdding: .day, value: 13, to: homNay) ?? homNay
                    let den = min(ketThuc ?? gioiHan, gioiHan)
                    var ngay = tu
                    while ngay <= den {
                        if let (c, luc) = tp(ngay, gio: p[0], phut: p[1]) {
                            let khoa = lich.dateComponents([.month, .day], from: ngay)
                            thuoc.append(YeuCau(id: "\(tienTo)thuoc.\(n.id).\(khoa.month ?? 0)-\(khoa.day ?? 0).\(p[0]).\(p[1])",
                                                tieuDe: n.tieuDe, noiDung: noiDung, luc: c, lap: false, sapXep: luc))
                        }
                        guard let sau = lich.date(byAdding: .day, value: 1, to: ngay) else { break }
                        ngay = sau
                    }
                }
            }
        }

        // Hẹn khám/tiêm luôn được ưu tiên; phần còn lại cho thuốc, gần nhất trước.
        return henNgay.sorted { $0.sapXep < $1.sapXep } + thuoc.sorted { $0.sapXep < $1.sapXep }
    }
}
