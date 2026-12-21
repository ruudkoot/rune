# structure ModForm

[Modular Forms](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **ModForm**

|  |  |
| --- | --- |
| Signature | [`MOD_FORM`](../sig/MOD_FORM.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/math/modform/mod\_form.sml](../../../../../lib/math/modform/mod_form.sml) |

## Synopsis

```sml
structure ModForm :> MOD_FORM
```

## Members

What each means is on [`MOD_FORM`](../sig/MOD_FORM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`atkin_data`](../sig/MOD_FORM.md#type-atkin_data) | *a type of its own* |
| type | [`form`](../sig/MOD_FORM.md#type-form) | *a type of its own* |
| type | [`params`](../sig/MOD_FORM.md#type-params) | `{level : int, nebentypus : ZnStar.group * ZnStar.dchar, weight : Rational.t}` |
| type | [`space`](../sig/MOD_FORM.md#type-space) | *a type of its own* |
| datatype | [`subspace_kind`](../sig/MOD_FORM.md#type-subspace_kind) | `NewCuspidal` &#124; `Cuspidal` &#124; `OldCuspidal` &#124; `Eisenstein` &#124; `FullSpace` &#124; `DihedralWeight1` |
| val | [`atkin`](../sig/MOD_FORM.md#val-atkin) | `atkin_data * form -> form` |
| val | [`atkinEigenvalues`](../sig/MOD_FORM.md#val-atkineigenvalues) | `space * int -> ComplexBall.t vector list` |
| val | [`atkinInit`](../sig/MOD_FORM.md#val-atkininit) | `space * int -> atkin_data` |
| val | [`basis`](../sig/MOD_FORM.md#val-basis) | `space -> form list` |
| val | [`bd`](../sig/MOD_FORM.md#val-bd) | `form * int -> form` |
| val | [`coef`](../sig/MOD_FORM.md#val-coef) | `form * int -> RatPoly.t` |
| val | [`coefs`](../sig/MOD_FORM.md#val-coefs) | `form * int * int option -> RatPoly.t vector` |
| val | [`conductor`](../sig/MOD_FORM.md#val-conductor) | `space * form -> int` |
| val | [`cosets`](../sig/MOD_FORM.md#val-cosets) | `int -> {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} vector` |
| val | [`cuspIsRegular`](../sig/MOD_FORM.md#val-cuspisregular) | `params * Rational.t option -> bool` |
| val | [`cuspVal`](../sig/MOD_FORM.md#val-cuspval) | `space * form * Rational.t option -> Rational.t` |
| val | [`cuspWidth`](../sig/MOD_FORM.md#val-cuspwidth) | `int * Rational.t option -> int` |
| val | [`cusps`](../sig/MOD_FORM.md#val-cusps) | `int -> Rational.t option list` |
| val | [`delta`](../sig/MOD_FORM.md#val-delta) | `unit -> form` |
| val | [`deriv`](../sig/MOD_FORM.md#val-deriv) | `form * int -> form` |
| val | [`describe`](../sig/MOD_FORM.md#val-describe) | `form -> string` |
| val | [`dim`](../sig/MOD_FORM.md#val-dim) | `params * subspace_kind -> int` |
| val | [`divF`](../sig/MOD_FORM.md#val-divf) | `form * form -> form` |
| val | [`eh`](../sig/MOD_FORM.md#val-eh) | `Rational.t -> form` |
| val | [`eigenBasis`](../sig/MOD_FORM.md#val-eigenbasis) | `space -> form list` |
| val | [`eisenstein`](../sig/MOD_FORM.md#val-eisenstein) | `int * (ZnStar.group * ZnStar.dchar) * (ZnStar.group * ZnStar.dchar) -> form` |
| val | [`ek`](../sig/MOD_FORM.md#val-ek) | `int -> form` |
| val | [`embed`](../sig/MOD_FORM.md#val-embed) | `int -> form * int option -> ComplexBall.t vector` |
| val | [`fields`](../sig/MOD_FORM.md#val-fields) | `space -> IntPoly.t list` |
| val | [`fromEll`](../sig/MOD_FORM.md#val-fromell) | `Ell.curve_q -> form` |
| val | [`fromEtaQuo`](../sig/MOD_FORM.md#val-frometaquo) | `(int * int) list -> form` |
| val | [`fromQf`](../sig/MOD_FORM.md#val-fromqf) | `IntMat.t * IntPoly.t option -> form` |
| val | [`hecke`](../sig/MOD_FORM.md#val-hecke) | `space * form * int -> form` |
| val | [`heckeMat`](../sig/MOD_FORM.md#val-heckemat) | `space * int -> RatMat.t` |
| val | [`init`](../sig/MOD_FORM.md#val-init) | `params * subspace_kind -> space` |
| val | [`isCm`](../sig/MOD_FORM.md#val-iscm) | `form -> IntInf.int option` |
| val | [`isEqual`](../sig/MOD_FORM.md#val-isequal) | `form * form -> bool` |
| val | [`isEtaQuo`](../sig/MOD_FORM.md#val-isetaquo) | `form -> (int * int) list option` |
| val | [`linear`](../sig/MOD_FORM.md#val-linear) | `form list * Rational.t list -> form` |
| val | [`mul`](../sig/MOD_FORM.md#val-mul) | `form * form -> form` |
| val | [`numCusps`](../sig/MOD_FORM.md#val-numcusps) | `int -> int` |
| val | [`params`](../sig/MOD_FORM.md#val-params) | `form -> params * IntPoly.t` |
| val | [`pow`](../sig/MOD_FORM.md#val-pow) | `form * int -> form` |
| val | [`shift`](../sig/MOD_FORM.md#val-shift) | `form * int -> form` |
| val | [`spaceOf`](../sig/MOD_FORM.md#val-spaceof) | `params * subspace_kind -> space` |
| val | [`split`](../sig/MOD_FORM.md#val-split) | `space * int option -> {fields : IntPoly.t list, forms : form list}` |
| val | [`sturm`](../sig/MOD_FORM.md#val-sturm) | `params * subspace_kind -> int` |
| val | [`theta`](../sig/MOD_FORM.md#val-theta) | `(ZnStar.group * ZnStar.dchar) option -> form` |
| val | [`toBasis`](../sig/MOD_FORM.md#val-tobasis) | `space * form -> Rational.t vector option` |
| val | [`toCoset`](../sig/MOD_FORM.md#val-tocoset) | `int * {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} -> {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int} * int` |
| val | [`toNew`](../sig/MOD_FORM.md#val-tonew) | `space * form -> (int * form) list` |
| val | [`traceForm`](../sig/MOD_FORM.md#val-traceform) | `params -> form` |
| val | [`twist`](../sig/MOD_FORM.md#val-twist) | `form * IntInf.int -> form` |

---

<sub>Generated by runedoc from lib/math/modform/mod\_form.sml; do not edit.</sub>
