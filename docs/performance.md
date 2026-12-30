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
SWIFT_SERIALIZATION=1 swift package --package-path Benchmarks benchmark --filter '.*JSON.*large'
```

On 2026-12-30, two runs on an 18-core Apple silicon Mac (48 GB, macOS 27.3, Swift 6.4, swift-serialization 0.1.0)
produced the following p50 ranges and malloc counts for the ~500 KB description:

| JSON operation | Existing API: p50 / mallocs | Serialization bridge: p50 / mallocs |
|---|---:|---:|
| Decode | 22.00–38.54 ms / 89,413 | 26.82–58.92 ms / 98,674 |
| Encode | 7.75–8.44 ms / 25,968 | 8.63–9.30 ms / 31,080 |

The shared machine was not idle, and the time ranges varied substantially; these measurements are not evidence of a
speedup. Allocation counts were identical across the two runs. Input bytes were prepared before timing.

### Upstream Serialization experiments

The separate benchmark package can also exercise the unreleased `JSONPathSerialization` and `YAMLSerialization`
products from [swift-jsonpath#22](https://github.com/mackoj/swift-jsonpath/pull/22) and
[swift-yaml#14](https://github.com/mackoj/swift-yaml/pull/14). With `SWIFT_SERIALIZATION=1`, both the Arazzo and
benchmark manifests select those PR branches with their `Serialization` traits; no edit overrides are needed. This
experimental configuration requires Swift 6.4 and Apple deployment target 27, and cannot be consumed through a
versioned Arazzo dependency while its dependencies use branches. Use a clean checkout:

```sh
SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift package --package-path Benchmarks resolve
SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift package --package-path Benchmarks resolve swift-serialization --version 0.1.0
SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift test --package-path Benchmarks --filter UpstreamIntegrationTests
SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift package --package-path Benchmarks show-dependencies
SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift package --package-path Benchmarks benchmark --filter '.*Serialization.*large' --filter '(Decode|Encode) (JSON|YAML), large' --filter '.*workflow IDs.*'
```

Check `show-dependencies` reports the `Serialization` trait on **both** dependencies and inspect
`Benchmarks/Package.resolved` for their actual revisions. Branch heads can move. To reproduce the particular revisions
measured below, after the first `resolve` and before the test and benchmark commands above, use local edit overrides:

```sh
mkdir -p .build/upstream
git clone --branch feature/swift-serialization-trait https://github.com/mackoj/swift-jsonpath.git .build/upstream/swift-jsonpath
git clone --branch feature/swift-serialization-trait https://github.com/mackoj/swift-yaml.git .build/upstream/swift-yaml
git -C .build/upstream/swift-jsonpath fetch origin e740985f20bdd4cd7e81067c327dcd2b0a266c4d
git -C .build/upstream/swift-yaml fetch origin 3662279c0fc6a07eb308fd814ae9a08ee9821b60
git -C .build/upstream/swift-jsonpath checkout --detach e740985f20bdd4cd7e81067c327dcd2b0a266c4d
git -C .build/upstream/swift-yaml checkout --detach 3662279c0fc6a07eb308fd814ae9a08ee9821b60
git -C .build/upstream/swift-jsonpath rev-parse HEAD
git -C .build/upstream/swift-yaml rev-parse HEAD

SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift package --package-path Benchmarks edit swift-jsonpath --path "$PWD/.build/upstream/swift-jsonpath"
SWIFT_SERIALIZATION=1 ARAZZO_UPSTREAM_SERIALIZATION=1 swift package --package-path Benchmarks edit swift-yaml --path "$PWD/.build/upstream/swift-yaml"
```

Afterwards, use the same environment variables with `swift package --package-path Benchmarks unedit` for each package.
Use a separate clean checkout for default benchmarks, or reset the benchmark workspace and remove its generated
`Package.resolved` when switching configurations; resetting removes build artifacts and edit-mode state.

The JSON and YAML
pipelines read or write `JSONValue` through the upstream protocols, then bridge to the existing Arazzo Codable model.
The workflow ID benchmarks use `CommonJSONValueDecoder` and `CommonJSONValueEncoder` on JSONPath query results;
selection and input preparation are outside the timed region. The integration tests and benchmark preconditions check
the results. These are not direct swift-serialization conformances on Arazzo models; they are JSON-shaped values, so
YAML-specific tags and arbitrary precision outside `JSONValue`'s range are not preserved.

On 2026-12-30, two macOS 27.3 runs with Swift 6.4 on an 18-core Apple silicon Mac (48 GB), swift-serialization 0.1.0,
JSONPath `e740985f20bdd4cd7e81067c327dcd2b0a266c4d` and YAML
`3662279c0fc6a07eb308fd814ae9a08ee9821b60` gave these p50 ranges and malloc counts:

| Operation | Existing API: p50 / mallocs | Upstream pipeline: p50 / mallocs |
|---|---:|---:|
| Decode large JSON | 10.30–10.39 ms / 89,413 | 11.40–11.62 ms / 105,531 |
| Encode large JSON | 3.77–3.78 ms / 25,968 | 3.77–3.87 ms / 25,975 |
| Decode large YAML | 30.20–31.02 ms / 221,110 | 28.53–29.33 ms / 181,436 |
| Encode large YAML | 13.65–13.83 ms / 50,079 | 14.61–14.83 ms / 83,832 |
| Decode selected workflow IDs | 10 µs / 109 | 1–2 µs / 1 |
| Encode selected workflow IDs | 13–14 µs / 115 | 7–8 µs / 103 |

Both sides used the specified PR revisions. The workflow-ID measurements compare decoding an existing JSON array with
decoding the equivalent array of selected values; their structures and outputs match, but the APIs differ. Results
are specific to these revisions and workload, not promises about the released packages.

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
