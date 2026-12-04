# Owner-decision implementation and assertion audit — December 4, 2026

> Archived audit snapshot. This report and its optional assertion additions were
> excluded from release PR #385 after review. They remain on this branch for
> reference; their presence here is not a claim that those assertions shipped.
> PR #385 retains the two runtime fixes and their failing-before regressions.

Reviewed all 68 D01–D68 entries in [the decision register](../LICHESS_DIFFERENCES.md),
including their supersessions and the four dated decision files. Three independent
source reviewers inspected the app paths and actual assertions. The canonical
coverage index was a navigation aid, not evidence that a requirement was tested.

Source baseline: Preview `335192866fef1af87d08a96a738af5e367e09757`.
The known imported-color repair is separately tracked in
[PR #384](https://github.com/Dash1971/maia-chess-android-preview/pull/384), reviewed
at `e924cd0a78432043e059252e1c7eb900ed285122`. This audit adds no Stable app changes,
new UI, compatibility reader, durable navigation stack or parallel test family.

## Findings and changes

1. **Known D42 violation: imported result colors.** PR #384 excludes every import
   from result coloring, including draws and records with a saved player side.
   Its existing canonical suite now asserts the exception. The PR is separate
   from this audit; it is not a published-fix claim.
2. **Confirmed D44 flow violation: merely open an import, return, and re-import.**
   A completed import uses normal game restoration/saving. The snapshot discarded
   the original import fingerprint, so a rewritten PGN could acquire a second ID
   on re-import without any analysis or variation edits. Preserve the existing
   fingerprint through the controller and recognize both original and current
   supported PGN content. The canonical collection suite now exercises the real
   Recent screens and Back, then re-imports both the original collection and its
   current export. Separately supplied PGNs with meaningful differences remain
   distinct under the existing round-trip tests.
3. **Confirmed D41 flow violation: Back while the initial restore save is pending.**
   The Recent return destination was installed only after restore completed. Back
   during that write could reach Home and a late result could appear over it.
   Establish the destination before restore and reject result presentation after
   exit or a generation change. A held-save case in the existing Recent Back
   suite reproduces the failure and checks the original list/scroll and no late
   result dialog. This is distinct from the import-fingerprint failure.
4. **D06 assertion gap:** a late-result case checked scores but not the complete
   assistance display. Extend it to check engine rows, arrows and the disabled
   evaluation bar; extend the existing visible-badge case to check removal.
5. **D11 assertion gap:** exact raw probabilities were tested without conflicting
   gameplay preferences. Seed Temperature zero/Top-P .05 in that existing case;
   keep its independent 54/20/7/19 percent expectations.
6. **D21 assertion gap:** draw evaluation failure followed by a successful retry
   was not exercised. Parameterize the existing acceptance case and verify the
   error, cleared offer marker, unchanged result, retry and final saved PGN.
7. **D23/D32 assertion gap:** Settings reset preserved Play rating in the fixture
   but did not assert Home side/custom timing. Extend that fixture and its
   preservation loop with side, preset, minutes and increment.
8. **D49 delivery gap:** Preview has the automatic upstream review; Stable main
   `892c638ce36a8bcf3e2000704876315cf1db6ece` does not contain the shared helper.
   Its existing [companion #106](https://github.com/Dash1971/maia-chess-android/pull/106)
   is open, not merged. Do not claim automatic review is active in both mains or
   duplicate this already prepared Stable work.

No further runtime violation was confirmed by this source review. That statement
is bounded by the inspected decisions and paths; it does not certify every user
sequence. In particular, the known Chessnut castling-buzzer report
[#367](https://github.com/Dash1971/maia-chess-android-preview/issues/367) remains
separate. No new physical-board, general-photo, tablet or release qualification
was performed. D40 remains planned; D53/D54 exclude features; D67 defers durable
child navigation. D65's future-reader obligation applies when such a reader is
implemented, not as authorization for another recovery framework today.

## Decision evidence ledger

Paths below are relative to `lib/src`, `test`, `tool`, or `android/native_test`
as appropriate. **Covered** means the reviewed implementation matches the decision
and actual existing assertions protect the cited critical behavior. It does not
mean every clause or composition has an exhaustive test. Policy, editorial,
artifact and deferred entries retain their different verification boundaries.

| Decision | Production path inspected | Canonical assertions inspected | Assessment |
| --- | --- | --- | --- |
| D01 | `review.dart: history controls and branch escape` | `variation_navigation_test: nested holds, disabled taps, endpoints` | Covered |
| D02 | `review.dart: independent pane scroll controllers` | `analysis_nested_scroll_test: fixed header, rotation and reveal geometry` | Covered; host geometry only |
| D03 | `review.dart: independent Maia requests/caches` | `review_page_test: late second policy, isolated failure; maia_score_test: independent ratings` | Covered |
| D04 | `game_controller_commands.dart: queued premoves; LocalGameClock` | `premove_lifecycle_test: all stacked/penalty combinations; terminal_premove_test` | Covered |
| D05 | `game_feedback.dart; feedback-disabled history/Review` | `history_navigation_test: silence; game_feedback_lifecycle_test: delayed feedback cancellation` | Covered phone feedback; physical buzzer issue remains separate |
| D06 | `review.dart: assistance toggle, title, rows, arrows and overlays` | `maia_score_test: cached/late replies; review_page_test: visible badge then assistance off` | Assertion gap closed in existing cases |
| D07 | `BoardChannelPolicy; motor delivery/confirmation/restore` | `preview_board_channel_test; square_off_promotion_test: one-shot commands and confirmation` | Covered software boundaries; known #367 remains |
| D08 | `BoardEditorDraft and standard castling validation` | `board_editor_parity_test: invalid editing/no Variant or Challenge; standard_castling_boundary_test` | Covered |
| D09 | `BoardPreferences and artwork allowlist` | `board_preferences_test: defaults/independent settings; check_board_style_assets_test: actual catalog/extra artwork` | Covered source/package guards |
| D10 | `EndgameDrillsPage uses GamePage and normal clock/controller` | `drill_gamepage_parity_test: first move/increment/no refund/Menu; drill_board_interaction_test: explicit Resume` | Covered |
| D11 | `review.dart: direct legalMoveProbabilities, no sampler` | `review_page_test: exact 54/20/7/19 percent and Other with conflicting gameplay preferences` | Assertion gap closed in existing case |
| D12 | `ReviewAgreementArrow and overlay source colors` | `review_arrows_test: source combinations and different promotion kinds` | Covered |
| D13 | `review.dart: title score; MaiaOutcome.whiteScore` | `maia_score_test: half draws, ratings, flip invariance and loading geometry` | Covered |
| D14 | `analysis_board.dart: temporary continuation overrides` | `review_page_test: Home 2200/Black/custom time vs analysis rating, override and unchanged preferences` | Covered |
| D15 | `PgnAnalysisAnnotations; complete-only Review classification commit` | `pgn_saved_analysis_test: Classifying/Stop/stale completion, strip export without removing prose/clocks/general NAGs` | Covered |
| D16 | `review.dart: analysis activity and cancellation ownership` | `mobile_reliability_test: covered route/background; saved-analysis rerun/Stop cases` | Covered; no process-death partial-job promise |
| D17 | `Fast default and full-game quality preference` | `play_preferences_and_draw_test: default/persistence/invalid fallback; preset command tests` | Covered |
| D18 | `OpenBrillyFinderAssets and production classifier` | `open_brilly_comparison_test: other grades unchanged; open_brilly_integration_test: NAG/reanalysis/export` | Covered; no new model qualification claimed |
| D19 | `Release manifest and bundled-model inference` | `verify_release_apk.py: no Internet permission; preview_build_contract_test: channel/model wiring` | Source/artifact guards inspected |
| D20 | `Gradle flavor model assets and hash/size checks` | `preview_build_contract_test; verify_model_test and release model verifier` | Source/artifact guards inspected |
| D21 | `GameController.offerDraw and Maia-perspective acceptance` | `play_preferences_and_draw_test: threshold/mates, acceptance/refusal, now evaluator failure then retry` | Retry assertion gap closed in existing parameterized case |
| D22 | `Rating readers, separate analysis keys, recorded-game Elo` | `maia_rating_range_test: range endpoints, native inputs, preference migration, saved game rating` | Covered |
| D23 | `MaiaPlaySettings defaults and frozen per-game profile` | `sampling_defaults_test; opening_variety_test; settings_organization_test reset fixture` | Covered; Home-preservation assertion gap closed |
| D24 | `MaiaEncoding.sampleLegalMove and Top-P enabled state` | `sampling_properties_test: independent probability quantiles; sampling_defaults_test: retained disabled Top-P` | Covered |
| D25 | `MaiaPlaySettings.forFen and drill opening override exclusion` | `opening_variety_test: move 5/6, zero, takeback and no preference mutation` | Covered |
| D26 | `samplingSettingsNotices and current scrollable help` | `sampling_defaults_test: all-locale default/lower/zero notice matrix and disabled Top-P` | Covered |
| D27 | `game_controller_commands.dart: model inference then policy sampling` | `Actual-play/capture cases assert supplied logits, committed sampled move and model request association` | Source/model path inspected; no book implementation found |
| D28 | `historicalTokens, saved history mode/prefix and cache keys` | `maia_history_encoding_test: official tensors/last eight; maia_history_session_test: opposite preferences/restart/FEN replacement` | Covered |
| D29 | `SamplingCapture local store, opt-in, caps and report probabilities` | `sampling_capture_test: restart/retention/caps/clear/replay; sampling_report_test: effective chance` | Covered |
| D30 | `human_timing.dart and inference-time subtraction` | `human_timing_defaults_test; human_timing_integration_test: timed/Unlimited, one inference, timeout/background` | Covered |
| D31 | `AppAppearance defaults and preserved Navigator tree` | `app_appearance_test: dark/green defaults, pure-black boundaries, stale colors and same page after live change` | Covered |
| D32 | `Settings-only reset and preference writers` | `settings_organization_test: confirmed/canceled reset, game/capture/drill retention, now Home side/custom time` | Home-preservation assertion gap closed in existing fixture |
| D33 | `BoardResetConfirmation and normal reset flow` | `board_reset_confirmation_test: timing/bursts/holds/generations; board_reset_widget_test: archives and placement` | Covered |
| D34 | `Continuation dialog, shared board lease and phone fallback` | `continuation_board_test: FEN/history/side, Unlimited and matching placement; cancellation/owner tests` | Covered |
| D35 | `BoardKind and Dart/native discovery filters` | `preview_board_channel_test: retired save phone-only; ElectronicBoardProtocolTest: no Pegasus connection` | Covered |
| D36 | `Dev diagnostics gate, bounded decoder context and explicit capture` | `chessnut_decode_recovery_test: throttle/privacy; DevTraceStoreTest: channel/size/age; board_capture_test` | Covered software privacy boundaries |
| D37 | `BoardScanner, native scoped images/cache and pinned models` | `board_scanner_assets_test: exact names/hashes/notices/permissions; native worker/image checks` | Covered source/package boundaries; no general-photo acceptance claim |
| D38 | `BoardEditorDraft.load/setTurn and scanner result ownership` | `board_scan_test: metadata/EP/orientation/handoff and malformed/late/canceled results; progress privacy checks` | Covered |
| D39 | `Drill setup/reentry, unsaved state and result timer` | `drill_menu_refinements_test: Resume/pawns/finished state; drill_result_dialog_test: 1.5s and dismissal` | Covered |
| D40 | `No delivered Opening Trainer found` | `No delivered-feature suite expected` | Planned; not a runtime omission |
| D41 | `Recent PageStorageBucket and distinct Back/Home flows` | `recent_games_back_navigation_test: actual scroll/Y, predictive Back, dialogs, save retry and held initial restore` | Restore/Back race repaired in existing family |
| D42 | `GameHistory, repository identity, clock export and result presentation` | `recent_game_history_test; launch_clock_metadata_test; recent_result_colors_test in PR #384` | Known imported-color violation repaired in pending PR #384 |
| D43 | `Normal reset/archive and automatic-restore lifecycle` | `game_start_history_test; session_repository_test; crash_recovery_test: update/background/crash distinctions` | Covered |
| D44 | `Repository staged import, fingerprint comparison and read-only export` | `pgn_collection_import_test: atomic failures plus new open/Back/re-import; pgn_roundtrip_import_test: meaningful differences` | Open-only re-import violation repaired by this audit |
| D45 | `Manifest, notices/provenance inventory and channel release/build/cleanup gates` | `verify_release_apk.py; build_workspace_test; release setup/build contract checks; UPSTREAM.md inspected` | Operator/source/artifact policy; not a new release qualification |
| D46 | `Pinned terminology, adaptations and locale validators` | `check_lichess_terminology_test: mutation/empty reason/missing translation; localization_regression_test: locale/session preservation` | Validators pass; editorial/native-speaker review remains distinct |
| D47 | `offline_rules.dart and controller claim/ending ownership` | `draw_claim_test: own move/stale prompts/premoves; board claim tests and rule boundaries` | Covered |
| D48 | `Existing GamePage/Review layouts and interaction contracts` | `Nested-scroll, score, probability, arrow and history geometry/control assertions` | Reviewed targeted layout contracts; not proof of every pixel/flow |
| D49 | `review_chess_upstream.py and Preview release wrapper/CI` | `review_chess_upstream_test: wrapper execution order, source pins, expiry, publication rationale and reproduction` | Preview implemented; existing Stable #106 still open |
| D50 | `One-time native tree conversion and repository persistence` | `native_tree_migration_test: real saves/repeated takebacks, clocks/identity, production snapshot and reopen/failure` | Covered |
| D51 | `US English app catalog and documented retained exceptions` | `English catalog checked; terminology/localization guards and US_ENGLISH.md reviewed` | Editorial policy; tests do not prove all GitHub prose uses US English |
| D52 | `Universal release wrapper; ARM64-only Dev boundary` | `preview_build_contract_test: no split/target restriction, all three release ABIs and separate Dev flags` | Source guards inspected; removal remains deferred |
| D53 | `No mistake-practice action/state found` | `No dedicated duplicate suite for an excluded feature` | Excluded as intended |
| D54 | `Existing master assistance toggle; no separate visibility controls` | `Existing assistance/preference preservation assertions` | Extra controls excluded as intended |
| D55 | `review.dart: first PV move, path/source/legality guards` | `stockfish_line_tap_test: first move, stale same-FEN path, off/invalid rows, castling/promotion` | Covered; settings/Go deeper not added |
| D56 | `Standard castling validation at editor/tree/model/engine boundaries` | `standard_castling_boundary_test: nonstandard effective rights, stale missing-rook rights, atomic editor load and original-save protection` | Covered |
| D57 | `Narrow Recent-source recovery; no ZIP/manifest framework` | `recent_recovery_policy_test: game/Review retained, Analysis/drill slots cleared, unrelated state intact` | Covered with later D65 supersession |
| D58 | `Archive-before-release of known unusable active checkpoint` | `recent_recovery_policy_test; unsupported_active_setup_test: identity/bytes/clocks, failed archive/tombstone and retry` | Covered |
| D59 | `_finishConfirmedBoardRepetition and pending-move claim guard` | `eboard_threefold_test: both board kinds, human/Maia, pending confirmation/reconnect/restored position` | Covered |
| D60 | `restoreGameRecord uses saved remaining clock pair` | `offline_game_controller_test: running saves dated 2000/2001, exact readings, result/phase and first move` | Covered |
| D61 | `Review source checkpoint restoration and Back/Home error handling` | `pgn_saved_analysis_test: held work, failed restore/retry, annotation write failure and distinct Back/Home outcomes` | Covered |
| D62 | `appLifecycleChanged ordinary vs physical/drill boundaries` | `maia_clock_contract_test: inactive/hidden clocks and input; premove lifecycle actual background cancellation` | Covered |
| D63 | `In-memory editor/PGN child Analysis and source checkpoint` | `editor_analysis_navigation_test: both orientations, Back, repeated entry and source-only restart; chooser cases` | Covered |
| D64 | `Played-line action protection and editable alternatives` | `review_position_actions_test: promoted variation, no source Delete, editor round trip and persisted source identity` | Covered |
| D65 | `Unreadable item preservation and replacement validation` | `recent_game_history_test: future variants/notice once/continued use and failed replacement preserves originals` | Covered current policy; future readers must handle retained siblings when implemented |
| D66 | `Import-only ply admission; unchanged saved-tree reader limits` | `pgn_collection_import_test: old 2,001-ply save opens, new 2,000 accepted/2,001 rejected; depth/node boundary cases` | Covered |
| D67 | `In-memory child routes; durable stack machinery absent` | `editor_analysis_navigation_test: edit child, dispose/restart and original source checkpoint/tree restored` | Durable stacks deferred; source-only recovery covered |
| D68 | `PgnDocumentText strict BOM/UTF-8 then Windows-1252; Dart binary gate` | `PgnDocumentTextTest: BOMs/1252/Latin-1/malformed binary; pgn_collection_import_test: NUL rejected` | Covered decoding boundaries |

## Validation

Local verification: 138 tests passed across the existing collection import,
PGN round-trip, offline controller, Recent Back, feedback lifecycle and drill
result suites. Seven focused cases passed for the four assertion gaps and the
held-restore Back race. Both reproduced runtime failures were observed before
the repairs. Localization/terminology validators and documentation links pass.
The analyzer passes. PR CI and publication remain separate.

The new assertions reuse the owning suites and existing fixtures. Their test/app
line ratio exceeds the approximate guideline because two regressions exercise
real navigation/persistence and a held asynchronous write; the other additions
extend existing assertions and parameterized cases. No new suite, harness or
runtime compatibility architecture was introduced. This is a dated audit
snapshot; the register and canonical suite ownership remain the ongoing sources.
