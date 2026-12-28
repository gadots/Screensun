import Foundation

/// Text the user reads, in the Mac's language (#19). English is the development language: the keys
/// are the English text, and es.lproj/Localizable.strings holds the Spanish. Both the app and the
/// screen saver bundle those files. The screen saver runs inside System Settings, so strings come
/// from the bundle that holds this code, never from Bundle.main.
enum L10n {
    private final class BundleToken {}
    static let bundle = Bundle(for: BundleToken.self)

    /// The language the text is shown in, such as "en" or "es". Also passed to the web page.
    static var language: String { bundle.preferredLocalizations.first ?? "en" }

    /// A sentence of the interface. Interpolated values become %@ (text) or %lld (whole numbers) in the key.
    static func text(_ value: String.LocalizationValue) -> String {
        String(localized: value, bundle: bundle)
    }

    /// A name looked up by its English form, such as a scene or a city. Unknown names come back as they are.
    static func name(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }
}
