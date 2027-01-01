# Language-server acceptance and measurements

The roadmap is `docs/plans/language-server.md`. Tests and measurement
policy are written in Standard ML; the executable wrappers only launch
their bytecode. Run commands from the worktree root so fixture paths have
their documented meaning.

## Real compiler-project replay

`make bin/rune-lsp-project-replay.rbc` builds an independent stdio replay
for opening `src/main/rune-main.sml` in the complete `rune.build` project.
It explicitly supplies the source/library root and target, then sends the
diagnostic/hover/symbol/link burst before waiting for any response. Latencies
start at dispatch and include queue time. Any failed response fails the run.
`make test-lsp-replay`, part of `make test-lsp`, runs it on this tree. It finds
its positions by name in the source, which grows.

```
bin/runevm bin/rune-lsp-project-replay.rbc /absolute/VM /absolute/runelsp.rbc \
  /absolute/rune-source /new/results/replay.json
```

The unchanged installed `f4ee51368` release fails this replay at its existing
256 MiB heap, 768 MiB address-space and 30-second job limits. The ledger is
`baseline/2026-10-24-rune-project.json`; raw logs, the installed VSIX and
source hashes are retained outside Git under `rune-benchmark-results/lsp`.
Small protocol examples alone do not establish project-editing acceptance.

Set `RUNE_LSP_PROFILE=/absolute/new/phases.jsonl` when launching the server
to capture opt-in phase observations from its private worker. Each JSON line
records the job, phase, unit, elapsed microseconds, cumulative allocated bytes,
last collected live bytes, heap capacity, collections and work counts. This
file is separate from protocol stdout. Keep profiles outside the workspace's
source tree; source paths are included, but source contents are not.
These counters include observer overhead; `live` is the collector's last
measurement, not a collection forced at each phase. Record process RSS with
an independent process measurement alongside these samples.

`RUNE_LSP_REPLAY_CYCLES=100` extends the real-project replay with alternating
leaf revisions, diagnostics and hover. Every tenth revision contains an
explicit `int`/`bool` mismatch; the next revision repairs it. The replay also
checks project navigation and completion. These are semantic/retention
acceptance runs; record competing compiler or host-suite load before using
their latencies as performance evidence.
`RUNE_LSP_REPLAY_QUERIES=40` additionally repeats warm hover, navigation to
`RuneMainHooks.installPass` and completion of `OS`, retaining per-request samples for
percentile calculations. Use it without forced collection for latency gates.

For a separate retention pass, also set `RUNE_LSP_PROFILE_GC=1`. The worker
then collects after each command returns and emits `job-retained`; this
includes only retained worker state after temporary command data is dead.
Forced-collection runs must not supply headline query latency measurements.

## Keeping what is computed

`bin/rune-lsp-oracle` is the oracle of what the server keeps (`tools/lsp/oracle.sml`
says how to run it). One context lives through the edits of `oracle/*.tsv`, and
after each a fresh context analyses the same inputs; a difference in a fact, an
occurrence with its binding and locations, a type, a diagnostic or a query fails
the run. `--require` names the paths a run must have taken, of `placed walked
rebound loaded cutoff broken failed cancelled query opened shared stored`, so that a
change that stops a path being taken fails too. Every unit is compared, but with
`--sample N`. `--focus` closes what is not edited, as an editor does, and the units
it compares are opened, from their notes where those hold; a fresh context keeps
every file open, but against a record. `--share` has the kept context take the
libraries' units from another context first, as the server's contexts do
(`docs/language-server.md`, *Two builds over one library*); the fresh ones never
share. `--store DIR` has the kept context read the store in DIR, which a compile
made: another context checks first and writes the sidecars, and the kept one,
cold, takes the units whose entries and sidecars hold from the store
(`docs/language-server.md`, *The store*); the fresh ones read none. `make
test-lsp-oracle` makes its store with a compile of `rune.build` at `-O0`, so that
the run takes entries of another configuration than its own.

