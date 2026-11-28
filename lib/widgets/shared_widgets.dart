import 'package:flutter/material.dart';
import '../core/demo_data.dart';
import '../core/models.dart';
import '../core/planner_engine.dart';
import '../core/science_engine.dart';
import '../state/app_state.dart';
import '../theme/airshift_theme.dart';

class AirShiftHeader extends StatelessWidget implements PreferredSizeWidget {
  const AirShiftHeader({super.key, required this.controller, required this.currentIndex, required this.onSelectTab, required this.isDesktop});
  final AirShiftController controller;
  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final bool isDesktop;
  @override
  Size get preferredSize => Size.fromHeight(isDesktop ? 72 : 64);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, st = controller.station;
    return Material(
      color: cs.surface.withValues(alpha: 0.92),
      child: Container(
        constraints: BoxConstraints(minHeight: preferredSize.height),
        padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.35)))),
        child: Row(children: [
          Icon(Icons.air, color: cs.primary, size: isDesktop ? 26 : 22), const SizedBox(width: 6),
          Flexible(
            fit: isDesktop ? FlexFit.loose : FlexFit.tight,
            child: Semantics(
              button: true, label: 'Select location: ${st.name}',
              child: InkWell(borderRadius: BorderRadius.circular(10), onTap: () => showLocationPicker(context, controller), child: Container(
                constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('AirShift', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(st.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant))),
                    Icon(Icons.arrow_drop_down, size: 16, color: cs.onSurfaceVariant),
                  ]),
                ]),
              )),
            ),
          ),
          if (isDesktop) ...[
            const SizedBox(width: 16),
            Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
              for (final item in const [(0, 'Home/Dashboard'), (1, 'DayShift Plan'), (2, 'Pollutant Explorer'), (3, 'Ask AI Assistant')])
                TextButton(
                  onPressed: () => onSelectTab(item.$1),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 12), backgroundColor: currentIndex == item.$1 ? cs.primaryContainer : Colors.transparent, foregroundColor: currentIndex == item.$1 ? cs.onPrimaryContainer : cs.onSurfaceVariant),
                  child: Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]))),
            const SizedBox(width: 12),
          ] else const SizedBox(width: 6),
          ProvenanceBadge(provenance: st.provenance, status: controller.dataStatus, compact: true), const SizedBox(width: 4),
          Semantics(
            button: true, excludeSemantics: true, label: 'Switch language between English and Hindi',
            child: InkWell(borderRadius: BorderRadius.circular(24), onTap: controller.toggleLanguage, child: Container(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)), alignment: Alignment.center,
              child: Text(controller.language == 'en' ? 'EN | हिं' : 'हिं | EN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)),
            )),
          ),
          const SizedBox(width: 4),
          IconButton(tooltip: 'Control Menu & Settings', constraints: const BoxConstraints(minWidth: 44, minHeight: 44), style: IconButton.styleFrom(backgroundColor: cs.primary, foregroundColor: cs.onPrimary), onPressed: () => showSettingsSheet(context, controller), icon: const Icon(Icons.tune, size: 20)),
        ]),
      ),
    );
  }
}

class AirShiftControlBar extends StatelessWidget {
  const AirShiftControlBar({super.key, required this.controller});
  final AirShiftController controller;

  Future<void> _useGps(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await controller.useCurrentGpsLocation();
    if (!ok && messenger != null) {
      messenger.showSnackBar(const SnackBar(content: Text('Location access unavailable or denied. Use search to pick any city.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, st = controller.station;
    final isWide = MediaQuery.sizeOf(context).width >= 780;
    final locRow = Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => showLocationPicker(context, controller),
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
          icon: Icon(Icons.location_on, size: 18, color: cs.primary),
          label: Row(children: [
            Expanded(child: Text(st.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
            if (controller.hasStationTelemetry) ...[
              const SizedBox(width: 6),
              Text('AQI ${st.currentAqi}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
            ],
            const SizedBox(width: 4),
            const Icon(Icons.expand_more, size: 18),
          ]),
        ),
      ),
      const SizedBox(width: 6),
      IconButton.filledTonal(
        tooltip: 'Use Current GPS Location',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: () => _useGps(context),
        icon: const Icon(Icons.my_location, size: 18),
      ),
      const SizedBox(width: 4),
      IconButton(
        tooltip: 'Refresh Telemetry',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: controller.isLoading ? null : controller.refreshCurrentStation,
        icon: const Icon(Icons.refresh, size: 18),
      ),
    ]);

    return Material(
      color: cs.surfaceContainerLowest,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 12, vertical: 8),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.3)))),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: isWide
                ? Row(children: [Expanded(child: locRow), const SizedBox(width: 14), SizedBox(width: 290, child: ModeSwitcherPill(controller: controller))])
                : Column(mainAxisSize: MainAxisSize.min, children: [locRow, const SizedBox(height: 8), ModeSwitcherPill(controller: controller)]),
          ),
        ),
      ),
    );
  }
}

