import 'package:material_ui/material_ui.dart';

/// 색칠 색 하나.
class AccentOption {
  const AccentOption(this.name, this.color);
  final String name;
  final Color color;
}

/// 앱 전체 색과 글꼴. 종이 지도처럼 차분한 바탕에 색칠 색 하나만 진하게 쓴다.
abstract final class AppColors {
  static const paper = Color(0xFFF4F1EB); // 바탕(바다)
  static const card = Color(0xFFFFFDF8); // 카드
  static const ink = Color(0xFF22211F); // 글자
  static const muted = Color(0xFF77726A); // 보조 글자
  static const line = Color(0xFFE2DCD1); // 구분선
  static const land = Color(0xFFE4DDD0); // 안 가 본 땅
  static const landEdge = Color(0xFFFFFDF8); // 땅 사이 경계(흰 선)
  static const groupEdge = Color(0xFF9C9384); // 상위 경계
  static const highlight = Color(0xFFE0763C); // 선택 테두리

  static const accents = [
    AccentOption('청록', Color(0xFF1E6F68)),
    AccentOption('쪽빛', Color(0xFF2D5B9A)),
    AccentOption('다홍', Color(0xFFC8553D)),
    AccentOption('송화', Color(0xFFB8862A)),
    AccentOption('자두', Color(0xFF7A4E8C)),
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
    splashFactory: InkSparkle.splashFactory,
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
      indicatorColor: accent.withValues(alpha: 0.12),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? AppColors.ink : AppColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 22, color: s.contains(WidgetState.selected) ? accent : AppColors.muted),
      ),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.muted),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.line),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: StadiumBorder(),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.card),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
  );
}
