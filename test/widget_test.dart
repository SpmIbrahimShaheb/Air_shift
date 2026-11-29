import 'dart:async';
import 'dart:convert';
import 'package:airshift/core/models.dart';
import 'package:airshift/main.dart';
import 'package:airshift/state/app_state.dart';
import 'package:airshift/widgets/shared_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Navigates 4 tabs, shifts & undoes plan, toggles EN/HI, and picker is India-only', (tester) async {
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

    // Open redesigned location picker: confirm India-only (no London, Tokyo, San Francisco)
    await tester.tap(find.textContaining('Connaught Place').first);
    await tester.pumpAndSettle();
    expect(find.text('Select Location'), findsOneWidget);
    expect(find.text('Find air quality anywhere in India.'), findsOneWidget);
    expect(find.text('Use My Location'), findsOneWidget);
    expect(find.text('London'), findsNothing);
    expect(find.text('Tokyo'), findsNothing);
    expect(find.textContaining('San Francisco'), findsNothing);
  });

  test('Controller searches/resolves Places New, prevents stale location race, and persists Saved Locations', () async {
    final seenPaths = <String>[];
    final slowChennai = Completer<http.Response>();
    final mock = MockClient((req) async {
      seenPaths.add(req.url.path);
      if (req.url.path == '/v1/locations/search') {
        return http.Response(jsonEncode({
          'suggestions': [
            {'placeId': 'ChIJO1oG8p9dUjoRzDhAYBVQQ2Y', 'mainText': 'Velachery', 'secondaryText': 'Chennai, Tamil Nadu, India', 'fullText': 'Velachery, Chennai'},
          ],
        }), 200);
      }
      if (req.url.path == '/v1/locations/resolve') {
        return http.Response(jsonEncode({
          'id': 'ChIJO1oG8p9dUjoRzDhAYBVQQ2Y', 'placeId': 'ChIJO1oG8p9dUjoRzDhAYBVQQ2Y',
          'displayName': 'Velachery, Chennai', 'locality': 'Velachery', 'city': 'Chennai', 'district': 'Chennai', 'state': 'Tamil Nadu',
          'countryCode': 'IN', 'latitude': 12.9755, 'longitude': 80.2207, 'source': 'Google Places API (New)',
        }), 200);
      }
      if (req.url.path == '/v1/air') {
        final lat = req.url.queryParameters['lat'] ?? '';
        if (lat.startsWith('13.')) {
          return slowChennai.future;
        }
        return http.Response(jsonEncode({
          'aqi': lat.startsWith('12.97') ? 82 : 216,
          'pm25': lat.startsWith('12.97') ? 26.4 : 141.0,
          'source': 'Google Maps Air Quality API',
          'attribution': 'Powered by Google Air Quality API',
          'pollutants': [{'code': 'pm25', 'value': 26.4, 'unit': 'µg/m³'}],
          'hourly': [
            {'dateTime': '2026-11-28T12:00:00Z', 'aqi': 74, 'pm25': 23.0},
            {'dateTime': '2026-11-28T15:00:00Z', 'aqi': 90, 'pm25': 30.0},
          ],
        }), 200);
      }
      return http.Response(jsonEncode({
        'verdict': 'Moderate', 'directAnswer': 'AQI 82 at Velachery, Chennai.', 'suggestedAction': 'Safe outdoor window.',
        'scientificExplanation': 'Sea breeze.', 'evidenceSource': 'Google AQ', 'limitations': 'Model estimate.',
        'isFallback': false,
      }), 200);
    });

    final c = AirShiftController(apiBaseUrl: '/', client: mock, appCheckTokenProvider: () async => 'appcheck-tok');
    expect(c.savedLocations, isEmpty);
    final search = await c.searchIndianPlaces('Velachery', sessionToken: 'sess_12345678');
    expect(search.suggestions.single.mainText, 'Velachery');

    final res = await c.resolveAndSelectPlace('ChIJO1oG8p9dUjoRzDhAYBVQQ2Y', sessionToken: 'sess_12345678');
    expect(res.ok, isTrue);
    expect(c.activeLocation.displayName, 'Velachery, Chennai');
    expect(c.station.currentAqi, 82);
    expect(c.planner.slots.first.baselineAqi, 74);

    // Save Velachery & confirm deduplication + no fabricated AQI for unfetched cities
    c.toggleSaveLocation(c.activeLocation);
    expect(c.isLocationSaved(c.activeLocation), isTrue);
    final savedCount = c.savedLocations.length;
    c.toggleSaveLocation(c.activeLocation); // removes
    expect(c.savedLocations.length, savedCount - 1);
    c.toggleSaveLocation(c.activeLocation); // re-adds

    // Stale-response race test: start slow Chennai, quickly switch to Delhi, then complete Chennai late
    final chennai = c.quickIndianCities.firstWhere((l) => l.city == 'Chennai');
    final delhi = c.quickIndianCities.firstWhere((l) => l.city == 'New Delhi');
    final fChennai = c.selectSavedLocation(chennai);
    await c.selectSavedLocation(delhi);
    slowChennai.complete(http.Response(jsonEncode({'aqi': 55, 'pm25': 14.0, 'pollutants': [{'code': 'pm25', 'value': 14.0, 'unit': 'µg/m³'}]}), 200));
    await fChennai;
    expect(c.activeLocation.city, 'New Delhi');
    expect(c.station.currentAqi, 216);

    // Child preset AI call succeeds
    c.setMode(UserMode.child);
    expect(await c.sendAiQuestion('Best outdoor workout window', isPresetInquiry: true), isNull);
    expect(c.messages.last.structured?.isFallback, isFalse);
  });

  testWidgets('Ask AI refuses silent fallback on 502 with Retry and explicit Rule-Based Offline option', (tester) async {
    final mock = MockClient((req) async {
      if (req.url.path == '/v1/air') {
        return http.Response(jsonEncode({
          'aqi': 330, 'pm25': 240.0, 'source': 'Google Maps Air Quality API', 'attribution': 'Powered by Google Air Quality API',
          'pollutants': [{'code': 'pm25', 'value': 240.0, 'unit': 'µg/m³'}, {'code': 'no2', 'value': 42.0, 'unit': 'ppb'}],
          'hourly': [
            {'dateTime': '2026-11-27T12:00:00Z', 'aqi': 295, 'pm25': 210.0},
            {'dateTime': '2026-11-27T15:00:00Z', 'aqi': 330, 'pm25': 240.0},
          ],
        }), 200);
      }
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
    expect(find.textContaining('Offline Guidance'), findsNothing);
    await tester.tap(find.text('Best outdoor workout window'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to Get a Response'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    await tester.drag(find.text('AirShift Assistant'), const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use Quick Local Guidance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline Guidance'), findsOneWidget);
  });

  testWidgets('Compact toolbar stays bounded on desktop and fits 320..1440px without overflow', (tester) async {
    final c = AirShiftController();
    addTearDown(() => tester.view.reset());

    for (final w in const <double>[320, 375, 430, 768, 1024, 1440]) {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = Size(w, 844);
      await tester.pumpWidget(AirShiftApp(controller: c));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'Unexpected layout error at width $w');
      expect(find.byTooltip('Use my current location'), findsOneWidget);
      expect(find.byTooltip('Refresh air-quality data'), findsOneWidget);
      expect(find.text('AQI 168'), findsNothing);

      if (w >= 1024) {
        final selectorRect = tester.getRect(find.widgetWithText(OutlinedButton, 'Connaught Place, New Delhi'));
        expect(selectorRect.width, lessThanOrEqualTo(340));
        expect(selectorRect.width, greaterThanOrEqualTo(180));
        final gpsRect = tester.getRect(find.byTooltip('Use my current location'));
        final modeRect = tester.getRect(find.byType(ModeSwitcherPill));
        expect(gpsRect.left, lessThan(modeRect.left));
      }
    }

    // Verify 320px fits cleanly and mode switching + picker work.
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(320, 720);
    await tester.pumpWidget(AirShiftApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scientific').last);
    await tester.pumpAndSettle();
    expect(c.mode, UserMode.scientific);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Connaught Place, New Delhi'));
    await tester.pumpAndSettle();
    expect(find.text('Select Location'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // Unavailable telemetry shows honest unavailable notice without fake toolbar AQI.
    final liveOffline = AirShiftController(
      apiBaseUrl: '/',
      client: MockClient((_) async => http.Response('{"error":"down"}', 502)),
      appCheckTokenProvider: () async => 'tok',
    );
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(AirShiftApp(key: const ValueKey('offline'), controller: liveOffline));
    await tester.pump();
    expect(find.text('Updating air quality...'), findsAtLeastNWidgets(1));
    await liveOffline.refreshCurrentStation();
    await tester.pump();
    expect(find.text('AQI N/A'), findsNothing);
    expect(find.text('Air quality readings are unavailable for Connaught Place, New Delhi right now.'), findsOneWidget);
  });
}
