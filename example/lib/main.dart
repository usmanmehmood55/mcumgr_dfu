import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'dfu_controller.dart';
import 'leave_guard.dart';
import 'mac_menu.dart';
import 'screens/scan_screen.dart';
import 'screens/update_screen.dart';
import 'theme.dart';
import 'widgets/parts.dart';

void main() => runApp(DfuExampleApp(controller: DfuController()));

class DfuExampleApp extends StatelessWidget {
  const DfuExampleApp({super.key, required this.controller, this.themeMode = ThemeMode.system});

  final DfuController controller;
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MCUmgr DFU',
    // The banner would cover the update screen's menu.
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    highContrastTheme: buildTheme(Brightness.light, highContrast: true),
    highContrastDarkTheme: buildTheme(Brightness.dark, highContrast: true),
    themeMode: themeMode,
    home: DfuHome(controller: controller),
  );
}

/// The scan screen, with the update on top of it while a device is connected.
class DfuHome extends StatefulWidget {
  const DfuHome({super.key, required this.controller});

  final DfuController controller;

  @override
  State<DfuHome> createState() => _DfuHomeState();
}

class _DfuHomeState extends State<DfuHome> {
  static const _updateKey = ValueKey('update');

  final _navigator = GlobalKey<NavigatorState>();
  late final StreamSubscription<DfuNotice> _notices;
  late final AppLifecycleListener _lifecycle;
  var _awake = false;

  DfuController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _notices = controller.notices.listen((notice) {
      if (!mounted) return;
      showMessage(context, notice.message, retry: notice.retry);
    });
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async => await _mayStop() ? AppExitResponse.exit : AppExitResponse.cancel,
    );
    controller.addListener(_keepAwake);
  }

  @override
  void dispose() {
    controller.removeListener(_keepAwake);
    _lifecycle.dispose();
    guardLeaving(false);
    unawaited(_notices.cancel());
    controller.dispose();
    super.dispose();
  }

  /// A phone that locks suspends the app, and the upload with it. Closing the
  /// browser tab ends it.
  void _keepAwake() {
    final working = controller.state.working;
    if (working == _awake) return;
    _awake = working;
    guardLeaving(working);
    unawaited(WakelockPlus.toggle(enable: working).catchError((Object _) {}));
  }

  /// Asks before stopping an upload or the wait for a reset.
  Future<bool> _mayStop() async {
    final activity = controller.state.activity;
    if (!controller.state.working) return true;
    final stop = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activity == Activity.uploading ? 'Stop the upload?' : 'Stop waiting?'),
        content: Text(
          activity == Activity.uploading
              ? 'The device keeps running its current image. Upload the same image again to resume.'
              : 'The device finishes restarting on its own. Connect to it again to see which image it runs.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(activity == Activity.uploading ? 'Keep uploading' : 'Keep waiting'),
          ),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Stop')),
        ],
      ),
    );
    return stop ?? false;
  }

  /// Leaves the update: the app bar's arrow, Disconnect, and Back while something is running.
  Future<void> _leave() async {
    if (await _mayStop()) await controller.disconnect();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        return MacMenu(
          controller: controller,
          onLeave: _leave,
          child: CallbackShortcuts(
            // The Mac app has these in its menu bar.
            bindings: {
              if (kIsWeb && state.canChoose)
                SingleActivator(
                  LogicalKeyboardKey.keyO,
                  meta: defaultTargetPlatform == TargetPlatform.macOS,
                  control: defaultTargetPlatform != TargetPlatform.macOS,
                ): controller.pickFirmware,
            },
            child: NavigatorPopHandler(
              enabled: state.inUpdate,
              onPopWithResult: (_) => unawaited(_navigator.currentState!.maybePop()),
              child: Navigator(
                key: _navigator,
                pages: [
                  MaterialPage(
                    key: const ValueKey('scan'),
                    child: ScanScreen(controller: controller),
                  ),
                  if (state.inUpdate)
                    MaterialPage(
                      key: _updateKey,
                      child: PopScope(
                        canPop: !state.working,
                        onPopInvokedWithResult: (didPop, _) {
                          if (!didPop) unawaited(_leave());
                        },
                        child: UpdateScreen(controller: controller, onLeave: _leave),
                      ),
                    ),
                ],
                // The swipe or system Back popped the update.
                onDidRemovePage: (page) {
                  if (page.key == _updateKey && controller.state.inUpdate) unawaited(controller.disconnect());
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
