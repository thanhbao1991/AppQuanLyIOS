import Foundation

/// Cổng mạng của mini app — chỉ "gọi đường dẫn, nhận dữ liệu + mã HTTP". Trong AppQuanLy cổng là APIClient (có sẵn token,
/// tự làm mới, gửi lại khi 401). Tách thành app riêng: viết một cổng khác cùng giao thức.
protocol SKCong {
    func goiTho(_ path: String, method: String, body: Data?, contentType: String?) async -> (Data?, Int?)
}

extension APIClient: SKCong {}

struct SKLoi: Error {
    let thongBao: String
}

/// Một phần của thân multipart/form-data.
struct SKPhan {
    let ten: String
    var tenTep: String? = nil
    var mime: String? = nil
    let du: Data
}

/// Gọi /api/suc-khoe/* — mỗi hàm trả Result với câu lỗi tiếng Việt hiện thẳng cho người dùng.
struct SKApi {
    let cong: SKCong

    private static let goc = "/api/suc-khoe"

    private struct VoBoc<T: Decodable>: Decodable {
        let isSuccess: Bool
        let message: String?
        let data: T?
    }

    private static let kyTuQuery: CharacterSet = {
        var cs = CharacterSet.urlQueryAllowed
        cs.remove(charactersIn: "&+=?#")
        return cs
    }()

    private func json<T: Encodable>(_ v: T) -> Data? { try? JSONEncoder().encode(v) }

    private func goi<T: Decodable>(_ duong: String, _ method: String = "GET", body: Data? = nil, contentType: String? = nil,
                                   kieu: T.Type) async -> Result<T, SKLoi> {
        let (data, status) = await cong.goiTho(Self.goc + duong, method: method, body: body, contentType: contentType)
        guard let data else {
            return .failure(SKLoi(thongBao: "Không kết nối được máy chủ — kiểm tra mạng rồi thử lại."))
        }
        if status == 403 { return .failure(SKLoi(thongBao: "Chỉ tài khoản chủ quán mở được Sổ sức khoẻ.")) }
        if status == 401 { return .failure(SKLoi(thongBao: "Phiên đăng nhập đã hết — đăng nhập lại.")) }
        if status == 413 { return .failure(SKLoi(thongBao: "Ảnh quá nặng — chụp lại hoặc bớt số trang.")) }
        guard let vo = try? JSONDecoder().decode(VoBoc<T>.self, from: data) else {
            let ma = status.map { "Máy chủ trả lỗi \($0)." } ?? "Phản hồi không hợp lệ."
            return .failure(SKLoi(thongBao: ma))
        }
        guard vo.isSuccess else { return .failure(SKLoi(thongBao: vo.message ?? "Có lỗi, thử lại.")) }
        guard let d = vo.data else { return .failure(SKLoi(thongBao: "Máy chủ không trả dữ liệu.")) }
        return .success(d)
    }

