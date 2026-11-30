# Phase 16 — Windows Agent

Ngày xác minh 29/11/2026. Phiên bản Windows `0.16.0`. **Hoàn thành một phần.** Hai gói Windows tự chứa đã build và qua kiểm tra trên Mac. Phạm vi bản thử nghiệm là Dashboard và âm thanh cục bộ. Điều khiển từ iPhone và kiểm thử runtime Windows còn mở.

## Audit và môi trường

- Checkout Phase 15 có hai ứng dụng SwiftUI trong Xcode workspace, chín Swift package cục bộ, Studio, Control v1 qua WSS và Cloud & Backup mã hóa. Supabase đã được kiểm tra bằng fixture/SQL độc lập ở Phase 15, chưa có kết quả từ một dự án Supabase đang chạy. Repository có Git nhưng chưa có commit đầu tiên, nên không có HEAD để so sánh.
- Apple Silicon ARM64, macOS 27.0.1, Xcode 27.1 và Git 2.54. Công cụ Windows dùng SDK .NET 10.0.404 trong thư mục tạm. SDK .NET 11 của máy chưa được dùng cho bản build. VMware Fusion thấy máy ảo Windows 11 64-bit Arm đang chạy.
- Đã build Debug iOS và macOS trước khi thêm mã Windows. Swift chỉ thay đổi tài nguyên kiểm thử và manifest test target. App iOS và macOS giữ cấu hình, phiên bản và đường thực thi Phase 15.

## Kiến trúc và hành vi

```text
Apps/SoftDeck-Windows/
  global.json, Directory.Build.props, SoftDeck.Windows.slnx
  SoftDeck.Windows.Core/{AgentLifecycle,ControlProtocol,WorkspaceBackup}.cs
  SoftDeck.Windows.App/{App,Dashboard}.xaml[.cs]
  SoftDeck.Windows.App/{WindowsAudio.cs,app.manifest}
  SoftDeck.Windows.Tests/{Program.cs,SoftDeck.Windows.Tests.csproj}
Packages/SoftDeckNetworking/Tests/SoftDeckNetworkingTests/
  WindowsProtocolFixtureTests.swift, Fixtures/windows-control-*
Packages/SoftDeckCloud/
  Package.swift, Tests/SoftDeckCloudTests/WindowsBackupFixtureTests.swift
  Tests/SoftDeckCloudTests/Fixtures/windows-backup.json
Scripts/{build-windows,package-windows,verify-artifacts}.sh
.github/workflows/windows.yml
Documentation/Windows/, Documentation/PHASE_16_REPORT.md
README.md, Documentation/PROJECT_STRUCTURE.md, .gitignore
```

`App → Core ← Tests`. `App` dùng WPF, Windows Forms NotifyIcon và COM Core Audio. Core và test runner chỉ dùng .NET 10. Không có gói ứng dụng bên thứ ba. Windows CI riêng cho từng RID. [Sơ đồ kiến trúc](Windows/ARCHITECTURE.md).

- Dashboard WPF dùng điều khiển tiêu chuẩn, trạng thái có thể đọc qua UI Automation, nhãn Anh/Việt theo locale và thông báo rõ về điều khiển từ xa. Tray mở lại Dashboard, dừng khẩn cấp và thoát. Đóng cửa sổ chỉ ẩn giao diện. Mutex giới hạn một tiến trình trong mỗi phiên Windows.
- Agent khởi động ở Stopped. Lệnh cục bộ chỉ được nhận khi Running và thuộc bốn thao tác được hỗ trợ. Emergency Stop chặn thao tác mới đến khi Resume. Windows Core Audio nhắm tới đầu ra multimedia mặc định cho tăng/giảm 5 điểm phần trăm và mute/unmute. Chưa xác minh adapter trên Windows.
- C# và Swift đọc chung một fixture yêu cầu âm thanh Control v1. Hai bên đối chiếu timestamp theo epoch 2001, JSON và byte của client proof. C# kiểm tra giới hạn khung 64 KiB, phiên bản, trường lặp và âm thanh không hỗ trợ. Parser độc lập với adapter hệ điều hành. [Tương thích giao thức](Windows/PROTOCOL_COMPATIBILITY.md).
- Hai nền tảng mở chung fixture backup mã hóa tổng hợp. C# dùng thư viện .NET HKDF-SHA256 và AES-GCM với cùng AAD và giới hạn kích thước Phase 15. Các ca sửa revision, khóa sai và workspace sai đều bị từ chối. Đây là tương thích envelope ngoại tuyến. [Tương thích mã hóa](Windows/ENCRYPTION_COMPATIBILITY.md).
- App chạy với quyền người dùng hiện tại. Không dùng shell, keyboard injection, startup tự động, firewall rule, listener hoặc lưu thông tin nhạy cảm. Không có đường từ nội dung fixture mạng đến thao tác Core Audio. [Mô hình đe dọa](Windows/THREAT_MODEL.md).

