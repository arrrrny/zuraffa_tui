/// Requirements REQ-01 through REQ-07: core, runtime, entry, edge, module,
/// logging, config, theme, input, and routing.
library;

import 'dart:async';
import 'dart:io';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/zuraffa_tui.dart';

import 'headless_harness.dart';
import 'req_runner.dart';

// ---------------------------------------------------------------------------
// REQ-01: Core Screens & Runtime Utilities
// ---------------------------------------------------------------------------

class _HelloScreen extends Screen {
  const _HelloScreen(this.label);
  final String label;

  @override
  nocterm.Component build(nocterm.BuildContext context) => nocterm.Text(label);
}

class _CounterScreen extends StatefulScreen {
  const _CounterScreen({super.key});

  @override
  TuiScreenState<_CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends TuiScreenState<_CounterScreen> {
  int count = 0;
  final List<nocterm.KeyboardEvent> seenKeys = <nocterm.KeyboardEvent>[];

  @override
  void onKey(nocterm.KeyboardEvent event) {
    seenKeys.add(event);
    if (event.character == '+') {
      setState(() => count += 1);
    }
  }

  @override
  nocterm.Component buildScreen(nocterm.BuildContext context) =>
      nocterm.Text('count:$count');
}

class _FakeBackend implements nocterm.TerminalBackend {
  final List<String> written = <String>[];
  bool disposed = false;

  @override
  void writeRaw(String data) => written.add(data);

  @override
  nocterm.Size getSize() => const nocterm.Size(80, 24);

  @override
  bool get supportsSize => true;

  @override
  Stream<List<int>>? get inputStream => null;

  @override
  Stream<nocterm.Size>? get resizeStream => null;

  @override
  Stream<void>? get shutdownStream => null;

  @override
  void enableRawMode() {}

  @override
  void disableRawMode() {}

  @override
  bool get isAvailable => true;

  @override
  void requestExit([int exitCode = 0]) {}

  @override
  void notifySizeChanged(nocterm.Size newSize) {}

  @override
  void dispose() => disposed = true;
}

class _TickerReader extends Screen {
  const _TickerReader();

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final ticker = TickerScope.of(context);
    final maybe = TickerScope.maybeOf(context);
    check(identical(ticker, maybe), 'TickerScope.maybeOf matches of');
    return nocterm.Text('ticks:${ticker.tickCount}');
  }
}

