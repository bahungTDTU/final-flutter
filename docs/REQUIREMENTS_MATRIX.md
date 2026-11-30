# Ma trận yêu cầu 32 tiêu chí

> Các đường dẫn `evidence/...` nhắc trong tài liệu này nằm trong lịch sử Git trước commit dọn repo.

Trên Android 16 API 36 ngày 30/11/2026, `flutter drive --target=integration_test/protected_editing_test.dart --driver=test_driver/integration_test.dart` đạt trên giả lập với FastAPI local. Bài kiểm tra bao gồm tự lưu, chuyển offline khi đang sửa, chủ động khóa và mở lại bằng mật khẩu, đóng/mở kho bản nháp mã hóa và đồng bộ sau khi xác thực lại. Lượt chạy cuối dùng backend thử nghiệm riêng sau một lần ngắt kết nối HTTP.

Ngày 30/11/2026, kiểm tra mục 12, 24 và 25 trên nhánh local `feat/note-edit-requests` từ `12dd1de`. Hai phiên Chrome trên Web release với FastAPI/SQLite local đã chạy luồng xin quyền, từ chối, gửi lại, duyệt và tự lưu với cả ghi chú thường lẫn ghi chú khóa. Với ghi chú khóa, chủ sở hữu gõ ngay sau mở khóa, thư viện ẩn danh tính người xin và người nhận được duyệt phải mở khóa lại. Với ghi chú thường đã đổi phiên bản khi chờ duyệt, người nhận xác nhận phiên bản mới trước khi sửa. `flutter test --no-pub` đạt 395 test, `python -m pytest backend/tests -q` đạt 201 test và `scripts/qa_protected_notes.py` đạt trên bốn vai trò qua HTTP local.

Ngày 29/11/2026, cập nhật mục 12, 15 và 26 từ master `b03f6a2`. Trên Web release và FastAPI/SQLite cục bộ, hai phiên Chrome độc lập của owner và editor hiện đúng hai ảnh hồ sơ. Hai người gõ đồng thời ở đầu và cuối đoạn. Cả hai editor hiển thị `An Middle Binh` trên ghi chú thường và `Owner Middle Editor` trên ghi chú có mật khẩu. Khi chuyển sang tab khác rồi quay lại bằng Chrome có cửa sổ, server nhận yêu cầu khóa và app yêu cầu mật khẩu.

Một phiên Chrome giữ nguyên ghi chú có mật khẩu trong 307 giây, ghi nhận năm lần gia hạn và gõ tiếp thành công. Phiên của editor nhận được phần vừa thêm. `flutter test --no-pub` đạt 395 bài. `python -m pytest backend/tests -q` đạt 183 bài. Test Flutter kiểm tra vị trí con trỏ, bảo toàn định dạng, xử lý 409, gia hạn khi giữ foreground và đóng phiên khi chuyển nền. Test API kiểm tra owner/editor/viewer/stranger và tiến đồng hồ 12 phút để kiểm tra gia hạn cùng giới hạn của phiên bị bỏ quên.

Ngày 30/11/2026, `flutter test integration_test/realtime_test.dart -d emulator-5582 --dart-define=API_URL=http://127.0.0.1:18684` đạt trên AVD Android 16/API 36 với backend cục bộ. Bài test kiểm tra editor nhận nội dung mới và gõ tiếp ngay, nối lại SSE, giữ bản nháp khi xung đột, hạ quyền và thu hồi quyền.

Ngày 29/11/2026, mục 15, 24 và 25 được kiểm tra trên nhánh sửa lỗi, từ master `1baef1d`.
Chrome chạy bản Web release với FastAPI/SQLite cục bộ. Tài khoản editor mở khóa ghi chú được chia sẻ, chọn PNG bằng trình chọn tệp rồi tải lên. Kiểm tra HTTP xác nhận đúng kích thước và màu ảnh, quyền đọc của owner/editor/viewer, mã 403 khi viewer xóa và mã 404 với tài khoản ngoài nhóm chia sẻ.
APK debug trên AVD Android 16 (API 36) đã tải lên và đọc lại PNG do editor chọn trong DocumentsUI. Ở lần chọn thứ hai, chủ ghi chú cấp lại quyền editor để thu hồi phiên mở khóa trong khi DocumentsUI còn mở. Quay lại ứng dụng, nhập mật khẩu đúng đã mở lại ghi chú và danh sách ảnh.
Hai ca trong `test/protected_editing_test.dart` mô phỏng ảnh trả về trước khi ứng dụng hoạt động trở lại, với phiên còn hạn và khi máy chủ yêu cầu nhập lại mật khẩu. Ca mở lại bản chưa đổi kiểm tra cả việc giữ nguyên bản mã. Lệnh `flutter test --no-pub` đạt 391 bài, `python -m pytest backend/tests -q` đạt 181 bài.

Mục 2, ngày 27/11/2026: lời nhắc và nút xác minh trong thư viện vẫn hiện sau khi quay lại từ form OTP; xác minh thành công gỡ lời nhắc. Đã kiểm tra trên AVD Android 16 API 36 với hộp thư SMTP thử nghiệm. Lệnh và phạm vi.

Ngày 26/11/2026, mục 13, 14, 17 và 31 có thêm kiểm tra trên Chrome và Android 16 (AVD API 36) cho thao tác ghim khi còn bản nháp và xác nhận xóa sau khi phiên khác sửa ghi chú. Android đã khôi phục bản nháp sau khi buộc dừng ứng dụng. Kết quả theo môi trường.

Mục 29 có thêm kiểm tra luồng thư viện/editor trên Chrome và Android API 36 ngày 21/11. Phạm vi và ảnh giao diện.

ID 2/4 dùng OTP email 6 chữ số cho mã mới. Web/Android nhập cùng địa chỉ
email, mã hết hạn sau 30 phút, tối đa 5 lần thử sai và không tái sử dụng.
[Chi tiết luồng SMTP](EMAIL_DELIVERY.md).
Ngày 19/11 Gmail chấp nhận cả hai thư OTP, người dùng xác nhận thư xác minh
đã đến và ca reset PASS ở API. Nghiệm thu trên hai bản phát hành vẫn còn mở.
Bằng chứng.

## Nghiệm thu runtime local 18/11/2026

Đối chiếu bổ sung ID 1/3, 11/12/14/31, 15/16, 23–26, 29/30 và 32 bằng Chrome,
APK debug Android API 36 và HTTP thật. Xem kết quả theo từng môi trường tại
biên bản 18/11. ID 2/4, 27/28 và phát hành
ID 32 vẫn cần dịch vụ và artifact thật.

## Đồng bộ và kiểm tra local — 15/11/2026

