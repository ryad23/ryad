import 'package:material_ui/material_ui.dart';

import '../../core/text/korean.dart';
import '../../core/theme/app_theme.dart';

/// 나라 고르기 줄 하나: 이름, 다른 표기, 다녀왔는지, 그 나라에서 다녀온 지역 수와 전체 지역 수.
typedef CountryRow = ({String code, String name, String alias, bool visited, int seen, int total});

/// 나라 고르기 창. 여러 나라를 체크할 수 있고, 어떻게 닫든 체크한 나라 코드를 돌려준다(비면 모든 나라).
Future<Set<String>> showCountrySheet(
  BuildContext context, {
  required List<CountryRow> rows,
  required Set<String> selected,
}) async {
  final picked = {...selected};
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.card,
    builder: (_) => _CountrySheet(rows: rows, picked: picked),
  );
  return picked;
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.rows, required this.picked});

  final List<CountryRow> rows;

  /// 체크한 나라. 이 창이 바로 고쳐 쓴다.
  final Set<String> picked;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _q = '';

  /// 창을 열 때 골라져 있던 나라. 맨 위에 모아 두어 바로 뺄 수 있게 한다.
  late final _first = {...widget.picked};

  static String _norm(String s) => s.replaceAll(' ', '').toLowerCase();

  @override
  Widget build(BuildContext context) {
    final q = _norm(_q);
    final hits = [
      for (final r in widget.rows)
        if (q.isEmpty || _norm(r.name).contains(q) || _norm(r.alias).contains(q)) r,
    ]..sort((a, b) => a.name.compareTo(b.name));
    final first = hits.where((r) => _first.contains(r.code)).toList();
    final seen = hits.where((r) => r.visited && !_first.contains(r.code)).toList();
    final rest = hits.where((r) => !r.visited && !_first.contains(r.code)).toList();
    final items = <Widget>[
      if (q.isEmpty) _all(),
      if (first.isNotEmpty) _head('고른 나라'),
      ...first.map(_row),
      if (seen.isNotEmpty) _head('다녀온 나라'),
      ...seen.map(_row),
      if (rest.isNotEmpty && (first.isNotEmpty || seen.isNotEmpty)) _head('다른 나라'),
      ...rest.map(_row),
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
            Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.paddingOf(context).bottom),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              width: double.infinity,
              child: FilledButton(
                key: const Key('country-done'),
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                child: Text(
                  widget.picked.isEmpty ? '모든 나라 보기' : '나라 ${widget.picked.length}곳 보기',
                  style: const TextStyle(fontFamily: 'Pretendard', fontSize: 16, fontWeight: FontWeight.w700),
                ),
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

  /// 체크를 모두 풀고 바로 닫는다.
  Widget _all() {
    final on = widget.picked.isEmpty;
    return InkWell(
      key: const Key('country-all'),
      onTap: () {
        widget.picked.clear();
        Navigator.pop(context);
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(
          children: [
            Expanded(
              child: Text('모든 나라', style: TextStyle(fontSize: 16, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
            ),
            if (on) Icon(Icons.check, size: 22, color: AppColors.tint),
          ],
        ),
      ),
    );
  }

  Widget _row(CountryRow r) {
    final on = widget.picked.contains(r.code);
    return Semantics(
      checked: on,
      child: InkWell(
        key: Key('country-${r.code}'),
        onTap: () => setState(() => on ? widget.picked.remove(r.code) : widget.picked.add(r.code)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  r.name,
                  style: TextStyle(fontSize: 16, fontWeight: on || r.visited ? FontWeight.w700 : FontWeight.w500),
                ),
              ),
              if (r.total > 1)
                Text.rich(
                  TextSpan(
                    children: [
                      if (r.visited) ...[
                        TextSpan(
                          text: commas(r.seen),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const TextSpan(text: ' / '),
                      ],
                      TextSpan(text: commas(r.total)),
                    ],
                  ),
                  style: TextStyle(fontSize: 15, color: AppColors.ink),
                ),
              const SizedBox(width: 14),
              // 여럿을 고를 수 있음이 보이게 빈 칸도 네모로 그린다.
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: on ? AppColors.tint : null,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: on ? AppColors.tint : AppColors.groupEdge, width: 1.6),
                ),
                child: on ? Icon(Icons.check, size: 17, color: AppColors.onTint) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
