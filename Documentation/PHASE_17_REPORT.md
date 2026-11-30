# Phase 17 — Security & Testing · 0.17.0

**Phase 17 hoàn thành một phần. Chưa đủ điều kiện phát hành.** Kiểm tra diễn ra ngày 29/11/2026 trên Mac Apple Silicon, Xcode 27.1, .NET SDK 10.0.404 và PostgreSQL 18.7 chạy trong container cục bộ. Không kiểm thử tấn công bên thứ ba, dùng tài khoản production, phát hành hay triển khai bên ngoài môi trường thử đã được cấp quyền.

## Audit và hiện trạng Phase 01–16

Repository chưa có commit đầu tiên. Audit dùng manifest, tests, cấu hình ký, privacy manifests, migration, workflow, artifact và mã nguồn hiện tại. Không suy ra tính năng hoạt động từ tên Phase. Cả hai Apple Debug baseline build qua. Baseline đạt 152 bài Swift package và 10 bài .NET portable.

| Phase | Hiện trạng được rà soát |
| --- | --- |
| 01–02 | Xcode workspace, composition, chín Swift package và mô hình/contract hạ tầng hiện có |
| 03–04 | Design system và iOS/iPadOS shell chạy với thư viện cục bộ. Kiểm tra accessibility trên thiết bị còn thiếu |
| 05 | Native Mac Agent, Dashboard, registry và lifecycle đã có. Signing/entitlement thực tế phụ thuộc bản build |
| 06–07 | Bonjour, TLS đã pin, ký P-256 theo role và WSS có kiểm thử loopback. Production vẫn tắt. Phiên LAN iPhone 0.17.0 với Mac Agent 0.15.0 đã xác thực. Cặp cùng 0.17.0 còn mở |
| 08 | Mac audio qua grant từng phiên đã có. Các nút Windows hoạt động cục bộ theo thiết kế và runtime còn chưa kiểm tra |
| 09–10 | Editor và workspace profile/folder có tự động hóa. Chuyển theo app Mac và thao tác editor đầy đủ vẫn cần thiết bị |
| 11 | Macro có dry run, giới hạn và kiểm tra effect. Remote macro và soak cần thêm bằng chứng |
| 12 | HTTP/AI có URL review, credential scope và giới hạn response. Provider live, chính sách DNS và chi phí còn mở |
| 13 | Plugin khai báo có ký và phân quyền trong host. Native host đa nền tảng và tích hợp provider còn mở |
| 14 | Mac Studio, persistence và LAN read có grant. Đồng bộ hai chiều chưa triển khai |
| 15 | Backup mã hóa, restore và Supabase RPC có fixture. Hosted RLS và phiên cloud chưa nghiệm thu |
| 16 | Windows ARM64/x64 đóng gói tự chứa. WPF local, kiểm thử runtime, pairing và đích Windows trên iOS vẫn mở |

Xem [lượt nghiệm thu phần cứng trước](PHASE_09_16_ACCEPTANCE.md) và [sơ đồ kiến trúc](Security/SECURITY_ARCHITECTURE.md).

## Phát hiện và thay đổi

- Tách Keychain và lịch sao lưu tự động khỏi macOS Studio test. Tách tùy chọn tự kết nối, reconnect, máy đích và tên ghép đôi của iOS theo suite XCTest. Luồng thường tiếp tục dùng kho hiện tại.
- Giới hạn dữ liệu định danh trước khi decode. Kiểm tra kích thước, ID, khóa công khai trùng lặp và pin trong bản ghi tin cậy. Một lần kiểm tra trust đang chờ I/O bị từ chối khi có thu hồi xen giữa.
- iOS có **Settings → Security Center**. macOS có mục **Security Center** trong **Diagnostics**, dùng session và health hiện tại, truy cập quản lý thiết bị/quyền/log và ghi sự kiện dừng khẩn cấp. Preview chẩn đoán cố định nội dung trước khi người dùng sao chép. Report chỉ dùng nhãn health cố định và trường giới hạn.
- Thêm script chạy kiểm thử, quét bí mật, dependency, SBOM tối thiểu và chặn release. Apple CI chạy gate cục bộ, Windows CI chạy test trước publish. Các action được ghim vào commit upstream. Không có hosted workflow run trong lượt này.
- Không phát hiện thông tin dạng khóa riêng/APIs trong lần quét đã chạy. Canary giả bị chặn và tool chỉ in đường dẫn, dòng và mã quy tắc. Đây là scan dạng mẫu trên tệp văn bản hiện có. Không có lịch sử Git để quét.
- Rủi ro còn mở gồm DNS preflight tách khỏi kết nối thực của URLSession, kiểm tra runtime LAN cùng quyền phiên, kiểm tra phân quyền trên cloud đã cấu hình, runtime Windows và rà soát privacy trước phát hành. Không có kết luận về lỗ hổng Critical đã tái hiện.

[Threat model](Security/THREAT_MODEL.md) · [Phát hiện và trạng thái khắc phục](Security/REMEDIATION_REGISTER.md) · [Ma trận phân quyền](Security/AUTHORIZATION_MATRIX.md) · [Security Center](Security/SECURITY_CENTER.md).

## Kết quả kiểm tra

