# 0002: Now playing from Music and Spotify only; keep-awake through public IOKit

- Status: Accepted
- Date: 2026-12-19

## Context

Sprint 02 (hovered island) adds a media row and a keep-awake row. Since macOS 15.4, third-party apps can't read
the private MediaRemote framework. The sprint's first build step was a spike with mediaremote-adapter, which runs
Apple's `/usr/bin/perl` to load MediaRemote on the app's behalf. The spike was not run: building and loading that
private-framework workaround was stopped during the build session. It would also put the app on a route Apple
may close in any release. The sprint's stated fallback is Spotify and Apple Music only.

The keep-awake row must show whether *another* app keeps the Mac awake. macOS daemons always hold power
assertions (for example, powerd holds one while the display is on), so a raw list is never empty.

## Decision

- **Reading now playing:** listen for the track notifications Music (`com.apple.Music.playerInfo`) and Spotify
  (`com.spotify.client.PlaybackStateChanged`) post. These are public, and the user sees no permission prompt.
  Quitting a player counts as stopped.
- **Controls and artwork:** AppleScript (`previous track`, `playpause`, `next track`; Music's artwork bytes,
  Spotify's artwork URL). This needs the user's Automation permission. The app asks for it only when the user
  first presses a media control. It reads artwork, and each running player's state at launch, only once the
  permission is granted (`AEDeterminePermissionToAutomateTarget` without asking).
- **The island's keep-awake:** `IOPMAssertionCreateWithName` with `PreventUserIdleSystemSleep`, the same assertion
  `caffeinate -i` takes. The display may sleep, but work keeps running. macOS drops it if the app quits.
- **Other apps' keep-awake:** `IOPMCopyAssertionsByProcess` (public in `IOPMLib.h`, no prompt). A holder counts
  only if it is a regular app (it has a Dock icon) or `caffeinate`, and only for a system-sleep or display-sleep
  assertion. Holders are read each time the hover opens, not polled.
- All of this sits behind the Domain ports `NowPlayingSource`, `MediaPlayerController`, `SleepPreventer` and
  `PowerAssertionMonitor`. A future MediaRemote-based source would replace one adapter in `CompositionRoot`.

## Consequences

- Browsers, Podcasts and other players don't show on the media row. The experiment threshold "Now playing works
  for the Decider's player (Music, Spotify or a browser)" can only pass for Music and Spotify.
- When the island starts while a player is already playing, the media row stays empty until the next track
  change, unless the user has already granted Automation.
- The hardened-runtime entitlement `com.apple.security.automation.apple-events` and `NSAppleEventsUsageDescription`
  are now part of the app.
- A background tab playing video, or other helper processes, never counts as "another app" keeping the Mac
  awake, because helpers are not regular apps.
