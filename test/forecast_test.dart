import 'package:flutter_test/flutter_test.dart';
import 'package:morning/forecast.dart';

void main() {
  const defaults = Rates();

  group('배터리 예측', () {
    test('40%에서 7시간 재생하면 6시간 40분에 방전된다', () {
      final result = forecast(40, 420, 420, defaults);
      expect(result.remaining, 0);
      expect(result.emptyAfterMinutes, 400);
      expect(result.maxVideoMinutes, 276);
      expect(forecast(40, 420, 30, defaults).remaining, 30);
      expect(forecast(40, 420, 60, defaults).remaining, 28);
      expect(forecast(40, 420, 0, defaults).remaining, 33);
    });

    test('영상이 끝난 뒤에는 대기 소모량으로 방전 시각을 구한다', () {
      final result = forecast(8, 240, 60, defaults);
      expect(result.emptyAfterMinutes, 180);
      expect(result.maxVideoMinutes, isNull);
      expect(forecast(7, 120, 60, defaults).emptyAfterMinutes, 120);
      expect(forecast(6, 120, 60, defaults).emptyAfterMinutes, 60);
    });

    test('1% 미만과 실제 방전을 구분한다', () {
      final result = forecast(1, 59, 0, defaults);
      expect(result.remaining, 0);
      expect(result.emptyAfterMinutes, isNull);
      expect(forecast(1, 60, 0, defaults).emptyAfterMinutes, 60);
      expect(forecast(0, 60, 0, defaults).emptyAfterMinutes, 0);
    });

    test('10% 확보 불가, 재생 불가, 전 시간 재생 가능을 구분한다', () {
      expect(forecast(16, 420, 0, defaults).maxVideoMinutes, isNull);
      expect(forecast(17, 420, 0, defaults).maxVideoMinutes, 0);
      expect(forecast(52, 420, 0, defaults).maxVideoMinutes, 420);
      const decimal = Rates(video: 1.1, idle: 0.1);
      final result = forecast(12, 600, 60, decimal);
      expect(result.remaining, 10);
      expect(result.maxVideoMinutes, 60);
    });

    test('음수, 초과 입력과 길이가 없는 구간을 제한한다', () {
      expect(forecast(-1, 40, 20, defaults).remaining, 0);
      expect(forecast(110, 0, 30, defaults).remaining, 100);
      expect(forecast(15, -1, 30, defaults).maxVideoMinutes, 0);
      expect(forecast(70, 60, -1, defaults).remaining, 69);
      expect(forecast(70, 60, 500, defaults).remaining, 64);
    });

    test('역산한 시간까지는 10%가 남고 1분 더 재생하면 기준 미만이다', () {
      for (final rates in const [
        defaults,
        Rates(video: 7.4, idle: 1.2),
        Rates(video: 2, idle: 2),
        Rates(idle: 0),
      ]) {
        for (final total in [0, 1, 37, 60, 420, 803, 1440]) {
          for (var level = 0; level <= 100; level++) {
            final base = forecast(level, total, 0, rates);
            final max = base.maxVideoMinutes;
            if (max == null) {
              expect(base.remaining, lessThan(reservePercent));
              continue;
            }
            expect(max, inInclusiveRange(0, total));
            expect(
              forecast(level, total, max, rates).remaining,
              greaterThanOrEqualTo(reservePercent),
            );
            if (max < total) {
              expect(
                forecast(level, total, max + 1, rates).remaining,
                lessThan(reservePercent),
              );
            }
          }
        }
      }
    });
  });

  group('다음 기상 시각', () {
    test('같은 날 1초 뒤의 알람은 오늘, 현재 시각은 내일로 정한다', () {
      final alarm = DateTime(2026, 12, 15, 7);
      expect(nextWake(alarm.subtract(const Duration(seconds: 1)), 7, 0), alarm);
      expect(nextWake(alarm, 7, 0), DateTime(2026, 12, 16, 7));
      expect(
        nextWake(DateTime(2026, 12, 15, 7, 0, 1), 7, 0),
        DateTime(2026, 12, 16, 7),
      );
    });

    test('윤일과 연말 자정을 넘겨도 연월일과 시간대를 유지한다', () {
      expect(
        nextWake(DateTime(2028, 2, 28, 23, 59), 0, 1),
        DateTime(2028, 2, 29, 0, 1),
      );
      expect(
        nextWake(DateTime.utc(2026, 12, 31, 23), 0, 0),
        DateTime.utc(2027, 1, 1),
      );
    });

    test('유효하지 않은 시각을 다른 날짜로 자동 변환하지 않는다', () {
      expect(() => nextWake(DateTime(2026), 24, 0), throwsRangeError);
      expect(() => nextWake(DateTime(2026), 6, -1), throwsRangeError);
    });
  });

  group('사용 패턴 학습', () {
    test('기록이 없거나 너무 짧은 구간, 충전, 이상값은 학습하지 않는다', () {
      final rates = learnRates(const [
        Observation(drop: 2, videoMinutes: 20, idleMinutes: 0),
        Observation(drop: -10, videoMinutes: 0, idleMinutes: 300),
        Observation(drop: 0, videoMinutes: 0, idleMinutes: 450),
        Observation(drop: 50, videoMinutes: 60, idleMinutes: 0),
        Observation(drop: 4, videoMinutes: -10, idleMinutes: 200),
        Observation(drop: 80, videoMinutes: 0, idleMinutes: 3000),
      ]);
      expect(learnRates([]).video, defaults.video);
      expect(rates.video, defaults.video);
      expect(rates.idle, defaults.idle);
    });

    test('대기 기록만 있을 때 영상 기본값을 유지하고 점진적으로 조정한다', () {
      const night = Observation(drop: 16, videoMinutes: 0, idleMinutes: 480);
      final one = learnRates([night]);
      final many = learnRates(List.filled(8, night));
      expect(one.idle, greaterThan(1));
      expect(one.idle, lessThan(many.idle));
      expect(many.idle, closeTo(2, 0.1));
      expect(many.video, defaults.video);
    });

    test('서로 다른 비율의 혼합 기록에서 두 상태의 소모량을 분리한다', () {
      final rates = learnRates([
        for (var i = 0; i < 6; i++) ...const [
          Observation(drop: 22, videoMinutes: 60, idleMinutes: 420),
          Observation(drop: 58, videoMinutes: 420, idleMinutes: 60),
        ],
      ]);
      expect(rates.video, closeTo(8, 0.2));
      expect(rates.idle, closeTo(2, 0.2));
    });

    test('한 번의 비정상적인 밤이 반복 관측을 덮어쓰지 않는다', () {
      const typical = Observation(drop: 8, videoMinutes: 0, idleMinutes: 480);
      const unusual = Observation(drop: 96, videoMinutes: 0, idleMinutes: 480);
      final rates = learnRates([...List.filled(8, typical), unusual]);
      expect(rates.idle, inInclusiveRange(1.0, 1.2));
    });
  });
}
