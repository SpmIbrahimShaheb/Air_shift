import 'browser_location_models.dart';
export 'browser_location_models.dart';

Future<GpsResult> getCurrentBrowserPosition() async =>
    const GpsResult(outcome: GpsOutcome.unavailable);
