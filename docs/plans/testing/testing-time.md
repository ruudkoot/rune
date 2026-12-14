# Roadmap: less time testing, no less found

**Rune's tests take longer each week, and the time goes to few of them** (the figures are the experiments', marked
there).
- **`make check` is 33,072 tests and 48,741 CPU-s** on this machine: 56 minutes at `-j 15` when it is quiet, near three
  hours when it is shared. On a CI runner the same tier is 10,177 to 11,061 CPU-s, and the pull-request check has taken
  up to 163 of the 180 minutes it is allowed.
- **The nightly passes GitHub's six-hour limit:** five of the fifteen runs since the haskell98 merge were killed.
- **902 tests of 10 s or more are 57 % of the check tier's CPU;** the 30,000 under 3 s are 22 %.
- **`make check` needs the four non-Rune hosts:** 6,890 of its tests, 18 % of its CPU, and 19 host binaries built before
  its first test. Every host fault of the last two months was SML/NJ's, and none was a regression of Rune's.
- **Selecting by what changed does not work today:** a path no glob covers selects every test, and 40 of 60 recent
  commits ran everything.

**What it plans** (the figures are the experiments', marked there):
- **The nightly back under six hours first** (M1, D8): its overruns have cheap causes, the measurement harnesses run
  as tests, six tests pass by timing out, the runner uses two of four processors and keeps no history; fixed, about
  3.5 h on one job.
- **Components and suites** (M3, D2): a map of every path to a component, kept in the tree and checked, so that a
  change selects its components' suites; libraries' users derived from the build files.
- **Three levels** (M4, D1, D4, D5): `milestone`, at most fifteen minutes with this machine to itself, which
  `make check` runs; `campaign`, everything Rune's own suites hold, at a campaign's close and on pull requests;
  `nightly`, that plus every host, the mutants and the measurements. Selection by component narrows any level.
- **The hosts out of the default** (M6, D6): `make`, `make check` and the campaign level need no non-Rune host; each
  host is a suite run per host each night and at each close, as the owner decided; their outputs cached (M5).
- **The slow tests made cheaper** (M7, D10), and limits per level that the runner reports (M2).
- **The runner builds what a test needs, or refuses** (M8, D9); `check-tools` and the make steps inside the runner go.
- **CI built once and fanned out** (M9, D8): per component and per host at night, the campaign level on pull requests.
- **A guard** (M11, D11): the compiler mutants and the catalogue of real faults as the bar, runtime and compiler
  coverage as a floor, re-measured on a schedule, so the milestone level cannot lose what it finds without the
  owner's word.
- **Every doc, instruction and memory changed with the behaviour** (M10, D12).

**It objects to the brief in ten places** (*What the brief gets wrong*), and the experiments overturned two of the
plan's own ideas: reusing results by content saves almost nothing across commits, and of the 4.1-fold growth of the
check tier's CPU only 2.4-fold was the tests; the rest was this machine's load.

Writing it found 26 defects (*Appendix: defects*), among them six tests that pass by timing out, a tree built by `make`
alone that fails the tests of the 12 ways on variant VMs (492 in E4's sample) for want of VMs it never built, and a
runtime that rebuilds in full at every commit because every object depends on the version header.

It was written on 2026-12-06 against master `778e32b691`, on branch `testing-time`. The owner decided all twelve
decisions as recommended on 2026-12-12, and its implementation started that day, on master `9efdc7cf11` (*Amended while
implementing*).

What it rests on:
- **The code and the data on disk:** a reading of the runner, the inventory, the Makefile and the workflows (*Where we
  are*), and the events of two full checks and fifteen nightlies.
- **Seven experiments and a survey** (*The experiments*): where the time goes and what has ever caught a fault (E1);
  how much a cheaper set finds (E2); which ways and programs add coverage (E3); reusing results (E4); Rune without
  its hosts (E5); every test of 30 s or more (E6); the CI shape (E7); what GHC, LLVM, Rust, OCaml, Bazel and the SML
  systems do (S).
- **Throwaway prototypes,** kept as patches (*Appendix: prototypes*).

## Status

Written 2026-12-06 against master `778e32b691`, on branch `testing-time`. Rebased onto master `9efdc7cf11` (PR #101)
and decided by the owner on 2026-12-12: every decision as recommended. Implemented on `testing-time`: each milestone
was merged there from its own branch, and the branch waits for the owner's merge into master.

| Milestone | Decision | State |
|---|---|---|
| M0b. Master's check made green | none | done, `884034fc44` |
| M1. The nightly under six hours | D8, D10 | done, `df648a864e` and `4a8bbc626c`; on CI 5 h 28 in one job, then replaced by M9's fan-out |
| M2. Measurement in the runner | D10, D1 | done, `a36ed07720` |
| M3. Components and suites | D2 | done, `876d27e5b3` |
| M4. The levels | D1, D4, D5, D9 | done, `bc3e26d2f9`; `make check` passes; at this campaign's cap of 12 CPUs it took 21.9 min, 13 to 16 min with 16 CPUs [estimate]; the owner accepted that timing |
| M5. The hosts' outputs cached | D3, D6 | done, `f112da6437`; a second Poly/ML run took 78 % less of the host's CPU, with the same verdicts; on CI the second night reused all 3,033 outputs kept, and the host tests took 95 % less CPU (run 49185026867) |
| M6. The hosts out of the default | D6 | done, `cc2c6dbef5`; with the hosts hidden, `make`, `make check` and the campaign pass but for failures explained and fixed since |
| M7. Slow tests | D10, D4 | done, `e5b2343809`; `quick` within its budget, `634ce5c1f7` and `7973fadde2` |
| M8. Make to the runner | D9 | done, `b508105f59`; in a tree built by `make` alone the milestone passed but for one test's needs, fixed in `b9def195d8` |
| M9. CI | D7, D8, D5 | done: the runner's and CI's side `902e28f50b` and `bffcdccc54`; a job per host `24db4ee7f7`, and its first nights' fixes `dc08e3fa0e`. On CI the check passes in 47 min to 1 h 13; the nightly passes every job in 1 h 29 to 2 h 04 (runs 49175414492 and 49185026867) |
| M10. Docs, instructions and memory | D12 | done, `d105f5a84a`, `01dd99c950` and `182e6eb2bd`; the agents' memory and the cloud session hook wait for the owner's merge |
| M11. The coverage guard | D11 | done, `634ce5c1f7`; D11's split ruled and done, `e1b6f611bb`; passes on CI |

**Open with the owner.** None blocks the merge:
- the merge of `testing-time` into master, by pull request;
- the agents' memory, rewritten at that merge, and the cloud session hook (M10 in *What the implementation changed
  in the plan*);
- the lead's ruling under D11, which splits the coverage guard (M11, ibid.);
- the lead's ruling that `cross` runs in a job of its own beside the hosts' jobs (M9's host side, ibid.);
- whether CI should also run the `hs` corpus, the FFI portability tests (*The first runs on GitHub*) and the
  Windows tests (defect 48).

The owner accepted the milestone's timing and runs the 15-minute run on the whole machine; SML/NJ's archives get no
second source (2026-12-14).

The lead starts the workflow runs on the branch (the owner, 2026-12-12).

## Amended while implementing

**The owner decided all twelve decisions as recommended** (2026-12-12). For D6, that means stage 0's pin moves from
the v0.1 release to v0.3. The same day the owner also set the following:
- CI runs the runner at `-j 2`; the nightly at `-j 4` is dropped (M1, D8);
- the lead may start the workflows on the branch `testing-time`, pushed after each milestone that passes the local
  check (never master);
- the campaign's worktrees and its CPU slice are removed once the implementation is done.

### Master after PR #101

Master moved from `778e32b691` to `9efdc7cf11` before the implementation started, and this roadmap was rebased onto
it. PR #101 added Scheme (`rscheme`), Prolog (`rprolog`) and about 23 libraries, each with its suites.
- **A full check of `9efdc7cf11` on this machine** gave 34,392 tests and 77,064 CPU-s at `-j 8` [counted; timed, load
  about 15]: 23 FAIL and 1 TIMEOUT. The tiers held quick 3,656, check 34,393 and nightly 30,182 tests [counted].
- **PR #101's suites are about 15,300 CPU-s of that** [counted]: scm 7,957, pl 702 and the new `lib/*` 6,636. 46 of
  their tests take 60 s or more.
- **CI's check of master (run 48983545705)** gave 34,392 tests at `-j 2` and 13,315 CPU-s: 32 FAIL and 15 ERROR
  [counted]. All are fixed, or moved to the nightly host suites (M0b below).
- **New outside oracles are hosts in D6's sense.** They are swipl, gprolog, guile, chezscheme, plt-r5rs, plt-r6rs and
  chibi-scheme, and Python with pillow, lcms2, imagemagick and matplotlib. Their tests are tagged `host:NAME` and run
  in the nightly host suites; `.github/workflows/nightly.yml` installs them.
- **New components:** rprolog, rscheme and the new libraries; `tests/runner/components.tsv` has 84.

### M0b. Master's check made green (`884034fc44`)

This milestone was not in the roadmap. It fixes every failure of run 48983545705 and of the local baseline:
- **The runner's hand-listed compiles of `color.sml`** list `jsonemit.sml`, which PR #101 made `color.sml` use.
- **json's newly required libraries are provided:**
  - the installed runedoc has their pages, since json's signatures use their names;
  - the check of `build-list-closure` counts what precedes json, which now requires four libraries;
  - the foreign generator's marshalling checks are compiled with `lib/binary`.
- **The Scheme library's build file is renamed:** its old name made its directory a library that others reached into.
- **The inventories are complete:**
  - the migration ledger holds PR #101's eight scripts (one ported, the duplicates retired);
  - the host and library counts include the new programs.
- **Two tests write their temporary files with `tmpName`,** not in `/tmp/opencode`, which CI does not have.
- **The REPL protocol test expects json's new message** for a request cut off after a colon.
- **The tests that compare with other Prologs, Schemes and Python move** to the nightly host suites above, and
  `levels.tsv` is written anew without them.

It also fixes three hazards that the implementation hit:
- **No arguments ran everything.** `bin/rune-test` with no arguments, or with an option it does not know, ran all
  66,000 tests without a cap. Now the runner refuses an unknown option, prints its usage for no arguments (exit 2),
  and runs nothing for `--help`.
- **Read-only runs crashed the prune.** The runner now makes a read-only run's tree writable before pruning it.
- **`lib/opentype/diff_oracles` depends on the fonts the machine has installed** and is not changed. It moves to a
  host suite in M6.

### The first runs on GitHub

The lead started these runs on the branch `testing-time` (the owner, 2026-12-12). Times are from the runs' jobs [timed].

**The nightly.**
- **In M1's shape, one job** (run 49044353196, `3c4c2b614a`):
  - the nightly job took 5 h 28: 30,338 tests, 19,001 s of wall, 36,659 CPU-s at `-j 2`;
  - that is under the 6-hour limit, but well over the 3.53 h predicted;
  - 11 tests failed, all of them hosts' tests, fixed after PR #101 (`b10169b16b`);
  - the compiler mutants took 1 h 50 and `measure` 1 h 14.

  M9's fan-out replaced this shape, so M1's prediction was not pursued.
- **In M9's shape** (run 49080163957, `d09f4982d8`): 1 h 53 from dispatch to report.
  - build 8 min;
  - Rune's six groups 18-63 min;
  - the compiler mutants 33-59 min;
  - `measure` 1 h 24;
  - the hosts' two jobs 1 h 17 and 1 h 44. The longer ran 6,081 tests in 6,153 s of wall and 10,102 CPU-s at
    `-j 2`.

  The hosts set the time, not `measure` as M9 predicted (1.6 h). M6's job per host splits them.
- **The first to pass every job** (run 49092946586, `bffcdccc54`): 1 h 35.
  - build 10 min;
  - `measure` 1 h 25 sets the time, as M9 predicted;
  - the hosts' two jobs 1 h 07 and 1 h 12;
  - Rune's six groups 20-60 min, the compiler mutants 32-62 min, the guard 43 min (before D11's ruling below).
- **With the guard's split and M10's first part** (run 49101801575, `d105f5a84a`): passed in 1 h 25. The longest
  jobs were the hosts' longer job and rhc's first shard, 1 h 16 each.
- **With a job per host** (run 49151800718, `366346655b`, every cache empty): 2 h 06.
  - build 7 min; Rune's six groups, the compiler mutants, the guard and `sdl` passed;
  - `cross` built every host, SML/NJ 2026.2's LLVM among them, and passed in 1 h 11; Poly/ML took 9 min, MLton
    25 min, MLKit 49 min;
  - `measure` set the time at 1 h 59; its 241 tests took 1.77 times the CPU of the night before (below);
  - five jobs failed, each in what the job per host changed (below).
- **With those fixes** (run 49166936118, `836e4c2c67`): 1 h 20. Every job passed but `cross`, which SML/NJ's
  server did not answer (below). `measure` took 1 h 07, and the hosts' jobs 12 min (Poly/ML) to 1 h 12 (SML/NJ 2026.2,
  which built its LLVM).
- **With M5 and the archives' cache** (run 49175414492, `dc08e3fa0e`, the hosts' caches empty again): every job
  passed, in 1 h 29. MLKit took 1 h 09, `cross` 1 h 02 and `measure` 1 h 23.
- **The next night** (run 49185026867, the same commit): every job passed, in 2 h 04, of which `measure` took 1 h 58
  on a slow runner (below).
  - Every output kept the night before was reused, 3,033 of them, and none was refused. The host tests took 737
    CPU-s, against 14,945 [counted]:

    | Host | Outputs reused | Host tests' CPU-s, first night | Next night | Job, first night | Next night |
    |---|---|---|---|---|---|
    | MLKit | 508 (11 ran, explained by `HOST-FLAKY`) | 6,836 | 369 | 69 min | 13 min |
    | MLton | 519 | 4,298 | 63 | 43 min | 6 min |
    | SML/NJ 2026.2 | 518 (1 ran) | 1,985 | 86 | 53 min | 6 min |
    | SML/NJ 110.99.9, 32-bit | 452 (1 ran) | 802 | 109 | 12 min | 6 min |
    | SML/NJ 110.99.9 | 518 (1 ran) | 649 | 58 | 10 min | 4 min |
    | Poly/ML | 518 | 375 | 52 | 8 min | 4 min |

  - The first night also built the hosts from their archives, so its jobs' times overstate M5's share; the CPU of the
    host tests is M5's alone. `cross` took 27 min with its cache warm.

**The pull-request check.**
- **In M9's shape** (run 49080161550, `d09f4982d8`): build 13 min, then 8 shards of 26-41 min.
  - It took 1 h 12 from dispatch to the summary, because two shards waited 12 and 22 min for a runner while the
    nightly's jobs ran.
  - Without that wait, about 55 min [estimate], against the 0.74 h predicted.
- **With the fixes below** (run 49092944213, `bffcdccc54`): passed. Build 12 min, shards 28-42 min.
  - 1 h 11 in all, of which two shards waited 18 and 22 min for a runner beside a nightly.
  - Alone, about 54 min [estimate].
- **Again** (run 49101799370, `d105f5a84a`): passed in 1 h 11, with two shards queued 17-20 min.
- **With no shard waiting** (run 49151798146, `366346655b`): passed in 47 min. Build 7 min, shards 28-40 min.
- **Beside a nightly** (runs 49166933221 and 49185030519): passed in 1 h 13 and in 56 min, with shards waiting for a
  runner for up to half an hour.
**What failed, and the fixes** (`bffcdccc54`, `454b0756ba`):
- **19 `budgets/*` tests**, 7 times over their instruction budgets; the nightly's "rest" group failed the same way.
  - The cause: the compiler's memo of the library sources keeps each file's device, inode, size, mtime and ctime
    (`lib/compiler/driver/unitstore.sml:490`). Unpacking the build's artefact changes the device, the inode and the
    ctime. So every compile in a test job hashed every library source again: 15.1 M instructions for
    `compile-hello`, against 1.8 M.
  - The fix: the jobs that unpack the artefact run `make basis-cache-stats` (16 s), which takes the frozen layer's
    stats again without rebuilding it (defect 43).
- **`make/test-lsp-scale` and `make/test-lsp-scale-oracle`** each emptied and remade `build/lsp/scale/store`, and
  they ran at once. Both are now in the pool `lsp-scale` (defect 44).
- **`ffi/generator/safe-asan`** ran two sanitizer VMs it did not declare. The runner reported the missing file as
  status 126 (`runtime/sys/sys_posix.c:668`). The VMs are now the test's needs (defect 45).
- **The guard** failed at once, for two reasons:
  - its options take `-j 4`, not `-j4`;
  - its deeper clone (`fetch-depth: 200`) gave a 9-digit short hash, so `build/config.sml` changed and the job
    rebuilt everything. The version is now 10 digits of the hash at any depth (`scripts/gen-version.sh:43`,
    defect 46).
- **`matrix/xc1-smlnj-legacy/compare/real`** gave `Real.toLargeInt` of 2^1000 wrong under SML/NJ 110.99.9, which no
  earlier run did. It is that host's known loss of a real in a garbage collection
  (`docs/bugreport/smlnj/GC/real-corrupted-on-64-bit/BUGREPORT.md`):
  - the Basis and its tests are identical in the run that passed;
  - SML/NJ 2026.2 and the 32-bit build pass;
  - repeated 3,000 times on one image, the check was wrong 141 to 148 times with a 256 KB allocation area, and never
    on SML/NJ 2026.2 [counted].

  It is now a `HOST-FLAKY` row in `tests/basis/deviations.txt`, with that evidence. The one retry that M9 gives a
  host's test does not help here: it retries the comparison, not the run that lost the real (defect 47).
- **Shard 7's 2,911 SKIPs are by design.** 2,893 of them are `windows/*` tests, which need Windows. A few more tests
  never ran in CI:
  - about 190 `hs` corpus tests, which need the corpus trees;
  - 3 FFI portability tests, which need libffi's cross builds.

  Running either in CI would be new coverage, not a fix, and is left out.

**The runners differ.** The same tests took different CPU on different nights, as the median ratio of each test's
CPU to the night before shows (run 49151800718 against 49101801575, tests over 5 s) [counted]:
- `measure` 1.77 (from 1.72 to 1.84 for nine tests in ten);
- Rune's `lang` group 1.23;
- rhc's first shard 0.62.

Within a job the ratio is nearly the same for every test, and between jobs it goes both ways, which a change of
code would not do: the jobs ran on machines of different speeds. So a figure from one CI job carries a spread of
about three times; the CPU of record and the budgets are taken on this machine for that reason.

**What failed on the first nights of a job per host, and the fixes** (`dc08e3fa0e`):
- **`hosts (smlnj32)`, 631 ERROR, and `hosts (smlnj-legacy)`'s install scenario.**
  - SML/NJ 110.99.9's four builds waited on each other across both widths, by order-only prerequisites: CM keeps
    the 64-bit and 32-bit builds in the same `.cm` directories.
  - make makes a missing order-only prerequisite, so in a job with one width the other width's build was tried,
    failed its doctor, and took its dependants with it.
  - Now the chain goes only through a width whose `ml-build` is installed; with both, it is as before (defect 50).
- **`oracles`: `lib/svg/diff_oracles`, on its first run in CI.**
  - On Java before 19 a curve's bounds take in its control points (JDK-8176501). The runner's `java` is Temurin 17,
    so Batik's bounds were wider than `SvgEdit.bounds`, which are the curve's.
  - The capability `batik` now asks for Java 19 or later, and the job makes apt's OpenJDK 21 the default
    (defect 51). It passed on the next night.
- **`hosts (smlnj-dev)`, then `cross`: SML/NJ's server did not answer the runners.**
  - smlnj.org did not answer for 9 minutes one night; the next night neither name answered for 8 minutes. It
    answered from this machine both times.
  - The two names are one machine (128.135.56.139), so trying the other name does not help when the machine is
    down, and no copy of the archives exists on GitHub.
  - So the archives are now kept in `<prefix>/src` and fetched once. A job of their own caches them under a key of
    the pins alone, and the hosts' jobs build from them where their own caches miss. A change to
    `fetch-hosts.sh` then rebuilds the hosts with no fetch (defect 52).
  - An installed host fetches nothing: before, the smlnj-legacy and smlnj32 jobs fetched `config.tgz` every night,
    whatever their caches held.
  - A machine is given up after four failed connects in a row, at 30 s each.
- **The hosts' caches were saved only when their job passed** (`actions/cache`). The smlnj32 and smlnj-legacy jobs
  installed their hosts and cached nothing. They are now saved once `make hosts` has installed them (defect 53).
- **`hosts (mlkit)`, 2 ERROR: "make could not make `bin/runeffi`".**
  - `bin/runeffi` was up to date. The runner read what make made from make's output.
  - At `-j 2` its mark for `bin/runeffi` came in the middle of one of MLKit's progress lines, which MLKit writes in
    pieces, so the mark did not begin a line.
  - The runner now reads the targets made from a file of their own. Its make runs with `--output-sync=target
    --trace` (GNU make 4.3 is required already).
  - A failed make is reported by make's own errors, each after its recipe's output, not by the log's last lines.
    Twice those lines had been another target's (defect 54; test `runner/make-report`).
- **The host jobs keep `make.log` and the files a failing test's reason names**, so that their next failure
  explains itself.

### What the implementation changed in the plan

- **M1.**
  - **Defect 9 was half right:** `check.yml` uploaded its events, but only on failure and for 7 days. They are now
    uploaded always.
  - **E6's 1,271 s for `hs/snapshot/lang/4-of-8` was a CI time, set against a local 383.8 s.** At CI's speed the fixed
    test takes about 66 s, as its siblings do.
  - **Only two of the four Poly/ML tests hang.** They are skipped as `HOST-HANG`, a new category of deviation, which
    the Basis annotations read.
  - **The runners have no `perf`,** so in CI the judges save only the census runs.
  - **The predicted nightly at `-j 2` is 3.53 h** with set-up, and the `measure` job 1.49 h [estimate; E7 3.55 h].
- **M2.** `bin/rune-test stats` gives E1's per-suite CPU exactly, and `bin/rune-test slow --over 30` gives E6's 167 tests
  [counted].
- **M3.**
  - There are 84 components.
  - E1's 60 commits, replayed with `--changed` and rename rules, select a median of 13.7 % of the check tier's CPU on
    branch commits. No branch commit selects everything [counted].
  - **A change to `lib/json` no longer selects the compiler,** because `rune.build` no longer reaches json. It selects
    json's suites and those of every build that reaches json. Done-when's third item is read that way.
  - A library's users are read from whole plans (`bin/rune --plan` of every `*.build`).
- **M7.**
  - **It saves about 9,780 CPU-s on E6's families, and about 5,900 on PR #101's suites** [counted, against the
    baseline above].
  - **New cheap forms:** `@short`, `@interp` and `@compiles`.
  - **The LSP oracle walk is in 8 parts** (`lsp-oracle/walk/*`), not 18: 15 scenarios and the cold start. Each part
    takes 2-3.2 GB.
  - **E6's saving on levels and units is 172 CPU-s, not 850.** The compiles are the cost, not the runs.
  - **Wholes moved to the nightly** carry the tags `nightly` and `campaign-only`.
- **M8.**
  - **`make` alone does not build `bin/rune-test`,** and `all` stays without it. `make check` builds it, and an agent
    who calls the runner directly runs `make bin/rune-test` once. The first done-when item reads "in a tree built by
    `make` and `make bin/rune-test`".
  - **A new commit recompiles only `prims.o` of the runtime's library,** not two objects. Each VM still compiles
    `runtime/main.c` with its loop sources in one `cc`. `build/config.sml` changes with every commit, so the compiler's
    bytecode rebuilds anyway; defect 21 is halved, not gone.
  - **The LSP oracle's make steps** (walk, focus, store) are M7's parts.
  - **M8 does not address defect 7** (`oracle-corpora` asks 16,000 MB); it stays open.
  - **What `check-tools` built and no test needed** is now a test each, `built/NAME`, so that `make check` still builds
    it: `bin/rune-build.rbc`, `bin/rune-lsp-contexts.rbc`, `bin/runevm-jit`, `bin/runevm-opt`, `build/bench-counts.rbc`.
  - **`isa/mlton` is nightly only,** a host's test; `isa/rune` keeps fault G08 in the milestone level.
  - **Defect 33 is not small:** every edit of the Makefile rebuilds `bin/rune-build`, which rewrites the GMP
    configuration and makes every VM stale (`Makefile:228`, `:253`, `tools/builder/gmp-config.sml:68`). An order-only
    prerequisite loses the recipe's changes, and writing only on change reruns the configure probe at every `make`;
    a stamp needs the builder and the Makefile both. Left open.
  - **The levels after M8, quick's budget and the partial campaign record** (`d105f5a84a`) [estimate,
    `bin/rune-test levels`]:

    | Level | Tests | CPU-s |
    |---|---|---|
    | quick | 1,296 | 684 |
    | milestone | 12,646 | 11,296 (the costliest rotation 11,483 of 11,500) |
    | campaign | 49,502 | 116,169 |
    | nightly | 62,650 | 178,358 |

    The campaign and nightly rose from M8's 70,247 and 91,583 CPU-s when M9 put them in local units (below).
- **M4 came before M8.** `make check` is the milestone level and still builds `check-tools` first, until M8 and M6 take
  the host builds out.
  - **The base threshold is 4 s, not 10 s.** PR #101 put the 10-second base over the budget.
  - **A test's cost counts the tests it runs `after`.**
  - **The CPU of record is kept in `tests/runner/levels.tsv`**, written by `bin/rune-test levels --write RUN`.
  - **`--level check` selects `campaign` or `check` for one release.** `--seed` picks the rotation.
  - **The predicted levels** are milestone 12,604 tests and 11,222 CPU-s (budget 11,500), campaign 70,187 CPU-s and
    nightly 91,523 CPU-s [estimate].
  - **The milestone set's scores at M4:** 35 of 36 catalogued faults (it misses G31), 61 of 68 compiler mutants, 55 of
    55 cache mutants and 49 of 52 rhc mutants [counted]. The guard's catalogue and figures replace the first two
    (M11 below); the cache and rhc counts stand.
  - **The pull-request check runs the milestone level** until M9 fans the campaign out.
  - **The first `make check` at the milestone level** (`884034fc44`, `-j 12`, in a CPU slice shared with two agents'
    runs) passed all 12,609 tests in 1,936 s of wall and 14,205 CPU-s, 61 % of 12 processors [timed, load 7-16]. Its
    critical path is 316 s (`scm/unit/lower`). The 15-minute run with the machine to itself waits until no agent is
    running, at the end of the implementation.
- **M9, the runner and CI side.**
  - **The pull-request check builds once and runs the campaign level in 8 shards** at `-j 2` (`--shard I/8`, by the
    CPU of record), with `--no-build`, so a missed artefact fails loudly instead of being built on 8 runners. The build
    job asks the runner (`--dry-run`) what the campaign's tests need and makes it, since `check-tools` misses 15 such
    targets. It packs what it built by time. Predicted about 0.74 h with set-up, against E7's 0.66-0.92 h [estimate].
  - **The nightly fans out:**
    - six groups of Rune's own suites (rhc in two shards, the compiler, lang and the runtime, the tools, the rest);
    - the hosts in two jobs until M6 gives each host its own;
    - the compiler mutants in 4 shards;
    - sdl and `measure` on the build's artefact.
    The report fails only for Rune's own jobs. Predicted about 1.6 h, set by `measure`, no longer by the mutants (E7:
    1.88 h) [estimate].
  - **The flakes (D7 B):** every host test is tagged `flaky` (one retry) by `Levels.tag`, not in the inventory as M9's
    *Touches* has it; Rune's own tests never are. A known host failure goes into `tests/runner/quarantine.txt` with an
    end date.
  - **The levels' nightly CPU was in CI's units.** E1's nightly medians are CI CPU, and M4 used them as local CPU. They
    are now divided by 0.2026, the ratio of check.yml's CPU to a local check's, so the campaign is about 115,000 local
    CPU-s (about 23,300 on CI), against D5's "about 100,000" [estimate]. `levels.tsv` gained `cpu` lines for 2,221
    tests of 10 s or more, so that the shards balance (0.0 % over the mean at 8).
  - **`matrix/report` joins about 6,000 host tests into one unit** through `after`, so `--shard` cannot balance the
    hosts: M6's per-host jobs must split it.
- **`quick` under its budget** (B): at most 5 CPU-s per test, and one smoke test per library (`tests/lib/quick.txt`, 34
  libraries); rhc's round trips left `quick` and stay in the check tier; no test left the check tier. 1,297 tests and
  807 CPU-s, 136 s of wall at `-j 12` [timed, load 11-22], against 3,663 tests and 9,714 CPU-s before. The minute of
  wall is not shown on a loaded machine; the stack compiles (351 CPU-s) are most of it.
  - After the merge, `Levels.tag` also tags as `quick` what quick tests wait for, so the level counts the compiles
    it runs. That gives 1,296 tests and 683.6 CPU-s predicted. Measured at `7973fadde2`: 742 CPU-s and 100 s of wall
    at `-j 8` [timed, in a slice shared with another run].
- **The timing history** (`build/test-history.tsv`) keeps a fifth field, the last 5 verdicts. A test counts as shaky
  only if it flipped within those 5 runs (`History.shaky`), and informed selection uses that.
- **M11, the guard** (B):
  - **It is SML, not Python,** because the migration ledger allows no new Python. `bin/rune-test guard
    coverage|mutants|faults|check|sets` (`tests/runner/guard.sml`).
  - **It runs every measurement in a link tree of its own,** with gcov builds of the six VMs (`make guard-vms`).
    The runtime's changes, the counters dumped at exit (defect 23) and the compiler's positions, are behind `#ifdef`.
  - **`make guard` is the nightly part, `make guard-weekly` the weekly one:** about 4,510 and 13,538 CPU-s here, so
    about 20-40 minutes and 1-2 hours on a runner, within D11's 2 and 6 hours [estimate].
  - **`tests/guard/faults.tsv` holds 44 catalogued faults,** with patches for G31 (a clean revert) and C17 (ported by
    hand).
  - **E2's counts were lower bounds.** `bin/rune-stack` names the tree's `bin/rune` by its absolute path, so in E2's
    mutant trees the stack compiles ran the good compiler (defect 37). With the guard's own `rune-stack`:
    - the milestone set catches G31's and C17's real replays, which E2 counted as missed;
    - K01, never measured by E2, is killed.
  - **Both demonstrations fail the guard,** as they should. One takes M14's only killer out of the set; the other takes
    out the only test of faults T02 and G02.
  - **The milestone set's scores** (`tests/guard/baseline.tsv`) [counted]:
    - runtime lines: 12,849 against the campaign's 12,863, of 17,528;
    - runtime arcs: 11,812 against 11,889, of 24,666;
    - compiler positions: 25,254 against 25,254, of 39,943;
    - compiler mutants: 61 of the 61 that the campaign kills. Of the 68 listed, E09, E11, T10, M17, M19, L10 and R05
      are killed by neither level;
    - catalogued faults: 37 of 44, against the campaign's 41. T01 has no test, C17's one test needs Windows' SDL
      contract, and G40's tests are tagged `test-rhc-mutants` alone: none of these is caught by either level. C16,
      G42, G44 and C22 have only nightly tests, so the milestone misses them;
    - replays: 2 of 2 (C17 and G31), by both levels.
  - **D11: the campaign holds the nightly's tests** (the lead's ruling under D11, 2026-12-13).
    - Of the campaign's 49,502 tests, 22,102 are tagged `nightly` and not `check`. The milestone is drawn from
      `check` alone, so it can hold none of them [counted].
    - The guard's gap therefore held, by construction, what only those tests reach: 14 runtime lines and 77 arcs
      (all in `runtime/gc`), and faults C16, G42, G44 and C22. The milestone could never close it, and the guard,
      which fails only when the gap grows, never failed on it.
    - Those tests cost 6,436 of the guard's 11,115 CPU-s a night [counted].

    The ruling has three parts:
    - the nightly guard holds the milestone to the campaign's tests tagged `check`, the pool it is drawn from;
    - `guard coverage-nightly`, in the weekly part (Sundays and runs started by hand), measures the nightly-only
      tests apart, as a figure of the campaign that is reported and not judged;
    - the gap now measures only the milestone's choice.

    Measured afterwards (`e1b6f611bb`, `-j 6`, load 5-14) [counted; timed]:
    - the nightly part takes 3,522 CPU-s, and `coverage-nightly` 5,193;
    - against the `check` tests, the milestone reaches every line (12,849) and 11,812 of 11,865 arcs. The 53 arcs it
      misses are in `runtime/value.h`, `prims.c` and the JIT;
    - the nightly-only tests reach 14 more lines and 25 more arcs, nearly all in the collector.
  - **In CI** (nightly 49101801575, started by hand, so the weekly part ran too), the guard took 41 min on a
    4-processor runner. It found 61 of 61 mutants killed, 37 of 44 faults caught and 110 figures, none below the
    baseline.
- **M10 in two parts.** The docs that M6 does not touch were swept first (`d105f5a84a`): AGENTS.md's table of what
  to run when, docs/testing.md, the Makefile's header, cloud/ENVIRONMENT.md and the READMEs. The hosts' parts follow
  M6.
  - The agents' memory is rewritten when the owner merges, not before, since agents on master follow the old
    procedure until then.
  - The cloud session hook was not read in this campaign. By cloud/SETUP.md, it restores all six hosts' cache and
    installs every host's packages, which after M6 should be opt-in. That is left to the owner.
- **M6 must tag every host `host:NAME`.** That includes the new oracles and the tests that skip in silence when a host
  is missing and so mix host and Rune checks in one test, which it splits:
  - `lib/opentype/diff_oracles`;
  - the svg `diff_oracles`;
  - `pl/repl/transcript`;
  - scm's `num_bv_uni`, `unit/expand` and `unit/library_r6rs`.
- **Still over 60 s in the check tier** [timed, load about 15]:

  | Test | CPU-s |
  |---|---|
  | `scm/r6rs/vm_equiv_io` | 333 |
  | `scm/r6rs/vm_equiv_data` | 201 |
  | `scm/r6rs/vm_equiv_num_bv_uni` | 194 |
  | `scm/unit/lower` | 193 |
  | `doc/figures-lifecycle` | 176 |
  | `scm/r6rs/core` | 102 |

  They stay in the campaign level; M7's rule applies to them.
- **`pl/ext`'s 30 s compile timeouts depend on the load.** They fail on a loaded machine.
- **M6 as built** (`cc2c6dbef5`):
  - Stage 0 is v0.3, run from its own directory `$(HOSTS_DIR)/rune-0.3`. `fetch-hosts` adds `rune-X.Y` and never
    repoints the link `rune`, which closes defect 40 by design.
  - `BOOTHOST=previous` is opt-in: D6 named the previous build as an option, and M6's text said it was reused.
  - `HOSTS` is now the list of hosts, and `HOSTS_DIR` the directory they install in. One variable did both.
  - `make -n`, `-q` and `-t` fetch nothing (`899280f559`). Defect 39's remaking stays: it is make's rule.
  - The host suites are tagged `host:NAME`: 14,713 tests, none of them in the quick, milestone or campaign level.
  - With the hosts hidden, the campaign ran 49,501 tests with no ERROR, in 101,265 CPU-s [timed, `-j 8`], against
    the levels' 116,000. Its 13 FAIL and 1 TIMEOUT were explained:
    - 8 were artefacts of the user namespace the run was in (setuid-root files under a root uid map), and they
      pass outside it;
    - 5 were Windows Basis tests: PR #101's `Shm`, fixed (below);
    - `cache-random/projects` was over its limit; it is split in five parts and a shared one.
  - Defect 34 is fixed (`70eb1bcf06`). A font of bitmaps alone has no outline, and `glyphOutline` raises
    `MissingRequiredTable`, as fontTools and FreeType refuse it.
  - The compiler's programs on the hosts get 1,200 s (`b6b2f5d80e`): MLKit's builds took 444-532 s alone and
    passed 600 s under load.
  - **Corrections to the plan.**
    - M6's Touches and size were low.
    - `hs`'s oracles (ghc, hugs, nhc98, mhs) are requirements of the campaign's machine, not host suites. D6 did
      not say so.
    - Other libraries' `diff_oracles` use outside tools without a capability: icc, exif, png, tiff, font, pdf,
      calendar (not planned).
    - Each new commit makes every host build stale, through the version: defect 21's other face.
