import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'mini_map.dart';
import 'region_shape.dart';

/// 색 고르기 창. 어울리는 여섯 색씩 묶어, 묶음마다 작은 지도에 칠한 모습을 함께 보여 준다.
/// 고른 색 번호(AppColors.accents)를 돌려준다. 그냥 닫으면 null.
Future<int?> showColorSheet(BuildContext context, {int? selected}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: AppColors.card,
  builder: (_) => _ColorSheet(selected: selected),
);

class _ColorSheet extends StatefulWidget {
  const _ColorSheet({required this.selected});

  final int? selected;

  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  List<RegionShape> _sido = const [];

  @override
  void initState() {
    super.initState();
    RegionMap.loadAsset('assets/maps/korea_sido.json').then((m) {
      if (mounted) setState(() => _sido = m.regions);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * 0.8,
    child: ListView.separated(
      key: const Key('color-sheet'),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemCount: AppColors.accentSets.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, s) => _set(s),
    ),
  );

  Widget _set(int s) {
    final set = AppColors.accentSets[s];
    const n = AppColors.setSize;
    final sel = widget.selected;
    final here = sel != null && sel ~/ n == s;
    return Padding(
      key: Key('color-set-$s'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: set.name,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    children: [
                      if (here)
                        TextSpan(
                          text: '  ${set.colors[sel % n].name}',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: AppColors.ink),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: ColorDot(
                          color: set.colors[i].color,
                          label: '${set.colors[i].name} 색',
                          selected: here && sel % n == i,
                          onTap: () => Navigator.pop(context, s * n + i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ExcludeSemantics(
            child: MiniMap(
              size: 76,
              base: _sido,
              fills: [
                for (final (i, r) in _sido.indexed)
                  if (i % 7 != 6) MiniFill(r, set.colors[i % 7].color),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 색 점. 누르는 높이는 44, 보이는 점은 왼쪽에 맞춘 [size].
class ColorDot extends StatelessWidget {
  const ColorDot({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.size = 30,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox(
        height: 44,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? AppColors.ink : Colors.transparent, width: 2),
            ),
            child: selected ? Icon(Icons.check, color: AppColors.onColor(color), size: 17) : null,
          ),
        ),
      ),
    ),
  );
}
