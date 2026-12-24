import SwiftUI
import UIKit

/// Dữ liệu chụp lại lúc bấm "Tạo báo cáo" (không đọc store trong lúc vẽ PDF).
struct SKDuLieuBaoCao {
    let tv: SKThanhVien
    let tomTat: SKTomTat?
    let xuHuong: [SKXuHuong]
    let thuoc: [SKThuoc]
    let canhBaoThuoc: [SKCanhBaoThuoc]
    let nhatKy: [SKNhatKy]
    let tiemChung: [SKMuiTiem]
}

/// Báo cáo PDF khổ A4 cho bác sĩ: vẽ trang SwiftUI bằng ImageRenderer rồi cắt thành các trang A4.
enum SKBaoCaoPdf {
    static let rong: CGFloat = 595
    static let cao: CGFloat = 842

    @MainActor
    static func tao(_ du: SKDuLieuBaoCao) -> URL? {
        let ve = ImageRenderer(content: SKTrangBaoCao(du: du).frame(width: rong))
        ve.proposedSize = ProposedViewSize(width: rong, height: nil)
        let ten = du.tv.tenHienThi.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "D")
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let ngay = SKNgay.chuNgay(Date()).replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SoSucKhoe-\(ten.isEmpty ? "bao-cao" : ten)-\(ngay).pdf")
        var ok = false
        ve.render { co, veVao in
            var khung = CGRect(x: 0, y: 0, width: rong, height: cao)
            guard let pdf = CGContext(url as CFURL, mediaBox: &khung, nil) else { return }
            let soTrang = max(1, Int(ceil(co.height / cao)))
            for i in 0..<soTrang {
                pdf.beginPDFPage(nil)
                pdf.saveGState()
                // Gốc toạ độ PDF ở góc dưới — dời để phần thứ i của trang dài nằm vào khổ A4 này.
                pdf.translateBy(x: 0, y: cao - co.height + CGFloat(i) * cao)
                veVao(pdf)
                pdf.restoreGState()
                pdf.endPDFPage()
            }
            pdf.closePDF()
            ok = true
        }
        return ok ? url : nil
    }
}

