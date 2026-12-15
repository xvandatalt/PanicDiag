import Foundation

public struct IPSLogParser {
    public init() {}

    public func parse(rawContent: String, fileName: String) -> ParsedDiagnosticLog {
        let trimmed = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        let (headerJSON, bodyJSON) = extractJSONObjects(from: trimmed)

        let bugType = stringValue(for: ["bug_type", "bugType"], in: headerJSON)
            ?? stringValue(for: ["bug_type", "bugType"], in: bodyJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""bug_type"\s*:\s*"?(\d+)"?"#)

        let product = stringValue(for: ["product"], in: bodyJSON)
            ?? stringValue(for: ["product"], in: headerJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""product"\s*:\s*"([^"]+)""#)
            ?? regexFirstMatch(in: trimmed, pattern: #"Hardware Model:\s*([A-Za-z0-9,_-]+)"#)

        let osVersion = stringValue(for: ["os_version", "osVersion"], in: headerJSON)
            ?? stringValue(for: ["os_version", "osVersion"], in: bodyJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""os_version"\s*:\s*"([^"]+)""#)
            ?? regexFirstMatch(in: trimmed, pattern: #"iPhone OS\s+([0-9.]+(?:\s*\([^)]+\))?)"#)

        let buildVersion = stringValue(for: ["build"], in: bodyJSON)
            ?? stringValue(for: ["build"], in: headerJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""build"\s*:\s*"([^"]+)""#)

        let timestampString = stringValue(for: ["date", "timestamp"], in: bodyJSON)
            ?? stringValue(for: ["timestamp", "date"], in: headerJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""timestamp"\s*:\s*"([^"]+)""#)
            ?? regexFirstMatch(in: trimmed, pattern: #""date"\s*:\s*"([^"]+)""#)
            ?? extractDateFromFileName(fileName)

        let parsedDate = parseDate(timestampString)

        let incidentID = stringValue(for: ["incident", "incident_id"], in: bodyJSON)
            ?? stringValue(for: ["incident_id", "incident"], in: headerJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""incident(?:_id)?"\s*:\s*"([^"]+)""#)

        let socID = stringValue(for: ["socId", "soc_id"], in: bodyJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""socId"\s*:\s*"([^"]+)""#)

        let kernelVersion = stringValue(for: ["kernel"], in: bodyJSON)
            ?? regexFirstMatch(in: trimmed, pattern: #""kernel"\s*:\s*"([^"]+)""#)
            ?? regexFirstMatch(in: trimmed, pattern: #"(Darwin Kernel Version[^\n"]+)"#)

        var panicString = stringValue(for: ["panicString"], in: bodyJSON)
            ?? stringValue(for: ["panicString"], in: headerJSON)
            ?? ""

        if panicString.isEmpty {
            if let extracted = extractEscapedJSONString(forKey: "panicString", in: trimmed) {
                panicString = extracted
            } else if trimmed.localizedCaseInsensitiveContains("panic(")
                        || trimmed.localizedCaseInsensitiveContains("userspace watchdog timeout")
                        || trimmed.localizedCaseInsensitiveContains("SMC PANIC")
                        || trimmed.localizedCaseInsensitiveContains("AOP PANIC") {
                panicString = trimmed
            }
        }

        // Normalize literal escaped newlines if present from raw text paste
        if panicString.contains("\\n") && !panicString.contains("\n") {
            panicString = panicString.replacingOccurrences(of: "\\n", with: "\n")
        }

        let kind = detectLogKind(fileName: fileName, bugType: bugType, panicString: panicString, raw: trimmed, headerJSON: headerJSON, bodyJSON: bodyJSON)

        let uptimeSeconds = extractUptimeSeconds(from: panicString.isEmpty ? trimmed : panicString)
        let missingSensors = extractMissingSensors(from: panicString.isEmpty ? trimmed : panicString)
        let watchdogDaemon = extractWatchdogDaemon(from: panicString.isEmpty ? trimmed : panicString)
        let resetCount = extractResetCount(headerJSON: headerJSON, bodyJSON: bodyJSON, raw: trimmed)
        let resetReason = extractResetReason(headerJSON: headerJSON, bodyJSON: bodyJSON, raw: trimmed)
        let panicSummaryLine = extractPanicSummaryLine(from: panicString)

        let previewLimit = 12000
        let rawPreview: String
        if trimmed.count > previewLimit {
            rawPreview = String(trimmed.prefix(previewLimit)) + "\n... [truncated]"
        } else {
            rawPreview = trimmed
        }

        let preliminaryLog = ParsedDiagnosticLog(
            fileName: fileName,
            kind: kind,
            bugType: bugType,
            productIdentifier: product,
            deviceMarketingName: DeviceModelMapper.marketingName(for: product),
            osVersion: osVersion,
            buildVersion: buildVersion,
            timestampString: timestampString,
            parsedDate: parsedDate,
            incidentID: incidentID,
            socID: socID,
            kernelVersion: kernelVersion,
            uptimeSeconds: uptimeSeconds,
            missingSensors: missingSensors,
            watchdogDaemon: watchdogDaemon,
            resetCount: resetCount,
            resetReason: resetReason,
            panicSummaryLine: panicSummaryLine,
            panicString: panicString,
            rawTextPreview: rawPreview,
            findings: []
        )

        let engine = PanicDiagnosisEngine()
        let findings = engine.diagnose(log: preliminaryLog)

        return ParsedDiagnosticLog(
            id: preliminaryLog.id,
            fileName: preliminaryLog.fileName,
            kind: preliminaryLog.kind,
            bugType: preliminaryLog.bugType,
            productIdentifier: preliminaryLog.productIdentifier,
            deviceMarketingName: preliminaryLog.deviceMarketingName,
            osVersion: preliminaryLog.osVersion,
            buildVersion: preliminaryLog.buildVersion,
            timestampString: preliminaryLog.timestampString,
            parsedDate: preliminaryLog.parsedDate,
            incidentID: preliminaryLog.incidentID,
            socID: preliminaryLog.socID,
            kernelVersion: preliminaryLog.kernelVersion,
            uptimeSeconds: preliminaryLog.uptimeSeconds,
            missingSensors: preliminaryLog.missingSensors,
            watchdogDaemon: preliminaryLog.watchdogDaemon,
            resetCount: preliminaryLog.resetCount,
            resetReason: preliminaryLog.resetReason,
            panicSummaryLine: preliminaryLog.panicSummaryLine,
            panicString: preliminaryLog.panicString,
            rawTextPreview: preliminaryLog.rawTextPreview,
            findings: findings,
            analyzedAt: preliminaryLog.analyzedAt
        )
    }

    public func parseFile(at url: URL) throws -> ParsedDiagnosticLog {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        let content = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        return parse(rawContent: content, fileName: url.lastPathComponent)
    }

    // MARK: - JSON Extraction

    private func extractJSONObjects(from text: String) -> ([String: Any]?, [String: Any]?) {
        // IPS v2 format: line 1 is JSON header, remainder is JSON payload
        if let firstNewline = text.firstIndex(of: "\n") {
            let firstLine = String(text[..<firstNewline]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[text.index(after: firstNewline)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let header = parseJSONDict(firstLine)
            let body = parseJSONDict(rest)
            if header != nil || body != nil {
                return (header, body)
            }
        }
        // Single JSON object format (IPS v1 / ResetCounter JSON)
        if let whole = parseJSONDict(text) {
            return (whole, whole)
        }
        return (nil, nil)
    }

    private func parseJSONDict(_ string: String) -> [String: Any]? {
        guard string.hasPrefix("{"), let data = string.data(using: .utf8) else {
            return nil
        }
        return (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) as? [String: Any]
    }

    private func stringValue(for keys: [String], in dict: [String: Any]?) -> String? {
        guard let dict = dict else { return nil }
        for key in keys {
            if let val = dict[key] as? String, !val.isEmpty {
                return val
            }
            if let num = dict[key] as? NSNumber {
                return num.stringValue
            }
        }
        return nil
    }

    // MARK: - Kind Detection

    private func detectLogKind(
        fileName: String,
        bugType: String?,
        panicString: String,
        raw: String,
        headerJSON: [String: Any]?,
        bodyJSON: [String: Any]?
    ) -> LogKind {
        let lowerName = fileName.lowercased()
        let lowerRaw = raw.lowercased()

        if bugType == "115" || lowerName.contains("resetcounter") || lowerRaw.contains("resetcounter") {
            return .resetCounter
        }
        if bugType == "210" || lowerName.contains("panic-full") || !panicString.isEmpty {
            return .panicFull
        }
        if lowerName.contains("panic-base") || bugType == "288" {
            return .panicBase
        }
        if let name = stringValue(for: ["name", "app_name"], in: headerJSON)?.lowercased() {
            if name.contains("resetcounter") { return .resetCounter }
            if name.contains("panic") { return .panicFull }
        }
        if let _ = bodyJSON?["panicString"] {
            return .panicFull
        }
        return .unknown
    }

    // MARK: - Specialized Extractors

    private func extractUptimeSeconds(from text: String) -> Int? {
        let patterns = [
            #"Total system uptime:\s*(\d+)"#,
            #"uptime:\s*(\d+)\s*(?:s|sec|seconds)"#,
            #"Panicked task.*?\n.*?(\d+)\s+seconds"#,
            #"System Uptime in nanoseconds:\s*(\d+)"#,
            #"uptime\s*=\s*(\d+)"#,
            #"no successful checkins since load\s*\((\d+)\s*seconds ago\)"#,
            #"total successful checkins since load\s*\((\d+)\s*seconds ago\)"#
        ]
        for (idx, pattern) in patterns.enumerated() {
            if let rawVal = regexFirstMatch(in: text, pattern: pattern), let num = Int64(rawVal) {
                if idx == 3 {
                    return Int(num / 1_000_000_000)
                }
                return Int(num)
            }
        }
        // Fallback: Epoch Time Boot vs Calendar hex timestamps
        if let bootHex = regexFirstMatch(in: text, pattern: #"Boot\s*:\s*0x([0-9a-fA-F]+)"#),
           let calHex = regexFirstMatch(in: text, pattern: #"Calendar\s*:\s*0x([0-9a-fA-F]+)"#),
           let bootSec = UInt64(bootHex, radix: 16),
           let calSec = UInt64(calHex, radix: 16),
           calSec >= bootSec {
            let delta = calSec - bootSec
            if delta < 60 * 60 * 24 * 365 {
                return Int(delta)
            }
        }
        return nil
    }

    private func extractMissingSensors(from text: String) -> [String] {
        var found: [String] = []
        let patterns = [
            #"Missing sensor\(s\):\s*([^\n\r]+)"#,
            #"missing sensor\(s\):\s*([^\n\r]+)"#,
            #"sensor\(s\)\s+missing:\s*([^\n\r]+)"#
        ]
        for pattern in patterns {
            if let line = regexFirstMatch(in: text, pattern: pattern) {
                let cleaned = line
                    .replacingOccurrences(of: ",", with: " ")
                    .replacingOccurrences(of: ";", with: " ")
                    .replacingOccurrences(of: "(", with: " ")
                    .replacingOccurrences(of: ")", with: " ")
                let tokens = cleaned.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                for token in tokens {
                    let trimmed = token.trimmingCharacters(in: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-xX")).inverted)
                    if !trimmed.isEmpty && !found.contains(trimmed) {
                        found.append(trimmed)
                    }
                }
            }
        }
        return found
    }

    private func extractWatchdogDaemon(from text: String) -> String? {
        let patterns = [
            #"no successful checkins from\s+([A-Za-z0-9._/-]+)"#,
            #"service:\s*([A-Za-z0-9._-]+),\s*no successful checkins"#,
            #"userspace watchdog timeout:[^\n]*?from\s+([A-Za-z0-9._/-]+)"#
        ]
        for pattern in patterns {
            if let match = regexFirstMatch(in: text, pattern: pattern) {
                let lastComponent = (match as NSString).lastPathComponent
                return lastComponent.isEmpty ? match : lastComponent
            }
        }
        return nil
    }

    private func extractResetCount(headerJSON: [String: Any]?, bodyJSON: [String: Any]?, raw: String) -> Int? {
        for dict in [bodyJSON, headerJSON] {
            if let d = dict {
                for key in ["reset_count", "resetCount", "count", "ResetCounter"] {
                    if let num = d[key] as? Int { return num }
                    if let str = d[key] as? String, let num = Int(str) { return num }
                }
            }
        }
        let patterns = [
            #""(?:reset_count|resetCount|ResetCounter|count)"\s*:\s*"?(\d+)"?"#,
            #"Reset\s*Count(?:er)?\s*[:=]\s*(\d+)"#,
            #"reset_count\s*[:=]\s*(\d+)"#
        ]
        for pattern in patterns {
            if let str = regexFirstMatch(in: raw, pattern: pattern), let num = Int(str) {
                return num
            }
        }
        return nil
    }

    private func extractResetReason(headerJSON: [String: Any]?, bodyJSON: [String: Any]?, raw: String) -> String? {
        for dict in [bodyJSON, headerJSON] {
            if let reason = stringValue(for: ["reason", "reset_reason", "crash_info", "message", "notes"], in: dict) {
                return reason
            }
        }
        if let match = regexFirstMatch(in: raw, pattern: #"(?:reason|reset_reason|Reset Reason)\s*[:=]\s*"?([^\n"]+)"?"#) {
            return match.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private func extractPanicSummaryLine(from panicString: String) -> String? {
        let lines = panicString
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.first
    }

    private func extractEscapedJSONString(forKey key: String, in text: String) -> String? {
        let pattern = #""\#(key)"\s*:\s*"((?:[^"\\]|\\.)*)""#
        guard let rawEscaped = regexFirstMatch(in: text, pattern: pattern) else { return nil }
        return rawEscaped
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\t", with: "\t")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private func extractDateFromFileName(_ fileName: String) -> String? {
        return regexFirstMatch(in: fileName, pattern: #"(\d{4}-\d{2}-\d{2}-\d{6})"#)
    }

    private func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let formats = [
            "yyyy-MM-dd HH:mm:ss.SS Z",
            "yyyy-MM-dd HH:mm:ss.SSS Z",
            "yyyy-MM-dd HH:mm:ss Z",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd-HHmmss"
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
            if let d = formatter.date(from: raw) {
                return d
            }
        }
        return nil
    }

    private func regexFirstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, options: [], range: range), match.numberOfRanges > 1 else {
            return nil
        }
        let captureRange = match.range(at: 1)
        guard captureRange.location != NSNotFound else { return nil }
        return nsText.substring(with: captureRange)
    }
}
