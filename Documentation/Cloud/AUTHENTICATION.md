# Xác thực

Cloud tùy chọn. Supabase Auth nhận email và mật khẩu từ form và trả access token. URLSession dùng HTTPS, phiên ephemeral, từ chối redirect và giới hạn kích thước phản hồi. Token chỉ nằm trong bộ nhớ của bảng Cloud. Khi hết hạn, đăng nhập lại. Luồng refresh, OAuth, MFA và đăng nhập nền còn mở. [Supabase Auth sessions](https://supabase.com/docs/guides/auth/sessions)
