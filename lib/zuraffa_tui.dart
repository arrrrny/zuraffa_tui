/// Zuraffa TUI — the pure-Dart terminal UI runtime for Zuraffa.
///
/// Extracted from the core package (zuraffa #393): apps that never render
/// a TUI no longer inherit `nocterm` and its dependency tree. The code
/// generator (`zfa make --with=tui`, still in core) emits screens that
/// import this package.
///
/// Exports:
/// * the runtime entry point ([ZuraffaTui.run]) and its contracts
///   (component, stateful screen, theme, key bindings, tty guard);
/// * the standard widget library (insulates apps from nocterm drift);
/// * the v8 capability ports and use-case bindings generated screens rely on;
/// * [TuiModule], the `ZfaModule` composition unit of the TUI runtime.
library;

export 'src/binding/binding.dart';
export 'src/command/command_registry.dart';
export 'src/command/command_state.dart';
export 'src/command/flash_host.dart';
export 'src/command/tui_command.dart';
export 'src/config/tui_config.dart';
export 'src/core/component.dart';
export 'src/core/stateful_screen.dart';
export 'src/edge/tty_guard.dart';
export 'src/entry/tui_entry.dart';
export 'src/input/context_key_hints.dart';
export 'src/input/key_bindings.dart';
export 'src/input/key_map.dart';
export 'src/logging/tui_log.dart';
export 'src/module/tui_module.dart';
export 'src/routing/tui_app.dart';
export 'src/routing/tui_route.dart';
export 'src/routing/tui_route_pipeline.dart';
export 'src/routing/tui_session.dart';
export 'src/runtime/mouse_reporting.dart';
export 'src/runtime/signal_builder.dart';
export 'src/runtime/ticker.dart';
export 'src/runtime/zuraffa_tui.dart';
export 'src/terminal/capabilities.dart';
export 'src/terminal/clipboard.dart';
export 'src/terminal/glyphs.dart';
export 'src/terminal/hyperlink.dart';
export 'src/terminal/terminal_capabilities.dart';
export 'src/terminal/url_opener.dart';
export 'src/text/display_width.dart';
export 'src/theme/theme.dart';
export 'src/widgets/widgets.dart';
