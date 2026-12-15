import 'dart:math' as math;

/// 영상 시청 가능 시간은 이 잔량을 기상 시점에 남기는 기준이다.
const int reservePercent = 10;

/// 한 시간에 사용하는 배터리 잔량의 퍼센트포인트(%p).
class Rates {
  const Rates({this.video = 6.0, this.idle = 1.0});

  final double video;
  final double idle;
}

class Forecast {
  const Forecast({
    required this.remaining,
    required this.emptyAfterMinutes,
    required this.maxVideoMinutes,
  });

  /// 소수점을 버린 예상 잔량. 1% 미만이면 방전 전에도 0이다.
  final int remaining;

  /// 실제로 알람 시각까지 방전될 때만 값이 있다.
  final int? emptyAfterMinutes;

  /// 대기 상태로만 두어도 기준 잔량을 확보할 수 없으면 null이다.
  final int? maxVideoMinutes;
}

/// 영상을 먼저 재생하고 남은 시간 동안 대기 상태에 들어간다고 가정한다.
Forecast forecast(int level, int minutes, int videoMinutes, Rates rates) {
  final total = math.max(0, minutes);
  final play = videoMinutes.clamp(0, total);
  const defaults = Rates();
  final idle = rates.idle.isFinite && rates.idle >= 0
      ? rates.idle
      : defaults.idle;
  final video = math.max(
    idle,
    rates.video.isFinite && rates.video > 0 ? rates.video : defaults.video,
  );

  // 중간에 정수로 반올림하지 않고 모든 계산을 %p × 분 단위로 유지한다.
  const epsilon = 1e-9;
  final capacity = level.clamp(0, 100) * 60;
  final afterVideo = capacity - play * video;
  final balance = afterVideo - (total - play) * idle;
  int? empty;
  if (balance <= epsilon) {
    final when = afterVideo <= epsilon
        ? capacity / video
        : play + afterVideo / idle;
    empty = (when + epsilon).floor().clamp(0, total);
  }

  final budget = capacity - reservePercent * 60 - total * idle;
  int? maximum;
  if (budget >= -epsilon) {
    final premium = video - idle;
    maximum = budget + epsilon >= total * premium
        ? total
        : (budget / premium + epsilon).floor().clamp(0, total);
  }

  return Forecast(
    remaining: (balance / 60 + epsilon).floor().clamp(0, 100),
    emptyAfterMinutes: empty,
    maxVideoMinutes: maximum,
  );
}

/// 현재 시각과 같거나 지난 시각은 다음 날로 넘긴다.
DateTime nextWake(DateTime now, int hour, int minute) {
  RangeError.checkValueInInterval(hour, 0, 23, 'hour');
  RangeError.checkValueInInterval(minute, 0, 59, 'minute');
  // 24시간을 더하면 일광 절약 시간 전환일에 알람이 한 시간 어긋날 수 있다.
  DateTime onDay(int day) => now.isUtc
      ? DateTime.utc(now.year, now.month, day, hour, minute)
      : DateTime(now.year, now.month, day, hour, minute);
  final today = onDay(now.day);
  return today.isAfter(now) ? today : onDay(now.day + 1);
}

/// 충전하지 않은 구간에서 관측한 잔량 감소량과 각 상태의 소요 시간.
class Observation {
  const Observation({
    required this.drop,
    required this.videoMinutes,
    required this.idleMinutes,
  });

  final int drop;
  final int videoMinutes;
  final int idleMinutes;
}

/// 혼합 구간의 시간당 소모량을 두 상태의 시간 비율로 설명하는 가중 회귀.
/// 관측이 부족하면 기본값을 유지하고, 큰 오차 한 건의 영향은 줄인다.
Rates learnRates(List<Observation> observations) {
  const prior = Rates();
  if (observations.isEmpty) return prior;
  var rates = prior;
  for (var iteration = 0; iteration < 4; iteration++) {
    // 영상 2시간과 대기 6시간에 해당하는 기본값을 사전 관측으로 둔다.
    var vv = 2.0;
    var ii = 6.0;
    var vi = 0.0;
    var vy = vv * prior.video;
    var iy = ii * prior.idle;
    for (final sample in observations) {
      final time = sample.videoMinutes + sample.idleMinutes;
      if (sample.videoMinutes < 0 ||
          sample.idleMinutes < 0 ||
          sample.drop <= 0 ||
          sample.drop > 100 ||
          time < 30 ||
          time > 1500) {
        continue;
      }
      final hours = time / 60;
      final observed = sample.drop / hours;
      if (observed > 30) continue;

      final v = sample.videoMinutes / time;
      final i = sample.idleMinutes / time;
      final error = (observed - v * rates.video - i * rates.idle).abs();
      // Huber 가중치를 사용해 장시간의 이상 관측이 전체 예측을 지배하지 않게 한다.
      final limit = 1.5 + 2 * v;
      final weight = hours * (error > limit ? limit / error : 1.0);
      vv += weight * v * v;
      ii += weight * i * i;
      vi += weight * v * i;
      vy += weight * v * observed;
      iy += weight * i * observed;
    }
    final determinant = vv * ii - vi * vi;
    final idle = ((iy * vv - vy * vi) / determinant).clamp(0.2, 10.0);
    final video = ((vy * ii - iy * vi) / determinant).clamp(1.0, 30.0);
    rates = Rates(video: math.max(idle, video), idle: idle);
  }
  return rates;
}
