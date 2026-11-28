/// Typed scientific, planning, and AI domain models for AirShift.
library;

enum UserMode { child, everyday, scientific }
enum AqiStandard { usEpa, indianNaqi }
enum DataProvenance { observed, modeled, estimated, demo, stale }
enum DataStatus { loading, live, cached, unavailable, demo }
enum PollutantType { pm25, pm10, no2, o3, so2, co }
enum RoutinePeriod { morning, afternoon, evening }
enum RoutineDecision { pending, kept, shifted, ignored }
enum TransportMode { indoor, metro, car, walk, cycle }

class SavedLocation {
  const SavedLocation({
    required this.id,
    this.placeId,
    required this.displayName,
    this.locality = '',
    required this.city,
    this.district = '',
    required this.state,
    this.countryCode = 'IN',
    required this.latitude,
    required this.longitude,
    this.source = 'curated',
    this.isGps = false,
  });

  final String id;
  final String? placeId;
  final String displayName;
  final String locality;
  final String city;
  final String district;
  final String state;
  final String countryCode;
  final double latitude;
  final double longitude;
  final String source;
  final bool isGps;

  String get subtitle {
    final parts = <String>[
      if (locality.isNotEmpty && locality.toLowerCase() != displayName.toLowerCase() && locality.toLowerCase() != city.toLowerCase()) locality,
      if (city.isNotEmpty && city.toLowerCase() != displayName.toLowerCase()) city,
      if (district.isNotEmpty && district.toLowerCase() != city.toLowerCase() && district.toLowerCase() != displayName.toLowerCase()) district,
      if (state.isNotEmpty && state.toLowerCase() != city.toLowerCase()) state,
    ];
    return parts.isEmpty ? '${latitude.toStringAsFixed(2)}, ${longitude.toStringAsFixed(2)}' : parts.join(', ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'placeId': placeId,
        'displayName': displayName,
        'locality': locality,
        'city': city,
        'district': district,
        'state': state,
        'countryCode': countryCode,
        'latitude': latitude,
        'longitude': longitude,
        'source': source,
      };

  factory SavedLocation.fromJson(Map<String, dynamic> j) => SavedLocation(
        id: j['id'] as String,
        placeId: j['placeId'] as String?,
        displayName: (j['displayName'] as String?) ?? (j['city'] as String?) ?? 'Location',
        locality: (j['locality'] as String?) ?? '',
        city: (j['city'] as String?) ?? '',
        district: (j['district'] as String?) ?? '',
        state: (j['state'] as String?) ?? '',
        countryCode: (j['countryCode'] as String?) ?? 'IN',
        latitude: (j['latitude'] as num).toDouble(),
        longitude: (j['longitude'] as num).toDouble(),
        source: (j['source'] as String?) ?? 'saved',
      );
}

class GuidelineThreshold {
  const GuidelineThreshold({required this.authority, required this.averagingPeriod, required this.limitValue, required this.unit});
  final String authority, averagingPeriod, unit;
  final double limitValue;
}

class PollutantReading {
  const PollutantReading({
    required this.pollutant, required this.concentration, required this.unit, required this.averagingPeriod,
    required this.aqiIndex, required this.aqiScale, required this.provenance, required this.sourceName,
    required this.analyzerType, required this.observationTime, required this.forecastValidTime,
    this.uncertaintyPct, this.guidelines = const [], this.limitations = '', this.hasSubIndex = true,
  });
  final PollutantType pollutant;
  final double concentration;
  final String unit, averagingPeriod, sourceName, analyzerType, limitations;
  final int aqiIndex;
  final bool hasSubIndex;
  final AqiStandard aqiScale;
  final DataProvenance provenance;
  final DateTime observationTime, forecastValidTime;
  final double? uncertaintyPct;
  final List<GuidelineThreshold> guidelines;
  String get symbol => const {PollutantType.pm25: 'PM2.5', PollutantType.pm10: 'PM10', PollutantType.no2: 'NO₂', PollutantType.o3: 'O₃', PollutantType.so2: 'SO₂', PollutantType.co: 'CO'}[pollutant]!;
}

class HourlyForecast {
  const HourlyForecast({required this.timeLabel, required this.hour, required this.aqi, required this.pm25, required this.tag, this.isOptimalWindow = false, this.mixingHeightM});
  final String timeLabel, tag;
  final int hour, aqi;
  final double pm25;
  final bool isOptimalWindow;
  final int? mixingHeightM;
}

class RecommendationItem {
  const RecommendationItem({required this.id, required this.title, required this.subtitle, required this.iconKey, required this.evidenceTitle, required this.evidenceDetail, required this.methodology});
  final String id, title, subtitle, iconKey, evidenceTitle, evidenceDetail, methodology;
}

class LocationStation {
  const LocationStation({
    required this.id, required this.name, required this.city, required this.latitude, required this.longitude,
    required this.defaultStandard, required this.stationName, required this.analyzerType, required this.temperatureC,
    required this.windLabel, required this.humidityPct, required this.currentAqi, required this.dominantPollutant,
    required this.summary, required this.readings, required this.hourly, required this.recommendations,
    required this.lastUpdated, this.provenance = DataProvenance.demo, this.isStale = false,
  });
  final String id, name, city, stationName, analyzerType, windLabel, summary;
  final double latitude, longitude, temperatureC;
  final int humidityPct, currentAqi;
  final AqiStandard defaultStandard;
  final PollutantType dominantPollutant;
  final List<PollutantReading> readings;
  final List<HourlyForecast> hourly;
  final List<RecommendationItem> recommendations;
  final DateTime lastUpdated;
  final DataProvenance provenance;
  final bool isStale;
  PollutantReading? tryReadingFor(PollutantType type) {
    if (readings.isEmpty) return null;
    for (final r in readings) {
      if (r.pollutant == type) return r;
    }
    return readings.first;
  }
  PollutantReading readingFor(PollutantType type) => readings.firstWhere((r) => r.pollutant == type, orElse: () => readings.first);
}

class RoutineSlot {
  const RoutineSlot({
    required this.id, required this.period, required this.title, required this.startHour, required this.startMinute,
    required this.durationMinutes, required this.isOutdoor, required this.transportMode, required this.baselineAqi,
    required this.rationale, this.suggestedStartHour, this.suggestedStartMinute, this.suggestedAlternative,
    this.suggestedAqi, this.suggestedTransport, this.commuteDistanceKm = 0, this.decision = RoutineDecision.pending,
  });
  final String id, title, rationale;
  final RoutinePeriod period;
  final int startHour, startMinute, durationMinutes, baselineAqi;
  final bool isOutdoor;
  final TransportMode transportMode;
  final int? suggestedStartHour, suggestedStartMinute, suggestedAqi;
  final String? suggestedAlternative;
  final TransportMode? suggestedTransport;
  final double commuteDistanceKm;
  final RoutineDecision decision;

