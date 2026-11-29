import 'dart:async';
import 'dart:ui' show AppExitType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'dfu_controller.dart';

/// The macOS menu bar: the app's commands, always listed, and disabled when
/// they don't apply. Other platforms get [child] alone.
class MacMenu extends StatelessWidget {
  const MacMenu({super.key, required this.controller, required this.onLeave, required this.child});

  final DfuController controller;
  final VoidCallback onLeave;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return child;
    final state = controller.state;
    final ready = state.inUpdate && state.linkUp && !state.busy;
    final canChoose = state.inUpdate && state.step == DfuStep.upload && !state.busy;
    return PlatformMenuBar(
      menus: [
        _menu('MCUmgr DFU', [
          [_system(PlatformProvidedMenuItemType.about)],
          [
            _system(PlatformProvidedMenuItemType.hide),
            _system(PlatformProvidedMenuItemType.hideOtherApplications),
            _system(PlatformProvidedMenuItemType.showAllApplications),
          ],
          [_system(PlatformProvidedMenuItemType.quit)],
        ]),
        _menu('File', [
          [_item('Choose Image…', canChoose ? controller.pickFirmware : null, key: LogicalKeyboardKey.keyO)],
          [
            _item('Close', () {
              unawaited(ServicesBinding.instance.exitApplication(AppExitType.cancelable));
            }, key: LogicalKeyboardKey.keyW),
          ],
        ]),
        _menu('Device', [
          [
            _item(
              'Scan for Devices',
              !state.inUpdate && !state.busy && state.scan != ScanStatus.scanning ? controller.scan : null,
              key: LogicalKeyboardKey.keyR,
            ),
          ],
          [
            _item('Read Slots', ready ? controller.refresh : null, key: LogicalKeyboardKey.keyR, shift: true),
            _item('Reset Device', ready ? controller.resetDevice : null),
          ],
          [_item('Disconnect', state.inUpdate ? onLeave : null, key: LogicalKeyboardKey.keyD, shift: true)],
        ]),
        _menu('View', [
          [_system(PlatformProvidedMenuItemType.toggleFullScreen)],
        ]),
        _menu('Window', [
          [_system(PlatformProvidedMenuItemType.minimizeWindow), _system(PlatformProvidedMenuItemType.zoomWindow)],
          [_system(PlatformProvidedMenuItemType.arrangeWindowsInFront)],
        ]),
      ],
      child: child,
    );
  }

  static PlatformMenu _menu(String label, List<List<PlatformMenuItem>> groups) => PlatformMenu(
    label: label,
    menus: [for (final group in groups) PlatformMenuItemGroup(members: group)],
  );

  static PlatformMenuItem _system(PlatformProvidedMenuItemType type) => PlatformProvidedMenuItem(type: type);

  static PlatformMenuItem _item(String label, VoidCallback? onSelected, {LogicalKeyboardKey? key, bool shift = false}) =>
      PlatformMenuItem(
        label: label,
        onSelected: onSelected,
        shortcut: key == null ? null : SingleActivator(key, meta: true, shift: shift),
      );
}
