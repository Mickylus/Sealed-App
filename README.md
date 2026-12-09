# Sealed

Keep track of your vacuum-sealed containers: scan the QR code on the lid or bag, pick the food and
see what expires first. Works offline, in English and Italian. No account: your data stays on your device,
unless you choose to share your containers with your family.

**Open the app: <https://mickylus.github.io/Sealed-App/>**

> Sealed is an independent, unofficial project. It is not made, endorsed or supported by ZWILLING.
> "ZWILLING" and "FRESH & SAVE" are trademarks of their owner and are mentioned here only to say which
> containers the app can recognise. Graphics are original, except for the food icons credited below.

## How it works

1. **Scan a container.** Point the camera at the QR code on the lid or bag, read it from a photo, hold the
   phone near an NFC tag (Android only) or type the code printed next to the QR. The app recognises the
   size and type of known containers (boxes, bowls and bags); an unknown code lets you choose the size
   yourself. You can also add a container without any code.
2. **Say what is inside.** Pick a food from the catalogue (or create your own), where it is kept
   (fridge, freezer, zero-degree zone or pantry), whether it is vacuum sealed and the date it was stored.
3. **Get the expiry date.** Sealed estimates it from the catalogue's storage times, which you can adjust
   for each food, or you can set the date by hand.
4. **Use what expires first.** The inventory sorts your containers by expiry date and highlights those that
   have expired or expire within two days. Search and filter by storage place, switch between list and card
   view, and mark an item as eaten or thrown away when you are done (with undo).
5. **Get reminded.** On Android you get a notification a few days before the expiry date and on the day
   itself, at the time you choose. In the web app the list of what is expiring is shown when you open it.
   With a computer that is always on, such as a Proxmox server, you can also get a daily e-mail:
   see [notifier](notifier/README.md).

Everything is saved on the device. **Profile → Export data** makes a backup file (photos included) that you
can import on another phone, Android or iPhone.

### Family

**Profile → Family** creates a group. Whoever scans its QR code sees and edits the same containers, usually within
10 seconds while the app is open. Shared data is encrypted on the device (AES-256-GCM) with a key found only in the
invitation, then stored in a Firebase Realtime Database. Every device keeps a full copy and works offline; if two
people change the same container, the latest change wins.

## Installation

Sealed is a Flutter app. **On phones, use the web app**: it installs from the browser, needs no app store
and works offline after the first launch.

### iPhone and iPad (web app)

1. Open <https://mickylus.github.io/Sealed-App/> in **Safari**.
2. Tap **Share**, then **Add to Home Screen**, and leave **Open as Web App** on if you see it.
3. Open Sealed from the new icon, once while online, and check **Profile → Settings → Works offline**.

Enter your data in the app opened from the icon: iPhone keeps it separate from the Safari tab.
Export your data regularly (**Profile → Export data**): deleting the icon deletes the data.

### Android (web app)

1. Open <https://mickylus.github.io/Sealed-App/> in **Chrome**.
2. Open the **⋮** menu and tap **Install app** (or **Add to Home screen**).
3. Open Sealed from the new icon, once while online, and check **Profile → Settings → Works offline**.

