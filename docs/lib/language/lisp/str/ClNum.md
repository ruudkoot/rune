# structure ClNum

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ClNum**

|  |  |
| --- | --- |
| Signature | [`CL_NUM`](../sig/CL_NUM.md) |
| Status | required |
| Members | 108 |
| Tests | not listed |
| Source | [lib/language/lisp/runtime/cl\_num.sml](../../../../../lib/language/lisp/runtime/cl_num.sml) |

## Synopsis

```sml
structure ClNum :> CL_NUM
```

Full ANSI Common Lisp Chapter 12 numeric tower ([`CL_NUM`](../sig/CL_NUM.md)).

## Members

What each means is on [`CL_NUM`](../sig/CL_NUM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`num_err`](../sig/CL_NUM.md#type-num_err) | `ErrType` &#124; `ErrTypeOf` &#124; `ErrDivZero` &#124; `ErrDomain` &#124; `ErrOverflow` &#124; `ErrProgram` |
| datatype | [`num_res`](../sig/CL_NUM.md#type-num_res) | `NumOk` &#124; `NumErr` |
| val | [`abs`](../sig/CL_NUM.md#val-abs) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`acos`](../sig/CL_NUM.md#val-acos) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`acosh`](../sig/CL_NUM.md#val-acosh) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`add`](../sig/CL_NUM.md#val-add) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`ash`](../sig/CL_NUM.md#val-ash) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`asin`](../sig/CL_NUM.md#val-asin) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`asinh`](../sig/CL_NUM.md#val-asinh) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`atan1`](../sig/CL_NUM.md#val-atan1) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`atan2`](../sig/CL_NUM.md#val-atan2) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`atanh`](../sig/CL_NUM.md#val-atanh) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`boole`](../sig/CL_NUM.md#val-boole) | `int * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`ceiling`](../sig/CL_NUM.md#val-ceiling) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`cis`](../sig/CL_NUM.md#val-cis) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`compareReal`](../sig/CL_NUM.md#val-comparereal) | `ClVal.cl_real * ClVal.cl_real -> order option` |
| val | [`complex`](../sig/CL_NUM.md#val-complex) | `ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res` |
| val | [`conjugate`](../sig/CL_NUM.md#val-conjugate) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`cos`](../sig/CL_NUM.md#val-cos) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`cosh`](../sig/CL_NUM.md#val-cosh) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`decodeFloat`](../sig/CL_NUM.md#val-decodefloat) | `ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`defaultRandomState`](../sig/CL_NUM.md#val-defaultrandomstate) | `ClVal.cl_val` |
| val | [`denominator`](../sig/CL_NUM.md#val-denominator) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`depositField`](../sig/CL_NUM.md#val-depositfield) | `ClVal.cl_val * int * int * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`divNums`](../sig/CL_NUM.md#val-divnums) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`dpb`](../sig/CL_NUM.md#val-dpb) | `ClVal.cl_val * int * int * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`evenp`](../sig/CL_NUM.md#val-evenp) | `ClVal.cl_val -> bool num_res` |
| val | [`exp`](../sig/CL_NUM.md#val-exp) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`expt`](../sig/CL_NUM.md#val-expt) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`fceiling`](../sig/CL_NUM.md#val-fceiling) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`ffloor`](../sig/CL_NUM.md#val-ffloor) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`floatConv`](../sig/CL_NUM.md#val-floatconv) | `ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res` |
| val | [`floatDigits`](../sig/CL_NUM.md#val-floatdigits) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`floatPrecision`](../sig/CL_NUM.md#val-floatprecision) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`floatRadix`](../sig/CL_NUM.md#val-floatradix) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`floatShortestDigits`](../sig/CL_NUM.md#val-floatshortestdigits) | `bool * real -> string * int` |
| val | [`floatSign`](../sig/CL_NUM.md#val-floatsign) | `ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res` |
| val | [`floor`](../sig/CL_NUM.md#val-floor) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`formatReal`](../sig/CL_NUM.md#val-formatreal) | `bool * real -> string` |
| val | [`fround`](../sig/CL_NUM.md#val-fround) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`ftruncate`](../sig/CL_NUM.md#val-ftruncate) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`gcd`](../sig/CL_NUM.md#val-gcd) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`imagpart`](../sig/CL_NUM.md#val-imagpart) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`integerDecodeFloat`](../sig/CL_NUM.md#val-integerdecodefloat) | `ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`integerLength`](../sig/CL_NUM.md#val-integerlength) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`isBignum`](../sig/CL_NUM.md#val-isbignum) | `ClVal.cl_val -> bool` |
| val | [`isComplex`](../sig/CL_NUM.md#val-iscomplex) | `ClVal.cl_val -> bool` |
| val | [`isDoubleFloat`](../sig/CL_NUM.md#val-isdoublefloat) | `ClVal.cl_val -> bool` |
| val | [`isFixnum`](../sig/CL_NUM.md#val-isfixnum) | `ClVal.cl_val -> bool` |
| val | [`isFloat`](../sig/CL_NUM.md#val-isfloat) | `ClVal.cl_val -> bool` |
| val | [`isInteger`](../sig/CL_NUM.md#val-isinteger) | `ClVal.cl_val -> bool` |
| val | [`isNumber`](../sig/CL_NUM.md#val-isnumber) | `ClVal.cl_val -> bool` |
| val | [`isRatio`](../sig/CL_NUM.md#val-isratio) | `ClVal.cl_val -> bool` |
| val | [`isRational`](../sig/CL_NUM.md#val-isrational) | `ClVal.cl_val -> bool` |
| val | [`isReal`](../sig/CL_NUM.md#val-isreal) | `ClVal.cl_val -> bool` |
| val | [`isSingleFloat`](../sig/CL_NUM.md#val-issinglefloat) | `ClVal.cl_val -> bool` |
| val | [`isqrt`](../sig/CL_NUM.md#val-isqrt) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`lcm`](../sig/CL_NUM.md#val-lcm) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`ldb`](../sig/CL_NUM.md#val-ldb) | `int * int * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`ldbTest`](../sig/CL_NUM.md#val-ldbtest) | `int * int * ClVal.cl_val -> bool num_res` |
| val | [`ln`](../sig/CL_NUM.md#val-ln) | `ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res` |
| val | [`logand`](../sig/CL_NUM.md#val-logand) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`logandc1`](../sig/CL_NUM.md#val-logandc1) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`logandc2`](../sig/CL_NUM.md#val-logandc2) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`logbitp`](../sig/CL_NUM.md#val-logbitp) | `ClVal.cl_val * ClVal.cl_val -> bool num_res` |
| val | [`logcount`](../sig/CL_NUM.md#val-logcount) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`logeqv`](../sig/CL_NUM.md#val-logeqv) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`logior`](../sig/CL_NUM.md#val-logior) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`lognand`](../sig/CL_NUM.md#val-lognand) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`lognor`](../sig/CL_NUM.md#val-lognor) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`lognot`](../sig/CL_NUM.md#val-lognot) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`logorc1`](../sig/CL_NUM.md#val-logorc1) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`logorc2`](../sig/CL_NUM.md#val-logorc2) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`logtest`](../sig/CL_NUM.md#val-logtest) | `ClVal.cl_val * ClVal.cl_val -> bool num_res` |
| val | [`logxor`](../sig/CL_NUM.md#val-logxor) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`makeRandomState`](../sig/CL_NUM.md#val-makerandomstate) | `ClVal.cl_val option -> ClVal.cl_val num_res` |
| val | [`maskField`](../sig/CL_NUM.md#val-maskfield) | `int * int * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`max`](../sig/CL_NUM.md#val-max) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`min`](../sig/CL_NUM.md#val-min) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`minusp`](../sig/CL_NUM.md#val-minusp) | `ClVal.cl_val -> bool num_res` |
| val | [`modOp`](../sig/CL_NUM.md#val-modop) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`mul`](../sig/CL_NUM.md#val-mul) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`numEq`](../sig/CL_NUM.md#val-numeq) | `ClVal.cl_val list -> bool num_res` |
| val | [`numGe`](../sig/CL_NUM.md#val-numge) | `ClVal.cl_val list -> bool num_res` |
| val | [`numGt`](../sig/CL_NUM.md#val-numgt) | `ClVal.cl_val list -> bool num_res` |
| val | [`numLe`](../sig/CL_NUM.md#val-numle) | `ClVal.cl_val list -> bool num_res` |
| val | [`numLt`](../sig/CL_NUM.md#val-numlt) | `ClVal.cl_val list -> bool num_res` |
| val | [`numNeq`](../sig/CL_NUM.md#val-numneq) | `ClVal.cl_val list -> bool num_res` |
| val | [`numerator`](../sig/CL_NUM.md#val-numerator) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`oddp`](../sig/CL_NUM.md#val-oddp) | `ClVal.cl_val -> bool num_res` |
| val | [`phase`](../sig/CL_NUM.md#val-phase) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`plusp`](../sig/CL_NUM.md#val-plusp) | `ClVal.cl_val -> bool num_res` |
| val | [`random`](../sig/CL_NUM.md#val-random) | `ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res` |
| val | [`rational`](../sig/CL_NUM.md#val-rational) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`rationalize`](../sig/CL_NUM.md#val-rationalize) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`realpart`](../sig/CL_NUM.md#val-realpart) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`remOp`](../sig/CL_NUM.md#val-remop) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`round`](../sig/CL_NUM.md#val-round) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`scaleFloat`](../sig/CL_NUM.md#val-scalefloat) | `ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`signum`](../sig/CL_NUM.md#val-signum) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`sin`](../sig/CL_NUM.md#val-sin) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`sinh`](../sig/CL_NUM.md#val-sinh) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`sqrt`](../sig/CL_NUM.md#val-sqrt) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`sub`](../sig/CL_NUM.md#val-sub) | `ClVal.cl_val list -> ClVal.cl_val num_res` |
| val | [`tan`](../sig/CL_NUM.md#val-tan) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`tanh`](../sig/CL_NUM.md#val-tanh) | `ClVal.cl_val -> ClVal.cl_val num_res` |
| val | [`truncate`](../sig/CL_NUM.md#val-truncate) | `ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res` |
| val | [`zerop`](../sig/CL_NUM.md#val-zerop) | `ClVal.cl_val -> bool num_res` |

---

<sub>Generated by runedoc from lib/language/lisp/runtime/cl\_num.sml; do not edit.</sub>
