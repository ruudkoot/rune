# rhc

rhc is a compiler of Haskell 2010 and of Haskell 98: the Haskell 2010
Report, and the Revised Report of December 2002 with its eighteen published
errata applied, each with the extensions of GHC's that rhc reads (*A
module's language*, below). A command line that names no language is of
Haskell 2010, and `--language=haskell98`, or `RHC_LANGUAGE=haskell98` in
the environment, makes it Haskell 98's. It is written in Standard ML and
built by Rune alone (`make bin/rhc`; `rhc.build`), and it shares Rune's
compiler from Mid on: a Haskell program is read, named, checked and
desugared by rhc's own front end into Core, a typed lazy language of rhc's,
which Core to Mid lowers to Mid, and from there Rune's passes, `Lower` and a
target make the same bytecode an SML program becomes, run by the same
`bin/runevm`. How the parts fit is in [architecture.md](architecture.md),
*rhc*; the plans it was built to are
[plans/language/haskell98.md](plans/language/haskell98.md), and
[plans/language/haskell2010.md](plans/language/haskell2010.md) for Haskell
2010, a module's language and the extensions.

`make dist` ships rhc (`lib/rhc/rhc.rbc`), its libraries
(`lib/rhc/haskell98`, `lib/rhc/haskell2010` and the runtime layer both
take, `lib/rhc/runtime`) and its precompiled snapshot of both
(`lib/rhc/rhc.layer`)
in both the Linux and Windows distribution archives, with launchers (`rhc` on
Linux, `rhc.cmd` on Windows). `make install` installs them too when
`bin/rhc.rbc` has been built (`make rhc`).

## Running a program

```
bin/rhc Main.hs                    # check it and run it on Core's interpreter
bin/rhc Main.hs -- one two         # with the arguments getArgs gives
bin/rhc Main.hs -o prog.rbc        # compile it to register bytecode
bin/runevm prog.rbc one two        # and run that
bin/rhc --target=stack Main.hs -o prog.rbc && bin/runevm-stack prog.rbc
bin/rhc --typecheck-only Main.hs   # check it, and run nothing
```

Each is of Haskell 2010, rhc's default, unless `RHC_LANGUAGE` names
another; `--language=haskell98` makes any of them Haskell 98's.

A program is a file and the modules it imports. A module `M` is the file
`M.hs`, or `M.lhs`, a literate file, beside the first file given; failing
that, the library's module `M`. The first file's module is the program's,
which must be `Main` and export `main`, of a type `IO t` (5), or of one
with an instance `IO t`, `forall a. a` or `Monad m => m ()`, which runs
at that instance, its context's dictionaries made there, as GHC's does.
That type is taken before Rule 2's defaulting (4.5.5), in GHC's order
(D43; `tests/hs/readings.md`, R160), so `main = return ()` with no
signature is at `IO ()`, and `main = return 1` too, its `Num` then
defaulted. A cycle of modules is allowed and compiled as one unit (5.7
leaves it to the implementation; D30).

`bin/rhc` is a script that runs `bin/rhc.rbc` on `bin/runevm` and gives it
`--share` (where the library is) and `--snapshot` (the library compiled
once, below). Run `bin/runevm bin/rhc.rbc` directly and both are yours to
give.

A run on the interpreter and a compiled program end alike: with status 0, or
the status `exitWith` gives, or, where the program meets a bottom (`error`,
a failed pattern, `undefined`, an uncaught `IOError`, a suspension forced
while it is evaluated), a line `rhc: bottom: KIND: MESSAGE` on standard
error after what it printed, and status 1. `getProgName` is the program
file's base name without its extension: the `.hs` file's on the
interpreter, the bytecode's when compiled.

