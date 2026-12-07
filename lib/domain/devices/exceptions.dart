/// The tag left the field in the middle of an exchange.
class TagLostException implements Exception {
  const TagLostException();
}

/// The tag is not a device this app can write to.
class UnsupportedTagException implements Exception {
  /// A known display, but a variant with a different protocol.
  final bool otherVariant;

  const UnsupportedTagException(this.otherVariant);
}

class RefreshFailedException implements Exception {
  const RefreshFailedException();
}

/// The device answered something the transfer cannot continue from.
class ProtocolException implements Exception {
  final String message;

  const ProtocolException(this.message);

  @override
  String toString() => 'ProtocolException: $message';
}
