import SwiftUI
import Charts

/// Tab Theo dõi: nhật ký hằng ngày (nhiệt độ, triệu chứng), tủ thuốc, tiêm chủng.
struct SKTheoDoiView: View {
    @EnvironmentObject private var store: SKStore
    @State private var muc = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SKDauTrang(tieuDe: "Theo dõi")
                Picker("Mục", selection: $muc) {
                    Text("Nhật ký").tag(0)
                    Text("Tủ thuốc").tag(1)
                    Text("Tiêm chủng").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if store.dangChon == nil {
                            SKTrong(icon: "person.2", tieuDe: "Chưa có thành viên", moTa: "Thêm người trong nhà ở đầu trang trước.")
                        } else {
                            switch muc {
                            case 0: SKMucNhatKy()
                            case 1: SKMucTuThuoc()
                            default: SKMucTiemChung()
                            }
                        }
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
}

// MARK: - Nhật ký

struct SKMucNhatKy: View {
    @EnvironmentObject private var store: SKStore
    @State private var sua: SKNhatKy?

    private var ds: [SKNhatKy] { store.nhatKy.sorted { $0.thoiGian > $1.thoiGian } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if let id = store.chonId { sua = SKNhatKyForm.moi(thanhVienId: id) }
            } label: {
                Label("Ghi nhật ký (nhiệt độ, triệu chứng)", systemImage: "square.and.pencil")
            }
            .buttonStyle(SKNutChinh(mau: SK.sanHo))
            SKBieuDoNhiet(ds: ds)
            if ds.isEmpty {
                SKTrong(icon: "thermometer.medium", tieuDe: "Chưa có nhật ký",
                        moTa: "Khi ốm, ghi nhiệt độ và triệu chứng vài lần mỗi ngày — app nhận ra dấu hiệu cảnh báo (nhất là sốt xuất huyết) và nhắc đi khám.")
            }
            ForEach(ds) { nk in
                SKTheNhatKy(nk: nk)
                    .onTapGesture { sua = nk }
            }
        }
        .sheet(item: $sua) { nk in
            SKNhatKyForm(nhatKy: nk)
                .environmentObject(store)
        }
    }
}

/// Biểu đồ nhiệt độ 14 ngày gần nhất (chỉ hiện khi có từ 2 lần đo).
private struct SKBieuDoNhiet: View {
    let ds: [SKNhatKy]

    private struct Diem: Identifiable {
        let id: String
        let luc: Date
        let t: Double
    }

    private var diem: [Diem] {
        let moc = Date().addingTimeInterval(-14 * 86_400)
        return ds.compactMap { n in
            guard let t = n.nhietDo, let luc = SKNgay.doc(n.thoiGian), luc >= moc else { return nil }
            return Diem(id: n.id ?? UUID().uuidString, luc: luc, t: t)
        }
    }

    var body: some View {
        let d = diem
        if d.count >= 2 {
            SKThe(dem: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Nhiệt độ 14 ngày").font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                    bieuDo(d)
                        .frame(height: 150)
                }
            }
        }
    }

    private func bieuDo(_ d: [Diem]) -> some View {
        let thap = min(36.0, (d.map(\.t).min() ?? 36) - 0.5)
        let cao = max(40.0, (d.map(\.t).max() ?? 40) + 0.5)
        return Chart {
            RuleMark(y: .value("Sốt", 38.0))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(SK.cam.opacity(0.6))
            ForEach(d) { x in
                LineMark(x: .value("Lúc", x.luc), y: .value("°C", x.t))
                    .foregroundStyle(SK.sanHo)
                PointMark(x: .value("Lúc", x.luc), y: .value("°C", x.t))
                    .foregroundStyle(SKBieuDoNhiet.mauNhiet(x.t))
                    .symbolSize(36)
            }
        }
        .chartYScale(domain: thap...cao)
    }

    static func mauNhiet(_ t: Double) -> Color {
        if t >= 39 { return SK.do_ }
        if t >= 38 { return SK.cam }
        if t >= 37.5 { return SK.vang }
        return SK.chinh
    }
}

private struct SKTheNhatKy: View {
    let nk: SKNhatKy

    private var chiSo: [String] {
        var ds: [String] = []
        if let t = nk.nhietDo { ds.append("🌡 \(SKSo.chu(t))°C") }
        if let s = nk.spO2 { ds.append("SpO2 \(s)%") }
        if let a = nk.huyetApTamThu, let b = nk.huyetApTamTruong { ds.append("HA \(a)/\(b)") }
        if let m = nk.nhipTim { ds.append("Mạch \(m)") }
        if let c = nk.canNangKg { ds.append("\(SKSo.chu(c)) kg") }
        switch nk.nuocTieu {
        case "it": ds.append("Tiểu ít")
        case "nhieu": ds.append("Tiểu nhiều")
        case "binh-thuong": ds.append("Tiểu bình thường")
        default: break
        }
        return ds
    }