/// Xem trước PDF + chia sẻ/in.
struct SKXemBaoCao: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL

    var body: some View {
        NavigationStack {
            Group {
                if let du = try? Data(contentsOf: url) {
                    SKPdfView(du: du)
                } else {
                    Text("Không mở được báo cáo.")
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Báo cáo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: url) {
                        Label("Chia sẻ / In", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .tint(SK.chinh)
    }
}

// MARK: - Nội dung trang

private struct SKTrangBaoCao: View {
    let du: SKDuLieuBaoCao

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SKBCDau(tv: du.tv)
            if let tt = du.tomTat {
                SKBCDanhGia(tt: tt)
            }
            if !du.xuHuong.isEmpty {
                SKBCBangChiSo(ds: Array(du.xuHuong.prefix(28)))
            }
            if !du.thuoc.isEmpty {
                SKBCThuoc(ds: du.thuoc, canhBao: du.canhBaoThuoc)
            }
            let nk = SKBCNhatKy.ganDay(du.nhatKy)
            if !nk.isEmpty {
                SKBCNhatKy(ds: nk)
            }
            if !du.tiemChung.isEmpty {
                SKBCTiem(ds: Array(du.tiemChung.sorted { $0.ngayTiem > $1.ngayTiem }.prefix(6)))
            }
            if let ch = du.tomTat?.cauHoiBacSi, !ch.isEmpty {
                SKBCMuc(tieuDe: "Câu hỏi muốn hỏi bác sĩ") {
                    ForEach(Array(ch.enumerated()), id: \.offset) { i, c in
                        Text("\(i + 1). \(c)").font(.system(size: 10)).foregroundStyle(Color.black)
                    }
                }
            }
            Divider()
            Text("Lập ngày \(SKNgay.chuNgay(Date())) từ ứng dụng Sổ sức khoẻ gia đình. Số liệu chép từ phiếu xét nghiệm; đánh giá chỉ để tham khảo, không thay chẩn đoán của bác sĩ.")
                .font(.system(size: 8))
                .foregroundStyle(Color.gray)
        }
        .padding(32)
        .frame(width: SKBaoCaoPdf.rong, alignment: .leading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

private struct SKBCMuc<NoiDung: View>: View {
    let tieuDe: String
    @ViewBuilder var noiDung: NoiDung

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tieuDe.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(SK.dam)
                .padding(.bottom, 1)
            noiDung
        }
    }
}

private struct SKBCDau: View {
    let tv: SKThanhVien

    private var thongTin: String {
        var ds: [String] = []
        if let n = tv.namSinh { ds.append("Sinh năm \(n)" + (tv.tuoi.map { " (\($0) tuổi)" } ?? "")) }
        if let g = tv.gioiTinh { ds.append(g) }
        if let m = tv.nhomMau?.skNil { ds.append("Nhóm máu \(m)") }
        if let c = tv.chieuCaoCm { ds.append("\(SKSo.chu(c)) cm") }
        if let k = tv.canNangKg { ds.append("\(SKSo.chu(k)) kg") }
        return ds.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("SỔ SỨC KHOẺ GIA ĐÌNH · BÁO CÁO TÓM TẮT").font(.system(size: 9, weight: .bold)).foregroundStyle(SK.chinh)
            Text(tv.hoTen).font(.system(size: 22, weight: .bold)).foregroundStyle(Color.black)
            if !thongTin.isEmpty {
                Text(thongTin).font(.system(size: 10)).foregroundStyle(Color.black.opacity(0.75))
            }
            if let d = tv.diUng?.skNil {
                Text("DỊ ỨNG: \(d)").font(.system(size: 10, weight: .bold)).foregroundStyle(SK.do_)
            }
            if let b = tv.benhNen?.skNil {
                Text("Bệnh nền: \(b)").font(.system(size: 10)).foregroundStyle(Color.black)
            }
        }
    }
}

private struct SKBCDanhGia: View {
    let tt: SKTomTat

    var body: some View {
        SKBCMuc(tieuDe: "Đánh giá chung") {
            Text(tt.tongQuan + (tt.ngayBenh.map { " · ngày \($0) của bệnh" } ?? ""))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SK.mau(tt.mucDoTongQuan))
            if let lk = tt.lanKhamMoiNhat {
                Text("Theo xét nghiệm gần nhất ngày \(SKNgay.chuNgay(lk))").font(.system(size: 9)).foregroundStyle(Color.gray)
            }
            ForEach(tt.canhBao, id: \.self) { c in
                Text("• \(c.tieuDe): \(c.noiDung)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(c.mucDo >= 3 ? SK.do_ : Color.black)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SKBCBangChiSo: View {
    let ds: [SKXuHuong]

    var body: some View {
        SKBCMuc(tieuDe: "Chỉ số xét nghiệm (gần nhất → lần trước)") {
            VStack(spacing: 0) {
                dong(["Chỉ số", "Gần nhất", "Lần trước", "Bình thường", "Đánh giá", "Xu hướng"], dau: true, mau: Color.black)
                ForEach(ds) { x in
                    dong(cot(x), dau: false, mau: x.mucDoMoiNhat >= 3 ? SK.do_ : Color.black)
                }
            }
            .overlay(Rectangle().stroke(Color.gray.opacity(0.4), lineWidth: 0.5))
        }
    }

    // Tổng 495 + 6 cột × 6 đệm = 531 = khổ A4 (595) trừ lề 2 × 32.
    private static let rongCot: [CGFloat] = [140, 70, 62, 66, 64, 93]

    private func cot(_ x: SKXuHuong) -> [String] {
        let dv = x.donVi.map { " \($0)" } ?? ""
        let cuoi = x.diem.last
        let truoc = x.diem.count >= 2 ? x.diem[x.diem.count - 2] : nil
        return [
            x.tenChiSo,
            cuoi.map { "\(SKSo.chu($0.giaTri))\(dv)\n\(SKNgay.chuNgayNgan($0.ngay))" } ?? "",
            truoc.map { "\(SKSo.chu($0.giaTri))\n\(SKNgay.chuNgayNgan($0.ngay))" } ?? "—",
            SKSo.khoang(x.thamChieuThap, x.thamChieuCao) ?? "—",
            SK.tenMucDo(x.mucDoMoiNhat),
            x.xuHuongTen,
        ]
    }

    private func dong(_ o: [String], dau: Bool, mau: Color) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(o.enumerated()), id: \.offset) { i, chu in
                Text(chu)
                    .font(.system(size: dau ? 8.5 : 9, weight: dau || i == 0 ? .semibold : .regular))
                    .foregroundStyle(i == 0 || dau ? Color.black : mau)
                    .frame(width: Self.rongCot[min(i, Self.rongCot.count - 1)], alignment: .leading)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 3)
            }
            Spacer(minLength: 0)
        }
        .background(dau ? SK.nhat : Color.white)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.25)).frame(height: 0.5) }
    }
}

