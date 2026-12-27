/// Requirements REQ-12 through REQ-15: widgets (display, nav, split, logs,
/// forms, overlays, flash, chrome, mouse) and operator console packaging.
library;

import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_tui/zuraffa_tui.dart';

import 'headless_harness.dart';
import 'req_runner.dart';

bool _ignoreKeyEvent(nocterm.KeyboardEvent event) => false;

class _RowItem {
  const _RowItem(this.id, this.name, this.score);
  final String id;
  final String name;
  final int score;
}

class _TreeNode {
  const _TreeNode(
    this.name,
    this.status, [
    this.children = const <_TreeNode>[],
  ]);
  final String name;
  final TreeStatus status;
  final List<_TreeNode> children;
}

class _FakeUrlOpener implements UrlOpener {
  final List<String> opened = <String>[];

  @override
  Future<void> open(String url) async => opened.add(url);
}

// ---------------------------------------------------------------------------
// REQ-12: Widgets — Display, Tables, Navigation & Lists
// ---------------------------------------------------------------------------

/// Verifies REQ-12: display, tables, navigation, lists, and re-exports.
Future<ReqResult> verifyReq12() async {
  // Touch all 19 re-exported nocterm_plus primitives cleanly.
  final reExports = <nocterm.Component>[
    const Text(
      'hello',
      style: TextStyle(
        color: Color(0xFFFFFF),
        fontWeight: FontWeight.bold,
        fontStyle: FontStyle.italic,
      ),
    ),
    const SizedBox(width: 1, height: 1),
    const Row(children: <nocterm.Component>[Text('r'), Spacer(), Text('s')]),
    const Column(
      children: <nocterm.Component>[
        Divider(),
        Center(child: Text('c')),
      ],
    ),
    const Stack(children: <nocterm.Component>[Text('bg')]),
    Scrollbar(child: ListView(children: const <nocterm.Component>[Text('li')])),
    const TextField(),
    const Focusable(
      focused: false,
      onKeyEvent: _ignoreKeyEvent,
      child: Text('f'),
    ),
    const FocusScope(blocking: false, child: Text('fs')),
    const ProgressBar(value: 0.5),
  ];
  checkEquals(reExports.length, 10, 're-exported widgets instantiate');
  // Touch Navigator type explicitly.
  final List<Type> navigatorTypes = <Type>[Navigator];
  checkEquals(navigatorTypes.single, Navigator, 'Navigator re-exported');

  // Table (including wide Unicode characters), Container, Progress, Scrollable, GridView
  await withHarness((harness) async {
    await harness.mount(
      Column(
        children: <nocterm.Component>[
          Container(
            child: const Table(
              headers: <String>['ID', 'NAME'],
              rows: <List<String>>[
                <String>['1', '你好'],
                <String>['2', 'alpha'],
              ],
            ),
          ),
          const Table(headers: <String>['EMPTY'], rows: <List<String>>[]),
          const Progress(
            value: 0.5,
            capabilities: TuiCapabilities(
              color: TuiColorDepth.none,
              unicode: false,
            ),
          ),
          GridView(
            crossAxisCount: 2,
            itemCount: 3,
            itemBuilder: (i) => Text('G$i'),
          ),
          const SizedBox(
            height: 2,
            child: Scrollable(child: Text('scrollable-content')),
          ),
        ],
      ),
    );
    final frame = harness.lastFrameText;
    check(frame.contains('ID') && frame.contains('你好'), 'Table renders CJK');
    check(frame.contains('EMPTY'), 'Empty Table renders header');
    check(frame.contains('#'), 'ASCII Progress renders #');
    check(frame.contains('G0') && frame.contains('G2'), 'GridView renders');
    check(frame.contains('scrollable-content'), 'Scrollable renders');
  });

  // DataTable (empty + populated + sorting)
  final rows = <_RowItem>[
    const _RowItem('a', 'beta', 2),
    const _RowItem('b', 'alpha', 1),
  ];
  _RowItem? activated;
  await withHarness((harness) async {
    await harness.mount(
      DataTable<_RowItem>(
        rows: rows,
        rowKey: (r) => r.id,
        onActivate: (r) => activated = r,
        columns: <DataTableColumn<_RowItem>>[
          DataTableColumn<_RowItem>(
            label: 'ID',
            width: 4,
            cell: (r) => DataTableCell(r.id),
          ),
          DataTableColumn<_RowItem>(
            label: 'NAME',
            flex: 1,
            comparator: (a, b) => a.name.compareTo(b.name),
            cell: (r) => DataTableCell(r.name),
          ),
          DataTableColumn<_RowItem>(
            label: 'SCORE',
            width: 6,
            comparator: (a, b) => a.score.compareTo(b.score),
            cell: (r) => DataTableCell('${r.score}'),
          ),
        ],
      ),
    );
    check(harness.lastFrameText.contains('beta'), 'DataTable renders rows');
    await harness.press('enter');
    checkEquals(activated?.id, 'a', 'DataTable Enter activates first row');
  });

  await withHarness((harness) async {
    await harness.mount(
      DataTable<_RowItem>(
        rows: const <_RowItem>[],
        emptyState: const Text('NO_DATA'),
        columns: <DataTableColumn<_RowItem>>[
          DataTableColumn<_RowItem>(
            label: 'ID',
            cell: (r) => DataTableCell(r.id),
          ),
        ],
      ),
    );
    check(harness.lastFrameText.contains('NO_DATA'), 'DataTable emptyState');
  });

  // SelectableList
  String? selectedItem;
  await withHarness((harness) async {
    await harness.mount(
      SelectableList(
        items: const <String>['one', 'two', 'three'],
        onSelect: (item) => selectedItem = item,
      ),
    );
    await harness.press('down');
    await harness.press('enter');
    checkEquals(selectedItem, 'two', 'SelectableList arrow + Enter');
  });

  // TreeView + TreeStatus
  final rootNode = const _TreeNode('root', TreeStatus.open, <_TreeNode>[
    _TreeNode('child', TreeStatus.locked),
    _TreeNode('done-child', TreeStatus.done),
  ]);
  final expandedEvents = <bool>[];
  await withHarness((harness) async {
    await harness.mount(
      TreeView<_TreeNode>(
        roots: <_TreeNode>[rootNode],
        labelOf: (n) => n.name,
        childrenOf: (n) => n.children,
        statusOf: (n) => n.status,
        onExpansionChanged: (_, exp) => expandedEvents.add(exp),
      ),
    );
    check(harness.lastFrameText.contains('root'), 'TreeView shows root');
    check(!harness.lastFrameText.contains('done-child'), 'initially collapsed');
    await harness.press('right');
    check(harness.lastFrameText.contains('done-child'), 'expanded on right');
    checkEquals(expandedEvents, <bool>[true], 'onExpansionChanged fired');
    await harness.press('left');
    check(!harness.lastFrameText.contains('done-child'), 'collapsed on left');
  });

  // TabBar + TabView + TabPage
  int? changedTab;
  await withHarness((harness) async {
    await harness.mount(
      TabView(
        showDigits: true,
        onChanged: (idx) => changedTab = idx,
        pages: <TabPage>[
          TabPage(
            label: 'First',
            builder: () => const Text('PAGE_ONE'),
            hints: const <KeyHint>[
              KeyHint(scope: KeyScope.app, sequence: 'q', action: 'quit'),
            ],
          ),
          TabPage(label: 'Second', builder: () => const Text('PAGE_TWO')),
        ],
      ),
    );
    check(harness.lastFrameText.contains('PAGE_ONE'), 'initial tab renders');
    await harness.type('2');
    checkEquals(changedTab, 1, 'digit key switches tab');
    check(harness.lastFrameText.contains('PAGE_TWO'), 'second tab renders');
  });

  await withHarness((harness) async {
    await harness.mount(
      const TabBar(labels: <String>['A', 'B'], activeIndex: 0),
    );
    check(harness.lastFrameText.contains('[A]'), 'TabBar marks active tab');
  });

  // LinkText
  final fakeOpener = _FakeUrlOpener();
  String? copiedUrl;
  await withHarness((harness) async {
    await harness.mount(
      LinkText(
        url: 'https://zuraffa.com',
        label: 'Zuraffa',
        focused: true,
        opener: fakeOpener,
        copy: (text) => copiedUrl = text,
        capabilities: const TerminalCapabilities(
          hyperlinks: true,
          clipboard: true,
        ),
      ),
    );
    check(harness.lastFrameText.contains('Zuraffa'), 'LinkText renders label');
    await harness.type('o');
    await harness.type('y');
    await Future<void>.delayed(Duration.zero);
    checkEquals(fakeOpener.opened, <String>['https://zuraffa.com'], 'open key');
    checkEquals(copiedUrl, 'https://zuraffa.com', 'yank key');
  });

  return const ReqResult(
    id: 'REQ-12',
    title: 'Widgets — Display, Tables, Navigation & Lists',
  );
}

