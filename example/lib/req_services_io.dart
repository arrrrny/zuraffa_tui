/// Requirements REQ-08 through REQ-11: command, binding, terminal, and text.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/zuraffa_tui.dart';

import 'req_runner.dart';

// ---------------------------------------------------------------------------
// REQ-08: Command Registry, Run Policies & Flash Notices
// ---------------------------------------------------------------------------

/// Verifies REQ-08: `command`.
Future<ReqResult> verifyReq08() async {
  final registry = TuiCommandRegistry();
  final flash = FlashNotifier();
  final flashLog = <FlashNotice?>[];
  flash.addListener(() => flashLog.add(flash.current));

  final states = <CommandState<String>>[];
  final gate = Completer<void>();
  final cmd = TuiCommand<String>(
    policy: CommandRunPolicy.ignore,
    registry: registry,
    flash: flash,
    successMessage: (value) => 'ok:$value',
    failureMessage: (error) => 'err:$error',
    action: (token) async {
      await gate.future;
      token.throwIfCancelled();
      return 'done';
    },
  );
  cmd.addListener(() => states.add(cmd.state));

  check(cmd.state is CommandIdle<String>, 'starts idle');
  check(!registry.hasPending && registry.canQuit, 'registry initially empty');

  final run1 = cmd.run();
  check(cmd.isRunning && cmd.state is CommandRunning<String>, 'running');
  check(registry.hasPending && !registry.canQuit, 'registry tracks pending');
  checkEquals(registry.pendingCount, 1, 'pendingCount == 1');
  checkEquals(registry.pending.length, 1, 'pending list length == 1');

  // Policy: ignore drops concurrent invocation.
  final ignored = await cmd.run();
  checkEquals(ignored, null, 'ignore policy drops concurrent run');

  gate.complete();
  final result1 = await run1;
  checkEquals(result1, 'done', 'command returns value');
  check(cmd.state is CommandSuccess<String>, 'transitions to CommandSuccess');
  checkEquals(cmd.state.valueOrNull, 'done', 'valueOrNull returns value');
  check(!registry.hasPending, 'registry cleared after settle');
  checkEquals(flash.current?.kind, FlashKind.success, 'success flash emitted');
  checkEquals(flash.current?.text, 'ok:done', 'success flash text');

  // Policy: queue runs subsequent invocation after the first settles.
  final firstGate = Completer<void>();
  var runIndex = 0;
  final queuedCmd = TuiCommand<int>(
    policy: CommandRunPolicy.queue,
    action: (_) async {
      final current = ++runIndex;
      if (current == 1) await firstGate.future;
      return current;
    },
  );
  final q1 = queuedCmd.run();
  final q2 = queuedCmd.run();
  firstGate.complete();
  checkEquals(await q1, 1, 'first queued run returns 1');
  checkEquals(await q2, 2, 'second queued run returns 2');
  queuedCmd.dispose();

  // Failing command -> CommandFailure + failure flash instead of throwing
  final failing = TuiCommand<void>(
    registry: registry,
    flash: flash,
    failureMessage: (e) => 'boom:$e',
    action: (_) async => throw StateError('disk full'),
  );
  final failVal = await failing.run();
  checkEquals(failVal, null, 'failing run returns null');
  check(failing.state is CommandFailure<void>, 'state is CommandFailure');
  check(
    failing.state.errorOrNull is StateError,
    'errorOrNull preserves StateError',
  );
  checkEquals(flash.current?.kind, FlashKind.failure, 'failure flash emitted');
  check(!registry.hasPending, 'registry cleared on failure');
  failing.reset();
  check(failing.state is CommandIdle<void>, 'reset returns to idle');
  failing.dispose();

  // Cancellation returns to idle and ignores late completion.
  final cancelGate = Completer<String>();
  final cancellable = TuiCommand<String>(
    registry: registry,
    action: (_) => cancelGate.future,
  );
  final cancelFuture = cancellable.run();
  cancellable.cancel('user aborted');
  check(cancellable.state is CommandIdle<String>, 'cancel resets to idle');
  check(!registry.hasPending, 'cancel unregisters command');
  cancelGate.complete('stale');
  checkEquals(await cancelFuture, null, 'cancelled run resolves null');
  cancellable.dispose();

  // FlashNotifier show/clear/info/dispose
  flash.show(
    const FlashNotice(
      'heads up',
      kind: FlashKind.info,
      duration: Duration.zero,
    ),
  );
  check(flash.hasMessage, 'flash hasMessage');
  checkEquals(flash.current?.kind, FlashKind.info, 'info flash kind');
  flash.clear();
  check(!flash.hasMessage, 'flash cleared');
  check(flashLog.isNotEmpty, 'flash notified subscribers');
  flash.dispose();
  cmd.dispose();

  // Confirm duplicate registry registrations are identity-deduplicated.
  final tokenObj = Object();
  registry
    ..register(tokenObj)
    ..register(tokenObj);
  checkEquals(registry.pendingCount, 1, 'registry deduplicates identity');
  registry
    ..unregister(tokenObj)
    ..unregister(tokenObj);
  checkEquals(registry.pendingCount, 0, 'double unregister is safe');

  return const ReqResult(
    id: 'REQ-08',
    title: 'Command Registry, Run Policies & Flash Notices',
  );
}

