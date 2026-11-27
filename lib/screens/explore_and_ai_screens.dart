import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/models.dart';
import '../core/science_engine.dart';
import '../state/app_state.dart';
import '../widgets/shared_widgets.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, required this.controller});
  final AirShiftController controller;
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  bool _showScales = false, _showMet = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, cs = Theme.of(context).colorScheme, st = c.station;
    final reading = st.readingFor(c.selectedPollutant), isSci = c.mode == UserMode.scientific;
    final peak = st.hourly.reduce((a, b) => a.aqi >= b.aqi ? a : b), best = st.hourly.reduce((a, b) => a.aqi <= b.aqi ? a : b);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ModeSwitcherPill(controller: c), const SizedBox(height: 10),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          for (final r in st.readings) ...[FilterChip(selected: r.pollutant == reading.pollutant, label: Text(r.symbol), onSelected: (_) => c.selectPollutant(r.pollutant)), const SizedBox(width: 8)],
        ])),
        const SizedBox(height: 10),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [ProvenanceBadge(provenance: reading.provenance), const SizedBox(width: 8), Expanded(child: Text('${reading.sourceName} • ${reading.averagingPeriod}', textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall))]),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(reading.concentration.toStringAsFixed(1), style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: 6), Text(reading.unit, style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary)),
            ]),
            AqiCategoryChip(aqi: reading.aqiIndex, standard: c.standard),
          ]),
          const SizedBox(height: 4),
          Text('${reading.symbol} sub-index: ${reading.aqiIndex} (${c.standard == AqiStandard.usEpa ? "US EPA" : "Indian NAQI"}) — concentration and AQI index are distinct metrics.', style: Theme.of(context).textTheme.bodySmall),
          if (isSci && reading.guidelines.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              for (final g in reading.guidelines) ...[
                Expanded(child: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(10)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${g.authority} (${g.limitValue} ${g.unit})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  Builder(builder: (_) {
                    final ratio = computeExceedanceRatio(reading, g);
                    return Text(ratio == null ? 'Period N/A' : '${ratio.toStringAsFixed(1)}× ref', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: (ratio ?? 0) > 1 ? cs.error : cs.secondary));
                  }),
                ]))),
                if (g != reading.guidelines.last) const SizedBox(width: 8),
              ],
            ]),
          ],
          const SizedBox(height: 8), Text('Limitations: ${reading.limitations}', style: Theme.of(context).textTheme.bodySmall),
        ]))),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('24-Hour Diurnal Dispersion Curve (AQI Forecast)', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Semantics(
            excludeSemantics: true, label: 'Hourly AQI forecast chart. Peak AQI ${peak.aqi} at ${peak.timeLabel}; lowest AQI ${best.aqi} at ${best.timeLabel}.',
            child: SizedBox(height: 160, width: double.infinity, child: CustomPaint(painter: _ChartPainter(hourly: st.hourly, lineColor: cs.primary, windowColor: cs.secondaryContainer.withValues(alpha: 0.45), gridColor: cs.outlineVariant.withValues(alpha: 0.4), labelColor: cs.onSurfaceVariant))),
          ),
        ]))),
        if (isSci) ...[
          const SizedBox(height: 10),
          Card(child: Column(children: [
            ListTile(title: const Text('AQI Scales & Breakpoints (Indian NAQI vs US EPA)'), trailing: Icon(_showScales ? Icons.expand_less : Icons.expand_more), onTap: () => setState(() => _showScales = !_showScales)),
            if (_showScales) const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('US EPA 2024 PM2.5 (24h): Good 0–9.0, Moderate 9.1–35.4, USG 35.5–55.4, Unhealthy 55.5–125.4 (151–200). Indian NAQI PM2.5: Good 0–30, Satisfactory 31–60, Moderate 61–90, Poor 91–120.', style: TextStyle(fontSize: 12))),
            const Divider(height: 1),
            ListTile(title: const Text('Meteorological Drivers & Validity'), trailing: Icon(_showMet ? Icons.expand_less : Icons.expand_more), onTap: () => setState(() => _showMet = !_showMet)),
            if (_showMet) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('Forecast valid until ${reading.forecastValidTime.toLocal()}. Hourly metrics are never compared directly against annual limits.', style: const TextStyle(fontSize: 12))),
          ])),
        ],
      ]))),
    ]);
  }
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({required this.hourly, required this.lineColor, required this.windowColor, required this.gridColor, required this.labelColor});
  final List<HourlyForecast> hourly;
  final Color lineColor, windowColor, gridColor, labelColor;
  @override
  void paint(Canvas canvas, Size size) {
    if (hourly.length < 2) return;
    const lp = 32.0, bp = 24.0;
    final cw = size.width - lp - 8, ch = size.height - bp - 10, gp = Paint()..color = gridColor, dp = Paint()..color = lineColor, ls = TextStyle(color: labelColor, fontSize: 10);
    for (final v in [0, 100, 200]) {
      final y = 10 + ch * (1 - v / 250.0);
      canvas.drawLine(Offset(lp, y), Offset(size.width - 8, y), gp);
      (TextPainter(text: TextSpan(text: '$v', style: ls), textDirection: TextDirection.ltr)..layout()).paint(canvas, Offset(2, y - 6));
    }
    final opt = hourly.indexWhere((h) => h.isOptimalWindow);
    if (opt >= 0) {
      final dx = cw / (hourly.length - 1);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(lp + opt * dx - dx * 0.4, 10, dx * 0.8, ch), const Radius.circular(6)), Paint()..color = windowColor);
    }
    final path = Path();
    for (var i = 0; i < hourly.length; i++) {
      final x = lp + (cw * i / (hourly.length - 1)), y = 10 + ch * (1 - hourly[i].aqi.clamp(0, 250) / 250.0);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      canvas.drawCircle(Offset(x, y), 4, dp);
      final tp = TextPainter(text: TextSpan(text: hourly[i].timeLabel, style: ls), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, size.height - 18));
    }
    canvas.drawPath(path, Paint()..color = lineColor..strokeWidth = 2.5..style = PaintingStyle.stroke);
  }
  @override
  bool shouldRepaint(covariant _ChartPainter o) => o.hourly != hourly || o.lineColor != lineColor || o.windowColor != windowColor || o.gridColor != gridColor || o.labelColor != labelColor;
}