class ModeSwitcherPill extends StatelessWidget {
  const ModeSwitcherPill({super.key, required this.controller});
  final AirShiftController controller;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = [(UserMode.child, AirShiftStrings.t('child', controller.language)), (UserMode.everyday, AirShiftStrings.t('everyday', controller.language)), (UserMode.scientific, AirShiftStrings.t('scientific', controller.language))];
    return Container(
      padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(999)),
      child: Row(children: [
        for (final item in items) Expanded(child: Semantics(
          button: true, selected: controller.mode == item.$1, excludeSemantics: true, label: '${item.$2} experience mode',
          child: InkWell(borderRadius: BorderRadius.circular(999), onTap: () => controller.setMode(item.$1), child: Container(
            constraints: const BoxConstraints(minHeight: 48), alignment: Alignment.center,
            decoration: BoxDecoration(color: controller.mode == item.$1 ? cs.primary : Colors.transparent, borderRadius: BorderRadius.circular(999)),
            child: Text(item.$2, style: TextStyle(fontSize: 12, color: controller.mode == item.$1 ? cs.onPrimary : cs.onSurfaceVariant, fontWeight: controller.mode == item.$1 ? FontWeight.w700 : FontWeight.w500)),
          )),
        )),
      ]),
    );
  }
}

class ProvenanceBadge extends StatelessWidget {
  const ProvenanceBadge({super.key, required this.provenance, this.status, this.compact = false});
  final DataProvenance provenance;
  final DataStatus? status;
  final bool compact;
  static Widget chipContainer({required Color bg, required Widget child}) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)), child: child);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, isDark = Theme.of(context).brightness == Brightness.dark;
    final (label, color) = switch (status) {
      DataStatus.loading => ('Loading', cs.primary),
      DataStatus.live => ('Live', cs.secondary),
      DataStatus.cached => ('Cached', isDark ? const Color(0xFFFFB74D) : const Color(0xFF9C4200)),
      DataStatus.unavailable => ('Unavailable', cs.error),
      DataStatus.demo => (compact ? 'Demo' : 'Demo Data (Not Live)', isDark ? const Color(0xFFFFCC80) : const Color(0xFF8A4B00)),
      null => switch (provenance) {
        DataProvenance.observed => ('Observed', cs.primary), DataProvenance.modeled => ('Modeled', cs.secondary),
        DataProvenance.estimated => ('Estimated', isDark ? const Color(0xFFFFB74D) : const Color(0xFF9C4200)),
        DataProvenance.demo => (compact ? 'Demo' : 'Demo Data (Not Live)', isDark ? const Color(0xFFFFCC80) : const Color(0xFF8A4B00)),
        DataProvenance.stale => ('Stale', cs.outline),
      },
    };
    return Semantics(excludeSemantics: true, label: 'Data classification: $label', child: chipContainer(bg: color.withValues(alpha: 0.14), child: Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)), const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    ])));
  }
}

class AqiCategoryChip extends StatelessWidget {
  const AqiCategoryChip({super.key, required this.aqi, required this.standard});
  final int aqi;
  final AqiStandard standard;
  @override
  Widget build(BuildContext context) {
    final info = classifyAqi(aqi, standard), vis = AirShiftTheme.aqiVisual(aqi, standard);
    return ProvenanceBadge.chipContainer(bg: vis.bg, child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(vis.icon, size: 16, color: vis.fg), const SizedBox(width: 6),
      Flexible(child: Text(info.label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: vis.fg))),
    ]));
  }
}

