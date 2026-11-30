import AppKit
@preconcurrency import AVFoundation
import SwiftUI

/// Toplantı öncesi kendine bakmak için kamera aynası.
///
/// Gizlilik: görüntü yalnızca adada gösterilir; hiçbir kare kaydedilmez ya da
/// gönderilmez. Ada kapanınca ya da sekme değişince kamera hemen durur.
final class CameraMirror: ObservableObject {
    enum Access: Equatable { case notDetermined, granted, denied, unavailable }

    @Published private(set) var access: Access = CameraMirror.currentAccess()
    @Published private(set) var isRunning = false

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "dev.denizgoksu.Beacon.camera")
    private var configured = false

    static func currentAccess() -> Access {
        guard AVCaptureDevice.default(for: .video) != nil else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    func requestAndStart() {
        guard !PreviewRenderer.isRendering else { return }
        access = Self.currentAccess()
        switch access {
        case .granted: start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video, completionHandler: offMain { [weak self] _ in
                DispatchQueue.main.async {
                    self?.access = Self.currentAccess()
                    if self?.access == .granted { self?.start() }
                }
            })
        case .denied, .unavailable: break
        }
    }

    private func start() {
        guard !isRunning else { return }
        if !configured {
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                access = .unavailable
                return
            }
            session.beginConfiguration()
            session.sessionPreset = .medium
            session.addInput(input)
            session.commitConfiguration()
            configured = true
        }
        isRunning = true
        let session = self.session
        queue.async { session.startRunning() }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        let session = self.session
        queue.async { session.stopRunning() }
    }
}

/// Kamera görüntüsü (aynalanmış).
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    var cornerRadius: CGFloat = 14

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.connection?.automaticallyAdjustsVideoMirroring = false
        layer.connection?.isVideoMirrored = true
        layer.cornerRadius = cornerRadius
        layer.masksToBounds = true
        view.layer = layer
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        nsView.layer?.cornerRadius = cornerRadius
    }
}
