# Kiến trúc NoteTogether

## Các lớp

```
lib/ui/      màn hình và widget, chỉ đọc state và gọi hành động
lib/state/   ChangeNotifier và các lớp giữ state, luật nghiệp vụ
lib/data/    Api (HTTP), LocalStore (Sembast), realtime, tệp, mã hóa
lib/domain/  model và hàm thuần, không phụ thuộc Flutter UI
backend/     FastAPI + SQLite
```

Luồng: `ui → AppController → Api / LocalStore → FastAPI / Sembast`. Web và Android dùng chung
core Dart; khác biệt nền tảng nằm sau conditional export (`open_database_*.dart`,
`attachment_platform_*.dart`). Web lưu IndexedDB, Android lưu tệp trong application support.

## Trách nhiệm trong `lib/state/`

`AppController` là facade mà UI dùng. Nó giữ phiên đăng nhập, ghi chú, bản nháp, hàng đợi thao
tác và điều phối đồng bộ. Phần còn lại được giao cho các lớp riêng:

| Lớp | Trách nhiệm |
|---|---|
| `LabelCatalogue` | nhãn: thêm, đổi tên, xóa, đồng bộ, xung đột, migrate cache cũ |
| `PreferencesState` | grid/list, theme, bảng màu, cỡ chữ, ngôn ngữ và hàng đợi chờ server |
| `AvatarState` | ảnh đại diện đã cache và revision |
| `WorkspaceActions` | luật cho planner, focus, yêu thích, bộ sưu tập, mẫu riêng |
| `RealtimeLink` | kết nối SSE, foreground/background, gộp tín hiệu làm mới |
| `ProtectedVaultStore` | envelope mã hóa bằng mật khẩu của ghi chú khóa |
| `recovery_archive.dart` | hàm thuần chuyển chỉnh sửa chưa gửi vào khu khôi phục |
| `WriteQueue` | tuần tự hóa ghi local, báo lỗi ghi |

Các lớp riêng không gọi `notifyListeners`; `AppController` quyết định khi nào lưu và thông báo UI.
Những session theo route (`ProtectedReader`, `ShareSession`, `AttachmentSession`, `AiSession`,
`SecuritySession`) giữ dữ liệu nhạy cảm trong RAM và bỏ khi đóng màn hình hoặc đổi tài khoản.

## Lưu trữ và đồng bộ

- Snapshot mỗi tài khoản nằm ở key `account:<UUID>`, được `EncryptedAccountStore` mã hóa; bản
  nháp gõ liên tục ghi vào projection riêng `drafts:account:<UUID>`.
- `session` lưu token và profile trong envelope AES-GCM riêng.
- Mọi thay đổi được lưu local trước khi gửi. Thao tác chờ là bất biến, có `op_id` và
  `base_revision`; server trả 409 khi bản gốc đã cũ, client giữ bản của người dùng để xử lý.
- Mất quyền hoặc ghi chú bị khóa: chỉnh sửa chưa gửi chuyển vào khu khôi phục, không ghi đè nguồn.
- Đổi tài khoản tăng một số thế hệ; kết quả bất đồng bộ của tài khoản cũ bị bỏ qua.
- Editor giữ nguyên ID và base revision lúc mở.

Chi tiết: [OFFLINE_SYNC.md](OFFLINE_SYNC.md), [NOTE_PROTECTION.md](NOTE_PROTECTION.md).

## Backend

- SQLite, foreign keys; quyền và thay đổi nằm trong cùng transaction `BEGIN IMMEDIATE`.
- Opaque bearer token (server chỉ lưu SHA-256), mật khẩu và mật khẩu ghi chú băm Argon2.
- Client không tự gán được owner, role, verified hay trạng thái khóa qua payload đồng bộ.
- Ghi chú khóa chỉ trả `id/locked/revision/role/pinned_at/shared` trong danh sách. Đây không
  phải mã hóa đầu-cuối: server vẫn lưu nội dung để phục vụ người có quyền và grant.
- Realtime: trigger SQLite tăng bộ đếm, `GET /events` chỉ báo có thay đổi, client tải lại qua
  API có ACL. Đồng bộ định kỳ 15 giây là phương án dự phòng.
- Schema: `backend/schema.sql` và `backend/catalogue.py`.

Chi tiết: [SECURITY_AND_PERMISSIONS.md](SECURITY_AND_PERMISSIONS.md),
[SHARING_AND_PERMISSIONS.md](SHARING_AND_PERMISSIONS.md),
[REALTIME_COLLABORATION.md](REALTIME_COLLABORATION.md), [AI_FEATURES.md](AI_FEATURES.md),
[PRIVATE_ATTACHMENTS.md](PRIVATE_ATTACHMENTS.md), [EMAIL_DELIVERY.md](EMAIL_DELIVERY.md).

## Giới hạn

Không có OT/CRDT: hai người sửa cùng lúc được phát hiện bằng revision, không trộn tự động.
Tệp đính kèm chỉ hoạt động khi online. SQLite phù hợp quy mô nhỏ, không thiết kế nhiều instance.
`synchronize` vẫn nằm trong `AppController` vì gắn chặt với toàn bộ state đồng bộ.
