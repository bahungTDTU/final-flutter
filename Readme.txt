NOTETOGETHER
===========

1. PROJECT AND AUTHORS

NoteTogether is a cross-platform note-management application submitted for
course 503107. The Flutter project targets Web and Android.

Student ID | Full name       | GitHub username
-----------+-----------------+----------------
523K0006   | Nguyễn Bá Hùng  | bahungTDTU
523K0014   | Nguyễn Bảo Long | Long-D176

GitHub repository: https://github.com/bahungTDTU/final-flutter

2. REQUIRED SDK VERSIONS AND TOOLS

Use Flutter 3.47.1 stable to match the main CI configuration. The project's
minimum supported Flutter version is 3.47.0, with a separate CI job for it.
Dart must be >=3.13.0 and <4.0.0, as declared in pubspec.yaml. Use the Dart SDK
bundled with Flutter. pubspec.lock records a Flutter dependency floor of
3.44.0; the project's minimum CI configuration is Flutter 3.47.0.

The backend requires Python 3.12. Android builds require the Android SDK,
platform-tools, and the SDK/NDK components requested by Flutter. CI uses
Temurin JDK 21; Java and Kotlin compilation target JVM 17.

android/app/build.gradle.kts takes compileSdk, targetSdk, minSdk, and
ndkVersion from the Flutter Gradle extension. These values are not pinned
numerically in this repository. The submitted APK's minimum Android version
must be recorded from its final manifest in section 14.

Put Flutter, the JDK, and Android platform-tools on PATH. The commands below
use PowerShell and run from the repository root. Python commands use the
project's virtual environment. Docker Engine and Docker Compose are needed
only for the container deployment option.

3. SUPPORTED PLATFORMS

Platform | Delivery               | Scope
---------+------------------------+----------------------------
Web      | Flutter Web over HTTPS | Chrome and Edge
Android  | Signed release APK     | Emulator or physical device

The submission does not target iOS, Windows, macOS, or Linux desktop.

4. BACKEND AND HOSTING TECHNOLOGIES

The backend uses FastAPI and Uvicorn with SQLite for accounts, notes,
permissions, preferences, and attachment data. Argon2 hashes passwords.
Server-Sent Events (SSE) notify clients of changes; clients then reload data
through authenticated API requests. Events do not carry note content.

SMTP provides account-verification and password-reset emails. Gmail is
supported through the backend SMTP configuration. Gemini provides note
summaries and question answering using saved notes the caller may access.
The Gemini API key stays on the backend and is never included in Flutter.

Docker Compose runs the backend with persistent storage. The Azure deployment
uses a virtual machine and Caddy for HTTPS, static Flutter Web hosting, and
same-origin API reverse proxying. GitHub Actions packages and deploys the
Web application and backend. See section 13 for the public endpoints and
required deployment settings.

5. ARCHITECTURE AND STATE MANAGEMENT

The client separates presentation, application state, data access, and domain
models. State management uses Flutter ChangeNotifier and listener-based UI
updates.

Layer  | Location    | Responsibility
-------+-------------+------------------------------------------------
UI     | lib/ui/     | Screens, widgets, editor, and user actions
State  | lib/state/  | Session, drafts, synchronization, feature state
Data   | lib/data/   | HTTP/SSE, local database, encryption, file I/O
Domain | lib/domain/ | Models, validation, and pure transformations

AppController is the application facade. It owns authentication, the note
list, drafts, and the note outbox, and coordinates persistence and sync.
LabelCatalogue manages labels and their pending changes. PreferencesState
manages layout, theme, palette, font size, language, and pending preferences.
AvatarState manages avatar bytes, revisions, and loading errors.
WorkspaceActions implements planner, focus, favorites, collections, and
personal templates. RealtimeLink manages SSE and lifecycle-aware refreshes.

ProtectedVaultStore manages password-encrypted locked-note storage.
recovery_archive.dart preserves unsent edits when access is lost or the
source note becomes locked. WriteQueue serializes local writes.
ProtectedReader, ShareSession, AttachmentSession, AiSession, and
SecuritySession hold state for individual screens or dialogs.

Conditional exports select Web/native database and attachment adapters.
Editors retain their note ID and base revision; AppController coordinates
synchronization.

Flutter UI -> AppController / feature state -> HTTP API -> FastAPI
                         |                       ^           |
                         |                       | SSE       +-> SQLite
                         +-> LocalStore/Sembast  +-----------+-> SMTP
                         +-> Domain models                   +-> Gemini

6. LOCAL PERSISTENCE AND SYNCHRONIZATION

