import Foundation

/// Dates as people read them, in the format of the Mac they are on. Stored dates never use these.
public enum DateFormatting {
    public static let short = formatter(timeStyle: .none)
    public static let dateTime = formatter(timeStyle: .medium)

    private static func formatter(timeStyle: DateFormatter.Style) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = timeStyle
        return formatter
    }
}
