# signature PADIC_EXT

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; **PADIC_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 70 of 70 entries documented |
| Tests | not listed |
| Source | [lib/math/padic/padic\_ext\_sig.sml](../../../../../lib/math/padic/padic_ext_sig.sml) |

## Synopsis

```sml
signature PADIC_EXT
structure PadicExt :> PADIC_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PadicExt`](../str/PadicExt.md) |  | [lib/math/padic/padic\_ext.sml](../../../../../lib/math/padic/padic_ext.sml) |

Unramified extensions `Q_{p^f}` (Conway lifts from [`FiniteField`](../../algebra/str/FiniteField.md)) and
totally ramified Eisenstein extensions of `Q_p` / `Q_{p^f}` with exact
fixed- and free-precision arithmetic, Teichmuller lifts, Frobenius,
norm/trace/minPoly, Hensel roots/factorization, local CFT, and [`RingCtx`](../../algebra/str/RingCtx.md)
adapters.

**Equivalents** Magma V2.30 H49 `pAdicField`, `UnramifiedExtension`,
`TotallyRamifiedExtension`, `UniformizingElement`, `ResidueClassField`,
`TeichmullerLift`, `FrobeniusImage`, `Norm`, `Trace`, `MinimalPolynomial`,
`Roots`, `Factorization`, `HilbertSymbol`, `NormEquation`.

## Contents

