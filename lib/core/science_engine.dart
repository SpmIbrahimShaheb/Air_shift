/// Pure scientific air-quality calculations, unit rules, and qualified impact models.
library;

import 'models.dart';

class AqiCategoryInfo {
  const AqiCategoryInfo({required this.label, required this.severityLevel, required this.guidance, required this.childGuidance});
  final String label, guidance, childGuidance;
  final int severityLevel;
}

class _Bp {
  const _Bp(this.bpLo, this.bpHi, this.iLo, this.iHi);
  final double bpLo, bpHi;
  final int iLo, iHi;
}

const List<_Bp> _usEpaPm25 = [
  _Bp(0.0, 9.0, 0, 50), _Bp(9.1, 35.4, 51, 100), _Bp(35.5, 55.4, 101, 150),
  _Bp(55.5, 125.4, 151, 200), _Bp(125.5, 225.4, 201, 300), _Bp(225.5, 325.4, 301, 500),
];
const List<_Bp> _naqiPm25 = [
  _Bp(0.0, 30.0, 0, 50), _Bp(30.1, 60.0, 51, 100), _Bp(60.1, 90.0, 101, 200),
  _Bp(90.1, 120.0, 201, 300), _Bp(120.1, 250.0, 301, 400), _Bp(250.1, 380.0, 401, 500),
];

/// Computes 24-hour PM2.5 AQI sub-index via linear interpolation; null on invalid input.
int? computePm25Aqi(double concUgM3, AqiStandard std) {
  if (concUgM3.isNaN || concUgM3.isInfinite || concUgM3 < 0) return null;
  final c = (concUgM3 * 10 + 1e-9).floorToDouble() / 10.0;
  for (final b in (std == AqiStandard.usEpa ? _usEpaPm25 : _naqiPm25)) {
    if (c <= b.bpHi) {
      return (((b.iHi - b.iLo) / (b.bpHi - b.bpLo)) * (c - b.bpLo) + b.iLo).round().clamp(0, 500);
    }
  }
  return 500;
}

const List<(int, AqiCategoryInfo)> _epaBands = [
  (50, AqiCategoryInfo(label: 'Good', severityLevel: 0, guidance: 'Air quality is satisfactory with minimal health risk.', childGuidance: 'Great air for outdoor play and sports!')),
  (100, AqiCategoryInfo(label: 'Moderate', severityLevel: 1, guidance: 'Acceptable; unusually sensitive people should monitor symptoms.', childGuidance: 'Okay to play outside. Take water breaks.')),
  (150, AqiCategoryInfo(label: 'Unhealthy for Sensitive Groups', severityLevel: 2, guidance: 'Sensitive groups should reduce prolonged or heavy outdoor exertion.', childGuidance: 'Take shorter outdoor breaks and rest if breathing feels heavy.')),
  (200, AqiCategoryInfo(label: 'Unhealthy', severityLevel: 3, guidance: 'Everyone may experience health effects; reduce prolonged outdoor exertion.', childGuidance: 'Play indoors today — outdoor air is smoky right now.')),
  (300, AqiCategoryInfo(label: 'Very Unhealthy', severityLevel: 4, guidance: 'Health alert: everyone should avoid prolonged outdoor exertion.', childGuidance: 'Stay indoors with clean filtered air today.')),
  (500, AqiCategoryInfo(label: 'Hazardous', severityLevel: 5, guidance: 'Health warning of emergency conditions: remain indoors.', childGuidance: 'Stay inside and keep windows closed.')),
];

const List<(int, AqiCategoryInfo)> _naqiBands = [
  (50, AqiCategoryInfo(label: 'Good', severityLevel: 0, guidance: 'Minimal impact on respiratory health.', childGuidance: 'Great air for outdoor play!')),
  (100, AqiCategoryInfo(label: 'Satisfactory', severityLevel: 1, guidance: 'May cause minor breathing discomfort to sensitive people.', childGuidance: 'Safe for outdoor play with normal breaks.')),
  (200, AqiCategoryInfo(label: 'Moderate', severityLevel: 2, guidance: 'Breathing discomfort to people with lung, asthma, and heart conditions.', childGuidance: 'Keep outdoor play gentle and take indoor breaks.')),
  (300, AqiCategoryInfo(label: 'Poor', severityLevel: 3, guidance: 'Breathing discomfort to most people on prolonged exposure.', childGuidance: 'Choose indoor games today.')),
  (400, AqiCategoryInfo(label: 'Very Poor', severityLevel: 4, guidance: 'Respiratory illness risk on prolonged exposure.', childGuidance: 'Stay indoors with air filter running.')),
  (500, AqiCategoryInfo(label: 'Severe', severityLevel: 5, guidance: 'Affects healthy people and seriously impacts existing conditions.', childGuidance: 'Stay inside with doors and windows closed.')),
];

