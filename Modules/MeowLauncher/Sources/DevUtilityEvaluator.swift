import CryptoKit
import Foundation

/// Evaluates zero-dependency developer quick-conversion queries directly in the launcher.
public struct DevUtilityEvaluator: Sendable {
    private let now: @Sendable () -> Date
    private let uuidGenerator: @Sendable () -> UUID
    private let timeZone: TimeZone

    public init(
        now: @escaping @Sendable () -> Date = { Date() },
        uuidGenerator: @escaping @Sendable () -> UUID = { UUID() },
        timeZone: TimeZone = .current
    ) {
        self.now = now
        self.uuidGenerator = uuidGenerator
        self.timeZone = timeZone
    }

    public func evaluate(_ rawQuery: String) -> [DevUtilityEntry] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let lowered = trimmed.lowercased()

        // 1. Exact keyword commands
        if lowered == "now" || lowered == "ts" || lowered == "timestamp" {
            return currentTimestampEntries()
        }
        if lowered == "uuid" {
            return uuidEntries()
        }

        // 2. Prefix commands with payload (case-sensitive payload)
        if let results = evaluatePrefixedCommand(trimmed) {
            return results
        }

        // 3. Auto-detected formats (no prefix required)
        if let results = evaluateAutoTimestamp(trimmed) {
            return results
        }
        if let results = evaluateAutoDateString(trimmed) {
            return results
        }
        if let results = evaluateJWT(trimmed) {
            return results
        }
        if let results = evaluateHexLiteral(trimmed) {
            return results
        }
        if let results = evaluateHexColor(trimmed) {
            return results
        }