If you want NFC tags and real notifications, build and install the native Android app instead
(see [Development](#development)): `flutter build apk --release`, then copy the APK from
`build/app/outputs/flutter-apk/` to the phone.

### What differs between the native app and the web app

| | Android app | Web app (iPhone, Android, desktop) |
| --- | --- | --- |
| QR code from camera or photo | yes | yes |
| NFC tags | yes | not available |
| Expiry reminders | notifications | list shown when the app opens |
| Data | app folder | browser storage (IndexedDB) |
| Updates | reinstall the APK | automatic: the app offers to reload |

To move from one to the other, export your data there and import the same file here. It works both ways,
photos included.

## Technologies

| Area | What is used |
| --- | --- |
| App framework | [Flutter](https://flutter.dev) 3.47.9 and Dart, one code base for Android and the web |
| QR scanning | `mobile_scanner` (camera) and [zxing-wasm](https://github.com/Sec-ant/zxing-wasm) (reading QR codes from photos in the browser) |
| QR generation | `qr`, for family invitations |
| NFC | native Android code behind a platform channel |
| Local storage | JSON files on Android (`path_provider`), IndexedDB in the browser (`web`) |
| Notifications | `flutter_local_notifications` and `timezone` |
| Encryption | `cryptography` (AES-256-GCM) for family sharing |
| Sync | Firebase Realtime Database through its REST API (`http`) |
| Photos and files | `image_picker`, `file_picker`, `share_plus` |
| Languages | `flutter_localizations` and `intl`, with English and Italian texts side by side in `lib/l10n.dart` |
| Offline web app | a service worker generated by `tool/build_web.dart`, plus a web app manifest |
| Hosting and CI | GitHub Pages and GitHub Actions |
| Font | [Jost](https://github.com/indestructible-type/Jost), bundled with the app |

## Tips

- **Open the web app once while online** after installing it and after each update, so every file is saved
  for offline use. **Profile → Settings → Works offline** tells you when it is ready.
- **Export your data often.** Browser storage can be cleared by the system, and on iPhone deleting the home
  screen icon deletes the data. The backup file is also the way to move between devices.
- **Check the storage times.** Catalogue times are indicative: adjust them in the food catalogue to match your
  habits, and always check food before eating it. The catalogue (about 180 foods) gives fridge, freezer,
  pantry and 0 °C zone times taken from FDA/USDA, Clemson and University of Nebraska charts, the Italian
  Ministry of Health and Liebherr's storage guide, choosing the more prudent value. Vacuum times are prudent
  estimates: in the fridge, vacuum sealing extends quality but not safety, so raw fish, leftovers, fresh
  cheese and raw produce keep the same days as without vacuum.
- **Set storage place and vacuum correctly.** The estimate depends on where the food is kept and on whether it
  is really vacuum sealed: a container left in the fridge without vacuum lasts much less.
- **Allow the camera.** If the scanner shows "Camera access denied", allow it in the phone or site settings, or
  type the code instead.
- **Self-hosting with family sharing?** Use your own Firebase database (see below); the invitation QR code is
  the only key to the shared data, so share it only with people you trust.

## Development

Flutter 3.47.9.

```bash
flutter pub get
flutter run                                              # Android
flutter run -d chrome                                    # web, without offline support
flutter test
flutter test --platform chrome test/web                  # browser storage (Linux or macOS)
dart run tool/build_web.dart --base-href /Sealed-App/    # complete web app in build/web
flutter build apk --release                              # Android APK
(cd notifier && dart pub get && dart test)               # daily e-mail program
```

If you publish your own copy, use your own Firebase Realtime Database with
[these rules](firebase/database.rules.json): set its address in `lib/family/family_remote.dart`, or pass
`--dart-define=FAMILY_DB=https://….firebasedatabase.app`. An empty address turns family sharing off.

Use the build script instead of plain `flutter build web`: it also generates the service worker, with
the list and hash of every file to keep offline. Each push to `main` runs the tests and publishes the
app with GitHub Actions ([pages.yml](.github/workflows/pages.yml)). In the repository settings,
**Pages → Source** must be **GitHub Actions**.

| Path | Content |
| --- | --- |
| `lib/models`, `lib/logic` | foods, containers, profile, expiry dates |
| `lib/data` | catalogues, storage (file or IndexedDB), backup, reminders, NFC |
| `lib/family` | encrypted family sharing |
| `firebase` | security rules of the shared database |
| `lib/platform` | what differs between phone and browser |
| `lib/state` | `AppState` and `AppScope` |
| `lib/screens`, `lib/widgets` | user interface |
| `lib/l10n.dart` | languages |
| `web`, `tool` | page, icons, offline use, build script |
| `notifier` | daily e-mail with the family's expiring food, for a home server |

## Licence

[MIT](LICENSE). Bundled third-party files keep their own licences: the Jost font
([OFL](assets/fonts/OFL.txt)), the fallback fonts ([notices](web/fallback-fonts/LICENSE.txt)) and
zxing-wasm ([notices](web/vendor/zxing/LICENSE.txt)).

Fourteen food icons come from [30 Foods Icons](https://dribbble.com/shots/1682997-30-Foods-Icons-Free-Icon-Set) by
zeuero, offered as a free download, and are not covered by the MIT licence. The other food icons were drawn for Sealed.
