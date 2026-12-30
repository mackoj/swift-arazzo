# Measuring and profiling

The benchmarks live in `Benchmarks/`, a separate package on [package-benchmark](https://github.com/ordo-one/package-benchmark),
so ArazzoKit never depends on it. Run everything from the repository root.

## Measure a change

Save `main`'s numbers before you change code, then compare the same harness after:

```sh
swift package --package-path Benchmarks benchmark --format markdown --no-progress > .build/before.md
# … change the code …
swift package --package-path Benchmarks benchmark --format markdown --no-progress > .build/after.md
swift run --package-path Benchmarks -c release p50 .build/before.md .build/after.md
```

`p50` prints a Markdown table of each benchmark's median wall clock and mallocs, before → after, ready for the pull
request. Malloc and retain counts are deterministic; wall clock moves a few percent between runs, so rerun a benchmark
before trusting a small change.

- `--filter` takes one regular expression per flag and runs the benchmarks that match any of them: repeat the flag
  (`--filter 'Parse conditions' --filter 'Validate.*'`) rather than writing `A|B`.
- The large benchmarks report microseconds; the per-operation ones (`scalingFactor: .kilo`) report nanoseconds per
  operation, marked `*` in package-benchmark's tables.
- `benchmark baseline update` / `baseline compare` are package-benchmark's own thresholds and stay available; `p50` is
  for reading the difference at a glance.

For the opt-in Swift Serialization adapter, run with `SWIFT_SERIALIZATION=1`. The large JSON decode and encode
benchmarks compare it with the existing JSON APIs on the same description. The adapter uses intermediate JSON trees
and Codable models, so the comparison measures the complete bridge, not direct model serialization.

```sh
SWIFT_SERIALIZATION=1 swift package --package-path Benchmarks benchmark --filter 'JSON.*large'
```

On 2026-12-30, two runs on an 18-core Apple silicon Mac (48 GB, macOS 27.3, Swift 6.4, swift-serialization 0.1.0)
produced the following p50 ranges and malloc counts for the ~500 KB description:

| JSON operation | Existing API: p50 / mallocs | Serialization bridge: p50 / mallocs |
|---|---:|---:|
| Decode | 22.00–38.54 ms / 89,413 | 26.82–58.92 ms / 98,674 |
| Encode | 7.75–8.44 ms / 25,968 | 8.63–9.30 ms / 31,080 |

The shared machine was not idle, and the time ranges varied substantially; these measurements are not evidence of a
speedup. Allocation counts were identical across the two runs. Input bytes were prepared before timing.

## Baselines

`Benchmarks/Baselines/macos.md` and `linux.md` hold the full output of one run on each platform, with the toolchain and
machine they ran on. Record them again when a release changes performance, and for each new hot-path benchmark:

```sh
# macOS
swift package --package-path Benchmarks benchmark --no-progress --format markdown > macos.md
# Linux, in the CI image (`container system start` once; jemalloc lets package-benchmark count allocations)
container run --rm -v "$PWD":/src -w /src swift:6.4.3 bash -c 'apt-get update -qq && \
  apt-get install -y -qq libjemalloc-dev && swift package --package-path Benchmarks \
  --scratch-path Benchmarks/.build/linux-6.4 benchmark --no-progress --format markdown' > linux.md
```

Keep the machine otherwise idle while they run. Copy the output from its `## Baseline` heading into the file, under
the header, and compare two runs with `p50`. The Linux run is a VM on the Mac, so compare its wall clock with an
earlier Linux run, not with macOS; allocation counts compare across both.

What the 1.0 baselines show:

- **Decoding dominates.** Decoding the large description from YAML takes 45 ms and from JSON 15 ms, against 14 ms to
  validate it with every reference resolved. Most of that time and nearly all allocations are in swift-yaml and
  swift-jsonpath, so no ownership change inside ArazzoKit would pay off; the public models stay copyable values.
- **Criteria redo work on every evaluation.** A `regex` criterion compiles its pattern each time (73 µs, against
  1 µs for a compiled `Regex`), and a `simple` criterion parses its condition each time (8.6 µs, against 0.8 µs for
  a parsed `Condition`). A runner that evaluates the same criterion often should parse it once; a compile-once
  criterion API can be added after 1.0 without breaking anything. Compiling a JSONPath is a small share of a JSONPath
  criterion (15 of 19 µs is the query).
- **Runtime expression parsing is relatively slower on Linux** (3.1× the macOS time, against about 1.8× for the
  rest): the first thing to profile there.

## Profile a benchmark

```sh
Benchmarks/scripts/profile.sh 'Validate, large' 25
```

It runs that one benchmark under Instruments' Time Profiler and prints:

- **Self**: the functions the samples were in. Standard library entries here say what kind of work dominates
  (`_swift_stdlib_getBinaryProperties` is Unicode property lookups, `_xzm_malloc` allocation, `swift_retain` reference
  counting).
- **Inclusive**: the ArazzoKit, JSONPath and swift-yaml functions with the most samples under them, which says whose work it
  is.

The trace stays in `Benchmarks/.build/profiles/` to open in Instruments. package-benchmark's ARC and malloc counting
hooks run only while measuring, so the report leaves out samples inside them.

## What has paid off

- **Read ASCII grammars as bytes or scalars, not `Character`s.** Grapheme breaking and Unicode property lookups were
  the top cost of every parser here. The ABNF is ASCII: scan `utf8` for runtime expressions and templates, and
  `unicodeScalars` where Unicode letters are allowed (condition identifiers). Slice token text from the source rather
  than rebuilding it. See 0.1.1's release notes for the numbers.
- **Avoid recomputing a derived value inside a loop**: a computed property such as `JSONSchema.properties` builds a
  new value on every read.
- Decoding and encoding time is spent in swift-yaml and swift-jsonpath, not here.
