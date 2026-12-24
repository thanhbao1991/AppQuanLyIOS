import SwiftUI
import Charts

/// Tab Xu hướng: mỗi chỉ số một thẻ có biểu đồ nhỏ; chạm vào xem biểu đồ lớn + từng lần đo.
struct SKXuHuongView: View {
    @EnvironmentObject private var store: SKStore
    @State private var chiNgoaiNguong = false

    private var ds: [SKXuHuong] {
        chiNgoaiNguong ? store.xuHuong.filter { $0.mucDoMoiNhat >= 2 } : store.xuHuong
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SKDauTrang(tieuDe: "Xu hướng")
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
        }
    }

    @ViewBuilder
    private var noiDung: some View {
        if store.xuHuong.isEmpty {
            SKTrong(icon: "chart.xyaxis.line", tieuDe: "Chưa có dữ liệu",
                    moTa: "Lưu kết quả xét nghiệm — từ lần thứ 2 trở đi app vẽ biểu đồ thay đổi của từng chỉ số.")
        } else {
            Picker("Lọc", selection: $chiNgoaiNguong) {
                Text("Tất cả (\(store.xuHuong.count))").tag(false)
                Text("Ngoài ngưỡng").tag(true)
            }
            .pickerStyle(.segmented)
            if ds.isEmpty {
                SKTrong(icon: "checkmark.seal", tieuDe: "Không có chỉ số ngoài ngưỡng", moTa: "Theo lần xét nghiệm gần nhất của từng chỉ số.")
            }
            ForEach(ds) { x in
                NavigationLink {
                    SKXuHuongChiTiet(x: x)
                } label: {
                    SKTheXuHuong(x: x)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct SKTheXuHuong: View {
    let x: SKXuHuong

    var body: some View {
        SKThe(dem: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.tenChiSo).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu).lineLimit(1)
                        Text(x.xuHuongTen).font(SK.font(.caption, .semibold)).foregroundStyle(SK.mauXuHuong(x.xuHuong))
                    }
                    Spacer()
                    if let cuoi = x.diem.last {
                        Text(SKSo.chu(cuoi.giaTri))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(x.mucDoMoiNhat >= 2 ? SK.mau(x.mucDoMoiNhat) : SK.chu)
                        if let dv = x.donVi { Text(dv).font(SK.font(.caption)).foregroundStyle(SK.chuPhu) }
                    }
                }
                if x.diem.count >= 2 {
                    SKBieuDo(x: x, nho: true, chon: .constant(nil))
                        .frame(height: 64)
                } else if let cuoi = x.diem.first {
                    Text("1 lần đo · \(SKNgay.chuNgay(cuoi.ngay))").font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                }
            }
        }
    }
}

/// Biểu đồ của một chỉ số: dải xanh nhạt = khoảng bình thường, chấm tô màu theo mức đánh giá.
struct SKBieuDo: View {
    let x: SKXuHuong
    let nho: Bool
    @Binding var chon: SKDiem?
    private let diem: [Diem]

    struct Diem: Identifiable {
        let id: Int
        let ngay: Date
        let giaTri: Double
        let mucDo: Int
        let goc: SKDiem
    }

    init(x: SKXuHuong, nho: Bool, chon: Binding<SKDiem?>) {
        self.x = x
        self.nho = nho
        _chon = chon
        diem = x.diem.enumerated().compactMap { i, d in
            guard let ngay = SKNgay.doc(d.ngay) else { return nil }
            return Diem(id: i, ngay: ngay, giaTri: d.giaTri, mucDo: d.mucDo, goc: d)
        }
    }

    var body: some View {
        Chart {
            daiBinhThuong
            duongGiaTri
            dangChon
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis(nho ? .hidden : .automatic)
        .chartYAxis(nho ? .hidden : .automatic)
        .chartOverlay { proxy in
            if !nho {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { viTri in
                            chon = gan(viTri, proxy: proxy, geo: geo)
                        }
                }
            }
        }
    }

    @ChartContentBuilder
    private var daiBinhThuong: some ChartContent {
        if let t = x.thamChieuThap, let c = x.thamChieuCao {
            ForEach(diem) { d in
                AreaMark(x: .value("Ngày", d.ngay), yStart: .value("Thấp", t), yEnd: .value("Cao", c))
                    .foregroundStyle(SK.xanhLa.opacity(0.12))
            }
        } else if let t = x.thamChieuThap {
            nguong(t, "Ngưỡng dưới")
        } else if let c = x.thamChieuCao {
            nguong(c, "Ngưỡng trên")
        }
    }

    private func nguong(_ v: Double, _ ten: String) -> some ChartContent {
        RuleMark(y: .value(ten, v))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .foregroundStyle(SK.xanhLa.opacity(0.7))
    }

