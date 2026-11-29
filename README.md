NOTETOGETHER
===========

1. Thông tin dự án
=================
Ứng dụng quản lý ghi chú NoteTogether — môn học 503107.
Một Flutter project dùng chung cho Web và Android.

MSSV     | Họ tên          | GitHub username
523K0006 | Nguyễn Bá Hùng  | bahungTDTU
523K0014 | Nguyễn Bảo Long | Long-D176

Họ tên đối chiếu từ docs/TEAM_CONTRIBUTIONS.md.
Repository: https://github.com/bahungTDTU/final-flutter

2. Phiên bản SDK
================
Phiên bản tối thiểu: Flutter 3.47.0 / Dart 3.13.0.
CI kiểm tra: Flutter 3.47.0 và 3.47.1.
Python: 3.12, theo scripts/setup.ps1 và workflow Quality.
Android: cài Android SDK, platform-tools và các SDK/NDK mà Flutter yêu cầu.
compileSdk, targetSdk, minSdk và ndkVersion lấy từ Flutter Gradle extension,
không được ghim số riêng trong android/app/build.gradle.kts. Extension SDK
đã đọc tại máy soạn tài liệu có compileSdk/targetSdk 36, minSdk 24 và NDK
28.2.13676358; cần đối chiếu lại khi dùng SDK khác hoặc đóng gói APK.
JDK: CI Build smoke dùng Temurin 21; mã Java/Kotlin đặt target JVM 17.
Đặt Flutter, Android platform-tools và JDK trong PATH trước khi chạy lệnh.

3. Nền tảng hỗ trợ
=================
Flutter Web trên Chrome/Edge và Android (artifact APK release).
Phạm vi nộp không gồm iOS, Windows hoặc macOS.
Các thư mục nền tảng có sẵn không phải bằng chứng đã nghiệm thu nền tảng đó.

4. Công nghệ backend và hosting
==============================
FastAPI cung cấp HTTP API, dùng SQLite lưu tài khoản, ghi chú và quyền truy cập.
SSE báo thay đổi để client đồng bộ lại; không gửi nội dung ghi chú trong sự kiện.
SMTP hỗ trợ Gmail để gửi mã xác minh/reset khi có cấu hình thật.
Gemini được gọi từ backend cho tóm tắt và hỏi đáp trên ghi chú server có quyền đọc.
API key Gemini không được đưa vào Flutter hoặc bundle Web.
Repo có Docker Compose và cấu hình Azure VM chạy Caddy HTTPS, phục vụ Web
và reverse proxy API cùng origin. GitHub Actions có workflow triển khai Azure.
Có mã cấu hình không đồng nghĩa dịch vụ công khai đã được kiểm tra hoạt động.

5. Kiến trúc và state management
===============================
lib/ui/ chứa màn hình/widget, đọc state và gọi hành động qua AppController.
lib/state/ giữ state và luật nghiệp vụ; AppController extends ChangeNotifier.
AppController là facade, giữ phiên đăng nhập, notes, drafts, outbox và điều phối sync.
LabelCatalogue giữ danh mục nhãn, thao tác chờ và xung đột nhãn.
PreferencesState giữ grid/list, theme, palette, cỡ chữ, ngôn ngữ và pending preferences.
AvatarState giữ bytes ảnh đại diện, revision và lỗi tải ảnh.
WorkspaceActions xử lý planner, focus, yêu thích, bộ sưu tập và mẫu riêng.
RealtimeLink quản lý SSE, foreground/background và gộp yêu cầu làm mới.
ProtectedVaultStore quản lý kho ghi chú khóa mã hóa bằng mật khẩu.
recovery_archive.dart giữ chỉnh sửa chưa gửi khi mất quyền hoặc nguồn bị khóa.
WriteQueue tuần tự hóa ghi local; AppController quyết định persist/notifyListeners.
ProtectedReader, ShareSession, AttachmentSession, AiSession và SecuritySession giữ state theo route.
lib/data/ chứa Api HTTP, LocalStore Sembast, mã hóa, realtime và truy cập tệp.
lib/domain/ chứa model và hàm thuần, được các lớp trên sử dụng.
open_database_*.dart và attachment_platform_*.dart chọn Web/native bằng conditional export.
Editor giữ ID và base revision lúc mở; synchronize vẫn thuộc AppController.

Flutter UI -> AppController/state -> Api <---- HTTP/SSE ----> FastAPI
                    |                                        |-- SQLite
                    +-> LocalStore/Sembast                     |-- Gemini
                    +-> domain models                         +-- SMTP

