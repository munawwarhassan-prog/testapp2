# KU Confession

A Flutter mobile starter with a PHP/MySQL API and browser-based admin console. The supplied screenshots guide the dark violet community-feed and chat styling.

## Project layout

- `flutter_client/` - Flutter app source. Registration, login, confession feed/posting, identity-question verification, report submission, radius filtering, and local-first text chats are connected to the API.
- `backend/api.php` - JSON API, private profile encryption, moderation, radius search, and temporary message/media delivery.
- `backend/admin.php` - Admin dashboard for users, moderation, app assets, and advertisements.
- `backend/schema.sql` - MySQL tables and initial app settings.

## Local setup on Windows

1. Install Flutter stable with Android Studio, XAMPP (PHP 8.2+), and MySQL. Enable PHP extensions `pdo_mysql`, `sodium`, `fileinfo`, and `mbstring`.
2. Create and select a database first (for XAMPP, you can name it `ku_confession`). Import `backend/schema.sql` into that selected database with phpMyAdmin. For command line use `mysql -u root ku_confession < backend/schema.sql`. The schema only creates tables; it does not create or select a database.
3. Configure `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, and `APP_KEY` for the PHP process. On cPanel use the exact database and user names shown in MySQL Databases, including the account prefix; on XAMPP use `DB_HOST=127.0.0.1`, `DB_NAME=ku_confession`, and your local MySQL account. Generate a key once with `php -r "echo bin2hex(random_bytes(32)), PHP_EOL;"`; keep it private and do not rotate it after accounts have been created, or encrypted profile fields cannot be read.
4. Restart Apache after setting environment variables. Ensure the Apache user can write to `backend/uploads/` and `backend/private_media/`.
5. Open `http://localhost/ku-confession/backend/admin.php`. If the `admins` table is empty, the page displays a first-admin setup form; otherwise sign in with the existing admin email and password. Use a password of at least 14 characters. The CLI helper `php backend/seed_admin.php admin@example.com 'choose-a-long-password'` is also available for local setup.
6. The API is at `http://localhost/ku-confession/backend/api.php`.
7. In `flutter_client/`, run `flutter create .`, then `flutter pub get`. Add Android's `ACCESS_COARSE_LOCATION` permission to `android/app/src/main/AndroidManifest.xml`; on iOS, add `NSLocationWhenInUseUsageDescription` to `ios/Runner/Info.plist`.
8. Run on the Android emulator with `flutter run --dart-define=API_BASE_URL=http://10.0.2.2/ku-confession/backend/api.php`. For a physical phone, replace `10.0.2.2` with the development computer's LAN IP and allow Apache through the local firewall.

The app asks for location only when the user applies Nearby filters. It sends coordinates rounded to two decimal places (roughly kilometre-scale), and the feed returns rounded distance rather than coordinates. Users can still browse without location permission.

## Message and media lifecycle

Text is cached in a local SQLite database. Pending outgoing text is retried when its conversation is opened; incoming messages are saved locally before the client acknowledges them, and the server then deletes its queued copy. Unacknowledged messages and uploaded media expire after three days. Schedule `php backend/cleanup.php` daily with Windows Task Scheduler to remove expired rows/files and tokens.

The API has authenticated image/audio upload and one-time-recipient download routes with size and MIME checks. The current Flutter shell does not yet include image-picker/voice-recorder controls or local media-file caching; its microphone button is a placeholder. Connect those controls before treating media messaging as complete. Similarly, admin branding and ads are stored and exposed by `route=config`, but the Flutter shell still uses its starter theme and sample ad banner rather than rendering those remote settings.

## Build an APK with GitHub Actions

1. Push this repository to GitHub using the `main` branch. The workflow is `.github/workflows/android-apk.yml`.
2. In GitHub, open **Settings > Secrets and variables > Actions > Variables**, choose **New repository variable**, and set the name to `API_BASE_URL`. Set its value to the full HTTPS API URL, for example `https://your-domain.com/ku-confession/backend/api.php`.
3. Open the **Actions** tab, choose **Build Android APK**, then choose **Run workflow** and run it on `main`. The same workflow also runs when commits are pushed to `main`.
4. When it completes successfully, open the run, scroll to **Artifacts**, and download `ku-confession-apk`. Extract it and install `app-release.apk` on an Android device. The device must be able to access the API URL.

The APK is suitable for direct testing/sideloading. Publishing to Google Play requires configuring a private Android release signing key; never commit that key or its passwords to the repository. The workflow creates the Android platform project during each build, so generated Android files do not need to be committed.

## Before deployment

- Serve the API and admin over HTTPS, restrict CORS to the real app/web origins, and use a dedicated least-privilege MySQL account.
- Keep `APP_KEY`, database credentials, admin passwords, and uploaded private media outside source control. Back up the key separately; losing it makes encrypted real-name, phone, and email fields unreadable.
- Add request rate limiting, email verification, account recovery, stronger spam/abuse monitoring, and an approved privacy/retention policy before public launch. The verification endpoint throttles repeated wrong answers, but the wider API does not yet implement general rate limits.
- The app enforces an 18+ consent check at registration. Confirm that age gate, location handling, moderation rules, and data retention meet local law and KU policy.

The local workspace did not have Flutter, PHP, Composer, or MySQL installed, so runtime tests and a live server could not be run here.