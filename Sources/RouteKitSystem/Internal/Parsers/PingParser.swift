import Foundation
import RouteKitDomain

public enum PingParser {
    public static func parse(_ stdout: String, exitCode: Int32) -> ParseOutcome<ConnectivityProbe> {
        let text = stdout
        var sent = 0
        var received = 0
        var avg: Double?

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if line.contains("packets transmitted") {
                // 3 packets transmitted, 3 packets received, 0.0% packet loss
                let parts = line.split(separator: ",")
                if let first = parts.first {
                    sent = Int(first.split(separator: " ").first ?? "0") ?? 0
                }
                if parts.count >= 2 {
                    received =
                        Int(parts[1].trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "0") ?? 0
                }
            }
            if line.contains("round-trip") || line.contains("round-trip min/avg/max") {
                // round-trip min/avg/max/stddev = 0.036/0.042/0.049/0.005 ms
                if let eq = line.split(separator: "=").last {
                    let nums = eq.split(separator: "/")
                    if nums.count >= 2 {
                        avg = Double(nums[1].trimmingCharacters(in: .whitespaces))
                    }
                }
            }
        }

        if sent == 0 && exitCode != 0 && !text.contains("packets transmitted") {
            if text.contains("cannot resolve") {
                return .parseFailure(.parsePingFailed(snippet: String(text.prefix(400))))
            }
        }

        if received == 0 {
            return .success(
                ConnectivityProbe(
                    state: .noResponse,
                    sent: sent == 0 ? 3 : sent,
                    received: 0,
                    avgLatencyMs: nil,
                    summary: "无 ICMP 响应"
                )
            )
        }

        let avgText = avg.map { String(format: "%.1f", $0) } ?? "-"
        return .success(
            ConnectivityProbe(
                state: .completed,
                sent: sent,
                received: received,
                avgLatencyMs: avg,
                summary: "可达（\(received)/\(sent)，平均 \(avgText) ms）"
            )
        )
    }
}