Sembast uses IndexedDB on Web and a database file in the application-support
directory on Android. EncryptedAccountStore encrypts account snapshots with
AES-256-GCM, including drafts, pending operations, and recovery data. Session
data has its own encrypted envelope. Device keys use flutter_secure_storage.
Accounts have separate local storage namespaces.

Drafts are persisted locally before valid edits become pending note changes.
Invalid drafts remain available for correction. Each outbox operation has
an op_id, note_id, base_revision, and immutable payload. Retries reuse the
operation identity so the server can recognize duplicate requests. Labels
synchronize before notes. The client retries periodically at 15-second
intervals and supports manual synchronization; SSE triggers refreshes.

A revision mismatch returns HTTP 409. The client preserves the conflicting
edit so the user can keep the server version or create a recovery copy with
a new UUID. It does not silently overwrite a newer server note. Access loss
or a newly locked source moves unsent edits into encrypted recovery storage.
When multiple people edit a shared note, their profile pictures or initials
appear in the editor toolbar. While online, the client groups edits made
within about 300 ms and merges changes to the title and formatted body from
the same base revision. If two people rewrite the same passage, it preserves
the draft for the user to resolve. This also applies to shared locked notes
after unlocking. Owners and editors can type immediately after unlocking.
Viewers can request edit access. The owner sees an in-app notice and can
approve or decline. For a locked note, the owner unlocks it to review the
request. After approval, the recipient unlocks again to start editing.
Preferences use a separate outbox, field-level server merges, and operation
IDs. Last-server-accepted behavior for preferences does not apply to notes.

Logging out clears the session and displayed state. Offline access to a
locked note requires a valid downloaded vault and its password. Reconnection
requires server authorization and unlock-grant validation before syncing.
An unlocked note stays open while it is visible in the foreground, including
while the user is only reading. The client renews the online grant once a
minute, subject to the server checking access and the current note password
version. Closing the note, switching browser tabs, or leaving the app locks
it again, with the file-picker behavior described in section 15.
Local encryption is not end-to-end encryption; the backend can read stored
note and attachment content.

New-account login, sharing changes, attachments, and AI require connectivity.
Attachment metadata and bytes are held in memory, outside Sembast, the note
outbox, and recovery snapshots. There is no durable offline attachment queue.
The Web offline shell caches static application assets, not API responses or
attachment files. Initial loading and caching require connectivity.

7. IMPORTANT THIRD-PARTY PACKAGES

Flutter versions below are resolved in pubspec.lock. Backend versions are
pinned in backend/requirements.txt.

Package                | Version | Purpose
-----------------------+---------+---------------------------------------
http                   | 1.6.0   | HTTP API requests and binary transfers
sembast                | 3.8.11  | Local database
sembast_web            | 2.4.6   | IndexedDB database adapter
path_provider          | 2.1.6   | Native application storage directory
cryptography           | 2.9.0   | Account and protected-vault encryption
flutter_secure_storage | 11.2.0  | Platform storage for encryption keys
file_selector          | 1.1.0   | System file picker
video_player           | 2.14.0  | Attachment video playback
flutter_quill          | 11.6.0  | Rich-text editing
dart_quill_delta       | 10.8.3  | Merging edits from a common base revision
markdown               | 7.3.0   | Markdown parsing
uuid                   | 4.6.0   | Note and synchronization operation IDs
fastapi                | 0.142.2 | Backend HTTP API
uvicorn                | 0.54.0  | ASGI server
argon2-cffi            | 25.1.0  | Password hashing
pillow                 | 12.3.0  | Image validation and normalization
pydantic               | 2.13.5  | Request validation
python-dotenv          | 1.2.4   | Environment-file loading
httpx                  | 0.28.1  | Backend HTTP client and API testing
pytest                 | 9.1.1   | Backend tests

flutter_test and integration_test are supplied by the Flutter SDK.

8. INSTALLATION

Install the SDKs listed in section 2, then run:

    flutter pub get --enforce-lockfile
    py -3.12 -m venv .venv
    .\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt
    if (!(Test-Path .env)) { Copy-Item .env.example .env }

Configure .env as described in section 12. Keep secrets outside version
control. scripts/setup.ps1 is an alternative dependency-installation helper;
it does not create .env. It accepts -Python, and the helper scripts locate
Flutter through FLUTTER_BIN or PATH.

9. LAUNCHING THE PROJECT LOCALLY

In terminal 1, start the backend:

    .\.venv\Scripts\python.exe -m uvicorn backend.app:create_app --factory --host 127.0.0.1 --port 8000 --env-file .env

In terminal 2, start Flutter Web:

    flutter run -d chrome --web-port 7357 --dart-define=API_URL=http://127.0.0.1:8000