- **M9's host side** (`24db4ee7f7`):
  - The nightly has a job per host (mlkit, mlton, polyml, smlnj-dev, smlnj-legacy, smlnj32), with `cross` and
    `oracles` beside them. Their selections together are `make check-hosts HOSTS=all`, 14,221 tests. 1,063 of
    Rune's own tests repeat in each host job, about 2 min each.
  - **The lead's ruling: `cross` runs in a job of its own beside the hosts' jobs,** not after them as M9 says. It
    builds the six compilers itself, so no artefact passes between jobs. Its 3-hour limit covers a night with
    every cache empty.
  - MLKit's pool is dropped for the matrix and for the lib-hosts tests built with regions. Three runs with and
    without it gave the same results and wrote nowhere outside their own directories. The builds without regions
    keep it: MLKit's release has no cache for them, and the first build writes MLKit's library.
  - Defect 47 is fixed (`ab2df7672e`). A host's Basis test with a failure that no deviation explains is collected
    again from its run, and is FLAKY where the second run explains everything.
  - `matrix/report/HOST` is made per host. Each host job's cache holds the release `rune-0.3`, which every make
    runs since M6. MLton builds at `-j1` in its jobs.
  - 1,561 host-tagged tests stay outside the nightly: `benchmark-checks/*/native-HOST` (1,501) and
    `benchmark-controller` (46), which belong to the benchmark tier; `host-laws` (12; 8 GiB and 12 hours); and
    the FFI's host projects for SDL and for Windows.
- **M5 as built** (`f112da6437`):
  - It is opt-in: `RUNE_HOST_OUTPUTS=DIR`, set in the nightly's host jobs. Two kinds of output are kept:
    - each `matrix/{native,xc1}-HOST/collect/TEST`'s record;
    - each `lib-hosts/HOST/LABEL`'s status, output and messages.
  - A verdict is never kept. On a hit the host does not run, and the judgement runs on the kept output: the
    comparisons, the deviations, the `accepts` rules and the `HOST-HANG` rules. A kept output that today's
    judgement fails is refused, and the host runs as on a first run.
  - **The key** is a SHA-256 of words and of files' bytes:
    - the host: its name, its pin in `fetch-hosts.sh`, its program and the program's real path, MLKit's library,
      and the version the host prints;
    - the matrix's harness: `MATRIX_DEPS`, read from the Makefile, the runner's files and the shared files of
      `tests/basis`;
    - for `xc1`, Rune's Basis by the bytes the host loads;
    - each test's own files and limits;
    - for a library test, every file of its directory, each path in the tree that a string of its source names,
      the reads listed for it, and `terminal.session`'s environment.

    Rune's compiler, its VM and the commit are not in it: a host's output does not depend on them.
    `deviations.txt` and the expected files are not in it either: they feed only the judgement.
  - **Never kept:** an unexplained first run, defect 47's second collect, a run that a `HOST-FLAKY` row explains,
    a time-out, and a hang.
  - **The key was checked by tracing** every library test on Poly/ML (`strace -f`, 61 tests) and the 55 Basis
    tests that touch files, natively and on `xc1` (227 runs).
    - Two tests read outside their first key: `compiler.api` read the installed libraries' `library.build` files,
      and `compiler.analysis` read `examples/virtual/table` and `lib/basis`.
    - Both are keyed now. `runner/host-adapter` holds every key to the trace: it fails with 38 lines on the first
      key.
  - **Measured** (Poly/ML, `-j 4`, 3,139 tests) [timed]:
    - a second run reused all 518 outputs, and its host tests took 78 % less CPU (1,359.9 to 297.4 CPU-s), with
      the same verdicts (3,046 PASS, 93 SKIP);
    - a changed pin, and a changed version printed, missed every entry;
    - a corrupted entry ran the host again.
  - **Predicted per host job on a night with nothing changed** [estimate]:

    | Job | Share of its time cached | Saved |
    |---|---|---|
    | MLKit | 88 % | ~38 of 55 min |
    | MLton | 90 % | ~22 of 35 min |
    | SML/NJ 2026.2 | 85 % | ~15 of 26 min |
    | SML/NJ 110.99.9, 32-bit | 72 % | ~7 of 15 min |
    | SML/NJ 110.99.9 | 69 % | ~6 of 15 min |
    | Poly/ML | 60 % | ~3 of 12 min |

    That is on an unchanged night; on an average night about three quarters of it, and about half on a night
    after master changed (E4.4's rates).
  - **Not cached:** `compile/HOST`, `errors/HOST` and `lang/host-HOST`, which change with the compiler; the
    prepares; the laws and the benchmarks, which are not nightly; the FFI's host builds; the outside oracles of the
    job `oracles`; and Rune's own configurations (D3 A).
  - **Corrections to the plan.**
    - Only outputs are kept, not compiled programs: the judgement needs nothing else.
    - An entry is per host and runner image, written once a night, not one per host.
    - E4.4's inputs missed what a library test reads outside its library (`language.c` reads
      `tests/ffi/preprocess.h`) and the environment.
    - M5's Touches is `tests/runner/hostoutputs.sml` (new), `matrix.sml`, `matrixsuite.sml`, `libhosts.sml`,
      `hosts.sml`, `matrixmodel.sml`, the Makefile, `components.tsv`, `nightly.yml` and the docs, not `lang.sml`
      and `oracles.sml`.
    - The size was about 750 lines, not 250.
  - After a night of hits, `test-history.tsv` holds the reused tests' short times. On a night they miss they are
    scheduled late, which costs wall time only.
- **M10's second part** (`01dd99c950`, `182e6eb2bd`):
  - It covers docs/testing.md's requirements and tiers and docs/building.md. That includes `make isa`, which builds
    `bin/runeisa.rbc` with Rune, not MLton.
  - It also covers the Makefile's header and its comments of what holds each target, cloud/SETUP.md,
    cloud/ENVIRONMENT.md, and the stale script names in READMEs.
  - The drafts of the agents' memory follow M6.
  - The cloud session hook is the owner's. By cloud/SETUP.md it should restore the SML hosts and install their
    packages only when asked, then run `make doctor SCOPE=all`, and install the oracles' packages the same way.
    Its comment "3. The host SML systems" is stale.
- **Two faults of the runtime were fixed while implementing:**
  - **Defect 31 bit.** `make check` at `cc2c6dbef5` failed `hs/hslint/faults`.
    - Under make the environment was 8,379 bytes, so the runner's `RHC_STORE=` fell past the 8 KiB cut.
    - rhc then kept stores beside the `tests/hs` programs and reused a unit it had not linted.
    - The buffers now grow (`c699f5bcb4`), on POSIX and Windows. That covers the environment, a group's members, a
      host's aliases and addresses, protocols and services.
    - The test `low-level/basic/environ` (milestone level, 0.8 s) passes a 20 KiB variable and a marker through
      `Posix.ProcEnv.environ` and `Children.exec`.
  - **PR #101's `Shm` faulted on Windows.** `sys_shm_load32` used `InterlockedCompareExchange`, a write, on a
    read-only view: exit 5, which is 0xC0000005 cut to 8 bits.
    - It is now an acquire load, as on POSIX (`b8b6aef068`). `windows/*/*/basis.*` pass, 489 of 489.
    - No workflow runs the Windows tests, so CI could not see it (defect 48).

## Found while writing this roadmap

Each item's figures are its experiment's, marked there.

- **The nightly's overruns are cheap to fix** (E7): measurement harnesses run as tests, six tests pass by timing out,
  the runner reads the load at start-up and takes 2 of 4 processors, and no history orders the work. Fixed on one job
  the nightly takes about 3.5 h. Defects 1-3, 10-12.
- **Selecting by change selects everything** (E1): a path no glob covers runs all 33,325 tests, and 40 of 60 sampled
  commits did. Defects 4, 5.
- **No regression in two months needed a host, and every host fault was SML/NJ's** (E1): 13 regressions, all caught
  by a test that needs no host; nine host faults, all SML/NJ.
- **tests/lang's 36 ways caught no regression** in the same two months (E1), and its cost is ten programs in twelve GC
  ways (81 % and 89 %); 16 of its 27 runtime ways reach no line or branch of the C runtime that the others do not (E3).
- **One test is the milestone budget** (E1): an LSP oracle, 890 s at `-j 16`, the critical path of the check tier;
  `make/test-lsp-protocol` is the only catch of one regression, at 411.5 CPU-s (E2).
- **A tree built by `make` alone fails tests instead of building or skipping** (E4): 492 tests of E4's sample, in the 12
  ways on variant VMs (gcbits, cards, escape), for want of VMs that only `check-tools` builds. Defect 15.
- **Every commit rebuilds the whole runtime** (E4): the version header is a dependency of every object, though two
  files include it. Defect 21.
- **Rune builds and tests without its hosts but for the host suites** (E5): `make` gives byte-identical bytecode with
  no host; Rune's runeisa and runeopt give the same output as MLton's. Defects 16-19.