    private var dauHieu: [String] {
        var ds: [String] = []
        if nk.luDu { ds.append("Li bì / vật vã") }
        if nk.khoTho { ds.append("Khó thở") }
        if nk.xuatHuyet { ds.append("Chảy máu") }
        if nk.dauBung { ds.append("Đau bụng") }
        if nk.nonNhieu { ds.append("Nôn nhiều") }
        if nk.phuTayChan { ds.append("Phù") }
        if nk.phatBan { ds.append("Phát ban") }
        return ds
    }

    var body: some View {
        SKThe(dem: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(SKNgay.chuGan(nk.thoiGian) + " · " + SKNgay.chuGio(nk.thoiGian))
                        .font(SK.font(.subheadline, .semibold))
                        .foregroundStyle(SK.chu)
                    Spacer()
                    if let md = nk.mucDo, md > 0 { SKHuyHieu(mucDo: md) }
                }
                if !chiSo.isEmpty || !dauHieu.isEmpty {
                    SKDongChay {
                        ForEach(chiSo, id: \.self) { SKVien(chu: $0) }
                        ForEach(dauHieu, id: \.self) { SKVien(chu: $0, icon: "exclamationmark", mau: SK.do_) }
                    }
                }
                ForEach(nk.canhBao ?? [], id: \.self) { c in
                    Label(c, systemImage: "exclamationmark.triangle.fill")
                        .font(SK.font(.caption, .semibold))
                        .foregroundStyle(SK.mau(max(nk.mucDo ?? 3, 3)))
                }
                if let k = nk.trieuChungKhac?.skNil {
                    Text(k).font(SK.font(.footnote)).foregroundStyle(SK.chu)
                }
                if let g = nk.ghiChu?.skNil {
                    Text(g).font(SK.font(.footnote)).foregroundStyle(SK.chuPhu)
                }
            }
        }
    }
}

