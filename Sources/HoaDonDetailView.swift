import SwiftUI
import CoreLocation
import UIKit

private struct PhotoTarget: Identifiable { let id: String }

struct HoaDonDetailView: View {
    let hoaDonId: String
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var detail: HoaDonDetailDto?
    @State private var loading = true
    @State private var busy = false
    @State private var errorText: String?
    @State private var showShipperPicker = false
    @ObservedObject private var nhanVienGiao = NhanVienGiaoStore.shared
    @State private var pendingAction: PendingAction?
    @State private var copiedFeedback = false
    /// "Đã lưu vị trí" / đang lấy GPS — hiện ngay dưới địa chỉ (chạm địa chỉ → lưu GPS máy vào địa chỉ khách, 19/12/2026).
    @State private var toaDoTrangThai: String?
    /// Toạ độ vừa ghim trong phiên này — hiện "đã ghim" ngay, không chờ tải lại đơn.
    @State private var toaDoVuaGhim: CLLocationCoordinate2D?
    /// Đang mở bản đồ xem chỗ đã ghim của địa chỉ.
    @State private var banDoGhim: DiaChiGhim?
    @State private var linkCopiedFeedback = false
    @State private var moiAppCopiedFeedback = false
    /// Máy khách đang dùng app khách (thay chỗ mã QR cũ ở thẻ khách, 14/11/2026) — rỗng = chưa cài/chưa đăng nhập.
    @State private var thietBiApp: [KhachHangThietBiAppDto] = []
    @State private var xuApp: KhachHangXuAppDto?
    /// Trạng thái công tắc Xu trong lúc hộp xác nhận đang mở (nil = theo dữ liệu đơn).
    @State private var xuDangXacNhan: Bool?
    @State private var showEditForm = false
    /// SanPhamId -> HinhAnh — API /HoaDon/{id} không kèm ảnh (chỉ ChiTietHoaDon, không join SanPham),
    /// nên tự tra qua catalog (khớp cách Desktop gán HinhAnh client-side theo SanPhamId, xem
    /// ChiTietHoaDonDto.cs).
    @State private var hinhAnhMap: [String: String] = [:]
    /// Món đang được đổi/thêm ảnh từ màn này: ảnh chưa có -> chụp camera, đã có -> chọn từ thư viện.
    @State private var photoCameraId: String?
    @State private var photoLibraryId: String?
    @State private var showPhotoLibrary = false
    @State private var uploadingPhotoId: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    fullScreenLoading()
                } else if let detail {
                    content(detail)
                } else {
                    Text("Không tải được hoá đơn").foregroundColor(.textMuted)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appNen)
            .navigationTitle("Chi tiết hoá đơn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                if let detail {
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 6) {
                            Text(HoaDonFormatting.phanLoaiLabel(detail.phanLoai))
                                .font(.caption.bold())
                                .foregroundColor(.white)
                            if (detail.phanLoai == "Ship" || detail.phanLoai == "AppDatHang"),
                               let nguoiShip = detail.nguoiShip, !nguoiShip.isEmpty {
                                ShipperAvatarView(name: nguoiShip, size: 20)
                            }
                        }
                    }
                }
            }
        }
        .task { await load() }
        .menuPhotoPicker(isPresented: $showPhotoLibrary, onPicked: { data in
            guard let sanPhamId = photoLibraryId else { return }
            photoLibraryId = nil
            Task { await uploadPhoto(sanPhamId: sanPhamId, data: data) }
        }, onLoi: { photoLibraryId = nil; errorText = $0 })
        .fullScreenCover(item: Binding(
            get: { photoCameraId.map(PhotoTarget.init) },
            set: { photoCameraId = $0?.id }
        )) { target in
            CameraPicker { image in
                photoCameraId = nil
                guard let image else { return }
                let kq = image.menuUploadJPEG()
                if let data = kq.data { Task { await uploadPhoto(sanPhamId: target.id, data: data) } }
                else { errorText = kq.loi }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showShipperPicker) {
            shipperPickerSheet
        }
        .sheet(item: $banDoGhim) { g in
            DiaChiGhimSheet(ghim: g) {
                banDoGhim = nil
                // Ghim lại: đóng bản đồ rồi mới hỏi (2 lớp popup chồng nhau không hiện được).
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    pendingAction = .toaDo(diaChi: g.diaChi, khachHangId: g.khachHangId)
                }
            }
        }
        .sheet(isPresented: $showEditForm) {
            HoaDonEditFormView(hoaDonId: hoaDonId) {
                onChanged()
                Task { await load() }
            }
        }
        .popupHost { host in
            host.confirmationDialog(
                pendingAction?.title ?? "",
                isPresented: Binding(get: { pendingAction != nil }, set: { if !$0 { pendingAction = nil; xuDangXacNhan = nil } }),
                titleVisibility: .visible
            ) {
                if let pendingAction {
                    Button(pendingAction.confirmLabel, role: pendingAction.destructive ? .destructive : nil) {
                        Task { await execute(pendingAction) }
                    }
                    Button("Huỷ", role: .cancel) {}
                }
            }
        }
    }

    /// Mọi thao tác đụng tiền/dữ liệu thật đều phải qua bước "Xác nhận" — khớp ConfirmDialog.Show
    /// bên Desktop (DeleteAsync/RollbackAsync/GhiNoAsync đều mở dialog trước khi gọi API).
    private enum PendingAction: Identifiable {
        case tienMat, chuyenKhoan, rollback, ghiNo, xoa, doiPhuongThuc, doiPhanLoai
        case ship(String)
        /// Trả bằng Xu: số Xu sẽ trừ (đã tính min(còn lại, Xu hiện có)) + tên khách để xác nhận đúng người.
        case xu(soXu: Double, ten: String, conThu: Double, khongHoanDuoc: Bool)
        case hoanXu(soXu: Double, ten: String, conThu: Double)
        /// Voucher tháng (từ 01/01/2027 thay Xu tháng): áp hộ / gỡ.
        case voucherThang(soTien: Double, ten: String)
        case boVoucherThang(ten: String)
        /// Đứng tại nhà khách: lưu GPS máy vào địa chỉ này của khách (app khách + shipper dùng lại).
        case toaDo(diaChi: String, khachHangId: String)

        var id: String {
            switch self {
            case .tienMat: return "tienMat"
            case .chuyenKhoan: return "chuyenKhoan"
            case .rollback: return "rollback"
            case .ghiNo: return "ghiNo"
            case .xoa: return "xoa"
            case .doiPhuongThuc: return "doiPhuongThuc"
            case .doiPhanLoai: return "doiPhanLoai"
            case .ship(let name): return "ship-\(name)"
            case .xu: return "xu"
            case .hoanXu: return "hoanXu"
            case .voucherThang: return "voucherThang"
            case .boVoucherThang: return "boVoucherThang"
            case .toaDo: return "toaDo"
            }
        }

        var title: String {
            switch self {
            case .tienMat: return "Thu tiền mặt?"
            case .chuyenKhoan: return "Thu chuyển khoản?"
            case .rollback: return "Hoàn tác thanh toán?"
            case .ghiNo: return "Ghi nợ hoá đơn này?"
            case .xoa: return "Xoá hoá đơn này?"
            case .doiPhuongThuc: return "Đổi phương thức thanh toán?"
            case .doiPhanLoai: return "Đổi phân loại đơn?"
            case .ship(let name): return "Gán shipper \(name)?"
            case .toaDo(let diaChi, _):
                return "Lưu vị trí hiện tại của máy làm chỗ giao cho \"\(diaChi)\"? Chỉ bấm khi đang đứng tại nhà khách."
            case .xu(let soXu, let ten, let conThu, let khongHoanDuoc):
                var cau = "Trừ \(HoaDonDetailView.soXu(soXu)) Xu trong ví của \(ten)?"
                if conThu > 0 { cau += " Còn \(HoaDonFormatting.money(conThu)) thu sau." }
                if khongHoanDuoc { cau += " Đơn ngày cũ: trừ rồi KHÔNG hoàn lại được." }
                return cau
            case .hoanXu(let soXu, let ten, let conThu):
                return "Hoàn \(HoaDonDetailView.soXu(soXu)) Xu về ví của \(ten)? Đơn sẽ còn \(HoaDonFormatting.money(conThu)) phải thu."
            case .voucherThang(let soTien, let ten):
                return "Áp voucher tháng của \(ten), giảm \(HoaDonFormatting.money(soTien))? Mỗi tháng chỉ dùng 1 lần."
            case .boVoucherThang(let ten):
                return "Gỡ voucher tháng khỏi đơn? Voucher trả lại cho \(ten)."
            }
        }

        var confirmLabel: String {
            switch self {
            case .xoa: return "Xoá"
            case .ghiNo: return "Ghi nợ"
            case .rollback: return "Hoàn tác"
            case .ship: return "Xác nhận"
            case .xu: return "Trừ Xu"
            case .toaDo: return "Lưu vị trí"
            case .hoanXu: return "Hoàn Xu"
            case .voucherThang: return "Áp voucher"
            case .boVoucherThang: return "Gỡ voucher"
            default: return "Xác nhận"
            }
        }

        var destructive: Bool {
            if case .xoa = self { return true }
            return false
        }
    }

    private func content(_ d: HoaDonDetailDto) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                if let errorText {
                    Text(errorText).foregroundColor(.dangerColor).font(.footnote)
                }

                DetailCard {
                    HStack(alignment: .top, spacing: 10) {
                        nguonDonIcon(d)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(d.tenKhachHangText?.isEmpty == false ? d.tenKhachHangText! : (d.tenBan.map { "Bàn \($0)" } ?? "Khách lẻ"))
                                .font(.title3.bold())
                        }
                        Spacer()
                        if d.khachHangId?.isEmpty == false, thietBiApp.first != nil || xuApp != nil {
                            thietBiAppView(thietBiApp.first, soMayKhac: thietBiApp.count - 1)
                        }
                    }
                    // SĐT + địa chỉ ra hàng riêng đủ bề ngang — trước nằm chung cột với "Chưa dùng app/Xu" bên phải nên bị chật (20/12/2026).
                    if let sdt = d.soDienThoaiText, !sdt.isEmpty { phoneRow(sdt) }
                    // Đơn store (PhanLoai "App"): địa chỉ này là của shipper — không hiện (chủ quán 24/12/2026).
                    if d.phanLoai != "App", let dc = d.diaChiText, !dc.isEmpty {
                        diaChiRow(dc, khachHangId: d.khachHangId, ghimSan: d.toaDoGhim)
                    }
                    if d.khachThatSdt?.isEmpty == false {
                        khachDatStore(d)
                        // Đơn store: chỉ hiện ghi chú THẬT của khách (backend đã tách tên/SĐT/địa chỉ ra khối "Khách đặt").
                        if let gc = HoaDonFormatting.ghiChuThat(d.ghiChuNote) { iconRow("note.text", gc) }
                    } else if let gc = HoaDonFormatting.ghiChuThat(d.ghiChu) { iconRow("note.text", gc) }
                    if let tk = d.tenTaiKhoan, !tk.isEmpty { iconRow("person", "Tạo bởi: \(tk)") }
                }

                if let chiTiet = d.chiTietHoaDons, !chiTiet.isEmpty {
                    DetailCard {
                        HStack {
                            IconLabel("Món", "cup.and.saucer").font(.headline)
                            Spacer()
                            Text("\(chiTiet.reduce(0) { $0 + $1.soLuong }) ly")
                                .font(.caption.bold())
                                .foregroundColor(.brandPrimary)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.brandPrimary.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        ForEach(Array(chiTiet.enumerated()), id: \.element.id) { index, ct in
                            if index > 0 { Divider() }
                            itemRow(ct, allToppings: d.chiTietHoaDonToppings ?? [])
                        }
                    }
                }

                DetailCard(tint: tongTienTint(d)) {
                    // Dòng trùng số thì ẩn: không giảm giá → Tổng tiền = Thành tiền; chưa thu → "Đã thu 0đ" thừa.
                    if d.giamGia > 0 {
                        infoRow("Tổng tiền", HoaDonFormatting.money(d.tongTien))
                    }
                    if d.giamGia > 0 {
                        VStack(alignment: .leading, spacing: 2) {
                            infoRow("Giảm giá", HoaDonFormatting.money(d.giamGia))
                            if let lyDo = d.lyDoGiamGia, !lyDo.isEmpty {
                                Text("\(Image(systemName: "tag")) \(lyDo)")
                                    .font(.caption)
                                    .foregroundColor(.textMuted)
                            }
                        }
                    }
                    infoRow("Thành tiền", HoaDonFormatting.money(d.thanhTien))
                    congTacXu(d)
                    nutVoucherThang(d)
                    if d.daThu > 0 {
                        // Thu 1 phương thức: ghi rõ ngay trước số tiền (chủ quán 01/12/2026); nhiều phương thức thì tách dòng bên dưới.
                        let cach = paymentBreakdown(d)
                        HStack(spacing: 8) {
                            Text("Đã thu").foregroundColor(.textMuted)
                            Spacer()
                            if cach.count == 1 {
                                Text(cach[0].label).foregroundColor(.textMuted)
                            }
                            Text(HoaDonFormatting.money(d.daThu))
                        }
                        .font(.subheadline)
                    }
                    // Thu lẫn nhiều phương thức (vd CK + Xu) thì tách rõ từng khoản — chỉ hiện "Đã thu"
                    // gộp một dòng trước đây không biết được mỗi phương thức bao nhiêu tiền.
                    if paymentBreakdown(d).count > 1 {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(paymentBreakdown(d), id: \.label) { row in
                                HStack {
                                    Text(row.label).font(.caption).foregroundColor(.textMuted)
                                    Spacer()
                                    Text(HoaDonFormatting.money(row.soTien)).font(.caption).foregroundColor(.textMuted)
                                }
                            }
                        }
                        .padding(.leading, 12)
                    }
                    Divider()
                    HStack {
                        Text("CÒN LẠI").font(.caption.bold()).foregroundColor(.textMuted)
                        Spacer()
                        Text(HoaDonFormatting.money(d.conLai))
                            .font(.title3.bold())
                            .foregroundColor(d.conLai > 0 ? .dangerColor : .successColor)
                    }
                    // "Nợ đơn khác" (không phải "Tổng nợ khách") vì con số này CHỈ TÍNH các đơn khác
                    // của cùng khách — KHÔNG gồm "Còn lại" của chính đơn đang xem (xem
                    // HoaDonQueryService.GetByIdAsync, subquery loại trừ "AND h.Id != @id"). Nhãn cũ
                    // dễ hiểu lầm là đã gộp.
                    // Màu đỏ khớp Desktop (AddPayRow "Công nợ", valueKey: "AppDanger") — trước đây
                    // mobile hiện màu mặc định, không nổi bật như bên Desktop.
                    if let no = d.tongNoKhachHang, no != 0 {
                        HStack {
                            Text("Nợ đơn khác").foregroundColor(.textMuted)
                            Spacer()
                            Text(HoaDonFormatting.money(no)).foregroundColor(.dangerColor)
                        }
                        .font(.subheadline)
                    }
                    // "Đơn khác" = đơn khác của cùng khách CHƯA ghi nợ (khác "Nợ đơn khác" đã ghi nợ) —
                    // số liệu khớp Desktop HoaDonTabControl.xaml.cs (AddPayRow "Đơn khác", màu cam
                    // #fd7e14 riêng bên Desktop) nhưng dùng .warningColor cho khớp màu "Đơn khác chưa
                    // trả" đã dùng sẵn trong app này (HoaDonCreateFormView/HoaDonEditFormView).
                    if let donKhac = d.tongDonKhacDangGiao, donKhac > 0 {
                        HStack {
                            Text("Đơn khác").foregroundColor(.textMuted)
                            Spacer()
                            Text(HoaDonFormatting.money(donKhac)).foregroundColor(.warningColor)
                        }
                        .font(.subheadline)
                    }
                    // Khách có nợ đơn khác/đơn khác chưa ghi nợ > 0 → cộng sẵn "Tổng cộng" (Còn lại +
                    // Nợ đơn khác + Đơn khác) để nhân viên khỏi cộng tay khi thu tiền khách tại quầy/ship.
                    let no = d.tongNoKhachHang ?? 0
                    let donKhac = d.tongDonKhacDangGiao ?? 0
                    if no > 0 || donKhac > 0 {
                        Divider()
                        HStack {
                            Text("TỔNG CỘNG").font(.caption.bold()).foregroundColor(.dangerColor)
                            Spacer()
                            Text(HoaDonFormatting.money(d.conLai + no + donKhac))
                                .font(.title3.bold())
                                .foregroundColor(.dangerColor)
                        }
                    }
                }

                actionButtons(d)
            }
            .padding()
        }
        .disabled(busy)
        .overlay { if busy { ProgressView() } }
    }

    private func itemRow(_ ct: ChiTietHoaDonResponseDto, allToppings: [ChiTietHoaDonToppingResponseDto]) -> some View {
        let toppings = Self.toppingParts(ct.toppingText, allToppings: allToppings)
        let toppingTien = toppings.reduce(0.0) { $0 + $1.tien }
        let hinhAnh = ct.sanPhamId.flatMap { hinhAnhMap[$0] }
        return HStack(alignment: .center, spacing: 10) {
            itemThumbnail(hinhAnh, ten: ct.tenSanPham, sanPhamId: ct.sanPhamId)
            VStack(spacing: 1) {
                Text("\(ct.soLuong)")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.brandPrimary))
                Text("x\(HoaDonFormatting.money(ct.donGia).replacingOccurrences(of: "đ", with: ""))")
                    .font(.system(size: 10)).foregroundColor(.textMuted)
                    .lineLimit(1).fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(ct.tenSanPham)\(bienTheSuffix(ct.tenBienThe))").font(.subheadline.bold())
                if !toppings.isEmpty {
                    Text(toppings.map(\.text).joined(separator: ", "))
                        .font(.caption).foregroundColor(.brandPrimary)
                }
                if let note = ct.noteText, !note.isEmpty {
                    Text(note).font(.caption).italic().foregroundColor(.warningColor)
                }
            }
            Spacer()
            Text(HoaDonFormatting.money(ct.donGia * Double(ct.soLuong) + toppingTien))
                .font(.subheadline.bold())
        }
    }

    @ViewBuilder
    private func itemThumbnail(_ hinhAnh: String?, ten: String, sanPhamId: String?) -> some View {
        Group {
            if uploadingPhotoId != nil && uploadingPhotoId == sanPhamId {
                ProgressView().frame(width: 36, height: 36)
            } else if let hinhAnh, let url = URL(string: hinhAnh) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        Color.textMuted.opacity(0.12)
                    }
                }
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.textMuted.opacity(0.12))
                    .frame(width: 36, height: 36)
                    // Không còn bấm để chụp/chọn ảnh món (user 19/11/2026): chỉ đổi ảnh menu qua màn duyệt ảnh ở tab Kê.
            }
        }
    }

    private func uploadPhoto(sanPhamId: String, data: Data) async {
        uploadingPhotoId = sanPhamId
        defer { uploadingPhotoId = nil }
        let (url, message) = await APIClient.shared.uploadSanPhamHinhAnh(id: sanPhamId, imageData: data)
        if let url {
            // Backend giữ nguyên tên file mỗi lần đổi ảnh -> gắn query cache-bust để AsyncImage tải lại.
            hinhAnhMap[sanPhamId] = url + "?v=\(Int(Date().timeIntervalSince1970))"
        } else {
            errorText = message ?? "Không cập nhật được ảnh."
        }
    }

    /// toppingText dạng "Trân châu, Thạch x2" (BuildToppingText Desktop) chỉ có TÊN, không có GIÁ —
    /// khớp tên với đơn giá trong d.chiTietHoaDonToppings (đơn giá 1 loại topping cố định, không đổi
    /// theo món/dòng nào áp dụng) để vừa tính tiền vừa ghi giá ngay sau tên topping ("Trân châu
    /// +5.000"), thay vì hiện tên trơn không ai biết tốn thêm bao nhiêu.
    fileprivate static func toppingParts(_ toppingText: String?, allToppings: [ChiTietHoaDonToppingResponseDto]) -> [(text: String, tien: Double)] {
        guard let toppingText, !toppingText.isEmpty else { return [] }
        return toppingText.split(separator: ",").compactMap { part -> (text: String, tien: Double)? in
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            var name = trimmed
            var qty = 1
            if let range = trimmed.range(of: #"\s+x(\d+)$"#, options: .regularExpression) {
                name = String(trimmed[trimmed.startIndex..<range.lowerBound])
                qty = Int(trimmed[range].trimmingCharacters(in: CharacterSet(charactersIn: " x"))) ?? 1
            }
            guard let top = allToppings.first(where: { $0.ten == name }) else { return (trimmed, 0) }
            let tien = top.gia * Double(qty)
            let label = qty > 1 ? "\(name) x\(qty)" : name
            return ("\(label) +\(HoaDonFormatting.moneyShort(tien))", tien)
        }
    }

    /// Icon + mã phím tắt (F1/F4/Esc/F12/Del) khớp WrapPanel "Action buttons" trong
    /// HoaDonTabControl.xaml (Desktop) — nhân viên đã quen dùng phím tắt này hàng ngày trên máy tính
    /// quán, mã tắt "quen mặt" với họ hơn là chữ đầy đủ; caption nhỏ bên dưới giữ lại chữ đầy đủ cho
    /// người mới. (F2/F3/F9 in/copy ảnh không áp dụng cho mobile.)
    private func actionButtons(_ d: HoaDonDetailDto) -> some View {
        // Ghi nợ bắt buộc phải có khách hàng — khớp guard "Hoá đơn chưa có thông tin khách hàng!"
        // trong GhiNoAsync (Desktop Actions.cs). Không có KhachHangId thì không có ai để ghi nợ.
        let chuaGhiNo = d.ngayNo?.isEmpty ?? true
        let payments = d.payments ?? []
        let singlePaymentBank = payments.count == 1 ? payments[0].phuongThucThanhToanId.lowercased() == PaymentMethod.chuyenKhoanId : nil
        // Mọi nút thao tác đều cỡ nhỏ, 4 cột (20/11/2026 gộp cả Gửi Bill/F1/Gửi link/F4 vào 1 hàng).
        let fourColumns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

        // Khớp guard UpdateAsync (Backend, HoaDonCrudService): đã có thanh toán VÀ không phải đơn
        // hôm nay thì server chặn sửa món/tiền — ẩn nút thay vì để bấm xong mới báo lỗi.
        let canEdit = payments.isEmpty || (d.ngayGio?.hasPrefix(DateNavFormat.queryDate.string(from: Date())) ?? true)

        // Nút "Nhận đơn" (ô cuối grid 4 cột, luôn hiện): chỉ bấm được với đơn khách đặt qua app mà quán
        // chưa nhận (khách đang thấy "Chờ xác nhận") — khớp laChoXacNhan ở HoaDonListView. Đã nhận rồi
        // (thường Desktop tự nhận khi mở đơn) hoặc không phải đơn app thì mờ đi.
        let daNhanDon = !(d.ngayXacNhanOnline?.isEmpty ?? true)
        let choNhanDon = d.phanLoai == "AppDatHang" && d.conLai > 0 && !daNhanDon

        return VStack(spacing: 8) {
            // 8 ô cố định 4 cột, LUÔN hiển thị đủ ở
            // mọi hoá đơn — nút nào không áp dụng thì mờ đi + không bấm được (disabled) thay vì
            // ẩn/để trống, vừa giữ đúng vị trí từng nút vừa không còn chỗ trống trong grid. Thứ tự
            // ưu tiên nút hay áp dụng lên trên-trái: Sửa/Xoá → Ship/Ghi nợ → Đổi phương thức/Hoàn
            // tác (chỉ áp dụng khi đã thu đủ) → Đổi phân loại.
            let showSua = canEdit
            // Đơn đã ghi nợ tuyệt đối không cho xoá cứng — chỉ còn Hoàn tác (rollback, wipe hết thanh
            // toán/ship/nợ về trạng thái mới) là lựa chọn an toàn duy nhất. Khớp guard NgayNo bên
            // Desktop (DeleteAsync).
            let showXoa = chuaGhiNo
            // AppDatHang cùng cần gán shipper y hệt Ship — thiếu điều kiện này thì staff KHÔNG GÁN
            // ĐƯỢC SHIPPER cho đơn app khách qua mobile (mirror bug đã sửa ở Desktop
            // HoaDonTabControl.Actions.cs EscAsync).
            let showShip = d.phanLoai == "Ship" || d.phanLoai == "AppDatHang"
            let showGhiNo = d.conLai > 0 && chuaGhiNo && d.khachHangId != nil
            // Có dòng SePay webhook tự thu (tuDongLuc != nil) thì KHÔNG cho đổi phương thức lẫn
            // hoàn tác — cả hai đều xoá/đổi dòng thanh toán, làm lệch đối soát với tiền thật đã vào
            // tài khoản ngân hàng. Khớp guard Backend HoaDonTrangThaiService.RollbackAsync và
            // ChiTietHoaDonThanhToanService.DoiPhuongThucAsync.
            let coTuDong = payments.contains { $0.tuDongLuc != nil }
            // Dòng Ví Xu cũng không đổi phương thức được (29/10/2026, backend chặn KhongSuaViXu).
            let coViXu = payments.contains { $0.phuongThucThanhToanId.lowercased() == PaymentMethod.viXuId }
            let showDoiPhuongThuc = d.conLai <= 0 && singlePaymentBank != nil && !coTuDong && !coViXu
            let showHoanTac = d.conLai <= 0 && !coTuDong
            // Rút gọn "Tiền mặt"/"Chuyển khoản" thành "TM"/"CK" cho vừa nút compact (4 cột), kèm icon
            // đổi theo hướng đích giống doiPhanLoaiIcon bên dưới (trước đây dùng chung 1 icon 🔄 cố
            // định không phân biệt đổi sang gì).
            let doiPhuongThucCaption = singlePaymentBank.map { $0 ? "Đổi sang TM" : "Đổi sang CK" } ?? "Đổi phương thức TT"
            let doiPhuongThucIcon = singlePaymentBank.map { $0 ? AppIcon.tienMat : AppIcon.chuyenKhoan } ?? AppIcon.doiPhuongThuc
            let doiPhuongThucColor: Color = singlePaymentBank == true ? .successColor : .brandPrimary

            // Đổi nhanh Ship <-> Mua về (khớp Backend HoaDonTrangThaiService.DoiPhanLoaiAsync, chỉ
            // toggle 2 phân loại này) — cùng guard "không sửa được đơn đã thu tiền ngày cũ" với nút
            // Sửa đơn (canEdit), vì đổi phân loại cũng làm lệch báo cáo doanh thu theo phân loại hồi
            // tố y hệt sửa món/tiền.
            // AppDatHang KHÔNG được đổi phân loại (yêu cầu 2026-11-06) — đơn đặt qua app khách có
            // luồng riêng, đổi sang Mua hộ hay bất kỳ phân loại nào khác đều phá guard đó.
            let showDoiPhanLoai = (d.phanLoai == "Ship" || d.phanLoai == "Mv") && canEdit
            // Emoji/màu gợi liên tưởng đúng bộ icon PhanLoai dùng chung toàn app (HoaDonQuickFilter.
            // systemIcon: Ship="scooter", Mv="bag.fill" — HoaDonFormatting.phanLoaiColor) — hiện
            // icon/màu của phân loại SẼ CHUYỂN ĐẾN (giống cách doiPhuongThucColor ở trên tô màu theo
            // phương thức đích, không phải phương thức hiện tại).
            let doiPhanLoaiDich = d.phanLoai == "Ship" ? "Mv" : "Ship"
            let doiPhanLoaiCaption = "Đổi sang \(doiPhanLoaiDich)"
            let doiPhanLoaiIcon = AppIcon.phanLoai(doiPhanLoaiDich)
            let doiPhanLoaiColor = HoaDonFormatting.phanLoaiColor(doiPhanLoaiDich)

            // Hàng 1: Esc Đi Ship · F1 Tiền mặt · F4 Chuyển khoản · F12 Ghi nợ (20/11/2026 — theo thứ tự
            // phím tắt). Đã thu đủ thì F1/F4 mờ đi, giữ nguyên vị trí.
            LazyVGrid(columns: fourColumns, spacing: 6) {
                ActionButtonView(icon: AppIcon.ship, code: "Esc", caption: "Đi Ship", color: .pinkColor, compact: true, disabled: !showShip) {
                    showShipperPicker = true
                }
                ActionButtonView(icon: AppIcon.tienMat, code: "F1", caption: "Tiền mặt", color: .successColor, compact: true, disabled: d.conLai <= 0) {
                    pendingAction = .tienMat
                }
                ActionButtonView(icon: AppIcon.chuyenKhoan, code: "F4", caption: "Chuyển khoản", color: .brandPrimary, compact: true, disabled: d.conLai <= 0) {
                    pendingAction = .chuyenKhoan
                }
                ActionButtonView(icon: AppIcon.ghiNo, code: "F12", caption: "Ghi nợ", color: .dangerColor, compact: true, disabled: !showGhiNo) {
                    pendingAction = .ghiNo
                }
            }

            // Hàng 2 = Gửi Bill/Gửi link/Sửa đơn/Del, hàng 3 = Đổi phân loại/Đổi phương thức/Xoá thanh
            // toán/Nhận đơn (giữ nguyên).
            LazyVGrid(columns: fourColumns, spacing: 6) {
                ActionButtonView(
                    icon: copiedFeedback ? AppIcon.daCopy : AppIcon.bill, code: nil,
                    caption: copiedFeedback ? "Đã copy" : "Gửi Bill", color: .brandPrimary, compact: true
                ) {
                    Task { await copyBillImage(d) }
                }
                ActionButtonView(
                    icon: linkCopiedFeedback ? AppIcon.daCopy : AppIcon.link, code: nil,
                    caption: linkCopiedFeedback ? "Đã copy" : "Gửi link", color: .brandPrimary, compact: true
                ) {
                    copyPaymentLink(d)
                }
                ActionButtonView(icon: AppIcon.sua, code: nil, caption: "Sửa đơn", color: .warningColor, compact: true, disabled: !showSua) {
                    showEditForm = true
                }
                ActionButtonView(icon: AppIcon.xoa, code: "Del", caption: "Xoá đơn", color: .dangerColor, compact: true, disabled: !showXoa) {
                    pendingAction = .xoa
                }

                ActionButtonView(icon: doiPhanLoaiIcon, code: nil, caption: doiPhanLoaiCaption, color: doiPhanLoaiColor, compact: true, disabled: !showDoiPhanLoai) {
                    pendingAction = .doiPhanLoai
                }
                ActionButtonView(icon: doiPhuongThucIcon, code: nil, caption: doiPhuongThucCaption, color: doiPhuongThucColor, compact: true, disabled: !showDoiPhuongThuc) {
                    pendingAction = .doiPhuongThuc
                }
                ActionButtonView(icon: "xmark.circle", code: nil, caption: "Xoá thanh toán", color: .warningColor, compact: true, disabled: !showHoanTac) {
                    pendingAction = .rollback
                }
                ActionButtonView(icon: AppIcon.nhanDon, code: nil, caption: daNhanDon && d.phanLoai == "AppDatHang" ? "Đã nhận đơn" : "Nhận đơn", color: .successColor, compact: true, disabled: !choNhanDon) {
                    Task { await run { await APIClient.shared.nhanDonApp(hoaDonId: hoaDonId) } }
                }

                // Tin mời khách cài app (23/12/2026) — giống F8 Desktop, xem MoiCaiAppText.
                ActionButtonView(
                    icon: moiAppCopiedFeedback ? AppIcon.daCopy : "iphone", code: nil,
                    caption: moiAppCopiedFeedback ? "Đã copy" : "Mời cài app", color: .brandPrimary, compact: true
                ) {
                    copyMoiCaiApp()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Màu khung "CÒN LẠI/TỔNG CỘNG": đỏ nếu còn ghi nợ, xanh lá nếu đã thu đủ bằng tiền mặt, xanh
    /// dương nếu đã thu đủ bằng chuyển khoản — mặc định xám khi chưa thu hoặc thu bằng nhiều phương
    /// thức lẫn lộn (không đoán màu khi không rõ ràng).
    private func tongTienTint(_ d: HoaDonDetailDto) -> Color? {
        if (d.tongNoKhachHang ?? 0) > 0 { return .dangerColor }
        guard d.conLai <= 0 else { return nil }
        let payments = d.payments ?? []
        guard !payments.isEmpty else { return nil }
        if payments.allSatisfy({ $0.phuongThucThanhToanId.lowercased() == PaymentMethod.chuyenKhoanId }) { return .brandPrimary }
        if payments.allSatisfy({ $0.phuongThucThanhToanId.lowercased() == PaymentMethod.tienMatId }) { return .successColor }
        return nil
    }

    /// Gộp các dòng ChiTietHoaDonThanhToan theo phương thức (nhiều dòng cùng phương thức, vd thu
    /// tiền mặt 2 lần, cộng chung lại thành 1 dòng) để hiện breakdown khi thu lẫn (CK + Xu…).
    private func paymentBreakdown(_ d: HoaDonDetailDto) -> [(label: String, soTien: Double)] {
        let payments = d.payments ?? []
        let order = [PaymentMethod.tienMatId, PaymentMethod.chuyenKhoanId, PaymentMethod.viXuId]
        var totals: [String: Double] = [:]
        for p in payments {
            let key = p.phuongThucThanhToanId.lowercased()
            totals[key, default: 0] += p.soTien
        }
        return order.compactMap { id in
            guard let tong = totals[id], tong != 0 else { return nil }
            let label = id == PaymentMethod.tienMatId ? "Tiền mặt" : (id == PaymentMethod.chuyenKhoanId ? "Chuyển khoản" : "Xu")
            return (label, tong)
        }
    }

    /// "Mặc định"/"Size Chuẩn"/"Chuẩn" là biến thể mặc định — khớp HoaDonTabControl.Board.cs
    /// và SanPhamSearchBox.xaml.cs (Desktop), không cần hiển thị vì không mang thêm thông tin.
    private func bienTheSuffix(_ tenBienThe: String?) -> String {
        guard let tenBienThe, !tenBienThe.isEmpty,
              !["Mặc định", "Size Chuẩn", "Chuẩn"].contains(tenBienThe) else { return "" }
        return " (\(tenBienThe))"
    }

    /// Chọn shipper bằng thẻ bấm (khớp ShipperDialog bên Desktop, KHÔNG cho gõ tay tên tuỳ ý). Danh sách người giao
    /// lấy từ tài khoản trên server (NhanVienGiaoStore, 03/12/2026 thêm Hân) — thêm nhân viên không phải sửa app.
    private var shipperPickerSheet: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Chọn shipper").font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(nhanVienGiao.danhSach, id: \.ten) { nv in
                            Button {
                                showShipperPicker = false
                                pendingAction = .ship(nv.ten)
                            } label: {
                                VStack(spacing: 8) {
                                    ShipperAvatarView(name: nv.ten, size: 68)
                                    Text(nv.ten).font(.subheadline.bold())
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(minWidth: UIScreen.main.bounds.width)
                }
                Spacer()
            }
            .padding(.top, 24)
            .task { await nhanVienGiao.taiLai() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { showShipperPicker = false }
                }
            }
        }
        .presentationDetents([.height(220)])
        .presentationDragIndicator(.visible)
    }

    /// SĐT dưới tên khách hàng — nhấp để gọi (thay cho icon SĐT trên card danh sách đã bỏ).
    /// Đơn store (PhanLoai "App"): khách của đơn là shipper — khối riêng cho KHÁCH THẬT (backend tách từ ghi chú, tra theo
    /// SĐT): tên, SĐT bấm gọi, địa chỉ (đã ghim → bấm xem bản đồ; chưa → bấm ghim GPS vào đúng khách thật). 20/12/2026.
    @ViewBuilder
    private func khachDatStore(_ d: HoaDonDetailDto) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "bag.fill").font(.caption).foregroundColor(.brandPrimary).frame(width: 16)
                Text("Khách đặt").font(.caption.bold()).foregroundColor(.textMuted)
                if let ten = d.khachThatTen, !ten.isEmpty {
                    Text(ten).font(.subheadline.bold())
                }
            }
            if let sdt = d.khachThatSdt { phoneRow(sdt).padding(.leading, 22) }
            if let dc = d.diaChiGhimText, !dc.isEmpty {
                diaChiRow(dc, khachHangId: d.diaChiGhimKhachHangId, ghimSan: d.toaDoGhim)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.brandPrimary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func phoneRow(_ sdt: String) -> some View {
        let digits = sdt.filter { $0.isNumber || $0 == "+" }
        return Group {
            if let url = URL(string: "tel:\(digits)") {
                Link(destination: url) {
                    HStack(spacing: 4) {
                        Image(systemName: "phone.fill").font(.caption2)
                        Text(sdt)
                    }
                    .foregroundColor(.brandPrimary)
                }
            } else {
                Text(sdt).foregroundColor(.textMuted)
            }
        }
        .font(.subheadline)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundColor(.textMuted)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    /// Dòng phụ trong card khách hàng (địa chỉ/ghi chú) — icon nhỏ bên trái thay vì nhãn chữ, gọn hơn.
    /// Góc phải thẻ khách: HĐH, bản app, có bật thông báo không, Xu tích luỹ + Xu hiện tại.
    /// 14/11/2026 user bỏ dòng tên máy + giờ hoạt động cuối.
    /// 18/11/2026: khách chưa đăng nhập app (chỉ mua quầy/ship) trước đây bị trống cả góc — giờ vẫn hiện
    /// "Chưa dùng app" + Xu (Xu tính cả chi tiêu ở quầy nên khách quầy cũng có).
    private func thietBiAppView(_ m: KhachHangThietBiAppDto?, soMayKhac: Int) -> some View {
        // Gọn 3 dòng cho bằng cột trái (tên / SĐT / địa chỉ) — 5 dòng cũ đẩy dòng ghi chú xuống, hở khoảng trống.
        // Dòng 1: HĐH + chuông (đỏ = tắt thông báo) · Dòng 2: bản app (+N máy) · Dòng 3: Xu hiện có · +tích luỹ.
        return VStack(alignment: .trailing, spacing: 3) {
            if let m {
                let laIos = m.nenTang == "iOS"
                HStack(spacing: 5) {
                    Image(systemName: laIos ? "apple.logo" : "candybarphone")
                    Text(m.heDieuHanh ?? m.nenTang ?? "App")
                    Image(systemName: m.batThongBao ? "bell.fill" : "bell.slash.fill")
                        .font(.caption)
                        .foregroundColor(m.batThongBao ? .textMuted : .dangerColor)
                }
                .font(.subheadline.bold())
                .foregroundColor(.brandPrimary)
                let banApp = [m.phienBanApp.flatMap { $0.isEmpty ? nil : "Bản \($0)" },
                              soMayKhac > 0 ? "+\(soMayKhac) máy" : nil].compactMap { $0 }.joined(separator: " · ")
                if !banApp.isEmpty {
                    Text(banApp).font(.caption).foregroundColor(.textMuted).lineLimit(1)
                }
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "iphone.slash")
                    Text("Chưa dùng app")
                }
                .font(.subheadline.bold())
                .foregroundColor(.textMuted)
            }
            if let xu = xuApp {
                (Text("\(Self.soXu(xu.xuHienTai)) Xu").bold().foregroundColor(.brandPrimary)
                 + Text(xu.xuTichLuy > 0 ? " · \(Self.soXu(xu.xuTichLuy)) điểm" : "").foregroundColor(.textMuted))
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.trailing)
        .fixedSize(horizontal: true, vertical: false)
    }

    /// Số Xu trừ được cho đơn này (0 = không hiện nút): đơn còn tiền, có khách, khách còn Xu, không phải đơn
    /// App/Mua hộ (khách của đơn là shipper — backend cũng chặn). Xu thiếu thì trừ hết Xu, còn lại thu F1/F4.
    /// 09/12/2026: khách đã có tài khoản app thì khách tự dùng Xu trên app — không hiện công tắc (backend cũng chặn).
    private func soXuDungDuoc(_ d: HoaDonDetailDto) -> Double {
        guard let xu = xuApp, xu.xuHienTai > 0, xu.coTaiKhoanApp != true, d.conLai > 0, d.khachHangId?.isEmpty == false,
              d.phanLoai != "App", d.phanLoai != "Mh" else { return 0 }
        return min(d.conLai, xu.xuHienTai)
    }

    /// Công tắc "Dùng Xu" ngay dưới "Thành tiền", trình bày như Giỏ hàng app khách (chủ quán 01/12/2026). Khác app khách:
    /// gạt BẬT là trừ ví ngay, gạt TẮT là hoàn ngay (đơn giao shipper không ai bấm F1/F4 hộ) — luôn hỏi xác nhận trước.
    @ViewBuilder
    private func congTacXu(_ d: HoaDonDetailDto) -> some View {
        let daTru = (d.payments ?? []).filter { $0.hoanXuDuoc == true }.reduce(0) { $0 + $1.soTien }
        let dungDuoc = soXuDungDuoc(d)
        if daTru > 0 || dungDuoc > 0 {
            let ten = d.tenKhachHangText?.isEmpty == false ? d.tenKhachHangText! : "khách"
            let vi = xuApp?.xuHienTai ?? 0
            Toggle(isOn: Binding(
                get: { xuDangXacNhan ?? (daTru > 0) },
                set: { bat in
                    guard !busy, bat != (daTru > 0) else { return }
                    xuDangXacNhan = bat
                    if bat {
                        pendingAction = .xu(soXu: dungDuoc, ten: ten, conThu: d.conLai - dungDuoc, khongHoanDuoc: thuVaoNgayCu(d))
                    } else {
                        pendingAction = .hoanXu(soXu: daTru, ten: ten, conThu: d.conLai + daTru)
                    }
                }
            )) {
                HStack(spacing: 10) {
                    Image("XuIcon").resizable().aspectRatio(contentMode: .fit).frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Dùng \(Self.soXu(daTru > 0 ? daTru : vi)) Xu")
                            .font(.subheadline.bold())
                            .foregroundColor(Self.xuChu)
                        if daTru > 0 {
                            Text("Còn lại \(Self.soXu(vi)) Xu")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.textMuted)
                        } else {
                            Text("Bật để giảm ngay \(HoaDonFormatting.money(dungDuoc))")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Self.xuChu.opacity(0.85))
                        }
                    }
                }
            }
            .tint(Self.xuChu)
            .disabled(busy)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Self.xuNen)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Self.xuVien, lineWidth: 1.2))
        }
    }

    /// Voucher tháng (chủ quán 22/12/2026 — từ 01/01/2027 thay Xu tháng): khách CHƯA có app thì nhân viên áp hộ ở đây.
    /// Đơn đã gắn voucher tháng (lyDoGiamGia = tên voucher do backend trả) thì hiện nút gỡ (bấm nhầm).
    @ViewBuilder
    private func nutVoucherThang(_ d: HoaDonDetailDto) -> some View {
        let ten = d.tenKhachHangText?.isEmpty == false ? d.tenKhachHangText! : "khách"
        let daAp = d.lyDoGiamGia?.contains("Tích Điểm Tháng") == true || d.lyDoGiamGia?.contains("Quà Tích Luỹ Tháng") == true
        let soTien = min(xuApp?.voucherThang ?? 0, d.conLai)
        if daAp || (soTien > 0 && d.phanLoai != "App" && d.phanLoai != "Mh" && d.phanLoai != "AppDatHang"
                    && (d.lyDoGiamGia ?? "").hasPrefix("Voucher") == false) {
            Button {
                guard !busy else { return }
                pendingAction = daAp ? .boVoucherThang(ten: ten) : .voucherThang(soTien: soTien, ten: ten)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "ticket.fill").font(.title3).foregroundColor(Self.xuChu)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(daAp ? "Đã áp voucher tháng" : "Voucher tháng \(HoaDonFormatting.money(soTien))")
                            .font(.subheadline.bold()).foregroundColor(Self.xuChu)
                        Text(daAp ? "Chạm để gỡ (bấm nhầm)" : "Chạm để áp cho khách")
                            .font(.caption.weight(.semibold)).foregroundColor(Self.xuChu.opacity(0.85))
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Self.xuNen)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Self.xuVien, lineWidth: 1.2))
        }
    }

    /// Đơn ngày trước chưa ghi nợ: backend ghi khoản thu vào NGÀY CŨ (HoaDonThanhToanService) nên Xu trừ rồi không hoàn được.
    private func thuVaoNgayCu(_ d: HoaDonDetailDto) -> Bool {
        guard let ngay = d.ngayGio, d.ngayNo?.isEmpty ?? true else { return false }
        return !ngay.hasPrefix(DateNavFormat.queryDate.string(from: Date()))
    }

    // Màu Xu khớp Theme.xuTang* của app khách.
    private static let xuNen = Color(red: 1, green: 0.953, blue: 0.839)
    private static let xuChu = Color(red: 0.706, green: 0.325, blue: 0.035)
    private static let xuVien = Color(red: 0.961, green: 0.831, blue: 0.541)

    /// "12.500" — cùng định dạng số tiền nhưng không kèm "đ".
    static func soXu(_ v: Double) -> String {
        String(HoaDonFormatting.money(v).dropLast())
    }

    /// Địa chỉ: đã ghim toạ độ → ghim đỏ + "Đã ghim", chạm mở bản đồ (20/12/2026); chưa ghim → chạm hỏi
    /// lưu GPS máy vào địa chỉ khách (đơn có khách). Đơn khách lẻ thì chỉ hiện chữ.
    @ViewBuilder
    private func diaChiRow(_ dc: String, khachHangId: String?, ghimSan: CLLocationCoordinate2D?) -> some View {
        let ghim = toaDoVuaGhim ?? ghimSan
        if let kh = khachHangId, !kh.isEmpty {
            Button {
                if let ghim {
                    banDoGhim = DiaChiGhim(diaChi: dc, khachHangId: kh, toaDo: ghim)
                } else {
                    pendingAction = .toaDo(diaChi: dc, khachHangId: kh)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    if ghim != nil {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "mappin.circle.fill").font(.caption).foregroundColor(.brandPrimary).frame(width: 16)
                            // Chữ đỏ + icon bản đồ nối liền cuối chữ (xuống dòng tự nhiên, không vỡ nhãn khi chỗ hẹp).
                            (Text(dc) + Text("  \(Image(systemName: "map.fill"))").font(.caption))
                                .font(.subheadline)
                                .foregroundColor(.brandPrimary)
                        }
                    } else {
                        iconRow("mappin.and.ellipse", dc)
                    }
                    if let toaDoTrangThai {
                        Text(toaDoTrangThai).font(.caption).foregroundColor(.brandPrimary).padding(.leading, 22)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
        } else {
            iconRow("mappin.and.ellipse", dc)
        }
    }

    private func luuToaDo(diaChi: String, khachHangId: String) async {
        busy = true
        defer { busy = false }
        errorText = nil
        toaDoTrangThai = "Đang lấy vị trí…"
        let kq = await ViTriMotLan().lay()
        guard let l = kq.viTri else {
            toaDoTrangThai = nil
            errorText = kq.loi
            return
        }
        let r = await APIClient.shared.luuToaDoKhach(LuuToaDoKhachRequest(
            khachHangId: khachHangId, diaChi: diaChi,
            lat: l.coordinate.latitude, long: l.coordinate.longitude))
        if r.success {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            toaDoTrangThai = "Đã lưu vị trí (sai số ±\(Int(l.horizontalAccuracy.rounded())) m)"
            toaDoVuaGhim = l.coordinate
            onChanged()
        } else {
            toaDoTrangThai = nil
            errorText = r.message ?? "Lưu vị trí thất bại."
        }
    }

    private func iconRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundColor(.textMuted).frame(width: 16)
            Text(text).font(.subheadline).foregroundColor(.textMuted)
            Spacer()
        }
    }

    private func execute(_ action: PendingAction) async {
        guard let d = detail else { return }
        switch action {
        case .tienMat:
            await run { await thuTien(isCash: true, d: d) }
        case .chuyenKhoan:
            await run { await thuTien(isCash: false, d: d) }
        case .rollback:
            await run { await APIClient.shared.rollback(hoaDonId: hoaDonId) }
        case .ghiNo:
            await run { await APIClient.shared.ghiNo(hoaDonId: hoaDonId) }
        case .xoa:
            // Xoá xong hoá đơn không còn tồn tại nữa — reload như các action khác sẽ nhận về
            // nil và rơi vào nhánh "Không tải được hoá đơn" vô nghĩa. Đóng màn thẳng thay vì
            // load() lại.
            await run(reload: false) { await APIClient.shared.delete(hoaDonId: hoaDonId) }
        case .doiPhuongThuc:
            guard let paymentId = d.payments?.first?.id else { return }
            await run { await APIClient.shared.doiPhuongThucThanhToan(id: paymentId) }
        case .doiPhanLoai:
            await run { await APIClient.shared.doiPhanLoaiHoaDon(hoaDonId: hoaDonId) }
        case .ship(let name):
            await run { await APIClient.shared.ganShipper(hoaDonId: hoaDonId, nguoiShip: name) }
        case .xu(let soXu, _, _, _):
            await run { await APIClient.shared.thuXu(hoaDonId: hoaDonId, soXu: soXu) }
        case .hoanXu:
            await run { await APIClient.shared.hoanXu(hoaDonId: hoaDonId) }
        case .voucherThang:
            await run { await APIClient.shared.apVoucherThang(hoaDonId: hoaDonId) }
        case .boVoucherThang:
            await run { await APIClient.shared.boVoucherThang(hoaDonId: hoaDonId) }
        case .toaDo(let diaChi, let khachHangId):
            await luuToaDo(diaChi: diaChi, khachHangId: khachHangId)
        }
    }

    private func thuTien(isCash: Bool, d: HoaDonDetailDto) async -> ActionResult {
        await APIClient.shared.thuTien(
            hoaDonId: hoaDonId, isCash: isCash, soTien: d.conLai,
            ten: d.tenKhachHangText ?? "Khách lẻ", khachHangId: d.khachHangId
        )
    }

    /// reload=false cho thao tác xoá đơn — sau khi xoá thì hoá đơn không còn tồn tại để load()
    /// lại nữa (sẽ trả về nil, rơi vào nhánh "Không tải được hoá đơn"), nên đóng màn thẳng.
    private func run(reload: Bool = true, _ action: () async -> ActionResult) async {
        busy = true
        let result = await action()
        busy = false
        if result.success {
            onChanged()
            if reload {
                await load()
            } else {
                dismiss()
            }
        } else {
            errorText = result.message ?? "Thao tác thất bại."
        }
    }

    /// Icon nguồn đơn thay icon người ở thẻ khách (24/12/2026 chủ quán: Zalo/Messenger/Page/App/Khác, dùng icon có sẵn).
    /// Backend tính `nguonDon` cho đúng đơn này; bấm icon để chọn kênh của khách (lưu vào khách, các đơn sau theo).
    /// Đơn app/store máy biết chắc → không cho chọn.
    @ViewBuilder
    private func nguonDonIcon(_ d: HoaDonDetailDto) -> some View {
        let icon = Self.iconNguon(d.nguonDon)
        if let kh = d.khachHangId, !kh.isEmpty, d.nguonDon != "Store", d.phanLoai != "AppDatHang" {
            Menu {
                ForEach(Self.kenhChoChon, id: \.ma) { k in
                    Button { Task { await chonKenh(kh, k.ma) } } label: {
                        if d.kenhLienHe == k.ma { Label(k.ten, systemImage: "checkmark") } else { Text(k.ten) }
                    }
                }
                if d.kenhLienHe != nil {
                    Divider()
                    Button("Để máy tự nhận") { Task { await chonKenh(kh, nil) } }
                }
            } label: { icon }
        } else {
            icon
        }
    }

    private static let kenhChoChon: [(ma: String, ten: String)] = [
        ("Zalo", "Zalo"), ("GoiDien", "Gọi điện"), ("Messenger", "Messenger"), ("Page", "Page"), ("App", "App Đenn"), ("Khac", "Khác"),
    ]

    @ViewBuilder
    private static func iconNguon(_ nguon: String?) -> some View {
        let anhTheoNguon = ["Zalo": "IconZalo", "Messenger": "IconMessenger", "Page": "IconPage",
                            "App": "IconApp", "Store": "IconStore"]
        if let anh = nguon.flatMap({ anhTheoNguon[$0] }) {
            Image(anh).resizable().scaledToFit()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        } else {
            Image(systemName: nguon == "GoiDien" ? "phone.circle.fill" : "person.circle.fill")
                .font(.title2)
                .foregroundColor(.brandPrimary)
        }
    }

    private func chonKenh(_ khachHangId: String, _ kenh: String?) async {
        let r = await APIClient.shared.setKenhLienHeKhach(id: khachHangId, kenh: kenh)
        if r.success {
            if let moi = await APIClient.shared.getHoaDonDetail(hoaDonId) { detail = moi }
        } else {
            errorText = r.message ?? "Không lưu được kênh khách."
        }
    }

    private func load() async {
        loading = true
        async let d = APIClient.shared.getHoaDonDetail(hoaDonId)
        async let sp = APIClient.shared.getSanPhamList()
        detail = await d
        hinhAnhMap = Dictionary(uniqueKeysWithValues: await sp.compactMap { p in p.anhNho.map { (p.id, $0) } })
        loading = false
        if let kh = detail?.khachHangId, !kh.isEmpty {
            async let tb = APIClient.shared.getThietBiAppKhach(kh)
            async let xu = APIClient.shared.getXuAppKhach(kh)
            thietBiApp = await tb
            xuApp = await xu
        } else {
            thietBiApp = []
            xuApp = nil
        }
    }

    /// Render chi tiết hoá đơn thành ảnh, copy vào clipboard để dán thẳng vào chat Zalo/Facebook —
    /// khớp cách "Gửi Bill Nợ" bên CongNoListView, dùng ImageRenderer để vẽ hết nội dung kể cả phần
    /// đang cuộn ngoài viewport. Kèm mã QR VietQR lấy qua Backend /api/HoaDon/bill-qr — proxy này
    /// dùng chung BankQrConfig với Desktop nên đổi tài khoản ngân hàng ở 1 chỗ là mọi client cùng
    /// ra 1 mã QR. addInfo đọc thẳng `d.billAddInfo` (Backend tính sẵn, khớp 1:1
    /// BankQrConfig.BuildAddInfo/HoaDonPrinter Desktop) — không tự build lại ở client nữa (đã bỏ
    /// fallback, Backend luôn trả field này rồi).
    private func copyBillImage(_ d: HoaDonDetailDto) async {
        let addInfo = d.billAddInfo ?? ""
        let amount = BillTextBuilder.amount(d)

        let qrData = await APIClient.shared.getBillQrImage(amount: amount, addInfo: addInfo)
        let qrImage = qrData.flatMap { UIImage(data: $0) }

        let content = BillDetailSnapshotView(d: d, qrImage: qrImage)
        let renderer = ImageRenderer(content: content)
        renderer.scale = UIScreen.main.scale
        guard let uiImage = renderer.uiImage else { return }
        UIPasteboard.general.image = uiImage

        copiedFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copiedFeedback = false
        }
    }

    private func copyMoiCaiApp() {
        MoiCaiApp.copyRoiMoMessenger(hoaDonId: hoaDonId)
        moiAppCopiedFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            moiAppCopiedFeedback = false
        }
    }

    /// Copy lời nhắn kèm link trang thanh toán để dán vào chat (Messenger/Zalo) — cùng nội dung
    /// Desktop dán ở tab Page (HoaDonTabControl.Actions.cs SetBillPasteLink).
    private func copyPaymentLink(_ d: HoaDonDetailDto) {
        UIPasteboard.general.string = BillTextBuilder.paymentLinkText(d)

        linkCopiedFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            linkCopiedFeedback = false
        }
    }
}

