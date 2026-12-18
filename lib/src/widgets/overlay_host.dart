import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// Signature of a fallback key handler installed on an overlay entry.
///
/// It runs only after the entry's own focused descendants declined the event.
/// Returning `true` marks the event handled.
typedef OverlayKeyHandler = bool Function(nocterm.KeyboardEvent event);

/// One overlay on an [OverlayHost]'s stack.
///
/// Entries are created by [OverlayHostController.push]; callers normally keep
/// the controller and ignore the entry, but it is returned so a caller can
/// compare identity or read the options it was pushed with.
class OverlayEntry {
  /// Creates an overlay entry.
  ///
  /// * [component] is the overlay content.
  /// * [onDismiss] runs when Escape removes the entry (not on an explicit pop).
  /// * [onKey] is the entry's fallback key handler, run after its focused
  ///   descendants.
  /// * [dismissOnEscape] makes Escape pop this entry (default `true`).
  ///
  /// The entry is modal: unhandled keys never reach lower entries or the
  /// screen underneath.
  OverlayEntry({
    required this.component,
    this.onDismiss,
    this.onKey,
    this.dismissOnEscape = true,
  });

  /// The overlay content.
  final nocterm.Component component;

  /// Called when Escape dismisses this entry.
  final nocterm.VoidCallback? onDismiss;

  /// Fallback key handler for this entry.
  final OverlayKeyHandler? onKey;

  /// Whether Escape pops this entry.
  final bool dismissOnEscape;
}

/// Owns an [OverlayHost]'s stack of overlays.
///
/// A controller can be passed to the host (so a screen can push overlays from
/// anywhere) or left out, in which case the host creates and owns one. The
/// stack is LIFO: [push] adds on top, [pop] removes the top entry, [popAll]
/// clears it.
///
/// ```dart
/// final overlays = OverlayHostController();
///
/// OverlayHost(controller: overlays, child: const ConsoleScreen());
///
/// overlays.push(const Text('Loading…'));
/// overlays.push(
///   ConfirmDialog(
///     title: 'Delete task?',
///     message: 'This cannot be undone.',
///     onConfirm: deleteTask,
///   ),
///   onDismiss: () {},
/// );
/// ```
class OverlayHostController {
  final List<OverlayEntry> _entries = <OverlayEntry>[];
  final List<nocterm.VoidCallback> _listeners = <nocterm.VoidCallback>[];

  /// The open entries, bottom first.
  List<OverlayEntry> get entries => List<OverlayEntry>.unmodifiable(_entries);

  /// How many overlays are open.
  int get depth => _entries.length;

  /// Whether any overlay is open.
  bool get isOpen => _entries.isNotEmpty;

  /// The topmost entry, or `null` when the stack is empty.
  OverlayEntry? get top => _entries.isEmpty ? null : _entries.last;

  /// Registers [listener] to be called on every stack change.
  void addListener(nocterm.VoidCallback listener) => _listeners.add(listener);

  /// Removes a previously registered [listener].
  void removeListener(nocterm.VoidCallback listener) =>
      _listeners.remove(listener);

  /// Pushes [component] on top of the stack and returns its entry.
  OverlayEntry push(
    nocterm.Component component, {
    nocterm.VoidCallback? onDismiss,
    OverlayKeyHandler? onKey,
    bool dismissOnEscape = true,
  }) {
    final entry = OverlayEntry(
      component: component,
      onDismiss: onDismiss,
      onKey: onKey,
      dismissOnEscape: dismissOnEscape,
    );
    _entries.add(entry);
    _notify();
    return entry;
  }

  /// Removes the top entry. Returns `false` when the stack was already empty.
  bool pop() {
    if (_entries.isEmpty) return false;
    _entries.removeLast();
    _notify();
    return true;
  }

  /// Removes every entry.
  void popAll() {
    if (_entries.isEmpty) return;
    _entries.clear();
    _notify();
  }

  void _notify() {
    for (final listener in List<nocterm.VoidCallback>.of(_listeners)) {
      listener();
    }
  }
}

/// Hosts a stack of overlays above [child], the root screen.
///
/// The background stays mounted (its state, including which widget is focused,
/// survives) but is dimmed and receives no keys while an overlay is open. The
/// top overlay receives keys first; Escape pops it by default and Enter reaches
/// whichever child inside it is focused.
///
/// ```dart
/// final overlays = OverlayHostController();
///
/// ZuraffaTui.run(
///   OverlayHost(controller: overlays, child: const OperatorScreen()),
/// );
///
/// // from anywhere the controller is visible:
/// overlays.push(
///   ConfirmDialog(
///     title: 'Publish release?',
///     message: 'This pushes every package.',
///     confirmLabel: 'Publish',
///     onConfirm: publish,
///   ),
/// );
/// ```
///
/// Overlay content is laid out by a [nocterm.Stack], so a full-screen overlay
/// simply fills it while a dialog can center itself.
class OverlayHost extends nocterm.StatefulComponent {
  /// Creates an overlay host around [child].
  ///
  /// [controller] is optional: without one the host owns a private stack (then
  /// overlays can only be pushed by descendants through [of]). [barrierColor]
  /// tints the background while an overlay is open; it defaults to half-black.
  const OverlayHost({
    super.key,
    required this.child,
    this.controller,
    this.barrierColor,
  });

