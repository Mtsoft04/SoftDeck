# SoftDeck Cloud

Cloud & Backup cung cấp sao lưu cục bộ mã hóa và đồng bộ snapshot thủ công tùy chọn. Màn hình nằm trong Cài đặt của iOS hoặc menu **Actions (…)** trong Studio của macOS. Xem [báo cáo Phase 15](../PHASE_15_REPORT.md) cho các giới hạn hiện tại.

## Sao lưu và khôi phục trên thiết bị

1. Mở **Đám mây và sao lưu** rồi chọn **Tạo không gian và khóa**.
2. Lưu mã không gian và khóa khôi phục ở nơi an toàn, tách khỏi tệp sao lưu. Chọn **Lưu khóa vào Keychain** nếu muốn dùng lại trên thiết bị này.
3. Chọn **Xuất bản sao lưu** và lưu tệp. Có thể bật sao lưu hằng ngày sau khi lưu khóa vào Keychain.
4. Để khôi phục, nhập khóa tương ứng nếu thiết bị chưa có khóa. Chọn **Mở bản sao lưu**, xem thông tin và chọn **Khôi phục thành bản sao**.

## Đồng bộ cấu hình tùy chọn

Sau khi thiết lập dự án Supabase phát triển, thiết bị đầu tiên tạo workspace, rồi chọn **Xem lại trước khi tải lên**. Thiết bị còn lại nhập cùng mã không gian và khóa, đăng nhập đúng tài khoản, kết nối workspace rồi xem trước bản đám mây. Xác nhận khôi phục nếu muốn nhập cấu hình. Chỉ chọn bản đám mây làm gốc khi đã xem xét nội dung cục bộ và muốn dùng revision đó cho lần tải lên tiếp theo. [Thiết lập Supabase](SUPABASE_SETUP.md)

## Tài liệu kỹ thuật

- [Kiến trúc](ARCHITECTURE.md)
- [Lựa chọn nhà cung cấp](PROVIDER_DECISION.md)
- [Phát triển cục bộ](DEVELOPMENT_SETUP.md)
- [Môi trường Supabase](SUPABASE_SETUP.md)
- [Lược đồ dữ liệu](DATABASE_SCHEMA.md)
- [Migration](DATABASE_MIGRATIONS.md)
- [Cách ly theo chủ sở hữu](ROW_LEVEL_SECURITY.md)
- [Xác thực](AUTHENTICATION.md)
- [Quản lý tài khoản](ACCOUNT_MANAGEMENT.md)
- [Đăng ký thiết bị cloud](DEVICE_REGISTRATION.md)
- [Thêm workspace](WORKSPACE_ENROLLMENT.md)
- [Quyền sở hữu cấu hình](CONFIGURATION_OWNERSHIP.md)
- [Đồng bộ ảnh chụp cấu hình](SYNC_ARCHITECTURE.md)
- [Giao thức đồng bộ](SYNC_PROTOCOL.md)
- [Phối hợp LAN và cloud](LAN_CLOUD_COORDINATION.md)
- [Hàng đợi ngoại tuyến](OFFLINE_OUTBOX.md)
- [Cập nhật thời gian thực](REALTIME.md)
- [Xử lý xung đột](CONFLICT_RESOLUTION.md)
- [Lưu ảnh tham chiếu](ASSET_STORAGE.md)
- [Định dạng mã hóa](ENCRYPTION.md)
- [Quản lý khóa](KEY_MANAGEMENT.md)
- [Khôi phục khóa](KEY_RECOVERY.md)
- [Sao lưu](BACKUP_ARCHITECTURE.md)
- [Giữ bản sao lưu](BACKUP_RETENTION.md)
- [Khôi phục](RESTORE.md)
- [Xóa tài khoản](ACCOUNT_DELETION.md)
- [Quyền riêng tư](DATA_PRIVACY.md)
- [Mô hình đe dọa](THREAT_MODEL.md)
- [Kiểm thử bảo mật](SECURITY_TESTING.md)
- [Kiểm thử](TESTING.md)