/// Tin mẫu mời khách cài app đặt hàng — BẢN SAO chữ của TraSuaApp.Desktop/Helpers/MoiCaiAppClipboard.cs
/// (chủ quán chốt 25/12/2026). Sửa một bên thì sửa cả hai. Ưu đãi phải khớp voucher APPFIRST (giảm 20% đơn đầu).
/// Chỉ copy để nhân viên dán gửi tay — không tự gửi (Zalo/Facebook cấm nhắn tự động).
enum MoiCaiAppText {
    static let noiDung = """
    🛵 Đơn hàng đang được giao đến bạn. Cảm ơn bạn đã tin yêu quán. 🥰
    📲 Mời bạn tải app Đenn Coffee để lựa và đặt món nhanh hơn.
    🎁 Tặng bạn voucher -20% và nhiều ưu đãi khác khi đăng kí!
    👉 https://appdathang.denncoffee.com
    """
}

/// Dùng chung cho nút "Mời cài app" và chạm push "đang giao" (AppDelegate, mo="moiApp").
@MainActor
enum MoiCaiApp {
    /// Copy câu mời, mở app Messenger (chủ quán 25/12/2026) rồi báo backend khách của đơn đã được mời — push "đang giao" sau đó
    /// thôi nhắc. Không mở thẳng được chat của khách: Messenger không nhận mã nào Facebook cấp cho Page.
    static func copyRoiMoMessenger(hoaDonId: String) {
        UIPasteboard.general.string = MoiCaiAppText.noiDung
        if let messenger = URL(string: "https://www.messenger.com/t/") {
            UIApplication.shared.open(messenger, options: [.universalLinksOnly: true]) { moDuoc in
                if !moDuoc, let duPhong = URL(string: "fb-messenger://") { UIApplication.shared.open(duPhong) }
            }
        }
        // App xuống nền ngay khi Messenger mở — xin thêm vài giây để request đi xong.
        let nen = UIApplication.shared.beginBackgroundTask(withName: "da-moi-app")
        Task {
            _ = await APIClient.shared.daMoiApp(hoaDonId: hoaDonId)
            UIApplication.shared.endBackgroundTask(nen)
        }
    }

