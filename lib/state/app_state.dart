import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/ai_guardrails.dart';
import '../core/demo_data.dart';
import '../core/models.dart';
import '../core/planner_engine.dart';
import '../core/science_engine.dart';
import '../services/airshift_firebase.dart';
import '../services/browser_location.dart';

class ChatMessage {
  const ChatMessage({
    required this.id, required this.isUser, required this.timestamp,
    this.text, this.structured, this.errorMessage, this.retryPrompt, this.retryIsPreset = false,
  });
  final String id;
  final bool isUser;
  final DateTime timestamp;
  final String? text;
  final AiStructuredResponse? structured;
  final String? errorMessage;
  final String? retryPrompt;
  final bool retryIsPreset;
}

class PlaceSuggestion {
  const PlaceSuggestion({
    required this.placeId,
    required this.mainText,
    required this.secondaryText,
    required this.fullText,
  });
  final String placeId, mainText, secondaryText, fullText;
}

class AirShiftController extends ChangeNotifier {
  AirShiftController({String? apiBaseUrl, http.Client? client, Future<String?> Function()? appCheckTokenProvider})
      : _apiBaseUrl = _normalizeBase(apiBaseUrl ?? const String.fromEnvironment('AIRSHIFT_API_URL')),
        _client = client ?? http.Client(),
        _appCheckTokenProvider = appCheckTokenProvider,
        _stations = DemoAirData.buildDemoStations(),
        _savedLocations = List<SavedLocation>.from(DemoAirData.defaultIndianShortcuts().take(3)),
        _planner = PlannerState(slots: DemoAirData.defaultRoutineSlots()) {
    final seed = _stations.first;
    _activeLocation = DemoAirData.defaultIndianShortcuts().first;
    _standard = seed.defaultStandard;
    _demoMode = !isBackendConfigured;
    _dataStatus = _demoMode ? DataStatus.demo : DataStatus.loading;
    _selectedStation = _demoMode ? seed : _unavailableForLocation(_activeLocation, _standard, isLoading: true);
    if (_demoMode) {
      _messages.add(ChatMessage(
        id: 'init_1', isUser: false, timestamp: DateTime.now(),
        structured: AiGuardrails.buildDeterministicFallback('Best outdoor workout window', _selectedStation, _standard),
      ));
    } else {
      _planner = PlannerEngine.neutralForLive(DemoAirData.defaultRoutineSlots());
    }
    if (isBackendConfigured && _appCheckTokenProvider == null) {
      _appCheckSub = AirShiftFirebase.onTokenChange.listen((tok) {
        if (tok != null && tok.isNotEmpty && !_demoMode && !_isLoading && _dataStatus == DataStatus.unavailable) {
          refreshCurrentStation();
        }
      });
    }
  }

  static String _normalizeBase(String raw) {
    final t = raw.trim();
    if (t == '/' || t == 'same-origin') return '/';
    return t.replaceAll(RegExp(r'/+$'), '');
  }

  static const Duration _cacheTtl = Duration(minutes: 15);
  static const int maxSavedLocations = 8;
  final String _apiBaseUrl;
  final String _debugAppCheckToken = const String.fromEnvironment('FIREBASE_APP_CHECK_DEBUG_TOKEN');
  final http.Client _client;
  final Future<String?> Function()? _appCheckTokenProvider;
  final List<LocationStation> _stations;
  final List<SavedLocation> _savedLocations;
  final Map<String, ({LocationStation station, DateTime fetchedAt})> _liveCache = {};
  late SavedLocation _activeLocation;
  late LocationStation _selectedStation;
  UserMode _mode = UserMode.everyday;
  late AqiStandard _standard;
  String _language = 'en';
  bool _calmNightMode = false, _isLoading = false, _aiBusy = false, _demoMode = false;
  late DataStatus _dataStatus;
  DateTime? _lastLiveFetchedAt;
  String? _errorMessage;
  PollutantType _selectedPollutant = PollutantType.pm25;
  PlannerState _planner;
  final List<ChatMessage> _messages = [];
  DateTime? _lastAiCallAt;
  StreamSubscription<String?>? _appCheckSub;
  int _locationRequestSeq = 0;

  List<LocationStation> get stations => _stations;
  List<SavedLocation> get savedLocations => List.unmodifiable(_savedLocations);
  List<SavedLocation> get quickIndianCities => DemoAirData.defaultIndianShortcuts();
  SavedLocation get activeLocation => _activeLocation;
  LocationStation get station => _selectedStation;
  UserMode get mode => _mode;
  AqiStandard get standard => _standard;
  String get language => _language;
  bool get calmNightMode => _calmNightMode;
  bool get isLoading => _isLoading;
  bool get aiBusy => _aiBusy;
  bool get isDemoMode => _demoMode;
  DataStatus get dataStatus => _dataStatus;
  DateTime? get lastLiveFetchedAt => _lastLiveFetchedAt;
  bool get hasStationTelemetry => _selectedStation.currentAqi >= 0 && _selectedStation.readings.isNotEmpty;
  String? get errorMessage => _errorMessage;
  PollutantType get selectedPollutant => _selectedPollutant;
  PlannerState get planner => _planner;
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  ({int aqi, DataStatus status, DateTime fetchedAt})? aqiPreviewForSaved(SavedLocation loc) {
    if (_demoMode) return null;
    final hit = _liveCache[_cacheKey(loc, _standard)];
    if (hit == null) return null;
    final stale = DateTime.now().difference(hit.fetchedAt) > _cacheTtl;
    return (aqi: hit.station.currentAqi, status: stale ? DataStatus.cached : DataStatus.live, fetchedAt: hit.fetchedAt);
  }