- **Corrections to what the planning assumed:** the check tier's CPU grew 2.4 times in seven weeks on CI's runners, not
  4.1 (that was this machine's load, E1); the nightly's fixes give 3.5 h, not 2.5 h (E7); 167 check tests take 30 s or
  more in one run and 377 tests in some check or nightly run (227 of them in the check tier), not ~150 (E1, E6);
  tests/lang has 407 programs at `778e32b691`, against 401 in the run of 11-30; the compiler mutant list has 68 entries,
  not 69 (E2).

## The request

The owner's brief, as written. It is `docs/plans/testing/testing-time.md` in the owner's tree (18 lines, md5
`8b361c71c9d2b911b650388a0cf168b1`; never committed), which this roadmap replaces on its branch:

> - this is a draft roadmap to reduce the time we spent running tests without compromising on coverage
>   - please read critically and object where you disagree
>   - you are free to suggest other method to increase test quality and decrease test time beyond what i suggest in the brief
> - the test suite (such as make check) has grown to take several hours. this is already the main bottleneck in development speed and will not scale further as we add many more libraries to rune.
> - to goal of this roadmap is to restructure the test suite such that the right tests are run at the right time and overall time spent running tests is significantly reduced.
>   - you also need to update all the documentation and instructions in the repo and memory such that agents follow the new test procedures correctly
> - i suggest splitting the test suite into several layers:
>   - components (e.g. compiler, runtime, rhc, lib/json, lib/unicode) which specify a set of test suites to run. if the agent modified a component its test suite should be run
>   - test suites sit under components. they may be more fine grained and allows certain test suites to be shared between components
> - i would also suggest differentiating the test sets beteen e.g. 'milestone tests' that are run after a roadmap milestone is completed and should be fast while still having very high coverage, and 'campaign tests' that are more through, can take longer and would only be run after a roadmap campaign is completed before merging into master and e.g. as nightly ci tests.
> - one other thing we need to revise is how we deal with the non-rune sml97 hosts:
>   - rune is now mature enough that self-hosting is always the default.
>   - mlton, polyml, smlnj and mlkit should not be needed during building rune or running its test suite other than when we explicitly request a rune build using a non-rune hosts, or when we run a non-rune test suite.
> - we should also revise the github ci workflow
>   - the nightly suite is now sometimes exceeded the 6 hour maximum, so should be split into smaller pieces.
>   - i suggest one per component and one for each of the non-rune hosts (as these are responsibly for many of the nightly failures due to flaky tests)
> - i also suggest we move away from using the makefile to run tests. make check can stay for a human to run a certain set of tests after building rune using make. but during development we should rely on the test runner. all make test command should be moved into the test runner (or replaced by other components/test suites in the test runner)
> - also look very critically at individual tests that take more than a few seconds: can the be made cheaper, should they (or an expesive variant) only run in a specific test mode?

Read as requests, it asks for seven things, and asks that each be questioned:

1. **Layers:** components (the compiler, the runtime, rhc, `lib/json`, `lib/unicode`, ...) name the test suites a
   change to them must run; suites are finer-grained, and a suite may serve several components.
2. **Two sets:** *milestone tests*, fast but with very high coverage, run when a roadmap's milestone is done; and
   *campaign tests*, thorough and slower, run when a campaign is done, before it is merged into master, and nightly.
3. **Rune hosts itself by default:** MLton, Poly/ML, SML/NJ and MLKit are needed neither to build Rune nor to test it,
   unless a build by one of them, or a suite of theirs, is asked for.
4. **CI:** the nightly, which has passed GitHub's six-hour limit, split into smaller jobs: one per component and one
   per non-Rune host, since the hosts cause many of its failures through flaky tests.
5. **The runner, not the Makefile:** every `make test-*` moved into the test runner (or replaced by components and
   suites there); `make check` stays, for a human after `make`.
6. **The instructions follow:** every document and instruction in the repository, and the agents' memory, says the
   new procedure, so that agents follow it.
7. **Long tests questioned one by one:** every test that takes more than a few seconds made cheaper, or run (or an
   expensive variant of it) only in a mode of its own.

## What the brief gets wrong, leaves open, or makes dangerous

The brief asks for the right things. The places where taking it literally would not save the time, or would lose
something, are these. The plan behind this roadmap raised these ten objections before the experiments; separately, the
experiments overturned two of the plan's own ideas, listed at the end.

1. **Selection by component will not, by itself, make milestones fast** (request 1). The runner already selects by
   changed paths: `--affected` and its `covers:` globs (unit-testing's D22). It selects every test for 40 of 60
   recent commits, mostly because a path that no glob covers selects everything (`lib/test/runner/cli.sml:82-83`;
   E1.5) [counted]. Components fix that only if every path has one (D2). And a commit to the compiler or the runtime,
   which every test runs through, still selects most of the tests: selection helps the developer's loop, and the
   milestone level has to be cheap by itself (D4).
2. **The time is in a few hundred tests, not in the breadth** (request 7, line 18). 902 tests of 10 s or more are 57 %
   of the check tier's CPU, and the 30,000 under 3 s are 22 % (E1.4) [counted]. tests/lang's 401 programs (in the 11-30
   run; 407 at `778e32b691`) in 36 ways caught no regression in two months (E1.3) [counted], but thinning them saves
   little: ten programs are 81 % of their CPU, in the twelve GC ways. The brief's line 18 is where the time is; the
   roadmap makes it a rule (D10) and a milestone (M7).
3. **"Without compromising on coverage" needs a measure, and none exists** (request 2). A milestone set chosen by
   judgement cannot be shown to lose nothing. The roadmap defines one from what exists: the mutant harnesses, a
   replay of the real regressions since October, and the runtime's coverage (D11), and a nightly job keeps the
   milestone set to it (M11).
4. **The nightly's overruns have cheap causes that splitting does not fix** (request 4). The measurement harnesses run
   as tests (27 % of the nightly) [estimate], six tests pass by timing out, no history is kept, and the runner uses 2 of
   4 processors because it reads the load at start-up (`lib/test/runner/cli.sml:24-37`; E7) [counted]. Fixing them
   brings the nightly to about 3.5 h (E7) [estimate]. That goes first (M1). Splitting still follows, for growth: the
   nightly's CPU grew 2.9 times in seven weeks (E7) [counted].
5. **One job per host is right, but the flakes are SML/NJ's** (request 4). All nine host faults since October came
   from SML/NJ; none from MLton, Poly/ML or MLKit (E1.3) [counted]. Per-host jobs that report on their own fix that
   (D7). Moving the hosts out of the way does not need them out of the nightly.
6. **Self-hosting by default is nearly there for building and far from it for testing** (request 3). `make` builds with
   no non-Rune host when the Rune release is fetched (E5) [timed, load 30]. The check tier needs a host in 6,890 tests,
   18 % of its CPU: the host ways, `cross/*`, and also `check-isa`, the native tests, `scenarios/install` and
   `matrix-cache-faults`, which use MLton's builds of Rune's own tools where they exist (E5) [counted]. And stage 0 is
   itself a download pinned to v0.1, which falls behind (`scripts/fetch-hosts.sh:72`; D6).
7. **"Move tests out of the Makefile" is mostly done; the hard part is what remains** (request 5). The runner is the
   test system already (unit-testing's D21; 283 scripts retired). What remains: the runner cannot build what a test
   needs, so `check-tools` builds everything first and a filtered run in a tree built by `make` fails tests instead of
   building or refusing (E4) [counted]; eleven make steps run inside the runner as single jobs, among them the three LSP
   oracles, each about as long as the whole milestone budget (E1) [counted]. D9 and M8.
8. **The brief's two levels need a third, and a mode** (request 2). Campaign tests "before merging and nightly" are
   two different sets: the nightly adds the hosts, the mutants and the measurements, which a close need not wait
   for (but the hosts, which the owner wants at the close too). And the developer's loop is neither: it is any level,
   narrowed to what changed (D1).
9. **Changing `make check`'s meaning is the dangerous part** (requests 5 and 6). Every instruction, memory and
   running campaign says "`make check` before finishing". If `make check` becomes the fifteen-minute milestone level,
   a campaign that keeps the old habit at its close runs less than it should. The instructions change in the same
   commit as the behaviour, and the old tier name runs more, never less (D9, D12).
10. **The switch has to wait for the campaigns that are running** (request 6). haskell2010 works by today's rules and
    edits the same files (`tests/runner/main.sml`, the `Makefile`). A running campaign changes over at its next merge
    of master (D12).

**Where the plan was wrong.**
- **Content-keyed reuse of results** was the plan's own proposal: a test whose inputs are unchanged need not run, and
  a deterministic compiler would leave most bytecode unchanged. E4 built it and it is sound, but it saves almost
  nothing across commits: every binary carries the commit, compiler changes leave on average half of the bytecode
  identical and in 5 of 13 cases none, and they nearly always change the runtime too (E4) [counted]. Only the hosts'
  outputs are worth keeping (D3).
- **The growth** was put at 4.1 times the CPU in seven weeks. The excess over the tests was this machine's load: on CI's
  runners the check tier's CPU grew as its count did, 2.4 times (E1) [counted]. And the nightly's fixes give 3.5 h, not
  2.5 h, because four processes are no faster than two on the runners (E7) [inferred].

## Where we are

Citations are against master `778e32b691` (the reference tree `.worktrees/tt-base`). What the tests cost, by suite,
way, host and component, is E1's ([E1](#e1-where-the-time-goes-and-what-has-ever-caught-anything)); this section says
how the machinery works.

### The runner already does most of what the brief asks of it

The unit-testing roadmap (`docs/plans/unit-testing.md`, D21 and D22, `:1533-1573`) and its second part
(`docs/plans/unit-testing-part2.md`) made one runner the test system [read]:

- **One inventory, one engine.** The engine is `lib/test/runner/` (about 1,900 lines); the inventory is
  `tests/runner/*.sml` (175 files, about 38,000 lines), one tree built by `tests/runner/main.sml:190-191`. A test is
  a leaf command with its timeout, CPUs, memory, pools, `after` edges and a judge (`lib/test/runner/run.sml`). The
  ledger `tests/runner/migration.tsv` records 283 scripts retired into it: 215 shell, 56 Python, 12 awk [counted].
- **Tiers and profiles are tags.** `--tier T` and `--profile T` both select `tag:T` (`lib/test/runner/cli.sml:107-110`):
  `quick`, `check`, `nightly`, one tag per old make target, and the profiles `vm`, `layout`, `library`, `windows`,
  `portability`, `docs`, `hs` (`docs/testing.md:152-170`). `--tier check` implies `--strict`: a test whose capability
  is missing is an error, not a skip (`docs/testing.md:298-307`).
- **Selection by change exists, and selects everything.** `--affected`, `--since REV` and `--changed FILE` keep the
  tests whose `covers:GLOB` tags match a changed path, and every test when one path matches none
  (`lib/test/runner/cli.sml:69-90`). Every test also carries `src/*`, `lib/compiler/*`, `runtime/*`, `lib/basis/*`,
  `lib/test/runner/*`, `Makefile`, `tools/builder/*`, `tools/generate/*` and `scripts/*`
  (`tests/runner/main.sml:183-191`, `broadInputs`), and `lib/json`, `lib/digest`, `lib/dap`, `lib/pretty`,
  `lib/markdown`, `lib/zmtp`, `lib/jupyter` and `lib/test/unit` are covered by no glob. An edit to rhc's driver, to the
  LSP or to `lib/json` therefore selects all of the check tier. Unit-testing's E11 had already found two commits in
  three selecting everything (D22).
- **Scheduling by history.** Each run writes `tests/out/r/STAMP/events.jsonl` (per test: verdict, wall, user and
  system CPU, peak memory), `summary.md` and `junit.xml` (`lib/test/runner/report.sml`). `build/test-history.tsv` keeps
  each test's last five times; the scheduler runs the longest chains first (`lib/test/runner/scheduler.sml`), and a test
  with no history costs 1.0 s (`lib/test/runner/run.sml:195`).
- **The CPUs a run takes** are the machine's less its one-minute load, but at least half of them
  (`lib/test/runner/cli.sml:24-37`), unless `-j` (or make's `JOBS`) says otherwise.
- **Flakes have two mechanisms and no users.** A test tagged `flaky` runs once more when it fails and is reported FLAKY
  if the second run passes (`lib/test/runner/run.sml:221-227`); a dated line of `tests/runner/quarantine.txt` turns a
  failure into QUARANTINED until its date (`lib/test/runner/run.sml:237-241`). No test carries the tag, and the
  quarantine is empty ("The list is empty.", `tests/runner/quarantine.txt:8`). Hosts' flakes are lines of the
  expectation files instead: `tests/basis/deviations.txt` has 60 `HOST-FLAKY` lines (44 of them MLKit's) beside 513
  `HOST-BUG`; `tests/lib/deviations.txt` 6; `tests/cross/deviations.txt` 1 [counted].

What it lacks is what the brief asks for: no notion of a component, nothing between `quick` (under a minute) and
`check` (hours), and no way to run without the hosts.

### What `make check` is

`make check` is `check-tools`, then `bin/rune-test run --tier check` (`Makefile:2380-2387`) [read].

- **`check-tools`** builds everything a step might need, before the runner starts (`Makefile:2349-2367`): the compiler,
  runedoc and runeopt by each of the six hosts (`host-builds`, `Makefile:724`), `runedoc-mlton`, `runeopt-mlton`,
  `runeisa-mlton` and their SML/NJ twins (`Makefile:2352-2364`), every VM variant and every tool. It took 17 minutes
  before the lifting-limits campaign's last check [timed, load ~2;
  `~/.cache/claude-rune-drafts/lifting-limits/impl/checks/w7.log`].
- **The tier `check`** is 33,072 tests [counted, run `tests/out/r/20261130-211053-1208102`]. Nearly three in five of its
  CPU seconds go to one family: the 401 programs of `tests/lang` in that run (407 at `778e32b691`) and the 221 of
  `tests/errors`, each compiled by 8 compilers (the stack and register compilers and the six hosts,
  `tests/runner/lang.sml:113-117`) and run in 36 ways (`tests/runner/lang.sml:133-172`: the stack VM, 13 heap ways, 9 GC
  ways, 4 register and JIT ways, 6 host ways, 2 native ways and typecheck) [counted], plus differential checks of the
  same programs: `levels`, `units`, `units-stack`, `positions`, `cross` (`tests/runner/oracles.sml`). Every way not
  tagged for stress, ASan, native stress or portability is in `check` (`tests/runner/lang.sml:378-381`).
- **Eleven steps are makes of their own** (`tests/runner/main.sml:45-104`): the LSP's protocol, bench, scale and three
  oracle targets, `check-docs-generated`, `check-isa`, `check-codecs`, `test-compiler-state`, `bench-coverage`. They are
  single jobs of seconds to 15 minutes (27 under load); the three LSP oracles set the tier's critical path (E1)
  [counted].
- **Wall time is the machine's, not the suite's.** The same 33,072 tests took 56 minutes at 15 CPUs on a quiet machine
  and 2 h 49 at 8 CPUs on a loaded one; even their CPU moved, 48,741 s against 59,654 s, by the same factor for every
  test, which is load [counted, the two runs' `summary.md`; E1]. CI's runners are faster per test:
  `.github/workflows/check.yml` ran the same 33,072 tests in 10,177 to 11,061 CPU-s (#190-#192), 4.4 to 4.8 times less
  than this machine [counted, E1]. Growth is the tests': in CI the tier went from 14,118 tests and 4,339 CPU-s
  (2026-10-12) to 33,072 tests and 10,177 to 11,061 CPU-s (2026-12-03 and 12-04): 2.3 times the tests, 2.4 times the
  CPU, in seven weeks [counted, E1].

### The hosts, in the build and in the tests

- **Building needs no host when the Rune release is there.** `make all` is the VM, the self-hosted compiler and its
  tools (`Makefile:297`). Stage 0 is the first of the downloaded Rune 0.1 release, Poly/ML and MLton
  (`scripts/boot-host.sh:44-58`; the pin `scripts/fetch-hosts.sh:72`). No bytecode is in the repository;
  `docs/plans/bootstrap.md` proposes a checked-in seed [read].
- **Testing needs all six.** Beyond `check-tools`' 19 host binaries: every `tests/lang` and `tests/errors` program is
  compiled by each host (`tests/runner/lang.sml:113-117`) and run in six `host-*` ways (`tests/runner/lang.sml:167`);
  `cross/*` compares the seven builds' bytes (`tests/runner/oracles.sml`, `check-cross`); `check-isa` runs MLton's
  runeisa (`Makefile:650-661`); the native tests prefer MLton's runeopt (`tests/runner/nativevm.sml:64-65`);
  `scenarios/install` uses MLton and SML/NJ (`tests/runner/scenariojobs.sml:81-84`). A host that is missing fails the
  tier, by `--strict` [read].
- **The rule behind it** is `AGENTS.md:310-316`: "The compiler must build with every host SML system and with itself
  (`make boot`), and all seven builds must produce identical bytecode." The owner keeps the first half: the hosts must
  still build the compiler, checked per host at night and at a campaign's close (*Owner's answers*, below).
- **The hosts as oracles** are a different thing: the Basis's matrix (`make matrix`, `matrix-quick`), the libraries on
  the hosts (`test-lib-hosts`, `tests/runner/libhosts.sml`) and the laws on the hosts compare Rune's library with
  theirs. They are already outside `check` (tags `nightly`, `library`; `docs/testing.md:166-170`).

### CI

Three workflows, all on GitHub's free 4-CPU `ubuntu-24.04` runners (the repository is public) [read]:

- **`.github/workflows/check.yml`**: every push to master and every pull request; one job, 180 minutes
  (`.github/workflows/check.yml:25`): `make hosts` from a 533 MB cache, `make doctor`, `make check`. Its runs #171-#195
  all passed, in 66 to 163 minutes (median 102) [counted, E7].
- **`.github/workflows/nightly.yml`**: two independent jobs. `compiler-mutants` (350 minutes,
  `.github/workflows/nightly.yml:26`; 93 to 190 minutes in practice) and `nightly` (360 minutes,
  `.github/workflows/nightly.yml:61`): `make hosts`, `make check-tools portability`, the SDL tests, then
  `bin/rune-test run --tier nightly` (`.github/workflows/nightly.yml:112`).
- **`.github/workflows/aarch64.yml`**: `make bin/runevm` on an Arm runner (`.github/workflows/aarch64.yml:46`), about a
  minute.

**The nightly overruns since haskell98 was merged.** Before PR #90 (2026-11-22) its job took 129 to 197 minutes (median
147, #45-#51); since, its tier has grown from 18,594 tests, 9,055 to 11,100 s of wall and 16,124 to 20,229 CPU-s, to
29,107 tests, 17,772 s of wall and 32,955 CPU-s (#52), and 5 of 15 nights were killed at 360 minutes (#53, #54, #59,
#61, #62); #54 had passed all 29,107 tests and was killed while uploading its results [counted, E1, E7]. E1 and E7 take
this apart; four causes are cheap:

1. **The runner takes 2 of the 4 CPUs.** It computes `-j` from the load at start-up (`lib/test/runner/cli.sml:24-37`),
   and the build steps before it leave the load high: every nightly's result line says "(93% of 2)" [counted].
2. **No history in CI.** `build/test-history.tsv` is not cached, so every job costs 1.0 to the scheduler
   (`lib/test/runner/run.sml:195`) and #66's fifteen slowest tests, 325 to 1,272 s of wall each, start wherever the
   inventory puts them (E7) [counted].
3. **Tests pass by running out of time.** E6 finds six; two cost the most: `hs/desugar/orders/...upper_unicode` takes
   1,200 s every night, two interpreter passes of 600 s each compared for ending alike
   (`tests/runner/hsdesugar.sml:48,131-137`); `lib-hosts/polyml/zmtp.zmtp` takes 600 s, a hang recorded as a host bug
   (`tests/lib/deviations.txt:47`, `tests/runner/libhosts.sml:154`) [read].
4. **Measurements run as tests.** `hs/simplify/lazy` and `hs/simplify/corpus` take 9,658 s a night and produce figures
   "measured, not adopted" (`tests/runner/hssimplifyfigures.sml:1-11`) [read].

**Its failures.** Of 60 nightlies (#7-#66, 2026-10-16 to 2026-12-06), 20 did not pass: 5 timeouts, all since haskell98;
host failures alone in 4 (#10, #14, #50, #63) and in part in 3 more (#35, #36, #53), every one of them SML/NJ's
(110.99.9 or 2026.2), none MLton's, Poly/ML's or MLKit's; real regressions of Rune in 8 (#23-#27, #52, parts of #35 and
#36); one per-test timeout, one unexplained, one cancelled by hand [counted; E1 catalogues them]. Each host flake was
answered after the fact, with a `HOST-FLAKY` line.

### What tells people and agents what to run

- **`AGENTS.md`** names targets in some 30 places: `make check` before finishing any change (`:317-327`), the hosts'
  rule (`:310-316`), `matrix-quick` after a library change (`:61-64`), `test-lib-hosts` (`:429-437`), the register VM's
  extra targets (`:185-199`), Windows and portability for runtime changes (`:374-401`), and
  `make test RUNE=bin/rune-mlton` as "the faster loop" (`:346-347`) [read].
- **The documents:** `docs/testing.md` (2,417 lines) describes the runner; `docs/building.md`'s table of targets
  (`:207-271`) says which are part of `make check`. Across `AGENTS.md`, `README.md` and `docs/*.md`, 133 lines in 17
  files name `make check` and 136 lines in 20 files a `make test-*` target; about 30 READMEs elsewhere do too
  (`tests/lsp/README.md`, `runtime/register/README.md`, `cloud/SETUP.md`, ...) [counted, grep]. The session hook for
  cloud sessions runs `make hosts` and `make doctor` (`cloud/SETUP.md:134-140`).
- **The roadmaps** under `docs/plans/` say "each commit leaves `make check` green" with extra targets by what a
  milestone touches (`docs/plans/lifting-limits.md:2420-2422`, `docs/plans/performance/big-adts.md:2340-2349`), and list
  a long set of targets at the close (`docs/plans/performance/big-adts.md:2717-2724`). They are records and stay as
  written.
- **The agents' memory** (outside the repository) repeats the rules: commit per milestone with `make check` green,
  host builds and `check-cross` for compiler changes, the nightly-only tiers to run after cache or REPL changes.
- **Some of it is already stale:** `docs/testing.md:363-364` and `tests/basis/README.md:56,63` cite the retired
  `run-matrix.sh`; `docs/building.md:436` the retired `tests/run-tests.sh`; `.github/workflows/aarch64.yml:4-5`,
  `AGENTS.md:370-373` and `cloud/SETUP.md:58-59` say MLton builds `bin/rune-build`, which the Rune release does
  (*Appendix: defects*, 26).

## What others do

Agent C read the test drivers and CI files under `/home/ruud/reference` (GHC, LLVM, Rust, OCaml 5, MLton, Poly/ML,
SML/NJ, MLKit), Bazel's documentation and two papers; nothing was run. Paths below are under `/home/ruud/reference/`.
Every entry is [read] unless it carries another marker. References are in `results/S/refs.md`.

**GHC.** The testsuite has three speeds, chosen by `validate --fast|--normal|--slow` (`ghc/validate:68-91`): fast runs
some tests in one way, normal every test in one way, slow every test in every way, "Nightly (slow is ok)". A test
that asks for a way with `extra_ways` gets it at every speed (`ghc/testsuite/driver/testlib.py:1596-1606`). A test
declares its inputs: every file whose name starts with the test's, plus `extra_files`, which the driver copies into
the test's own directory (`testlib.py:1608-1615`). Performance tests are measurements with a tolerance, their baselines
kept in git notes (`testlib.py:828`, `testsuite/driver/perf_notes.py:58-66`). CI has a quick smoke stage before the full
build, a lighter battery on merge requests, an exhaustive one when marge-bot merges, the full set on a `full-ci` label,
and nightly jobs (`ghc/.gitlab-ci.yml:62-69, 71-87, 160-162`). Nothing re-uses a result: every run runs every selected
test.

**LLVM.** Each test directory is a `check-*` target (`llvm-project/llvm/cmake/modules/AddLLVM.cmake:2515-2560`), so a
developer runs the component they touched. lit records each test's time in `.lit_test_times.txt` and by default runs
the slowest first (`llvm/utils/lit/lit/TestTimes.py:1-40`, `cl_arguments.py:427-431`); it shards a suite across machines
(`cl_arguments.py:504-515`). Pre-merge CI caches the timing files between runs, "a ~15% improvement in test times"
(`.ci/cache_lit_timing_files.py:4-9`), and picks the projects to build and test from the changed directories, with
each project's dependents listed by hand "to give more control over what exactly is tested"
(`.ci/compute_projects.py:15-37, 78-100, 238-257`). Post-commit buildbots run the configurations pre-merge leaves out.
lit has no result cache.

**Rust.** bors tests every approved pull request merged onto the tip before it lands, with a six-hour limit
(`rust-lang/rust/rust-bors.toml:1-2`); pull requests run 11 jobs, the merge ("auto") runs 82, and `try` builds and
optional jobs run on request (`src/ci/github-actions/jobs.yml:88-99, 112-200`) [counted]. `x test PATH` selects by path
or crate (`src/bootstrap/src/core/builder/mod.rs:508-534`). compiletest re-uses results: a test that passed leaves a
stamp holding a hash of its configuration, and a later run skips it as "up-to-date" while no input is newer than the
stamp (`src/tools/compiletest/src/lib.rs:946-957, 1019-1052`). The inputs are the test's own files and those common to
all tests: the `rustc` binary, the target's libraries and compiletest itself (`lib.rs:690-737`). It goes by modification
time, "not very reliable in some circumstances", with `--force-rerun` to override it (`lib.rs:1019-1023`). Because the
compiler's binary is an input, any rebuild of the compiler reruns every test [inferred].

**OCaml.** One job builds the compiler and uploads the tree; test jobs download it and run the testsuite with the normal
runtime, with the debug runtime, and with the debug runtime and a tiny minor heap over four directories "selected
because of their tendencies to reach corner cases in the runtime system" (`ocaml5/.github/workflows/build.yml:15-18`,
`:32-36`, `:75-82`). The full platform matrix runs on a `CI: Full matrix` label (`build.yml:170-185`); the multicore
stress tests on a `run-multicoretests` label (`multicoretests.yml:1-18`).

**MLton, Poly/ML, SML/NJ, MLKit.** MLton's CI runs its whole regression suite (564 files in `mlton/regression`
[counted]) once per runner, C compiler and code generator (`mlton/.github/workflows/ci.yml:9-30, 88`);
`bin/regression -short` skips the benchmark programs (`mlton/bin/regression:247-253`). Poly/ML's tests are one SML
program over `Tests/Succeed` and `Tests/Fail` (202 and 71 files [counted]; `polyml/Tests/RunTests.sml:1-5`), with no
CI workflow in the tree. SML/NJ has none either (`smlnj/.github` holds issue templates only). MLKit's CI builds it
with MLton and with itself (`mlkit/.github/workflows/main.yml:31-34`): the self-hosting check that Rune's host builds
are. None selects, splits or re-uses.

**Bazel and Buck2.** `bazel test` re-uses a passed result by default: it reruns a test only when "Bazel detects
changes in the test or its dependencies", the test is tagged `external`, `--runs_per_test` asks for repeats, or it
failed (`--cache_test_results=auto`; Bazel user manual). The key is the action: its declared inputs, command line and
environment. The remote cache's documentation names the holes: "Bazel does not track tools outside a workspace", so
two machines with different compilers can "wrongly share cache hits"; only environment variables named by
`--action_env` enter the key; an input modified during the build can poison the cache (Bazel, *Remote caching*).
Buck2 speaks the same remote-execution protocol and runs tests through an external runner; its documentation does
not say whether test results are cached (Buck2, *Test execution*) [not established].

**Selection by prediction.** Meta replaced build-dependency selection with a model of each test's chance of failing
for a change, trained on past results with flaky tests retried away; it halved the cost of testing changes while
reporting over 95 % of individual test failures and over 99.9 % of faulty changes (Machalica, Samylkin, Porth and
Chandra, *Predictive Test Selection*, ICSE-SEIP 2019). Google's TAP cannot test each change alone and batches them;
of 5.5 million affected tests analysed, 63,000 ever failed (Memon et al., *Taming Google-Scale Continuous Testing*,
ICSE-SEIP 2017).

### What fits Rune

- **Levels by speed and ways (GHC).** GHC's fast/normal/slow is the brief's milestone/campaign/nightly along the same
  dimension Rune multiplies: ways. Normal speed runs each test once, in one way, plus the ways a test asks for; Rune's
  equivalent keeps `rt.*` programs in the GC ways and every program in one way (D4). GHC's name-prefix inputs are the
  convention the E4 prototype uses (`input:tests/lang/NAME.*`).
- **A target per component (LLVM).** `check-*` per directory is D2's suites. LLVM lists dependents by hand rather than
  inverting the build graph; Rune can derive them from `rune --plan` (D2), but the hand list's control is the
  argument against.
- **Timing history in CI (LLVM).** The same fix as M1's cached `build/test-history.tsv`, with a measured gain of about
  15 % on LLVM's runners.
- **Result re-use (Rust, Bazel).** compiletest's stamps show a compiler test suite can skip passed tests safely enough
  to be the default for developers, with a flag to force. Both key on the compiler's binary, so a compiler change reruns
  everything; Rune's determinism allows a finer key, the bytecode, which E4 measured (D3): it adds one to two points of
  the check tier over selection by path, because Rune's binaries carry the commit and most compiler changes come with
  runtime changes. Bazel's holes are Rune's: the hosts live outside the tree (`~/.local/rune-hosts`), so a key must name
  their versions; there E4 finds the one use that pays, the hosts' oracle outputs (D6).
- **Build once, fan out (OCaml).** One build job and test jobs that download it, with the debug-runtime jobs over a
  chosen subset: D8's shape, and E7's.
- **Prediction (Meta, Google): not yet.** A model needs a long failure history; Rune has a few dozen recorded
  failures (E1's catalogue). TAP's finding, that few tests ever fail, holds for Rune too (E1), and argues for selection
  by coverage (E2, E3) before learning.
- **The SML systems** test less and select nothing; they offer no precedent beyond MLKit's self-build in CI.

**Not established.** Buck2's test-result caching; GHC's and LLVM's CI wall times (not in the trees); whether
compiletest's stamps have hidden a failure in practice (its own comment calls them unreliable).

## The experiments

Seven experiments and a survey came before the writing, by four agents on 2026-12-06. E1, E7 and the survey are
analysis and reading; E2 to E6 ran.

**How they were gathered**
- **The tree.** Everything measures master `778e32b691`. `.worktrees/tt-base` is the reference: built once and never
  modified, and every `path:line` here is against it. Each agent worked in a detached worktree of its own (`tt-a`,
  `tt-b`, `tt-c`, `tt-d`, and `tt-d-nohost`, built from nothing with the hosts hidden), seeded from the reference's
  build. No prototype was committed; each is a patch (*Appendix: prototypes*).
- **The evidence.** Every number comes from a script kept with its raw output, under the drafts directory
  `~/.cache/claude-rune-drafts/testing-time/results/`. Within an experiment a bare file name is in that experiment's
  directory; each has a `README.md` that gives the command behind every file.
- **The data already on disk** came first: the events of two full checks (`tests/out/r/20261130-211053-1208102` in the
  main tree, 33,072 tests, and `.worktrees/release-v0.3/tests/out/r/20261201-002455-1806949`), the artefacts of nightly
  #52 to #66, the history files of the worktrees and the gate logs of earlier campaigns.
- **The claims rest on CPU seconds** (user plus system) and counts. The machine is WSL2 with 16 hardware threads,
  shared with the haskell2010 campaign's nine agents at a load of 20-40; this campaign ran in a capped slice of four
  processors. Wall times are indications, and every one names its load.
- **What ran nowhere.** No GitHub workflow was started: CI figures come from the runs' logs and artefacts, read with
  `gh`, and from a simulation of the runner's scheduler (E7). No `make check` was run in full.
- **Marks.** [read] is from reading. [inferred] is reasoned and was not run. [estimate] is a judgement or a
  projection. [counted] and [timed, load L] ran or were summed from recorded runs.

**The flips.** Each experiment's brief named what would have changed its answer. The last column is the sections'.

| | What | By | Settles | What would have flipped it | Did it? |
|---|---|---|---|---|---|
| E1 | Where the time goes; what has ever caught anything | A | D1, D2, D5, D7 | A regression caught only by a host test | No: none of 13 |
| E2 | How much fault-finding a cheaper set keeps | B | D4, D11 | History catching no more out of sample than coverage; way sampling, not cost, deciding the misses | No |
| E3 | Which ways and programs add runtime coverage | B | D4, D11 | A way whose own lines ran to hundreds | No: 117 lines at most |
| E4 | Reusing results by content | C | D3 | Compiler changes leaving most bytecode and the runtime unchanged | No: h = 0 in 5 of 13; the runtime changed in 12 |
| E5 | What breaks without the hosts | D | D6, D9 | A test failing without a host for another reason than a missing host; a Rune-built tool with other output | No |
| E6 | Every test of 30 s or more | D | D10, M7 | A cheaper thunk kernel letting a mutant through; recording the LSP oracles costing less than a walk | Kernels no (11 of 11 kills kept); the LSP records yes: they cost more, so the walk is split |
| E7 | The CI shape | A | D8 | Four real cores per runner | No: `-j 3` costs more CPU for no shorter wall [inferred] |
| S | What others do | C | precedents | None set | |

### E1. Where the time goes, and what has ever caught anything

**Question.** Where does the test time go (per test, suite, way, host, tier and component), how fast has it grown,
and which tests have caught a fault since 2026-10-01? Which share of the check tier would a "run the touched
components' suites" rule select for real commits?

**How.** Agent A, analysis only: no test was run. Tree `tt-a` at `778e32b691` with `explain-requires.patch`
(`rune-test explain` also prints each test's `requires:` and `timeout:`). The data (the README gives the commands):
the two full checks of this machine, 11-30 (main tree, `-j 15`, 33,072 tests) and 12-01 (`release-v0.3`, `-j 8`,
loaded); the artefacts of nightly #52-#66; the logs of the 25 check.yml runs #171-#195 and of the 46 runs not green
since 2026-10-01; the campaigns' gate checks, worktree runs and history files; tt-base's inventory; and 60 commits
(`sample/commits.txt`): 30 master first-parent since 2026-10-15 and 10 each from lifting-limits, big-adts and
haskell2010.

**Result.**

*E1.1, per-test tables.* `tests-check.tsv` has one row per test of the two checks (33,072), `tests-nightly.tsv` one
per test of the nightly tier (29,790) over the 15 artefacts. Their sums reproduce the runner's summaries: 48,740.9
against 48,741.3 CPU-s for 11-30, 59,654.1 for 12-01, and every nightly run to 0.6 CPU-s (`raw/tests_tsv.out`)
[counted]. The 12-01 run took 1.224 times the CPU of 11-30, and 1.223 times on the tests of 30 s or more: the load
inflates every test alike [counted]. A test costs far less CPU on a CI runner: check.yml ran the same 33,072 tests in
10,177-11,061 CPU-s at `-j 2` (#190-#192, `../E7/ci/check-results.txt`), 4.4-4.8 times less [counted]. CPU figures
from this machine are therefore not CI figures; ratios within one run still compare.

*E1.2, slow tests.* `slow.tsv` lists 383 tests: 377 with CPU of 30 s or more in some run (227 rows of the check tier,
156 of the nightly, wall-only rows included), 160 of 60 s or more, 24 of 300 s or more [counted]. 167 check tests
reach 30 s in 11-30 alone, so plan.md's "~150" undercounts. Six tests wait rather than compute (wall at least 30 s,
CPU under half of it), among them `lib-hosts/polyml/zmtp.zmtp` (600 s, a hang that passes as HOST-BUG) [counted].
Only `errors/smlnj-legacy/err.ty_astra-inference-limit` came within 10 % of its timeout (TIMEOUT on 12-01) [counted].
The largest, in CPU-s: `hs/snapshot/lang/4-of-8` 1,271 and `hs/desugar/orders/...upper_unicode` 1,201 (two 600 s
timeouts), nightly; `make/test-lsp-oracle-{store,walk,focus}` 902-933 (11-30) and 1,146-1,183 (12-01);
`hs/simplify/lazy/fulsom-nofib-lazy` 928; `portability/matrix` 843 (8 CPUs) [counted].

*E1.3, the regression catalogue.* `catalogue.tsv` (and `catalogue.md`) groups 5,078 failing (run, test) rows since
2026-10-01 into 80 faults [counted]. Rows: 69 from CI, 765 from campaign gate checks, 4,255 from worktree runs
(`raw/failures.tsv`) [counted]. Ids C are CI, G gate checks, T worktree tips. 65 faults have a complete failing set,
15 a partial one [counted].

By class (in CI / in campaign gates and tips): expectation, a test's expectation changed with the code, 24 (2 / 22);
regression, Rune was wrong, 13 (2 / 11); host, an SML host's bug or flake, 9 (8 / 1); infra, 8 (5 / 3); harness, the
test itself wrong, 7 (3 / 4); flake under load 7 (2 / 5); unclear 7 (1 / 6); timeout 5 (2 / 3) [counted].

Eleven of the 13 regressions were found by campaign runs before a merge (nine full check-tier runs; G40 by the
hs-mutants subset, G44 by a nightly subset of `hs/jit`); two by the nightly: C17, an ICE in the SDL Win32 contract
(nightly #23-#27, fixed by fdee912cb4) and C22, an rhc mutant left uncaught (`hs/names/mutants`, #52, d74586bdcc)
[read]. Every regression had a failing test that needs no SML host; only G04 counted a host test among its 16
(`cross/examples/readline`) (`raw/catalogue_suites.out`) [counted]. The nine host faults are all SML/NJ (legacy, dev
or 32-bit) and none was a Rune regression [read]. `tests/lang` (36 ways x 401 programs in the check tier) appears in
two faults, an expectation (G19) and a timeout (G48), and in no regression [counted]. The budgets caught a real cost
rise (G21: runedoc +55-78 % on build-system's M12 merge, fixed by b5f4dc261) [read]. Flips (`flips.tsv`): 2,853 test
paths flipped verdict in some tree's history, 174 in two or more trees, none in five or more [counted]; they mark
tests failed and fixed within a campaign more than flakes [inferred].

*E1.4, where the time goes.* (`tables/`; CPU-s of 11-30 for the check tier, of nightly #66 for the nightly.)

By tier: the inventory has 33,325 check tests (48,741 CPU-s), 29,994 nightly tests (33,800 CPU-s) and 3,670 in
neither, which make targets and the mutants job run (`by-tier.tsv`) [counted].

By suite (`by-suite.tsv`) [counted]:

| Suite | Check tests | Check CPU-s (share) | Nightly tests | Nightly CPU-s (share) |
|---|---|---|---|---|
| hs | 5,050 | 5,820 (11.9 %) | 9,698 | 19,816 (58.6 %) |
| cross | 665 | 6,627 (13.6 %) | 0 | 0 |
| matrix | 0 | 0 | 6,267 | 6,436 (19.0 %) |
| lang | 14,436 | 5,359 (11.0 %) | 8,421 | 447 (1.3 %) |
| levels | 411 | 5,218 (10.7 %) | 0 | 0 |
| make | 11 | 3,425 (7.0 %) | 3 | 273 (0.8 %) |
| units, units-stack | 824 | 5,775 (11.8 %) | 0 | 0 |
| lib-hosts | 0 | 0 | 260 | 2,588 (7.7 %) |
| compile | 3,209 | 1,693 (3.5 %) | 802 | 137 (0.4 %) |
| incremental | 224 | 1,691 (3.5 %) | 0 | 0 |

By way (`by-way.tsv`, `lang-matrix.tsv`): `tests/lang` runs 401 programs in 36 ways in the check tier (5,359 CPU-s)
and 21 in the nightly (445 CPU-s). The twelve GC and escape ways (`*-low-pause*`, `*-throughput*`, `*-compact`,
`register-verify`) take 89 % of the check tier's lang CPU. Ten programs take 81 % of all lang CPU (`rt.gc_stress`
1,292 s over 57 ways, `rt.gc_return-barrier` 655, ...); the median program costs 1.8 s over all its ways [counted].

By host (`by-host.tsv`): in the check tier the host tests are 6,812 tests and 8,815 CPU-s (18.1 %), `cross/*` 6,627
of it; in the nightly 6,043 tests and 8,901 CPU-s (26.3 %), MLKit 3,201 and MLton 2,359 of it [counted].

By size (`sizes.tsv`) [counted]: in the check tier, 30,372 tests (91.8 %) cost under 3 s of CPU and hold 22.1 %
of it; 1,798 cost 3-10 s (21.0 %), 830 cost 10-60 s (30.6 %) and 72 cost 60 s or more (26.2 %). In the nightly,
28,777 tests (96.6 %) under 3 s hold 25.0 %, and 74 of 60 s or more hold 45.7 %.

Critical path (E7's replica of the scheduler, `../E7/scripts/simulate.py`, on the 11-30 walls): at `-j 16` the
check tier's longest chain is 890 s, one test (`make/test-lsp-oracle-store`), against 3,097 s of work per processor;
the simulated run takes 3,109 s with history and 3,140 s without (the real 11-30 run: 3,346 s at `-j 15`) [estimate].
The check tier is throughput-bound: the critical path would bind only with about 3.5 times as many processors (~56),
and history buys 1 %. So is the nightly in CI: a chain of 1,272 s in an 18,169 s run (E7).

Growth (`growth.tsv`) [counted]. In CI at `-j 2` the check tier went from 14,118 tests and 4,339 CPU-s (check.yml
#76, 2026-10-12) to 33,072 tests and 10,177-11,061 CPU-s (#190-#192, 12-03 and 12-04): tests x2.3, CPU x2.4, the CPU
per test unchanged at 0.31 s. On this machine the same span went from 11,879 CPU-s (`docs/testing.md:260-273`) to
48,741: x4.1, plan.md's figure, and 0.84 to 1.47 CPU-s per test; the extra factor is this machine's load and SMT,
not the tests [inferred]. The nightly tier went from 3,426 tests and 11,661 CPU-s (#2, 10-14) to 18,594 and
16,124-20,229 (#35-#50) and, with the haskell98 merge, to 29,107 and 32,955 (#52, 11-23); 29,790 and 33,800 at #66.

*E1.5, components and the selection sample.* `components.tsv` is a PROVISIONAL map: 285 groups (suite, or suite and
second segment) each get a primary component (whose change should run them) and closure tokens (what they run
through: compiler, Basis, VM, a host, ...), by ordered path rules (`scripts/components.py`). Its CPU per component
(`components-cpu.tsv`) is *Appendix: the component map*: the compiler holds 38.1 % of the check tier's CPU; rhc
holds 6,517 CPU-s of the check tier and 61.3 % of the nightly's [counted].

The sample (`sample/commit-sample.tsv`, `sample/summary.tsv`): 60 commits, 1 to 5,976 files changed, median 5.5
[counted]. Three rules select from the check tier: *today*, the runner's `--changed` (`lib/test/runner/cli.sml:70-90`),
by a replica that equals the runner's own `list --tier check --changed` on 5 of 5 commits checked; *owner*, the tests
whose primary component owns a changed path (a path of the build, `Makefile`, `scripts/`, `.github/`, the runner,
selects every test); and *closure*, the owner rule plus every test whose closure holds a touched component [counted]:

| Rule | Commits selecting every test: all 60 / 30 master / 30 branch | Median share of check CPU: master / branch |
|---|---|---|
| today (`--changed`) | 40 (67 %) / 21 / 19 | 100 % / 100 % |
| owner | 27 (45 %) / 19 / 8 | 100 % / 38.5 % |
| closure | 42 (70 %) / 25 / 17 | 100 % / 100 % |
| owner, the build's own paths selecting nothing | 6 (10 %) / 6 / 0 | 46.9 % / 14.6 % |

Today's rule selects everything for 67 % of the commits, as unit-testing's E11 found: 24 commits change a path no
test covers (*What broke*), and nearly every test carries the broad globs `src/*`, `lib/compiler/*`, `runtime/*`,
`lib/basis/*`, `Makefile`, `scripts/*`, so a change to the compiler or the VM selects all of them anyway [counted].
The closure rule fares no better: almost every test runs through the compiler and the Basis [counted]. The owner rule
halves the branch commits' cost; what keeps it from doing better is the build: the `Makefile` alone is touched by 17
of the 60 commits [counted]. All 30 of master's first-parent commits are merges, whose diffs span a whole branch; for
them every rule selects nearly all [counted].

**What broke.**

- The nightly overruns are slow runners on a tier that already fills most of the 6 h. The four killed runs (#53, #59,
  #61, #62) used 38,031-39,418 CPU-s against 32,955-34,243 for the ten that finished in time, and had finished
  29,054-29,788 of their 29,107 or 29,790 tests when the job hit 360 min; #54 passed every test in 20,888 s (39,041
  CPU-s) and was killed while uploading (`raw/tests_tsv.out`) [counted]. A runner about 17 % slower turns the ~5 h
  tier plus ~10 min of set-up into more than 6 h [inferred].
- check.yml's `-j` follows the load at start-up: 18 of the 25 runs ran at `-j 3`, 7 at `-j 2` (E7.3) [counted].
- The selection depends on what is built: tt-base lists 33,325 check tests with `NATIVE_HOST=yes` and 32,265
  without; in a tree without `bin/runevm-native`, `list`, `explain` and `--affected` leave out 1,060 native-way tests
  (`tests/runner/lang.sml:129-131`) [counted].
- The nightly artefacts expire after 14 days (`.github/workflows/nightly.yml:125`): runs #1-#51 survive only as the
  RESULT lines of failed logs, and a history file built from artefacts cannot reach further back [read].
- `--changed` and `--affected` treat a path no test covers as touching every test (`lib/test/runner/cli.sml:82-83`):
  a change to `.gitignore`, `.claude/hooks/*` or a suite's definition in `tests/runner/` selects all 33,325 tests; 24
  of the 60 sampled commits do so (`sample/commit-sample.tsv`, `today_why_all`) [counted].
- `rune-test explain` did not print a test's capabilities or timeout; `explain-requires.patch` adds both [read].

**What it means.**

- *D1 (levels).* 91.8 % of the check tests cost under 3 s and 22 % of its CPU; 902 tests of 10 s or more cost 57 %. A
  level is a choice about those 902 more than about the 30,000 small ones [counted].
- *D2 (components).* Closures reach nearly everything; on branch commits the owner rule selects a median 38.5 % of the
  check tier's CPU against 100 % today [counted]. The evidence favours a hand-kept owner map checked against the build
  files, at the grain of `components.tsv`, with a rule for the `Makefile` and the registries in `tests/runner/`:
  without one, 27 of the 60 commits (8 of the 30 branch commits) still select everything [counted]. The strongest
  argument against: an owner map misses cross-component breakage (G04, the lint change that broke readline and
  terminal programs), which only the campaign level and the nightly would then catch.
- *D4 (the milestone set).* The lang suite's cost sits in ten programs and twelve GC ways, not in its 401 x 36
  breadth; cutting the heavy ten in the GC ways buys most (E6's `lang-heavy.patch`) [counted]. `cross/*`, `levels`,
  `units*` and the LSP oracles are the other large blocks.
- *D5 (the campaign set: check + nightly less hosts).* Host tests are 18.1 % of the check tier's CPU and 26.3 % of the
  nightly's; none of the 13 regressions since 2026-10-01 was caught by a host test alone [counted]. The evidence
  favours taking the hosts out of the campaign set. The strongest argument against: the catalogue sees only failures
  that reached a full run; the host builds are kept (owner's decision), so a host-only catch comes a day later.
- *D7 (flakes).* All nine host faults came from SML/NJ; the seven flakes were load (the terminal, REPL, kernel and DAP
  tests, an rhc corpus run, the runner's canaries) [counted]. Per-host jobs that report on their own would have kept
  #10, #14, #50 and #63 green [inferred].
- *D8 (CI).* See E7.

**What would have flipped it.** A regression caught only by a host test would have argued against D5's "less hosts":
there was none. CPU per test growing in CI as it did here would have made the growth a cost problem: it did not. An
owner rule selecting everything for most branch commits would have made a component split worthless to the developer:
it selects everything for 8 of 30, and for none once the build's own files are handled apart.

**Not established.**

- What each suite catches during development: a failure fixed before a gate check or a tip run leaves no record, so
  the catalogue undercounts the small, fast suites most.
- Per-test CPU in CI for the check tier: check.yml keeps no events, only its RESULT line.
- The component map is provisional; a map from the build files' closures (D2) may move tests between components.
- Whether 12-01's 22 % extra CPU is load alone or also a different build.

### E2. How much fault-finding a cheaper set keeps

**Question.** Which milestone set within the owner's budget (<= 15 min wall alone on this machine, about 11,500 CPU-s)
keeps most of what the check tier finds: compiler, cache and rhc mutants killed, catalogued faults caught, runtime and
compiler code run? What does each candidate cost in CPU and in wall at `-j 14`, and which does the evidence favour for
D4, with which measure and bar for D11?

**How.** Agent B, tree `tt-b` at 778e32b691; files in `results/E2/` (the README gives the commands).

- *The sets* (`pareto.py`, over E1's `tests-check.tsv` and its 11-30 CPU; no host tests, by the owner's answer). BASE is
  every compile check (`compile/*`, `errors/*`, `lang/typecheck`), tests/lang in the default way `register`, and the
  other tests under 10 CPU-s outside the tests/lang family or of the differential suites' own (`@setup` and the like).
  The candidates add to it: **C1** (the brief's), the differential checks (levels, units, units-stack, positions,
  register, jit) of every program, which does not fit; **C1f**, those of as many programs as fit, in E3 part 2's greedy
  order (`E3/compiler/greedy-diff.json`), then a seeded one; **C2**, C1f plus E3 part 1's greedy (way, program) pairs
  (`E3/runtime/greedy.json`); **C3**, C2 plus every check test that failed in a catalogued fault (E1's `catalogue.tsv`),
  and **C3t**, the same from the faults first seen before 2026-11-04 only, scored on the 17 first seen from then on;
  **C4-X**, the compile checks, the default way and the tests whose primary component is X (E1's `components.py`), then
  the rest of BASE cheapest first; **C5k1**, **C5k2**, each program in 1 or 2 of the 26 other check ways and a seventh
  of the differential checks, by a seed; **C1f-r**, **C2-r**, C1f and C2 with rhc's tests out of BASE. Wall at `-j 14`
  is list scheduling, longest first (`sets.lpt_wall`), without the runner's `after` edges and the load.
- *Compiler mutants* (`mutants.py`, `mkmutant.py`, `mutrun.py`): the 68 of `tests/runner/compilermutantlist.sml`, each
  built as `tests/runner/compilermutants.sml:330-363` builds one, run through the check tier's own judges
  (`tests/runner/langchecks.sml:37-175`, emulated) in four phases: C, the compiles of tests/lang and tests/errors in the
  register, stack and typecheck modes, to the first that fails; R1, the programs whose register bytecode differs, in the
  default way; R2, at most 25 of them in the 26 other check ways; L, levels (`tests/runner/oracles.sml:84-188`,
  emulated) on at most 25 touched programs. A kill in C or R1 counts for every set, one in R2 or L for a set that holds
  the failing test. Compiles that run none of a mutant's sites (`E3/compiler/cov.jsonl`) are skipped: the compiler is
  deterministic (`docs/plans/compiler-determinism.md`).
- *The reference*: nightly #66's harness verdicts (`data/nightly66-mutants.tsv`): 55 LINT, 9 OTHER, 2 UNCAUGHT (M17,
  R05), 2 UNEXERCISED (E09, E11) [read].
- *Cache and rhc mutants* (`cachemut.py`), not run: a set kills one if it holds a test that the mutant's list names as
  failing for it (`caughtBy` in `tests/runner/cachemutantlist.sml` and `tests/runner/hsmutantlist.sml`).
- *Regression replay*: a catalogue entry is caught by a set that holds one of its failing check tests [counted]. H17 and
  H31 revert C17's fix (`fdee912cb4`) and G31's (`9beb29509`), without the tests the fixes added, and run as mutants
  (`data/replays.json`).

**Result.**

*The candidates* (`pareto.tsv`, `data/kills-per-set.tsv`). Wall is [estimate], every other figure [counted]. "n.m.":
killed only in levels, on programs the set does not hold: not measured, not estimated. Cache and rhc mutants: the lists'
claims (one cache mutant, U3, and five rhc mutants name no test). Coverage as in E3.

| Set | Tests | CPU-s | Wall -j 14 (s) | Compiler (of 68) | Cache (of 56) | rhc (of 57) | Regressions (of 9) | Faults (of 36) | Later (of 17) | Runtime lines (of 12,831) | Runtime arcs (of 9,952) | Compiler positions (of 54,229) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| C1 (the brief's) | 14,747 | 22,666 | 1,619 | 61 | 49 | 34 | 7 | 25 | 15 | 10,714 | 7,817 | 54,229 |
| C1f | 12,618 | 11,499 | 821 | 61 | 49 | 34 | 7 | 25 | 15 | 10,714 | 7,817 | 54,229 |
| C2 | 12,797 | 11,499 | 821 | 61 | 49 | 34 | 7 | 25 | 15 | 12,799 | 9,942 | 54,229 |
| C3 (in sample) | 12,602 | 11,499 | 821 | 59, n.m. 2 | 49 | 34 | 9 | 36 | 17 | 12,799 | 9,942 | 54,227 |
| C3t | 12,715 | 11,499 | 821 | 60, n.m. 1 | 49 | 34 | 8 | 35 | 16 | 12,799 | 9,942 | 54,229 |
| C4-compiler | 3,951 | 11,500 | 821 | 61 | 55 | 0 | 5 | 21 | 7 | 10,714 | 7,817 | 54,229 |
| C4-runtime | 21,686 | 11,499 | 821 | 59 | 13 | 17 | 4 | 17 | 10 | 12,799 | 9,942 | 47,103 |
| C4-basis | 12,313 | 10,215 | 730 | 57 | 49 | 34 | 7 | 26 | 15 | 10,714 | 7,817 | 47,103 |
| C4-rhc | 12,355 | 11,492 | 821 | 57 | 49 | 49 | 7 | 25 | 15 | 10,714 | 7,817 | 47,103 |
| C5k1 | 12,996 | 11,734 | 838 | 61 | 49 | 34 | 7 | 25 | 15 | 12,474 | 9,317 | 53,716 |
| C5k2 | 13,397 | 11,945 | 853 | 61 | 49 | 34 | 7 | 25 | 15 | 12,526 | 9,443 | 53,716 |
| C1f-r | 8,429 | 11,500 | 821 | 61 | 49 | 0 | 6 | 23 | 13 | 10,714 | 7,817 | 54,229 |
| C2-r | 8,610 | 11,499 | 821 | 61 | 49 | 0 | 6 | 23 | 13 | 12,799 | 9,942 | 54,229 |

- *Compiler mutants against the full harness* (`data/mutants-vs-harness.tsv`, `data/mutsum.log`) [counted]. The check
  tier, as emulated, kills 61 of the 68: 50 in a compile (C), 7 in the default way (R1), 2 in the five stack ways (S01,
  S02, on 12 of the 25 programs run), 2 only in levels (K01 on 10 of 25 programs, K02 on 19 of 25). The harness kills
  64: the check tier misses 3 of its LINT (L10, M19, T10) and none of its OTHER. 57 of the 61 die in BASE, which every
  candidate holds; only K01, K02, S01 and S02 set the candidates apart. mutrun cost 26,171 CPU-s for the 68
  (`mutdriver-*.log`).
- *How common the killing compiles are.* Phase C tries the compiles that run a mutant's sites in a seeded order, six at
  a time. For 27 of the 50 killed there, the first six held a failure; for 13, the first came after more than 100 (168
  to 966 of 1,140 to 1,884) [counted]: few programs kill those [inferred].

*The emulation holds* [counted]: on the good compiler, 20 compiles on the real VM, with the JIT and with `--jit=off` to
another path, gave the pccov VM's bytes, exit code and output (`data/detcheck.tsv`), and the judges failed none of 60
compiles, 324 runs and 6 programs' levels (`data/control.tsv`, `data/control-levels.tsv`); the one fault found, a
library path that gave E09 a false kill in levels, was fixed (`data/relevels.log`).

*Catalogued faults* (`pareto-missed.tsv`) [counted]. Of E1's 80 entries, 44 are faults of Rune (13 regressions, 24
expectations, 7 unclear); 36 failed a check test and are scored, the other 8 only nightly or elsewhere (C17, G44 among
them). C1f, C2, C5k1 and C5k2 catch the same 25 of the 36, as C1 does at twice the CPU: 7 of 9 regressions, 15 of the 17
first seen from 2026-11-04 on; C3t 35 and C3 36 (below). The 11 that C1f misses failed only tests outside the tests/lang
family over 10 CPU-s: `make/check-docs-generated` (31.6 CPU-s), `make/test-compiler-state` (20.6),
`budgets/register/bootstrap` and `budgets/stack/bootstrap` (18.4, 50.9), `lib/compiler/api` (33.2),
`heap/replay/compile-sigs/validate` (51.8) and `make/test-lsp-protocol` (411.5; G31). The first six cover ten of them
for 206.5 CPU-s. Raising BASE's bar from 10 to 60 CPU-s would add 242 tests and 4,671 CPU-s (BASE 14,429, over the
budget) and catch 35.

*History, in and out of sample* [counted]. C3 holds every failing test of the catalogue and catches 36 of 36, by
construction. C3t holds the tests of the 19 faults first seen before 2026-11-04 (67 tests, 42 outside BASE, 513 CPU-s)
and catches 16 of the 17 seen later, one more than C1f. Of the 17, 6 failed a test an earlier fault had failed; BASE
catches 5 of those, and the sixth is T02 (generated docs stale, again). The other miss, G31, failed a test no earlier
fault had.

*G31's sub-step.* G31 (first seen 2026-11-10) failed only `make/test-lsp-protocol` (411.5 CPU-s), which no candidate
within the budget holds [counted]. Its log names the step, stopped by the lint: the compile of
`bin/rune-lsp-workspace-tests.rbc` (`Makefile:432-433`), a prerequisite of `test-lsp-workspace` (`:442`), one of the
thirteen of `test-lsp-protocol` (`:456`) (`~/.cache/claude-rune-drafts/haskell98/impl/checks/batch6.log:6770-6772`)
[read]. Replayed (H31), that compile fails the same way; with the good compiler it costs 21.5 CPU-s [timed, load 35-39]
(`g31/g31.log`), about 22 CPU-s as a test of its own, 5 % of the target [timed]. Through tests/lang and tests/errors H31
is not caught (`data/replays-run.jsonl`): it changes none of the 401 register compiles that run its sites, and its
stack-way runs and levels pass (1,428 CPU-s) [counted].

*H17, the other replay* [counted]. C17, an internal error that failed only the nightly's `ffi/sdl/win32-contract`,
replayed the same way (H17), is not caught either (993 CPU-s); compiled by H17, the test its fix put in the check tier,
`lib/ffi/win32/mock/contract` (`tests/runner/tools.sml:1735-1738`, `:1814`; 3.7 CPU-s, in BASE), stops with C17's error.
Both replays say the same: the faults that escaped lived in large real programs the tests/lang corpus did not have, and
what catches a repeat now is the test the fix added.

*rhc's share* [counted unless marked]. BASE is 9,758 of the 11,500 CPU-s; the tests whose primary component is rhc (E1's
`components.tsv`) are 4,706 of it (5,101 tests), hs/* alone 4,247. Out of BASE (C1f-r), they leave room for 214
programs' differential checks instead of C1f's 58 (of 421); the 156 more add no kill and no coverage [counted]. C1f-r
loses the rhc mutants (34 of 57 to none) and G32 and G36, both in rhc's own code (`9c758ea40` changed
`src/rhc/world.sml`; G36 is the rhc library test `lib/language/haskell/hsiface` left behind by HsIface v2) [read]. No
measure sees the runtime code only Haskell programs reach. G44 (`18d1ceb16`, by which the collectors reduce selector
thunks, `runtime/gc/gc.h:242-299`) failed only hs/jit tests, nightly ones [read]. No run of tests/lang in E3's 27 ways
reaches that code: `gc_select` and `gc_shortcut_walk` (`runtime/gc/gc.h:248-261`, `:279-300`), 23 lines, are never run,
against 88 of the 130 lines of `gc.h` that are [counted, E3 `runtime/selector-lines.txt`]. One check suite is written
for it: `hs/selectors` (6 tests, 118.4 CPU-s; primary rhc), selector programs at five nursery sizes
(`tests/runner/hslang.sml:279-311`) [read]; two of its programs are among those G44 failed [counted]; whether it runs
`gc_select` was not measured. Selected by primary component, a milestone that changed `runtime/gc/` alone would run no
test known to reach that code [counted, `components.tsv`; inferred].

**What broke.**

- Nothing in Rune's code: no judge failed on the good compiler, and the compiler's output did not depend on the VM's
  mode or the output path (above).
- `make/test-lsp-protocol` is one test of 411.5 CPU-s over thirteen prerequisites; the only catch of G31 was its 22
  CPU-s compile step [timed]. Split (D's E6 prototype), that step could join a milestone set.
- The plan and the brief count 69 compiler mutants; `tests/runner/compilermutantlist.sml` at 778e32b691 has 68, as
  nightly #66's harness does [counted]. tests/lang has 407 programs, not the brief's 401 (E1's 11-30 run) [counted]: the
  six new ones have no CPU in E1's table, so five of E3's greedy pairs, with 32 of the lines, are in no candidate.
- A harness verdict is not a check-tier verdict: R04, LINT in nightly #66, the check tier kills only by a run, after all
  1,884 compiles pass [counted].
- About 50 stack compiles count as differing for every mutant that changes no stack code, while no register compile
  does. That points at the good stack bytecode's hashes, from E3's compiles with another library path [inferred]; it
  costs runs, not false kills.

**What it means.**

- *Where the kills come from.* 57 of the 68 compiler mutants die in BASE, 4 only in levels or the stack ways, 7 in
  nothing emulated; the 25 faults C1f catches are BASE's [counted]. Within the budget, fault-finding is decided by what
  BASE holds and which expensive tests join it, not by the differential sample or the ways.
- *D4: the set.* The evidence favours C3t's form: BASE; every check test that failed in a catalogued fault, whatever its
  CPU (513 CPU-s for the faults before 2026-11-04); E3's greedy runtime pairs (31 CPU-s); then the differential checks
  of as many programs as remain, E3's greedy order first and the rest by a seed so that every program comes round. C3t:
  11,499 CPU-s and 821 s at `-j 14` [estimate]; 16 of the 17 later faults against C1f's 15; the compiler mutants 60 of
  68 killed and K01 not measured, against C1's 61; every runtime line and compiler position the full check tier reaches
  but the 32 lines of the six programs E1 has no CPU for [counted]. The sample must hold levels and a stack way: S01 and
  S02 die only there, on about half the programs [counted]. *The strongest argument against:* the real faults that
  escaped (G31, and C17 as H17 replays it) each lived in one large program, and a sample of 58 of the 421 programs holds
  a given one with probability 0.14 [inferred]. And history's gain out of sample is one fault (T02) of 17 [counted]: a
  small count to spend 513 CPU-s on.
- *D4: hs's share.* BASE fits within the budget with rhc's suites and the history tests, and taking the suites out buys
  nothing measured here and loses the rhc mutants and two faults, G32 and G36, which the owner rule would still catch in
  rhc's own milestones [counted]. So no measure argues for selecting rhc's suites by component now; if the budget
  tightens, select them so but keep `hs/selectors` (6 tests, 118.4 CPU-s) [counted; inferred]. *The strongest argument
  against:* rhc's suites are 4,706 CPU-s, 41 % of the budget, and on every measure here catch only rhc's own faults;
  what they might catch in the compiler (a miscompiled rhc, as G31 was a miscompiled LSP) and the runtime (G44's code)
  no measure here saw [counted; inferred].
- *D11: the guard.* The measure: (1) the compiler mutants through the check tier's own judges, per set, as here (no kill
  estimated); (2) the catalogue, per set, replayed for real where the fix reverts cleanly; (3) the runtime lines and
  branches and compiler positions of the set's tests/lang runs against the full check tier's. The bar: the set kills
  every mutant the full tier kills (61 of 68 here), and only those killed outside C and R1 need running per set (K01,
  K02, S01, S02: 2,163 CPU-s here); no catalogued fault the full tier catches is missed without a recorded decision; as
  a floor, no line or position the full tier reaches is left unreached. Re-measured: coverage nightly (about 4,100 CPU-s
  for the runtime and 1,324 for the compiler [timed]); the mutants weekly or when the compiler's sources change (26,171
  CPU-s for all 68 here, pruned by coverage [counted]); the catalogue at each new entry. *The strongest argument
  against:* within the budget every set makes the same compile kills and, but for six programs, the same coverage; only
  4 mutants and 36 faults tell them apart [counted]. Such a bar guards against dropping the compile checks, not against
  the wrong sample or a missing expensive test.

**What would have flipped it.** Mutants killed in another way or a differential check on one or two programs only, which
a seeded sample would miss (those here fail on about half the programs); catalogue misses among tests/lang's ways rather
than among expensive tests outside it, which would make way sampling the lever; C1f-r's 156 extra programs killing a
mutant or reaching code C1f does not; C3t catching no more out of sample than C1f. None of these happened [counted].

**Not established.**

- Kills by tests outside tests/lang and tests/errors (the Basis tests, the bootstrap, the libraries' examples, the LSP,
  rhc) and by the units, units-stack and positions checks, which were not emulated: a set's kills are a floor. Levels
  and the other ways ran on at most 25 programs a mutant, and phase C stops at the first failing compile, so which other
  programs kill a mutant is not known.
- The cache and rhc mutants' kills: their lists' claims, not runs.
- What the tests under 10 CPU-s outside the tests/lang family (8,752 of BASE's 9,758 CPU-s) each add: only the catalogue
  scores them (23 of the 36 faults).
- What rhc's suites catch outside rhc: no compiler mutant ran through them, and E3 did not measure their coverage of the
  runtime.
- The harness's 2 UNEXERCISED and 2 UNCAUGHT mutants, and every mutant mutrun did not kill, in the tests not emulated.
- Wall at -j 14 is list scheduling over E1's CPU, not a run.

### E3. Which ways and programs add coverage

**Question.** Of the check tier's runs of tests/lang, which (program, way) pairs add to what the C runtime's code is
run, and which programs add to what the compiler's code is run? Answer first for each way given all the others, then
for a greedy cover; for the compiler, compare the compile ways with the differential checks.

**How.** Agent B, tree `tt-b` at 778e32b691; files in `results/E3/` (the README gives the commands).

- The runtime: gcov builds of the six VM variants the 27 non-host check ways run (`cov.mk`), put in place of
  `bin/runevm*` by wrappers (`cov-wrappers.sh`), with `cov-exit.patch` so that a run ending by `_exit` keeps its
  counters (*What broke*). The tier's own runner ran the ways in five batches (`covrun.sh`); `gcovfast.py` read each
  run's counters (against gcov's JSON: every line gcov reports and 19 more, none fewer [counted]) and `rtcov.py`
  gave each run its (way, program). The six heaviest programs (`rt.gc_stress`, `rt.limit_heap`, ...) ran in 17 of
  the 27 ways, not in the small-heap `--gc-verify` and incremental-cycle ways where they cost E1 most. tt-b has no
  `bin/runevm-native`: the two native ways were not measured. All 11,768 tests run passed under gcov [counted].
- The compiler: the census VM (`Makefile:1149-1158`) writes `pcs.bin`, the executions of each instruction
  (`docs/census.md:182`), but costs 4.5-37.7 CPU-s a compile, 8 to 16 times the prototype [timed, load 35-55]. The
  prototype (`cov-exit.patch`, second part) is the same hook (`runtime/register/reg_loop.h:26`) marking one byte per
  instruction start instead of counting; on one compile it marks the same 47,677 instruction starts as the census
  VM, at 0.53 CPU-s against 4.2 [counted; timed, load 35]. `compcov.py` compiles each program on this pccov VM as
  the check tier does, and `rbcmap.py` maps what ran onto bin/rune.rbc's functions and positions. The modes: `reg`,
  `stack`, `tc` (`--typecheck-only`), and four of levels' nine builds: `O2` (`-O2 --lint`), `UL` (units with a
  cache), `U2W` (units, whole) and `sO0` (stack, Mid round trip). Every program of tests/lang (407) and tests/errors
  (221) in `reg`; a stratified sample of 60 of tests/lang in all seven modes, and 30 of tests/errors in `reg`, `stack`
  and `tc` (`compiler/items.txt`).

**Result.**

*Part 1, the runtime* (`runtime/summary.txt`, `ways.tsv`, `pairs.tsv`, `greedy*.tsv`). The five batches took 3,513
CPU-s with gcovfast's reading, and the gcov builds 607 [timed, load 33-59]. Every run was attributed: 10,929
(way, program) pairs, 27 ways by 407 programs less the 60 left out. Figures below are [counted]; CPU is E1's 11-30
CPU of the pair's test `lang/WAY/P`.

- The runtime's elements in the six VM builds: 17,430 lines and 21,173 branch arcs. The check ways' runs of tests/lang
  cover 12,831 lines (73.6 %) and 9,952 arcs (47.0 %).
- Each way given all the others: 16 of the 27 cover no line or arc that no other way covers (`ways.tsv` names them).
  The other 11, by lines / arcs of their own: `register-escape-nursery0` 117 / 147, `register-callret` 50 / 56,
  `register-escape-mark` 31 / 16, `register-escape-jit` 19 / 63, and seven with less.
- Whole ways in a greedy order (`greedy-ways.tsv`): `register-escape-low-pause` alone covers 19,734 of the 22,783
  elements (86.6 %); 14 ways reach them all; the other 13 add nothing as whole ways.
- Pairs: 10,911 of the 10,929 cover nothing that no other pair covers. The other 18 hold the 32 lines and 74 arcs
  that only one pair covers; all 18 are `rt.*` or `basis.*` programs, in the escape VM's ways (10), `register-gcbits`
  (4), the stress ways (2) and the cycles ways (2).
- The greedy covers: by gain, 167 pairs cover everything all 10,929 cover, for 147 CPU-s; by gain per CPU-s, 196
  pairs for 30.9 CPU-s, against 1,256 CPU-s for all the pairs measured and 4,854 for the 27 ways in E1 (3,598 of it
  the 60 pairs left out).

*Part 2, the compiler* (`compiler/summary.txt`, `modes.tsv`, `programs.tsv`, `greedy-*.tsv`, `files.tsv`). The
1,048 compiles took 1,190 + 134 CPU-s, 755 s wall at `-j 3` [timed, load 38]; every figure below is [counted].

- Some compile entered 5,881 of bin/rune.rbc's 8,406 functions (70.0 %) and ran 54,229 of its 85,606 positions
  (63.3 %); of the compiler's own sources, 5,520 of 7,816 functions and 43,320 of 65,776 positions. What no compile
  runs is mostly the driver's options the tests do not give: `lib/compiler/driver/plan.sml` (none of 822 positions),
  `src/driver/main.sml` (1,048 of 2,443), ... (`files.tsv`).
- Programs that add nothing: in the compile modes (reg for all 628 programs, stack and tc on the sample), 588 enter
  no function that no other program enters and 482 run no position of their own. A greedy cover reaches 90 % of the
  functions with 6 programs, 99 % with 39, all with 73; of the positions, 7, 78 and 207. Two programs that build
  units do most of the work: `mod.dynamic.functor_export` (3,644 functions) and `err.flex_later_file_units` (746
  more).
- The modes over the 60 programs of the sample (functions / positions; what no other mode runs):

  | Mode | Functions | Positions | Only this mode | CPU-s (pccov VM) |
  |---|---|---|---|---|
  | reg | 3,905 | 35,360 | 0 / 0 | 83 |
  | stack | 3,862 | 34,923 | 6 / 87 | 81 |
  | tc | 1,840 | 17,164 | 14 / 86 | 37 |
  | O2 (`--lint`) | 3,925 | 35,658 | 0 / 0 | 80 |
  | UL | 4,754 | 42,754 | 291 / 2,454 | 76 |
  | U2W | 4,905 | 44,740 | 97 / 918 | 222 |
  | sO0 | 3,096 | 29,497 | 134 / 1,597 | 147 |

- The differential checks against the compile checks: beyond everything the 808 compiles of the compile modes run
  (5,133 functions, 47,103 positions), the four differential modes of the 60 programs run 748 functions and 7,126
  positions more, 13 % of all the positions any compile runs: UL 4,692, U2W 3,143, sO0 1,626, O2 82. They are the
  units' machinery and the Mid round trip (`unitbasis.sml` 1,414, `midtext.sml` 1,186, ...). One program's four
  builds (`rt.equality_interrupt`) run 6,674 of the 7,126; 14 programs run them all (`greedy-diff.json`).
- mutrun.py's proxy for a program's unmeasured stack or tc compile (its reg compile's positions plus what measured
  compiles of the mode add) misses, left one out on the sample, 7 positions of 3 programs for stack and 8 of 1 for tc
  (`proxy.tsv`). Two mutants have sites among the 8 (E01, E08), but every reg compile runs those sites, so the proxy
  prunes no compile of theirs.

**What broke.**

- A gcov build of the VM loses the counters of every run that ends by `Posix.Process.exit`: `sys_exit_now` calls
  `_exit` (`runtime/sys/sys_posix.c:839`). Any coverage of the runtime needs `cov-exit.patch`'s first part or its
  like [read].
- `pcs.bin` is "u64 per byte of code" (`docs/census.md:182`), but its length is the VM's `code_len`, 59 bytes more
  than the code section of `bin/rune.rbc`; a reader that checks the file's length against the .rbc's rejects it
  (compcov did, at first) [counted].

**What it means.**

- *D4, ways.* For the C runtime's lines and branches, the 27-way matrix is redundant: 16 ways add nothing that the
  other ways do not, 13 add nothing as whole ways once 14 are run, and 196 pairs costing 31 CPU-s cover what all
  10,929 measured pairs cover [counted]. Coverage is the weak measure here, though: the stress, cycles and small-heap
  ways exist to change when the collector runs, not which lines it runs, and the JIT ways run machine code gcov does
  not see [inferred]. So E3 bounds what a way can add in code reached and favours keeping a way in a milestone only
  where it adds a fault-finding measure (E2), not on coverage alone.
- *D4, programs.* The compile checks are cheap (1,866 compile checks, 932 CPU-s of BASE, as E2's `pareto.py` defines
  them over E1's `tests-check.tsv`) and 588 of the 628 programs add no function to them; but E2's mutants die mostly in
  those compiles, on programs coverage calls redundant: 50 of the 68 die in a compile, and for 13 of those the first
  failing compile came after more than 100 of the 1,140-1,884 compiles that run their sites, in a seeded random order
  (few programs kill them); the program found was in the 73 of the greedy cover of functions for 5 of the 13 [counted].
  Coverage does not justify dropping compile checks. For the differential checks it is the other way: one program's
  builds run 94 % of the code they add; more programs add only different inputs to it, which only a fault-finding
  measure can price.
- *D11.* Both measures are cheap enough to re-measure on a schedule: the runtime's, 3,513 CPU-s of gcov runs and 607
  of builds; the compiler's, 1,324 CPU-s for 1,048 compiles on the pccov VM [timed]. Neither predicts fault-finding,
  so as a guard each is a floor (no code the full tier reaches goes unreached by the milestone set without a
  decision), not the bar.

**What would have flipped it.** A way whose own lines ran to hundreds would have argued for keeping it on coverage
alone; the most is `register-escape-nursery0`'s 117 lines and 147 arcs [counted]. Differential checks whose extra code
depended on the program would have made their greedy order matter; one program gives 94 % of it. Neither flipped.

**Not established.**

- The coverage of the 60 heavy pairs left out; they may hold code of their own (`rt.limit_heap` is among the 18
  pairs with code of its own in other ways) [counted].
- The native ways (no `bin/runevm-native` in tt-b), the hosts' ways (out of scope) and the typecheck ways (no run).
- Runtime code reached only from outside tests/lang (tests/hs, the FFI suites, the REPL, the LSP): the shares above
  are of what tests/lang reaches, not of the runtime.
- The compiler's stack and tc compiles were measured on 90 programs and its differential modes on 60; four of
  levels' builds stand for all nine; the units check's own builds (`tests/runner/oracles.sml:654-720`), units-stack
  and the positions check were not measured. They can only add to the differential checks' share.
- tests/hs: the same wrappers, and the pccov VM under `bin/rhc` (`Makefile:830-832`) mapped by `rbcmap.py`, would
  measure it; at E1's 6,517 CPU-s for rhc's check tests and the 1.64 times E1's CPU that tests/lang's runs took
  under the gcov builds, about 3 CPU-h [estimate].

### E4. Content-keyed result reuse

**Question.** Can the runner skip a test whose inputs have not changed since a recorded pass, how much would that
skip on the commits Rune actually makes, and is a key built from what a test's command names sound? **Settles:** D3;
bears on D5, D6 (the hosts' oracle outputs) and D8 (a CI cache).

**How.** Agent C, tree `tt-c` at 778e32b691, prototype `reuse-prototype.patch`; every file named below is under
`results/E4/` (the README gives the commands). Five parts:
- **E4.1, hit rates** (`work/`, `pairs/`). Each commit's compiler, compiled from `git archive` at stage 0 as the
  Makefile does (`Makefile:2105-2109`), compiled every program of its `tests/lang` and `tests/errors` for both
  targets, and two commits' outputs were compared. Commits: the five of origin/master's 20 first-parent merges
  #78-#100 that change the compiler's closure or the Basis, and the eight of lifting-limits' 17 integration commits
  that do, with their parents: 13 pairs, and one pair that changes neither.
- **E4.2, what a test reads** (`strace/`): 31 tests across 27 suites under `strace -f`; every check suite classed.
- **E4.3, the prototype** (`reuse/`): runs of a sample with reuse off and on, after planted changes.
- **E4.4, the hosts' oracle tests** (`hosts/`): which inputs of the host tests changed, night by night.
- **E4.5, by kind of commit** (`classes/`): every commit since 2026-10-01 classed by what it touched.

**Result: the binaries carry the commit** [counted]. `runevm` and `bin/rune.rbc` embed the version, the commit's
short hash with `-dirty` for an edited tree (defect 21): built from the same sources, tt-base's `bin/runevm` and
tt-c's differ in 15,119 bytes, `runevm-stack` in 11,042 (`cmp -l`); within one tree and version the build is
reproducible (`reuse/R4/repro.txt`). So a key over their bytes changes at every commit, whatever the commit touched.
The compiler already has the key a cache needs: `Config.identity`, a hash of its plan closure
(`scripts/gen-version.sh:55-66, 113`), which the unit cache keys on (`lib/compiler/driver/unitcache.sml:8-10`); the
runtime has none [read].

**Result: hit rates (E4.1)** (`pairs/summary.tsv`; [counted]). Compiling a commit's compiler at stage 0 took 8-25
CPU-s, its 1,114-1,256 compiles 380-652 CPU-s (`work/driver.log`; [timed, load 30-61]). The stage-0 compiler makes
the bytes the Makefile's `bin/rune` makes (41 of 41 programs, `reuse/R1/rbc-hashes.tsv`). Of the 20 merges on
master, 15 change neither the compiler's closure nor the Basis (`pairs/master-pairs.tsv`), and so make the same
bytes, as the one such pair measured shows (the lifting-limits tip against merge #95: 401 of 401). Where the compiler
or the Basis changed:

| Pair | compiler / Basis / runtime files | lang identical, register | stack | fingerprint-only, differs (register) | errors identical |
|---|---|---:|---:|---|---:|
| master #83 linting (`c4a0aa7695..c84611f8f9`) | 61 / 1 / 2 | 60 / 353 | 62 / 353 | 0, 293 | 204 / 204 |
| master #86 build-system-v2 (`c84611f8f9..ce890b08f8`) | 66 / 2 / 3 | 358 / 359 | 358 / 359 | 0, 1 | 209 / 209 |
| master #90 haskell98 (`ce890b08f8..102b32eab3`) | 70 / 3 / 54 | 0 / 370 | 0 / 370 | 59, 311 | 219 / 219 |
| master #95 lifting-limits (`102b32eab3..fb0af07f2a`) | 6 / 15 / 53 | 0 / 375 | 0 / 375 | 54, 321 | 220 / 220 |
| master #100 big-adts (`fb0af07f2a..778e32b691`) | 36 / 0 / 20 | 0 / 401 | 0 / 401 | 317, 84 | 221 / 221 |
| lifting-limits M2 (`102b32eab3..232c5cfc39`) | 2 / 0 / 2 | 379 / 379 | 379 / 379 | 0, 0 | 220 / 220 |
| lifting-limits M1 (`232c5cfc39..6e83451bdd`) | 0 / 1 / 10 | 384 / 384 | 384 / 384 | 0, 0 | 221 / 221 |
| lifting-limits M3 (`6e83451bdd..63c502e781`) | 0 / 3 / 14 | 290 / 385 | 290 / 385 | 0, 95 | 221 / 221 |
| lifting-limits M8 (`63c502e781..7626d79933`) | 1 / 1 / 4 | 74 / 392 | 74 / 392 | 0, 318 | 221 / 221 |
| lifting-limits M4 (`7626d79933..4d7dfde2d5`) | 0 / 2 / 20 | 396 / 396 | 396 / 396 | 0, 0 | 221 / 221 |
| lifting-limits M7 (`4d7dfde2d5..c8f26c9c2c`) | 3 / 2 / 21 | 0 / 397 | 0 / 397 | 374, 23 | 221 / 221 |
| lifting-limits M5 (`c8f26c9c2c..f925056c1b`) | 4 / 12 / 7 | 0 / 397 | 0 / 397 | 54, 343 | 221 / 221 |
| lifting-limits M6 (`f925056c1b..f86b0468f6`) | 1 / 5 / 28 | 398 / 398 | 398 / 398 | 0, 0 | 221 / 221 |

A program counts when it is in both commits and its own files did not change; "fingerprint-only" bytecode differs
only in the header's instruction-set fingerprint, a hash of every instruction and primitive
(`src/isa/isagen.sml:44-51`) that a VM checks before it runs a program. The outcome is near all or nothing. A new
instruction or primitive moves every program's bytes, though most programs' code is the same (#100's `SWITCHINT`,
M7). A change to Basis code that programs link moves most programs' code (M5: 343 of 397; M8's IntInf: 318 of 392).
A change that reaches no program's code moves nothing (M1, M2, M4, M6; #86 moved one program of 359). Over the 13
pairs the identical share h has mean 0.470; it is 0 in 5, and 1 or within one program of it in 5 [counted]. The
error tests' output did not move in any pair, but an error test is its compile, which a key over the compile's
inputs cannot use. The runtime changed in 6 of the 20 master pairs and 8 of the 17 lifting-limits pairs, and in 12
of the 13 pairs where the compiler or the Basis changed (all but M2; `pairs/campaign-pairs.tsv`).

**Result: what a test reads (E4.2)** (`strace/summary.tsv`, `strace/classes.tsv`; [counted] for the traced jobs,
[inferred] for the suites classed by their commands). The 31 tests and the 9 they wait for ran 40 jobs; four first
failed for want of a tool `make check` builds and `make` does not (`Makefile:2367`), and two still failed (defect 15).
Suites traced hold 70.9 % of the check tier's CPU, those classed by a skip reason 13.6 %, those classed by their
commands 15.4 %. No traced job used the network or signalled a process outside its own tree. Every job gets the
runner's whole environment (`lib/test/runner/run.sml:129-134, 189-191`); the sources read 75 variables by name, 13 of
them outside the prototype's key (`strace/envvars.txt`). Three classes:
- **Declarable** (15.5 % of the check tier's CPU): a lang run way reads the one bytecode its command names; a
  compile, an error test or `lang/typecheck` reads the compiler, the program, the Basis files it uses,
  `rune.workspace` and the tree's `.rune` unit index (which 18 of the 40 jobs touched).
- **Hard to declare** (56.5 %): every job that runs `bin/rune-test SUBCOMMAND` (levels, units, hs, doc, ...) reads
  about 300 of the tree's files, because the runner builds its whole inventory; others share state through
  `lib/cache`, the `.rune` index or the run's directory. A key over "the inventory" reruns them on any test's edit;
  a key by hand misses what the subcommand really uses.
- **Impure** (28.0 %): `make/check-codecs` ran 139 processes, read the main checkout's `.git` and rewrote
  `bin/rune-stack`; the host suites need `~/.local/rune-hosts`, outside the tree; terminal needs a pty.

**Result: the prototype (E4.3)** (`reuse-prototype.patch`, `reuse/runs.tsv`). With `--reuse`, the runner skips a
test tagged `reuse` with the verdict REUSED when its key, a SHA-256 of the machine, the runner, the test's command,
limits, tags and kept environment and the content of every file it names, is in the file of passes. Compiles are not
keyed: the runs read what they write. `--reuse-check` runs every hit and reports one that then fails as
REUSE-UNSOUND. The patch adds 226 lines to the runner and 16 to the inventory.

The sample is every tenth program of `tests/lang` (41 of 407) and `tests/errors` (23 of 221) in their check-tier ways
but the host ways: 1,304 tests with the runner's 5 canaries, 1,217 of them keyed [counted]. The 12 ways that run
`bin/runevm-gcbits`, `-cards`, `-escape` and `-stack-escape` (492 tests) failed in every run with exit 127 (defect
15). The runs, at `-j 3` ([counted] for tests, [timed, load in the table] for times):

| Run | What | Ran and passed | Reused | Failed | Jobs' CPU (s) | Wall (s) | Whole run CPU (s) | Load |
|---|---|---:|---:|---:|---:|---:|---:|---|
| R0 | reuse off | 812 | 0 | 492 | 159.2 | 136.2 | 188.7 | 22-25 |
| R1 | `--reuse`, no passes recorded | 812 | 0 | 492 | 164.5 | 101.8 | 208.5 | 32-37 |
| R2 | `--reuse`, nothing changed | 87 | 725 | 492 | 82.8 | 66.1 | 120.0 | 35-37 |
| R3 | `--reuse-check` (725 hits run) | 812 | 0 | 492 | 168.5 | 102.5 | 212.8 | 33-34 |
| R6 | `--reuse`, one `.expected` changed | 88 | 709 | 507 | 92.2 | 61.7 | 120.4 | 33-35 |
| R4 | `--reuse`, runtime changed | 812 | 0 | 492 | 157.3 | 142.2 | 197.0 | 36-38 |
| R5 | `--reuse`, compiler changed | 197 | 615 | 492 | 132.7 | 105.1 | 162.8 | 22 |

- **Nothing changed** (R2 after R1): every keyed pass was reused, 725 of 725; the whole run's CPU fell from 188.7 s
  (R0) to 120.0 s, and what still ran is the compiles (70.6 CPU-s). Computing 1,217 keys costs at most about 15
  CPU-s, within the runs' spread [timed]. **Soundness** (R3, `--reuse-check`): the 725 hits ran again; all passed.
- **A planted change to a keyed input** (R6, a line added to `tests/lang/basis.array_ops.expected`): the 16 tests
  keyed on it ran and the other 709 were reused; the 15 run ways that read the file failed, as they should.
- **Runtime only** (R4, runevm's usage text changed, `runtime/main.c:14`): nothing was reused, 0 of 725, since every
  keyed test names the VM, directly or through `bin/rune`.
- **Compiler only** (R5, the compiler's help text changed, `src/driver/options.sml:156`): the 110 tests keyed on the
  compiler and the compiles ran, and the 615 run ways were reused: every program's bytecode came out as in R2 (82
  of 82).

So the key is sound on the sample, and its early cutoff works within a tree: a compiler change that leaves the
bytecode alone reruns the compiles and the error tests and nothing downstream. The stack bytecode of R1 matched
E4.1's in 5 of 41 programs: 36 of 41 name the Basis files by the tree's absolute path (defect 22), so a key over
stack bytecode holds within one tree and nowhere else [counted].

**Result: the hosts' oracle tests (E4.4)** (`hosts/summary.tsv`; [counted] for the changes, [estimate] for the
shares, which assume a nightly on each day's last master commit and weight each test by its median CPU over nightly
#52-#66). A host test's inputs are its program, the suite's shared files, the harness, the host's pinned version
and, for xc1, Rune's Basis (`scripts/hostreuse.py`). Over 66 nights from 2026-10-02 to 2026-12-06:

| Kind | CPU a night (s) | Reusable, verdict cached | Reusable, output cached |
|---|---:|---:|---:|
| `lib-hosts/*` | 3,017 | 68.1 % | 81.8 % |
| `matrix/native-*` | 3,619 | 71.1 % | 78.6 % |
| `matrix/xc1-*` | 3,445 | 64.0 % | 66.9 % |
| all three | 10,080 | 67.8 % | 75.6 % |

On the 36 nights whose master had changed since the night before, the shares are 41.0 % and 55.2 %. A host's pin
changed once in the 66 days (MLKit 4.7.25, 2026-10-14); what reruns the host tests is the harness, Rune's Basis, and
`deviations.txt`, which changes the verdict but not what the host printed. 32 of the 66 nightly runs ran on the
commit of the run before (`hosts/nightly-runs.tsv`) [counted]. One of those found what a reused pass would have
hidden: nightly #50 failed on the commit #49 had passed, and #51 passed it again, an SML/NJ 2026.2 flake (fault C21
of `results/E1/catalogue.md`) [read].

**Result: by kind of commit (E4.5)** (`classes/projection-summary.tsv`; [counted] for the classes, [estimate] for
the shares). 1,195 commits since 2026-10-01: origin/master's 72 first-parent commits, the 1,102 first-parent commits
of the campaign branches its merges brought in, and the haskell2010 branch's 21, each classed by the most
far-reaching area it touched. The model splits the check tier's 48,741 CPU-s into seven groups by what a test runs
and reruns a group whole when a commit touches one of its areas; the lang run ways (5,019 CPU-s) rerun on a compiler
or Basis change only for the share 1 - h of programs whose bytecode changed, with h = 0.470, the mean over the 13
pairs (`scripts/projection.py`). Keys are assumed free of the version, which today's are not.

| Kind (branch commits) | Commits | Check tier reused, content keys | Same, h = 1 | Path selection (h = 0) |
|---|---:|---:|---:|---:|
| docs | 225 | 100 % | 100 % | 100 % |
| tests | 91 | 100 % | 100 % | 100 % |
| tools (`src/` tools, `scripts/`, `Makefile`, ...) | 251 | 54.8 % | 54.8 % | 54.8 % |
| compiler | 207 | 4.2 % | 8.9 % | 0 % |
| basis | 23 | 4.8 % | 10.3 % | 0 % |
| compiler and runtime | 70 | 0 % | 0 % | 0 % |
| runtime | 58 | 0 % | 0 % | 0 % |
| all 1,102 (with rhc, inventory, library, runner and 3 others) | | 45.9 % | 46.9 % | 45.0 % |

The rows left out are in `classes/projection-summary.tsv`. On origin/master's 72 first-parent commits the shares
are 28.9 %, 29.4 % and 28.4 %. The last column is selection by path at the grain of these groups, not today's
`--changed` (E1.5). What content keys skip is mostly what such a rule skips too: a commit that touches no code.
Keying by content adds 0.9 points over the branch commits, all of it in the lang run ways after a compiler or Basis
commit that leaves the runtime alone; with h = 1 it would add 1.9.

**What broke / defects.** Items 1 and 2 are defect 21 of *Appendix: defects*, item 3 is defect 22 and item 4 is defect
15.
1. **The version is in every binary** (`scripts/gen-version.sh:36-48, 112, 136-142`; `runtime/main.c:228`,
   `runtime/prims.c:3157`), so no key over the binaries holds from one commit to the next, nor between a clean and an
   edited tree. Reproducer: `cmp -l tt-base/bin/runevm tt-c/bin/runevm | wc -l` gives 15,119 for the same sources.
2. **Every object of the VM depends on `runtime/version.h`** (`VM_HDRS`, `Makefile:181`, used by every
   `build/librune/%.o` at `Makefile:1010`), though only `runtime/main.c:2` and `runtime/prims.c:5` include it: every
   new commit, and the first edit after one, recompiles the whole runtime.
3. **Stack bytecode names the tree's absolute path** (`bin/rune-stack`, `Makefile:98-104`), so it differs between
   worktrees and machines, and `tests/out` is shared by every run in a tree (`tests/runner/lang.sml:21-26, 258`).
4. **A test whose VM or tool is missing fails instead of being skipped.** The ways of `tests/runner/lang.sml:134-149`
   name `bin/runevm-gcbits`, `-cards`, `-escape` and `-stack-escape`, which only `check-tools` builds
   (`Makefile:2363`), and `wayNeeds` (`tests/runner/lang.sml:382-384`) declares no need for them; likewise
   `repl-protocol`, `budgets`, `heap` and `native` need `bin/rune-protocol-check`, `rune-budget`, `rune-heap-check`
   and `rune-native-check` (`Makefile:2367`), and `repl-protocol` and `heap/census` need `bin/rune-repl` and
   `bin/runevm-census` (`tests/runner/replprotocolchecks.sml:20`, `tests/runner/heapchecks.sml:40`). Reproducer: in
   a tree built by `make` alone, `bin/rune-test run 'lang/register-gcbits/basis.array_ops'` fails with exit 127
   (`reuse/R1/run.txt`), where a host test is skipped with "needs mlton (run: make hosts ...)".

**What it means.**
- **D3.** The evidence favours **A, no general result reuse in the runner**, with one narrow use under D6: the hosts'
  oracle outputs. A key over the binaries reuses nothing from one commit to the next (defect 21); keys that hold
  across commits need changes outside the runner (the version out of the binaries, or a runtime identity beside
  `Config.identity`, and defect 21). Even then, content keys mostly reuse what a rule on paths already skips; their
  own gain, the bytecode's early cutoff, reaches only the lang run ways (10 % of the check tier), only after a
  compiler or Basis change that leaves the runtime alone (1 of the 13 measured). And 84.5 % of the check tier's CPU
  is in tests that are hard to declare or impure, which a key must take whole or get wrong.
- **The strongest argument against** is the developer's own loop: on one build, after an edit to tests or docs or a
  rerun, the prototype skips every keyed pass soundly (R2, R3), at 242 lines. But the runner has `--failed` and
  `--affected` for that loop (`lib/test/runner/cli.sml:60-90, 116-127`), the compiles it cannot skip are nearly half
  the sample's CPU, and a stale pass is a cost a level's guarantee (D1) cannot carry.
- **D6.** The hosts' oracle tests are where reuse pays: about 10,080 CPU-s a night [estimate], 67.8 % reusable with
  the verdict cached and 75.6 % with the output cached and judged again. The evidence favours caching their outputs,
  not their verdicts, keyed as `scripts/hostreuse.py` lists, and running them whole at each campaign's close.
- **D5.** Nothing changes: each of the five master merges that changed the compiler (#83, #86, #90, #95, #100) changed
  the runtime too, so at a campaign's merge reuse would skip nothing of the campaign set that runs a VM.
- **D8.** A CI cache of results needs about 120 bytes a test, some 4 MB for the check tier's 33,072 tests [estimate],
  well inside GitHub's 10 GB a repository, whose entries unused for 7 days are evicted (GitHub Docs, *Dependency caching
  reference*, https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching). A key must name
  the runner image (`results/S`). A nightly on an unchanged commit should run, not reuse: one of 32 found a host flake
  (C21).

**What would have flipped it.** A high h on the merges, with compiler changes that left the runtime alone: early
cutoff would then skip most of the lang run ways at every merge. It did not: h was 0 in 5 of the 13 compiler or Basis
pairs measured, and 12 of the 13 changed the runtime too. Keys that hold across commits in today's tree would also
have flipped the first finding; they do not.

**Not established.**
- h for single branch commits: only merges were measured; a branch's own commits are smaller and may leave more
  bytecode alone (the projection's h = 1 column caps what that could add).
- The hs suites' outputs (rhc's bytecode and unit files), which plan.md's E4 names: not compiled across commits.
- The prototype in the 12 ways of the variant VMs (missing binaries) and across real commits (defect 21); how the
  suites classed by their commands would trace; whether a key over the whole inventory would ever hit on a branch
  that edits tests.

### E5. What breaks without the non-Rune hosts

**Question.** With MLton, Poly/ML, SML/NJ and MLKit absent, what of the build, the tools and the check tier still works?
Which check tests need a host, directly or through a tool that prefers a host's build? Do Rune's own builds of runeopt,
runeisa and runedoc do the MLton builds' work, as fast and to the same bytes? What should stage 0 be (D6)? And what must
change in `make hosts`, `make doctor`, `fetch-hosts.sh`, `cloud/SETUP.md` and the session hook?

**How.** Agent D, in a fresh worktree `tt-d-nohost` at 778e32b691, built from nothing inside a private mount namespace
that hides every non-Rune host (`nohost.sh`); the Rune v0.1 release stays, which `scripts/boot-host.sh:44-58` picks
first. The tree was never edited. Agent D ran `make all`, `make -k check-tools` and both doctors there, listed each
check test's needs (`list-needs.patch`, which prints `Test.requires`), ran the tests that use a host build when there
is one, compared MLton's and Rune's builds of runeopt, runeisa and runedoc in `tt-d`, timed the bootstrap step by
step and sized compiler images as a seed (the README gives the commands). C1 and C2 are the full `make check` runs of
2026-11-30 (-j 15) and 2026-12-01 (-j 8) that every experiment uses.

**Result: the build.** `make all` with no host passes: 351.6 s of CPU, 252 s of wall at -j 4, and `bin/rune.rbc` is
byte-identical to tt-base's [timed, load 30] (`make-all.log`). `make -k check-tools` fails after 982 s of CPU at
exactly six prerequisites, the stamps `build/.doctor-<host>` (`Makefile:613-615`), so 19 binaries are not made:
`bin/{rune,runedoc,runeopt}-<host>` for the six hosts and `bin/runeisa-mlton` [timed, load 44]
(`check-tools-missing.txt`). `make doctor` exits 2 with "10 required item(s) missing", the hosts' compilers (defects)
[counted]. The runner's own doctor finds 26 capabilities for the 33,616 check tests and 6 missing, `bin/rune-<host>`
for each host (`tests/runner/main.sml:135`): no check test needs an installed host, only a host's build [counted].

**Result: the tests that need a host.** 6,890 check tests require a host build [counted]
(`check-tests-needing-hosts.txt`, plus `runner/matrix-cache-faults`):

| Group | Tests | What the host build does | Defined at |
|---|---|---|---|
| `compile/<host>`, `lang/host-<host>`, `errors/<host>` | 6 x 407, 6 x 407, 6 x 221 | compiles tests/lang to stack bytecode, compared, and runs it; refuses tests/errors as Rune does | `tests/runner/lang.sml:113-117,371` |
| `cross/*` | 671 | seven builds of the compiler (and of runedoc, runeopt) make the same bytes | `tests/runner/oracles.sml:767,1468-1478` |
| `compiler/<host>` | 6 | a host build compiles the compiler | `tests/runner/tools.sml:1855,1862-1863` |
| `scenarios/install/{mlton,smlnj-legacy}` | 2 | installs with those builds | `tests/runner/scenariojobs.sml:81-84` |
| `runner/matrix-cache-faults` | 1 | compiles a one-line program with `bin/rune-mlton` | `tests/runner/matrix.sml:204-208`, `tests/runner/matrixcachefaults.sml:39` |

In C1, 6,812 of them ran and spent 8,815 s of CPU, 18.1 % of the run's 48,741 s; in C2 10,917 s, 18.3 % of 59,654 s
[counted] (`host-cpu.txt`). By group in C1: cross 6,627 s, compile 1,064 s, errors 870 s, lang/host 165 s,
scenarios/install 57 s, compiler 31 s. On top of this, `check-tools` builds the 19 host binaries before the run; the
MLton builds of runeisa, runeopt and runedoc alone took 260.6 s of CPU and 401 s of wall at a peak of 3.3 GB [timed,
load 50] (`speed/mlton-tools-build.log`).

**Result: the tests that use a host build when there is one.** Run in the namespace in `tt-d-nohost`, with Rune's
builds in place of MLton's (`indirect/`):

| Test or group | Uses | Without the host | CPU here vs C1 |
|---|---|---|---|
| `make/check-isa` | `bin/runeisa-mlton`, a prerequisite (`Makefile:652-656`) | the target cannot be made; Rune's `runeisa.rbc` alone passes `--check`, refuses the same 43 wrong descriptions in `--test`, and its `make isa` generation is byte-identical | runeisa's three steps 0.20 s (MLton's 0.08 s) |
| `lang/native/*`, `lang/native-cycles/*` (814) | `bin/runeopt-mlton` where it exists (`tests/runner/nativevm.sml:64-65`) | 806 PASS, 8 SKIP: the same four UNSUPPORTED programs per way as C1 | 175 s vs 162 s |
| `basis/rune-opt/*` (241) | the same | 239 PASS, 1 SKIP, 1 FAIL: `Posix.Error.perm/setuid-root`, an artefact of the namespace (defects) | 382 s vs 442 s |
| `native/*` (1,901) | `bin/runeopt-mlton` where it exists (`tests/runner/nativechecks.sml:10`) | every test passes | `native/opt` 191 s vs 135 s, `native/code` 477 s vs 367 s |
| `scenarios/install/rbc` | none of the hosts | PASS | 35 s vs 29 s |
| `runner/matrix-cache-faults` | requires mlton | with `matrix-cache-faults-rune.patch` (bin/rune where there is no bin/rune-mlton), in `tt-d`: PASS | 3.4 s vs 2.1 s |

[timed, load 40-55; matrix-cache-faults load 27] (`indirect/*.events.jsonl`). The native groups ran at -j 2 here and
-j 15 in C1, with a translation cache (`tests/runner/nativevm.sml:66`) that started empty here, so the difference (14 %
less to 41 % more) is not runeopt's alone; the next table is the controlled comparison.

**Result: speed.** The same work by both builds, in `tt-d` (`speed/times.txt`, `speed/opt/cmp-body.txt`) [timed, load
34-40]:

| Work | MLton's build | Rune's build | Ratio | Same bytes |
|---|---|---|---|---|
| runeisa: `--check`, `--test`, generation | 0.08 s | 0.20 s | x2.5 of nothing | yes (git status clean; `isa/`) |
| runeopt `-S`: 40 programs of tests/lang (every tenth) | 1.12 s | 3.09 s | x2.8 | yes, but for the first line* |
| runeopt `-S`: the compiler (`bin/rune.stack.rbc`, 138 MB of assembly) | 9.97 s (peak 708 MB) | 8.69 s (peak 202 MB) | x0.87 | yes, but for the first line* |
| runedoc: the 21 commands of `check-docs-generated` | 49.0 s | 70.8 s | x1.45 | both pass `--check`; their outputs are identical |

*The first line of each file names the runeopt that made it, by version ("778e32b691" against "778e32b691-dirty");
the other lines of all 41 files are the same [counted]. A small program costs Rune's runeopt 0.08 s against MLton's
0.03 s: the VM's start and the loading of `runeopt.rbc`; on the compiler, where the work dominates, Rune's build takes
less CPU and a third of the memory. `check-docs-generated` already uses Rune's runedoc (`Makefile:111,1741-1763`);
MLton's runedoc is used only by `test-install` and the cross checks of runedoc (`Makefile:1707`;
`tests/runner/oracles.sml:1001`).

**Result: stage 0.** `make all` builds the compiler in three steps (`Makefile:2082-2084,2105-2109,2121-2122`), timed
one at a time in the namespace (`stage0/times.txt`) [timed, load 56]: (i) the v0.1 release compiles the 130 files of
`BOOT_SRCS` against its own Basis, 21.2 s; (ii) that image, on the release's VM, compiles them to this tree's
bytecode, stage 0, 80.4 s; (iii) stage 0 on `bin/runevm` compiles `rune.build` into `bin/rune.rbc`, 71.0 s. (iv)
`bin/rune.rbc` compiling itself again (the fixed point; `make bootstrap`, not part of `all`) takes 66.3 s. Stage 0 is
thus (i) + (ii) = 101.6 s of each build from nothing, and of each rebuild after an edit of a file of `BOOT_SRCS`
[timed, load 56]. The newer releases as stage 0 (`stage0/times-newer.txt`) [timed, load 50]: v0.2 takes
(i) 18.4 s and (ii) 41.3 s, 59.7 s in all; v0.3 takes 14.9 s and 51.5 s, 66.3 s; and stage 0 from either is
byte-identical to make's from v0.1 [counted]. A newer pin keeps the output and takes 35-42 s off every build from
nothing, through a faster release VM in (ii).

The pin has not moved: `RUNE_BOOT_VERSION` is 0.1 (`scripts/fetch-hosts.sh:72`, `scripts/boot-host.sh:14`) since
3bdc09b938 (2026-10-30), though v0.2 (2026-11-06) and v0.3 (2026-12-01) were released [counted, git log]. v0.1 still
compiles today's compiler; the part of `BOOT_SRCS` that only Rune compiles, `src/main/rune-main.sml` and
`build/config.sml`, uses `Runtime.collect` and `Runtime.stats`, both in v0.1 [read]. What v0.1's Basis lacks of
today's (`pty`, `rune_foreign`, `widestringcvt`, `Runtime.linkedUnits`, ...) ends the build at its first use in
`rune-main.sml`; nothing checks for it but the build itself, which fails loudly [read; inferred].

**Result: a checked-in seed.** The compiler's register bytecode at 778e32b691 is 5,706,970 bytes raw, 1,575,827 under
gzip -9, 1,201,916 under xz -9 and 1,317,873 under zstd -19; v0.1's is 2,138,765 raw, v0.2's 5,408,445 and v0.3's
5,574,669 (`seed/sizes.tsv` has each compression) [counted]. Committed one after another into a scratch repository and
packed by `git gc --aggressive`, the four take 0.59, 2.12, 3.40 and 4.64 MB (`seed/pack.txt`): each later image costs a
delta of 1.20-1.24 MB, so each refresh adds about 1.2 MB to every clone [counted]. A seed in this tree's bytecode runs
only on a VM of the same instruction set (`isa/check.out`). Since v0.1, 1,848 commits and 41 first-parent merges landed;
`src/isa` changed in 50 commits and 11 merges, `opcodes.def` in 22 and 8, `prims.def` in 25 and 8 [counted, git log]: a
seed would be refreshed at about one merge in four. Poly/ML, by contrast, keeps text images of an interpreter whose
instruction set rarely changes: `bootstrap/bootstrap64.txt` (1.9 MB) changed 7 times from 2020-10-28 to 2021-10-22
(`/home/ruud/reference/polyml/bootstrap/`) [counted].

**What broke / defects.**

- Nothing in Rune's own build: `make all` needs no host when the release is fetched.
- Four make targets have prerequisites on MLton's builds where Rune's do the same work: `check-isa` and `isa`
  (`Makefile:650-656`), `test-native*` (`Makefile:2000-2022`) and `test-install` (`Makefile:1707`); and `CHECK_TOOLS`
  (`Makefile:2352-2367`) holds `host-builds` and the MLton builds of runedoc, runeopt and runeisa [read].
- `runner/matrix-cache-faults`, tagged `quick` and `check`, requires MLton (`tests/runner/matrix.sml:204-208`) only to
  compile a one-line program (`tests/runner/matrixcachefaults.sml:39`): `make quick` loses it without hosts (the
  patch above fixes it).
- `make doctor` fails on a machine without hosts though only the host suites need them (`scripts/doctor.sh:46-50`).
- Minor: `Posix.Error.perm/setuid-root` (`tests/basis/posix_error.sml:181-183`) expects EPERM from `setuid 0` as a
  user that is not root; in a user namespace without uid 0 (rootless containers, this experiment) Linux gives EINVAL.
  Reproducer: after `indirect/run.sh basis-rune-opt` in tt-d-nohost,
  `nohost.sh bin/runevm-stack tests/out/matrix/rune/posix_error.dir/prog.rbc` failed there and the same bytecode
  passed outside the namespace (the tree's build outputs are deleted since) [timed].

**What it means.**

- D6, host builds (decided by the owner): leaving make check takes 18.1-18.3 % of its CPU with them, before the 19
  host binaries of `check-tools` [counted]. The tests that use a host build where there is one pass in the namespace
  with Rune's builds (the one failure is the namespace's own), so nothing else in check depends on a host.
- D6, runeopt, runeisa and runedoc: the evidence favours Rune's own builds for all three, now. Their outputs are the
  MLton builds' byte for byte (but for the line that names the version), and the costs are small: runeisa under a
  second either way, runeopt x2.8 on small programs (0.05 s a program more) and x0.87 on the compiler, runedoc x1.45
  on `check-docs-generated` (+22 s), which uses Rune's already. Against: the native suites' cost under Rune's
  runeopt is 0.05 s a translation more, about 150 s over the ~3,000 native tests of a check [estimate], and a fault
  in Rune's compiler now reaches runeopt too; the MLton builds stay in the per-host nightly jobs (cross/runeopt,
  cross/runedoc) to catch that.
- D6, stage 0: the evidence favours keeping the release download (A) as the default, with the previous build of the
  tree (C) as an option where the instruction set has not changed, and against a checked-in seed (B) now. A seed
  saves the release's 101.6 s per build from nothing but needs a refresh at about one merge in four, adding about
  1.2 MB to the history each time; the previous build saves (i) to (iii) for (iv), 172.6 s for 66.3 s, but carries a
  fault of one build into the next and needs the old VM. The strongest argument against A is the owner's bootstrap
  brief (`docs/plans/bootstrap.md`), which wants the image in the tree: a seed that is the release's, with the VM it
  runs on, is A in the tree. Moving the pin to v0.3 is a cheap improvement within A: the same stage 0, 35 s less per
  build from nothing [timed, load 50], and a Basis that lacks less of today's.
- D9: `check-tools` becomes the tools without the host builds; `host-tools` (or `HOSTS=all`) the rest.

**What changes for the hosts (step 5).**

- `scripts/fetch-hosts.sh:91-96` and `make hosts` (`Makefile:2030-2031`): with no argument, `rune` only (today all
  seven); `all` or the names install the rest (`scripts/fetch-hosts.sh:84-90` already takes names).
- `scripts/doctor.sh:46-50`: `all` without the six hosts, and the existing scope `hosts` for the host jobs;
  `make doctor` then passes with the release alone [inferred].
- `CHECK_TOOLS` (`Makefile:2352-2367`) without the host builds; `check-isa`, `isa` and `test-native*` on Rune's builds
  (the runner already falls back to `bin/runeopt`).
- `.claude/hooks/session-start.sh:83-99`: `make hosts` fetches the release alone (19 MB installed); the restore of the
  cloud cache (114 MB, `cloud/SETUP.md:183-212`) only for a session that asks for the hosts. `cloud/SETUP.md:11-18`
  (step 3 says `make hosts` builds all six) and `:183-212`: say that hosts are for the host jobs and a campaign's close.
- `tests/runner/main.sml:135`: the hint "run: make hosts, then make <h>" becomes "make hosts HOSTS=<h>, then make <h>".

**What would have flipped it.** A check test that fails without a host for a reason other than a missing host build,
or a Rune-built tool whose output differs from MLton's: neither happened. For stage 0, a v0.1 that could no longer
compile `BOOT_SRCS` would have forced a new pin or a seed; it compiles them today.

**Not established.** The CPU of the 18 host builds of the compiler, runedoc and runeopt in `check-tools` (only the three
MLton tool builds were timed; plan.md's ~17 min is from a log). Whether the host oracle suites' outputs can be reused
between nightly jobs (D6's "outputs reused"): not measured. Whether `make test-install`'s other steps need the hosts
beyond `scenarios/install`: not run. The speed of Rune's runeopt and runedoc on CI's runners. Whether v0.3 as stage 0
builds on the other platforms the release supports.

### E6. Every test of 30 s or more

**Question.** The owner's brief, line 18: every test of 30 s or more, check and nightly. For each, what does it check,
why is it slow, and which of five verdicts fits: (a) make it cheaper, (b) split it (a cheap form in the milestone set,
the expensive one in the campaign set or nightly), (c) move it as it is, (d) a measurement, to a measure mode, or (e)
keep it? And for the largest, does a prototype keep what the test checks at a fraction of its CPU?

**How.** Agent D, in `tt-d` (778e32b691 plus the prototypes, uncommitted; each saved as a patch). The list is agent A's
`results/E1/slow.tsv`: 383 tests with at least 30 s of CPU in C1 or C2 (the full checks of 2026-11-30 at -j 15 and
2026-12-01 at -j 8) or in the nightly median (#52-#66) or #66, and 6 that wait. `verdicts.py` gives each a verdict by
ordered rules over its path, with what it checks, why it is slow, the CPU its tier saves and the file:line that defines
it (`slow-verdicts.tsv`; sums in `verdict-sums.tsv`). The base CPU of a check test is C1's (C2's where C1 lacks it), of
a nightly test the nightly median. Prototypes ran on that test alone, before and after, at -j 2, at a load of 19-62, so
CPU is the measure and walls are given with their load (the README gives the commands).

**Result: the verdicts.** [counted] except where marked (`verdict-sums.tsv`):

| Verdict | Tier | Tests | Their CPU (s) | CPU the tier no longer spends (s) |
|---|---|---:|---:|---|
| a: cheaper, or a defect fixed | check | 20 | 1,852 | 1,131 (10 tests without a figure: shared compiles, E4) |
| a | nightly | 69 | 11,088 | 10,448 |
| b: split | check | 117 | 10,678 | 9,827 (from the milestone set) |
| c: move | check | 31 | 2,848 | 2,849 (to per-host nightly jobs) |
| c | nightly | 37 | 2,754 | 0 (between nightly jobs) |
| d: measure mode | nightly | 1 | 38 | 38 |
| e: keep | check | 59 | 2,730 | 0 |
| e | nightly | 49 | 5,142 | 0 |

383 tests, 37,131 s; savings are rounded per test, so a column of moves can exceed its base by a second. Of C1's
48,741 s, a and b take 10,958 s (22.5 %) out of the milestone set and c moves 2,849 s (5.8 %) to per-host nightly
jobs: 28.3 % together [counted over the rows; of the a and b figures 1,131 s are timed ratios and 1,629 s a split's
estimated share]. In the nightly, a and d take 10,486 s, about 31 % of nightly #66's 33,800 s [estimate: medians
against one run's total]; 9,251 s of it are ratios timed here and applied to CI's medians, 1,195 s inferred.

By family (`slow-verdicts.tsv` has every test; *Appendix: tests of 30 s or more* groups them by suite), the largest
savings are hs/simplify's 63 lazy ports and corpus runs, 8,051 s [estimate] (a: judge from the `--count` runs); the
7 heavy lang programs in the 12 GC and escape ways, 61 tests, 3,929 s (b: the GC ways nightly); cross, 2,792 s (c);
the LSP oracles, 2,762 s (b); the two hs tests that pass by timing out, 2,395 s [timed; inferred] (a); layers and
low-level, 915 s (b); levels and units, 850 s [estimate] (b); the astra error tests in the host ways, 693 s
[estimate] (a); the six thunk kernels, 438 s [timed] (a). The per-host suites (ffi, lib-hosts, matrix, scenarios)
move to per-host jobs, 57 s of it from check (c) [counted].

The 108 kept tests (7,872 s) are the one check of their component (basis, budgets, compiler-mutants, documentation,
rhc's checks, native) or nightly already (cache-random, the hs shards, portability).

Thresholds for D10, over every check test in C1 (`thresholds.txt`) [counted]: 902 tests take 10 s or more and hold
56.9 % of the run's 48,741 s; 167 take 30 s or more, 34.0 %; 72 take 60 s or more, 26.2 %; 8 take 300 s or more,
10.4 %. In C2 the same shares are 58.2, 37.4, 27.8 and 11.8 %.

**Result: the prototypes.** The ten largest tests by CPU are two hs tests that pass by timing out, the three LSP oracle
runs, two hs/simplify lazy ports, portability/matrix and two cross tests; the families below cover the ones that
change [timed, load as given] (`timed-ratios.tsv`):

| Family (largest) | Change | Before | After | What it still checks | Verdict, saving |
|---|---|---|---|---|---|
| hs: `hs/desugar/orders/lib.r.char.table.other.upper_unicode`, `hs/snapshot/lang/4-of-8` (nightly) | `hs-timeouts.patch`: a program marked `-- interp: no:` is not interpreted; a run that times out fails | 1,201.0 s and 1,271.4 s, CI medians [counted] | 0.6 s and 383.8 s, both PASS, no timeout [timed, load 49-51] | every other program of the shard; upper_unicode's table is not run on the interpreter, as its mark says | a, 2,395 s |
| LSP oracle walk, focus, store (check) | each kept context recorded once (`--record`), one fresh run compared (`--against`); Makefile commands, no patch | walk 934.1 s [timed, load 38] | records 1,766.6, 1,694.0 and 1,518.3 s (+11.5 s for the store's compile) [timed, load 54-19]; against 2,129.4 s, 0 disagreements [timed, load 51-38] | the same answers: the three records are byte for byte the same (`lsp/cmp.txt`) | negative; b instead, 2,762 s |
| hs/simplify: fulsom-nofib-lazy 928 s, bspt-lazy 754 s, ... (nightly) | `hs-simplify-judge.patch`: the judgement from the `--count` runs; census and perf only where `RUNE_SIMPLIFY_FIGURES` is set | lcss-nofib-lazy 201.6 s, nofib/spectral/lcss 196.2 s | 14.0 s and 10.0 s, PASS [timed, load 52-53] | the same judgement: the count columns are the same before and after (`hs/*.figures/`) | a, 8,051 s [estimate] |
| thunks: the six kernels (check) | `thunks-spin.patch`: a tenth of the spin, then `Runtime.collect ()` | 662.5 s; 11 of 11 PASS (the six and the runner's five canaries) | 192.0 s (x0.29), 11 of 11 PASS [timed, load 52-62] | every mutant kill of the old kernels, and 4 more (below) [counted] | a, 438 s |
| lang: 7 heavy programs in the 12 GC ways (check) | `lang-heavy.patch` and a new `tests/lang/gc-nightly.txt`: those pairs nightly | 84 jobs: 4,212 s of C1 (8.6 %), 5,202 s of C2 (8.7 %) [counted] | not run: it changes what runs, not how | the programs in the plain ways; the pairs nightly | b, 3,929 s |
| errors: astra in 4 host ways (check) | `astra-budget.patch`: `--type-work=100000` for 10,000,000 | bin/rune 6.11 s | 0.30 s, the same error [timed, load 33] | the stop when the type-work budget runs out | a, 693 s [estimate] |

jit/@boot's five modes (408 s [counted]) split with no prototype: the milestone set keeps @boot-compile, @boot-all
and the compare (b). The cross tests (626.4 and 621.4 s) follow the owner's decision on host builds (c);
portability/matrix (842.6 s on 8 CPUs) is nightly already (e). The prototypes' walls are in their logs (`thunks/`,
`lsp/`).

The LSP prototype is a negative result. Record and against exist for memory, not CPU (`tools/lsp/oracle.sml:39-43`),
and they do cut it: peak resident 3.06 GiB for the walk, 2.25 GiB for its record, 1.32 GiB for the comparison
[timed]. Each writes a digest of every answer, `Hex.fromBytes (Sha256.digest text)` in bytecode
(`tools/lsp/oracle.sml:104`); with record = kept answers + digest, against = fresh answers + digest and walk = kept +
fresh, the digest is about 1,480 s a run [inferred]. What it did show is that the focus and store contexts give the
walk's answers byte for byte at 778e32b691, which lets the milestone set keep one run of the three.

The mutants (`thunks/mutants-short.sh`, `mutants-short.tsv`) [counted]: two VMs with one guard each taken out:
`mut-shortcut` lets `ind_may_shortcut` (`runtime/value.h:533-542`) short-cut an indirection to a suspension, `mut-pin`
makes `gc_pin_running` (`runtime/gc/copy.c:472-480`) pin nothing. Each kernel, old and new, ran on the plain VM and
both mutants in the suite's stress, verify and lowpause ways (`tests/runner/thunks.sml:93-96`). The plain VM passes
all 36 runs. The old kernels kill 11 runs (k_nested kills `mut-shortcut`; k_outlive, k_outlive_int, k_outlive_three
and outlive_nullary kill `mut-pin`); the new ones kill the same 11 and the 4 lowpause runs the old ones passed.
k_outlive_raise kills neither mutant in either form.

**What broke / defects.**

- `hs/desugar/orders/lib.r.char.table.other.upper_unicode` passes by timing out (nightly, 1,201.0 s in 15 of 15
  nightlies #52-#66) [counted]. Both interpreter runs reach their 600 s timeout (`tests/runner/hsdesugar.sml:44-50`);
  status 124 is "a bottom" both ways and the empty outputs are equal, so the test passes
  (`tests/runner/hsdesugar.sml:128-138`) [read]. The program says `-- interp: no:`
  (`tests/hs/lang/lib.r.char.table.other.upper_unicode.hs:9`), which this test ignores. Reproducer: at 778e32b691,
  `bin/rune-test run hs/desugar/orders/lib.r.char.table.other.upper_unicode` (PASS after 20 minutes).
- `hs/snapshot/lang/4-of-8`: the same program's run stage times out way and whole, and status 124 = 124 compares equal
  (`tests/runner/hssnapshot.sml:72-100`) [read]; shard 4 takes 1,271.4 s (median), the other seven 70.0-98.5 s
  [counted].
- Poly/ML deviations that hang: `lib-hosts/polyml/zmtp.zmtp` (`tests/lib/deviations.txt:47`;
  `tests/runner/libhosts.sml:154`), `matrix/xc1-polyml/collect/unix`, `matrix/xc1-polyml/collect/posix_process` and
  `matrix/native-polyml/collect/posix_process` (`tests/basis/deviations.txt:446-447,496-497`;
  `tests/runner/matrix.sml:69`). A HOST-BUG row says the program hangs; the test waits for its timeout and the
  deviation makes that a pass: 787.5 s of wall a nightly for 3.1 s of CPU [counted].
- `errors/smlnj-legacy/err.ty_astra-inference-limit` timed out in C2 (600.4 s, a failure) and took 302.3 s of wall in
  C1 [counted]: its budget of 10,000,000 (`tests/errors/err.ty_astra-inference-limit.cargs:1`) is a hundred times a
  budget that gives the same error; at 100,000 it comes at a twentieth of the CPU [timed, load 33].
- `hs/roundtrip/rhc/@generated` is tagged quick (`tests/runner/hsroundtrip.sml:402`) and takes 123.3 s in C1 and
  178.8 s in C2 [counted]; the quick tier promises "under a minute" (`docs/testing.md:158`). The quick tier is 2,118
  tests and 1,141 s of CPU in C1 (`quick.txt`) [counted]: on 16 CPUs it cannot end in a minute while one test takes two.

**What it means.**

- D10, thresholds: the evidence favours thresholds that ask for a reason, not ones that move a test by themselves. Of
  the 227 check tests on the list, 168 shrink, split or move and 59 stay (2,730 s), kept as their component's check
  [counted]. A rule of "over 10 s needs a reason in the milestone set" covers 902 tests (above); the verdicts table is
  that reason for the 227. "Over 60 s campaign and nightly only, unless split or selected by component" covers 72. A
  single job over 300 s takes a third of the milestone's 15 minutes or more by itself: the LSP walk took 884 s of
  wall in C1 at -j 15 [counted].
- D10, measurement: the hs/simplify census and perf runs (8,051 s a nightly [estimate]) and `make/test-lsp-scale-times`
  (38 s) are measurements; a measure mode outside the levels takes them.
- D10 and M1, pass by timing out: a timeout is never a pass, and a deviation that says a test hangs skips it. The
  two hs tests took 2,470.7 s of nightly #66's 33,800 s (7.3 %) [counted]; the four Poly/ML ones 787.5 s of wall.
- D4: the b verdicts are the cheap forms the milestone set can take: 9,827 s of C1 (20.2 %) [counted, 1,629 s of it
  estimated], with the lang GC pairs (4,212 s) the largest. They do not bring the milestone set down to a quarter of
  today's CPU alone; E2 and E3 decide the rest.
- D2: the splits of the LSP walk, layers and low-level and test-lsp-scale, and the kept basis and rhc checks, rest
  on selection by component. D6 and D8: c moves 2,849 s of check to per-host nightly jobs (the owner's decision).
- M7 starts from `thunks-spin.patch`, `astra-budget.patch` and `lang-heavy.patch` and carries the splits (LSP walk,
  focus and store; jit/@boot; incremental `--steps`; functors and rhc `@generated` counts; levels and units); M1 takes
  `hs-timeouts.patch`, `hs-simplify-judge.patch` and the Poly/ML hangs, which are the nightly's.

**What would have flipped it.** A cheaper kernel that let a mutant through that the old one caught would have kept the
thunks kernels as they are: it did not (11 of 11 kills kept, 4 more). Record and against costing less than the walk
would have made the LSP oracle cheaper (a): they cost more (x1.9 and x2.3), which flipped it to a split. Focus or store
records that differed from the walk's would have kept all three runs in the milestone set: they are the same. The walk's
wall (884 s in C1) flipped it from keep to split. The hs/simplify count columns changing under the patch would have
voided its ratio: they did not.

**Not established.**

- How much of hs/simplify's CI time the census and perf runs take: the 8,051 s is the local ratio applied to CI's
  medians [estimate]; if this machine is no faster than CI's, the saving is at least 55 % (lcss-nofib-lazy: 14.0 s
  here against 31.2 s on CI) [inferred].
- Whether `hs-timeouts.patch` makes another program of the hs tiers fail by timing out (only the two tests ran).
- The mutants at -O0 and -O2, in the JIT, compact and gcbits ways and on the stack VM (`thunks/mutants.sh` not run).
- A cheaper digest for record and against (about 1,500 s for three records and one comparison against 2,762 s today
  [estimate]), and the walk split by its 18 edits: not tried. The coverage the milestone set loses with the lang GC
  pairs (E3's question).
- The savings of the splits whose share is estimated (1,629 s [estimate]) and of the shared compiles (E4). Walls on a
  quiet machine: every timing ran at a load of 19-62.

### E7. The CI shape

**Question.** What does a CI run cost in set-up, what shape of jobs keeps the nightly under GitHub's 6 h per job and
gives a pull request an answer soonest, and what must M1 change in how the runner picks `-j` and its history?

**How.** Agent A, analysis only: no workflow was run. `gh` read-only: the jobs and steps of the last 25 check.yml runs
(#171-#195) and 22 nightly.yml runs (#45-#66), and the job log of each of the 25 check.yml runs (`ci/`). A replica of
the runner's scheduler (`scripts/sched.py`, from `lib/test/runner/scheduler.sml:28-116`) runs E1's per-test times
through each scenario (`scripts/simulate.py`; `sim-summary.tsv`, `sim-jobs.tsv`; the README gives the commands).
GitHub's limits: a job runs at most 6 h, a Free account runs at most 20 jobs at once on standard runners, a matrix
makes at most 256 jobs ("Actions limits", https://docs.github.com/en/actions/reference/limits); a standard Linux
runner of a public repository has 4 processors, 16 GB of memory and 14 GB of SSD ("GitHub-hosted runners",
https://docs.github.com/en/actions/reference/runners/github-hosted-runners) [read]. The repository is public [read].

**Result.**

*E7.1, set-up per step* (`steps.tsv`, which also has checkout, `make hosts`, `make doctor`, the SDL steps and the
FFI-disabled build; seconds, min / median / max over the successful jobs) [counted]:

| Step | check.yml (25 runs) | nightly job (22) | compiler-mutants job (22) |
|---|---|---|---|
| Packages (apt) | 14 / 20 / 50 | 20 / 39 / 1,079 | 12 / 32 / 707 |
| host cache restore (~0.5 GB, always a hit) | 5 / 7 / 11 | 4 / 6 / 11 | 5 / 8 / 13 |
| pinned GMP | 47 / 61 / 85 | - | - |
| `make check-tools portability` | - | 327 / 424 / 697 | - |
| the tests | `make check` 3,849 / 5,930 / 9,576 | tier 7,071 / 18,006 / 20,897 | mutants 5,431 / 6,648 / 11,355 |
| the whole job | 3,965 / 6,119 / 9,795 | 7,744 / 18,530 / 19,044 (14 ended) | 5,585 / 6,750 / 11,394 |

Inside `make check` the build before the runner starts takes 526-556 s (check.yml #193-#195) [counted]. A job that
builds what the tests need therefore pays about 10-11 min before its first test, in either workflow; the hosts come
from the cache in seconds [counted].

*E7.2, the simulation.* `scripts/sched.py` replays the runner's scheduler (`lib/test/runner/scheduler.sml:28-58,87-116`)
[read]. Durations: the nightly's from #66 (CI, `-j 2`); the check tier's from 11-30 on this machine, scaled by one
factor f = 0.222 so that the simulated check.yml run at `-j 2` without history takes 5,578 s, the median of #190-#192
[estimate]. At `-j 4` a CPU-bound test's wall is scaled by 2/g, where g is what four processes on the runner give
against two: g = 1.0 (no gain, as E7.3's runs below suggest), 1.15, 1.3, and 2.0 (four real cores) [estimate]. Set-up
from E7.1's medians. Calibration: the simulated nightly #66 at `-j 2` without history takes 18,169 s against the
18,236.6 s of its RESULT line (-0.4 %) [counted].

(a, b) The nightly on one runner, today and with M1's cheap fixes (`sim-summary.tsv`) [estimate]:

| Scenario | Tier (s) | Job with set-up (h) | Runner-min with the mutants job |
|---|---|---|---|
| a: today, `-j 2`, no history | 18,169 | 5.21 | 425 |
| history alone | 17,882 | 5.13 | 421 |
| the two pass-by-timeout tests fixed alone (60 s and 5 s [estimate]) | 17,301 | 4.97 | 411 |
| `hs/simplify/lazy` + `corpus` out alone (235 tests) | 13,342 | 3.87 | 345 |
| `-j 4` alone, g = 1.0 / 1.3 | 20,129 / 15,497 | 5.76 / 4.47 | 458 / 381 |
| the three fixes at `-j 2` (history, timeouts, harnesses) | 12,187 | 3.55 | 326 |
| all four, `-j 4`, g = 1.0 / 1.15 / 1.3 | 12,769 / 11,117 / 9,846 | 3.71 / 3.26 / 2.90 | 335 / 308 / 287 |
| all four, `-j 4`, g = 2.0 (four real cores) | 6,432 | 1.95 | 230 |

The run is throughput-bound: the longest chain is 1,272 s (`hs/snapshot/lang/4-of-8`) against 18,169 s, so history
buys 1.6 % and only the harnesses and more throughput move it [counted]. `-j 4` pays only if the runner has more than
two cores' worth to give: at g = 1.0 it makes the run 11 % longer, because every test's wall doubles while the work
does not shrink [estimate]. plan.md's "~2.3-2.5 h" needs g of about 1.5-1.7; with the evidence of E7.3, M1's fixes
bring the nightly to 2.9-3.6 h, half the 6 h limit [estimate].

(c) The nightly split, after the fixes, one job per component group and per host (`scripts/simulate_c.py`,
`sim-c.tsv`). Groups over an hour at `-j 2` are cut into LPT shards of about 50 min; the small components share one
job; each job takes the better of `-j 2` and `-j 4` [estimate]:

| Job | Tests | Tests' wall, g = 1.0 (s) | g = 1.3 (s) |
|---|---|---|---|
| host:mlkit | 1,008 | 3,248 | 3,248 |
| rhc, two shards | 4,978, 5,011 | 2,658 each | 2,045 each |
| the other components | 13,523 | 2,208 | 2,208 |
| host:mlton | 1,007 | 1,193 | 1,083 |
| host:smlnj-dev | 1,007 | 891 | 726 |
| host:smlnj32, smlnj-legacy, polyml | 1,007 each | 385, 327, 250 | 306, 266, 171 |
| compiler-mutants (unchanged, median of 22) | - | 6,750 with set-up | 6,750 |

With each job building (482 s of set-up) the longest test job takes 1.04 h; with one build job (542 s) and test jobs
that download it (95-103 s) 1.08 h end to end. Either way the workflow's wall is the compiler-mutants job, 1.88 h.
Runner-minutes: 425 (g = 1.0, each job builds) and 377 (build once), against 326 for the fixed single job and 425
today [estimate]. Every MLKit test carries the pool `matrix` (525 tests, 4,041 s of #66 wall), so the MLKit job runs
its tests one at a time and cannot go below ~54 min whatever `-j` (`raw/explain-nightly.tsv`) [counted].

(d) check.yml for a pull request (`sim-summary.tsv`) [estimate]. Today: 5,578 s of tests plus 689 s of set-up
(1.74 h; the measured job median is 1.70 h). The check tier less its host tests (26,260 tests, 9,171 of the 11,134
calibrated CI-s: the hosts are 17.6 %) as LPT shards with history:

| Jobs | Wall, each job builds (h) | Wall, build once (h) | Runner-min, each / once |
|---|---|---|---|
| 1 | 1.47 | 1.49 | 88 / 90 |
| 2 | 0.83 | 0.85 | 100 / 91 |
| 4 | 0.51 | 0.54 | 123 / 93 |
| 8 | 0.35 | 0.38 | 168 / 98 |
| 16 | 0.27 | 0.30 | 260 / 108 |

(at `-j 2`; at `-j 4` with g = 1.3 the walls are 0.04-0.30 h shorter up to 8 jobs, no shorter at 16.) Past eight jobs
the wall stops falling: the set-up (11.5 min building, 1.2 min downloading) and the longest test (an LSP oracle,
200-270 s in CI) are what is left [estimate]. D5's campaign set, check and nightly less hosts with the fixes (47,764
tests, 23,060 CI-s), takes 0.92 h in 6 jobs and 0.66-0.69 h in 12 or 19 jobs, where `hs/snapshot/lang/4-of-8` (1,272 s
alone) sets the floor [estimate]. On this machine the check tier is throughput-bound too (E1.4).

*E7.3, `-j` and the history.* The runner's `-j` is the processors less the rounded one-minute load, but at least half of
them, read once at start (`lib/test/runner/cli.sml:29-37`) [read]. On the 4-processor runner every nightly ran at `-j 2`
(11 of 11 summaries, "93% of 2"), and check.yml at `-j 2` in 7 and `-j 3` in 18 of 25 runs (`ci/check-results.txt`)
[counted]. A test's cost is the longest of its last five walls in `build/test-history.tsv`
(`lib/test/runner/history.sml:55-58`), 1.0 when unknown (`lib/test/runner/run.sml:195`). Neither workflow restores the
file (`.github/workflows/check.yml:41-42`, `.github/workflows/nightly.yml:38-39,86-87`), so in CI tests start in
inventory order, wherever the long ones are [read].

More processes do not mean more throughput on these runners. The same 33,072 tests took 10,177-11,061 CPU-s and
5,456-5,902 s wall at `-j 2` (#190-#192) but 14,824-19,185 CPU-s and 5,231-6,692 s at `-j 3` (#188, #189, #193)
[counted]. By test count the median `-j 3` run against the median `-j 2` run was 26 % shorter at 22,776 tests, 15 %
shorter at 28,447 and 20 % longer at 33,072; the CPU per run rose 1.1x, 1.3x and 1.8x [counted]. A third process
mostly shares a core: the 4 processors behave like 2 cores with two hardware threads each [inferred; GitHub's page
gives only the count].

**What broke.**

- `-j` in CI is set by the load at start, so the CPU and wall of check.yml are not comparable across runs; and with
  no history in CI the long tests start wherever the inventory puts them (E7.3) [counted; read].
- The nightly job's timeout (360 min, `.github/workflows/nightly.yml:61`) is GitHub's 6 h; the tier alone takes ~5 h at
  `-j 2` on a normal runner and 5 h 48 on a slow one (#54: 20,888 s), so set-up and a slow runner are enough to kill it
  [counted].
- An exclusive test that reaches the head of the ready list holds every other test back until the running ones end
  (`lib/test/runner/scheduler.sml:104-106`): with history, `make/test-lsp-scale-times` (exclusive, 39 s) ranks high and
  leaves processors idle while the longest running test drains. A small cost in today's runs, a larger one in a short
  split job [inferred from the replica].
- A test that asks for more memory than the machine has starts only when nothing runs:
  `make/test-lsp-oracle-corpora` asks 16,000 MB, more than a 16 GB runner offers (SKIP in CI, but it still waits for
  an empty machine) [read]; `portability/matrix` asks 8 CPUs and so runs alone on the 4-processor runner.
- check.yml uploads no events, so a pull request's slow tests cannot be seen after the fact [read].

**What it means.**

- *D8 (CI), first M1, on one runner.* Take the harnesses out (-27 %), fix the two pass-by-timeout tests (-5 %), cache
  the history (-1.6 % alone, but the splits below need costs to balance), and set `-j` explicitly so runs compare:
  `-j 2` until one measured nightly at `-j 4` shows the runner gives more (that run needs the owner's word). That
  brings the nightly to 3.5 h at `-j 2`, 2.9 h if `-j 4` gives 30 % [estimate]. The strongest argument against
  stopping there: the nightly tier's CPU grew x2.9 in seven weeks (E1), much of it in one merge; another x1.7 fills
  the 6 h again [counted].
- *D8, then the split.* Per component and per host, with rhc in two shards: the longest test job is about an hour, the
  workflow 1.9 h because of the compiler-mutants job, which then needs shards of its own [estimate]. Build once and
  fan out costs the same wall as every job building (+0.04 h) and 11 % fewer runner-minutes for the nightly, 42 % fewer
  for check.yml at eight jobs (98 against 168) [estimate]. The evidence favours building once past about four jobs,
  because the account's 20 concurrent jobs are shared by every pull request and the nightly. The strongest argument
  against: minutes on standard runners are free for a public repository ("GitHub Actions billing",
  https://docs.github.com/en/billing/concepts/product-billing/github-actions), and fan-out adds parts that can break:
  the build job fails every test job, and an artefact loses its file modes ("File permissions are not maintained
  during zipped artifact upload", https://github.com/actions/upload-artifact, *Permission Loss*), so `bin/` must
  travel as a tar [read].
- *D8, check.yml.* The check tier less its host tests in 4 to 8 jobs answers a pull request in 0.35-0.54 h instead of
  1.7 h, for about the same runner-minutes when built once [estimate]. The hosts go to the nightly per-host jobs.
- *D5 (the campaign set).* Check and nightly less hosts, with the fixes, fit a pull-request workflow: 0.92 h in 6
  jobs, 0.66 h in 12 [estimate]. On this machine it is ~23,000 CI-s, about 100,000 local CPU-s at today's local cost
  per test [estimate].
- *D1 (levels).* On this machine the check tier's longest test alone (an LSP oracle, 890 s at 11-30) is the whole
  milestone budget of 15 min: the oracles cannot stay in the milestone level as they are (E6) [counted].
- *D7 (flakes).* The SML/NJ jobs are small (327-891 s of tests each): a host flake costs a 5-15 min re-run of one job,
  not the nightly [estimate].

**What would have flipped it.** Four real cores per runner (g = 2) would have let `-j 4` alone bring the fixed nightly
to 1.95 h; the CPU per run at `-j 3` (1.1-1.8x that at `-j 2`, with no shorter wall) says the runners do not have
them [inferred]. A large set-up would have made fan-out decisive; the hosts' cache restores ~0.5 GB in 4-13 s, so
fan-out saves minutes, not hours [counted]. A long critical path would have made history matter; the longest chain
is 7 % of the nightly's tier [counted].

**Not established.**

- The runners' cores: whether the 4 processors are 2 cores with SMT is inferred from CPU per run at `-j 2` and
  `-j 3`; runners also differ between runs (the same tests at `-j 2` took 10,177-11,061 CPU-s).
- Artefact upload and download of the build (0.4-0.7 GB) are estimates (60 s and 45 s), not measured.
- Queueing for runners: the simulation starts every job at once, up to 20; on a busy account jobs wait.

## Constraints

What every decision and milestone below must respect.

- **No coverage is lost without the owner's word.** The brief's first line. "Coverage" is made measurable in D11:
  mutants killed, real regressions caught, lines of the runtime and functions of the compiler run. A test leaves a
  level only when the measure says it adds nothing there, or the roadmap names what is lost and the owner accepts it.
- **The owner's figures are fixed** (*Owner's answers*): the milestone tests take at most 15 minutes of wall time, run
  alone on the 16-CPU development machine; the compiler stays buildable by MLton, Poly/ML, SML/NJ and MLKit, checked
  per host at night and at a campaign's close.
- **Determinism is a premise, and it has a residual.** Reusing a result whose inputs have not changed (D3) rests on the
  compiler and the VM being functions of their inputs. `docs/plans/compiler-determinism.md` shows a compile's counts are
  exact given its inputs, the store it reads, its paths and its environment, with a residual of 7 instructions that
  is not yet explained (`compiler-determinism.md:14-17`, *The residual* `:123`). A key must name every one of those
  inputs, or reuse is unsound.
- **The hosts stay oracles.** The Basis's claims of compatibility (`docs/basis-compat.md`) and the expectation files'
  `HOST-BUG` and `HOST-FLAKY` lines rest on running the same tests on the hosts. Moving those suites off the default
  path must not leave a line that nothing re-checks.
- **Campaigns are running while this one is planned and built.** haskell2010's nine agents work in `.worktrees/h10*`
  under today's rules, and merge master into their branch. Since its last merge of master (`778e32b691`) that branch has
  changed both `tests/runner/main.sml` and the `Makefile` (`git diff --stat`, +41 -8 lines) [counted]. Each milestone
  here must leave the old entry points working (`make check`, `--tier check`, the `make test-*` names) until the
  change-over (D12), and must not force a running campaign to change its procedure in mid-milestone.
- **Some tiers need this machine.** `test-windows` needs WSL's interop and `test-portability` qemu's binfmt
  registration, which the owner restores by hand after a WSL restart; neither runs on a hosted Linux runner as it
  stands. A level that includes them is a level for this machine, not for CI.
- **GitHub's limits.** A public repository's hosted runner has 4 CPUs and 16 GB; a job ends at 6 hours; at most 20 jobs
  run at once on the free plan; caches are evicted past 10 GB per repository; artifacts are kept for the days a workflow
  asks (14 for the nightly, `.github/workflows/nightly.yml:57`) [read]. (E7 and E4 cite GitHub's pages.)
- **The machine is shared.** Wall times on the development machine move with other campaigns' load by a factor of three
  (*Where we are*: 56 minutes to near three hours for the same tier, marked there); budgets are stated as wall time
  alone on the machine, and checked as CPU seconds.
- **MLKit pickles relative paths.** A tree in which MLKit builds must sit at a worktree's depth under
  `/home/ruud/rune/.worktrees/` (the agents' memory, *Verification*); any per-host job here or in CI inherits that.
- **Documents move with the code.** As unit-testing's second part required of each script it retired
  (`docs/plans/unit-testing-part2.md:93-97`), a milestone that changes what runs when updates the inventory, the
  documents and `AGENTS.md` in the same commit; M10 only sweeps what is left.

## The architecture

The runner stays what it is: one inventory in SML (`tests/runner/main.sml:190-192`), tests chosen by tags
(`lib/test/runner/cli.sml:104-110`), a history that orders the work (`lib/test/runner/run.sml:195`), one report per
run. What this roadmap adds sits on top of it, in four layers: where a test belongs (components and suites), how deep
a run goes (levels), what it needs before it can run (prerequisites, hosts), and where it runs (this machine, CI).
Each is a milestone; the decisions behind them are in *Decisions*.

### Components and suites (M3, D2)

- **A suite** is a group of tests by its path: the first segment, or the first two where the first is large
  (`hs/simplify`, `lang/register-gcbits`). This is what `bin/rune-test list` prints already; nothing is renamed.
- **A component** is a part of the tree with an owner: the compiler, the Basis, the runtime's collectors, its register
  VM and JIT, its stack VM, rhc, the LSP server, runedoc, the native back end, the FFI, the ISA, each library under
  `lib/` with a `library.build`, the runner, and the build itself. About the grain of E1's map (`components.tsv`).
- **The map** is one file in the tree, `tests/runner/components.tsv`: a path glob and its component on each line. A
  test of the runner fails when a tracked file matches no line, or two. So no path selects every test by being
  uncovered, which is what makes today's `--affected` select everything for most commits
  (`lib/test/runner/cli.sml:82-83`; E1: 40 of 60 commits).
- **Suites name their components** with a tag `component:NAME`, which replaces the `covers:` globs
  (`tests/runner/main.sml:183-191`). A suite may test several components (the differential checks test the compiler
  and the runtime), and a component has several suites.
- **Libraries' users are derived, not kept by hand.** A change to `lib/json` selects json's suites and those of every
  component whose build file reaches `lib/json` (the compiler's does: `rune.build:5`). The runner reads that from the
  build files' closures (`rune --plan`), so a new dependency needs no edit to the map.
- **The build's own files** (`Makefile`, `scripts/`, `.github/`, the runner's registries in `tests/runner/`) are the
  component `build`. A change to them selects the build's suites (`make/*`, `scenarios/*`) and the milestone level, not
  everything (E1: with that rule no branch commit of the sample selects everything, though its 6 master merges still do;
  the median is 14.6 % of the check tier's CPU) [counted].

### Levels (M4, D1)

A level is a tag, as the tiers are today (`lib/test/runner/cli.sml:107-110`). Each level holds the one before it.

| Level | When | Who | Budget | What it promises |
|---|---|---|---|---|
| `quick` | while editing, any time | a person, an agent | under a minute (today's tier, `Makefile:2377-2378`) | nothing beyond a smoke test |
| `milestone` | after each roadmap milestone's commit; `make check` | an agent, a person after `make` | <= 15 min wall alone on this machine (the owner) | the coverage guard's bar (D11), on its schedule |
| `campaign` | at a campaign's close before it merges; the pull-request check | the lead; CI | about 2 h alone here (about 100,000 CPU-s, E7); 0.66-0.92 h in CI, split (E7) [estimate] | everything Rune's own suites test, with no host |
| `nightly` | every night; at a campaign's close for the host part | CI; the lead | under 6 h per job (GitHub) | the campaign level, plus every host, the mutants and the long runs |

- **Selection is a mode, not a level.** `--changed` and `--component NAME` narrow any level to the suites of what
  changed. The developer's loop is `bin/rune-test run --level milestone --changed`: the milestone depth of the
  touched components, a median of 14.6-38.5 % of the check tier's CPU on E1's branch commits [counted].
- **`measure`** marks tests that measure rather than judge (`hs/simplify/lazy`, `hs/simplify/corpus`:
  `tests/runner/hssimplifyfigures.sml:1-11`). It is in no level; a run asks for it by name, alone on the machine.
- **The levels are a subset relation the runner checks**: a test tagged `milestone` must be in the campaign set, and
  the milestone set's predicted CPU (from the history) must fit the budget; `bin/rune-test levels` prints both and a
  test of the runner fails when they do not hold.

### Prerequisites (M8, D9)

- **A test names the make targets it needs** (`Test.needs ["bin/rhc", "bin/runevm-gcbits"]`). The runner makes each
  named target once, before the first test that needs it, with the make that started it (`CHECK_MAKE`,
  `Makefile:2385`). With `--no-build` it does not build: a test whose target is out of date is an ERROR that prints
  the `make` command.
- **`check-tools` goes** (`Makefile:2367`): what it builds becomes the needs of the tests that use it, so a filtered run
  builds what it runs and no more. Today a tree built by `make` alone fails the tests of the 12 ways on variant VMs
  (gcbits, cards, escape) with exit 127 (492 in E4's sample), because their VMs come only from `check-tools` (E4;
  *Appendix: defects*).
- **The 11 make steps inside the runner become runner tests** (`tests/runner/main.sml:45-53`): the LSP oracle walk is
  split by its edits, so that no one test is the critical path (E1: 890 s, the whole milestone budget).

### Hosts (M5, M6, D6)

- **Nothing in the milestone or campaign level needs a non-Rune host.** `make` already builds with none when the
  release is fetched (E5); the check tier needs one in 6,890 tests, 18.1-18.3 % of its CPU (E5) [counted].
- **A host is a suite per host**: its build of the compiler, runedoc and runeopt, its compiles of tests/lang and
  tests/errors, its `lang/host-*` way, its part of `cross/*`, its Basis and library deviations. Tagged `host:NAME` and
  `nightly`. `make check-hosts` runs them all; `make check-hosts HOSTS=mlton` runs one.
- **The host suites run each night, one job per host, and at a campaign's close** (the owner's decision). The
  seven-build comparison (`cross/*`) runs where all six are built: the close, and a nightly job after the per-host jobs.
- **Their outputs are cached, their verdicts are not** (M5, D3): a host's compile of a test program depends only on its
  inputs (the program, the suite's shared files, the harness, the host's version and, for xc1, Rune's Basis; E4.4), so
  the nightly keeps the outputs and judges them again; a pass is never reused (E4: #49 passed and #50 failed on one
  commit).
- **runeopt, runeisa and runedoc are built by Rune** by default (E5: byte-identical outputs). Stage 0 stays the
  release download, with the previous build reused when the ISA has not changed (D6).

### Where the levels run (M9, D8)

- **This machine:** quick and milestone while working; campaign and the host suites at a close.
- **Pull requests:** the campaign level less hosts, built once, fanned out to 6-12 jobs (E7: 0.92 h at 6, 0.66 h at 12)
  [estimate].
- **Nightly:** one build job; test jobs per component (rhc in two shards), one per host, the mutants in shards, the
  measure runs on their own; a host job's failure is reported on its own and does not fail the Rune jobs (D7).
- **History is cached** between CI runs, so the scheduler orders by measured cost, and `-j` is set by the workflow,
  not by the load at start-up (`lib/test/runner/cli.sml:24-37`).

### What stays as it is

The runner's inventory, its filter language and tags, `--failed`, `--until-fail`, the expectation files
(`tests/basis/deviations.txt`), the history file, `make check` as the command a person types after `make`, and every
test's judgement. No test is deleted by this roadmap: tests move between levels, are split, or become cheaper (M7),
and each move is checked by the coverage guard (M11).

## Decisions

Twelve decisions, each with its options, the evidence and a recommendation. The owner took every recommendation on
2026-12-12, D6's stage 0 with the pin at v0.3 (*Amended while implementing*). Two parts were decided before the experiments ran (the owner, 2026-12-06), and are not reopened here:
the milestone level's budget, at most 15 minutes of wall time with this machine to itself (D4), and the host builds
of the compiler, kept and run per host each night and at each campaign's close (D6). Grades say how much of the test
system changes: none, small, medium, large.

| | Decision | Recommended | Rests on |
|---|---|---|---|
| D1 | The levels | B: `milestone` within `campaign` within `nightly`, plus `quick`; selection by component a mode on any level | E1, E2, E7 |
| D2 | Components | C: a map of paths kept by hand, libraries' users derived from the build files, no uncovered path | E1, E4 |
| D3 | Reusing results | A: none in the runner; only the hosts' outputs are cached (with D6) | E4, S |
| D4 | The milestone set | B: the small tests, every test that has caught a fault, then a rotation of the differential checks | E2, E3, E6 |
| D5 | The campaign set | B: check and nightly less hosts and measurements; at the close and on pull requests | E1, E7 |
| D6 | The hosts | host builds decided; stage 0 A with C; host suites per host with outputs cached; tools built by Rune | E5, E4 |
| D7 | Flakes | B: host jobs apart and retried once; quarantine with end dates; no retries in Rune's own suites | E1, E4 |
| D8 | CI | M1's fixes first; then one build and fan-out, per component and per host; mutants sharded | E7 |
| D9 | Make and the runner | B: `make check` is the milestone level; tests name the targets they need; the runner builds or refuses | E4, E5, reading |
| D10 | Slow tests | B: limits per level; measurement out of the levels; E6's fixes | E6, E1 |
| D11 | The coverage guard | B: mutant kills and the catalogue as the bar, runtime and compiler coverage as a floor | E2, E3 |
| D12 | The change-over | A: each milestone changes its docs; running campaigns switch at their next merge; aliases for a release | reading |

### D1. The levels

The brief names two levels, milestone and campaign, and says campaign tests run nightly too. Today there are the tiers
`quick`, `check` and `nightly` (`lib/test/runner/cli.sml:107-110`, `:128-134`), and `make check` runs `check`.

- **A. None: two levels as the brief has them.** `milestone` and `campaign`; the nightly is the campaign level plus
  whatever else runs at night.
- **B. Small: three nested levels, and selection as a mode. Recommended.** `milestone` within `campaign` within
  `nightly`, each a tag, `quick` kept as it is. `--changed` and `--component` narrow any level to the suites of what
  changed: that is the developer's loop, at whatever depth they ask. `measure` is outside every level.
- **C. Medium: four fixed levels.** A `dev` set per component besides the three, kept by hand.

**The evidence.** 91.8 % of the check tier's tests cost under 3 s and use 22 % of its CPU; 902 tests of 10 s or more
use 57 % (E1.4) [counted]: a level is a choice about those 902. The nightly is not the campaign level: it is that plus
the hosts (26.3 % of its CPU, E1), the mutants and the measurements, which a close need not wait for. A fixed dev set
per component (C) would duplicate what selection gives: touched components select a median 38.5 % of the check tier's
CPU on E1's branch commits, 14.6 % with the build's own files handled apart (E1.5) [counted].

**The strongest argument against.** Selection depends on a correct map (D2). A level the map does not reach is not
run in the developer's loop; the milestone and campaign levels, which do not select, catch it.

**What would reopen it.** A milestone level that cannot be held within its budget without failing the guard (D11):
then the milestone level would itself be selected by component, and the full milestone set would become a fourth
level.

Lands in M4.

### D2. Components

- **A. Small: hand-kept `covers:` globs, as today** (`tests/runner/main.sml:183-191`), with the broad inputs narrowed.
- **B. Medium: derived from the build files.** Each suite's component is the closure of the build file of the program
  it tests (`rune --plan`).
- **C. Medium: a hand-kept map of paths to components, libraries' users derived. Recommended.** A file
  `tests/runner/components.tsv` maps path globs to components at about the grain of E1's map; suites name their
  components by tag; a library's users come from the build files; a tracked path that matches no line fails a test
  of the runner (*The architecture*).

**The evidence.** Today a path covered by no glob selects everything (`lib/test/runner/cli.sml:82-83`): 40 of E1's
60 commits select every test, 24 of them because of such a path, the rest through the broad globs (E1.5) [counted];
unit-testing's E11 found 67 % in October. Closures (B) reach nearly everything: every program links the Basis and
the runtime, so a closure-based map selects as much as today's (E1.5) [counted]. Ownership (C) selects a median 38.5 %
on branch commits, and 14.6 % with no commit selecting everything when `Makefile`, `scripts/` and the runner's
registries are handled apart (E1.5) [counted]. Content keys would add 0.9-1.9 points of reuse over selection by path
(E4.5) [estimate]: the map is where the saving is.

**The strongest argument against.** An owner map misses breakage across components: G04, a change to the lint that
broke readline and terminal programs, would have run only the lint's suites (E1.3) [counted]. The milestone and
campaign levels, which do not select, are the backstop; the dev loop is not a gate.

**What would reopen it.** A regression that reaches master because a selected run passed and no level ran the suite
that would have caught it.

Lands in M3.

### D3. Reusing results

The plan proposed skipping a test whose inputs (compiler, VM, test files, arguments, environment) equal those of a
recorded pass. E4 built it and measured it.

- **A. None: no reuse in the runner; the hosts' outputs cached. Recommended.** The nightly host jobs keep each host's
  compiled outputs keyed by the host's version and the program, and judge them again each night (M5).
- **B. Medium: a content-keyed cache in the runner, local only.** E4's prototype (`reuse-prototype.patch`, 8 files,
  +242 -13).
- **C. Large: B, shared through CI's cache.**

**The evidence.** The prototype is sound: every one of 725 reused passes passed again when run (R3), a planted line in
an expected file re-ran exactly the 16 tests keyed on it (R6) [counted]. But it reuses almost nothing across commits:
every binary embeds the version and the commit (`scripts/gen-version.sh:36-48`), so no byte key holds from one commit to
the next (E4.1) [counted]. Without that, a compiler change leaves 47.0 % of tests/lang's bytecode identical on average
and none in 5 of 13 pairs, and 12 of those 13 changes also changed the runtime (E4.1) [counted]. Over 1,102 branch
commits content keys would reuse 45.9 % of the check tier against 45.0 % for selection by path (E4.5) [estimate]. The
hosts are different: their outputs change only with their inputs (the program, the suite's shared files, the harness,
the host and, for xc1, Rune's Basis), 67.8-75.6 % of their nightly CPU is reusable, and one pin changed in 66 days
(E4.4) [estimate].

**The strongest argument against.** The developer's loop: on an unchanged build the prototype skips every keyed pass
for 242 lines. `--failed` and `--changed` serve the same loop, and the compiles it cannot skip are nearly half of what
it saves (R2: the compiles cost 70.6 of the run's 188.7 CPU-s) [timed, load 35-37].

**What would reopen it.** A build that leaves the commit out of the binaries it tests (the version as data read at
run time), and a run of the prototype across real commits that reuses more than selection does.

Lands in M5 (the hosts' outputs).

### D4. The milestone set

The owner's budget: at most 15 minutes of wall time with this machine to itself, about 11,500 CPU-s, which E2's sets
fill in 821 s at `-j 14` (E2) [estimate]. Today's check tier is 48,741 CPU-s (E1) [counted].

- **A. Small: the check tier less its host tests and its tests of 60 s or more.**
- **B. Medium: a base of small tests, every test that has caught a fault, then a rotation. Recommended.** The base: the
  compiles of tests/lang, the default way, every test outside tests/lang under 10 s, and the differential checks' tests
  under 10 s (9,758 CPU-s, E2). Then every check test that has failed in a catalogued fault, whatever its CPU (for the
  faults before 2026-11-04, 67 tests, 42 of them outside the base, 513 CPU-s; among them six tests of 18.4 to 51.8 CPU-s
  that catch what the base misses; and the compile step of `make/test-lsp-protocol` once it is a test of its own), and
  E3's greedy runtime pairs (31 CPU-s). The rest of the budget: the differential checks, in E3's greedy order first,
  then in a seeded rotation so that every program comes round, always with levels and at least one stack way. E2's C3t
  is this set: 11,499 CPU-s, 821 s at `-j 14` (E2) [estimate]. The LSP oracles leave it: focus and store record exactly
  what the walk records (E6), and the walk, split by its edits, runs when the lsp component changes (M7).
- **C. Medium: by component only.** The suites of the components a milestone touched, at full depth.

**The evidence.** E2 scored thirteen candidate sets within the budget (`pareto.tsv`, `data/kills-per-set.tsv`)
[counted]:

| Set | CPU-s | Compiler mutants /68 | Cache /56 | rhc /57 | Catalogued faults /36 | Later faults /17 |
|---|---:|---:|---:|---:|---:|---:|
| The whole differential family (C1) | 22,666 | 61 | 49 | 34 | 25 | 15 |
| The base and the differential checks (C1f) | 11,499 | 61 | 49 | 34 | 25 | 15 |
| From history before 2026-11-04 (C3t) | 11,499 | 60, one not measured | 49 | 34 | 35 | 16 |
| The compiler's components only (C4-compiler) | 11,500 | 61 | 55 | 0 | 21 | 7 |
| The runtime's components only (C4-runtime) | 11,499 | 59 | 13 | 17 | 17 | 10 |
| C1f without rhc's suites (C1f-r) | 11,500 | 61 | 49 | 0 | 23 | 13 |

- *The mutants hardly tell the sets apart.* The check tier kills 61 of the 68 compiler mutants; 57 of them die in a
  compile or the default way, which every set holds, and only four (K01, K02, S01, S02, in levels and the stack ways)
  set the candidates apart (E2) [counted].
- *The catalogue does.* The base and the differential checks catch 25 of the 36 catalogued faults that failed a check
  test, as the whole family does at twice the CPU. The 11 they miss failed only tests outside tests/lang that cost over
  10 CPU-s each: `make/check-docs-generated`, `make/test-compiler-state`, the two `budgets/*/bootstrap`,
  `lib/compiler/api` and `heap/replay/compile-sigs/validate` catch ten of them for 206.5 CPU-s, and the 22 CPU-s compile
  of the LSP workspace tests inside `make/test-lsp-protocol` the eleventh, G31 (E2) [counted; timed, load 35-39].
- *Selecting by component alone loses where most faults are:* the compiler's components catch 21 of 36 and the runtime's
  17, against the base's 25 (C4) [counted]. That is why selection is a mode for the developer's loop (D1), not the
  milestone level.
- *tests/lang's ways are not where faults were found:* they caught no regression in two months (E1.3) [counted], 16 of
  27 ways reach no runtime line or branch the others do not, and 196 (program, way) pairs, 31 CPU-s, reach all that
  10,929 pairs reach (E3) [counted]. The ways exist to change when the collector runs, not which lines it runs, so
  coverage is the weak measure for them (E3) [inferred].
- *rhc's suites stay in the base.* They are 4,706 CPU-s of it (hs 4,247); taking them out buys 156 more programs'
  differential checks, which add no kill and no coverage, and loses two catalogued faults and every rhc mutant (C1f-r)
  (E2) [counted]. If the budget tightens, select rhc's suites by component but keep `hs/selectors` (6 tests, 118.4
  CPU-s), the one check suite written for the collectors' selector code (E2) [read].

**The strongest argument against.** History is scored on the faults it was built from: in sample it catches 36 of 36
by construction, and out of sample its gain over the base is one fault (T02) of 17 (E2) [counted]. The faults that
escaped each lived in one large program (G31; C17, which E2 replayed), and a rotation of 58 of 421 programs holds a
given program with probability 0.14 (E2) [inferred]. And some runtime code no milestone test reaches: G44, in the
collectors' selector thunks, failed only nightly `hs/jit` tests, and no run of tests/lang in any way reaches
`gc_select` (`runtime/gc/gc.h:248-261`) in E3's 27 ways (E2) [counted]. The campaign level runs all of those.

**What would reopen it.** The guard (D11) failing on the set as chosen; a budget the owner changes.

Lands in M4, with M7 (the cheap forms it needs).

### D5. The campaign set

- **A. None: today's check tier, as `make check` runs it.**
- **B. Small: the check and nightly tiers less the host suites and the measurements. Recommended.** Run at a
  campaign's close before it merges, on this machine, and as the pull-request check in CI, split.
- **C. Medium: B plus the host suites.**

**The evidence.** None of the 13 regressions since 2026-10-01 was caught by a host test alone, and all nine host faults
came from SML/NJ (E1.3) [counted]. Host tests are 18.1 % of the check tier's CPU and 26.3 % of the nightly's (E1.4)
[counted]. In CI, B fits a pull-request workflow in 0.92 h on 6 jobs or 0.66 h on 12; on this machine it is about
100,000 CPU-s, some 2 h with the machine to itself at the 11-30 run's rate of about 14 CPU-s a second (E7; the lead's
derivation) [estimate]. The hosts still run at the close, by the owner's decision (D6), so C is what a close runs in
all; B is what a pull request and a mid-campaign check run.

**The strongest argument against.** The catalogue sees only failures that reached a full run: a host-only failure
fixed before a gate leaves no record (E1, *Not established*).

**What would reopen it.** A regression caught only by a host suite at a close or a night.

Lands in M4 and M9.

### D6. The hosts

**Decided (the owner, 2026-12-06):** the compiler stays buildable by MLton, Poly/ML, SML/NJ and MLKit; its host builds
and the seven-build comparison leave `make check` and the milestone level, and run in a nightly job per host and at
each campaign's close. AGENTS.md's rule (`AGENTS.md:310-316`) is rewritten to say so. What is left open:

**Stage 0.** Today the first of the Rune release download, Poly/ML and MLton (`scripts/boot-host.sh:44-58`), pinned
to 0.1 (`scripts/fetch-hosts.sh:72`).
- **A. None: the release download.**
- **B. Small: a seed of bytecode in the tree** (`docs/plans/bootstrap.md`).
- **C. Small: the previous build, when the ISA has not changed.**
- **Recommended: A with C,** and the pin moved to the newest release that builds master (decided: v0.3). A stage 0 from nothing costs
  101.6 s (E5) [timed, load 56]; a seed is 1.2 MB compressed and would need a new copy about once in four merges, since
  the ISA changed in 11 of 41 (E5) [counted]. v0.3 as stage 0 builds master in 35 s less (E5) [timed, load 50]. The
  previous build saves 172.6 s for 66.3 s, but carries a fault of one build into the next and needs the old VM (E5)
  [timed, load 56]; it is an option, not the default. The owner's bootstrap brief wants the seed in the tree: a seed
  that is the release's, with the VM it runs on, is A in the tree.

**The oracle suites.** Each host's compiles and runs of tests/lang, tests/errors, the Basis and the libraries.
- **Recommended:** a suite per host (`host:NAME`), nightly and at the close; their outputs cached and judged again
  (D3 A); nothing of them in the milestone or campaign level.

**The tools.** runeopt, runeisa and runedoc are built by MLton today where it exists (`Makefile:2362-2364`).
- **Recommended:** built by Rune by default. E5: Rune's runeisa gives byte-identical output; the native ways pass with
  Rune's runeopt (806 tests) [counted]. Rune's builds cost little more: runeopt 2.8 times on small programs (0.05 s a
  program) and 0.87 times on the compiler, with a third of the memory; runedoc 1.45 times on `check-docs-generated` (+22
  s), which uses Rune's runedoc already (E5) [timed, load 34-40]. A fault in Rune's compiler now reaches runeopt too;
  MLton's builds stay in the host suites (`cross/runeopt`, `cross/runedoc`) to catch it.

**The scripts.** `fetch-hosts.sh` fetches all seven by default (`scripts/fetch-hosts.sh:91-96`) and `doctor.sh`
checks all (`scripts/doctor.sh:46-51`).
- **Recommended:** both default to Rune alone; `make hosts HOSTS=all` and `make doctor SCOPE=all` for the rest.

**The strongest argument against.** A host-only fault is found a night later, not in the commit that made it. The
catalogue has none such in two months (E1.3) [counted].

**What would reopen it.** A Basis or compiler change that a host build rejects and a later commit builds on before the
night reports it.

Lands in M6, with M5 for the cache.

### D7. Flakes

Today nothing uses the runner's `flaky` tag (one retry; `lib/test/runner/run.sml:221-227`) or
`tests/runner/quarantine.txt` (`lib/test/runner/run.sml:237-241`). Host flakes are answered by HOST-FLAKY rows added
after a nightly fails (*Where we are*).

- **A. None: rows as today.**
- **B. Small: host jobs apart, retried once; quarantine with end dates. Recommended.** A host job's failure is
  reported apart and does not fail the Rune jobs; host suites carry `flaky`; a known host failure goes into
  `quarantine.txt` with an end date; no new HOST-FLAKY rows after the fact. Rune's own suites are never retried.
- **C. Small: retry everything once.**

**The evidence.** All nine host faults of the catalogue came from SML/NJ; the seven flakes of Rune's own tests were
load (E1.3) [counted]. Per-host jobs would have kept nightlies #10, #14, #50 and #63 green (E1) [inferred]. Nightly #49
passed and #50 failed on the same commit, a SML/NJ flake (E4.4) [counted]: a retry is what the host jobs need.

**The strongest argument against.** A retry hides real nondeterminism; that is why C is not recommended, and why the
FLAKY verdict is reported, not hidden.

**What would reopen it.** A flake in Rune's own suites that is not load.

Lands in M9.

### D8. CI

- **A. Small: M1's fixes only, one nightly job.**
- **B. Medium: M1's fixes, then per component and per host, each job building.**
- **C. Medium: M1's fixes, then one build job and fan-out. Recommended.** The nightly: test jobs per component (rhc in
  two shards), one per host, compiler-mutants in shards; the pull-request check: the campaign level less hosts in 6-12
  jobs; history cached; `-j` set by the workflow.

**The evidence.** The nightly's overruns have cheap causes (E7): the measurement harnesses (-27 %), two of the tests
that pass by timing out (upper_unicode and zmtp, -5 %), no history (-1.6 %) [estimate, simulated], and `-j` taken from
the load at start-up, 2 of 4 processors on every nightly (`lib/test/runner/cli.sml:24-37`) [counted]. The first three
bring it to 3.55 h at `-j 2` (E7.2) [estimate]; at today's 33,072 tests `-j 3` used 1.8 times the CPU for a 20 % longer
wall, so the runners are likely 2 cores with SMT and `-j 4` stays unmeasured (E7.3) [inferred]. Split per component and
per host, the longest test job is about 1.0 h and the workflow 1.88 h, set by compiler-mutants (E7.2) [estimate].
Fan-out costs about the same wall as every job building and 11 % fewer runner-minutes at night, 42 % fewer for the check
tier less hosts in eight jobs (E7) [estimate]. The campaign level less hosts takes 0.92 h in 6 jobs and 0.66 h in 12
(E7) [estimate].

**The strongest argument against.** Fan-out adds parts that break: a failed build fails every test job, and artefacts
lose their file modes, so `bin/` travels as a tar (E7) [read]. Minutes are free for a public repository, so B costs
nothing more; it is the 20 concurrent jobs that C saves.

**What would reopen it.** A measured nightly at `-j 4` that gives 30 % or more (E7: then A alone holds for a while), or
runners with more cores.

Lands in M1 (fixes) and M9 (shape).

### D9. Make and the runner

unit-testing's D21 made the runner the test system; make targets are its filters and prerequisites, and 282 scripts
are gone (*Where we are*). What remains is who builds what a test needs, and what `make check` means.

**What `make check` runs.**
- **A. The campaign level.** A person after `make` waits about 2 h with the machine to itself (E7) [estimate].
- **B. The milestone level. Recommended.** The owner's brief keeps `make check` for a person after `make`; 15 minutes
  is what a person waits. `make check-campaign` runs the campaign level, `make check-hosts` the hosts.

**Who builds a test's prerequisites.**
- **A. `check-tools`, as today** (`Makefile:2367`): everything before any test.
- **B. Tests name their targets; the runner makes them. Recommended.** Once per target, before the first test that
  needs it; with `--no-build`, a test whose target is stale is an ERROR that prints the command.
- **C. `bin/rune-build` builds them** (unit-testing's D21, option C).

**The evidence.** The runner already runs make steps as `sh -c make TARGET` (`tests/runner/main.sml:45-53`) and checks
capabilities by probing files (`:108-142`); B extends that. Today a tree built by `make` alone fails 492 tests of E4's
sample, in the 12 ways on the variant VMs (gcbits, cards, escape), with exit 127 and several tools' tests with 126 or a
crash, because only `check-tools` builds their VMs and tools and the tests do not say they need them
(`tests/runner/lang.sml:382-384`; E4, *What broke*) [counted]. C needs build files for C code and generated files, which
`rune-build` does not have.

**The strongest argument against B for `make check`.** Every doc and memory that says "`make check` before finishing"
means the full tier today; after B it means fifteen minutes. A campaign that keeps the old habit at its close runs
less than it should. M10 rewrites those texts in the same commit (D12).

**What would reopen it.** A milestone level that cannot hold its budget.

Lands in M8 (prerequisites, make steps) and M4 (what `make check` runs).

### D10. Slow tests

The brief's line 18. E6 reviewed every test of 30 s or more in a check or nightly run: 383 tests (E6) [counted].

- **A. None: review once, fix what E6 found.**
- **B. Small: limits per level, reported by the runner. Recommended.** A milestone test over 10 s of CPU says why in
  its inventory entry; no milestone test over 60 s; a test over 300 s runs only at night; measurement harnesses carry
  `measure` and leave every level; a timeout is never a pass, whatever the expectation says. The runner's report lists
  breaches (M2).
- **C. Medium: B enforced as failures.**

**The evidence.** Tests of 10 s or more are 902 and 56.9 % of the check tier's CPU; of 30 s or more, 167 and 34.0 %; of
60 s or more, 72 and 26.2 %; of 300 s or more, 8 and 10.4 % (E6) [counted]. E6's verdicts over the 383: 89 made cheaper
or a defect fixed, 117 split, 68 moved, 1 to a measure mode, 108 kept; in the check tier, the first two take 10,958
CPU-s (22.5 %) out of the milestone level and the moves another 2,849 (5.8 %) to the per-host jobs; in the nightly,
10,486 s, about 31 % of #66 (E6) [counted; the nightly share an estimate]. Six tests pass by timing out (two hs tests,
`hs/desugar/orders/...upper_unicode` and `hs/snapshot/lang/4-of-8`, and four Poly/ML hangs) and one tagged `quick` costs
123-179 s (E6) [counted].

**The strongest argument against C.** A limit in CPU seconds depends on the machine and its load; as a failure it would
flake. As a report it guides.

**What would reopen it.** Limits that the report shows broken by many new tests each month.

Lands in M2 (the report) and M7 (the fixes).

### D11. The coverage guard

"Without compromising on coverage" needs a measure. None exists today.

- **A. None: trust the review.**
- **B. Medium: faults as the bar, coverage as a floor, re-measured on a schedule. Recommended.**
  - The measures: (1) the compiler mutants, run through the milestone set's own tests and judges; (2) E1's catalogue,
    scored against the set, with real replays (the fault's commit, its fix reverted) where the fix reverts cleanly; (3)
    the C runtime's lines and branches (gcov) and the compiler's positions (E3's `pccov` VM) that the set reaches,
    against the campaign level's.
  - The bar: the milestone set kills every mutant the campaign level kills (61 of 68 today), and misses no catalogued
    fault the campaign level catches without a recorded decision. The floor: no line or position the campaign level
    reaches goes unreached without a decision.
  - The schedule: coverage each night; the mutants each week and whenever the compiler's sources change; the
    catalogue at each new entry. A drop fails the guard's job; a change to the set that lowers the bar needs the
    owner's word.
- **C. Small: coverage only.**

**The evidence.** The mutants run per set are cheap where it matters: 57 of the 61 kills come from compiles and the
default way, which every set holds, so only four mutants (K01, K02, S01, S02) need running per set, 2,163 CPU-s; all 68
cost 26,171 CPU-s (E2) [counted]. Coverage is cheap too: about 4,100 CPU-s for the runtime and 1,324 CPU-s for 1,048
compiles on the `pccov` VM (E2, E3) [timed, load 33-59 and 38]. The check ways' runs of tests/lang reach 12,831 of the
runtime's 17,430 lines and 9,952 of its 21,173 branch arcs (E3) [counted]. But coverage does not predict what finds
faults: 50 of the 68 compiler mutants die in a compile, and of the 13 that only a few programs kill, the killing program
was in the 73 that a greedy cover of the compiler's functions needs for 5 (E3) [counted]. Hence C is not enough:
coverage is the floor, the faults the bar.

**The strongest argument against.** Within the budget, the compile kills and the coverage are the same for every
candidate set; only four mutants and the 36 catalogued faults tell sets apart (E2) [counted]. The mutants and the
catalogue are samples, chosen by people and by what reached a full run; a set tuned to them may miss the next kind.
That is why the campaign level still runs everything before a merge.

**What would reopen it.** A regression caught at a close that the milestone set, by the guard's own measure, should
have caught.

Lands in M11.

### D12. The change-over

- **A. Small: each milestone changes its own docs, instructions and memory; running campaigns switch at their next
  merge of master; old make targets stay as aliases for one release. Recommended.**
- **B. Medium: one switch, all docs at once at the end.**

**The evidence.** unit-testing part 2 changed docs in the commit that changed behaviour (its rule 5,
`docs/plans/unit-testing-part2.md:93-97`) and left no stale instruction behind; the doc sweep is large: `make check`
appears in 133 lines of 17 living docs, `make test-` in 136 of 20 (*Where we are*) [counted]. The haskell2010 campaign
works now by today's rules and edits `tests/runner/main.sml` and the `Makefile` (*Constraints*).

**The strongest argument against.** A changes the rules under running campaigns in steps; each step must keep the old
commands working, which is what the aliases are for.

**What would reopen it.** A campaign that cannot merge master because a target it uses has gone.

Lands in M10, and in every milestone's own commit.

## The milestones

Each milestone is one commit or a few. Until M4 lands, each commit leaves today's `make check` green; from M4 on,
each leaves the milestone level green and the campaign level green at the milestone's last commit. A milestone that
changes a command, a target or a rule changes, in the same commit, every living doc, instruction and memory file
that names it (D12; *Appendix: what each document must say*). A milestone that changes the workflows is checked by a
run the owner starts: no workflow is run without the owner's word. The sizes are lines of code, tests and YAML
[estimate], from the prototypes where there is one.

**Order.** M1 and M7 stand alone and go first: they cut the time without changing how anything is chosen. M2 comes
before M3, which needs its reports. M8 comes before M6, because the hosts leave `check-tools` by the tests naming what
they need. M4 needs M3, M7 and M8: the milestone set is chosen from cheap tests, by component, with their
prerequisites. M5 needs M6, M9 needs M4 and M6, and M11 needs M4. M10 is the last sweep; each milestone before it
changes its own docs.

| Milestone | Rests on | After | Size [estimate] |
|---|---|---|---|
| M1. The nightly under six hours | D8, D10 | none | 150 |
| M2. Measurement in the runner | D10, D1 | none | 350 |
| M3. Components and suites | D2 | M2 | 600 |
| M4. The levels | D1, D4, D5, D9 | M3, M7, M8 | 450 |
| M5. The hosts' outputs cached | D3, D6 | M6 | 250 |
| M6. The hosts out of the default | D6 | M8 | 500 |
| M7. Slow tests | D10, D4 | none | 700 |
| M8. Make to the runner | D9 | M2 | 800 |
| M9. CI | D7, D8, D5 | M4, M6 | 400 |
| M10. Docs, instructions and memory | D12 | every other | 600 |
| M11. The coverage guard | D11 | M4 | 400 |

### M1. The nightly under six hours (D8, D10; size, about 150 lines [estimate]; after none)

* **What:**
  - The measurement harnesses leave the nightly tier: `hs/simplify/lazy` and `hs/simplify/corpus`
    (`tests/runner/hssimplifyfigures.sml:243-299`) judge without measuring (`hs-simplify-judge.patch`), and the census
    and perf runs, with `make/test-lsp-scale-times`, are tagged `measure`, not `nightly`, and run in a job of their own
    in `.github/workflows/nightly.yml`, alone on its runner (E7: at most -27 % of the nightly, which counts the 235 lazy
    and corpus tests as gone; as judges they keep about 7 % of their cost, E6) [estimate].
  - `hs/desugar/orders/...upper_unicode` stops passing by two 600 s timeouts (`tests/runner/hsdesugar.sml:128-138`):
    the fix made in `hs/interp-vm` by `0e1a8d5364` is made here too (E6) [read].
  - A deviation that says a host's run hangs skips the test, reported as a known hang, instead of waiting for the
    timeout and calling it a pass: four Poly/ML tests, 787.5 s of wall a night for 3.1 s of CPU
    (`tests/lib/deviations.txt:47`, `tests/basis/deviations.txt:446-447,496-497`; E6) [counted].
  - `hs/snapshot/lang/4-of-8` stops comparing two timeouts as equal (`tests/runner/hssnapshot.sml:72-100`): with
    `hs-timeouts.patch` it passes in 383.8 s instead of 1,271 s (E6) [timed, load 49-51].
  - The history is cached between runs: `build/test-history.tsv` is restored before `bin/rune-test` and saved after, in
    `.github/workflows/nightly.yml` and `.github/workflows/check.yml` (`actions/cache`, keyed by workflow and branch).
  - The workflows set `-j` (`bin/rune-test run -j 2 ...`), so runs compare and the load at start-up no longer
    decides (`lib/test/runner/cli.sml:24-37`). One nightly at `-j 4`, started by the owner, says whether to keep 2.
* **What does not land:** any split of the nightly (M9); any change to what `make check` runs.
* **Starts from:** E6's `hs-timeouts.patch` and `hs-simplify-judge.patch`; E7's `results/E7/scripts/sched.py` to
  predict the run.
* **Rests on:** D8 (the fixes before the shape), D10 (measurement out of the levels).
* **Done when:**
  - one nightly, started by the owner, finishes under 4 h at `-j 2` (E7: 3.55 h predicted) [estimate];
  - no test in its events passes after a timeout (a judge that accepts a timed-out run is listed and fixed);
  - its history file is restored on the next run (the scheduler's costs are not all 1.0, `lib/test/runner/run.sml:195`);
    - `bin/rune-test list tag:measure` holds the census and perf runs and `make/test-lsp-scale-times`, and `tag:nightly`
    holds none of them; `hs/simplify/lazy` and `corpus` stay in the nightly as judges.
* **Touches:** `.github/workflows/nightly.yml`, `.github/workflows/check.yml`, `tests/runner/hssimplifyfigures.sml`,
  `tests/runner/hsdesugar.sml`, `tests/runner/hssnapshot.sml`, `tests/runner/libhosts.sml`, `tests/runner/matrix.sml`,
  `tests/lib/deviations.txt`, `tests/basis/deviations.txt`, `docs/testing.md`.

### M2. Measurement in the runner (D10, D1; size, about 350 lines [estimate]; after none)

* **What:**
  - Each row of `events.jsonl` carries the test's suite and its level tags (and its components, once M3 lands).
  - `bin/rune-test stats [RUN]` prints CPU and wall per suite, per level and per component, and the critical path,
    from a run's events: the tables E1 made by script.
  - The slow-test report: tests whose CPU breaks their level's limit (D10: 10 s in the milestone level without a
    reason, 60 s in it at all, 300 s outside the nightly), with the reason the inventory gives.
  - The scheduler: an exclusive job at the head of the ready list holds back every other job until nothing runs
    (`lib/test/runner/scheduler.sml:104-106`); it is started first, or when the machine has drained, without blocking
    jobs behind it (E1, *What broke*).
* **What does not land:** components (M3), the levels' tags (M4).
* **Starts from:** E1's `scripts/` (the tables), `results/E1/tables/`.
* **Rests on:** D10, D1.
* **Done when:**
  - `bin/rune-test stats` on the run of 2026-11-30 gives E1's per-suite CPU within 0.1 % [counted against E1];
  - the slow-test report on that run lists E6's 167 check tests of 30 s or more;
  - a run with one exclusive test and many small ones starts the small ones (a test of the scheduler).
* **Touches:** `lib/test/runner/report.sml`, `lib/test/runner/scheduler.sml`, `lib/test/runner/cli.sml`,
  `lib/test/runner/history.sml`, `tests/runner/` (the runner's own tests), `docs/testing.md`.

### M3. Components and suites (D2; size, about 600 lines [estimate]; after M2)

* **What:**
  - `tests/runner/components.tsv`: each tracked path's component, by glob. A test of the runner fails when a file of
    `git ls-files` matches no line or two.
  - Suites name their components with `component:NAME`; the `covers:` tags go (`tests/runner/main.sml:183-191`, and
    every `covers:` in `tests/runner/`).
  - A library's users are read from the build files: a change under `lib/NAME/` selects the suites of `NAME` and of
    every component whose build file reaches it (`rune.build:5`).
  - `--component NAME` and `--changed [REV]` (today's `--affected`, kept as its alias) select through the map; the
    build's own files select the build's suites and the milestone level (*The architecture*).
* **What does not land:** levels (M4); any test moved or removed.
* **Starts from:** E1's provisional map (`results/E1/components.tsv`, `results/E1/scripts/components.py`).
* **Rests on:** D2.
* **Done when:**
  - every tracked file maps to one component;
  - E1's sample of 60 commits, replayed with `--changed`, selects everything for no branch commit (the 6 master merges
    still may), and a median of at most 40 % of the check tier's CPU on its branch commits (E1: 14.6-38.5 %) [counted
    against E1];
  - a change to `lib/json/` alone selects json's suites and the compiler's;
  - `bin/rune-test list --component rhc` lists the hs suites.
* **Touches:** `tests/runner/components.tsv` (new), `tests/runner/main.sml`, `tests/runner/*.sml` (tags),
  `lib/test/runner/cli.sml`, `docs/testing.md`.

### M4. The levels (D1, D4, D5, D9; size, about 450 lines [estimate]; after M3, M7, M8)

* **What:** - The tags `milestone` and `campaign` (`measure` comes from M1); `--level NAME` (with `--tier` as its
  alias); each level holds the one before (*The architecture*), checked by a test of the runner.
  - The milestone set of D4; the campaign set of D5.
  - `make check` runs the milestone level (`Makefile:2386-2387`); `make check-campaign` the campaign level; the tag
    `check` becomes an alias of `campaign` for one release, so an old `--tier check` runs more, never less.
  - `bin/rune-test levels`: each level's tests and predicted CPU, and whether the milestone level fits its budget.
* **What does not land:** the hosts' suites (M6); CI's shape (M9).
* **Starts from:** E2's set C3t and its scorer (`results/E2/pareto.py`, `results/E2/pareto.tsv`,
  `results/E2/data/kills-per-set.tsv`).
* **Rests on:** D1, D4, D5, D9.
* **Done when:**
  - the milestone level's predicted CPU is within 11,500 CPU-s, and one run of `make check` with this machine to itself
    takes at most 15 minutes of wall time [timed, load under 1];
  - E2's score of the chosen set holds: the replayed regressions and mutant kills of D11's bar;
  - the campaign level holds every test of today's check and nightly tiers but the host suites and `measure`.
* **Touches:** `tests/runner/*.sml` (tags), `lib/test/runner/cli.sml`, `Makefile`, `docs/testing.md`, `AGENTS.md`.

### M5. The hosts' outputs cached (D3 A, D6; size, about 250 lines [estimate]; after M6)

* **What:**
  - Each host suite keeps what the host produced (compiled programs, their outputs) keyed by the host's version and
    the program's bytes; a nightly with a hit judges the kept output again instead of compiling.
  - The cache lives in CI's cache, one entry per host, and names the runner image in its key.
  - A pass is never reused: the judgement runs each night (E4.4: #49 passed and #50 failed on one commit).
* **What does not land:** reuse in Rune's own suites (D3 A).
* **Starts from:** E4's `reuse-prototype.patch` (its keys), narrowed to the hosts' outputs.
* **Rests on:** D3 A, D6.
* **Done when:** a nightly whose hosts have not changed reuses at least 60 % of the host suites' CPU (E4.4: 67.8-75.6 %)
  [estimate] and every host output is judged; a changed pin misses every entry of that host.
* **Touches:** `tests/runner/lang.sml`, `tests/runner/libhosts.sml`, `tests/runner/oracles.sml`,
  `.github/workflows/nightly.yml`.

### M6. The hosts out of the default (D6; size, about 500 lines [estimate]; after M8)

* **What:**
  - Host builds leave the default: `host-builds`, `mlton` and `smlnj-legacy` leave `CHECK_TOOLS`
    (`Makefile:2352`), and with M8 nothing builds what no selected test needs.
  - The host suites: each host's ways of tests/lang and tests/errors (`tests/runner/lang.sml:113-117`, `:167`), its
    Basis and library runs, and `cross/*` (`tests/runner/oracles.sml:1468-1478`) are tagged `host:NAME` and
    `nightly`, not `check`; `make check-hosts [HOSTS=...]` runs them and builds what they need.
  - runeopt, runeisa and runedoc are built by Rune by default (`Makefile:2362-2364`); `check-isa`, the native tests
    (`tests/runner/nativechecks.sml:10`), `scenarios/install` and `matrix-cache-faults`
    (`tests/runner/matrix.sml:204-208`, E5's `matrix-cache-faults-rune.patch`) use Rune's builds.
  - `scripts/fetch-hosts.sh` fetches Rune alone by default (`:91-96`); `scripts/doctor.sh` checks Rune's scope by
    default (`:46-51`); the session hook fetches Rune alone (`.claude/hooks/session-start.sh:83-99`).
  - Stage 0: the release download, pinned to the newest release that builds master; the previous build reused when
    the ISA has not changed (D6).
  - `AGENTS.md:310-316` says: the compiler builds with every host; the host builds and the seven-build comparison run
    each night per host and at each campaign's close (`make check-hosts`).
* **What does not land:** the cache of the hosts' outputs (M5); CI's per-host jobs (M9).
* **Starts from:** E5's patches (`list-needs.patch`, `matrix-cache-faults-rune.patch`) and its list of 6,890 tests.
* **Rests on:** D6.
* **Done when:**
  - with the hosts hidden (a private mount namespace, as E5 did), `make`, `make check` and `make check-campaign` pass
    and no test is an ERROR for a missing host;
  - with them, `make check-hosts` passes and its `cross/*` compares all seven builds;
  - `make doctor` passes with Rune alone.
* **Touches:** `Makefile`, `tests/runner/lang.sml`, `tests/runner/oracles.sml`, `tests/runner/nativechecks.sml`,
  `tests/runner/matrix.sml`, `tests/runner/scenariojobs.sml`, `scripts/fetch-hosts.sh`, `scripts/doctor.sh`,
  `scripts/boot-host.sh`, `.claude/hooks/session-start.sh`, `AGENTS.md`, `docs/building.md`, `cloud/SETUP.md`.

### M7. Slow tests (D10, D4; size, about 700 lines [estimate]; after none)

* **What:** E6's verdicts (89 tests made cheaper, 117 split, 68 moved; *Appendix: tests of 30 s or more*), one
  commit per kind:
  - the LSP oracles: focus and store leave the milestone level, since their records equal the walk's (E6: three
    records byte-identical); the walk is split by its 18 edits and runs in the milestone level only when the lsp
    component changes. Recording and comparing (`--record`, `--against`) is not the way: it cost 1.9 and 2.3 times the
    walk's CPU, for the SHA-256 of every answer computed in bytecode (E6) [timed, load 38-54];
  - the thunk kernels (`thunks-spin.patch`): 662.5 to 192.0 CPU-s, and they kill every mutant the old ones killed and
    four more (E6) [counted; timed, load 52-62];
  - the seven heavy programs of tests/lang in the twelve GC ways only at night (`lang-heavy.patch`: 84 jobs, 4,212 s,
    8.6 % of the check tier) [counted];
  - the astra test's budget (`astra-budget.patch`: 10,000,000 to 100,000, the same error at a twentieth of the CPU) (E6)
    [timed, load 33];
  - the splits E6 names: `jit/@boot`, incremental `--steps`, the functors' and rhc's `@generated` counts, levels and
    units;
  - `hs/roundtrip/rhc/@generated` out of `quick` (123-179 CPU-s in a tier promised "under a minute",
    `docs/testing.md:158`) [counted].
* **What does not land:** a test removed; a judgement weakened. A test split into a cheap and an expensive part keeps
  both, at different levels.
* **Starts from:** E6's patches (*Appendix: prototypes*).
* **Rests on:** D10; D4, whose milestone set needs these cheap forms.
* **Done when:** each test E6 marked "cheaper" runs in its new form with the same verdict on today's tree and on a
  planted fault of its kind; the check tier's CPU, timed alone, falls by E6's sum within 10 %.
* **Touches:** `tests/runner/hs*.sml`, `tests/runner/lang.sml`, `tests/runner/main.sml`, the LSP test drivers,
  `docs/testing.md`.

### M8. Make to the runner (D9; size, about 800 lines [estimate]; after M2)

* **What:**
  - `Test.needs TARGETS`: a test names the make targets it needs; the runner makes each once, before the first test
    that needs it, with the make that started it (`CHECK_MAKE`, `Makefile:2385`); `--no-build` makes a stale target an
    ERROR that prints the command.
  - `check-tools` goes (`Makefile:2367`); its contents become the needs of the tests that use them. Every test that
    runs a VM or a tool says so: the GC ways' VMs (`tests/runner/lang.sml:382-384`), `rune-protocol-check`,
    `rune-budget`, `rune-heap-check`, `rune-native-check` (`Makefile:2367`), `bin/rune-repl`
    (`tests/runner/replprotocolchecks.sml:20`), `bin/runevm-census` (`tests/runner/heapchecks.sml:40`) (E4).
  - The make steps inside the runner (`tests/runner/main.sml:45-53`) become runner tests; the LSP oracle walk is split
    by its 18 edits (M7).
  - `runtime/version.h` leaves `VM_HDRS` (`Makefile:181`, `:1010`): only `runtime/main.c` and `runtime/prims.c`
    include it, so only they rebuild on a new commit (E4).
  - The `make test-*` aliases stay for one release and print the `bin/rune-test` command they run.
* **What does not land:** `rune-build` as the builder (D9 C).
* **Starts from:** E5's `list-needs.patch`; the runner's capability probes (`tests/runner/main.sml:108-142`).
* **Rests on:** D9.
* **Done when:**
  - in a tree built by `make` and `make bin/rune-test` (amended: `all` does not build the runner), `bin/rune-test run
    'lang/register-gcbits/basis.array_ops'` builds its VM and passes; with `--no-build`, it is an ERROR that prints
    `make bin/runevm-gcbits`;
  - a filtered run builds only what its tests need (a test of the runner over `--dry-run`);
  - a commit that changes nothing in `runtime/` but the version recompiles two objects.
* **Touches:** `lib/test/unit/test.sml` (`Test.requires` is at `:24`), `lib/test/runner/run.sml`, `tests/runner/*.sml`,
  `Makefile`, `docs/testing.md`.

### M9. CI (D7, D8, D5; size, about 400 lines [estimate]; after M4, M6)

* **What:**
  - `.github/workflows/nightly.yml`: one build job (its `bin/` and `build/` as a tar artefact); test jobs per
    component, rhc in two shards; one job per host, whose failure is reported apart and does not fail the Rune jobs;
    `compiler-mutants` in shards; the `measure` job of M1.
  - `.github/workflows/check.yml`: the campaign level less hosts, built once, in 8 jobs (E7: about 0.66-0.92 h)
    [estimate].
  - Host suites carry `flaky` (one retry, `lib/test/runner/run.sml:221-227`); a known host failure goes into
    `quarantine.txt` with an end date; no new HOST-FLAKY row after a night fails.
  - The MLKit job: the pool `matrix` serialises its 525 tests (at least ~54 min, E7) [counted]; the job learns why the
    pool exists and gives each test its own state, or keeps the hour in a job of its own.
* **What does not land:** a workflow the owner has not seen run.
* **Starts from:** E7's simulation (`results/E7/scripts/sched.py`) for the shards.
* **Rests on:** D7, D8, D5.
* **Done when:** one nightly, started by the owner, passes with no job over 2 h and the workflow under 2.5 h
  (E7: 1.88 h) [estimate]; a planted host failure leaves the Rune jobs green and is reported; the pull-request check
  finishes under 1 h.
* **Touches:** `.github/workflows/nightly.yml`, `.github/workflows/check.yml`, `tests/runner/quarantine.txt`,
  `tests/runner/*.sml` (the `flaky` tags), `docs/testing.md`.

### M10. Docs, instructions and memory (D12; size, about 600 lines of prose [estimate]; after every other)

* **What:** a sweep after each milestone's own changes: what *Appendix: what each document must say* lists.
  - `AGENTS.md`: a table of what to run when (while editing; after a milestone; at a campaign's close; what CI runs),
    replacing `:317-347`; the host rule `:310-316` (M6).
  - `docs/testing.md`, `docs/building.md`, `README.md`, `cloud/SETUP.md`, `cloud/ENVIRONMENT.md`, the READMEs that
    name make targets, the `Makefile`'s header.
  - The agents' memory: `rune-verification.md`, `rune-branch-rules.md` and the others the appendix names.
  - Running campaigns' `common.md` files: at their next merge of master, by their own leads (D12).
* **What does not land:** rewrites of finished roadmaps under `docs/plans/`: they are history.
* **Rests on:** D12.
* **Done when:** no living doc names a removed target or the old meaning of `make check` but to say what replaced it;
  `make check-docs` passes.
* **Touches:** the files above.

### M11. The coverage guard (D11; size, about 400 lines [estimate]; after M4)

* **What:**
  - A job that measures the milestone level against the campaign level, on D11's schedule: the runtime's lines and
    branches (a gcov build of the VMs, with `cov-exit.patch`'s fix) and the compiler's positions (the `pccov` VM) each
    night; the compiler mutants each week and whenever the compiler's sources change, through the milestone set's own
    tests and judges; the catalogue's faults at each new entry, replayed where the fix reverts cleanly (kept as patches
    under `tests/guard/`).
  - A baseline in the tree (`tests/guard/baseline.tsv`: kills, faults caught, lines and positions reached); the job
    fails when a figure drops below it.
  - A change to the milestone set that lowers the baseline says so in its commit, and needs the owner's word.
* **What does not land:** a guard over the campaign level itself; it is the reference.
* **Starts from:** E2's mutant runner and scorer (`results/E2/mutrun.py`, `results/E2/pareto.py`), E3's gcov and
  `pccov` builds (`results/E3/`, `results/E3/cov-exit.patch`).
* **Rests on:** D11.
* **Done when:** the nightly part runs in under 2 h on a runner and the weekly part in under 6 h [estimate]; a planted
  removal of a test that alone kills a mutant, or alone catches a catalogued fault, fails it.
* **Touches:** `tests/guard/` (new), `tests/runner/`, `runtime/sys/sys_posix.c` (the gcov exit),
  `.github/workflows/nightly.yml`, `docs/testing.md`.

## Testing

This roadmap changes the tests themselves, so its own changes are tested in three ways: the runner's tests of the
runner, a check that each moved test still finds what it found, and runs that only the owner can start.

- **The runner's own tests** (`tests/runner/`, the `runner` suite) cover each new piece by a small inventory of its
  own: the component map (every tracked file maps to one component, M3); the levels' nesting and the milestone
  level's predicted cost (M4); the scheduler with an exclusive job at the head (M2); a test that names a target it
  needs, built once, and refused with `--no-build` (M8); the `measure` tag in no level (M1).
- **A moved or cheaper test finds what it found.** Each test M7 makes cheaper, and each test that leaves the milestone
  level, is run against a planted fault of its kind before and after, and the verdict must match: for the LSP oracles a
  changed answer in one document; for the GC ways' heavy programs a collector fault planted by hand; for the hs tests a
  rhc mutant. The guard (M11) does this for the milestone set as a whole, on its schedule.
- **Selection is replayed on history.** M3 replays E1's 60 commits with `--changed` and compares what it selects with
  what E1 recorded; a commit of the catalogue whose fault the selection would have missed is listed in the commit
  message.
- **Without the hosts.** M6 is checked as E5 checked today's tree: a worktree built from nothing in a private mount
  namespace with `~/.local/rune-hosts` hidden, then `make`, `make check` and `make check-campaign`.
- **Workflows run only with the owner's word.** M1 and M9 each end with a run of the changed workflow that the owner
  starts; until it passes, the milestone is not done. Workflow files are checked before that with `actionlint` where
  it is installed [inferred: not in the tree today].
- **The old commands keep working.** For the release after M4 and M8, `--tier check`, `make test-*` and `check-tools`
  stay as aliases, and a test of the runner calls each once.

## Relation to the other plans

- **`docs/plans/unit-testing.md`** built the runner and made `make check` one run of it (D21, `:1533-1542`), with tiers,
  profiles and `--affected` by `covers:` globs (D22, `:1544-1573`). D21 deferred its option C, the runner building
  what its tests need; this roadmap takes it up (D9). D22's globs are what this roadmap replaces with components (D2):
  its own E11 had found two commits in three selecting everything.
- **`docs/plans/unit-testing-part2.md`** retired the shell runners into the inventory (`tests/runner/migration.tsv`).
  Its rule that a change updates "the inventory, Make targets, capability declarations, affected-path coverage,
  tiers/profiles and testing.md in that commit" (`docs/plans/unit-testing-part2.md:93-97`) is this roadmap's rule too;
  and its comparison of Rune- and MLton-built runner bytecode after runner changes
  (`docs/plans/unit-testing-part2.md:99-101`) moves with the hosts into their own jobs (D6).
- **`docs/plans/bootstrap.md`** (a brief) proposes a checked-in bytecode seed and host bootstrapping as separate
  scripts. D6's stage-0 question is the same question; this roadmap decides only what self-hosting by default needs,
  and leaves the seed's format and release process to that plan if the owner prefers it there.
- **`docs/plans/compiler-determinism.md`** is the premise of result reuse (D3, *Constraints*).
- **`docs/plans/correctness/linting.md`** made the compiler mutants and the split this roadmap generalises: `make check`
  builds each mutant, the nightly runs them all (`:171-177`). Its mutants are one of D11's measures.
- **`docs/plans/quickcheck.md`** set laws at a fixed seed and 100 cases in `make check` with a deep mode outside (D9,
  `:1245`), and the laws on the other compilers outside `make check` (D10, `:1256`): a cheap variant in the default
  level and an expensive one elsewhere, which D10 here makes a rule.
- **`docs/plans/language/haskell98.md` and `haskell2010.md`:** rhc's suites are 61.3 % of nightly #66's test CPU (E1,
  *Appendix: the component map*) [counted], and haskell2010's implementation is running. Its tests move into rhc's
  component like any other; nothing here changes what they check.
- **The concurrent-runtime roadmap** (on its branch, `docs/plans/concurrent-runtime/concurrent-runtime.md`, *Testing a
  concurrent runtime*, "What runs when") places its tiers in `quick`, `check`, the profile `vm`, the nightly, by hand
  and a hardware gate. Those places map onto this roadmap's levels (D1) one to one; it should be restated against them
  when it is decided.
- **`docs/plans/lifting-limits.md` and `docs/plans/performance/big-adts.md`** are the latest examples of what a
  campaign runs per milestone and at its close (`docs/plans/lifting-limits.md:2420-2422`,
  `docs/plans/performance/big-adts.md:2340-2349,2717-2724`); the levels replace those lists.

## Risks

- **The milestone set misses a kind of fault the guard does not sample.** The mutants and the catalogue were chosen
  by people; a set tuned to them may miss the next kind (D11). The campaign level, which runs everything Rune's own
  suites hold, is run before every merge; a fault found there that the milestone set should have caught reopens D4.
- **`make check` means less than it did.** Every instruction says "`make check` before finishing"; after M4 that is
  fifteen minutes. A campaign that keeps the old habit at its close would merge after the milestone level only. M4
  changes AGENTS.md and the memory files in the same commit, and the old tier name runs more, never less (D9, D12).
- **The component map rots.** A new directory with no line in the map fails the runner's test at once (M3); a new
  dependency between libraries is read from the build files. A dependency that no build file states (a test that
  shells out to another component's binary) is missed: the levels, which do not select, catch what it misses.
- **Host faults are found a night late.** A change that a host build rejects is seen the next morning, or at the
  close. The owner chose this (D6); none of the catalogue's 13 regressions was host-only (E1.3) [counted].
- **Fan-out breaks in new ways.** A failed build job fails every test job; artefacts lose file modes, so `bin/`
  travels as a tar; queueing for runners on a busy day stretches the nightly (E7, *Not established*). M9 is checked
  by runs the owner starts.
- **Retries hide nondeterminism.** Only host suites retry, and a retried pass is reported as FLAKY, not PASS (D7).
- **The budget is measured with the machine to itself, and it is rarely so.** On this machine, shared with other
  campaigns at a load of 20-40, fifteen minutes alone is an hour or more. The levels are defined in CPU (the history's
  costs), and a run reports its CPU beside its wall time, so a level that grows shows even on a busy machine (M2).
- **A newer stage 0 does not build master.** Moving the pin past v0.1 (D6) is tested by building master from nothing
  with it; until a release does, the pin stays.
- **Running campaigns conflict.** haskell2010 edits `tests/runner/main.sml` and the `Makefile`, which M3, M4, M6 and M8
  change. The milestones are small commits, merged into master in turn; a campaign that is running changes over at
  its next merge of master (D12).

## Measuring

- **CPU seconds decide; wall time is an indication.** On this machine wall time is load: the same check tier took 56
  minutes at `-j 15` and 2 h 49 at `-j 8` (*Where we are*). CPU (user plus system, per test, in `events.jsonl`) and
  counts are compared; a wall time names its `-j` and its load.
- **The baselines** [counted]: the check tier, 33,072 tests and 48,741 CPU-s here (11-30), 10,177 to 11,061 CPU-s on a
  CI runner (#190-#192) (E1); nightly #66, 18,236.6 s of wall in its tier at `-j 2` (E7); the 15 slowest tests, the
  critical path (890 s).
- **The bars.**
  - The milestone level: at most 15 minutes of wall time with this machine to itself, at most 11,500 CPU-s predicted
    by the history (D4), and the guard's figures held (D11).
  - The nightly: under 4 h after M1 at `-j 2` (E7: 3.55 h) [estimate]; no job over 2 h after M9.
  - The pull-request check: under 1 h after M9 (E7: 0.66-0.92 h) [estimate].
  - The developer's loop: `--changed` selects everything for no branch commit of E1's sample (M3).
- **How it is measured after the roadmap.** `bin/rune-test stats` gives the tables E1 made by script (M2); the
  guard's job gives the kills, faults and coverage (M11); E7's `sched.py` predicts a workflow's wall before it is run.
- **Where the experiments' tools are.** E1's scripts and tables, E2's candidate sets and replay scripts, E3's gcov
  build and `pccov` patch, E4's prototype, E5's mount-namespace scripts and E7's simulation are kept with the drafts
  (*The experiments*); M2, M3, M4 and M11 bring what they need into the tree.

## At the close

Every milestone was built on `testing-time` from 2026-12-12 to 2026-12-13 and merged there from its own branch. The
branch is pushed and waits for the owner's merge into master. Agents A, B, C and F built the milestones; the
lead reviewed and merged each branch, ran the local checks and started the runs on GitHub.

### What was built against what was planned

Lines are those added, without data (`*.tsv`, `*.json`), generated pages (`docs/lib/`) and this roadmap
[counted]. Against master: 190 such files, 11,829 lines added and 2,831 removed.

| Milestone | Planned | Built | What differs |
|---|---|---|---|
| M0b. Master's check made green | none | 786 | master's check after PR #101 first |
| M1. The nightly under six hours | 150 | 483 | its one job took 5 h 28 on CI; M9's fan-out replaced it |
| M2. Measurement in the runner | 350 | 851 | |
| M3. Components and suites | 600 | 895 | |
| M4. The levels | 450 | 1,053 | built before M8; the 15-minute run (below) |
| M5. The hosts' outputs cached | 250 | 748 | outputs only, keyed by what a trace found the tests read |
| M6. The hosts out of the default | 500 | 1,035 | stage 0 run from its versioned directory; `BOOTHOST=previous` opt-in |
| M7. Slow tests | 700 | 991 | |
| M8. Make to the runner | 800 | 1,243 | |
| M9. CI | 400 | 2,663 | a job per host, `cross` beside them, the hosts' archives cached, the runner's make |
| M10. Docs, instructions and memory | 600 of prose | 351 | most docs changed with their milestone; the memory waits for the merge |
| M11. The coverage guard | 400 | 1,744 | D11's split |

**The bars of *Measuring*.**
- **The milestone level** holds 12,636 tests, against the check tier's 33,072. Its CPU of record is 11,382.5 s,
  within the budget of 11,500 [counted].
  - Measured here it took 11,148 to 12,955 CPU-s at `-j 10` and `-j 12` under load [timed].
  - At this campaign's cap of 12 CPUs it took 21.9 min of wall, with 3.4 min of that spent making its
    prerequisites (load about 12.7, another session's builds beside it) [timed].
  - With 16 CPUs its CPU bounds the wall at 13.1 min, and its longest test takes 4.9 min. So 13 to 16 min on an
    idle machine [estimate]. The owner accepted that timing and runs the 15-minute run on the whole machine.
  - The guard's figures held: the milestone set kills 61 of 61 mutants and catches 37 of 44 faults, as many as the
    campaign's tests of the tag `check`. It reaches 12,858 of the campaign's 12,859 runtime lines, 11,831 of
    11,885 branch arcs and all 25,257 of the compiler's positions; none of the 110 figures fell below the baseline
    (run 49166936118).
- **The nightly** takes 1 h 20 to 2 h 06 with a job per host, from 5 h 28 in one job and the 6-hour kills before.
  No job took over 2 h: `measure` came closest, at 1 h 07 to 1 h 59 as fast or slow runners fell
  to it. With M5 the hosts' jobs take 4 to 13 min on a night when nothing about them changed.
- **The pull-request check** passed in 47 min alone, and in 56 min to 1 h 13 when its shards waited for runners
  beside a nightly. The bar was under 1 h.
- **The developer's loop:** `--changed` selects everything for no branch commit of E1's sample (M3).

### For the owner

- **Merge `testing-time` into master** by pull request. Then rewrite the agents' memory (`rune-verification.md`,
  `rune-branch-rules.md` and the others in *Appendix: what each document must say*); the drafts are ready.
- **The cloud session hook** should restore the SML hosts and install their packages only when asked (M10).
- **Two rulings by the lead:**
  - D11's guard split: the nightly guard holds the milestone to the campaign's tests of the tag `check`, and the
    weekly `coverage-nightly` is reported, not judged;
  - `cross` runs beside the hosts' jobs, not after them.
- **Coverage that no CI runs:**
  - the Windows tests (defect 48: PR #101's fault waited for a run on this machine);
  - the `hs` corpus;
  - the FFI's portability tests.
- **SML/NJ's server** (defect 52), one machine under two names, did not answer GitHub's runners on two nights. The
  archives' cache covers every night but one that changes an SML/NJ pin; on that night the SML/NJ jobs may fail.
  The owner chose no second source.
- **Not planned and left open:** defects 20, 22, 32, 33, 35, 36, 38, 39, 45's status and 49, and the outside tools
  of other libraries' `diff_oracles`.

## References

### Rune's plans and docs

- `docs/testing.md`: the runner, tiers, profiles, `--affected`, flaky tests, quarantine.
- `docs/plans/unit-testing.md` (D21: the runner as the test system; D22: tiers, profiles and `--affected`; E11) and
  `docs/plans/unit-testing-part2.md` (discovery and scheduling in SML; the migration ledger; rule 5, docs with code).
- `docs/plans/bootstrap.md`: the brief for a seed in the tree and host bootstrapping apart.
- `docs/plans/compiler-determinism.md`: the seven builds' bytecode, and what is still not deterministic.
- `docs/plans/correctness/linting.md`: the compiler mutants (`:171-177`).
- `docs/plans/lifting-limits.md`, `docs/plans/performance/big-adts.md`: this roadmap's form.

### Other systems (under `/home/ruud/reference`; the survey's file:line are in *What others do*)

- GHC's testsuite and `validate` (speeds and ways); LLVM's lit, `check-*` targets and timing files; Rust's bors and
  compiletest's stamps; OCaml's CI; Bazel's and Buck2's test caching; MLton's, Poly/ML's, SML/NJ's and MLKit's CI.
- Machalica et al., *Predictive Test Selection* (Meta, ICSE-SEIP 2019); Memon et al., *Taming Google-Scale Continuous
  Testing* (ICSE-SEIP 2017). Titles and URLs in the drafts' `results/S/refs.md`.

### GitHub

- "Actions limits", https://docs.github.com/en/actions/reference/limits: 6 h a job, 20 concurrent jobs on the free
  plan, 256 jobs a matrix.
- "GitHub Actions billing", https://docs.github.com/en/billing/concepts/product-billing/github-actions: standard
  runners are free for public repositories.
- actions/upload-artifact, https://github.com/actions/upload-artifact, *Permission Loss*.

## Appendix: defects

Defects 1-26 were found on master `778e32b691` while writing this roadmap, 27 and later while implementing it. Most are costs rather than wrong results: tests that pass
by timing out, work that runs when it need not, selections that select everything. The reproducers are under the
drafts' `results/`. "Fixed in" names the milestone that fixes it; "not planned" means the roadmap leaves it.

| | Defect | Where | Found by | Fixed in |
|---|---|---|---|---|
| 1 | The runner takes `-j` from the load at start-up: every nightly ran at `-j 2` on 4 processors, check.yml at 2 or 3 from run to run, so runs do not compare | `lib/test/runner/cli.sml:24-37` | E1, E7 | M1 |
| 2 | No timing history in CI: every test costs 1.0 to the scheduler, so the slowest start wherever the inventory puts them | `lib/test/runner/run.sml:195`; the workflows | E7 | M1 |
| 3 | The nightly tier takes about 5 h at `-j 2`; set-up and a slow runner pass the 360 minutes: #53, #59, #61 and #62 were killed, #54 after passing every test, while it uploaded | `.github/workflows/nightly.yml:61` | E1, E7 | M1, M9 |
| 4 | A changed path that no test covers selects every test (33,325): `.gitignore`, `.claude/hooks/*`, a suite's definition; 24 of 60 sampled commits | `lib/test/runner/cli.sml:82-83` | E1 | M3 |
| 5 | Without `bin/runevm-native`, `list`, `explain` and `--affected` leave out 1,060 native-way tests: what is selected depends on what is built | `tests/runner/lang.sml:129-131` | E1 | M3 |
| 6 | An exclusive test at the head of the ready list holds every other test back until the running ones end | `lib/test/runner/scheduler.sml:104-106` | E1, E7 | M2 |
| 7 | A test that asks for more memory than the machine has waits for an empty machine: `make/test-lsp-oracle-corpora` asks 16,000 MB on a 16 GB runner | `tests/runner/main.sml:99`, `lib/test/runner/scheduler.sml:108` | E7 | M8 |
| 8 | MLKit's tests share the pool `matrix`, so its 525 tests run one at a time, at least ~54 minutes | `tests/runner/libhosts.sml:208-210`, `tests/runner/hostlaws.sml:507` | E7 | M9 |
| 9 | The nightly's artefacts expire after 14 days, so no history reaches further back; check.yml uploads no events at all | `.github/workflows/nightly.yml:125` | E1, E7 | M9 |
| 10 | `hs/desugar/orders/...upper_unicode` passes after two 600 s timeouts, in all 15 nightlies; fixed in `hs/interp-vm` by `0e1a8d5364`, not here | `tests/runner/hsdesugar.sml:128-138` | E6 | M1 |
| 11 | `hs/snapshot/lang/4-of-8` takes 1,271 s against 70-98 s for its siblings: its run stage times out in both forms and two timeouts compare equal | `tests/runner/hssnapshot.sml:72-100` | E6 | M1 |
| 12 | Four Poly/ML tests whose deviation says they hang wait for their timeout and pass: 787.5 s of wall a night for 3.1 s of CPU (`lib-hosts/polyml/zmtp.zmtp`, two `matrix/*-polyml/collect/posix_process`, `matrix/xc1-polyml/collect/unix`) | `tests/lib/deviations.txt:47`, `tests/basis/deviations.txt:446-447,496-497`, `tests/runner/libhosts.sml:154` | E6 | M1 |
| 13 | `errors/smlnj-legacy/err.ty_astra-inference-limit` timed out in the check of 2026-12-01 (600.4 s): its budget is a hundred times one that gives the same error | `tests/errors/err.ty_astra-inference-limit.cargs:1` | E6 | M7 |
| 14 | `hs/roundtrip/rhc/@generated` is tagged `quick` and costs 123-179 CPU-s; the quick tier is 1,141 CPU-s and cannot end in a minute while it holds the test | `tests/runner/hsroundtrip.sml:402`, `docs/testing.md:158` | E6 | M7 |
| 15 | A test whose VM or tool is missing fails (exit 127 or 126, or a crash) instead of being skipped or refused: the GC ways' VMs, `rune-protocol-check`, `rune-budget`, `rune-heap-check`, `rune-native-check`, `bin/rune-repl`, `bin/runevm-census`; in a tree built by `make`, 492 tests of E4's sample | `tests/runner/lang.sml:382-384`, `Makefile:2363-2367`, `tests/runner/replprotocolchecks.sml:20`, `tests/runner/heapchecks.sml:40` | E4 | M8 |
| 16 | `runner/matrix-cache-faults` (tagged `quick` and `check`) requires MLton only to compile a one-line program | `tests/runner/matrix.sml:204-208`, `tests/runner/matrixcachefaults.sml:39` | E5 | M6 |
| 17 | `check-isa`, `isa`, `test-native*` and `test-install` need MLton's builds of runeisa and runeopt where Rune's give the same output | `Makefile:650-656`, `Makefile:2000-2022`, `Makefile:1707` | E5 | M6 |
| 18 | `make doctor` fails on a machine without the hosts, though only the host suites need them | `scripts/doctor.sh:46-50` | E5 | M6 |
| 19 | Stage 0 is pinned to the v0.1 release, though v0.2 and v0.3 exist | `scripts/fetch-hosts.sh:72` | E5 | M6 |
| 20 | `Posix.Error.perm/setuid-root` expects EPERM from `setuid 0`; in a user namespace without uid 0 Linux gives EINVAL | `tests/basis/posix_error.sml:181-183` | E5 | not planned (a test's own fix) |
| 21 | Every binary embeds the commit, and `runtime/version.h` is in `VM_HDRS`, though only `main.c` and `prims.c` include it: every new commit rebuilds the whole runtime | `scripts/gen-version.sh:36-48`, `Makefile:181`, `Makefile:1010` | E4 | M8 |
| 22 | Stack bytecode embeds the tree's absolute path, through `bin/rune-stack`; `tests/out` is shared by every run in a tree | `Makefile:98-104`, `tests/runner/lang.sml:21-26` | E4 | not planned (D3 A) |
| 23 | A gcov build of the VM loses its counters on `Posix.Process.exit`, which calls `_exit` | `runtime/sys/sys_posix.c:839` | E3 | M11 |
| 24 | `pcs.bin` is documented as one u64 per byte of code, but its length is the VM's `code_len`, 59 bytes more than the code section | `docs/census.md:182` | E3 | M11 |
| 25 | `rune-test explain` prints neither a test's capabilities nor its timeout (`explain-requires.patch`) | `lib/test/runner/cli.sml` | E1 | M2 |
| 26 | Stale: the aarch64 job's comment, AGENTS.md and cloud/SETUP.md say MLton builds `bin/rune-build` (the release does); docs name the retired `run-matrix.sh` and `tests/run-tests.sh`; the Makefile's header counts host builds | `.github/workflows/aarch64.yml:4-5`, `AGENTS.md:370-373`, `cloud/SETUP.md:58-59`, `docs/testing.md:363`, `docs/building.md:436`, `Makefile:22-23` | reading; CI's log confirms that the release builds `bin/rune-build` on aarch64 (run 48983545691) | M10 (`d105f5a84a`; the aarch64 comment and cloud/SETUP.md with M6) |
| 27 | `bin/rune-test` with no arguments, or with an option it does not know, ran all 66,000 tests uncapped | `lib/test/runner/cli.sml` | implementing (M7) | M0b (`2c7614c321`) |
| 28 | The runner's prune stopped the run at a read-only tree left by an earlier run | `lib/test/runner/run.sml` | implementing (M0b) | M0b (`5ef05a67cd`) |
| 29 | The Basis annotations' generator knew no `HOST-HANG` deviation, so M1's new category failed `documentation/annotations` | `tools/generate/annotations.sml` | implementing (M1) | M1 (`4a8bbc626c`) |
| 30 | `bin/rune-test levels --write` with no run reads the last run that ended, however small, and drops the lines it lacks: 1,586 of them for a run of 6 tests | `lib/test/runner/levels.sml` | implementing (M0b) | M4 follow-up |
| 31 | `Posix.ProcEnv.environ` truncates the environment at 8 KiB: a large `MAKEFLAGS` made `bin/rune-build` lose `PATH` | `runtime/sys/sys_posix.c:863`, `runtime/sys/sys_win.c:2638` | implementing (M8) | the runtime (`c699f5bcb4`), after it failed `make check` (M6) |
| 32 | The Makefile has no `.DELETE_ON_ERROR`: `bin/runevm` stays made after its `record-vm-build` step fails | `Makefile` | implementing (M8) | not planned |
| 33 | `$(GMP_DIR)/config.mk` depends on `bin/rune-build`, so every rebuild of `rune-build` makes every VM stale | `Makefile:253`, `tools/builder/gmp-config.sml:68` | implementing (M8) | not planned (no small fix) |
| 34 | `lib/opentype/diff_oracles` depends on the fonts installed on the machine | `tests/lib/opentype/diff_oracles.sml` | implementing (M0b) | M6 |
| 35 | `pl/ext`'s compiles and runs time out at 30 s on a loaded machine | `tests/pl/ext/ext_chr.sml:64`, `tests/pl/ext/ext_quintus_swi7.sml:79` | implementing (M0b) | not planned |
| 36 | `scenarios/install/rbc` leaves a read-only cache that `git worktree remove` cannot delete | `tests/runner/scenariojobs.sml` | implementing (M8) | not planned |
| 37 | A link tree's `bin/rune-stack` runs the original tree's compiler, whose absolute path it holds: E2's mutant trees compiled the stack ways with the good compiler, so E2's kills are lower bounds | `Makefile:104` | implementing (M11) | M11 (the guard writes its own) |
| 38 | `make/check-docs-generated` costs 200-252 CPU-s in the check tier, over its 60 s limit; it is the only test of faults T02 and G02 | `Makefile:1807` | implementing (M11) | not planned |
| 39 | `make -n` still remakes the included `$(GMP_DIR)/config.mk`, so a dry run rebuilds `bin/rune-build` and runs `scripts/boot-host.sh` | `Makefile:253-260` | implementing (M6) | not planned (make's rule; see 40) |
| 40 | Every tree's `bin/rune-build` and `bin/rune-stage0` run the shared link `~/.local/rune-hosts/rune`, which fetching a new pin repoints: a tree on another release's bytecode then fails ("bytecode of another instruction set"). It happened once while implementing M6 and was undone with the owner's word | `Makefile:235`, `Makefile:2276`, `scripts/boot-host.sh` | implementing (M6) | M6 |
| 41 | A program that `bin/rune-build --build` compiles keeps its old time when its bytes do not change, so make, and the runner's `--no-build`, see it stale after every build | `Makefile` (the 19 `--build` rules) | implementing (M8) | M8 (`touch $@`, `eac7a6417f`) |
| 42 | `make bin/rune-test` rewrote the wrappers `bin/rune-generate`, `bin/rune-inventory` and `bin/rune-matrix` every time (their `.rbc` was `FORCE`d), so `bin/rune-doc-check` and `bin/rune-matrix` were always stale | `Makefile` | implementing (M11) | M8 (`2ad574d967`) |
| 43 | The compiler's memo of a source keeps its device, inode and ctime: in a tree unpacked from an artefact no memo holds, and every compile hashes every library source again (7 times the instructions) | `lib/compiler/driver/unitstore.sml:490` | implementing (M9) | M9 (`make basis-cache-stats` in CI) |
| 44 | `make/test-lsp-scale` and `make/test-lsp-scale-oracle` empty and remake one store, and could run at once | `tests/runner/main.sml:181-188` | implementing (M9) | M9 (pool `lsp-scale`) |
| 45 | A failed exec of a child, a missing program included, exits 126, so a missing VM looks like a refused one | `runtime/sys/sys_posix.c:668`, `tests/runner/ffimodeljobs.sml` | implementing (M9) | M9 (the test's needs); the status not planned |
| 46 | The version took `git rev-parse --short`, whose length grows with the clone's depth: two clones of one commit disagreed, and the deeper rebuilt everything | `scripts/gen-version.sh:43` | implementing (M9) | M9 (`--short=10`) |
| 47 | A matrix test's retry (the `flaky` tag of every host test) repeats the comparison, not the run that produced the output, so a host's flaky run fails anyway | `tests/runner/matrix.sml:186-188` | implementing (M9) | M9 (`ab2df7672e`: collected again) |
| 48 | No workflow runs the Windows tests: PR #101's fault in `windows/*/*/basis.shm_mmap` waited for a campaign run on this machine | `.github/workflows/` | implementing (M6) | not planned (the owner's) |
| 49 | `bin/rune-measure sim-report3` reads `test2.log`, which only the retired `test2.sh` wrote, and without it reports "0 checks, 0 failures" | `tools/measure/sim-report3.sml:30` | implementing (M10) | not planned |
| 50 | SML/NJ 110.99.9's four builds wait on each other across both widths, so a job with one width cannot build its own | `Makefile:838`, `Makefile:1114` | implementing (M9) | M9 (`6a5a91380e`) |
| 51 | On Java before 19 Batik's bounds of a curve take in its control points, so the svg oracle fails on the runners' default Temurin 17 | `tests/runner/main.sml:311`, `.github/workflows/nightly.yml` | implementing (M9) | M9 (`0987c8b306`) |
| 52 | CI fetched SML/NJ from its one server on every cold cache: twice it did not answer the runners | `scripts/fetch-hosts.sh` | implementing (M9) | M9 (`0b876c6e38`, `369fcb4b83`: the archives cached by their pins) |
| 53 | `actions/cache` saves only when the job passes, so a host that a failing job installed is installed again the next night | `.github/workflows/nightly.yml` | implementing (M9) | M9 (`3457251a2a`) |
| 54 | The runner read what make made from make's output, where under `-j` another recipe's half line could hide a mark; and it reported a failed make by the log's last lines, not its error | `lib/test/runner/run.sml` | implementing (M9) | M9 (`95657aabe4`) |

## Appendix: prototypes

Every prototype is a patch against `778e32b691`, under the drafts' `results/`. None was committed, and none lands as it
stands: each milestone that starts from one rewrites it to the tree's standards and tests. Sizes are lines added and
removed, and files [counted].

| Patch | What it is | Size | Starts |
|---|---|---|---|
| `results/E1/explain-requires.patch` | `rune-test explain` printing a test's capabilities and timeout | +3 -1, 1 file | M2 |
| `results/E3/cov-exit.patch` | a gcov VM that keeps its counters on `Posix.Process.exit`, and the `pccov` VM that marks the compiler's positions | +30 -1, 4 files | M11 (a measuring tool) |
| `results/E4/reuse-prototype.patch` | content-keyed reuse in the runner: keys over a test's declared inputs, `--reuse`, `--reuse-check` | +242 -13, 8 files | M5 (its keys, for the hosts' outputs only) |
| `results/E5/list-needs.patch` | `rune-test list` printing what each test needs | +2 -0, 1 file | M6, M8 |
| `results/E5/matrix-cache-faults-rune.patch` | `runner/matrix-cache-faults` compiling with `bin/rune` where MLton is absent | +7 -4, 2 files | M6 |
| `results/E6/hs-timeouts.patch` | a timed-out run is a failure in `hs/desugar/orders` and `hs/snapshot` | +18 -3, 2 files | M1 |
| `results/E6/hs-simplify-judge.patch` | `hs/simplify`'s lazy ports and corpus judged from the `--count` runs, without the census and perf runs | +8 -2, 1 file | M1 |
| `results/E6/thunks-spin.patch` | the six thunk kernels with a tenth of the spin and an explicit collection | +18 -6, 6 files | M7 |
| `results/E6/lang-heavy.patch` | tests/lang's heavy programs in the GC and escape ways at night only (a list, `tests/lang/gc-nightly.txt`) | +33 -1, 2 files | M7 |
| `results/E6/astra-budget.patch` | the astra error test's type-work budget from 10,000,000 to 100,000 | +3 -2, 2 files | M7 |

Besides the patches: E2's mutant runner and replay scripts (`results/E2/`), E3's gcov build scripts (`results/E3/`),
E5's mount-namespace scripts (`results/E5/nohost.sh`), E6's LSP `--record` and `--against` runs (`results/E6/lsp/`,
Makefile commands, no patch) and E7's scheduler simulation (`results/E7/scripts/sched.py`).

## Appendix: tests of 30 s or more

E6's 383 tests, grouped by suite and tier, with how many got each verdict: **a** made cheaper or a defect fixed,
**b** split (a cheap part in the milestone level, the rest at campaign or nightly), **c** moved to the per-host jobs,
**d** a measure mode, **e** kept as it is. CPU-s is the base E6 judged from: the check of 2026-11-30 for the check
tier, the median of nightlies #52-#66 for the nightly [counted]. Each test's line, with what it checks, why it is slow
and what to do, is in `results/E6/slow-verdicts.tsv`; the families and their savings are in E6.

| Group | Tier | Tests | CPU-s | a | b | c | d | e |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `hs/simplify` | nightly | 63 | 8,613 | 63 |  |  |  |  |
| `lang/* (the GC, escape and verify ways)` | check | 61 | 3,929 |  | 61 |  |  |  |
| `make` | check | 7 | 3,406 |  | 5 |  |  | 2 |
| `cross` | check | 28 | 2,764 |  |  | 28 |  |  |
| `hs/snapshot` | nightly | 14 | 2,064 | 1 |  |  |  | 13 |
| `lib-hosts/* (the hosts)` | nightly | 20 | 1,681 | 1 |  | 19 |  |  |
| `hs/desugar` | nightly | 1 | 1,201 | 1 |  |  |  |  |
| `levels` | check | 32 | 1,032 |  | 32 |  |  |  |
| `matrix/* (the hosts)` | nightly | 16 | 904 | 3 |  | 13 |  |  |
| `incremental` | check | 9 | 886 |  | 2 |  |  | 7 |
| `hs/iface` | nightly | 12 | 844 |  |  |  |  | 12 |
| `portability` | nightly | 1 | 843 |  |  |  |  | 1 |
| `low-level` | check | 6 | 799 |  | 6 |  |  |  |
| `errors/* (the host ways)` | check | 4 | 728 | 4 |  |  |  |  |
| `port-jit` | nightly | 7 | 701 |  |  |  |  | 7 |
| `thunks` | check | 7 | 678 | 6 |  |  |  | 1 |
| `cache-random` | nightly | 2 | 636 |  |  |  |  | 2 |
| `jit` | check | 8 | 512 |  | 5 |  |  | 3 |
| `native/basis-stress` | nightly | 2 | 304 |  |  |  |  | 2 |
| `make` | nightly | 2 | 273 |  |  |  | 1 | 1 |
| `hs/generated` | nightly | 2 | 264 |  |  |  |  | 2 |
| `hs/hslint` | check | 4 | 206 |  |  |  |  | 4 |
| `register` | check | 1 | 188 | 1 |  |  |  |  |
| `hs/hslint` | nightly | 4 | 186 |  |  |  |  | 4 |
| `hs/units` | check | 6 | 176 |  |  |  |  | 6 |
| `functors` | check | 1 | 176 |  | 1 |  |  |  |
| `bootstrap` | check | 3 | 168 | 3 |  |  |  |  |
| `hs-lazy-ports` | nightly | 3 | 165 |  |  |  |  | 3 |
| `hs/snapshot` | check | 2 | 163 |  |  |  |  | 2 |
| `repl` | check | 2 | 163 |  |  |  |  | 2 |
| `native/code` | check | 2 | 149 |  |  |  |  | 2 |
| `reproducible` | check | 6 | 149 | 6 |  |  |  |  |
| `heap/replay` | check | 2 | 148 |  |  |  |  | 2 |
| `units-stack` | check | 2 | 134 |  | 2 |  |  |  |
| `hs/roundtrip` | check | 1 | 123 |  | 1 |  |  |  |
| `layers` | check | 1 | 117 |  | 1 |  |  |  |
| `hs/jit` | nightly | 1 | 104 |  |  |  |  | 1 |
| `scenarios/dist` | check | 1 | 101 |  |  |  |  | 1 |
| `heap/layouts` | check | 1 | 99 |  |  |  |  | 1 |
| `laws` | check | 2 | 96 |  |  |  |  | 2 |
| `hs/simplify` | check | 3 | 96 |  |  |  |  | 3 |
| `hs/selectors` | check | 3 | 89 |  |  |  |  | 3 |
| `budgets/register` | check | 2 | 86 |  |  |  |  | 2 |
| `scenarios/install` | check | 3 | 85 |  |  | 2 |  | 1 |
| `ffi` | check | 1 | 78 |  |  |  |  | 1 |
| `ffi/model` | nightly | 2 | 75 |  |  | 2 |  |  |
| `equality` | check | 1 | 73 |  |  |  |  | 1 |
| `native/prepare` | nightly | 1 | 69 |  |  |  |  | 1 |
| `lib/language` | check | 1 | 68 |  |  |  |  | 1 |
| `ffi/generator` | nightly | 2 | 67 |  |  | 2 |  |  |
| `hs/core` | check | 2 | 65 |  |  |  |  | 2 |
| `hs-corpus-run/nofib` | check | 1 | 54 |  |  |  |  | 1 |
| `budgets/stack` | check | 1 | 51 |  |  |  |  | 1 |
| `units` | check | 1 | 44 |  | 1 |  |  |  |
| `lib/compiler` | check | 1 | 33 |  |  |  |  | 1 |
| `ffi/shims` | nightly | 1 | 31 |  |  | 1 |  |  |
| `ffi/generator` | check | 1 | 30 |  |  |  |  | 1 |
| `documentation` | check | 1 | 30 |  |  |  |  | 1 |
| `compiler-mutants` | check | 2 | 29 |  |  |  |  | 2 |
| `cross/examples` | check | 1 | 28 |  |  | 1 |  |  |
| `hs/generated` | check | 1 | 28 |  |  |  |  | 1 |
| `hs/syntax` | check | 1 | 27 |  |  |  |  | 1 |
| `basis/rune-opt` | check | 1 | 23 |  |  |  |  | 1 |
| all | | 383 | 37,131 | 89 | 117 | 68 | 1 | 108 |

## Appendix: the component map

E1's provisional map (`results/E1/components.tsv`, made by `results/E1/scripts/components.py`): each of 285 groups of
tests (a suite, or a suite and its next segment) given the component it mainly tests. M3 replaces it with a map of
paths kept in the tree (D2); the grain is about this. CPU-s of the check tier on 2026-11-30 and of nightly #66's tier
[counted]. `hosts:cross` is the seven-build comparison; `host:NAME` a host's compiles and runs of tests/lang,
tests/errors, the Basis and the libraries.

| Component | Check tests | Check CPU-s | Share | Nightly tests | Nightly CPU-s | Share |
|---|---:|---:|---:|---:|---:|---:|
| `rhc` | 5,173 | 6,517 | 13.4 % | 10,224 | 20,716 | 61.3 % |
| `compiler` | 4,344 | 18,549 | 38.1 % | 1,246 | 796 | 2.4 % |
| `hosts:cross` | 665 | 6,627 | 13.6 % | 0 | 0 | 0.0 % |
| `runtime/gc` | 7,026 | 4,880 | 10.0 % | 0 | 0 | 0.0 % |
| `lsp` | 11 | 3,385 | 6.9 % | 3 | 273 | 0.8 % |
| `host:mlkit` | 1,023 | 266 | 0.5 % | 1,008 | 3,201 | 9.5 % |
| `host:mlton` | 1,023 | 163 | 0.3 % | 1,007 | 2,359 | 7.0 % |
| `runtime/jit` | 1,629 | 1,136 | 2.3 % | 3,234 | 1,124 | 3.3 % |
| `host:smlnj-dev` | 1,023 | 520 | 1.1 % | 1,007 | 1,720 | 5.1 % |
| `basis` | 1,746 | 2,081 | 4.3 % | 483 | 123 | 0.4 % |
| `runtime/register` | 2,432 | 1,378 | 2.8 % | 2,807 | 156 | 0.5 % |
| `host:smlnj-legacy` | 1,023 | 580 | 1.2 % | 1,007 | 591 | 1.7 % |
| `opt-native` | 2,679 | 668 | 1.4 % | 806 | 475 | 1.4 % |
| `host:smlnj32` | 1,023 | 398 | 0.8 % | 1,007 | 715 | 2.1 % |
| `runtime` | 9 | 52 | 0.1 % | 18 | 860 | 2.5 % |
| `host:polyml` | 1,023 | 173 | 0.4 % | 1,007 | 315 | 0.9 % |
| `ffi` | 35 | 212 | 0.4 % | 36 | 234 | 0.7 % |
| `repl-dap-kernel` | 19 | 229 | 0.5 % | 0 | 0 | 0.0 % |
| `dist` | 15 | 215 | 0.4 % | 4 | 7 | 0.0 % |
| `runtime/stack` | 814 | 86 | 0.2 % | 2,005 | 133 | 0.4 % |
| `build-tool` | 164 | 174 | 0.4 % | 0 | 0 | 0.0 % |
| `doc` | 36 | 104 | 0.2 % | 0 | 0 | 0.0 % |
| `lib/terminal` | 34 | 74 | 0.2 % | 30 | 2 | 0.0 % |
| `lib/unicode` | 9 | 56 | 0.1 % | 0 | 0 | 0.0 % |
| `perf` | 24 | 49 | 0.1 % | 0 | 0 | 0.0 % |
| `lib/test` | 11 | 49 | 0.1 % | 0 | 0 | 0.0 % |
| `runner` | 27 | 42 | 0.1 % | 5 | 0 | 0.0 % |
| `lib/markdown` | 3 | 11 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/jupyter` | 4 | 11 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/json` | 4 | 10 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/digest` | 3 | 10 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/zmtp` | 4 | 9 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/jsonrpc` | 3 | 8 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/random` | 4 | 8 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/dap` | 3 | 6 | 0.0 % | 0 | 0 | 0.0 % |
| `lib/pretty` | 3 | 6 | 0.0 % | 0 | 0 | 0.0 % |
| `isa` | 1 | 1 | 0.0 % | 0 | 0 | 0.0 % |
| `hosts:lib` | 0 | 0 | 0.0 % | 1 | 0 | 0.0 % |
| `windows` | 0 | 0 | 0.0 % | 2,845 | 0 | 0.0 % |
| all | 33,072 | 48,743 | | 29,790 | 33,800 | |

The 2,845 `windows` tests of the nightly count no CPU: each was skipped in all fifteen nightlies, #52 to #66 (E1's
`tests-nightly.tsv`) [counted], for want of Windows on the runner [inferred]. Sums are of rounded rows. The libraries'
own suites (`lib/*`) are small; what makes a change to a library expensive is the compiler and the tools that link it,
which D2 derives from the build files.

## Appendix: what each document must say

The request's item 6: once the milestones land, every agent must follow the new procedure from what it reads. This is
the list M10 works through, and what each milestone changes in its own commit (D12). Roadmaps under `docs/plans/` are
history and are not rewritten; a running campaign's `common.md` is changed by its lead at its next merge of master.

**AGENTS.md** (the instructions every agent reads first)
- `:310-316`, the seven builds: the compiler builds with every host and with itself; the host builds and the
  seven-build comparison run each night per host and at each campaign's close, by `make check-hosts` (M6).
- `:317-347`, what to run: replaced by a table of what to run when: while editing,
  `bin/rune-test run --level milestone --changed` (or `quick`); after a roadmap milestone, `make check`; at a campaign's
  close before merging, `make check-campaign` and `make check-hosts`; what CI runs and when. The list of make targets
  that `make check` was (`:317-327`) goes; `RUNE=bin/rune-mlton` as the faster loop (`:345-347`) goes with the hosts
  (M4, M6).
- `:61-64`, `make matrix-quick` after a library change: the library's component selects its suites; the hosts' matrix
  is the host suites, at the close (M3, M6).
- `:185-188` and the other rules that name `make test-*` targets inside `make check`: the runner's filters, or the
  level that holds them (M8).
- `:370-373`, the aarch64 job: MLton is not what builds `bin/rune-build` there (*Appendix: defects*, 26).

**docs/testing.md** (the test system's manual)
- The levels, selection by component, the `measure` tag, the limits per level and the slow-test report (M2, M3, M4).
- The prerequisites: tests name their targets; `--no-build`; `check-tools` out of `make check` (M8), and run by CI's build jobs for the hosts' binaries until M6.
- The hosts' section (`:298-307`): a missing host is a skip outside the host suites (M6).
- Flaky tests: `flaky` for host suites only; quarantine with end dates; no HOST-FLAKY rows after the fact (M9).
- The stale `run-matrix.sh` (`:363`) (*Appendix: defects*, 26).

**docs/building.md, README.md, the Makefile's header**
- `make` needs no host; `make hosts` fetches Rune alone; `make hosts HOSTS=all` the rest (M6).
- `make check` is the milestone level; `make check-campaign`, `make check-hosts` (M4, M6).
- The Makefile's header (`Makefile:20-24`) counts hosts and builds that are no longer `make check`'s (M6).
- `docs/building.md:436` names `tests/run-tests.sh`, which is gone (*Appendix: defects*, 26).

**cloud/SETUP.md, cloud/ENVIRONMENT.md, the session hook**
- `make doctor` checks Rune's scope by default (`cloud/SETUP.md:11-13`); `make hosts` fetches Rune alone; the hook
  `.claude/hooks/session-start.sh` does the same (M6).
- `cloud/SETUP.md:56-59`: `bin/rune-build` is not compiled by MLton first (*Appendix: defects*, 26).

**The READMEs that name make targets** (`tests/basis/README.md`, `tests/lsp/README.md`, `runtime/register/README.md`,
`editors/vscode/README.md`, `tools/*/README.md`, `tests/basis/xc2/README.md`): each target named becomes its runner
filter or level (M8, M10).

**The workflows' comments** (`.github/workflows/*.yml`): what each job runs and why (M1, M9).

**The agents' memory** (`~/.claude/projects/-home-ruud-rune/memory/`; not in the tree; changed by the lead at each
milestone's merge)
- `rune-verification.md`: what to run when, as AGENTS.md's table; the host builds at the close.
- `rune-branch-rules.md`: what a merge into master needs (the campaign level and the hosts at the close).
- `MEMORY.md`'s index lines for the two above.
- `rune-environment.md`: the hosts are fetched on request, not by default.
- `rune-host-bugs.md`, `rune-tier2-decides.md`, `rune-generic-libraries.md`: where they name `make check`'s host
  parts or `matrix-quick`.

**Running campaigns' rules** (`~/.cache/claude-rune-drafts/*/impl/common.md`): unchanged until each campaign's next
merge of master, then by its lead (D12).
