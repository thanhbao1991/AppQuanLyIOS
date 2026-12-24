import SwiftUI
import PhotosUI
import PDFKit

/// Tab Hồ sơ: các lần khám của người đang xem, mới nhất trước.
struct SKHoSoView: View {
    @EnvironmentObject private var store: SKStore
    @StateObject private var luong = SKLuongQuet()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SKDauTrang(tieuDe: "Hồ sơ khám")
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        noiDung
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
                .refreshable { await store.taiNguoiDangChon() }
            }
            .background(SK.nen)
            .toolbar(.hidden, for: .navigationBar)
            .skLuongQuet(luong)
        }
    }

    @ViewBuilder
    private var noiDung: some View {
        if store.dangChon != nil {
            Button {
                luong.batDau()
            } label: {
                Label("Thêm lần khám (quét phiếu / nhập tay)", systemImage: "doc.viewfinder")
            }
            .buttonStyle(SKNutChinh())
            if store.lanKhams.isEmpty {
                SKTrong(icon: "doc.text.magnifyingglass", tieuDe: "Chưa có lần khám nào",
                        moTa: "Chụp phiếu xét nghiệm hoặc đơn khám — AI đọc giúp, bạn duyệt lại rồi lưu.")
            }
            ForEach(store.lanKhams) { lk in
                NavigationLink {
                    SKLanKhamChiTiet(lanKhamId: lk.id)
                } label: {
                    SKTheLanKham(lk: lk)
                }
                .buttonStyle(.plain)
            }
        } else if store.daTaiLanDau {
            SKTrong(icon: "person.2", tieuDe: "Chưa có thành viên", moTa: "Bấm \"Thêm\" ở đầu trang để thêm người trong nhà.")
        }
    }
}

private struct SKTheLanKham: View {
    let lk: SKLanKhamTomTat

    var body: some View {
        SKThe {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SKNgay.chuNgay(lk.ngayKham)).font(SK.font(.headline, .bold)).foregroundStyle(SK.chu)
                        if let cs = lk.coSoYTe?.skNil {
                            Text(cs).font(SK.font(.footnote)).foregroundStyle(SK.chuPhu).lineLimit(1)
                        }
                    }
                    Spacer()
                    if lk.soChiSo > 0 { SKHuyHieu(mucDo: lk.mucDoCaoNhat) }
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(SK.vien)
                }
                if let cd = lk.chanDoan?.skNil {
                    Text(cd).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.dam).lineLimit(2)
                }
                dongVien
                if let tk = lk.ngayTaiKham, (SKNgay.conMayNgay(tk) ?? -1) >= 0 {
                    Label("Tái khám \(SKNgay.chuGan(tk).lowercased()) lúc \(SKNgay.chuGio(tk))", systemImage: "calendar.badge.clock")
                        .font(SK.font(.footnote, .semibold))
                        .foregroundStyle(SK.sanHo)
                }
            }
        }
    }

    private var dongVien: some View {
        HStack(spacing: 6) {
            if lk.soChiSo > 0 { SKVien(chu: "\(lk.soChiSo) chỉ số", icon: "list.bullet") }
            if lk.soBatThuong > 0 { SKVien(chu: "\(lk.soBatThuong) ngoài ngưỡng", icon: "exclamationmark", mau: SK.cam) }
            if let nb = lk.ngayBenh { SKVien(chu: "Ngày \(nb) của bệnh", icon: "thermometer.medium", mau: SK.sanHo) }
            if lk.soTep > 0 { SKVien(chu: "\(lk.soTep)", icon: "photo", mau: SK.chuPhu) }
        }
    }
}

// MARK: - Chi tiết lần khám

