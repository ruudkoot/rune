# The intermediate representations

What the compiler's intermediate representations are, what every one it
makes keeps, and how to look at them. The plan they come from, and the
ones still to come, is [plans/middle-end.md](plans/middle-end.md).

## The pipeline

| Stage | From | To | Lint |
|---|---|---|---|
| `elaborate` | the syntax | the elaborated syntax: its slots filled, its witnesses recorded (`lib/compiler/elab/elaborate.sml`, `witness.sml`) | `AstLint` (*AstLint* below) |
| `translate` | the elaborated syntax | `Lambda` (`lib/compiler/core/lambda.sml`) | `LambdaLint` |
| `mid` | `Lambda` | `Mid` (`lib/compiler/core/mid.sml`, by `ToMid`) | `MidLint` |
| `midcanon` | `Mid` | `Mid` numbered canonically (`lib/compiler/core/midcanon.sml`), as one made of its units' `Mid` is; a whole program only | its renaming (`MidCanon.checkRenaming`); `MidLint` of the units' `Mid` it concatenates (`midconcat`) |
| `expand` | `Mid` | `Mid`, functors' applications copied (`lib/compiler/core/expand.sml`; *Functors compiled once* below), from `-O1` | `MidLint` |
| `shake` | `Mid` | `Mid`, what nothing reaches gone (`lib/compiler/core/shake.sml`), from `-O0` on a whole program, and again after `simplify` and after `uncurry` from `-O1`, in a unit too, of what no unit after it can name | `MidLint` |
| `lift` | `Mid` | `Mid`, local functions called only in tail position of one body made join points, and those that never escape made functions of the top level (`lib/compiler/core/lift.sml`), from `-O1`, and again after `simplify` | `MidLint` |
| `mono` | `Mid` | `Mid`, polymorphic functions that test equality or are given functions copied at the closed types they are used at (`lib/compiler/core/mono.sml`), from `-O1` | `MidLint` |
| `workers` | `Mid` | `Mid`, tupled and curried functions split into workers and wrappers (`lib/compiler/core/workers.sml`), from `-O1` | `MidLint` |
| `simplify` | `Mid` | `Mid`, shrunk (`lib/compiler/core/simplify.sml`), from `-O1` | `MidLint` |
| `valfun` | `Mid` | `Mid`, a global bound to a function of the top level that function where it is used (`Mono.valfun`), from `-O2`, after `lift`'s second run | `MidLint` |
| `reworkers` | `Mid` | `Mid`, `workers` again on what `simplify` made, the tuples loops carry flattened too (`Workers.again`), from `-O2` on a whole program, after `valfun` | `MidLint` |
| `resimplify` | `Mid` | `Mid`, shrunk again (`simplify` once more), from `-O2` | `MidLint` |
| `refs` | `Mid` | `Mid`, a loop's local refs as values (`lib/compiler/core/refs.sml`), from `-O1` | `MidLint` |
| `uncurry` | `Mid` | `Mid`, curried functions given n-ary twins, and chains of calls through a closure made one call of their arguments (`Uncurry` in `lib/compiler/core/workers.sml`; D15 C), from `-O1` | `MidLint` |
| `lower` | `Mid` | `Low` (`lib/compiler/backend/low.sml`, by `Lower`) | `LowLint`, `LowShapes` |
| `gvn` | `Low` | `Low`, a value made again where another block made it already the other's (`lib/compiler/backend/gvn.sml`; *Low* below), from `-O1` | `LowLint`, `LowShapes` |
| `hoist` | `Low` | `Low`, what a loop reads each time round of a value it never changes read once before it (`lib/compiler/backend/hoist.sml`; *Low* below), on request alone (*Passes that no level runs*, below) | `LowLint`, `LowShapes` |
| `vmfuncs` | `Low` | `Low`, the functions that the register VM would else add to the program as it loads it (`lib/compiler/backend/vmfuncs.sml`; *The native back end* below), which go after the program's own, with `--native` | `LowLint` |
| `stack` | `Low` | instruction lists (`lib/compiler/backend/stack.sml`), with `--target=stack` | the loader's checks and `RbcCheck` (`StackCheck`) |
| `registers` | `Low` | instruction lists of the register bytecode (`lib/compiler/backend/regs.sml`), the default target | `RegVerify` |
| `native` | `Low` and the register bytecode's tables | an image of x86-64 or AArch64 code beside the `.rbc` (`lib/native/backend`), with `--native` | the allocation's check, from level 2 |
| `emit` | instruction lists | the `.rbc` (`lib/compiler/backend/emit.sml`) | |

