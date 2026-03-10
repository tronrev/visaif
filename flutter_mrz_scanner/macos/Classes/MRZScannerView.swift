import AppKit
import AVFoundation
import Vision

public protocol MRZScannerViewDelegate: AnyObject {
    func onParse(_ parsed: String?)
    func onError(_ error: String?)
    func onPhoto(_ data: Data?)
}

public class MRZScannerView: NSView {
    
    fileprivate let captureSession = AVCaptureSession()
    fileprivate let videoOutput = AVCaptureVideoDataOutput()
    fileprivate let photoOutput = AVCapturePhotoOutput()
    fileprivate let videoPreviewLayer = AVCaptureVideoPreviewLayer()
    
    public weak var delegate: MRZScannerViewDelegate?
    fileprivate var shouldCrop: Bool = false
    fileprivate var isFrontCam: Bool = false
    
    // MARK: Initializers
    override public init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        initialize()
    }
    
    required public init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }
    
    deinit {
        stopScanning()
    }
    
    // MARK: Scanning
    public func startScanning(_ isFrontCam: Bool) {
        self.isFrontCam = isFrontCam
        if captureSession.inputs.isEmpty {
            self.configureSession()
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.captureSession.startRunning()
        }
    }
    
    public func stopScanning() {
        if captureSession.isRunning {
            captureSession.stopRunning()
        }
    }
    
    public func takePhoto(shouldCrop: Bool) {
        self.shouldCrop = shouldCrop
        let settings = AVCapturePhotoSettings()
        photoOutput.capturePhoto(with: settings, delegate: self)
    }
    
    // MARK: Init methods
    fileprivate func initialize() {
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor.black.cgColor
        
        videoPreviewLayer.session = captureSession
        videoPreviewLayer.videoGravity = .resizeAspect
        self.layer?.addSublayer(videoPreviewLayer)
    }
    
    override public func layout() {
        super.layout()
        videoPreviewLayer.frame = self.bounds
    }
    
    fileprivate func configureSession() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .hd1280x720 // macOS webcams are often 720p
        
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified) else {
            delegate?.onError("Camera not accessible")
            captureSession.commitConfiguration()
            return
        }
        
        guard let deviceInput = try? AVCaptureDeviceInput(device: camera) else {
            delegate?.onError("Capture input could not be initialized")
            captureSession.commitConfiguration()
            return
        }
        
        if captureSession.canAddInput(deviceInput) {
            captureSession.addInput(deviceInput)
        }
        
        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "video_frames_queue", qos: .userInteractive))
            videoOutput.alwaysDiscardsLateVideoFrames = true
        }
        
        if captureSession.canAddOutput(photoOutput) {
            captureSession.addOutput(photoOutput)
        }
        
        captureSession.commitConfiguration()
    }
    
    fileprivate func processFrame(_ imageBuffer: CVImageBuffer) {
        let request = VNRecognizeTextRequest { [weak self] (request, error) in
            guard let observations = request.results as? [VNRecognizedTextObservation], error == nil else {
                return
            }
            
            // Collect all recognized text
            let recognizedStrings = observations.compactMap { observation in
                observation.topCandidates(1).first?.string
            }
            
            let fullText = recognizedStrings.joined(separator: "\n")
            
            // Debug logging
            if !recognizedStrings.isEmpty {
                print("[MRZ Scanner] Recognized strings count: \(recognizedStrings.count)")
                for (index, str) in recognizedStrings.enumerated() {
                    print("  [\(index)] \(str)")
                }
            }
            
            // Simple heuristic: if we see two or three lines that look like MRZ, report it.
            // The Dart side handles the strict parsing.
            if fullText.contains("<<") || (recognizedStrings.count >= 2 && recognizedStrings.last?.contains("<") == true) {
                DispatchQueue.main.async {
                    self?.delegate?.onParse(fullText)
                }
            }
        }
        
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        // Focus on the bottom half where MRZ is usually located
        request.regionOfInterest = CGRect(x: 0, y: 0, width: 1, height: 0.5)
        
        let requestHandler = VNImageRequestHandler(cvPixelBuffer: imageBuffer, options: [:])
        try? requestHandler.perform([request])
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
extension MRZScannerView: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        processFrame(imageBuffer)
    }
}

// MARK: - AVCapturePhotoCaptureDelegate
extension MRZScannerView: AVCapturePhotoCaptureDelegate {
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            delegate?.onError(error.localizedDescription)
            return
        }
        
        guard let data = photo.fileDataRepresentation() else {
            delegate?.onError("Failed to get photo data")
            return
        }
        
        // For macOS, we'll just return the full photo. Cropping is complex with coordinate 
        // mismatches and we have a manual crop screen anyway in the app.
        delegate?.onPhoto(data)
    }
}