class StatusNoticeBanner extends StatelessWidget {
  const StatusNoticeBanner({super.key, required this.controller});
  final AirShiftController controller;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (controller.isLoading || controller.dataStatus == DataStatus.loading) {
      return Semantics(liveRegion: true, child: const Card(child: Padding(padding: EdgeInsets.all(12), child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Fetching live station telemetry...')]))));
    }
    if (controller.dataStatus == DataStatus.unavailable) {
      return Semantics(liveRegion: true, child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)), child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Icon(Icons.cloud_off, color: cs.onErrorContainer, size: 18),
        Text(controller.errorMessage ?? 'Live telemetry unavailable.', style: TextStyle(color: cs.onErrorContainer, fontSize: 12)),
        TextButton(onPressed: controller.refreshCurrentStation, child: const Text('Retry')),
        TextButton(onPressed: () => controller.setDemoMode(true), child: const Text('Use Demo Data')),
      ])));
    }
    if (controller.dataStatus == DataStatus.cached || controller.errorMessage != null) {
      return Semantics(liveRegion: true, child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)), child: Row(children: [
        Icon(Icons.history, color: cs.primary, size: 18), const SizedBox(width: 8),
        Expanded(child: Text(controller.errorMessage ?? 'Showing recently cached live telemetry.', style: Theme.of(context).textTheme.bodySmall)),
        TextButton(onPressed: controller.refreshCurrentStation, child: const Text('Retry')),
      ])));
    }
    if (controller.dataStatus == DataStatus.demo) {
      return Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)), child: Row(children: [
        Icon(Icons.science_outlined, size: 18, color: cs.primary), const SizedBox(width: 8),
        Expanded(child: Text('Demonstration dataset active (not live observations).', style: Theme.of(context).textTheme.bodySmall)),
        if (controller.isBackendConfigured) TextButton(onPressed: () => controller.setDemoMode(false), child: const Text('Use Live')),
      ]));
    }
    return const SizedBox.shrink();
  }
}

void showLocationPicker(BuildContext context, AirShiftController c) => showModalBottomSheet<void>(
  context: context, showDragHandle: true, isScrollControlled: true,
  builder: (_) => _LocationPickerSheet(controller: c),
);