`-O0` is the same stages with no optional pass but `trees` and `shake`,
which make the compile cheaper as well as the code faster (what nothing
reaches costs `Lower` and the target more than finding it costs `shake`,
and a decision tree costs `translate` less than the rules tried in turn
cost the passes after it: alone at `-O0` they cut the bootstrap's compile
by 1.3% and 0.7%, and `tests/perf`'s by 21.4% and 4.3%,
ir-and-optimization E4); every level must give
programs that print and exit as `-O0`'s do, traces included (`make
check-levels`; *The optimisation levels*, below). The first code generator, of `Lambda`, was `-O0` and the
reference the new back end was compared with until M10 (decision D10 of
the plan).

Each stage runs through `Pass.stage` (`lib/compiler/util/pass.sml`), which
prints what it is given or makes when asked, checks it with the lint of its
representation, and says what it cost. An optional pass, one that only
optimises, says from which level it runs (`Pass.enabled`): `trees`, which is
how `translate` compiles a match (see *Matches*), then `expand` (under
*Functors compiled once*), `shake`, `lift`, `mono`, `workers`, `simplify`,
`valfun`, `reworkers`, `resimplify` and `refs`, in that order, and `shake`
again after `simplify` and at the end, where `simplify` inlined (see *The
optimisations of Mid*); `inline` and `specialise` are what `simplify` does
besides shrinking, each of which may be left out, as are `equality`,
`fspec`, its specialisation for functions given a function that does not
call itself, `once`, its inlining of a function called once whatever its
size, `cse`, its sharing of what a step before made (*Effects*, below), and
`concat`, its joining of a chain of `^`; `results` is what `lower` does of
results in globals (see *Low*): each from `-O1`. These nine are the parts of
stages (`MidPipeline.parts`, `Pipeline.parts`), which have no stage of their
own. `gvn`, the value numbering on Low, from `-O1`, is a stage after
`lower`, which `--passes` names as a part of `lower`, and `hoist`, which no
level runs, another after it.

The passes on Mid are a list, which is data: a pass is a record `{name,
from, gate, run}` -- its name, the level it runs from, what else must hold
where it runs (`shake`'s first run needs a whole program), and the pass -- run in order
by `MidPipeline.lowOfMid`, each as a stage of Mid, linted at level 2 and
read back at level 3. `MidPipeline.standardPasses` are the passes any front
end may run, from `shake` on; Rune's list, `Pipeline.midPasses`, is
`expand` and those. A client edits a list with `removePass`,
`insertBefore`, `insertAfter` and `replacePass` before it compiles
(`tests/compiler/mid-client.sml`, which takes Mid's text to bytecode
through each kind of edit, and `pipeline-client.sml`, which edits Rune's).
`Simplify` and `Lower` are told what they do besides by their caller
(`MidPipeline.simplifyOptions`, `lowerOptions`), which reads the settings
of the optional optimisations for them (*The optional optimisations'
settings*, below). The list is a seam, not a
proof that a pass needs nothing else: the passes still read `Pass`'s
settings and `Target.intBits` (*What a front end gives Mid*, below), and a
list in another order is a compiler no test has seen.

## Options

| Option | What it does |
|---|---|
| `-O0` to `-O4` | the level (*The optimisation levels*, below); `-O1` when none is given |
| `--passes=P,...` | run these optional passes, whatever the level (none, given none); a name that is not an optional pass's, of the pass list or a stage's part (`Pipeline.optionalNames`), is refused |
| `--with-passes=P,...` | run these optional passes beside those the level runs, or those of `--passes`: one the level goes without, or one that no level runs (*Passes that no level runs*, below), all of which `all` names; a name `--passes` would refuse is refused |
| `--loopify=MODE` | where `simplify` puts a function that calls itself only in tail position, called once, at its call as a loop (rule A): `auto` (the default) where its guards say it pays, `on` wherever its shape allows, `off` nowhere; a setting of the optional optimisations, which every front end takes (*The optional optimisations' settings*, below) |
| `--inline-size=N`, `--specialise-size=N`, `--growth=P`, `--rounds=N`, `--flatten-join=on\|off`, `--copy-budget=P` | `simplify`'s limits and `mono`'s, which the level sets (*The optimisation levels*, below), each set by its flag whatever the level: settings of the optional optimisations (*The optional optimisations' settings*, below) |
| `--dump-before=P`, `--dump-after=P` | print what the pass `P` is given or makes (`all`: every pass); `--dump-lambda` and `--dump-code` are `--dump-after=translate` and `--dump-after=registers` (`stack` with `--target=stack`); a name that is no stage's is refused |
| `--lint`, `--lint=LEVEL` | check what the passes make, at the level given (*Levels*, below; a bare `--lint` is 2, every pass), and stop with `Error.Bug`, which names the check, at the first breach; `RUNE_LINT=LEVEL` does the same where no flag reaches (the REPL, the compiler library), and every test sets `RUNE_LINT=2` ([testing.md](testing.md), *Running the tests*). A check changes nothing of what the compiler makes, the same bytes at every level, units and their bases too (`make check-levels`), and moves none of its counters of names -- stamps, type names, functions, labels -- which `Pass.checkAt` holds every check to, since one that took fresh names hid a bug it should have caught |
| `--fuel=N` | make no more than `N` rewrites: a pass that rewrites asks `Pass.spend` before each |
| `--pass-stats` | the size of what every stage makes and its processor time, on standard error, as `pass NAME: N nodes, T s`; then each check, at every depth, as `check KEY: N runs, T s, I instructions` (the instructions where the runtime counts them, as Rune's own build does); then `total: T s processor time, S s in the stages (P%)` (below) |
| `--pass-stats=elab` | `--pass-stats`, and a line for each top-level declaration elaborated: where its processor time went, by context and operation, and what the elaborator counted (*The elaborator's counters* below) |
| `--pass-stats=expand` | `--pass-stats`, and after the expansion a line `expand: N applications expanded, M left calls (B past the budget), P copies not all definitions; at most S nodes copied for a top-level application` (*Functors compiled once* below) |
| `--pass-stats=count` | `--pass-stats`, and on each stage's line the instructions it ran and the bytes it allocated, `pass NAME: N nodes, T s, I instructions, B bytes` (`startup`'s: the process's until then), and on each check's the bytes after its instructions, where the runtime counts them, as Rune's own build does: what the scaling guard holds each stage to (*Tests* below) |
| `--pass-stats=loopify` | `--pass-stats`, and after `simplify` a line `loopify: A-tail N A-nontail N refs-left N static-left N small-left N top-left N sum-left N real-left N homes-left N`: the loops put where they are called, in tail position and not, and the loops each guard left functions (`inline`, *The optimisations of Mid*) |
| `--pass-stats=hash` | `--pass-stats`, and at the end what the compile hashed: a line `hash PHASE:SITE: B bytes, N hashes` for each part of a compile in units (`usages`, `find`, `export`, `load`, `cache`) and place that hashed, and `memo PHASE: H hits, M misses` for the memo of fingerprints (*What a compile in units hashes* below) |
| `--units` | run the pipeline on one unit, a file, at a time, and link them ([units.md](units.md)): the passes see a unit, with `Pass.whole` false, and `--pass-stats` names each unit before its passes |
| `--read-mid FILE` | read a Mid program in the text a dump prints, and make and check it as the pass `mid` would; with `-o`, make its code too, as a whole program's: the passes on Mid, `Lower` and the target, as from `Lambda` |
| `--mid-roundtrip` | check that Mid printed with its positions, read and printed again is the same, after `mid` (the check `mid-roundtrip`); what it reads is numbered by counters of its own, so that a unit's basis is what it is without it |
| `--functor-budget=N` | the Mid nodes `expand` may copy for a top-level application and those in its copies (1000000 by default; 0 copies none) |

### The optimisation levels

A level is a rule for the passes it adds and a budget against `-O1`'s
compile of the same input, its whole compile time and its code (the
owner's rules, ir-and-optimization D23 and R38). The passes of a level are
judged together, as a set, by what the set gains in tier 2's instructions
(`runevm --jit=all --jit-tier=2` under `perf stat -e instructions:u`,
which counts the collector's work, where the VM's count does not) on the
compiler compiling itself, MLton's benchmarks and `tests/perf`, so that
no one program's loss keeps a pass out; the programs that lose are named
below. `Pass.level`'s comment (`lib/compiler/util/pass.sml`) says the
same.

| Level | What it is | A pass is there if | Compile time, against `-O1` | Code, against `-O1` |
|---|---|---|---|---|
| `-O0` | the fastest compile | it makes the compile faster than `-O1`'s | less | -- |
| `-O1` | the baseline and the default, which Rune builds itself with | it is cheap for a high gain; never judged against `-O0` | 1 | 1 |
| `-O2` | more for the run | it adds to the gain of `-O2`'s set | at most 4 times | at most 2 times |
| `-O3` | more still | it adds to the gain of `-O3`'s set | at most 16 times | at most 4 times |
| `-O4` | past `-O3`'s budget, or experimental; today `-O3` | -- | -- | -- |

What each runs (`Pipeline.parts`, `MidPipeline.parts` and `standardPasses`,
and `MidOptions.atLevel` for `simplify`'s limits and `mono`'s); `--passes`
and the flags of *The optional optimisations' settings* say otherwise. A
build in units (`--units`) goes without those that ask what the whole
program does with a function of the top level (`MidPipeline.wholePasses`):
`results` from `-O1`, `reworkers` from `-O2`; `loopify` and `once` put in
place there, and `shake` takes, only what no unit after the unit can name,
and `shake` not at `-O0` ([units.md](units.md), *What a build in units goes
without*):

| Level | The optional passes and parts | `simplify`'s limits: `inlineSize`, `specialiseSize`, `growth`, `rounds`, `flattenJoin`; `mono`'s `copyBudget` |
|---|---|---|
| `-O0` | `trees`, `shake` (a whole program) | -- (no `simplify`, no `mono`) |
| `-O1` | those, `expand`, `lift` (twice), `mono`, `workers`, `simplify` with `inline`, `once`, `specialise`, `equality`, `fspec`, `cse` and `concat`, `refs`, `uncurry`, `shake` again (twice), `results` and `gvn` | 12, 64, 100%, 2, on; 150% |
| `-O2` | those, `valfun`, `reworkers` and `resimplify` | 16, 64, 100%, 3, on; 150% |
| `-O3`, `-O4` | those of `-O2` | those of `-O2`, for now (below) |

What they cost and gain, measured as the milestone landed
(ir-and-optimization M2; the compiler built at each level compiling
itself, whole; MLton's 37 benchmarks and `tests/perf`'s 15 programs, the
geometric mean of each program against the level below; counted):

| Level, against the level below | The compiler's compile of itself | Its code | It, compiling itself: tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: compile, tier 2 |
|---|---:|---:|---:|---|---|
| `-O0` against `-O1` | 0.66 | 0.78 | 1.57 | 0.97, 2.13, 2.23 | 0.99, 2.01 |
| `-O2` against `-O1` | 1.09 | 1.08 | 1.06 | 1.03, 0.96, 0.97 | 1.01, 0.96 |

The placement, by E4's measurements and the milestone's:

* `-O0` runs `trees` and `shake`, each of which makes the compile cheaper
  as well as the code faster. It compiles faster than `-O1` on the
  compiler (0.66), on MLton's benchmarks taken together (0.94 of the sum)
  and on `tests/perf` (0.99), but not on every small program: where the
  Basis is most of what is compiled, `Lower` and the target see twice the
  code that `simplify` leaves at `-O1`, and ten of MLton's 37 programs
  (`mandelbrot` the most, 1.7%) and `dispatch_wide` (0.3%) compile a
  little dearer at `-O0`.
* `-O1` leaves out what costs a compile of the compiler more than it saves
  the compiler's run: Simplify's third round (1.7% of the compile; the
  compiler so made ran 2.7% more instructions at tier 2 with it), and, until
  2026-12-23 (below), inline-once (3.0%; 6.4% more) and `results` (0.7%;
  2.3% more); and it takes `equality` from `-O2` (0.5% of the compile, and
  1.1% of the code; tier 2 ran `life` 37.5% and `boyer` 14.7% fewer
  instructions with it, the compiler 0.2%). A second `simplify` after
  `equality` was measured and left out: `life` 9.6% fewer instructions at
  tier 2, MLton's 0.9% in the geometric mean, for 6.3% more of the
  compiler's compile and 2.8% more of its run. Against `-O1` before it, the
  compiler compiles itself in 4.0% fewer instructions and ran 5.8% fewer at
  tier 2; the programs that lost most were those inline-once and `results`
  served: `peek` (1.28 GB allocated without the two; 30% more at tier 2),
  `psdes-random` (44%), `zebra` (51%), the dispatch programs of `tests/perf`
  (up to 17%).

  Inline-once and `results` are back at `-O1` since 2026-12-23 (the owner's
  word; R62), by what they add beside every pass that came after M2. Each
  program compiled at `-O1` with the two against without them, by one
  compiler: the compile in the VM's instructions, the compiler's in two
  forms, measured again on 2026-12-24 with `shake` after `simplify`; the run
  at tier 2, the compiler's in a heap of 3 GB, where no collection is a full
  one; geometric means:

  | | The compiler | MLton's 49 | `tests/perf`'s 16, each run 3 to 100 times over | 40 of `examples/benchmarks` |
  |---|---:|---:|---:|---:|
  | Compile, from a list of files | 1.080 | 1.016 | 1.022 | 1.022 |
  | Compile, `--build rune.build --whole` | 1.050 | -- | -- | -- |
  | Code | 1.011 | 0.917 | 0.957 | 0.900 |
  | Bytes allocated | 0.932 | 0.671 | 0.966 | 0.948 |
  | Run | 0.989 | 0.965 | 0.956 | 0.989 |

  Of the 105 programs 40 run over 1% fewer instructions (`psdes-random` 30%,
  `count-graphs` 24%, `peek` 23%, `dispatch_ofint` 17%, `life` 14%) and 4
  over 1% more: `dispatch_wide` 1.6%, whose match goes in its loop, where
  the loop's values are saved around each of its comparisons of strings, and
  `last-piece-strict` 5.4%, `DLXSimulator` 5.0% and `mlyacc` 3.5%, by when
  their full collections fall: in 3 GB, with inline-once alone, they ran
  6.6% fewer, 0.3% more and 1.2% fewer. `--build rune.build --whole`, as
  `make` builds the compiler, compiles its units first and then the whole of
  them, where the two do most of their work; a list of files, as the budget
  `bootstrap` counts it, is compiled once, whole. Before `shake` took what
  `simplify` leaves dead before any other pass, the two cost it 9.7%, and
  8.0% at tier 2. Measured so, in that form, alone, inline-once ran MLton's
  2.7% fewer for 2.1% of their compile and the compiler 0.35% fewer for 8.1%
  of its own, and `results` MLton's 0.3% fewer, for 7% fewer bytes, for
  0.3%, and the compiler 0.6% fewer for 1.7%. rhc's programs take them too
  (nofib 0.997, for 1.006 of rhc's compile; one of 79 programs runs over 1%
  more, `comp_lab_zift`, 1.4%, by its collections). What M2 measured against
  the two was a run of the compiler in the heap as it comes, whose full
  collections moved with them (below). `reworkers` and `resimplify`,
  measured so beside them, stay at `-O2`: at `-O1` `reworkers` ran MLton's
  0.9% more and the compiler 1.3% more, and `resimplify` the compiler 0.2%
  fewer for 9.6% of its compile in `make`'s form.

  Its inline size of 12 nodes was measured again with `equality`'s
  budget in place (the owner's word of 2026-12-21), each size with
  `-O1`'s other limits, against 12, before inline-once and `results` came
  back to `-O1`: the compile and the code of the
  compiler's compile of itself, and the compiler so made compiling
  itself at tier 2; geometric means of tier 2's instructions, leaving out
  the programs whose run is mostly the JIT's compile (below); `extra` is
  E4's programs of `equality`, `life`, `zebra`, `matrix-multiply` and
  `boyer`:

  | Inline size | The compiler: compile, code, tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: tier 2 | `extra`: tier 2 | Over 1% worse at tier 2 |
  |---|---|---|---|---|---|
  | 8 | -3.6%, -7.4%, +1.1% | 0.997, 0.996, 1.016 | 1.010 | 1.067 | `vector32-concat` 24%, `matrix-multiply` 15%, `boyer` 8.4%, `dispatch_word` 6.4%, `fxp` 5.7%, `array_sieve` 5.7%, `simple` 5.5%, `knuth-bendix` 4.3%, `zebra` 3.7%, `nucleic` 3.6%, and five by 1.4% to 2.5% |
  | 10 | -1.9%, -4.2%, +3.5% | 0.998, 0.990, 1.008 | 1.001 | 1.000 | `vector32-concat` 24%, `fxp` 5.8%, `tensor` 2.2% |
  | 14 | +1.6%, +3.0%, +2.7% | 1.003, 1.023, 0.998 | 1.005 | 0.992 | `knuth-bendix` 6.7%, `wc-input1` 4.7%, `wc-scanStream` 2.2%, `array_sieve` 1.2% |
  | 16 | +2.9%, +5.4%, +2.8% | 1.006, 1.041, 0.996 | 1.006 | 0.992 | `knuth-bendix` 11%, `fxp` 1.3%, `array_sieve` 1.2% |
  | 18 | +4.1%, +7.7%, +2.3% | 1.008, 1.049, 0.993 | 0.996 | 0.992 | `knuth-bendix` 11%, `hash_mod` 3.2%, `vliw` 2.5%, `fxp` 1.7%, `simple` 1.2% |
  | 20 | +4.8%, +9.0%, +2.4% | 1.009, 1.053, 0.987 | 0.996 | 0.992 | `knuth-bendix` 11%, `hash_mod` 3.2%, `vliw` 2.9%, `fxp` 1.8% |

  A smaller size compiles cheaper and loses the run of MLton's programs
  and of the compiler. A larger one gains up
  to 1.3% of MLton's programs, 0.4% of `tests/perf` and 0.8% of `extra`,
  and costs the compiler, Rune's largest program and the one it builds
  itself with at `-O1`, 2.3% to 2.8% of its run, 1.6% to 4.8% of its
  compile and 3.0% to 9.0% of its code, with `knuth-bendix` 7% to 11%
  worse: 12 stays.
* `-O2` adds the third round, and in M2 inline-once and `results`, `-O1`'s
  now, with no rule but the whole program (the rule's variants were
  measured: on only for a function whose results every call takes apart, the
  same on the compiler, 0.4% better on `barnes-hut` and 4.6% worse on
  `raytrace`; only on programs over a size, never better than everywhere,
  since no program gained by over 0.1% without it), and functions of 16
  nodes inlined: 24 and 48 gave more of MLton's programs a larger run at
  tier 2 than a smaller one (8 and 12 programs over 1% worse, 5 and 8
  better), `tests/perf` 3.4% and 2.8%, the compiler 0.4% and 1.9%, for 14%
  and 23% more code. It gained on 14 of MLton's programs by over 1% and 12 of
  `tests/perf`'s, and lost on `knuth-bendix` (2.6%) and on the compiler
  compiling itself (6.1%).

  Against `-O1` with inline-once and `results` (2026-12-23, as their table
  above) it runs MLton's programs 2.5% fewer, `tests/perf`'s 0.2% and the 40
  of `examples/benchmarks` 1.7%, and the compiler 0.5% more, for 1.07, 1.03,
  1.10 and 1.23 times the compile (from a list of files, measured again on
  2026-12-24, with `shake` after `simplify`) and 1.06, 1.01, 1.14 and 1.11
  times the code. 32 of the 105 programs gain over 1% (`ray` 24%, `peek`
  20%, `life` 15%, `knuth-bendix` 14%) and 13 lose over 1%, the most
  `pidigits` 12.9% (half its run is the JIT's compile, below), `raytrace`
  8.8% (9.5% with `RealArray`), `map_add` 6.6%, `barnes-hut` 3.4% and
  `nucleic` 3.4%.

  Its size was measured again as `-O1`'s was, each size with `-O2`'s other
  limits, against `-O1` as it was then, without inline-once and `results`:

  | Inline size | The compiler: compile, code, tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: tier 2 | `extra`: tier 2 | Over 1% worse at tier 2 |
  |---|---|---|---|---|---|
  | 16 | +9.3%, +8.0%, +6.1% | 1.030, 0.957, 0.972 | 0.960 | 0.874 | `knuth-bendix` 2.6% |
  | 18 | +11.0%, +11.5%, +5.8% | 1.037, 0.979, 0.970 | 0.963 | 0.874 | `knuth-bendix` 2.8%, `vliw` 2.2% |
  | 20 | +12.2%, +13.4%, +5.7% | 1.045, 1.071, 0.972 | 0.963 | 0.875 | `lexgen` 19%, `vliw` 6.9%, `knuth-bendix` 4.0%, `fxp` 1.4% |
  | 24 | +15.9%, +21.0%, +6.5% | 1.052, 1.090, 0.975 | 0.961 | 0.875 | `lexgen` 18%, `simple` 11%, `fxp` 6.9%, `vliw` 6.3%, `knuth-bendix` 4.8% |

  The compiler's loss against `-O1`, about 6%, was inline-once's and
  `results`' (above), at every size. 16 stays: of the 48 programs
  (MLton's, `tests/perf`'s and `extra`'s, less the six of the JIT's
  below) it loses on one by over 1% and gains on 22. 18 gains on 16 by
  0.2% of MLton's programs and 0.3% of the compiler's run, with `extra`
  the same, for 1.6% more of the compiler's compile and 3.2% of its
  code; it loses `vliw` by 2.7% (1.1% fewer instructions in the VM, 21%
  more code) and `tests/perf` by 0.3%, `hash_mod`'s 2.8% (the JIT's
  compile of 9% more code, its count in the VM the same; its run is 28%
  the JIT's compile).

  The size of a group called once that inline-once takes, four times
  the inline size (`groupOnceSize`), follows the size: held at 64 at a
  size of 18, it made the same code of every program measured, and of
  the compiler 0.02% less.
* `-O3` is, for now, `-O2`: the size of a function it inlines is
  provisional, `-O2`'s 16 nodes, and is to be tuned again as the
  milestones after this one (M3 to M9) give `-O3` passes of its own (the
  owner's word of 2026-12-21: the size at which `-O3`'s set gains over
  `-O2`'s, or `-O2`'s where none does; D23). Of the sizes measured above
  `-O2`'s, each with `-O2`'s other limits, none gained at tier 2 over
  `-O2` on MLton's programs, `tests/perf` and the compiler compiling
  itself at once, without a program losing heavily (geometric means of
  tier 2's instructions against `-O2`; the compile and the code of the
  compiler's compile of itself):

  | Inline size | The compiler: compile, code, tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: tier 2 | Over 1% worse at tier 2 |
  |---|---|---|---|---|
  | 18 | +1.6%, +3.2%, -0.30% | 1.007, 1.023, 0.998 | 1.024 | `dispatch_wide` 39%, `hash_mod` 2.8%, `vliw` 2.7% |
  | 20 | +2.6%, +5.0%, -0.36% | 1.014, 1.120, 1.004 | 1.024 | `lexgen` 18%, `pidigits` 16%, `vliw` 7.5%, `dispatch_wide` 39%, and five by 1% to 2.8% |
  | 24 | +6.0%, +12.0%, +0.43% | 1.021, 1.140, 1.007 | 1.034 | `lexgen` 18%, `pidigits` 17%, `simple` 12%, `fxp` 6.9%, `vliw` 6.9%, `dispatch_wide` 41%, `intinf_fact` 15%, and four by 1.1% to 2.2% |
  | 32 | +10.0%, +20.6%, +0.52% | 1.030, 1.149, 1.000 | 1.020 | `lexgen` 18%, `fxp` 17%, `pidigits` 13%, `simple` 11%, `vliw` 8.1%, `dispatch_wide` 41%, `intinf_fact` 15%, and four by 1% to 2.2% |
  | 48 | +17.0%, +38.4%, +1.89% | 1.047, 1.230, 0.994 | 1.028 | `fxp` 27%, `pidigits` 20%, `lexgen` 18%, `simple` 15%, `vliw` 6.6%, `nucleic` 3.0%, `zebra` 55%, `dispatch_wide` 44%, `intinf_fact` 15%, and seven by 1% to 2% |

  `dispatch_wide`'s loss is the JIT's: from 18 nodes its code is 54%
  larger, in a run of 168,000 instructions in the VM, which inlining
  changes by 0.1%. A growth of 200% or a `specialiseSize` of 128, with a
  size of 24 or 48, lost more (M2). Without the programs whose run is
  mostly the JIT's compile (below), measured again with `equality`'s
  budget, `tests/perf` at 18, 20 and 24 is still 1.003, 1.003 and 1.001
  of `-O2`'s (`hash_mod` 2.8%, 2.8% and 1.9% worse) and MLton's
  programs 0.998, 1.000 and 1.003: `-O3` keeps `-O2`'s 16.

A program whose run at tier 2 is mostly the JIT's compile decides no
level's inline size (the owner's word of 2026-12-21): the size changes
the code the JIT compiles more than the run it compiles it for. Its
share is the instructions under `jit_compile_tier`, inclusive, over the
run's, counted by callgrind (`--smc-check=all`) at `--jit=all
--jit-tier=2` with the program compiled at `-O1`; at a half or more, the
program is left out of the geometric means and of the losers above, and
reported apart. Six are: MLton's `pidigits` (52%) and `tests/perf`'s
`dispatch_wide` (72%), `intinf_fact` (65%), `dispatch_sparse` (64%),
`real_nbody` (64%) and `list_ops` (50%); the rest of `tests/perf` is at
18% to 49%, MLton's at 22% (`fxp`) and less (those of over 2 billion
instructions, too long for callgrind, under 3% by the size of their
code). Apart, against `-O1` at 12: `dispatch_wide` is 19% better at 8
and 38% to 40% worse from 18, at either level; `pidigits` 3.3% worse at
14 and 5.7% from 16 at `-O1`, and 7.7% better at `-O2`'s 16 and 18 and
6.8% and 7.5% worse at its 20 and 24; `intinf_fact` 2.3% better at 8 and
10, and 11% worse at `-O2`'s 24; `dispatch_sparse`, `list_ops` and
`real_nbody` within 2% at `-O1`, and 1.2% to 5.0% better at `-O2`, at
every size.

The passes of ir-and-optimization M3 -- `mono`, `fspec`, `valfun` and
`resimplify` -- measured as they landed, against each level before them
(the compiler built so compiling itself, whole; MLton's 44 programs and
`tests/perf`'s 15, the geometric mean of each program; counted):

| Level, against itself before M3 | The compiler's compile of itself | Its code | It, compiling itself: tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: compile, tier 2 |
|---|---:|---:|---:|---|---|
| `-O1` | 1.04 | 1.04 | 0.99 | 1.01, 1.03, 0.96 | 1.00, 1.00 |
| `-O2` | 1.13 | 1.06 | 0.99 | 1.03, 1.04, 0.97 | 1.01, 1.00 |

* `-O1` takes `mono` and `fspec`, each by its gain on MLton's programs
  against its share of their compile (R38): with `mono` they ran 3.0%
  fewer instructions at tier 2 for 0.6% more of the compile (`life`
  50.8%, `zebra` 39.4%, `model-elimination` 11.7%), with `fspec` 0.8% for
  0.1% (`md5-s` 21.2%, `tensor` 4.9%). Neither pays for itself on the
  compiler, which compiles itself 4.0% and 1.1% dearer with them and runs
  no faster. Of E8's sets of what `mono` copies, `eqho` gained most on
  MLton's programs: `eq` alone 0.4% less, for 3.0% less of the
  compiler's compile, `ho` alone 2.5% less, and `all` 0.2% less, losing
  `count-graphs` 13.3%, for 10.2% more. Against `-O1` before them, no
  program of MLton's or `tests/perf` runs over 1% more instructions at
  tier 2: `string_ops` 0.5% more, `pidigits` and `list_ops` 0.4%,
  `array_sieve`, `smith-normal-form` and `barnes-hut` 0.3%.
* `-O2` takes `valfun` and `resimplify`, which `-O1`'s rule leaves out:
  at `-O1` `resimplify` gained MLton's programs 1.4% for 1.5% of their
  compile and made the compiler's compile 6.8% dearer for none of its run
  (`tests/perf` alone, 1.0% for 0.5%, would have let it in), and `valfun`
  gained nothing without it. At `-O2` `resimplify` adds 1.0% (`tyan`
  7.9%, `model-elimination` 7.2%, `zebra` 3.9%, `vliw` 3.7%, `life` 3.0%,
  `hamlet` 2.8%) for 2.3% of the compile, with none over 0.3% slower,
  and `valfun` 0.2% for 0.3%. Against `-O2`
  before M3, `pidigits` runs 5.5% more instructions at tier 2 and
  `tensor` 1.7%, both for `fspec` (with it 12.6% and 9.8% more code;
  without it the same as before): short runs (42 and 179 million
  instructions) in which tier 2 compiles the code it adds [inferred], and
  `barnes-hut` 0.7% and `dispatch_wide` 0.7%.
* Against the campaign's base before M1 at `-O2` (its counts within 0.8%
  of E8's pin), `zebra` runs 44.4% fewer instructions at `-O2` (E8:
  41.9%) and 39.0% at `-O1`, `life` 66.0% and 57.5% (E8: 53.6%) and
  `md5-s` 40.2% at both (E8: 20.5%; 23.6% of it at `-O1` M1's and M2's).

With M3's passes in the levels, `-O1`'s set was judged again as one
sweep (the owner's word of 2026-12-21, R47: a pass or a size is judged
by what it adds to its level's set, which together should gain almost
everywhere; the set of programs is the second reading): `resimplify` at
`-O1` or not, crossed with the inline sizes nearest 12 (M2). Against
`-O1` as it is (12, no `resimplify`), with the programs whose run is
mostly the JIT's compile left out (above); the better and worse are of
48 programs, MLton's, `tests/perf`'s and `extra`'s `zebra` and
`matrix-multiply`:

| `-O1`'s set | The compiler: compile, code, tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: tier 2 | `extra`: tier 2 | Over 1% better, worse | Over 1% worse at tier 2 |
|---|---|---|---|---|---|---|
| 10 | -1.9%, -5.0%, +0.65% | 0.998, 0.993, 1.012 | 1.001 | 1.039 | 0, 3 | `vector32-concat` 24%, `life` 16.5%, `tensor` 7.6% |
| 14 | +1.6%, +3.1%, +0.00% | 1.003, 1.020, 0.995 | 1.005 | 0.996 | 3, 2 | `knuth-bendix` 6.7%, `array_sieve` 1.2% |
| 10 and `resimplify` | +3.7%, -4.2%, +0.64% | 1.013, 1.008, 1.004 | 0.990 | 1.014 | 13, 3 | `vector32-concat` 24%, `life` 13.3%, `tensor` 8.8% |
| 12 and `resimplify` | +6.4%, +1.3%, +0.36% | 1.015, 1.020, 0.988 | 0.990 | 0.935 | 15, 1 | `knuth-bendix` 1.0% |
| 14 and `resimplify` | +8.6%, +5.0%, +0.53% | 1.019, 1.040, 0.984 | 0.990 | 0.934 | 16, 2 | `knuth-bendix` 7.7%, `fxp` 1.0% |

`-O1` stays as it is. 12 stays the size with `resimplify` or without:
10 loses `life`, `tensor` and `vector32-concat` and the compiler's run
either way, and 14 adds `knuth-bendix`'s loss (6.6% against 12 with
`resimplify`) and 3% to 4% of the compiler's code for 0.4% of MLton's
programs. `resimplify` passes R47's test: with it `-O1`'s set gains
almost everywhere, on 15 programs by over 1% (`life` 18.0%, `peek`
15.6%, `zebra` 4.5%) and loses on `knuth-bendix` alone (1.0%). It fails
`-O1`'s own, cheap for a high gain (R38): the compiler, which Rune
builds at `-O1`, compiles 6.4% dearer into 1.3% more code and runs 0.36%
more instructions at tier 2, and MLton's programs buy 1.2% of their run
for 1.5% of their compile and 2.0% of their code, where `mono` bought
3.0% for 0.6% and `fspec` 0.8% for 0.1%. It is what E4 left out of
`-O1` as a second `simplify` after `equality`, on the same ground.
`pidigits`, of the six left out, is 4.5% worse with it, and `list_ops`
2.9% better.

`-O2`'s 16 holds with M3's passes in its set. Against `-O1` it gains on
23 of the 48 by over 1% and loses on `tensor` (3.8%) and `knuth-bendix`
(2.5%); the compiler compiles 19.1% dearer into 9.1% more code and runs
7.1% more instructions at tier 2, MLton's programs 0.963, `tests/perf`
0.959, `extra` 0.918. 14 and 18 are within 0.2% of it on every set: 14
compiles the compiler 1.8% cheaper into 2.7% less code and loses `vliw`
(2.9%), `peek` (2.6%) and `nucleic` (1.7%), gaining `knuth-bendix`
(1.9%); 18 loses `hamlet` (6.8%) and `hash_mod` (2.0%) and 0.2% of the
compiler's run, gaining `tensor` (9.1%). At 18 `hamlet`'s compile is 8.1
times 16's (6.1 billion instructions; 37.6 s, of which `resimplify` 10.1
s and the register target's allocation 23.0 s, against 0.3 s and 0.2 s),
for 61% more code: a cliff for `-O3` to mind, which 16 stays clear of.

The passes of ir-and-optimization M4 -- `cse` and `gvn`, and `noreturn`,
which went after it (below) -- measured as they landed, against each level
told to leave the three out (`--passes`; the compiler so made compiling itself, whole; MLton's 44
programs and `tests/perf`'s 15, the geometric mean of each program;
counted):

| Level, against itself without M4's passes | The compiler's compile of itself | Its code | It, compiling itself: tier 2 | MLton's: compile, code, tier 2 | `tests/perf`: compile, tier 2 |
|---|---:|---:|---:|---|---|
| `-O1` | 0.97 | 0.96 | 0.99 | 1.01, 0.97, 0.98 | 1.00, 0.99 |
| `-O2` | 1.00 | 0.95 | 0.99 | 1.01, 0.97, 0.97 | 1.01, 1.01 |

* `-O1` takes `cse` and `gvn`, which D10 placed at `-O2` unless their
  integer keys made them cheap enough. They did: the two together gain
  MLton's programs 2.4% at tier 2 for 0.7% of their compile, `tests/perf`
  0.6% for 0.3%, and the compiler compiles itself 4.2% cheaper with them
  than without and runs 0.9% fewer instructions at tier 2, since the code
  they leave is 4.2% smaller and `registers` spends 38% less on it. Alone,
  `cse` gains MLton's programs 1.4% for 0.3% (`fft` 15.5%,
  `fft-realarray` 13.7%, `simple` 4.5%, `raytrace` 4.3%) and `gvn` 1.4%
  for 0.4% (`even-odd` 17.5%, `matrix-multiply` 6.7%, `smith-normal-form`
  5.0%, `mandelbrot` 4.7%); each beside the other, 1.0% for 0.3% and for
  0.4%. The two are 3.3% of the compiler's compile themselves, and 4.7% at
  `-O2`, where `resimplify` runs `cse` again (E10's prototypes, keyed by
  strings, 11.1%). One of MLton's programs runs over 1% more instructions
  at tier 2, `zebra` (2.1%): `gvn` leaves its loop 15 reads of what its
  closure captured where there were 87, and so keeps those values across
  the loop's ten calls.
* `-O2` gains what `-O1` does. Against itself without the three, no program
  of MLton's runs over 1% more instructions at tier 2 (`pidigits` 0.9%, a
  run of 21,543 instructions in the VM); of `tests/perf`'s, `dispatch_word`
  runs 5.6% more, `dispatch_ofchar` 4.6%, `dispatch_ofint` 3.2%,
  `dispatch_negint` 3.1% and `dispatch_sparse` 1.6%, all of it `gvn`'s:
  `-O2` puts the match, called once, in its loop, and the 0 that the loop
  tests is then the 0 that some of its arms return, so that it holds a
  register through every turn of the loop where the arm had an immediate
  operand (4 to 14 machine instructions a call). Since 2026-12-24 a constant
  in a loop is shared in its block alone: `dispatch_word` runs 12.3% fewer
  instructions at tier 2, `dispatch_negint` 8.2%, `dispatch_ofchar` 5.4%,
  `dispatch_ofint` 4.4% and `dispatch_sparse` 3.6%, each within 1.1% of what
  it ran before the roadmap, at `-O1` as at `-O2`; of the 105 programs of
  *The optimisation levels* none runs over 1% more, and the compiler runs
  0.05% fewer, for 0.07% of its compile. Measured beside it: every constant
  shared in its block alone, in a loop or not, which ran MLton's programs
  0.6% more (`even-odd` 21%, `matrix-multiply` 7.2%, `fib` 3.5%); one shared
  but out of a loop's head, which left `dispatch_negint` and
  `dispatch_ofint` half their loss; and none shared, tried on `tests/perf`
  and `fib` (`word_bits` 5.4% and `fib` 3.5% worse). Native code runs the
  same with any of them, since its selection makes a constant again at each
  use.
* `noreturn` cut what follows a call of a function that never returns,
  by a fact of its own in the summaries (*Effects*), from `-O1` by D23. It
  met neither level's rule and was taken out (the owner's word of
  2026-12-22). At `-O1` it added nothing at tier 2 on MLton's programs and
  `tests/perf` and 0.02% on the compiler, for 0.4% of the compiler's
  compile, that fact's 0.2% among it. At `-O2`, measured again with every pass since, it changed the
  code of 5 of MLton's programs and none of `tests/perf`'s: at tier 2
  `hamlet` ran 0.16% more, for 0.43% fewer instructions in the VM, and the
  others within 0.01%, MLton's programs 0.004% more in the geometric mean,
  and the compiler 0.012% fewer, for 0.8% of its compile, 195 times what
  it saved of a run of the compiler, counted in the VM.
* Measured and left out: constants shared across calls too (`g7`), 0.1%
  better on MLton's programs, with `fxp` 1.0% worse, against `tailfib`
  0.2% at most, for 0.2% more of their compile, and the compiler no
  faster; `cse` in every round of `simplify`, for 0.8% of MLton's compile
  and 3.6% of the compiler's, 0.01% better; no sharing of the immutable
  objects two equal steps make, 0.6% worse (`peek` 16%) and 0.2% more
  bytes; and a sparse conditional constant propagation over `Low` (D21,
  B), which gained MLton's programs nothing for 0.7% of their compile and
  the compiler 0.02% for 5.8%.

The part `concat` of ir-and-optimization M6, measured so against each
level without it, the compiler's run at tier 2 in a heap of 3 GB from the
start (`--heap-size`), where no collection is a full one: its usual run
has fourteen, a sixth of its instructions, and a compiler that allocates
0.2% less has them where more or less of the heap lives, which moved that
run by up to 1.5% either way.

* `-O1` takes it, since it costs nothing: the compiler compiles itself for
  the same instructions (1.0000 of them) into 0.27% less code, which runs
  0.50% fewer at tier 2, for 0.7 million strings not made; at `-O2` 0.24%
  fewer for 0.06% of the compile. MLton's programs run 0.06% fewer
  (`mlyacc` 2.4%) and `tests/perf` 0.08%, for no more of their compile, and
  none of them over 0.3% more.
* Measured and left out: a `String.concat` of a list in the chain's place,
  which needs no primitive, 0.24% off the compiler's run for 1.2% of its
  compile, and `mlyacc` 1.7% worse; chains across steps with no effect and
  whose `^` are at different places of the source, 40% more strings not
  made for 0.01% more off the compiler's run; and the rules
  for lists that D19 named. `map` after `map` as one, where the first
  function cannot raise, write or loop, found some twenty in the compiler
  and none in MLton's programs or `tests/perf`, and changed the
  compiler's run by nothing for 0.7% of its compile. `List.app` after
  `map`, on the same condition, found no place in any of them; and `length`
  of a `List.filter`, which where the function raises would show another
  trace, one place, in the compiler, where it surely does not.

Where a level gains in the VM's count and loses at tier 2, the
collector is most of the difference: inlining leaves more of the heap
live at a collection (the compiler with inline-once spent 8.3% of its run
in `mark_obj` without and 11.1% with it; `lexgen` at an inline size of
24 kept 2.05 MB live at most against 1.24 MB at 16, in the interpreter
as at tier 2).

rhc's levels are its own over the same table (*Above Mid: rhc's Core
simplifier*, [rhc.md](rhc.md)): `-O0` runs no Core pass, the Report's
translation, the level of conformance; `-O1`, its default, runs
`core-simplify`, `core-specialise` and `core-let-case` and Mid's `-O1`; `-O2`
the rest of the Core passes and Sestoft's trees.

### Passes that no level runs

A pass that gains well on some programs, and over a level's set of
programs not enough for what it costs them, is kept without being a
level's own (the owner's ruling R58 of ir-and-optimization):
`--with-passes=P` runs it beside the passes of the level, for a program it
is for. It is a pass or a part like any other, whose level is
`Pass.noLevel`, and `MidPipeline.purposes` says of it, in a line or two,
what programs it is for, which `--help` prints and the table below gives;
`--passes`, `--dump-before` and `--dump-after` name it as they name the
rest. A front end with passes of its own keeps such a list of them too
(rhc's Core simplifier's is `RhcOptions.purposes`, and has none in it: each
of its passes is a level's). What `--with-passes` names is in a unit's key
and in every store's configuration (`with-passes`), where it names anything.

No level's test runs such a pass, so each has a program of its own in
`tests/ir` (or its front end's tests), and `with-passes/P`
([testing.md](testing.md), *Running the tests*) compiles every program of `tests/lang`
and `tests/perf` at `-O2` with all of them (`--with-passes=all`), linted at
level 2, and holds it to what `-O2`'s build of it prints.

| Pass | What it does | The programs it is for |
|---|---|---|
| `hoist` | reads before a loop the fields of a record that the loop reads each time round and never changes (*Low*, *Reads before a loop*) | those whose time goes to loops over arrays and matrices kept in records, or that give a record along: at tier 2 `matrix-multiply` runs 3.8% fewer instructions with it and `tensor` 3.2% at `-O1` (as native code 0.7% and 2.3%), and a program that sums the rows of a matrix, a datatype of one constructor, 8.8% at `-O1` and `-O2` (6.4%). At `-O2` `reworkers` gives most loops the fields already: `peek` 0.5%, `life` 0.4%. It is not for a program at large: of MLton's others none gains more than 0.6%, and a few lose, `ray` 0.9% and `smith-normal-form` 0.6% at `-O2` (as native code 0.2% and nothing); and the compile itself runs 0.4% more |

### The optional optimisations' settings

What a front end may say of the optimisations from Mid down, besides the
level and `--passes`, is one record, `MidOptions`
(`lib/compiler/settings.sml`), the same for every front end that compiles
to Mid: Rune, `rhc`, `rscheme`, `rprolog` and `rlisp`. Its value,
`MidOptions.current`, starts at `MidOptions.default`. Each front end's
parser hands an argument it does not know to `MidOptions.option`, which
sets the field the flag names, refuses a value it does not know with the
text the front end prints (`--loopify requires off, auto or on, not
always`), or says the argument is not its; each front end's `--help` takes
the flags' lines from `MidOptions.help`, set out from its own column; and
every store key holds `MidOptions.settings ()` (Rune's
`UnitCache.settings`, `RhcStoreConfig.settings`, and `rscheme`'s,
`rprolog`'s and `rlisp`'s `codeSettings`): the fields that are not their defaults, so a
store filled at the defaults is the store it was. The passes read none of
it: `MidPipeline` gives each what it needs through its own options
(`simplifyOptions`; a field for `Lower` would go through `lowerOptions`).

A new optional optimisation's setting goes in this record: a field, its
default, its parser and its printer, its flag in `option`, its lines in
`flags`, and its key in `settings`. `flag-all`
(`tests/runner/cacheflags.sml`) reads the flags out of `settings.sml` and
wants a row for each. `simplify`'s limits are fields of it too, each
`NONE` by default, where the level's holds (`MidOptions.atLevel`, *The
optimisation levels*): `MidOptions.limits LEVEL` is what `simplify` is
given, the level's with what the flags set, and `mono` its `copyBudget`. A flag's number is from 0 (1
for `--rounds`) to 1000000, so that no limit `simplify` multiplies
overflows a 31-bit `int`.

| Field | Flag | Where it takes effect |
|---|---|---|
| `loopify` | `--loopify=off\|auto\|on`, `auto` by default | `simplify`'s rule A (`inline`, *The optimisations of Mid*), where `inline` runs (from `-O1`) on a whole program. `off`: no loop is put at its call. `auto`: where all seven guards let it, rule A as it landed (mid-proposals M5). `on`: wherever its shape allows -- a function of the top level, called once from outside itself, each of whose uses of itself is a saturated call in tail position at no handler's depth -- keeping one guard, a static parameter of function type (`static-left`), which is no measure of what pays but leaves the loop to `specialise`: without it MLton's `peek` would allocate 1.28 GB, not 1,128 bytes. `on` drops `refs-left`, `small-left`, `top-left`, `sum-left`, `real-left` and `homes-left`; it is a setting to measure by. `--pass-stats=loopify` counts at `auto` and `on` as before (at `on` only `static-left` of the guards), and prints nothing at `off` |
| `inlineSize` | `--inline-size=N`, the level's by default | the most nodes of a function of the top level that `inline` puts where it is called, twice that for one that makes functions and returns them, four times that for a member of a group called once (`inline`, *The optimisations of Mid*); 0 puts none there but those called once |
| `specialiseSize` | `--specialise-size=N`, the level's by default | the most nodes of a function that `specialise` copies for the functions it is given |
| `growth` | `--growth=P`, the level's by default | what inlining may add to a definition, in percent of its size, and 32 nodes more |
| `rounds` | `--rounds=N`, the level's by default | the rounds of `simplify` over a definition at most, from 1 |
| `flattenJoin` | `--flatten-join=on\|off`, the level's by default | whether `simplify` gives a join point the fields of a tuple it is given in place of the tuple (*The optimisations of Mid*) |
| `copyBudget` | `--copy-budget=P`, the level's by default | the copies `mono` makes of a polymorphic definition at most, in percent of the times it is used before the pass (*The optimisations of Mid*); 0 copies none |

A setting that acts on a whole program acts where a front end compiles
one: Rune without `--units`, `rhc`'s link, and `rprolog --standalone`;
`rscheme` and `rlisp` compile a program a unit at a time, so `--loopify` changes
none of their code today, though their keys hold it.

### Levels

The checks of a compile run by level (`Pass.checkAt (KEY, LEVEL)`; the
linting roadmap, D12 and D13), each from its level up:

| Level | What runs | What it costs, in instructions (HaMLet `-O1`; the compiler `-O1`) |
|---|---|---|
| `off` | none of level 0's; the passes' own assertions, the decoders and the loader, as always | -- |
| 0 | always on, where nothing says otherwise in `rune`: the invariant of results in globals after every `lower` (`results`), the functor bodies a unit's basis decoded, linted at the next unit's passes (`functor-body`), the units' interfaces at a link (`link`), and the imported schemes of an entry the cache gives (`schemes`) | 0.15%; 0.51% |
| 1 | the boundaries between representations: `LambdaLint` after `translate`, `MidLint` after `mid` (and of the units' Mid `--units --whole` concatenates, `midconcat`) and of what `lower` is given (`prelower`), `midcanon`'s renaming, `LowLint` and `LowShapes` after `lower`, `RegVerify` after `registers` (*The register target*); what the REPL and the compiler library run where nothing says otherwise | 20.2%; 37.1% |
| 2 | every pass: `AstLint` after elaboration (`astlint`, *AstLint* below), `MidLint` after each optional pass on Mid, and inside `simplify` of each definition as it is made, with the copies its calls made, in the program around it (`simplify-def`), a unit's code read back as its file says it (`code-rt`: `UnitFile.read` of the bytes written, the same code but for the reader's normal form, and the same bytes written again), a unit's basis written again from what it loads as, the same bytes (`basis-rt`), and the whole program a link makes (`regverify-link`, *The register target*); what `--lint` runs, and every test | 57.3%; 97.2%, of which `AstLint` 15.2%; 18.2% (*AstLint*), and in units 11% more of a compile for `code-rt` and 2-10% for `regverify-link` |
| 3 | and Mid's text read back after every stage of Mid (`KEY-roundtrip`), as `--mid-roundtrip` does after `mid` alone from level 1; one tier of `make check` (`make test-ir`) | about 10 times the compile |

`--lint=LEVEL` gives the level; else `RUNE_LINT` (a level, `off`, or
anything else not empty, 2; empty or unset, the program's own); else 0 in
`rune`, and 1 in the REPL and the compiler library. A check that is always
on and finds a breach says so: it is the compiler's bug, not the
program's, `--lint=2` names the pass that made it, and `--lint=off` turns
the check off. A breach that a check at level 1 finds names the check, the
boundary that found it; `rune` then compiles again at level 2, from the
state its options left (`CompilerState`'s baseline, sealed before the
first compile), and names the pass that made it, since a compile is
deterministic and no check changes it. The seal costs about 300,000
instructions, a seventh of compiling `examples/hello.sml`, so `rune` takes
it at level 1 and not at 0. The REPL and the library name the boundary,
and that `--lint=2` would name the pass.

Without `--pass-stats`, stages do not read clocks, count their results'
nodes, or update timing totals. A unit's elapsed time is sampled only
when those statistics are requested. Linting and dumps still run when
requested, independently of timing.

**What `--pass-stats` shows** is the whole compile: the stages add up to
the process's processor time from its start, which `tests/compiler` holds
them to (within 2%, and 15% on SML/NJ's builds, whose processor time counts
the collector's twice), so that no part of a compile goes untimed. Beside the
stages of the pipeline above, the compile's stages are:

* `startup`, what the process took before the compiler's own code ran:
  loading it, and on `runevm` the bytecode and the compiler's top-level
  declarations;
* `lex`, the input files read and lexed (their tokens), and `select`, the
  files of the libraries they need chosen (those files); with `--units`,
  `lex` is what each input is to the plan, taken from the store where its
  text and the fixity before it are what they were and else read, lexed and
  parsed (the tokens it lexed; [units.md](units.md), *A warm build*);
* `index`, a library's index taken ([build.md](build.md), *A library's
  index*): its record read and held to its files, or the index made, and an
  index held again where a compile asks whether it is up to date; one taken
  inside another stage, as `select` takes them, is counted there;
* `parse` and `elaborate`, whose size is the top-level declarations;
* with `--units`, the work of the cache and of each unit (`cache-key`,
  `cache-find`, `unit-begin`, `unit-passes`, `unit-export`, ..., and `link`);
  the pipeline's stages of a unit run inside its `unit-passes`, and only
  the outermost stages are added up;
* `stats`, the sizes `--pass-stats` counted, and `checks`, what `--lint` and
  the dumps took, apart from the stages they checked or printed.

After them, a line `check KEY` for each check that ran, at whatever depth,
by its key (`Pass.checkAt`; *Levels* above): the stage it follows
(`translate`, `mid`, `midcanon`, ..., `lower`), `midconcat`, `prelower`,
`mid-roundtrip` and the other round trips, `results`, which runs inside
`lower`, `simplify-def`, inside `simplify`, `functor-body`, `code-rt`,
`basis-rt`, `shapes` (level 1), `rbccheck`, the check of the stack code (level 2), and in units `link`, the
check of the units' interfaces at the link, and `schemes`, of a cache
entry's imported schemes where it is taken, both at level 0
([units.md](units.md)). They are counted in the stages' times already, `checks`
or a unit's `unit-passes`, so they show what a compile in units lints,
which `checks` does not, and are not added to the total again. A check's
line ends with what it counted (`Pass.tally`): `lower`'s `downcasts`,
`shapes`' `shaped` and `unshaped`.

**A dump** (`Lambda.show`) prints one node to a line, its parts indented
below it unless they are all atoms, and leaves positions out. Variables
and globals are numbered afresh (`v1`, `g1`, ...) in the order they appear,
so that an expected dump does not change with stamps made elsewhere.

### What a compile in units hashes

`--pass-stats=hash` counts the bytes `Pickle` hashes (`Pickle.counting`),
each under the label of the part of the compile and the place that hashed
it (`UnitBasis.labelled`):

* `usages:KIND`, the fingerprints of a unit's usages by what is hashed:
  an entry (`v`, `t`), an environment's entries (`env`), a signature
  (`sig`), a functor (`fun`), a structure of a signature that their
  streams name by reference (`sigref`, once a session: [units.md](units.md),
  *Fingerprints*), a fixity (`fix`), and a group of type names they name
  (`tycon`), each group once a session (`tyconFps`);
* `find:KIND`, the fingerprints worked out to check a cache entry's usages;
* `export:source`, `export:identity` and `export:body`, a unit's source, its
  basis and a functor's body; `export:KIND` a functor applied in a body;
  `sigabi`, a dynamic module's signature (UnitBasis.sigFingerprint);
* `load:source`, a source parsed again for a functor's body;
* `cache:key`, `cache:source`, `cache:read`, `cache:store`, `cache:paths`
  and `cache:configuration`, the cache's keys and the integrity of its
  files.

`memo PHASE` counts the memo of fingerprints (`fpMemo`): a usage's
fingerprint by its binder and key is worked out once a session. Nothing
else changes: the bytes and the program are the same with the counters on.

### What a compile keeps

A stage is given its program and nothing keeps it after: each takes the
program's definitions one by one, so that what it has made its own of may
go, and the one that calls it reads what it needs before it calls it
(`MidPipeline.sessionCode`: what a unit's Low defines). Only a program for
the native back end keeps its Low through the target's stage, since the
back end is given both (`MidPipeline.targetStage`). Code that names a
stage's input after the stage holds the whole of it: of a program of
37,000 functions Low is two thirds of the code made of it.

The passes' own tables are cells of the compiler's state, which outlive a
pass, and they hold parts of the program: the functions Simplify may put
where they are called, how each variable is used, the functions of Low as
Lower made them. A pass that nothing asks after it leaves them empty
(`Simplify.forget`, `Lower.forget`, at the end of each's `program`), and
empties them before it begins too, for a pass before it that an error cut
short. What a later stage reads stays for it, and goes there: the types of
Low's variables, kept where their shapes are checked, once `gvn`'s are
(`LowShapes.forget`), and the summaries of a whole program's functions, or
a unit's once those of its exports are taken (`Effects.clear`). What the
next compile of a session reads stays: the ids of the functions of the top
level (`Lower.globalFids`, `knownBefore`), what each global holds, the
debugger's variables, and what a unit's basis says of its functions and values
to the units after it: `Effects.imported`, `Workers.across` and
`Simplify.constantsBefore`. A new table of a pass goes in its `forget`.

`--stats`' `max live` counts what the heap uses after any collection, a
minor one too, and so garbage; what lives is `live_after` in the rows
`full` of `--gc-log` ([runtime.md](runtime.md), *The collector's log*), the
more of them the higher `--heap-fill` is. The most of it, for the compiler
compiling itself, is held to a budget ([performance.md](performance.md),
*The counts*).

### The elaborator's counters

`--pass-stats=elab` (`lib/compiler/elab/elabstats.sml`) prints, for each top-level
declaration, a line

```
elab FILE:LINE:COL KIND NAME total=US CONTEXT.OPERATION=US ... COUNTER=N ...
```

with `KIND` one of `signature`, `functor`, `structure` and `core`, and
`NAME` the first name it binds (`-` for a core declaration). Times are
microseconds of processor time; what is zero is left out. The
declaration's time is split by:

* **context:** `top`, the top level; `fundecl`, a functor's body
  elaborated at its declaration; `appcode`, an application at the top
  level whose code is made, its match and its call; `appcheck`, an
  application inside a functor's body, or anywhere under
  `--typecheck-only`, which makes no code;
* **operation:** `inst`, a signature instantiated; `where`, `where type`;
  `share`, sharing; `match`, a structure matched against a signature;
  `specs`, a signature's specifications, without the operations before
  inside them; `core`, the rest. Time goes to the innermost operation
  running.

The counters: `realize`, the environments realised, and `nodes`, the type
nodes they visited (the steps of type work they took, one a node); `inst` and `inst.names`, the signatures instantiated
and the flexible names renamed; `where`, the clauses of `where type`;
`share.types` and `share.structures`, the sharing equations (a structure's
counting its types' among `share.types`); `match` and `match.paths`, the
matches and the type paths of their signatures; `fundecl`, the functor
bodies checked; `app.code` and `app.check`, the applications of each kind,
and `app.depth` their deepest nesting; `unify`, the pairs of types
unified; `steps`, the steps of type work that `--type-work` bounds. The
counters do not depend on the machine. The checks deferred to the end of
the program or of a unit -- whether matches are exhaustive, flexible
records -- have a line of their own, `elab - deferred - ...`.
`bin/rune-measure elab-stats` adds the lines up into a table of contexts and
operations, and names the declarations that took longest.

### AstLint

`AstLint` (`lib/compiler/elab/astlint.sml`; the linting roadmap's M12)
checks, at level 2 (`astlint`), the derivation the elaborator found for the
Core against the Definition's chapter 4: after `Elaborate.finish` and
before `translate`, each declaration at top level that elaborated, in the
environment it was elaborated in, in a batch of `SourceTy`'s of its own.
It is a checker, not an inferencer. The choices the Definition leaves open
the elaborator recorded by node id (`Witness`: the instance at a
constructor pattern, the type of a wildcard, of a `raise` and of a `[]`
pattern, the names a datatype declaration made, the explicit type
variables a value declaration scopes, what each binding generalised), or
are in the slots `translate` reads (an identifier's instance, a constant's
type, `#lab`'s record, a flexible record's, a `fn`'s) and in `Ty.binders`
(a variable's type). Read as `SourceTy`, every node's type follows
bottom-up, by equality and one-way matching of a scheme against an
instance; `AstLint` never unifies, and calls nothing of `Unify`,
`SigMatch` or `Types` but the zonk. It works out `Clos` (rule 15),
non-expansiveness (4.7, the derived forms read as what they stand for) and
the scope of explicit type variables (4.6) itself, and checks against what
the elaborator recorded:

* the instances of rule 2 and of constructors in patterns (35, 41), an
  equality type variable's image admitting equality, an overloaded one's of
  its class (4.5, Appendix E);
* `Clos` and the value restriction, against what each binding generalised,
  and rule 15's side condition;
* the explicit type variables each value declaration scopes, each one
  variable of its own (4.6);
* datatypes' equality, maximised (4.9);
* constants' classes;
* the names that a declaration or a pattern binds: each once and none the
  initial basis's constructors' or `=` (2.9), and a variable's not a
  constructor's in the context (34, 43);
* a type name a `let` declares, which may not escape into its type or its
  context (rule 4, where Rune checks it);
* the identity and status the slots give, and each slot against its node;
* each declaration's result against the elaborator's, its types with their
  constructors, its schemes and their bound variables, and that it leaves no free type variable (rules
  87-89).

An alarm names the rule it breaks (`[15 Clos]`, `[4.9 equality]`, `[2
instance]`) and stops the compile as every check does (`Pass.checkAt`).
The module language is read as chapter 5 has it, from what the elaborator
records, only at level 2, of what it chose (`Elaborate.moduleResults`,
`functorParams`, `sigRecords`, `freshFrom`, `appliedNames`,
`functorRecords`; schemes rather than stamps, as one stamp carries several
schemes after an ascription):

* each signature expression against what it gave (rules 62-84): every
  specification against the result, the flexible names the classes of the
  specified types by the sharing equations, one name for each (`[78
  sharing]`), new (`[65 signature]`, `[65 instance]`), and `where type`
  (`[64 where]`);
* a match: the realisation by paths (`[5.6 match]`, an `eqtype` admitting
  equality among it), then enrichment by one-way matching of schemes (`[5.5
  enrichment]`);
* a result against what the rule says: a transparent ascription's the
  signature so realised, an opaque one's the signature with new names
  (`[53 opaque]`), each standing for what the match found (`Ty.realizations`),
  both with what each value is from the structure (`[5.5 identity]`); an
  application's the functor's, with the argument's types and new names
  for those the body made (`[54 application]`); a dynamic module's an
  instance of its signature; an export's as an opaque ascription's;
* a functor's parameter against its signature, and what the body gave
  against the functor's (`[86 functor]`).

What stays an axiom is what is imported: the environment a declaration at
top level was elaborated in, with the signatures and functors of the
units before it. So is `_overload`'s class, and `_prim`'s annotation is
trusted. Where Rune
reads the book otherwise it is read as Rune reads it, by runespec's names
of the readings: the modes of `--overloading`, `--flex-records` and
`--free-tyvars` by their results after `finish` (`E.topdec`,
`4.11.program`, `87.free`), `4.4.scoped`, an abstype's names the same
stamps without equality outside, and `ref` and `array` admitting equality
whatever their argument. `rune`, the REPL (each input's declarations) and
the compiler library's compiles run it; its typer also gives the editor a
type at every node (`CompilerNodeTypes`, [language-server.md](language-server.md)).

`RUNE_ASTLINT_FAULT=KIND`, for the tests, corrupts the first datum of a
kind as `AstLint` reads it -- `instance`, `wildcard`, `raise`, `nil`,
`constant`, `select`, `flex`, `binder`, `scope`, `generalise`, `equality`,
`result`, `enrich`, `identity`, `match`, `signature`, `sharing`, `fresh`,
`apply`, `functor`, `rigid`, `names`, `type`,
`constructor` -- and `compiler/astlint-faults` holds each to its
rule's message. The thirteen mutants of the elaborator that the roadmap's E3 and
E6 found nothing else catching, or catching late, each accepting what the
Definition rejects or recording a wrong instance, are all caught by it.

What it costs (`--pass-stats`'s `check astlint`, instructions, each against
the compile with the lint off): 0.26 million of `examples/hello.sml`'s 2.2
million, 13.3 million of `compile-sigs`' 38 million, 183 million of HaMLet's
1.21 billion (15%), 396 million of the compiler's 2.18 billion (18%), and
77.8 billion of MLton's 606 files' 23.8 billion, more than three compiles:
it walks each structure and value of the module language several times.
MLton compiled whole at level 2 peaks at 10.3 GB against 6.0 GB at level 1,
and stops in the elaborator under a heap limit of 5 GiB, which level 1
passes. At levels 0 and 1 it costs nothing: the elaborator keeps its
records for it only at 2.

## What a `Lambda` keeps

`LambdaLint` checks, after `translate`:

* **Scope:** every variable is used where a binder of it is in scope: a
  function's parameter, a `Let`, a `LetRec`, a `Handle`.
* **Unique stamps:** every binder's stamp is bound once in the whole
  program. Every representation after it relies on it: what a pass knows
  of a variable is kept by its stamp.
* **Code after what never returns** is checked as any other, a variable
  that nothing is bound to there being of any type.
* **`Jump`:** every `Jump` is in tail position of the scope of its `Join`,
  in the same function, with an argument of each parameter's type. Tail
  position runs through a `Let`'s body, the second of a `Seq`, both arms of
  an `If`, the body and the scope of an inner `Join`, a handler and a mark.
  Only a match makes them (*Matches*, below).
* **`LetRec`:** every right-hand side is a function.
* **`Switch`:** each arm is a value of the type switched on, once: none
  below 0 for a word, and 0 to 255 for a char.
* **Types:** it is well typed, as below.
* **What its types alone do not say** (`IrRules`, which `MidLint` shares;
  plans/correctness/linting.md, M4):
  - a constant is of its type's kind -- an `int`'s `CInt`, a `word`'s
    `CWord`, ... -- and in its range: an `int`'s 63 bits, an `Int64.int`'s
    64, a `word`'s and a `Word64.word`'s from 0, a `char`'s 8;
  - a primitive's type at a use is an instance of its description
    (`PrimTys`, which `runeisa` makes of `src/isa/prims.sml`): each type
    variable one type throughout, a type the compiler builds in itself,
    `unit` the empty tuple, and a name it does not (`option`, `order`,
    `Word32.word`) any type; the compiler's own primitives are checked by
    their own rules;
  - an exception's payload (`MkExn`) has its argument's type, by the
    constructor's stamp (`Ty.exnArgOf`): the elaborator's, or a copy's
    that the pass which copied it registered at the copy's types
    (`Ty.copyExn`: `Expand` and `Simplify` with their substitutions, `Lift`,
    `MidCanon` with its renaming), or the one `Simplify` gave it where it
    put the body of a function called once at the call's types
    (`Ty.retypeExn`), each from level 1, where a lint will look:
    `exception E of 'a` in a function is checked at `'a` in the function
    and at the types of each copy made of it;
  - the cast the compiler makes, an `open_cast` (*Functors compiled once*,
    below), is to or from a flat type (`any`, a tuple of them, `Ty.flat
    n`) and never to or from `unit`; the program's own `unsafe_cast` is anything;
  - a value of type `any` is made only by a cast and used only by one: a
    primitive that is no cast gives one only as what it takes out of what
    holds it (a `ref`, an array, a vector, a suspension: its description's
    result a type variable that a parameter has inside a type), and is
    given one only as what it puts in such a holder or in the suspension it
    updates (`thunk_self_update`), never one it compares (`poly_eq`) or
    makes of its own, nor where its description names a type
    (`IrRules.anyUse`);
  - `unreachable` takes no argument and gives any type;
  - `global_read`, the read of a global that is set again (*A `Do`*, below),
    is given a global and gives a value of its type;
  - the other primitives of the functors' code (*Functors compiled once*,
    below): `open_fits` compares two ints, `open_layout` is given an int's
    constant at a datatype and gives an int, and `functor_view` gives a
    structure's record as one each of whose slots is of the same type or an
    instance of it (`Ty.views`).

A breach is a bug of the compiler, never of the program.

### Types

`Lambda` is typed (decision D3 of the plan): the lint finds the type of
every node from its parts, and a mistake of the translation or the match
compiler shows as a node whose parts do not fit. The types are `Ty.ty`
(`lib/compiler/core/ty.sml`), made from the elaborator's once it has finished:

* **Generic and free variables:** `Gen` is a variable of a scheme; `Var` one
  no type was ever found for, equal only to itself.
* **Records** are tuples of their fields in the order of their labels.
* **Abstract types** are what they stand for: an opaque signature hides a
  type from the program, not from the compiler.
* **`ExnCon`** is the type of an exception constructor; `exn` that of an
  exception.
* **A datatype declared in a function** that names the function's type
  variables (`fun 'a f ... = let datatype t = T of 'a ...`) has them as
  parameters after its own, and every type made of it gives them as
  themselves (`Ty.extrasOf`): those its constructors name, and those of the
  datatypes they name. An instance of the function -- inlined, specialised
  -- then gives its constructors' arguments the instance's types.
* **The erased type, `any`** (`Ty.any`, `Types.anyTycon`; D12 of
  [plans/ir/mid-proposals.md](plans/ir/mid-proposals.md)): a type name of no
  constructors and no arguments, which a value is cast to where its type is
  not known and cast back from at its use (`unsafe_cast`) -- the field of a
  hidden type of one of rhc's existential constructors, the placeholder a
  cell of rhc's `letrec` holds until it is set (`()` cast to `any`, then to
  the cell's type). It is equal to itself alone, never a wildcard; Lower
  gives it no representation of its own (`RAny`), as a type name with no
  datatype, and makes an `unsafe_cast` to it no instruction, as one into a
  suspension (*Suspensions*, below): the value under another name, of its
  own representation, which every representation is held as where `any`
  is (Low's order, `x <= any`), so that the erased type costs nothing;
  Mid's text writes it `any`; and no program of SML names it. A cast to
  `unit` in its place would be lost by a representation that gives `unit`
  no storage. A structure's record needs no such type: its slots are of
  their own (*Functors compiled once*, below).
* **Shared:** a type is hash-consed ([plans/performance.md](plans/performance.md),
  M4): each node is made once, through a table, and has a number of its
  own (`Ty.id`), so that two types are equal where their numbers are
  (`Ty.equal`), and one the elaborator shares, of 2^n nodes as a tree, is
  n nodes here too. A node is seen through `Ty.view` and made by `Ty.gen`,
  `Ty.var`, `Ty.con`, `Ty.tuple`, `Ty.arrow` and `Ty.exnCon`; a node knows
  its size as a tree (`Ty.size`) and its generic variables (`Ty.gens`).
  Every walk over a type that could meet a big one is memoised on the
  numbers of its nodes (`Ty.subst`, `Ty.match`, MidCanon's renaming,
  MidText's printing), and walks one of at most `Ty.smallType` nodes as a
  tree. Simplify's key of a type is its number. Once a unit is compiled the
  types it made go from the table (`Ty.forget`, by `UnitBasis.undo`, which
  takes its names out of the others), so that a session keeps those of the
  bases it loaded alone: what outlives a unit's compile may hold none of
  them, which at the lint's level 2 is looked at wherever a type is made of
  another or compared with one. The translation of each
  top-level declaration's types still spends `--type-work`, a step for a
  node converted, a big type's shared node once
  ([plans/type-checker.md](plans/type-checker.md)).

The elaborator fills four tables as it goes (`Ty.binders`, `Ty.exnArgs`,
`Ty.datatypes`, `Ty.realizations`): the scheme of every variable, the
argument of every exception, the constructors of every datatype, and what
each opaque type stands for. A datatype's constructors are kept by tag, a
vector whose index is the tag, with whether some has no argument and some
one (which give `Lower.repOfTy`'s representation), so that a pass finds a
constructor, or those facts, without a walk of the others, and no copy of
them is kept elsewhere (big-adts D3 B); a constructor's argument is made a
type of Mid where a pass asks for it (`Ty.argOf`), all of them only by a
pass that takes the datatype whole (`Ty.consOf`). A node carries a type
only where its parts do not give it:

| Node | Carries | Checked |
|---|---|---|
| `Fn (x, t, b)` | `t`, an arrow; `x` has its domain | `b` has its codomain |
| `Inst (e, t)` | the instance a polymorphic variable is used at | `t` is an instance of `e`'s scheme (`Ty.match`) that gives each type variable fixed where the variable is bound -- one of a variable a `Fn` or a `Join` around it binds, or of a `LetRec`'s own function in its right-hand side -- as itself (plans/correctness/linting.md, M5). A forall, where it is a slot of a structure's record: the polymorphic value itself, or a less general one. For a functor's function, the names of an application (`Ty.isNames`; *Functors compiled once*, below) |
| `LetRec` | each function's type | its right-hand side has it |
| `Const`, `Con0`, `Con` | the type made | a constructor is one of the datatype's, and its argument fits |
| `Decon (tag, e)` | the constructor's tag | `e`'s datatype has it; the result is its argument |
| `ExnArg (t, e)` | the payload's type | `e` is an `exn` |
| `Prim (p, t, args)` | `p`'s type at this use | the arguments fit its domain |

A `Prim` without a type is one of the three whose type the lint works out:
`poly_eq` and `ptr_eq` (two of a type, giving `bool`) and `ref_get`. A
primitive's type is the one the Basis Library's `_prim "name" : ty` gives
it. That it agrees with the type the instruction set's description gives
it (`src/isa/prims.sml`) is checked by the `xc1` configurations of the
Basis Library suite, which compile `lib/basis` on the hosts with each
`_prim` replaced by a value of the description's type
(`bin/rune-generate host-basis`). A
`Raise` or a `Jump` never returns, and fits wherever a type is wanted. A
`Let` binds its variable at the type of what it binds; the variables of a
function, a letrec and a handler have the types their binders give them.

A dump shows each function's parameter and result types, `(fn (v1 : 'a
list) : int`, each use of a variable at an instance, `(inst g1 : int ->
int)`, and the type of each payload, `(exnarg v3 : int)`; type variables
are numbered afresh as `'a`, `'b`, ... like the program's.

### Functors compiled once

A functor is compiled once, where it is declared, to a function, and an
application is a call of it, in every mode: a whole compile, a build in
units and `--units --whole` ([plans/functors-units.md](plans/functors-units.md),
M5 to M7). The expansion (below) gives a whole program and a unit's own
applications their copies back in Mid. Until M7 a functor's body was
copied and elaborated again for each application, and the copy was what
was translated (static interpretation). The options that chose the new
way until then, `--functors=functions` and `--datatype-tags=sorted-x`, are
gone rather than kept as no-ops, since no release had them: a compile that
gives one is refused as for any option it does not know.

* **A structure's record.** A structure that reaches a functor is a value
  at run time: a tuple of its slots -- its values, its exceptions (their
  constructors), and the constructors, exceptions and primitives a value
  specification gave as values, by name; then each substructure's record, a
  record of its own, by name; at least two slots, a record of fewer padded
  with units. A constructor has no slot: tags are the datatype's, the same
  in every instance. A parameter's record holds a descriptor after its
  values for each open constructor (below).
* **Its type** (`Translate.recordTy`) is the tuple of its slots' own types:
  a polymorphic value's is a forall of its scheme, an exception's
  `Ty.exnCon`, a descriptor's `int`, a substructure's its record's. The
  foralls bind the same few variables in every record (`Types.slotTvars`,
  `Translate.polyTy`), so that records of the same slots are of one type,
  by its number (*Shared*, above). `Ty` keeps the type of each variable
  that holds a record and of each functor's function (`Ty.records`), which
  has no scheme of the elaborator's (`Ty.binders`), and a unit's basis
  writes it with them. A record made for a call has each slot made at the
  type the functor's function wants, an instance of the value's own where
  the signature asks for a less general one. One that is in reach (below)
  and whose slots are more general is taken for one of the type wanted by a
  step, `functor_view`, which `IrRules` checks slot by slot (`Ty.views`)
  and Lower makes no instruction for, since a value lies the same at every
  instance of its type. No slot of a record is cast.
* **The function** (`Elaborate.functorCode`, named `functor F`) takes the
  parameter's record and returns the body's. Its body sets a local variable
  from each slot of the parameter that the body reads (`Translate.bindUsed`,
  the rest of the body made first), then runs the body's declarations,
  which bind locals, not globals (`Elaborate.inBody`), and makes the
  result's record, a substructure that is a record in reach given as it is.
  Each call runs the body again: its exceptions and `ref`s are new (rule
  154). Simplify never puts a functor's function where it is called: that
  is the expansion's, with its budget (below).
* **An application** (`Elaborate.callCode`) is typed by the functor's
  summary alone (rule 54), the type names it made given fresh names, and its
  values and exceptions given fresh variables -- globals at the top level,
  each a definition of its own; in a body, locals, those the rest of the
  body reads -- which the call's result sets. The function is used at one
  type, its *names* (`Ty.isNames`, `Translate.functorTypes`): what each
  type name that it leaves abstract is in this application, a pair of
  tuples of arrows, the parameter's type names applied to variables
  (`Ty.Var`), each to what the argument realises it as, and the body's
  datatypes to the application's instances. The function's own type names
  the parameter's types, and no variable of a scheme: `MidLint` holds the
  argument to the function's parameter and the result to its result with
  those names made what the application says (`Ty.realise`), so that a
  record of another application's types is refused there, and a passing
  type needs no function on types in Mid. The argument's record
  is made from the argument's environment thinned to the parameter's
  signature, unless a record of the same slots is in reach: a parameter's,
  an application's result or an argument made before, in the same
  top-level declaration (`Elaborate.inReach`), which every mode compiles as
  a whole.
* **Types.** The parameter's types are abstract in the function: `Con`s of
  their names, which `Lower.repOfTy` makes `RAny` (by stamp, not by name,
  for `array`, `vector` and `ref`), and `=` at one is `poly_eq`'s walk. A
  datatype the parameter specifies is given its constructors under the
  name the body sees (`Elaborate.specDatatypes`).
* **Tags by name** (decision D4): every datatype's constructors are
  numbered by their names sorted (`Types.tagNames`), so that a
  specification and the datatype that matches it agree on every tag; but
  `nil, ::` and `LESS, EQUAL, GREATER` keep their declarations' order, by
  their names, for the VM's C (`runtime/value.h`). A datatype of more
  than 65,536 constructors numbers those with an argument first, by their
  names, then the nullary ones, by theirs (`Types.tagNamesWith`;
  docs/plans/performance/big-adts.md, D10): an object's header holds a
  tag in 16 bits, a nullary constructor's immediate below 2^30
  (`TAG_BOXED_MAX`, `TAG_IMM_MAX`), and the rule, on names and arities,
  is still a specification's. Elaboration refuses a datatype of more
  than 65,536 constructors with an argument, and binds them all the same;
  Mid's reader refuses a tag past those bounds in `con`, `decon` and
  `con0`, whatever numbered it (rhc numbers in the declaration's order);
  Lower refuses where it makes the code (`checkTags`) a tag past them, and
  a `SWITCH` of a case past its table's 1,000,000.
* **Open constructors** (D4). A constructor of a parameter's datatype may
  lie otherwise in the argument than the specification reads it: one whose
  argument is one of the parameter's abstract types is read boxed, and
  flat where the argument makes the type a tuple; and one whose argument
  is a tuple is read flat, and boxed where the argument's datatype is an
  instance of one that a functor declared with a type of its parameter's
  in that place (*Layouts*, below). Its descriptor,
  in the parameter's record, is the argument's number of fields (0 for
  boxed), worked out where the program is lowered (`open_layout` of the
  argument's datatype -- the one behind an opaque ascription's name,
  `Ty.behind` -- and the constructor's tag, `Elaborate.DescLayout`),
  from the layout the datatype has then, which the expansion may have
  given it since; `ToMid` makes or takes apart such a constructor as the
  specification reads it where the descriptor says that it lies so (the
  test is `open_fits`, a primitive of its own), and otherwise calls the
  body's functions for it (`Translate.openFuns`), which see the object
  through `Ty.flat n`, a datatype of the basis whose constructors have `n`
  fields, each of the erased type (below), since what one holds is not known
  there, by a cast of their own (`open_cast`, which Lower makes an
  `unsafe_cast`, and the lints hold to a flat side and to no unit). A polymorphic one is
  made so each way at its forall's type, a join point's parameter.
  Simplify's equality functions leave such a datatype to
  `poly_eq`. Only the constructors the body uses get the functions.
  Those functions know up to 8 fields (`Ty.maxFlat`) and 256 tags
  (`Ty.flatTags`): past them the application, or the declaration, is
  refused, but a constructor of a later tag that is read flat has no
  descriptor, and only an argument that boxes it is refused.
* **Layouts** (D5). A datatype a body declares has the layout its declared
  types give it there, a parameter's type boxed; an instance an
  application's summary names keeps it (`Ty.pinned`, `Ty.layoutOf`),
  whatever its realised types would say. `MidCanon` and a unit's Mid
  (`UnitMid`) carry the fixed layouts and the open datatypes (`Ty.openTypes`)
  with the datatypes they rename and keep.
* **The expansion** (`expand`, `Expand`; M6, decisions D1, D2 and D13)
  gives a program the copies static interpretation makes, in Mid: in a
  whole compile right after `midcanon`, in `--units --whole` right after
  the units' Mid is made one program (the same pass on the same Mid, so
  that the two give the same bytes, S42), and in a build in units on each
  unit, before it is kept for `--units --whole`, where only an application
  of a functor the unit declares is expanded (D2 A).
  - An application carries what a copy substitutes, its names (above).
    Being a type of the program, they are renamed with it by `MidCanon` and
    kept by `UnitMid`, and substituted in a copy like any other, for the
    applications inside it.
  - At an application of the top level whose function the program
    defines, the function's body is copied, its names fresh and its types
    substituted as the application says; a datatype the body declares over
    what is substituted gets a name of its own (after `MidCanon`'s,
    `MidCanon.nextTycon`), and an instance the application named is
    entered again with the constructors the copy gives it, and an
    instance an application in the body makes is the copy's own, as each
    application makes new ones; an open constructor's test (`open_fits`)
    keeps its first branch, which makes or takes the constructor apart as
    its datatype, and the join point that a polymorphic one is given to goes.
    The copy's bindings,
    groups of functions and the values its join points give the rest
    become definitions of the top level, as static interpretation's are
    (a local whose type names type variables it does not abstract over
    abstracting over them, so that an alias of it is one); what does not
    fit (a branch both of whose arms go on, a join point given a value of
    a forall's type, which no global is of) stays one definition of the
    record (`--pass-stats=expand` counts them). A definition with an application
    among its steps (a `local` block's `Do`, whose globals it sets) is
    first made definitions the same way, so that the application is one.
  - A slot read from a record whose value is known is that value, a
    polymorphic one at the types it is used at, and so is one read from a
    view of the record (`functor_view`): what substituting made
    trivial goes, in the copy and wherever the application's result is
    read. A value of the top level that is a copy's global at the same
    types gives that global its name, so that a later unit calls the
    copy's function by name.
  - The copies' applications are expanded in turn. A top-level
    application and those in its copies may copy `--functor-budget` Mid
    nodes, the sizes of the functions copied (and 64 deep); past it, an
    application stays a call (D13). The default, 1,000,000, is about
    twice the largest a program known needs (M8, measured whole with
    `--pass-stats=expand`): MLton's 606 files 508,928 (`structure Main =
    Main (...)`, 400 applications expanded), the benchmark set 29,322
    (`fxp`), the compiler 1,405. Within the budget a compile grows with
    the copies it makes, linearly; past it the copies stop. Functors
    nested `D` deep, each body applying the one below twice
    (`tests/perf/compile-funnest*`, whose `scale` lines hold the growth),
    are copied whole up to `D` = 12 (8,191 applications, 507,839 nodes),
    and from 13 on the copies stop at the budget (16,128 applications
    expanded at 13 and at 14); what grows after is the program's
    environment, whose structures nest as the applications do.
  - An instance of a body's datatype that an expanded application named
    is laid out from its realised types, unless an application left a
    call takes it; a datatype a copy declared that such an application
    takes keeps the body's layout. Either way a descriptor is the layout
    Lower gives the datatype (`open_layout`).
  - **Traces.** A copy leaves the frames its call leaves at `-O0`: what its
    declarations run is in a frame of the functor's function (`functor F`)
    called where the application is, and the body's functions keep the
    functor's names (`F.boom`) in a copy as in the function, not the
    applying structure's, so that traces are the same at every level (`make
    check-levels`; [plans/functors.md](plans/functors.md), *Names in
    traces*). A definition of the top level makes no tail call at any
    level (`Simplify`: its value is made with a continuation), so that a
    function inlined there keeps the frame of `<toplevel>`
    (`tests/lang/mod.functor.functions_trace`).
  - **Across units** (M6b). A functor marked to be inlined (`inline
    functor` in a build file; docs/build.md) has its function's Mid kept
    in its unit's basis (`MidCodec`, `UnitBasis.funcode`), and a later
    unit expands an application of it as it expands its own functors'
    (`Expand.imported`). Such a unit has a usage `inl F`, which holds
    while the body's Mid is the same.
  - **Functions across units** (functors-units M10; ir-and-optimization
    M9, D8 A). A unit's basis keeps the Mid of some of its functions as the
    expansion leaves it (`Expand.keepValues`), with the schemes of the
    unit's globals they name that nothing else types
    (`ToMid.importedSchemes`), for the units after it to copy:
    - a function marked to be inlined (`inline val` in a build file;
      docs/build.md), with the unit's functions it calls while the group is
      under 400 Mid nodes;
    - every function that only applies a primitive to its parameter
      (`Expand.primOfFunction`, which sees through a variable that only
      copies another, as a pattern with types leaves);
    - every function that takes a function -- its parameter, a
      field of it, or the parameter of a function it gives back
      (`Expand.takesFunction`) -- or that tests equality at one of its type
      variables, itself or by a function it calls at such a type
      (`Mono.testEquality`, which `mono` copies by), of no more nodes than
      `simplify` specialises (`specialiseSize`, 64), with those of the
      unit's functions it calls that are such themselves or that
      `simplify` would put in place (`inlineSize`);
    - every other function of no more than half as many nodes as those.

    In a build in units, a unit's expansion first gives the unit a copy of
    each such function that it names, through the globals that are it
    (`Expand.withInlined`; a definition that only is another global, `val
    app = app` in List, keeps naming the first), as a function of its own
    top level, its names fresh, and each use of the function one of the
    copy. The passes then do with a copy what they do with a function of the
    unit's own: `mono` copies it at the types it is used at, `simplify` puts
    it where it is called or specialises it for the function it is given, and
    `shake` takes it where nothing is left to use it (`Pass.laterNames`). A
    body the unit's own basis keeps names the original and not the copy. A
    whole compile and `--units --whole` have no copies. The unit's usage of
    the name holds while the Mid is the same (docs/units.md, *The cache*).
    A call of a function that is not copied is its worker's, as the
    function's unit's basis says it (`Workers.across`), and a global that is
    a constant is that (`Simplify.constantsBefore`).
  - **What a later unit calls.** A unit's basis says which of its globals
    are another global at the same types (`val andb = Word.andb` in a
    copy: `Expand.globalAliases`), and which are functions that apply a
    primitive to their parameter (`val length = size`:
    `Expand.primGlobals`). A later unit's expansion uses the other global
    for the first kind. It makes a call of either kind the primitive's
    application, as `Translate` does for a name bound to a primitive. In a
    whole program the expansion's own aliases do the same, and `Simplify`
    inlines the functions.

## Mid

Mid (`lib/compiler/core/mid.sml`) is the representation the optimisations will work
on: A-normal form with join points, typed in the manner of System F, its
top level a list of definitions (decision D1 of the plan).

* **Atoms:** every operand of a call, a primitive, a constructor or a
  jump is a variable, a global or a constant, and the datatype says so. A
  step (`rhs`) makes one value from atoms; `Let` names it.
* **Join points:** `Join (j, params, body, scope)` binds a label that
  `scope` jumps to, in tail position only. A `Join` of `Lambda` is one
  with its parameters: a rule of a match, with its variables, or the rest
  of a match where a rule fails, with none; the rest of an expression that
  branches, where more follows it, is one whose parameter is the value. A
  variable of a rule that the program may use at several types is a
  parameter of a forall's type, which each jump gives a value abstracted
  over its variables (`tests/lang/pat.or_polymorphic`).
* **Loops:** `JoinRec (j, params, body, scope)` is a join point whose
  body may jump to it too, a loop ([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md),
  D3, M4): its label is in scope in its body and its scope, and every
  jump to it, from either, is in tail position. No pass makes one yet;
  Mid's text writes it `(joinrec jN ((x : t) ...) body scope)`.
* **`Handle`** is a region: its body and handler are in tail position of
  it, and a jump out of the body leaves it. A call in tail position of the
  body is no tail call.
* **The top level** is a list of definitions: `Val` (a global, the value of
  an expression), `Funs` (global functions) and `Do` (an expression run for
  its effect, which sets the globals it lists). `Translate` marks the rest
  of the program after each declaration of the top level (`Lambda.Rest`),
  and `ToMid` splits it there.
* **Functions** take a list of parameters. One of other than one
  parameter (a worker, a twin) is called with an argument for each, or
  used as a value of the curried type of its parameters, a closure of that
  many (D15 C: *Calls through a closure* of [bytecode.md](bytecode.md)).
* **`Case`** tests the tag of a datatype's value: an arm for each tag it
  tests, and a default where the value has none of theirs, or none where
  the arms are every tag (decision D8 of
  [plans/language/haskell98.md](plans/language/haskell98.md)). `ToMid`
  makes one of a match's test of a variable's tag and the tests of the same
  variable in the else after it, a tag tested again left out, since the
  else of its first test is where the value has another; `Simplify`'s
  equality functions make them too. In `Simplify` a `Case` of a value whose
  tag is known -- a nullary constructor, one made in the function, or a
  variable in an arm of a `Case` of it -- is its arm; in the default of a
  `Case` of a variable the arms of its tags go from a `Case` of it there,
  and a default that is a `Case` of the same variable is the rest of the
  outer one's arms, as `Lower` once made one `Switch` of a chain of tests.
  The budgets of the passes that copy code (`Simplify`'s inlining,
  `Expand`'s copies) weigh a `Case` as the tests it stands for, three nodes
  a tag (a `ConTag`, an equality and an `If`: `Mid.weight`), so that code is
  as big to them as it was before Mid had one; `--pass-stats` counts its
  nodes. A `Case` may test an int's, a char's or a word's value too, an
  arm for each value and a default: `ToMid` makes one of `Lambda`'s
  `Switch`, a dense run of a match's constants
  ([plans/performance/big-adts.md](plans/performance/big-adts.md), M9; a
  word's, and an int's below 0, F3). Its keys are signed: a datatype's
  tags are from 0, an int's value may be below it (a unit's Mid writes
  them so, [units.md](units.md), *Codecs*).

**Positions.** A `Mark` gives the place in the source of what follows it,
and the functions it was inlined from on the way (decision D7), innermost
first: each one's name and the place it was called from in the next, or in
the function the code is in, for the last -- or no place, where it was
called in tail position and so took the place of the next, as a tail
call's frame does. The line table carries them (the frames of
[bytecode.md](bytecode.md)), so that a trace shows the frames the calls
would have left.

A function says where it is declared (`place` of `Mid.fundef`): the name in
`fun f`, the `fn` of one that has none, the name in a functor's declaration. A
constructor, a selector or a primitive given as a value, which the translation
makes a function of, is declared at the expression around it, and the
functions inside a curried one where it is. What a pass makes of a function
keeps its place -- a worker and its wrapper, a twin, a copy at types or for
the functions it is given, one lifted or taken out of another -- and one it
makes of none, a datatype's equality, has none, as has one of a front end that
knows no places. `Lower` puts a function's code before the first mark of its
body down to it (`placeOf`): a test of an argument that `workers` moved out of
a curried function's marks, which would otherwise be put down to the
declaration before the function. So a function begins on its own line in the
bytecode's line table and in an executable's `.debug_line`. A function of no
place begins where it is made, since the line table has no way to say that
code is of no position. An inlined body leaves the place behind: what it has
before its first mark is of the call's position. `positions/@functions` holds
what each pass makes of the functions of `tests/compiler/places.sml` to their
lines, and `native/exe/debug/*` the first line of every function of an
executable to declaring it.

**Types.** Mid is System F (plans/correctness/linting.md, D17, M5): every
binder says its type, and a polymorphic one the type variables it
abstracts over, or a forall (*Types another front end makes*, below);
every use of a variable gives the types it is used at, one
for each; and every type variable a type names is bound by a binder around
it -- a `Let`'s scheme over its type and its step, a function's over its
parameters, result and body, a global's over its definition. A binder
abstracts over the generic variables of its type that no binder around it
abstracts over, where the elaborator could have generalised them: a
variable of the program, a function, and a variable `ToMid` makes for a
step that is a value (a tuple, a constructor, a field or argument taken
out of one, an atom), which its uses then give as themselves. A
declaration's globals bind their variables over all of it, as a `Val`'s
do; a typed pattern binds as its pattern does (`val f : ('a -> 'a) = ...`
binds `f` to the value, not to a variable bound to it). A type variable
that no binder around a type binds -- of a value nothing generalises
(`let val [] = [] in ... end`), of an expression's type left open, or given
where a use needs no particular type (the `int` of `val (f, n) = (fn x =>
x, 1)`) -- is made `unit` there (`ToMid.ground`), which is as good a type as
any where nothing fixes it. `Lambda`'s `Inst` gives the types a use is at.

**Types another front end makes** (decision D4 of
[plans/language/haskell98.md](plans/language/haskell98.md)). `Ty` has two
forms that SML's elaborator never makes, for a front end whose types say
more: `App`, a type variable applied to types (Haskell's `m a`, in the
text `'a 'm`), whose variable stands for a type name given fewer arguments
than its datatype has parameters (`list`, of `'a list`), so that its
instance at `list` and `int` is `int list` -- or for the arrow given fewer
than two (Haskell's `(->)`, which an instance head may name: ruling 60),
in the text `(->)` and `int (->)`, so that `int 'm` at `int (->)` is `int ->
int`, the arrow given both being the function type itself (`Ty.arrowName`,
`Ty.arrowStamp`; MidLint holds it to two, as a type name to its
parameters), and for the lazy arrow `(~>)` (ruling 65), which given both is
`a susp -> b`, so that a front end whose function types take a suspension
(rhc's Core) gives it where Haskell's `(->)` is given (`Ty.lazyArrowName`); a
type variable applied matches a function type at `(~>)` where its argument
is a suspension, at `(->)` otherwise; and `Forall`, a polymorphic type (in
the text `(forall ['b] 'b -> 'b)`), which binds its own variables: the
type of a field (a dictionary's method) and, Mid's types being of rank N
(D37 (b) of [plans/language/haskell2010.md](plans/language/haskell2010.md):
Haskell's `(forall a. a -> a) -> (Int, Bool)`), of a parameter, of a
`Let`'s binder, of a join point's parameter and of a function's result,
on either side of an arrow at any depth. A forall is the same type as one
that differs from it only in the names it binds (`Ty.equal`), and a
substitution renames them where it would capture one, or where a forall it
puts under them binds one of them (`Ty.under`), so that no forall binds a
variable of one around it again. A variable used, as
a field (a tuple's component, or the argument of a constructor of one
field), as a `Let`'s step at a scheme of its own, or where a forall is
wanted (an argument, a jump's, a result, a `Let`'s step of a forall's
type), at fewer types than its binder abstracts over is its binder at its
scheme, the first variables given: a forall of the rest (at no types, of
all; a function `Lift` takes out of another is given that one's variables
first). A variable whose type is a forall is used at the forall's types,
its body at them, or at none, as the polymorphic value it is. So a
polymorphic function is put in a dictionary and taken out of one, at a
scheme, given as an argument, and used at the types it is used at; a pass
that puts what a variable is bound to in its place -- a parameter's
argument, a `Let`'s atom -- puts it at the types of each use
(`Mid.instAtom`). **Mid is impredicative**, as System F and GHC's Core
are (D1 of [plans/ir/mid-proposals.md](plans/ir/mid-proposals.md), M1,
which lifted the haskell2010 roadmap's D37 (b), predicative after Odersky
and Läufer 1996): a type variable may stand for a type with a forall in
it, so a use may be given one, and so may a type name or a type variable
applied, a field's included (`((forall ['b] 'b -> 'b) * int) list`, a
`(forall ['e] 'e -> 'e) ref`, the identity at the identity's type). The
reason the haskell2010 roadmap kept Mid predicative was the decidability
of inference, and Mid's types are checked, never inferred. No pass relies
on monotypes: a tuple with a polymorphic field is taken apart where
`Workers`, `flattenJoin` and the function of the top level `specialise`
makes of a local function take a tuple apart, its field a parameter of the
forall's type, and a function that captures a variable whose type is a
forall is lifted as another (`Lift`); a table keyed by a type's node
(Simplify's specialisations) makes at worst one copy too many for two
foralls that differ in their names alone; `Lower` takes an application as
`RAny` and a forall as its body: no type is passed. rhc gives a lazy slot
a type with a forall in it (a suspension of a function of a polytype's
argument), and calls the code of a polymorphic value that is no function
under a `Let` at a scheme, which `Simplify` never puts in place, since a
join point's parameter has no scheme (`inlineCall`'s `place`).

### What a `Mid` keeps

`MidLint` checks, after `mid`:

* **Scope:** every variable is used where its binder is in scope; every
  global used is defined, once, by a definition of the top level.
* **Unique stamps:** every binder's stamp is bound once in the program.
* **Join points:** a jump is to a join point in scope, never to one of a
  function around the jump's own, and with an argument for each parameter;
  a `JoinRec`'s label is in scope in its body as well as in its scope.
* **Types:** each expression is checked against the type its context wants
  -- the function's result, the global's type, `unit` for a `Do` -- and each
  step's type is found from its atoms, so nothing is inferred. A use of a
  variable gives as many types as its binder abstracts over, and has the
  type of its scheme at them. The step a `Val` ends with is bound at the
  `Val`'s scheme as a `Let`'s is at its own, so that it may be a field of a
  forall's type; an atom there is given a type for each variable that it
  abstracts over, since it is put where the global is named.
* **Type variables in scope** (Mid is System F, above): a type names only
  the type variables of the binders around it, and no binder binds one
  again where it is in scope. The foralls of a record bind variables of
  their own (*Functors compiled once*), never a scheme's: the `Do` that
  sets a dynamic module's slots from its record has those of their schemes
  in scope.
* **The forms of another front end** (above): a forall is the type of a
  binder -- a `Let`'s, a parameter's, a join point's -- of a function's
  result, of a field and of either side of an arrow, never of a global (a
  polymorphic one is at a scheme), a constructor, a primitive or a payload
  at its head, and binds no variable in scope or twice; a variable whose
  type is a forall is used at the forall's types or at none, and one at a
  scheme at fewer types only where a polymorphic value may be (a field,
  or where a forall is wanted); a type a use is given, or one a type
  name or a type variable applied is given, may be a forall or have one in
  it (Mid is impredicative), checked as any forall is; an application's
  head
  is a type variable, applied to as many types wherever it is; a type name
  is given no more arguments than its datatype has parameters, and as many
  where it is a value's type -- fewer only where a type is given a type
  variable or a type name. Each type once, by its node.
* **A use's type arguments, in rhc's Mid** (the haskell98 roadmap's D4 and
  M10b): a type variable stands for a value, so no use is given a type with
  `susp` at its head. MidLint does not hold this, since SML uses its
  polymorphic functions at `T susp` (R's thunk kernels; a `(T susp) ref`'s
  parameter is no polymorphic use either); Core to Mid holds its own text to
  it at lint level 2 (`CoreToMid.checking`), and `--fault=susp-type-arg` is
  its mutant (`tests/hs/core/fault-susp-type-arg.core`).
* **Calls:** a function of other than one parameter is called with an
  argument for each, or is a value of the curried type of its parameters;
  a call of an unknown function of several arguments, `App (f, [a1, ..,
  an])`, is checked against `f`'s type taken n times (`Uncurry` makes them).
* **Cases:** the value a `Case` tests is a datatype's; each arm is a
  constructor of it, once; and one with no default has an arm of every
  constructor. Or it is an int, a char or a word; each arm is a value,
  once (none below 0 for a word, and 0 to 255 for a char); and it has a
  default.
* **What its types alone do not say:** constants, primitives, exceptions'
  payloads and the casts the compiler makes, as in `Lambda` (`IrRules`;
  above). An exception's copies keep their argument's type through every
  pass that copies code, so the payload's rule holds after the first.
* **A `Do`** sets each global it lists on every way of it that returns:
  one that always raises sets none (after `simplify`, a `Do` whose
  expression raises still lists them), and a handler's way is the
  handler's alone. No definition before it sets them. A function may, or a
  `Do` after it, which that function was put in: a dynamic module's slots
  are set by the function the runtime is given, at the load and at each
  reload (`Translate`, `RuneDynamic.load`, whose argument it is a function
  of the module's record, a slot of its own type each), which `Lift` may
  take out of the `Do`.
* **A global is a constant**, which every pass may name in the place of a
  variable, read earlier or later, or share: it has one value from its
  definition on. One that is set again -- a slot of a dynamic module of a
  file (`Ty.setAgain`, which a unit's basis says of its own) -- is never
  named so: each read of it is a step, the primitive `global_read` of the
  global, which reads what `SetGlobal` writes (`Effects.ofGlobals`), made
  where the program reads it (`ToMid`). `val f = C.step` before a reload is
  the old module's, and `C.step` after it the new one's, at every level.
* **Suspensions:** no cast gives what is no suspension of a suspension, and
  where the program has a primitive of suspensions, a function `thunk_make`
  is given is named by nothing else, and `thunk_blackhole` and
  `thunk_self_update` are said by the own code of such functions alone
  (*Suspensions*, below).
* **Tags:** `ConTag` is of a datatype, never of a type with no
  constructors -- an abstract one, as a value not yet evaluated has (the
  haskell98 roadmap's D5), whose tag is a fatal on every engine.
* **Evaluated** (the haskell98 roadmap's D5): a variable whose type is a
  datatype holds a value of it, never one still to be evaluated, since
  `ConTag` and `Decon` read it as it is, a step that nothing uses may go
  (`Prims.removable`), and tier 2 trusts its representation. No lint sees
  this: it holds by types alone, a lazy value having a type that is no
  datatype (*What a front end gives Mid*, below), and across a cast it
  holds only as the front end keeps it.
* **The top level in order:** what a `Val`'s or a `Do`'s expression reads,
  outside the functions it makes, is a global a definition before it
  defines, or a function after it that it calls, a known call, which reads
  no global; read before the definition that gives it its value, a global
  is a fatal at `-O0` that a pass from `-O1` may hide, so that the levels
  disagree. Nor may a pass read one there that a call of a function read
  later (`Simplify.etaOf`).
* **Functors** (D3): a functor's function is used at one type, its names
  (*Functors compiled once*, above), and no other function is; its argument and
  its result are of its type with those names made what they say
  (`Ty.realise`), and a record is one of another type by `functor_view`
  alone. `any` is given no argument.
* **The value restriction** (D9 B of
  [plans/ir/mid-proposals.md](plans/ir/mid-proposals.md)), on what the
  front ends hand over alone -- after `mid` and after `expand`
  (`MidLint.checkHandedOver`, `MidPipeline.handedOver`), not after the
  other passes, which may make a sound scheme over what is no value: a
  `Let` or a `Val` whose scheme abstracts over a variable binds a value
  (an atom, a tuple, a field, a constructor's value or its argument, a tag,
  an exception's value, constructor or payload; a `Val`'s expression of
  such steps and functions, returning one, with no test, join point or
  raise), or one of the forms the rule sanctions, each known by its form:
  a call of an open datatype's
  constructor (`Translate.openFuns`), a function, local or global, every
  result of which is an `open_cast`'s, which only those functions make and
  the expansion's copies keep; rhc's `thunk_make`, and its `unsafe_cast` to
  a suspension; `global_read`; and a call, at the `Let`'s own variables, of the local
  function of `unit` defined just before it (rhc's polymorphic results,
  `CoreToMid.polyResult` and `polyValue`).

It keeps its tables in hash tables, and what is in scope in one table,
entered and left as it walks: stamps' being unique, which it checks, makes
that the same as a map for each scope, at about 40% of its cost
(plans/correctness/linting.md, M2). After `midcanon` it is not run again:
`MidCanon.checkRenaming` checks that what `midcanon` made is what it was
given with each name of each kind renamed by a bijection -- stamps, type
names that are not built in, type variables -- node for node, and each
datatype entered again under its new name, its constructors, layout and
openness the old one's; so it keeps what `MidLint` checked after `mid`. The
units' `Mid` that `--units --whole` concatenates is linted by `MidLint`
(`midconcat`), since a unit taken from the cache was not.

### Walking Mid

A few functions of `Mid` name every form of a step and of an expression,
with no catch-all (decision D10 of
[plans/language/haskell98.md](plans/language/haskell98.md)), and a walker
whose arms would only do what one of them does asks it instead:

* `Mid.atomsOfRhs` gives the atoms a step names, in the order it names
  them, and `Mid.typesOfRhs` the type it says beside them, which comes
  before its atoms;
* `Mid.mapRhs` gives the step with each atom mapped, and `Mid.mapRhsWith`
  with its types, its atoms and the global a `SetGlobal` sets mapped too,
  each in the order the step names them, so that a walker that numbers
  what it meets as it goes (`MidCanon.rename`) meets them in that order;
* `Mid.fold` walks an expression, giving what it is given each step, each
  atom outside a step (an `If`'s test, a `Jump`'s arguments, a `Raise`'s
  exception), each jump and each function made in the expression, whose
  body is the caller's to walk or not (a `Case`'s value is an atom
  outside a step, before its arms); `Mid.appRhs` and `Mid.existsRhs`
  give, or ask of, every step, those of the functions made there among
  them.

A walker that does more than these at some form names each form it does
not end at, rather than ending in `| _ =>`. So a form added to `rhs` or
`exp` is a match that is not exhaustive (a warning of the compile,
`elab/exhaust.sml`) in these functions and in each walker that says more of
it, and is walked as its parts say everywhere else: never taken in silence
for a step with no atoms or no effect, or for an expression with nothing
under it. What still ends in a catch-all is a peephole, which knows the
shapes it rewrites and leaves the rest as they are (`Simplify.known`,
`Lower.tagTest`); a judgement that holds of any form (`Expand.small`, for
which what is not a line of steps and `If`s is big); or a comparison of
two (`MidCanon.checkRenaming`), whose catch-all is the bug of two forms
that differ.

### Suspensions

A lazy front end -- rhc, the Haskell compiler of
[plans/language/haskell98.md](plans/language/haskell98.md) (D3, D11, D13) -- hands Mid
its lazy positions as suspensions, and Mid stays strict: a suspension is a value of a type of
its own, and forcing one is one step.

* **`susp T`** is a type the compiler builds in (`Types.suspTycon`), of one argument
  and no datatype, so that `Lower` gives it no representation (`RAny`) and every engine
  tests what a register of it holds, tier 2 too (`ms_trusts`). A program of SML has no
  such type: one compiled with `--allow-prim` names it `T _prim "susp"`, and makes and
  forces suspensions through the primitives alone.
* **The primitives** (`src/isa/prims.sml`): `thunk_make : (unit -> 'a) -> 'a susp`
  makes a suspension of a closure, `thunk_force : 'a susp -> 'a` gives its value, and a
  suspension's code says `thunk_blackhole ()` once it has read what it captured and
  `thunk_self_update v` with its value before it returns it:
  `thunk_make (fn () => let val () = thunk_blackhole () val v = BODY val () = thunk_self_update v in v end)`.
  Force is one step through every pass, never a call of a function of the library, and
  its effects are every one, so that no pass drops it or moves it across an effect
  (`Prims.removable`); `thunk_make`'s are an allocation of an object a primitive
  changes (`AllocatesMutable`, *Effects*), which no two may share.
* **What a variable whose type is no `susp` holds is evaluated**: neither a suspension
  nor what one has become. That holds by types, but across a cast (`unsafe_cast`): a
  cast into a suspension is no instruction (`Lower` gives its value another name, and
  the representation of the type it is cast from where it has none), a force of what
  `Lower` knows is no suspension -- a register of a representation, which such a cast
  left, in the function or in the one that made its closure -- is the value
  itself, and a cast of a suspension to what is none, which is a force forgotten, is
  refused (`IrRules.leavesSusp`). A value cast where `Lower` does not see the force, one
  a function is given, is forced as it is: `FORCE` jumps where it is evaluated, and
  `RegVerify` takes its way on for a test that the value is a pointer, which `ENTER`
  reads. `rune --check-casts` makes each other cast `any_check`, which stops the
  program where the value is a suspension, but one to `any`, which may hold one; without it the code is what it is with none.
* **The rules `MidLint` adds** where a program has a primitive of suspensions: a
  function `thunk_make` is given is named by nothing else, so that no copy of it, and
  no call of it, runs a suspension's code twice; and `thunk_blackhole` and
  `thunk_self_update` are said only by the own code of a function that nothing but
  `thunk_make` names (the roadmap's D57, item 2). A front end applies the primitives
  where it makes a suspension. A program of SML that binds one to a name (`val update =
  _prim "thunk_self_update" : ...`) has a function of its own that says it, which an
  application in the program makes the primitive again (`Translate`), and which is
  refused where something names it, a structure's record that holds it for one.
* **Below Mid**: `Lower` reads each value a suspension's code captured once, at its
  entry, where it is still unevaluated: after `BLACKHOLE` the collector follows none of
  its fields. What was read is a variable of the code like another, which a loop in it
  carries round. Each target makes a force `FORCE`, and where the value is an
  unevaluated suspension `ENTER` with unit; the code's two steps are `BLACKHOLE` and
  `UPDATE` ([bytecode.md](bytecode.md)). A suspension is the closure `thunk_make` was
  given, made a `K_THUNK` in place (or a copy of one that captures nothing, which may
  be shared); `UPDATE` makes it an indirection to its value (`K_IND`), which a force
  reads and the collector shortcuts. A selector (the roadmap's D17, C: Wadler's rule)
  is a suspension a pattern binding of two variables or more, or a lazy pattern of
  them, makes of each variable, whose code takes field i of the tuple of their
  components, its first capture; and one of one variable that takes it from a field
  of a value a variable holds, of a tuple or of a data type of one constructor
  (`(_, y) = p`, or `~(x, _)` matched against a variable), makes it that field's
  selector of the variable's value, which the program may evaluate elsewhere (one
  whose value the binding makes is rule (d) as before: only its variable evaluates
  that value, so no collection could give the variable its field). At the top level,
  where a selector is a CAF, Core to Mid makes one whose code takes a field of a CAF
  made before it, by its shape (`case p of K x1 ... xn -> xi`, K the one constructor
  of a data type that is no class's dictionary, or a function of the program that
  is one, as `fst` and a record's field are, applied to p), take that CAF from what
  it captures rather than from its global, which the collector does not look in,
  where the program names the CAF more than once: a top-level pattern binding's
  selectors among them. And any other suspension of that shape, as GHC's selector
  thunks are (`fst p`, a record's field of p, or such a case after the Core
  simplifier inlined them), is a selector where p is a local the suspension captures,
  neither a global nor a letrec's cell, and not a suspension a let made that this one
  alone names, which no collection could give it its field.
  `thunk_selector` marks it so (`THUNK`'s state
  `3 + i`), and the collector gives what points to it that field of the tuple once the
  tuple is evaluated, following a chain of them as far as it goes, so that a field the
  program no longer reads does not keep the tuple, and what the tuple's other fields
  hold, alive; and a force of one whose tuple is evaluated takes that field as the
  collector would, its code not run, so that what a program counts does not depend
  on where its collections fall ([runtime.md](runtime.md)). A suspension forced from inside its own code is a
  loop, and so is one that code left by a raise: `ENTER` raises the builtin exception `Loop`
  on every engine, which a program may handle, and which rhc's top level takes for an
  uncaught `NonTermination` (`<<loop>>`): status 1, the handles flushed (chapter 23;
  the roadmap's ruling 58). Haskell 98's errors end the program (the roadmap's D12),
  so no suspension is put back.
* **Forced by several fibers** ([runtime.md](runtime.md), *Fibers*; the concurrent-runtime
  roadmap's M10, D41 A and D42 a; `runtime/fiber.c`, *suspensions*), a suspension's code
  runs once, in the fiber whose force came first: `BLACKHOLE` gives it to that fiber,
  whose name its first field then has. What a second forcer sees depends on whose it is.
  Its own fiber's force of it is the loop above. Another fiber waits: it gives the
  worker away, and goes on at the `RESULT` after its `ENTER` with the value that the
  owner's `UPDATE` puts there, those that wait in the order they came. Where a raise
  takes the owner out of the suspension's code the exception goes on in the owner
  alone; the suspension is nobody's, nothing will evaluate it, and each that waited
  raises `Loop` from its `ENTER`, as each that forces it later does. (That a waiter gets the
  owner's exception instead is a rule nothing asked for: Haskell 98's errors end the
  program.) A suspension that the program was evaluating when it spawned its first
  fiber is the first fiber's. Inside a foreign callback no fiber can wait, whose C
  frames lie on the worker's stack, and a force that would is `Loop` there. Nor does one
  where its wait would close a ring, its own suspension being what the owner waits for, or
  what somebody waits for that the owner waits for: no value could come, whatever else
  runs, so the force raises `Loop` at once, and the others of the ring raise it by the
  rule of a raise, above, unless a handler inside the suspension gives it a value. (A ring
  with another wait in it, a channel's or a lock's, is not seen: where no other fiber is
  ready the run ends, `deadlock: no fiber can run`.) The claim needs no atomic
  instruction with one worker, where one fiber runs at a time and gives way only at a
  call, a jump back or a primitive: `RegVerify` refuses a suspension's code that has one
  of those before its `BLACKHOLE`. With several it is one compare-and-swap in the
  `ENTER`, and a force in a callback may wait there too ([runtime.md](runtime.md), *What
  the workers share*).
* **Lazy ML's reading** (the roadmap's D57, M26; E2's `CmX`): a suspension whose code
  says `thunk_self_update v` and never `thunk_blackhole` does not go under evaluation,
  since a lazy ML body may run again: a force of it from inside its own code runs it
  again, a raise leaves it to run again, and a body may outlive its own update -- the
  inner run updates it and returns, and the outer run goes on with its frame's closure
  an indirection, and updates it again, its value the one that stands. So `UPDATE` of a
  closure that is an indirection already writes it again; `Lower` reads what
  such code captured at its entry too, since after the inner run's update the collector
  follows the closure's first field alone; and where a function of the program says
  `UPDATE` and not `BLACKHOLE` (`Program`'s `reruns`, so never in SML's or Haskell's),
  the collector gives what points to an indirection its value neither where a frame
  runs that indirection (it is pinned, `PAD_RUNNING`, by `gc_pin_running` before each
  collection that shortcuts) nor where the value is a suspension or an indirection
  itself, looked at through its forwarding pointer (`ind_may_shortcut`: a field that
  held the outer of an `'a susp susp` must not come to hold the inner, whose force
  would run it); nor, the same way, the field of a selector's tuple that is a
  suspension or an indirection, nor any field of one that the selector reaches through
  an indirection (`gc_select`: a frame may run that, and write it again; a `FORCE`
  enters the selector there). `tests/thunks`' kernels `k_outlive`, `k_outlive_int`,
  `k_outlive_raise`, `k_outlive_three`, `outlive_nullary`, `k_nested` and `k_selected`
  hold each on every engine. Such a suspension is nobody's while its code runs, so in a program of
  several fibers each one that a fiber's frames run is marked as the fiber gives the
  worker away (held, `THUNK_HELD`), and another fiber that forces a held one waits for
  its value as above (D55): the body runs once where it does not raise. Its own fiber
  runs it again from inside, as ever, and the inner run's value is what those that wait
  get; and where a raise leaves it, the first of them that comes runs it again, and the
  others wait for that. A force that would close a ring runs it again too, as the same
  forces in one fiber do. `tests/fibers/lazy.sml`, `lazyrings.sml` and `lazyagain.sml`
  hold this. The mark names no evaluator:
  where that one is parked for good and nothing holds it, a force before the next full
  collection waits, to the deadlock's message where no other fiber runs, and one after
  it, which has freed the evaluator, runs the code again.
* **What holds it** (the roadmap's D57, M26, whose checklist of six this is):
  the pin and the shortcut's guard, by those kernels; the rules `MidLint` adds,
  above; force on both targets, `tests/ir/susp.sml` at `-O2` on the register
  target and `susp-stack.sml` at `-O0` on the stack target, each a dump of every
  stage; a program with no primitive of suspensions keeps its bytes, `susp`
  bound only where `--allow-prim` names it; and this section. The rest of
  `tests/thunks`, run by `tests/runner/thunks.sml` on every engine and tier, are
  E2's kernels under `--allow-prim` (`knot`, `chain`, `cast`, `image` with
  suspensions in a saved image, and the rest).

### Effects

What a step may do, beside making its value, is a set of effects
(ir-and-optimization M4, D5 A): of a primitive, its description's
(`Isa.effect` in `src/isa/isa.sml`: `Raises`, `ReadsHeap`, `WritesHeap`,
`Allocates`, `AllocatesMutable`, `RoundingMode`, `System`, `Atomic`,
`Switches`, which may give the worker to another fiber, ...),
which `make isa` gives the compiler as bits, with the kinds of object it reads
and writes -- refs, arrays, bytes, arrays of reals, the rounding mode,
other -- by the types of its arguments (`Prims.effectsOf`,
`Isa.readKinds`, `Isa.writeKinds`). `Allocates` is an object no
primitive changes (a tuple, a string, a vector), `AllocatesMutable` one a
primitive may (`ref_new`, `array_new`, `array_from_list`, `bytes_new`,
`reals_new`, `intinf_unpack`, `thunk_make`), which two equal steps never
share; `isa`'s check holds each to its result's type. The compiler's own
primitives have none (`unreachable` is never reached); `poly_eq` may loop,
since `equality` makes it a call of a function that may.

Of a function, a summary in a side table beside Mid, by its stamp
(`lib/compiler/core/effects.sml`, `Effects.table`), worked out over the call
graph a strongly connected component at a time, its callees' first
(Tarjan): its effects, the union of its own steps' -- a tuple, a
constructor, an exception or a closure made, a new exception's name, a
global set, a raise, a `JoinRec` (a loop) -- and its callees', where a call
of a function the program has not (a parameter, a field) is every effect;
the kinds it reads and writes; and whether it certainly returns or raises
(`term`: no loop, no call of its own component, and none of a function
that may not). What a pass may do with a call follows:
`Effects.csePure` (effects at most raising and looping: two calls of the
same arguments may be one), `shareable` (as `csePure`, and making
immutable objects, which two calls may share, R39) and `dropOk` (`term`,
and nothing but allocating and reading: a call nothing uses may go).
`simplify` makes the table of the program it is given where `cse` runs, and
it holds through its rounds, since what `simplify` makes of a function is
never less pure than the function was; `MidLint`, at level 2, works it out
again of the program each pass makes and refuses a function whose stored
summary says more than its body does (that two calls may be one where they
may not, that a call may go, that it never raises, or that it reads or
writes fewer kinds).
`lower` starts each compile with no table.

In units, a unit gives the summaries of its functions of the top level
to the units after it, in its basis beside their being known by name
(`Effects.imported`, `UnitBasis`; [units.md](units.md)): a call of one of
them is no unknown call, so that a client may share it or drop it, and the
fingerprint of the function holds its summary, so that
a client is compiled again where it changes (`tests/runner/cachefacts.sml`,
`fact-effects`). A whole program has none.

### What fibers share

A program that runs several fibers, on one worker or on more, reads and
writes what they share in two ways (the concurrent-runtime roadmap's D46):

* **Through the operations of `Atomic`**, the primitives `atomic_*`, whose
  effect is `Atomic`: each is one step, and all of them happen in one order
  that every fiber agrees on. A fiber that reads from such a cell what
  another stored there sees all that the other wrote before it, in plain
  cells too: a lock made of one guards what it is held for. (Rule 1 is the
  compiler's half of that; the machine's is a store that releases and a
  read that acquires, which every one on x86-64 does.)
* **Through a plain `ref` or array.** A read gives a value that some fiber
  wrote to that cell, whole, and of the cell's type; and nothing more is
  promised, of the order in which another fiber sees the writes to two cells
  least of all. Two fibers that each write a cell and then read the other's
  may both read what was there before. In C such a read or write is
  `obj_field`, `obj_set_field` and their kin (`SHARED_READ`, `SHARED_WRITE`,
  `runtime/value.h`), which a machine does as a plain move.

So a race never breaks the VM, and what a plain cell holds is up to the
program. A pass keeps both, and the eight rules that follow are what it owes
them. Of an atomic operation, and of a primitive that switches fibers, the
passes know what they know of one that
touches the system: `Atomic` and `Switches` are the effect bit of `System`
(`Isa.bitSystem`), it reads and writes every kind of object
(`Isa.readKinds`, `writeKinds`), and it is never `Prims.removable`.

1. **An atomic operation is never dropped, never made one with another, and
   nothing that reads or writes a mutable object is moved across it**, a
   read whose value nothing uses included: `get` twice is two reads, and
   what a pass knew of any cell before one it does not know after it. The
   effect says so to `simplify`, `shake`, `cse` and `gvn`, and to what asks
   of a function (`Effects`), whose summary holds it
   (`tests/ir/atomic*.sml`).
2. **Plain reads may be made one, forwarded and hoisted, within bounds:** none
   across an atomic operation, none past a later write of the kind, and two
   accesses of one cell, one a write, keep their order. `cse` alone does any
   of it: it makes a read the value of an earlier one until a step that may
   write the kind, an unknown call or an atomic operation among them. `gvn`
   shares no primitive that reads a mutable object, and `hoist`, which no
   level runs, moves the fields of tuples and constructors, which never
   change. A loop that waits for another fiber by reading a plain cell may
   therefore wait for ever, which is the program's mistake: it is to read an
   atomic one.
3. **A store is never removed because it writes back what was read.** After
   `val x = !a val () = b := y`, `a := x` is not nothing: another fiber may
   have written `a` between, and its write would seem to come after one that
   follows. No pass removes a store.
4. **A `ref` is made a value only where no other fiber can reach it**, which
   `refs` holds by its own condition: the ref is made in the function for one
   loop, and never leaves the two (`lib/compiler/core/refs.sml`). It is not to be
   widened to a ref that escapes. A cell of `Atomic` is a ref `ref_new` made,
   and one that an atomic operation reads is left alone, since `refs`
   knows `ref_get` and `ref_set` and no other use.
5. **What is done later, or again, reads nothing mutable.** What `uncurry`
   puts off until a function has all its arguments is values named, made or
   taken apart, casts and forces (`Uncurry` in
   `lib/compiler/core/workers.sml`); a read of a ref or of an array may not
   join them.
6. **One read of the source is one read of the machine**, where a test or a
   trusted representation rests on what was read: what tier 2 and native code
   trust of a register, they trust of the word that was loaded into it, never
   of what the cell holds when it is read again. `Lower` reads a global or a
   captured value again where it is used, which is right because those are
   written once, before any code that reads them runs; a mutable object's
   field it does not, nor what `global_read` read, which it keeps.
7. **A cell holds values of one type** from its making on, which a racing
   read gives one of. A suspension's field, its code and then its value, is
   the one place that does not keep to it, and no pass may add another.
8. **Nothing switches fibers between the setting of a result and its read**
   (`results`, *Low*): a switch is at a primitive that waits and at a poll, a
   jump back or a call, and nowhere else ([runtime.md](runtime.md), *Fibers*
   and *Turns*). This is a rule for the scheduler; a
   pass that puts a poll between the two breaks it.

**A ticket** is a value of a type of its own, `ticket T`, which the compiler
builds in as it does `susp T` (`Types.ticketTycon`; `T _prim "ticket"` with
`--allow-prim`), of one argument and no datatype, so that `Lower` gives it no
representation. It is there because `Atomic.compareAndSet` compares words,
and the value a cell held is not the word: a pass may take a real out of its
box and box it again, or a tuple apart and make it anew, and the swap would
then fail where nothing was stored. No pass sees a real or a tuple in a
ticket, so what `atomic_ticket` read goes to `atomic_swap` as it was, at
every level and in every engine (`tests/lang/basis.atomic_tickets.sml`).
`ticket_value`, which gives the value to the program, has no effect, and what
is done to that value is not done to the ticket.

### Above Mid: rhc's Core simplifier

rhc optimises its own Core before Core to Mid, from `-O1` (the haskell98
roadmap's M23, D47-D49; `lib/language/haskell/coresimplify_sig.sml`), and
Mid's passes run below it unchanged. Its passes are rhc's stages,
`core-simplify`, `core-specialise` and `core-let-case`, and at `-O2`
`core-eta`, `core-strict`, `core-cheap` and `core-simplify-2`, each through `Pass.stage` with CoreLint and HsLint's
target check after it at level 2 and asking `Pass.spend` before each rewrite.
What each keeps of Core: every binder distinct; every rewrite well typed
alone, so that the lints hold at any `--fuel`; a binding copied into a lambda
only where it is a value, so that no thunk runs twice; nothing evaluated that
was not, `case` being the only force, but for `core-cheap`'s lets (D51): a
cheap and total expression on values already evaluated, which can neither
raise nor loop, made a case (`--no-cheap-eagerness` leaves them); an
expression that a let binds and its body at once matches, matched where it
stands by `core-let-case`, and evaluated first either way; and eta only where the expression is a value already (the pedantic rule), so that
`seq` sees what it saw. A specialised copy of an overloaded function, or of a
dictionary function, is a value of the top level of its own, named
`f{T,...}`; with the whole program a value `main` does not reach goes.

### Mid as text

`MidText.show` prints a program (`--dump-after=mid`), and `MidText.parse`
reads it back (`--read-mid`), so that a pass can be tested on a small
program written by hand. The grammar is at the head of
`lib/compiler/core/midtext.sml`:

* S-expressions, with types written as in SML; a record of one field is
  `{int}`.
* Variables, globals, join points and type variables are numbered afresh in
  the order they appear (`v1`, `g1`, `j1`, `'a`, and `'_a` for a type
  variable no type was found for), but for a name the reader's `named`
  gives a stamp of (`MidText.parseWith`): a front end that compiles in units
  names another unit's global by its text, and gives its stamp there (the
  haskell98 roadmap's M21; `tests/hs/units/named.sml`). `MidText.parse`
  gives none.
* A type name is written as it is, with `/N` where two would clash; a
  datatype, or a type without constructors, that is not built in is
  declared at the head, with the arguments it takes, and the reader refuses
  a type given another number of them. `flat1` to `flat8`, which the
  functors' code sees an open constructor's object as (`Ty.flat`; *Functors
  compiled once*, above), are built in. A datatype's constructors are
  written by tag, from 0 in order, `(datatype t () (0 "A") (1 "B" : int))`,
  and the reader refuses them otherwise, since `Ty` keeps them by tag.
* A constant of the type its kind gives it is written bare; others as
  `(0w5 : word8)`.
* A type of more than `MidText.bigType` (1000) nodes as a tree is declared
  at the head as an abbreviation, `(type %N TYPE)`, after the
  abbreviations of its parts, and written `%N` where it is: a type of 2^n
  nodes as a tree, which the IR shares, is written in some n
  abbreviations (performance M4).
* Positions are written only with `--mid-roundtrip`, as `(at FILE START STOP
  FRAME ... EXP)`, where a frame is `(in "NAME" "FILE" START STOP)`, or `(in
  "NAME")` for one called in tail position; and with them where a function
  is declared, `(from FILE START STOP)` after its result's type and its
  label, which the reader takes or does without. Comments are SML's.
* A `Case` is `(case ATOM (TAG EXP) ... (else EXP))`, the default left
  out where it has none.
* A function's label (*What a front end gives Mid*, below) is written after
  its result's type, `(fn g1 ((v1 : int)) : int "fact" ...)`, so that a
  function read back keeps its name in the function table and its traces,
  and a functor's function (a label that begins `functor `) stays one.

## What a front end gives Mid

`lib/compiler/mid.build` is the compiler from Mid on, and nothing of a
front end: Mid, its lint and its text, the passes on it, `Lower`, Low and
the targets, `Emit`, the linker and the store, after `Types`, `Ty` and the
primitives they share with Rune's front end, and `Lambda` for its faults
(`Fault`). No lexer, parser, elaborator, `Translate`, `ToMid` or `Expand` is
in it, so a front end of another language that uses it alone cannot name
one: `tests/compiler/mid-client.build` is such a client, and one that
names the elaborator does not compile (`compiler/mid-client` of
`tests/runner/tools.sml`). Rune's own front end comes after it
(`frontend.build`). A build that uses the layer is a friend of the
compiler's library (`lib/compiler/library.build`) and lists a `Config` of
its own first, which `Link` names.

**What a front end hands over** is a `Mid.program` that
`MidLint.checkHandedOver` accepts: `MidLint.check`, and the value
restriction (*What a `Mid` keeps*, above); the lints are the contract's
checker, and what they do not see is said here.

| What | Rule | Checked by |
|---|---|---|
| Names | every binder's stamp from `Stamp.fresh`, bound once in the program | `MidLint` |
| Types | Mid is System F (*Mid*, above) | `MidLint` |
| Calls | a function has a parameter; one of other than one is called with an argument for each, or is a value of its parameters' curried type, and is a function of the top level: `Lower` stops at a local one at `-O0`, where no pass lifts it (`Lift` runs from `-O1`) | `MidLint`, and `Lower` for a local one |
| The top level | `Val`, `Funs` and `Do` in order; a global defined once; a `Do` lists what it sets | `MidLint`, and the VM for a global read before it is set |
| Recursion | only functions are recursive | `MidLint`, and the datatype's shape |
| Strictness | `Let` is strict and in order, and a variable of a datatype's type is evaluated: `ConTag` and `Decon` read it as it is, a step nothing uses may go (`Prims.removable`), and tier 2 trusts its representation | nothing: the types alone, by `Lower.repOfTy`, so a value not yet evaluated must have a type that is no datatype |
| `Decon` | under a test of its tag, of the only constructor, or of the rest | `LowShapes`, after `Lower` |
| Primitives | a name of `src/isa/prims.sml` at an instance of its type; not those of Rune's functors (`functor_view`, `open_cast`, `open_fits`, `open_layout`); `global_read`, of a global that is set again, which Lower makes a read kept in a register; `unreachable` (`PrimIsa.compilerOwn`), of no argument and of any result, for a branch the front end knows cannot happen, which Lower makes the raise of `Match` a failed match is, and no pass drops (`PrimIsa.compilerOwnRaises`); `eq_walk`, the runtime's walk where an equality function of `simplify` gives it a comparison whose budget ran out, checked as `poly_eq` is (`IrRules.described`) and made `poly_eq` by Lower | `IrRules` |
| The erased type | a value whose type is not known where it is is cast to `any` and back (*The erased type*, above), never to `unit` | `IrRules.anyUse` |
| Constants | a `Literal.const` (`lib/compiler/util/literal.sml`, which Lambda, Mid and Low share) of its type's kind, as `Ty.constAt` makes it for the 64-bit kinds, and in range | `IrRules.const` |
| Labels | `fundef`'s `label`, the name the function table and a trace show; none is `fn`. A label that begins `functor ` is a functor's function (`Mid.functorFun`), whose body `Expand` copies and no other pass does, and which gets no worker | none |
| Marks | a `Mark`'s place and frames, for traces; optional | none |
| Places | `fundef`'s `place`, where the function is declared (*Positions*, above); optional. Rune's `ToMid` gives every function one. Scheme's, Common Lisp's and Prolog's lowering give the place of a procedure, a function or a predicate by its line and column (`MidBuilder.placeAt`) where its source is registered (`Source.register`), which their drivers do not do: their units' stores know a source by its text, not by its path. Haskell's Core has no positions | none |

**What it declares** in the tables of `Ty` before the program is linted:
each datatype, by `Ty.bindDatatypeDirect` (as `MidText.parse` does), and a
new type name's stamp from `Types.freshTycon`. The built-in types are
`Ty.int`, `Ty.bool` and the rest, on `Types`' stamps; a front end numbers
its constructors as it likes, but `bool`, `list`, `order` and `option`,
which primitives make, are numbered as `runtime/value.h` numbers them.

**What it sets:** `Pass.whole` (a whole program or a unit), `Pass.level` and
`Pass.only` as Rune's options do, `CompilerSettings.target`, and
`Target.intBits`, which stays a global. **What it calls:**
`MidPipeline.midStage`, which makes Mid with the lint at the boundary;
`MidPipeline.lowOfMid` with its list of passes; `MidPipeline.targetStage`;
and `Emit.writeFileAs` with `MidPipeline.fingerprint ()`.

**rhc's Core**, the language above Mid of the second front end that uses
this layer ([rhc.md](rhc.md); D1 and D2 of
[plans/language/haskell98.md](plans/language/haskell98.md)), is rhc's own,
in `lib/language/haskell` and documented with that library: what it is
([CORE](lib/language/haskell/sig/CORE.md): System F with a type variable
applied, lazy `let` and `letrec`, and `case` the one place a value is
forced), its text ([CORE_TEXT](lib/language/haskell/sig/CORE_TEXT.md)),
its lint's rules ([CORE_LINT](lib/language/haskell/sig/CORE_LINT.md)), its
interpreter ([CORE_INTERP](lib/language/haskell/sig/CORE_INTERP.md)) and
its units ([CORE_UNITS](lib/language/haskell/sig/CORE_UNITS.md)). Core to
Mid ([coretomid_sig.sml](../lib/language/haskell/coretomid_sig.sml)),
which makes Mid's syntax and so is built with rhc, not with the library,
hands Mid to `MidPipeline.midStage` as a value; Mid's text is for a dump,
`--read-mid` and the lint's round trip. Its stages are `read` or
`desugar` (Core, CoreLint at every level, and its text read back at level
3) and `coretomid` (Mid, dumped as Mid's text), names `--dump-after` takes
as it takes Mid's passes'. What rhc's Mid has that SML's does not --
suspensions, `Case` from every match, a type variable applied and the
arrows as type names, a forall in a dictionary's field and, for rank-N
types, in a parameter's type -- is in *Mid* and *Suspensions* above.

## Matches

The final `Match` raise carries a `Mark` for its `case` or `fn` expression,
or the declared function location; a `Bind` raise carries the binding pattern's
location. Both compilation strategies keep that mark, so failure locations and
inlined function frames agree across optimization levels.

`MatchComp` compiles a match two ways:

* **Rule by rule** (where `--passes` leaves `trees` out, for a match of
  one rule, and where a tree would grow too big): each rule's tests in turn, each rule the scope of a
  join point without parameters that is the next rule, which a failing
  test jumps to.
* **As a decision tree** (the optional pass `trees`, from `-O0`, after
  Maranget 2008): the rules are a matrix of patterns against the values in
  hand. The first row's first pattern that tests something picks the
  value to test; the rows are split by what the test finds -- by
  constructor for a datatype, yes or no for an exception or a constant,
  none for a tuple, a record or a `ref`, whose parts become values in hand
  -- and the first row whose patterns are all wild matches. No value is
  tested twice on a way through, and where the rows name every
  constructor of a datatype the last one is what is left, untested
  (decision D14). A column is split in one walk over its rows, each
  constructor's or constant's rows found by its tag or value, the wild
  rows going into every branch
  ([plans/performance/big-adts.md](plans/performance/big-adts.md), M4); a
  column with a constant made through a function (`_overload ... via`, an
  `IntInf.int`) is split one constant at a time, by every row, since two
  such constants that differ may still be one value. A column of strings
  written as constants, where it names six or more, is split by all of
  them at once: the value is found
  by its length (`string_size`, tests of `imm_eq`, halved by `int_lt` where
  there are many lengths), then compared with each string of that length,
  or, where they are eight or more, told apart by the character at the
  place they differ most (`string_sub`), and compared with the one left;
  the rows that name none are a join point the misses jump to
  ([plans/performance.md](plans/performance.md), M5). A column of ints,
  chars or words written as constants, where it names 32 or more, is split
  by all of them at once too: the value is found among them, sorted, by
  halving with `int_lt`, `char_lt` or `word_lt` (unsigned) down to three
  tests, each of a constant (`poly_eq`) or of a dense run of 32 or more --
  as dense as `Lower` takes a `Switch`'s tags to be, from -2^30 to 2^30 - 1
  (a word's from 0), what an immediate operand holds on every host --
  which is a `Switch` of `Lambda`, a `Case` of the value in Mid and
  `SWITCHINT` (a word's: `SWITCHWORD`) in the code
  ([plans/performance/big-adts.md](plans/performance/big-adts.md), M9,
  decision D4 C; F3 the words and the runs below 0). `word`, `Word8.word`,
  `Word16.word` and `Word32.word` are words there; a word of 2^30 or more
  is a constant of its own, and a `Word64.word`'s every constant (a box past
  63 bits, which no table takes): they are found by halving only. A rule's body that several leaves reach is a `Join` whose
  parameters are its variables, so that it is not copied, and those leaves
  `Jump` to it; one that a single leaf reaches is in that leaf, its
  variables bound there, so that no chain of a join point for each rule
  reaches Simplify (big-adts D2 B). An exception's constructor may be another's under
  another name, so a row of another constructor is still tested where
  one matched.

## The optimisations of Mid

Both keep what the program does -- what it prints, how it exits, which
exception it raises first -- but may allocate less. What a primitive may do
is in its description (`src/isa/stack.sml`): one that may raise, write the
heap, call the system, save an image or make a new world is not
`Prims.removable`, and is kept where nothing uses its value. An
application is removable only where `cse` runs and its function's summary
says that it returns and changes nothing (*Effects*, above).

* **`shake`** (tree shaking): the roots are the `Do`s and every `Val` whose
  expression may do more than make its value (a call, a primitive that is
  not removable, a raise, a global set, a loop of join points, which may
  never end as the function it was made of: `tests/lang/rt.tailcall_unused-loop`);
  every global a root uses is
  reached, and every one their definitions use. The rest goes, a function of
  a group alone. The whole pass is one rewrite for `--fuel`, since a
  definition kept of those that go would use one that went. A definition is
  walked where it is reached, and made again only where it names an alias,
  so that the pass costs by what stays. Before it, a global bound to another
  -- `val foldl = foldl` in `structure List` -- is the other at every use,
  at the types the use gives it (M12), so that the passes that know a
  function of the top level know it through the alias: `List.foldl f b l` is
  then a call of the worker, which `specialise` copies for `f`. An alias of
  a function of other than one parameter, a twin `uncurry` left as a value,
  stays, and so does one of a function of one parameter where the call gives
  it more, as `uncurry` makes `f x y` of two calls: a call through it is a
  call through a closure, which the function's own name would make a known
  call of too few or too many arguments (`tests/ir/shake-nary-alias.mid`).
  In a unit, only the runs after the first take anything, and what a unit
  after it may name is a root too: what goes is what the unit made for
  itself since its names were given, the copies of other units' functions
  among it (`Pass.laterNames`; ir-and-optimization M9).

  It runs again right after `simplify` (`Shake.sweep`, the aliases as they
  are), for the functions `simplify` put where they were called, copied or
  gave a worker: a third of what `simplify` leaves of the compiler is of
  functions that nothing calls any more, most of them those the part `once`
  put in place, which every pass up to the last run would work on
  (`tests/ir/shake-swept.sml`). The run there and the walk of what is
  reached alone made the compiler's compile, from a list of files, 4.5%
  cheaper at `-O1` and 9.6% at `-O2`, and MLton's programs' 3.7% and 7.7%
  (ir-and-optimization M4), for the same code at `-O1`, but that `refs` may
  number two of its copies the other way round, and at `-O2` for as good,
  where `resimplify` no longer counts the uses in functions that nothing
  calls.
* **`lift`** (lambda lifting): a group of local functions none of which
  escapes -- each is only ever called, by name -- becomes a group of the
  top level. A call of more arguments than the function has parameters is
  a call of its result too, which none of a function of the top level is
  (*What a `Mid` keeps*), so a function called so stays. What the group
  captured it is given instead, as parameters
  before its own, and every call passes it on; what a function of another
  lifted group is given counts as captured. What it is given must abstract
  over no type variables, though its type may be a forall, which the
  parameter it is given as then has; the lifted functions abstract over the type
  variables of the functions around them that they name free -- not those
  a scheme or a function inside them binds -- and those of a lifted
  function they call, and every call gives them as themselves. No closure
  of them is made, and every call of them is a known call. First, GHC's
  rule (ir-and-optimization M1, D15 A): a local function alone in its
  group, abstracting over no type variables and made outside any
  handler's region of a function's body, each use of which is a call with
  an argument for each parameter in tail position of that body, outside
  its handlers' regions, is a join point there instead, its calls jumps to
  it. A call from a handler's region runs in that handler, which a jump
  out of the region would leave, and one from a function made inside, or
  from its own body, returns elsewhere. Its positions gain its frame, as
  an inlined function's do at a tail call, from where its calls were,
  which must be one place (`tests/ir/contify.sml`). A function that calls
  itself stays one and is lifted: `workers`, `refs` and `specialise` take
  the parameters of a function of the top level, not of a join point (a
  `JoinRec` of `imp-for`'s loop kept its ref in the heap, ir-and-optimization
  M1). `lift` runs again after `simplify`, for the local functions the
  inliner exposes, made and called in one body, which would otherwise be
  closures called through (`boyer`'s `get_rec`;
  `tests/ir/lift-again.sml`).
* **`workers`** (workers and wrappers, decision D9): a function of the top
  level with a parameter that is a tuple it only takes apart, or whose
  body only makes a function and returns it, n deep (curried), becomes a
  worker, which takes all its arguments as parameters and does what the
  function did, and a wrapper -- the function as it was, which calls the
  worker -- for its uses as a value. A functor's function stays as it is:
  it runs once an application, and its parameter may hold hundreds of
  slots with those of the records in it. A call of a flattened function calls the worker
  with the fields of that argument, which `simplify` then finds where the
  tuple was made; a call of a curried one given all its arguments, each
  partial application used once, by the next, down the same straight line,
  calls the worker, and the partial applications, which only made
  closures, go. A worker is named as its function, for traces. A field of
  a flattened parameter that is itself a tuple the function only takes
  apart, wherever it takes it, is flattened too, and so on, and a variable
  bound to the parameter or to such a field is the same
  ([plans/performance.md](plans/performance.md), M8): a function of two
  vectors of three reals takes six reals.
* **`reworkers`** (from `-O2`, on a whole program, after `valfun`;
  ir-and-optimization M8, D16 B: `flat`): `workers` again
  (`Workers.again`), on what `simplify`'s inlining and specialisation
  made, where a tuple may also go whole to the place it came in by (a
  loop that carries it), or to a place whose function the first run's
  rule gives a worker that takes it apart, or be returned whole, which
  the worker makes it again for, once, where the loop ends
  (`tests/ir/reworkers.sml`), so that a function may allocate that did not:
  what `simplify` wrote down of the functions' effects is forgotten before it
  (`tests/ir/reworkers-effects.sml`); a worker of more than 16 parameters keeps the
  first run's rule, and one that passes a tuple to a function given no
  worker (`--fuel`) is given none either. It comes after `valfun`, whose
  known calls it makes calls of workers (`tests/ir/reworkers-valfun.sml`):
  before it MLton's `md5`, whose round functions are values such as
  `val FF = XX F`, made a tuple of seven for every call, 44 times the
  bytes and 19% more of the VM's instructions, and no other program of
  MLton's or `tests/perf` ran otherwise by 0.1%. `psdes-random`'s loop carries
  its two words and makes none of its 27 GB of pairs. At `-O2`, against
  it without `reworkers`, MLton's programs but `psdes-random` ran 1.3%
  fewer instructions at tier 2 in the geometric mean (`knuth-bendix`
  32.8%, `tensor` 12.4%, `life`, `logic` and `model-elimination` 9.4%,
  `md5-s` 7.4%, `matrix-multiply` 5.5%) for 1.2% more of their compile
  and 0.7% more code, and the compiler compiled at `-O2` compiling itself
  0.9% more, for 3.2% more of the compile; `nucleic` ran 20.1% more,
  `raytrace` 7.7%, `barnes-hut` 5.6%, `vliw` 2.2%, `pidigits` 2.0% (a run
  of 45 million instructions, mostly the JIT's, R46) and `mlyacc` 1.1%,
  none for a function of more than 64 registers, which tier 2 gives no
  machine register: no program has one it did not have without
  `reworkers` (the budget of 16 parameters; with none, `nucleic` had ten,
  and lost 18.9%). Why they lose is not established. Workers again with
  the first run's rule gained 0.4%, and lost the compiler 3.1%.
* **`simplify`** (shrinking, after Appel and Jim): as many rounds over
  each definition as the level says (`MidOptions.atLevel`: two at `-O1`,
  three from `-O2`; `--rounds`), each after a census of the uses of every variable and jumps
  to every join point. A variable bound to an atom is the atom, unless it
  abstracts over type variables; a step nothing uses goes where it is
  removable; a field of a tuple, the argument or tag of a constructor made
  in the same function, and an `If` on a known bool, are known; a primitive
  of int, word or char constants is folded at the target's precision
  (`Target.t`'s `intBits`), its divisions among them (functors-units M1),
  its bit operations, shifts, conversions and `ord`, `chr` and the
  comparisons of chars too (ir-and-optimization M1), unless it would raise
  -- a division by 0, an overflow, `chr` of what is no char; a global of
  the top level bound to such a constant, or to a nullary constructor, is
  that constant where it is used after (`Int32`'s bounds and `Word32`'s
  masks; `tests/ir/fold-prims.sml`); `=` of a type whose
  values are never in the heap -- int, word, char, and a datatype whose
  constructors are all nullary -- is `imm_eq`, which compares tags and
  bits (M11); `=` of a ref or an array, or where one side is a nullary
  constructor (`l = []`), which no value in the heap equals, is `ptr_eq`,
  and `=` of strings `string_eq`, which compares lengths and bytes and
  walks nothing else ([plans/performance.md](plans/performance.md), M5); a join point nothing
  jumps to goes, and one jumped to once is put where the jump is, unless
  the jump is in a handler's region the join point is not; a `JoinRec`
  its scope never jumps to goes, and one its body never jumps to is a
  `Join`, but no other rewrite takes one: its body is put at no jump and
  its parameters are not flattened ([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md), M4); a function
  nothing uses goes, and one called once, where it is made and not from a
  function inside it, is put where the call is -- its returns jumps to a
  join point for what followed the call; a small local function is put at
  its calls as one of the top level is, as this round made it and in its
  scope alone, since a variable that it captured in the round before may be
  gone; a function that only calls
  another with its parameter is the other (eta). A join point that tests
  its one parameter, a bool, where a jump gives it a constant, becomes one
  for each branch, which those jumps go to (`andalso` and `orelse` as
  branches); one of one parameter whose body is small, where a jump gives
  it a nullary constructor, is copied there, where its tests of the tag
  then fold (a case of an inlined `compare`); a raise in a handler's
  region, in the region's own code, is a jump to the handler, made a join
  point. A jump that gives such a join point an exception made in the
  function, whose constructor decides the tests the handler starts with
  -- the exception's constructor compared with one known to be it or not:
  the same, a builtin of the same number, or another that a `NewExn` or a
  builtin made -- goes to the arm they reach, with the payload for what
  the arm takes of the exception, so that the exception is not made, nor
  its constructor tested
  ([plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md),
  M7). The arm becomes a join point the handler jumps to too, or, where
  it is a jump or a return of an atom, which cannot raise, is put at the
  jump, with the exception the jump gives where it names it (a jump to an
  outer handler, which may decide it in turn); another arm that names the
  exception, or a test not decided, leaves the jump as it is. A join
  point of a parameter that is a tuple its body only takes
  apart, where some jump gives it a tuple made there, has the tuple's
  fields as its parameters instead: each jump gives the parts, or the
  fields of what it gives, and the tuple goes
  ([plans/performance.md](plans/performance.md), M8). A tuple or a
  constructor bound to a variable that is returned at once is made in the
  return, and a join point that only returns its parameter is a return at
  each jump to it, so that what a function returns is made in its returns
  (`lower`'s results in globals, below). What a rewrite makes is added to the round's census, rather than
  a census taken again of all around it -- a use counted more than there
  is only keeps what could go. Stamps being unique, the census and what a
  round knows are tables (`IntTable`), which forget nothing, and a round
  that rewrites nothing is the last.
* **`equality`** (in `simplify`, from `-O1`;
  [plans/performance.md](plans/performance.md), M5, D7 C): `=` of a
  datatype at a type with no type variable, or of a tuple of such parts, is
  a call of a function made for that type, as MLton's poly-equal pass makes
  them: identity first, in a wrapper small enough to be put where it is
  called, then in a worker the tags, then each field by its own type --
  `imm_eq`, `ptr_eq`, `string_eq`, the function of its type, or `poly_eq`
  where the type is not known. A type whose functions may call one another
  without end (a list, a tree: `Simplify.eqLoops`, a cycle reached among
  the datatypes its workers call), or more than eight times by its shape
  (forty datatypes, each of two fields of the one before, whose values may
  be shared: `tests/lang/rt.equality_shared-types`), has a budget of steps
  (ir-and-optimization M2, the owner's word of 2026-12-21): its worker
  takes the steps left, an `int`, and gives back those left after it
  where the values are equal, `~1` where they are not, and `~2` where
  none was left, which every caller returns as it is; a step is a call of
  a worker, a pair of constructors or tuples compared. The wrapper gives
  the worker 2^20 steps (`Simplify.eqBudget`, as many as the runtime's
  walk takes before it remembers pairs), and where they run out it gives
  the whole comparison to the runtime's walk, `eq_walk` (a primitive of
  the compiler's own, `poly_eq` to Lower, which `simplify` does not make a
  call of an equality function again). So compiled code takes at most
  2^20 steps of a comparison, and past them the walk keeps what it
  promises (docs/bytecode.md): the cap of `--equality-work`, counted from
  the walk's start (a comparison that ends within its budget is not
  counted); a pair of shared values compared once, not every path of
  them; the user's interrupt read every 2^16 steps; and,
  the wrapper being put where `=` is, a failure of the walk traced there,
  as at `-O0` (`tests/lang/rt.equality_work-limit-budget`,
  `rt.equality_shared-dag-budget`, `rt.equality_interrupt-budget`;
  `tests/ir/equality-budget.sml`). The answer is the worker's
  `r >= 0` where it ended, one test, so that what follows the wrapper
  where it is put is copied once, for its identity, as before the budget.
  A type whose functions end sooner by its shape alone has no budget, and
  its worker gives a `bool`. Its cost, at `-O1` against the functions without
  it (2026-12-21): tier 2 ran `boyer` 0.30% more instructions, `life`,
  `zebra` and `matrix-multiply` the same, MLton's 37 0.02% more in the
  geometric mean (`vliw` 0.21%) and `tests/perf` the same; the compiler so
  compiled ran 0.04% more compiling itself, whose compile took 0.23% more,
  for 0.16% more code. What the budget leaves: a field compared by
  `poly_eq` inside a worker is a walk of its own, with a cap of its own;
  the VMs raise an interrupt at a call's poll inside a worker, and a
  trace of it, or of a field's walk that fails, has the functions'
  frames. A type
  of more than 256 nodes as a tree (`Simplify.eqBound`) has no function,
  and its `=` is `poly_eq`: a datatype whose constructor takes it at a
  bigger type, a non-uniform one, has a new type at each level, and
  functions made for each would never end (`tests/lang/rt.equality_nonuniform`),
  and a tuple of two of a tuple of two, and so on, has as many fields as
  the tree (`tests/lang/rt.equality_shared-types`).
* **`cse`** (in `simplify`, from `-O1`; ir-and-optimization M4, D10 B): as `simplify` walks a
  definition in its first round it keeps what each step made, and a step
  that made the same value as one before it -- the same operation on the
  same atoms, at the same types -- is that step's variable
  (`lib/compiler/core/cse.sml`); the rounds after the first found a little
  more for as much again of the compile (*Levels*). Of a step's kind: a
  field, a tag, an exception's parts, a tuple, a constructor, a primitive
  whose effects are at most raising and making immutable objects, and a
  call of a function whose summary says as much (`shareable`), each
  shared where the walk has the first in scope,
  never into a function made inside (whose closure would capture it), and
  no call in a `Do`, which may run before a global its callee reads is
  set; a read of a mutable object, by the kinds it reads, shared until a
  step that may write one of those kinds -- a primitive by its
  description, a call by its summary, an unknown call any -- and forgotten
  at the start of a join point's body, a loop's and a handler, by what may
  run before them (every kind where that is more than 48 steps, so that the
  walk is not the square of a function's size). Two equal immutable
  objects so made are one, which `Runtime.same` allows (R39). A call whose
  value nothing uses goes where its summary says `dropOk`. A step is a key
  of integers (`Cse.key`: its operation with its field, its type and its
  first two atoms, and a list of the rest, empty for most; a variable or a
  global by its stamp, another atom by its kind and what tells it from
  others, a small number or a character by its value, another constant by
  its text's number, a type by its id) in a hash table (`Cse.table`, its
  hash worked out once in the machine's word), each key to the variables
  that made it, innermost first, which the walk adds to as it enters a step's scope and takes from
  as it leaves; a read is seen while no kind it reads has been written
  since it was made, by the time of each kind's last write (`Cse.fresh`).
  A primitive's facts are found once a name (`Effects.primFacts`)
  (`tests/ir/cse.sml`, and what it refuses, `tests/ir/cse-refused.sml`).
* **`concat`** (in `simplify`, from `-O1`; ir-and-optimization M6, D19 A):
  a chain of `^` makes its string at once, by the primitives
  `string_concat3` and `string_concat4` (more than four strings four at a
  time, from the left), not a string for each `^`: a `string_concat` whose
  string the step after it uses and nothing else does, that step a
  `string_concat` too, and at the same place of the source
  (`Simplify.chain`). So the program sees what it saw: a call or a
  primitive that stands between two `^` stays between them, whatever it
  does, and a `Size`, of a string the heap cannot hold, has the trace it
  had -- but for a program so near its heap's limit that a string not made
  leaves room for one more (`tests/ir/concat.sml`, and what it leaves,
  `tests/ir/concat-refused.sml`).
* **`refs`** ([plans/performance.md](plans/performance.md), M8): a
  parameter of a function of the top level that is a ref the function only
  reads and sets, and gives on as it is to its own calls of itself in tail
  position -- a loop's counter -- is its value in a copy of the function: a
  read is the value it holds there, a set the value from there on, a join
  point is given it as a parameter, and the call of itself gives what it
  holds then. A call that gives such parameters refs made for it alone --
  made in its function, not in a function inside, and used by that call
  only -- calls the copy for those parameters with what each was made of,
  and the refs are not made; the copies' own calls are rewritten so in
  turn. The body of a loop of join points runs again after what it called
  set a ref, so in it no ref made before it is as it was made
  (`tests/ir/refs-loop.mid`). A ref used under a handler is left, since a raise would leave its
  value where the handler cannot see it.
* **`uncurry`** (eval/apply proper, the haskell98 roadmap's D15 C, from
  `-O1`): a curried function -- one that makes a function and returns it,
  n deep, with nothing between but steps that may be done later and again
  -- gets a twin of all n levels' parameters (or, where its innermost
  body calls a worker of the top level with them all, in order, that
  worker), and its uses as a value become the twin's, a closure of n
  parameters; calls through a closure in a row, each applying what
  the last gave, at once, become one call of them all, eight at most. A
  force of a suspension between the levels is such a step for a call of
  every argument alone: the twin of a function with one is called where a
  call gives it them all, and the function as a value stays as it is, since
  a partial application that forced later would raise later, or never
  (`tests/ir/force-late.mid`). A frame of the twin has the name of the
  innermost function, and calls in a row are one only where they are at one
  place of the source, so that a trace says what it says at `-O0`
  (`tests/lang/rt.trace_curried`). A closure given to `thunk_make`, a foreign callback or the runtime stays
  one of one parameter. How the engines call through such a closure is
  *Calls through a closure* of [bytecode.md](bytecode.md)
  (`tests/ir/uncurry.sml`, `tests/ir/uncurry-worker.mid`).
* **`inline`** (in `simplify`, M10): a call of a function of the top level
  of no more than the level's inline size (`inlineSize`: 12 nodes at
  `-O1`, *The optimisation levels*) that does not call itself, and does
  not always raise -- a call on the way to an error costs nothing worth
  saving -- is its body, copied at the types of the call, within a budget
  of growth of each definition of the level's part of its own size
  (`growth`: about its own size at `-O1`). Inline-once (the part `once`,
  from `-O1`): a function of the top level named once, by a call, is put
  there whatever its size, and what is left of it goes (`shake`, again).
  So is a member of a group named once, by a call, of no more than four
  times the inline size, that does not name itself, where the call is
  from outside the group or it names no other member (ir-and-optimization
  M1, D12 B; `tests/ir/once-group.sml`), and so is a copy `specialise`
  made, named so once, by a call from another copy made with it: the
  lambda a function was copied for, called from the copy
  (`psdes-random`'s round; `tests/ir/once-copy.sml`). Not where the call
  gives it a parameter of the function around it to call, and each of the
  two is small enough for `fspec` to copy for the functions it is given but
  not the two together: it stays a function, for a copy of the one around
  it to call a copy of it (`Simplify.leftToCopies`; `tensor`'s `map2`;
  `tests/ir/once-copies.sml`). A call whose value
  goes on becomes a join point for what follows, which the body's returns
  jump to. The body's positions gain a frame of the function (see
  *Positions*): none where the call was in tail position and not in a
  handler's region -- a tail call -- and the place of the call elsewhere,
  where the calls in tail position of the body are then marked as made
  from that place, since their frames would have taken the place of the
  function's. Bodies are taken as they are once simplified, where the
  definition came first; a function that is small once simplified may be
  put where it is called too, whatever it was before (M8: a worker's body
  shrinks by the copies of its parameters).
  A function that makes functions and returns them, alone or in a tuple
  -- a record of closures made at each call -- may be of twice the inline size (M8):
  put where it is called, the functions it makes are known there. So may a
  function that calls one of its parameters, at a call that gives a local
  function for it, whose closure is made for that call: there its calls of
  the parameter are known ones, mostly put in place in turn, and the
  closure goes (M22: `Vector.tabulate`, of 17 nodes, given a function of
  the vector it reverses, had MLton's `vector-rev` run twice the
  instructions; `tests/ir/inline-given.sml`, and one that only gives its
  parameter on, which stays a call). A local
  function
  small enough is put where it is called too, in the scope of its `Fun`,
  where what it names is in scope (M12). On a whole program (`Pass.whole`),
  a function of the top level that calls itself only in tail position, at
  no handler's depth, with an argument for each parameter and at its own
  types, and is called once from outside itself, is put at that call as a
  loop: a `JoinRec` whose calls of itself are jumps to it, entered with
  the call's arguments, its returns, where the call's value goes on, given
  to a join point for what follows
  ([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md), M5, rule A). It
  stays a function where it has a `ref` parameter (`refs` gives a
  function's copy the values), a static parameter of function type, there
  before it is simplified or after
  (`specialise` copies a function, not a join point: MLton's `peek` would
  allocate 1.28 GB, not 1,128 bytes), where its call is in a function
  small enough to be put where it is called (it may be put elsewhere as it
  was, calling the loop, which would stay beside its copy) or in a
  definition of the top level (code the JIT enters mid-way: `tests/perf`'s
  `real_nbody` ran in 27% more instructions at tier 2 without this
  guard), and where its result is of a datatype a constructor of which has
  an argument and its call is no tail call (`lower`'s results in globals
  return such a value from a call, not to a join point's parameter, which
  is made). Two guards more are for tier 2, whose code for the function a
  loop was put in is the larger (`vliw`'s 16% more bytes): it stays a
  function where it has no parameter of type `real` (MLton's `mandelbrot`,
  whose loops carry reals, ran in 35% fewer instructions at tier 2; the
  loops without one saved at most 0.24% there and cost `tensor`,
  `fft-realarray` and `mlyacc` 1.7 to 3.6% more), and where its parameters
  and its caller's that are no real are more than four, tier 2's six
  general registers less two (`vliw` 1.6% more, `barnes-hut` 0.96%).
  Those two were set on the 41 MLton programs by which they were then
  judged: of those, rule A changes only `mandelbrot`, `nucleic` and
  `simple`, each to fewer instructions, and none of the compiler's own
  loops passes them, so the compiler is made as it was before M5.
  `--pass-stats=loopify` says what was put where and what was left, by
  why. These are rule A's guards at `--loopify=auto`, the default; `on`
  keeps only that of a static parameter of function type, and `off` puts
  no loop anywhere (*The optional optimisations' settings*, above).
* **`specialise`** (in `simplify`, M10): a function of the top level of no
  more than the level's nodes (`specialiseSize`: 64 at `-O1`, *The
  optimisation levels*) that calls itself, each time passing some parameters
  of function type on unchanged, is copied for a call that gives those
  functions of the top level, at types with no type variable of a scheme:
  in the copy they are known, so their calls are known calls, or inlined
  (item 6 of [plans/performance.md](plans/performance.md)). One copy for
  each function, types and functions given, made where the first such call
  is, simplified after the definition it is in and put before it. A local
  function given, alone in its group, of closed types, that does not name
  itself, where the copy only calls it, is given too (M8): its code becomes
  a function of the top level of what it captured and its parameter, the
  copy calls that, given what it captured as parameters after its own, and
  the call gives them, so that the closure is not made, where neither of
  the two has more parameters than the target's most (`Target.maxArgs`;
  `tests/lang/rt.closure_many-captures`); a copy is another's where the
  functions given and what they capture are the same
  (`tests/lang/rt.closure_capture-again`). Such copies are
  made two deep at most, since two functions that give each other local
  functions of their own would make copies for ever. A copy may give such
  a function on, to a function that may be copied for it in turn and only
  calls it: there it is a local function again, of one line that calls
  the code made of it, which the copy made from the copy takes, whatever
  the budget, so that the copy never makes a closure the call did not. From a copy, a function that does not call
  itself is copied too, for all its parameters of function type (M8: the
  loop of MLton's `peek` calls a function with the closures it was given,
  and takes apart what it returns). A copy for local functions grows the
  definition the call is in, within the budget of `inline`; a call that
  finds its copy made already costs nothing. A function that calls itself
  at other types than its own (polymorphic recursion, which Mid may have
  and no SML source makes) has no parameter that is static, since no copy
  of it would close, and a copy's call of the function is a call of the
  copy only at the copy's types (`tests/ir/hs-nest-static`).
* **`fspec`** (a part of `simplify`, from `-O1`; ir-and-optimization M3,
  D13 B): `specialise` of a function that does not call itself, for a
  call from outside a copy that gives it functions of the top level at
  closed types -- all its parameters of function type, as from a copy.
  Not for the local functions a call gives it, which only a copy is
  copied for: Simplify's comment of before recorded copies of every small
  function for the local functions it is given as growing the compiler by
  4% and making it slower, and those for functions of the top level grow
  it by 3.1% (E8: 3.4%; `tests/ir/fspec.sml`: `md5`'s `XX F`, the call of
  its function argument known in the copy and put in place). In a chain
  of copies, each made in the one before (a copy of `specialise` in the
  chain of the function it is made in), `fspec` copies no function at
  other types than the chain copied it at: functions that call each other
  at growing types (polymorphic recursion) give each copy a call at types
  no copy was made for, which went on for ever (`tests/ir/hs-nest2.mid`);
  at the same types the functions given, of the top level, are finitely
  many. The compiler, `tests/perf` and 43 of MLton's 44 programs are the
  same bytes with the bound as without it at `-O1` and `-O2`; `nucleic`
  is 84 bytes longer at `-O1`, in 0.02% more instructions at tier 2.
* **`mono`** (selective monomorphisation, from `-O1`, before `workers`
  and `simplify`; ir-and-optimization M3, D13 B, E8's `eqho`;
  `lib/compiler/core/mono.sml`): a polymorphic definition of the top
  level that tests `=` at one of its type variables, or uses one that
  does at a type that names one of its own, or a function with a
  parameter of a function type, is copied at the closed types it is used
  at -- types that name no type variable of a scheme -- and each such use
  is a use of its copy, one copy for each definition and types; the
  copies' bodies are rewritten so in turn, so that what a copy uses at its
  own types is a copy too. In the copies `equality` sees the type of an
  `=` (`life`'s, at `int * int`) and `specialise` the closed types it
  copies a function at (`zebra`'s `List.find` and the predicates given
  it). Only those are copied, not every polymorphic definition as MLton
  does: one copy at a type is shared by uses that give it different local
  functions, which `simplify` had put in place apart (E8: `count-graphs`
  13.5% slower). A definition is copied at most `copyBudget` percent of
  the times it is used before the pass (*The optional optimisations'
  settings*), and the copies together add at most the program's size, or
  1,024 nodes: a function on a nest of pairs, which rhc's polymorphic
  recursion makes, is used at ever larger pairs (`tests/ir/hs-nest-eq.mid`). A use past the
  budget stays a use of the polymorphic definition
  (`tests/ir/mono-budget.sml`). Copies of a function are put in its group,
  where the members that call it at their types find them, and of a value
  after it; nothing is removed, so that a later unit may name the
  original ([units.md](units.md)), and `shake` removes it where nothing is left to use
  it (`tests/ir/mono-eq.sml`, `tests/ir/mono-ho.sml`).
* **`valfun`** (from `-O2`, after `lift`'s second run; ir-and-optimization
  M3, D2 A): a global whose value is a function of the top level, at
  types -- `val FF = XX F` once `inline` has put `XX`'s outer function in
  its place and `lift` has made the function that leaves a function of the
  top level -- is that function where it is used, at the types the use
  gives it, so that its calls are known calls (`md5`'s 64 calls of `FF`
  to `II`). It is `shake`'s rule for aliases at the point where they are
  made, and like it leaves an alias of a function of other than one
  parameter, and one in a call of other than one argument, which would
  become a known call of too few or too many arguments; it follows only
  the program's own functions, which is all `--units` shows it the
  parameters of (`tests/ir/valfun.sml`, `tests/ir/valfun-nary-call.mid`).
  From `-O2`, where `resimplify` follows it: at `-O1` a known call of `FF`
  ran no faster than the call through the global (MLton's programs 0.01%
  fewer instructions at tier 2 in the geometric mean, for 0.1% more of their
  compile), at `-O2` what `resimplify` makes of them ran `tyan` 7.8% fewer
  (0.2% in the mean).
* **`resimplify`** (from `-O2`; ir-and-optimization M3): `simplify` once
  more, after `valfun`, for what `mono`'s copies, `fspec`'s and `valfun`'s
  known calls leave it: a copy small enough to put in place, the call of a
  parameter that a known call made a known function's, an `=` at the
  types a copy closed. Against `-O1` without it, `life` ran 18.0% fewer
  instructions at tier 2, `peek` 15.6%, `model-elimination` 7.8%, `tyan`
  7.6% and `zebra` 3.6%, and `pidigits` 4.4% more: its VM count fell
  5.8%, and its code, 9.0% larger for what was put in place, ran slower
  at tier 2 [inferred: the larger functions it compiles]. Once, not to a
  fixpoint: a second run took `model-elimination`'s code 8.9% smaller
  and its run 0.3% shorter for 17.2% more of its compile, nothing else
  of the six programs it serves most moved, and the compiler's compile
  of itself grew by twice as much (*The optimisation levels*).

## Low

Low (`lib/compiler/backend/low.sml`) is what the targets are made from: each
function is blocks with parameters in SSA form (decision D2), and what Mid
leaves implicit is explicit.

* **Closures:** `Lower` converts them as it goes. A function captures the
  variables free in the code it makes of it -- not those of a tag tested
  again in a match, which no `Case` has an arm of (*Mid*) -- in the order
  of their stamps, less
  itself, which it reads as `Self`; captured values are read with `Env i`,
  each of the representation that it has in the function which makes the
  closure (`Lower.capturedReps`), as `RegVerify` holds the closure's slot to.
  The functions of a group capture each other, and those not made yet are
  set after (`SetEnv`): flat closures.
* **Constructors** (`Rep`, `lib/compiler/backend/rep.sml`, M11): one whose declared
  argument is a tuple of two or more is one object of those fields, its
  tag in the header -- `Con` of the fields, and `Field (tag, i, v)` to take
  field `i` -- and one of any other argument boxes it, `Con` of one and
  `Decon`. The choice is the datatype's, the same at every type it is used
  at, so every use of a constructor agrees; a list's `::` is of two fields,
  as the C of the VM makes and walks it. Mid's `Decon` says the datatype it
  takes apart, so that `Lower` can ask. What is made only to be taken apart
  is not made: a tuple used once, by a constructor made of its fields or a
  field taken of it, is its parts; the argument of such a constructor,
  each of whose uses in its function takes a field, is its fields; and a
  use that needs either whole makes it there -- the argument whole is then
  a copy. The parts are variables of the function that binds the tuple: a
  function that captures it is given it whole, made where its closure is,
  and takes it apart.
* **Blocks:** a join point of Mid is a block whose parameters are the join
  point's, each of its type's representation, as a loop head's are
  ([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md), M3); an `If`
  two blocks; a `Case` an `IfTag` for each arm, each in the else of the
  one before, but that three arms or more -- from the
  first, or from one after it -- are one `Switch` where the highest of
  their tags is no more than about four times their number; from 32 arms,
  one where it is no more than about eight times (its holes the
  default's), and else a halving on the tag (`ConTag`, `int_lt`) down to
  four tested in turn, the default one block the misses go to
  ([plans/performance/big-adts.md](plans/performance/big-adts.md), M9,
  decision D5 B). A `Case` with
  no default is where the value has its last arm's tag, where the others
  are not. An `IfTag` and a `Switch` say what the value's datatype has
  (`Low.constructors`: which constructors are constants, and how many are
  and how many are objects) where the value's type names it
  (`Lower.tested`), by which native code leaves out what the datatype
  answers ([native.md](native.md), *Tests of constructors*): a captured
  value's type is the one its closure's maker knows, and a part of a sum
  that holds more than one type (`defAny`), and a global, has its binder's.
  None is said of a value tested to build a sum's parts again, nor of a
  datatype of constants alone, whose values are immediates whatever is
  asked. In Low's text `c` stands after a constant's tag, and the line
  ends with the two numbers: `iftag v1 0c b1 b2 (1c, 1)` tests a list for
  `nil`. A `Case` of an int, a char or a word (its variable's type, as
  `Lower` meets its binder, or a global's) is a `SwitchInt` (a word's: a
  `SwitchWord`) where three values or more span less than about four times
  their number from the lowest, from -2^30 (a char's and a word's from 0)
  to 2^30 - 1, else a test of each value in turn (`imm_eq`).
  Every edge goes forward in the order of the blocks, but the jumps back
  to a loop's head: a function that calls itself in tail position, where
  no handler is pushed, is a loop -- its entry jumps to a head block whose
  parameters are the function's, and each such call jumps back to the
  head; and a `JoinRec` is a loop whose head is a block after its scope's
  blocks and before its body's ([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md),
  M4). The head's parameters are the `JoinRec`'s, each of its type's
  representation, and then what its body reads of the variables the
  function binds before it -- a variable, or what stands for a value not
  made (*Constructors*, above; *Results in globals*, below): a tuple's
  parts, the constructed value whose fields are taken, a call's tag and
  globals read -- each of the representation of what it carries, so that
  nothing else the loop reads lives across a jump back; a jump to it,
  forward or back, passes those too. A captured value, a global and the
  function itself are read again where they are used.
* **Handlers:** a `Handle` is a `Push` of the handler's block, the blocks of
  its region, and that block, whose one parameter is the exception; a jump
  or a return out of a region pops what it leaves, and a call in tail
  position of a region is no tail call.
* **Copies:** a variable Mid binds to another is the other, and one bound
  to a constant, a global or a captured value is read again where it is
  used.
* **What nothing reads:** a constant, unit, a nullary constructor, a
  global or the running closure whose variable nothing reads -- a part of
  a tuple that is not made, the unit a definition of the top level ends
  in -- is left out (`Low.reads`, `Lower.resolve`), and so is a parameter
  of a block that nothing reads, with what the jumps to it give it: a
  payload no handler takes, or a loop's parameter that only its own jump
  back reads. A handler's block keeps its one parameter, a function each
  captured value it takes from its closure (*What a `Low` keeps*), and
  with `-g` every variable stays, for the debugger. So the targets agree:
  the stack target gives a constant where it is used and so never made one
  nothing reads, which the register target did, a string an object of the
  program's constants ([plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md),
  M7; `tests/ir/lower-unread.mid`).
* **Known calls:** a call of a function of the top level is `CallK` (and
  `TailCallK`), by the function's id, with an argument for each of its
  parameters and no closure: such a function captures nothing and names
  itself as its global. A function has a list of parameters; one of other
  than one parameter is called so, or made a closure of that many
  parameters (`CLOSUREN`, `ARITY`).
* **Calls through a closure:** of one argument, `Call` (and `TailCall`); of
  several, `CallN` (and `TailCallN`), which test the closure's parameters
  (D15 C).
* **Results in globals** (the optional pass `results`, from `-O1`, for the
  whole program and not where the debugger reads it;
  [plans/performance.md](plans/performance.md), M8): a function of the top
  level never used as a value, each of whose returns is a tuple made there
  or a tail call of another such function of as many fields, every call of
  which only takes its fields, returns the first field and sets a global
  to each of the others some call takes -- the same globals for every such
  function of as many fields -- which the call reads at once (`Slot`, an
  operation of Low that is read where it is, never again where it is
  used): the tuple is not made. Likewise a function of a datatype each of
  whose returns is a constructor made there or a tail call of another such
  function of the datatype, most of whose calls only ask the constructor
  (`ConTag`, `ptr_eq` with a nullary one) and take its argument (below): it
  returns the constructor's tag as a nullary constructor's, and the
  argument, or its fields, in the datatype's globals, which the program
  sets to () before anything runs, since a call reads them whatever the
  constructor. On the register target the values after the first go
  through the return area of the worker that runs them instead, and no global
  ([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md), D6 and M6;
  [bytecode.md](bytecode.md), *Calls*): such a function returns them with
  the first (`ReturnN`), and only those some call reads -- of a tuple,
  the fields some call of a function of as many fields takes, at places
  1 up in the order of the fields;
  of a datatype, the first fields of the constructor's argument, as many
  as the most any call of a function of the datatype takes -- and a call
  reads place i at once (`Extra i`), as it reads a global. A return that
  fills no place is a `Return`, and a call in tail position inside a
  handler a call and a `Return` of its value, as with globals: the
  places its callee filled are still there when the caller reads them.
  A tuple of more than 16 fields, or a datatype of more than 15 globals,
  is not returned so, on either target, so that the two choose the same
  functions and a program allocates the same on both VMs.
  A constructor that boxes its argument, where every return of it, from
  the function and from those its tail calls join it to, makes there a
  tuple of k fields (`SOME (x, rest)`), is returned as the tuple's fields,
  in k globals or places after the tag, neither the box nor the tuple
  made: the datatype's globals are as many as the most any of its
  functions fills. A call that takes the argument apart reads the fields,
  and makes the tuple only where it uses it whole -- but none is returned
  so where more than a quarter of the calls that take the argument apart
  use the tuple whole (NEST and its guard,
  [plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md),
  M8). A call that needs the value whole, that does more with it than ask
  the constructor and take the argument, makes it after the call from the
  tag and every global or place the function fills: a test of the tag,
  the constructor made in each arm, and a block after them whose
  parameter it is (REBUILD); a function that returns otherwise and calls
  one in tail position makes that tail call such a call, and returns the
  value so made (UQ). A function more than a quarter of whose calls make
  the value so, those tail calls among them, is not returned so, nor is
  one that calls it in tail position and would return as it does, nor one
  called in tail position from a definition of the top level (UQ with
  REBUILD, M8).
* **Fields that change** (ir-and-optimization M4, D3 A): an object
  `Lower` makes says which of its fields may change by how they are
  read -- `Select`, `Field`, `Decon`, the parts of an exception and `Env`
  read fields no step changes once the object runs (`Low.fixedRead`;
  `SetEnv` fills a closure before its code runs), and a ref's, an array's
  and a string's go through primitives, whose effects say so.
* **Value numbering** (the stage `gvn`, from `-O1`, `--passes` naming it a
  part of `lower`; M4, D10 B; `lib/compiler/backend/gvn.sml`): what `Lower`
  makes again where a value is used, and Mid's `cse` cannot see, is the
  variable of the same operation on the same variables, at the same
  representation, that a block dominating it made, and its definition goes:
  a field, a tag, an exception's constructor, a captured value, the running
  closure and a primitive whose effects are at most raising, along
  dominators; a constant and unit along dominators but never past a call
  (where tier 2 would keep it in a frame's slot and load it again, where it
  now folds it into the instruction that uses it), and in a loop, in every
  block its head dominates, within the block alone, since one shared held a
  register through every turn (`tests/ir/gvn-loop.sml`); what is made of two
  equal constants is shared all the same, and a constant that this leaves
  unread goes; a global or a result's slot within a block, up to a call or a
  `SetGlobal`. Not a nullary constructor, nor an exception's payload, which
  a match that falls through takes again at another constructor's type
  (`tests/ir/gvn-payload.sml`), nor a cast (`unsafe_cast`): two of other
  datatypes may be the same bits, but each variable keeps its type, which
  `LowShapes` holds its uses to. The dominators are those of the blocks with
  a root above the entry and every handler's block, worked out in the
  blocks' order (Cooper, Harvey and Kennedy); nothing is known at a loop's
  head, since only its parameters live across the jump back. A constant is
  shared where it is a small number or a character, not a load from the
  constants' table. A key is integers in `cse`'s table (`Cse.table`), a
  variable whose definition went has no representation, and a function none
  of whose definitions goes is left as it was; what results in globals keep
  (below) holds after it, checked again from level 1 (`tests/ir/gvn.sml`).

* **Reads before a loop** (the stage `hoist`, on request alone: *Passes
  that no level runs*; M5, R58; `lib/compiler/backend/hoist.sml`): what a
  function's own loop -- its calls of itself in tail position, jumps back
  to the block after the entry -- reads each time round of a parameter
  that every jump back gives as it was is read once, in the entry, and is
  a parameter of the loop's head then, which each jump back gives on
  (`LowLint`, *Loops* below); so is a field of a field so read; and the
  parameter goes where nothing but the jumps back read it still. Only what
  the entry may read whatever the loop does first moves: a tuple's field,
  and that of a constructor whose datatype has no other, which is a value
  whose tag the function never asks (`LowShapes`: a field of one of
  several is read where a test has said which). And only what every way
  to a jump back goes through: where the first time round is sure to come;
  or, for two reads at least, where every way after goes round again or
  raises, since a loop that ends at once would not have come there. What a loop inside this one reads is a parameter of that loop's
  head (`Lower`), and stays (`tests/ir/hoist.sml`, and what it leaves,
  `tests/ir/hoist-refused.sml`; `tests/lang/rt.tailcall_fields.sml` runs
  such loops).

### What a `Low` keeps

After every `lower`, at level 0, always on (*Levels*), `LowLint.results` checks what results
in globals keep, from what `Lower` says of which functions return so
(`Pipeline.lowered`): a read of such a global (`Slot`) follows, in its
block, a known call of a function that leaves its results there, with
only other such reads and positions between; a function of n fields
returns, in each block, what the block's last call gave, a call of
another of n, or a value after which it has set, since that call, each
global of its fields that some call reads; and it calls in tail position
only another of n, never through a closure. Where they go through the
return area, a read of a place (`Extra i`) follows such a call, with
only positions and reads of lower places between, and reads a place the
callee fills; the function returns, in each block, every place it fills
with its first value (`ReturnN`; of a datatype, at most as many), what
the block's last call gave, or, where it fills none, one value; and a
`Slot` or a `ReturnN` elsewhere is refused, as an `Extra` is where
results go through globals. It costs 0.1 to 0.6% of a
compile (plans/correctness/linting.md, E9).

`LowLint` checks, after `lower` (what is defined on every way to a use by
dominance, over a function's blocks cut at each push, a climb of the tree
of dominators from each use by jump pointers, in log n steps where a chain
of n tests makes the tree n deep (plans/performance/big-adts.md, M8),
where a map of what is available, filtered at every join, cost blocks
times variables: 26M instructions on HaMLet's Low against 234M;
plans/correctness/linting.md, M2):

* **SSA:** every variable is defined once in its function and on every way
  to each of its uses; a handler's block sees only what was defined where
  it was pushed, since its region may raise anywhere.
* **Blocks:** a jump goes to a block of its function, with an argument for
  each parameter, and forward -- but a jump back to the head of a loop,
  where everything that reaches the head is defined, so that only its
  parameters change on the way round; a handler's block has one parameter.
* **Loops** (at level 2, for 0.1% of a compile there): what was made before
  a loop and is read in it, the loop's head takes as a parameter and every
  jump back passes on; or else it is read at the last jump back too, or
  after it, in the order of the blocks. Both targets keep a variable's
  register or local from where it is made to its last use in that order, so
  that one read last in the middle of a loop would find another's value
  there the next time round (`Regs`, whose head states it). `Lower` makes
  loops so; a pass on Low that moves a step out of a loop has to carry its
  value round, and round each loop inside that one
  (`faults/lower:loop`; ir-and-optimization M5).
* **Handlers:** every way into a block has the same handlers pushed, and a
  function returns, or calls in tail position, with none.
* **Calls:** a known call is of a function of the program, with as many
  arguments as it has parameters; a closure is of a function of one
  parameter at least, and one of k is entered by a call of k arguments
  (`CallN`, D15 C).
* **Several values:** a `ReturnN` returns 2 to 16 values, with no handler
  pushed, and an `Extra i` reads place 1 to 15 right after a known call,
  with only positions and reads of lower places between (mid-proposals
  M6).
* **Closures:** a closure is given a value for each its function captures,
  and the function reads each of them (`Env i`, `i` below their number).
  Each function numbers its variables from 0, so one of another function
  is to *SSA* one of its own; a value captured and never read is what
  shows that it read the value so instead.
* **Representations:** a variable holds what its representation says,
  where something else says too: the operation that makes it, a primitive
  that takes it (`Prims.repsOf`, made from the primitive's type in
  `src/isa/prims.sml`, which `runeisa` reads as an SML type: `PrimTys`),
  a field of a tuple or a constructor made in the
  function, a block's or a known function's parameter it is passed to,
  what a closure's function reads of a value it captures, an
  exception, and of a unit what was cast to it (`unsafe_cast`, which says of
  no other what it is given): native code stores a unit with no write barrier.
  A value goes from where it is made to where it is taken,
  under the order x <= x, x <= any, con0 <= con, ptr <= con: what is
  below is right; what is above is a downcast -- any into a typed
  representation, con into con0 or ptr -- which only ML's types justify,
  trusted and counted (`--pass-stats`: `, N downcasts` on the line of
  `lower`); anything else is a breach (plans/correctness/linting.md, D8
  and M6).

`LowShapes` (`lib/compiler/backend/lowshapes.sml`), after `lower` at
the same level (`shapes`; plans/correctness/linting.md, D14 and M6),
checks the shapes of the values: a tuple of n fields, a value of a
datatype (by its stamp), a closure, an object of another kind, no object,
or unknown. Each variable has the one its Mid type says, which `Lower`
keeps where the check runs (`Lower.lastTys`), but for one it shares
between types on purpose (`defAny`), or else the one the operation that
makes it says:

* what makes a variable agrees with its type, and what a jump, a known
  call, a closure's captured value or a field read of a tuple or
  constructor made in the function passes with where it goes;
* a `Select` is of a tuple of more fields than its index, a `Call` of a
  closure, `ConTag`, `IfTag` and `Switch` of a datatype's value;
* what an `IfTag` or a `Switch` says of its datatype's constructors is what
  the datatype's table says, and the datatype is the value's: native code
  told that a constant is an object would read the constant as an address;
* a `Field` and a `Decon` are of a datatype's value; every `Con` of one
  constructor in the program has one number of fields, which every
  `Field` of it is below, two or more, and every `Decon` is 1 of: the
  layout's producers held to its consumers, wherever they are -- what a
  constructor built boxed in one function and taken apart flat in another
  breaks -- and each field a `Con` makes, a `Field` reads or a `Decon`
  takes agrees with what the datatype declares of it;
* a `Field` and a `Decon` of a datatype of more than one constructor are
  of a value whose tag is known to be theirs where they are: a test of its
  tag comes first on every way there (`IfTag`, `Switch`, or `ConTag`
  compared with a constant or with another's `ConTag`), or that
  constructor made it, or every jump to the block's parameter it is passes
  such a value -- the ways into a handler's block being those to where it
  was pushed, and those into a loop's head that is no function's entry
  those from before it, where every jump back passes on the parameter as
  it is (a `JoinRec`'s; [plans/ir/mid-proposals.md](plans/ir/mid-proposals.md),
  M4), and a way out of a test on which the value tested has no tag
  left being a way no value takes, into no block (what Simplify leaves
  of an equality it inlines with a constructor, the constructor's
  `ConTag` folded and the arms of the `Case` of the other value kept;
  ir-and-optimization M2, `tests/ir/shapes-dead-way.mid`); a captured
  value, or one of the top level, which `Lower` reads again at each use,
  is one value whichever of its reads is tested, as the `=` of one with
  another value, inlined, has it (`tests/ir/read-again.mid`), and what a
  test says of it is kept by a read whose datatype is known, since one
  that is an argument has no type (`tests/ir/read-untyped.mid`); a datatype
  whose layout a functor's argument gives is left out.

What it knows of the tags a value may have is a set -- of tags below 30,
the bits of a word; else all of its datatype's but some, or some -- so
that a test of one tag among n costs log n and not a copy of the rest,
and a join keeps it only of the values read after the join, once a
function has tested many (plans/performance/big-adts.md, M8: a chain of
n tests, as a match of two columns makes at `-O0`, cost n^3 in time and
memory).

`--pass-stats` counts what it checked against a known shape and what it
did not (`, N shaped, M unshaped`); `RUNE_SHAPES=1` runs it at every
level, `0` at none.

Low carries no types, but what each variable holds, as a representation
(`Low.rep`, from Mid's types in `Lower.repOfTy`; plans/jit.md, M8): an
int, a word, a real, a char, a nullary constructor, a value in the heap,
either, unit, or anything (a polymorphic variable, or one nothing is said
of). A function's parameters, a loop head's and a join point's have their
types', so that a value passed to one may share its register, which the
register target shares only within one representation (*The register
target*). A read of a global has that of the global's type, one of a captured
value that of the value where the closure is made, and what no type of Mid
names has what its making says: a tuple made again, a closure, the function
itself and a handler's exception are values in the heap. Where a number's
representation says so, tier 2 tests no tag of it and keeps it in a machine
register without one. The dump lists them after a function's header (`reps v3:int ...`),
the variables of representation anything left out; and it writes a constant of
64 bits with its kind (`const int64 5`, `const word64 0w5`), since neither is
what an int's or a word's constant is.

### The stack target

`Stack` makes `runevm-stack`'s bytecode from Low (`Target.stack` says what the
middle end may ask of it):

* **Trees:** a value used once, by an instruction of its own block that
  takes it in the order the stack gives it, stays on the stack; it is
  computed where that instruction's operands are pushed, with nothing
  between them that has an effect. Constants, globals, captured values and
  the running closure are pushed where they are used.
* **Locals:** every other value has one, shared by linear scan: since every
  edge goes forward -- but the jump back to a loop's head, past which
  nothing lives that is read last in the loop but the head's parameters
  (*Loops*, above) -- a value lives from where it is made to its
  last use in the order of the blocks. An argument of a jump already in
  its parameter's local is not moved. The parameters are locals 0 to n-1;
  a known call is its arguments pushed and `CALLK`; a `Switch` is `SWITCH`
  and its table of `JUMP`s, one for each tag below the highest it tests; a
  `SwitchInt` is `SWITCHINT` (a `SwitchWord` `SWITCHWORD`), from the lowest
  value it tests, an immediate that may be below 0, and its table, one for
  each value up to the highest.
* **Jumps:** the arguments of a jump are pushed and stored into the block's
  parameters from the last, so they move in parallel; a jump to the next
  block falls through, one to a block that only jumps on goes on, and one
  to a block that only returns its parameter returns.
* **Positions** are noted where they change; a tree keeps the position it
  was made at. A position's frames are a row of the program's table of
  inlined frames, each made once (`Code.inlineIdx`).

**The check of the stack code** (`StackCheck`, `src/driver/stackcheck.sml`;
[plans/correctness/linting.md](plans/correctness/linting.md), D11 and M10)
runs from level 2 of the lint (*Levels*), after `stack` on a whole program
and on the program `Link` makes of units of stack code, or at every level
where `RUNE_RBCCHECK=1` says (`0`: at none): the code as its file has it (`Emit.serialize`), read back
as `runevm-stack`'s loader reads it, which refuses what the loader refuses
with its message (`Rbc.read`), and held to what the stack target promises
and the loader does not check (`RbcCheck`, `src/isa`):
the stack's height and the handlers' depth agree on every path into an
instruction, no path underflows, leaves its function or runs off its end,
no `RET` or `TAILCALL` has a handler of its function installed, and every
function is given one arity. `Rbc` and `RbcCheck` are built
with the driver (`rune.build`) and not with the compiler library, which
runs no check of the stack code. A refusal is a bug of the compiler, "lint
after rbccheck: ..."; `--pass-stats` counts it as `rbccheck`.
`RUNE_RBCCHECK_INJECT=KIND` corrupts the code the check is given in one of
six ways, which its tests (`stack/@rbccheck-*`) hold it to refusing. Its
cost is linear in the code: about 85 of the VM's instructions for each byte
of the program's file, the file made included, 0.59G for MLton's 6.7 MB
(+14% of a compile of the bootstrap for the stack target).

### The register target

`Regs` makes the register bytecode of `runtime/register` from the same Low
([bytecode.md](bytecode.md), The register bytecode; decision D4):

* **Registers:** every variable has one, shared by linear scan as the
  stack target shares locals -- but only among variables of one
  representation, so that a register holds one kind of value throughout
  (M8); the parameters are registers 0 to n-1. One more, the scratch,
  takes what nothing reads and breaks a cycle of moves, and holds
  anything. What each register holds, the blocks with their parameters'
  registers and the loop heads go into the file's representations
  section ([bytecode.md](bytecode.md), The representations), which the
  VM holds to the code.
* **Calls and primitives:** a call is `CALL`, or `CALLK` with its
  arguments' registers, then `RESULT`; a primitive
  `PRIM` into its register, but one that saves or restores an image
  `PRIMPUSH` then `RESULT`, where an image resumes; a handler's block
  begins with `CATCH`.
* **Jumps** move their arguments into the block's parameters in parallel,
  fall through, or return as the stack target's do.

`make test-register` runs the suites through it and `runtime/register`'s first loop; see
[plans/middle-end.md](plans/middle-end.md), M5, for how it compares with the
stack target.

**`RegVerify`** (`lib/compiler/backend/regverify.sml`) checks the register
code from level 1 of the lint, the boundaries (*Levels*), by its cost: 4.2%
of compiling the compiler, 1.6% of HaMLet, 0.8% of MLton. It runs after
`registers` (`regverify`), so each unit once, when it is compiled
([plans/correctness/linting.md](plans/correctness/linting.md), M8); a unit
taken from the cache was checked when its entry was made, which the entry's
mark says, and `Link` checks the units' interfaces against each other at
every level (M9; [units.md](units.md), *Linking*). The whole program a link
makes is checked again only at level 2, or where `RUNE_REGVERIFY_LINK` is
set and not empty (`regverify-link`, M16): an interface does not see a
global misnumbered. There a unit taken from the cache has its instructions
in another form than one just compiled (an `Ops` of each, `UnitFile`), and
the rules say the same of both (`RegVerify.opcodeOf`; `tests/units/tags`,
and by hand `compiler/lint-rules`). Its rules are the tables `runeisa`
writes from `src/isa/regs.sml` (`RegCodes`: what each instruction reads and
writes, what it leaves and takes, what must follow it, which primitives it
names), what Lower declares of the program (each function's result and its
closures' captures, each global's representation, carried in `Code.meta`,
`Code.program` and the unit's file), and a dataflow, one pass over each
function:

* **Representations:** a register holds its representation under the order
  x ≤ x, x ≤ any, con0 ≤ con, ptr ≤ con. A write of what is below the
  register's representation is right; of what is above it, a downcast,
  trusted and counted, since only ML's types say what a value read from the
  heap or returned by a polymorphic function is; of anything else, a
  breach. A read that wants a representation is judged the same.
* **Unset:** nothing reads a register not set on every way to the read; at a
  function's entry its parameters are set, and the scratch holds nothing at
  a label.
* **What was set:** a register is shared by variables of one representation,
  each from where it is made to its last use, so that a register may be set,
  and by the wrong one. Where the check runs, `Regs` leaves notes among the
  instructions (`Code.note`), which are no code and are taken out once it
  has: which variable of `Low` an instruction reads each register for, which
  it is to leave in one, and what a jump's moves give a block's parameters.
  A register holds the variable it was given, or that of the register a
  `MOVE` copied, until it is written again; where two ways into a label
  differ, none; and at a handler's block none where the region writes it. A
  read of a register that does not hold the variable it is read for is a
  breach, and so is an instruction that leaves it nowhere, and a jump back
  to a loop's head without what is read after the head.
* **Labels:** a label's state is the meet of the ways in; a jump back goes to a
  loop head of the meta and sets what the head has set; at a loop head and
  a handler's block the registers are what they are declared; the handlers
  pushed are as many on every way in, and none where the frame is left.
* **The order the VM relies on:** `RESULT` right after `CALL`, `CALLK` and
  `PRIMPUSH`, `CATCH` at a handler's start, a `SWITCH`'s table of `JUMP`s,
  only image primitives in `PRIMPUSH` and none in `PRIM`.
* **Calls and closures:** a known call passes the callee's parameters, and
  a known tail call returns what its caller does; a closure is of a function
  of one parameter and captures what its closures do; `ENV` and `SELF` are
  only in a function closures are made of and no known call calls; a
  primitive's arguments and result are what its type says.
* **Tags:** a register's constructor, where a constructor made or a tag
  tested says, or the constructors it may have, where the ways into a
  label make it with one or another: a `FIELD` or `DECON` of another tag,
  or of one of several, is a breach, and a tag test whose answer is known
  leaves the other way untaken. So a value that is one of two constant
  constructors, which the program matches against one with an argument, is
  not taken apart (`tests/ir/regverify-constants.mid`): no value takes
  that way, whichever level made the code, and `LowShapes` knows it on
  `Low` by the same sets of tags. A tag test is
  `JUMPIFNOTTAG`, a `SWITCH`, or a `JUMPIF` or `JUMPIFNOT` of an `imm_eq`
  of a value's tag (`CONTAG`) and a small int (`INT`) or a tag a fact
  gives: what an inlined function of `=` (`simplify`'s `equality`) leaves
  where it is given a constructor, whose arms of other tags take that
  constructor apart on a way no value takes (ir-and-optimization M2,
  `tests/ir/shapes-dead-way.mid`). The check numbers the values the
  registers hold, a `MOVE` keeping a value's number, so that the parts of
  such a test may be made anywhere before it: `gvn` takes a tag from the
  first place that took it, blocks before the test that compares it again
  (`tests/ir/regverify-same-tag.mid`). A captured value read again is the
  same (`ENV`), and a global until a call or a `SETGLOBAL`
  (`tests/ir/read-again.mid`). Where two tags no fact gives are
  compared, the two values have one tag on the way where they are equal,
  and what a test then says of one's holds of the other's, which a
  function of `=` inlined takes apart at the tag it tested the first for
  (ir-and-optimization M3, `tests/ir/hs-nest-eq.mid` at `-O3`, once
  `mono` copied its functions).

It checks `Regs` and `Link`, not that the code is safe for an untrusted
`.rbc`: that is the VM's ([plans/correctness/vm-verifier.md](plans/correctness/vm-verifier.md)).
`RUNE_REGVERIFY=1` runs it at every level, `off` too, `0` not at all, and `census`
prints what it counted; `RUNE_REGVERIFY_INJECT=KIND` corrupts the code
`Regs` made, before the check, in one of twenty ways, which its tests
(`register/@regverify-*`) hold it to refusing, or in three more what the
unit expects of its imports, which S80 of `tests/incremental/SCENARIOS.md`
holds the link to refusing; a unit so made is not stored in the cache.

### The native back end

`--native` (a whole program to the register bytecode; off by default:
ir-and-optimization, M13) has `lib/native/backend` make machine code of
the program's `Low`, after `Regs.program` (`MidPipeline.nativeHook`), and
write it beside the `.rbc` once that is written (`MidPipeline.nativeWrite`;
`runtime/register/README.md`, *Native code made ahead of time*, for how
`runevm --native` runs it; with `-o PROG`, not a `P.rbc`, it links both
into an executable instead, `NativeObject` and `lib/link`, *Native
executables* there; `--native=TARGET` for x86-64 under Linux or under
Windows, whose code differs in the calls into C, `NativeTarget`, or for
AArch64 under Linux). Of the register bytecode it reads the tables
alone -- the constants', the globals', each function's frame and the line
table, whose pcs it gives its frames -- never its code, and numbers its
own slots. It is written once for the machines it has: what one gives it, a
`NATIVE_MACHINE` (`machine_sig.sml`; `x64_machine.sml`, `a64_machine.sml`),
is its registers' roles, the instructions that the neutral level (`NativeAsm`,
`NativeAsmA64`) has no operation for, its calls into C and its buffer, and
the selection and the emission are functors over it, compiled for each.

**The VM's functions of a program** are among those it is given. The register
VM adds three kinds to a program that has them not as it loads it
(`vm_isa_after_load`, `runtime/register/isa_regs.c`), and finds each by its
name: `<fiber start>`, which a fiber begins in, and `<apply K R>` and
`<apply return>` of a call's general path ([bytecode.md](bytecode.md), *Calls
through a closure*). `VmFuncs` makes them as `Low`, the same that the VM would
add, for the closures, the calls and the `fiber_spawn` that the program has, so
that they are in its bytecode and have native code as its others have; a
unit that is loaded while the program runs may need more of them, which the VM
adds then, and which the JIT compiles as it does the unit. They have no
place in the source, as the VM's have none. `tests/ir/vmfuncs.sml` shows them,
and `aot/@whole.*` runs programs that go through them with no instruction
interpreted and no function compiled.

A function, in turn:

* **Selection** (`select.sml`) makes items, each a sequence of
  instructions over virtual registers (`items.sml`: what it reads, writes and
  clobbers, its jumps), of a class each, G for values and F for the bits of
  reals and of 64-bit numbers; the runtime's sequences and fast paths are `NativeSequences`,
  (`NativeSequencesA64`) generated from the JIT's macro-assembler (`make
  templates`), the rest written here. An array of up to 64 elements that has
  just been made is filled as a new object is, with no index to check and no
  barrier, until something may collect (`newArray`): so are the vectors the
  front ends of the other languages emit (`MidBuilder.emitVector`), a quarter
  of the code of a large Scheme program before (`tests/aot/newarray.sml`).
* **Allocation** (`alloc.sml`): liveness once, from which come what is
  spilled -- whatever lives across a call or into a handler, a value to its slot
  of the frame, the bits of a number to a raw slot beside the stack -- the masks of the collector at each
  landing and sync, and the check; what a handler needs is live at the
  items it is the innermost installed at alone; a linear scan without splitting, with
  hints, run again with what found no register spilled. It ends for every
  function: an item of any number of values -- a call's arguments, a
  return's, a jump's moves, of which the targets too -- reads and writes
  them where they are, a register or a slot, and any other wants no more
  registers than each machine gives out (`NativeItems.mostG`, `mostF`, to
  which the check holds it, and `native/verify` the machines).
* **The check** (`NativeAlloc.check`, from level 2 of the lint): forward
  over the items, each use must find its value where the allocation put
  it; a breach is a bug of the compiler.
* **Emission** (`emit.sml`) through the machine's buffer (`lib/x64`'s or
  `lib/aarch64`'s), the slow paths after the items, then the tables its
  switches jump by, the landings at odd offsets (on AArch64 at even ones,
  the word made odd), then the image (`lib/native/native_image.sml`).

Of a function made, its code alone is kept while the next is: a program's
items at once were most of the memory its compile took. Each is made taking
every other for native; where one then cannot be made, those that took it for
such are made again without it, for which all are made once more and kept
(`NativeBackend.imageOf`).

A frame has as many slots as its function wants. A sync gives its stub the
function and where the stack ends in one word, which has room for 4,096
slots and 2^20 functions; past either the code puts it right behind the
stub's call (`NATIVE_MACHINE.sync`).

A function with an operation that the back end does not know, a
suspension's, is left to the JIT, which `RUNE_NATIVE_STATS=2` says of each;
`RUNE_NATIVE_ONLY` leaves functions out on purpose, to find one whose code
is wrong. `tests/ir/native.sml` holds the stage's dump
(`--dump-after=native`).

## Tests

* **`make test-ir`** (`ir/*` of `tests/runner/tools.sml`): each `tests/ir/NAME.sml`
  is compiled without the Basis Library, and each `tests/ir/NAME.mid` read
  as Mid and compiled as a whole program (`-o`), with the lint at level 3, Mid's text read back after every stage. The first line asks for a dump
  (`(* dump: --dump-after=PASS *)`), which is compared with `NAME.expected`
  and reviewed line by line like any `.expected` file, or says with what
  the compiler must stop (`(* fail: MESSAGE *)`), for a program a lint must
  refuse, or that a program of Mid's text runs (`(* run: alone *)`, or
  `(* run: after FILE *)` read after another file of `tests/ir`): it is
  compiled at `-O0`, `-O1`, `-O2` and `-O3` to both bytecodes and run, the register
  bytecode interpreted and at tier 2, each run printing what `NAME.expected`
  says and then `status N`, its exit status. The `hs-` programs are the
  haskell98 roadmap's E1: Haskell lowered to Mid by hand, over a runtime of
  thunks in Mid (`hs-rts.mid`), each `.expected` worked out from the Haskell
  in its head.
* **`make check-levels`** (the oracle `levels` of `tests/runner/oracles.sml`): every program of
  `tests/lang` and `tests/perf` compiled to both bytecodes at `-O0` and at
  `-O2`, whole and whole of its units' Mid (`--units --whole`), and to the
  register bytecode at `-O3` (its larger limits, *The optimisation levels*)
  and in units linked by `Link` (`--units`, its unit files
  kept), with the lint at level 2, and on the stack bytecode Mid's text
  checked against itself (`--mid-roundtrip`). The register bytecode's
  builds at `-O2` and in units are compiled again at level 0: the two must
  be the same bytes, a unit's files and their bases too. Each runs under
  `--checked` (a `DECON` of another constructor than it names stops the
  program), the register bytecode's at tier 2 of the JIT too
  (`--jit=all --jit-tier=2`), and must print and exit as the stack
  bytecode's at `-O0` does, on both streams: traces too, where inlining has
  moved code into another function (`tests/lang/rt.trace_inlined.sml`).
* **The bootstrap** is compiled with `--lint --mid-roundtrip` whenever it is
  built (`bin/rune.rbc`).
* **The lints' negative tests** (plans/correctness/linting.md, M4): each
  rule of each lint refuses what breaks it. A fault made on purpose after a
  stage (`RUNE_FAULT=STAGE:KIND[@N]`, `lib/compiler/backend/fault.sml`, for
  the tests alone: the identity where it is unset) corrupts what the stage
  made, at the `N`-th place of the kind, before the stage's checks see it,
  and says on standard error what it did; the jobs `faults/STAGE:KIND` of
  `tests/runner/tools.sml` (tier `test-ir`) compile
  `tests/compiler/faults.sml` at level 2 and want the stage's lint to
  refuse it with the rule's message: a variable out of
  scope, a stamp bound twice, a jump given one argument more, a constant
  of another kind, a payload of another type, a functor applied without
  its names, a `Do` that no longer sets a global, ... The rules no fault reaches, and
  the invariant of results, are refused on IR made by hand
  (`compiler/lint-rules`, `tests/compiler/lint-rules.sml`); `RegVerify`'s
  by its own switch (`register/@regverify-*`).
* **`bin/rune-measure bisect-fuel PROGRAM.sml`**: where a program runs otherwise
  at `-O2` than at `-O0`, halving `--fuel` finds the first rewrite that
  breaks it (after Whalley, "Automatic isolation of compiler errors").

## Adding a pass

A pass is a function from one representation to one, run through
`Pass.stage`. It comes with:

* its name, for the options;
* the printer of what it makes, for `--dump-after` (the representation's
  `show`), and its size, for `--pass-stats`;
* the lint of what it makes, and anything new it keeps written down here;
* `Pass.spend` before every rewrite, if it rewrites;
* `Pass.whole` asked before it deletes a binding of the top level or
  counts on seeing every use of one, since with `--units` a later unit may
  name it ([units.md](units.md));
* a test in `tests/ir`, whose expected dump shows what it does.
