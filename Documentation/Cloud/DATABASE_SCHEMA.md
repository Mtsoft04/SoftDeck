# Lược đồ dữ liệu

`softdeck_workspaces` chứa UUID, chủ sở hữu từ Auth, revision, envelope mã hóa mới nhất và thời điểm cập nhật. `softdeck_transactions` giữ transaction ID, base revision, revision đã ghi, SHA-256 của envelope và thời điểm nhận. Receipt duy nhất theo workspace và transaction, cũng như workspace và revision. Xóa người dùng trực tiếp từ hệ thống quản trị Auth sẽ cascade các dòng SQL thuộc họ.
