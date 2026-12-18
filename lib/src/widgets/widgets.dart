/// Standard widget library for Zuraffa TUIs (FR-004).
///
/// This barrel re-exports the canonical set of TUI widgets every Zuraffa
/// TUI uses, so screen code has a single import:
///
/// ```dart
/// import 'package:zuraffa_tui/src/widgets/widgets.dart';
/// ```
///
/// Most widgets are re-exports of nocterm's widgets — the Zuraffa wrapper
/// layer exists so:
///   * upstream API drift is a one-file fix here (insulate apps), and
///   * apps get a documented, stable surface independent of nocterm's
///     version numbering.
///
/// [Table] is a Zuraffa-specific widget (nocterm does not ship one) built
/// from Row + Column + Text. [Progress] wraps [ProgressBar] with the
/// ZuraffaTuiTheme status color vocabulary.
library;

// Primitive + layout primitives (FR-004).
export 'package:nocterm_plus/nocterm.dart'
    show
        Text,
        SizedBox,
        Row,
        Column,
        Center,
        Divider,
        Spacer,
        Stack,
        Scrollbar,
        TextStyle,
        Color,
        FontWeight,
        FontStyle;

// Standard interactive widgets (FR-004).
export 'package:nocterm_plus/nocterm.dart'
    show ListView, TextField, Focusable, FocusScope, Navigator, ProgressBar;

// Zuraffa-specific widget additions.
export 'package:zuraffa_tui/src/widgets/table.dart' show Table;
export 'package:zuraffa_tui/src/widgets/data_table.dart'
    show DataTable, DataTableColumn, DataTableCell;
export 'package:zuraffa_tui/src/widgets/progress.dart' show Progress;
export 'package:zuraffa_tui/src/widgets/container.dart' show Container;
export 'package:zuraffa_tui/src/widgets/scrollable.dart' show Scrollable;
export 'package:zuraffa_tui/src/widgets/grid_view.dart' show GridView;

// Layout + selection primitives for vibe-style "sessions" TUIs (issue #2).
export 'package:zuraffa_tui/src/widgets/selectable_list.dart'
    show SelectableList;
export 'package:zuraffa_tui/src/widgets/sidebar_detail.dart' show SidebarDetail;
export 'package:zuraffa_tui/src/widgets/split_pane.dart'
    show SplitPane, SplitPaneFocus, SplitPaneSizing;

// Streaming log viewer with follow + search (issue #12).
export 'package:zuraffa_tui/src/widgets/log_viewer.dart'
    show
        LogBuffer,
        LogLine,
        LogLineParser,
        LogLineParsers,
        LogSeverity,
        LogViewer;

// Paged tab strip + pages (issue #10).
export 'package:zuraffa_tui/src/widgets/tab_bar.dart' show TabBar;
export 'package:zuraffa_tui/src/widgets/tab_view.dart' show TabPage, TabView;

// Terminal link / clipboard widget (issue #21).
export 'package:zuraffa_tui/src/widgets/link_text.dart' show LinkText;

// Operator form inputs (issue #8): text field, form, multiselect, stepper.
export 'package:zuraffa_tui/src/widgets/text_field.dart' show TuiTextField;
export 'package:zuraffa_tui/src/widgets/form.dart'
    show TuiForm, TuiFormField, TuiFormController, TuiFormScope;
export 'package:zuraffa_tui/src/widgets/multi_select.dart' show MultiSelect;
export 'package:zuraffa_tui/src/widgets/number_stepper.dart' show NumberStepper;

// Transient flash messages (issue #11).
export 'package:zuraffa_tui/src/widgets/flash.dart'
    show FlashController, FlashHost, FlashMessage, FlashSeverity;
// Dependency / family tree navigation (issue #14).
export 'package:zuraffa_tui/src/widgets/tree_view.dart'
    show TreeStatus, TreeView;

// Mouse support (issue #20): a hit-test wrapper and display-cell coordinates.
export 'package:zuraffa_tui/src/input/display_cells.dart'
    show CellPosition, DisplayCells;
export 'package:zuraffa_tui/src/widgets/mouse_target.dart'
    show MouseTarget, WheelDirection;

// Footer widgets (issue #9): status line and context key hints.
export 'package:zuraffa_tui/src/widgets/key_hint_bar.dart'
    show KeyHintBar, KeyHintEntry;
export 'package:zuraffa_tui/src/widgets/status_bar.dart'
    show StatusBar, StatusItem, TuiSeverity;

// Async command runtime (issue #15).
export 'package:zuraffa_tui/src/widgets/command_builder.dart'
    show CommandBuilder;

// Overlay / modal layer with focus trapping (issue #6).
export 'package:zuraffa_tui/src/widgets/overlay_host.dart'
    show
        ConfirmDialog,
        OverlayEntry,
        OverlayHost,
        OverlayHostController,
        OverlayKeyHandler;
