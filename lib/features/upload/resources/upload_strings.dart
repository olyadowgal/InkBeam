part of '../view/upload_view.dart';

abstract final class _Strings {
  static const appName = 'InkBeam';
  static const choosePhoto = 'Choose photo';
  static const takePhoto = 'Take photo';
  static const sendTestPattern = 'Send test pattern';
  static const photoError = 'Could not open that photo';
  static const noPhotoPicker = 'No app on this phone can choose photos';
  static const brightness = 'Brightness';
  static const contrast = 'Contrast';

  static String look(Look look) => switch (look) {
    Look.auto => 'Auto',
    Look.original => 'Original',
    Look.vivid => 'Vivid',
    Look.blackAndWhite => 'B&W',
  };

  static String status(UploadState state) => switch (state.status) {
    UploadStatus.noNfc => 'This phone has no NFC',
    UploadStatus.nfcOff => 'NFC is off. Turn it on in Settings.',
    UploadStatus.ready => 'Hold the display to the back of your phone',
    UploadStatus.reading => 'Reading the display, hold still...',
    UploadStatus.sending => 'Sending, keep holding...',
    UploadStatus.refreshing => 'Updating the screen, keep holding...',
    UploadStatus.done => 'Done, you can move the phone away',
    UploadStatus.noAnswer => 'No answer yet. Keep holding and slide the display slightly.',
    UploadStatus.notSupported => 'Not a supported display',
    UploadStatus.unsupportedVariant => 'This display variant is not supported',
    UploadStatus.refreshFailed => 'The screen did not refresh. Tap again.',
    UploadStatus.unexpectedSize =>
      'Unexpected screen size ${state.rejectedSize?.width} x ${state.rejectedSize?.height}',
    UploadStatus.needPhoto => 'Found a display (${state.size.width} x ${state.size.height}). Choose a photo, then tap.',
    UploadStatus.sizeChanged => 'Screen is ${state.size.width} x ${state.size.height}. Check the crop and tap again.',
    UploadStatus.preparing => 'Still preparing the picture. Tap again.',
  };
}
