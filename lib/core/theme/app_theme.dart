import 'package:material_ui/material_ui.dart';

/// 색칠 색 하나.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

/// 앱 전체 색과 글꼴. 흰 바탕, 먹색 글자, 옅은 회색 땅에 색칠 색 하나만 쓴다.
abstract final class AppColors {
  static const paper = Color(0xFFF7F7F5); // 바탕(바다)
  static const card = Color(0xFFFFFFFF); // 판
  static const ink = Color(0xFF1B1C1E); // 글자
  static const muted = Color(0xFF6B6D70); // 보조 글자
  static const line = Color(0xFFE3E3E0); // 구분선
  static const land = Color(0xFFE6E5E1); // 안 가 본 땅
  static const landEdge = Color(0xFFFFFFFF); // 땅 사이 경계(흰 선)
  static const groupEdge = Color(0xFF8E8F92); // 상위 경계
  static const highlight = Color(0xFF1B1C1E); // 선택 테두리

  static const accents = [
    AccentOption('남색', Color(0xFF233B5D)),
    AccentOption('녹색', Color(0xFF2F5747)),
    AccentOption('와인', Color(0xFF7A2C38)),
    AccentOption('먹색', Color(0xFF3B3D41)),
    AccentOption('황토', Color(0xFF9C6B2A)),
  ];
}

ThemeData buildAppTheme(Color accent) {
  final scheme = ColorScheme.fromSeed(seedColor: accent, surface: AppColors.card).copyWith(
    primary: accent,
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