`Int` is 63 bits wide, and its arithmetic is modulo 2^63, as chapter 18 of
the 2010 Report says of `Int`, in both modes (the haskell2010 roadmap's
D21, superseding the haskell98 roadmap's checked `Int`): `maxBound + 1` is
`minBound`, and so is ``minBound `quot` (-1)``; a division by zero, and
`succ`, `pred` and `toEnum` past the bounds, are errors. `Integer` is
unbounded. A string
literal's list is made a cell at a time as it is read (D24).

Defaulting (4.3.4) takes a variable whose classes are all standard and one
of them numeric: a standard class is one of the program's library, the
Prelude's or a module's of it, by the library's descriptor, with no list
of names, and a numeric one is `Num` or has `Num` among its superclasses
(the haskell2010 roadmap's D20). So a 98 program's are 98's library's,
`Ix` and `Random` among them, and a 2010 program's are 2010's, where
Data.Bits's `Bits`, whose superclass is `Num`, takes part:
`print (shiftL 1 3 .|. 1)` defaults to `Integer` and prints 9, which GHC
refuses as ambiguous (its `Bits` has no `Num` superclass;
`tests/hs2010/readings.md`, N9). `(Num a, Storable a)` defaults to
`Double`, Foreign.Storable having no instance at `Integer`
(`lib.foreignstorable.inst.storabledouble_default`), which GHC refuses as
ambiguous (`Storable` is not among the classes its defaulting takes).

## The snapshot, `--whole` and units

A program's compile would spend most of its front end on the library: the
Prelude's closure alone is fourteen modules. So `make bin/rhc` compiles each
language's library once, from a `Main` of that language that imports every
module of it (`--library-modules`), into one store: the snapshot,
`bin/rhc.layer`. The library is in a unit's configuration, so the snapshot
holds Haskell 98's and Haskell 2010's units side by side, and `bin/rhc`
names it whatever `--language` says (the haskell2010 roadmap's D1;
`hs/snapshot/languages` in [testing.md](testing.md)). Every check, run and
compile of `bin/rhc` takes the library's units from it, read only, and
reads, names, checks and desugars the program's own modules alone, a group
of its module graph at a time, each from the interfaces of those before it;
its Core is what `main` reaches of the units, which compiles to the bytes a
whole compile makes. At level 2 HsLint checks each unit after what it found
of the units before, the library's kept in the snapshot.

The program's own units are kept too, in a store of its own: `.rhc`
beside the program's file, as Rune keeps a build's in `.rune`. A check, a
run and a compile each keep the units they make, and take a unit from
there the next time wherever everything it read of the units before it is
as it was; a compile with `-o` keeps its bytecode too, by the units it
links (the link's memo). With nothing edited every unit and the link are
taken, and only an edited unit and the units that read what changed are
made again.

- `--whole` reads, checks and desugars the library as well, with the
  program, as the reference the snapshot is held to (`hs/snapshot/*` in
  [testing.md](testing.md)). No option of the command line reaches the
  library, which is read under its own language (*A module's language*,
  below), so none goes whole.
- The order of a match changes the library's Core, so the snapshot holds
  the library's units in each, the Report's for `-O0` and `-O1` and
  Sestoft's trees for `-O2` (below). `--strings=whole` changes it too, and
  so do `--unfoldings` at `-O2` (its units' interfaces), `--guards=opaque`
  at `-O2` (a 2010 module's pattern guards) and `--selectors=generalised`,
  and the snapshot holds none of their units: they are made at the first
  compile, and kept
  in the program's store (below).
- `--store DIR` keeps the units in `DIR` in place of `.rhc`, and so does
  the environment's `RHC_STORE`, where an empty one keeps none;
  `--no-store` keeps nothing and takes the program's units from no store
  (`--store` before `RHC_STORE`, `--no-store` before both). The tests run
  with `RHC_STORE` empty ([testing.md](testing.md)). `--whole`, and the
  options that go whole, keep nothing either.
- `--layer DIR` adds a store read and never written, after the store and
  before the snapshot; `--show-units` says of each unit, and of the link,
  whether it was compiled or taken. `--units` is what every check and
  compile of Haskell is, and says nothing more of one; of Core it compiles
  each `--read-core` file apart (below).
- `--verify-store` takes nothing from the store: it makes every unit and
  the link, as a compile without a store does, and holds each entry that
  stands for one of them to what making it gave, byte for byte, failing
  where one is not (Rune's `--verify-cache`, [units.md](units.md)). An
  entry of the store that does not hold what its hashes say is no entry,
  and is removed; one of a layer, which rhc does not write, stops a compile
  that took it, saying which.
- The store is kept small as Rune's is: at most once a day a compile drops
  what no compile has taken for a week, and past 4 GiB what was taken
  least recently ([units.md](units.md), *The store*). Two compiles at once
  on one store are safe, as two builds on one `.rune` are: an entry is
  written whole or not at all, and each compile takes what it finds.
- A store keeps one configuration for each rhc and set of the options its
  entries depend on. `rhc --prune-store DIR` drops every configuration of
  another rhc, file by file as the store's own trim drops what it drops;
  make does it to `bin/rhc.layer` after each build of rhc, so the snapshot
  holds this rhc's entries alone.

How a unit is kept, what its usages hold and what its compile costs are in
[units.md](units.md), *rhc's units*.

## Options

`bin/rhc --help` prints them all. By what they do:

**What to do with a file.**

| Option | What it does |
|---|---|
| `FILE.hs` | check the program and run it on Core's interpreter |
| `-o FILE` | compile it to bytecode, through Mid, in place of running it |
| `-- ARG...` | the arguments of the program run on the interpreter, as `bin/runevm` takes them after its file |
| `--typecheck-only` | read and check it: names, fixity, kinds, types and classes; run nothing |
| `--desugar-only` | check it, desugar it to Core, CoreLint that, and run nothing |
| `--parse-only` | read the file and stop |
| `--print`, `--print-layout`, `--print-exact` | print it with every block in braces, by layout, or byte for byte from its tree |
| `--dump-tokens` | print its tokens after layout, one a line |
| `--dump-ast` | print its tree; `--no-spans` leaves out where each node is |

**The dumps,** each of a program read whole, the library with it:

| Option | What it prints |
|---|---|
| `--dump-names` | the exports, fixities and instances of the program of `FILE.hs...` and of the library, and its errors of names, sorted |
| `--dump-types` | the type of each top-level value of the program's modules |
| `--dump-evidence` | the checker's evidence records: each overloaded use's dictionaries, each binder's type |
| `--dump-derived` | the methods of the program's derived instances |
| `--dump-binders` | each local name of the program's own modules: a line for each binding site and use |
| `--dump-hslint` | the type HsLint's second inference gives each binding of the top level, and the defaults it chose; `--dump-hslint=library` the library's unsigned ones too |
| `--dump-iface` | each module's interface: its items' text and fingerprints |
| `--dump-usages` | what each unit reads of its imports |
| `--dump-language` | each module of the program, its edition and the names of its language, a line each (*A module's language*) |
| `--dump-after=STAGE` | what a stage makes: `read`, `desugar` (the program's Core), `coretomid` (Mid's text), `mid`, a pass on Mid, `lower`, `registers` or `stack`, or `all` |
| `--pass-stats` | the time and size of every stage, and of every check at the end (`check corelint`: CoreLint on the program's Core, after `desugar`), on standard error |
| `--pass-stats=count` | and the instructions each stage and check ran and the bytes it allocated, where the runtime counts them (`runevm` does), as rune's does |

**The language, names and modules.** Each but `--by-interface` is a step
of the program's setting, which every module of the program starts from
and the library never sees (*A module's language*, below).

| Option | What it does |
|---|---|
| `--language=haskell98\|haskell2010` | the edition every module of the program starts from, and the program's library, `DIR/EDITION` of `--share` (the haskell2010 roadmap's D1); `RHC_LANGUAGE`'s where none is given, and `haskell2010` where neither is (below) |
| `-XNAME`, `-XNoNAME` | a feature of the language on or off in every module of the program, as a `LANGUAGE` pragma names it; `-XHaskell98` and `-XHaskell2010` an edition, which leaves the library to `--language` |
| `--cycle-default=module\|scc` | in a cycle of modules, each module's `default` declaration and Rule 2 at its end (the default), or the cycle's, an extension (D30) |
| `--dotted-names` | read a module name with dots, `Data.List`, as one, which Haskell 98's `modid` is not; module `A.B` is the file `A/B.hs` (D35): HierarchicalModules in the record |
| `--by-interface` | with `--typecheck-only`, check each group of the program from the interfaces of the groups before it, the library's computed too |

**Checks.** `--lint[=N]`, or `RUNE_LINT=N`, sets the level: `off`, or 0
to 3, a bare `--lint` being 2, and 0 where neither is given. From 0
CoreLint checks the Core the front end made, and Mid's checks run from
their levels as in a compile of Rune's ([ir.md](ir.md), *Levels*); at 2,
the level every test runs at, HsLint checks the program a second time and
holds the checker's evidence and the Core to it; at 3 Core's text is
printed, read back and printed again after every stage. A refusal at any
of them is a bug of rhc's.

| Option | What it does |
|---|---|
| `--hslint-claims=FILE` | at level 2, hold HsLint's inference to a record's claims, lines of the dump's form; `RHC_HSLINT_FAULT=RULE` corrupts one, for the tests of each rule |
| `--hslint-rules` | print the name of each rule of HsLint's comparison |
| `--lint-rules` | print the name of each rule of CoreLint |

**Code and the interpreter.**

| Option | What it does |
|---|---|
| `-O0` to `-O4` | the level of the optional passes (default 1), Mid's as Rune's ([ir.md](ir.md), *The optimisation levels*) and the Core simplifier's (below): none at `-O0`, the level of conformance, the Report's translation; `core-simplify`, `core-specialise` and `core-let-case` from `-O1`; the rest from `-O2` |
| `--passes=P,...` | run these optional passes, the Core simplifier's (`core-simplify`, `core-specialise`, ...) and Mid's, whatever the level, as rune's `--passes` does; the others' Core is made distinct first where `core-simplify`, which does that, is not among them; `--unfoldings` then writes none (ir-and-optimization M1) |
| `--with-passes=P,...` | run these optional passes, Core's or Mid's, beside those the level runs, as rune's `--with-passes` does: one the level goes without, or one that no level runs, all of which `all` names ([ir.md](ir.md), *Passes that no level runs*); in the link's configuration in the store, and `--unfoldings` then writes none |
| `--loopify=MODE` | where Mid's `simplify` puts a function that calls itself only in tail position, called once, at its call as a loop: `auto` (the default) where it pays, `on` wherever it may be, `off` nowhere; one of the settings of Mid's optional optimisations every front end takes ([ir.md](ir.md), *The optional optimisations' settings*), in the link's configuration in the store where it is not `auto` |
| `--inline-size=N`, `--specialise-size=N`, `--growth=P`, `--rounds=N`, `--flatten-join=on\|off` | the limits of Mid's `simplify` (`MidOptions`): the size of a function put where it is called, of one copied for the functions given it, how much inlining may grow a definition, the rounds over it, and whether a join's tuple parameters are flattened; each the level's by default (12 nodes at `-O1`, 16 from `-O2`; 64; 100%; 2 rounds at `-O1`, 3 from `-O2`; on), as Rune's ([ir.md](ir.md), *The optimisation levels*), and in the link's configuration in the store where a flag sets it (ir-and-optimization M2) |
| `--copy-budget=P` | the copies `mono` makes of a polymorphic function, for the closed types it is used at, at most P percent of the times it is used: 150 at every level by default, as Rune's ([ir.md](ir.md), *The optimisation levels*; ir-and-optimization M3) |
| `--native` | with `-o`, make this machine's code of the program too, in `P.nat` beside `P.rbc`, for `runevm --native`, or, where the file is not `P.rbc`, an executable; a function that makes, forces or updates a suspension is left to the JIT ([native.md](native.md), *The other front ends*); of Core read with `--units`, with `--link=whole` alone |
| `--native=TARGET` | the same for another machine: `x86_64-linux`, `x86_64-windows` or `aarch64-linux` ([native.md](native.md), *The targets*) |
| `--runtime DIR` | what an executable is linked with (`librunevm.a`, `native-link.txt`), which `bin/rhc` names |
| `--eta=E` | the Core simplifier's eta-expansion (D48): `pedantic`, the default, the Report's, or `ghc`, GHC's default, which departs from the Report (below) |
| `--simplify-stats` | the Core simplifier's rewrites, by kind, on standard error |
| `--no-cheap-eagerness` | at `-O2`, leave a let of a cheap and total expression a suspension, which the Core simplifier's `core-cheap` makes a case (D51) |
| `--strictness=S` | at `-O2`, `on` (the default): workers and wrappers of the strict parameters (the haskell98 roadmap's M24); `off`, for E3's L2 step |
| `--unfoldings` | at `-O2`, and not with `--passes` or `--with-passes`, write each unit's unfoldings and its functions' strictness signatures into its interface (the haskell98 roadmap's M23, M24), which no client reads yet; off by default, an entry with them kept apart from one without in the store |
| `--fuel=N` | make no more than N rewrites of the passes, Core's and Mid's, to find the one that breaks a program |
| `--target=T` | the bytecode: `registers` (the default) or `stack` |
| `--thunks=c` | suspensions in Mid by form C's primitives, the one form there is |
| `--match=M` | the order of a match: `report`, the Report's, a clause after another, the default at `-O0` and `-O1`; or `sestoft`, decision trees that make no test the tests made decide, the default at `-O2` and above (D34, below) |
| `--guards=G` | in Haskell 2010, where a match is Sestoft's trees, a clause's pattern guards: `tree` (the default), a guard `p <- v` of a variable of the clause's patterns a test of the tree, so that no clause after it tests again what it tested (the haskell2010 roadmap's D14, C; below); or `opaque`, each guard in its clause's right-hand side, as the Report's order has it, the trees' oracle; an entry so compiled kept apart from one without in the store |
| `--selectors=S` | a local pattern binding the checker generalised, of two variables or more: `monomorphic` (the default), each variable a lazy match of its own (the Report's rule (d)); or `generalised`, the binding one tuple of its variables' components at every type, as its value is one suspension, and each variable that tuple's selector at its own types, marked for the collector (D17's C); off by default, an entry so desugared kept apart from one without in the store |
| `--selector-shapes=S` | `on` (the default): a suspension whose code takes a field of a local by its shape -- `fst`, `snd`, a record's field, or `case p of K x1 ... xn -> xi` of a data type of one constructor -- is marked a selector at Core to Mid, as GHC's selector thunks are (D17's C); `off`, the desugaring's marks of pattern bindings alone. Core to Mid runs at the link, so a link's entry in the store holds it, where it is off; a unit's entry, Core, is the same either way |
| `--strings=S` | a string literal's list: `lazy`, a cell as it is read (the default), or `whole`, for D24's measurement |
| `--fault=F` | a fault of Core to Mid made on purpose, for the tests of what catches it |
| `--steps=N` | stop the interpreter after N steps, a bottom |
| `--depth=N` | the deepest the interpreter's stack may go (default 10,000,000) |

**Units and stores.**

| Option | What it does |
|---|---|
| `--units` | of Core, with `-o`, each `--read-core` file a unit, compiled apart and linked; a program of Haskell is compiled a unit at a time without it |
| `--store DIR` | the store a unit is kept in and taken from, in place of `.rhc` beside the program; of Core, with `--units` |
| `--no-store` | keep nothing, and take the program's units from the layers and the snapshot alone |
| `--layer DIR` | a store a unit is taken from and never kept in |
| `--show-units` | say of each unit whether it was compiled or taken |
| `--verify-store` | make every unit and the link, and fail where an entry that stands in the store or a layer is not what making it gives |
| `--link=whole\|units` | with `--units` over Core, join the units' Core and compile what `main` reaches whole, the Core simplifier's passes of the level included, to a whole compile's bytes ([units.md](units.md), *Two links*), or link each unit's code (the default) |
| `--desugar-units` | desugar a program a unit at a time and join the units, as a compile in units does, for its tests |
| `--canonical-core` | with `--dump-after=desugar`, print what `main` reaches of the Core, its types, then imports, then values, each by name: one program's Core in one form, whole or against the snapshot |
| `--prune-store DIR` | drop from the store `DIR` every configuration another rhc made |

**rhc itself.**

| Option | What it does |
|---|---|
| `--share DIR` | where the libraries are, `DIR/haskell98` and `DIR/haskell2010`, and the runtime layer both take, `DIR/runtime` (`bin/rhc` gives it) |
| `--foreign-library NAME` | a library a foreign import's symbol is looked for in, after the program's own namespace, by the name the system opens it by (`libz.so.1`); given again, in order (the haskell2010 roadmap's D27). A unit's configuration in the store holds them |
| `--ffi-profile=P` | the C ABI of Haskell 2010's `Foreign.C.Types` and of `Foreign.Storable`'s pointers: `native`, the host's (the default), or one of Rune's targets, `linux32`, `windows32`, `windows64`, `aarch64` or `ppc64` (*C types and profiles*, below) |
| `--library-modules` | print the modules a program may import of the library `--language` selects (Haskell 2010's by default), which make's snapshot imports: all but `Foreign`'s 14, whose units are the profile's |
| `--snapshot DIR` | the store the library's units are taken from, read only (`bin/rhc` gives it) |
| `--whole` | read, check and desugar the library too, not take it from the snapshot |
| `--read-core FILE` | read `FILE` as Core text; given again, the files make one program |
| `--generate-core=SEED` | print a well-typed Core program made from `SEED` (D55) |
| `--identity` | print rhc's identity, a digest of its sources, which keys its stores |
| `--version` | print the version and the identity |
| `--help` | print the options |

`RHC_INSTRUCTIONS`, set, has rhc print the bytecode instructions a command
took on standard error. `RHC_STORE` names the store a program's units are
kept in, in place of `.rhc`; empty, none (above). `RHC_LANGUAGE`,
`haskell98` or `haskell2010`, is the language of a command line that names
none, as `--language` names it, which wins over it; unset or empty, rhc's
default, `haskell2010` (the haskell2010 roadmap's D3); any other value is
refused. `bin/rune-test` sets it to `haskell98` for its jobs,
as do the wrappers of the runner's other entries ([testing.md](testing.md)),
so that a test that names no language is of Haskell 98 whatever the default.

**The Core simplifier.** At `-O0`, the level of conformance, the Core is
the desugaring's, the Report's translation taken literally but in two
things: a run of
clauses whose first patterns are each another constructor applied to
variables is one case, which forces what the clauses would (the
haskell2010 roadmap's D42); and a list comprehension is Wadler's
translation, as GHC's, not 3.11's `concatMap`: the list built onto its
tail, each generator a local recursive function over its list (the
ir-and-optimization roadmap's M11). At every level an enumeration's derived
`Eq`, `Ord`, `Enum` and `Ix` go by its constructors' tags (Core's
`con_tag` and `tag_con`), each method of one size whatever the number
of constructors, as GHC derives them (D42 too). From `-O1`, the default,
passes rewrite it before Core to Mid (the haskell98 roadmap's M23;
[ir.md](ir.md), *Above Mid*): `core-simplify` and `core-specialise` from
`-O1`, where they make nofib run 53.7% fewer instructions for 43.4% more
of the compile (ir-and-optimization D7 and D23, E12), and `core-let-case`,
with which it runs 1.7% fewer for nothing of the compile (R61); the others
from `-O2`, each of which costs more of the compile than it saves of the
run: `core-simplify`
(inlining, at most 400 bodies into a declaration in a round, or one for
every four nodes it had when the simplifier first met it where that is
more, D42; case of a known constructor, case of case, let floating, and
literals folded, `fromInteger` and `fromRational` at a known type among
them), `core-specialise` (an overloaded function copied at the dictionaries
a call gives it, the instance's methods then selected), `core-eta`,
`core-cheap` (a let of a cheap and total expression on values already
evaluated made a case, which makes no suspension: a comparison, `Double`
arithmetic, never `Int` arithmetic, which may raise, nor a call; D51;
`--no-cheap-eagerness` leaves it a let), `core-let-case` (a let whose body
is at once a case of its variable made a case of what the let is bound to,
which makes no suspension: what a function returned, matched and used
again) and `core-simplify-2`, after which `core-let-case` runs again. Each
is a stage: `--dump-after` names it, `--pass-stats` times it, and the lint
checks what it makes. Each takes time about linear in a datatype's constructors
and a match's clauses (the scaling guard,
[testing.md](testing.md)), in the Report's order as in Sestoft's trees:
the case a clause's failure is, put in the default of the clause before
it, merges with that one by what it was found to hold when it was made
(ir-and-optimization M2, which brought `core-simplify` to `-O1` and the
Report's order). Eta-expansion follows the pedantic rule by default: a binding
gains a lambda only where its expression is a value already, so that no
`seq` can tell. `--eta=ghc` takes GHC's default instead, through a `case`
and the I/O state, which departs from the Report: `seq` of a partial
application can converge where 6.2 says it is a bottom (D55's bottom probe,
`tests/hs/simplify/eta.hs`, which `hs/simplify/eta/eta` holds the default
to). It is an option to measure against, not a conformance mode (the owner's
decision of 2026-11-14).

At `-O2` a match is compiled by Sestoft's trees (D34, the owner's decision
of 2026-11-15): the clauses become one decision tree, which makes no test
the tests already made decide, in place of the Report's order, a clause
tried after another, each falling to the next. Both force what the
Report's order forces (3.17.2: left to right, top to bottom, guards in
order, `~p` lazy, a literal and n+k by the type's `==` and `>=`), and
`hs/simplify/sestoft` holds each to the other's result at every level. On
the corpus at `-O2` the trees run in 0.81 of the instructions and make
0.69 of the suspensions; their code is a little smaller and its compile
within 1%. `--match=report` keeps the Report's order at `-O2`, and
`--match=sestoft` takes the trees at `-O0` and `-O1`.

In Haskell 2010 a clause's pattern guard `p <- v`, where `v` is a variable
of the clause's patterns or of such a guard before it, is a test of the
tree too (the haskell2010 roadmap's D14, the owner's decision of
2026-11-24): made once the clause's patterns have matched, where the
Report's order makes it, so that a guard or a clause after it does not
test again what it tested. A clause with a `where` keeps its guards in its
right-hand side, since its bindings, made once for all of its guards,
would be made again for each test. `--guards=opaque` keeps every guard in
its clause's right-hand side, the Report's translation, and
`hs2010/guards` holds the trees to it ([testing.md](testing.md)).

## A module's language

Every module has a language (the haskell2010 roadmap's *Tracking language
settings*, D4 to D10): an edition, the Report of Haskell 98 or of Haskell
2010, and a set of rhc's features, which each stage asks of the module it
is working on: the lexer and the parser of the file they read, the graph of
the module that imports, the checker and HsLint of the module a binding
belongs to. It is resolved once, as GHC resolves a module's, from

1. the edition `--language` names, else `RHC_LANGUAGE`'s, else
   `haskell2010`, rhc's default (*Options*, the environment);
2. the command line's steps in order: `-XNAME` and `-XNoNAME`, and rhc's
   own options of the language, `--dotted-names` and `--cycle-default=`;
   `-XHaskell2010` names an edition;
3. the module's header, the pragmas before its first token, a literate
   file's once unlit, in the order of the text, their keyword in any case and
   their names as written: a `LANGUAGE` pragma's names, and of
   `OPTIONS_GHC` and `OPTIONS` the flags `-XNAME`, and `-cpp` as `CPP`.

The last edition named is the base; the steps are replayed over its own
names, the command line's first, a name turned on at once with what GHC
says it implies, one turned off leaving what it implied on (D5). In a module
whose edition is Haskell 98 the header's names other than the editions are
not read at all, as rhc read no pragma before (D6): only `-X` gives such a
module a feature. Haskell 98's own set has n+k patterns (NPlusKPatterns);
Haskell 2010's has DoAndIfThenElse (a semicolon before `then` and before
`else`, 3.6), EmptyDataDecls (a type with no constructors, which derives no
class but under EmptyDataDeriving, 4.2.1 and 11), ForeignFunctionInterface
(`foreign` a reserved word, and chapter 8's declarations: `foreign import`
compiled, `foreign export` refused, *Foreign imports* below),
HierarchicalModules, PatternGuards (a guard of qualifiers, `pat <- exp`,
`let` and booleans, 3.13), RelaxedPolyRec (a signature cuts a dependency, a
variable's of a pattern binding too, which is held to it, 4.5.1) and a first
line `#!` as GHC allows one (ShebangLine, rhc's own name), and n+k patterns
are off; both have the Report's rules that GHC
names (ImplicitPrelude, MonomorphismRestriction, DatatypeContexts,
TraditionalRecordSyntax, FieldSelectors, StarIsType). The setting of a
cycle, `--cycle-default=scc`, is a feature too, and a cycle's modules must
agree on it. A cycle's exports are the least fixpoint of chapter 5's
equations, rhc's one reading (`tests/hs/readings.md`'s R161): `--names`,
which offered the greatest, was removed in both modes as unsound (the
haskell2010 roadmap's D8, M30), and is refused as any unknown option is.

The names are GHC 9.14.1's, a closed table (D4, D7;
`tests/hs/language/names.tsv`): a name, or its `No` form, is supported, inert
(accepted, setting nothing of its own: ParallelArrays, TypeInType,
AutoDeriveTypeable, ImplicitStagePersistence, NoJavaScriptFFI, and
NoRelaxedPolyRec, which leaves a module of 2010 its dependency analysis, as
GHC does), or not supported, an error at the name, "which rhc does not
support"; a name of no row is an error too, with the nearest names rhc knows
(12.3). The editions GHC2021 and GHC2024 are refused wherever they are
written (D5), and so is Safe; Trustworthy and Unsafe are markers rhc
accepts, two unlike ones an error (C1). In a module whose edition is not
Haskell 98 rhc warns of a name GHC deprecates, of a flag of `OPTIONS_GHC` or
`OPTIONS` it does not read, and of a `LANGUAGE` pragma after the header,
which it does not read; on the command line, of a deprecated `-X`.

CPP (the haskell2010 roadmap's D12, its A) is off unless a module asks
for it: by `LANGUAGE CPP`, `OPTIONS_GHC -cpp` or `-XCPP` in its header, or by
`-XCPP` on the command line, the only way a module of Haskell 98 has it. A
module whose language, read from its header as above, has CPP is
preprocessed before it is lexed, by `lib/language/cpp`'s traditional
preprocessor over lines read as Haskell reads them (HsCpp): the conditionals
`#if`, `#ifdef`, `#ifndef`, `#elif`, `#else` and `#endif`, over C's integer
expressions and `defined`; object- and function-like `#define`, and
`#undef`, expanded in code and not in a string, a character literal or a
comment; `#include "FILE"`, beside the file that includes it and only within
the program's directory, the directory of the first file rhc is given
(`<FILE>`, an absolute name and a file outside it are refused); `#line`;
`#error`; and `#warning`, a warning. Every directive line and every line a
conditional skips is left empty, so that a line keeps its number, and a line
an `#include` inserts is said at the `#include`. rhc defines no macro: no
`__GLASGOW_HASKELL__`, and `MIN_VERSION_p(a,b,c)` is false for every `p`,
rhc offering no package. The header is then read again from CPP's text, as
GHC reads it, and that read gives the module its language, the first read's
warnings dropped. A literate file is unlit first as GHC's unlit does it
(C10): a line whose first byte is `#` kept for CPP, parting a program line
from commentary as a blank line does, and a `#!` line blanked; with CPP off,
rhc reads such a line as the Report does, as commentary. A unit's key holds
the module's text after CPP, so that an edit of what it includes makes it
again.

Of GHC's own names rhc reads the five of deriving that need nothing more
of its classes, each off in both editions until `-X` or a header names it;
the checker and HsLint each take them:

- DeriveAnyClass: a deriving clause names a class chapter 11 does not
  derive, and its instance has no method of its own, at the type less the
  parameters the class's argument takes, its context what the class's
  superclasses and its methods' default signatures need there, as GHC
  infers it.
- DeriveFunctor: `deriving Functor` maps the last parameter where a field
  holds it, as itself, as the last argument of a type (by that type's
  `fmap`), in a tuple, or as a function's result, and is refused where it
  stands anywhere else; its context is Functor of what applies to it.
- DerivingStrategies: a data type may have several deriving clauses, and
  a clause or a declaration may name its strategy: `stock`, chapter 11's
  scheme and DeriveFunctor's; `anyclass`, DeriveAnyClass's, which must be
  on; `newtype`, GeneralizedNewtypeDeriving's, which must be on. With none
  named, a class of the scheme is stock's, and any other anyclass's where
  DeriveAnyClass is on, else a newtype's by GeneralizedNewtypeDeriving where
  it is on.
- StandaloneDeriving: `deriving [STRATEGY] instance [CONTEXT =>] C (T a1
  ... an)` derives an instance apart from its type, with the context as
  written, which must give what the fields need: by the scheme for a data
  type of the modules compiled with it (a unit keeps no type's
  constructors), as anyclass's for any type.
- EmptyDataDeriving: a deriving clause derives Eq, Ord, Show and Read for
  a type of no constructor, by GHC's methods (any two equal, Show forcing
  its value, Read reading none); a declaration needs no name for it. Such
  a type is EmptyDataDecls', which Haskell 98's own set has not.

Three more need more of its classes, off in both editions too:

- GeneralizedNewtypeDeriving (or GeneralisedNewtypeDeriving): a newtype's
  instance is its field's type's, the field less the newtype's last
  parameters that the class's argument takes (a field that does not end in
  them is refused): its methods are those of that type's dictionary (Core's
  `Cast` of a dictionary, D37), its superclasses' dictionaries the newtype's
  own instances, and its context what that instance needs. With no
  strategy named, the scheme's classes stay stock's (E5's P18n) but Enum,
  which the scheme derives for an enumeration alone; with DeriveAnyClass on
  too, a class the scheme has not is anyclass's, with GHC's warning (C6).
- DerivingVia, which turns on DerivingStrategies: `deriving C via T` after
  a clause's classes, and `deriving via T instance ...`, derive the
  instance at T for the type, data type or newtype, whose representation T
  must have: the two the same where each newtype that differs is unfolded
  to its field, as GHC's Coercible has it without roles.
- DefaultSignatures: `default m :: [CONTEXT =>] t` in a class's body gives
  the default method of `m` a context of its own, its type the method's;
  an instance that takes the default gives that context at its types,
  refused where it cannot, and a class with one keeps it in its interface.

Under MultiParamTypeClasses a deriving clause gives a class of several
parameters its types before the data type, `deriving (C t1 ... tn)` in
parentheses, and a deriving declaration `deriving instance C t1 ... tn T`,
for the instance `C t1 ... tn (T a1 ... ak)`, found by matching: by a
newtype's field or a `via` type, whose instance at the same types gives
the methods, or as anyclass's. The types may name the type's parameters
the head keeps and variables of their own, none it drops. Without the
extension a type there is refused as before, with 2010's hint.

A newtype that Core to Mid would box, given fewer arguments than its
parameters somewhere or reaching itself, and that such a cast unfolds, is
made transparent in its unit: Mid keeps its datatype for the name, and its
values are its field's, made and taken apart by `unsafe_cast`, a fact of
the unit's interface (`newtype clear`). A program of Haskell reaches Core
to Mid whole, at its link; a box of another unit of Core's `--units`
cannot be cast through.

Past the Reports, rhc reads GHC's names of the extensions of classes, off
in both editions:
MultiParamTypeClasses, a class of several parameters, which turns on
ConstrainedClassMethods, a method's context on its class's variables, as
GHC's does; FlexibleInstances, an instance at any types, which turns on
TypeSynonymInstances, an instance at a synonym; FlexibleContexts, an
assertion on any types; UndecidableInstances, an instance's context past
GHC's Paterson conditions, a chain of instances at most 200 long; and
OverlappingInstances, every instance of the module overlapping and
overlappable, beside the pragmas `OVERLAPPING`, `OVERLAPPABLE`, `OVERLAPS`
and `INCOHERENT` after `instance`, which a module of Haskell 98 reads as
comments. A class of several parameters, or one with an instance not of
the Report's shape, has its instances found by matching, the most specific
chosen as GHC chooses it; in a module under MultiParamTypeClasses,
FlexibleInstances or FlexibleContexts a predicate no instance matches yet
is kept while it has a type variable, and a binding's inferred context
holds it. A class of one parameter, and one without functional
dependencies, has in an interface and a store the bytes it would have
without these names.

OverloadedStrings makes a string literal `fromString "..."`, of a
type of `IsString`'s, as GHC's does: the class is Data.String's, base 4.3's
module, which the 2010 library holds, with its one instance at `[Char]`
(Haskell 98's library has none, so that under `--language=haskell98
-XOverloadedStrings` the module is not found). A module under the name
imports Data.String with no name of it in scope; a string pattern there is
compared by `==`, as a number is. `IsString` at a list has `Char` elements
by a rule of rhc's, which stands for base's later `instance (a ~ Char) =>
IsString [a]`: `length "abc"` and `"a" ++ "b"` are Strings, and a use at
`[Int]` is refused, whatever instance a program declares. Defaulting
(4.3.4) learns GHC's three rules in a module under the name: `IsString`
counts with the numeric classes, String follows Integer and Double where
the module declares no default, and a `default` may name an instance of
`IsString`. A literal at String is the string itself, so that `print
"hello"` compiles to the bytes it does without the name.

FunctionalDependencies, which turns on MultiParamTypeClasses, reads
a class's dependencies, `class Collection c e | c -> e`. A predicate's
determined types are found by unification from an instance whose
determining types match its own, from the signature's context and from
another predicate of the binding, superclasses included, again until
nothing changes (improvement, Jones 2000, 6.2); a type is ambiguous only
where its context names a variable its own do not determine (6.3), such a
variable is generalised with them, and one the environment's determine is
not (6.4). Improvement from a given, where the context with an instance
or with itself would determine a type of the signature, is refused, as
GHC refuses it (D34). An instance of a class with dependencies keeps the
conditions of Sulzmann et al. 2007 (D35), each named where it is
refused: the Coverage Condition of each dependency, those of one left side
merged into one, which UndecidableInstances relaxes, for a dependency full
once merged, to the Terminating Weak Coverage Condition, its determined
types variables that the context's dependencies determine (so that
`Add a b c => Add (S a) b (S c)` is refused, as GHC's looping `Mul` is);
the Consistency and Bound Variable Conditions; GHC's Paterson conditions,
which UndecidableInstances does not lift for it; and no overlap, which rhc
does not support. Under FunctionalDependencies the context of an instance
of a class without dependencies may name a variable its head does not,
where the context's dependencies determine it from the head's.

Two names change how a declaration group is generalised, each by the
module of a binding (D10), and each off unless asked for, since each
changes valid programs (D36). NoMonomorphismRestriction turns off 4.5.5's
Rule 1 in its module: a pattern binding there restricts no group, so `big
= 2^64` is generalised and an Integer where it is defaulted, where under
the restriction a use at Int makes it an Int. A group across a cycle's
modules is restricted where any of its restricting bindings' modules has
the restriction. A group the restriction kept monomorphic, a pattern
binding that is not simple among them, is then generalised as any
unrestricted group is, with one context for all its variables (R21): a
predicate on a variable that some variable's type lacks is defaulted for
the group, or refused, where GHC gives each variable its own context, so
that `(a, b) = (1, 2)` makes a and b Integers, which GHC lets each be any
number, and a `where` recursive through a variable of its signature's
type `a` and another whose type lacks `a` has `a` defaulted and the
signature refused, which GHC takes; and a signature with a context for a
variable of a pattern binding that is not simple is still refused (R19),
where GHC takes it. A variable of such a group, exported and used where
its type is ambiguous in a module whose `default` differs, has the type
its own module's default gave it, where GHC's would default at the use
[inferred, not tested]. A refusal that names the restriction (a
signature with a context in a restricted group, a restricted variable
that a signature's variable would escape into, Rule 2's ambiguity, D30's
use in another module) ends with D11's hint, `NoMonomorphismRestriction`.
MonoLocalBinds generalises a local group, of a `let` or a `where`, only
where it is closed, as GHC does: each variable it names, its own aside, is
imported, of another module, or bound by a `let`, a `where` or the top
level with a closed type (no type variable left free when its group was
done, and its group closed or itself signed); a variable of an argument, a
lambda, a case alternative, a generator or a statement, and one of an
enclosing group still being inferred, is not. A group that is not closed
generalises nothing, its predicates left to the group around it. Groups
of the top level and explicitly typed bindings are generalised as before.

ExplicitForAll, ScopedTypeVariables, TypeApplications, AllowAmbiguousTypes
and InstanceSigs are off in both editions.
Under ExplicitForAll (which ScopedTypeVariables turns on) a signature's
type may begin with `forall a b.`, in a binding's, a method's, a local's
and an expression's signature, and then binds every variable it names but
those in scope; `forall` anywhere else in a type is refused (a type of
higher rank, RankNTypes), and without the name it is an ordinary variable,
as the Report has it. A module whose set is not Haskell 98's own numbers a
signature's variables as GHC does, a `forall`'s in its order and else left
to right over its context and then its type; Haskell 98's own set keeps
the order of the type first, Core's order of type binders, so that its
bytes hold. Under ScopedTypeVariables a `forall`'s variables stand over
its binding (or the expression), a class's over its default methods with a
method's own `forall`'s, or for a default at a default signature
(DefaultSignatures) with that signature's own `forall`'s, an
instance's head's over its methods, and a pattern's signature `(p :: t)`
binds a variable not in scope to the type it meets, where the pattern's
variables are in scope. A default signature's variables take its method's
order, each the method's that stands where it does in the two types,
whatever its name, so that the method's type with a context of its own
compares equal to the method's. Under
TypeApplications `f @t1 @t2` gives a variable or constructor its specified
variables in that order (`@_` leaves one to inference), each a type of its
variable's kind over the variables in scope: a value with a signature in a
module that numbers them so, a method (its class's first), a constructor
and a field (their type's parameters); a value with no signature, or of a
module of Haskell 98's own set, has none, and is refused. An interface
marks such a value where its type has variables, so a client in another
unit names the order its module wrote, and a module whose values have none
keeps its interface's bytes under either edition. `@` is a type argument
only with a space before it and none after (GHC's proposal 229); in a
pattern it is the Report's as-pattern. AllowAmbiguousTypes lifts 4.3.4's
rule on a signature's context and 4.3.1's on a method that does not
mention its class's variable. InstanceSigs lets an instance give a
method's signature, its head's variables in scope, which must be the
method's type at the instance up to its variables' names; GHC takes one
more general, and rhc refuses it. HsLint holds a signature's variables
rigid while it infers its binding, and reads the same scope and order.
A refusal one of the five names would accept gives D11's hint, in a module
of either edition: `forall a.` heading a signature's type
(ExplicitForAll) and `f @t` (TypeApplications), each at the `.` or the `@`
where a module, a block, a parenthesis or a list then wants its end; `::`
after a pattern in parentheses and a statement `p :: t <- e`
(ScopedTypeVariables); a signature in an instance (InstanceSigs); and
4.3.1's and 4.3.4's ambiguous types (AllowAmbiguousTypes).

ExistentialQuantification, off in both editions, turns on ExplicitForAll,
and lets a constructor of `data` begin
`forall a b.`, binding variables that are not its type's parameters (one
named as a parameter hides it), with a context on them: `data Showable =
forall a. Show a => MkShowable a`. A pattern of such a constructor, in a
`case`'s alternative, a function's clause, a lambda, a statement `p <- e`
of `do`, a comprehension's generator or a pattern guard, makes each type
it hides a rigid type of its own and its context given, in a scope one
level deeper around what the pattern scopes; at the scope's end what was
wanted of a hidden type must follow from that context, and a hidden type
that would leave the scope, in the type the scope gives or the
environment's, is refused by the checker's watch (Laeufer and Odersky's
escape check). The pattern may stand under a bang pattern, as a view's
result or within a signature's pattern. Refused as GHC refuses
them: a pattern binding of such a constructor and a lazy pattern of one,
a view's too, a `newtype`'s constructor that hides a type, and an instance
derived for a type with one; refused by rhc's rule that an or-pattern's
alternative binds nothing, one that takes such a constructor apart. Refused where
GHC accepts them: a constructor's context on a parameter of its type (a
GADT's local given, the roadmap's T4b, D37's (i)), a hidden type of a kind
other than `*`, a record constructor that hides types (the roadmap refuses
an existential's selectors; rhc its record syntax whole) and `K {}` that
builds one, and such a constructor in a type with a datatype context. A type
argument (TypeApplications, in a module of 2010) names such a constructor's
type's parameters and then the types it hides in its `forall`'s order, one
no field has among them, as GHC's. In Core a constructor's existentials are
its fields' free type variables beyond its type's parameters, its
context's dictionaries its first fields, and a `case` binds them by an
AltConEx alternative, which the simplifier does not reduce against a known
constructor; the matcher takes the clauses of such a pattern in the
Report's order. In Mid a hidden type is `any`, Mid's erased type (D12 of
plans/ir/mid-proposals.md), the fields of that type cast at construction
(`unsafe_cast`). HsLint checks the same
by its own rules, Laeufer 1996's CONS and PAT with the escape check.

RankNTypes, off in both editions, with
Rank2Types and PolymorphicComponents read as it, lets a polytype, `forall
a. t` or `context => t`, stand as a function's argument or result, a
constructor's field and a type synonym's right side, and a context or a
`forall` after a signature's context. An expression is checked against a
polytype where one is known, with simplified subsumption alone (GHC 9's):
an argument of a function or an operator whose parameter is one, a field's
value in a construction or an update, a clause or a lambda against its
signature's type, through parentheses, `if`, `case`, `let` and `e :: t`;
the polytype's variables are held rigid and its context given. A value of
a polytype is instantiated where it is used, and a pattern other than a
variable on one matches an instance of it; a pattern binding's variable of
a polymorphic field is polymorphic, and so is the variable an existential
constructor's polymorphic field binds, a pattern that hides types
checking each clause, lambda, alternative and pattern guard against a
polytype in its own scope. A `forall` in a function's result that
a pattern comes before is made rigid once for all its clauses, before
their patterns are matched (GHC's matchExpectedFunTys; T700 and tc148 are
of this form); a lambda's is refused. A type inferred, a `case`'s result's
or an unsigned function's, may have a polytype inside it (GHC's T18412),
never a type variable's instance: a type constructor's argument with a
`forall` (`[forall a. a]`), a type variable instantiated at a polytype
(`id` applied to a function of a polymorphic argument, and so `f $ x` for
such an `f`, which GHC's Quick Look takes), and a lambda's variable used
at two types with no annotation are refused (ImpredicativeTypes, which rhc
does not support). Core and Mid carry polytypes as type and dictionary
lambdas and their applications, with no box, a newtype of a polytype too,
which is erased as any other is. Mid is impredicative (the mid-proposals
roadmap's D1 and M1, `docs/plans/ir/mid-proposals.md`), so a lazy slot
whose type has a `forall` in it is a suspension of that type: a lazy
argument of rank 3 (`((forall a. a -> a) -> Int) -> Int`'s), and a rank-2
class method, which its dictionary holds lazily. A function whose result
is a polymorphic value that is no function (`Int -> forall a. Maybe a`)
is a function whose code makes a local function of unit over the
`forall`'s variables, called under a `let` at a scheme (D2); a variable of
a polytype is given whole where a polytype is wanted, an erased newtype's
constructor's field or its selector's result, forced at each type where
it is lazy. Two limits that the haskell2010 roadmap recorded are so
lifted; of GHC's 28 rank-N tests made programs, with every value
compiled, all run at every
level. A refusal of Core to Mid names the file and the value of the top
level it met it in (`Main.hs: error: rhc cannot compile this yet: in val
Main.f: ...`), not yet its line: Core's declarations carry no position. A
module with ExplicitForAll reads GHC's
`SPECIALISE instance` pragma as far as GHC's refusal of a nested `forall`
or context in its type (T18455), and no further: rhc specialises no
instance. HsLint checks polytypes by its own rules, after Serrano et al.
2020, section 4, without Quick Look, with GHC's inference holes for a
`case`'s and a function's type. An interface marks a type with a `forall`
inside it, and only such a type, so that no interface without one moves
(D9).

A unit's key holds each member's set in a canonical form, without the
edition, and Haskell 98's own set as nothing (D9): a store or a snapshot of
Haskell 98's keeps its keys, two spellings of one set share a unit, and no
unit made under one setting is taken by a compile under another. A header
kept in the store keeps its pragmas' names, and is keyed by the command
line's setting. The library is read under its own language, its
descriptor's, whatever the program's (`src/rhc/library.sml`): the
descriptor names the library's modules of the roles the stages name (the
Prelude, `Ratio`, `Ix` and the rest), its sources under `--share`, its
hidden modules and the modules it offers.

A module's edition sets its rules and never its library (the haskell2010
roadmap's D2): a module headed `{-# LANGUAGE Haskell98 #-}` in a
program of `--language=haskell2010` is read under 98's rules over 2010's
library, and one headed `Haskell2010` in a program of 98 under 2010's over
98's. Its import of a module that only the other edition's library has,
`Monad` or `List` from a module of 98 in a program of 2010, `Data.List`
from one of 2010 in a program of 98, is refused at the import, naming the
module, the program's library and the module's edition: "no module `Monad`
in this program's library, Haskell 2010's (--language=haskell2010):
`Monad` is Haskell 98's, and this module's edition, Haskell98, sets its
rules and never its library". rhc stops there, as GHC does, and does not
go on to what the import would have brought. A module of 98 reads no
dotted name, so of 2010's library it imports the Prelude and `Numeric`.

`--print` and `--print-layout` print the header's `LANGUAGE`, `OPTIONS_GHC`
and `OPTIONS` pragmas as written before the module, so that a print keeps
its language (D6), and `--dump-ast` begins with the module's language
where it is not Haskell 98's own; `--dump-language` prints each module of
the program, its edition and its names.

Of GHC's names that need nothing of the checker, rhc reads these, each
off in both editions until `-X` or a header names it. The parser reads
each into a form of its own, and the renamer
writes that in the Report's forms, so the checker, HsLint and the
desugarer see Haskell 2010 alone:

- LambdaCase: `\case alts` is `\x -> case x of alts`; `\cases`, whose
  alternatives each have the same number of patterns, maybe none, is a
  lambda that matches as a function's equations do (4.4.3.1). Both open a
  layout block, as `of` does. With it on, a lambda over a variable named
  `cases` is read as `\cases` (as GHC reads it).
- TupleSections: `(, e)` and `(e1, , e3)` are the functions of their
  missing components, in order.
- BlockArguments: `do`, a lambda, `let`, `if` and `case` are arguments of
  an application without parentheses.
- ParallelListComp: `[e | qs1 | ... | qsn]` zips the branches, each its
  own comprehension of the variables its qualifiers bind, which no two
  branches share; the shortest ends it.
- PostfixOperators: a left section `(e op)` is `op e`, where 3.5 makes it
  `\y -> e op y`: `seq` tells the two apart.
- NamedFieldPuns: a field alone in a record's braces, `C {f}` or `C {M.f}`,
  is `f = f` in a pattern, a construction and an update.
- ImportQualifiedPost: `import M qualified as N` is `import qualified M
  as N`.
- GADTSyntax, for the Report's constructors, which the parser itself
  writes as the Report's declaration: `data T a where { C :: t1 -> ... ->
  tn -> T a; ... }`, and a `newtype` so, each signature the constructors
  it names, whose result is the type declared of distinct type variables,
  named as it likes; its fields strict with `!`, or a record's, `C :: {f
  :: t} -> T a`; a constructor operator of two fields infix where the
  module declares its fixity, as GHC has it. A constructor with a
  context, a `forall`, an existential type variable or a result of other
  types is refused, ExistentialQuantification on or not: an existential
  constructor is written in the Report's syntax (below), and GADTs is not
  supported. `--print-exact` gives such a declaration back as it was
  written.
- MultiWayIf: `if | g1 -> e1 ... | gn -> en` is `case () of _ | g1 -> e1
  ... | gn -> en`, its guards a function's (3.13; a pattern guard where
  PatternGuards is on), bottom where none holds. As GHC has it, the guards
  open a layout context at the first `|` that has no semicolons: a line
  at its column goes on with the guard before it, and a line further left,
  or a token it cannot take, ends it. In braces, `if { | g1 -> e1 | g2 ->
  e2 }`, the guards have no semicolons either.
- QualifiedDo: `M.do`, one lexeme as `M.x` is, is a `do` block whose
  `>>=`, `>>` and `fail` are those `M` names, by 3.14's translation, each
  named only where it is used: `M.do {e}` is `e`, a `let` is a `let`, and
  `fail` is named only for a pattern that can fail, which, as GHC 9.4.7's
  renamer has it, is any but a variable, `_`, `~p`, and a tuple, `x@p`,
  `(p)` or `p :: t` of them: a constructor's pattern can fail, `()`'s
  among them. Under BlockArguments it is an argument as `do` is. Without
  it `M.do` is `M`, `.` and `do` (2.4), the Report's reading, which GHC
  refuses in every mode.

EmptyCase, off in both editions until `-X` or a header names it, allows a
`case` of no alternatives, `case e of {}`, and with LambdaCase a `\case`
(not a `\cases`, as in GHC). It forces `e`, through every newtype at its
head, and then fails to match; it has any type, which the checker gives
the desugarer where nothing else does, so that a type with no
constructors (EmptyDataDecls, 4.2.1) has its absurd:
`absurd v = case v of {}`.

GHC's names of records, off in both editions until `-X` or a header names
them, are the renamer's, which writes a record's fields as the Report's:

- DisambiguateRecordFields: a field of a construction or a pattern, `C {f
  = e}`, is the field of C's type that `f` names, or, written unqualified,
  C's type's field `f` in scope by any name, qualified or not; a field of
  an update, `e {f = e'}`, is among the fields `f` names alone.
- DuplicateRecordFields, which turns on DisambiguateRecordFields: types of
  one module may have fields of one name, each its own; the name alone is
  ambiguous, an export list names such a field by its type's list, and an
  update whose field is several types' is of the one type that has a field
  of each name it gives. GHC tells such an update, or a selector, by a type
  signature too, and rhc does not.
- RecordWildCards, which turns on DisambiguateRecordFields: `..`, a
  record's last field, `C {f1 = p1, ..}`, stands for each field of C not
  named before it and in scope by any name, which in a pattern binds the
  variable of its name, and in a construction is the variable of its name
  where a local binds one, a parameter or a `let`'s, the field otherwise
  left out. It is refused in an update, for a constructor of no fields,
  `C {}` too, as GHC 9.4.7 has it, and, unlike GHC, in a pattern binding
  of the top level, a class or an instance, whose variables would be the
  module's own; the uses of those it would have bound say nothing more.

KindSignatures, off in both editions until `-X` or a header names it, lets
the head of a `data`, `newtype`, `type` or `class` declaration give a type
variable its kind, `(a :: k)`: a kind is `*` or `k1 -> k2`, to the right,
in parentheses as liked. The kind inference of the declaration's group
(4.6) starts the variable at the kind written, in the checker, in HsLint by
its own reading and in Core's declaration of a data type, so a parameter
that nothing uses has that kind, not `*`. A type in parentheses may be
given its kind too, `(t :: k)`, wherever a type is written: the checker
and HsLint check the type at that kind, and it is otherwise the type
itself, so that a type variable with its kind is a type variable in a
context or an instance's head. A kind variable (PolyKinds) is refused
where written.

A kind may name `Type`, the kind of types, where Data.Kind's is in scope:
2010's library has that module, rhc's own, which exports `Type` alone, and
98's has none. The renamer knows it by the entity the name resolves to and
never by its spelling, so `K.Type` under `import qualified Data.Kind as K`
and a module's re-export of it are it too, and makes it `*`: a kind written
either way gives the same Core and the same interface. Any other name in a
kind, a type of the program's named `Type` among them, is refused where it
is written (a type as a kind is DataKinds'), and so is an import of
Data.Kind's `Constraint`, which the module does not export, as rhc has no
kind of constraints.

StandaloneKindSignatures, off in both editions until `-X` or a header names
it, declares a type's kind apart from its declaration, `type T :: k`, of a
type, or an operator in parentheses, that the module declares, once;
several types in one signature, `type T1, T2 :: k`, are refused, as GHC
refuses them. The kind gives the parameters the declaration binds their
kinds, before the inference of its group, so that one nothing uses has that
kind: a data type's or newtype's declaration binds all the parameters its
kind has, its kind then ending in `*`, and a synonym's right-hand side has
the kind left after those it binds. A kind a parameter writes is the
signature's. A class's kind signature, whose kind would end in Data.Kind's
`Constraint`, is refused. Its NoCUSKs changes nothing, as rhc has no kind
polymorphism for a complete kind signature to decide.

TypeOperators, off in both editions until `-X` or a header names it, lets a
type be written with operators, as GHC reads them: a symbol, `+` or `:+:`,
is a type constructor's, and a name between backquotes a constructor's, as
`Either` is, or a type variable's; an application of each binds as the
fixity declarations of the module and its imports say, a type operator
sharing its fixity with the value of its name and `infixl 9` where none is
declared, more tightly than `->` and less than an application, and HsFixity
makes each the operator applied to its operands, so no later stage sees
one. `(+)` alone in a type is the type constructor; a declaration's head
may be an operator's, `data a :+: b = ...`, `type (f :.: g) a = ...`,
`class a :=: b`, in parentheses with more parameters; an operator is a
fixity declaration's where the module declares it a type, and an import or
export list names one of a constructor's symbol in parentheses, `(:+:)` or
`(:+:)(..)`. There `(+)` is a value, with items or not, as GHC has it.
TypeOperators implies ExplicitNamespaces, which rhc does not support, so
the keyword `type` that would name a type there is refused where it is
written, naming both (the haskell2010 roadmap's C4): a type operator of a
variable's symbol, `+`, is imported and exported with its module's every
name alone.

LiberalTypeSynonyms, off in both editions until `-X` or a header names it,
checks that a synonym is applied to all its parameters after the synonyms
of a type are expanded, not before: a synonym given fewer may be the
argument of another that applies it to all of them, `type Apply f a = f a`
then `Apply Id Int`. It implies ExplicitForAll. A `forall` heading a
synonym's right-hand side, a polymorphic type through a synonym, needs
RankNTypes (above), without which it is refused where it is written.

GHC's names of strictness, off in both editions until `-X` or a header
names them, change what programs of
Haskell 2010 mean, so each is a probe's (`tests/hs/language`, `bang-*`,
`strict-*`, `strictdata-*`):

- BangPatterns: `!p` evaluates the value it matches, then matches `p`
  (GHC's strict.rst), as a function's argument, a lambda's, an
  alternative's, a statement's, a guard's, or nested in a constructor's;
  HsMatch evaluates it in the Report's order and in Sestoft's trees,
  where no test before it has. `let !x = e` and `where !x = e` evaluate
  `x` before the body, and `let !p = e` matches `p` against its value
  before it, what `p` binds staying lazy (SPLIT-STRICT); a strict binding
  of the top level, a class or an instance has no body, and is refused, as
  GHC refuses it. A `!` is a bang where a space or an opening token is
  before it and none after it (GHC's proposal 229), so that `a !b = a + b`,
  in Haskell 2010 the operator's definition, defines `a`, and `1 !2` is
  refused in an expression; `a ! b` and `a!b` are the operator still. A
  field's `!` is the Report's, whatever the spaces round it.
- StrictData: the fields of the module's `data` declarations are strict
  unless marked lazy, `~t`, a prefix occurrence; a newtype's field takes
  no mark, and `~` on a field is refused without StrictData, with the hint.
- Strict, which turns on StrictData: each match's outermost pattern is a
  bang (GHC's decideBangHood), a function's arguments, a lambda's, an
  alternative's, a statement's and a guard's `p <- e`, and each binding of
  `let` and `where` is strict; `~p` is lazy again, a nested pattern is
  left as it is, and the top level's bindings are lazy. The renamer
  writes the bangs and the fields' marks, so the checker, HsLint and the
  desugarer see bangs and strict fields alone. A derived instance's
  methods are made after the renamer and stay lazy, where GHC's are
  compiled under Strict too: with Strict, `fmap undefined (C 1)` of a
  derived Functor of `data T a = C ~a` is `C` of a bottom in rhc and a
  bottom in GHC.

Two of GHC's names of patterns, off in both editions until `-X` or a header
names them, change no program of Haskell 2010, which the byte-identical
sweep holds (the haskell2010 roadmap's D36):

- ViewPatterns: `(e -> p)` applies `e` to the value and matches its result
  against `p`, written in parentheses or as an element of a tuple's, a
  list's or a field's pattern (GHC's view_patterns.rst). The parser reads
  a pattern there first, and an expression where `->` follows it or no
  pattern reads. In `e` are the variables the patterns before it bind:
  those to its left in its pattern, and a function's or a lambda's
  arguments before it; a pattern binding's views see none of their own
  group's. A view applies `e` only where its result is matched, in the
  Report's order; Sestoft's trees match a clause with a view in that order
  where they reach it, and pass it over where what they know refutes it
  before the view. The checker records the type a view matches, which the
  desugarer reads. A view of a pattern binding of the top level may name
  the module's own values, which GHC's renamer has not in scope there.
- OrPatterns (GHC 9.12's, judged from its guide, or_patterns.rst, since
  9.4.7 has it not): `(p1; ...; pn)` matches where the first of its
  alternatives that matches does; an alternative binds no variable, and
  one that does is refused. What follows the or-pattern is made once, and
  a guard that fails after it tries no other alternative (no
  backtracking). A `;` of layout between alternatives counts as one.

The lexer's and layout's names, each off in both editions until
`-X` or a header names it, change how the lexer reads a literal, a `-` or a
symbol, and where a layout block opens. Off, rhc reads each as the Report
does, so `0b1` is `0` applied to `b1` and `1_000` is `1` applied to `_000`
(the roadmap's D39, though GHC refuses underscores in every mode):

- BinaryLiterals: `0b` or `0B` and binary digits, an integer.
- HexFloatLiterals: a hexadecimal literal with a fraction, an exponent of
  two `p`, or both, a float of its exact value: `0x1.8p1` is 3.0.
- NumericUnderscores: underscores between a literal's digits, and after
  its `0x`, `0o` or `0b`, which mean nothing.
- NegativeLiterals: a `-` before a digit, with no closing token before it
  (an identifier, a literal, `)`, `]` or `}`), is the literal's, so `f -1`
  applies `f` to -1. Such a literal of zero is `negate` of the literal
  without it, as GHC's is, so `-0.0` is -0.0.
- LexicalNegation: as NegativeLiterals, and a `-` with no closing token
  before it and an operand after it negates the operand, tighter than
  application, so `f -x` is `f (negate x)`; any other `-` is the operator,
  so `(- x)` is a section, and `- x` with nothing on its left is refused.
- MultilineStrings, GHC 9.14.1's: `"""` opens a string that runs over lines
  to the next `"""`; the indentation its lines after the first share is
  removed, its blank lines emptied and its first and last line ends
  dropped, before its escapes are read. A tab is allowed only in a line's
  indentation, as a step to a multiple of eight.
- UnicodeSyntax: `∷`, `⇒`, `→` and `←`, each a symbol alone, are `::`,
  `=>`, `->` and `<-`, and `★` in a kind is `*`. `∀` is `forall` under
  ExplicitForAll and refused without it, as GHC refuses it in a type; `⊸`
  is refused, as rhc does not read the linear arrow.
- NumDecimals: a float of integral value whose exponent, less its
  fraction's digits, lies between -100 and 100 is an integer literal, so
  `1e3 :: Int` is 1000.
- NondecreasingIndentation: a `do` block opens at the column of the block
  around it as well as at a greater one (10.3's `n > m`).

The Report's rules that GHC names are features in both editions' own
sets, so that only their `No` forms change a module:
NoTraditionalRecordSyntax refuses a record's declaration, construction,
update and pattern, NoDatatypeContexts a context on `data` or `newtype`,
NoStarIsType a `*` in a kind (where it is an operator, the kind of types
then Data.Kind's `Type`), NoFieldSelectors takes a field's
selector away (2010's 3.15.1): a field is then no value, its name alone
in an expression any other value of its name, and another value of the
module may have its name, and NoImplicitPrelude leaves out the Prelude's
implicit import (5.6.1), so that a module that does not import the
Prelude itself has none of its names in scope, unqualified or as
`Prelude.x`, and may declare its own. The Prelude is still in the
program, imported as by `import Prelude ()`: its instances are in scope
(5.4), and a literal, a literal's pattern, an arithmetic sequence, `do`, a
comprehension and the other syntax the Report gives by the Prelude's
classes and functions stand for the Prelude's, as in GHC, whatever is in
scope (RebindableSyntax, which would take what is in scope, is not
supported). The sixth is MonomorphismRestriction, whose `No` form
changes how a group is generalised (above).

## The library

The Report's libraries are in `share/rhc/haskell98`, its twenty modules in
the Report's own layout (D36): the Prelude as chapter 8 prints it, split
into `Prelude`, `PreludeList`, `PreludeText` and `PreludeIO`, and the
modules of chapters 12 to 27. Two modules are rhc's: `PreludeRuntime`, the
primitives the Report leaves to the implementation, and `PreludeEnum`, the
numeric enumerations the Prelude defines and Ratio uses, which chapter 5
does not let Ratio see where the Report puts them. They are in
`share/rhc/runtime`, the runtime layer the 2010 library takes too, with
`PreludeRuntime2010`, what 2010's alone has (the haskell2010 roadmap's
D25): each library's descriptor names the modules it takes of it, and a
module there has the identity of the library that reads it.
`pristine/` holds the code as the Report prints it; every place where rhc's
differs is an entry of `overlay.tsv`, with its ground: an erratum
(`errata.tsv`, all eighteen, each applied or said to be about prose), a
reading, a section of the Report or a decision of the roadmap (D37).
`LICENSE` says what was changed from the Report. A program cannot import
the modules chapter 8 keeps to the Prelude, `PreludeList`, `PreludeText`
and `PreludeIO`, nor rhc's own.

`share/rhc/haskell2010` is the Haskell 2010 Report's library, which a
program of Haskell 2010, rhc's default, reads: the Prelude, and the
sixteen modules it may import, `Control.Monad`, `Data.Array`, `Data.Bits`,
`Data.Char`, `Data.Complex`, `Data.Int`, `Data.Ix`, `Data.List`,
`Data.Maybe`, `Data.Ratio`, `Data.Word`, `Numeric`, `System.Environment`,
`System.Exit`, `System.IO` and `System.IO.Error`; the fourteen of
`Foreign`, the rest of Part II's 30: `Foreign.Ptr`, `Foreign.Storable`,
`Foreign.Marshal.Alloc`, `Foreign.ForeignPtr` and `Foreign.StablePtr`
(*Pointers and memory*, below), `Foreign.C.Types` (*C types and profiles*,
below), `Foreign.Marshal` with its `Array`, `Error` and `Utils`,
`Foreign.C.String`, `Foreign.C.Error` and `Foreign.C` (*C strings and
errno*, below), and `Foreign`, which re-exports `Data.Bits`, `Data.Int`,
`Data.Word`, `Foreign.Ptr`, `Foreign.ForeignPtr`, `Foreign.StablePtr`,
`Foreign.Storable` and `Foreign.Marshal`, as chapter 24 lists them (base's
`unsafePerformIO` not among them); and two modules the Report does not
have, `Data.String`, OverloadedStrings' class, and `Data.Kind`, whose
`Type` is the kind of types. A program imports the `Foreign` modules, and
the snapshot
holds none of them, since their units are a profile's: the library's
descriptor names them apart from the rest (`profiled`, not printed by
`--library-modules`), so that a module of Haskell 2010 in a program of 98
that imports one is refused naming its edition, as for `Data.List`. The
snapshot holds its units beside 98's (*The snapshot*, above), so a 2010
program takes them as a 98 program takes 98's. Its `Data.Char` is Unicode's: `generalCategory` and the
predicates over it, and `isSpace` Unicode's White_Space property (D26). The
arithmetic of its `Data.Int` and `Data.Word` types is modulo 2^n, n the type's
bits, as chapters 18 and 23 say: `Word` is 63 bits, the size of `Int`, and
`Int64` and `Word64` are 64 (D22). It is laid out as 98's: the code the Report
prints, the Prelude's four modules and `Data.Array`, `Data.Complex`,
`Data.Maybe` and `Data.Ratio`, is in `pristine/` as the Report's sources give
it, and every place where rhc's differs is an entry of `overlay.tsv`;
`corrections.tsv` lists the corrections of the text it is read with, the
sources' own and 98's errata; and `provenance.tsv` says where the code of each
module the Report prints none for comes from. Its modules' names are
hierarchical, as its language's are (D18): `Data/Ratio.hs` is the module
`Data.Ratio`, a directory whose name is a `conid` holding the modules named by
it and a dot, and one of another name, as `pristine/`, none.

## Foreign imports

A module of Haskell 2010 may import C's functions and variables (the
Report's chapter 8): `foreign import ccall
[safe|unsafe] "ENTITY" var :: type`, where `safe` and `unsafe` are read and
change nothing. The entity is 8.5.1's: `static`, a header ending in `.h`,
taken as written and not read, `&` and a C identifier, each optional and in
that order, the identifier the variable's name where it is left out, the
address of the C entity where `&` is; `dynamic`, a call through a function
pointer, of the type `FunPtr ft -> ft`; or `wrapper`, a Haskell function
made a C function pointer, of the type `ft -> IO (FunPtr ft)`. A static
import's symbol is looked up when the program first uses it, in the
program's own namespace (Rune's: the VM's executable and the libraries of
global scope, glibc's among them, but not what a C library keeps in its
static part, as glibc keeps `atexit`), then in each library
`--foreign-library NAME` names, in order, an IOError where none has it.

The types are 8.4.2's: the Prelude's `Char` (C's 32-bit unsigned),
`Int` (C's 64 bits: the 63 of rhc's `Int` sign-extended, and a result
reduced modulo 2^63, as `Int`'s arithmetic is), `Double`, `Float` (passed
as a `float`, never promoted) and `Bool` (an `int`); `Foreign.Ptr`'s
`Ptr a` and `FunPtr a`, an address (*Pointers and memory*, below);
`Data.Int`'s `Int8` to `Int64` and `Data.Word`'s `Word8` to `Word64`, at
their widths, `Int64` and `Word64` whole; and a newtype of a marshallable type whose constructor is in scope where
the import is, so that a newtype exported abstractly is marshallable in its
own module alone. A result may also be `()`, and an import's type `IO` of
its result. The checker refuses any other, and HsLint checks the rule again
(`ffi.marshal`).

An argument is forced when the call is made, left to right (8.4.2). An
`IO` import is an action, which the optimiser keeps in its place among the
program's; a pure import's call is made when its value is demanded, and
once for a value shared. An exception a wrapper's function raises while C
runs is kept, C given a failure value, and raised when the foreign call
that ran it returns (D31). The VMs run the imports over Rune's `foreign`
primitive, and a call whose arguments or result hold a pointer over
`address_call` (D29), and Core's interpreter (`bin/rhc Main.hs`) over the
same primitives, so a program that imports C runs both ways.

rhc refuses `foreign export` (8.4.4) and has no `HsFFI.h` (8.7): a program
of Rune's bytecode has no symbol C can call (D28). Their rows of the 2010
table, 8.4.4's and 8.7's and the export form's of 8.4, 8.5.1 and 10.5,
stay `Planned`, a gap declared in each row's `how`. rhc refuses a calling
convention other than `ccall`, and `stdcall` but on x86 Windows (D27),
which 8.4.1 allows ("All other calling conventions are optional"), so
10.5's `jvm`, `dotnet` and system-specific conventions are deviations on
the ground "conceded by the Report" (`syn10.callconv.2` and `.3`). A
callback C makes when no foreign call of the program runs, after the call
that was given it returned (an `on_exit` handler) or from a signal handler,
does not run Haskell: Rune refuses the entry and C sees the failure value
(D31's B; `ffi.ccall.wrapper.run`, a deviation on the ground "ambiguous").
Foreign.*'s fourteen modules, the Report's chapters 24 to 37, are the 2010
library's (*The library*, above, and the sections below).

## C types and profiles

`Foreign.C.Types` has the 26 types of the Report's chapter 28, each C type
a newtype of the type of `Data.Int` or `Data.Word` of its width and
signedness on the target, or of `Float` or `Double`, with every instance
28 lists derived from its representation's by GeneralizedNewtypeDeriving,
as base derives them, `Show` and `Read` among them, so that `show (CInt 5)`
is `5`; `CFile`, `CFpos` and `CJmpBuf` have no instance and are only the
targets of pointers. The constructors are exported, where 28's export list
names the types alone and base 4.3 exports them abstractly: 8.4.2 says the
module follows the convention of not exporting its newtypes abstractly
(T10:6911-6912), its list says otherwise, and the chapter's own examples,
`strlen`'s `CSize` and `sin` over `CDouble`, are marshallable only with
them: a reading of the contradictory text, not a deviation (N27 of
`tests/hs2010/readings.md`, the lead's ruling of 2026-12-15), which
`lib.foreignctypes.data.cint_constructor` pins and
`tests/hs/ffi/programs/Report8` runs.

The widths that differ between targets are a profile's, which
`--ffi-profile=P` names: Rune's targets'
(`docs/ffi/layout.md`), each one of `ffi/targets`'s layouts.

| Profile | Layout | `long` | pointer, `size_t` | `char` | `wchar_t` | `time_t` | 64-bit alignment |
|---|---|---|---|---|---|---|---|
| `native` on x86-64 Linux | `linux-x86_64` | 64 | 64 | signed | `int` | 64 | 8 |
| `linux32` | `linux-x86` | 32 | 32 | signed | `int` | 32 | 4 |
| `windows32` | `windows-x86` | 32 | 32 | signed | `unsigned short` | 64 | 8 |
| `windows64` | `windows-x86_64` | 32 | 64 | signed | `unsigned short` | 64 | 8 |
| `aarch64` | `linux-aarch64` | 64 | 64 | unsigned | `unsigned int` | 64 | 8 |
| `ppc64` | `linux-ppc64` | 64 | 64 | unsigned | `int` | 64 | 8 |

`CLong` and `CULong`, `CPtrdiff`, `CSize`, `CIntPtr` and `CUIntPtr`,
`CChar`, `CWchar`, `CClock` and `CTime` are the profile's; a pointer's size,
`Ptr`'s, `FunPtr`'s, `IntPtr`'s and `WordPtr`'s, and `Show`'s digits of a
pointer, two to a byte; and the alignment of a 64-bit integer and of a
`double`, which 32-bit x86 Linux puts at 4 in a struct. The rest are the same
on every target: `short` 16 bits, `int` and `sig_atomic_t` 32, `long long`
and `intmax_t` 64, `float` and `double` IEEE's. Each profile is a module of
rhc's, `ForeignProfile`, in `share/rhc/ffi/LAYOUT`, which a program cannot
import, of the representations and sizes: its facts are clang's predefined
types for the target, `ffi/targets`'s alignments and the C library's
`clock_t` and `time_t` (glibc's `long`; MSVC's `long` and its 64-bit
`__time64_t`), and `hs/ffi/profiles` holds each profile's sizes,
signedness and bounds to `ffi/targets`'s facts.

`native` is the layout whose facts the host's C has (`RuneForeign.abiFacts`:
the architecture, `char`'s signedness and the sizes of C's scalar types);
on a host whose facts are no layout's, a program that imports a module of
`Foreign.*`, each of which reaches `ForeignProfile`, is refused, naming
`--ffi-profile=P`, and a program that imports none compiles as anywhere.
A host's `time_t` and `clock_t` are taken as its layout's, Linux's or
Windows': rhc reads no system's headers.

**An `.rbc` carries no target.** Its header names the instruction set (its
fingerprint) and nothing of C: the sizes a program's units were compiled
with are in its code, the profile's, and the VM that runs it does C's
memory and calls at its own C's widths. So a program that uses C types runs
as C does only on a VM of its profile's C: `Ptr`'s `peek` reads a pointer
of the VM's width at the profile's stride. A program that imports no
`Foreign.*` module is the same bytes under every profile.

No unit's configuration in the store names the profile: the text of the
profile's `ForeignProfile` is what keys the units that read it, so a
library unit that does not reach it is the same under every profile, and
bin/rhc's snapshot, which holds no `Foreign.*` module, serves every profile
(`hs/ffi/profiles/snapshot`); one store holds the units of several profiles
side by side (`hs/ffi/profiles/store`).

## Pointers and memory

A `Ptr a` or a `FunPtr a` is a native address, a newtype of `Word64`
(`share/rhc/runtime/PreludeRuntime2010.hs`), 0 C's NULL (the haskell2010
roadmap's D29). A pointer C returns, a pointer a callback is given,
the address of a `&` import and a pointer read from memory, as `environ`'s
strings, are addresses alike, and `Foreign.Ptr`'s arithmetic is the
address's: `plusPtr`, `minusPtr`, `alignPtr`, the order of `Ord`, and
`Show`'s hex digits, two to each byte of a pointer, `0x0000000000001000` on
a 64-bit profile, as GHC's. `IntPtr` and `WordPtr` are newtypes of `Int64`
and `Word64` where a pointer is 64 bits and of `Int32` and `Word32` where it
is 32, the profile's, with base's instances.

`Foreign.Storable`'s `peek` and `poke` read and write at an address through
D29's primitives, which refuse an address in the null page (below 4096),
one wider than the machine's, or a range that wraps around, with a fatal
error of the VM's that names it (`address_peek_int: the address 0x0 is in
the null page`), compiled and on Core's interpreter alike. They know
nothing of an allocation's extent, so a peek past an allocation's end reads
what C would read there, and one far past it faults as C would:
`tests/hs/ffi/programs/FarPeek`, a peek a gigabyte past `getenv`'s string,
ends in a segmentation fault, status 139. The Report leaves both undefined
(35, 37). The instances are base's on the profile's target, each aligned
to its size but where the profile says otherwise: the Prelude's `Bool` (4
bytes, an `int`), `Char` (4), `Int` (8), `Word` (8), `Float` (4) and
`Double` (8); `Int8` to `Int64` and `Word8` to `Word64`; `Ptr`, `FunPtr`,
`IntPtr` and `WordPtr` (a pointer's size); a 64-bit integer's and a
`Double`'s alignment 4 under `linux32`; and the C types', their
representations'. An `Int` and a `Word` are 63
bits (D21, D22) stored in 8 bytes: a peek of 64 stored bits wraps modulo
2^63, as `Int`'s arithmetic does, and a poke writes the 63-bit value
sign-extended to 64 bits (zero-extended for `Word`), so that a poke then a
peek is the identity (`lib.foreignstorable.peek_instances` and
`tests/hs/ffi/programs/Wide`, a C value past 2^62 among them).

`Foreign.Marshal.Alloc`'s `malloc`, `mallocBytes`, `realloc`,
`reallocBytes` and `free` are C's own, and `finalizerFree` the address of
C's `free` (the roadmap's G19); `alloca` and `allocaBytes` take a zeroed
block from Rune's `foreign` layer and release it when the action returns or
raises. An allocation that fails gives `nullPtr`, as 31 says, where base
raises an IOError, and `reallocBytes p 0` frees `p` and gives `nullPtr`
(`lib.foreignmarshalalloc.malloc_blocks`).

`Foreign.Marshal.Array`, `Foreign.Marshal.Utils` and
`Foreign.Marshal.Error` are base 4.3's code over those: an array's
`malloc` and `realloc` C's, its `alloca` and `with`'s Rune's, released
however the action ends; `copyBytes` and `moveBytes`, and so `copyArray`
and `moveArray`, C's `memcpy` and `memmove` with a `CSize`, the
profile's `size_t`; and `throwIf` and its kin raise
the Prelude's `userError` (C's `errno` is `Foreign.C.Error`'s). Of
`Foreign.Marshal`'s own, `unsafeLocalState` is rhc's
`unsafePerformIO`, which the Prelude's handles are made with; an action
it is given that does more than 30 allows is undefined, as 30 says
(`lib.foreignmarshal.unsafelocalstate_pure`, and
`tests/hs/ffi/programs/ForeignMarshal` with C's `qsort`, `frexp` and `strlen`).

A wrapper's `FunPtr` is the address of the C entry Rune makes for it, until
`freeHaskellFunPtr` frees it. A pointer a callback returns reaches C as the
address it is, through an identity of Rune's that rhc holds until the next
callback's pointer result. Core's interpreter reaches D29's primitives
through `src/rhc/address.sml`, rhc's one unit annotated `allowAddress`
([ffi/addresses.md](ffi/addresses.md), *The interpreter's door*).

A `ForeignPtr` (29) is an address and a cell of its
finalizers, which `castForeignPtr` shares; a finalizer is C's function at
its address, called through a `dynamic` import. rhc's collector runs no
finalizer (D30's B): a ForeignPtr's finalizers run when
`finalizeForeignPtr` is called on it, or else when the program ends, after
`main` returns, after it raises an exception no handler takes, or at
`exitWith`, each once: a ForeignPtr's the newest first, as base runs them,
and of the ForeignPtrs the newest first. One a finalizer raises does not
stop the rest: `finalizeForeignPtr` raises again the first, once the rest
have run, and the end of the program drops it. The run at the end is a
list of actions of `PreludeRuntime2010`'s, which `Foreign.ForeignPtr`
registers its table with: a program whose modules include
`Foreign.ForeignPtr`, the units its link takes, has Core's `main`, the
desugarer's wrapper of its `main`, run that `main` under `rtMain`, which
runs the list after it returns or raises (`RhcDesugar.atExit`), and
`exitWith` runs it before it ends the program. That is the one criterion,
the program's modules, the same by units, whole, from a store and with
`--no-store`, and not what Core reaches, before or after the simplifier: a
program that imports `Foreign.ForeignPtr` and names nothing of it runs
under `rtMain` too, and any other program's `main` is the wrapper as it was
(`hs/ffi/ending`). Standard output is flushed before the finalizers run, so
that what the program wrote comes before what a finalizer's C writes, and
C's own buffers are flushed by the process's normal end, C's `exit`, both
VMs' and Core's interpreter's (`tests/hs/ffi/programs/Finalizers`,
`FinalizersExit`, `FinalizersRaise`). An end that is the VM's own, a fatal
error (a peek in the null page) or a signal, runs none. `mallocForeignPtr`
and its kin are base's portable ones, C's `malloc` with `finalizerFree`,
so their memory is freed at `finalizeForeignPtr` or at the end;
`touchForeignPtr` does nothing.

A `StablePtr a` (36; D30's (i)) is the number of a slot of a table of
values in Haskell (`share/rhc/haskell2010/Foreign/StablePtr.hs`), a newtype
of `Word64` as an address is: 8.4.2's basic foreign type, passed to C and
back as a pointer, as an argument, a result or a pointer's bytes of
memory, the profile's (`Storable`'s), and `castStablePtrToPtr` gives an address of the same bits,
which `castPtrToStablePtr` takes back. Slot 0 holds nothing, so that no
StablePtr is `nullPtr`'s. A value is held unevaluated, in a box at `()`'s
type, which Core's primitive `stable_cast` (Mid's `unsafe_cast`) gives back
at the value's own type; a freed slot is used again, and the table doubles
where none is free. A value the program never frees is held until it ends.
`deRefStablePtr` and `freeStablePtr` of a number the table does not hold, a
freed one among them, raise an IOError, where 36.1 leaves them undefined
(`tests/hs/ffi/programs/Stable`). An `&` import's type is a `Ptr` or a
`FunPtr`, not a `StablePtr` (8.5.1).

## C strings and errno

`Foreign.C.String`'s C strings are Latin-1, as base 4.3's are: the
functions of 27.1.1, which the Report says will one day use the locale's
encoding, are 27.1.2's, as it says they currently are, so a character is
one byte, the first 256 are representable (`charIsRepresentable`), and
`castCharToCChar` cuts a later one to its low byte. GHC's base has since
taken the locale's encoding, UTF-8 here, so GHC 9.4.7 differs in three lines
of `lib.foreigncstring.newcstring_latin1`. A wide string is UTF-16 where
the profile's `wchar_t` is 16 bits (`windows32` and `windows64`) and UTF-32
where it is 32, as base's is on Windows and elsewhere. The
functions that allocate raise an IOError where storage cannot be had, as
base's do, where `Foreign.Marshal.Alloc`'s give `nullPtr`.

`Foreign.C.Error`'s `getErrno` is the `errno` C left as the program's last
foreign call returned: the VM takes it then, before anything of its own
can change it (the roadmap's G28), and a callback's calls are calls too.
`resetErrno` sets C's `errno` to 0 through C's own pointer to it
(`__errno_location`, `_errno` on Windows), so that a call that sets none
leaves 0, as `strtol`'s success does, and makes that the last call's. The
errno symbols' values are the profile's system's: glibc's, the same on
Rune's four Linux targets, and the Windows CRT's, each -1 where the system
has none, as base's configure gives (`eBADRPC`, `eFTYPE` and seven more on
both, `eADV` and fifteen more on Windows alone), and `Eq` is base's, an
invalid value equal to none, itself among them. `errnoToIOError` makes rhc's own
IOError of a system's error, as a failing `openFile` raises: its kind by
the error's name (`ENOENT` and `ENOTDIR` does not exist, `EACCES`, `EPERM`
and `EROFS` permission, ...) and its text the location and the system's
message, `fopen: No such file or directory`
(`lib.foreigncerror.geterrno_guards`; the guards' retries over `EINTR`
and `EAGAIN`, on Linux, `tests/hs/ffi/programs/Errno`). `Foreign.C`
re-exports the three modules of C, as 25 says.

## Where rhc departs from the Report

rhc follows the text, the Report with its errata, unless the text is wrong,
contradictory, ambiguous, or conceded by the Report: a passage the Report
itself says implementations will not meet, advising programmers to avoid
the construct (D38, with the owner's decision of 2026-11-13, which struck
"cannot be implemented" as a ground). That every implementation does
otherwise is no ground. Each departure is a line of
`tests/hs/deviations.tsv`, of Haskell 98, or of `tests/hs2010/deviations.tsv`,
of Haskell 2010, its ground named and a test pinning what rhc does; the six
of both editions are lines of both:

| Ground | The departures |
|---|---|
| wrong | a line comment that ends the file with no newline (`lex.comment.line.eof`); a vertical tab in a line comment (`lex.any.linecomment`); in Haskell 2010, `0 ** y` of a `Float` or `Double` at a negative `y`, IEEE's infinity, where 6.4.3 as its sources correct it says 0 (`std.pow.undefined.h2010`) |
| contradictory | 2.7's implicit close brace against 9.3's Note 3 (`lay.note3.implicit`); a decimal literal of non-ASCII digits, refused (`lex.int.unidigit`) |
| ambiguous | the column a vertical tab moves to (`lay.col.vt`); a file with no lexeme (`lay.first.empty`); in Haskell 2010, a callback C makes when no foreign call of the program runs, refused (`ffi.ccall.wrapper.run`, *Foreign imports*) |
| conceded by the Report | in Haskell 98, fixity met while parsing: `do a == b == c` (9.3's parse-error rule, `lay.parseerror.fixity`) and `let x = True in x == x == True` (chapter 3's meta-rule, `exp.parse.letnonassoc`), each refused at fixity resolution, as 2010's text refuses them; in Haskell 2010, 10.5's calling conventions `jvm`, `dotnet` and the system-specific ones, refused (`syn10.callconv.2`, `.3`) |

Where the oracles (GHC, Hugs, nhc98 and others) disagree on a test, or agree
against the text, `tests/hs/readings.md` says what the text says, what each
does and what rhc follows, and `tests/hs2010/readings.md` too for the 2010
Report. Every statement of each Report is a row of its table,
`tests/hs/conformance.tsv` and `tests/hs2010/conformance.tsv`, with its
status and the tests that hold rhc to it (D53; [testing.md](testing.md),
*rhc's tests* and *Haskell 2010's table and suites*); what the Report
leaves to the implementation is decided there, row by row.

These are rhc's defaults. An option can take a compile outside the Report
where no default does: `--eta=ghc` breaks `seq` on a partial application
(*The Core simplifier*, above), and `--dotted-names` and
`--cycle-default=scc` are extensions (D35, D30).

## Diagnostics

- An error of the program's is a line `FILE:LINE:COL: error: MESSAGE` on
  standard error, every one the program has, in the order of its modules'
  groups and, in a file, of the source, and status 1. A file that does not
  lex or parse gives one such line.
- A library that does not compile, a module of it missing or a name of it
  that does not resolve (`--share`'s files, or a descriptor's), is not the
  program's error: a check or a compile stops before the program is
  checked, with `rhc: error: the library NAME (DIRS) does not compile, ...`
  naming its directories and the modules at fault, then each of its errors
  as `FILE:LINE:COL: error: MESSAGE`, and status 1. `--dump-names` and
  `--dump-types` print them among their lines (`ERROR`, `LIBRARY-ERROR`).
- A command line rhc does not take is `rhc: MESSAGE` and `rhc --help says
  what rhc takes`, status 1.
- A refusal of a construct that a feature or an extension would allow is
  followed by a hint line, `hint: ...`, in every module (the haskell2010
  roadmap's D11): what would allow it, GHC's name, one, any of several or
  all of several, which rhc does not support where it does not, and how to
  turn it on: in a module of Haskell 2010 a `LANGUAGE` pragma or `-X`, in
  one of Haskell 98 `-X` on the command line or `-XHaskell2010`, never a
  pragma, which such a module's header does not read. The first line is
  what it was; a hint is given only where rhc refuses already. rhc hints at
  n+k patterns, pattern guards, `then` and `else` after a semicolon, a data
  declaration with no constructors, `foreign import`, dotted module names
  and 4.5.1's signatures (R21), and at tuple sections, `\case`, a `case`
  or `\case` of no alternatives, a multi-way `if`, a pun in a record's
  braces, a second branch of a comprehension, an existential's
  `forall`, GADT syntax, a record's `..` in a pattern or a construction,
  deriving strategies, standalone deriving, `via`, the classes only an
  extension derives, a deriving strategy or a type of no constructor that
  needs another, a record or a data type's context under
  NoTraditionalRecordSyntax or NoDatatypeContexts, a `do` block or another
  expression as an argument without parentheses, an import's `qualified`
  after its module, contexts and instance heads of other forms, a class or
  an instance of several parameters, functional dependencies, an instance
  at a synonym, a method's context on its class's variables, an instance's
  context past the Paterson conditions or the Coverage Condition, a type
  variable of a declaration's head with its kind, `(a :: k)`, a type with
  its kind, `(t :: k)`, two definitions of a name that are fields of two
  types or a field and another value, a field named alone where its
  selector is gone (NoFieldSelectors), an ambiguous field of a record
  that the record's type, or the update's other fields, would tell, and a
  name not in scope that the Prelude's implicit import would have given,
  where NoImplicitPrelude left it out. Where
  Haskell 2010's first line already names what would allow it (`, which
  FlexibleContexts allows`), the hint says it again, with how to turn
  it on.
- A warning is a line `FILE:LINE:COL: warning: MESSAGE`, or `rhc: warning:
  MESSAGE` of the command line, on standard error, before the errors; rhc
  gives them of a module's header alone, in a module whose edition is not
  Haskell 98 (*A module's language*).
- A bug of rhc's, a check that refuses what the compile made, is `rhc: lint
  after STAGE: ...` (HsLint's with `[RULE]`), or `rhc: error: ...` from a
  compile in units, status 1. A program the checker accepts and HsLint
  refuses is one.
- A bottom while running is `rhc: bottom: KIND: MESSAGE` (above).

## What rhc does not do

- Any language but Haskell 2010 and Haskell 98 with the names of GHC's
  that `tests/hs/language/names.tsv` marks supported (*A module's
  language*): a name it marks not supported is refused, and so are GHC2021
  and GHC2024; none of Hugs'. No hierarchical module names in a module of
  Haskell 98 but by `--dotted-names`, and no module of a library but the
  two Reports', with 2010's `Data.String` and `Data.Kind`: no `IORef`, no
  concurrency, no package.
- `foreign export` and `HsFFI.h` (8.4.4, 8.7; D28), or a calling
  convention other than `ccall`, and `stdcall` on x86 Windows (*Foreign
  imports*).
- Optimise a unit with what its imports export: the Core simplifier and
  the strictness analysis work on a program's Core whole, and the
  unfoldings and strictness signatures a unit can write (`--unfoldings`)
  no client reads yet.
- Meet the 17 rows of `tests/hs2010/conformance.tsv` whose status is
  `Planned`: those of `foreign export` and `HsFFI.h` above, each a gap its
  `how` declares. Every row of `tests/hs/conformance.tsv`, 98's, is
  `Supported`.
- Read a dump against the snapshot or the store: the dumps read whole.
- Take a constructor with fields past position 65,535 of its type: its
  tag, its position among the type's constructors, is 16 bits in its
  object, so rhc refuses it where it is declared (the haskell2010
  roadmap's D42). A nullary constructor's tag may pass it.
