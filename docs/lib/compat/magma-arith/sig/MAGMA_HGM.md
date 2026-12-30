# signature MAGMA_HGM

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_HGM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun_sig.sml) |

## Synopsis

```sml
signature MAGMA_HGM
structure MagmaHgm :> MAGMA_HGM where type hgm = Hgm.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaHgm`](../str/MagmaHgm.md) | Magma V2.30 typed Hypergeometric Motives compatibility facade (`H138`). | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

Magma V2.30 Hypergeometric Motives compatibility facade (`H138`).

**Equivalents** Magma V2.30 `H138` ([`HypergeometricData`](#val-hypergeometricdata), [`AlphaBetaData`](#val-alphabetadata),
[`GammaList`](#val-gammalist), [`CyclotomicData`](#val-cyclotomicdata), [`PossibleHypergeometricData`](#val-possiblehypergeometricdata), [`WildPrimes`](#val-wildprimes),
[`TamePrimes`](#val-tameprimes), [`BadPrimes`](#val-badprimes), [`EulerFactor`](#val-eulerfactor), [`EllipticCurve`](#val-ellipticcurve),
[`ArtinRepresentation`](#val-artinrepresentation), [`LSeries`](#val-lseries)).

## Interface

<pre>
signature MAGMA_HGM =
sig
  type <a href="#type-hgm">hgm</a>
  type <a href="#type-local_data">local_data</a> = HgmExt.local_data
  val <a href="#val-hypergeometricdata">HypergeometricData</a> : int list * int list -&gt; hgm
  val <a href="#val-alphabetadata">AlphaBetaData</a> : hgm -&gt; Rational.t vector * Rational.t vector
  val <a href="#val-gammalist">GammaList</a> : hgm -&gt; (int * int) list
  val <a href="#val-cyclotomicdata">CyclotomicData</a> : hgm -&gt; int list * int list
  val <a href="#val-parameters">Parameters</a> : hgm -&gt; {<a href="#fld-parameters.degree">degree</a> : int, <a href="#fld-parameters.weight">weight</a> : int, <a href="#fld-parameters.hodge">hodge</a> : int vector, <a href="#fld-parameters.mconst">mConst</a> : Rational.t}
  val <a href="#val-issymmetrical">IsSymmetrical</a> : hgm -&gt; bool
  val <a href="#val-twist">Twist</a> : hgm * IntInf.int -&gt; hgm
  val <a href="#val-possiblehypergeometricdata">PossibleHypergeometricData</a> : int * int option -&gt; hgm list
  val <a href="#val-traceoffrobenius">TraceOfFrobenius</a> : hgm * Rational.t * IntInf.int -&gt; IntInf.int
  val <a href="#val-frobeniustraces">FrobeniusTraces</a> : hgm * Rational.t * int -&gt; IntInf.int vector
  val <a href="#val-eulerfactor">EulerFactor</a> : hgm * Rational.t * IntInf.int -&gt; IntPoly.t
  val <a href="#val-lseriesraw">LSeriesRaw</a> : hgm * Rational.t -&gt; LFun.t
  val <a href="#val-wildprimes">WildPrimes</a> : hgm -&gt; IntInf.int list
  val <a href="#val-tameprimes">TamePrimes</a> : hgm * Rational.t -&gt; IntInf.int list
  val <a href="#val-badprimes">BadPrimes</a> : hgm * Rational.t -&gt; IntInf.int list
  val <a href="#val-wildlocaldata">WildLocalData</a> : hgm * Rational.t * IntInf.int -&gt; local_data
  val <a href="#val-ellipticcurve">EllipticCurve</a> : hgm * Rational.t -&gt; Ell.curve_q option
  val <a href="#val-artinrepresentation">ArtinRepresentation</a> : hgm * Rational.t -&gt; ArtinRep.t option
  val <a href="#val-lseries">LSeries</a> : hgm * Rational.t -&gt; LFun.t
  val <a href="#val-eulerfactortable">EulerFactorTable</a> : hgm * Rational.t * IntInf.int -&gt; (IntInf.int * RatPoly.t) list
end
</pre>

### <a name="type-hgm"></a>`hgm`

```sml
type hgm
```

Hypergeometric motive family handle ([`Hgm.t`](../../../math/lfun/sig/HGM.md#type-t), refined via `where type`).

### <a name="type-local_data"></a>`local_data`

```sml
type local_data = HgmExt.local_data
```

Local Euler factor and conductor exponent data ([`HgmExt.local_data`](../../../math/lfun/sig/HGM_EXT.md#type-local_data)).

### <a name="val-hypergeometricdata"></a>`HypergeometricData`

```sml
val HypergeometricData : int list * int list -> hgm
```

`HypergeometricData (cycloA, cycloB)` initializes a hypergeometric motive from cyclotomic lists.

### <a name="val-alphabetadata"></a>`AlphaBetaData`

```sml
val AlphaBetaData : hgm -> Rational.t vector * Rational.t vector
```

`AlphaBetaData h` returns sorted rational parameter vectors `(alpha, beta)`.

### <a name="val-gammalist"></a>`GammaList`

```sml
val GammaList : hgm -> (int * int) list
```

`GammaList h` returns signed integer Gamma-factor exponents `(v, gamma_v)`.

### <a name="val-cyclotomicdata"></a>`CyclotomicData`

```sml
val CyclotomicData : hgm -> int list * int list
```

`CyclotomicData h` returns the cyclotomic index lists `(A, B)`.

### <a name="val-parameters"></a>`Parameters`

```sml
val Parameters : hgm -> {degree : int, weight : int, hodge : int vector, mConst : Rational.t}
```

`Parameters h` returns `{degree, weight, hodge, mConst}` of `h`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parameters.degree"></a>`degree` | `int` |  |
| <a name="fld-parameters.weight"></a>`weight` | `int` |  |
| <a name="fld-parameters.hodge"></a>`hodge` | `int vector` |  |
| <a name="fld-parameters.mconst"></a>`mConst` | `Rational.t` |  |

### <a name="val-issymmetrical"></a>`IsSymmetrical`

```sml
val IsSymmetrical : hgm -> bool
```

`IsSymmetrical h` tests whether `h` is self-twist symmetrical.

### <a name="val-twist"></a>`Twist`

```sml
val Twist : hgm * IntInf.int -> hgm
```

`Twist (h, d)` twists hypergeometric motive `h` by quadratic discriminant `d`.

### <a name="val-possiblehypergeometricdata"></a>`PossibleHypergeometricData`

```sml
val PossibleHypergeometricData : int * int option -> hgm list
```

`PossibleHypergeometricData (deg, weightOpt)` enumerates irreducible families of degree `deg`.

### <a name="val-traceoffrobenius"></a>`TraceOfFrobenius`

```sml
val TraceOfFrobenius : hgm * Rational.t * IntInf.int -> IntInf.int
```

`TraceOfFrobenius (h, tVal, p)` computes the Frobenius trace `a_p(H(tVal))`.

### <a name="val-frobeniustraces"></a>`FrobeniusTraces`

```sml
val FrobeniusTraces : hgm * Rational.t * int -> IntInf.int vector
```

`FrobeniusTraces (h, tVal, maxN)` computes `[a_1, ..., a_maxN]` of `H(tVal)`.

### <a name="val-eulerfactor"></a>`EulerFactor`

```sml
val EulerFactor : hgm * Rational.t * IntInf.int -> IntPoly.t
```

`EulerFactor (h, tVal, p)` computes the local Euler factor `L_p(H(tVal), T) in Z[T]`.

### <a name="val-lseriesraw"></a>`LSeriesRaw`

```sml
val LSeriesRaw : hgm * Rational.t -> LFun.t
```

`LSeriesRaw (h, tVal)` constructs the global [`LFun.t`](../../../math/lfun/sig/LFUN.md#type-t) directly via [`Hgm.toLFun`](../../../math/lfun/sig/HGM.md#val-tolfun).

### <a name="val-wildprimes"></a>`WildPrimes`

```sml
val WildPrimes : hgm -> IntInf.int list
```

`WildPrimes h` returns all wild primes dividing cyclotomic parameter denominators of `h`.

### <a name="val-tameprimes"></a>`TamePrimes`

```sml
val TamePrimes : hgm * Rational.t -> IntInf.int list
```

`TamePrimes (h, tVal)` returns all tame bad primes of `H(tVal)`.

### <a name="val-badprimes"></a>`BadPrimes`

```sml
val BadPrimes : hgm * Rational.t -> IntInf.int list
```

`BadPrimes (h, tVal)` returns the sorted union of wild and tame bad primes of `H(tVal)`.

### <a name="val-wildlocaldata"></a>`WildLocalData`

```sml
val WildLocalData : hgm * Rational.t * IntInf.int -> local_data
```

`WildLocalData (h, tVal, p)` determines local conductor exponent and Euler factor at `p`.

### <a name="val-ellipticcurve"></a>`EllipticCurve`

```sml
val EllipticCurve : hgm * Rational.t -> Ell.curve_q option
```

`EllipticCurve (h, tVal)` identifies a degree-2 weight-1 motive with its rational elliptic curve.

### <a name="val-artinrepresentation"></a>`ArtinRepresentation`

```sml
val ArtinRepresentation : hgm * Rational.t -> ArtinRep.t option
```

`ArtinRepresentation (h, tVal)` identifies a weight-0 motive with its explicit [`ArtinRep.t`](../../../math/nf/sig/ARTIN_REP.md#type-t).

### <a name="val-lseries"></a>`LSeries`

```sml
val LSeries : hgm * Rational.t -> LFun.t
```

`LSeries (h, tVal)` constructs the complete global [`LFun.t`](../../../math/lfun/sig/LFUN.md#type-t) with repaired wild-prime Euler factors.

### <a name="val-eulerfactortable"></a>`EulerFactorTable`

```sml
val EulerFactorTable : hgm * Rational.t * IntInf.int -> (IntInf.int * RatPoly.t) list
```

`EulerFactorTable (h, tVal, primeBound)` computes `[(p, P_p(T))]` for all primes `p <= primeBound`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml; do not edit.</sub>