struct SKLanKhamChiTiet: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    let lanKhamId: String
    @State private var lk: SKLanKham?
    @State private var loi: String?
    @State private var suaNhap: SKNhapLanKham?
    @State private var hoiXoa = false
    @State private var xemTep: SKTep?
    @State private var themAnh: [PhotosPickerItem] = []
    @State private var dangTaiAnh = false
    @State private var loiPhu: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let lk {
                    SKTheThongTinKham(lk: lk)
                    SKMucKetQuaXem(ketQuas: lk.ketQuas)
                    mucTep(lk)
                } else if let loi {
                    SKLoiView(loi: loi) { Task { await tai() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(SK.nen)
        .navigationTitle(lk.map { "Khám " + SKNgay.chuNgay($0.ngayKham) } ?? "Lần khám")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { menuSua }
        .task { await tai() }
        .refreshable { await tai() }
        .sheet(item: $suaNhap) { n in
            SKLanKhamForm(nhap: n, daLuu: { await tai() })
                .environmentObject(store)
        }
        .sheet(item: $xemTep) { t in
            SKXemTep(tep: t)
                .environmentObject(store)
        }
        .confirmationDialog("Xoá lần khám này?", isPresented: $hoiXoa, titleVisibility: .visible) {
            Button("Xoá hẳn", role: .destructive) { Task { await xoa() } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Kết quả xét nghiệm và ảnh phiếu của lần khám này sẽ bị xoá, không khôi phục được.")
        }
        .alert("Có lỗi", isPresented: Binding(get: { loiPhu != nil }, set: { if !$0 { loiPhu = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(loiPhu ?? "")
        }
        .onChange(of: themAnh) { ds in
            guard !ds.isEmpty else { return }
            Task { await taiLenAnh(ds) }
        }
    }

    private var menuSua: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button {
                    if let lk { suaNhap = SKNhapLanKham.tuLanKham(lk) }
                } label: {
                    Label("Sửa", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    hoiXoa = true
                } label: {
                    Label("Xoá lần khám", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .disabled(lk == nil)
        }
    }

    private func mucTep(_ lk: SKLanKham) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SKTieuDeMuc(chu: "Ảnh phiếu", icon: "photo.on.rectangle")
                if dangTaiAnh {
                    ProgressView()
                } else {
                    PhotosPicker(selection: $themAnh, maxSelectionCount: 6, matching: .images) {
                        Label("Thêm", systemImage: "plus").font(SK.font(.subheadline, .semibold))
                    }
                }
            }
            let teps = lk.teps ?? []
            if teps.isEmpty {
                Text("Chưa có ảnh phiếu.").font(SK.font(.footnote)).foregroundStyle(SK.chuPhu)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(teps) { t in
                        SKAnhNho(tep: t)
                            .onTapGesture { xemTep = t }
                            .contextMenu {
                                Button(role: .destructive) {
                                    Task { await xoaTep(t) }
                                } label: {
                                    Label("Xoá ảnh", systemImage: "trash")
                                }
                            }
                    }
                }
                Text("Chạm để xem, giữ để xoá.").font(SK.font(.caption2)).foregroundStyle(SK.chuPhu)
            }
        }
    }

    private func tai() async {
        switch await store.api.lanKham(lanKhamId) {
        case .success(let v):
            lk = v
            loi = nil
        case .failure(let e):
            if lk == nil { loi = e.thongBao } else { loiPhu = e.thongBao }
        }
    }

    private func xoa() async {
        switch await store.api.xoaLanKham(lanKhamId) {
        case .success:
            await store.sauKhiSua()
            dismiss()
        case .failure(let e):
            loiPhu = e.thongBao
        }
    }

    private func taiLenAnh(_ ds: [PhotosPickerItem]) async {
        themAnh = []
        dangTaiAnh = true
        var loiSo = 0
        for (i, item) in ds.enumerated() {
            guard let d = try? await item.loadTransferable(type: Data.self), let anh = UIImage(data: d), let nen = SKAnh.nen(anh) else {
                loiSo += 1
                continue
            }
            let ten = "phieu-\((lk?.teps?.count ?? 0) + i + 1).jpg"
            if case .failure = await store.api.themTep(lanKhamId: lanKhamId, du: nen, mime: "image/jpeg", tenTep: ten) { loiSo += 1 }
        }
        dangTaiAnh = false
        await tai()
        await store.taiNguoiDangChon()
        if loiSo > 0 { loiPhu = "\(loiSo) ảnh chưa tải lên được — thử lại." }
    }

    private func xoaTep(_ t: SKTep) async {
        switch await store.api.xoaTep(t.id) {
        case .success:
            await tai()
            await store.taiNguoiDangChon()
        case .failure(let e):
            loiPhu = e.thongBao
        }
    }
}

private struct SKTheThongTinKham: View {
    let lk: SKLanKham

    var body: some View {
        SKThe {
            VStack(alignment: .leading, spacing: 10) {
                if let cd = lk.chanDoan?.skNil {
                    Text(cd).font(SK.font(.title3, .bold)).foregroundStyle(SK.dam)
                }
                SKDongThongTin(icon: "calendar", nhan: "Ngày khám", giaTri: SKNgay.chuNgay(lk.ngayKham))
                if let v = lk.coSoYTe?.skNil { SKDongThongTin(icon: "building.2", nhan: "Cơ sở", giaTri: v) }
                if let v = lk.bacSi?.skNil { SKDongThongTin(icon: "stethoscope", nhan: "Bác sĩ", giaTri: v) }
                if let nb = lk.ngayBenh {
                    SKDongThongTin(icon: "thermometer.medium", nhan: "Ngày của bệnh",
                                   giaTri: "Ngày \(nb) (từ \(SKNgay.chuNgay(lk.ngayKhoiPhat)))")
                }
                if let tk = lk.ngayTaiKham {
                    SKDongThongTin(icon: "calendar.badge.clock", nhan: "Tái khám", giaTri: "\(SKNgay.chuNgay(tk)) \(SKNgay.chuGio(tk))")
                }
                if let g = lk.ghiChu?.skNil {
                    Text(g).font(SK.font(.footnote)).foregroundStyle(SK.chuPhu)
                }
            }
        }
    }
}

private struct SKNhomKetQua: Identifiable {
    let ten: String
    let ds: [SKKetQua]
    var id: String { ten }
}

/// Kết quả xét nghiệm theo nhóm (Huyết học, Sinh hoá…).
struct SKMucKetQuaXem: View {
    let ketQuas: [SKKetQua]

    private var nhom: [SKNhomKetQua] {
        var thuTu: [String] = []
        var theoNhom: [String: [SKKetQua]] = [:]
        for k in ketQuas.sorted(by: { $0.thuTu < $1.thuTu }) {
            let n = k.nhom?.skNil ?? "Khác"
            if theoNhom[n] == nil { thuTu.append(n) }
            theoNhom[n, default: []].append(k)
        }
        return thuTu.map { SKNhomKetQua(ten: $0, ds: theoNhom[$0] ?? []) }
    }

    var body: some View {
        if ketQuas.isEmpty {
            SKThe {
                Text("Lần khám này chưa có kết quả xét nghiệm.").font(SK.font(.subheadline)).foregroundStyle(SK.chuPhu)
            }
        } else {
            ForEach(nhom) { n in
                VStack(alignment: .leading, spacing: 8) {
                    SKTieuDeMuc(chu: n.ten)
                    SKThe(dem: 4) {
                        VStack(spacing: 0) {
                            ForEach(Array(n.ds.enumerated()), id: \.offset) { i, k in
                                if i > 0 { Divider().padding(.horizontal, 12) }
                                SKDongKetQuaXem(k: k)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct SKDongKetQuaXem: View {
    let k: SKKetQua

    private var mucDo: Int { k.mucDo ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(k.tenChiSo).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                Spacer(minLength: 6)
                Text(k.chuKetQua)
                    .font(SK.font(.headline, .bold))
                    .foregroundStyle(mucDo >= 2 ? SK.mau(mucDo) : SK.chu)
                if let dv = k.donVi?.skNil {
                    Text(dv).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                }
            }
            HStack(spacing: 6) {
                if let tc = k.chuThamChieu {
                    Text("Tham chiếu \(tc)" + (k.thamChieuMacDinh == true ? " (mặc định)" : ""))
                        .font(SK.font(.caption))
                        .foregroundStyle(SK.chuPhu)
                }
                Spacer(minLength: 4)
                if mucDo > 0 { SKHuyHieu(mucDo: mucDo) }
            }
            if let truoc = k.giaTriTruoc {
                dongTruoc(truoc)
            }
            if mucDo >= 2, let gt = k.giaiThich?.skNil {
                Text(gt).font(SK.font(.caption)).foregroundStyle(SK.mau(mucDo)).fixedSize(horizontal: false, vertical: true)
            }
            if k.daNhanDien == false {
                Text("Chỉ số ngoài danh mục — chỉ lưu, không vẽ xu hướng.").font(SK.font(.caption2)).foregroundStyle(SK.xam)
            }
        }
        .padding(12)
    }

    private func dongTruoc(_ truoc: Double) -> some View {
        var chu = "Lần trước \(SKSo.chu(truoc))"
        if let n = k.ngayTruoc { chu += " (\(SKNgay.chuNgayNgan(n)))" }
        if let pt = k.phanTramThayDoi { chu += " · \(pt >= 0 ? "+" : "")\(SKSo.chu(pt))%" }
        return HStack(spacing: 4) {
            Image(systemName: SK.iconXuHuong(k.xuHuong)).font(.system(size: 11)).foregroundStyle(SK.mauXuHuong(k.xuHuong))
            Text(chu).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
            if let xh = k.xuHuong, xh != "on-dinh", xh != "mot-lan" {
                Text("· " + SK.tenXuHuong(xh).lowercased()).font(SK.font(.caption, .semibold)).foregroundStyle(SK.mauXuHuong(xh))
            }
        }
    }
}

/// Ô ảnh nhỏ của một tệp (PDF thì hiện biểu tượng).
struct SKAnhNho: View {
    @EnvironmentObject private var store: SKStore
    let tep: SKTep
    @State private var anh: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SK.nhat)
            if let anh {
                Image(uiImage: anh).resizable().scaledToFill()
            } else if tep.laPdf {
                VStack(spacing: 4) {
                    Image(systemName: "doc.richtext.fill").font(.system(size: 28)).foregroundStyle(SK.chinh)
                    Text("PDF").font(SK.font(.caption2, .bold)).foregroundStyle(SK.dam)
                }
            } else {
                ProgressView()
            }
        }
        .frame(height: 120)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: tep.id) {
            guard !tep.laPdf, anh == nil else { return }
            anh = await store.anh(tep.id, nho: true)
        }
    }
}

// MARK: - Xem tệp

struct SKXemTep: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    let tep: SKTep
    @State private var du: Data?
    @State private var loi = false
    @State private var tepChiaSe: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                noiDung
            }
            .navigationTitle(tep.tenTep)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if let tepChiaSe {
                        ShareLink(item: tepChiaSe) { Image(systemName: "square.and.arrow.up") }
                    }
                }
            }
        }
        .task { await tai() }
    }

    @ViewBuilder
    private var noiDung: some View {
        if let du {
            if tep.laPdf {
                SKPdfView(du: du)
            } else if let anh = UIImage(data: du) {
                SKZoomAnh(anh: anh)
            } else {
                Text("Không mở được tệp.").foregroundStyle(Color.white)
            }
        } else if loi {
            Text("Không tải được tệp — kiểm tra mạng.").foregroundStyle(Color.white)
        } else {
            ProgressView().tint(Color.white)
        }
    }

    private func tai() async {
        guard let d = await store.duLieuTep(tep.id, nho: false) else {
            loi = true
            return
        }
        du = d
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(tep.tenTep.isEmpty ? "phieu" : tep.tenTep)
        if (try? d.write(to: url, options: [.atomic, .completeFileProtection])) != nil { tepChiaSe = url }
    }
}