  /// The root screen under the overlays.
  final nocterm.Component child;

  /// The stack to render, or `null` to let the host own one.
  final OverlayHostController? controller;

  /// The tint painted over the background while an overlay is open.
  final nocterm.Color? barrierColor;

  /// The nearest host's controller, or `null` outside a host.
  static OverlayHostController? maybeOf(nocterm.BuildContext context) {
    return context
        .dependOnInheritedComponentOfExactType<_OverlayHostScope>()
        ?.controller;
  }

  /// The nearest host's controller. Throws outside a host.
  static OverlayHostController of(nocterm.BuildContext context) {
    final controller = maybeOf(context);
    if (controller == null) {
      throw StateError('No OverlayHost found in the context');
    }
    return controller;
  }

  @override
  nocterm.State<OverlayHost> createState() => _OverlayHostState();
}

class _OverlayHostState extends nocterm.State<OverlayHost> {
  OverlayHostController? _owned;

  OverlayHostController get _controller =>
      component.controller ?? (_owned ??= OverlayHostController());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onStackChanged);
  }

  @override
  void didUpdateComponent(OverlayHost oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (oldComponent.controller != component.controller) {
      (oldComponent.controller ?? _owned)?.removeListener(_onStackChanged);
      _controller.addListener(_onStackChanged);
    }
  }

  @override
  void dispose() {
    (component.controller ?? _owned)?.removeListener(_onStackChanged);
    super.dispose();
  }

  void _onStackChanged() {
    if (mounted) setState(() {});
  }

  void _dismiss(OverlayEntry entry) {
    final controller = _controller;
    if (!identical(controller.top, entry)) return;
    controller.pop();
    entry.onDismiss?.call();
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final controller = _controller;
    final entries = controller.entries;
    final barrier =
        component.barrierColor ?? nocterm.Colors.black.withOpacity(0.5);

    final children = <nocterm.Component>[
      // The background: dimmed while an overlay is open and key-blocked. It is
      // never unmounted, so its own focus state is exactly what it was before
      // the push once the block lifts again.
      nocterm.Tint(
        color: entries.isEmpty ? barrier.withAlpha(0) : barrier,
        child: nocterm.FocusScope(
          blocking: entries.isNotEmpty,
          child: component.child,
        ),
      ),
      // Every entry is wrapped the same way so a push or pop never changes the
      // widget type at a stack position: the slot below the top would be
      // remounted (losing its State) if it flipped between wrapped and bare.
      // Everything below the top entry is inert.
      for (var index = 0; index < entries.length; index++)
        nocterm.FocusScope(
          blocking: index != entries.length - 1,
          child: _OverlayEntryHost(
            entry: entries[index],
            isTop: index == entries.length - 1,
            onDismiss: () => _dismiss(entries[index]),
          ),
        ),
    ];

    return _OverlayHostScope(
      controller: controller,
      child: _KeyPriorityStack(children: children),
    );
  }
}

class _OverlayHostScope extends nocterm.InheritedComponent {
  const _OverlayHostScope({required this.controller, required super.child});

  final OverlayHostController controller;

  @override
  bool updateShouldNotify(_OverlayHostScope oldComponent) =>
      controller != oldComponent.controller;
}

/// A [nocterm.Stack] whose key-dispatch order is top-first.
///
/// The stack paints in child order (background first, overlays above), but the
/// terminal binding dispatches keyboard events depth-first in element order.
/// Visiting the children in reverse makes the top overlay the first key
/// target while keeping the paint order correct.
///
/// Note that [visitChildren] is the general element walk, not only the key
/// dispatch seam: reversing it also reverses focus resolution
/// (`_findFocusedRenderTextField` in the terminal binding), test-tree walks and
/// debug dumps. Every consumer of this stack must therefore be order-tolerant
/// in the top-first sense, or read a different traversal.
class _KeyPriorityStack extends nocterm.Stack {
  const _KeyPriorityStack({super.children});

  @override
  nocterm.MultiChildRenderObjectElement createElement() =>
      _KeyPriorityStackElement(this);
}

class _KeyPriorityStackElement extends nocterm.MultiChildRenderObjectElement {
  _KeyPriorityStackElement(super.component);

  @override
  void visitChildren(nocterm.ElementVisitor visitor) {
    final children = <nocterm.Element>[];
    super.visitChildren(children.add);
    for (final child in children.reversed) {
      visitor(child);
    }
  }
}

class _OverlayEntryHost extends nocterm.StatelessComponent {
  const _OverlayEntryHost({
    required this.entry,
    required this.isTop,
    required this.onDismiss,
  });

