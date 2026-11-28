enum GpsOutcome { success, denied, unavailable, timeout }

class GpsResult {
  const GpsResult({
    required this.outcome,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
  });

  final GpsOutcome outcome;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
}
