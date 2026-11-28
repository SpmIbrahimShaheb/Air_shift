/// Clearly labeled demonstration datasets and EN/HI localized UI strings.
library;

import 'models.dart';
import 'science_engine.dart';

class AirShiftStrings {
  static const Map<String, (String, String)> _dict = {
    'home': ('Home', 'होम'), 'plan': ('Plan', 'प्लान'), 'explore': ('Explore', 'एक्सप्लोर'), 'ask_ai': ('Ask AI', 'एआई से पूछें'),
    'child': ('Child', 'बच्चे'), 'everyday': ('Everyday', 'दैनिक'), 'scientific': ('Scientific', 'वैज्ञानिक'),
    'hourly_trend': ('Hourly Dispersion Trend', 'प्रति घंटा फैलाव रुझान'), 'recommended_actions': ('Recommended Actions', 'सुझाए गए कदम'),
    'full_explorer': ('Full Explorer', 'पूर्ण एक्सप्लोरर'), 'evidence': ('Evidence', 'प्रमाण'), 'details': ('Details', 'विवरण'),
    'optimized_schedule': ('Optimized Daily Schedule', 'अनुकूलित दैनिक कार्यक्रम'), 'personal_exposure': ('Personal Exposure', 'व्यक्तिगत जोखिम'),
    'transit_footprint': ('Transit Footprint', 'यात्रा उत्सर्जन'), 'keep_scheduled': ('Keep Scheduled', 'यथावत रखें'),
    'shift_time': ('Shift Time', 'समय बदलें'), 'ignore': ('Ignore', 'अनदेखा करें'), 'undo': ('Undo', 'पूर्ववत करें'),
  };
  static String t(String key, String lang) => lang == 'hi' ? (_dict[key]?.$2 ?? key) : (_dict[key]?.$1 ?? key);
}

class DemoAirData {
  static final DateTime _now = DateTime.now();

  static const _guidelines = <PollutantType, List<GuidelineThreshold>>{
    PollutantType.pm25: [GuidelineThreshold(authority: 'WHO 24h', averagingPeriod: '24-hour', limitValue: 15, unit: 'µg/m³'), GuidelineThreshold(authority: 'Indian NAAQS', averagingPeriod: '24-hour', limitValue: 60, unit: 'µg/m³')],
    PollutantType.pm10: [GuidelineThreshold(authority: 'WHO 24h', averagingPeriod: '24-hour', limitValue: 45, unit: 'µg/m³'), GuidelineThreshold(authority: 'Indian NAAQS', averagingPeriod: '24-hour', limitValue: 100, unit: 'µg/m³')],
    PollutantType.no2: [GuidelineThreshold(authority: 'WHO 24h', averagingPeriod: '24-hour', limitValue: 25, unit: 'µg/m³'), GuidelineThreshold(authority: 'Indian NAAQS', averagingPeriod: '24-hour', limitValue: 80, unit: 'µg/m³')],
    PollutantType.o3: [GuidelineThreshold(authority: 'WHO 8h', averagingPeriod: '8-hour', limitValue: 100, unit: 'µg/m³'), GuidelineThreshold(authority: 'Indian NAAQS 8h', averagingPeriod: '8-hour', limitValue: 100, unit: 'µg/m³')],
    PollutantType.so2: [GuidelineThreshold(authority: 'WHO 24h', averagingPeriod: '24-hour', limitValue: 40, unit: 'µg/m³'), GuidelineThreshold(authority: 'Indian NAAQS', averagingPeriod: '24-hour', limitValue: 80, unit: 'µg/m³')],
    PollutantType.co: [GuidelineThreshold(authority: 'WHO 24h', averagingPeriod: '24-hour', limitValue: 4, unit: 'mg/m³'), GuidelineThreshold(authority: 'Indian NAAQS 8h', averagingPeriod: '8-hour', limitValue: 2, unit: 'mg/m³')],
  };

  static List<HourlyForecast> _hours(List<(String, int, int, double, String, bool, int)> rows) => [
        for (final r in rows) HourlyForecast(timeLabel: r.$1, hour: r.$2, aqi: r.$3, pm25: r.$4, tag: r.$5, isOptimalWindow: r.$6, mixingHeightM: r.$7),
      ];

