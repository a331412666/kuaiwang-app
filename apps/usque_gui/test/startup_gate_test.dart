import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usque/models/app_models.dart';
import 'package:usque/services/engine_client.dart';
import 'package:usque/services/force_update_checker.dart';
import 'package:usque/services/pin_lock.dart';
import 'package:usque/services/update_downloader.dart';
import 'package:usque/widgets/startup_gate.dart';

class _NoopEngine implements EngineClient {
  @override
  Future<String> getUpdateCacheDirectory() async => '/cache';

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUpdateDownloader extends UpdateDownloader {
  _FakeUpdateDownloader({this.downloadBody}) : super(_NoopEngine());

  Future<String> Function(UpdatePackage package, UpdateDownloadCancellation cancellation)? downloadBody;
  final List<String> calls = <String>[];
  final List<String?> discarded = <String?>[];
  int downloadCount = 0;
  String partialPath = '/cache/kuaiwang-v9.9.9-arm64.apk.part';
  String finalPath = '/cache/kuaiwang-v9.9.9-arm64.apk';

  @override
  Future<String> download(
    UpdatePackage package, {
    required UpdateProgressCallback onProgress,
    required UpdateDownloadCancellation cancellation,
  }) async {
    downloadCount += 1;
    calls.add('download:${package.name}');
    onProgress(package.size, package.size);
    final body = downloadBody;
    if (body != null) return body(package, cancellation);
    return partialPath;
  }

  @override
  Future<String> publish(String partialPath, UpdatePackage package) async {
    calls.add('publish:$partialPath');
    return finalPath;
  }

  @override
  Future<void> discard(String? path) async {
    discarded.add(path);
  }

  // The real queue is static and cross-test; keep gate tests isolated.
  @override
  Future<T> runExclusive<T>(Future<T> Function() operation) => operation();
}

UpdatePackage _testPackage() => UpdatePackage(
  name: 'kuaiwang-v9.9.9-arm64.apk',
  downloadUrl:
      'https://github.com/a331412666/kuaiwang-app/releases/download/v9.9.9/kuaiwang-v9.9.9-arm64.apk',
  size: 100,
  sha256: 'a' * 64,
  platform: 'android',
  variant: 'arm64-v8a',
);

ReleaseInfo _testRelease({UpdatePackage? package}) => ReleaseInfo(
  tag: 'v9.9.9',
  url: 'https://github.com/a331412666/kuaiwang-app/releases/tag/v9.9.9',
  package: package ?? _testPackage(),
);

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

    testWidgets('returning from background within 24 hours does not relock', (
      tester,
    ) async {
      var checks = 0;
      final start = DateTime(2026, 1, 1, 12);
      var current = start;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async => true,
            checkUpdate: () async {
              checks += 1;
              return null;
            },
            openUrl: (_) async {},
            readUnlockedAt: () async => null,
            writeUnlockedAt: (_) async {},
            now: () => current,
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '1111');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(find.text('GATE_CHILD'), findsOneWidget);
      expect(checks, 1);

      current = start.add(const Duration(hours: 3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(find.text('GATE_CHILD'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('请输入密码'), findsNothing);
      expect(find.text('GATE_CHILD'), findsOneWidget);
      expect(checks, 1);
    });

    testWidgets(
      'late update check completing after relock after 24 hours stays locked',
      (tester) async {
        final pending = Completer<ReleaseInfo?>();
        var checks = 0;
        final start = DateTime(2026, 1, 1, 12);
        var current = start;
        await tester.pumpWidget(
          _wrap(
            StartupGate(
              verifyPin: (_) async => true,
              checkUpdate: () {
                checks += 1;
                return pending.future;
              },
              openUrl: (_) async {},
              readUnlockedAt: () async => null,
              writeUnlockedAt: (_) async {},
              now: () => current,
              child: const Text('GATE_CHILD'),
            ),
          ),
        );
        await _enterPin(tester, '1111');
        await _tapConfirm(tester);
        await tester.pump();
        expect(find.text('正在检查更新…'), findsOneWidget);

        current = start.add(const Duration(hours: 25));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(find.text('请输入密码'), findsOneWidget);

        pending.complete(null);
        await tester.pumpAndSettle();
        expect(find.text('请输入密码'), findsOneWidget);
        expect(find.text('GATE_CHILD'), findsNothing);
        expect(checks, 1);

        await _enterPin(tester, '1111');
        await _tapConfirm(tester);
        await tester.pumpAndSettle();
        expect(find.text('GATE_CHILD'), findsOneWidget);
        expect(checks, 2);
      },
    );

    testWidgets('reopening within 24 hours skips the lock screen', (
      tester,
    ) async {
      final now = DateTime(2026, 1, 1, 12);
      var checks = 0;
      var verified = 0;
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async {
              verified += 1;
              return true;
            },
            checkUpdate: () async {
              checks += 1;
              return null;
            },
            openUrl: (_) async {},
            readUnlockedAt: () async =>
                now.subtract(const Duration(hours: 1)),
            writeUnlockedAt: (_) async {},
            now: () => now,
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('请输入密码'), findsNothing);
      expect(find.text('GATE_CHILD'), findsOneWidget);
      expect(checks, 1);
      expect(verified, 0);
    });

    testWidgets('reopening after 24 hours requires the PIN again', (
      tester,
    ) async {
      final now = DateTime(2026, 1, 1, 12);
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
            readUnlockedAt: () async =>
                now.subtract(const Duration(hours: 25)),
            writeUnlockedAt: (_) async {},
            now: () => now,
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('请输入密码'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);
      expect(checks, 0);
    });

    testWidgets('first launch without a stored unlock time requires the PIN', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async => true,
            checkUpdate: () async => null,
            openUrl: (_) async {},
            readUnlockedAt: () async => null,
            writeUnlockedAt: (_) async {},
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('请输入密码'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);
    });

