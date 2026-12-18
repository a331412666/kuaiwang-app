import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../services/force_update_checker.dart';
import '../services/pin_lock.dart';
import '../services/startup_unlock_store.dart';
import '../services/update_downloader.dart';

typedef PinVerifier = Future<bool> Function(String pin);
typedef UpdateChecker = Future<ReleaseInfo?> Function();
typedef UrlOpener = Future<void> Function(Uri uri);
typedef UnlockedAtReader = Future<DateTime?> Function();
typedef UnlockedAtWriter = Future<void> Function(DateTime time);
typedef ClockNow = DateTime Function();
typedef UpdatePackageVerifier =
    Future<void> Function({
      required String path,
      required String version,
      required UpdatePackage package,
    });
typedef UpdatePackageInstaller =
    Future<void> Function({
      required String path,
      required String version,
      required UpdatePackage package,
    });

enum _GatePhase { locked, checking, updateRequired, ready }

enum _UpdateStage { idle, downloading, verifying, installing, failed }

/// Startup gate: asks for the PIN, then checks for a mandatory update before
/// letting the main UI ([child]) enter the widget tree.
class StartupGate extends StatefulWidget {
  const StartupGate({
    required this.child,
    super.key,
    this.verifyPin,
    this.checkUpdate,
    this.openUrl,
    this.updateDownloader,
    this.verifyUpdatePackage,
    this.installUpdatePackage,
    this.readUnlockedAt,
    this.writeUnlockedAt,
    this.now,
  });

