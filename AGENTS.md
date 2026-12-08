# Agent notes

`swift-arazzo` is a Swift library, not an app: Codable models, runtime expressions, condition evaluation and validation for the Arazzo 1.0/1.1 specification, with JSONPath queries delegated to the swift-jsonpath package. Products and their dependency budget are in `Package.swift`; usage is in `README.md`.

Read `CONSTRAINTS.md` before writing code. Do not weaken it to make a change pass.

## Project conventions
- Consult `GLOSSARY.md` for domain terms, `docs/adr/` for decisions and their rationale, and `CODING_STANDARDS.md` for review rules.
- Before the first edit of any task, create a sibling worktree on its own branch: `git worktree add -b <topic> ../swift-arazzo-<topic> main`, and make every change there. The main checkout stays clean on `main`.
- The specification is the source of truth for behaviour. Cite the Arazzo section or RFC 9535 rule a change implements, and record a deliberate deviation (like the dotted-path convenience) in the README and the validation rules.

## How to work
- **Plan first.** For a change spanning several files or with more than one reasonable reading, state your assumptions and a short plan (`step → verify: check`), then wait for approval. Name what is unclear instead of guessing.
- **Test first.** Turn the task into a check before coding: a bug gets a failing test that reproduces it; a feature gets a test that exercises it; a refactor keeps every existing test green before and after.
- **Smallest diff.** Every changed line traces to the request. Match the surrounding file's idioms even where you would write it differently. Remove what your change orphans; mention, rather than delete, pre-existing dead code.

## Docs travel with code
`README.md` is the user documentation and DocC comments are the API reference (Swift Package Index builds docs for `ArazzoKit`, `ArazzoKitYAML` and `ArazzoKitBuilder`, see `.spi.yml`). In the same change as any API or behaviour change:
- Update the doc comment on every public declaration you touch.
- Update every README section, example and table the change affects (`grep -n "<Symbol>" README.md`), including the specification-coverage table and the built-in rules list.
- `site/index.html` is the landing page (GitHub Pages, `.github/workflows/pages.yml`). Its code tour, install snippet, feature claims and benchmark table repeat the README and the release notes: update them in the same change.
- Keep README snippets compiling: `Tests/ArazzoKitTests/ReadmeTests.swift` mirrors them, so a changed snippet changes its test.

## Build and test
- `swift build` and `swift test`; `swift test --package-path Consumer` uses the three products as a client package would (set `SWIFT_ARAZZO_VERSION` to a tag to test a release); one test with `swift test --filter <Suite>/<test>`. Pipe through `xcsift` (configured in `.xcsift.toml`) for compact errors.
- CI (`.github/workflows/ci.yml`) runs macOS and Linux on Swift 6.4, the floor (swift-jsonpath 1.0 needs it): code must compile without Apple-only Foundation.
- Every target builds with `strictSettings` from `Package.swift`: strict memory safety (SE-0458), the `ExistentialAny`, `InternalImportsByDefault` and `MemberImportVisibility` upcoming features, and warnings as errors (SE-0480). An import whose types appear in public API is a `public import`.
- Format before handing back Swift changes: `swift-format format --in-place --parallel --recursive Sources Tests Package.swift Architecture Benchmarks Consumer` (config in `.swift-format`). Use the Swift 6.3 toolchain's swift-format (`swiftly run swift-format … +6.3`): the format check runs 6.3, and other versions wrap lines differently.
- Architecture rules: `swift test --package-path Architecture` (macOS only) runs the mechanical part of `CODING_STANDARDS.md` and `CONSTRAINTS.md` as [swift-llm-check](https://github.com/mackoj/swift-llm-check) rules, listed in `docs/architecture-rules.md`. A failure prints the rule, why it exists and how to fix it: fix the code, never add a baseline. A new or changed rule needs its rationale and bad and good examples, a `DetectorTests` case, and `LLM_CHECK_RECORD=1 swift test --package-path Architecture` to regenerate the document.
- Benchmarks: `swift package --package-path Benchmarks benchmark`. A change made for speed or memory states its before and after in the pull request; a change to a hot path (parsing, decoding, validation) checks it did not regress. Measuring, comparing and profiling: `docs/performance.md`.
- CI skips its Swift jobs for a draft and for a change that only touches prose, the site's other files or the licence (`.github/scripts/swift-changes.sh`); `README.md`, `site/index.html` and `docs/architecture-rules.md` still count as Swift. Branch protection requires the `CI passed` and `Soundness passed` jobs: a new job goes under their `needs`, not into the ruleset.
- Merging and releasing: `docs/releasing.md`. Outside contributions follow `CONTRIBUTING.md`.
- Pull requests also run `.github/workflows/soundness.yml`: swiftlang's soundness checks (format, DocC with warnings as errors, API breakage against the base branch, YAML lint, shellcheck, broken symlinks) plus actionlint and zizmor on the workflows. A deliberate API break is called out in the pull request.

## Agent skills

### Issue tracker
Issues and specifications live in GitHub Issues for mackoj/swift-arazzo. See `docs/agents/issue-tracker.md`.

### Triage labels
Use the five default triage labels. See `docs/agents/triage-labels.md`.

### Domain docs
Single-context layout: root `GLOSSARY.md` and `docs/adr/`. See `docs/agents/domain.md`.