    testWidgets('correct PIN persists the current unlock time', (tester) async {
      final now = DateTime(2026, 1, 1, 12);
      final written = <DateTime>[];
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (_) async => true,
            checkUpdate: () async => null,
            openUrl: (_) async {},
            readUnlockedAt: () async => null,
            writeUnlockedAt: (time) async {
              written.add(time);
            },
            now: () => now,
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(written, isEmpty);

      await _enterPin(tester, '1111');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();
      expect(written, <DateTime>[now]);
      expect(find.text('GATE_CHILD'), findsOneWidget);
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

    testWidgets(
      'required update downloads verifies and installs the package in place of the browser',
      (tester) async {
        final downloader = _FakeUpdateDownloader();
        final package = _testPackage();
        final verified = <(String, String, UpdatePackage)>[];
        final installed = <(String, String, UpdatePackage)>[];
        final opened = <Uri>[];
        await tester.pumpWidget(
          _wrap(
            StartupGate(
              verifyPin: (pin) async => pin == '0921',
              checkUpdate: () async => _testRelease(package: package),
              openUrl: (uri) async {
                opened.add(uri);
              },
              updateDownloader: downloader,
              verifyUpdatePackage: ({required path, required version, required package}) async {
                verified.add((path, version, package));
              },
              installUpdatePackage: ({required path, required version, required package}) async {
                installed.add((path, version, package));
              },
              child: const Text('GATE_CHILD'),
            ),
          ),
        );
        await _enterPin(tester, '0921');
        await _tapConfirm(tester);
        await tester.pumpAndSettle();
        expect(find.text('发现新版本'), findsOneWidget);
        expect(find.text('立即更新'), findsOneWidget);
        expect(find.text('GATE_CHILD'), findsNothing);

        await tester.tap(find.text('立即更新'));
        for (var i = 0; i < 10 && installed.isEmpty; i++) {
          await tester.pump();
        }
        await tester.pump();
        expect(opened, isEmpty);
        expect(downloader.calls, [
          'download:${package.name}',
          'publish:${downloader.partialPath}',
        ]);
        expect(verified, hasLength(1));
        expect(verified.single.$1, downloader.partialPath);
        expect(verified.single.$2, '9.9.9');
        expect(verified.single.$3.name, package.name);
        expect(installed, hasLength(1));
        expect(installed.single.$1, downloader.finalPath);
        expect(installed.single.$2, '9.9.9');
        expect(installed.single.$3.name, package.name);
        expect(find.text('请在系统安装界面确认安装'), findsOneWidget);
        expect(find.text('GATE_CHILD'), findsNothing);
      },
    );

    testWidgets('download progress is shown while the package streams', (
      tester,
    ) async {
      final gate = Completer<String>();
      final downloader = _FakeUpdateDownloader(
        downloadBody: (package, cancellation) => gate.future,
      );
      final installed = <String>[];
      await tester.pumpWidget(
        _wrap(
          StartupGate(
            verifyPin: (pin) async => pin == '0921',
            checkUpdate: () async => _testRelease(),
            updateDownloader: downloader,
            verifyUpdatePackage: ({required path, required version, required package}) async {},
            installUpdatePackage: ({required path, required version, required package}) async {
              installed.add(path);
            },
            child: const Text('GATE_CHILD'),
          ),
        ),
      );
      await _enterPin(tester, '0921');
      await _tapConfirm(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('立即更新'));
      await tester.pump();
      try {
        expect(find.textContaining('正在下载更新'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text('正在下载…'), findsOneWidget);
        expect(find.text('GATE_CHILD'), findsNothing);
        expect(installed, isEmpty);
      } finally {
        if (!gate.isCompleted) {
          gate.complete(downloader.partialPath);
        }
        await tester.pumpAndSettle();
      }
      expect(installed, [downloader.finalPath]);
      expect(find.text('请在系统安装界面确认安装'), findsOneWidget);
      expect(find.text('GATE_CHILD'), findsNothing);
    });

    testWidgets(
      'update failure shows a retry action and keeps the child blocked',
      (tester) async {
        final downloader = _FakeUpdateDownloader(
          downloadBody: (package, cancellation) async {
            throw const UpdateDownloadException('boom');
          },
        );
        await tester.pumpWidget(
          _wrap(
            StartupGate(
              verifyPin: (pin) async => pin == '0921',
              checkUpdate: () async => _testRelease(),
              updateDownloader: downloader,
              verifyUpdatePackage: ({required path, required version, required package}) async {},
              installUpdatePackage: ({required path, required version, required package}) async {},
              child: const Text('GATE_CHILD'),
            ),
          ),
        );
        await _enterPin(tester, '0921');
        await _tapConfirm(tester);
        await tester.pumpAndSettle();

        await tester.tap(find.text('立即更新'));
        await tester.pumpAndSettle();
        expect(find.text('更新失败，请重试'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(downloader.downloadCount, 1);
        expect(find.text('GATE_CHILD'), findsNothing);

        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        expect(downloader.downloadCount, 2);
        expect(find.text('更新失败，请重试'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(find.text('GATE_CHILD'), findsNothing);
      },
    );
  });
}
