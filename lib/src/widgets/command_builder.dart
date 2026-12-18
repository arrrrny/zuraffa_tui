/// A widget that renders a [TuiCommand]'s state (issue #15).
library;

import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../command/command_state.dart';
import '../command/flash_host.dart';
import '../command/tui_command.dart';

/// Renders a [TuiCommand] by rebuilding on every state change.
///
/// While the command runs it shows an indeterminate progress bar (or the
/// caller's [running] widget); once settled it shows the flash message from
/// the command's [FlashNotifier] (when one is supplied and live) above
/// [builder]'s content for the settled state:
///
/// ```dart
/// CommandBuilder<void>(
///   command: save,
///   flash: flashes,
///   builder: (context, state) => switch (state) {
///     CommandIdle() => const Text('ready'),
///     CommandSuccess() => const Text('saved'),
///     CommandFailure(:final error) => Text('failed: $error'),
///     CommandRunning() => const SizedBox.shrink(), // never reached: see below
///   },
/// )
/// ```
///
/// [builder] is never called for [CommandRunning] — the running branch is
/// owned by [running] / the default progress bar.
class CommandBuilder<T> extends nocterm.StatefulComponent {
  const CommandBuilder({
    super.key,
    required this.command,
    required this.builder,
    this.running,
    this.flash,
  });

  /// The command this widget observes.
  final TuiCommand<T> command;

  /// Builds the settled state (idle, success, or failure).
  final nocterm.Component Function(
    nocterm.BuildContext context,
    CommandState<T> state,
  )
  builder;

  /// Builds the in-flight state. Defaults to an indeterminate progress bar.
  final nocterm.Component Function(nocterm.BuildContext context)? running;

  /// The flash host whose current message is rendered above the settled
  /// state. The command feeds it; this widget only displays it.
  final FlashNotifier? flash;

  @override
  nocterm.State<CommandBuilder<T>> createState() => _CommandBuilderState<T>();
}

class _CommandBuilderState<T> extends nocterm.State<CommandBuilder<T>> {
  @override
  void initState() {
    super.initState();
    component.command.addListener(_onChanged);
    component.flash?.addListener(_onChanged);
  }

  @override
  void didUpdateComponent(CommandBuilder<T> oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (!identical(oldComponent.command, component.command)) {
      oldComponent.command.removeListener(_onChanged);
      component.command.addListener(_onChanged);
    }
    if (!identical(oldComponent.flash, component.flash)) {
      oldComponent.flash?.removeListener(_onChanged);
      component.flash?.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    component.command.removeListener(_onChanged);
    component.flash?.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final state = component.command.state;
    if (state is CommandRunning<T>) {
      final running = component.running;
      return running != null
          ? running(context)
          : const nocterm.ProgressBar(indeterminate: true, minHeight: 1);
    }

    final content = component.builder(context, state);
    final flash = component.flash?.current;
    if (flash == null) return content;
    return nocterm.Column(
      mainAxisSize: nocterm.MainAxisSize.min,
      children: [nocterm.Text(flash.text), content],
    );
  }
}
