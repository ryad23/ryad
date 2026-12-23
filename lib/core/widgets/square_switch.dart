import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 각진 켜짐/꺼짐 스위치. 켜지면 바탕이 채워지고 네모 손잡이가 오른쪽으로 간다.
class SquareSwitch extends StatelessWidget {
  const SquareSwitch({super.key, required this.value, this.onChanged, this.color});

  final bool value;

  /// 비우면 그림만 보이고 누르는 일은 바깥 줄이나 버튼이 맡는다.
  final ValueChanged<bool>? onChanged;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final on = color ?? AppColors.tint;
    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 42,
      height: 24,
      padding: const EdgeInsets.all(2),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: value ? on : AppColors.card,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: value ? on : AppColors.muted, width: 1.5),
      ),
      child: Container(
        width: 17,
        height: 17,
        decoration: BoxDecoration(
          color: value ? AppColors.card : AppColors.muted,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
    final f = onChanged;
    if (f == null) return body;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => f(!value),
        child: SizedBox(width: 48, height: 48, child: Center(child: body)),
      ),
    );
  }
}
