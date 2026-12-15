import 'package:flutter/material.dart';
import 'night.dart';
import 'plan.dart';
import 'forecast.dart';

const bg = Color(0xff101328),
    surface = Color(0xff1c213c),
    ink = Color(0xfff7f6ff),
    lavender = Color(0xffc7bcff),
    muted = Color(0xffb6bad3),
    mint = Color(0xff85e3cf),
    warning = Color(0xffffb399);
const caption = TextStyle(fontSize: 13, color: muted, height: 1.45);
const label = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink);
const gap = SizedBox(height: 14);
const corners = BorderRadius.all(Radius.circular(24));

class PredictionCard extends StatelessWidget {
  const PredictionCard(this.plan, {super.key});
  final Plan plan;
  @override
  Widget build(BuildContext context) {
    final f = plan.result;
    final critical = f.emptyAfterMinutes != null;
    final bad = plan.danger;
    final color = bad ? warning : mint;
    final title = critical
        ? '약 ${plan.emptyTime} 방전 예상'
        : bad
        ? '배터리가 부족해요'
        : '아침까지 여유 있어요';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bad
              ? const [Color(0xff522f50), Color(0xff352748), Color(0xff282343)]
              : const [Color(0xff41417e), Color(0xff312d60), Color(0xff252345)],
        ),
      ),
      child: CustomPaint(
        painter: const NightSky(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FractionallySizedBox(
                widthFactor: .60,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${clock(plan.wake)} 예상 잔량',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xffe0def9),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              FractionallySizedBox(
                widthFactor: .55,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: f.remaining == 0 && !critical
                              ? '<1'
                              : '${f.remaining}',
                          style: const TextStyle(
                            fontSize: 60,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -2.5,
                            height: 1.05,
                          ),
                        ),
                        const TextSpan(
                          text: '%',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(color: ink),
                  ),
                ),
              ),
              const SizedBox(height: 19),
              Row(
                children: [
                  Icon(
                    bad
                        ? Icons.warning_amber_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 19,
                    color: color,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                plan.limitText,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xffece9ff),
                  height: 1.4,
                ),
              ),
              if (plan.device.plugged) ...[
                const SizedBox(height: 5),
                const Text('전원 연결 중 · 지금 분리할 경우의 예상치예요.', style: caption),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class WakeTile extends StatelessWidget {
  const WakeTile(this.plan, this.onTap, {super.key, required this.active});
  final Plan plan;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: surface,
    borderRadius: corners,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(19, 16, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        active ? Icons.alarm_on_rounded : Icons.alarm_rounded,
                        size: 18,
                        color: active ? mint : lavender,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          active ? '기상 알람 켜짐' : '기상 알람',
                          style: TextStyle(
                            fontSize: 14,
                            color: active ? mint : muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 11,
                    children: [
                      Text(
                        clock(plan.wake),
                        style: const TextStyle(
                          fontSize: 35,
                          letterSpacing: -1.3,
                          fontWeight: FontWeight.bold,
                          height: 1.16,
                        ),
                      ),
                      Text(
                        '${plan.day} · ${duration(plan.minutes)} 후',
                        style: caption,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const CircleAvatar(
              radius: 20,
              backgroundColor: Color(0xff303453),
              child: Icon(Icons.edit_outlined, size: 19, color: lavender),
            ),
          ],
        ),
      ),
    ),
  );
}

class PlaybackCard extends StatelessWidget {
  const PlaybackCard(this.plan, this.onChange, {super.key});
  final Plan plan;
  final ValueChanged<int> onChange;

  String estimate(int value) {
    final f = plan.predict(value < 0 ? plan.minutes : value);
    if (f.emptyAfterMinutes != null) return '방전';
    return f.remaining == 0 ? '<1%' : '${f.remaining}%';
  }

