# PanicDiag — iOS Reset Counter & Panic Full Diagnostic App

Ứng dụng iOS gọn nhẹ, hoạt động **100% Offline**, dùng để đọc và chẩn đoán bệnh phần cứng / phần mềm từ các file nhật ký **`panic-full`** (`bug_type: 210`) và **`ResetCounter`** (`bug_type: 115`) trên iPhone / iPad.

## Điểm nổi bật

- **Tương thích rộng iOS 14.0 – iOS 27+** (hỗ trợ cả iPhone & iPad).
- **Không cần entitlements đặc biệt của TrollStore / Jailbreak**: Đọc file hoàn toàn qua **Files Picker** (`UIDocumentPickerViewController`), **Share / Open In** từ ứng dụng Cài đặt, hoặc **Dán nội dung log**.
- **Cài đặt linh hoạt**: Tương thích AltStore, SideStore, Sideloadly, ESign, Feather, LiveContainer, TrollStore hoặc ký trực tiếp qua Xcode.
- **Chẩn đoán 35+ chữ ký lỗi thực tế**:
  - Bệnh **khởi động lại mỗi 3 phút (3-Minute Reboot)**: `Prs0` / `0x800` (Cáp sạc), `mic1` / `0x40000` (Cáp sạc), `mic2` / `0x20000` / `0x100000` (Cáp nút nguồn / Flash), `TG0B` / `TG0V` (Cảm biến nhiệt Pin), `ALS` / `Prox` / `0x400000` (Cụm loa trong / Face ID).
  - **Phần cứng chuyên sâu**: Ổ cứng NAND (`ANS2` / `SART` / `NVMe`), Nguồn & Sạc (`SMC PANIC`, `PMIC`, `I2C0-3`, `SPMI`), `AOP PANIC`, Màn hình (`DCP PANIC` / `IOMFB`), Sóng (`Baseband` / `ICE` / `MAV`), Wi-Fi (`AppleBCMWLAN`), Camera (`ISP`), Âm thanh (`Audio Codec`), CPU/RAM (`SError` / `Machine Check`).
  - **Phân tích `ResetCounter`**: Đánh giá số lần reset, lý do sụt áp/quá nhiệt và đối chiếu với `panic-full`.
- **Phân tích gộp nhiều file (Batch Analysis)**: Chọn nhiều file cùng lúc để tìm lỗi lặp lại và đo chu kỳ sập nguồn trung bình.
- **Song ngữ Việt / Anh** (chuyển đổi nhanh ngay trong ứng dụng).

## Cách lấy file `panic-full` và `ResetCounter` trên iPhone / iPad

1. Mở **Cài đặt (Settings)** → **Quyền riêng tư & Bảo mật (Privacy & Security)**.
2. Chọn **Phân tích & Cải tiến (Analytics & Improvements)** → **Dữ liệu phân tích (Analytics Data)**.
3. Tìm các tệp bắt đầu bằng `panic-full-...` hoặc `ResetCounter-...`.
4. Mở tệp → bấm biểu tượng **Chia sẻ (Share)** ở góc trên bên phải → chọn **Lưu vào Tệp (Save to Files)** hoặc mở trực tiếp bằng **PanicDiag**.
5. Mở **PanicDiag** → bấm **Chọn file từ Tệp (Files Picker)** để chọn 1 hoặc nhiều file cùng lúc.

## Build tự động trên GitHub Actions

Dự án sử dụng **XcodeGen** (`project.yml`) và workflow [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml):

1. Push code lên GitHub (hoặc chạy thủ công từ tab **Actions → Build PanicDiag IPA → Run workflow**).
2. Workflow sẽ tự động:
   - Cài đặt `xcodegen` và sinh `PanicDiag.xcodeproj`.
   - Chạy Unit Tests (`PanicDiagTests`) trên iOS Simulator.
   - Build bản Release `iphoneos` không yêu cầu Apple Developer Certificate.
   - Đóng gói `PanicDiag.ipa` chuẩn (không gắn private entitlements) và upload lên Artifacts (tự động tạo Release khi push tag `v*`).