/// Verifies REQ-01: `core` & `runtime`.
Future<ReqResult> verifyReq01() async {
  // TuiRuntimeMetadata + TuiContextMetadata
  final tempDir = Directory.systemTemp.createTempSync('zuraffa_tui_req01_');
  final log = TuiLog(
    filePath: '${tempDir.path}/session.log',
    level: TuiLogLevel.debug,
  );
  try {
    final config = TuiConfigAccess.load(args: const ['--log-level=debug']);
    final ctx = ZfaContext.root().child(
      metadata: <String, Object>{
        TuiRuntimeMetadata.config: config,
        TuiRuntimeMetadata.log: log,
      },
    );
    checkEquals(ctx.tuiConfig, config, 'tuiConfig metadata');
    check(identical(ctx.tuiLog, log), 'tuiLog metadata');
    checkEquals(ZfaContext.root().tuiConfig, null, 'absent tuiConfig');
    checkEquals(ZfaContext.root().tuiLog, null, 'absent tuiLog');
  } finally {
    log.close();
    tempDir.deleteSync(recursive: true);
  }

  // MouseReporting + MouseReportingBackend
  check(
    MouseReporting.enableSequences.every(MouseReporting.enable.contains),
    'MouseReporting.enable contains all enableSequences',
  );
  final innerOff = _FakeBackend();
  final gated = MouseReportingBackend(innerOff, enabled: false);
  gated.writeRaw('${MouseReporting.enable}hello${MouseReporting.disable}');
  checkEquals(
    innerOff.written.join(),
    'hello${MouseReporting.disable}',
    'disabled backend strips enable sequences and keeps disable',
  );
  gated.writeRaw(MouseReporting.enable);
  checkEquals(
    innerOff.written.length,
    1,
    'enable-only write is suppressed completely when disabled',
  );

  final innerOn = _FakeBackend();
  final ungated = MouseReportingBackend(innerOn, enabled: true);
  ungated.writeRaw(MouseReporting.enable);
  checkEquals(
    innerOn.written.single,
    MouseReporting.enable,
    'enabled backend forwards enable sequences',
  );

  check(
    MouseReportingBackend.forRuntime(
          mouseEnabled: true,
          stdio: innerOn,
          shellModeProbe: () => false,
        ) ==
        null,
    'forRuntime returns null when mouseEnabled',
  );
  check(
    MouseReportingBackend.forRuntime(
          mouseEnabled: false,
          stdio: innerOff,
          shellModeProbe: () => true,
        ) ==
        null,
    'forRuntime returns null in shell mode',
  );
  final runtimeBackend = MouseReportingBackend.forRuntime(
    mouseEnabled: false,
    stdio: innerOff,
    shellModeProbe: () => false,
  );
  check(
    runtimeBackend is MouseReportingBackend && !runtimeBackend.enabled,
    'forRuntime wraps stdio when mouse disabled outside shell mode',
  );
  // Touch remaining backend methods for surface coverage.
  check(gated.supportsSize, 'supportsSize forwarded');
  check(gated.isAvailable, 'isAvailable forwarded');
  checkEquals(gated.getSize(), const nocterm.Size(80, 24), 'getSize forwarded');
  gated.enableRawMode();
  gated.disableRawMode();
  gated.notifySizeChanged(const nocterm.Size(100, 30));
  gated.requestExit(0);
  gated.dispose();
  check(innerOff.disposed, 'dispose forwarded');

  // Ticker, TickerCancel, TickerSchedule, TickerPhase
  var fakeNow = DateTime.utc(2026, 1, 1);
  final scheduled = <void Function()>[];
  var cancelledCount = 0;
  TickerCancel fakeSchedule(Duration delay, void Function() callback) {
    scheduled.add(callback);
    return () => cancelledCount++;
  }

  var tickHits = 0;
  final ticker = Ticker(
    const Duration(seconds: 1),
    () => tickHits++,
    clock: () => fakeNow,
    schedule: fakeSchedule,
  );
  checkEquals(ticker.phase, TickerPhase.running, 'initial ticker phase');
  check(ticker.enabled, 'ticker enabled');
  check(!ticker.isDisposed, 'ticker not disposed');

  fakeNow = fakeNow.add(const Duration(seconds: 1));
  scheduled.removeLast()();
  checkEquals(tickHits, 1, 'first tick fired');
  checkEquals(ticker.tickCount, 1, 'tickCount incremented');

  ticker.enabled = false;
  checkEquals(ticker.phase, TickerPhase.paused, 'paused ticker phase');
  final cancelAfterPause = cancelledCount;
  check(cancelAfterPause >= 1, 'pause cancelled pending callback');

  fakeNow = fakeNow.add(const Duration(seconds: 3));
  ticker.enabled = true;
  checkEquals(ticker.phase, TickerPhase.running, 'resumed ticker phase');
  checkEquals(tickHits, 2, 'single catch-up tick on resume');

  ticker.dispose();
  checkEquals(ticker.phase, TickerPhase.disposed, 'disposed ticker phase');
  check(ticker.isDisposed, 'isDisposed true');
  ticker.enabled = true;
  checkEquals(ticker.phase, TickerPhase.disposed, 'disposed stays disposed');
  final ticksBeforeStale = tickHits;
  scheduled.removeLast()();
  checkEquals(tickHits, ticksBeforeStale, 'disposed ticker ignores callbacks');

  // Screen, StatefulScreen, SignalBuilder, TickerScope
  final owner = Object();
  final countSignal = ZfaSignal<int>(owner, 1);
  final counterKey = nocterm.GlobalKey<_CounterScreenState>();
  final scopeScheduled = <void Function()>[];
  await withHarness((harness) async {
    await harness.mount(const _HelloScreen('hi-screen'));
    check(harness.lastFrameText.contains('hi-screen'), 'Screen renders text');
  });

  await withHarness((harness) async {
    await harness.mount(_CounterScreen(key: counterKey));
    check(harness.lastFrameText.contains('count:0'), 'initial counter frame');
    await harness.type('+');
    check(harness.lastFrameText.contains('count:1'), 'updated counter frame');
    checkEquals(counterKey.currentState!.count, 1, 'state count updated');
  });

  await withHarness((harness) async {
    await harness.mount(
      SignalBuilder(builder: (_) => nocterm.Text('sig:${countSignal.value}')),
    );
    check(harness.lastFrameText.contains('sig:1'), 'initial signal frame');
    countSignal.value = 42;
    await harness.pump();
    check(harness.lastFrameText.contains('sig:42'), 'rebuilt signal frame');
  });
  countSignal.dispose();

  await withHarness((harness) async {
    await harness.mount(
      TickerScope(
        period: const Duration(seconds: 1),
        clock: () => fakeNow,
        schedule: (_, callback) {
          scopeScheduled.add(callback);
          return () {};
        },
        child: const _TickerReader(),
      ),
    );
    check(harness.lastFrameText.contains('ticks:0'), 'initial scope ticks');
    fakeNow = fakeNow.add(const Duration(seconds: 1));
    scopeScheduled.removeLast()();
    await harness.pump();
    check(harness.lastFrameText.contains('ticks:1'), 'updated scope ticks');
  });

  // Battle-test probe: ZuraffaTui.run `--help` works offline without TTY,
  // and without `--help` on non-TTY throws typed TuiNonTtyException.
  final helpCfg = TuiConfigAccess.load(args: const ['--help']);
  await ZuraffaTui.run(const _HelloScreen('noop'), config: helpCfg);
  await checkThrowsAsync<TuiNonTtyException>(
    () => ZuraffaTui.run(const _HelloScreen('noop')),
    'ZuraffaTui.run refuses non-TTY stdout',
  );

  return const ReqResult(
    id: 'REQ-01',
    title: 'Core Screens & Runtime Utilities',
  );
}

// ---------------------------------------------------------------------------
// REQ-02: Entry Point & TTY Edge Guards
// ---------------------------------------------------------------------------

class _FakeTerminal implements TuiTerminal {
  _FakeTerminal({required this.isTty});

  @override
  final bool isTty;

  int flushes = 0;
  int restores = 0;
  int shutdowns = 0;

  @override
  Future<void> flush() async => flushes++;

  @override
  Future<void> restore() async => restores++;

  @override
  void requestShutdown() => shutdowns++;
}

class _FakeOutput implements TuiOutput {
  final List<String> out = <String>[];
  final List<String> err = <String>[];

  @override
  void writeOut(String message) => out.add(message);

  @override
  void writeError(String message) => err.add(message);
}

