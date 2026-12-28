# MacMate

MacMate là ứng dụng mã nguồn mở trên thanh menu macOS để quản lý cửa sổ, xem lịch sử Clipboard, chụp màn hình và tùy chỉnh phím tắt, chuột ngoài.

Hỗ trợ macOS 15 trở lên trên máy Mac dùng Apple Silicon hoặc Intel.

## Tính năng

- **Quản lý cửa sổ:** chuyển đổi cửa sổ bằng Alt-Tab, chia/căn giữa/phóng to cửa sổ và chuyển cửa sổ giữa các màn hình.
- **Clipboard:** lưu lịch sử sao chép, tìm kiếm, ghim mục, dán nhanh và mở Clipboard HUD bằng phím tắt.
- **Phím tắt:** tùy chỉnh tổ hợp phím cho cửa sổ, Clipboard và hai chế độ chụp màn hình. Dùng nút bánh răng **Cấu hình** để khôi phục phím tắt mặc định.
- **Chụp màn hình:** chụp màn hình chứa con trỏ hoặc kéo để chọn vùng. Trình chỉnh sửa mở ngay phía trước các ứng dụng đang dùng.
- **Chỉnh sửa và chia sẻ ảnh:** vẽ, thêm khung, mũi tên hoặc chữ, cắt ảnh, sao chép vào Clipboard, lưu PNG, bỏ ảnh đang mở hoặc tải lên Cloudinary.
- **Chỉ số hệ thống:** xem CPU, RAM và nhiệt độ CPU ở đầu menu. RAM hiển thị theo tỷ lệ **Memory Used / Physical Memory** của Activity Monitor. Nhiệt độ hiển thị khi MacMate đọc được cảm biến.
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

Mở nút bánh răng **Cấu hình → Quyền macOS** để xem trạng thái, mở phần cấp quyền trong **System Settings → Privacy & Security** hoặc bấm **Kiểm tra lại**.

## Chụp và chia sẻ ảnh

Trong tab **Chụp ảnh**, bạn có thể chạy lệnh chụp trực tiếp hoặc gán phím tắt riêng cho từng chế độ. **Lưu PNG** dùng thư mục đã chọn (mặc định là Pictures). **Lưu thành…** cho phép chọn tên và vị trí của từng ảnh. Cửa sổ chỉnh sửa tự đóng sau khi sao chép ảnh hoặc lưu thành công.

Để dùng **Tải lên Cloudinary**, tạo một upload preset riêng ở chế độ **Unsigned** trong Cloudinary Console, giới hạn định dạng thành **PNG** và bật **Disallow public ID**. Nhập **Cloud name** và tên preset vào **Cấu hình → Cloudinary**. MacMate lưu cấu hình trên máy trong Keychain.

Khi tải ảnh lên thành công, MacMate sao chép liên kết HTTPS nếu Clipboard chưa thay đổi trong lúc tải. Bạn cũng có thể sao chép lại liên kết từ trình chỉnh sửa. Với preset công khai, ai có liên kết đều xem được ảnh. [Tài liệu Cloudinary Upload Presets](https://cloudinary.com/documentation/upload_presets)

## Cập nhật

Bấm biểu tượng mũi tên vòng ở cuối menu để kiểm tra phiên bản trên GitHub. Khi có bản mới, mở liên kết trong menu, tải ZIP trong phần **Assets** và thay `MacMate.app` cũ trong Applications. [GitHub Releases](https://github.com/khoane03/MacMate/releases)

## Mã nguồn và giấy phép

Hai biểu tượng còn lại ở cuối menu mở mã nguồn và giấy phép MIT. [Mã nguồn MacMate](https://github.com/khoane03/MacMate) · [Giấy phép MIT](LICENSE)
