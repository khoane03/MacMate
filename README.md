# MacMate

MacMate là ứng dụng thanh menu cho macOS, tập trung vào quản lý cửa sổ, Clipboard, phím tắt, cuộn chuột và mở Mission Control bằng tổ hợp chuột.

Hỗ trợ macOS 15 trở lên trên máy Mac dùng Apple Silicon hoặc Intel.

## Tính năng

- **Quản lý cửa sổ:** chuyển đổi cửa sổ bằng Alt-Tab, chia/căn giữa/phóng to cửa sổ và chuyển cửa sổ giữa các màn hình.
- **Clipboard:** lưu lịch sử sao chép, tìm kiếm, ghim mục, dán nhanh và mở Clipboard HUD bằng phím tắt.
- **Phím tắt:** tùy chỉnh tổ hợp phím cho các thao tác cửa sổ và Clipboard.
- **Chụp màn hình:** chụp màn hình chứa con trỏ hoặc vùng chọn, thêm nét vẽ, khung, mũi tên và chữ, cắt ảnh rồi lưu PNG.
- **Cuộn chuột:** bật cuộn mượt, chỉnh tốc độ/độ mượt và đảo chiều bánh xe cuộn của chuột ngoài không phải của Apple.
- **Mission Control:** bấm đồng thời hai nút trên cùng một chuột ngoài không phải của Apple. Trackpad và chuột Apple dùng thao tác mặc định của macOS.

## Cài đặt

1. Trong mục **Assets** của [GitHub Releases](https://github.com/khoane03/MacMate/releases), tải file `MacMate-X.Y.Z.zip`.
2. Giải nén, kéo `MacMate.app` vào thư mục **Applications**.
3. Mở ứng dụng từ Applications. MacMate chạy trên thanh menu, không hiện biểu tượng trong Dock.

**Lưu ý:** Không tải các mục **Source code (zip)** hoặc **Source code (tar.gz)**. Đây là mã nguồn GitHub tự tạo, không phải ứng dụng để cài đặt.

Nếu macOS cảnh báo ứng dụng tải từ Internet, mở **System Settings → Privacy & Security** và chọn **Open Anyway** sau lần thử mở ứng dụng đầu tiên. Bạn cũng có thể Control-click `MacMate.app`, chọn **Open**, rồi xác nhận. Không cần tắt Gatekeeper.

## Quyền macOS

- **Trợ năng (Accessibility):** cần cho phím tắt toàn cục, quản lý cửa sổ, cuộn chuột và tổ hợp chuột mở Mission Control.
- **Ghi màn hình (Screen Recording):** cần để chụp ảnh màn hình và hiển thị ảnh xem trước cửa sổ trong trình chuyển đổi Alt-Tab. MacMate chỉ chụp ảnh tĩnh.

Cấp hoặc thay đổi quyền trong **System Settings → Privacy & Security**. MacMate kiểm tra và yêu cầu quyền Trợ năng khi cần.

Trong tab **Chụp ảnh**, bạn có thể chạy lệnh chụp trực tiếp hoặc gán phím tắt riêng cho từng chế độ. **Lưu PNG** dùng thư mục đã chọn (mặc định là Pictures), còn **Lưu thành…** cho phép chọn tên và vị trí của từng ảnh.

Để dùng **Tải lên Cloudinary**, tạo một upload preset riêng ở chế độ **Unsigned** trong Cloudinary Console, giới hạn định dạng thành **PNG** và bật **Disallow public ID**. Nhập **Cloud name** và tên preset vào **Chụp ảnh → Cloudinary**. MacMate lưu cấu hình trên máy trong Keychain.

Khi tải ảnh lên thành công, MacMate sao chép liên kết HTTPS trực tiếp. Với preset công khai, ai có liên kết đều xem được ảnh. [Tài liệu Cloudinary Upload Presets](https://cloudinary.com/documentation/upload_presets)

## Cập nhật

MacMate hiện không cập nhật tự động trong ứng dụng. Tải phiên bản mới từ [GitHub Releases](https://github.com/khoane03/MacMate/releases) và thay `MacMate.app` cũ trong Applications.
