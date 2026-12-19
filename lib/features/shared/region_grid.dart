import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';

/// 지역을 타일로 보여 주고 탭하면 색칠하는 임시 화면.
class RegionGridPage extends StatelessWidget {
  const RegionGridPage({
    super.key,
    required this.title,
    required this.regions,
    required this.store,
  });

  final String title;
  final List<Region> regions;
  final VisitStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final visited = regions.where((r) => store.isVisited(r.key)).length;
        return Scaffold(
          appBar: AppBar(
            title: Text(title),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(28),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('$visited / ${regions.length} 곳 색칠함'),
              ),
            ),
          ),
          body: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 160,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.6,
            ),
            itemCount: regions.length,
            itemBuilder: (context, i) {
              final region = regions[i];
              final on = store.isVisited(region.key);
              return Material(
                color: on ? scheme.primary : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => store.toggle(region.key),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        region.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: on ? scheme.onPrimary : scheme.onSurface,
                          fontWeight: on ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