  int? aqiPreviewFor(LocationStation st) {
    if (_demoMode) return st.currentAqi;
    final hit = _liveCache['${st.latitude.toStringAsFixed(2)},${st.longitude.toStringAsFixed(2)}|${_standard.name}'];
    return hit?.station.currentAqi;
  }

  bool isLocationSaved(SavedLocation loc) => _savedLocations.any((s) =>
      s.id == loc.id ||
      (loc.placeId != null && s.placeId == loc.placeId) ||
      ((s.latitude - loc.latitude).abs() < 0.01 && (s.longitude - loc.longitude).abs() < 0.01));

  void toggleSaveLocation(SavedLocation loc) {
    final idx = _savedLocations.indexWhere((s) =>
        s.id == loc.id ||
        (loc.placeId != null && s.placeId == loc.placeId) ||
        ((s.latitude - loc.latitude).abs() < 0.01 && (s.longitude - loc.longitude).abs() < 0.01));
    if (idx >= 0) {
      _savedLocations.removeAt(idx);
    } else {
      final clean = SavedLocation(
        id: loc.placeId ?? loc.id, placeId: loc.placeId, displayName: loc.displayName, locality: loc.locality,
        city: loc.city, district: loc.district, state: loc.state, countryCode: loc.countryCode,
        latitude: loc.latitude, longitude: loc.longitude, source: loc.source, isGps: false,
      );
      if (_savedLocations.length >= maxSavedLocations) {
        final dropIdx = _savedLocations.indexWhere((s) => s.id != _activeLocation.id);
        _savedLocations.removeAt(dropIdx >= 0 ? dropIdx : 0);
      }
      _savedLocations.insert(0, clean);
    }
    _save('airshift_saved_locations_v1', _savedLocations.map((s) => s.toJson()).toList());
    notifyListeners();
  }

  void removeSavedLocation(String id) {
    _savedLocations.removeWhere((s) => s.id == id);
    _save('airshift_saved_locations_v1', _savedLocations.map((s) => s.toJson()).toList());
    notifyListeners();
  }

  String _cacheKey(SavedLocation loc, AqiStandard std) =>
      '${loc.latitude.toStringAsFixed(2)},${loc.longitude.toStringAsFixed(2)}|${std.name}';

  bool get isBackendConfigured {
    if (_apiBaseUrl.isEmpty) return false;
    if (_apiBaseUrl == '/') return true;
    final uri = Uri.tryParse(_apiBaseUrl);
    if (uri == null || !uri.hasAuthority) return false;
    return uri.scheme == 'https' || (uri.scheme == 'http' && (uri.host == 'localhost' || uri.host == '127.0.0.1'));
  }

  Uri _endpoint(String path, [Map<String, String>? queryParameters]) {
    if (_apiBaseUrl == '/') return Uri(path: path, queryParameters: queryParameters);
    return Uri.parse('$_apiBaseUrl$path').replace(queryParameters: queryParameters);
  }

  LocationStation _unavailableForLocation(SavedLocation loc, AqiStandard std, {bool isLoading = false}) => LocationStation(
        id: loc.id, name: loc.displayName, city: loc.city.isNotEmpty ? loc.city : loc.displayName,
        latitude: loc.latitude, longitude: loc.longitude, defaultStandard: std,
        stationName: isLoading ? 'Connecting to live feed...' : 'Telemetry Unavailable',
        analyzerType: 'Google Maps Air Quality API', temperatureC: 0, windLabel: 'Not provided by feed', humidityPct: 0,
        currentAqi: -1, dominantPollutant: PollutantType.pm25,
        summary: isLoading ? 'Fetching live station telemetry for ${loc.displayName}...' : 'Live telemetry is unavailable for ${loc.displayName}. Retry or choose another location.',
        readings: const [], hourly: const [], recommendations: const [],
        lastUpdated: DateTime.now(), provenance: DataProvenance.stale, isStale: !isLoading,
      );

  Future<String?> _resolveAppCheckToken() async {
    final provided = await (_appCheckTokenProvider != null ? _appCheckTokenProvider() : AirShiftFirebase.getAppCheckToken());
    if (provided != null && provided.isNotEmpty) return provided;
    return _debugAppCheckToken.isNotEmpty ? _debugAppCheckToken : null;
  }

