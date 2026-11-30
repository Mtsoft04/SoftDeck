# Quản lý khóa

Khóa workspace được lưu trong SecureStorage/Keychain theo UUID, với namespace riêng cho cloud. Thông tin chọn lịch sao lưu trong UserDefaults chỉ chứa UUID. Nếu Keychain đã chứa khóa cho workspace, thao tác dùng khóa khác bị từ chối. Cấp khóa theo khóa thiết bị, thu hồi, luân chuyển và cập nhật các bản sao cũ còn mở.
