# Hướng dẫn dùng tài nguyên máy tính

1. Trên Mac, mở **SoftDeck Studio → Resource Library** và chọn ứng dụng, tệp, thư mục hoặc nhập địa chỉ web.
2. Bật **Allow remote opening** cho mục cần mở từ điện thoại.
3. Mở Deck và kéo mục vào ô trống hoặc chọn **Approved Resource** trong phần chỉnh nút. Lưu và chia sẻ Deck.
4. Kết nối mobile với Mac Agent. Trong phiên đang kết nối, cấp **Allow opening approved resources for this session**. Cấp quyền tải Deck Studio nếu muốn dùng bản chia sẻ.
5. Trên Android, mở một hồ sơ và chọn **Tải Deck Studio**. Trên iOS, mở **Download Studio Deck** trong Settings. Chọn **Follow Studio Updates** để nhận phiên bản mới khi đang kết nối, hoặc **Import a Copy** để tạo một bản chỉnh sửa độc lập. Nhấn nút trong Deck để Mac mở tài nguyên.
6. Khi tệp bị chuyển, dùng **Relink** tại Studio rồi bật lại quyền mở từ xa. Nút cũ giữ nguyên liên kết và hình thức.

### Windows

1. Trong Windows Agent, nhấn **Start**, mở **Mobile connection**, chọn địa chỉ mạng nội bộ rồi nhấn **Enable LAN**.
2. Nhấn **Pair device** và dùng SoftDeck trên điện thoại để quét QR. So sánh mã sáu chữ số và xác nhận trên cả hai thiết bị. Khi nhập thủ công, dùng cổng ghép đôi 8270 và cổng điều khiển 8271.
3. Trong **Resource Library** của Windows, chọn mục muốn cho phép rồi nhấn **Share with paired phones**.
4. Trên điện thoại, kết nối Windows Agent đã ghép đôi. Trong trình sửa nút Deck, chọn mục đã chia sẻ và lưu. Nhấn nút để Windows mở mục đó.
5. Dùng **Revoke selected device** để thu hồi một điện thoại, hoặc **Emergency Stop** để dừng tất cả phiên trên Windows.

Nếu Bonjour không hiển thị Mac, dùng **Manual Connection** với địa chỉ IPv4 của Mac và cổng trong mục ghép đôi. Sau khi ghép đôi, dùng **Manual control address** trên iOS hoặc **Connect by address** trên Android với cổng trong mục **Control connections** của Mac. [Giới hạn nền tảng](KNOWN_LIMITATIONS.md).

### Macro tài nguyên trên Android

1. Kết nối Agent, mở Deck cục bộ và chọn **Sửa Deck → Lấy tài nguyên**.
2. Chọn một ô, đổi loại thành **Macro tài nguyên** rồi chọn từ 2 đến 12 mục trên cùng một Agent. Dùng **Lên trên** để đổi thứ tự.
3. Lưu nút rồi nhấn để chạy. Nếu gặp lỗi, Macro dừng tại bước đó. **Dừng Macro** hủy các bước chưa gửi. Lệnh đã gửi có thể vẫn hoàn tất.

Để tải Deck do Windows tạo, chia sẻ các tài nguyên trong **Resource Library**, mở **Deck Editor**, lưu cấu hình và chọn **Publish to phones**. Sau đó dùng chức năng tải Deck Studio trên Android hoặc iOS.
