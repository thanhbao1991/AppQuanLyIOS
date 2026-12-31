import SwiftUI

/// Thống kê theo ngày — port từ TraSuaApp.Desktop/Controls/ThongKeTabControl (nguồn CHÍNH XÁC đã
/// xác nhận đang chạy production, KHÔNG dùng TraSuaApp.Mobile/Pages/ThongKe.cshtml vì trang đó
/// không còn liên kết từ navbar web, khả năng lỗi thời). Gọi 7 endpoint /api/ThongKe song song
/// theo 1 ngày cụ thể (Desktop cũng chỉ lọc theo NGÀY, không có khoảng ngày/tháng riêng — "tháng"
/// trong 2 field ChiTieuThang/DanhSachChiTieuThang là do BillThang=true, không phải filter khác).
/// Thứ tự card, tên card, tên mục con và màu đều khớp Y HỆT thứ tự WrapPanel + màu AddRow() bên
/// ThongKeTabControl.xaml(.cs) (Desktop) — không tự sáng tác lại.
/// Hiển thị dạng danh sách card — chạm vào 1 card để mở rộng NGAY TẠI CHỖ xem chi tiết (accordion),
/// không dùng sheet — nhiều card có thể mở cùng lúc để dễ so sánh.
struct ThongKeView: View {
    let notificationBell: AnyView
    @State private var currentDate = Date()
    @State private var chiTieu: ThongKeChiTieuDto?
    @State private var congNo: ThongKeCongNoDto?
    @State private var thanhToan: ThongKeThanhToanDto?
    @State private var doanhThu: ThongKeDoanhThuNgayDto?
    @State private var traNo: ThongKeTraNoNgayDto?
    @State private var chuaThanhToan: ThongKeDonChuaThanhToanDto?
    @State private var tongNo: TongNoDto?
    @State private var giamGia: ThongKeGiamGiaDto?
    @State private var xuTang: ThongKeXuQuanTangDto?
    @State private var nhip: NhipDoanhThuDto?
    @State private var hasLoaded = false
    /// Có ít nhất 1 API lỗi ở lượt tải gần nhất — hiện banner "Thử lại" thay vì im lặng để thẻ biến mất.
    @State private var loadFailed = false
    /// Số thứ tự lượt `load()` — lượt cũ về sau lượt mới (đổi ngày nhanh) phải bị bỏ, không được ghi đè.
    @State private var loadGeneration = 0
    /// Ngày mà dữ liệu đang giữ trong các @State ở trên thuộc về (yyyy-M-d).
    @State private var loadedKey = ""
    @State private var selectedGiamGiaCategory: GiamGiaCategorySelection?
    /// Thẻ Thanh toán mở sẵn khi vào tab (chủ quán 31/12/2026: thấy Kiểm tiền ngay) — y AppNhanVienIOS.
    @State private var expandedCards: Set<ThongKeCard> = [.thanhToan]
    @State private var selectedNoKhachHang: TongNoItemDto?
    @State private var selectedChiTieuTen: String?
    @State private var selectedChiTieuNguyenLieuId: String?
    @State private var selectedThanhToanTen: String?
    @State private var selectedDoanhThuTen: String?
    @State private var selectedHoaDonId: String?
    @State private var selectedTraNoKhach: TraNoKhachSelection?
    /// Dữ liệu thô đúng NGÀY đang xem — dùng để lọc theo `ten` khi bấm vào 1 dòng trong card Chi tiêu
    /// mở ChiTieuThangDetailSheet (API chi-tieu-by-day trả cả 2 nhóm ngày/tháng cùng lúc, khớp cách
    /// GetThongKeChiTieuAsync ở Backend cộng dồn theo cùng khoảng NgayGio).
    @State private var chiTieuDayItems: [ChiTieuHangNgayDto] = []

    /// Tiền mặt tại quán trừ chi tiêu ngày — số tiền mặt lẽ ra còn trong ngăn kéo. Port y hệt cách
    /// Desktop tự cộng dồn 2 API (không phải field riêng từ server).
    private var kiemTien: Double? {
        guard let tm = thanhToan?.danhSachTienMat.first?.soTien, let chi = chiTieu?.chiTieuNgay else { return nil }
        return tm - chi
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DayDateBar(
                    date: $currentDate,
                    trailing: AnyView(
                        HStack(spacing: 14) {
                            NavigationLink {
                                ThongKeThangView()
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Thống kê tháng")
                                    Image(systemName: "chevron.right")
                                }
                                .font(.subheadline.bold())
                                .foregroundColor(.white)
                            }
                            notificationBell
                        }
                    ),
                    tinted: true
                ) { Task { await load() } }

