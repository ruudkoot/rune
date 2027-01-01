# Units

A program is compiled whole by default: every file of the Basis Library it
needs and every file it names are parsed, elaborated and translated into one
program, and the passes of [ir.md](ir.md) see all of it. That is what
production builds want, and it stays the default. This page is about the
other way, which the REPL, incremental builds and dynamic modules are built
on ([plans/incremental-compilation.md](plans/incremental-compilation.md)):
compiling a program a *unit* at a time.

## What a unit is

A unit is a file of top-level declarations, in the order the build gives
it: every file of the Basis Library that a program loads, every file of a
library beside it, and every file on the command line, each of them a unit
of its own. (A declaration typed at the REPL will be one too.) A unit is
compiled against what the units before it declared, which it sees as a
program sees the declarations above it, and nothing after it: incremental
compilation in the sense of SMLSC (Swasey, Murphy, Crary and Harper 2006),
and the order of the build is the order of the program.

`rune --units FILE...` compiles every unit in turn and links them into one
`.rbc`, which runs as the program compiled whole does: it prints the same,
exits the same, and an uncaught exception's trace shows the same frames
(`make check-units`, below). It is a different program all the same: of
another unit's functions only small ones are copied into a unit (*Compiling a
unit*, below), what a unit declares stays whether the program uses it or not,
some passes of a level do not run (*What a build in units goes without*), and
so its `--count` differs.

## Compiling a unit

The front end runs on one unit as on a program: its tokens are parsed with
the fixity the units before left, and its declarations are elaborated one
by one into the environment they left. Overloading and the literals are
settled at the end of the context `--overloading` names (by default each
declaration at structure level), as in a whole program; the flexible
records at the end of each top-level declaration, in the default mode of
`--flex-records` ([language.md](language.md), *Overloading*, *Flexible
records*), a file's end ending one; the free type
variables where the topdec ends, or at the end of the unit under
`--free-tyvars=later` and `later-monotype` (*Free type variables*); the
reports of the matches at the end of the unit. So nothing of a unit waits
on the units after it. Under `--flex-records=program`, which settles
flexible records at the end of the program, a unit settles them at its
end: a program that leaves one to a declaration of a later file then
compiles whole and not with `--units`.

The unit's declarations alone are then translated, and the passes run on
them with `Pass.whole` false: every top-level binding of a unit may be named
by a unit after it, so `Workers` keeps its wrapper and `Simplify` does not
put it in place where it is called once, since it is called once here
only. Inlining within the unit, specialisation and the rest are as in a whole
program. What no unit after it can name -- a copy of an earlier unit's
function, a function `Lift` or `Workers` made, a copy of `Mono`'s or of
`Simplify`'s (`Pass.laterNames`, which `Expand` says) -- is as in a whole
program: put where it is called once, or as a loop, and gone where nothing
uses it any more; `Shake`'s second run takes those alone in a unit. By
itself that made the compiler built in units 19% smaller, compiled 5%
cheaper (ir-and-optimization M9; counted).

`Lower` knows the functions of the top level of the units before, and a
call of one is a known call (`CALLK`) as in a whole program: such a function
gets an id after the unit's own functions, and so does the next unit's top
level, which this unit's top level calls last, in tail position. Globals,
constants, labels, files and the frames of inlined functions are numbered
from 0 in each unit, in the order the unit first names them.

What the units after a unit see of it is its basis (below), which holds no
code but the Mid of some of its functions: those the library or the program
marks, those that only apply a primitive, those of a few nodes, and every
function of no more than 64 that takes a function or tests equality at a type
variable (`Expand.keepValues`; [ir.md](ir.md), *Functors compiled once*). A
unit that names one has a copy of it, which the unit's passes specialise for
the types it is used at and the function it is given, and inline where it is
small, as in a whole program: `List.map` of a known function is a loop that
calls it directly, whichever unit `List` is in. Every other function of another
unit is called, by its worker (`Workers.across`): one that takes a tuple apart
is given the fields, and a curried one every argument its worker takes, with no
tuple and no closure made for the call. A global of an earlier unit that is an
int, word, char or nullary constructor is that constant; a slot of a dynamic
module, which a reload sets again, is read where it is used (`Ty.setAgain`;
[ir.md](ir.md), *What a `Mid` keeps*).

### What a build in units goes without

Each optimisation level ([ir.md](ir.md), *The optimisation levels*) runs the
same passes on a unit as on a whole program, but these
(`MidPipeline.wholePasses`; `rune --help` lists them), each of which asks
whether anything else names a function of the top level, which a unit does not
know of the units after it:

| From | What a build in units goes without | What it does for a whole program |
|---|---|---|
| `-O0` | `shake`, but of what the unit made for itself, from `-O1` | what nothing reaches is not compiled |
| `-O1` | `results` | a tuple a function returns goes in globals |
| `-O2` | `reworkers` | a tuple a loop carries is taken apart |

`loopify` and `once` put a function where it is called only where no unit
after the unit can name it, a function local to another in the source among
them; and of another unit a unit copies no function but those above.
`--units --whole` makes the whole program of the units' Mid, with every
pass of its level.

What that costs a program's run, in instructions at tier 2 against the same
program compiled whole at the same level (the VM as it runs by default, under
`perf stat -e instructions:u`; geometric means, on 2026-12-23, `-O1` with
`once` and `results` in it, `-O2` at the close of ir-and-optimization's M9, and
before M9 in brackets):

| Level | MLton's 49 benchmarks | `tests/perf`'s 16, each run 20 to 40 times over | The compiler, compiling itself |
|---|---:|---:|---:|
| `-O1` | 1.060 (1.191) | 1.060 (1.121) | 1.033 (1.141) |
| `-O2` | 1.075 (1.249) | 1.058 (1.176) | -- |

M9 meant units to run within 5% of whole at `-O1`, and no program past 1.5
times it. The compiler does. At M9's close MLton's benchmarks did too (1.037),
and `tests/perf` did not, for its short programs (1.054); since `once` and
`results` run from `-O1` again ([ir.md](ir.md), *The optimisation levels*)
neither does, and not because units lost by them: MLton's run 1.5% fewer
instructions in units with the two, but whole 3.6%, `tests/perf`'s 3.8% and
4.4%. One program is past 1.5, `pidigits` (1.86). `pidigits` and `intinf_fact`
(1.37) run 25 and 14 million instructions whole, and what they lose is most of
it their start: a program in units holds every function of the units it takes,
which the VM reads and checks, so that one that prints a line with `TextIO`
runs in 21.6 million instructions where the same compiled whole runs in 2.2.
Without the two, MLton's are 1.047 and `tests/perf`'s 1.041.

The furthest otherwise are, at `-O1`, `peek` and `count-graphs` (1.30),
`tensor` (1.28), `net_echo` (1.22), `fxp` (1.16) and `wc-input1` (1.13); at
`-O2`, `peek` (1.58), `tensor` (1.49), `knuth-bendix` (1.40) and `count-graphs`
(1.36). `peek`'s loop is given four functions made where it is called; with
`once` in a unit that call is not specialised for them, where a whole program
specialises it in the copy it puts in the caller's own one caller.

## Source modes

