# signature LOCAL_GAL_REP

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; **LOCAL_GAL_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/math/padic/local\_gal\_rep\_sig.sml](../../../../../lib/math/padic/local_gal_rep_sig.sml) |

## Synopsis

```sml
signature LOCAL_GAL_REP
structure LocalGalRep :> LOCAL_GAL_REP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LocalGalRep`](../str/LocalGalRep.md) |  | [lib/math/padic/local\_gal\_rep.sml](../../../../../lib/math/padic/local_gal_rep.sml) |

Dokchitser-Dokchitser local Weil-Deligne representations `(W_{Q_p}, rho, N)`
of `Gal(Q_p-bar / Q_p)`: unramified, tame, and wild 1D characters, principal
series, Steinberg/special representations, dihedral/supercuspidal quadratic
inductions, finite local Galois representations, tensor/dual/twist/det and
Frobenius semisimplification, Artin and Swan conductors, local Euler factors,
and Deligne local root numbers and epsilon factors.

Uses Tate-Deligne conventions: local Artin reciprocity sends `p` to geometric
Frobenius `Frob_p^-1`, the additive character `psi_p(x) = exp(-2*pi*i*{x}_p)`
has conductor `0` with self-dual measure `dx(Z_p) = 1`, and `Sp(n)` has
geometric Frobenius eigenvalues `1, p^-1, ..., p^{-(n-1)}`.

**Equivalents** Magma V2.30 H58 `GaloisRepresentation`, `UnramifiedCharacter`,
`PrincipalSeries`, `SP`, `DirectSum`, `TensorProduct`, `Dual`, `Determinant`,
`Semisimplification`, `InertiaInvariants`, `Conductor`, `ConductorExponent`,
`EulerFactor`, `EpsilonFactor`, `RootNumber`.

## Contents

