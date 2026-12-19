import Domain
import Testing
import UI

@Test(arguments: [
    (Duration.seconds(0), "waiting 0:00"),
    (Duration.seconds(21), "waiting 0:21"),
    (Duration.seconds(65), "waiting 1:05"),
    (Duration.seconds(725), "waiting 12:05"),
])
func waitingTimeIsMinutesAndPaddedSeconds(duration: Duration, expected: String) {
    #expect(WaitingTimeFormatter.label(for: duration) == expected)
}

@Test func lightChipsUseADarkMonogram() {
    #expect(ChipColor(hex: 0xF6C7A8).prefersDarkMonogram)
    #expect(!ChipColor(hex: 0x8F86E8).prefersDarkMonogram)
    #expect(!ChipColor(hex: 0x6F6B66).prefersDarkMonogram)
}
