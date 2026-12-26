import Foundation

// Japanese source strings double as the fallback for unbundled SwiftPM builds.
func localized(_ key: String, _ value: String? = nil, bundle: Bundle = .main) -> String {
    let text = bundle.localizedString(forKey: key, value: key, table: nil)
    guard let value else { return text }
    return text.replacingOccurrences(of: "%@", with: value)
}