6. Lưu trữ offline và đồng bộ
============================
Sembast dùng IndexedDB trên Web và tệp application support trên Android.
EncryptedAccountStore mã hóa snapshot theo account UUID bằng AES-GCM;
session có envelope riêng, khóa thiết bị qua flutter_secure_storage.
Bản nháp gõ được lưu local; debounce 650 ms chuyển nội dung hợp lệ thành
note/thao tác chờ. Bản nháp chưa hợp lệ vẫn được giữ để mở lại.
Outbox dùng op_id, note_id, base_revision và payload bất biến. Retry giữ nguyên
operation để server nhận diện yêu cầu lặp. Client thử đồng bộ mỗi 15 giây
hoặc khi người dùng bấm đồng bộ; nhãn được gửi trước ghi chú.
UI phân biệt mất kết nối/Offline, chờ đồng bộ, lỗi đồng bộ và lỗi ghi local.
Khi hai người cùng sửa ghi chú chia sẻ, avatar hiện ở góc phải và thay đổi được
gửi sau khoảng 300 ms. App kết hợp thay đổi văn bản từ cùng phiên bản gốc.
Nếu hai người viết lại cùng đoạn, app giữ bản nháp để chọn bản server hoặc tạo bản riêng.
Ghi chú đã mở khóa giữ mở trong lúc đọc hoặc sửa. Rời tab, ứng dụng hay màn hình ghi chú sẽ khóa lại.
Mất quyền/khóa nguồn chuyển chỉnh sửa chưa gửi vào khu khôi phục mã hóa.
Preferences có outbox riêng, server merge từng field và xử lý lặp theo op_id;
last-server-accepted chỉ áp dụng preferences, không áp dụng nội dung ghi chú.
Đăng xuất xóa phiên và state hiển thị; dữ liệu local tách theo tài khoản.
Đọc/sửa ghi chú khóa offline cần vault đã tải hợp lệ và mật khẩu; reconnect
phải xác nhận lại quyền/grant trước sync. Đây không phải mã hóa đầu-cuối.
Offline không hỗ trợ đăng nhập tài khoản mới, chia sẻ, attachments hoặc AI.
Local storage không thay thế bản sao lưu và có thể bị trình duyệt xóa.

7. Package quan trọng
=====================
Phiên bản Flutter lấy từ pubspec.lock; backend từ backend/requirements.txt.

Package                | Phiên bản | Mục đích
http                   | 1.6.0     | HTTP API và truyền dữ liệu
sembast                | 3.8.11    | Cơ sở dữ liệu local
sembast_web            | 2.4.6     | Sembast trên IndexedDB
path_provider          | 2.1.6     | Thư mục lưu dữ liệu native
cryptography           | 2.9.0     | Mã hóa snapshot và vault
flutter_secure_storage | 11.2.0    | Lưu khóa qua cơ chế nền tảng
file_selector          | 1.1.0     | Chọn/ghi tệp qua giao diện hệ thống
video_player           | 2.14.0    | Phát video đính kèm
flutter_quill          | 11.6.0    | Soạn thảo rich text
uuid                   | 4.6.0     | ID ghi chú và thao tác đồng bộ
integration_test       | 0.0.0 SDK | Integration test, đi kèm Flutter SDK
fastapi                | 0.142.2   | HTTP API backend
uvicorn                | 0.54.0    | ASGI server
argon2-cffi             | 25.1.0    | Băm mật khẩu
pillow                 | 12.3.0    | Kiểm tra/xử lý ảnh
pydantic               | 2.13.5    | Kiểm tra dữ liệu request
python-dotenv          | 1.2.4     | Đọc cấu hình .env
httpx                  | 0.28.1    | HTTP client backend/Gemini và test

8. Cài đặt
==========
Các lệnh dưới dùng PowerShell, chạy từ thư mục gốc repository đã tải về.
Cần SDK và mạng để cài dependency nếu cache chưa có đủ.

    flutter pub get
    py -3.12 -m venv .venv
    .\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt

Chỉ tạo .env khi chưa có, tránh ghi đè cấu hình riêng:

    if (!(Test-Path .env)) { Copy-Item .env.example .env }

Điền các biến SMTP/Gemini cần dùng trong .env, không đưa secret vào repo.
scripts/setup.ps1 là lựa chọn tiện lợi để tạo venv và cài Python/Flutter
dependencies; script KHÔNG tự sao chép .env.example, vẫn cần bước .env ở trên.
Script tìm Flutter qua FLUTTER_BIN hoặc PATH; có thể truyền -Python cho setup.

