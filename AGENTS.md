# Tokify — repo rules

- **What's New, every release.** Bump `TKVersion`
  (`tweak/Sources/TKSettings.m`), `version.txt`, and `CHANGELOG.md`
  together, and add the new version's entry to `+changelog` in
  `TKSettings.m`. All version references — `TKVersion`, `version.txt`,
  `CHANGELOG.md`, `docs/mockup.html` VERSION, README artifact names —
  change in ONE commit, never split across push batches: CircleCI checks
  run on every intermediate commit, and beta 16 shipped a window
  (`3791ac8`) where TKVersion said beta.16 and version.txt still said
  beta.15, failing the checks job. The sheet then shows itself on first load of that version
  (dismissal stored under `tokify.whatsNew.seen`), never reshows for the
  same version, and stays replayable from the BETA pill and
  About > What's new / Replay setup. A release without a changelog entry
  is not done.
- **The mockup is the spec.** `docs/mockup.html` defines section/row names,
  descriptions, defaults, and picker options. `tweak/Sources/TKData.m`
  mirrors it; change both together.
- **Icons only.** SF Symbols in native code, no emoji anywhere in the UI.
- **Out of scope, always:** ad removal/skipping, video/music downloading,
  watermark removal, fake verification/followers, region changing, ghost
  mode, deleted-message viewing. Do not add rows for these.
- **Clean-built code.** BHTikTok/BHTikTok++ have no license; do not copy
  their code. Class/selector names as factual references are fine, and any
  TikTok-internal hook must be guarded (class-exists / respondsToSelector)
  so a missing class never crashes.
- **Never fake a feature.** If a toggle is stored-only, the README says so.
  Move it to the wired list only when the hook is in and tested on device.
- Settings persist in NSUserDefaults under `tokify.*` keys
  (`tokify.<section>.<row>`, `tokify.accent`, `tokify.saturation`,
  `tokify.whatsNew.seen`).
- Build: CircleCI like Flytify (trigger pipeline on main with `ipa_url`
  parameter, optional `bundle_id`; IPA in `build-ipa` Artifacts as
  `tokify-ipa/`; checks job runs on every push), Codemagic workflow
  "Tokify IPA" (group `tokify`, env `IPA_URL` supplied by Dieu, optional
  `BUNDLE_ID`), or `make build` / `make package` locally. Static checks
  are not a compile; say so.
