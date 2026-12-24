# Basis Library suite

Self-checking tests of the [SML Basis Library](https://smlfamily.github.io/Basis/),
written in portable Standard ML '97 so that the same files run

* on Rune (`bin/rune-test run 'tag:test-basis'`, or `make test-basis`; in
  the level campaign, and most of it in the milestone, `make check`),
* against the Basis Library of MLton, SML/NJ, Poly/ML and MLKit ("native"
  configurations), which checks the *tests*: an expectation that four
  independent implementations reject is probably a misreading of the
  specification, and
* against Rune's Basis Library compiled by those systems ("xc1"
  configurations), which checks that Rune's implementation does not depend on
  accidents of Rune, and
* against a host's Basis Library compiled by Rune ("xc2": `xc2:mlton`,
  `xc2:mlkit`, `xc2:smlnj-legacy`, `xc2:smlnj-dev` and `xc2:polyml`): the host's library
  source with its primitives made of Rune's ([xc2/README.md](xc2/README.md)), which checks Rune's compiler and
  VM on another implementation's code: a check that the host fails and xc2
  passes, or the reverse, is a difference between the compilers or of the
  shim.

An `xc1` test used to compile the whole of lib/basis before its own code,
which was most of what a run cost. Four things now keep that down, and a
filtered run of four tests went from 1 m 18 s to 5 s on SML/NJ, 1 m 40 s to
5 s on its 32-bit build, 16 s to 4 s on Poly/ML and 51 s to 10 s on MLton:

* SML/NJ (`exportML`) and Poly/ML (`PolyML.SaveState`) save an image with the
  library in it once the probe has found which of its files load, and each
  test starts from that image with only its own sources.
* MLton compiles whole programs and has no session, so it is given only the
  part of the library the test loads, which `rune --basis-deps` works out: a
  test of `List` compiles 49 files of the 241 rather than all of them. A
  program that then fails to compile is tried once more with the library
  whole, so a wrong subset costs time and never a wrong result.
* MLKit compiles each file of a program apart and keeps what it compiled in
  `MLB/` beside the file. The library of `xc1:mlkit` is compiled once, where
  gen-host-basis.sh wrote it, before any test (3 m 20 s), and a test then
  compiles only its own files, which it copies into its own directory so
  that the tests that run at once share nothing they write.
* A test that does not load whole is cut down by halving its sections, and
  each try compiles the library again. What the halving finds depends only on
  the library, the tools and the test, so it is kept in
  `tests/out/matrix/CONFIG/TEST.sections` against a checksum of those and
  looked for again only when one of them changes: `word8` on Poly/ML went
  from 1 m 37 s to 16 s. `--refresh` looks again and rewrites them.

`RUNE_MATRIX_NO_IMAGE=1` and `RUNE_MATRIX_NO_SUBSET=1` turn the first two
off, which is how the numbers above were measured.

The hosts are the releases `make hosts HOSTS=all` installs
(scripts/fetch-hosts.sh), which only the hosts' configurations need:
MLton, SML/NJ 110.99.9 built for 64 and for 32 bits (its 31-bit `int` and
`word` have found many portability bugs), SML/NJ 2026.2 (the development
line, 64-bit only), Poly/ML and MLKit (63-bit `int` and `word`), never the
machine's own.
The levels run the suite in Rune's four configurations, `rune`, `rune:new`,
`rune:jit` and `rune:native`, on the runner (`tests/runner/basis.sml`, which
judges the programs and reads `deviations.txt` as the retired
`run-matrix.sh` did; `make test-basis` is the first), with the examples of the library's documentation
that are equations (`docs/doc-comments.md`): `runedoc --examples` writes a
program for each signature into `build/basis-examples`, and each is compiled
and run with Rune.
`make matrix` runs every configuration, `make matrix-quick` Rune and the
`xc1` ones, `make test-windows` Rune on the two VMs of Windows
(`--configs windows`), and `bin/rune-matrix --configs all [FILTER]` runs
the tests whose names contain FILTER (`--one CONFIG TEST` one test in one
configuration; `tests/runner/matrix-main.sml` lists its options, and
`tests/runner/matrixmodel.sml` the configurations).
Differences between implementations are recorded in `deviations.txt` and
described in [docs/basis-compat.md](../../docs/basis-compat.md).