  Future<void> loadLocalPreferences({bool refreshAfter = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      final rs = p.getString('airshift_settings_v1'), rr = p.getString('airshift_routine_v1');
      final rSaved = p.getString('airshift_saved_locations_v1'), rActive = p.getString('airshift_active_location_v1');
      if (rs != null) {
        final m = jsonDecode(rs) as Map<String, dynamic>;
        _mode = UserMode.values.byName((m['mode'] as String?) ?? 'everyday');
        _standard = AqiStandard.values.byName((m['standard'] as String?) ?? 'usEpa');
        _language = (m['language'] as String?) ?? 'en';
        _calmNightMode = (m['calmNightMode'] as bool?) ?? false;
      }
      if (rSaved != null) {
        final decoded = (jsonDecode(rSaved) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(SavedLocation.fromJson)
            .where((l) => l.countryCode.toUpperCase() == 'IN')
            .take(maxSavedLocations)
            .toList();
        if (decoded.isNotEmpty) {
          _savedLocations
            ..clear()
            ..addAll(decoded);
        }
      }
      if (rActive != null) {
        final restored = SavedLocation.fromJson(jsonDecode(rActive) as Map<String, dynamic>);
        if (restored.countryCode.toUpperCase() == 'IN') {
          _activeLocation = restored;
          if (!_demoMode) _selectedStation = _unavailableForLocation(_activeLocation, _standard, isLoading: refreshAfter);
        }
      }
      if (rr != null) {
        final list = (jsonDecode(rr) as List<dynamic>).map((e) => RoutineSlot.fromJson(e as Map<String, dynamic>)).toList();
        if (list.isNotEmpty) {
          final loaded = PlannerState(slots: list);
          _planner = _demoMode ? loaded : PlannerEngine.retargetForStation(loaded, _selectedStation);
        }
      }
      notifyListeners();
    } catch (_) {}
    if (refreshAfter && isBackendConfigured && !_demoMode) {
      await refreshCurrentStation();
    }
  }

  void setMode(UserMode next) { if (_mode != next) { _mode = next; _savePrefs(); notifyListeners(); } }
  void toggleLanguage() { _language = _language == 'en' ? 'hi' : 'en'; _savePrefs(); notifyListeners(); }
  void setCalmNightMode(bool v) { _calmNightMode = v; _savePrefs(); notifyListeners(); }
  void selectPollutant(PollutantType p) { _selectedPollutant = p; notifyListeners(); }

  Future<void> setDemoMode(bool enabled) async {
    if (_demoMode == enabled) return;
    _demoMode = enabled;
    _errorMessage = null;
    if (enabled) {
      final demo = _stations.firstWhere((s) => s.city.toLowerCase() == _activeLocation.city.toLowerCase(), orElse: () => _stations.first);
      _activeLocation = SavedLocation(id: demo.id, displayName: demo.name, city: demo.city, state: '', latitude: demo.latitude, longitude: demo.longitude, source: 'demo');
      _selectedStation = demo;
      _standard = demo.defaultStandard;
      _dataStatus = DataStatus.demo;
      _isLoading = false;
      _planner = PlannerEngine.retargetForStation(PlannerState(slots: DemoAirData.defaultRoutineSlots()), demo);
      if (_messages.isEmpty) {
        _messages.add(ChatMessage(
          id: 'init_1', isUser: false, timestamp: DateTime.now(),
          structured: AiGuardrails.buildDeterministicFallback('Best outdoor workout window', demo, _standard, mode: _mode),
        ));
      } else {
        _refreshWelcomeCard();
      }
      notifyListeners();
    } else if (isBackendConfigured) {
      _messages.removeWhere((m) => m.id == 'init_1');
      _planner = PlannerEngine.neutralForLive(DemoAirData.defaultRoutineSlots());
      await refreshCurrentStation();
    }
  }

  Future<void> setStandard(AqiStandard next) async {
    if (_standard == next) return;
    _standard = next;
    if (_demoMode) {
      final base = _selectedStation.tryReadingFor(PollutantType.pm25);
      if (base != null) {
        final aqi = computePm25Aqi(base.concentration, next) ?? _selectedStation.currentAqi;
        final readings = _selectedStation.readings.map((r) => r.pollutant != PollutantType.pm25 ? r : PollutantReading(
          pollutant: r.pollutant, concentration: r.concentration, unit: r.unit, averagingPeriod: r.averagingPeriod, aqiIndex: aqi, aqiScale: next,
          provenance: r.provenance, sourceName: r.sourceName, analyzerType: r.analyzerType, observationTime: r.observationTime, forecastValidTime: r.forecastValidTime, guidelines: r.guidelines, limitations: r.limitations,
        )).toList();
        _selectedStation = LocationStation(
          id: _selectedStation.id, name: _selectedStation.name, city: _selectedStation.city, latitude: _selectedStation.latitude, longitude: _selectedStation.longitude, defaultStandard: next,
          stationName: _selectedStation.stationName, analyzerType: _selectedStation.analyzerType, temperatureC: _selectedStation.temperatureC, windLabel: _selectedStation.windLabel, humidityPct: _selectedStation.humidityPct,
          currentAqi: aqi, dominantPollutant: _selectedStation.dominantPollutant, summary: _selectedStation.summary, readings: readings, hourly: _selectedStation.hourly, recommendations: _selectedStation.recommendations,
          lastUpdated: _selectedStation.lastUpdated, provenance: _selectedStation.provenance, isStale: _selectedStation.isStale,
        );
      }
      _savePrefs(); notifyListeners();
      return;
    }
    _savePrefs();
    await refreshCurrentStation();
  }

  Future<void> selectSavedLocation(SavedLocation loc, {bool persistActive = true}) async {
    final seq = ++_locationRequestSeq;
    _activeLocation = loc;
    if (!loc.isGps && persistActive) {
      _save('airshift_active_location_v1', loc.toJson());
    }
    if (_demoMode) {
      final match = _stations.firstWhere((s) => s.city.toLowerCase() == loc.city.toLowerCase(), orElse: () => _stations.first);
      _selectedStation = match;
      _standard = match.defaultStandard;
      _dataStatus = DataStatus.demo;
      _errorMessage = null;
      _planner = PlannerEngine.retargetForStation(_planner, match);
      _refreshWelcomeCard();
      notifyListeners();
      return;
    }
    _selectedStation = _unavailableForLocation(loc, _standard, isLoading: true);
    _dataStatus = DataStatus.loading;
    _errorMessage = null;
    notifyListeners();
    await refreshCurrentStation(expectedSeq: seq);
  }

  Future<void> selectLocation(LocationStation next) => selectSavedLocation(
        SavedLocation(id: next.id, displayName: next.name, city: next.city, state: '', latitude: next.latitude, longitude: next.longitude),
      );

  Future<void> selectCustomLocation({
    required String name,
    required String city,
    required double latitude,
    required double longitude,
    AqiStandard? preferredStandard,
  }) async {
    if (preferredStandard != null && preferredStandard != _standard) _standard = preferredStandard;
    await selectSavedLocation(SavedLocation(
      id: 'custom_${latitude.toStringAsFixed(2)}_${longitude.toStringAsFixed(2)}',
      displayName: name, city: city, state: '', latitude: latitude, longitude: longitude, source: 'search',
    ));
  }

  Future<({List<PlaceSuggestion> suggestions, String? error})> searchIndianPlaces(String query, {String? sessionToken}) async {
    final q = query.trim();
    if (q.length < 2) return (suggestions: const <PlaceSuggestion>[], error: null);
    if (!isBackendConfigured) {
      final low = q.toLowerCase();
      final matches = DemoAirData.defaultIndianShortcuts()
          .where((s) => s.displayName.toLowerCase().contains(low) || s.city.toLowerCase().contains(low) || s.state.toLowerCase().contains(low))
          .map((s) => PlaceSuggestion(placeId: s.id, mainText: s.displayName, secondaryText: '${s.state}, India', fullText: s.displayName))
          .toList();
      return (suggestions: matches, error: matches.isEmpty ? 'Connect live backend to search all Indian cities & PIN codes.' : null);
    }
    try {
      var token = await _resolveAppCheckToken();
      if ((token == null || token.isEmpty) && _appCheckTokenProvider == null && kIsWeb) {
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        token = await _resolveAppCheckToken();
      }
      final params = <String, String>{'q': q, if (sessionToken != null && sessionToken.isNotEmpty) 'sessionToken': sessionToken};
      final resp = await _client.get(_endpoint('/v1/locations/search', params), headers: {if (token != null) 'X-Firebase-AppCheck': token}).timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) {
        return (suggestions: const <PlaceSuggestion>[], error: 'Location search failed (HTTP ${resp.statusCode}).');
      }
      final raw = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = (raw['suggestions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .where((m) => m['placeId'] is String && (m['mainText'] is String || m['fullText'] is String))
          .map((m) => PlaceSuggestion(
                placeId: m['placeId'] as String,
                mainText: (m['mainText'] as String?) ?? (m['fullText'] as String?) ?? '',
                secondaryText: (m['secondaryText'] as String?) ?? '',
                fullText: (m['fullText'] as String?) ?? '',
              ))
          .toList();
      return (suggestions: list, error: null);
    } catch (_) {
      return (suggestions: const <PlaceSuggestion>[], error: 'Location search timed out or offline.');
    }
  }

  Future<({bool ok, String? error})> resolveAndSelectPlace(String placeId, {String? sessionToken}) async {
    final shortcut = DemoAirData.defaultIndianShortcuts().where((s) => s.id == placeId).firstOrNull;
    if (shortcut != null) {
      await selectSavedLocation(shortcut);
      return (ok: true, error: null);
    }
    if (!isBackendConfigured) return (ok: false, error: 'Live backend is not configured.');
    final seq = ++_locationRequestSeq;
    try {
      final token = await _resolveAppCheckToken();
      final params = <String, String>{'placeId': placeId, if (sessionToken != null && sessionToken.isNotEmpty) 'sessionToken': sessionToken};
      final resp = await _client.get(_endpoint('/v1/locations/resolve', params), headers: {if (token != null) 'X-Firebase-AppCheck': token}).timeout(const Duration(seconds: 8));
      if (seq != _locationRequestSeq) return (ok: false, error: null);
      if (resp.statusCode != 200) {
        String err = 'Could not resolve selected location (HTTP ${resp.statusCode}).';
        try {
          final j = jsonDecode(resp.body);
          if (j is Map<String, dynamic> && j['error'] is String) err = j['error'] as String;
        } catch (_) {}
        return (ok: false, error: err);
      }
      final j = jsonDecode(resp.body) as Map<String, dynamic>;
      final loc = SavedLocation(
        id: (j['id'] as String?) ?? placeId,
        placeId: j['placeId'] as String?,
        displayName: (j['displayName'] as String?) ?? (j['city'] as String?) ?? 'India Location',
        locality: (j['locality'] as String?) ?? '',
        city: (j['city'] as String?) ?? '',
        district: (j['district'] as String?) ?? '',
        state: (j['state'] as String?) ?? '',
        countryCode: (j['countryCode'] as String?) ?? 'IN',
        latitude: (j['latitude'] as num).toDouble(),
        longitude: (j['longitude'] as num).toDouble(),
        source: (j['source'] as String?) ?? 'Google Places API (New)',
      );
      await selectSavedLocation(loc);
      return (ok: true, error: null);
    } catch (_) {
      return (ok: false, error: 'Location resolution timed out.');
    }
  }

  Future<({bool ok, String? error})> detectGpsLocation() async {
    final gps = await getCurrentBrowserPosition();
    if (gps.outcome == GpsOutcome.denied) {
      return (ok: false, error: 'Location permission was denied. Enable browser location permission or search manually.');
    }
    if (gps.outcome == GpsOutcome.timeout) {
      return (ok: false, error: 'GPS detection timed out. Retry or search your city manually.');
    }
    if (gps.outcome != GpsOutcome.success || gps.latitude == null || gps.longitude == null) {
      return (ok: false, error: 'GPS is unavailable on this device. Search your Indian city or PIN code.');
    }
    final lat = gps.latitude!, lng = gps.longitude!;
    if (!isBackendConfigured) {
      return (ok: false, error: 'Reverse geocoding requires the live cloud backend.');
    }
    final seq = ++_locationRequestSeq;
    try {
      var token = await _resolveAppCheckToken();
      if ((token == null || token.isEmpty) && _appCheckTokenProvider == null && kIsWeb) {
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        token = await _resolveAppCheckToken();
      }
      final resp = await _client.get(
        _endpoint('/v1/locations/reverse', {'lat': lat.toStringAsFixed(5), 'lng': lng.toStringAsFixed(5)}),
        headers: {if (token != null) 'X-Firebase-AppCheck': token},
      ).timeout(const Duration(seconds: 8));
      if (seq != _locationRequestSeq) return (ok: false, error: null);
      if (resp.statusCode != 200) {
        String msg = 'Could not resolve GPS coordinates (HTTP ${resp.statusCode}).';
        try {
          final j = jsonDecode(resp.body);
          if (j is Map<String, dynamic> && j['error'] is String) msg = j['error'] as String;
        } catch (_) {}
        return (ok: false, error: msg);
      }
      final j = jsonDecode(resp.body) as Map<String, dynamic>;
      final loc = SavedLocation(
        id: (j['id'] as String?) ?? 'gps_${lat.toStringAsFixed(3)}_${lng.toStringAsFixed(3)}',
        placeId: j['placeId'] as String?,
        displayName: (j['displayName'] as String?) ?? (j['city'] as String?) ?? 'Detected India Location',
        locality: (j['locality'] as String?) ?? '',
        city: (j['city'] as String?) ?? '',
        district: (j['district'] as String?) ?? '',
        state: (j['state'] as String?) ?? '',
        countryCode: (j['countryCode'] as String?) ?? 'IN',
        latitude: (j['latitude'] as num).toDouble(),
        longitude: (j['longitude'] as num).toDouble(),
        source: (j['source'] as String?) ?? 'Google Geocoding API',
        isGps: true,
      );
      await selectSavedLocation(loc, persistActive: false);
      return (ok: true, error: null);
    } catch (_) {
      return (ok: false, error: 'Reverse geocoding timed out. Retry or search manually.');
    }
  }

  Future<bool> useCurrentGpsLocation() async => (await detectGpsLocation()).ok;

  Future<void> refreshCurrentStation({int? expectedSeq}) async {
    if (_demoMode || !isBackendConfigured) {
      _isLoading = false;
      _dataStatus = DataStatus.demo;
      notifyListeners();
      return;
    }
    final seq = expectedSeq ?? ++_locationRequestSeq;
    final targetLoc = _activeLocation;
    final cacheKey = _cacheKey(targetLoc, _standard);
    _isLoading = true;
    _errorMessage = null;
    if (!hasStationTelemetry) _dataStatus = DataStatus.loading;
    notifyListeners();

    String failureReason = 'Could not reach live air-quality backend.';
    try {
      final uri = _endpoint('/v1/air', {
        'lat': targetLoc.latitude.toStringAsFixed(4),
        'lng': targetLoc.longitude.toStringAsFixed(4),
        'standard': _standard == AqiStandard.usEpa ? 'US_EPA' : 'INDIAN_NAQI',
      });
      var token = await _resolveAppCheckToken();
      if ((token == null || token.isEmpty) && _appCheckTokenProvider == null && kIsWeb) {
        await Future<void>.delayed(const Duration(milliseconds: 1800));
        token = await _resolveAppCheckToken();
      }
      final resp = await _client.get(uri, headers: {if (token != null) 'X-Firebase-AppCheck': token}).timeout(const Duration(seconds: 9));
      if (seq != _locationRequestSeq) return;
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        failureReason = 'Backend rejected App Check or IAM credentials (HTTP ${resp.statusCode}).';
      } else if (resp.statusCode != 200) {
        failureReason = 'Air-quality service returned HTTP ${resp.statusCode}.';
      } else {
        final parsed = _parseBackend(jsonDecode(resp.body) as Map<String, dynamic>, targetLoc);
        if (parsed != null) {
          final now = DateTime.now();
          _selectedStation = parsed;
          _lastLiveFetchedAt = now;
          _liveCache[cacheKey] = (station: parsed, fetchedAt: now);
          _dataStatus = DataStatus.live;
          _isLoading = false;
          _planner = PlannerEngine.retargetForStation(_planner, parsed);
          _refreshWelcomeCard();
          notifyListeners();
          return;
        }
        failureReason = 'Received incomplete payload from live backend.';
      }
    } catch (_) {
      if (seq != _locationRequestSeq) return;
      failureReason = 'Could not reach live backend (network or timeout).';
    }

    if (seq != _locationRequestSeq) return;
    final cached = _liveCache[cacheKey];
    if (cached != null && DateTime.now().difference(cached.fetchedAt) <= _cacheTtl) {
      final s = cached.station;
      _selectedStation = LocationStation(
        id: s.id, name: s.name, city: s.city, latitude: s.latitude, longitude: s.longitude, defaultStandard: s.defaultStandard,
        stationName: s.stationName, analyzerType: s.analyzerType, temperatureC: s.temperatureC, windLabel: s.windLabel, humidityPct: s.humidityPct,
        currentAqi: s.currentAqi, dominantPollutant: s.dominantPollutant, summary: s.summary, readings: s.readings, hourly: s.hourly,
        recommendations: s.recommendations, lastUpdated: s.lastUpdated, provenance: DataProvenance.stale, isStale: true,
      );
      _lastLiveFetchedAt = cached.fetchedAt;
      _dataStatus = DataStatus.cached;
      _errorMessage = '$failureReason Showing cached reading from ${DateTime.now().difference(cached.fetchedAt).inMinutes}m ago.';
    } else {
      _selectedStation = _unavailableForLocation(targetLoc, _standard, isLoading: false);
      _dataStatus = DataStatus.unavailable;
      _errorMessage = '$failureReason Live telemetry is unavailable for ${targetLoc.displayName}.';
    }
    _isLoading = false;
    notifyListeners();
  }

  void applyRoutineDecision(String id, RoutineDecision d) { _planner = PlannerEngine.applyDecision(_planner, id, d); _save('airshift_routine_v1', _planner.slots.map((s) => s.toJson()).toList()); notifyListeners(); }
  void updateRoutineSlot(RoutineSlot edited) { _planner = PlannerEngine.updateSlot(_planner, edited, _selectedStation.hourly); _save('airshift_routine_v1', _planner.slots.map((s) => s.toJson()).toList()); notifyListeners(); }
  void undoRoutineChange() { _planner = PlannerEngine.undo(_planner); _save('airshift_routine_v1', _planner.slots.map((s) => s.toJson()).toList()); notifyListeners(); }

  Future<String?> sendAiQuestion(String rawInput, {bool isPresetInquiry = false}) async {
    final v = AiGuardrails.validateUserPrompt(rawInput, mode: _mode, isPresetInquiry: isPresetInquiry);
    if (!v.isValid) return v.error;
    final now = DateTime.now();
    if (_lastAiCallAt != null && now.difference(_lastAiCallAt!).inSeconds < 3) return 'Please wait a moment before sending again.';
    _lastAiCallAt = now;
    final prompt = v.sanitizedPrompt!;
    _messages.add(ChatMessage(id: 'u_${now.microsecondsSinceEpoch}', isUser: true, timestamp: now, text: prompt));
    await _dispatchAiRequest(prompt, isPresetInquiry: isPresetInquiry);
    return null;
  }

  Future<void> retryAiMessage(String messageId) async {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final failed = _messages[idx];
    final prompt = failed.retryPrompt;
    if (prompt == null || _aiBusy) return;
    _messages.removeAt(idx);
    await _dispatchAiRequest(prompt, isPresetInquiry: failed.retryIsPreset);
  }

  void useOfflineGuidanceForMessage(String messageId) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final failed = _messages[idx];
    final prompt = failed.retryPrompt ?? 'Best outdoor workout window';
    _messages[idx] = ChatMessage(
      id: 'a_${DateTime.now().microsecondsSinceEpoch}', isUser: false, timestamp: DateTime.now(),
      structured: AiGuardrails.buildDeterministicFallback(prompt, _selectedStation, _standard, mode: _mode),
    );
    notifyListeners();
  }

