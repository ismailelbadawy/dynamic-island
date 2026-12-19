/// Formats how long a question has waited, for example "waiting 0:21" or "waiting 12:05".
public enum WaitingTimeFormatter {
    public static func label(for duration: Duration) -> String {
        let totalSeconds = max(0, duration.components.seconds)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        let paddedSeconds = seconds < 10 ? "0\(seconds)" : "\(seconds)"
        return "waiting \(minutes):\(paddedSeconds)"
    }
}