  @override
  Widget build(BuildContext context) {
    const options = {0: '안 봄', 30: '30분', 60: '1시간', -1: '계속'};
    final custom = !options.containsKey(plan.choice);
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 11, 17, 16),
      decoration: const BoxDecoration(borderRadius: corners, color: surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.play_circle_outline_rounded,
                color: lavender,
                size: 20,
              ),
              const SizedBox(width: 7),
              const Expanded(child: Text('영상 재생 시간', style: label)),
              TextButton(
                onPressed: () => pickDuration(context),
                child: Text(
                  custom ? duration(plan.video) : '직접 입력',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, box) {
              final cols =
                  box.maxWidth < 237 ||
                      MediaQuery.textScalerOf(context).scale(14) > 18
                  ? 2
                  : 4;
              return Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final item in options.entries)
                    SizedBox(
                      width: (box.maxWidth - 7 * (cols - 1)) / cols,
                      child: option(item.key, item.value),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          const Text(
            '예측에만 사용해요. 자동 종료는 유튜브에서 취침 타이머를 따로 설정해 주세요.',
            style: caption,
          ),
        ],
      ),
    );
  }

  Widget option(int value, String name) {
    final selected = value == plan.choice;
    final fg = selected ? bg : ink;
    final subtitle = estimate(value);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        borderRadius: BorderRadius.circular(15),
        color: selected ? lavender : const Color(0xff2a304e),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => onChange(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
            child: Column(
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    color: fg,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: selected
                        ? const Color(0xff39365d)
                        : subtitle == '방전'
                        ? warning
                        : muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> pickDuration(BuildContext context) async {
    var value = plan.video;
    final result = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 5, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('영상 재생 시간', style: label),
                const SizedBox(height: 16),
                Text(
                  duration(value),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: value == 0
                          ? null
                          : () => change(() => value--),
                      tooltip: '1분 줄이기',
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Expanded(
                      child: Slider(
                        min: 0,
                        max: plan.minutes.toDouble(),
                        value: value.toDouble(),
                        onChanged: (v) => change(() => value = v.round()),
                      ),
                    ),
                    IconButton(
                      onPressed: value == plan.minutes
                          ? null
                          : () => change(() => value++),
                      tooltip: '1분 늘리기',
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                Text(
                  '기상 시 예상 잔량  ${estimate(value)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: mint, fontSize: 16),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: () => Navigator.pop(context, value),
                  child: const Text('예측에 적용'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null) onChange(result);
  }
}

Future<void> showDetails(
  BuildContext context,
  Plan plan,
  void Function(String) settings,
) {
  final d = plan.device;
  final rates = plan.rates;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '어떻게 예측하나요?',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            gap,
            Text(
              '영상 재생 시 시간당 ${rates.video.toStringAsFixed(1)}%p, 대기 시 ${rates.idle.toStringAsFixed(1)}%p 소모로 계산해요. 시청을 마치면 화면이 꺼진다고 가정해요.',
            ),
            gap,
            Text(
              d.observations.isEmpty
                  ? '아직 기록이 부족해 기본값을 사용해요.'
                  : '최근 기상 기록 중 ${d.observations.length}건을 반영했어요.',
              style: const TextStyle(color: mint),
            ),
            const SizedBox(height: 7),
            const Text(
              '30분 이상 지난 기록에서 설정한 시청 시간과 실제 배터리 감소량을 활용해요. 시작이나 끝에 충전기를 연결한 기록은 제외해요. 중간 충전, 밝기, 다른 앱 사용에 따라 오차가 생길 수 있어요.',
              style: caption,
            ),
            gap,
            const Divider(),
            gap,
            const Text('기상 알람', style: label),
            gap,
            const Text(
              '한 번에 한 개만 예약해요. 알람이 울리면 최대 5분 동안 소리와 진동이 이어져요. 휴대폰이 꺼지거나 앱을 강제 종료하면 울리지 않을 수 있어요.',
              style: caption,
            ),
            const SizedBox(height: 8),
            for (final item in <(String, String, bool)>[
              ('notify', '알림', d.notify),
              ('exact', '알람 및 리마인더', d.exact),
              ('full', '잠금 화면 전체 알림', d.full),
              ('sound', '알람 소리', !d.muted),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.$2),
                trailing: Icon(
                  item.$3 ? Icons.check_circle_outline : Icons.error_outline,
                  color: item.$3 ? mint : warning,
                ),
                onTap: item.$3 && item.$1 != 'sound'
                    ? null
                    : () {
                        Navigator.pop(c);
                        settings(item.$1);
                      },
              ),
          ],
        ),
      ),
    ),
  );
}

String reserveMessage(Forecast f) => f.emptyAfterMinutes != null
    ? '기상 전에 배터리가 다 닳으면 알람이 울리지 않아요. 충전기를 연결해 주세요.'
    : '기상 시 배터리가 10% 미만일 수 있어요. 영상을 줄이거나 충전기를 연결해 주세요.';
