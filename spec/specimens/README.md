# The specimens: one fragment of the Definition, written in every paradigm

This directory is milestone M1 of `docs/plans/specification.md` (the
runespec roadmap): the specimen suite of its section "The experiments",
carried into the tree together with the script that regenerates its
table of counts.  Every specimen covers the same fragment N of The
Definition of Standard ML (Revised), so that the paradigms the roadmap
compares (P1 declarative rules with backends, P2 logic programming, P3
rewriting, P4 a shallow embedding, and the two hybrids H1 and H2) can be
read cell by cell.  Rule numbers are the book's; HaMLet's `(* [Rule n]
*)` comments agree with them.

The specimens were written in the session of 2026-10-07 under
`~/.cache/claude-rune-drafts/runespec/specimens/` and copied here
unchanged, except for a note at the head of each `measure-*.md` and of
`N-H2.md` saying where their relative paths (`tools/`, `research/`,
`logs/`, `proto/`) resolve.  The built tool copies stayed in the drafts
directory; see "The tool copies" below.

## The fragment N (the nucleus)

N is one slice of the Definition, fixed before any specimen was written,
with one of every hard feature the roadmap lists under "What is
different".  The reference text is `N-H1.rs`; its `rule` headers are the
list below, and `measure.sh` reads the list from that file.

Grammar (Figures 2-4, 6-8, as much as the rules need):

    atexp   ::= scon | <op>longvid | { <exprow> } | let dec in exp end | ( exp )
    exprow  ::= lab = exp <, exprow>
    exp     ::= atexp | exp atexp | exp handle match | raise exp | fn match
    match   ::= mrule < | match>        mrule ::= pat => exp
    dec     ::= val tyvarseq valbind | datatype datbind | exception exbind
              | dec <;> dec | (empty)
    valbind ::= pat = exp <and valbind> | rec valbind
    datbind ::= tyvarseq tycon = conbind <and datbind>
    conbind ::= <op>vid <of ty> < | conbind>
    exbind  ::= <op>vid <of ty> <and exbind>
    atpat   ::= _ | scon | <op>longvid | { <patrow> } | ( pat )
    patrow  ::= ... | lab = pat <, patrow>
    pat     ::= atpat | <op>longvid atpat | pat : ty | <op>vid <: ty> as pat
    ty      ::= tyvar | tyseq longtycon | ty -> ty | ( ty )
    strexp  ::= struct strdec end | longstrid | strexp : sigexp | funid ( strexp )
    funbind ::= funid ( strid : sigexp ) = strexp

Derived forms (Appendix A, Figures 15 and 17): `case exp of match` is
`(fn match)(exp)`; `if`; `fun` with one clause and no fixity cases;
tuples `(e1, ..., en)` as `{1 = e1, ...}`.  Fixity: `infix 6 +` and
`infixr 5 ::` from the initial basis; `infexp` is resolved after parsing
(Section 2.6).

The rules, 88 in all:

* static Core (35): 1-8, 10-15, 17, 20, 23-26, 28-30, 32-35, 37, 40-44,
  46, 47.  Rule 2 is instantiation (sigma > tau for some tau); 4 the
  side condition on type names; 15 closure, `U` and the value
  restriction; 17 the fresh type names and "TE maximises equality"; 26
  against the dynamic 126 is a Rossberg defect; 34 and 35 identifier
  status.
* dynamic Core (47): 90, 91, 93, 94, 96-114, 116, 119, 122-126, 128-130,
  132-137, 139, 143-149, under the state convention and the exception
  convention of Section 6.7 (the rules written without `s` and packets;
  104 exempt from the latter).  Rules 99 and 100 are `ref` and `:=` with
  the state; 130 the fresh exception name; 102 and 103 closures and
  `Rec`; 125 `[Bind]`; 134, 137, 145 and 147 `FAIL`.
* static Modules (4): 50, 52, 54, 86, with the objects they need
  (`Sig = (T)E`, instantiation `Sigma >= E'`, enrichment `E' < E`,
  `FunSig = (T)(E, (T')E')`, `B = T, F, G, E`); 54's generativity against
  86's functor signature.
* dynamic Modules (2): 150, 154 (`Inter`, cutdown `E |> I`).

Initial basis (Appendices C and D, the slice the calibration programs
need): `int`, `bool` with `true` and `false`, `list` with `nil` and `::`,
`ref`, `exn` with `Match` and `Bind`, `=` as a basic value, `+ - * <` on
`int`, and `print`, `Int.toString`, `^`, `not`, `length`, `map` (as SML
source where the specimen can elaborate it, else as basic values).

## The three headroom rules

Each is written as an addition to N, in the H1 syntax, in
`H-rules-H1.md`; what else must change is the measurement, and the
`measure-*.md` files give it for the other paradigms (section 7 of
each).

* H-lazy: a suspension `a |-> (exp, E)` in the state, a static
  `tau susp`, one dynamic rule that forces and updates (Launchbury's
  shape).  The check: a new state component, and the exception
  convention under forcing.
