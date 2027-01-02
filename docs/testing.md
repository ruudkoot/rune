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
starts and ends. The library builds on every host compiler today, so the same
suite runs in `make test-lib` and `make test-lib-hosts`, though only Rune
has to build it: nothing but the compiler and the libraries it needs has
to build with another compiler (the owner's rule, 2026-12-20; *Hosts*). The Rune-only solver
libraries `lib/rational`, `lib/bdd`, `lib/simplex`, and `lib/fd` (alongside
`lib/language/prolog`) are the exception ([plans/language/prolog.md](plans/language/prolog.md),
D17): their `lib/test/unit` and `lib/test/property` suites under
`tests/lib/{rational,bdd,simplex,fd}/` run in `make test-lib` on Rune alone,
leaving `tests/runner/libhosts.sml` untouched.

`make test-lib-hosts` runs the tier `test-lib-hosts`: fifty-four programs on
each of six native hosts (`lib-hosts/HOST/PROGRAM`), a shared C known-answer
reference, and a stale-deviation check per host. Filter a single host with
`bin/rune-test run 'lib-hosts/mlton/*'`, or a program with
`bin/rune-test run 'lib-hosts/*/random.kat'`. The native compilers come
from `RUNE_HOSTS` and the `MLTON`, `SMLNJ`, `SMLNJ32`, `SMLNJ_DEV`, `POLY`
and `MLKIT` overrides, with `MLKIT_LIB` for its Basis. The doctor probes
these executables separately from Rune's host builds. A program has 600
seconds per build or run, the compiler's (`compiler.api`, `.syntax`,
`.analysis`, `.state`) 1,200, since MLKit builds each in up to 530 s alone
and past 600 s under load (`LIB_HOST_TIMEOUT` sets one limit for all), 2 GiB
per child (3 GiB for `compiler.syntax` and `compiler.analysis`) and 64 MiB per output file; the
scheduler budgets as much per job. Build directories are private, while
programs run in the repository root to read their fixtures. The hosts
have no build file: a program's list of libraries names each after the
libraries its `library.build` requires or is written on, and
`runner/host-adapter` (in `check` and `quick`) fails a list that does
not; the FFI model's programs, its shims and its `-no_ri` controls
share one list, `Hosts.ffiModel`. The same
`tests/lib/deviations.txt` explains host failures and rejects stale lines.
MLKit writes its cache beside the sources, so each build copies them
into its own directory first, and MLKit's builds run side by side as the
other hosts' do; in its default mode it only reads the cache of its own
library that its release ships. The `-no_ri` builds, whose mode (GC) the
release lacks and whose first build writes into MLKit's library, take
turns in the pool `matrix` with the FFI model's.
A child that leaves a process group behind is killed and fails, even if
it printed `PASS` before it exited.
Poly/ML uses a 2 GiB heap limit and 4 GiB of address space, since its
virtual-memory reservation prevents startup under the smaller bound.

## Running the tests

`make check` is `make` and then `bin/rune-test run --level milestone`;
`make check-campaign` runs the level campaign the same way (*Levels*,
below). The runner makes what each test needs before the test starts
(*What a test needs made*, below), so that no target builds the tools
first. The other targets that run a tier (`make quick`, `make test-stress`,
`make test-windows`, ...) run the runner the same way, and the `make
test-*` targets that ran a tier or a step of their own are aliases for one
release that say the `bin/rune-test` command they run. `make check-tools`
is one too: it still builds, in one make, what the tests of the tag `check`
needed before they named their targets, for a tree that is to be tested
without the runner's makes (CI's job `build`, which then makes what else
the tests of the level campaign name, *CI*).
`make` alone does not build the runner: run `make bin/rune-test` before
`bin/rune-test` by hand. `bin/rune-test` is the runner
(`lib/test/runner`, [lib/test/runner](lib/test/runner/README.md)),
compiled by `bin/rune` from its inventory, `tests/runner/*.sml`, and run on
`bin/runevm`. Its tests are trees of commands: each runs as a process in a
group of its own, in a directory of its own under the run's directory
`tests/out/r/STAMP` or in the one it names, with its output and errors in
files, its signals at their defaults, a timeout (TERM, then KILL, for the
groups that its programs made too, which `/proc` tells on Linux), a cap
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
waits for. A job that runs alone (`exclusive`: the timings) starts when
nothing else runs, first or once the machine has drained, and holds back no
other job while it waits.

Every compile a test makes is linted at level 2, every pass
([ir.md](ir.md), *Levels*): `bin/rune-test` sets `RUNE_LINT=2` for itself
and its jobs unless it is set already, and the compiler, the REPL and the
compiler library then check what every pass makes as `--lint` does, and
stop at the first breach, which is a bug of the compiler. That includes
the check of the register code (`RegVerify`, at level 1; [ir.md](ir.md),
*The register target*), whose own negative tests are
`register/@regverify-*`: the twenty corruptions its switch
`RUNE_REGVERIFY_INJECT` makes, each refused with its own message;
`register/@call-index` holds tier 2 to testing `CALL`'s function index in a
register it trusts; the link's check of the units' interfaces is held to its refusals by S80 of
`tests/incremental/SCENARIOS.md`, and a compile takes from a cache only
the entries checked at its level (S81; [units.md](units.md), *The cache*);
the check of the stack code's, at level 2, are `stack/@rbccheck-*`, six
corruptions `RUNE_RBCCHECK_INJECT` makes and one at a link of units, each
refused with its own message ([ir.md](ir.md), *The stack target*); and
`AstLint`, the check of the elaborated Core (level 2; [ir.md](ir.md),
*AstLint*), whose are `compiler/astlint-faults`: the twenty-four corruptions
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
a unit's files and their bases too (its builds at `-O0` and `-O3` are
held to the same output, not bytes), and, where a program runs more without
native code than `tests/native-left.txt` says ([native.md](native.md), *What
is left*); `with-passes/*`, which the level
campaign has and the milestone has not, compiles each at `-O2` with every
pass that no level runs besides ([ir.md](ir.md), *Passes that no level
runs*), and holds it to what `-O2`'s build prints, so that such a pass
does not rot; `compiler/*` compares a program's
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
  `tag:check & !runner/*`), with `--needs` what each needs made and
  requires, and `explain FILTER` shows each one's command, directory, CPUs
  and memory, pools, edges, the capabilities it requires, the targets it
  needs made and its timeout;
* `bin/rune-test run [FILTER] [--level L]` runs them; `--failed` runs those
  that failed last time and `--keep` keeps the directory of every test;
  `--no-build` makes nothing, and `--dry-run` makes and runs nothing but
  says what the run would make and run;
* `bin/rune-test stats [RUN]` says what a run cost, per suite, per
  component and per tag, and its critical path, and `bin/rune-test slow
  [RUN]` which of its tests break the limits on a test's CPU (*What a run
  cost*, below);
* `bin/rune-test components [FILTER]` says what the map of components
  holds, and what is wrong with it (*Components and what changed*, below);
* `bin/rune-test levels` says what each level holds and costs, and whether
  the level milestone fits its budget (*Levels*, below).

`bin/rune-test` alone runs nothing: it prints the usage on the standard
error and ends with 2, a mistake in the command line, as is a word
beginning `-` that is none of its options (`run -j8`, `run --bogus`);
`--help` or `-h`, anywhere on the line, prints the usage and runs nothing
(the test `runner/cli`). Every test runs only when said: `bin/rune-test
run` with no filter and no level.