                if !hasLoaded {
                    fullScreenLoading()
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            if loadFailed {
                                ThongKeLoadErrorBanner { Task { await load() } }
                            }
                            // 18/10/2026 (BaoCaoUI): khối tổng quan doanh thu đầu tab — số lớn + so kỳ trước + nhịp bán.
                            // Các card bên dưới giữ nguyên thứ tự Desktop.
                            if let nhip {
                                TongQuanDoanhThuCard(nhip: nhip, theoNgay: true)
                            }
                            // Thứ tự Y HỆT WrapPanel Desktop: Thanh toán, Doanh thu, Công nợ,
                            // Khách trả nợ, Chi tiêu, Chưa thanh toán, Tổng nợ.
                            if let thanhToan {
                                StatCard(icon: "creditcard", title: "Thanh toán", value: thanhToan.tongTienMat + thanhToan.tongChuyenKhoan, color: .thongKeBlue, isExpanded: expandedCards.contains(.thanhToan)) {
                                    toggle(.thanhToan)
                                } content: {
                                    ForEach(thanhToan.danhSachTienMat) { item in
                                        AmountRow(label: item.ten, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedThanhToanTen = item.ten }
                                    }
                                    if thanhToan.tongChuyenKhoan > 0 {
                                        AmountRow(label: "Chuyển khoản", value: thanhToan.tongChuyenKhoan)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedThanhToanTen = "Chuyển khoản" }
                                    }
                                    // Nạp Xu gộp tiền mặt (qua nhân viên lúc SePay dừng) + chuyển khoản; bấm mới mở 2 dòng con (chủ quán 31/12/2026).
                                    // Không gắn hoá đơn nên không mở danh sách đơn; không cộng vào tổng thẻ/Kiểm tiền.
                                    NapXuRow(tienMat: thanhToan.tongNapXuTienMat ?? 0, chuyenKhoan: thanhToan.tongNapXu ?? 0)
                                    if let xu = thanhToan.tongViXu, xu > 0 {
                                        AmountRow(label: "Xu (ví khách)", sub: thanhToan.xuViPhu, value: xu, color: .secondary)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedThanhToanTen = "Xu (ví khách)" }
                                    }
                                    if let kiemTien {
                                        AmountRow(label: "Kiểm tiền", value: kiemTien, color: .thongKeBlue)
                                    }
                                }
                            }
                            if let doanhThu {
                                StatCard(icon: "chart.line.uptrend.xyaxis", title: "Doanh thu", value: doanhThu.tongDoanhThu, color: .thongKeGreen, isExpanded: expandedCards.contains(.doanhThu)) {
                                    toggle(.doanhThu)
                                } content: {
                                    ForEach(doanhThu.danhSach) { item in
                                        AmountRow(label: item.ten, value: item.doanhThu)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedDoanhThuTen = item.ten }
                                    }
                                }
                            }
                            if let congNo {
                                StatCard(icon: "exclamationmark.triangle", title: "Công nợ", value: congNo.tongCongNoNgay, color: .thongKeBrown, isExpanded: expandedCards.contains(.congNo)) {
                                    toggle(.congNo)
                                } content: {
                                    ForEach(congNo.danhSachCongNoNgay) { item in
                                        AmountRow(label: item.tenKhachHang, value: item.soTienNo)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                if let hoaDonId = item.hoaDonId { selectedHoaDonId = hoaDonId }
                                            }
                                    }
                                }
                            }
                            if let traNo {
                                StatCard(icon: "checkmark.circle", title: "Khách trả nợ", value: traNo.tongTraNoTaiQuan + traNo.tongTraNoShipper, color: .thongKePurple, isExpanded: expandedCards.contains(.traNo)) {
                                    toggle(.traNo)
                                } content: {
                                    SubTotalRow(label: "Trả nợ tại quán", value: traNo.tongTraNoTaiQuan, color: .thongKePurple)
                                    ForEach(traNo.traNoTaiQuan) { item in
                                        AmountRow(label: item.tenKhachHang, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedTraNoKhach = TraNoKhachSelection(ten: item.tenKhachHang, khachHangId: item.khachHangId, isShipper: false) }
                                    }
                                    SubTotalRow(label: "Trả nợ shipper", value: traNo.tongTraNoShipper, color: .thongKePurple)
                                    ForEach(traNo.traNoShipper) { item in
                                        AmountRow(label: item.tenKhachHang, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedTraNoKhach = TraNoKhachSelection(ten: item.tenKhachHang, khachHangId: item.khachHangId, isShipper: true) }
                                    }
                                }
                            }
                            if let chiTieu {
                                StatCard(icon: "banknote", title: "Chi tiêu", value: chiTieu.chiTieuNgay + chiTieu.chiTieuThang, color: .thongKeRed, isExpanded: expandedCards.contains(.chiTieu)) {
                                    toggle(.chiTieu)
                                } content: {
                                    SubTotalRow(label: "Chi tiêu ngày", value: chiTieu.chiTieuNgay, color: .thongKeRed)
                                    ForEach(chiTieu.danhSachChiTieuNgay) { item in
                                        AmountRow(label: item.ten, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                selectedChiTieuTen = item.ten
                                                selectedChiTieuNguyenLieuId = item.nguyenLieuId
                                            }
                                    }
                                    SubTotalRow(label: "Chi tiêu tháng", value: chiTieu.chiTieuThang, color: .thongKeRed)
                                    ForEach(chiTieu.danhSachChiTieuThang) { item in
                                        AmountRow(label: item.ten, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                selectedChiTieuTen = item.ten
                                                selectedChiTieuNguyenLieuId = item.nguyenLieuId
                                            }
                                    }
                                }
                            }
                            if let chuaThanhToan {
                                StatCard(icon: "clock", title: "Chưa thanh toán", value: chuaThanhToan.tongChuaThanhToan, color: .thongKeTeal, isExpanded: expandedCards.contains(.chuaThanhToan)) {
                                    toggle(.chuaThanhToan)
                                } content: {
                                    ForEach(chuaThanhToan.danhSach) { item in
                                        AmountRow(label: item.tenKhachHang, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                if let hoaDonId = item.hoaDonId { selectedHoaDonId = hoaDonId }
                                            }
                                    }
                                }
                            }
                            if let tongNo {
                                StatCard(icon: "chart.bar", title: "Tổng nợ", value: tongNo.tongConLai, color: .thongKeOrange, isExpanded: expandedCards.contains(.tongNo)) {
                                    toggle(.tongNo)
                                } content: {
                                    ForEach(tongNo.danhSach) { item in
                                        AmountRow(label: item.tenKhachHang, value: item.tongConLai)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedNoKhachHang = item }
                                    }
                                }
                            }
                            if let giamGia {
                                // Giống card "Giảm giá" bên ThongKeThangView: chỉ liệt kê nhóm phân loại,
                                // bấm vào 1 nhóm mới mở danh sách đơn (dữ liệu đã có sẵn trong response).
                                StatCard(icon: "tag", title: "Giảm giá", value: giamGia.tongGiamGia, color: .thongKePurple, isExpanded: expandedCards.contains(.giamGia)) {
                                    toggle(.giamGia)
                                } content: {
                                    ForEach(giamGia.nhom ?? [], id: \.ten) { nhom in
                                        AmountRow(label: nhom.ten, value: nhom.tong)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedGiamGiaCategory = GiamGiaCategorySelection(label: nhom.ten, items: nhom.danhSach) }
                                    }
                                }
                            }
                            if let xuTang {
                                XuQuanTangCard(xuTang: xuTang, isExpanded: expandedCards.contains(.xuTang)) {
                                    toggle(.xuTang)
                                } onChon: { selectedGiamGiaCategory = $0 }
                            }
                        }
                        .padding(12)
                    }
                    .background(Color.appNen)
                    .refreshable { await load() }
                }
            }
        }
        .task { await load() }
        .sheet(item: $selectedNoKhachHang) { item in
            KhachHangNoDetailSheet(khachHangId: item.khachHangId, tenKhachHang: item.tenKhachHang)
        }
        .sheetTheoTen($selectedChiTieuTen) { ten in
            ChiTieuThangDetailSheet(
                ten: ten,
                items: chiTieuDayItems.filter {
                    if let id = selectedChiTieuNguyenLieuId { return $0.nguyenLieuId.caseInsensitiveCompare(id) == .orderedSame }
                    return $0.ten.caseInsensitiveCompare(ten) == .orderedSame
                }
            )
        }
        .sheetTheoTen($selectedThanhToanTen) { ten in
            ThanhToanChiTietSheet(ten: ten, currentDate: currentDate, ngayFilter: dayOfCurrentDate)
        }
        .sheetTheoTen($selectedDoanhThuTen) { ten in
            DoanhThuChiTietSheet(ten: ten, currentDate: currentDate, ngayFilter: dayOfCurrentDate)
        }
        .sheetHoaDon($selectedHoaDonId) { Task { await load() } }
        .sheet(item: $selectedTraNoKhach) { selection in
            ThanhToanChiTietSheet(
                ten: selection.ten,
                currentDate: currentDate,
                ngayFilter: dayOfCurrentDate,
                traNoIsShipper: selection.isShipper,
                traNoKhachHangId: selection.khachHangId
            )
        }
        .sheet(item: $selectedGiamGiaCategory) { selection in
            GiamGiaChiTietSheet(label: selection.label, items: selection.items)
        }
    }

    private var dayOfCurrentDate: Int { Calendar.current.component(.day, from: currentDate) }

    private func toggle(_ card: ThongKeCard) {
        khongHieuUng {
            if expandedCards.contains(card) {
                expandedCards.remove(card)
            } else {
                expandedCards.insert(card)
            }
        }
    }

    private func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        let cal = Calendar.current
        let ngay = cal.component(.day, from: currentDate)
        let thang = cal.component(.month, from: currentDate)
        let nam = cal.component(.year, from: currentDate)
        let key = "\(nam)-\(thang)-\(ngay)"

        // Sang ngày khác: số của ngày cũ không được ở lại trên màn (kể cả khi API ngày mới lỗi).
        // Cùng ngày (kéo refresh/thử lại): giữ số cũ, API nào lỗi thì thẻ đó không bị mất.
        // 09/11/2026: quay lại tab cùng ngày → hiện ngay số liệu lần trước (BoNhoTam), vẫn tải lại bên dưới.
        if key != loadedKey, let s: ThongKeSnap = BoNhoTam.lay("thongKe|\(key)") {
            chiTieu = s.chiTieu; congNo = s.congNo; thanhToan = s.thanhToan; doanhThu = s.doanhThu
            traNo = s.traNo; chuaThanhToan = s.chuaThanhToan; tongNo = s.tongNo; giamGia = s.giamGia; nhip = s.nhip
            xuTang = s.xuTang
            chiTieuDayItems = s.chiTieuDayItems
            loadedKey = key
            hasLoaded = true
        }
        if key != loadedKey {
            chiTieu = nil; congNo = nil; thanhToan = nil; doanhThu = nil
            traNo = nil; chuaThanhToan = nil; tongNo = nil; giamGia = nil; nhip = nil; xuTang = nil
            chiTieuDayItems = []
            hasLoaded = false
        }

        async let a = APIClient.shared.getThongKeChiTieu(ngay: ngay, thang: thang, nam: nam)
        async let b = APIClient.shared.getThongKeCongNo(ngay: ngay, thang: thang, nam: nam)
        async let c = APIClient.shared.getThongKeThanhToan(ngay: ngay, thang: thang, nam: nam)
        async let d = APIClient.shared.getThongKeDoanhThu(ngay: ngay, thang: thang, nam: nam)
        async let e = APIClient.shared.getThongKeTraNo(ngay: ngay, thang: thang, nam: nam)
        async let f = APIClient.shared.getThongKeDonChuaThanhToan(ngay: ngay, thang: thang, nam: nam)
        async let g = APIClient.shared.getTongNo()
        async let h = APIClient.shared.getChiTieuByDay(DateNavFormat.queryDate.string(from: currentDate))
        async let i = APIClient.shared.getThongKeGiamGiaNgay(ngay: ngay, thang: thang, nam: nam)
        async let j = APIClient.shared.getNhipDoanhThuNgay(ngay: ngay, thang: thang, nam: nam)
        async let k = APIClient.shared.getThongKeXuQuanTangNgay(ngay: ngay, thang: thang, nam: nam)

        let r = await (a, b, c, d, e, f, g, h, i)
        let nhipMoi = await j
        let xuTangMoi = await k
        guard generation == loadGeneration else { return }   // đã có lượt load mới hơn — bỏ kết quả cũ

        nhip = nhipMoi ?? nhip
        xuTang = xuTangMoi ?? xuTang

        chiTieu = r.0 ?? chiTieu
        congNo = r.1 ?? congNo
        thanhToan = r.2 ?? thanhToan
        doanhThu = r.3 ?? doanhThu
        traNo = r.4 ?? traNo
        chuaThanhToan = r.5 ?? chuaThanhToan
        tongNo = r.6 ?? tongNo
        chiTieuDayItems = r.7 ?? chiTieuDayItems
        giamGia = r.8 ?? giamGia
        loadFailed = r.0 == nil || r.1 == nil || r.2 == nil || r.3 == nil || r.4 == nil
            || r.5 == nil || r.6 == nil || r.7 == nil || r.8 == nil
        loadedKey = key
        hasLoaded = true
        BoNhoTam.luu("thongKe|\(key)", ThongKeSnap(chiTieu: chiTieu, congNo: congNo, thanhToan: thanhToan, doanhThu: doanhThu,
            traNo: traNo, chuaThanhToan: chuaThanhToan, tongNo: tongNo, giamGia: giamGia, nhip: nhip, xuTang: xuTang,
            chiTieuDayItems: chiTieuDayItems))
    }
}

