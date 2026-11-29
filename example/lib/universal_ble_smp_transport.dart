import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mcumgr_dfu/mcumgr_dfu.dart';
import 'package:universal_ble/universal_ble.dart';

/// An [SmpTransport] over the MCUmgr SMP GATT service, using universal_ble.
///
/// Create one after [UniversalBle.connect] succeeds, and a new one for every
/// later connection, each with a higher [generation]. The client uses the
/// generation to tell a new connection from the one a request was sent on.
class UniversalBleSmpTransport implements SmpTransport {
  UniversalBleSmpTransport(this.deviceId, this.generation) {
    _subscription = UniversalBle.connectionStream(deviceId).listen((connected) {
      _connected = connected;
      _updates.add(connection);
    });
  }

  static const service = '8d53dc1d-1db7-4cd3-868b-8a527460aa84';
  static const characteristic = 'da2e7828-fbce-4e01-ae9e-261174997c48';

  final String deviceId;
  final int generation;
  bool _connected = true;
  int _writeSize = 20;
  late final StreamSubscription<bool> _subscription;
  final _updates = StreamController<SmpConnection>.broadcast();

  @override
  SmpConnection get connection => SmpConnection(isConnected: _connected, generation: generation);

  @override
  Stream<SmpConnection> get connectionUpdates => _updates.stream;

  @override
  Stream<Uint8List> get notifications => UniversalBle.characteristicValueStream(deviceId, characteristic, serviceId: service);

  @override
  int get maximumWriteSize => _writeSize;

  @override
  Future<void> open() async {
    await UniversalBle.discoverServices(deviceId);
    await UniversalBle.subscribeNotifications(deviceId, service, characteristic);
    // A write without response carries the ATT MTU minus its 3-byte header.
    // Web Bluetooth cannot report the MTU, so use the size known to work.
    _writeSize = kIsWeb ? webBluetoothWriteSize : ((await UniversalBle.requestMtu(deviceId, 517)) - 3).clamp(20, 512);
  }

  @override
  Future<void> write(Uint8List fragment) =>
      UniversalBle.write(deviceId, service, characteristic, fragment, withoutResponse: true);

  @override
  Future<void> close() => UniversalBle.unsubscribe(deviceId, service, characteristic);

  @override
  Future<void> disconnect() async {
    if (!_connected) return;
    _connected = false;
    await UniversalBle.disconnect(deviceId);
  }

  /// Stops tracking the connection. Call it once this transport is retired.
  Future<void> dispose() async {
    await _subscription.cancel();
    await _updates.close();
  }
}