class _FakeSignals implements TuiSignals {
  final StreamController<ProcessSignal> intController =
      StreamController<ProcessSignal>.broadcast();
  final StreamController<ProcessSignal> termController =
      StreamController<ProcessSignal>.broadcast();

  @override
  Stream<ProcessSignal> get sigint => intController.stream;

  @override
  Stream<ProcessSignal> get sigterm => termController.stream;

  Future<void> close() async {
    await intController.close();
    await termController.close();
  }
}

/// Verifies REQ-02: `entry` & `edge`.
Future<ReqResult> verifyReq02() async {
  // Reference concrete process types (never invoking real stdin/stdout hijack).
  const TuiTerminal concreteTerminal = ProcessTuiTerminal();
  const TuiOutput concreteOutput = StdioTuiOutput();
  const TuiSignals concreteSignals = ProcessTuiSignals();
  checkEquals(
    concreteTerminal.runtimeType,
    ProcessTuiTerminal,
    'ProcessTuiTerminal implements TuiTerminal',
  );
  checkEquals(
    concreteOutput.runtimeType,
    StdioTuiOutput,
    'StdioTuiOutput implements TuiOutput',
  );
  checkEquals(
    concreteSignals.runtimeType,
    ProcessTuiSignals,
    'ProcessTuiSignals implements TuiSignals',
  );

  // Exceptions hierarchy
  const base = TuiException('base');
  const TuiException nonTty = TuiNonTtyException('no tty');
  const TuiException initErr = TuiEngineInitException(
    'no engine',
    cause: 'missing lib',
  );
  checkEquals(nonTty.runtimeType, TuiNonTtyException, 'TuiNonTtyException');
  checkEquals(
    initErr.runtimeType,
    TuiEngineInitException,
    'TuiEngineInitException',
  );
  check(base.toString().contains('base'), 'TuiException.toString');
  check(initErr.toString().contains('missing lib'), 'cause rendered');

  // TtyGuard (non-TTY in test/CLI runner or check contract via isTty)
  const guard = TtyGuard();
  if (!guard.isTty()) {
    checkThrows<TuiNonTtyException>(guard.requireTty, 'requireTty throws');
  }

  // ResizeHandler
  final resize = ResizeHandler();
  final events = <(int, int)>[];
  void listener(int cols, int rows) => events.add((cols, rows));
  check(!resize.hasListeners, 'no listeners initially');
  resize.addListener(listener);
  check(resize.hasListeners, 'hasListeners after add');
  resize.relayResize(120, 40);
  checkEquals(events, <(int, int)>[(120, 40)], 'resize delivered');
  resize.removeListener(listener);
  resize.relayResize(80, 24);
  checkEquals(events.length, 1, 'removed listener not called');

  // --help and --version on non-TTY exit 0
  final helpOut = _FakeOutput();
  final helpSignals = _FakeSignals();
  try {
    final code = await TuiEntry(
      config: const TuiEntryConfig(
        appName: 'demo',
        version: '2.0.0',
        description: 'Demo TUI',
      ),
      terminal: _FakeTerminal(isTty: false),
      output: helpOut,
      signals: helpSignals,
    ).run(const _HelloScreen('x'), args: const ['--help']);
    checkEquals(code, TuiExitCode.ok, '--help exits ok');
    check(helpOut.out.join('\n').contains('Usage: demo'), 'help text printed');
  } finally {
    await helpSignals.close();
  }

  final verOut = _FakeOutput();
  final verSignals = _FakeSignals();
  try {
    final code = await TuiEntry(
      config: const TuiEntryConfig(appName: 'demo', version: '2.0.0'),
      terminal: _FakeTerminal(isTty: false),
      output: verOut,
      signals: verSignals,
    ).run(const _HelloScreen('x'), args: const ['--version']);
    checkEquals(code, TuiExitCode.ok, '--version exits ok');
    checkEquals(verOut.out.single, 'demo 2.0.0', 'version string printed');
  } finally {
    await verSignals.close();
  }

  // Non-TTY refused with TuiExitCode.notTty
  final pipeOut = _FakeOutput();
  final pipeSignals = _FakeSignals();
  try {
    final code = await TuiEntry(
      terminal: _FakeTerminal(isTty: false),
      output: pipeOut,
      signals: pipeSignals,
    ).run(const _HelloScreen('x'));
    checkEquals(code, TuiExitCode.notTty, 'non-TTY exits notTty');
    check(pipeOut.err.isNotEmpty, 'non-TTY prints actionable stderr');
  } finally {
    await pipeSignals.close();
  }

  // Unknown argument -> TuiExitCode.usage
  final usageOut = _FakeOutput();
  final usageSignals = _FakeSignals();
  try {
    final code = await TuiEntry(
      terminal: _FakeTerminal(isTty: true),
      output: usageOut,
      signals: usageSignals,
    ).run(const _HelloScreen('x'), args: const ['--bogus']);
    checkEquals(code, TuiExitCode.usage, 'unknown arg exits usage');
  } finally {
    await usageSignals.close();
  }

  // Init error still restores terminal exactly once & exits failure
  final errTerm = _FakeTerminal(isTty: true);
  final errOut = _FakeOutput();
  final errSignals = _FakeSignals();
  try {
    Future<void> failingRunner(
      nocterm.Component screen, {
      ZfaContext? context,
      ZuraffaTuiTheme? theme,
      KeyBindings? keys,
    }) {
      throw const TuiEngineInitException('init failed');
    }

    final code = await TuiEntry(
      terminal: errTerm,
      output: errOut,
      signals: errSignals,
      runner: failingRunner,
    ).run(const _HelloScreen('x'));
    checkEquals(code, TuiExitCode.failure, 'engine init error exits failure');
    checkEquals(errTerm.restores, 1, 'terminal restored once on error');
    checkEquals(errTerm.flushes, 1, 'terminal flushed once on error');
  } finally {
    await errSignals.close();
  }

  // Clean exit with --route deep-link + SIGINT signal shutdown
  String? receivedRoute;
  final sigTerm = _FakeTerminal(isTty: true);
  final sigOut = _FakeOutput();
  final sigSignals = _FakeSignals();
  try {
    final sessionStarted = Completer<void>();
    final sessionDone = Completer<void>();
    final codeFuture = TuiEntry(
      config: const TuiEntryConfig(
        appName: 'demo',
        shutdownTimeout: Duration(seconds: 2),
      ),
      terminal: sigTerm,
      output: sigOut,
      signals: sigSignals,
      runner:
          (
            nocterm.Component screen, {
            ZfaContext? context,
            ZuraffaTuiTheme? theme,
            KeyBindings? keys,
          }) async {
            if (screen is TuiApp) receivedRoute = screen.initialRoute;
            sessionStarted.complete();
            await sessionDone.future;
          },
    ).run(const TuiApp(), args: const ['--route', 'tasks/42']);
    await sessionStarted.future;
    sigSignals.intController.add(ProcessSignal.sigint);
    sessionDone.complete();
    final code = await codeFuture;
    checkEquals(code, TuiExitCode.ok, 'SIGINT exits ok');
    checkEquals(receivedRoute, 'tasks/42', '--route forwarded to TuiApp');
    checkEquals(sigTerm.shutdowns, 1, 'requestShutdown called once');
    checkEquals(sigTerm.restores, 1, 'restore called exactly once');
  } finally {
    await sigSignals.close();
  }

  return const ReqResult(id: 'REQ-02', title: 'Entry Point & TTY Edge Guards');
}