* H-applicative: rule 54 with `(T')E'` named from the type names of the
  argument instead of fresh (`F(A)` twice gives equal `t`), plus
  `functor funid : funsigexp` as a specification.  The check: one
  alternative rule and one new Basis component.
* H-effect: `C |- exp => tau ! eps` with `tau -eps-> tau` and rows
  `{exn, ref | rho}`; rule 8 unions effects, `Clos` generalises `rho`.
  The check: a judgement with a second output and generalisation over a
  second kind of variable.

## The files

| file | what it is |
|---|---|
| `N-H1.rs` | the reference specimen: the draft runespec surface (H1, declarative text executed by a unification engine under modes); its rule text is the book's |
| `N-H2.md` | H2: the same rule text with the mode-directed translation to SML, and the SML it yields for nine rules |
| `N-P1-ott.ott` | P1: the same in Ott 0.34, run through `ott` (LaTeX and Coq) |
| `N-P2-twelf.elf` | P2: the same in Twelf, run through `twelf-server` |
| `N-P2-makam.makam` | P2: the same in Makam (lambda-Prolog with HOAS), run |
| `N-P2-aprolog.apl` | P2: the same in alpha-Prolog (nominal), run |
| `N-P3-k.k`, `N-P3-k.md` | P3: the same in the K Framework, text only (not kompiled), with its companion note |
| `N-P3-redex.rkt` | P3: the same in PLT Redex (judgment forms), text only |
| `N-P4-hamlet.sml` | P4: the same as a shallow embedding in SML in HaMLet's discipline, built with MLton and SML/NJ |
| `H-rules-H1.md` | the three headroom rules in the H1 syntax |
| `measure-H2.md`, `measure-P1.md`, `measure-P2.md`, `measure-P3.md`, `measure-P4.md` | the protocol answered per paradigm: the hand counts, the commands and their outputs, the quotations, the readings |
| `measure.sh` | the script that regenerates `measure.md` by counting over the specimen files |
| `measure.md` | the table: lines, rule text, rules, lines per rule, annotation sites, builtins or auxiliaries, with a breakdown that names what each number counts |

## The measurement protocol

Every `measure-*.md` answers seven questions about its specimen:

1. lines of specimen text per rule of the book (rule text only);
2. annotations beyond the book: modes, generator, function and fresh
   markers, premise reorderings, cuts, readings (count and list);
3. builtins: the operations the rules needed that are not written in the
   specimen's own language (`Clos`, instantiation, type equality, map
   operations, defaulting, `Rec`, cutdown, ...);
4. how fresh names (17, 130, 99), the state (99, 100, 148) and the two
   conventions read (quoted);
5. a one-rule rendering of 15 and 54 as LaTeX beside the book's
   (`statcor.tex:769-782`, `statmod.tex:519-529`);
6. whether it runs: which tool, which command, which of the programs;
7. what each headroom rule costs (lines changed outside the new rules).

Questions 1 to 3 are counts, and `measure.sh` makes them again from the
files; questions 4 to 7 are readings and runs, and `measure.md` names
the section of the `measure-*.md` file that holds them.  The hand counts
of the `measure-*.md` files and the script's counts differ in places;
where they do, the script's rule is the one stated in `measure.md`'s
breakdown and in the script's comments, and the difference is a matter
of counting rule, not of the files.

## Running measure.sh

    sh spec/specimens/measure.sh

The script is POSIX sh and awk (it gives the same output under dash with
gawk, gawk in POSIX mode and mawk), runs in well under a second, and
rewrites `spec/specimens/measure.md`.  Its counting rules are:

* `N-H1.rs`: the lines of the `rule` blocks between the header and the
  end of the block, without the dashes and the `comment`; the lines of
  the `execution` and `reading` sections; the `builtin` markers of the
  `define` section.
* `N-H2.md`: the code lines of the SML block, split into the scaffolding
  and the rules; the `rule n "name"` headers.
* `N-P1-ott.ott`: the premise and conclusion lines of the `defns` blocks;
  the `---- :: name` lines; the homs, productions and Parameters where
  they occur.
* `N-P2-*`: the clause lines of the rule blocks that start at the `% (n)`
  or `(* (n)` markers in the static, dynamic and Modules sections,
  comments excluded; `[+]` marks a block outside N; the predicate or
  relation declarations, of which those named after the book's
  judgement forms are judgements and the rest auxiliaries.
* `N-P3-k.k`: the `rule` and `context` lines and their continuations
  after a `// [n]` marker, lines marked `[eng]` excluded.
* `N-P3-redex.rkt`: the lines of the judgment-form clauses whose name
  starts with a rule number of N; a name containing `-p` is an
  exception-convention clause.
* `N-P4-hamlet.sml`: the code lines of the rule-bearing functions
  (`elab*`, `eval*`) between the `(* [Rule n] *)` markers of N, the clause
  head included; the `fun`/`and` definitions outside those functions are
  the helpers.

The roadmap keeps the suite as a test (section "Testing"): a change to
a specimen that moves a number is visible in the diff of `measure.md`
after the script has run.

