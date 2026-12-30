# signature MAGMA_REP_LOC

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_REP_LOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun_sig.sml) |

## Synopsis

```sml
signature MAGMA_REP_LOC
structure MagmaRepLoc :> MAGMA_REP_LOC where type rep = AdmissibleGL2.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRepLoc`](../str/MagmaRepLoc.md) | Magma V2.30 typed Admissible Representations of `GL_2(Q_p)` compatibility facade (`H152`). | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |

Magma V2.30 Admissible Representations of `GL_2(Q_p)` compatibility facade (`H152`).

**Equivalents** Magma V2.30 `H152` ([`LocalComponent`](#val-localcomponent), [`PrincipalSeries`](#val-principalseries),
[`SpecialRepresentation`](#val-specialrepresentation), [`SupercuspidalRepresentation`](#val-supercuspidalrepresentation), [`Conductor`](#val-conductor),
[`IsMinimal`](#val-isminimal), [`EulerFactor`](#val-eulerfactor), [`RootNumber`](#val-rootnumber), [`WeilDeligneRepresentation`](#val-weildelignerepresentation)).

## Interface

<pre>
signature MAGMA_REP_LOC =
sig
  type <a href="#type-rep">rep</a>
  type <a href="#type-rep_kind">rep_kind</a> = AdmissibleGL2.rep_kind
  type <a href="#type-supercuspidal_kind">supercuspidal_kind</a> = AdmissibleGL2.supercuspidal_kind
  type <a href="#type-newform_data">newform_data</a> = AdmissibleGL2.newform_data
  val <a href="#val-principalseries">PrincipalSeries</a> : {
    <a href="#fld-principalseries.prime">prime</a> : IntInf.int,
    <a href="#fld-principalseries.chi1">chi1</a> : LocalGalRep.rep,
    <a href="#fld-principalseries.chi2">chi2</a> : LocalGalRep.rep
  } -&gt; rep
  val <a href="#val-unramifiedprincipalseries">UnramifiedPrincipalSeries</a> : {
    <a href="#fld-unramifiedprincipalseries.prime">prime</a> : IntInf.int,
    <a href="#fld-unramifiedprincipalseries.weight">weight</a> : int,
    <a href="#fld-unramifiedprincipalseries.ap">ap</a> : Rational.t,
    <a href="#fld-unramifiedprincipalseries.chiatp">chiAtP</a> : Rational.t
  } -&gt; rep
  val <a href="#val-steinbergrepresentation">SteinbergRepresentation</a> : {
    <a href="#fld-steinbergrepresentation.prime">prime</a> : IntInf.int,
    <a href="#fld-steinbergrepresentation.sign">sign</a> : int,
    <a href="#fld-steinbergrepresentation.weight">weight</a> : int
  } -&gt; rep
  val <a href="#val-specialrepresentation">SpecialRepresentation</a> : {
    <a href="#fld-specialrepresentation.prime">prime</a> : IntInf.int,
    <a href="#fld-specialrepresentation.twist">twist</a> : LocalGalRep.rep
  } -&gt; rep
  val <a href="#val-supercuspidalrepresentation">SupercuspidalRepresentation</a> : {
    <a href="#fld-supercuspidalrepresentation.prime">prime</a> : IntInf.int,
    <a href="#fld-supercuspidalrepresentation.quadfield">quadField</a> : LocalField.field,
    <a href="#fld-supercuspidalrepresentation.condexp">condExp</a> : int,
    <a href="#fld-supercuspidalrepresentation.centralcharcond">centralCharCond</a> : int,
    <a href="#fld-supercuspidalrepresentation.frobval">frobVal</a> : ComplexBall.t,
    <a href="#fld-supercuspidalrepresentation.unitphase">unitPhase</a> : PadicExt.elt -&gt; Rational.t
  } -&gt; rep
  val <a href="#val-localcomponent">LocalComponent</a> : newform_data -&gt; rep
  val <a href="#val-localcomponentfrommodform">LocalComponentFromModForm</a> : ModForm.space * ModForm.form * IntInf.int -&gt; rep
  val <a href="#val-prime">Prime</a> : rep -&gt; IntInf.int
  val <a href="#val-representationkind">RepresentationKind</a> : rep -&gt; rep_kind
  val <a href="#val-supercuspidalkind">SupercuspidalKind</a> : rep -&gt; supercuspidal_kind option
  val <a href="#val-conductor">Conductor</a> : rep -&gt; int
  val <a href="#val-centralcharacterconductor">CentralCharacterConductor</a> : rep -&gt; int
  val <a href="#val-isunramified">IsUnramified</a> : rep -&gt; bool
  val <a href="#val-isprincipalseries">IsPrincipalSeries</a> : rep -&gt; bool
  val <a href="#val-isspecial">IsSpecial</a> : rep -&gt; bool
  val <a href="#val-issteinberg">IsSteinberg</a> : rep -&gt; bool
  val <a href="#val-issupercuspidal">IsSupercuspidal</a> : rep -&gt; bool
  val <a href="#val-istempered">IsTempered</a> : rep -&gt; bool
  val <a href="#val-isminimal">IsMinimal</a> : rep -&gt; bool
  val <a href="#val-minimaltwistconductor">MinimalTwistConductor</a> : rep -&gt; int
  val <a href="#val-hasnonzeromonodromy">HasNonzeroMonodromy</a> : rep -&gt; bool
  val <a href="#val-eulerfactor">EulerFactor</a> : rep -&gt; RatPoly.t
  val <a href="#val-rootnumber">RootNumber</a> : int -&gt; rep -&gt; ComplexBall.t option
  val <a href="#val-weildelignerepresentation">WeilDeligneRepresentation</a> : rep -&gt; LocalGalRep.rep option
  val <a href="#val-tostring">ToString</a> : rep -&gt; string
end
</pre>

### <a name="type-rep"></a>`rep`

```sml
type rep
```

Smooth irreducible admissible representation of `GL_2(Q_p)` ([`AdmissibleGL2.t`](../../../math/modform/sig/ADMISSIBLE_GL2.md#type-t), refined via `where type`).

### <a name="type-rep_kind"></a>`rep_kind`

```sml
type rep_kind = AdmissibleGL2.rep_kind
```

Langlands classification type ([`AdmissibleGL2.rep_kind`](../../../math/modform/sig/ADMISSIBLE_GL2.md#type-rep_kind)).

### <a name="type-supercuspidal_kind"></a>`supercuspidal_kind`

```sml
type supercuspidal_kind = AdmissibleGL2.supercuspidal_kind
```

Fine subtype of a supercuspidal representation ([`AdmissibleGL2.supercuspidal_kind`](../../../math/modform/sig/ADMISSIBLE_GL2.md#type-supercuspidal_kind)).

### <a name="type-newform_data"></a>`newform_data`

```sml
type newform_data = AdmissibleGL2.newform_data
```

Classical newform invariants for local classification ([`AdmissibleGL2.newform_data`](../../../math/modform/sig/ADMISSIBLE_GL2.md#type-newform_data)).

### <a name="val-principalseries"></a>`PrincipalSeries`

```sml
val PrincipalSeries : {
  prime : IntInf.int,
  chi1 : LocalGalRep.rep,
  chi2 : LocalGalRep.rep
} -> rep
```

`PrincipalSeries spec` constructs `PS(chi1, chi2)` from two 1D characters at `prime`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-principalseries.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-principalseries.chi1"></a>`chi1` | `LocalGalRep.rep` |  |
| <a name="fld-principalseries.chi2"></a>`chi2` | `LocalGalRep.rep` |  |

### <a name="val-unramifiedprincipalseries"></a>`UnramifiedPrincipalSeries`

```sml
val UnramifiedPrincipalSeries : {
  prime : IntInf.int,
  weight : int,
  ap : Rational.t,
  chiAtP : Rational.t
} -> rep
```

`UnramifiedPrincipalSeries spec` constructs an unramified principal series from `(prime, weight, ap, chiAtP)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unramifiedprincipalseries.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-unramifiedprincipalseries.weight"></a>`weight` | `int` |  |
| <a name="fld-unramifiedprincipalseries.ap"></a>`ap` | `Rational.t` |  |
| <a name="fld-unramifiedprincipalseries.chiatp"></a>`chiAtP` | `Rational.t` |  |

### <a name="val-steinbergrepresentation"></a>`SteinbergRepresentation`

```sml
val SteinbergRepresentation : {
  prime : IntInf.int,
  sign : int,
  weight : int
} -> rep
```

`SteinbergRepresentation spec` constructs an unramified-twisted Steinberg representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-steinbergrepresentation.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-steinbergrepresentation.sign"></a>`sign` | `int` |  |
| <a name="fld-steinbergrepresentation.weight"></a>`weight` | `int` |  |

### <a name="val-specialrepresentation"></a>`SpecialRepresentation`

```sml
val SpecialRepresentation : {
  prime : IntInf.int,
  twist : LocalGalRep.rep
} -> rep
```

`SpecialRepresentation spec` constructs `Sp(2) (x) twist` from 1D character `twist`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-specialrepresentation.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-specialrepresentation.twist"></a>`twist` | `LocalGalRep.rep` |  |

### <a name="val-supercuspidalrepresentation"></a>`SupercuspidalRepresentation`

```sml
val SupercuspidalRepresentation : {
  prime : IntInf.int,
  quadField : LocalField.field,
  condExp : int,
  centralCharCond : int,
  frobVal : ComplexBall.t,
  unitPhase : PadicExt.elt -> Rational.t
} -> rep
```

`SupercuspidalRepresentation spec` constructs a dihedral supercuspidal `Ind_{E/Q_p}(chi)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-supercuspidalrepresentation.prime"></a>`prime` | `IntInf.int` |  |
| <a name="fld-supercuspidalrepresentation.quadfield"></a>`quadField` | `LocalField.field` |  |
| <a name="fld-supercuspidalrepresentation.condexp"></a>`condExp` | `int` |  |
| <a name="fld-supercuspidalrepresentation.centralcharcond"></a>`centralCharCond` | `int` |  |
| <a name="fld-supercuspidalrepresentation.frobval"></a>`frobVal` | `ComplexBall.t` |  |
| <a name="fld-supercuspidalrepresentation.unitphase"></a>`unitPhase` | `PadicExt.elt -> Rational.t` |  |

### <a name="val-localcomponent"></a>`LocalComponent`

```sml
val LocalComponent : newform_data -> rep
```

`LocalComponent data` classifies `pi_p(f)` from classical newform invariants `data`.

### <a name="val-localcomponentfrommodform"></a>`LocalComponentFromModForm`

```sml
val LocalComponentFromModForm : ModForm.space * ModForm.form * IntInf.int -> rep
```

`LocalComponentFromModForm (space, form, prime)` computes `pi_p(form)` for a [`ModForm.form`](../../../math/modform/sig/MOD_FORM.md#type-form) newform.

### <a name="val-prime"></a>`Prime`

```sml
val Prime : rep -> IntInf.int
```

`Prime pi` returns the residue prime `p` of `pi`.

### <a name="val-representationkind"></a>`RepresentationKind`

```sml
val RepresentationKind : rep -> rep_kind
```

`RepresentationKind pi` returns [`PrincipalSeries`](#val-principalseries), `Special`, or `Supercuspidal`.

### <a name="val-supercuspidalkind"></a>`SupercuspidalKind`

```sml
val SupercuspidalKind : rep -> supercuspidal_kind option
```

`SupercuspidalKind pi` returns `SOME sk` if `pi` is supercuspidal, else `NONE`.

### <a name="val-conductor"></a>`Conductor`

```sml
val Conductor : rep -> int
```

`Conductor pi` returns the exact Artin conductor exponent `c(pi) >= 0`.

### <a name="val-centralcharacterconductor"></a>`CentralCharacterConductor`

```sml
val CentralCharacterConductor : rep -> int
```

`CentralCharacterConductor pi` returns the central character conductor exponent.

### <a name="val-isunramified"></a>`IsUnramified`

```sml
val IsUnramified : rep -> bool
```

`IsUnramified pi` returns `true` iff `Conductor pi = 0`.

### <a name="val-isprincipalseries"></a>`IsPrincipalSeries`

```sml
val IsPrincipalSeries : rep -> bool
```

`IsPrincipalSeries pi` returns `true` iff `pi` is a principal series representation.

### <a name="val-isspecial"></a>`IsSpecial`

```sml
val IsSpecial : rep -> bool
```

`IsSpecial pi` returns `true` iff `pi` is a special/Steinberg representation.

### <a name="val-issteinberg"></a>`IsSteinberg`

```sml
val IsSteinberg : rep -> bool
```

`IsSteinberg pi` returns `true` iff `pi` is an unramified-twisted Steinberg representation.

### <a name="val-issupercuspidal"></a>`IsSupercuspidal`

```sml
val IsSupercuspidal : rep -> bool
```

`IsSupercuspidal pi` returns `true` iff `pi` is supercuspidal.

### <a name="val-istempered"></a>`IsTempered`

```sml
val IsTempered : rep -> bool
```

`IsTempered pi` returns `true` iff `pi` is tempered.

### <a name="val-isminimal"></a>`IsMinimal`

```sml
val IsMinimal : rep -> bool
```

`IsMinimal pi` returns `true` iff `Conductor pi = MinimalTwistConductor pi`.

### <a name="val-minimaltwistconductor"></a>`MinimalTwistConductor`

```sml
val MinimalTwistConductor : rep -> int
```

`MinimalTwistConductor pi` returns the minimal conductor exponent over all 1D character twists.

### <a name="val-hasnonzeromonodromy"></a>`HasNonzeroMonodromy`

```sml
val HasNonzeroMonodromy : rep -> bool
```

`HasNonzeroMonodromy pi` returns `true` iff the Weil-Deligne monodromy operator `N` is nonzero.

### <a name="val-eulerfactor"></a>`EulerFactor`

```sml
val EulerFactor : rep -> RatPoly.t
```

`EulerFactor pi` returns the exact local Euler polynomial `L_p(pi, T)^(-1)` in `Q[T]`.

### <a name="val-rootnumber"></a>`RootNumber`

```sml
val RootNumber : int -> rep -> ComplexBall.t option
```

`RootNumber prec pi` returns `SOME w_p` at `prec` bits when determined, else `NONE`.

### <a name="val-weildelignerepresentation"></a>`WeilDeligneRepresentation`

```sml
val WeilDeligneRepresentation : rep -> LocalGalRep.rep option
```

`WeilDeligneRepresentation pi` returns `SOME wd` giving the attached [`LocalGalRep.rep`](../../../math/padic/sig/LOCAL_GAL_REP.md#type-rep), else `NONE`.

### <a name="val-tostring"></a>`ToString`

```sml
val ToString : rep -> string
```

`ToString pi` returns a concise human-readable ASCII summary of `pi`.

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_higher\_lfun\_sig.sml; do not edit.</sub>