        return []
    }

    // MARK: - Current Timestamp & UUID

    private func currentTimestampEntries() -> [DevUtilityEntry] {
        let date = now()
        let seconds = String(Int64(date.timeIntervalSince1970))
        let milliseconds = String(Int64((date.timeIntervalSince1970 * 1000).rounded()))
        let local = formatLocalDate(date, includeMilliseconds: false)

        return [
            DevUtilityEntry(
                id: "dev:now:s",
                title: seconds,
                subtitle: "Unix Timestamp (s) · \(local)",
                copyText: seconds,
                symbolName: "clock"
            ),
            DevUtilityEntry(
                id: "dev:now:ms",
                title: milliseconds,
                subtitle: "Unix Timestamp (ms)",
                copyText: milliseconds,
                symbolName: "clock.badge.checkmark"
            ),
            DevUtilityEntry(
                id: "dev:now:iso",
                title: formatISO8601UTC(date),
                subtitle: "ISO 8601 (UTC)",
                copyText: formatISO8601UTC(date),
                symbolName: "globe"
            ),
        ]
    }

    private func uuidEntries() -> [DevUtilityEntry] {
        let lower = uuidGenerator().uuidString.lowercased()
        let upper = lower.uppercased()
        return [
            DevUtilityEntry(
                id: "dev:uuid:lower",
                title: lower,
                subtitle: "UUID v4 (lowercase)",
                copyText: lower,
                symbolName: "number"
            ),
            DevUtilityEntry(
                id: "dev:uuid:upper",
                title: upper,
                subtitle: "UUID v4 (UPPERCASE)",
                copyText: upper,
                symbolName: "number"
            ),
        ]
    }

    // MARK: - Prefixed Commands

    private func evaluatePrefixedCommand(_ trimmed: String) -> [DevUtilityEntry]? {
        guard let spaceIndex = trimmed.firstIndex(where: \.isWhitespace) else {
            return nil
        }
        let command = trimmed[..<spaceIndex].lowercased()
        let payload = String(trimmed[trimmed.index(after: spaceIndex)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return nil }

        switch command {
        case "b64", "base64":
            let encoded = Data(payload.utf8).base64EncodedString()
            return [
                DevUtilityEntry(
                    id: "dev:b64:\(payload)",
                    title: encoded,
                    subtitle: "Base64 Encode",
                    copyText: encoded,
                    symbolName: "arrow.left.arrow.right"
                ),
            ]

        case "b64d", "base64d":
            guard let decoded = decodeBase64(payload) else { return nil }
            return [
                DevUtilityEntry(
                    id: "dev:b64d:\(payload)",
                    title: decoded,
                    subtitle: "Base64 Decode",
                    copyText: decoded,
                    symbolName: "arrow.left.arrow.right"
                ),
            ]

        case "url":
            guard let encoded = urlEncode(payload) else { return nil }
            return [
                DevUtilityEntry(
                    id: "dev:url:\(payload)",
                    title: encoded,
                    subtitle: "URL Encode",
                    copyText: encoded,
                    symbolName: "link"
                ),
            ]

        case "urld":
            guard let decoded = payload.removingPercentEncoding else { return nil }
            return [
                DevUtilityEntry(
                    id: "dev:urld:\(payload)",
                    title: decoded,
                    subtitle: "URL Decode",
                    copyText: decoded,
                    symbolName: "link"
                ),
            ]

        case "md5":
            let digest = Insecure.MD5.hash(data: Data(payload.utf8))
            let hex = hexString(digest)
            return [
                DevUtilityEntry(
                    id: "dev:md5:\(payload)",
                    title: hex,
                    subtitle: "MD5",
                    copyText: hex,
                    symbolName: "lock.shield"
                ),
            ]

        case "sha1":
            let digest = Insecure.SHA1.hash(data: Data(payload.utf8))
            let hex = hexString(digest)
            return [
                DevUtilityEntry(
                    id: "dev:sha1:\(payload)",
                    title: hex,
                    subtitle: "SHA-1",
                    copyText: hex,
                    symbolName: "lock.shield"
                ),
            ]

        case "sha256":
            let digest = SHA256.hash(data: Data(payload.utf8))
            let hex = hexString(digest)
            return [
                DevUtilityEntry(
                    id: "dev:sha256:\(payload)",
                    title: hex,
                    subtitle: "SHA-256",
                    copyText: hex,
                    symbolName: "lock.shield"
                ),
            ]

        case "hex":
            guard let value = Int64(payload), value >= 0 else { return nil }
            let formatted = "0x" + String(value, radix: 16, uppercase: true)
            return [
                DevUtilityEntry(
                    id: "dev:hex:\(value)",
                    title: formatted,
                    subtitle: "Decimal \(value) → Hex",
                    copyText: formatted,
                    symbolName: "number.square"
                ),
            ]

        case "bin":
            guard let value = Int64(payload), value >= 0 else { return nil }
            let formatted = "0b" + String(value, radix: 2)
            return [
                DevUtilityEntry(
                    id: "dev:bin:\(value)",
                    title: formatted,
                    subtitle: "Decimal \(value) → Binary",
                    copyText: formatted,
                    symbolName: "number.square"
                ),
            ]

        default:
            return nil
        }
    }

    // MARK: - Auto-Detected Formats

    private func evaluateAutoTimestamp(_ trimmed: String) -> [DevUtilityEntry]? {
        guard trimmed.allSatisfy(\.isASCII), trimmed.allSatisfy(\.isNumber) else {
            return nil
        }
        let count = trimmed.count
        guard count == 10 || count == 13, let raw = Int64(trimmed) else {
            return nil
        }

        let date: Date
        let unitLabel: String
        let includeMs: Bool
        if count == 10 {
            date = Date(timeIntervalSince1970: TimeInterval(raw))
            unitLabel = "s"
            includeMs = false
        } else {
            date = Date(timeIntervalSince1970: TimeInterval(raw) / 1000.0)
            unitLabel = "ms"
            includeMs = true
        }

        let local = formatLocalDate(date, includeMilliseconds: includeMs)
        let iso = formatISO8601UTC(date)

        return [
            DevUtilityEntry(
                id: "dev:ts:local:\(trimmed)",
                title: local,
                subtitle: "Timestamp (\(unitLabel)) → Local",
                copyText: local,
                symbolName: "clock"
            ),
            DevUtilityEntry(
                id: "dev:ts:iso:\(trimmed)",
                title: iso,
                subtitle: "Timestamp (\(unitLabel)) → ISO 8601 (UTC)",
                copyText: iso,
                symbolName: "globe"
            ),
        ]
    }

    private func evaluateAutoDateString(_ trimmed: String) -> [DevUtilityEntry]? {
        guard trimmed.count >= 10, trimmed.count <= 32 else { return nil }
        guard let date = parseDateString(trimmed) else { return nil }

        let seconds = String(Int64(date.timeIntervalSince1970))
        let milliseconds = String(Int64((date.timeIntervalSince1970 * 1000).rounded()))

        return [
            DevUtilityEntry(
                id: "dev:date:s:\(trimmed)",
                title: seconds,
                subtitle: "Date → Unix Timestamp (s)",
                copyText: seconds,
                symbolName: "clock"
            ),
            DevUtilityEntry(
                id: "dev:date:ms:\(trimmed)",
                title: milliseconds,
                subtitle: "Date → Unix Timestamp (ms)",
                copyText: milliseconds,
                symbolName: "clock.badge.checkmark"
            ),
        ]
    }

    private func evaluateJWT(_ trimmed: String) -> [DevUtilityEntry]? {
        guard trimmed.hasPrefix("eyJ") else { return nil }
        let segments = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3,
              let headerData = decodeBase64Data(String(segments[0])),
              let payloadData = decodeBase64Data(String(segments[1])),
              let headerObject = try? JSONSerialization.jsonObject(with: headerData),
              let payloadObject = try? JSONSerialization.jsonObject(with: payloadData),
              let prettyPayload = prettyJSONString(payloadObject),
              let prettyHeader = prettyJSONString(headerObject)
        else {
            return nil
        }

        let compactPayload = compactJSONString(payloadObject) ?? prettyPayload
        var subtitle = "JWT Payload"
        if let dict = payloadObject as? [String: Any],
           let expNumber = dict["exp"] as? NSNumber
        {
            let expDate = Date(timeIntervalSince1970: expNumber.doubleValue)
            let formattedExp = formatLocalDate(expDate, includeMilliseconds: false)
            let status = expDate > now() ? "Valid until" : "Expired"
            subtitle = "JWT Payload · \(status) \(formattedExp)"
        }

        let compactHeader = compactJSONString(headerObject) ?? prettyHeader

        return [
            DevUtilityEntry(
                id: "dev:jwt:payload:\(trimmed.hashValue)",
                title: compactPayload,
                subtitle: subtitle,
                copyText: prettyPayload,
                symbolName: "key.horizontal"
            ),
            DevUtilityEntry(
                id: "dev:jwt:header:\(trimmed.hashValue)",
                title: compactHeader,
                subtitle: "JWT Header",
                copyText: prettyHeader,
                symbolName: "doc.text"
            ),
        ]
    }

    private func evaluateHexLiteral(_ trimmed: String) -> [DevUtilityEntry]? {
        let lowered = trimmed.lowercased()
        guard lowered.hasPrefix("0x"), lowered.count > 2, lowered.count <= 18 else {
            return nil
        }
        let hexDigits = String(lowered.dropFirst(2))
        guard let value = UInt64(hexDigits, radix: 16) else { return nil }

        let decimal = String(value)
        let binary = "0b" + String(value, radix: 2)
        return [
            DevUtilityEntry(
                id: "dev:hex2dec:\(lowered)",
                title: decimal,
                subtitle: "\(trimmed) → Decimal",
                copyText: decimal,
                symbolName: "number.square"
            ),
            DevUtilityEntry(
                id: "dev:hex2bin:\(lowered)",
                title: binary,
                subtitle: "\(trimmed) → Binary",
                copyText: binary,
                symbolName: "number.square"
            ),
        ]
    }

    private func evaluateHexColor(_ trimmed: String) -> [DevUtilityEntry]? {
        guard trimmed.hasPrefix("#"), trimmed.count == 7 else { return nil }
        let hex = String(trimmed.dropFirst())
        guard let rgb = UInt32(hex, radix: 16) else { return nil }

        let r = Int((rgb >> 16) & 0xFF)
        let g = Int((rgb >> 8) & 0xFF)
        let b = Int(rgb & 0xFF)

        let rgbString = "rgb(\(r), \(g), \(b))"
        let hslString = formatHSL(r: r, g: g, b: b)
        let swiftUIString = String(
            format: "Color(red: %.3f, green: %.3f, blue: %.3f)",
            Double(r) / 255.0,
            Double(g) / 255.0,
            Double(b) / 255.0
        )

        return [
            DevUtilityEntry(
                id: "dev:color:rgb:\(hex.uppercased())",
                title: rgbString,
                subtitle: "\(trimmed.uppercased()) → RGB",
                copyText: rgbString,
                symbolName: "eyedropper.halffull"
            ),
            DevUtilityEntry(
                id: "dev:color:hsl:\(hex.uppercased())",
                title: hslString,
                subtitle: "\(trimmed.uppercased()) → HSL",
                copyText: hslString,
                symbolName: "eyedropper.halffull"
            ),
            DevUtilityEntry(
                id: "dev:color:swiftui:\(hex.uppercased())",
                title: swiftUIString,
                subtitle: "\(trimmed.uppercased()) → SwiftUI",
                copyText: swiftUIString,
                symbolName: "eyedropper.halffull"
            ),
        ]
    }

    // MARK: - Helpers

    private func decodeBase64(_ string: String) -> String? {
        guard let data = decodeBase64Data(string) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func decodeBase64Data(_ string: String) -> Data? {
        var normalized = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = normalized.count % 4
        if remainder != 0 {
            normalized.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: normalized)
    }

    private func urlEncode(_ string: String) -> String? {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
        )
        return string.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    private func hexString<D: Digest>(_ digest: D) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    private func formatLocalDate(_ date: Date, includeMilliseconds: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = includeMilliseconds ? "yyyy-MM-dd HH:mm:ss.SSS" : "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    private func formatISO8601UTC(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    private func parseDateString(_ string: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: string) {
            return date
        }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: string) {
            return date
        }

        let formats = [
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy/MM/dd",
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: string),
               formatter.string(from: date) == string
            {
                return date
            }
        }
        return nil
    }

    private func prettyJSONString(_ object: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(
                  withJSONObject: object,
                  options: [.prettyPrinted, .sortedKeys]
              )
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func compactJSONString(_ object: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(
                  withJSONObject: object,
                  options: [.sortedKeys]
              )
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func formatHSL(r: Int, g: Int, b: Int) -> String {
        let rf = Double(r) / 255.0
        let gf = Double(g) / 255.0
        let bf = Double(b) / 255.0

        let maxC = max(rf, gf, bf)
        let minC = min(rf, gf, bf)
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0

        var h = 0.0
        var s = 0.0
        if delta > 0 {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
            if maxC == rf {
                h = 60.0 * (((gf - bf) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxC == gf {
                h = 60.0 * (((bf - rf) / delta) + 2.0)
            } else {
                h = 60.0 * (((rf - gf) / delta) + 4.0)
            }
            if h < 0 { h += 360.0 }
        }

        return "hsl(\(Int(h.rounded())), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
    }
}
