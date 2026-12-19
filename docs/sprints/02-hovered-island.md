# Sprint 02: Hovered island

| | |
|---|---|
| Dates | 2026-12-19 |
| Decider | Ismail El Badawy |
| Facilitator | Claude |
| Team | Decider only |

Live record: [Sprint 02: Hovered island](https://claude.ai/artifact/11zVk6ZbvovDgcMLTixtd3) (Claude Doc).

**Decision:** when nothing waits, hovering the island opens three stacked rows (Sketch C): media, keep awake, and Claude Code.

## Monday: Map
### Long-term goal
Sprint 01's goal stands: in 6 to 12 months, public Mac users rely on the island every day for glanceable status, Claude Code notifications and quick actions. This sprint adds everyday status, so the island is worth hovering even when Claude needs nothing.

### Decider's scope calls
| Area | Decision |
|---|---|
| Media | Now playing (artwork, title, artist) with previous, play/pause and next; no scrubber |
| Caffeinate | Show whether anything keeps the Mac awake; toggle the island's own keep-awake with a timer |
| Claude | Session counts by state: working, waiting, done |
| Question waiting and hover | The Sprint 01 ticket card stays on top; status rows sit under it |

### Sprint questions
1. Can the hover show three unrelated things and still read in one glance (under 2 s)?
2. Can the user control media and keep-awake from the island without mis-clicking?
3. Can we read now playing on current macOS reliably enough to ship to public users?
4. Does adding status under a waiting ticket slow down answering the question?

### Map
Actors: the user, the island, macOS (Now Playing, power assertions), Claude Code.

1. The user is working; the island is quiet (grey dot and session count).
2. Music plays, a long task needs the Mac awake, or sessions run in the background.
3. The user wonders what is playing, whether the Mac will sleep, and how the sessions are doing.
4. **The user hovers the island (target).**
5. The island expands and shows media, keep-awake and the Claude counts.
6. The user acts: skips or pauses a track, turns keep-awake on for 1 hour, or clicks through to a session.
7. The user moves the pointer away and the island collapses.

### Ask the Experts (web research, 2026-12-19)
- Since macOS 15.4, third-party apps can't read the private MediaRemote framework ("Operation not permitted"). Sources: [Perch PR #62](https://github.com/Milanpatel35/Perch/pull/62) and the [BetterTouchTool forum](https://community.folivora.ai/t/now-playing-is-no-longer-working-on-macos-15-4/42802).
- Notch apps work around this with [mediaremote-adapter](https://github.com/jeanluciradukunda/scrobble-now/pull/35), which runs through Apple's `/usr/bin/perl` and streams now-playing data as JSON. A future macOS may close this route.
- Without the adapter, the app can read only Spotify and Apple Music (through notifications and AppleScript) and browser tabs (through AppleScript, which needs Automation permission). See [Scrobble Now PR #49](https://github.com/jeanluciradukunda/scrobble-now/pull/49).
- The app can keep the Mac awake itself with the public `IOPMAssertionCreateWithName`, and the user sees no permission prompt. To see another app's assertion (such as `caffeinate`'s), the app needs `IOPMCopyAssertionsByProcess` or `pmset -g assertions`, and [Hammerspoon's docs](https://www.hammerspoon.org/docs/hs.caffeinate.html) say that relies on private API.

### How Might We notes
- HMW make three unrelated facts read as one calm panel?
- HMW tell "the island keeps the Mac awake" apart from "another app keeps it awake"?
- HMW show media well when nothing is playing, or when the player can't be read?
- HMW keep the hovered panel small enough not to cover the menu bar and windows below?
- HMW keep controls far enough apart that a fast hover never mis-clicks?

### Target
- Customer: a Mac user who runs Claude Code sessions and listens to music while working
- Moment on the map: steps 4 and 5, hovering the idle island

## Tuesday: Sketch
### Lightning demos
| Source | Big idea |
|---|---|
| Sprint 01 D island | Monogram chips and the ticket card; the hovered panel must sit under or beside them |
| iPhone Dynamic Island (media Live Activity) | The expanded view leads with artwork and three playback buttons |
| macOS Control Center | One row per module: icon, label, one control at the end |
| Notch apps with mediaremote-adapter | Media beside the notch, controls when expanded |
| Amphetamine-style keep-awake apps | A cup icon, an on/off switch and a short list of durations |

### Solution sketches
Each sketch is its own canvas with three states: idle hover, edge cases, and hover with a question waiting.

| Sketch | Key bet | Canvas |
|---|---|---|
| A: Three tiles | Each fact gets one equal column; the eye scans left to right | [Open](https://claude.ai/artifact/4zqTwjKsnkoZHonAQKfJCg) |
| B: Media hero | Large media with a progress bar; keep-awake and Claude share a one-line footer | [Open](https://claude.ai/artifact/2LDVpAPMxtQrpbxBqB81je) |
| C: Stacked rows | Control Center-style rows, each with an icon, a label and one control | [Open](https://claude.ai/artifact/8WdkYQg8M7HCjyJ3eMxU7q) |
| D: Wings | Facts sit beside the notch; hover adds a row of controls under each wing | [Open](https://claude.ai/artifact/MAHUoR3qkJV5KLZnthQmG5) |

## Wednesday: Decide
### Decider's supervote
Sketch C, Stacked rows. All-in-one: there is a single winner and no rumble.

### Pieces borrowed from the other sketches
- 1 h / 4 h / ∞ timer pills beside the keep-awake switch
- Sprint 01's monogram chips beside the Claude counts
- The Claude row opens a session when clicked (chevron)

Not borrowed: B's progress bar.

### Decided hovered island
| Row | Shows | Control |
|---|---|---|
| Media | Artwork, title and artist. With nothing playing: "Nothing playing" and the last track | Previous, play/pause, next |
| Keep awake | A yellow cup with the time left while the island holds it. An orange cup and "Awake (another app)" with the holder's name while another app holds it | 1 h / 4 h / ∞ pills and an on/off switch |
| Claude Code | Working, waiting and done counts, plus session monogram chips | Clicking the row opens a session |

While a question waits, the ticket card stays on top and the media and keep-awake rows sit under it. The Claude row is left out, because the ticket already covers Claude.

## Thursday: Prototype
The Decider skipped this day: the design goes straight into the production build.

## Friday: Test
No test was run. The sprint questions are open and carry over as hypotheses.

### Answers to sprint questions
| Question | Answer | Evidence |
|---|---|---|
| Reads in one glance (under 2 s)? | Unclear | Not tested |
| Controls without mis-clicks? | Unclear | Not tested |
| Now playing reliable on current macOS? | Partly | The mediaremote-adapter spike was not run; the build ships the fallback, Music and Spotify only (ADR 0002) |
| Status under a waiting ticket slows answering? | Unclear | Not tested |

## Outcome
- Decider's decision: build Sketch C (Stacked rows), with timer pills, session chips and a clickable Claude row.
- First build step: a spike to read now playing through mediaremote-adapter inside the app. If that fails, ship Spotify and Apple Music only.
- Hypotheses to test: [docs/experiments/02-hovered-island.md](../experiments/02-hovered-island.md)
