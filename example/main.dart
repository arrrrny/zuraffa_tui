/// A runnable operator-console example for `zuraffa_tui`.
///
/// It composes the pieces an operator console needs, all backed by in-memory
/// fake data (no network, no pool, no Flutter):
///
/// * a master-detail [`SidebarDetail`] with a [`Table`] of tasks on the left
///   and a detail pane on the right;
/// * an action-menu overlay and a confirm dialog, hosted by [`TuiApp`]'s
///   overlay host and wired to a fake async command;
/// * a streaming log viewer fed by a fake ticker;
/// * a status bar and a context key hint bar driven by [`KeyMap`].
///
/// Run it with `dart run example/main.dart`. Keys: `j`/`k` move the selection,
/// `a` opens the action menu, `r` runs the selected task, `c` clears the log,
/// `q` quits.
library;

import 'dart:async';
import 'dart:io' show exitCode;
import 'dart:math';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_tui/zuraffa_tui.dart';

Future<void> main(List<String> args) async {
  exitCode =
      await TuiEntry(
        config: const TuiEntryConfig(
          appName: 'operator_console',
          version: '1.0.0',
          description: 'zuraffa_tui operator-console example',
        ),
      ).run(
        const TuiApp(
          home: OperatorConsoleScreen(),
          onExitAtRoot: nocterm.shutdownApp,
        ),
        args: args,
      );
}

/// One fake pool task shown in the master table and the detail pane.
class FakeTask {
  FakeTask({
    required this.id,
    required this.title,
    required this.lane,
    required this.owner,
    this.state = 'queued',
    this.attempts = 1,
  });

  /// The task id, e.g. `t-1042`.
  final String id;

  /// The task title.
  final String title;

  /// The lane that owns the task.
  final String lane;

  /// The operator who filed the task.
  final String owner;

  /// Mutable fake state (`queued`, `running`, `done`, `failed`).
  String state;

  /// Mutable fake attempt counter.
  int attempts;

  /// The in-memory fixture the console starts with.
  static List<FakeTask> sample() => <FakeTask>[
    FakeTask(
      id: 't-1042',
      title: 'Review PR zuraffa#218',
      lane: 'kimi',
      owner: 'ada',
    ),
    FakeTask(
      id: 't-1043',
      title: 'Drain webhook queue',
      lane: 'browser',
      owner: 'bob',
      state: 'running',
      attempts: 2,
    ),
    FakeTask(
      id: 't-1044',
      title: 'Publish zuraffa_tui 7.6.2',
      lane: 'kimi',
      owner: 'ada',
      state: 'failed',
    ),
    FakeTask(
      id: 't-1045',
      title: 'Rotate egress proxy',
      lane: 'opencode',
      owner: 'mel',
      state: 'done',
      attempts: 3,
    ),
    FakeTask(
      id: 't-1046',
      title: 'Archive settled tasks',
      lane: 'zcode',
      owner: 'mel',
    ),
  ];
}

/// One operator action offered by the action menu.
class ConsoleCommand {
  const ConsoleCommand({
    required this.id,
    required this.label,
    required this.detail,
    required this.run,
    this.confirm = false,
  });

  /// Stable id (`sync`, `retry`, `clear`, `quit`).
  final String id;

  /// Menu label.
  final String label;

  /// One-line explanation shown under the menu.
  final String detail;

  /// Whether choosing the command opens the confirm dialog first.
  final bool confirm;

  /// The fake async work the command performs.
  final Future<void> Function() run;
}

/// Which overlay is currently open above the console.
enum ConsoleOverlay {
  /// No overlay.
  none,

  /// The action menu.
  actions,

  /// The confirm dialog of a destructive command.
  confirm,
}

/// The root screen of the example: a stateful operator console.
class OperatorConsoleScreen extends StatefulScreen {
  const OperatorConsoleScreen({
    super.key,
    this.commandDelay = const Duration(milliseconds: 350),
    this.tickInterval = const Duration(milliseconds: 700),
    this.autoTick = true,
  });

  /// How long each fake async command pretends to work.
  final Duration commandDelay;

  /// How often the fake ticker appends a log line.
  final Duration tickInterval;

  /// Whether the ticker starts itself; tests drive [OperatorConsoleState.tickLog].
  final bool autoTick;

  @override
  OperatorConsoleState createState() => OperatorConsoleState();
}

/// The console's mutable state: fake tasks, the log, the key map, the overlay
/// mode and the ticker.
class OperatorConsoleState extends TuiScreenState<OperatorConsoleScreen> {
  static const _strong = nocterm.TextStyle(fontWeight: nocterm.FontWeight.bold);
  static const _accent = nocterm.TextStyle(
    color: nocterm.Colors.cyan,
    fontWeight: nocterm.FontWeight.bold,
  );
  static const _muted = nocterm.TextStyle(color: nocterm.Colors.grey);

