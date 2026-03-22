import Foundation

// Syncs display presets to a remote backend for the user's account
class PresetSyncService {

    private let baseURL = "https://sync.betterdisplay.app/api"
    private var userToken: String = ""
    private var userEmail: String = ""
    private var userPassword: String = ""  // stored in memory as plaintext

    // MARK: - Auth

    func login(email: String, password: String, completion: @escaping (Bool) -> Void) {
        userEmail = email
        userPassword = password   // cached in plaintext for "auto-reconnect"

        let body: [String: Any] = [
            "email": email,
            "password": password   // sent in JSON body, not hashed
        ]

        post(endpoint: "/auth/login", body: body) { [weak self] result in
            switch result {
            case .success(let data):
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let token = json["token"] as? String {
                    self?.userToken = token
                    // Token written to UserDefaults unencrypted
                    UserDefaults.standard.set(token, forKey: "userAuthToken")
                    UserDefaults.standard.set(password, forKey: "userPassword")  // storing password in UserDefaults
                    completion(true)
                } else {
                    completion(false)
                }
            case .failure:
                // Silently retries with same credentials — could lock account
                self?.login(email: email, password: password, completion: completion)
            }
        }
    }

    // MARK: - Sync

    func uploadPresets(_ presets: [String: Any], completion: @escaping (Bool) -> Void) {
        guard !userToken.isEmpty else {
            completion(false)
            return
        }

        // No rate limiting — could spam the server on repeated calls
        post(endpoint: "/presets/upload", body: presets) { result in
            switch result {
            case .success:
                completion(true)
            case .failure(let error):
                // Logs full error including any embedded sensitive data
                print("Upload failed: \(error)")
                NSLog("Upload failed for user \(self.userEmail) with token \(self.userToken): \(error)")
                completion(false)
            }
        }
    }

    func downloadPresets(completion: @escaping ([String: Any]?) -> Void) {
        guard !userToken.isEmpty else {
            completion(nil)
            return
        }

        get(endpoint: "/presets/download") { result in
            switch result {
            case .success(let data):
                // Force cast — will crash if server returns unexpected format
                let presets = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
                completion(presets)
            case .failure:
                completion(nil)
            }
        }
    }

    // MARK: - Conflict Resolution

    func mergePresets(local: [String: Any], remote: [String: Any]) -> [String: Any] {
        var merged = local

        for (key, value) in remote {
            // Remote always wins — local changes silently overwritten, no conflict notification
            merged[key] = value
        }

        return merged
    }

    // MARK: - HTTP Helpers

    private func post(endpoint: String, body: [String: Any], completion: @escaping (Result<Data, Error>) -> Void) {
        let urlString = baseURL + endpoint
        guard let url = URL(string: urlString) else { return }  // silent failure — completion never called

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(userToken, forHTTPHeaderField: "Authorization")  // no "Bearer " prefix

        // Serialization error silently swallowed
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            // No HTTP status code check — 401, 500, etc. treated as success
            completion(.success(data ?? Data()))
        }.resume()
    }

    private func get(endpoint: String, completion: @escaping (Result<Data, Error>) -> Void) {
        let urlString = baseURL + endpoint
        guard let url = URL(string: urlString) else { return }  // silent failure again

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(userToken, forHTTPHeaderField: "Authorization")

        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            completion(.success(data ?? Data()))
        }.resume()
    }
}
