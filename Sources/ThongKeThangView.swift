import SwiftUI

/// Thống kê theo THÁNG — giống hệt bố cục/màu/thứ tự card của ThongKeView (theo ngày), chỉ khác dữ
/// liệu lấy theo cả tháng đang xem (có thể đổi tháng qua MonthDateBar). Gọi 5 endpoint /api/ThongKe
/// *-thang song song (thêm GetTongNo dùng chung, vốn đã là số toàn cục không lọc theo kỳ). StatCard/
/// AmountRow/SubTotalRow/màu thongKe* tái dùng nguyên từ ThongKeView.swift (đã bỏ `private` ở đó).
/// Không có card "Công nợ" (khác bản ngày) — số đó chỉ là tập con của "Tổng nợ hiện tại" trong tháng
/// hiện tại, và với tháng đã qua thì tụt về gần 0 khi nợ đã trả hết, gây hiểu nhầm "tháng đó không nợ".
/// Không có dòng "Kiểm tiền" trong card Thanh toán — kiểm tiền là thao tác đối chiếu ngăn kéo cuối
/// NGÀY, cộng dồn cả tháng thành 1 số không còn ý nghĩa vật lý (không có số dư đầu kỳ).
struct ThongKeThangView: View {
    @State private var currentDate = Date()
    @State private var chiTieu: ThongKeChiTieuDto?
    @State private var thanhToan: ThongKeThanhToanDto?
    @State private var doanhThu: ThongKeDoanhThuNgayDto?
    @State private var chuaThanhToan: ThongKeDonChuaThanhToanDto?
    @State private var tongNo: TongNoDto?
    @State private var giamGia: ThongKeGiamGiaDto?
    @State private var xuTang: ThongKeXuQuanTangDto?
    @State private var nhip: NhipDoanhThuDto?
    @State private var chiTieuMonthItems: [ChiTieuHangNgayDto] = []
    @State private var hasLoaded = false
    /// Xem ThongKeView: banner thử lại khi có API lỗi + chặn kết quả của lượt load cũ ghi đè lượt mới.
    @State private var loadFailed = false
    @State private var loadGeneration = 0
    @State private var loadedKey = ""
    @State private var expandedCards: Set<ThongKeThangCard> = []
    @State private var selectedChiTieuTen: String?
    @State private var selectedChiTieuNguyenLieuId: String?
    @State private var selectedHoaDonId: String?
    @State private var selectedNoKhachHang: TongNoItemDto?
    @State private var selectedThanhToanTen: String?
    @State private var selectedDoanhThuTen: String?
    @State private var selectedGiamGiaCategory: GiamGiaCategorySelection?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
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
                                TongQuanDoanhThuCard(nhip: nhip, theoNgay: false)
                            }
                            if let thanhToan {
                                StatCard(icon: "creditcard", title: "Thanh toán", value: thanhToan.tongTienMat + thanhToan.tongChuyenKhoan, color: .thongKeBlue, isExpanded: expandedCards.contains(.thanhToan)) {
                                    toggle(.thanhToan)
                                } content: {
                                    ForEach(thanhToan.danhSachTienMat) { item in
                                        AmountRow(label: item.ten, value: item.soTien)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedThanhToanTen = item.ten }
                                    }
                                    // Nạp Xu tiền mặt qua nhân viên (SePay dừng): tiền trong két, không gắn đơn → không bấm mở danh sách;
                                    // dòng riêng, không cộng vào tổng thẻ (chủ quán 31/12/2026).
                                    if let napTm = thanhToan.tongNapXuTienMat, napTm > 0 {
                                        AmountRow(label: "Nạp Xu (tiền mặt)", value: napTm)
                                    }
                                    if thanhToan.tongChuyenKhoan > 0 {
                                        AmountRow(label: "Chuyển khoản", value: thanhToan.tongChuyenKhoan)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedThanhToanTen = "Chuyển khoản" }
                                    }
                                    // Khớp Desktop: tiền nạp Xu không gắn hoá đơn nên không bấm mở danh sách đơn.
                                    if let napXu = thanhToan.tongNapXu, napXu > 0 {
                                        AmountRow(label: "Nạp Xu", value: napXu)
                                    }
                                    if let xu = thanhToan.tongViXu, xu > 0 {
                                        AmountRow(label: "Xu (ví khách)", sub: thanhToan.xuViPhu, value: xu, color: .secondary)
                                            .contentShape(Rectangle())
                                            .onTapGesture { selectedThanhToanTen = "Xu (ví khách)" }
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
                            if let chiTieu {
                                StatCard(icon: "banknote", title: "Chi tiêu", value: chiTieu.chiTieuNgay + chiTieu.chiTieuThang, color: .thongKeRed, isExpanded: expandedCards.contains(.chiTieu)) {
                                    toggle(.chiTieu)
                                } content: {
                                    ForEach(mergedChiTieu(chiTieu)) { item in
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
                                StatCard(icon: "chart.bar", title: "Tổng nợ hiện tại", value: tongNo.tongConLai, color: .thongKeOrange, isExpanded: expandedCards.contains(.tongNo)) {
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
                                // Chỉ hiện các dòng phân loại (Ship/Tại chỗ/Mua về/Mua hộ/App/App Đenn) (khớp hành vi card "Doanh thu") thay vì
                                // liệt kê từng đơn ngay trong card — bấm vào 1 phân loại mới mở sheet ra
                                // danh sách đơn của phân loại đó (GiamGiaChiTietSheet, dữ liệu đã có sẵn
                                // trong response nên không cần gọi thêm API).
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
                    .refreshable { await load() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    MonthDateBar(date: $currentDate, tinted: true) { Task { await load() } }
                }
            }
        }
        .task { await load() }
        .sheetTheoTen($selectedChiTieuTen) { ten in
            ChiTieuThangDetailSheet(
                ten: ten,
                items: chiTieuMonthItems.filter {
                    if let id = selectedChiTieuNguyenLieuId { return $0.nguyenLieuId.caseInsensitiveCompare(id) == .orderedSame }
                    return $0.ten.caseInsensitiveCompare(ten) == .orderedSame
                }
            )
        }
        .sheetHoaDon($selectedHoaDonId) { Task { await load() } }
        .sheet(item: $selectedNoKhachHang) { item in
            KhachHangNoDetailSheet(khachHangId: item.khachHangId, tenKhachHang: item.tenKhachHang)
        }
        .sheetTheoTen($selectedThanhToanTen) { ten in
            ThanhToanChiTietSheet(ten: ten, currentDate: currentDate)
        }
        .sheetTheoTen($selectedDoanhThuTen) { ten in
            DoanhThuChiTietSheet(ten: ten, currentDate: currentDate)
        }
        .sheet(item: $selectedGiamGiaCategory) { selection in
            GiamGiaChiTietSheet(label: selection.label, items: selection.items)
        }
    }

    /// Gộp theo nguyenLieuId (khoá thật, khớp backend GROUP BY c.NguyenLieuId) - KHÔNG gộp theo ten
    /// nữa, vì ten là bản chụp/tên hiển thị, có thể khác nhau dù cùng 1 danh mục.
    private func mergedChiTieu(_ chiTieu: ThongKeChiTieuDto) -> [NamedAmountDto] {
        let all = chiTieu.danhSachChiTieuNgay + chiTieu.danhSachChiTieuThang
        var totalById: [String: NamedAmountDto] = [:]
        var order: [String] = []
        for item in all {
            let key = item.nguyenLieuId ?? item.ten
            if let existing = totalById[key] {
                totalById[key] = NamedAmountDto(ten: existing.ten, soTien: existing.soTien + item.soTien, nguyenLieuId: existing.nguyenLieuId)
            } else {
                order.append(key)
                totalById[key] = item
            }
        }
        return order
            .map { totalById[$0]! }
            .sorted { $0.soTien > $1.soTien }
    }

    private func toggle(_ card: ThongKeThangCard) {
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
        let thang = cal.component(.month, from: currentDate)
        let nam = cal.component(.year, from: currentDate)
        let key = "\(nam)-\(thang)"

        // Sang tháng khác: số tháng cũ không được ở lại trên màn. Cùng tháng (refresh/thử lại): giữ
        // số cũ, API nào lỗi thì thẻ đó không bị mất.
        // 09/11/2026: mở lại cùng tháng → hiện ngay số liệu lần trước (BoNhoTam), vẫn tải lại bên dưới.
        if key != loadedKey, let s: ThongKeThangSnap = BoNhoTam.lay("thongKeThang|\(key)") {
            chiTieu = s.chiTieu; thanhToan = s.thanhToan; doanhThu = s.doanhThu
            chuaThanhToan = s.chuaThanhToan; tongNo = s.tongNo; giamGia = s.giamGia; nhip = s.nhip; xuTang = s.xuTang
            chiTieuMonthItems = s.chiTieuMonthItems
            loadedKey = key
            hasLoaded = true
        }
        if key != loadedKey {
            chiTieu = nil; thanhToan = nil; doanhThu = nil
            chuaThanhToan = nil; tongNo = nil; giamGia = nil; nhip = nil; xuTang = nil
            chiTieuMonthItems = []
            hasLoaded = false
        }

        async let a = APIClient.shared.getThongKeChiTieuThang(thang: thang, nam: nam)
        async let c = APIClient.shared.getThongKeThanhToanThang(thang: thang, nam: nam)
        async let d = APIClient.shared.getThongKeDoanhThuThang(thang: thang, nam: nam)
        async let f = APIClient.shared.getThongKeDonChuaThanhToanThang(thang: thang, nam: nam)
        async let g = APIClient.shared.getTongNo()
        async let h = APIClient.shared.getChiTieuByMonth(year: nam, month: thang)
        async let i = APIClient.shared.getThongKeGiamGiaThang(thang: thang, nam: nam)

        async let j = APIClient.shared.getNhipDoanhThuThang(thang: thang, nam: nam)
        async let k = APIClient.shared.getThongKeXuQuanTangThang(thang: thang, nam: nam)

        let r = await (a, c, d, f, g, h, i)
        let nhipMoi = await j
        let xuTangMoi = await k
        guard generation == loadGeneration else { return }   // đã có lượt load mới hơn — bỏ kết quả cũ

        nhip = nhipMoi ?? nhip
        xuTang = xuTangMoi ?? xuTang

        chiTieu = r.0 ?? chiTieu
        thanhToan = r.1 ?? thanhToan
        doanhThu = r.2 ?? doanhThu
        chuaThanhToan = r.3 ?? chuaThanhToan
        tongNo = r.4 ?? tongNo
        chiTieuMonthItems = r.5
        giamGia = r.6 ?? giamGia
        loadFailed = r.0 == nil || r.1 == nil || r.2 == nil || r.3 == nil || r.4 == nil || r.6 == nil
        loadedKey = key
        hasLoaded = true
        BoNhoTam.luu("thongKeThang|\(key)", ThongKeThangSnap(chiTieu: chiTieu, thanhToan: thanhToan, doanhThu: doanhThu,
            chuaThanhToan: chuaThanhToan, tongNo: tongNo, giamGia: giamGia, nhip: nhip, xuTang: xuTang,
            chiTieuMonthItems: chiTieuMonthItems))
    }
}

/// Ảnh chụp số liệu 1 tháng của ThongKeThangView để BoNhoTam giữ giữa các lần mở màn.
private struct ThongKeThangSnap {
    let chiTieu: ThongKeChiTieuDto?
    let thanhToan: ThongKeThanhToanDto?
    let doanhThu: ThongKeDoanhThuNgayDto?
    let chuaThanhToan: ThongKeDonChuaThanhToanDto?
    let tongNo: TongNoDto?
    let giamGia: ThongKeGiamGiaDto?
    let nhip: NhipDoanhThuDto?
    let xuTang: ThongKeXuQuanTangDto?
    let chiTieuMonthItems: [ChiTieuHangNgayDto]
}

/// Không private — ThongKeView (bản ngày) tái dùng chung để bấm vào món chi tiêu/thanh toán/doanh
/// thu ra đúng sheet chi tiết này.
struct ChiTieuTenSelection: Identifiable {
    let ten: String
    var id: String { ten }
}

/// Không private — ThongKeView tái dùng, truyền items đã lọc theo ngày thay vì cả tháng.
struct ChiTieuThangDetailSheet: View {
    let ten: String
    let items: [ChiTieuHangNgayDto]

    @Environment(\.dismiss) private var dismiss

    /// Mới trước — khớp thứ tự dùng chung mọi list khác trong app (HoaDonListView, CongNoListView...).
    private var sorted: [ChiTieuHangNgayDto] {
        items.sorted { ($0.ngay ?? $0.ngayGio ?? "") > ($1.ngay ?? $1.ngayGio ?? "") }
    }

    private var total: Double { items.reduce(0) { $0 + $1.thanhTien } }

    private func dayLabel(_ item: ChiTieuHangNgayDto) -> String {
        guard let date = HoaDonFormatting.parseIso(item.ngay ?? item.ngayGio) else { return "?" }
        return DateNavFormat.dayTitle.string(from: date)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("Tổng cộng").foregroundColor(.textMuted)
                        Spacer()
                        Text(HoaDonFormatting.money(total)).font(.headline).monospacedDigit()
                    }
                }
                ForEach(sorted) { item in
                    HStack {
                        Text(dayLabel(item)).font(.subheadline.weight(.medium))
                        Spacer()
                        Text(HoaDonFormatting.money(item.thanhTien))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.appNen)
            .softScrollEdgeTop()
            .navigationTitle(ten)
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
        .presentationDragIndicator(.visible)
    }
}