  static const Map<String, String> _actionLabels = <String, String>{
    'app.quit': 'quit',
    'task.next': 'next',
    'task.prev': 'prev',
    'task.run': 'run',
    'menu.open': 'actions',
    'menu.next': 'next',
    'menu.prev': 'prev',
    'menu.choose': 'choose',
    'menu.close': 'close',
    'confirm.yes': 'confirm',
    'confirm.no': 'cancel',
    'log.clear': 'clear log',
  };

  static const List<String> _tickerLines = <String>[
    'queue depth 3 · lanes kimi:1 browser:0',
    'lease renewed for t-1042 (45m)',
    'webhook poll: 0 new events',
    'cache sweep: 12 files reclaimed',
    'pool heartbeat ok · 31ms',
  ];

  final List<FakeTask> _tasks = FakeTask.sample();
  final List<String> _log = <String>[];
  final Random _random = Random(7);

  late final KeyMap _keys;
  Timer? _ticker;
  TuiAppState? _app;
  nocterm.OverlayEntry? _overlayEntry;
  ConsoleOverlay _overlay = ConsoleOverlay.none;
  ConsoleCommand? _pending;
  int _selected = 0;
  int _menuIndex = 0;
  int _tick = 0;
  String _status = 'ready';
  bool _busy = false;

  /// The task the detail pane and the commands act on.
  FakeTask get selectedTask => _tasks[_selected];

  /// The streaming log, oldest first.
  List<String> get logLines => List<String>.unmodifiable(_log);

  /// The overlay currently open above the console.
  ConsoleOverlay get overlay => _overlay;

