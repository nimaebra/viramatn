import Foundation

/// How macOS names the permission to read and replace text, and how to give it.
/// macOS 27 renamed the page, and 27.3 added access to chosen apps only.
public enum MacPermission {
    static func pageName(major: Int, minor: Int) -> String {
        if major > 27 || (major == 27 && minor >= 3) { return "System & App Protection Override" }
        return major == 27 ? "Device Control and Data Access" : "Accessibility"
    }

    private static var version: OperatingSystemVersion { ProcessInfo.processInfo.operatingSystemVersion }
    public static var pageName: String { pageName(major: version.majorVersion, minor: version.minorVersion) }

    public static func title(_ lang: AppLanguage) -> String {
        lang == .persian ? "مجوز خواندن و جایگزینی متن" : "Permission to read and replace text"
    }

    public static func steps(_ lang: AppLanguage) -> String {
        steps(lang, major: version.majorVersion, minor: version.minorVersion)
    }

    static func steps(_ lang: AppLanguage, major: Int, minor: Int) -> String {
        let page = pageName(major: major, minor: minor)
        guard major > 27 || (major == 27 && minor >= 3) else {
            return lang == .persian
                ? "در بخش \u{2066}\(page)\u{2069} تنظیمات مک، ViraMatn را روشن کنید."
                : "Turn on ViraMatn under \(page) in System Settings."
        }
        return lang == .persian
            ? "در بخش \u{2066}\(page)\u{2069} روی \u{2066}+\u{2069} بزنید و ViraMatn را انتخاب کنید. بعد \u{2066}Choose Apps\u{2069} را بزنید و برنامه‌هایی را که در آن‌ها می‌نویسید اضافه کنید. هر کدام را روی \u{2066}Always\u{2069} بگذارید."
            : "Under \(page), click + and pick ViraMatn. Then click Choose Apps and add the apps you write in. Set each one to Always."
    }
}
