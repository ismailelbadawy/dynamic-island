# 0003: Media on the compact island, artwork without Automation, and keeping a paused track

- Status: Proposed (needs the Decider's OK)
- Date: 2026-12-19

## Context

The goal was to make the media experience better, in three parts: a subtle waveform on the compact island while
something plays, the track's artwork in the expanded island, and keeping the media when it is paused.

Three things got in the way:

- The quiet and compact island showed nothing about media.
- Artwork came only through AppleScript, which needs Automation permission. ADR 0002 asks for that permission
  only when the user presses a media control, so most people saw a music note in place of the artwork.
- Any `Stopped` announcement took the track off the row. Music sends one at the end of its queue, for example.
  The row then said "Nothing playing · Last: …", which dropped the artwork and the previous/next controls.

## Decision

- **Compact island:** while a player holds a track, playing *or* paused, the quiet island grows from 40 pt to
  48 pt on each side of the notch. It shows the artwork (18 pt, plus the working-session count) on the left and a
  four-bar waveform on the right. The compact island (questions waiting) shows the waveform before the "N wait"
  counter. The waveform is tinted with the artwork's average colour, lifted to read on black. It sways while the
  track plays and settles into a still dotted line while it is paused. It is drawn from slow sine waves, not
  from the audio, which the island can't hear. Its timeline stops when the track is paused, when the content is
  hidden (`isIslandContentVisible`), and with Reduce Motion on, where it shows still bars.
- **Expanded island:** the media row is 64 pt tall with a 48 pt artwork tile and a soft glow in the artwork's
  colour. A small waveform sits beside the title, and the detail line reads "Artist · Paused" while paused.
- **Artwork without Automation:** when Automation isn't granted, or the player returns no artwork, the island
  looks it up publicly:
  - Spotify: `open.spotify.com/oembed` for the `Track ID` URI in Spotify's own announcement, which gives a
    300 px image on Spotify's CDN.
  - Music: the iTunes Search API, with artist + album (or artist + title when the album is unknown), at 600 px.
  This sends the track's Spotify ID to Spotify, or its artist and album to Apple. Each company already runs the
  player in question. Nothing else leaves the Mac, and the request carries a generic User-Agent.
- **Keeping the track:** `PlayerState` now separates `.stopped` (the player still runs) from `.closed` (it
  quit). A stop keeps the player's last track as `.paused`, with its artwork, so Play resumes it. Only `.closed`
  takes the track off. Even then the row keeps the last track's title and dimmed artwork ("Last played in
  Spotify"), and Play reopens the player.

## Consequences

- The quiet island is 16 pt wider in total while music is playing or paused. The panel canvas already covers it.
- Music tracks the iTunes Store doesn't sell (local files, uploads) find no public artwork. They keep the note
  until Automation is granted.
- An iTunes search can match the wrong pressing of an album, showing a slightly different cover. The player's
  own artwork replaces it once Automation is granted.
- A paused track stays on the compact island until the player quits. That is intended: pausing should never
  lose the media.
