# spec/ext: the three headroom specifications

Each file is an ADDITION to `spec/sml97/core.rs` (and, for applicative
functors, `spec/sml97/modules-slice.rs`), written in the H1 surface language
from `H-rules-H1.md`, with a header `spec Ext.<Name> extends SML97` that the
loader accepts and ignores (the layer composer comes at M4).  They parse in
`--check-spec` mode with no loader warnings:

    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/ext/lazy.rs --check-spec
    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/sml97/modules-slice.rs spec/ext/applicative.rs --check-spec
    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/ext/effects.rs --check-spec

| file | rules | the measurement |
|---|---|---|
| `lazy.rs` | L1 L2 (static), L3 L4 L5 (dynamic) | the state as an explicit object with a `fresh` premise is what laziness needs; the conventions compose |
| `applicative.rs` | 54a (replaces 54), 86a, S1 | adding an Env component is the expensive part; the rule change is one rule |
| `effects.rs` | 8e 11e 12e 14e (replace 8 11 12 14), 15e (restated) | an accumulating-output convention is the design question; the state convention is the precedent |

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