## Bản build và kiểm tra

| Hạng mục | Kết quả |
| --- | --- |
| .NET solution, restore, portable Release | Qua với .NET 10.0.404 |
| .NET portable và ca âm tính | 10/10 đạt |
| Swift package manifest, resolve, build, test | 152/152 đạt trên 9 package, gồm 2 fixture mới |
| Debug iOS và macOS | Cả hai build đạt bằng Xcode |
| macOS app | 10 unit và 5 UI test đạt |
| iOS app | 16 unit và 12 UI test đạt trên Simulator. Chưa chạy bản Phase 16 trên iPhone thật |
| SwiftLint và SwiftFormat | 0 vi phạm, 0 tệp cần format |
| Windows ARM64 và x64 | Publish Release từ Mac đạt. Xác minh PE của app host, CoreCLR và hostfxr, kiểm tra tệp WPF đi kèm, ZIP và SHA-256 |
| Windows CI | Đọc và kiểm tra cấu trúc YAML cục bộ. Chưa chạy workflow trên GitHub |
| Windows runtime, UI, tích hợp thiết bị | Đã xác nhận desktop Windows ARM64 trong VMware. CLI yêu cầu mật khẩu mã hóa VM. Đang chờ xác nhận để chuyển ZIP và chạy bản thử nghiệm unsigned |
| MSI, ký mã, phát hành | Chưa thực hiện. Các ZIP là bản thử nghiệm unsigned |
| Rà soát bí mật | Quét các tệp triển khai và fixture mới không thấy mẫu khóa riêng, JWT, khóa AWS hoặc Supabase bí mật. Recovery fixture là dữ liệu tổng hợp |

Release ZIP được tạo trong `dist/`. Thư mục này được Git bỏ qua. Kích cỡ là 68.686.028 byte cho ARM64 và 73.773.400 byte cho x64. Một lần chạy toàn bộ test runner .NET đã build mất 0,22 giây trên Mac. Chưa có số đo khởi động, xử lý lệnh, render hay mạng trong Windows.

| Tệp | SHA-256 |
| --- | --- |
| `dist/windows-arm64/SoftDeck-Windows-0.16.0-arm64.zip` | `9d8ab9cd60ba9b4798c8a29073f73bdbfa8098b47a2e51f936d35dcb0cfb8d57` |
| `dist/windows-x64/SoftDeck-Windows-0.16.0-x64.zip` | `638e3a84ae9c6b0782b577aef630c8883ce5d4ac8146888023e75d26c009955d` |

## Giới hạn và thứ tự triển khai tiếp

1. Mở Windows và chạy ZIP ARM64 với tài khoản tiêu chuẩn theo checklist. Xác minh Dashboard, tray, hai locale, các trạng thái cấp quyền cục bộ và thiết bị audio. Chạy ZIP x64 trên hệ điều hành x64 để có bằng chứng native riêng. [Kiểm thử VM](Windows/VM_TESTING.md).
2. Hoàn thành lưu định danh an toàn, thu hồi trust, discovery, ghép đôi, phiên WSS có pinning và TLS exporter tương thích. Sau đó mới nối registry, phân quyền theo peer, hàng đợi, hủy, chặn replay, Emergency Stop và lựa chọn đích trên iOS. Cần kiểm thử bằng iPhone thật cho phép/từ chối và mất kết nối. [Đường triển khai WSS](Windows/WEBSOCKET_SERVER.md).
3. Bổ sung inventory ứng dụng, thao tác cửa sổ, đa màn hình, media, Studio, lưu workspace và migration, đồng bộ, macro, plugin, HTTP/AI và phục hồi backup qua UI. Chưa có SQLite migration, diagnostic export hoặc tích hợp Supabase Windows.
4. Hoàn tất runtime, hành vi gói cài đặt, chữ ký và kiểm tra release trước khi bắt đầu triển khai Phase 17. Các bước xác minh cần môi trường Windows ARM64, Windows x64 và iPhone thử nghiệm đã được cấp quyền.

Không commit, push, phát hành hoặc triển khai ra bên ngoài trong lượt này.
