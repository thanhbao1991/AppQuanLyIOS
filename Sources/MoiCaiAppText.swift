import Foundation

/// 30 mẫu tin mời cài app (chủ quán chốt chữ 26/12/2026 — sửa chữ phải hỏi lại). CHỈ AppQuanLy; F8 Desktop dùng câu riêng ở TinMoiCaiApp.cs.
/// Ưu đãi phải khớp voucher APPFIRST (giảm 20% đơn app đầu, không mức tối đa) — đổi voucher thì sửa chữ.
enum MoiCaiAppText {
    static let khoaConLai = "moiCaiApp.conLai"
    static let khoaVuaDung = "moiCaiApp.vuaDung"
    private static let link = "\n\n👉 https://appdathang.denncoffee.com"

    /// Bốc ngẫu nhiên, hết cả 30 mẫu mới xáo lại (không trùng mẫu vừa dùng) — nhớ riêng từng máy, tắt app không mất.
    static func layMauKe(_ luu: UserDefaults = .standard) -> String {
        var conLai = (luu.array(forKey: khoaConLai) as? [Int] ?? []).filter { mau.indices.contains($0) }
        if conLai.isEmpty {
            conLai = mau.indices.shuffled()
            if conLai.last == luu.object(forKey: khoaVuaDung) as? Int { conLai.swapAt(0, conLai.count - 1) }
        }
        let viTri = conLai.removeLast()
        luu.set(conLai, forKey: khoaConLai)
        luu.set(viTri, forKey: khoaVuaDung)
        return mau[viTri] + link
    }

