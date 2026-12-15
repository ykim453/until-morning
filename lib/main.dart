import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'forecast.dart';
import 'history.dart';
import 'plan.dart';
import 'widgets.dart';

void main() => runApp(const MorningApp());

class MorningApp extends StatelessWidget {
  const MorningApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '아침까지',
    debugShowCheckedModeBanner: false,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('ko', 'KR')],
    locale: const Locale('ko', 'KR'),
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: lavender,
        brightness: Brightness.dark,
        surface: surface,
        primary: lavender,
        onPrimary: bg,
        onSurface: ink,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          backgroundColor: lavender,
          foregroundColor: bg,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
    ),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  Timer? timer;
  Device? device;
  String? error;
  var time = const TimeOfDay(hour: 7, minute: 0);
  var choice = -1;
  bool edited = false, busy = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    bridge.setMethodCallHandler((call) async {
      if (call.method == 'refresh') await read();
    });
    tick();
  }

  void tick() {
    timer?.cancel();
    read();
    timer = Timer.periodic(const Duration(seconds: 15), (_) => read());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      tick();
    } else {
      timer?.cancel();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    bridge.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> read({bool reset = false}) async {
    final id = ++revision;
    try {
      final fresh = await Device.read();
      if (!mounted || id != revision) return;
      setState(() {
        if (device == null || reset || fresh.at != device?.at) {
          time = fresh.scheduled
              ? TimeOfDay.fromDateTime(fresh.wake)
              : TimeOfDay(hour: fresh.hour, minute: fresh.minute);
          choice = fresh.choice;
          edited = false;
        }
        device = fresh;
        error = null;
      });
    } catch (_) {
      if (mounted && id == revision) {
        setState(() => error = '휴대폰 정보를 불러오지 못했어요.');
      }
    }
  }

  Plan current(Device d) {
    final now = DateTime.now();
    final original = d.scheduled && !edited;
    return Plan(
      d,
      now,
      original ? d.wake : nextWake(now, time.hour, time.minute),
      original ? d.remainingPlan(now) : choice,
    );
  }

  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      message('처리하지 못했어요. 권한과 알람 설정을 확인해 주세요.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> settings(String kind) async {
    try {
      await bridge.invokeMethod('settings', kind);
    } catch (_) {
      message('휴대폰 설정에서 아침까지의 권한을 확인해 주세요.');
    }
  }

  Future<void> changeTime(Plan p) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(p.wake),
      helpText: '기상 시각 선택',
      confirmText: '적용',
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (!edited && p.device.scheduled) choice = p.choice;
      edited = true;
      time = selected;
    });
  }

  Future<bool> confirm(String title, String body, String action) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('돌아가기'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> schedule(Plan shown) => perform(() async {
    final d = await Device.read();
    if (!mounted) return;
    if (!d.notify || !d.exact) {
      await read();
      return;
    }
    if (d.level < 0 ||
        d.ringing ||
        d.at != shown.device.at ||
        !shown.wake.isAfter(DateTime.now())) {
      await read();
      message('시각이나 기기 상태가 바뀌었어요. 다시 확인해 주세요.');
      return;
    }
    final p = Plan(d, DateTime.now(), shown.wake, shown.choice);
    if ((p.danger && !d.plugged) || d.muted) {
      final body = [
        if (d.muted) '휴대폰 알람 음량이 0이에요. 소리 설정을 확인해 주세요.',
        if (p.danger && !d.plugged) reserveMessage(p.result),
      ].join('\n\n');
      if (!await confirm('알람을 확인해 주세요', body, '그래도 예약')) return;
    }
    if (!mounted) return;
    final ok = await bridge.invokeMethod<bool>('save', p.arguments);
    await read(reset: ok == true);
    message(
      ok == true
          ? '${p.day} ${clock(p.wake)}에 한 번 울려요.'
          : '예약하지 못했어요. 알람 권한과 시각을 확인해 주세요.',
    );
  });

  Future<void> cancel(Device d) => perform(() async {
    if (!await confirm(
      '알람을 해제할까요?',
      '${clock(d.wake)}에 울리도록 설정한 알람이 취소돼요.',
      '알람 해제',
    )) {
      return;
    }
    await bridge.invokeMethod('cancel');
    await read(reset: true);
    message('알람을 해제했어요.');
  });

  void history(Device d) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HistoryPage(
          entries: d.history,
          onClear: () async {
            await bridge.invokeMethod('clear');
            await read();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = device;
    if (d == null) {
      return Scaffold(
        body: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : TextButton(onPressed: read, child: Text('$error 다시 시도')),
        ),
      );
    }
    final p = current(d);
    final active = d.scheduled && !edited;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.nightlight_round,
                          color: Color(0xffffe3a1),
                          size: 23,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '아침까지',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -.8,
                              ),
                            ),
                          ),
                        ),
                        if (d.level >= 0) ...[
                          Icon(
                            d.plugged
                                ? Icons.battery_charging_full_rounded
                                : Icons.battery_std_rounded,
                            size: 18,
                            color: d.level < 15 ? warning : mint,
                          ),
                          Text(
                            ' ${d.level}%',
                            style: const TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: '기상 기록',
                          icon: const Icon(Icons.history_rounded),
                          onPressed: () => history(d),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 10),
                      children: [
                        if (error != null || d.level < 0)
                          TextButton(
                            onPressed: read,
                            child: const Text('배터리를 읽지 못했어요. 다시 시도'),
                          )
                        else
                          PredictionCard(p),
                        gap,
                        WakeTile(
                          p,
                          () => changeTime(p),
                          active: active && d.exact && d.notify,
                        ),
                        gap,
                        PlaybackCard(
                          p,
                          (v) => setState(() {
                            choice = v;
                            edited = true;
                          }),
                        ),
                        if (d.muted || !d.full)
                          TextButton.icon(
                            icon: const Icon(
                              Icons.warning_amber_rounded,
                              color: warning,
                              size: 18,
                            ),
                            onPressed: () =>
                                settings(d.muted ? 'sound' : 'full'),
                            label: Text(
                              d.muted
                                  ? '알람 음량이 0이에요 · 소리 설정'
                                  : '잠금 화면 전체 알림 허용하기',
                              style: const TextStyle(color: warning),
                            ),
                          ),
                        TextButton.icon(
                          onPressed: () => showDetails(context, p, settings),
                          icon: const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: muted,
                          ),
                          label: const Text('예측 기준과 알람 설정', style: caption),
                        ),
                      ],
                    ),
                  ),
                  if (d.scheduled && edited)
                    TextButton(
                      onPressed: () => read(reset: true),
                      child: Text('기존 ${clock(d.wake)} 알람 유지하기'),
                    ),
                  if (!d.ringing && d.scheduled && (!d.exact || !d.notify))
                    TextButton(
                      onPressed: () => cancel(d),
                      child: Text('이전 ${clock(d.wake)} 예약 해제'),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: button(p, active),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget button(Plan p, bool active) {
    final d = p.device;
    if (d.ringing) {
      return FilledButton(
        onPressed: () => perform(() async {
          await bridge.invokeMethod('dismiss');
          await read();
        }),
        child: const Text('알람 끄기'),
      );
    }
    if (!d.notify || !d.exact) {
      return FilledButton.icon(
        onPressed: () => settings(!d.notify ? 'notify' : 'exact'),
        icon: const Icon(Icons.notifications_active_outlined),
        label: Text(!d.notify ? '알림 허용하기' : '정확한 알람 허용하기'),
      );
    }
    if (active) {
      return FilledButton.icon(
        onPressed: busy ? null : () => cancel(d),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff322f55),
          foregroundColor: lavender,
        ),
        icon: const Icon(Icons.alarm_off_rounded),
        label: const Text('알람 해제'),
      );
    }
    return FilledButton.icon(
      onPressed: busy || d.level < 0 || error != null
          ? null
          : () => schedule(p),
      icon: const Icon(Icons.alarm_add_rounded),
      label: Text(d.scheduled ? '알람 변경 저장' : '${clock(p.wake)} 알람 맞추기'),
    );
  }
}
