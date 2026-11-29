# Development Progress — WhereIsMyStuff 1.0.0

Status as of 2026-11-07. Only results that were actually run are recorded.

## Verification results

| Check | Result |
|---|---|
| `flutter pub get` (Flutter 3.38.5) | ✅ resolves |
| `flutter analyze` (whole project incl. tests) | ✅ **No issues found** |
| `flutter test` (unit + widget) | ✅ **140 tests passed** |
| Widget end-to-end flows (real app, in-memory DB) | ✅ onboarding → guest → dashboard; all tabs; add item through the form; natural-language search; dark theme |
| Supabase migrations on PostgreSQL 17 (PGlite) | ✅ all 4 migrations + seed apply; 0 public tables without RLS |
| `supabase/tests/rls_test.sql` | ✅ passed (isolation, households, invitations, removal, storage, QR, LWW, tamper protection) |
| `flutter build apk --debug` | ✅ built `app-debug.apk` |
| `flutter build apk --release` | ✅ `WhereIsMyStuff-release.apk` 95.6 MB, release-signed (v2), label WhereIsMyStuff, 1.0.0 (1) |
| Release APK on a device/emulator | ⚠️ **not run** — only 32-bit x86 emulators available (unsupported by Flutter release); no phone attached |
| Supabase project `gnlarlghehkeulvmajvx` | ✅ app configured & release APK connected · Auth reachable (email sign-up on, confirm email on) · ⚠️ **database tables not created yet** — run `supabase/setup_all.sql` (docs/14) |
| Screenshots of real screens (normal + 130 % text) | ✅ 30 screens rendered, no layout overflow at 100 % or 130 % text (`screenshots/`) |
| Integration tests (`integration_test/`) | ⚠️ written and analyzer-clean, **not run** — no emulator/phone was attached |
| Real Supabase project, real camera/biometrics/notifications on a phone | ⚠️ **not tested here** — requires your project and a device |

Bugs found and fixed during verification: dashboard search bar partially untappable (outside hit-test bounds); NULL role checks in 6 household SQL functions that let outsiders pass permission checks; layout overflows in room cards, insight tiles, item grid cards and status pills at large text; favourite animation assertion; stale shared data after leaving a household (now pruned on full re-sync).

## Feature checklist

### Core
- [x] Splash, onboarding (3 pages, skip, persisted)
- [x] Email sign up / login / logout / verify email / forgot & reset password; secure session (Keystore/Keychain)
- [x] Guest mode (local only) + import of guest data into a new account
- [x] Premium dashboard (greeting, search, assistant, stats, quick actions, attention card, progress, favorites, recent, frequently used, recently viewed places, getting-started checklist, all tools)
- [x] Items CRUD, multiple photos (camera/gallery, compressed), receipts & warranty attachments, cover photo
- [x] Categories (built-in + custom), custom tags, condition, quantity, purchase date/price, serial, warranty, expiry, notes
- [x] Multiple homes, rooms, unlimited nested containers (cupboard, wardrobe, drawer, shelf, box, bag, container, custom) with capacity
- [x] Add/edit/reorder/move/delete locations; deletion moves items or leaves them unassigned — never deletes them
- [x] Favorites, single & bulk move, item history timeline
- [x] Natural-language offline search, scope ("everything in the garage"), typo tolerance, history, suggestions, did-you-mean
- [x] Where Is It? assistant (record-based only)
- [x] QR generate, save to gallery, share, print (3 templates), scan, invalid/deleted/unauthorized handling, deep links
- [x] Light & dark themes; profile & settings; account deletion (Edge Function)
- [x] Offline database, outbox sync, pull with cursors, LWW conflicts, retries/backoff, tombstones, image upload queue

### Advanced
- [x] Household: create, invite by email, accept/decline/revoke, roles owner/admin/member, share/unshare homes, leave, transfer, delete — enforced in SQL
- [x] Family activity feed
- [x] Reminders (warranty, expiry, document, maintenance, custom; repeat) + local notifications + notification center
- [x] Missing-item recovery, duplicate detection
- [x] Box organizer, QR box management, bulk add/remove/move, label sheets
- [x] Lending tracker with due dates, overdue tracking, return reminders
- [x] Shopping & replacement list linked to inventory
- [x] Documents vault (photo/PDF, last-4 number hint, expiry, renewal reminder, biometric lock)
- [x] Maintenance tracker with recurring due dates and service history
- [x] CSV/PDF export with privacy defaults, backup & restore ZIP (merge/replace, never deletes), CSV import

### Premium / future-ready
- [x] Smart storage recommendations; inventory insights with charts
- [x] Moving-home mode (boxes, packing status, fragile, destination, checklist, labels)
- [x] Command palette, multi-select bulk actions, archive, recently deleted (30 days)
- [x] Biometric app lock, hide prices/serials
- [x] Localization infrastructure: English + Urdu (RTL) for navigation, onboarding and common UI
- [x] Accessibility: semantic labels, 48 dp targets, text scaling, reduced motion

## Known limitations (honest list)
1. **Urdu is partial** — navigation, onboarding, dashboard basics and common actions are translated; most feature screens are still English strings. Adding keys to `lib/l10n/app_ur.arb` is the remaining work.
2. **No OS background sync** — sync runs on start, resume, connectivity change, every 5 min in the foreground and on demand (no WorkManager job).
3. **Last-write-wins** uses device time; a phone with a wrong clock can win a conflict incorrectly (history still shows both changes).
4. **Email delivery** — Supabase's default sender only reaches your team; configure free custom SMTP before launch (docs/06).
5. **Free storage = 1 GB** (~4,000 photos). Thumbnails are decoded at display size on devices; no server-side image transforms (paid feature).
6. **Backup ZIP is not encrypted** — the app warns before sharing it.
7. **Legal texts and support email are templates** — review before publishing.
8. Integration tests and device features (camera, biometrics, notifications, printing) were not run on hardware in this environment.
9. Restoring another household member's rows from a backup may be rejected by RLS when syncing (local copy remains).
10. Dependencies are pinned for Flutter 3.38.5; newer major versions need a Flutter upgrade (docs/07).
