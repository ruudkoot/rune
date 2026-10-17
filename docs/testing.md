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
is what a change to the layout of values or objects has to pass.

## The three oracles

**The output.** A program under `tests/` runs with `--checked` and its
standard output is compared with its `.expected` sibling; `.args`,
`.vmargs`, `.stdin` and `.exitcode` siblings fix the rest of the run
(`tests/run-tests.sh:6-7,66-74`). This is the ordinary test.

**The counts.** `runevm --count` prints, at exit, the instructions
executed and the bytes and objects allocated (`runtime/runtime.c:285`). The
numbers are exact, and the same on every engine: the suites check that
the two compilers' bytecodes allocate the same bytes and objects
(`scripts/check-register.sh`), that the interpreter and every JIT mode report
identical counts (`scripts/check-jit.sh:62-79`), that the 32-bit and the
big-endian VM agree with this machine's to the byte
(`tests/run-portability.sh:97-111`), that the three Windows VMs do
(`tests/run-windows.sh:184-191`), that native code does (`AGENTS.md`, the
native rule), and that the compiler, `runedoc` and the benchmark programs
stay within their budgets (`tests/perf/*.budget`, `make perf-check`,
`tests/perf/run-perf.sh`). Where cycles and seconds are noisy by percents,
a count is a number that either matches or is a bug.

**Byte-identical artefacts.** `make bootstrap` checks that the compiler
compiled by itself reproduces `bin/rune.rbc` byte for byte, and
`check-cross` that all host builds produce the same bytecode for every
test program (`building.md`, *Bootstrapping*). This rests on the compiler
being deterministic: ordered maps, counter-generated stamps, reals passed
through as text.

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
   a fixed name (`scripts/check-jit.sh:65`: `cd "$out/$name"`, then
   `prog.rbc`), and a count taken by hand with the program's full path is
   not comparable with the harness's. The two sides of a comparison need
   paths of the same length, not only the same file name:
   `scripts/check-register.sh` ran its two VMs from directories named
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
   error to files (`tests/run-tests.sh:69-74`, `scripts/check-register.sh:40-49`,
   `scripts/check-jit.sh:49-65`, `tests/run-windows.sh:88-91`). The
   portability runner lets the VMs inherit its own standard input
   (`tests/run-portability.sh:107-109`), which is fine because every VM in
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
   the output before each (`scripts/census.sh`, `tools/heapsim/validate.sh`).

What was measured and did **not** matter: address-space randomisation,
the environment (an empty one gives the same numbers), whether the VM was
named by an absolute or a relative path, whether an output file already
existed, `--heap-size` (allocation does not depend on collection), and the
JIT tier (the premise of `check-jit.sh`).

## Rules for a harness

* Run both sides of a comparison with the same three streams: standard
  input from `/dev/null` or the test's `.stdin` file, standard output and
  error to files. Never inherit a terminal.
* Run from the program's own directory under a fixed name, with the same
  `.args` and `.vmargs`.
