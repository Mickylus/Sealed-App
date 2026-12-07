import '../l10n.dart';

enum ContainerKind {
  box,
  bowl,
  bag;

  String get label => switch (this) {
        box => tr('Box', 'Scatola'),
        bowl => tr('Bowl', 'Ciotola'),
        bag => tr('Bag', 'Borsa'),
      };
}

enum ContainerColor { green, gray }

/// Contenitore sottovuoto conosciuto, identificato dal codice stampato sul QR.
class ContainerType {
  const ContainerType(this.code, this.kind, this.size, [this.color]);

  final String code;
  final ContainerKind kind;
  final String size;
  final ContainerColor? color;

  bool get isBag => kind == ContainerKind.bag;

  String get description => switch (color) {
        null => tr('$size ${kind.label.toLowerCase()}', '${kind.label} $size'),
        ContainerColor.green => tr('Green $size ${kind.label.toLowerCase()}', '${kind.label} $size verde'),
        ContainerColor.gray => tr('Gray $size ${kind.label.toLowerCase()}', '${kind.label} $size grigia'),
      };
}

const containerCatalog = <ContainerType>[
  ContainerType('1M3J', ContainerKind.bag, 'L'),
  ContainerType('52WS', ContainerKind.bag, 'M'),
  ContainerType('6KND', ContainerKind.bag, 'S'),
  ContainerType('6IO3', ContainerKind.bag, 'S'),
  ContainerType('17F9', ContainerKind.bowl, 'L'),
  ContainerType('3XD9', ContainerKind.box, 'L', ContainerColor.green),
  ContainerType('0D36', ContainerKind.box, 'M', ContainerColor.gray),
  ContainerType('23KQ', ContainerKind.box, 'M', ContainerColor.green),
  ContainerType('31ZD', ContainerKind.box, 'S', ContainerColor.gray),
  ContainerType('0UNL', ContainerKind.bowl, 'S'),
  ContainerType('40KW', ContainerKind.box, 'L', ContainerColor.green),
  ContainerType('23KP', ContainerKind.box, 'M', ContainerColor.green),
  ContainerType('1DHZ', ContainerKind.bowl, 'M'),
  ContainerType('0KDV', ContainerKind.box, 'M', ContainerColor.green),
];

String _normalize(String raw) {
  var value = raw;
  try {
    value = Uri.decodeComponent(raw);
  } catch (_) {
    // Lascia il testo così com'è se contiene sequenze % non valide.
  }
  return value.toUpperCase().replaceAll(RegExp(r'\s'), '');
}

/// Trova il tipo di contenitore a partire dal testo letto dal QR
/// (può essere un URL con parametro `cc=` o il codice nudo).
ContainerType? findContainerType(String raw) {
  final normalized = _normalize(raw);
  final marker = RegExp(r'(?:[?&]|^)CC=([A-Z0-9]+)').firstMatch(normalized)?.group(1);
  final candidate = marker ?? normalized;
  for (final type in containerCatalog) {
    if (candidate == type.code) return type;
  }
  for (final type in containerCatalog) {
    if (candidate.contains(type.code)) return type;
  }
  return null;
}

/// Chiave univoca del contenitore: lo stesso contenitore letto via QR, da foto
/// o digitato a mano produce la stessa chiave (la versione web creava doppioni).
String containerKey(String raw) {
  final known = findContainerType(raw);
  if (known != null) return known.code;
  final normalized = _normalize(raw);
  final marker = RegExp(r'(?:[?&]|^)CC=([A-Z0-9]+)').firstMatch(normalized)?.group(1);
  return marker ?? normalized;
}

/// Codice breve da mostrare all'utente.
String displayCode(String raw) {
  final known = findContainerType(raw);
  if (known != null) return known.code;
  final normalized = _normalize(raw);
  final marker = RegExp(r'(?:[?&]|^)CC=([A-Z0-9]+)').firstMatch(normalized)?.group(1);
  if (marker != null) return marker.length > 4 ? marker.substring(0, 4) : marker;
  return RegExp(r'[A-Z0-9]{4,}').firstMatch(normalized)?.group(0) ?? raw.trim();
}
