import SwiftUI

/// Tab Tổng quan: tình hình người đang xem — đánh giá chung, cảnh báo, chỉ số đáng chú ý, câu hỏi cho bác sĩ, lịch sắp tới.
struct SKTongQuanView: View {
    @EnvironmentObject private var store: SKStore
    @StateObject private var luong = SKLuongQuet()
    @State private var ghiNhatKy = false
    @State private var themNguoi = false
    let chuyenTab: (SKTab) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SKDauTrang(tieuDe: "Sổ sức khoẻ")
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        noiDung
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
                .refreshable { await store.taiDau() }
            }
            .background(SK.nen)
            .toolbar(.hidden, for: .navigationBar)
            .skLuongQuet(luong)
            .sheet(isPresented: $ghiNhatKy) {
                if let id = store.chonId {
                    SKNhatKyForm(nhatKy: SKNhatKyForm.moi(thanhVienId: id))
                        .environmentObject(store)
                }
            }
            .sheet(isPresented: $themNguoi) {
                SKThanhVienForm(tv: nil)
                    .environmentObject(store)
            }
        }
    }

    @ViewBuilder
    private var noiDung: some View {
        if store.daTaiLanDau && store.thanhViens.isEmpty {
            if let loi = store.loi {
                SKLoiView(loi: loi) { Task { await store.taiDau() } }
            } else {
                SKChaoMung(them: { themNguoi = true })
            }
        } else if let tt = store.tomTat, let nguoi = store.dangChon {
            SKTheTongQuan(tt: tt, nguoi: nguoi, mau: store.mau(nguoi))
            SKHanhDongNhanh(quet: { luong.batDau() }, nhatKy: { ghiNhatKy = true }, xuHuong: { chuyenTab(.xuHuong) })
            if !tt.canhBao.isEmpty {
                SKMucCanhBao(ds: tt.canhBao)
            }
            if let tu = store.tuThuoc, !tu.canhBao.isEmpty {
                SKMucCanhBaoThuoc(ds: tu.canhBao, mo: { chuyenTab(.theoDoi) })
            }
            if !tt.dong.isEmpty {
                SKMucChiSo(ds: tt.dong, mo: { chuyenTab(.xuHuong) })
            }
            SKMucSapToi(ds: store.nhacHen.filter { $0.thanhVienId == store.chonId && $0.loai != "thuoc" })
            if !tt.cauHoiBacSi.isEmpty {
                SKMucCauHoi(ds: tt.cauHoiBacSi)
            }
            SKMienTru()
        } else if let loi = store.loi {
            SKLoiView(loi: loi) { Task { await store.taiDau() } }
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
        }
    }
}

private struct SKChaoMung: View {
    let them: () -> Void

    var body: some View {
        SKThe {
            VStack(alignment: .leading, spacing: 12) {
                Text("Chào mừng đến Sổ sức khoẻ 👋").font(SK.font(.title3, .bold)).foregroundStyle(SK.chu)
                Text("Lưu kết quả khám, xét nghiệm của cả nhà ở một chỗ. Chụp phiếu là AI đọc giúp, app so với lần trước, vẽ biểu đồ và nhắc lịch tái khám, uống thuốc.")
                    .font(SK.font(.subheadline))
                    .foregroundStyle(SK.chuPhu)
                Button(action: them) {
                    Label("Thêm thành viên đầu tiên", systemImage: "person.badge.plus")
                }
                .buttonStyle(SKNutChinh())
            }
        }
    }
}

/// Thẻ lớn đầu trang: tình hình chung.
private struct SKTheTongQuan: View {
    let tt: SKTomTat
    let nguoi: SKThanhVien
    let mau: Color

    private var moTaNguoi: String {
        var ds: [String] = []
        if let t = nguoi.tuoi { ds.append("\(t) tuổi") }
        if let g = nguoi.gioiTinh { ds.append(g) }
        if let n = nguoi.nhomMau, !n.isEmpty { ds.append("Nhóm máu \(n)") }
        return ds.joined(separator: " · ")
    }

    var body: some View {
        SKThe {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    SKAvatar(ten: nguoi.tenHienThi, mau: mau, co: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nguoi.hoTen).font(SK.font(.headline, .bold)).foregroundStyle(SK.chu)
                        if !moTaNguoi.isEmpty {
                            Text(moTaNguoi).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                        }
                    }
                    Spacer()
                }
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: SK.iconMucDo(tt.mucDoTongQuan))
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(SK.mau(tt.mucDoTongQuan))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tt.tongQuan).font(SK.font(.title3, .bold)).foregroundStyle(SK.mau(tt.mucDoTongQuan))
                        Text(phuDe).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                    }
                    Spacer()
                    if let nb = tt.ngayBenh {
                        VStack(spacing: 0) {
                            Text("Ngày").font(SK.font(.caption2)).foregroundStyle(SK.chuPhu)
                            Text("\(nb)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(SK.sanHo)
                            Text("của bệnh").font(SK.font(.caption2)).foregroundStyle(SK.chuPhu)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SK.sanHo.opacity(0.1)))
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SK.mau(tt.mucDoTongQuan).opacity(0.08)))
                if let diUng = nguoi.diUng?.skNil {
                    Label("Dị ứng: \(diUng)", systemImage: "allergens")
                        .font(SK.font(.footnote, .semibold))
                        .foregroundStyle(SK.do_)
                }
                if let benh = nguoi.benhNen?.skNil {
                    Label("Bệnh nền: \(benh)", systemImage: "cross.case")
                        .font(SK.font(.footnote))
                        .foregroundStyle(SK.chu)
                }
            }
        }
    }

    private var phuDe: String {
        if let d = tt.lanKhamMoiNhat {
            return "Theo xét nghiệm gần nhất · khám \(SKNgay.chuNgay(d))" + (tt.nghiSotXuatHuyet ? " · đang theo dõi sốt xuất huyết" : "")
        }
        return "Thêm lần khám đầu tiên để app bắt đầu theo dõi"
    }
}

