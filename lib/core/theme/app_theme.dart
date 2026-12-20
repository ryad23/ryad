import 'package:material_ui/material_ui.dart';

/// 색칠 색 하나.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

/// 앱 전체 색과 글꼴.
///
/// 글자와 버튼은 대비를 우선해 고른 색(버튼은 짙은 청록), 지도는 파란 바다 위 밝은 땅,
/// 다녀온 곳만 선명한 색. 바탕은 푸른 기 없는 밝은 회색.
abstract final class AppColors {
  /// 어두운 화면인지. 앱 맨 위에서 화면 모드에 맞춰 정하고, 바뀌면 화면 전체를 다시 그린다.
  static bool dark = false;

  // 어두운 색은 iOS 다크 모드 system colors와 지도 앱의 밤 지도를 따랐다.
  static Color get paper => dark ? const Color(0xFF000000) : const Color(0xFFF3F2EE); // 화면 바탕(푸른 기 없는 밝은 회색, 흰 판과 구분)
  static Color get card => dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF); // 판
  static Color get ink => dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E); // 글자
  static Color get muted => dark ? const Color(0xFFA1A1A8) : const Color(0xFF62626A); // 보조 글자
  static Color get line => dark ? const Color(0xFF3A3A3C) : const Color(0xFFDEDCD5); // 구분선
  static Color get sea => dark ? const Color(0xFF15273A) : const Color(0xFFB5DAF5); // 바다
  static Color get land => dark ? const Color(0xFF2E2E31) : const Color(0xFFF7F5F0); // 안 가 본 땅
  static Color get landEdge => dark ? const Color(0xFF55555A) : const Color(0xFFB9B4AA); // 땅 사이 경계(밝은 땅과 대비를 높임)
  static Color get groupEdge => dark ? const Color(0xFF9A9AA0) : const Color(0xFF6E6A62); // 상위 경계(시도)
  static Color get highlight => dark ? const Color(0xFFFFFFFF) : const Color(0xFF1C1C1E); // 선택 테두리
  static Color get danger => dark ? const Color(0xFFFF6961) : const Color(0xFFD70015); // 지우기
  static Color get tint => dark ? const Color(0xFF5CC6BF) : const Color(0xFF105E61); // 버튼, 선택(짙은 청록: 흰 바탕 대비 7:1 이상)
  static Color get onTint => dark ? const Color(0xFF0B1F1F) : const Color(0xFFFFFFFF); // 버튼 위 글자
  static Color get raised => dark ? const Color(0xFF2C2C2E) : const Color(0xFFF7F3EC); // 한 단 올린 판
  static Color get switchOff => dark ? const Color(0xFF39393D) : const Color(0xFFE9E9EA);

  static const accents = [
    AccentOption('주황', Color(0xFFFF9500)),
    AccentOption('빨강', Color(0xFFFF3B30)),
    AccentOption('초록', Color(0xFF34C759)),
    AccentOption('파랑', Color(0xFF007AFF)),
    AccentOption('보라', Color(0xFFAF52DE)),
    AccentOption('분홍', Color(0xFFFF2D55)),
  ];
}

/// 버튼과 선택 표시는 [AppColors.tint]로 통일하고, 색칠 색은 지도에만 쓴다.
ThemeData buildAppTheme(Color accent) {
  final tint = AppColors.tint;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: tint,
        surface: AppColors.card,
        brightness: AppColors.dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: tint,
        onPrimary: AppColors.onTint,
        surface: AppColors.card,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.muted,
        outline: AppColors.groupEdge,
        outlineVariant: AppColors.line,
        tertiary: AppColors.highlight,
        surfaceContainerLowest: AppColors.card,
        surfaceContainerLow: AppColors.card,
        surfaceContainer: AppColors.card,
        surfaceContainerHigh: AppColors.raised,
        surfaceContainerHighest: AppColors.land,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: AppColors.dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    fontFamily: 'Pretendard',
    scaffoldBackgroundColor: AppColors.paper,
    splashFactory: InkRipple.splashFactory,
  );
  final text = base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
  return base.copyWith(
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.paper,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
        letterSpacing: -0.6,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 64,
      indicatorColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? AppColors.ink : AppColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? AppColors.ink : AppColors.muted),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (st) => st.contains(WidgetState.selected) ? AppColors.tint : AppColors.switchOff,
      ),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(iconColor: AppColors.muted),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        foregroundColor: AppColors.ink,
        side: BorderSide(color: AppColors.line),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    ),
  );
}
