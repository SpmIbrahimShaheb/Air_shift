import 'package:flutter/material.dart';
import '../core/demo_data.dart';
import '../core/models.dart';
import '../core/science_engine.dart';
import '../state/app_state.dart';
import '../widgets/shared_widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.controller, required this.onOpenExplore, required this.onOpenAskAi});
  final AirShiftController controller;
  final VoidCallback onOpenExplore, onOpenAskAi;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 960, st = controller.station;
    return RefreshIndicator(
      onRefresh: controller.refreshCurrentStation,
      child: ListView(padding: EdgeInsets.fromLTRB(isWide ? 28 : 16, 16, isWide ? 28 : 16, 28), children: [
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1280), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (isWide) _desktopBar(context, st),
          if (isWide) const SizedBox(height: 12),
          StatusNoticeBanner(controller: controller), const SizedBox(height: 12),
          if (isWide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 7, child: Column(children: [_HeroAqiCard(controller: controller, onOpenExplore: onOpenExplore), const SizedBox(height: 16), _HourlyTrendCard(controller: controller, onOpenExplore: onOpenExplore)])),
            const SizedBox(width: 20),
            Expanded(flex: 5, child: Column(children: [_Recommendations(controller: controller, st: st), const SizedBox(height: 12), _copilotCard(context)])),
          ]) else ...[
            _HeroAqiCard(controller: controller, onOpenExplore: onOpenExplore), const SizedBox(height: 16), _HourlyTrendCard(controller: controller, onOpenExplore: onOpenExplore), const SizedBox(height: 16), _Recommendations(controller: controller, st: st),
          ],
        ]))),
      ]),
    );
  }

  Widget _desktopBar(BuildContext context, LocationStation st) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(controller.hasStationTelemetry ? '${st.name} • ${st.city} • ${st.analyzerType}' : '${st.name} • ${st.city}', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(st.stationName, style: Theme.of(context).textTheme.bodySmall),
    ])),
    ActionChip(avatar: const Icon(Icons.edit_location_alt_outlined, size: 16), label: const Text('Switch Location'), onPressed: () => showLocationPicker(context, controller)),
  ])));

  Widget _copilotCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(16)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Atmospheric Copilot', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700)), const SizedBox(height: 6),
      Text(controller.mode == UserMode.child ? 'Child-Friendly mode limits AI chat to parent-guided topics.' : 'Ask grounded questions about workout windows, ventilation, or commute exposure.', style: TextStyle(color: cs.onPrimaryContainer.withValues(alpha: 0.9), fontSize: 13)),
      const SizedBox(height: 10), FilledButton.tonal(onPressed: onOpenAskAi, child: const Text('Open Ask AI Assistant')),
    ]));
  }
}

class _HeroAqiCard extends StatelessWidget {
  const _HeroAqiCard({required this.controller, required this.onOpenExplore});
  final AirShiftController controller;
  final VoidCallback onOpenExplore;

  static String _fmtClock(DateTime dt) {
    final l = dt.toLocal();
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    final st = controller.station, cs = Theme.of(context).colorScheme, dom = st.tryReadingFor(st.dominantPollutant);
    if (!controller.hasStationTelemetry || dom == null) {
      return Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ProvenanceBadge(provenance: st.provenance, status: controller.dataStatus),
          Text(st.stationName, style: Theme.of(context).textTheme.labelSmall),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Text('--', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(width: 12),
          Expanded(child: Text(st.summary, style: Theme.of(context).textTheme.bodyMedium)),
        ]),
        if (controller.dataStatus == DataStatus.unavailable) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            FilledButton.tonalIcon(onPressed: controller.refreshCurrentStation, icon: const Icon(Icons.refresh, size: 18), label: const Text('Retry Live Feed')),
            OutlinedButton(onPressed: () => controller.setDemoMode(true), child: const Text('Preview Demo Mode')),
          ]),
        ],
      ])));
    }
    final info = classifyAqi(st.currentAqi, controller.standard), mins = DateTime.now().difference(st.lastUpdated).inMinutes;
    return Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ProvenanceBadge(provenance: st.provenance, status: controller.dataStatus),
        Text('${st.stationName} • ${_fmtClock(st.lastUpdated)} (${mins <= 1 ? "just now" : "${mins}m ago"})', style: Theme.of(context).textTheme.labelSmall),
        Chip(label: Text(controller.standard == AqiStandard.usEpa ? 'US EPA AQI' : 'Indian NAQI', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('${st.currentAqi}', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 8),
            const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('INDEX SCALE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)), Text('0–500', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))]),
          ]),
        ),
        AqiCategoryChip(aqi: st.currentAqi, standard: controller.standard),
      ]),
      const SizedBox(height: 10),
      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: BorderRadius.circular(8)), child: Text('Dominant: ${dom.symbol} (${dom.concentration.toStringAsFixed(1)} ${dom.unit})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final r in st.readings)
          ActionChip(
            backgroundColor: cs.surfaceContainerLow,
            side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
            label: Text('${r.symbol} ${r.concentration.toStringAsFixed(1)} ${r.unit}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            onPressed: () { controller.selectPollutant(r.pollutant); onOpenExplore(); },
          ),
      ]),
      const SizedBox(height: 10),
      Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(controller.mode == UserMode.child ? Icons.child_care : Icons.air, size: 18, color: cs.tertiary),
        const SizedBox(width: 8), Expanded(child: Text(controller.mode == UserMode.child ? info.childGuidance : st.summary, style: Theme.of(context).textTheme.bodySmall)),
      ])),
    ])));
  }
}