class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet({required this.controller});
  final AirShiftController controller;
  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _searching = false, _locating = false;
  String? _statusMsg;
  List<({String id, String name, String city, String country, double latitude, double longitude, AqiStandard defaultStandard})> _results = const [];

  static const _quickCities = [
    (name: 'Mumbai, Maharashtra', city: 'Mumbai', lat: 19.0760, lng: 72.8777, std: AqiStandard.indianNaqi),
    (name: 'Hyderabad, Telangana', city: 'Hyderabad', lat: 17.3850, lng: 78.4867, std: AqiStandard.indianNaqi),
    (name: 'Chennai, Tamil Nadu', city: 'Chennai', lat: 13.0827, lng: 80.2707, std: AqiStandard.indianNaqi),
    (name: 'London, UK', city: 'London', lat: 51.5072, lng: -0.1276, std: AqiStandard.usEpa),
    (name: 'Tokyo, Japan', city: 'Tokyo', lat: 35.6762, lng: 139.6503, std: AqiStandard.usEpa),
  ];

  @override
  void dispose() { _searchCtrl.dispose(); super.dispose(); }

  Future<void> _runSearch(String q) async {
    if (q.trim().length < 2) {
      setState(() { _results = const []; _statusMsg = 'Type at least 2 characters to search a city.'; });
      return;
    }
    setState(() { _searching = true; _statusMsg = null; });
    final res = await widget.controller.searchLocations(q);
    if (!mounted) return;
    setState(() { _searching = false; _results = res; _statusMsg = res.isEmpty ? 'No matching cities found.' : null; });
  }

  Future<void> _useGps() async {
    setState(() { _locating = true; _statusMsg = null; });
    final ok = await widget.controller.useCurrentGpsLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    if (ok) { Navigator.pop(context); } else { setState(() => _statusMsg = 'GPS permission denied or unavailable on this device.'); }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, cs = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      expand: false, initialChildSize: 0.72, maxChildSize: 0.92, minChildSize: 0.45,
      builder: (ctx, scrollCtrl) => ListView(controller: scrollCtrl, padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Text('Select Airshed Location', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: 'Search city (e.g. Mumbai, London, Tokyo)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(tooltip: 'Search', onPressed: () => _runSearch(_searchCtrl.text), icon: const Icon(Icons.arrow_forward)),
                isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: _locating ? null : _useGps,
            icon: _locating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location, size: 18),
            label: const Text('GPS'),
          ),
        ]),
        if (_searching) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        if (_statusMsg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_statusMsg!, style: TextStyle(color: cs.error, fontSize: 12))),
        if (_results.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Search Results', style: Theme.of(ctx).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final r in _results)
            ListTile(
              leading: Icon(Icons.place, color: cs.primary),
              title: Text(r.name),
              subtitle: Text('${r.country} (${r.latitude.toStringAsFixed(2)}, ${r.longitude.toStringAsFixed(2)})'),
              onTap: () {
                Navigator.pop(ctx);
                c.selectCustomLocation(name: r.name, city: r.city, latitude: r.latitude, longitude: r.longitude, preferredStandard: r.defaultStandard);
              },
            ),
        ],
        const SizedBox(height: 12),
        Text('Popular Cities', style: Theme.of(ctx).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final q in _quickCities)
            ActionChip(
              avatar: const Icon(Icons.public, size: 16),
              label: Text(q.city),
              onPressed: () {
                Navigator.pop(ctx);
                c.selectCustomLocation(name: q.name, city: q.city, latitude: q.lat, longitude: q.lng, preferredStandard: q.std);
              },
            ),
        ]),
        const SizedBox(height: 12),
        Text('Saved & Active Airsheds', style: Theme.of(ctx).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
        for (final st in c.stations) ListTile(
          leading: Icon(st.id == c.station.id ? Icons.radio_button_checked : Icons.location_on_outlined, color: cs.primary),
          title: Text(st.name),
          subtitle: Text(c.isDemoMode ? st.stationName : '${st.city} (${st.latitude.toStringAsFixed(2)}, ${st.longitude.toStringAsFixed(2)})'),
          trailing: Text(c.aqiPreviewFor(st) == null ? '--' : 'AQI ${c.aqiPreviewFor(st)}', style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: () { Navigator.pop(ctx); c.selectLocation(st); },
        ),
      ]),
    );
  }
}

void showSettingsSheet(BuildContext context, AirShiftController c) => showModalBottomSheet<void>(
  context: context, showDragHandle: true, isScrollControlled: true,
  builder: (ctx) => AnimatedBuilder(animation: c, builder: (_, __) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Control Menu & Settings', style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.location_on, color: Theme.of(ctx).colorScheme.primary),
        title: Text(c.station.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${c.station.latitude.toStringAsFixed(2)}, ${c.station.longitude.toStringAsFixed(2)}'),
        trailing: Wrap(spacing: 6, children: [
          FilledButton.tonal(onPressed: () { Navigator.pop(ctx); showLocationPicker(context, c); }, child: const Text('Change')),
          IconButton(tooltip: 'Use GPS', onPressed: () async { final ok = await c.useCurrentGpsLocation(); if (ok && ctx.mounted) Navigator.pop(ctx); }, icon: const Icon(Icons.my_location)),
        ]),
      ),
      const SizedBox(height: 8), ModeSwitcherPill(controller: c), const SizedBox(height: 12),
      Text('Air Quality Standard', style: Theme.of(ctx).textTheme.labelMedium), const SizedBox(height: 6),
      SegmentedButton<AqiStandard>(segments: const [ButtonSegment(value: AqiStandard.usEpa, label: Text('US EPA (0–500)')), ButtonSegment(value: AqiStandard.indianNaqi, label: Text('Indian NAQI'))], selected: {c.standard}, onSelectionChanged: (v) => c.setStandard(v.first)),
      const SizedBox(height: 8),
      ListTile(contentPadding: EdgeInsets.zero, title: const Text('Language'), trailing: FilledButton.tonal(onPressed: c.toggleLanguage, child: Text(c.language == 'en' ? 'English (Switch to हिं)' : 'हिन्दी (Switch to EN)'))),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Calm Night Mode'), value: c.calmNightMode, onChanged: c.setCalmNightMode),
      if (c.isBackendConfigured) SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Demonstration Dataset Mode'), subtitle: const Text('Use labeled sample readings instead of live feed'), value: c.isDemoMode, onChanged: c.setDemoMode),
      ListTile(contentPadding: EdgeInsets.zero, title: const Text('Refresh Station Telemetry'), trailing: FilledButton.tonal(onPressed: () { Navigator.pop(ctx); c.refreshCurrentStation(); }, child: const Text('Refresh'))),
    ]),
  )),
);