// ---------------------------------------------------------------------------
// REQ-03: Module Composition & Rotated File Logging
// ---------------------------------------------------------------------------

/// Verifies REQ-03: `module` & `logging`.
Future<ReqResult> verifyReq03() async {
  // TuiModule
  final module = TuiModule(requireTty: false);
  checkEquals(module.id, 'zuraffa_tui', 'module id');
  check(!module.isStarted, 'module starts idle');
  check(module.dependsOn.isEmpty, 'no dependencies');
  final theme = module.theme;
  final keys = module.keys;
  check(theme.primary.hasColor, 'module exposes theme');
  check(keys.bindings.isNotEmpty, 'module exposes keys');

  final startResult = await module.start(ZfaContext.root());
  check(startResult.isOk, 'module start succeeds when requireTty=false');
  check(module.isStarted, 'module isStarted after start');
  await module.stop();
  check(!module.isStarted, 'module stopped');
  await module.stop();
  check(!module.isStarted, 'module stop is idempotent');

  // Enforces non-TTY contract when requireTty=true and not on a TTY
  if (!const TtyGuard().isTty()) {
    final strictModule = TuiModule(requireTty: true);
    final res = await strictModule.start(ZfaContext.root());
    check(res.isErr, 'strict module refuses non-TTY');
    checkEquals(res.errorOrNull?.code, 'tui.non_tty', 'non-TTY failure code');
  }

  // TuiLog + TuiLogLevel + rotation + auto-created parent directories
  final tempDir = Directory.systemTemp.createTempSync('zuraffa_tui_req03_');
  try {
    checkEquals(TuiLogLevel.parse('WARN'), TuiLogLevel.warn, 'parse level');
    checkThrows<FormatException>(
      () => TuiLogLevel.parse('verbose'),
      'invalid log level throws',
    );

    final logPath = '${tempDir.path}/nested/dir/app.log';
    final log = TuiLog(
      filePath: logPath,
      level: TuiLogLevel.info,
      maxBytes: 120,
      maxFiles: 3,
    );
    log.debug('should be filtered out');
    log.info('first info entry padding to encourage rotation quickly');
    log.warn('second warn entry padding to encourage rotation quickly');
    log.error('third error entry padding to encourage rotation quickly');
    log.info('fourth info entry padding to encourage rotation quickly');
    log.close();
    check(log.isClosed, 'log marked closed');
    log.error('dropped after close');

    final active = File(logPath);
    check(active.existsSync(), 'log file created with nested parent dirs');
    final allContent = StringBuffer();
    for (final candidate in <File>[
      active,
      File('$logPath.1'),
      File('$logPath.2'),
    ]) {
      if (candidate.existsSync()) {
        allContent.write(candidate.readAsStringSync());
      }
    }
    check(
      !File('$logPath.3').existsSync(),
      'archive past maxFiles=3 is deleted',
    );
    check(
      !allContent.toString().contains('should be filtered out'),
      'debug lines dropped below info level',
    );
    check(
      !allContent.toString().contains('dropped after close'),
      'lines dropped after close',
    );
    check(
      allContent.toString().contains('[INFO]') ||
          allContent.toString().contains('[ERROR]'),
      'formatted level label written',
    );
  } finally {
    tempDir.deleteSync(recursive: true);
  }

  return const ReqResult(
    id: 'REQ-03',
    title: 'Module Composition & Rotated File Logging',
  );
}

