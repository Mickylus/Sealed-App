import 'dart:io';

/// Impostazioni lette dal file di configurazione; le variabili d'ambiente
/// con lo stesso nome hanno la precedenza.
class Config {
  Config(this._values);

  final Map<String, String> _values;

  static const defaultPath = '/etc/sealed-notifier.env';
  static const defaultCatalog = '/usr/local/share/sealed-notifier/food.seed.json';

  static Config load({String? path, Map<String, String>? environment}) {
    final file = File(path ?? defaultPath);
    final values = <String, String>{};
    if (file.existsSync()) {
      values.addAll(parse(file.readAsStringSync()));
    } else if (path != null) {
      throw ConfigException('Configuration file not found: $path');
    }
    for (final MapEntry(:key, :value) in (environment ?? Platform.environment).entries) {
      if (_known.contains(key) && value.isNotEmpty) values[key] = value;
    }
    return Config(values);
  }

  static const _known = {
    'SEALED_INVITE',
    'GMAIL_USER',
    'GMAIL_APP_PASSWORD',
    'MAIL_TO',
    'LANGUAGE',
    'DAYS_BEFORE',
    'SEALED_CATALOG',
    'FAMILY_DB',
  };

  /// Righe `NOME=valore`, come quelle di un EnvironmentFile di systemd.
  static Map<String, String> parse(String text) {
    final values = <String, String>{};
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final equals = line.indexOf('=');
      if (equals <= 0) continue;
      var value = line.substring(equals + 1).trim();
      if (value.length >= 2 && (value[0] == '"' || value[0] == "'") && value.endsWith(value[0])) {
        value = value.substring(1, value.length - 1);
      }
      values[line.substring(0, equals).trim()] = value;
    }
    return values;
  }

  String _required(String name) {
    final value = _values[name]?.trim() ?? '';
    if (value.isEmpty) throw ConfigException('$name is missing in the configuration.');
    return value;
  }

  String get invite => _required('SEALED_INVITE');
  String get gmailUser => _required('GMAIL_USER');

  /// Google mostra la password per le app a gruppi di quattro lettere.
  String get gmailPassword => _required('GMAIL_APP_PASSWORD').replaceAll(' ', '');

  List<String> get recipients {
    final list = (_values['MAIL_TO'] ?? '').split(',').map((a) => a.trim()).where((a) => a.isNotEmpty).toList();
    return list.isEmpty ? [gmailUser] : list;
  }

  String get language => _values['LANGUAGE'] ?? 'it';

  int get daysBefore {
    final raw = _values['DAYS_BEFORE'] ?? '2';
    final days = int.tryParse(raw);
    if (days == null || days < 0 || days > 60) throw ConfigException('DAYS_BEFORE must be a number from 0 to 60.');
    return days;
  }

  String get catalogPath => _values['SEALED_CATALOG'] ?? defaultCatalog;
  String? get databaseUrl => _values['FAMILY_DB'];
}

class ConfigException implements Exception {
  const ConfigException(this.message);
  final String message;

  @override
  String toString() => message;
}