`bin/rune-lsp-contexts` (`tools/lsp/contexts.sml`) asks the server's own code what it
makes of a tree's files: `--builds` the contexts and prompts of every source of the
builds listed, `--zero` the implicit library of each file listed, in no build, and
`--share` the second of two builds over one library, sharing and alone. Each takes
`--before` to do as the server did before the build-system roadmap's M19.
`--owned`, with `--builds`, holds the plan of a file of a library made from its
owner's targets alone, and of any other file the index of what each build names
makes (`RuneLspProjects.indexed`), to what enrich and the choice of a context
make of it, and fails a run where they differ; `--targets` makes every build
listed a target.

```
bin/runevm --heap-limit 4294967296 bin/rune-lsp-contexts.rbc --lib "$PWD/lib" --root "$PWD" \
  --builds builds.txt --out prompts.jsonl
```

```
make test-lsp-oracle
RUNE_ORACLE_HOL4=/path/boss.build RUNE_ORACLE_MLTON=/path/mlton.build make test-lsp-oracle-corpora
```

`make test-lsp-oracle` is three targets, one for each run on `rune.build`:
`test-lsp-oracle-walk` (every file open), `test-lsp-oracle-focus` (`--focus
--share`) and `test-lsp-oracle-store` (the store's compile, then `--focus
--store`), the same commands and `--require` lists as when they were one. As one
job they took about 2,300 s of CPU, 550 billion instructions under `--count`, and
passed the job's 3,600 s of wall under make check's load in most runs of November
2026; each alone takes 700 to 900 s of CPU. Each may have a heap of 4 GB, and the
runner counts 4.5 GB for each: a part of the walk was at 4.4 GB on 30 December
2026, where the whole of it had peaked at 3.2 GB in November.

The level campaign runs the walk in eight parts at once, `lsp-oracle/walk/FROM`
(`tests/runner/main.sml`): `--from NAME` compares the checks from the scenario
`NAME` on, `--until NAME` stops before it, and the checks before `--from` are the
kept context's alone, with no fresh context, so that each check compared has the
history it has in the whole walk. Together the parts compare every check the walk
compares; each requires the paths its own scenarios take (the checks before
`--from` count none), and together they require the walk's. A part is two
scenarios, about six checks, each a fresh analysis of the whole build, and takes
120 to 210 s of CPU; the eight together a fifth more than the whole walk, for the
first analysis and the kept checks each repeats. A part's records, the run's
`lsp-oracle/walk-FROM.jsonl`, are the whole walk's (`build/lsp/oracle-rune.jsonl`)
up to its last check, with `same` on the checks it compares. One part runs alone
so:

```
bin/runevm --jit=opt --heap-limit 4294967296 bin/rune-lsp-oracle.rbc --lib "$PWD/lib" --build "$PWD/rune.build" \
  --scenarios tests/lsp/oracle/rune.tsv --out walk.jsonl --from mid-syntax --until leaf-type \
  --require placed,failed
```

`lsp-oracle/alias`, of the level campaign too, is the oracle on the four files of
`oracle/alias`, a line each, over a store that a compile of them makes: what an
alias reaches is moved while the alias's unit is taken from the store
(`oracle/alias.tsv`), and the alias made of another structure while its client's
sidecar in the store is of before.

The focus and store runs are the nightly tier's (`make/test-lsp-oracle-focus`
and `-store`): what they answer is the walk's byte for byte (the testing-time
roadmap's E6), and what they hold beyond it is how the kept context got there,
from another context's units or from the store.

The second is the nightly tier's, and takes hours. `RUNE_ORACLE_HOL4` is HOL4's
`src/boss` closure as one build file, after HOL's filter; `RUNE_ORACLE_MLTON` is
MLton's 606 files, flat. Neither builds in `corpus/`: both go by absolute paths
to a copy. The build roadmap's drafts hold the scripts that made them
(`results/E9/hol-tree.py`, `results/E20/mlton/make-build.sh`). The edits' texts
are in `oracle/hol4.tsv` and `oracle/mlton.tsv`, and a run stops on one that is
no longer there.

`bin/rune-lsp-replay` measures the same through the real server, from the
client's side: the first check, then comments at the end of a file and body edits,
each followed by a pull of diagnostics and a hover. `--limit KIND SECONDS` fails a
run whose p95 of a kind is over it. `RUNE_LSP_DEADLINE_SECONDS` sets how long a
worker may report no progress, 30 seconds.

```
bin/runevm bin/rune-lsp-replay.rbc VM SERVER ROOT LIB BUILD SOURCE OUT.json LINE CHARACTER \
  --comments 20 --body 5 OLD NEW
```

## The scale target

`docs/language-server.md`, *The scale target*, states it; three tiers hold it on
generated trees. `bin/rune-lsp-fixture` (`tools/lsp/fixture.sml`) makes a tree of
libraries and programs shaped by what was measured on Rune, MLton and HOL4, one
tree for a seed; `--no-text` writes the build files alone. A program names its
libraries under the tree's `rune.workspace` (`libraries NAME`; they have no
header, so they are transitive), and `apps/all.build` has every library's files
as its own, the whole tree in one context.
`bin/rune-lsp-plan-bench` (`tools/lsp/plan-bench.sml`) plans a file's check
through the worker's own plan, every build a target, cold and then after each
kind of change; `--events` tells the worker of each change by a file event, as a
client that watches does, `--reads` fails a plan that reads a build outside the
changed set or misses its memo where nothing it read changed, `--limit MS` one
whose median is over it. `bin/rune-lsp-oracle --per-line BYTES --clients
--cold-limit SECONDS` fails a run in which more than BYTES a line lives after a
check, a check after an edit elaborates a unit but the edited one and those whose
usages broke, or the first check is slower.

```
make test-lsp-scale          # the tag check: reads, memo, heap, clients, bytes a line
make test-lsp-scale-times    # tag measure, alone: 200 ms, 250 ms, 50 ms, a cold start
make test-lsp-scale-oracle   # nightly: kept against fresh on every unit, 100k lines
```

The trees are `build/lsp/scale/plan` (`--lines 10000000 --files 100000 --builds
1000 --domains 32 --no-text`) and `build/lsp/scale/f100k` (`--lines 100000
--files 1000 --builds 10`), its store made at each run by a compile at `-O0`;
the one store is all three targets', so `bin/rune-test` keeps `test-lsp-scale`
and `test-lsp-scale-oracle` apart in the pool `lsp-scale` (the times run alone). The
edits are `oracle/scale.tsv`'s, on `f100k`'s seed; another seed or a change to
the generator needs their texts checked.

## Document and workspace foundations (M3)

`make test-lsp` checks document lifetimes, atomic sequential edits,
synchronization recovery, resource limits, save payloads, independent
randomized edits, project discovery/context selection, scoped requests,
watcher balance and stdio transcripts. Portable position/URI cases are
also `tests/lib/lsp/position.sml` and `uri.sml`; native host entries run
the same sources.

The independent edit oracle treats UTF-8 scalar/newline atoms as a list;
it computes positions and expected text without using the index under
test. Tests distinguish scalar boundaries from grapheme clusters and
exercise BOMs, mixed line endings, supplementary characters, parent arcs,
Windows drives/UNC and percent-encoded WTF-8 filename bytes.

The paired position-index benchmark includes text replacement and index
work, with hashes/oracles outside timing:

```
make bin/rune-lsp-documents-bench.rbc
bin/runevm --jit=off bin/rune-lsp-documents-bench.rbc \
  --out /tmp/runelsp-document-results --repetitions 20 --warmup 3 \
  --machine "record CPU, operating system and available processors"
```

Use a fresh output directory. `samples.jsonl` contains one cold-index
sample per named fixture and paired full-index/incremental-edit samples;
warmups are excluded and pair order alternates. `complete.json` is written
only after validation succeeds and records fixture hashes, compiler/VM
identities, commands' repetition settings and machine description. These
measure document indexing, not incremental parsing or resident semantics.
The [M3 ledger](baseline/2026-10-22-documents.json) records the initial Linux
distribution, source/observer hashes and archived raw samples.

## Separate editor syntax (M4)

```
make test-lsp-syntax
make bin/rune-lsp-syntax-bench.rbc
bin/runevm --jit=off --heap-limit 536870912 bin/rune-lsp-syntax-bench.rbc \
  --out /tmp/runelsp-syntax-results --repetitions 20 --warmup 3 \
  --machine "record CPU, operating system and available processors"
```

The public `CompilerApi.Syntax` tests also run on native compiler hosts.
The private differential suite compares full constructor/scalar/span
structure with fresh batch parsing, using accepted and rejected language
fixtures, frontend sources, deletions and randomized edit/undo sequences.
It checks fixities, lossless bytes and topdec boundaries separately.

The [initial syntax ledger](baseline/2026-10-22-syntax-initial.json) includes
lexing, compiler ownership setup and complete AST conversion. Larger
fixtures do not pass the sharing threshold: keep the parser separate.
These EOF-newline samples are an initial comparison, not representative
edit-trace or release performance acceptance.

## Analysis and worker foundations (M5)

`make test-lsp-analysis` runs the public snapshot/checkpoint, cancellation,
binding, generative-type, library and project-scope checks in the
interpreter and JIT. It also compares inferred types with fresh batch
compiler queries. The same public tests run on all native SML hosts.
[The analysis contract](../../docs/compiler-analysis.md) describes current
recovery limits and the source/context ownership rules.

`make test-lsp-worker` tests private binary framing, arbitrary native
filename bytes, backpressure, independent input readiness, process-group
cancellation and truncated output. Its process test can also run under
the native Windows VM:

```
bin/runevm.exe bin/rune-lsp-worker-process-tests.rbc \
  bin/runevm.exe bin/rune-lsp-worker-echo.rbc
```

The worker transport is private and reuses Content-Length framing. LSP
messages remain UTF-8 JSON. Internal byte strings preserve WTF-8 paths
and malformed disk-source bytes until the compiler reports them.

## Semantic stdio transcripts (M5-M8)

`make test-lsp` also runs the production server through an independent
interactive client. The semantic cases cover push/pull/workspace reports,
refresh and partial progress, cancellation, stale requests, native project
paths, navigation, symbols and lexical completion/resolve. Compiler scope
tests cover shadowing, hidden members, whitespace, unfinished local
expressions, typed record labels, named call arguments and queries after
closing their original contexts or deleting the original library.
Feature transcripts also verify UTF-16 signature labels, expanded invocation
snippets, inline constructor patterns, captured documentation, namespace
filtering and legacy-client fallback.

After building the bytecode, run the same production transcripts natively
on Windows from this directory:

```
bin/runevm.exe bin/rune-lsp-semantic-tests.rbc bin/runevm.exe bin/runelsp.rbc
```

Keep the server payload beside its VM: worker startup locates the VM in
the payload directory. Passing tests record only this feature cohort;
they do not stand in for full roadmap or performance acceptance.

## Frontend baseline (M1)

```
make lsp-bench
make test-lsp-bench
bin/rune-lsp-bench --out tests/out/lsp-baseline --repetitions 20 --warmup 3
bin/rune-lsp-bench --out tests/out/lsp-with-prototype --service bin/rune --repetitions 20 --warmup 3
```

`RUNE=bin/rune-mlton` selects the faster native compiler while developing
the harness, where MLton is installed (`make hosts HOSTS=mlton`). The harness itself runs on Rune's VM. Every output directory
must be new: existing evidence is never replaced. A failure returns a
nonzero status, preserves diagnostic artifacts and publishes no successful
measurement summary. `--service` uses the existing newline JSON-RPC
compiler prototype, not an LSP server; it owns a private unit-cache path
and verifies actual diagnostics and `answer : int` hover responses.
Use the self-hosted `bin/rune` for that prototype: the current native-host
entry points call the batch driver and do not implement `--serve`.

`fixtures/manifest.json` has schema version 1. Each fixture specifies its
name, source mode and expected parser acceptance, and either ordered files
(relative to the manifest) or a generated declaration count. Optional
edits specify half-open byte ranges against the preceding decoded revision,
replacement text and expected acceptance. This is a parser/edit baseline;
acceptance does not assert that an unbound source fragment typechecks.

Results contain:

* `fixtures.jsonl`: source SHA-256, decoded byte counts, verdicts, token
  hashes, declaration counts and a supplementary AST debugging hash.
  That debug hash is not a structural AST equivalence proof.
* `samples.jsonl`: per-source edit, lex and parse timings, with revision,
  measured repetition, CPU time and allocation-counter deltas. Warmup and
  source/hash verification are outside the timed work. Counter deltas
  include the measurement observer's small allocation cost.
* `summary.json`: nearest-rank p50/p95/p99 for each source and phase.
  Twenty repetitions provide an initial distribution; the parser-sharing
  gate also requires enough trace edits and confidence intervals.
* `metadata.json`: compiler version/identity, harness and VM hashes,
  platform, processor count, VM options and heap observations.
* `retention.jsonl`: a separate replay pass with full collections before
  and after each cycle. It records live/heap bytes without inserting
  forced collections into the headline timings. `--retention-cycles N`
  controls this pass (three by default).
* With `--service`, `prototype-service.jsonl` records startup/initialize,
  the first check using a private cache, repeated diagnostics/hover, and
  waited-process resource usage. Each measured process has its own cache,
  configured warmup cycles and one measured diagnostics/hover pair; process
  repetition IDs keep these independent runs paired. Server stderr is
  retained in the corresponding `prototype-N` directory.

The fixtures include malformed input, comments/string gaps, ordered fixity,
edit/undo traces, 10,000 generated declarations and the compiler frontend.
The arithmetic oracle independently interprets infix trees and catches a
planted reuse of the old fixity environment. Command-level tests reject a
planted wrong verdict, verify phase/warmup counts and protect existing
result directories. These establish the baseline harness; incremental
syntax and compiler-session correctness have their own later milestones.

Retain raw measurements under `tests/out` or the benchmark-results archive,
with compact versioned ledgers identifying commands, fixtures, machine and
source revisions. Measurements of unavailable future features remain
unrecorded until those features exist. A Linux baseline does not establish
native Windows behavior or the less-than-10% parser-sharing condition.

The initial Linux measurements, source hashes, observer hashes and proposed
release budgets are in [the initial ledger](baseline/2026-10-22-initial.json).

## Protocol acceptance (M2)

```
make test-lsp-protocol
make check-lsp-protocol
```

The wire client in `protocol-tests.sml` assembles and reads its own frames,
independently of the production framing/envelope codecs. It tests minimal
and modern capabilities, progress, lifecycle, IDs across the full signed
32-bit range, malformed requests/notifications/responses, size limits,
truncation, tracing and interactive stdio without EOF. Portable value,
capability and request-ownership cases also run as `tests/lib/lsp` on the
native hosts. Both protocol acceptance and baseline-producer acceptance
are registered in the repository's normal check tier.

The semantic transcripts cover inferred pattern type hints, negotiated tooltip
resolution, all position encodings, visible ranges, stale/forged metadata,
refresh and explicit response limits. The large hint fixture is checked before
testing its limit; it is never executed. `worker-analysis-tests.sml` terminates
and starts an actual worker, checks that view IDs cannot repeat, and rejects an
old view reference in the new process. The original worker fails both restart
assertions. `service-tests.sml` also verifies that malformed hint metadata does
not retain a completed request ID.

The compiler-owned frozen queries run on the supported hosts with:

```
bin/rune-test run -j 2 'lib-hosts/*/compiler.analysis'
```

For native Windows transcripts, stage each width's VM beside `runelsp.rbc`
under the filename `runevm.exe`, and launch the client with that VM and server
path. The server derives its worker VM from this directory; a 32-bit front end
alone does not establish 32-bit worker coverage. Keep server, worker and client
payloads frozen while each native cohort runs.

Build-link transcripts compare each resolved file URI's native file ID with the
actual source/build/library/directory target. They cover Unicode and spaces,
unknown variables, tooltip negotiation, missing targets, modified ranges,
source/context changes and reordered JSON objects. Separate fixtures exceed the
link count and byte limits; an ordinary SML string never creates a guessed link.

The [framing ledger](baseline/2026-10-22-framing.json) records paired
comparisons with the earlier decoder in the same VM. Its archive contains
the original signature/implementation with only their names changed, the
observer bytecode and VM, and all raw samples. To rerun from that archive:

```
bin/rune --library jsonrpc --library json PATH/old-framing.sml tests/lsp/framing-performance.sml -o tests/out/framing-performance.rbc
bin/runevm tests/out/framing-performance.rbc
```

The observer alternates candidate order, performs collection outside timed
work, and verifies decoded message bytes after each measurement. Its byte,
64-byte and 4096-byte chunks exercise the actual framing path; these are
not compiler/query or parser-sharing measurements.

Separate repository test-runner invocations share a history file by
default. Run those invocations serially, or supply different `--history`
paths; simultaneous default-history writes can race on its temporary
file. The standalone LSP transcript programs do not write that history.
