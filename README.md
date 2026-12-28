# MacMate

MacMate là ứng dụng mã nguồn mở trên thanh menu macOS để quản lý cửa sổ, xem lịch sử Clipboard, chụp màn hình, dọn dẹp tệp và tùy chỉnh phím tắt, chuột ngoài.

Hỗ trợ macOS 15 trở lên trên máy Mac dùng Apple Silicon hoặc Intel.

## Tính năng

- **Quản lý cửa sổ:** chuyển đổi cửa sổ bằng Alt-Tab, chia/căn giữa/phóng to cửa sổ và chuyển cửa sổ giữa các màn hình.
- **Clipboard:** lưu lịch sử sao chép, tìm kiếm, ghim mục, dán nhanh và mở Clipboard HUD bằng phím tắt.
- **Phím tắt:** tùy chỉnh tổ hợp phím cho cửa sổ, Clipboard và hai chế độ chụp màn hình. Dùng nút bánh răng **Cấu hình** để khôi phục phím tắt mặc định.
- **Bộ gõ tiếng Việt:** chọn Simple Telex của macOS hoặc gõ trực tiếp bằng Dấu, có phím tắt chuyển Việt/Anh và danh sách ứng dụng loại trừ.
- **Chụp màn hình:** chụp màn hình chứa con trỏ hoặc kéo để chọn vùng. Trình chỉnh sửa mở ngay phía trước các ứng dụng đang dùng.
- **Chỉnh sửa và chia sẻ ảnh:** vẽ, thêm khung, mũi tên hoặc chữ, cắt ảnh, sao chép vào Clipboard, lưu PNG, bỏ ảnh đang mở hoặc tải lên Cloudinary.
- **Dọn dẹp** cho phép gỡ ứng dụng, tìm cache của công cụ AI, dọn rác macOS trong thư mục người dùng và kiểm tra Thùng rác trước khi xóa.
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

- **Trợ năng (Accessibility):** cần cho phím tắt toàn cục (bao gồm chuyển Việt/Anh), quản lý cửa sổ, cuộn chuột và tổ hợp chuột mở Mission Control.
- **Ghi màn hình (Screen Recording):** cần để chụp ảnh màn hình và hiển thị ảnh xem trước cửa sổ trong trình chuyển đổi Alt-Tab. MacMate chỉ chụp ảnh tĩnh.
- **Truy cập toàn bộ ổ đĩa (Full Disk Access)** có thể cần để đọc Thùng rác và các vị trí dữ liệu được macOS bảo vệ. Nếu quét Thùng rác báo thiếu quyền, bấm **Mở cài đặt quyền**, bật MacMate trong **System Settings → Privacy & Security → Full Disk Access**, rồi mở lại ứng dụng.
- **Quản lý ứng dụng (App Management)** có thể cần để gỡ ứng dụng khác. Nếu macOS chặn khi gỡ app, kiểm tra mục này trong **System Settings → Privacy & Security**.

Mở nút bánh răng **Cấu hình → Quyền macOS** để xem trạng thái Trợ năng, Ghi màn hình và Truy cập Thùng rác, mở phần cấp quyền trong **System Settings → Privacy & Security** hoặc bấm **Kiểm tra lại**.

## Bộ gõ tiếng Việt

