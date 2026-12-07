# Testing Preview

Install the gold-icon APK from
[Preview Releases](https://github.com/Dash1971/maia-chess-android-preview/releases).
For Obtainium, add the Preview repository and enable prereleases. Follow
[download verification](VERIFY_DOWNLOAD.md). Stable, Preview and Dev keep
separate data; export important games as PGN before testing.

## Reports

Use [Preview issues](https://github.com/Dash1971/maia-chess-android-preview/issues)
for this channel and [Stable issues](https://github.com/Dash1971/maia-chess-android/issues)
for Stable. Include the exact version, device, Android version, steps, expected
and actual behavior. A small PGN/FEN or screenshot helps; remove private data.
Review explicitly exported diagnostics before posting. Security concerns use
[private reporting](../SECURITY.md).

Release bodies describe what is available in each artifact. The
[Stable user guide](https://github.com/Dash1971/maia-chess-android/blob/main/docs/USER_GUIDE.md)
explains shared controls. Hardware behavior needs real-board testing; emulator
results do not establish Bluetooth or motor acceptance.

## From Preview to Stable

Owner acceptance of Preview precedes a separate Stable promotion and its own
CI, independent Linux/F-Droid reproduction, signing, upgrade/data checks and
public-download verification. GitHub, F-Droid and Zapstore are separate delivery
states. See [channel identities](BUILD_CHANNELS.md) and
[Stable releasing](https://github.com/Dash1971/maia-chess-android/blob/main/docs/RELEASING.md).
