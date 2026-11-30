# Hàng đợi ngoại tuyến

Mỗi host, tài khoản và workspace giữ tối đa một snapshot đang chờ trong Application Support cùng checkpoint. Tệp JSON ghi atomically và snapshot bên trong là ciphertext. Retry giữ nguyên transaction UUID. Sau khi mở lại app, cần đăng nhập và kết nối workspace để tiếp tục gửi.
