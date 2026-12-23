import Foundation

public enum ShellEscaping {
    public static func posixSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScriptString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    public static func containsForbiddenControl(_ value: String) -> Bool {
        value.contains("\0") || value.contains("\n") || value.contains("\r")
    }
}
