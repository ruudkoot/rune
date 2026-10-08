# measure-P1: specimen N in Ott 0.34 (N-P1-ott.ott)

(Paths. `tools/...`, `../tools/...`, `research/...`, `logs/...`,
`proto/...` and `$D` in this file are relative to
`~/.cache/claude-rune-drafts/runespec/`, the drafts directory of the
session of 2026-10-07, where the built tool copies, the run scripts and
the logs stay (see README.md, "The tool copies"); `specimens/` and
`../../specimens/` there are this directory, `spec/specimens/` of the
Rune tree.)

Tool: Ott 0.34 (`~/.opam/default/bin/ott`, the copy under `tools/ott`, opam
pin by agent T).  Working directory for every run: `tools/ott-run/`
(`N-P1-ott.ott` there is a copy of `specimens/N-P1-ott.ott`; same md5).

## 0. Commands and outputs

```
cd $D/tools/ott-run && cp ../../specimens/N-P1-ott.ott .
nice -n 10 timeout 300 ott -i N-P1-ott.ott -o N.tex -o N.v
  Ott version 0.34   distribution of Mon Dec 30 10:12:45 GMT 2024
  Warning: warning: indexvar "i" is primary so may give a name-clash
  Definition rules:        123 good    0 bad
  Definition rule clauses: 341 good    0 bad
  -> N.tex (2244 lines), N.v (1187 lines)                       [ott-N.log]

TEXINPUTS=$D/tools/ott-smoke/texmf/supertabular: nice -n 10 timeout 300 \
  pdflatex -interaction=nonstopmode N.tex
  Output written on N.pdf (24 pages, 189278 bytes).   0 errors, 10 overfull hboxes
  (rule 15 is on page 16, rule 54 on page 18; page16/18 PNGs in tools/ott-run/)

ott -i N-P1-ott.ott -o NScript.sml      (HOL4 output)
  Error: meta or sugar production must have a hom for each target - here "hol" is missing
  -> every one of the 43 meta productions needs a second ({{ hol }}) hom; not done.
coqc N.v                                 not attempted: Rocq 9.3.0 here has no Stdlib
  (Ott's fixed preamble `Require Import Arith.` fails, see tools/ott-run/probe.v) and
  no coq-ott; and N.v would fail anyway, see §3 (SE/E, DF/DB).

Headroom copies (§7): H-lazy-ott.ott 130 good 0 bad; H-applicative-ott.ott
125 good 0 bad; H-effect-ott.ott 123 good 0 bad.          [ott-H-*.log]
```

Errors met on the way (each is a fact about Ott, kept here because the
protocol asks "what else must change"): `single` and `fun` are Ott keywords
(production name `single`, terminal `fun`); `}}` inside a tex hom closes it;
a formula production may not mention a nonterminal twice (`vid notin Dom(C)
or is of C(vid) = v` needs `vid1`, `vid2`, `C1`, `C2`); a nonterminal root
cannot be a literal (`T of C`, `E of C`, `mem of s`, `is of`), hence `Tof`,
`Eof`, `memof`, `ensof`, `isof`; `dec1 <;> dec2` with an empty `dec` and an
empty `<;>` is a "non-productive self-loop"; `{} in Env` is ambiguous as
soon as two empty maps exist; `( alpha1 , .. , alphak ) t` is ambiguous
between a type-name application and a type-function application
(`parsing TF_name <= T_app`); 27 premises need `:Satexp:`-style
disambiguation; `union` has no associativity.

## 1. Lines of specimen text per rule of the book

