import AppKit
import CoreImage
import PDFKit

/// Colour treatments for comfortable reading.
enum ReadingAppearance: Int, CaseIterable {
    case normal, night, sepia

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .night: return "Night"
        case .sepia: return "Sepia"
        }
    }

    func apply(to view: PDFView) {
        view.wantsLayer = true
        view.layerUsesCoreImageFilters = true
        view.contentFilters = filters
        // Night inverts everything, so a light backdrop renders as dark.
        view.backgroundColor = self == .night ? NSColor(white: 0.85, alpha: 1) : Theme.canvas
    }

    private var filters: [CIFilter] {
        switch self {
        case .normal:
            return []
        case .night:
            // Invert luminance, then rotate hue back so colours keep their identity.
            let invert = CIFilter(name: "CIColorInvert")
            let hue = CIFilter(name: "CIHueAdjust")
            hue?.setValue(Double.pi, forKey: kCIInputAngleKey)
            return [invert, hue].compactMap { $0 }
        case .sepia:
            let sepia = CIFilter(name: "CISepiaTone")
            sepia?.setValue(0.35, forKey: kCIInputIntensityKey)
            return [sepia].compactMap { $0 }
        }
    }
}
