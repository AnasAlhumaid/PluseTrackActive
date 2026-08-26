//
//  LocalizationAndVersionTests.swift
//  PulseTrackTests
//

import Foundation
import Testing
@testable import PulseTrack

struct LocalizationParityTests {
    @Test func appEnglishAndArabicKeysMatch() throws {
        let root = projectRoot()
        let en = try stringKeys(in: root.appendingPathComponent("PulseTrack/en.lproj/Localizable.strings"))
        let ar = try stringKeys(in: root.appendingPathComponent("PulseTrack/ar.lproj/Localizable.strings"))
        #expect(en.duplicates.isEmpty)
        #expect(ar.duplicates.isEmpty)
        #expect(en.unique == ar.unique)
    }

    @Test func widgetEnglishAndArabicKeysMatch() throws {
        let root = projectRoot()
        let en = try stringKeys(in: root.appendingPathComponent("ActivityWidgetExtension/en.lproj/Localizable.strings"))
        let ar = try stringKeys(in: root.appendingPathComponent("ActivityWidgetExtension/ar.lproj/Localizable.strings"))
        #expect(en.unique == ar.unique)
        #expect(en.duplicates.isEmpty)
        #expect(ar.duplicates.isEmpty)
    }

    @Test func displayNameRemainsPulseTrack() throws {
        let root = projectRoot()
        let en = try String(contentsOf: root.appendingPathComponent("PulseTrack/en.lproj/InfoPlist.strings"), encoding: .utf8)
        let ar = try String(contentsOf: root.appendingPathComponent("PulseTrack/ar.lproj/InfoPlist.strings"), encoding: .utf8)
        #expect(en.contains("\"CFBundleDisplayName\" = \"PulseTrack\";"))
        #expect(ar.contains("\"CFBundleDisplayName\" = \"PulseTrack\";"))
    }
}

struct ProjectVersionConsistencyTests {
    @Test func xcconfigIsSingleVersionSource() throws {
        let root = projectRoot()
        let xcconfig = try String(contentsOf: root.appendingPathComponent("Config/Version.xcconfig"), encoding: .utf8)
        #expect(xcconfig.contains("MARKETING_VERSION = 1.2"))
        #expect(xcconfig.contains("CURRENT_PROJECT_VERSION = 4"))

        let pbxproj = try String(contentsOf: root.appendingPathComponent("PulseTrack.xcodeproj/project.pbxproj"), encoding: .utf8)
        #expect(pbxproj.contains("Config/Version.xcconfig"))
        #expect(!pbxproj.contains("CURRENT_PROJECT_VERSION = 2"))
        #expect(!pbxproj.contains("CURRENT_PROJECT_VERSION = 3"))
        #expect(!pbxproj.contains("MARKETING_VERSION = 1.1"))
        let marketing = matches("MARKETING_VERSION = ([^;]+);", in: pbxproj)
        let builds = matches("CURRENT_PROJECT_VERSION = ([^;]+);", in: pbxproj)
        #expect(marketing.isEmpty, "Version must come only from Config/Version.xcconfig")
        #expect(builds.isEmpty, "Build number must come only from Config/Version.xcconfig")
    }

    @Test func appBundleMatchesXcconfigWhenHosted() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        #expect(version == "1.2")
        #expect(build == "4")
    }
}

private struct ParsedStrings {
    var unique: Set<String>
    var duplicates: [String]
}

private func stringKeys(in url: URL) throws -> ParsedStrings {
    let text = try String(contentsOf: url, encoding: .utf8)
    let regex = try NSRegularExpression(pattern: "^\"([^\"]+)\"\\s*=", options: [.anchorsMatchLines])
    let range = NSRange(text.startIndex..., in: text)
    var ordered: [String] = []
    regex.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
        guard let match, let keyRange = Range(match.range(at: 1), in: text) else { return }
        ordered.append(String(text[keyRange]))
    }
    let unique = Set(ordered)
    let duplicates = Dictionary(grouping: ordered, by: { $0 }).filter { $0.value.count > 1 }.map(\.key).sorted()
    return ParsedStrings(unique: unique, duplicates: duplicates)
}

private func projectRoot() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

private func matches(_ pattern: String, in text: String) -> [String] {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: range).compactMap { match in
        guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[r]).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
    }
}
