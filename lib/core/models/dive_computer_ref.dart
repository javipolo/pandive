/// Saved dive computer (to reconnect without rescanning, by MAC).
library;

class DiveComputerRef {
  final String address; // MAC BLE
  final String name; // advertised name
  final String? vendor;
  final String? product;

  const DiveComputerRef({
    required this.address,
    required this.name,
    this.vendor,
    this.product,
  });

  /// Vendor and product when it was saved, for a name no longer recognised.
  (String, String)? get model => switch ((vendor, product)) {
        (final v?, final p?) => (v, p),
        _ => null,
      };
}
