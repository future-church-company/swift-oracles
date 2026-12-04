# Releases

This package follows TanStack Oracles' releases.

- **MAJOR.MINOR mirror upstream; PATCH is ours.** Porting TanStack Oracles `0.4.x` makes this package `0.4.0`, then
  every release of ours on that line (a port of an upstream patch, or a Swift-only fix) bumps PATCH: `0.4.1`, `0.4.2`.
  SwiftPM resolves only three-part versions, so there is no fourth number. The README's parity line records the exact
  upstream version each release is synced to.
- **Every upstream release gets an issue.** A daily workflow ([.github/workflows/upstream-release.yml](../.github/workflows/upstream-release.yml))
  reads `TanStack/oracles`' releases through the GitHub API. For each `@tanstack/oracles@X.Y.Z` release with no issue
  yet, it opens "Port TanStack Oracles vX.Y.Z", with the upstream notes and a checklist of the concepts in the README's
  parity table.
- **Each issue becomes a pull request.** Work through the checklist: for each concept the release adds or changes,
  port it, write it down as not applicable to Swift, or record it as not yet. The PR updates the parity table and the
  "Tracks TanStack Oracles" line (with the exact upstream version), and the release after it merges follows the rule
  above.
- **Clean room.** Port from upstream's docs, release notes and behaviour, written in our own words and our own
  Swift. Never copy their code or text.
