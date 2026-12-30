# signature MAGMA_GAL_REP

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GAL_REP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_loc\_sig.sml](../../../../../lib/compat/magma/fields/magma_rng_loc_sig.sml) |

## Synopsis

```sml
signature MAGMA_GAL_REP
structure MagmaGalRep :> MAGMA_GAL_REP where type rep = LocalGalRep.rep
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGalRep`](../str/MagmaGalRep.md) | Magma V2.30 typed Local Galois Representations compatibility facade (`H58`). | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../../lib/compat/magma/fields/magma_rng_loc.sml) |

Magma V2.30 Local Galois Representations compatibility facade (`H58`).

**Equivalents** Magma V2.30 H58 `GaloisRepresentation`, [`UnramifiedCharacter`](#val-unramifiedcharacter),
[`PrincipalSeries`](#val-principalseries), [`SP`](#val-sp), [`DirectSum`](#val-directsum), [`TensorProduct`](#val-tensorproduct), [`Dual`](#val-dual),
[`Determinant`](#val-determinant), [`Semisimplification`](#val-semisimplification), [`InertiaInvariants`](#val-inertiainvariants),
[`ConductorExponent`](#val-conductorexponent), [`EulerFactor`](#val-eulerfactor), [`EpsilonFactor`](#val-epsilonfactor), [`RootNumber`](#val-rootnumber).

## Interface

<pre>
signature MAGMA_GAL_REP =
sig
  type <a href="#type-rep">rep</a>
  type <a href="#type-inertia_invariants">inertia_invariants</a> = LocalGalRep.inertia_invariants
  val <a href="#val-trivialrepresentation">TrivialRepresentation</a> : IntInf.int -&gt; rep
  val <a href="#val-unramifiedcharacter">UnramifiedCharacter</a> : IntInf.int * ComplexBall.t -&gt; rep
  val <a href="#val-cyclotomiccharacter">CyclotomicCharacter</a> : IntInf.int * int -&gt; rep
  val <a href="#val-tamecharacter">TameCharacter</a> : IntInf.int * ComplexBall.t * int * int -&gt; rep
  val <a href="#val-localcharacter">LocalCharacter</a> : IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -&gt; rep
  val <a href="#val-fromdirichletcharatprime">FromDirichletCharAtPrime</a> : IntInf.int * ZnStar.group * ZnStar.dchar -&gt; rep
  val <a href="#val-principalseries">PrincipalSeries</a> : rep * rep -&gt; rep
  val <a href="#val-sp">SP</a> : IntInf.int * int -&gt; rep
  val <a href="#val-specialrepresentation">SpecialRepresentation</a> : int * rep -&gt; rep
  val <a href="#val-inducedquadraticunramified">InducedQuadraticUnramified</a> : LocalField.field * ComplexBall.t -&gt; rep
  val <a href="#val-inducedquadratictame">InducedQuadraticTame</a> : {<a href="#fld-inducedquadratictame.quadfield">quadField</a> : LocalField.field, <a href="#fld-inducedquadratictame.frobval">frobVal</a> : ComplexBall.t, <a href="#fld-inducedquadratictame.orderm">orderM</a> : int, <a href="#fld-inducedquadratictame.expk">expK</a> : int} -&gt; rep
  val <a href="#val-fromlocalfieldregular">FromLocalFieldRegular</a> : LocalField.field -&gt; rep
  val <a href="#val-directsum">DirectSum</a> : rep * rep -&gt; rep
  val <a href="#val-tensorproduct">TensorProduct</a> : rep * rep -&gt; rep
  val <a href="#val-dual">Dual</a> : rep -&gt; rep
  val <a href="#val-twist">Twist</a> : rep * rep -&gt; rep
  val <a href="#val-determinant">Determinant</a> : rep -&gt; rep
  val <a href="#val-semisimplification">Semisimplification</a> : rep -&gt; rep
  val <a href="#val-degree">Degree</a> : rep -&gt; int
  val <a href="#val-isunramified">IsUnramified</a> : rep -&gt; bool
  val <a href="#val-istamelyramified">IsTamelyRamified</a> : rep -&gt; bool
  val <a href="#val-issemisimple">IsSemisimple</a> : rep -&gt; bool
  val <a href="#val-inertiainvariants">InertiaInvariants</a> : int -&gt; rep -&gt; inertia_invariants
  val <a href="#val-conductorexponent">ConductorExponent</a> : rep -&gt; int
  val <a href="#val-swanconductor">SwanConductor</a> : rep -&gt; int
  val <a href="#val-eulerfactor">EulerFactor</a> : int -&gt; rep -&gt; ComplexBall.t PolyCtx.poly
  val <a href="#val-eulerfactorrational">EulerFactorRational</a> : rep -&gt; RatPoly.t option
  val <a href="#val-epsilonfactor">EpsilonFactor</a> : int -&gt; rep -&gt; ComplexBall.t
  val <a href="#val-rootnumber">RootNumber</a> : int -&gt; rep -&gt; ComplexBall.t
end
</pre>

### <a name="type-rep"></a>`rep`

```sml
type rep
```

Local Weil-Deligne representation ([`LocalGalRep.rep`](../../../math/padic/sig/LOCAL_GAL_REP.md#type-rep)).

### <a name="type-inertia_invariants"></a>`inertia_invariants`

```sml
type inertia_invariants = LocalGalRep.inertia_invariants
```

Inertia invariants record ([`LocalGalRep.inertia_invariants`](../../../math/padic/sig/LOCAL_GAL_REP.md#type-inertia_invariants)).

### <a name="val-trivialrepresentation"></a>`TrivialRepresentation`

```sml
val TrivialRepresentation : IntInf.int -> rep
```

`TrivialRepresentation p` constructs the 1-dimensional trivial representation of `W_{Q_p}`.

### <a name="val-unramifiedcharacter"></a>`UnramifiedCharacter`

```sml
val UnramifiedCharacter : IntInf.int * ComplexBall.t -> rep
```

`UnramifiedCharacter (p, frobVal)` constructs the unramified 1D character `Frob_p^-1 |-> frobVal`.

### <a name="val-cyclotomiccharacter"></a>`CyclotomicCharacter`

```sml
val CyclotomicCharacter : IntInf.int * int -> rep
```

`CyclotomicCharacter (p, k)` constructs `|.|_p^k`.

### <a name="val-tamecharacter"></a>`TameCharacter`

```sml
val TameCharacter : IntInf.int * ComplexBall.t * int * int -> rep
```

`TameCharacter (p, frobVal, orderM, expK)` constructs a tame 1D character.

### <a name="val-localcharacter"></a>`LocalCharacter`

```sml
val LocalCharacter : IntInf.int * ComplexBall.t * ZnStar.group * ZnStar.dchar -> rep
```

`LocalCharacter (p, frobVal, znGroup, unitChar)` constructs a smooth 1D character of `Q_p^*`.

### <a name="val-fromdirichletcharatprime"></a>`FromDirichletCharAtPrime`

```sml
val FromDirichletCharAtPrime : IntInf.int * ZnStar.group * ZnStar.dchar -> rep
```

`FromDirichletCharAtPrime (p, znGroup, dirChar)` constructs the local component `chi_p`.

### <a name="val-principalseries"></a>`PrincipalSeries`

```sml
val PrincipalSeries : rep * rep -> rep
```

`PrincipalSeries (chi1, chi2)` constructs `chi1 (+) chi2`.

### <a name="val-sp"></a>`SP`

```sml
val SP : IntInf.int * int -> rep
```

`SP (p, n)` constructs the `n`\-dimensional Steinberg representation `Sp(n)`.

### <a name="val-specialrepresentation"></a>`SpecialRepresentation`

```sml
val SpecialRepresentation : int * rep -> rep
```

`SpecialRepresentation (n, baseRep)` constructs `Sp(n) (x) baseRep`.

### <a name="val-inducedquadraticunramified"></a>`InducedQuadraticUnramified`

```sml
val InducedQuadraticUnramified : LocalField.field * ComplexBall.t -> rep
```

`InducedQuadraticUnramified (quadField, frobVal)` constructs `Ind_{E/Q_p}(chi)` for unramified `chi`.

### <a name="val-inducedquadratictame"></a>`InducedQuadraticTame`

```sml
val InducedQuadraticTame : {quadField : LocalField.field, frobVal : ComplexBall.t, orderM : int, expK : int} -> rep
```

`InducedQuadraticTame spec` constructs `Ind_{E/Q_p}(chi)` for tame `chi`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inducedquadratictame.quadfield"></a>`quadField` | `LocalField.field` |  |
| <a name="fld-inducedquadratictame.frobval"></a>`frobVal` | `ComplexBall.t` |  |
| <a name="fld-inducedquadratictame.orderm"></a>`orderM` | `int` |  |
| <a name="fld-inducedquadratictame.expk"></a>`expK` | `int` |  |

### <a name="val-fromlocalfieldregular"></a>`FromLocalFieldRegular`

```sml
val FromLocalFieldRegular : LocalField.field -> rep
```

`FromLocalFieldRegular lf` constructs `C[Gal(lf / Q_p)]`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : rep * rep -> rep
```

`DirectSum (r1, r2)` returns `r1 (+) r2`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : rep * rep -> rep
```

`TensorProduct (r1, r2)` returns `r1 (x) r2`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : rep -> rep
```

`Dual r` returns `r^v`.

### <a name="val-twist"></a>`Twist`

```sml
val Twist : rep * rep -> rep
```

`Twist (r, chi)` returns `r (x) chi`.

### <a name="val-determinant"></a>`Determinant`

```sml
val Determinant : rep -> rep
```

`Determinant r` returns `det(r)`.

### <a name="val-semisimplification"></a>`Semisimplification`

```sml
val Semisimplification : rep -> rep
```

`Semisimplification r` returns the Frobenius semisimplification of `r`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : rep -> int
```

`Degree r` returns `dim(r)`.

### <a name="val-isunramified"></a>`IsUnramified`

```sml
val IsUnramified : rep -> bool
```

`IsUnramified r` tests `ConductorExponent r = 0`.

### <a name="val-istamelyramified"></a>`IsTamelyRamified`

```sml
val IsTamelyRamified : rep -> bool
```

`IsTamelyRamified r` tests `SwanConductor r = 0`.

### <a name="val-issemisimple"></a>`IsSemisimple`

```sml
val IsSemisimple : rep -> bool
```

`IsSemisimple r` tests whether geometric Frobenius acts semisimply.

### <a name="val-inertiainvariants"></a>`InertiaInvariants`

```sml
val InertiaInvariants : int -> rep -> inertia_invariants
```

`InertiaInvariants prec r` computes `V^I`, `V^{I, N=0}`, and Frobenius eigenvalues.

### <a name="val-conductorexponent"></a>`ConductorExponent`

```sml
val ConductorExponent : rep -> int
```

`ConductorExponent r` returns the exact Artin conductor exponent `a(r)`.

### <a name="val-swanconductor"></a>`SwanConductor`

```sml
val SwanConductor : rep -> int
```

`SwanConductor r` returns the exact Swan conductor exponent `sw(r)`.

### <a name="val-eulerfactor"></a>`EulerFactor`

```sml
val EulerFactor : int -> rep -> ComplexBall.t PolyCtx.poly
```

`EulerFactor prec r` computes `P_p(T)` at `prec` bits.

### <a name="val-eulerfactorrational"></a>`EulerFactorRational`

```sml
val EulerFactorRational : rep -> RatPoly.t option
```

`EulerFactorRational r` returns `SOME P_p(T)` if rational, else `NONE`.

### <a name="val-epsilonfactor"></a>`EpsilonFactor`

```sml
val EpsilonFactor : int -> rep -> ComplexBall.t
```

`EpsilonFactor prec r` computes Deligne's local constant `epsilon(r, psi_p, dx)`.

### <a name="val-rootnumber"></a>`RootNumber`

```sml
val RootNumber : int -> rep -> ComplexBall.t
```

`RootNumber prec r` computes the normalized local root number `w(r)`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_loc\_sig.sml; do not edit.</sub>