void showEvidenceSheet(BuildContext context, {required String title, required String detail, required String methodology}) => showModalBottomSheet<void>(
  context: context, showDragHandle: true,
  builder: (ctx) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
    const SizedBox(height: 10), Text(detail), const SizedBox(height: 8), Text('Methodology & Limitations: $methodology', style: Theme.of(ctx).textTheme.bodySmall),
    const SizedBox(height: 16), SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Acknowledge & Return'))),
  ])),
);

void showEditRoutineSheet(BuildContext context, AirShiftController c, RoutineSlot slot) => showModalBottomSheet<void>(
  context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _EditRoutineSheet(controller: c, slot: slot),
);

class _EditRoutineSheet extends StatefulWidget {
  const _EditRoutineSheet({required this.controller, required this.slot});
  final AirShiftController controller;
  final RoutineSlot slot;
  @override
  State<_EditRoutineSheet> createState() => _EditRoutineSheetState();
}

class _EditRoutineSheetState extends State<_EditRoutineSheet> {
  late final TextEditingController _titleCtrl = TextEditingController(text: widget.slot.title);
  late final TextEditingController _distCtrl = TextEditingController(text: '${widget.slot.commuteDistanceKm}');
  late int _startHour = widget.slot.startHour, _duration = widget.slot.durationMinutes;
  late bool _isOutdoor = widget.slot.isOutdoor;
  late TransportMode _transport = widget.slot.transportMode;
  String? _err;
  @override
  void dispose() { _titleCtrl.dispose(); _distCtrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final durations = {30, 45, 60, 90, _duration}.toList()..sort();
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Edit Routine Slot', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10), TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: 'Activity Title')), const SizedBox(height: 8),
        Row(children: [
          Expanded(child: DropdownButtonFormField<int>(initialValue: _startHour, decoration: const InputDecoration(labelText: 'Start Hour'), items: [for (var h = 5; h <= 22; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))], onChanged: (v) => setState(() => _startHour = v ?? _startHour))),
          const SizedBox(width: 8),
          Expanded(child: DropdownButtonFormField<int>(initialValue: _duration, decoration: const InputDecoration(labelText: 'Duration'), items: durations.map((d) => DropdownMenuItem(value: d, child: Text('$d min'))).toList(), onChanged: (v) => setState(() => _duration = v ?? _duration))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: DropdownButtonFormField<TransportMode>(initialValue: _transport, decoration: const InputDecoration(labelText: 'Transport'), items: TransportMode.values.map((m) => DropdownMenuItem(value: m, child: Text(m.name.toUpperCase()))).toList(), onChanged: (v) => setState(() => _transport = v ?? _transport))),
          const SizedBox(width: 8), Expanded(child: TextField(controller: _distCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Distance (km)'))),
        ]),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Outdoor Activity'), value: _isOutdoor, onChanged: (v) => setState(() => _isOutdoor = v)),
        if (_err != null) Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, height: 48, child: FilledButton(
          onPressed: () {
            final dist = double.tryParse(_distCtrl.text.trim()) ?? -1;
            final e = PlannerEngine.validateSlotInput(title: _titleCtrl.text, startHour: _startHour, startMinute: 0, durationMinutes: _duration, commuteDistanceKm: dist);
            if (e != null) { setState(() => _err = e); return; }
            widget.controller.updateRoutineSlot(widget.slot.copyWith(title: _titleCtrl.text.trim(), startHour: _startHour, startMinute: 0, durationMinutes: _duration, isOutdoor: _isOutdoor, transportMode: _transport, commuteDistanceKm: dist));
            Navigator.pop(context);
          },
          child: const Text('Save Routine Changes'),
        )),
      ]),
    );
  }
}
