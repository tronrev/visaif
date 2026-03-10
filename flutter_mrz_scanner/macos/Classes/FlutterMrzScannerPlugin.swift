import FlutterMacOS
import Foundation

public class FlutterMrzScannerPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let factory = FlutterMRZScannerFactory(controller: registrar.messenger)
        registrar.register(factory, m_id: "mrzscanner")
    }
}

public class FlutterMRZScannerFactory: NSObject, FlutterPlatformViewFactory {
    let controller: FlutterBinaryMessenger
    
    public init(controller: FlutterBinaryMessenger) {
        self.controller = controller
    }
    
    public func create(withFrame frame: NSRect, viewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
        let channel = FlutterMethodChannel(
            name: "mrzscanner_" + String(viewId),
            binaryMessenger: controller
        )
        return FlutterMRZScanner(frame, viewId: viewId, channel: channel, args: args)
    }
}
