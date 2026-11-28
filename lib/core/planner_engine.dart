/// Deterministic daily routine planner with validation and bounded undo history.
library;

import 'models.dart';

class PlannerState {
  const PlannerState({required this.slots, this.history = const [], this.lastActionMessage});
  final List<RoutineSlot> slots;
  final List<List<RoutineSlot>> history;
  final String? lastActionMessage;
  bool get canUndo => history.isNotEmpty;
}

class PlannerEngine {
  static const int maxHistory = 20;

  static String? validateSlotInput({
    required String title, required int startHour, required int startMinute,
    required int durationMinutes, required double commuteDistanceKm,
  }) {
    if (title.trim().isEmpty || title.trim().length > 60) return 'Activity name must be 1–60 characters.';
    if (startHour < 5 || startHour > 22 || startMinute < 0 || startMinute > 59) return 'Time must be 05:00–22:59.';
    if (durationMinutes < 10 || durationMinutes > 360) return 'Duration must be 10–360 minutes.';
    if (startHour * 60 + startMinute + durationMinutes > 1439) return 'Activity cannot extend past 23:59.';
    if (commuteDistanceKm < 0 || commuteDistanceKm > 200) return 'Distance must be 0–200 km.';
    return null;
  }

  static HourlyForecast? findBetterWindow(RoutineSlot slot, List<HourlyForecast> hourly) {
    if (!slot.isOutdoor || hourly.isEmpty) return null;
    HourlyForecast? best;
    for (final h in hourly) {
      if (h.hour >= 6 && h.hour <= 21 && (best == null || h.aqi < best.aqi)) best = h;
    }
    return (best != null && slot.baselineAqi - best.aqi >= 20) ? best : null;
  }

  static List<List<RoutineSlot>> _pushHistory(List<List<RoutineSlot>> prev, List<RoutineSlot> snap) {
    final next = [...prev, snap];
    return next.length > maxHistory ? next.sublist(next.length - maxHistory) : next;
  }

  static PlannerState applyDecision(PlannerState state, String slotId, RoutineDecision decision) {
    final idx = state.slots.indexWhere((s) => s.id == slotId);
    if (idx == -1) return state;
    final t = state.slots[idx];
    if (decision == RoutineDecision.shifted && t.suggestedAqi == null) return state;
    final updated = List<RoutineSlot>.from(state.slots)..[idx] = t.copyWith(decision: decision);
    final msg = switch (decision) {
      RoutineDecision.kept => 'Kept "${t.title}" as scheduled.',
      RoutineDecision.shifted => 'Shifted "${t.title}" to ${t.suggestedTimeLabel ?? "safer window"}.',
      RoutineDecision.ignored => 'Ignored suggestion for "${t.title}".',
      RoutineDecision.pending => 'Reset "${t.title}".',
    };
    return PlannerState(slots: updated, history: _pushHistory(state.history, state.slots), lastActionMessage: msg);
  }

  static PlannerState updateSlot(PlannerState state, RoutineSlot edited, List<HourlyForecast> hourly) {
    final idx = state.slots.indexWhere((s) => s.id == edited.id);
    if (idx == -1) return state;
    final matched = hourly.isEmpty
        ? null
        : hourly.reduce((a, b) => (a.hour - edited.startHour).abs() <= (b.hour - edited.startHour).abs() ? a : b);
    final baseAqi = matched?.aqi ?? edited.baselineAqi;
    final better = findBetterWindow(edited.copyWith(baselineAqi: baseAqi), hourly);
    final updated = List<RoutineSlot>.from(state.slots)
      ..[idx] = RoutineSlot(
        id: edited.id, period: edited.period, title: edited.title, startHour: edited.startHour,
        startMinute: edited.startMinute, durationMinutes: edited.durationMinutes, isOutdoor: edited.isOutdoor,
        transportMode: edited.transportMode, baselineAqi: baseAqi, rationale: edited.rationale,
        suggestedStartHour: better?.hour, suggestedStartMinute: better != null ? 0 : null,
        suggestedAqi: better?.aqi, suggestedTransport: edited.suggestedTransport,
        commuteDistanceKm: edited.commuteDistanceKm,
        suggestedAlternative: better != null ? 'Shift to ${better.timeLabel} (forecast AQI ${better.aqi})' : null,
      );
    return PlannerState(slots: updated, history: _pushHistory(state.history, state.slots), lastActionMessage: 'Updated "${edited.title}".');
  }

  static PlannerState neutralForLive(List<RoutineSlot> templates) => PlannerState(
        slots: templates
            .map((s) => RoutineSlot(
                  id: s.id, period: s.period, title: s.title, startHour: s.startHour, startMinute: s.startMinute,
                  durationMinutes: s.durationMinutes, isOutdoor: s.isOutdoor, transportMode: s.transportMode,
                  baselineAqi: -1, rationale: 'Awaiting live air-quality telemetry for your selected location.',
                  commuteDistanceKm: s.commuteDistanceKm,
                ))
            .toList(),
      );

  static PlannerState retargetForStation(PlannerState state, LocationStation station) {
    if (station.currentAqi < 0) return neutralForLive(state.slots);
    final updated = state.slots.map((s) {
      final matched = station.hourly.isEmpty
          ? null
          : station.hourly.reduce((a, b) => (a.hour - s.startHour).abs() <= (b.hour - s.startHour).abs() ? a : b);
      final baseAqi = matched?.aqi ?? station.currentAqi;
      final better = findBetterWindow(s.copyWith(baselineAqi: baseAqi), station.hourly);
      return RoutineSlot(
        id: s.id, period: s.period, title: s.title, startHour: s.startHour, startMinute: s.startMinute,
        durationMinutes: s.durationMinutes, isOutdoor: s.isOutdoor, transportMode: s.transportMode,
        baselineAqi: baseAqi,
        rationale: station.hourly.isEmpty
            ? 'Based on current observed AQI ${station.currentAqi} at ${station.city} (hourly forecast unavailable).'
            : 'Matched to ${station.city} forecast (${matched!.timeLabel}: AQI ${matched.aqi}).',
        suggestedStartHour: better?.hour, suggestedStartMinute: better != null ? 0 : null,
        suggestedAqi: better?.aqi,
        suggestedTransport: s.commuteDistanceKm > 0 && baseAqi > 100 ? TransportMode.metro : null,
        commuteDistanceKm: s.commuteDistanceKm,
        suggestedAlternative: better != null
            ? 'Shift to ${better.timeLabel} (forecast AQI ${better.aqi})'
            : (s.commuteDistanceKm > 0 && baseAqi > 100 ? 'Prefer enclosed rail/filtered transit (${s.commuteDistanceKm.toStringAsFixed(0)} km trip)' : null),
        decision: s.decision,
      );
    }).toList();
    return PlannerState(slots: updated, history: state.history, lastActionMessage: state.lastActionMessage);
  }

  static PlannerState undo(PlannerState state) => state.history.isEmpty
      ? state
      : PlannerState(
          slots: state.history.last,
          history: state.history.sublist(0, state.history.length - 1),
          lastActionMessage: 'Undid last schedule change.',
        );
}