// ---------------------------------------------------------------------------
// REQ-09: Capability-Port & Loopback HTTP Stream Bindings
// ---------------------------------------------------------------------------

class _FakeRequestPort implements TuiRequestPort<String, int> {
  int calls = 0;
  bool shouldFail = false;

  @override
  Future<Result<String, AppFailure>> call(
    int params,
    ZfaContext context,
  ) async {
    calls++;
    if (shouldFail) {
      return Err<String, AppFailure>(AppFailure.network(message: 'offline'));
    }
    return Ok<String, AppFailure>('item-$params-v$calls');
  }
}

class _FakeStreamPort implements TuiStreamPort<int, String> {
  final StreamController<int> controller = StreamController<int>.broadcast();

  @override
  Stream<int> call(String params, ZfaContext context) => controller.stream;

  Future<void> close() => controller.close();
}

/// Verifies REQ-09: `binding`.
Future<ReqResult> verifyReq09() async {
  // RequestPortBinding + BindingState transitions
  final reqPort = _FakeRequestPort();
  final reqValues = <String>[];
  final reqFailures = <AppFailure>[];
  final reqBinding = RequestPortBinding<String, int>(
    port: reqPort,
    params: 7,
    onValue: reqValues.add,
    onFailure: reqFailures.add,
  );
  check(reqBinding.state.isInitial, 'RequestPortBinding starts initial');
  await reqBinding.mount();
  check(reqBinding.state.hasValue && !reqBinding.state.hasFailure, 'loaded');
  checkEquals(reqBinding.value, 'item-7-v1', 'first loaded value');

  reqPort.shouldFail = true;
  await reqBinding.refresh();
  check(reqBinding.state.hasFailure, 'failure surfaced');
  checkEquals(
    reqBinding.value,
    'item-7-v1',
    'last successful value retained on failure',
  );
  checkEquals(reqFailures.length, 1, 'onFailure invoked');
  reqBinding.dispose();

  // StreamPortBinding keeps subscription alive across errors
  final streamPort = _FakeStreamPort();
  final streamBinding = StreamPortBinding<int, String>(
    port: streamPort,
    params: 'tasks',
  );
  await streamBinding.mount();
  streamPort.controller.add(10);
  await Future<void>.delayed(Duration.zero);
  checkEquals(streamBinding.value, 10, 'stream value received');
  streamPort.controller.addError(AppFailure.unexpected(message: 'blip'));
  await Future<void>.delayed(Duration.zero);
  check(streamBinding.state.hasFailure, 'stream failure exposed');
  checkEquals(streamBinding.value, 10, 'stream retains stale value');
  streamPort.controller.add(20);
  await Future<void>.delayed(Duration.zero);
  checkEquals(streamBinding.value, 20, 'stream recovers after error');
  streamBinding.dispose();
  await streamPort.close();

  // RepositoryBinding
  final repoController = StreamController<String>.broadcast();
  final repoBinding = RepositoryBinding<String>(
    source: (_) => repoController.stream,
  );
  await repoBinding.mount();
  repoController.add('repo-ok');
  await Future<void>.delayed(Duration.zero);
  checkEquals(repoBinding.value, 'repo-ok', 'RepositoryBinding received value');
  repoBinding.dispose();
  await repoController.close();

  // HttpBackoff monotonicity up to maxDelay
  final backoff = HttpBackoff(
    initialDelay: const Duration(milliseconds: 50),
    maxDelay: const Duration(milliseconds: 200),
    multiplier: 2,
    jitter: 0,
    random: math.Random(0),
  );
  final d0 = backoff.delayFor(0);
  final d1 = backoff.delayFor(1);
  final d2 = backoff.delayFor(2);
  final d5 = backoff.delayFor(5);
  check(d0 < d1 && d1 < d2, 'backoff grows monotonically');
  checkEquals(
    d5,
    const Duration(milliseconds: 200),
    'backoff caps at maxDelay',
  );

  // Loopback HttpServer + IoHttpStreamTransport + HttpStreamSource (SSE)
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final transport = IoHttpStreamTransport();
  final releaseSse = Completer<void>();
  try {
    server.listen((HttpRequest request) async {
      if (request.uri.path == '/sse') {
        request.response
          ..bufferOutput = false
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType('text', 'event-stream')
          ..write('id: 1\ndata: hello\n\nid: 2\ndata: world\n\n');
        await request.response.flush();
        // Hold the stream open until the client cancels.
        await releaseSse.future;
        try {
          await request.response.close();
        } on Object {
          // The client cancelled, so the socket is already gone.
        }
      } else if (request.uri.path == '/boom') {
        request.response
          ..statusCode = HttpStatus.badRequest
          ..write('nope');
        await request.response.close();
      } else {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      }
    });

    final baseUri = Uri.parse('http://127.0.0.1:${server.port}');
    final sseSource = HttpStreamSource<String>(
      uri: baseUri.resolve('/sse'),
      decode: (payload) => payload,
      transport: transport,
      backoff: backoff,
      maxAttempts: 2,
    );
    final statuses = <HttpStreamStatus>[];
    final statusSub = sseSource.statusChanges.listen(statuses.add);
    final received = <String>[];
    final gotTwo = Completer<void>();
    final sub = sseSource.listen((event) {
      received.add(event);
      if (received.length == 2 && !gotTwo.isCompleted) gotTwo.complete();
    });
    try {
      await gotTwo.future.timeout(const Duration(seconds: 10));
      checkEquals(received, <String>['hello', 'world'], 'SSE payloads decoded');
      checkEquals(sseSource.lastEventId, '2', 'SSE lastEventId tracked');
      checkEquals(sseSource.status, HttpStreamStatus.live, 'status is live');
    } finally {
      await sub.cancel();
      await statusSub.cancel();
      await sseSource.dispose();
      if (!releaseSse.isCompleted) releaseSse.complete();
    }

    // Non-retryable 400 surfaces typed HttpStreamException
    final failSource = HttpStreamSource<String>(
      uri: baseUri.resolve('/boom'),
      decode: (payload) => payload,
      transport: transport,
      maxAttempts: 1,
    );
    try {
      final err = await checkThrowsAsync<HttpStreamException>(
        () => failSource.first,
        'HTTP 400 emits HttpStreamException',
      );
      checkEquals(
        err.statusCode,
        400,
        'HttpStreamException carries statusCode',
      );
      checkEquals(failSource.status, HttpStreamStatus.failed, 'status failed');
    } finally {
      await failSource.dispose();
    }

    // Smoke-test HttpStreamResponse constructor directly
    final direct = HttpStreamResponse(
      statusCode: 200,
      body: Stream<List<int>>.value(utf8.encode('ok')),
    );
    checkEquals(direct.statusCode, 200, 'HttpStreamResponse status');
    await direct.close();
  } finally {
    transport.close();
    await server.close(force: true);
  }

  return const ReqResult(
    id: 'REQ-09',
    title: 'Capability-Port & Loopback HTTP Stream Bindings',
  );
}