private struct SKHanhDongNhanh: View {
    let quet: () -> Void
    let nhatKy: () -> Void
    let xuHuong: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            nut("doc.viewfinder", "Quét phiếu", SK.chinh, quet)
            nut("thermometer.medium", "Ghi nhật ký", SK.sanHo, nhatKy)
            nut("chart.xyaxis.line", "Xu hướng", Color(red: 0.384, green: 0.443, blue: 0.890), xuHuong)
        }
    }

    private func nut(_ icon: String, _ chu: String, _ mau: Color, _ hanhDong: @escaping () -> Void) -> some View {
        Button(action: hanhDong) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(mau)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(mau.opacity(0.12)))
                Text(chu).font(SK.font(.caption, .semibold)).foregroundStyle(SK.chu)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SK.the))
            .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }
}

/// Danh sách cảnh báo (sốt xuất huyết, chỉ số bất thường, nhật ký có dấu hiệu nguy hiểm).
struct SKMucCanhBao: View {
    let ds: [SKCanhBao]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SKTieuDeMuc(chu: "Cần chú ý", icon: "exclamationmark.triangle.fill", mau: SK.do_)
            ForEach(ds, id: \.self) { c in
                SKDongCanhBao(mucDo: c.mucDo, tieuDe: c.tieuDe, noiDung: c.noiDung)
            }
            if ds.contains(where: { $0.mucDo >= 4 }) {
                Link(destination: URL(string: "tel://115")!) {
                    Label("Gọi cấp cứu 115", systemImage: "phone.fill")
                }
                .buttonStyle(SKNutChinh(mau: SK.do_))
            }
        }
    }
}

struct SKDongCanhBao: View {
    let mucDo: Int
    let tieuDe: String
    let noiDung: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(SK.mau(mucDo)).frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(tieuDe).font(SK.font(.subheadline, .bold)).foregroundStyle(SK.chu)
                Text(noiDung).font(SK.font(.footnote)).foregroundStyle(SK.chuPhu).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SK.mau(mucDo).opacity(0.08)))
    }
}

private struct SKMucCanhBaoThuoc: View {
    let ds: [SKCanhBaoThuoc]
    let mo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SKTieuDeMuc(chu: "Tủ thuốc", icon: "pills.fill", mau: SK.cam)
                Button("Xem", action: mo).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chinh)
            }
            ForEach(ds, id: \.self) { c in
                SKDongCanhBao(mucDo: c.mucDo, tieuDe: c.tieuDe, noiDung: c.noiDung)
            }
        }
    }
}

private struct SKMucChiSo: View {
    let ds: [SKDongTomTat]
    let mo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SKTieuDeMuc(chu: "Chỉ số đáng chú ý", icon: "waveform.path.ecg")
                Button("Biểu đồ", action: mo).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chinh)
            }
            SKThe(dem: 4) {
                VStack(spacing: 0) {
                    ForEach(Array(ds.enumerated()), id: \.offset) { i, d in
                        if i > 0 { Divider().padding(.leading, 40) }
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: SK.iconXuHuong(d.xuHuong))
                                .font(.system(size: 18))
                                .foregroundStyle(SK.mauXuHuong(d.xuHuong))
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(d.tenChiSo).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                                    Spacer()
                                    SKHuyHieu(mucDo: d.mucDo)
                                }
                                Text(d.noiDung).font(SK.font(.footnote)).foregroundStyle(SK.chuPhu)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                    }
                }
            }
        }
    }
}

private struct SKMucSapToi: View {
    let ds: [SKNhacHen]

    var body: some View {
        if !ds.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SKTieuDeMuc(chu: "Sắp tới", icon: "calendar")
                ForEach(ds.prefix(4)) { n in
                    SKThe(dem: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: n.loai == "tiem" ? "syringe.fill" : "stethoscope")
                                .font(.system(size: 18))
                                .foregroundStyle(SK.chinh)
                                .frame(width: 38, height: 38)
                                .background(Circle().fill(SK.nhat))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(n.tieuDe).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                                Text(SKNgay.chuGan(n.thoiGian) + (n.loai == "tai-kham" ? " · \(SKNgay.chuGio(n.thoiGian))" : ""))
                                    .font(SK.font(.footnote)).foregroundStyle(SK.chuPhu)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }
}

private struct SKMucCauHoi: View {
    let ds: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SKTieuDeMuc(chu: "Nên hỏi bác sĩ", icon: "bubble.left.and.bubble.right.fill")
            SKThe {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(ds, id: \.self) { c in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "questionmark.circle.fill").foregroundStyle(SK.chinh).font(.system(size: 15))
                            Text(c).font(SK.font(.subheadline)).foregroundStyle(SK.chu).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// Lời nhắc cố định cuối trang: app không chẩn đoán.
struct SKMienTru: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle").foregroundStyle(SK.chuPhu)
            Text("Sổ sức khoẻ chỉ giúp lưu trữ và so sánh kết quả, KHÔNG thay bác sĩ. Đánh giá dựa trên khoảng tham chiếu in trên phiếu (hoặc khoảng thường dùng cho người lớn khi phiếu không ghi). Có dấu hiệu nặng: đến cơ sở y tế ngay.")
                .font(SK.font(.caption))
                .foregroundStyle(SK.chuPhu)
        }
        .padding(.top, 6)
    }
}
