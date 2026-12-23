import 'package:material_ui/material_ui.dart';

import '../../core/text/korean.dart';
import '../../core/theme/app_theme.dart';

/// 나라 고르기 줄 하나: 이름, 다른 표기, 다녀왔는지, 그 나라에서 다녀온 지역 수와 전체 지역 수.
typedef CountryRow = ({String code, String name, String alias, bool visited, int seen, int total});

/// 나라 고르기 창. 고른 나라 코드를, '모든 나라'면 빈 글자를 돌려준다. 그냥 닫으면 null.
Future<String?> showCountrySheet(BuildContext context, {required List<CountryRow> rows, String? selected}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.card,
      builder: (_) => _CountrySheet(rows: rows, selected: selected),
    );

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.rows, required this.selected});

  final List<CountryRow> rows;
  final String? selected;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _q = '';

  static String _norm(String s) => s.replaceAll(' ', '').toLowerCase();

  @override
  Widget build(BuildContext context) {
    final q = _norm(_q);
    final hits = [
      for (final r in widget.rows)
        if (q.isEmpty || _norm(r.name).contains(q) || _norm(r.alias).contains(q)) r,
    ]..sort((a, b) => a.name.compareTo(b.name));
    final seen = hits.where((r) => r.visited).toList(), rest = hits.where((r) => !r.visited).toList();
    final items = <Widget>[
      if (q.isEmpty) _row('', '모든 나라', false, 0, 0),
      if (seen.isNotEmpty) _head('다녀온 나라'),
      for (final r in seen) _row(r.code, r.name, true, r.seen, r.total),
      if (seen.isNotEmpty && rest.isNotEmpty) _head('다른 나라'),
      for (final r in rest) _row(r.code, r.name, false, 0, r.total),
      if (hits.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Text('찾는 나라가 없어요.', style: TextStyle(fontSize: 15.5)),
        ),
    ];
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8 - keyboard,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('country-search'),
                decoration: InputDecoration(
                  hintText: '나라 이름',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: AppColors.paper,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                key: const Key('country-list'),
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: items.length,
                itemBuilder: (_, i) => items[i],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _head(String text) => Container(
    color: AppColors.paper,
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.muted),
    ),
  );

  Widget _row(String code, String name, bool visited, int seen, int total) {
    final on = (widget.selected ?? '') == code;
    return InkWell(
      key: Key('country-${code.isEmpty ? 'all' : code}'),
      onTap: () => Navigator.pop(context, code),
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: TextStyle(fontSize: 16, fontWeight: on || visited ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
            if (total > 1)
              Text.rich(
                TextSpan(
                  children: [
                    if (visited) ...[
                      TextSpan(
                        text: commas(seen),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(text: ' / '),
                    ],
                    TextSpan(text: commas(total)),
                  ],
                ),
                style: TextStyle(fontSize: 15, color: AppColors.ink),
              ),
            SizedBox(
              width: 32,
              child: on
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: Icon(Icons.check, size: 20, color: AppColors.tint),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
