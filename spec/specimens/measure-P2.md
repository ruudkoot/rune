# measure-P2.md -- specimen N in the logic-programming paradigm (P2), three dialects

(Paths. `tools/...`, `../tools/...`, `research/...`, `logs/...`,
`proto/...` and `$D` in this file are relative to
`~/.cache/claude-rune-drafts/runespec/`, the drafts directory of the
session of 2026-10-07, where the built tool copies, the run scripts and
the logs stay (see README.md, "The tool copies"); `specimens/` and
`../../specimens/` there are this directory, `spec/specimens/` of the
Rune tree.)

Files: `N-P2-twelf.elf` (Twelf 1.7.1+, LF), `N-P2-makam.makam` (Makam 0.7.40, lambda-Prolog
with HOAS), `N-P2-aprolog.apl` (alpha-Prolog 0.4, nominal).  Runs: `../tools/p2-run/` (test
programs as terms, run scripts, logs).  All three cover the 88 rules of N; none was dropped.
Rules outside N's list that N's grammar forces are marked `[+]` in every file: 36, 38, 39 (record
patterns, for tuple patterns), 45 (`( ty )`), 92, 95 (records, for tuples and rule 100's
`{1 |-> a, 2 |-> v}`), 138, 140-142, 56/60/61 and 156 (strdec, for 50/150), 63/65/69/77/78 (a
minimal sigexp, for 52/54/86), and one clause for Section 6.1 (the reduced syntax drops `pat : ty`).

What every dialect did the same way (so that the cells compare):
- environments as association lists, first match wins, `E + E'` = E' in front; `C(longvid)`
  walks SE; program variables are not HOAS (see "HOAS" at the end);
- the recursive bindings of rules 17 and 26 need their domain first: 17 elaborates `datbind` in
  `C (+) TE0` with the skeleton `TE0 = {tycon |-> (t, {})}` (rule 46 reads only theta), 26 reads
  `Dom VE` off the patterns (`valbind_pats`, an extra premise);
- options: `<and ...>`, `< | ...>`, `<, ...>` are lists (one `nil` clause each, counted as the
  expansion of the option); `<of ty>` is expanded into two clauses (29a/b, 30a/b); `<: ty>` is an
  option relation (`el_tyopt`, 2 clauses);
- `TE maximises equality` is a trivially true relation (the equality attribute is not modelled);
  `arity t = k` holds by construction of `(alpha^(k)) t`; `vid <> ref` is free because `ref` is a
  distinct value constructor (`ref_v`), not a `con0`;
- the state convention is expanded: every dynamic judgement has s before and s' after, the
  premises thread s0 .. sn (pattern judgements take s as input only, the book's own form of 148);
- overloading: `+ - * <` and integer constants at the int instance of Appendix E, no machinery;
  derived forms are rewrite clauses `phrase ==> phrase'` plus one hook clause per judgement
  (4 static, 4 dynamic): `C |- phrase => A  if  phrase ==> phrase' and C |- phrase' => A`;
- the test programs (`tools/p2-run/*-tests.*`): P1 `let val x = 3 in x + 1 end`; P2 datatype +
  constructor patterns; P2b the datatype escaping its `let` (rule 4's side condition, expected to
  fail); P3 `exception E of int`, raise/handle; P3b an uncaught packet; P4 `ref`, `:=`, `ref x`
  pattern; P5 `val 'a id = fn (x : 'a) => x`, used at int and bool; P5b the same without `'a`
  (implicit generalisation); P6 `fun len l = case l of ...` (rec, Rec VE, list patterns); P7
  `functor F (S : sig val x : int end) = struct val y = S.x + 1 end`, `F (struct val x = 3 end)`;
  P7b a functor whose body declares a datatype, applied twice (generativity); P7c a transparent
  constraint (52); P7d rule 154 with a hand-built functor closure.

Results at a glance (static type / dynamic value):
| program | Twelf | Makam | alpha-Prolog |
|---|---|---|---|
| P1 | int / 4 | int / 4 | int / 4 |
| P2 | int / 5 | int / 5 | int / 5 |
| P2b | no derivation (0 solutions) | Impossible | No |
| P3 | int / 7, ens = {3} | int / 7, ens = [3] | int / 7, ens = [exn_new en190] |
| P3b | pk (exn0 3) | pk (exn0 3) | pk(exn0(exn_new(en190))) |
| P4 | int / 1, mem = {0 |-> 1, 0 |-> 0} | int / 1 | int / 1, mem = [(a2626,1),(a2626,0)] |
| P5 | int * bool / (3, true) | same | same |
| P5b | no derivation | int * bool | No |
| P6 | int / 2 | int / 2 | int / 2 |
| P7 | {y |-> int} / {y |-> 4} | same | same |
| P7b | (t){u |-> (t, {C}), y |-> t} | tn "u" 6, then tn "u" 7 | tn_new t2743, then tn_new t3970 |
| P7c | {x |-> int} | same | same |

---------------------------------------------------------------------------------------------------
## 1. Twelf (`N-P2-twelf.elf`, 1089 lines)

### 1.1 Lines per rule
Rule text only (the clause and the helper clauses written for that rule, no comments), 100 rule
blocks (88 of N + 12 `[+]`), 220 lines in all; the book's 88 rules take 178 of them.

| rule | lines | rule | lines | rule | lines | rule | lines |
|---|---|---|---|---|---|---|---|
| 1 | 1 | 2 | 1 | 3 | 1 | 4 | 4 (r4 + el-let x2 + decl) |
| 5 | 1 | 6 | 2 | 7 | 1 | 8 | 1 |
| 10 | 1 | 11 | 1 | 12 | 1 | 13 | 2 |
| 14 | 1 | 15 | 8 (r15 + clos-val x3 + decl) | 17 | 6 (r17 + el-dt x2) | 20 | 1 |
| 23 | 1 | 24 | 7 (r24 + el-dec-seq + sig-plus-env) | 25 | 2 | 26 | 4 (r26 + valbind-pats) |
| 28 | 11 (r28 + clos-cb) | 29 | 3 | 30 | 3 | 32 | 1 |
| 33 | 1 | 34 | 1 | 35 | 1 | 37 | 1 |
| 40 | 1 | 41 | 1 | 42 | 1 | 43 | 3 |
| 44 | 1 | 46 | 3 | 47 | 1 | 90 | 1 |
| 91 | 1 | 93 | 2 | 94 | 1 | 96 | 1 |
| 97 | 3 (+2 shared packet clauses) | 98 | 1 | 99 | 2 | 100 | 2 |
| 101 | 1 | 102 | 6 | 103 | 3 | 104 | 1 |
| 105 | 2 | 106 | 1 | 107 | 2 | 108 | 1 |
| 109 | 2 | 110 | 1 | 111 | 1 | 112 | 2 |
| 113 | 1 | 114 | 2 | 116 | 1 | 119 | 1 |
| 122 | 1 | 123 | 3 | 124 | 4 | 125 | 1 |
| 126 | 2 | 128 | 2 | 129 | 2 | 130 | 2 |
| 132-137 | 1 each | 139 | 1 | 143-147 | 1 each | 148 | 2 |
| 149 | 2 | 50 | 1 | 52 | 4 | 54 | 7 |
| 86 | 6 | 150 | 1 | 154 | 4 | `[+]` 36,38/39,45,92,95,138,140-142,56/60/61,65,69,77/78,156 | 37 |

The book's one line per rule becomes 1 line for 52 of the 88 rules; the long ones are those
where the book's metalanguage does work: 15 (Clos), 17 (fresh names, C (+) TE), 24/4 (opening a
package), 26 (VE on both sides), 28 (alpha^(k), Clos), 52/54/86 (opening and instantiating
packages), and every dynamic rule with two or more judgement premises (the convention clauses).

