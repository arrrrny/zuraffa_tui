import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

/// A small value row: identity equality is what the selection tracks, so a
/// re-sort must keep the same instance selected.
class _Task {
  const _Task(this.id, this.title, this.state);

  final int id;
  final String title;
  final String state;

  @override
  String toString() => '_Task($id, $title)';
}

const _rows = <_Task>[
  _Task(1, 'beta', 'doing'),
  _Task(2, 'alpha', 'todo'),
  _Task(3, 'gamma', 'done'),
];

/// A parent that can rebuild the table in place, so a test can swap rows or
/// columns while the table's state survives.
class _Host extends nocterm.StatefulComponent {
  const _Host({
    required this.rows,
    required this.columns,
    this.onActivate,
    this.rowKey,
  });

  final List<_Task> rows;
  final List<DataTableColumn<_Task>> columns;
  final void Function(_Task row)? onActivate;
  final Object? Function(_Task row)? rowKey;

  @override
  nocterm.State<_Host> createState() => _HostState();
}

class _HostState extends nocterm.State<_Host> {
  late List<_Task> rows;
  late List<DataTableColumn<_Task>> columns;

  @override
  void initState() {
    super.initState();
    rows = component.rows;
    columns = component.columns;
  }

  void update({List<_Task>? rows, List<DataTableColumn<_Task>>? columns}) {
    setState(() {
      if (rows != null) this.rows = rows;
      if (columns != null) this.columns = columns;
    });
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return DataTable<_Task>(
      columns: columns,
      rows: rows,
      rowKey: component.rowKey,
      onActivate: component.onActivate,
    );
  }
}

List<DataTableColumn<_Task>> _columns() => [
  DataTableColumn<_Task>(
    label: 'title',
    width: 12,
    cell: (task) => DataTableCell(task.title),
    comparator: (a, b) => a.title.compareTo(b.title),
  ),
  DataTableColumn<_Task>(
    label: 'state',
    flex: 1,
    cell: (task) => DataTableCell(task.state),
  ),
];

Future<void> _pressChar(nocterm.NoctermTester tester, String character) async {
  await tester.sendKeyEvent(
    nocterm.KeyboardEvent(
      logicalKey: nocterm.LogicalKey.fromCharacter(character)!,
      character: character,
    ),
  );
  await tester.pump();
}

List<String> _lines(nocterm.NoctermTester tester) => tester.terminalState
    .getText()
    .split('\n')
    .map((line) => line.trimRight())
    .toList();

int _rowIndexOf(nocterm.NoctermTester tester, String marker) =>
    _lines(tester).indexWhere((line) => line.contains(marker));

