# Phase 15 — SoftDeck Cloud & Backup

Ngày xác minh 29/11/2026. Phiên bản ứng dụng `0.15.0`. **Hoàn thành một phần.**

## Audit và tương thích

Xcode workspace có scheme iOS và macOS. Nó dùng các Swift Package cục bộ, SwiftData cho thư viện, Keychain cho bí mật, cấu hình ký hiện có và các bộ XCTest/Swift Testing. Phase 14 có Studio native, portable profile/deck, thư viện ảnh và test lưu cấu hình. Cả hai app build Debug trước khi sửa. Repository có thư mục Git và chưa có commit đầu tiên. Kiểm tra thay đổi dựa trên các tệp đã sửa, lược đồ và các bộ kiểm thử. Các luồng thao tác, pairing, WebSocket LAN, Studio và bộ lưu cục bộ giữ entry point đã có.

## Tính năng và bảo mật

- iOS **Cài đặt → Đám mây và sao lưu** và macOS **Studio → Actions (…) → Đám mây và sao lưu** mở cùng một màn hình SwiftUI. Catalog có tiếng Việt và tiếng Anh. Dùng bản cục bộ mà không cần đăng nhập.
- Xuất bản mã hóa bằng File Exporter, mở tệp bằng File Importer, xác thực trước khi xem trước và nhập thành bản sao có ID mới. Bản sao chứa Profiles, Decks, Folders và ảnh tham chiếu trong định dạng Portable Profile. Điều hướng cục bộ có thể được giữ và ánh xạ sang ID mới. Lịch sử thực thi, macro, tích hợp, plugin, quyền và bí mật cục bộ nằm ngoài phạm vi snapshot.
- Sao lưu cục bộ tự động là tùy chọn. App thử tạo một bản mỗi ngày UTC khi app khởi động, Studio nạp thư viện lần đầu hoặc mở bảng Cloud, xác minh bằng giải mã trước khi lưu và giữ bảy bản ngày gần nhất. Tệp xuất thủ công theo vị trí người dùng chọn. Hàm khởi động giữ app hoạt động nếu backup không chạy được.
- CryptoKit AES-GCM với nonce ngẫu nhiên và HKDF-SHA256 phân tách khóa theo mục đích. Khóa 256 bit lấy từ generator của CryptoKit hoặc mã Base64 do người dùng giữ. Kho khóa không đồng bộ, giới hạn từng thiết bị và chỉ truy cập khi đã mở khóa. Máy chủ chỉ nhận ciphertext và metadata cần cho giao dịch. Envelope gắn ID workspace, ID giao dịch, revision, schema, key version và mục đích.
- Chọn Supabase do cung cấp Auth, SQL migrations, RLS và Data API. Client chấp nhận HTTPS trên host dự án Supabase được quản lý và khóa công khai. Đăng nhập email/mật khẩu cho tài khoản đã xác nhận. Access token ở trong RAM của bảng Cloud và được bỏ khi đóng/đăng xuất. Phiên hết hạn cần đăng nhập lại. [Supabase Data API](https://supabase.com/docs/guides/api) · [Supabase Auth sessions](https://supabase.com/docs/guides/auth/sessions)
- Người dùng chủ động tạo/kết nối workspace sau đăng nhập. Một chủ sở hữu theo Auth trên mỗi dòng; app xác thực snapshot bằng khóa đang dùng khi snapshot đã tồn tại. RLS chặn đọc workspace khác và quyền SQL chặn ghi trực tiếp. RPC xác minh chủ sở hữu, khóa dòng và ghi revision cùng receipt trong một transaction. [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)
- Outbox durable giới hạn một bản chờ cho mỗi host/tài khoản/workspace. Thử lại giữ nguyên ID và ciphertext. RPC trả về cùng revision cho cùng giao dịch/nội dung, từ chối thay thế receipt và base cũ. Lỗi mạng không xóa bản chờ. Tải xuống chỉ xem trước. Khi xung đột, người dùng có thể giữ bản cục bộ, nhập thành bản sao hoặc xác nhận bỏ bản đang chờ để chọn base mới.
- Database giữ head cùng receipt, không cấp quyền đọc receipt cho client. Xóa user bằng công cụ quản trị Auth sẽ cascade dữ liệu SQL liên quan. Ứng dụng chưa có thao tác xóa tài khoản, quản lý mọi phiên hay chính sách xóa tệp xuất tay.
- Ghép đôi và điều khiển Mac vẫn qua mạng LAN. Cloud chỉ đồng bộ cấu hình mã hóa theo yêu cầu. Không có relay, API điều khiển từ xa hoặc lệnh runtime trong tính năng cloud.

## Cấu trúc và tệp thay đổi

```text
Apps/SoftDeck-iOS/
  Configuration/AppBootstrapper.swift
  Features/Settings/SettingsView.swift
  Resources/{Localizable.xcstrings,PrivacyInfo.xcprivacy}
  SoftDeck-iOS.xcodeproj/project.pbxproj
  Tests/UI/SoftDeckUITests.swift
Apps/SoftDeck-macOS/
  Features/Studio/{StudioController,StudioWindow}.swift
  Resources/{Localizable.xcstrings,PrivacyInfo.xcprivacy}
  SoftDeck-macOS.xcodeproj/project.pbxproj
  Tests/UI/AgentMenuTests.swift
Config/Base.xcconfig
Packages/SoftDeckCloud/
  Package.swift
  Sources/SoftDeckCloud/{CloudBackup,CloudEncryption,CloudKeyVault,CloudOutbox}.swift
  Sources/SoftDeckCloud/{CloudPanel,CloudPanelModel,CloudTransport,LocalBackupSchedule}.swift
  Tests/SoftDeckCloudTests/CloudTests.swift
Packages/SoftDeckStorage/Sources/SoftDeckStorage/
  PortableWorkspace.swift
  ProfileDocument.swift
supabase/
  config.toml
  migrations/20261129000100_cloud_workspace.sql
  tests/softdeck_workspace.sql
Documentation/Cloud/
Documentation/PHASE_15_REPORT.md
README.md
CHANGELOG.md
```

`SoftDeckCloud` phụ thuộc `SoftDeckModels`, `SoftDeckSecurity` và `SoftDeckStorage`. Cả hai app dùng package mới. Các package cũ không tham chiếu ngược sang Cloud. Đồ thị 9 package không có vòng lặp. [Sơ đồ và tài liệu theo chủ đề](Cloud/README.md)

## Xác minh

Xcode 27.1 chạy build Debug và bộ kiểm thử ứng dụng. Chạy `Scripts/packages.sh verify` cho manifest, resolve, build và test từng package.

| Hạng mục | Kết quả |
| --- | --- |
| Manifest, resolve, build và Swift package tests | 150 kiểm thử trên 9 package, gồm 9 kiểm thử Cloud |
| macOS Debug | Build chạy được trong Xcode test runner. 10 unit và 5 UI test đạt, gồm smoke test Cloud trong Studio |
| iOS Debug | Build unsigned cho iPhone SDK và chạy trên iOS Simulator. 16 unit và 12 UI test đạt, gồm smoke test Cloud & Backup |
| SQL & RLS | Migration chạy trên PostgreSQL 18.7 tạm, không mở cổng. Kiểm tra owner, anonymous, chéo tài khoản, direct write, idempotency, sửa payload và revision cũ đạt với vai trò Auth mô phỏng |
| Mã hóa, khôi phục và offline | Test khôi phục khóa qua kho giả, từ chối khóa/metadata sai, retry sau khi mất ACK, xung đột giữ queue, nhập bản sao có Deck/thư mục/ảnh và retention đạt |
| SwiftLint, SwiftFormat, Swift 6 | 0 vi phạm và 0 tệp cần format. Không thấy chẩn đoán strict concurrency trong phần build đã kiểm tra |
| Accessibility và bản địa hóa | iOS smoke test tìm được control qua accessibility hierarchy. Cả hai catalog có đủ 56 khóa tiếng Việt và tiếng Anh của bảng Cloud. Chưa review VoiceOver toàn luồng |
| Supabase, ký và phần cứng | Chưa kiểm chứng trên dự án Supabase. Xcode thấy hồ sơ đã ghép của iPhone vật lý nhưng thiết bị hiện không khả dụng. Không áp dụng migration lên cloud và không cài bản Phase 15 lên thiết bị |

Hai privacy manifest khai báo dữ liệu của Cloud tùy chọn cho mục đích vận hành ứng dụng. Quét các tệp Phase 15 không tìm ra mẫu khóa riêng, khóa Supabase đặc quyền hay JWT nhúng.

[Ảnh màn hình iOS Simulator](Cloud/Screenshots/ios-cloud-backup.png) · [Ảnh màn hình macOS](Cloud/Screenshots/macos-cloud-backup.png)

Bộ Cloud fixture chạy trong khoảng 0,04–0,09 giây trên máy phát triển. Số này đo chín kiểm thử nhỏ với fixture, không đại diện cho upload, thời gian restore thư viện lớn hoặc mạng nhiều thiết bị.

## Giới hạn và bước kiểm chứng còn lại

Cần dự án Supabase phát triển riêng, migration đã duyệt, URL/publishable key, hai tài khoản thử và các bản đã ký. Chạy luồng Mac/iPhone từ đăng nhập tới upload, offline retry, tải về, khôi phục và kiểm tra cách ly qua API. Stack Supabase cục bộ hiện chỉ là đường thử SQL; giao diện app yêu cầu host dự án được quản lý. [Thiết lập Supabase](Cloud/SUPABASE_SETUP.md)

Realtime, Device Registry, khóa theo thiết bị và thu hồi, luân chuyển khóa, khôi phục có phê duyệt, bucket ảnh riêng, backup cloud có lịch sử, đồng bộ chi tiết và tự động, điều phối thay đổi LAN/cloud, refresh/reset/xóa tài khoản, diagnostics và hạn giữ receipt còn mở. Snapshot bị giới hạn 2 MiB plaintext. Người dùng phải tự giữ khóa; mất khóa đồng nghĩa không thể đọc bản sao tương ứng. Kiểm thử định lượng mạng, test thao tác VoiceOver đầy đủ và iPhone thật vẫn còn.

Khuyến nghị trước Phase 16 là hoàn thành đường kiểm thử từ đầu đến cuối trên dự án phát triển, sau đó chốt vòng đời thiết bị và các thao tác phục hồi/thu hồi khóa trước khi bật đồng bộ tự động.
