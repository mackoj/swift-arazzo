# Merging and releasing

## Merge a pull request

Every change to `main`, the maintainer's included, goes through a pull request: the `main` ruleset requires one, with
review threads resolved, the `CI passed` and `Soundness passed` checks green on a branch up to date with `main`, and a
merge commit (squash and rebase are off). Merge only the commit you checked:

```sh
gh pr checks <number> --watch
gh pr merge <number> --merge --match-head-commit "$(git rev-parse HEAD)"
# Or let GitHub merge it once the checks pass:
gh pr merge <number> --merge --auto --match-head-commit "$(git rev-parse HEAD)"
```

`--match-head-commit` refuses the merge if the branch moved since, so a commit pushed after review is never merged
unchecked, nor left out of a merge someone else made.

## Release

Release after a merge that changes what clients build: `Sources/` or `Package.swift`.
Benchmarks, rules, docs and the site alone need no release.

1. Pick the version. Before 1.0, a breaking change (an API break or a raised Swift or platform floor) bumps the minor
   version; anything else bumps the patch version.
2. Check what the README and `site/index.html` claim. Their install snippets say `from:` the oldest version that has
   the API they document: SwiftPM's `from:` already accepts every later version below the next major, so raise it only
   when they use something new. If the release changes performance, update the benchmark table and figures on the site
   from `docs/performance.md`'s `p50` output. Land these edits through a pull request before tagging.
3. Tag and publish:

   ```sh
   gh release create <version> --target main --title <version> --notes-file notes.md
   ```

   The notes open with what changed for a client in a sentence or two, linking `docs/migrating-to-1.0.md` (or the
   guide for that major version) when the release breaks source, then a table when performance changed, then
   `## What's Changed` (one line per pull request since the last tag, `* <title> by @<author> in <url>`) and
   `**Full Changelog**: https://github.com/mackoj/swift-arazzo/compare/<previous>...<version>`.
4. Check the published tag as a client would, on macOS and on Linux (the container command in `CONSTRAINTS.md`):

   ```sh
   SWIFT_ARAZZO_VERSION=<version> swift test --package-path Consumer
   ```

   The `release tags` ruleset keeps a published tag from moving or being deleted, so a failure ships as the next patch
   version (or the next `-rc.N`), never as a re-tag.
