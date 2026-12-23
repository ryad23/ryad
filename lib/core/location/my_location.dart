import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/region.dart';

/// 위도, 경도와 오차(m).
class GeoFix {
  const GeoFix(this.lat, this.lon, this.accuracy, this.at);

  final double lat;
  final double lon;
  final double accuracy;
  final DateTime at;
}

enum LocateResult { ok, serviceOff, denied, deniedForever, failed }

/// 휴대폰에 위치를 묻는 일. 시험에서는 가짜로 바꾼다.
class LocationSource {
  const LocationSource();

  /// 위치가 켜져 있고 권한이 있는지 보고, 아직이면 권한을 묻는다.
  Future<LocateResult> check() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return LocateResult.serviceOff;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.deniedForever) return LocateResult.deniedForever;
      if (p == LocationPermission.denied || p == LocationPermission.unableToDetermine) {
        return LocateResult.denied;
      }
      return LocateResult.ok;
    } catch (_) {
      return LocateResult.failed;
    }
  }

  /// 움직일 때마다 새 위치. 10m 넘게 움직였을 때만, 5초에 한 번까지만 받아 배터리를 아낀다.
  Stream<GeoFix> watch() => Geolocator.getPositionStream(
    locationSettings: AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
      intervalDuration: const Duration(seconds: 5),
    ),
  ).map((p) => GeoFix(p.latitude, p.longitude, p.accuracy, DateTime.now()));

  Future<void> openAppSettings() => Geolocator.openAppSettings();
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}

/// 현재 위치. GPS 버튼을 누르면 켜져 끌 때까지 따라간다. 저장하거나 밖으로 보내지 않는다.
///
/// 지도를 보고 있을 때만 위치를 받는다: 앱이 뒤로 가거나 설정 탭을 보면 멈추고, 돌아오면 다시 받는다.
class MyLocation extends ChangeNotifier {
  MyLocation._();

  static final instance = MyLocation._();

  /// 켠 뒤 이만큼 기다려도 위치가 안 잡히면 못 찾았다고 알린다.
  static const patience = Duration(seconds: 20);

  LocationSource source = const LocationSource();
  GeoFix? _fix;
  bool _busy = false;
  bool _tracking = false;
  bool _front = true;
  int _turn = 0;
  final _viewers = <Object>{};
  StreamSubscription<GeoFix>? _sub;
  Completer<LocateResult?>? _first;

  GeoFix? get fix => _fix;
  bool get busy => _busy;

  /// 따라가는 중(잠깐 멈춘 때도 포함).
  bool get tracking => _tracking;

  /// 지금 휴대폰에서 위치를 받고 있는지.
  bool get listening => _sub != null;

  /// 따라가기를 켠다. 첫 위치가 잡히면 끝난다. 켜는 사이에 껐으면 null.
  Future<LocateResult?> start() async {
    if (_busy) return null;
    if (_tracking && _fix != null) return LocateResult.ok;
    final turn = ++_turn;
    _busy = true;
    notifyListeners();
    var r = await source.check();
    if (turn != _turn) return null;
    if (r == LocateResult.ok) {
      _tracking = true;
      final first = _first = Completer<LocateResult?>();
      _sync();
      final late = Timer(patience, () {
        if (!first.isCompleted) first.complete(LocateResult.failed);
      });
      final got = await first.future;
      late.cancel();
      if (turn != _turn || got == null) return null;
      r = got;
    }
    _busy = false;
    if (r != LocateResult.ok) _halt();
    notifyListeners();
    return r;
  }

  /// 따라가기를 끄고 점을 지운다.
  void stop() {
    if (!_tracking && !_busy && _fix == null) return;
    _turn++;
    _busy = false;
    _fix = null;
    _halt();
    notifyListeners();
  }

  void _halt() {
    _tracking = false;
    _sync();
    final f = _first;
    _first = null;
    if (f != null && !f.isCompleted) f.complete(null);
  }

  /// 지도가 화면에 보이는지 알린다. 보는 지도가 없으면 위치를 받지 않는다.
  void setViewer(Object viewer, bool on) {
    if (on ? _viewers.add(viewer) : _viewers.remove(viewer)) _sync();
  }

  /// 앱이 앞에 있는지 알린다. 돌아왔을 때 오래된 점은 지운다(이미 다른 곳에 있을 수 있다).
  void setFront(bool on) {
    if (_front == on) return;
    _front = on;
    final f = _fix;
    if (on && f != null && DateTime.now().difference(f.at) > const Duration(minutes: 5)) {
      _fix = null;
      notifyListeners();
    }
    _sync();
  }

  void _sync() {
    final want = _tracking && _front && _viewers.isNotEmpty;
    if (want == (_sub != null)) return;
    if (!want) {
      _sub?.cancel();
      _sub = null;
      return;
    }
    _sub = source.watch().listen(
      (f) {
        _fix = f;
        final first = _first;
        if (first != null && !first.isCompleted) first.complete(LocateResult.ok);
        notifyListeners();
      },
      onError: (Object _) {
        // 휴대폰의 위치를 껐거나 권한을 거두었다.
        final first = _first;
        if (first != null && !first.isCompleted) {
          first.complete(LocateResult.failed);
        } else {
          stop();
        }
      },
    );
  }
}

/// 위도, 경도를 지도 자산의 좌표로 바꾼다. 자산을 만들 때(tool/build_map_asset.py) 쓴 식과 같아야 한다.
abstract final class GeoProjection {
  static const _koreaMinX = 100.81143777549339, _koreaMinY = -38.61695, _koreaScale = 181.6695431010991;
  static const _worldMinY = -113.74547020386429, _worldScale = 1000 / 360;
  static final _cos36 = math.cos(36 * math.pi / 180);

  static Offset toMap(RegionScope scope, double lat, double lon) {
    if (scope == RegionScope.korea) {
      return Offset((lon * _cos36 - _koreaMinX) * _koreaScale, (-lat - _koreaMinY) * _koreaScale);
    }
    // Miller 원통도법
    final phi = lat.clamp(-85.0, 85.0) * math.pi / 180;
    final y = -1.25 * math.log(math.tan(math.pi / 4 + 0.4 * phi)) * 180 / math.pi;
    return Offset((lon + 180) * _worldScale, (y - _worldMinY) * _worldScale);
  }

  /// 그 위도에서 1km가 지도 좌표로 얼마인지(가로 기준).
  static double perKm(RegionScope scope, double lat) => scope == RegionScope.korea
      ? _koreaScale / 111.32
      : _worldScale / (111.32 * math.max(0.1, math.cos(lat * math.pi / 180)));
}
