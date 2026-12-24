import SwiftUI
import PhotosUI

/// Bản nháp lần khám đang nhập/duyệt (mới, từ AI đọc phiếu, hoặc sửa lần đã lưu).
struct SKNhapLanKham: Identifiable {
    let id = UUID()
    var lanKhamId: String?
    var thanhVienId: String
    var ngayKham = Date()
    var coSoYTe = ""
    var bacSi = ""
    var chanDoan = ""
    var coNgayKhoiPhat = false
    var ngayKhoiPhat = Date()
    var coTaiKham = false
    var ngayTaiKham = Date()
    var ghiChu = ""
    var dong: [SKDongNhap] = []
    var ghiChuAi: [String] = []
    var hoTenTrenPhieu: String?
    /// Ảnh vừa quét — tải lên làm ảnh phiếu sau khi lưu.
    var anh: [Data] = []

    init(thanhVienId: String) {
        self.thanhVienId = thanhVienId
        var c = SKNgay.lich.dateComponents([.year, .month, .day], from: Date())
        c.hour = 8
        ngayTaiKham = SKNgay.lich.date(from: c).flatMap { SKNgay.lich.date(byAdding: .day, value: 1, to: $0) } ?? Date()
    }

    static func tuPhieu(_ p: SKPhieuDoc, thanhVienId: String, anh: [Data]) -> SKNhapLanKham {
        var n = SKNhapLanKham(thanhVienId: thanhVienId)
        if let d = SKNgay.doc(p.ngayKham) { n.ngayKham = d }
        n.coSoYTe = p.coSoYTe ?? ""
        n.bacSi = p.bacSi ?? ""
        n.chanDoan = p.chanDoan ?? ""
        n.dong = p.ketQuas.map { SKDongNhap(tu: $0) }
        n.ghiChuAi = p.ghiChu
        n.hoTenTrenPhieu = p.hoTenTrenPhieu
        n.anh = anh
        return n
    }

    static func tuLanKham(_ lk: SKLanKham) -> SKNhapLanKham {
        var n = SKNhapLanKham(thanhVienId: lk.thanhVienId)
        n.lanKhamId = lk.id
        n.ngayKham = SKNgay.doc(lk.ngayKham) ?? Date()
        n.coSoYTe = lk.coSoYTe ?? ""
        n.bacSi = lk.bacSi ?? ""
        n.chanDoan = lk.chanDoan ?? ""
        if let d = SKNgay.doc(lk.ngayKhoiPhat) {
            n.coNgayKhoiPhat = true
            n.ngayKhoiPhat = d
        }
        if let d = SKNgay.doc(lk.ngayTaiKham) {
            n.coTaiKham = true
            n.ngayTaiKham = d
        }
        n.ghiChu = lk.ghiChu ?? ""
        n.dong = lk.ketQuas.sorted { $0.thuTu < $1.thuTu }.map { SKDongNhap(tu: $0) }
        return n
    }

    func sangLanKham() -> SKLanKham {
        let ketQuas = dong.enumerated().compactMap { (i, d) in d.sangKetQua(thuTu: i) }
        return SKLanKham(
            id: lanKhamId,
            thanhVienId: thanhVienId,
            ngayKham: SKNgay.vietNgay(ngayKham),
            coSoYTe: coSoYTe.skNil,
            bacSi: bacSi.skNil,
            chanDoan: chanDoan.skNil,
            ngayKhoiPhat: coNgayKhoiPhat ? SKNgay.vietNgay(ngayKhoiPhat) : nil,
            ngayTaiKham: coTaiKham ? SKNgay.viet(ngayTaiKham) : nil,
            ghiChu: ghiChu.skNil,
            ketQuas: ketQuas,
            ngayBenh: nil,
            teps: nil)
    }
}

