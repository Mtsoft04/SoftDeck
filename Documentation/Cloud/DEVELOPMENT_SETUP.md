# Phát triển cục bộ

Từ gốc repo chạy `Scripts/packages.sh verify`, `Scripts/build.sh all Debug`, `Scripts/test.sh all`, `Scripts/lint.sh` và `Scripts/format.sh --check`. Có thể đặt `SOFTDECK_BUILD_DIR` để tách cache giữa các tiến trình. Tệp sao lưu và khôi phục có thể kiểm thử khi chưa có tài khoản. Phần SQL có thể kiểm thử bằng stack Supabase cục bộ hoặc PostgreSQL tạm có các vai trò Auth mô phỏng.
