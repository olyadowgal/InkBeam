import 'package:flutter/services.dart';

import 'package:inkbeam/domain/devices/exceptions.dart';
import 'package:inkbeam/domain/devices/tag_connection.dart';

enum NfcAvailability { unsupported, off, on }

sealed class NfcEvent {
  const NfcEvent();
}

class TagDiscovered extends NfcEvent {
  final NfcTag tag;

  const TagDiscovered(this.tag);
}

class AvailabilityChanged extends NfcEvent {
  final NfcAvailability value;

  const AvailabilityChanged(this.value);
}

class NotIsoDepDiscovered extends NfcEvent {
  const NotIsoDepDiscovered();
}

abstract interface class NfcTag implements TagConnection {
  Future<void> close();
}

/// Finds tags and moves bytes through the platform channels.
class NfcService {
  static const _methods = MethodChannel('io.github.olyadowgal.inkbeam/nfc');
  static const _eventChannel = EventChannel('io.github.olyadowgal.inkbeam/nfc_events');

  /// Cached: a second platform subscription would replace the first one.
  late final Stream<NfcEvent> events = _eventChannel.receiveBroadcastStream().expand(_parseEvent);

  Future<NfcAvailability> availability() async => _parseAvailability(await _methods.invokeMethod<String>('state'));

  Future<void> setKeepScreenOn(bool on) => _methods.invokeMethod<void>('keepScreenOn', {'on': on});

  static NfcAvailability _parseAvailability(Object? name) => switch (name) {
        'on' => NfcAvailability.on,
        'off' => NfcAvailability.off,
        _ => NfcAvailability.unsupported,
      };

  static List<NfcEvent> _parseEvent(Object? event) => switch (event) {
        {'type': 'tag', 'tagId': final int tagId} => [TagDiscovered(_ChannelTag(tagId))],
        {'type': 'availability', 'value': final String value} => [AvailabilityChanged(_parseAvailability(value))],
        {'type': 'notIsoDep'} => const [NotIsoDepDiscovered()],
        _ => const [],
      };
}

class _ChannelTag implements NfcTag {
  final int _id;

  const _ChannelTag(this._id);

  @override
  Future<Uint8List> transceive(Uint8List apdu) async {
    final reply = await _invoke<Uint8List>('transceive', {'apdu': apdu});
    if (reply == null) throw const TagLostException();
    return reply;
  }

  @override
  Future<void> setTimeout(Duration timeout) => _invoke<void>('setTimeout', {'milliseconds': timeout.inMilliseconds});

  @override
  Future<void> close() async {
    try {
      await _invoke<void>('close');
    } on TagLostException {
      // Already gone, so there is nothing left to close.
    }
  }

  Future<T?> _invoke<T>(String method, [Map<String, Object> arguments = const {}]) async {
    try {
      return await NfcService._methods.invokeMethod<T>(method, {'tagId': _id, ...arguments});
    } on PlatformException catch (e) {
      if (e.code == 'tag_lost' || e.code == 'no_tag') throw const TagLostException();
      rethrow;
    }
  }
}
