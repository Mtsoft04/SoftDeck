# Giao thức đồng bộ

Client gửi workspace UUID, base revision, transaction UUID và envelope. Envelope gắn revision dự kiến bằng base + 1. RPC khóa workspace, xác minh quyền và tính hợp lệ, xử lý trùng giao dịch, rồi cập nhật atomically. Cùng transaction và cùng nội dung trả revision cũ. Một transaction có nội dung khác bị từ chối.
