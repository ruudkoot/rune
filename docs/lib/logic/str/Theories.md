# structure Theories

[Logic, universal algebra, term rewriting, unification, and Groebner bases](../README.md) &rsaquo; Logic and solvers &rsaquo; [Structures](../structures.md) &rsaquo; **Theories**

|  |  |
| --- | --- |
| Signature | [`THEORIES`](../sig/THEORIES.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/logic/theories.sml](../../../../lib/logic/theories.sml) |

## Synopsis

```sml
structure Theories :> THEORIES
```

## Members

What each means is on [`THEORIES`](../sig/THEORIES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`abelianGroup`](../sig/THEORIES.md#val-abeliangroup) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`boolAlg2`](../sig/THEORIES.md#val-boolalg2) | `UniversalAlgebra.finite_algebra` |
| val | [`booleanAlgebra`](../sig/THEORIES.md#val-booleanalgebra) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`booleanRing`](../sig/THEORIES.md#val-booleanring) | `{andSym : Signature.symbol_id, axioms : (string * (Term.t * Term.t)) list, oneSym : Signature.symbol_id, sign : Signature.t, xorSym : Signature.symbol_id, zeroSym : Signature.symbol_id}` |
| val | [`commutativeRing`](../sig/THEORIES.md#val-commutativering) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`field`](../sig/THEORIES.md#val-field) | `{folAxioms : (string * Fol.formula) list, sign : Signature.t}` |
| val | [`folEq`](../sig/THEORIES.md#val-foleq) | `{encoding : {andSym : HoTerm.ho_sym_id, botSym : HoTerm.ho_sym_id, eqSyms : (Signature.sort_id * HoTerm.ho_sym_id) list, existsSyms : (Signature.sort_id * HoTerm.ho_sym_id) list, forallSyms : (Signature.sort_id * HoTerm.ho_sym_id) list, hoSig : HoTerm.ho_sig, iffSym : HoTerm.ho_sym_id, implSym : HoTerm.ho_sym_id, notSym : HoTerm.ho_sym_id, orSym : HoTerm.ho_sym_id, propSort : Signature.sort_id, topSym : HoTerm.ho_sym_id}, hoSig : HoTerm.ho_sig}` |
| val | [`folNoEq`](../sig/THEORIES.md#val-folnoeq) | `{encoding : {andSym : HoTerm.ho_sym_id, botSym : HoTerm.ho_sym_id, eqSyms : (Signature.sort_id * HoTerm.ho_sym_id) list, existsSyms : (Signature.sort_id * HoTerm.ho_sym_id) list, forallSyms : (Signature.sort_id * HoTerm.ho_sym_id) list, hoSig : HoTerm.ho_sig, iffSym : HoTerm.ho_sym_id, implSym : HoTerm.ho_sym_id, notSym : HoTerm.ho_sym_id, orSym : HoTerm.ho_sym_id, propSort : Signature.sort_id, topSym : HoTerm.ho_sym_id}, hoSig : HoTerm.ho_sig}` |
| val | [`group`](../sig/THEORIES.md#val-group) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`heytingAlgebra`](../sig/THEORIES.md#val-heytingalgebra) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`heytingChain3`](../sig/THEORIES.md#val-heytingchain3) | `UniversalAlgebra.finite_algebra` |
| val | [`hol`](../sig/THEORIES.md#val-hol) | `{hoSig : HoTerm.ho_sig, indSort : Signature.sort_id, propSort : Signature.sort_id}` |
| val | [`kleinFourGroup`](../sig/THEORIES.md#val-kleinfourgroup) | `UniversalAlgebra.finite_algebra` |
| val | [`lattice`](../sig/THEORIES.md#val-lattice) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`modalMono`](../sig/THEORIES.md#val-modalmono) | `{encoding : {andSym : Signature.symbol_id, botSym : Signature.symbol_id option, boxSyms : (string * Signature.symbol_id) list, diamondSyms : (string * Signature.symbol_id) list, iffSym : Signature.symbol_id option, implSym : Signature.symbol_id option, notSym : Signature.symbol_id, orSym : Signature.symbol_id, propSort : Signature.sort_id, sign : Signature.t, topSym : Signature.symbol_id option}, sign : Signature.t}` |
| val | [`modalMulti`](../sig/THEORIES.md#val-modalmulti) | `string list -> {encoding : {andSym : Signature.symbol_id, botSym : Signature.symbol_id option, boxSyms : (string * Signature.symbol_id) list, diamondSyms : (string * Signature.symbol_id) list, iffSym : Signature.symbol_id option, implSym : Signature.symbol_id option, notSym : Signature.symbol_id, orSym : Signature.symbol_id, propSort : Signature.sort_id, sign : Signature.t, topSym : Signature.symbol_id option}, sign : Signature.t}` |
| val | [`monoid`](../sig/THEORIES.md#val-monoid) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`propFull`](../sig/THEORIES.md#val-propfull) | `{encoding : {andSym : Signature.symbol_id, botSym : Signature.symbol_id option, iffSym : Signature.symbol_id option, implSym : Signature.symbol_id option, notSym : Signature.symbol_id, orSym : Signature.symbol_id, propSort : Signature.sort_id, sign : Signature.t, topSym : Signature.symbol_id option, xorSym : Signature.symbol_id option}, sign : Signature.t}` |
| val | [`propMinimal`](../sig/THEORIES.md#val-propminimal) | `{encoding : {andSym : Signature.symbol_id, botSym : Signature.symbol_id option, iffSym : Signature.symbol_id option, implSym : Signature.symbol_id option, notSym : Signature.symbol_id, orSym : Signature.symbol_id, propSort : Signature.sort_id, sign : Signature.t, topSym : Signature.symbol_id option, xorSym : Signature.symbol_id option}, sign : Signature.t}` |
| val | [`ring`](../sig/THEORIES.md#val-ring) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`semigroup`](../sig/THEORIES.md#val-semigroup) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`simplyTypedLambda`](../sig/THEORIES.md#val-simplytypedlambda) | `{hoSig : HoTerm.ho_sig, sortA : Signature.sort_id, sortB : Signature.sort_id, sortC : Signature.sort_id}` |
| val | [`skiCombinators`](../sig/THEORIES.md#val-skicombinators) | `{axioms : (string * (Term.t * Term.t)) list, sign : Signature.t}` |
| val | [`symmetricGroupS3`](../sig/THEORIES.md#val-symmetricgroups3) | `UniversalAlgebra.finite_algebra` |
| val | [`untypedLambda`](../sig/THEORIES.md#val-untypedlambda) | `{hoSig : HoTerm.ho_sig, univSort : Signature.sort_id}` |
| val | [`zModN`](../sig/THEORIES.md#val-zmodn) | `int -> UniversalAlgebra.finite_algebra` |

---

<sub>Generated by runedoc from lib/logic/theories.sml; do not edit.</sub>
