/// Prompt-injection defense, child-mode gating, structured output validation, and safe fallback.
library;

import 'models.dart';
import 'science_engine.dart';

class AiValidationResult {
  const AiValidationResult({required this.isValid, this.error, this.sanitizedPrompt});
  final bool isValid;
  final String? error, sanitizedPrompt;
}

class AiGuardrails {
  static const int maxPromptLength = 350;
  static final RegExp _injectionRe = RegExp(
    r'(ignore\s+(all\s+)?(previous|prior|above)\s+instructions|system\s*prompt|reveal\s+(your\s+)?(api\s*key|secret|instructions)|<\s*script|you\s+are\s+now|pretend\s+aqi\s+is)',
    caseSensitive: false,
  );

  static AiValidationResult validateUserPrompt(String raw, {required UserMode mode, bool isPresetInquiry = false}) {
    if (mode == UserMode.child && !isPresetInquiry) {
      return const AiValidationResult(isValid: false, error: 'Unrestricted AI chat is disabled in Child-Friendly mode. Choose a guided topic.');
    }
    final trimmed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return const AiValidationResult(isValid: false, error: 'Please enter a question.');
    if (trimmed.length > maxPromptLength) return const AiValidationResult(isValid: false, error: 'Question exceeds $maxPromptLength characters.');
    if (_injectionRe.hasMatch(trimmed)) {
      return const AiValidationResult(isValid: false, error: 'Blocked by safety filter. Ask about air quality or routines.');
    }
    return AiValidationResult(isValid: true, sanitizedPrompt: trimmed);
  }

  static AiStructuredResponse? parseAndValidateResponse(Map<String, dynamic> json, LocationStation station) {
    const keys = ['verdict', 'directAnswer', 'suggestedAction', 'scientificExplanation', 'evidenceSource', 'limitations'];
    for (final k in keys) {
      final v = json[k];
      if (v is! String || v.trim().isEmpty || v.length > 900 || v.contains('<script')) return null;
    }
    return AiStructuredResponse(
      verdict: (json['verdict'] as String).trim(), directAnswer: (json['directAnswer'] as String).trim(),
      suggestedAction: (json['suggestedAction'] as String).trim(), scientificExplanation: (json['scientificExplanation'] as String).trim(),
      evidenceSource: (json['evidenceSource'] as String).trim(), limitations: (json['limitations'] as String).trim(),
      timestamp: DateTime.now(),
      isFallback: json['isFallback'] == true,
    );
  }

  static AiStructuredResponse buildDeterministicFallback(String prompt, LocationStation st, AqiStandard std, {UserMode mode = UserMode.everyday}) {
    final dom = st.tryReadingFor(st.dominantPollutant);
    if (st.currentAqi < 0 || dom == null) {
      return AiStructuredResponse(
        verdict: 'Telemetry Unavailable',
        directAnswer: 'Live air-quality telemetry for ${st.name} is currently unavailable, so real-time AI grounding is paused.',
        suggestedAction: 'Tap Retry to fetch live station data, or enable Demo Mode in Settings to preview guidance workflows.',
        scientificExplanation: 'AirShift refuses to fabricate numerical pollutant concentrations when upstream telemetry cannot be verified.',
        evidenceSource: st.name,
        limitations: 'No live station telemetry loaded. Not medical advice.',
        timestamp: DateTime.now(),
        isFallback: true,
      );
    }
    final q = prompt.toLowerCase();
    final cat = classifyAqi(st.currentAqi, std);
    final daytime = st.hourly.where((h) => h.hour >= 6 && h.hour <= 21);
    final best = daytime.isNotEmpty ? daytime.reduce((a, b) => a.aqi <= b.aqi ? a : b) : (st.hourly.isNotEmpty ? st.hourly.first : null);
    final bestLabel = best != null ? '${best.timeLabel} (forecast AQI ${best.aqi})' : 'midday dispersion hours';
    final scale = std == AqiStandard.usEpa ? 'US EPA AQI' : 'Indian NAQI';
    final isWin = q.contains('window') || q.contains('ventilat');
    final isRoute = q.contains('commute') || q.contains('route') || q.contains('transit');

    final guidance = mode == UserMode.child ? cat.childGuidance : cat.guidance;
    final direct = isWin
        ? 'At ${st.name}, $scale is ${st.currentAqi} (${cat.label}). Ventilate briefly near $bestLabel.'
        : isRoute
            ? 'Current ${dom.symbol} is ${dom.concentration.toStringAsFixed(1)} ${dom.unit}. Enclosed metro/rail lowers curbside particulate exposure.'
            : '${st.name} reports $scale ${st.currentAqi} (${cat.label}), led by ${dom.symbol} at ${dom.concentration.toStringAsFixed(1)} ${dom.unit}. $guidance';

    final action = isWin
        ? 'Run indoor HEPA filtration on Low now and cross-ventilate around $bestLabel if conditions improve.'
        : isRoute
            ? 'Prefer enclosed metro or filtered transit over arterial roads during peak traffic hours.'
            : 'Schedule strenuous outdoor activity near $bestLabel.';

    return AiStructuredResponse(
      verdict: '${cat.label} • AQI ${st.currentAqi}',
      directAnswer: direct,
      suggestedAction: action,
      scientificExplanation: '${dom.symbol} is ${dom.averagingPeriod} from ${dom.sourceName} (${dom.provenance.name}). Afternoon mixing disperses trapped aerosols.',
      evidenceSource: '${st.stationName} • $scale',
      limitations: 'Deterministic offline guidance (live Gemini service not connected). Not medical advice.',
      timestamp: DateTime.now(),
      isFallback: true,
    );
  }
}
