# Haskell front end

<!-- Area: Compiler and languages -->

This library is the front end and the intermediate language of rhc, the
compiler of Haskell 2010 and Haskell 98 of the haskell98 and haskell2010
roadmaps. Rune alone builds it (the haskell98 roadmap's D42): the other SML
systems may compile it, and nothing holds them to it.

`Core` is rhc's typed lazy intermediate language (D2): System F with type
constructors applied to types, a lazy `let` and `letrec`, and a `case` that
is the only thing that forces. A binding of type `T` may hold a suspension
and one of `!T` an evaluated value, so a strictness result has a type to go
to. Its text, `CoreText`, is a contract between the front end, which writes
it, and Core to Mid, which reads it: a program in it runs before there is a
parser. `CoreLint` checks a program, `CoreInterp` runs it, `CorePrim` is
what it can do that is not Core, and `CoreGen` makes programs to test them
with. `CoreToMid` lowers a program to Mid's text, a lazy position a
suspension and an evaluated one its value, which rhc gives to the passes of
`lib/compiler` from Mid on. A program may be in units (M21): a unit takes a
value of another by an import, `(import x TYPE)`, and a type by a copy of
its declaration, and `CoreUnits` joins units into one program, which the
interpreter runs.

`CoreRuntime` is rhc's runtime, written in Core over `CorePrim` (M17, D26's
A: no SML below Haskell), so that the interpreter and the VM run one text:
the unit and the list, which are the Report's built-in syntax, and the
modules the Report imports and never defines, PreludeBuiltin and
UnicodePrims, each `prim*` of `share/rhc/haskell98` a value of it of the
same name. An action passes the state token (D25), and `getContents` and
`readFile` read through `interleave`, the one interleaving primitive; a
string literal is unpacked as its list is read (D24); a `Char` is a code
point, classed and mapped by `lib/unicode`'s tables (D21); a `Float` is
rounded to binary32 after each operation (D23). rhc links into a program
what it reaches of the runtime. A family of primitives (`CorePrimFamily`) is
a file of its own, each primitive with what the interpreter does and the Mid
function it is lowered to: `CorePrimIo` gives the IO library's positions of
files and errors of the system's, over `CoreFiles`, the interpreter's files;
`CorePrimSys` the operating system's file system, process, environment,
clock, time zone and randomness, which Directory, System, Time, CPUTime and
Random read (the roadmap's M18), each over a primitive of Mid's;
`CorePrimFfi` Haskell 2010's foreign function interface (the haskell2010
roadmap's M15): C's functions and objects looked up, prepared and called,
callbacks, and storage, over Rune's `foreign` and `foreign_callback`, and on
the interpreter over RuneForeign, a callback a machine of its own.

`CoreSimplify` is rhc's optimiser (`simplify.build`, the roadmap's M23;
D47-D49), on Core at -O2: a simplifier that inlines, reduces cases of what
it knows and floats lets, keeping every binding's sharing and every bottom;
specialisation of overloaded functions, local ones too, at the constant
dictionaries they are given, under fuel, so that a method selected from a
dictionary it knows is the instance's function; folding of primitives and of
`fromInteger` and `fromRational` of literals; and eta-expansion where the
expression is a value already (D48's pedantic rule), with GHC's default as an
option for measurement. Its `unfoldings` are what a unit's interface gives
its clients to inline (D44).

The syntax (`syntax.build`, the roadmap's M11) reads a file of Haskell 98 or
Haskell 2010, with the forms of the GHC names its language has, to a tree
that keeps all of it. `HsLiterate` gives a literate file's program
text, the length of the file; `HsLexer` makes it tokens, each with the
comments, pragmas and white space before it; `HsLayout` is the Report's
layout algorithm, run a token at a time as `HsParser` pulls it, so that a
block the parser cannot go on with is closed there (`parse-error(t)`, D27).
`HsAst` keeps operators in flat sequences until fixity is known, a span on
every node and every node's own tokens; `HsPrint` prints a tree with every
block in braces, by layout, or exactly as its file was (D28), and `HsDump`
as text. `HsSource` holds spans and the front end's errors, `HsChar` the
Report's classes of characters.

A module is read and checked under its language (the haskell2010
roadmap's D4 to D10): `HsLanguage` is its edition, Haskell 98 or
Haskell 2010, and the set of rhc's features it has, resolved once from the
command line's setting and the module's header as GHC resolves them, which
every stage asks of the module it is working on, never of the run, and a
unit's key holds in a canonical form. `HsHeader` reads the header's
LANGUAGE pragmas from a module's text before it is lexed, each name with
its place; in a module of Haskell 98 only the editions are read.
`HsLibraryNames` are the names of the program's library that the stages
name: the prefix of its modules' identities and the module of each role,
the Prelude's, Ratio's and the rest.

Desugaring (`desugar.build`, the roadmap's M15) makes a checked program
the Core it means: `HsDesugar` applies the Report's translations of
chapters 3 and 4 literally (D34's A), each class a data type of
dictionaries and each overloaded use its type and dictionary arguments as
the checker's evidence records give them (D31). `HsMatch` matches patterns
in the Report's order, or as decision trees in Sestoft's order, rhc's at
`-O2` (D34); `HsDsEnv` is what desugaring knows of the program, its names,
types and records in Core, and `HsDsCore` builds Core with its types.
`HsDsForeign` makes a foreign import's Core over `CorePrimFfi`'s primitives
(the haskell2010 roadmap's M15, D32), its arguments forced and encoded, an
IO import's call threading the state token; `HsForeign` is what the
renamer, the checker, HsLint and the desugarer read of a foreign
declaration alike: the conventions rhc compiles, the entity of 8.5.1, and
the basic foreign types of 8.4.2.

The roadmaps are `docs/plans/language/haskell98.md` and `docs/plans/language/haskell2010.md`.
