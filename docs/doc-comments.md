# Writing doc comments

The reference documentation of a library is generated from its sources by
`runedoc` ([plans/docgen.md](plans/docgen.md)). This page is for whoever
writes the comments: where a comment must stand to document something, and
the small language it is written in. `make check-docs` runs
`runedoc --lint` over `lib/basis` and `src`, so a comment that breaks these
rules fails the build.

## Where a comment stands

The signature is what is documented. A comment documents

* **the item directly below it**, when it is on lines of its own and no blank
  line separates them: a `signature`, `structure` or `functor`, a
  specification (also one after `and`), a constructor on its own line, a
  field of a record type;
* **the item that ends on its line**, when it follows code: a constructor, a
  field (the comma after it does not matter), a specification. Of several
  items that end there it is the innermost, so a comment after the last
  constructor of a datatype documents that constructor; to document the
  datatype, write above it.

```sml
(* Shapes. This comment documents the datatype. *)
datatype shape =
    Circle of {centre : real * real,   (* where it is *)
               radius : real}          (* this one documents Circle, not radius:
                                          the brace ends the constructor *)
  | Square of real                     (* the length of a side *)
```

Inside a signature two more kinds of comment mean something:

* a comment that starts with `----` is a **section heading**:
  `(* ---- Taking lists apart ---- *)`;
* a comment on lines of its own that a blank line (or `end`) follows is
  **prose** of the section it stands in.

Anything else in a signature is an error: a comment after something that
cannot be documented (an argument type, an `=`), two comments stacked above
one item. No comment is dropped silently. In structure bodies only the
comment above a `structure` binding is read; everything else is yours.

## The language

Plain prose is always correct. A comment is paragraphs separated by blank
lines.

| You write | It means |
|---|---|
| `` `code` `` | code; it may wrap over a line end. A span that is one (long) identifier is a reference and becomes a link |
| a paragraph indented by four, after a blank line | a block of code |
| lines that start with `- `, after a blank line | a list |
| `https://...` | a link |
| anything else | text, as it stands: `*`, `_`, `<`, `[`, `\|`, `'a` and quotation marks are not markup |

`Subject: explanation` at the start of a paragraph is ordinary prose, unless
the subject is one of the reserved words below.

### Usage heads

Begin the description of a function with the function applied to arguments:

```sml
(* `take (l, i)` is the list of the first `i` elements of `l`. *)
val take : 'a list * int -> 'a list

(* `l @ m` is the elements of `l` followed by those of `m`. *)
val @ : 'a list * 'a list -> 'a list

(* `joinDirFile {dir, file}` ... : fields may be named as in a pattern. *)
```

The head is parsed by the compiler's parser, under the fixity of the top
level (so `@` is applied infix and `<<` is not: `` `<< (w, n)` ``), and checked
against the type: the arity of tuples, the labels of records, the number of
curried arguments (an argument beyond the arrows is accepted where the result
is a type constructor, which may abbreviate a function type, as for
`scan getc strm`). The names of the arguments are the names the rest of the
comment uses for them. The first paragraph is also the summary that index
pages show, so keep it to a sentence or two.

One comment can document a run of values: those that follow the first with
no blank line and no comment of their own, provided the first paragraph has a
head for each (`` `toLarge i` and `fromLarge i` convert ... ``).

### Reserved paragraphs

A paragraph that starts with one of these words and a colon is checked. The
set is closed and case-sensitive.

| Paragraph | In the comment of | What follows the colon |
|---|---|---|
| `Raises:` | a value | the exception in backquotes, then when it is raised; one paragraph per exception |
| `Law:` | a value | an equation or a `bool`, in backquotes, with its conditions (*Laws*) |
| `Complexity:` | a value | prose |
| `Example:` | anything | code; every piece is a closed `bool` that is true, and is run (below) |
| `Counterexample:` | anything an example may document | a claim, in backquotes, that does not hold (*Counterexamples*) |
| `Figure:` `Figure (slug):` | signature overview, prose, signature entry (not `include`/`sharing`), structure | caption/alt text + indented code block (or one inline code span) of type `Draw.scene` (*Figures*) |
| `See also:` | anything | references in backquotes |
| `Equivalents:` | a signature, structure, functor, declaration, or signature entry (not `include`/`sharing`, constructor, field, or prose) | external counterparts in backquotes |
| `Area:` | a signature, a functor, a structure that no signature describes | the area of the library's overview page that lists it |
| `Status:` | a signature, structure or functor | `required`, `optional` or `extension`; a signature without one is required, a structure without one has the status of its signature |
| `Implements:` | a structure, a functor | the signature it implements, with its `where type`s |
| `Reading:` `Erratum:` `Deviation:` `Implementation:` `Limitation:` | anything | a note: its id in backquotes, then prose. `Reading (the suite differs):` is the one modifier |
| `Pinned by:` | directly after a note | labels (or globs of labels) of the checks of `tests/basis` that pin the note |

