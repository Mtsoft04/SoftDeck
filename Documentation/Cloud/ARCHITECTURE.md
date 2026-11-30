# Kiến trúc

SwiftUI Cloud & Backup gọi SoftDeckCloud. SwiftDataLibrary xuất và nhập cấu hình qua SoftDeckStorage. SoftDeckSecurity cung cấp kho khóa. CloudProvider tách giao dịch khỏi HTTPS. Giao diện và các phần mạng LAN giữ các điểm vào riêng.

```mermaid
flowchart LR
    UI["iOS Settings / macOS Studio"] --> C["SoftDeckCloud"]
    C --> S["SoftDeckStorage / SwiftData"]
    C --> K["SoftDeckSecurity / Keychain"]
    C --> F["Tệp sao lưu và outbox mã hóa"]
    C --> P["Supabase Auth và Data API"]
    P --> D["PostgreSQL RLS và RPC"]
```