// ---------------------------------------------------------------------------
// REQ-13: Widgets — Split Panes & Streaming Log Viewer
// ---------------------------------------------------------------------------

/// Verifies REQ-13: `SidebarDetail`, `SplitPane`, `LogBuffer`, `LogViewer`.
Future<ReqResult> verifyReq13() async {
  // LogBuffer ring buffer eviction
  final buffer = LogBuffer(maxLines: 2);
  check(buffer.isEmpty, 'LogBuffer starts empty');
  checkEquals(buffer.add(LogLine('one')), null, 'first add drops nothing');
  checkEquals(buffer.add(LogLine('two')), null, 'second add drops nothing');
  final dropped = buffer.add(LogLine('three'));
  checkEquals(dropped?.text, 'one', 'oldest entry evicted');
  checkEquals(buffer.droppedCount, 1, 'droppedCount incremented');
  checkEquals(buffer.length, 2, 'length bounded at maxLines');
  checkEquals(buffer.last?.text, 'three', 'last is newest line');

  // LogLineParsers across all severities + malformed JSON fallback
  final LogLineParser standardParser = LogLineParsers.standard;
  final errLine = standardParser('2026-12-15T10:46:00Z [ERROR] boom', 0);
  checkEquals(errLine.severity, LogSeverity.error, 'parsed ERROR severity');
  check(errLine.timestamp != null, 'parsed ISO timestamp');
  final traceLine = standardParser('TRACE detail', 1);
  checkEquals(traceLine.severity, LogSeverity.trace, 'parsed TRACE');
  final debugLine = standardParser('DEBUG detail', 2);
  checkEquals(debugLine.severity, LogSeverity.debug, 'parsed DEBUG');
  final warnLine = standardParser('WARN detail', 3);
  checkEquals(warnLine.severity, LogSeverity.warning, 'parsed WARN');
  final fatalLine = standardParser('FATAL detail', 4);
  checkEquals(fatalLine.severity, LogSeverity.fatal, 'parsed FATAL');
  final malformed = standardParser('{bad json', 5);
  checkEquals(
    malformed.severity,
    LogSeverity.info,
    'malformed falls back info',
  );
  checkEquals(malformed.text, '{bad json', 'malformed text preserved');

  // SidebarDetail + SplitPane (fixed + percentage + collapse/restore)
  await withHarness((harness) async {
    await harness.mount(
      const SidebarDetail(
        sidebarWidth: 16,
        sidebar: Text('SIDE'),
        detail: Text('DETAIL'),
      ),
    );
    check(
      harness.lastFrameText.contains('SIDE') &&
          harness.lastFrameText.contains('DETAIL'),
      'SidebarDetail renders both panes',
    );
  });

  final sizes = <double>[];
  final focuses = <SplitPaneFocus>[];
  final collapses = <bool>[];
  await withHarness((harness) async {
    await harness.mount(
      SplitPane(
        initialSize: 0.3,
        sizing: SplitPaneSizing.percentage,
        minFirst: 0.2,
        maxFirst: 0.5,
        collapsedSummary: 'menu',
        onSizeChanged: sizes.add,
        onFocusChanged: focuses.add,
        onCollapsedChanged: collapses.add,
        first: const Text('FIRST_PANE'),
        second: const Text('SECOND_PANE'),
      ),
    );
    check(
      harness.lastFrameText.contains('FIRST_PANE'),
      'SplitPane percentage renders first pane',
    );
    await harness.press('tab');
    checkEquals(focuses.last, SplitPaneFocus.separator, 'focus moves to sep');
    await harness.press('right');
    check(sizes.isNotEmpty && sizes.last > 0.3, 'separator resize grows pane');
    await harness.type('c');
    checkEquals(collapses.last, true, 'c collapses pane');
    check(harness.lastFrameText.contains('menu'), 'collapsed summary shown');
    await harness.type('c');
    checkEquals(collapses.last, false, 'c restores pane');
  });

  // Vertical fixed SplitPane + streaming LogViewer
  final logStream = StreamController<String>.broadcast();
  try {
    await withHarness((harness) async {
      await harness.mount(
        SplitPane(
          axis: nocterm.Axis.vertical,
          sizing: SplitPaneSizing.fixed,
          initialSize: 3,
          first: const Text('TOP'),
          second: LogViewer(
            stream: logStream.stream,
            initialLines: const <String>['2026-12-15T10:46:00Z [INFO] boot ok'],
            maxLines: 5,
            showLineNumbers: true,
            showTimestamps: true,
            parser: LogLineParsers.standard,
          ),
        ),
      );
      check(harness.lastFrameText.contains('boot ok'), 'initial log shown');
      logStream.add('2026-12-15T10:46:01Z [WARN] retry scheduled');
      await Future<void>.delayed(Duration.zero);
      await harness.pumpAndSettle();
      check(
        harness.lastFrameText.contains('retry scheduled'),
        'streamed log line rendered',
      );
    });
  } finally {
    await logStream.close();
  }

  return const ReqResult(
    id: 'REQ-13',
    title: 'Widgets — Split Panes & Streaming Log Viewer',
  );
}

