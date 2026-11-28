import 'dart:async';
import 'dart:math' as math;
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
    final res = await controller.detectGpsLocation();
    if (!res.ok && messenger != null) {
      messenger.showSnackBar(SnackBar(
        content: Text(res.error ?? 'Location access unavailable.'),
        action: SnackBarAction(label: 'Search', onPressed: () => showLocationPicker(context, controller)),
      ));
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
      const SizedBox(width: 4),
      IconButton(
        tooltip: 'Use Current GPS Location',
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        iconSize: 16,
        onPressed: () => _useGps(context),
        icon: Icon(Icons.my_location, size: 16, color: cs.primary),
      ),
      const SizedBox(width: 2),
      IconButton(
        tooltip: 'Refresh Telemetry',
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        iconSize: 16,
        onPressed: controller.isLoading ? null : controller.refreshCurrentStation,
        icon: const Icon(Icons.refresh, size: 16),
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

void showLocationPicker(BuildContext context, AirShiftController c) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= 680) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 540, maxHeight: math.min(size.height * 0.84, 680)),
          child: _LocationPickerBody(controller: c, isDialog: true),
        ),
      ),
    );
  } else {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size.height * 0.88),
          child: _LocationPickerBody(controller: c, isDialog: false),
        ),
      ),
    );
  }
}

class _LocationPickerBody extends StatefulWidget {
  const _LocationPickerBody({required this.controller, required this.isDialog});
  final AirShiftController controller;
  final bool isDialog;
  @override
  State<_LocationPickerBody> createState() => _LocationPickerBodyState();
}

class _LocationPickerBodyState extends State<_LocationPickerBody> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  String _sessionToken = _newToken();
  int _searchSeq = 0;
  bool _searching = false, _resolving = false, _locating = false;
  String? _statusMsg;
  bool _gpsRetryable = false;
  List<PlaceSuggestion> _suggestions = const [];

  static String _newToken() => 'airshift_${DateTime.now().microsecondsSinceEpoch}';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String val) {
    setState(() {});
    _debounce?.cancel();
    final q = val.trim();
    if (q.length < 2) {
      ++_searchSeq;
      setState(() { _searching = false; _suggestions = const []; _statusMsg = null; _gpsRetryable = false; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String raw) async {
    final q = raw.trim();
    if (q.length < 2) return;
    final seq = ++_searchSeq;
    setState(() { _searching = true; _statusMsg = null; _gpsRetryable = false; });
    final res = await widget.controller.searchIndianPlaces(q, sessionToken: _sessionToken);
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searching = false;
      _suggestions = res.suggestions;
      _statusMsg = res.error ?? (res.suggestions.isEmpty ? 'No matching locations found in India.' : null);
    });
  }

  Future<void> _selectSuggestion(PlaceSuggestion s) async {
    setState(() { _resolving = true; _statusMsg = null; _gpsRetryable = false; });
    final res = await widget.controller.resolveAndSelectPlace(s.placeId, sessionToken: _sessionToken);
    _sessionToken = _newToken();
    if (!mounted) return;
    setState(() => _resolving = false);
    if (res.ok) {
      Navigator.pop(context);
    } else if (res.error != null) {
      setState(() => _statusMsg = res.error);
    }
  }

  Future<void> _useGps() async {
    setState(() { _locating = true; _statusMsg = null; _gpsRetryable = false; });
    final res = await widget.controller.detectGpsLocation();
    if (!mounted) return;
    setState(() => _locating = false);
    if (res.ok) {
      Navigator.pop(context);
    } else {
      setState(() { _statusMsg = res.error ?? 'Could not determine location.'; _gpsRetryable = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, cs = Theme.of(context).colorScheme, active = c.activeLocation;
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, widget.isDialog ? 18 : 4, 12, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Select Location', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('Find air quality anywhere in India.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ])),
            IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _searchCtrl,
            textInputAction: TextInputAction.search,
            onChanged: _onQueryChanged,
            onSubmitted: _runSearch,
            decoration: InputDecoration(
              hintText: 'Search city, locality, village or PIN code',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        _sessionToken = _newToken();
                        _onQueryChanged('');
                      },
                    ),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        if (_searching || _resolving) const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 0), child: LinearProgressIndicator()),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _locating ? null : _useGps,
                icon: _locating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location, size: 18),
                label: Text(_locating ? 'Detecting location...' : 'Use My Location'),
              ),
            ),
            if (!c.isLocationSaved(active)) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => c.toggleSaveLocation(active),
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                label: const Text('Save'),
              ),
            ],
          ]),
        ),
        if (_statusMsg != null)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: cs.errorContainer.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              Icon(Icons.info_outline, size: 16, color: cs.error),
              const SizedBox(width: 8),
              Expanded(child: Text(_statusMsg!, style: TextStyle(color: cs.onErrorContainer, fontSize: 12))),
              if (_gpsRetryable) TextButton(onPressed: _useGps, child: const Text('Retry')),
            ]),
          ),
        const SizedBox(height: 8),
        Flexible(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), children: [
            if (_suggestions.isNotEmpty) ...[
              Text('Search Suggestions (India)', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: cs.primary)),
              const SizedBox(height: 4),
              for (final s in _suggestions)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  leading: Icon(Icons.place_outlined, color: cs.primary),
                  title: Text(s.mainText, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: s.secondaryText.isEmpty ? null : Text(s.secondaryText, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: _resolving ? null : () => _selectSuggestion(s),
                ),
              const Divider(height: 18),
            ],
            Text('Quick Access (India)', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final q in c.quickIndianCities)
                ActionChip(
                  avatar: Icon(q.id == active.id ? Icons.check_circle : Icons.location_city_outlined, size: 16),
                  label: Text(q.city),
                  onPressed: () {
                    Navigator.pop(context);
                    c.selectSavedLocation(q);
                  },
                ),
            ]),
            const SizedBox(height: 14),
            Text('Saved Locations (${c.savedLocations.length}/${AirShiftController.maxSavedLocations})', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            if (c.savedLocations.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('No saved Indian locations yet. Search or tap Save to bookmark any place.', style: Theme.of(context).textTheme.bodySmall)),
            for (final loc in c.savedLocations) ...[
              Builder(builder: (_) {
                final isSelected = loc.id == active.id || (loc.placeId != null && loc.placeId == active.placeId);
                final aqiInfo = c.aqiPreviewForSaved(loc);
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  leading: Icon(isSelected ? Icons.radio_button_checked : Icons.bookmark_outline, color: isSelected ? cs.primary : cs.onSurfaceVariant),
                  title: Text(loc.displayName, style: TextStyle(fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600)),
                  subtitle: Text(loc.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (aqiInfo != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(999)),
                        child: Text('AQI ${aqiInfo.aqi}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)),
                      ),
                    IconButton(
                      tooltip: 'Remove saved location',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => c.removeSavedLocation(loc.id),
                    ),
                  ]),
                  onTap: () { Navigator.pop(context); c.selectSavedLocation(loc); },
                );
              }),
            ],
          ]),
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
        title: Text(c.activeLocation.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(c.activeLocation.subtitle),
        trailing: Wrap(spacing: 4, children: [
          IconButton(
            tooltip: c.isLocationSaved(c.activeLocation) ? 'Remove bookmark' : 'Save location',
            icon: Icon(c.isLocationSaved(c.activeLocation) ? Icons.bookmark : Icons.bookmark_add_outlined),
            onPressed: () => c.toggleSaveLocation(c.activeLocation),
          ),
          FilledButton.tonal(onPressed: () { Navigator.pop(ctx); showLocationPicker(context, c); }, child: const Text('Change')),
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
