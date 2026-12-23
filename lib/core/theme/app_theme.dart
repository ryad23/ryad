import 'package:material_ui/material_ui.dart';

/// 색칠 색 하나.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

/// 앱 전체 색과 글꼴.
///
/// v0.28: 누런 기(베이지)를 걷어 내고 푸른 기가 살짝 도는 무채색으로 바꿨다. 0.25 디자인 보고서의 색 구성
/// (남색 글자 #173042 계열, 청회색 주소 #536574, 짙은 청록 동작 #155B64, 삭제 #B13B36, 경계 #657B89)을 바탕으로,
/// 국내 금융, 지도 앱들이 쓰는 차가운 회색 바탕(F2F4F6 계열)과 흰 판, 중립 회색 땅에 파란 바다를 맞췄다.
/// 색은 지도에서 다녀온 곳에만 쓰고, 화면 틀은 회색과 남색, 버튼만 청록이다.
abstract final class AppColors {
  /// 어두운 화면인지. 앱 맨 위에서 화면 모드에 맞춰 정하고, 바뀌면 화면 전체를 다시 그린다.
  static bool dark = false;

  static Color get paper => dark ? const Color(0xFF0E141B) : const Color(0xFFF2F4F6); // 화면 바탕(차가운 밝은 회색)
  static Color get card => dark ? const Color(0xFF18212B) : const Color(0xFFFFFFFF); // 판
  static Color get ink => dark ? const Color(0xFFE6EDF1) : const Color(0xFF17222F); // 글자(남색이 도는 검정)
  static Color get muted => dark ? const Color(0xFFA6B5C0) : const Color(0xFF536574); // 보조 글자(청회색)
  static Color get line => dark ? const Color(0xFF2B3641) : const Color(0xFFE1E6EA); // 구분선
  static Color get sea => dark ? const Color(0xFF0B1D2B) : const Color(0xFFAAD3EE); // 바다
  static Color get land => dark ? const Color(0xFF354350) : const Color(0xFFFAFBFC); // 안 가 본 땅(중립 흰색)
  static Color get landEdge => dark ? const Color(0xFF64757F) : const Color(0xFFB3BEC7); // 땅 사이 경계
  static Color get groupEdge => dark ? const Color(0xFFA3B5C1) : const Color(0xFF5E7381); // 상위 경계(시도)
  static Color get highlight => dark ? const Color(0xFFFFFFFF) : const Color(0xFF17222F); // 선택 테두리
  static Color get danger => dark ? const Color(0xFFFF8A80) : const Color(0xFFB13B36); // 지우기
  static Color get tint => dark ? const Color(0xFF8DD5CA) : const Color(0xFF155B64); // 버튼, 선택(짙은 청록)
  static Color get onTint => dark ? const Color(0xFF0B1F22) : const Color(0xFFFFFFFF); // 버튼 위 글자
  static Color get raised => dark ? const Color(0xFF222C37) : const Color(0xFFF5F7F9); // 한 단 올린 판
  static Color get switchOff => dark ? const Color(0xFF35414C) : const Color(0xFFDDE3E8);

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
          fontSize: 13,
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
