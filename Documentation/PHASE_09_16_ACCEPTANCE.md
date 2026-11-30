# Nghiệm thu lại SoftDeck từ Phase 09 đến Phase 16

Đợt kiểm tra ngày 29/11/2026 dùng iPhone 14 Pro Max chạy iOS 27.0.1, cắm trực tiếp vào Mac qua USB, Developer Mode bật. Xcode 27.1 ký Debug bằng Personal Team và provisioning có sẵn. Mac Agent dùng bản Debug ký Apple Development để có thể tiếp tục sử dụng định danh đã ghép đôi. Mã nguồn iOS và macOS hiện mang phiên bản 0.15.0. Phiên bản Windows được đóng gói riêng là 0.16.0.

**Nghiệm thu phần cứng và nghiệm thu tính năng đầy đủ là hai mốc riêng.** Kết quả từng hàng chỉ áp dụng cho luồng đã chạy.

Xcode báo thành công với 12 UI test và 17 unit test trên iPhone thật. Bộ Swift package chạy trên Mac đạt 152 bài. SwiftLint và SwiftFormat đều đạt. Sau khi kiểm thử, SoftDeck đã được mở lại trên iPhone với thư viện thường.

| Phase | Luồng đã chạy hoặc đang xác minh trên iPhone | Hạng mục chưa có bằng chứng nghiệm thu |
| --- | --- | --- |
| 09 · Visual Deck Editor | Sửa nút, undo/redo, preview, lưu, toàn màn hình landscape và dữ liệu còn sau relaunch | Photos/Files với tài sản thật, drag và context menu, VoiceOver, iPad thật, lệnh audio từ Deck sau khi lưu. Catalogue và các tính năng tạo kiểu nâng cao còn thiếu. [Báo cáo 09](PHASE_09_REPORT.md) |
| 10 · Profiles & Folders | Tạo, đổi tên, xóa profile thử. Tạo thư mục, breadcrumb, chuyển profile thủ công và kiểm tra từ chối action khi offline | Chuyển tự động theo app Mac đang hoạt động, grant theo phiên, khóa thủ công khi nhận sự kiện thật, tùy chọn sắp xếp và override nâng cao. [Báo cáo 10](PHASE_10_REPORT.md) |
| 11 · Macro | Tạo Macro, dry run, gán lên nút Deck và kiểm tra trạng thái thực thi cục bộ | Macro điều khiển Mac qua LAN và kiểm tra ngắt hoặc đổi đích trong phiên. Điều phối nâng cao và step debugger còn thiếu. [Báo cáo 11](PHASE_11_REPORT.md) |
| 12 · HTTP & AI | Tạo HTTP integration, kiểm tra URL cụ thể từ màn hình chi tiết và Deck, hủy khỏi bước review | Request thật, xác thực và phản hồi từng nhà cung cấp AI. Cần tài khoản thử, quyền model và phạm vi sử dụng được xác nhận. Không gửi request có phí trong đợt này. [Báo cáo 12](PHASE_12_REPORT.md) |
| 13 · Plugins | Cài mẫu Quick Note với quyền ban đầu tắt, cấp quyền hiển thị, chạy từ Deck, thu hồi | Plugin Mac Audio qua phiên đặc quyền và các adapter ngoài, lifecycle native macOS, VoiceOver thủ công. [Báo cáo 13](PHASE_13_REPORT.md) |
| 14 · Desktop Studio | Mac Agent ký được build và chạy. Đường truyền Studio có kiểm thử TLS loopback qua hai trạng thái grant/revoke | Phiên Mac–iPhone trên LAN, publish Deck, cấp quyền đọc, preview và nhập bản sao trên iPhone. Đồng bộ hai chiều và merge chưa triển khai. [Báo cáo 14](PHASE_14_REPORT.md) |
| 15 · Cloud & Backup | Mở Cloud & Backup không cần tài khoản. Unit test chạy trên iPhone tạo snapshot mã hóa, chặn khóa sai và khôi phục dưới dạng bản sao với ID mới trong thư viện thử | Native Files export/import và Supabase live với RLS, upload retry và xung đột thực. Cần dự án thử được cho phép và hai tài khoản thử. [Báo cáo 15](PHASE_15_REPORT.md) |
| 16 · Windows Agent | Không có đích Windows để kết nối từ iPhone trong bản này. Phần Windows có bản thử riêng ARM64 và x64 | Runtime ARM64/x64, ghép đôi, WSS, cấp quyền, chọn đích iOS, MSI và ký production. [Báo cáo 16](PHASE_16_REPORT.md) |

## Lỗi cô lập kiểm thử đã xử lý

UI test trước đây dùng tệp SwiftData riêng nhưng các dependency vẫn lấy kho khóa và lịch sao lưu mặc định. Trên điện thoại đã ghép đôi, test có thể nhìn thấy thiết bị thật. Nếu sao lưu ngày đã được bật, dữ liệu thử có thể đi vào backup của người dùng.

Khi có token XCTest hợp lệ ở bản Debug, bootstrap hiện dùng kho bí mật trong bộ nhớ riêng, bỏ qua lịch sao lưu lúc khởi động, đồng thời tắt thao tác lịch sao lưu trong Cloud & Backup. App thường tiếp tục dùng kho khóa thật và tùy chọn sao lưu đã lưu. Unit test bootstrap với thư viện in-memory cũng dùng chế độ cô lập. UI test Cloud xác nhận giao diện thử không thể bật hoặc tắt lịch của người dùng.

## Khắc phục signing của Mac Agent

Bản thử đầu có chữ ký Apple Development nhưng thiếu provisioning profile và nhóm Keychain của Agent. Dashboard báo thiếu định danh và hiển thị 0 thiết bị tin cậy. Bản đã sửa dùng `Config/SoftDeckAgent.entitlements` với provisioning profile Mac hiện có. Dashboard sau khi mở lại đọc được 1 thiết bị đã tin cậy. Lượt ghép đôi và phiên điều khiển LAN cần bằng chứng riêng. Khi build Agent để kiểm tra LAN, dùng `SOFTDECK_MACOS_DEVELOPMENT_TEAM` với `Scripts/build.sh macos Debug` và hồ sơ cùng nhóm Keychain.

## Cách ghi nhận phiên LAN

- Mở **Manage Devices** trên Mac Agent, khởi động Agent và Control Service nếu đang tắt. Khi iPhone kết nối, xác minh cả **Connected** trên iPhone lẫn **Active sessions** trên Mac. Giữ nguyên thiết bị đã tin cậy cho lượt thử đầu.
- Với một nút **Volume Down** trên Deck thử, kiểm tra lần bấm trước khi cấp quyền bị chặn. Bật **Allow audio commands for this session**, thử lại, so sánh phản hồi trên iPhone với mức âm lượng hoặc lịch sử Mac rồi tắt quyền.
- Với Phase 10, bật riêng **Share active app for this session**. Kiểm tra quy tắc khớp bundle ID khi đổi app Mac và xem khóa thủ công có chặn lần đổi profile tiếp theo không.
- Với Phase 14, publish một Deck thử trong Studio và cấp quyền tải riêng cho phiên đang kết nối. Trên iPhone dùng **Settings → Download Studio Deck**, xem trước và nhập thành bản sao. Kiểm tra phiên bị từ chối tải lại khi thu hồi grant. Thử với Deck không chứa nội dung người dùng.
