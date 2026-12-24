media_kit 1.2.6 (MIT, see LICENSE) with two changes for Tame Player, both in
`lib/src/player/native/player/real.dart`:

1. `setProperty` no longer blocks the screen while the video engine is busy.
2. Each player has its own lock, so one that gets stuck can't stop the others.