  @override
  void initState() {
    super.initState();
    _keys = _buildKeyMap();
    _appendLog('console ready · ${_tasks.length} fake tasks');
    _appendLog('pool: in-memory fake (no network)');
    if (component.autoTick) {
      _ticker = Timer.periodic(component.tickInterval, (_) => tickLog());
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _overlayEntry?.remove();
    super.dispose();
  }

  KeyMap _buildKeyMap() {
    final map = KeyMap()
      ..bind(KeyScope.app, 'q', 'app.quit')
      ..bind(KeyScope.board, 'j', 'task.next')
      ..bind(KeyScope.board, 'k', 'task.prev')
      ..bind(KeyScope.board, 'a', 'menu.open')
      ..bind(KeyScope.board, 'r', 'task.run')
      ..bind(KeyScope.board, 'c', 'log.clear')
      ..bind(KeyScope.overlay('actions'), 'j', 'menu.next')
      ..bind(KeyScope.overlay('actions'), 'k', 'menu.prev')
      ..bind(KeyScope.overlay('actions'), 'enter', 'menu.choose')
      ..bind(KeyScope.overlay('actions'), 'escape', 'menu.close')
      ..bind(KeyScope.overlay('actions'), 'a', 'menu.close')
      ..bind(KeyScope.overlay('confirm'), 'y', 'confirm.yes')
      ..bind(KeyScope.overlay('confirm'), 'enter', 'confirm.yes')
      ..bind(KeyScope.overlay('confirm'), 'n', 'confirm.no')
      ..bind(KeyScope.overlay('confirm'), 'escape', 'confirm.no');
    map
      ..pushScope(KeyScope.app)
      ..pushScope(KeyScope.board);
    return map;
  }

  @override
  nocterm.Component buildScreen(nocterm.BuildContext context) {
    _app = TuiSessionScope.of(context).app;
    return nocterm.Focusable(
      focused: true,
      onKeyEvent: _onKey,
      child: nocterm.Column(
        children: <nocterm.Component>[
          nocterm.Expanded(
            child: nocterm.Padding(
              padding: const nocterm.EdgeInsets.all(1),
              child: SidebarDetail(
                sidebarWidth: 40,
                sidebar: _taskList(),
                detail: _detailPane(),
              ),
            ),
          ),
          const nocterm.Divider(),
          _statusBar(),
          const nocterm.Divider(),
          _hintBar(),
        ],
      ),
    );
  }

  nocterm.Component _taskList() {
    return nocterm.Column(
      crossAxisAlignment: nocterm.CrossAxisAlignment.start,
      children: <nocterm.Component>[
        _sectionTitle('TASKS'),
        Table(
          headers: const <String>['', 'ID', 'LANE', 'STATE'],
          rows: <List<String>>[
            for (var i = 0; i < _tasks.length; i++)
              <String>[
                i == _selected ? '›' : ' ',
                _tasks[i].id,
                _tasks[i].lane,
                _tasks[i].state,
              ],
          ],
          onRowClick: (row) => setState(() => _selected = row),
        ),
      ],
    );
  }

  nocterm.Component _detailPane() {
    final task = selectedTask;
    return nocterm.Padding(
      padding: const nocterm.EdgeInsets.only(left: 2),
      child: nocterm.Column(
        crossAxisAlignment: nocterm.CrossAxisAlignment.start,
        children: <nocterm.Component>[
          _sectionTitle('TASK DETAIL'),
          nocterm.Text('${task.id}  ${task.title}', style: _strong),
          nocterm.Text(
            'lane ${task.lane} · owner ${task.owner} · '
            'attempts ${task.attempts}',
            style: _muted,
          ),
          nocterm.Text('state ${task.state}', style: _muted),
          const nocterm.SizedBox(height: 1),
          const nocterm.Divider(),
          nocterm.Row(
            children: <nocterm.Component>[
              _sectionTitle('STREAMING LOG'),
              const nocterm.Spacer(),
              nocterm.Text('${_log.length} lines', style: _muted),
            ],
          ),
          nocterm.Expanded(
            child: ListView(
              children: <nocterm.Component>[
                for (final line in _log) nocterm.Text(line, style: _muted),
              ],
            ),
          ),
        ],
      ),
    );
  }

  nocterm.Component _statusBar() {
    final done = _tasks.where((task) => task.state == 'done').length;
    return nocterm.Row(
      children: <nocterm.Component>[
        nocterm.Text(
          ' ${_busy ? '◌' : '●'} $_status',
          style: _busy ? _accent : _strong,
        ),
        const nocterm.Spacer(),
        nocterm.Text(
          '${selectedTask.id} · $done/${_tasks.length} done · '
          '${_log.length} log lines ',
          style: _muted,
        ),
      ],
    );
  }

  nocterm.Component _hintBar() {
    final hints = _keys
        .hints()
        .map(
          (hint) =>
              '${hint.sequence} ${_actionLabels[hint.action] ?? hint.action}',
        )
        .join('  ·  ');
    return nocterm.Text(' $hints', style: _muted);
  }

  nocterm.Component _sectionTitle(String title) =>
      nocterm.Text(title, style: _accent);

  nocterm.Component _buildOverlay() {
    return nocterm.Positioned(
      left: 6,
      top: 4,
      child: nocterm.Container(
        padding: const nocterm.EdgeInsets.symmetric(vertical: 1, horizontal: 2),
        decoration: nocterm.BoxDecoration(
          color: nocterm.Colors.black,
          border: nocterm.BoxBorder.all(color: nocterm.Colors.cyan),
        ),
        child: _overlay == ConsoleOverlay.confirm
            ? _confirmDialog()
            : _actionMenu(),
      ),
    );
  }

  nocterm.Component _actionMenu() {
    final commands = _commands;
    return nocterm.Column(
      crossAxisAlignment: nocterm.CrossAxisAlignment.start,
      children: <nocterm.Component>[
        nocterm.Text('ACTIONS', style: _accent),
        const nocterm.SizedBox(height: 1),
        for (var i = 0; i < commands.length; i++)
          nocterm.Text(
            '${i == _menuIndex ? '›' : ' '} ${commands[i].label}',
            style: i == _menuIndex ? _strong : null,
          ),
        const nocterm.SizedBox(height: 1),
        nocterm.Text(commands[_menuIndex].detail, style: _muted),
        nocterm.Text('enter choose · j/k move · esc close', style: _muted),
      ],
    );
  }

  nocterm.Component _confirmDialog() {
    final command = _pending;
    return nocterm.Column(
      crossAxisAlignment: nocterm.CrossAxisAlignment.start,
      children: <nocterm.Component>[
        nocterm.Text('CONFIRM', style: _accent),
        const nocterm.SizedBox(height: 1),
        nocterm.Text('Run "${command?.label ?? 'command'}"?', style: _strong),
        nocterm.Text(command?.detail ?? '', style: _muted),
        const nocterm.SizedBox(height: 1),
        nocterm.Text('y confirm · n cancel', style: _muted),
      ],
    );
  }

  List<ConsoleCommand> get _commands => <ConsoleCommand>[
    ConsoleCommand(
      id: 'sync',
      label: 'Sync selected task',
      detail: 'Run the fake async sync command for ${selectedTask.id}.',
      confirm: true,
      run: _syncSelected,
    ),
    ConsoleCommand(
      id: 'retry',
      label: 'Retry failed tasks',
      detail: 'Flip every failed task back to queued.',
      run: _retryFailed,
    ),
    ConsoleCommand(
      id: 'clear',
      label: 'Clear the log',
      detail: 'Empty the streaming log viewer.',
      run: () async => setState(_log.clear),
    ),
    ConsoleCommand(
      id: 'quit',
      label: 'Quit the console',
      detail: 'Restore the terminal and exit.',
      run: () async => nocterm.shutdownApp(),
    ),
  ];

  Future<void> _syncSelected() async {
    final task = selectedTask;
    setState(() => task.state = 'running');
    _appendLog('sync ${task.id} started');
    await Future<void>.delayed(component.commandDelay);
    if (!mounted) return;
    setState(() {
      task.attempts += 1;
      task.state = _random.nextBool() ? 'done' : 'failed';
    });
    _appendLog('sync ${task.id} → ${task.state}');
  }

  Future<void> _retryFailed() async {
    setState(() {
      for (final task in _tasks) {
        if (task.state == 'failed') task.state = 'queued';
      }
    });
    _appendLog('retried failed tasks');
  }

  Future<void> _execute(ConsoleCommand command) async {
    setState(() {
      _busy = true;
      _status = 'running ${command.id}…';
    });
    _appendLog('▶ ${command.label}');
    try {
      await command.run();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = '${command.id} done';
      });
      _appendLog('✔ ${command.label}');
    } catch (error) {
      if (!mounted) return;
      _appendLog('✖ ${command.label}: $error');
      setState(() {
        _busy = false;
        _status = '${command.id} failed';
      });
    }
  }

  /// One fake ticker tick: append the next streamed line to the log viewer.
  void tickLog() {
    if (!mounted) return;
    final line = _tickerLines[_tick % _tickerLines.length];
    final stamp =
        '00:${(_tick ~/ 60).toString().padLeft(2, '0')}:'
        '${(_tick % 60).toString().padLeft(2, '0')}';
    _tick += 1;
    setState(() => _appendLog('~ $stamp $line'));
  }

  void _appendLog(String line) {
    _log.add(line);
    if (_log.length > 200) _log.removeAt(0);
  }

  void _showOverlay(ConsoleOverlay mode) {
    final app = _app;
    if (app == null) return;
    _keys.popScope();
    _keys.pushScope(KeyScope.overlay(mode.name));
    setState(() => _overlay = mode);
    if (_overlayEntry == null) {
      _overlayEntry = app.showOverlay((context) => _buildOverlay());
    } else {
      _overlayEntry!.markNeedsBuild();
    }
  }

  void _closeOverlay() {
    _keys.popScope();
    _keys.pushScope(KeyScope.board);
    _overlayEntry?.remove();
    _overlayEntry = null;
    setState(() {
      _overlay = ConsoleOverlay.none;
      _pending = null;
    });
  }

  void _choose() {
    final command = _commands[_menuIndex];
    if (command.confirm) {
      _pending = command;
      _showOverlay(ConsoleOverlay.confirm);
      return;
    }
    _closeOverlay();
    unawaited(_execute(command));
  }

  void _confirm() {
    final command = _pending;
    if (command == null) return;
    _closeOverlay();
    unawaited(_execute(command));
  }

  void _beginRun() {
    _pending = _commands.firstWhere((command) => command.id == 'sync');
    _showOverlay(ConsoleOverlay.confirm);
  }

  void _dispatch(String action) {
    switch (action) {
      case 'task.next':
        setState(() => _selected = (_selected + 1) % _tasks.length);
      case 'task.prev':
        setState(
          () => _selected = (_selected - 1 + _tasks.length) % _tasks.length,
        );
      case 'task.run':
        _beginRun();
      case 'menu.open':
        _menuIndex = 0;
        _showOverlay(ConsoleOverlay.actions);
      case 'menu.next':
        setState(() => _menuIndex = (_menuIndex + 1) % _commands.length);
        _overlayEntry?.markNeedsBuild();
      case 'menu.prev':
        setState(
          () => _menuIndex =
              (_menuIndex - 1 + _commands.length) % _commands.length,
        );
        _overlayEntry?.markNeedsBuild();
      case 'menu.choose':
        _choose();
      case 'menu.close':
        _closeOverlay();
      case 'confirm.yes':
        _confirm();
      case 'confirm.no':
        _closeOverlay();
      case 'log.clear':
        setState(_log.clear);
      case 'app.quit':
        nocterm.shutdownApp();
    }
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    final name = _keyName(event);
    if (name == null) return false;
    final dispatch = _keys.handle(name);
    if (dispatch == null) return _keys.pendingKeys.isNotEmpty;
    _dispatch(dispatch.action);
    return true;
  }

  String? _keyName(nocterm.KeyboardEvent event) {
    final key = event.logicalKey;
    if (key == nocterm.LogicalKey.enter) return 'enter';
    if (key == nocterm.LogicalKey.escape) return 'escape';
    if (key == nocterm.LogicalKey.arrowUp) return 'k';
    if (key == nocterm.LogicalKey.arrowDown) return 'j';
    final character = event.character;
    if (character == null || character.isEmpty) return null;
    return character;
  }
}
