# signature HGM_EXT

[Motivic L-Functions and Hypergeometric Motives](../README.md) &rsaquo; Mathematics &rsaquo; **HGM_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/lfun/hgm\_ext\_sig.sml](../../../../../lib/math/lfun/hgm_ext_sig.sml) |

## Synopsis

```sml
signature HGM_EXT
structure HgmExt :> HGM_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HgmExt`](../str/HgmExt.md) |  | [lib/math/lfun/hgm\_ext.sml](../../../../../lib/math/lfun/hgm_ext.sml) |

Magma V2.30 extensions (`H138`) to Roberts-Rodriguez-Villegas-Watkins
hypergeometric motives ([`Hgm`](../str/Hgm.md)): wild/tame/bad prime classification, explicit
wild-prime local conductor and Euler factor determination, elliptic curve
and Artin representation identifications, repaired global L-functions, and
Euler factor tables.

**Equivalents** Magma V2.30 H138 `WildPrimes`, `TamePrimes`, `BadPrimes`,
`EulerFactor`, `EllipticCurve`, `ArtinRepresentation`, [`LSeries`](../../realinf/str/LSeries.md).

## Contents

[Types](#types) &middot;
[Prime classification and wild-prime local data](#prime-classification-and-wild-prime-local-data) &middot;
[Explicit elliptic curve and Artin representation identifications](#explicit-elliptic-curve-and-artin-representation-identifications) &middot;
[Complete motivic L-functions and Euler factor tables](#complete-motivic-l-functions-and-euler-factor-tables)

## Interface

<pre>
signature HGM_EXT =
sig
  type <a href="#type-local_data">local_data</a> = {
    <a href="#fld-local_data.conductorexp">conductorExp</a> : int,
    <a href="#fld-local_data.eulerfactor">eulerFactor</a> : RatPoly.t,
    <a href="#fld-local_data.iswild">isWild</a> : bool,
    <a href="#fld-local_data.method">method</a> : string
  }
  val <a href="#val-wildprimes">wildPrimes</a> : Hgm.t -&gt; IntInf.int list
  val <a href="#val-tameprimes">tamePrimes</a> : Hgm.t * Rational.t -&gt; IntInf.int list
  val <a href="#val-badprimes">badPrimes</a> : Hgm.t * Rational.t -&gt; IntInf.int list
  val <a href="#val-wildlocaldata">wildLocalData</a> : Hgm.t * Rational.t * IntInf.int -&gt; local_data
  val <a href="#val-identifyellipticcurveopt">identifyEllipticCurveOpt</a> : Hgm.t * Rational.t -&gt; Ell.curve_q option
  val <a href="#val-identifyartinrepopt">identifyArtinRepOpt</a> : Hgm.t * Rational.t -&gt; ArtinRep.t option
  val <a href="#val-lfunctionwithwildprimes">lFunctionWithWildPrimes</a> : Hgm.t * Rational.t -&gt; LFun.t
  val <a href="#val-eulerfactortable">eulerFactorTable</a> : Hgm.t * Rational.t * IntInf.int -&gt; (IntInf.int * RatPoly.t) list
end
</pre>

## Types

### <a name="type-local_data"></a>`local_data`

```sml
type local_data = {
  conductorExp : int,
  eulerFactor : RatPoly.t,
  isWild : bool,
  method : string
}
```

Local Euler factor and conductor exponent data for `H(t)` at a rational prime `p`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-local_data.conductorexp"></a>`conductorExp` | `int` | Local conductor exponent `f_p >= 0`. |
| <a name="fld-local_data.eulerfactor"></a>`eulerFactor` | `RatPoly.t` | Local Euler polynomial `P_p(T) in Q[T]` with `P_p(0) = 1`. |
| <a name="fld-local_data.iswild"></a>`isWild` | `bool` | `true` iff `p` divides a cyclotomic parameter denominator of `H`. |
| <a name="fld-local_data.method"></a>`method` | `string` | Method used (`"elliptic-tate"`, `"artin-ramification"`, `"hgm-direct"`, `"dokchitser-feq"`). |

## Prime classification and wild-prime local data

### <a name="val-wildprimes"></a>`wildPrimes`

```sml
val wildPrimes : Hgm.t -> IntInf.int list
```

`wildPrimes h` returns all primes dividing the denominators of the cyclotomic parameters of `h` in ascending order.

**Equivalents** Magma V2.30 H138 `WildPrimes`.

### <a name="val-tameprimes"></a>`tamePrimes`

```sml
val tamePrimes : Hgm.t * Rational.t -> IntInf.int list
```

`tamePrimes (h, tVal)` returns all primes dividing numerator/denominator of `tVal` or `tVal - 1` not in `wildPrimes h`, in ascending order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0` or `tVal = 1`.

**Equivalents** Magma V2.30 H138 `TamePrimes`.

### <a name="val-badprimes"></a>`badPrimes`

```sml
val badPrimes : Hgm.t * Rational.t -> IntInf.int list
```

`badPrimes (h, tVal)` returns the sorted ascending union of `wildPrimes h` and `tamePrimes (h, tVal)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0` or `tVal = 1`.

**Equivalents** Magma V2.30 H138 `BadPrimes`.

### <a name="val-wildlocaldata"></a>`wildLocalData`

```sml
val wildLocalData : Hgm.t * Rational.t * IntInf.int -> local_data
```

`wildLocalData (h, tVal, p)` determines the local conductor exponent and Euler factor of `H(tVal)` at prime `p`.

Uses Tate's algorithm when `H(tVal)` identifies with a rational elliptic curve, Dokchitser
higher ramification groups when it identifies with an [`ArtinRep.t`](../../nf/sig/ARTIN_REP.md#type-t), direct tame/good formulas
when `p` is non-wild, and Dokchitser functional-equation matching for general wild primes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0` or `tVal = 1`, or `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 H138 `EulerFactor`.

## Explicit elliptic curve and Artin representation identifications

### <a name="val-identifyellipticcurveopt"></a>`identifyEllipticCurveOpt`

```sml
val identifyEllipticCurveOpt : Hgm.t * Rational.t -> Ell.curve_q option
```

`identifyEllipticCurveOpt (h, tVal)` identifies a degree-2 weight-1 hypergeometric motive `H(tVal)` with its rational elliptic curve `E_t / Q`.

Covers all classical degree-2 weight-1 families (including Legendre `([2,2],[1,1])`,
Hesse `([3],[1,1])`, `([4],[1,1])`, `([6],[1,1])`, `([4],[3])`, `([6],[3])`, and their duals/twists),
returning `SOME e` only after cross-verifying exact `Ell.ap (e, p) = Hgm.coef (h, tVal, p)` at good primes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0` or `tVal = 1`.

**Equivalents** Magma V2.30 H138 `EllipticCurve`.

### <a name="val-identifyartinrepopt"></a>`identifyArtinRepOpt`

```sml
val identifyArtinRepOpt : Hgm.t * Rational.t -> ArtinRep.t option
```

`identifyArtinRepOpt (h, tVal)` identifies a weight-0 hypergeometric motive `H(tVal)` with its explicit [`ArtinRep.t`](../../nf/sig/ARTIN_REP.md#type-t).

Covers weight-0 quadratic (`C_2`), degree-2 (`S_3`, `D_4`, `D_6`), degree-3 (`S_4`, `B_3`),
and degree-4 (`S_5`) families, returning `SOME r` only after cross-verifying exact Euler factors
against [`Hgm.eulerFactor`](../sig/HGM.md#val-eulerfactor) at good primes.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0` or `tVal = 1`.

**Equivalents** Magma V2.30 H138 `ArtinRepresentation`.

## Complete motivic L-functions and Euler factor tables

### <a name="val-lfunctionwithwildprimes"></a>`lFunctionWithWildPrimes`

```sml
val lFunctionWithWildPrimes : Hgm.t * Rational.t -> LFun.t
```

`lFunctionWithWildPrimes (h, tVal)` constructs the complete global [`LFun.t`](../sig/LFUN.md#type-t) of `H(tVal)` with repaired wild-prime Euler factors and conductor.

Uses exact elliptic-curve or Artin-representation identifications when available, falling back
to [`Hgm.toLFun`](../sig/HGM.md#val-tolfun) wild-prime functional-equation determination otherwise.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0` or `tVal = 1`.

**Equivalents** Magma V2.30 H138 [`LSeries`](../../realinf/str/LSeries.md).

### <a name="val-eulerfactortable"></a>`eulerFactorTable`

```sml
val eulerFactorTable : Hgm.t * Rational.t * IntInf.int -> (IntInf.int * RatPoly.t) list
```

`eulerFactorTable (h, tVal, primeBound)` computes `[(p, P_p(T))]` for all primes `p <= primeBound` (including wild and tame bad primes).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `tVal = 0`, `tVal = 1`, or `primeBound < 0`.

**Equivalents** Magma V2.30 H138 `EulerFactor`.

---

<sub>Generated by runedoc from lib/math/lfun/hgm\_ext\_sig.sml; do not edit.</sub>