A structure that no signature of the library describes -- `WideTextIO` matches
none, since the transcription of `TEXT_IO` writes `string` and `char` -- names
its own area, because there is no signature to take it from. Where a signature
does describe the structure, the area is that signature's and the structure's
comment must not name one.

A structure says what it implements in the comment above it, because most
structures of the library are not sealed with their signature:

```sml
(* Int: fixed precision integers ...

   Implements: INTEGER where type int = int *)
structure Int = struct ... end
```

The claim puts `Int` on the page of `INTEGER`, sends `Int.toString` there, and
is written to `docs/lib/basis/claims.tsv`. `bin/rune-doc-check docs-claims`
(part of `make check-docs`) wants every claim to be backed by a line
`structure C : SPEC_INTEGER = Int` of a `tests/basis/*_sig.sml`, and every such
line to be claimed. `runedoc` also elaborates the library and checks every
claim with the compiler: a structure that does not match what it claims fails
`make docs` with the compiler's message. An ascription in the source is a
claim by itself. A
substructure is claimed above its binding (`structure Path = RunePath` in
`os.sml`). In the body of a structure or a functor, a note in the comment
above a declaration is shown under that member on the signature's page, as
what holds "in `Int`"; the notes of a functor hold for its applications.

The notes record how the library reads its specification: a **reading** of
text that is silent, ambiguous or contradictory; an **erratum** of the
specification; a **deviation** of Rune from it; a choice the specification
leaves to the **implementation**, with its value; a **limitation**. A note's
id is `scope/slug` (`Char.fromString/unescaped-double-quote`,
`LIST/list-spec`); when one check pins the note, its label is the id, and
otherwise `Pinned by:` lists the labels, which must exist in the suite. An id
names one note. The notes are collected in
`docs/lib/basis/readings.md` and exported as `notes.tsv`, which
`bin/rune-doc-check docs-notes` (part of `make check-docs`) holds against
`tests/basis/deviations.txt`: a check that fails on Rune because Rune reads
the specification differently needs a `Reading (the suite differs):` that the
check pins (and the other way round), and what a host reads differently in a
signature that is documented in full needs a `Reading:` of that member.
`coverage.md` lists the deviations and limitations that no check pins.

## The overview of a library

`README.md`, beside the library's sources, is the overview of the library.
GitHub renders it when the library's directory is browsed, and `runedoc`
reads the same file.

```markdown
# Debug Adapter Protocol

<!-- Area: Protocols -->

The Debug Adapter Protocol's messages. Requests, responses and events are
values, read from JSON and written to it, framed as the protocol frames them.
```

* The heading is the library's name. [docs/lib/README.md](lib/README.md)
  lists the library under that name, and the library's own page is headed
  the same way.
* `<!-- Area: Testing -->` names the section of that overview the library
  belongs in. The comment is hidden when the file is rendered, so the page
  is the heading and the prose. A paragraph `Area: Testing` names the area
  the same way, and that paragraph is then part of the rendered page.
* The first paragraph is the short description, one paragraph. The overview
  of the libraries shows it, and the library's page begins with it.
* Whatever follows is the long description, optional. The library's page
  shows it after the short one.

The prose is text in this language, so a name in backquotes becomes a link
on the generated page. `make docs` writes both pages from the file. A library
without the file, or without a heading, an area and a first paragraph, fails
that run.

## What a library documents

