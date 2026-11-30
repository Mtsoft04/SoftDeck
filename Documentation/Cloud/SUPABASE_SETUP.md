# Môi trường Supabase

Dùng một dự án phát triển riêng. Áp dụng migration đã review qua quy trình SQL của dự án, xác nhận schema public được Data API công bố và chạy bài kiểm tra cách ly với hai tài khoản kiểm thử. Tạo và xác nhận tài khoản thử trước khi đăng nhập trong app. Giao diện nhận URL HTTPS dạng `https://<project-ref>.supabase.co` và khóa công khai `sb_publishable_…`. Ứng dụng chỉ chấp nhận host Supabase được quản lý. Stack cục bộ dùng để kiểm thử migration qua SQL.

```bash
supabase start
supabase migration up --local
psql "$SOFTDECK_TEST_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/softdeck_workspace.sql
```

Biến môi trường trỏ tới cơ sở dữ liệu kiểm thử đã khởi tạo. Lệnh SQL tạo tài khoản giả trong transaction và rollback. Cần môi trường thử riêng để tránh đụng cổng của stack khác.
