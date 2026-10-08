# The runespec language (`.rs` files)

runespec is the language the Definition of Standard ML is written in
once, under `spec/`, so that one text can be run, checked, typeset and
exported. A `.rs` file is the book's chapters as sections: the grammar,
the semantic objects, the operations, the judgement forms, the rules as
the book prints them, and beside them what the book leaves open (the
`execution` table and the `reading`s). What exists today is the prototype
engine `tools/spec-proto/runespec-proto`: it loads the files, runs a
program through the rules as the oracle of `tests/run-spec.sh`
(`--oracle`), prints the census and the warnings of a specification
(`--check-spec`), prints derivation trees (`--derive`) and one rule in
the book's LaTeX macros (`--latex N`, a printer, not the document
backend). The HOL4 export is being added at M3. The LaTeX document, the
Lean 4, Rocq and Isabelle exports, the parser generator and the layer
composer are planned ([plans/specification.md](plans/specification.md),
D5, D8, D9, D12). This page is the language as the loader accepts it
after M3; M4 revises it. Where `spec/sml97/README.md` and the loader
`tools/spec-proto/rsparse.sml` disagree, the loader wins, and the page
says so.

Neighbouring pages: `spec/sml97/README.md` is what the writers found
putting the book into the language; `tools/spec-proto/README.md` is the
engine and its error vocabulary; `tests/spec/README.md` is the oracle
contract; [testing.md](testing.md), *The specification oracle*, is how
the harness judges a run.

## The shape of a file

A file begins with `spec NAME`; an extension writes `spec NAME extends
OTHER` (`spec/ext/lazy.rs`: `spec Ext.Lazy extends SML97`). The loader
records the header and nothing more: composition is the layer composer
of M4, and today the sections of every file on the command line simply
accumulate, in order (`rsparse.sml:1316`).

