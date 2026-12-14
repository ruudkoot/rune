# Testing

How Rune's tests decide, without a human, that a run was right: the three
oracles the suites use, what a program's input is (more than the words on
its command line), and the rules a harness follows so that two runs it
compares differ only where the code differs. The evidence here was gathered
while the heap-layout roadmap was written, when an instrumented VM had to
report the same counts as the stock one on more than sixty programs and every mismatch
had to be explained.

Neighbouring pages: [building.md](building.md) lists the suites and the
`make` targets that run them; [runtime.md](runtime.md), *The same run
twice*, states what `--count` promises; [performance.md](performance.md)
is the budgets and the timing method; the roadmap
[plans/heap-layout.md](plans/heap-layout.md), *Testing a layout change*,
is what a change to the layout of values or objects has to pass;
*Measuring a collector* below is how a new collector is scored against
today's.

## Writing a test

A test written in Standard ML is a suite on `lib/test/unit`
([lib/test/unit](lib/test/unit/README.md); the roadmap
[plans/unit-testing.md](plans/unit-testing.md)): a tree of named tests,
`Test.describe "json" [Test.it "decode" (fn () => ...), ...]`, whose checks
(`Expect.that`, `Expect.eq`, `Expect.raises`) are soft, and a program
`Main (struct val name = "json" val tests = ... end)`. The program prints
`PASS path` or `FAIL path` with the failed checks for each test and a
`SUMMARY` line, and fails when a test failed. `--list` lists the tests
without running them, `--filter` selects (`lib/* & !tag:slow`), `--after`
goes on after a test, and `--events FILE` writes a JSON line as each test
starts and ends. The library builds on every host compiler, so the same
suite runs in `make test-lib` and `make test-lib-hosts`.

`make test-lib-hosts` runs the tier `test-lib-hosts`: twenty-four programs on
each of six native hosts (`lib-hosts/HOST/PROGRAM`), a shared C known-answer
reference, and a stale-deviation check per host. Filter a single host with
`bin/rune-test run 'lib-hosts/mlton/*'`, or a program with
`bin/rune-test run 'lib-hosts/*/random.kat'`. The native compilers come
from `RUNE_HOSTS` and the `MLTON`, `SMLNJ`, `SMLNJ32`, `SMLNJ_DEV`, `POLY`
and `MLKIT` overrides, with `MLKIT_LIB` for its Basis. The doctor probes
these executables separately from Rune's host builds. A program has 600
seconds per build or run (`LIB_HOST_TIMEOUT`), 2 GiB per child and 64 MiB per output file; the
scheduler budgets 2 GiB per job. Build directories are private, while
programs run in the repository root to read their fixtures. The same
`tests/lib/deviations.txt` explains host failures and rejects stale lines.
MLKit writes its cache beside the sources, so its builds share the
`matrix` pool with the Basis matrix; other native hosts can run beside it.
A child that leaves a process group behind is killed and fails, even if
it printed `PASS` before it exited.
Poly/ML uses a 2 GiB heap limit and 4 GiB of address space, since its
virtual-memory reservation prevents startup under the smaller bound.

## Running the tests

`make check` is `make check-tools`, which builds every tool a test needs,
and then `bin/rune-test run --tier check`. Every other target that runs a
tier (`make quick`, `make test-stress`, `make test-windows`, ...) names as
its prerequisites what that tier's tests run -- the runner's tools, the
VMs, the builds of other machines -- so that it runs alone in a tree where
nothing else was built: a tool it does not build makes a test fail with
`not found` (exit 127 from a shell, 126 from a tool of the runner) where
`make check` passes, or skips one whose capability's probe runs it
(`bin/rune-windows directory`). `bin/rune-test` is the runner
(`lib/test/runner`, [lib/test/runner](lib/test/runner/README.md)),
compiled by `bin/rune` from its inventory, `tests/runner/*.sml`, and run on
`bin/runevm`. Its tests are trees of commands: each runs as a process in a
group of its own, in a directory of its own under the run's directory
`tests/out/r/STAMP` or in the one it names, with its output and errors in
files, its signals at their defaults, a timeout (TERM, then KILL), a cap
on its output and 16 GiB of address space, so that a test that grows
without end stops there and not at the machine's memory (a soft limit,
which a child may lower; none for a sanitizer's job, which reserves
terabytes for its shadow and names `asan`, `msan`, `tsan` or `sanitize`
in its command or environment; `lib/test/runner/supervisor.sml`). A test
that ends and leaves processes behind fails with `LEAK`. The scheduler starts the jobs whose critical path is longest first,
and the ones that failed last time before those; it fits them to the CPUs
and memory of the machine (`-j`, `--mem`; by default its processors less
its load, but at least half of them, and its available memory), keeps
apart the jobs that name one pool, and starts a job only after those it
waits for.