    @ChartContentBuilder
    private var duongGiaTri: some ChartContent {
        ForEach(diem) { d in
            LineMark(x: .value("Ngày", d.ngay), y: .value("Giá trị", d.giaTri))
                .foregroundStyle(SK.chinh)
                .lineStyle(StrokeStyle(lineWidth: nho ? 2 : 2.5))
                .interpolationMethod(.monotone)
            PointMark(x: .value("Ngày", d.ngay), y: .value("Giá trị", d.giaTri))
                .foregroundStyle(SK.mau(d.mucDo))
                .symbolSize(coCham(d))
        }
    }

    @ChartContentBuilder
    private var dangChon: some ChartContent {
        if !nho, let c = chon, let ngay = SKNgay.doc(c.ngay) {
            RuleMark(x: .value("Đang chọn", ngay))
                .foregroundStyle(SK.chuPhu.opacity(0.4))
                .annotation(position: .top, alignment: .center) {
                    SKNhanDiem(d: c)
                }
        }
    }

    private func coCham(_ d: Diem) -> CGFloat {
        if nho { return 24 }
        if let c = chon, c.lanKhamId == d.goc.lanKhamId, c.ngay == d.goc.ngay { return 140 }
        return 60
    }

    private func gan(_ viTri: CGPoint, proxy: ChartProxy, geo: GeometryProxy) -> SKDiem? {
        let khung = geo[proxy.plotAreaFrame]
        let xTrong = viTri.x - khung.origin.x
        guard let ngay: Date = proxy.value(atX: xTrong) else { return nil }
        return diem.min(by: { abs($0.ngay.timeIntervalSince(ngay)) < abs($1.ngay.timeIntervalSince(ngay)) })?.goc
    }
}

private struct SKNhanDiem: View {
    let d: SKDiem

    var body: some View {
        Text("\(SKSo.chu(d.giaTri)) · \(SKNgay.chuNgayNgan(d.ngay))")
            .font(SK.font(.caption, .bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(SK.mau(d.mucDo)))
    }
}

// MARK: - Chi tiết một chỉ số

struct SKXuHuongChiTiet: View {
    let x: SKXuHuong
    @State private var chon: SKDiem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SKThe {
                    VStack(alignment: .leading, spacing: 10) {
                        dauThe
                        SKBieuDo(x: x, nho: false, chon: $chon)
                            .frame(height: 240)
                        Text("Chạm vào biểu đồ để xem từng lần đo. Dải xanh nhạt là khoảng bình thường.")
                            .font(SK.font(.caption2))
                            .foregroundStyle(SK.chuPhu)
                    }
                }
                SKTieuDeMuc(chu: "Các lần đo (\(x.diem.count))", icon: "list.bullet")
                SKThe(dem: 4) {
                    VStack(spacing: 0) {
                        ForEach(Array(x.diem.reversed().enumerated()), id: \.offset) { i, d in
                            if i > 0 { Divider().padding(.horizontal, 12) }
                            NavigationLink {
                                SKLanKhamChiTiet(lanKhamId: d.lanKhamId)
                            } label: {
                                SKDongDiem(d: d, donVi: x.donVi)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                SKMienTru()
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(SK.nen)
        .navigationTitle(x.tenNgan)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var dauThe: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(x.tenChiSo).font(SK.font(.headline, .bold)).foregroundStyle(SK.chu)
            HStack(spacing: 6) {
                SKVien(chu: x.xuHuongTen, icon: SK.iconXuHuong(x.xuHuong), mau: SK.mauXuHuong(x.xuHuong))
                SKHuyHieu(mucDo: x.mucDoMoiNhat, chu: "Gần nhất: " + SK.tenMucDo(x.mucDoMoiNhat).lowercased())
            }
            if let k = SKSo.khoang(x.thamChieuThap, x.thamChieuCao) {
                Text("Khoảng bình thường thường dùng: \(k) \(x.donVi ?? "")")
                    .font(SK.font(.caption))
                    .foregroundStyle(SK.chuPhu)
            }
        }
    }
}

private struct SKDongDiem: View {
    let d: SKDiem
    let donVi: String?

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(SK.mau(d.mucDo)).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(SKNgay.chuNgay(d.ngay)).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                if let nb = d.ngayBenh {
                    Text("Ngày \(nb) của bệnh").font(SK.font(.caption)).foregroundStyle(SK.sanHo)
                }
            }
            Spacer()
            Text(SKSo.chu(d.giaTri)).font(SK.font(.headline, .bold)).foregroundStyle(d.mucDo >= 2 ? SK.mau(d.mucDo) : SK.chu)
            if let donVi { Text(donVi).font(SK.font(.caption)).foregroundStyle(SK.chuPhu) }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(SK.vien)
        }
        .padding(12)
        .contentShape(Rectangle())
    }
}