private struct SKBCThuoc: View {
    let ds: [SKThuoc]
    let canhBao: [SKCanhBaoThuoc]

    var body: some View {
        SKBCMuc(tieuDe: "Thuốc đang dùng") {
            ForEach(ds) { t in
                Text(dongThuoc(t)).font(.system(size: 10)).foregroundStyle(Color.black).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(canhBao, id: \.self) { c in
                Text("⚠︎ \(c.tieuDe): \(c.noiDung)").font(.system(size: 9)).foregroundStyle(SK.do_).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dongThuoc(_ t: SKThuoc) -> String {
        var s = "• \(t.tenThuoc)"
        if let h = t.hamLuong?.skNil { s += " \(h)" }
        if let hc = t.hoatChat?.skNil { s += " (\(hc))" }
        if let l = t.lieuDung?.skNil { s += " — \(l)" }
        if !t.gioUong.isEmpty { s += " — \(t.gioUong.joined(separator: ", "))" }
        s += " — từ \(SKNgay.chuNgay(t.ngayBatDau))"
        return s
    }
}

private struct SKBCNhatKy: View {
    let ds: [SKNhatKy]

    /// Nhật ký 3 ngày gần nhất, tối đa 12 dòng.
    static func ganDay(_ ds: [SKNhatKy]) -> [SKNhatKy] {
        let moc = Date().addingTimeInterval(-3 * 86_400)
        return Array(ds.filter { (SKNgay.doc($0.thoiGian) ?? .distantPast) >= moc }.sorted { $0.thoiGian > $1.thoiGian }.prefix(12))
    }

    var body: some View {
        SKBCMuc(tieuDe: "Nhật ký 3 ngày gần nhất") {
            ForEach(ds) { n in
                Text(dong(n)).font(.system(size: 9.5)).foregroundStyle((n.mucDo ?? 0) >= 3 ? SK.do_ : Color.black)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dong(_ n: SKNhatKy) -> String {
        var ds: [String] = []
        if let t = n.nhietDo { ds.append("\(SKSo.chu(t))°C") }
        if let s = n.spO2 { ds.append("SpO2 \(s)%") }
        if let a = n.huyetApTamThu, let b = n.huyetApTamTruong { ds.append("HA \(a)/\(b)") }
        if let m = n.nhipTim { ds.append("mạch \(m)") }
        if n.nuocTieu == "it" { ds.append("tiểu ít") }
        if n.luDu { ds.append("li bì/vật vã") }
        if n.khoTho { ds.append("khó thở") }
        if n.xuatHuyet { ds.append("chảy máu") }
        if n.dauBung { ds.append("đau bụng") }
        if n.nonNhieu { ds.append("nôn nhiều") }
        if n.phuTayChan { ds.append("phù") }
        if n.phatBan { ds.append("phát ban") }
        if let k = n.trieuChungKhac?.skNil { ds.append(k) }
        return "\(SKNgay.chuNgayNgan(n.thoiGian)) \(SKNgay.chuGio(n.thoiGian)): " + ds.joined(separator: ", ")
    }
}

private struct SKBCTiem: View {
    let ds: [SKMuiTiem]

    var body: some View {
        SKBCMuc(tieuDe: "Tiêm chủng gần đây") {
            ForEach(ds) { m in
                Text("• \(SKNgay.chuNgay(m.ngayTiem)): \(m.tenVacXin)" + (m.muiThu.map { " (mũi \($0))" } ?? ""))
                    .font(.system(size: 9.5))
                    .foregroundStyle(Color.black)
            }
        }
    }
}
