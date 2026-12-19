/// Network type detection, abstracted so the core stays Flutter-free.
/// The Flutter package provides a connectivity_plus based implementation.
enum NetworkType { none, wifi, cellular, other }

abstract class NetworkInfo {
  Future<NetworkType> current();
}

class FixedNetworkInfo implements NetworkInfo {
  NetworkType type;
  FixedNetworkInfo([this.type = NetworkType.wifi]);
  @override
  Future<NetworkType> current() async => type;
}