class AskAiScreen extends StatefulWidget {
  const AskAiScreen({super.key, required this.controller});
  final AirShiftController controller;
  @override
  State<AskAiScreen> createState() => _AskAiScreenState();
}

class _AskAiScreenState extends State<AskAiScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  String? _inputError;
  @override
  void dispose() { _inputCtrl.dispose(); super.dispose(); }
  Future<void> _submit(String text, {bool isPreset = false}) async {
    final err = await widget.controller.sendAiQuestion(text, isPresetInquiry: isPreset);
    if (!mounted) return;
    setState(() => _inputError = err);
    if (err == null && !isPreset) _inputCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, cs = Theme.of(context).colorScheme, isChild = c.mode == UserMode.child;
    return Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), children: [
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Card(child: ListTile(leading: CircleAvatar(backgroundColor: cs.primaryContainer, child: Icon(Icons.smart_toy_outlined, color: cs.onPrimaryContainer)), title: const Text('AirShift Assistant (Gemini Grounded)', style: TextStyle(fontWeight: FontWeight.w700)), subtitle: Text('Context: ${c.station.name} • AQI ${c.station.currentAqi}'), trailing: ProvenanceBadge(provenance: c.station.provenance, compact: true))),
          if (isChild) Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(10)), child: const Text('Child-Friendly safety active: free-form AI chat is disabled. Choose a guided topic below.', style: TextStyle(fontSize: 12))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final t in const ['Best outdoor workout window', 'Optimal home ventilation hours', 'Low-exposure commute route']) ActionChip(label: Text(t), onPressed: c.aiBusy ? null : () => _submit(t, isPreset: true))]),
          const SizedBox(height: 10),
          for (final msg in c.messages)
            if (msg.isUser) Align(alignment: Alignment.centerRight, child: Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)), child: Text(msg.text ?? '', style: TextStyle(color: cs.onPrimaryContainer))))
            else if (msg.structured != null) _aiCard(context, msg.structured!),
        ]))),
      ])),
      SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_inputError != null) Text(_inputError!, style: TextStyle(color: cs.error, fontSize: 12)),
        Row(children: [
          Expanded(child: TextField(controller: _inputCtrl, enabled: !isChild && !c.aiBusy, maxLength: 350, onSubmitted: (v) => _submit(v), decoration: InputDecoration(counterText: '', hintText: isChild ? 'Tap a guided topic above' : 'Ask about air windows, routes, ventilation...'))),
          const SizedBox(width: 8), SizedBox(width: 48, height: 48, child: IconButton.filled(tooltip: 'Send Question', onPressed: isChild || c.aiBusy ? null : () => _submit(_inputCtrl.text), icon: const Icon(Icons.send))),
        ]),
        Text('Grounded in station telemetry & dispersion rules. Not medical advice.', style: Theme.of(context).textTheme.bodySmall),
      ]))))),
    ]);
  }

  Widget _aiCard(BuildContext context, AiStructuredResponse r) {
    final cs = Theme.of(context).colorScheme;
    return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Chip(label: Text(r.verdict, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (r.isFallback) const Text('Offline Fallback', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          IconButton(tooltip: 'Copy response', constraints: const BoxConstraints(minWidth: 48, minHeight: 48), onPressed: () { Clipboard.setData(ClipboardData(text: '${r.directAnswer}\n\n${r.suggestedAction}')); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Response copied'))); }, icon: const Icon(Icons.content_copy, size: 18)),
        ]),
      ]),
      Text('Direct Answer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)), Text(r.directAnswer, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6), Text('Suggested Action', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary)), Text(r.suggestedAction),
      const SizedBox(height: 6), Text('Scientific Explanation', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.tertiary)), Text(r.scientificExplanation, style: Theme.of(context).textTheme.bodySmall),
      Text('Evidence: ${r.evidenceSource} • Limitations: ${r.limitations}', style: Theme.of(context).textTheme.labelSmall),
    ])));
  }
}
