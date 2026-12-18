import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/terminal/capabilities.dart';
import 'package:zuraffa_tui/src/widgets/widgets.dart';

import '../../helpers/tui_harness.dart';

/// Golden frame snapshots for every widget this package owns.
///
/// Each golden is the exact terminal frame (`test/goldens/<name>.txt`), so a
/// layout regression shows up as a diff instead of slipping through
/// widget-level assertions. Regenerate after an intentional change:
///
/// ```sh
/// UPDATE_GOLDENS=1 dart test test/src/widgets/golden_widgets_test.dart
/// ```
void main() {
  late TuiHarness harness;

  setUp(() {
    harness = TuiHarness(size: const nocterm.Size(32, 6));
  });

  tearDown(() {
    harness.dispose();
  });

  test('Container', () async {
    await harness.mount(
      Container(
        padding: const nocterm.EdgeInsets.all(1),
        child: const nocterm.Text('boxed'),
      ),
    );
    await expectGolden(harness, 'container');
  });

  test('GridView', () async {
    await harness.mount(
      GridView(
        crossAxisCount: 2,
        itemCount: 4,
        itemBuilder: (i) => nocterm.Text('[$i]'),
      ),
    );
    await expectGolden(harness, 'grid_view');
  });

  test('Progress', () async {
    // Progress documents `width` (default 20) and a one-row bar, but
    // ProgressBar has no width of its own and the root is laid out with tight
    // terminal constraints (a SizedBox cannot shrink it). Shrink the harness
    // instead of blessing a full-terminal frame that contradicts the API.
    // `Progress` reads the ambient terminal capabilities when none are given,
    // so the golden would otherwise depend on the test host's TERM/locale.
    // Pin the Unicode capabilities the golden records.
    await harness.mount(
      const Progress(value: 0.5, capabilities: TuiCapabilities()),
    );
    await harness.resize(20, 1);
    await expectGolden(harness, 'progress');
  });

  test('Scrollable', () async {
    await harness.mount(
      Scrollable(
        child: nocterm.Column(
          children: [for (var i = 0; i < 10; i++) nocterm.Text('line $i')],
        ),
      ),
    );
    await expectGolden(harness, 'scrollable');
  });

  test('SelectableList', () async {
    await harness.mount(
      const SelectableList(items: ['alpha', 'beta', 'gamma']),
    );
    await harness.press('ArrowDown');
    await expectGolden(harness, 'selectable_list');
  });

  test('SidebarDetail', () async {
    await harness.mount(
      const SidebarDetail(
        sidebarWidth: 12,
        sidebar: SelectableList(items: ['one', 'two']),
        detail: nocterm.Text('detail pane'),
      ),
    );
    await expectGolden(harness, 'sidebar_detail');
  });

  test('Table', () async {
    await harness.mount(
      const Table(
        headers: ['id', 'name'],
        rows: [
          ['1', 'alpha'],
          ['2', 'beta'],
        ],
      ),
    );
    await expectGolden(harness, 'table');
  });
}