// ---------------------------------------------------------------------------
// REQ-10: Terminal Capabilities, Clipboard, Glyphs, Hyperlinks & URL Opener
// ---------------------------------------------------------------------------

/// Verifies REQ-10: `terminal`.
Future<ReqResult> verifyReq10() async {
  // TuiColorDepth + TuiCapabilities
  final trueCaps = TuiCapabilities.detect(const <String, String>{
    'COLORTERM': 'truecolor',
    'TERM': 'xterm-kitty',
    'LANG': 'en_US.UTF-8',
  });
  checkEquals(trueCaps.color, TuiColorDepth.trueColor, 'truecolor detected');
  check(
    trueCaps.supportsColor && trueCaps.unicode && trueCaps.osc8,
    'rich caps',
  );

  final noColor = TuiCapabilities.detect(const <String, String>{
    'COLORTERM': 'truecolor',
    'TERM': 'xterm-256color',
    'NO_COLOR': '1',
  });
  checkEquals(noColor.color, TuiColorDepth.none, 'NO_COLOR disables color');
  check(!noColor.supportsColor, 'supportsColor false');

  final dumb = TuiCapabilities.detect(const <String, String>{'TERM': 'dumb'});
  check(dumb.ascii && !dumb.mouse && !dumb.osc8, 'TERM=dumb downgrades all');

  // TerminalCapabilities
  final termRich = TerminalCapabilities.detect(
    environment: const <String, String>{
      'TERM_PROGRAM': 'WezTerm',
      'TERM': 'xterm-256color',
    },
    isTty: true,
  );
  check(termRich.hyperlinks && termRich.clipboard, 'WezTerm supports OSC8/52');

  final termPiped = TerminalCapabilities.detect(
    environment: const <String, String>{'TERM_PROGRAM': 'WezTerm'},
    isTty: false,
  );
  check(!termPiped.hyperlinks && !termPiped.clipboard, 'non-TTY disables OSC');

  // osc52Sequence + copyToClipboard
  final seq = osc52Sequence('hello');
  check(seq.contains(base64Encode(utf8.encode('hello'))), 'OSC 52 base64');
  check(seq.startsWith('\x1b]52;c;'), 'OSC 52 header');
  checkThrows<ArgumentError>(
    () => osc52Sequence('x', target: 'bad;target'),
    'invalid OSC 52 target rejected',
  );

  String? captured;
  await copyToClipboard(
    'copied!',
    capabilities: const TerminalCapabilities(hyperlinks: true, clipboard: true),
    write: (s) => captured = s,
  );
  check(
    captured != null && captured!.startsWith('\x1b]52;c;'),
    'clipboard wrote',
  );

  await checkThrowsAsync<TuiClipboardException>(
    () => copyToClipboard(
      'blocked',
      capabilities: const TerminalCapabilities(
        hyperlinks: false,
        clipboard: false,
      ),
    ),
    'unsupported terminal throws TuiClipboardException',
  );

  // TuiGlyphs
  checkEquals(
    TuiGlyphs.forCapabilities(trueCaps),
    TuiGlyphs.unicode,
    'unicode',
  );
  checkEquals(
    TuiGlyphs.forCapabilities(dumb),
    TuiGlyphs.ascii,
    'ascii fallback',
  );
  check(
    TuiGlyphs.ascii.values.every((g) => g.codeUnits.every((c) => c < 128)),
    'all ASCII glyphs are 7-bit ASCII',
  );
  checkEquals(TuiGlyphs.toAscii('✓ done…'), 'OK done...', 'toAscii rewrites');

  // osc8 control character stripping (battle-test probe)
  final link = osc8(
    'https://example.com/\x1b\x07path',
    'label\x9c!',
    capabilities: const TerminalCapabilities(
      hyperlinks: true,
      clipboard: false,
    ),
  );
  check(
    link.startsWith('\x1b]8;;https://example.com/path\x1b\\'),
    'URL sanitized',
  );
  check(link.contains('label!'), 'label sanitized');
  final plainLink = osc8(
    'https://example.com',
    'Example',
    capabilities: const TerminalCapabilities(
      hyperlinks: false,
      clipboard: false,
    ),
  );
  checkEquals(plainLink, 'https://example.com', 'plain URL fallback');

  // openerCommand + ProcessUrlOpener (injected fake ProcessStarter)
  checkEquals(
    openerCommand('https://example.com', operatingSystem: 'macos'),
    <String>['open', 'https://example.com'],
    'macos opener',
  );
  checkEquals(
    openerCommand('https://example.com', operatingSystem: 'windows'),
    <String>['explorer.exe', 'https://example.com'],
    'windows opener',
  );
  checkEquals(
    openerCommand('https://example.com', operatingSystem: 'linux'),
    <String>['xdg-open', 'https://example.com'],
    'linux opener',
  );

  final started = <(String, List<String>)>[];
  final opener = ProcessUrlOpener(
    operatingSystem: 'linux',
    start: (exe, args) async => started.add((exe, args)),
  );
  await opener.open('https://zuraffa.com');
  checkEquals(started.single.$1, 'xdg-open', 'fake ProcessStarter called');
  checkEquals(started.single.$2, <String>[
    'https://zuraffa.com',
  ], 'URL passed verbatim');
  checkThrows<ArgumentError>(
    () => opener.open('javascript:alert(1)'),
    'unsupported URL scheme rejected without spawning',
  );
  checkEquals(started.length, 1, 'no process spawned for rejected scheme');
  final UrlOpener typedOpener = opener;
  checkEquals(
    typedOpener.runtimeType,
    ProcessUrlOpener,
    'implements UrlOpener',
  );

  return const ReqResult(
    id: 'REQ-10',
    title: 'Terminal Capabilities, Clipboard, Glyphs, Hyperlinks & URL Opener',
  );
}