void main() {
  group('DataTable selection', () {
    test('arrow keys move the selection and clamp at the ends', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final selected = <int>[];
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: _columns(),
          rows: _rows,
          onSelect: selected.add,
        ),
      );
      await tester.pump();

      await tester.sendArrowUp(); // already at the top: clamped
      await tester.pump();
      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendArrowDown(); // already at the bottom: clamped
      await tester.pump();

      expect(selected, [1, 2]);
    });

    test('j and k move the selection like the arrow keys', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final selected = <int>[];
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: _columns(),
          rows: _rows,
          onSelect: selected.add,
        ),
      );
      await tester.pump();

      await _pressChar(tester, 'j');
      await _pressChar(tester, 'k');

      expect(selected, [1, 0]);
    });

    test('enter activates the selected row', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final activated = <_Task>[];
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: _columns(),
          rows: _rows,
          onActivate: activated.add,
        ),
      );
      await tester.pump();

      await tester.sendArrowDown();
      await tester.pump();
      await tester.sendEnter();
      await tester.pump();

      expect(activated, hasLength(1));
      expect(activated.single.id, _rows[1].id);
    });

    test('clicking a row selects it', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final selected = <int>[];
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: _columns(),
          rows: _rows,
          onSelect: selected.add,
        ),
      );
      await tester.pump();

      final gammaRow = _rowIndexOf(tester, 'gamma');
      await tester.tap(1, gammaRow);

      expect(selected, [2]);
    });

    test('activation resolves the row by rowKey after a swap', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final activated = <_Task>[];
      await tester.pumpComponent(
        _Host(
          rows: const [_Task(1, 'old', 'doing')],
          columns: _columns(),
          rowKey: (task) => task.id,
          onActivate: activated.add,
        ),
      );
      await tester.pump();

      // The parent replaces the row with an equal-keyed instance: the
      // selection keeps the key but must activate the fresh instance.
      tester.findState<_HostState>().update(
        rows: const [_Task(1, 'fresh', 'doing')],
      );
      await tester.pump();

      await tester.sendEnter();
      await tester.pump();

      expect(activated.map((task) => task.title), ['fresh']);
    });
  });

  group('DataTable sorting', () {
    test('header activation sorts ascending then descending', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(columns: _columns(), rows: _rows),
      );
      await tester.pump();

      // The header starts unsorted, in source order.
      expect(_rowIndexOf(tester, 'beta'), 1);

      await tester.tap(1, 0);
      await tester.pump();
      expect(_rowIndexOf(tester, 'alpha'), 1);
      expect(_rowIndexOf(tester, 'beta'), 2);
      expect(_rowIndexOf(tester, 'gamma'), 3);
      expect(tester.terminalState.getText(), contains('↑'));

      await tester.tap(1, 0);
      await tester.pump();
      expect(_rowIndexOf(tester, 'gamma'), 1);
      expect(_rowIndexOf(tester, 'beta'), 2);
      expect(_rowIndexOf(tester, 'alpha'), 3);
      expect(tester.terminalState.getText(), contains('↓'));
    });

    test('a column without a comparator does not sort', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(columns: _columns(), rows: _rows),
      );
      await tester.pump();

      await tester.tap(13, 0); // the flex 'state' column: no comparator
      await tester.pump();

      expect(_rowIndexOf(tester, 'beta'), 1);
      expect(_rowIndexOf(tester, 'alpha'), 2);
      expect(_rowIndexOf(tester, 'gamma'), 3);
    });

    test('sorting preserves the selection by row identity', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final activated = <_Task>[];
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: _columns(),
          rows: _rows,
          selectedIndex: 1, // alpha
          onActivate: activated.add,
        ),
      );
      await tester.pump();

      await tester.tap(1, 0); // ascending: alpha moves to the top
      await tester.pump();
      await tester.sendEnter();
      await tester.pump();

      await tester.tap(1, 0); // descending: alpha moves to the bottom
      await tester.pump();
      await tester.sendEnter();
      await tester.pump();

      expect(activated, hasLength(2));
      expect(activated.every((task) => task.title == 'alpha'), isTrue);
    });

    test('the s key toggles the direction of the sorted column', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(columns: _columns(), rows: _rows),
      );
      await tester.pump();

      await _pressChar(tester, 's'); // first press sorts column 0 ascending
      expect(_rowIndexOf(tester, 'alpha'), 1);

      await _pressChar(tester, 's'); // second press flips to descending
      expect(_rowIndexOf(tester, 'gamma'), 1);
    });

    test('a sorted column that loses its comparator clears the sort', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 8),
      );
      addTearDown(tester.dispose);

      final sortable = _columns();
      await tester.pumpComponent(_Host(rows: _rows, columns: sortable));
      await tester.pump();

      await tester.tap(1, 0); // ascending by title
      await tester.pump();
      expect(_rowIndexOf(tester, 'alpha'), 1);
      expect(tester.terminalState.getText(), contains('↑'));

      tester.findState<_HostState>().update(
        columns: [
          DataTableColumn<_Task>(
            label: 'title',
            width: 12,
            cell: (task) => DataTableCell(task.title),
          ),
          sortable[1],
        ],
      );
      await tester.pump();

      // No comparator: back to source order, and no arrow claiming a sort.
      expect(_rowIndexOf(tester, 'beta'), 1);
      expect(tester.terminalState.getText(), isNot(contains('↑')));
      expect(tester.terminalState.getText(), isNot(contains('↓')));
    });
  });

  group('DataTable per-cell styling', () {
    test('color, bold and dim styles reach the painted cells', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      const green = nocterm.Color(0xFF00FF00);
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: [
            DataTableColumn<_Task>(
              label: 'title',
              width: 8,
              cell: (task) => DataTableCell(
                task.title,
                style: const nocterm.TextStyle(
                  color: green,
                  fontWeight: nocterm.FontWeight.bold,
                ),
              ),
            ),
            DataTableColumn<_Task>(
              label: 'state',
              width: 8,
              cell: (task) => DataTableCell(
                task.state,
                style: const nocterm.TextStyle(
                  fontWeight: nocterm.FontWeight.dim,
                ),
              ),
            ),
          ],
          rows: [_rows.first],
        ),
      );
      await tester.pump();

      // Row 0 is the sticky header; the data row starts at row 1.
      final titleCell = tester.terminalState.getCellAt(0, 1)!;
      expect(titleCell.char, 'b');
      expect(titleCell.style.color, green);
      expect(titleCell.style.fontWeight, nocterm.FontWeight.bold);

      final stateCell = tester.terminalState.getCellAt(8, 1)!;
      expect(stateCell.char, 'd');
      expect(stateCell.style.fontWeight, nocterm.FontWeight.dim);
    });
  });

  group('DataTable virtualization', () {
    test('a 10k-row list builds only the visible window', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(24, 10),
      );
      addTearDown(tester.dispose);

      var builds = 0;
      final rows = List<_Task>.generate(
        10000,
        (i) => _Task(i, 'row $i', 'todo'),
      );
      await tester.pumpComponent(
        DataTable<_Task>(
          columns: [
            DataTableColumn<_Task>(
              label: 'title',
              width: 20,
              cell: (task) {
                builds++;
                return DataTableCell(task.title);
              },
            ),
          ],
          rows: rows,
        ),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), contains('row 0'));
      expect(builds, greaterThan(0));
      // 9 body rows + a small cache window, nowhere near 10000.
      expect(builds, lessThan(100));
    });
  });

  group('DataTable empty and loading states', () {
    test('an empty table renders the empty state', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(columns: _columns(), rows: const []),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), contains('No rows'));
    });

    test('a caller-provided empty state is used', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(
          columns: _columns(),
          rows: const [],
          emptyState: const nocterm.Text('nothing to show'),
        ),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), contains('nothing to show'));
    });

    test('a loading table renders the loading state instead of rows', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(columns: _columns(), rows: _rows, loading: true),
      );
      await tester.pump();

      final text = tester.terminalState.getText();
      expect(text, contains('Loading'));
      expect(text, isNot(contains('alpha')));
    });
  });

  group('DataTable layout', () {
    test('flex columns fill the space a fixed column leaves', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(20, 4),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(
          columns: [
            DataTableColumn<_Task>(
              label: 'id',
              width: 4,
              cell: (task) => DataTableCell('${task.id}'),
            ),
            DataTableColumn<_Task>(
              label: 'title',
              flex: 1,
              cell: (task) => DataTableCell(task.title),
            ),
          ],
          rows: [_rows.first],
        ),
      );
      await tester.pump();

      // The flex column starts exactly after the 4-cell fixed column.
      expect(tester.terminalState.getCellAt(4, 1)!.char, 'b');
      expect(tester.terminalState.getCellAt(4, 0)!.char, 't');
    });

    test(
      'overflowing columns scroll horizontally with the arrow keys',
      () async {
        final tester = await nocterm.NoctermTester.create(
          size: const nocterm.Size(12, 4),
        );
        addTearDown(tester.dispose);

        await tester.pumpComponent(
          DataTable<_Task>(
            columns: [
              DataTableColumn<_Task>(
                label: 'a',
                width: 8,
                cell: (_) => DataTableCell('aaaaaaaa'),
              ),
              DataTableColumn<_Task>(
                label: 'b',
                width: 8,
                cell: (_) => DataTableCell('bbbbbbbb'),
              ),
            ],
            rows: [_rows.first],
          ),
        );
        await tester.pump();

        // 16 cells of content in a 12-cell viewport: the tail is clipped.
        expect(tester.terminalState.getText(), contains('aaaaaaaa'));
        expect(tester.terminalState.getText(), isNot(contains('bbbbbbbb')));

        await tester.sendArrowRight();
        await tester.pump();

        // Scrolled by 4 cells: the second column is fully visible now.
        expect(tester.terminalState.getText(), contains('bbbbbbbb'));
      },
    );

    test('h, l, Home and End scroll horizontally', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(12, 4),
      );
      addTearDown(tester.dispose);

      await tester.pumpComponent(
        DataTable<_Task>(
          columns: [
            DataTableColumn<_Task>(
              label: 'a',
              width: 8,
              cell: (_) => DataTableCell('aaaaaaaa'),
            ),
            DataTableColumn<_Task>(
              label: 'b',
              width: 8,
              cell: (_) => DataTableCell('bbbbbbbb'),
            ),
          ],
          rows: [_rows.first],
        ),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), isNot(contains('bbbbbbbb')));

      await _pressChar(tester, 'l');
      expect(tester.terminalState.getText(), contains('bbbbbbbb'));

      await _pressChar(tester, 'h');
      expect(tester.terminalState.getText(), isNot(contains('bbbbbbbb')));

      await tester.sendKey(nocterm.LogicalKey.end);
      await tester.pump();
      expect(tester.terminalState.getText(), contains('bbbbbbbb'));

      await tester.sendKey(nocterm.LogicalKey.home);
      await tester.pump();
      expect(tester.terminalState.getText(), isNot(contains('bbbbbbbb')));
    });

    test('flex columns keep a budget under unbounded width', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(40, 4),
      );
      addTearDown(tester.dispose);

      // A Row gives the table no width bound; the flex column must still paint.
      await tester.pumpComponent(
        nocterm.Row(
          children: [
            DataTable<_Task>(
              columns: [
                DataTableColumn<_Task>(
                  label: 'id',
                  width: 4,
                  cell: (task) => DataTableCell('${task.id}'),
                ),
                DataTableColumn<_Task>(
                  label: 'title',
                  flex: 1,
                  cell: (task) => DataTableCell(task.title),
                ),
              ],
              rows: [_rows.first],
            ),
          ],
        ),
      );
      await tester.pump();

      expect(tester.terminalState.getText(), contains('beta'));
    });

    test('a wide table keeps the header sticky while rows scroll', () async {
      final tester = await nocterm.NoctermTester.create(
        size: const nocterm.Size(30, 6),
      );
      addTearDown(tester.dispose);

      final rows = List<_Task>.generate(50, (i) => _Task(i, 'task $i', 'todo'));
      await tester.pumpComponent(
        DataTable<_Task>(columns: _columns(), rows: rows),
      );
      await tester.pump();

      for (var i = 0; i < 8; i++) {
        await tester.sendArrowDown();
        await tester.pump();
      }

      final lines = _lines(tester);
      // The header never scrolls away; the body advanced past the first rows.
      expect(lines[0], contains('title'));
      expect(lines[0], contains('state'));
      expect(tester.terminalState.getText(), isNot(contains('task 0 ')));
      expect(tester.terminalState.getText(), contains('task 8'));
    });
  });
}
