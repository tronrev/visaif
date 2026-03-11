import UIKit
import AVFoundation
import AudioToolbox
import Vision
import MLKitTextRecognition
import MLKitVision

public protocol MRZScannerViewDelegate: class {
    func onParse(_ parsed: String?)
    func onError(_ error: String?)
    func onPhoto(_ data: Data?)
}
public class MRZScannerView: UIView {
    fileprivate let textRecognizer = TextRecognizer.textRecognizer(options: TextRecognizerOptions())
    
    fileprivate let captureSession = AVCaptureSession()
    fileprivate let videoOutput = AVCaptureVideoDataOutput()
    fileprivate let photoOutput = AVCapturePhotoOutput()
    fileprivate let videoPreviewLayer = AVCaptureVideoPreviewLayer()
    fileprivate var isScanningPaused = false
    fileprivate var observer: NSKeyValueObservation?
    @objc public dynamic var isScanning = false
    public weak var delegate: MRZScannerViewDelegate?
    private var photoData: Data?
    fileprivate var shouldCrop: Bool = false
    fileprivate var isFrontCam: Bool = false
    private var isProcessing = false

    fileprivate var interfaceOrientation: UIInterfaceOrientation {
        return UIApplication.shared.statusBarOrientation
    }
    
    // MARK: Initializers
    override public init(frame: CGRect) {
        super.init(frame: frame)
//        initialize()
    }
    
    required public init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
//        initialize()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: Overriden methods
    override public func prepareForInterfaceBuilder() {
        setViewStyle()
    }
    
    override public func layoutSubviews() {
        super.layoutSubviews()
        adjustVideoPreviewLayerFrame()
    }
    
    // MARK: Scanning
    public func startScanning(_ isFrontCam: Bool) {
        self.isFrontCam = isFrontCam
        if captureSession.inputs.isEmpty {
            self.initialize();
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            
            self?.captureSession.startRunning()
            DispatchQueue.main.async { [weak self] in self?.adjustVideoPreviewLayerFrame() }
        }
    }
    
    public func stopScanning() {
        captureSession.stopRunning()
    }
    
    public func takePhoto(shouldCrop: Bool) {
        self.shouldCrop = shouldCrop
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }
    
    // MARK: MRZ
    fileprivate func mrz(from cgImage: CGImage, completion: @escaping (String?) -> Void) {
        let visionImage = VisionImage(image: UIImage(cgImage: cgImage))
        visionImage.orientation = .up
        
        textRecognizer.process(visionImage) { result, error in
            guard error == nil, let result = result else {
                completion(nil)
                return
            }
            completion(result.text)
        }
    }