## The tool copies

Nothing here needs a tool to be counted.  The runs recorded in the
`measure-*.md` files (Ott 0.34 to LaTeX and Coq; Twelf 1.7.1,
Makam 0.7.40 and alpha-Prolog 0.4 on the test programs; MLton and SML/NJ
on `N-P4-hamlet.sml`) used copies of the reference systems built under
`~/.cache/claude-rune-drafts/runespec/tools/` (Twelf with MLton, Ott and
ELPI through opam, Lem and alpha-Prolog from source, Makam from its npm
build; HaMLet 2.0.1 was already built), with the run scripts and their
logs in `tools/ott-run/`, `tools/p2-run/` and `tools/p4-run/` there and
the build logs under `logs/`.  Those copies stay in the drafts directory
and are not part of the tree; nothing under `~/spec-ref` was touched.
K and Redex were not installed, so `N-P3-k.k` and `N-P3-redex.rkt` are
text only.  `research/T-tools.md` in the same drafts directory records
every build command, the binary paths and the smoke tests.

## What M1 measured against H1

The owner decided on 2026-10-08 that H1 is the finalist for M3: the
calibration prototype of the roadmap's "The experiments" is the one
prototype, and no second prototype is built for another paradigm.  The
numbers that decision rested on are the ones `measure.sh` makes from the
specimens, repeated here from `measure.md` (the breakdown there says
what each sum is made of):

| specimen | rule text | rules | lines per rule | annotation sites | builtins / auxiliaries |
|---|---:|---:|---:|---:|---:|
| H1 runespec (`N-H1.rs`) | 180 | 88 | 2.0 | 45 | 20 |
| H2 translation (`N-H2.md`, nine rules) | 76 | 9 | 8.4 | 45 | 73 |
| P1 Ott (`N-P1-ott.ott`) | 341 | 123 | 2.8 | 1104 | 53 |
| P2 Twelf (`N-P2-twelf.elf`) | 178 | 88 | 2.0 | 94 | 105 |
| P2 Makam (`N-P2-makam.makam`) | 157 | 72 | 2.2 | 56 | 124 |
| P2 alpha-Prolog (`N-P2-aprolog.apl`) | 162 | 83 | 2.0 | 57 | 108 |
| P3 K (`N-P3-k.k`) | 170 | 88 | 1.9 | 152 | 23 |
| P3 Redex (`N-P3-redex.rkt`) | 425 | 88 | 4.8 | 335 | 81 |
| P4 shallow SML (`N-P4-hamlet.sml`) | 449 | 88 | 5.1 | 320 | 290 |

How to read it.  "Rule text" is the lines the specimen spends on the 88
rules of N, in its own units (clauses, `rule` lines, function clauses);
"rules" is the number of rule headers or blocks the format needs for
them, so "lines per rule" is per block of the format (Ott's 123 rules
are 3.9 lines per book rule; Makam's 72 blocks and alpha-Prolog's 83
share dispatch clauses between rules).  "Annotation sites" is what the
specimen says beyond the book's text: for H1 and H2 the 45 lines of the
`execution` and `reading` sections of `N-H1.rs` (16 modes, 19 premise
kinds, 2 equality declarations, 2 conventions, 6 readings), all outside
the rules; for Ott the 1104 lines of homs, productions and Parameters
beside the 341 of rule text; for Twelf the `%mode` declarations, the
written exception-convention clauses and the Pi binders; for Makam the
negations, conditionals, reflection tests and continuation combinators;
for alpha-Prolog the negations, freshness tests, the cut and the
written convention clauses; for K the engine lines (frames and
restores), the unification lines, the uncertain syntax, strictness,
contexts and macros; for Redex the modes and contracts, the `where` and
`side-condition` premises, the Racket escapes, the threaded state
variables and the packet clauses; for P4 the parameter orders, state
parameters and named states, unification and guess calls, option
splits, checks, dispatch clauses and trace wrappers.  "Builtins" is what
the specimen defers to its engine (H1's `define ... builtin` markers,
Ott's Coq Parameters, K's `[builtin]` declarations) or, where the engine
has nothing, what it must write out itself (Twelf's, Makam's and
alpha-Prolog's auxiliary relations, Redex's metafunctions, P4's helper
definitions).

What the table shows is the roadmap's reading of the specimens: only H1
keeps the 88 rules at the book's 180 lines with its annotations outside
the rules and its deferred operations named once each; the paradigms
that run (P2, P4, and H2 by construction) pay for it in clauses written
for the conventions, in auxiliaries or helpers, and in decisions the
text does not show; the declarative one that typesets (P1) pays in homs
and cannot run; the rewriting ones lose the rules' shape (K) or pay for
the conventions by hand (Redex).  The columns the table does not carry,
how fresh names and the conventions read, what rules 15 and 54 look
like typeset, what ran and what each headroom rule cost, are in the
`measure-*.md` files, section by section, and for H1 in the roadmap's
"The experiments" and in `H-rules-H1.md`.
