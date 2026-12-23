import Foundation
import RouteKitDomain

public enum RouteLookupParser {
    public static func parse(_ stdout: String, exitCode: Int32 = 0) -> ParseOutcome<RouteLookupRaw> {
        let text = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.localizedCaseInsensitiveContains("not in table") {
            return .success(
                RouteLookupRaw(destination: "", interfaceName: "", flags: [], unreachable: true)
            )
        }
        if exitCode != 0 && text.isEmpty {
            return .parseFailure(.parseRouteLookupFailed(snippet: clip(stdout)))
        }

        var destination = ""
        var mask: String?
        var gateway: String?
        var interfaceName = ""
        var flags: [String] = []

        for rawLine in stdout.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let value = value(after: "destination:", in: line) {
                destination = value
            } else if let value = value(after: "mask:", in: line) {
                mask = value
            } else if let value = value(after: "gateway:", in: line) {
                gateway = value
            } else if let value = value(after: "interface:", in: line) {
                interfaceName = value
            } else if let value = value(after: "flags:", in: line) {
                let inner = value.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
                flags = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            }
        }

        if destination.isEmpty || interfaceName.isEmpty {
            return .parseFailure(.parseRouteLookupFailed(snippet: clip(stdout)))
        }
        return .success(
            RouteLookupRaw(
                destination: destination,
                mask: mask,
                gateway: gateway,
                interfaceName: interfaceName,
                flags: flags,
                unreachable: false
            )
        )
    }

    private static func value(after prefix: String, in line: String) -> String? {
        guard line.lowercased().hasPrefix(prefix) else { return nil }
        return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
    }

    private static func clip(_ text: String) -> String { String(text.prefix(400)) }
}