// ---------------------------------------------------------------------------
// REQ-11: Unicode Display Width & Wrapping Utilities
// ---------------------------------------------------------------------------

/// Verifies REQ-11: `text`.
Future<ReqResult> verifyReq11() async {
  checkEquals(displayWidth(''), 0, 'empty width');
  checkEquals(displayWidth('abc'), 3, 'ASCII width');
  checkEquals(displayWidth('你好'), 4, 'CJK wide glyphs count as 2');
  checkEquals(
    displayWidth('\x1b[31mhi\x1b[0m'),
    2,
    'ANSI escapes are zero-width',
  );
  checkEquals(displayWidth('e\u0301'), 1, 'combining mark is zero-width');

  final List<DisplayUnit> units = displayUnits('A中').toList();
  checkEquals(
    units.first.runtimeType,
    DisplayUnit,
    'displayUnits yields DisplayUnit',
  );
  checkEquals(units.length, 2, 'two units for A中');
  checkEquals(units[0].width, 1, 'A width 1');
  checkEquals(units[1].width, 2, '中 width 2');

  // clip / clipTail / pad / fit never exceed target width or split wide glyph
  checkEquals(clip('A中B', 0), '', 'clip width 0');
  checkEquals(clip('A中B', 1), 'A', 'clip width 1');
  checkEquals(clip('A中B', 2), 'A', 'clip drops wide glyph that cannot fit');
  checkEquals(clip('中', 1), '', 'clip width 1 on single wide glyph is empty');
  checkEquals(clip('A中B', 3), 'A中', 'clip width 3 fits A中');
  checkEquals(clipTail('A中B', 2), 'B', 'clipTail drops wide glyph');
  checkEquals(clipTail('A中B', 3), '中B', 'clipTail keeps 中B');
  checkEquals(displayWidth(pad('A', 4)), 4, 'pad fills width');
  checkEquals(fit('A中', 5), 'A中  ', 'fit pads to exact width');
  checkEquals(displayWidth(fit('A中B', 2)) <= 2, true, 'fit stays within width');

  // wrap
  checkEquals(wrap('', 10), const <String>[], 'empty wrap');
  final wrapped = wrap('alpha beta gamma', 10);
  check(
    wrapped.every((line) => displayWidth(line) <= 10),
    'wrapped lines fit width 10',
  );
  final hardWrapped = wrap('abcdefghijkl', 5);
  checkEquals(hardWrapped, <String>['abcde', 'fghij', 'kl'], 'hard wrap');

  return const ReqResult(
    id: 'REQ-11',
    title: 'Unicode Display Width & Wrapping Utilities',
  );
}
