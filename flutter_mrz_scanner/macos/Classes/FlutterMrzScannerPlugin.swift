import FlutterMacOS
import Foundation

public class FlutterMrzScannerPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let factory = FlutterMRZScannerFactory(controller: registrar.messenger)
        registrar.register(factory, withId: "mrzscanner")
    }
}

public class FlutterMRZScannerFactory: NSObject, FlutterPlatformViewFactory {
    let controller: FlutterBinaryMessenger
    
    public init(controller: FlutterBinaryMessenger) {
        self.controller = controller
    }
    
    public func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
        let channel = FlutterMethodChannel(
            name: "mrzscanner_" + String(viewId),
            binaryMessenger: controller
        )
        let scanner = FlutterMRZScanner(NSRect.zero, viewId: viewId, channel: channel, args: args)
        let view = scanner.view()
        
        // Associate the scanner with the view to keep it alive as long as the view exists
        objc_setAssociatedObject(view, &AssociatedKeys.scanner, scanner, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        
        return view
    }
}

private struct AssociatedKeys {
    static var scanner: UInt8 = 0
}
