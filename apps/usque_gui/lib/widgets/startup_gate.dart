import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/force_update_checker.dart';
import '../services/pin_lock.dart';

typedef PinVerifier = Future<bool> Function(String pin);
typedef UpdateChecker = Future<ReleaseInfo?> Function();
typedef UrlOpener = Future<void> Function(Uri uri);

enum _GatePhase { locked, checking, updateRequired, ready }

/// Startup gate: asks for the PIN, then checks for a mandatory update before
/// letting the main UI ([child]) enter the widget tree.
class StartupGate extends StatefulWidget {
  const StartupGate({
    required this.child,
    super.key,
    this.verifyPin,
    this.checkUpdate,
    this.openUrl,
  });

  final Widget child;
  final PinVerifier? verifyPin;
  final UpdateChecker? checkUpdate;
  final UrlOpener? openUrl;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    debugPrint('KUAIWANG_GATE locked');
  }

  @override
  void dispose() {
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
          if (_phase != _GatePhase.locked) {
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
    setState(() {
      _phase = _GatePhase.locked;
      _release = null;
      _verifying = false;
      _pinError = false;
      _pin = '';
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
    setState(() {
      _verifying = false;
      _pin = '';
      _pinError = false;
      _phase = _GatePhase.checking;
    });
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
    setState(() {
      _release = release;
      _phase = _GatePhase.updateRequired;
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
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _openRelease,
                      child: const Text('立即更新'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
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
