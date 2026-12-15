import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'forecast.dart';

const bridge = MethodChannel('morning/alarm');

String clock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
String duration(int minutes) => switch (minutes) {
  < 60 => '$minutes분',
  _ when minutes % 60 == 0 => '${minutes ~/ 60}시간',
  _ => '${minutes ~/ 60}시간 ${minutes % 60}분',
};

class Device {
  Device(Map<dynamic, dynamic> data)
    : level = data['level'] as int,
      plugged = data['connected'] == true,
      exact = data['exact'] == true,
      notify = data['notify'] == true,
      full = data['full'] == true,
      muted = data['muted'] == true,
      ringing = data['ringing'] == true,
      hour = data['lastHour'] as int,
      minute = data['lastMinute'] as int,
      choice = data['lastPlan'] as int,
      at = data['at'] as int,
      active = jsonDecode(data['active'] as String) as Map<String, dynamic>,
      history = (jsonDecode(data['history'] as String) as List)
          .cast<Map<String, dynamic>>();

  final int level, hour, minute, choice, at;
  final bool plugged, exact, notify, full, muted, ringing;
  final Map<String, dynamic> active;
  final List<Map<String, dynamic>> history;
  bool get scheduled => at > 0;
  DateTime get wake => DateTime.fromMillisecondsSinceEpoch(at);
  static Future<Device> read() async =>
      Device((await bridge.invokeMapMethod('state'))!);

  List<Observation> get observations {
    final valid = <Observation>[];
    for (final h in history) {
      if (h['connected'] != false) continue;
      final time = ((h['at'] as int) - (h['start'] as int)) ~/ 60000;
      final drop = (h['level'] as int) - (h['actual'] as int);
      if (time < 30 || time > 1500 || drop <= 0 || drop * 60 > time * 30) {
        continue;
      }
      final video = (h['video'] as int).clamp(0, time);
      valid.add(
        Observation(drop: drop, videoMinutes: video, idleMinutes: time - video),
      );
    }
    return valid;
  }

  // Negative means keeping the video on until the alarm.
  int remainingPlan(DateTime now) {
    if (!scheduled || choice < 0 || active['start'] == null) return choice;
    final elapsed =
        (now.millisecondsSinceEpoch - (active['start'] as int)) ~/ 60000;
    return (choice - elapsed).clamp(0, choice);
  }
}

class Plan {
  Plan(this.device, this.now, this.wake, this.choice) {
    minutes = math.max(1, (wake.difference(now).inMilliseconds / 60000).ceil());
    video = choice < 0 ? minutes : math.min(choice, minutes);
    rates = learnRates(device.observations);
    result = predict(video);
  }
  final Device device;
  final DateTime now, wake;
  final int choice;
  late final int minutes, video;
  late final Rates rates;
  late final Forecast result;
  Forecast predict(int play) => forecast(device.level, minutes, play, rates);
  bool get danger => result.remaining < reservePercent;
  String get day => now.day == wake.day ? '오늘' : '내일';
  String get emptyTime =>
      clock(now.add(Duration(minutes: result.emptyAfterMinutes ?? 0)));
  String get limitText {
    final limit = result.maxVideoMinutes;
    if (limit == null) return '영상을 꺼도 10% 미만이에요. 충전해 주세요.';
    if (limit == 0) return '10%를 남기려면 지금 영상을 꺼 주세요.';
    if (limit == minutes) return '계속 재생해도 10% 이상 남을 것 같아요.';
    return '10%를 남기려면 최대 ${duration(limit)} 시청';
  }

  Map<String, int> get arguments => {
    'at': wake.millisecondsSinceEpoch,
    'video': video,
    'expected': result.remaining,
    'hour': wake.hour,
    'minute': wake.minute,
    'plan': choice,
  };
}
