import Foundation

/// Xếp nhóm các thẻ Trợ lý ảo (chủ quán 02/01/2027: "trợ lý ảo chỉ xem, menu xem và có cấu hình"). App tự xếp, không dùng tên nhóm
/// máy chủ gửi — trừ câu MỚI chưa có trong danh sách dưới thì rơi về nhóm gần nhất, không bao giờ mất.
/// "Cần xử lý" là phần duy nhất có nút bấm ở Trợ lý, luôn đứng đầu màn.
enum TroLyNhom: String, CaseIterable {
    case tienLuong = "Tiền & lương"
    case homNay = "Hôm nay"
    case hangHoa = "Hàng hoá"
    case khachApp = "Khách & App"

    /// Việc phải thao tác đã dời sang Menu → không hiện ở Trợ lý dù máy chủ vẫn gửi.
    static let daSangMenu: Set<String> = ["lay-hang"]

    private static let thuTu: [(TroLyNhom, [String])] = [
        (.homNay, ["doanh-thu", "ban-chay"]),
        (.hangHoa, ["can-nhap", "ton-kho", "ban-chay-30-ngay", "man-bao-hoa"]),
        (.khachApp, ["khach-quen-vang", "man-gio-vang-khach", "app-phan-tich", "app-thong-ke-ngay", "app-thong-ke-thang",
                     "thong-ke-xu", "thong-ke-may", "zalo-zns", "bat-don-ai"]),
    ]

    static func cua(ma: String, nhomMayChu: String?) -> TroLyNhom {
        if nhomMayChu == "Chi Phí" { return .tienLuong }
        if let n = thuTu.first(where: { $0.1.contains(ma) })?.0 { return n }
        return nhomMayChu == "Hàng Hoá" ? .hangHoa : .khachApp
    }

    /// Thẻ của nhóm theo đúng thứ tự trên; câu lạ đứng cuối nhóm, giữ thứ tự máy chủ.
    func loc(_ ds: [TroLyCauHoi]) -> [TroLyCauHoi] {
        let uuTien = Self.thuTu.first { $0.0 == self }?.1 ?? []
        return ds.filter { !Self.daSangMenu.contains($0.ma) && Self.cua(ma: $0.ma, nhomMayChu: $0.nhom) == self }
            .enumerated()
            .sorted { a, b in
                let x = uuTien.firstIndex(of: a.element.ma) ?? Int.max, y = uuTien.firstIndex(of: b.element.ma) ?? Int.max
                return x != y ? x < y : a.offset < b.offset
            }
            .map(\.element)
    }
}
