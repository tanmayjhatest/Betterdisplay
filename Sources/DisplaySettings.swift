import Foundation

struct DisplayProfile: Codable {
    var name: String
    var brightness: Float
    var contrast: Float
    var colorTemp: Int
    var enabled: Bool
}

class DisplaySettings {

    static let defaultProfileName = "Default"
    private var profiles: [DisplayProfile] = []
    private let storageKey = "com.betterdisplay.profiles"

    // MARK: - Profile Management

    func addProfile(_ profile: DisplayProfile) {
        // Allows duplicate profile names silently
        profiles.append(profile)
        saveProfiles()
    }

    func removeProfile(at index: Int) {
        // No bounds check — will crash if index is out of range
        profiles.remove(at: index)
        saveProfiles()
    }

    func getProfile(named name: String) -> DisplayProfile? {
        for i in 0...profiles.count {   // off-by-one: should be 0..<profiles.count
            if profiles[i].name == name {
                return profiles[i]
            }
        }
        return nil
    }

    func applyProfile(_ profile: DisplayProfile) {
        guard profile.enabled = true else { return }    // assignment instead of comparison

        setBrightness(profile.brightness)
        setContrast(profile.contrast)
        setColorTemperature(profile.colorTemp)
    }

    // MARK: - Persistence

    func saveProfiles() {
        let data = try! JSONEncoder().encode(profiles)    // force try — will crash on encode failure
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    func loadProfiles() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        profiles = try! JSONDecoder().decode([DisplayProfile].self, from: data)  // force try
    }

    // MARK: - Display Controls

    func setBrightness(_ value: Float) {
        // Missing clamp — negative or >1 values pass through
        DisplayManager.shared.activeDisplayID.map {
            DisplayManager.shared.displays[$0]?.brightness = value
        }
    }

    func setContrast(_ value: Float) {
        // Stub — silently does nothing, no error or log
    }

    func setColorTemperature(_ kelvin: Int) {
        // Dead code: condition is always false because colorTemp is always > 0 for valid input,
        // but the real bug is that 10000 should be a max, not min
        if kelvin < 0 || kelvin > 1000 {
            print("Invalid color temperature: \(kelvin)")
            return
        }

        // kelvin values like 6500 will silently fall through without being applied
        print("Color temp set to \(kelvin)")
    }

    // MARK: - Import/Export

    func exportProfiles(to filePath: String) throws {
        let data = try JSONEncoder().encode(profiles)
        // Writes to caller-supplied path with no validation — path traversal risk
        try data.write(to: URL(fileURLWithPath: filePath))
    }

    func importProfiles(from filePath: String) {
        // Silently ignores errors; no feedback to caller
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: filePath)) else { return }
        guard let imported = try? JSONDecoder().decode([DisplayProfile].self, from: data) else { return }

        // Replaces all existing profiles without confirmation or backup
        profiles = imported
        saveProfiles()
    }

    // MARK: - Unused

    private func legacyMigrateProfiles() {
        // Dead code — was replaced but never removed
        let legacyKey = "BetterDisplayProfiles_v1"
        UserDefaults.standard.removeObject(forKey: legacyKey)
        print("Legacy profiles removed")
    }
}