Where `RUNE_HOST_OUTPUTS` names a directory, as it does in the nightly's
jobs `hosts`, a collect of a host's configuration keeps the host's record
of the test there. A later collect takes the record instead of running the
host while nothing the record depends on has changed: the host, the test,
the suite's shared files, the harness and, for xc1, the library's files.
Its compare judges the record again each time (docs/testing.md, Hosts).

## Files

| File | Contents |
|---|---|
| `harness.sml` | structure `T`: checks, value printers, exception predicates, a portable pseudo-random generator |
| `finish.sml` | prints the `SUMMARY` line and sets the exit status |
| `<name>.sml` | behaviour of one structure; `<name>` is the id of its row in `docs/language.md` without the `basis.` prefix (`int`, `os.path`); more files for the same row are called `<name>_<what>.sml` |
| `<name>_sig.sml` | the structure matches the signature of the specification |
| `spec-sigs/<SIG>.sml` | `signature SPEC_<SIG>`: the signature transcribed from the specification page, independently of `lib/basis` |
| `fn/<name>.sml` | helpers and test functors shared by tests, named in their `uses:` headers |
| `host/` | what the `xc1` configurations need: `rune-prim.sml`, the VM's primitives on a host's library (the rest of it `bin/rune-generate host-basis` writes) |
| `xc2/` | what the `xc2` configurations need: a generator, a shim and a patch of the host's sources per host (`xc2/mlton/`, `xc2/mlkit/`, `xc2/smlnj-legacy/`, `xc2/smlnj-dev/`, `xc2/polyml/`), and what they share ([xc2/README.md](xc2/README.md)) |
| `deviations.txt` | every known failure, with its category and reason |
| `annotations.txt` | what `deviations.txt` says about the hosts, in the format the documentation generator reads (`runedoc --annotations`); made by `bin/rune-generate annotations`, committed, and checked by `make check-docs`. After a change to a host line of `deviations.txt`: `bin/rune-generate annotations`, then `make docs` |

## Writing a test

Every program runs in the same time zone, whatever the machine's:
the runner's suites (`bin/rune-matrix`, `bin/rune-suite`) set `TZ` to a POSIX rule, 3:30
west of UTC with summer time, which the C library reads without a time zone
database. A check of local time may rely on that zone being different from
UTC, but not on any other property of it.

```sml
(* requires: Int StringCvt *)
(* uses: spec-sigs/INTEGER.sml *)
structure TestInt =
struct
  val eqI = T.eq T.int
  val () = eqI ("Int.+/basic", 5, fn () => Int.+ (2, 3))
  val () = T.raises ("Int.div/Div", T.isDiv, fn () => 1 div 0)
  (*<< fmt *)
  val () = T.eq T.string ("Int.fmt/hex", "ff", fn () => Int.fmt StringCvt.HEX 255)
  (*>> fmt *)
end
```

* One structure `Test<Name>` per file; everything the test computes happens
  inside the thunk of a check, so that an exception is a failed check and not
  a crash of the program.
* Labels are `Structure.member/case`, without spaces and unique in the file.
  Every `val` and `exception` of the signature has at least one check whose
  label starts with `Structure.member/`. `runedoc` reads the labels out of
  the sources of this suite with the compiler's parser, lists the checks of
  every member in the library's documentation (`docs/lib/basis`), and
  fails `make docs` and `make check-docs` for a member of a structure that
  has none. That makes the form of a label a convention to keep
  (`bin/runedoc --tests tests/basis --labels` prints what it finds):
  * the first literal of a label has the structure, the member and the
    slash; what follows may be computed (`"List.rev/involution-" ^ n`);
  * a helper or a table that makes several checks of one member is given the
    beginning of their labels, `"Structure.member/"`, as the first component
    of its argument or of each row (`named ("Posix.Error.acces/", "acces",
    E.acces)`, `table (lab "+/", ...)`);
  * a check that a structure matches a signature is labelled
    `Structure:SIG/case`, a check of a functor of the library `Functor/case`;
  * checks that hold for every structure of a signature (`Int`, `IntInf`,
    `Int32`, ...) go in a functor in `fn/`, which takes the structure and its
    `name`, a string literal at the application, and builds its labels with
    `lab "member/case"`.

  A structure that the specification defines as another one (`LargeInt` is
  `IntInf`) is checked under either name, and gets `(* alias: LargeInt =
  IntInf *)` in its `_sig.sml` test, beside checks that its types are those
  of the other.
