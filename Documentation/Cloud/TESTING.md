# Kiểm thử

Chạy `Scripts/packages.sh verify` để validate manifest, resolve, build và test. `CloudTests.swift` dùng thư viện bộ nhớ hoặc thư mục tạm và provider giả xác định trước. SQL dùng `supabase/tests/softdeck_workspace.sql`. Cả iOS và macOS có smoke test mở bảng sao lưu khi chưa đăng nhập. Xem báo cáo Phase 15 để biết kết quả và môi trường.