  static List<SavedLocation> defaultIndianShortcuts() => const [
        SavedLocation(id: 'in_delhi', displayName: 'Connaught Place, New Delhi', locality: 'Connaught Place', city: 'New Delhi', district: 'New Delhi', state: 'Delhi', latitude: 28.6315, longitude: 77.2167, source: 'curated'),
        SavedLocation(id: 'in_chennai', displayName: 'Chennai, Tamil Nadu', locality: 'Chennai', city: 'Chennai', district: 'Chennai', state: 'Tamil Nadu', latitude: 13.0827, longitude: 80.2707, source: 'curated'),
        SavedLocation(id: 'in_bengaluru', displayName: 'Indiranagar, Bengaluru', locality: 'Indiranagar', city: 'Bengaluru', district: 'Bengaluru Urban', state: 'Karnataka', latitude: 12.9716, longitude: 77.5946, source: 'curated'),
        SavedLocation(id: 'in_mumbai', displayName: 'Mumbai, Maharashtra', locality: 'Mumbai', city: 'Mumbai', district: 'Mumbai', state: 'Maharashtra', latitude: 19.0760, longitude: 72.8777, source: 'curated'),
        SavedLocation(id: 'in_hyderabad', displayName: 'Hyderabad, Telangana', locality: 'Hyderabad', city: 'Hyderabad', district: 'Hyderabad', state: 'Telangana', latitude: 17.3850, longitude: 78.4867, source: 'curated'),
        SavedLocation(id: 'in_kolkata', displayName: 'Kolkata, West Bengal', locality: 'Kolkata', city: 'Kolkata', district: 'Kolkata', state: 'West Bengal', latitude: 22.5726, longitude: 88.3639, source: 'curated'),
      ];

  static List<LocationStation> buildDemoStations() => [
        _build('delhi_cp', 'Connaught Place, New Delhi', 'New Delhi', 28.6315, 77.2167, AqiStandard.usEpa,
            'Demo Reference: Delhi Urban Profile', 28, '4.2 km/h NW', 42, [79.7, 142, 45, 32, 12, 1.4],
            'Elevated particulate load in demo profile. Afternoon solar mixing (13:00–16:00) offers the cleanest outdoor window.',
            _hours([('08:00', 8, 175, 90, 'Peak', false, 420), ('11:00', 11, 149, 54.8, 'Down', false, 980), ('14:00', 14, 88, 29, 'Optimal', true, 1650), ('17:00', 17, 138, 50, 'Stir', false, 1120), ('20:00', 20, 180, 97, 'Trap', false, 490), ('23:00', 23, 195, 118, 'High', false, 380)])),
        _build('bengaluru_ind', 'Indiranagar, Bengaluru', 'Bengaluru', 12.9716, 77.5946, AqiStandard.indianNaqi,
            'Demo Reference: Bengaluru Urban Profile', 24, '9.5 km/h W', 58, [24.5, 48, 28, 41, 7, 0.7],
            'Moderate afternoon breeze sustains steady boundary-layer dispersion across the demo profile.',
            _hours([('08:00', 8, 45, 27, 'Good', false, 680), ('11:00', 11, 37, 22, 'Good', false, 1200), ('14:00', 14, 23, 14, 'Optimal', true, 1850), ('17:00', 17, 33, 20, 'Good', false, 1400), ('20:00', 20, 48, 29, 'Traffic', false, 760), ('23:00', 23, 40, 24, 'Calm', false, 610)])),
        _build('chennai_vel', 'Velachery, Chennai', 'Chennai', 12.9755, 80.2207, AqiStandard.indianNaqi,
            'Demo Reference: Chennai Coastal Profile', 30, '14.0 km/h SE', 72, [28.0, 56, 31, 38, 9, 0.8],
            'Coastal sea-breeze inflow supports moderate afternoon particulate dispersion in demo mode.',
            _hours([('08:00', 8, 62, 34, 'Morning', false, 750), ('11:00', 11, 52, 29, 'Breeze', false, 1250), ('14:00', 14, 41, 24, 'Optimal', true, 1750), ('17:00', 17, 48, 28, 'Sea Air', false, 1380), ('20:00', 20, 68, 38, 'Traffic', false, 690), ('23:00', 23, 59, 33, 'Calm', false, 580)])),
      ];