/// Một dòng kết quả đang sửa — sửa dạng chữ, máy chủ tự đọc số/khoảng tham chiếu khi lưu.
struct SKDongNhap: Identifiable, Hashable {
    let id = UUID()
    var ma: String
    var ten: String
    var tenGoc: String
    var tenTrenPhieu: String?
    var ketQua: String
    var donVi: String
    var thamChieu: String
    var daNhanDien: Bool

    init(ma: String, ten: String, donVi: String = "", thamChieu: String = "", daNhanDien: Bool) {
        self.ma = ma
        self.ten = ten
        self.tenGoc = ten
        self.tenTrenPhieu = nil
        self.ketQua = ""
        self.donVi = donVi
        self.thamChieu = thamChieu
        self.daNhanDien = daNhanDien
    }

    init(tu k: SKKetQua) {
        ma = k.maChiSo
        ten = k.tenChiSo
        tenGoc = k.tenChiSo
        tenTrenPhieu = k.tenTrenPhieu
        if let chu = k.giaTriChu, !chu.isEmpty {
            ketQua = chu
        } else {
            ketQua = SKSo.chuDayDu(k.giaTri)
        }
        donVi = k.donVi ?? ""
        if let chu = k.thamChieuChu, !chu.isEmpty {
            thamChieu = chu
        } else {
            thamChieu = SKSo.khoang(k.thamChieuThap, k.thamChieuCao) ?? ""
        }
        daNhanDien = k.daNhanDien ?? !k.maChiSo.hasPrefix("X:")
    }

    func sangKetQua(thuTu: Int) -> SKKetQua? {
        let t = ten.trimmingCharacters(in: .whitespacesAndNewlines)
        let kq = ketQua.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !kq.isEmpty else { return nil }
        return SKKetQua(
            id: nil,
            maChiSo: t == tenGoc ? ma : "",
            tenChiSo: t,
            tenTrenPhieu: tenTrenPhieu,
            giaTri: nil,
            giaTriChu: kq,
            donVi: donVi.skNil,
            thamChieuThap: nil,
            thamChieuCao: nil,
            thamChieuChu: thamChieu.skNil,
            thuTu: thuTu)
    }
}

