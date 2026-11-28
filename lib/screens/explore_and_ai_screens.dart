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
    final reading = st.tryReadingFor(c.selectedPollutant), isSci = c.mode == UserMode.scientific;
    final peak = st.hourly.isEmpty ? null : st.hourly.reduce((a, b) => a.aqi >= b.aqi ? a : b);
    final best = st.hourly.isEmpty ? null : st.hourly.reduce((a, b) => a.aqi <= b.aqi ? a : b);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (reading == null) ...[
          StatusNoticeBanner(controller: c),
          const SizedBox(height: 10),
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No live pollutant telemetry loaded. Retry live telemetry or enable Demo Mode in Settings.'))),
        ] else ...[
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final r in st.readings) ...[FilterChip(selected: r.pollutant == reading.pollutant, label: Text(r.symbol), onSelected: (_) => c.selectPollutant(r.pollutant)), const SizedBox(width: 8)],
          ])),
          const SizedBox(height: 10),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [ProvenanceBadge(provenance: reading.provenance, status: c.dataStatus), const SizedBox(width: 8), Expanded(child: Text('${reading.sourceName} • ${reading.averagingPeriod}', textAlign: TextAlign.end, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall))]),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text(reading.concentration.toStringAsFixed(1), style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 6), Text(reading.unit, style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary)),
              ]),
              if (reading.hasSubIndex)
                AqiCategoryChip(aqi: reading.aqiIndex, standard: c.standard)
              else
                AqiCategoryChip(aqi: st.currentAqi, standard: c.standard),
            ]),
            const SizedBox(height: 4),
            Text(
              reading.hasSubIndex
                  ? '${reading.symbol} sub-index: ${reading.aqiIndex} (${c.standard == AqiStandard.usEpa ? "US EPA" : "Indian NAQI"}) — concentration and AQI index are distinct metrics.'
                  : '${reading.symbol} concentration from live feed (pollutant sub-index omitted by upstream; overall ${st.city} AQI is ${st.currentAqi}).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (c.mode == UserMode.child) ...[
              const SizedBox(height: 10),
              Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.secondaryContainer.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(12)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.child_care, size: 20, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Kid-Friendly Air Guide', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text('${classifyAqi(reading.aqiIndex, c.standard).childGuidance} (${reading.symbol} in ${st.city})', style: Theme.of(context).textTheme.bodySmall),
                ])),
              ])),
            ] else if (c.mode == UserMode.everyday) ...[
              const SizedBox(height: 10),
              Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.health_and_safety_outlined, size: 20, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Everyday Health Meaning', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text('${classifyAqi(reading.aqiIndex, c.standard).guidance} (${st.city})', style: Theme.of(context).textTheme.bodySmall),
                ])),
              ])),
            ] else if (isSci && reading.guidelines.isNotEmpty) ...[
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
            Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Diurnal AQI Forecast Curve', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              if (peak != null && best != null)
                Wrap(spacing: 10, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                    Text('Peak ${peak.aqi} (${peak.timeLabel})', style: Theme.of(context).textTheme.labelSmall),
                  ]),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: cs.secondary, shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                    Text('Lowest ${best.aqi} (${best.timeLabel})', style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: cs.secondary)),
                  ]),
                ]),
            ]),
            const SizedBox(height: 10),
            if (st.hourly.isEmpty)
              const Text('Hourly forecast points unavailable for this location right now.')
            else if (st.hourly.length == 1)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
                child: Text('Single forecast point available: ${st.hourly.first.timeLabel} • AQI ${st.hourly.first.aqi} • PM2.5 ${st.hourly.first.pm25.toStringAsFixed(1)} µg/m³'),
              )
            else if (peak != null && best != null)
              Semantics(
                excludeSemantics: true, label: 'Hourly AQI forecast chart. Peak AQI ${peak.aqi} at ${peak.timeLabel}; lowest AQI ${best.aqi} at ${best.timeLabel}.',
                child: SizedBox(height: 185, width: double.infinity, child: CustomPaint(painter: _ChartPainter(hourly: st.hourly, lineColor: cs.primary, optimalColor: cs.secondary, windowColor: cs.secondaryContainer.withValues(alpha: 0.48), gridColor: cs.outlineVariant.withValues(alpha: 0.45), labelColor: cs.onSurfaceVariant))),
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
        ],
      ]))),
    ]);
  }
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({required this.hourly, required this.lineColor, required this.optimalColor, required this.windowColor, required this.gridColor, required this.labelColor});
  final List<HourlyForecast> hourly;
  final Color lineColor, optimalColor, windowColor, gridColor, labelColor;

  static int _ceilScale(int maxAqi) {
    if (maxAqi <= 100) return 100;
    if (maxAqi <= 150) return 150;
    if (maxAqi <= 200) return 200;
    if (maxAqi <= 300) return 300;
    if (maxAqi <= 400) return 400;
    return 500;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (hourly.length < 2) return;
    const lp = 38.0, rp = 16.0, tpPad = 20.0, bp = 26.0;
    final cw = (size.width - lp - rp).clamp(40.0, double.infinity), ch = (size.height - bp - tpPad).clamp(40.0, double.infinity);
    final maxObs = hourly.map((h) => h.aqi).reduce((a, b) => a > b ? a : b);
    final maxY = _ceilScale(maxObs);
    final gp = Paint()..color = gridColor..strokeWidth = 1;
    final ls = TextStyle(color: labelColor, fontSize: 10, fontFeatures: const [FontFeature.tabularFigures()]);

    for (final v in [0, (maxY / 2).round(), maxY]) {
      final y = tpPad + ch * (1 - v / maxY);
      canvas.drawLine(Offset(lp, y), Offset(size.width - rp, y), gp);
      final tp = TextPainter(text: TextSpan(text: '$v', style: ls), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(lp - tp.width - 6, y - 6));
    }

    final opt = hourly.indexWhere((h) => h.isOptimalWindow);
    final dx = cw / (hourly.length - 1);
    if (opt >= 0) {
      final bandLeft = (lp + opt * dx - dx * 0.42).clamp(lp, size.width - rp);
      final bandRight = (lp + opt * dx + dx * 0.42).clamp(lp, size.width - rp);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(bandLeft, tpPad, bandRight, tpPad + ch), const Radius.circular(6)), Paint()..color = windowColor);
    }

    final points = <Offset>[
      for (var i = 0; i < hourly.length; i++)
        Offset(lp + i * dx, tpPad + ch * (1 - hourly[i].aqi.clamp(0, maxY) / maxY)),
    ];

    final areaPath = Path()..moveTo(points.first.dx, tpPad + ch);
    for (final pt in points) {
      areaPath.lineTo(pt.dx, pt.dy);
    }
    areaPath..lineTo(points.last.dx, tpPad + ch)..close();
    canvas.drawPath(
      areaPath,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [lineColor.withValues(alpha: 0.16), lineColor.withValues(alpha: 0.01)]).createShader(Rect.fromLTWH(lp, tpPad, cw, ch)),
    );

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      linePath.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(linePath, Paint()..color = lineColor..strokeWidth = 2.2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);

    final stride = (cw / hourly.length) < 58 && hourly.length > 5 ? 2 : 1;
    for (var i = 0; i < hourly.length; i++) {
      final pt = points[i], isOpt = i == opt;
      canvas.drawCircle(pt, isOpt ? 5.0 : 3.5, Paint()..color = isOpt ? optimalColor : lineColor);
      canvas.drawCircle(pt, isOpt ? 2.0 : 1.5, Paint()..color = Colors.white);

      if (hourly.length <= 10 || isOpt || i == 0 || i == hourly.length - 1) {
        final vTp = TextPainter(
          text: TextSpan(text: '${hourly[i].aqi}', style: ls.copyWith(fontWeight: isOpt ? FontWeight.w800 : FontWeight.w600, color: isOpt ? optimalColor : labelColor, fontSize: 10)),
          textDirection: TextDirection.ltr,
        )..layout();
        vTp.paint(canvas, Offset((pt.dx - vTp.width / 2).clamp(lp, size.width - rp - vTp.width), (pt.dy - 15).clamp(2.0, tpPad + ch - 12)));
      }

      if (i % stride == 0 || i == hourly.length - 1) {
        final xTp = TextPainter(text: TextSpan(text: hourly[i].timeLabel, style: ls), textDirection: TextDirection.ltr)..layout();
        xTp.paint(canvas, Offset((pt.dx - xTp.width / 2).clamp(lp - 8, size.width - xTp.width - 2), size.height - 18));
      }
    }
  }
  @override
  bool shouldRepaint(covariant _ChartPainter o) => o.hourly != hourly || o.lineColor != lineColor || o.optimalColor != optimalColor || o.windowColor != windowColor || o.gridColor != gridColor || o.labelColor != labelColor;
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
          Card(child: ListTile(leading: CircleAvatar(backgroundColor: cs.primaryContainer, child: Icon(Icons.smart_toy_outlined, color: cs.onPrimaryContainer)), title: const Text('AirShift Assistant (Gemini Grounded)', style: TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(c.station.currentAqi >= 0 ? 'Context: ${c.station.name} • AQI ${c.station.currentAqi}' : 'Context: ${c.station.name} • Telemetry unavailable'), trailing: ProvenanceBadge(provenance: c.station.provenance, status: c.dataStatus, compact: true))),
          if (isChild) Container(margin: const EdgeInsets.only(top: 8), padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(10)), child: const Text('Child-Friendly safety active: free-form AI chat is disabled. Choose a guided topic below.', style: TextStyle(fontSize: 12))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final t in const ['Best outdoor workout window', 'Optimal home ventilation hours', 'Low-exposure commute route']) ActionChip(label: Text(t), onPressed: c.aiBusy ? null : () => _submit(t, isPreset: true))]),
          const SizedBox(height: 10),
          if (c.aiBusy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
          if (c.messages.isEmpty)
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(
              c.hasStationTelemetry
                  ? 'Ask about outdoor exercise timing, indoor filtration, home ventilation, or commute routes for ${c.station.name} (AQI ${c.station.currentAqi}).'
                  : 'Fetch live telemetry or select a city above to ground Gemini AI responses in real air-quality measurements.',
              style: Theme.of(context).textTheme.bodySmall,
            ))),
          for (final msg in c.messages)
            if (msg.isUser) Align(alignment: Alignment.centerRight, child: Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)), child: Text(msg.text ?? '', style: TextStyle(color: cs.onPrimaryContainer))))
            else if (msg.errorMessage != null) _aiErrorCard(context, c, msg)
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

  Widget _aiErrorCard(BuildContext context, AirShiftController c, ChatMessage msg) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: cs.errorContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.error_outline, size: 18, color: cs.error),
            const SizedBox(width: 6),
            Text('Gemini Request Failed', style: TextStyle(fontWeight: FontWeight.w700, color: cs.error)),
          ]),
          const SizedBox(height: 6),
          Text(msg.errorMessage ?? 'Request failed.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            FilledButton.tonalIcon(
              onPressed: c.aiBusy ? null : () => c.retryAiMessage(msg.id),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry Gemini'),
            ),
            if (c.hasStationTelemetry)
              OutlinedButton(
                onPressed: c.aiBusy ? null : () => c.useOfflineGuidanceForMessage(msg.id),
                child: const Text('Use Rule-Based Offline Guidance'),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _aiCard(BuildContext context, AiStructuredResponse r) {
    final cs = Theme.of(context).colorScheme;
    return Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Chip(label: Text(r.verdict, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(r.isFallback ? Icons.rule : Icons.auto_awesome, size: 14, color: r.isFallback ? cs.outline : cs.secondary),
          const SizedBox(width: 4),
          Text(r.isFallback ? 'Rule-Based Offline Guidance (Not Gemini)' : 'AI Generated • Gemini', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: r.isFallback ? cs.outline : cs.secondary)),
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