[Types](#types) &middot;
[Field construction and structure](#field-construction-and-structure) &middot;
[Element construction and inspection](#element-construction-and-inspection) &middot;
[Field arithmetic](#field-arithmetic) &middot;
[Residue projection, Teichmuller lift, Frobenius, norm, trace, and minPoly](#residue-projection-teichmuller-lift-frobenius-norm-trace-and-minpoly) &middot;
[Polynomial roots and factorization over \`k\[x\]\`](#polynomial-roots-and-factorization-over-kx) &middot;
[Local Class Field Theory](#local-class-field-theory) &middot;
[Formatting and RingCtx / ValRing adapters](#formatting-and-ringctx--valring-adapters)

## Interface

<pre>
signature PADIC_EXT =
sig
  datatype <a href="#type-prec_mode">prec_mode</a> =
      <a href="#con-fixedprec">FixedPrec</a> of int
    | <a href="#con-freeprec">FreePrec</a> of int
  type <a href="#type-ext">ext</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-artin_symbol">artin_symbol</a> = {
    <a href="#fld-artin_symbol.istrivial">isTrivial</a> : bool,
    <a href="#fld-artin_symbol.frobexp">frobExp</a> : int,
    <a href="#fld-artin_symbol.rootofunity">rootOfUnity</a> : elt,
    <a href="#fld-artin_symbol.applyopt">applyOpt</a> : (elt -&gt; elt) option
  }
  val <a href="#val-basefield">baseField</a> : IntInf.int * prec_mode -&gt; ext
  val <a href="#val-unramified">unramified</a> : IntInf.int * int * prec_mode -&gt; ext
  val <a href="#val-unramifiedfrompoly">unramifiedFromPoly</a> : IntInf.int * IntPoly.t * prec_mode -&gt; ext
  val <a href="#val-totallyramified">totallyRamified</a> : ext * IntPoly.t -&gt; ext
  val <a href="#val-totallyramifiedover">totallyRamifiedOver</a> : ext * elt PolyCtx.poly -&gt; ext
  val <a href="#val-prime">prime</a> : ext -&gt; IntInf.int
  val <a href="#val-ramindex">ramIndex</a> : ext -&gt; int
  val <a href="#val-inertiadeg">inertiaDeg</a> : ext -&gt; int
  val <a href="#val-degree">degree</a> : ext -&gt; int
  val <a href="#val-precmode">precMode</a> : ext -&gt; prec_mode
  val <a href="#val-defaultprec">defaultPrec</a> : ext -&gt; int
  val <a href="#val-unrampoly">unramPoly</a> : ext -&gt; IntPoly.t
  val <a href="#val-unramsubfield">unramSubfield</a> : ext -&gt; ext
  val <a href="#val-eisensteinpoly">eisensteinPoly</a> : ext -&gt; elt PolyCtx.poly
  val <a href="#val-residuefield">residueField</a> : ext -&gt; FiniteField.field
  val <a href="#val-uniformizer">uniformizer</a> : ext -&gt; elt
  val <a href="#val-unramgen">unramGen</a> : ext -&gt; elt
  val <a href="#val-discval">discVal</a> : ext -&gt; int
  val <a href="#val-differentval">differentVal</a> : ext -&gt; int
  val <a href="#val-zero">zero</a> : ext * int -&gt; elt
  val <a href="#val-one">one</a> : ext -&gt; elt
  val <a href="#val-fromint">fromInt</a> : ext * IntInf.int -&gt; elt
  val <a href="#val-fromintprec">fromIntPrec</a> : ext * IntInf.int * int -&gt; elt
  val <a href="#val-fromrat">fromRat</a> : ext * Rational.t -&gt; elt
  val <a href="#val-fromratprec">fromRatPrec</a> : ext * Rational.t * int -&gt; elt
  val <a href="#val-frompadic">fromPadic</a> : ext * Padic.t -&gt; elt
  val <a href="#val-embedfromunram">embedFromUnram</a> : ext * elt -&gt; elt
  val <a href="#val-fromtowercoeffs">fromTowerCoeffs</a> : ext * IntInf.int vector vector * int -&gt; elt
  val <a href="#val-tounitcoeffs">toUnitCoeffs</a> : ext * elt -&gt; IntInf.int vector vector
  val <a href="#val-iszero">isZero</a> : elt -&gt; bool
  val <a href="#val-valuation">valuation</a> : elt -&gt; int
  val <a href="#val-ratvaluation">ratValuation</a> : ext * elt -&gt; Rational.t
  val <a href="#val-relprec">relPrec</a> : elt -&gt; int
  val <a href="#val-absprec">absPrec</a> : elt -&gt; int
  val <a href="#val-changeprec">changePrec</a> : ext * elt * int -&gt; elt
  val <a href="#val-equaltoprec">equalToPrec</a> : ext * elt * elt * int -&gt; bool
  val <a href="#val-add">add</a> : ext * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : ext * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : ext * elt -&gt; elt
  val <a href="#val-mul">mul</a> : ext * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : ext * elt -&gt; elt
  val <a href="#val-divf">divF</a> : ext * elt * elt -&gt; elt
  val <a href="#val-pow">pow</a> : ext * elt * IntInf.int -&gt; elt
  val <a href="#val-sqrtopt">sqrtOpt</a> : ext * elt -&gt; elt option
  val <a href="#val-reducetoresidue">reduceToResidue</a> : ext * elt -&gt; FiniteField.elt
  val <a href="#val-liftfromresidue">liftFromResidue</a> : ext * FiniteField.elt -&gt; elt
  val <a href="#val-teichmuller">teichmuller</a> : ext * elt -&gt; elt
  val <a href="#val-frobenius">frobenius</a> : ext * elt * int -&gt; elt
  val <a href="#val-norm">norm</a> : ext * elt -&gt; Padic.t
  val <a href="#val-trace">trace</a> : ext * elt -&gt; Padic.t
  val <a href="#val-charpoly">charPoly</a> : ext * elt -&gt; Padic.t PolyCtx.poly
  val <a href="#val-minpoly">minPoly</a> : ext * elt -&gt; Padic.t PolyCtx.poly
  val <a href="#val-evalpoly">evalPoly</a> : ext * elt PolyCtx.poly * elt -&gt; elt
  val <a href="#val-roots">roots</a> : ext * elt PolyCtx.poly -&gt; (elt * int) list
  val <a href="#val-factor">factor</a> : ext * elt PolyCtx.poly -&gt; elt * (elt PolyCtx.poly * int) list
  val <a href="#val-hilbertsymbol">hilbertSymbol</a> : ext * elt * elt -&gt; int
  val <a href="#val-tamehilbertsymbol">tameHilbertSymbol</a> : ext * elt * elt * int -&gt; elt
  val <a href="#val-islocalnorm">isLocalNorm</a> : ext * Padic.t -&gt; bool
  val <a href="#val-normgroupindex">normGroupIndex</a> : ext -&gt; int
  val <a href="#val-localconductor">localConductor</a> : ext -&gt; int
  val <a href="#val-localartinsymbol">localArtinSymbol</a> : ext * Padic.t -&gt; artin_symbol
  val <a href="#val-tostring">toString</a> : ext * elt -&gt; string
  val <a href="#val-fieldctx">fieldCtx</a> : ext -&gt; elt RingCtx.field_ctx
  val <a href="#val-valuedfieldctx">valuedFieldCtx</a> : ext -&gt; elt RingCtx.valued_field_ctx
  val <a href="#val-valringdivrem">valRingDivRem</a> : ext * elt * elt -&gt; elt * elt
  val <a href="#val-valringeuclideanctx">valRingEuclideanCtx</a> : ext -&gt; elt RingCtx.euclidean_ctx
end
</pre>

## Types

### <a name="type-prec_mode"></a>`prec_mode`

```sml
datatype prec_mode =
    FixedPrec of int
  | FreePrec of int
```

Precision tracking mode in uniformizer (`pi`) digits.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fixedprec"></a>`FixedPrec` | `int` | Fixed precision cap `N >= 1` in uniformizer digits. |
| <a name="con-freeprec"></a>`FreePrec` | `int` | Free precision with default `N >= 1` for exact embeddings. |

### <a name="type-ext"></a>`ext`

```sml
type ext
```

Handle for a standard local field tower `Q_p <= K_ur <= L`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Truncated element of a local extension `L` with exact uniformizer valuation and relative precision.

### <a name="type-artin_symbol"></a>`artin_symbol`

```sml
type artin_symbol = {
  isTrivial : bool,
  frobExp : int,
  rootOfUnity : elt,
  applyOpt : (elt -> elt) option
}
```

Result of evaluating the local Artin reciprocity map `theta_L(x)` on `x in Q_p^*`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-artin_symbol.istrivial"></a>`isTrivial` | `bool` | `true` iff `x` lies in `N_{L/Q_p}(L^x)`. |
| <a name="fld-artin_symbol.frobexp"></a>`frobExp` | `int` | Frobenius exponent `v_p(x) mod f` on `K_ur / Q_p`. |
| <a name="fld-artin_symbol.rootofunity"></a>`rootOfUnity` | `elt` | Kummer root-of-unity factor on `pi` when `L` is tame Kummer, else `1`. |
| <a name="fld-artin_symbol.applyopt"></a>`applyOpt` | `(elt -> elt) option` | Explicit automorphism action on `L` for abelian unramified, quadratic, and Kummer-tame extensions. |

## Field construction and structure

### <a name="val-basefield"></a>`baseField`

```sml
val baseField : IntInf.int * prec_mode -> ext
```

`baseField (p, mode)` constructs the base local field `Q_p` under precision mode `mode`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or `Precision` if precision is `< 1`.

**Equivalents** Magma V2.30 H49 `pAdicField`.

### <a name="val-unramified"></a>`unramified`

```sml
val unramified : IntInf.int * int * prec_mode -> ext
```

`unramified (p, f, mode)` constructs the unramified extension `Q_{p^f}` via the lifted Conway polynomial of `FiniteField.init (p, f)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `f < 1`, or `Precision` if precision is `< 1`.

**Equivalents** Magma V2.30 H49 `UnramifiedExtension`.

### <a name="val-unramifiedfrompoly"></a>`unramifiedFromPoly`

```sml
val unramifiedFromPoly : IntInf.int * IntPoly.t * prec_mode -> ext
```

`unramifiedFromPoly (p, poly, mode)` constructs an unramified extension of `Q_p` from monic `poly` irreducible modulo `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Precision`.

**Equivalents** Magma V2.30 H49 `UnramifiedExtension`.

### <a name="val-totallyramified"></a>`totallyRamified`

```sml
val totallyRamified : ext * IntPoly.t -> ext
```

`totallyRamified (base, eisenPoly)` constructs a totally ramified extension `base[pi]/(eisenPoly)` from a monic Eisenstein integer polynomial.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `base` is already ramified or `eisenPoly` is not monic Eisenstein at `prime base`.

**Equivalents** Magma V2.30 H49 `TotallyRamifiedExtension`.

### <a name="val-totallyramifiedover"></a>`totallyRamifiedOver`

```sml
val totallyRamifiedOver : ext * elt PolyCtx.poly -> ext
```

`totallyRamifiedOver (base, eisenPoly)` constructs `base[pi]/(eisenPoly)` from a monic Eisenstein polynomial with coefficients in unramified `base`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `base` is already ramified or `eisenPoly` is not monic Eisenstein.

**Equivalents** Magma V2.30 H49 `TotallyRamifiedExtension`.

### <a name="val-prime"></a>`prime`

```sml
val prime : ext -> IntInf.int
```

`prime k` returns the residue characteristic prime `p` of `k`.

### <a name="val-ramindex"></a>`ramIndex`

```sml
val ramIndex : ext -> int
```

`ramIndex k` returns the ramification index `e = [k : K_ur]`.

**Equivalents** Magma V2.30 H49 `RamificationIndex`.

### <a name="val-inertiadeg"></a>`inertiaDeg`

```sml
val inertiaDeg : ext -> int
```

`inertiaDeg k` returns the inertia degree `f = [K_ur : Q_p]`.

**Equivalents** Magma V2.30 H49 `InertiaDegree`.

### <a name="val-degree"></a>`degree`

```sml
val degree : ext -> int
```

`degree k` returns the absolute degree `e * f = [k : Q_p]`.

**Equivalents** Magma V2.30 H49 `Degree`.

### <a name="val-precmode"></a>`precMode`

```sml
val precMode : ext -> prec_mode
```

`precMode k` returns the precision tracking mode of `k`.

### <a name="val-defaultprec"></a>`defaultPrec`

```sml
val defaultPrec : ext -> int
```

`defaultPrec k` returns the default precision in uniformizer digits of `k`.

### <a name="val-unrampoly"></a>`unramPoly`

```sml
val unramPoly : ext -> IntPoly.t
```

`unramPoly k` returns the monic integer polynomial defining the maximal unramified subfield `K_ur / Q_p`.

### <a name="val-unramsubfield"></a>`unramSubfield`

```sml
val unramSubfield : ext -> ext
```

`unramSubfield k` returns the handle for the maximal unramified subextension `K_ur / Q_p` of `k`.

### <a name="val-eisensteinpoly"></a>`eisensteinPoly`

```sml
val eisensteinPoly : ext -> elt PolyCtx.poly
```

`eisensteinPoly k` returns the monic Eisenstein polynomial defining `k / K_ur` with coefficients in `K_ur`.

### <a name="val-residuefield"></a>`residueField`

```sml
val residueField : ext -> FiniteField.field
```

`residueField k` returns the residue finite field `O_k / (pi) = F_{p^f}`.

**Equivalents** Magma V2.30 H49 `ResidueClassField`.

### <a name="val-uniformizer"></a>`uniformizer`

```sml
val uniformizer : ext -> elt
```

`uniformizer k` returns the canonical uniformizer `pi` of `k` (`p` when unramified).

**Equivalents** Magma V2.30 H49 `UniformizingElement`.

### <a name="val-unramgen"></a>`unramGen`

```sml
val unramGen : ext -> elt
```

`unramGen k` returns the canonical generator `t` of the maximal unramified subextension `K_ur <= k`.

### <a name="val-discval"></a>`discVal`

```sml
val discVal : ext -> int
```

`discVal k` returns the exact `p`\-adic valuation `v_p(Disc(k / Q_p))` of the field discriminant.

### <a name="val-differentval"></a>`differentVal`

```sml
val differentVal : ext -> int
```

`differentVal k` returns the exact `pi`\-adic valuation `v_k(D_{k / Q_p})` of the different ideal.

## Element construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : ext * int -> elt
```

`zero (k, valn)` returns zero `O(pi^valn)` in `k`.

### <a name="val-one"></a>`one`

```sml
val one : ext -> elt
```

`one k` returns `1` at `defaultPrec k` in `k`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : ext * IntInf.int -> elt
```

`fromInt (k, n)` embeds integer `n` into `k` at `defaultPrec k`.

### <a name="val-fromintprec"></a>`fromIntPrec`

```sml
val fromIntPrec : ext * IntInf.int * int -> elt
```

`fromIntPrec (k, n, relPrec)` embeds integer `n` into `k` with `relPrec >= 1` uniformizer digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `relPrec < 1`.

### <a name="val-fromrat"></a>`fromRat`

```sml
val fromRat : ext * Rational.t -> elt
```

`fromRat (k, r)` embeds exact rational `r` into `k` at `defaultPrec k`.

### <a name="val-fromratprec"></a>`fromRatPrec`

```sml
val fromRatPrec : ext * Rational.t * int -> elt
```

`fromRatPrec (k, r, relPrec)` embeds exact rational `r` into `k` with `relPrec >= 1` uniformizer digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `relPrec < 1`.

### <a name="val-frompadic"></a>`fromPadic`

```sml
val fromPadic : ext * Padic.t -> elt
```

`fromPadic (k, x)` embeds `x in Q_p` into `k` scaling valuation and precision by `ramIndex k`.

### <a name="val-embedfromunram"></a>`embedFromUnram`

```sml
val embedFromUnram : ext * elt -> elt
```

`embedFromUnram (k, x)` embeds an element `x` of `unramSubfield k` into `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `x` has incompatible coordinates.

### <a name="val-fromtowercoeffs"></a>`fromTowerCoeffs`

```sml
val fromTowerCoeffs : ext * IntInf.int vector vector * int -> elt
```

`fromTowerCoeffs (k, coeffs, relPrec)` builds `sum_{i=0}^{e-1} (sum_{j=0}^{f-1} coeffs[i][j] * t^j) * pi^i` at `relPrec` uniformizer digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Precision` on invalid shape or precision.

### <a name="val-tounitcoeffs"></a>`toUnitCoeffs`

```sml
val toUnitCoeffs : ext * elt -> IntInf.int vector vector
```

`toUnitCoeffs (k, x)` returns the canonical `e`\-by-`f` integer coefficient matrix of the unit part of `x` (all zeros if `isZero x`).

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : elt -> bool
```

`isZero x` returns `true` iff `x` represents `O(pi^v)`.

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : elt -> int
```

`valuation x` returns the exact uniformizer valuation `v_k(x)` (exponent `v` for `O(pi^v)`).

**Equivalents** Magma V2.30 H49 `Valuation`.

### <a name="val-ratvaluation"></a>`ratValuation`

```sml
val ratValuation : ext * elt -> Rational.t
```

`ratValuation (k, x)` returns the normalized `Q_p`\-valuation `v_p(x) = v_k(x) / e`.

### <a name="val-relprec"></a>`relPrec`

```sml
val relPrec : elt -> int
```

`relPrec x` returns the number of significant uniformizer digits (`0` for zero).

**Equivalents** Magma V2.30 H49 `RelativePrecision`.

### <a name="val-absprec"></a>`absPrec`

```sml
val absPrec : elt -> int
```

`absPrec x` returns `valuation x + relPrec x`.

**Equivalents** Magma V2.30 H49 `AbsolutePrecision`.

### <a name="val-changeprec"></a>`changePrec`

```sml
val changePrec : ext * elt * int -> elt
```

`changePrec (k, x, newRelPrec)` truncates or zero-extends `x` to `newRelPrec >= 0` uniformizer digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `newRelPrec < 0`.

**Equivalents** Magma V2.30 H49 `ChangePrecision`.

### <a name="val-equaltoprec"></a>`equalToPrec`

```sml
val equalToPrec : ext * elt * elt * int -> bool
```

`equalToPrec (k, a, b, targetAbs)` returns `true` iff `valuation (sub (k, a, b)) >= targetAbs`.

## Field arithmetic

### <a name="val-add"></a>`add`

```sml
val add : ext * elt * elt -> elt
```

`add (k, a, b)` computes `a + b` in `k`.

### <a name="val-sub"></a>`sub`

```sml
val sub : ext * elt * elt -> elt
```

`sub (k, a, b)` computes `a - b` in `k`.

### <a name="val-neg"></a>`neg`

```sml
val neg : ext * elt -> elt
```

`neg (k, a)` computes `-a` in `k`.

### <a name="val-mul"></a>`mul`

```sml
val mul : ext * elt * elt -> elt
```

`mul (k, a, b)` computes `a * b` in `k`.

### <a name="val-inv"></a>`inv`

```sml
val inv : ext * elt -> elt
```

`inv (k, a)` computes `a^-1` in `k` via quadratic Hensel lifting.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a`.

### <a name="val-divf"></a>`divF`

```sml
val divF : ext * elt * elt -> elt
```

`divF (k, a, b)` computes `a / b` in `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero b`.

### <a name="val-pow"></a>`pow`

```sml
val pow : ext * elt * IntInf.int -> elt
```

`pow (k, a, n)` computes `a^n` for signed integer `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a` and `n < 0`.

### <a name="val-sqrtopt"></a>`sqrtOpt`

```sml
val sqrtOpt : ext * elt -> elt option
```

`sqrtOpt (k, a)` returns `SOME s` with `s^2 = a` in `k`, or `NONE` if `a` is not a square in `k`.

**Equivalents** Magma V2.30 H49 `SquareRoot`, `IsSquare`.

## Residue projection, Teichmuller lift, Frobenius, norm, trace, and minPoly

### <a name="val-reducetoresidue"></a>`reduceToResidue`

```sml
val reduceToResidue : ext * elt -> FiniteField.elt
```

`reduceToResidue (k, x)` projects an integral element `x` (`valuation x >= 0`) to `residueField k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation x < 0`.

**Equivalents** Magma V2.30 H49 `ResidueClassField`.

### <a name="val-liftfromresidue"></a>`liftFromResidue`

```sml
val liftFromResidue : ext * FiniteField.elt -> elt
```

`liftFromResidue (k, r)` lifts a residue field element `r` into `O_k` at `defaultPrec k`.

### <a name="val-teichmuller"></a>`teichmuller`

```sml
val teichmuller : ext * elt -> elt
```

`teichmuller (k, x)` computes the unique `(p^f - 1)`\-st root of unity (or `0`) in `O_k` congruent to `x` modulo `pi`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation x < 0`.

**Equivalents** Magma V2.30 H49 `TeichmullerLift`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : ext * elt * int -> elt
```

`frobenius (k, x, m)` applies the `m`\-th power of the canonical Frobenius lift on unramified `k` (or ramified `k` with `Q_p`\-defined Eisenstein polynomial).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k` is ramified with a non-Frobenius-invariant Eisenstein polynomial.

**Equivalents** Magma V2.30 H49 `FrobeniusImage`.

### <a name="val-norm"></a>`norm`

```sml
val norm : ext * elt -> Padic.t
```

`norm (k, x)` computes the absolute norm `N_{k / Q_p}(x)` in `Q_p`.

**Equivalents** Magma V2.30 H49 `Norm`.

### <a name="val-trace"></a>`trace`

```sml
val trace : ext * elt -> Padic.t
```

`trace (k, x)` computes the absolute trace `Tr_{k / Q_p}(x)` in `Q_p`.

**Equivalents** Magma V2.30 H49 `Trace`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : ext * elt -> Padic.t PolyCtx.poly
```

`charPoly (k, x)` computes the monic characteristic polynomial of `x` over `Q_p`.

**Equivalents** Magma V2.30 H49 `CharacteristicPolynomial`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : ext * elt -> Padic.t PolyCtx.poly
```

`minPoly (k, x)` computes the monic minimal polynomial of `x` over `Q_p`.

**Equivalents** Magma V2.30 H49 `MinimalPolynomial`.

## Polynomial roots and factorization over \`k\[x\]\`

### <a name="val-evalpoly"></a>`evalPoly`

```sml
val evalPoly : ext * elt PolyCtx.poly * elt -> elt
```

`evalPoly (k, poly, x)` evaluates `poly(x)` in `k` via Horner's rule.

### <a name="val-roots"></a>`roots`

```sml
val roots : ext * elt PolyCtx.poly -> (elt * int) list
```

`roots (k, poly)` computes all roots of `poly` in `k` with multiplicities via Panayi Newton-polygon descent and Hensel lifting.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `poly` is zero.

**Equivalents** Magma V2.30 H49 `Roots`.

### <a name="val-factor"></a>`factor`

```sml
val factor : ext * elt PolyCtx.poly -> elt * (elt PolyCtx.poly * int) list
```

`factor (k, poly)` factors `poly` over `k[x]` into `(leadCoeff, [(monicIrred, mult)])` via Newton-polygon splitting, Hensel lifting, and Trager norm reduction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `poly` is zero.

**Equivalents** Magma V2.30 H49 `Factorization`.

## Local Class Field Theory

### <a name="val-hilbertsymbol"></a>`hilbertSymbol`

```sml
val hilbertSymbol : ext * elt * elt -> int
```

`hilbertSymbol (k, a, b)` computes the exact quadratic Hilbert symbol `(a, b)_k` in `{~1, 1}` over any local field `k / Q_p` (including `p = 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a` or `isZero b`.

**Equivalents** Magma V2.30 H49 `HilbertSymbol`.

### <a name="val-tamehilbertsymbol"></a>`tameHilbertSymbol`

```sml
val tameHilbertSymbol : ext * elt * elt * int -> elt
```

`tameHilbertSymbol (k, a, b, m)` computes the `m`\-th power tame Hilbert symbol `(a, b)_{k, m}` in `mu_m(k)` when `m | (p^f - 1)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a` or `b` is zero, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 1` or `m` does not divide `p^f - 1`.

### <a name="val-islocalnorm"></a>`isLocalNorm`

```sml
val isLocalNorm : ext * Padic.t -> bool
```

`isLocalNorm (k, x)` returns `true` iff `x in Q_p^x` lies in the norm group `N_{k / Q_p}(k^x)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `Padic.isZero x`.

**Equivalents** Magma V2.30 H49 `IsLocalNorm`, `NormEquation`.

### <a name="val-normgroupindex"></a>`normGroupIndex`

```sml
val normGroupIndex : ext -> int
```

`normGroupIndex k` returns the exact local CFT norm index `[Q_p^x : N_{k / Q_p}(k^x)] = [k^ab : Q_p]`.

### <a name="val-localconductor"></a>`localConductor`

```sml
val localConductor : ext -> int
```

`localConductor k` returns the exact conductor exponent `c >= 0` of `k^ab / Q_p` (smallest `c` with `1 + p^c Z_p <= N_{k / Q_p}(k^x)`).

### <a name="val-localartinsymbol"></a>`localArtinSymbol`

```sml
val localArtinSymbol : ext * Padic.t -> artin_symbol
```

`localArtinSymbol (k, x)` evaluates the local Artin reciprocity symbol `theta_k(x)` for `x in Q_p^*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `Padic.isZero x`.

## Formatting and RingCtx / ValRing adapters

### <a name="val-tostring"></a>`toString`

```sml
val toString : ext * elt -> string
```

`toString (k, x)` formats `x` in readable ASCII `pi`\-adic notation.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : ext -> elt RingCtx.field_ctx
```

`fieldCtx k` exposes `k` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-valuedfieldctx"></a>`valuedFieldCtx`

```sml
val valuedFieldCtx : ext -> elt RingCtx.valued_field_ctx
```

`valuedFieldCtx k` exposes `k` as a first-class [`RingCtx.valued_field_ctx`](../../algebra/sig/RING_CTX.md#type-valued_field_ctx).

### <a name="val-valringdivrem"></a>`valRingDivRem`

```sml
val valRingDivRem : ext * elt * elt -> elt * elt
```

`valRingDivRem (k, a, b)` computes Euclidean `(q, r)` in the valuation ring `O_k` with `a = q * b + r` and `r = 0` or `v_k(r) < v_k(b)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `a` or `b` is not integral, or `DivByZero` if `isZero b`.

**Equivalents** Magma V2.30 H49 `ValuationRing`.

### <a name="val-valringeuclideanctx"></a>`valRingEuclideanCtx`

```sml
val valRingEuclideanCtx : ext -> elt RingCtx.euclidean_ctx
```

`valRingEuclideanCtx k` exposes the valuation ring `O_k` as a first-class [`RingCtx.euclidean_ctx`](../../algebra/sig/RING_CTX.md#type-euclidean_ctx).

**Equivalents** Magma V2.30 H49 `ValuationRing`, `IntegerRing`.

---

<sub>Generated by runedoc from lib/math/padic/padic\_ext\_sig.sml; do not edit.</sub>