    /// App vừa được push đánh thức từ trạng thái tắt hẳn thì chưa active, lúc đó iOS bỏ qua lệnh mở app khác — chờ tối đa 3 giây.
    static func tuPush(hoaDonId: String) async {
        for _ in 0..<30 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        copyRoiMoMessenger(hoaDonId: hoaDonId)
    }
}

/// Nội dung bill dạng hoá đơn giấy monospace — port 1:1 HoaDonPrinter.BuildContent/BuildFooterContent
/// (Desktop) để "Gửi Bill" trên mobile ra đúng y hệt bill in/preview bên quầy. Vài phần Desktop có mà
/// DTO mobile không trả (điểm thưởng, số dư ví) được bỏ qua có chủ đích — không đoán số liệu.
enum BillTextBuilder {
    private static let footerWidth = 27
    private static let headerWidth = 32

    /// Khớp HoaDonPrinter.BuildMaHoaDon (Desktop) / buildMaHoaDonBill (Mobile JS).
    static func buildMaHoaDon(_ id: String) -> String { "HD" + id.prefix(8) }

    /// Khớp HoaDonPrinter.GetAmount (Desktop): gộp cả nợ cũ (đã ghi nợ) LẪN đơn khác chưa ghi nợ,
    /// không thì còn lại/thành tiền.
    static func amount(_ d: HoaDonDetailDto) -> Double {
        let bill = d.conLai > 0 ? d.conLai : d.thanhTien
        let no = d.tongNoKhachHang ?? 0
        let donKhac = d.tongDonKhacDangGiao ?? 0
        if no > 0 || donKhac > 0 { return d.conLai + no + donKhac }
        return bill
    }

