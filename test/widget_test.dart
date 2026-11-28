import 'dart:convert';
import 'package:airshift/core/models.dart';
import 'package:airshift/main.dart';
import 'package:airshift/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Navigates 4 tabs, shifts & undoes plan, toggles EN/HI, enforces child AI lock', (tester) async {
    final controller = AirShiftController();
    await tester.pumpWidget(AirShiftApp(controller: controller));
    expect(controller.dataStatus, DataStatus.demo);
    expect(find.text('168'), findsOneWidget);
    expect(find.text('Unhealthy'), findsOneWidget);

    await tester.tap(find.text('Scientific'));
    await tester.pumpAndSettle();
    expect(controller.mode, UserMode.scientific);

    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Optimized Daily Schedule'), const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shift Time').first);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.drag(find.text('Morning Cardio Run'), const Offset(0, 180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(controller.planner.canUndo, isFalse);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Diurnal AQI Forecast Curve'), findsOneWidget);
    expect(find.textContaining('AQI Scales & Breakpoints'), findsOneWidget);

    await tester.tap(find.text('Everyday'));
    await tester.pumpAndSettle();
    expect(find.text('Everyday Health Meaning'), findsOneWidget);

    controller.setMode(UserMode.child);
    await tester.pumpAndSettle();
    expect(find.text('Kid-Friendly Air Guide'), findsOneWidget);

    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Child-Friendly safety active'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

    await tester.tap(find.text('EN | हिं'));
    await tester.pumpAndSettle();
    expect(controller.language, 'hi');
  });

  test('Controller uses same-origin routing, searches/switches custom locations, retargets Plan, and supports Child preset AI', () async {
    final seenPaths = <String>[];
    final seenHeaders = <String, String>{};
    Map<String, dynamic>? lastAskBody;
    var airCalls = 0;
    final mock = MockClient((req) async {
      seenPaths.add(req.url.path);
      seenHeaders.addAll(req.headers);
      if (req.url.path == '/v1/locations') {
        return http.Response(jsonEncode({
          'results': [
            {'id': 'loc_1', 'name': 'Mumbai, Maharashtra', 'city': 'Mumbai', 'country': 'India', 'latitude': 19.07, 'longitude': 72.88, 'defaultStandard': 'indianNaqi'},
          ],
        }), 200);
      }
      if (req.url.path == '/v1/air') {
        airCalls++;
        if (airCalls <= 2) {
          final isMumbai = req.url.queryParameters['lat']?.startsWith('19.') ?? false;
          return http.Response(jsonEncode({
            'aqi': isMumbai ? 95 : 142, 'pm25': isMumbai ? 55.0 : 52.1, 'source': 'Google Maps Air Quality API', 'attribution': 'Powered by Google Air Quality API',
            'pollutants': [{'code': 'pm25', 'value': isMumbai ? 55.0 : 52.1, 'unit': 'µg/m³'}],
            'hourly': [
              {'dateTime': '2026-11-27T12:00:00Z', 'aqi': isMumbai ? 70 : 110, 'pm25': 40.0},
              {'dateTime': '2026-11-27T15:00:00Z', 'aqi': isMumbai ? 115 : 160, 'pm25': 65.0},
            ],
          }), 200);
        }
        return http.Response('Unauthorized', 401);
      }
      lastAskBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({
        'verdict': 'Moderate', 'directAnswer': 'AQI 142 at Connaught Place.', 'suggestedAction': 'Shift run.',
        'scientificExplanation': 'Solar mixing.', 'evidenceSource': 'Google AQ', 'limitations': 'Model estimate.',
        'isFallback': false,
      }), 200);
    });

    final c = AirShiftController(apiBaseUrl: '/', client: mock, appCheckTokenProvider: () async => 'appcheck-tok-123');
    expect(c.isBackendConfigured, isTrue);
    expect(c.dataStatus, DataStatus.loading);
    expect(c.hasStationTelemetry, isFalse);

    await c.refreshCurrentStation();
    expect(seenPaths.first, '/v1/air');
    expect(seenHeaders['X-Firebase-AppCheck'], 'appcheck-tok-123');
    expect(c.dataStatus, DataStatus.live);
    expect(c.station.currentAqi, 142);
    expect(c.station.hourly.length, 2);
    expect(c.station.hourly.first.isOptimalWindow, isTrue);

    c.setMode(UserMode.child);
    expect(await c.sendAiQuestion('Best outdoor workout window', isPresetInquiry: true), isNull);
    expect(lastAskBody?['isPreset'], isTrue);
    expect(lastAskBody?['mode'], 'child');
    expect(c.messages.last.structured?.isFallback, isFalse);

    final hits = await c.searchLocations('Mumbai');
    expect(hits.single.city, 'Mumbai');
    await c.selectCustomLocation(name: hits.single.name, city: hits.single.city, latitude: hits.single.latitude, longitude: hits.single.longitude, preferredStandard: hits.single.defaultStandard);
    expect(c.station.city, 'Mumbai');
    expect(c.station.currentAqi, 95);
    expect(c.planner.slots.first.baselineAqi, 70);

    // Subsequent failure reuses fresh cache honestly
    await c.refreshCurrentStation();
    expect(c.dataStatus, DataStatus.cached);
    expect(c.errorMessage, contains('HTTP 401'));

    // Switching to another un-cached city and failing yields Unavailable (--), never fake 168 demo readings
    await c.selectLocation(c.stations[1]);
    expect(c.dataStatus, DataStatus.unavailable);
    expect(c.hasStationTelemetry, isFalse);
    expect(c.station.currentAqi, -1);

    await c.setDemoMode(true);
    expect(c.dataStatus, DataStatus.demo);
    expect(c.hasStationTelemetry, isTrue);
  });

  testWidgets('Unavailable UI shows --, Plan awaits telemetry, and Ask AI refuses silent fallback on 502 with Retry', (tester) async {
    var askCalls = 0;
    final mock = MockClient((req) async {
      if (req.url.path == '/v1/air') {
        if (askCalls == 0) {
          return http.Response(jsonEncode({
            'aqi': 330, 'pm25': 240.0, 'source': 'Google Maps Air Quality API', 'attribution': 'Powered by Google Air Quality API',
            'pollutants': [{'code': 'pm25', 'value': 240.0, 'unit': 'µg/m³'}, {'code': 'no2', 'value': 42.0, 'unit': 'ppb'}],
            'hourly': [
              {'dateTime': '2026-11-27T12:00:00Z', 'aqi': 295, 'pm25': 210.0},
              {'dateTime': '2026-11-27T15:00:00Z', 'aqi': 330, 'pm25': 240.0},
            ],
          }), 200);
        }
        return http.Response('{"error":"Unauthorized"}', 401);
      }
      askCalls++;
      return http.Response('{"error":"Live Gemini failed","retryable":true}', 502);
    });

    final c = AirShiftController(apiBaseUrl: '/', client: mock, appCheckTokenProvider: () async => 'tok');
    await c.refreshCurrentStation();
    expect(c.station.recommendations.any((r) => r.title.contains('Yellow Line')), isFalse);
    expect(c.station.readingFor(PollutantType.no2).hasSubIndex, isFalse);

    await tester.pumpWidget(AirShiftApp(controller: c));
    expect(find.text('330'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Peak 330'), findsOneWidget);

    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline Fallback'), findsNothing);
    await tester.tap(find.text('Best outdoor workout window'));
    await tester.pumpAndSettle();
    expect(find.text('Gemini Request Failed'), findsOneWidget);
    expect(find.text('Retry Gemini'), findsOneWidget);
    expect(find.text('Use Rule-Based Offline Guidance'), findsOneWidget);

    await tester.drag(find.text('AirShift Assistant (Gemini Grounded)'), const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use Rule-Based Offline Guidance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rule-Based Offline Guidance (Not Gemini)'), findsOneWidget);
  });
}