* Compare the count line as text after stripping the prefix
  (`sed -n 's/^runevm: count: //p'`, `scripts/check-jit.sh:67`) and print
  both lines on a failure, as `check-jit.sh:79` does; a reader can then
  see at once whether the difference is 17 objects and 408 bytes (the
  streams), a multiple of 8 bytes with nothing else (a string's length)
  or something new.
* Run an experimental VM under `timeout` and `ulimit -v`; a runaway
  semispace has taken the machine down before.
* Counts may be taken in parallel and on a loaded machine; times may not
  ([performance.md](performance.md)).
* A program whose count depends on the clock is not a test and not a count
  workload until its clock is shimmed.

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
was the VM. The same discipline applies to a VM with a new layout: the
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
   `check-jit.sh`, which names the mode that disagrees.
4. Different VMs or widths: the layout of a value or an object
   ([runtime.md](runtime.md)); `test-portability` and `test-windows` say
   which VM disagrees with this machine's.
5. Two compilers: `check-register.sh` diffs the counts of their bytecodes, and
   `--disasm` shows where the code differs.

## The specification oracle

A fourth oracle, planned rather than built: a reading of the Definition
that runs the programs of `tests/lang` and `tests/errors` and must agree
with their siblings ([plans/specification.md](plans/specification.md),
decision D10 and milestones M1, M3 and M7). The harness for it exists
before it does, so that the contract is fixed and tested while the oracle
is written: `tests/run-spec.sh` runs every program not on the skip list
through an oracle command and judges the answer; `tests/spec/README.md`
is the contract in full; `make check-spec-harness` runs the harness with
the stub oracle, which is Rune itself (`tests/spec/oracle-rune.sh`:
compile with `bin/rune-stack`, run with `runevm-stack --checked`, as
`tests/run-tests.sh` does); `make check-spec` runs it with runespec
itself (`tests/spec/oracle-runespec.sh`, `bin/runespec-mlton` by
default, `RUNESPEC=bin/runespec` the self-hosted build), since M4, over
every program since M7.

**The oracle's basis.** runespec reads the program as Rune does: the sml97
files with the Rune layer `spec/rune/rune.rs` over them, and Rune's own
Basis Library, `lib/basis`, run as SML through the rules over the 353
primitives of `spec/prims.txt` (the APPLY table `src/spec/prims_apply.sml`,
generated from the census; the pure ones over the host's Basis, the
stateful ones on the memory of the Definition's state, the OS-bound ones
routed to the host where that is deterministic -- the standard streams,
the command line, exit -- and otherwise an `oracle gap` error line). The
library is run once by `make spec-basis` (the first step of `check-spec`,
about a minute) into the image `tests/out/spec/basis.img`, a text file of
the two bases and the state that the wrapper loads for every program
(`docs/spec.md`, *The Basis Library*; `spec/notes/M7-basis.md` has the
costs).

**The reference parser.** Since M6 runespec parses the programs with the
reference parser it generates from the specification ([spec.md](spec.md),
`parsing`), so that nothing of Rune's disambiguation reaches the oracle
(the library's files are still Rune's parser's: they use `_overload`,
Rune's form). Two further steps of `make check-spec` hold that parser:
`tests/spec/parse-compare.sh` parses every program of `tests/lang`,
`tests/errors` and `tests/spec/ext/*` both ways (`runespec
--parse-compare`) and fails on a difference not explained in
`tests/spec/parse-differences.txt` (or on a stale explanation), and
`tests/spec/ext/run-ext.sh tests/spec/ext/orpat spec/ext/orpat.rs` runs
the or-pattern layer's programs through the oracle with the layer loaded
and judges them as `tests/lang` programs (`run-ext.sh DIR LAYER.rs...`
serves any layer: the lazy layer's programs wait for M11's engine).

**What is compared.** The same five things as `tests/run-tests.sh:4-14`,
with the diagnostics normalised: a program of `tests/lang` passes when the
oracle's standard output equals `.expected` byte for byte, its exit status
equals `.exitcode`, the kinds and positions of its warnings equal those of
`.cwarn` (none without one), and, with a `.stderr-head`, the first line of
standard error that is not a warning equals it, less the runtime's name
before the colon. A program of `tests/errors` passes when the oracle exits
2 and the kind of the first line of its standard error is the kind of the
`.expected` text; positions are not compared there, since the text has
none. `.stderr` (the whole of standard error) and `.restore` (an image)
are not asked of an oracle.

**The oracle command.** `CMD PROG.sml [ARGS...]`, with the test's `.stdin`
on standard input and the words of `.args` as `ARGS`. A rejected program
is exit 2 and a first line `FILE:LINE:COL: error: MESSAGE` on standard
error; an accepted one is its warnings as `FILE:LINE:COL: warning:
MESSAGE` lines, then the program's run, with its standard output and exit
status (an uncaught exception is status 1 and the runtime's line). The
harness picks the warning lines out of standard error by their shape, so
the rest of that stream is the program's.

**The normaliser and the kinds.** `tests/spec/normalise.sh` maps a
diagnostic line to `KIND@LINE:COL` by `tests/spec/kinds.txt`, a table of
`KIND<TAB>FIXED-SUBSTRING` lines where the first substring found in the
message wins. The kinds are the Definition's failures (`unbound-identifier`,
`type-mismatch`, `equality-type`, `rigid-tyvar`, `signature-mismatch`,
`duplicate-binding`, `syntax`, ...) and the three warnings of Section 4.11
(`nonexhaustive-match`, `redundant-match`, `nonexhaustive-binding`,
`src/elab/exhaust.sml:242-277`); the substrings are Rune's wording for now,
and an oracle adds its own under the same kinds. A line that matches
nothing is `other`, which the harness reports as a `HOLE` and counts as a
failure of the run, since `other` on both sides would compare nothing. The
table's order matters: Rune wraps a failure in its context, so the entry
for the failure inside the parentheses comes before the one for the
context around it.

**The skip list.** `tests/spec-skip.txt`, in the format of
`tests/portability-skip.txt` (`NAME CATEGORY: reason`), names what no
oracle is asked to reproduce because it is the VM's or the operating
system's by nature: images and `--restore`, `.vmargs` (heap and stack
limits, `--gc-stress`), stack traces, exact standard error, `Runtime`,
files and descriptors, sockets, forks, the local time zone, the clock; and
the four `tests/errors` programs whose rejection is a budget or an
extension of Rune's rather than a rule of the book. The stub could run all
of them, and the list is not shortened for it; M7 cut it to what is bound
to the VM or the operating system by its nature. A program the oracle
cannot pass for a reason the roadmap files (a reading of the Rune layer
left to M10, a resource the engine lacks) is on
`tests/spec/expected-failures.txt` with its reason, which `--expect` keeps
honest: a listed program that passes fails the run.

**Running it.** `sh tests/run-spec.sh [--oracle CMD] [--rune BIN] [--vm
BIN] [--skip FILE] [--out DIR] [-j N] [FILTER]` prints `PASS NAME` or `FAIL
NAME: why` per program in file order, the `HOLE` lines, and `run-spec:
passed N, failed M, skipped K, holes H`; it exits 0 only with no failure and
no hole. With the stub, every program passes: 298 run, 40 skipped, no
holes, in about 15 seconds at four jobs. With runespec and the image of
the library (M7): every program passes since M10 (the one expected
failure, `ty.record.flex_program`, passes under the Rune layer's reading
`4.11.program`, and `tests/spec/expected-failures.txt` is empty), 40 are
skipped, in a few minutes at four jobs (`spec/notes/M7-basis.md`).

**The defects corpus.** `make check-spec` also runs `sh
tests/spec/defects/run.sh -j N` (judge 5 of the roadmap's *Testing
runespec*; `tests/spec/defects/README.md`): one program per item of
Rossberg's *Defects in the Revised Definition of Standard ML* that a
program can exhibit, 39 in all, each run through Rune, through HaMLet
when it is installed (`~/.local/rune-hosts/hamlet-2.0.1`), and through
runespec twice, over the sml97 files alone and with the Rune layer over
them. It prints one line per program with the book's verdict, the fix's
and the four oracles', writes the same table with the date and commit to
`tests/spec/defects/results.md`, and exits 0 only when the Rune layer's
verdict of every program is the one `tests/spec/defects/expected.txt`
records with its rule (the book decides, the fix decides, or Rune's
reading does); a difference is a `MISMATCH` line. About 25 seconds at
four jobs with HaMLet, 80 at one. The readings the corpus found are the
Rune layer's (`spec/rune/rune.rs`), and `docs/generated/spec/deviations.md`
names the corpus program that shows each.