### 1.2 Annotations beyond the book
- Modes: 63 `%mode` declarations, all for the dynamic semantics (every relation a moded
  judgement calls must have a mode: 13 judgements + 50 auxiliaries, including `nat-plus`); one
  joint declaration each for the mutually recursive pairs `cut-se/cutdown` and `rec-eq/val-eq`.
  The static judgements have NO modes: `(+C +X -T)` is refuted by rule 2 (`sigma > tau` leaves
  tau open) and by rule 14 (`C + VE` with VE not yet ground); Twelf's own mini-ml uses `*T` for
  the same reason, and even `*` modes would have forced modes on every auxiliary.
- Explicit arguments: s and s' on 13 dynamic judgements; five result families (`res`, `eres`,
  `vres`, `rres`, `mres`, `pres`) because LF has no polymorphism, i.e. the book's one union
  "v/p" is six declarations.
- Extra premises: `valbind-pats` in 26 (domain of VE first); the skeleton `TE0` in 17; `typs-rev`
  in 28 (the parameters are collected under the Pi in reverse).
- Pi-bound parameters in clauses: 13 (`{t:tyname}` in el-let, el-dt, el-dec-seq, sig-plus-env,
  el-strdec-seq, sig-match, functor-app, mk-funsig, el-spec-seq; `{a:typ}` in clos-val x2,
  clos-cb; `{b:typ}` in gen-sc): the LF way of saying "new" and "does not occur".
- Clause order: NOT load-bearing anywhere in the static or dynamic rules: every pair of
  overlapping clauses is separated by an explicit apartness premise (`nat-neq` 31 uses,
  `is-not-v`, `val-neq`, `not-con1`, `not-exn1`, `expansive` vs `nexp-vb`), because Twelf has no
  negation and no cut. The price is the `expansive` relation (10 clauses) that enumerates the
  complement of 4.7 by cases, and `val-neq` (12 clauses).
- Cuts: none (the language has none). Negation: none.
- The exception convention: 18 explicit clauses `x<n>-<k>` (premise k of rule n) + 9 rules where
  the packet is "absorbed" because the last premise's result is returned verbatim (93, 94, 96,
  111, 139, 143, 150, 154 and `r101`'s APPLY); 5 of the 18 are shared by several rules (97-103
  share their first two premises, 102/103, 105/106, 109/111, 124/125), so the book's "one extra
  rule per premise" would be 33 rules; written: 18.
- Reading choices made in clauses (not in the book): fresh addresses/exception names are
  `max+1` (`fresh-addr`, `fresh-en`); records are ordered lists; the non-expansive test is one
  flag per valbind (the book: per binding).
- `%abbrev` 33 (identifier names, basis types): a readability device only.

### 1.3 Built-ins: none, so everything is a relation
Twelf has no integers, strings, lists, equality or negation. Counted families: 40 types
(syntax 36, objects/results) and 145 relation families, of which 41 are judgements (static 15,
dynamic 13, modules 11, derived-form hooks 2) and 104 are auxiliary: naturals and their
arithmetic 9 (`nat-eq`, `nat-neq`, `nat-max`, `nat-plus`, `nat-minus`, `nat-times`, `nat-lt`,
`nat-ge`, `nats-append`), environment operations 31 (`lookup-*` 10, `plus-*` 8, `ctx-*` 7,
`notin-dom-ve`, `vid-is-var`, ...), the book's operations 12 (`inst` = sigma > tau, `gen-sc`
= sigma > sigma', `apply-tyfcn` = tau^(k) theta, `gen-ve` = Clos, `rec-ve` = Rec, `cutdown` = E
|> I + 3, `sig-inst` = Sigma >= E, `enrich` + 5 = E > E', `fresh-addr`, `fresh-en`,
`mem-lookup` = s(a)), `type-scon`, `apply-basval` = APPLY (13 clauses), value equality 7
(`val-eq`, `rec-eq`, `val-neq`, `not-con1`, `not-exn1`, `rec-lookup`), non-expansiveness 7,
derived forms 7, `max-eq`. Strings are token lists (`str : nats -> scon`): `^` is `nats-append`,
`Int.toString n` is `[n]`, `print` returns `{}` (output is unobservable).

### 1.4 Fresh names, state, the conventions (quoted)
Type names are LF parameters: a declaration elaborates to the book's `(T)E` (the Sig object,
reused: `sig/new : (tyname -> sig) -> sig`); "t notin T of C" is scoping, "tynames tau subset T
of C" (rule 4) is the impossibility of the result depending on a parameter bound inside:
```
% (17)
r17 : el-dec C (d/datatype DB) S <- el-dt C DB te/nil DB S.
el-dt/new : el-dt C (db/cons TVS TC CB DB') TE0 DB (sig/new S)
             <- ({t:tyname} el-dt C DB' (te/cons TC (tystr/ (tname t) ve/nil) TE0) DB (S t)).
el-dt/body : el-dt C db/nil TE0 DB (sig/body (env/ se/nil TE VE))
             <- ctx-plus-te C TE0 C' <- el-datbind C' DB VE TE <- max-eq TE.
% (4)  tau, bound outside the {t}, cannot mention t:  P2b has 0 solutions
el-let/new : el-let C (sig/new S) X T <- ({t:tyname} el-let C (S t) X T).
```
The cost: every rule that uses the result of a `dec`/`strdec`/`strexp`/`sigexp` must open the
package under a Pi (el-let, el-dec-seq, sig-plus-env, el-strdec-seq, sig-match, functor-app,
mk-funsig, el-spec-seq: 8 helper relations, 16 clauses), and `T of C` disappears from C.
The counter alternative (tynames as nats, `T of C` explicit, `tynames tau subset T` as a
relation) is NOT executable in Twelf: a traversal of tau instantiates its unification variables
(there is no `var` test), so the check in rule 4 would guess types. Dynamic names must escape
(into the state, into values), so they are nats with the least-unused reading:
```
% (99)  a notin Dom(mem of s'') is fresh-addr: the least address not in the memory
r99 : ev-exp S E (e/app X AE) (ok (addr A)) (st/ (mem/cons A W M) EN)
       <- ev-exp S E X (ok ref-v) S' <- ev-atexp S' E AE (ok W) (st/ M EN) <- fresh-addr M A.
% (130) en notin ens of s;  s' = s + {en}
r130 : ev-exbind (st/ M EN) E (eb/cons V TYO EB) (dve/cons V (exn0 N) e VE) S''
        <- fresh-en EN N <- ev-exbind (st/ M (ens/cons N EN)) E EB VE S''.
% (102) with the state convention expanded (S S' S'' S''') and Rec VE
r102 : ev-exp S E (e/app X AE) (ok V') S'''
        <- ev-exp S E X (ok (clos M E' VE)) S' <- ev-atexp S' E AE (ok W) S''
        <- rec-ve VE VE VE' <- dplus-env-ve E' VE' E'' <- ev-match S'' E'' W M (mok V') S'''.
% the exception convention for 102's third premise (shared with 103):
x102-3 : ev-exp S E (e/app X AE) (pk P) S'''
        <- ev-exp S E X (ok (clos M E' VE)) S' <- ev-atexp S' E AE (ok W) S''
        <- rec-ve VE VE VE' <- dplus-env-ve E' VE' E'' <- ev-match S'' E'' W M (mpk P) S'''.
```
Reading the state convention off these: +2 arguments per judgement, +1 variable per premise,
and the packet clauses repeat the premises before the failing one verbatim.

