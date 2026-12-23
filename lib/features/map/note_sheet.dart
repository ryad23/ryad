import 'package:material_ui/material_ui.dart';

import '../../core/storage/visit_note.dart';
import '../../core/theme/app_theme.dart';

/// 방문 날짜와 메모를 적는 창. 닫으면 적은 대로 저장된다.
class NoteSheet extends StatefulWidget {
  const NoteSheet({super.key, required this.title, required this.note, required this.onSave});

  final String title;
  final VisitNote note;
  final ValueChanged<VisitNote> onSave;

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late String _date = widget.note.date;
  late final _memo = TextEditingController(text: widget.note.memo);
  bool _open = false;

  /// 날짜를 바깥에서 바꿨을 때(오늘, 지우기) 돌림판을 새로 만든다.
  int _wheel = 0;

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  void _save() {
    final n = VisitNote(date: _date, memo: _memo.text.trim());
    if (n.date != widget.note.date || n.memo != widget.note.memo) widget.onSave(n);
  }

  static String _today() {
    final t = DateTime.now();
    return VisitNote.format(t.year, t.month, t.day);
  }

  @override
  Widget build(BuildContext context) {
    final has = _date.isNotEmpty;
    const label = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _save();
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.5),
              ),
              const SizedBox(height: 12),
              InkWell(
                key: const Key('note-date'),
                onTap: () => setState(() {
                  if (!has) {
                    _date = _today();
                    _wheel++;
                    _open = true;
                  } else {
                    _open = !_open;
                  }
                  FocusScope.of(context).unfocus();
                }),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: AppColors.line),
                      bottom: BorderSide(color: AppColors.line),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Text('방문 날짜', style: label),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          has ? VisitNote(date: _date).dateLabel : '고르기',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: has ? AppColors.ink : AppColors.tint,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(_open ? Icons.expand_less : Icons.expand_more, size: 22, color: AppColors.muted),
                    ],
                  ),
                ),
              ),
              if (_open && has) ...[
                _DateWheels(key: ValueKey(_wheel), date: _date, onChanged: (d) => setState(() => _date = d)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      key: const Key('note-today'),
                      onPressed: () => setState(() {
                        _date = _today();
                        _wheel++;
                      }),
                      child: const Text('오늘'),
                    ),
                    TextButton(
                      key: const Key('note-no-date'),
                      onPressed: () => setState(() {
                        _date = '';
                        _open = false;
                      }),
                      style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                      child: const Text('날짜 지우기'),
                    ),
                  ],
                ),
                Divider(color: AppColors.line, height: 1),
              ],
              const SizedBox(height: 14),
              const Text('메모', style: label),
              const SizedBox(height: 8),
              TextField(
                key: const Key('note-memo'),
                controller: _memo,
                minLines: 3,
                maxLines: 6,
                maxLength: 500,
                onTap: () => setState(() => _open = false),
                style: TextStyle(fontSize: 16, height: 1.45, color: AppColors.ink),
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.paper,
                  contentPadding: const EdgeInsets.all(14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: AppColors.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: AppColors.line),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('note-done'),
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: const Text('저장', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 연, 월, 일 돌림판. 오래된 여행은 월이나 일을 '모름'으로 둘 수 있다.
class _DateWheels extends StatefulWidget {
  const _DateWheels({super.key, required this.date, required this.onChanged});

  final String date;
  final ValueChanged<String> onChanged;

  @override
  State<_DateWheels> createState() => _DateWheelsState();
}

class _DateWheelsState extends State<_DateWheels> {
  static const _first = 1950;
  late final _last = DateTime.now().year;
  late int _y, _m, _d; // 월과 일의 0은 모름
  late final FixedExtentScrollController _yc, _mc, _dc;

  @override
  void initState() {
    super.initState();
    final p = widget.date.split('-').map(int.parse).toList();
    _y = p[0].clamp(_first, _last);
    _m = p.length > 1 ? p[1] : 0;
    _d = p.length > 2 ? p[2] : 0;
    _yc = FixedExtentScrollController(initialItem: _y - _first);
    _mc = FixedExtentScrollController(initialItem: _m);
    _dc = FixedExtentScrollController(initialItem: _d);
  }

  @override
  void dispose() {
    _yc.dispose();
    _mc.dispose();
    _dc.dispose();
    super.dispose();
  }

  int get _days => _m == 0 ? 0 : DateTime(_y, _m + 1, 0).day;

  void _set({int? y, int? m, int? d}) {
    setState(() {
      _y = y ?? _y;
      _m = m ?? _m;
      _d = (d ?? _d).clamp(0, _days);
    });
    widget.onChanged(VisitNote.format(_y, _m == 0 ? null : _m, _d == 0 ? null : _d));
  }

  Widget _wheel(
    String name,
    FixedExtentScrollController c,
    int count,
    int now,
    String Function(int) text,
    ValueChanged<int> f,
  ) => Expanded(
    child: Semantics(
      label: name,
      child: ListWheelScrollView.useDelegate(
        controller: c,
        itemExtent: 42,
        physics: const FixedExtentScrollPhysics(),
        diameterRatio: 2.4,
        onSelectedItemChanged: f,
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: count,
          builder: (_, i) => Center(
            child: Text(
              text(i),
              style: TextStyle(
                fontSize: 18,
                fontWeight: i == now ? FontWeight.w700 : FontWeight.w400,
                color: i == now ? AppColors.ink : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 176,
    child: Stack(
      children: [
        Center(
          child: Container(
            height: 42,
            decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(6)),
          ),
        ),
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Row(
            children: [
              _wheel('연', _yc, _last - _first + 1, _y - _first, (i) => '${_first + i}년', (i) => _set(y: _first + i)),
              _wheel('월', _mc, 13, _m, (i) => i == 0 ? '모름' : '$i월', (i) => _set(m: i)),
              _wheel('일', _dc, _days + 1, _d, (i) => i == 0 ? '모름' : '$i일', (i) => _set(d: i)),
            ],
          ),
        ),
      ],
    ),
  );
}
