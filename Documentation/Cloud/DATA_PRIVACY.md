# Quyền riêng tư

Phần cloud nhận email đăng nhập, UUID tài khoản/workspace, revision, timestamp, kích thước payload và snapshot mã hóa. Bản xuất chọn lọc cấu hình theo Portable Profile. Token ứng dụng, TLS credential LAN, lịch sử chạy, macro và plugin không nằm trong payload. Mật khẩu và khóa được nhập trong SecureField. Cần review vị trí lưu trữ, chính sách riêng tư và thời hạn giữ dữ liệu ở môi trường phát hành.

Manifest iOS và macOS khai báo email, định danh tài khoản và nội dung/ảnh do người dùng đưa vào snapshot tùy chọn cho chức năng của app. Bản khai coi snapshot là dữ liệu liên kết tài khoản vì ciphertext được lưu dưới UUID chủ sở hữu. Phần cloud không sử dụng các dữ liệu này để theo dõi. [Apple Developer — Privacy manifest data use](https://developer.apple.com/documentation/bundleresources/describing-data-use-in-privacy-manifests)
