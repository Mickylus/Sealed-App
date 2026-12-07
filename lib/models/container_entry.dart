import '../data/container_catalog.dart';
import '../l10n.dart';
import '../logic/dates.dart';
import 'food.dart';

enum ContainerStatus {
  active,
  consumed,
  discarded;

  static ContainerStatus fromId(String? id) =>
      values.firstWhere((s) => s.name == id, orElse: () => active);
}

/// Livelli di quantità (0 = vuoto, 3 = pieno).
String quantityLabel(int quantity) => switch (quantity) {
      0 => tr('Empty', 'Vuoto'),
      1 => tr('Nearly empty', 'Quasi vuoto'),
      2 => tr('Half full', 'A metà'),
      _ => tr('Full', 'Pieno'),
    };

/// Prefisso dei codici generati per gli articoli senza contenitore scansionato.
const manualCodePrefix = 'manual:';

/// Prefisso dei codici generati per i contenitori registrati senza QR.
const ownCodePrefix = 'own:';

/// Un contenitore fisico registrato (era `StoredScan` nella versione web).
class ContainerEntry {
  const ContainerEntry({
    required this.id,
    required this.code,
    required this.scannedAt,
    this.size,
    this.containerName,
    this.containerPhotoPath,
    this.name,
    this.foodId,
    this.storage = StorageMode.fridge,
    this.vacuum = true,
    this.storedAt,
    this.expirationDate,
    this.quantity = 3,
    this.photoPath,
    this.description,
    this.status = ContainerStatus.active,
  });

  final int id;

  /// Testo grezzo letto dal QR.
  final String code;
  final DateTime scannedAt;
  final String? size;

  /// Nome e foto del contenitore: restano quando cambia il contenuto.
  final String? containerName;
  final String? containerPhotoPath;

  /// Nome dato all'articolo; se manca si usa quello dell'alimento del catalogo.
  final String? name;

  /// Alimento del catalogo da cui si ricavano gruppo e durate.
  final String? foodId;
  final StorageMode storage;

  /// Sigillato sottovuoto: usa le durate `vacuumDays` del catalogo.
  final bool vacuum;
  final DateTime? storedAt;

  /// Scadenza impostata a mano: ha la precedenza sul calcolo automatico.
  final DateTime? expirationDate;
  final int quantity;
  final String? photoPath;
  final String? description;
  final ContainerStatus status;

  String get key => containerKey(code);
  String get shortCode => displayCode(code);
  ContainerType? get type => findContainerType(code);
  bool get isActive => status == ContainerStatus.active;
  bool get isInUse => isActive && (foodId != null || name != null);

  /// Articolo aggiunto senza scansionare un contenitore.
  bool get isManual => code.startsWith(manualCodePrefix);

  /// Contenitore registrato senza QR.
  bool get hasOwnCode => code.startsWith(ownCodePrefix);

  Iterable<String> get photoPaths => [photoPath, containerPhotoPath].nonNulls;

  String? get knownSize => type?.size ?? size;

  String get kindLabel {
    final type = this.type;
    if (type != null) return type.kind.label;
    return isManual ? tr('No code', 'Senza codice') : tr('Container', 'Contenitore');
  }

  /// Codice con la taglia davanti, es. "M-0KDV".
  String get sizedCode {
    final size = knownSize;
    return size == null ? shortCode : '$size-$shortCode';
  }

  String get containerLabel {
    final name = containerName ?? '';
    if (name.isNotEmpty) return name;
    return isManual || hasOwnCode ? kindLabel : '$sizedCode $kindLabel';
  }

  String get title {
    if (isManual || hasOwnCode) return containerLabel;
    final description = type?.description ?? [kindLabel, ?size].join(' ');
    return [?containerName, description, shortCode].join(' ');
  }

  /// Svuota il contenitore per un nuovo utilizzo mantenendo identità, foto e taglia.
  ContainerEntry reset() => ContainerEntry(
        id: id,
        code: code,
        scannedAt: scannedAt,
        size: size,
        containerName: containerName,
        containerPhotoPath: containerPhotoPath,
        photoPath: photoPath,
        description: description,
        vacuum: vacuum,
      );

  ContainerEntry copyWith({
    int? id,
    String? size,
    String? containerName,
    String? containerPhotoPath,
    bool clearContainerPhoto = false,
    String? name,
    String? foodId,
    StorageMode? storage,
    bool? vacuum,
    DateTime? storedAt,
    DateTime? expirationDate,
    bool clearExpirationDate = false,
    int? quantity,
    String? photoPath,
    bool clearPhoto = false,
    String? description,
    ContainerStatus? status,
  }) =>
      ContainerEntry(
        id: id ?? this.id,
        code: code,
        scannedAt: scannedAt,
        size: size ?? this.size,
        containerName: containerName ?? this.containerName,
        containerPhotoPath: clearContainerPhoto ? null : containerPhotoPath ?? this.containerPhotoPath,
        name: name ?? this.name,
        foodId: foodId ?? this.foodId,
        storage: storage ?? this.storage,
        vacuum: vacuum ?? this.vacuum,
        storedAt: storedAt ?? this.storedAt,
        expirationDate: clearExpirationDate ? null : expirationDate ?? this.expirationDate,
        quantity: quantity ?? this.quantity,
        photoPath: clearPhoto ? null : photoPath ?? this.photoPath,
        description: description ?? this.description,
        status: status ?? this.status,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'scannedAt': scannedAt.toUtc().toIso8601String(),
        if (size != null) 'size': size,
        if (containerName != null && containerName!.isNotEmpty) 'containerName': containerName,
        if (containerPhotoPath != null) 'containerPhotoPath': containerPhotoPath,
        if (name != null) 'name': name,
        if (foodId != null) 'foodId': foodId,
        'storage': storage.id,
        'vacuum': vacuum,
        if (storedAt != null) 'storedAt': toIsoDate(storedAt!),
        if (expirationDate != null) 'expirationDate': toIsoDate(expirationDate!),
        'quantity': quantity,
        if (photoPath != null) 'photoPath': photoPath,
        if (description != null && description!.isNotEmpty) 'description': description,
        'status': status.name,
      };

  /// Legge sia il formato Flutter sia quello dei backup della web app.
  factory ContainerEntry.fromJson(Map<String, dynamic> json, {int? fallbackId}) => ContainerEntry(
        id: (json['id'] as num?)?.toInt() ?? fallbackId ?? 0,
        code: json['code'] as String,
        scannedAt: DateTime.tryParse(json['scannedAt'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        size: json['size'] as String?,
        containerName: json['containerName'] as String?,
        containerPhotoPath: json['containerPhotoPath'] as String?,
        name: json['name'] as String?,
        foodId: json['foodId'] as String?,
        storage: StorageMode.fromId(json['storage'] as String?),
        vacuum: json['vacuum'] as bool? ?? true,
        storedAt: parseIsoDate(json['storedAt'] as String?),
        expirationDate: parseIsoDate(json['expirationDate'] as String?),
        quantity: ((json['quantity'] as num?)?.toInt() ?? 3).clamp(0, 3),
        photoPath: json['photoPath'] as String?,
        description: json['description'] as String?,
        status: ContainerStatus.fromId(json['status'] as String?),
      );
}
