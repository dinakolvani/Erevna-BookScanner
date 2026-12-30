import SwiftUI
import VisionKit
import AVFoundation

struct ISBNScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onScan: (String) -> Void
    @State private var authorized = false
    @State private var checkedPermission = false
    @State private var scannerError: String?
    var body: some View {
        NavigationStack {
            Group {
                if authorized && DataScannerViewController.isSupported && DataScannerViewController.isAvailable && scannerError == nil {
                    ZStack(alignment: .bottom) {
                        BarcodeScanner(onScan: onScan, onError: { scannerError = $0 })
                        VStack(spacing: 8) {
                            Label("Find the book’s barcode", systemImage: "barcode.viewfinder").font(.headline)
                            Text("Look for the 978 or 979 ISBN barcode, usually on the back cover.").font(.subheadline).multilineTextAlignment(.center)
                        }.padding(22).frame(maxWidth: .infinity).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20)).padding(20)
                    }
                } else if !checkedPermission { ProgressView("Preparing camera…") }
                else {
                    ContentUnavailableView {
                        Label("Camera scanning unavailable", systemImage: "camera")
                    } description: {
                        Text(scannerError ?? "Scanning needs camera permission and a compatible iPhone. You can also enter a title or ISBN in Discover.")
                    } actions: {
                        if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                            Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                        }
                        Button("Use Title, Author or ISBN instead") { dismiss() }
                    }
                }
            }.navigationTitle("Scan a book").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
                .task {
                    if DataScannerViewController.isSupported {
                        authorized = await AVCaptureDevice.requestAccess(for: .video)
                    }
                    checkedPermission = true
                }
        }.tint(Palette.green)
    }
}

struct BarcodeScanner: UIViewControllerRepresentable {
    var onScan: (String) -> Void
    var onError: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan, onError: onError) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13])], qualityLevel: .balanced, recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true, isGuidanceEnabled: true, isHighlightingEnabled: true)
        controller.delegate = context.coordinator
        do { try controller.startScanning() }
        catch { Task { @MainActor in onError("The camera couldn’t start. Close the scanner and try again, or search mannualy.") } }
        return controller
    }
    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) { uiViewController.stopScanning() }
    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (String) -> Void
        var onError: (String) -> Void
        var completed = false
        init(onScan: @escaping (String) -> Void, onError: @escaping (String) -> Void) { self.onScan = onScan; self.onError = onError }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { process(addedItems, scanner: dataScanner) }
        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) { process(updatedItems, scanner: dataScanner) }
        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            onError("Camera scanning became unavailable. Please search by title or try again.")
        }
        private func process(_ items: [RecognizedItem], scanner: DataScannerViewController) {
            guard !completed else { return }
            for item in items {
                if case let .barcode(barcode) = item, let value = barcode.payloadStringValue,
                   value.count == 13, value.hasPrefix("978") || value.hasPrefix("979") {
                    completed = true; scanner.stopScanning(); onScan(value); return
                }
            }
        }
    }
}