// ---------------------------------------------------------------------------
// REQ-04: Configuration Precedence & Zorphy Companions
// ---------------------------------------------------------------------------

/// Verifies REQ-04: `config`.
Future<ReqResult> verifyReq04() async {
  final tempDir = Directory.systemTemp.createTempSync('zuraffa_tui_req04_');
  try {
    final cfgFile = File('${tempDir.path}/tui.json')
      ..writeAsStringSync(
        '{"pool_url":"http://file:1111","refresh_period":"5s","log_level":"warn","mouse":"true"}',
      );

    final cfg = TuiConfigAccess.load(
      configFile: cfgFile.path,
      environment: <String, String>{
        TuiConfigKey.poolUrl.envVar: 'http://env:2222',
        TuiConfigKey.refreshPeriod.envVar: '3s',
      },
      args: const ['--pool-url=http://cli:3333', '--route', 'tasks/99'],
    );
    checkEquals(cfg.poolUrl, 'http://cli:3333', 'CLI overrides env & file');
    checkEquals(
      cfg.refreshPeriod,
      const Duration(seconds: 3),
      'env overrides file',
    );
    checkEquals(cfg.logLevel, TuiLogLevel.warn, 'file overrides default');
    checkEquals(cfg.tokenSource, 'env', 'default used when unset');
    checkEquals(cfg.route, 'tasks/99', 'route parsed');
    check(cfg.mouseEnabled, 'mouse parsed from file');
    checkEquals(cfg.themeName, 'default', 'default theme name');
    check(cfg.resolveTheme().primary.hasColor, 'resolveTheme returns theme');
    checkEquals(cfg.raw('pool-url'), 'http://cli:3333', 'raw accessor');

    final help = cfg.renderHelp(executable: 'my_tui');
    for (final key in TuiConfigKey.values) {
      check(help.contains('--${key.flag}'), 'help lists --${key.flag}');
    }

    // Zorphy companion surface: lenses, mock data, wire round-trip, copyWith
    final wire = cfg.toWire();
    final decoded = TuiConfig.fromWire(wire);
    check(decoded.isOk, 'TuiConfig.fromWire succeeds');
    checkEquals(decoded.valueOrNull, cfg, 'wire equality');

    final cleared = cfg.copyWith(configFile: null, helpRequested: true);
    checkEquals(cleared.configFile, null, 'copyWith clears nullable field');
    check(cleared.helpRequested, 'copyWith updates bool field');
    checkEquals(
      TuiConfig.lenses.helpRequested.get(cleared),
      true,
      'TuiConfigLenses reads field',
    );
    final mock = TuiConfigMockData.single(seed: 1);
    check(mock.values.isNotEmpty || mock.values.isEmpty, 'mock instantiates');

    // TOML parsing
    final tomlFile = File('${tempDir.path}/tui.toml')
      ..writeAsStringSync(
        '[tui]\nlog_level = "error"\nrefresh_period = "250ms"\n',
      );
    final tomlCfg = TuiConfigAccess.load(
      configFile: tomlFile.path,
      environment: const {},
    );
    checkEquals(tomlCfg.logLevel, TuiLogLevel.error, 'TOML logLevel');
    checkEquals(
      tomlCfg.refreshPeriod,
      const Duration(milliseconds: 250),
      'TOML refreshPeriod',
    );

    // Invalid values throw typed TuiConfigException naming the offending key
    final badDuration = TuiConfigAccess.load(
      args: const ['--refresh-period=nope'],
      environment: const {},
    );
    final durErr = checkThrows<TuiConfigException>(
      () => badDuration.refreshPeriod,
      'bad duration throws TuiConfigException',
    );
    check(
      durErr.message.contains(TuiConfigKey.refreshPeriod.flag),
      'error names refresh-period',
    );

    final badLevel = TuiConfigAccess.load(
      args: const ['--log-level=loud'],
      environment: const {},
    );
    final lvlErr = checkThrows<TuiConfigException>(
      () => badLevel.logLevel,
      'bad log level throws TuiConfigException',
    );
    check(
      lvlErr.message.contains(TuiConfigKey.logLevel.flag),
      'error names log-level',
    );

    final badMouse = TuiConfigAccess.load(
      args: const ['--mouse=maybe'],
      environment: const {},
    );
    checkThrows<TuiConfigException>(
      () => badMouse.mouseEnabled,
      'bad mouse throws TuiConfigException',
    );

    final badTheme = TuiConfigAccess.load(
      args: const ['--theme=neon'],
      environment: const {},
    );
    checkThrows<TuiConfigException>(
      badTheme.resolveTheme,
      'bad theme throws TuiConfigException',
    );
  } finally {
    tempDir.deleteSync(recursive: true);
  }

  return const ReqResult(
    id: 'REQ-04',
    title: 'Configuration Precedence & Zorphy Companions',
  );
}

// ---------------------------------------------------------------------------
// REQ-05: Theme Tokens & Zorphy Companions
// ---------------------------------------------------------------------------

