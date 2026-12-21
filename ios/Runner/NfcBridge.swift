import CoreNFC
import Flutter
import UIKit

/// Finds tags and moves bytes with Core NFC; see docs/flutter-native-bridge.md.
///
/// Experimental: iOS only reports a tag inside a system-owned reader session, so a session is
/// started when the app becomes active and the tag stays usable until the session ends.
final class NfcBridge: NSObject, FlutterStreamHandler, NFCTagReaderSessionDelegate {
  private let methods: FlutterMethodChannel
  private let events: FlutterEventChannel
  private var sink: FlutterEventSink?
  private var session: NFCTagReaderSession?
  private var tag: NFCISO7816Tag?
  private var lastTagId = 0

  init(messenger: FlutterBinaryMessenger) {
    methods = FlutterMethodChannel(name: "io.github.olyadowgal.inkbeam/nfc", binaryMessenger: messenger)
    events = FlutterEventChannel(name: "io.github.olyadowgal.inkbeam/nfc_events", binaryMessenger: messenger)
    super.init()
    methods.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    events.setStreamHandler(self)
    NotificationCenter.default.addObserver(
      self, selector: #selector(didBecomeActive),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  private var state: String { NFCTagReaderSession.readingAvailable ? "on" : "unsupported" }

  @objc private func didBecomeActive() {
    startSession()
    emit(["type": "availability", "value": state])
  }

  private func startSession() {
    guard session == nil, NFCTagReaderSession.readingAvailable else { return }
    guard let created = NFCTagReaderSession(pollingOption: [.iso14443], delegate: self, queue: .main) else { return }
    created.alertMessage = "Hold the top of your iPhone near the device."
    session = created
    created.begin()
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "state":
      result(state)
    case "keepScreenOn":
      UIApplication.shared.isIdleTimerDisabled = (args?["on"] as? Bool) == true
      result(nil)
    case "setTimeout":
      // Core NFC has no per-tag timeout to set.
      result(nil)
    case "close":
      session?.invalidate()
      result(nil)
    case "transceive":
      guard let tag = tag, (args?["tagId"] as? Int) == lastTagId else {
        return result(FlutterError(code: "no_tag", message: "That tag is no longer open", details: nil))
      }
      guard let data = (args?["apdu"] as? FlutterStandardTypedData)?.data,
        let apdu = NFCISO7816APDU(data: data)
      else {
        return result(FlutterError(code: "tag_lost", message: "Not a valid APDU", details: nil))
      }
      tag.sendCommand(apdu: apdu) { response, sw1, sw2, error in
        if let error = error {
          result(FlutterError(code: "tag_lost", message: error.localizedDescription, details: nil))
        } else {
          // Same shape as Android: reply data followed by the two status bytes.
          result(FlutterStandardTypedData(bytes: response + Data([sw1, sw2])))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func emit(_ event: [String: Any]) { sink?(event) }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

  func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
    NSLog("InkBeam NFC session ended: \(error.localizedDescription)")
    tag = nil
    self.session = nil
  }

  func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
    guard case .iso7816(let found)? = tags.first else {
      session.invalidate(errorMessage: "That is not a supported device.")
      return emit(["type": "notIsoDep"])
    }
    session.connect(to: tags.first!) { [weak self] error in
      guard let self = self else { return }
      self.tag = found
      self.lastTagId += 1
      if let error = error { NSLog("InkBeam NFC connect failed: \(error.localizedDescription)") }
      self.emit(["type": "tag", "tagId": self.lastTagId])
    }
  }
}
