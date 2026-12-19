/// Formats the island's keep-awake time left: "42 min", "1 h 5 min", "4 h". Rounds up, so the label never
/// reads "0 min" while the Mac is still held awake.
enum KeepAwakeTimeFormatter {
    static func label(for remaining: Duration) -> String {
        let seconds = max(0, remaining.components.seconds)
        let minutes = Int((seconds + 59) / 60)
        guard minutes >= 60 else { return minutes < 1 ? "Under 1 min" : "\(minutes) min" }
        let hours = minutes / 60
        let leftover = minutes % 60
        return leftover == 0 ? "\(hours) h" : "\(hours) h \(leftover) min"
    }
}
