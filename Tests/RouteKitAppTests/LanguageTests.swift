import RouteKitDomain
import Testing

@testable import RouteKitApp

@Suite(.serialized)
struct LanguageTests {
    @Test func defaultLanguageIsEnglish() {
        Strings.language = .english
        #expect(Strings.sidebarSettings == "Settings")
        #expect(Strings.languageTitle == "Language")
        #expect(Strings.statusLabel(.active) == "Active")
    }

    @Test func switchingToChineseUpdatesCopy() {
        Strings.language = .chinese
        #expect(Strings.sidebarSettings == "设置")
        #expect(Strings.languageTitle == "语言")
        #expect(Strings.statusLabel(.active) == "已生效")
        #expect(Strings.applyChanges == "应用变更")
        Strings.language = .english
        #expect(Strings.sidebarSettings == "Settings")
        #expect(Strings.applyChanges == "Apply Changes")
    }

    @Test func errorAndValidationCopyFollowLanguage() {
        Strings.language = .english
        #expect(Strings.errorMessage(.defaultRouteForbidden) == "Writing the default route is forbidden")
        Strings.language = .chinese
        #expect(Strings.errorMessage(.defaultRouteForbidden) == "禁止写入默认路由")
        Strings.language = .english
    }
}