### 1.5 Rules 15 and 54 as LaTeX, from the clauses (hand-made; Twelf has no renderer)
Book (statcor.tex:769-782):
```latex
\frac{U = \mathrm{tyvars}(tyvarseq)\quad C+U \vdash valbind \Rightarrow VE\quad
      VE' = \mathrm{Clos}_{C,valbind}VE\quad U \cap \mathrm{tyvars}\,VE' = \emptyset}
     {C \vdash \mathtt{val}\ tyvarseq\ valbind \Rightarrow VE'\ \mathrm{in\ Env}}
```
From `r15`/`clos-val` (one explicit tyvar shown; the Pi is the book's U, gen-ve is Clos):
```latex
\frac{valbind\ \text{non-expansive}\quad
      \{a{:}typ\}\ \ C + \{\alpha \mapsto a\} \vdash valbind \Rightarrow VE(a)\quad
      VE' = \text{gen-ve}(\lambda a.\,VE(a))}
     {C \vdash \mathtt{val}\ \alpha\ valbind \Rightarrow (\,)\,(VE'\ \mathrm{in\ Env})}
\qquad
\frac{valbind\ \text{expansive}\quad \{a{:}typ\}\ \ C + \{\alpha \mapsto a\} \vdash valbind \Rightarrow VE'}
     {C \vdash \mathtt{val}\ \alpha\ valbind \Rightarrow (\,)\,(VE'\ \mathrm{in\ Env})}
```
(the second rule's $VE'$ is bound outside the $\{a\}$: that is $U \cap \mathrm{tyvars}\,VE' =
\emptyset$; `tyvars tau \ tyvars C` over unification variables has no rendering because it has
no clause: Twelf cannot test whether a type is still a variable).

Book (statmod.tex:519-529):
```latex
\frac{B \vdash strexp \Rightarrow E\quad B(funid) \geq (E'',(T')E'),\ E \succ E''\quad
      (\mathrm{tynames}\,E \cup T\ \mathrm{of}\ B)\cap T' = \emptyset}
     {B \vdash funid\,(\,strexp\,) \Rightarrow E'}
```
From `r54`/`functor-app`/`funsig-inst` (the argument arrives as $(T)E$ and is opened; $\Phi$'s
bound names become unification variables $\vec t$; the result stays packaged):
```latex
\frac{B(funid) = \Phi\quad B \vdash strexp \Rightarrow (T)E\quad
      \{\vec t{:}tyname\}\ \ \Phi \geq (E''[\vec t],\ (T')E'[\vec t])\quad E \succ E''[\vec t]}
     {B \vdash funid\,(\,strexp\,) \Rightarrow (T)(T')E'[\vec t]}
```
The side condition has no counterpart: $T'$ is bound in the result, so it is fresh for whoever
opens it.

### 1.6 Did it run
Yes, all of it. Commands (`tools/p2-run/run-twelf.sh`):
```
printf 'set chatter 3\nConfig.read sources.cfg\nConfig.load\nquit\n' | twelf-server > twelf.log
# sources.cfg = ../../specimens/N-P2-twelf.elf, twelf-tests.elf ; twelf-server exits 0 even on
# %% ABORT %%, so the script greps:  18 x "Solution 1", 4 x "%% OK %%", 0 x ABORT/Error.
```
Output heads (nats collapsed): `el-exp c0 p1 T => T = cons typs/nil int-t`; `ev-exp s0 e0 p1 R
S => R = ok (sv (int 4)), S = s0`; P2 `int / ok (sv (int 5))`; P2b `%query 0 * el-exp c0 p2b T`
passed (no derivation); P3 `R = ok (sv (int 7)), S = st/ mem/nil (ens/cons 3 ens/nil)`; P3b
`R = pk (exn0 3)`; P4 `R = ok (sv (int 1)), S = st/ (mem/cons 0 (sv (int 1)) (mem/cons 0 (sv
(int 0)) mem/nil)) ens/nil` (the update conses, first match wins); P5 `T = rec (row/cons 1 int
(row/cons 2 bool row/nil))`, `R = ok (rv (1 |-> 3, 2 |-> con0 true))`; P5b `%query 0 *` passed:
no derivation; P6 `int / ok (sv (int 2))`; P7 `FE = fenv/cons F (fs/body {x |-> int} (sig/body
{y |-> int}))`, `test-F S => S = sig/body {y |-> int}`; P7b `test-G S => S = sig/new ([t:tyname]
sig/body (env/ se/nil {u |-> (tname t, {C |-> int -> t})} {y |-> t, C |-> ...}))` (the generated
name is bound in the answer; a second application gives a second binder); P7c `{x |-> int}`;
P7d `R = eok (denv/ dse/nil dte/nil {y |-> sv (int 4)})`. Wall time ~25 s for the suite.

Failures on the way and what changed: (1) `%name tyname t` needs an uppercase name; (2) Twelf
requires every family declared before use (16 helper declarations moved up, twice, after a
script dropped one inside a multi-line comment); (3) modes cascade: a `%mode` on `ev-exp` forced
modes on 50 auxiliaries, in call order, with joint declarations for the two mutually recursive
pairs; (4) clause names may not contain `.` (`x92.1` -> `x92-1`); (5) `int` was declared twice
(the scon constructor and the interface type; renamed `intf`); (6) the P5 dynamic run found no
clause for `p/typed`: the dynamic semantics is defined on the reduced syntax of 6.1 (added
`r6-1`); (7) two parenthesis mismatches in the hand-written basis and test terms.

### 1.7 The headroom rules in Twelf
H-lazy (Launchbury's suspension in the state). New: `memval : type. mv : val -> memval. thunk :
exp -> denv -> memval.` and `mem/cons : nat -> memval -> mem -> mem`; `susp-t : tyname`;
```
r-delay : ev-exp S E (e/delay X) (ok (addr A)) (st/ (mem/cons A (thunk X E) M) EN)
            <- st-mem S M ... <- fresh-addr M A.
r-force : ev-exp S E (e/force X) (ok V) (st/ (mem/cons A (mv V) M') EN')
            <- ev-exp S E X (ok (addr A)) (st/ M EN) <- mem-lookup M A (thunk X' E')
            <- ev-exp (st/ M EN) E' X' (ok V) (st/ M' EN').
r-force-v : ev-exp S E (e/force X) (ok V) S' <- ev-exp S E X (ok (addr A)) S' <- mem-lookup-st S' A (mv V).
x-force-1 : ev-exp S E (e/force X) (pk P) S' <- ev-exp S E X (pk P) S'.
x-force-2 : ev-exp S E (e/force X) (pk P) S'' <- ev-exp S E X (ok (addr A)) S' <- ... (thunk X' E') <- ev-exp S' E' X' (pk P) S''.
st-delay : el-exp C (e/delay X) (cons (typs/cons T typs/nil) susp-t) <- el-exp C X T.
st-force : el-exp C (e/force X) T <- el-exp C X (cons (typs/cons T typs/nil) susp-t).
```
Cost outside the new rules: the memory's element type changes, so 17 clauses that build or read
`mem/cons` change (r99, r100, r148, `mem-lookup` x2, `mem-max` x2, `fresh-addr`, plus every
`mem/cons` in the test terms); 2 exception-convention clauses for the new rule (the forcing
premise can raise, and its state must be the one at the raise); `val-eq`/`val-neq` gain nothing
(addresses already compare). ~9 lines of new rule text, ~20 touched.

H-applicative (F(A) twice gives equal t). Twelf's package names cannot be "the same" twice: they
are bound. The applicative rule needs a name *function*: `tyname` gains `fapp : nat -> typs ->
tyname` (funid and the argument's names), and the result package is opened with those names
instead of kept bound: `functor-app-appl PHI (sig/body E) (sig/body E') <- funsig-inst PHI E''
(sig/new ([t] S t)) <- tynames-env E TS <- enrich E E'' <- S (fapp FID TS) = sig/body E'` --
written as an `open-with` relation over `sig/new` (3 clauses) plus `tynames-env` (a traversal of
E: 8 clauses, ground after elaboration). The spec `functor funid : funsigexp` makes signatures
carry a functor environment: `env/ : se -> te -> ve -> env` becomes 4-ary, which touches all 33
`env/` constructions in the file, `plus-env`, `enrich`, `realise`, `cutdown` and `Inter`; one
alternative rule r54a (7 lines) + the opening relation (3) + `tynames-env` (8) = 18 new lines,
~45 touched.

H-effect (`C |- exp => tau ! eps`). `arrow : typ -> eff -> typ -> typ`; `eff ::= eff/nil |
eff/exn : eff -> eff | eff/ref : eff -> eff` with the row tail a variable; rule 8 becomes
`r8 : el-exp C (e/app X AE) T EPS <- el-exp C X (arrow T' E1 T) E2 <- el-atexp C AE T' E3 <-
eff-union E1 E2 E12 <- eff-union E12 E3 EPS`. In LF `eff-union` of open rows cannot be deferred:
it must guess the tail (there are no constraints), so union is only sound on closed rows; Clos
over rho needs a second binder `all-eff : (eff -> tysc) -> tysc` and a second `gen-ve`, and
again only for explicit effect variables. Cost: all 20 clauses of the expression judgements
(el-exp, el-atexp, el-exprow, el-match, el-mrule, el-valbind) gain an output; 21 uses of `arrow`
change arity (12 in the basis); `inst`, `gen-sc`, `gen-ve`, `apply-tyfcn`, `enrich-ve` handle
the second binder (+6 clauses); `eff-union` 6 clauses. ~15 new lines, ~50 touched.

---------------------------------------------------------------------------------------------------
## 2. Makam (`N-P2-makam.makam`, 914 lines)

### 2.1 Lines per rule
84 rule blocks (the six application rules 97-103 are one block, as are 104-106, 109-111,
112/113, 133/134, 136/137: Makam's dispatch clauses are shared), 236 lines; the book's 88 rules
take 200 (44 of them one line).

| rule | lines | rule | lines | rule | lines | rule | lines |
|---|---|---|---|---|---|---|---|
| 1-3, 5, 7-8, 10-12 | 1 each | 4 | 3 | 6 | 2 | 13 | 1 (`map`) |
| 14 | 3 | 15 | 13 (clos_val x4 + decl + rule) | 17 | 10 (skeleton 4) | 20, 23, 24 | 1 each |
| 25 | 2 | 26 | 5 | 28 | 14 (clos_cb 3) | 29, 30 | 4 each |
| 32-37, 40-42, 44-47 | 1 each (46: `map`) | 38/39 | 3 | 43 | 5 | 90, 91, 92, 93, 94, 96 | 1 each |
| 95 | 3 | 97-103 | 22 (one rule + `apply_rule` 6 + `match_result` 3) | 104-106 | 8 | 107, 108 | 1 each |
| 109-111 | 8 (`match_cont` 4) | 112/113 | 6 | 114, 116, 119, 122 | 1 each | 123 | 2 |
| 124/125 | 6 (`valbind_cont`) | 126 | 1 | 128, 129, 130 | 2 each | 132-139 | 1-2 each |
| 140-142 | 11 | 143-147 | 1-3 | 148 | 2 | 149 | 1 |
| 50, 52 | 1 each | 54 | 7 | 86 | 11 | 150, 154 | 1, 3 |

### 2.2 Annotations beyond the book
- No modes (Makam has none); determinism comes from clause heads and from 27 `not(...)` and 5
  `if ... then ... else` (all in auxiliaries: lookups' apartness, `tynames_typ`'s unification-
  variable guard, `max_stamp`, `diff`, `realise_tyname`).
- Clause order IS load-bearing in three places: (a) `tynames_typ T [] :- refl.isunif T` must
  precede the structural clauses or an open type is guessed to be `tarrow`; (b) `clos_val`'s
  non-expansive clause before the expansive one (both apply when `nexp_vb` holds; the second is
  guarded by `not(nexp_vb ...)` so order is in fact not load-bearing, but the negation is);
  (c) `then_ (ok X) ...` before `then_ (pk P) ...` is not, they are disjoint.
- Explicit arguments: s, s' on 13 judgements; ONE polymorphic result family `res A` (ok | pk) --
  Makam's polymorphism absorbs the book's v/p, E/p, VE/p, r/p unions, except FAIL (`mres`,
  `pres`).
- The exception convention is the combinator `then_` (2 clauses), used 18 times; every rule with
  two or more judgement premises is written in continuation style, which is the book's rule
  turned inside out: `ev_dec S E D RE S', then_ RE S' (fun e' s res s'' => {prop| dplus_env E e'
  E'', ev_exp s E'' X res s'' |}) R S''`. Zero extra clauses per rule; but 22 lambda bodies had
  to be `{prop| ... |}` blocks with `[locals]` (a conjunction in a lambda parses as a tuple).
- Extra premises: `valbind_pats` (26), the skeleton (17), `tynames_typ TAU TS, subset TS T`
  in rule 4, `tynames_ve VE TS, subset TS T` in 14 and 26 (the book's side conditions, executable
  only because `refl.isunif` lets a still-open type be skipped: i.e. the check is as strong as
  the premise order makes it, and would miss a name that flows into tau later).
- Reading choices: type names are stamps `tn Name K` and fresh = max stamp + 1 (the counter
  reading of 17.fresh), likewise addresses and exception names; `pi`-bound names were not used
  because a name bound by `(x:tyname -> ...)` cannot escape into E or s.
- The unification-variable reflection: `refl.getunif`, `refl.absunif`, `refl.sameunif`,
  `refl.isunif` (7 uses), `refl.isnvar` (3): these are the "modes" of Makam, meta-level tests
  the book never writes.

### 2.3 Built-ins
Standard library predicates used: `eq` (65), `map` (23), `append` (32), `plus` (8), `lessthan`
(5), `tostring` (4), `mult` (2), `string.concat` (2), `print_string` (2), `contains` (2),
`length`, `concat`, `reverse`, `once`, `not`, `if/then/else`, and the reflection predicates
above. 117 predicates in the file: 22 judgements, 95 auxiliary (environment operations 30,
tynames 9, realisation 6, enrichment 3, `then_`, `apply_rule`, `match_result`, `handle_result`,
`match_cont`, `mrule_result`, `valbind_cont`, `patrow_cont`, `patrow_join`, `cutdown`/`cut_ve`,
`rec_ve`, the Clos family 13 (`unifs_*` 7, `add_unif`, `member_unif`, `tyvars_ctx`,
`generalisable`, `pick_free`, `clos_typ`, `clos_ve`, `clos_ve_param`), non-expansiveness 5,
derived forms 7, `apply_basval` (13 clauses)). `val_neq`, `not_con1`, `not_exn1` are one line
each by negation (Twelf needed 16 clauses).

### 2.4 Fresh names, state, the conventions (quoted)
```
(* (17): t notin T of C is the next stamp; C (+) TE adds TE0's names to T of C *)
el_dec (ctx T U E0) (d_datatype DB) (env [] TE VE) :-
  datbind_skel T DB TE0, ctx_plus_te (ctx T U E0) TE0 C', el_datbind C' DB VE TE, max_eq TE.
datbind_skel T (datbind ((TVS, tycon N, CB) :: DB)) ((tycon N, tystr (tname TN) []) :: TE0) :-
  fresh_tyname T N TN, datbind_skel (TN :: T) (datbind DB) TE0.
(* (99)-(103) share their first two premises; the state is threaded through then_: *)
ev_exp S E (e_app X AE) R S''' :-
  ev_exp S E X RF S', then_ RF S' (fun f s res s''' => {prop| [RA S2] ev_atexp s E AE RA S2,
                                                       then_ RA S2 (apply_rule f) res s''' |}) R S'''.
apply_rule ref_v W (st M EN) (ok (addr A)) (st ((A, W) :: M) EN) :- fresh_addr M A.    (* 99 *)
apply_rule (clos M E' VE) W S R S' :-                                                   (* 102, 103 *)
  rec_ve VE VE VE', dplus_env_ve E' VE' E'', ev_match S E'' W M RM S', match_result RM R.
match_result (mok V) (ok V).  match_result (mpk P) (pk P).  match_result mfail (pk (exn0 1)).
(* (130) *)
ev_exbind (st M ENS) E (exbind ((V, _) :: EB)) ((V, exn0 N, e) :: VE) S'' :-
  fresh_en ENS N, ev_exbind (st M (N :: ENS)) E (exbind EB) VE S''.
```
The convention reads as: a premise is `P R S'` followed by `then_ R S' (fun x s res s'' =>
rest) R' S''`; the packet case is never written, `then_`'s second clause is it. The price is
that the rule's conclusion variables (`R`, `S'''`) are passed into the continuation as `res`,
`s'''`, and that `apply_rule` splits the book's six rules on the shape of the function value.

### 2.5 Rules 15 and 54 as LaTeX, from the clauses (hand-made; Makam has no renderer)
From `clos_val`/`clos_ve`/`clos_typ` (this one IS the book's Clos: unification variables of VE
not among `tyvars C` are abstracted by `refl.absunif` and bound by `all`):
```latex
\frac{\{\vec a{:}typ\}\ \ C + \{\vec\alpha \mapsto \vec a\} \vdash valbind \Rightarrow VE(\vec a)\quad
      valbind\ \text{non-expansive}\quad
      VE' = \text{clos\_ve}_C(\lambda\vec a.\,VE(\vec a))\ \text{where}\
      \text{clos\_ve}_C\,\tau = \forall \vec X.\tau,\ \vec X = \text{unifs}(\tau)\setminus\text{tyvars}\,C}
     {C \vdash \mathtt{val}\ \vec\alpha\ valbind \Rightarrow VE'\ \mathrm{in\ Env}}
```
From rule 54's clause (stamps for names; the renaming of $T'$ and the realisation $\varphi$ of
$T$ by unification variables are `funsig_inst`):
```latex
\frac{B(funid) = \Phi\quad B \vdash strexp \Rightarrow E\quad
      T_1 = \mathrm{tynames}\,E \cup T\ \mathrm{of}\ B\quad
      \Phi \geq_{T_1} (E'', (T')E')\ \ (\varphi(T) := \vec X,\ T' := \text{fresh stamps} \notin T_1)\quad
      E \succ E''}
     {B \vdash funid\,(\,strexp\,) \Rightarrow E'}
```

### 2.6 Did it run
Yes (`tools/p2-run/run-makam.sh`: `makam makam-tests.makam > makam.log`, the test file starts
with `%use "../../specimens/N-P2-makam"`; 19 x `Yes`, 1 x `Impossible` (P2b), 0 errors; ~40 s).
Output heads: P1 `T := tcons [] (tn "int" 0)`, `R := ok (sv (int 4)), S' := st [] []`; P3 `R :=
ok (sv (int 7)), S' := st [] [3]`; P3b `R := pk (exn0 3)`; P4 `R := ok (sv (int 1)), S' := st [(1,
sv (int 1)), (1, sv (int 0))] []`; P5 and P5b `T := trec [(lab "1", int), (lab "2", bool)]` --
P5b is the one the other two dialects cannot do; P6 `ok (sv (int 2))`; P7 `E := env [] [] [(vid
"y", mono int, v)]`; P7b `E1` names the datatype `tn "u" 6`, `E2` (second application) `tn "u"
7`; P7c `{x |-> int}`; P7d `R := ok (denv [] [] [(vid "y", sv (int 4), v)])`.

Failures on the way: (1) Makam has no term definitions (`t_int = tcons ...` is a parse error):
the basis constants became literal terms and `c0`, `e0`, ... became predicates; (2) declaration
before use, as in Twelf (a script moved 39 declarations, once into a comment); (3) a conjunction
inside `fun x => (...)` is a tuple: 22 bodies rewritten as `{prop| ... |}`, and the variables a
`map`-lambda must not share across iterations needed `[L T T']` locals (silently wrong before:
`realise_typ` on a row with two fields); (4) `pfun (_, X)` does not parse, named variables do;
(5) `snd`/`fst` used as functions where Makam wants destructuring; (6) a continuation with two
parameters where `then_` needs four; (7) `s''` free in a prop block is an unknown constant, not
a variable; (8) the first `occurs_in X C` (absunif + `eq_nounif` over the whole context) did
not return within 5 minutes on P5b, and three overlapping test runs were writing one log; it was
replaced by the `unifs_*` traversal of `tyvars C` guarded by `refl.isunif`, after which P5b
takes under 3 s.

### 2.7 The headroom rules in Makam
H-lazy: `memval : type. mv : val -> memval. thunk : exp -> denv -> memval.`, `st : list (int *
memval) -> list int -> state`.
```
ev_exp S E (e_delay X) (ok (addr A)) (st ((A, thunk X E) :: M) EN) :- eq S (st M EN), fresh_addr M A.
ev_exp S E (e_force X) R S'' :- ev_exp S E X RA S',
  then_ RA S' (fun a s res s'' => {prop| [M EN MV] eq s (st M EN), mem_lookup M a MV, force_cell MV a s res s'' |}) R S''.
force_cell (mv V) _ S (ok V) S.
force_cell (thunk X' E') A (st M EN) R S'' :- ev_exp (st M EN) E' X' RV S',
  then_ RV S' (fun v s res s'' => {prop| [M' EN'] eq s (st M' EN'), eq res (ok v), eq s'' (st ((A, mv v) :: M') EN') |}) R S''.
el_exp C (e_delay X) (tcons [T] (tn "susp" 6)) :- el_exp C X T.
el_exp C (e_force X) T :- el_exp C X (tcons [T] (tn "susp" 6)).
```
The exception convention under forcing is one more `then_`; the memory's element type changes
in `apply_rule` 99/100, `pm_pat` 148, `mem_lookup`, `fresh_addr` (5 clauses) and `s0`. 9 new
lines, ~7 touched.

H-applicative: names are stamps, so "the same name for the same argument" is a stamp computed
from the argument: `tn_app : funid -> list tyname -> int -> tyname`, and the alternative rule
replaces `fresh_tynames T1 TB' TN'` in `funsig_inst` by `map (fun t t' => eq t' (tn_app FID
TS t)) TB' TN'` where `TS = tynames_env E` (already a predicate here): one alternative rule (7
lines, a copy of 54 with `funsig_inst_app`) and 4 lines for it. `functor funid : funsigexp` as a
spec: `env` gains a fourth component `list (funid * funsig)`, touching the 9 `env ...`
constructions, `plus_env`, `enrich`, `realise_env`, `tynames_env`, `basis_plus_*` (~15
clauses), and `sig` must bind names over a FunSig too (`realise_*` +2). ~12 new, ~25 touched.

H-effect: `tarrow : typ -> eff -> typ -> typ`, `eff : type. erow : list string -> eff -> eff.
enil : eff.` (an open row has a unification variable tail); rule 8: `el_exp C (e_app X AE) T EPS
:- el_exp C X (tarrow T' E1 T) E2, el_atexp C AE T' E3, eff_union [E1, E2, E3] EPS`. Row
unification is not built in: `eff_union` must be written with `refl.isunif` on tails and is
sound only when tails are known at that point (the same deferral weakness as `tynames_typ`);
ELPI would do it with a CHR constraint. `clos_typ` generalises effect variables by the same
`unifs_*`/`absunif` machinery once `unifs_typ` descends into rows (+3 clauses), and `tysc` gets
`alle : (eff -> tysc) -> tysc` (+1), `inst`/`gen_sc`/`realise_sc`/`tynames_sc` +1 each. Cost:
25 expression-judgement clauses gain an argument, 27 `tarrow` uses gain one, `eff_union` ~8
lines. ~12 new, ~60 touched.

---------------------------------------------------------------------------------------------------
## 3. alpha-Prolog (`N-P2-aprolog.apl`, 919 lines)

### 3.1 Lines per rule
95 rule blocks, 229 lines; the book's 88 take 196 (45 of them one line).

| rule | lines | rule | lines | rule | lines | rule | lines |
|---|---|---|---|---|---|---|---|
| 1-3, 5, 7-8, 10-12 | 1 each | 4 | 2 | 6 | 2 | 13 | 3 |
| 14 | 2 | 15 | 11 (clos_val 5, rule, decl) | 17 | 7 | 20, 23, 24 | 1 each |
| 25 | 2 | 26 | 4 | 28 | 12 | 29, 30 | 4 each |
| 32-37, 40-42, 44-45 | 1 each | 38/39 | 3 | 43 | 5 | 46 | 3 |
| 47 | 5 (with the derived-form hooks) | 90, 91, 94, 96 | 1 each | 92, 93 | 2 each | 95 | 4 |
| 97 | 3 | 98 | 1 | 99 | 2 | 100, 101 | 1 each |
| 102 | 7 | 104 | 1 | 105 | 2 | 106 | 1 |
| 107 | 2 | 108 | 1 | 109 | 2 | 110, 111, 113 | 1 each |
| 112 | 2 | 114 | 5 (with `strip_tvb`) | 116, 119, 122 | 1 each | 123 | 3 |
| 124 | 4 | 125 | 1 | 126 | 2 | 128 | 5 (with `strip_cbb`) |
| 129, 130 | 2, 3 | 132-139 | 1-2 | 140-142 | 6 | 143-147 | 1-3 |
| 148 | 2 | 149 | 6 (with the dynamic hooks) | 50, 52 | 1 each | 54 | 7 |
| 86 | 11 | 150 | 1 | 154 | 3 | | |

### 3.2 Annotations beyond the book
- No modes. Determinism by heads, 22 `not(...)` (lookups' apartness on string identifiers,
  `val_neq`, `not_con1`, `not_exn1`, `rec_ve`, `remove_all`, `clos_val`'s expansive case) and
  1 cut: `subst_ty(a\T, X, T) :- a # T, !.` -- the only place where clause order is
  load-bearing: a logic variable inside a type scheme must be left alone (the freshness clause,
  which suspends `a # Y` as a constraint), not guessed to be `tvar(a)` by the next clause.
- Explicit arguments: s, s' on 13 judgements; six result types (no polymorphism in sums: `res`,
  `eres`, `vres`, `rres`, `mres`, `pres`), as in Twelf.
- The exception convention: 24 extra clauses `(n.k)` + 4 absorbed; written out because
  alpha-Prolog has no higher-order predicates (an if-then-else `(RE = epk(P) -> ... | ...)`
  would be the first-order combinator, at the price of a commit).
- Freshness: 24 `#` tests; 5 of them are the book's "notin": `t # C` (17), `t # B` (69),
  `a # M` (99), `en # ENS` (130), `a # VE'` (15's expansive case); the others are apartness of
  bound type variables in substitution and realisation. A name that occurs only in a clause head
  is a NEW name for every use of the clause: that is how 17, 69, 99, 130 and `fresh_names` (54)
  generate (5 clauses). `t # tau` for an open tau is a suspended constraint: rule 4's side
  condition is deferred by the engine (P2b fails when tau becomes `tcons([], t)`), which neither
  Twelf nor Makam can do.
- Binding in the syntax: `val tyvarseq valbind` is `d_val(tvb1(a\tvb0(valbind)))` and
  `tyvarseq tycon = conbind` is `(cbb1(a\cbb0(conbind)), tycon)`: a name can only be received by
  a clause in a BINDING position (`clos_val(ctx(T, U, E), tvb1(a\TB), VE')`), never as a free
  name in the head (that would be a new name) nor as a variable binder (`all(A\S)` is a type
  error). This is the book's 4.6 ("tyvarseq binds type variables") made syntactic.
- Identifiers are strings, not names, for the same reason: `ve0` could not mention `"+"` or
  `"true"` as names (a name in `ve0`'s head would be fresh per use and never match the program's).
  Apartness in lookups is therefore `not(X = Y)` rather than `X # Y`.
- Extra premises: `valbind_pats` (26), the skeleton (17), `strip_tvb`/`strip_cbb` in 114/128 (the
  reduced syntax of 6.1), `fresh_for(TS, T)` in 4 and 54.

### 3.3 Built-ins
`=` (nominal unification up to alpha, 361 clauses rely on it), `#`, `not`, `is` with `+ - *`
(49 goals, mostly in the test terms' labels and arithmetic), `<`, `!`, `List.append`,
`List.mem`, `List.reverse`. No string operations exist in the prelude (`^`, `Int.to_string`
are unknown), so strings are token lists as in Twelf (`scstr : [int] -> scon`). 148 predicates:
37 judgements, 111 auxiliary (environment operations 30, substitution 7 (`subst_ty/row/tys/sc/
fcn`, `inst`, `gen_sc`), tynames/freshness 7, realisation 9, enrichment 5, `cutdown` 4,
`rec_ve`, `mem_lookup`, value tests 3, `apply_basval` (13 clauses), non-expansiveness 7,
derived forms 7, the `strip_*` pair, `unknowns`/`fresh_names`/`names_of`).

### 3.4 Fresh names, state, the conventions (quoted)
```
(* (17): t is new -- it occurs only in this head -- and  t # C  is the book's side condition *)
el_dec(C, d_datatype(DB), env([], TE, VE)) :- datbind_skel(C, DB, TE0), ctx_plus_te(C, TE0, C'), el_datbind(C', DB, VE, TE), max_eq(TE).
datbind_skel(C, datbind([(CBB, TC)|DB]), [(TC, tystr(tname(tn_new(t)), []))|TE0]) :- t # C, datbind_skel(C, datbind(DB), TE0).
(* (4): every name dec generated must be fresh for tau; a # Y on an open Y suspends *)
el_atexp(C, ae_let(D, X), T) :- el_dec(C, D, E), ctx_plus_env(C, E, C'), el_exp(C', X, T), new_tynames(C, E, TS), fresh_for(TS, T).
(* (99): a is new;  a # M  is  a notin Dom(mem of s'') *)
ev_exp(S, E, e_app(X, AE), ok(address(a)), st([(a, W)|M], EN)) :- ev_exp(S, E, X, ok(ref_v), S'), ev_atexp(S', E, AE, ok(W), st(M, EN)), a # M.
(* (130) *)
ev_exbind(st(M, ENS), E, exbind([(X, _)|EB]), [(X, (exn0(exn_new(en)), e))|VE], S'') :- en # ENS, ev_exbind(st(M, [exn_new(en)|ENS]), E, exbind(EB), VE, S'').
(* (102), the state threaded, and the convention's clause for its third premise *)
ev_exp(S, E, e_app(X, AE), ok(V'), S''') :- ev_exp(S, E, X, ok(clos(M, E', VE)), S'), ev_atexp(S', E, AE, ok(W), S''),
  rec_ve(VE, VE, VE'), dplus_env_ve(E', VE', E''), ev_match(S'', E'', W, M, mok(V'), S''').
ev_exp(S, E, e_app(X, AE), pk(P), S''') :- ev_exp(S, E, X, ok(clos(M, E', VE)), S'), ev_atexp(S', E, AE, ok(W), S''),
  rec_ve(VE, VE, VE'), dplus_env_ve(E', VE', E''), ev_match(S'', E'', W, M, mpk(P), S''').
```
This is the closest of the three to the book's text for 17/99/130: the side condition is the
side condition, and the freshness of the name is the engine's. The state convention reads as in
Twelf (+2 arguments, a primed variable per premise).

### 3.5 Rules 15 and 54 as LaTeX, from the clauses (hand-made; alpha-Prolog has no renderer)
From `clos_val` (explicit type variables are names bound by the syntax; `clos_ve_name` is
Clos over them; inference variables are not generalised):
```latex
\frac{valbind\ \text{non-expansive}\quad
      C + \{a\} \vdash valbind \Rightarrow VE\quad VE' = \{vid \mapsto (\forall a.\sigma, is) ; VE(vid) = (\sigma, is)\}}
     {C \vdash \mathtt{val}\ a\backslash valbind \Rightarrow VE'\ \mathrm{in\ Env}}
\qquad
\frac{valbind\ \text{expansive}\quad C + \{a\} \vdash valbind \Rightarrow VE'\quad a \mathrel{\#} VE'}
     {C \vdash \mathtt{val}\ a\backslash valbind \Rightarrow VE'\ \mathrm{in\ Env}}
```
From rule 54's clause ($\varphi$ on $T$ by logic variables, $T'$ by new names $\vec t$,
`fresh_for(T', (E, T))` the side condition verbatim):
```latex
\frac{B(funid) = (T)(E_f,(T')E_f')\quad B \vdash strexp \Rightarrow E\quad
      \varphi = \{T \mapsto \vec X\} \cup \{T' \mapsto \vec t\},\ \vec t\ \text{new}\quad
      E \succ \varphi E_f\quad \vec t \mathrel{\#} (E, T\ \mathrm{of}\ B)}
     {B \vdash funid\,(\,strexp\,) \Rightarrow \varphi E_f'}
```

### 3.6 Did it run
Yes (`tools/p2-run/run-aprolog.sh`: `aprolog -q -L ../aprolog-install/lib -L ../../specimens
aprolog-tests.apl > aprolog.log`; the test file does `#use "N-P2-aprolog.apl"`, which is only
found through `-L`; 18 x `Yes`, 2 x `No` (P2b, P5b), 0 errors; ~5 s). Output heads: P1 `T =
tcons([],tn_base("int"))`, `R = ok(sv(scint(4))), S2 = st([],[])`; P3 `R = ok(sv(scint(7))), S2 =
st([],[exn_new(en190)])`; P3b `R = pk(exn0(exn_new(en190)))`; P4 `R = ok(sv(scint(1))), S2 =
st([(a2626,sv(scint(1))),(a2626,sv(scint(0)))],[])`; P5 `T = trec([(1,int),(2,bool)])`, `R =
ok(rv([(1,sv(scint(3))),(2,con0("true"))]))`; P5b `No`; P6 `ok(sv(scint(2)))`; P7 `F = [("F",
funsig([], env([],[],[("x",mono(int),v)]), sig([], env([],[],[("y",mono(int),v)]))))]`, `E =
env([],[],[("y",mono(int),v)])`; P7b `E1` has `tn_new(t2743)`, `E2` has `tn_new(t3970)` (the
functor signature itself binds `tn_new(t476)`); P7c `{x |-> int}`; P7d `R = eok(denv([],[],
[("y",sv(scint(4)),v)]))`.

Failures on the way and what changed: (1) `(+ - *)` in a comment closes the comment; (2) `is`,
`true`, `false`, `int` are reserved or built in (renamed `idstatus`, `"true"`, `scint`); (3)
`tt`/`ff` are not booleans in this build (a two-constructor type instead); (4) `cons`, `nil`,
`concat` clash with `Prelude`/`List`; (5) no string primitives; (6) `#use` takes no absolute
path; (7) the real one: names in clause heads are new per use, so (a) the basis's identifiers
became strings and its type/exception names base constructors (`tn_base "int"`, `exn_base
"Match"`), and (b) `clos_val`'s `[a|TVS]`, `clos_ve_name(a, ...)` and rule 44's `ty_var(a)`
never matched the program's `'a` (P5 static: `No`) until the tyvarseq became a binder in the
syntax (`tvb1(a\...)`, `cbb1(a\...)`) and Clos took an abstraction (`clos_ve_name(a\VE, VE')`);
a variable as binder (`all(A\S)`) is rejected ("variable symbol used as a name"); (8) a `subst_ty`
clause ordered after the structural ones guessed `Y = tvar(a)` for a logic variable in a scheme
(fixed by order + cut); (9) 15 `pred` declarations moved before first use.

### 3.7 The headroom rules in alpha-Prolog
H-lazy: `memval : type. mv : val -> memval. thunk : (exp, denv) -> memval. type mem = [(addr,
memval)].`
```
ev_exp(S, E, e_delay(X), ok(address(a)), st([(a, thunk(X, E))|M], EN)) :- S = st(M, EN), a # M.
ev_exp(S, E, e_force(X), ok(V), S') :- ev_exp(S, E, X, ok(address(A)), S'), S' = st(M, _), mem_lookup(M, A, mv(V)).
ev_exp(S, E, e_force(X), ok(V), st([(A, mv(V))|M'], EN')) :- ev_exp(S, E, X, ok(address(A)), st(M, EN)),
  mem_lookup(M, A, thunk(X', E')), ev_exp(st(M, EN), E', X', ok(V), st(M', EN')).
ev_exp(S, E, e_force(X), pk(P), S') :- ev_exp(S, E, X, pk(P), S').                                   (* force.1 *)
ev_exp(S, E, e_force(X), pk(P), S'') :- ev_exp(S, E, X, ok(address(A)), S'), S' = st(M, _),
  mem_lookup(M, A, thunk(X', E')), ev_exp(S', E', X', pk(P), S'').                                    (* force.2 *)
el_exp(C, e_delay(X), tcons([T], tn_base("susp"))) :- el_exp(C, X, T).
el_exp(C, e_force(X), T) :- el_exp(C, X, tcons([T], tn_base("susp"))).
```
The exception convention costs 2 clauses; the memory's element type touches 99, 100, 148,
`mem_lookup` (4 clauses) and `s0`. 10 new lines, ~5 touched.

H-applicative: a name that is "the same for the same argument" is not a new name, so it cannot
come from a clause head; it must be a term of the argument's names: `tyname` gains `tn_app :
(funid, [tyname]) -> tyname`, and the alternative rule replaces `fresh_names(TB', PHI')` by
`app_names(FID, TN_arg, TB', PHI')` with `TN_arg = tynames_env(E)` (already defined): one
alternative rule (7 lines) + `app_names` (3). The spec `functor funid : funsigexp`: `env` gains
a component, touching the 29 `env(...)` constructions, `plus_env`, `enrich`, `realise_env`,
`tynames_env`; `sig`'s bound names must then also range over the FunSig (`realise_*` +2).
~12 new, ~40 touched.

H-effect: `tarrow : (tp, eff, tp) -> tp`, effects as rows with a tail variable: `eff : type.
erow : ([string], eff) -> eff. enil : eff.`; rule 8 `el_exp(C, e_app(X, AE), T, EPS) :- el_exp(C,
X, tarrow(T', E1, T), E2), el_atexp(C, AE, T', E3), eff_union([E1, E2, E3], EPS)`. No row
unification: `eff_union` on open tails must guess (no `var` test, no constraints on structure;
only names have suspended constraints), so it is sound only for closed effects; Clos over an
effect variable works exactly as for type variables IF the effect variable is a name bound by
the syntax (`alle : ev\tysc -> tysc`, +1 constructor, `subst_sc`/`inst`/`gen_sc` +3 clauses),
and not at all for inference variables. Cost: 21 expression-judgement clause heads gain an
argument, 27 `tarrow` uses gain one, `eff_union` ~8 lines. ~12 new, ~55 touched.

---------------------------------------------------------------------------------------------------
## 4. HOAS for program variables: what it would change
All three specimens bind vids by environments, as the book does. A HOAS encoding (Twelf `fn :
(exp -> exp) -> exp`, Makam `bindone`, alpha-Prolog `fn : vid\exp -> exp`) would: remove VE from
the pattern judgements' outputs and from `C + VE` (rules 14, 25/26, 34, 43, 112, 124, 135, 149
change shape: a pattern becomes a binder over its variables, and `E, v |- pat => VE` becomes a
substitution), remove rules 2/91's lookup (a hypothesis `of x tau` / substitution instead),
make 26 and 102/126 (Rec VE) a fixpoint on terms (`fix`) rather than an environment operation,
and make 6.6's "finite semantic objects" argument moot. The numbering would keep 1-47 and
90-149 but 12 rules would no longer have the book's shape, and the Modules rules (lookup of
`longvid` through SE, `E |> I`, `Inter`) do not survive HOAS at all: structures are environments
in the book, and that is the part a HOAS encoding cannot imitate without re-adding names.

## 5. Closing: what P2 gives the Definition for free, and where it leaks

Twelf (10 lines). For free: the inference rules ARE the clauses (52 of 88 are one line), search
finds derivations and prints them (`%solve` gives the proof term), unification is the book's
"for some tau" (rule 2, 34), and Pi-binding gives generativity and non-escape (rules 4, 17, 54,
86) with no side condition at all -- P2b fails by scoping. Leaks: no negation, so the complement
of every side condition is spelled out (`expansive`, `val-neq`, `nat-neq`: ~45 clauses) or the
clause order would carry it; `%mode` cannot describe type inference (the static semantics has
no modes, the dynamic one has 63 declarations in call order); the exception convention is 18
written clauses; Clos over inference variables does not exist (no `var`), so let-polymorphism
without `val 'a` is not derived (P5b: 0 solutions); the recursive C (+) TE and C + VE need a
pre-pass; and everything from naturals up is clauses (104 auxiliary families).

Makam (10 lines). For free: HOAS binders for schemes and type functions, polymorphic lists
and one `res A`, the standard library's `map`/`append`, `if`, `not`, and the reflection
predicates that make the book's Clos executable: `tyvars tau \ tyvars C` over unification
variables (P5b: int * bool), the only dialect that derives it. Leaks: `refl.isunif` is a mode
written as a test, and `tynames tau subset T` is only as strong as premise order (an open tau
has "no names yet"); fresh names are counters, because a `pi`-bound name cannot reach E or s;
the exception convention is a combinator, so every rule with two premises is written in
continuation style (the book's shape is lost in 18 places, gained back in 0 extra clauses);
`not` and `if` are negation-as-failure (27 + 5 uses); the first version of Clos did not
terminate in 5 minutes -- performance is part of the text in a reflective dialect.

alpha-Prolog (10 lines). For free: names with freshness: 17, 69, 99, 130 are the book's
sentences (`t # C`, `a # M`, `en # ENS`), the side condition of rule 4 is a deferred constraint
(`t # tau` suspends on an open tau and fails when tau becomes `t`), type schemes bind by name
abstraction and instantiate by a substitution the engine renames, and 4.6's "tyvarseq binds"
becomes the syntax `tvb1(a\...)`. Leaks: there are no global names (a name in a clause head is
new per use), so identifiers are strings and the basis's int/Match are constructors -- the
nominal dialect could not name its own initial basis; a name can only be received through a
binder, which reshapes the syntax of `val` and `datatype`; one cut and one clause order are
load-bearing (`subst_ty`); no higher-order, so the exception convention is 24 clauses; no `var`
test, so Clos over inference variables fails as in Twelf (P5b: No); no strings, no booleans;
and the "names" story for addresses prints as `a2626` -- the least-unused reading is not a
reading here, it is whatever the engine chose.