/// Ảnh chụp số liệu 1 ngày của ThongKeView để BoNhoTam giữ giữa các lần chuyển tab.
private struct ThongKeSnap {
    let chiTieu: ThongKeChiTieuDto?
    let congNo: ThongKeCongNoDto?
    let thanhToan: ThongKeThanhToanDto?
    let doanhThu: ThongKeDoanhThuNgayDto?
    let traNo: ThongKeTraNoNgayDto?
    let chuaThanhToan: ThongKeDonChuaThanhToanDto?
    let tongNo: TongNoDto?
    let giamGia: ThongKeGiamGiaDto?
    let nhip: NhipDoanhThuDto?
    let xuTang: ThongKeXuQuanTangDto?
    let chiTieuDayItems: [ChiTieuHangNgayDto]
}

/// Định danh cho sheet(item:) khi bấm vào 1 khách trong card "Khách trả nợ" — cần cả `isShipper` vì
/// cùng 1 tên khách có thể xuất hiện độc lập ở cả 2 nhóm tại quán/shipper trong cùng ngày.
private struct TraNoKhachSelection: Identifiable {
    let ten: String
    let khachHangId: String?
    let isShipper: Bool
    var id: String { ten + (isShipper ? "-ship" : "-taiquan") }
}

private enum ThongKeCard: Hashable {
    case thanhToan, doanhThu, congNo, traNo, chiTieu, chuaThanhToan, tongNo, giamGia, xuTang
}