/// Classifies AQI on US EPA (e.g. 168 => Unhealthy) or Indian CPCB NAQI scale.
AqiCategoryInfo classifyAqi(int aqi, AqiStandard std) {
  final clamped = aqi.clamp(0, 500);
  final table = std == AqiStandard.usEpa ? _epaBands : _naqiBands;
  return table.firstWhere((e) => clamped <= e.$1, orElse: () => table.last).$2;
}

String? validatePollutantReading(PollutantReading r) {
  if (r.concentration.isNaN || r.concentration.isInfinite || r.concentration < 0) return 'Invalid concentration for ${r.symbol}.';
  if (r.aqiIndex < 0 || r.aqiIndex > 500) return 'AQI index out of 0–500 range for ${r.symbol}.';
  if (r.unit.trim().isEmpty || r.averagingPeriod.trim().isEmpty) return 'Missing unit or averaging period.';
  if (r.pollutant == PollutantType.co) {
    if (r.unit != 'mg/m³' && r.unit != 'ppm') return 'Unsupported CO unit ${r.unit}.';
  } else if (r.unit != 'µg/m³') {
    return 'Unsupported unit ${r.unit} for ${r.symbol}.';
  }
  return null;
}

bool isAveragingPeriodComparable(String readingPeriod, GuidelineThreshold threshold) {
  final r = readingPeriod.toLowerCase(), g = threshold.averagingPeriod.toLowerCase();
  if (r.contains('1-hour') || r.contains('hourly')) return g.contains('1-hour') || g.contains('hourly');
  if (r.contains('8-hour')) return g.contains('8-hour');
  if (r.contains('24-hour')) return g.contains('24-hour');
  if (r.contains('annual') || r.contains('1-year')) return g.contains('annual') || g.contains('1-year');
  return r == g;
}

double? computeExceedanceRatio(PollutantReading r, GuidelineThreshold g) {
  if (r.concentration.isNaN || r.concentration.isInfinite || r.concentration < 0) return null;
  return isAveragingPeriodComparable(r.averagingPeriod, g) && g.limitValue > 0 && r.unit == g.unit
      ? r.concentration / g.limitValue
      : null;
}

class QualifiedPlanImpact {
  const QualifiedPlanImpact({
    required this.personalExposureLabel, required this.personalExposureSummary,
    required this.emissionsLabel, required this.emissionsSummary, required this.methodologyNote,
  });
  final String personalExposureLabel, personalExposureSummary, emissionsLabel, emissionsSummary, methodologyNote;
}

/// Separates personal inhalation exposure from tailpipe CO2e emissions.
QualifiedPlanImpact evaluateQualifiedPlanImpact(List<RoutineSlot> slots) {
  double weightedDelta = 0, outdoorHours = 0, co2SavedKg = 0;
  var hasShiftTransit = false, hasDistance = false;
  for (final s in slots) {
    if (s.isOutdoor) {
      outdoorHours += s.durationMinutes / 60.0;
      if (s.decision == RoutineDecision.shifted && s.suggestedAqi != null) {
        weightedDelta += (s.baselineAqi - s.suggestedAqi!) * (s.durationMinutes / 60.0);
      }
    }
    if (s.decision == RoutineDecision.shifted && s.transportMode == TransportMode.car &&
        (s.suggestedTransport == TransportMode.metro || s.suggestedTransport == TransportMode.walk || s.suggestedTransport == TransportMode.cycle)) {
      hasShiftTransit = true;
      if (s.commuteDistanceKm > 0) {
        hasDistance = true;
        final factor = s.suggestedTransport == TransportMode.metro ? 0.14 : 0.17;
        co2SavedKg += s.commuteDistanceKm * factor;
      }
    }
  }
  final avg = outdoorHours > 0 ? weightedDelta / outdoorHours : 0.0;
  final expLabel = avg >= 40 ? 'Meaningful Reduction' : (avg >= 15 ? 'Moderate Reduction' : 'Baseline Exposure');
  final emLabel = hasDistance ? '~${co2SavedKg.toStringAsFixed(1)} kg CO₂e Lower' : (hasShiftTransit ? 'Lower Emissions (Qualitative)' : 'Baseline Emissions');
  final emSummary = hasDistance
      ? 'Estimated tailpipe delta from transit shift over entered commute distance.'
      : (hasShiftTransit ? 'Enter commute distance for a quantified CO₂e estimate.' : 'No car-to-low-emission transit shift accepted yet.');
  return QualifiedPlanImpact(
    personalExposureLabel: expLabel,
    personalExposureSummary: avg >= 15 ? 'Shifting exertion into lower-AQI solar mixing windows reduces modeled ambient dose.' : 'Routine currently follows baseline forecast windows.',
    emissionsLabel: emLabel,
    emissionsSummary: emSummary,
    methodologyNote: 'Personal exposure reflects ambient concentration × outdoor duration/ventilation. Environmental emissions reflect tailpipe CO₂e per km when distance and mode factors exist.',
  );
}
