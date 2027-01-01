import Testing
@testable import ViraMatnCore

@Suite("macOS permission wording")
struct MacPermissionTests {
    @Test("Names the page the way each macOS version does", arguments: [
        (14, 0, "Accessibility"), (26, 9, "Accessibility"), (27, 0, "Device Control and Data Access"),
        (27, 2, "Device Control and Data Access"), (27, 3, "System & App Protection Override"), (28, 0, "System & App Protection Override")
    ])
    func pageName(major: Int, minor: Int, expected: String) {
        #expect(MacPermission.pageName(major: major, minor: minor) == expected)
        for language in AppLanguage.allCases {
            #expect(MacPermission.steps(language, major: major, minor: minor).contains(expected))
        }
    }

    @Test("Suggests access to chosen apps only where macOS offers it")
    func chosenApps() {
        #expect(MacPermission.steps(.english, major: 27, minor: 3).contains("Choose Apps"))
        for language in AppLanguage.allCases {
            #expect(MacPermission.steps(language, major: 27, minor: 3).contains("Always"))
        }
        #expect(!MacPermission.steps(.english, major: 27, minor: 2).contains("Choose Apps"))
    }
}