Use -d edge instead for Edge. WEB_ORIGINS must include the browser origin;
.env.example includes http://localhost:7357 and http://127.0.0.1:7357.

For Android, list available devices and select the intended device:

    flutter devices
    $androidDeviceId = Read-Host 'Enter the Android device ID'

For a standard Android Studio emulator:

    flutter run -d $androidDeviceId --dart-define=API_URL=http://10.0.2.2:8000

For a USB-connected Android device using adb port forwarding:

    adb -s $androidDeviceId reverse tcp:8000 tcp:8000
    flutter run -d $androidDeviceId --dart-define=API_URL=http://127.0.0.1:8000

These launch commands use debug mode. The Android debug manifest permits
HTTP. Release builds require an HTTPS API. On a phone, 127.0.0.1 refers to
the phone itself unless adb reverse forwards the port to the computer.

To serve a local Web release bundle instead of using the debug runner:

    .\scripts\start_web.ps1 -Rebuild -ApiUrl http://127.0.0.1:8000

This builds and serves build/web at http://127.0.0.1:7357. Rebuild after source
changes. scripts/start_backend.ps1 is an alternative local backend launcher.

10. RUNNING TESTS AND STATIC CHECKS

Flutter unit and widget tests:

    flutter test

Backend tests:

    .\.venv\Scripts\python.exe -m pytest backend/tests -q

Formatting and static analysis:

    dart format --output=none --set-exit-if-changed lib test integration_test test_driver
    flutter analyze

Android integration test, with the local backend running and the emulator
selected as in section 9:

    flutter test integration_test/note_flow_test.dart -d $androidDeviceId --dart-define=API_URL=http://10.0.2.2:8000

For a USB device, run adb reverse as in section 9 and use
--dart-define=API_URL=http://127.0.0.1:8000 instead.

Use a dedicated local backend and test device/profile. The integration test
registers a new account, creates server data, logs out any stored session,
and leaves its server account behind. It covers registration through the
controller, editor auto-save, database reopening, offline edits and creation,
and synchronization after reconnection.

Representative unit tests in test/domain_test.dart:
  - Pinned time is descending, unpinned follows, tie-break is stable
  - Invalid draft persists without creating remote operations
  - Offline operations preserve immutable payload and sequential base revisions

Representative widget tests in test/widgets_test.dart:
  - A failed older draft does not mark a newer saved draft as failed
  - Closing an editor with a pending draft retires its timer
  - Repeated back while saving returns to the library once

Integration scenario in integration_test/note_flow_test.dart:
  - Real backend registration, auto-save and persistent reopen

11. PRODUCING RELEASE BUILDS

Web release using the submission API endpoint:

    flutter build web --release --no-web-resources-cdn --dart-define=API_URL=https://notetogether-029218.malaysiawest.cloudapp.azure.com
    .\.venv\Scripts\python.exe scripts/prepare_web_offline.py

Output: build/web. The Python step generates the offline shell manifest for
that bundle. Serve the directory over HTTP/HTTPS. scripts/build.ps1 -Target
web also performs the offline preparation step.

For Android release signing, generate a private upload keystore. keytool
prompts for passwords interactively:

    keytool -genkeypair -v -keystore android/upload-keystore.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000

Create android/key.properties with the following four lines, replacing the
two placeholders privately with the keystore credentials:

    storeFile=upload-keystore.jks
    keyAlias=upload
    storePassword=<fill in the submission copy>
    keyPassword=<fill in the submission copy>

storeFile is relative to android/. Keep key.properties and the keystore
private and backed up. Gradle rejects release tasks when signing information
is missing, the keystore is absent, or the configured identity is a debug key.

Build the APK:

    flutter build apk --release --dart-define=API_URL=https://notetogether-029218.malaysiawest.cloudapp.azure.com

Output: build/app/outputs/flutter-apk/app-release.apk.

After signing and validating the APK, prepare its submission location:

    New-Item -ItemType Directory -Force release | Out-Null
    Copy-Item build/app/outputs/flutter-apk/app-release.apk release/app-release.apk
    Get-FileHash release/app-release.apk -Algorithm SHA256

The CI Build smoke job builds a Web release and an Android debug APK. The
signed release APK is produced separately with private signing credentials.

12. CONFIGURATION AND ENVIRONMENT

The backend reads these settings from its environment. The launch command
in section 9 loads .env explicitly. Restart the backend after changing it.

