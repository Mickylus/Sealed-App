import 'package:flutter/material.dart';

import '../l10n.dart';
import '../logic/dates.dart';
import '../logic/expiry.dart';
import '../models/container_entry.dart';
import '../models/food.dart';
import '../platform/platform.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';
import 'account_screen.dart';
import 'container_detail_screen.dart';
import 'scanner_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.remindOnOpen = false});

  /// Mostra gli articoli in scadenza all'apertura e al primo ritorno di ogni giorno.
  final bool remindOnOpen;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  DateTime _day = today();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _resumed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _remind());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _resumed() {
    if (_day == today()) return;
    _day = today();
    AppScope.read(context).refresh();
    _remind();
  }

  void _remind() {
    if (!widget.remindOnOpen || !mounted) return;
    // Non interrompe chi sta già facendo altro.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (AppScope.read(context).urgent().isNotEmpty) _showUrgent(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: const [InventoryView(), AccountScreen()]),
        bottomNavigationBar: Material(
          color: SealedColors.cream,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(cardRadius)),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _NavItem(
                    label: tr('Inventory', 'Inventario'),
                    icon: _tab == 0 ? Icons.inventory_2 : Icons.inventory_2_outlined,
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  IconButton.filled(
                    tooltip: tr('Scan a container', 'Scansiona un contenitore'),
                    onPressed: () => scanAndRoute(context),
                    icon: const Icon(Icons.qr_code_scanner, size: 28),
                    style: IconButton.styleFrom(
                      fixedSize: const Size(76, 56),
                      backgroundColor: SealedColors.accent,
                      foregroundColor: SealedColors.cream,
                    ),
                  ),
                  _NavItem(
                    label: tr('Profile', 'Profilo'),
                    icon: _tab == 1 ? Icons.person : Icons.person_outline,
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? SealedColors.ink : SealedColors.label;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 96,
            height: 58,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 26, color: color),
                Text(label, style: TextStyle(color: color, fontSize: 13, height: 1.3, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class InventoryView extends StatefulWidget {
  const InventoryView({super.key});

  @override
  State<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<InventoryView> {
  InventoryFilter _filter = InventoryFilter.all;
  bool _searching = false;
  bool _compact = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = state.inventory(_filter, query: _query);

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 8, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _Wordmark(),
                    ),
                  ),
                  _HeaderIcon(
                    tooltip: _searching ? tr('Close search', 'Chiudi ricerca') : tr('Search', 'Cerca'),
                    icon: _searching ? Icons.close : Icons.search,
                    onTap: () => setState(() {
                      _searching = !_searching;
                      if (!_searching) _query = '';
                    }),
                  ),
                  _HeaderIcon(
                    tooltip: _compact ? tr('Card view', 'Vista a schede') : tr('List view', 'Vista a elenco'),
                    icon: _compact ? Icons.view_agenda_outlined : Icons.format_list_bulleted,
                    onTap: () => setState(() => _compact = !_compact),
                  ),
                  _HeaderIcon(
                    tooltip: tr('Summary', 'Riepilogo'),
                    icon: Icons.donut_large,
                    onTap: () => _showOverview(context),
                  ),
                ],
              ),
            ),
          ),
          if (_searching)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: tr('Search item or container', 'Cerca articolo o contenitore'),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: _UpdateBanner()),
          if (state.loadError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(state.loadError!, style: const TextStyle(color: SealedColors.accent)),
              ),
            ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 20, 12, 10),
              child: Row(
                children: [
                  for (final filter in InventoryFilter.values)
                    _FilterPill(
                      label: filter.storage?.label ?? tr('All', 'Tutti'),
                      icon: filter.storage == null ? null : storageIcon(filter.storage!),
                      selected: _filter == filter,
                      onTap: () => setState(() => _filter = filter),
                    ),
                ],
              ),
            ),
          ),
          if (items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(filtered: state.activeContainers.isNotEmpty),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => SizedBox(height: _compact ? 4 : 10),
                itemBuilder: (_, index) =>
                    _compact ? _CompactRow(entry: items[index]) : _ContainerCard(entry: items[index]),
              ),
            ),
        ],
      ),
    );
  }
}

