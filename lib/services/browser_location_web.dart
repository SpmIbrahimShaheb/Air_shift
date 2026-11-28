import 'dart:async';
import 'dart:js_interop';
import 'browser_location_models.dart';
export 'browser_location_models.dart';

@JS('navigator.geolocation')
external _Geolocation? get _geolocation;

extension type _Geolocation(JSObject _) implements JSObject {
  external void getCurrentPosition(JSFunction success, JSFunction error, _GeoOptions options);
}

extension type _GeoOptions._(JSObject _) implements JSObject {
  external factory _GeoOptions({bool enableHighAccuracy, int timeout, int maximumAge});
}

extension type _GeoPosition(JSObject _) implements JSObject {
  external _GeoCoords get coords;
}

extension type _GeoCoords(JSObject _) implements JSObject {
  external double get latitude;
  external double get longitude;
  external double get accuracy;
}

extension type _GeoError(JSObject _) implements JSObject {
  external int get code;
}

Future<GpsResult> getCurrentBrowserPosition() async {
  final geo = _geolocation;
  if (geo == null) return const GpsResult(outcome: GpsOutcome.unavailable);
  final c = Completer<GpsResult>();
  geo.getCurrentPosition(
    ((_GeoPosition pos) {
      if (!c.isCompleted) {
        c.complete(GpsResult(
          outcome: GpsOutcome.success,
          latitude: pos.coords.latitude,
          longitude: pos.coords.longitude,
          accuracyMeters: pos.coords.accuracy,
        ));
      }
    }).toJS,
    ((_GeoError err) {
      if (!c.isCompleted) {
        final outcome = switch (err.code) {
          1 => GpsOutcome.denied,
          3 => GpsOutcome.timeout,
          _ => GpsOutcome.unavailable,
        };
        c.complete(GpsResult(outcome: outcome));
      }
    }).toJS,
    _GeoOptions(enableHighAccuracy: true, timeout: 10000, maximumAge: 30000),
  );
  return c.future.timeout(const Duration(seconds: 11), onTimeout: () => const GpsResult(outcome: GpsOutcome.timeout));
}