The output depends on who reads it. On a terminal, one status line and a
block for each failure as it happens; in a log or to an agent (recognised by
`AI_AGENT`, `CLAUDECODE` and the like), nothing for a test that passes, a
line every 30 seconds, and the same blocks. A block gives the verdict
(`FAIL`, `TIMEOUT`, `CRASH`, `LEAK`, `ERROR`), the reason with the lines of
the output that say what failed, the directory the test's output is kept in
(`tests/out/r/STAMP/failed/PATH`), the command, and the command that runs it
again. The last line begins `RESULT:`. Every run writes its events as JSON
lines (`events.jsonl`), a summary in Markdown (`summary.md`, and GitHub's
page of the job) and every verdict as JUnit's XML (`junit.xml`, a test's
class its suite) in its directory. An event is a test that ended: its
`path`, its `suite` and `tags` (its components among them, `component:NAME`),
its `verdict` and `reason`, its `wall`,
`user` and `system` time in seconds, its `peakResidentKB`, its
`outputBytes`, and the directories `kept` of its output; the events of a
run before 2026-12 (testing-time's M2) have no `suite` and no `tags`. The
directories of tests that pass are removed as they end, and the last five
completed runs are kept. Retention
leaves active and interrupted runs alone, so concurrent invocations cannot
delete each other's output. A `running` marker becomes `complete` only after
the final reports are closed; interrupted runs need explicit cleanup. A
directory a test left without write permission (an install's staged tree) is
made writable before it is removed, and an old run that still cannot be
removed is kept and named on the standard error: the run goes on
(`lib/runner-props`, its `Run.run/prunes-read-only-and-goes-on`). The wall time of each
test goes into `build/test-history.tsv`, from which the next run orders its
jobs, with its verdict: a line is the test's path, its last five wall
times, its last verdict, how often its verdict changed (its flips, for
`stats`), and its last five verdicts, newest first (a file of before
2026-12-13 has no verdicts, and reads as the last verdict alone). The
level quick and `--informed` add the tests that failed last time or whose
verdict changed among those five runs (`History.shaky`): a flip older than
that no longer adds a test to every run. In CI the file is kept between runs in the Actions cache, by
workflow, job, shard or group, and branch (a branch's first run starts
from master's), and saved when a test fails too; the workflows run at `-j
2`, said rather than left to the runner, which would take the processors
less the load it finds, and keep every job's `events.jsonl` and
`summary.md` for 14 days, failed or not (*CI*).

### What a test needs made

A test names the targets of the Makefile it needs made (`Test.needs`,
beside `Test.requires`; a group's add up as its tags do): the programs its
command runs and those they run in turn, `bin/rune-heap-check` and the VMs
of `heap/*`, `bin/rhc` of rhc's tests, a host's build `bin/rune-mlton` of
the tests that require `mlton`, `build/basis-examples/.done` of the Basis
Library's examples. A test that only needs what `make` builds names that
too, so that a run in a tree of an older build makes it again. Before the
first test starts, the run asks make which of the targets of the tests it
will run (those whose capabilities the machine has) are missing or out of
date (`make -n --debug=b`, each of the Makefile's forcing phony targets
taken as old, so that a target is stale when it is older than what it is
made from: `FORCE`, `gmp-force`, `foreign-select`, `foreign-win-select`,
and the `gmp-dep-*` the distribution's VMs depend on, every phony target
with a recipe that a file names), and makes them in one
make, `-k` and on the run's processors: `MAKE`, which make sets for the
targets that start the runner, else `make` (`rune-test: making N targets
...`, its output in the run's `make.log`, each recipe's in one piece after
why its target was made: `--output-sync=target --trace`). A target is made
when make reached it, which `make.log.made` lists, not a line of make's
output: beside MLKit, which writes `[reading source file: F`, `]` and the
line's end apart, that line began in the middle of another, and a target
made was taken as not (nightly 49151800718; the test `runner/make-report`). That make has the runner's
environment without the programs a test gives the commands it runs
(`RUNE`, `RUNEVM`, `RUNEVM_REGISTER`, `RUNEDOC`, `RUNE_HEAP`), so
that a run inside a test (the matrix of `native/basis-stress` or
`portability/matrix`, with `RUNE=bin/rune-stack`) makes its targets as
the Makefile does, and the scripts the Makefile writes from them
(`bin/rune-stack`) do not run what the test was given; a variable on
make's command line stays (`MAKEFLAGS`). Makes are one at a time in a
tree, among runs too (a lock on `build/rune-test-make.lock`). A target
that make could not make turns the tests that need it into errors, each
with the command that makes it (`make TARGET`), and the run prints make's
errors, each after the output of the recipe that failed (at most 14 lines
of it, from its `--trace` line), not the end of make's output, which under
`-k -j` is whatever finished last; the other tests run. A filtered run makes only what its tests need:
`bin/rune-test run 'heap/*'` makes `bin/rune-heap-check` and the VMs its
tests run, not rhc (the test `runner/dry-run-needs`). A test that counts on
units of the frozen Basis names `lib/cache/indexes`, which `make basis-cache`
makes: a compiler takes none from the layer that an older one left, so that
`incremental/*`, `cache-random/*` and the mutants of the cache would pass or
fail for that alone. What `make
check-tools` built that no other test runs is a test of its own that it
builds, `built/NAME` (the builder compiled by Rune, the server's contexts
tool, the VMs `runevm-jit` and `runevm-opt`, the benchmarks' counter).
Ctrl-C during the make ends the run.

Each tool of the Makefile, a `bin/NAME.rbc` it has a rule for, but the
compiler, whose own rule lints it, has a test of the level campaign that
compiles it at `RUNE_LINT=2`, `tools/NAME` (`nightly` and `campaign-only`:
not the milestone's). What makes a tool for the tests that need it is the
runner, with the lints, or `make` and `make check-tools`, without them, as
in CI's job `build`, where a lint that refused a tool would not show. The
test takes the line of the rule that writes the tool from `make -n` and
runs it into the run's directory, whatever made the tree's own. The runner
reads the Makefile for them (`BuildChecks.tools`), so that a tool added
there has a test and nobody keeps a list.

With `--no-build` the run makes nothing: a target that is missing or out
of date is an error of the tests that need it, which prints `make TARGET`.
Nor does a run inside one of its tests in the same tree (the matrix of
`native/basis-stress` or `portability/matrix`): the tests have
`RUNE_TEST_NO_BUILD` set to the tree's directory, and a run in that
directory takes it as `--no-build` (a run in another tree, as a
mutant's, still makes its own). So such a test needs what its run inside
needs.
`--dry-run` makes and runs nothing and prints, for the run the same words
would start, each target needed (`make T  (up to date)` or `(missing or
out of date)`), and each test, with the targets it needs, or why it would
be skipped or an error. A make the runner starts can not see its own
progress, and `bin/rune-test` started by make says so (`rune-test: make
runs bin/rune-test ...`), the line to run it again without make.

Some tests are known only once a target is made: the Basis Library's
examples (`basis-examples/NAME`) are the programs that runedoc writes into
`build/basis-examples`, and its laws (`laws-compile/NAME`, `laws/NAME@S`)
those of `build/laws`. Until they are made, a test in their place
(`basis-examples/@made`, `laws/@made`) needs them; a run that builds makes
those first (`Run.makeFirst`; its output in `build/rune-test-first.log`)
and reads the inventory again, and `list`, `explain` and a dry run show
the placeholders.

### Levels

A level is a selection of the tests that the runner makes by rule, each
holding the one before (the testing-time roadmap's D1, D4 and D5):

| Level | When | What it holds | Budget |
|---|---|---|---|
| `quick` | while editing (`make quick`) | the tag `quick` (*Tiers, profiles and what changed*, below) | a smoke test |
| `milestone` | after each milestone's commit (`make check`) | the base, the tests that caught a fault, and differential checks as the budget leaves (below) | 13,000 s of CPU, about 16 minutes with this machine to itself |
| `campaign` | at a campaign's close and for a pull request (`make check-campaign`) | every test of the tags `check` and `nightly` but the hosts' and `measure` | about 330,000 s of CPU, 11 h here at `-j 8`; less than two hours in CI, in twelve jobs at once |
| `nightly` | every night | every test of the tags `check` and `nightly`, the hosts' among them | about an hour a job, in jobs at once in CI (*CI*) |

`bin/rune-test run --level L` runs the level `L`; `--tier` and `--profile`
are its old names, and select any tag as it does (`--tier test-rhc`).
`--changed` and `--component` narrow a level to what a change touched:
`bin/rune-test run --level milestone --changed` is the loop while working.
`check`, the tier `make check` ran until the levels, is for a release the
level campaign and the tag `check` together, so that an old `--tier check`
runs more than it did, never less. A run of the level milestone, campaign
or check fails a test of the tag `check` whose capability is missing; a
test of the tag `nightly` alone is skipped with its hint, as in any run
(*Requirements*).

A host's test is one that needs a compiler other than Rune's: it requires a
host (`mlton`, `smlnj-legacy`, ..., or a capability `host:NAME`), is tagged
`host:NAME`, or waits for a host's test (the report of a selection of
`bin/rune-matrix`, `matrix/report`, which waits for every configuration it
selects). The level campaign holds none of them, nor does the tag `check`;
the hosts' suites run at night and at a campaign's close (`make
check-hosts`, *Hosts*).

The level milestone is, of the campaign's tests that are of `check` too:

- *the base*: the compiles of `tests/lang` and `tests/errors`
  (`compile/*`, `errors/*`, `lang/typecheck/*`), `tests/lang` in its
  default way (`lang/register/*`) and as native code (`lang/native/*`,
  which `compile/register/*` makes beside the bytecode), and every other
  test that takes, with the tests it waits for outside the base, less than
  the threshold of CPU, 4 s, but `tests/lang`'s other ways and each
  program's differential checks;
- *the tests named*: every test of `check` that failed in a catalogued
  fault (the testing-time roadmap's E1.3), the cheapest that killed each
  mutant of E2 the rest does not, and E3's pairs of a program and a way,
  which reach every line and branch of the runtime that `tests/lang`'s 27
  ways reach (195 of its 196: the last, `rt.limit_heap` in a way of the
  collector, is nightly, and the others reach what it did), with 19 more
  since, for what they reach no longer (*The coverage guard*);
- *the programs*, each with its differential checks (`levels/P`,
  `units/P`, `units-stack/P`, `positions/P`, `register/P`,
  `jit/tests_lang_P`, or `levels/P@compiles` where the whole is nightly)
  and the stack's way (`lang/test/P`): those of E3's
  order first, as many as the budget leaves, and in what still remains a
  window of the others that moves with a seed, so that each comes round.
  The seed is the number of commits `HEAD` has (`--seed N` to choose it),
  so that each commit takes the next window; a run's level, filter, seed
  and shard are the first line of its events, `{"run":{...}}`;

and every test that one of these waits for (`after`: the setup of a
suite, the compiler a comparison needs), whose CPU the budget pays too.

The base's threshold is 4 s, not the roadmap's 10 s: under 10 s the base
alone was 12,164 s of CPU on 2026-12-12, over the budget, once the suites
of `lib` and `scale` had joined it. Under 4 s it is 8,065 s, and the
budget leaves, after the tests named, E3's 14 programs and a window of 32
of the 411 others (11,265 s in all, 2026-12-13). The budget was 11,500 s
until 2026-12-21, when the owner raised it to 12,000 s: the tests of the
ir-and-optimization roadmap's M2 and M10 to M13 had taken the milestone's
prediction to 11,510 s, and the base and the tests named no longer left
room. On 2026-12-27 the owner raised it to 13,000 s, for the
concurrent-runtime roadmap's tests of streams that wait (M14) and of
`lib/concurrent` (M21), which had taken the prediction to about 12,060 s; a
roadmap after that one is to balance the level again. Its file,
`tests/runner/levels.tsv`, holds the budget and threshold, the small tests
that take the threshold or more (`slow`), every other test of 10 s or more
(`cpu`), the tests named (`fault`, `catch`, `pair`, with why), the
programs (`order`, `rotate`), and the CPU of record of each suite's other
tests, from which the runner predicts what a level, or a shard, costs
(`lib/test/runner/levels_sig.sml`). `bin/rune-test levels` prints each
level's tests and predicted CPU, the milestone's parts and window, and a
line `FAIL` for a test of the milestone not in the campaign, of the
campaign not in the nightly or waiting for one not in it, a line of the file that names a test the
level no longer has, and the milestone over its budget;
`runner/levels` (tag `check`) fails on any. `bin/rune-test levels --write
[RUN...]` makes the file anew from the events of runs, a full run of the
level campaign best: their CPU, the slow tests by the threshold, and the
programs new since; it keeps the tests and programs named. What the
milestone finds of what the campaign's tests of `check` find, held to a
baseline each night, is the coverage guard's (*The coverage guard*): a
change to the rule or the
file that lowers it needs the owner's word.

`bin/rune-test run --shard I/N` runs the I-th of N shards of what it
selects (`lib/test/runner/shards_sig.sml`), which is how CI runs a level
in N jobs at once (*CI*): a test goes with the tests it waits for, and
with every test joined to it so, into one shard; the shards are balanced
by the CPU `tests/runner/levels.tsv` predicts, which is the same in every
job, as a job's history is not; and the canaries are in all.
`bin/rune-test shards [FILTER] [--count N]` prints the shards of a
selection, 8 by default, each one's tests and predicted CPU, and a line
`FAIL` for a test not in exactly one and for a shard more than 10 % over
the mean; `runner/shards` (tag `check`) holds the level campaign's 12 to
that.

### Tiers, profiles and what changed

A tier or a profile is a tag (`--tier T`, `--profile P`, the old names of
`--level`):

| Tag | What it selects |
|---|---|
| `quick` | a smoke test of under a minute (*The tier quick* below; `make quick`): `tests/lang` and `tests/errors` compiled by `bin/rune-stack` and run on `bin/runevm-stack`, each library's cheapest suite, a sample of rhc's programs, the documentation generator's tests, the canaries, and every test that failed last time or whose verdict changed among its last five runs (the history; `--informed` adds those to any selection) |
| `check` | all that `make check` ran until the levels; with `--level`, `--tier` or `--profile`, the level campaign besides (*Levels*) |
| `test`, `test-heap`, `test-gc`, `test-all`, `test-register`, `test-register-jit`, `test-register-native` | the ways of `tests/lang` of that make target |
| `vm` | `make test-register-asan`, `test-tsan`, `test-stress`, `test-windows` and `test-portability`, for a change to `runtime/register` or the VMs |
| `layout` | `tests/lang` in `test-heap`'s ways, `make test-heap-steps` and `check-layouts`, for the heap, the headers and the emitters |
| `library` | the Basis Library suite on Rune and on Rune's library compiled by each host (`make matrix-quick`) and the libraries on the hosts (`make test-lib-hosts`): but for Rune's configuration of the matrix (`matrix/rune/*`), the hosts' suites (*Hosts*), which need the hosts (`make hosts HOSTS=all`); after a change to a library, `--level milestone --changed` runs its suites |
| `windows`, `portability` | `make test-windows`, `test-portability` |
| `docs` | `make check-docs` and `test-doc` |
| `nightly` | what the tag `check` does not hold: the profiles' extras, the VMs of other machines, every configuration of the matrix, native code under stress, the sanitizers, and the host suites, which compare with other systems (`host:NAME`; *Hosts*); once a day in CI, in the level nightly (*CI*); with `--level`, `--tier` or `--profile`, the level nightly, `check` besides |
| `campaign-only` | a `nightly` test that left the tag `check` for its CPU (below), most the whole of a test whose cheap part `check` runs: the level campaign runs it, the milestone does not (*Levels*) |
| `measure` | the harnesses that measure rather than judge, which neither `check` nor `nightly` holds: the census and perf runs of rhc's simplifier over the corpus and the lazy ports (`hs/simplify-figures/*`, *rhc's tests* below) and `make test-lsp-scale-times`; once a day in CI in a job of its own, alone on its machine and reported apart from the nightly's (`.github/workflows/nightly.yml`, `measure`) |
| `hs` | rhc's tests (*rhc's tests* below): its programs, round trips and conformance table, and the runner's own checks of that machinery |
| `test-rprolog` | rprolog's tests (*rprolog's tests* below): unit suites, interactive REPL and debugger suites, support-layer ABI, ISO 13211-1..4 conformance, SWI-parity extensions, and conformance-table audit |
| `test-rscheme` | rscheme's tests (*rscheme's tests* below): unit suites, support-layer ABI, interactive REPL and debugger suites, five-standard conformance suites, opt-in 18-SRFI suite, differential oracle runs, and conformance-table audit |
| `test-rlisp` | rlisp's tests (*rlisp's tests* below): unit suites, support-layer ABI, interactive REPL and restart-debugger suites, ANSI Common Lisp, CLOS/AMOP, and opt-in extension conformance suites, differential oracle runs, and conformance-table audit |

The profiles `vm`, `windows` and `portability` hold, almost all of them,
tests the tag `check` does not, which the level campaign runs; `library`
holds none of `check`'s, and most of it is the hosts' (*Levels*: a host's
test); `layout` and `docs` are parts of `check`, to run alone while
iterating.

#### The tier quick

`quick` is for while editing, any time: a smoke test that promises
nothing more, under a minute of wall on a quiet machine of 16 processors,
about 900 s of CPU in all (the testing-time roadmap's D1 and D10). So a
test of `quick` takes under 5 s of CPU (`bin/rune-test slow` reports one
that takes more), and every test of `quick` is in `check`, which runs
everything `quick` leaves out. It holds:

* `tests/lang` and `tests/errors` compiled by `bin/rune-stack` and run on
  `bin/runevm-stack` (`compile/stack/*`, `errors/stack/*`, `lang/test/*`),
  but `lang/test/rt.size_escape`, 9 s (`tests/runner/lang.sml`,
  `notQuick`);
* each library's smoke test, the cheapest of its suites, named in
  `tests/lib/quick.txt` with its CPU (`expectations/lib-quick` checks
  that each line names a test of `lib`, and no second of one library); a
  library whose cheapest suite took 5 s or more has none, and its suites,
  `@check`, `@examples`, bounds and example projects are `check`'s;
* rhc's programs in the sample of the lead's ruling 47 (one in
  `HsLang.sampleOneIn`, the same as `check`'s samples): their register
  way and compile and the refused ones (*rhc's tests* below; their round
  trips are `check`'s), and the runner's own checks of rhc's machinery
  under 5 s;
* the documentation generator's tests but `doc/figures-lifecycle` (210 s),
  the conformance tables' audits, the canaries and the runner's fault
  checks under 5 s (`runner/cli` and `runner/levels`, 3.8 to 5.8 s by the
  load on 2026-12-13, are `check`'s).

Nor does a test of `quick` need a host's build (*What a test needs made*;
`bin/rune-test list --level quick --needs` names what it makes; no test
of the levels does, *Hosts*). What a test of `quick` waits for is `quick`'s
too, since a run of the level runs it: `lang/test/X`'s compile
`compile/stack/X` and rhc's `hs/compile/register/X` (`Levels.tag` tags
them; `levels` counts them and `slow` holds them to the 5 s).
`bin/rune-test levels` predicts the level quick at 1,296 tests and 684 s
of CPU (2026-12-13: the 851 tests the inventory tags, 330 s, and the 445
compiles they wait for); a run of it at `-j 6` with no history took 484 s
of CPU and 85 s of wall (load 3 to 7), 220 s of them the 851 and 264 s
the compiles, and in another tree at `-j 8` (load 8 to 12) 751 s.

In `make quick` of 2026-12-12 at `-j 12`, the tier was 3,663 tests,
9,714 s of CPU and 1,195 s of wall before the rules above (load 13 to
30), and 1,297 tests, 807 s of CPU and 136 s of wall with them (load 11
to 22, a history of passing tests): `tests/lang`'s compiles 351 s, rhc's
tests 162 s, the libraries' 165 s, `tests/errors` 44 s and the
documentation's 38 s. A library's smoke test compiles the library, 3 to
7 s of CPU by the load, and `slow` lists those of 5 s or more.

The history adds the tests that failed last time, and those whose verdict
changed among their last five runs, with what they wait for; `levels`
cannot count them. In that other tree's run they were 4 tests and 227 s of
CPU, 221 s of it `make/check-docs-generated`, whose verdict had changed
twice at some time, which the history did not say before 2026-12-13: a
flip older than five runs now adds nothing.

A test of the tag `check` takes at most a minute of CPU, and one over ten
seconds has a reason to; a test of more runs at night
([plans/testing/testing-time.md](plans/testing/testing-time.md), D10;
`bin/rune-test slow` holds the level milestone to those limits, *What a
run cost*). So a
test that took more is cheaper now, or split: its cheap part in `check`, the
whole in `nightly` with the tag `campaign-only` too, which marks what the
level campaign holds and the milestone does not (*Levels*). Split so are the
language server's oracle on the compiler's own build, whose walk is eight
parts (`lsp-oracle/walk/*`, `tests/lsp/README.md`) and whose focus and
store runs are nightly; the compiler compiling itself under the JIT
(`jit/@boot-*`: `all`, `baseline` and `opt` in `check`, each held to `all`
by `@boot-compare-jit`, and interpreted, `odd` and `deopt` nightly, every
mode held to the interpreter by `@boot-compare`); the random edits of
`incremental/@mutate` and `@mutate-verify`, four and one of their 30 and 12
steps in `check` (`@mutate-short`, `@mutate-verify-short`); the generated
programs of `functors/@generated` and `hs/roundtrip/rhc/@generated`
(`-short`, four of sixteen and eight of 64); the programs of `tests/lang`
that `tests/lang/gc-nightly.txt` names, which allocate hundreds of MB on
purpose, in the twelve ways that verify the heap at every collection or
collect every 101 allocations (`tests/runner/lang.sml`, `gcWays`); and the
programs that `tests/lang/levels-nightly.txt` names in `levels`, `units`
and `units-stack`, whose runs are a third or more of the check: in `check`
their compiles and the comparisons of those (`NAME@compiles`).
`expectations/gc-nightly` and `expectations/levels-nightly` hold each list
to programs there are.

Of the libraries' tests (`lib/*`), seven that took over a minute under load
are nightly (`tests/runner/tools.sml`, `libNightly`): the three largest
example projects (`lib/examples/realinf/cas_numerical_engine` and
`special_functions_and_complex_plane`,
`lib/examples/sqlite/query_plan_and_storage_viz`: whole programs of 10 to
13 MB of bytecode and their runs, 40 to 340 s by the load),
`lib/xslt/@stream-bound`, `lib/markdown/gfm_figures`, `lib/sqlite/rtree`
and `lib/sqlite/@bomb-bound`. The documentation's examples of `svg`, `pdf`,
`sgml`, `finance` and `font` (60 to 95 s) run in two to four parts at once
(`lib/LIB/@examples/KofN`, `examplesParts`). The others of 30 s or more,
whole programs compiled with the library and those it uses, stay whole in
the tag `check`. Of rscheme's suites, *rscheme's tests* below says which.
A test of the level campaign keeps within its own limit here as well: the
random edits at length on the small projects, one test until 2026-12-13
whose 2,750 s of CPU here a driver's 1,800 s did not hold, are a part for
each project, two for `virtual`'s, the costliest, and one of a few steps of
the four through one cache (`cache-random/projects/*`, *The checks of the
cache*); and rscheme's `scm/unit/store`, whose run of 794 s of CPU of record
took 1,085 s under load, past its 1,080, is a part for each of its five cases
(*rscheme's tests*).

`runner/check-requirements` guards the portable tier against native Windows
requirements, retains the Windows installer's platform selections, and
keeps the independent notebook peers in `check`. A private Python fixture
also verifies that `doctor` rejects missing notebook modules before a suite
starts.

### Components and what changed

Each path git tracks is in one component, by `tests/runner/components.tsv`
(the testing-time roadmap's D2, a map kept by hand). A line is a glob, a
tab and a component (`lib/json/*`, `json`); in a glob `*` matches any
characters, `/` among them, and `?` one, and a glob without either names
one path. A path's component is that of the line whose glob matches it
with the longest part before its first wildcard: `lib/json/*` over
`lib/*`, `tests/runner/hs*` over `tests/runner/*`. Two such lines of one
length are a mistake, as are a tracked path no line matches and a line no
tracked path matches. The components are:

| Component | What it holds |
|---|---|
| `build` | the build's own files: the Makefile, `scripts/`, `.github/`, `tools/builder`, `tools/generate`, `tools/migrate`, and the runner's registries in `tests/runner` |
| `compiler` | `lib/compiler`, `src/driver`, `src/front`, `rune.build` and its tests (`tests/compiler`, `tests/incremental`, `tests/units`, ...) |
| `lang` | the programs of `tests/lang` and `tests/errors` and their files of expectations |
| `basis`, `runtime`, `runtime/gc`, `runtime/register`, `runtime/jit`, `runtime/stack` | the Basis and its tests; the VM and its parts |
| `native`, `isa` | native code (`lib/native`, `lib/x64`, `lib/link`, `runtime/native`) and its tests; the description of the instruction sets and the reader of the stack bytecode |
| `rhc`, `rprolog`, `rscheme`, `rlisp` | each language: `src/NAME`, `lib/language/...`, `share/NAME`, its build file and its tests |
| `lsp`, `doc`, `repl`, `ffi`, `perf`, `dist`, `hosts`, `windows` | the language server, runedoc and the documents, the REPL and its protocols, the foreign functions, the measurements, the distribution, the other compilers, Windows |
| `test`, `runner` | `lib/test/unit` and `lib/test/property`; `lib/test/runner` |
| each library | `lib/NAME` with a `library.build`, its tests and examples, by its name (`json`, `xml`, `terminal`, ...) |

A test names the components it tests with tags `component:NAME`, given
in `tests/runner/*.sml` (`Components.tag ["rhc"]`; the make targets of
`make/*` are `build`'s besides their own); it may name several.
`bin/rune-test components` prints the paths and tests of each component
and a line `FAIL` for each path no line or two lines match, each line no
path matches, each test that names no component and each that names one
the map does not have; `runner/components` (tier `check`) fails on any.

`--component NAME[,NAME]` keeps the tests of those components
(`bin/rune-test list --component rhc`). `--changed [REV]` keeps the tests a
change touched: since `REV` (default `HEAD`), in the work tree and not yet
known to git, or the paths a file lists one to a line (`--changed FILE`).
It keeps the tests of the components of the changed paths, and of every
component whose build file reaches one: a build file whose plan (`bin/rune
--plan`) lists the path as a unit's source or as a build file it reads, or
lists the library the path is in. A change to `lib/json/` keeps json's
tests and those of the libraries and tools that use json (yaml's, the
language server's, runedoc's, runeffi's ...); a change to `src/isa` the
compiler's, whose plan lists `src/isa/isa.sml`. The plans of the build
files git tracks outside `tests` are made once a run, eight at a time
(15 s on a busy machine); a build file that cannot be planned without a
path variable (`ffi/sdl/native.build`) reaches nothing. A change to the
build's own files (`build`) keeps the build's tests (`make/*`,
`scenarios/*`) and the level milestone. A changed path the map does not place
keeps every test, and says which. `--affected` is `--changed HEAD`, and
`--since REV` is `--changed REV`; `--component` and `--changed` narrow a
level or a filter (`--level milestone --changed`). `--set FILE` keeps the
tests whose paths `FILE` lists one to a line (`#` begins a comment), for a
set of thousands that filters would name slowly (each filter word costs
about a microsecond a test: 2,000 words, two minutes).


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
generated programs of functors, `functors/*`, below, and the exits of
rscheme, rlisp and rprolog, `ends/*`: an exit with 0, 1 and 3 and the end of
the program, by each way of linking and on each engine, print what was
written before them and give their status;
`tests/runner/oracles.sml`), and the tools' suites (`ir/*`, `doc/*`, `lib/*`,
`flexrec/*`, `overloading/*`, `compiler/*`, `limits/*`, `gc-log/*`, `colour/*`, and the scenarios of
`tests/deps`, `tests/dynamic`, `tests/buildfile` and `tests/units` as
`scenario/*`; `tests/runner/tools.sml`), and the protocol suites (`repl/*`,
`diagnostics/*`, `serve/*`, `repl-protocol/*`, `dap/*`, `kernel/*`,
`incremental/*`; `tests/runner/protocols.sml`), and rhc's (`hs/*`, *rhc's
tests* below; `tests/runner/hslang.sml`, `tests/runner/hsroundtrip.sml`,
`tests/runner/hsconformance.sml`), and rprolog's (`pl/*`, *rprolog's tests*
below), and rscheme's (`scm/*`, *rscheme's tests* below), and rlisp's (`cl/*`,
*rlisp's tests* below). Scenario and protocol policy
is Standard ML. Heap, benchmark, native, terminal and low-level checks also
have individual SML jobs. Make builds prerequisites; the three retained
compatibility jobs for generated docs, benchmark coverage and ISA checks
invoke SML tools. Jobs declare shared resources and producer dependencies
to the same scheduler. Five
canaries, tests that fail on purpose (an exit with 1, a run past its time,
a crash, a flood of output and a leaked process), pass only when the
runner sees each fault for what it is; they run in every run of the
runner, whatever it selects (the tag `always`), since the runner is built
by the compiler it tests.

The completed script migration is recorded by
[the part-two roadmap](plans/unit-testing-part2.md) and
`tests/runner/migration.tsv`: 283 retired files and twenty-eight retained
bootstrap/setup, installer and independent-oracle/peer exceptions.
`runner/migration-inventory` rejects unassigned
shell/Python/AWK files and invalid retirements; `runner/migration-faults`
plants omissions, duplicates and missing replacements. Both run in `check`
and `quick`. `bin/rune-test migration-baseline DIR` records the source state,
tool identities, callers and tier/profile selections before a migration.

The checks of native code are individual `native/*` cases
(`tests/runner/nativechecks.sml`, `native.sml` and `nativefaults.sml`), with
producer edges for the programs they inspect: the debug information of the
executables of `rune --native -o PROG` is held by `native/exe/*`, whose
DWARF, binutils, gdb and lldb requirements are recorded separately. Those for
Windows (`--native=x86_64-windows`) are `windows/exe/*`
(`tests/runner/windowschecks.sml`, in the tier `test-windows`): `tests/aot`,
`tests/perf` and `tests/lang` against the VM here, the headers, Windows' own
walk of the stack (`tests/windows/unwind.c`) and the compiler compiling
itself. AArch64's code (`--native=aarch64-linux`) is `aot-aarch64/*` and
`exe-aarch64/*` (`tests/runner/oracles.sml`, in the tier `test-portability`):
images of `tests/aot`, `tests/perf` and `tests/lang` and executables, the
compiler one of them, run under qemu, or by the machine where it is such a
one (`.github/workflows/aarch64.yml`), against the VM; and
`native/exe/debug-aarch64/*` reads their debug information by AArch64's
binutils. `native/exe/backtraces/*` and `native/exe/backtraces-aarch64/*` hold
what gdb and lldb show of a program's waiting functions to its source, by name
and line, and each function's name to one place, at its first line, the
second through qemu's stub for a debugger (gdb-multiarch, lldb).
What the reader of the stack bytecode refuses
(`stack/@rbc-refusals`) and the program that runs every instruction of the
stack set (`stack/@every-opcode`) are checks of the oracle `stack`.
`jit/@made-*` are register programs that no compiler writes and the VM takes
(`tests/register/made-*.rasm`, in the text of `tests/runner/bytecode.sml`),
interpreted and at each tier. `aot/@escape` is native code on the VM where an
object of 2^21 elements has the escape of its length (`LEN_ESCAPE`), by a
compiler made for that VM, and `loop-switch/*` the VMs whose loops are a
`switch`; both are the level campaign's. Stack, register, JIT and native stress
and sanitizer runs use the language suite's way model; select them with
`--tier test-stress`, `test-register-asan` or `test-register-native`. The Basis stress selections use the SML matrix controller.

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

The reader of the machine and `Runtime.processors` are `topology/*`
(`tests/runner/topology.sml`). `topology/recordings` holds the reader to 191
recorded machines and to what hwloc makes of them
([tests/topology/README.md](../tests/topology/README.md)): a difference that
`tests/topology/differences.txt` does not list with a reason fails, and so does
a line of that list that says nothing any more. The rest run on the machine
at hand, on both VMs: `topology/live` the reader against its own recording,
`topology/processors` the option and the variable, `topology/affinity` a mask
by `taskset`, and `topology/quota` (tag `nightly`) a control group of its own,
where the user's systemd makes one. `windows/limits` runs a mask and a job on
Windows (`tests/windows/limits.c`) and compares the machine there with the
one Linux sees.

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

### What a run cost

`bin/rune-test stats [RUN]` reads a run's events, by default those of the
last run under `tests/out/r` that has ended (`--out DIR` for another
directory of runs; `RUN` is a run's directory, its `events.jsonl`, or its
name under `--out`). It prints the run's CPU (user and system) and the
sum of its tests' walls per suite, per component and per tag (a test counts
under each of its components and tags), with their shares and totals,
its critical path -- the longest chain of tests that wait for one
another (`after`), by their walls, which no number of processors makes the
run shorter than -- beside the run's CPU over its processors, and then
the flakiest tests of the history (*Flaky tests*). `--tsv` prints the
tables as tab-separated values with a header, for scripts.

A test's suite is its path's first part (`lang`, `hs`, `cross`), unless
the inventory gives it a tag `suite:NAME`. Since a run before 2026-12
wrote no suite and no tags, `stats` and `slow` take them from today's
inventory for such a run, and say for how many tests; a test the inventory
no longer has keeps the suite of its path, and its tags are unknown. The
edges of the critical path are always today's inventory's.

`bin/rune-test slow [RUN]` holds the run's tests to the limits of
[the testing-time roadmap](plans/testing/testing-time.md)'s D10, on a
test's CPU (user and system):

| Limit | Breached by |
|---|---|
| 10 s in `milestone` | a test of the level `milestone` of 10 s or more that does not say why |
| 60 s in `milestone` | a test of the level `milestone` of 60 s or more, whatever its reason |
| 5 s in `quick` | a test of the level `quick` of 5 s or more (*The tier quick*, below) |
| 300 s outside the nightly | a test of 300 s or more in `milestone` or `quick` |

Each test that breaks one is listed once, under the gravest, with its CPU,
wall and tiers and the reason it gives, and a test whose tags are unknown
under a list of its own from 10 s on. A test says why it is slow with a tag
`slow:REASON`, a phrase without a comma (`Test.tag "slow:it compiles every
program of tests/lang"`), shown by `list`, `explain` and the report. `slow
--over S` lists every test of `S` seconds or more instead, whatever its
tier, and `--tsv` prints either as tab-separated values. The limits are
reported and fail nothing: a test's CPU depends on the machine and its
load. A test of a catalogued fault is in the level milestone whatever it
costs (*Levels*), and may break the second.

### CI

Two workflows run the tests on GitHub's runners, each built once and run
in jobs at once (the testing-time roadmap's D8). Every job first sets the
files and directories of its checkout to one old time. A job `build` then
makes what the tests need (`make check-tools`, then what else the tests of
the level campaign that can run there name, as `bin/rune-test run --level
campaign --dry-run` lists them, *What a test needs made*; a second dry run
fails the build if one is still missing or out of date) and hands the test
jobs, as one tar, what is newer at its end than at its start: what it made
or changed, files and directories, each with its mode and time, which an
artefact would not keep (but the runs, `tests/out`, and GMP's build tree).
A test job unpacks it over its own checkout, so that make finds what the
job `build` left, every target up to date, fetches the Rune release
the build chose to build stage 0 (`scripts/boot-host.sh`) before a test's
make would, and takes the stats of the frozen layer `lib/cache` again
(`make basis-cache-stats`): its memo holds the build's machine's, with which
no file of the job's agrees, so that every compile would read and hash the
libraries' sources again, which the instruction budgets of `tests/perf`
count ([units.md](units.md), *The stat memo*). The jobs of Rune's tests run with `--no-build`: they make
nothing (nor do the runs inside their tests, *What a test needs made*),
and a target the build did not leave up to date is an error of
the tests that need it (`make TARGET`), not a build on every runner. Each
test job runs at `-j 2` with a history of its own (*Running the tests*)
and keeps its events and summary for 14 days.

| Workflow, job | What | Jobs | Predicted |
|---|---|---|---|
| `check.yml` (each pull request and push to master), `build` | the Rune release (`make hosts`, no other host), `make gmp-dep doctor check-tools` with the pinned GMP (`GMP=yes`), `make portability native-runtime-aarch64 GMP=auto` (the VMs of other machines, and what AArch64's native executables are linked with, without their GMPs, as the nightly builds them), and what else the campaign's tests need | 1 | 15 min |
| `check.yml`, `test` | the level campaign, `bin/rune-test run --no-build --level campaign --shard I/12`, without the hosts, the VMs of other machines under qemu | 12 | about 75 min each, by what each test took there on 2026-12-31 |
| `check.yml`, `ffi-disabled` | the build without the FFI (`make FFI=no all`), of its own, with the pinned GMP (`make gmp-dep`) | 1 | |
| `check.yml`, `check` | the shards' summaries in one table, and a failure if a job failed: what a pull request waits for | 1 | |
| `nightly.yml` (every night), `build` | the Rune release, `make check-tools portability`, and what else the campaign's tests need | 1 | 11 min |
| `nightly.yml`, `archives` | beside `build`, the archives of the hosts' releases (`scripts/fetch-hosts.sh --archives all`) in a cache keyed by the pins alone, which `hosts` and `cross` restore where their own caches miss; a fetch that fails fails no job, and nothing is saved | 1 | under 1 min; 2-3 where it fetches |
| `nightly.yml`, `rune` | the level campaign, a group of components to a job: `rhc` in two shards, `compiler`, `lang` (the language, the runtime with its protocol models, native code) in five, `tools` (rscheme, rprolog and the servers), `rest` | 10 | 23-51 min, `lang` about an hour |
| `nightly.yml`, `hosts` | a host's suite (`tag:host:NAME`, *Hosts*) with what it waits for, strict, a job for each SML host that must build Rune, MLton and Poly/ML: the host and the Rune release (`rune-X.Y`, which every make runs) from a cache of their own (`make hosts HOSTS="rune NAME"`; where it has none, from `cross`'s, or built from `archives`'), its builds, which this job makes (MLton's one at a time, before the run), and its matrix's report (`report-NAME.md`) | 2 | MLton 35 min, Poly/ML 12 |
| `nightly.yml`, `cross` | `cross/*` (`tag:host:cross`), strict, with both hosts and the release from one cache (`make hosts HOSTS="rune mlton polyml"`) and their four builds, which it makes (MLton's one at a time); beside the jobs `hosts`, not after them (the testing-time roadmap's D6), as nothing passes between them, so as not to add to MLton's time | 1 | 30 min with six hosts |
| `nightly.yml`, `oracles` | the hosts' tests of no SML host and not `cross/*`: the outside oracles (the other Prologs and Schemes, Pillow, LittleCMS, ImageMagick, Matplotlib, fontTools, Batik, librsvg, xmllint), whose packages only this job installs, strict, `--no-build`, with the release fetched as the jobs `rune` fetch it | 1 | 10 min |
| `nightly.yml`, `compiler-mutants` | `make test-compiler-mutants`, a fourth of the mutants each (`COMPILER_MUTANTS_SHARD`, *Mutants of the compiler*) | 4 | 45-60 min |
| `nightly.yml`, `sdl` | the pinned SDL3 and its make targets | 1 | 5 min |
| `nightly.yml`, `measure` | the tag `measure`, alone on its runner | 1 | 85 min |
| `nightly.yml`, `random` | the tag `random-day`, the day's random programs (*Random programs*), which no level holds | 1 | 55 min |
| `nightly.yml`, `guard` | the coverage guard on `build`'s tree (*The coverage guard*): `make guard-vms guard`, and on Sundays and after a day that changed the compiler `make guard-weekly` (the coverage of the campaign's tests not of `check` on Sundays alone) | 1 | 15-29 min (about 3 by the ratio of record); the weekly part about 50 min more, and on Sundays 22-43 min more |
| `nightly.yml`, `report` | the jobs' summaries; a failure if a job of Rune's failed (`rune`, `compiler-mutants`, `sdl`, `random`), the hosts' (`hosts`, `cross`, `oracles`) and `measure` apart | 1 | |

So a pull request waits about 47 minutes, and the night takes about 1.6 h,
set by `measure` (each test job's time is its set-up and the runner's
schedule as the testing-time roadmap's E7 simulates it, on the CPU of
record of `tests/runner/levels.tsv`, a CI thread doing in 1 s what
takes 4.9 s here: check.yml's run 197 took 13,315 s of CPU at `-j 2` for
tests that take 65,714 s here). The hosts' jobs are predicted from their
tests' walls in the nightly run 49101801575 (at `-j 2`, two jobs of all
the hosts' tests then), halved, with their builds and set-up: MLKit's
5,727 s of tests, its matrix and `lib-hosts/mlkit` no longer one at a time
(*Hosts*), MLton's 3,270, SML/NJ 2026.2's 2,405, `cross/*` 1,593. The
outputs kept (*Hosts*) take most of that off a night whose hosts and
tests have not changed, about 90 % of the time of the tests they cover:
about 38 minutes off MLKit's job, 22 off MLton's, 15 off SML/NJ 2026.2's,
6 to 7 off each of SML/NJ 110.99.9's and 3 off Poly/ML's. The testing-time
roadmap's E4.4 found 75.6 % of those outputs unchanged from one night to
the next over 66 nights, and 55.2 % on the nights whose master had
changed. A run
that finds the hosts' caches empty (the first after a change of
`scripts/fetch-hosts.sh`, whose hash keys them) installs the hosts first:
SML/NJ 2026.2 builds its LLVM, 35 minutes here, in its job and in `cross`,
whose limit is 3 h as the jobs `hosts`' is. It builds them from the
archives of the releases, which the job `archives` keeps in a cache of
their own keyed by the pins alone (the lines `VARIABLE=${VARIABLE:-VALUE}`
of the script) and which those jobs restore where theirs miss: a change
to the script fetches nothing, and SML/NJ's server, one machine under two
names (smlnj.cs.uchicago.edu and smlnj.org, not mirrors) that GitHub's
runners have not always reached, is needed only on a night that changed
one of SML/NJ's pins or followed an eviction of that cache. Those caches
are saved as soon as `make hosts` has installed the hosts, not at the
job's end: a host whose tests fail is kept, one whose fetch or build
failed is not (the next night tries again), and the archives only when
every one was fetched. `scripts/fetch-hosts.sh` tries SML/NJ's other name
where one fails, which helps where a name fails and not where the machine
does, and gives a machine up for the rest of its run after four failed
connects in a row (each 30 s where it times out): a night on which
SML/NJ's server does not answer and its archives are not cached costs
each job that fetches them about two minutes before its `make hosts`
fails, not the eight minutes for each archive of the nightly run
49166936118. A host's
failure fails none of Rune's jobs (*Flaky tests*); `hosts`, `cross`,
`oracles`, `measure` and `guard` are listed apart in `report`. The jobs
`hosts`, `cross` and `oracles` keep, beside `summary.md`, `events.jsonl`
and `failed/`, the run's `make.log` (`make-question.log` under
`--no-build`) and, under `explain/`, the files that a failing test's
reason names, a library suite's `.out` say: the run's directory is too
big to keep whole.

The shards of `check.yml` are `--shard` of one selection (*Levels*): each
job computes the same twelve from `tests/runner/levels.tsv`, so a change of
the file moves tests between shards, and `runner/shards` holds the twelve
within 10 % of each other by its prediction. The groups of `nightly.yml`
are its matrix: each the tests of its components (`--component`) and of
none of the groups above it (`'!tag:component:NAME'`), and `rest` the tests
of no group's components, so that each test of the campaign runs once a
night (and a test that tests of two groups wait for, in both). A group
that grows past an hour is split in shards, as `rhc` is. The hosts' tests
run at a campaign's close as `hosts`, `cross` and `oracles` run them
between them, with the hosts: `make check-hosts` (*Hosts*), `bin/rune-test
run --level nightly --strict '!tag:campaign & !tag:measure'`. `oracles`
selects what the others do not (`'!tag:campaign & !tag:measure &
!tag:host:mlton & ... & !tag:host:cross'`), so that an oracle added to a
host suite runs there.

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
`pty`, `python3`, `cc`, `qemu`, `windows`, `netns` (unprivileged user and
network namespaces with iproute2, for the tests of `lib/net` that set the
network up: ICMP, many addresses of a name, multicast, `tc netem`), `strace`,
each host
(`mlton`, `smlnj-legacy`, `smlnj32`, `smlnj-dev`, `polyml`, `mlkit`; the
hint `make hosts HOSTS=NAME`) and each outside oracle (`swipl`, `guile`,
`pillow`, `fonttools`, `batik`, ...), each
a probe and an install hint in `tests/runner/main.sml` (the Prologs' and
Schemes' in `plchecks.sml` and `scmchecks.sml`), the hints
`scripts/doctor.sh` gives. A probe asks the machine, not what make builds,
since the probes run before the run's make: a host is its compiler (the
host's build of Rune, `bin/rune-mlton`, is a target the test needs made),
`pty` a PTY the runner's VM opens (`bin/rune-test pty-probe`), and
`windows` the Windows directory the runner finds (`bin/rune-test
windows-directory`). The tests of `lib/net` that need `netns` or `strace`
(`lib-net/*`) are tagged `library` and `nightly` (never `check`), so they
run where those capabilities exist and skip cleanly where a runner forbids
unprivileged namespaces. `bin/rune-test doctor [FILTER]` probes what the
selected tests need and says how to get what is missing. A run skips a test
whose capability is missing, with its hint; a run of the level milestone,
campaign or check fails a test of the tag `check` instead (and
`--strict` any): those levels must run every test of `check`, and none of
them needs a host or an outside oracle (*Hosts*), so what one lacks is the
machine's to fix (`make doctor`), not a test to leave out.
A test that compares with a program of another system, one that neither
`make hosts` nor CI's `check.yml` installs, is of a host's suite (D6;
*Hosts*, below): tagged `nightly` and `host:NAME` for each system it needs,
never `check`: it runs each night (`.github/workflows/nightly.yml`'s jobs
`hosts`, `cross` and `oracles` install those systems) and at a campaign's
close (`make check-hosts`), and no level but nightly holds it (*Levels*). They are
rprolog's and rscheme's differential suites (*rprolog's tests*, *rscheme's
tests*) and the libraries' oracles
`lib/image/diff_oracles` (`pillow`, `lcms2`), `lib/jpeg/diff_oracles`
(`pillow`, `imagemagick`), `lib/plot/diff_matplotlib` (`matplotlib`),
`lib/opentype/diff_oracles` (`fonttools`: fontTools and FreeType, on the
fonts the machine has) and `lib/svg/diff_oracles` (`batik`: Batik on Java
19 or later as `/usr/bin/java`, since before 19 the JDK's bounds of a curve
took in its control points, JDK-8176501; `librsvg`, `xmllint`).
A part of one that needs no other system stays in `check` under a name of
its own: `lib/image/color-lib-parity` is `lib/image/diff_oracles`'s
`--filter color-lib-parity`.
`RUNE_TEST_WITHOUT=pty,qemu` takes those as missing, to see what a machine
without them gets. `scripts/doctor.sh` keeps its scopes for what must be
there before anything is built.

### Hosts

Rune builds and tests itself with no system but the Rune release its stage
0 starts from (`make hosts`; `make` fetches it where it is missing): `make`,
`make check`, `make check-campaign` and `make doctor` need nothing else
(the testing-time roadmap's D6). Every test that needs another system, a
host SML compiler or an oracle that other people wrote, is of a *host's
suite*: it requires the system and is tagged `host:NAME` for it, and
`nightly`, never `check`, so that no level but nightly holds it.
`runner/check-requirements` fails a test of `check` that needs a host, and
a test outside the hosts' suites that has a host's build made.

Which hosts must pass (the owner's rule, 2026-12-20): MLton and Poly/ML
must build the compiler and the libraries it needs, and their suites run
at a campaign's close (`make check-hosts HOSTS='mlton polyml'`). `cross/*`,
which needs both, runs each night with their suites. SML/NJ's and MLKit's
suites ran each night, and their builds were of `cross/*`, until those
builds of Rune broke (dropped 2026-12-24); a build of theirs is not worked
around, and comes back with a release that makes it again. `make check-hosts
HOSTS=smlnj-dev` runs one of them by hand, `HOSTS=all` every one. What a host's
suite runs of anything else (`lib-hosts/*` of a library the compiler does
not need, the FFI model's host builds) is informational: a failure there is
a `HOST-BUG` deviation, never a change to the library.

`make check-hosts` runs them, with `--strict`, so that a missing host is an
error and not a skip: by default (or `HOSTS=all`) every host's test, the
level nightly less the campaign and `measure` (`--level nightly
'!tag:campaign & !tag:measure'`, which the nightly's jobs `hosts`, `cross`
and `oracles` run between them, *CI*), which is every suite's tests; or the
tests of the suites `HOSTS` names, `tag:host:NAME` for each, with what they
wait for (`make check-hosts HOSTS="mlton cross"`). A host's matrix of the
Basis has its own report, `matrix/report/HOST` of the host's suite
(`tests/out/matrix/report-HOST.md`): it waits for the host's two
configurations (`native:HOST`, `xc1:HOST`) and for Rune's, which says what
the host did not run, and explains the host's alone; the reports take turns
(the pool `matrix-report`), as each rewrites the matrix's `timings.tsv`. A
selection of `bin/rune-matrix` (`make matrix`) has one report of every
configuration it selects, `tests/out/matrix/report.md`
([basis-compat.md](basis-compat.md)). The runner makes what they need, the
hosts' builds among it (`bin/rune-mlton`, `bin/runeisa-mlton`, ...; MLton's
take about 10 GB, so on a machine of less than about 32 GB make them first,
one at a time: `make -j1 host-builds bin/runeisa-mlton`). Every commit
remakes them, since `build/config.sml`, which they compile, names it. With
every host, at `-j 8` here, `make check-hosts` took 5.4 h of wall and
50,300 s of CPU (2026-12-13), its last 2.4 h one test at a time: MLKit's
486 jobs of the matrix and 56 of `lib-hosts/mlkit` then took the pool
`matrix`, about 15,400 s in series. They no longer do: each compiles in a
directory of its own (*Writing a test*), the matrix's with copies of the
test's sources and the library of `xc1:mlkit` that its prepare compiled,
which the collects only read; MLKit's builds of the matrix, 16 tests in
both its configurations at `-j 4`, made the same records in 546 s as in
894 s one at a time, and wrote nothing outside their own directories
(2026-12-13). The longest test of a host is then SML/NJ 2026.2's longest
collect, 788 s. They run each night in CI (`.github/workflows/nightly.yml`:
a job for each host, which installs it and the release with `make hosts
HOSTS="rune NAME"`, one for `cross/*`, with every host, and one for the
outside oracles, with their packages) and, MLton's and Poly/ML's, at a
campaign's close. The suites (tests of the level
nightly, 2026-12-13):

| Suite | Tests | What |
|---|---|---|
| `host:mlton`, `host:smlnj-legacy`, `host:smlnj32`, `host:smlnj-dev`, `host:polyml`, `host:mlkit` | 2,070 to 2,074 each | the host's build of the compiler (`compiler/HOST`) compiling `tests/lang` and `tests/errors` (`compile/HOST/*`, `errors/HOST/*`) and running `tests/lang` (`lang/host-HOST/*`); the Basis Library suite on the host (`matrix/...`, 972) and the libraries (`lib-hosts/*`); the FFI model's, generator's and shims' host builds; for `mlton` and `smlnj-legacy`, their builds installed (`scenarios/install/HOST`); for `mlton`, `runeisa` as it builds it (`isa/mlton`) |
| `host:cross` | 698 | `cross/*`: the three builds of the compiler (Rune's, MLton's and Poly/ML's), and of `runedoc` compile every program, example and suite to the same bytes, and the builds of the compiler make the same native code (`cross/@native`); it needs both hosts |
| `host:swipl`, `host:gprolog` | 7, 1 | rprolog's comparisons (*rprolog's tests*), and `pl/repl/transcript_differential` |
| `host:guile`, `host:chezscheme`, `host:plt-r5rs`, `host:plt-r6rs`, `host:chibi-scheme` | 8, 10, 2, 9, 3 | rscheme's comparisons (*rscheme's tests*), and `scm/unit/expand_differential`, `scm/unit/library_r6rs_differential` and `scm/r6rs/num_bv_uni_differential` |
| `host:pillow`, `host:lcms2`, `host:imagemagick`, `host:matplotlib` | 2, 1, 1, 1 | the oracles of `lib/image`, `lib/jpeg` and `lib/plot` |
| `host:fonttools` | 1 | `lib/opentype/diff_oracles`: every font under `/usr/share/fonts` read by Rune and by fontTools and FreeType, so that what it reads is the machine's; of a font of bitmaps alone (`NotoColorEmoji.ttf`: `CBDT`/`CBLC`, neither `glyf` nor CFF) it expects `OpenTypeOutline.glyphOutline` to raise `MissingRequiredTable`, as fontTools has no glyph set of it, and FreeType renders its first size in colour |
| `host:batik`, `host:librsvg`, `host:xmllint` | 1 | `lib/svg/diff_oracles`: Batik, librsvg with Cairo, and xmllint on what `lib/svg` writes |

A test that compared with a host where one was installed and passed in
silence where none was is split in two: its checks of Rune alone keep its
name and level, and its comparison is a test of the host's suite named
`NAME_differential`, each a part of the unit suite (`--filter
!differential`, `--filter differential`): `pl/repl/transcript`,
`scm/unit/expand`, `scm/unit/library_r6rs` and `scm/r6rs/num_bv_uni`.
The tools the tests run are Rune's builds: `runeisa` of `isa/rune` and `make isa`, and the compiler that
`runner/matrix-cache-faults` compiles with; MLton's builds are the host
suites' (`cross/*`, `isa/mlton`).

Some tests of a host are not nightly and so not in `make check-hosts`:
the benchmarks on the hosts (`benchmark-checks/*/native-HOST` and
`benchmark-controller/extra/*/native-HOST`, the tiers `benchmark-checks`
and `benchmark-extra-checks`), the hosts' laws (`host-laws/HOST/*`, `make
test-laws-hosts`) and the FFI projects of SDL and Win32 built by every host
(`ffi/sdl/host-projects`, `ffi/win32-hosts/*`; `make test-sdl-hosts`,
`test-win32-hosts`).

The nightly's jobs `hosts` keep each host's outputs from night to night
(the testing-time roadmap's M5, its D3 A). Where `RUNE_HOST_OUTPUTS` names
a directory (`build/host-outputs` there, from CI's cache: an entry for
each host and runner image, with the pins' hash in its key), each collect
of a host's configuration of the matrix and each test of `lib-hosts/HOST`
keeps what the host produced, the record of its run or its build's
status, output and messages, under a key of what that depends on
(`tests/runner/hostoutputs.sml`):

* the host: its program and where it is installed, the version it says,
  its pin in `scripts/fetch-hosts.sh`;
* the test's sources, and what a library test may read: every file of its
  own directory, every file below each path of the tree that a string of
  its source names (`tests/lib/unicode/`, `examples/virtual/table`; a path
  of two names or more), and the reads of `LibHosts.reads`, what it reads
  by a path it makes as it runs;
* the suite's shared files: `tests/basis` but its programs,
  `deviations.txt` and the laws' and `xc2`'s files;
* the harness that runs the host: `bin/rune-matrix`'s sources
  (`MATRIX_DEPS` of the Makefile) or `Hosts`' and `libhosts.sml`, and
  `lib/test/runner`;
* the limits;
* for `xc1`, Rune's Basis as the host loads it: the files of its prelude
  and those the prepare took, by their bytes, with the tables it made.

A run whose key is unchanged takes the kept output instead of running the
host, and judges it as it would a new one. A pass is never kept, only what
the host printed, so that a change of `deviations.txt` or of an expected
file is judged the same night. Only an output whose judgement passed or
was explained is kept. None is kept that a line `HOST-FLAKY` explains, nor
one that ran out of its time, nor the second run of a collect whose first
did not explain all (*Flaky tests*). A kept output that today's judgement
fails is refused, and the host runs again, as on a miss.

Rune's own suites keep nothing. Nor do these parts of the hosts' suites:

* the hosts' builds of the compiler (`compile/HOST`, `errors/HOST`,
  `lang/host-HOST`), whose outputs change with the compiler on nearly
  every commit;
* the prepares;
* the laws;
* the benchmarks;
* the outside oracles.

What a test reads was found by tracing each test's run on Poly/ML (`strace
-f -e trace=%file`, 2026-12-13), the matrix's Basis tests that read and
write files among them. The Basis tests read no file of the tree that their
key leaves out: each writes and reads its files in its own directory under
`tests/out`. Of the library tests, two read by paths they make, which no
string names. Both are `compiler.api` and `compiler.analysis`, whose
compiler sessions on `lib` find libraries by their names in `lib`, each
`library.build` below it, and `library.build` at the root.
`compiler.analysis` reads the Basis's files in `lib/basis` as well. They
read `lib/cache` too, which no key names: a record there is believed only
where every file it was made of is as it was ([build.md](build.md), *A
library's index*). `runner/host-adapter` holds each test's key to what the
trace found and to every path its source names.

A run notes what it did under `RUN/host-outputs/`, a file a test in
`reused`, `ran`, `kept`, `refused` and `unkept` (one that ran and was not
kept, its file saying why), and the report of a host's matrix counts it.

Poly/ML's suite here at `-j 4` (2026-12-13):

| Run | CPU-s, all | CPU-s, the suite's own tests | Outputs |
|---|---:|---:|---|
| first, with no entry | 1,973 | 1,360 | kept 518: 53 of `lib-hosts`, 242 native records, 223 of xc1 (its 19 others run no host) |
| second, nothing changed | 921 | 297 | reused all 518, with the same verdicts |
| third, the pin changed | | | reused none |

The second run reused 78 % of the suite's own CPU. The entry was 7.4 MB, or
0.6 MB compressed.

In CI the outputs kept are a share of each job's tests' time (the nightly
run 49101801575):

| Job | Share of its tests' time |
|---|---:|
| MLKit | 88 % |
| MLton | 90 % |
| SML/NJ 2026.2 | 85 % |
| SML/NJ 110.99.9, 32-bit | 72 % |
| SML/NJ 110.99.9 | 69 % |
| Poly/ML | 60 % |

## Flaky tests

A test that passes and fails with nothing changed is flaky (D17). The
runner gives three ways to find one and two to live with it:

* `bin/rune-test run FILTER --repeat N` runs the selection N times, and
  `--until-fail` until a run fails (at most N times, 100 by default);
  `--under-load` keeps every processor busy beside the runs, which is what
  makes a test that races fail;
* `bin/rune-test stats` ends with the tests whose verdict changed most
  often between runs (the history's flips);
* a test of the tag `flaky`, which the runner gives the hosts' tests and
  no other (below), runs once more when it fails, and a pass then is
  `FLAKY`, reported and no failure;
* a failing test can be quarantined until a date in
  `tests/runner/quarantine.txt` (`rune-test | PATH | QUARANTINE | until
  YYYY-MM-DD: why`): its failure is `QUARANTINED`, reported and no failure,
  until the date, and fails again after it, so that a quarantine is never
  forgotten.

A Windows program that WSL does not reach is not a test's failure: under
load WSL's wait for the program's connection ends, and it writes
`<3>WSL (...) ERROR: UtilAcceptVsock` in the program's place and exits
with 1. The runner starts such a program again, three times at most, and
writes each such start to `windows/wsl-retries` of the run's directory
(`WindowsDir.reached`); a program that wrote anything, or failed in
any other way, is not started again. The Windows VMs run from a copy on
Windows' own disk (`WindowsDir.program`): from the Linux side each start,
and each `fork`, reads the VM through WSL's file server, and a test that
forks often then runs past its limit on a loaded machine.

The hosts' tests (*Levels*: a host's test) are `flaky`, all of them, as
the runner tags them (`Levels.tag`), and nothing else is: the nine faults
of a host in the testing-time roadmap's catalogue were all SML/NJ's,
which fails now and then on a commit it passed (its D7), so a host's test
runs once more when it fails; Rune's own tests never do, since a flake of
theirs is load or a fault to find. A host's failure that is known and not
yet mended goes into `tests/runner/quarantine.txt`, always with its end
date and who looks; no line `HOST-FLAKY` is added to a file of
expectations after a night fails, as one was before. In CI the hosts'
tests run in jobs of their own, whose failure fails none of Rune's
(*CI*).

The Basis matrix judges a host's run in two tests: `matrix/CONFIG/collect/TEST`
runs the test and records what it printed, and `matrix/CONFIG/compare/TEST`
judges the record (and the host's report reads every record). Run again,
the compare would read the same record, so a host's collect whose record
has a failure that no deviation explains runs the test once more itself
and keeps the second record, with what the first did not explain in
`TEST.again` beside it; the compare is then `FLAKY` when the second
explains all, and fails as before when it does not (the testing-time
roadmap's defect 47: SML/NJ 110.99.9 loses a real in a collection now and
then).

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
| skip | `HOST-ABSENT`, `HOST-HANG`, `XC1-NA`, `XC2-NA`, `UNTESTED`, `UNSUPPORTED` | the test is not run, and is reported as skipped with the reason; a line that names no test is stale |
| quarantine | `QUARANTINE`, with `until YYYY-MM-DD:` | the test runs, and its failure fails nothing until the date; after it the line is stale |

The files stay where they are: `tests/native-skip.txt`, `tests/windows-skip.txt`,
`tests/portability-skip.txt`, `tests/escape-skip.txt`, `tests/external/mlton-skip.txt`,
`tests/lib/deviations.txt` and `tests/cross/deviations.txt` are in this
format, and `make check` holds each to parse and to name programs that
exist (`expectations/*`), as it does `tests/native-left.txt`, which has a
format of its own: how much each program runs without native code
([native.md](native.md), *What is left*). `bin/rune-test native-left
[PROGRAM...]` prints that list as it would have to be: it makes the list's
programs native again, or those alone whose names begin by a PROGRAM
(`lang/`, `fibers/claimed`), each at the levels of its lines and in the way of
the test that holds it to them, runs them, and leaves out the line of one that
has nothing left; `--write` puts it into the file. It says on standard error
which program has more than its line; that is a fault to mend, as a program
that is not in the list and has something left is, which only the tests find.
The causes of the functions that the compiler left are the compiler's own
word; any other stays until it is taken out of `causes`
(`tests/runner/nativeleft.sml`), which is done first when a change takes one
away, and a line that then has no cause has `?`, which the test
`expectations/native-left` refuses: somebody has to find why. The test
`native-left/@command` has it mend a list whose lines say too much.
`tests/cross/deviations.txt` is check-cross's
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
`HOST-HANG` is a known hang: a host's run that never ends, for a bug of
the host's own, which would otherwise wait for its time and then pass as an
expected failure (a timeout is never a pass). Its line names the host's
version, and the run is not made there: `lib-hosts/HOST/LABEL` is skipped
with its line as the reason (`tests/lib/deviations.txt`, `native:polyml@5.9.2`
for `zmtp.zmtp`), and in the matrix the sections of a test that hold the
checks it names are left out of the run, their checks reported `SKIP`
(`tests/basis/deviations.txt`; a check that hangs is put in a section of its
own for it, `tests/basis/README.md`). A hang that stops is noticed in two
ways: a host of another version (`scripts/fetch-hosts.sh`) runs the test
again, where a hang that remains fails as a timeout or an unexplained check,
and `lib-hosts/HOST/@stale` fails while a line names a version that is not
installed; and `RUNE_HOST_HANGS=run bin/rune-test run 'lib-hosts/polyml/*'
'matrix/*-polyml/*'` runs the known hangs all the same: a run of
`lib-hosts` that still hangs is explained by its line and one that ends
fails; in the matrix the line explains a check that still fails, a check
that still hangs runs its test out of its time (`@load/TEST`), and one that
passes leaves the line stale.
`tests/basis/deviations.txt` is read by the engine for the Basis suite in
Rune's configurations (`tests/runner/basis.sml`, with the rule of the
retired `tests/basis/run-matrix.sh`: any line explains a failure, and a
line that explains none is stale), and by `bin/rune-matrix` for the hosts; `tests/basis/law-skips.txt` (lines of
three fields, of every way) by the engine for the laws
(`tests/runner/laws.sml`).

## rhc's oracles and corpus

rhc's Haskell 98 mode is judged against oracles and a corpus that stay outside the tree (the haskell98 roadmap's M3,
D52; Haskell 2010's are below, *rhc's Haskell 2010 oracles and corpus*). The corpus's licences, its manifests and its
compat layer are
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
  `@stale`, needing `bin/rhc` made and requiring `hs-corpus`, judge rhc on the same 82 the same way (a module but Main checked with
  `--typecheck-only`, a program compiled and run on the register VM), its lines of way `rhc` (G2's line
  "conformance98 green, or each failure a recorded reading").
- `hs-corpus/data`, `source` and `faults`, in `check`: the data is whole and agrees with itself and with
  `oracles.txt`, nothing lands under `tests/hs/corpus/` but its data, each of E7's hard cases has a reading, the
  source rewrites do what E8's did on planted text, and the harness fails where it must on fake oracles.

A job is also a command: `bin/rune-test hs-oracle conformance hugs`, `hs-oracle judge ghc nofib-2019`,
`hs-oracle run nhc98 jhc`, `hs-oracle stale ghc`, `hs-oracle ghc-shim`; `RUNE_HS_OUT` moves their output from the
run's directory.

rhc goes through the same corpus (`tests/runner/hsrhccorpus.sml`, `hslazyports.sml`) as Haskell 98, the
`RHC_LANGUAGE` of `bin/rune-test` (*rhc's tests*), in the tier `nightly`:

- `hs-rhc-corpus/m13-SET` and `rest-SET`, needing `bin/rhc` made and requiring `hs-corpus`: each program of
  `tests/hs/corpus/accept.tsv`, prepared in the variants the oracles judge it in and last under D35's
  `--dotted-names`, through `bin/rhc --typecheck-only`, which checks its names, fixity and types.
  `m13-SET` are the rows of M13's done-when, both judges accepting and nothing needed (815 in all, in `h98`);
  `rest-SET` the others. A program both judges accept and rhc refuses is a finding: it fails its job unless a
  line of `tests/hs/rhc-corpus.txt` names its cause, in the format of *Expectations* with the outcome first
  (`rhc | ghc/should_compile/x::check | RUNE-DEV | reject: ...`); what rhc says of a program the judges do not
  both accept is kept in the job's results and judged by nothing. `@stale` fails a line that explains no
  refusal of a job that ran.
- `hs-lazy-ports/PORT`, needing `bin/rhc` made and requiring `rhc-compiles` (which compiles and runs hello, so held until rhc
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
  (the lead's ruling 47), `nightly`. Each step's wall time is kept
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
copy; by D40's B the CPP rule is a switch, `HsFilter.cppAdmitted`, which is on, admitting CPP without `#include`).
The family is `tests/runner/hsfilter.sml` and `hsoracles2010.sml`:

- `hs-oracles2010/ORACLE/judge-SET`, `probes`, `run` and `@stale`, with `@ghc2010-shim` and `@mhs2010-cache` first,
  in the tier `nightly`, each needing its oracle's capability and its set's trees (`hs2010-corpus`, `hs-corpus`,
  `hs-hackage`): they reproduce E8's verdict of each candidate in each oracle it asked (label `h10`, gext's `h10ext`),
  the 23 probes of g10's limits held to the Report (`h10probe`), and the run tier held to E8's record (`h10run`). A
  difference is a failure unless a line of `tests/hs/oracles.txt` explains it, its reason beginning with the outcome
  (`g10 | limits/L04_show_record::h10probe | HOST-BUG | output: ...`); `@stale` fails a line that explains no failure
  of a job that ran. Their output is under `RUNE_HS2010_OUT` (the run's `hs-oracles2010/` if unset).
  With D40's switch on, `judge-SET` asks g10, gbase and gext of the 91 candidates it admits among the set's,
  with `-XCPP` under rhc's macros, held to `tests/hs2010/corpus/cpp-admitted.tsv`, and asks the other oracles of
  none of them; `hs-oracle2010 judge-cpp ORACLE` asks of the 91 alone, the switch on whatever the filter's is.
- `hs2010-corpus/data` (in `check` and `quick`): the data is whole and agrees with itself, the run tier's licences are
  surveyed and only its 25 new 2010 programs are vendored, under their trees' `LICENSE` files, nothing else lands
  under `tests/hs2010/corpus/`, and the 2010 lines of `tests/hs/oracles.txt` agree with the record, every departure E8
  recorded on a probe among them. `hs2010-corpus/faults` (in `check`): the filter on planted text, the switch's two
  ways and a Hackage component's cabal flags as Cabal resolves them on the host (its own section, the common stanzas
  it imports, conditionals, braces, the old flat form), and the filter before a fake GHC, which must see no Template
  Haskell, no `#include` and no ANN pragma, and with the switch on sees a candidate CPP admits under `-XCPP` and rhc's
  macros and none whose text would have its cpp read a file. Nightly, `hs2010-corpus/filter` runs the filter over the
  trees and holds it to E8's 167 and `cpp-admitted.tsv` to the candidates the switch admits, `hs2010-corpus/vendored`
  holds the vendored programs to the trees' bytes, and `hs2010-corpus/cpp-samples` holds rhc's CPP to `ghc -cpp -E`
  line by line on E3's sixteen samples, but at the lines `tests/hs2010/corpus/cpp-samples.tsv` names.
- `hs-rhc-corpus2010/KIND-SET/K` and `@stale` (`tests/runner/hsrhccorpus2010.sml`; the roadmap's G2, *The
  corpus*), in the tier `nightly`, each needing `bin/rhc` made and its set's trees: each row of `accept.tsv`,
  Hackage's 355 components g10 accepts among them, compiled by `bin/rhc --language=haskell2010` and never run, and
  each row of `reject.tsv` put through the same compile and held to be refused. A candidate is copied as g10's is,
  after the filter, its pragmas blanked; each main whose module is `Main` is compiled to a program of its own and the
  others (a library's exposed modules) are imported by one `Main` of `main = return ()` the harness writes, against
  one store in the copy; a main the filter's scan takes for `Main` and rhc reads as another module (a no-break space
  after `module`, white space to 2010's lexer) is copied to that module's path and imported by a `Main` of its own.
  An accept row rhc does not compile (`ID::compile`), or a reject row it does not refuse (`ID::refuse`), fails its
  job unless a line of `tests/hs/rhc-corpus2010.txt`, in the form of `oracles.txt`, gives its cause, the outcome
  first (`rhc | ID::compile | RUNE-DEV | reject: ...`); `@stale` fails a line that explains no finding of a job that
  ran. A set's rows are in shards, a row to the shard of its place in the set modulo their count
  (`HsRhcCorpus2010.shards`), and `hs-rhc-corpus2010/data` (in `check`) holds the file to its form, every set of the
  tables to its shards, and the harness to a fake rhc on planted rows (a refusal in a library's module, the filter
  before rhc, a crash, a main that is another module, a reject row compiled, a line of another outcome, a stale
  line). Their output is under `RUNE_HS2010_RHC_OUT` (the run's `hs-rhc-corpus2010/` if unset).

A job is also a command: `bin/rune-test hs-oracle2010 judge g10 ghc-h2010`, `hs-oracle2010 probes hugs`,
`hs-oracle2010 run gbase`, `hs-oracle2010 stale g10`, `hs-oracle2010 ghc-shim`, `hs-oracle2010 mhs-cache`,
`hs-rhc-corpus2010 accept hackage 3`, `hs-rhc-corpus2010 stale`; and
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

`functors/@generated` runs 16 programs from seed 1, a minute or two, in the
tier `nightly`; `functors/@generated-short`, four of the seed's, in the
tag `check`; `functors/@regressions` runs each program of `tests/functors` (in the form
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
the compiler, makes the same bytes about three times as fast, where MLton
is installed: `make hosts HOSTS=mlton`; the default, `bin/rune`, needs no
host). Each failure
is shrunk and kept in `DIR/failures/seedS-caseN`: its units, `program.sml`
(which `bin/rune-functor-gen run FILE` runs again) and `modes.txt`, what
each mode compiled with and printed; the run goes on with the next seed.
`bin/rune-functor-gen show --seed 0xHEX --size N` prints the program of a
failure's replay token `HEX:N`, as it was drawn.

## Random programs

`bin/rune-random` (`tests/runner/randomsml.sml`, `randomcut.sml`,
`randomrun.sml`) draws programs of Standard ML, with
`lib/test/property`'s generator, for the native back end ([native.md](native.md)) and
what comes before it. A seed is a program and a way to make it: a level, a
collector under stress or none, native code as for a program with fibers or
not. The reference is the program's bytecode at `-O0`, interpreted: no pass
that optimises has touched it, and no machine code runs. The program is
then compiled with native code at the seed's level under `--lint=2`, and

- natively it prints the same and exits with 0, with no function that the
  back end left to the bytecode, no instruction interpreted and no function
  that the JIT compiled (the numbers that `tests/native-left.txt` is made of,
  `tests/runner/nativeleft.sml`), so that a function that native code
  refuses is a failure as a wrong answer is;
- the bytecode of the same compile prints the same, interpreted and at tier
  2, and allocates as many bytes and objects as the native run.

What of that fails says on which side of `Low` a fault is: native code
alone, or the bytecode too.

A program is well typed by construction, ends, and prints what each of its
functions gives for three sets of arguments, or the exception it raises,
and after each function the variables of the top level: refs of every type,
arrays of ints, reals, characters and datatypes. The functions compute with
`int`, `word`, `Int64`, `Word64` and `IntInf` numbers, most near an edge of
their type, reals, strings, vectors, arrays, refs, lists, datatypes and
closures, in loops, recursion, folds and handlers. What an allocator of
registers finds hard is drawn on purpose: many variables of mixed types
that live across a call, loops whose values move round among more places
than a machine has registers, two functions that jump to each other with
values of their own, calls of more arguments than registers, closures given
more arguments than they take, or fewer. One program in twenty has some
thousand bindings at its top level, and one in ten some hundreds in one
`let`; one in four has an interrupt that waits behind the mask, so that
each of its polls goes the slow way and comes back. The number of turns of
a loop is bounded by what its body costs, so that a program ends in a few
hundredths of a second.

A program that fails is made smaller for as long as it fails in the same
way: whole functions go first, then the collector's stress, what every
program declares and this one does not use, bindings and lines, and last a
term becomes one of its own of the same type, or the simplest of it. A
program of 60 KB is then one function and the line that calls it, after a
hundred compiles or two (`--cuts N` is how many it may take). Both are
kept, `program.sml` and `cut.sml`, in the directory `seedN` of the test's,
each with its way in its first line, which `bin/rune-random run FILE` reads.
A fault found so goes, as its small program, into `tests/aot` or
`tests/lang` with its `.expected`, as any other.

`native/random/1` to `native/random/20` (tag `check`) judge the seeds 1 to
20, which have every level with each collector, an interrupt that waits at
each level, and both of the large forms; and `native/random/@planted` gives the
harness a fault to find, a VM that has another name for `Overflow` in
native code alone, and holds it to a small program that shows it.
`native/random-day/1` and `/2` (the tag `random-day`, in no level, so that
what a pull request is held to is the same from one day to the next) take
each day other seeds, for 50 minutes each: `nightly.yml`'s job `random`.

By hand: `bin/rune-random check --seed N --count N --out DIR`, or
`--seconds S` for as many seeds as there is time for, `--size N` for
programs of another number of functions than 24, and `--rune BIN` and
`--vm BIN` for another compiler or VM; `bin/rune-random show --seed N` prints
a seed's program. `--suspensions` adds suspensions as lazy ML's, and
`--callbacks` functions that C calls back, which no seed has unasked:
native code leaves functions that make or force the first, and runs the
second in the bytecode ([native.md](native.md), *What is left*).

## rhc's tests

rhc has its programs under `tests/hs`, and those of Haskell 2010 alone under
`tests/hs2010` (*Haskell 2010's table and suites*), run by the machinery that runs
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

The jobs' rhc is Haskell 98's: `bin/rune-test` sets `RHC_LANGUAGE` to
`haskell98` for itself and its jobs too ([rhc.md](rhc.md); the
haskell2010 roadmap's D3), so that a command of `bin/rhc` this file names
without a language, and a job's that names none, is of Haskell 98 whatever
rhc's default is (Haskell 2010's, so that such a command typed outside
the runner, its variable unset, is of 2010 unless it says
`--language=haskell98`). So do the wrappers of the runner's other
entries, which run its jobs with their caller's environment (the Makefile's `RHC_PIN`):
`bin/rune-scenarios`, whose `scenarios/dist/rhc` compiles Haskell 98 with
the installed rhc, `bin/rune-windows` and `bin/rune-terminal`, which run
that scenario, `bin/rune-matrix`, `bin/rune-suite`, `bin/rune-bench-check`,
`bin/rune-laws-hosts` and `bin/rune-doc-check`. A job of Haskell 2010
names it: `--language=haskell2010` (the 2010 suites and `hs/ffi/*`,
*Haskell 2010's table and suites*),
`-XHaskell2010`, the 2010 language over 98's library
(`hs2010/guards/*`), or a case's `cmd` (`hs/language/*`).
`hs/language/environment` holds rhc to the variable (*A module's
language*).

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
  `register-opt` (tier 2), and nightly under gc-stress on both bytecodes
  (the haskell2010 roadmap's G2), `gc-stress` (`bin/runevm --jit=all
  --jit-tier=2 --gc-stress 3`) and `stack-gc-stress` (`bin/runevm-stack
  --gc-stress 3`), as `hs/core/vm45/NAME` runs Core's programs but without
  its `--gc-verify`, whose walk of the heap at each collection takes a
  program of 0.3 s past two minutes; `hs/lang/typecheck/NAME`,
  `hs/errors/typecheck/NAME` and `hs/accept/NAME`. The suites of 2010
  (`hs2010/...`, `hs2010/shared/...`) have the same ways; the extensions'
  (`hs/ext/...`) D56's three. They need `bin/rhc`
  made (`Test.needs`); where there is no program there is no job. With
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
  `nightly`; `hs/accept/NAME` is `check`. A program's stack compile
  (`hs/compile/stack/NAME`) and its way `test` are `check` for one program
  in `HsLang.stackOneIn` (8), by the hash of the sample below, and for
  a program whose stack job a line of `tests/runner/levels.tsv` names (a
  catalogued fault's catcher, a mutant's cheapest, a pair of E3's), and
  `nightly` and `campaign-only` for the others: the stack VM is the
  register VM's differential oracle, and the level campaign runs them all.
  2010's suites and the extensions' have these tiers too. The register way and the refused
  programs of the sample below (ruling 47's) are also `quick`. The families that repeat a program
  (`hs/desugar/orders`, `hs/meta`'s relations, `hs/roundtrip/rhc`,
  `hs/interp-vm`, and the shards of `hs/snapshot` and `hs/hslint`) run in
  `check` a fixed sample, one program in `HsLang.sampleOneIn` (16), those
  whose name's FNV-1a hash is 0 modulo it, and never one of
  `lang-nightly.txt`; `nightly`, every program (`tests/runner/hslang.sml`,
  `HsLang.sampled`). The families that are the conformance's evidence,
  each a program of its own, are never sampled (the lead's ruling 52):
  `hs/compile`, `hs/lang`'s ways and checks, `hs/accept`, `hs/errors` and
  the corpus's runs, whose tiers are *rhc's oracles and corpus*'s.
* **What they cover.** The component `rhc` (`tests/hs`,
  `lib/language/haskell`, `src/rhc`, `share/rhc`, `rhc.build`, and rhc's
  harnesses in `tests/runner`): its tests are tagged `component:rhc`, so that
  `--changed` runs rhc's tests alone for a change there, and
  `--component rhc` lists them (*Components and what changed*);
  `scenarios/dist/rhc`, which packs rhc and its snapshot and compiles and
  runs a program with the installed rhc, is `rhc`'s as well as `dist`'s.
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
`nightly`, and in `check` the sample of ruling 47 by the file's base
name; `hs/roundtrip/rhc-printers/PATH` with the implicit and exact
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
  round as a file does (`hs/roundtrip/rhc/@generated`, the seed's 64 trees,
  nightly; `@generated-short`, its first eight, in the tag `check`).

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
program exists and the judges have seen it (the haskell98 roadmap's M19),
and that roadmap's G2, no row `Planned`, holds: every row is `Supported`.
A program whose every row is `Planned`, in either table, has its jobs and
its round trips listed and held (`SKIP`, not run), so that a program can
land with its clause before rhc passes it, and a row's leaving `Planned`
is what turns them on.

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
Core's interpreter (but one marked `-- interp: slow:`, which it cannot run
in time; a run that times out fails, since two timeouts agree on nothing),
every eighth with its Core compared too in its
canonical form (`--dump-after=desugar --canonical-core`: what `main`
reaches, each declaration by name, since the units are joined in another
order than a whole desugaring's and a whole one may keep a value nothing
reaches); the shards nightly, and, of the tag `check`, `accept/sample`,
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
eighteen modules a program may import, by `bin/rhc --dump-names` of
`All2010.hs`, which imports each, are the Report's (`exports.tsv`, 650
pairs from the pristine's export lists and T10's synopses), Data.String's,
which is base 4.3's (2 pairs, M22's OverloadedStrings), and Data.Kind's,
rhc's own (1 pair, M19's name of the kind of types), but for those a row
marks with a later milestone (none since M14); `compile`,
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
built by the good Rune as make builds `bin/rhc.rbc`, from `rhc.build`
(`HsMutants.buildRhc`: in a tree of links to the root's files, the edited
files copies, with no store), so that the build file's annotations hold,
which a list of the plan's files does not carry (`src/rhc/address.sml`'s
`allowAddress`), into an rhc of its own, with no stage two, as rhc never
compiles itself. Each names the jobs that must fail on it, jobs
that run (rows out of `Planned`). Its job builds it, says how many of rhc's
outputs (tokens, tree, check) on an even sample of `tests/hs`'s programs
differ from the good rhc's, the checks run with `--share` against the
library and with a store each side's own, which a one-line `Main`'s check
fills first, so that each side compiles the library once (a mutant has the
good rhc's Config, which keys a store, so the two never share one). Where
that `Main` fails, the library does not compile under that rhc and no
file's check is run: under the good rhc, `hs-mutants/good` is `ERROR`, with
no baseline, as is any mutant judged against none (`hs-mutants/baseline`
checks that); under a mutant, its verdict says "library does not compile
under the mutant (the good rhc's does): 160 checks not run", comparing the
tokens and trees alone, and that is the corpus catching it, never a count
of lines that were not run. The job then runs the jobs it names in a tree of links to
the root in which `bin/rhc.rbc` is the mutant's and `bin/rhc.layer` an empty
file, so that the mutant makes the library's units itself rather
than take the good rhc's snapshot. That run makes nothing (`--no-build`): a make in a
tree of links would write through them into the root and make `bin/rhc.rbc`
again from the sources unedited. `CAUGHT` by the first that
fails, or else by the corpus where the library does not compile under it, else `UNCAUGHT`, or `UNEXERCISED` where no output differs, or
`STILLBORN`, or `ERROR` where the run made a target or lacked one, or there is no baseline, each but
the first a failure, as is a named job that does not
run; `hs-mutants/tree` checks the tree itself. A mutant that names no job is `EQUIVALENT` once it builds, its note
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
`-- vm: no: REASON`, as `hs/core`'s `; vm: no:` does; one whose output is the
VM's runtime's (a handle's buffering, which the interpreter does not have) on
a line `-- interp: no: REASON`, and one the interpreter cannot run in its
600 s on a line `-- interp: slow: REASON`: either is the VM's alone and
passes with its reason. A run that times out fails, and nothing is compared:
a timeout is neither a value nor a bottom. Held while the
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
`Planned`; a run that times out fails, and a program marked `-- interp:
slow:` (*rhc's interpreter against its VM*) is not run on the
interpreter. The programs avoid what M14's deriving and the runtime's arrays
are still to give, and their expected output is GHC's.
The seeds for desugaring (clause order reversed, `~` made strict, a
`newtype`'s pattern forcing) are mutants of `lib/language/haskell/match.sml`
that `report/order`, `report/lazy` and `report/newtype` catch (HM01 to
HM03 of rhc's mutants).

**rhc's Core simplifier** (`tests/runner/hssimplify.sml`, `hs/simplify/*`; the
roadmap's M23, D48, D49). rhc's optimiser on Core runs from `-O1`:
`core-simplify`, `core-specialise` and `core-let-case` from `-O1`,
`core-eta`, `core-strict`, `core-cheap` and `core-simplify-2` from `-O2`
(ir-and-optimization M2, R61), each through `Pass.stage`, with CoreLint
and HsLint's target check after each at level 2 and Core's text read back at
level 3. Each program of `tests/hs/simplify` runs on Core's interpreter at
`-O0` and `-O2` and on the VM at both (`hs/simplify/run/NAME`), printing
`NAME.expected` and ending as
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
`generators.hs`, a comprehension of 24 generators and a derived `Read` of a
record of eight fields, holds `core-strict` to reading a nest of recursive
functions a few times, not twice for each function around it, which no
compile of it at `-O2` would end.
Over the run programs of `tests/hs/lang` (nightly, held while their rows
are `Planned`), the VM prints at `-O2` what it prints at `-O0` and ends
alike (`hs/simplify/lang/NAME`), at `-O2` with every pass that no level runs
too (`--with-passes=all`), and so it does at the two levels over the 188 vendored
programs of the corpus and the ready lazy ports, prepared as
`hs-corpus-run` and `hs-lazy-ports` prepare them
(`tests/runner/hssimplifyfigures.sml`, `hs/simplify/corpus/ID` and
`hs/simplify/lazy/PORT`, nightly), each judged from its two `runevm
--count` runs alone. The same programs measured, the census and perf runs
too, are `hs/simplify-figures/corpus/ID` and `hs/simplify-figures/lazy/PORT`
(the tag `measure`, *Tiers, profiles and what changed*), which judge alike
and leave each program's lines of figures in the run's directory
(`hs-simplify-figures/SET-ID.tsv`; a judge's, apart, in
`hs-simplify-judges/`). `bin/rune-test hs-simplify-figures SET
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
the tag `check` now; `hs/generated/@run` (16 from seed 1, `check`) and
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
side's rhc then runs as `bin/rhc` runs it, cold (`RHC_STORE` empty), as
Haskell 98 by `bin/rune-test`'s `RHC_LANGUAGE` (an rhc from before the
haskell2010 roadmap's M28a reads no such variable, and is 98's by
default), at `RUNE_LINT=2`, from this tree's root, on this tree's
programs. An item is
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

DECISION one of the roadmap's decided exceptions (`D6`, `D8`, `D11`,
`D13a`, `D21`, `D22`, `D26`, `D29`, `D42`, `D43`, `D44`, `D45`, `D46`,
`D47`, `M18` for the two checker defects of the owner's answer 2,
`M31a` for the merge of master that moved rhc's bytecode, `R162` for the
owner's word on real literals Mid did not read, `R163` for the owner's
word on `floatToDigits`' estimate, and `R88` for the owner's word on a
negative zero's parentheses), ITEM-GLOB a glob of *Expectations*
over the items, and PARTS those the line lets move, by commas, or `*`.
Each decision may move only its own parts at all: D11
`stderr` alone, its hint line, never a verdict or a byte; D6 `stdout`
alone, the printed pragmas; D22 and D29 the `fingerprint` alone, their
primitives; D42 `bytes` and `entries`, rhc's code and its library's
snapshot, by its parts (a) to (c) and (e), a `Bool` case of a default
alone made its alternative once; D43 `status`, `stderr` and `bytes`, main's
type before Rule 2; D44 `status`, `stderr` and `bytes`, a cast through a
boxed newtype, whose programs 98's lint refused before; D45 `bytes` and
`entries`, the shared runtime layer's move; D46 `status`, `stderr` and
`bytes`, a record update of a type whose parameter no updated field has,
whose programs Core's check refused before; D47 `status`, `stderr` and
`bytes`, a data type's parameter whose kind a later declaration of its
group or its context fixes, whose programs Core's check refused before;
R162 `status`, `stderr` and `bytes`, a real literal out of `Float`'s range
or of over 64 characters, on which rhc stopped before (the owner,
2026-12-15); R163 `bytes` and `entries`, `floatToDigits`' estimate of the
exponent base's, Numeric's code, and with it a program's that shows a
`Float` or a `Double` and the snapshot's (the owner, 2026-12-15); R88
`bytes` and `entries`, a negative zero parenthesised above precedence 6
by base's test, PreludeText's code, and with it a program's that reaches
`Show Float`'s or `Show Double`'s `showsPrec` and the snapshot's (the
owner, 2026-12-15); a line that asks more is refused, and a decision
not in the list is refused too, since a move no decision names is the
owner's. So the D11 change of M5
runs with a file of one line,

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
--language=haskell2010` in the tiers of 98's, with the stack's sample (*Tiers*), its library's units taken from the
snapshot as 98's are (a compile about 2.5 s of CPU a program, a check 0.5 s). `hs2010/shared/...` runs the programs
of `tests/hs` the table shares, under the same flag, to the same siblings, their checks (`--typecheck-only`) and
accepted programs the level milestone's for one program in `HsLang.sharedOneIn` (4), by the hash of ruling 47's
sample, and their compiles and runs nightly, since the milestone checks every one of them in 98 mode with the same
checker (D41): so a change to rhc is likely to fail the milestone quickly, and the level campaign runs every job of
both (the owner, 2026-12-14). A program's jobs are pending while every row it names is `Planned`, and never for want
of `bin/rhc`, which they name, so that the runner makes it: until 2026-12-25 they were held too where `bin/rhc` was not
there as the list of the tests was made, which skipped 1,674 of them in a tree fresh from git.
Its new programs of `tests/hs2010/lang` are named apart from 98's (`NAME_h2010`, or a 2010 row's id), and
`tests/hs/lang-nightly.txt` lists them, nightly by the lead's word on the budget: the 2010 clause families stood near
D41's 2,259 s in `make check`.

Of the table's 5,255 rows, 4,976 are `Supported`, 262 `Removed` and 17 `Planned`, the declared gaps above. Three rows
that say a program is refused, `dec.note.patbind.npk.h2010`, `exp.parse.letnonassoc.h2010` and
`lay.parseerror.fixity.h2010`, test `reject`, as 2010 has no deviation for the last two (98's R1 and R9 are its text).
The table reads N7 onto `lib.r.datachar.isspace` and `lib.datachar.isspace.def` and N15 onto
`lib.r.dataratio.approx.interval`, which E1 gave no reading. The 262 rows whose delta is `removed-in-2010` are
`Removed`: E1's 254, six that the lead's rulings on G2's audit gave it, 98's `system` and `bracket`, which E1
mapped onto 2010's System.Environment and System.IO as renames though no 2010 module has them, and
`dec.note.funbind.star`, whose `(n + 1) * y = ...` is an n+k pattern, which 2010 refuses, and whose note is not in
2010's text; and two of `floatToDigits` that 2010's 38.1 does not state, `lib.r.numeric.floattodigits.d1.h2010`, 98's
`d1 /= 0` (the lead's word of 2026-12-15, R163), and `lib.r.numeric.floattodigits.zero.h2010`, 98's code's `([],0)` at
0, where 38.1's `n >= 1` and base give `([0],0)`, which 2010's Numeric takes (the owner's word of 2026-12-15, R163). Five rows of buffering that no 2010 program can see (2010 has no `system`, and 41.3.4 gives a file open
for writing one handle) have no test, and are met by reading, as are 48 rows of ruling 49 and three whose `how` says
why. 2010's copies of 13 programs of `tests/hs` that name 98's ids, use n+k patterns or import 98's modules serve 212
rows, and copies of seven that cannot pin N18, with two programs of its own that pin it, serve that reading's ten
rows, the seven then named in `unshared.tsv`; programs of the table serve the flat `pat`, rules (t) to (v) of pattern
guards and the LANGUAGE pragma's cases (`tests/hs/language`'s, copied), N11's three rows as rhc reads the defects,
`dec.gen.sig.identical` (a pattern binding of two signed variables of unequal contexts, which 4.5.5 refuses before
4.5.2) and `mod.preludemods.98` (an import of PreludeIO refused, pinning N23). `mod.exp.trailing` is not shared, its
import after `{ ;` seen, and has a 2010 copy; `unshared.tsv` names four more whose rows' other programs pass, and
`lex.names.infix` and `ty.form.infix.none_use`, whose operator in a type 2010 refuses at the same place with D11's
message (TypeOperators would allow it) where 98 reads the end of the module: their 2010 copies (`NAME_h2010` in
`tests/hs2010/errors`) hold 2010's message.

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
in 98's tiers, with the stack's sample: *Tiers*) are programs of rhc's names of GHC's, in the forms of `tests/hs` (*rhc's tests*): each
compiled to both targets and run at both levels, or refused with its `.expected` text, by `bin/rhc` with the flags
of its `.cargs` (`-XNAME`), in 98 mode, the runner's, over 98's library, a module's header read only where it names
`Haskell2010` (D6). No row of a table names them;
each says in its header what it pins and that GHC 9.4.7 prints the same, or refuses it too. Those of the deriving
names (`derive.*`): DeriveAnyClass's instances and their contexts, DeriveFunctor's `fmap` over each shape of field
and its refusals, DerivingStrategies' several clauses and each strategy, StandaloneDeriving's declarations with
their contexts as written, and each name off; GeneralizedNewtypeDeriving's (`derive.gnd.*`) and DerivingVia's
(`derive.via.*`) instances, a newtype's field's or a written type's methods (D37) with the type's own
superclasses (`derive.*.superclass`), over a newtype
its unit would box, made transparent, and their refusals; a class of several parameters given its types before
the data type in a clause (`derive.*.mptc`, GHC's tcrun031 among them, and `derive.kinded.mptc` with the class's
parameters bound at their kinds, KindSignatures), its refusals and the clause without MultiParamTypeClasses
(`derive.mptc.*`); and DefaultSignatures' (`defaultsignatures.*`) defaults at their own
contexts, an instance that takes one and DeriveAnyClass's, and their refusals. EmptyDataDeriving's
(`derive.empty.*`) derive for a data type of no constructor, which EmptyDataDecls reads, and
refuse it without the name. Those of the record names (`recordwildcards.*`, `duplicaterecordfields.*`,
`disambiguaterecordfields.*`, `nofieldselectors.*`, `fieldselectors.*`): `..` in each place a pattern or a
construction stands, over records of other modules by what is in scope, and its refusals; fields of one name in
several types, through exports and re-exports, an update told by its fields, and the ambiguities; a field named by
its constructor's type; a field without its selector, beside a value of its name, and NoFieldSelectors' probe, the
Report's selector (`fieldselectors.on`) against GHC's refusal (`nofieldselectors.selector`); and from the extension
corpus GHC's rn065 and T24381. Those of the names of strictness (`bangpatterns.*`, `strict.*`, `strictdata.*`):
bangs in each place a pattern stands, strict bindings of `let` and `where`, and the operator `!` beside them, also
in Sestoft's trees (`bangpatterns.tree`, `--match=sestoft`); Strict's bangs and StrictData's strict fields, each
undone by `~`; their refusals, a strict binding of the top level or an instance, a bang in an expression, and a
field's `~` without StrictData, with a space after it, and on a newtype's field; and from the extension corpus GHC's
read042. Those of the names of patterns (`viewpatterns.*`, `orpatterns.*`): views in each place a pattern stands,
naming the arguments and the variables to their left, nested, of sections and of a class's method, and or-patterns
of constructors and literals, nested and on lines of their own, matching anything first and with no backtracking
past a guard, both also in Sestoft's trees (`*.tree`, `--match=sestoft`), the or-patterns' judged from GHC 9.12's
guide; their refusals, each name off, a view naming a variable to its right or of its own group, and an or-pattern
that binds; and from the extension corpus GHC's T3342. Those of the type-level names: TypeOperators'
(`typeoperators*`) operators of a constructor's symbol, a variable's and in backquotes, at the fixities declared,
across modules, in heads, contexts and instances of a class operator, and their refusals, `type` in an import or
export list among them (C4); StandaloneKindSignatures' (`standalonekindsignatures*`) kinds of an unused parameter
and of a synonym, and their refusals, several types in one signature and a class's; and LiberalTypeSynonyms'
(`liberaltypesynonyms*`) synonyms given fewer arguments as another's argument, and their refusals, a `forall`
heading a synonym without RankNTypes.
The lexer's and layout's names (`binaryliterals.*`, `hexfloatliterals.*`, `numericunderscores.*`,
`negativeliterals.*`, `lexicalnegation.*`, `multilinestrings.*`, `unicodesyntax.*`, `numdecimals.*` and
`nondecreasingindentation.*`) each have D36's probe both ways, the Report's reading of a valid program off and the
name's on (`*.off`, `*.on`), and GHC's own tests of the name where it has them (`*.ghc`: BinaryLiterals1,
HexFloatLiterals, NumericUnderscores0, LexNegLit; `multilinestrings` GHC 9.14.1's MultilineStrings, judged from its
source, as 9.4.7 has no MultilineStrings); the extension corpus's Unicode.hs of haskell-src-exts, accepted
(`unicodesyntax.hse`), and its UnicodeSyntax.hs, accepted with ExplicitForAll and refused at its `∀` without
(`unicodesyntax.hsesyntax`, `unicodesyntax.hse`); `∀` as `forall` (`unicodesyntax.forall`); a negative literal of
zero (`negativeliterals.zero`), NumDecimals' typing and its bounds, and the lexer's refusals: `∀` without
ExplicitForAll and `⊸`, an unterminated multiline string and a tab inside one.
NoImplicitPrelude's (`noimplicitprelude*`): a module that imports no Prelude,
its own names of the Prelude's, and the syntax the Report gives by the Prelude's classes still the Prelude's; X1's
probe refused, each name not in scope with the hint of ImplicitPrelude; and the same names ambiguous without it.
Those of the expression names: EmptyCase's (`emptycase.*`) absurd of a type of no
constructors, its scrutinee forced and its match failing, and its refusals, `\cases` among them; MultiWayIf's
(`multiwayif.*`) layout and guards, GHC's ParserMultiWayIf, T10807 and DsMultiWayIf, braces without semicolons, and a
pattern guard refused in 98 mode without PatternGuards; QualifiedDo's (`qualifieddo.*`) blocks of a logger of no Monad
instance and of a module of no `fail`, GHC's qdorun004, `fail` named for a constructor's pattern, `M.do` as a block
argument, and its probe (`qualifieddo.probe.off` against `qualifieddo.probe.on`).
Those of ExistentialQuantification (`existentialquantification.*`): constructors
that hide types, taken apart by `case`, clauses, a lambda, `do`, a comprehension, a pattern guard and `K {}`, a
hidden variable that shadows a parameter, one no field has, and contexts of several classes, and under a bang
pattern and as a view's result, a view naming a variable of a hidden type (`existentialquantification.patterns`);
refused, an escape from each of a clause, a lambda, `do` and a comprehension, a want of a hidden type its context
does not give, a pattern binding, a lazy pattern and one over a view (`lazyview`), an or-pattern's alternative
(`orpattern`), deriving, a newtype, a context on a parameter (T4b), a hidden type of a kind other than `*`, a
record and the name off.
RankNTypes' (`rankntypes*`): a function's argument of a polytype used at several types, with and without a
context, a lambda and a variable of the top level as such arguments, and a constructor's field of a polytype
(`rankntypes`, E12's rank2.hs's programs); a `forall` in a function's result, instantiated where the function is
applied and skolemised before its clauses' later patterns (`rankntypes.result`); polytypes through type synonyms
(`rankntypes.synonym`) and records' polymorphic fields, their construction, selection, update, patterns and pattern
bindings, and a newtype's (`rankntypes.field`), existential constructors with polymorphic fields, one hiding a
type that only its field's `forall` names first (`rankntypes.existential`), each at GHC 9.4.7's output; rank 3, a
lazy slot of a type with a `forall` in it (`rankntypes.rank3`, `rankntypes.lazyslot`: a rank-3 argument shared and
never forced, a rank-3 field, a rank-2 method defined and left out), and a function whose result is a polymorphic
value that is no function (`rankntypes.polyresult`), which Mid, impredicative, takes since the mid-proposals
roadmap's M1; the refusals: the name off and ExplicitForAll
alone (D11's hint), a list of polytypes, `id` at a polytype, a polytype's variable escaping, an argument not
polymorphic enough, a context the polytype does not give, and a lambda's variable at two types with no annotation; and
the tests of GHC's testsuite E12 chose for T5 (`rankntypes.T*`, `rankntypes.tc*`): 28 of its 31 should_compile
accepted (DeepSubsumption08 and T14488 want names 2010's library lacks, T2595 an existential record, which GHC 9.4.7
refuses too), and its 17 should_fail refused, T18455's `SPECIALISE instance` pragma by its nested `forall`. Of the 28,
27 have a twin among the programs that run (`tests/hs/ext/lang`, of the same name), the test with a `main` that uses
each of its values, and an instance where a class has none, so that every value is compiled and run (the mid-proposals
roadmap's M1); `tc146` has none, refused at every level by a kind error of the desugarer's.

## rhc's Core

rhc's Core (the haskell98 roadmap's M8,
[plans/language/haskell98.md](plans/language/haskell98.md)) has its
tests under `tests/hs/core`, in `tests/ir`'s form, run by the family
`hs/core/*` (`tests/runner/hscore.sml`; tier `test-rhc`, of the tag
`check`; `make test-rhc`), beside the families of `tests/hs` (*rhc's tests*,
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
puts three ways of a run in the tag `check` and the rest nightly), and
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
tier `test-rhc`, of the tag `check`). `hs/units/store` compiles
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
`-X`, NoTraditionalRecordSyntax, NoDatatypeContexts and NoImplicitPrelude
by pragma, and TraditionalRecordSyntax and ImplicitPrelude off and on again
by `-X`; M22's extensions of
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
order (`stv-defaultsig`), and a default signature's own `forall`'s over
its default, named otherwise than its method's (`stv-defaultsig-forall`,
M24b); type arguments in a signature's order, and from another module through the
store, refused for a value of a module of 98, one without a signature,
one whose type has no variable and without the name; a method that does
not mention its class's variable, refused without AllowAmbiguousTypes;
and an instance's signatures, one more general than the method's type
refused, and without the name. M24b adds D11's hint at each name's
refusal, in a module of 98 (`hint98-forall`, `hint98-patsig`) and of 2010
(`hint2010-forall`, `hint2010-patbind`, `hint2010-tyapp`,
`ambiguous-sig-off`, and the `-off` cases above).
M25's are X1's `forall.hs` under ExistentialQuantification, refused as
under ExplicitForAll, which it implies (`exist-forall`); the name by a
pragma in a module of 2010 (`exist-on`) and unread in one of 98
(`exist-98`); existential constructors used from another module
through the store (`exist-units`); type arguments to them, the hidden
types in the `forall`'s order, as GHC 9.4.7's (`exist-tyapp`); and
`hint2010-exist`'s hint now says how to turn the name on.
`hs/language/edits/PROGRAM` is E13's edit test:
twelve programs edited step by step, a pragma added, dropped or changed, an
edition by pragma, an ordinary edit, a file CPP includes edited (an import
it makes among it), the command line changed, each step
compiled against a store kept from step to step and with `--no-store`, at
level 2: the same bytecode, or the same refusal; the program's units the
warm compile makes are those the step names, the edited module's and no
importer whose reads give what they gave; and the library's units are
taken from the snapshot at every step. Two spellings of one set share a
unit, and a feature turned on against a store made with it off is refused
as without the store. A kind written with Data.Kind's `Type` in place of
`*` gives the step before's bytecode, interface and Core (`p12`, M19g).
`hs/language/names` gives each of GHC 9.14.1's 148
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
printers keep the header's pragmas (D6). `hs/language/environment` runs
`bin/rhc` with `RHC_LANGUAGE` unset, empty, `haskell98`, `haskell2010` and
`haskell2011` (D3, the roadmap's M28a): each value gives its edition
(`--dump-language`) and its library (`--library-modules`), `--language`
wins over it either way, an empty one is an unset one, another value is
refused with status 1, and `bin/rune-test` itself sets it to `haskell98`,
as each wrapper of the runner's entries does by the Makefile's `RHC_PIN`.

## The foreign function interface

rhc's foreign imports (the haskell2010 roadmap's M15; [rhc.md](rhc.md),
*Foreign imports*) have the family `hs/ffi/*` (`tests/runner/hsffi.sml`,
tier `check`, where `rhc` and `ffi-runtime` are; pending, as the 2010
suites' programs are, until `bin/rhc` checks a 2010 Main). Each program is compiled
with `--language=haskell2010` over a farm of `share/rhc` with
`tests/hs/ffi/share` laid over it: the programs import the library's
Foreign.* (M16), and the tests' one module of their own, `FfiProbe`,
gives the number of the foreign layer's live identities, which no module
of the library gives, so that a program sees `alloca`'s blocks and
wrappers released (E10's prototype's sliver of Foreign.*, `FfiSliver`,
is gone). `hs/ffi/programs/NAME` compiles each program of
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
`Float` and `Char`; a symbol of a library `--foreign-library` names
(zlib's `crc32`, `Libraries`); `Int64` and `Word64` passed whole, and the
63-bit `Int` and `Word` through memory by the lead's ruling, with a
callback's 64-bit and pointer arguments and results (`Wide`); `Gaps`'
pointers as addresses, their order, difference and alignment, and one
read from memory (`environ`); a peek a gigabyte past `getenv`'s
string, a segmentation fault, status 139 (`FarPeek`); chapter 8's
examples, `strlen` with its `CSize` and `sin` over `CDouble`, imported as
the chapter writes them (`Report8`); `Foreign.C.Error`'s guards over
errno set through glibc's `__errno_location`, `EINTR` and `EAGAIN` among
them, so that their retries are taken (`Errno`); `Foreign.Marshal`'s
modules over C, an array of `withArrayLen` sorted by `qsort`, `frexp`'s
exponent through `with` under `unsafeLocalState`, `memcpy` and `memmove`
under `copyArray` and `moveArray`, and the identities `alloca` takes all
released (`ForeignMarshal`); and M16d's
`Foreign.ForeignPtr` and `Foreign.StablePtr`: finalizers, C's `puts` and
`fputs` at their addresses and a wrapper's, at `finalizeForeignPtr` and
at the end of the program after `main` returns (`Finalizers`), at
`exitWith` (`FinalizersExit`) and after an exception no handler takes
(`FinalizersRaise`), each after what the program wrote; and a `StablePtr`
through C as an argument and a result, as `bsearch`'s key to a wrapper's
comparator, and through memory (`Stable`); and `Foreign.C.String`'s
`lengthArray0` under `peekCString` and a loop of the program's own,
strict in its counter, whose `-O2` returns an evaluated value under IO's
cast (`StrictIO`). A program's `requires`, if
it has one, names the capabilities it runs only where the host has, as
`Test.requires` does: `Errno`'s is `linux`, since `__errno_location` is
the name of Linux's C libraries alone (`doctor` probes it, `uname -s`).
`hs/ffi/ending/NAME` holds each program of `tests/hs/ffi/ending` to the
criterion of the end's run (rhc.md, *Pointers and memory*), its file
`ending` saying whether its modules include `Foreign.ForeignPtr`: its
Core by units and `--whole` names `rtMain` exactly then, its bytecode by
units with `--no-store`, into a store and from that store, the link
taken, is the same bytes, and it runs to its `expected`, from the store
and `--whole` (`Used`, `Imported`, which names nothing of the module,
and `Without`).
`hs/ffi/refused/NAME` compiles each program of
`tests/hs/ffi/refused` a unit at a time and `--whole`: both print its
`expected`, a refusal (8.4.2's types and visibility across units, 8.5.1's
entities and shapes, 8.4.3's uniqueness, `stdcall`, `foreign export`, an
unknown convention, and 98's parse error). `hs/ffi/cost` holds a pure
import's call at `-O2`, over Haskell's own `abs`, to E10's marginal
figures under `bin/runevm --count`: 146.6 instructions, 344 bytes and 19
objects a call. `hs/ffi/profiles/*` holds `--ffi-profile` (M16b;
[rhc.md](rhc.md), *C types and profiles*): `profiles/sizes/P` runs
`tests/hs/ffi/profiles/Sizes` on Core's interpreter under each profile P,
each C type's size, alignment, signedness and bounds and `Storable`'s
that differ between targets, `StablePtr`'s among them, held to `ffi/targets`'s facts of P's layout
and to the layout's `LAYOUT.expected`, `native`'s layout found by the
runner from the host's facts and `ffi/targets` (where none is, rhc must
refuse by name: a path no host of the runner's takes, since every one is a
layout's, so that it is untested); `profiles/snapshot` compiles `Plain`, of no Foreign.*,
with no store under no profile named, `native`, `linux32` and `ppc64`,
every unit of the library taken from the snapshot and the bytes the same
each time, and `--ffi-profile=sparc` refused; `profiles/store` compiles
`Sizes` into one store under `native`, `linux32` and `windows64` in turn,
twice, each compile's bytes its profile's with no store, every unit taken
the second time round, and two layouts' bytes different. Chapter 8's rows have programs of their own in
`tests/hs2010` (`ffi.*`), over the Prelude's types, `Foreign.Ptr`'s and
`Data.Int`'s and `Data.Word`'s, `Int64` and `Word64` among them
(`ffi.type.basic_intn`), and 10.5's
`foreign` productions a tour (`accept/syn10.fdecl.1_tour`) and two pins of
the optional conventions rhc refuses (`errors/syn10.callconv.2_refused`,
`.3_refused`); the rows of `foreign export` and HsFFI.h stay `Planned` by
D28, which their `how` says. M16a's library rows, `Foreign.Ptr`'s,
`Foreign.Storable`'s and `Foreign.Marshal.Alloc`'s, have three programs
of `tests/hs2010/lang` (`lib.foreignptr.plusptr_addresses`,
`lib.foreignstorable.peek_instances`,
`lib.foreignmarshalalloc.malloc_blocks`) and one of `accept` for their
exports (`lib.foreignptr.export.ptr_imported`); M16b's, `Foreign.C.Types`'s
301 and its types' 23 `Storable` and 19 `Bits` rows, have two
(`lib.foreignctypes.inst.integralcint_every` and
`lib.foreignctypes.inst.realfloatcdouble_numeric`), whose lines hold under
every profile, and the 23 rows of its newtypes' declarations, met by
reading N27 (exported with their constructors, as 8.4.2 says), a pin,
`lib.foreignctypes.data.cint_constructor`, foreign imports of another
module at their constructors. `Foreign.C.String`'s 58 rows have one,
`lib.foreigncstring.newcstring_latin1`, its strings read back by C's
`strlen`, `strchr` and `wcslen`, whose lines hold under every profile, three
of them not GHC 9.4.7's, whose base has left 2010's Latin-1 for the
locale's encoding (docs/rhc.md, *C strings and errno*); and
`Foreign.C.Error`'s 149 one, `lib.foreigncerror.geterrno_guards`, which
runs wherever the suite does, the Windows builds' too, and has no pointer
to errno of its own: errno as C's own `fopen` of no file (`ENOENT`) and
`strtol` of a number too large (`ERANGE`) leave it, and as `resetErrno`
leaves it before calls that set none, the guards over `fopen`'s failure,
their paths and successes, and their retries, which `ENOENT` does not
take, so that its lines are any system's, and GHC's. The retries taken,
over `EINTR` and `EAGAIN`, which no portable call of C gives, are
`hs/ffi/programs/Errno`'s, on Linux. M16c1's, those of `Foreign.Marshal`
and its `Array`, `Error` and `Utils`, have four
(`lib.foreignmarshalarray.peekarray_lists`,
`lib.foreignmarshalerror.throwifneg_results`,
`lib.foreignmarshalutils.with_values`,
`lib.foreignmarshal.unsafelocalstate_pure`) and one of `accept`
(`lib.foreignmarshalarray.export.mallocarray_imported`). M16d's,
`Foreign.ForeignPtr`'s and `Foreign.StablePtr`'s, with `Storable
(StablePtr a)` and 8.4.2's `StablePtr a` (`ffi.type.basic`), have two
(`lib.foreignforeignptr.finalizeforeignptr_order`, a finalizer left to the
end of the program among them, and
`lib.foreignstableptr.newstableptr_roundtrip`), whose output is GHC
9.4.7's, and one of `accept`
(`lib.foreignforeignptr.export.foreignptr_imported`). M16e's, `Foreign`'s
(24) and 8.6's `ffi.marshal.modules`, have `lib.foreign.reexport_every`, a
name of each of its eight modules used through `Foreign` alone, Foreign.C's
`CInt` and base's `unsafePerformIO` defined in the program and used
unqualified, so that neither is `Foreign`'s, and `strlen` over
`Foreign.C` beside it, whose output is GHC 9.4.7's (with
`unsafeLocalState` imported from base's `Foreign.Marshal.Unsafe`); and
5's `mod.libraries.required` has `accept/mod.libraries.required`, an
import of each of Part II's 30 modules.

## rprolog's tests

rprolog, the ISO Prolog compiler and interactive top-level with SWI-Prolog
extensions ([rprolog.md](rprolog.md); [plans/language/prolog.md](plans/language/prolog.md);
[plans/language/prolog-repl.md](plans/language/prolog-repl.md)),
has its suites under `tests/pl`, its Rune-only solver-library suites under
`tests/lib/{rational,bdd,simplex,fd}`, and its shared terminal-library suites
under `tests/lib/terminal/`, run by `make test-rprolog` (of the tag `check` but the host suites),
`make test-lib`, and `make test-lib-hosts`:

* **Standalone Rune-only solver libraries (`make test-lib`):**
  `tests/lib/rational/`, `tests/lib/bdd/`, `tests/lib/simplex/`, and
  `tests/lib/fd/` each pair a `lib/test/unit` suite with `lib/test/property`
  QuickCheck algebraic laws (field axioms, truth-table equivalence, LP duality,
  brute-force FD propagation soundness and trail reversibility). Per D17,
  these suites run on Rune alone and `tests/runner/libhosts.sml` is untouched.
* **Shared terminal library additions (`tests/lib/terminal/{readkey,session}.sml`):**
  Host-portable `lib/terminal` unit suites (run in both `make test-lib` and
  `make test-lib-hosts` as `terminal.readkey` and `terminal.session`) testing
  `LineEdit.readKey` (single keys, escape sequences, timeout flush, shared
  `ahead` typeahead across `readLine` and `readKey`, `keepRaw`, and basic-mode
  fallback) and `TerminalSessionFn` (`PROMPT_SP` `freshLine`, quiet
  `hold`/`release`, `shellLike` exception safety, terminal width fallback,
  OSC 133 marks, and `wrapStdIn`).
* **Compiler and runtime unit suites (`tests/pl/unit/`):** `syntax.sml`
  (UTF-8/WD TS 13211-4 lexing, dynamic operators, Pratt parsing, and
  parse-print-parse round-trips), `modules_expand.sml` (ISO 13211-2 and Quintus
  resolution, TS 13211-3 DCGs, CHR $\omega_r$, tabling expansion), `wam.sml`
  (`WamText` round-trips, `WamLint` fault checks, `WamInterp`),
  `wam_session.sml` (live `WamInterp` incremental procedure reload and
  atom/functor remapping, lazy `runInteractive` solution cursor, interrupt
  polling and abort unwinding, Byrd 6-port debugger hook with trail-rewinding
  retry, and REPL runtime built-ins), `compile.sml` (indexing, cut scoping,
  shift-freedom/determinism analysis, `WamToMid`), `runtime.sml` (Clause 8/9
  built-ins, LUV dynamic DB, attributed variables, solvers, tabling), and
  `driver.sml` (CLI modes, `RprologStore`, snapshot, `--verify-store`,
  `--whole` byte-identity, `--prune-store`).
* **Interactive REPL and debugger suites (`tests/pl/repl/`):**
  `repl_emulator.sml` runs headless `Emulator` tests covering the `PlLexer`
  multi-line full-stop scanner, token-level Prolog syntax highlighting,
  context-aware Tab completion and faint inline hints, and `LineEdit` /
  `readKey` editing and typeahead; `repl_transcript.sml` runs `--basic`
  scripted transcripts (single-key answer actions, `$Var` reuse, cyclic /
  attributed-variable / WFS answer rendering, `consult`/`[user]`/`make`/
  `listing`/`use_module`/`module`/`protocol`, Byrd 6-port debugger commands,
  `break`/`abort`, `time`/`statistics`/`format`/`help`/`apropos`, `:commands`,
  and `--strict-iso` gating) alongside live `swipl 9.0.4` differential checks,
  which are `pl/repl/transcript_differential`, of the host suite `swipl`
  (*Hosts*), the rest `pl/repl/transcript`;
  `repl_pty.sml` (gated on the `pty` capability) exercises real PTY raw-mode
  editing, single-key prompts, and `Ctrl-C` (`SIGINT`) interrupting a running
  query into the interrupt action menu and returning cleanly to `?- `.
* **Support-layer ABI verifier (`tests/pl/abi/support_abi.sml`):** Constructs
  every `PlTerm.term` constructor in SML, passes values across `Link.unitCode`
  into compiled Prolog Mid code, and verifies exact bit-for-bit round-tripping
  on both `bin/runevm` and `bin/runevm-stack`.
* **Strict ISO 13211-1..4 conformance (`tests/pl/iso/`):** Covers Clauses 6–9
  with TC1/TC2/TC3 (`clause6_syntax_unicode.pl`, `clause7_control_luv.pl`,
  `clause8_terms_db_allsol.pl`, `clause8_io.pl`, `clause9_arith.pl`), ISO
  13211-2:2000 modules (`part2_modules.pl`), ISO TS 13211-3:2025 DCGs
  (`part3_dcg.pl`), negative rejection cases (`reject/`), native executables
  (`rprolog --native`, `bench_native.pl`), and differential runs (`diff_core.pl`,
  `diff_swi.pl`) comparing `WamInterp`, compiled `runevm` Tier 2,
  `runevm-stack`, `swipl 9.0.4`, and `gprolog 1.4.5`. Since it needs
  `swipl` and `gprolog`, `pl/iso/conformance` is a host suite (tags `nightly`,
  `host:swipl`, `host:gprolog`): it runs each night and at a campaign's close,
  not in `make check`.
* **SWI-Prolog parity extensions (`tests/pl/ext/`):** Suites for Quintus
  modules and SWI-7 strings/dicts/rationals (`ext_quintus_swi7.sml`),
  delimited continuations and attributed variables (`ext_delimited_attvar.sml`),
  CHR $\omega_r$ (`ext_chr.sml`), CLP(B/Q/R/FD) (`ext_clp.sml`), and SLG
  tabling (`ext_tabling.sml`: variant, answer subsumption, Well-Founded
  Semantics, incremental IDG), differentially verified against `swipl 9.0.4`:
  host suites as `pl/iso/conformance` is (`nightly`, `host:swipl`).
* **Conformance table, readings, and deviations:** `tests/pl/conformance.tsv`
  tracks all 382 normative ISO 13211-1..4 and extension rows;
  `tests/pl/deviations.tsv` records any literal-standard departure (empty under
  strict ISO); `tests/pl/readings.md` records readings `R1`–`R12` where TC
  refinements or live oracles diverge.
* **Benchmarks and external conformance (`tests/pl/experiments/`, `bin/rune-external plconf`):**
  `tests/pl/experiments/` holds reproducible scripts for experiments `E1`–`E4`
  (`run_experiments.sh`) and `E5`–`E7` (`run_e5_e7.sh`). `bin/rune-external plconf`
  runs external ISO Prolog, DCG, Aquarius, and SWI extension conformance corpora.

## rscheme's tests

rscheme, the multi-standard Scheme compiler and interactive REPL/debugger
([rscheme.md](rscheme.md); [plans/language/scheme.md](plans/language/scheme.md)),
has its suites under `tests/scm` (`tests/runner/scmchecks.sml`) and its reusable
library upgrades under `tests/lib/{unicode,rational}`, run by `make test-rscheme`
(the tag `check`, and nightly its heaviest and its host suites, below), `make test-lib`, and `make test-lib-hosts`:

* **Host-portable `lib/unicode` `CaseFold` (`make test-lib`, `make test-lib-hosts`):**
  `tests/lib/unicode/case_fold.sml` verifies `CaseFolding.txt` (`C+S+F`),
  `SpecialCasing.txt` (unconditional mappings and Greek `Final_Sigma`), and
  UTF-8/scalar validation across both Rune (`make test-lib`) and all six SML
  host compilers (`unicode.case-fold` in `make test-lib-hosts`).
* **Rune-only `lib/rational` `rationalizeExact` (`make test-lib`):**
  `tests/lib/rational/rational.sml` and `props.sml` verify exact Stern–Brocot
  bounds, containment in `[x - eps, x + eps]`, minimal denominator optimality,
  and equivalence with `Rational.rationalize` via `lib/test/property`.
* **Compiler, runtime, and store unit suites (`tests/scm/unit/`):**
  `syntax.sml` (UTF-8 lexing/reading across all five standards, datum labels,
  Clinger float accuracy, cycle-aware parse-print-parse round-trips),
  `core.sml` (`ScmCoreText` round-trips, `ScmCoreLint` fault injection,
  `ScmLetrec`, CPS `ScmInterp` TCO/`call/cc`/`dynamic-wind`/`values`/
  `raise-continuable`), `expand.sml` (Flatt sets-of-scopes hygiene,
  `syntax-rules`, full R6RS `syntax-case`, explicit vs. implicit phasing),
  `runtime.sml` (numeric tower, branch cuts, Adams–Dybvig cycle-safe `equal?`,
  GC-safe `obj_id`, ports/transcoders, bytevectors, records, conditions),
  `lower.sml` (`ScmOpt` and `ScmToMid` equivalence across `ScmInterp`,
  `runevm`, `runevm-stack`, and native code), `driver.sml` (CLI options and batch
  modes), `eval_layer.sml` (on-demand `bin/rscheme.eval.layer` linking and
  cross-boundary `call/cc`), `library_r7rs.sml` and `library_r6rs.sml`
  (R7RS `define-library` and R6RS `(library ...)` / phase resolution), and
  `store.sml` (`ScmStore`, `--verify-store`, cache mutation, and `--whole` vs.
  `bin/rscheme.layer` byte-identity). `store`, five cases of 50 to 270 s of
  CPU, runs in the tier `nightly`, a part for each (`scm/unit/store/CASE`,
  each compiling `store.sml` again, a second); so do `driver`, two of whose
  cases, the
  libraries' autoload and the challenger's regressions, take 200 and 140 s,
  `eval_layer`, whose static eval's reachability takes 30, and
  `library_r6rs`, whose phased imports take 120, and the tag `check` holds
  their other cases (`scm/unit/driver@short`, `eval_layer@short`,
  `library_r6rs@short`).
* **Support-layer ABI verifier (`tests/scm/abi/support_abi.sml`):** Constructs
  `ScmVal.scm_val` values in SML and round-trips them across `Link.unitCode`
  into compiled Scheme `Mid` code on both `bin/runevm` and `bin/runevm-stack`.
* **Interactive REPL and debugger suites (`tests/scm/repl/`):**
  `repl_emulator.sml` runs headless `Emulator` tests over `LineEdit`, `ReplScan`,
  `ReplHighlight`, `ReplComplete`, `ReplPrint`, `ReplCommands`, and `ReplDebug`;
  `repl_transcript.sml` runs `--basic` transcripts across all five standards,
  `,commands`, debugger sub-REPL stepping/inspection, `$1`/`$2` history, and
  cross-prompt `call/cc`; `repl_pty.sml` (gated on `pty`) exercises real raw-mode
  editing, `Ctrl-C` interrupts, and the debug menu on a PTY.
* **Standards conformance, multi-engine equivalence, and differential oracles:**
  `tests/scm/{ieee,r4rs,r5rs,r7rs,r6rs,srfi}/` include hand-written suites,
  Jaffer's `r4rstest.scm` and `r5rstest.scm`, Chibi's `r7rs_tests.scm`, the
  PLT/Larceny R6RS suite, and SRFI suites, enforcing output agreement across
  `ScmInterp`, `runevm` (Tiers 0/1/2, `--jit=all`, `--jit-stress`,
  `--deopt-stress`), `runevm-stack`, native code, `-O0` vs. `-O2`, and `--whole`
  vs. `bin/rscheme.layer`, plus live differential checks against `chezscheme`,
  `plt-r5rs`, `plt-r6rs`, `guile`, and optional `chibi-scheme` (`Test.requires`).
  Those checks are host suites, tagged `nightly` and `host:NAME` for each Scheme
  they need, which run each night and at a campaign's close, not in `make
  check`: `scm/{r5rs,r7rs,r6rs,srfi}/differential*`, `scm/r6rs/rejections`,
  `scm/oracles/smoke/*`, the comparisons of `scm/unit/expand`,
  `scm/unit/library_r6rs` and `scm/r6rs/num_bv_uni`
  (`scm/unit/expand_differential`, ...; their other cases keep the names),
  and the differential test of the suites of
  `tests/scm/r6rs/{core,io,data}` (`scm/r6rs/core_differential`, ...), whose
  other tests are `scm/r6rs/core`, of the tag `check` (the level campaign),
  and `scm/r6rs/io` and `scm/r6rs/data`, nightly, with their `@short` of the
  tag `check` (below).
  The four largest, the PLT/Larceny R6RS suite, Chibi's `r7rs_tests.scm` and
  the two SRFI suites, hold the engines to that agreement in the tier
  `nightly` (`scm/r6rs/plt_larceny_r6rs`, `scm/r7rs/r7rs_tests`,
  `scm/srfi/r7rs`, `scm/srfi/r6rs`: five compiles of the suite and
  up to ten runs, 350 to 910 s of CPU each); the tag `check` holds each
  one's interpreter alone (`NAME@interp`), the suite's own checks. So are the nine
  suites of IEEE, R4RS and R5RS whose compiles and engines took a minute or
  more, 60 to 155 s (`tests/runner/scmchecks.sml`, `legacyHeavy`); the others
  took 43 to 60 s. `scm/r7rs/libs`, six cases of 30 to 100 s, is nightly too,
  and the tag `check` holds its exports and isolation (`scm/r7rs/libs@short`); so
  are `scm/r6rs/num_bv_uni`, whose `@short` runs its exports, Unicode and
  fixnums, without the edge cases of bytevectors and flonums and the
  comparison with Chez Scheme and PLT, `scm/r6rs/io`, whose `@short` runs its
  ports, without the completeness of its exports (100 of its 130 s), and
  `scm/r6rs/data` (180 s), whose `@short` runs its call/cc and hashtables,
  without the same,
  `scm/r7rs/rejections` (150 s), whose `@short` leaves out the ten exit
  statuses, and `scm/srfi/gating` (270 s, 76 runs of rscheme), whose `@short`
  takes the leaks and each SRFI by itself for SRFIs 1 and 13 alone.
* **Conformance table, readings, and external runner (`tests/scm/`, `bin/rune-external scmconf`):**
  `scm/conformance-audit` validates `tests/scm/conformance.tsv`,
  `tests/scm/deviations.tsv`, and `tests/scm/readings.md` (`R1`–`R10`+);
  `tests/scm/experiments/` holds reproducible scripts for `E1`–`E4` and
  `E5`–`E7`; `bin/rune-external scmconf` runs external Scheme conformance and
  benchmark suites (`r4rs`, `r5rs`, `r6rs`, `r7rs`, `srfi`, `bench`, `all`).

## rlisp's tests

rlisp, the ANSI Common Lisp compiler and interactive REPL/debugger
([rlisp.md](rlisp.md); [plans/language/lisp.md](plans/language/lisp.md)),
has its suites under `tests/cl` (`tests/runner/clchecks.sml`) and shares reusable
library upgrades under `tests/lib/{unicode,rational}`, run by `make test-rlisp`
(the tag `check`, with exhaustive engine/JIT stress and differential host oracle
runs in `nightly`) and `make test-lib`:

* **Compiler, runtime, subtypep, and store unit suites (`tests/cl/unit/`):**
  `pkg_tests.sml` (packages, nicknames, package-local nicknames, shadowing,
  export/use conflicts), `syntax_tests.sml` (readtables, dispatch macros, `#n=`/
  `#n#` circular reader, numeric syntax, round-trip printer), `core_tests.sml`
  (`ClCoreText`, `ClCoreLint`, `ClFasl`, direct-style `ClInterp` TCO/closures/
  `tagbody`/`go`/`block`/`return-from`/`unwind-protect`), `expand_tests.sml`
  (`defmacro`, compiler macros, symbol macros, destructuring lambda lists),
  `runtime_tests.sml` (numeric tower, vectors/arrays, hashtables, pathnames,
  streams, conditions/restarts), `subtypep_tests.sml` (`subtypep` / `typep`
  subtyping lattice and `upgraded-array-element-type`), `lower_tests.sml`
  (`ClToMid` direct lowering across `ClInterp`, `runevm`, `runevm-stack`, and
  native code, with `@short` in `check`), `eval_layer_tests.sml` (on-demand
  `bin/rlisp.eval.layer` linking for runtime `eval`/`compile`/`load`), and
  `store_tests.sml` (`ClStore`, `.rlf` FASLs, `--verify-store`, `--whole` vs.
  4-layer cache equivalence, with `@short` in `check`).
* **Support-layer ABI verifier (`tests/cl/abi/support_abi.sml`):** Constructs
  `ClVal.cl_val` values in SML and round-trips them across `Link.unitCode`
  into compiled Common Lisp `Mid` code on both `bin/runevm` and
  `bin/runevm-stack`.
* **Interactive REPL and debugger suites (`tests/cl/repl/`):**
  `repl_emulator.sml` drives headless `Emulator` over `LineEdit`, `ReplScan`,
  `ReplHighlight`, `ReplComplete`, `ReplPrint`, `ReplCommands`, and `ReplDebug`;
  `repl_transcript.sml` (with `@short` in `nightlyOnly`) tests `--basic` transcripts,
  `,commands`, `*`/`**`/`***`/`/`/`+` history variables, restart-driven
  condition debugger sub-REPLs (`,r`, `,bt`, `,eval`), and `*package*` prompts
  (`CL-USER> `, `[1] Debug> `);
  `repl_pty.sml` (gated on `pty`) exercises raw-mode PTY editing, `Ctrl-C`
  interrupts, and debugger prompts.
* **ANSI, CLOS, AMOP, opt-in extensions, and differential oracles:**
  `tests/cl/{ansi,clos,mop,ext}/` run `@interp` smoke checks in `check`, and in
  `nightly` enforce output agreement across `ClInterp`, `runevm` (Tiers 0/2,
  `--jit=all`, `--jit-stress`, `--deopt-stress`), `-O0` vs. `-O2`, `runevm-stack`,
  native code (`rlisp --native`), and `--whole` vs. the 4-layer store, plus live
  differential checks (`cl/oracles/*`, `nightly` + `host:{sbcl,clisp,ecl}`)
  against `sbcl`, GNU `clisp -ansi`, and optional `ecl`.
* **Conformance table, readings, and external runner (`tests/cl/`, `bin/rune-external clconf`):**
  `cl/conformance-audit` validates `tests/cl/conformance.tsv`,
  `tests/cl/deviations.tsv`, and `tests/cl/readings.md` (26 ANSI CL chapters,
  978 `COMMON-LISP` symbols, AMOP, and 5 opt-in extensions);
  `bin/rune-external clconf` runs external Common Lisp conformance and
  benchmark suites (`--conformance`, `--oracles`, `--bench`, `--all`,
  including Paul Dietz's `ansi-test` under `corpus/ansi-test` / `--dir DIR`).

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
the tag `check` has, each run in a directory of its own; `bin/rune-test run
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
`bin/rune-budget`; a budget is of the program of its name beside it, or of
what its line `compile`, `runedoc` or `benchmark NAME PROFILE` names, the last a
program of `examples/benchmarks`). Two trees are held to the same counts, and to
the same machine instructions within a budget, by the standing gate
(`bin/rune-measure standing-gate`, [performance.md](performance.md), *The
standing gate*); the tests `measurement/standing-gate*` hold the gate to its
verdicts, and `measurement/native-compile` the compiler that makes native code
of itself to the machine instructions that a record has of it. Where cycles and seconds are noisy by percents,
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
by `tests/terminal` (`make test-terminal`, in the tag `check`; see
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
*The harness*). The tag `check` has both, but times neither: it holds them to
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

A run that is timed with more than one thread or process says whether the machine
was still: `tools/measure/quiet.sml` counts the runnable threads beside it for ten
seconds before and after, and the figure counts only when it is `QUIET`
([performance.md](performance.md), *The rule of a quiet run*). The share-nothing
ceiling that figures of scaling are divided by is such a run (`bin/rune-measure
ceiling`), a mode and no test of a level: the tag `measurement-runs` has a small one,
`measurement/ceiling`, which holds the mode to starting its copies together and to
their outputs.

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
(`notrees`), in units, at `--lint=2` at `-O1` and with no optional pass
but `shake` (`lint2`, `O0lint2`: `-O0` before the decision trees came down
to it, ir-and-optimization M2), loaded by the REPL (`repl`), and analysed by the language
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
and path none of whose stages is listed is in the tag `check`, its whole
count held too; the rest are in the tier `nightly`, which holds their
other stages and fails where a listed stage no longer grows, so that a
milestone takes out the lines of what it fixed. A job prints each stage's
counts at 8,000 and its ratios. The nightly also compiles every shape at
100,000 -- 65,536 where every constructor carries an argument, as many as
the bytecode's tags hold -- with a stack of 64 MiB (`--stack-size`), and
runs it; a shape listed as `SHAPE big all MILESTONE` is expected to fail
there until then, and is not run. The tag `check` also has every shape
compiled at 50 on every path, and what it makes run, which holds the guard's
machinery to working (`scale/SHAPE/smoke`), and `scale/tags` compiles `fn`
and `args` at 70,001 at `-O0`: `fn`, whose nullary constructors' tags pass
65,535, compiles and runs, and `args`, of more constructors with an
argument than an object's header tells apart, is refused once, where its
datatype is declared, where the loaders would refuse the program
([plans/performance/big-adts.md](plans/performance/big-adts.md), defect 1
and D10); and rhc's `args` at 65,537 (`--lang haskell`), whose
constructor at position 65,536 has a field, more than rhc's tags of 16
bits tell apart, is refused by rhc once, at that constructor (the
haskell2010 roadmap's D42). `scale/jumps` runs two matches of a pair at
17,000 rules, and at 1,023 of which one has an or-pattern, in fewer
instructions than a tenth of the rules: each is a jump on what it matches,
never the rules tried in turn. `scale/hs-bools` holds rhc's bytecode linear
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

## Tests of the concurrent runtime

What the concurrent-runtime roadmap
([plans/concurrent-runtime/concurrent-runtime.md](plans/concurrent-runtime/concurrent-runtime.md))
is tested with beside the suites every VM has: `tests/concurrency`,
`tests/runner/concurrency.sml`.

### ThreadSanitizer

`make vm-tsan` builds `bin/runevm-tsan`, the register VM compiled by clang
with `-fsanitize=thread -O1` (`TSAN_CC` names another clang), and `make
test-tsan` runs the tag `test-tsan`: `tests/lang` interpreted and with
every function compiled at tier 2 (`lang/register-tsan/*`,
`lang/register-tsan-opt/*`), the C tests of `tests/runtime`
(`concurrency/tsan/heap`, `concurrency/tsan/cells`, `concurrency/tsan/io/*`,
`concurrency/tsan/scheduler/*`, `ffi/runtime-tsan`), the refusals of the loader and the options
(`concurrency/tsan/refusals`), two VMs of one process
(`concurrency/tsan/vms/*`, below), and
`concurrency/tsan/planted-race`. The tests are in the profile `vm` and the
nightly, not in the tag `check`, and need the capability `tsan`, clang with
its sanitizers' runtime (`make doctor` reports it).

A report of any process of a test fails it, whatever it printed. The
reports are in files `tsan.PID` of the test's directory (`TSAN_OPTIONS`,
`log_path`); the failure names each race's place and how often it came. No
kind of report is expected or suppressed: the build is held clean.

ThreadSanitizer runs a signal's handler only once the thread comes to
something that it knows, and a call of the system by its number is nothing it
knows. A thread that sleeps in one would miss a signal that came just before,
and what the handler wakes with it, so the backends of io_uring and epoll
sleep otherwise in that build (`UNDER_TSAN`, `runtime/sys/io_posix.h`).

`concurrency/tsan/planted-race` is the control. `bin/runevm-tsan-race` is
the same objects with `tests/concurrency/planted_race.c` linked in, whose
second thread reads the count of bytes allocated while the program's thread
writes it; the test wants that race reported on each engine, with the
allocator on its other side, and nothing from the VM without it. So a clean
run says that the runtime's C was watched.

What it does not see: compiled code, which carries no instrumentation (a run
under the JIT is a statement about the helpers and the collector alone);
GMP and libffi; and two accesses no run made at once.

The sanitizer reserves terabytes of address space, so no limit on address
space may be set for such a VM (`ulimit -v`; the runner sets none for a
command that names `tsan`, *Running the tests*): its runs are bounded by
their time alone, and by the runner's account of their memory.

### The runtime's state

What a VM knows is in its `VM`, and what is the process's instead is on a
list ([runtime.md](runtime.md), *The process's state*). Two kinds of test
hold that (`tests/runner/vmstate.sml`).

`vm-state/census` (`check`) reads the symbol tables of `bin/runevm`,
`bin/runevm-stack` and the runtime of native executables with
`tests/runtime/state.sml`, and wants every variable the runtime can write on
the list `tests/runtime/state.tsv`, with its class and the reason why it may
be the process's; a line that names no variable fails too, and so does a
class that the symbol contradicts (a thread's own that is not in a
thread's section). The test then plants both faults. `vm-state/census-windows`
(profile `vm`, nightly) asks the same of the four VMs for Windows, and
`vm-state/census-portability` (`test-portability`) of those for a 32-bit x86,
AArch64 and PowerPC. For a new variable, move it into the VM, or into what
is passed; where it is the process's by nature, give it a lock or make it an
atomic, and a line.

`vm-state/copies/*` and `vm-state/copies-stack/*` (`check`, the costly ones
the level campaign's alone) run programs of `examples/benchmarks` in two VMs
of one process, a thread each (`runevm --copies 2`): under both collectors
with the heap checked, interpreted, and with every function compiled. Each
copy must give the program's result, both must end with the same counts, and
those must be the counts of one VM alone. The programs that collect are given
sizes at which they do.
`vm-state/copies-long/*` (nightly) runs them at the sizes of the roadmap's
prototype, `vm-state/copies-windows/*` on the VMs for Windows, and
`concurrency/tsan/vms/*` under the thread sanitizer. By hand it is
`bin/rune-test vm-state-copies short zebra-jit-all`.

### What the VM is given

`vm-files/*` (`check`; `tests/runner/vmfiles.sml`, with the program
`tests/runtime/vmfiles.sml`) hold what the VM is given besides a program:
the options that `--restore` takes as a start does, and the count
of a world that `Runtime.restore` carries on, the same in every engine
(`options`); a world that a program with native code carries on, which may be
saved again (`native`); memory that the system refuses, a long time zone
and the log of the collections (`surroundings`); a stack of so many bytes, whose
end the program catches (`limit`); the debugger's hook (`hook`), and a callback
from C that it stops in (`callback`); foreign memory of more bytes than the heap has
room for (`foreign`); and the census VM (`census`).

They hold, too, what the VM refuses of a file that no compiler makes
([bytecode.md](bytecode.md), *What is checked*), which
`tests/runner/vmcrafted.sml` writes: bytecode of both instruction sets, each
file wrong in one thing and refused with the message that names it
(`bytecode`; `low-level/basic/vm-refusals` has what is read before the
code), and images whose objects, pointers, frames or length are changed
(`images`). Of the level campaign are the same images on a machine of 32 bits
and on a big-endian one (`images-32`, `images-ppc64`); a thousand images with four bytes
changed at places that a fixed sequence gives, each refused or carried on to
an end that a program has, under the address sanitizer (`mutants-asan`); the functions
of the C library that the other builds ask for by an older version, called under
that sanitizer, whose library has them too (`library-asan`); the tables
of native code (`native-tables`); and a unit without its representations
(`unit`).

### Operations that wait

`io/*` (`tests/runner/iotests.sml`) runs the C tests of
[runtime.md](runtime.md), *Operations that wait*: `tests/runtime/timer_test.c`
holds the heap of timers to a plain list, and `tests/runtime/io_test.c` asks
everything of the interface alone, once for each backend: `io/uring`,
`io/epoll`, `io/place`, `io/first` (what the system gives when nobody says),
`io/uring-old` and `io/epoll-old` (a filter answers `ENOSYS` to the calls that
came late to Linux), `io/uring-small` (a ring of 4 entries and 2 buffers that
knows no operation that came after Linux 6.1, so that it is full, puts
completions aside and is out of buffers all the time) and `io/alone` (a build
without threads), all of the tag `check`. That a ring which is refused, at any
of its three calls and by any error, leaves `epoll` in its place is the test
`which` of each, and that a hundred processes that make one after another all
run is `back-to-back`. On a machine that gives no ring `io/uring` says so and
passes. They run too under
the address and the thread sanitizer (`io/asan/*`, `concurrency/tsan/io/*`),
where the tests' own backend `late` (`tests/runtime/io_late.c`) completes as a
ring or a port does; on Windows (`io/windows/port`, `io/windows/place` and
`io/windows/32`) and on the machines of `make portability`
(`io/portability/*`), in the profile `vm` and the nightly. A new backend adds
its name here and nothing to the test. By hand it is `build/io_test --backend
NAME --only TEST` (`--list` names the tests), and `build/io_test --count WHAT
N` does one thing N times (`timer`, `read`, `helped-read`, `echo`, `wake`), for
a measure from outside: `strace -f -c`, `perf stat`. `--count serve:C N` is a
server that echoes N messages on C connections, with its client in a process
of its own, so that `strace -c` and `perf stat --no-inherit` count the server
alone; `serve-tried:C` and `serve-lazy:C` are the same with receives that say
`IO_TRIED`, or `IO_LAZY` and `IO_REPEATS`.
`build/io_test --late NS N` reports how late N sleeps of NS nanoseconds end.
On Windows the test works in a directory of its own under `%TEMP%`, which goes
with it.

### The scheduler's queues

`tests/runtime/scheduler_test.c` (`tests/runner/schedulertests.sml`) holds
`runtime/scheduler.c` ([runtime.md](runtime.md), *The scheduler's queues*) with
no VM: its tasks are functions of the test and its workers threads. It has the
file in it, compiled with `RUNE_PLACES`, by which the module calls the test at
each place of its protocol (`SCHED_AT_*`), and the test holds a worker there.

* `order`: what one thread sees: who runs next, what a thief gets, what a full
  queue gives away, the child of a fork.
* `queues`: a worker's queues and three thieves. It goes on until a thief has
  taken a deque's last task from under its owner a hundred times and a queue has
  been full, and says how often that was.
* `park [N]`: 25 schedules, one for each counterexample of `Park.tla` and
  `Ring.tla` and for each rule beside them, which come about in every run: a
  worker is held at a place until another is where the schedule has it. They are
  run where none of the workers that sleep watches, and where one does. The
  time for which it watches has no clock: it is over when nothing else can happen.
* `once N`: N workers and thousands of tasks that make, wake, yield and wait
  for one another, each counted, until every kind of steal has been seen.
* `knob SEED`: three workers with few tasks, held up at random at the places.

A task that is *stranded* is seen at once and not by a time limit: a task is in
a queue, a worker sleeps with no message, and every other sleeps too or is in a
task that ends only when others have run, and none watches, or the task is not
in a slot, for which alone one does. The parts are
`concurrency/queues/exactly-once/*`, `concurrency/directed/park` (`check`),
`concurrency/knob/scheduler/*`, all of them under ThreadSanitizer
`concurrency/tsan/scheduler/*`, and the test built for a 32-bit x86, whose
counters end sooner, and for Windows `concurrency/scheduler/*`. By hand it is
`build/scheduler_test [PART]`.

**GenMC.** `concurrency/queues/genmc` has GenMC run every execution that the
memory model of C11 (RC11) and that below it (IMM) allow, and for the parks
that of x86 (TSO), for which they are compiled with a fence less, in a few
steps of two or three threads on the module as it stands, which
`tests/concurrency/genmc/scheduler_harness.c` includes: the last task of a
deque, a full one, the slot, a wake against a sleep, a task let go of, a queue
that is full while its worker hears what came, a worker that comes back while
who watches it is about to rest, a watch that is over while a task is put in a
slot. And of the parks, `runtime/parking.h` in `parking_harness.c`: a value, an
interrupt and a time that come to a fiber as it parks, as it leaves its wait
for another and as it ends, its place then another's that nobody has
interrupted. And of a collection by several, `runtime/gc/together.h` in
`together_harness.c`: an object that two or three collectors reach at once, a
field that one has promoted and another looks through, a card that is scanned
while a copy is placed in its block, and the pieces, the gifts and the end,
which nobody finds while anything is left; and of the whole heap's, two marks
in one word, a copy that has its mark before anybody is told of it, a number
that three claim, and a second round, which begins with what all have found in
the first; and of a cycle's marking, the first word of a suspension that its
evaluator updates or leaves as another reads it, with somebody who waits for it
or nobody, and the stack of a fiber that waits, which two come to walk and its worker is to run on. `scenarios.tsv` lists the scenarios of all three, each with the
number of executions, which tells one that has lost a step. What a relaxed
store in the wrong place does is seen here and by no run on x86. The capability
is `genmc`: GenMC 0.20.0, built from its source with an LLVM of versions 15 to
20 and found by `GENMC` or the `PATH`; no package has it, and the nightly of CI
does without. By hand it is `bin/rune-test concurrency-genmc
[scheduler|parking|together [SCENARIO...]]`.

### The protocol models

`tests/concurrency/models` holds the protocols of the runtime with several
workers, written before their C and kept beside it: `Park.tla`, a pool of
workers that sleep and are woken; `Ring.tla`, the same where a worker sleeps in
the context of its operations, for a completion or a time; `Stop.tla`, the stop of every worker for a
collection; `Thunk.tla` and `Owner.tla`, a suspension that several workers
evaluate and who owns it, and `Claim.tla`, that protocol as the runtime has
it, on a machine whose stores wait in a buffer; `Mark.tla`, a cycle that marks
the old space beside the workers;
and `Suspend.pml`, a fiber's park and unpark. Each
says at its head which of its forms the runtime takes.
`configurations.tsv` lists what is asked of them, a line a configuration:
the constants, what is checked and the verdict. A form that is right must
hold, in the number of states recorded (a model that lost a step says so
there); each rule left out, a *seed*, must fail, and in the way recorded;
and each *target*, a state that has to be reached, is reached, since a model
that cannot get there proves nothing. `tests/concurrency/litmus` holds the
orders of the single loads and stores the protocols stand on, for x86-64 and
AArch64, each with the outcome that must not be; `verdicts.tsv` says for
each whether the machine allows it, and for one that it forbids the state
that must be reached.

`concurrency/models/*` (the nightly) checks every line, and
`concurrency/tables` (`check`) that the tables and the files name each other,
which needs no checker. A test whose checker is missing is skipped with how
to get it, and `make doctor` asks for none of them. The nightly's job `lang`
installs TLC and Spin (*CI*); herd7 is in no package there, so the litmus
tests run by hand alone.

| Capability | Checker | Found by |
|---|---|---|
| `tlc` | TLC, with a Java | `TLA_TOOLS`, the path of `tla2tools.jar` |
| `spin` | Spin, with a C compiler | `SPIN`, or the `PATH` |
| `herd7` | herd7, of herdtools7 | `HERD7`, or the `PATH` |

`bin/rune-test concurrency-model Stop` checks one model, and
`bin/rune-test concurrency-model Stop dekker-3w` one configuration of it;
`bin/rune-test concurrency-litmus SB-stop.arm.dmb` one litmus test.

What a verdict is worth: a model that holds, holds for its two to four
workers and few tasks, and on memory where every step is seen at once; what
the machine makes of the steps is asked of the litmus tests alone, which are
written from what the compiled code and the C are to be, not read from
them. No check ties a model to the C: a change to a protocol changes the
model with it, and the table of the next section says which test of the
runtime sees each seed.

### Fibers

`fibers/*` (`check`; `tests/fibers`, `tests/runner/fibers.sml`) are the
fibers of the register VM ([runtime.md](runtime.md), *Fibers*), most of them
by the primitives as they come. A program that spawns is here and not in
`tests/lang`: each program there runs on the stack VM too, which has no
fibers, and has to count the same on both. Each program is compiled at `-O0`, `-O1` and
`-O2` and run in the modes of the thunks' suite and, with the heap checked
before and after every collection, under seven settings of the collector
in four modes of the JIT; every run prints what `NAME.expected` says and
counts what the others count, since on one worker nothing of a schedule is
left to chance. Of a program whose fibers wait for something outside it, a
time, a file, a child or a socket (`waiting` in the runner, and
`interrupts`), the counts are not compared, since the turns between two
looks at the world are; all but the last run on each backend of the system
too, which `--io` names. `fibers/asan/NAME` (`test-register-asan`) is each
program on the VM of the address sanitizer, interpreted and at tier 2. `fibers/io` holds that option and `RUNEVM_IO` to
what they refuse, the ring taken away by a filter
(`tests/runtime/io_test --ringless`), and to a native executable's.
`fibers/ends` are the ways a program with fibers ends,
`fibers/engines` what the stack VM answers, which runs no
fibers, `fibers/forks` what a child of `fork` has of its parent's fibers,
with the system's `fork` and the emulated one, under every setting of the
collector, and `fibers/images` what an image refuses and what it keeps: the
program saves five worlds and each is carried on by a VM of its own, on
another machine too (`portability/*`), and an image whose fiber somebody wrote
over is refused. All of these run under
`--slice=0`, where fibers switch only where they say so, since their figures
or their counts are of that order. What the monitor does
([runtime.md](runtime.md), *Turns*) is in `fibers/monitor`: programs that hold
in every order run by its clock at a tenth of a millisecond, at one and at
its own ten. What goes by the order there -- in `selectors`, how many fibers
waited -- is a number under `--slice=0`, in the `.expected` file, and a bound
by the clock: the program is given the argument `clock` where a file
`NAME.clock` says what it prints then. `spins`, whose fibers compute until
another has done something and never give way, `naps`, where some sleep beside
such ones, and `callbacks`, where one is called back by C and keeps the worker
until it has returned, are among them, and end at `--quantum=0` for the time
limit alone;
`concurrency/tsan/fibers/NAME` runs three of them on the VM of the thread
sanitizer. `fibers/first` is a
suspension that the program evaluates before its first spawn, `fibers/linked`
a program that grows by the unit with its first suspensions.

`cuts` is one fiber's interrupt for another, in each place where that may
wait, `looks` one whose call fails before a poll that looks at what comes from
outside, where a call fails for another reason each time (`--io=epoll`), and
`errnos` two whose calls fail for different reasons with a poll
before each asks why; `interrupts` has the user's interrupt and the alarm.

`fibers/slices/NAME` is the oracle `jit` for a program with fibers, under the
deterministic schedule ([runtime.md](runtime.md), *Turns*): at `-O1` and
`-O2`, without a slice (`--slice=0`) and at slices of 2, 3, 7, 50, 1000 and
100,000 instructions, it is interpreted and run in every mode of the JIT that
the oracle has, and each of these runs has to print what the interpreter
prints, count what it counts and make the same switches, as many of them at
the end of a slice. That a program is not written for preemption is no matter:
it goes wrong in the same way everywhere. The programs whose figures no
schedule moves (`ordered`) print those at every slice, and `results` makes its
7,200 checks of several results in cells that all fibers share.
`fibers/turns` runs the programs of `ordered` at the two shortest slices under
every setting of the collector, two of them, `numbers` and `caught`, with a
seventh of its stress.

`fibers/native/NAME` is a program in native code ([native.md](native.md),
*Fibers*), made at each level, and at `-O1` with the one half and with the
other half of its functions left to the JIT. Each build runs

* where only a fiber itself gives way (`--slice=0`) and at the slices of 2 and
  7, which count polls there: as it is, and under every setting of the
  collector with the heap checked;
* at the other slices as it is and with a small heap, but the halves not;
* by the clock, as in `fibers/monitor`, under every setting again, but the
  halves as they are.

The runs at one slice have to print, allocate and switch the same. Of a program
of `waiting`, which runs without a slice and by the clock, what it prints alone
is held, and that of `behind` and `lines` at the slices too. The
collector's stress is that of the other engines at `-O1`; it collects a fifth
as often at `-O2` and in the halves, an eleventh as often at `-O0` and by the
clock, and a 997th as often in the programs that compute for as long as
their turns last.

`caught` raises through handlers whose
fiber's stack has grown and been put aside since they were set, and `numbers`
holds reals, 64-bit integers and pointers across every place where a fiber may
lose the worker; both run in the suites `aot` and `exe` too, and in those of
AArch64 and Windows, under a slice of 3 polls, and with them `full`, a read that
raises as its fiber comes back to it, where what came does not fit the heap.

A test of a program with fibers that has an
expected output or a count says which schedule it runs in: the slice is a part
of its input, as the options of a `.vmargs` file are.

`fibers/on/MACHINE`
(`test-portability`, `test-windows`) runs the programs on the VMs for aarch64
and for Windows, interpreted and compiled, and holds their counts to those
here, on Windows to those of the first way there, where a fiber waits for the
write of each `print`, some steps more than here; of those that wait it holds
what they print, on Windows' backend and, under qemu, on a Linux that cannot
read without waiting (`preadv2`). It runs
`engines` on those of 32 bits, of the other byte order and of the stack
bytecode. A park inside a callback of foreign code is in `ffi/runtime`
(`tests/ffi/callback-fibers.sml`), and so are the foreign calls that are
declared to wait (`tests/ffi/blocking.sml`). A new program of `tests/fibers`
prints figures that no schedule and no collection moves, and gets its name in
the list of `tests/runner/fibers.sml`. It does not count on what a pipe holds:
the kernel gives a user whose pipes come to more than
`/proc/sys/fs/pipe-user-pages-soft` new ones of two pages or of one, and a test
that waits until more has gone into one, with nobody to read it, waits for
ever. It finds out how much that is (`holds` in `tests/fibers/leavings.sml`).

`fibers/on/aarch64-native/NAME` and `fibers/on/windows-native/NAME` hold the
programs in the native code of those machines to what `fibers/native` holds
them to here: an image that the VM for aarch64 runs, and an executable on
Windows. The builds are those at `-O1`, whole and by halves, with no slice, at
those of 2, 7 and 50 and by the clock, and the collector's stress collects a
seventh as often as here. `suite/NAME` under each is a program of
`fibers/suite`, on its three profiles, with half of its functions native too;
on Windows what it prints alone is held, and not its counts, as of `rings` and
`lazyrings`, where a fiber is busy while another's write goes on; nor how often
any program there switches, which a fiber does for a write that is not over at
once. There a test's
output is a pipe, for which the fiber that prints waits, and `sieve-fibers`
ends while its other fibers still run: how far they get meanwhile is the
machine's. With the output in a file its counts are the same each time.

What a program sees is the structure `Fiber`, with its waits and its keys:
`tests/basis/fiber.sml` has its members, `tests/lang/basis.fiber_alone.sml`
what holds on every VM of a program that has one fiber,
`tests/fibers/cells.sml` a computation over cells that fibers wait at,
`tests/fibers/waits.sml` the primitives that a wait is made of, and `tests/errors/err.fiber_wait_type.sml`
that a parked fiber is given no value of another type. `fibers/suite/NAME`
are the fourteen programs of the benchmark suite in their form with fibers
([README](../examples/benchmarks/README.md#concurrent-programs)), over
`Fiber` and `Atomic` alone: at `-O1` and `-O2`, on each of their three
profiles, in every mode of the JIT and in small heaps, and on the smallest
profile with a collection every few allocations. Each prints what the form
without fibers prints, and its normal profile has a budget
(`tests/perf/NAME-fibers.budget`).

### The libraries of concurrency

A suite of `lib/concurrent` (`tests/lib/concurrent/PART/NAME.sml`) says what
holds in every order that fibers may run in. `lib/concurrent/PART/NAME` runs it
once, as any library's; `concurrent/PART/NAME` (`check`;
`tests/runner/concurrent.sml`) runs it at `-O0`, `-O1` and `-O2` in three
engines without a slice and at slices of 2, 3, 7, 50 and 1000 instructions, with
a collection at every allocation and a step of a cycle at every third, with
the heap checked, and by the clock; one that says when something is to come
also on each backend that `--io` names. At `-O1` it runs so in native code too,
whose slices count polls. It has to print the same each time, but
for a test that it leaves out at `-O0`. By
hand it is `bin/rune-test concurrent-suite PART/NAME`.

Slices of 40 to 51 instructions at `-O2` are there for a scope that never ended.
It was interrupted at each of its turns, and took its lock each time; a turn was
about as long as what it did there, so that every one ended while it had the
lock, and the fibers that wanted to leave the scope found it taken at every turn
of theirs.

Two fibers that come to one thing at two particular steps do so at few slices
or at none. The tests `just-then`, `signalled` and `given` look for these: in
round after round one fiber's turn ends one step later, and the other does
then what is to come between. `sync/caught` is the suite of a fiber that
catches the user's interrupt, which is raised in it at any call; other fibers
send it one again and again. `sync/called` is of what a fiber does in a function
that C calls back, where no other fiber runs: an operation there succeeds, or
raises `Fail` with nothing held and nothing done.

A suite that names `--heap-limit` asks for more than some heaps hold, and runs
under a limit that does not have the room as well.

`concurrent/waiting` counts, at slices of 2 to 1000, what a fiber does while
the holder of a lock that it wants has no turn: no more than one that yields.
`concurrent/handlers` has an interrupt wait for a fiber as a handler begins that
masks it first, and sees that the handler did what it is there for: from `-O1`
on, whole and with `--units`, where the mask is in line and no poll comes before
it. At `-O0` it is a call and the interrupt leaves the handler, which is the
test's control, and `sync/caught` leaves out there what needs it (`SKIP`).
`concurrent/examples/NAME` is a program of `examples/concurrent` with a
`NAME.expected` beside it: it has to print that at `-O1` in units, at `-O2`
whole and in native code, on each backend, at the slices and by the clocks of the
suites and under collections. `concurrent/on/windows/NAME` (`test-windows`) runs
it on Windows, interpreted, in the JIT and as an executable, which is held to
`NAME.expected-exe` where it has something else to say. `concurrent/examples/stop/NAME`
runs a server among them (`echo serve`, `web serve`) in a process of its own, asks it
something, and sends Ctrl-C with the connection open: the connection ends, and the
server says that it stopped.
What each operation costs is held by `measurement/operations`
([performance.md](performance.md), *An operation's cost*).

### Mutants of the runtime

`tests/concurrency/mutants.tsv` has a row for each rule that the C of the
concurrent runtime keeps and that nothing but a test would miss: the rule,
the configurations of the models that fail without it, the one edit of the C
that leaves it out, and the tier and the program that see that. A rule that
native code keeps (`docs/native.md`) is an edit of the back end
(`lib/native/backend`), which the compiler is then built with. Every seed
of a model has a row. The state of a row is

* `killed`: its program, run with its options on a VM with the edit, or
  compiled by a compiler with it, prints something else, ends otherwise or is
  reported (`--native` among the options has it compiled so);
* `model`: a model alone sees it, `survives`: nothing does yet, or
  `equivalent`: the edit changes nothing that a run can show, each with the
  reason;
* a milestone of the concurrent-runtime roadmap (`M16`), where the rule is
  not in the runtime yet. The milestone that brings the rule gives the row
  its edit, its program and its state.

`concurrency/tables` (`check`) holds the table to the tree, and fails for an
edit whose text is not in its file exactly once; when a change moves that
text, move the row with it. `concurrency/mutants-compile` (`check`) applies
every edit and has the C compiler read the result, about four seconds of CPU
a mutant, and leaves the back end's, for each of which the compiler is
compiled, to its run. `concurrency/mutants/ID` (the nightly) builds the VM with the edit
(`make MUTANT=DIR DIR/runevm`, in the test's own directory; under
ThreadSanitizer where the row's tier is `tsan`, and under AddressSanitizer where it
is `asan`; where the program is
`tests/runtime/io_test`, that C test on the edited runtime, under
AddressSanitizer or the other, or for Windows where the tier is `windows`,
whose sources `mutants-compile` leaves to this run; where it is
`tests/runtime/scheduler_test`, the part of that test the row names; and where it
is the harness of GenMC, the scenarios it names, on the edited file) and runs the row's program,
compiled at the level that the row names or else at the default,
up to `runs` times: one run that goes wrong is enough, and a mutant that
none does fails the test, as does a program that goes wrong on the VM
without the edit, in the same runs or in the first five. A mutant that is
seen where the processors fall one way has 10 runs or more, most of them 25,
and is tried on for up to five minutes where those do not do, since how often
that is differs from machine to machine: `monitor-told`, which 39 runs of 40
showed on the machine it was written on, was not seen in 40 on GitHub. By
hand it is `bin/rune-test concurrency-mutant ID`.

A row of the tier `library` is a rule of the Standard ML of `lib/concurrent`: a
lock, a look repeated under it, a mask, or what is done for a fiber that an
interrupt took away or that cannot wait where it is. Its edit is made in a copy of those libraries, a suite is
compiled over them, at the level that the row's options name, and runs on the
VM as it is, and has to fail or not to end. Each run after the first has a slice
of one instruction more, since a change to a library moves the slices at which a
suite sees something.

A row of the tier `repl` is a rule of the REPL's session among fibers
([repl.md](repl.md), *Several fibers*): the REPL is built with the edit of
`src/repl`, ten seconds of CPU, and typed a transcript of
`tests/repl/together`, which has to come out otherwise.

A new rule gets a row with the change that brings it. A mutant that nothing
kills is first a reason to write the test: `blackhole-shade`, the seed
`no_shade` of `Thunk.tla`, went unseen by every program of `tests/thunks`
until `captured.sml`.

### The tiers of tests for workers

A change to the scheduler, to the stop, to a protocol between workers or to
a shared access in C is held to ten tiers, in this order, since the first
are cheap and see most:

| | Tier | What runs | When |
|---|---|---|---|
| 1 | `concurrency/workers/N/*` | the suite's programs with fibers, those of `tests/fibers` that no order changes and the suites of `lib/concurrent`, on 2, 4 and 8 workers of the interpreter, with a small nursery too, several times each, each output a property that no schedule changes | profile `vm`, nightly |
| 2 | `concurrency/heap/N/*` | the same programs with the heap checked before and after every collection, under the stress of the default collector, and of `--gc low-pause` with full collections and with cycles, on 2 and 4 workers | profile `vm`, nightly |
| 3 | `concurrency/tsan/*` | the ThreadSanitizer build (above), and on it the same programs on 4 workers (`workers/*`), twelve of them in cycles of the low-pause collector too, the stop's test (`stop`) and that of the collections by several (`collectors/*`) | profile `vm`, nightly, and a change to the C of `runtime/` |
| 4 | `concurrency/queues/*` | every task pushed is run once, under thieves, and GenMC on the runtime's own queues ([above](#the-schedulers-queues)) | profile `vm`, nightly |
| 5 | `concurrency/directed/*` | the counterexamples of the models, as tests that force their schedule | profile `vm`, nightly |
| 6 | `concurrency/knob/*` | the queues' own test with the seeded knob (`scheduler/*`), and the programs of the first tier on 4 workers of `bin/runevm-knob` (`workers/*`) | nightly |
| 7 | `concurrency/jit/N/*`, `concurrency/jitheap/4/*` | the first tier's programs compiled by the JIT, on 2, 4 and 8 workers: as it is where nobody says, all from the start by both tiers, by tier 1, with code taken away all the while (`--jit-stress`), with a region of code mapped once, and leaving for the interpreter at every fifth place; and with the heap checked | profile `vm`, nightly, and a change to `runtime/register/jit*` |
| 8 | `concurrency/native/N/*`, `concurrency/nativeheap/4/*` | the same in native code made ahead of time, on 2 and 4 workers | profile `vm`, nightly, and a change to `runtime/register/jit/aot.c` or `lib/native` |
| 9 | `concurrency/asan/*` | eight programs that make, park and end fibers, on 4 workers of `bin/runevm-asan`, interpreted and compiled by tier 2, under cycles of the low-pause collector: whether a fiber or its stack is read after it is freed | profile `vm`, nightly |
| 10 | `concurrency/windows/N/*` | the first tier's on 2 and 4 workers of `runevm.exe`, but for the programs that are about POSIX | profile `vm`, nightly, and a change to `runtime/sys/io_win.c` or `sys_win.c` |

`concurrency/slice/ENGINE` (`check`) is five of these programs once on 4 workers
of the interpreter, the JIT and native code, for the level milestone.
`concurrency/jit/N/compiles` brings each function of a program to its threshold on
all workers at one moment, and asks `--jit-stats` that it was compiled once.

A program of `tests/fibers` is in one of the lists of
`tests/runner/workers.sml`: right on any number of workers, or why not, which
`concurrency/workers/listed` holds to the folder. One that counts what its
fibers did counts it by `Atomic`, and one that says what order they ran in
says it of one worker. `fibers/events` holds what `runevm --events` writes of
four programs to what can be (a worker answers after it is asked, the
collector runs while the world stands, a fiber runs on one worker at a time)
and to the figures of `--stats`, and a run of one worker with the trace to the
counts of one without. `fibers/skew` has half of the fibers allocate four
times more slowly, and as many collections as the nursery asks for and no
more. `fibers/together-counts` holds the figures of `--stats` of a program
with much live data to who may help with a collection, a minor and a full one: others are asked
by default, come and copy or mark where they are awaited (`--gc-share=0`), and are no
more than `--gc-workers` lets in. `fibers/paced` runs a program most of whose
data lives, while the rest dies old, under `--gc low-pause` with no option of
stress: cycles come and end, some of each is marked beside the fibers, and no
collection but the first is a full one; and one that drops the fibers it makes,
whose memory asks for the cycles. The collections of the runs with a small
nursery are too short for others to be asked by themselves, and so these runs,
half of them in the first tier, have `--gc-share=0`; under `--gc-stress`
others always are.

`concurrency/directed/stop` is `tests/runtime/stop_test.c` on the runtime's own
`world.c`, built with its places (`RUNE_PLACES`, `runtime/world.h`): a function
of the test's is called at each, which holds a worker there until the others
are where the model's counterexample has them. So a schedule that would come
about once in many thousand runs comes about in every one, and what a worker
waits for is what another does, never a time. A protocol that gets such a test
names its places there, and a rule left out is a row of the tier `directed`.
The last of its schedules is of the user's interrupt that two workers find at
once, where `fibers/onceonly` meets the moment in one of many runs.
What a fork leaves in the child is asked for there too, with a worker that had
just said that it is inside.
`concurrency/directed/collectors/*` is `tests/runtime/collectors_test.c`, built
so too, of three workers that collect together: two copy one object before
either says so, one that has everything gives some of it to those who have
nothing, and one of them finds no memory while the others are in the middle of
their part (`no-memory-helper`, `no-memory-stopper`). Of the whole heap too
(`no-memory-full-helper`, `no-memory-full-stopper`), where two find one old
object without its mark besides, or both copy one out of a block that is to be
empty, and what they counted together is held to what one finds alone right
after. It fails where nobody helped. `segregated` and `no-memory-segregated`
are the same in the old space of `--gc low-pause`. In `cycle` two workers store
over the only pointers to 600 old objects, one of them more often than its log
has room for, after a cycle has begun and before it has come to any of them; as
it ends each must have its mark; the next cycle must not hear of them again.
Then a full collection is asked for while a cycle marks: who stopped the world
has all that is left, and must give some of it to those who wait, two find one
object before either has set its mark, and what they counted is held to what
one finds alone right after. In `beside` two of them mark while the third goes
on: a stop comes when one is in the middle of a long object, whose rest the other
must find in the pool, and here too both find one object at once. A suspension is
updated between a marker's look at its header and that at its first field, and
another is in the middle of its update all the while; and one that a fiber waits
for, to which nothing else leads, is looked at as its evaluator asks whether
anybody waits: the cycle has that fiber. And a worker that is to run a
fiber waits while a marker is at its stack. In `asked` one sleeps for
want of work, is woken for a collection and sleeps on, then is asked and sent
something at once, which must end its sleep, and is asked just before it sleeps;
in `early` a program that has spawned nothing begins the others' threads, once.

`bin/runevm-knob` is the register VM with a call at each place of the protocols
between workers: of the queues and the sleep (`runtime/scheduler.h`), of the
stop (`runtime/world.h`) and of a fiber that parks and is woken
(`runtime/parking.h`). There `tests/runtime/knob.c` holds the thread up now
and then, for a turn of the system's at the most, as the seed in `RUNE_KNOB`
draws it. The seed makes another run, and none that can be had again.
A mutant of the tier `knob` whose run is a program is built so too, and the
number of the run is the seed.
The knob's runs are beside those of the first tier and counted by
themselves, never in their place: a delay hides some schedules as it shows
others. A tier or a test that has nothing to run yet is skipped, with the
milestone that brings it (`waits for M16: ...`; `bin/rune-test list
'concurrency/*'`).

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
| `kit.sml` | the kit's tool, which the Makefile compiles into `build/airgap/kit.rbc`: `make` lays out the tarball, the Linux x86-64 part of `make dist`'s archive (`runtime/x86_64/runevm`, `lib/rune/rune.rbc`, `lib/basis`, and `lib/rune/runtime`, what `rune --native` links an executable with), `runevm-stack`, the case program in both bytecodes and as an executable of `rune --native`, its source, and the manifest `KIT` (the digest of every file); `test` is `make test-airgap-kit`; `check-line` says whether a retyped summary line's two check characters match it |
| `expected` | the line `make test-airgap-kit` expects |
| `README.md` | the kit's instructions, shipped in it: the cases, the options, the codes of the summary |

`make airgap-kit` writes `dist/rune-big-<version>.tar.gz` (about 5 MB), and `make test-airgap-kit` makes it, runs it
here at 1/1024 of its sizes believing 4 GiB free (`run.sh --scale 1024 --mem-gb 4`), and holds its summary line,
without the commit and the check characters, to the first line of `tools/airgap/expected` that is not a comment.
That line is what the tree gives today: the cases that fail at today's limits are expected to fail, each with the
milestone that changes it written above the line. A change that moves a case changes the line in the same commit,
and says which cases moved; it is `s1024 m4 50/50 F:- S:B02i:P N:B10n:r` (B02
tries each maxLen itself, above the 1.8 GiB it is given at that scale, and skips).

Each case checks the maxLen it is about against its full-size target before it makes anything (`NO cap`, code `c`),
so its verdict is the same at every scale: a build whose caps are below the targets fails there here, and one that
lifted them can be tried at 1/1024. `run.sh --ignore-caps` drops that check, to try the cases themselves on
today's caps. The cases write and read at the indices around 2^32 with values that differ between i and i mod 2^32,
so a length or an index narrowed to 32 bits gives a wrong answer (`w`) rather than a pass. A pointer array past 2^32
elements needs 40 GiB, so B07 and B11 run past 2^32 only on the owner's machine.

The engines: `i` the register VM's interpreter (`runevm --jit=off`), `j` and `o` its JIT's tiers (`--jit=all`, every
function compiled at load, and `--jit-tier=2`), `s` the stack VM, `n` the executable of `rune --native`, made when the kit
is made; B13 makes one there, by the kit's compiler, which needs no C compiler or linker for it. Every binary in the
kit needs at most glibc 2.34 (`runtime/sys/glibc_floor.h`; [building.md](building.md), *Distribution*), and so does an
executable made there: `kit.sml` refuses a binary, or a runtime's table (`native-link.txt`), that needs
more and names the symbols. The VMs link `libgmp.so.10` (`AIRGAP_VM=bin/dist/runevm` links GMP in) and
`libffi.so.8`, as the native program does; RHEL 9 has both.

### Validating on the 1.5 TB machine

Everything the lifting-limits roadmap says about objects larger than this machine holds stays unmeasured until the
kit has run on the owner's machine. The kit tests objects to 2^46 bytes: `String.maxSize` and the byte arrays'
`maxLen` are 2^46 - 8, `Array.maxLen`, `Vector.maxLen` and `RealArray.maxLen` 2^43 - 1 (B00 prints them), lengths past
2^32 - 1 take the escape, and an image refuses an object that took it. It is run once from the master the
roadmap's milestones landed on, and again whenever a later change touches them.

**Before it is carried.**
1. Make the kit from that master: `make airgap-kit` (about 5 MB). It stops if a binary needs a glibc newer than 2.34
   and names the symbols.
2. Run it here first: `make test-airgap-kit`, which must pass with the line of `tools/airgap/expected`,
   `s1024 m4 50/50 F:- S:B02i:P N:B10n:r`. B10's string does not take the escape at 1/1024, so the VMs save and
   restore it there, and only the native program, which writes no image, refuses; `N:B10*:r` appears at full scale. Any other line is a bug to fix before the trip: the kit cannot be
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
RUNE-BIG VERSION s1 mNNNN 50/50 F:- S:B02i:P N:B10*:r #cc
```

for example `RUNE-BIG f86b0468f s1 m1348 50/50 F:- S:B02i:P N:B10*:r #94`: 59 characters. B02 skips (`P`) at full
scale, and B10 passes by refusing its image cleanly (`r`). With less than 1,211 GiB available B09 is skipped too:
`RUNE-BIG f86b0468f s1 m1100 49/49 F:- S:B02i:P,B09i:M N:B10*:r #yp`. Each failing group adds about 9 characters, as
in `RUNE-BIG f86b0468f s1 m1348 49/50 F:B07n:w S:B02i:P N:B10*:r #j0`. On a second message, if asked: the three
lines of one case from the log, `grep -A3 '== B07n' work/run.log`.

**How it is read:**
1. Check the line, in the tree after `make airgap-kit`: `bin/runevm build/airgap/kit.rbc check-line 'THE LINE'`
   (`check ok: 94`, or `check differs: ...`; the two characters after `#` are each byte times its place, mod 1296,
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
jobs, 7.6 hours of CPU, so it runs in four jobs of its own in the nightly
workflow (*CI*) and not in `make check`. It asks which check
catches which bug seeded in the compiler (plans/correctness/linting.md, E3
and M4). Each of its 69 mutants (`tests/runner/compilermutantlist.sml`) is
one or more exact edits of the compiler's sources -- a type substitution
dropped, a representation swapped, a fix reverted -- built with
`bin/rune.rbc` into a compiler of its own. It compiles a fixed corpus as
`bin/rune.rbc` did, at level 0: `tests/lang` and `tests/perf` at `-O0` and
`-O2`, 24 tests of the Basis, a sample of `tests/lang` on the stack target
and in units (`--units`, and `--units --whole -O2`), `tests/errors` for the
mutants of the elaborator and Translate, a dynamic module and the program
that loads it (`tests/compiler/mutants`), a functor of an earlier unit
inlined and functors given its functions (`tests/units/functor-earlier`), a
functor's function kept in its unit (`mod.functor.functions_capture`, in
units at `-O1` and `-O2`), and the bootstrap. A mutant that one program
alone shows is lost to the next pass that makes that program better: M19
and L10 were so (ir-and-optimization M9's copies of small functions, M3's
second Simplify), and are now shown by a program whose size keeps it from
being copied and by one at `-O0` (`pat.wild_unmade-tuple`) too. An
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
longer compiles, which seeds nothing, and a mutant of `lintCaught`, the 55 a
lint catches, that a lint no longer does (add one a lint comes to catch). `COMPILER_MUTANTS=E01,M02`
runs those mutants alone; `COMPILER_MUTANTS_SHARD=I/N` keeps every N-th
mutant from the I-th, of the compiler and of the cache, each shard with
its own `prepare`, good parts and summaries, so that the nightly's N jobs
run them all between them (*CI*); and `COMPILER_MUTANTS_QUICK=N` keeps the
first N items of each part of the corpus, to try the harness.

`make check` holds the mutants to the sources between those runs, as they
went stale unseen when nothing did: `compiler-mutants/prepare` applies every
mutant's edits, and `compiler-mutants/built-ID` builds each one, about 7
minutes of CPU in all. It says nothing of what catches them.

### The coverage guard

The level milestone, which `make check` runs, is a part of the level
campaign (*Levels*; the testing-time roadmap's D2 and M4); the coverage
guard (its D11 and M11) says whether that part still finds what the whole
finds, and fails when it finds less. It measures the level milestone
against the level campaign's tests of the tag `check`, the tests the
milestone is drawn from, with `bin/rune-test guard`
(`tests/runner/guard.sml`), of the milestone the tests it holds in every
window of the programs that rotate (its lists at the seeds 0 and 1, whose
windows do not meet, both), so that a figure does not move with the commit
that picks the window. The campaign's other tests, of the tag `nightly`
alone, the milestone can never hold: what only they reach would be a gap
by construction, which the milestone could not close and the guard would
never fail on, so their coverage is measured apart, weekly, as a figure of
the campaign alone (D11 as ruled on 2026-12-13):

* **coverage** (`guard coverage`): the C runtime's lines and branch arcs
  that the runs of `tests/lang`'s programs reach, each on a build of its
  way's VM with gcov's counters, and the compiler's positions, the entries
  of `bin/rune.rbc`'s line table (file, line and column) whose instructions
  the compiles run, on a VM that marks each instruction it runs
  (`RUNE_PCCOV`). Of `tests/lang`'s family (`compile/*`, `errors/*`,
  `lang/*` but the ways of the hosts' compilers, of native code, of other
  machines and of the sanitizer's VM, which run neither): the milestone
  set's tests, then the campaign level's others of `check`, so that the
  campaign's figure is the union; what that reaches goes to
  `build/guard/out/reached.txt`. The differential checks are left out, for
  their cost: the mutants below hold them. `make guard-vms` builds the VMs
  (`build/guard/VARIANT/runevm`, and `build/guard/pccov/runevm`); an exit
  by `_exit` keeps the counters (`-DRUNE_COV`, `runtime/sys/sys_posix.c`).
* **the campaign's other tests** (`guard coverage-nightly`, the weekly
  part's): the same measure of the campaign level's tests of the family
  that are not of `check` (the programs of `tests/lang/gc-nightly.txt` in
  the collector's twelve ways, `tests/lang` in the six stress ways), and
  what they reach beyond what its tests of `check` reached (by
  `reached.txt`), into `coverage-nightly.tsv` and `nightly-only.txt`: a
  figure of the campaign alone, which `guard check` reports and never
  judges.
* **mutants** (`guard mutants`): each mutant of the compiler (*Mutants of
  the compiler* above) that the campaign level kills, built as
  `compiler-mutants/built-ID` builds it, and run through the milestone
  set's own tests and judges: first the test that killed it last (the
  baseline's) and those the level names as its catchers
  (`tests/runner/levels.tsv`, `catch`), then the compiles, the default
  way, the other ways and the differential checks (`levels/*`, `units/*`,
  `units-stack/*`, `positions/*`), in batches, until a test fails that
  passes with the good compiler.
* **faults** (`guard faults`): each fault of `tests/guard/faults.tsv`, the
  faults of Rune a test found (the roadmap's E1 catalogue, with the tests
  that failed then by today's names), is caught by a set that holds one of
  its tests (of the campaign, its tests of `check`; a fault only its other
  tests catch is said); with `--replay`, a fault with a patch under
  `tests/guard/faults/` (its fix reverted on today's compiler, by hand
  where the code around it has changed, as it has for both) is built and
  run as a mutant, its own tests first.

Each runs the tests through the runner in a tree of its own under
`build/guard/trees` (links to this tree's files, its own `bin/` and
`tests/out`; `--work DIR` puts the trees, the runs and the compilers
elsewhere: two guard commands at once each need their own). The runs make
nothing (`--no-build`): a make in a tree of links would write through
them, with the tree's compiler, a mutant's among them. So the guard first
makes, in the tree it starts from, what the tests need (*What a test needs
made*), as the nightly's build does: a dry run, a make of what it says is
missing or out of date, and a dry run without building that must say
nothing is; and each file it puts in a tree of its own takes the time of
the file it stands for, so that make finds that tree as up to date as the
first. The figures go to `build/guard/out`, and `guard check` holds them
to the baseline,
`tests/guard/baseline.tsv` (kind, name, the milestone set's figure, the
campaign's, a tolerance, and the test that killed or caught it). It
fails where the milestone set kills a mutant or catches a fault no longer,
or reaches more of what the campaign's tests of `check` reach unreached
than the baseline says, beyond the tolerance (coverage moves with the code,
so the gap is held, not the count); a mutant that no longer builds is
reported, not measured (`compiler-mutants/built-ID` fails on it in the
tag `check`). A figure `-` in the baseline is to be measured: `guard check` says
so and does not judge it until `guard check --write` sets it.

The schedule (`.github/workflows/nightly.yml`, job `guard`, on the job
`build`'s tree and the VMs of `make guard-vms`, made there; *CI*): `make
guard` each night (coverage, the catalogue counted, the check), and `make
guard-weekly` (the mutants and the replays; the coverage of the campaign's
other tests, which CI leaves out, `GUARD_COVERAGE_NIGHTLY=no`, but on
Sundays and by hand; the check) on Sundays, on a night after the
compiler's sources changed, and when the workflow is started by hand; its
result is reported apart, as `measure`'s. A new fault
in the catalogue gets its line in `tests/guard/faults.tsv`, and a patch
where its fix reverts: the nightly count holds it from the next night, the
weekly replay from the next week.

The baseline (measured 2026-12-13, the level milestone in every window
against the campaign's tests of `check`): the milestone reaches all
12,849 runtime lines they reach (of 17,528 in the objects that ran),
11,812 of their 11,865 branch arcs (of 24,666; the 53 others are
`runtime/value.h`'s, 46, `runtime/prims.c`'s,
`runtime/register/jit/emit.c`'s and `runtime/register/fastprim.h`'s:
`build/guard/out/unreached.txt`) and all their 25,254 compiler positions
(of 39,943). The campaign's other tests
reach 14 lines and 25 arcs more, of its 12,863 and 11,890, and no position
(the rows `nightly`, `nightly-only.txt`): the collector's (`runtime/gc`:
`copy.c`, `chunk.c`, `segfit.c`, `compact.c`, `minor.c`; 3 arcs of
`value.h` and 1 of `sys_posix.c`), which the programs of
`tests/lang/gc-nightly.txt` reach in the collector's ways. Against the
whole campaign, before the ruling, the milestone's figures were the same,
its gap those 14 lines and 77 arcs. The tolerance of 5 lines and 5 arcs is
for another machine. It kills all
61 mutants the campaign kills (K01 and K02 by the catchers
`tests/runner/levels.tsv` names, `levels/pat.const_literals` and
`levels/rt.equality_work-limit`; S01 and S02 in the other ways), and by
their tests catches 37 of the 44 catalogued faults, as the campaign's tests
of `check` do: C16, G42, G44 and C22 only tests of the tag `nightly`
caught, the campaign's other tests (the whole campaign catches 41); T01
has no test of today, and C17's and G40's tests are in no level (of the
tags `test-win32-sdl-contract` and `test-rhc-mutants` alone). Replayed,
their fixes reverted, C17 fails
`lang/typecheck/mod.functor.functions_where` and G31
`compile/stack/exp.case_known_in_closure`. The first baseline, the same
day, held E2's set C3t to `make check`'s tests: 12,715 of 12,860 lines and
11,727 of 11,870 arcs (its gap `runtime/sys/sys_posix.c`, `runtime/prims.c`
and `runtime/value.h`'s arcs), the same positions and kills, 36 of 37
faults. The guard fails when the milestone loses a test that alone kills or
catches: in C3t without `lang/register/rt.tailcall_ref-given-on`, M14 lived
(`FAIL guard: mutant M14: the milestone set 0, the baseline 1`); in the
level without `make/check-docs-generated`, T02 and G02 are missed (`FAIL
guard: fault T02: the milestone set 0, the baseline 1`).

The gap grows without a test leaving the level: with the
ir-and-optimization roadmap the milestone missed 7 lines and 83 arcs of
what the campaign's tests of `check` reach, where it had missed a line and
52 arcs the night before. The compiler works out more of what a program
computes (no program of the milestone's ways of the stack VM called the
primitive of `Word.xorb`), the collector makes fewer minor collections in
a small heap, and new programs reach new lines in ways the milestone does
not hold. It was closed, on 2026-12-24, by 19 pairs of
`tests/runner/levels.tsv`, the cheapest that reach every line and arc of
`build/guard/out/unreached.txt`, 2 s of CPU in all, two of them of
`tests/lang/rt.int64_unknown-arguments.sml`: its operations on ints and
words are of numbers from refs, which no pass knows, and it reaches 46 of
the 49 arcs of a read of an object's kind in the register VM's loop, most
of the gap of the first baseline. The baseline allows no gap since, but its
tolerance of 5 lines and 5 arcs for another machine. The concurrent runtime
opened it again, by 124 lines and 124 arcs, most of them the primitives of
`Atomic` in C and in the JIT, the switch of `Fiber.yield` in compiled code
and the checks of a heap with fibers: `tests/lang`'s new programs were in
the level in too few ways. On 2026-12-31 22 pairs more, 4 s of CPU in all,
closed all of it but a line and four arcs. To find such pairs, run the campaign's
tests one at a time, each with a `GCOV_PREFIX` of its own on the VM
`build/guard/VARIANT/runevm`, and read which reach the missing lines.

What it costs, at `-j 6` on a 16-processor machine (2026-12-13, under a
load of 5 to 14 beside other jobs): the nightly part 3,522 CPU-s (808 s;
the milestone's 2,526 runs 1,520 CPU-s in 301 s, the campaign's 11,151
other runs of `check` 1,467 in 321 s, the rest the makes before them,
gcov's reading and the catalogue counted); the coverage of the campaign's
other tests, on Sundays, 5,193 CPU-s (908 s; their 2,538 runs, the
programs of `gc-nightly.txt` in 12 ways and `tests/lang`'s in the 6 stress
ways, and the 818 compiles they wait for: 3,361 runs, 5,108 CPU-s in 890
s). Against the whole campaign, before the ruling, the nightly part was
11,115 CPU-s (2,006 s, under a load of 8 to 17). The weekly part 2,872
CPU-s (2,871 s):
the mutants 2,772 (2,777 s, one after another, most at 15 to 35 s, their
build and the test that killed them last; M14 964 s), the replays 100 (94
s). A search that finds nothing, through every stage, took 3,111 CPU-s
(1,230 s). A 4-processor runner, at a CPU-second each and its processors
kept busy, takes the CPU-seconds over 4, and twice that for a slower
processor: the nightly part 15 to 29 minutes, under D11's 2 hours (by the
ratio of record, *CI*, about 3), and the weekly part, whose mutants are
built one at a time, about as long as here, and 22 to 43 minutes more on
Sundays, under D11's 6 hours; the job
`build` and `make guard-vms` not counted. A mutant whose program loops
costs the test's whole time (M14: 900 s).

The sets: `--milestone SET` (`GUARD_MILESTONE`, `level:milestone`) and
`--campaign SET` (`GUARD_CAMPAIGN`, `level:campaign`) are each `level:NAME`,
`tier:NAME` or `set:FILE`, a test's path a line (as `bin/rune-test --set
FILE` reads them), with the tests they wait for; of the campaign's, those
of the tag `check` are its part the nightly holds the milestone against,
and the others are `coverage-nightly`'s (`guard sets` counts each). A
change to the level
milestone (its rule, or `tests/runner/levels.tsv`) that lowers a figure of
the baseline says so in its commit and needs the owner's word: `guard
check --write` writes the baseline from what was measured, keeping the
tolerances, and the commit that lowers it names the figures.

### The checks of the cache

A hit claims that compiling the unit again would give the entry
([units.md](units.md), *Checking it*, and `tests/incremental/model.sml`). That
rests on a key covering what a compile reads, and the compiler's reads, spread
through every pass and table, and the key, kept by hand, are two pieces of code
that nothing ties together but tests. A scenario says what its author thought
of; when anyone looked, real holes appeared (build-system roadmap, E18). So each
premise has a check of its own, independent of the scenarios, in `make
test-incremental` and so in the tag `check`, as a scenario of
`bin/rune-incremental`:

| Check | What fails it | Where |
|---|---|---|
| The flags oracle, `flag-*` | an option or a `RUNE_` variable of the compiler's sources with no row saying whether it reaches a key; a row's claim not holding, each way: through a cache filled without the setting, a build with it against the same build without a cache, and the other way about, in exit status, bytes and text; and each setting of the language once more on a library's file (`flag-lib-*`): the library's unit compiled again where the setting reaches it (`--or-patterns`, `--no-unicode-lints` and the configuration's), and taken where it does not (`--default-type`, `--unicode`, `--allow-prim`, the input files') | `tests/runner/cacheflags.sml` |
| Fact edits, `fact-*` | an edit that flips one fact a fingerprint or the configuration holds, the value's name and type kept, compiling other units than the row says, or differing from a build without the cache | `tests/runner/cachefacts.sml` |
| Root blanking, `blank-*` | a root of `CompilerState` that changes what a compile makes when it goes back to its baseline, and that `tests/incremental/roots.tsv` does not say what covers | `tests/runner/cachechecks.sml`, `src/driver/cachecheck.sml` |
| Verification of all hits, `across-*`, S98 | `--verify-cache` finding that an entry taken across a unit that changed is not what compiling the unit gives | the same |
| Random edits, `@mutate-short`, `@mutate-verify-short` (4 steps and 1; `@mutate` and `@mutate-verify`, 30 and 12, nightly) | a warm build that disagrees with `--no-cache`, or that `--verify-cache` refuses; a build that fails whose plan `--verify-cache` refuses. Among the edits, a fixity directive changed, added, removed, made `nonfix` or put in a `local` that keeps it or drops it, so that the files after it parse another way, or not at all (`tests/incremental/fixity`) | `tests/runner/mutationchecks.sml`, `tests/runner/mutationproject.sml` |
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
build verified, a test each with its own cache (`cache-random/projects/NAME`;
`virtual`'s, whose steps cost three times the others', two of 75 steps, from
the seed and the next); ten steps of each of the four through one cache, from
one generator, each project's edits after the one before's, so that entries
of different projects sit side by side and their keys must not collide
(`cache-random/projects/shared`, from the seed plus two); and 12 of the
compiler's own sources, in the nightly tier; a change to a key runs it.
`RUNE_CACHE_SEED=N` draws other edits.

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
F15 to F18 take out of a value's fingerprint what a call of it does, the
body a client copies, how its worker takes its arguments and the constant it is
(ir-and-optimization M4 and M9: `fact-effects`, `fact-body`, `fact-worker`,
`fact-constant`, `fp-oracle`), and F19 and F20 the last two out of the hashes
that say them of a global by the unit or the body that names it, a unit's
identity and a kept body's hash: a client that has the value through another
unit's structure (`fact-reexport`, `fact-reexportworker`), or through the body
of a marked functor (`fact-inlfunctorconstant`), would be taken from the cache with
the old constant. The 13 that survived E18:

| Mutant | What it drops | Issue | What became of it |
|---|---|---:|---|
| F1 | `valFacts`: `Translate.primAliases` | | Harmless to a compile: a value bound to a primitive is a function that applies it, so `Expand.primGlobals`, which the fingerprint also hashes, says the same. `F14` drops both, with the body of the function that applies the primitive, which a client copies (since ir-and-optimization M9), and `fact-primfunction` and `fact-primdirect` catch it; since M5, `fp-oracle`, which changes the fact alone |
| F4 | `valFacts`: `Expand.primGlobals` | | `fact-primfunction`: the client reaches the function by a structure's other name, so that its usage is the structure; since ir-and-optimization M9 the hash of the function's body, which a client copies, says what it is too, and `fp-oracle` alone catches it |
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

`bin/rune-external regression DIR`, `benchmark [OPTIONS]`, `probe DIR...`,
`plconf [DIR]`, `scmconf [OPTIONS]`, and `clconf [OPTIONS]` run externally provisioned corpora. The regression route preserves expected
exception text and skips; benchmark mode retains prepare, explicit count
updates, data staging and VM options. Results use the common SML supervisor
and receipts, with original program verdict lines printed after collection.
The pinned MLton compiler scenario remains an explicit expensive command,
`bin/rune-incremental mlton CHECKOUT [OUT]`, with its memory availability guard.

**MLton made by Rune** (`mlton-made/O1` and `mlton-made/O2`, of the tag
`nightly` and so in the level campaign; `tests/runner/mltonmade.sml`):
MLton's compiler, 606 files that nobody wrote for Rune, compiled whole by
`bin/rune` at `-O1` and at `-O2`, the second with `--lint=2`, and each
compiler that comes out put to work. It type-checks `one.sml` without a
Basis Library, whose basis `-show-basis` prints, and compiles `hello.sml`
with MLton's own through all of its passes to assembly (`-stop g`); the
basis and the assembly's digest are held to those in
`tests/external/mlton-made`, and the basis and the assembly with its numbers
masked are also what a MLton that MLton built makes. No MLton, C compiler or
GMP is needed: what MLton would ask of its installation, a target's
description that its runtime writes on amd64-linux, is there too, in
`target`. It is the largest program of others' making that a test compiles
and runs, and has found what no other did: a call that lost an argument at
`-O1` (`dec.fun_alias-more-arguments`). It needs MLton's sources at
`5fe943391` in `MLTON_SOURCES`, or in the submodule `corpus/mlton/mlton`,
with the order of its files (`bin/rune-build setup-mlton DIR` makes both),
and is skipped where they are not. The first takes about 110 s of CPU and 7
GB, the second 400 s and 11 GB. A failure names its stage -- the sources,
the compile, the lint, the start, the basis, the run or the digest -- with
the first line of the error. By hand: `bin/rune-external mlton-made [--rune
FILE.rbc] [--lint N] [--out DIR] -O1`.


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
exclusive (`bin/rune-test run 'tag:measurement-runs'`) and stay outside every level.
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
`low-level/basic` preserves VM refusals and the original heap test, and
`low-level/basic/environ` checks that a VM reads its environment whole: a
child given 20 KiB and a marker after them sees both in
`Posix.ProcEnv.environ`, and so does the child it starts with
`Children.exec`, as the runner starts its tests;
`low-level/hygiene-basis-constants` checks a copy of the Basis Library
without its `_overload` lines, as a host reads it (`docs/building.md`,
*Portability rules*), and that a constant put into `BinIO` there is seen;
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
