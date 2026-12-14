![Smart ToDo Hero Banner](./assets/readme/promo_hero.png)

<div align="center">

# Smart ToDo

**Ứng dụng quản lý Lịch trình, Công việc, Ghi chú & Không gian làm việc nhóm thông minh**

![Version](https://img.shields.io/badge/Version-2.2.2-16A34A?style=for-the-badge)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![.NET](https://img.shields.io/badge/.NET-10.0-512BD4?style=for-the-badge&logo=dotnet&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)

[Tải bản mới nhất (APK)](https://github.com/tomhum07/Smart-ToDo/releases/latest) · [Tính năng](#tính-năng-nổi-bật) · [Ảnh thực tế](#ảnh-chụp-màn-hình-thực-tế) · [Hướng dẫn sử dụng](#hướng-dẫn-sử-dụng) · [Chạy mã nguồn](#cài-đặt-cho-nhà-phát-triển)

</div>

---

## Giới thiệu dự án

**Smart ToDo** là ứng dụng quản lý thời gian và công việc cá nhân kết hợp làm việc nhóm, được xây dựng theo triết lý **Offline-First** (hoạt động mượt mà ngay cả khi không có mạng, tự động đồng bộ 2 chiều khi kết nối lại).

Ứng dụng kết hợp giao diện hiện đại lấy cảm hứng từ **shadcn/ui** với chế độ **AMOLED Dark Mode** (`#000000`), giúp bạn gom gọn toàn bộ lịch trình, đầu việc con, ghi chú đính kèm ảnh và không gian làm việc chung trong một trải nghiệm tối giản, nhanh chóng.

---

## Tính năng nổi bật

![Smart ToDo Real UI Showcase](./assets/readme/promo_features.png)

- **Lịch & Công việc hợp nhất (Cha → Con):** Tạo lịch trình theo ngày/giờ và quản lý danh sách việc nhỏ ngay bên trong (`+ Thêm việc nhỏ`), hỗ trợ phân loại danh mục (*Công việc, Cá nhân, Học tập, Gia đình, Khác*), 3 mức ưu tiên (*Cao / Trung bình / Thấp*), cảnh báo deadline theo thời gian thực và tự động hiển thị ngày lễ Việt Nam.
- **Không gian làm việc chung (Shared Workspaces):** Chuyển nhanh giữa *Không gian Cá nhân* và *Nhóm*; tạo mã mời (Invite Code), theo dõi trạng thái *Live*, lọc *Tất cả việc nhóm / Chỉ việc của tôi*, giao việc và chia sẻ lịch trình chung.
- **Ghi chú trực quan (Smart Notes):** Lưới thẻ 2 cột với 7 màu pastel nổi bật, hỗ trợ đính kèm nhiều hình ảnh lưu trữ đám mây và xem ảnh toàn màn hình.
- **Thống kê trực quan (Dashboard):** Theo dõi tỷ lệ hoàn thành công việc và hiệu suất cá nhân trong một màn hình tổng quan.
- **Offline-First & Đồng bộ thời gian thực:** Lưu cục bộ bằng SQLite (`sqflite`) giúp mở app tức thì, đồng bộ 2 chiều qua Firebase Realtime Database và nhận thông báo đẩy (FCM) ngay cả khi tắt app.
- **Cá nhân hóa giao diện:** Hỗ trợ 6 bảng màu chủ đạo (*Zinc, Xanh dương, Xanh lá, Hồng đỏ, Cam, Tím*), chuyển đổi 1 chạm giữa chế độ Sáng / Tối AMOLED và hiệu ứng chủ đề theo mùa.
- **Tự động cập nhật APK:** Ứng dụng tự kiểm tra bản phát hành mới nhất trên GitHub Releases, chọn đúng kiến trúc CPU (`arm64-v8a`, `armeabi-v7a`, `x86_64`) và cài đặt trực tiếp trong app.

---

## Ảnh chụp màn hình thực tế

| Lịch & Công việc (Dark) | Lịch & Công việc (Light) | Không gian Nhóm | Ghi chú & Ảnh |
| :---: | :---: | :---: | :---: |
| <img src="./assets/readme/screen_schedule_dark.png" width="210" alt="Lịch & Việc Dark Mode" /> | <img src="./assets/readme/screen_schedule_light.png" width="210" alt="Lịch & Việc Light Mode" /> | <img src="./assets/readme/screen_workspace.png" width="210" alt="Không gian Nhóm" /> | <img src="./assets/readme/screen_notes.png" width="210" alt="Ghi chú & Ảnh" /> |

---

## Cách tải & Cài đặt (Dành cho người dùng Android)

![Smart ToDo Download Banner](./assets/readme/promo_download.png)

### Bước 1: Tải file cài đặt (APK)
1. Truy cập trang **[GitHub Releases mới nhất](https://github.com/tomhum07/Smart-ToDo/releases/latest)**.
2. Trong mục **Assets**, tải về file `.apk` phù hợp với điện thoại của bạn:
   - **Đa số điện thoại Android đời mới (khuyên dùng):** `app-arm64-v8a-release.apk`
   - **Điện thoại Android đời cũ (32-bit):** `app-armeabi-v7a-release.apk`
   - **Hoặc chọn file bản chung (Universal APK)** nếu không rõ cấu hình máy.

### Bước 2: Cài đặt trên Android
1. Mở file `.apk` vừa tải trong trình quản lý tệp hoặc trình duyệt.
2. Nếu Android yêu cầu quyền bảo mật, chọn **Cài đặt** → bật **Cho phép cài đặt ứng dụng không rõ nguồn gốc** (*Install unknown apps*).
3. Nhấn **Cài đặt (Install)** và mở **Smart ToDo**.

### Bước 3: Cập nhật phiên bản mới
Bạn **không cần tải tay lại từ GitHub** cho các phiên bản sau — Smart ToDo sẽ tự động kiểm tra bản mới mỗi khi mở ứng dụng (hoặc kiểm tra thủ công trong mục **Hồ sơ**) và tự tải, cài đặt trực tiếp.

---

## Hướng dẫn sử dụng

### 1. Đăng nhập hoặc dùng ngay chế độ Khách
- **Đăng nhập Google / Email:** Tự động đồng bộ toàn bộ dữ liệu lên đám mây, sử dụng đa thiết bị và tham gia Không gian làm việc chung.
- **Dùng chế độ Khách (Offline):** Sử dụng ngay không cần tài khoản, dữ liệu lưu an toàn trên máy.

### 2. Quản lý Lịch & Công việc (Tab 1)
- Nhấn nút **`+`** để tạo mới **Lịch trình** hoặc **Công việc lẻ**.
- Chọn mức độ ưu tiên (**Cao / Trung bình / Thấp**), danh mục, địa điểm, hạn chót và thêm các đầu việc con (`+ Thêm việc nhỏ`) ngay trong lịch trình.
- Chạm biểu tượng **Mặt trời / Mặt trăng** ở góc trên bên phải để chuyển nhanh chế độ **Sáng / Tối AMOLED**.

### 3. Làm việc nhóm với Shared Workspace
- Chạm thanh chọn **Không gian Cá nhân** ở đầu màn hình để chuyển sang **Nhóm** hoặc tạo nhóm mới.
- Chia sẻ **Mã mời** (ví dụ `GQY9UA`) để mời thành viên tham gia; dùng bộ lọc **Tất cả việc nhóm** / **Chỉ việc của tôi** và nút **`+ Giao việc`** để phân công trực tiếp.

### 4. Ghi chú & Đính kèm ảnh (Tab 2)
- Tạo ghi chú nhanh, chọn 1 trong 7 màu nền pastel để phân loại trực quan.
- Đính kèm nhiều hình ảnh từ camera hoặc thư viện; nhấn vào ảnh trong ghi chú để xem toàn màn hình.

### 5. Theo dõi tiến độ & Tùy biến giao diện (Tab 3 & Tab 4)
- **Tab Thống kê:** Xem tổng quan số việc đã hoàn thành, đang chờ và sắp đến hạn.
- **Tab Hồ sơ:** Đổi 1 trong 6 bảng màu chủ đạo, quản lý thông báo nhắc việc và kiểm tra cập nhật ứng dụng.

---

## Công nghệ sử dụng

| Thành phần | Công nghệ |
| :--- | :--- |
| **Mobile App** | Flutter (Dart `^3.13.5`), `shadcn_ui`, `provider`, `sqflite` |
| **Cloud & Auth** | Firebase Auth (Google & Email), Firebase Realtime Database, Firebase Cloud Messaging (FCM) |
| **Lưu trữ ảnh** | Supabase Storage (`note-images` bucket) |
| **Backend API** | ASP.NET Core (.NET 10), Entity Framework Core (SQLite / PostgreSQL), Firebase Admin SDK, Docker |
| **Tiện ích khác** | Nager.Date Public Holidays API (Ngày lễ VN), GitHub Releases Auto-Update |

---

## Cài đặt cho nhà phát triển

### 1. Clone dự án
```bash
git clone https://github.com/tomhum07/Smart-ToDo.git
cd Smart-ToDo
```

### 2. Chạy ứng dụng Flutter
```bash
flutter pub get
flutter run --dart-define-from-file=.env.json
```

> **Lưu ý cấu hình `.env.json`:** Tạo file `.env.json` ở thư mục gốc với các biến môi trường cần thiết:
> ```json
> {
>   "SUPABASE_URL": "https://your-project.supabase.co",
>   "SUPABASE_ANON_KEY": "your-anon-key",
>   "DOTNET_API_URL": "https://your-backend-url.onrender.com"
> }
> ```

### 3. Chạy Backend API (.NET 10) *(Tùy chọn)*
```bash
cd backend_api
dotnet restore
dotnet run
```

### 4. Build APK phát hành
```bash
flutter build apk --split-per-abi --dart-define-from-file=.env.json
```

---

<div align="center">
  Phát triển bởi <a href="https://github.com/tomhum07">tomhum07</a> · Nếu thấy hữu ích, hãy tặng dự án một ⭐ nhé!
</div>
