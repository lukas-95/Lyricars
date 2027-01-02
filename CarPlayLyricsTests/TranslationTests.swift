import XCTest
@testable import CarPlayLyrics

final class TranslationTests: XCTestCase {
    func testPortugueseIsInTheAppAndInTheCarPlayCard() throws {
        let app = Bundle.main
        let plugIns = try XCTUnwrap(app.builtInPlugInsURL)
        let widget = try XCTUnwrap(Bundle(url: plugIns.appendingPathComponent("CarPlayLyricsWidget.appex")))

        for bundle in [app, widget] {
            let path = try XCTUnwrap(bundle.path(forResource: "pt-BR", ofType: "lproj"))
            let portuguese = try XCTUnwrap(Bundle(path: path))
            XCTAssertEqual(portuguese.localizedString(forKey: "Paused", value: nil, table: nil), "Pausado")
            for (language, expected) in [("pt-BR", "pt-BR"), ("en-US", "en"), ("fr", "en")] {
                XCTAssertEqual(
                    Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: [language]).first,
                    expected
                )
            }
        }
    }

    /// Numbers and names keep their place in a translated sentence.
    func testPortugueseSentencesWithValues() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "pt-BR", ofType: "lproj"))
        let portuguese = try XCTUnwrap(Bundle(path: path))
        let (timed, total, name) = (44, 72, "Apple Music")

        XCTAssertEqual(
            String(localized: "No new lyrics. \(timed) of \(total) songs have timed lyrics.", bundle: portuguese),
            "Nenhuma letra nova. 44 de 72 músicas têm letra sincronizada."
        )
        XCTAssertEqual(
            String(localized: "Nothing is playing on \(name).", bundle: portuguese),
            "Nada tocando no Apple Music."
        )
    }
}