class _HourlyTrendCard extends StatelessWidget {
  const _HourlyTrendCard({required this.controller, required this.onOpenExplore});
  final AirShiftController controller;
  final VoidCallback onOpenExplore;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, hourly = controller.station.hourly;
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.schedule, color: cs.primary, size: 20), const SizedBox(width: 6),
        Expanded(child: Text(AirShiftStrings.t('hourly_trend', controller.language), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        TextButton(style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: onOpenExplore, child: Text('${AirShiftStrings.t('full_explorer', controller.language)} ›')),
      ]),
      const SizedBox(height: 10),
      if (hourly.isEmpty)
        Text('Hourly forecast series unavailable for current telemetry state.', style: Theme.of(context).textTheme.bodySmall)
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in hourly) Semantics(
          excludeSemantics: true, label: '${h.timeLabel}, AQI ${h.aqi}, ${h.tag}${h.isOptimalWindow ? ", safest window" : ""}',
          child: Container(
            constraints: const BoxConstraints(minWidth: 96), padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: h.isOptimalWindow ? cs.secondaryContainer : cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(h.timeLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              Text('${h.aqi}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (h.isOptimalWindow) Icon(Icons.wb_sunny_outlined, size: 12, color: cs.onSecondaryContainer),
                if (h.isOptimalWindow) const SizedBox(width: 3),
                Flexible(child: Text(h.tag, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: h.isOptimalWindow ? cs.onSecondaryContainer : cs.onSurfaceVariant))),
              ]),
            ]),
          ),
        ),
      ]),
    ])));
  }
}