// ---------------------------------------------------------------------------
// REQ-14: Widgets — Forms, Overlays, Flash, Chrome & Mouse
// ---------------------------------------------------------------------------

/// Verifies REQ-14: forms, multi-select, stepper, flash, mouse, chrome, overlays.
Future<ReqResult> verifyReq14() async {
  // TuiForm + TuiFormController + TuiFormField + TuiTextField + MultiSelect + NumberStepper
  final formController = TuiFormController();
  var textValue = '';
  var submittedCount = 0;
  await withHarness((harness) async {
    await harness.mount(
      TuiForm(
        controller: formController,
        onSubmit: () => submittedCount++,
        fields: <TuiFormField>[
          TuiFormField(
            label: 'Name',
            validator: () => textValue.isEmpty ? 'required' : null,
            child: TuiTextField(
              value: textValue,
              placeholder: 'Enter name',
              onChanged: (v) => textValue = v,
            ),
          ),
        ],
      ),
    );
    check(!formController.isValid, 'empty required form is invalid');
    await harness.press('enter');
    checkEquals(submittedCount, 0, 'invalid form blocks submit');
    await harness.type('ada');
    await harness.pumpAndSettle();
    check(formController.isValid, 'form valid after input');
    await harness.press('enter');
    checkEquals(submittedCount, 1, 'valid form submits');
  });

  // MultiSelect
  Set<String>? committed;
  await withHarness((harness) async {
    await harness.mount(
      MultiSelect<String>(
        items: const <String>['kimi', 'browser', 'zcode'],
        initialSelected: const <String>{'kimi'},
        onCommit: (sel) => committed = sel,
      ),
    );
    await harness.press('down');
    await harness.press('space');
    await harness.press('enter');
    checkEquals(committed, <String>{
      'kimi',
      'browser',
    }, 'MultiSelect toggles and commits set');
  });

  // NumberStepper clamps between min/max
  var stepped = 2;
  await withHarness((harness) async {
    await harness.mount(
      NumberStepper(
        value: stepped,
        min: 1,
        max: 3,
        onChanged: (v) => stepped = v,
      ),
    );
    await harness.type('+');
    await harness.type('+');
    checkEquals(stepped, 3, 'NumberStepper clamped at max');
    await harness.type('-');
    await harness.type('-');
    await harness.type('-');
    checkEquals(stepped, 1, 'NumberStepper clamped at min');
  });

  // FlashController + FlashHost + FlashMessage + FlashSeverity (rapid back-to-back)
  final flashController = FlashController(timeout: const Duration(seconds: 2));
  await withHarness((harness) async {
    await harness.mount(
      Column(
        children: <nocterm.Component>[
          FlashHost(
            controller: flashController,
            capabilities: const TuiCapabilities(
              color: TuiColorDepth.none,
              unicode: false,
            ),
          ),
          const Text('BODY'),
        ],
      ),
    );
    flashController.show('first', severity: FlashSeverity.info);
    flashController.show('second', severity: FlashSeverity.error);
    await harness.pump();
    checkEquals(flashController.pendingCount, 2, 'back-to-back flashes queued');
    check(harness.lastFrameText.contains('X second'), 'top flash shown ASCII');
    check(flashController.advance(const Duration(seconds: 2)), 'auto-dismiss');
    await harness.pump();
    checkEquals(
      flashController.current?.message,
      'first',
      'previous flash returns',
    );
  });
  checkEquals(
    const FlashMessage('ok', severity: FlashSeverity.success).severity,
    FlashSeverity.success,
    'FlashMessage constructs cleanly',
  );
  flashController.dispose();

  // StatusBar, StatusItem, TuiSeverity, KeyHintBar, KeyHintEntry, MouseTarget, WheelDirection
  final wheelEvents = <WheelDirection>[];
  await withHarness((harness) async {
    await harness.mount(
      Column(
        children: <nocterm.Component>[
          MouseTarget(
            onScroll: wheelEvents.add,
            child: const Text('WHEEL_AREA'),
          ),
          const StatusBar(
            left: StatusItem('pool', severity: TuiSeverity.normal),
            center: StatusItem('ready', severity: TuiSeverity.success),
            right: StatusItem('0 err', severity: TuiSeverity.info),
          ),
          const KeyHintBar(
            hints: <KeyHintEntry>[
              KeyHintEntry('j/k', 'move'),
              KeyHintEntry('q', 'quit'),
            ],
          ),
        ],
      ),
    );
    check(harness.lastFrameText.contains('pool'), 'StatusBar left rendered');
    check(harness.lastFrameText.contains('[j/k] move'), 'KeyHintBar rendered');
    final wheelLine = harness.lastFrameText.split('\n').first;
    final wheelX = wheelLine.indexOf('WHEEL_AREA') + 1;
    check(wheelX > 0, 'MouseTarget child is visible on the first row');
    await harness.sendMouse(
      nocterm.MouseEvent(
        button: nocterm.MouseButton.wheelDown,
        x: wheelX,
        y: 0,
        pressed: true,
      ),
    );
    checkEquals(wheelEvents, <WheelDirection>[
      WheelDirection.down,
    ], 'MouseTarget forwards wheel event');
  });

  // CommandBuilder
  final cmd = TuiCommand<String>(action: (_) async => 'built');
  final cmdFlash = FlashNotifier();
  await withHarness((harness) async {
    await harness.mount(
      CommandBuilder<String>(
        command: cmd,
        flash: cmdFlash,
        builder: (_, state) => switch (state) {
          CommandIdle<String>() => const Text('CMD_IDLE'),
          CommandSuccess<String>(:final value) => Text('CMD_OK:$value'),
          CommandFailure<String>(:final error) => Text('CMD_ERR:$error'),
          CommandRunning<String>() => const SizedBox.shrink(),
        },
      ),
    );
    check(harness.lastFrameText.contains('CMD_IDLE'), 'CommandBuilder idle');
    await cmd.run();
    await harness.pump();
    check(harness.lastFrameText.contains('CMD_OK:built'), 'CommandBuilder ok');
  });
  cmdFlash.dispose();
  cmd.dispose();

  // OverlayHostController, OverlayHost, OverlayEntry, OverlayKeyHandler, ConfirmDialog
  final overlayController = OverlayHostController();
  var confirmed = false;
  var customKeyHandled = false;
  bool customKey(nocterm.KeyboardEvent event) {
    if (event.character == 'x') {
      customKeyHandled = true;
      return true;
    }
    return false;
  }

  await withHarness((harness) async {
    await harness.mount(
      OverlayHost(
        controller: overlayController,
        child: const Text('UNDERNEATH'),
      ),
    );
    final OverlayEntry pushed = overlayController.push(
      ConfirmDialog(
        title: 'Proceed?',
        message: 'Confirm action.',
        initiallyConfirmFocused: true,
        onConfirm: () => confirmed = true,
      ),
      onKey: customKey,
    );
    await harness.pump();
    check(overlayController.isOpen, 'overlay open');
    check(identical(overlayController.top, pushed), 'top matches pushed entry');
    check(harness.lastFrameText.contains('Proceed?'), 'ConfirmDialog visible');
    await harness.type('x');
    check(customKeyHandled, 'OverlayKeyHandler invoked');
    await harness.press('enter');
    await harness.pump();
    check(confirmed, 'ConfirmDialog confirm callback fired');
    check(!overlayController.isOpen, 'ConfirmDialog popped itself');
  });

  return const ReqResult(
    id: 'REQ-14',
    title: 'Widgets — Forms, Overlays, Flash, Chrome & Mouse',
  );
}

// ---------------------------------------------------------------------------
// REQ-15: Pub.dev Compliance & Operator Console Packaging
// ---------------------------------------------------------------------------

/// Verifies REQ-15 by mounting the packaged operator console screen offline.
Future<ReqResult> verifyReq15({
  required Future<void> Function() verifyOperatorConsole,
}) async {
  await verifyOperatorConsole();
  return const ReqResult(
    id: 'REQ-15',
    title: 'Pub.dev Compliance & Operator Console Packaging',
  );
}
