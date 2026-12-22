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

  Future<(LocateResult, GeoFix?)> fix() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return (LocateResult.serviceOff, null);
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.deniedForever) return (LocateResult.deniedForever, null);
      if (p == LocationPermission.denied || p == LocationPermission.unableToDetermine) {
        return (LocateResult.denied, null);
      }
      // 읍면동을 가릴 만큼이면 되므로 배터리를 많이 쓰는 최고 정확도는 쓰지 않는다. 한 번만 묻고 끝낸다.
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)),
      );
      return (LocateResult.ok, GeoFix(pos.latitude, pos.longitude, pos.accuracy, DateTime.now()));
    } catch (_) {
      return (LocateResult.failed, null);
    }
  }

  Future<void> openAppSettings() => Geolocator.openAppSettings();
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}

/// 마지막으로 확인한 현재 위치. 버튼을 누를 때만 확인하고, 저장하거나 밖으로 보내지 않는다.
class MyLocation extends ChangeNotifier {
  MyLocation._();

  static final instance = MyLocation._();

  LocationSource source = const LocationSource();
  GeoFix? _fix;
  bool _busy = false;
  int _turn = 0;

  GeoFix? get fix => _fix;
  bool get busy => _busy;

  Future<LocateResult?> locate() async {
    if (_busy) return null;
    final turn = ++_turn;
    _busy = true;
    notifyListeners();
    final (result, fix) = await source.fix();
    if (turn != _turn) return null; // 묻는 사이에 기능을 껐다
    _busy = false;
    if (fix != null) _fix = fix;
    notifyListeners();
    return result;
  }

  /// 점을 지운다(기능을 끌 때).
  void clear() {
    _turn++;
    if (_fix == null && !_busy) return;
    _fix = null;
    _busy = false;
    notifyListeners();
  }

  /// 앱으로 돌아왔을 때 오래된 점은 지운다(이미 다른 곳에 있을 수 있다).
  void dropIfOld() {
    final f = _fix;
    if (f != null && DateTime.now().difference(f.at) > const Duration(minutes: 5)) clear();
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