9. Chạy dự án local
==================
Terminal 1 — backend:

    .\.venv\Scripts\python.exe -m uvicorn backend.app:create_app --factory --host 127.0.0.1 --port 8000 --env-file .env

Terminal 2 — Web debug:

    flutter run -d chrome --web-port 7357 --dart-define=API_URL=http://127.0.0.1:8000

Có thể thay chrome bằng edge. WEB_ORIGINS phải chứa origin trình duyệt;
.env.example đã có http://localhost:7357 và http://127.0.0.1:7357.
API_URL được đọc ở lib/main.dart lúc compile, không lấy tự động từ .env.

Android emulator tiêu chuẩn của Android Studio (thay <android-device-id>):

    flutter run -d <android-device-id> --dart-define=API_URL=http://10.0.2.2:8000

Với thiết bị USB có adb, có thể chuyển tiếp cổng rồi dùng loopback:

    adb -s <android-device-id> reverse tcp:8000 tcp:8000
    flutter run -d <android-device-id> --dart-define=API_URL=http://127.0.0.1:8000

Các lệnh flutter run trên dùng debug. android/app/src/debug/AndroidManifest.xml
bật cleartext HTTP; manifest release không bật tùy chọn này. APK release dùng HTTPS.
Không dùng 127.0.0.1 trên điện thoại để gọi máy tính nếu chưa adb reverse.

Script thay thế: scripts/start_backend.ps1 khởi động API local;
scripts/start_web.ps1 phục vụ build/web tại cổng 7357, build khi thiếu asset
hoặc có -Rebuild/-ApiUrl. Đây là Web release local, không phải hot reload.

10. Chạy test
=============
Unit và widget:

    flutter test

Backend:

    .\.venv\Scripts\python.exe -m pytest backend/tests -q

Kiểm tra chất lượng bổ sung:

    flutter pub get --enforce-lockfile
    dart format --output=none --set-exit-if-changed lib test integration_test test_driver
    flutter analyze

Integration Android (backend mục 9 phải đang chạy; thay device ID):

    flutter test integration_test/note_flow_test.dart -d <android-device-id> --dart-define=API_URL=http://10.0.2.2:8000

Thiết bị USB: chạy adb reverse như mục 9 rồi đổi API_URL thành http://127.0.0.1:8000.
Dùng backend local và thiết bị/profile thử riêng: test đăng ký tài khoản mới,
tạo dữ liệu thật, đăng xuất phiên đang lưu và không dọn tài khoản server sau test.
Test tạo phiên xác thực, mở editor và tự lưu; đóng/mở lại database; sửa/tạo
khi backend không truy cập được; kết nối lại và kiểm tra notes/preferences.
Đây không phải kiểm thử gõ form đăng nhập thủ công. test_driver/integration_test.dart
có integrationDriver cho luồng flutter drive; lệnh ở trên chọn target Android.

Ba unit test tiêu biểu trong test/domain_test.dart:
- Pinned time is descending, unpinned follows, tie-break is stable
- Invalid draft persists without creating remote operations
- Offline operations preserve immutable payload and sequential base revisions

Ba widget test tiêu biểu trong test/widgets_test.dart:
- A failed older draft does not mark a newer saved draft as failed
- Closing an editor with a pending draft retires its timer
- Repeated back while saving returns to the library once

Một integration test trong integration_test/note_flow_test.dart:
- Real backend registration, auto-save and persistent reopen

Các lệnh là hướng dẫn tái lập, không phải tuyên bố đã PASS tại bản checkout này.
Widget test không thay thế nghiệm thu trình duyệt, thiết bị hoặc screen reader thật.

11. Build release
=================
Web:

    flutter build web --release --no-web-resources-cdn --dart-define=API_URL=https://notetogether-029218.malaysiawest.cloudapp.azure.com
    .\.venv\Scripts\python.exe scripts/prepare_web_offline.py

Đầu ra: build/web. Bước Python tạo manifest offline shell cho bundle vừa build;
scripts/build.ps1 -Target web cũng thực hiện bước này. Cần phục vụ qua HTTP/HTTPS.

Trước khi build APK, tạo keystore riêng bằng keytool (mật khẩu nhập tương tác):

    keytool -genkeypair -v -keystore android/upload-keystore.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000