/// Chi tiết 1 khách trong card "Tổng nợ hiện tại"/"Tổng nợ" — TongNoItemDto chỉ có tổng cộng dồn,
/// không có hoaDonId (có thể gộp nhiều đơn), nên phải gọi lại /api/dashboard/cong-no-list rồi lọc
/// theo khachHangId (fallback so tên nếu khách lẻ không có id) để liệt kê từng đơn còn nợ. Không
/// private — ThongKeView (bản theo ngày) tái dùng chung để bấm vào khách trong card "Tổng nợ" ra
/// đúng layout này.
struct KhachHangNoDetailSheet: View {
    let khachHangId: String?
    let tenKhachHang: String

    @Environment(\.dismiss) private var dismiss
    @State private var items: [HoaDonListDto] = []
    @State private var hasLoaded = false
    @State private var loadFailed = false
    @State private var selectedHoaDonId: String?

    private var filtered: [HoaDonListDto] {
        items.filter {
            if let khachHangId { return $0.khachHangId == khachHangId }
            return $0.tenKhachHangText == tenKhachHang
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !hasLoaded {
                    fullScreenLoading()
                } else {
                    if loadFailed {
                        ThongKeLoadErrorBanner(text: "Chưa tải được công nợ") { Task { await load() } }
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                    }
                    List {
                        ForEach(filtered) { item in
                            CongNoRowView(item: item, onSelect: { selectedHoaDonId = item.id }, showName: false)
                                .listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()

                    Divider()
                    CongNoFooterView(items: filtered, label: tenKhachHang, showName: false, onPaid: {
                        if let fresh = await APIClient.shared.getCongNoList() { items = fresh }
                    })
                }
            }
            .navigationTitle(tenKhachHang)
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
        .task { await load() }
        .sheetHoaDon($selectedHoaDonId)
        .presentationDragIndicator(.visible)
    }

    private func load() async {
        let fresh = await APIClient.shared.getCongNoList()
        if let fresh { items = fresh }
        loadFailed = fresh == nil
        hasLoaded = true
    }
}

/// Không private — ThongKeView (bản ngày) tái dùng, `ngayFilter` gửi lên backend (tham số `ngay`) để chỉ
/// lấy đúng 1 ngày, và vẫn lọc lại phía client phòng backend cũ chưa hỗ trợ `ngay`. `traNoIsShipper` khác nil khi mở từ card "Khách trả
/// nợ" (`ten` khi đó là TÊN KHÁCH chứ không phải tên phương thức thanh toán) — gọi endpoint
/// tra-no-chi-tiet-thang thay vì thanh-toan-chi-tiet-thang.
struct ThanhToanChiTietSheet: View {
    let ten: String
    let currentDate: Date
    var ngayFilter: Int? = nil
    var traNoIsShipper: Bool? = nil
    var traNoKhachHangId: String? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var items: [ThanhToanChiTietItemDto] = []
    @State private var hasLoaded = false
    @State private var selectedHoaDonId: String?

    private var total: Double { items.reduce(0) { $0 + $1.soTien } }

    var body: some View {
        NavigationStack {
            Group {
                if !hasLoaded {
                    fullScreenLoading()
                } else {
                    List {
                        Section {
                            HStack {
                                Text("Tổng cộng").foregroundColor(.textMuted)
                                Spacer()
                                Text(HoaDonFormatting.money(total)).font(.headline).monospacedDigit()
                            }
                        }
                        ForEach(items) { item in
                            Button {
                                selectedHoaDonId = item.hoaDonId
                            } label: {
                                HStack {
                                    Text(item.tenKhachHang)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text(HoaDonFormatting.money(item.soTien))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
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
            .navigationTitle(ten)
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
            let cal = Calendar.current
            var fetched: [ThanhToanChiTietItemDto]
            if let traNoIsShipper {
                fetched = await APIClient.shared.getTraNoChiTietThang(
                    thang: cal.component(.month, from: currentDate),
                    nam: cal.component(.year, from: currentDate),
                    ten: ten,
                    isShipper: traNoIsShipper,
                    khachHangId: traNoKhachHangId,
                    ngay: ngayFilter
                )
            } else {
                fetched = await APIClient.shared.getThanhToanChiTietThang(
                    thang: cal.component(.month, from: currentDate),
                    nam: cal.component(.year, from: currentDate),
                    ten: ten,
                    ngay: ngayFilter
                )
            }
            if let ngayFilter {
                fetched = fetched.filter {
                    guard let date = HoaDonFormatting.parseIso($0.ngayGio) else { return false }
                    return cal.component(.day, from: date) == ngayFilter
                }
            }
            items = fetched
            hasLoaded = true
        }
        .sheetHoaDon($selectedHoaDonId)
        .presentationDragIndicator(.visible)
    }
}

/// Không private — ThongKeView (bản ngày) tái dùng, `ngayFilter` gửi lên backend (tham số `ngay`) để chỉ
/// lấy đúng 1 ngày, và vẫn lọc lại phía client phòng backend cũ chưa hỗ trợ `ngay`.
struct DoanhThuChiTietSheet: View {
    let ten: String
    let currentDate: Date
    var ngayFilter: Int? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var items: [HoaDonListDto] = []
    @State private var hasLoaded = false
    @State private var selectedHoaDonId: String?

    /// Doanh thu của đơn = giá đơn − phần khách trả bằng Xu quán tặng (05/12/2026) — cộng lại khớp số trên card Doanh thu.
    private func doanhThu(_ item: HoaDonListDto) -> Double { item.thanhTien - (item.xuQuanTang ?? 0) }
    private var total: Double { items.reduce(0) { $0 + doanhThu($1) } }

    var body: some View {
        NavigationStack {
            Group {
                if !hasLoaded {
                    fullScreenLoading()
                } else {
                    List {
                        Section {
                            HStack {
                                Text("Tổng cộng").foregroundColor(.textMuted)
                                Spacer()
                                Text(HoaDonFormatting.money(total)).font(.headline).monospacedDigit()
                            }
                        }
                        ForEach(items) { item in
                            Button {
                                selectedHoaDonId = item.id
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.tenKhachHangText?.isEmpty == false ? item.tenKhachHangText! : (item.tenBan.map { "Bàn \($0)" } ?? "Khách lẻ"))
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                        if let xu = item.xuQuanTang, xu > 0 {
                                            Text(verbatim: "Giá đơn \(HoaDonFormatting.money(item.thanhTien)) · Xu tặng \(HoaDonFormatting.money(xu))")
                                                .font(.caption)
                                                .foregroundColor(.textMuted)
                                        }
                                    }
                                    Spacer()
                                    Text(HoaDonFormatting.money(doanhThu(item)))
                                        .font(.subheadline.weight(.semibold))
                                        .monospacedDigit()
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
            .navigationTitle(ten)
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
            let cal = Calendar.current
            var fetched = await APIClient.shared.getDoanhThuChiTietThang(
                thang: cal.component(.month, from: currentDate),
                nam: cal.component(.year, from: currentDate),
                ten: ten,
                ngay: ngayFilter
            )
            if let ngayFilter {
                fetched = fetched.filter {
                    guard let date = HoaDonFormatting.parseIso($0.ngayGio) else { return false }
                    return cal.component(.day, from: date) == ngayFilter
                }
            }
            items = fetched
            hasLoaded = true
        }
        .sheetHoaDon($selectedHoaDonId)
        .presentationDragIndicator(.visible)
    }
}

/// Không private — ThongKeView (bản ngày) tái dùng chung để bấm vào 1 phân loại giảm giá.
struct GiamGiaCategorySelection: Identifiable {
    let label: String
    let items: [GiamGiaItemDto]
    var id: String { label }
}

/// Danh sách đơn của 1 phân loại giảm giá (Đơn Quán/App/Mua hộ) — khớp hành vi DoanhThuChiTietSheet,
/// nhưng KHÔNG gọi thêm API vì response /api/ThongKe/*-giam-gia-thang đã kèm sẵn danh sách đơn từng
/// phân loại. Không private — ThongKeView (bản ngày) tái dùng chung.
struct GiamGiaChiTietSheet: View {
    let label: String
    let items: [GiamGiaItemDto]

    @Environment(\.dismiss) private var dismiss
    @State private var selectedHoaDonId: String?

    private var total: Double { items.reduce(0) { $0 + $1.soTien } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("Tổng cộng").foregroundColor(.textMuted)
                        Spacer()
                        Text(HoaDonFormatting.money(total)).font(.headline).monospacedDigit()
                    }
                }
                ForEach(items) { item in
                    Button {
                        selectedHoaDonId = item.hoaDonId
                    } label: {
                        HStack {
                            Text(item.tenKhachHang)
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(.primary)
                            Spacer()
                            Text(HoaDonFormatting.money(item.soTien))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.appNen)
            .softScrollEdgeTop()
            .navigationTitle(label)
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
        .sheetHoaDon($selectedHoaDonId)
        .presentationDragIndicator(.visible)
    }
}

private enum ThongKeThangCard: Hashable {
    case thanhToan, doanhThu, chiTieu, chuaThanhToan, tongNo, giamGia, xuTang
}
