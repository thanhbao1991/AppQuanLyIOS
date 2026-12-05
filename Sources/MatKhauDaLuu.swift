import Foundation
import Security

/// Mật khẩu nhân viên lưu trong Keychain (mỗi tài khoản 1 mục), ghi lại sau mỗi lần đăng nhập
/// thành công. Thay cho mật khẩu viết cứng trong code (từng lộ ở repo public — 05/12/2026): màn
/// login tự đăng nhập và nút chuyển nhanh admin ↔ ty ở Menu đều đọc từ đây. Chưa có thì người dùng
/// gõ tay 1 lần. Chỉ ở máy này (ThisDeviceOnly), không đồng bộ iCloud.
enum MatKhauDaLuu {
    private static let service = "com.denncoffee.appquanly.matkhau"

    private static func truyVan(_ taiKhoan: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: taiKhoan.lowercased(),
        ]
    }

    static func lay(_ taiKhoan: String) -> String? {
        var q = truyVan(taiKhoan)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var ketQua: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ketQua) == errSecSuccess,
              let data = ketQua as? Data,
              let matKhau = String(data: data, encoding: .utf8),
              !matKhau.isEmpty else { return nil }
        return matKhau
    }

    static func luu(_ matKhau: String, cho taiKhoan: String) {
        guard !taiKhoan.isEmpty, !matKhau.isEmpty else { return }
        xoa(taiKhoan)
        var q = truyVan(taiKhoan)
        q[kSecValueData as String] = Data(matKhau.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func xoa(_ taiKhoan: String) {
        SecItemDelete(truyVan(taiKhoan) as CFDictionary)
    }
}
