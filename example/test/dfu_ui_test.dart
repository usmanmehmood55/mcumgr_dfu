import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mcumgr_dfu_example/dfu_controller.dart';
import 'package:mcumgr_dfu_example/mcuboot_image.dart';
import 'package:mcumgr_dfu_example/screens/update_screen.dart';
import 'package:mcumgr_dfu_example/widgets/parts.dart';
import 'package:mcumgr_dfu_example/widgets/shapes.dart';
import 'package:universal_ble/universal_ble.dart';

/// A browser whose chooser returns the device that was lost.
class _Chooser extends UniversalBlePlatform {
  final connected = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<BleDevice> requestDevice({ScanFilter? scanFilter, PickerPlatformConfig? platformConfig}) async =>
      BleDevice(deviceId: 'board', name: 'MCUmgr demo');

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async => BleConnectionState.disconnected;

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    connected.add(deviceId);
    throw StateError('no board here');
  }

  @override
  Future<void> disconnect(String deviceId) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('SMP reassembly can be enabled directly before uploading', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..linkUp = true
      ..deviceId = 'custom';
    final app = MaterialApp(home: UpdateScreen(controller: controller, onLeave: () {}));
    await tester.pumpWidget(app);

    final option = find.widgetWithText(SwitchListTile, 'SMP reassembly');
    expect(option.hitTestable(), findsOneWidget);
    expect(controller.state.reassembly, isFalse);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(controller.state.reassembly, isTrue);
  });

  test('the three versions for each board load from the bundled assets', () async {
    final controller = DfuController();
    addTearDown(controller.dispose);
    final hashes = <String>{};
    for (final chip in DfuController.demoBoards.keys) {
      for (final version in DfuController.demoFirmwareVersions) {
        await controller.selectDemoFirmware(chip, version);
        expect(controller.state.firmwareImage?.version, version);
        expect(hashes.add(controller.state.firmwareImage!.hash.join(',')), isTrue);
      }
    }
    expect(hashes, hasLength(9));
  });

  testWidgets('a recognized kit suggests the next version and labels matching hashes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = DfuController();
    addTearDown(controller.dispose);
    final running = McubootImage.parse(File('assets/firmware/mcumgr-demo-nrf54l15-1.0.0.signed.bin').readAsBytesSync());
    final staged = McubootImage.parse(File('assets/firmware/mcumgr-demo-nrf54l15-1.0.1.signed.bin').readAsBytesSync());
    controller.state
      ..linkUp = true
      ..deviceId = 'fixture'
      ..deviceName = 'MCUmgr nRF54L15'
      ..images = [
        SlotImage.fromMap({'active': true, 'confirmed': true, 'version': '1.0.0', 'hash': running.hash}),
        SlotImage.fromMap({'slot': 1, 'version': '1.0.1', 'hash': staged.hash}),
      ];
    await tester.pumpWidget(MaterialApp(home: UpdateScreen(controller: controller, onLeave: () {})));
    await tester.pumpAndSettle();
    final radios = find.byType(RadioListTile<String>);
    expect(radios, findsNWidgets(3));
    expect(find.descendant(of: radios, matching: find.text('Running')), findsOneWidget);
    expect(find.descendant(of: radios, matching: find.text('Already in slot 1')), findsOneWidget);
    expect(find.descendant(of: radios, matching: find.text('Browse for a signed .bin')), findsNothing);
    final stagedOption = find.widgetWithText(RadioListTile<String>, '1.0.1');
    await tester.ensureVisible(stagedOption);
    await tester.tap(stagedOption);
    await tester.pumpAndSettle();
    expect(controller.state.step, DfuStep.testBoot);
  });

  testWidgets('an unknown device offers a file or one board at a time', (tester) async {
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..linkUp = true
      ..deviceId = 'custom';
    await tester.pumpWidget(MaterialApp(home: UpdateScreen(controller: controller, onLeave: () {})));
    expect(find.text('Browse for a signed .bin'), findsOneWidget);
    await tester.tap(find.text('Choose a demo board'));
    await tester.pumpAndSettle();
    expect(find.text('nRF52 DK'), findsOneWidget);
    expect(find.text('nRF52840 DK'), findsOneWidget);
    expect(find.text('nRF54L15 DK'), findsOneWidget);
    expect(find.text('1.0.2'), findsNothing);
    await tester.tap(find.text('nRF52 DK'));
    await tester.pumpAndSettle();
    expect(find.text('nRF52 DK demo versions'), findsOneWidget);
    for (final version in DfuController.demoFirmwareVersions) {
      expect(find.text(version), findsOneWidget);
    }
  });

  test('confirmation requires the running hash to match the expected upload', () {
    final state = DfuState()
      ..linkUp = true
      ..images = [
        SlotImage.fromMap({
          'active': true,
          'confirmed': false,
          'hash': <int>[1],
        }),
      ];

    expect(state.canConfirm, isFalse);
    state.uploadedHash = Uint8List.fromList([2]);
    expect(state.canConfirm, isFalse);
    state.uploadedHash = Uint8List.fromList([1]);
    expect(state.canConfirm, isTrue);
    state.linkUp = false;
    expect(state.canConfirm, isFalse);
  });

  testWidgets('phone confirmation shows hash evidence and disables Confirm on mismatch', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..linkUp = true
      ..images = [
        SlotImage.fromMap({
          'active': true,
          'version': '1.0.1',
          'hash': <int>[1],
        }),
      ]
      ..uploadedHash = Uint8List.fromList([2]);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(393, 852), padding: EdgeInsets.only(bottom: 34), viewPadding: EdgeInsets.only(bottom: 34)),
          child: UpdateScreen(controller: controller, onLeave: () {}),
        ),
      ),
    );

    final confirm = find.ancestor(of: find.text('Confirm 1.0.1'), matching: find.byWidgetPredicate((widget) => widget is FilledButton));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(find.text('Doesn’t match the image you uploaded'), findsOneWidget);
    expect(find.text('Running 01'), findsOneWidget);
    expect(find.text('Expected 02'), findsOneWidget);
    final reset = find.ancestor(
      of: find.text('Reset without confirming'),
      matching: find.byWidgetPredicate((widget) => widget is OutlinedButton),
    );
    final note = find.text('Resetting goes back to the previous image.');
    expect(tester.getBottomLeft(note).dy, closeTo(852 - 34, 1));
    expect(tester.getTopLeft(note).dy, greaterThan(tester.getBottomLeft(reset).dy));
    final deviceCard = find.ancestor(of: find.text('Device and slots'), matching: find.byType(Card));
    final steps = find.byType(StepTrack);
    final heading = find.text('Keep 1.0.1?');
    expect(tester.getTopLeft(steps).dy - tester.getBottomLeft(deviceCard).dy, closeTo(24, 1));
    expect(tester.getTopLeft(heading).dy - tester.getBottomLeft(steps).dy, greaterThanOrEqualTo(24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('slot summary stays concise during upload and reconnect', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..linkUp = true
      ..activity = Activity.uploading
      ..images = [
        SlotImage.fromMap({'active': true, 'version': '1.0.1', 'confirmed': true}),
        SlotImage.fromMap({
          'slot': 1,
          'version': '1.0.2',
          'hash': <int>[2],
        }),
      ];
    Widget screen() => MaterialApp(
      home: UpdateScreen(controller: controller, onLeave: () {}),
    );

    await tester.pumpWidget(screen());
    expect(find.text('Running 1.0.1 · Updating slot 1'), findsOneWidget);

    controller.state
      ..linkUp = false
      ..activity = Activity.restarting;
    await tester.pumpWidget(screen());
    expect(find.text('Last seen: 1.0.1 · Slot 1: 1.0.2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('an image chosen while confirming replaces the uploaded one', () {
    final controller = DfuController();
    addTearDown(controller.dispose);
    final image = File('assets/firmware/mcumgr-demo-nrf52840-1.0.1.signed.bin').readAsBytesSync();
    controller.state
      ..linkUp = true
      ..uploadedHash = Uint8List.fromList([2])
      ..images = [
        SlotImage.fromMap({'active': true, 'hash': McubootImage.parse(image).hash}),
      ];

    controller.setFirmware(Uint8List(8), 'wrong.bin');
    expect(controller.state.uploadedHash, isNotNull);
    expect(controller.state.canConfirm, isFalse);
    controller.setFirmware(image, 'demo.bin');
    expect(controller.state.canConfirm, isTrue);
  });

  testWidgets('an image already in slot 1 can be test-booted without uploading', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = DfuController();
    addTearDown(controller.dispose);
    final image = File('assets/firmware/mcumgr-demo-nrf52840-1.0.1.signed.bin').readAsBytesSync();
    controller.state
      ..linkUp = true
      ..images = [
        SlotImage.fromMap({
          'active': true,
          'version': '1.0.0',
          'confirmed': true,
          'hash': <int>[1],
        }),
        SlotImage.fromMap({'slot': 1, 'version': '1.0.1', 'hash': McubootImage.parse(image).hash}),
      ];
    controller.setFirmware(image, 'demo.bin');
    Widget screen() => MaterialApp(
      home: UpdateScreen(controller: controller, onLeave: () {}),
    );
    await tester.pumpWidget(screen());

    await tester.tap(find.text('Continue to test boot'));
    expect(controller.state.step, DfuStep.testBoot);
  });

  testWidgets('the side panel follows an upload and a lost link', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..linkUp = true
      ..activity = Activity.uploading
      ..images = [
        SlotImage.fromMap({'active': true, 'version': '1.0.0', 'confirmed': true}),
        SlotImage.fromMap({
          'slot': 1,
          'version': '1.0.1',
          'bootable': true,
          'hash': <int>[2],
        }),
      ];
    Widget screen() => MaterialApp(
      home: UpdateScreen(controller: controller, onLeave: () {}),
    );
    await tester.pumpWidget(screen());
    expect(find.text('Receiving firmware…'), findsOneWidget);
    expect(find.text('1.0.1'), findsNothing);

    controller.state
      ..linkUp = false
      ..activity = Activity.restarting;
    await tester.pumpWidget(screen());
    expect(find.text('Image slots, last seen'), findsOneWidget);
    expect(find.text('Disconnected'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a button ignores presses right after it replaces another', (tester) async {
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..linkUp = true
      ..images = [
        SlotImage.fromMap({'active': true, 'version': '1.0.0', 'confirmed': true}),
      ];
    Widget screen() => MaterialApp(
      home: UpdateScreen(controller: controller, onLeave: () {}),
    );
    await tester.pumpWidget(screen());
    controller.state.activity = Activity.uploading;
    await tester.pumpWidget(screen());

    await tester.tap(find.text('Cancel upload'));
    expect(controller.state.cancelling, isFalse);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Cancel upload'));
    expect(controller.state.cancelling, isTrue);
  });

  test('picking the device again reconnects to it', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final chooser = _Chooser();
    UniversalBle.setInstance(chooser);
    final controller = DfuController();
    addTearDown(controller.dispose);
    controller.state
      ..deviceId = 'board'
      ..needsRepick = true;

    await controller.pickAgain();
    expect(chooser.connected, ['board']);
  });

  testWidgets('an outgoing step keeps its own height', (tester) async {
    Widget screen(int position, String name, Widget child) => MaterialApp(
      home: Center(
        child: SharedAxisSwitcher(
          position: position,
          child: KeyedSubtree(key: ValueKey(name), child: child),
        ),
      ),
    );
    await tester.pumpWidget(screen(0, 'short', Container(width: 200, color: Colors.black, child: const Text('Short'))));
    final height = tester.getSize(find.byType(Container)).height;
    await tester.pumpWidget(screen(1, 'tall', const SizedBox(width: 200, height: 400)));
    await tester.pump(const Duration(milliseconds: 30));
    expect(tester.getSize(find.byType(Container)).height, height);
    await tester.pumpAndSettle();
  });

  testWidgets('outgoing steps release layout during rapid handoffs', (tester) async {
    Widget screen(int position, String name, double height) => MaterialApp(
      home: Center(
        child: SharedAxisSwitcher(
          position: position,
          child: SizedBox(key: ValueKey(name), width: 240, height: height, child: Text(name)),
        ),
      ),
    );

    await tester.pumpWidget(screen(1, 'Upload', 300));
    await tester.pumpWidget(screen(2, 'Ready to test', 120));
    expect(tester.getSize(find.byType(SharedAxisSwitcher)).height, 120);
    expect(find.text('Upload'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 80));

    await tester.pumpWidget(screen(2, 'Reconnecting', 160));
    expect(find.text('Upload'), findsNothing);
    expect(tester.getSize(find.byType(SharedAxisSwitcher)).height, 160);
    await tester.pumpAndSettle();
    expect(find.text('Ready to test'), findsNothing);
    expect(find.text('Reconnecting'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmation pulse plays once and is skipped with Reduce Motion', (tester) async {
    Widget screen({bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: const Center(child: FirmwareConfirmedBadge(size: 96)),
      ),
    );
    final pulse = find.descendant(of: find.byType(FirmwareConfirmedBadge), matching: find.byType(Opacity));

    await tester.pumpWidget(screen());
    await tester.pump(const Duration(milliseconds: 180));
    expect(pulse, findsOneWidget);
    await tester.pumpAndSettle();
    expect(pulse, findsNothing);

    await tester.pumpWidget(screen());
    expect(pulse, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(screen(reduced: true));
    expect(pulse, findsNothing);
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('loader reaches each shape endpoint and wraps to its starting shape', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: ShapeLoader())));
    final boxes = find.descendant(of: find.byType(ShapeLoader), matching: find.byType(DecoratedBox));
    ShapeBorder currentShape() => (tester.widget<DecoratedBox>(boxes).decoration as ShapeDecoration).shape;

    await tester.pump();
    expect(currentShape(), MaterialShapeBorder(shape: MaterialShapes.softBurst));
    await tester.pump(const Duration(milliseconds: 325));
    expect(currentShape(), isNot(MaterialShapeBorder(shape: MaterialShapes.softBurst)));
    await tester.pump(const Duration(milliseconds: 325));
    expect(currentShape(), MaterialShapeBorder(shape: MaterialShapes.cookie9Sided));
    await tester.pump(const Duration(milliseconds: 3900));
    expect(currentShape(), MaterialShapeBorder(shape: MaterialShapes.softBurst));
  });

  testWidgets('loader holds a static shape with reduced motion', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(child: ShapeLoader()),
        ),
      ),
    );
    final rotation = find.descendant(of: find.byType(ShapeLoader), matching: find.byType(Transform));
    final initial = tester.widget<Transform>(rotation).transform;
    await tester.pump(const Duration(milliseconds: 975));
    expect(tester.widget<Transform>(rotation).transform, initial);
  });
}
