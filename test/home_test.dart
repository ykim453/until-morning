import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morning/main.dart';
import 'package:morning/plan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> state;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var opened = '';
  setUp(() {
    final wake = DateTime.now().add(const Duration(hours: 7));
    state = {
      'level': 40,
      'connected': false,
      'notify': true,
      'exact': true,
      'muted': false,
      'full': true,
      'ringing': false,
      'lastHour': wake.hour,
      'lastMinute': wake.minute,
      'lastPlan': -1,
      'at': 0,
      'active': '{}',
      'history': '[]',
    };
    messenger.setMockMethodCallHandler(bridge, (call) async {
      switch (call.method) {
        case 'state':
          return state;
        case 'settings':
          opened = call.arguments as String;
          return null;
        case 'save':
          final a = call.arguments as Map;
          state['at'] = a['at'];
          state['lastPlan'] = a['plan'];
          state['active'] = jsonEncode({
            'start': DateTime.now().millisecondsSinceEpoch,
          });
          return true;
        case 'cancel':
          state['at'] = 0;
          return null;
        case 'dismiss':
          state['ringing'] = false;
          return null;
        default:
          throw UnimplementedError(call.method);
      }
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(bridge, null));
  Future<void> launch(
    WidgetTester t, {
    double width = 380,
    double height = 800,
  }) async {
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const MorningApp());
    await t.pumpAndSettle();
  }

  testWidgets('방전 경고 후 영상 계획을 바꾸고 알람을 예약하고 해제한다', (t) async {
    await launch(t);
    expect(find.textContaining('방전 예상'), findsOneWidget);
    await t.tap(find.textContaining('알람 맞추기'));
    await t.pumpAndSettle();
    expect(find.text('그래도 예약'), findsOneWidget);
    await t.tap(find.text('돌아가기'));
    await t.pumpAndSettle();
    await t.tap(find.text('30분'));
    await t.pumpAndSettle();
    expect(find.textContaining('방전 예상'), findsNothing);
    await t.tap(find.textContaining('알람 맞추기'));
    await t.pumpAndSettle();
    expect(state['lastPlan'], 30);
    expect(state['at'], greaterThan(0));
    expect(find.text('기상 알람 켜짐'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.tap(find.text('알람 해제'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('알람 해제'),
      ),
    );
    await t.pumpAndSettle();
    expect(state['at'], 0);
  });

  testWidgets('정확한 알람 권한이 없으면 설정으로 연결한다', (t) async {
    state['exact'] = false;
    await launch(t, width: 320, height: 570);
    await t.tap(find.text('정확한 알람 허용하기'));
    expect(opened, 'exact');
    expect(state['at'], 0);
  });

  testWidgets('소리 끄기는 알림 권한보다 우선한다', (t) async {
    state['notify'] = false;
    state['ringing'] = true;
    await launch(t);
    await t.tap(find.text('알람 끄기'));
    await t.pumpAndSettle();
    expect(find.text('알림 허용하기'), findsOneWidget);
  });

  testWidgets('영상 재생 종료 시각을 분 단위로 선택할 수 있다', (t) async {
    await launch(t);
    await t.tap(find.text('직접 입력'));
    await t.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    await t.tap(find.byType(Slider));
    await t.pumpAndSettle();
    await t.tap(find.text('예측에 적용'));
    await t.pumpAndSettle();
    expect(find.text('직접 입력'), findsNothing);
  });

  test('저장된 시청 계획은 이미 재생한 시간을 뺀다', () {
    final now = DateTime(2026, 1, 1, 1);
    state['at'] = now.add(const Duration(hours: 5)).millisecondsSinceEpoch;
    state['lastPlan'] = 60;
    state['active'] = jsonEncode({
      'start': now.subtract(const Duration(minutes: 25)).millisecondsSinceEpoch,
    });
    expect(Device(state).remainingPlan(now), 35);
    expect(
      Device(state).remainingPlan(now.add(const Duration(minutes: 40))),
      0,
    );
  });
}
