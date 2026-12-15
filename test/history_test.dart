import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morning/history.dart';

void main() {
  final night = <String, dynamic>{
    'at': DateTime(2026, 12, 15, 7).millisecondsSinceEpoch,
    'start': DateTime(2026, 12, 14, 23, 50).millisecondsSinceEpoch,
    'level': 45,
    'expected': 28,
    'actual': 23,
    'video': 90,
    'connected': false,
  };
  final charged = <String, dynamic>{
    ...night,
    'connected': true,
    'expected': 0,
    'actual': 100,
  };

  Future<void> openHistory(
    WidgetTester tester,
    List<Map<String, dynamic>> entries, {
    Future<void> Function()? clear,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Scaffold(body: Text('알람')),
        initialRoute: '/history',
        routes: {
          '/history': (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: HistoryPage(entries: entries, onClear: clear ?? () async {}),
          ),
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('비어 있는 기록 화면은 삭제 버튼 없이 첫 사용을 안내한다', (tester) async {
    await openHistory(tester, []);
    expect(find.text('아직 기상 기록이 없어요'), findsOneWidget);
    expect(find.byTooltip('전체 삭제'), findsNothing);
  });

  testWidgets('실제 잔량에서 예상 잔량을 뺀 오차를 표시하고 충전 기록은 평균에서 제외한다', (tester) async {
    await openHistory(tester, [night, charged]);
    expect(find.text('2026년 12월 15일 (화)'), findsNWidgets(2));
    expect(find.text('07:00'), findsNWidgets(2));
    expect(find.text('23:50 시작 · 45% · 영상 1시간 30분'), findsNWidgets(2));
    expect(find.text('-5%p'), findsOneWidget);
    expect(find.text('+100%p'), findsOneWidget);
    expect(find.text('5.0%p'), findsOneWidget);
    expect(find.text('충전 연결 감지 · 평균에서 제외'), findsOneWidget);
  });

  testWidgets('좁은 화면에서도 큰 글자로 기록을 볼 수 있다', (tester) async {
    tester.view.physicalSize = const Size(320, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openHistory(tester, [charged], scale: 2);
    expect(find.text('평균 절대 오차'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('전체 삭제를 확인해야만 기록이 삭제되고 이전 화면으로 돌아간다', (tester) async {
    var calls = 0;
    await openHistory(
      tester,
      [night],
      clear: () async {
        calls++;
      },
    );
    await tester.tap(find.byTooltip('전체 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.byTooltip('전체 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전체 삭제'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('알람'), findsOneWidget);
  });
}