/// Form ghi/sửa một lần nhật ký.
struct SKNhatKyForm: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var n: SKNhatKy
    @State private var thoiGian: Date
    @State private var nhietDo: String
    @State private var canNang: String
    @State private var nhipTim: String
    @State private var tamThu: String
    @State private var tamTruong: String
    @State private var spO2: String
    @State private var dangLuu = false
    @State private var loi: String?
    @State private var canhBao: [String] = []
    @State private var hoiXoa = false

    static func moi(thanhVienId: String) -> SKNhatKy {
        SKNhatKy(id: nil, thanhVienId: thanhVienId, thoiGian: SKNgay.viet(Date()), nhietDo: nil, canNangKg: nil, nhipTim: nil,
                 huyetApTamThu: nil, huyetApTamTruong: nil, spO2: nil, nuocTieu: nil, phatBan: false, phuTayChan: false,
                 xuatHuyet: false, dauBung: false, nonNhieu: false, luDu: false, khoTho: false, trieuChungKhac: nil,
                 ghiChu: nil, mucDo: nil, canhBao: nil)
    }

    init(nhatKy: SKNhatKy) {
        _n = State(initialValue: nhatKy)
        _thoiGian = State(initialValue: SKNgay.doc(nhatKy.thoiGian) ?? Date())
        _nhietDo = State(initialValue: nhatKy.nhietDo.map { SKSo.chuDayDu($0) } ?? "")
        _canNang = State(initialValue: nhatKy.canNangKg.map { SKSo.chuDayDu($0) } ?? "")
        _nhipTim = State(initialValue: nhatKy.nhipTim.map { String($0) } ?? "")
        _tamThu = State(initialValue: nhatKy.huyetApTamThu.map { String($0) } ?? "")
        _tamTruong = State(initialValue: nhatKy.huyetApTamTruong.map { String($0) } ?? "")
        _spO2 = State(initialValue: nhatKy.spO2.map { String($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Thời gian", selection: $thoiGian, in: ...Date().addingTimeInterval(300))
                }
                mucChiSo
                mucDauHieu
                Section("Ghi thêm") {
                    TextField("Triệu chứng khác (ho, đau đầu, đau mỏi…)", text: $n.trieuChungKhac.skChu, axis: .vertical)
                    TextField("Ghi chú (đã uống thuốc gì…)", text: $n.ghiChu.skChu, axis: .vertical)
                }
                if n.id != nil {
                    Section {
                        Button("Xoá lần ghi này", role: .destructive) { hoiXoa = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SK.nen)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(n.id == nil ? "Ghi nhật ký" : "Sửa nhật ký")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { thanhCongCu }
            .alert("Chưa lưu được", isPresented: Binding(get: { loi != nil }, set: { if !$0 { loi = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loi ?? "")
            }
            .alert("Có dấu hiệu cần chú ý", isPresented: Binding(get: { !canhBao.isEmpty }, set: { if !$0 { canhBao = [] } })) {
                Button("Gọi cấp cứu 115") {
                    if let u = URL(string: "tel://115") { openURL(u) }
                    dismiss()
                }
                Button("Đã hiểu", role: .cancel) { dismiss() }
            } message: {
                Text(canhBao.joined(separator: "\n") + "\n\nNên đưa đi khám ngay, đừng chờ.")
            }
            .confirmationDialog("Xoá lần ghi này?", isPresented: $hoiXoa, titleVisibility: .visible) {
                Button("Xoá", role: .destructive) { Task { await xoa() } }
                Button("Huỷ", role: .cancel) {}
            }
        }
        .tint(SK.chinh)
        .interactiveDismissDisabled(dangLuu)
    }

    @ToolbarContentBuilder
    private var thanhCongCu: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Huỷ") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            if dangLuu {
                ProgressView()
            } else {
                Button("Lưu") { Task { await luu() } }.font(SK.font(.body, .bold))
            }
        }
    }

    private var mucChiSo: some View {
        Section("Chỉ số đo được") {
            SKONhapSo(nhan: "Nhiệt độ", chu: $nhietDo, donVi: "°C", goiY: "37,0")
            SKONhapSo(nhan: "SpO2", chu: $spO2, donVi: "%", banPhim: .numberPad, goiY: "98")
            SKONhapSo(nhan: "Huyết áp tâm thu", chu: $tamThu, donVi: "mmHg", banPhim: .numberPad, goiY: "120")
            SKONhapSo(nhan: "Huyết áp tâm trương", chu: $tamTruong, donVi: "mmHg", banPhim: .numberPad, goiY: "80")
            SKONhapSo(nhan: "Nhịp tim", chu: $nhipTim, donVi: "l/ph", banPhim: .numberPad, goiY: "80")
            SKONhapSo(nhan: "Cân nặng", chu: $canNang, donVi: "kg", goiY: "")
            Picker("Nước tiểu", selection: $n.nuocTieu.skChu) {
                Text("Không ghi").tag("")
                Text("Ít").tag("it")
                Text("Bình thường").tag("binh-thuong")
                Text("Nhiều").tag("nhieu")
            }
        }
    }

    private var mucDauHieu: some View {
        Section {
            Toggle("Li bì, mệt lả hoặc vật vã", isOn: $n.luDu)
            Toggle("Khó thở, thở nhanh", isOn: $n.khoTho)
            Toggle("Chảy máu (chân răng, mũi, chấm đỏ dưới da)", isOn: $n.xuatHuyet)
            Toggle("Đau bụng nhiều", isOn: $n.dauBung)
            Toggle("Nôn nhiều", isOn: $n.nonNhieu)
            Toggle("Phù tay chân", isOn: $n.phuTayChan)
            Toggle("Phát ban", isOn: $n.phatBan)
        } header: {
            Text("Dấu hiệu")
        } footer: {
            Text("Li bì/vật vã, khó thở, chảy máu, đau bụng nhiều, nôn nhiều, tiểu ít là dấu hiệu cảnh báo — có một trong số đó nên đi khám ngay.")
        }
        .tint(SK.do_)
    }

    private func so(_ chu: String, _ ten: String) throws -> Double? {
        guard chu.skNil != nil else { return nil }
        guard let v = SKSo.doc(chu) else { throw SKLoi(thongBao: "\(ten) không đúng định dạng số.") }
        return v
    }

    private func nguyen(_ chu: String, _ ten: String) throws -> Int? {
        guard chu.skNil != nil else { return nil }
        guard let v = SKSo.docNguyen(chu) else { throw SKLoi(thongBao: "\(ten) phải là số nguyên.") }
        return v
    }

    private func luu() async {
        var gui = n
        do {
            gui.nhietDo = try so(nhietDo, "Nhiệt độ")
            gui.canNangKg = try so(canNang, "Cân nặng")
            gui.nhipTim = try nguyen(nhipTim, "Nhịp tim")
            gui.huyetApTamThu = try nguyen(tamThu, "Huyết áp tâm thu")
            gui.huyetApTamTruong = try nguyen(tamTruong, "Huyết áp tâm trương")
            gui.spO2 = try nguyen(spO2, "SpO2")
        } catch let e as SKLoi {
            loi = e.thongBao
            return
        } catch {
            return
        }
        gui.thoiGian = SKNgay.viet(thoiGian)
        gui.mucDo = nil
        gui.canhBao = nil
        dangLuu = true
        let kq = await store.api.luuNhatKy(gui)
        switch kq {
        case .success(let daLuu):
            await store.sauKhiSua()
            dangLuu = false
            let cb = daLuu.canhBao ?? []
            if (daLuu.mucDo ?? 0) >= 4 && !cb.isEmpty {
                canhBao = cb
            } else {
                dismiss()
            }
        case .failure(let e):
            dangLuu = false
            loi = e.thongBao
        }
    }

    private func xoa() async {
        guard let id = n.id else { return }
        switch await store.api.xoaNhatKy(id) {
        case .success:
            await store.sauKhiSua()
            dismiss()
        case .failure(let e):
            loi = e.thongBao
        }
    }
}
