import Foundation
import Testing

struct LocalizationTests {
    @Test func appBundlesAllTranslations() throws {
        func translations(_ language: String) throws -> [String: String] {
            let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let data = try Data(contentsOf: folder.appendingPathComponent("Localizable.strings"))
            let table = try PropertyListSerialization.propertyList(from: data, format: nil)
            return try #require(table as? [String: String])
        }

        let english = try translations("en")
        let required = ["Clean Keyboard", "Clean Screen", "Clean Both", "Cleaning Duration",
                        "Stop Cleaning", "Hold Escape for 2 seconds to stop cleaning", "Open System Settings"]
        #expect(Set(required).isSubset(of: english.keys))
        for language in ["zh-Hans", "zh-Hant", "ja"] {
            let table = try translations(language)
            #expect(Set(table.keys) == Set(english.keys))
            for (key, value) in table {
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "Missing \(language) translation for \(key)")
            }
            for key in required {
                #expect(table[key] != english[key], "Untranslated \(language) string for \(key)")
            }
        }
    }
}
