# Cài đặt SoftDeck v1.0.0

- **Android**. Dùng APK Debug đã ký để thử trên điện thoại. Có thể cài bằng `adb install -r <apk>` nếu đã bật USB debugging. Bản nâng cấp phải cùng package ID và chữ ký. APK Release chưa ký cần được ký bằng khóa phát hành. AAB là đầu vào để sinh APK.
- **iPhone và iPad**. IPA chưa ký cần được ký và cấp provisioning hợp lệ. Tệp Simulator chỉ chạy trong CoreSimulator.
- **macOS**. Mở DMG rồi sao chép app vào vị trí thử nghiệm. PKG cài vào Applications và có thể yêu cầu quyền quản trị. Xem trạng thái chữ ký và notarization trong manifest.
- **Windows**. Chọn đúng kiến trúc x64 hoặc ARM64. Nếu có Setup EXE đã kiểm tra, chạy với tài khoản đang dùng. Với bản ZIP, giải nén đầy đủ rồi mở `SoftDeck.Windows.exe`.

Đối chiếu SHA-256 trước khi cài. Khi hệ điều hành yêu cầu xác minh nhà phát hành, thực hiện theo chính sách hiện hành. [Hướng dẫn bắt đầu](QUICK_START_GUIDE.md).