| Hạng mục | Phân loại và kết quả |
| --- | --- |
| Swift packages | 155/155 qua, gồm hai bài hồi quy trust và 256 khung sai định dạng trong một ca giới hạn |
| Apple Debug và Release | Build qua cho iOS Simulator và macOS. Có Debug ký cho iPhone và Mac. Mac Agent 0.17.0 qua codesign --verify --strict, có nhóm Keychain và profile |
| iPhone 14 Pro Max, iOS 27.0.1 | 17 unit và 1 UI test Security Center qua. Thiết bị thật, kho thử riêng |
| iPhone Simulator | 17 unit qua. Đủ 12 ca UI hồi quy qua ở hai lượt. iPhone 17 qua sáu ca rồi XCTest kẹt ở relaunch. Sáu ca còn lại qua trên iPhone 13 mini Simulator |
| iPad Pro Simulator | Smoke test Security Center qua trên iPad Pro 13-inch Simulator. Chưa có iPad thật |
| macOS unit | 10/10 qua, gồm canary chẩn đoán |
| macOS UI | 4/5 qua ở lượt đầy đủ. Ca Studio Cloud lỗi thao tác menu XCTest ở lượt đầu và đã qua khi chạy riêng |
| Windows portable | 10/10 qua |
| Windows Release ARM64 và x64 | Cả hai publish từ Mac và qua kiểm tra PE, thành phần runtime và ZIP. Runtime VM và x64 native chưa chạy |
| SQL RLS/RPC | Qua bằng PostgreSQL 18.7 trong container tạm không có mạng, với JWT claims và hai vai trò/tài khoản thử. Không có kết quả trên Supabase hosted |
| Secret scan và static analysis | Canary qua, không in giá trị. SwiftLint và SwiftFormat qua |
| Release gate | Chặn đúng các mục đang mở trong register. Không deploy |
| Dependency | Không có Swift dependency từ xa hoặc PackageReference của ứng dụng Windows. Restore NuGet với audit hoạt động khi có quyền truy cập nguồn. [SBOM](../dist/softdeck-source-sbom.cdx.json) là inventory cấu phần source và restore metadata có sẵn |
| Device/permission manual | Dashboard Mac Agent 0.15.0 đã hiện Connected và 1 phiên với iPhone 0.17.0, báo Connection verified và một mẫu latency 3 ms. Tại thời điểm đó grant âm thanh và chia sẻ app đều tắt. Tôi giữ Agent cũ để tránh ngắt phiên. Lần kiểm tra socket sau đó không còn kết nối established. Cặp cùng 0.17.0, grant/revoke, VoiceOver/Switch Control, HTTPS thực và Windows native còn mở |
| Coverage, soak | Chưa đo toàn hệ thống hoặc chạy soak đủ dài. Không tính các mục này là đã qua |

Hai phép đo trên Mac Debug trong một lần chạy với fixture cho kết quả 100 lượt đọc summary của 17 Deck trong 6,90 ms và 100 lượt diff Deck 1.024 ô trong 244,02 ms. Các số này chỉ đo logic trong bộ nhớ. Một mẫu heartbeat LAN 3 ms được quan sát trên phiên iPhone 0.17.0 với Agent 0.15.0. Chưa đo p95 LAN, idle CPU hoặc time-to-ready trên thiết bị.

| ZIP tự chứa | SHA-256 |
| --- | --- |
| `dist/windows-arm64/SoftDeck-Windows-0.17.0-arm64.zip` | `1fd6105939153d7ea4449815acd7fa26e371689b172f202c1d718a385ab899d1` |
| `dist/windows-x64/SoftDeck-Windows-0.17.0-x64.zip` | `56f89401b2bd6847ca45b9a06f990d2e0dbdf8db6891418eef6bf58fbe3443a4` |

## Lệnh kiểm chứng

```text
Scripts/packages.sh verify
Scripts/build.sh all Debug
Scripts/build.sh all Release
Scripts/test-protocol.sh
Scripts/test-security.sh
Scripts/test-performance.sh
Scripts/audit-dependencies.sh --advisories
Scripts/quality-gate.sh --release
Scripts/build-windows.sh arm64
Scripts/build-windows.sh x64
```

Xcode chạy XCTest trên hai simulator, iPhone vật lý và macOS. Các test storage hoặc trust dùng dữ liệu tổng hợp. Các quy tắc SQL được chạy với `psql -v ON_ERROR_STOP=1` bằng migration và test trong `supabase/`.

## Phạm vi mã và tài liệu

- iOS composition, Devices, Settings, localization và XCTest.
- macOS composition, Studio backup, Dashboard, diagnostics, menu, localization và tests.
- Pairing trust và identity, networking regression fixtures, Cloud scheduling guard.
- Phiên bản Apple và Windows, hai workflow CI, các script bảo mật/kiểm thử, [hướng dẫn test](Testing/README.md) và [tài liệu bảo mật](Security/README.md).
- Không thay migration Supabase, giao thức dây hoặc cơ chế xác thực.

## Điều kiện cần trước Phase 18

Kiểm tra cặp iPhone–Mac ký đúng trên LAN, xác thực, grant, deny, thu hồi và reconnect. Xác minh quyết định chính sách địa chỉ tại transport HTTP. Chạy bộ cloud trên dự án thử được cấp quyền với hai tài khoản. Kiểm tra ZIP trên Windows ARM64 và x64 native, ký và installer riêng. Hoàn tất bảo mật phân phối, privacy, số đo thiết bị và soak. [Register phát hành](Testing/release-blockers.tsv) · [Quy trình chạy VM](Windows/VM_TESTING.md).