    /// Khớp HoaDonPrinter.ToAsciiNoDiacritics (Desktop) / toAsciiNoDiacritics (Mobile JS).
    static func toAsciiNoDiacritics(_ s: String, upper: Bool = true) -> String {
        guard !s.isEmpty else { return "" }
        let folded = s.folding(options: .diacriticInsensitive, locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
        return upper ? folded.uppercased() : folded
    }

    /// Lời nhắn kèm link trang thanh toán — y hệt câu Desktop dán ở tab Page (HoaDonTabControl.Actions.cs
    /// SetBillPasteLink). Mã ngắn "HDxxxxxxxx" thay Guid đầy đủ — Backend tự tra Guid thật từ 8 hex đầu
    /// (xem HoaDonController.GetBillQrByHoaDonId/ResolveIdByShortCodeAsync).
    static func paymentLinkText(_ d: HoaDonDetailDto) -> String {
        let link = "\(Prefs.apiBase)/api/HoaDon/\(buildMaHoaDon(d.id))/qr"
        return """
            Đenn Coffee xin gửi bạn mã QR thanh toán hóa đơn.

            Bạn vui lòng quét mã QR tại đường link bên dưới để thanh toán nhé!

            \(link)

            Cảm ơn bạn đã ủng hộ Đenn!
            """
    }

    static func build(_ d: HoaDonDetailDto) -> String {
        var sb = ""
        addCenterText(&sb, "ĐENN", width: headerWidth)
        addCenterText(&sb, "02 Lý Thường Kiệt", width: headerWidth)
        addCenterText(&sb, "0889 664 007", width: headerWidth)
        sb += "===========================\n"

        if d.khachHangId != nil {
            sb += "KH: \(d.tenKhachHangText ?? "")\n"
            if let dc = d.diaChiText { sb += "\(dc)\n" }
            sb += "\(formatPhone(d.soDienThoaiText))\n"
        }
        sb += "\n"

        let allToppings = d.chiTietHoaDonToppings ?? []
        for ct in d.chiTietHoaDons ?? [] where ct.donGia > 0 {
            let bienThe = (ct.tenBienThe?.isEmpty == false && ct.tenBienThe != "Size Chuẩn") ? " (\(ct.tenBienThe!))" : ""
            // Cộng thêm toppingTien vào thành tiền dòng — khớp itemRow trên màn hình chi tiết (dòng
            // 242), tránh lệch giữa hiển thị app và text gửi khách khi món có topping.
            let toppings = HoaDonDetailView.toppingParts(ct.toppingText, allToppings: allToppings)
            let toppingTien = toppings.reduce(0.0) { $0 + $1.tien }
            sb += "- \(ct.tenSanPham)\(bienThe)\n"
            sb += "   \(ct.soLuong) x \(moneyPlain(ct.donGia)) = \(moneyPlain(ct.donGia * Double(ct.soLuong) + toppingTien))\n"
            // In kèm giá từng topping ("Kem Flan x2 +16k") thay vì chỉ tên trơn — khớp cách hiển thị
            // trên màn hình chi tiết (itemRow), tránh khách không biết +16k đến từ đâu.
            for topping in toppings {
                sb += "      + \(topping.text)\n"
            }
            if let note = ct.noteText, !note.isEmpty {
                sb += "      * \(note)\n"
            }
            sb += "\n"
        }

        sb += "---------------------------\n"
        if d.giamGia > 0 {
            addRow(&sb, "TỔNG CỘNG:", d.tongTien)
            addRow(&sb, "Giảm giá:", d.giamGia)
            addRow(&sb, "Thành tiền:", d.thanhTien)
        } else {
            addRow(&sb, "Thành tiền:", d.thanhTien)
        }
        if d.daThu > 0 {
            addRow(&sb, "Đã thu:", d.daThu)
            addRow(&sb, "Còn lại:", d.conLai)
        }
        let no = d.tongNoKhachHang ?? 0
        let donKhac = d.tongDonKhacDangGiao ?? 0
        if no > 0 {
            sb += "---------------------------\n"
            addRow(&sb, "Công nợ:", no)
            addRow(&sb, "TỔNG:", no + d.conLai)
        }
        if donKhac > 0 {
            sb += "---------------------------\n"
            addRow(&sb, "Đơn khác:", donKhac)
            addRow(&sb, "TỔNG:", no + d.conLai + donKhac)
        }
        sb += "===========================\n"

        // Canh giữa dòng cảm ơn theo bề rộng nội dung thực tế — khớp Desktop (footerWidth tính từ
        // dòng dài nhất đã có, không phải width=32 mặc định của header).
        let bodyWidth = sb.split(separator: "\n", omittingEmptySubsequences: false).map(\.count).max() ?? headerWidth

        addCenterText(&sb, "Quán nhỏ cảm ơn to.", width: bodyWidth)
        addCenterText(&sb, "Cảm ơn bạn đã tin yêu quán.", width: bodyWidth)
        addCenterText(&sb, "Đenn ♥", width: bodyWidth)

        return sb.trimmingCharacters(in: .newlines)
    }

    private static func moneyPlain(_ v: Double) -> String {
        HoaDonFormatting.moneyFormatter.string(from: NSNumber(value: v)) ?? "\(Int(v))"
    }

    private static func formatPhone(_ phone: String?) -> String {
        guard let phone, !phone.isEmpty else { return "" }
        let d = phone.filter(\.isNumber)
        if d.count == 10 {
            return "\(d.prefix(4)) \(d.dropFirst(4).prefix(3)) \(d.dropFirst(7))"
        } else if d.count == 11 {
            return "\(d.prefix(3)) \(d.dropFirst(3).prefix(4)) \(d.dropFirst(7))"
        }
        return phone
    }

    private static func addRow(_ sb: inout String, _ left: String, _ right: Double, width: Int = footerWidth) {
        let r = moneyPlain(right)
        let space = max(1, width - left.count - r.count)
        sb += left + String(repeating: " ", count: space) + r + "\n"
    }

    private static func addCenterText(_ sb: inout String, _ text: String, width: Int) {
        let space = max(0, (width - text.count) / 2)
        sb += String(repeating: " ", count: space) + text + "\n"
    }
}

/// Layout riêng để render ảnh "Gửi Bill" — nền trắng cố định để ảnh dán vào chat luôn đọc được bất
/// kể theme máy, độc lập với ScrollView (không rasterize hết nội dung ngoài viewport).
/// Dòng nhắc NGAY DƯỚI mã QR trong ảnh bill gửi khách (Gửi Bill / Gửi Bill nợ) — cùng câu với
/// BankQrConfig.NhacGiuNoiDungCk (backend/Desktop): khách sửa nội dung CK thì SePay không tự thu được.
struct NhacGiuNoiDungCkText: View {
    var body: some View {
        Text("Quý khách vui lòng không thay đổi nội dung chuyển khoản (ghi chú)!")
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Color(red: 0.73, green: 0.11, blue: 0.11))
            .multilineTextAlignment(.center)
            .frame(width: 220)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct BillDetailSnapshotView: View {
    let d: HoaDonDetailDto
    let qrImage: UIImage?

    var body: some View {
        VStack(spacing: 12) {
            Text(BillTextBuilder.build(d))
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .foregroundColor(.black)
                .fixedSize()

            if let qrImage {
                Image(uiImage: qrImage)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 200, height: 200)
                NhacGiuNoiDungCkText()
            }
        }
        .padding(16)
        .background(Color.white)
    }
}

/// Khối card bo góc dùng cho từng nhóm thông tin trong các màn "chi tiết" (HoaDonDetailView,
/// ThanhToanDetailView) — thay cho danh sách phẳng ngăn cách bằng Divider trước đây, phân tách rõ
/// ràng hơn. Internal để dùng chung xuyên suốt app.
struct DetailCard<Content: View>: View {
    let content: Content
    /// Khi set (vd .dangerColor cho đơn có nợ), nền card đổi sang pastel màu này thay vì màu xám
    /// mặc định — nhấn mạnh trực quan ngay trên card, không cần đọc số.
    var tint: Color?