* Expected values come from the text of the specification, worked out by
  hand, never from the output of an implementation. Cover the ordinary case,
  the boundary cases, every "raises" clause, the documented order of
  evaluation, and algebraic laws on pseudo-random inputs (`T.seed`, `T.range`).
* `(* requires: ... *)` names the structures the file cannot do without; a
  configuration that lacks one reports the test as ABSENT.
* Members that an implementation may lack go in a section
  (`(*<< name *)` ... `(*>> name *)`, each marker on its own line, not nested,
  independent of other sections). A section that does not load in a
  configuration is left out and reported as the failed check
  `@section/<test>/<name>`. So is a check whose run on a host never ends,
  for the host's bug: a `HOST-HANG` line leaves its section out there
  (below).
* Nothing may depend on the precision of `int` or `word`: the hosts have
  31, 32, 63 and 64 bit integers. Derive such values from `Int.precision`,
  `Int.maxInt`, `Word.wordSize`.
* Tests that touch the file system run in a scratch directory that is their
  current directory; they use relative file names only, sockets only on the
  loopback interface or Unix domain, and never a fixed port.
* A check that needs what a machine may lack (an IPv6 address, a terminal)
  goes in `T.skipUnless (ok, why) (fn () => ...)`, with `ok` found out by
  the test itself: when it is false, each check inside prints
  `SKIP label -- why` instead of running, `SUMMARY` counts it as skipped, and
  the report lists it with its reason. A skipped check is not a failure and
  needs no line in `deviations.txt`; a line that matches one is not stale,
  since the check did not run. What an implementation lacks is never
  skipped: that is a failure, explained in `deviations.txt`.
  `tests/basis/inet6sock.sml` is the example: without a socket of the
  family, or without `::1`, its socket checks are skipped.
* The test must compile without warnings on Rune.

## Deviations

```
config-glob | label-glob | CATEGORY | reason
native:smlnj-legacy@110.99.9 | Real.fmt/* | HOST-BUG | prints ~0.0 as 0.0
```

Categories: `RUNE-DEV` (Rune departs from the specification, or does not
implement the member yet), `HOST-BUG` (the host departs from it), `HOST-ABSENT`
(the host lacks the member), `HOST-FLAKY` (the host fails the check only
sometimes, or only on some machines: for an ordinary user and not for
root), `SPEC-AMBIGUOUS` (the specification allows both behaviours; the
reason states the reading the test takes), `WIDTH` (follows from the
precision of a type), `XC1-NA` (not meaningful for Rune's library on a host),
`XC2-NA` (not meaningful for a host's library on Rune, or not made by its shim),
`HOST-HANG` (the host's run of the check never ends, for its own bug: the
sections of the test that hold a check the line names are not run in its
configurations, and their checks are reported as `SKIP`, where each would
wait for its time; the line names the host's version, so that a new one runs
them again, and `RUNE_HOST_HANGS=run` runs them all the same, where the line
explains their failures, a check that still hangs runs the test out of its
time, `@load/TEST`, and the line is stale when they pass).
A line that stops matching a failure is an error, so fixed deviations must be
removed; a `HOST-FLAKY` line is exempt. Besides checks, a label can be `@section/TEST/NAME`
(a section that does not load), `@load/TEST` (a test that does not load or
runs out of time) or, for `rune` only, `@absent/TEST` (a test that needs a
structure Rune lacks). A `RUNE-DEV` or `SPEC-AMBIGUOUS` line for `rune` holds
for the `xc1` configurations too, which run the same library source.
A line for `native:HOST` or `*:HOST` holds for `xc2:HOST` too, which runs
the host's library source (it need not match there: a bug of the host's
compiler does not reach xc2); an `xc2` line records a difference, of the shim
or of the compilers, or a bug of the host's library that only xc2 shows.