Variable             | Meaning / default
---------------------+-----------------------------------------------------
NOTETOGETHER_DB      | SQLite file; backend/state/app.sqlite3
WEB_ORIGINS          | Comma-separated allowed browser origins
SMTP_HOST            | SMTP host; inferred for a Gmail sender
SMTP_PORT            | 587 for STARTTLS; 465 for SSL if not explicitly set
SMTP_SECURITY        | starttls or ssl; default starttls
SMTP_USERNAME        | SMTP login; Gmail address for Gmail SMTP
SMTP_PASSWORD        | SMTP secret; Gmail App Password for Gmail SMTP
SMTP_FROM            | Sender address; defaults to username for Gmail
SMTP_TIMEOUT         | Timeout in seconds; default 3, accepted range 1 to 6
SMTP_CA_FILE         | Optional custom TLS CA file; otherwise system roots
MAIL_OUTBOX_KEY_FILE | Mail key file; default database filename + .mail-key
GEMINI_API_KEY       | Backend-only Gemini key
GEMINI_API_KEY_FILE  | Optional file containing the Gemini key
GEMINI_MODEL         | Default gemini-3.1-flash-lite
GEMINI_IPV6          | 1 enables IPv6 egress to Gemini; default 0

For Gmail, set SMTP_USERNAME and SMTP_PASSWORD; SMTP_HOST and SMTP_FROM may
remain empty. Other SMTP providers require a host and sender configuration.
To disable email delivery, leave the host and both credentials empty. The
mail key file is created on the first configured send and must be preserved
with backend state.

Configure either GEMINI_API_KEY or GEMINI_API_KEY_FILE to enable Gemini;
the direct environment key takes precedence. Without a configured key,
AI is disabled. GEMINI_IPV6=1 requires working IPv6 connectivity.

API_URL is a Flutter compile-time --dart-define read by lib/main.dart. It is
not loaded from .env. Its default is http://127.0.0.1:8000. Rebuild the client
when changing the API endpoint. Use HTTPS for the public Web and release APK.

The root compose.yaml uses .env for variable substitution, persists backend
state in a named volume, and binds the API to loopback port 8000 by default.
BACKEND_PORT can override the host port. Its environment mapping does not
forward SMTP_CA_FILE or GEMINI_API_KEY_FILE; using those file-based options
in a container requires explicit environment entries and mounted files.

13. PUBLIC URLS AND DEPLOYMENT

Web application:
https://notetogether-029218.malaysiawest.cloudapp.azure.com

Backend API base (same origin):
https://notetogether-029218.malaysiawest.cloudapp.azure.com

Health endpoint:
https://notetogether-029218.malaysiawest.cloudapp.azure.com/health

GitHub repository:
https://github.com/bahungTDTU/final-flutter

The deployment workflow is .github/workflows/azure-web-deploy.yml. Set
AZURE_DEPLOY_HOST and AZURE_DEPLOY_USER as GitHub Actions variables, and
AZURE_DEPLOY_SSH_KEY and AZURE_DEPLOY_KNOWN_HOSTS as secrets for the
azure-production environment. The host must match the endpoint compiled
into the clients.

Automatic deployment follows a successful Quality workflow for a push to
master. Manual dispatch is also restricted to master. The workflow packages
the application, transfers it to the VM, and activates it through
deploy/azure/activate.sh. The Azure Compose override uses NOTETOGETHER_HOST
for the public DNS name and Caddy HTTPS configuration. Backend data and TLS
state use persistent volumes.

Check the service with:

    Invoke-RestMethod https://notetogether-029218.malaysiawest.cloudapp.azure.com/health

The response includes status, email_delivery, and ai. Provider configuration
status does not establish successful email delivery or a successful Gemini
request. Verify those features through the application before submission.

14. NATIVE ARTIFACT INFORMATION

Platform: Android
Application ID: vn.edu.notetogether.note_together
Default version name: 1.0.0
Default version code: 1
Build output: build/app/outputs/flutter-apk/app-release.apk
Planned submission location: release/app-release.apk

The version defaults come from pubspec.yaml (1.0.0+1). Explicit --build-name
or --build-number arguments override them. The release artifact is not
included in this checkout. Complete these fields for the submitted APK:

Field                              | Value
-----------------------------------+------------------------------
Final APK location or download URL | <fill in the submission copy>
Final version name / version code  | <fill in the submission copy>
Minimum Android version / API      | <fill in the submission copy>
Supported APK ABIs                 | <fill in the submission copy>
APK SHA-256                        | <fill in the submission copy>
Signing certificate SHA-256        | <fill in the submission copy>
Installation test device / OS      | <fill in the submission copy>

15. GRADING ACCOUNTS AND PRELOADED DATA

Complete the account details only in the private submission copy. No account
or note passwords are included in the public README.