    init(tint: Color? = nil, @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            // 09/11/2026: thẻ trắng bo 18 có bóng (style app khách); có tint thì phủ màu nhạt.
            .background(TheNen(phu: tint?.opacity(0.14)))
    }
}

/// Dùng chung cho mọi màn "chi tiết" có action button (HoaDonDetailView, ThanhToanDetailView) —
/// khớp icon + mã tắt + caption 1 kiểu xuyên suốt app.
struct ActionButtonView: View {
    /// Tên SF Symbol (xem AppIcon) — tô theo màu nút, disabled tự xám qua .tint(.gray).
    let icon: String
    let code: String?
    let caption: String
    let color: Color
    var prominent: Bool = false
    /// Nút phụ (không phải Tiền mặt/Chuyển khoản) co còn ~nửa kích thước, xếp 4 cột thay vì 2 —
    /// nhóm nút chính F1/F4 giữ nguyên cỡ lớn ở trên, phần còn lại chỉ cần bấm được, không cần to
    /// bằng 2 nút thu tiền chính (xem actionButtons()).
    var compact: Bool = false
    /// Nút không áp dụng cho hoá đơn hiện tại vẫn HIỂN THỊ (mờ đi) thay vì ẩn hẳn — giữ đúng vị trí
    /// cố định trong actionButtons(), tránh chỗ trống trong grid mà vẫn không bấm được.
    var disabled: Bool = false
    let action: () -> Void

    init(icon: String, code: String?, caption: String, color: Color, prominent: Bool = false, compact: Bool = false, disabled: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.code = code
        self.caption = caption
        self.color = color
        self.prominent = prominent
        self.compact = compact
        self.disabled = disabled
        self.action = action
    }

    private var label: some View {
        // Nút compact cao ~44pt (chuẩn vùng chạm Apple) — bản cũ chữ 9pt/icon 11pt, cao ~30pt, khó bấm.
        VStack(spacing: compact ? 2 : 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                if let code {
                    Text(code).fontWeight(.bold)
                }
            }
            .font(compact ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
            Text(caption)
                .font(compact ? .caption2.weight(.medium) : .footnote.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: compact ? 38 : 44)
        .padding(.vertical, compact ? 2 : 4)
    }

    var body: some View {
        if prominent {
            Button(action: action) { label }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .tint(disabled ? .gray : color)
                .disabled(disabled)
        } else {
            Button(action: action) { label }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .tint(disabled ? .gray : color)
                .disabled(disabled)
        }
    }
}
