# The runespec language (`.rs` files)

runespec is the language the Definition of Standard ML is written in
once, under `spec/`, so that one text can be run, checked, typeset and
exported. A `.rs` file is the book's chapters as sections: the grammar,
the semantic objects, the operations, the judgement forms, the rules as
the book prints them, and beside them what the book leaves open (the
`execution` table and the `reading`s). The tool is `runespec` (`src/spec`,
built by every host and by Rune itself: `bin/runespec`, [building.md](building.md)):
it loads the files, runs a program through the rules as the oracle of
`tests/run-spec.sh` (`--oracle`), prints the census and the warnings of a
specification (`--check-spec`), prints derivation trees (`--derive`,
`--derive-full`), typesets the specification as a document in the shape
of the Definition (`--latex`, into `spec/generated/doc`; *The document*,
below), writes the prover exports (`--hol`, `--rocq`, `--lean`,
`--isabelle`, into `spec/generated/`: *The provers*, below) and the replay
of a program's derivation as a HOL4 proof (`--replay hol`), and composes
the files it is given as layers (`--layers`: what each layer adds and
replaces, the Deviations table of M10), and parses the programs it runs
with the reference parser it generates from the loaded files (`parsing`,
below; `--parse-report`, `--parse-compare`; M6). This
page is the language as the loader accepts it after M9. Where
`spec/sml97/README.md` and the loader `src/spec/rsparse.sml` disagree, the
loader wins, and the page says so. `make check-spec` holds the files to the
loader and the engine to the Core programs of `tests/lang`
([building.md](building.md); AGENTS.md says what a change must keep).

Neighbouring pages: `spec/sml97/README.md` is what the writers found
putting the book into the language; `spec/notes/engine.md` is the engine
as M3 left it and its error vocabulary (with `spec/notes/README.md` for the
paths that moved); `tests/spec/README.md` is the oracle contract;
[testing.md](testing.md), *The specification oracle*, is how the harness
judges a run.

## The shape of a file

A file begins with `spec NAME`; a layer over the files before it writes
`spec NAME extends OTHER` (`spec/rune/rune.rs`: `spec Rune extends
SML97`; `spec/ext/orpat.rs`: `spec OrPat extends SML97`). The sections of
every file on the command line accumulate, in order, and the header says
how a file's sections compose with those before it: *Layers*, below.