  static LocationStation _build(String id, String name, String city, double lat, double lon, AqiStandard std, String stName, double tempC, String wind, int hum, List<double> vals, String summary, List<HourlyForecast> hourly) {
    final aqi = computePm25Aqi(vals[0], std) ?? 50;
    final valid = _now.add(const Duration(hours: 1));
    const lim = 'Demonstration baseline profile; connect Google Air Quality backend for live observations.';
    const types = PollutantType.values;
    final units = ['µg/m³', 'µg/m³', 'µg/m³', 'µg/m³', 'µg/m³', 'mg/m³'];
    final periods = ['24-hour rolling mean', '24-hour rolling mean', '24-hour rolling mean', '8-hour rolling mean', '24-hour rolling mean', '8-hour rolling mean'];
    final sub = [aqi, (aqi * 0.78).round(), (vals[2] * 0.9).round(), (vals[3] * 0.9).round(), (vals[4] * 1.4).round(), (vals[5] * 18).round()];

    return LocationStation(
      id: id, name: name, city: city, latitude: lat, longitude: lon, defaultStandard: std, stationName: stName,
      analyzerType: 'Illustrative Reference (Not Live Sensor)', temperatureC: tempC, windLabel: wind, humidityPct: hum,
      currentAqi: aqi, dominantPollutant: PollutantType.pm25, summary: summary, hourly: hourly, lastUpdated: _now,
      readings: [
        for (var i = 0; i < types.length; i++)
          PollutantReading(pollutant: types[i], concentration: vals[i], unit: units[i], averagingPeriod: periods[i], aqiIndex: sub[i], aqiScale: std, provenance: DataProvenance.demo, sourceName: stName, analyzerType: 'Illustrative Reference (Not Live Sensor)', observationTime: _now, forecastValidTime: valid, guidelines: _guidelines[types[i]]!, limitations: lim),
      ],
      recommendations: [
        RecommendationItem(id: 'rec_run', title: aqi > 100 ? 'Shift outdoor run to 2:00 PM' : 'Outdoor run optimal at 2:00 PM', subtitle: 'Midday solar convection dilutes surface particulate concentration', iconKey: 'run', evidenceTitle: 'Boundary-Layer Dispersion Timing', evidenceDetail: 'Afternoon solar heating lifts planetary boundary layer height, lowering surface PM2.5 vs nocturnal inversion.', methodology: 'Matches activity MET ventilation against hourly forecast windows without claiming unverified exact % reductions.'),
        const RecommendationItem(id: 'rec_transit', title: 'Take Yellow Line Metro', subtitle: 'Enclosed rail transit avoids curbside vehicular particulate plumes', iconKey: 'metro', evidenceTitle: 'Roadside Micro-Environment Separation', evidenceDetail: 'Open curbside lanes experience higher PM2.5 and NO₂ gradients than grade-separated enclosed rail transit.', methodology: 'Separates personal inhalation exposure from tailpipe CO₂e savings (computed only when distance is entered).'),
        const RecommendationItem(id: 'rec_indoor', title: 'Pre-filter bedroom with HEPA on Low', subtitle: 'Clean indoor air before dusk cooling traps surface emissions', iconKey: 'hepa', evidenceTitle: 'Indoor Particulate Filtration Timing', evidenceDetail: 'Closing windows and running HEPA recirculation ahead of evening boundary stabilization limits indoor PM2.5.', methodology: 'Derived from ASHRAE/WHO indoor clean-air principles; no unverified room sensor reading is invented.'),
      ],
    );
  }

  static List<RoutineSlot> defaultRoutineSlots() => const [
        RoutineSlot(id: 'slot_morning', period: RoutinePeriod.morning, title: 'Morning Cardio Run', startHour: 7, startMinute: 15, durationMinutes: 45, isOutdoor: true, transportMode: TransportMode.walk, baselineAqi: 175, rationale: 'Nocturnal inversion traps morning particulates near ground level.', suggestedStartHour: 14, suggestedStartMinute: 0, suggestedAlternative: 'Shift to 2:00 PM outdoor or HEPA indoor cardio', suggestedAqi: 88),
        RoutineSlot(id: 'slot_afternoon', period: RoutinePeriod.afternoon, title: 'Lunch Walk & Commute', startHour: 13, startMinute: 30, durationMinutes: 45, isOutdoor: true, transportMode: TransportMode.car, baselineAqi: 88, rationale: 'Peak midday solar mixing offers lowest ambient AQI of the day.', suggestedStartHour: 14, suggestedStartMinute: 0, suggestedAlternative: 'Keep window & switch 8 km car trip to Metro', suggestedAqi: 88, suggestedTransport: TransportMode.metro, commuteDistanceKm: 8.0, decision: RoutineDecision.kept),
        RoutineSlot(id: 'slot_evening', period: RoutinePeriod.evening, title: 'Grocery & Errands', startHour: 18, startMinute: 30, durationMinutes: 60, isOutdoor: true, transportMode: TransportMode.car, baselineAqi: 180, rationale: 'Dusk cooling triggers rapid surface accumulation and traffic peaks.', suggestedStartHour: 14, suggestedStartMinute: 0, suggestedAlternative: 'Shift to 2:00 PM or take enclosed Metro (6 km)', suggestedAqi: 88, suggestedTransport: TransportMode.metro, commuteDistanceKm: 6.0),
      ];
}