    // MARK: Static still-image MRZ parsing (used for album import)
    /// Runs the same Vision + ML Kit pipeline used for camera frames on a still
    /// image loaded from `filePath`. Calls `completion` on the main queue with
    /// the raw recognised text, or nil on failure.
    public static func parseImagePath(_ filePath: String, completion: @escaping (String?) -> Void) {
        guard let image = UIImage(contentsOfFile: filePath),
              let cgImage = image.cgImage else {
            NSLog("[MRZ-NATIVE] ❌ Could not load image from path: %@", filePath)
            DispatchQueue.main.async { completion(nil) }
            return
        }

        NSLog("[MRZ-NATIVE] 📸 Loaded image: %dx%d orientation=%d",
              cgImage.width, cgImage.height, image.imageOrientation.rawValue)

        // Normalize EXIF orientation so Vision sees an upright image
        let oriented = MRZScannerView.normalizedCGImage(cgImage, orientation: image.imageOrientation)
        NSLog("[MRZ-NATIVE] 🔄 Normalized image: %dx%d", oriented.width, oriented.height)

        DispatchQueue.global(qos: .userInitiated).async {
            let imageWidth = CGFloat(oriented.width)
            let imageHeight = CGFloat(oriented.height)
            let handler = VNImageRequestHandler(cgImage: oriented, options: [:])

            let detectText = VNDetectTextRectanglesRequest { request, error in
                if let error = error {
                    NSLog("[MRZ-NATIVE] ❌ VNDetectTextRectangles error: %@", error.localizedDescription)
                    MRZScannerView.runMLKit(on: oriented, label: "full-image-fallback", completion: completion)
                    return
                }
                guard let results = request.results as? [VNTextObservation], !results.isEmpty else {
                    NSLog("[MRZ-NATIVE] ⚠️ No text rectangles found - fallback to full image")
                    MRZScannerView.runMLKit(on: oriented, label: "full-image-fallback", completion: completion)
                    return
                }

                NSLog("[MRZ-NATIVE] 📋 Vision found %d text observation(s)", results.count)

                let transform = CGAffineTransform.identity
                    .scaledBy(x: imageWidth, y: -imageHeight)
                    .translatedBy(x: 0, y: -1)

                let allRects = results.map { $0.boundingBox.applying(transform) }
                for (i, r) in allRects.enumerated() {
                    NSLog("[MRZ-NATIVE]   rect[%d] w=%.0f h=%.0f (%.0f%% of width)", i, r.width, r.height, r.width / imageWidth * 100)
                }

                // MRZ lines span >= 50% of image width
                let mrzRects = allRects.filter { $0.width > imageWidth * 0.5 }
                NSLog("[MRZ-NATIVE] 🔍 MRZ candidate rects (>50%% width): %d", mrzRects.count)

                guard !mrzRects.isEmpty else {
                    NSLog("[MRZ-NATIVE] ⚠️ No wide rects - fallback to full image")
                    MRZScannerView.runMLKit(on: oriented, label: "full-image-fallback", completion: completion)
                    return
                }

                let mrzRegion = mrzRects.reduce(into: CGRect.null) { $0 = $0.union($1) }
                NSLog("[MRZ-NATIVE] 📐 MRZ region: x=%.0f y=%.0f w=%.0f h=%.0f (%.0f%% of height)",
                      mrzRegion.minX, mrzRegion.minY, mrzRegion.width, mrzRegion.height,
                      mrzRegion.height / imageHeight * 100)

                // Expand the crop rect vertically to avoid cutting MRZ lines short.
                // Vision detection is tight; MRZ lines are easily clipped without padding.
                let vPad = mrzRegion.height * 0.5 // 50% padding above and below
                let paddedRegion = CGRect(
                    x: 0, // use full width
                    y: max(0, mrzRegion.minY - vPad),
                    width: imageWidth,
                    height: min(imageHeight, mrzRegion.height + vPad * 2)
                ).intersection(CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight))

                NSLog("[MRZ-NATIVE] 📐 Padded region: x=%.0f y=%.0f w=%.0f h=%.0f (%.0f%% of height)",
                      paddedRegion.minX, paddedRegion.minY, paddedRegion.width, paddedRegion.height,
                      paddedRegion.height / imageHeight * 100)

                // Avoid processing the full page (MRZ is in bottom ~60%)
                guard paddedRegion.height <= imageHeight * 0.6,
                      let cropped = oriented.cropping(to: paddedRegion) else {
                    NSLog("[MRZ-NATIVE] ⚠️ Region too large (%.0f%%) - fallback to full image",
                          paddedRegion.height / imageHeight * 100)
                    MRZScannerView.runMLKit(on: oriented, label: "full-image-fallback", completion: completion)
                    return
                }

                NSLog("[MRZ-NATIVE] ✂️ Cropped MRZ region: %dx%d", cropped.width, cropped.height)
                MRZScannerView.runMLKit(on: cropped, label: "cropped-mrz", completion: completion)
            }

            try? handler.perform([detectText])
        }
    }

    private static func runMLKit(on cgImage: CGImage, label: String = "default", completion: @escaping (String?) -> Void) {
        let recognizer = TextRecognizer.textRecognizer(options: TextRecognizerOptions())
        let visionImage = VisionImage(image: UIImage(cgImage: cgImage))
        visionImage.orientation = .up
        recognizer.process(visionImage) { result, error in
            if let error = error {
                NSLog("[MRZ-NATIVE] ❌ MLKit error (%@): %@", label, error.localizedDescription)
            } else if let text = result?.text {
                NSLog("[MRZ-NATIVE] ✅ MLKit result (%@):\n%@", label, text)
            } else {
                NSLog("[MRZ-NATIVE] ⚠️ MLKit returned nil result (%@)", label)
            }
            DispatchQueue.main.async {
                completion(error == nil ? result?.text : nil)
            }
        }
    }

    /// Redraws image so pixel data is upright regardless of EXIF orientation.
    private static func normalizedCGImage(_ cgImage: CGImage, orientation: UIImage.Orientation) -> CGImage {
        guard orientation != .up else { return cgImage }
        let uiImg = UIImage(cgImage: cgImage, scale: 1.0, orientation: orientation)
        let renderer = UIGraphicsImageRenderer(size: uiImg.size)
        let normalised = renderer.image { _ in uiImg.draw(at: .zero) }
        return normalised.cgImage ?? cgImage
    }

    // MARK: Document Image from Photo cropping
    fileprivate func cutoutRect(for cgImage: CGImage) -> CGRect {
        let imageWidth = CGFloat(cgImage.width)
        let imageHeight = CGFloat(cgImage.height)
        let rect = videoPreviewLayer.metadataOutputRectConverted(fromLayerRect: calculateCutoutRect())
        let videoOrientation = videoPreviewLayer.connection!.videoOrientation

        if videoOrientation == .portrait || videoOrientation == .portraitUpsideDown {
            return CGRect(x: (rect.minY * imageWidth), y: (rect.minX * imageHeight), width: (rect.height * imageWidth), height: (rect.width * imageHeight))
        }
        else {
            return CGRect(x: (rect.minX * imageWidth), y: (rect.minY * imageHeight), width: (rect.width * imageWidth), height: (rect.height * imageHeight))
        }
    }
    
    fileprivate func documentImage(from cgImage: CGImage) -> CGImage {
        let croppingRect = cutoutRect(for: cgImage)
        return cgImage.cropping(to: croppingRect) ?? cgImage
    }
    
    // MARK: UIApplication Observers
    @objc fileprivate func appWillEnterForeground() {
        if isScanningPaused {
            isScanningPaused = false
            startScanning(self.isFrontCam)
        }
    }
    
    @objc fileprivate func appDidEnterBackground() {
        if isScanning {
            isScanningPaused = true
            stopScanning()
        }
    }
    
    // MARK: Init methods
    fileprivate func initialize() {
        setViewStyle()
        initCaptureSession()
        addAppObservers()
    }
    
    fileprivate func setViewStyle() {
        backgroundColor = .black
    }
    
    fileprivate func initCaptureSession() {
        captureSession.sessionPreset = .hd1920x1080
        
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: self.isFrontCam ? .front : .back) else {
            delegate?.onError("Camera not accessible")
            print("Camera not accessible")
            return
        }
        
        guard let deviceInput = try? AVCaptureDeviceInput(device: camera) else {
            delegate?.onError("Capture input could not be initialized")
            print("Capture input could not be initialized")
            return
        }
        
        observer = captureSession.observe(\.isRunning, options: [.new]) { [unowned self] (model, change) in
            // CaptureSession is started from the global queue (background). Change the `isScanning` on the main
            // queue to avoid triggering the change handler also from the global queue as it may affect the UI.
            DispatchQueue.main.async { [weak self] in self?.isScanning = change.newValue! }
        }
        
        if captureSession.canAddInput(deviceInput) && captureSession.canAddOutput(videoOutput) && captureSession.canAddOutput(photoOutput) {
            captureSession.addInput(deviceInput)
            captureSession.addOutput(videoOutput)
            captureSession.addOutput(photoOutput)
            
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "video_frames_queue", qos: .userInteractive, attributes: [], autoreleaseFrequency: .workItem))
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA] as [String : Any]
            videoOutput.connection(with: .video)!.videoOrientation = AVCaptureVideoOrientation(orientation: interfaceOrientation)
            
            videoPreviewLayer.session = captureSession
            videoPreviewLayer.videoGravity = .resizeAspectFill
            
            layer.insertSublayer(videoPreviewLayer, at: 0)
        }
        else {
            delegate?.onError("Input & Output could not be added to the session")
        }
    }
    
    fileprivate func addAppObservers() {
        NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillEnterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    
    // MARK: Misc
    fileprivate func adjustVideoPreviewLayerFrame() {
        videoOutput.connection(with: .video)?.videoOrientation = AVCaptureVideoOrientation(orientation: interfaceOrientation)
        videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation(orientation: interfaceOrientation)
        videoPreviewLayer.frame = bounds
    }
    
    fileprivate func calculateCutoutRect() -> CGRect {
        let documentFrameRatio = CGFloat(1.42) // Passport's size (ISO/IEC 7810 ID-3) is 125mm × 88mm
        let (width, height): (CGFloat, CGFloat)

        
        if bounds.height > bounds.width {
            width = (bounds.width * 0.9) // Fill 90% of the width
            height = (width / documentFrameRatio)
        }
        else {
            height = (bounds.height * 0.75) // Fill 75% of the height
            width = (height * documentFrameRatio)
        }

        let topOffset = (bounds.height - height) / 2
        let leftOffset = (bounds.width - width) / 2

        return CGRect(x: leftOffset, y: topOffset, width: width, height: height)
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
extension MRZScannerView: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if self.isProcessing { return }
        
        guard let cgImage = CMSampleBufferGetImageBuffer(sampleBuffer)?.cgImage else {
            return
        }
        
        self.isProcessing = true
        let documentImage = self.documentImage(from: cgImage)
        let imageRequestHandler = VNImageRequestHandler(cgImage: documentImage, options: [:])
        
        let detectTextRectangles = VNDetectTextRectanglesRequest { [unowned self] request, error in
            defer {
                // If we don't reach the ML Kit process block, we must reset the flag here
            }

            guard error == nil, let results = request.results as? [VNTextObservation], !results.isEmpty else {
                self.isProcessing = false
                return
            }
            
            let imageWidth = CGFloat(documentImage.width)
            let imageHeight = CGFloat(documentImage.height)
            let transform = CGAffineTransform.identity.scaledBy(x: imageWidth, y: -imageHeight).translatedBy(x: 0, y: -1)
            let mrzTextRectangles = results.map({ $0.boundingBox.applying(transform) }).filter({ $0.width > (imageWidth * 0.6) })
            let mrzRegionRect = mrzTextRectangles.reduce(into: CGRect.null, { $0 = $0.union($1) })
            
            guard mrzRegionRect != .null, mrzRegionRect.height <= (imageHeight * 0.4) else {
                self.isProcessing = false
                return
            }
            
            if let mrzTextImage = documentImage.cropping(to: mrzRegionRect) {
                self.mrz(from: mrzTextImage) { mrzResult in
                    defer { self.isProcessing = false }
                    if var mrzResult = mrzResult {
                        // Strict character filtering (preserve newlines for splitting)
                        let allowList = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789<\n"
                        mrzResult = String(mrzResult.uppercased().filter { allowList.contains($0) })

                        DispatchQueue.main.async {
                            self.delegate?.onParse(mrzResult)
                        }
                    }
                }
            } else {
                self.isProcessing = false
            }
        }
        
        try? imageRequestHandler.perform([detectTextRectangles])
    }
}

