# 여행 색칠지도 (travel_color_map)

국내(시도·시군구)와 해외(국가)를 다녀온 곳마다 색칠하는 Android 앱. Flutter로 만든다.

## 개발 환경
- Flutter 3.50.3 stable (Dart 3.14.3)
- Android: applicationId `com.ryad23.travel_color_map` (임시, 스토어 출시 전 확정)

```bash
flutter pub get
flutter test
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
```

## 구조
```
lib/
  main.dart                  # VisitStore 로드 후 앱 실행
  app.dart                   # MaterialApp + 하단 탭(국내/해외/설정)
  core/models/region.dart    # Region(scope, code, name), key = "korea:11" / "world:JPN"
  core/storage/visit_store.dart  # 방문 기록 저장 (shared_preferences, ChangeNotifier)
  features/korea_map/        # 국내 지도 (지금은 시도 16개 타일)
  features/world_map/        # 해외 지도 (지금은 샘플 국가 타일)
  features/settings/         # 통계, 기록 초기화
  features/shared/           # 공용 위젯
```

## 다음 단계
- 시군구·국가 경계 데이터(GeoJSON)를 붙여 타일 화면을 실제 지도로 교체
- 국내 코드는 업로드된 행정구역 목록의 새 법정동코드 체계(전남광주 12, 강원 51, 전북 52)를 따름