    static let mau: [String] = [
        // 1
        """
        🛵 Đơn hàng của bạn đang được giao đến nơi. Cảm ơn bạn đã tin tưởng và lựa chọn Đenn Coffee. 🥰

        📲 Hệ thống gửi bạn thông tin ứng dụng Đenn Coffee để thuận tiện hơn trong những lần đặt món tiếp theo.

        🎁 Tài khoản mới có ưu đãi giảm 20% cho đơn hàng đầu tiên trên app.
        """,
        // 2
        """
        🛵 Đơn hàng đang trên đường đến bạn. Chúc bạn có những phút giây thưởng thức thật vui vẻ! ❤️

        📲 Nếu thuận tiện, bạn có thể sử dụng app Đenn Coffee để chủ động chọn món và đặt hàng.

        🎁 Đơn đầu tiên trên app được giảm 20%.
        """,
        // 3
        """
        🥰 Cảm ơn bạn đã dành sự tin yêu cho Đenn Coffee!

        🛵 Đơn hàng của bạn hiện đang được giao đến nơi.

        📲 Hệ thống xin gửi bạn đường dẫn ứng dụng đặt hàng của quán để tham khảo và sử dụng khi cần.

        🎁 Khách hàng mới được giảm 20% cho đơn đầu tiên trên app.
        """,
        // 4
        """
        🛵 Đơn hàng của bạn đang được giao đến nơi.

        ❤️ Cảm ơn bạn đã ủng hộ Đenn Coffee.

        📲 Những lần sau, bạn có thể đặt món trực tiếp qua ứng dụng của quán và theo dõi tình trạng đơn hàng ngay trên điện thoại.

        🎁 Ưu đãi dành cho lần đầu sử dụng app: Giảm 20%.
        """,
        // 5
        """
        🛵 Đơn hàng đang được giao đến bạn. Đenn Coffee cảm ơn bạn rất nhiều! 🥰

        📲 Hệ thống xin chia sẻ ứng dụng Đenn Coffee để bạn tiện lưu lại, sử dụng khi muốn đặt món vào những lần tiếp theo.

        🎁 Bạn sẽ được giảm 20% cho đơn hàng đầu tiên khi đặt qua app.
        """,
        // 6
        """
        🛵 Đơn hàng của bạn hiện đang trong quá trình giao đến địa chỉ nhận hàng.

        ❤️ Cảm ơn bạn đã lựa chọn Đenn Coffee.

        📲 Ứng dụng Đenn Coffee hỗ trợ đặt món và theo dõi trạng thái đơn hàng trực tiếp.

        🎁 Ưu đãi lần đầu: Giảm 20% trên app.
        """,
        // 7
        """
        🛵 Đơn hàng đang trên đường đến bạn rồi nhé! ❤️

        Cảm ơn bạn đã ủng hộ Đenn Coffee.

        📲 Hệ thống gửi kèm ứng dụng đặt hàng của quán để bạn tiện sử dụng khi cần, không phải mất thời gian nhắn tin đặt món.

        🎁 Đơn đầu tiên trên app được giảm 20%.
        """,
        // 8
        """
        🥰 Đenn Coffee rất vui khi được phục vụ bạn hôm nay!

        🛵 Đơn hàng của bạn đang được giao đến nơi.

        📲 Hệ thống xin gửi bạn ứng dụng đặt hàng chính thức của quán để tham khảo và sử dụng khi cần.

        🎁 Khi sử dụng lần đầu, bạn được giảm 20% cho đơn hàng đầu tiên trên app.
        """,
        // 9
        """
        🛵 Hệ thống Đenn Coffee cập nhật: Đơn hàng của bạn đang được giao.

        ❤️ Cảm ơn bạn đã tin tưởng và đồng hành cùng quán.

        📲 Bạn có thể sử dụng ứng dụng Đenn Coffee để lựa chọn sản phẩm và theo dõi đơn hàng thuận tiện hơn.

        🎁 Tài khoản mới có ưu đãi giảm 20% cho đơn đầu tiên.
        """,
        // 10
        """
        🛵 Đơn hàng của bạn đang được giao đến. Cảm ơn bạn đã lựa chọn Đenn Coffee! 🥰

        📲 Một thông tin nhỏ từ hệ thống: Đenn Coffee đã có ứng dụng đặt hàng riêng, giúp bạn chủ động lựa chọn món và theo dõi đơn hàng.

        🎁 Nếu chưa từng đặt qua app, bạn được giảm 20% cho đơn đầu tiên.
        """,
        // 11
        """
        🛵 Đơn hàng của bạn đang được giao đến nơi. Đenn Coffee cảm ơn bạn đã ủng hộ! 🥰

        📲 Hệ thống gửi bạn đường dẫn ứng dụng Đenn Coffee để thuận tiện đặt món trong những lần tiếp theo.

        🎁 Bạn được giảm 20% cho đơn hàng đầu tiên khi đặt qua app.
        """,
        // 12
        """
        ❤️ Cảm ơn bạn đã lựa chọn Đenn Coffee hôm nay!

        🛵 Đơn hàng hiện đang trên đường đến địa chỉ của bạn.

        📲 Ngoài hình thức đặt hàng hiện tại, bạn cũng có thể đặt trực tiếp qua ứng dụng Đenn Coffee khi cần.

        🎁 Ưu đãi dành cho tài khoản mới: Giảm 20% đơn đầu tiên trên app.
        """,
        // 13
        """
        🛵 Hệ thống Đenn Coffee xin cập nhật: Đơn hàng của bạn đang được giao.

        🥰 Cảm ơn bạn đã dành sự tin tưởng cho quán.

        📲 Hệ thống gửi kèm ứng dụng đặt hàng để bạn tiện lựa chọn món, size, topping và theo dõi đơn hàng trên điện thoại.

        🎁 Lần đầu đặt qua app, bạn được giảm 20%.
        """,
        // 14
        """
        🛵 Đơn hàng của bạn đang được vận chuyển đến nơi. Chúc bạn thưởng thức thật ngon miệng! ❤️

        📲 Hệ thống xin gửi bạn ứng dụng Đenn Coffee. Bạn có thể lưu lại đường dẫn để sử dụng bất cứ khi nào muốn đặt món.

        🎁 Khách hàng lần đầu đặt trên app được giảm 20% đơn hàng.
        """,
        // 15
        """
        🥰 Đenn Coffee cảm ơn bạn đã tin yêu và ủng hộ quán!

        🛵 Đơn hàng của bạn hiện đang được giao đến nơi.

        📲 Để việc đặt món những lần sau thuận tiện hơn, Hệ thống gửi bạn thông tin ứng dụng đặt hàng chính thức của Đenn Coffee.

        🎁 Tài khoản mới được hưởng ưu đãi giảm 20% cho đơn đầu tiên trên app.
        """,
        // 16
        """
        🛵 Đơn hàng đã được gửi đi và đang trên đường đến bạn.

        ❤️ Cảm ơn bạn đã dành thời gian lựa chọn Đenn Coffee.

        📲 Hệ thống gửi bạn ứng dụng đặt hàng của quán để bạn có thêm một cách đặt món thuận tiện.

        🎁 Đơn đầu tiên trên app được giảm 20%.
        """,
        // 17
        """
        🛵 Đơn hàng của bạn đang được giao. Hy vọng món nước lần này sẽ khiến bạn hài lòng! 🥰

        📲 Hệ thống xin chia sẻ ứng dụng Đenn Coffee để bạn có thể chủ động đặt món vào những lần tiếp theo.

        🎁 Ưu đãi dành cho tài khoản mới: Giảm 20% đơn đầu tiên.
        """,
        // 18
        """
        ❤️ Đenn Coffee cảm ơn bạn đã tin tưởng và lựa chọn quán.

        🛵 Đơn hàng hiện đang được giao đến địa chỉ của bạn.

        📲 Bạn có thể lưu ứng dụng Đenn Coffee để tiện xem menu và đặt món bất cứ khi nào cần.

        🎁 Tài khoản mới được giảm 20% cho đơn hàng đầu tiên trên app.
        """,
        // 19
        """
        🛵 Đơn hàng của bạn đang được giao đến nơi. Cảm ơn bạn đã đồng hành cùng Đenn Coffee! ❤️

        📲 Hệ thống gửi bạn thông tin ứng dụng đặt hàng để bạn tiện theo dõi đơn và lựa chọn món yêu thích.

        🎁 Lần đầu đặt hàng trên app, bạn được giảm 20%.
        """,
        // 20
        """
        🥰 Cảm ơn bạn đã lựa chọn Đenn Coffee!

        🛵 Đơn hàng của bạn đang trên đường giao đến.

        📲 Hệ thống xin gửi đường dẫn ứng dụng chính thức của quán để bạn tiện lưu lại và sử dụng khi có nhu cầu đặt món.

        🎁 Ưu đãi đơn đầu tiên trên app: Giảm 20%.
        """,
        // 21
        """
        🛵 Đơn hàng đang được giao đến bạn. Mong rằng bạn sẽ có một trải nghiệm thật hài lòng cùng Đenn Coffee! 🥰

        📲 Hệ thống gửi bạn ứng dụng đặt hàng của quán để thuận tiện hơn trong những lần tiếp theo.

        🎁 Khách hàng mới được giảm 20% cho đơn đầu tiên trên app.
        """,
        // 22
        """
        ❤️ Cảm ơn bạn đã dành sự quan tâm cho Đenn Coffee.

        🛵 Đơn hàng hiện đang được giao đến bạn.

        📲 Ngoài đặt hàng trực tiếp, bạn có thể sử dụng ứng dụng của quán để tự lựa chọn món và gửi đơn khi cần.

        🎁 Tài khoản mới được giảm 20% cho đơn đầu tiên trên app.
        """,
        // 23
        """
        🛵 Hệ thống xin thông báo: Đơn hàng của bạn đang được giao đến nơi.

        🥰 Đenn Coffee cảm ơn bạn đã tin tưởng sử dụng dịch vụ.

        📲 Ứng dụng đặt hàng của quán được gửi kèm để bạn tiện tham khảo và sử dụng trong tương lai.

        🎁 Ưu đãi dành cho lần đầu đặt app: Giảm 20%.
        """,
        // 24
        """
        🛵 Đơn hàng đang trên đường đến bạn. Cảm ơn bạn đã dành sự ủng hộ cho Đenn Coffee! ❤️

        📲 Nếu muốn chủ động hơn khi đặt món, bạn có thể tham khảo ứng dụng chính thức của quán.

        🎁 Đơn hàng đầu tiên trên app được giảm 20%.
        """,
        // 25
        """
        🥰 Đenn Coffee cảm ơn bạn đã lựa chọn quán!

        🛵 Đơn hàng của bạn đang được giao đến địa chỉ nhận hàng.

        📲 Hệ thống gửi kèm đường dẫn ứng dụng để bạn tiện đặt món và theo dõi tình trạng đơn hàng trên điện thoại.

        🎁 Bạn được giảm 20% cho đơn đầu tiên khi sử dụng app.
        """,
        // 26
        """
        🛵 Đơn hàng của bạn đang được giao. Cảm ơn bạn đã để Đenn Coffee phục vụ hôm nay! ❤️

        📲 Hệ thống xin chia sẻ ứng dụng đặt hàng riêng của quán, dành cho những lúc bạn muốn tự chọn món và đặt hàng nhanh chóng.

        🎁 Tài khoản mới có ưu đãi giảm 20% cho đơn đầu tiên.
        """,
        // 27
        """
        🛵 Đơn hàng đang trên đường đến với bạn. Chúc bạn một ngày thật nhiều niềm vui! 🥰

        ❤️ Cảm ơn bạn đã ủng hộ Đenn Coffee.

        📲 Hệ thống gửi bạn thông tin app đặt hàng để bạn có thể sử dụng khi thuận tiện.

        🎁 Đơn đầu tiên trên ứng dụng được giảm 20%.
        """,
        // 28
        """
        🛵 Đơn hàng của bạn hiện đang được giao đến địa chỉ nhận hàng.

        ❤️ Cảm ơn bạn đã tin tưởng lựa chọn quán.

        📲 Bạn có thể sử dụng ứng dụng Đenn Coffee để đặt món và cập nhật trạng thái đơn hàng.

        🎁 Ưu đãi dành cho tài khoản mới: Giảm 20% đơn đầu tiên trên app.
        """,
        // 29
        """
        🛵 Đơn hàng của bạn đang được giao đến nơi. Đenn Coffee rất vui khi được phục vụ bạn! ❤️

        📲 Hệ thống gửi bạn đường dẫn ứng dụng để bạn tiện lưu lại, khi cần có thể chủ động chọn món và đặt hàng.

        🎁 Lần đầu đặt trên app được giảm 20%.
        """,
        // 30
        """
        🛵 Đơn hàng đang được giao đến bạn. Cảm ơn bạn đã tin yêu và đồng hành cùng Đenn Coffee! 🥰

        📲 Hệ thống xin gửi bạn thông tin ứng dụng đặt hàng chính thức của quán. Hy vọng ứng dụng sẽ giúp những lần đặt món sau của bạn thuận tiện hơn.

        🎁 Tài khoản chưa từng đặt hàng trên app được giảm 20% cho đơn đầu tiên.
        """
    ]
}
