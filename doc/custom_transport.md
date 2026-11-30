# Using another Bluetooth library

The package sends bytes through an `SmpTransport`, which you can write for any
library. The [one for
universal_ble](https://github.com/usmanmehmood55/mcumgr_dfu/blob/main/example/lib/universal_ble_smp_transport.dart)
is about 70 lines.

Copy this and fill in the parts marked `TODO`:

```dart
import 'dart:async';
import 'dart:typed_data';

import 'package:mcumgr_dfu/mcumgr_dfu.dart';

const smpService = '8d53dc1d-1db7-4cd3-868b-8a527460aa84';
const smpCharacteristic = 'da2e7828-fbce-4e01-ae9e-261174997c48';

class MySmpTransport implements SmpTransport {
  MySmpTransport(this.deviceId, this.generation) {
    // TODO: call this whenever your library reports a connection change:
    //   _connected = isConnected;
    //   _updates.add(connection);
  }

  final String deviceId;
  final int generation;
  bool _connected = true;
  final _updates = StreamController<SmpConnection>.broadcast();

  @override
  SmpConnection get connection => SmpConnection(isConnected: _connected, generation: generation);

  @override
  Stream<SmpConnection> get connectionUpdates => _updates.stream;

  // TODO: the values the device sends on smpCharacteristic.
  @override
  Stream<Uint8List> get notifications => throw UnimplementedError();

  // TODO: how many bytes one write can carry: the negotiated MTU minus 3.
  @override
  int get maximumWriteSize => 20;

  @override
  Future<void> open() async {
    // TODO: discover services, turn on notifications, ask for a larger MTU.
  }

  @override
  Future<void> write(Uint8List fragment) async {
    // TODO: write to smpCharacteristic without response, in order.
  }

  @override
  Future<void> close() async {
    // TODO: turn off notifications.
  }

  @override
  Future<void> disconnect() async {
    // TODO: close the Bluetooth connection.
  }
}
```

## The rules

- Create the transport once the device is connected.
- Use one transport and one client per connection, each with a higher
  `generation` than the last. The client uses it to notice that a reply belongs
  to an older connection.
- Keep writes in order, and finish one before starting the next.
- Pass notifications on unchanged. The client puts split messages together.
- In a browser, use `webBluetoothWriteSize` (180) for `maximumWriteSize`,
  because Web Bluetooth can't report the MTU.

Zephyr's [SMP transport specification](https://docs.zephyrproject.org/latest/services/device_mgmt/smp_transport.html)
describes the Bluetooth service.
