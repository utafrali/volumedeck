import XCTest
@testable import VolumeDeckCore

final class LocalizationTests: XCTestCase {
    func test_everyKeyNonEmptyInEveryLanguage() {
        for language in AppLanguage.allCases {
            for key in L10nKey.allCases {
                XCTAssertFalse(Strings(language).text(key).isEmpty, "\(language) \(key)")
            }
        }
    }

    func test_formatKeysContainPlaceholder() {
        for language in AppLanguage.allCases {
            for key in [L10nKey.secondsAgo, .minutesAgo, .percent] {
                XCTAssertTrue(Strings(language).text(key).contains("%d"), "\(language) \(key)")
            }
        }
    }

    func test_nativeNames() {
        XCTAssertEqual(AppLanguage.allCases.map(\.nativeName),
                       ["English", "Türkçe", "简体中文", "Español", "हिन्दी", "العربية", "Français"])
    }

    func test_onlyArabicIsRightToLeft() {
        for language in AppLanguage.allCases {
            XCTAssertEqual(language.isRightToLeft, language == .arabic)
        }
    }

    func test_resolveStoredWins() {
        XCTAssertEqual(AppLanguage.resolve(stored: "tr", preferred: ["en-US"]), .turkish)
    }

    func test_resolveInvalidStoredFallsToPreferred() {
        XCTAssertEqual(AppLanguage.resolve(stored: "xx", preferred: ["fr-FR"]), .french)
    }

    func test_resolvePreferredOrder() {
        XCTAssertEqual(AppLanguage.resolve(stored: nil, preferred: ["de-DE", "es-ES", "tr-TR"]), .spanish)
    }

    func test_resolveChineseVariants() {
        for tag in ["zh-Hans-CN", "zh-CN", "zh-Hant-TW"] {
            XCTAssertEqual(AppLanguage.resolve(stored: nil, preferred: [tag]), .chineseSimplified, tag)
        }
    }

    func test_resolveFallbackEnglish() {
        XCTAssertEqual(AppLanguage.resolve(stored: nil, preferred: ["de-DE"]), .english)
        XCTAssertEqual(AppLanguage.resolve(stored: nil, preferred: []), .english)
    }

    func test_timeAgoTurkish() {
        let now = Date(timeIntervalSince1970: 10_000)
        let strings = Strings(.turkish)
        func text(_ seconds: Double) -> String { strings.timeAgo(from: now.addingTimeInterval(-seconds), now: now) }
        XCTAssertEqual(text(12), "12 sn önce")
        XCTAssertEqual(text(59), "59 sn önce")
        XCTAssertEqual(text(60), "1 dk önce")
        XCTAssertEqual(text(185), "3 dk önce")
        XCTAssertEqual(text(-5), "0 sn önce")
    }

    func test_timeAgoEnglish() {
        let now = Date(timeIntervalSince1970: 10_000)
        let strings = Strings(.english)
        XCTAssertEqual(strings.timeAgo(from: now.addingTimeInterval(-12), now: now), "12s ago")
        XCTAssertEqual(strings.timeAgo(from: now.addingTimeInterval(-185), now: now), "3 min ago")
    }

    func test_percent() {
        XCTAssertEqual(Strings(.turkish).percent(0.8), "%80")
        XCTAssertEqual(Strings(.english).percent(0.8), "80%")
        XCTAssertEqual(Strings(.french).percent(0.8), "80\u{00A0}%")
        XCTAssertEqual(Strings(.english).percent(0.004), "0%")
        XCTAssertEqual(Strings(.english).percent(1), "100%")
    }

    func test_sampleTranslations() {
        XCTAssertEqual(Strings(.spanish).text(.muteAll), "Silenciar todo")
        XCTAssertEqual(Strings(.arabic).text(.quit), "إنهاء")
        XCTAssertEqual(Strings(.hindi).text(.language), "भाषा")
        XCTAssertEqual(Strings(.chineseSimplified).text(.title), "声音")
    }
}