  String get timeRangeLabel => '${_fmt(startHour, startMinute)} – ${_fmtMin(startHour * 60 + startMinute + durationMinutes)}';
  String? get suggestedTimeLabel => suggestedStartHour == null ? null : _fmt(suggestedStartHour!, suggestedStartMinute ?? 0);

  RoutineSlot copyWith({
    String? title, int? startHour, int? startMinute, int? durationMinutes, bool? isOutdoor,
    TransportMode? transportMode, int? baselineAqi, String? rationale, int? suggestedStartHour,
    int? suggestedStartMinute, String? suggestedAlternative, int? suggestedAqi,
    TransportMode? suggestedTransport, double? commuteDistanceKm, RoutineDecision? decision,
  }) => RoutineSlot(
        id: id, period: period, title: title ?? this.title, startHour: startHour ?? this.startHour,
        startMinute: startMinute ?? this.startMinute, durationMinutes: durationMinutes ?? this.durationMinutes,
        isOutdoor: isOutdoor ?? this.isOutdoor, transportMode: transportMode ?? this.transportMode,
        baselineAqi: baselineAqi ?? this.baselineAqi, rationale: rationale ?? this.rationale,
        suggestedStartHour: suggestedStartHour ?? this.suggestedStartHour, suggestedStartMinute: suggestedStartMinute ?? this.suggestedStartMinute,
        suggestedAlternative: suggestedAlternative ?? this.suggestedAlternative, suggestedAqi: suggestedAqi ?? this.suggestedAqi,
        suggestedTransport: suggestedTransport ?? this.suggestedTransport, commuteDistanceKm: commuteDistanceKm ?? this.commuteDistanceKm,
        decision: decision ?? this.decision,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'period': period.name, 'title': title, 'startHour': startHour, 'startMinute': startMinute,
        'durationMinutes': durationMinutes, 'isOutdoor': isOutdoor, 'transportMode': transportMode.name,
        'baselineAqi': baselineAqi, 'rationale': rationale, 'suggestedStartHour': suggestedStartHour,
        'suggestedStartMinute': suggestedStartMinute, 'suggestedAlternative': suggestedAlternative,
        'suggestedAqi': suggestedAqi, 'suggestedTransport': suggestedTransport?.name,
        'commuteDistanceKm': commuteDistanceKm, 'decision': decision.name,
      };

  factory RoutineSlot.fromJson(Map<String, dynamic> j) => RoutineSlot(
        id: j['id'] as String, period: RoutinePeriod.values.byName(j['period'] as String), title: j['title'] as String,
        startHour: j['startHour'] as int, startMinute: j['startMinute'] as int, durationMinutes: j['durationMinutes'] as int,
        isOutdoor: j['isOutdoor'] as bool, transportMode: TransportMode.values.byName(j['transportMode'] as String),
        baselineAqi: j['baselineAqi'] as int, rationale: j['rationale'] as String,
        suggestedStartHour: j['suggestedStartHour'] as int?, suggestedStartMinute: j['suggestedStartMinute'] as int?,
        suggestedAlternative: j['suggestedAlternative'] as String?, suggestedAqi: j['suggestedAqi'] as int?,
        suggestedTransport: j['suggestedTransport'] == null ? null : TransportMode.values.byName(j['suggestedTransport'] as String),
        commuteDistanceKm: (j['commuteDistanceKm'] as num?)?.toDouble() ?? 0, decision: RoutineDecision.values.byName(j['decision'] as String),
      );

  static String _fmtMin(int m) => _fmt((m % 1440) ~/ 60, m % 60);
  static String _fmt(int h, int m) => '${(h % 12 == 0 ? 12 : h % 12).toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
}

class AiStructuredResponse {
  const AiStructuredResponse({
    required this.verdict, required this.directAnswer, required this.suggestedAction,
    required this.scientificExplanation, required this.evidenceSource, required this.limitations,
    required this.timestamp, this.isFallback = false,
  });
  final String verdict, directAnswer, suggestedAction, scientificExplanation, evidenceSource, limitations;
  final DateTime timestamp;
  final bool isFallback;
}