  Future<void> _dispatchAiRequest(String prompt, {required bool isPresetInquiry}) async {
    if (_demoMode || !isBackendConfigured) {
      _messages.add(ChatMessage(
        id: 'a_${DateTime.now().microsecondsSinceEpoch}', isUser: false, timestamp: DateTime.now(),
        structured: AiGuardrails.buildDeterministicFallback(prompt, _selectedStation, _standard, mode: _mode),
      ));
      notifyListeners();
      return;
    }
    if (!hasStationTelemetry) {
      _messages.add(ChatMessage(
        id: 'e_${DateTime.now().microsecondsSinceEpoch}', isUser: false, timestamp: DateTime.now(),
        errorMessage: 'Live station telemetry is unavailable for ${_activeLocation.displayName}. Retry fetching station data before asking Gemini.',
        retryPrompt: prompt, retryIsPreset: isPresetInquiry,
      ));
      notifyListeners();
      return;
    }
    _aiBusy = true;
    notifyListeners();
    final res = await _fetchAi(prompt, isPresetInquiry: isPresetInquiry);
    if (res.response != null && !res.response!.isFallback) {
      _messages.add(ChatMessage(id: 'a_${DateTime.now().microsecondsSinceEpoch}', isUser: false, timestamp: DateTime.now(), structured: res.response));
    } else {
      _messages.add(ChatMessage(
        id: 'e_${DateTime.now().microsecondsSinceEpoch}', isUser: false, timestamp: DateTime.now(),
        errorMessage: res.error ?? 'Live Gemini service did not return a valid response.',
        retryPrompt: prompt, retryIsPreset: isPresetInquiry,
      ));
    }
    _aiBusy = false;
    notifyListeners();
  }