void _openDetail(BuildContext context, ContainerEntry entry) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ContainerDetailScreen(entry: entry)));

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({required this.tooltip, required this.icon, required this.onTap});

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        iconSize: 26,
        color: SealedColors.ink,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        icon: Icon(icon),
        onPressed: onTap,
      );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? SealedColors.cream : SealedColors.ink;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? SealedColors.charcoal : Colors.transparent,
          shape: StadiumBorder(side: BorderSide(color: selected ? SealedColors.charcoal : SealedColors.dust)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: icon == null ? 24 : 14, vertical: 9),
              child: Row(
                children: [
                  if (icon != null) ...[Icon(icon, size: 20, color: color), const SizedBox(width: 7)],
                  Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: color)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContainerCard extends StatelessWidget {
  const _ContainerCard({required this.entry});

  final ContainerEntry entry;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Material(
      color: SealedColors.cream,
      borderRadius: BorderRadius.circular(cardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(context, entry),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(controlRadius),
                child: SizedBox.square(
                  dimension: 76,
                  child: ContainerThumbnail(photoPath: entry.photoPath ?? entry.containerPhotoPath, quantity: entry.quantity),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.nameOf(entry),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 18, height: 1.15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${entry.storage.label} · ${entry.containerLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, color: SealedColors.muted),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        QuantityBar(quantity: entry.quantity),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            quantityLabel(entry.quantity),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: SealedColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              DaysBadge(remaining: state.remainingFor(entry)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Riquadro con i giorni che restano; arancione pieno se l'articolo è scaduto.
class DaysBadge extends StatelessWidget {
  const DaysBadge({super.key, required this.remaining});

  final int? remaining;

  @override
  Widget build(BuildContext context) {
    final days = remaining;
    final (background, foreground) = switch (expiryLevel(days)) {
      ExpiryLevel.expired => (SealedColors.accent, SealedColors.cream),
      ExpiryLevel.expiring => (SealedColors.accent.withValues(alpha: 0.14), SealedColors.accent),
      _ => (SealedColors.background, SealedColors.ink),
    };
    return Semantics(
      label: remainingLabel(days),
      excludeSemantics: true,
      child: Container(
        width: 70,
        height: 76,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(controlRadius)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: days == null || days <= 0
              ? Text(
                  remainingLabel(days),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: foreground),
                )
              : Column(
                  children: [
                    Text(
                      '$days',
                      style: TextStyle(fontSize: 27, height: 1.1, fontWeight: FontWeight.w600, color: foreground),
                    ),
                    Text(dayWord(days), style: TextStyle(fontSize: 13, height: 1.1, color: foreground)),
                  ],
                ),
        ),
      ),
    );
  }
}

class _CompactRow extends StatelessWidget {
  const _CompactRow({required this.entry});

  final ContainerEntry entry;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final remaining = state.remainingFor(entry);
    final level = expiryLevel(remaining);
    final urgent = level == ExpiryLevel.expired || level == ExpiryLevel.expiring;
    return Material(
      color: SealedColors.cream,
      borderRadius: BorderRadius.circular(controlRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(context, entry),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: [
              Icon(storageIcon(entry.storage), size: 20, color: SealedColors.taupe),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  state.nameOf(entry),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                remainingLabel(remaining),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: urgent ? SealedColors.accent : SealedColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showOverview(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final state = AppScope.of(context);
      final stats = state.stats();
      final active = state.activeContainers;
      int released(ContainerStatus status) => state.containers.where((c) => c.status == status).length;
      Widget line(String label, int value, {bool highlight = false}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
                Text(
                  '$value',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: highlight && value > 0 ? SealedColors.accent : null,
                  ),
                ),
              ],
            ),
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(tr('Expiry dates', 'Scadenze'), bottom: 4),
            line(tr('Expired', 'Scaduti'), stats.expired, highlight: true),
            line(
              tr('Expiring within $expiringThresholdDays days', 'In scadenza entro $expiringThresholdDays giorni'),
              stats.expiring,
              highlight: true,
            ),
            line(tr('Still good', 'Ancora validi'), stats.ok),
            const SizedBox(height: 16),
            SectionLabel(tr('Storage', 'Conservazione'), bottom: 4),
            for (final mode in StorageMode.values) line(mode.label, active.where((c) => c.storage == mode).length),
            const SizedBox(height: 16),
            SectionLabel(tr('Finished items', 'Articoli finiti'), bottom: 4),
            line(tr('Eaten', 'Mangiati'), released(ContainerStatus.consumed)),
            line(tr('Thrown away', 'Buttati'), released(ContainerStatus.discarded)),
          ],
        ),
      );
    },
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filtered});

  final bool filtered;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(40, 24, 40, 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: const SizedBox.square(dimension: 120, child: ContainerThumbnail(quantity: 0)),
            ),
            const SizedBox(height: 20),
            Text(
              filtered ? tr('Nothing here', 'Nessun articolo qui') : tr('Nothing sealed yet', 'Ancora niente sottovuoto'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              filtered
                  ? tr('Change filter or search to see the rest.', 'Cambia filtro o ricerca per vedere gli altri.')
                  : tr(
                      'Tap the orange button and scan the QR code on a container to start.',
                      'Premi il pulsante arancione e scansiona il QR di un contenitore per iniziare.',
                    ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: SealedColors.muted, fontSize: 16),
            ),
          ],
        ),
      );
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: const SizedBox.square(
              dimension: 36,
              child: CustomPaint(painter: LidPainter(background: SealedColors.accent)),
            ),
          ),
          const SizedBox(width: 10),
          const Text('Sealed', style: TextStyle(fontSize: 30, height: 1.1, fontWeight: FontWeight.w600)),
        ],
      );
}

/// Avvisa che è pronta una versione nuova: si applica solo quando lo decide l'utente.
class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: webAppStatus,
        builder: (context, status, _) => !status.updateReady
            ? const SizedBox.shrink()
            : Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                decoration: BoxDecoration(
                  color: SealedColors.charcoal,
                  borderRadius: BorderRadius.circular(controlRadius),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr('A new version is ready.', 'È pronta una nuova versione.'),
                        style: const TextStyle(color: SealedColors.cream, fontSize: 15),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: SealedColors.cream),
                      onPressed: applyWebAppUpdate,
                      child: Text(tr('Update', 'Aggiorna')),
                    ),
                  ],
                ),
              ),
      );
}

/// Elenco degli articoli scaduti o quasi, mostrato all'apertura sul web.
void _showUrgent(BuildContext context) {
  final navigator = Navigator.of(context);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) {
      final state = AppScope.of(sheet);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SectionLabel(tr('Use these first', 'Da consumare per primi')),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final entry in state.urgent())
                    MenuRow(
                      icon: storageIcon(entry.storage),
                      label: state.nameOf(entry),
                      value: remainingLabel(state.remainingFor(entry)),
                      onTap: () {
                        Navigator.pop(sheet);
                        navigator.push(MaterialPageRoute<void>(builder: (_) => ContainerDetailScreen(entry: entry)));
                      },
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: FilledButton(onPressed: () => Navigator.pop(sheet), child: Text(tr('Got it', 'Ho capito'))),
            ),
          ],
        ),
      );
    },
  );
}