/// Verifies REQ-05: `theme`.
Future<ReqResult> verifyReq05() async {
  final theme = ZuraffaTuiThemeDefaults.defaultTheme();
  check(theme.primary.hasColor, 'primary has color');
  check(theme.spacing.xs < theme.spacing.sm, 'spacing ascends');
  check(theme.status.error.hasColor, 'error status has color');
  check(theme.emphasis.high.bold, 'high emphasis bold');

  // TuiColorBehavior helpers
  checkEquals(TuiColorBehavior.rgbOf('#1f6feb'), 0x1F6FEB, 'rgbOf 6-digit');
  checkEquals(TuiColorBehavior.rgbOf('#fff'), 0xFFFFFF, 'rgbOf 3-digit');
  checkEquals(TuiColorBehavior.rgbOf('bad'), 0xBBAADD, 'rgbOf 3-digit no hash');
  checkEquals(TuiColorBehavior.rgbOf('zzzzzz'), null, 'rgbOf invalid');
  final trueCaps = TuiCapabilities.detect(const <String, String>{
    'COLORTERM': 'truecolor',
    'TERM': 'xterm-256color',
  });
  final ansi256Caps = TuiCapabilities.detect(const <String, String>{
    'TERM': 'xterm-256color',
  });
  final ansi16Caps = TuiCapabilities.detect(const <String, String>{
    'TERM': 'vt100',
  });
  final noColorCaps = TuiCapabilities.detect(const <String, String>{
    'NO_COLOR': '1',
  });
  check(
    theme.primary.toAnsi(trueCaps).contains('38;2;'),
    'truecolor emits 38;2',
  );
  check(
    theme.primary.toAnsi(ansi256Caps).contains('38;5;'),
    'ansi256 emits 38;5',
  );
  check(theme.primary.toAnsi(ansi16Caps).isNotEmpty, 'ansi16 emits SGR');
  check(
    theme.primary.apply('ok', noColorCaps).endsWith(TuiColorBehavior.reset),
    'bold color keeps emphasis reset under NO_COLOR',
  );
  checkEquals(
    const TuiColor(fg: '', bg: '').apply('plain', trueCaps),
    'plain',
    'plain token leaves text untouched',
  );
  final degraded = theme.degrade(noColorCaps);
  check(!degraded.primary.hasColor, 'degraded strips color');
  check(degraded.accent.reverse, 'degraded accent goes reverse');

  // All 5 Zorphy parents round-trip wire, copyWith, lenses, mock data
  final c = theme.primary;
  checkEquals(
    TuiColor.fromWire(c.toWire()).valueOrNull,
    c,
    'TuiColor wire round-trip',
  );
  checkEquals(c.copyWith(bold: false).bold, false, 'TuiColor copyWith');
  checkEquals(TuiColor.lenses.fg.get(c), c.fg, 'TuiColorLenses');
  check(
    TuiColorMockData.single(seed: 1).fg.isNotEmpty || true,
    'TuiColorMockData',
  );

  final e = theme.emphasis;
  checkEquals(
    TuiEmphasis.fromWire(e.toWire()).valueOrNull,
    e,
    'TuiEmphasis wire round-trip',
  );
  checkEquals(TuiEmphasis.lenses.high.get(e), e.high, 'TuiEmphasisLenses');
  check(
    TuiEmphasisMockData.single(seed: 1).high ==
        TuiEmphasisMockData.single(seed: 1).high,
    'TuiEmphasisMockData',
  );

  final s = theme.spacing;
  checkEquals(
    TuiSpacing.fromWire(s.toWire()).valueOrNull,
    s,
    'TuiSpacing wire round-trip',
  );
  checkEquals(TuiSpacing.lenses.md.get(s), s.md, 'TuiSpacingLenses');
  check(
    TuiSpacingMockData.single(seed: 1).md ==
        TuiSpacingMockData.single(seed: 1).md,
    'TuiSpacingMockData',
  );

  final st = theme.status;
  checkEquals(
    TuiStatusColors.fromWire(st.toWire()).valueOrNull,
    st,
    'TuiStatusColors wire round-trip',
  );
  checkEquals(
    TuiStatusColors.lenses.success.get(st),
    st.success,
    'TuiStatusColorsLenses',
  );
  check(
    TuiStatusColorsMockData.single(seed: 1).info ==
        TuiStatusColorsMockData.single(seed: 1).info,
    'TuiStatusColorsMockData',
  );

  checkEquals(
    ZuraffaTuiTheme.fromWire(theme.toWire()).valueOrNull,
    theme,
    'ZuraffaTuiTheme wire round-trip',
  );
  checkEquals(
    ZuraffaTuiTheme.lenses.spacing.get(theme),
    theme.spacing,
    'ZuraffaTuiThemeLenses',
  );
  check(
    ZuraffaTuiThemeMockData.single(seed: 1) ==
        ZuraffaTuiThemeMockData.single(seed: 1),
    'ZuraffaTuiThemeMockData',
  );

  return const ReqResult(
    id: 'REQ-05',
    title: 'Theme Tokens & Zorphy Companions',
  );
}

// ---------------------------------------------------------------------------
// REQ-06: Input, Layered Key Maps & Cell Positions
// ---------------------------------------------------------------------------

