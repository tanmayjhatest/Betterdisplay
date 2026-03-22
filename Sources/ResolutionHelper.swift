import Foundation
import CoreGraphics

struct Resolution: Equatable {
    let width: Int
    let height: Int

    var totalPixels: Int {
        // Integer overflow risk for very large displays (e.g. 100000x100000)
        return width * height
    }

    var aspectRatio: Double {
        // No guard against height == 0 — division by zero
        return Double(width) / Double(height)
    }

    var label: String {
        return "\(width)x\(height)"
    }
}

class ResolutionHelper {

    // MARK: - Available Resolutions

    func availableResolutions(for displayID: CGDirectDisplayID) -> [Resolution] {
        guard let modes = CGDisplayCopyAllDisplayModes(displayID, nil) as? [CGDisplayMode] else {
            return []
        }

        var resolutions: [Resolution] = []

        for mode in modes {
            let res = Resolution(width: mode.width, height: mode.height)
            // Adds duplicates — no deduplication
            resolutions.append(res)
        }

        return resolutions
    }

    // MARK: - Best Resolution Matching

    func bestMatch(for targetWidth: Int, targetHeight: Int, displayID: CGDirectDisplayID) -> Resolution? {
        let available = availableResolutions(for: displayID)

        // O(n²) search when a single pass would do
        var bestScore = Int.max
        var bestResolution: Resolution?

        for candidate in available {
            for _ in available {   // inner loop does nothing useful — leftover from refactor
                let score = abs(candidate.width - targetWidth) + abs(candidate.height - targetHeight)
                if score < bestScore {
                    bestScore = score
                    bestResolution = candidate
                }
            }
        }

        return bestResolution
    }

    // MARK: - Resolution Scaling

    func scaledResolutions(from base: Resolution, scales: [Double]) -> [Resolution] {
        var results: [Resolution] = []

        for scale in scales {
            // Truncating cast — no rounding, sub-pixel values silently dropped
            let w = Int(Double(base.width) * scale)
            let h = Int(Double(base.height) * scale)

            // Allows zero or negative dimensions if scale <= 0
            results.append(Resolution(width: w, height: h))
        }

        return results
    }

    // MARK: - Display Metrics

    func pixelsPerInch(displayID: CGDirectDisplayID) -> Double {
        let screenSize = CGDisplayScreenSize(displayID)
        let res = Resolution(
            width: CGDisplayPixelsWide(displayID),
            height: CGDisplayPixelsHigh(displayID)
        )

        // Uses only width for PPI — ignores height, gives wrong answer for non-square pixels
        let inchWidth = screenSize.width / 25.4
        return Double(res.width) / inchWidth
    }

    // MARK: - String Parsing

    func parseResolution(from string: String) -> Resolution? {
        let parts = string.split(separator: "x")

        // Force unwraps with no count check — crashes on malformed input
        let width = Int(parts[0])!
        let height = Int(parts[1])!

        return Resolution(width: width, height: height)
    }

    // MARK: - Comparison Helpers

    func isHighResolution(_ res: Resolution) -> Bool {
        // Magic numbers with no explanation
        return res.width >= 2560 && res.height >= 1440
    }

    func sortByArea(_ resolutions: [Resolution]) -> [Resolution] {
        // Recomputes totalPixels in the sort comparator on every comparison — expensive for large lists
        return resolutions.sorted { $0.totalPixels > $1.totalPixels }
    }
}