    private func multipart(_ phan: [SKPhan]) -> (Data, String) {
        let ranh = "SK-\(UUID().uuidString)"
        var body = Data()
        for p in phan {
            body.append(Data("--\(ranh)\r\n".utf8))
            if let tenTep = p.tenTep {
                body.append(Data("Content-Disposition: form-data; name=\"\(p.ten)\"; filename=\"\(tenTep)\"\r\n".utf8))
                body.append(Data("Content-Type: \(p.mime ?? "application/octet-stream")\r\n\r\n".utf8))
            } else {
                body.append(Data("Content-Disposition: form-data; name=\"\(p.ten)\"\r\n\r\n".utf8))
            }
            body.append(p.du)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(ranh)--\r\n".utf8))
        return (body, "multipart/form-data; boundary=\(ranh)")
    }

    // MARK: Danh mục + thành viên

    func chiSo() async -> Result<[SKChiSo], SKLoi> { await goi("/chi-so", kieu: [SKChiSo].self) }

    func thanhViens() async -> Result<[SKThanhVien], SKLoi> { await goi("/thanh-vien", kieu: [SKThanhVien].self) }

    func luuThanhVien(_ tv: SKThanhVien) async -> Result<SKThanhVien, SKLoi> {
        if let id = tv.id {
            return await goi("/thanh-vien/\(id)", "PUT", body: json(tv), kieu: SKThanhVien.self)
        }
        return await goi("/thanh-vien", "POST", body: json(tv), kieu: SKThanhVien.self)
    }

    func xoaThanhVien(_ id: String) async -> Result<Bool, SKLoi> { await goi("/thanh-vien/\(id)", "DELETE", kieu: Bool.self) }

    // MARK: Lần khám

    func lanKhams(_ tvId: String) async -> Result<[SKLanKhamTomTat], SKLoi> {
        await goi("/thanh-vien/\(tvId)/lan-kham", kieu: [SKLanKhamTomTat].self)
    }

    func lanKham(_ id: String) async -> Result<SKLanKham, SKLoi> { await goi("/lan-kham/\(id)", kieu: SKLanKham.self) }

    func luuLanKham(_ lk: SKLanKham) async -> Result<SKLanKham, SKLoi> {
        if let id = lk.id {
            return await goi("/lan-kham/\(id)", "PUT", body: json(lk), kieu: SKLanKham.self)
        }
        return await goi("/lan-kham", "POST", body: json(lk), kieu: SKLanKham.self)
    }

    func xoaLanKham(_ id: String) async -> Result<Bool, SKLoi> { await goi("/lan-kham/\(id)", "DELETE", kieu: Bool.self) }

    func themTep(lanKhamId: String, du: Data, mime: String, tenTep: String) async -> Result<SKTep, SKLoi> {
        let (body, loai) = multipart([SKPhan(ten: "tep", tenTep: tenTep, mime: mime, du: du)])
        return await goi("/lan-kham/\(lanKhamId)/tep", "POST", body: body, contentType: loai, kieu: SKTep.self)
    }

    /// Ảnh/PDF gốc hoặc ảnh nhỏ — trả thẳng dữ liệu tệp (không bọc JSON).
    func taiTep(_ id: String, nho: Bool) async -> Data? {
        let (data, status) = await cong.goiTho(Self.goc + "/tep/\(id)" + (nho ? "/anh-nho" : ""), method: "GET", body: nil, contentType: nil)
        return status == 200 ? data : nil
    }

    func xoaTep(_ id: String) async -> Result<Bool, SKLoi> { await goi("/tep/\(id)", "DELETE", kieu: Bool.self) }

    /// AI đọc 1–4 ảnh của cùng một phiếu → bản nháp (chưa lưu).
    func docPhieu(anh: [Data], thanhVienId: String?) async -> Result<SKPhieuDoc, SKLoi> {
        var phan: [SKPhan] = []
        for (i, du) in anh.enumerated() {
            phan.append(SKPhan(ten: "anh", tenTep: "trang\(i + 1).jpg", mime: "image/jpeg", du: du))
        }
        if let thanhVienId { phan.append(SKPhan(ten: "thanhVienId", du: Data(thanhVienId.utf8))) }
        let (body, loai) = multipart(phan)
        return await goi("/doc-phieu", "POST", body: body, contentType: loai, kieu: SKPhieuDoc.self)
    }

    func xuHuong(_ tvId: String) async -> Result<[SKXuHuong], SKLoi> {
        await goi("/thanh-vien/\(tvId)/xu-huong", kieu: [SKXuHuong].self)
    }

    func tomTat(_ tvId: String) async -> Result<SKTomTat, SKLoi> { await goi("/thanh-vien/\(tvId)/tom-tat", kieu: SKTomTat.self) }

    // MARK: Tủ thuốc

    func tuThuoc(_ tvId: String) async -> Result<SKTuThuoc, SKLoi> { await goi("/thanh-vien/\(tvId)/thuoc", kieu: SKTuThuoc.self) }

    func luuThuoc(_ t: SKThuoc) async -> Result<SKThuoc, SKLoi> {
        if let id = t.id {
            return await goi("/thuoc/\(id)", "PUT", body: json(t), kieu: SKThuoc.self)
        }
        return await goi("/thuoc", "POST", body: json(t), kieu: SKThuoc.self)
    }

    func xoaThuoc(_ id: String) async -> Result<Bool, SKLoi> { await goi("/thuoc/\(id)", "DELETE", kieu: Bool.self) }

    func goiYHoatChat(_ ten: String) async -> [SKHoatChatGoiY] {
        guard let q = ten.addingPercentEncoding(withAllowedCharacters: Self.kyTuQuery), !q.isEmpty else { return [] }
        if case .success(let ds) = await goi("/thuoc/hoat-chat?ten=\(q)", kieu: [SKHoatChatGoiY].self) { return ds }
        return []
    }

    // MARK: Nhật ký + tiêm chủng + nhắc hẹn

    func nhatKy(_ tvId: String, soNgay: Int) async -> Result<[SKNhatKy], SKLoi> {
        await goi("/thanh-vien/\(tvId)/nhat-ky?soNgay=\(soNgay)", kieu: [SKNhatKy].self)
    }

    func luuNhatKy(_ n: SKNhatKy) async -> Result<SKNhatKy, SKLoi> {
        if let id = n.id {
            return await goi("/nhat-ky/\(id)", "PUT", body: json(n), kieu: SKNhatKy.self)
        }
        return await goi("/nhat-ky", "POST", body: json(n), kieu: SKNhatKy.self)
    }

    func xoaNhatKy(_ id: String) async -> Result<Bool, SKLoi> { await goi("/nhat-ky/\(id)", "DELETE", kieu: Bool.self) }

    func tiemChung(_ tvId: String) async -> Result<[SKMuiTiem], SKLoi> {
        await goi("/thanh-vien/\(tvId)/tiem-chung", kieu: [SKMuiTiem].self)
    }

    func luuMuiTiem(_ m: SKMuiTiem) async -> Result<SKMuiTiem, SKLoi> {
        if let id = m.id {
            return await goi("/tiem-chung/\(id)", "PUT", body: json(m), kieu: SKMuiTiem.self)
        }
        return await goi("/tiem-chung", "POST", body: json(m), kieu: SKMuiTiem.self)
    }

    func xoaMuiTiem(_ id: String) async -> Result<Bool, SKLoi> { await goi("/tiem-chung/\(id)", "DELETE", kieu: Bool.self) }

    func nhacHen() async -> Result<[SKNhacHen], SKLoi> { await goi("/nhac-hen", kieu: [SKNhacHen].self) }
}