  Future<({AiStructuredResponse? response, String? error})> _fetchAi(String prompt, {bool isPresetInquiry = false}) async {
    try {
      final dom = _selectedStation.tryReadingFor(_selectedStation.dominantPollutant);
      if (dom == null) return (response: null, error: 'Missing active pollutant context.');
      var token = await _resolveAppCheckToken();
      if ((token == null || token.isEmpty) && _appCheckTokenProvider == null && kIsWeb) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        token = await _resolveAppCheckToken();
      }
      final headers = {'Content-Type': 'application/json', if (token != null) 'X-Firebase-AppCheck': token};
      final bestH = _selectedStation.hourly.isEmpty ? null : _selectedStation.hourly.reduce((a, b) => a.aqi <= b.aqi ? a : b);
      final hourlySummary = bestH != null ? 'Safest window ${bestH.timeLabel} (AQI ${bestH.aqi})' : '';
      final cityLabel = [_activeLocation.displayName, _activeLocation.state].where((s) => s.isNotEmpty).join(', ');
      final resp = await _client.post(_endpoint('/v1/ask'), headers: headers, body: jsonEncode({
        'prompt': prompt, 'mode': _mode.name, 'standard': _standard.name, 'language': _language, 'isPreset': isPresetInquiry,
        'context': {'city': cityLabel, 'aqi': _selectedStation.currentAqi, 'dominantPollutant': dom.symbol, 'concentration': dom.concentration, 'unit': dom.unit, 'provenance': dom.provenance.name, 'hourlySummary': hourlySummary},
      })).timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) {
        String msg = 'Gemini backend returned HTTP ${resp.statusCode}.';
        try {
          final errJson = jsonDecode(resp.body);
          if (errJson is Map<String, dynamic> && errJson['error'] is String) msg = errJson['error'] as String;
        } catch (_) {}
        return (response: null, error: msg);
      }
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final parsed = AiGuardrails.parseAndValidateResponse(decoded, _selectedStation);
      if (parsed == null) return (response: null, error: 'Gemini response failed structured validation.');
      if (parsed.isFallback) return (response: null, error: 'Backend returned offline fallback instead of live Gemini output.');
      return (response: parsed, error: null);
    } catch (_) {
      return (response: null, error: 'Could not reach Gemini backend (network or timeout).');
    }
  }

  LocationStation? _parseBackend(Map<String, dynamic> j, SavedLocation loc) {
    final aqi = j['aqi'], pm25 = j['pm25'];
    if (aqi is! int || aqi < 0 || aqi > 500 || pm25 is! num || pm25 < 0) return null;
    final now = DateTime.now();
    final fetchedAt = (j['fetchedAt'] is String ? DateTime.tryParse(j['fetchedAt'] as String)?.toLocal() : null) ?? now;
    final provMap = {for (final p in (j['pollutants'] as List<dynamic>? ?? const [])) if (p is Map<String, dynamic> && p['code'] is String && p['value'] is num && p['unit'] is String) (p['code'] as String).toLowerCase(): ((p['value'] as num).toDouble(), p['unit'] as String)};
    final note = (j['uncertaintyNote'] as String?) ?? 'Live normalized values; verify averaging period.';
    final updated = _stations.first.readings.map((r) {
      final hit = provMap[r.pollutant.name];
      if (r.pollutant != PollutantType.pm25 && hit == null) return null;
      final isPm25 = r.pollutant == PollutantType.pm25;
      return PollutantReading(
        pollutant: r.pollutant, concentration: hit?.$1 ?? pm25.toDouble(), unit: hit?.$2 ?? r.unit, averagingPeriod: '1-hour modeled/observed',
        aqiIndex: isPm25 ? aqi : 0, hasSubIndex: isPm25, aqiScale: _standard, provenance: DataProvenance.modeled,
        sourceName: (j['source'] as String?) ?? 'Google Air Quality API', analyzerType: 'Cloud Run Normalized Feed',
        observationTime: fetchedAt, forecastValidTime: fetchedAt.add(const Duration(hours: 1)), guidelines: r.guidelines, limitations: note,
      );
    }).whereType<PollutantReading>().toList();
    if (updated.isEmpty) return null;

    final rawHourly = (j['hourly'] as List<dynamic>? ?? const []);
    final parsedHourly = rawHourly.map((item) {
      if (item is! Map<String, dynamic>) return null;
      final hAqi = item['aqi'], hPm25 = item['pm25'];
      if (hAqi is! int || hPm25 is! num) return null;
      final dt = item['dateTime'] is String ? DateTime.tryParse(item['dateTime'] as String)?.toLocal() : null;
      final hr = dt?.hour ?? (item['hour'] as int? ?? 12);
      final lbl = dt != null ? '${(hr % 12 == 0 ? 12 : hr % 12).toString().padLeft(2, '0')} ${hr >= 12 ? 'PM' : 'AM'}' : ((item['timeLabel'] as String?) ?? '${hr}h');
      return HourlyForecast(timeLabel: lbl, hour: hr, aqi: hAqi, pm25: hPm25.toDouble(), tag: classifyAqi(hAqi, _standard).label);
    }).whereType<HourlyForecast>().toList();

    final minIdx = parsedHourly.isEmpty ? -1 : parsedHourly.indexWhere((h) => h.aqi == parsedHourly.map((e) => e.aqi).reduce((a, b) => a < b ? a : b));
    final hourlyWithWindow = [
      for (var i = 0; i < parsedHourly.length; i++)
        HourlyForecast(timeLabel: parsedHourly[i].timeLabel, hour: parsedHourly[i].hour, aqi: parsedHourly[i].aqi, pm25: parsedHourly[i].pm25, tag: parsedHourly[i].tag, isOptimalWindow: i == minIdx),
    ];

    final domCode = (j['dominantPollutant'] as String? ?? 'pm25').toLowerCase();
    final dom = PollutantType.values.firstWhere((p) => p.name == domCode, orElse: () => PollutantType.pm25);
    final domReading = updated.firstWhere((r) => r.pollutant == dom, orElse: () => updated.first);
    final areaLabel = loc.city.isNotEmpty ? loc.city : loc.displayName;

    return LocationStation(
      id: loc.id, name: loc.displayName, city: areaLabel, latitude: loc.latitude, longitude: loc.longitude, defaultStandard: _standard,
      stationName: (j['attribution'] as String?) ?? (j['source'] as String?) ?? 'Google Air Quality API', analyzerType: 'Normalized Cloud Telemetry',
      temperatureC: 0, windLabel: 'Not provided by feed', humidityPct: 0, currentAqi: aqi, dominantPollutant: dom,
      summary: classifyAqi(aqi, _standard).guidance, readings: updated, hourly: hourlyWithWindow,
      recommendations: _buildLiveRecommendations(aqi, _standard, domReading.symbol, hourlyWithWindow, areaLabel),
      lastUpdated: fetchedAt, provenance: DataProvenance.modeled,
    );
  }

  List<RecommendationItem> _buildLiveRecommendations(int aqi, AqiStandard std, String domSymbol, List<HourlyForecast> hourly, String city) {
    final best = hourly.isEmpty ? null : hourly.reduce((a, b) => a.aqi <= b.aqi ? a : b);
    final cat = classifyAqi(aqi, std);
    return [
      RecommendationItem(
        id: 'rec_window', iconKey: 'run',
        title: best == null
            ? (aqi > 100 ? 'Keep vigorous activity indoors today' : 'Outdoor activity acceptable at $city')
            : (best.aqi > 150 ? 'Least elevated hour: ${best.timeLabel} (AQI ${best.aqi}) — prefer indoor' : 'Safest outdoor window: ${best.timeLabel} (AQI ${best.aqi})'),
        subtitle: best == null ? 'Hourly dispersion forecast unavailable; guided by current AQI $aqi (${cat.label}).' : 'Derived from Google Air Quality hourly forecast for $city.',
        evidenceTitle: 'Outdoor Exposure Timing ($city)',
        evidenceDetail: best == null ? cat.guidance : 'Lowest forecast AQI in the next horizon is ${best.aqi} (${best.tag}) around ${best.timeLabel}.',
        methodology: 'Uses live normalized AQI ($aqi) and upstream hourly forecast without inventing unverified percentage reductions.',
      ),
      RecommendationItem(
        id: 'rec_transit', iconKey: 'metro',
        title: aqi > 100 ? 'Prefer enclosed or filtered transit in $city' : 'Low roadside exposure risk along $city routes',
        subtitle: '$domSymbol leads current index; enclosed cabins reduce roadside particulate inhalation.',
        evidenceTitle: 'Roadside Micro-Environment Guidance',
        evidenceDetail: 'Open arterial lanes typically carry higher $domSymbol peaks than enclosed rail or recirculated cabin transit.',
        methodology: 'Qualitative exposure guidance matched to active station readings.',
      ),
      RecommendationItem(
        id: 'rec_indoor', iconKey: 'hepa',
        title: aqi > 100 ? 'Keep windows closed & run HEPA filtration' : 'Brief natural ventilation is safe in $city',
        subtitle: aqi > 100 ? 'Recirculate indoor air while AQI stays at $aqi (${cat.label}).' : 'Current $aqi (${cat.label}) allows short cross-ventilation.',
        evidenceTitle: 'Indoor Air Management',
        evidenceDetail: cat.guidance,
        methodology: 'Threshold rule anchored at AQI 100 on the selected standard without inventing indoor sensor values.',
      ),
    ];
  }

  void _refreshWelcomeCard() {
    if (_messages.length == 1 && _messages.first.id == 'init_1') {
      _messages[0] = ChatMessage(
        id: 'init_1', isUser: false, timestamp: DateTime.now(),
        structured: AiGuardrails.buildDeterministicFallback('Best outdoor workout window', _selectedStation, _standard, mode: _mode),
      );
    }
  }

  void _savePrefs() => _save('airshift_settings_v1', {'mode': _mode.name, 'standard': _standard.name, 'language': _language, 'calmNightMode': _calmNightMode});
  Future<void> _save(String key, Object value) async { try { (await SharedPreferences.getInstance()).setString(key, jsonEncode(value)); } catch (_) {} }
  @override
  void dispose() { _appCheckSub?.cancel(); _client.close(); super.dispose(); }
}
