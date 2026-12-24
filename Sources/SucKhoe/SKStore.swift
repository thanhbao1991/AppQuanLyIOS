import SwiftUI
import UIKit

/// Trạng thái chung của mini app: danh sách thành viên, người đang xem và mọi dữ liệu của người đó.
@MainActor
final class SKStore: ObservableObject {
    let api: SKApi

    @Published var thanhViens: [SKThanhVien] = []
    @Published var chonId: String? {
        didSet { UserDefaults.standard.set(chonId, forKey: "sk.chon") }
    }
    @Published var tomTat: SKTomTat?
    @Published var lanKhams: [SKLanKhamTomTat] = []
    @Published var xuHuong: [SKXuHuong] = []
    @Published var tuThuoc: SKTuThuoc?
    @Published var nhatKy: [SKNhatKy] = []
    @Published var tiemChung: [SKMuiTiem] = []
    @Published var nhacHen: [SKNhacHen] = []
    @Published var chiSo: [SKChiSo] = []
    @Published var dangTai = false
    @Published var daTaiLanDau = false
    @Published var loi: String?

    private let anhCache = NSCache<NSString, NSData>()

    init(cong: SKCong) {
        api = SKApi(cong: cong)
        chonId = UserDefaults.standard.string(forKey: "sk.chon")
    }

    var dangChon: SKThanhVien? { thanhViens.first { $0.id == chonId } }

    func viTri(_ tv: SKThanhVien) -> Int { thanhViens.firstIndex { $0.id == tv.id } ?? 0 }

    func mau(_ tv: SKThanhVien) -> Color { SK.mauNguoi(viTri(tv)) }

    // MARK: Tải

    func taiDau() async {
        dangTai = true
        switch await api.thanhViens() {
        case .success(let ds):
            thanhViens = ds
            if dangChon == nil { chonId = ds.first?.id }
            loi = nil
        case .failure(let e):
            loi = e.thongBao
        }
        daTaiLanDau = true
        if chiSo.isEmpty, case .success(let cs) = await api.chiSo() { chiSo = cs }
        await taiNguoiDangChon()
        dangTai = false
        await taiNhacHen()
    }

    func chon(_ id: String?) async {
        guard id != chonId else { return }
        chonId = id
        tomTat = nil
        lanKhams = []
        xuHuong = []
        tuThuoc = nil
        nhatKy = []
        tiemChung = []
        await taiNguoiDangChon()
    }

    func taiNguoiDangChon() async {
        guard let id = chonId, dangChon != nil else {
            tomTat = nil
            lanKhams = []
            xuHuong = []
            tuThuoc = nil
            nhatKy = []
            tiemChung = []
            return
        }
        let api = self.api
        async let a = api.tomTat(id)
        async let b = api.lanKhams(id)
        async let c = api.xuHuong(id)
        async let d = api.tuThuoc(id)
        async let e = api.nhatKy(id, soNgay: 90)
        async let f = api.tiemChung(id)
        let ra = await a
        let rb = await b
        let rc = await c
        let rd = await d
        let re = await e
        let rf = await f
        guard id == chonId else { return }   // đã đổi người trong lúc tải
        var loiMoi: String?
        switch ra { case .success(let v): tomTat = v; case .failure(let x): loiMoi = x.thongBao }
        switch rb { case .success(let v): lanKhams = v; case .failure(let x): loiMoi = x.thongBao }
        switch rc { case .success(let v): xuHuong = v; case .failure(let x): loiMoi = x.thongBao }
        switch rd { case .success(let v): tuThuoc = v; case .failure(let x): loiMoi = x.thongBao }
        switch re { case .success(let v): nhatKy = v; case .failure(let x): loiMoi = x.thongBao }
        switch rf { case .success(let v): tiemChung = v; case .failure(let x): loiMoi = x.thongBao }
        loi = loiMoi
    }

    func taiThanhVien() async {
        if case .success(let ds) = await api.thanhViens() {
            thanhViens = ds
            if dangChon == nil { chonId = ds.first?.id }
        }
    }

    func taiNhacHen() async {
        if case .success(let ds) = await api.nhacHen() {
            nhacHen = ds
            await SKNhac.dongBo(ds)
        }
    }

    /// Sau mỗi lần sửa dữ liệu: tải lại người đang xem + nhắc hẹn.
    func sauKhiSua() async {
        await taiNguoiDangChon()
        await taiNhacHen()
    }

    // MARK: Thành viên

    /// Trả câu lỗi, nil = thành công.
    func luu(_ tv: SKThanhVien) async -> String? {
        switch await api.luuThanhVien(tv) {
        case .success(let moi):
            await taiThanhVien()
            if tv.id == nil, let id = moi.id { await chon(id) } else { await taiNguoiDangChon() }
            return nil
        case .failure(let e):
            return e.thongBao
        }
    }

    func xoa(thanhVien tv: SKThanhVien) async -> String? {
        guard let id = tv.id else { return nil }
        switch await api.xoaThanhVien(id) {
        case .success:
            if chonId == id { chonId = nil }
            await taiThanhVien()
            await taiNguoiDangChon()
            await taiNhacHen()
            return nil
        case .failure(let e):
            return e.thongBao
        }
    }

    // MARK: Ảnh phiếu

    func anh(_ tepId: String, nho: Bool) async -> UIImage? {
        guard let du = await duLieuTep(tepId, nho: nho) else { return nil }
        return UIImage(data: du)
    }

    func duLieuTep(_ tepId: String, nho: Bool) async -> Data? {
        let khoa = "\(tepId)-\(nho ? 1 : 0)" as NSString
        if let d = anhCache.object(forKey: khoa) { return d as Data }
        guard let d = await api.taiTep(tepId, nho: nho) else { return nil }
        anhCache.setObject(d as NSData, forKey: khoa)
        return d
    }
}