/// Card "Xu quán tặng" (05/12/2026, chủ quán: "đa số xu là do quán tặng nên doanh số đang cao hơn thực tế") — phần khách
/// trả bằng Xu quán tặng, ĐÃ TRỪ khỏi Doanh thu. Đặt ngay dưới Giảm giá, cùng kiểu: mỗi loại đơn 1 dòng, bấm ra từng đơn.
/// Dùng chung bản ngày và bản tháng.
struct XuQuanTangCard: View {
    let xuTang: ThongKeXuQuanTangDto
    let isExpanded: Bool
    let onToggle: () -> Void
    let onChon: (GiamGiaCategorySelection) -> Void

    var body: some View {
        StatCard(icon: "gift", title: "Xu quán tặng", value: xuTang.tong, color: .thongKeXu, isExpanded: isExpanded, onToggle: onToggle) {
            Text("Khách trả bằng Xu quán tặng — đã trừ khỏi Doanh thu")
                .font(.caption)
                .foregroundColor(.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(xuTang.nhom, id: \.ten) { nhom in
                AmountRow(label: nhom.ten, value: nhom.tong)
                    .contentShape(Rectangle())
                    .onTapGesture { onChon(GiamGiaCategorySelection(label: "Xu tặng · \(nhom.ten)", items: nhom.danhSach)) }
            }
        }
    }
}

extension ThongKeThanhToanDto {
    /// Dòng phụ dưới "Xu (ví khách)" (05/12/2026): Xu khách nạp vẫn là doanh thu, Xu quán tặng thì không. nil = backend cũ.
    var xuViPhu: String? {
        guard let xu = tongViXu, let tang = tongViXuThuong else { return nil }
        return "Xu nạp \(HoaDonFormatting.money(xu - tang)) · Xu tặng \(HoaDonFormatting.money(tang))"
    }
}

/// Màu mỗi card lấy Y HỆT hex dùng trong AddRow() của ThongKeTabControl.xaml.cs (Desktop) — không
/// dùng warningColor (vàng) cho card nào, tránh Chi tiêu/Chưa thanh toán trùng màu "cảnh báo" gây
/// hiểu nhầm mức độ nghiêm trọng như nhau. Không đánh dấu private — ThongKeThangView tái dùng chung.
extension Color {
    static let thongKeBlue = Color(red: 0x0B / 255, green: 0x61 / 255, blue: 0xD6 / 255)
    static let thongKeGreen = Color(red: 0x0F / 255, green: 0x51 / 255, blue: 0x32 / 255)
    static let thongKeBrown = Color(red: 0x97 / 255, green: 0x4A / 255, blue: 0x05 / 255)
    static let thongKePurple = Color(red: 0x6D / 255, green: 0x28 / 255, blue: 0xD9 / 255)
    static let thongKeRed = Color(red: 0xDC / 255, green: 0x26 / 255, blue: 0x26 / 255)
    static let thongKeTeal = Color(red: 0x03 / 255, green: 0x69 / 255, blue: 0xA1 / 255)
    static let thongKeOrange = Color(red: 0xF9 / 255, green: 0x73 / 255, blue: 0x16 / 255)
    /// Màu chữ Xu — cùng màu công tắc "Dùng Xu" ở Chi tiết hoá đơn (HoaDonDetailView.xuChu).
    static let thongKeXu = Color(red: 0xB4 / 255, green: 0x53 / 255, blue: 0x09 / 255)
}

/// Card tổng quan mỗi mục — cùng phong cách bo góc 14 + nền màu nhạt như HoaDonRowView/nút "+" của
/// tab Hoá đơn. Chạm vào header để mở rộng NGAY TẠI CHỖ (accordion) xem danh sách chi tiết, không
/// mở sheet riêng — chevron xoay theo trạng thái để báo hiệu có thể mở rộng. Không private —
/// ThongKeThangView tái dùng chung để giao diện khớp y hệt.
struct StatCard<Content: View>: View {
    let icon: String
    let title: String
    let value: Double
    var color: Color = .brandPrimary
    let isExpanded: Bool
    let onToggle: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(color.opacity(0.15)).frame(width: 30, height: 30)
                        // SF Symbol (đổi lại 2026-10-11, trước đó là emoji) — icon `icon` là TÊN SF Symbol,
                        // tô theo màu card trên nền tròn color.opacity(0.15).
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(color)
                    }
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.primary)
                    Spacer()
                    Text(HoaDonFormatting.money(value))
                        .font(.subheadline.bold())
                        .foregroundColor(color)
                        .monospacedDigit()
                    Image(systemName: "chevron.down")
                        .font(.caption2.bold())
                        .foregroundColor(.textMuted)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(spacing: 0) {
                    Divider().padding(.horizontal, 12)
                    VStack(spacing: 4) {
                        content
                    }
                    .padding(12)
                }
            }
        }
        // 09/11/2026: thẻ trắng bo 18 có bóng (style app khách), phủ nhẹ màu mục.
        .background(TheNen(phu: color.opacity(0.06)))
    }
}