Account    | Role   | Email                         | Password
-----------+--------+-------------------------------+------------------------------
Minh An    | Owner  | <fill in the submission copy> | <fill in the submission copy>
Khánh Linh | Editor | <fill in the submission copy> | <fill in the submission copy>

Prepare and verify these notes on the grading backend before submission:

  1. "Biên bản khảo sát thư viện" (Library survey minutes): owned by Minh An
     and shared with Khánh Linh with editor permission.
  2. "Lịch khảo sát thư viện" (Library survey schedule): a private sample note.
  3. "Phiếu phỏng vấn bạn đọc" (Library patron interview form): a private
     sample note.

Preloaded account/data verification: <fill in the submission copy>
Owner of each private sample note: <fill in the submission copy>
Locked sample note and its password: <fill in the submission copy>
Preloaded attachment names and note: <fill in the submission copy>

The repository does not provision these grading accounts or sample notes
automatically. Keep the accounts and their data available during grading.

For shared locked-note attachments, sign in as the owner or editor, unlock
the note, open "Quản lý đính kèm" (Manage attachments), use "Chọn tệp" (Choose files),
and then select "Tải tệp lên" (Upload files). Owners and editors can upload
and delete attachments; viewers use "Xem đính kèm" (View attachments) and can
only read and download them. The client
rechecks access when returning from the file picker. If the unlock session
expires or access changes, unlock the note again and select the files again.

16. KNOWN PLATFORM-SPECIFIC AND SHARED LIMITATIONS

Web:
  - Browser storage can be cleared or evicted. Local data is not a backup.
    Browser key storage does not provide Android Keystore-equivalent
    protection, and local encryption does not prevent XSS attacks.
  - Offline reopening requires an already cached application shell and local
    account data. API responses and attachment media are not cached by the
    offline worker.
  - Downloads are handed to the browser. The application cannot confirm that
    the browser saved the file to disk. Video playback depends on browser
    codec and autoplay support.

Android:
  - Release builds require HTTPS; cleartext HTTP is enabled only in the
    debug manifest used by the local launch instructions.
  - File selection uses the system picker. There is no direct camera flow.
    File export uses Android's document-creation dialog and a user-selected
    destination. Video playback depends on device codec support.
  - Opening a file picker can move the app into the background. Locked-note
    content is obscured and access is revalidated on return; an expired
    unlock session requires another unlock and file selection.

Shared behavior:
  - Attachments require connectivity. Uploads have no durable offline queue,
    background resume, or guarantee of completion after process termination.
    Closing the attachment dialog discards selections not yet uploaded.
  - Supported uploads are PNG/JPEG (10 MiB each) and MP4/PDF/TXT/CSV/ZIP
    (20 MiB each), with at most 10 active files and 100 MiB per note.
    Images are normalized to PNG. MP4 validation does not transcode codecs.
  - SSE invalidates cached views and triggers authenticated reloads. Live
    merge needs a shared base revision, and overlapping rewrites require
    manual resolution. Offline clients learn about permission revocation
    when they reconnect.
  - Periodic synchronization retries use a 15-second interval without
    exponential backoff. A forced shutdown before a database commit can
    lose the most recent edits.
  - Gemini uses saved server content and requires connectivity and provider
    quota. Rate limits are reported as AI_QUOTA. The backend currently asks
    Gemini to answer in Vietnamese, including when the UI is in English.
  - SQLite and the single-VM deployment are intended for a small deployment.
    Files already downloaded by an authorized user cannot be recalled.

17. SUPPORTING DOCUMENTATION

All paths below are relative to the repository root.

  docs/ARCHITECTURE.md                 Application layers and state
  docs/OFFLINE_SYNC.md                 Persistence, outbox, and conflicts
  docs/SECURITY_AND_PERMISSIONS.md     Authentication and access checks
  docs/SHARING_AND_PERMISSIONS.md      Sharing roles
  docs/NOTE_PROTECTION.md              Passwords, unlock grants, and vaults
  docs/REALTIME_COLLABORATION.md       SSE, editor presence, and live merges
  docs/PRIVATE_ATTACHMENTS.md          Attachment API and storage
  docs/AI_FEATURES.md                  Summaries and question answering
  docs/EMAIL_DELIVERY.md               SMTP and email queue
  docs/AZURE_WEB_DEPLOYMENT.md         Azure and Caddy deployment
  docs/RELEASE_AND_BACKUP.md           Release and backup procedures
  docs/TEST_PLAN.md                    Test scenarios
  docs/REQUIREMENTS_MATRIX.md          Requirement mapping
  docs/TEAM_CONTRIBUTIONS.md           Team information
  docs/adr/0001-local-backend-and-client.md
                                      Architecture decision record