class _Recommendations extends StatelessWidget {
  const _Recommendations({required this.controller, required this.st});
  final AirShiftController controller;
  final LocationStation st;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final methodNote = st.readings.isNotEmpty ? st.readings.first.limitations : st.summary;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.bolt, color: cs.primary, size: 20), const SizedBox(width: 6),
        Expanded(child: Text(AirShiftStrings.t('recommended_actions', controller.language), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        TextButton.icon(onPressed: () => showEvidenceSheet(context, title: 'Scientific Telemetry Provenance', detail: '${st.stationName} (${st.analyzerType}).', methodology: methodNote), icon: const Icon(Icons.science_outlined, size: 16), label: Text(AirShiftStrings.t('evidence', controller.language))),
      ]),
      const SizedBox(height: 6),
      for (final rec in st.recommendations) ...[
        Card(child: ListTile(
          leading: CircleAvatar(backgroundColor: cs.secondaryContainer, foregroundColor: cs.onSecondaryContainer, child: Icon(rec.iconKey == 'run' ? Icons.directions_run : (rec.iconKey == 'metro' ? Icons.subway_outlined : Icons.air_outlined), size: 20)),
          title: Text(rec.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)), subtitle: Text(rec.subtitle, style: const TextStyle(fontSize: 12)),
          trailing: TextButton(onPressed: () => showEvidenceSheet(context, title: rec.evidenceTitle, detail: rec.evidenceDetail, methodology: rec.methodology), child: Text(AirShiftStrings.t('details', controller.language))),
        )),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, required this.controller});
  final AirShiftController controller;
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  bool _showMethod = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.controller, cs = Theme.of(context).colorScheme, impact = evaluateQualifiedPlanImpact(c.planner.slots), lang = c.language;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Chip(label: Text('DAILY EXPOSURE PLANNER • ${c.mode.name.toUpperCase()}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
            if (c.planner.canUndo) TextButton.icon(onPressed: c.undoRoutineChange, icon: const Icon(Icons.undo, size: 18), label: Text(AirShiftStrings.t('undo', lang))),
          ]),
          const SizedBox(height: 6), Text(AirShiftStrings.t('optimized_schedule', lang), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          Text(
            c.hasStationTelemetry
                ? 'Active location: ${c.station.name} • Live AQI ${c.station.currentAqi} (${c.mode == UserMode.child ? "Child-safe outdoor prioritization" : (c.mode == UserMode.scientific ? "Diurnal dispersion timing" : "Practical daily routine")})'
                : 'Active location: ${c.station.name} • Connect live telemetry for updated baselines',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (c.planner.lastActionMessage != null) Text(c.planner.lastActionMessage!, style: TextStyle(color: cs.primary, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _impactBox(context, AirShiftStrings.t('personal_exposure', lang), impact.personalExposureLabel, impact.personalExposureSummary, cs.primary)),
            const SizedBox(width: 10),
            Expanded(child: _impactBox(context, AirShiftStrings.t('transit_footprint', lang), impact.emissionsLabel, impact.emissionsSummary, cs.secondary)),
          ]),
        ]))),
        const SizedBox(height: 12),
        for (final slot in c.planner.slots) ...[_slotCard(context, c, slot), const SizedBox(height: 10)],
        Card(child: Column(children: [
          ListTile(leading: Icon(Icons.menu_book_outlined, color: cs.primary), title: const Text('Scientific Methodology & Assumptions', style: TextStyle(fontWeight: FontWeight.w700)), trailing: Icon(_showMethod ? Icons.expand_less : Icons.expand_more), onTap: () => setState(() => _showMethod = !_showMethod)),
          if (_showMethod) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text(impact.methodologyNote, style: Theme.of(context).textTheme.bodySmall)),
        ])),
      ]))),
    ]);
  }

  Widget _impactBox(BuildContext ctx, String t, String h, String b, Color a) => Container(
    padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Theme.of(ctx).colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: a)), Text(h, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)), Text(b, style: Theme.of(ctx).textTheme.bodySmall)]),
  );

  Widget _slotCard(BuildContext ctx, AirShiftController c, RoutineSlot s) {
    final cs = Theme.of(ctx).colorScheme, lang = c.language;
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${s.period.name.toUpperCase()} • ${s.timeRangeLabel}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)), Text(s.title, style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))]),
        if (s.baselineAqi >= 0) AqiCategoryChip(aqi: s.baselineAqi, standard: c.standard) else const Chip(label: Text('Awaiting Telemetry', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
      ]),
      const SizedBox(height: 4), Text('${s.durationMinutes} min • ${s.isOutdoor ? "Outdoor" : "Indoor"} • ${s.transportMode.name.toUpperCase()}', style: Theme.of(ctx).textTheme.labelMedium),
      Text(s.rationale, style: Theme.of(ctx).textTheme.bodySmall),
      if (s.suggestedAlternative != null) Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(8)), child: Text(s.suggestedAlternative!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 6, children: [
        FilledButton(onPressed: s.suggestedAqi == null || s.decision == RoutineDecision.shifted ? null : () => c.applyRoutineDecision(s.id, RoutineDecision.shifted), child: Text(s.decision == RoutineDecision.shifted ? 'Shifted' : AirShiftStrings.t('shift_time', lang))),
        FilledButton.tonal(onPressed: s.decision == RoutineDecision.kept ? null : () => c.applyRoutineDecision(s.id, RoutineDecision.kept), child: Text(s.decision == RoutineDecision.kept ? 'Kept' : AirShiftStrings.t('keep_scheduled', lang))),
        OutlinedButton(onPressed: s.decision == RoutineDecision.ignored ? null : () => c.applyRoutineDecision(s.id, RoutineDecision.ignored), child: Text(s.decision == RoutineDecision.ignored ? 'Ignored' : AirShiftStrings.t('ignore', lang))),
        IconButton(tooltip: 'Edit Routine', constraints: const BoxConstraints(minWidth: 48, minHeight: 48), onPressed: () => showEditRoutineSheet(ctx, c, s), icon: const Icon(Icons.edit_outlined)),
      ]),
    ])));
  }
}