/// Form nhập/duyệt lần khám. Sau khi lưu: tải ảnh phiếu (nếu có) rồi tải lại dữ liệu người đang xem.
struct SKLanKhamForm: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    @State private var nhap: SKNhapLanKham
    @State private var dangLuu = false
    @State private var loi: String?
    @State private var chonChiSo = false
    @State private var themAnh: [PhotosPickerItem] = []
    var daLuu: (() async -> Void)? = nil

    init(nhap: SKNhapLanKham, daLuu: (() async -> Void)? = nil) {
        _nhap = State(initialValue: nhap)
        self.daLuu = daLuu
    }

    var body: some View {
        NavigationStack {
            Form {
                if !nhap.ghiChuAi.isEmpty || canhBaoTen != nil {
                    mucGhiChuAi
                }
                mucThongTin
                mucKetQua
                mucAnh
            }
            .scrollContentBackground(.hidden)
            .background(SK.nen)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(nhap.lanKhamId == nil ? "Lần khám mới" : "Sửa lần khám")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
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
            .alert("Chưa lưu được", isPresented: Binding(get: { loi != nil }, set: { if !$0 { loi = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loi ?? "")
            }
            .sheet(isPresented: $chonChiSo) {
                SKChonChiSo { cs in
                    nhap.dong.append(SKDongNhap(ma: cs.ma, ten: cs.ten, donVi: cs.donVi ?? "",
                                                thamChieu: SKSo.khoang(cs.thamChieuThap, cs.thamChieuCao) ?? "", daNhanDien: true))
                }
                .environmentObject(store)
            }
            .onChange(of: themAnh) { ds in
                guard !ds.isEmpty else { return }
                Task { await napAnh(ds) }
            }
        }
        .interactiveDismissDisabled(dangLuu)
        .tint(SK.chinh)
    }

    private var canhBaoTen: String? {
        guard let tenPhieu = nhap.hoTenTrenPhieu?.skNil, let nguoi = store.thanhViens.first(where: { $0.id == nhap.thanhVienId }) else {
            return nil
        }
        let a = tenPhieu.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
        let b = nguoi.hoTen.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
        if a.contains(b) || b.contains(a) { return nil }
        return "Tên trên phiếu: \(tenPhieu) — đang lưu cho \(nguoi.tenHienThi). Kiểm tra đúng người chưa."
    }

    private var mucGhiChuAi: some View {
        Section {
            if let canhBaoTen {
                Label(canhBaoTen, systemImage: "person.fill.questionmark")
                    .font(SK.font(.footnote, .semibold))
                    .foregroundStyle(SK.cam)
            }
            ForEach(nhap.ghiChuAi, id: \.self) { g in
                Label(g, systemImage: "sparkles")
                    .font(SK.font(.footnote))
                    .foregroundStyle(SK.dam)
            }
        }
    }

    private var mucThongTin: some View {
        Section("Thông tin khám") {
            DatePicker("Ngày khám", selection: $nhap.ngayKham, displayedComponents: .date)
            TextField("Cơ sở y tế", text: $nhap.coSoYTe)
            TextField("Bác sĩ", text: $nhap.bacSi)
            TextField("Chẩn đoán", text: $nhap.chanDoan, axis: .vertical)
            Toggle("Ghi ngày bắt đầu bệnh", isOn: $nhap.coNgayKhoiPhat)
            if nhap.coNgayKhoiPhat {
                DatePicker("Bắt đầu bệnh", selection: $nhap.ngayKhoiPhat, in: ...nhap.ngayKham, displayedComponents: .date)
            }
            Toggle("Hẹn tái khám", isOn: $nhap.coTaiKham)
            if nhap.coTaiKham {
                DatePicker("Tái khám lúc", selection: $nhap.ngayTaiKham, displayedComponents: [.date, .hourAndMinute])
            }
            TextField("Ghi chú", text: $nhap.ghiChu, axis: .vertical)
        }
    }

    private var mucKetQua: some View {
        Section {
            ForEach($nhap.dong) { $d in
                SKSuaDongKetQua(dong: $d)
            }
            .onDelete { nhap.dong.remove(atOffsets: $0) }
            Button {
                chonChiSo = true
            } label: {
                Label("Thêm chỉ số từ danh mục", systemImage: "list.bullet.rectangle")
            }
            Button {
                nhap.dong.append(SKDongNhap(ma: "", ten: "", daNhanDien: false))
            } label: {
                Label("Thêm dòng trống", systemImage: "plus")
            }
        } header: {
            Text("Kết quả xét nghiệm (\(nhap.dong.count))")
        } footer: {
            Text("Vuốt sang trái để xoá dòng. Khoảng tham chiếu in trên phiếu được ưu tiên hơn khoảng mặc định.")
        }
    }

    private var mucAnh: some View {
        Section {
            if !nhap.anh.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(nhap.anh.enumerated()), id: \.offset) { i, du in
                            SKAnhDuLieu(du: du) {
                                nhap.anh.remove(at: i)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            PhotosPicker(selection: $themAnh, maxSelectionCount: 6, matching: .images) {
                Label("Thêm ảnh phiếu", systemImage: "photo.on.rectangle.angled")
            }
        } header: {
            Text("Ảnh phiếu (\(nhap.anh.count))")
        } footer: {
            Text("Ảnh được lưu kèm lần khám để xem lại khi cần.")
        }
    }

    private func napAnh(_ ds: [PhotosPickerItem]) async {
        themAnh = []
        for item in ds {
            if let d = try? await item.loadTransferable(type: Data.self), let anh = UIImage(data: d), let nen = SKAnh.nen(anh) {
                nhap.anh.append(nen)
            }
        }
    }

    private func luu() async {
        dangLuu = true
        let lk = nhap.sangLanKham()
        switch await store.api.luuLanKham(lk) {
        case .success(let daLuuLk):
            var loiAnh = 0
            if let id = daLuuLk.id {
                for (i, du) in nhap.anh.enumerated() {
                    let kq = await store.api.themTep(lanKhamId: id, du: du, mime: "image/jpeg", tenTep: "phieu-\(i + 1).jpg")
                    if case .failure = kq { loiAnh += 1 }
                }
            }
            await store.sauKhiSua()
            if let daLuu { await daLuu() }
            dangLuu = false
            if loiAnh > 0 {
                loi = "Đã lưu lần khám nhưng \(loiAnh) ảnh chưa tải lên được — thêm lại ở màn chi tiết."
                nhap.anh = []
                nhap.lanKhamId = daLuuLk.id
            } else {
                dismiss()
            }
        case .failure(let e):
            dangLuu = false
            loi = e.thongBao
        }
    }
}

/// Một dòng kết quả trong form: tên, kết quả + đơn vị, khoảng tham chiếu.
private struct SKSuaDongKetQua: View {
    @Binding var dong: SKDongNhap

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField("Tên chỉ số", text: $dong.ten)
                    .font(SK.font(.subheadline, .semibold))
                if !dong.daNhanDien || dong.ten != dong.tenGoc {
                    SKVien(chu: dong.ten != dong.tenGoc ? "Đã sửa tên" : "Chưa có trong danh mục", mau: SK.cam)
                }
            }
            HStack(spacing: 8) {
                TextField("Kết quả", text: $dong.ketQua)
                    .font(SK.font(.body, .bold))
                    .foregroundStyle(SK.dam)
                    .frame(maxWidth: .infinity)
                TextField("Đơn vị", text: $dong.donVi)
                    .font(SK.font(.subheadline))
                    .foregroundStyle(SK.chuPhu)
                    .frame(width: 90)
            }
            TextField("Khoảng tham chiếu (vd 150 - 400)", text: $dong.thamChieu)
                .font(SK.font(.footnote))
                .foregroundStyle(SK.chuPhu)
            if let tenPhieu = dong.tenTrenPhieu, tenPhieu != dong.ten {
                Text("Trên phiếu: \(tenPhieu)").font(SK.font(.caption2)).foregroundStyle(SK.chuPhu)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Ảnh nhỏ từ dữ liệu (ảnh vừa chụp chưa lưu) kèm nút bỏ.
private struct SKAnhDuLieu: View {
    let du: Data
    let bo: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let anh = UIImage(data: du) {
                Image(uiImage: anh)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 72, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            Button(action: bo) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, Color.black.opacity(0.6))
            }
            .buttonStyle(.plain)
            .padding(3)
        }
    }
}

/// Chọn chỉ số từ danh mục chuẩn (có ô tìm).
struct SKChonChiSo: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    @State private var tim = ""
    let chon: (SKChiSo) -> Void

    private var ketQua: [SKChiSo] {
        let t = tim.trimmingCharacters(in: .whitespaces).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        guard !t.isEmpty else { return store.chiSo }
        return store.chiSo.filter {
            ($0.ten + " " + $0.tenNgan + " " + $0.nhom).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).contains(t)
        }
    }

    private var nhom: [String] {
        var ds: [String] = []
        for c in ketQua where !ds.contains(c.nhom) { ds.append(c.nhom) }
        return ds
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(nhom, id: \.self) { n in
                    Section(n) {
                        ForEach(ketQua.filter { $0.nhom == n }) { cs in
                            Button {
                                chon(cs)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cs.ten).font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                                        if let k = SKSo.khoang(cs.thamChieuThap, cs.thamChieuCao) {
                                            Text("Mặc định: \(k) \(cs.donVi ?? "")").font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(SK.chinh)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $tim, prompt: "Tìm chỉ số (PLT, men gan, đường…)")
            .navigationTitle("Danh mục chỉ số")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Đóng") { dismiss() } }
            }
        }
        .tint(SK.chinh)
    }
}