/// Hàng tổng phụ (vd "Chi tiêu ngày"/"Chi tiêu tháng", "Trả nợ tại quán"/"Trả nợ shipper") — khớp
/// các dòng bold "CHI TIÊU NGÀY"/"TRẢ NỢ TẠI QUÁN"... trong AddRow() Desktop, đứng trước danh sách
/// item con của nhóm đó.
struct SubTotalRow: View {
    let label: String
    let value: Double
    var color: Color = .primary

    var body: some View {
        HStack {
            Text(label).font(.footnote.weight(.bold)).foregroundColor(.secondary)
            Spacer()
            Text(HoaDonFormatting.money(value))
                .font(.footnote.weight(.bold))
                .foregroundColor(color)
                .monospacedDigit()
        }
        .padding(.top, 4)
    }
}

struct AmountRow: View {
    let label: String
    var sub: String?
    let value: Double
    var color: Color = .primary

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.subheadline.weight(.medium))
                if let sub {
                    Text(sub).font(.caption).foregroundColor(.textMuted)
                }
            }
            Spacer()
            Text(HoaDonFormatting.money(value))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(color)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }
}

/// Dòng "Nạp Xu" trong thẻ Thanh toán (chủ quán 31/12/2026): một dòng tổng, bấm vào mới mở "Nạp Xu tiền mặt" (nhân viên nhận
/// tiền mặt lúc SePay dừng — tiền nằm trong két) và "Nạp Xu chuyển khoản". Tổng = 0 thì ẩn cả dòng. Dùng chung ngày + tháng.
struct NapXuRow: View {
    let tienMat: Double
    let chuyenKhoan: Double
    @State private var moRong = false

