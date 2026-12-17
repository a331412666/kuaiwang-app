import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usque/services/force_update_checker.dart';
import 'package:usque/services/pin_lock.dart';
import 'package:usque/widgets/startup_gate.dart';

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Widget _wrap(StartupGate gate) => MaterialApp(home: gate);

Future<void> _tapDigit(WidgetTester tester, String digit) async {
  final finder = find.byKey(ValueKey<String>('pin-digit-$digit'));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _tapDelete(WidgetTester tester) async {
  final finder = find.byKey(const ValueKey<String>('pin-delete'));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _tapConfirm(WidgetTester tester) async {
  final finder = find.byKey(const ValueKey<String>('pin-confirm'));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _enterPin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await _tapDigit(tester, digit);
  }
}

void main() {
  group('pin_lock', () {
    test('PBKDF2-HMAC-SHA256 matches published test vectors', () {
      final salt = 'salt'.codeUnits;
      expect(
        _hex(pbkdf2HmacSha256('password'.codeUnits, salt, 1, 32)),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
      expect(
        _hex(pbkdf2HmacSha256('password'.codeUnits, salt, 2, 32)),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
    });

    test('startup PIN verification accepts only the configured PIN', () async {
      expect(await verifyStartupPin('0921'), isTrue);
      expect(await verifyStartupPin('0000'), isFalse);
    });
  });

  group('force_update_checker', () {
    test('isNewerVersion compares dotted numbers', () {
      expect(isNewerVersion('v0.5.0', '0.4.0'), isTrue);
      expect(isNewerVersion('1.0', '0.9.9'), isTrue);
      expect(isNewerVersion('v0.4.0', '0.4.0'), isFalse);
      expect(isNewerVersion('v0.3.9', '0.4.0'), isFalse);
      expect(isNewerVersion('v0.4.0-rc1', '0.4.0'), isFalse);
      expect(isNewerVersion('v0.4.0.1', '0.4.0'), isTrue);
    });
  });

  group('StartupGate', () {
    testWidgets('wrong PIN shows error and never renders the child', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (pin) async {
              calls += 1;
              return pin == '0921';
            },
            checkUpdate: () async => null,
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      expect(find.text('请输入密码'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('pin-dots')), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);

      await _enterPin(tester, '0000');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('密码错误'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);

      // After a failed attempt the entered PIN is cleared, so four fresh
      // digits can be entered and retried.
      await _enterPin(tester, '0921');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('GATE_CHILD'), findsOneWidget);
      expect(find.text('请输入密码'), findsNothing);
    });

    testWidgets('no update releases the main UI after PIN confirm', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (pin) async => pin == '0921',
            checkUpdate: () async => null,
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '0921');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(find.text('GATE_CHILD'), findsOneWidget);
    });

    testWidgets('delete key removes the last entered digit', (tester) async {
      final verified = <String>[];
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (pin) async {
              verified.add(pin);
              return true;
            },
            checkUpdate: () async => null,
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '0921');
      await _tapDelete(tester);
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(verified, isEmpty);
      expect(find.text('GATE_CHILD'), findsNothing);

      await _tapDigit(tester, '1');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(verified, <String>['0921']);
      expect(find.text('GATE_CHILD'), findsOneWidget);
    });

    testWidgets('required update blocks the child and opens release URL', (
      tester,
    ) async {
      Uri? opened;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async => true,
            checkUpdate: () async => const ReleaseInfo(
              tag: 'v9.9.9',
              url: 'https://example.com/release',
            ),
            openUrl: (uri) async {
              opened = uri;
            },
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '1111');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.text('v9.9.9'), findsOneWidget);
      expect(find.text('必须更新后才能继续使用'), findsOneWidget);
      expect(find.text('退出'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);

      await tester.tap(find.text('立即更新'));
      await tester.pumpAndSettle();
      expect(opened, Uri.parse('https://example.com/release'));
      expect(find.text('GATE_CHILD'), findsNothing);
    });

    testWidgets('returning from background relocks and rechecks updates', (
      tester,
    ) async {
      var checks = 0;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async => true,
            checkUpdate: () async {
              checks += 1;
              return null;
            },
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '1111');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(find.text('GATE_CHILD'), findsOneWidget);
      expect(checks, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('GATE_CHILD'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('请输入密码'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);

      await _enterPin(tester, '1111');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(find.text('GATE_CHILD'), findsOneWidget);
      expect(checks, 2);
    });

    testWidgets('late update check completing after relock stays locked', (
      tester,
    ) async {
      final pending = Completer<ReleaseInfo?>();
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async => true,
            checkUpdate: () => pending.future,
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '1111');
      await _tapConfirm(tester);
      await tester.pump();
      expect(find.text('正在检查更新…'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('请输入密码'), findsOneWidget);

      pending.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('请输入密码'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);
    });

    testWidgets('confirm with fewer than four digits does not submit', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async {
              calls += 1;
              return true;
            },
            checkUpdate: () async => null,
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(calls, 0);

      await _enterPin(tester, '092');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.text('GATE_CHILD'), findsNothing);
      expect(find.text('请输入密码'), findsOneWidget);
    });

    testWidgets('five wrong PINs lock the keypad until the countdown ends', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async {
              calls += 1;
              return calls > 5;
            },
            checkUpdate: () async => null,
            openUrl: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await _enterPin(tester, '0000');
        await _tapConfirm(tester);
        await tester.pump();
      }
      expect(calls, 5);
      expect(find.text('尝试次数过多，请 30 秒后再试'), findsOneWidget);

      await _enterPin(tester, '0921');
      await _tapConfirm(tester);
      await tester.pump();
      expect(calls, 5);
      expect(find.text('GATE_CHILD'), findsNothing);

      await tester.pump(const Duration(seconds: 31));
      expect(find.text('请输入密码'), findsOneWidget);

      await _enterPin(tester, '0921');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(calls, 6);
      expect(find.text('GATE_CHILD'), findsOneWidget);
    });
  });
}