[Types](#types) &middot;
[Constructors](#constructors) &middot;
[Representation algebra operations](#representation-algebra-operations) &middot;
[Exact invariants, Euler factors, and Deligne epsilon / root numbers](#exact-invariants-euler-factors-and-deligne-epsilon--root-numbers)

## Interface

<pre>
signature LOCAL_GAL_REP =
sig
  type <a href="#type-rep">rep</a>
  type <a href="#type-inertia_invariants">inertia_invariants</a> = {
    <a href="#fld-inertia_invariants.inertiadim">inertiaDim</a> : int,
    <a href="#fld-inertia_invariants.monodromykerdim">monodromyKerDim</a> : int,
    <a href="#fld-inertia_invariants.frobeigenvalues">frobEigenvalues</a> : ComplexBall.t list
  }
  val <a href="#val-trivial">trivial</a> : IntInf.int -&gt; rep
  val <a href="#val-unramifiedchar">unramifiedChar</a> : IntInf.int * ComplexBall.t -&gt; rep
  val <a href="#val-unramifiedcharrat">unramifiedCharRat</a> : IntInf.int * Rational.t -&gt; rep
  val <a href="#val-cyclotomicchar">cyclotomicChar</a> : IntInf.int * int -&gt; rep
  val <a href="#val-tamechar">tameChar</a> : IntInf.int * ComplexBall.t * int * int -&gt; rep
  val <a href="#val-localchar">localChar</a> : IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -&gt; rep
  val <a href="#val-fromdirichletcharatprime">fromDirichletCharAtPrime</a> : IntInf.int * ZnStar.group * ZnStar.dchar -&gt; rep
  val <a href="#val-principalseries">principalSeries</a> : rep * rep -&gt; rep
  val <a href="#val-steinberg">steinberg</a> : IntInf.int * int -&gt; rep
  val <a href="#val-special">special</a> : int * rep -&gt; rep
  val <a href="#val-inducedquad">inducedQuad</a> : {
    <a href="#fld-inducedquad.quadfield">quadField</a> : LocalField.field,
    <a href="#fld-inducedquad.frobval">frobVal</a> : ComplexBall.t,
    <a href="#fld-inducedquad.condexp">condExp</a> : int,
    <a href="#fld-inducedquad.unitphase">unitPhase</a> : PadicExt.elt -&gt; Rational.t
  } -&gt; rep
  val <a href="#val-inducedquadunram">inducedQuadUnram</a> : LocalField.field * ComplexBall.t -&gt; rep
  val <a href="#val-inducedquadtame">inducedQuadTame</a> : {
    <a href="#fld-inducedquadtame.quadfield">quadField</a> : LocalField.field,
    <a href="#fld-inducedquadtame.frobval">frobVal</a> : ComplexBall.t,
    <a href="#fld-inducedquadtame.orderm">orderM</a> : int,
    <a href="#fld-inducedquadtame.expk">expK</a> : int
  } -&gt; rep
  val <a href="#val-fromlocalfieldregular">fromLocalFieldRegular</a> : LocalField.field -&gt; rep
  val <a href="#val-fromlocalfieldchar">fromLocalFieldChar</a> : {
    <a href="#fld-fromlocalfieldchar.localfield">localField</a> : LocalField.field,
    <a href="#fld-fromlocalfieldchar.dim">dim</a> : int,
    <a href="#fld-fromlocalfieldchar.tracevals">traceVals</a> : Rational.t vector,
    <a href="#fld-fromlocalfieldchar.frobvalsopt">frobValsOpt</a> : ComplexBall.t list option
  } -&gt; rep
  val <a href="#val-fromunrammatrices">fromUnramMatrices</a> : IntInf.int * ComplexBall.t vector vector * ComplexBall.t vector vector -&gt; rep
  val <a href="#val-directsum">directSum</a> : rep * rep -&gt; rep
  val <a href="#val-tensor">tensor</a> : rep * rep -&gt; rep
  val <a href="#val-dual">dual</a> : rep -&gt; rep
  val <a href="#val-twist">twist</a> : rep * rep -&gt; rep
  val <a href="#val-twistunram">twistUnram</a> : rep * ComplexBall.t -&gt; rep
  val <a href="#val-cyclotomictwist">cyclotomicTwist</a> : rep * int -&gt; rep
  val <a href="#val-determinant">determinant</a> : rep -&gt; rep
  val <a href="#val-frobeniussemisimplify">frobeniusSemisimplify</a> : rep -&gt; rep
  val <a href="#val-prime">prime</a> : rep -&gt; IntInf.int
  val <a href="#val-dimension">dimension</a> : rep -&gt; int
  val <a href="#val-isunramified">isUnramified</a> : rep -&gt; bool
  val <a href="#val-istamelyramified">isTamelyRamified</a> : rep -&gt; bool
  val <a href="#val-issemisimple">isSemisimple</a> : rep -&gt; bool
  val <a href="#val-inertiainvariants">inertiaInvariants</a> : int -&gt; rep -&gt; inertia_invariants
  val <a href="#val-inertiadim">inertiaDim</a> : rep -&gt; int
  val <a href="#val-inertiamonodromydim">inertiaMonodromyDim</a> : rep -&gt; int
  val <a href="#val-artinconductor">artinConductor</a> : rep -&gt; int
  val <a href="#val-swanconductor">swanConductor</a> : rep -&gt; int
  val <a href="#val-eulerfactor">eulerFactor</a> : int -&gt; rep -&gt; ComplexBall.t PolyCtx.poly
  val <a href="#val-eulerfactorratopt">eulerFactorRatOpt</a> : rep -&gt; RatPoly.t option
  val <a href="#val-epsilonfactor">epsilonFactor</a> : int -&gt; rep -&gt; ComplexBall.t
  val <a href="#val-rootnumber">rootNumber</a> : int -&gt; rep -&gt; ComplexBall.t
  val <a href="#val-detatnegone">detAtNegOne</a> : int -&gt; rep -&gt; ComplexBall.t
  val <a href="#val-archimedeanrootnumbersign">archimedeanRootNumberSign</a> : bool -&gt; ComplexBall.t
  val <a href="#val-tostring">toString</a> : rep -&gt; string
end
</pre>

## Types

### <a name="type-rep"></a>`rep`

```sml
type rep
```

Local Weil-Deligne representation `(W_{Q_p}, rho, N)` over `Q_p`.

### <a name="type-inertia_invariants"></a>`inertia_invariants`

```sml
type inertia_invariants = {
  inertiaDim : int,
  monodromyKerDim : int,
  frobEigenvalues : ComplexBall.t list
}
```

Inertia and monodromy invariants `(V^{I, N=0}, Frob_p^-1)` of a Weil-Deligne representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inertia_invariants.inertiadim"></a>`inertiaDim` | `int` | Dimension `dim V^I` of inertia invariants. |
| <a name="fld-inertia_invariants.monodromykerdim"></a>`monodromyKerDim` | `int` | Dimension `dim V^{I, N=0}` of inertia and monodromy invariants. |
| <a name="fld-inertia_invariants.frobeigenvalues"></a>`frobEigenvalues` | `ComplexBall.t list` | Geometric Frobenius eigenvalues on `V^{I, N=0}`. |

## Constructors

### <a name="val-trivial"></a>`trivial`

```sml
val trivial : IntInf.int -> rep
```

`trivial p` constructs the 1-dimensional trivial representation of `W_{Q_p}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-unramifiedchar"></a>`unramifiedChar`

```sml
val unramifiedChar : IntInf.int * ComplexBall.t -> rep
```

`unramifiedChar (p, frobVal)` constructs the unramified 1D character sending geometric Frobenius `Frob_p^-1` to complex ball `frobVal`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `frobVal` contains zero.

**Equivalents** Magma V2.30 H58 `UnramifiedCharacter`.

### <a name="val-unramifiedcharrat"></a>`unramifiedCharRat`

```sml
val unramifiedCharRat : IntInf.int * Rational.t -> rep
```

`unramifiedCharRat (p, frobVal)` constructs the unramified 1D character sending geometric Frobenius to exact rational `frobVal <> 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `frobVal = 0`.

### <a name="val-cyclotomicchar"></a>`cyclotomicChar`

```sml
val cyclotomicChar : IntInf.int * int -> rep
```

`cyclotomicChar (p, k)` constructs the `k`\-th power of the cyclotomic / norm character `|.|_p^k` (`Frob_p^-1 |-> p^(-k)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-tamechar"></a>`tameChar`

```sml
val tameChar : IntInf.int * ComplexBall.t * int * int -> rep
```

`tameChar (p, frobVal, orderM, expK)` constructs a tamely ramified character with `chi(p) = frobVal` and `chi(g) = exp(2*pi*i*expK/orderM)` on `F_p^* = <g>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `orderM < 1` or `orderM` does not divide `p - 1`.

### <a name="val-localchar"></a>`localChar`

```sml
val localChar : IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -> rep
```

`localChar (p, frobVal, znGroup, unitChar)` constructs a smooth 1D character `chi : Q_p^* -> C^*` with `chi(p) = frobVal` and `chi|_{Z_p^*} = unitChar`.

Requires `ZnStar.modulus znGroup` to be a power of `p` (`p^c`, `c >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid modulus or zero `frobVal`.

### <a name="val-fromdirichletcharatprime"></a>`fromDirichletCharAtPrime`

```sml
val fromDirichletCharAtPrime : IntInf.int * ZnStar.group * ZnStar.dchar -> rep
```

`fromDirichletCharAtPrime (p, znGroup, dirChar)` constructs the local component `chi_p` at prime `p` of global primitive Dirichlet character `dirChar`.

Normalized so the adelic product `prod_v w_v(chi_v) = 1` with [`archimedeanRootNumberSign`](#val-archimedeanrootnumbersign).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-principalseries"></a>`principalSeries`

```sml
val principalSeries : rep * rep -> rep
```

`principalSeries (chi1, chi2)` constructs the 2-dimensional principal series representation `chi1 (+) chi2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if primes differ or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either argument is not 1-dimensional.

**Equivalents** Magma V2.30 H58 `PrincipalSeries`.

### <a name="val-steinberg"></a>`steinberg`

```sml
val steinberg : IntInf.int * int -> rep
```

`steinberg (p, n)` constructs the `n`\-dimensional Steinberg / special representation `Sp(n)` with nonzero monodromy `N` for `n >= 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 H58 `SP`.

### <a name="val-special"></a>`special`

```sml
val special : int * rep -> rep
```

`special (n, baseRep)` constructs the twisted special representation `Sp(n) (x) baseRep` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 H58 `SP`.

### <a name="val-inducedquad"></a>`inducedQuad`

```sml
val inducedQuad : {
  quadField : LocalField.field,
  frobVal : ComplexBall.t,
  condExp : int,
  unitPhase : PadicExt.elt -> Rational.t
} -> rep
```

`inducedQuad {quadField, frobVal, condExp, unitPhase}` constructs the 2-dimensional dihedral/supercuspidal induction `Ind_{E/Q_p}(chi)` from quadratic `quadField`.

Here `frobVal = chi(pi_E)`, `condExp >= 0` is the conductor exponent `a_E(chi)`,
and `unitPhase u` gives `r in Q/Z` with `chi(u) = exp(2*pi*i*r)` for `u in O_E^*`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `LocalField.degree quadField <> 2` or `condExp < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inducedquad.quadfield"></a>`quadField` | `LocalField.field` |  |
| <a name="fld-inducedquad.frobval"></a>`frobVal` | `ComplexBall.t` |  |
| <a name="fld-inducedquad.condexp"></a>`condExp` | `int` |  |
| <a name="fld-inducedquad.unitphase"></a>`unitPhase` | `PadicExt.elt -> Rational.t` |  |

### <a name="val-inducedquadunram"></a>`inducedQuadUnram`

```sml
val inducedQuadUnram : LocalField.field * ComplexBall.t -> rep
```

`inducedQuadUnram (quadField, frobVal)` constructs `Ind_{E/Q_p}(chi)` for unramified character `chi(pi_E) = frobVal` on quadratic `quadField`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `LocalField.degree quadField <> 2`.

### <a name="val-inducedquadtame"></a>`inducedQuadTame`

```sml
val inducedQuadTame : {
  quadField : LocalField.field,
  frobVal : ComplexBall.t,
  orderM : int,
  expK : int
} -> rep
```

`inducedQuadTame {quadField, frobVal, orderM, expK}` constructs `Ind_{E/Q_p}(chi)` for tame `chi` of order dividing `orderM | (q_E - 1)` on quadratic `quadField`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `quadField` is not quadratic or `orderM` does not divide `q_E - 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inducedquadtame.quadfield"></a>`quadField` | `LocalField.field` |  |
| <a name="fld-inducedquadtame.frobval"></a>`frobVal` | `ComplexBall.t` |  |
| <a name="fld-inducedquadtame.orderm"></a>`orderM` | `int` |  |
| <a name="fld-inducedquadtame.expk"></a>`expK` | `int` |  |

### <a name="val-fromlocalfieldregular"></a>`fromLocalFieldRegular`

```sml
val fromLocalFieldRegular : LocalField.field -> rep
```

`fromLocalFieldRegular lf` constructs the regular Galois representation `C[Gal(lf / Q_p)]` of a Galois [`LocalField.field`](../sig/LOCAL_FIELD.md#type-field).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `lf` is not Galois over `Q_p`.

### <a name="val-fromlocalfieldchar"></a>`fromLocalFieldChar`

```sml
val fromLocalFieldChar : {
  localField : LocalField.field,
  dim : int,
  traceVals : Rational.t vector,
  frobValsOpt : ComplexBall.t list option
} -> rep
```

`fromLocalFieldChar {localField, dim, traceVals, frobValsOpt}` constructs a Galois representation factoring through Galois `localField` from exact character traces.

`traceVals` must have length `|Aut(localField)|` aligned with `#elements (LocalField.automorphismGroup localField)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromlocalfieldchar.localfield"></a>`localField` | `LocalField.field` |  |
| <a name="fld-fromlocalfieldchar.dim"></a>`dim` | `int` |  |
| <a name="fld-fromlocalfieldchar.tracevals"></a>`traceVals` | `Rational.t vector` |  |
| <a name="fld-fromlocalfieldchar.frobvalsopt"></a>`frobValsOpt` | `ComplexBall.t list option` |  |

### <a name="val-fromunrammatrices"></a>`fromUnramMatrices`

```sml
val fromUnramMatrices : IntInf.int * ComplexBall.t vector vector * ComplexBall.t vector vector -> rep
```

`fromUnramMatrices (p, frobMat, monoMat)` constructs an unramified Weil-Deligne representation from explicit geometric Frobenius and nilpotent monodromy matrices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `DimensionMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if matrices are invalid or fail `Phi * N = p^-1 * N * Phi`.

## Representation algebra operations

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : rep * rep -> rep
```

`directSum (r1, r2)` returns the direct sum `r1 (+) r2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `r1` and `r2` have different primes.

**Equivalents** Magma V2.30 H58 `DirectSum`.

### <a name="val-tensor"></a>`tensor`

```sml
val tensor : rep * rep -> rep
```

`tensor (r1, r2)` returns the tensor product `r1 (x) r2` (applying Clebsch-Gordan on `Sp(m) (x) Sp(n)` and Frobenius reciprocity on induced blocks).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if `r1` and `r2` have different primes.

**Equivalents** Magma V2.30 H58 `TensorProduct`.

### <a name="val-dual"></a>`dual`

```sml
val dual : rep -> rep
```

`dual r` returns the contragredient (dual) Weil-Deligne representation `r^v`.

**Equivalents** Magma V2.30 H58 `Dual`.

### <a name="val-twist"></a>`twist`

```sml
val twist : rep * rep -> rep
```

`twist (r, chi)` returns the twist `r (x) chi` by 1-dimensional character `chi`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if primes differ or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `dimension chi <> 1`.

### <a name="val-twistunram"></a>`twistUnram`

```sml
val twistUnram : rep * ComplexBall.t -> rep
```

`twistUnram (r, alpha)` twists `r` by the unramified character sending `Frob_p^-1 |-> alpha`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `alpha` contains zero.

### <a name="val-cyclotomictwist"></a>`cyclotomicTwist`

```sml
val cyclotomicTwist : rep * int -> rep
```

`cyclotomicTwist (r, k)` returns the Tate twist `r(k) = r (x) |.|_p^k`.

### <a name="val-determinant"></a>`determinant`

```sml
val determinant : rep -> rep
```

`determinant r` returns the 1-dimensional determinant character `det(r)`.

**Equivalents** Magma V2.30 H58 `Determinant`.

### <a name="val-frobeniussemisimplify"></a>`frobeniusSemisimplify`

```sml
val frobeniusSemisimplify : rep -> rep
```

`frobeniusSemisimplify r` replaces geometric Frobenius by its semisimple part while preserving monodromy `N`.

**Equivalents** Magma V2.30 H58 `Semisimplification`.

## Exact invariants, Euler factors, and Deligne epsilon / root numbers

### <a name="val-prime"></a>`prime`

```sml
val prime : rep -> IntInf.int
```

`prime r` returns the prime `p` of `r`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : rep -> int
```

`dimension r` returns the vector-space dimension `dim(r)`.

**Equivalents** Magma V2.30 H58 `Degree`.

### <a name="val-isunramified"></a>`isUnramified`

```sml
val isUnramified : rep -> bool
```

`isUnramified r` returns `true` iff inertia acts trivially and `N = 0` (`artinConductor r = 0`).

**Equivalents** Magma V2.30 H58 `IsUnramified`.

### <a name="val-istamelyramified"></a>`isTamelyRamified`

```sml
val isTamelyRamified : rep -> bool
```

`isTamelyRamified r` returns `true` iff wild inertia acts trivially (`swanConductor r = 0`).

**Equivalents** Magma V2.30 H58 `IsTamelyRamified`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple : rep -> bool
```

`isSemisimple r` returns `true` iff geometric Frobenius acts semisimply on `r`.

**Equivalents** Magma V2.30 H58 `IsSemisimple`.

### <a name="val-inertiainvariants"></a>`inertiaInvariants`

```sml
val inertiaInvariants : int -> rep -> inertia_invariants
```

`inertiaInvariants prec r` computes `V^I`, `V^{I, N=0}`, and the geometric Frobenius eigenvalues on `V^{I, N=0}` at `prec` bits.

**Equivalents** Magma V2.30 H58 `InertiaInvariants`.

### <a name="val-inertiadim"></a>`inertiaDim`

```sml
val inertiaDim : rep -> int
```

`inertiaDim r` returns `dim(V^I)`.

### <a name="val-inertiamonodromydim"></a>`inertiaMonodromyDim`

```sml
val inertiaMonodromyDim : rep -> int
```

`inertiaMonodromyDim r` returns `dim(V^{I, N=0})`.

### <a name="val-artinconductor"></a>`artinConductor`

```sml
val artinConductor : rep -> int
```

`artinConductor r` returns the exact Artin conductor exponent `a(r) = sw(r) + dim(V) - dim(V^{I, N=0})`.

**Equivalents** Magma V2.30 H58 `ConductorExponent`.

### <a name="val-swanconductor"></a>`swanConductor`

```sml
val swanConductor : rep -> int
```

`swanConductor r` returns the exact Swan (wild) conductor exponent `sw(r)`.

### <a name="val-eulerfactor"></a>`eulerFactor`

```sml
val eulerFactor : int -> rep -> ComplexBall.t PolyCtx.poly
```

`eulerFactor prec r` computes the local Euler polynomial `P_p(T) = det(1 - T * Frob_p^-1 | V^{I, N=0})` at `prec` bits.

**Equivalents** Magma V2.30 H58 `EulerFactor`.

### <a name="val-eulerfactorratopt"></a>`eulerFactorRatOpt`

```sml
val eulerFactorRatOpt : rep -> RatPoly.t option
```

`eulerFactorRatOpt r` returns `SOME P_p(T)` as an exact [`RatPoly.t`](../../poly/sig/RAT_POLY.md#type-t) when all Frobenius coefficients are rational, else `NONE`.

### <a name="val-epsilonfactor"></a>`epsilonFactor`

```sml
val epsilonFactor : int -> rep -> ComplexBall.t
```

`epsilonFactor prec r` computes the Deligne local constant `epsilon(r, psi_p, dx)` at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` on non-abelian high-degree Galois blocks lacking an explicit character decomposition.

**Equivalents** Magma V2.30 H58 `EpsilonFactor`.

### <a name="val-rootnumber"></a>`rootNumber`

```sml
val rootNumber : int -> rep -> ComplexBall.t
```

`rootNumber prec r` computes the normalized local root number `w(r) = epsilon(r) / |epsilon(r)|` on the unit circle at `prec` bits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` if [`epsilonFactor`](#val-epsilonfactor) is unsupported for a block.

**Equivalents** Magma V2.30 H58 `RootNumber`.

### <a name="val-detatnegone"></a>`detAtNegOne`

```sml
val detAtNegOne : int -> rep -> ComplexBall.t
```

`detAtNegOne prec r` evaluates `det(r)(-1)` at `prec` bits (the right-hand side of the local functional equation `eps(r)*eps(r^v(1)) = det(r)(-1)`).

### <a name="val-archimedeanrootnumbersign"></a>`archimedeanRootNumberSign`

```sml
val archimedeanRootNumberSign : bool -> ComplexBall.t
```

`archimedeanRootNumberSign isOdd` returns the archimedean local root number `w_oo` for `psi_oo(x) = exp(2*pi*i*x)` (`1` if even, `+i` if odd).

### <a name="val-tostring"></a>`toString`

```sml
val toString : rep -> string
```

`toString r` returns a concise human-readable ASCII summary of `r`.

---

<sub>Generated by runedoc from lib/math/padic/local\_gal\_rep\_sig.sml; do not edit.</sub>
