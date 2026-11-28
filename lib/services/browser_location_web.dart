import 'dart:async';
import 'dart:js_interop';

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
}

Future<({double latitude, double longitude})?> getCurrentBrowserPosition() async {
  final geo = _geolocation;
  if (geo == null) return null;
  final c = Completer<({double latitude, double longitude})?>();
  geo.getCurrentPosition(
    ((_GeoPosition pos) {
      if (!c.isCompleted) c.complete((latitude: pos.coords.latitude, longitude: pos.coords.longitude));
    }).toJS,
    ((JSAny _) {
      if (!c.isCompleted) c.complete(null);
    }).toJS,
    _GeoOptions(enableHighAccuracy: false, timeout: 8000, maximumAge: 60000),
  );
  return c.future.timeout(const Duration(seconds: 9), onTimeout: () => null);
}