  final Widget child;
  final PinVerifier? verifyPin;
  final UpdateChecker? checkUpdate;
  final UrlOpener? openUrl;
  final UpdateDownloader? updateDownloader;
  final UpdatePackageVerifier? verifyUpdatePackage;
  final UpdatePackageInstaller? installUpdatePackage;
  final UnlockedAtReader? readUnlockedAt;
  final UnlockedAtWriter? writeUnlockedAt;
  final ClockNow? now;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate>
    with WidgetsBindingObserver {
  static const int _maxAttempts = 5;
  static const int _lockoutSeconds = 30;

  String _pin = '';

  _GatePhase _phase = _GatePhase.locked;
  ReleaseInfo? _release;
  bool _verifying = false;
  bool _pinError = false;
  int _failedAttempts = 0;
  int _lockoutRemaining = 0;
  Timer? _lockoutTimer;
  bool _wasBackgrounded = false;
  int _session = 0;
  DateTime? _unlockedAt;
  _UpdateStage _updateStage = _UpdateStage.idle;
  UpdateDownloadCancellation? _cancellation;
  int _downloadedBytes = 0;
  int _totalBytes = 0;
  String? _updateError;

  bool get _updateBusy =>
      _updateStage == _UpdateStage.downloading ||
      _updateStage == _UpdateStage.verifying ||
      _updateStage == _UpdateStage.installing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restoreUnlockState());
  }

  DateTime _now() => (widget.now ?? DateTime.now)();

  /// A remembered unlock is valid only while it is not in the future and is
  /// less than 24 hours old. Future timestamps (clock rollback) require PIN.
  bool _isUnlockValid(DateTime unlockedAt) {
    final elapsed = _now().difference(unlockedAt);
    return !elapsed.isNegative && elapsed < kStartupPinUnlockWindow;
  }

  Future<void> _restoreUnlockState() async {
    final session = _session;
    DateTime? last;
    try {
      last = await (widget.readUnlockedAt ?? readStartupPinUnlockedAt)();
    } on Object {
      last = null;
    }
    if (!mounted || session != _session) return;
    if (last != null && _isUnlockValid(last)) {
      _unlockedAt = last;
      debugPrint('KUAIWANG_GATE unlock_cached');
      setState(() {
        _phase = _GatePhase.checking;
      });
      await _checkForUpdate(session);
      return;
    }
    debugPrint('KUAIWANG_GATE locked');
  }

  Future<void> _persistUnlockTime(DateTime time) async {
    try {
      await (widget.writeUnlockedAt ?? writeStartupPinUnlockedAt)(time);
    } on Object {
      // Best effort; the in-memory unlock still applies for this session.
    }
  }

  @override
  void dispose() {
    _cancellation?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _lockoutTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _wasBackgrounded = true;
      case AppLifecycleState.resumed:
        if (_wasBackgrounded) {
          _wasBackgrounded = false;
          final unlockedAt = _unlockedAt;
          final stillUnlocked =
              unlockedAt != null && _isUnlockValid(unlockedAt);
          if (_phase != _GatePhase.locked && !stillUnlocked) {
            _relock();
          }
        }
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _relock() {
    if (!mounted) return;
    _session += 1;
    final cancellation = _cancellation;
    _cancellation = null;
    cancellation?.cancel();
    setState(() {
      _phase = _GatePhase.locked;
      _release = null;
      _verifying = false;
      _pinError = false;
      _pin = '';
      _updateStage = _UpdateStage.idle;
      _downloadedBytes = 0;
      _totalBytes = 0;
      _updateError = null;
    });
    debugPrint('KUAIWANG_GATE relocked');
  }

  void _onDigit(String digit) {
    if (_verifying || _lockoutRemaining > 0) return;
    if (_pin.length >= 4) return;
    setState(() {
      _pin += digit;
    });
  }

  void _onDelete() {
    if (_verifying || _lockoutRemaining > 0) return;
    if (_pin.isEmpty) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  void _startLockout() {
    _lockoutTimer?.cancel();
    _failedAttempts = 0;
    _lockoutRemaining = _lockoutSeconds;
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _lockoutRemaining -= 1;
        if (_lockoutRemaining <= 0) {
          _lockoutRemaining = 0;
          timer.cancel();
          _lockoutTimer = null;
        }
      });
    });
  }

  Future<void> _submitPin() async {
    if (_verifying || _lockoutRemaining > 0) return;
    final input = _pin;
    if (input.length != 4) return;
    final session = _session;
    setState(() {
      _verifying = true;
      _pinError = false;
    });
    bool ok;
    try {
      ok = await (widget.verifyPin ?? verifyStartupPin)(input);
    } on Object {
      ok = false;
    }
    if (!mounted || session != _session) return;
    if (!ok) {
      debugPrint('KUAIWANG_GATE pin_bad');
      _failedAttempts += 1;
      setState(() {
        _verifying = false;
        _pin = '';
        _pinError = true;
        if (_failedAttempts >= _maxAttempts) {
          _startLockout();
        }
      });
      return;
    }
    debugPrint('KUAIWANG_GATE pin_ok');
    _failedAttempts = 0;
    final unlockedAt = _now();
    _unlockedAt = unlockedAt;
    setState(() {
      _verifying = false;
      _pin = '';
      _pinError = false;
      _phase = _GatePhase.checking;
    });
    unawaited(_persistUnlockTime(unlockedAt));
    await _checkForUpdate(session);
  }

  Future<void> _checkForUpdate(int session) async {
    ReleaseInfo? release;
    try {
      release = await (widget.checkUpdate ?? checkForceUpdate)();
    } on Object {
      release = null;
    }
    if (!mounted || session != _session) return;
    if (release == null) {
      debugPrint('KUAIWANG_GATE update_check_failed');
      setState(() {
        _release = null;
        _phase = _GatePhase.ready;
      });
      debugPrint('KUAIWANG_GATE ready');
      return;
    }
    debugPrint('KUAIWANG_GATE update_required ${release.tag}');
    final package = release.package;
    if (package != null) {
      debugPrint('KUAIWANG_GATE update_downloadable ${package.name}');
    }
    setState(() {
      _release = release;
      _phase = _GatePhase.updateRequired;
      _updateStage = _UpdateStage.idle;
      _downloadedBytes = 0;
      _totalBytes = package?.size ?? 0;
      _updateError = null;
    });
  }

  Future<void> _openRelease() async {
    final release = _release;
    if (release == null) return;
    try {
      await (widget.openUrl ??
          ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication)))(
        Uri.parse(release.url),
      );
    } on Object {
      // Opening the browser can fail (no browser installed); stay blocked.
    }
  }

  Future<void> _startUpdate() async {
    final release = _release;
    if (release == null || _updateBusy) return;
    final package = release.package;
    final downloader = widget.updateDownloader;
    final verify = widget.verifyUpdatePackage;
    final install = widget.installUpdatePackage;
    if (package == null ||
        downloader == null ||
        verify == null ||
        install == null) {
      await _openRelease();
      return;
    }
    final version = release.tag.startsWith('v') || release.tag.startsWith('V')
        ? release.tag.substring(1)
        : release.tag;
    final session = _session;
    final cancellation = UpdateDownloadCancellation();
    _cancellation = cancellation;
    setState(() {
      _updateStage = _UpdateStage.downloading;
      _downloadedBytes = 0;
      _totalBytes = package.size;
      _updateError = null;
    });
    debugPrint('KUAIWANG_GATE update_downloading ${package.name}');
    try {
      await downloader.runExclusive(() async {
        String? partial;
        try {
          partial = await downloader.download(
            package,
            cancellation: cancellation,
            onProgress: (downloaded, total) {
              if (!mounted || session != _session) return;
              setState(() {
                _downloadedBytes = downloaded;
                _totalBytes = total > 0 ? total : package.size;
              });
            },
          );
          if (!mounted || session != _session) {
            await downloader.discard(partial);
            return;
          }
          setState(() {
            _updateStage = _UpdateStage.verifying;
          });
          debugPrint('KUAIWANG_GATE update_verifying');
          await verify(path: partial, version: version, package: package);
          if (!mounted || session != _session) {
            await downloader.discard(partial);
            return;
          }
          final published = await downloader.publish(partial, package);
          partial = published;
          if (!mounted || session != _session) {
            await downloader.discard(published);
            return;
          }
          setState(() {
            _updateStage = _UpdateStage.installing;
          });
          debugPrint('KUAIWANG_GATE update_installing');
          await install(path: published, version: version, package: package);
        } on UpdateDownloadCancelled {
          await downloader.discard(partial);
          if (mounted && session == _session) {
            setState(() {
              _updateStage = _UpdateStage.idle;
              _downloadedBytes = 0;
              _updateError = null;
            });
          }
        } on Object catch (error) {
          try {
            await downloader.discard(partial);
          } on Object {
            // Keep the primary failure; cleanup cannot leave the UI busy.
          }
          if (!mounted || session != _session) return;
          setState(() {
            _updateStage = _UpdateStage.failed;
            _updateError = '更新失败，请重试';
          });
          debugPrint('KUAIWANG_GATE update_failed $error');
        }
      });
    } on Object catch (error) {
      if (!mounted || session != _session) return;
      setState(() {
        _updateStage = _UpdateStage.failed;
        _updateError = '更新失败，请重试';
      });
      debugPrint('KUAIWANG_GATE update_failed $error');
    } finally {
      if (session == _session) {
        _cancellation = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _GatePhase.locked:
        return _buildLockScreen(context);
      case _GatePhase.checking:
        return _buildCheckingScreen(context);
      case _GatePhase.updateRequired:
        return _buildUpdateScreen(context);
      case _GatePhase.ready:
        return widget.child;
    }
  }

  Widget _buildLockScreen(BuildContext context) {
    final theme = Theme.of(context);
    final lockedOut = _lockoutRemaining > 0;
    final enabled = !_verifying && !lockedOut;
    final canConfirm = enabled && _pin.length == 4;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      '快网',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '请输入密码',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 20),
                    Semantics(
                      key: const ValueKey<String>('pin-dots'),
                      label: '已输入 ${_pin.length} 位',
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          for (var i = 0; i < 4; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Icon(
                                i < _pin.length
                                    ? Icons.circle
                                    : Icons.circle_outlined,
                                size: 18,
                                color: i < _pin.length
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.outline,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      lockedOut
                          ? '尝试次数过多，请 $_lockoutRemaining 秒后再试'
                          : (_pinError ? '密码错误' : ''),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final row in const <List<String>>[
                      <String>['1', '2', '3'],
                      <String>['4', '5', '6'],
                      <String>['7', '8', '9'],
                      <String>['', '0', 'del'],
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            for (final key in row)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: SizedBox(
                                  width: 72,
                                  height: 56,
                                  child: switch (key) {
                                    '' => const SizedBox.shrink(),
                                    'del' => OutlinedButton(
                                      key: const ValueKey<String>(
                                        'pin-delete',
                                      ),
                                      onPressed: enabled ? _onDelete : null,
                                      child: const Icon(Icons.backspace_outlined),
                                    ),
                                    _ => FilledButton.tonal(
                                      key: ValueKey<String>('pin-digit-$key'),
                                      onPressed: enabled
                                          ? () => _onDigit(key)
                                          : null,
                                      child: Text(
                                        key,
                                        style: theme.textTheme.titleLarge,
                                      ),
                                    ),
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        key: const ValueKey<String>('pin-confirm'),
                        onPressed: canConfirm ? _submitPin : null,
                        child: const Text('确认'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCheckingScreen(BuildContext context) {
    return const PopScope(
      canPop: false,
      child: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('正在检查更新…'),
            ],
          ),
        ),
      ),
    );
  }

  String _downloadLabel() {
    if (_totalBytes <= 0) return '正在下载更新…';
    final percent = (_downloadedBytes * 100 / _totalBytes).clamp(0, 100).round();
    return '正在下载更新 $percent%';
  }

  Widget _buildUpdateScreen(BuildContext context) {
    final theme = Theme.of(context);
    final release = _release;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      '发现新版本',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (release != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        release.tag,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      '必须更新后才能继续使用',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (_updateStage == _UpdateStage.downloading) ...<Widget>[
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: _totalBytes > 0
                            ? (_downloadedBytes / _totalBytes).clamp(0.0, 1.0)
                            : null,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _downloadLabel(),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ] else if (_updateStage == _UpdateStage.verifying) ...<Widget>[
                      const SizedBox(height: 16),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Text(
                        '正在校验更新包…',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ] else if (_updateStage == _UpdateStage.installing) ...<Widget>[
                      const SizedBox(height: 16),
                      Text(
                        '请在系统安装界面确认安装',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ] else if (_updateStage == _UpdateStage.failed) ...<Widget>[
                      const SizedBox(height: 16),
                      Text(
                        _updateError ?? '更新失败，请重试',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const ValueKey('update-action'),
                      onPressed: _updateBusy ? null : _startUpdate,
                      child: Text(switch (_updateStage) {
                        _UpdateStage.idle => '立即更新',
                        _UpdateStage.failed => '重试',
                        _UpdateStage.downloading => '正在下载…',
                        _UpdateStage.verifying => '正在校验…',
                        _UpdateStage.installing => '等待安装确认…',
                      }),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const ValueKey('update-exit'),
                      onPressed: () {
                        SystemNavigator.pop();
                      },
                      child: const Text('退出'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