A source is read in a *mode* (`Source.mode`; the utf8 roadmap's D1): the
default, or Unicode text in an encoding, UTF-8 or Latin-1. A mode is a
file's and not the compile's. A unit's comes from:

* its build file's annotation, `ascii`, `unicode` (or `unicode=utf8`) or
  `unicode=latin1` ([build.md](build.md), *Annotations*); else
* the command line, `--unicode` or `--unicode=utf8`, and
  `--unicode=latin1`, the last of them given; else
* the default.

The encoding is taken only after an `=`: `--unicode latin1` names an input
file `latin1`, and one that cannot be read is answered "cannot read latin1
(did you mean --unicode=latin1?)". The Basis Library and the libraries
beside it (`--library`) are read in the default, whatever the command line
says. `Compiler.compile` reads in the default, and `Compiler.compileIn`
in the mode it is given, by the annotations' names. The REPL reads the
files it uses -- by `use`, `:reload` and its command line -- in the mode
of `rune-repl --unicode[=ENC]`, and what is typed as UTF-8 under
`--unicode`, whatever the files' encoding.

A unit's mode is in its key where it is not the default (*The cache*), so
that a unit read in one mode is not taken for one read in another (S63 of
`tests/incremental/SCENARIOS.md`).

The modes differ in what a literal holds ([language.md](language.md),
*Strings*). By default it holds ASCII alone, and `\U` is refused. Under
`--unicode` a raw character above 127 means its code point, which only
the wide types take, and `\U` is taken. Under `--unicode=latin1` the file
is Latin-1, made UTF-8 as it is read, and a raw character is its own byte;
a file that holds the UTF-8 of a character is refused as one that looks
like UTF-8. What else a source may hold raw is the same in every mode
(*Source text*).

The modes differ too in what a name holds ([language.md](language.md),
*Identifiers*). By default an alphanumeric identifier is ASCII. Under
`--unicode` and `--unicode=latin1` it may hold the letters, marks and
digits of `lib/unicode`'s identifier profile, in NFC, and the compiler
warns of what UTS #39 finds in the names unless `--no-unicode-lints`
is given. A library is read in the default, so what it exports is
ASCII, and a unit in any mode can name it (*A library's build file* of
[build.md](build.md)).

## The export basis

Once a unit is compiled, what the units after it need of it -- its
*export basis* (the incremental roadmap's D4) -- is written as bytes
(`UnitBasis.export`, `lib/compiler/driver/unitbasis.sml`; [bytecode.md](bytecode.md),
*A unit's basis*): the environment it declared, its fixity directives,
signatures, functors and overloading, and the compiler's tables of what it
declared: each value's scheme, each exception's argument, each datatype's
constructors, what each opaque type stands for, the primitives some of its
values are, its functions that may be called by name, and the constructors
the REPL prints a datatype's values by. A functor is compiled to a
function (*Functors compiled once* in [ir.md](ir.md)), and its entry is
its signature -- its parameter's, and the summary its declaration left,
the environment the body gave and the type names it made, by which every
application is typed (rule 54; [plans/functors.md](plans/functors.md)) --
and the global of its function, which the units that apply it call:
nothing of its body, so that a unit whose functor's body changed and whose
signature did not keeps its identity, and the units that apply the
functor are taken from the cache. The summary's values and exceptions are
named by placeholders, which are no names of the unit's. A functor marked
to be inlined ([build.md](build.md), *Inline functors*) has its
function's Mid written too, its positions in the unit's own source by
nothing but that, and a unit that expands it depends on it (the usage
`inl F`), by the hash kept beside it: of the Mid, of what the copies take
of the globals it names, and of its lines, of which the basis keeps only
the hash, so that a basis written again from what it loads as is the same
bytes. Some functions have their Mid written too, as the expansion leaves
it, for a later unit that names one to copy (`Expand.keepValues`;
functors-units' M10):

* one marked to be inlined ([build.md](build.md), *Inline functions*), with
  the functions of the unit it calls while the group is under 400 Mid nodes;
* every function that only applies a primitive to its parameter;
* every function of no more than 64 Mid nodes (Simplify's `specialiseSize`
  at the level) that takes a function -- its parameter, a field of it, or a
  later argument of a curried one -- or that tests equality at one of its type
  variables, with those of the unit's functions it calls that are such
  themselves or of no more than 12 nodes (`inlineSize`) (ir-and-optimization's
  M9, D8 A);
* every other function of no more than 6 nodes, half of `inlineSize`.

With them go the schemes of the unit's globals they name that nothing else
types (a copy's own), and their positions in another unit's source by that
unit's name. A session that loads the basis keeps each as those bytes
(`Expand.importedValues`), and each unit that copies one reads it: in HOL4's
session one in eight is ever copied, and as Mid, with the types they name,
they were 22 MB of the 127 MB of its saved image. In a body, a function that
is this unit's copy of an earlier unit's is that unit's, which a later unit
copies in its turn. A unit that names such a function depends on its body,
whose hash is in the fingerprint of the value (*Fingerprints*, below). The
tables give each instance of a body's datatype the layout the body fixed
(`Ty.pinned`), unless the unit expanded the application that named it (an
application of a functor the unit declares or marks, *The expansion* in
[ir.md](ir.md)), whose instance is laid out from its realised types.

In a unit's signatures and functors, an environment that is a structure
of a signature written before, renamed, is a reference to it
(functors-units' M11; `UnitBasis.version` 14). The reference gives the
signature by its unit -- an earlier one, or this one, whose signatures
come before its functors -- and its name, the path in it, and the
renaming: the image of each of the structure's own type names, and its
values' stamps and whether they are global where they are not the
structure's own. The structure is found as a fingerprint finds one it
names by reference (*Fingerprints*, below), or among the unit's own
signatures written before by its first value's stamp; a functor's
result, among the structures its parameter is written as references to.
A walk checks that reading the structure's names again makes the
environment -- the same type variables and type names but the
structure's own, the same constructors and exceptions -- and where it
does not, the environment is written whole. MLton's bases are 22 MB,
from 222 MB. A unit loaded against another of the same name (below)
reads a reference into that unit's signature, as it reads its other
names, by their paths: its usages hold, so the structure is the same but
for its names. Until functors-units' M7 a functor's body was parsed
again from the source on loading, and elaborated again by each unit that
applied it, which then depended on the unit that declared it and on what
the body's names were bound to.

Static analysis can also record lexical origins: source ranges for
bindings and the specification/implementation relation introduced by
signature matching. These origins are separate from value, exception and
generative type stamps. Exception replication shares a runtime exception
identity while introducing a distinct lexical name. Origins are written
to a sidecar, apart from the basis and from every hash: `UnitBasis.export`
gives it beside the bytes, `UnitBasis.load` reads it beside them in the
order the basis meets them, and a comment that moves a span moves no
identity. So a unit stands while the text of another moves, and what it
declares by a definition of that one (`structure S = A`) has as its origin a
reference to it, by its key there, with the place it had (`Env.Held`). A batch compile records none, so its sidecar is empty. The one
position a basis keeps is that of a body kept for a later unit to copy,
whose line table the copy's code holds: its hash is in the usage `inl` and in
the value's fingerprint (*The cache*), so a line more above such a function is
a rebuild of what copied it. Analysis freezes query data before replacing a unit's
mutable annotations; replay restores origins together with its checked
basis. The batch driver and analysis share build-scope visibility through
`CompilerBuildContext`.

**Layers** (the build-system roadmap's D1). A basis is two layers, each its
own bytes, read side by side:

| Layer | Holds | Read by |
|---|---|---|
| static | fixity, names, schemes, type names, constructors and how they lie, a primitive's name, signatures, a functor's parameter and summary, an overloading's operators | a compile, an analysis |
| ABI | a value's and an exception's stamp and flags, a reference's stamps and flags, a functor's global, bodies to copy and their hashes, an overloading's targets, and by name the type a value, a structure's record (`Ty.records`) or a functor's function has in the IRs, primitives, globals that are others and those that are set again (`Ty.setAgain`), functions known by name, what a call of each does (`Effects.imported`, ir-and-optimization M4), its worker and how that takes its arguments (`Workers.across`) and the constant a global is (`Simplify.constantsBefore`; M9), a datatype's table, a realisation, a layout a body fixed | a compile |

The static layer is written whole before the rest of the ABI layer, and
nothing in it depends on the other: an own name is numbered as the static
layer meets it, and an import by its place among the static layer's. So a
compile and an analysis of a unit, which elaborate it alike, write the same
bytes of the static layer, and only a compile has much to write in the other
(`make test-layers`). Alike includes the compiler's tables the static layer
writes from: a datatype of a functor's parameter that two specifications give
-- sharing a structure with a view of it, as MLton's codegen does, makes one
name of two whose constructors take types the sharing leaves apart -- has the
constructors of the first in the order of the names, whether code is made or
not (`Elaborate.specDatatypes`). A type name's realisation is the ABI
layer's, whole: a client's code reads it (`Ty.convert`, `Ty.shapeOf`) and holds what it is made
of, a word, an int, a pointer, so a key that held its layout alone took a
client across `int` made `word` behind `:>`, and the link refused the two
units. How a constructor lies is
the one fact of a layout elaboration reads, for a parameter's open
constructor (`Elaborate.descriptors`), so the static layer holds it.

Each export, at every depth, has a hash of the static layer and a hash of both
(`UnitBasis.exportHashes`): a fingerprint (*Fingerprints*, below) worked out
without what a client's code is built on, or with it. A compile reads both
layers, so a usage holds the second and a key of the static layer alone would
take a client across a function made a closure, an opaque type's new
realisation or another exception's name (E17). The header holds the hash of
the static layer with its imports' static fingerprints, beside the identity's.

`RUNE_LAYER_DUMP=DIR` writes each unit's exports and hashes to a file of `DIR`
as a unit is bound, in a compile or an analysis, and `RUNE_STATIC_LOAD` makes a
load where no code is made enter nothing of the ABI layer in the compiler's
tables, which is what an analysis must not need.

**Codecs** (the build-system roadmap's D21 and M5). What a basis says of a
binding is described once, in `tools/codecs/compiler.sml`: each type -- a
value's status, a constructor's and an exception's information, a type's
status and its type function, an environment written whole, a signature, a
functor, an overloading, an origin, a fixity directive, the types of the IRs,
and every type of Mid and of a unit's Mid -- is its constructors, each its
fields, and each field has its marks: the layer it is written to (static, ABI
or the sidecar: the marks are the layers), its codec, and, for a binding's
types, which of its fields its fingerprint holds, by what canonical bytes and
in which layers' (an anchor and a fact of the tables are the full
fingerprint's), and which its sameness compares, that `RUNE_FP_ORACLE` holds
the fingerprints to. From it
`bin/rune-codecs` writes each type's writer, reader, sameness and fingerprint,
the key a value written once is kept by (a key of the value's text, or, for
a constructor's list of siblings, the stamp of its datatype that another
field of its record carries: `SharedBy`, big-adts D6 C, which keeps the key
as short as a stamp where the text was as long as the datatype, for each of
its constructors, and which `--lint=2` holds to one list under one stamp),
and the names a function of Mid binds, into the parts of `lib/compiler/driver/unitbasis.sml`,
`lib/compiler/core/midcodec.sml` and `lib/compiler/driver/unitmid.sml` marked
as generated, which are committed (`make codecs`; `make check-codecs` fails
where they are stale). So a fingerprint is no traversal of its own: it is the
hash of the canonical bytes of the fields marked for a layer, as SML/NJ's
`pickle2hash` and MLKit's `pu` combinators make theirs of the value they
pickle. A field no traversal names is refused unless the description says,
with a reason, that the traversal leaves it out; and every generated pattern
names every field, so a field added to a type and not to its description is a
compile error, and one added to both is written, read, compared and
fingerprinted (`rune-codecs --test`, `--toy`). MidCodec and UnitMid write one
encoding of Mid by one codec, each with its own hooks for names. A `Case`'s
keys are signed, written as an int is (zigzag): a datatype's tags are from 0,
but an int's value it tests may be below 0 (big-adts F3, `UnitBasis.version`
25; until then they were naturals). A `JoinRec`, a loop, has a tag of its own
([plans/ir/mid-proposals.md](plans/ir/mid-proposals.md), M4; `UnitBasis.version` 26, `UnitMid.version` 6): a
basis keeps its functors' bodies and the functions it inlines by MidCodec, and
a unit's cache entry its Mid by UnitMid, so both rose with it.

What stays by hand, and why: a type of the elaborator (`ty`, `keyedTy`, `rty`,
`fpTy`, `sameType`), whose parts are written once by a key of their structure
and whose variables are cells a reader shares and a fingerprint numbers by
first occurrence; a type name, written once by its stamp, and fingerprinted by
the strongly connected group of its definition (`fpTycon`, `definition`); an
environment written as a reference to a signature's structure (`env`'s other
branch, `renamedEnv`, `fpChild`), which is a renaming, not a field list; the
reads of the compiler's tables -- a fingerprint's facts of a value
(`valFacts`), a type name's definition, an import's and those of a global that
a kept body names (`globalFacts`), and a basis's tables of its own names (`staticTables`, `abiTables` and their
readers in `load`), which a description of fields cannot say where to find;
the header and the identities; a functor's fingerprint (`fpFunctor`,
`Elaborate.functorFingerprint`), of its parameter's and its result's
signatures over one numbering of both's type names; a structure's fingerprint
as a usage names it, of its entries' hashes (`fpEnv`); and the walks that
name a binding by its path (`walkPaths`, `bindKeys`). The generated writer,
reader, sameness and fingerprint write the bytes, and the hashes, the hand
ones did, on the Basis, `rune.build` and MLton.

**The fingerprint oracle** (the build-system roadmap's D20). With
`RUNE_FP_ORACLE=FILE`, of each value, type and structure a unit binds, as it
is bound, each field is changed alone (`perturbVal`, `perturbTy`,
`perturbEnv`, generated from the same description): the fingerprint must move
in the layers the description marks the field in and no other, and the
sameness say another where the description has it compare the field and the
same where it leaves it out. Each fact a fingerprint reads of the tables by
hand is changed alone too -- a value's primitive, its being known by name,
whether it is set again, what a call of it does, the global it is, its primitive function, how its
worker takes its arguments, the constant it is, the body a client copies --
which must move the full fingerprint and not the static one, and the hash that
a unit naming the value has of it in its identity (`importStamp`); and of a type
name the unit declares its equality, its constructors and its realisation. `FILE` gets a line for each check, and
the scenario `fp-oracle` of `make test-incremental` wants every check to hold
and each kind of change made at least once.

Then the unit's basis is *loaded* again in place of what its compile left
(`UnitBasis.load`; `Pipeline.unitThrough`): the compiler's tables go back
to the unit's start, the bytes are read, their names given names of the
session after everything before, and the unit's environment, fixity,
signatures, functors and tables are what the bytes say. So the units after
a unit see only its basis, whether it was compiled now or taken from the
cache, and a compile is the same bytes either way.

## Names

Everything a unit declared is named, in its basis and in its code, in a
way that does not depend on what was compiled before it (D3):

* a name that exists before any unit -- the built-in types, the initial
  environment -- is itself;
* one of the unit's own is a number, given in the order the writing of its
  basis meets them, so that the same declarations always get the same
  numbers;
* one of an earlier unit's is its place in the unit's *imports*, a table of
  each kind that says its unit's identity and its number there.

A unit's identity is its logical name (below) and the hash of its basis,
without what its compile used of the session's counters and without the
imports' table: an import is hashed as what it is, not as whose it is. A type
name is its fingerprint (below), a value or an exception its anchor, the
facts a client reads of it, what a copy of it is and its type, a signature
referred to its fingerprint. A unit whose body changed and whose basis did
not keeps its identity, so that what was compiled against it stays valid, and
so does a unit whose imports changed in nothing it names (S121), which is
what a fresh compile of it gives. A unit that names what changed moves, even
where its own bytes do not (S122, S123): a client that names only it holds
by its binder, and what it may read through it must have moved it. Loading a
basis gives the unit's numbers a range of each kind of name -- stamps, type
names, type variables -- after the session's, and registers the range, which
is how a name of the session is written back as a unit's identity and number.

**A unit's logical name** says where its file is, and nothing of how a path
spelt it (`Workspace`, `lib/compiler/driver/workspace.sml`; the build-system
roadmap's D3). It is what a key, an identity and an anchor hold. The paths a
program names its files by stay in its code's tables, for its traces and
messages, and a unit from the cache has them made where the file is now.

* A file of a library is `LIBRARY:PATH`, its path below the library: the
  deepest directory above it with a `library.build`, so that `lib/basis/list.sml`
  is `basis:list.sml` and `lib/compiler/driver/deps.sml`, reached by a path of
  `rune.build` or through `--library compiler`, is `compiler:driver/deps.sml`.
  A library is named by its place under a directory of libraries -- `--lib`,
  then the workspace's roots ([build.md](build.md), *The workspace*) --
  so `lib/ffi/runtime` is `ffi/runtime`, and else by its directory's name, so
  that it keeps its name where it moves. A library's name holds no `:` and no
  `@` (each is made `_`), which leaves room for a version, `LIBRARY@1.2:PATH`.
* Any other file of a build is named from the workspace's root, or without a
  root file from the build file's directory: `src/driver/main.sml`, spelt
  `../../src/driver/main.sml` in `tests/lsp/worker.build` too.
* Files given on the command line are named from the directory of the first
  (with `-I`, of the entry point), whether or not a workspace is around them.
  They have no build file to hold them together, and they move together: a
  project moved to another directory keeps its cache (S29). They may be
  given in any spelling, relative or absolute.
* A file outside the root is named by the path to it from the root, with `..`
  in it (`../out/a.sml`), which holds nothing of the machine, so that a tree
  that moves keeps its cache (S96). Only a file on another drive than the
  root, which no relative path reaches, has its whole path for a name. A
  library above or beside the root is found as far up as the directory it
  shares with the root; nothing above the root has a say.

Links are not followed: a name is of the path after `.` and `..` are taken
out, so a file reached through a link and through its real path are two
names, and at worst two entries.

**A rank.** Two units of one build never have one name. A file given twice is
two units, as it is two declarations in a program compiled whole, and so are
two files of one path in two libraries of one name: the second has `#2` after
its name, in the order of the build, then `#3`, and so has its key and its
identity. Each has its own globals, so `a.sml keep.sml a.sml main.sml` prints
in units what it prints compiled whole (S91, S94).

A unit the REPL loads where a unit of its identity is loaded already -- a
file used again, the same text against the same units -- is loaded and
linked under its identity with `~2` after it (`~3`, ... where that is
taken too; `UnitBasis.unused`), so that its globals are its own and what
named the first unit's still does; its name is the same, and its entry in
the cache keeps its basis's identity (S38, S74).

A unit's code names globals and functions by *keys*, the same pairs
(`Link.key`): its own by the numbers its basis gave them, and those its
basis did not -- what no unit after it can name -- by numbers after those.

## Linking

`Link.program` puts the units' code together, in order. Each unit's
functions follow those of the unit before, so that function 0 is the first
unit's top level; its constants, labels, files and inlined frames follow
those before in the same way; and every global a unit sets gets the next
global's number. Every operand that names a function, a global or a
constant is then renumbered by the kind its instruction gives it
(`RegCodes.linked` and `Opcodes.linked`, which `make isa` writes from the
descriptions of the instruction sets): an own function or constant by the
unit's base, a function or global of another unit by its key, through the
unit that defined it. A unit's call of the next unit's top level becomes a
call of the next unit's first function, and the last unit's a call of a
function that returns.

So the units' top levels run in order, each tail-calling the next, and only
one of them is ever on the stack: the trace of an uncaught exception shows
one `<toplevel>` frame, at the declaration that raised it, as the program
compiled whole does.

The last of a program is always the library's `epilogue.sml`, which does what is
to be done at its end ([runtime.md](runtime.md)): the actions of
`OS.Process.atExit`, the output that streams still hold, and the wait for what
files were given. rscheme, rlisp and rprolog have that unit with the rest of the
library in their support layers, compiled before anything that they compile,
and link it behind that all the same: `MidSupport.linkProgram` puts it last
wherever it stands among the units, and a base image (`RLB1`), which has a
support layer linked already, is made without it (`MidSupport.parted`) and has
it back as the last of the units linked to it (`MidSupport.ending`).

**The interfaces** (the linting roadmap's D15 and M9). A unit's register
code says what it expects of the units before it (`Code.expects`, which
`Regs` gathers): for each function of another unit it calls, how many
arguments it passes, the representations of each and the representation
it takes the result as; for each global it reads, the representation it
reads it as. The link holds each against what the unit that defines the
function or global declares (its `Code.meta`, and the unit's `globalReps`),
once every unit is in, in time linear in the imports: an arity that is
not the callee's, or a representation that does not fit the declared one
(one is the other's, under RegVerify's order), and the units do not fit
together -- `rune` fails with "the units do not fit together:" and up to
three of them (`Link.Mismatch`), and the compiler library's
`Session.writeProgram` raises `Fail` with the same. Each unit's code was
checked whole when it was compiled (`RegVerify`; [ir.md](ir.md), *The
register target*), so this is what is left to check of the program. The
whole linked program is checked at level 2 of the lint, so in every test,
and where `RUNE_REGVERIFY_LINK` is set and not empty: interfaces see a
function misnumbered but not a global of the same representation.
`RUNE_LINK_CHECK=0` leaves the interfaces out, to measure them. The check runs at every link, at
level 0 of the lint, which is always on but where `--lint=off` says
(`Pass.checkAt`; `--pass-stats` counts it as `link`). A unit file keeps what its unit
expects (version 4), so a unit relinked from its file against another
build of an import is held to it too (S80 of
`tests/incremental/SCENARIOS.md`). The stack code expects nothing.

## Unit files

`rune --units --emit-units DIR FILE...` writes each unit's file into
`DIR` -- `0000-initial.rbu`, ... in the order of the units, the Basis
Library's first -- and beside each its basis (`0000-initial.rbi`), and
`DIR/units`, their names in order, and `DIR/sources`, their sources. A
unit's file is its code as the target made it, numbered from 0, and the
linker's record of it ([bytecode.md](bytecode.md), *Units*).
`rune -o P.rbc $(cat DIR/units)` reads them back (`UnitFile.read`: every
instruction decoded by the layout `make isa` writes into `RegCodes` and
`Opcodes`, its labels and positions made again) and links them as above:
the program is the same bytes as the one `rune --units` wrote.

Units name each other by keys, so a unit's file links with those of the
units it names whichever compile made them; the linker wants each unit's
names among the units before it, and refuses one that names another.

## Loading

A running program may take units in: `Runtime.load file` reads a unit's
file and `Runtime.link bytes` takes its bytes; each appends the unit to the
program and gives the function that runs its top level
([runtime.md](runtime.md), *Loading a program*, says what the VM does).
`tests/units/load.sml` is the whole of a loader:

```sml
val () = List.app (fn file => Runtime.load file ()) (CommandLine.arguments ())
```

`runevm load.rbc $(cat DIR/units)` loads the units of a program one by one
and runs each as it comes, and prints and exits as the program linked by
the compiler does (`make check-units`); its traces have the loader's frames
below the program's. What a loaded unit names of the units before it is
found among what those exported, by their identities and numbers, so they
must be loaded first. A
unit's top level, which in a program linked by the compiler goes on to the
next unit's, here returns to the caller.

A unit loaded twice is two units: the second has globals of its own, and
the units loaded after it name the second's. So loading `a.rbu`, then
`b.rbu` twice, runs `b` twice against one `a`; loading `a`, `b`, `a`, `b`
runs each `b` against the `a` before it (`tests/units/twice`). An image of
the program carries the units loaded and what they export, so that a world
saved after loading some units goes on loading the rest when it is
restored (`tests/units/loadsave.sml`).

A load grows the JIT's tables and keeps the code it compiled: compiled
code reads where the tables are when it runs, so they may move
([runtime.md](runtime.md), *Loading a program*). A REPL that loads a unit
per declaration pays for its compiler and not for the JIT again
([repl.md](repl.md)).

## The cache

A compile in units keeps what it made of each unit -- its basis and its
code -- in a cache, and a compile after it takes a unit from there rather
than compiling it again where nothing it depends on changed (`UnitCache`,
`lib/compiler/driver/unitcache.sml`; the incremental roadmap's D14):

* the cache is a directory, the workspace's store (*The store*, below):
  `--cache-dir DIR`, else `$RUNE_CACHE` (either empty: none), else `.rune` in the
  workspace, beside its `rune.workspace`, or with no workspace beside the
  build file or the first input; `--no-cache` compiles every
  unit; `--explain-rebuild` says of each unit whether it was taken from the
  cache or why it was compiled; `--verify-cache`, or `RUNE_VERIFY_CACHE`
  set and not empty (for the REPL's `use`, which takes no flags), compiles
  each unit the cache has too, and fails where the cache's is not what
  compiling it gives: the same bytes, for an entry whose usages hold by
  binder. One that holds by fingerprint alone names the old unit it was
  compiled against, so it is loaded with its names remapped, as a build
  would load it, and its basis written again and its code read and written
  are compared with the same made of the unit compiled, a unit's identity
  left out and what only a hash reads (build-cache issue 15, closed by the
  build-system roadmap's M4, since a basis written again is the same
  bytes). Its Mid is not compared.
  One that does not load there is what a build would miss, and is compiled
  and says so (`src/driver/cachecheck.sml`; the REPL's `use` compiles such an
  entry again without comparing it); `RUNE_VERIFY_DUMP=DIR` writes the
  entry of each unit that does not verify, and what compiling it gave, to
  DIR (`NAME.cached.pickle`, `NAME.fresh.code`, ...) to compare. A unit's
  code lists the names it uses of other units in the order of their places
  in the code, so a unit compiled in two sessions is the same bytes,
  whatever order the sessions loaded those units in (S59); `--pass-stats`
  with `RUNE_MEM` set says after each unit how many bytes its basis and
  its code took and how much the heap holds, collected;
* in it, a directory per *configuration*: the hash of the compiler's
  identity (`Config.identity`, a hash of the compiler's plan and of the
  files of its closure, which `scripts/gen-version.sh` writes: [building.md](building.md),
  *The compiler's identity*), the versions of the files, the
  instruction set, the options that change what the compiler makes, and
  the probe of its hash (`Pickle.probe`, the digest of a fixed text): the
  hash's values depend on the width of the `Word` of the host that built
  the compiler, so a compiler whose hash differs has a configuration of its
  own, never takes another's entries, and `--explain-rebuild` says so when
  it finds only those (S71); a basis says the probe too, and one of another
  is not read (S70). The configuration's `units/about` lists what it is
  made of
  (`-O`, `--passes`, `--with-passes`, `--int-bits`, `--fuel`, `--flex-records`,
  `--overloading`, `--free-tyvars`, and the limits `--functor-budget`,
  `--type-work` and `--match-work`, which change what a compile gives;
  S84; and the settings of Mid's optional optimisations that are not their
  defaults, `--loopify`: [ir.md](ir.md), *The optional optimisations'
  settings*). A compiler built from other
  sources, or another level, finds none of another's entries, and two
  configurations live side by side;
* in that, a directory per *key*, the hash of the unit's name, its source
  and whether it may use `_prim`; of an input file's unit the setting that
  holds for the input files and not the libraries (`--default-type`; S62);
  of every unit, a library's and the Basis Library's too, the settings
  every file is lexed and parsed under (`--or-patterns`, S62; and
  `--no-unicode-lints`, since an entry keeps the warnings it leaves out,
  S64), so that a library's unit made under one is not taken by a build
  without it, nor the other way about (the owner's ruling of 2026-11-05;
  the flags oracle's `lib-*` rows); and of any unit its mode where it is
  not the default (*Source modes*; S63). A build with `--or-patterns` or
  `--no-unicode-lints` so takes no unit of the frozen layer, and compiles
  the Basis Library's it takes once into its store; the name is the unit's logical name (*Names*,
  above), so that no spelling of a path reaches the key, a cache follows a
  library where it is moved (S93), and a unit taken from the cache names its
  source in its code's files where it is now -- its own, and those of the
  bodies of the functors marked to be inlined that it expanded, which an
  entry keeps with the unit each is the source of (S56);
* in that, an entry per set of *usages* the unit was compiled with: every
  name its compile looked up -- values, types, structures, signatures,
  functors, and the fixity of every identifier it parsed (`Usage`) -- with
  the unit that bound the name then (`UnitBasis.binders`; none for the
  initial basis). Overloading resolved at a type is a usage too, of the
  type's name (`UnitBasis.stableName`), which the unit that registered the
  type's overloading binds: `widestring.sml` registers it for a type
  `widechar.sml` declares, and a unit that writes a wide string at
  `WideCharVector.vector` uses it without naming `WideString` (S28 of
  `tests/incremental/SCENARIOS.md`). A name is recorded only where what was found is the
  binding the session had for it, and not one of the unit's own or of a
  scope in it: a functor's parameter named `Array` uses no `Array` of the
  units before. An entry serves a compile where every one of its usages
  holds: each name is bound by the same unit, whose identity is its
  basis, so the name means the same and the compile would be the same.
  A name that an import renamed (docs/build.md, *Clashes*) has in its usage
  what its unit calls it as well (`LibraryScope.renamedBinder`), since a
  unit binds more than one: a client compiled where `A` was the unit's `A`
  is another where a rename makes `A` its `B` (S135).
  So a unit is compiled again where a unit whose basis it used changed, or
  a name it used is bound by another unit -- one inserted before it that
  shadows it -- and not where a unit it did not use changed, was inserted,
  removed or moved; and a unit whose body changed and whose basis did not
  keeps its identity, and the units that used it keep their entries: the
  cut-off;
* a functor is compiled once, in the unit that declares it, and a unit
  that applies it calls its function and uses its signature alone (the
  usage `fun F`): what the body's names were bound to and the fixity it was
  parsed with are the declaring unit's, which is compiled again where they
  change (S49 to S51), and the units that apply the functor are not, nor
  where a functor its body applies changes body (S66). A functor marked to
  be inlined is the exception: a unit that expands its application uses
  its function's Mid too (`inl F`). Until functors-units' M7 a unit that
  applied a functor elaborated a copy of its body, and used the units of
  the names the body looked up and of the functors it applied in turn
  (the usage `funat IDENTITY`);
* a function whose Mid its unit's basis keeps (*The export basis*, above) is
  copied into a unit that names it, which so uses its Mid too: the value's
  fingerprint holds the hash of the Mid and of the lines and columns of its
  positions, which a copy's line table takes from the source of the unit that
  declares it. An edit of its body compiles the units that name it again,
  and the units that name a function whose own kept body calls it, and so
  does one that moves it a line; an edit beside it does not, nor a comment
  above it that moves no line, though the Mid says where the function is
  declared (S78, S83, S132, S134, `fact-body`). A unit that opens a
  structure, or makes another of it, uses all of it, its kept bodies among
  the rest. A global that a kept body
  names and no path reaches (what a signature hides) has its place in the
  functions that name it for a path, as has a type name so hidden, by which
  the code and the basis of a unit with a copy are loaded against the declaring
  unit as it is now (S133); the static layer, which an analysis writes without
  the bodies, has for such a type its number in its unit, as for any that no
  path reaches (tests/layers/hidden). Until
  ir-and-optimization's M9 the hash was a usage's of its own, `inlv NAME`, which a unit that named
  the function after an `open`, or by another structure's name, did not make:
  such a unit kept the old copy. Which functions the libraries mark is in the
  cache's configuration, as which functors they do;
* in the REPL, what a declaration of a file used echoes is compiled with
  it: two usages more say what that was compiled by, `echo on` whether it
  echoed at all (the print depth was above 0) and `p KEY` whether a printer
  was installed for the type `KEY` names (`Compiler.addPrettyPrinter`),
  and each holds where the REPL decides the same now (S53, S54);
* an entry whose code names a unit the session has not -- one its usages
  should have found changed -- is no entry, and the unit is compiled
  rather than the link finding nothing to take the name from;
* an entry keeps the warnings its compile gave, as spans and messages,
  which a compile that takes it from the cache gives again as its own, in
  whatever form it was asked for (S85);
* an entry is marked with the level of the lint its compile ran
  (`UnitCache.level`: `--lint=N` or `RUNE_LINT`, else the program's own,
  0 for `rune`; at most 2, level 3's round trips not being asked of an
  entry, and at most 0 where `RUNE_REGVERIFY=0` leaves the register code
  unchecked; [ir.md](ir.md), *Levels*), its Mid linted and its register
  code verified at that level; a compile takes an entry of its own level or
  above without checking it again, and to a compile at a higher level an
  entry of a lower is no entry ("its entry was checked at a lower level of
  the lint (N)"): the unit is compiled again, checked, and stored marked
  where the cache can be written (S81; the linting roadmap's M9);
* an entry keeps the schemes of what its code names of other units, as
  text (`UnitBasis.importedSchemes`). A build does not hold them to the
  units there now when it takes the entry: where its usages hold by their
  binders, the binders' identities are the bases that hold those schemes,
  and a hit that loads no basis (*A warm build*, below) could not read them;
  where usages hold by fingerprint, the fingerprints are of the schemes
  already. `--verify-cache` compares them with what compiling the unit gives,
  and fails where they differ ("its entry had another scheme of ...", S82;
  the build-system roadmap's M6). The REPL's `use` and the compiler library
  still hold them, a check of level 0;
* an entry is one file, written under a name of its own and renamed into
  place, so that two compiles at once never see half of one: first its
  head -- its usages, the level of the lint that checked it and the units
  its basis names, all a lookup judges it by -- with the hash of the head's
  bytes, then four sections, each with the hash of its own: its warnings,
  file, other files and identity, which loading takes rather than hashing
  the basis again; its basis; its code; its Mid (`UnitCache.version` 12;
  the build-system roadmap's M7). A lookup reads the head of each of a
  key's entries -- its first four kilobytes, more where a head is longer --
  and of one whose head does not stand reads no more and hashes nothing: a
  damage that makes a head refuse is a miss. A head that stands is held to
  its hash, and each section to its own as its client takes it; a build of
  the units' code takes no Mid, and holds none to its hash, and `--whole`,
  `--verify-cache` and the compiler library take it
  (`UnitStore`, `lib/compiler/driver/unitstore.sml`, which keeps entries
  and what is kept beside them by a name and knows nothing of what a unit
  is: the head and the sections are its client's to write and read, and
  its client's `holds` says of a head which entry stands;
  `tests/lib/compiler/store.sml` holds it to that with a client of its own
  and no compiler). One that cannot be read, or does not hold what its
  hashes say, is no entry, and the unit is compiled and the entry written
  again. A cache that cannot be written is one that
  is not there. Nothing in a key is a time. A `.tmp-` file an hour old is
  one a compile that died left, and a compile removes it where it comes
  across it: in the directory of a key it looks in, and in `units/` when
  it writes there (S86). Temporary publication names
  come from an OS reservation held until the write finishes, as for
  bytecode output; generating them does not format clocks or process ids;
* beside the configurations, `steps/` holds what a build's declared steps and
  preprocessors made ([build.md](build.md), *Generated sources*): the key a
  step last ran under, with the hash of each output, and a preprocessor's
  output of each file, by the tool and the file's bytes. A unit of a
  preprocessed file is keyed by that output, as any unit is by its text.

**What a boundary does to a key.** A client's usages are by name, so what
its entry holds of a library is what it could see and did name: a boundary
needs no hash of its own, as SML/NJ's filter does, whose clients depend on a
unit's one hash (D8 asks for "what would have been pickled for the smaller
environment"; a usage is finer than that). A name a boundary hides is bound
in no client's scope: `UnitBasis.binders` follows the filter, so a usage of it
does not hold there, and a build that is no friend compiles the unit again and
is refused rather than served. An edit behind a boundary compiles no client,
whichever unit it is in, unless the client is a program that keeps its units'
identities: the usage holds by its fingerprint, across the unit that changed
(`keys` of `tests/runner/librarymodel.sml`). What it did not name it does not
depend on. A library's own files are keyed the same way, in the scope its
header gives them, so a unit is one entry whatever else a program loads.

**Fingerprints** (GHC's rule; the incremental roadmap's M6, the third
part). A usage keeps, beside the unit that bound the name, the
fingerprint of what the name named: the hash of an entry -- a value's
scheme, where it is from and what a client reads of it, a type's definition with its constructors and
realisation, a structure's entries, a signature, an identifier's fixity --
with every name in it written by its unit's logical name and the path that
reaches it there (`a.sml:A.shape`, `a.sml:sig:SHAPE.area`), so that a change
under a name changes every fingerprint that mentions it, a change beside it
none, and a change of spelling none: a `_dynamic` client of `./ty.sml` is the
bytes of one of `ty.sml` (S92). A usage holds where its binder is the same unit, or where what the
name names now has the same fingerprint and the unit that bound it then is
not in the session: the entry's code names that unit's globals, which the
unit of its name there now takes over (below), while a unit still there
keeps them -- in the REPL, where a file used again binds the name now, or
another unit than the first does (S75). A functor's fingerprint is its
signature, its parameter's and its summary's (S65, S66); an overloading
and the REPL's settings hold by their binder alone. A fingerprint is of what the name names at the unit's start, as
its binder is, though the unit declares another of the name before its
usages are worked out (S72); it says which type variables admit equality,
and the arity and equality of a signature's own type names (S68, S69).
A fingerprint is the hash of tokens -- a tag for each kind of node, a
length before each list and string -- rather than of text; a structure's
is the hash of its entries' names and fingerprints, and an entry of a
structure a usage names is worked out once a session, as the usage of it
is, by its binder and name. A signature's and a functor's is one stream of
their entries' tokens, in which a structure that is a structure of a loaded
signature, realised, is a reference: that structure's fingerprint, worked
out once a session, and the realisation, what each of its own type names
is there (functors-units M11; `UnitCache.version` 9). The structure is
found by the path its first value's stamp has in the unit that declared
the signature (a specification's stamp is kept by instantiation,
realisation and the bases); a functor's result, whose values are its
summary's placeholders, is looked up by the names of its entries among the
structures its parameter's were found to be. A walk of both checks that
the one is the other realised -- the same entries, the same stamps (in a
functor's stream, which writes no anchor, stamps may differ where neither
has a primitive or a known function behind it), each of the structure's
own type names the same image wherever it is -- and where it is not, the
structure is written whole (S77). A recursive
group of datatypes is hashed as one, its members named in it by their
units' names and paths, so that each member's fingerprint is the same
whichever is asked for first (functors-units, M4). `--pass-stats=hash` counts what is hashed,
and where ([ir.md](ir.md), *What a compile in units hashes*);
`bin/rune-incremental soundness` checks that a change to how fingerprints
are worked out tells apart all that the old way did
(`tests/incremental/SCENARIOS.md`).

So a unit whose usages hold may have been compiled against a unit that has
changed since -- a value added to `a.sml` changes its identity, not what
`b.sml` used of it. Its entry is then loaded against the unit of the same
name that is there now: the cache keeps, by each unit's identity, the
path to each of its names (in `units/` of the configuration's directory),
and each name of the old unit the entry's basis and code name is read by
its path in the old and found by the same path in the new. Where one has
no path, or none in the new unit, the entry is a miss and the unit is
compiled. An entry whose usages hold by their binders is taken before one
that needs this. `--explain-rebuild` says "from the cache X, across A
changed". So S3 of `tests/incremental/SCENARIOS.md` compiles the unit that
used the changed type and those after it whose usages changed, and S4,
a value added, the changed unit alone.

The cost is precision, not correctness, where a usage holds only by its
binder: every unit that resolved an overloading a changed unit registered,
or expanded an application of a functor marked to be inlined there whose
Mid changed, is compiled again; its basis is the same where what it used
is, and the units after it are taken from the cache. A unit that applies
a functor of a changed unit whose signature did not change is taken from
the cache (S65).

**One program of the units' Mid** (`--units --whole`; the incremental
roadmap's M7 and D6). A compile in units links its units' code; with
`--whole` it makes one program as a whole-program compile does. Each unit's
Mid -- what `ToMid` made of it, before the optional passes, its functions
with their labels, with the datatypes its types name, which the next unit's
compile does not keep -- is written with its names by key, as a basis
writes them (`UnitMid`), kept in its cache entry, and read back as the
session names it, whether the unit was compiled or taken from the cache;
the units' Mid is concatenated, renumbered canonically (`MidCanon`: every
name by where it first appears), and the passes of a whole program run
over it before `Lower` and the target. A whole-program compile renumbers
its Mid the same way, so the two are one program and the same bytes:
`check-units` builds every program of `tests/lang` and `tests/perf` both
ways, through the cache and from it, `check-levels` at both levels, and
`check-cross` the compiler (S42 of `tests/incremental/SCENARIOS.md`).

**The frozen libraries** (D8): `make basis-cache`, part of `make all`,
compiles every unit of `lib/basis` and `lib/compiler` once, with the
compiler library's Unicode and JSON dependencies, for each bytecode, into
`lib/cache`, which `make install` installs read-only beside the library and
`make dist` ships (*The store*, below). A compile reads it after its own
store and never writes it, so that a program's first compile takes the
Basis Library's units from there where their usages hold, which they do but
for the seals of structures the program does not name. It is made with the
lint at level 2, so its entries are marked 2 and a compile at any level
takes them. It also keeps the index of every library under `lib`, which a
compile reads there too ([build.md](build.md), *A library's index*). Its
stat memo (*The stat memo*, below) is the machine's it was made on: where
`lib/cache` is copied to another, as CI's jobs unpack the build's, `make
basis-cache-stats` takes the stats again, by the same compiles on the layer
as it is, which find their units and records and write the memo, in
seconds; else every compile there reads and hashes the libraries' sources
again.

An analysis names its units as a build does (*Names*, above):
`CompilerApi.Project.read` takes the workspace, and the same source in a
build and in the editor has one name, and a second unit of that name is
`NAME#2` in both. The static layer of a unit's basis is the same bytes too
(*Layers*, above), which is how the editor takes a compile's entries
([language-server.md](language-server.md), *The store*); the rest differs:
an analysis's sidecar holds origins, which a build's does not, and an
analysis knows no back-end fact, so it has little to write in the ABI layer.

The public [compiler library](lib/compiler/README.md) writes units with
`.rbi` checked-basis, `.rbm` Mid and `.rbs` source companions. The source
companion is a `Pickle` encoding: `RCS`, version 2, then strings containing
the source filename, source-mode name, decoded source text, unit-code
hash, basis hash and Mid hash, with no trailing data. Text is UTF-8 in
Unicode modes. Readers check the artifact hashes, source hash and mode
against the checked basis; this detects mismatched or partially published
sets. Each file is replaced atomically and the source record is published
last. This is not a multi-file filesystem transaction.

The source companion is an API addition; ordinary CLI units remain
compatible when their matching original source is available. A unit read
without Mid can be compiled against and executed but cannot be exported
through `writeMid`. The [compiler-library roadmap](plans/compiler-library.md) records the remaining
session and client-migration acceptance gates.

**`use`** in the REPL ([repl.md](repl.md)) takes a file's declarations
from the cache the same way, each a unit named by the file's path from where
the session began, however `use` spelt it (S97), and by its place in the
file, kept in `$RUNE_CACHE`, else the store of the file's workspace, else
`.rune` beside the file: a file used again links its units from there, its
top level run again with globals of its own.

`make check-units` builds every program in units without the cache, then
through a cache all the programs share, and again from it, every unit
taken from there, and wants the same bytes three times; `tests/units`
does the same for its programs of several files; `make test-incremental`
runs the scenarios of `tests/incremental/SCENARIOS.md` it can be held to.

## The store

What a compile in units keeps is one store, used by every client the same
way (the build-system roadmap's D24 and M7): the batch compiler, `--serve`,
the REPL's `use`, `--verify-cache`, the memos of a warm build (*A warm
build*, below) and the records of a build's steps. A store is a directory:

```
DIR/                 .rune, or lib/cache, or --cache-dir's
  CONFIG/            one for each compiler and set of options
    KEY/             one for each unit: its logical name, its text, its settings
      HEAD           an entry, one for each set of usages
    units/           what is kept by a unit's identity: the paths to its
                     names, the keys it binds; about, what CONFIG is made of;
                     the stat memo; the link memo
  memo/units/        the records of up-to-date builds, copies of outputs, and
                     trimmed, whose time is when the store was last trimmed
  steps/             what a build's steps and preprocessors made
  editor/units/      the language server's sidecars, by the hash of a source
                     (docs/language-server.md, The store)
  index/units/       each library's index, by its place and, but in the frozen
                     layer, its directory, with what it was made of
                     (docs/build.md, A library's index)
  plan/units/        what each file of a program is to its compile, by the
                     program's place and its root of libraries (A warm build,
                     The plan)
```

**Layers.** A compile writes one store, its *overlay*, and reads after it
read-only stores, its *layers*, in order: the frozen libraries, `cache`
beside the library (`lib/cache` in a checkout, `<prefix>/lib/rune/cache`
installed). The two are one mechanism, the same code, layout, entries and
rule for a hit; what differs is who writes them and for how long they are
good. A layer is valid for exactly the compiler that made it, so it is made
again whole when the compiler changes, needs no trimming, and sits beside
that compiler in an install; the overlay outlives compilers and holds what
they left. A hit in a layer is not copied into the overlay. The keys a
unit's identity binds and the paths to its names are read from the first
store that has them, the overlay first. A compile that writes a layer --
`make basis-cache`, `--cache-dir lib/cache` -- keeps no memo of its build
there and never trims it.

**Where it is.** `--cache-dir DIR`, else `$RUNE_CACHE` (either empty: none), which
is how worktrees share one, else `.rune` in the workspace: the directory of
the nearest `rune.workspace` above the build file, or above the first input
for files given by themselves (*Names*; [build.md](build.md), *The
workspace*), else beside that file. So every build of a workspace, whatever
file its plan begins with, has one store, as do the REPL's `use` of a file in
it and a build of a library in it; before M7 a store went beside the first
input, which put `rune.build`'s in `build/.rune`, by its first line
`build/config.sml`, and `tests/lsp/worker.build`'s in `src/lsp/.rune`. Its
paths are from the root of the filesystem where a compile in another
directory could mean another file by them (the stat memo, the link memo), so
that compiles in several directories share it.

**Whose it is.** The store's code (`UnitStore`) knows nothing of SML: an
entry's format, head and key are its client's. Where the store is, its
overlay and its layers, and how it is kept small are `StorePolicy`'s
(`lib/compiler/driver/storepolicy.sml`, in the layer from Mid on), which a
compiler of another language takes as it is, from `CompilerSettings`, without
naming `UnitCache`, which keeps SML's units there (the haskell98 roadmap's
M20). Two compilers that share a store share its budget for trimming.

**Keys and entries.** A unit's key is its logical name, the hash of its
text and its settings (*The cache*, above); an entry's head is what the
client judges it by, which the store holds and never reads, and its
sections are hashed apart. Nothing in a key is a time, and nothing is ever
invalidated: an edit gives a new key or breaks a usage, and the old entry
stays until the store is trimmed.

**What keeps it small.** What a compile takes from the overlay -- an entry,
or a file kept beside the entries -- has its time set to now where it is an
hour old or more (Go's rule), so that a file's time is when a compile last
took it, within the hour; a unit taken keeps the paths to its names so too,
which a unit compiled against it reads only once it changes. Trimming removes from the overlay what no compile
has taken for longer than `--cache-max-age DAYS` (7 unless given), then, the
least recently taken first, what makes it larger than `--cache-max-size
SIZE` (4G unless given), then the directories that leaves empty, and a
`.tmp-` file a compile that died left (`UnitStore.trim`). What says what a
configuration is made of (`about`), which no compile takes, goes with the
last of the configuration's other files. A compile in units
trims its store after its work is done, where it was last trimmed a day ago
or more (one stat where it was not), never during a build, and never in a
child of `-j`, whose parent is still building; `rune --cache-trim` trims it
now. Within the hour, then, the least recently taken is the first written:
a size smaller than what builds take may remove what the next build takes,
which it compiles again. Another compile may be reading the store as it is
trimmed: any failure is a miss. An entry gone is compiled again, a key bound or a path gone loads
the unit whole or compiles it, a memo gone does the work again, and a step's
record gone runs the step; what a compile takes it reads whole first, so
that nothing is read from the store after it is taken. `make clean` removes
the overlays of the tree, and `lib/cache` stays until the next `make
basis-cache`.

**Install and dist.** `make install` copies `lib/cache` read-only to
`<prefix>/lib/rune/cache`, and `make dist` ships it (`rune-build make-dist
--cache lib/cache`), each configuration's entries and what is kept beside
them, read-only in the tar, not the memos of the build that made it: a
dist's first `--units` compile builds no unit of the Basis Library
(`frozen` of `tests/runner/distchecks.sml`). Its entries serve the
compiler with the configuration that made them: the same `Config.identity`,
the default options and a hash whose probe is the same.

**What reads which.** The batch compiler and `--serve`: the overlay, then
the layers. The REPL's `use`: the overlay of the file's workspace. The
compiler library: the frozen libraries alone, and it writes `.rbi`, `.rbm`
and `.rbs` beside its outputs. The language server: the overlay of its
build's workspace, where there is one, then the layers, for the static
layers of a compile's entries, of any configuration whose static settings
are its own (the compiler, the formats, the hash and `--flex-records`,
`--overloading` and `--free-tyvars`; level, passes, fuel, target, the
integers' width, the limits and what is inlined move no static layer); and
it writes its sidecars there, never an entry
([language-server.md](language-server.md), *The store*).

## A warm build

A build whose units are all in the cache costs what reading them back costs
(the build-system roadmap's D25 and M6). Five things keep that small, each
with `--units` and a cache, and none in a key: a memo says that work need not
be done again, and is believed only where every file it rests on has the stat
it had or the bytes it had. `RUNE_WARM=off` turns all five off.

**A unit taken without its basis.** An entry whose usages all hold by their
binders, and whose basis names only units of the session, needs nothing of
the session checked but the binders (`UnitCache.findExact`): its unit is
registered -- its identity, the ranges of its names -- and the names it binds
are bound to it by the keys the cache keeps of its identity
(`UnitBasis.bindKeys`, a file beside the entries), and nothing of its basis
is read (`UnitBasis.lightLoad`). Its code is read for the link, and its
warnings are given again. A unit whose basis is wanted later -- by a compile,
or by a hit that is not light -- is loaded then (`UnitBasis.materialise`), at
the names it was registered at, with the units its basis names in turn and
every unit that registered an overloading, which a compile reads by no name.

**A compile that sees what it names.** A unit that is compiled sees a *view*
(`UnitBasis.view`): the initial basis, and of each name its text has, the
binding the binders say, which is what the environment of all the units
before it would give for that name; its signatures and functors the same
way. Only the units those bindings come from are loaded, and those their
bases name. What the compile then looked up must have been in the view, and
what its basis and code name must have been loaded (`UnitBasis.closed`); a
compile that read outside its view is a missed lazy read, and the build is
compiled again with every basis loaded (`UnitBasis.Unviewable`,
`compiledAgain`), never taken. Not where every basis is wanted anyway --
`--whole`, `--emit-units`, `--typecheck-only`, `--verify-cache`, `-j` -- nor
for a program that loads units, nor where an import renames a name (a
binder's names are its own unit's), nor where an editor's buffer stands in
for a file's text (`--serve`), which no stat says anything of. A
preprocessor's output stands in for its file too (*Generated sources* in
[build.md](build.md)), but a compile sees a view all the same: its unit's key
holds the output's hash, taken whole and not from the stat memo, since the
file's stat says nothing of the tool.

The editor's analysis loads its units by need the same way
([compiler-analysis.md](compiler-analysis.md), *Loading by need*), but that a
unit that registers an overloading is loaded whole at its place, and that a
view prints a type by the path the whole environment has, from an index of
what each unit's top-level names reach. A compile's view names a type in a
message by the path the view has.

**The stat memo.** A unit's key holds the hash of its source, which a warm
build need not read: the store keeps, by a file's path and mode, the hash its
text had, its stat then -- device, inode, size, the times it was written and
changed, kept and compared as whole numbers, never made text -- and when the
stat was taken (`UnitStore.hashBy`, `units/` of the configuration). A hash is taken from the memo only where the stat is the same
and the file was last written at least two seconds before the stat was taken,
git's rule for an index that is racily clean, with a second more for a clock
that is not the filesystem's; anything else reads the file. A span of another
unit's code that names a source not read -- a function copied from it, a
warning given again -- loads it (`Source.fault`). A stat is what Rune's own
`rune` asks of `Posix.FileSys.stat` (`UnitStore.stat`, which
`src/main/rune-main.sml` sets, and `runedoc` and the compiler's API on Rune
too); a compiler built by another host has none,
since MLKit's Basis Library has no `ctime`, and keeps and believes no memo:
it reads every source and links every time.

**The plan.** Before a unit is compiled, a build chooses the files of the
Basis Library and of its libraries that its files name ([build.md](build.md),
*A library's build file*), and `-j` orders its units by what each declares
and uses (*Parallel builds*). Both ask what each file is, read in the fixity the files
before it leave (*Well-formed units*), so a build read, lexed and parsed every
file before it compiled one. What a file is -- what it declares and uses, the
names the choice takes of it, the fixity directives it adds, whether it says
the program loads units -- is kept in the store as a library's index keeps
its files' ([build.md](build.md), *A library's index*), by the hash of its
text (by the stat memo), its path, its mode, the fixity it is read in and
`--or-patterns` (`LibraryIndex.programFacts`, `plan/` of the store, by the
program's build file or first file and its root of libraries, so that two
roots' plans coexist in a store as their indexes do). A file whose key is there is not read
until its unit is compiled. So a build after an edit reads the file edited;
after an edit of a fixity directive -- changed, added, removed, made
`nonfix`, put in a `local` that drops it -- the files after it, whose fixity
before them changed, and after one put in a `local` that keeps it the file
alone, since what it leaves is what it left. A file whose text is the same
but that is read in another fixity is read again: E15's plan memo kept a file
by its text alone, and took a parse that had failed for one that now holds,
or the other way about. None is kept with `--no-cache`, under `RUNE_WARM=off`
or where an editor's buffer stands in for a file, nor in a layer of the
store: such a build reads and lexes every file, and parses those that may
name what the choice takes, as a build in whole does (but with `-j`, which
reads what each is). With `--verify-cache` every file is read all the same,
and one whose kept facts are not what reading it gives is an error.

**An output.** What a build writes and reads again -- its program, and what
a step made -- is held by its stat and by a copy of its bytes, which the
cache keeps with the stat they were read back at (`UnitMemo.written`,
`memo/units/copy-*`, one a path): where the stat is the same and racily
clean, by the stat; where it is the same but was taken within the second of
the write, by its bytes against the copy. A copy compared costs what reading
it costs; a hash the VM works out of an output of megabytes costs more than a
no-op (0.31G instructions of `rune.build`'s 6 MB program, against a no-op's
0.27G). The price is the copy: a cache holds each output once more.

**The link memo.** The program a link made is kept by the hash of what was
linked, each unit's code by its entry's hash or its bytes' and where its
files are now, with the output (`UnitMemo.linked`). The same units linked to
an output that is what that link wrote are not linked again; an output that
was changed, or written within the second of its stat and not the same
bytes, is.

**Up to date.** A compile in units keeps what it read once its plan was made
-- every source, every file its declared steps and preprocessors read, with
the stat each had when it was read, and whether each `library.build` it
asked of was there -- and each library's index it took, by the name of the
index's record in the store and the hash of the paths and bytes the index
rests on (`LibraryIndex.stillRests`), not by a copy of those files; with
what its steps made and its output, each held as an output is, and the
warnings it gave, under a key of all its plan rests on: the command line,
the directory, every `RUNE_` variable, the compiler's identity, the text of
its build files, its inputs and its workspace (`UnitMemo.upToDate`, `memo/`
of the cache). A compile with the same key, all of whose files have the
stats they had and racily clean, each of whose indexes has a record of the
same hash whose files are what it was made of (by their stats where racily
clean, else by their bytes, as a query holds a record), whose questions have
the same answers, and whose steps' outputs and own output are what were
made, runs no step, gives the warnings again and ends: an edit of any file
an index rests on makes the next build not up to date. A step's output is held as an output because the build itself writes
it, within the second of its stat; and the check comes before the steps, so
an up-to-date build runs none. Not with `--explain-rebuild` or
`--pass-stats`, which say what each unit did, nor with `-I`, whose plan
lists directories, nor where an editor's buffer stands in for a file, nor
where a step declares no inputs and so runs on every build, nor where the
warm path is off; with `-j` too, so that a no-op parses no input.

What a no-op costs (the build-system roadmap's M6): machine instructions
(`perf stat -e instructions:u`, the compiler at tier 2) and the VM's
(`runevm --count`), of a build made again with nothing changed, against the
same build before M6; the first no-op after a build reads its output and the
copy once more, since the output was written within the second of its stat.
`rune.build` is a git checkout in which make has written `build/config.sml`;
its row is of the build without the config step it had for a while, whose
stamp asked git on every no-op, 0.046G of the 0.274G a no-op was then:

| Build | Before | No-op | First no-op | VM, before | VM, no-op |
|---|---:|---:|---:|---:|---:|
| `rune.build`, 257 units | 11.30G | 0.229G (2.0%) | 0.252G (2.2%) | 1.151G | 0.002G |
| HOL4's closure, 910 units | 25.78G | 0.261G (1.0%) | 0.314G (1.2%) | 2.872G | 0.006G |
| MLton, 791 units | 87.27G | 0.284G (0.3%) | 0.335G (0.4%) | 9.011G | 0.007G |

A no-op's floor is the VM's start, 0.173G for `rune --version`. An edit of the
last unit costs 9% fewer VM instructions than before on `rune.build` and HOL4
(the units before it taken without their bases; its view loads most of them),
and a build that links keeps a copy of its output in the cache. `-j 4` makes
a no-op of `rune.build` 0.229G, against 13.30G before, since it parses no
input; a build that is not up to date reads its inputs with `-j` for their
keys, and parses those the plan does not know.

What a leaf pays (the build-system work F2, against the compiler before it
kept a plan, `a8d450357`; machine instructions and the VM's as above): an edit
of a function's body in one of a program's last units, built warm, one unit
compiled, the bytes of `--no-cache`:

| Build | Before | Leaf | VM, before | VM, leaf |
|---|---:|---:|---:|---:|
| `rune.build`, `src/driver/main.sml` | 12.83G | 11.08G (-13.6%) | 1,175.5M | 989.9M (-15.8%) |
| HOL4's closure, `patternMatchesLib.sml` | 27.06G | 20.61G (-23.8%) | 2,629.7M | 2,049.8M (-22.1%) |
| MLton, `elaborate-core.fun` | 31.53G | 28.18G (-10.6%) | 3,495.0M | 2,949.8M (-15.6%) |

The plan reads the file edited and no other: on MLton 18,967 tokens where it
lexed 908,931, about 1% of the leaf's processor time where lexing and choosing
were 13% (`--pass-stats`, the JIT off). What is left is the link and the unit:
each unit's code decoded and the program linked again (`cache-code` and
`link`, 41% on MLton), each unit's entry found (`cache-find`, 15%), the unit
compiled, and the work outside the stages (planning, the up-to-date check and
its record, 16%). So MLton's leaf is 30-31% of what it was before the build-system
roadmap, not the 25% E15's prototypes gave a compiler of then; a link that
decodes and links only what changed is the next floor (D25). A build that
keeps a plan parses each file once more to make it: a cold build costs 1.6%
more VM instructions on `rune.build` and 1.2% on HOL4's closure. A no-op, and
a build with `--no-cache`, run the VM instructions they did, within 0.1%; a
compiler 0.35% larger to start costs each 0.2-0.3% more machine instructions.

`tests/runner/warmchecks.sml` (`make test-incremental`) holds the warm path to
what a build without it gives: each unit of two projects compiled alone under
its view and under the mask of its usages while the others are taken without
their bases ([testing.md](testing.md), *The checks of the cache*), E15's racy edits, and a compile that is up to
date against a touch, an edit, the output removed and overwritten, and a
`library.build` that makes a unit another library's; and the plan
(`warm-plan`), which a build after each edit -- of a comment, of a fixity
directive changed, added, removed, made `nonfix` or put in a `local` -- reads
as the edit says, and `--verify-cache` holds to the files' texts.

## rhc's units

rhc, the compiler of Haskell 2010 and Haskell 98
([plans/language/haskell98.md](plans/language/haskell98.md), M21;
[rhc.md](rhc.md)), keeps its units in the same store as a client of its own
(`src/rhc/store.sml`, `RhcStore`): its own format, head, `holds`, key and
settings, in configurations of rhc's (`RhcStoreConfig`): a unit's of its
`Config.identity` and what changes a unit's Core (the form of string
literals, the order of matching, the program's library where it is not
Haskell 98's), a link's of those and the instruction set, the level and
passes besides. A unit is an SCC of a
program's modules; Core in units (`lib/language/haskell/coreunits.sml`)
names another unit's value by `(import x TYPE)` and its type by a copy of
the declaration. `rhc --units` takes `--read-core` files as units, after
rhc's runtime's.

**What a hit must satisfy.** A key is a unit's name and the hash of every
member's text, with whether the text is literate, which reads the same
bytes as another program (H8; a module's `default` is in its text, H4),
and the set of the member's language, by which it is read and checked: its
features' names in their canonical order, braced (`HsLanguage.key`), and
nothing where the set is Haskell 98's own, so that a key of Haskell 98's
is the key it had before rhc read languages (the haskell2010 roadmap's
D9). The edition is not in it, nor the setting's spelling: two spellings of
one set share a unit, and a unit made under one set is taken by no compile
under another. The library is in the configuration (`library haskell2010`,
none for Haskell 98's), so that a store of Haskell 98's keeps its
configurations, and a program of one library takes no unit made for the
other's.
An entry's
head holds its usages, one for each name its compile took of another unit,
a value or a type, and what that gave: the unit it came from, the
latest that declares it, its fingerprint there (`CoreUnits.fingerprints`,
by recursive group, a value's over its type and the types it mentions) and
its ABI facts, or `-` where no unit declared it (H1). An entry stands where
every usage gives now, from the units of this compile, what it gave (H3);
an entry checked at a lower level of the lint does not. A class's
fingerprint holds which of its methods have a default, of which an instance
in another unit that leaves the method out is made; and an instance the
checker finds is read with whether the reading module's imports reach the
module that declares it (`HsUsage.Reaches`), since that is what puts it in
scope (5.4), and an import of a module on the way, which is no reader's,
changes it (`docs/plans/build-cache-issues.md`, issues 25 to 27), and its
read answered with that module, so that an instance moved, the same, to a
module the imports may not reach is another answer (issue 41). The ABI facts (H9)
are how a value is made in Mid (a function, a suspension, a literal) and
whether a newtype is a box: a newtype is boxed as its own unit boxes it,
since a unit that gives it fewer arguments than its parameters makes it a
box, and another that did not would read its values otherwise. H2, H5, H6
and H7 come with the front end's interfaces (`HsModIface`, `HsUsage`).

**Two links.** `--link=units`, the default over Core, links each unit's own
code (Link, `UnitFile`): every unit links whole, since Shake runs on a
whole program alone, so a program carries all of every unit it imports;
with the library as one unit, hello is 932,791 bytes against 17,773 whole
and starts in 3,850 instructions against 1,403
(`~/.cache/claude-rune-drafts/haskell98/impl/b/m21-measure.md`). So rhc's
programs use `--link=whole`, the roadmap's C: a unit's entry keeps its Core
and its interface, not code; the link joins the units' Core
(`CoreUnits.join`), keeps what `main` reaches (`CoreUnits.reach`) and
compiles that whole, the Core simplifier's passes of the level
(`RhcSimplify.run`, from `-O1`), Shake and all, so a program's size and
start-up are a whole program's and its bytes are a whole compile's of the
same Core at every level. What
the units save is the front end, a module's reading, checking and
desugaring, which is most of a compile (hello whole is 142M VM
instructions, hello's own unit's back end about 4.3M); the back end runs
over what the program reaches at each link that changes it. The link memo
is an entry keyed by the hash of the units' Core and the Core simplifier's
options that the configuration does not hold (`--eta`,
`--no-cheap-eagerness`, `--strictness`), which is all the link reads,
holding the program's bytecode. No change to Rune's Link
is needed for it, where a Shake over linked bytecode would be one.

**A program of Haskell.** `rhc --units FILE.hs` (`src/rhc/driver.sml`),
of either language, its modules' sets in a unit's key and its library in
the configuration (above), takes each group of the module graph as a unit: named and checked from the
interfaces of the units before it (`RhcIface`), desugared alone
(`RhcDesugar.unit`), its interface (`HsIface`: each module's `HsModIface`,
in bytes, each string once in a table), the desugaring's interface, its
fingerprints and its Core kept, each a section of its own; its usages are the reads the
naming, the checking and the desugaring made (`HsUsage`), each answered on
the state of the units before with the unit's modules named
(`RhcIface.answer`), an entity of another unit with its fingerprint. The
first unit, the library's, reads only its own source and rhc's leaves, so
it keeps none. A unit's fingerprints (`HsModIface.fingerprints`, which its
importers' usages name) are by recursive group over all its modules, so that
a group of types that spans the members of a cycle hashes as one (H8, M22);
they are kept with it, with each fingerprint of another unit's they were
made from: a unit taken reuses them where those are still what they were,
else makes them again. A usage names no unit: under the link of C a client's
Core names another unit's entities by their modules, so a cycle split in two
units of new names takes its clients where what they read is as it was
(`tests/hs/units/holes/h8-split`). A unit's Core is kept by its declarations
(`CoreUnits.index`): an index of what each is, makes and names, and each
declaration's text a section of its own, which the store reads and holds
to its hash only where it is asked for. The link memo is keyed by the
hash of each unit's Core, its index's text and every declaration's, which
the unit's entry keeps as a part of its own, so a link taken reads no Core,
and a link compiled reads only the declarations main reaches
(`CoreUnits.reachIndexed`). Not by the sums of the units' entries, which
hold their definitions' places too: a comment or a line moved is an entry
of other bytes with the same Core, and takes the link
(`docs/plans/build-cache-issues.md`, issue 35).
Asking a usage names the unit's modules, its own scopes, and an entry is
judged in up to two cheaper ways first, which stand exactly where asking
every usage stands (issue 37). B: an entry's head keeps a digest of the
units before it in its compile, each one's name, key and entry's sum
(`RhcStore.priorOf`, seeded with the text `names least`, the setting of
names while rhc had `--names`), and where the
units before it now are those entries, every usage gives what it gave,
and the entry stands asking none; after a unit made by this compile, which
has no entry yet, or another, it is asked. A: a module's scope is a
function of its text, in the key, and of what each module it imports
exports, the entities and of each its parent and its sort (5.3, 5.5); an
entry keeps a usage `scope M` for each module its unit imports, a digest
of those, and where the modules imported are the same and each digest is,
every name a usage asked stands for the entities it stood for, and only
their fingerprints are asked, of the units before, with nothing of the
unit read or named; where one moved, the unit is named and its usages
asked. The scope's usages are not the entry's own: one moved refuses
nothing. `RHC_HIT=asked` judges each
entry by asking every usage, keeping the same entries: the holes' cases and
`hs/units/configs` hold each hit of A and B to where it asks one.
The graph is read by its modules' headers (`RhcGraph.scan`): a module's
name and the modules its imports name, kept in the store by the hash of its
text, which the stat memo gives (`UnitStore.hashBy`), so that a module is
parsed only where its unit is made or its usages are asked, and the
library's, whose unit keeps none, never once it is taken.

**The snapshot** (D45's A, rulings 66 and 67). `make bin/rhc` compiles
each language's library once into one store, `bin/rhc.layer`, from a Main
of that language that imports every module of it, at `RUNE_LINT=2`, and
`bin/rhc` names it (`--snapshot`) whatever `--language` says: the library
is in a unit's configuration, so Haskell 98's units and Haskell 2010's are
configurations of their own, side by side (the haskell2010 roadmap's D1
and M6). Every check and compile of `bin/rhc FILE.hs`, with `-o`,
`--typecheck-only` or neither (a run on Core's interpreter), takes the
library's units from it, read only, and reads, names, checks and desugars
the program's own modules a unit at a time (`RhcDriver.front`), and keeps
them in the program's store, `.rhc` beside its file (D58; `--store DIR`
or `RHC_STORE` another, `--no-store` or an empty `RHC_STORE` none), which
it reads first, then any `--layer`, then the snapshot; a compile with
`-o` keeps its link too, its bytecode by the sums of the units' entries.
The store is trimmed by `StorePolicy.trimAfter`, as `.rune` is: a store
of the same limits, a week and 4 GiB, once the compile is done, after the
link's memo is looked up and kept (issue 34). The store holds an entry's head to
its hash before the entry is taken, and each section only as it is read,
and rhc reads a unit's parts long after it takes the unit; so an entry of
the program's store is held whole before it is taken, and one that does
not hold is no entry, and is removed; one of a layer, which rhc never
writes, is read part by part, and a compile that took one of its parts
that does not hold stops, naming the layer (issue 28). The link's
configuration is made where the link is looked up, after the compile's
options have set the level and the instruction set (issue 29).
An entry keeps a definition's place by its module, not by the path its
file was read from -- the interface's places with no file, HsLint's part's
by their modules -- and a unit taken has its places put back where its
modules are now (issue 31, as Rune's issue 9 names a file by the unit it
is the source of): an entry is the bytes a compile anywhere gives, the
snapshot `make` wrote read by a bin/rhc installed or copied elsewhere.
A compile that makes several units pays for each what it holds, not what
the units before it hold (issue 39): each is desugared after the interfaces
of those before, learned once each as the units are made in order
(`HsDesugar.learnMore`), and checked by HsLint after the parts of those
before, joined once each onto what was joined before (`HsLint.join`); each
is checked with an evidence table of its own; and what is a unit's own is
found where it is kept -- by its modules' keys (`HsStringMap.foldPrefix`),
among what was added since the units before were restored, an instance by
its class and type constructor, a chain of imports searched until it
reaches the module asked for -- not by a fold over everything known.
A unit's Core is a function of its source and of what it reads, not of
the order of the compile (issue 40): the checker numbers a value's type
variables by what its unit took before it, a type variable keeps the name
its source wrote, and so do a data type's parameters, text that a unit
importing the value or copying the type does not read, and which moves
while that unit is taken; so what a unit gives the units after it, each
value's type in its interface and each of its data types, has its type
variables named again by the place each is first met, `tK`
(`HsDsCore.canonicalTy`, `canonicalDecl`), the unit's own values keeping
the checker's names, a function of its source; and HsLint numbers a
unit's inference from where the first unit's ended
(`HsLint.counterFrom`).
`--verify-store` takes nothing: it makes every unit and the link, and
holds each entry that stands for one to what making it gave, byte for byte
(its usages but its scope's, its interface and every part, HsLint's where
both have one),
as Rune's `--verify-cache` does, and fails where one is not. `--whole` reads the library as
well, the reference, and keeps nothing. A unit's entry is kept in a configuration with no setting of
the back end (the instruction set, the level, the width of int), since it
holds no code, so one snapshot serves the stack machine and the register
machine; the link's entry keeps them. A module's header is kept by the
name it is read for and its text's hash, not its file, so a snapshot made
in one place is read in another. `make` drops from the snapshot every
configuration of another rhc (`rhc --prune-store`), so it holds this rhc's
entries alone. At level 2 a unit made is checked by HsLint
(`HsLint.check`) after what it found of the units before it, each unit's
part of its entry joined (`HsLint.join`): its own modules inferred, their
records replayed, its Core held to the inference; and what it found of its
own modules is kept as a part of its entry (`HsLint.encode`), so the
library, whose part the snapshot keeps, is never inferred again.

**What it costs.** As it ships,
`bin/rhc --language=haskell98 hello.hs -o OUT`, of Haskell 98, at
`RUNE_LINT=2` runs 59M VM instructions (42M at level 0; with
`--typecheck-only` 20M; with `--whole` 288M), 1.26G of the machine's
(`perf stat -e instructions:u`, the process whole) against 4.34G whole and
1.81G from the saved world it replaced (D45's B until ruling 67); over 51
run programs of `tests/hs/lang`, an even sample, its compile at level 2 is
a median 0.76 of the saved world's (0.78 in all) and 0.46 of a whole one's
in all, each program byte for byte the whole compile's. Loading
`bin/rhc.rbc` is 0.24G of it, where restoring the world's image was 0.67G.
The link's whole compile of what `main` reaches is three quarters of a
compile, a third of that the checks of level 2; HsLint is 4%. Measured at
level 0, hello compiled whole is 145M; in units with a store and nothing
edited about 9M (the graph read 1M, the library taken 4.5M, Main taken
2.3M, the link taken), with hello edited about 41M (Main compiled 20M, the
link's reach 6M and its compile 9M). A clause program's compile (13 of
`tests/hs/lang`'s run programs of one module, an even sample) at level 0:
whole from source 147M to 379M, median 214M; against the snapshot with a
fresh overlay 46M to 302M, median 118M; again, nothing edited, 9M to 26M,
median 11M; each program byte for byte the whole compile's. Against the
snapshot the link's compile is most of it where a program reaches much of
the library (`Double`'s `show`: 224M of 302M), since the link compiles
whole what `main` reaches.

## rprolog's units

rprolog, the ISO Prolog compiler with SWI-Prolog extensions
([plans/language/prolog.md](plans/language/prolog.md), M15;
[rprolog.md](rprolog.md)), stores per-module compilation units in Rune's
`UnitStore` as a client of its own (`src/rprolog/store.sml`, `RprologStore`,
magic `"RPL"` version 1) and links compiled Prolog programs against a frozen
SML runtime support layer through Rune's `Link.unitCode`.

**Interfaces and usages (`RprologIface`).** Each Prolog module (whether an
ISO/IEC 13211-2:2000 `:- module(M). ... :- end_module(M).` unit, a
`--modules=quintus` file-scoped module, or a library unit under
`share/rprolog/{iso,ext}`) has an interface encoded deterministically by
`RprologIface` (`src/rprolog/iface.sml`, `Pickle` header `"PLI1"` with source
spans stripped so fingerprints are path-independent): its module name and mode,
exported predicate indicators and origin bindings, exported `op/3` entries,
`meta_predicate` specifications, and module dependency names. Each unit's
entry in `RprologStore` holds:

* **Key:** hash of the unit name (`iso/boot`, `ext/clpfd`, `mod:M`) and its
  source file hashes (read through `UnitStore.hashBy` stat memoization).
* **Head:** dependency usages (`dep M` paired with `RprologIface.fingerprint`
  of each imported module `M`), export digest, lint level (`St.lintLevel`),
  and a rolling `prior` digest over the preceding units (`RprologStore.priorOf`).
  An entry stands if its lint level satisfies the current compile and either
  the rolling `prior` matches or every `dep M` fingerprint still holds
  (`RprologStore.holdsBy`). Editing a module's clause bodies without altering
  its interface keeps its `RprologIface.fingerprint` unchanged, so downstream
  importers remain cached (interface-fingerprint cutoff).
* **Sections:** `iface` (`RprologIface` bytes), `wamPart` (target-independent
  `WamText` S-expression IR), and `metaPart` (`PLPI1` defined predicate
  indicators). Because front-end units carry no target-specific bytecode, one
  `unitConfiguration` serves both `--target=registers` and `--target=stack` as
  well as `WamInterp` runs.

**Frozen SML support layer (`bin/rprolog.support.layer`, `Link.unitCode`).**
`make rprolog` compiles `lib/language/prolog/runtime/support_entry.sml` and its
closure (`lib/language/prolog/runtime`, `lib/unicode`, `lib/rational`,
`lib/bdd`, `lib/simplex`, `lib/fd`) with `bin/rune --units` for both targets
(`registers/` 3.52 MB, `stack/` 2.40 MB; 5.92 MB total) and writes a
deterministic `support.abi` manifest recording each exported symbol's
`{unit, number}` link key, `Mid` type scheme, and `Low.rep` signature. At
bytecode compilation (`-o OUT.rbc`), `WamToMid` imports these entries via
`SupportAbi`, and Rune's `Link` verifies every cross-unit call and global read
against `Code.expects` and `Code.meta`.

**Prebuilt stdlib layer (`bin/rprolog.stdlib.layer`, `RLB1` bases).**
`make rprolog` runs `rprolog --emit-stdlib bin/rprolog.stdlib.layer` to
precompile `share/rprolog/{iso,ext}` for both `registers/` and `stack/` into
per-unit `.rbu` code units, `.pli` metadata files, `manifest.tsv`, and
prelinked `RLB1` base images (`base_iso.rbl` and `base_swi.rbl`, containing the
support layer and the ISO/SWI boot closures). `bin/rprolog` passes `--stdlib`
pointing to this layer (installed under `lib/rprolog/rprolog.stdlib.layer/`) so
compiles skip re-lowering stdlib units and splice user code onto the matching
`RLB1` base (`--no-stdlib` disables it, as do `--native` and an option that
changes the code, such as `--inline-size`).

**The snapshot, overlay store, and link memo.** `make rprolog` precompiles
`share/rprolog/{iso,ext}` against `bin/rprolog.stdlib.layer` into a read-only
snapshot store, `bin/rprolog.layer` (2.22 MB, covering both strict ISO and
`--extensions=swi` configurations), and runs `rprolog --prune-store` so only the
current `Config.identity` remains. User builds read first from their writable overlay
store (`.rprolog` beside the root file, or `--store DIR` / `RPROLOG_STORE`;
`--no-store` disables it), then any `--layer DIR`, then `--snapshot DIR`.
Damaged entries in the writable overlay are removed and recompiled; damaged
entries in a read-only layer stop the compile naming the layer. At `-o`,
reachable WAM-lite units are joined deterministically into one `Wam.program`
and lowered through `WamToMid` and `MidPipeline`, behind a content-hashed link
memo keyed by `codeConfiguration` (which adds the ISA fingerprint, target,
`-O` level, `occurs_check`, and `support.abi` digest) and each unit's interface,
sources and WAM hash.
`--whole` bypasses all stores and snapshots as the reference; `--verify-store`
recompiles every unit and link fresh and enforces byte-for-byte equality with
stored entries.

**What it costs (Experiment `E7`).** Measured at `-O2` on two multi-module
projects (`tests/pl/experiments/e7_iso`, 5 ISO 13211-2 modules + 2 ISO stdlib
units, 5.10 MB `.rbc`; and `tests/pl/experiments/e7_swi`, `--extensions=swi`
with `lists`, `clpfd`, `tabling` + 4 user modules, 11.21 MB `.rbc`), every
build mode (`--whole`, snapshot, warm, and incremental after a leaf edit)
produces **byte-for-byte identical** `.rbc` output:

* **Front-end `--check-only`:** against `bin/rprolog.layer`, ISO drops from
  116.6M VM instructions (`--whole`) to 78.0M (-33.1%, 2/7 cached) and
  Quintus/SWI drops from 470.5M to 359.8M (-23.5%, 9/13 cached).
* **Full `-o` bytecode builds:** warm compiles with link memo hits drop ISO
  from 915.3M instructions (7,671 ms) to 396.0M (3,912 ms, **2.31x** fewer
  instructions, **1.96x** faster) and Quintus/SWI from 2,476.5M (13,185 ms) to
  777.6M (2,951 ms, **3.18x** fewer instructions, **4.47x** faster).
* **Leaf body edit:** editing one leaf module recompiles only that module and
  the link (2 of 8 units on ISO, 2 of 14 on Quintus/SWI), keeping callers
  cached by interface-fingerprint cutoff; as with rhc's `--link=whole`
  (Issue 38), re-running whole-program `WamToMid` + `MidPipeline` on a link
  miss plus text `WamText` decoding accounts for most of the incremental `-o`
  cost (998.0M instructions on ISO, 2,641.7M on Quintus/SWI).

## rscheme's units

rscheme, the multi-standard Scheme compiler ([plans/language/scheme.md](plans/language/scheme.md),
M24; [rscheme.md](rscheme.md)), stores per-library compilation units in Rune's
`UnitStore` as a client of its own (`src/rscheme/store.sml`, `ScmStore`, magic
`"RSC"` version `1`) and links compiled Scheme programs against split frozen
SML runtime layers through Rune's `Link.unitCode`.

**Interfaces and usages (`ScmIface`).** Each R7RS `(define-library ...)` or R6RS
`(library ...)` unit has an interface encoded deterministically by `ScmIface`
(`src/rscheme/iface.sml`, `Pickle` header `"SCI1"` with source spans stripped so
fingerprints are path-independent): library name and optional version, standard
and phasing mode, exported and hidden bindings (including serialized Flatt
integer `ScmScopes.t` scope sets, flat phase-indexed binding rows, and
span-stripped `ScmCoreText` transformer definitions), `evalReachable`, origin
metadata, exported link keys, and dependency fingerprints. Each unit's entry in
`ScmStore` holds:

* **Key:** hash of the unit name and its source file hashes (read through
  `UnitStore.hashBy` stat memoization). `unitSettings` separates `--language`,
  `--phasing`, canonical sorted `--ext` flags, and canonicalized `-I`/`--lib-dir`
  search paths so cached units never cross-contaminate across standards,
  phasing modes, SRFI extensions, or search orders.
* **Head:** dependency usages (`dep LIB` paired with `ScmIface.fingerprint`,
  plus `inc` and `haslib` usages for `include`/`cond-expand`), export digest,
  lint level, and rolling `prior` digest (`ScmStore.priorOf`). An entry stands
  when its lint level suffices and either `prior` matches (bypassing `dep`
  rechecks) or every usage still holds (`ScmStore.holdsBy`).
* **Sections:** `iface` (`ScmIface` bytes) and `corePart` (target-independent,
  span-stripped `ScmCoreText` IR). One `unitConfiguration` serves `ScmInterp`
  as well as both `--target=registers` and `--target=stack`.

**Split frozen SML support layers (`bin/rscheme.support.layer`, `bin/rscheme.eval.layer`).**
`make rscheme` precompiles `lib/language/scheme/runtime/support_entry.sml` into
`bin/rscheme.support.layer` (`registers/` 5.3 MB, `stack/` 4.0 MB) and
precompiles `eval_runtime.build` into `bin/rscheme.eval.layer` (`registers/`
1.7 MB, `stack/` 1.1 MB), delta-filtered against `bin/rscheme.support.layer`'s
unit identities so zero duplicate `.rbu` units or global initializers exist.
At `-o`, `ScmToMid` and `ScmSupportAbi` link `bin/rscheme.support.layer` alone
for normal programs, appending `bin/rscheme.eval.layer` iff `eval`, `load`,
`environment`, `interaction-environment`, `scheme-report-environment`, or
`null-environment` is reachable in the expanded `ScmCore` program (D7).

**Prebuilt stdlib layer (`bin/rscheme.stdlib.layer`, `RLB1` bases).**
`make rscheme` runs `rscheme --emit-stdlib bin/rscheme.stdlib.layer` to
precompile `share/rscheme/` across R7RS-small, R6RS (explicit and implicit
phasing), and SRFI configurations into `ifaces/*.sci`, `stdlib.manifest`,
per-target `registers/*.rbu` and `stack/*.rbu` units with `units` manifests, and
prelinked `RLB1` base images (`base_support.rbl`, `base_r7rs.rbl`,
`base_r6rs_exp.rbl`, `base_r6rs_imp.rbl`, plus `base_support_eval.rbl` and
`base_r7rs_eval.rbl` when `bin/rscheme.eval.layer` is present). `bin/rscheme`
passes `--stdlib` pointing to this layer (installed under
`lib/rscheme/rscheme.stdlib.layer/`) so normal compiles load precompiled stdlib
interfaces and splice user `.rbu`s onto the matching `RLB1` base (`--no-stdlib`
disables it).

**The snapshot, overlay store, and link memo.** `make rscheme` precompiles
`share/rscheme/` against `bin/rscheme.stdlib.layer` across R7RS-small, R6RS
(explicit and implicit phasing), and SRFI configurations into
`bin/rscheme.layer` and runs `rscheme --prune-store` so only the current
`Config.identity` remains. User compilations read from their writable overlay store (`.rscheme` beside the root file, or `--store DIR` /
`RSCHEME_STORE`; `--no-store` disables it), then `--layer DIR`, then
`--snapshot DIR`. Damaged overlay entries are removed and recompiled; damaged
read-only layer entries fail naming the layer. At `-o`, linked `.rbc` outputs
are memoized under `codeConfiguration` (which adds target, ISA fingerprint,
`-O` level, passes, and support/eval-support manifest digests) and the canonical
`ScmCore` hash; `--whole` bypasses all stores and snapshots as the reference,
and `--verify-store` recompiles every unit and link fresh to enforce
byte-for-byte agreement.

## rlisp's units

rlisp, the ANSI Common Lisp compiler ([plans/language/lisp.md](plans/language/lisp.md),
M9, M26; [rlisp.md](rlisp.md)), stores per-file compilation units and `.rlf`
FASL metadata in Rune's `UnitStore` as a client of its own (`src/rlisp/store.sml`,
`ClStore`, magic `"RLC"` version `1`) and links compiled Common Lisp programs
against frozen SML runtime and stdlib layers through Rune's `Link.unitCode`.

**Interfaces and usages (`ClIface`).** Each Common Lisp compilation unit has an
interface encoded deterministically by `ClIface` (`src/rlisp/iface.sml`, `Pickle`
header `"CLI1"` with source spans stripped so fingerprints are
path-independent): unit identity, dialect (`ansi`/`modern`) and sorted
`--ext=...` flags, `defpackage` / package-mutation patches, global
declarations, exported function `Link.key`s and arities, span-stripped
`ClCoreText` macro transformers (`defmacro`, compiler macros, symbol macros),
dependency fingerprints, and `evalReachable`. Each unit's entry in `ClStore`
holds:

* **Key:** hash of the unit name and its source file hashes (read through
  `UnitStore.hashBy` stat memoization). `unitSettings` separates `--language`,
  canonical sorted `--ext` flags, feature list (`*features*`), and
  canonicalized `-L` search paths so cached units never cross-contaminate
  across dialects, extensions, or search orders.
* **Head:** dependency usages (`dep UNIT` paired with `ClIface.fingerprint`),
  export digest, lint level, and rolling `prior` digest (`ClStore.priorOf`). An
  entry stands when its lint level suffices and either `prior` matches or every
  usage holds (`ClStore.holdsBy`).
* **Sections:** `iface` (`ClIface` bytes), `corePart` (target-independent
  span-stripped `ClCoreText` IR), `metaPart` (optional unit metadata), and
  `codePart` (optional `UnitFile` or linked `.rbc` bytes).

**Four frozen layers (`rlisp.{support,eval,stdlib,}.layer`).** `make rlisp`
builds and pre-links four read-only layers packaged beside `bin/rlisp` and
installed under `lib/rlisp/`:

1. `bin/rlisp.support.layer`: precompiled `lib/language/lisp/runtime/support_entry.sml`
   (`registers/` and `stack/`).
2. `bin/rlisp.eval.layer`: precompiled `eval_runtime.build` (compiler/runtime
   eval and `compile`/`load` helpers), delta-filtered against
   `bin/rlisp.support.layer` so zero duplicate `.rbu` units exist; linked via
   `ClSupportAbi` and `Link.unitCode` only when runtime `eval`/`compile`/`load`
   or `*features*` runtime evaluation is reachable.
3. `bin/rlisp.stdlib.layer`: precompiled ANSI stdlib units (`ifaces/*.cli`,
   `registers/*.rbu`, `stack/*.rbu`, `base.rbl`/`base_eval.rbl`, and
   `stdlib.manifest`) covering `share/rlisp/ansi/*`.
4. `bin/rlisp.layer`: frozen `ClStore` snapshot covering `share/rlisp/` across
   standard and extension configurations, pruned to the current
   `Config.identity`.

User compilations read from their writable overlay store (`.rlisp` beside the
root file, or `--store DIR` / `RLISP_STORE`; `--no-store` disables it), then
`--layer DIR`, then `--snapshot DIR`. At `-o`, linked `.rbc` outputs are
memoized under `codeConfiguration` (adding target, ISA fingerprint, `-O` level,
passes, and layer manifest digests) and the canonical `ClCore` hash; at `-O0` and
`-O1`, `--whole` bypasses all stores and layers while preserving exact per-unit
boundaries and byte-for-byte agreement with `bin/rlisp.stdlib.layer` +
`bin/rlisp.layer`, while `--whole -O2` unlocks unified whole-program
optimization (`ClOpt.optimizeWholeMerged` + `ClToMid.compileWholeUnit`, matching
`rscheme`'s and `rprolog`'s `--whole -O2` contracts); `--verify-store`
recompiles fresh to enforce byte-for-byte agreement.

## The graph

`rune --deps FILE...` puts files in an order where each comes after the
files that declare the modules it uses (`Deps`, `lib/compiler/driver/deps.sml`; the
incremental roadmap's M8 and D15), and `--deps-dot` gives the graph in DOT,
each file to the files it needs. A file declares the structures,
signatures, functors and top-level type abbreviations of its top level;
it uses the first structure of a long name (`A` in `A.B.x`), a signature's
or a functor's name, and a type named without a structure, where nothing in
scope binds it -- a structure of its own, a functor's parameter, a
signature's specification. The order keeps the order given wherever the
uses allow it: the compiler's own sources in the order of `rune.build`
come back as they are, and in any order as an order it builds in.

Each file is read in the fixity the files before it leave, as a compile
reads it. A cycle is refused. Inside a structure anything goes, but a name a
structure `open`ed may bring in is counted as a use where another of the
files declares it, which the analysis cannot tell apart.

The names say the order only where a file is *well-formed* (below). One that
is not stays where it is written: all before it stays before it and all
after it after, so that what it binds is in scope as the text says, and a use
that reaches past it means what the text means, the binder before it or none.
`rune --deps` says which, with the line, and goes on.

`rune --deps --build FILE` reads a build instead of a list. The order is the
build's, a library's boundary and `use` hold as they do in a compile, a file is
read in the fixity its place in the build gives it, and the classes and the
scopes below are the build's.

**An entry point.** With `-I DIR`, the one input is a program's entry
point: the `.sml` files of its directory and of each `-I DIR` are analysed,
and those its uses reach -- the files declaring what it names, and those
they need -- are compiled before it, in the graph's order. They have no
written order to fall back on, so a file that is not well-formed is none of
them, and a name two of them declare is refused; where a file left out
declares a module the program names, the compiler says so.

**The Basis Library's index** says what each of its files provides and
requires. It is derived from the library's build file
(`lib/basis/library.build`, docs/build.md) and its sources, and kept in the
store, never in the tree (docs/build.md, *A library's index*): what a file
provides is what it declares and what it requires what `Deps` derives, so
neither is written by hand, and `rune --basis-index DIR` prints it.

## Well-formed units

A unit is *well-formed* (CM's word) when its top level says what it binds in
names a use can be found by. Four rules, the build-system roadmap's D17:

1. No top-level `val`, `fun`, `exception`, `datatype`, `abstype` or
   replication, because a use of what they bind names no module.
2. No top-level `open`, which binds what the text does not show.
3. No top-level fixity directive, because the parse of what follows depends
   on it.
4. No module name declared by two units of one scope. A scope is what a
   library's boundary or an `implements` holds, or the rest of the build, so
   two libraries may each have their own. Two that let
   out one name into a scope are a clash of imports, a library's matter
   ([build.md](build.md), *Clashes*), not two units'.

A unit's top level may declare structures, signatures, functors and type
abbreviations. The rest is free, since nothing needs it: an effect (`val _ =
e`, `val () = e`, a bare expression) binds no name, what a top-level `local`'s
head binds is private to it, a `use` does not exist in batch, a structure
needs no signature, and inside a structure anything goes.

**A correct program is never refused for these.** They are about finding an
order and a closure from syntax, not about what a program means, and a unit
that breaks one costs speed, never correctness: it keeps its place in the
written order, as every unit has in a program. The 1990 Definition had such a
subset and the 1997 revision took it out; Rune holds to the language it says
it accepts ([language.md](language.md), row `mod.wellformed`).

**The rules are for shared units.** A unit is of one of three classes:

| Class | What it is | The rules |
|---|---|---|
| *shared* | others depend on it | hold |
| *entry* | nothing depends on it: a program's main file, a script | all of Standard ML |
| *prelude* | it defines the language for what follows: `annotate "prelude"` in a build ([build.md](build.md), *Annotations*), or an `always` file of a library | all of Standard ML; what it leaves is everyone's after it |

Shared and entry come from the graph. A unit is shared if a unit after it
names what it declares, by a module's name, or by an identifier that is one of
its values: another unit's local variable of that name counts too, since the
syntax cannot tell them apart. One whose `open` or replication binds what it
does not show is shared if any unit comes after it. In a library the build
says the class: a `final` file is an entry unit, and `demand` and `seal` files
are their clients' to depend on, so shared.

A prelude's fixity is known to the graph: `rune --deps` reads each file in the
fixity the files before it leave, a prelude's among them, so a unit that needs
it parses and shows its uses. So does choosing what of the libraries a program
loads, by the names its files use (`--basis-deps` shows the choice), from what
the libraries it sees export. A file that does not parse even so, because its
fixity comes from a library with no header, which no index holds, is taken
there by its tokens, and `rune --deps --build` keeps it where it is written;
its compile has the last word. A prelude stays where it is written too.

**Where it shows.** A warning, and `--no-warnings` silences it:

* `rune --deps` lists every break, with its line. That is the question being
  asked, and nothing is lost by the length of the answer.
* `rune --basis-index` warns once a library, with how many units and the
  first, as it does of a library with no header: the person indexing it is the
  person changing it, and a client cannot act on it.

A `rune --build`, and `rune FILE...`, do not warn: nothing there asks for the
graph, since a build lists its files in the order they are compiled and the
written order holds whatever the units are; and a warm build does not parse
a unit it has no use for, which checking would cost it every time (parsing
all of a build's files cost a no-op 9.2%: the build-system roadmap, M1). Ask
with `rune --deps --build`.

**`strict`.** A library says `strict` in its header ([build.md](build.md), *A
library's header*) to make `--basis-index` refuse a unit that is not
well-formed. It needs a header: a library without one keeps today's meaning,
all of which is public and any of which may be named.

So nothing of this reaches a program's meaning, and `--flex-records=program`,
`--free-tyvars=later` and `later-monotype` are the only ways for anything to
wait past a unit's end (*Compiling a unit*): they are refused in `--units` and
stay outside builds.

## Dynamic modules

A program can load a module while it runs and use it through a signature
alone (the incremental roadmap's M9; D17 and D18):

```sml
(* the program, compiled against SHAPE alone *)
structure S = _dynamic "impl.rbu" : SHAPE
val () = print (S.name ^ "\n")

(* the module, compiled to impl.rbu: rune --units --emit-units DIR shape.sml impl.sml *)
_export structure Impl : SHAPE = struct ... end
```

Both sides agree on the signature's ABI: a structure's record, as a
functor's argument and result are (functors-units' D3) -- a slot for each
value and exception it specifies, by name, then a record of its own for
each of its structures, by name, in a slot -- the tags of each datatype
it specifies by its constructors' names, as every datatype's are, and
abstract types that stay abstract to the program. Its fingerprint is the
hash of what the signature's specifications say, every type named by its
unit's name and path (`UnitBasis.fpSigma`), and of the records' form: a
program and a module compiled against one signature, from the same
library, agree on it (`tests/runner/scenarios.sml`'s `nested`). Until
functors-units' M7 the record was flat, its substructures' slots in its
own, and a module's datatypes were numbered in the signature's order.

When the program reaches the declaration, `RuneDynamic.load` loads the
unit (`Runtime.load`), runs its top level -- which ends by handing its
slots and the fingerprint to `RuneDynamic.export` -- and gives the program
the slots, where the fingerprints agree, or raises `Dynamic.Mismatch`
naming both. The module's code names what it uses of the program's units by
their identities, which a program linked from units keeps (*The units
section of a program*, [bytecode.md](bytecode.md)): so a program compiled
whole, whose units are one, cannot load a module, and is refused one at
compile time.

A program compiled in units keeps that section where it *loads units*: it has
a dynamic module (`lib/basis/dynamic.sml` is among its units), or a unit of
it names one of `Runtime.load`, `link`, `linkedUnits` and
`linkedUnitSources`. So does every client of `CompilerApi`, through the
library's own file that links compiled code. The members are told apart by
the keys a unit's code names, of the functions those members are in
`lib/basis/runtime.sml`'s code, so an alias, an `open` or a functor's argument
counts where a member is used and not where it is not, and a program that
names `Runtime` for its counters, or has a structure `Runtime` of its own,
does not load units. Such a program keeps no section, so nothing in its file
depends on a unit's identity, and an entry taken from the cache across a unit
that changed gives it the bytes a build from source gives (*The cache*). A
program that loads units takes no such entry, since a unit loaded into it
names the identities of a build from source. Where that shows only once
such an entry has been taken -- the first unit to name a member does so by
an alias, after the edit -- the program is compiled again as what it is, and
`--explain-rebuild` says so; a warning or an error that both compiles give
is printed once. `--emit-units`, which gives the units'
identities to whoever reads the files, takes no such entry either for a
program that has `Runtime`.
 Two modules compiled against one library share its types
with each other and with the program. `Dynamic.load file` is the untyped
form, for a unit that registers what it offers through a structure of the
program. The scenarios `dynamic` of `tests/runner/scenarios.sml` (`make test-dynamic`) are each of these. A
virtual module (`structure X = _virtual : SIG`, [build.md](build.md),
*Virtual modules*) is the same boundary inside one program, its
implementation chosen by the build file.

**A dynamic functor** (the build-system roadmap's M21 and D22) is the same
for a functor, applied by its signature alone:

```sml
(* the program, compiled against KEY and TABLE alone *)
functor Table = _dynamic "table.rbu" (K : KEY) : TABLE where type key = K.t
structure Squares = Table (IntKey)

(* the module, compiled to table.rbu *)
_export functor Table (K : KEY) : TABLE where type key = K.t = struct ... end
```

`A` and `B` of `functor F = _dynamic "path" (X : A) : B` are its parameter's
signature and its result's, in which `X` is the parameter. An application is
typed by them alone, as rule 54 types any functor's (its types and
exceptions new at each, `B`'s abstract types as an opaque ascription's), and
compiled as a call of the functor's function over its argument's record and
its result's, as an application of a functor of an earlier unit is ([ir.md](ir.md),
*Functors compiled once*): there is no body to copy, so nothing of an
implementation reaches the program, and the expansion leaves the call. The
declaration sets the global of that function from what the module exports,
the one slot of its record: `_export functor F (X : A) : B = strexp` is a
functor of the module, its body ascribed to `B` opaquely, whose function its
unit exports. `functor F = _virtual (X : A) : B` takes it from the program,
as a virtual structure does ([build.md](build.md), *Virtual modules*).
`Dynamic.reload` of the file gives the declaration the new module's
function: an application after it is of the new code, and one before keeps
its own slots and types, which no later application shares.

The two sides agree on the functor's ABI where they agree on its
fingerprint (`UnitBasis`, `Elaborate.functorFingerprint`), the hash of: the
ABI's version and its calling convention; the parameter's record and the
result's, each slot by name in order, the descriptors of the parameter's
open constructors among them (`Elaborate.functorShape`); and `A` and `B`, their
own type names by their places among both lists -- `B` names `A`'s where the
result's types are the parameter's -- and every other type name by its
unit's logical name and path, with what defines it, as the ABI layer's
fingerprints are worked out (*Layers*, above). Nothing of where a signature
was written is in it, so a client and a module whose files were spelt
otherwise agree (E10's probe; `spelling` of the scenarios `dynamic`), and
`Pickle.hash` gives every host the same value but `smlnj32`, which has a
hash of its own, and so a fingerprint and a configuration of its own
(`check-cross`'s `virtual-table`).
Where they differ, the declaration raises `Dynamic.Mismatch`, which names
both; each field has a mutant that is refused so (S128 to S130 of
`tests/incremental/SCENARIOS.md`, the mutants of the cache A1 to A6). A
datatype `B` specifies is read by the program as the specification lays it
out, a constructor whose argument is an abstract type of `B` boxed, so an
implementation that lays it out otherwise is refused where it is compiled,
as an exported structure's is (`tests/errors/err.export_layout`); a
datatype of `A` whose constructor takes `A`'s abstract type is laid out as
the argument's datatype lays it, by the descriptor the caller gives, as for
any functor. `examples/virtual/table` is both forms, and the scenarios
`functor-*` of `dynamic` and `virtual-table-*` of `buildfile` are each of
these. A dynamic or virtual functor is not `inline functor`: it has no body
for its applications to copy.

## Parallel builds

`rune -j N` compiles the units of a build in up to N processes at once
(the incremental roadmap's M11, `Parallel`), with the cache as the way
they hand units on, so it wants the cache. The parent goes through the
units in order as a build by one process does, each through the cache.
Before each unit it starts a child for every unit after it that will
likely be compiled -- one the cache has no entry of, or one that needs a
unit compiled in this build -- whose units before it are done, and whose
text is big enough to be worth a process (`RUNE_PARALLEL_MIN` bytes, 16384
if not set). A unit the parent reaches and misses it compiles itself,
unless a child has it, whose end it waits for. A unit needs the units
before it that declare a name it uses (*The graph*; a Basis file by its
index, a program's by what it is to the plan, read in the fixity before it,
*A warm build*); a unit that is not well-formed, and an `always` file of the
Basis, is needed by every unit after it. `RUNE_PARALLEL_DEBUG` set prints
each child's start and end.

A child is a fork of the parent at the unit it was started at, so it has
the parent's basis without reading it again. It goes on through the units
its own unit needs, which the cache has, skips the others, compiles its
unit into the cache and ends. What the build gives is what the parent's
pass through the cache gives, which is a build by one process: an entry
that a child compiled in a basis without some unit is one whose usages
the parent checks, and compiles again where they do not hold. So `-j`
changes how long a build takes and nothing else -- the program, the
warnings, the errors, and what `--explain-rebuild` prints, in the units'
order (S58). `make check-reproducible` (the oracle `reproducible` of `tests/runner/oracles.sml`)
holds the compiler to one set of bytes over eleven builds: in units and
whole, without the cache, through a cold cache and warm, by one process and
by several, and from a copy of its sources in another directory; the whole
ones are `bin/rune.rbc`.

On Rune's own builds `-j` gives no speed-up (the incremental roadmap,
*M11, as built*): a unit compiles in tens of milliseconds, the compiler's
units have a critical path of almost half their work, and under every
build is the parent's pass through the cache, which a child cannot share.

## Errors

A top-level declaration that fails to elaborate is reported at once and
undone: the environment it would have extended is left as it was, and
what else it put in the elaborator's state -- signatures, functors,
datatypes, overloadings, the flexible records and match reports waiting
for the end -- is put back as it was before it (`Elaborate.snapshot` and
`restore`). The declarations after it are then elaborated, so that a
compile reports every independent error, whole or in units, and fails at
the end of the front end without translating anything. A later
declaration that names what the failed one would have bound is reported
too, as unbound. The tables keyed by stamps only grow and are not put
back: no stamp is made twice, so what a failed declaration left in them
is never named again. A syntax error still ends the compile, since a file
is parsed whole before it is elaborated. This is the rollback the REPL
needs, a declaration at a time (Chapter 8 of the Definition).

## Checking it

**What a hit claims.** A compile takes a configuration, a unit's text and the
environment before it to code and exports; an entry is kept under a key of the
first two, with usages that say what the compile read of the third. If every
usage holds in another environment, compiling the unit there gives the entry's
code and exports, up to a renaming of imports. The argument is one line, a
compile that reads only that much cannot tell the two apart, and everything
hard is in its premises: that the compile is a function of those inputs, and
that the usages and fingerprints cover what it reads, which are two pieces of
code with nothing but tests between them. `tests/incremental/model.sml` is a
model of this, and not Rune's code: three units, six policies, every edit
between 54 projects. Each policy that reads more than its key holds breaks
S41 silently and looks like an improvement from the rebuilds alone; one that
reads no more is sound whatever its key holds. `make test-incremental` holds
its output to `tests/incremental/model.expected`, and
[testing.md](testing.md), *The checks of the cache*, says how each premise
is checked.

`make check-units` (the oracle `units` of `tests/runner/oracles.sml`) compiles every program of
`tests/lang` and `tests/perf` whole and with `--units` at `-O0`, `-O1` and
`-O2`, the lint of every pass on, runs them as `bin/rune-suite` does,
and wants the same output on both streams, traces included, and the same
exit status. It is to separate compilation what `make check-levels` is to
the optimisations. Those programs are of one file; `tests/units`
(the scenarios `units` of `tests/runner/scenarios.sml`) has programs of several, each built whole and in
units for both bytecodes and held to what it expects: functions, workers,
datatypes, exceptions, a functor and fixity used across files, a
structure shadowed by a later file, the trace of an exception raised in
the last file, the errors of two files, a flexible record left to a
later file, which the whole build refuses as the units do, and functors
applied to a structure of an earlier file (a fixture's
`flags`, the compiler's flags in each of its builds). Last, the compiler is
compiled in units and made to compile its own sources whole, which must
give `bin/rune.rbc` byte for byte.
