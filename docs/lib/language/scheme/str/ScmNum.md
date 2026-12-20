# structure ScmNum

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmNum**

|  |  |
| --- | --- |
| Signature | [`SCM_NUM`](../sig/SCM_NUM.md) |
| Status | required |
| Members | 114 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_num.sml](../../../../../lib/language/scheme/runtime/scm_num.sml) |

## Synopsis

```sml
structure ScmNum :> SCM_NUM
```

## Members

What each means is on [`SCM_NUM`](../sig/SCM_NUM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`num_res`](../sig/SCM_NUM.md#type-num_res) | `NumOk` &#124; `NumErr` |
| val | [`abs`](../sig/SCM_NUM.md#val-abs) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`acos`](../sig/SCM_NUM.md#val-acos) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`add`](../sig/SCM_NUM.md#val-add) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`angle`](../sig/SCM_NUM.md#val-angle) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`asin`](../sig/SCM_NUM.md#val-asin) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`atan1`](../sig/SCM_NUM.md#val-atan1) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`atan2`](../sig/SCM_NUM.md#val-atan2) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseAnd`](../sig/SCM_NUM.md#val-bitwiseand) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`bitwiseArithmeticShift`](../sig/SCM_NUM.md#val-bitwisearithmeticshift) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseBitCount`](../sig/SCM_NUM.md#val-bitwisebitcount) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseBitField`](../sig/SCM_NUM.md#val-bitwisebitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseBitSetP`](../sig/SCM_NUM.md#val-bitwisebitsetp) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseCopyBit`](../sig/SCM_NUM.md#val-bitwisecopybit) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseCopyBitField`](../sig/SCM_NUM.md#val-bitwisecopybitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseFirstBitSet`](../sig/SCM_NUM.md#val-bitwisefirstbitset) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseIf`](../sig/SCM_NUM.md#val-bitwiseif) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseIor`](../sig/SCM_NUM.md#val-bitwiseior) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`bitwiseLength`](../sig/SCM_NUM.md#val-bitwiselength) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseNot`](../sig/SCM_NUM.md#val-bitwisenot) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseReverseBitField`](../sig/SCM_NUM.md#val-bitwisereversebitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseRotateBitField`](../sig/SCM_NUM.md#val-bitwiserotatebitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`bitwiseXor`](../sig/SCM_NUM.md#val-bitwisexor) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`ceiling`](../sig/SCM_NUM.md#val-ceiling) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`compareReal`](../sig/SCM_NUM.md#val-comparereal) | `ScmVal.real_num * ScmVal.real_num -> order option` |
| val | [`cos`](../sig/SCM_NUM.md#val-cos) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`denominator`](../sig/SCM_NUM.md#val-denominator) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`div`](../sig/SCM_NUM.md#val-div) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`div0AndMod0`](../sig/SCM_NUM.md#val-div0andmod0) | `ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res` |
| val | [`divAndMod`](../sig/SCM_NUM.md#val-divandmod) | `ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res` |
| val | [`exactIntegerSqrt`](../sig/SCM_NUM.md#val-exactintegersqrt) | `ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res` |
| val | [`exp`](../sig/SCM_NUM.md#val-exp) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`expt`](../sig/SCM_NUM.md#val-expt) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`floor`](../sig/SCM_NUM.md#val-floor) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`floorDiv`](../sig/SCM_NUM.md#val-floordiv) | `ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res` |
| val | [`formatFloat`](../sig/SCM_NUM.md#val-formatfloat) | `real -> string` |
| val | [`fxAdd`](../sig/SCM_NUM.md#val-fxadd) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxAnd`](../sig/SCM_NUM.md#val-fxand) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`fxArithmeticShift`](../sig/SCM_NUM.md#val-fxarithmeticshift) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxArithmeticShiftLeft`](../sig/SCM_NUM.md#val-fxarithmeticshiftleft) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxArithmeticShiftRight`](../sig/SCM_NUM.md#val-fxarithmeticshiftright) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxBitCount`](../sig/SCM_NUM.md#val-fxbitcount) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxBitField`](../sig/SCM_NUM.md#val-fxbitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxBitSetP`](../sig/SCM_NUM.md#val-fxbitsetp) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxCopyBit`](../sig/SCM_NUM.md#val-fxcopybit) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxCopyBitField`](../sig/SCM_NUM.md#val-fxcopybitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxDiv`](../sig/SCM_NUM.md#val-fxdiv) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxDiv0`](../sig/SCM_NUM.md#val-fxdiv0) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxFirstBitSet`](../sig/SCM_NUM.md#val-fxfirstbitset) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxIf`](../sig/SCM_NUM.md#val-fxif) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxIor`](../sig/SCM_NUM.md#val-fxior) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`fxLength`](../sig/SCM_NUM.md#val-fxlength) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxMod`](../sig/SCM_NUM.md#val-fxmod) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxMod0`](../sig/SCM_NUM.md#val-fxmod0) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxMul`](../sig/SCM_NUM.md#val-fxmul) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxNot`](../sig/SCM_NUM.md#val-fxnot) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxReverseBitField`](../sig/SCM_NUM.md#val-fxreversebitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxRotateBitField`](../sig/SCM_NUM.md#val-fxrotatebitfield) | `ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxSub`](../sig/SCM_NUM.md#val-fxsub) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`fxXor`](../sig/SCM_NUM.md#val-fxxor) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`gcd`](../sig/SCM_NUM.md#val-gcd) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`imagPart`](../sig/SCM_NUM.md#val-imagpart) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`isComplex`](../sig/SCM_NUM.md#val-iscomplex) | `ScmVal.scm_val -> bool` |
| val | [`isEven`](../sig/SCM_NUM.md#val-iseven) | `ScmVal.scm_val -> bool num_res` |
| val | [`isExact`](../sig/SCM_NUM.md#val-isexact) | `ScmVal.scm_val -> bool num_res` |
| val | [`isExactInteger`](../sig/SCM_NUM.md#val-isexactinteger) | `ScmVal.scm_val -> bool` |
| val | [`isFinite`](../sig/SCM_NUM.md#val-isfinite) | `ScmVal.scm_val -> bool num_res` |
| val | [`isFixnum`](../sig/SCM_NUM.md#val-isfixnum) | `ScmVal.scm_val -> bool` |
| val | [`isInexact`](../sig/SCM_NUM.md#val-isinexact) | `ScmVal.scm_val -> bool num_res` |
| val | [`isInfinite`](../sig/SCM_NUM.md#val-isinfinite) | `ScmVal.scm_val -> bool num_res` |
| val | [`isInteger`](../sig/SCM_NUM.md#val-isinteger) | `ScmVal.scm_val -> bool` |
| val | [`isIntegerValued`](../sig/SCM_NUM.md#val-isintegervalued) | `ScmVal.scm_val -> bool` |
| val | [`isNan`](../sig/SCM_NUM.md#val-isnan) | `ScmVal.scm_val -> bool num_res` |
| val | [`isNegative`](../sig/SCM_NUM.md#val-isnegative) | `ScmVal.scm_val -> bool num_res` |
| val | [`isNumber`](../sig/SCM_NUM.md#val-isnumber) | `ScmVal.scm_val -> bool` |
| val | [`isOdd`](../sig/SCM_NUM.md#val-isodd) | `ScmVal.scm_val -> bool num_res` |
| val | [`isPositive`](../sig/SCM_NUM.md#val-ispositive) | `ScmVal.scm_val -> bool num_res` |
| val | [`isRational`](../sig/SCM_NUM.md#val-isrational) | `ScmVal.scm_val -> bool` |
| val | [`isRationalValued`](../sig/SCM_NUM.md#val-isrationalvalued) | `ScmVal.scm_val -> bool` |
| val | [`isReal`](../sig/SCM_NUM.md#val-isreal) | `ScmVal.scm_val -> bool` |
| val | [`isRealValued`](../sig/SCM_NUM.md#val-isrealvalued) | `ScmVal.scm_val -> bool` |
| val | [`isZero`](../sig/SCM_NUM.md#val-iszero) | `ScmVal.scm_val -> bool num_res` |
| val | [`lcm`](../sig/SCM_NUM.md#val-lcm) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`log`](../sig/SCM_NUM.md#val-log) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`logBase`](../sig/SCM_NUM.md#val-logbase) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`magnitude`](../sig/SCM_NUM.md#val-magnitude) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`makePolar`](../sig/SCM_NUM.md#val-makepolar) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`makeRectangular`](../sig/SCM_NUM.md#val-makerectangular) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`max`](../sig/SCM_NUM.md#val-max) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`min`](../sig/SCM_NUM.md#val-min) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`modulo`](../sig/SCM_NUM.md#val-modulo) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`mul`](../sig/SCM_NUM.md#val-mul) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`numEq`](../sig/SCM_NUM.md#val-numeq) | `ScmVal.scm_val list -> bool num_res` |
| val | [`numGe`](../sig/SCM_NUM.md#val-numge) | `ScmVal.scm_val list -> bool num_res` |
| val | [`numGt`](../sig/SCM_NUM.md#val-numgt) | `ScmVal.scm_val list -> bool num_res` |
| val | [`numLe`](../sig/SCM_NUM.md#val-numle) | `ScmVal.scm_val list -> bool num_res` |
| val | [`numLt`](../sig/SCM_NUM.md#val-numlt) | `ScmVal.scm_val list -> bool num_res` |
| val | [`numberToString`](../sig/SCM_NUM.md#val-numbertostring) | `ScmVal.scm_val * int -> string num_res` |
| val | [`numerator`](../sig/SCM_NUM.md#val-numerator) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`quotient`](../sig/SCM_NUM.md#val-quotient) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`rationalize`](../sig/SCM_NUM.md#val-rationalize) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`realPart`](../sig/SCM_NUM.md#val-realpart) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`remainder`](../sig/SCM_NUM.md#val-remainder) | `ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`round`](../sig/SCM_NUM.md#val-round) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`sin`](../sig/SCM_NUM.md#val-sin) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`sqrt`](../sig/SCM_NUM.md#val-sqrt) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`square`](../sig/SCM_NUM.md#val-square) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`stringToNumber`](../sig/SCM_NUM.md#val-stringtonumber) | `string * int -> ScmVal.scm_val option` |
| val | [`sub`](../sig/SCM_NUM.md#val-sub) | `ScmVal.scm_val list -> ScmVal.scm_val num_res` |
| val | [`tan`](../sig/SCM_NUM.md#val-tan) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`toExact`](../sig/SCM_NUM.md#val-toexact) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`toInexact`](../sig/SCM_NUM.md#val-toinexact) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`truncate`](../sig/SCM_NUM.md#val-truncate) | `ScmVal.scm_val -> ScmVal.scm_val num_res` |
| val | [`truncateDiv`](../sig/SCM_NUM.md#val-truncatediv) | `ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_num.sml; do not edit.</sub>
