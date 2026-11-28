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

class AirShiftController extends ChangeNotifier {
  AirShiftController({String? apiBaseUrl, http.Client? client, Future<String?> Function()? appCheckTokenProvider})
      : _apiBaseUrl = _normalizeBase(apiBaseUrl ?? const String.fromEnvironment('AIRSHIFT_API_URL')),
        _client = client ?? http.Client(),
        _appCheckTokenProvider = appCheckTokenProvider,
        _stations = DemoAirData.buildDemoStations(),
        _planner = PlannerState(slots: DemoAirData.defaultRoutineSlots()) {
    final seed = _stations.first;
    _standard = seed.defaultStandard;
    _demoMode = !isBackendConfigured;
    _dataStatus = _demoMode ? DataStatus.demo : DataStatus.loading;
    _selectedStation = _demoMode ? seed : _unavailablePlaceholder(seed, _standard, isLoading: true);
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

  StreamSubscription<String?>? _appCheckSub;

  static String _normalizeBase(String raw) {
    final t = raw.trim();
    if (t == '/' || t == 'same-origin') return '/';
    return t.replaceAll(RegExp(r'/+$'), '');
  }

  static const Duration _cacheTtl = Duration(minutes: 15);
  final String _apiBaseUrl;
  final String _debugAppCheckToken = const String.fromEnvironment('FIREBASE_APP_CHECK_DEBUG_TOKEN');
  final http.Client _client;
  final Future<String?> Function()? _appCheckTokenProvider;
  final List<LocationStation> _stations;
  final Map<String, ({LocationStation station, DateTime fetchedAt})> _liveCache = {};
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

  List<LocationStation> get stations => _stations;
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

  int? aqiPreviewFor(LocationStation st) {
    if (_demoMode) return st.currentAqi;
    final hit = _liveCache['${st.id}|${_standard.name}'] ?? _liveCache['${st.id}|${st.defaultStandard.name}'];
    return hit?.station.currentAqi;
  }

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

  LocationStation _unavailablePlaceholder(LocationStation template, AqiStandard std, {bool isLoading = false}) => LocationStation(
        id: template.id, name: template.name, city: template.city, latitude: template.latitude, longitude: template.longitude,
        defaultStandard: std, stationName: isLoading ? 'Connecting to live feed...' : 'Telemetry Unavailable',
        analyzerType: 'Google Maps Air Quality API', temperatureC: 0, windLabel: '--', humidityPct: 0,
        currentAqi: -1, dominantPollutant: PollutantType.pm25,
        summary: isLoading ? 'Fetching live station telemetry...' : 'Live telemetry could not be loaded. Retry or enable Demo Mode in Settings.',
        readings: const [], hourly: const [], recommendations: const [],
        lastUpdated: DateTime.now(), provenance: DataProvenance.stale, isStale: !isLoading,
      );

  Future<String?> _resolveAppCheckToken() async {
    final provided = await (_appCheckTokenProvider != null ? _appCheckTokenProvider() : AirShiftFirebase.getAppCheckToken());
    if (provided != null && provided.isNotEmpty) return provided;
    return _debugAppCheckToken.isNotEmpty ? _debugAppCheckToken : null;
  }

  Future<void> loadLocalPreferences() async {
    try {
      final p = await SharedPreferences.getInstance(), rs = p.getString('airshift_settings_v1'), rr = p.getString('airshift_routine_v1');
      if (rs != null) {
        final m = jsonDecode(rs) as Map<String, dynamic>;
        _mode = UserMode.values.byName((m['mode'] as String?) ?? 'everyday');
        _standard = AqiStandard.values.byName((m['standard'] as String?) ?? 'usEpa');
        _language = (m['language'] as String?) ?? 'en';
        _calmNightMode = (m['calmNightMode'] as bool?) ?? false;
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
      final demo = _stations.firstWhere((s) => s.id == _selectedStation.id, orElse: () => _stations.first);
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

  Future<void> selectLocation(LocationStation next) async {
    _selectedStation = _demoMode ? next : _unavailablePlaceholder(next, next.defaultStandard, isLoading: true);
    _standard = next.defaultStandard;
    if (_demoMode) {
      _dataStatus = DataStatus.demo;
      _errorMessage = null;
      _planner = PlannerEngine.retargetForStation(_planner, next);
      _refreshWelcomeCard();
      notifyListeners();
      return;
    }
    await refreshCurrentStation();
  }

  Future<void> selectCustomLocation({
    required String name,
    required String city,
    required double latitude,
    required double longitude,
    AqiStandard? preferredStandard,
  }) async {
    final std = preferredStandard ?? _standard;
    final id = 'custom_${latitude.toStringAsFixed(2)}_${longitude.toStringAsFixed(2)}';
    final existingIdx = _stations.indexWhere((s) => s.id == id || s.city.toLowerCase() == city.toLowerCase());
    final template = existingIdx >= 0
        ? _stations[existingIdx]
        : LocationStation(
            id: id, name: name, city: city, latitude: latitude, longitude: longitude,
            defaultStandard: std, stationName: city, analyzerType: 'Normalized Cloud Telemetry',
            temperatureC: 24, windLabel: 'Upstream not provided', humidityPct: 50,
            currentAqi: 50, dominantPollutant: PollutantType.pm25,
            summary: 'Location selected; fetching live air quality.',
            readings: _stations.first.readings, hourly: const [], recommendations: _stations.first.recommendations,
            lastUpdated: DateTime.now(), provenance: _demoMode ? DataProvenance.demo : DataProvenance.modeled,
          );
    if (existingIdx < 0) _stations.add(template);
    await selectLocation(template);
  }

  Future<bool> useCurrentGpsLocation() async {
    final pos = await getCurrentBrowserPosition();
    if (pos == null) return false;
    final latStr = pos.latitude.toStringAsFixed(2), lngStr = pos.longitude.toStringAsFixed(2);
    await selectCustomLocation(
      name: 'Current Location ($latStr, $lngStr)',
      city: 'Current Location',
      latitude: pos.latitude,
      longitude: pos.longitude,
      preferredStandard: _standard,
    );
    return true;
  }

  Future<List<({String id, String name, String city, String country, double latitude, double longitude, AqiStandard defaultStandard})>> searchLocations(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    if (isBackendConfigured) {
      try {
        final token = await _resolveAppCheckToken();
        final resp = await _client.get(
          _endpoint('/v1/locations', {'q': q}),
          headers: {if (token != null) 'X-Firebase-AppCheck': token},
        ).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final body = jsonDecode(resp.body) as Map<String, dynamic>;
          final rawList = body['results'] as List<dynamic>? ?? const [];
          return rawList.whereType<Map<String, dynamic>>().map((r) => (
            id: (r['id'] as String?) ?? 'loc',
            name: (r['name'] as String?) ?? (r['city'] as String?) ?? 'Location',
            city: (r['city'] as String?) ?? (r['name'] as String?) ?? 'Location',
            country: (r['country'] as String?) ?? '',
            latitude: (r['latitude'] as num).toDouble(),
            longitude: (r['longitude'] as num).toDouble(),
            defaultStandard: (r['defaultStandard'] as String?) == 'indianNaqi' ? AqiStandard.indianNaqi : AqiStandard.usEpa,
          )).toList();
        }
      } catch (_) {}
    }
    final low = q.toLowerCase();
    return _stations
        .where((s) => s.name.toLowerCase().contains(low) || s.city.toLowerCase().contains(low))
        .map((s) => (id: s.id, name: s.name, city: s.city, country: '', latitude: s.latitude, longitude: s.longitude, defaultStandard: s.defaultStandard))
        .toList();
  }

  Future<void> refreshCurrentStation() async {
    if (_demoMode || !isBackendConfigured) {
      _isLoading = false;
      _dataStatus = DataStatus.demo;
      notifyListeners();
      return;
    }
    final template = _stations.firstWhere((s) => s.id == _selectedStation.id, orElse: () => _selectedStation);
    final cacheKey = '${template.id}|${_standard.name}';
    _isLoading = true;
    _errorMessage = null;
    if (!hasStationTelemetry) _dataStatus = DataStatus.loading;
    notifyListeners();

    String failureReason = 'Could not reach live air-quality backend.';
    try {
      final uri = _endpoint('/v1/air', {
        'lat': template.latitude.toStringAsFixed(4),
        'lng': template.longitude.toStringAsFixed(4),
        'standard': _standard == AqiStandard.usEpa ? 'US_EPA' : 'INDIAN_NAQI',
      });
      var token = await _resolveAppCheckToken();
      if ((token == null || token.isEmpty) && _appCheckTokenProvider == null && kIsWeb) {
        await Future<void>.delayed(const Duration(milliseconds: 1800));
        token = await _resolveAppCheckToken();
      }
      final resp = await _client.get(uri, headers: {if (token != null) 'X-Firebase-AppCheck': token}).timeout(const Duration(seconds: 9));
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        failureReason = 'Backend rejected App Check or IAM credentials (HTTP ${resp.statusCode}).';
      } else if (resp.statusCode != 200) {
        failureReason = 'Air-quality service returned HTTP ${resp.statusCode}.';
      } else {
        final parsed = _parseBackend(jsonDecode(resp.body) as Map<String, dynamic>, template);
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
      failureReason = 'Could not reach live backend (network or timeout).';
    }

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
      _selectedStation = _unavailablePlaceholder(template, _standard, isLoading: false);
      _dataStatus = DataStatus.unavailable;
      _errorMessage = '$failureReason Live telemetry is unavailable.';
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
      id: 'a_${DateTime.now().microsecondsSinceEpoch}',
      isUser: false,
      timestamp: DateTime.now(),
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
        errorMessage: 'Live station telemetry is unavailable for ${_selectedStation.name}. Retry fetching station data before asking Gemini.',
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
      final resp = await _client.post(_endpoint('/v1/ask'), headers: headers, body: jsonEncode({
        'prompt': prompt, 'mode': _mode.name, 'standard': _standard.name, 'language': _language, 'isPreset': isPresetInquiry,
        'context': {'city': _selectedStation.city, 'aqi': _selectedStation.currentAqi, 'dominantPollutant': dom.symbol, 'concentration': dom.concentration, 'unit': dom.unit, 'provenance': dom.provenance.name, 'hourlySummary': hourlySummary},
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

  LocationStation? _parseBackend(Map<String, dynamic> j, LocationStation fb) {
    final aqi = j['aqi'], pm25 = j['pm25'];
    if (aqi is! int || aqi < 0 || aqi > 500 || pm25 is! num || pm25 < 0) return null;
    final now = DateTime.now();
    final fetchedAt = (j['fetchedAt'] is String ? DateTime.tryParse(j['fetchedAt'] as String)?.toLocal() : null) ?? now;
    final provMap = {for (final p in (j['pollutants'] as List<dynamic>? ?? const [])) if (p is Map<String, dynamic> && p['code'] is String && p['value'] is num && p['unit'] is String) (p['code'] as String).toLowerCase(): ((p['value'] as num).toDouble(), p['unit'] as String)};
    final note = (j['uncertaintyNote'] as String?) ?? 'Live normalized values; verify averaging period.';
    final updated = fb.readings.map((r) {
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

    return LocationStation(
      id: fb.id, name: fb.name, city: fb.city, latitude: fb.latitude, longitude: fb.longitude, defaultStandard: _standard,
      stationName: (j['attribution'] as String?) ?? (j['source'] as String?) ?? 'Google Air Quality API', analyzerType: 'Normalized Cloud Telemetry',
      temperatureC: 0, windLabel: 'Not provided by feed', humidityPct: 0, currentAqi: aqi, dominantPollutant: dom,
      summary: classifyAqi(aqi, _standard).guidance, readings: updated, hourly: hourlyWithWindow,
      recommendations: _buildLiveRecommendations(aqi, _standard, domReading.symbol, hourlyWithWindow, fb.city),
      lastUpdated: fetchedAt, provenance: DataProvenance.modeled,
    );
  }

  List<RecommendationItem> _buildLiveRecommendations(int aqi, AqiStandard std, String domSymbol, List<HourlyForecast> hourly, String city) {
    final best = hourly.isEmpty ? null : hourly.reduce((a, b) => a.aqi <= b.aqi ? a : b);
    final cat = classifyAqi(aqi, std);
    return [
      RecommendationItem(
        id: 'rec_window',
        iconKey: 'run',
        title: best == null
            ? (aqi > 100 ? 'Keep vigorous activity indoors today' : 'Outdoor activity acceptable at $city')
            : (best.aqi > 150 ? 'Least elevated hour: ${best.timeLabel} (AQI ${best.aqi}) — prefer indoor' : 'Safest outdoor window: ${best.timeLabel} (AQI ${best.aqi})'),
        subtitle: best == null
            ? 'Hourly dispersion forecast unavailable; guided by current AQI $aqi (${cat.label}).'
            : 'Derived from Google Air Quality hourly forecast for $city.',
        evidenceTitle: 'Outdoor Exposure Timing ($city)',
        evidenceDetail: best == null ? cat.guidance : 'Lowest forecast AQI in the next horizon is ${best.aqi} (${best.tag}) around ${best.timeLabel}.',
        methodology: 'Uses live normalized AQI ($aqi) and upstream hourly forecast without inventing unverified percentage reductions.',
      ),
      RecommendationItem(
        id: 'rec_transit',
        iconKey: 'metro',
        title: aqi > 100 ? 'Prefer enclosed or filtered transit in $city' : 'Low roadside exposure risk along $city routes',
        subtitle: '$domSymbol leads current index; enclosed cabins reduce roadside particulate inhalation.',
        evidenceTitle: 'Roadside Micro-Environment Guidance',
        evidenceDetail: 'Open arterial lanes typically carry higher $domSymbol peaks than enclosed rail or recirculated cabin transit.',
        methodology: 'Qualitative exposure guidance matched to active station readings.',
      ),
      RecommendationItem(
        id: 'rec_indoor',
        iconKey: 'hepa',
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
  void dispose() {
    _appCheckSub?.cancel();
    _client.close();
    super.dispose();
  }
}
