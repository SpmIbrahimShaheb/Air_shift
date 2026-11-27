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
          Icon(Icons.air, color: cs.primary, size: 26), const SizedBox(width: 6),
          Semantics(
            button: true, label: 'Select location: ${st.name}',
            child: InkWell(borderRadius: BorderRadius.circular(10), onTap: () => showLocationPicker(context, controller), child: Container(
              constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('AirShift', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: Text(st.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant))),
                  Icon(Icons.arrow_drop_down, size: 16, color: cs.onSurfaceVariant),
                ]),
              ]),
            )),
          ),
          if (isDesktop) ...[
            const SizedBox(width: 20),
            Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
              for (final item in const [(0, 'Home/Dashboard'), (1, 'DayShift Plan'), (2, 'Pollutant Explorer'), (3, 'Ask AI Assistant')])
                TextButton(
                  onPressed: () => onSelectTab(item.$1),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: currentIndex == item.$1 ? cs.primaryContainer : Colors.transparent, foregroundColor: currentIndex == item.$1 ? cs.onPrimaryContainer : cs.onSurfaceVariant),
                  child: Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]))),
          ] else const Spacer(),
          ProvenanceBadge(provenance: st.provenance, compact: true), const SizedBox(width: 6),
          Semantics(
            button: true, excludeSemantics: true, label: 'Switch language between English and Hindi',
            child: InkWell(borderRadius: BorderRadius.circular(24), onTap: controller.toggleLanguage, child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48), padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)), alignment: Alignment.center,
              child: Text(controller.language == 'en' ? 'EN | हिं' : 'हिं | EN', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary)),
            )),
          ),
          const SizedBox(width: 4),
          IconButton(tooltip: 'Settings & Experience Mode', constraints: const BoxConstraints(minWidth: 48, minHeight: 48), style: IconButton.styleFrom(backgroundColor: cs.primary, foregroundColor: cs.onPrimary), onPressed: () => showSettingsSheet(context, controller), icon: const Icon(Icons.person_outline, size: 20)),
        ]),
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
  const ProvenanceBadge({super.key, required this.provenance, this.compact = false});
  final DataProvenance provenance;
  final bool compact;
  static Widget chipContainer({required Color bg, required Widget child}) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)), child: child);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, isDark = Theme.of(context).brightness == Brightness.dark;
    final (label, color) = switch (provenance) {
      DataProvenance.observed => ('Observed', cs.primary), DataProvenance.modeled => ('Modeled', cs.secondary),
      DataProvenance.estimated => ('Estimated', isDark ? const Color(0xFFFFB74D) : const Color(0xFF9C4200)),
      DataProvenance.demo => (compact ? 'Demo' : 'Demo Data (Not Live)', isDark ? const Color(0xFFFFCC80) : const Color(0xFF8A4B00)),
      DataProvenance.stale => ('Stale', cs.outline),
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
    final cs = Theme.of(context).colorScheme, st = controller.station;
    if (controller.isLoading) return Semantics(liveRegion: true, child: const Card(child: Padding(padding: EdgeInsets.all(12), child: Row(children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Refreshing station telemetry...')]))));
    if (controller.errorMessage != null) return Semantics(liveRegion: true, child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)), child: Row(children: [Icon(Icons.cloud_off, color: cs.onErrorContainer, size: 18), const SizedBox(width: 8), Expanded(child: Text(controller.errorMessage!, style: TextStyle(color: cs.onErrorContainer, fontSize: 12))), TextButton(onPressed: controller.refreshCurrentStation, child: const Text('Retry'))])));
    if (st.provenance == DataProvenance.demo || st.isStale) return Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)), child: Row(children: [Icon(Icons.science_outlined, size: 18, color: cs.primary), const SizedBox(width: 8), Expanded(child: Text(st.isStale ? 'Cached station data may be stale.' : 'Demonstration dataset active (labeled clearly, not live observations).', style: Theme.of(context).textTheme.bodySmall))]));
    return const SizedBox.shrink();
  }
}

void showLocationPicker(BuildContext context, AirShiftController c) => showModalBottomSheet<void>(
  context: context, showDragHandle: true,
  builder: (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
    Text('Select Airshed Location', style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
    for (final st in c.stations) ListTile(leading: Icon(st.id == c.station.id ? Icons.radio_button_checked : Icons.location_on_outlined, color: Theme.of(ctx).colorScheme.primary), title: Text(st.name), subtitle: Text(st.stationName), trailing: Text('AQI ${st.currentAqi}', style: const TextStyle(fontWeight: FontWeight.w700)), onTap: () { Navigator.pop(ctx); c.selectLocation(st); }),
  ]),
);

void showSettingsSheet(BuildContext context, AirShiftController c) => showModalBottomSheet<void>(
  context: context, showDragHandle: true, isScrollControlled: true,
  builder: (ctx) => AnimatedBuilder(animation: c, builder: (_, __) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Settings & Experience', style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10), ModeSwitcherPill(controller: c), const SizedBox(height: 12),
      Text('Air Quality Standard', style: Theme.of(ctx).textTheme.labelMedium), const SizedBox(height: 6),
      SegmentedButton<AqiStandard>(segments: const [ButtonSegment(value: AqiStandard.usEpa, label: Text('US EPA (0–500)')), ButtonSegment(value: AqiStandard.indianNaqi, label: Text('Indian NAQI'))], selected: {c.standard}, onSelectionChanged: (v) => c.setStandard(v.first)),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Calm Night Mode'), value: c.calmNightMode, onChanged: c.setCalmNightMode),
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