**Sections.** A line that begins in column 0 opens a section; its first
word is the keyword and the indented lines after it are its body
(`rsparse.sml:90`). The keywords are `spec`, `syntax`, `grammar`,
`objects`, `metavars`, `define`, `semantics`, `judgement`, `convention`,
`rule`, `derived`, `fixity`, `execution`, `reading`, `restriction` and
`basis`. A keyword the loader does not know opens a section it ignores
without a word. Sections may come in any order and as many times as
needed: the loader runs four passes over all the files, the classes
(`syntax`, `objects`, `metavars`, the grammar's left-hand sides) first,
then the grammar and the defines, then the judgements, conventions,
execution tables and readings, and the rules last, so a rule may precede
the execution table that classifies its premises.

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
`<:> sigexp>`). The identifier classes the loader treats as such are
fixed in it (`VId`, `LongVId`, `Lab`, `TyCon`, `TyVar`, `StrId`,
`FunId`, `LongTyCon`, `LongStrId`, `SCon`, `SigId`; `rsparse.sml:155`);
a class declared under another name is a metavariable but not an
identifier in a production. `d : Digit` is declared so that `<d>` in
the fixity directives raises no warning; the loader still reads it as a
terminal, which no rule reaches.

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
(`rsparse.sml:243`). In an alternative a declared metavariable of a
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
`otherwise`, `for some`); the prototype keeps it as text and does not
interpret it, so every operation the engine needs is also code in
`tools/spec-proto/builtins.sml` or `modules.sml`, whether the spec says
`builtin` or not (`tools/spec-proto/M3-STATUS.md`, item 5). The
roadmap's budget is for the `builtin`s: 15 for the Core and 10 more for
Modules, reported at every milestone (`plans/specification.md`, risk
10); the files declare 14 (13 Core, 1 Modules), the engine implements
34.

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
45). The label is the book's number, or a label of an extension (`54a`,
`L1`), which the loader numbers 0: such a rule is outside the census
ranges and cannot be named by `tail rule` or `except rule`. The body is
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
choice points (`tools/spec-proto/README.md`, *The engine's additions*).
The kinds come from the `execution` section, below.

## `convention`

    convention state s : State
    convention packets p : Pack  except rule 104

The state convention and the exception convention of 6.7, declared once
and expanded by the engine, never by the author. The loader takes the
class after the colon of `state` as the class of an explicit state in a
rule, and the `rule N` numbers after `packets` as the rules the packet
convention exempts (`rsparse.sml:1090`). Under `state`, the engine
threads the state through the premises of a rule written without it,
left to right; under `packets`, a premise whose result is a packet
aborts the rule and the packet is the rule's result, except in rule 104,
where a packet from `exp` goes to rules 105 and 106. `spec/ext/effects.rs`
declares `convention effect eps : Effect union over premises`; the loader
records it as text, and no engine expands it.

## `derived`

    derived exp    case exp of match                  ==> ( fn match ) ( exp )
    derived exp    if exp1 then exp2 else exp3        ==> case exp1 of true => exp2 | false => exp3
    derived patrow vid <: ty> <as pat> <, patrow>     ==> vid = vid <: ty> <as pat> <, patrow>  "label as variable"
    derived program  exp ; <program>                  ==> val it = exp ; <program>

Each line is `derived CLASS FORM ==> EQUIVALENT`, with a quoted note
where the book has a side condition (`"n >= 2"`, `"vid new"`); the
`fvalbind` form of Figure 17 runs over several indented lines. The
loader keeps the class and the text (`rsparse.sml:1116`); the 33 forms
are counted and nothing reads them. Today `tools/spec-proto/fromast.sml`
applies the derived forms by hand over Rune's AST; the parser backend of
D5 would read them as rewrites.

## `fixity`

    fixity
      infixr 5 ::
      infix  4 =
      infix  3 :=

The initial infix status of Appendix C, one directive per line. Kept as
text and counted; the oracle parses with Rune's parser, which has its
own table, and the Basis Library's directives are in a comment.

## `restriction`

    restriction 2.9.rows "No expression row, pattern row or type-expression row may bind the same lab twice."
    restriction 4.11.match warning "In a match the patterns must be irredundant ..."

`restriction NAME [warning] "text"`, the text continuing over indented
lines if need be (`rsparse.sml:1103`). Each is a named check of Section
2.9, 3.5 or 4.11 that the engine implements beside the rules: those
marked `warning` are reported without rejecting the program (the three
warnings of 4.11). The checks live in `fromast.sml` and `exhaust.sml`
and are known by these names; the vocabulary of their messages is in
`tools/spec-proto/README.md`.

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
the right-hand side of an `APPLY` case is prose. The loader parses all
93 entries; the engine's initial basis is still its own copy in
`tools/spec-proto/basis.sml` (M3-STATUS, item 5), and the APPLY cases of
the overloaded identifiers and of `spec/prims.txt` are code there.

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
`equality` and `tail` is the warning `execution: unknown line`, and a
judgement pattern with a kind other than `recursive` is `unknown
judgement-premise annotation`; a side-condition pattern with no kind
word after it is accepted and treated as unlisted. The pattern of a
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
row-unification`, `Effect by row-unification`). The loader skips the
line; the unifier is the engine's.

**`tail rule N[, N ...]`** declares the dynamic rules the engine runs
under the tail-call schema of D7 (33 today: 21 in `core.rs`, 12 in
`modules.rs`). The shape it requires (`rsparse.sml:899`): a dynamic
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

`reading NAME "title"` and a prose body: an implementation-defined
choice, named after the rule or section it decides (`2.instantiate`,
`4.11.records`, `E.default`, `54.names`, `8.batch`), stated in prose and
in the form the engine takes. The loader keeps the name, title and text
(`rsparse.sml:1110`); the document backend would print each as a note
beside its rule. What a reading decides is code in the engine today, and
the files already say which readings Rune reads otherwise
(`126.rebind`, `E.negation`, `4.4.closed`, `4.11.records`, `8.batch`):
the Rune layer of M4 (`spec/rune/`, planned) is to replace those, and
the composer to report what it replaced as the Deviations table (D12).

## Checking a specification

    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs --check-spec

loads the files and prints the census (`main.sml:168`): the files and
spec names; the rules per file and the five ranges of numbers with what
is missing or duplicated; every rule instance with its judgement, its
production, its premises by kind and its outputs; the judgements with
their rule counts; the grammar's classes and productions; the defines
with the builtins listed; the premise kinds over all instances; the
execution counts; the conventions and exempt rules; the tail rules,
with `WARNING: declared tail but not of the shape` and `of the shape but
not declared` where the two sets differ; the readings, restrictions,
derived forms, fixity lines and basis entries parsed; then the warnings:
the loader's (an undeclared identifier read as a literal, a dropped
rule, an unread basis line, an unknown execution line), the mode
warnings and the undetermined outputs; and the engine's own count of
builtins, APPLY cases and primitives. On the three files today: 189
texts, 259 instances, every number of 1-189 once; 64 judgements; 35
phrase classes and 99 productions; 51 defines, 14 builtin; 445
premises; 33 tail rules declared, 33 of the shape; 18 readings, 17
restrictions (2 warnings), 33 derived forms, 93 basis entries parsed; 0
loader warnings, 8 mode warnings (rules 28 and 81: `t` is free at the
conbind premise and `arity t = k` is delayed, as the recursion of rules
17 and 71 fixes it) and 8 undetermined outputs (11, 32, 34, 38 and the
same `t`); 34 builtins. A `.rs` that only adds to the language loads the
same way with its base files before it (`spec/ext/README.md`).

## Running a program

    tools/spec-proto/runespec-proto SPECS... PROG.sml --oracle [ARGS...]
    sh tests/spec/oracle-runespec.sh PROG.sml [ARGS...]

runs `PROG.sml` under the contract of `tests/spec/README.md`: the
program's output on standard output, the warnings of 4.11 as
`FILE:LINE:COL: warning: MESSAGE`, exit 2 with a first `FILE:LINE:COL:
error: MESSAGE` line for a rejected program, exit 1 with `runespec:
uncaught exception NAME [PAYLOAD]` for a packet at top level; the
wording of the rejections and the kinds they map to are the table in
`tools/spec-proto/README.md`. The words after `--oracle` are the
program's. The options go before it: `--derive static|dyn|both` prints
the derivation of each top-level declaration as a tree, one node per
rule application, `[rule N[.i]] INPUTS |- PHRASE => OUTPUTS` indented
two spaces per level (`deriv.sml:6`), the inputs, phrase and outputs cut
at 40, 60 and 80 characters and the static outputs resolved; the static
derivation is always built, the dynamic one only under `--derive dyn`,
and only to the depth of `--derive-cap N` (default 1000), below which
the rules run as tail calls and the tree says so. `--count` prints one
line on standard error, `count: static-nodes= static-depth= dyn-nodes=
dyn-depth= static-attempts= dyn-attempts= unifications= trail-max=
tail-calls= frames= stripped= rules= builtins= apply= ms-load= ms-prelude=
ms-static= ms-dynamic= ms-total=` (`main.sml:351`), the counts exact and
the times not. `--trace`, `--static-only`, `--no-prelude` and
`--allow-prim` (a program may use `_prim "NAME" : ty`, as the prelude
does) are the engine README's.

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
* **The top-level loop.** Rules 87-89, 187-189 and reading E.default are
  schemas of the driver (`main.sml:28`, `:326`): each topdec is
  converted, elaborated and evaluated in turn, overloading and flexible
  records are settled at its end, and the first failure ends the program
  (reading 8.batch). The Programs rules are loaded and checked but not
  run from their text (M3-STATUS, item 6).
* **The builtins** (34, `tools/spec-proto/builtins.sml`): `val`,
  `lookup`, `of`, `T`, `tyvars`, `tynames`, `arity`, `Clos_`, `Clos`,
  `+`, `(+)`, `map`, `set`, `Dom`, `Ran`, `inter`, `union`, `\`, `Rec`,
  `APPLY`, `tyapp`, `Match`, `Bind`, `exn`, `maximises`, `skeleton`,
  `cutdown`, `realise`, `wellformed`, `Inter`, `admits`, `not`,
  `instantiate`, `Abs`; beside them the unifier with its equality
  obligations and row variables, the three counters of fresh names, the
  deferred constraints, and the signature matching of `modules.sml`.
  Every `where` body stays uninterpreted.
* **Positions, the prelude, the restrictions, the derived forms.** A
  phrase term carries its source position in a wrapper the rules never
  see; the prelude (`prelude.sml`) is elaborated through the rules at
  every start; the restrictions of 2.9, 3.5 and 4.4.closed and the
  derived forms of Appendix A are applied over Rune's AST in
  `fromast.sml`, the warnings of 4.11 in `exhaust.sml`; the initial
  basis is `basis.sml`'s copy, not the `basis` section.
* **What the loader fixes silently.** The identifier classes, the
  injection classes (`Env`, `Type`, `Val`, `Basis`, `Int`), the words
  that end a term, the literal identifiers (`ref nil true false it =`),
  and a first set of operation names (`Dom Ran tynames tyvars arity Rec
  Clos Inter type val APPLY nonexpansive skeleton`) are lists in
  `rsparse.sml`, not declarations in a file; `<op>` is dropped from the
  grammar; a label that is not a number is rule 0.