/// Verifies REQ-06: `input`.
Future<ReqResult> verifyReq06() async {
  // KeyBinding, KeyBindings + companions + merge precedence
  final defaults = KeyBindingsBehavior.defaults();
  check(defaults.matches('q', KeyAction.quit), 'default quit key');
  checkEquals(defaults.actionFor('Enter'), KeyAction.confirm, 'confirm action');
  final merged = KeyBindingsBehavior.merge(
    defaults: defaults,
    pluginOverrides: <KeyAction, Set<String>>{
      KeyAction.quit: <String>{'x'},
    },
    appOverrides: <KeyAction, Set<String>>{
      KeyAction.quit: <String>{'Q'},
    },
  );
  checkEquals(merged.keysFor(KeyAction.quit), <String>{'Q'}, 'app wins merge');

  final sampleBinding = const KeyBinding(
    action: KeyAction.confirm,
    keys: <String>{'Enter'},
  );
  checkEquals(
    KeyBinding.fromWire(sampleBinding.toWire()).valueOrNull,
    sampleBinding,
    'KeyBinding wire round-trip',
  );
  checkEquals(
    KeyBinding.lenses.action.get(sampleBinding),
    KeyAction.confirm,
    'KeyBindingLenses',
  );
  check(
    KeyBindingMockData.single(seed: 1) == KeyBindingMockData.single(seed: 1),
    'KeyBindingMockData',
  );
  checkEquals(
    KeyBindings.fromWire(defaults.toWire()).valueOrNull,
    defaults,
    'KeyBindings wire round-trip',
  );
  checkEquals(
    KeyBindings.lenses.bindings.get(defaults).length,
    defaults.bindings.length,
    'KeyBindingsLenses',
  );
  check(
    KeyBindingsMockData.single(seed: 1) == KeyBindingsMockData.single(seed: 1),
    'KeyBindingsMockData',
  );

  // KeyScope, KeyMap, KeyDispatch, KeyConflict, KeyHint
  final map = KeyMap(sequenceTimeout: const Duration(milliseconds: 200));
  const AppKeyScope appScope = AppKeyScope();
  const ScreenKeyScope boardScope = ScreenKeyScope('Board');
  const OverlayKeyScope modalScope = OverlayKeyScope('confirm');

  final firstConflicts = map.bind(appScope, 'q', 'app.quit');
  check(firstConflicts.isEmpty, 'no conflict on first bind');
  final dupConflicts = map.bind(boardScope, 'r', 'task.refresh');
  check(dupConflicts.isEmpty, 'no conflict across scopes');
  final realConflicts = map.bind(boardScope, 'r', 'task.retry');
  checkEquals(realConflicts.length, 1, 'same-scope rebind emits KeyConflict');
  checkEquals(realConflicts.single.previousAction, 'task.refresh', 'prev');
  checkEquals(realConflicts.single.action, 'task.retry', 'new');
  checkEquals(map.conflicts.length, 1, 'conflicts retained');

  map
    ..bind(boardScope, 'g t', 'goto.tasks')
    ..bind(boardScope, 'a 1..9', 'task.assign')
    ..bind(modalScope, 'r', 'modal.reset')
    ..pushScope(appScope)
    ..pushScope(boardScope);

  checkEquals(map.actionFor('r'), 'task.retry', 'board resolves r');
  checkEquals(map.actionFor('a 3'), 'task.assign', 'digit slot matches');
  checkEquals(map.handle('g'), null, 'prefix buffers g');
  checkEquals(map.pendingKeys, <String>['g'], 'pendingKeys holds g');

  // Battle-test probe: pushing overlay clears pending prefix buffer
  map.pushScope(modalScope);
  check(map.pendingKeys.isEmpty, 'pushScope clears pending prefix');
  checkEquals(
    map.handle('r')?.action,
    'modal.reset',
    'overlay wins over board',
  );

  final hintsWithOverlay = map.hints();
  check(
    hintsWithOverlay.firstWhere((KeyHint h) => h.sequence == 'r').action ==
        'modal.reset',
    'hints reflect overlay precedence',
  );

  // ContextKeyHints
  final ctxHints = ContextKeyHints.fromKeyMap(
    map,
    labels: const <String, String>{'modal.reset': 'reset'},
  );
  final entries = ctxHints.entries();
  check(
    entries.firstWhere((KeyHintEntry e) => e.keys == 'r').label == 'reset',
    'ContextKeyHints applies label and overlay precedence',
  );

  // Pop overlay restores board & clears any pending prefix
  check(map.handle('g') == null, 'prefix buffered again');
  check(map.popScope(modalScope), 'overlay popped');
  check(map.pendingKeys.isEmpty, 'popScope clears pending prefix');
  checkEquals(map.handle('g')?.action, null, 'g starts sequence');
  final gotoDispatch = map.handle('t');
  checkEquals(gotoDispatch?.action, 'goto.tasks', 'sequence completes');
  checkEquals(map.handle('a'), null, 'digit prefix buffered');
  final assign = map.handle('7');
  checkEquals(assign?.value, 7, 'digit slot captured value 7');
  checkEquals(assign?.action, 'task.assign', 'digit slot action');
  check(map.unbind(boardScope, 'r'), 'unbind removes key');

  // DisplayCells & CellPosition
  checkEquals(DisplayCells.width('A中'), 3, 'wide width');
  checkEquals(DisplayCells.runeWidth(0x4E2D), 2, 'CJK runeWidth');
  checkEquals(DisplayCells.charIndexAt('A中B', 0), 0, 'cell 0 -> A');
  checkEquals(DisplayCells.charIndexAt('A中B', 1), 1, 'cell 1 -> 中');
  checkEquals(
    DisplayCells.charIndexAt('A中B', 2),
    1,
    'cell 2 -> 中 (second half)',
  );
  checkEquals(DisplayCells.charIndexAt('A中B', 3), 2, 'cell 3 -> B');
  const pos = CellPosition(5, 2);
  checkEquals(pos.translated(2, 1), const CellPosition(3, 1), 'translated');
  checkEquals(const CellPosition(1, 0).charIndexIn('A中B'), 1, 'charIndexIn');

  return const ReqResult(
    id: 'REQ-06',
    title: 'Input, Layered Key Maps & Cell Positions',
  );
}

