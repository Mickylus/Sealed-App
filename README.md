# Sealed

Keep track of your vacuum-sealed containers: scan the QR code on the lid or bag, pick the food and
see what expires first. Works offline, in English and Italian. No account: your data stays on your device,
unless you choose to share your containers with your family.

**Open the app: <https://mickylus.github.io/Sealed-App/>**

> Sealed is an independent, unofficial project. It is not made, endorsed or supported by ZWILLING.
> "ZWILLING" and "FRESH & SAVE" are trademarks of their owner and are mentioned here only to say which
> containers the app can recognise. Graphics are original, except for the food icons credited below.

## Install on iPhone

1. Open the address above in **Safari**.
2. Tap **Share**, then **Add to Home Screen**, and leave **Open as Web App** on if you see it.
3. Open Sealed from the new icon, once while online, and check **Profile → Settings → Works offline**.

Enter your data in the app opened from the icon: iPhone keeps it separate from the Safari tab.
Export your data regularly (**Profile → Export data**): deleting the icon deletes the data.

To move from Android, export there and import the same file here. It works both ways, photos included.

## Family

**Profile → Family** creates a group. Whoever scans its QR code sees and edits the same containers, usually within
10 seconds while the app is open. Shared data is encrypted on the device (AES-256-GCM) with a key found only in the
invitation, then stored in a Firebase Realtime Database. Every device keeps a full copy and works offline; if two
people change the same container, the latest change wins.

## What differs on the web

| | Android | iPhone (web app) |
| --- | --- | --- |
| QR code from camera or photo | yes | yes |
| NFC tags | yes | not available |
| Expiry reminders | notifications | list shown when the app opens |
| Data | app folder | browser storage (IndexedDB) |

The storage times in the catalogue are indicative. Always check food before eating it.

## Development

Flutter 3.47.9.

```bash
flutter pub get
flutter run                                              # Android
flutter run -d chrome                                    # web, without offline support
flutter test
flutter test --platform chrome test/web                  # browser storage (Linux or macOS)
dart run tool/build_web.dart --base-href /Sealed-App/    # complete web app in build/web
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

## Licence

[MIT](LICENSE). Bundled third-party files keep their own licences: the Jost font
([OFL](assets/fonts/OFL.txt)), the fallback fonts ([notices](web/fallback-fonts/LICENSE.txt)) and
zxing-wasm ([notices](web/vendor/zxing/LICENSE.txt)).

Fourteen food icons come from [30 Foods Icons](https://dribbble.com/shots/1682997-30-Foods-Icons-Free-Icon-Set) by
zeuero, offered as a free download, and are not covered by the MIT licence. The other food icons were drawn for Sealed.
