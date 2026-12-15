import 'package:flutter/material.dart';

import 'night.dart';

const _background = Color(0xFF101328);
const _card = Color(0xFF1C213C);
const _muted = Color(0xFFB6BAD3);
const _primary = Color(0xFFC7BCFF);
const _mint = Color(0xFF85E3CF);
const _warning = Color(0xFFFFB399);

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.entries, required this.onClear});

  final List<Map<String, dynamic>> entries;
  final Future<void> Function() onClear;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  bool _clearing = false;

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('기상 기록을 모두 삭제할까요?'),
        content: Text('기록 ${widget.entries.length}개를 삭제하면 되돌릴 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('전체 삭제', style: TextStyle(color: _warning)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    try {
      await widget.onClear();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _clearing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('삭제하지 못했어요. 다시 시도해 주세요.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        title: const Text(
          '기상 기록',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (entries.isNotEmpty)
            IconButton(
              tooltip: '전체 삭제',
              icon: const Icon(Icons.delete_outline_rounded, color: _muted),
              onPressed: _clearing ? null : _confirmClear,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: entries.isEmpty
                ? const _EmptyHistory()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    itemCount: entries.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                    itemBuilder: (_, index) => index == 0
                        ? _Summary(entries)
                        : _NightCard(entries[index - 1]),
                  ),
          ),
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 168,
              height: 158,
              child: OverflowBox(
                alignment: Alignment.centerRight,
                minWidth: 340,
                maxWidth: 340,
                minHeight: 174,
                maxHeight: 174,
                child: CustomPaint(painter: NightSky()),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '아직 기상 기록이 없어요',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '첫 알람이 울리면 예상했던 배터리 잔량과\n실제 잔량을 여기서 비교할 수 있어요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.entries);

  final List<Map<String, dynamic>> entries;

  @override
  Widget build(BuildContext context) {
    var total = 0;
    var count = 0;
    for (final entry in entries) {
      if (entry['connected'] == true) continue;
      total += ((entry['actual'] as int) - (entry['expected'] as int)).abs();
      count++;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (count > 0) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                const Text(
                  '평균 절대 오차',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
                Text(
                  '${(total / count).toStringAsFixed(1)}%p',
                  style: const TextStyle(
                    color: _primary,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '충전 감지 제외 · $count회',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          const Text(
            '영상 시간은 설정값이에요. 충전 연결은 알람을 설정할 때와 울릴 때만 확인해요.',
            style: TextStyle(color: _muted, height: 1.55, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _NightCard extends StatelessWidget {
  const _NightCard(this.entry);

  final Map<String, dynamic> entry;

  static String _time(DateTime date) =>
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  static String _duration(int minutes) {
    if (minutes < 60) return '$minutes분';
    final hours = '${minutes ~/ 60}시간';
    return minutes % 60 == 0 ? hours : '$hours ${minutes % 60}분';
  }

  @override
  Widget build(BuildContext context) {
    final at = DateTime.fromMillisecondsSinceEpoch(entry['at'] as int);
    final start = DateTime.fromMillisecondsSinceEpoch(entry['start'] as int);
    final expected = entry['expected'] as int;
    final actual = entry['actual'] as int;
    final error = actual - expected;
    final video = entry['video'] as int;
    final date =
        '${at.year}년 ${at.month}월 ${at.day}일 (${'월화수목금토일'[at.weekday - 1]})';
    final stats = [
      ('예상 잔량', '$expected%', _primary),
      ('실제 잔량', '$actual%', Colors.white),
      ('오차', '${error > 0 ? '+' : ''}$error%p', error < 0 ? _warning : _mint),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                date,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                _time(at),
                style: const TextStyle(
                  color: _muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth <
                  12 * MediaQuery.textScalerOf(context).scale(21);
              final items = <Widget>[];
              for (final (label, value, color) in stats) {
                final title = Text(
                  label,
                  style: const TextStyle(color: _muted, fontSize: 13),
                );
                final number = FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: color,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
                items.add(
                  compact
                      ? Row(
                          children: [
                            Flexible(child: title),
                            const SizedBox(width: 8),
                            Expanded(child: number),
                          ],
                        )
                      : Expanded(child: Column(children: [title, number])),
                );
              }
              return compact ? Column(children: items) : Row(children: items);
            },
          ),
          const Divider(color: Color(0xFF343955), height: 28),
          Text(
            '${_time(start)} 시작 · ${entry['level']}% · ${video == 0 ? '영상 없이 대기' : '영상 ${_duration(video)}'}',
            style: const TextStyle(color: _muted, fontSize: 13, height: 1.5),
          ),
          if (entry['connected'] == true)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '충전 연결 감지 · 평균에서 제외',
                style: TextStyle(color: _warning, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}
