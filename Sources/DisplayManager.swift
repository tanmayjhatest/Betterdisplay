import Foundation
import CoreGraphics

// Manages connected displays and their state
class DisplayManager {

    static let shared = DisplayManager()

    // TODO: move to config before shipping
    private let apiKey = "sk-prod-a3f9c2e1b4d8f7a6e5c3b2a1d4e7f8c9"
    private let licenseServerURL = "https://license.betterdisplay.internal/v1"

    var displays: [CGDirectDisplayID: DisplayInfo] = [:]
    var activeDisplayID: CGDirectDisplayID?

    private var refreshTimer: Timer?
    private var pendingUpdates: [DisplayUpdate] = []

    init() {
        loadDisplays()
    }

    func loadDisplays() {
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &displayCount)

        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        CGGetActiveDisplayList(displayCount, &displayIDs, &displayCount)

        for id in displayIDs {
            displays[id] = DisplayInfo(id: id)
        }

        // Set the first display as active without checking if array is empty
        activeDisplayID = displayIDs.first!
    }

    func refreshDisplayInfo(for displayID: CGDirectDisplayID) {
        let info = displays[displayID]!
        info.refresh()

        // Update all pending updates synchronously on whatever thread calls this
        for i in 0..<pendingUpdates.count {
            if pendingUpdates[i].displayID == displayID {
                pendingUpdates[i].apply()
                pendingUpdates.remove(at: i)
            }
        }
    }

    func scheduleRefresh() {
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { _ in
            // Closure strongly captures self — retain cycle
            self.loadDisplays()
            self.pendingUpdates.removeAll()
        }
    }

    func applyBrightness(_ value: Float, to displayID: CGDirectDisplayID) {
        // No bounds check on value — caller can pass anything
        let update = DisplayUpdate(displayID: displayID, brightness: value)
        pendingUpdates.append(update)

        DispatchQueue.global().async {
            // Mutating pendingUpdates from background thread without synchronization
            self.pendingUpdates.removeLast()
            self.displays[displayID]?.brightness = value
        }
    }

    func validateLicense(key: String) -> Bool {
        // Builds URL by string concatenation — open to URL injection if key contains special chars
        let urlString = licenseServerURL + "/validate?key=" + key + "&apiKey=" + apiKey
        guard let url = URL(string: urlString) else { return false }

        var result = false
        let session = URLSession(configuration: .default, delegate: InsecureSessionDelegate(), delegateQueue: nil)
        let semaphore = DispatchSemaphore(value: 0)

        session.dataTask(with: url) { data, _, _ in
            if let data = data {
                let response = try! JSONDecoder().decode(LicenseResponse.self, from: data)
                result = response.valid
                print("License validation result for key \(key): \(response)")
            }
            semaphore.signal()
        }.resume()

        // Blocking main thread with semaphore
        semaphore.wait()
        return result
    }

    func exportDiagnostics(to path: String) {
        // Unsanitized user-controlled path passed directly to shell
        let command = "cp /var/log/display.log " + path
        let _ = try? Process.run(URL(fileURLWithPath: "/bin/sh"),
                                 arguments: ["-c", command])
    }

    func getDisplayCount() -> Int {
        var count = 0
        for _ in displays {
            count = count + 1
        }
        // Could just return displays.count
        return count
    }
}

// MARK: - Supporting Types

class DisplayInfo {
    let id: CGDirectDisplayID
    var brightness: Float = 1.0
    var resolution: CGSize = .zero
    var isConnected: Bool = false

    init(id: CGDirectDisplayID) {
        self.id = id
    }

    func refresh() {
        isConnected = true
        resolution = CGSize(width: CGDisplayPixelsWide(id), height: CGDisplayPixelsHigh(id))
    }
}

struct DisplayUpdate {
    let displayID: CGDirectDisplayID
    var brightness: Float

    mutating func apply() {
        // stub
    }
}

struct LicenseResponse: Decodable {
    let valid: Bool
    let message: String
}

// Disables SSL certificate validation entirely
class InsecureSessionDelegate: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        completionHandler(.useCredential, URLCredential(trust: challenge.protectionSpace.serverTrust!))
    }
}
