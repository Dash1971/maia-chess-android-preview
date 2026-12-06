# Preview 2.7.0-beta.10

Candidate **2.7.0-beta.10+2710**, targeting Stable 2.7.1.

- Recover camera photos after Android closes the background app.
- Show imported PGN results that appear only in the moves.
- Use the current line’s move history for repetition-aware Stockfish analysis.
- Clarify About credits and bundled license information.

Recovered photos open only while Home is still idle. Starting a game or opening
Settings takes priority. This does not recover interrupted PGN file operations;
that pre-existing limitation is tracked separately in #420.

The Preview package, gold icon, full 79M model and established signer are unchanged.
Install over public beta.9. The private 2.8.0-test.1 APK used a higher version code;
that testing installation cannot upgrade in place to this 2.7 candidate.

## Qualification

Pending exact-source CI, independent Linux reproduction, signing/payload checks,
the full ARM64/79M suite, signed beta.9 upgrade and changed-feature checks. Earlier
combined-test acceptance does not replace these release checks. Publication and
public-download verification will be recorded in release evidence.

[Dependency and upstream review](preview-2.7.0-beta.10-upstream.md).
