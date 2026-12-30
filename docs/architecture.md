# Architecture

```
source files ──► Lexer ──► Parser ──► Elaborate ──► Translate ──► ToMid ──► Shake, Lift, Workers, ──► Lower ──► Stack ──► Emit ──► .rbc
                 tokens     AST        typed AST    Lambda IR     Mid       Simplify (from -O1)      Low       bytecode
                                                                                                             items (Code)
.rbc ──► loader (validate) ──► interp (stack machine, prims, Cheney GC)

Low ──► Regs (the default target) ──► register .rbc ──► runtime/register's first loop
                                                        (bin/runevm, on the runtime of runevm-stack)
```

`rune` makes the register bytecode unless told `--target=stack`, which ends the
pipeline in Stack and the stack `.rbc` that `bin/runevm-stack` runs.

The compiler is a classic multi-pass design in `src/`; the VM is in `runtime/`.
Every pass is a separate structure with a small interface so the pipeline can
be inspected with `rune --dump-tokens | --dump-ast | --dump-witnesses` and, for each stage from
one intermediate representation to the next, `--dump-before=PASS` and
`--dump-after=PASS`, with `--lint` checking what each makes
([ir.md](ir.md)).

## Compiler passes

| Pass | Files | Input → output | Notes |
|---|---|---|---|
| Lexer | `lib/compiler/frontend/token.sml`, `lexer.sml` | text → token vector | Hand-written. Recognises long identifiers, `~` in numeric literals, `#"c"`, string gaps, nested comments and the `_prim` extension. Produces a vector so the parser can backtrack. |
| Parser | `lib/compiler/frontend/ast.sml`, `fixity.sml`, `parser.sml` | tokens → `Ast.program` | Recursive descent. Infix expressions/patterns are collected as flat item lists and resolved by precedence climbing against the current fixity environment (`infix` directives are lexically scoped and threaded across files). `fun` clause heads try the `(p op q) r` form first, then the generic form. Every node has an id of its own (`Ast.id`, its constructor's last field), given in the order the parser makes nodes and fresh in each copy of a tree (`SyntaxAst.copy`); clauses, record labels and sequences of explicit type variables keep their spans (a match rule's runs from its pattern's start to its body's end, `Ast.spanOfRule`). |
| Elaboration | `lib/compiler/elab/types.sml`, `overload.sml`, `unify.sml`, `env.sml`, `sigmatch.sml`, `elaborate.sml`, `witness.sml`, `sourcety.sml` | AST → AST with annotations, and witnesses by node id | Hindley–Milner with levels for let-polymorphism, kinds on type variables for overloading (`KOverload`: the admissible kinds `int word real char string`; `Overload` maps a type constructor, by stamp, to its kind, to the primitive or top-level variable behind each operator and to the form of its constants; the basis library adds types to it with `_overload`, and int and word constants are typed with an overloaded variable of their kind, whose resolved type `Translate` finds in the constant's slot) and flexible records (`KFlex`), value restriction via non-expansiveness. Fills the mutable annotation slots in the AST (`varinfo`, `patinfo`, record types for `#lab` and `{...}`) instead of building a separate typed tree. Every binder gets a globally unique integer stamp. Overloaded operators and constants are defaulted where their context ends (`--overloading`; by default at the end of each value declaration at structure level), flexible records' labels must be determined where theirs does (`--flex-records`). What the Definition leaves open and the slots do not hold is recorded by node id in `Witness` (the instance of a constructor in a pattern; the types of wildcards, raises and `[]` patterns; the type names a datatype declaration created; the explicit type variables a value declaration scopes; the type variables each binding generalised, taken at the binding; the default an overloaded identifier or constant was given; whether each top-level declaration elaborated): what a failed declaration recorded is dropped where it fails, what a unit recorded when it is undone. `SourceTy` reads those types after `Elaborate.finish`, only when asked (`--dump-witnesses`, a checker, an editor): immutable and hash-consed, with record labels, equality, type variables' names and overloading classes, each cell zonked once under a step budget. Types are built from type names (`Types.tycon`: stamp, arity, equality attribute) and type functions; `Env.TyStr` is the Definition's type structure. `SigMatch` implements signatures (flexible names + environment), `where type`/`sharing` as realisations, matching by enrichment and ascription. |
| AstLint | `lib/compiler/elab/astlint.sml` | elaborated AST → nothing, or a bug | At `--lint=2`, so in every test compile ([ir.md](ir.md), *AstLint*): the derivation the elaborator found for the Core checked against the Definition's chapter 4, after `Elaborate.finish` and before Translate. It reads the syntax, the witnesses, the slots and the binders' types as `SourceTy`, keeps an environment of its own and works every node's type out bottom-up by equality and one-way matching, with its own `Clos`, non-expansiveness and scope of explicit type variables; it never unifies and calls nothing of `Unify`, `SigMatch` or `Types`. The module language is read by chapter 5 from what the elaborator records of its fresh names (`Elaborate.sigRecords` and the others), only what is imported left as axioms. |
| Match compilation | `lib/compiler/core/lambda.sml`, `matchcomp.sml` | patterns → `Lambda` tests | From `-O1`, a match of two rules or more is a decision tree: each value tested once on a way through, the rules' bodies join points (`Join`, `Jump`), the last constructor of a datatype the rules all name untested (docs/ir.md, *Matches*). Otherwise rules are tried in order, each the scope of a join point that is the next rule, which each of its tests that fails jumps to. Irrefutable patterns emit no tests. Constructor tests compare `ConTag`; exception patterns compare constructor identity. |
| Translation | `lib/compiler/core/translate.sml` | annotated AST → `Lambda.lexp` | Records become tuples in canonical label order (evaluated in source order), `while` becomes a tail-recursive local function, overloaded operators resolve to typed primitives, constructors/exceptions applied directly avoid closures, so do applications of a variable bound to a primitive (`val op + = _prim "int_add" : ...` in the basis library, and `val size = String.size` after it), top-level bindings become globals (`SetGlobal`/`Global`), everything else is lexically scoped `Let`/`LetRec`. |
| Mid | `lib/compiler/core/ty.sml`, `mid.sml`, `tomid.sml`, `midlint.sml`, `midtext.sml` | Lambda → `Mid.program` | A-normal form with join points, typed in the manner of System F, the top level a list of definitions; its types, and Lambda's, are hash-consed (`Ty.ty`, each node made once and numbered, every walk memoised on the numbers); see [ir.md](ir.md). |
| Optimisation (from `-O1`) | `lib/compiler/core/shake.sml`, `lift.sml`, `workers.sml`, `simplify.sml`, `target.sml` | Mid → Mid | Tree shaking (the globals nothing done for its effect reaches go), lambda lifting, workers and wrappers, then shrinking reductions in rounds after a census, with inlining (its frames kept for traces) and the specialisation of higher-order functions to known functions; see [ir.md](ir.md), *The optimisations of Mid*. `Target` says what the middle end is told of the machine, such as the precision constants are folded at. `-O0` runs `shake` alone of them. |
| Lowering | `lib/compiler/backend/low.sml`, `lower.sml`, `lowlint.sml` | Mid → `Low.program` | Blocks with parameters in SSA form, one function per function of the program. Flat closure conversion: a function captures its free variables in the order of their stamps; self reference is `Self`; a group of functions patches its closures with `SetEnv`. Handlers are pushed and popped around their regions. |
| Stack target | `lib/compiler/backend/target.sml`, `code.sml`, `stack.sml` | Low → per-function instruction lists (`Code`) | A value used once stays on the stack; the others get locals shared by linear scan; jumps fall through or become returns where they can. `Code` holds the instruction lists and the tables of the program (constants, globals, files, inlined frames) that both targets fill and Emit writes. |
| Register target | `lib/compiler/backend/regs.sml`, `regcodes.sml` (generated) | Low → register bytecode | Every variable a register, shared by linear scan; `CALL` then `RESULT`; with `--target=registers`, for `runtime/register` ([bytecode.md](bytecode.md), The register bytecode). |
| Emission | `lib/compiler/backend/emit.sml` | program → bytes | Resolves labels to absolute offsets, writes the `.rbc` layout documented in `docs/bytecode.md` as string chunks through `TextIO`. |
| Driver | `lib/compiler/driver/project.sml`, `plan.sml`, `workspace.sml`, `basismanifest.sml`, `libraryindex.sml`, `libraryscope.sml`, `prelude.sml`; `src/driver/options.sml`, `main.sml` | CLI | `CompilerProject` is the one reader of build files, and a compile follows its plan (`CompilerPlan`, what `--plan` prints; the command line is a plan too); `Workspace` finds the `rune.workspace` above a build and names its units from there ([build.md](build.md), [units.md](units.md), *Names*). `LibraryIndex` derives a library's index from its `library.build` and its sources and keeps it in the store; `BasisManifest` takes it and chooses the files a program loads, and `LibraryScope` puts each in the scope its library's header gives (the documentation generator uses them too). The driver picks the files of the basis library and the other libraries the program needs by their indexes (the always-loaded files, the files that provide a name the program's files use, which `Deps` reads from their syntax, and the closure of their requires column; `--basis all` takes every file), and compiles those and the user files as one program, or in units through the store with `--units` and `--build` ([units.md](units.md)). `--basis-deps` prints the choice; `--basis-check` verifies the index against the sources; `--basis-index` prints it. |

Shared utilities: `lib/compiler/util/ordmap.sml` (AVL maps: `functor OrdMapFn`,
applied as `StringMap`/`IntMap`), `inttable.sml` (mutable hash tables of
ints, which are never listed, so their order cannot reach the output),
`source.sml` (files, spans, lines and byte columns, and the columns a person
reads, in characters, counted only where they are shown: [diagnostics.md](diagnostics.md),
*Columns*), `error.sml` (`CompileError`,
`Bug`), `pass.sml` (the passes' options, lints and fuel), `ident.sml`
(`Ident`, the one test of an identifier's characters, which the lexer,
the REPL, the kernel and runedoc share: ASCII by default, the profile of
`lib/unicode`'s `Identifier` under `--unicode`). The compiler is built
with `lib/unicode`'s `Utf8`, `Normalize`, `Identifier` and
`UnicodeSecurity` (`rune.build`), whose tables are decoded at their first
use, so that an ASCII source decodes none.


Literal range checking reuses immutable signed and unsigned limits for widths
0 through 64 in a bounded table in `Elaborate`. Every literal is still checked
against its own type and source position; other widths use the ordinary
arithmetic. This avoids repeating the same `IntInf` calculations while loading
the Basis and checking declarations.


## The documentation generator

`runedoc` ([docs/plans/docgen.md](plans/docgen.md)) is a Rune-only program built
from the same sources (`bin/runedoc.rbc` running on `bin/runevm`): `runedoc.build`
names the libraries `unicode` and
`json`, uses the compiler library's `frontend.build` -- its utilities, its
frontend and elaborator, `BasisManifest` and `LibraryIndex`, which come
after the compiler from Mid on (`mid.build`) -- as a friend of
that library ([build.md](build.md), *Reaching in*), and lists `src/doc`. It
reads a library the way the compiler does (the same lexer, parser,
elaborator and library index), so what it documents is what the compiler
compiles, and a library with a header has pages for what it exports.
Nothing of `src/doc` is part of the compiler, so it costs the bootstrap
nothing.

## Native code

`rune --native` ([native.md](native.md)) makes x86-64 code of a whole program
from its `Low`, after the register bytecode is made: `lib/native/backend`, which
`rune.build` uses after the compiler's own files and which sets the hooks of
`MidPipeline`, on the target level of `lib/native`, the encoder `lib/x64`, the
object formats of `lib/binfmt` and the linker `lib/link`. The code goes into an
image beside the program, for `runevm --native`, or with the register VM into an
executable; either way it is an engine of that VM. `rhc`, `rprolog`, `rscheme`
and `rlisp` use the same hook, through `MidNative` where their program is linked
of units.

The compiler reads the stack bytecode it makes back, from level 2 of the lint
(`StackCheck`, `src/driver/stackcheck.sml`; [ir.md](ir.md), *The stack target*):

| Module | File | Role |
|---|---|---|
| `Rbc` | `src/isa/rbc.sml` | Reads an `.rbc` as `load_program` and `validate_program` of `runtime/loader.c` do, and refuses what they refuse with their messages. No number of the file is read into an `int` that could not hold it on a 31-bit host. |
| `RbcCheck` | `src/isa/rbccheck.sml` | What the stack target promises and the loader does not check: the stack height and handler depth agree on every path into an instruction, no path underflows, leaves its function or runs off its end, no `TAILCALL` or `RET` has a handler of its function installed, and every function is given one number of arguments. |

| Structure | File | Purpose |
|---|---|---|
| `DocSource` | `src/doc/docsource.sml` | A file's tokens, the comments in the gaps between them (the lexer keeps none; every gap is white space and comments, or it is a bug), and source text without comments. |
| `DocDiag` | `src/doc/docdiag.sml` | Diagnostics that accumulate: a run reports everything, in source order, and fails at the end if there was an error. |
| `DocComments` | `src/doc/doccomments.sml` | What each comment documents, by line: the item directly below it, or the innermost item that ends on its line; a comment that starts with `----` is a section heading, one followed by a blank line is prose. In a signature a comment that is none of these is an error. |
| `DocText` | `src/doc/doctext.sml` | The language of doc comments ([doc-comments.md](doc-comments.md)): paragraphs, code between backquotes, code blocks, lists, links and the reserved paragraphs (`Raises:`, `Implements:`, the notes), with what each of those must look like. |
| `DocHead` | `src/doc/dochead.sml` | Usage heads: `` `take (l, i)` `` at the start of a value's description is parsed with the compiler's parser and checked against the type of the specification; its arguments name the arguments for the rest of the comment. |
| `DocIR` | `src/doc/docir.sml` | The intermediate representation: modules, the entries of a signature in source order, constructors, fields. Renderers read only this. `dump` is its text form. |
| `DocExtract` | `src/doc/docextract.sml` | Syntax tree and comments to `DocIR`, in two walks: the first notes what can be documented, the second builds the modules with their comments. Specifications are shown as the source has them; the parser's derived forms (`type t = ty`, `include A B`) are recognised and undone. |
| `DocAnchor` | `src/doc/docanchor.sml` | The explicit anchors of a page, `kind-name` in lower case with symbolic identifiers spelled out (`val-op-at`) and a character above 127 as `u` and its code point (`val-u3bb`): GitHub's own anchors are useless for SML. |
| `DocMarkdown` | `src/doc/docmarkdown.sml` | Markdown as GitHub reads it: what must be escaped for text to stay text, blocks, tables. |
| `DocClaims` | `src/doc/docclaims.sml` | What implements what: the `Implements:` paragraphs of structures and functors, the ascriptions of the source, and the substructures a structure has through `structure A = B`. They give the signature pages their implementations and are written to `claims.tsv`, which `bin/rune-doc-check docs-claims` compares with what the suite matches against the specification's signatures. |
| `DocElab` | `src/doc/docelab.sml` | The library through the compiler's elaborator, file by file as the driver does it. A claim is checked by elaborating `structure Claim : SIG where type ... = S` on top, and the compiler's complaint is the diagnostic; a usage head is checked against the elaborated type of its value, with abbreviations expanded. It also answers what only elaboration knows: whether an example that is an equation is well typed (`checkExample`), what a structure without a body in the source declares and what a signature specifies with its includes (`namesOf`, `specifiedBy`, for the names beyond the signature of `structures.md`), which types have one type name (`typeNames`, for `types.md`), and whether a signature with its `where type`s says which type one of its types is or leaves it abstract (`typeSpecOf`, for the reason that `types.md` gives with every name). A library other than the Basis Library is elaborated on top of it. |
| `DocTests` | `src/doc/doctests.sml` | The checks of a test suite, read out of its sources with the compiler's parser: the labels `Structure.member/case` (literal, or literal and computed), what kind of check each is and which exception a `raises` expects, test functors expanded by the `name` each application gives. The pages list the checks of every member, and generation fails for a specified member of a claimed structure that has none. |
| `DocNotes` | `src/doc/docnotes.sml` | The notes of the doc comments (readings, errata, deviations, implementation choices, limitations) with what pins them: the `Pinned by:` globs, which must match checks of the suite, or the check whose label is the note's id. They are written to `notes.tsv` and `readings.md`; `bin/rune-doc-check docs-notes` compares the export with `deviations.txt`, so that the suite depends on the documentation and not the other way round. |
| `DocAnnot` | `src/doc/docannot.sml` | Annotations: what a file made elsewhere says about the members, `glob \| whom it is about \| text`, where the glob is that of a check's label (`*`, `?`, `[...]`). An annotation is shown under every member with such a check, and one that finds none is an error. The Basis Library's file is `tests/basis/annotations.txt`, the host lines of `deviations.txt` as `bin/rune-generate annotations` writes them. |
| `DocExamples` | `src/doc/docexamples.sml` | The pieces of `Example:` paragraphs, each a claim of type `bool`: which structure they are read in (`open Int` for `INTEGER`), the expression that `DocElab` elaborates when the documentation is made, and the program for each signature that `runedoc --examples` writes and the runner runs (`tests/runner/basis.sml`). |
| `DocArtifacts` | `src/doc/docartifacts.sml` | Extensible registry of code-generated documentation artifacts (`Figure:` / `Draw.scene` -> compact static SVG 1.1): canonical asset IDs (`fig/<id>.svg`), `Pickle.hash` source and content digests for `artifacts.tsv`, AST determinism/purity lint, pure-SML static SVG safety verifier, and batched renderer `.sml`/`.build` codegen (`--artifacts-program`). |
| `DocResolve` | `src/doc/docresolve.sml` | What a code span that is an identifier refers to: an argument of the usage head, a member of the signature (through its substructures and includes), a module; `List.map` leads to the page of `LIST`. |
| `DocPage` | `src/doc/docpage.sml` | The page of a signature: status, synopsis, overview, contents, the interface with its identifiers linked, the entries with their tables of constructors and fields, notes as quotations. |
| `DocSite` | `src/doc/docsite.sml` | A library's documentation as a tree of files: the pages, the overview by area, the index of identifiers, `coverage.md`, `structures.md` (with the names a structure declares beyond its signature), the pages of the functors, `exceptions.md` (from the `Raises:` paragraphs), `claims.tsv`, `notes.tsv`. `conventions.md` is one copy for the whole tree. The Basis Library also has `top-level.md` (what the files that every program loads declare, each name with the structure member it is and that member's description), `types.md` and `readings.md`. The ratchet of `DOCUMENTED`; checks that every anchor is unique and every link leads somewhere, that no page is too large for GitHub; writes the tree or compares it with the one on disk. |
| `DocMain` | `src/doc/docmain.sml` | The command line: `runedoc --library NAME --out DIR [--check]`, and `--page`, `--dump-ir`, `--lint` on files. |

Its tests are `tests/doc` (`make test-doc`): an input file and, next to it,
what `runedoc` is expected to make of it (`.ir`, and `.md` for the page) and
to complain about (`.diag`).

## Modules

Signatures and functors exist only at compile time. A signature elaborates
to a set of flexible type names plus an environment; `where type` and
`sharing` are realisations of those names, and ascription matches the
structure against the signature (instantiation, then enrichment) and returns
the signature's environment with the structure's stamps and constructor
tags. Opaque ascription renames the flexible names to fresh ones. A run of
sharing specifications is realised at once: its equations make classes of
flexible names by union-find, each named as the equations one at a time
would have named it, and the signature is realised once at the end; so are
the clauses of a chain of `where type`. A realisation gives back what it
does not change (`Types.changes`), so that where it changes nothing it
allocates nothing, and matching skips the unification of a value whose
scheme is the signature's own. A functor
body is elaborated once against its parameter signature when declared,
which gives the functor's signature: what the body gave and the type names
it made (`Elaborate.summary`). An application is typed by that signature
(rule 54): the summary realised -- the parameter's names by the argument's
types, the body's names by fresh ones. The body is compiled once, to a
function from its parameter's record to its result's (`Elaborate.functorCode`,
`Translate.functorFun`), and an application calls it with the argument's
record (`Elaborate.callCode`); the middle end gives a whole program and a
unit's own applications their copies back (`Expand`; [ir.md](ir.md),
*Functors compiled once*). A structure that no functor reaches stays
flattened to globals; datatype tags are by their constructors' names, so a
specification and its argument agree, and datatypes and exceptions in a
body are generative per application.

## Bootstrapping

The compiler is compiled by itself, and the result is what Rune ships.
`make boot` first compiles the sources into `build/bootstrap/rune.rbc`, a
stage-0 image that is not shipped. The compiler for that step is the first
of the Rune release, Poly/ML and MLton, unless `BOOTHOST` names one. The
release compiles the current sources against the Basis it ships, and that
image runs on the release's `runevm`; Poly/ML and MLton compile them against
their own Basis. Each of those compilers emits this tree's bytecode.
`bin/rune-bootstrap` runs that image on `bin/runevm` and compiles the same
sources into `bin/rune.rbc`.
`runevm` executes `bin/rune.rbc` as
`bin/rune-boot`, and `bin/rune` names that. The host builds
`bin/rune-mlton`, `bin/rune-smlnj-legacy`,
`bin/rune-smlnj32`, `bin/rune-smlnj-dev`, `bin/rune-polyml` and `bin/rune-mlkit`
exist to build stage 0 and to check the compiler: `make bootstrap` verifies
that the self-hosted compiler reproduces `bin/rune.rbc` byte for byte (and
`bin/rune.stack.rbc`, the stack bytecode of the same compiler), and
`cross/*`, the hosts' suite `host:cross` (`make check-hosts`, with every
host), verifies that all seven builds agree on every test program.
This works because every
pass is deterministic (ordered maps, counter-generated stamps, reals passed
through as text) and because the compiler sources use only what Rune itself
supports (`docs/building.md`, portability rule 6): explicit `IntInf`
operations and the `TextIO`/`BinIO` file streams of Rune's basis.

None of the builds knows where the basis library is: `--lib DIR` is
required, and each `bin/rune*` is a wrapper script that supplies it and execs
the payload beside it. The bytecode therefore contains no path, and
`make install` only has to write a different wrapper.

## Virtual machine

| File | Contents |
|---|---|
| `runtime/vm.h` | The state of a program that runs, in three structs by who owns it -- `VM` a worker's, `Fiber` a line of control's, `VMShared` the program's ([runtime.md](runtime.md), *The state, in three*) -- and the shared API; the enumerations of tags and kinds. |
| `runtime/value.h` | The layout: `Value`, `Obj`, and every operation on them -- tag tests, `mk_*`, the payloads, the header, fields, sizes, forwarding. The one place in C that knows it; `runtime/register/jit/masm.c` is the same in machine code (docs/plans/heap-layout.md, M3). |
| `runtime/isa.h` | Generated by `runeisa`: what the two instruction sets share -- the version of an `.rbc`, the fingerprint of each set, the enum their flow tables are written in. The shared files include it and nothing of `runtime/stack`. |
| `runtime/loader.c` | Reads and validates `.rbc` (see `docs/bytecode.md`), from a file or from memory; disassembler. |
| `runtime/runtime.c` | What a VM does besides dispatching: stacks, frames, handlers, exception raising and the trace of a failure, structural equality, `vm_start` (how a program begins) and `vm_exit` (how a run ends). |
| `runtime/stack/interp.c` | The dispatch loop: `vm_run` is `vm_start`, then `vm_loop`. Its cases are the bodies of `src/isa/stack.sml`, which `runeisa` writes into `runtime/stack/interp_cases.h`, and into `runtime/stack/ops.h` those that are functions. |
| `runtime/heap.c` | Allocation and its slow path, the representation's boxes, and the handles C holds across a collection. |
| `runtime/gc/` | The collector: the heap's chunks of 2 MiB, the huge chunks of objects of more than half of one, and their tables (`gc.h`, `chunk.c`), the addresses they lie in and the nursery, a pool of pieces (`nursery.c`), the minor collection (`minor.c`; the barrier's cards and the crossing map; what one worker's and that of several have in common in `minor_body.h`), the collections that several workers do together (`collectors.h`, `collectors.c`, what each of them has, and how the others are asked for; `together.h`, what they do to one another; `minor_many.c`, of the nursery; `mark_many.c`, of the whole heap; `beside.c`, of a cycle of the low-pause collector, beside the fibers that run), the full collection of each old space (marking, `mark.c`; the throughput collector's, `immix.c`; the low-pause one's, `segfit.c`, and its cycles, `cycle.c`; the compactor, `compact.c`; and the Cheney copier of `--nursery 0`, `copy.c`, where a collection of any kind begins), the tables of which code reads which global (`caf.c`), sharing (`share.c`), the large-object space (`los.c`), `--gc-verify` (`check.c`) and `--gc-log` (`log.c`). |
| `runtime/image.c` | `fork` where the system has none (Windows) or `runevm --emulate-fork` asks: the VM's whole state is written to a second VM, started as `runevm --resume`, which moves the heap's pointers to its own heap and carries on in the dispatch loop with `fork` returning 0. |
| `runtime/files.c` | The VM's files: the table of handles, the descriptors behind them, what waits to be written to each, in the runtime or in a stream's array in the heap, and who writes it at the end of a run ([runtime.md](runtime.md), *The files*). |
| `runtime/prims.c` | One function per primitive; the dispatch table is generated from `src/isa/prims.sml`. |
| `runtime/sys/sys.h`, `runtime/sys/sys_posix.c`, `runtime/sys/sys_win.c`, `runtime/sys/sys_none.c`, `runtime/sys/posix.h` | The system layer: what the primitives of time, files, processes, `Posix` and sockets need from the operating system, with the networking calls of `NetSys` (`sys_net_*`: reentrant, an error in each answer, addresses in one encoding of the layer's; [runtime.md](runtime.md), *The system layer*). `sys_posix.c` is the one for POSIX systems and `sys_win.c` the one of `make windows` (see `docs/building.md`); `make SYS=none` links `sys_none.c` instead, which fails every call with `ENOSYS`, so the rest of the VM stays ISO C. `posix.h` has the forms of a message, of its flags and of a file's kind that `sys_posix.c` shares with the ring of operations that wait. `runtime/sys/sys_win.h` is between `sys_win.c` and `io_win.c` alone. |
| `runtime/fiber.h`, `runtime/fiber.c`, `runtime/gc/fibers.c` | Fibers, a program's threads: the switch, the run queue of a program of one worker and the primitives; and the collector's part, which stacks it takes and which fibers it frees ([runtime.md](runtime.md), *Fibers*) |
| `runtime/world.h`, `runtime/world.c`, `runtime/register/many_loop.c` | Several workers for the fibers of one program (`runevm --workers=N`): their threads, the stop of all of them, what they share and the loop they run ([runtime.md](runtime.md), *Workers*) |
| `runtime/monitor.c` | The thread that says when a fiber's turn is over, by the clock, and of several workers watches those that are in C for long ([runtime.md](runtime.md), *Turns* and *The watchdog*) |
| `runtime/events.h`, `runtime/events.c` | What each worker does, and when, written by `runevm --events FILE` ([runtime.md](runtime.md), *What is counted, and the events*) |
| `runtime/parking.h` | How a fiber parks and is woken where several workers run the fibers: what the fiber, who gives it a value and who interrupts it each do, without a lock ([runtime.md](runtime.md), *What the workers share*) |
| `runtime/scheduler.h`, `runtime/scheduler.c` | Which fiber each of several workers runs next: their queues, the search of one that has none and its sleep. It knows no VM ([runtime.md](runtime.md), *The scheduler's queues*) |
| `runtime/topology.h`, `runtime/topology.c`, `runtime/sys/sysfs.c` | The machine: its hardware threads and those the process may use, the sets they are grouped in, the tree and the levels those make ([runtime.md](runtime.md), *The machine*). `topology.c` is the model, `sysfs.c` the reader of a Linux system's files, for the machine the VM runs on or for a recording of another's, and `sys_topology` of the system layer is Windows' own. Read when `Runtime.processors` or `bin/rune-topology` asks, and never otherwise. |
| `runtime/sys/glibc_floor.h` | Binds `fmod`, `strtol` and the `scanf`s, which glibc 2.38 has new versions of, to their older ones on x86-64 glibc, so that VMs built on a newer glibc, and the executables of `rune --native`, start on glibc 2.34, the oldest the air-gap kit is carried to ([testing.md](testing.md), *The air-gap kit*); `value.h` and `sys_posix.c` include it. |
| `runtime/main.c` | Command line handling. |
| `runtime/copies.c`, `runtime/sys/threads_posix.c`, `runtime/sys/threads_win.c`, `runtime/sys/threads_none.c` | `runevm --copies N`: a program run in N VMs of one process, a thread each, which is how the tests hold the runtime to keeping no VM's state in a variable of the process ([runtime.md](runtime.md), *The process's state*); and the system layer's threads, in files of their own since a native executable's runtime starts none. |
| `runtime/io_ops.h`, `runtime/io.c`, `runtime/io_backend.h`, `runtime/sys/io_posix.c`, `runtime/sys/io_posix.h`, `runtime/sys/io_uring.c`, `runtime/sys/io_win.c`, `runtime/sys/io_none.c` | Operations that wait, asked for and answered later: the interface, what is the same on every system (records and their buffers, deadlines, the closing of a descriptor that others wait on, wakes, helper threads), what a backend answers, and the backends: Linux' ring (`io_uring.c`), `epoll` where the ring is refused (`io_posix.c`), Windows' completion port (`io_win.c`), and the calls made in place where there is none ([runtime.md](runtime.md), *Operations that wait*). Nothing calls it yet; of the command-line VMs alone, as the threads are. |
| `runtime/timer.h`, `runtime/timer.c` | The heap of timers under it: a binary heap with one owner, whose timers lie in what they are for. |
| `runtime/register/interp.c`, `runtime/register/reg_loop.h` | `runtime/register`'s loop for the register bytecode (`bin/runevm`; [bytecode.md](bytecode.md), The register bytecode): the words its bodies are written in, and the loop itself, which `interp.c` includes twice, plain and traced, and three files beside it once each: `slice_loop.c` for `--slice`, `debug_loop.c` for the debugger and `many_loop.c` for several workers. Its cases are the bodies of `src/isa/regs.sml`, which `runeisa` writes into `runtime/register/reg_cases.h`, with `runtime/register/reg_labels.h` for the computed goto and the tables of `runtime/register/regops.h`. |
| `runtime/register/isa_regs.c`, `runtime/register/regvm.h` | What of `runtime/register` is its instruction set's: the check of a program (with each function's deepest stack), the disassembler, the fingerprint. Linked in place of `runtime/stack/isa_stack.c`. |
| `runtime/register/live.c`, `runtime/register/live.h` | What is live where in a function of the register bytecode: the registers an instruction reads and writes, the backward walk over a function, and what a frame that waits for a call still needs, which the collector asks for (`VM.frame_live`). One analysis for tier 2's homes and for the roots. |
| `runtime/register/fastprim.h` | The common case of the primitives compiled code does in line, done in the loop from the registers. |
| `runtime/register/jit.h`, `runtime/register/jit.c` | The JIT's view of a program (a code object per function) and the protocol between the driver, `vm_loop`, and the engines that run a frame ([plans/jit.md](plans/jit.md)); the compiler itself is in `runtime/register/jit/` ([the README](../runtime/register/README.md)). |
| `runtime/register/README.md` | `runtime/register` as built, kept current by every change to it ([plans/jit.md](plans/jit.md)). |

The folders say what depends on what. The runtime both VMs link is directly
under `runtime/`, with the system layer in `runtime/sys/`; `runtime/stack/`
and `runtime/register/` are the two VMs' loops and instruction sets;
`runtime/native/` is what native code of `rune --native` needs of its own, the
layout it is made for (`native_offsets.h`) and an executable's entry point
(`start.c`), and
`runtime/census/` the instrumented build ([census.md](census.md)). A file
names a header of another folder by its path from `runtime/`
(`sys/sys.h`, `register/jit.h`), so a dependency across folders shows in
the include.

Everything but `runtime/stack/interp.c`, `runtime/main.c` and `runtime/register` is the runtime, which the
Makefile also builds as `build/librune.a` for this machine: `bin/runevm-stack` is
the two linked against it, and `bin/runevm` is `runtime/register` linked
against it. A native executable is linked with `build/librunevm.a`, the whole
of `bin/runevm` built for that ([native.md](native.md), *Executables*).

Foreign callbacks use the bounded interpreter delimiter described in
[ffi/callbacks.md](ffi/callbacks.md). They never enter `vm_loop`, the register
JIT driver, or native code; the ordinary driver remains nonrecursive.
Parked native frames retain precise GC masks by stable frame identity.

GC discipline in C: an allocation may move every heap object, so primitives
read their arguments from the stack (not popped) until the result exists, and
temporaries that must survive an allocation are pushed on the value stack
(`vm_cons` shows the pattern). With several workers a poll and the wait for a
lock of the runtime's are such places too, since another worker may collect
there ([runtime.md](runtime.md), *Workers*).

[runtime.md](runtime.md) is the same machine seen from a running program:
the layout of a value, when the collector moves it, the limits, what makes a
run reproducible, and where the platform shows through.

## Basis library

`lib/basis/*.sml` is ordinary SML compiled before a program that needs it; the
order is in `lib/basis/library.build` (docs/build.md), and what each file
provides and requires is worked out from the sources, the library's index,
which a compile derives and keeps in its store (`LibraryIndex`;
`rune --basis-index` prints it). A
file that is loaded on demand declares modules and types only, all listed in
its provides column, so that the top-level
environment of a program does not depend on which files it happens to load. Two
files are compiled before every program: `initial.sml` (`option`, `order` and
the exceptions that are not built in) and `pervasive.sml` (the values of the
top-level environment, written on primitives; `List.map` is the top-level
`map`, not the other way round, so that these 90 lines need no other file). The
driver loads a file on demand when the program names something it provides,
with the files it requires. The last files of the list are `seal` files: each
binds the structures of one file again, ascribed to their signatures
(`structure List : LIST = List`), and is loaded for a program that names one
of them, never for a file of the library. So the library is compiled with
every structure whole, its helpers included, and a program sees what the
specification names. A seal is opaque where it makes a type abstract that no
other signature names (`Date.date`, the ids of `Posix`), and keeps the types
that other signatures name by `where type`, because those signatures were
elaborated with the structure whole. A `final` file (`epilogue.sml`, which runs the
`OS.Process.atExit` actions) is compiled after the program, and only when
the files it requires are loaded already. Primitives are bound with
`_prim "name" : ty`. The tags of `option` and `order` are relied upon by
primitives that construct options.

Other libraries sit beside the basis library under the `--lib` directory
(`lib/test/property`), or under a root that a workspace's `rune.workspace`
names ([build.md](build.md), *The workspace*), each with a `library.build`
and an index of the same form (`LibraryIndex`, `BasisManifest`). `rune
--library NAME` adds
a library's entries after the basis library's, with those of the libraries
its build file requires before it, and
the files are chosen from all of
them together, by path. A library's requires column names what it uses of
the basis library, so that a program that names only the library loads what
the library needs. The driver elaborates the basis library with `_prim`
allowed, then the other libraries without, then the program; runedoc
elaborates a library on the same terms (`DocElab.library`). A library with
a header (docs/build.md) is compiled in the basis library and what it
requires alone, and a program sees what it names: `BasisManifest.scopes` says
what each scope sees, `select` chooses by it, and `LibraryScope`'s walk puts
each file in its scope, for each of the compiler's ways through the libraries.

## rhc

rhc, the Haskell 2010 and Haskell 98 compiler ([rhc.md](rhc.md) for its use), is a second
front end on the same compiler, built by Rune alone (`rhc.build`, D42 of
[plans/language/haskell98.md](plans/language/haskell98.md)):

```
FILE.hs ──► RhcGraph ──► HsLexer, HsLayout ──► HsRename, ──► HsKinds, HsInfer, ──► HsDesugar, ──► Core ──► CoreToMid ──► Mid ──► MidPipeline
            modules       HsParser            HsFixity      HsClasses, HsDerive    HsMatch                                       (Rune's passes,
            and groups    AST                 names         evidence (HsEvidence)                                                Lower, a target)
                                                             │
                                               HsLint: a second inference, the evidence replayed, the Core held to the source types
```

**Where it joins.** rhc meets Rune's compiler at Mid (D1): everything from
Mid down is shared, nothing above it. `lib/compiler/mid.build` is that
layer, Mid and its text, codecs and lints, Rune's optional passes,
`Lower`, the targets, `Emit`, the linker and the store, with no lexer,
parser, elaborator, `Translate` or `ToMid` of SML's (D41); rhc's build is a
friend of the compiler's library and uses it alone, with a `Config` of its
own (`src/rhc/config.sml`, rhc's identity, over `rhc.plan`). A front end
gives Mid what [ir.md](ir.md), *What a front end gives Mid*, says, and runs
`MidPipeline.lowOfMid` with the passes it chooses. Mid took two things for
a lazy language: a suspension type `susp` with forcing as one primitive
node (form C, D3; [ir.md](ir.md), *Suspensions*), and types a variable
heads, Haskell's `m a` and `(->)`, with a forall in fields (D4).

**The front end** is `lib/language/haskell`, in layers that each name only
those before it (`library.build`): the syntax (`syntax.build`: the
lexer, the layout algorithm of 9.3, the parser and its printers), names
(`names.build`: modules and their exports, the renamer, fixity
resolution after renaming, and `HsUsage`, what a compile reads of other
units), types (`types.build`: kinds, the checker by dependency group,
classes and instances, evidence records for every overloaded use, deriving,
and a module's interface), Core (`core.build`), HsLint (`hslint.build`)
and desugaring (`desugar.build`: the Report's translations and its order
of matching). `src/rhc` is the driver: the module graph and its strongly
connected groups (`RhcGraph`), names and checking over the graph
(`RhcNames`), units (`RhcDriver`), the options (`RhcOptions`) and `main`.
Every module has a language (`HsLanguage`): an edition, Haskell 2010 or
Haskell 98, and a set of features, GHC's names, resolved from the command
line and the module's header, which each stage asks of the module it is
working on ([rhc.md](rhc.md), *A module's language*). The library a program
reads, `share/rhc/haskell2010` or `share/rhc/haskell98`, is its
`--language`'s, whatever a module's edition (`RhcLibrary`).

**Core** (D2) is rhc's own typed lazy language: System F with a type
variable applied, lazy `let` and `letrec`, and `case` as the one place a
value is forced, with a text form that reads back to the same program
(`CoreText`). Desugaring makes it; `CoreLint` checks it at every level;
`CoreInterp` runs it, the reference the compiled program is held to; and
`CoreRuntime` and `CorePrim` are the primitives the Report leaves to an
implementation, which the library's `PreludeRuntime` names. `CoreToMid`
lowers it: a lazy slot to a `susp`, a forcing `case` to Mid's force and
its `Case`, and Core's types to Mid's, a type variable applied among them
([ir.md](ir.md), *Mid*).

**The checks.** Beside CoreLint and Mid's lints, HsLint (D54) checks a
program a second time at level 2: an inference of its own, a
transliteration of Typing Haskell in Haskell that shares nothing with the
checker but the renamer, the checker's evidence records replayed by
Faxén's rules and held to it, and the Core desugaring made held to the
translation of the source types (the target check). A program the checker
accepts and HsLint refuses is a bug of rhc's.

**Units and the store** (D43 to D45). Each strongly connected group of the
module graph is a unit, checked from the interfaces of the units before it
(`HsModIface`, by entity, with fingerprints by recursive group) and
desugared alone; its entry in the store, Rune's `UnitStore` with a format,
head and key of rhc's (`RhcStore`), keeps its interfaces (`HsIface`), its
desugaring's interface, HsLint's part of it and its Core, and is taken
again where every read its compile made (`HsUsage`) gives what it gave.
The link joins the units' Core and compiles what `main` reaches whole,
behind a memo of its own. Each language's library is compiled once by make
into one store, the snapshot `bin/rhc.layer`, from which every check and
compile of `bin/rhc` takes the library's units, whatever `--language`
says, so that a program's compile reads its own modules alone
(`RhcDriver.front`); `--whole` reads the library too, the reference.
[units.md](units.md), *rhc's units*, has the store's details and what a
compile costs.

**Tests** are `tests/hs` and the `hs*` families of `tests/runner`
([testing.md](testing.md), *rhc's tests*): each Report's statements as rows
of a table, `tests/hs/conformance.tsv` and `tests/hs2010/conformance.tsv`,
each held by tests, the extensions' programs (`tests/hs/ext`), the corpora
against the oracles, Haskell 98 mode held byte for byte from one rhc to the
next, and the snapshot, the units and the interpreter against the whole
compile.

## rprolog

rprolog, the ISO Prolog compiler with opt-in SWI-Prolog 9.0.4 extensions
([rprolog.md](rprolog.md) for its use), is a second-class language front end
in the style of rhc, built by Rune alone (`rprolog.build`, D17 of
[plans/language/prolog.md](plans/language/prolog.md)):

```text
FILE.pl ──► PlLexer, PlParser ──► PlModule ──► PlDcg, PlChr, ──► PlCompile ──► Wam ──► WamToMid ──► Mid ──► MidPipeline
            UTF-8 / WD TS         ISO 13211-2  PlTableExpand     indexing,    WamText  hybrid       MidLint (Rune's passes,
            13211-4, dynamic op   or Quintus   DCGs, CHR w_r,    cuts, det &  WamLint  2-cont CPS   MidText  Lower, a target,
            table, Pratt AST      module IR    SLG tabling       shift-free   WamInterp + direct             Link.unitCode)
                                                                                                                  ▲
                                                                                bin/rprolog.support.layer ────────┘
```

**Where it joins.** Like rhc, rprolog meets Rune's compiler at Mid (D1) through
`lib/compiler/mid.build` (with `rprolog.build` listed in `friends` of
`lib/compiler/library.build`) and a `Config` of its own (`src/rprolog/config.sml`
over `rprolog.plan`), with **zero changes** to `Mid`, `Low`, the bytecodes, or
the VM.

**The front end, WAM-lite IR, and driver.** `lib/language/prolog` holds the
reusable Prolog compiler library in layered sub-builds (`library.build`):
`syntax/syntax.build` (`PlSource`, `PlToken`, `PlOp`, `PlAst`, `PlLexer`,
`PlParser`, `PlPrint`), `modules/modules.build` (`PlModule`, supporting strict
ISO/IEC 13211-2:2000 by default and Quintus/SWI modules under
`--modules=quintus`), `expand/expand.build` (`PlDcg` for ISO TS 13211-3 DCGs,
`PlChr` for CHR $\omega_r$, and `PlTableExpand` for SLG tabling),
`wam/wam.build` (`PlTerm`, `Wam`, `WamText`, `WamLint`, and the `WamInterp`
reference interpreter), `compile/compile.build` (`PlCompile`), and
`runtime/runtime.build` (`PlArith`, `PlIo`, `PlDb`, `PlSolvers`, `PlTabling`,
`PlBuiltins`, `PlSupport`). `lower/lower.build` (`WamToMid`, `SupportAbi`) is
used by friend build `rprolog.build` alongside `src/rprolog` (`RprologOptions`,
`RprologIface`, `RprologStore`, `RprologUnits`, `RprologDriver`,
`RprologMain`).

**Standalone solver libraries and Prolog libraries.** Four standalone,
Rune-only SML libraries live directly under `lib/` (D5, D17): `lib/rational`,
`lib/bdd`, `lib/simplex`, and `lib/fd`. Prolog source libraries live under
`share/rprolog/`: `iso/` (`boot.pl`, `iso_modules.pl`) and `ext/` (`lists.pl`,
`dcg.pl`, `attvar.pl`, `coroutining.pl`, `chr.pl`, `clpb.pl`, `clpq.pl`,
`clpr.pl`, `clpfd.pl`, `tabling.pl`, `tables.pl`, `increval.pl`, `swi.pl`).

**Support layer, snapshot, and units.** `make rprolog` precompiles
`lib/language/prolog/runtime/support_entry.sml` (and its closure over
`lib/{unicode,rational,bdd,simplex,fd}`) with `bin/rune --units` into a frozen
SML support layer `bin/rprolog.support.layer` (`registers/` and `stack/`, each
with a `support.abi` manifest) that compiled Prolog programs link through
Rune's `Link.unitCode` (D6). Prolog modules are cached individually in
`RprologStore` (over Rune's `UnitStore`) with target-independent `RprologIface`
and `WamText` entries, prebuilt for `share/rprolog` into `bin/rprolog.layer`
([units.md](units.md), *rprolog's units*).

**Tests** are `tests/pl` (`make test-rprolog`; [testing.md](testing.md),
*rprolog's tests*) and `tests/lib/{rational,bdd,simplex,fd}` (`make test-lib`,
Rune-only).

## rscheme

rscheme, the multi-standard Scheme compiler (IEEE 1178-1990, R4RS, R5RS, R6RS,
and R7RS-small) with opt-in 18-SRFI support and built-in interactive REPL and
debugger ([rscheme.md](rscheme.md) for its use), is a third second-class
language front end in the style of rhc and rprolog, built by Rune alone
(`rscheme.build`, D17 of [plans/language/scheme.md](plans/language/scheme.md)):

```text
FILE.scm ──► ScmLexer, ScmReader ──► ScmExpand ──► ScmLibrary ──► ScmCore ──► ScmOpt ──► ScmToMid ──► Mid ──► MidPipeline
             UTF-8, datum labels,    Flatt sets    define-lib /   letrec*,    const fold,  CPS +         MidLint (Rune's passes,
             #!fold-case, Clinger    of scopes,    (library ...)  assign-conv cwv fusion,  direct twins  MidText  Lower, a target,
             floats, #u8/#vu8        syntax-rules  cond-expand    ScmCoreText direct twins                         Link.unitCode)
                                     & syntax-case                ScmCoreLint                                      ▲
                                                                  ScmInterp                                        │
                                                                  bin/rscheme.support.layer (always) ──────────────┤
                                                                  bin/rscheme.eval.layer (when eval/load used) ────┘
```

**Where it joins.** Like rhc and rprolog, rscheme meets Rune's compiler at Mid
(D3) through `lib/compiler/mid.build` (with `rscheme.build` and
`tests/scm/abi/support_abi.build` listed in `friends` of
`lib/compiler/library.build`) and a `Config` of its own (`src/rscheme/config.sml`
over `rscheme.plan`), with **zero changes** to `Mid`, `Low`, the bytecodes, or
the VM.

**The front end, `ScmCore` IR, and driver.** `lib/language/scheme` holds the
reusable Scheme compiler library in layered sub-builds (`library.build`):
`syntax/syntax.build` (`ScmSource`, `ScmDialect`, `ScmDatum`, `ScmLexer`,
`ScmReader`, `ScmPrint`), `core/core.build` (`ScmCore`, `ScmLetrec`,
`ScmAssignConv`, `ScmCoreText`, `ScmCoreLint`, `ScmInterp`),
`expand/expand.build` (`ScmScopes`, `ScmSyntaxObj`, `ScmExpand` Flatt
sets-of-scopes expander with strict explicit R6RS phasing default and
`--phasing=implicit`, `ScmExpandLint`), `library/` (`ScmLibrary`,
`ScmR6rsLib`), and `runtime/runtime.build` (`ScmVal`, `ScmNum`, `ScmEqual`,
`ScmControl`, `ScmRecords`, `ScmPorts`, `ScmBytevec`, `ScmHashtab`, `ScmEnums`,
`ScmPrims`, `ScmSupport`). `lower/lower.build` (`ScmOpt`, `ScmToMid`,
`ScmSupportAbi`) is used directly by friend build `rscheme.build` alongside
`src/rscheme` (`ScmOptions`, `ScmIface`, `ScmStore`, `ScmUnits`, `ScmDriver`,
`ScmMain`, and `src/rscheme/repl/*`).

**Reusable library upgrades and Scheme libraries.** Full Unicode 18.0.0
`CaseFolding.txt` (C+S+F) and `SpecialCasing.txt` (including `Final_Sigma`) live
in host-portable `lib/unicode` (`CaseFold`, generated by
`bin/rune-generate unicode`); exact `rationalizeExact` lives in Rune-only
`lib/rational`. Scheme standard and SRFI library sources live under
`share/rscheme/` (`common/`, `ieee/`, `r4rs/`, `r5rs/`, `r7rs/scheme/`,
`r6rs/rnrs/`, and opt-in `srfi/`).

**Split support layers, snapshot, and units.** `make rscheme` precompiles
`lib/language/scheme/runtime/support_entry.sml` into `bin/rscheme.support.layer`
(`registers/` and `stack/`), and precompiles `eval_runtime.build` into
delta-filtered `bin/rscheme.eval.layer`, linked via `ScmSupportAbi` and
`Link.unitCode` only when `eval`/`load`/`environment`/`interaction-environment`
is reachable (D7). Standard libraries are cached individually in `ScmStore`
(magic `"RSC"`, version `1`) with `ScmIface` (`"SCI1"`, serializing Flatt
integer scope sets and `ScmCoreText` transformers) and prebuilt into
`bin/rscheme.layer` ([units.md](units.md), *rscheme's units*).

**Tests** are `tests/scm` (`make test-rscheme`; [testing.md](testing.md),
*rscheme's tests*) and `tests/lib/{unicode,rational}` (`make test-lib`;
`unicode.case-fold` also runs across all six SML hosts in `make test-lib-hosts`).

## rlisp

rlisp, the ANSI Common Lisp compiler (26 ANSI X3.226-1994 chapters, 978
`COMMON-LISP` symbols, and CLOS/AMOP) with five opt-in extensions
(`--ext=mop`, `gray-streams`, `pln`, `extensible-sequences`, `os`, or
`--extensions=modern`; `bordeaux-threads` and weak references are deferred)
and built-in interactive REPL and restart-driven
condition debugger ([rlisp.md](rlisp.md) for its use), is a fourth second-class
language front end in the style of rhc, rprolog, and rscheme, built by Rune
alone (`rlisp.build`, D17 of [plans/language/lisp.md](plans/language/lisp.md)):

```text
FILE.lisp ──► ClReader, ClReadtable ──► ClExpand ──► ClLibrary ──► ClCore ──► ClToMid ──► Mid ──► MidPipeline
              UTF-8, readtables,        defmacro,    ANSI CL /     direct-    direct      MidLint (Rune's passes,
              dispatch macros,          symbol/comp  opt-in ext    style IR,  lowering    MidText  Lower, a target,
              sharp-eq (#n=/#n#),       macros,      stdlib &      ClCoreText                      Link.unitCode)
              package-qualified syms    closures     packages      ClCoreLint                            ▲
                                                                   ClInterp                              │
                                                                   bin/rlisp.support.layer (always) ─────┤
                                                                   bin/rlisp.eval.layer (eval/compile) ─┤
                                                                   bin/rlisp.stdlib.layer (CL units) ────┘
```

**Where it joins.** Like rhc, rprolog, and rscheme, rlisp meets Rune's compiler
at Mid (D3) through `lib/compiler/mid.build` (with `rlisp.build` and
`tests/cl/abi/support_abi.build` listed in `friends` of
`lib/compiler/library.build`) and a `Config` of its own (`src/rlisp/config.sml`
over `rlisp.plan`), with **zero changes** to `Mid`, `Low`, the bytecodes, or
the VM. Its `ClCore` IR and lowering are 100% direct-style using Rune's native
closures and prompt/abort handlers (D1, D2).

**The front end, `ClCore` IR, and driver.** `lib/language/lisp` holds the
reusable Common Lisp compiler library in layered sub-builds (`library.build`):
`pkg/pkg.build` (`ClSym`, `ClPackage`), `syntax/syntax.build` (`ClSource`,
`ClReadtable`, `ClReader`, `ClPrint`), `core/core.build` (`ClCore`,
`ClCoreText`, `ClCoreLint`, `ClFasl`, `ClInterp`), `expand/expand.build`
(`ClLambdaList`, `ClExpand`, `ClExpandLint`), `runtime/runtime.build` (`ClVal`,
`ClNum`, `ClEqual`, `ClSpecial`, `ClControl`, `ClArray`, `ClHashtab`,
`ClSubtype`, `ClClosRt`, `ClPathname`, `ClStream`, `ClPrims`, `ClSupport`), and
`library/cl_library.sml` (`ClLibrary`). `lower/lower.build` (`ClToMid`,
`ClSupportAbi`) is used directly by friend build `rlisp.build` alongside
`src/rlisp` (`ClOptions`, `ClIface`, `ClStore`, `ClUnits`, `ClDriver`,
`ClMain`, and `src/rlisp/repl/*`). Common Lisp ANSI chapters and opt-in
extension sources live under `share/rlisp/` (`ansi/` and `ext/`).

**Four-layer packaging, snapshot, and units.** `make rlisp` precompiles
`lib/language/lisp/runtime/support_entry.sml` into `bin/rlisp.support.layer`
(`registers/` and `stack/`), precompiles `eval_runtime.build` into
delta-filtered `bin/rlisp.eval.layer`, precompiles the `share/rlisp/ansi/*`
stdlib units (`bin/rlisp.stdlib.layer` with `.cli` interfaces, `.rbu` objects,
`base.rbl`/`base_eval.rbl` link manifests, and `stdlib.manifest`), and freezes
cross-config unit entries into `bin/rlisp.layer`
([units.md](units.md), *rlisp's units*).

**Tests** are `tests/cl` (`make test-rlisp`; [testing.md](testing.md),
*rlisp's tests*) and `tests/lib/{unicode,rational}` (`make test-lib`).

## Adding a language feature (checklist)

1. Lexer/parser/AST as needed; elaboration (types + annotations); translation
   to Lambda; the rest of the pipeline (Mid, Low and the targets) only if
   a new Lambda construct is required.
2. If the VM needs a new instruction or primitive: `src/isa/stack.sml` /
   `src/isa/prims.sml` and `make isa`, implement in `runtime/`, document in
   `docs/bytecode.md`. `make isa` runs the compiler there is, which does not
   know a new primitive yet: a pass that makes one comes after it. A primitive
   also changes the key of the layout that native code is made for, so `make
   templates` follows, or the VM refuses every program of `--native`.
3. Add `tests/lang/<id>_<name>.sml` + `.expected` (verify the expected output
   by hand, not just by running Rune) and the row `<id>` in `docs/language.md`.
4. `make check` must pass (all three compiler builds, identical bytecode,
   docs in sync).
