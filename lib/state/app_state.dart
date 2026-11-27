import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/ai_guardrails.dart';
import '../core/demo_data.dart';
import '../core/models.dart';
import '../core/planner_engine.dart';
import '../core/science_engine.dart';

class ChatMessage {
  const ChatMessage({required this.id, required this.isUser, required this.timestamp, this.text, this.structured});
  final String id;
  final bool isUser;
  final DateTime timestamp;
  final String? text;
  final AiStructuredResponse? structured;
}

class AirShiftController extends ChangeNotifier {
  AirShiftController({String? apiBaseUrl, http.Client? client})
      : _apiBaseUrl = apiBaseUrl ?? const String.fromEnvironment('AIRSHIFT_API_URL'),
        _client = client ?? http.Client(),
        _stations = DemoAirData.buildDemoStations(),
        _planner = PlannerState(slots: DemoAirData.defaultRoutineSlots()) {
    _selectedStation = _stations.first;
    _standard = _selectedStation.defaultStandard;
    _messages.add(ChatMessage(id: 'init_1', isUser: false, timestamp: DateTime.now(), structured: AiGuardrails.buildDeterministicFallback('Best outdoor workout window', _selectedStation, _standard)));
  }

  final String _apiBaseUrl;
  final String _appCheckToken = const String.fromEnvironment('FIREBASE_APP_CHECK_DEBUG_TOKEN');
  final http.Client _client;
  final List<LocationStation> _stations;
  late LocationStation _selectedStation;
  UserMode _mode = UserMode.everyday;
  late AqiStandard _standard;
  String _language = 'en';
  bool _calmNightMode = false, _isLoading = false, _aiBusy = false;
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
  String? get errorMessage => _errorMessage;
  PollutantType get selectedPollutant => _selectedPollutant;
  PlannerState get planner => _planner;
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isBackendConfigured => _apiBaseUrl.trim().isNotEmpty;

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
        if (list.isNotEmpty) _planner = PlannerState(slots: list);
      }
      notifyListeners();
    } catch (_) {}
  }

  void setMode(UserMode next) { if (_mode != next) { _mode = next; _savePrefs(); notifyListeners(); } }
  void toggleLanguage() { _language = _language == 'en' ? 'hi' : 'en'; _savePrefs(); notifyListeners(); }
  void setCalmNightMode(bool v) { _calmNightMode = v; _savePrefs(); notifyListeners(); }
  void selectPollutant(PollutantType p) { _selectedPollutant = p; notifyListeners(); }

  void setStandard(AqiStandard next) {
    if (_standard == next) return;
    _standard = next;
    if (_selectedStation.provenance == DataProvenance.demo) {
      final aqi = computePm25Aqi(_selectedStation.readingFor(PollutantType.pm25).concentration, next) ?? _selectedStation.currentAqi;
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
  }

  Future<void> selectLocation(LocationStation next) async { _selectedStation = next; _standard = next.defaultStandard; await refreshCurrentStation(); }

  Future<void> refreshCurrentStation() async {
    _isLoading = true; _errorMessage = null; notifyListeners();
    if (!isBackendConfigured) { _isLoading = false; notifyListeners(); return; }
    try {
      final uri = Uri.parse('$_apiBaseUrl/v1/air').replace(queryParameters: {'lat': _selectedStation.latitude.toStringAsFixed(4), 'lng': _selectedStation.longitude.toStringAsFixed(4), 'standard': _standard == AqiStandard.usEpa ? 'US_EPA' : 'INDIAN_NAQI'});
      final resp = await _client.get(uri, headers: {if (_appCheckToken.isNotEmpty) 'X-Firebase-AppCheck': _appCheckToken}).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        _errorMessage = 'Air-quality service returned HTTP ${resp.statusCode}. Showing labeled demonstration profile.';
      } else {
        final parsed = _parseBackend(jsonDecode(resp.body) as Map<String, dynamic>, _selectedStation);
        if (parsed != null) { _selectedStation = parsed; } else { _errorMessage = 'Incomplete payload; retained demonstration baseline.'; }
      }
    } catch (_) { _errorMessage = 'Could not reach live backend. Showing labeled demonstration profile.'; }
    finally { _isLoading = false; notifyListeners(); }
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
    _aiBusy = true; notifyListeners();
    final resp = (isBackendConfigured ? await _fetchAi(prompt) : null) ?? AiGuardrails.buildDeterministicFallback(prompt, _selectedStation, _standard, mode: _mode);
    _messages.add(ChatMessage(id: 'a_${DateTime.now().microsecondsSinceEpoch}', isUser: false, timestamp: DateTime.now(), structured: resp));
    _aiBusy = false; notifyListeners();
    return null;
  }

  Future<AiStructuredResponse?> _fetchAi(String prompt) async {
    try {
      final dom = _selectedStation.readingFor(_selectedStation.dominantPollutant);
      final headers = {'Content-Type': 'application/json', if (_appCheckToken.isNotEmpty) 'X-Firebase-AppCheck': _appCheckToken};
      final resp = await _client.post(Uri.parse('$_apiBaseUrl/v1/ask'), headers: headers, body: jsonEncode({
        'prompt': prompt, 'mode': _mode.name, 'standard': _standard.name,
        'context': {'city': _selectedStation.city, 'aqi': _selectedStation.currentAqi, 'dominantPollutant': dom.symbol, 'concentration': dom.concentration, 'unit': dom.unit, 'provenance': dom.provenance.name},
      })).timeout(const Duration(seconds: 10));
      return resp.statusCode == 200 ? AiGuardrails.parseAndValidateResponse(jsonDecode(resp.body) as Map<String, dynamic>, _selectedStation) : null;
    } catch (_) { return null; }
  }

  LocationStation? _parseBackend(Map<String, dynamic> j, LocationStation fb) {
    final aqi = j['aqi'], pm25 = j['pm25'];
    if (aqi is! int || aqi < 0 || aqi > 500 || pm25 is! num || pm25 < 0) return null;
    final now = DateTime.now();
    final provMap = {for (final p in (j['pollutants'] as List<dynamic>? ?? const [])) if (p is Map<String, dynamic> && p['code'] is String && p['value'] is num && p['unit'] is String) (p['code'] as String).toLowerCase(): ((p['value'] as num).toDouble(), p['unit'] as String)};
    final note = (j['uncertaintyNote'] as String?) ?? 'Live normalized values; verify averaging period.';
    final updated = fb.readings.map((r) {
      final hit = provMap[r.pollutant.name];
      if (r.pollutant != PollutantType.pm25 && hit == null) return r;
      return PollutantReading(
        pollutant: r.pollutant, concentration: hit?.$1 ?? pm25.toDouble(), unit: hit?.$2 ?? r.unit, averagingPeriod: '1-hour modeled/observed',
        aqiIndex: r.pollutant == PollutantType.pm25 ? aqi : r.aqiIndex, aqiScale: _standard, provenance: DataProvenance.modeled,
        sourceName: (j['source'] as String?) ?? 'Google Air Quality API', analyzerType: 'Cloud Run Normalized Feed',
        observationTime: now, forecastValidTime: now.add(const Duration(hours: 1)), guidelines: r.guidelines, limitations: note,
      );
    }).toList();
    return LocationStation(
      id: fb.id, name: fb.name, city: fb.city, latitude: fb.latitude, longitude: fb.longitude, defaultStandard: _standard,
      stationName: (j['attribution'] as String?) ?? (j['source'] as String?) ?? 'Google Air Quality API', analyzerType: 'Normalized Cloud Telemetry',
      temperatureC: fb.temperatureC, windLabel: fb.windLabel, humidityPct: fb.humidityPct, currentAqi: aqi, dominantPollutant: fb.dominantPollutant,
      summary: classifyAqi(aqi, _standard).guidance, readings: updated, hourly: fb.hourly, recommendations: fb.recommendations, lastUpdated: now, provenance: DataProvenance.modeled,
    );
  }

  void _savePrefs() => _save('airshift_settings_v1', {'mode': _mode.name, 'standard': _standard.name, 'language': _language, 'calmNightMode': _calmNightMode});
  Future<void> _save(String key, Object value) async { try { (await SharedPreferences.getInstance()).setString(key, jsonEncode(value)); } catch (_) {} }
  @override
  void dispose() { _client.close(); super.dispose(); }
}
