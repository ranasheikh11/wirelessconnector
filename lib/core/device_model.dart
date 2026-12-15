enum Transport { usb, wifi }

class DeviceInfo {
  /// The id adb uses (`-s <id>`): a USB serial, `ip:port`, or an mDNS name.
  final String id;

  /// Hardware serial. Used to recognise the same phone on USB and Wi-Fi.
  final String serial;
  final String model;
  final String manufacturer;
  final String androidVersion;
  final int batteryLevel;

  /// adb state: `device`, `unauthorized`, `offline`.
  final String state;
  final bool isConnected;
  final Transport transport;

  const DeviceInfo({
    required this.id,
    this.serial = '',
    this.model = '',
    this.manufacturer = '',
    this.androidVersion = '',
    this.batteryLevel = -1,
    this.state = 'device',
    this.isConnected = true,
    this.transport = Transport.usb,
  });

  bool get isReady => isConnected && state == 'device';
  bool get isUnauthorized => state == 'unauthorized';
  bool get hasDetails => model.isNotEmpty;

  String get displayName {
    if (model.isNotEmpty) return model.replaceAll('_', ' ');
    return transport == Transport.usb ? 'Android device' : 'Wireless device';
  }

  /// Address part of a Wi-Fi id, or null.
  String? get address {
    final m = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3}:\d+)$').firstMatch(id);
    return m?.group(1);
  }

  String get connectionLabel {
    if (!isConnected) return 'Offline';
    if (isUnauthorized) return 'Waiting for approval';
    if (transport == Transport.usb) return 'USB';
    return address ?? 'Wi-Fi';
  }

  DeviceInfo copyWith({
    String? serial,
    String? model,
    String? manufacturer,
    String? androidVersion,
    int? batteryLevel,
    String? state,
    bool? isConnected,
  }) {
    return DeviceInfo(
      id: id,
      serial: serial ?? this.serial,
      model: model ?? this.model,
      manufacturer: manufacturer ?? this.manufacturer,
      androidVersion: androidVersion ?? this.androidVersion,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      state: state ?? this.state,
      isConnected: isConnected ?? this.isConnected,
      transport: transport,
    );
  }
}