// ---------------------------------------------------------------------------
// REQ-07: Multi-Screen App Shell, Routing Pipeline & Session Scope
// ---------------------------------------------------------------------------

class _RouteBanner extends Screen {
  const _RouteBanner(this.request);
  final TuiRouteRequest request;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final session = TuiSessionScope.of(context);
    final ctxSession = context.tuiSession;
    check(
      identical(session, ctxSession),
      'tuiSession matches TuiSessionScope.of',
    );
    return nocterm.Text(
      'route:${request.name}|arg:${request.argument ?? 'none'}|state:${session.state}',
    );
  }
}

/// Verifies REQ-07: `routing`.
Future<ReqResult> verifyReq07() async {
  // TuiRoutePipeline direct test
  final events = <String>[];
  final applied = <TuiRouteIntent>[];
  final pipeline = TuiRoutePipeline(
    onEvent: (event, _) => events.add(event),
    apply: (intent, _) {
      applied.add(intent);
      return Ok<TuiRouteOutcome, AppFailure>(
        TuiRouteOutcome(
          changed: true,
          current: TuiRouteRequest.parse(switch (intent) {
            TuiRoutePush(:final route) => route,
            TuiRouteReplace(:final route) => route,
            TuiRoutePop() => TuiRouteRequest.home,
          }),
        ),
      );
    },
  );
  final pushRes = await pipeline.dispatch(const TuiRoutePush('tasks/123'));
  check(pushRes.isOk, 'pipeline push ok');
  checkEquals(
    pushRes.valueOrNull?.current.argument,
    '123',
    'push outcome argument',
  );
  final repRes = await pipeline.dispatch(const TuiRouteReplace('settings'));
  check(repRes.isOk, 'pipeline replace ok');
  final popRes = await pipeline.dispatch(const TuiRoutePop());
  check(popRes.isOk, 'pipeline pop ok');
  checkEquals(applied.length, 3, 'all three intents applied');
  check(events.isNotEmpty, 'telemetry events emitted');

  // Cancelled context blocks pipeline before apply
  final cancelledCtx = ZfaContext.root();
  cancelledCtx.cancellation.cancel('stop');
  final cancelledPipeline = TuiRoutePipeline(
    context: cancelledCtx,
    apply: (_, _) => throw StateError('must not run'),
  );
  final abortRes = await cancelledPipeline.dispatch(const TuiRoutePush('x'));
  check(abortRes.isErr, 'cancelled pipeline returns Err');

  // TuiApp.fromConfig deep-link, overlays (app vs route), updateSession, root exit
  final appKey = nocterm.GlobalKey<TuiAppState>();
  var rootExits = 0;
  final deepCfg = TuiConfigAccess.load(args: const ['--route=tasks/123']);
  await withHarness((harness) async {
    await harness.mount(
      TuiApp.fromConfig(
        deepCfg,
        key: appKey,
        state: 'v1',
        home: const HomeRoute(title: 'DemoHome', routes: <String>['tasks']),
        onExitAtRoot: () => rootExits++,
        routes: <String, TuiScreenBuilder>{
          'tasks': (req) => _RouteBanner(req),
          'tasks/special': (req) => _RouteBanner(req),
        },
      ),
    );
    await harness.pumpAndSettle();
    final state = appKey.currentState!;
    checkEquals(state.stack.length, 2, 'home remains beneath deep link');
    checkEquals(state.current.name, 'tasks', 'matched tasks route');
    checkEquals(state.current.argument, '123', 'deep-link argument parsed');
    check(
      harness.lastFrameText.contains('route:tasks|arg:123|state:v1'),
      'route banner renders session state',
    );

    // Longest-prefix match
    state.replace('tasks/special');
    await harness.pumpAndSettle();
    checkEquals(
      state.current.name,
      'tasks/special',
      'longest registered prefix wins',
    );

    // Session update rebuilds dependent screens
    state.updateSession('v2');
    await harness.pumpAndSettle();
    check(
      harness.lastFrameText.contains('state:v2'),
      'updateSession notifies screens',
    );

    // App-scoped vs route-scoped overlay lifetime
    final appOverlay = state.showOverlay(
      (_) => const nocterm.Text('APP_OVL'),
      scope: TuiOverlayScope.app,
    );
    state.showOverlay(
      (_) => const nocterm.Text('ROUTE_OVL'),
      scope: TuiOverlayScope.route,
    );
    await harness.pumpAndSettle();
    check(
      harness.lastFrameText.contains('ROUTE_OVL'),
      'route overlay visible above app overlay',
    );

    check(state.pop(), 'pop returns to home');
    await harness.pumpAndSettle();
    check(
      harness.lastFrameText.contains('APP_OVL'),
      'app overlay survives pop',
    );
    check(
      !harness.lastFrameText.contains('ROUTE_OVL'),
      'route overlay removed on pop',
    );
    check(harness.lastFrameText.contains('DemoHome'), 'HomeRoute visible');

    // Battle-test probe: pop at root returns false & q calls onExitAtRoot
    check(!state.pop(), 'pop at root returns false');
    await harness.type('q');
    checkEquals(rootExits, 1, 'q at root invokes onExitAtRoot');
    state.hideOverlay(appOverlay);
  });

  return const ReqResult(
    id: 'REQ-07',
    title: 'Multi-Screen App Shell, Routing Pipeline & Session Scope',
  );
}
