import FlutterMacOS
import Foundation
import AVFoundation

public class FlutterMRZScanner: NSObject, FlutterPlatformView, MRZScannerViewDelegate {
    let frame: NSRect
    let viewId: Int64
    let channel: FlutterMethodChannel
    let mrzview: MRZScannerView
    
    var photoResult: FlutterResult?
    
    init(_ frame: NSRect, viewId: Int64, channel: FlutterMethodChannel, args: Any?) {
        self.frame = frame
        self.viewId = viewId
        self.channel = channel
        
        self.mrzview = MRZScannerView(frame: frame)
        
        super.init()
        self.mrzview.delegate = self
        
        channel.setMethodCallHandler({
            [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) -> Void in
            guard let self = self else { return }
            
            if (call.method == "start") {
                guard let args = call.arguments as? [String: Any],
                      let isFrontCam = args["isFrontCam"] as? Bool else {
                    return
                }
                self.mrzview.startScanning(isFrontCam)
            } else if (call.method == "stop") {
                self.mrzview.stopScanning()
            } else if (call.method == "takePhoto") {
                self.photoResult = result
                guard let args = call.arguments as? [String: Any],
                      let shouldCrop = args["crop"] as? Bool else {
                    return
                }
                self.mrzview.takePhoto(shouldCrop: shouldCrop)
            } else if (call.method == "parseImagePath") {
                // Already handled in MrzScanScreen via AppDelegate.swift for macOS
                // but we can provide a default here too if needed.
                result(FlutterMethodNotImplemented)
            }
        })
    }
    
    public func view() -> NSView {
        return self.mrzview
    }
    
    public func onParse(_ parsed: String?) {
        self.channel.invokeMethod("onParsed", arguments: parsed)
    }
    
    public func onError(_ error: String?) {
        self.channel.invokeMethod("onError", arguments: error)
    }
    
    public func onPhoto(_ data: Data?) {
        guard let photoResult = photoResult else { return }
        photoResult(data)
        self.photoResult = nil
    }
}
