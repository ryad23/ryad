import 'package:material_ui/material_ui.dart';

/// 색칠 색 하나.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

/// 앱 전체 색과 글꼴.
///
/// iOS 기본 색(Human Interface Guidelines의 system colors)과 지도 앱의 바다·땅 색을 따랐다.
/// 화면 바탕은 밝은 회색, 글자는 거의 검정, 지도는 파란 바다 위 밝은 땅, 다녀온 곳만 선명한 색.
abstract final class AppColors {
  static const paper = Color(0xFFF2F2F7); // 화면 바탕 (systemGroupedBackground)
  static const card = Color(0xFFFFFFFF); // 판
  static const ink = Color(0xFF1C1C1E); // 글자 (label)
  static const muted = Color(0xFF62626A); // 보조 글자 (흰 바탕 대비 6:1)
  static const line = Color(0xFFE5E5EA); // 구분선 (systemGray5)
  static const sea = Color(0xFFB5DAF5); // 바다
  static const land = Color(0xFFF7F5F0); // 안 가 본 땅
  static const landEdge = Color(0xFFC9C5BD); // 땅 사이 경계
  static const groupEdge = Color(0xFF8E8A82); // 상위 경계(시도)
  static const highlight = Color(0xFF1C1C1E); // 선택 테두리
  static const danger = Color(0xFFD70015); // 지우기 (systemRed 고대비, 흰 바탕 5.4:1)
  static const tint = Color(0xFF0062CC); // 버튼, 선택 (systemBlue를 진하게, 흰 글자 대비 5.8:1)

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
  const tint = AppColors.tint;
  final scheme = ColorScheme.fromSeed(seedColor: tint, surface: AppColors.card).copyWith(
    primary: tint,
    onPrimary: Colors.white,
    surface: AppColors.card,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.groupEdge,
    outlineVariant: AppColors.line,
    tertiary: AppColors.highlight,
    surfaceContainerLowest: AppColors.card,
    surfaceContainerLow: AppColors.card,
    surfaceContainer: AppColors.card,
    surfaceContainerHigh: const Color(0xFFF7F3EC),
    surfaceContainerHighest: AppColors.land,
  );
  final base = ThemeData(
    useMaterial3: true,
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
    appBarTheme: const AppBarTheme(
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
        (st) => st.contains(WidgetState.selected) ? const Color(0xFF34C759) : const Color(0xFFE9E9EA),
      ),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.muted),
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
        side: const BorderSide(color: AppColors.line),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
    ),
  );
}
