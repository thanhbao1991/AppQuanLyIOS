import SwiftUI
import UserNotifications

/// Tab Thêm: dấu hiệu nguy hiểm + gọi 115, báo cáo PDF cho bác sĩ, thành viên, nhắc hẹn, giới thiệu, khoá.
struct SKThemView: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.skKhoa) private var khoa
    @State private var suaNguoi: SKThanhVien?
    @State private var themNguoi = false
    @State private var baoCao: SKTepBaoCao?
    @State private var dangTaoBaoCao = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SKDauTrang(tieuDe: "Thêm", hienNguoi: false)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SKTheNguyHiem()
                        mucBaoCao
                        mucThanhVien
                        mucKhac
                    }
                    .padding(16)
                    .padding(.bottom, 20)
                }
            }
            .background(SK.nen)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $suaNguoi) { tv in
                SKThanhVienForm(tv: tv)
                    .environmentObject(store)
            }
            .sheet(isPresented: $themNguoi) {
                SKThanhVienForm(tv: nil)
                    .environmentObject(store)
            }
            .sheet(item: $baoCao) { t in
                SKXemBaoCao(url: t.url)
            }
        }
    }

    private var mucBaoCao: some View {
        VStack(alignment: .leading, spacing: 8) {
            SKTieuDeMuc(chu: "Báo cáo cho bác sĩ", icon: "doc.richtext")
            SKThe {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Một trang PDF tóm tắt hồ sơ, chỉ số gần nhất kèm xu hướng, thuốc đang dùng và nhật ký vài ngày — đưa bác sĩ xem hoặc in ra.")
                        .font(SK.font(.footnote))
                        .foregroundStyle(SK.chuPhu)
                    Button {
                        taoBaoCao()
                    } label: {
                        if dangTaoBaoCao {
                            ProgressView().tint(Color.white)
                        } else {
                            Label(store.dangChon.map { "Tạo báo cáo của \($0.tenHienThi)" } ?? "Chọn thành viên trước", systemImage: "doc.badge.plus")
                        }
                    }
                    .buttonStyle(SKNutChinh())
                    .disabled(store.dangChon == nil || dangTaoBaoCao)
                }
            }
        }
    }

    private var mucThanhVien: some View {
        VStack(alignment: .leading, spacing: 8) {
            SKTieuDeMuc(chu: "Thành viên (\(store.thanhViens.count))", icon: "person.2.fill")
            SKThe(dem: 4) {
                VStack(spacing: 0) {
                    ForEach(store.thanhViens) { tv in
                        Button {
                            suaNguoi = tv
                        } label: {
                            SKDongNguoi(tv: tv, mau: store.mau(tv))
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 60)
                    }
                    Button {
                        themNguoi = true
                    } label: {
                        Label("Thêm thành viên", systemImage: "person.badge.plus")
                            .font(SK.font(.subheadline, .semibold))
                            .foregroundStyle(SK.chinh)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var mucKhac: some View {
        VStack(alignment: .leading, spacing: 8) {
            SKTieuDeMuc(chu: "Khác", icon: "ellipsis.circle")
            SKThe(dem: 4) {
                VStack(spacing: 0) {
                    NavigationLink {
                        SKNhacHenView()
                    } label: {
                        SKDongMenu(icon: "bell.badge.fill", chu: "Nhắc hẹn & thông báo", phu: "\(store.nhacHen.count) mục")
                    }
                    Divider().padding(.leading, 52)
                    NavigationLink {
                        SKGioiThieu()
                    } label: {
                        SKDongMenu(icon: "info.circle.fill", chu: "Giới thiệu & lưu ý", phu: nil)
                    }
                    Divider().padding(.leading, 52)
                    Button {
                        khoa()
                    } label: {
                        SKDongMenu(icon: "lock.fill", chu: "Khoá ngay", phu: "Face ID khi mở lại")
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func taoBaoCao() {
        guard let tv = store.dangChon else { return }
        dangTaoBaoCao = true
        let du = SKDuLieuBaoCao(tv: tv, tomTat: store.tomTat, xuHuong: store.xuHuong,
                                thuoc: (store.tuThuoc?.thuocs ?? []).filter { $0.dangDung ?? true },
                                canhBaoThuoc: store.tuThuoc?.canhBao ?? [], nhatKy: store.nhatKy, tiemChung: store.tiemChung)
        baoCao = SKBaoCaoPdf.tao(du).map { SKTepBaoCao(url: $0) }
        dangTaoBaoCao = false
    }
}

/// Tệp PDF vừa tạo (bọc URL để dùng với .sheet(item:)).
struct SKTepBaoCao: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct SKDongNguoi: View {
    let tv: SKThanhVien
    let mau: Color

    private var moTa: String {
        var ds: [String] = []
        if let t = tv.tuoi { ds.append("\(t) tuổi") }
        if let g = tv.gioiTinh { ds.append(g) }
        ds.append("\(tv.soLanKham ?? 0) lần khám")
        return ds.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            SKAvatar(ten: tv.tenHienThi, mau: mau, co: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(tv.hoTen).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                Text(moTa).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(SK.vien)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct SKDongMenu: View {
    let icon: String
    let chu: String
    let phu: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SK.chinh)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(SK.nhat))
            Text(chu).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
            Spacer()
            if let phu { Text(phu).font(SK.font(.caption)).foregroundStyle(SK.chuPhu) }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(SK.vien)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// Dấu hiệu phải đi viện ngay — luôn hiện ở tab Thêm.
private struct SKTheNguyHiem: View {
    private let dauHieu = [
        "Khó thở, tím tái, đau ngực",
        "Li bì, khó đánh thức, lú lẫn, co giật",
        "Chảy máu không cầm (chân răng, mũi), nôn ra máu, phân đen",
        "Đau bụng dữ dội, nôn liên tục không uống được",
        "Tay chân lạnh, tiểu rất ít hoặc không tiểu trong nhiều giờ",
        "Sốt cao không hạ dù đã dùng thuốc hạ sốt",
    ]

    var body: some View {
        SKThe {
            VStack(alignment: .leading, spacing: 10) {
                Label("Đi viện ngay khi có", systemImage: "cross.case.fill")
                    .font(SK.font(.headline, .bold))
                    .foregroundStyle(SK.do_)
                ForEach(dauHieu, id: \.self) { d in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(SK.do_).frame(width: 6, height: 6).padding(.top, 6)
                        Text(d).font(SK.font(.subheadline)).foregroundStyle(SK.chu)
                    }
                }
                Text("Sốt xuất huyết: ngày 3–7 của bệnh là giai đoạn nguy hiểm, kể cả khi đã hết sốt. Hạ sốt chỉ dùng paracetamol đúng liều — không tự dùng ibuprofen, aspirin, analgin.")
                    .font(SK.font(.footnote))
                    .foregroundStyle(SK.chuPhu)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SK.sanHo.opacity(0.08)))
                Link(destination: URL(string: "tel://115")!) {
                    Label("Gọi cấp cứu 115", systemImage: "phone.fill")
                }
                .buttonStyle(SKNutChinh(mau: SK.do_))
            }
        }
    }
}

// MARK: - Thành viên

struct SKThanhVienForm: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    @State private var tv: SKThanhVien
    @State private var namSinh: String
    @State private var chieuCao: String
    @State private var canNang: String
    @State private var dangLuu = false
    @State private var loi: String?
    @State private var hoiXoa = false

    private static let nhomMau = ["", "A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"]

    init(tv: SKThanhVien?) {
        let v = tv ?? SKThanhVien(id: nil, hoTen: "")
        _tv = State(initialValue: v)
        _namSinh = State(initialValue: v.namSinh.map { String($0) } ?? "")
        _chieuCao = State(initialValue: v.chieuCaoCm.map { SKSo.chuDayDu($0) } ?? "")
        _canNang = State(initialValue: v.canNangKg.map { SKSo.chuDayDu($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin") {
                    TextField("Họ tên (như trên phiếu khám)", text: $tv.hoTen)
                    TextField("Tên gọi trong nhà (Bố, Mẹ, Bé Na…)", text: $tv.tenGoi.skChu)
                    SKONhapSo(nhan: "Năm sinh", chu: $namSinh, banPhim: .numberPad, goiY: "1990")
                    Picker("Giới tính", selection: $tv.gioiTinh.skChu) {
                        Text("Chưa chọn").tag("")
                        Text("Nam").tag("Nam")
                        Text("Nữ").tag("Nữ")
                    }
                    Picker("Nhóm máu", selection: $tv.nhomMau.skChu) {
                        ForEach(Self.nhomMau, id: \.self) { n in
                            Text(n.isEmpty ? "Chưa biết" : n).tag(n)
                        }
                    }
                    SKONhapSo(nhan: "Chiều cao", chu: $chieuCao, donVi: "cm")
                    SKONhapSo(nhan: "Cân nặng", chu: $canNang, donVi: "kg")
                }
                Section {
                    TextField("Dị ứng (thuốc, thức ăn…)", text: $tv.diUng.skChu, axis: .vertical)
                    TextField("Bệnh nền (huyết áp, tiểu đường…)", text: $tv.benhNen.skChu, axis: .vertical)
                    TextField("Ghi chú", text: $tv.ghiChu.skChu, axis: .vertical)
                } header: {
                    Text("Sức khoẻ")
                } footer: {
                    Text("Giới tính giúp chọn đúng khoảng bình thường (vd Hb, HCT nam khác nữ). Dị ứng được đối chiếu khi thêm thuốc.")
                }
                if tv.id != nil {
                    Section {
                        Button("Xoá thành viên", role: .destructive) { hoiXoa = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SK.nen)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(tv.id == nil ? "Thêm thành viên" : "Sửa thành viên")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { thanhCongCu }
            .alert("Chưa lưu được", isPresented: Binding(get: { loi != nil }, set: { if !$0 { loi = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loi ?? "")
            }
            .confirmationDialog("Xoá \(tv.tenHienThi)?", isPresented: $hoiXoa, titleVisibility: .visible) {
                Button("Xoá hẳn cả hồ sơ", role: .destructive) { Task { await xoa() } }
                Button("Huỷ", role: .cancel) {}
            } message: {
                Text("Mọi lần khám, kết quả, ảnh phiếu, thuốc, nhật ký và tiêm chủng của người này sẽ bị xoá, không khôi phục được.")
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
                Button("Lưu") { Task { await luu() } }
                    .font(SK.font(.body, .bold))
                    .disabled(tv.hoTen.skNil == nil)
            }
        }
    }

    private func luu() async {
        var gui = tv
        gui.hoTen = tv.hoTen.trimmingCharacters(in: .whitespacesAndNewlines)
        if namSinh.skNil != nil {
            guard let n = SKSo.docNguyen(namSinh) else {
                loi = "Năm sinh phải là số (vd 1990)."
                return
            }
            gui.namSinh = n
        } else {
            gui.namSinh = nil
        }
        if chieuCao.skNil != nil {
            guard let v = SKSo.doc(chieuCao) else {
                loi = "Chiều cao không đúng định dạng số."
                return
            }
            gui.chieuCaoCm = v
        } else {
            gui.chieuCaoCm = nil
        }
        if canNang.skNil != nil {
            guard let v = SKSo.doc(canNang) else {
                loi = "Cân nặng không đúng định dạng số."
                return
            }
            gui.canNangKg = v
        } else {
            gui.canNangKg = nil
        }
        dangLuu = true
        let kq = await store.luu(gui)
        dangLuu = false
        if let kq { loi = kq } else { dismiss() }
    }

    private func xoa() async {
        if let kq = await store.xoa(thanhVien: tv) { loi = kq } else { dismiss() }
    }
}

// MARK: - Nhắc hẹn

struct SKNhacHenView: View {
    @EnvironmentObject private var store: SKStore
    @State private var bat = SKNhac.bat
    @State private var quyen: UNAuthorizationStatus = .notDetermined

    private func theoLoai(_ loai: String) -> [SKNhacHen] { store.nhacHen.filter { $0.loai == loai } }

    var body: some View {
        List {
            Section {
                Toggle("Thông báo nhắc trên máy này", isOn: $bat)
                if quyen == .denied {
                    Button("Thông báo đang bị tắt — mở Cài đặt") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                    .foregroundStyle(SK.do_)
                }
            } footer: {
                Text("Tái khám, hẹn tiêm: nhắc 19h hôm trước và 7h sáng hôm hẹn. Thuốc: đúng các giờ uống đã đặt. Thông báo tự cập nhật mỗi lần mở Sổ sức khoẻ.")
            }
            mucLoai("tai-kham", "Tái khám", "stethoscope")
            mucLoai("tiem", "Hẹn tiêm", "syringe")
            mucLoai("thuoc", "Uống thuốc", "pills")
            if store.nhacHen.isEmpty {
                Section {
                    Text("Chưa có lịch nào. Đặt ngày tái khám khi lưu lần khám, ngày hẹn mũi sau khi thêm mũi tiêm, hoặc bật nhắc uống khi thêm thuốc.")
                        .font(SK.font(.footnote))
                        .foregroundStyle(SK.chuPhu)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SK.nen)
        .navigationTitle("Nhắc hẹn")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await docQuyen() }
        .refreshable { await store.taiNhacHen() }
        .onChange(of: bat) { v in
            SKNhac.bat = v
            Task {
                await SKNhac.dongBo(store.nhacHen)
                await docQuyen()
            }
        }
    }

    @ViewBuilder
    private func mucLoai(_ loai: String, _ ten: String, _ icon: String) -> some View {
        let ds = theoLoai(loai)
        if !ds.isEmpty {
            Section(ten) {
                ForEach(ds) { n in
                    SKDongNhac(n: n, icon: icon)
                }
            }
        }
    }

    private func docQuyen() async {
        quyen = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}

private struct SKDongNhac: View {
    let n: SKNhacHen
    let icon: String

    private var khi: String {
        if n.loai == "thuoc" {
            var s = n.gioUong.joined(separator: ", ")
            if let kt = n.ngayKetThuc { s += " · đến \(SKNgay.chuNgay(kt))" }
            return s
        }
        if n.loai == "tai-kham" { return "\(SKNgay.chuGan(n.thoiGian)) lúc \(SKNgay.chuGio(n.thoiGian))" }
        return SKNgay.chuGan(n.thoiGian)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(SK.chinh).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.tieuDe).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                Text("\(n.tenThanhVien) · \(khi)").font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
            }
        }
    }
}

// MARK: - Giới thiệu

struct SKGioiThieu: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                muc("Sổ sức khoẻ làm gì", "heart.text.square.fill", [
                    "Lưu lần khám, kết quả xét nghiệm, ảnh phiếu, thuốc, nhật ký và tiêm chủng của cả nhà ở một chỗ.",
                    "Chụp phiếu là AI đọc giúp từng chỉ số — luôn duyệt lại trước khi lưu vì AI có thể đọc sai.",
                    "So với lần trước, vẽ biểu đồ, đánh dấu chỉ số ngoài ngưỡng và gợi ý câu hỏi nên hỏi bác sĩ.",
                    "Nhắc tái khám, hẹn tiêm, giờ uống thuốc; cảnh báo trùng hoạt chất và thuốc nên tránh khi nghi sốt xuất huyết.",
                ])
                muc("Không thay bác sĩ", "stethoscope", [
                    "App không chẩn đoán, không kê đơn. Mọi đánh giá chỉ để tham khảo và theo dõi.",
                    "Ưu tiên khoảng tham chiếu in trên phiếu của nơi xét nghiệm; phiếu không ghi thì dùng khoảng thường dùng cho người lớn — trẻ em, phụ nữ có thai có thể khác.",
                    "Có dấu hiệu nặng: đến cơ sở y tế hoặc gọi 115 ngay, đừng chờ app.",
                ])
                muc("Dữ liệu được giữ ở đâu", "lock.shield.fill", [
                    "Dữ liệu nằm trên máy chủ riêng của quán, chỉ tài khoản chủ quán mở được; mở app cần Face ID hoặc mật mã máy.",
                    "Ảnh phiếu được gửi tới dịch vụ AI để đọc chữ khi bạn bấm quét; ngoài ra không chia sẻ cho ai.",
                    "Dữ liệu được sao lưu cùng hệ thống của quán.",
                ])
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(SK.nen)
        .navigationTitle("Giới thiệu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func muc(_ tieuDe: String, _ icon: String, _ dong: [String]) -> some View {
        SKThe {
            VStack(alignment: .leading, spacing: 10) {
                Label(tieuDe, systemImage: icon).font(SK.font(.headline, .bold)).foregroundStyle(SK.dam)
                ForEach(dong, id: \.self) { d in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(SK.chinh).frame(width: 6, height: 6).padding(.top, 6)
                        Text(d).font(SK.font(.subheadline)).foregroundStyle(SK.chu).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
