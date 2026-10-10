# M7: the Basis Library on the reference interpreter

Working notes of milestone M7 of `docs/plans/specification.md` (the oracle on
all of `tests/lang`, with `lib/basis` run as SML by the reference interpreter
over the specified primitives), written as the work goes.  The machine: 16
logical CPUs, 31 GB, another session loading it (load 9-11 throughout); every
build and run under `ulimit -v 3000000`, `nice -n 19`.  Every figure is
`bin/runespec-mlton` (MLton) with the sml97 files and the Rune layer
(`spec/rune/rune.rs`) unless said otherwise.

## The library through the rules (first run, 2026-10-10 23:25)

    bin/runespec-mlton SPECS --basis lib/basis --write-image tests/out/spec/basis.img --count

`lib/basis/MANIFEST`: 229 files loaded in order (the always and demand files,
then the seal files; `epilogue.sml`, the final file, is kept for after the
program), 23,585 lines, 341 primitives named by 404 `_prim` lines, 10
`_overload` declarations applied where they stand.

| | |
|---|---|
| wall | 51.8 s (36.5 s the library, 15.3 s writing the image) |
| user CPU | 37.6 s, sys 2.5 s |
| RSS | 658 MB |
| static semantics (elaboration) | 22.6 s |
| dynamic semantics (evaluation) | 13.2 s |
| lines per second | 23,585 / 36.5 = 646 lines/s (1,044 lines/s of static elaboration) |

The slowest files (ms, static + dynamic): `posix_error.sml` 3,509 (494 +
3,014: the table of error names it builds when it loads), `sig_posix_file_sys.sml`
2,624 (2,575 + 46: the largest signature), `real32.sml` 2,204 (2,069 + 131),
`widechar.sml` 1,408 (980 + 420), `widestring.sml` 1,323, `posix_filesys.sml`
1,292, `posix_tty.sml` 1,086, `posix_io.sml` 1,002, `windows.sml` 975,
`widetextio.sml` 866; then `real.sml` 656, `word.sml` 459.  Nothing dominates:
the cost is the engine's constant over 23,585 lines, with the signature
matching of the big signatures and the opaque seals on top.

What the library needed of the oracle before it loaded through (each found by
the run stopping at the file):

- the compiler's built-ins the library assumes (`src/elab/env.sml`, the
  initial environment): the type constructors `array` and `vector`, the
  primitive types `_int64`, `_word64`, `_bytearray`, `_realarray`, the
  values `!` and `<>`; the Rune layer's `basis` sections declare them
  (`spec/rune/rune.rs`), `array` admitting equality whatever its elements
  as `ref` does (4.4);
- OS-bound primitives the library calls when its files load:
  `posix_const` (the constants of `posix_filesys.sml`, `socket.sml`, ...:
  a fixed table of what the VM answers on Linux, `primimpl.sml`),
  `time_now` (`timer.sml`'s `initialization`: the clock stands at the
  epoch), `rt_version` (`runtime.sml`: "runespec"), `os_desc_kind` (how
  `TextIO` buffers the standard streams: a file);