Source GitHub `9d00fcf` (PR #17), branch local `codex/local-readiness-update`.
Đã hoàn thiện quickstart README và tách nhật ký, giữ Readme.txt đồng nhất.
PASS format138, analyze, 333Flutter và163backend; backend chạy Python3.13.7,
chưa thay baseline3.12. SDK riêng Flutter3.47.9/Dart3.13.7; có workaround đường dẫn Windows.
Provider thật, native release/HTTPS và bộ nộp vẫn mở. Không đổi mã app hoặc tự đánh dấu đủ32ID.
Báo cáo, lệnh và giới hạn. Các mục phía dưới là snapshots lịch sử.

## Sửa validation và chuẩn bị bàn giao — 05/11/2026

Đã backup local, pull --ff-only master7a8e84c và làm trên branch
codex/release-readiness-validation. Sửa parser rich text client/server lệch grammar,
chặn màu7chữ số và attributes null khi import; giữ fallback dữ liệu cũ.
Bổ sung font Cupertino1.0.8 cùng lockfile, hết cảnh báo thiếu font khi build Web.
PASS format/analyze, 333Flutter/163backend, HTTP4roles, Web41assets và APKdebug compile.
Báo cáo bản sửa,
bằng chứng.
Provider/HTTPS/native release/UI runtime và bộ nộp vẫn chưa nghiệm thu; không tự merge/deploy.

## Nghiệm thu kỹ thuật local — 05/11/2026

Source ee7c836: PASS format/analyze, 331 Flutter tests, 155 backend tests,
HTTP owner/viewer/editor/stranger và Web release local (40 offline assets).
Toolchain thực tế lần này Flutter 3.47.9/Dart 3.13.7; không phải bản 3.47.1
của evidence lịch sử. Không sửa mã ứng dụng hoặc nâng dependency.
Nhóm xác nhận chưa có release URLs/APK/SMTP/LLM để nghiệm thu thực tế.
Chưa nghiệm thu runtime Web/Android mới, providers/HTTPS/bộ nộp; chưa đủ32 tiêu chí.
Báo cáo,
bằng chứng.

## Kiểm tra và xuất bản bản sửa — 26/10/2026

Đã backup thay đổi local và pull --ff-only origin master trước sửa; master9003d65
không có commit mới. Giữ tối ưu listing23/10 và sửa RecursionError khi rich JSON
lồng quá sâu: ghi mới trả422, fallback dữ liệu cũ giữ nội dung. Hai regression
FAIL trước sửa; PASS format/analyze/331Flutter/155backend, nhóm17tests và HTTP4roles.
Branch codex/submission-performance-audit được người dùng ủy quyền push/PR;
không merge/deploy. Không đổi client/schema/permission; release/submission còn mở.
Bằng chứng và phạm vi.

## GitHub và hiệu năng danh sách — 23/10/2026

PR15 đã merge; master9003d65 và ba CI PASS, không PR mở/GitHub Releases.
API reviews PR15 rỗng, không suy merge thành có approval. Chưa đủ điều kiện nộp:
public HTTPS, signed native release, SMTP/LLM thật, Rubric/video/Insights vẫn cần.
Sửa backend tránh quét ghi chú tài khoản khác: fixture49visible +20kunrelated,
median11,313→0,354ms, ~905400→7200SQLite steps; không phải FPS/load production.
PASS153backend tests, listing6tests và HTTP4roles. Backend-only,
chưa push bản sửa mới, không đổi client/ACL/schema. Báo cáo.

## Kiểm tra và dọn file tạm — 22/10/2026

Sửa nhập/xuất và template Unicode bị từ chối sai do đếm UTF-16. Hai regression
FAIL trước sửa; PASS137format/analyze/331Flutter/152backend, HTTP4roles,
Web40assets/APKdebug compile. Dọn1.062file và259symlink cache (~343,45MiB).
Hai cache bị Access denied giữ lại; backup/dữ liệu/evidence lịch sử được bảo toàn.
Browser/native runtime/providers/release mới NOT RUN; không commit/push/deploy.
Báo cáo, bằng chứng.

## Cách đọc trạng thái hiện hành —19/10/2026

Bảng32 mục phía dưới là snapshot chi tiết lịch sử; cột Native có câu “rich editor mới
NOT RUN” không phủ nhận integration12/10. N01–N05 đã có injected input/socket/Sembast,
SSE/frozen409/protected editing/session migration; IME thật, OS force-stop/relaunch,
TTL/background/picker và một số UI variants vẫn chưa đóng. Bằng chứng mới không tự
đóng cả tiêu chí: xem CURRENT_SOURCE_ACCEPTANCE,
REMAINING_GATES và INDEX theo source/target.
R01 guard/signing đã triển khai; signed artifact/public HTTPS/provider vẫn chưa nghiệm thu.
Kế hoạch thực thi hiện hành: C0–C5.

## Tiếp tục từ GitHub —19/10/2026

PR8 và PR9 đã merge; base hiện tại `d59fdfd` gồm sửa editor/tìm kiếm/inspector.
Lượt này trên `codex/backup-restore-hardening`, tác giả Nguyễn Bảo Long, có AI hỗ trợ.
Sửa backup/restore nhận nhầm mail key32byte: đối chiếu PRF với nonce/digest của các
mail job trong snapshot trước khi chấp nhận. Manifest sai kiểu được trả lỗi CLI gọn.
Giữ thuật toán mã email, ACL/editor/outbox và source UI hiện tại.
PASS148 backend tests,16 tests backup/emailqueue và7 backup/CLI tests; Python compile
và git diff whitespace checks PASS. Không rerun UI/native vì không sửa client.
Evidence và phạm vi.
SMTP/Gemini thật, Docker engine/HTTPS/signing/native thủ công và bộ nộp vẫn là gate riêng.

## Sửa validation và đồng bộ —18/10/2026 buổi tối

Đã sửa F01–F04:422 cô lập theo note và vẫn refresh quyền; Unicode title/content
validate trước outbox, giữ draft; copy conflict vừa200codepoints; chặn nhãn thứ31.
Giữ immutable operations/frozen revision/vault. PASS direct Dart format/analyze,
10case Dart↔Pydantic và synchronous handlers+SQLite4roles. Thêm8regressions nhưng
Flutter runtime bị SDK cache lock; full suite/HTTP/Web/native/build/CI NOT RUN.
Bản sửa,
evidence. Chưa commit/push/deploy.
Các mục audit và PASS phía dưới là snapshots trước sửa, không phải nghiệm thu mới.

## Audit toàn dự án —18/10/2026

Đối chiếu PDF gốc19trang và32tiêu chí; phát hiện4vấn đề còn mở:422 chặn queue,
Unicode title lệch giới hạn, copy conflict vượt200ký tự và chọn31nhãn. Chưa sửa code.
PASS direct Dart format129files0changes/analyze,22backend preflight tests và
synchronous handlers+SQLite4roles; không phải HTTP. Full Flutter/backend suite bị
môi trường chặn SDK lock/socket; browser/native/build/provider/CI mới NOT RUN.
308Flutter/147backendPASS16/10 là lịch sử. Xem báo cáo
và evidence. Không commit/push/deploy.

## Sáu tổ hợp màu giao diện —16/10/2026

Atelier/Đại dương/Diên vĩ/Thạch anh hồng/Hổ phách/Rừng ngọc, mỗi tổ hợp có sáng/tối.
Chọn ở hồ sơ/tùy chỉnh hoặc ngay trong editor PC/menu điện thoại. Preview+check/keyboard,
Việt–Anh, responsive và chữ200%; dùng semantic tokens đồng bộ toàn UI, cache12ThemeData.
Palette lưu offline/immutable queue/sync theo tài khoản; client cũ không reset palette/locale.
Giữ draft/selection/ID/frozen revision, query/filter/scroll, rich text và privacy note khóa.
PASS format/analyze/308Flutter/147backend; Web thật PC/tablet/phone/landscape, API4roles,
palette ACK/replay/account/reload và note-array unchanged; Web/APKdebug compile PASS.
Native runtime/FPS/provider/CI/release NOT RUN. Không commit/push/merge/deploy lượt này.
Thiết kế và hướng dẫn, bằng chứng.
Các mục dưới giữ phạm vi snapshot trước.

## Song ngữ Việt–Anh —15–16/10/2026

Thêm bộ chọn ở đăng nhập, Hồ sơ và tùy chỉnh và editor PC/điện thoại.
Locale theo tài khoản dùng immutable pending_preferences, lưu offline/retry/merge;
legacy PATCH không xóa lựa chọn ngôn ngữ. Dịch giao diện, giữ nguyên nội dung ghi chú,
nhãn/mẫu cá nhân và AI. Đổi khi đang viết giữ document, selection, ID và frozen revision.
Sửa hồi quy initState của draft và dropdown chữ lớn; dịch cả hướng dẫn thẻ khóa/nhãn ghim.
PASS format/analyze/302Flutter,145backend; Web thật hai locale/hai theme/PC-phone-landscape,
đổi khi gõ→server ACK/reload giữ locale; API4roles và locale replay/account isolation.
Web release local và APK debug compile PASS; Android runtime/FPS/provider/CI/release chưa chạy.
Tính năng và phạm vi, bằng chứng.
Chưa commit/push; base4a196ef, branch `codex/dashboard-motion-performance`. Các mục dưới là snapshots cũ.

## Đối chiếu đề và sửa quản lý nhãn —14–15/10/2026

Đọc lại PDF gốc19trang; có luồng code cho1–31, mục32 mới build/config local.
Không đánh đồng IMPLEMENTED với FULL POINT trên hai artifact nộp. SMTP Internet,
Gemini thật, native OS/IME/picker/TTL/profile FPS và release/video/Rubric vẫn có gate riêng.
Sửa manager1.000nhãn từ1.000→6mounted rows trong probe, search/clear/no-result,
footer riêng và conflict action xuống dòng;320px/chữ200% hai theme/keyboard-inset PASS.
Dialog gắn account/token, xóa input khi session đổi; rename/delete không hỏng note.
PASS121files0changes/analyze/295Flutter143backend; actual Web1000labels/rename→server ACK,
Web/APKdebug compile. FPS/native runtime/providers/CI/release NOT RUN lượt này.
Báo cáo32ID và đề xuất,
evidence.
Chưa commit/push. Các mục trước dưới đây giữ phạm vi historical, không thay gate mới.


Cập nhật thanh điều hướng PC14/10: icons/chữ đậm/selected fill/tick/focus/native semantics;
giữ query/filter/destination qua resize. PASS119files0changes/analyze/290Flutter/143backend,
actual Web hai theme/PC-phone-rail/ba mục/keyboard, API4roles/Web/APK debug compile.
Polish ngoài rubric; chưa commit/push/CI mới/native runtime/provider/release acceptance.
Báo cáo, evidence.
Các đoạn dưới giữ snapshots trước lượt sửa thanh điều hướng này.

Cập nhật14/10: dashboard sửa hover loop/clear debounce và giảm rebuild khi chỉ đổi sync.
PASS118files0changes/analyze/287Flutter/143backend; Web thực500notes PC/phone/hai theme,
query/menu/realtime update/relock visual+semantics, API4roles/Web/APK debug compile. Probe500
richnotes giảm extra preview projections120→0/20pulses; không thay thế FPS/native/profile.
Đây là polish ngoài rubric, chưa commit/push/CI mới/release/provider acceptance.
Báo cáo,
evidence. Các đoạn dưới là snapshots.

Tiếp tục publication14/10 trên PR9/codex/bug-audit-fixes, tích hợp master `eaf39b4`.
Local279Flutter/143backend/format/analyze đã PASS13/10 trên cùng source chức năng;
không tăng rubric từ hash/merge và không dùng CI head cũ thay CI mới.
Gate. Source/native/provider/release
giữ phạm vi evidence riêng; trạng thái bên dưới thuộc snapshots trước publication.

PR9 tích hợp master `eaf39b4` sau PR8,13/10. Local format/analyze/279Flutter/143backend
PASS sau integration; không tăng completion rubric từ merge. Library UI/controller/data/
core authorization không đổi khi giải quyết xung đột. Gate,
[PR9](https://github.com/bahungTDTU/final-flutter/pull/9). CI mới và approval vẫn theo ruleset;
native/provider/public release/video giữ scope của evidence tương ứng, các mục dưới là snapshots.

Publication13/10 được người dùng ủy quyền trên `codex/bug-audit-fixes`, PR vào master.
Source code không đổi từ nghiệm thu279 Flutter/119 backend/Web/APK debug compile;
không tự tăng mức hoàn thành rubric hoặc dùng local PASS thay CI/human approval.
Gate publication. Các dòng chưa push
phía dưới là snapshots trước publication; native/provider/public release/video vẫn riêng.

Cập nhật13/10: cải thiện UI ngoài rubric cho inspector của editor thường/bảo vệ;
không đổi ACL/auto-save/lock/share/pin requirements và không tự tăng điểm sáng tạo.
279 Flutter/119 backend, format/analyze, WebIAB PC-phone/hai theme/owner-viewer/relock
và edit+pin+API PASS; Web/APK debug compile PASS. Native UI/IME/FPS/real screen reader/
provider/CI/release/video/submission NOT RUN. Branch local `codex/bug-audit-fixes`, chưa push.
Báo cáo,
ảnh/log. Các đoạn dưới là snapshots lịch sử.

Audit 12/10 trên master 46df286: sửa 7 nhóm bug, hỗ trợ tiêu chí 12/14/15/16/23/24/26;
không thêm tiêu chí hoặc tự tăng điểm. 275 Flutter/119 backend và Chrome actual PC-phone/
remote updates/remote lock/DOM purge PASS; Web/APK debug compile PASS.
Báo cáo, evidence.
Source local `codex/bug-audit-fixes`, chưa commit/push; native/provider/release/video/
submission/CI mới vẫn NOT RUN. Các snapshots publication/UI phía dưới giữ lịch sử.

## Clone sạch và hai UI độc lập —12/10/2026

Đúng947802a: setup/check PASS270Flutter/142backend, Web release local40resources và
APK debug build PASS; .git giữ nguyên, working tree sạch. Hai WebUI khác origin/account
PASS dirty409→bản sao UUID mới; owner revoke khi peer gõ→ẩn nội dung→phục hồi riêng,
backend xác nhận original không bị ghi đè và bản sao cô lập quyền.
Evidence,
gate/đầu vào còn thiếu. Chưa có approval để merge PR8, provider/HTTPS/key
release/Rubric/video thực; native IME/OS relaunch/picker/TTL còn riêng.


## Chuẩn bị release và phục hồi state —12/10/2026

Đã thêm production HTTPS origin guard và signing Android riêng, không fallback debug.
Backup SQLite nhất quán + mail key, restore vào thư mục mới có integrity/FK/hash checks.
142 backend tests PASS; HTTP restore riêng8043 giữ rich Delta/UUID/file bytes/ACL;
Android debug build PASS, release thiếu key bị từ chối đúng. Native session-storage
PASS migration mã hóa/offline DB reopen/logout401/manual re-login giữ draft.
Native protection enable/change/disable và injected lifecycle relock PASS; không thay
nghiệm thu OS background/TTL thật.
Compose persistent volume/context filtering đã cấu hình; Docker engine chưa khả dụng
sau thử khởi động Desktop, chưa nghiệm thu image/recreate. Xem
[runbook release](RELEASE_AND_BACKUP.md),
evidence.
R01 code guard đã kiểm tra; signing certificate thật/HTTPS/providers/video/Rubric và
IME/OS relaunch/picker/two-UI còn gate mở. PR#8 thiếu approval người khác trước merge.


## Kiểm chứng source sau PR#7 —12/10/2026

Base46df286, nhánh codex/current-source-acceptance. Native note_flow/sharing/realtime
PASS với API36 debug software renderer, FastAPI/SQLite riêng8042; cập nhật locator
sharing cho menu phone Deskbook, không giảm assertions. Web release local7364 PASS
Vietnamese/rich bold/undo-redo/autosave, offline edit/reload/reconnect giữ UUID/Delta.
Protected native SSE/autosave/encrypted offline DB reopen/revalidation/delete PASS.
HTTP4roles/protection/private files/revoke/password/conflict409 PASS. Đây là bổ sung
evidence cho11/12/14/16/23–26/30/31; không tự đánh dấu đủ điểm hoặc full hai target.
Evidence mới,
phạm vi/gate còn lại.
IME native/OS relaunch/OS picker/TTL/background/two-UI/provider/public release/video
còn riêng; người dùng xác nhận chưa cấu hình SMTP/Gemini, tiếp tục local.

## Publication UI / Deskbook —12/10/2026

Người dùng ủy quyền push bản UI trên `codex/ui-system-refresh`, PR vào `master`.
Nhánh cập nhật với master `41eb180` (PR#6); tree baseline không đổi so với QA `f3b17a3`.
270 Flutter/118 backend, format/analyze và Web/APK debug compile PASS; Chrome7viewport/
hai theme, autosave/privacy/cache được nghiệm thu trong snapshot Deskbook.
Gate publication,
[nhánh GitHub](https://github.com/bahungTDTU/final-flutter/tree/codex/ui-system-refresh).
Commit cuối/CI được tra trên PR thật; không tự merge hoặc suy human approval từ local QA.
Các đoạn “chưa commit/push” bên dưới là snapshots trước publication.

Cập nhật bố cục hiện hành12/10: Deskbook, skill ui-ux-pro-max trong repo. Masthead/
library/right drawer trên PC; phone gọn; editor drawer đóng mở độc lập. Đây là cải tiến
UX ngoài rubric, không thay yêu cầu grid/list/pin/auto-save/protection/ACL.
270 Flutter/118 backend PASS; Chrome7viewport/hai theme, autosave/private-reader/cache.
UI_DESKBOOK, evidence.
Không suy hoàn thành native/provider/release/video/teamwork hoặc tự chấm điểm sáng tạo.
Source `codex/ui-system-refresh`/base `f3b17a3`, chưa commit/push; dưới đây là lịch sử.

Cập nhật UI hiện hành12/10: Editorial Atelier theo skill người dùng chỉ định tại repo;
library indexed/cover7:5/writing desk/auth publication và semantic theme toàn app.
Đây là cải tiến trình bày/UX ngoài rubric; không đổi ACL/server/schema/controller,
không tự tăng điểm sáng tạo hoặc hoàn tất native/provider/release/video/teamwork.
UI_ATELIER, evidence.
Source `codex/ui-system-refresh`/base `f3b17a3`, chưa commit/push; phần dưới là lịch sử.

Nâng cấp UI12/10 theo ui-ux-pro-max nằm ngoài thay đổi nghiệp vụ rubric: theme/surface,
hierarchy/forms/focus/responsive được thống nhất; không đổi ACL/server/schema/controller.
262 Flutter/118 backend/analyze và Chrome5viewport/hai theme PASS; autosave/API/private
reader/cache40static được đối chiếu. UI_SYSTEM_REFRESH,
evidence. Source `codex/ui-system-refresh`
từ `f3b17a3`, chưa commit/push; không suy hoàn thành native/provider/release/video/teamwork
hoặc điểm sáng tạo từ kiểm thử UI. Các trạng thái theo ngày bên dưới là snapshots.

Publication12/10 được ủy quyền trên `codex/security-center`: source `0fccdc8`,
tích hợp master `3eb76e5` sau PR#5. Gate nhánh cập nhật và source/evidence hashes:
evidence/2026-10-12-security-publication/INDEX.md. Các dòng chưa push dưới đây là snapshots
trước publication; CI/approval vẫn cần tại PR thực, không tự merge hoặc đóng release gates.

Trung tâm bảo mật11–12/10 là chức năng nâng cao ngoài rubric: active-session catalogue,
password-confirmed revoke, bounded/auth private errors, shared reauth cooldown, RAM-only
lifecycle/cancellation và SQLite read authentication. Hỗ trợ trải nghiệm/bảo mật/sáng tạo,
không tự tăng điểm hay đóng release/native/provider gates. Chi tiết và kết quả thực:
SECURITY_CENTER_AND_AUTH_PERFORMANCE.md, evidence/2026-10-11-security-center/INDEX.md.
Source codex/security-center/master35db810 + working changes, chưa commit/push.

## Baseline máy mới —12/10/2026

Source master35db810 đã merge PR#4; source snapshots trước publication giữ lịch sử.
Setup portable và current security/offline/realtime docs được đồng bộ, không sửa business
logic. Baseline và backlog nghiệm thu. Kết quả lệnh máy mới xem
../evidence/2026-10-12-local-baseline/INDEX.md. Native source mới/provider/public release/video/teamwork
vẫn là các gates riêng; không suy hoàn tất từ baseline local.

Publication workspace/planner10/10 được người dùng ủy quyền trên `codex/workspace-planner`,
base master13e0ffc sau merge PR#3;250 Flutter/109 backend/local gate PASS, code hashes khớp.
Xem evidence/2026-10-10-workspace-publication. Các trạng thái chưa push trong snapshots sau là
trước publication; CI mới nhất/approval vẫn phải kiểm tại PR, không tự merge/đóng release gates.

Planner/motion10/10 theo yêu cầu ngoài rubric: Kanban ưu tiên/ngày hạn/tìm-lọc, responsive
ba cột/dropdown, entrance/press/progress finite + reduced motion, lock/revoke/calendar privacy.
250 Flutter/109 backend/analyze sạch PASS; tổ chức local encrypted, không đổi server ACL/note.
Chrome4viewport/light-dark/filter/edit/reload/calendar remote lock/cache SHA256 PASS;15ảnh,
Web default/API8000 + APK debug compile PASS. Không chạy native UI/FPS mới.
WORKSPACE_PLANNER_AND_MOTION.md và evidence/2026-10-10-planner-motion. Hỗ trợ trải nghiệm
29/30/31 và sáng tạo; không tự tăng tiêu chí/điểm, không đóng native/FPS/release/provider gates.

Tập trung/UX10/10: Pomodoro, daily goal/7-day history và task search/scope/progress;
form save failure giữ input, delete confirmation, adaptive dropdown/chữ lớn. Ngoài
rubric, hỗ trợ29/30/31. Gate242 Flutter/109 backend; WORKSPACE_FOCUS_AND_UX.md.
Timer local encrypted, không OS alarm/cloud sync/native runtime claim.
Chrome loopback + backend thật PASS: timer reload, checklist GET, forms và4viewports;
Web/APK debug compile, cache SHA256/40static PASS. Ảnh/logs: evidence/2026-10-10-workspace-polish.
Các kiểm thử không thay nghiệm thu native UI/IME/FPS/release/provider thật.

Đối chiếu code ngày10/10/2026: base `a5e5ec6` + working changes ordering và workspace sáng tạo.
IMPLEMENTED là đã có mã; PASS chỉ trong phạm vi test/evidence ghi ngày, không tự chấm điểm.
Tiêu chí17 đã sửa unpinned locked date order bằng server array order, không thêm ngày vào
locked list/cache; NOTE_LIST_ORDERING.md và evidence/2026-10-10-ordering-and-docs.
Gate ordering10/10: format/analyze sạch,215 Flutter/109 backend PASS; direct HTTP4roles + Chrome
ordering/offline/reconnect/mobile và Web compile PASS. Native/FPS/IME không chạy lại đợt này.
Các hàng dưới đây mô tả hiện trạng; snapshots theo ngày giữ kết quả lịch sử. Editor/theme
đã publication10/10 ở PR#3; bản sửa mới chưa push. Release/provider thật/video/teamwork vẫn
còn gate riêng, không coi mã hoặc compile là hoàn thành toàn bộ tiêu chí.

Workspace sáng tạo10/10: Ctrl+K/favorites/recent/smart views/checklist board/custom templates/
journal/import-export. Tổ chức cá nhân local encrypted, không cloud claim; notes/tasks/import
qua sync và ACL hiện có.234 Flutter/109 backend/analyze sạch PASS; Chrome actual download/
offline import/reload/reconnect đúng fresh IDs; Web/APK debug compile PASS. Bổ sung trải
nghiệm cho9/10/19/22/29/30/31 và mục sáng tạo, không tăng số tiêu chí hay tự chấm điểm.
Xem PRODUCTIVITY_WORKSPACE.md và evidence/2026-10-10-productivity-workspace. Release/
provider thật/teamwork4weeks/video/native runtime source mới giữ gates riêng.

Editor trực tiếp09/10 sau theme: PC và phone bố cục riêng; rich formatting được lưu qua
content string versioned, không đổi ACL/revision/immutable outbox. Projection visible text
cho search/card/AI, protected reader dùng cùng workspace sau unlock. Cải thiện trải nghiệm
các tiêu chí9/10/19/22/30; đây là nâng cấp sáng tạo do người dùng yêu cầu. Không đóng gate
teamwork, native runtime/FPS/IME, Gemini thật, release/signing/HTTPS hay submission.
Kết quả source hiện tại: ADAPTIVE_DOCUMENT_EDITOR.md và evidence/2026-10-09-document-editor.
Các số đo/số test trong snapshots dưới đây thuộc các phiên bản trước.

Theme cohesion09/10, sau publication UI/performance: app bar/auth/editor/protected/AI/
studio/dialog/sheet/form/navigation/feedback cùng palette dashboard light/dark.198 Flutter/
94 backend/analyze/HTTP4roles PASS, Chrome12luồng/4viewport/24ảnh,0console errors/warnings.
Web compile/offline40static/APK debug compile PASS. Cải thiện evidence UI các tiêu chí
9/10/19/22/30; không đóng gate native UI/FPS/Gemini thật/release/submission của source mới.
Xem THEME_WIDGET_COHESION.md và evidence/2026-10-09-theme-cohesion; base717f0ab + working changes.
Các kết quả benchmark bên dưới thuộc source trước khi đổi theme toàn app.

Benchmark bổ sung09/10 sau dashboard:3 native workflows API36 debug và2 profile workflows
500notes/30labels PASS. GPU host Impeller OpenGLES52.6–56.7FPS, raster p95=23–28ms; target
60FPS chưa đạt đều, physical/native presentation chưa chạy. Web12samples/5search/filter
và HTTP4roles PASS, rAF không GPU FPS. Bổ sung bằng chứng tiêu chí9/10/19/22/29/30, không
đóng release/submission gates. Xem PERFORMANCE_BENCHMARK.md/evidence2026-10-09-frame-performance.

Dashboard color09/10 theo phản hồi ảnh: indigo sidebar/gradient header/rich pastel cards/amber
notice/static facets, opt-in; locked neutral/copy/state giữ nguyên.198Flutter/analyze/HTTP4roles
PASS, Chrome6viewport + Web compile/offline PASS; không native/APK/FPS claim mới. Các tiêu chí
9/10/19/22/30 cải thiện visual/responsive; xem DASHBOARD_COLOR_REFRESH.md và evidence mới.

UI/performance09/10: Home/search/view/labels tách vùng,6 chips nhanh + lazy filter sheet/
search/AND/apply/cancel; CTA mobile không phủ thẻ; chữ200%/keyboard. Shell/theme/hidden Home
20→0 replacements trong probe500notes/20pulses không đổi source; source đổi vẫn purge widgets
riêng tư ở Home bị che ngay khi khóa/thu hồi.198Flutter/94backend/analyze/HTTP4roles PASS,
Web compile/offline40static/APK debug compile PASS.9/10/19/22/29/30 cải tiến; native UI đợt
này chưa chạy, không full rubric/FPS/release claim. Xem HOME_UI_UX_PERFORMANCE.md và evidence
2026-10-09-home-experience; baseef2ece0 + working changes trên codex/ui-ux-performance.

Session07/10(F5): AES-GCM token/profile/device key riêng, legacy migration/compaction trước
Home, durable logout tombstone/retry và rejected-login guard.188Flutter/94backend/analyze
PASS; actual HTTP4roles/API36 debug1workflow+teardown PASS5s/platform keys/legacy/file reopen/
logout401/manual login giữ draft; Web encrypted-session offline reload/logout/manual login/
profile persist và actual API roundtrip PASS.3/30/31 cải tiến;
SESSION_STORAGE.md + evidence/2026-10-07-session-storage, không public/physical/XSS immunity.

Performance07/10 (F3/F4): ordinary drafts dùng encrypted projection + atomic fold, attachment
list/replay SELECT metadata.180 Flutter/94 backend/analyze PASS; actual HTTP4roles và native
API36 debug encrypted reopen/failed socket/reconnect same ID PASS; IAB Web debug offline
reload/restored draft/autosave ACK/actual API revision3→4 PASS.14/15/16/30/31 cải tiến;
không full rubric/FPS/physical/release. PERFORMANCE_DRAFTS_AND_ATTACHMENTS.md + evidence
2026-10-07-performance; các kết quả theo ngày dưới đây là snapshots lịch sử.

Protection/status07/10: shared throttle unlock/change/disable + public pinned_at/shared theo
lựa chọn người dùng; title/content/labels/share identities/counts vẫn redacted list/cache.
173 Flutter/93 backend/analyze PASS; HTTP4roles, actual Web debug list/grid/reload/SSE flags,
Android API36 debug1new workflow+teardown PASS7s/platform encrypted reopen,4PNG.
17/18/23/24 cải tiến, không full rubric/public/video. Xem PROTECTION_STATUS_FIXES.md và
evidence/2026-10-07-protection-status/INDEX.md; policy trước07/10 bên dưới là lịch sử.

UI editor07/10: nhãn cố định/khung nhập/bộ đếm, Sắp xếp và nhóm bảo vệ rõ; geometry chữ200% với NotoSans thật.167 Flutter/88 backend và3 reused native debug workflows PASS;actual IAB input/API ack/theme/resize/protected relock PASS. Cải tiến29/30; không full-rubric/release/FPS/screen-reader claim. Xem EDITOR_SECTIONS_AND_LAYOUT.md và evidence/2026-10-06-editor-sections/INDEX.md.

UI06/10: shared ReadingCanvas/Prism, compact gallery/preview/keyboard spacing, bounded card
shaping/semantics, account/source-aware listing cache + Unicode literal search/debounce.
161 Flutter/88 backend/analyze PASS;3 reused native debug workflows + actual IAB debug
responsive/theme/AI input/protected/search/remote lock PASS; host benchmark có scope riêng.
29/30 cải tiến; không full rubric/FPS/physical/LLM/production claim. Xem
UI_COHESION_AND_PERFORMANCE.md + evidence/2026-10-06-ui-cohesion/INDEX.md.

Sáng tạo06/10:6 template/durable draft, local outline/checklist/progress/read estimate, focus timer.
Bổ sung cho29/30 và trải nghiệm11/12/14; không thêm ID/điểm hoặc thay yêu cầu mandatory.
155 Flutter/88 backend PASS, actual HTTP4roles, IAB Web debug reload/SSE-lock và API36 debug
keys/Sembast/offline reopen PASS. Protected reader chưa nối các công cụ này; no physical/FPS/
screen-reader/release claim. docs/WRITING_STUDIO.md + evidence/2026-10-06-writing-studio/INDEX.md.

Email06/10:146 Flutter/88 backend PASS; transaction outbox/HMAC nonce/private server key,
lease/retry/restart/TTL/resend invalidation; authenticated status/UI + reset request-resend.
Actual HTTP owner/viewer/editor/stranger/TLS receipt, Web debug status/verify/public resend,
API36 debug verify/reset/status/manual login PASS; không Internet mailbox acceptance.
Source/evidence: evidence/2026-10-06-email-queue/INDEX.md. Release được hoãn theo yêu cầu;
các mốc bên dưới giữ phạm vi lịch sử và không được tính thành full rubric.

Nguồn: đề 503107-FinalProject-V1.pdf tr.9–14; đối chiếu 10/10/2026. Tổng 10.0 điểm.
Không tự chấm điểm đạt. Không mục nào hiện được tuyên bố hoàn thành toàn bộ trên cả hai target.
Bảng cập nhật theo code hiện tại; bằng chứng Web/native được ghi riêng theo source và ngày.
Web là local release, Android integration là debug nếu có; build ≠ feature pass ≠ public deployment.
Logs thực theo từng mốc ở evidence và STATUS;01–02/10 trước initial commit (commitnull),
maintenance03/10 base35ee911 + working changes/source hashes.
Repository hiện tại: https://github.com/bahungTDTU/final-flutter; refs/history kiểm tra bằng Git.
Initial import không thay bằng chứng teamwork4 tuần. Video/timestamp: chưa quay cho mọi mục.

Protection05/10:143 Flutter/79 backend PASS; protected edit/autosave/delete, password-encrypted
cache/draft/offline unlock/recovery/revalidate, metadata sau unlock và SSE frozen base.
IAB Web local actual realtime/edit/private TXT picker-upload/hash/share list/offline reload/
reconnect same-ID sync; Android API36 debug real API/SSE/keys/Sembast/offline close-reopen/
confirmed delete. Commands/hashes/scopes: evidence/2026-10-05-protected-notes/INDEX.md.
Các đoạn theo mốc01–03/10 bên dưới giữ scope lịch sử. Native protected picker/media, real
Gemini, OS kill/physical/public HTTPS/release/video/key backup vẫn chưa đủ; không full rubric.

AI05/10: Gemini REST adapter/ACL-before-context + recheck all sources after inference,
Summary/regenerate no-mutation, Q&A BM25 + synthesis/citations/no-data, RAM-only UI/gates.
131 Flutter/73 backend PASS; actual HTTP/Web local/Android debug flow dùng explicit fixture,
không Gemini thật. Key cũ đã xuất hiện trong tool output, không lưu/sử dụng; cần thay/config
key mới. Xem AI_FEATURES.md và evidence/2026-10-05-ai/INDEX.md;27/28 chưa full nghiệm thu.

Maintenance03/10:123 Flutter/56 backend + direct HTTP ACL PASS; batch notes query/detail
parity/lock/current roles/labels, HTTP status/timeout abort, lifecycle guards và sync ID indexes.
Android API36 debug Skia software core/offline/reopen PASS; Chrome actual offline/reload/
reconnect và API ID/count/content assertions; Web/APK builds PASS. Local query benchmark
ở evidence/2026-10-03-maintenance, không nâng thành FPS/physical/HTTPS/full rubric completion.

Prism visual02/10:6 accent tones, iridescent rim/static backdrop, short/reduced motion;
118 Flutter/53 backend PASS,129 selected contrast pairs. Chrome final bundle responsive/auth/
home hover/editor theme-resize/settings; native API36 debug Skia software UI driver PASS.
Direct actual HTTP owner/viewer/editor/stranger PASS; Web/APK release build PASS.
Evidence/limits: evidence/2026-10-02-prism-ui/INDEX.md. Chưa default-renderer/physical/FPS QA.

UI upgrade02/10: adaptive shell/card/writing canvas + management components + Material tiếng Việt;
114 Flutter/53 backend và native registration/labels/theme/editor/sharing với API thật PASS.
Phạm vi Chrome, ảnh trước/sau, artifacts và giới hạn xem evidence/2026-10-02-ui-upgrade/INDEX.md.
Không thay gates screen-reader thật/physical/public HTTPS/video/LLM.

Sharing02/10/2026:97 Flutter/48 backend + Android actual sharing/revoke/offline recovery PASS;
Chrome local release batch/role/recipient owner-time/revoke/reload recovery có API assertions.
18/25/30 cập nhật theo evidence/2026-10-02-sharing; ở mốc sharing chỉ có poll15s. Xem scope/giới hạn
SHARING_AND_PERMISSIONS.md và STATUS. Không thay gates protected-reader/physical/HTTPS/video.

Realtime26 increment02/10/2026:106 Flutter/53 backend PASS, authenticated SSE/transactional
counters/no sensitive payload/ACL/grant/refetch, giữ draft/frozen base và conflict/recovery.
Android API36 debug real SSE/API/reconnect/concurrent409/viewer-revoke/encrypted DB reopen;
Chrome owner/editor contexts/automatic updates/server restart/final-source lock/draft/reload/
recovery có actual evidence. 26/30 cập nhật theo evidence/2026-10-02-realtime/INDEX.md;
protected-reader realtime/physical/release functional/load/public HTTPS/video chưa nghiệm thu.

Durability regression 01/10/2026: evidence/2026-10-01-durability,45 Flutter/14 backend +1 Android
integration PASS. Bổ sung bảo đảm cho12/14 và offline: snapshot trước send, atomic conflict copy/latest draft,
logout/write guard và file reopen. Fault/race dùng HTTP doubles; không nâng trạng thái nghiệm thu.
Encrypted recovery đã triển khai đợt kế tiếp: evidence/2026-10-01-encrypted-recovery,
60 Flutter/14 backend +2 Android integration files PASS; Chrome offline/reload/lock/copy API assertions.
Khóa remote không bỏ local draft/upsert; device vault không thay offline note unlock/key backup.
Online protection UI đợt kế tiếp:67 Flutter/15 backend +1 Android protection integration PASS;
Chrome menu enable/read/relock/change/disable + API assertions PASS. Evidence/2026-10-01-note-protection.
Chưa full23/24: protected editing/offline unlock/key backup; xem NOTE_PROTECTION.md.

SMTP code UI đợt kế tiếp:71 Flutter/22 backend +1 Android email integration PASS;
Chrome release verify/reset/manual login + SQLite/API reuse assertions PASS qua SMTP TLS local.
Evidence/2026-10-01-email. Internet mailbox delivery/outbox/HTTPS chưa nghiệm thu;2/4 vẫn partial.

Avatar/labels:81 Flutter/29 backend + Android actual OS picker integration PASS; Chrome release
actual chooser/label editor/filter/offline reload/reconnect/peer/delete/default + API/SQLite PASS.
Evidence/2026-10-01-avatar-labels; migration schema2/CAS/idempotency/account ACL/private image.
Avatar/label functional local có bằng chứng; physical/release/public/video chưa đủ, không full32.

Attachments:88 Flutter/40 backend + Android actual PNG picker/native video/SAF export/hash/UI
delete/peer-delete preview PASS; Chrome local release actual chooser/image/video Blob/download/
delete/remote lock + API/SQLite PASS. Evidence/2026-10-01-attachments, PRIVATE_ATTACHMENTS.md.
Online-only/RAM retry, private ACL/grant/Range/tombstone; attachments không đổi note revision.
Final-source Web/native remote-lock xóa-confirm che tên/vô hiệu nút PASS; lock/unlock tăng revision đúng.
OS denied/cancel chỉ doubles; protected-reader actual file UI/physical/release/public/video chưa đủ.

| ID | Yêu cầu | Điểm | Màn hình/API/rule | Test / bằng chứng | Web | Native | Deploy/demo | Timestamp | Lỗi tồn đọng |
|---:|---|---:|---|---|---|---|---|---|---|
| 1 | Đăng ký | 0.25 | AuthScreen/register + /auth/register; email/name/password2lần/hash/auto-login | auth/security/email tests; UI/theme/registration evidence01–09/10 | Actual Chrome register/auth validation historical PASS; bản cuối cần regression | API36 debug registration historical PASS; editor source mới chưa rerun native | Chưa deploy/demo | Chưa quay | Inbox Internet/final hai target/physical/release/video chưa nghiệm thu |
| 2 | Kích hoạt tài khoản | 0.25 | TokenScreen/status + transaction mail outbox/lifespan worker | email01/10 + email-queue06/10; actual TLS/retry/key loss/no raw code | Web debug status/verify/banner PASS local TLS fixture | API36 debug queued/status/verify/banner PASS real local TLS | Chưa deploy/demo | Chưa quay | SMTP ngoài/inbox/production worker/HTTPS/physical chưa nghiệm thu |
| 3 | Đăng nhập và đăng xuất | 0.25 | Controller/Auth + encrypted session/migration/tombstone + server sessions | session07/10/file/crypto/failure/race/retry; HTTP roles | Actual debug legacy restore/encrypted offline reload/logout/reload/manual login PASS | Actual debug legacy migration/platform keys/file reopen/logout401/manual UI login/draft retention PASS | Chưa deploy/demo | Chưa quay | Web XSS/full-profile reader; physical/OS kill/release/public/video chưa nghiệm thu |
| 4 | Reset mật khẩu | 0.25 | forgot generic/outbox/reset-check/reset/session revoke + public resend | email-queue06/10; restart/retry/TTL/known-unknown/key-failure guards | Web debug reset request/resend/cooldown; password completion historical/widget | API36 debug real TLS/reset/password2x/manual login PASS | Chưa deploy/demo | Chưa quay | Inbox ngoài/production abuse/physical/full release/HTTPS chưa nghiệm thu |
| 5 | Xem profile/avatar | 0.25 | AccountAvatar/controller + GET /me/avatar | evidence/2026-10-01-avatar-labels; private/cache/account guards | Canonical avatar + offline reload PASS local release | Canonical + encrypted DB reopen PASS debug | Chưa deploy/demo | Chưa quay | Physical/public HTTPS/video/quota/rate limits chưa nghiệm thu |
| 6 | Sửa profile/avatar | 0.25 | AvatarEditor/file_selector + POST/DELETE /me/avatar | API type/size/metadata/CAS; actual Web/native picker | Choose/upload/default PASS local release | Actual DocumentsUI/upload/default PASS debug | Chưa deploy/demo | Chưa quay | OS denied/cancel chưa chạy; widget coverage; upload online-only; public storage/HTTPS chưa nghiệm thu |
| 7 | Đổi mật khẩu tài khoản | 0.25 | Settings + /auth/password; current/new/confirmation, revoke sessions/grants, manual login | Widget validation/error + backend password/session tests | IMPLEMENTED; Web success UI thật chưa nghiệm thu lượt19/10 do lỗi kernel browser | Actual API36 debug Home/dialog/manual login mới, current+peer token401, draft giữ PASS19/10 | Chưa deploy/demo | Chưa quay | Cần Web UI/final artifact; evidence/2026-10-19-account-password; driver input không IME |
| 8 | Preferences | 0.25 | settings/controller + POST /me/preferences/sync | 12 Flutter/14 backend tests; Android integration; evidence/2026-10-01-preferences | Chrome release PASS offline/reload/reconnect + SQLite | Debug emulator PASS offline/reopen/cross-session | Chưa deploy/demo | Chưa quay | Chưa production/physical-device/video |
| 9 | List view | 0.25 | Home adaptive list/NoteListingCache + grid preference | Widget geometry/200%/privacy; Chrome/home/frame-performance09/10; ordering10/10 | Actual Chrome mixed locked order/offline reload/reconnect PASS10/10; features khác historical | Historical API36 list/profile09/10 PASS; Quill source mới native NOT RUN | Chưa deploy/demo | Chưa quay | Native source mới/text scale/accessibility thực/release/video chưa nghiệm thu |
| 10 | Grid view | 0.25 | Home adaptive grid/default cards + grid preference | Widget geometry/200%/privacy; Chrome/home/frame-performance09/10; ordering10/10 | Actual Chrome mixed locked order/resize390px PASS10/10; features khác historical | Historical API36 grid/profile09/10 PASS; Quill source mới native NOT RUN | Chưa deploy/demo | Chưa quay | Native source mới/compact/tablet/landscape/physical/release/video chưa nghiệm thu |
| 11 | Tạo note | 0.25 | Editor/DocumentWorkspace + stable UUID/draft/save /sync | domain/durability/document tests; actual editor/Web evidence09/10 | Actual create/input/server ACK historical; rich save/reload PASS09/10 | Actual create/autosave/offline historical; native rich editor mới NOT RUN | Chưa deploy/demo | Chưa quay | Tạo/reopen/sync rich document trên hai bản cuối/lifecycle/physical/video |
| 12 | Sửa note | 0.25 | Editor/ProtectedReader + DocumentWorkspace; /sync ACL/grant/frozen base | durability/realtime/protected/document-editing tests; evidence05/10 +09/10 | Actual rich ordinary/protected edit/save/reload/relock PASS09/10 | Protected core/edit/peer SSE/offline sync PASS05/10 debug; native rich editor mới NOT RUN | Chưa deploy/demo | Chưa quay | Native rich editor/dirty conflict/remote lock/theme-resize trên hai bản cuối/physical/release/video |
| 13 | Xóa note | 0.25 | owner confirm + /sync delete ACL/grant/base | protected dialog revoke + delete409/refetch/reconfirm; API roles | Host revoke dialog + actual HTTP owner delete; protected Web UI delete chưa rerun | Protected owner confirmed delete + GET404 actual debug PASS | Chưa deploy/demo | Chưa quay | Full release/physical/video; no persistent protected-delete queue |
| 14 | Auto-save và lifecycle | 0.25 | Editor/controller + encrypted draft projection/atomic fold | performance07/10;7 file/crypto/race regressions + existing lifecycle | Actual debug invalid draft/offline reload/restored/autosave ACK/same-ID PASS | Actual debug failed socket/encrypted file reopen/restored editor/reconnect same-ID PASS | Chưa deploy/demo | Chưa quay | Immediate local writes + debounce note/outbox; OS kill/full lifecycle/quota/physical/release còn thiếu |
| 15 | Đính kèm ảnh/video | 0.25 | AttachmentsDialog/AttachmentSession + private API/SQLite BLOB | evidence/2026-10-01-attachments; ACL/grant/validation/race/canonical/Range | Actual chooser/upload/image/H264 Blob video/remote lock/peer delete PASS local release | Actual PNG DocumentsUI/upload/image/peer delete + H264 native position PASS debug | Chưa deploy/demo | Chưa quay | Online-only; Protected TXT Web picker/upload PASS05/10; native protected picker/OS denied-cancel/full codecs/physical/release/HTTPS/video còn thiếu |
| 16 | Đính kèm file | 0.25 | PDF/TXT/CSV/ZIP; authenticated download; Android SAF save/delete | API/private retry/tombstone/restart/note cleanup + download hash | Actual TXT chooser/upload/download/delete giữ note content/revision PASS | Actual TXT ACTION_CREATE_DOCUMENT/save hash/UI delete PASS; TXT upload qua peer API | Chưa deploy/demo | Chưa quay | Chưa durable media queue/full OS providers/cancel-denied/antivirus/physical/release/public/video; giới hạn loại/size ghi trong docs |
| 17 | Ghim và sắp xếp note | 0.25 | Server updated_at DESC/id ASC + NoteListing pin grouping/source array; no locked date fields | note_ordering/locked_status/API6fields/real encrypted reopen/in-flight edit/ACK; evidence10/10 | Probe/grid-list host/actual Chrome order/offline reload/reconnect update PASS10/10 | Historical public pin/grid-list/reopen PASS07/10; bản sửa native NOT RUN | Chưa deploy/demo | Chưa quay | Legacy mixed cache cần một successful refresh; offline giữ order gần nhất; release/video chưa đủ |
| 18 | Chỉ báo shared/pinned/locked | 0.25 | Home public pin/shared boolean + locked neutral card; no identities/counts | exact6-field codec/API/privacy/200% widget semantics; protection-status07/10 | Actual debug3flags before unlock + SSE clear/restore PASS | Actual debug grid/list3flags/platform cache reopen PASS | Chưa deploy/demo | Chưa quay | Không title/content/labels/share identities/time/count; no screen-reader/full release/video claim |
| 19 | Live search | 0.25 | Home 300ms debounce/title/visible content/clear + literal Unicode, dấu Việt dựng sẵn/tổ hợp; rich plain projection | note_listing/UI/domain/projection tests; Home/benchmark/document evidence09/10 | Actual query/clear/no-result/rich text excluding format metadata PASS09/10 | Historical API36/search-profile09/10; rich search trên native source mới NOT RUN | Chưa deploy/demo | Chưa quay | Locked content vẫn bị loại; native source cuối/physical/release/video chưa nghiệm thu |
| 20 | Quản lý nhãn | 0.25 | Manager/controller + /labels/sync CAS/journal | API ACL/race/migration/late ops; evidence/avatar-labels | CRUD/offline reload/reconnect/peer/delete PASS | UI create/delete + controller rename/reopen/peer PASS debug | Chưa deploy/demo | Chưa quay | Full conflict UI hai thiết bị/physical/HTTPS/video chưa nghiệm thu; conflicts covered controller/API |
| 21 | Gắn nhãn vào note | 0.25 | Editor IDs + note sync owner rules | Direct owner/viewer/editor/stranger API; immutable dependency/recovery tests | Actual editor assign + rename/delete content/revision PASS | Controller assign/sync/delete content/revision PASS debug | Chưa deploy/demo | Chưa quay | Native editor assignment UI chưa rerun; full two-device release/OS kill/video chưa nghiệm thu |
| 22 | Lọc theo nhãn | 0.25 | Home selected ID AND filters | Widget AND/delete/rename; Chrome selected filter evidence | Rename giữ selected ID/result PASS | Widget filter regression; chưa native filter interaction | Chưa deploy/demo | Chưa quay | Physical/native filter interaction/multiple live-session filter/video chưa nghiệm thu |
| 23 | Bật/tắt khóa note | 0.5 | protection API + password vault + server grants | protection01/10 historical; protection05/10 edit/cache/recovery | Enable/disable historical PASS; advanced protected edit/files/offline reload PASS05/10 | Enable/disable historical; actual protected core/offline/edit/delete PASS05/10 debug | Chưa deploy/demo | Chưa quay | Key backup/transfer/multi-tab/physical/release/public/video còn thiếu |
| 24 | Mở khóa/đổi mật khẩu note | 0.5 | ProtectedReader/unlock + PBKDF2/AES-GCM cache/draft | crypto actual + lost ack/account merge/revoke/recovery/TTL/API password-change | Actual cached offline unlock/edit/reload/password reopen/server revalidation/sync PASS | Actual device keys/Sembast offline password unlock/reopen/revalidation/sync PASS debug | Chưa deploy/demo | Chưa quay | Change UI historical; physical/full accessibility/key backup/public/release/video còn thiếu |
| 25 | Chia sẻ/nhận/quản lý quyền | 0.5 | ShareDialog/ShareSession + owner atomic batch/CAS/journal APIs; P3 badge/chip/SnackBar và API shares/seen | evidence/2026-10-02-sharing; direct owner/editor/viewer/stranger/grant/replay tests; P3 test_share_notification.py và share_notification_test.dart đã bổ sung, CHƯA CHẠY | Batch/missing email/role dropdown/recipient metadata/revoke/draft recovery actual release; thông báo P3 hai trình duyệt CHƯA CHẠY | Batch/dropdown/recipient edit/peer viewer-revoke/encrypted offline reopen/new-ID recovery actual debug PASS; thông báo P3 native CHƯA CHẠY | Chưa deploy/demo | Chưa quay | P3 thiếu kiểm chứng runtime và automated tests trong sandbox; email chia sẻ không triển khai; protected share list Web PASS05/10, mutations historical; full two-device/native protected share/physical/release/HTTPS/video chưa nghiệm thu |
| 26 | Cộng tác realtime | 0.5 | SSE, avatar editor, Quill Delta và CAS ở editor thường/bảo vệ | collaborative_editing_test, realtime_test, test_editor_presence | Chrome local release, hai người gõ vào ghi chú thường/bảo vệ và nhận đủ nội dung, 29/11 | Protected SSE peer update/edit PASS debug theo evidence 05/10 | Chưa deploy bản 29/11 | Chưa quay | Xung đột khi viết lại cùng đoạn cần chọn bản. Chưa đo tải production hoặc chạy hai thiết bị vật lý |
| 27 | AI Summary | 0.25 | AiSummaryDialog/AiSession + GeminiProvider + /notes/{id}/ai/summary; ACL/grant/revision; không overwrite | Gemini thật PASS ở API ngày 19/11 với owner/viewer/editor. Bằng chứng | Chrome release local PASS với Gemini thật, tóm tắt/tạo lại đúng hạn nộp và giữ ghi chú gốc | Emulator API 36 debug PASS với Gemini thật, tóm tắt/tạo lại và giữ ghi chú gốc | Chưa deploy/demo | Chưa quay | UI protected với Gemini thật, public Web và Android release chưa chạy. |
| 28 | AI Q&A có nguồn | 0.25 | AiQuestionsPanel/Source open + /ai/questions/retrieve/Gemini schema/citations + /ai/validate | Gemini thật PASS ở API ngày 19/11, đúng hạn nộp/ngân sách, mở hai nguồn, từ chối khi thiếu dữ liệu hoặc mất quyền. Bằng chứng | Chrome release local PASS với Gemini thật, tổng hợp hai ghi chú và mở đúng nguồn. Ngày 21/11 đã kiểm tra thêm câu hỏi tổng quan ba nguồn và “deadline” khớp “hạn nộp” | Emulator API 36 debug PASS với Gemini thật, tổng hợp hai ghi chú và mở đúng nguồn | Chưa deploy/demo | Chưa quay | Đánh giá prompt injection ở Gemini thật, public Web và Android release chưa chạy. BM25 có giới hạn từ đồng nghĩa. |
| 29 | UI/UX/accessibility/adaptive | 0.5 | Shared design_system/prism/localizations; PC/phone DocumentWorkspace; docs/UI_UX_DESIGN | Theme/geometry/200%/privacy/base/draft tests; theme + document evidence09/10 | Actual Chrome rich editor8flows/5viewport/14ảnh PASS09/10; ordering bản sửa xem INDEX | Historical API36 UI/studio/protected/profile; source Quill mới native NOT RUN | Chưa deploy/demo | Chưa quay | NVDA/TalkBack/native IME/physical/FPS current-source/history/deep-link/release-all chưa đủ |
| 30 | Kiến trúc/state/automated tests | 0.5 | One Flutter core/ChangeNotifier/domain/data/UI; API/vault/schema2/SSE/email/AI/ordering | evidence/2026-10-10-ordering-and-docs/check-with-focus-final.txt; architecture + matrix đồng bộ | Format/analyze sạch/234 Flutter/109 backend PASS10/10; Chrome workspace/ordering scopes riêng | Integration code có; historical actual native PASS; rich editor runtime mới NOT RUN | Chưa deploy/demo | Chưa quay | Clean clone/critical integration source mới/release/full rubric/teamwork còn thiếu |
| 31 | Offline persistence và sync | 0.5 | Sembast/account vault + encrypted ordinary projection + password cache/draft/immutable ops | performance07/10/rollback/lost ACK/lock/empty projection; protection05/10 | Actual ordinary draft offline reload/restored/same-ID sync PASS debug; protected historical local release | Actual ordinary failed socket65530/platform keys/file close-reopen/reconnect same-ID PASS debug; protected historical | Chưa deploy/demo | Chưa quay | Cold first-load/OS kill/Wi-Fi toggle/quota/eviction/multi-tab/key backup/physical/release còn thiếu |
| 32 | Build và public deployment | 0.5 | Flutter Web/Android + backend/Dockerfile/scripts/build.ps1 | Web release/APK debug compile PASS09/10; source sửa Web build xem INDEX | IMPLEMENTED local build/static-only worker; public HTTPS NOT RUN | APK debug compile PASS09/10; final signing/install/run NOT RUN | Chưa public deploy | Chưa quay | Release hoãn theo người dùng; cần public backend/Web, production signing, clean-clone/final artifact |

Ngày 22/11/2026, mục **Giao diện → Bảng màu giao diện** có 10 bảng phối sáng/tối, gồm bốn lựa chọn mới Rạn san hô, Hạ chí, Cực quang và Đầm phá. Chi tiết trong docs/COLOR_PALETTES.md.