/// Ảnh phóng to bằng 2 ngón (UIScrollView) — đọc rõ chữ nhỏ trên phiếu.
struct SKZoomAnh: UIViewRepresentable {
    let anh: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let sv = UIScrollView()
        sv.minimumZoomScale = 1
        sv.maximumZoomScale = 6
        sv.bouncesZoom = true
        sv.showsHorizontalScrollIndicator = false
        sv.showsVerticalScrollIndicator = false
        sv.delegate = context.coordinator
        sv.backgroundColor = .black
        let iv = UIImageView(image: anh)
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        sv.addSubview(iv)
        NSLayoutConstraint.activate([
            iv.leadingAnchor.constraint(equalTo: sv.contentLayoutGuide.leadingAnchor),
            iv.trailingAnchor.constraint(equalTo: sv.contentLayoutGuide.trailingAnchor),
            iv.topAnchor.constraint(equalTo: sv.contentLayoutGuide.topAnchor),
            iv.bottomAnchor.constraint(equalTo: sv.contentLayoutGuide.bottomAnchor),
            iv.widthAnchor.constraint(equalTo: sv.frameLayoutGuide.widthAnchor),
            iv.heightAnchor.constraint(equalTo: sv.frameLayoutGuide.heightAnchor),
        ])
        context.coordinator.anhView = iv
        let cham2 = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.cham2(_:)))
        cham2.numberOfTapsRequired = 2
        sv.addGestureRecognizer(cham2)
        return sv
    }

    func updateUIView(_ uiView: UIScrollView, context: Context) {
        context.coordinator.anhView?.image = anh
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var anhView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { anhView }

        @objc func cham2(_ g: UITapGestureRecognizer) {
            guard let sv = g.view as? UIScrollView else { return }
            if sv.zoomScale > 1 {
                sv.setZoomScale(1, animated: true)
            } else {
                let p = g.location(in: anhView)
                let co = CGSize(width: sv.bounds.width / 3, height: sv.bounds.height / 3)
                sv.zoom(to: CGRect(x: p.x - co.width / 2, y: p.y - co.height / 2, width: co.width, height: co.height), animated: true)
            }
        }
    }
}

struct SKPdfView: UIViewRepresentable {
    let du: Data

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .black
        v.document = PDFDocument(data: du)
        return v
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}