  final OverlayEntry entry;
  final bool isTop;
  final nocterm.VoidCallback onDismiss;

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    return nocterm.Focusable(
      focused: isTop,
      onKeyEvent: (event) {
        if (entry.dismissOnEscape &&
            event.logicalKey == nocterm.LogicalKey.escape) {
          onDismiss();
          return true;
        }
        final handled = entry.onKey?.call(event) ?? false;
        // The entry is modal: whatever it did not handle is swallowed, so
        // nothing leaks to a lower overlay or to the screen underneath.
        return handled || isTop;
      },
      child: entry.component,
    );
  }
}

/// A two-button confirmation dialog, built on [OverlayHost].
///
/// It renders [title], [message] and a confirm / cancel button pair. Focus
/// starts on cancel (the safe choice) and moves with Tab, Shift+Tab or the
/// left/right arrows; Enter / Space activates the focused button, and Escape
/// counts as a cancel. After a button fires, the dialog pops itself from the
/// nearest [OverlayHost] (when [closeOnAction] is true).
///
/// ```dart
/// overlays.push(
///   ConfirmDialog(
///     title: 'Delete task?',
///     message: 'This cannot be undone.',
///     confirmLabel: 'Delete',
///     onConfirm: deleteTask,
///   ),
/// );
/// ```
class ConfirmDialog extends nocterm.StatefulComponent {
  /// Creates a confirmation dialog.
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.onConfirm,
    this.onCancel,
    this.initiallyConfirmFocused = false,
    this.closeOnAction = true,
  });

  /// Heading line.
  final String title;

  /// Body text explaining the action.
  final String message;

  /// Label of the confirm button.
  final String confirmLabel;

  /// Label of the cancel button.
  final String cancelLabel;

  /// Called when the confirm button is activated.
  final nocterm.VoidCallback? onConfirm;

  /// Called when the cancel button is activated or Escape is pressed.
  final nocterm.VoidCallback? onCancel;

  /// Whether the confirm button starts focused instead of cancel.
  final bool initiallyConfirmFocused;

  /// Whether the dialog pops itself after an action.
  final bool closeOnAction;

  @override
  nocterm.State<ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends nocterm.State<ConfirmDialog> {
  late bool _confirmFocused = component.initiallyConfirmFocused;
  OverlayHostController? _host;

  void _moveFocus(bool confirm) {
    if (_confirmFocused == confirm) return;
    setState(() => _confirmFocused = confirm);
  }

  void _activate(bool confirm) {
    // Pop before invoking: a callback that pushes another overlay must keep
    // that new entry on top instead of having it popped here.
    final host = _host;
    if (component.closeOnAction) host?.pop();
    if (confirm) {
      component.onConfirm?.call();
    } else {
      component.onCancel?.call();
    }
  }

  nocterm.Component _button({
    required String label,
    required bool focused,
    required nocterm.VoidCallback onPressed,
  }) {
    return nocterm.Focusable(
      focused: focused,
      onKeyEvent: (event) {
        if (event.logicalKey == nocterm.LogicalKey.enter ||
            event.logicalKey == nocterm.LogicalKey.space) {
          onPressed();
          return true;
        }
        return false;
      },
      child: nocterm.Container(
        alignment: nocterm.Alignment.center,
        padding: const nocterm.EdgeInsets.symmetric(horizontal: 1),
        color: focused ? nocterm.Colors.blue : null,
        child: nocterm.Text(label),
      ),
    );
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    _host = OverlayHost.maybeOf(context);

    return nocterm.Focusable(
      focused: true,
      onKeyEvent: (event) {
        if (event.logicalKey == nocterm.LogicalKey.escape) {
          _activate(false);
          return true;
        }
        if (event.logicalKey == nocterm.LogicalKey.tab ||
            event.logicalKey == nocterm.LogicalKey.arrowLeft ||
            event.logicalKey == nocterm.LogicalKey.arrowRight) {
          _moveFocus(!_confirmFocused);
          return true;
        }
        return false;
      },
      child: nocterm.Center(
        child: nocterm.Container(
          padding: const nocterm.EdgeInsets.all(1),
          decoration: nocterm.BoxDecoration(
            border: nocterm.BoxBorder.all(color: nocterm.Colors.grey),
          ),
          child: nocterm.Column(
            mainAxisSize: nocterm.MainAxisSize.min,
            crossAxisAlignment: nocterm.CrossAxisAlignment.start,
            children: [
              nocterm.Text(
                component.title,
                style: const nocterm.TextStyle(
                  fontWeight: nocterm.FontWeight.bold,
                ),
              ),
              const nocterm.SizedBox(height: 1),
              nocterm.Text(component.message),
              const nocterm.SizedBox(height: 1),
              nocterm.Row(
                children: [
                  nocterm.Expanded(
                    child: _button(
                      label: component.confirmLabel,
                      focused: _confirmFocused,
                      onPressed: () => _activate(true),
                    ),
                  ),
                  const nocterm.SizedBox(width: 1),
                  nocterm.Expanded(
                    child: _button(
                      label: component.cancelLabel,
                      focused: !_confirmFocused,
                      onPressed: () => _activate(false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
