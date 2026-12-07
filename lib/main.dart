import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'data/food_catalog.dart';
import 'data/reminders.dart';
import 'l10n.dart';
import 'family/family_remote.dart';
import 'platform/platform.dart';
import 'screens/home_screen.dart';
import 'state/app_scope.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Jost'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await initializeDateFormatting();
  final state = AppState(
    catalog: FoodCatalog.parse(await rootBundle.loadString('assets/food.seed.json')),
    storage: createStorage(),
    remote: familyDatabaseUrl.isEmpty ? null : FirebaseRemote(familyDatabaseUrl),
  );
  await state.load();
  runApp(SealedApp(state: state));
  state.familySync.start();
  await startWebApp();
  await ReminderScheduler(state).start();
}

extension on AppLanguage {
  Locale get locale => Locale(languageCode, countryCode);
}

class SealedApp extends StatefulWidget {
  const SealedApp({super.key, required this.state, this.remindOnOpen = kIsWeb});

  final AppState state;

  /// Sul web non ci sono notifiche programmate: le scadenze si mostrano all'apertura.
  final bool remindOnOpen;

  @override
  State<SealedApp> createState() => _SealedAppState();
}

class _SealedAppState extends State<SealedApp> {
  late AppLanguage _language = widget.state.profile.language;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_languageChanged);
  }

  @override
  void dispose() {
    widget.state.removeListener(_languageChanged);
    super.dispose();
  }

  /// I testi non passano dall'albero dei widget: al cambio di lingua si
  /// ridisegna tutto, conservando la schermata aperta.
  void _languageChanged() {
    if (_language == widget.state.profile.language) return;
    setState(() => _language = widget.state.profile.language);
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) => AppScope(
        state: widget.state,
        child: MaterialApp(
          title: 'Sealed',
          debugShowCheckedModeBanner: false,
          // Sul web è anche il colore della barra di stato.
          color: SealedColors.background,
          theme: buildTheme(),
          locale: _language.locale,
          supportedLocales: [for (final language in AppLanguage.values) language.locale],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => _withBrowserMargins(
            context,
            AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.dark, child: child!),
          ),
          home: HomeScreen(remindOnOpen: widget.remindOnOpen),
        ),
      );
}

Widget _withBrowserMargins(BuildContext context, Widget child) {
  final media = MediaQuery.of(context);
  final margins = browserSafeArea();
  if (margins == EdgeInsets.zero) return child;
  return MediaQuery(data: media.copyWith(padding: margins, viewPadding: margins), child: child);
}