**Sections.** A line that begins in column 0 opens a section; its first
word is the keyword and the indented lines after it are its body
(`rsparse.sml:90`). The keywords are `spec`, `syntax`, `grammar`,
`objects`, `metavars`, `define`, `semantics`, `judgement`, `convention`,
`rule`, `derived`, `fixity`, `parsing`, `execution`, `reading`,
`restriction` and `basis`. A keyword the loader does not know opens a section it ignores,
with the warning `unknown section keyword` (which is how a comment closed
early by a `*)` in its text was found in `core.rs`). Sections may come in
any order and as many times as
needed: the loader runs four passes over all the files, the classes
(`syntax`, `objects`, `metavars`, the grammar's left-hand sides) first,
then the grammar and the defines, then the judgements, conventions,
execution tables and readings, and the rules last, so a rule may precede
the execution table that classifies its premises.

## Layers

A specification is a sequence of layers given on the command line
(`rsparse.sml`, `loadFiles`; D12 of the roadmap):

    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/rune/rune.rs --image tests/out/spec/basis.img PROG.sml --oracle
    bin/runespec spec/sml97/core.rs spec/ext/orpat.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/rune/rune.rs --layers

The files whose header is `spec NAME` form the base layer, named by the
header up to its first dot (`SML97.Core`, `SML97.Modules` and
`SML97.Programs` are the base `SML97`); a file `spec NAME extends OTHER`
opens the layer `NAME` over `OTHER`, which must be loaded before it (else
the load fails). A file without a header belongs to the layer of the file
before it. The composer runs as the files load, before the mode analysis,
and lets a layer:

* **add** grammar productions, `objects` and `metavars` lines, defines,
  judgements, rules with new numbers or labels, derived forms,
  restrictions, conventions, basis entries and execution entries (a
  premise kind, a `tail rule`); every addition is logged;
* **replace a reading** of a name an earlier layer declared, by declaring
  the name again (the normal case: `reading 126.rebind "..."` in
  `rune.rs` replaces `core.rs`'s), or a reading of another name with
  `reading NAME replaces OLD "..."` (`reading 8.batch replaces
  8.interactive`); the replaced reading is logged;
* **replace a rule** only when its header says so: `rule N replaces
  "name"` removes every instance of the earlier rule `N` (and its `tail`
  declaration) and is logged; a rule whose label an earlier layer
  declared, without `replaces`, is an error, as is `replaces` of a label
  no earlier layer declared, and a reading declared twice in one layer;
* never delete anything.

`--check-spec` prints, after the files and spec names, a `layers:` block
with each layer's files and counts, then the table of what every layer
over the base added and replaced, which is the Deviations table of M10:

    | Layer | Replaces | Reading or rule | With |
    |---|---|---|---|
    | Rune | reading | 8.interactive "a program is interactive: ..." (engine continue) (SML97) | 8.batch "a batch program stops ..." (engine stop) |
    | Rune | reading | 126.rebind "a val rec whose pattern is a constructor does not rebind it" (engine constructor) (SML97) | 126.rebind "... rebinds it as a variable" (engine variable) |
    | OrPat | adds | rule O1 "or-pattern" | spec/ext/orpat.rs |

A row's second column is `reading` or `rule` for a replacement (the
replaced item, with its layer, and the item that replaces it) and `adds`
for an addition (the item, and the file that adds it; a `|` in an item is
written `\|`). `--layers` prints the block and the table alone. The sml97
files load with no layer as before; `make check-spec` checks them alone,
with the Rune layer, and with each extension of `spec/ext` over them.

The layers today: `spec/sml97/` is the book; `spec/rune/rune.rs` replaces
the readings Rune takes otherwise and adds two (M10): `8.batch` for
`8.interactive` (the whole program elaborated before any of it runs),
`8.declarations` for `8.chain` (every declaration a topdec of its own,
where Figure 8 chains those between two semicolons into one),
`126.rebind` (a `val rec` rebinds a constructor), `int.width` restated,
`E.topdec` for `E.default` (overloading resolved at the end of the
top-level declaration, where the sml97 layer takes HaMLet's innermost
value declaration), `E.negation` at `num`, `4.11.program` for
`4.11.records` (flexible records closed by the program, a generalised one
resolved by its uses), `4.4.scoped` for `4.4.closed` (a datbind may
mention a scoped type variable), `4.11.exn-names` for `4.11.exn-syntactic`
(an exception alias is redundant after the original), and the added
`E.classes` (the Basis Library may extend an overloading class) and
`2.9.exn-tyvars` (an exbind's type variables must be scoped); it adds the
`basis` entries of what Rune's compiler has built in beside the book's B0
(the type constructors `array` and `vector`, the primitive types of `_prim
"int64"` and the others, the values `!` and `<>`, Int64.int and
Word64.word in the classes Int and Word). `--deviations --out DIR` writes
the table of these readings, `docs/generated/spec/deviations.md`, and the
Appendix B checklist beside it (*Checking a specification*, below).
`spec/ext/orpat.rs` adds the or-patterns of branch xc2, and the three
headroom files of `spec/ext` add their rules (`spec/ext/README.md`). The
oracle harness loads the sml97 files and the Rune layer, and the image of
the Basis Library over them (`tests/spec/oracle-runespec.sh`), so what it
compares against Rune is the book under Rune's readings with Rune's
library; the defects corpus (`tests/spec/defects/run.sh`) runs its
programs both without and with the Rune layer.

**Comments** are `(* ... *)`, nested, and are removed before anything
else is read, newlines kept (`rsparse.sml:13`). The one collision with
the book is the identifier `*`: `APPLY( *, ...)` keeps a space after the
parenthesis.

**ASCII spellings.** The rules are written in ASCII: `|-` for the
turnstile, `=>` for the arrow of a sentence, `->` for the function type,
`|->` for the maplet, `(+)` for the book's circled plus, `|>` for the
cut-down arrow of 7.2, `>` for instantiation (`sigma > tau`) and
enrichment, `>=` for signature instantiation, `=/=>` for the crossed
arrow of rule 187, `\` for set difference, and the words `notin`,
`subset`, `union`, `inter`, `Lambda`, `forall`. The headers of the spec
files and D4 say the loader also accepts the Unicode glyphs; it does
not: its lexer (`rsparse.sml:36`) knows the symbols above and single
characters, and has no token outside ASCII. Write ASCII.

**Options.** `<...>` is the book's first option and `<<...>>` its
second, in the grammar and in rules; every option of one rule is present
or absent together, per instance. `<'>` after a metavariable is the
primed form of the present instance (`B' <'>` in rules 184-186, `s' <'>`
in rule 130).

**Names.** Every metavariable is declared, and primes and digits
decorate it: `tau'`, `VE1`, `E''` are of `tau`'s, `VE`'s and `E`'s class
(`rules.sml:50`). `^(k)` marks a vector (`tau^(k)`, `alpha^(k)`),
`^(1)` a superscript (`B_STAT^(1)`), `X/Y/FAIL` a union (`v'/p/FAIL`:
each part a metavariable), `Clos_{C,valbind}` a subscripted operation.
An undeclared name ending in `n` whose prefix is declared is the n-th of
a sequence (`longstridn`, `En`, `tyn`; `rsparse.sml:144`). The status
constants are `#v`, `#c` and `#e`, since a bare `v` is the metavariable
for values.

The rest of this page takes the section kinds one by one, in the order
`spec/sml97/core.rs` uses them, with the line grammar the loader reads,
an example from the sml97 files, and what the engine does with it.

## `syntax`

The identifier classes, the reserved words and the special constants
(Sections 2.1-2.5):

    syntax
      reserved abstype and andalso as case datatype do else end ...
               let local nonfix of op open orelse raise rec then ...
      reserved ( ) [ ] { } , : ; ... _ | = => -> #
      class scon    : SCon
      class vid     : VId
      class longvid   : LongVId   = strid.* vid

The loader reads two things (`rsparse.sml:172`): every `name : Class`
pair, which declares the metavariable `name` of that class, and
`reserved` followed by words, which continues over the indented lines
that follow it as long as they contain no `:` or `::`. The rest of a
line (`= strid.* vid`, `subset TyVar`, the `scon ::= integer | ...`
line) is text for the reader. The reserved words are what tells a
terminal of the grammar from an undeclared symbol; `modules.rs` adds
ten more (`:>` among them: without it `>` would close an option in
`<:> sigexp>`). The identifier classes of the book are fixed in the
loader (`VId`, `LongVId`, `Lab`, `TyCon`, `TyVar`, `StrId`, `FunId`,
`LongTyCon`, `LongStrId`, `SCon`, `SigId`; `rsparse.sml:177`), and the
reference parser knows how their tokens look (`specparse.sml`). Every
class a `class` line declares is a *lexical class* (`isLexClass`): its
metavariable is a terminal of a production, as `vid` or `scon` is, and
the token level of the file the grammar describes decides what matches
it (the self-specification's `word`, `nl` and the others, *The language
specified in itself*). `d : Digit` is declared in `metavars`, not here,
so that `<d>` in the fixity directives raises no warning; the loader
still reads it as a terminal, which no rule reaches.

## `grammar`

The productions of Figures 3, 4 and 6-8, with the book's options and the
names of its right column:

    grammar
      atexp   ::= scon                                "special constant"
                | <op> longvid                        "value identifier"
                | { <exprow> }                        "record"
                | let dec in exp end                  "local declaration"
                | ( exp )
      dec     ::= ...
                | open longstrid1 ... longstridn      "open declaration (n >= 1)"
                |                                     "empty declaration"
      tyseq   ::= ty | | ( ty1 , ... , tyn )

A production is `class ::= alternatives` with further alternatives on
lines beginning `|`; a quoted string at the end of an alternative is its
name, and an empty alternative is the empty production
(`rsparse.sml:243`). A `|` inside an option or inside parentheses is a
terminal of the production (`match ::= mrule < | match>`; the or-pattern
`atpat ::= ( pat | orpat )` of `spec/ext/orpat.rs`). In an alternative a declared metavariable of a
phrase class or an identifier class is a nonterminal, and so is `X1` or
`Xn` for the class `X`; a reserved word, a symbol or a number is a
terminal; an alphabetic word that is neither is read as a terminal with
the warning `grammar: undeclared symbol`. `<op>` is dropped from every
production, since the rules are written without `op` (2.6); other
options stay and may nest. The Xseq convention of 2.8 is written out
(`tyseq`, `tyvarseq`), and the vector of a sequence appears in a rule as
`ty1 ... tyk` (rule 46) or `longstrid1 ... longstridn` (rule 22). The
classes are collected in a pass before the productions, so a class may
be used before its line. The engine names each production `class/text`
(`atexp/let dec in exp end`), which `--check-spec` prints in brackets
beside every rule instance, and matches the phrase of a rule's
conclusion against the productions of its judgement's class.

## `objects`

The semantic objects of Figures 9-14, one class per line:

    objects
      TyName t          with arity : nat, equality : bool
      IdStatus is   ::= #c | #e | #v
      Type tau      ::= alpha                         "type variable"
                      | tau -> tau'                   "function type"
                      | tau^(k) t                     "constructed type"
      RowType rho     = Lab -fin-> Type
      ValEnv VE       = VId -fin-> TypeScheme * IdStatus
      Env E           = SE, TE, VE
      TyNameSet T     = Fin TyName
      FAIL

A line is `Class metavariable` and then the definition: a sum with
`::=` and `|`, a finite map with `-fin->`, a product with `*` or a
tuple with commas, a set with `Fin`, attributes with `with`, and a
quoted name per alternative. The loader reads only the first two words,
declaring the metavariable of the class when the class is capitalised
(`rsparse.sml:192`); `FAIL` alone declares the constant. The
definitions are text for the reader and the backends: the engine's
terms are the constructors its parser builds (`rsparse.sml:363`), and
the class of a metavariable is what decides, in a rule, whether `v = (vid,
v')` is a pattern on a constructed value or `E + VE` a modification.
The dynamic objects that reuse the book's letters are given their own
classes (`DEnv E`, `DValEnv VE`, Figure 13), and `metavars` says which
the rules mean.

## `metavars`

    metavars
      C : Context   E : Env   SE : StrEnv   TE : TyEnv   VE : ValEnv
      tau : Type   sigma : TypeScheme   t : TyName   k : nat   d : Digit
      f : FinMap   g : FinMap   A : Object

Every `name : Class` pair on a line declares a metavariable, and this
table is consulted before the declarations of `objects`, `syntax` and
`grammar` (`rsparse.sml:200`, `:144`): where the book declares a letter
twice (E, VE, TE, SE in Figures 10 and 13), `metavars` fixes the class
the rules use. The declaration matters because the loader resolves a
rule by classes: a judgement premise is found by the classes of its
inputs and outputs, an identifier in a rule that is not a declared
metavariable is a literal (the loader warns), and the premise table is
matched by class. `k` and `i` are declared `nat` by the loader when a
file does not. A decorated name is looked up by its base name, so
`tau'` and `VE1` need no line; `X1 ... Xn` in a phrase or a term is the
vector `X^(k)`, and a vector's elements are of the base name's class.

## `define`

The book's operations (4.2-4.9, 5.1-5.6, 6.2-6.7), with the book's
definition under `where` or `builtin` where the book defines it in
prose:

    define Dom f, Ran f                               builtin
    define f + g : FinMap
      where Dom (f + g) = Dom f union Dom g
        and (f + g)(a) = g(a)    if a in Dom g
            (f + g)(a) = f(a)    otherwise
    define Match, Bind : ExName                       builtin
    define Clos_A tau, Clos tau, Clos_A VE, Clos_{C,valbind} VE : TypeScheme, ValEnv
      where Clos_A tau = forall alpha^(k). tau       where alpha^(k) = tyvars tau \ tyvars A
        ...

The head is the signature: the forms, a colon, the result classes, and
`builtin` on the head line where it applies. The loader reads the head
only (`rsparse.sml:207`): a head whose first word is a metavariable
(`C(longvid)`, `T of B`, `sigma > tau`, `VE in Env`, `E1 > E2`) declares
nothing, since the term parser knows those shapes; `define Name, Name :
Class` with no parenthesis declares constants (`Match`, `Bind`, `exn`,
`susp`); any other first word is an operation's name, used prefix (`Dom
f`, `tynames tau`, `Clos VE`) or with parentheses (`APPLY(b, v)`,
`Abs(TE, E)`). The `where` body is the total functional sublanguage of
the roadmap, written as the book writes the definition (`iff`, `if`,
`otherwise`, `for some`).

**What the interpreter runs** (`src/spec/defines.sml`, since M4's third
part). A body is read into clauses `LHS = RHS [if COND | otherwise]`
with the term parser of the rules, the `where X = e` lines under a clause
as its local bindings; an operation the engine calls tries the clauses
of its name in the text's order, and the first whose forms match the
arguments and whose condition holds gives the result. The sublanguage:
the match of an argument against a form, with the metavariables'
classes as the conditions on class (`E + VE` applies to an Env and a
ValEnv, `B + E` to a Basis; two finite maps are told apart by their
entries, a ValEnv's `(sigma, is)` from a TyEnv's `(theta, VE)`); tuples
standing for the compound objects of the class the head declares
(`(SE, TE, VE)` for an Env, `(T, F, G, E)` for a Basis, `(F, G, E)` for
the dynamic one, `(G, I)` for an IntBasis), and a modification's result
taking its left operand's class (4.3, 5.1); the projections, map and
set operations and `in` injections of the term parser; the
comprehensions `{x |-> e ; phi}` over the domain of the map `phi`
applies `x` to; the pointwise definitions `Dom (F X) = ... and (F X)(x)
= ... if ...` (`Rec`); `FcnClosure x {#v}` as a product of a class and
a set. On the sml97 files 93 clauses are read, 50 run and 43 are kept
as text, which `--check-spec` lists under `define bodies` (`runs:` and
`text:`): what runs is the modifications of 4.3, 5.1, 7.2 and Chapter 8
(`+` 13 clauses, `(+)` 9, with the "and so for" cases of 5.1 written
out), the lookups `C(tycon)`, `C(vid)`, `C(longvid)`, `s(a)`,
`B(longstrid)`, `B(longtycon)`, `B(funid)`, `B(sigid)` and `IB(sigid)`
(the paths with an ellipsis stay the base), the projections `C of B`,
`B_STAT of B` and `B_DYN of B`, `Rec VE`, `Inter` (3), the cut-down
`|>` (4), `tynames` on Sig, FunSig and Basis, `arity` and the
application of a `Lambda` (with the substitution `tau{tau^(k)/alpha^(k)}`
as the builtin the text marks). What stays text: the comprehension's
and `f + g`'s own definitions (the primitives), the prose clauses
(`admits equality`, well-formedness, `respects`, `maximises`,
enrichment, instantiation, `Supp`, `Yield`, `nonexpansive`'s grammar),
the ellipses (`E(strid1.....stridk.vid)`), the eta-conversion, and
`Clos`, whose `forall` would name its bound variables differently from
the engine's generalisation under readings E.default and 4.11.flexible.
`--trace-defines` prints on standard error each clause that did not
apply and why. A clause that runs loses its builtin: the engine's table
has 31 entries (`--check-spec`'s `engine:` line): 15 the text marks
builtin (`type`, `val`, `Dom`, `Ran`, `tyvars`, `tynames`, `arity`,
`tau{tau^(k)/alpha^(k)}`, `Abs`, `APPLY`, `Match`, `Bind`, `exn`,
`phi(A)`, `of`), 9 the notation of 4.2 and the bases of text-defined
operations (`{x |-> e}`, `{x, y}`, `inter`, `union`, `\`, `not`, `+` on
maps and componentwise on the tuples of 4.3 and 5.1, the application
of a finite map with the paths of 4.3 and reading 54.names, a type
name as the type function of 4.4), 7 engine schemas and readings
(`sigma > tau`'s instantiation, the skeletons of rules 17, 26 and 71,
`Clos` and `Clos_{C,valbind}`, `TE maximises equality`, well-formedness,
`t admits equality`). The roadmap's budget is for the `builtin`s: 15
for the Core and 10 more for Modules, reported at every milestone
(`plans/specification.md`, risk 10); the files declare 14 (13 Core, 1
Modules), the engine implements 31, of which 15 are the text's.

## `judgement` and `semantics`

    semantics static
    judgement C |- exp => tau            "Expressions"
    judgement C |- datbind => VE, TE     "Datatype Bindings"
    judgement C, tau |- conbind => VE    "Constructor Bindings"

    semantics dynamic
    judgement E |- exp => v/p            under state, packets   "Expressions"
    judgement E, v |- match => v'/p/FAIL under state, packets   "Matches"
    judgement |- typbind => TE                                  "Type Bindings"
    judgement E |- exbind => VE          under state            "Exception Bindings"

    semantics programs
    judgement s, B |- program => B', s'   "Programs"

A judgement is the inputs left of `|-` (none, or metavariables separated
by commas), one phrase class, `=>`, the outputs separated by commas (or
by `!`, the second output of `spec/ext/effects.rs`), then `under state`,
`under state, packets` or nothing, and the book's section title in
quotes (`rsparse.sml:667`). `semantics static`, `semantics dynamic` and
`semantics programs` are sections without a body that set the semantics
of the judgements and rules after them; the book reuses `B`, `E` and
`VE` across the two semantics, and the loader keys a judgement by
semantics and phrase class. A second form for one class (`B |- sigexp
=> E` and `B |- sigexp => Sigma`, rules 62-65) is keyed by the class of
its output. `under state` says the state convention applies: the rules
are written without `s` and the engine threads it; `packets` says the
exception convention applies. A judgement that writes its state itself
(`s, B |- program => B', s'`) declares it as a plain input and output
and is under no convention. In a rule, `|-STAT` and `|-DYN` select the
static or dynamic judgement of a phrase whatever semantics the rule is
under (rules 187-189).

## `rule`

    rule 2 "value identifier"
      C(longvid) = (sigma, is)      sigma > tau
      ----------------------------------------------
      C |- longvid => tau
      comment "The scheme found for longvid is instantiated; ..."

    rule 29 "constructor binding"
      <C |- ty => tau'>      <<C, tau |- conbind => VE>>
      --------------------------------------------------------------------------
      C, tau |- vid <of ty> << | conbind>> =>
            {vid |-> (tau, #c)} <+ {vid |-> (tau' -> tau, #c)}> <<+ VE>>

    rule 46 "type construction"
      tyseq = ty1 ... tyk      C |- tyi => taui  (1 <= i <= k)
      C(longtycon) = (theta, VE)
      --------------------------------------------------------------
      C |- tyseq longtycon => tau^(k) theta

The header is `rule LABEL "name"`, with `: class` at its end where the
text alone is another rule's (`rule 3 "record" : atexp` against rule
45), and `replaces` after the label in a layer that replaces the rule of
that label (`rule 187 replaces "failing elaboration"`; *Layers*). The
label is the book's number, or a label of an extension (`54a`,
`L1`, `O3`), which the loader numbers 0: such a rule is outside the census
ranges of numbers, but the census, the derivations (`[rule L4]`), `tail
rule` and `except rule` name it by its label. The body is
the premises, a line of dashes, the conclusion (which may continue on
indented lines, as rule 29's does), and `comment "..."`, our own short
note and never the book's comment paragraphs (`rsparse.sml:997`).

**Premises.** Premises on one line are separated by two or more spaces,
and a premise never breaks across lines. A premise containing `|-` is a
judgement premise; any other is a side condition. `(1 <= i <= k)` after
a premise makes it an indexed family over the vectors (`tyi`, `taui`
are `ty^(k)`, `tau^(k)`; rule 46), as does `, i = 1..n` at the end of a
side condition (rule 78). A `...` standing alone between two
side conditions makes them one iterated family (`C(longstrid1) = E1 ...
C(longstridn) = En`, rules 22 and 121); a `...` inside a term is an
ellipsis (`E1 + ... + En`, `{t1 |-> t, ..., tn |-> t}`). A premise
ending in `=/=>` is a judgement premise with no outputs, flagged negated
(rule 187). A rule written with the state (`s, E |- exp => ref, s'`,
rule 99) has one more input, a state term first, and one more output
last; the state term is the metavariable of the class `convention
state` names, or a modification of it (`s' + {a |-> v}`).

**Options.** The instances of a rule are the combinations of its options
present and absent, numbered from 0 (`rsparse.sml:839`): two for a rule
with `<...>`, four with `<<...>>` as well; `--check-spec` reports rule
29 as `29.0` to `29.3`. The instance with every option present names the
judgement of all instances: with the options absent, rules 29 and 82
both read `C, tau |- vid => {vid |-> (tau, #c)}` and `vid` alone is a
conbind, a condesc, an exbind and an exdesc.

**Terms.** A term is a metavariable; `X(arg)` with `X` a metavariable, a
lookup (`C(longvid)`, `s(a)`) or, for `phi : Realisation`, an
application; a declared operation applied (`tynames tau`, `APPLY(b,
v)`); `X of Y`; a constant (`#c`, `FAIL`, `Match`, `exn`, `=`, `::`,
`:=`); the literal identifiers `ref`, `nil`, `true`, `false`, `it`;
`{}`, `{x |-> e, ...}`, `{a, b}`, `[e]` (a packet), `(a, b)`, `()`,
`(strid : I, strexp, B)`; `Lambda alpha^(k). tau` and `forall alpha^(k).
tau`; `tau -> tau'`, `tau^(k) t`, `(T) E` and `(T)(E, (T') E')`; sums
with `+`, `(+)`, `\`, `union`, `inter`, `|>` and `x Val`; the postfix
`E' {T' := T''}`, `T' [funid, T]` and `tau susp` of the headroom files;
and `X1 ... Xk` for the vector `X^(k)`. `in Class` injects the whole sum
before it into `Env`, `Type`, `Val`, `Basis` or `Int`, filling the
component of the metavariable's class (`VE in Env`, `(tynames E, E) in
Basis <+ B'>`; `rsparse.sml:322`). An identifier that is none of these
is read as a literal, with the warning `undeclared identifier read as a
literal` unless it is a reserved word, one of the literal identifiers
above, or starts with a prime (`rsparse.sml:112`).

**Side conditions** (`rsparse.sml:533`) are `forall PAT in SET, COND`;
`L = R`, `L <> R`, `L notin R`, `L subset R`, `L > R`, `L >= R`, `Sigma
>= E' < E`, `Phi >= (E, (T') E'), E > E''`; `TE maximises equality`;
`t in {t1, ..., tn}`; `X admits equality`, with `, if Y does` or `, if
some Yi does`; `X does not admit equality`; `X well-formed`; and `COND or
COND`. The words `in`, `of`, `union`, `inter`, `x`, `or`, `notin`,
`subset`, `maximises`, `equality`, `forall`, `if`, `otherwise`, `iff`,
`admits`, `does` and `well` end a term and cannot name anything.

**Phrases.** The conclusion's phrase must match a production of the
judgement's class, and is what the engine unifies with the goal. In a
premise a bare metavariable of a phrase class names the judgement of
that class (`C |- exp => tau`); `vid` is accepted for `longvid`; in the
dynamic semantics an absent `: ty` matches a wildcard in its slot, so
rule 176 writes `|- vid <and valdesc>` for the reduced syntax of 7.1.
A rule whose judgement the loader cannot find, or finds twice, is
dropped with the warning `rule dropped: ...`; the load goes on.

**What the engine does.** A rule is data: its instances, each premise
tagged with a kind (judgement, recursive, negated, family, generator,
fresh, function, check, lookup), the `after` flag, the conclusion. The
engine searches the rules whose conclusion unifies with the goal in rule
order, left to right over the premises, backtracking over a trail; the
dynamic semantics takes the first derivation and does not return to its
choice points (`spec/notes/engine.md`, *The engine's additions*).
The rules of a judgement are indexed by the constructor of their
conclusion's phrase, so a call tries only the rules whose phrase can
match the goal's, in rule order, and the members of a shared premise
are filtered by the head of the delivered value before any unification
(the seven application rules 97-103 are told apart by the operator's
value). A rule's metavariables are numbered once from its text and an
application is an array of slots, the sorts of a metavariable
interned to a checker built at load, the judgement calls and the
conclusion compiled on first use with the book's operations resolved
to their implementations, and the finite maps are balanced trees
(`spec/notes/M4-engine.md` has the measurements).
The kinds come from the `execution` section, below.

## `convention`

    convention state s : State
    convention packets p : Pack  except rule 104

The state convention and the exception convention of 6.7, declared once
and expanded by the engine, never by the author. The loader takes the
class after the colon of `state` as the class of an explicit state in a
rule, and the `rule L` labels after `packets` as the rules the packet
convention exempts (`rsparse.sml:1090`). Under `state`, the engine
threads the state through the premises of a rule written without it,
left to right; under `packets`, a premise whose result is a packet
aborts the rule and the packet is the rule's result, except in rule 104,
where a packet from `exp` goes to rules 105 and 106. `spec/ext/effects.rs`
declares `convention effect eps : Effect union over premises`; the loader
records it as text, and no engine expands it. A convention of any other
kind is the warning `convention of an unknown kind`.

    convention packets p : Pack  except rule 104 ; also over the pattern judgements atpat, patrow and pat, whose result is VE/p/FAIL under this layer

A layer may extend the exception convention to judgements declared
without it: after a `;`, the phrase classes named on the line (`atpat`,
`patrow`, `pat`; the other words are prose) name judgements of the
current semantics, which the loader marks as under the convention and
whose result gains the packet (`VE/FAIL` becomes `VE/p/FAIL`); the
addition is logged per judgement, and a class with no such judgement is
a warning. `spec/ext/lazy.rs` declares it because its rule L5 evaluates
a suspension's body while matching, so a packet from the body is the
result of the match and, by the convention's extra rules, of rules
109-113, 124-125 and 139-149, none of which is edited; the exempt rule
is restated unchanged.

## `derived`

    derived exp    case exp of match                  ==> ( fn match ) ( exp )
    derived exp    if exp1 then exp2 else exp3        ==> case exp1 of true => exp2 | false => exp3
    derived patrow vid <: ty> <as pat> <, patrow>     ==> vid = vid <: ty> <as pat> <, patrow>  "label as variable"
    derived program  exp ; <program>                  ==> val it = exp ; <program>

Each line is `derived CLASS FORM ==> EQUIVALENT`, with a quoted note
where the book has a side condition (`"n >= 2"`, `"vid new"`); the
`fvalbind` form of Figure 17 runs over several indented lines. The
loader keeps the class and the text (`rsparse.sml`, `parseDerived`); the
33 forms are counted, and the reference parser (`src/spec/specgrammar.sml`)
reads each `FORM` as a production of `CLASS` beside the grammar's, the
class being the full grammar's (the sequence, the local declaration with
a sequence and the list are `atexp`, as Figure 20 has them, where
Figure 15 heads every row "Expressions"). A parse of a derived
production is rewritten to its equivalent form by `src/spec/specparse.sml`
with the term builders of `fromast.sml`, so that a program parsed either
way gives the same phrase terms; the `fvalbind` form is Appendix B's
Figure 21 with its note (the three clause heads) as productions, and a
layer's form the parser has no rewriting for is reported when a program
uses it. The lower bound of an iterated phrase is the note's `n >= K` (1
when the note has none).

    derived datbind  lazy tyvarseq tycon = conbind <and datbind>   ==> tyvarseq tycon' = conbind' <and datbind>   "tycon' new; ..."
    derived dec context  ...                           (* val rec lazy, over valbind ::= rec valbind and the lazy valbind *)
    derived atexp context  <op> longvid               ==> ( fn vid' => $ ( longvid' vid' ) )   "longvid a constructor ... of a lazy datatype"

A form whose rewriting the parser applies in context, over productions
the grammar already has, is marked `context` after its class
(`spec/ext/lazy.rs`, M11): it is counted, typeset and reported as
rewritten in context, and adds no production. The lazy layer's `val rec
lazy` is such a form (a `val` whose `rec` chain has members of the
layer's `valbind ::= lazy pat = exp <and valbind>`), and so are its four
constructor forms, which the parser applies where a constructor of a
`datatype lazy` is used: it keeps those constructors in scope as it
rewrites, with the scopes of Sections 2.6 and 3.3 (a `let`, a `local`
and a `struct` end one, a structure binding carries the body's under
its name, `open` brings a structure's in, a functor's are those its
body declares, carried by its applications), filled at the rewrite
rather than by the elaboration of the datatype, since the uses inside a
functor body or a `let` are converted before the declaration is
elaborated. The layer's `fun lazy` is a multi-line `fvalbind` form like
Figure 17's, from which the parser reads the member production
`fvalbind ::= lazy fclauses <and fvalbind>` beside Figure 21's. The
names the rewritings make (`tycon!`, `vid!` for a lazy datatype's strict
twin and its constructors, `f!` for the forced clauses of `fun lazy`)
are ones no program can write.

## `fixity`

    fixity
      infixr 5 ::
      infix  4 =
      infix  3 :=

The initial infix status of Appendix C, one directive per line. The
reference parser starts from these lines and from the `infix D` /
`infixr D` annotations of the `basis` lines (Figure 27's overloaded
identifiers), parses the prelude, whose first lines are the Basis
Library's other directives (`infix 6 ^`, `infixr 5 @`, `infix 4 <>`,
`infix 3 o`, `infix 0 before`), and parses the program in the environment
the prelude leaves, as Section 2.6 scopes directives over "the ensuing
text". Rune's parser (`--parser rune`) has its own table.

## `parsing`

    parsing
      precedence exp   exp atexp (L) > exp vid exp (L) >> exp : ty (L) > exp andalso exp (R) > exp orelse exp (R)
                       > exp handle match > raise exp > if exp then exp else exp > while exp do exp > case exp of match > fn match
      precedence ty    tyseq longtycon (L) > ty * ... * tyn > ty -> ty (R)
      longest match
      sequence dec (R)
      prefer ty/( ty )  over tyseq/( ty , ... , tyn )
      level strdec/dec  excludes dec/dec <;> dec, dec/, dec/local dec in dec end
      sharing spec/spec sharing type longtycon = ... = longtyconn

What the reference parser needs beyond the productions: the notes of
Appendix B (`app2.tex:40-84`) and the readings that give every program
one tree, each a declaration naming the productions it filters
(`spec/notes/M6-parser.md` has the numbers: without them the book's
grammar gives infinitely many trees for every program). A production is
named `class/text` as the engine names it (`dec/dec <;> dec`, `dec/` for
the empty declaration, a derived form by its form with base names,
`exp/exp andalso exp`), or by its text alone under the class a
`precedence` line gives; a line that begins with none of the six kind
words continues the line before it. The lines (`rsparse.sml`,
`parseParsing`; `specgrammar.sml` compiles them):

* **`precedence CLASS form > form > ...`** is the book's "alternative
  forms for each phrase class are in order of decreasing precedence",
  with `(L)` or `(R)` the association the book marks: the first operand
  of a form has a level above the form's (not below with `L`) and does
  not end in a form that extends as far right as possible; the last
  operand of a binary form has a level not below the form's (not above
  with `R`), or is a prefix form (`raise`, `if`, `fn`: these extend as far
  right as possible, so `a andalso if b then c else d` parses). `>>`
  separates Appendix B's subclasses (`AppExp` and `InfExp` from `Exp`): a
  form left of it takes no form right of it as an operand, which is how
  `2 + while ... do ...` is disallowed. The infixed application is one
  form of the list; its chain is resolved after parsing by Section 2.6
  (the fixity pass over the flat sequence, with the error of equal
  precedence and mixed association).
* **`longest CLASS`** is "each iterated construct extends as far right as
  possible": in a production `X sep CLASS` of the class, `X` does not end
  in a construct of the class (`fn x => x | y => y` is one match).
* **`sequence CLASS (L|R), ...`** gives the canonical tree of an
  associative sequence `X1 <;> X2`: the member on the fixed side is not a
  sequence, no member of a juxtaposed sequence is empty, and a `;` beside
  the empty declaration belongs to it (`dec (R)`: a list nested to the
  right, as Rune's parser builds it; `spec (L)`, so that a sharing
  specification's spec is everything before it; `topdec (R)`, the list
  `strdec <topdec>`).
* **`level PRODUCTION excludes PRODUCTION, ...`** is a reading of where
  a declaration belongs: the first part of the named production is none
  of the excluded ones (HaMLet's and Rune's: a core declaration at
  structure level is one `strdec` of its own, a `strdec` at top level one
  `topdec` of its own, which also keeps restriction 3.4.topdec).
* **`sharing PRODUCTION`** is Rossberg's rule for Figure 7: the named
  production is a member at its class's sequence level, not the rest of
  a sequence, and its own spec is not empty.
* **`prefer PRODUCTION over PRODUCTION`**: where the two accept one text
  with one meaning, the first is kept (`( ty )` is a parenthesised type,
  not the Xseq convention's sequence of one; `include sigid` is `include
  sigexp`).

A name no production has is a loader warning (`make check-spec` fails on
it). `--check-spec` prints the parser's grammar (`parser: N productions
over M nonterminals (33 derived forms read); parsing declarations K`),
and `--parse-report PROG.sml` prints, for a program, the number of trees
under the grammar and after each kind of declaration in turn (`inf`
while the empty declaration cycles, then the powers of three of the
top-level readings, then one), which applied, and which of the eighteen
known ambiguities the tree exhibits with the declaration that resolves
it; a program with more than one tree after every declaration is
rejected with the first token at which two of its trees differ.

The token level is Rune's lexer (`src/frontend/lexer.sml`): Section 2.2's
constants and comments and the lexical errors of `tests/spec/kinds.txt`
are its, and the `syntax` sections decide the reserved words (a word a
layer reserves, `lazy`, is a terminal though Rune's lexer gives it as an
identifier; `*` in a tuple type is an identifier token the grammar names).
The identifier classes of 2.4 are decided by the position in the
production, as the section says; an identifier is infixed in `exp1 vid
exp2` and `pat1 vid pat2` and after `op` elsewhere, nonfix in the
positions the book writes `<op>`, of any status where the constructor
bindings are read as HaMLet reads them; `=` is a `vid` in expressions
only. The parser's positions are the start of a phrase's first token,
placed as `fromast.sml` places Rune's; the restrictions of 2.9 and 3.5
and the scoping of 4.6 run over the parse (`specparse.sml`) with
`fromast.sml`'s wording. One form of the tool's, not the spec's:
`_prim "NAME" : ty`, the prelude's primitive form, is read as a typed
expression.

## `restriction`

    restriction 2.9.rows "No expression row, pattern row or type-expression row may bind the same lab twice."
    restriction 4.11.match warning "In a match the patterns must be irredundant ..."

`restriction NAME [warning] "text"`, the text continuing over indented
lines if need be (`rsparse.sml:1103`). Each is a named check of Section
2.9, 3.5 or 4.11 that the engine implements beside the rules: those
marked `warning` are reported without rejecting the program (the three
warnings of 4.11). The checks live in `src/spec/fromast.sml` and
`specexhaust.sml` and are known by these names; the vocabulary of their
messages is in `spec/notes/engine.md`.

## `basis`

    basis static
      tyname list   : 1 equality
      T0  = {bool, int, real, string, char, word, list, ref, exn}
      TE0 list   |-> (list, {nil |-> (forall 'a. 'a list, #c), :: |-> (forall 'a. 'a * 'a list -> 'a list, #c)})
      VE0 ::     |-> (forall 'a. 'a * 'a list -> 'a list, #c)      infixr 5
    basis dynamic
      VE0 =      |-> (=, #v)
      s0 = ({}, {Match, Bind})
      APPLY(=, {1 |-> v1, 2 |-> v2}) = true     if v1 and v2 are identical values
    basis overloading
      class Int     >= {int}
      class Num     = Word union Real union Int
      default Int int   Real real   Word word   String string   Char char
      VE0 +      |-> num * num -> num                infix 6
      APPLY(+, {1 |-> v1, 2 |-> v2}) = v1 + v2

`basis static`, `basis dynamic` and `basis overloading` hold Appendices
C, D and E. The line kinds are `tyname NAME : ARITY [equality]`, `NAME =
term` (`T0`, `F0`, `s0`, `BasVal`), `ENV name |-> term [infix D |
infixr D]`, `APPLY(b, arg) = text`, `class NAME >= {...}` or `class NAME
= A union B`, and `default CLASS type ...`; any other line is the
warning `basis: unread line` (`rsparse.sml:1192`). The values are in the
type notation of Appendix C, read by a type parser of its own
(`rsparse.sml:1125`): `'a`, `''a`, `ty1 * ty2`, `ty -> ty`, `ty tycon`,
`(ty1, ty2) tycon`, `{lab : ty}`, `forall 'a. ty`, `Lambda (). {}`;
the right-hand side of an `APPLY` case is prose. The engine's initial
basis is built from the entries when the files have loaded
(`src/spec/basis.sml`, `build`): the type names (the engine's own for
int, bool, string, char, word, real, exn, list and ref, fresh ones for the
others), the type structures of `TE0` and the schemes and statuses of
`VE0`, the dynamic values (a constructor is its identifier, an exception
constructor an exception name registered under its vid, which the
primitives find, a variable the basic value of its name), the state `s0`
with its exception names, and the overloading classes with their
defaults first (a composite class defaults to its int member, E.2); an
overloaded identifier's line gives its scheme over the class variables
and, in the dynamic basis, the basic value of its name, whose `APPLY`
case the section lists (an `APPLY` line without an implementation is a
warning). An entry the engine cannot build is a loader warning, and the
census says how many were built. The 93 entries of the book are joined
in `core.rs` by 36 of the Basis Library's top-level environment that
`spec/sml97/prelude.sml` assumes before it declares anything (option,
order, General's exceptions), marked as not the book's, and in
`spec/rune/rune.rs` by what Rune's compiler has built in (`array`,
`vector`, the primitive types, `!`, `<>`, the 64-bit types in the
classes); a layer adds entries (`spec/ext/lazy.rs`: the type name `susp`
of arity 1 without equality and its empty type structure in both bases,
with `define susp : TyName builtin` resolving, in a rule's `tau susp`,
to that type name). Over an image written without the layer (`--image`,
*The Basis Library*: the harness's image is of the sml97 files and the
Rune layer), the entries the image's bases lack join them after the
image is read, a type name made afresh after the image has restored the
name counter (`basis.sml`, `supplement`). The APPLY implementations of
the book's `=` and the overloaded identifiers are code in `basis.sml`;
those of the primitives of `spec/prims.txt` are `src/spec/primimpl.sml`,
one per name, dispatched by the generated table `src/spec/prims_apply.sml`
(`runespec --gen-apply spec/prims.txt`, written by `make spec` and checked
by `make check-spec`), which gives every primitive its arity and class:
`pure` (a function of its arguments over the host's Basis, with the exact
decimal arithmetic of `RealText` for every conversion between a real and
its text), `state` (the memory of rule 101's state: reading 101.state; an
array is an address holding a vector value) or `os` (routed to the host
where that is deterministic and harmless: the standard streams, the
command line, exit, the rounding mode, a clock standing at the epoch, the
POSIX constants and the `Runtime` counters the library reads when it
loads; otherwise `Builtins.Unsupported`, which ends the run with an
`oracle gap` error line).

## `execution`

What the engine needs that the rules do not say; nothing here changes
what is typeset.

    execution
      mode C |- exp => tau            : in in out
      premise  sigma > tau              generator
      premise  C (+) TE |- datbind => VE, TE   recursive TE by tynames
      premise  a notin Dom(mem of s'')  fresh a
      premise  VE' = Clos_{C,valbind} VE       function, after
      premise  tynames tau subset T of C       check, after
      premise  C(longvid) = (sigma, is)        lookup
      premise  is <> #v                        check
      equality Type by unification
      tail rule 93      (* let dec in exp end: the body *)

**`mode` lines** record, per judgement, which positions are inputs and
which outputs. They are counted and printed; nothing reads them: the
sides of the turnstile fix the modes (inputs left of `|-`, outputs right
of `=>`), and the mode analysis works from those.

**`premise PATTERN KIND`** gives the kind of a side condition that
matches the pattern: `generator` (instantiate the bound variables with
fresh unification variables and let later premises solve them: `sigma >
tau`, `t in {t1, ..., tn}`), `fresh X` (satisfied by the next name of
`X`'s class: `a`, `en`, `t`), `function` (computed from its determined
side), `check` (evaluated on determined terms), `lookup` (fails the rule
when undefined), each with `, after` where it runs once the judgement
premises of the rule are solved (rule 15's closure, the `tynames ...
subset T of C` conditions). For a judgement pattern the kind is
`recursive X [by POLICY]`: the output `X` occurs among the inputs (rules
17, 26, 71), the engine runs the premise with a skeleton of `X` as input
and agrees the output with it afterwards. The table is matched by the
most specific pattern, and a pattern metavariable matches only a
metavariable of its own class, so `t notin T of C` (rule 80's fresh
name) and `t notin T of B` (rule 64's check) are told apart
(`rsparse.sml:936`). A line that is none of `mode`, `premise`,
`equality` and `tail` is the warning `execution: unknown line`, a
judgement pattern with a kind other than `recursive` is `unknown
judgement-premise annotation`, and a side-condition pattern with no kind
word after it is `premise without a kind word` (it is still read, as
unlisted). The pattern of a
recursive premise is read as static when it mentions `C` and dynamic
otherwise.

**What the mode analysis infers** (`rsparse.sml:1230`): starting from
the conclusion's inputs, phrase and input state as determined, it walks
the premises in order, the `after` ones last. A judgement premise needs
its inputs determined (else the warning `input metavariable(s) ... not
yet determined`) and determines its outputs; an equation with one side
determined is a function from that side (`function` or
`function(rev)`); a condition with everything determined is a check; a
condition with something undetermined is delayed with a warning
(`check ... on undetermined ...; delayed`); a `fresh` determines its
name; a `generator` needs its scheme. An output of the conclusion that
nothing determines is reported as an undetermined output and becomes a
fresh variable (rules 11, 32, 34, 38; reading 2.instantiate). So the
table need only say what the dataflow cannot: which conditions are
generators, which names are fresh, which premises are recursive, and
what runs `after`; `function`, `check` and `lookup` are listed for the
reader.

**`equality CLASS by METHOD`** declares how equations between objects
of a class are solved (`Type by unification`, `RowType by
row-unification`, `Effect by row-unification`). The loader keeps the
line's text and nothing reads it; the unifier is the engine's.

**`tail rule L[, L ...]`** declares, by label, the dynamic rules the
engine runs under the tail-call schema of D7 (33 in the sml97 files: 21 in
`core.rs`, 12 in `modules.rs`; `L4, L5` in `spec/ext/lazy.rs`). The shape
it requires (`rsparse.sml:899`): a dynamic
rule whose last premise is a judgement premise, not recursive and not
negated, whose outputs are exactly the conclusion's, written without
an operation (`v'`, `VE/FAIL`, not `VE <+ VE'>`), and whose state
passes through (both implicit, or both explicit with the same output
state); the called judgement is under the state convention if the
caller is, or under none. A declared rule that does not fit is not run
as a tail call, and `--check-spec` says so.

## `reading`

    reading 2.instantiate "instantiation is deferred"
      sigma > tau holds for the tau that the remaining premises of the enclosing
      derivation determine; the engine instantiates the bound variables of sigma
      with fresh unification variables and lets later premises solve them.  ...

    reading 99.fresh, 130.fresh "addresses and exception names are counters"
      as 17.fresh, over the state.

    reading 8.batch replaces 8.interactive "a batch program stops at the first failing top-level declaration"
      engine stop
      Chapter 8 regards every program as interactive ...

`reading NAME "title"` and a prose body: an implementation-defined
choice, named after the rule or section it decides (`2.instantiate`,
`4.11.records`, `E.default`, `54.names`, `8.interactive`), stated in prose
and in the form the engine takes. In a layer, `reading NAME replaces OLD
"title"` replaces the reading `OLD` of an earlier layer, and `reading NAME`
alone replaces an earlier reading of the same name (*Layers*). The body
may begin with up to four lines the loader reads before the prose, in any
order: `engine WORD`, the form the engine takes; `section TEXT`, the
book's section or rule (`4.11, item 1`, `rule 126 (rule 26)`; without it
the name's prefix stands, `E` as Appendix E); `programs NAME, ...`, the
programs that show the reading (`tests/lang` and `tests/errors` names, or
`defects/NAME` for a corpus program); and `book TEXT`, for a reading a
layer adds rather than replaces, the book's own position. The three
feed `--deviations` (*Checking a specification*). The engine word is for
the readings the engine switches on (`rsparse.sml`, `engineWord` and
`engineWordOf`): the reading of Chapter 8 in force is `engine continue`
(8.interactive, the book's: a failing topdec is reported and the next
executed) or `engine stop` (8.batch, Rune's: the whole program is
elaborated first, through the driver's memo of the static derivations,
and a failure rejects it with nothing printed, `spec/rune/rune.rs`);
`8.chain` is `engine chain` (Figure 8's chain of declarations without a
semicolon is one topdec, which the driver nests) and `8.declarations`
`engine single` (Rune's: each member a topdec of its own);
`126.rebind` is `engine constructor` (rule 126 as written: a `val rec`
pattern that names a constructor matches it) or `engine variable` (Rune's:
the valbind is evaluated in `E + {vid |-> ((), v)}` for the identifiers
its patterns bind, as rule 26's `C + VE` gives them status v); `int.width`
is `engine 63`; `E.default` is `engine declaration` (HaMLet's bound: the
overloaded identifiers and constants of a value declaration are defaulted
when it has elaborated) and `E.topdec` `engine topdec` (Rune's: at the end
of the top-level declaration alone); `4.11.records` is `engine topdec` (a
row still open at the end of the top-level declaration is an error) and
`4.11.program` `engine program` (an open row is generalised with its group
and closed by any use, or by a later declaration, and checked at the end
of the program); `4.4.closed` is `engine tyvarseq` (a typbind's or
datbind's type variables are its parameters) and `4.4.scoped` `engine
scoped` (or a variable scoped by an enclosing value declaration);
`2.9.exn-tyvars` is `engine bound` (an exbind's type variables must be
scoped); `4.11.exn-syntactic` is `engine syntactic` (exception constructor
patterns compared by their long identifiers in the redundancy check) and
`4.11.exn-names` `engine names` (by the exception they denote, through
the aliases the program declares). A reading without the line is prose,
and what it decides is code in the engine (2.instantiate, E.scon, the fresh
names and the rest); `101.state` is `engine state` (a basic value of the
library that reads or writes the memory does so on the state of rule 101:
the engine hands the state convention's state to `APPLY` and takes the
state it leaves) and `E.classes` is `engine extend` (the library's
`_overload kind Strid [bits | via f]` adds the type `Strid.kind` to the
class of its kind, with the form of its constants and the structure's
own values as the meaning of the overloaded identifiers at it; without
the reading a `_overload` is not supported). The loader keeps the name,
title, engine word, section, programs, book text, prose and layer; the
document backend prints each as a note beside its rule, and the Rune
layer's as the Deviations appendix.

## Checking a specification

    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs --check-spec

loads the files and prints the census (`specmain.sml`, `checkSpecReport`): the files and
spec names; the layers and their table (*Layers*; `--layers` prints that
alone); the rules per file and the five ranges of numbers with what
is missing or duplicated; every rule instance with its judgement, its
production, its premises by kind and its outputs; the judgements with
their rule counts; the grammar's classes and productions; the defines
with the builtins listed; the premise kinds over all instances; the
execution counts; the conventions and exempt rules; the tail rules,
with `WARNING: declared tail but not of the shape` and `of the shape but
not declared` where the two sets differ; the define bodies the
interpreter runs and those kept as text (*`define`*, above); the readings, restrictions,
derived forms, fixity lines, parsing lines and basis entries parsed and built, and the parser's grammar; then the warnings:
the loader's (an undeclared identifier read as a literal, a dropped
rule, an unread basis line, an unknown execution line), the mode
warnings and the undetermined outputs; and the engine's own count of
builtins, APPLY cases and primitives. On the three files today: 189
texts, 259 instances, every number of 1-189 once; 64 judgements; 35
phrase classes and 99 productions; 51 defines, 14 builtin; 445
premises; 33 tail rules declared, 33 of the shape; 19 readings, 17
restrictions (2 warnings), 33 derived forms, 129 basis entries parsed
and built; 0 loader warnings, 8 mode warnings (rules 28 and 81: `t` is
free at the conbind premise and `arity t = k` is delayed, as the
recursion of rules 17 and 71 fixes it) and 8 undetermined outputs (11,
32, 34, 38 and the same `t`); 31 builtins, 15 of them the text's; 13
parsing lines, and the parser's grammar of 259 productions over 56
nonterminals. With `spec/rune/rune.rs` the
layers block reports three readings replaced; with `spec/ext/orpat.rs`
over `core.rs`, 14 additions. `make check-spec` runs this on the sml97
files, on the Rune layer over them and on each extension over them, and
fails on any loader warning (the sml97 census on `bin/runespec`, the
self-hosted build, the five others on `$(RUNESPEC)`, the MLton build by
default); `scripts/check-spec-cross.sh` (in `make
check-cross`) holds every build of `runespec` to the same census.

    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/rune/rune.rs --deviations --exhibits tests/spec/appendix-b-exhibits.txt --out docs/generated/spec

writes the two generated tables of M10 (`specmain.sml`,
`deviationsReport`; `make spec` writes them, `make check-spec` writes them
again and compares): `deviations.md`, one row per reading a layer over the
base replaces or adds, with the reading's name, the book's section, the
reading replaced (the book's or the sml97 layer's, with its engine word),
the layer's, and the programs that show it, from the readings' `section`,
`programs` and `book` lines (*`reading`*); and `appendix-b.md`, the
eighteen cases of Appendix B (`specparse.sml`, `cases`;
`spec/notes/M6-parser.md`) with the `parsing` line of the loaded files
that settles each and the programs whose tree exhibits it, from the
exhibits file `tests/spec/parse-compare.sh` writes (`NAME CASE ...` per
program; `--parse-compare` prints a second line `exhibits A1 ...` per
program, and `check-spec` refuses a stale file). `scripts/check-docs.sh`
holds the Deviations table of `docs/language.md` to the names of
`deviations.md`.

## Running a program

    bin/runespec SPECS... [--image FILE | --basis DIR | --prelude FILE] PROG.sml --oracle [ARGS...]
    sh tests/spec/oracle-runespec.sh PROG.sml [ARGS...]      # the harness's wrapper: the sml97 files, spec/rune/rune.rs and the image tests/out/spec/basis.img; RUNESPEC=bin/runespec-mlton is the faster build, which make check-spec uses

runs `PROG.sml` under the contract of `tests/spec/README.md`, from the
basis the options name (*The Basis Library*, below: `--image FILE` loads
the image of `lib/basis`, `--basis DIR` runs the library's files first,
`--prelude FILE` one file of SML; with none of them, `spec/sml97/prelude.sml`
beside the first spec file when it exists), as rules 187-189 of Chapter 8 say under
the reading in force (`reading`, above: 8.batch with the Rune layer,
8.interactive without it, under which a failing topdec is reported and
the rest of the program runs; the exit status is then still 2 for a
reported error and 1 for a reported uncaught exception, the contract's): the
program's output on standard output, the warnings of 4.11 as
`FILE:LINE:COL: warning: MESSAGE`, exit 2 with a first `FILE:LINE:COL:
error: MESSAGE` line for a rejected program, exit 1 with `runespec:
uncaught exception NAME [PAYLOAD]` for a packet at top level; the
wording of the rejections and the kinds they map to are the table in
`spec/notes/engine.md`. The words after `--oracle` are the
program's. The options go before it: `--derive static|dyn|both` prints
the derivation of the program as a tree, one node per rule application,
`[rule N[.i]] INPUTS |- PHRASE => OUTPUTS` indented two spaces per level
(`deriv.sml`), the inputs, phrase and outputs cut at 40, 60 and 80
characters and the static outputs resolved: the Programs rules 187-189
as a spine, each topdec's node at the left margin with the static
derivation of rule 87-89 and (under `dyn`) the dynamic one of rule
184-186 as its kids, and `[=/=>] B |- topdec =/=> (no derivation)` where
rule 187's negated premise held; a program that stopped under 8.batch
prints the derivations of the topdecs that ran. A rule concluded by the
exception convention keeps the node of the premise that raised as its
last kid. The static derivation is always built, the dynamic one only
under `--derive dyn`, and only to the depth of `--derive-cap N` (default
1000), below which the rules run as tail calls and the tree says so.
`--derive-full` prints the same tree with
what the replay needs and the plain dump drops: nothing cut, every term
resolved after the run (a free type variable as `'?N`), a type name with
its stamp and attributes (`int#1/0=`), positions dropped, and under each
node the bindings of the rule's metavariables (`where C = ...; tau = ...`),
the witnesses of its side conditions. `--count` prints one
line on standard error, `count: static-nodes= static-depth= dyn-nodes=
dyn-depth= static-attempts= dyn-attempts= unifications= trail-max=
tail-calls= frames= stripped= rules= builtins= apply= ms-load= ms-prelude=
ms-static= ms-dynamic= ms-total=` (`specmain.sml`), the counts exact and
the times not. `--trace`, `--static-only`, `--no-prelude` and
`--allow-prim` (a program may use `_prim "NAME" : ty`, as the prelude
does) are the engine notes'. `--parser spec|rune` chooses the front end:
the reference parser generated from the spec (`parsing`, above; the
default, and what the harness gets) or Rune's parser with `fromast.sml`'s
conversion, kept for the comparison; `--parse-report` prints the parse
report of `PROG.sml` and `--parse-compare` parses it both ways and prints
one line, `identical`, `both reject`, `positions: ...` (the phrase terms
agree once positions are ignored), `differ: ...` or `rune rejects, spec
parses: ...` (and the converse), with the first difference
(`tests/spec/parse-compare.sh` runs it over every program and holds the
differences to `tests/spec/parse-differences.txt`). `make check-spec` runs the Core programs of
`tests/lang` this way (`tests/spec/core-programs.txt`, with the expected
failures of `tests/spec/core-expected-failures.txt`), and the integers it
computes are 63 bits wide on every host (reading `int.width`).

## The document

    bin/runespec SPECS... --latex --out DIR [--book-sources DIR] [--book-prose] [--errata] [--names FILE]
    make spec-pdf        # spec/generated/doc/spec.tex (committed) and spec.pdf (not), with latexmk where installed

writes `DIR/spec.tex`, the loaded specification typeset as a document in
the shape of *The Definition of Standard ML (Revised)* over the book's
own macro file (`src/spec/latex.sml`, the document; `src/spec/texnames.sml`,
the name map and the typesetters; `spec/doc/`, the data; D9 and M8 of the
roadmap). The book's LaTeX sources are CC BY-NC-SA 3.0 and stay outside
the repository (`spec/doc/README.md`): `mac.tex` is `\input` by path from
`\BookSources`, which `--book-sources DIR` (or `RUNESPEC_BOOK_SOURCES`)
sets, else from `TEXINPUTS`; `make spec-pdf` and `make check-spec` pass the
path to `latexmk` themselves, so the committed `spec.tex` holds no path.
The structure is the book's (`spec/doc/structure.txt`): a title page and
notice of our own; Chapters 2 and 3 from the `syntax` and `grammar`
sections (the reserved words, Figure 1, the phrase classes with the
judgement titles as their descriptions, the grammar figures in the book's
`halign` shape with the options and the production names in the right
column, the restrictions of 2.9 and 3.5); Chapters 4 to 7 from `objects`
(the object figures, the compound objects' tuples as products of their
components' classes, a `::=` object as its alternatives), from `define`
(each head with its result sort and its `where` clauses as a display),
from `judgement` (one `\rulesec` per judgement, titled as the spec names
it, the untitled second `sigexp` form as the book has it) and from `rule`
(one `\semrule` per rule, numbered as the spec numbers it by the equation
counter, the premises one array row per text line with `\qquad` between
the premises of a line, the array shapes the book uses where they differ
from the spec's lines (`structure.txt` section 6: rules 19, 54, 102, 103,
144, 146, 188, 189; the broken conclusions of 27-30, 81-83, 86, 182), the
book's `\label`s so that its comments' `\ref`s resolve); Chapter 8 from
the Programs file; Appendix A from `derived` (the tables of Figures 15-19,
the multi-line forms as the spec breaks them), Appendix B the bare
grammar with the derived forms as further alternatives and the book's
`appexp`/`infexp`, Appendices C and D from `basis static` and `basis
dynamic` (T0, the figures of TE0 and VE0 with the NONFIX/INFIX columns,
VE0, BasVal, BasExc, s0, the APPLY cases; the entries beyond the book's B0
in tables of their own), Appendix E from `basis overloading`. The name
map `spec/doc/names.txt` is read at run time (the file is the source; a
symbol with no line is an error naming it, except in the prose contexts,
the define bodies and the APPLY cases, where an unmapped word is set as
text); `spec/doc/preamble.tex` and `own.tex` are inlined.

**Commentary and readings.** A rule's `comment` is printed after the rule
as a note marked Rune's (`\runenote`); a reading named after a rule
(`15.close`, `99.fresh, 130.fresh`) is hung off the rule's number as a
margin note with its name and title (`\semrulenoted`) and printed in full
after the rule (`\readingpara`); a reading named after a section
(`4.11.records`, `E.default`, `8.batch`, `int.width`) is printed in that
section. Nothing of a reading or a comment enters a rule. The `execution`
sections are never typeset.

**The book's prose.** `--book-prose` pulls the book's comment paragraphs
of every rule section from the sources by file and line (the lines of
`structure.txt` section 3; the 1997 branch of the `\replacement` switches
chosen as `spec/doc/book-live.pl` chooses it, reimplemented in
`texnames.sml`) and sets each under `\ifbookprose ... \fi` (the book's comments use `\verb`, which no macro argument can hold); it needs the sources
(`--book-sources` or the variable) and refuses an `--out` under
`spec/generated`, since a document with the prose is a derived work under
the book's licence and is never committed; `make check-spec` regenerates
the committed `spec.tex` without the switch and compares. `--errata`
marks Rossberg's errata at the sites the roadmap names as `\erratum{old}{new}`
(the corrected text printed, the book's under `\erratafalse`): the `IB` of
rule 182, the conclusions of rules 184-186 (`B' <+ B''>`), the result type
of the comparisons in Figure 27, and a note under rules 87 and 89.

**Layers.** With `spec/rune/rune.rs` loaded, the Rune layer's replaced
readings are a Deviations appendix (the `--layers` table typeset, with
the readings in full); with `spec/ext/lazy.rs` or `orpat.rs` loaded, the
layer's reserved words, grammar, objects, defines, rules (numbered by
their labels, L1-L5 and O1-O7), derived forms, basis entries and readings
are a chapter of their own after Chapter 8, *Extensions*.

**The check.** `make check-spec` regenerates `spec/generated/doc/spec.tex`
and compares it with the committed one, then runs
`scripts/spec-doc-check.sh` on it where `latexmk`, `pdftotext` and the
book's sources are present (else it prints a skip message): the PDF is
built, its text and the book's are extracted and normalised rule by rule,
and at least 95% of rules 1-189 must match; `spec/notes/M8-document.md`
lists every mismatch with its reason.

## The Basis Library

    bin/runespec SPECS... --basis lib/basis --write-image tests/out/spec/basis.img     # make spec-basis
    bin/runespec SPECS... --image tests/out/spec/basis.img PROG.sml --oracle

The oracle's basis is the book's B0 as the `basis` sections build it with
Rune's Basis Library on top, run as SML through the rules
(`docs/plans/specification.md` M7): `--basis DIR` reads `DIR/MANIFEST`
as the compiler's driver does (`src/driver/basismanifest.sml`) and runs
every file it lists in order, the always and demand files and then the
seal files, each parsed with Rune's parser with the fixity directives of
the files before it, with `_prim "NAME" : ty` allowed (the identifier
`_prim:NAME` of the initial basis, whose value is the basic value NAME:
`basis.sml`) and each `_overload` declaration applied where it stands,
between the top-level declarations before and after it (reading
E.classes); the final file of the manifest, `epilogue.sml`, runs after
the program, as it is compiled after every program. `--write-image FILE`
then writes the static basis, the dynamic basis, the state and the
meanings of the overloaded identifiers at the library's types to FILE
(`image.sml`: text, one node per line, the map nodes shared by the
identity slot they carry and every other node by its content, so that
the environments the closures of the dynamic basis share are shared in
the file; the counters and tables the objects refer to, the literal
forms, the primitives named, the fixity directives and the shapes of the
signatures in a header), and `--image FILE` loads it instead of running
the library: the same objects on every host, since the file is text and
the loader rebuilds the DAG. `make spec-basis` writes
`tests/out/spec/basis.img` (again when a spec file, a library file or the
interpreter changed); the oracle wrapper uses it when it exists.
The library takes about 30 seconds of user CPU to run through the rules
on the MLton build (23,585 lines: 18 s of elaboration, 10 s of
evaluation, 660 MB), the image is 6 MB and loads in about half a second
(`spec/notes/M7-basis.md` has the numbers). `--prelude FILE` runs one
file of SML the same way, and `spec/sml97/prelude.sml`, the Core
programs' part of the library of M3, is still read beside the first spec
file when nothing else is named.

## The provers

    bin/runespec SPECS... --hol | --rocq | --lean | --isabelle [--rules RULES] --out DIR
    bin/runespec SPECS... PROG.sml --replay hol --out DIR

writes the loaded specification for one prover (D8 of the roadmap; M9):
HOL4 (`DIR/SpecPreludeScript.sml`, `SpecObjScript.sml`,
`SpecRulesScript.sml`), Rocq (`SpecPrelude.v`, `SpecObj.v`,
`SpecRules.v`), Lean 4 (`.lean`) or Isabelle/HOL (`.thy` and a `ROOT`).
`make spec` writes all four into `spec/generated/{hol,rocq,lean,isabelle}`,
which are committed; `make check-spec` regenerates and compares them,
then builds each with the prover that is installed
(`scripts/check-spec-provers.sh`: a missing prover is a printed skip;
Isabelle runs only under `RUNESPEC_ISABELLE=1`, since its Poly/ML
reserves 40 GB of address space, more than a check may take). `--rules
1-15,17` restricts the export to those rules (the judgements their
premises mention and no chosen rule defines become parameters); without
it every rule of the loaded layers is exported, an extension's under its
labels.

What is emitted, in the idiom each prover fixes in `spec/provers/`
(`README.md` there has the name table and the pitfalls met):

* **The prelude**, copied from `spec/provers/<prover>/`, hand-written:
  finite sets as lists sorted by their elements' order, finite maps as
  association lists sorted by key (string keys by byte order, record
  labels as the engine orders them, numbers by `<`, type names by stamp),
  atoms as numbers. The sorted lists are the canonical form the engine
  prints, which is what lets the replay compare a value the rule computes
  with the value the engine printed by evaluation alone.
* **The objects**: every `objects` section as datatypes, under its
  semantics (the dynamic Figures 13 and 14 as `denv`, `dvalenv`, `dbasis`,
  ...; Chapter 8's pair of bases as `progbasis`), a type name as its
  stamp with its attributes, the identifier classes as strings, the
  grammar as one mutual datatype block per strongly connected set of
  phrase classes (a production's constructor spells its symbols:
  `Exp_exp_atexp`), and the outcomes of 6.7 as one sum `'a outcome =
  Out_val | Out_pack | Out_fail` (the book's `v/p`, `v/p/FAIL`, `VE/FAIL`;
  a summand a judgement's union does not name is excluded by a side
  condition where a rule writes the smaller union). `match` is the type
  `match_` and `Type` is `semtype` (reserved words); the special values
  are the engine's five kinds of constant; the basic values are the
  book's `=` and the library's by name.
* **The operations** of 4.2-4.9, 5.1-5.6, 6.3-6.7 and 7.2 that the rules
  use, one definition each, transcribed from the `define` bodies into the
  backend's form (`src/spec/prover.sml`, `operations`) and printed per
  prover: the projections, lookups and modifications of 4.3, 5.1 and
  7.2, `tyvars` and `tynames` (the walk is the engine's, so that a
  closure's prefix comes out in the engine's order), `admits equality`,
  substitution and the application of a type function (4.4), `sigma >
  tau` (4.5, a proposition: it quantifies), non-expansiveness (4.7),
  `Clos` (4.8), `respects` and `maximises equality` (4.9, decided over the
  finitely many larger subsets), signature instantiation, enrichment and
  matching (5.3-5.6, propositions), `Rec` (6.6), `Inter` and the cut-down
  (7.2). The builtins the book defines in prose stay parameters, listed
  in a comment: `val(scon)`, `APPLY`, `Abs`, and `phi(E)`/`phi(Sigma)`
  (the application of a realisation with its renaming). The type names of
  the initial basis carry the engine's stamps, so `type(scon)` and `exn`
  are definitions.
* **The rules**: every rule instance (after option expansion) as a
  constructor of the inductive relation of its judgement (`elab_exp`,
  `eval_exp`, `exec_program`; a second judgement of a class by its
  output class, `elab_sigexp_Sig`), in five blocks: static Core, dynamic
  Core, static Modules, dynamic Modules, Programs. The book's text of the
  rule is the comment above its clause; HOL4 saves each clause as the
  theorem `rule_N`, `rule_N_i` (instance i), `rule_N_pk`. The two
  conventions of 6.7 are expanded, as `spec/provers/README.md` section 4
  decides: a judgement `under state` takes the state as its first and
  last argument and the premises of a rule written without it thread it
  left to right (`s0`, then `s1` after the first judgement premise, ...);
  for every judgement premise `under packets` whose result is not written
  as a packet, a constructor `rule_N_pk` concludes that premise's packet
  `p` with its state from the premises before it (rule 104 is exempt, as
  the convention says). Rule 99 in HOL4 (`spec/generated/hol/SpecRulesScript.sml`):

      (* rule 99 "reference application"
             s, E |- exp => ref, s'      s', E |- atexp => v, s''      a notin Dom(mem of s'')
             s, E |- exp atexp => a, s'' + {a |-> v} *)
        (!s E exp atexp a s'' v s'.
           (eval_exp s E exp (Out_val (Val_VId "ref")) s') /\
           (eval_atexp s' E atexp (Out_val v) s'') /\
           (~MEM a (Dom (mem_of_State s''))) ==>
           (eval_exp s E (Exp_exp_atexp exp atexp) (Out_val (Val_Addr a)) (plus_State_Mem s'' [(a, v)]))) /\

      (* rule 99: the exception convention (6.7) at judgement premise 1 *)
        (!s E exp atexp p s'.
           (eval_exp s E exp (Out_pack p) s') ==>
           (eval_exp s E (Exp_exp_atexp exp atexp) (Out_pack p) s')) /\

      (* rule 99: the exception convention (6.7) at judgement premise 2 *)
        (!s E exp atexp p s'' s'.
           (eval_exp s E exp (Out_val (Val_VId "ref")) s') /\
           (eval_atexp s' E atexp (Out_pack p) s'') ==>
           (eval_exp s E (Exp_exp_atexp exp atexp) (Out_pack p) s'')) /\

  (saved as the theorems `rule_99`, `rule_99_p1`, `rule_99_p2`; in Rocq, Lean and
  Isabelle the same three clauses of `eval_exp`, under the same names).

  An indexed family `C |- ty_i => tau_i (1 <= i <= k)` (rule 46) is the
  list relation `elab_ty_list` with its nil and cons constructors; the
  iterated lookups of rules 22, 78 and 121 are list lookups over the
  vector of identifiers; rule 187's negated premise is `~(?B'.
  elab_topdec ... B')`, which is monotone since `elab_topdec` is a
  constant of an earlier block. Modes, readings and the premise kinds
  are not exported: a prover sees a rule as the book writes it (D8).

**The replay** (judge 4 of the roadmap's *Testing runespec*). `--replay
hol` runs `PROG.sml` as `--oracle` does, keeps every node's bindings of
the rule's metavariables (`engine.sml`, `keepBinds`: what the `--derive`
dump does not carry, the witnesses of the side conditions), and writes
`DIR/Replay_<program>Script.sml`, one theorem `topdec_k : elab_topdec B
topdec B'` per top-level declaration, built forward, one step per node
of the static derivation: `MATCH_MP (SPECL [the clause's variables under
the node's bindings] rule_N) (LIST_CONJ premises)`, where a judgement
premise is the kid's theorem fitted to it (both sides evaluated by
`EVAL`, which is where the sorted maps matter), a side condition is
`EQT_ELIM (EVAL ...)`, and `sigma > tau` is proved from the witness the
generator chose (the instantiation of the scheme, recovered by matching
its body against the type). The values are printed after the whole
program ran (positions dropped, a free type variable as `'?N`, a type
name as `TyName stamp arity equality`, a closed row as its sorted list),
every environment value once as a constant `env_k`. `make check-spec`
replays `dec.valrec_fn`, `ty.infer.letpoly_id` and `exp.case_match`
against the generated theories where `Holmake` exists. The replay does
not cover the dynamic semantics, rule 46's family, or the Modules rules
whose witnesses are the engine's readings (54.names, 5.6.match).

## What is not in the language

The text ends where the engine begins; a reader comparing a rule with
the book should know what the engine does beside it.

* **The conventions are schemas.** The state and exception conventions
  are declared once and expanded by the engine for every rule of a
  judgement `under` them; the Programs rules carry the state themselves.
  The effect convention of `spec/ext/effects.rs` is declared and not
  expanded.
* **Premise-prefix sharing.** The engine runs the rules of a judgement
  as a group of members in rule order; members whose next premise is the
  same judgement call share one derivation of it (`engine.sml:651`), so
  rules 102 and 103, or 109 and 111, evaluate their common prefix once.
  Nothing in the text says this; it changes nothing a derivation shows.
* **The Programs rules run from their text, with the driver at the
  crossing.** The driver (`specmain.sml`) converts every topdec, builds
  the phrase `topdec ; topdec ; ...` of Chapter 8 (a topdec the front
  end rejected becomes a phrase whose elaboration fails with the front
  end's message) and solves `s, (B_STAT, B_DYN) |- program => B', s'`
  for its first derivation; rules 187-189, 87-89 and 184-186 apply as
  written, `(+)` and `of` have the Chapter 8 cases. What the text cannot
  say is the engine's and the driver's (`engine.sml`, the hooks): a
  `|-STAT` or `|-DYN` premise of a Programs rule takes its first
  derivation (the static search is not re-entered when a later topdec
  fails; the phrase entering the dynamic semantics is reduced as 6.1 and
  7.1 say); a negated premise holds when its judgement has no derivation;
  the strdec, sigdec or fundec of rules 87-89 is *settled* when it has
  elaborated (reading E.default, 4.11.records' closing of the rows, the
  delayed side conditions, the warnings of 4.11, which are printed then),
  so that rule 87's `tyvars B'' = {}` sees the settled result; and when
  rule 187's negated premise holds or a packet reaches rule 188, the
  reading of Chapter 8 in force decides: 8.batch stops the program, exit 2
  with the error or exit 1 with the uncaught exception, 8.interactive
  reports and goes on with the recursive premise.
* **The builtins** (34, `src/spec/builtins.sml`): `val`,
  `lookup`, `of`, `T`, `tyvars`, `tynames`, `arity`, `Clos_`, `Clos`,
  `+`, `(+)`, `map`, `set`, `Dom`, `Ran`, `inter`, `union`, `\`, `Rec`,
  `APPLY`, `tyapp`, `Match`, `Bind`, `exn`, `maximises`, `skeleton`,
  `cutdown`, `realise`, `wellformed`, `Inter`, `admits`, `not`,
  `instantiate`, `Abs`; beside them the unifier with its equality
  obligations and row variables, the three counters of fresh names, the
  deferred constraints, and the signature matching of `modules.sml`.
  Every `where` body stays uninterpreted.
* **Positions, the library, the restrictions, the derived forms.** A
  phrase term carries its source position in a wrapper the rules never
  see; the Basis Library (`lib/basis`, SML source) is elaborated through
  the rules once into an image that every run loads (*The Basis
  Library*); the restrictions of 2.9, 3.5 and 4.4.closed and the derived
  forms of Appendix A are applied over the parse in `specparse.sml` (over
  Rune's AST in `fromast.sml` under `--parser rune`, and for the
  library's files), the warnings of 4.11 in `specexhaust.sml`; the initial basis is built from
  the `basis` sections (`basis.sml`, `build`), whose APPLY cases are code
  there and in `primimpl.sml`; reading E.scon takes the class of a
  constant from the overloading classes (`builtins.sml`, `sconType`),
  which the library's `_overload` declarations extend (reading E.classes:
  the constants are checked against the type they take at the end of the
  top-level declaration, those of a `via` type and the overloaded
  identifiers at a library type are replaced by the library's values when
  the declaration crosses into the dynamic semantics, `specmain.sml`).
* **What the loader fixes silently.** The identifier classes of the
  book, the injection classes (`Env`, `Type`, `Val`, `Basis`, `Int`),
  the words that end a term, the literal identifiers (`ref nil true
  false it =`), and a first set of operation names (`Dom Ran tynames
  tyvars arity Rec Clos Inter type val APPLY nonexpansive skeleton`) are
  lists in `rsparse.sml`, not declarations in a file; `<op>` is dropped
  from the grammar; a label that is not a number is rule 0. The
  self-specification names the injection classes and the turnstile's
  subscripts as lexical classes and lists the rest in its notes.

## The language specified in itself

    bin/runespec spec/runespec/runespec.rs --check-spec
    bin/runespec spec/runespec/runespec.rs --self-parse FILE.rs ... [--parse-report] [--count]
    sh scripts/check-spec-self.sh            # every spec file in the tree; part of make check-spec

`spec/runespec/runespec.rs` is this page's language written in itself
(M12 and D14 of the roadmap; `spec/notes/M12-self.md` has the census and
the measurements). Its `syntax` section declares the lexical classes of
a `.rs` file (a word, a number, a string, a symbol, a reserved word, the
layout tokens `indent`, `nl`, `gap` and `dashes`, and five the loader
reads by position or by one of its lists: `lt` and `gt` for the option
brackets, which a production cannot name since the loader reads `< ... >`
in a production as an option, `bar` for the alternative separator, `turn`
for `STAT` and `DYN` after a turnstile, `inj` for the five words that
inject); its
`grammar` is the file and every section kind's line forms as the loader
accepts them, from `spec NAME [extends NAME]` to the three subsections of
`basis`, with a rule's body as one line of premises separated by gaps,
the dashes, the conclusion and the note; its `parsing` section settles
its own ambiguities (a structured line over a line of text, the family
markers glued to the premise before them, `in` before a class as an
injection, `or` to the right). Its `objects` are a loaded
specification's data (a rule, its premises tagged by kind, a judgement
form with its inputs and outputs, the premise table), its static
semantics is the mode analysis of `rsparse.sml` as inference rules over
a rule's body, `S |- body => K, F` (the kinds of the premises and the
fresh outputs; rules M1-M28, with the tail shape as T1), and its dynamic
semantics is the engine's search as rules over goals, `S, J, ins |-
phrase => outs` (rules E1-E17: a goal is derived by a rule whose
conclusion unifies with it, in rule order, the premises left to right by
their kinds, under the state and exception conventions, which are its
`convention` lines; premise-prefix sharing, the first derivation of the
dynamic semantics, the tail-call schema, the rule index and the pending
conditions are its `reading`s, each with its `engine` word). It loads
with 0 loader warnings, 0 mode warnings and 0 undetermined outputs: its
own rules mode-check.

**The check.** `--self-parse FILE.rs ...` reads each file with the
parser M6's generator builds from the self-specification's grammar
(`src/spec/selfparse.sml`: the token level is the loader's lexer with the
loader's layout, the Earley parser and the filters are `specgrammar.sml`'s
and `earley.sml`'s), then loads the same files with the hand-written
loader and compares the two on the structure both produce: the sections
in order, each rule's label, name, class hint, premise texts after gap
splitting and conclusion text (in the instance with every option present,
the `after` premises last as the loader orders them), each production's
class and symbols, each define head, each judgement form (its class, the
metavariables of each input and output, its conventions, its title), each
execution line table by table and each parsing line. It prints
`self-parse: FILE: agree` per file or the first difference, with exit
status 1; `--parse-report` prints the parse report of each file under the
self-grammar (the trees under the grammar and after each kind of
declaration, and which of its eight known ambiguities the tree
exhibits), `--count` the tokens and the time on standard error. Every
`.rs` file in the tree agrees (`scripts/check-spec-self.sh` groups them
as the loader loads them, skips the specimens of M1 under
`spec/specimens`, which the loader no longer reads, and refuses any other
file it did not check).

**What the self-specification does not cover, and why.** The term
language inside a premise: a premise is a sequence of tokens with
balanced brackets here, split into the shapes the mode analysis tells
apart (an equation, `notin`, `>`, `in`, the two Modules forms, `forall`,
an iterated family, `or`), where the loader reads a term into the
constructors of `rsparse.sml:402` (*Terms*, above); the options of a
rule's text are bracket groups, which the loader expands into instances
before it reads the premises, so the rules of the mode system are over the
premises of an instance. The engine's data structures (the environment
of slots, the compiled calls, the trail, the frames of the tail-call
schema, the rule index) and the builtins (unification, the skeletons,
the fresh-name counters, the book's operations by their implementations)
are the operations its `define` lines declare `builtin`, each with the
code it stands for in its comment: the text says what they do, not how.
The layers' composition (`extends`, `replaces`), the `where` bodies of
defines, the `basis` values and the readings' prose are text to it, as
they are to the loader. What the loader does that the text does not say
is listed in `spec/notes/M12-self.md`.