Every compile a test makes is linted at level 2, every pass
([ir.md](ir.md), *Levels*): `bin/rune-test` sets `RUNE_LINT=2` for itself
and its jobs unless it is set already, and the compiler, the REPL and the
compiler library then check what every pass makes as `--lint` does, and
stop at the first breach, which is a bug of the compiler. That includes
the check of the register code (`RegVerify`, at level 1; [ir.md](ir.md),
*The register target*), whose own negative tests are
`register/@regverify-*`: the eleven corruptions its switch
`RUNE_REGVERIFY_INJECT` makes, each refused with its own message;
`register/@call-index` holds tier 2 to testing `CALL`'s function index in a
register it trusts; the link's check of the units' interfaces is held to its refusals by S80 of
`tests/incremental/SCENARIOS.md`, and a compile takes from a cache only
the entries checked at its level (S81; [units.md](units.md), *The cache*);
the check of the stack code's, at level 2, are `stack/@rbccheck-*`, six
corruptions `RUNE_RBCCHECK_INJECT` makes and one at a link of units, each
refused with its own message ([ir.md](ir.md), *The stack target*); and
`AstLint`, the check of the elaborated Core (level 2; [ir.md](ir.md),
*AstLint*), whose are `compiler/astlint-faults`: the twenty corruptions
`RUNE_ASTLINT_FAULT` makes of what it reads.
`RUNE_LINT=1` lints at the boundaries alone, `RUNE_LINT=0` runs only what
is always on, and `RUNE_LINT=` (empty) what each program runs by itself:
level 0 in `rune`, 1 in the REPL and the compiler library. One tier lints
deepest, at level 3, Mid's text read back after every stage: `make
test-ir` (`ir/*`). The budgets (`bin/rune-budget`) count the compiler as
it is shipped, at level 0, and clear `RUNE_LINT` for what they count. A
check never changes what the compiler makes, so that a test linted tests
the compiler a user runs: `levels/*` compiles every program of
`tests/lang` and `tests/perf` to the register bytecode at level 2 and at
level 0, at `-O2` and in units, and fails where the two differ by a byte,
a unit's files and their bases too; `compiler/*` compares a program's
units with `--mid-roundtrip` and without; and `Pass.checkAt` stops a
compile whose check moved a counter of the compiler's names
([ir.md](ir.md), *Options*). Every rule of every lint has a negative
test ([ir.md](ir.md), *Tests*): `faults/STAGE:KIND` (tier `test-ir`)
compiles `tests/compiler/faults.sml` with a fault made on purpose after
the stage (`RUNE_FAULT=STAGE:KIND[@N]`, for the tests alone) and wants that
stage's lint to refuse it with the rule's message, and `compiler/lint-rules`
compiles the compiler's internals with `tests/compiler/lint-rules.sml`,
which gives each rule no fault reaches -- of LambdaLint, MidLint, LowLint,
`midcanon`'s renaming, the guard of the counters, the levels, LowLint's
ways and the invariant of results in globals -- what breaks it, by hand.
The Basis and the compiler library of `lib/cache` are compiled with
`--lint` (`make basis-cache`).

* `bin/rune-test list [FILTER]` lists the tests (`make/*`,
  `tag:check & !runner/*`), and `explain FILTER` shows each one's command,
  directory, CPUs, pools and edges;
* `bin/rune-test run [FILTER] [--tier T]` runs them; `--failed` runs those
  that failed last time and `--keep` keeps the directory of every test;
* `bin/rune-test stats` lists the slowest and the flakiest tests.

The output depends on who reads it. On a terminal, one status line and a
block for each failure as it happens; in a log or to an agent (recognised by
`AI_AGENT`, `CLAUDECODE` and the like), nothing for a test that passes, a
line every 30 seconds, and the same blocks. A block gives the verdict
(`FAIL`, `TIMEOUT`, `CRASH`, `LEAK`, `ERROR`), the reason with the lines of
the output that say what failed, the directory the test's output is kept in
(`tests/out/r/STAMP/failed/PATH`), the command, and the command that runs it
again. The last line begins `RESULT:`. Every run writes its events as JSON
lines (`events.jsonl`), a summary in Markdown (`summary.md`, and GitHub's
page of the job) and every verdict as JUnit's XML (`junit.xml`) in its
directory. The directories of tests that pass are
removed as they end, and the last five completed runs are kept. Retention
leaves active and interrupted runs alone, so concurrent invocations cannot
delete each other's output. A `running` marker becomes `complete` only after
the final reports are closed; interrupted runs need explicit cleanup. The wall time of each
test goes into `build/test-history.tsv`, from which the next run orders its
jobs.

### Tiers, profiles and what changed

A tier or a profile is a tag (`--tier T`, `--profile P`):

| Tag | What it selects |
|---|---|
| `quick` | `tests/lang` and `tests/errors` compiled by `bin/rune-stack` and run on `bin/runevm-stack`, the libraries' suites, the documentation generator's, the canaries, and every test that failed last time or whose verdict has changed between runs (the history; `--informed` adds those to any selection): under a minute (`make quick`) |
| `check` | all of `make check` |
| `test`, `test-heap`, `test-gc`, `test-all`, `test-native`, `test-register`, `test-register-jit` | the ways of `tests/lang` of that make target |
| `vm` | `make test-register-asan`, `test-stress`, `test-windows` and `test-portability`, for a change to `runtime/register` or the VMs |
| `layout` | `tests/lang` in `test-heap`'s ways, `make test-heap-steps` and `check-layouts`, for the heap, the headers and the emitters |
| `library` | `make matrix-quick` and `test-lib-hosts`, for a library |
| `windows`, `portability` | `make test-windows`, `test-portability` |
| `docs` | `make check-docs` and `test-doc` |
| `nightly` | what `make check` does not run: the profiles' extras, the VMs of other machines, every configuration of the matrix, native code under stress and the sanitizers; once a day in CI (`.github/workflows/nightly.yml`) |
| `hs` | rhc's tests (*rhc's tests* below): its programs, round trips and conformance table, and the runner's own checks of that machinery |

The profiles `vm` and `library` hold what `make check` does not run; the
others are parts of it, to run alone while iterating.

`runner/check-requirements` guards the portable tier against native Windows
requirements, retains the Windows installer's platform selections, and
keeps the independent notebook peers in `check`. A private Python fixture
also verifies that `doctor` rejects missing notebook modules before a suite
starts.

`--affected` keeps the tests that cover what changed since `HEAD`
(`--since REV`, `--changed FILE`): each group of tests names the paths it
covers (`covers:GLOB`, in `tests/runner/*.sml`). Compiler, runtime, Basis,
runner-library, Makefile, build/generation-tool and script changes select every
test in the requested tier. These broad inputs remain broad even where another
group also names a narrower path. An unclassified path also keeps every test;
documentation and individual fixture changes use their explicit coverage.


The programs of `tests/lang` and `tests/errors` are the runner's own tests
(`compile/COMPILER/NAME`, `lang/WAY/NAME`, `errors/COMPILER/NAME`;
`tests/runner/lang.sml`; each program is also checked by `bin/rune
--typecheck-only`, `lang/typecheck/NAME` and `errors/typecheck/NAME`, which
must judge it as the compile does -- accepted with its `.cwarn`, refused
with its `.expected` in the first line -- but where a sibling says
otherwise: a `.typecheck-error` beside a program of `tests/lang` that the
check refuses, the text of the first line of what it says, or a
`.typecheck-ok` beside one of `tests/errors` that it accepts, what it says
(nothing, mostly); none is left since functors are compiled once and every
mode types an application alike, [language.md](language.md), *Functors*),
and so are the Basis Library suite's in Rune's four
configurations and the examples of its documentation
(`basis-compile/COMPILER/TEST`, `basis/CONFIG/TEST`, `basis/CONFIG/@stale`,
`basis-examples/NAME`; `tests/runner/basis.sml`) and the laws of its
documentation (`laws-compile/NAME`, `laws/NAME@STRUCTURE`, each under a
watchdog that skips a case that hangs or runs out of memory and goes on;
`tests/runner/laws.sml`), and the differential checks, each program a job
that compares what it compiles and runs across levels, engines, builds and
hosts (`levels/*`, `register/*`, `jit/*`, `units/*`, `units-stack/*`,
`positions/*`, `cross/*`, `reproducible/*`, `bootstrap/*`, and the
generated programs of functors, `functors/*`, below;
`tests/runner/oracles.sml`), and the tools' suites (`ir/*`, `doc/*`, `lib/*`,
`flexrec/*`, `overloading/*`, `compiler/*`, `limits/*`, `gc-log/*`, `colour/*`, and the scenarios of
`tests/deps`, `tests/dynamic`, `tests/buildfile` and `tests/units` as
`scenario/*`; `tests/runner/tools.sml`), and the protocol suites (`repl/*`,
`diagnostics/*`, `serve/*`, `repl-protocol/*`, `dap/*`, `kernel/*`,
`incremental/*`; `tests/runner/protocols.sml`), and rhc's (`hs/*`, *rhc's
tests* below; `tests/runner/hslang.sml`, `tests/runner/hsroundtrip.sml`,
`tests/runner/hsconformance.sml`). Scenario and protocol policy
is Standard ML. Heap, benchmark, native, terminal and low-level checks also
have individual SML jobs. Make builds prerequisites; the three retained
compatibility jobs for generated docs, benchmark coverage and ISA checks
invoke SML tools. Jobs declare shared resources and producer dependencies
to the same scheduler. Five
canaries, tests that fail on purpose (an exit with 1, a run past its time,
a crash, a flood of output and a leaked process), pass only when the
runner sees each fault for what it is; they run in every `make check`,
since the runner is built by the compiler it tests.

The completed script migration is recorded by
[the part-two roadmap](plans/unit-testing-part2.md) and
`tests/runner/migration.tsv`: 282 retired files and nineteen retained
bootstrap/setup, installer and independent-oracle/peer exceptions.
`runner/migration-inventory` rejects unassigned
shell/Python/AWK files and invalid retirements; `runner/migration-faults`
plants omissions, duplicates and missing replacements. Both run in `check`
and `quick`. `bin/rune-test migration-baseline DIR` records the source state,
tool identities, callers and tier/profile selections before a migration.

Native generator checks are individual `native/opt/*` and `native/code/*`
cases (`tests/runner/nativechecks.sml`), with producer edges for the programs
they inspect. `bin/runevm-native` is a thin entrypoint to the SML translation
and cache policy in `tests/runner/nativevm.sml`. DWARF, binutils, gdb and lldb
requirements are recorded separately. Stack, register, JIT and native stress
and sanitizer runs use the language suite's way model; select them with
`--tier test-stress`, `test-register-asan`, `test-native-stress` or
`test-native-asan`. The Basis stress selections use the SML matrix controller.

Census, simulator, layout, gcbench and JIT-dump checks are `heap/*` cases
(`tests/runner/heap.sml`). Trace producers publish a successful recipe before
consumers can run; failed producers cancel their consumers. Consistency checks
use unsigned binary readers in SML, including malformed/truncated trace and
JIT records, numeric boundary cases and wrong checksums. Run individual groups
with `--tier test-census`, `check-heapsim`, `check-gcsim`, `check-layouts` or
`check-gcbench`. The standalone commands are
`bin/rune-heap-check heap-trace-check DIR` and
`bin/rune-heap-check heap-validate [--out DIR] WORKLOAD...`; both fail with a
nonzero status. Existing census archives retain their five-setting TSV reports.
Absent/stale standalone archives use `bin/rune-measure census`; the routine
checks also use SML producers. The JIT analysis tool
uses the SML measurement CLI; objdump is the instruction decoder capability.

### Before and after

`make check` before the runner was 32 steps run one after another
(2026-10-11, at `34b2b4c5`); on the runner it is `make check-tools` and one
run of 14,118 tests (2026-10-12). Both ran with 16 processors on this
machine while other work kept about five of them busy, so the CPU and the
processors each run kept busy compare better than the wall times
([plans/unit-testing.md](plans/unit-testing.md), E1 and M15).

| | Before: 32 steps | After: the runner |
|---|---|---|
| Wall time of the tests | 56.4 min | 20.1 min |
| CPU | 12,355 s | 11,879 s |
| Processors it kept busy, on average | 3.65 of 16 | 9.9 of 16 |
| Processors the machine kept busy, on average | 9.1 | 14.9 |

The CPU is about the same; the time went to the 18 steps that ran alone
and to the idle tails of the others. The longest tests now are a program
of `tests/errors` compiled by SML/NJ's build (348 s) and the laws of
`MONO_ARRAY2` on `LargeIntArray2` (292 s). `make check-tools` took another
8.2 minutes, a full rebuild, since a new commit's version is compiled into
the tools; the run before was on a build already made.

## Requirements

The `ffi-runtime` capability reflects `RuneForeign.available()` in the
coordinator VM and gates tests that execute generated native calls. Build
that VM with `FFI=yes` to enable it. It is separate from `libffi`, which
checks development files for independent C ABI oracles. Generator parsing,
publication, host comparisons and Windows CLI checks remain available when
native calls are disabled. An explicit `RUNEVM` override does not redefine
the coordinator's capability. With `FFI=no`, enabled-call jobs omit their
`check` tag because that configured feature is absent; explicit native-call
tiers still name `ffi-runtime` and report an unsupported capability. The
runtime's disabled branch remains in `check` and verifies unavailability.
Strict missing-capability policy stays unchanged.

A test names the capabilities it needs of the machine (`Test.requires`):
`pty`, `python3`, `cc`, `qemu`, `windows`, and each host
(`mlton`, `smlnj-legacy`, `smlnj32`, `smlnj-dev`, `polyml`, `mlkit`), each
a probe and an install hint in `tests/runner/main.sml`, the hints
`scripts/doctor.sh` gives. `bin/rune-test doctor [FILTER]` probes what the
selected tests need and says how to get what is missing. A run skips a test
whose capability is missing, with its hint; the tier `check` (and
`--strict`) fails it instead, since `make check` must be complete.
`RUNE_TEST_WITHOUT=pty,qemu` takes those as missing, to see what a machine
without them gets. `scripts/doctor.sh` keeps its scopes for what must be
there before anything is built.

## Flaky tests

A test that passes and fails with nothing changed is flaky (D17). The
runner gives three ways to find one and two to live with it:

* `bin/rune-test run FILTER --repeat N` runs the selection N times, and
  `--until-fail` until a run fails (at most N times, 100 by default);
  `--under-load` keeps every processor busy beside the runs, which is what
  makes a test that races fail;
* `bin/rune-test stats` lists the tests whose verdict changed most often
  between runs (the history's flips);
* a test known to be flaky is tagged `flaky` in the inventory: when it
  fails it runs once more, and a pass then is `FLAKY`, reported and no
  failure;
* a failing test can be quarantined until a date in
  `tests/runner/quarantine.txt` (`rune-test | PATH | QUARANTINE | until
  YYYY-MM-DD: why`): its failure is `QUARANTINED`, reported and no failure,
  until the date, and fails again after it, so that a quarantine is never
  forgotten.

## Expectations

What a suite expects of its tests in some ways (a host's bug, a program
that native code does not run) is a file of expectations, in one format,
read by `Expectations` in `lib/test/runner`;
`bin/rune-suite skip [--reasons] FILE [WAY]` exposes the skip-only view:

    WAY-GLOB | PATH-GLOB[::LABEL-GLOB] | CATEGORY | reason

A category means one of four things:

| Meaning | Categories | What it does |
|---|---|---|
| strict | `RUNE-DEV`, `HOST-BUG`, `WIDTH`, `SPEC-AMBIGUOUS`, `WINDOWS`, `EMULATED`, `FAILS` | the test must fail there; a pass fails, and a line that matches no failure in a way that ran is stale |
| lenient | `HOST-FLAKY`, `FLAKY` | the test may pass or fail |
| skip | `HOST-ABSENT`, `XC1-NA`, `XC2-NA`, `UNTESTED`, `UNSUPPORTED` | the test is not run, and is reported as skipped with the reason; a line that names no test is stale |
| quarantine | `QUARANTINE`, with `until YYYY-MM-DD:` | the test runs, and its failure fails nothing until the date; after it the line is stale |

The files stay where they are: `tests/opt-skip.txt`, `tests/windows-skip.txt`,
`tests/portability-skip.txt`, `tests/escape-skip.txt`, `tests/external/mlton-skip.txt`,
`tests/lib/deviations.txt` and `tests/cross/deviations.txt` are in this
format, and `make check` holds each to parse and to name programs that
exist (`expectations/*`). `tests/cross/deviations.txt` is check-cross's
(`crossCheck` of `tests/runner/oracles.sml`): `HOST | CHECK | HOST-FLAKY |
reason`, a build of check-cross and the name of a check of `cross/*`, for a
host compiler's fault that comes and goes (SML/NJ's 32-bit collector), since
Rune's sources are not changed for one host ([building.md](building.md)).
Such a build may fail the check, which says so on a line `HOST-FLAKY`, not
a failure, and still compares every other build's bytes; where the build
compiles, its bytes must be the others' as any build's. Only `HOST-FLAKY`
lines are deviations there, and a line that names no build or no check
fails `expectations/cross-deviations`; `runner/cross-deviations` holds the
rules to planted lines.
`tests/basis/deviations.txt` is read by the engine for the Basis suite in
Rune's configurations (`tests/runner/basis.sml`, with run-matrix.sh's rule
that any line explains a failure and a line that explains none is stale),
and by `bin/rune-matrix` for the hosts; `tests/basis/law-skips.txt` (lines of
three fields, of every way) by the engine for the laws
(`tests/runner/laws.sml`).

## rhc's oracles and corpus

rhc, the Haskell 98 compiler of `docs/plans/language/haskell98.md`, is judged against oracles and a corpus that
stay outside the tree (M3, D52). The corpus's licences, its manifests and its compat layer are
`tests/hs/corpus/` (README.md there): the programs are read through `RUNE_HS_CORPUS`, a directory holding the trees
that `tests/hs/corpus/trees.tsv` pins, but for the 188 of D56's set, vendored in `tests/hs/corpus/vendored/` under
a notice each, the nearest `LICENSE` or `PROVENANCE` above them: 45 with their trees' licence files (GHC's
testsuite's BSD-3, jhc's MIT), and 143 that no licence covers with a `PROVENANCE` written here (their upstream and
commit, the upstream paths, the authors and origin their headers name, what notice there is, and the date). The
owner's rules: code not under CC0 lands with its licence beside it, and code under no licence with a `PROVENANCE`
beside it. The oracles are GHC 9.4.7 with
a strict shim, Hugs, nhc98 and MicroHs (`tests/hs/oracles/README.md`: each oracle's variable, pin and recipe, and
the shims, which the run builds). The family is `tests/runner/hssource.sml`, `hscorpus.sml`, `hsoracles.sml` and
`hschecks.sml`:

- `hs-oracles/ORACLE/conformance`, `judge-SET`, `run-SET` and `@stale`, in the tier `nightly`, each requiring its
  oracle's capability (`hs-ghc`, `hs-hugs`, `hs-nhc98`, `hs-microhs`) and `hs-corpus`: they reproduce E7's 82
  conformance tests against what their suites expect, and E8's verdicts and run set against what E8 recorded. A
  difference is a failure unless a line of `tests/hs/oracles.txt` explains it, in the format of *Expectations*
  with the outcome first in its reason (`hugs | conformance98/layout/do::conformance | HOST-BUG | reject: R56:
  ...`); `@stale` fails a line that explains no failure of a job that ran. A disagreement on a conformance test
  cites its reading of the Report (`tests/hs/readings.md` from R55). `hs-oracles/rhc/conformance` and its
  `@stale`, needing `rhc` and `hs-corpus`, judge rhc on the same 82 the same way (a module but Main checked with
  `--typecheck-only`, a program compiled and run on the register VM), its lines of way `rhc` (G2's line
  "conformance98 green, or each failure a recorded reading").
- `hs-corpus/data`, `source` and `faults`, in `check`: the data is whole and agrees with itself and with
  `oracles.txt`, nothing lands under `tests/hs/corpus/` but its data, each of E7's hard cases has a reading, the
  source rewrites do what E8's did on planted text, and the harness fails where it must on fake oracles.

A job is also a command: `bin/rune-test hs-oracle conformance hugs`, `hs-oracle judge ghc nofib-2019`,
`hs-oracle run nhc98 jhc`, `hs-oracle stale ghc`, `hs-oracle ghc-shim`; `RUNE_HS_OUT` moves their output from the
run's directory.

rhc goes through the same corpus (`tests/runner/hsrhccorpus.sml`, `hslazyports.sml`), in the tier `nightly`:

- `hs-rhc-corpus/m13-SET` and `rest-SET`, needing `rhc` and `hs-corpus`: each program of
  `tests/hs/corpus/accept.tsv`, prepared in the variants the oracles judge it in and last under D35's
  `--dotted-names`, through `bin/rhc --typecheck-only`, which stops after names and fixity until M13 lands and then
  checks types.
  `m13-SET` are the rows of M13's done-when, both judges accepting and nothing needed (815 in all, in `h98`);
  `rest-SET` the others. A program both judges accept and rhc refuses is a finding: it fails its job unless a
  line of `tests/hs/rhc-corpus.txt` names its cause, in the format of *Expectations* with the outcome first
  (`rhc | ghc/should_compile/x::check | RUNE-DEV | reject: ...`); what rhc says of a program the judges do not
  both accept is kept in the job's results and judged by nothing. `@stale` fails a line that explains no
  refusal of a job that ran.
- `hs-lazy-ports/PORT`, needing `rhc` and `rhc-compiles` (which compiles and runs hello, so held until rhc
  compiles): the Haskell beside each `-lazy` port of `examples/benchmarks` that `tests/hs/lazy-ports.tsv` marks
  `ready` (GHC prints nofib's fixture in fast mode, and its imports reach the Report), prepared as the corpus is
  (or in the variant the manifest records, sphere-lazy's `harness`, its hash over `Integer` as the compat layer's,
  by the lead's ruling 54), compiled by rhc and run on `bin/runevm` with nofib's arguments and input, against nofib's output, the fixture
  the SML port is validated against. The manifest says why each other port is held; a finding is a line of
  `tests/hs/rhc-corpus.txt` (`rhc | lazy/PORT::run | ...`).
- `hs-corpus-run/ID` (D56, B): each of D56's 188 compiled by rhc once for each target, the stack bytecode for `test`
  and the register one for `register` and `register-opt` (the lead's ruling 52; refused, in E8's variant, then
  rewritten, then under `--dotted-names`, D35's flag for the corpus), and run in D56's three ways, its output E8's
  expected one (the same, the same words, or numbers equal to about five digits) and its status 0; all 188 vendored
  and in `check`, but those `tests/hs/corpus-nightly.txt` names, whose run is over D56's second in a way of `check`
  (the lead's ruling 47), `nightly`; held while the row `prog.main.value` is Planned. Each step's wall time is kept
  beside the logs (`LOG.times`). A program both judges ran right (GHC's and Hugs's outputs E8's) that rhc refuses
  (`compile`), ends otherwise (`exit`) or prints otherwise (`diff`) is a finding, and fails its job unless a line of
  `tests/hs/rhc-corpus.txt` gives its cause (`rhc | ID::run | CATEGORY | OUTCOME: ...`); what it does where the
  judges do not both run it right is kept in the results. Nightly, `hs-corpus-run/sestoft/ID` compiles each program
  whose run in the Report's order no line explains with its matches as Sestoft's decision trees (`--match=sestoft`),
  runs it on the register VM and holds it to the same judge, its label `sestoft` (the lead's ruling 59,
  `tr.case.obligation`). Nightly too, `hs-corpus-run/levels/ID` compiles each program of the run set's two nofib
  trees that GHC -O0 ran right (E8: 56 and 82) at rhc's `-O0` and `-O2` and holds both runs on the register VM to
  E8's output, its label `levels` (G2's line on the clean nofib programs). `hs-corpus-run/@stale` (and
  `@stale-nightly`) fails a line that explains no failure of a job that ran. `hs-rhc-corpus/vendored-SET`, in
  `check`, a job a set, puts the 45 under a `LICENSE` through `--typecheck-only` as the nightly jobs above put the
  whole corpus, and `hs-rhc-corpus/provenance-SET`, nightly, the 143 under a `PROVENANCE` (ruling 46: D56 puts the
  188's runs in `check`, not a names job, and the nightly jobs above check the 143 too). `hs-corpus/vendored`
  (nightly, with the trees) holds `tests/hs/corpus/vendored/` to the trees' bytes at their commits, and
  `hs-corpus/data` to the vendored programs' files and notices and nothing more: it refuses a file with no `LICENSE`
  or `PROVENANCE` beside it or above it, or under another notice than its row of `licences.tsv` names, and a
  `PROVENANCE` that does not name its tree's upstream and commit or quote the owner's rule. `bin/rune-test
  hs-corpus-vendor` makes it again from the trees, leaving each `PROVENANCE` as written.
- `hs-corpus/faults` holds the first to a fake rhc. Commands: `bin/rune-test hs-rhc-corpus m13 ghc-legacy`,
  `hs-rhc-corpus stale`, `hs-lazy-ports calendar-lazy`; `RUNE_HS_RHC`, `RUNE_HS_RUNEVM`, `RUNE_HS_RHC_TXT` and
  `RUNE_HS_LAZY_PORTS` stand in other tools and files.

### rhc's Haskell 2010 oracles and corpus

The judges of rhc's 2010 mode and their corpus (the haskell2010 roadmap's M2, D39, D40): GHC 9.4.7 over a shim of the
2010 Report's library (g10), GHC's own Haskell2010 over base (gbase), GHC's default language with each file's
pragmas (gext), MicroHs, Hugs and nhc98, as E8 asked them, on E8's 3,217 candidates in seven sets
(`tests/hs/oracles/README.md`, *The 2010 oracles*; `tests/hs2010/corpus/README.md`). The candidates are read through
`RUNE_HS_CORPUS` (the 98 corpus's trees, with GHC's nofib submodule and MicroHs's tree) and `RUNE_HS_HACKAGE` (the
unpacked packages of `tests/hs2010/corpus/hackage.tsv`), and pass the untrusted-code filter before any compiler sees
them (`tests/runner/hsfilter.sml`: Template Haskell, quasi-quotes, CPP, `capi` and options that name a
preprocessor, a plugin or an option file keep a candidate out; ANN, INCLUDE and OPTIONS pragmas are blanked in every
copy; by D40's B the CPP rule is a switch, `HsFilter.cppAdmitted`, which M20 turns to admit CPP without `#include`).
The family is `tests/runner/hsfilter.sml` and `hsoracles2010.sml`:

- `hs-oracles2010/ORACLE/judge-SET`, `probes`, `run` and `@stale`, with `@ghc2010-shim` and `@mhs2010-cache` first,
  in the tier `nightly`, each needing its oracle's capability and its set's trees (`hs2010-corpus`, `hs-corpus`,
  `hs-hackage`): they reproduce E8's verdict of each candidate in each oracle it asked (label `h10`, gext's `h10ext`),
  the 23 probes of g10's limits held to the Report (`h10probe`), and the run tier held to E8's record (`h10run`). A
  difference is a failure unless a line of `tests/hs/oracles.txt` explains it, its reason beginning with the outcome
  (`g10 | limits/L04_show_record::h10probe | HOST-BUG | output: ...`); `@stale` fails a line that explains no failure
  of a job that ran. Their output is under `RUNE_HS2010_OUT` (the run's `hs-oracles2010/` if unset).
  With D40's switch on (M20), `judge-SET` asks g10, gbase and gext of the 91 candidates it admits among the set's,
  with `-XCPP` under rhc's macros, held to `tests/hs2010/corpus/cpp-admitted.tsv`, and asks the other oracles of
  none of them; `hs-oracle2010 judge-cpp ORACLE` asks of the 91 alone, the switch on whatever the filter's is.
- `hs2010-corpus/data` (in `check` and `quick`): the data is whole and agrees with itself, the run tier's licences
  are surveyed and only its 25 new 2010 programs are vendored, under their trees' `LICENSE` files, nothing else lands
  under `tests/hs2010/corpus/`, and the 2010 lines of `tests/hs/oracles.txt` agree with the record, every departure
  E8 recorded on a probe among them. `hs2010-corpus/faults` (in `check`): the filter on planted text, the switch's
  two ways and a cabal file's `-optP` flags, and the filter before a fake GHC, which must see no Template Haskell, no
  `#include` and no ANN pragma, and with the switch on sees a candidate CPP admits under `-XCPP` and rhc's macros and
  none whose text would have its cpp read a file. Nightly, `hs2010-corpus/filter` runs the filter over the trees and
  holds it to E8's 167 and `cpp-admitted.tsv` to the candidates the switch admits, `hs2010-corpus/vendored` holds
  the vendored programs to the trees' bytes, and `hs2010-corpus/cpp-samples` holds rhc's CPP to `ghc -cpp -E` line
  by line on E3's sixteen samples, but at the lines `tests/hs2010/corpus/cpp-samples.tsv` names (M20).

A job is also a command: `bin/rune-test hs-oracle2010 judge g10 ghc-h2010`, `hs-oracle2010 probes hugs`,
`hs-oracle2010 run gbase`, `hs-oracle2010 stale g10`, `hs-oracle2010 ghc-shim`, `hs-oracle2010 mhs-cache`; and
`hs-oracle2010 judge-cpp g10` is a command alone;
`RUNE_HS_ONLY` narrows a job to the candidates its glob names.

## Generated functor programs

`bin/rune-functor-gen` (`tests/runner/functorgen.sml`) draws programs of
the module language's hard shapes, with `lib/test/property`, and holds the
compiler to one property: a program prints the same compiled whole and in
units (`--units --no-cache`), at `-O0`, where every application is a call
of its functor's function, and from `-O1`, where the expansion gives
applications their copies back (always under `--lint`); `--units --whole`
makes the whole compile's bytes (S42 of
[plans/functors-units.md](plans/functors-units.md)); and so it does with
some of its functors marked to be inlined (`inline functor` in a build
file the runner writes beside the units), and under a small
`--functor-budget`, which leaves some applications calls. A program's units
are its files: a prelude of signatures and leaf structures, its functors (a
unit each, or several to one), its applications and its prints, so that a
functor is declared in one unit and applied in another, or in its own.

The shapes, each a part of the generator drawn at random and combined:
functors applied in functors' bodies, to a depth of four, to the parameter,
an adapter or a literal of it, a structure of the top level, an inner
instance or another application, the instances shown, hidden or partly
hidden by the result signature, in `local` or opened; datatypes in bodies
over the parameter's types -- plain, mutually recursive with a member
hidden, with `withtype`, polymorphic, local, replicated from the parameter's
datatype spec -- with constructors of tuples, records, parameter types,
functions and reals; leaf structures whose type is of every layout; `type`,
`eqtype` and datatype specs (matched by a datatype whose constructors are in
another order), `where type`, `sharing`, the derived forms of parameters and
none, opaque and transparent ascription, named signatures; polymorphic
values and type constructors in parameters and results, equality on the
parameter's and the body's types, `''a`, a polymorphic datatype spec;
exceptions in bodies (each application's its own, or the parameter's or an
inner instance's again), refs and effects (each application runs them once,
in order), refs, arrays and vectors of the parameter's types and the body's,
declarations of a body that branch, bind a refutable pattern or close over
the parameter's values, substructures in parameters and results. What a
program prints makes each visible: every instance's results, matches on
constructors (an alias's values matched by the constructors of what it
names, and a replicated datatype's by its argument's), exceptions handled
across instances (two applications of one functor among them), counts and
equalities. A program is a plan of choices made well typed by construction
(an argument that does not match a parameter falls back to a literal that
does), so a failure the property finds is shrunk to a small program.

`functors/@generated` runs 16 programs from seed 1, a minute or two;
`functors/@regressions` runs each program of `tests/functors` (in the form
`bin/rune-functor-gen show` prints: each unit after a line `(* unit FILE
*)`, and a last line of the modes' options) in every mode.
`tests/functors/known.txt` lists the failures found and not yet fixed, a
line each: a mode, a text of the failure's message, and why. A failure a
line covers is counted and passes, in both jobs (a mode the lint refuses so
is held to the rest of the property at `-O0`); and each line must be met
by a program of `tests/functors`, so that once the compiler is fixed the
line is stale and goes. A failure one file shows is a program of
`tests/lang` too, with its `.expected` from `-O0`, and its failing tests
in `tests/runner/quarantine.txt` until fixed.

By hand, longer: `bin/rune-functor-gen check --seed S --seeds K --count N
--known tests/functors/known.txt --rune bin/rune-mlton --out DIR` runs K
runs of N programs from the seeds S on (`bin/rune-mlton`, MLton's build of
the compiler, makes the same bytes about three times as fast). Each failure
is shrunk and kept in `DIR/failures/seedS-caseN`: its units, `program.sml`
(which `bin/rune-functor-gen run FILE` runs again) and `modes.txt`, what
each mode compiled with and printed; the run goes on with the next seed.
`bin/rune-functor-gen show --seed 0xHEX --size N` prints the program of a
failure's replay token `HEX:N`, as it was drawn.

## rhc's tests

rhc, the Haskell 98 compiler of [plans/language/haskell98.md](plans/language/haskell98.md),
has its programs under `tests/hs`, run by the machinery that runs
`tests/lang` (`tests/runner/lang.sml`): a suite there is a value of the
record `Lang.suite`, which says where its programs are and what their files
end with, who compiles and runs them, and its tags, and `Lang.tree` makes its
jobs. Rune's is `Lang.rune`; rhc's is `HsLang.rhc` (`tests/runner/hslang.sml`).

A compile of rhc's keeps its units in a store, `.rhc` beside the program,
unless `RHC_STORE` is empty ([rhc.md](rhc.md)), and `bin/rune-test` sets
`RHC_STORE` empty for itself and its jobs, so that no test writes a store
in `tests/hs` and every compile of a test's is made from its sources. A job
that tests the store names one of its own, `--store DIR` in its own
directory (`hs/units/*`, `hs/hslint/faults`'s units), or unsets
`RHC_STORE` there (`hs/units/default`, `hs/units/concurrent`).

* **Programs.** A program is a file `NAME.hs` or `NAME.lhs`, or a directory
  `NAME` with a `Main.hs` or `Main.lhs` in it, whose other modules rhc finds
  beside it. Its siblings are named from `NAME` in both cases, beside the
  file or the directory, and are Rune's: `.expected`, `.cargs`, `.args`,
  `.vmargs`, `.stdin`, `.exitcode`, `.stderr`, `.stderr-head`, `.cwarn`,
  and `.typecheck-ok` beside a refused program that `--typecheck-only`
  accepts: a check takes a file as the module it holds, and only a compile
  asks that it be `Main` (the roadmap's D53; `prog.main.name`).
  Every family that runs a program gives each of its runs on a VM its
  `.vmargs`, and each on Core's interpreter, which takes no option of the
  VM's, the depth they give: where they bound the VM's stack
  (`--stack-size BYTES`), `--depth=` a twenty-fourth of BYTES, as deep as
  the register VM's stack could go, a frame taking at least its header's
  three words (`HsLang.depthOf`). So `std.eq.neither_loops`, an endless recursion its
  `.vmargs` stop on the VM, stops on the interpreter too.
  Two programs of one name in a directory (a `.hs` beside a `.lhs`) are a
  failure of `hs/runner/programs`.
* **Three directories.** `tests/hs/lang` holds the programs compiled and
  run, `tests/hs/errors` those refused, with the text of their `.expected`
  in the first line of what rhc says, and `tests/hs/accept` those only
  checked, which `bin/rhc --typecheck-only` accepts saying nothing (or their
  `.cwarn`). The jobs are `hs/compile/COMPILER/NAME`, by `bin/rhc
  --target=stack` (`stack`) and `bin/rhc` (`register`);
  `hs/errors/register/NAME`; `hs/lang/WAY/NAME` in the three ways of the
  roadmap's D56, `test` (`bin/runevm-stack`), `register` (`bin/runevm`) and
  `register-opt` (tier 2); `hs/lang/typecheck/NAME`,
  `hs/errors/typecheck/NAME` and `hs/accept/NAME`. They need the capability
  `rhc` (`bin/rhc`); where there is no program there is no job. With
  `--accept`, the way `register` writes `.expected`. A compile writes
  `NAME/prog.rbc` in the run's directory (`Lang.suite`'s `binary`), so that
  `getProgName`, the bytecode file's base name (the lead's ruling 33), is
  `prog` in every way, as in `hs/jit` and `hs/interp-vm`. `RUNE_HS_RHC_FLAGS`
  gives every compile of the suite options before its own: with `-O2` the
  suite runs at the level of the Core simplifier and Sestoft's trees (D34)
  on both bytecodes.
* **Tiers** (the roadmap's D56, B; the lead's rulings 45, 47 and 48). A program of
  `tests/hs/lang` runs in `check` in the three ways, with its two compiles
  and its check, unless `tests/hs/lang-nightly.txt` names it (a program
  over D56's second in any of the three ways, or whose run on Core's
  interpreter, as `hs/desugar/orders` makes it, is past a minute, with its
  measured time), when all its jobs are `nightly`, in every family; a
  program of `tests/hs2010/lang`, whose tiers are these, is nightly too
  where the list names it (a new 2010 program no row needs in `check`,
  while the 2010 clause tier is near D41's budget);
  `hs/errors/register/NAME` is `check` and `hs/errors/typecheck/NAME`
  `nightly`; `hs/accept/NAME` is `check`. The register way and the refused
  programs are also `quick`. The families that repeat a program
  (`hs/desugar/orders`, `hs/meta`'s relations, `hs/roundtrip/rhc`,
  `hs/interp-vm`, and the shards of `hs/snapshot` and `hs/hslint`) run in
  `check` a fixed sample, one program in `HsLang.sampleOneIn` (16), those
  whose name's FNV-1a hash is 0 modulo it, and never one of
  `lang-nightly.txt`; `nightly`, every program (`tests/runner/hslang.sml`,
  `HsLang.sampled`). The families that are the conformance's evidence,
  each a program of its own, are never sampled (the lead's ruling 52):
  `hs/compile`, `hs/lang`'s ways and checks, `hs/accept`, `hs/errors` and
  the corpus's runs, whose tiers are *rhc's oracles and corpus*'s.
* **What they cover.** `covers:` tags for `tests/hs`, `lib/language/haskell`,
  `src/rhc`, `share/rhc` and `rhc.build`, so that `--affected` runs rhc's
  tests alone for a change there, and everything for a change to the
  compiler, as for any test.
* **The runner's own suite.** The same machinery is held to its work without
  rhc: `hs/runner/...` is a suite of the same kind over `tests/hs/runner`,
  whose compiler and VM are a stub, commands of `bin/rune-test`
  (`hs-stub-compile`, `hs-stub-run`). It compiles and runs a `.hs`, a `.lhs`
  and a program of two modules in a directory, one that exits with a
  status and one that warns, refuses one and checks one. The stub's
  bytecode is what the program's `putStrLn`s print, so a program that the
  runner hands the wrong file prints something else. A stub VM that prints
  nothing must fail every program for its output (`hs/runner/silent/NAME`,
  whose judge is the run's turned round), as the oracle `jit` fails a run
  that prints nothing where it should.
* **The oracle `jit`** (`tests/runner/oracles.sml`) takes the compiler and
  the path a program's siblings are named from (`bin/rune-test jit-one-with
  COMPILER BASE SOURCE`), and runs rhc's programs nightly, interpreted and in
  every mode of the JIT (`hs/jit/NAME`), beside D56's three ways in `check`:
  the same output, instruction counts and standard error, but for a program
  whose path depends on its run, which says so on a line `-- jit: output only:
  REASON` and has its output alone compared (`jit-one-output`; the global
  generator's program, seeded from the clock). In `check`, `hs/selectors`
  holds programs of selectors (D17's C) to it in every mode --
  `tests/hs/selectors/count` and two of `tests/hs/lang` whose counts once
  differed by where the engines collect -- and `hs/selectors/nursery` holds
  count's instructions the same interpreted at five nurseries, so that a
  selector the collector reduced counts as one it did not (D17's count);
  `hs/selectors/generalised` holds that `--selectors=generalised` changes a
  generalised binding's desugaring and the bytecode, and that without it
  the bytecode is `--selectors=monomorphic`'s; and `hs/selectors/shapes`
  that `--selector-shapes=off` marks fewer selectors at Core to Mid and
  changes count's bytecode, the default's being `--selector-shapes=on`'s,
  and that through one store a link with each keeps its own bytecode.

**Round trips** (the roadmap's D28; `tests/runner/hsroundtrip.sml`). On every
file of `tests/hs/lang`, `tests/hs/accept` and `tests/hs/roundtrip`
(`hs/roundtrip/rhc/PATH`, from `tests/hs`, with the explicit print's two tests,
`nightly`, and in `check` (and `quick`) the sample of ruling 47 by the file's
base name; `hs/roundtrip/rhc-printers/PATH` with the implicit and exact
prints', `nightly`):

* the **tree test:** the file printed with explicit braces parses to the
  tree the file does, its locations erased;
* the **token test:** the tokens of that print are the tokens the layout
  algorithm makes of the file, but for empty items (a `;` after `{` or `;`,
  or before `}`) and a trailing comma before `)`. A parser that drops a part
  of the tree prints without it, and the reparse agrees with itself, so the
  tree test passes; only this test sees it;
* both again on the **implicit print**, with layout, since a printer that
  prints only braces never exercises the layout algorithm;
* the **exact test:** the exact print of the file is the file, byte for byte;
* and, where the tool has a generator, the **generated trees:** from a fixed
  seed, each printed tree parses to the tree it was printed from, and goes
  round as a file does (`hs/roundtrip/rhc/@generated`).

A tool is the commands that do these, each given a file and printing to
its standard output: `print`, `implicit`, `exact`, `tokens` (one token a
line, a token of the layout algorithm as `{`, `;` or `}`), `tree` (the tree
as text, locations erased) and `generate SEED COUNT DIR`, which writes
`DIR/gen-K.hs` and its tree `DIR/gen-K.tree`. rhc's are options of `bin/rhc`
(`HsRoundTrip.rhc`), turned on as its driver gains them. A command that
refuses a file, or prints nothing for one that is not empty, fails the
test. The harness is held to its tests by a stub of a toy syntax of words
(`hs-stub-syntax`), which passes on `tests/hs/runner/roundtrip`
(`hs/roundtrip/stub/...`) through the shell as rhc's commands run; with a
fault planted it must fail the test that sees it (`hs/roundtrip/@faults`):
a parser that drops `where`, the token test and not the tree test; a printer
that drops parentheses, the tree test; an exact printer that drops a
comment, the exact test; a tree command that prints nothing; an implicit
printer that swaps two items. `hs/roundtrip/@normalise` holds the
normalisation to examples. The stub's commands run in the runner's process
in those two checks and its generator's, since a command of
`bin/rune-test` starts in about half a second.

**The conformance table** (the roadmap's D53 and D38;
`tests/runner/hsconformance.sml`). `tests/hs/conformance.tsv` has a row for
each clause of the Haskell 98 Report: E9's 3,901, each with its `id`,
`section`, `statement`, `class`, `test` (`accept`, `reject`, `run` or
`none`) and `how`, from a reading of the text that no program has checked
yet, and three columns of rhc's: `status` (`Supported`, `Partial` or
`Planned`, the words of [language.md](language.md)), `reading` (the R
numbers of the readings that concern the row: E9's R1 to R54, which the
roadmap's *What the Report says* cites, and those after, each with its
heading in `tests/hs/readings.md`, where the oracles part from the Report)
and `deviation` (empty, or the program that pins it, `DIR/NAME` from
`tests/hs`). The table lands as data: only errata and
readings edit it, and no script lands to make it (`runner/migration-inventory`).
Its text is the December 2002 Report with the published errata applied
(D38): `tests/hs/errata.tsv` lists the page's 18 errata, each with the rows
it edits (`rows`), those it adds (`adds`) and, where it touches none, why.
A program of `tests/hs/lang`, `tests/hs/accept` or `tests/hs/errors` names
the row of its name's id, the part before its first `_`, as a program of
`tests/lang` does, and on its first line, `-- rows: ID ...`, the further
rows it covers (a production's rows, a definition's), the readings it pins
(`R2`) and `deviation` where it pins one. Each direction is a failure of
`hs/conformance/table`:

1. a row whose test is `accept`, `reject` or `run` and that is not
   `Planned` has a program of its class that names it: `tests/hs/accept` or
   `tests/hs/lang` for `accept`, `tests/hs/lang` for `run`,
   `tests/hs/errors` for `reject`; or, where it deviates, its pin, which is
   of the other class (a row the Report accepts and rhc refuses, R1's);
2. what a program names is a row, of a test its directory serves, but the
   row whose deviation it pins;
3. a row whose test is `none` says why in `how`;
4. a row with a reading, once it is not `Planned`, has a program that names
   it and pins each of its readings, and a program pins only the readings of
   the rows it names; a row with a deviation names its pin, a program that
   names the row and says `deviation`, and has its note in
   `tests/hs/deviations.tsv` (its ground, one of D38's four -- wrong,
   contradictory, ambiguous, conceded by the Report -- and why), and a pin
   and a note are each a row's;
5. a program of `tests/hs/errors` has an `.expected`, rhc's own message, so
   that a program refused for another reason fails.

With those, the table's form: its header and the errata list's, no row or id
twice, the classes, tests, statuses and sources of E9's columns, readings R1
to R54 or headed in `tests/hs/readings.md`, every row accounted for (3,901,
what the errata add, and `mod.exp.module.cycle`, which R161 adds and
carries), and every row whose text names an erratum listed
by one, and back. A program's first line ends at Haskell's first newline, a
return, a line feed or a form feed.
`hs/conformance/faults` plants each breach in a private tree and wants it
refused, and a tree that keeps every rule, with a row of each class
supported and a deviation pinned, accepted. A row leaves `Planned` when its
program exists and the judges have seen it (roadmap, M19); the roadmap's
G2 is the state in which none is `Planned`. Until then the program's jobs,
and its round trips, are listed and held (`SKIP`, not run: a program whose
every row is `Planned`), so that a program can land with its clause before
rhc passes it, and a row's leaving `Planned` is what turns them on.

A clause program cites its clause in a comment at its head (`-- Report
2.4: ...`), after its first line if that names rows, and is a whole program,
well typed where the clause does not say otherwise, so that it stays judged
the same as rhc grows from a parser to a compiler. Before it lands it is put
to the oracles of D52 (GHC with the strict shim, Hugs `+98`, nhc98 `-98`,
MicroHs as a smoke test); where they part from the Report, rhc follows
D38's rule and the disagreement is recorded as a reading.

**The syntax of Haskell 98** (`lib/language/haskell`'s `syntax.build`, the
roadmap's M11; [tests/hs/syntax/README.md](../tests/hs/syntax/README.md)).
rhc's commands for the round trips are `--print`, `--print-layout`,
`--print-exact`, `--dump-tokens` and `--dump-ast --no-spans`, and its
generator is `bin/rune-hs-syntax generate-files`, the syntax generator of
D55. Besides the clause programs of the parser's rows,
`tests/hs/roundtrip` holds the parser's own fixtures: a file for each part of
the grammar and the lexical syntax, the crafted cases of the roadmap's E10
that the syntax accepts, and, for rows of the layout rules and the lexical
syntax, a file with its expansion written by hand beside it (`NAME.braces`).
What those runners do not hold the syntax to is `tests/runner/hssyntax.sml`'s,
the jobs `hs/syntax/*` (`make test-hs-syntax`) of `bin/rune-hs-syntax`: the
first line of each diagnostic of the lexer, layout and the parser and of
the cases the syntax refuses (`tests/hs/syntax/errors`); the tokens of the
layout algorithm against the expansions; 2,500 trees of the syntax generator
printed both ways and read back in one process; the parser's mutants, E10's
five, which the tree test cannot see and the token test must, and a lexer
that drops a comment, which only the exact print sees, each built and run
over `tests/hs/roundtrip`; the cost of a token in `runevm --count`'s
instructions, bytes and objects, within `tests/hs/syntax/budget`; and,
nightly where GHC is installed (the capability `ghc`), GHC's dump of each
file's parsed tree against its dump of the file's explicit print
(`hs/syntax/ghc`; E10's 1,662 files of the corpus too, with
`RUNE_HS_SYNTAX_GHC_LIST` and `RUNE_HS_SYNTAX_GHC_ROOT`), its known
differences in `tests/hs/syntax/ghc-dump.tsv`.

**Names, modules and fixity** (`lib/language/haskell`'s `names.build` and
`src/rhc`'s graph and names, the roadmap's M12;
[tests/hs/names/README.md](../tests/hs/names/README.md)). `--typecheck-only`,
which judges an accept program, and a compile, which judges an error program,
check as far as rhc goes: the program's modules, found from the file given and
in `share/rhc/haskell98` and `share/rhc/runtime` (the wrapper `bin/rhc` passes `--share`), their
exports and scopes, every name, fixity, and (M13) kinds, types and classes. `tests/runner/hsnames.sml`'s jobs
`hs/names/*` compare `bin/rhc --dump-names` of each fixture of
`tests/hs/names` with its expected files: the Report's 20 modules whole,
against E16's export pairs, fixities and instances; E16's fixtures at the
least fixpoint, rhc's one (R161); a cycle that imports from outside it; a
program's own `Char`; fixity by entity; a cycle of three signed modules; a
dotted module name. And `hs/names/mutants` (nightly) builds the dump with one
edit at a time, each of which a fixture must catch: the least fixpoint
started above nothing, a hidden module importable, fixity read before names.

**Kinds, types and classes** (`lib/language/haskell`'s `types.build`, the
roadmap's M13 and M14; [tests/hs/types/README.md](../tests/hs/types/README.md)).
The same runner's jobs `hs/types/*` compare `bin/rhc --dump-types` of each
fixture of `tests/hs/types` under both settings of `--cycle-default` with its
expected files: the Report's libraries checked as one unit, a cycle of modules
with unsigned bindings and a type group across it, D30's readings of `default`
and Rule 2 in a cycle, and deriving, each derived instance with the context the
checker infers. `bin/rhc --dump-evidence` prints a program's evidence records
(HsEvidence), what desugaring (M15) and HsLint (M16) read, and `bin/rhc
--dump-derived` the methods of its derived instances, which HsDerive makes as
trees inside the checker (D33's C) and the checker checks as a user's.

**The snapshot** (`src/rhc/driver.sml`'s `RhcDriver.front`, the roadmap's
D45, its A; rulings 66 and 67; `tests/runner/hssnapshot.sml`). `bin/rhc`
takes the library's units from its snapshot, `bin/rhc.layer`, the library
compiled once by make into a store it reads and never writes, and reads,
names, checks and desugars only a program's own modules, a unit at a time
from the interfaces of the units before it; at level 2 HsLint infers each
unit after the parts of those before, the library's the snapshot's; and its
Core is what `main` reaches of the units. `make bin/rhc` makes the snapshot
again when rhc, the VM or a file of `share/rhc` changes, and keeps in it the
configurations of the rhc that made it alone. `bin/rhc --whole` reads and
checks the library too, the reference, as does any option that changes the
library's reading. The jobs `hs/snapshot/*` hold the two to printing alike:
`layer` that `bin/rhc.layer` holds the units of this rhc and no other's,
newer than every file of `share/rhc`; `languages` that it holds every
language's library (the roadmap's D1 and M6): of each, a `Main` of its
language importing every module it lists (`--library-modules`), checked
with no store, takes every unit of its library from the snapshot and names
no other library's (`--show-units`), and a program of both languages,
compiled under 98, 2010, 98 and 2010 with a store of its own, takes its
library's units each time and every unit and the link the second time
round, each language's configuration kept beside the other's (E13);
`accept/K-of-4`, `errors/K-of-4` and
`lang/K-of-8` every program of the directory checked both ways at
`--lint=2`, with its `.cargs`, to the same standard output, standard error
and status, so that HsLint replays each way the records of the modules the
program reaches, and each program of `tests/hs/lang` run both ways on
Core's interpreter, every eighth with its Core compared too in its
canonical form (`--dump-after=desugar --canonical-core`: what `main`
reaches, each declaration by name, since the units are joined in another
order than a whole desugaring's and a whole one may keep a value nothing
reaches); the shards nightly, and in make check `accept/sample`,
`errors/sample` and `lang/sample`, the sample of ruling 47 (*Tiers*), every
fourth program of the last with its Core compared; `bin/rune-test
hs-snapshot-one KIND NAME` judges one. A mutant's tree (`hs-mutants`) has
no snapshot, so a mutant makes the library's units itself.

**Interfaces and usages** (`src/rhc/iface.sml`, `lib/language/haskell`'s
`modiface.sml` and `usage.sml`, the roadmap's M21; `tests/runner/hsiface.sml`).
A module's interface is what the renamer and the checker leave of it, and a
unit's compile notes what it reads of its imports, found or not. The jobs
`hs/iface/*`: `units/accept/K-of-4`, `units/errors/K-of-4` and
`units/lang/K-of-4` check every program of the directory group by group from
the interfaces of the groups before it (`bin/rhc --typecheck-only
--by-interface`), to what a whole check prints, nightly; `fingerprints/CASE` holds each case of
`tests/hs/iface/fingerprints`, a program before and after an edit, to the
items its `moves` lists as moving (`bin/rhc --dump-iface`), every other
staying; `usages/NAME` each program of `tests/hs/iface/usages` to its
`.usages`, what `bin/rhc --dump-usages` says it reads, written again with
`--accept`.

**HsLint** (`lib/language/haskell`'s `hslint.build` and `src/rhc/lint.sml`,
the roadmap's M16 and D54; [tests/hs/hslint/README.md](../tests/hs/hslint/README.md)),
the independent check of rhc's types, as AstLint is Rune's. Its first part
is a second inference: a transliteration of Typing Haskell in Haskell in the
form its 11.6.3 calls conformant, with kinds and dependency groups recomputed
and D32's readings of the monomorphism restriction and defaulting, which
shares nothing with the checker but the renamer. rhc runs it through
`Pass.checkAt` at level 2, after names and the checker (`--lint=2`, and
`RUNE_LINT=2`, which `bin/rune-test` sets), so a program the checker accepts
and HsLint refuses fails any compile of it, `lint after hslint: FILE:LINE:COL: WHY`;
`bin/rhc --dump-hslint FILE.hs` prints what it infers, each binding's type,
the kinds, the derived instances' contexts and the defaults it chose, or
`REFUSED` and why. `tests/runner/hslint.sml`'s jobs `hs/hslint/*` hold it to
what it must find: `dump/NAME` each fixture of `tests/hs/hslint` against its
expected dump, reviewed line by line (under `--cycle-default=scc` and with
the library's unsigned bindings, `--dump-hslint=library`, where it has those
files), then its compile at level 2 as far as Core (`--desugar-only`), which
must accept what the dump infers and refuse what it refuses while HsLint
replays the checker's records and holds them and the Core to its inference,
so that rhc's mutants of the checker (HK01 to HK05) fail a fixture's job;
`accept/K-of-4` and `lang/K-of-4`, every program of `tests/hs/accept`
and `tests/hs/lang` inferred, whatever its rows' status, since the second
inference waits on no stage of the compile; and `errors/K-of-4`, every
program of `tests/hs/errors` whose row is of the classes static, prelude or
library refused, by HsLint or before it. A directory's programs are judged
in four jobs, each every fourth program and a line FAIL for each it fails,
since a job of `bin/rune-test` costs several times what rhc does on one
program; `bin/rune-test hs-hslint-expect KIND NAME` judges one. The four are
`nightly`, and `KIND/sample`, the sample of ruling 47 (*Tiers*), is `check`
(D56; the lead's rulings 45 and 47). A program on
which the two part is listed in `tests/hs/hslint/disagreements.tsv` with
why, and its job holds the disagreement to still being there, so that a fix
on either side is seen. The same jobs hold the two judges to one verdict on
every program, the checker alone (`--typecheck-only --lint=off`) and
HsLint's second inference alone (`--dump-hslint`): where they part, the
program is listed in `tests/hs/hslint/judges.tsv` with why, and held there
the same way. HsLint also holds the inference to a record's
claims of it, in the dump's form (`--hslint-claims=FILE`), each difference
refused by the rule it breaks, `[rule1] ...` (`bin/rhc --hslint-rules`
names them); the checker's evidence records are its claims too (M13).
Where the checker accepts a program, HsLint replays Faxén's rules on its
evidence records (D31): Rule 1 by his `bindg` with Definition 2, every
dictionary by his `dict tuple`, `dict var`, `dict inst` and `dict super`
against HsLint's own classes and instances, an instance's superclasses'
dictionaries and its methods' types, a class's methods in its
declaration's order (`[slot]`, its dictionary's layout), and rhc's own rule
for a cycle of modules (`[scc]`); then holds the records, read as claims, to the second
inference. A derived instance, which HsDerive makes as the tree a user would
write (M14), is checked as any instance is: the second inference types its
methods at the head and the least context it derived itself (10.1, the data
type's context with it), and replay reads their records and their methods'
types. Once the program is desugared and CoreLint has typed its Core by
its rules, the target check holds that Core to the second inference, Hall
et al.'s soundness of the translation (D54's first part): each value of the
top level, each selector and default method is of the translation of its
source type, HsLint's own (`[target]`), each class's data type holds its
superclasses' dictionaries then its methods in order (`[dictionary]`), and
each instance's dictionary function takes its context's dictionaries and
gives the class's at its head (`[dfun]`), up to the names and order of the
variables and the order of the dictionaries, so that any route to a
superclass is right. `faults` holds each rule to refusing its fault, as
`astlintFaults` holds AstLint's: `tests/hs/hslint/faults.hs`, desugared,
with its records, its Core and its own expected dump, is accepted, and with
`RHC_HSLINT_FAULT=RULE`, which reads the first claim, record or Core type
RULE checks corrupted, refused with `[RULE]`, against the snapshot, with
`--whole` and in units with a store (`--units`, one of its own each time);
and `tests/hs/hslint/mptc.hs` and `flexdict.hs` the same with the faults
of the rules whose paths of classes of several parameters and of instances
found by matching they reach first, `dict super` and `super`, and `dict
inst` (the haskell2010 roadmap's M22), and `reuse.hs` with `dict inst` of
a dictionary reused whole, GND's and DerivingVia's, and `dict tuple` of a
default's own context (M21b).
Against the snapshot, and in units, each unit made at level 2 is checked
after the parts of the units before it, HsLint inferring the unit's own
modules alone and replaying only their records; the library's parts come
from the snapshot's entries of its units, made once at `RUNE_LINT=2` (D45,
rulings 66 and 67), and a unit kept in a store keeps its own. `levels` builds each fixture
the dump infers at level 2 and at level 0, which must be the same bytes, as
`levelsOne` holds Rune's builds: no check changes what rhc makes.
`lint-level`, in make check and nightly, fails a run whose `RUNE_LINT` is
not 2: G2 holds HsLint, CoreLint and MidLint clean at level 2 over every
suite, which `bin/rune-test`'s own `RUNE_LINT=2` gives every job, and the
nightly tier, every program of every family, is where that line stands.

**rhc's library** (`share/rhc/haskell98`, the roadmap's M17 and M18: the
Report's 20 modules in its own layout, its errata and rhc's overlay applied,
with the Report's code as printed in `pristine/`; D36, D37, D38).
`tests/runner/hslibrary.sml`'s jobs `hs/library/*` hold it to the Report:
`overlay`, each module's tokens against
`pristine/`'s, a line at a time, white space and comments dropped, every
line where they differ an entry of `overlay.tsv` marked applied, and every
file the Report has no text of an entry's `new:`; `pristine`, the printed
code byte for byte as `pristine/MANIFEST.tsv` records it; `report`,
`bin/rhc --dump-names` of the Report's 20 modules against E16's table of the
Report (`tests/hs/library/report.names`: 663 export pairs, 35 fixities, 164
instances), changed exactly by the lines of `tests/hs/library/overlay.names`,
each with its entry; `compile`, `bin/rhc --whole` compiling
`tests/hs/library/All20.hs`, a program over a name of each of the 20
modules, which the VM runs to `All20.expected` (M18: the 20 modules compile);
`exitzero`, `exitWith (ExitFailure 0)` an IOError that `isIllegalOperation`
holds of (ruling 57), caught by `ExitZeroCaught` and uncaught by
`ExitZeroUncaught`, status 1, on Core's interpreter and on the VM; and
`devicefull`, `DeviceFull.hs` on a full device (`/dev/full`): `hFlush`, `hClose`,
`writeFile`, `appendFile` and an unbuffered `hPutStr` raise `isFullError`
(ruling 62), on both; and `bottomwrite`, `BottomWrite.hs` writing `"abc"` and
then a bottom by `writeFile`, `appendFile` and `hPutStr` under each buffering
mode: it ends with the bottom's error, and the file holds exactly `"abc"`
(after what `appendFile`'s held), on both; and `unresolved` (the haskell2010
roadmap's M12c), `Unresolved.hs`, over `List`, against a copy of
`share/rhc` that rhc reads itself: as it is it checks, and with
`haskell98/Maybe.hs` gone, or a variable nothing defines added to it, a
check and a compile stop with status 1, naming the library, its directories,
the module at fault and its line (`docs/rhc.md`, *Diagnostics*).

**rhc's library of Haskell 2010** (`share/rhc/haskell2010`, the haskell2010
roadmap's M12, M13 and M14: the code the 2010 Report prints, the Prelude's
four modules and Data.Array, Data.Complex, Data.Maybe and Data.Ratio, as its
sources give it in `pristine/`, with rhc's overlay applied; D23, D24, D38).
The same file's jobs `hs2010/library/*` hold it as `hs/library/*` hold
98's, the hierarchy's directories (`Data/Array.hs`) included: `overlay`,
each module against `pristine/`, every line where they differ an applied
entry of `overlay.tsv`, every module the Report prints no code for a row of
`provenance.tsv` (where its code comes from: 98's library, `base` 4.3 or
rhc), whose rows name modules of the directory with a known licence, and
every correction a ground of `overlay.tsv` names a row of `corrections.tsv`
(the corrections in the Report's sources after its publication, four of
which the owner had the text read with, and 98's errata), each applied one
naming its entry; and `pristine`,
the transcription byte for byte as `pristine/MANIFEST.tsv` records it. And
what a program of `--language=haskell2010` reads of it, from
`tests/hs2010/library`: `exports`, the exports of the Prelude and the
seventeen modules a program may import, by `bin/rhc --dump-names` of
`All2010.hs`, which imports each, are the Report's (`exports.tsv`, 650
pairs from the pristine's export lists and T10's synopses) and Data.String's,
which is base 4.3's (2 pairs, M22's OverloadedStrings), but for those a
row marks with the later milestone that brings them (M14); `compile`,
`All2010` on Core's interpreter and on the VM, its output and its status;
`chars`, Data.Char's predicates over every code point against their
definitions over `generalCategory`, and `isSpace` against Unicode's
White_Space, so true of U+0085, U+2028 and U+2029 (D26), and `toTitle`
against `toUpper` where they differ, on the VM alone at `-O2`, about a
minute and so in `check` but not `quick`, as Core's interpreter takes too
long over 1,114,112 code points; and `ix`,
Ix at a 15-tuple: each read by the driver in units with no store, the
library's units taken from the snapshot (the roadmap's M6);
`hidden`, `PreludeList`, `PreludeText` and `PreludeIO` refused as 98's are;
and `hello`, G1's check: its program,
a pattern guard, on Core's interpreter with every unit of the library taken
from the snapshot, compiled at `RUNE_LINT=2` on `bin/runevm` and
`bin/runevm-stack`, and refused under `--language=haskell98` at the
guard's `<-`.

**rhc's mutants** (D55; `tests/runner/hsmutants.sml`, the list in
`tests/runner/hsmutantlist.sml`). The machinery of the compiler's mutants
with rhc in Rune's place: a mutant is exact edits of a file of `rhc.plan`,
built by the good Rune from that plan's files
(`CompilerMutants.buildFrom`) into an rhc of its own, with no stage two, as
rhc never compiles itself. Each names the jobs that must fail on it, jobs
that run (rows out of `Planned`). Its job builds it, says how many of rhc's
outputs (tokens, tree, check) on an even sample of `tests/hs`'s programs
differ from the good rhc's, and runs the jobs it names in a tree of links to
the root in which `bin/rhc.rbc` is the mutant's and there is no
`bin/rhc.layer`, so that the mutant makes the library's units itself rather
than take the good rhc's snapshot: `CAUGHT` by the first that
fails, else `UNCAUGHT`, or `UNEXERCISED` where no output differs, or
`STILLBORN`, each but the first a failure, as is a named job that does not
run. A mutant that names no job is `EQUIVALENT` once it builds, its note
arguing, after `equivalent:`, that no program tells it from rhc. `make check` holds the list to the sources (`hs-mutants/prepare`, and
the first mutant's `built-ID`, a canary); `make test-rhc-mutants`, nightly,
builds the others and judges them
(`HS_MUTANTS=HL01,HP02` for some; `bin/rune-test hs-mutant-tree ID` builds a
mutant's tree for a job to be run against it by hand). The first fourteen
seed rhc's lexer, its literate reader, its layout and its parser, CoreLint,
Core's interpreter and Core's text reader, these last seen by `hs/core`'s
jobs; HK01 to HK05 the checker, seen by `hs/hslint`'s; HD01 to HD03
deriving; HM01 to HM03 desugaring, seen by `hs/desugar`'s; HM04 to HM09 a
pattern guard's tests in Sestoft's trees and its fall-through, seen by
`hs2010/guards`'s (*Pattern guards in the trees*, below); HU01 to HU29
(HU21 and HU25 gone with `--names`, the haskell2010 roadmap's M30)
the holes of rhc's units, seen by `hs/units/holes` (*rhc in units*); HW01 and
HW02 strictness, its workers and wrappers, seen at -O2; HG01 to HG03 a
module's language, its header read past the 98 rule, a unit's key
without its members' languages, and a module's text after CPP hashed by
its file's stat, seen by `hs/language`'s (*A module's language*). F's parser
mutants (`tests/runner/hssyntax.sml`) are the in-process kind.

**rhc's metamorphic relations** (D55; `tests/runner/hsmeta.sml`). Pairs of
programs that must behave alike, compiled by rhc and run, their exit and
output compared: each program of `tests/hs/lang` against its print with
every block in braces (`hs/meta/braces`, 2.7 and 9.3), that print printed
again by layout (`hs/meta/layout`), and the program with `import Char ()`
added (`hs/meta/import`, 5.3.1); and the pairs written by hand in
`tests/hs/meta`, `NAME.hs` and `NAME.pair.hs`, the relation first in NAME:
`rename` (bound variables renamed, 3.3, 3.12) and `reorder` (declarations
reordered, 4.5.1 and the top level). Two more are made from each program:
`hs/meta/reorder`, its top-level blocks in the reverse order, and
`hs/meta/split`, the program split into a module
`Lib` holding every block but `main`'s and a `Main` that imports it (5, the
multi-module form of a joined program; none is made where a `default`
declaration or a name qualified by `Main` would change the program). A block
is a run of lines that a blank line ends only before a line at column 1, so
that a class's, an instance's or a `where`'s lines stay together, and the
blocks that define one name, a function's clauses or a signature and its
binding, are one; the header, the module line and the imports with their
comments and continuation lines, ends at the first declaration, the comments
right above it going with it, and `Lib` takes the header's imports. Their own
texts, no rhc needed, are `hs/meta/@self` (`check`). A pair
is held while its program's rows, or the rows its relation cites, are
`Planned`; what runs today is rhc's names on both programs of the two new
relations, on an even sample of 30 (`hs/meta/names/*`; `reorder` in `check`, the others
nightly, as the mechanical relations but `braces` are): as many scope errors
in the program's own modules, and Main's exports, fixities and instances the
same (a split's moved to `Lib`). Renaming bound variables mechanically waits
for a dump of rhc's binding sites; the `rename` pairs are by hand.

**rhc's sharing budgets** (`tests/runner/hsperf.sml`, `hs/perf/NAME`). A
program of `tests/hs/perf` that costs far more when what the Report leaves
unsaid is not shared (a section's operand, a file read on demand, an array's
components) has `NAME.budget`, rhc's policy: lines `a:`, `b:` and `ratio:`.
A program whose cost per character is the policy (`lib.r.io.buffer.line`,
`lib.r.io.buffer.none`, `io.writefile`) has the same form, its two runs doing
the work two ways: by line or unbuffered against by block, writing a string
against counting it.
Compiled by rhc and run twice under `bin/runevm --count`, on the line a and
the line b as its standard input, the first's instructions are at most the
ratio times the second's: a ratio separates linear from quadratic and holds
on any machine. Held while the row the name gives is `Planned`.

**Renaming, by rhc's names.** `bin/rhc --dump-binders FILE` prints each local
name of the program's own modules, a line for each binding site (`BIND`) and
use (`USE`): its renamed name and its bytes. `hs/meta/rename` renames each,
where every occurrence's span is the name itself, to a name of its own length
found nowhere in the text and no keyword (the last character changed first),
so that no column moves and the layout stays the program's; a name whose
binding's span covers more, as a function binding's head does, or for which
no such name is found, is left.

**rhc's interpreter against its VM** (`tests/runner/hsinterp.sml`,
`hs/interp-vm/NAME`, nightly, and the sample of ruling 47 in `check`). Each run program of `tests/hs/lang` through rhc to
Core, run on Core's interpreter (`bin/rhc --lint=3 FILE`) and compiled through
Mid to the VM (`bin/rhc --lint=2 FILE -o OUT`, or the bytecode `hs/compile/register/NAME` made in the same run
where the program has no `.cargs`, compiled once by the lead's ruling 52; `bin/runevm OUT`), with its
`.stdin` and the VM with its `.vmargs` (as `hs/meta`'s runs are), a program of
one file interpreted as a copy named `prog.hs`, so that `getProgName` is `prog`
both ways: the VM prints what the interpreter printed and ends as it did, every
bottom one bottom. A program the interpreter alone can run says so on a line
`-- vm: no: REASON`, as `hs/core`'s `; vm: no:` does. Held while the
program's rows are `Planned`; M15's done-when and G1 rest on it.

**rhc's desugaring** (`tests/runner/hsdesugar.sml`, `hs/desugar/*`; the
roadmap's M15, D34). Each program of `tests/hs/desugar` through rhc to
Core, read back at `--lint=3`, and run on Core's interpreter with its
matches in the Report's order (`hs/desugar/report/NAME`) and as decision
trees in Sestoft's order (`hs/desugar/sestoft/NAME`, `--match=sestoft`),
each printing `NAME.expected` and ending with `NAME.exitcode`, 0 where there
is none; compiled through Mid and run on the VM the same
(`hs/desugar/vm/NAME`); and printed with explicit braces (`rhc --print`),
which desugars to the same Core text (`hs/desugar/braces/NAME`, `rhc
--desugar-only --dump-after=desugar`). Each pair `relations/NAME.hs` and
`NAME.parens.hs`, the program with every application of an operator in
parentheses, desugars to the same Core text (`hs/desugar/parens/NAME`).
Desugared a unit at a time, each strongly connected group of modules after
the interfaces of those before it, and the units joined (`rhc
--desugar-units`, M21), each prints the same on Core's interpreter
(`hs/desugar/units/NAME`: nightly, and the sample of ruling 47 in `check`).
Over the run programs of `tests/hs/lang` the two orders agree on what they
print and on a value or a bottom (`hs/desugar/orders/NAME`: nightly, and
the sample of ruling 47 in `check`), held while the program's rows are
`Planned`. The programs avoid what M14's deriving and the runtime's arrays
are still to give, and their expected output is GHC's.
The seeds for desugaring (clause order reversed, `~` made strict, a
`newtype`'s pattern forcing) are mutants of `lib/language/haskell/match.sml`
that `report/order`, `report/lazy` and `report/newtype` catch (HM01 to
HM03 of rhc's mutants).

**rhc's Core simplifier** (`tests/runner/hssimplify.sml`, `hs/simplify/*`; the
roadmap's M23, D48, D49). rhc's optimiser on Core runs at `-O2`: its passes
(`core-simplify`, `core-specialise`, `core-eta`, `core-cheap`,
`core-simplify-2`) each
through `Pass.stage`, with CoreLint and HsLint's target check after each at
level 2 and Core's text read back at level 3. Each program of
`tests/hs/simplify` runs on Core's interpreter at `-O0` and `-O2` and on the
VM at both (`hs/simplify/run/NAME`), printing `NAME.expected` and ending as
`NAME.exitcode` says, with `NAME.stdin` as its input; one with a line `--
fuel:` is compiled at `-O2` with its rewrites stopped after each of several
counts (`--fuel=N`), every lint holding and the output the same
(`hs/simplify/fuel/NAME`); one with `-- budget: SIZE1 SIZE2` is a sharing
budget, its instructions at the second size given on standard input at
most 2.2 times those at the first, at `-O0` and `-O2`, so that a thunk
copied into a lambda or work moved under one by eta shows
(`hs/simplify/budget/NAME`); one with lines `-- dump: has NAME` or `--
dump: lacks NAME` has the Core the passes leave held to them, a value of
the name there or not (a copy at known dictionaries, an overloaded original
dropped, no `fromInteger` left), what no run shows (`hs/simplify/dump/NAME`);
one with `-- objects: IN1 <= IN2` holds Sestoft's trees (D34's B) to making
nothing for a match that does not fail on the run: compiled with
`--match=sestoft` at `-O0` and `-O2`, its run on `IN1` makes at most 16
objects more than its run on `IN2` (`hs/simplify/objects/NAME`;
`nomatch.hs`, a match with leaves that fail against one with none, which
a no-match continuation made at every call fails); one with a line `--
sestoft:` is run again in the order its level does not take by default
(D34: Sestoft's trees at `-O2` and above, the Report's order below), with
`--match=sestoft` at `-O0` and `--match=report` at `-O2`, on Core's
interpreter and the VM, held to the same `NAME.expected` and
`NAME.exitcode`, the Report's order's result (`hs/simplify/sestoft/NAME`),
so that each order meets each level: the `sestoft-*.hs` programs, on what a
match forces and which methods it calls (a user `(==)` under literal
patterns, n+k with a user `(>=)`, a refutable column after a bottom one,
guards falling through, arity under `seq`, lazy patterns, and the clauses
HsMatch's `refuted` leaves out).
`eta.hs` is D48's bottom probe (D55's): `seq` of a
function whose lambda is behind a case, given bottom, is bottom under the
pedantic rule, rhc's default (D48's C), which GHC's default (`--eta=ghc`,
D48's D, an option outside the Report) breaks, printing `eta.ghc.expected`.
A program with `NAME.ghc.expected` holds the default to the pedantic rule
(`hs/simplify/eta/NAME`): compiled at `-O2` with no `--eta`, on the VM and
on Core's interpreter, and with `--eta=pedantic`, it ends as
`NAME.expected` and `NAME.exitcode` say, and with `--eta=ghc` it prints
`NAME.ghc.expected` and ends in a value, so that the probe tells the two
rules apart.
`cheap.hs` is D51's: a let of what may raise or loop -- `Int` arithmetic,
`div`, `chr` out of range, `head []`, `error`, a loop, a case of a
suspension that is bottom -- bound and never demanded, where cheap eagerness
(`core-cheap`) makes only a cheap and total let a case; every program runs
at `-O2` without it too (`--no-cheap-eagerness`), on the interpreter and the
VM, and so does each sharing budget. `cheapnewtype.hs` holds a cheap let of
a newtype's type a let, which CoreLint finds made a case (a case on a
newtype).
Over the run programs of `tests/hs/lang` (nightly, held while their rows
are `Planned`), the VM prints at `-O2` what it prints at `-O0` and ends
alike (`hs/simplify/lang/NAME`), and so it does over the 188 vendored
programs of the corpus and the ready lazy ports, prepared as
`hs-corpus-run` and `hs-lazy-ports` prepare them
(`tests/runner/hssimplifyfigures.sml`, `hs/simplify/corpus/ID` and
`hs/simplify/lazy/PORT`, nightly). `bin/rune-test hs-simplify-figures SET
ID OUT [WAY...]` measures one program of those sets for *Decisions on the
numbers* (with `RUNE_HS_RHC`, another build's rhc), every way's bytecode
at one path, since `getProgName`'s cost grows with it: each way's output, and the
instructions, bytes and objects of
`runevm --count`, the suspensions made (`runevm-census`) and the
instructions:u at tier 2 (`perf`), at `-O0` and `-O2` with each level's
defaults (the Report's order at `-O0`, Sestoft's trees at `-O2`, D34), and
with the Report's order at `-O2` (`O2-report`), GHC's eta (D48's D) and
Sestoft's trees named (D34's B), on Core's interpreter where asked,
and the eta rewrites under each rule (`stats`); `bin/rune-test
hs-simplify-compile SET ID OUT [WAY...]` only compiles, a line a way with
the compile's instructions:u and the bytecode's bytes. The expected outputs are GHC 9.4.7's
(`monad.hs` with the Functor and Applicative instances GHC's Monad wants).
The seeds for the simplifier (a thunk copied into a lambda, eta through an
expensive let, eta through a case under the pedantic rule, a specialisation
given the wrong dictionaries, specialisation without fuel) are mutants of
`lib/language/haskell/coresimplify_*.sml` (`tests/runner/hsmutantlist.sml`).

**rhc's reducer** (`tests/runner/hsreduce.sml`). `bin/rune-test hs-reduce
FILE -- CMD...` shrinks a Haskell program while CMD, given a candidate's
path as its last argument, exits 0: delta debugging over the top-level
blocks, the header kept, then over the lines, every candidate a whole file.
It writes FILE.reduced. `hs/reduce/@self` reduces 64 lines to the one
declaration that a predicate on rhc's parser and a marker wants.

**Bottom probes** (D55; the roadmap's *Bottom probes*). Run programs of
`tests/hs/lang` named `ROW_probeN`: a marker printed, then a term that
applies a Prelude function to partial values, element by element, so that
the output says how far it got and `.exitcode` whether it then failed. The
expected output is what the Report's own definition of the function, copied
under another name, gives; GHC, Hugs and nhc98 agree on each. They are
clause programs, held as the rest.

**rhc's generated programs** (D55's third generator;
`tests/runner/hsgen.sml`). Well-typed, terminating programs drawn from a
seed, with Int, Bool and `[Int]` values, top-level functions, `let`, `case`,
lambdas, the list functions and `const e undefined`, each with the output its
own evaluator gives. `hs/generated/@parse` puts 32 through rhc's parser in
`make check` now; `hs/generated/@run` (16 from seed 1, `check`) and
`hs/generated/@nightly` (400, `nightly`) compile and run them with
`--match=report`, held until the rows they need are out of `Planned`;
`hs/generated/@orders` (the same 400, `nightly`) compiles them with
`--match=sestoft`, each order named, not the level's default, Sestoft's decision trees
held to the meaning of the Report's top-to-bottom rules (`tr.case.obligation`).
`bin/rune-test hs-generate SEED` prints a program and its output;
`hs-generated FIRST COUNT` runs a range, and `hs-generated-orders FIRST
COUNT` the same with Sestoft's trees.

### 98 mode held

The haskell2010 roadmap's standing check (its M3, *Holding 98 mode
byte-identical*; `tests/runner/hsstanding.sml`): one rhc against another,
both in Haskell 98 mode, on the same inputs. The suites above hold what a
98 program prints; this holds what rhc makes of it too, its bytecode, its
messages and its views, so that a change that moves 98 mode's code is seen
where no output moves. It is each change's, not `make check`'s:

    make check-hs98 OLD=TREE-OR-COMMIT [NEW=TREE-OR-COMMIT] [EXPECT=FILE] [JOBS=3]

runs the tier `check-hs98` (`bin/rune-test run --tier check-hs98` with
`RUNE_HS_OLD`, `RUNE_HS_NEW` and `RUNE_HS_EXPECT` set). A side is a tree, a
directory whose `bin/rhc.rbc`, `bin/runevm` and `share/rhc` are taken as
they stand (so make `bin/rhc` there first), or else a commit, anything git
names one by (`HEAD~1`, `haskell2010`, a hash), whose rhc this tree's
`bin/rune` builds from the commit's own sources as make builds
`bin/rhc.rbc`, to run on this tree's VM; it is kept in
`build/hs-standing/COMMIT` for the next check. NEW is this tree where it is
not given, and `RUNE_HS_VM` puts both sides on one VM. So a change in the
working tree is held to the commit it is made on by `make check-hs98
OLD=HEAD`, a commit to its parent by `OLD=HEAD~1`, and a merge to the branch
it was made from by `OLD=haskell2010`.

`hs-standing/@prepare` copies each side, its VM, `rhc.rbc` and library,
into `OUT/old` and `OUT/new` (`OUT` is `RUNE_HS_STANDING_OUT`, or
`hs-standing` in the run's directory), and makes each its snapshot there as
make makes Haskell 98's half of `bin/rhc.layer` (the check is 98's: the 2010
library's half is not compared), from the modules its rhc lists (`--library-modules`), or, for an rhc before the
roadmap's M4, its own Makefile names. Each
side's rhc then runs as `bin/rhc` runs it, cold (`RHC_STORE` empty), at
`RUNE_LINT=2`, from this tree's root, on this tree's programs. An item is
one run of rhc on both sides, and it differs by the parts that do:
`status`, `stdout`, `stderr` (each side's own directory read as one),
`bytes`, or `fingerprint` where two bytecode files differ in the
instruction set's fingerprint alone ([bytecode.md](bytecode.md)). The sets,
each a family of jobs:

| Set | Jobs | Items |
|---|---|---|
| `lang` | `hs-standing/lang/K-of-24` | each program of `tests/hs/lang` compiled as `hs/compile` compiles it, to register and stack bytecode, at `-O1` (the default) and `-O2`: `lang/NAME/TARGET-LEVEL` |
| `run-set` | `hs-standing/run-set/K-of-8` | the 188 of D56's run set through their own harness (`HsCorpusRun.runWith`: its preparation, its tries, its targets), compiled and run in no way: each bytecode it makes, `run-set/ID/TARGET`, and its compiles' logs, `run-set/ID/logs` (`status` where the tries made differ) |
| `errors`, `accept` | `hs-standing/errors/K-of-4`, `accept/K-of-2` | each program of `tests/hs/errors` compiled as `hs/errors` compiles it, and of `tests/hs/accept` checked as `hs/accept` checks it: `errors/NAME`, `accept/NAME` |
| `views` | `hs-standing/views/K-of-6` | `--dump-ast`, `--print`, `--print-layout` and `--print-exact` of each file of `tests/hs/lang` and `tests/hs/accept`: `views/DIR/FILE/VIEW` |
| `snapshot` | `hs-standing/snapshot` | the snapshots' configurations, paired by their settings but rhc's identity and the fingerprint, entry by entry, key and bytes (`entries`), their settings (`settings`, or `fingerprint`), and one on one side alone (`config`); not `units/`, a memo of the sources' times |
| `pragmas` | `hs-standing/pragmas` | each vendored file of the corpus whose `LANGUAGE` or `OPTIONS` pragmas the corpus's copy blanks (`HsSource.blankPragmas`; 11 files), in a program of the run set that holds it, prepared as the harness prepares it but with its pragmas as written (`HsCorpus.keepPragmas`), in each try the harness makes: the file checked and its program compiled to both targets, old against new (`pragmas/FILE/TRY/KIND`), and on each side against the copy with them blanked (`.../blanked-SIDE`), which D6's rule holds it to: a 98 module reads no name of a pragma but an edition's |

A difference fails its job unless a line of the file `EXPECT`
(`RUNE_HS_EXPECT`) explains it. A line is

    DECISION | ITEM-GLOB | PARTS | reason

DECISION one of the roadmap's decided exceptions (`D6`, `D8`, `D11`, `D13a`,
`D21`, `D22`, `D26`, `D29`, `D42`, `D43`, `D44`, `D46`, `D47`, `M18` for the
two checker defects of the owner's answer 2, and `M31a` for the merge of
master that moved rhc's bytecode), ITEM-GLOB a glob of *Expectations* over
the items, and PARTS those the line lets move, by commas, or `*`. Each
decision may move only its own parts at all: D11 `stderr` alone, its hint
line, never a verdict or a byte; D6 `stdout` alone, the printed pragmas; D22
and D29 the `fingerprint` alone, their primitives; D42 `bytes` and
`entries`, rhc's code and its library's snapshot, by its parts (a) to (c)
and (e), a `Bool` case of a default alone made its alternative once; D43
`status`, `stderr` and `bytes`, main's type before Rule 2; D44 `status`,
`stderr` and `bytes`, a cast through a boxed newtype, whose programs 98's
lint refused before; D46 `status`, `stderr` and `bytes`, a record update of
a type whose parameter no updated field has, whose programs Core's check
refused before; D47 `status`, `stderr` and `bytes`, a data type's parameter
whose kind a later declaration of its group or its context fixes, whose
programs Core's check refused before; a line that asks more is refused, and
a decision not in the list is refused too, since a move no decision names is
the owner's. So the D11 change of M5 runs with a file of one line,

    D11 | errors/* | stderr | the hint line in 98's refusals

`hs-standing/@summary` counts each set's items, the same, moved as decided
and moved otherwise (`OUT/summary.tsv`), and fails a line that explained no
difference. Each job writes `OUT/results/JOB.tsv`, an item a line with the
parts that differ, its verdict and the line that explained it; what differs
is kept in `OUT/items/{old,new}/ITEM.*` (the run set's in
`OUT/{old,new}/run-set`), and what is the same is not. A job is also a
command, against sides already prepared: `bin/rune-test hs-standing
prepare`, `hs-standing SET K N`, `hs-standing snapshot`, `pragmas` and
`summary`. Without `RUNE_HS_OLD` the jobs are listed and pending.

The check is held to its work by `hs-standing/@faults` (nightly, and the
tier `check-hs98-faults`): it builds rhc from this tree's sources with a 98
change planted, as `hs-mutants` builds one, and wants each caught by the
items that meet it: `foreign` reserved (Haskell 2010's 8.3), by
`accept/lex.reserved.notspecial` and its tree; an n+k pattern refused, by
the three programs of `tests/hs/lang` E3 found using one; a `LANGUAGE` or
`OPTIONS` pragma refused in a 98 module (E4's prototype's, which D6
forbids), by the pragmas of two vendored files. rhc built so from the
sources unedited must move none of those items.

**The manifest** (nightly; the roadmap's M3, its standing part). `tests/hs/manifest.tsv` holds a line an item of
what this tree's rhc says in 98 mode: each program of `tests/hs/lang` and `accept`'s canonical Core
(`--desugar-only --dump-after=desugar --canonical-core`, `core/DIR/NAME`; of a module of `accept` that is no
Main, six of them, its refusal), each refusal of `tests/hs/errors`
(`errors/NAME`) and each of the four views of each file of `lang` and `accept` (`views/DIR/FILE/VIEW`), by its
status and the hashes of its standard output and error (SHA-256, 16 hex digits, the tree's root read as `<root>`).
The texts themselves, 180 MB of Core alone, are not kept (the lead's ruling of 2026-11-25). Core is rhc's own, so
a change to Rune moves none of it [inferred]. `hs-standing/manifest/K-of-8` fails an item whose line is no longer
the manifest's, naming the parts that moved and the commit that last wrote the manifest, so that `make check-hs98
OLD=THAT` shows the texts; `hs-standing/manifest/@stale` fails a line that names no item. A commit that moves an
item by a decision writes the manifest again, `make hs-manifest` (the shards, then `bin/rune-test hs-standing
manifest-write`, which joins their lines), and names the decision. `hs-standing/manifest/@faults` holds the job to
its work: rhc built with the mutant HM01 (a match's clauses tried last first) moves items of Core, and this tree's
rhc none.

### Haskell 2010's table and suites

The haskell2010 roadmap's second table (its M1 and D38; `tests/runner/hsconformance.sml`, `tests/runner/hslang.sml`):
`tests/hs2010/conformance.tsv` has a row for each clause of the Haskell 2010 Report, read with the four corrections
of its sources that were never published, and is held to rhc's programs by the five rules of 98's table, each
program by its own table. Its rows are E1's 5,259 (98's columns, and two more: `map98`, the rows of 98's a row comes
from, and `delta`, `same`, `changed`, `new` or `removed-in-2010`), every one `Planned` as it lands, with these
corrections: `lay.parseerror.doif` and `lay.parseerror.thensamecol` become `changed`, since DoAndIfThenElse accepts
them (W8); `lex.qual.modname` is `removed-in-2010`, since 2010's modid is dotted; the four rows E1 made `changed` for
an erratum of 98's alone are 98's again (`same`), since 98's errata are read onto 2010's identical text, the reading
N18 on the 13 rows they touch; `dec.gen.sig.identical` has no test, since no function binding reaches 4.5.2's rule
under relaxed groups; and the five rows of 98's chapter 23 leave the table (N21), each named in
`HsConformance.edition2010`, so that it held 5,254, and R161 adds `mod.exp.module.cycle` to both tables (the
haskell2010 roadmap's M30), 5,255. Its errata are none, and its readings R1 to R54 and 98's later
ones on the rows whose text 2010 keeps, and N1 to N25 of `tests/hs2010/readings.md`: E1's N1 to N21 and the
sources' corrections N22 to N25. `tests/hs2010/deviations.tsv` holds 98's six deviations on rows 2010 keeps (98's
two others, R1's and R9's, are 2010's text) and IEEE's `0 ** (-1)` against the corrected 6.4.3, pinned by
`tests/hs2010/lang/std.pow.undefined.h2010_ieee`. A fourth status, `Removed`, is the 2010 table's alone: a row has
it exactly when its delta is `removed-in-2010` (the lead's ruling on G2's audit), such a row being no clause of 2010,
so that rules 1 and 4 ask nothing of it and no program of `tests/hs2010` may name it (rule 2); 98's table takes no
`Removed` row.
Seventeen of its rows are `Planned` by D28's A, which leaves `foreign export` and HsFFI.h's C side out of the
roadmap: `gaps` in `tests/runner/hsconformance.sml` lists them, the declared gaps at G2 (8.4.4's and 8.7's thirteen
and the four of `foreign export`'s syntax). Each must be a `Planned` row (`hs2010/conformance/table`), and G2's "no
row of the 2010 table `Planned`" holds only when the `Planned` rows are exactly those, `Removed` apart, which the
table's job says at the end of its line; a `how` that calls a row a declared gap does not make it one.

The table also holds each row against 98's (`hs2010/conformance/table`): its delta is one of the four, a row is
`Removed` where its delta is `removed-in-2010` and nowhere else, each of
its 98 rows is one of 98's, a `same` row is the 98 row of its id, and every row of 98's is some row's `map98` or
one of a row that left. Its programs are those of `tests/hs2010/{lang,accept,errors}`, paths `lang/NAME`, and the
programs of `tests/hs/{lang,accept,errors}` it shares, paths `hs/lang/NAME`: a program of `tests/hs` serves the
2010 table when every row it names is a row of 2010's that its text keeps (not `removed-in-2010`), it imports no
module of 98's library that 2010's renames or drops (all but Numeric: D38's (e)), an import read at a line's start
and after any `{` or `;` of it, where a module written without layout puts one, and `tests/hs2010/unshared.tsv`
does not name it; a line there says why a program stays 98's (one that 2010 refuses elsewhere, or no longer reaches
its clause), and fails where its program would not be shared anyway. So E3's 21 programs that 2010 flips are all 98's: 19 name a row 2010 changes or removes, and two
are named there, beside `errors/dec.gen.sig.identical`, which 2010 refuses for another clause. `hs2010/conformance/faults` plants each of the five rules' breaches in a private tree as 98's
faults do, and those of a table beside 98's: a delta of no kind, a row from no row of 98's, a 98 row unmapped, a
`same` row from another, a row that left back in it, a `removed-in-2010` row not `Removed` and a kept row
`Removed`, a program of its own of a `Removed` row, a declared gap `Supported` (and G2's count holds of rows whose
`Planned` are the gaps alone, not of one more nor of a gap `Supported`), a shared program of a row of another
class, a program of
`tests/hs` that imports 98's `Char` after `where { ;`, not shared, and stale and missing lines of `unshared.tsv`;
98's faults plant a `Removed` row in 98's table.

The suites: `hs2010/...` compiles, runs and checks the programs of `tests/hs2010` with `bin/rhc
--language=haskell2010` in the tiers of 98's, its library's units taken from the snapshot as 98's are (the
roadmap's M6: a compile 2.5 s of CPU a program and a check 0.5 s, where reading the 2010 library had cost 5.3 s a
compile and kept the stack compile, the way `test` and the check nightly from M13b to M6). `hs2010/shared/...`
runs the programs of `tests/hs` the table shares, under the same flag, to the same siblings, their checks
(`--typecheck-only`) in `make check` and their compiles and runs nightly, since `make check` runs them in 98 mode
(D41). Every job of both is listed and pending until `bin/rhc --language=haskell2010 --typecheck-only` accepts a
Main of `main` alone, which it does once the roadmap's M10 and M12 give it a 2010 Prelude (M4 gave it the flag;
the probe's answer is kept in `tests/out/hs2010-probe` while `bin/rhc.rbc` and `share/rhc/haskell2010` are as they
were), and then while every row it names is `Planned` in the 2010 table, as every row is until its program has
run under 2010. M13b takes the rows of the chapters of the library that 2010 continues or adds (the Prelude's 9,
and 13, 14, 16, 17, 19 to 22 and 38 to 42) out of `Planned`: 1,551 are `Supported`, and 59 stay `Planned`, for
M14 and M16 or with the reason in their `how` (rows E1 took from 98's text that 2010 does not have, buffering
that no 2010 program can see without `system`, and three of no test with a reading, which no program may name);
the generator's programs, 43 written by hand and the programs of `tests/hs` that those rows share run with them,
about 3,000 s of CPU in all, about 1,300 s of it in `make check`. It reads N7 onto `lib.r.datachar.isspace` and
`lib.datachar.isspace.def` and N15 onto `lib.r.dataratio.approx.interval`, which E1 gave no reading. M7, M8 and M9
take their features' rows out: M8's 33 of pattern guards (E1's Delta 3), M9's 8 of relaxed dependency analysis
(Delta 8), and M7's 69 of chapters 2 to 6, 10 and 11, for n+k patterns gone, DoAndIfThenElse, empty data
declarations with condition 6, `foreign` reserved, White_Space, and fixity resolution with 10.5's productions (Deltas
7 and 10), each with a program of `tests/hs2010` where 98's is not shared. Three rows that say a program is refused,
`dec.note.patbind.npk.h2010`, `exp.parse.letnonassoc.h2010` and `lay.parseerror.fixity.h2010`, test `reject`, as
2010 has no deviation for the last two (98's R1 and R9 are its text).

G2's audit (the roadmap's Status) took the 2,123 rows whose programs passed on the tip out of `Planned`, and its
follow-up, by the lead's rulings on it, the rows no milestone holds. The 254 `removed-in-2010` rows are `Removed`, and
five more with them, 98's `system` and `bracket`, which E1 mapped onto 2010's System.Environment and System.IO as
renames though no 2010 module has them. Five rows of buffering that no 2010 program can see (2010 has no `system`, and
41.3.4 gives a file open for writing one handle) have no test, and are met by reading, as are 48 rows of ruling 49 and
three whose `how` now says why. 2010's copies of 13 programs of `tests/hs` that name 98's ids, use n+k patterns or
import 98's modules serve 212 rows (`dec.note.funbind.star` stays `Planned`: its `(n + 1) * y = ...` is an n+k
pattern, which 2010 refuses, and its note is not in 2010's text), and copies of seven that cannot pin N18, with two
programs of its own that now pin it, serve that reading's ten rows, the seven then named in `unshared.tsv`; programs
of the table serve the flat `pat`, rules (t) to (v) of pattern guards and the LANGUAGE pragma's cases
(`tests/hs/language`'s, copied), N11's three rows as rhc reads the defects, `dec.gen.sig.identical` (a pattern binding
of two signed variables of unequal contexts, which 4.5.5 refuses before 4.5.2) and `mod.preludemods.98` (an import of
PreludeIO refused, pinning N23); and of the five programs of `tests/hs` that failed in 2010 mode, `mod.exp.trailing`
is no longer shared, its import after `{ ;` now seen, with a 2010 copy, and four are named in `unshared.tsv`, their
rows' other programs passing. Its new programs of `tests/hs2010/lang` are named apart from 98's (`NAME_h2010`, or a
2010 row's id), and `tests/hs/lang-nightly.txt` lists them, nightly by the lead's word on the budget: the 2010 clause
families stood near D41's 2,259 s in `make check`.

**Pattern guards in the trees** (`tests/runner/hsguards.sml`, `hs2010/guards/*`; the roadmap's D14). At `-O2` a
clause's pattern guard `p <- v` of a variable of its patterns is a test of Sestoft's tree (`HsMatch.guarded`), and
`bin/rhc --guards=opaque` keeps A's translation, each guard in its clause's right-hand side, as the trees' oracle.
Each job compiles a program at `-O2` both ways and wants the two bytecodes to print the same and end the same, a
value or a bottom: `hs2010/guards/NAME` the programs of `tests/hs2010/guards`, under `-XHaskell2010` over 98's
library, to GHC 9.4.7's output, each changed by the trees but one with a sharing budget of `hs/perf`'s form, which
each way's bytecode keeps; `hs2010/guards/table` the run programs of `tests/hs2010/lang` that have a pattern guard
(an `SBind` of a `Guard` in `--dump-ast`); and `hs2010/guards/corpus`, nightly, the 2010 corpus's run tier, run, and
its accept tier, compiled (Hackage's packages only with `RUNE_HS_HACKAGE`). The last two take
`--language=haskell2010` and are pending until it checks a program. HM04 to HM08 of rhc's mutants (a clause's arms
after its first dropped, an arm's test of the wrong variable, a clause with a `where` taken as arms, a run of guards
tried last first, a clause the tree does not take apart taken as arms) are each caught by `hs2010/guards/arms` or
`hs2010/guards/where`, and HM09, a guard's fall-through evaluated where the guard holds too (rule (c)'s `y` bound
strictly), by `hs2010/guards/fallthrough`'s budget.

**The generator** (`tools/generate/hs2010.sml`; `bin/rune-generate hs2010-programs --out DIR [--root ROOT]`). A 98
program that imports a module of 98's library, or names a row that 2010 keeps under a renamed module (812 of the
table's 905 changed rows: List's under Data.List and the like), is written again for `tests/hs2010`. Its imports
are rewritten by the table's import map, the notes `rename A -> B` of its `how` column: `import A (xs)` becomes
`import B as A (xs)`, so that the program's names, qualified or not, stay what they were; IO and System, which two
notes each split, become an import of each of their 2010 modules, a list or a hiding list parted by what each
exports by the table's rows `module M exports x`, side by side on the declaration's line, so that no later line of
the program moves; CPUTime, Directory, Locale, Random and Time, which 2010 drops, leave the program out. Its rows
become 2010's: the row of the same id where 2010 keeps it, else the renamed row that comes from it; a reading it
pins stays where a row it names carries it, and `deviation` goes. Its siblings are copied with its path made the
one it would have. A program that names a row 2010 removes, or changes beyond a rename, is left out, for its 2010
program is written by hand, and so is one that names a row of no test, which no program may name (rule 2: the five
rows of buffering that G2's follow-up gives no test); `DIR/skipped.tsv` says why of each, and `DIR/generated.tsv`
what was written. Over this tree it writes 235 programs and leaves out 73. What it wrote once the 2010 library had
the modules (the roadmap's M12 and M13) is in `tests/hs2010` (M13b), but for two programs whose code uses a name
2010 drops, `lang/lib.systemio.stdin_types` (`bracket`, `bracket_`) and `lang/lib.r.systemio.encoding_utf8`
(`system`), where no row they name is removed; each row of the library chapters that one of the 73 or the two
names says so in its `how`, and its 2010 program is written by hand. `hs2010/generate/tree` holds what
it writes over this tree to the 2010 table's rules where it would land, with no import left of a module 2010
renames or drops, and `hs2010/generate/faults` holds it to planted programs: a multi-line import list, a
qualified import with an alias, a literate module, a split import with a list, with a hiding list and qualified, a
dropped module, a removed row, a row changed beyond a rename, a row of no test, a row renamed that 2010 removes, a
name no 2010 module exports, and a program that needs nothing of 2010.

### The extensions' programs

`tests/hs/ext/{lang,errors,accept}` (the haskell2010 roadmap's track X; `HsLang.rhcExt`, the family `hs/ext/...`,
all of it `make check`'s) are programs of rhc's names of GHC's, in the forms of `tests/hs` (*rhc's tests*): each
compiled to both targets and run at both levels, or refused with its `.expected` text, by `bin/rhc` with the flags
of its `.cargs` (`-XNAME`), in 98 mode until a 2010 Main compiles (the roadmap's M12). No row of a table names them;
each says in its header what it pins and that GHC 9.4.7 prints the same, or refuses it too. Those of M21's deriving
names (`derive.*`): DeriveAnyClass's instances and their contexts, DeriveFunctor's `fmap` over each shape of field
and its refusals, DerivingStrategies' several clauses and each strategy, StandaloneDeriving's declarations with
their contexts as written, and each name off; GeneralizedNewtypeDeriving's (`derive.gnd.*`) and DerivingVia's
(`derive.via.*`) instances, a newtype's field's or a written type's dictionary cast whole (D37), over a newtype
its unit would box, made transparent, and their refusals; a class of several parameters given its types before
the data type in a clause (`derive.*.mptc`, GHC's tcrun031 among them, and `derive.kinded.mptc` with the class's
parameters bound at their kinds, KindSignatures), its refusals and the clause without MultiParamTypeClasses
(`derive.mptc.*`); and DefaultSignatures' (`defaultsignatures.*`) defaults at their own
contexts, an instance that takes one and DeriveAnyClass's, and their refusals. EmptyDataDeriving's
(`derive.empty.*`) derive for a data type of no constructor, which EmptyDataDecls reads (the roadmap's M7), and
refuse it without the name. Those of M19c's record names (`recordwildcards.*`, `duplicaterecordfields.*`,
`disambiguaterecordfields.*`, `nofieldselectors.*`, `fieldselectors.*`): `..` in each place a pattern or a
construction stands, over records of other modules by what is in scope, and its refusals; fields of one name in
several types, through exports and re-exports, an update told by its fields, and the ambiguities; a field named by
its constructor's type; a field without its selector, beside a value of its name, and NoFieldSelectors' probe, the
Report's selector (`fieldselectors.on`) against GHC's refusal (`nofieldselectors.selector`); and from the extension
corpus GHC's rn065 and T24381.
The lexer's and layout's names (M19d: `binaryliterals.*`, `hexfloatliterals.*`, `numericunderscores.*`,
`negativeliterals.*`, `lexicalnegation.*`, `multilinestrings.*`, `unicodesyntax.*`, `numdecimals.*` and
`nondecreasingindentation.*`) each have D36's probe both ways, the Report's reading of a valid program off and the
name's on (`*.off`, `*.on`), and GHC's own tests of the name where it has them (`*.ghc`: BinaryLiterals1,
HexFloatLiterals, NumericUnderscores0, LexNegLit; `multilinestrings` GHC 9.14.1's MultilineStrings, judged from its
source, as 9.4.7 has no MultilineStrings); the extension corpus's Unicode.hs of haskell-src-exts, accepted
(`unicodesyntax.hse`), and its UnicodeSyntax.hs, accepted with ExplicitForAll and refused at its `∀` without
(`unicodesyntax.hsesyntax`, `unicodesyntax.hse`); `∀` as `forall` (`unicodesyntax.forall`); a negative literal of
zero (`negativeliterals.zero`), NumDecimals' typing and its bounds, and the lexer's refusals: `∀` without
ExplicitForAll and `⊸`, an unterminated multiline string and a tab inside one.

## rhc's Core

rhc, the Haskell 98 compiler of the haskell98 roadmap
([plans/language/haskell98.md](plans/language/haskell98.md), M8), has its
tests under `tests/hs/core`, in `tests/ir`'s form, run by the family
`hs/core/*` (`tests/runner/hscore.sml`; tier `test-rhc`, part of `make
check`; `make test-rhc`), beside the families of `tests/hs` (*rhc's tests*,
above), which may take them in. A test is a file of Core text whose first line says
what to do with it: `; run: FLAGS`, run by `bin/rhc --lint=3 FLAGS
--read-core FILE` on Core's interpreter, its standard output held to
`NAME.expected` and its status to `NAME.exitcode` (0 where there is none),
and a run that prints nothing a failure, whatever is expected; `; dump:
FLAGS`, the same for a dump of a stage; `; fail: MESSAGE`, refused with
MESSAGE on standard error; `; refuse: FLAGS | MESSAGE`, refused with MESSAGE
when compiled through Mid with FLAGS, which make a fault of Core to Mid on
purpose (`--fault`, the roadmap's *rhc's mutants*): a suspension in a typed
slot, which MidLint refuses at the boundary into Mid, a force made a
cast, which form C's lint refuses as a force forgotten, and a use given a
type argument of a suspension's type, which Core to Mid's own check refuses
at lint level 2 (`fault-*.core`);
`; forces: N FLAGS`, compiled with the dump of Core to Mid, which holds N
`thunk_force` nodes, one for each force of Core, which the file counts by
hand (`forces.core`). `--accept` writes the `.expected` files, to be read
line by line. At level 3 rhc prints what it read, reads it back and
prints it again, so print, read, print is the identity on every test.
`tests/hs/core/lib/base.core` is what the run tests share, read before each
by its flags. A run reads `NAME.stdin` as its standard input where there is
one, and a test with a line `; files: own`, which writes files, runs each
time in a directory of its own.

rhc's runtime (`CoreRuntime`, the roadmap's M17: the Report's `prim*`,
written in Core) has `prims-*.core`, Core's primitives on their edges
(`Int` at 63 bits, `Integer` across the edges of IntInf's small range,
`Double`, `Float` rounded to binary32), and
`runtime-*.core`: strings unpacked lazily and at once (D24's A and B, which
print the same), files, standard input read across the edge of a chunk, the
classes and mappings of `Char`, and what the library's PreludeRuntime names
beside the Report's (`runtime-library`: arrays, an IOError's details, the
IO family's positions of files and errors of the system's), and the system's
family's (`prims-sys`: a command's exit, the environment, the program's name
and arguments, the clock and the zone; `prims-sys-files`: directories, a
file's kind, access, mode and time, a listing, renames and the working
directory); `runtime-rw`, a file opened to read and to write through one
handle, h_open's mode 3 (ReadWriteMode), its reads and writes turned and
sought. `end-*.core` hold the line an escaping IOError ends a program
with to the library's Show IOError, a user's "user error (TEXT)".
`lib/language/haskell/coreruntime`
(`tests/lib/language/haskell/coreruntime.sml`) holds the runtime's tables to
`lib/unicode`'s `CodePoint` at every code point below 0x100, every 1999th,
and the first and the last of each range and run of its data.

`hs/docs/help` (in `tests/runner/hscore.sml`; in make check, and skipped
where `bin/rhc` is not built) holds rhc's manual to its help: every option
`bin/rhc --help` lists is named, in code, in [rhc.md](rhc.md).

E1's eight programs, rewritten in Core (`knot`, `cafs`, `monad`, `classes`,
`nest`, `nest2`, `letpoly`, `exceptions`), print E1's hand-derived output,
`knot`'s count of evaluations of a shared suspension among it. Each rule of
CoreLint has its fault, `lint-RULE.core`, refused with its message, which
`hs/core/@rules` holds to `bin/rhc --lint-rules` in both directions. A
loop, an error no handler takes, a stack deeper than `--depth` and the
steps of `--steps` run out are one bottom: rhc says which on standard error
and ends with status 1 (`bottom-*.core`). `hs/core/@generated` runs 32
programs of Core's generator (`bin/rhc --generate-core=SEED`; the roadmap's
D55), each of which must pass CoreLint at level 3 and run to a value or to
the bottom the generator puts in its input, and `hs/core/@silent` holds the
judge of a run to failing a silent one.

Each run test is also compiled by rhc through Mid (the roadmap's M10: `bin/rhc
-o FILE`) at `-O0` and `-O2` to the register bytecode and run on its VM
interpreted and at tier 2 (`hs/core/vm/NAME`, `check`), and at `-O1` there and
at each level to the stack bytecode on the stack VM (`hs/core/vm-rest/NAME`,
nightly): it
prints what Core's interpreter printed and ends as it did, every bottom one
bottom, a status other than 0. E1's programs, each with a line `; ways: E1`,
also run nightly in E1's forty-five ways, twelve modes of the register VM and
three of the stack VM at each level (`hs/core/vm45/NAME`; the roadmap's D56
puts three ways of a run in `make check` and the rest nightly), and
`hs/core/@generated` compiles each of its programs too, which must print on
the VM what the interpreter printed and end in a bottom where it did. A test whose answer is the interpreter's alone
says why on a line `; vm: no: REASON`, and is the interpreter's only: one
whose answer depends on a suspension that raised being forced again, which
the interpreter puts back and form C leaves under evaluation (the roadmap's
D12; Haskell 98 cannot tell, since its `catch` takes `IOError` alone), one on
a bound only the interpreter has, `--steps` or `--depth`, and one that waits
on a milestone. A line `; residency: SIZE1 SIZE2` compiles the program with
each of two files of `tests/hs/core/lib` that define `size`, and holds the
most live with a collection at every allocation (`runevm --stats`) to the
same at both, at `-O0` and `-O2`, interpreted and at tier 2
(`hs/core/residency/NAME`: E2's `last` and `leak`, D12); a line `; budget:
SIZE1 SIZE2` holds what `--count` counts at the second to at most 2.2 times
the first (`hs/core/budget/NAME`), a sharing budget, rhc's policy and not the
Report's, which a lost share, growing exponentially, breaks (D6).

## rhc in units

rhc's separate compilation (the haskell98 roadmap's M21) has its tests under
`tests/hs/units`, run by the family `hs/units/*` (`tests/runner/hsunits.sml`;
tier `test-rhc`, part of `make check`). `hs/units/store` compiles
`tests/hs/units/store.sml` with Pickle, `UnitStore` and rhc's `RhcStore` and
nothing of a compiler, as `tests/lib/compiler/store.sml` tests Rune's store,
and runs it: an entry is found by its key and stands by its usages judged
against what is given now, an absent name present now refuses it (H1, H2);
one checked at a lower level of the lint is refused; a key is over every
member and its text (H8); the overlay is read before the layers, a layer is
read and never written, one configuration's entries are not another's; a
damaged code section is refused where it is read, which is only where it
is asked for; a head is read back as it was written.
`hs/units/named` builds `tests/hs/units/named.build` on Mid's layer of the
compiler, as rhc is built, and runs it: a unit's Mid text names another
unit's global, which `MidText.parseWith`'s `named` gives the other's stamp,
and every other name a fresh one. `hs/units/core/NAME` compiles each run
test of `hs/core` a VM runs as units (`rhc --units`): rhc's runtime, the
files its flags read and the test, each compiled apart to a unit file
against the units before it, taking what it names of them as their
interface gives it, and linked; what it prints is its `.expected`, and it
ends as its `.exitcode` says. `hs/units/warm` keeps a program of units in a
store (`rhc --units --store DIR --show-units`) and edits copies of
`tests/hs/units/warm`'s files: each step says which units it compiles and
which it takes from the store, links what a compile without the store
links, byte for byte past the header, and prints what it should. Nothing
edited takes every unit; a body's edit compiles its unit alone; a type's
edit compiles its users too; a unit put before another that declares a name
the other takes compiles that other, which takes it from there; and without
it again the other's first entry is taken. `hs/units/abi` holds an
interface's ABI facts (H9): a newtype its unit makes a box, which a unit
that gives it all its arguments takes as a box too, and a value of one unit
named as a constructor of another, taken as the value. `hs/units/main-poly`
compiles Mains whose main's type has `IO t` as an instance (5), a unit at
a time into a store of its own, again with Main taken from it, and whole,
each program as GHC runs it: main `undefined` with no signature, of type
`forall a. a`, and of type `m ()`, each failing as `undefined` does; and
main with a context, a class's instance at IO that prints, and a `Num`
defaulted; and `main = return 1` with no signature, at IO by main's type
before Rule 2 defaults its `Num` (D43, R160). `hs/units/warm-whole`
is `hs/units/warm` with `--link=whole`, the roadmap's C (*rhc's units* in
[units.md](units.md)): each unit is checked or taken, its Core kept, and the
link joins the units' Core, keeps what `main` reaches and compiles it whole
or takes it from the link memo; each step's program is also byte for byte
what a whole compile of the same files gives. `hs/units/drive` is rhc's
driver over a program of Haskell (`rhc FILE.hs --store DIR
--show-units`): `tests/hs/units/drive`'s Main and Lib, copies edited, each
step with the library's unit, Lib's, Main's and the link compiled or taken
as it should, what it prints, and its program byte for byte `rhc Main.hs`'s
whole compile; a body's edit of Lib takes Main by its reads' fingerprints,
an export Main does not read takes Main too, and a type's edit of a value
Main reads compiles Main; and a step that takes the library's unit parses
none of its modules. `hs/units/holes/CASE` holds E13's holes (H1 to H8,
the roadmap's *What a cache hit must satisfy*), each case of
`tests/hs/units/holes` a program and its steps, each step's modules written
over the last's with `want`, what it prints or `refused`, and `units`, if
there, a line for each unit the step's compile must say it compiled or took
(`NAME compiled`, `NAME taken`, `link` for the link): at each step the
units' compile through one store and the whole compile both give it, and
where they compile, the same program byte for byte; and the units' compile
through a twin store whose hits ask every usage (`RHC_HIT=asked`) takes and
makes each unit and the link alike, so that a hit of issue 37's A or B
stands exactly where asking every usage puts one. A name an import comes
to clash with (H1), an instance two imports away that moves a default (H2,
H4) and a default declaration edited, a derived instance's context grown
(H5), a fixity changed (H6), a module's exports grown under `module M`
(H7), a cycle's second member edited (H8), its unit compiled and its client
taken; E13's two GHC cases are among them. M22's SCC keys: `h8-group`, a
recursive type group across a cycle's two modules, which an edit of either
type moves as one, so that a client of the other is compiled, and a body
edited in the cycle, which compiles its unit and no client; `h8-split`, a
cycle split in two units of new names whose client is taken, since under
the link of the roadmap's C a usage names no unit, and taken again after a
body's edit. Six cases hold what probing the store under rhc found
(`docs/plans/build-cache-issues.md`, issues 25 to 27, 30 and 41): `class-default`,
a class's default given and taken away, so that an instance of another
module that leaves the method out is made again; `instance-chain`, an
import of an orphan instance's module taken from a module on the way and
given back, which moves a default of a module that imports neither (5.4);
`instance-chain-refused`, the same taking an instance out of scope, a
refusal; `instance-moved` (issue 41), an instance moved, the same, to a
module of the program the client's imports do not reach, a refusal;
`literate`, one text read plain and then literate (a step's
`rm` names the files it removes, and a step's modules are `.hs` and
`.lhs`), the last a text whose literate reading imports a module its plain
reading does not, which a header kept of the plain reading would leave
out; and `fresh-names` (issue 30), a unit made after one taken,
numbered as a build without the store numbers it, so that a comment in it
takes the link. Issue 37's A, whose premise is that a module's scope is a
function of its text and its imports' exports, has a case for each way an
import's exports move: `a-exports`, an entity added that the client does
not name, one that clashes with its own, and one it names taken away;
`a-reexport`, an entity re-exported, then the module's own in its place, a
body and then a type edited where it is defined; `a-module`, what `module
N` exports moved; `a-hiding`, a name hidden that the module stops
exporting; `a-qualified`, an import qualified alone; `a-instance`, an
instance moved from one module to another, which no export says;
`a-fixity`, a re-exported operator's fixity; `a-methods`, a method added
to a class imported with `C(..)`, and two classes' methods swapped, the
names exported the same; and `a-shadow`, an import that comes to name a
module of the program's own in place of the library's. B's `b-before` edits
one unit before and one after, and steps back to earlier states. Each hole
is a mutant of rhc's (`HU01` to `HU09` and `HU11` to `HU16`, H9's the
Prelude's names of `hs/iface/usages`, `HU11` a unit fingerprinted module by
module; `HU18` to `HU20`, `HU22` and `HU24` the wrong hits A and B would
make, caught by these cases and `hs/units/configs`), caught by its case;
`HU10`, a unit taken keeping its fingerprints unasked, `HU17`, A's digest
without each export's parent and sort, and `HU23`,
B's digest without the entries' sums, are `EQUIVALENT`, each with its
argument; `HU26` to `HU28`, what a unit gives with its type variables
as the checker numbered them or its source wrote them, are caught by
`hs/units/verify-order`, and `HU29`, an instance read without the module
that declares it, by `instance-moved`. Nightly,
`hs/units/random/CASE` walks each case's states (the k-th its steps 1 to
k) in an order drawn at random, through one store, with the same
comparison at each, so that an entry meets every edit and its undoing in
any order (`RHC_UNITS_SEED`, else the day's, which the log says).
`hs/units/snapshot` is hello against the snapshot (D45): a store one compile
made is a layer, read only; hello compiled with `--layer` and an overlay of
its own takes the library's unit from it, parses none of its modules and
compiles Main and the link alone, its program byte for byte the whole
compile's, and the layer is not written. `hs/units/default` is the store a
compile keeps by default (the roadmap's D58), `RHC_STORE` unset in a
directory of the job's: a plain compile keeps `.rhc` beside Main.hs and
nothing else, the next takes every unit and the link from it, byte for
byte, as does one with `--units`; a check keeps its units, which a run and
a compile then take; `--no-store` and an empty `RHC_STORE` write nothing,
and `RHC_STORE` names the store written. `hs/units/concurrent` runs two
compiles at once on one `.rhc`, twice: both compile, to one program, a
plain compile's, and a third takes every unit and the link from what they
kept. `hs/units/memo` compiles the same program through one store at each
level, for both instruction sets and without the strictness pass, coming
back to each: each program is the bytes a compile without a store gives,
and the link is taken only where a compile before had the same options
(issue 29). `hs/units/damaged` flips a byte in the head, the middle and
the end of each entry of a store, the store's own and then the same as a
layer: a compile after each gives the first's bytes, the entry refused and
made again, or stops naming the layer, never a crash (issue 28).
`hs/units/verify` holds `--verify-store`: a store as compiled passes, and
an entry planted with another compile's content, whose usages hold, is
taken by a plain compile and refused by `--verify-store`. `hs/units/trim`
makes every file of a store nine days old: the next compile takes every
unit and the link, and the trim, due then, runs after them (issue 34).
`hs/units/elsewhere` reads a store with a bin/rhc whose library is a copy at
another path: it takes every unit and the link, to the same program, and
`--verify-store` holds every entry, the snapshot's library among them, to
what it makes of its copy (issue 31). `hs/units/configs` compiles one
program, a cycle among its units, through one store at levels 0 and 2 of
the lint and -O2, coming back to each, and through a twin store whose hits ask every usage: each unit and
the link taken or made alike, and each program the bytes a compile without
a store gives (issue 37). `hs/units/verify-scopes` grows an import by
an entity its client does not name: the client stands by its usages, its
scope's digests as they were, and `--verify-store` holds the store, those
digests no part of what it compares, and HsLint's part of a unit numbered
by the unit, not by the units before it (issues 37 and 40).
`hs/units/verify-order` grows Lib by a value of its own before the
polymorphic one Main imports, then renames the parameter of a type Main
copies: Main is taken, and `--verify-store` holds the store after each,
Main's Core the import's type and the type's declaration with their
variables named by place, not as Lib's check numbered them or its source
wrote them; and Main, its comment edited, is compiled to the Core it was,
and the link taken (issue 40). Core in
units has its tests among `hs/core`'s, `tests/hs/core/units-*.core`: a unit
that takes a value of another by an import (`(import x TYPE)`) and a type by
a copy of its declaration, the units joined (`CoreUnits.join`) and run; an
import no unit defines, a type two units declare apart and an import at
another type than its definition's, each refused; an import printed and
read back, in a unit checked alone (`--typecheck-only`).

## A module's language

rhc's record of each module's edition and features (the haskell2010
roadmap's M4; [rhc.md](rhc.md), *A module's language*) has the family
`hs/language/*` (`tests/runner/hslanguage.sml`, tier `check`).
`hs/language/cases/NAME` runs each case of `tests/hs/language/cases`, a
directory with the program and `cmd`, the arguments of `bin/rhc`, a unit at
a time into a store of its own and `--whole`, at level 2: what it prints,
standard output, then standard error, then `status N`, is the case's
`expected` (written again with `--accept`), and the two ways print the
same. The cases are E4's per-module ones with the features in modules of
Haskell 2010, since a module of 98 reads only the editions its header
names: n+k patterns by the edition, by pragma and by `-X`; 4.5.1's example
refused in 98 and accepted under 2010 or `-XRelaxedPolyRec`; a 98 program
with a module of 2010; one cycle whose modules differ on RelaxedPolyRec,
only the 98 module's bindings refused; a literate file's pragma, and one in
its commentary; an unknown name in a module of 2010, at the name, and in
one of 98, unread; the header's shapes; dotted imports by edition and
by `--dotted-names`; a module of each edition in a program of the other,
run over the program's library, and its import of a module only the other
edition's library has, refused by name (`library-*`, the roadmap's M6);
the names of GHC's of the haskell2010 roadmap's
M19 (`ext-*`): each on by a pragma in a module of 2010 and unread in one
of 98, each on by `-X` and off by the header after it, one on and off by
`-X`, NoTraditionalRecordSyntax and NoDatatypeContexts by pragma, and
TraditionalRecordSyntax off and on again by `-X`; M22's extensions of
classes, each with a program it accepts, at GHC's output, and one refused
without it: a class of two parameters used from another module through
the store, instances at any types, an instance at a synonym, overlapping
instances by pragma and by `-XOverlappingInstances`, a use two instances
match refused, a context past the Paterson conditions and a method's
context on its class's variable; and M23's functional dependencies: mtl's
classes, MonadRWS and the lifting instances among them, and E12's
Collection, at GHC's output, a class with dependencies used from another
module through the store, an instance's context with a variable its
dependencies determine, and each condition refused by name (the name off,
coverage, GHC's `Mul`, a dependency not full, overlap, consistency,
improvement from a given, and `cls.inst.ctx.vars`'s program); and M20's
CPP (`cpp-*`): E5's P13a and P13b, a pragma under `#if 1` read and under
`#if 0` not; P13c, `#if` before `LANGUAGE CPP` a parse error, and under
`-XCPP` read; `LANGUAGE CPP` unread in a module of 98; an `#include` beside
the module and another in the file it includes, a diagnostic after an
`#include` at its own line, and a planted `#include` of a file outside the
program's directory refused; a literate module whose `#` lines stand
against its program lines, and one asking for CPP beside a name refused,
the refusal said (C10); `#warning`, `#error`, no `__GLASGOW_HASKELL__` and
`MIN_VERSION_` false; and `--print` of CPP's text.
M24's cases are X1's `forall.hs`, `forall` a type variable as the Report
reads it and refused under ExplicitForAll, and its `stv.hs`, whose meaning
changes only under ScopedTypeVariables; `forall` in a binding's, a local's
and an expression's signature, and a variable it leaves unbound refused;
a signature's, a pattern's and a class's variables in scope, over a
default at a default signature too, whose variables take its method's
order (`stv-defaultsig`); type arguments in a signature's order, and from another module through the
store, refused for a value of a module of 98, one without a signature,
one whose type has no variable and without the name; a method that does
not mention its class's variable, refused without AllowAmbiguousTypes;
and an instance's signatures, one more general than the method's type
refused, and without the name.
`hs/language/edits/PROGRAM` is E13's edit test:
eleven programs edited step by step, a pragma added, dropped or changed, an
edition by pragma, an ordinary edit, a file CPP includes edited (an import
it makes among it), the command line changed, each step
compiled against a store kept from step to step and with `--no-store`, at
level 2: the same bytecode, or the same refusal; the program's units the
warm compile makes are those the step names, the edited module's and no
importer whose reads give what they gave; and the library's units are
taken from the snapshot at every step. Two spellings of one set share a
unit, and a feature turned on against a store made with it off is refused
as without the store. `hs/language/names` gives each of GHC 9.14.1's 148
names of `tests/hs/language/names.tsv`, and the `No` form of each
extension, as `-X` to `bin/rhc --dump-ast` of a module of 2010: what is
supported or inert is taken, with its canonical name on (a supported `No`
form's off), what is not supported is refused so, and a name of no row as
unknown. `hs/language/resolution` compiles HsLanguage alone with
`tests/hs/language/resolution.sml` on lib/test/unit and holds its
resolution, GHC's replay of names over an edition's, to E13's 18 captures
of GHC 9.4.7's `:show language` (the modifiers a command line shows against
the edition it names, implications and a later `No` among them), and to E5's
76 probes of resolution alone, each a file of `tests/hs/language/probes`
whose header HsHeader reads after the probe's flags: the edition and the
names of E13's 25 that GHC turned on. The cases
`hint98-*` and `hint2010-*` hold D11's hints, a line after the refusal,
naming `-X` or the edition in a module of 98. `hs/language/prints/NAME` compiles each module of
`tests/hs/language/prints`, whose language its pragmas give, and its
`--print` and `--print-layout`, to the same bytes, at level 2: the
printers keep the header's pragmas (D6).

## The foreign function interface

rhc's foreign imports (the haskell2010 roadmap's M15; [rhc.md](rhc.md),
*Foreign imports*) have the family `hs/ffi/*` (`tests/runner/hsffi.sml`,
tier `check`, where `rhc` and `ffi-runtime` are; pending, as the 2010
suites' programs are, until `bin/rhc` checks a 2010 Main). Each program is compiled
with `--language=haskell2010` over a farm of `share/rhc` with
`tests/hs/ffi/share` laid over it: a test's sliver of Foreign.*
(`FfiSliver`, `Data.Int` and `Data.Word`, E10's prototype's), C's types
newtypes of `Int` and storage over CorePrimFfi's identities, which M14 and
M16 replace. `hs/ffi/programs/NAME` compiles each program of
`tests/hs/ffi/programs`, a directory with its `Main.hs` and modules, in
each of its ways, the lines of its `ways` or `-O0`, `-O1`, `-O2`, `-O1
--target=stack`, `units -O1` (a unit at a time into a store of its own)
and `interp` (checked and run on Core's interpreter), the words after
`units` and `interp` rhc's options, at level 2, and runs
each compiled program twice: every run prints the program's `expected`,
its standard output, its standard error's lines marked `stderr: `, then
`status N` (written again with `--accept`). They are E10's matrix programs
(`results/E10`): the four kinds of import, a pure import's strictness,
`<<loop>>` from a callback, nested calls and callbacks, a callback's
exception raised after the call and caught around it, 70 of them and in
another unit (`TwoUnits`), Opt's evaluation order in its seven
configurations, the gaps Rune's G02, G06 and G07 closed, and the callbacks
after a call that Rune refuses; the basic types E10 had not, `Bool`,
`Float` and `Char`; and a symbol of a library `--foreign-library` names
(zlib's `crc32`, `Libraries`). `hs/ffi/refused/NAME` compiles each program of
`tests/hs/ffi/refused` a unit at a time and `--whole`: both print its
`expected`, a refusal (8.4.2's types and visibility across units, 8.5.1's
entities and shapes, 8.4.3's uniqueness, `stdcall`, `foreign export`, an
unknown convention, and 98's parse error); a case with a file `plain` over
`share/rhc` alone, M14's `Int64` and `Word64`, which rhc does not pass yet
(64 bits, more than an `Int`'s 63; `Int64`). `hs/ffi/cost` holds a pure
import's call at `-O2`, over Haskell's own `abs`, to E10's marginal
figures under `bin/runevm --count`: 146.6 instructions, 344 bytes and 19
objects a call. Chapter 8's rows have programs of their own in
`tests/hs2010` (`ffi.*`), over the Prelude's types, `Foreign.Ptr`'s and
M14's `Data.Int` and `Data.Word` (`ffi.type.basic_intn`), and 10.5's
`foreign` productions a tour (`accept/syn10.fdecl.1_tour`) and two pins of
the optional conventions rhc refuses (`errors/syn10.callconv.2_refused`,
`.3_refused`); the rows of `foreign export` and HsFFI.h stay `Planned` by
D28, which their `how` says.

## The three oracles

**The output.** A program under `tests/` runs with `--checked` and its
standard output is compared with its `.expected` sibling; `.args`,
`.vmargs`, `.stdin` and `.exitcode` siblings fix the rest of the run
(`tests/runner/langchecks.sml`, shared by local and Windows ways). A
program's `.vmargs` may make it fail or stop early, but is never the only
thing that bounds it: run without them (by a harness that does not read
them, by hand), it still ends in modest memory -- `rt.gc_heap-exhausted`
grows a list of 300,000 cells, which 1 MiB of heap does not hold,
`rt.stack_limit` a recursion a million deep, which 1 MiB of stack does
not. This is the ordinary test. Each program is compiled
once by each compiler and run in every way (a VM and its options) that
`make check` has, each run in a directory of its own; `bin/rune-test run
--accept FILTER` writes what the selected tests printed into their
`.expected`, `.cwarn` and error files, to be read line by line.

**The counts.** `runevm --count` prints, at exit, the instructions
executed and the bytes and objects allocated (`runtime/runtime.c:285`). The
numbers are exact, and the same on every engine: the suites check that
the two compilers' bytecodes allocate the same bytes and objects
(the oracle `register` of `tests/runner/oracles.sml`), that the interpreter and every JIT mode report
identical counts (the oracle `jit` of `tests/runner/oracles.sml`), that the 32-bit and the
big-endian VM agree with this machine's to the byte
(`portability/count/*`, `tests/runner/portability.sml`), that the three Windows VMs do
(`tests/runner/windowschecks.sml`), that native code does (`AGENTS.md`, the
native rule), and that the compiler, `runedoc` and the benchmark programs
stay within their budgets (`tests/perf/*.budget`, `make perf-check`,
`bin/rune-budget`). Where cycles and seconds are noisy by percents,
a count is a number that either matches or is a bug.

**Byte-identical artefacts.** `make bootstrap` checks that the compiler
compiled by itself reproduces `bin/rune.rbc` byte for byte, and
`check-cross` that all host builds produce the same bytecode for every
test program, but for a compile in units by `smlnj32`, whose hash is its
own (`building.md`, *Bootstrapping*). This rests on the compiler
being deterministic: ordered maps, counter-generated stamps, reals passed
through as text.

`reproducible/counts` also repeats a small whole compile and a compile in
units without a cache, with a cold cache, and with a warm cache. Within
each case, bytecode and VM instruction/allocation counts must agree.
Sources, options, environment, and initial filesystem state are held
fixed: in particular the output exists before each run, so the checks
against overwriting an input perform the same work. Different cache
states and filesystem errors need different work and are separate cases.
Normal stages do not sample clocks or accumulate timing totals;
`--pass-stats` explicitly requests that measurement. Temporary names are
reserved by the OS and never enter emitted bytecode or cache keys.

For controlled variation, `bin/rune-test compiler-stress --seed 1 --runs 16`
uses a fixed pseudo-random sequence to vary the VM's nursery size and JIT
thresholds while it runs the compiler on the same source. Every eighth
case also verifies the heap. Each result must match the ordinary run's
bytecode and VM instruction/allocation counts. The commands and errors
are kept under the test output directory in `compiler-stress-SEED` for
replay with `sh case-N.command`; each command restores the working
directory, output-file state, and the runner's lint and arithmetic-backend
settings. Other inherited environment settings must remain the same.
The seed changes testing conditions only; normal compilation
does not choose random settings.

The example inventory covers top-level sources and sources one directory
below `examples`. `tests/runner/exampleprojects.sml` distinguishes standalone
programs from `.build` applications and their shared fragments. Example job
and artifact names include their directory, so root `hello.sml` and SDL's
`hello.sml` cannot collide. Unknown build entrypoints or unclassified project
members fail the inventory audit.

`check-cross` and `check-positions` compile the Win32 mock application through
`examples/win32/mock.build`, and `lib/ffi/win32/mock/contract` compiles the
shared Win32 contract against the mock and runs it, which needs no SDL. The
generated providers have focused compilation
gates: `make test-sdl-hosts` generates the complete SDL binding and compares
bytecode for both SDL examples across all seven Rune compiler builds;
`make test-win32-hosts` does the same for the native Win32 application using
both Windows ABI profiles and the pinned original SDK headers. These gates
compile the actual `.build` entrypoints without opening GUI libraries. Runtime
and real-desktop acceptance remain the separate SDL/Windows suites. Project
fragments are never advertised as standalone programs.

The rest of this page is about the second oracle, because it is the one
that is easy to break from outside the VM: a count that differs between
two runs of the same program is either a bug in an engine or a difference
in the input, and the input is larger than it looks.

## What the input is

[runtime.md](runtime.md) says the counts depend on the program and its
input alone, not on the machine, the pointer width, the heap size or the
collector's schedule. What the input includes, measured (a 50,000-object
program, `runevm --jit=off --count`, one thing changed at a time):

1. **The program's name and arguments.** `CommandLine.name` and
   `CommandLine.arguments` are strings on the heap, and a string's payload
   is rounded up to 8 bytes ([runtime.md](runtime.md)): the same program
   reached through a longer path allocates 8 bytes more for every 8
   characters of the path, with the same instructions and objects. The
   harnesses therefore run every program from a directory of its own under
   a fixed name (the oracle `jit` of `tests/runner/oracles.sml`: `cd "$out/$name"`, then
   `prog.rbc`), and a count taken by hand with the program's full path is
   not comparable with the harness's. The two sides of a comparison need
   paths of the same length, not only the same file name:
   the oracle `register` of `tests/runner/oracles.sml` ran its two VMs from directories named
   `stack` and `new`, two characters apart, and every program agreed until
   the directory above them got a name five characters longer and one
   program's name crossed a boundary of that rounding (16 bytes then) on one side alone. The current directory's name is the
   same kind of input for a program that asks for it: MLton's `lexgen`,
   `mlyacc` and `vliw` build the names of their inputs from
   `OS.FileSys.getDir ()`, and `vliw` walks that name a character at a
   time, 66 objects for every character of the checkout's path. Their
   counts were those of one checkout until the runner gave them a relative
   directory (`tests/external/mlton-bench/*.sed`).

2. **The kinds of the three standard streams.** A stream over a regular
   file or `/dev/null` has positions and gets the position closures at its
   first use; a pipe, a socket or a terminal has none
   (`lib/basis/runefile.sml:35-56`, `RuneFile.positions`, which asks
   `fileTell` once). Measured: a pipe on standard input instead of
   `/dev/null` is 17 objects, 408 bytes and 18 instructions fewer; a pipe
   on standard error instead of a file, 17 objects, 408 bytes and 12
   instructions fewer; standard output to a file instead of `/dev/null`,
   18 instructions fewer with the same bytes and objects. So a program run
   from a terminal, or with its output through `tee`, does not count the
   same as in a harness. The harnesses fix all three: standard input from
   `/dev/null` unless the test has a `.stdin` sibling, standard output and
   error to files (`tests/runner/langchecks.sml`, the oracle `register` of `tests/runner/oracles.sml`,
   the oracle `jit` of `tests/runner/oracles.sml`, `tests/runner/windowschecks.sml`). The
   portability runner lets the VMs inherit its own standard input
   (`tests/runner/portability.sml`), which is fine because every VM in
   the comparison gets the same one; that is the rule: both sides of a
   comparison get the same three streams, whatever they are.

3. **The clock.** It reaches the counts in two ways. Through control: a
   program that slices its work by CPU time does more per slice on a faster
   engine, so MLton's `model-elimination` benchmark allocated 79 GB on the
   stock VM and 76 GB on an instrumented VM four times slower, and printed
   a different search. Through output: a printed elapsed time is a string
   whose length follows the value, so MLton's `tensor` allocated 19 objects
   more on the slower VM. Such a program has no count until the clock is
   taken out of it: for a workload, shim `Timer` with a counter that
   advances a fixed amount per check (the census runs advance
   `checkCPUTimer` by 100 microseconds per call, about one inference of the
   timed run, so the sliced search does the same work everywhere) and keep
   every time out of the output. The basis tests that read the clock
   (`tests/basis/time.sml`, `timer_sig.sml`, `date_fmt.sml`) test
   properties of the values, not the values.

4. **Randomness and the file system.** A seeded generator is part of the
   program (MLton's `psdes-random` counts the same everywhere); entropy
   from the system, the order a directory lists its entries in, and the
   contents of a file the previous run wrote are input. A test that needs
   such a thing carries it (`.stdin`, `.args`) or makes it in a fresh
   directory. That a file exists is input too. The compiler refuses an
   output that is one of its sources, and asks by comparing the output's
   `OS.FileSys.fileId` with every source's (`src/driver/main.sml`): where
   the output is not there yet each comparison raises and is handled, one
   object, 32 bytes and four instructions more than where it is. The
   compiler compiling its own 50 files into a new file therefore counts 50
   objects, 1,600 bytes and 200 instructions more than into the file its
   last run left. A harness that compares two runs of the compiler removes
   the output before each (`bin/rune-measure census`, `tests/runner/censustrace.sml`).

What was measured and did **not** matter: address-space randomisation,
the environment (an empty one gives the same numbers), whether the VM was
named by an absolute or a relative path, whether an output file already
existed, `--heap-size` (allocation does not depend on collection), and the
JIT tier (the premise of the oracle `jit` of `tests/runner/oracles.sml`).

## Rules for a harness

* Run both sides of a comparison with the same three streams: standard
  input from `/dev/null` or the test's `.stdin` file, standard output and
  error to files. Never inherit a terminal.
* Run from the program's own directory under a fixed name, with the same
  `.args` and `.vmargs`.
* Compare the count line as text after stripping the prefix
  (`sed -n 's/^runevm: count: //p'`, the oracle `jit` of `tests/runner/oracles.sml`) and print
  both lines on a failure, as the oracle `jit` of `tests/runner/oracles.sml` does; a reader can then
  see at once whether the difference is 17 objects and 408 bytes (the
  streams), a multiple of 8 bytes with nothing else (a string's length)
  or something new.
* Run an experimental VM under `timeout` and `ulimit -v`; a runaway
  semispace has taken the machine down before.
* Counts may be taken in parallel and on a loaded machine; times may not
  ([performance.md](performance.md)).
* A program whose count depends on the clock is not a test and not a count
  workload until its clock is shimmed.

## Programs on a terminal

What a program shows on a terminal -- the REPL, a line editor -- is tested
by `tests/terminal` (`make test-terminal`, in `make check`; see
[plans/repl.md](plans/repl.md), D23). The scripts run through bin/rune-terminal on the runtime's
Pty interface. The SML interpreter supplies input, key and paste bytes, watches
Emulator frames, resizes the terminal and checks child status. Each scenario
owns its history/configuration directories, raw trace and final screen.
The runtime capability pty is independent of an external terminal program.
Windows scenarios run natively on ConPTY for both VM widths; rune-repl.cmd is
also exercised. The raw-mode restoration scenario reads actual termios flags
after normal return, exceptions, fatal errors, SIGTERM and SIGHUP.

The scenario language retains start, send, keys, paste, wait/waits/gone,
resize, expect, capture, exited and sleep. Exact expect waits for the requested
frame under a finite deadline, so a partial asynchronous redraw is not a
wrong final screen. Styles are compared through canonical SGR captures of
Emulator cells; OSC titles/marks are consumed without becoming screen text.

The raw route is bin/rune-terminal raw COLS ROWS SCRIPT -- CMD...; it preserves
write/until/quiet/winch/mark/report/dump and reports milliseconds separately
from deterministic byte assertions. It drains output while sending bounded,
nonblocking input chunks. The runner's own display is captured through a PTY
and ordinary streams, including progress, failures, resize and the final frame.
Human raw-event logs use SML string escapes; the REPORT label/number/ms fields
retain their measurement grammar. Raw bytes are kept separately in artifacts.
Faults exercise wrong frames, lost input, bad sizes, crashes after output,
floods, background children, raw-mode restoration and closed sessions.

## Harnesses that measure

Two C harnesses measure what a design costs on the machine rather than
what a program prints: `tests/layouts`, the heap-layout roadmap's layouts
(`make check-layouts`), and `tests/gcbench`, the collector roadmap's unit
costs (`make check-gcbench`; [plans/garbage-collector-v2.md](plans/garbage-collector-v2.md),
*The harness*). `make check` runs both but times neither: it holds them to
oracles that do not depend on the machine's speed. Every kernel of the
layout harness must give the same checksum under every layout and heap
size (`tests/runner/heapchecks.sml`); every experiment of gcbench runs at tiny
sizes with its own checks on (`tests/runner/heapchecks.sml`, a second or two):
the copies and marks reach every object, the barriers' remembered sets
find every old-to-young pointer, the sweeps free the dead bytes, the stack
scans agree, and the replay allocators keep every object whole and apart,
against their closed forms and a shadow heap. gcbench reads its counters
in the process with `perf_event_open` and goes on with the TSC where it
may not, so the check needs neither `perf` nor the permission to count.
Their timed runs are each directory's `measure.sh`, alone on an idle
machine and pinned to one core ([performance.md](performance.md); the
READMEs of the two directories).

## The scaling guard

`scale/*` (`tests/runner/scale.sml`; `make check-scale` and `make
scale-nightly`) holds the compiler to time linear in a datatype's
constructors and a match's arms, stage by stage, by counts rather than
times ([plans/performance/big-adts.md](plans/performance/big-adts.md), M1
and D1). Its programs are `bin/rune-generate adt SHAPE N live`
(`tools/generate/adt.sml`): fifteen shapes of a datatype of N
constructors -- the declaration alone, a function naming each, the same of
constructors of `int`, the inverses on N int and string constants,
polymorphic `=`, the datatype in a signature and a functor, a two-column
match, a list literal, a match missing its last arm, one naming every
fifth, half nullary and half not, a functor's parameter with
constructors of an abstract type, and a function of pairs whose first is a
variable in every clause (`wildfirst`) -- each in its live form, whose value
comes from the command line, so that no optimisation folds the match away
before Lower and Registers.

Each shape is compiled at 2,000 and at 8,000 on each path: the whole
program at `-O0`, `-O1`, `-O2` and `-O1` without the decision trees
(`notrees`), in units, at `--lint=2` at `-O1` and at `-O0` (`lint2`,
`O0lint2`), loaded by the REPL (`repl`), and analysed by the language
server's oracle (`lsp`: `tools/lsp/oracle.sml`, a cold check, a comment
appended and its check, the comment taken away and its check), always
without a store (`RUNE_CACHE` empty) and with no `RUNE_LINT` but the
path's. A stage's instructions and bytes allocated come from
`rune --pass-stats=count` ([ir.md](ir.md), *Options*), summed over the units
where there are several; the REPL's from `runevm --count`, less an empty
session's; the oracle's from each check's record. Each stage's two ratios,
from 2,000 to 8,000, must stay under 6: a linear stage gives 3.2 to 4.6,
an N log N one 4.73, a quadratic one 7 to 16. A stage of less than a
million instructions and bytes at 8,000 is not held.

rhc's shapes (`hs-fn`, `hs-case`, `hs-record` and `hs-eq`: E5's `fn`,
`case`, `record` and `decl` deriving `Eq`; and `hs-ofint`, `hs-pair`,
`hs-list`, and `decl` deriving `Ix`, `Read` and `Show` as `hs-ix`,
`hs-read` and `hs-show`; from `bin/rune-generate adt SHAPE N live --lang
haskell`) are compiled by rhc, with its library's snapshot, and counted
by its own `--pass-stats=count` ([rhc.md](rhc.md)), on the paths `O1` and
`O2`, at 500 and 2,000; `hs-fn` and `hs-case` on `O2` at 5,000 and 20,000
([plans/performance/big-adts.md](plans/performance/big-adts.md), M11, and
the haskell2010 roadmap's M31). Every stage is held, rhc's front end's
from the first (`startup`, which reads, checks and derives; `desugar`;
CoreLint's check; on `O2` the Core passes and their checks; `coretomid`)
and those it shares with rune from Mid on. On `O2` the Core simplifier
merges the cases a match leaves from the innermost out, each told what the
one below it holds, and floats the lets nested in a let's expression one
by one, Sestoft's order passes over the clauses whose first column the
tree has refuted at once, and `core-cheap` finds a constructor's strict
fields in a map made once (M31).
On `O2`, `hs-fn` and
`hs-case` at 20,000 are past the 400 inlinings rhc's own Core simplifier
allowed a declaration before the haskell2010 roadmap's D42, which made a
declaration's budget grow with its size (`budget`,
`lib/language/haskell/coresimplify_simp.sml`): the shared Simplify, which
grew by 9.8 across the cap, grows by 3.7. Their smoke compiles each at 50,
and runs it.

`tests/scale/expected.tsv` lists each stage still quadratic -- its shape,
path, stage and the milestone of the roadmap that fixes it -- and, as the
stage `fails`, a path whose compile at 8,000 stops on a budget (given 900
seconds, past which it counts as stopped). A shape
and path none of whose stages is listed is in `make check`, its whole
count held too; the rest are in the tier `nightly`, which holds their
other stages and fails where a listed stage no longer grows, so that a
milestone takes out the lines of what it fixed. A job prints each stage's
counts at 8,000 and its ratios. The nightly also compiles every shape at
100,000 -- 65,536 where every constructor carries an argument, as many as
the bytecode's tags hold -- with a stack of 64 MiB (`--stack-size`), and
runs it; a shape listed as `SHAPE big all MILESTONE` is expected to fail
there until then, and is not run. `make check` also compiles every shape
at 50 on every path, and runs what it makes, which holds the guard's
machinery to working (`scale/SHAPE/smoke`), and `scale/tags` compiles `fn`
and `args` at 70,001 at `-O0`: `fn`, whose nullary constructors' tags pass
65,535, compiles and runs, and `args`, of more constructors with an
argument than an object's header tells apart, is refused once, where its
datatype is declared, where the loaders would refuse the program
([plans/performance/big-adts.md](plans/performance/big-adts.md), defect 1
and D10); and rhc's `args` at 65,537 (`--lang haskell`), whose
constructor at position 65,536 has a field, more than rhc's tags of 16
bits tell apart, is refused by rhc once, at that constructor (the
haskell2010 roadmap's D42). `scale/hs-bools` holds rhc's bytecode linear
in the `Bool`s a program evaluates and asks nothing of, each such case of
which Core to Mid once made an `if` with the rest in both arms, nested
k deep 2^k (D42 too): `rune-generate adt`'s `strict`, a constructor of k
strict `Bool` fields built, and `seq`, a function that seqs k `Bool`
arguments, compiled at 12 and 16 on `-O1` and `-O2` and run, may grow
from 12 to 16 by 16/12 at most.

A change that must leave what the compiler makes as it was -- each fix of
the roadmap's milestones but those that change it on purpose -- holds it so
with `bin/rune-test gate COMPILER.rbc OUT` (`tests/runner/gate.sml`): run
with the parent commit's compiler and with the changed one, in the same
tree, it records the bytecode, exit status and
diagnostics of every compile of `tests/lang`, `tests/errors`, the Basis
Library suite, `tests/ir` (at `--lint=3`) and the other directories of
programs, the unit files of the programs with a datatype compiled in units,
and the bootstrap's, at lint 0 and 2 and in units; the two files must be
the same (`cmp`).

## An instrumented VM

A build that changes what the VM does per object, for an experiment, keeps
the second oracle as its acceptance test. The census VM of the heap-layout
roadmap widens every object header by a word and hooks allocation, stores
and the collector; it subtracts its extra word from the bytes it counts,
so its `--count` line must equal the stock VM's on every workload, and its
trace must add up to that line (the sum of the recorded sizes equals the
bytes, the number of records equals the objects). On 47 MLton benchmark
programs, the compiler and the perf programs it did, and the mismatches
that turned up on the large programs were all input: a pipe where the
stock run had `/dev/null`, and the two programs that read the clock. None
was the VM. Ported to the word layout for the second-generation
collector's roadmap, where the sum leaves the word's boxes out as `--count`
does, it did the same on 54 traces, and `make test-census` holds it to the
stock VM in every `make check` ([census.md](census.md)). The same
discipline applies to a VM with a new layout: the
objects and instructions of `--count` stay identical across the change,
the bytes move once, and the budgets are re-based in the commit that moves
them ([plans/heap-layout.md](plans/heap-layout.md), *Testing a layout
change*).

## When a count differs

1. Rerun both sides with the same streams, directory and name. A
   difference of exactly 17 objects and 408 bytes per stream is the
   streams; a multiple of 8 bytes with equal objects and instructions is a
   string's length, usually the program's path.
2. If the program reads the clock, take the clock out (above) before
   reading anything else into the numbers.
3. Same VM, different modes: `--jit=off` against each mode of
   the oracle `jit` of `tests/runner/oracles.sml`, which names the mode that disagrees.
4. Different VMs or widths: the layout of a value or an object
   ([runtime.md](runtime.md)); `test-portability` and `test-windows` say
   which VM disagrees with this machine's.
5. Two compilers: the oracle `register` of `tests/runner/oracles.sml` diffs the counts of their bytecodes, and
   `--disasm` shows where the code differs.

## Measuring a collector

A collector is judged by what it costs in time, memory and pauses, which
no count says, so the second-generation collector
([plans/garbage-collector-v2.md](plans/garbage-collector-v2.md), D1) is
measured against today's copier on a fixed set of workloads, with the
counts and the outputs as the oracle that it changed nothing else.

**The evaluation set** is `scripts/gc-eval.tsv`: the runs, their groups
and the groups' weights, fixed before any result was in (the roadmap's
*The workloads*). The bootstrap (with and without the JIT), `compile-sigs`
and `runedoc-page`; MLton's benchmarks, the 35 of the normal tier and the
14 of the GC-stress tier over 2 GB (`tests/perf/mlton-bench.txt`); the
lazy programs and the collector's named programs of
[examples/benchmarks](../examples/benchmarks/README.md), `binary-trees` at
depth 18; the latency workloads (`latency-ring` and `latency-map` with 10
MB, 100 MB and 0.93 GB live, `latency-static-map` with 200 MB); and Rune
compiling MLton. Groups weighted 0 0 0 are extras: the compiler from the
default 4 MiB heap, `compile-sigs --jit=off`, the strict twins of the lazy
programs, the static map at 20 and 800 MB.

`bin/rune-measure gc-eval CANDIDATE BASELINE` runs the set on both VMs, which
must take `--gc-log` ([runtime.md](runtime.md), *The collector's log*):
round by round, each run on one VM and then on the other, in an order that
alternates with the round, each under `ulimit -v` and `timeout`, `perf
stat` and `/usr/bin/time`, from its own directory with its standard input
fixed and the compiler's output file removed before it (the rules above).
Each run is scored by its round with the least task-clock, as candidate /
baseline: **T** the task-clock, **M** the peak resident memory, **P** the
mean of the ratios of the longest pause, the 99th-percentile pause (a
pause under 1 ms counts as 1 ms) and 1 - MMU at 10 ms (at least 0.01). A
group is the geometric mean of its runs, and each score the geometric mean
of the groups weighted by the set; the M and P columns sum to 95, a slip
found after the set was fixed, so the scores divide by the weight present,
and the report says so. `bin/rune-measure gc-eval-score` prints the runs, the
worst cases (the five highest ratios of each score, and every run more than
1.10 in T or M, which D1 forbids) and the scores, and lists as problems
every run that did not exit 0, a program of the catalogue that did not
print PASS, any standard output or compiler output that is not the
baseline's, and any run whose bytes and objects allocated (the log's end
line) differ from the others': a collector does not change what a program
allocates.

```sh
bin/rune-measure gc-eval bin/runevm-new bin/runevm                 # the set, 3 rounds
bin/rune-measure gc-eval --only boot-default,latency --rounds 1 NEW OLD
bin/rune-measure gc-eval --candidate-opts '--heap-fill 75' bin/runevm bin/runevm
GC_EVAL_LOCK='flock /tmp/rune-timed' bin/rune-measure gc-eval NEW OLD
bin/rune-measure gc-eval --score --out tests/out/gc-eval           # score again
```

The set takes about 30 minutes at three rounds on the reference machine
(15 a VM, half of it the GC-stress tier and the 1 GB runs, which are run
once), and the preparation a few more: the catalogue's programs compiled by
`bin/rune -O2 --lint` into the output directory (`tests/out/gc-eval`),
MLton's by `bin/rune-external benchmark --prepare` from `MLTON_BENCH`
(their runs are left out where it is missing). `--extras` adds about three
minutes. Rune compiling MLton is part of the set but runs only with
`--mlton-compile`: about 10 minutes a VM, 12 GiB of address space (the heap
capped at 5 GiB), so 20 GB of free memory, from MLton's sources at
`5fe943391` in `MLTON_SOURCES` with the order of its files in
`mlton-rune.txt` (`bin/rune-build setup-mlton DIR` makes them). Times need the machine to themselves: `GC_EVAL_LOCK` is a
command prefix under which each round is made, let go for a minute between
rounds so that others waiting for it have it, and a run waits until its
ulimit and 8 GB more are free (`GC_EVAL_MARGIN`). After an interruption,
`--resume` with the same options makes only the runs that are missing.

**Pauses** come from the log by `bin/rune-measure mmu LOG`: the pauses (a collection
that grows the heap is two passes, one pause), their longest, mean and
percentiles and a histogram, the collector's share, the heap and the peaks,
and the minimum mutator utilisation (the least share of any window left to
the program; Cheng and Blelloch, PLDI 2001) at windows of 1 to 200 ms, on
two clocks: the monotonic wall clock of the log's `t_ns` (never the
program's `Time.now`, which a virtual machine may step), and the
instruction clock, where each collection falls at its instruction count
and only the pauses are timed, which removes the mutator's own noise.
`--json` and `--row` are for scripts; `--self-test` checks the MMU against
closed forms and a brute-force scan.

**The 32-bit address space**: `bin/rune-measure gc-probe32` grows a program's live
data on `bin/runevm32` until the heap cannot grow, under a 2 GiB limit and
without one, and reports the most live data a collection completed with
(the copier: 255 and 512 MiB, where D1 asks for 768 MiB and 1.5 GiB);
`--latency` adds the latency window at its 32-bit size, 50,000 messages.
About half a minute.

## The air-gap kit

The kit is the test of what this machine cannot hold: strings past 4 GiB, arrays past 2^32 elements, byte arrays of
a terabyte, and `Size` at those sizes ([plans/lifting-limits.md](plans/lifting-limits.md), E8 and M9). It is
carried to the owner's air-gapped machine (Linux x86-64, 1.5 TB of RAM, RHEL 9.8 with glibc 2.34) as one tarball,
run there with one command, and reports one line that the owner retypes. Its sources are `tools/airgap/`:

| File | What it is |
|---|---|
| `big.sml` | the cases: one program, `big CASE SIZES`, which prints one line (`OK`, `SKIP`, `NO`, `EXN`) |
| `run.sh` | the runner, POSIX sh, since the machine the kit goes to has `/bin/sh` and nothing of Rune's but the kit (the shell scripts' inventory, `tests/runner/migration.tsv`, keeps it as an installer under test): each case on each engine as its own process, under `ulimit -v`, `--heap-limit` and `timeout`, then the summary line |
| `kit.sml` | the kit's tool, which the Makefile compiles into `build/airgap/kit.rbc`: `make` lays out the tarball, the Linux x86-64 part of `make dist`'s archive (`runtime/x86_64/runevm`, `lib/rune/rune.rbc`, `lib/basis`), `runevm-stack`, the case program in both bytecodes and as runeopt's native program, its source, and the manifest `KIT` (the digest of every file); `test` is `make test-airgap-kit`; `check-line` says whether a retyped summary line's two check characters match it |
| `expected` | the line `make test-airgap-kit` expects |
| `README.md` | the kit's instructions, shipped in it: the cases, the options, the codes of the summary |

`make airgap-kit` writes `dist/rune-big-<version>.tar.gz` (about 3 MB), and `make test-airgap-kit` makes it, runs it
here at 1/1024 of its sizes believing 4 GiB free (`run.sh --scale 1024 --mem-gb 4`), and holds its summary line,
without the commit and the check characters, to the first line of `tools/airgap/expected` that is not a comment.
That line is what the tree gives today: the cases that fail at today's limits are expected to fail, each with the
milestone that changes it written above the line. A change that moves a case changes the line in the same commit,
and says which cases moved; with the lifting-limits roadmap implemented it is `s1024 m4 49/49 F:- S:B02i:P` (B02
tries each maxLen itself, above the 1.8 GiB it is given at that scale, and skips).

Each case checks the maxLen it is about against its full-size target before it makes anything (`NO cap`, code `c`),
so its verdict is the same at every scale: a build whose caps are below the targets fails there here, and one that
lifted them can be tried at 1/1024. `run.sh --ignore-caps` drops that check, to try the cases themselves on
today's caps. The cases write and read at the indices around 2^32 with values that differ between i and i mod 2^32,
so a length or an index narrowed to 32 bits gives a wrong answer (`w`) rather than a pass. A pointer array past 2^32
elements needs 40 GiB, so B07 and B11 run past 2^32 only on the owner's machine.

The engines: `i` the register VM's interpreter (`runevm --jit=off`), `j` and `o` its JIT's tiers (`--jit=all`, every
function compiled at load, and `--jit-tier=2`), `s` the stack VM, `n` runeopt's native program, made when the kit
is made, since the machine it goes to has no C compiler. Every binary in the kit needs at most glibc 2.34
(`runtime/sys/glibc_floor.h`; [building.md](building.md), *Distribution*): `kit.sml` refuses one that needs
more and names the symbols. The VMs link `libgmp.so.10` (`AIRGAP_VM=bin/dist/runevm` links GMP in) and
`libffi.so.8`, as the native program does; RHEL 9 has both.

### Validating on the 1.5 TB machine

Everything the lifting-limits roadmap says about objects larger than this machine holds stays unmeasured until the
kit has run on the owner's machine. The kit tests objects to 2^46 bytes: `String.maxSize` and the byte arrays'
`maxLen` are 2^46 - 8, `Array.maxLen`, `Vector.maxLen` and `RealArray.maxLen` 2^43 - 1 (B00 prints them), lengths past
2^32 - 1 take the escape, and an image refuses an object that took it. It is run once from the master the
roadmap's milestones landed on, and again whenever a later change touches them.

**Before it is carried.**
1. Make the kit from that master: `make airgap-kit` (about 3 MB). It stops if a binary needs a glibc newer than 2.34
   and names the symbols.
2. Run it here first: `make test-airgap-kit`, which must pass with the line of `tools/airgap/expected`,
   `s1024 m4 49/49 F:- S:B02i:P`. B10's string does not take the escape at 1/1024, so it is saved and restored
   there; `N:B10*:r` appears at full scale. Any other line is a bug to fix before the trip: the kit cannot be
   debugged there.
3. Check `KIT` in the tarball: its line `glibc-needs` says 2.34 or less.

**What to carry:** one file, `rune-big-<version>.tar.gz`, on any medium. Nothing is built or installed there, and
nothing needs the network or root.

**What the owner checks first, on the machine:**

```
ldd --version | head -n 1                          # ldd (GNU libc) 2.34: at least KIT's glibc-needs
grep -E '^(MemTotal|MemAvailable|SwapTotal):' /proc/meminfo
df -h ~                                            # at least 10 GB free where the kit is unpacked
ulimit -v                                          # unlimited
cat /proc/sys/vm/overcommit_memory                 # 0 (the default) or 1
cat /sys/kernel/mm/transparent_hugepage/enabled    # whatever it is: written down, not changed
cat /proc/sys/vm/max_map_count
ls /usr/bin/timeout /usr/bin/sha256sum
```

and, once the kit is unpacked (below), in its directory:

```
ldd rune/runtime/x86_64/runevm rune/runtime/x86_64/runevm-stack progs/big-native | grep 'not found'   # prints nothing
```

- `MemAvailable` with the machine idle decides what runs. Each case's heap limit is what its program holds at its
  peak, an eighth more and a GiB (`run.sh`, `plan`), and a case whose limit exceeds `MemAvailable` is skipped (`M`):
  B09 (1 TiB) needs 1,299,871,852,133 bytes, so `m` of 1,211 or more in the line; B11 113.5 GiB; B08 and B06 78 and
  76.6 GiB; B07 39.7 GiB; B05 15.4 GiB; B12 12.7 GiB; B10 10.5 GiB.
- The disk: B10 asks for 5.4 GB free in `work/` before it saves (its image is then refused at full scale, so
  nothing is written), and B12 makes a 4 GiB sparse file there.
- `ulimit -v` must be `unlimited` or large: run.sh never asks for more than the shell has, so a limit of, say,
  100 GB refuses B09's and B11's mappings, which raise `Size` (`z`).
- `vm.overcommit_memory`: Rune reserves its mappings with `MAP_NORESERVE` (`runtime/sys/sys_posix.c`, `map_rw`),
  which mode 2 (strict) ignores: then every mapping counts against `CommitLimit` (swap and half the RAM by default),
  and B09 is refused (`z`). Mode 2 needs root to change (`sysctl vm.overcommit_memory=0`); if it stays, B09's `z` is
  read so.
- Transparent huge pages change how fast the first touch of a huge object is, not what the cases compute; the
  setting is recorded, not changed.
- `vm.max_map_count` (65530 by default): each chunk is a mapping of its own, and the kernel merges neighbours only
  where it can; a run with hundreds of thousands of chunks might reach it. B07 and B11 make the most; a failure
  there with `m` or `z` and this count at its default is the first suspect.
- No compiler, no network, no root: `timeout` and `sha256sum` are coreutils, which RHEL 9 installs; the `ldd` line
  shows that every binary of the kit finds its libraries.

run.sh writes all of these into `work/run.log` itself.

**The commands there:**

```
mkdir -p ~/rune-big && cd ~/rune-big
tar xzf /media/usb/rune-big-VERSION.tar.gz
cd rune-big-VERSION
sed -n 's/^glibc-needs //p' KIT                    # 2.34 or less
sh run.sh --only B00,B01                           # a few seconds: every engine starts and B01 passes
sh run.sh 2>&1 | tee screen.txt                    # the run: about an hour
```

Run it on an otherwise idle machine, as an ordinary user. An abort, a crash or a hang ends one case and the run
goes on; nothing needs watching. If B09 is skipped with `M`, free memory and run `sh run.sh --only B09` alone.

**How long it takes:** the whole kit at 1/94 of its sizes (`--scale 94`, the largest at which B09 fits 14 GiB) took
39 s on the development machine, B09's 11.7 GB byte array the longest at 17 s. Scaled to full size that is about an
hour: B09 about 27 minutes, B11 about 5, B07 and B08 2 to 3 an engine, the rest under a minute; B02 skips at once,
every maxLen being far above 70% of memory. The timeouts allow about four times these (B09 4,600 s, B11 1,300 s,
B07 640 s, B10 396 s); every case at its timeout would be about ten hours.

**What to send back:** the last line, retyped exactly. With every case passing and B09 run it is

```
RUNE-BIG VERSION s1 mNNNN 49/49 F:- S:B02i:P N:B10*:r #cc
```

for example `RUNE-BIG f86b0468f s1 m1348 49/49 F:- S:B02i:P N:B10*:r #n6`: 59 characters. B02 skips (`P`) at full
scale, and B10 passes by refusing its image cleanly (`r`). With less than 1,211 GiB available B09 is skipped too:
`RUNE-BIG f86b0468f s1 m1100 48/48 F:- S:B02i:P,B09i:M N:B10*:r #wy`. Each failing group adds about 9 characters, as
in `RUNE-BIG f86b0468f s1 m1348 48/49 F:B07n:w S:B02i:P N:B10*:r #pj`. On a second message, if asked: the three
lines of one case from the log, `grep -A3 '== B07n' work/run.log`.

**How it is read:**
1. Check the line, in the tree after `make airgap-kit`: `bin/runevm build/airgap/kit.rbc check-line 'THE LINE'`
   (`check ok: n6`, or `check differs: ...`; the two characters after `#` are each byte times its place, mod 1296,
   in base 36). A mismatch means a slip in copying: ask again before reading anything.
2. Check the run: the version is the kit's; `s1`, a full-scale run; `m` 1,211 or more for B09 to have run (1,210
   may or may not); no `K:` (no file of the kit changed); `N:B10*:r` present.
3. Read the failures (`F:case engines:code`; `*` is every engine the case ran on). Each is a regression in the
   milestone of the lifting-limits roadmap named:

| Code | Means | Where to look |
|---|---|---|
| `c` | a maxLen is below the case's full-size target | the caps: `rt_max_length` (M5), the escape's 2^46 (M6) |
| `w` | a wrong answer: an index or offset past 2^32 wrapped, an equality wrong, a value lost | B05, B11, B12: a length narrowed to 32 bits (M6); B07: the cards of high indices (M4) or a field index (M6); B10: an image that took an escaped object (M6) |
| `z` | `Size` where none was expected, or not `Size` where it was | B05-B12: a cap below the maxLen, or a mapping the system refused (`ulimit -v`, overcommit mode 2); B03, B04: the synchronous `Size` (M3) |
| `e` | another exception | the log's stdout line names it |
| `h`, `m` | the VM stopped at the heap limit, or out of memory (status 2) | a request the synchronous `Size` does not cover: a collector's table, a table that grew with the object (M4) |
| `q` | the equality budget or worklist (status 2) | removed by M1: a regression |
| `o`, `f`, `a` | stack overflow, a fatal error (a VM bug), another status 2 | the log's stderr lines |
| `k` | killed by a signal: a crash, or the kernel's OOM killer | a heap or address-space limit too high for the machine, or a crash past 2^32 |
| `t` | the timeout | a pass in proportion to an object's size where there should be none |

   Skips (`S:`): `M` memory (B09 below 1,211 GiB), `D` disk, `E` an engine that cannot start there (glibc, a missing
   library: the `ldd` line above), `P` nothing the case could try (B02 at full scale, always). Notes (`N:`):
   `B10*:r`, B10 passed by refusing the image cleanly.
4. Each case that passed turns the claims it covers from inferred into measured, with the kit's version; each
   failure is a defect against the milestone the table names, and the kit is run there again after its fix. The
   line is recorded in the roadmap's *At the close*.

### Huge objects here: `make check-big`

`make check-big` (`tests/big/check-big.sml`; the lifting-limits roadmap's M5, M6) runs the kit's cases at the
largest scale this machine holds, outside `make check`: it wants 16 GiB free (`CHECK_BIG_MEM_GB`) and most of an
hour. It makes the kit, unpacks it under `build/check-big`, and runs `run.sh` in rounds, every case under its own
plan and with its caps checked: at full size B05's string of 2^32 + 16 bytes, B10's image of one (refused: an image
holds no object of the length escape) and B12's file of 2^32 + 10 bytes read whole; B06's and B09's byte arrays of
2^33 bytes (1/8, 1/128), the escape's too; B07's pointer array (young values stored at high indices across minor
and major collections) at 1/4, B08's reals at 1/8, B11's vectors at 1/16, every engine each case has. B00, B01
(every `maxLen + 1` raises `Size`), B03, B04 and B13 run at full scale; B02, objects of exactly a maxLen, wants a
machine of 2^46 bytes. Then the 32-bit VMs, `bin/runevm32` and `bin/runevm-stack32`, run
`tests/big/longest32.sml`: a byte array of `Word8Array.maxLen` (2,147,418,104 bytes) at start, and `Size` for a
second while it lives, which no 32-bit address space holds. Each case runs alone under `ulimit -v`,
`--heap-limit` and a timeout of its own, as `run.sh` plans them, and not under the test runner, whose address-space
limit would refuse these sizes. A round passes with no failure (`F:-`) and at least one case run; a case the
machine's memory or disk cannot hold is skipped and said. The summary is `build/check-big/summary.txt`.

## Windows text boundaries

`make test-windows-text` is the focused Unicode and long-path suite, included
in `make test-windows`. It needs both MinGW toolchains and Windows execution.
The native helper creates and inspects fixtures with wide APIs; SML probes
exercise each VM, including fork from a Unicode executable, directory and
stream recovery under a long path, and native compilation of `λ.sml`.
The `windows/text/*` SML jobs own compilation, staging and verdicts, with a
shared preparation dependency and separate native-oracle/four-VM cases.
Logs are in the run's `windows/text` directory. Each worktree stages private
fixtures on NTFS using `bin/rune-windows directory`; a WSL sandbox that blocks
interop must run this target outside that sandbox. `platform/windows-text-faults`
rejects empty/mislabeled output, failure after PASS and nonzero/timeout exits.

Native host laws use `bin/rune-laws-hosts [--compare] [HOST...]` and the
`test-laws-hosts` runner tier. The shared `MatrixModel`, `MatrixProbe`,
`MatrixHost` and `SmlScan` modules own configuration identities, capability
probes, compiler diagnostics and source dependencies. Every selected host has
collection and comparison jobs; MLKit jobs share the matrix pool.

`LAWS_HOST_TIMEOUT` bounds program execution (default 600 s). Linked
compilation has its own `LAWS_HOST_COMPILE_TIMEOUT` (default 600 s); the
former driver left these compiler calls unbounded. The default memory cap
is 8192 MiB. `LAWS_PROGRAMS` selects generated ASCII program names through a
bounded GNU grep PCRE adapter and must be a single-line expression. Empty
selection uses every program. The adapter is required only for that option.
The source scanner handles strings and nested comments independently of Rune.

The official SML/NJ32 110.99.9 Word64 startup defect is recorded as property
framework unavailability, with a result for every selected law and a named
skip. The legacy Python host-law driver is retired. The part-two roadmap records
full comparisons, controlled host configurations and the observed native GC
failures separately. A failed law program is recorded and collection continues
with later programs; controller errors fail comparison and cannot become passes.

The documentation consistency checks use `bin/rune-doc-check` and are named
`documentation/{features,signatures,claims,notes,annotations,faults}` in the
runner. `make check-docs` also checks generated pages and lint with runedoc.
Signature and annotation generators write private output; SML compares it
with the committed files. Generation remains a separate Make operation.

`bin/rune-doc-check mutants [-j N] [-n PER_FILE] [FILTER]` samples the same
14 Basis sources and evenly spaced mutation sites as the former driver.
Each target has a baseline dependency, each mutant has a collection and a
verdict case, and the final report depends on collection. `SURVIVED` fails its
named verdict case while the complete results and summary remain available
in `tests/out/mutants`. The former script exited successfully for survivors;
this stricter exit behavior makes the adequacy result usable in automation.
`STILLBORN` means an ordinary compiler diagnostic; a failed producer, missing
bytecode, controller crash or failure before the first law fails the job.
The property seed and environment are inherited; the default law idle limit
is 30 seconds and the sample count is 20 per file.

### Mutants of the compiler

`make test-compiler-mutants` (tier `test-compiler-mutants`,
`tests/runner/compilermutants.sml`) takes about an hour and a quarter at eight
jobs, 7.6 hours of CPU, so it runs as a job of its own in the nightly
workflow and not in `make check`. It asks which check
catches which bug seeded in the compiler (plans/correctness/linting.md, E3
and M4). Each of its 68 mutants (`tests/runner/compilermutantlist.sml`) is
one or more exact edits of the compiler's sources -- a type substitution
dropped, a representation swapped, a fix reverted -- built with
`bin/rune.rbc` into a compiler of its own. It compiles a fixed corpus as
`bin/rune.rbc` did, at level 0: `tests/lang` and `tests/perf` at `-O0` and
`-O2`, 24 tests of the Basis, a sample of `tests/lang` on the stack target
and in units (`--units`, and `--units --whole -O2`), `tests/errors` for the
mutants of the elaborator and Translate, a dynamic module and the program
that loads it (`tests/compiler/mutants`), a functor of an earlier unit
inlined (`tests/units/functor-earlier`), a functor's function kept in its
unit (`mod.functor.functions_capture`, in units), and the bootstrap. An
item whose bytes differ exercises the mutant; up to 160 of those are
compiled again at level 2 and run in each of their ways against
`bin/rune.rbc`'s runs (run twice; an unstable run gives no verdict). Where
no byte differs, a quarter of that sample of the corpus and its extra items
are compiled at level 2 still, for a mutant only a lint sees. Each mutant's job says what saw
it -- `LINT` (which lint, after which stage), `OTHER` (the compiler
stopping, a program of `tests/errors` accepted, the VM's loader or checks,
the output, `-O0` against `-O2`, the bootstrap's stage two), `UNCAUGHT`,
or `UNEXERCISED` -- and the summary, with how many of the 27 a lint caught in
E3 one still catches, is in `tests/out/compiler-mutants`.
A controller that breaks is a FAIL, never a verdict; the good compiler's
lint refusing an item it compiles is one too, and so are a mutant that no
longer compiles, which seeds nothing, and a mutant of `lintCaught`, the 54 a
lint catches, that a lint no longer does (add one a lint comes to catch). `COMPILER_MUTANTS=E01,M02`
runs those mutants alone, and `COMPILER_MUTANTS_QUICK=N` keeps the first N
items of each part of the corpus, to try the harness.

`make check` holds the mutants to the sources between those runs, as they
went stale unseen when nothing did: `compiler-mutants/prepare` applies every
mutant's edits, and `compiler-mutants/built-ID` builds each one, about 7
minutes of CPU in all. It says nothing of what catches them.

### The checks of the cache

A hit claims that compiling the unit again would give the entry
([units.md](units.md), *Checking it*, and `tests/incremental/model.sml`). That
rests on a key covering what a compile reads, and the compiler's reads, spread
through every pass and table, and the key, kept by hand, are two pieces of code
that nothing ties together but tests. A scenario says what its author thought
of; when anyone looked, real holes appeared (build-system roadmap, E18). So each
premise has a check of its own, independent of the scenarios, in `make
test-incremental` and so in `make check`, as a scenario of
`bin/rune-incremental`:

| Check | What fails it | Where |
|---|---|---|
| The flags oracle, `flag-*` | an option or a `RUNE_` variable of the compiler's sources with no row saying whether it reaches a key; a row's claim not holding, each way: through a cache filled without the setting, a build with it against the same build without a cache, and the other way about, in exit status, bytes and text; and each setting of the language once more on a library's file (`flag-lib-*`): the library's unit compiled again where the setting reaches it (`--or-patterns`, `--no-unicode-lints` and the configuration's), and taken where it does not (`--default-type`, `--unicode`, `--allow-prim`, the input files') | `tests/runner/cacheflags.sml` |
| Fact edits, `fact-*` | an edit that flips one fact a fingerprint or the configuration holds, the value's name and type kept, compiling other units than the row says, or differing from a build without the cache | `tests/runner/cachefacts.sml` |
| Root blanking, `blank-*` | a root of `CompilerState` that changes what a compile makes when it goes back to its baseline, and that `tests/incremental/roots.tsv` does not say what covers | `tests/runner/cachechecks.sml`, `src/driver/cachecheck.sml` |
| Verification of all hits, `across-*`, S98 | `--verify-cache` finding that an entry taken across a unit that changed is not what compiling the unit gives | the same |
| Random edits, `@mutate`, `@mutate-verify` | a warm build that disagrees with `--no-cache`, or that `--verify-cache` refuses; a build that fails whose plan `--verify-cache` refuses. Among the edits, a fixity directive changed, added, removed, made `nonfix` or put in a `local` that keeps it or drops it, so that the files after it parse another way, or not at all (`tests/incremental/fixity`) | `tests/runner/mutationchecks.sml`, `tests/runner/mutationproject.sml` |
| The model, `model` | the model of a hit saying otherwise than `tests/incremental/model.expected` | `tests/incremental/model.sml` |
| The fingerprint oracle, `fp-oracle` | a field of a binding, or a fact of the tables a fingerprint reads by hand, changed alone, moving a fingerprint in other layers than the description of the codecs marks it in (`tools/codecs/compiler.sml`), or a sameness not saying what the description has it compare; or a kind of field or fact the program does not change | `tests/runner/cachechecks.sml`, `UnitBasis.fpOracle` ([units.md](units.md), *The fingerprint oracle*) |
| Unit by unit, and the mask, `warm-unit-*` | a unit compiled alone, while every other is taken from the cache without its basis, that is not what its entry holds: under its view, what its text names loaded by need, or under the mask of its entry's usages, each structure cut to the paths they name and only the units their binders reach loaded | `tests/runner/warmchecks.sml` |
| The racy cases, `warm-racy`; up to date, `warm-uptodate`, `warm-uptodate-index` | a warm build that differs from one without the cache after an edit the stat memo or a memo could miss: of the same size within the second of a build, the old text back with its old times, an edit with its time put back, the output overwritten or removed, a new name, a `library.build` above a unit, a Basis Library file edited under an index of the frozen layer or of the overlay | the same |
| The plan, `warm-plan`, S131 | a build that reads, lexes and parses other files for its plan than the edit and the fixity it moved say ([units.md](units.md), *A warm build*): the file edited; after a fixity directive changed, added, removed, made `nonfix` or put in a `local` that drops it, the files after it; after one put in a `local` that keeps it, that file alone. A warm build that differs from one without the cache, where a file's text is the same and the fixity before it is not; `--verify-cache` finding what the store keeps of a file is not what reading it gives | `tests/runner/warmchecks.sml`, `tests/runner/incrementalextra.sml` |
| Two roots, one store, `warm-index-roots`, `warm-plan-roots` | two copies of the Basis Library under two `--lib` roots, built in turn through one store, not keeping a record of each one's index there, or a build from one writing again the record of the other's; in units, the same of each root's plan | the same |
| Where the store is, `store-place` | a build, a build of another first line, a build run from below the root, a file given by itself or the REPL's `use` keeping a store anywhere but beside the workspace's `rune.workspace`, or two builds of one workspace not sharing it; `RUNE_CACHE` or `--cache-dir` not moving it; with no workspace, none beside the build file | `tests/runner/storechecks.sml` |
| Trimming, `store-trim` | a build after the store was trimmed -- to sizes from the whole down to a byte, by age by hand and after a build, every other file and every third removed -- that differs from one without the store; a build after a build that trimmed compiling what that build took; a trim of the frozen layer, or a limit that is none, not refused | the same |
| Damage, `store-damage` | an entry damaged where it still reads, its hashes kept -- in its head so that it stands, or in its first section -- taken rather than compiled; a damaged Mid read by a build of the units' code, or taken by `--whole` | the same |
| Stale entries, `store-heads` | a lookup through a store with stale entries under a project's keys hashing more of the store than one through a store of its entries alone | the same |

The roots come from `CompilerState.names`, not a list: a new root needs no line
until a compile reads it. Blanking cannot see a flag left at its default, which
is what the oracle is for, and the oracle cannot see state no option sets, which
is what blanking is for. `blank-*` takes three small groups, twelve units, each
child a fork and a small compile. By hand, `RUNE_BLANK_ROOTS=FILE` makes any
compile with `--no-cache` do it, of the input files or of the units
`RUNE_BLANK_UNITS=A,B` names.

`--verify-cache` compiles each unit it finds. An entry whose usages hold by
binder must be the same bytes. One that holds by fingerprint names the old
unit, so what is compared is the same thing made from each side: the entry
loaded with its names remapped as a build would, and the unit compiled, each
with its basis written again from what loading it left, without what only a
hash reads, and its code read and written, a unit's identity left out. It
compares an entry's basis and code, not its Mid, and an entry that does not load
in a session that compiled the units before it is what a build would miss, and
says so under `--explain-rebuild`. Build-cache issue 15 closed with M4's step 2
of the build-system roadmap, since a basis written again is the same bytes.

They are 99 tests of `make test-incremental`: 500 s of CPU, of which the
flags oracle's 66 are 167 s (2026-11-03). `make test-cache-random`
is the random edits at length, 150 steps of each small project with every warm
build verified and 12 of the compiler's own sources, in the nightly tier; a
change to a key runs it. `RUNE_CACHE_SEED=N` draws other edits.

A unit compiled under the mask, `RUNE_VERIFY_UNIT=NAME` with `RUNE_VERIFY_MASK`
set (NAME its file or its logical name), sees only what its entry's usages
name, and the tables by stamp only what the units their binders reach put
there: it sees a read of a table the usages do not name, which no root
blanking can, since every root is at its value. Without `RUNE_VERIFY_MASK` the
unit sees its view, what its text names (units.md, *A warm build*), as a build
on the warm path does; with `--explain-rebuild` either says how many units it
loaded. What the mask leaves: the units a used unit's basis names, whose
tables are all there, used or not.

What these do not do. The fingerprint oracle changes what the description
marks, and a fact of the tables it knows of: a fact a fingerprint should read
and nobody wrote down is what the fact edits and the mask are for. A type is
changed as a whole or in its first type variable's equality, not part by
part. `rune-repl`'s own options are not in the flags oracle's rows, and a
pass of these on small projects says that they ran there, nothing more.

**The mutants of the cache** (`tests/runner/cachemutantlist.sml`, E18's and those
added for each check) are built as the compiler's are, and run in
`make test-compiler-mutants`, or alone by `make test-cache-mutants`. A compile
of a corpus sees none of them, so each names the checks that must fail on it and
what they must say, and the tier fails where one does not;
`compiler-mutants/cache-control` runs those checks with no mutant, which must
pass. `make check` holds them to the sources through `compiler-mutants/prepare`.
A1 to A6 are a virtual or dynamic functor's ABI (the build-system roadmap's
M21): A1 to A4 make it another -- its version, its calling convention, the
records' slots in another order, the descriptors in another -- and a module
of the mutant is refused by a client of `bin/rune` when it loads it (S128 of
`tests/incremental/SCENARIOS.md`); A5 and A6 take a signature out of the
fingerprint, and a module of another signature with the same slots is then
taken (S129, S130). C5 and C14 are the store's
(the build-system roadmap's M7): an entry's sections, or its head, not held to
their hashes, so that an entry damaged where it still reads is taken, which
`store-damage` sees. P1 keeps what a file is to the plan by its text alone, as
E15's plan memo did, not by the fixity before it: S131 sees the program take
the Basis Library's file a parse that failed before named, and `warm-plan` a
fixity edit read one file where it should read those after it; random edits
of `tests/incremental/fixity` with `--verify` see it too, 9 builds of 50.
The 13 that survived E18:

| Mutant | What it drops | Issue | What became of it |
|---|---|---:|---|
| F1 | `valFacts`: `Translate.primAliases` | | Harmless to a compile: a value bound to a primitive is a function that applies it, so `Expand.primGlobals`, which the fingerprint also hashes, says the same. `F14` drops both, and `fact-primfunction` and `fact-primdirect` catch it; since M5, `fp-oracle`, which changes the fact alone |
| F4 | `valFacts`: `Expand.primGlobals` | | `fact-primfunction`: the client reaches the function by a structure's other name, so that its usage is the structure, and no `inlv` says what the function is |
| F5 | `fpAnchored`: which value, the anchor | 8 | `fact-anchor`: a structure's other name made to reach another value of the type, which a remap by the old path would find wrongly |
| F6 | `fpConinfo`: a constructor's tag | | Harmless to a compile: a constructor's scheme names its type, and the definition holds the constructors in order, which is what a tag is; since M5, `fp-oracle`, which changes the tag alone |
| F9 | a definition: a type name's equality | 16 | `fact-eqname`: an abstract type, whose definition is nothing else |
| U3 | the usage `fun` | | Harmless since the build-system roadmap's M4: an application calls the functor's function, whose global no path reaches, so where the functor's unit changed an entry that calls it is not remapped and its unit is compiled (`its entry names ... a name no path of it reaches`), and where it did not nothing changed. `across-project` saw it only while an entry exact by its binders that named a changed unit failed to load; such an entry is taken across now |
| U4 | the usage `inl` | | `fact-inlfunctor`: E18's scenarios had no marked functor outside the Basis |
| K1 | the key's `allow` | | `flag-allow-prim`: filled with the flag, built without it |
| K5 | the configuration's `inline-val` | | `fact-markvalue`: the mark taken out of a build file |
| C1 | a unit still in the session is a bar to a fingerprint | 21, 23 | S75 on the mutant's REPL, which the tier builds: in a batch build two units of one name do not arise |
| C3 | `absent`, the units an entry's code names | 4 | S99: an entry planted in a program that takes nothing across a change, the one place nothing else refuses it |
| C6 | a unit that keeps identities takes none across a change | 15 | S61, on the reason: with the guard gone `absent` refuses the entry, and the build is the same |
| C9 | a signature's usage fingerprinted after the unit | 17 | S100: an unrelated edit compiles the unit that declares the name again |
| M2 | `UnitMid`: the layouts a body fixed | | S101: only with the application left a call, where the layout decides the bytes |

Benchmark correctness and deterministic-budget drivers use
`bin/rune-bench-check` and `bin/rune-budget`. `suite NAME` selects the typed
case contract, `catalogue` accepts the former profile/config/filter options,
`smoke` runs routine correctness, `extra` includes the independent peers and
negative scenarios, and `inventory` runs the preserved upstream fixtures.
Console output now uses the common runner's per-case report and events.
Original script names and blob IDs in benchmark-cases.json are provenance.
The three baseline failures (fluid float formatting, pidigits5 and zarith
27-digit layout) remain failures; all 267 old/new output streams match.

`bin/rune-scenarios SUITE [--rune BIN]` selects deps, buildfile, dynamic, units,
install or dist. Three cases of deps are the build-system roadmap's E8 table
([units.md](units.md), *Well-formed units*): `wellformed-rune` holds every
library and build of the tree to `rune --deps --build` finding no unit that
is not well-formed, `wellformed-hol4` holds HOL4's 744 units of the
`src/boss` closure so, and `wellformed-mlton` MLton's 606 but for 13, below.
`RUNE_WELLFORMED_MLTON`
names a copy of MLton's sources (`mlton`, `lib/mlton`, `lib/mlyacc-lib`,
`lib/stubs`, from `MLTON_SOURCES`, symbolic links followed) with flat build
files laid over it, which a translator from MLton's `.mlb` files,
`impl/bs-m14/mlb2build3.py` of the build-system roadmap's drafts, makes: 30
build files, one for each `.mlb` of its closure and two for the Makefile's
lists of stubs, `mlton/mlton.build` the program, each `.mlb` it includes a
plain `use`, and MLB's `local` flattened, with no library. The row runs on
that flat build: its 606 units, of which 13 are not well-formed, each
declaring a name another unit declares too, 17 names in all, which MLB's
`local` keeps apart (`STREAM` and `Stream` of `lib/mlton` and
`lib/mlyacc-lib`, `CONTROL`, `FIELD` and `Field`, `MLton`, and the `xml/` and
x86 copies of `ssa/` and amd64 passes). The row expects exactly those, by unit
and by name, and fails on one more or one fewer. M9's library form of MLton,
which had all 606 well-formed, cannot be written under D9: its libraries
export 16 names of the Basis Library and 5 names come from two or three of
them, which a library with a header may not ([build.md](build.md),
*Clashes*), so a codebase that shadows the Basis renames before it can have
headers. `RUNE_WELLFORMED_HOL4`
names a directory of the closure after HOL's filter with its `boss.build`,
which declares its two preludes; `rune --deps` then finishes on the closure as
a plain list. Without them those two say SKIP. Installation also accepts repeated `--host NAME`; Make's
install tier retains bytecode, MLton and SML/NJ. All stage prefixes are private.
Distribution assertions read archive metadata in SML and use independent
ELF/PE fixture bytes. Compression decoding uses gzip/unzip, declared as
capabilities. The Windows installer case uses `--no-register` and is gated
on Windows interop. It belongs to `test-windows`, the `windows`/`vm` profiles
and `nightly`; it is also available through `test-dist`. The portable
`check` tier retains the archive, metadata, binary-header, POSIX installer
and archive-fault cases, without requiring Windows.


The incremental cache controller is `bin/rune-incremental`. `scenarios`
accepts a scenario filter; `one LABEL COMPILER` is the inventory's isolated
case action. `mutate` retains project, compiler, Basis-copy and repository
history modes. The new generator is version 2, uses SplitMix64 and the same
thirteen edit families, and deliberately starts a new deterministic sequence.
`mutate --replay-v1` replays the frozen legacy Python seed-1 trace: all 70
receipts preserve success, rebuild count and reuse across changed units.
Failure snapshots keep source order, edits and both diagnostics. `plant`
manufactures stale or old-version cache entries independently of Rune.

`bin/rune-external regression DIR`, `benchmark [OPTIONS]`, and `probe DIR...`
run externally provisioned corpora. The regression route preserves expected
exception text and skips; benchmark mode retains prepare, explicit count
updates, data staging and VM options. Results use the common SML supervisor
and receipts, with original program verdict lines printed after collection.
The pinned MLton compiler scenario remains an explicit expensive command,
`bin/rune-incremental mlton CHECKOUT [OUT]`, with its memory availability guard.


The full Basis controller is SML: bin/rune-matrix retains configurations,
standalone program/input/data modes, timing, refresh and resolution output.
The --one CONFIG TEST route selects an exact name. Explicit CLI selections
fail when a required compiler cannot start. Collection, comparison, stale
deviations and reports are separate inventory cases; missing structures are
recorded as skips. Interactive sessions are distinguished by the actual
compiler, so Rune compiling a host library still has compile-only type checks.
Reports include dropped sources, timing phases and compatible timings.tsv
records. Bytecode imports accept legacy CRC and version-2 keys, invalidate
changed inputs and preserve reuse when only the execution VM changes.


Language/runtime platform workers are bin/rune-suite and bin/rune-windows.
The former retains --rune/--vm/--out/--skip/--one/--update/-j and filtering;
skip [--reasons] FILE [WAY] exposes Expectations. The latter provides
directory, vm --vm BIN --def FILE and the Windows language selection.
Windows ways share local fixture judges, strict refusal cases and cross-VM
count/image oracles. Build preparation and consumers have explicit dependencies;
unavailable selected targets fail, while capabilities retain their named skips.

Each count/image oracle invocation atomically reserves private staging under
its endpoint directory. Parallel cases and widths therefore use separate
`prog.rbc` and image files. `platform/oracle-staging` forces a second oracle
between the first copy and execution: the planted shared-directory allocator
must fail its counter comparison, and the production allocator must pass.


GMP configuration, dependency, CPU-family, build-mode, download, installation
and cross-platform controllers are routes of bin/rune-intinf. The root
check runs the bounded offline download and native dependency cases.
Binary-mutating build-modes and prepare-cross are explicitly selected,
exclusive jobs. prepare-cross preserves hashed GMP-free payloads and platform
configurations before rebuilding enabled VMs; cross --sml-vms DIR tests every
required platform, arithmetic backend and saved-image consumer/limit pair.
Production download policy has an offline CLI seam; SML drives actual child
processes and corrupt/partial archive fixtures without importing Python mocks.



Protocol drivers use bin/rune-protocol-check: repl NAME [--update], dap,
kernel, notebook and interop LIB COMPILER VM OUT. DAP and kernel accept
--windows; the root inventory retains separate pipe and connection ways.
Protocol assertions and Windows staging are SML. Python capabilities belong
to the independent Jupyter/ZMTP peers. The `check` tier requires
`jupyter_client` and `zmq` for its independent notebook peer; on Ubuntu use
`python3-jupyter-client` and `python3-zmq`. `make doctor` checks the imports
with the same `python3` used by the peer. Direct controller use can still
skip that peer when its modules are unavailable. Faults
exercise malformed headers/signatures, wrong reply IDs, premature exit and
lost interrupts, with kernel shutdown and leak detection during failures.

The measurement and analysis controllers use `bin/rune-measure`; the modes and
instrumentation contracts are listed in [tools/measure/README.md](../tools/measure/README.md).
P2.14 retires 43 shell, Python and AWK controllers. `make bench`, `bench-count`
and `bench-stats` use the public SML tool. Timing selections are explicitly
exclusive (`bin/rune-test --tier measurement-runs`) and stay outside `make check`.
Independent MMU scan vectors and measurement fault assertions remain ordinary
checks. Captured reports keep their historical measurement command labels;
current CLI examples use the SML modes. Generator and build/package ports
completed P2.15 and P2.16; their contracts and evidence are in the roadmap.

Post-bootstrap generators use `bin/rune-generate`, with standalone inventory
queries through `bin/rune-inventory`. Their modes and data/oracle contracts are
listed in [tools/generate/README.md](../tools/generate/README.md). Include Rune in
matrix selections when auditing unused deviations: its actual labels distinguish
an unavailable host case from a stale expectation. The generator acceptance
record retains full source/record comparisons, concurrent isolated runs, poisoned
input refusal and all generated-library results. Build/package bootstrap conversion
and whole-project acceptance completed P2.16 and P2.17.

Production build and packaging policy uses `bin/rune-build`, compiled by the
native MLton before target GMP configuration or VM creation. Its shared models
also build as Rune bytecode for the retained runtime SDK. See
[tools/builder/README.md](../tools/builder/README.md) for modes and bootstrap
requirements. P2.16 retires all eight production scripts; the current ledger has 282
retired targets and nineteen explicit bootstrap/installer/oracle exceptions.
Make's unit-bootstrap, template and Int64 comparisons also use SML jobs.
`make test-int64` preserves both VMs and all four JIT modes, on a word past 63
bits in a home and on `tests/lang/rt.div_constant.sml` (division by a constant,
functors-units M1), each compiled at `--int-bits=64`. Final global
acceptance is recorded by P2.17 of the continuation roadmap.

The final recipe audit exposes C fixture execution under `low-level/*`.
`low-level/basic` preserves VM refusals and the original heap test;
`low-level/heap-hooks` preserves the default, GC-bit and card variants.
`low-level/jit` checks encoder independence, executable memory, the C
encoder and macro-assembler subjects (and `divconst`, the steps of a division
by a constant run against C's division) and deep recursion in all/tiered/call-return
modes. The recursion cases retain a 1 MiB OS stack through a thin `ulimit`
adapter; SML owns arguments, deadlines and byte comparisons. The focused
selection passes 20/20 including canaries and eight literal guard fault vectors.
Make retains the C compilation graph and the compatibility target names.

Final acceptance on 2026-10-22 passed the default `make check JOBS=8` on clean
`4f9065f5b`, without a `RUNE` override: 19,238 PASS, two documented native
interrupt skips and zero failures. The complete `all,xc2` matrix passed 7716
cases with 858 explicit unavailable skips, including all eighteen strict
stale-deviation audits and its report. Platform acceptance covers actual
Windows/ConPTY/DAP/kernel, portability, register/native sanitizers, GC stress
and all six native library hosts. All twelve public controller payloads match
native MLton and self-hosted compilation byte for byte. The
[P2.17 acceptance record](plans/unit-testing-part2.md#p217-final-acceptance-2026-10-22)
identifies exact tested states, retained failures and receipts, Windows
transport reruns, existing host deviations and the unvalidated live HOL
benchmark. The historical timing comparison above is a separate experiment.

The subsequent rebase onto `origin/master` at `05ecacb9c` retires the newly
added Windows Unicode shell driver too. Combined source `77ad74a60` preserves
all 19,240 previous check IDs and adds 91. Its default full check reports
19,328 PASS, two native-interrupt SKIP and one intermittent
`terminal/edit-complete` resize failure; an exact rerun passes, while one of
ten further repetitions fails. The full result remains recorded as FAIL.
Windows language/runtime/ConPTY/Unicode passes 2367/2367. Two Windows Basis
collections hit WSL temporary-directory lookup timeouts; their collections
and comparisons pass with the supported directory override, and all four
strict audits plus the complete 948-result report pass with zero unexplained
failures. Windows DAP and kernel sessions also pass. The
[rebase record](plans/unit-testing-part2.md#rebase-onto-windows-unicode-master-2026-10-22)
keeps the original failures and rerun receipts separate.
