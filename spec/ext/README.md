# spec/ext: the extension layers

Each file is a layer over `spec/sml97/core.rs` (and, for applicative
functors, `spec/sml97/modules.rs`): a header `spec NAME extends SML97` and
sections that add to the base, composed by the loader (`docs/spec.md`,
*Layers*; `--layers` prints what each adds and replaces).  The first,
`orpat.rs`, is the or-pattern extension of branch xc2 as a layer (D12's
acceptance test); the other three are the headroom specifications of M2,
written in the H1 surface language from `H-rules-H1.md` and kept as
measurements.  They all load in `--check-spec` mode with no loader
warnings (`make check-spec` holds each to that over the sml97 files):

    bin/runespec spec/sml97/core.rs spec/ext/orpat.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/ext/lazy.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/ext/applicative.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/ext/effects.rs --check-spec

| file | rules | the measurement |
|---|---|---|
| `orpat.rs` | O1 O2 (static), O3-O7 (dynamic) | a grammar production, a phrase class, seven rules and two readings, nothing of the book's file changed |
| `lazy.rs` | L1 L2 (static), L3 L4 L5 (dynamic) | the state as an explicit object with a `fresh` premise is what laziness needs; the conventions compose |
| `applicative.rs` | 54a (replaces 54 in intent: a new label, not `rule 54 replaces`), 86a, S1 | adding an Env component is the expensive part; the rule change is one rule |
| `effects.rs` | 8e 11e 12e 14e (replace 8 11 12 14 in intent), 15e (restated) | an accumulating-output convention is the design question; the state convention is the precedent |

## The or-pattern layer and its programs

`orpat.rs` adds `atpat ::= ( pat | orpat )` and `orpat ::= pat < | orpat>`
(xc2's `(p1 | ... | pn)`, n >= 2, right-nested), the static judgement
`C |- orpat => (VE, tau)` with rules O1 and O2 (every alternative elaborates
to the same VE, as finite maps, and the same type), the dynamic judgement
`E, v |- orpat => VE/FAIL` with rules O3-O7 (the first alternative that
matches binds; FAIL when none; O4 and O7 under the tail schema), and the
readings OrPat.order and OrPat.variables (the binding order, the
same-variables check, and the warnings of 4.11 as Rune reports them).

The programs of the extension, `pat.or_alternatives.sml` and
`pat.or_warnings.sml` with their `.expected`, `.cwarn` and `.cargs`
(`--or-patterns`, the flag of the xc2 branch), are copied from
`/home/ruud/rune-xc2/tests/lang` into `tests/spec/ext/orpat/`.  They are
not `tests/lang` programs on this branch, whose parser rejects a bar in a
pattern, so the oracle cannot run them yet: M6's reference parser, generated
from the grammar with this layer's productions, is where
`pat.or_alternatives` passes under the layer and fails without it (the
roadmap's M4 note, "Found at M3").  Until then the layer is composed and
checked only.

## What else must change, re-counted from the files

Counts are of the file's own sections (a `rule` item, an `objects` line, a
`define` item, a `grammar` line) and of the existing rules the file names as
edited.

**H-lazy (`lazy.rs`)**
- rules added: 5 (2 static, 3 dynamic); existing rules edited: 0 (rule 148,
  the exception convention and `Rec` are unchanged: a thunk is a value).
- object lines: 3 (`Type tau ::= tau susp`; the new class `Thunk`; `Mem`'s
  codomain gains `Thunk`, the one changed line of Figure 13).
- defines touched: 1 (`susp : TyName`, new); 0 of the Core's.
- grammar lines: 2; premise kinds: 1 (`fresh a`); readings: 1 (L5.exn).
- The SML/NJ `val lazy` / `fun lazy` forms would add 2-3 `derived` lines.

**H-applicative (`applicative.rs`)**
- rules added: 3 (54a, 86a, S1); existing rules replaced: 1 (54); the
  dynamic rule 154 gains a case for applicative closures (no change in
  shape, not written).
- object lines: 3 (`FunSig` gains the tag; `Env` gains the component `FE`;
  the new class `FunEnv FE`).
- defines touched: 1 new (`T' [funid, T]`, the deterministic naming) and
  about 6 existing named in the file (`E1 + E2`, `(+)`, `Inter B`, `E |> I`,
  enrichment `E' < E`, instantiation `Sigma >= E'`), each a case for `FE`.
- rules that destructure Env by components: 0 in the slice (rule 86's
  `{strid |-> E}` is unaffected); in the book's Chapter 5, rules 57-63.
- grammar lines: 2; premise kinds: 1 (`function`); readings: 1 (54a.names).
- Surface: `applicative (T)(E, (T') E')` is a constructor word applied to a
  functor signature; `E' {T' := T''}` a postfix substitution; `T' [funid,
  tynames E]` a postfix index.  The loader accepts the three (see
  `spec/sml97/README.md`); the `functor applicative funid ...` form of
  H-rules is written as a `funbind` alternative, since `functor` belongs to
  `fundec`.

**H-effect (`effects.rs`)**
- rules written: 5 (8e, 11e, 12e, 14e replace 8, 11, 12, 14; 15e restates
  15 unchanged to count the edit to `Clos`).
- judgements replaced: 4 (`C |- atexp/exp/match/mrule => tau ! eps`, a
  second output).
- existing rules that would need `! eps` without the convention: 9 (the
  13 texts of core.rs under the four judgements, rules 1-14 less exprow's
  6, minus the 4 replaced); with `convention effect eps : Effect union
  over premises`: 0 edits.
- object lines: 5 (`Effect`, `EffVar`, `Eff` new; `Type` and `TypeScheme`
  changed).
- defines touched: 2 (`Clos`, instantiation: a second kind of bound
  variable); plus the printer and the LaTeX of arrows.
- conventions: 1 new; `equality` lines: 1 (row unification over effects);
  readings: 1 (15e.close).  The dynamic semantics is untouched.
- Surface: `tau ! eps` as a second output and `tau1 -eps-> tau2` as the
  effect arrow are accepted by the loader.
