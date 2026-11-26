import Foundation
import NanaZipKit

enum Format {
    static func bytes(_ count: UInt64) -> String {
        Int64(clamping: count).formatted(.byteCount(style: .file))
    }

    static func date(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? "--"
    }

    static func items(_ count: Int) -> String {
        count == 1 ? String(localized: "1 item") : String(localized: "\(count.formatted()) items")
    }

    static func files(_ count: some BinaryInteger) -> String {
        count == 1 ? String(localized: "1 file") : String(localized: "\(count.formatted()) files")
    }

    /// Packed size as a share of the original, such as "64%".
    static func ratio(packed: UInt64, original: UInt64) -> String? {
        guard original > 0 else { return nil }
        return (Double(packed) / Double(original)).formatted(.percent.precision(.fractionLength(0)))
    }
}

enum EngineText {
    /// The engine reports problems as fixed English sentences, some followed
    /// by ": " and a detail such as a path or a system error.
    static func localized(_ message: String) -> String {
        let whole = Bundle.main.localizedString(forKey: message, value: message, table: nil)
        guard whole == message, let split = message.range(of: ": ") else { return whole }
        let head = String(message[..<split.lowerBound])
        return Bundle.main.localizedString(forKey: head, value: head, table: nil) + message[split.lowerBound...]
    }
}

extension ArchiveInfo {
    /// "7z", "ZIP": the format name the way people write it.
    var formatLabel: String {
        format.count <= 3 && format != "7z" ? format.uppercased() : format
    }
}