Tạo android/key.properties ở máy build với bốn khóa:
storeFile=upload-keystore.jks, keyAlias=upload, storePassword và keyPassword.
Mỗi khóa nằm trên một dòng; điền hai giá trị mật khẩu riêng trên máy build.
Đường dẫn storeFile tương đối được tính từ thư mục android/.
Không commit key.properties, keystore hoặc mật khẩu; giữ bản sao khóa an toàn.
Gradle từ chối release nếu thiếu cấu hình/keystore hoặc dùng debug signing.

    flutter build apk --release --dart-define=API_URL=https://notetogether-029218.malaysiawest.cloudapp.azure.com

Đầu ra: build/app/outputs/flutter-apk/app-release.apk.
Build smoke trong CI build APK debug, không chứng minh APK release đã được ký.

12. Cấu hình và biến môi trường
==============================
Các biến dưới có trong .env.example, được backend đọc; giữ .env ngoài Git.

Biến                 | Ý nghĩa / mặc định                         | Bắt buộc
NOTETOGETHER_DB       | Tệp SQLite, backend/state/app.sqlite3       | Không, có mặc định
WEB_ORIGINS          | Origin CORS, danh sách cách nhau dấu phẩy  | Đặt đúng origin khi chạy Web
SMTP_HOST            | SMTP server, suy ra smtp.gmail.com cho Gmail | Khi dùng SMTP ngoài Gmail
SMTP_PORT            | Cổng SMTP, mẫu dùng 587                    | Không, có mặc định
SMTP_SECURITY        | starttls hoặc ssl, mẫu starttls           | Không, có mặc định
SMTP_USERNAME        | Tài khoản xác thực SMTP                   | Khi dùng Gmail SMTP
SMTP_PASSWORD        | Secret SMTP; Gmail dùng App Password      | Khi dùng Gmail SMTP
SMTP_FROM            | Địa chỉ gửi, có thể suy ra từ Gmail       | Khi provider không suy ra được
SMTP_TIMEOUT         | Timeout giây, mặc định 3                  | Không
SMTP_CA_FILE         | Tệp CA riêng cho TLS thử nghiệm           | Không, mặc định trust store hệ thống
MAIL_OUTBOX_KEY_FILE  | Khóa mail riêng; mặc định DB + .mail-key   | Không, tự tạo khi cấu hình gửi
GEMINI_API_KEY       | Secret gọi Gemini, chỉ phía backend       | Một trong hai nguồn key để bật AI
GEMINI_API_KEY_FILE  | Tệp secret thay cho GEMINI_API_KEY         | Không nếu có key trực tiếp
GEMINI_MODEL         | Model, mẫu gemini-3.1-flash-lite           | Không, có mặc định
GEMINI_IPV6          | 1 chọn IPv6 cho Gemini, mặc định 0         | Không; cần IPv6 egress hoạt động

Để tắt SMTP, để trống host và credentials. Không coi chế độ tắt/test là gửi email thật.
AI tắt khi không có key hợp lệ để cấu hình provider; API key trực tiếp ưu tiên hơn file.
API_URL là --dart-define phía Flutter, không nằm trong .env.example; cần build lại khi đổi.
/health báo status, email_delivery và ai; ai=configured không chứng minh provider gọi thành công.

13. Triển khai công khai
=======================
URL Web dùng cho bản nộp:
https://notetogether-029218.malaysiawest.cloudapp.azure.com

Workflow: .github/workflows/azure-web-deploy.yml (Deploy Web to Azure).
Cấu hình AZURE_DEPLOY_HOST, AZURE_DEPLOY_USER và environment azure-production
với secrets AZURE_DEPLOY_SSH_KEY, AZURE_DEPLOY_KNOWN_HOSTS. Host phải khớp URL
ở trên nếu dùng các lệnh build trong tài liệu này.
Workflow chạy sau Quality thành công cho push master, hoặc thủ công từ master;
đóng gói Web/backend, chuyển lên VM và kích hoạt qua deploy/azure/activate.sh.
Caddy phục vụ Web và API qua HTTPS; dữ liệu backend nằm trong volume riêng.

Kiểm tra dịch vụ từ máy có mạng:

    Invoke-RestMethod https://notetogether-029218.malaysiawest.cloudapp.azure.com/health

Đối chiếu status=ok; kiểm tra thêm đăng nhập/lưu/đọc ghi chú, SMTP và AI thật.

