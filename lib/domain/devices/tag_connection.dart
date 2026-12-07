import 'dart:typed_data';

abstract interface class TagConnection {
  Future<Uint8List> transceive(Uint8List apdu);
  Future<void> setTimeout(Duration timeout);
}