    var body: some View {
        if tienMat + chuyenKhoan > 0 {
            VStack(spacing: 4) {
                Button { withAnimation(.easeInOut(duration: 0.2)) { moRong.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text("Nạp Xu").font(.subheadline.weight(.medium)).foregroundColor(.primary)
                        Image(systemName: "chevron.down")
                            .font(.caption2.bold())
                            .foregroundColor(.textMuted)
                            .rotationEffect(.degrees(moRong ? 180 : 0))
                        Spacer()
                        Text(HoaDonFormatting.money(tienMat + chuyenKhoan))
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.primary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if moRong {
                    dongCon("Nạp Xu tiền mặt", tienMat)
                    dongCon("Nạp Xu chuyển khoản", chuyenKhoan)
                }
            }
        }
    }

    private func dongCon(_ ten: String, _ soTien: Double) -> some View {
        HStack {
            Text(ten).font(.footnote).foregroundColor(.textMuted)
            Spacer()
            Text(HoaDonFormatting.money(soTien))
                .font(.footnote.weight(.semibold))
                .foregroundColor(.textMuted)
                .monospacedDigit()
        }
        .padding(.leading, 14)
    }
}

/// Banner báo lỗi tải — dùng chung 2 màn thống kê. Có nút thử lại thay vì để thẻ biến mất im lặng.
struct ThongKeLoadErrorBanner: View {
    var text = "Chưa tải được một số mục"
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.warningColor)
            Text(text).font(.footnote.weight(.medium))
            Spacer()
            Button("Thử lại", action: onRetry).font(.footnote.bold())
        }
        .padding(10)
        .background(Color.warningColor.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

extension View {
    /// sheet mở theo 1 chuỗi tên (nil = đóng) — thay cho khối `.sheet(item: Binding(get:set:))` lặp
    /// lại ở mọi card thống kê.
    func sheetTheoTen<Content: View>(_ ten: Binding<String?>, @ViewBuilder content: @escaping (String) -> Content) -> some View {
        sheet(item: Binding(
            get: { ten.wrappedValue.map { ChiTieuTenSelection(ten: $0) } },
            set: { ten.wrappedValue = $0?.ten }
        )) { content($0.ten) }
    }

    /// sheet chi tiết hoá đơn theo id (nil = đóng).
    func sheetHoaDon(_ id: Binding<String?>, onChanged: @escaping () -> Void = {}) -> some View {
        sheet(item: Binding(
            get: { id.wrappedValue.map { IdentifiableId($0) } },
            set: { id.wrappedValue = $0?.value }
        )) { wrapped in
            HoaDonDetailView(hoaDonId: wrapped.value, onChanged: onChanged)
        }
    }
}