Rule text only (premises + conclusion; the dashed line, names and homs not
counted).  Book: 88 rules, 180 lines (N-H1.rs is the book's text).  Ott: 123
rules, 341 lines.

```
book  ott-lines  ott rules (a/b/c/d = option expansion, x = exception copy)
1     1   r1        23    1   r23         93    11  r93:3 (elided) + r93:3 r93x1:2 r93x2:3 (expanded)
2     3   r2        24    3   r24         94    2        125   6   r125a:3 r125b:3
3     3   r3a:1 r3b:2     25    7   r25a:3 r25b:4   96    2        126   2
4     4   r4        26    3   r26         97    4        128   5   r128a:2 r128b:3
5     2   r5        28    10  r28a:4 r28b:6   98    3        129   3   r129a:1 r129b:2
6     5   r6a:2 r6b:3     29    8   r29a:1 b:2 c:2 d:3   99    9   r99:4 x1:2 x2:3
7     2   r7        30    8   r30a:1 b:2 c:2 d:3   100   6   r100:3 x2:3
8     3   r8        32    1   r32         101   4        130   7   r130a:3 r130b:4
10    3   r10       33    1   r33         102   15  r102:4 (elided) + 4 x2:3 x3:4
11    2   r11       34    2   r34         103   4        132   1
12    2   r12       35    4   r35         104   4   2 + 2      133   2
13    5   r13a:2 r13b:3   37    2   r37         105   9   3 + 3 x2:3   134   2
14    4   r14       40    2   r40         106   3        135   2
15    5   r15       41    5   r41         107   2        136   3
17    4   r17       42    3   r42         108   1        137   4
20    2   r20       43    9   r43a:4 r43b:5   109   4   r109a:2 r109b:2   139   2
44    2   r44       46    4   r46         110   2        143   2
47    3   r47       50    2   r50         111   3        144   5
52    4   r52       54    4   r54         112   9   3 + 3 x2:3   145   4
86    11  r86a:5 r86b:6   90    1   r90         113   2        146   4
150   2   r150      91    2   r91         114   2        147   3
154   4   r154      116   2   r116        119   2        148   3
122   1   r122      123   3   r123        124   12  r124a:3 r124b:4 + r124a:3 x1:2   149   2
```

Totals (counted by script over N-H1.rs and N-P1-ott.ott): static Core 35
book rules / 73 lines -> 47 Ott rules / 128 lines; dynamic Core 47 / 90 ->
48 elided Ott rules / 123 lines (43 book rules: 99, 100, 130, 148 cannot be
elided), plus the expanded block 21 Ott rules / 63 lines for 10 book rules
(33 book lines); Modules static 4 / 12 -> 5 / 21; Modules dynamic 2 / 5 ->
2 / 6.  Overall 88 / 180 -> 123 / 341: ratio 1.9, and 1.0 for a rule without
options or conventions (rule 8: 3 lines = 3 lines).

## 2. Annotations beyond the book (count, list)

Specimen: 1445 lines, of which 341 are rule text.  The other 1104 are:

| kind | count | why |
|------|------:|-----|
| option expansion (E2) | +19 Ott rules (15 book rules -> 34; 88 -> 107 before the conventions) | `<...>`/`<<...>>` not expressible: 3, 6, 13, 25, 28, 43, 86, 109, 124, 125, 128, 129, 130 x2; 29, 30 x4 |
| convention expansion (E4) | 21 Ott rules for 10 book rules (16 beyond the 107); full: +43 exception copies over all 55 dynamic Ott rules, and `s` in 51 of them | one shape per judgement; see §4 |
| premise disambiguation (E7) | 27 `:Satexp:` `:Satpat:` `:Smrule:` `:Datexp:` `:Datpat:` `:Dmrule:` `:DSatexp:` `:DSatpat:` | a phrase class that is also a subclass of another |
| `{{ coq }}` homs | 158 | every map/set/operation of 4.2-4.9, 6.3, 6.6, 7.2 (E1); every meta production; every formula |
| Coq `Parameter`s (embed) | 53 | the operations themselves: lookup, Dom/Ran, Clos, tynames, tyvars, +, (+), Rec, APPLY, matching, cutdown, Inter, ... |
| formula productions | 36 | one per kind of side condition, incl. `t notin T`, `a notin Dom(mem of s)`, `en notin ens of s` (E5) and `sigma > tau` (E6) |
| meta (`:: M ::`) and sugar (`:: S ::`) productions | 43 + 4 | injections `in Env`/`in Type`/`in Val`, projections `Tof`, operations `Clos`, `Rec`, `C + VE`, ..., derived forms |
| `{{ tex }}` homs | 127 | so that the rules typeset as the book's (§5) |
| `{{ com }}` homs | 152 | the book's rule names and the encoding notes |
| terminals declared | 69 | keywords and symbols with their LaTeX |
| nonterminals | 71 | 23 syntax, 19 static objects, 18 dynamic objects, 6 result sorts (`res`, `mres`, `vf`, `dres`, `vres`, `pres`), `opopt`, `semi`, `lab`, `vid`, `formula` |
| zero-rule defns | 8 | Spatrow, Sstrdec, Ssigexp (outside N but referenced), Dexbind (130 needs state), Dstrdec, DSmatch, DSdec, DSatpat (expanded block, none of the 10) |
| `parsing` priorities | 1 | `TF_name <= T_app` |
| `subrules` | 1 | `vf <:: mres` for the book's `v'/FAIL` |
| `funs` | 3 (+1 meta production) | derived forms (E9): `case`, `if`, `(e1;e2)`; `fun` is a keyword |
| spellings forced by the one token namespace (E3) | 11 | `DE DVE DTE DSE DB DF DG` for the dynamic E, VE, ...; `var con exc` for the statuses v, c, e; `Tof Eof memof ensof isof`; `x` metavar for vid names; numbered repeats `vid1 vid2 C1 C2 t3 E1..E4` in 4 formula productions |
| cut/ordering/mode markers | 0 | Ott has none; nothing is executed |

Readings: none expressible in Ott; the six `reading`s of N-H1.rs have no place
(they would be `{{ com }}` prose).

## 3. Built-ins: what the rules need that Ott does not define

All 53 Parameters of the embed block, grouped: type names (`arity`,
`theta_of_tyname`, `apply_theta`, `type_of_scon`, `val_of_scon`); closure and
instantiation (`clos`, `clos_C_valbind` with the value restriction, the
existential in the `sigma > tau` hom, `tsubst_tau` generated by Ott's
`substitutions`); contexts and environments (`C_plusVE`, `C_plusU`,
`C_oplusE`, `C_oplusTE`, `E_plus`, `E_of_C`, `T_of_C`, `T_of_B`, `B_oplusE`,
`DE_plus`, `DB_plusSE`, `lookup_*` x7, `var_status_*` x2, `ran_TE`); sets
(`tynames_*` x3, `tyvars_*` x2, `set_eq_*` x2, `eq_tyname`, `list_minus`);
modules (`sig_instance`, `enriches`, `funsig_instance`, `cutdown`, `Inter`,
`interface`); dynamic (`Rec`, `APPLY`, `mem_of`, `ens_of`, `lookup_mem`,
`s_add_mem`, `s_add_en`, `pres_plus`); derived forms (`tuple_exprow`,
`tuple_patrow`, `tyvars_of_tyvarseq`, `tys_of_tyseq`); and `maximises_equality`.
Plus Coq's own `In`, `incl`, `app`, `combine`, `length`, `exists`.

Finite maps (E1): `VE`, `TE`, `rho`, `r`, `F`, `G`, `DVE`, `DTE`, `mem`, `ens`,
`T`, `U` are association lists by hom; `+` is `app` reversed so that the right
operand shadows.  Two encodings failed silently: `SE` (and `DSE`) are in a
recursive group with `E` (`DE`), and Ott *ignored* their `{{ coq (list (strid
* E)) }}` hom and generated `Inductive SE := SE_empty | SE_one strid E | SE_plus
SE SE` -- a free algebra, not a map; and `DF` (`list (funid * (... * DB))`)
is emitted before `Inductive DB`, which Coq would reject.  Both are what
leroy-jfp96.ott and ocaml_light live with (`E ::= | E ; C` as a list, lookup
as a relation `E |- name gives EB`): environments as syntax, maps as
relations.

## 4. How fresh names, state and the conventions read

* Fresh names.  Rule 17: `forall ( t , VE' ) in Ran TE , t notin Tof C` --
  a formula whose Coq meaning is `forall t VE', In (t,VE') (ran_TE TE) -> ~ In
  t (T_of_C C)`; Ott additionally quantifies `t` and `VE'` at the rule level
  (`Sd_r17 : forall ... (t:tyname) (VE':VE)`, unused): the bound variables of
  a side condition are not Ott's.  Rule 28: `arity t = k` and `t` free in
  the rule: the Coq clause says "for every t with the right arity", i.e. the
  choice of name is left to whoever builds the derivation, exactly the book's
  reading, and nothing picks it.  Rule 99: `a notin Dom ( memof s'' )`
  (`lookup_mem (mem_of s'') a = None`); rule 130: `en notin ensof s` and
  `s' = s + { en }` (`s_add_en`).  No `fresh` keyword exists; the manual
  never mentions freshness; generation is not a notion Ott has.
* State.  The book writes 99, 100, 130, 148 with `s`; everything else by
  the convention.  In Ott those four cannot share a judgement with the 43
  elided book rules, so the file has both shapes: `DE |- exp ==> res` (block
  Jdynamic, 48 Ott rules, the book's text, meaning a stateless semantics) and
  `s , DE |- exp ==> res , s'` (block Jdynstate, 21 rules).  Rule 99 reads
  `s , DE |- exp ==> ref , s'  /  :DSatexp: s' , DE |- atexp ==> v , s''  /
  a notin Dom ( memof s'' )  //  s , DE |- exp atexp ==> a , s'' + { a |-> v }`
  -- the book's text plus one prefix.  Rule 148 reads `s ( a ) = v  /
  :DSatpat: s , DE , v |- atpat ==> pres , s  //  s , DE , a |- ref atpat ==>
  pres , s`.
* Exception convention.  Each judgement premise that can deliver a packet
  gets a copy of the rule ending there: `r93x1: s , DE |- dec ==> p , s'  //
  s , DE |- let dec in exp end ==> p , s'`, `r93x2`, `r99x2`, `r102x2`,
  `r102x3`, `r105x2`, `r112x2`, `r124ax1`.  Rules 97-103 share their first
  premise, so one copy (`r99x1`) serves all seven -- the book's convention
  says so implicitly, Ott needs it said once.  Rule 104 is written with `v`
  and gets no copy (exempt, as the book).  Full cost of the expansion: 43
  copies (93:2 94:1 96:1 97:2 98:2 99:2 100:2 101:2 102:3 103:3 105:1 106:1
  107:1 109:2 110:1 111:2 112:1 114:1 119:1 123:2 124:3 125:2 126:1 130:1
  150:1 154:2) on top of the 55 dynamic Ott rules (48 elided + 99, 100,
  130a, 130b, 148 + 150, 154), each about 2.5 lines: ~110 more lines, and
  `s` added to 51 rules (all but 116, 128a/b, 129a/b).  The Jdynamic block
  would then be deleted: 129 lines of the book's text replaced by ~290
  lines.

## 5. Rules 15 and 54 as Ott typesets them, beside the book

Ott (`N.tex`, macro `\ottdruleSdXXrOneFive`), premises one per line in an
`array{l}` (Ott's fixed `\ottdrule`), rendered on page 16 of N.pdf:

```latex
\ottdrule[#1]{%
\ottpremise{\ottnt{U}  \ottsym{=}   \mathrm{tyvars}( \ottnt{tyvarseq} ) }%
\ottpremise{\ottnt{C}  \ottsym{+}  \ottnt{U}  \vdash  \ottnt{valbind}  \Rightarrow  \ottnt{VE}}%
\ottpremise{\ottnt{VE'}  \ottsym{=}   \mathrm{Clos}_{ \ottnt{C} , \ottnt{valbind} } \ottnt{VE} }%
\ottpremise{\ottnt{U} \, \cap \,  \mathrm{tyvars}\, \ottnt{VE'}   \ottsym{=}  \{\}}%
}{
\ottnt{C}  \vdash  \ottkwtt{val} \, \ottnt{tyvarseq} \, \ottnt{valbind}  \Rightarrow   \ottnt{VE'} \ \mathrm{in}\ \mathrm{Env} }{%
{\ottdrulename{Sd\_r15}}{}%
}
```

Book (`statcor.tex:769-782`, the `\replacement{\theexplicittyvars}` branch):

```latex
\frac{\begin{array}{l}
      U = \TyVarsFcn (\tyvarseq)\\
     \plusmap{\C}{\U}\ts\valbind\ra\VE\qquad
      \VE'=\cl{\C,\valbind}{\VE}\qquad
      \U\cap\TyVarFcn\VE'=\emptyset
      \end{array}}
     {\C\ts\boxml{val $\tyvarseq$ $\valbind$}\ra\VE'\ \In\ \Env}\index{28.2}
```

Same symbols (`\cap`, `\mathrm{Clos}_{C,valbind}`, `in Env`); differences:
one premise per line versus the book's two lines, `\{\}` for `\emptyset`,
no equation number, the rule name `Sd_r15` where the book has (15), and
`\ottnt{VE'}` (italic, prime) where the book has `\VE'` (the same).

Ott rule 54 (`\ottdruleSsxXXrFiveFour`, page 18):

```latex
\ottdrule[#1]{%
\ottpremise{\ottnt{B}  \vdash  \ottnt{strexp}  \Rightarrow  \ottnt{E}}%
\ottpremise{ \ottnt{B} ( \ottmv{funid} ) \geq ( \ottnt{E''} ,( \ottnt{T'} ) \ottnt{E'} ),\  \ottnt{E}  \succ  \ottnt{E''} }%
\ottpremise{\ottsym{(}   \mathrm{tynames}\, \ottnt{E}  \, \cup \,  T\ \mathrm{of}\  \ottnt{B}   \ottsym{)} \, \cap \, \ottnt{T'}  \ottsym{=}  \{\}}%
}{
\ottnt{B}  \vdash  \ottmv{funid}  \ottsym{(}  \ottnt{strexp}  \ottsym{)}  \Rightarrow  \ottnt{E'}}{%
{\ottdrulename{Ssx\_r54}}{}%
}
```

Book (`statmod.tex:519-529`):

```latex
\frac{ \begin{array}{c}
        \B\ts\strexp\ra\E\\
        \funsiginst{\B(\funid)}{}{(\E'',(\T')\E')}\ ,
                                                    \ \E\succ\E''\\
        (\TyNamesFcn \E\; \cup\; \of{\T}{\B})\cap\T'=\emptyset
       \end{array}
     }
     {\B\ts\funappstr\ra\E'}
```

Identical line structure (the book also stacks these three); the second
premise is the formula production's `{{ tex }}` hom verbatim.  Differences:
left-aligned instead of centred, `\{\}` for `\emptyset`, `funid(strexp)`
spacing.  Both rules are "close to the book" only because 127 tex homs say
so; without them Ott prints `Tof`, `isof`, `var`, `==>`.

## 6. Does it run?

Ott runs: it parses the 123 rules, typesets them (N.pdf) and generates Coq
(N.v, 1187 lines, 53 Parameters, not compilable here and in two places not
compilable anywhere, §3).  Nothing executes: Ott has no evaluator, no modes,
no proof search; the manual says so by never mentioning execution.  None of
the calibration programs can be run.  The tests of the README (type and
evaluate SML programs) are out of reach in P1 as it exists; they are the
business of the backend (Coq extraction of a function one writes by hand,
or HOL4's EVAL on `Hol_reln`, which requires every premise to be
computable -- `sigma > tau` with an existential hom is not).

## 7. Headroom cost (each written on a copy, run through Ott)

### H-lazy (`tools/ott-run/H-lazy-ott.ott`, 130 good 0 bad; +51 lines, 6 lines changed outside the new rules)

```
grammar additions:   exp ::= ... | delay exp | force exp      tau ::= ... | tau susp
                     memval ::= v | ( exp , DE )              mem :: {{ coq (list (a * memval)) }}
                     s ::= ... | s + { a |-> ( exp , DE ) }   formula ::= ... | s ( a ) = ( exp , DE )
C |- exp ==> tau                           C |- exp ==> tau susp
--------------------- :: hlazy_delay        --------------------- :: hlazy_force
C |- delay exp ==> tau susp                 C |- force exp ==> tau

a notin Dom ( memof s )
------------------------------------------------------ :: hlazy_delay
s , DE |- delay exp ==> a , s + { a |-> ( exp , DE ) }

s , DE |- exp ==> a , s'                    s , DE |- exp ==> a , s'
s' ( a ) = ( exp' , DE' )                   s' ( a ) = v
s' , DE' |- exp' ==> v , s''                ------------------------------- :: hlazy_force2
------------------------------- :: hlazy_force1   s , DE |- force exp ==> v , s'
s , DE |- force exp ==> v , s'' + { a |-> v }
+ hlazy_forcex1, hlazy_forcex2 (exception copies: exp raises; exp' raises -- the
  suspension stays unforced, Launchbury's choice, visible only because the copy is written)
```
What else must change: the range of `mem` (hom + 2 Parameters + the `s + {a
|-> v}` and `s(a) = v` homs: 6 lines), 3 terminals; the new dynamic rules can
only live in the expanded block (the elided block has no `s`): 7 new Ott
rules for the book's 3.

### H-applicative (`H-applicative-ott.ott`, 125 good 0 bad; +37 lines, 8 lines changed)

```
grammar: spec ::= functor funid : funsigexp     funsigexp ::= ( strid : sigexp ) : sigexp'
         E ::= ( SE , TE , VE , F )  (+ F in Env)   T ::= ... | names ( funid , T )
B |- strexp ==> E
B ( funid ) >= ( E'' , ( T' ) E' ) , E > E''
T' = names ( funid , tynames E )
------------------------------- :: happ_r54          (replaces r54; "F(A) twice gives equal t")
B |- funid ( strexp ) ==> E'

B |- funsigexp ==> Phi                               B |- sigexp ==> ( T ) E
--------------------------------------- :: happ_spec    B (+) { strid |-> E } |- sigexp' ==> ( T' ) E'
B |- functor funid : funsigexp ==> { funid |-> Phi } in Env   T inter ( Tof B ) = {}
                                                      ------------------------------------------- :: happ_funsigexp
                                                      B |- ( strid : sigexp ) : sigexp' ==> ( T ) ( E , ( T' ) E' )
```
What else must change: the Env constructor and its 3 injection homs and the
`B (+) SE` hom (5 lines); rule 23's text (`{} in Env` became ambiguous: a
parse-level knock-on of adding a component); 1 Parameter; 2 terminals; two
new defns.  The alternative rule is a *replacement* (Ott cannot express "54
or 54'"); the Basis component costs 5 hom edits because the Env is a tuple
in 4 places.

### H-effect (`H-effect-ott.ott`, 123 good 0 bad; 81 lines added, 68 removed)

```
metavar rhov        eps ::= rhov | {} | { exn } + eps | { ref } + eps | eps1 union eps2 | ( eps )
tau ::= ... | tau1 - eps -> tau2           sigma ::= forall alpha1..alphak . forall rhov1..rhovm . tau
                                                      (+ bind alpha.. in tau +) (+ bind rhov.. in tau +)
substitutions multiple tau rhov :: esubst   inst hom: exists rhovs ... esubst_tau (tsubst_tau ...)
judgements: C |- atexp ==> tau ! eps, C |- exprow ==> rho ! eps, C |- exp ==> tau ! eps,
            C |- match ==> tau ! eps, C |- mrule ==> tau ! eps, C |- dec ==> E ! eps, C |- valbind ==> VE ! eps
C |- exp ==> tau' - eps -> tau ! eps1
:Satexp: C |- atexp ==> tau' ! eps2
------------------------------------------------ :: r8
C |- exp atexp ==> tau ! ( eps1 union eps2 ) union eps        (parentheses forced: no associativity)

C |- pat ==> ( VE , tau )                     C |- exp ==> exn ! eps
C + VE |- exp ==> tau' ! eps                  ------------------------------ :: r11
tynames VE subset Tof C                       C |- raise exp ==> tau ! { exn } + eps
------------------------------------ :: r14
C |- pat => exp ==> tau - eps -> tau' ! {}
```
What else must change: 7 judgement forms, hence all 24 rules of those
judgements rewritten (1-14, 15, 17, 20, 23, 24, 25a/b, 26) even where the
effect is just passed through; 6 more rules edited for the arrow (29b, 29d,
30b, 30d, 41, 47); the generaliser `Clos` is a Parameter, so "generalises
rho" costs nothing in Ott and everything in the backend; the second bound
kind in `sigma` is one more bind spec and one more `substitutions` line,
which Ott handles (it generates `esubst_tau`).  No new rules: the same 123.
Ott's bill for a second output is "rewrite every rule of the judgement";
that is 30 of the 49 static Ott rules.