14. Artifact native
===================
Tên file đóng gói dự kiến: release/app-release.apk.
Sau build/ký và kiểm tra artifact, sao chép từ build/app/outputs/flutter-apk/app-release.apk
vào thư mục release khi chuẩn bị bộ nộp; đường dẫn dự kiến không khẳng định file đã tồn tại.
Theo pubspec.yaml: versionName 1.0.0, versionCode 1 (version: 1.0.0+1),
trừ khi build có --build-name/--build-number ghi đè.
minSdk lấy flutter.minSdkVersion; extension SDK đã đọc có minSdk 24 (Android 7.0).
Cần đối chiếu manifest APK cuối để xác nhận mức Android tối thiểu của artifact nộp.
Application ID: vn.edu.notetogether.note_together.

15. Tài khoản chấm
=================
Repo công khai không chứa mật khẩu. Bổ sung thông tin riêng khi đóng gói bản nộp.

Vai trò                   | Email               | Mật khẩu
Minh An — chủ ghi chú     | <điền khi đóng gói>  | <điền khi đóng gói>
Khánh Linh — cộng tác viên | <điền khi đóng gói>  | <điền khi đóng gói>

Dữ liệu mẫu cần chuẩn bị/đối chiếu trên backend chấm: Minh An sở hữu
“Biên bản khảo sát thư viện”, chia sẻ quyền chỉnh sửa cho Khánh Linh;
“Lịch khảo sát thư viện” và “Phiếu phỏng vấn bạn đọc” là ghi chú mẫu riêng.
Repo không chứng minh các tài khoản/dữ liệu này đang tồn tại trên dịch vụ công khai.
Bản Readme.txt trong thư mục nộp cần được điền đầy đủ mật khẩu lúc đóng gói;
repo công khai nên không ghi mật khẩu ở đây. Chỉ sửa bản nộp riêng, không commit secret.

16. Giới hạn đã biết
====================
- Gemini có thể trả quota/rate-limit; backend xử lý HTTP 429 thành AI_QUOTA.
  Không đảm bảo quota Free Tier hay khả dụng của model; AI chỉ đọc bản server đã lưu.
- Chọn ảnh/video/tệp qua file_selector; chưa có luồng camera trực tiếp.
- Với ghi chú chia sẻ đã khóa, người có quyền chỉnh sửa chọn ảnh rồi bấm “Tải tệp lên”.
  Nếu phiên mở khóa hết hạn trong lúc chọn ảnh, hãy nhập lại mật khẩu ghi chú và chọn lại ảnh.
- Tệp đính kèm cần online, chưa có durable media outbox hoặc replay offline.
- Web dùng cơ chế lưu khóa của trình duyệt, không có bảo đảm bảo vệ tương đương
  keystore Android; mã hóa local không loại bỏ rủi ro XSS hoặc mất site storage.
- SSE là invalidate rồi tải lại qua API có ACL; không có OT/CRDT hay merge từng ký tự.
- Retry định kỳ 15 giây, chưa dùng exponential backoff. Offline không phát hiện
  ngay việc bị thu hồi quyền; reconnect phải kiểm tra lại server.
- Không bảo đảm mọi phím gõ được lưu nếu OS/browser bị đóng trước database commit.
- SQLite và cấu hình một VM hướng tới quy mô nhỏ, không phải triển khai nhiều instance.
- Test tự động và /health không thay thế kiểm tra APK ký, email nhận thật, AI thật,
  accessibility hoặc nghiệm thu hai bản phát hành.

17. Tài liệu chi tiết
====================
Các đường dẫn tương đối bên dưới tính từ gốc repository:

docs/ARCHITECTURE.md — lớp, state và luồng dữ liệu.
docs/OFFLINE_SYNC.md — outbox, xung đột, offline.
docs/SECURITY_AND_PERMISSIONS.md — xác thực và kiểm tra quyền.
docs/SHARING_AND_PERMISSIONS.md — chia sẻ và vai trò.
docs/NOTE_PROTECTION.md — khóa ghi chú, grant, vault.
docs/REALTIME_COLLABORATION.md — SSE và làm mới.
docs/AI_FEATURES.md — tóm tắt, hỏi đáp, nguồn dữ liệu.
docs/EMAIL_DELIVERY.md — SMTP và hàng đợi email.
docs/PRIVATE_ATTACHMENTS.md — tệp đính kèm riêng tư.
docs/AZURE_WEB_DEPLOYMENT.md — triển khai Azure/Caddy.
docs/TEST_PLAN.md — kế hoạch kiểm tra.
docs/REQUIREMENTS_MATRIX.md — đối chiếu tiêu chí và phạm vi bằng chứng.
docs/TEAM_CONTRIBUTIONS.md — thông tin thành viên và đóng góp đã ghi nhận.
docs/adr/0001-local-backend-and-client.md — quyết định kiến trúc.