extension MRZScannerView: AVCapturePhotoCaptureDelegate {
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            print("Error capturing photo: \(error)")
        } else {
            photoData = photo.fileDataRepresentation()
            let cgImage = photo.cgImageRepresentation()!
            let rotated = createMatchingBackingDataWithImage(imageRef: cgImage, orienation: UIImage.Orientation.left)
            let resized = resize(rotated!)
            if (self.shouldCrop) {
                let document = self.documentImage(from: resized ?? rotated!)
                delegate?.onPhoto(document.png)
            } else {
                let img = resized ?? rotated!
                delegate?.onPhoto(img.png)
            }
        }
    }
    
    func createMatchingBackingDataWithImage(imageRef: CGImage?, orienation: UIImage.Orientation) -> CGImage?
    {
        var orientedImage: CGImage?

        if let imageRef = imageRef {
            let originalWidth = imageRef.width
            let originalHeight = imageRef.height
            let bitsPerComponent = imageRef.bitsPerComponent
            let bytesPerRow = imageRef.bytesPerRow

            let bitmapInfo = imageRef.bitmapInfo

            guard let colorSpace = imageRef.colorSpace else {
                return nil
            }

            var degreesToRotate: Double
            var swapWidthHeight: Bool
            var mirrored: Bool
            switch orienation {
            case .up:
                degreesToRotate = 0.0
                swapWidthHeight = false
                mirrored = false
                break
            case .upMirrored:
                degreesToRotate = 0.0
                swapWidthHeight = false
                mirrored = true
                break
            case .right:
                degreesToRotate = 90.0
                swapWidthHeight = true
                mirrored = false
                break
            case .rightMirrored:
                degreesToRotate = 90.0
                swapWidthHeight = true
                mirrored = true
                break
            case .down:
                degreesToRotate = 180.0
                swapWidthHeight = false
                mirrored = false
                break
            case .downMirrored:
                degreesToRotate = 180.0
                swapWidthHeight = false
                mirrored = true
                break
            case .left:
                degreesToRotate = -90.0
                swapWidthHeight = true
                mirrored = false
                break
            case .leftMirrored:
                degreesToRotate = -90.0
                swapWidthHeight = true
                mirrored = true
                break
            }
            let radians = degreesToRotate * Double.pi / 180.0

            var width: Int
            var height: Int
            if swapWidthHeight {
                width = originalHeight
                height = originalWidth
            } else {
                width = originalWidth
                height = originalHeight
            }

            let contextRef = CGContext(data: nil, width: width, height: height, bitsPerComponent: bitsPerComponent, bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: bitmapInfo.rawValue)
            contextRef?.translateBy(x: CGFloat(width) / 2.0, y: CGFloat(height) / 2.0)
            if mirrored {
                contextRef?.scaleBy(x: -1.0, y: 1.0)
            }
            contextRef?.rotate(by: CGFloat(radians))
            if swapWidthHeight {
                contextRef?.translateBy(x: -CGFloat(height) / 2.0, y: -CGFloat(width) / 2.0)
            } else {
                contextRef?.translateBy(x: -CGFloat(width) / 2.0, y: -CGFloat(height) / 2.0)
            }
            contextRef?.draw(imageRef, in: CGRect(x: 0.0, y: 0.0, width: CGFloat(originalWidth), height: CGFloat(originalHeight)))
            orientedImage = contextRef?.makeImage()
        }

        return orientedImage
    }
    
    func resize(_ image: CGImage) -> CGImage? {
        var ratio: Float = 0.0
        let imageWidth = Float(image.width)
        let imageHeight = Float(image.height)
        let maxWidth: Float = 720.0
        let maxHeight: Float = 1280.0
        
        // Get ratio (landscape or portrait)
        if (imageWidth > imageHeight) {
            ratio = maxWidth / imageWidth
        } else {
            ratio = maxHeight / imageHeight
        }
        
        // Calculate new size based on the ratio
        if ratio > 1 {
            ratio = 1
        }
        
        let width = imageWidth * ratio
        let height = imageHeight * ratio
        
        guard let colorSpace = image.colorSpace else { return nil }
        guard let context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: image.bitsPerComponent, bytesPerRow: image.bytesPerRow, space: colorSpace, bitmapInfo: image.bitmapInfo.rawValue) else { return nil }
        
        // draw image to context (resizing it)
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: Int(width), height: Int(height)))
        
        // extract resulting image from context
        return context.makeImage()

    }
}

extension AVCaptureVideoOrientation {
    internal init(orientation: UIInterfaceOrientation) {
        switch orientation {
        case .portrait:
            self = .portrait
        case .portraitUpsideDown:
            self = .portraitUpsideDown
        case .landscapeLeft:
            self = .landscapeLeft
        case .landscapeRight:
            self = .landscapeRight
        default:
            self = .portrait
        }
    }
}

extension CVImageBuffer {
    var cgImage: CGImage? {
        CVPixelBufferLockBaseAddress(self, .readOnly)
        
        let baseAddress = CVPixelBufferGetBaseAddress(self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(self)
        let (width, height) = (CVPixelBufferGetWidth(self), CVPixelBufferGetHeight(self))
        let bitmapInfo = CGBitmapInfo(rawValue: (CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue))
        let context = CGContext.init(data: baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo.rawValue)
        
        guard let cgImage = context?.makeImage() else {
            return nil
        }
        
        CVPixelBufferUnlockBaseAddress(self, .readOnly)
        
        return cgImage
    }
}

extension CGImage {
    var png: Data? {
        guard let mutableData = CFDataCreateMutable(nil, 0),
            let destination = CGImageDestinationCreateWithData(mutableData, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, self, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return mutableData as Data
    }
}