Mở tab **Bộ gõ**, chọn **Simple Telex (UniKey)** hoặc **Gõ trực tiếp (Dấu)**, rồi bật **Bật tiếng Việt**. Simple Telex là nguồn nhập có sẵn của macOS. Chế độ gõ trực tiếp sử dụng Dấu như một nguồn nhập macOS riêng. Nếu chưa cài, bấm **Thiết lập bộ gõ Dấu…**. [UniKey trên macOS và iOS](https://www.unikey.org/apple.html) · [Dấu](https://github.com/codefastlabs/dau)

Phím tắt **Chuyển Việt/Anh** đổi giữa bộ gõ đã chọn và bố cục ASCII gần nhất, chẳng hạn **ABC**. Bạn có thể gán phím trong tab **Bộ gõ** và cấp quyền tại **Cấu hình → Quyền macOS → Trợ năng** để dùng phím tắt toàn cục.

Trong **Ứng dụng loại trừ**, chọn **Thêm ứng dụng…** để MacMate tạm chuyển sang bố cục ASCII khi mở app đó. **iPhone Mirroring** có sẵn trong danh sách mặc định. Thêm và chọn bàn phím **Tiếng Việt** trên iPhone để iOS xử lý các phím nhận từ Mac.

## Dọn dẹp

Mở **Dọn dẹp** từ biểu tượng MacMate trên thanh menu, rồi chọn chế độ phù hợp.

- **Gỡ app** xóa vĩnh viễn ứng dụng và dữ liệu đi kèm đã chọn ngay tại vị trí hiện tại. Cache được chọn sẵn. Bạn có thể chọn thêm hồ sơ hoặc dữ liệu ứng dụng. Với app thuộc sở hữu hệ thống, MacMate mở vị trí của ứng dụng trong Finder để bạn nhấn **⌥⌘⌫** và xác nhận xóa ngay.
- Khi gỡ app, chọn **Đặt lại quyền riêng tư** để xóa các quyết định cấp quyền macOS (TCC) đã lưu cho ứng dụng trong tài khoản hiện tại. Tùy chọn này chỉ có khi MacMate tìm thấy một bản cài của ứng dụng. [Tài liệu về đặt lại quyền của Apple](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos)
- **Cache AI** tìm cache tại các vị trí đã biết của ChatGPT, Codex, Claude, Cursor, Windsurf và GitHub Copilot. Các mục bạn chọn sẽ được chuyển vào Thùng rác.
- **Rác hệ thống** tìm cache macOS đã biết và báo cáo chẩn đoán cũ hơn 7 ngày trong thư mục người dùng. Bạn chọn từng mục cần chuyển vào Thùng rác.
- **Thùng rác** quét `~/.Trash` của tài khoản hiện tại. Kiểm tra danh sách và xác nhận trước khi xóa vĩnh viễn. Nếu nội dung một thư mục thay đổi sau khi quét, hãy quét lại trước khi xóa. Tệp thêm sau lần quét được giữ lại.

MacMate giới hạn thao tác ở các vị trí được phép, giữ lại tệp được macOS bảo vệ và giữ nguyên đích của liên kết tượng trưng khi xóa. Dung lượng hiển thị là tổng kích thước tệp ước tính của các mục đã chọn.

## Chụp và chia sẻ ảnh

Trong tab **Chụp ảnh**, bạn có thể chạy lệnh chụp trực tiếp hoặc gán phím tắt riêng cho từng chế độ. **Lưu PNG** dùng thư mục đã chọn (mặc định là Pictures). **Lưu thành…** cho phép chọn tên và vị trí của từng ảnh. Cửa sổ chỉnh sửa tự đóng sau khi sao chép ảnh hoặc lưu thành công.

Để dùng **Tải lên Cloudinary**, tạo một upload preset riêng ở chế độ **Unsigned** trong Cloudinary Console, giới hạn định dạng thành **PNG** và bật **Disallow public ID**. Nhập **Cloud name** và tên preset vào **Cấu hình → Cloudinary**. MacMate lưu cấu hình trên máy trong Keychain.

Khi tải ảnh lên thành công, MacMate sao chép liên kết HTTPS nếu Clipboard chưa thay đổi trong lúc tải. Bạn cũng có thể sao chép lại liên kết từ trình chỉnh sửa. Với preset công khai, ai có liên kết đều xem được ảnh. [Tài liệu Cloudinary Upload Presets](https://cloudinary.com/documentation/upload_presets)

## Cập nhật

Bấm biểu tượng mũi tên vòng ở cuối menu để kiểm tra phiên bản trên GitHub. Khi có bản mới, mở liên kết trong menu, tải ZIP trong phần **Assets** và thay `MacMate.app` cũ trong Applications. [GitHub Releases](https://github.com/khoane03/MacMate/releases)

## Mã nguồn và giấy phép

Hai biểu tượng còn lại ở cuối menu mở mã nguồn và giấy phép MIT. [Mã nguồn MacMate](https://github.com/khoane03/MacMate) · [Giấy phép MIT](LICENSE)
