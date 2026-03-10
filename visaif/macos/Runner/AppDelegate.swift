import Cocoa
import FlutterMacOS
import Vision

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationDidFinishLaunching(_ notification: Notification) {
    let controller = mainFlutterWindow?.contentViewController as! FlutterViewController
    let channel = FlutterMethodChannel(name: "mrz_ocr", binaryMessenger: controller.engine.binaryMessenger)
    
    channel.setMethodCallHandler { (call, result) in
      if call.method == "recognizeText" {
        guard let args = call.arguments as? [String: Any],
              let path = args["path"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Path is required", details: nil))
          return
        }
        self.recognizeText(at: path, result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func recognizeText(at path: String, result: @escaping FlutterResult) {
    let url = URL(fileURLWithPath: path)
    let requestHandler = VNImageRequestHandler(url: url, options: [:])
    
    let request = VNRecognizeTextRequest { (request, error) in
      if let error = error {
        result(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
        return
      }
      
      guard let observations = request.results as? [VNRecognizedTextObservation] else {
        result("")
        return
      }
      
      let recognizedStrings = observations.compactMap { observation in
        observation.topCandidates(1).first?.string
      }
      
      result(recognizedStrings.joined(separator: "\n"))
    }
    
    request.recognitionLevel = .accurate
    // MRZ is typically alphanumeric + <. Accurate mode is best.
    
    do {
      try requestHandler.perform([request])
    } catch {
      result(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