A library's header says what its documentation is: `runedoc` documents what
the header exports, and nothing the library does not export, whatever its
name ([build.md](build.md), *A library's header*). An exported signature
has a page, and so does an exported structure, with each structure inside it
under its path; an exported structure bound by name to another exported
one, `structure Shapes = RuneShapes`, shares that one's page. One bound to
a structure the header does not export, `structure Shapes = ShapesImpl`, is
documented as that structure under the exported name: its comment, else the
other's, and the other's members, substructures and their claims
(`tests/doc/alias-private.lib`). A library
whose boundary is a `library (...)` block in its `library.build` documents
what the block exports. The compiler holds a header to the claim rule, so a
public structure's signature is exported and has its page.

A library with no boundary, the Basis Library among them, keeps the older
convention: its own plumbing is named for it and is not documented, a
structure or functor `RuneFoo` and a signature `RUNE_FOO`; everything else
of its top level is. A program that names such a structure or functor of the
Basis Library is refused ([language.md](language.md), row `basis.own`). `tests/doc/header.lib` and `tests/doc/noheader.lib`
are the same sources with a header and without one.

## Libraries beside the Basis Library

A library other than the Basis Library (`runedoc --library random`) is
elaborated on top of it, and its comments may name what it has: a
reference that the library does not resolve, and a `Raises:` exception, are
looked up in the Basis Library. `--basis-docs DIR` says where the Basis
Library's pages are, from the `--out` directory, and such a name then links
there; `make docs` writes `docs/lib/random` with `--basis-docs
../basis`.

## Examples that run

Every piece of code in an `Example:` paragraph is a claim: a closed
expression of type `bool` that is true, most often an equation `e = v`. It is
checked twice. When the documentation is made it is elaborated against the
library, so that an example that is no Standard ML, is not a `bool`, names
what is not there or compares what has no equality is an error at its
comment. And `runedoc --examples DIR` writes the examples of each signature
as a program, which `make test-basis` compiles and runs (into
`build/basis-examples`, as the runner's tests `basis-examples/*`;
`tests/runner/basis.sml`): an example that is false, or raises an
exception, fails it.

The members of the signature are in scope as they are inside a structure that
implements it: the example is read under `open S`, where `S` is the structure
with the shortest name among those the specification requires (`Int` for
`INTEGER`, `String` for `STRING`), and for a member of a substructure under
`open S.Sub` as well. Name any other structure in full: `Word8.toIntX 0wxFF =
~1`. The fixity is that of the top level, so `Real.== (x, y)` and not `x ==
y`. What holds for every argument is a `Law:`; an example has no free
variables. Code that is not a claim -- an expression whose value the prose
gives, the name of a character or of a file -- belongs in the prose, not in an
`Example:`: write the claim instead (`Word8.toInt 0wxFF = 255`). A value of a
type without equality is compared through its text: `Real.fmt (StringCvt.FIX
(SOME 1)) (Math.sqrt 4.0) = "2.0"`.

An example says what this library does, so `Int.precision = SOME 64` is a
fine example; the programs are not tried on other implementations.

## Counterexamples

A `Counterexample:` is the opposite of an example: a closed claim in
backquotes that does *not* hold, where an obvious reading of a member, or a
law without its condition, breaks. It is judged as a law is (D6): an equation
`l = r` whose two sides have different outcomes (different values, or one
raises, or they raise different exceptions), or any other claim that is false
or raises. So ``Counterexample: `valOf Int.maxInt + 1 = valOf Int.minInt` ``
shows that `+` does not wrap: its left side raises `Overflow`. runedoc
elaborates every counterexample as it does every example, and the programs of
`--examples` try each and fail if it holds. The sides of an equation must have
one type that admits equality, which the program compares their values at;
compare reals and other types without equality by a claim, with `Real.==`. A
false claim is easy to write by accident, so pair a counterexample with the
claim it breaks, and say in the prose why it breaks.

## Laws

A `Law:` says what holds for every value of its variables
(docs/plans/quickcheck.md, D6 and D7). runedoc elaborates every law, as it
does every example, and gives each variable a type and an arbitrary of
lib/test/property/basis to draw it from. So a law is Standard ML, in the paragraph's
pieces of code, read by a small grammar:

- The first piece of code is a law, and so is one after "and" that follows a
  law: ``Law: `concat [s, t] = s ^ t`, and `concat [] = ""` ``.
- A piece after "for" or "when" is a condition, a `bool`, and so is one after
  "and" that follows a condition: ``for `0 <= i andalso i < length l` ``. An
  integer variable that a condition bounds this way, `lo <= x`, `x < hi` and
  the like joined by `andalso`, is drawn within the bounds, after the
  variables they name, and not drawn and thrown away. Where the bounds name
  each other in a cycle, as `0 <= i andalso i < n andalso n <= maxLen` does,
  the variable first in the law keeps those that name no variable of the
  cycle, and one that is such a variable gives way to that variable's own
  bounds: `n` is drawn from 1 to `maxLen`, then `i` below it. A condition `x = y` between two variables of one type draws `y` as
  `x`. A condition that raises an exception does not hold, so ``when
  `(ignore (slice (v, i, SOME n)); true)` `` says "when the slice exists".
- ``for `x` from `G` `` draws `x` from the arbitrary `G`, and so does ``and
  `y` from `H` `` after it; ``when `f` has no effects`` (or ``when `f` and
  `g` have no effects``) draws the functions from the pure ones. Other functions may raise and have effects, and a law
  compares what its two sides do with them.
- Any other piece is prose: a name or a result the sentence speaks of.

A law may be named, `Law (Associative):`, and is then labelled by its name
(`GENERAL.o/law-associative`) and not by its number; the name is letters,
digits, hyphens and blanks, and each law of a named paragraph with several is
numbered after it.

The conditions of a paragraph hold for each of its laws, so a law with a
condition of its own gets a paragraph of its own. The names a law leaves
unbound, under `open S` as an example is read, are its variables, and the
page lists them with their types; a variable that should be a member but is
misspelt shows there. A law that is an equation, `l = r`, compares what its
sides do: equal values, or the same exception. Each side is run with its
own copy of the variables, so a side that changes an array does not change
the other's, and a type without equality is compared by its arbitrary's
equality (the identity of reals, the characters of a substring). A law that
is not an equation is a `bool`. `runedoc --laws DIR` writes every law of a
library as a program for each signature, held at every structure that
implements it, and `make test-laws` runs those of lib/basis. The fixity is the top level's, so write
`Real.== (x, y)`, and name another structure's operators in full where
`open S` rebinds them (`Int.< (ord c, ord d)` under `open Char`).

A law that does not hold in the implementation, or that is not tested there,
is a line of `tests/basis/law-skips.txt`, `label-glob | FAILS or UNTESTED |
why`, and not a law left out: `runedoc --law-skips` marks it on its page,
beneath the law, with the structures and the reason, and `make test-laws`
counts its failure as known and its pass as a line to remove. A law that can
be restated so that it holds is restated instead, with the case that broke it
as a `Counterexample:`.

## Figures

A `Figure:` or `Figure (slug):` paragraph embeds a code-generated SVG figure
rendered from a `lib/draw` (`Draw.scene`) expression.

**Block and inline forms.** In the standard block form, the `Figure:` paragraph
prose is the figure's caption and GFM alt text (non-empty), and it consumes the
**single immediately following** four-space indented code block (internal blank
lines are preserved) as its SML expression:

```sml
(* `contour2d (cfg, f)` draws Marching Squares contours.

   Figure (filled): Filled contours of `sin x * cos y`.

       let
         val _ = FontBook.default ()
       in
         toDraw (FontBook.default ())
           (single (plot2d [contour2d ({...}, fn (x, y) => Math.sin x * Math.cos y)]))
       end *)
```

When no code block immediately follows the `Figure:` paragraph, the inline form
is accepted for one-liners: the paragraph must contain **exactly one** inline
`` `expr` `` span (the SML expression) and non-empty surrounding prose (the alt
text). Empty captions, missing expressions, or multiple inline code spans
without a following code block are errors in `runedoc --lint`.

**Slugs and asset naming.** An optional slug `Figure (slug):` must be
non-empty and match `[a-z0-9-]+` (lowercase ASCII letters, digits, and hyphens,
preventing case-insensitive filename collisions). When an item carries two or
more `Figure:` blocks, **every** `Figure:` on that item must carry a distinct
explicit slug. Each figure is written to `fig/<id>.svg` (for example
`SIG-overview[-slug]`, `SIG-prose-k[-slug]`, `SIG-<anchor>[-slug]`, or
`str-<Struct>[-slug]`) and recorded in `artifacts.tsv`.

**Permitted and forbidden sites.** `Figure:` is allowed on `signature` overview
comments, signature section prose comments, `val`/`type`/`eqtype`/`datatype`/
`exception`/`structure` entries in signatures, and `structure` comments. It is
forbidden on datatype constructors, record fields, `include` and `sharing`
specifications, `functor` comments, declarations inside `struct ... end`, and
in `README.md` (which GitHub renders directly).

**Typechecking, determinism, and purity.** Under the same scope rules as
`Example:` (`open S` for a signature's implementing structure, or `open S` on a
`structure S`, with top-level fixity), the expression must elaborate to
`Draw.scene`. For libraries that do not list `draw` in their `library.build`,
`runedoc` lazily loads `lib/draw` solely when checking figures. To keep rendered
SVGs deterministic across machines and CI, figures must call
`FontBook.default ()` explicitly (no implicit `book` variable is bound) and
`Random.fromSeed` is permitted for synthetic datasets; static lint rejects
`FontBook.withSystemFonts`, `FontBook.addDirectory`, `Random.fromEntropy`,
`Time.now`, `Date.fromTimeLocal`, `OS.Process.getEnv` (and process, I/O,
filesystem, or network APIs such as `OS.FileSys`, `Posix`, `TextIO`, `BinIO`,
`Socket`, `Subprocess`, `CommandLine`).

**Opaque background and SVG/GFM output.** Every `Draw.scene` figure must set
`#background = SOME color` (covering the canvas with an opaque fill) so figures
remain legible on both light and dark pages. Rendered SVGs target SVG 1.1
(`Svg.Svg1_1`), are sanitized and validated (`<= 131072` bytes, positive
finite dimensions `<= 4096.0` pt, no scripts/event handlers/`<foreignObject>`/
external URIs; `data:image/png;base64,` is allowed on `<image>`), and render on
generated pages as GFM `![alt](../fig/<id>.svg)` followed by a collapsed
`<details><summary>Code</summary>` fenced `sml` block.

## Annotations

What is said about a member from outside the library's sources comes in a
file, `runedoc --annotations FILE`:

```
# a comment
@title Other implementations
@intro what the test suite finds other implementations to do differently.
Bool.scan/case-* | MLton | scan is case-sensitive
```

A line is `glob | whom it is about | text`; the text is plain and may hold a
bar. The glob is that of a check's label, `Structure.member/case`, with `*`,
`?` and `[...]` as the shell has them, and the text is shown, folded, under
every member that has such a check: `*Vector.update/[Sm]*` under `update` of
`VECTOR` and of `MONO_VECTOR`. A constructor counts for its datatype, and a
label `Structure:SIG/case` for the signature as a whole. A check whose label
is computed (`"Int.scan/" ^ name`) counts by the beginning that is written
out. One of which only the member is known counts when no other check has
the label, and then only with reason: the glob writes the structure and the
member out, or the words of its case begin a part of a string constant of
the test's file (`"whitespace-tab"` for `*.scan/DEC-whitespace-*`) and the
text, where it speaks of `X.member` by name, speaks of that structure. A glob that finds no check of a documented member is an error,
so an annotation does not outlive the check it is about; the exception is a
member with a check whose label is computed in full, which may be any label. `@title` names the block
and `@intro` describes it on the page "How to read these pages".

For the Basis Library the file is `tests/basis/annotations.txt`, which
`bin/rune-generate annotations` makes from the host lines of
`tests/basis/deviations.txt`. It is committed and `make check-docs` checks
that it is up to date, so `runedoc` never reads `deviations.txt`.

## Documented in full

Every signature of a library is documented in full: `runedoc` makes an error
of what it only counts elsewhere (`docs/lib/basis/coverage.md`): an
entry without a comment (one that is documented together with the entry
before it counts as documented), a function without a usage head, a first
paragraph of more than 160 characters (it is the summary of the index pages:
say the rest in a second paragraph), a qualified name in backquotes that
leads nowhere, a `Raises:` whose exception is not documented anywhere (the
exceptions of the top level are `General`'s), and a structure that shows a
program more than its signatures name (bind it to its signature in a seal
file). A signature is documented in the commit that adds it.

## Trying it

```
bin/runedoc --lint FILE...      # what is wrong with the comments of the files
bin/runedoc --page FILE...      # the pages of the signatures of the files, on the standard output
bin/runedoc --dump-ir FILE...   # what the generator makes of them, before any rendering
bin/runedoc --library basis --examples DIR   # the examples, as programs
bin/runedoc --library plot --artifacts-program build/doc-artifacts/plot/render.sml  # batched figure program
bin/runedoc --library ./mylib --out docs/mylib --render  # render figures and build pages in one step
bin/runedoc --library plot --out docs/lib/plot --artifacts-dir DIR  # build pages from pre-rendered SVGs
make build/basis-examples/.done && bin/rune-test run 'basis-examples/*'  # write them, compile and run them
make docs                       # write docs/lib, including rendered figures and overview; commit the result
```

`bin/runedoc` runs on Rune's VM (`bin/runedoc.rbc`).