- rule 64's well-formedness (4.9) on `where type open_mode =
  FileSys.open_mode` in `POSIX` (a datatype realised by another datatype's
  name): the type function `Lambda (). t` is the type name `t` (4.4
  identifies them), which `Builtins.wellformed` now reads so.

## The image

Text, `tests/out/spec/basis.img` (`src/spec/image.sml`): 294,828 nodes,
one per line (the map nodes shared by the identity slot each carries,
`term.sml`'s `MT`, every other node by its content: a table keyed by the
kind, the name and the ids of the children), 6.0 MB, 13.7 to 15.7 s to
write on this machine (the table of 295,000 string keys in an ordered
map: most of it), about 0.65 s to load (`--count`: `ms-library` 763 and
843 ms less `ms-load` 112 and 114 ms on a trivial program, the machine at
load 9; 0.63 s of user CPU for the whole run of a one-line program, 207
MB).  A text image of 6 MB loading in under a second is practical; no
binary encoding was needed.

Deterministic: two writes of the image from the same sources are
byte-identical (`cmp`), and identical to the one `make spec-basis` wrote.
Loaded against the direct load (`--image` against `--basis lib/basis`,
standard output, standard error and the exit status byte for byte) on ten
programs: `lex.int64_literals`, `ty.overload.literal_intinf`,
`ty.overload.literal_real32`, `ty.overload.literal_wide`,
`basis.array_ops`, `basis.string_ops`, `basis.textio_flush_at_exit`,
`exp.handle_rules`, `rt.exn.uncaught_exit1`, `mod.sharing_types`: all ten
identical.

The image holds the counters (`Term.counter`, the type-variable counter,
the skolems of `modules.sml`, `fromast.sml`'s names), the type names with
their arity and equality attribute, the exception names, the keys of the
basic types, the overloading classes and their defaults, the literal forms
of the types the library registered, the primitives it named, the fixity
directives in force, the shapes of the signatures declared (for the
derived form of `sharing`), the final file of the manifest, and four
roots: the static basis, the dynamic basis, the state, and the table of
the overloaded identifiers' meanings at the library's types.

## APPLY: the primitives

`src/spec/prims_apply.sml`, generated from `spec/prims.txt` by `runespec
--gen-apply` (`genapply.sml`; `make spec` writes it, `make check-spec`
regenerates and compares): 353 cases, pure 166, state 12, os 175, each
dispatching to the implementation of its name in `src/spec/primimpl.sml`
(a pure or state primitive without one fails to build).

- pure: over the host's Basis; int and word as IntInf (63 bits), Int64 and
  Word64 64 bits; reals as the host's double, but every conversion between
  a real and its text by the exact arithmetic of `RealText` (a double as
  m * 2^e in IntInf: `%.ne`, `%.nf`, the VM's shortest round-trip text,
  reading a numeral correctly rounded, rounding to binary32, the IEEE bit
  pattern, nextAfter, the integer under each rounding mode), so that
  every host writes the same digits (the elementary functions of Math
  stay the host's libm).
- state (reading 101.state): the engine hands the state convention's
  state to `APPLY` before rule 101's premise runs and takes the state it
  leaves (`Builtins.applyState`, `applyStateOut`; `engine.sml`,
  `advanceSides`).  An array is an address holding a vector value
  `Con("vector", elems)`, a byte array an address holding a string, a real
  array an address holding a vector of reals; the array value itself is
  `Con("array", [addr, Int length])`, so `array_length` stays pure and `=`
  on arrays is the identity of the address, as it is for `ref` (`array`
  admits equality whatever its elements: `Term.identityTyNames`).  `ref_new`,
  `array_new` and the others that allocate are pure in the census (the heap
  is not the OS) but need the state to make an address; they take it the
  same way.  The memory stays `Addr -fin-> Val`; rules 99 and 100 are as
  written.
- os: 39 routed to the host where deterministic and harmless (`PrimImpl.routed`):
  the standard streams (`print`, `print_err`, `flush_out`, `input_line`,
  `input_all`, `file_write`, `file_flush`, `file_close`, `file_read_vec`,
  `file_read_line`, `file_read_all`, `file_avail`, `file_error`,
  `file_errno`, `file_descriptor`, `file_tell`, `file_seek` on the handles
  0, 1 and 2), the command line (`command_args`, `command_name`), `exit`,
  the rounding mode, and what the library reads when its files load: a
  clock standing at the epoch (`time_*`), the POSIX constants of Linux
  (`posix_const`, a fixed table of the 116 names the library asks for),
  the `Runtime` counters at zero and `rt_version` "runespec",
  `os_desc_kind` (the standard streams are files); the other 136 raise
  `Builtins.Unsupported NAME`, which the engine turns into
  `Engine.UnsupportedAt` and the driver into the error line `FILE:LINE:COL:
  error: oracle gap: unsupported primitive NAME` with status 2 at the
  position of the top-level declaration being evaluated (an oracle gap,
  tests/spec/README.md; `tests/spec/kinds.txt` has no `oracle-gap` kind
  yet, which only the error programs would need).

The book's `=`, the overloaded identifiers of Figure 27 and Rune's `<>`
and `!` are 15 more cases in `basis.sml`: 368 APPLY cases in all.

## `_overload` and the classes (reading E.classes, spec/rune/rune.rs)

The overloading classes live in `Builtins` (`classDefs`: a basic class is
a list of type-name keys, a composite class a list of classes; members are
computed when a scheme is instantiated, `'ov:CLASS`, and when a constant
is typed, so an extension reaches every later use).  A type name's key is
its name for the five basic types and `name#number` otherwise
(`Term.tyNameKey`), so that `Int8.int`, a type name `int` of the library's,
is told from `int`.  The parser's `_overload kind Strid [bits | via f]`
reaches the driver as `FromAst.TopOverload`; `specmain.sml`'s
`applyOverload` runs where the declaration stands (the library file's
declarations before it have run), looks `Strid.kind` up in the static
basis (a type name, or `Lambda (). t`), adds its key to the basic class of
the kind (`Builtins.extendClass`; the composite classes follow), records
the form of its constants (`bits N` or `via LONGVID`) and the structure's
values for the operators of the kind (`Overload.operators`: + - * div mod
~ abs < <= > >= for int, ...) looked up in the dynamic basis at that
moment (`opsTable`).  Int64.int and Word64.word, which Rune's compiler
knows without a declaration, are the Rune layer's `basis` entries (class
Int >= {int, int64}, class Word >= {word, word64}) with `bits 64` and
the basic values of their primitives (`int64_add`, ...).  `/` is overloaded
on the class Real in the Rune layer (the book's type `real`), so that
Real32.real joins it; `~` on num (E.negation).

What a constant or an overloaded identifier means at such a type:

- the static semantics records every constant it types (`Builtins.sconType`:
  position, constant, type) and every overloaded identifier a generator
  instantiates (`engine.sml`, `advanceSides`: position, identifier,
  variable);
- at the end of the top-level declaration (the settle hook) the constants
  are checked against the type they resolved to (`checkLiteral`: int and
  word 63 bits, Int64 and Word64 64, Int8 8, char and string 8 -- a code
  point above 255 is a wide constant, which only a wide type can hold;
  Rune's wording, kind `literal-range`);
- when the declaration crosses into the dynamic semantics (`crossing`, the
  engine's `reduceHook`, which now returns the state too) a constant of a
  `via` type is replaced by the value the library's function gives its
  text, evaluated in the dynamic basis the declaration starts from
  (`RuneIntInf.fromLit "123..."`, `RuneReal32Lit.fromLit "0.1"`,
  `RuneWideStringLit.fromLit "h\u00e9..."`: the text Rune's compiler
  passes, `src/core/matchcomp.sml`), and an overloaded identifier at a
  library type by the structure's value: both as a constant of a third
  form, `scon(kind, text, value)`, whose `val` is the value (rules 90, 133,
  134), so that patterns at IntInf.int and WideChar.char compare
  structurally, as Rune does.

A program's `_prim` and `_overload` are rejected without `--allow-prim`
(`err.prim_forbidden`, `err.overload_noprim` pass with Rune's wording);
with it a program may use `_prim`, not `_overload`.

## The suite

Before M7 (`make check-spec` on the Core list): 158 passed, 7 expected
failures, 2 skipped, of 167 Core programs; the whole suite was never run
on runespec.

After, `sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" -j 4`
over the 271 programs of tests/lang and the 67 of tests/errors, with the
image, the old skip list (46 entries): passed 285, failed 5, skipped 48,
holes 0 (532 s wall, 1,406 s user: three of the five failures are the
wrapper's 300-second timeout); by row: dec 77, err 63, exp 37, rt 35,
basis 23, ty 16, mod 15, pat 11, lex 8.  The five: `basis.date_calendar`
(the C library's calendar: DATE), `basis.real_stored` and
`rt.tailcall_loop` (three and ten million iterations: TIME),
`rt.deeprec_closure` (200,000 nested calls: TIME), `ty.record.flex_program`
(4.11.records, M10: the one expected failure).

The 46 entries of the skip list run through the oracle: 12 pass
(`rt.gc_astra-*` 8, `rt.gc_dead-registers`, `rt.exn.uncaught_exit1`,
`basis.textio_std`, `err.overload_noprim`; `err.prim_forbidden` after the
fix that sees a program's `_prim` form whether or not the library named
the primitive) and leave the list; `rt.gc_stress` joins TIME;
`rt.deeprec_stack` passes in 257 s with 3.0 GB, the harness's limits, and
is on TIME with `rt.deeprec_closure`.  The new list: 40 entries, IMAGE 5,
VM-OPTIONS 2, TRACE 2, RUNTIME 3, OS 8, SOCKET 4, FORK 3, DATE 3, CLOCK
1, RUNE 2, TIME 7.  `tests/spec/expected-failures.txt`: 1 entry.

The loops: `exp.while_loop` (a million iterations) 671 s wall, 495 s user
on this loaded machine (M3 measured 5 to 6 minutes; the environment the
lookups search is now the whole library's); the engine's constant has not
moved, and the TIME entries stay.  The cost of a program otherwise: the
spec files 0.11 s, the image 0.65 s, then the program; the median of the
suite is under a second of wall time, the slowest that pass
`dec.fun.clauses_astra-tail-tuple` 52 s, `rt.int64_homes` 25 s,
`basis.int64_ops` 25 s, `basis.intinf_arith` 21 s.

## `make check-spec`

With the new lists (`tests/spec-skip.txt`, 40 entries;
`tests/spec/expected-failures.txt`, 1):

    run-spec: passed 297, failed 0, expected failures 1, skipped 40, holes 0

`make check-spec JOBS=4` end to end: 305 s wall (610 s user, 107 s sys),
of which `bin/runespec` built again by the self-hosted compiler for the
sml97 census (changed sources), the gen-apply and HOL checks, the six
loader censuses, the image (22 s library, 8 s writing, the machine quiet
for once), and the suite.  The suite alone: 206 s wall at `-j 4` (498 s
user), 188 s at `-j 8` (554 s user): the tail is the few slow programs
(`dec.fun.clauses_astra-tail-tuple` 52 s, three around 25 s), not the
parallelism.  Three to four minutes for the suite, five for the whole
check: it fits a few minutes.

## Open

- `tests/spec/kinds.txt` has no `oracle-gap` kind: an error program that
  reached an unsupported primitive would be a hole; none does.
- `scripts/check-spec-cross.sh` runs the calibration programs on the
  sml97 files with the prelude beside them, as before (the prelude is
  still read when no `--basis` or `--image` is named); it does not yet
  compare the hosts on the image.
- The engine's constant: the two million-iteration loops, `rt.tailcall_loop`,
  `basis.real_stored`, `rt.gc_stress` and the two 200,000-deep recursions
  are TIME entries; the deep recursions also take 3 GB (about 15 KB a
  level).
- The elementary functions (`Math.sin`, ...) are the host's libm; every
  other real conversion is exact and host-independent.
- `tests/spec/README.md` still describes the M3 oracle's duties; the
  contract itself is unchanged.
