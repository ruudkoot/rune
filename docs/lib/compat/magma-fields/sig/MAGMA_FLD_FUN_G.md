# signature MAGMA_FLD_FUN_G

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_FUN_G**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 62 of 62 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_fld\_fun\_sig.sml](../../../../../lib/compat/magma/fields/magma_fld_fun_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_FUN_G
structure MagmaFldFunG :> MAGMA_FLD_FUN_G where type 'a fld = 'a AlgFunField.field and type 'a elt = 'a AlgFunField.elt and type 'a ord = 'a FunOrder.order and type 'a idl = 'a FunOrder.ideal and type 'a place = 'a Places.place and type 'a res_elt = 'a Places.res_elt and type 'a div_elt = 'a Divisor.divisor and type 'a diff_elt = 'a Divisor.differential
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldFunG`](../str/MagmaFldFunG.md) | Magma V2.30 typed Algebraic Function Fields compatibility facade (`H46`). | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../../lib/compat/magma/fields/magma_fld_fun.sml) |

Magma V2.30 Algebraic Function Fields compatibility facade (`H46`).

**Equivalents** Magma V2.30 H46 [`FunctionField`](#val-functionfield), `ext`, [`Degree`](#val-degree), [`Genus`](#val-genus),
[`ExactConstantField`](#val-exactconstantfield), [`Discriminant`](#val-discriminant), [`EquationOrderFinite`](#val-equationorderfinite),
[`MaximalOrderFinite`](#val-maximalorderfinite), [`MaximalOrderInfinite`](#val-maximalorderinfinite), [`Different`](#val-different), [`Places`](#val-places),
[`InfinitePlaces`](#val-infiniteplaces), [`Valuation`](#val-valuation), [`UniformizingElement`](#val-uniformizingelement), [`ResidueClassField`](#val-residueclassfield),
[`Expand`](#val-expand), [`Divisor`](../../../math/funfield/str/Divisor.md), [`CanonicalDivisor`](#val-canonicaldivisor), [`Differential`](#val-differential), [`Residue`](#val-residue),
[`Cartier`](#val-cartier), [`RiemannRochSpace`](#val-riemannrochspace), [`Dimension`](#val-dimension), [`GapNumbers`](#val-gapnumbers),
[`WeierstrassPlaces`](#val-weierstrassplaces), [`Automorphisms`](#val-automorphisms), [`ClassGroup`](#val-classgroup), [`ClassNumber`](#val-classnumber),
[`LPolynomial`](#val-lpolynomial), [`ZetaFunction`](#val-zetafunction), [`SUnitGroup`](#val-sunitgroup), [`Regulator`](#val-regulator).

## Interface

<pre>
signature MAGMA_FLD_FUN_G =
sig
  type <a href="#type-budget">budget</a> = FunFieldBudget.t
  type 'a <a href="#type-fld">fld</a>
  type 'a <a href="#type-elt">elt</a>
  type 'a <a href="#type-ord">ord</a>
  type 'a <a href="#type-idl">idl</a>
  type 'a <a href="#type-place">place</a>
  type 'a <a href="#type-res_elt">res_elt</a>
  type 'a <a href="#type-div_elt">div_elt</a>
  type 'a <a href="#type-diff_elt">diff_elt</a>
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-functionfieldfinitefield">FunctionFieldFiniteField</a> :
      budget * 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly * {<a href="#fld-functionfieldfinitefield.xname">xName</a> : string, <a href="#fld-functionfieldfinitefield.yname">yName</a> : string}
      -&gt; 'a fld
  val <a href="#val-functionfieldrat">FunctionFieldRat</a> :
      budget * Rational.t RatFunc.rfrac PolyCtx.poly * {<a href="#fld-functionfieldrat.xname">xName</a> : string, <a href="#fld-functionfieldrat.yname">yName</a> : string}
      -&gt; Rational.t fld
  val <a href="#val-functionfield">FunctionField</a> :
      budget * 'a RingCtx.field_ctx * 'a RatFunc.rfrac PolyCtx.poly * {<a href="#fld-functionfield.xname">xName</a> : string, <a href="#fld-functionfield.yname">yName</a> : string}
      -&gt; 'a fld
  val <a href="#val-extend">Extend</a> : 'a fld * 'a elt PolyCtx.poly * string -&gt; 'a AlgFunField.tower_ext
  val <a href="#val-degree">Degree</a> : 'a fld -&gt; int
  val <a href="#val-genus">Genus</a> : 'a fld -&gt; int
  val <a href="#val-exactconstantfield">ExactConstantField</a> : 'a fld -&gt; 'a AlgFunField.constant_field_info
  val <a href="#val-discriminant">Discriminant</a> : 'a fld -&gt; 'a RatFunc.rfrac
  val <a href="#val-isseparable">IsSeparable</a> : 'a fld -&gt; bool
  val <a href="#val-isglobal">IsGlobal</a> : 'a fld -&gt; bool
  val <a href="#val-generator">Generator</a> : 'a fld -&gt; 'a elt
  val <a href="#val-basegenerator">BaseGenerator</a> : 'a fld -&gt; 'a elt
  val <a href="#val-norm">Norm</a> : 'a fld * 'a elt -&gt; 'a RatFunc.rfrac
  val <a href="#val-trace">Trace</a> : 'a fld * 'a elt -&gt; 'a RatFunc.rfrac
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'a fld * 'a elt -&gt; 'a RatFunc.rfrac PolyCtx.poly
  val <a href="#val-representationmatrix">RepresentationMatrix</a> : 'a fld * 'a elt -&gt; 'a RatFunc.rfrac MatCtx.mat
  val <a href="#val-equationorderfinite">EquationOrderFinite</a> : 'a fld -&gt; 'a ord
  val <a href="#val-equationorderinfinite">EquationOrderInfinite</a> : 'a fld -&gt; 'a ord
  val <a href="#val-maximalorderfinite">MaximalOrderFinite</a> : 'a fld -&gt; 'a ord
  val <a href="#val-maximalorderinfinite">MaximalOrderInfinite</a> : 'a fld -&gt; 'a ord
  val <a href="#val-different">Different</a> : 'a ord -&gt; 'a idl
  val <a href="#val-infiniteplaces">InfinitePlaces</a> : 'a fld -&gt; 'a place list
  val <a href="#val-decomposition">Decomposition</a> : 'a fld * 'a PolyCtx.poly option -&gt; ('a place * int) list
  val <a href="#val-places">Places</a> : 'a fld * int -&gt; 'a place list
  val <a href="#val-rationalplaces">RationalPlaces</a> : 'a fld -&gt; 'a place list
  val <a href="#val-zeros">Zeros</a> : 'a fld * 'a elt -&gt; ('a place * int) list
  val <a href="#val-poles">Poles</a> : 'a fld * 'a elt -&gt; ('a place * int) list
  val <a href="#val-valuation">Valuation</a> : 'a place * 'a elt -&gt; int
  val <a href="#val-uniformizingelement">UniformizingElement</a> : 'a place -&gt; 'a elt
  val <a href="#val-residueclassfield">ResidueClassField</a> : 'a place -&gt; 'a res_elt RingCtx.field_ctx
  val <a href="#val-evaluate">Evaluate</a> : 'a place * 'a elt -&gt; 'a res_elt
  val <a href="#val-expand">Expand</a> : 'a place * 'a elt * int -&gt; 'a res_elt PowerSeries.ser
  val <a href="#val-divisorfromlist">DivisorFromList</a> : 'a fld * ('a place * int) list -&gt; 'a div_elt
  val <a href="#val-principaldivisor">PrincipalDivisor</a> : 'a fld * 'a elt -&gt; 'a div_elt
  val <a href="#val-canonicaldivisor">CanonicalDivisor</a> : 'a fld -&gt; 'a div_elt
  val <a href="#val-differentdivisor">DifferentDivisor</a> : 'a fld -&gt; 'a div_elt
  val <a href="#val-differential">Differential</a> : 'a fld * 'a elt -&gt; 'a diff_elt
  val <a href="#val-residue">Residue</a> : 'a diff_elt * 'a place -&gt; 'a res_elt
  val <a href="#val-cartier">Cartier</a> : 'a diff_elt -&gt; 'a diff_elt
  val <a href="#val-riemannrochspace">RiemannRochSpace</a> : 'a div_elt -&gt; 'a RiemannRoch.rr_space
  val <a href="#val-dimension">Dimension</a> : 'a div_elt -&gt; int
  val <a href="#val-indexofspeciality">IndexOfSpeciality</a> : 'a div_elt -&gt; int
  val <a href="#val-gapnumbers">GapNumbers</a> : 'a place -&gt; int list
  val <a href="#val-weierstrassplaces">WeierstrassPlaces</a> : 'a fld -&gt; ('a place * int) list
  val <a href="#val-isprincipaldivisor">IsPrincipalDivisor</a> : 'a div_elt -&gt; bool * 'a elt option
  val <a href="#val-automorphisms">Automorphisms</a> : 'a fld -&gt; 'a RiemannRoch.field_auto list
  val <a href="#val-classgroup">ClassGroup</a> : 'a fld -&gt; 'a FunClassGroup.class_group
  val <a href="#val-classnumber">ClassNumber</a> : 'a fld -&gt; IntInf.int
  val <a href="#val-lpolynomial">LPolynomial</a> : 'a fld -&gt; IntPoly.t
  val <a href="#val-zetafunction">ZetaFunction</a> : 'a fld -&gt; FunClassGroup.zeta_data
  val <a href="#val-sunitgroup">SUnitGroup</a> : 'a fld * 'a place list -&gt; 'a FunClassGroup.s_unit_group
  val <a href="#val-regulator">Regulator</a> : 'a fld * 'a place list -&gt; IntInf.int
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = FunFieldBudget.t
```

Resource budget matching [`FunFieldBudget.t`](../../../math/funfield/sig/FUNFIELD_BUDGET.md#type-t).

### <a name="type-fld"></a>`fld`

```sml
type 'a fld
```

Algebraic function field handle ([`AlgFunField.field`](../../../math/funfield/sig/ALG_FUN_FIELD.md#type-field)).

### <a name="type-elt"></a>`elt`

```sml
type 'a elt
```

Element of an algebraic function field ([`AlgFunField.elt`](../../../math/funfield/sig/ALG_FUN_FIELD.md#type-elt)).

### <a name="type-ord"></a>`ord`

```sml
type 'a ord
```

Finite or infinite order ([`FunOrder.order`](../../../math/funfield/sig/FUN_ORDER.md#type-order)).

### <a name="type-idl"></a>`idl`

```sml
type 'a idl
```

Fractional order ideal ([`FunOrder.ideal`](../../../math/funfield/sig/FUN_ORDER.md#type-ideal)).

### <a name="type-place"></a>`place`

```sml
type 'a place
```

Finite or infinite place ([`Places.place`](../../../math/funfield/sig/PLACES.md#type-place)).

### <a name="type-res_elt"></a>`res_elt`

```sml
type 'a res_elt
```

Residue field element ([`Places.res_elt`](../../../math/funfield/sig/PLACES.md#type-res_elt)).

### <a name="type-div_elt"></a>`div_elt`

```sml
type 'a div_elt
```

Divisor ([`Divisor.divisor`](../../../math/funfield/sig/DIVISOR.md#type-divisor)).

### <a name="type-diff_elt"></a>`diff_elt`

```sml
type 'a diff_elt
```

Algebraic differential ([`Divisor.differential`](../../../math/funfield/sig/DIVISOR.md#val-differential)).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default resource budget for algebraic function fields.

### <a name="val-functionfieldfinitefield"></a>`FunctionFieldFiniteField`

```sml
val FunctionFieldFiniteField :
    budget * 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly * {xName : string, yName : string}
    -> 'a fld
```

`FunctionFieldFiniteField (bdg, ffCtx, defPoly, names)` constructs `F_q(x)[y]/(defPoly)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-functionfieldfinitefield.xname"></a>`xName` | `string` |  |
| <a name="fld-functionfieldfinitefield.yname"></a>`yName` | `string` |  |

### <a name="val-functionfieldrat"></a>`FunctionFieldRat`

```sml
val FunctionFieldRat :
    budget * Rational.t RatFunc.rfrac PolyCtx.poly * {xName : string, yName : string}
    -> Rational.t fld
```

`FunctionFieldRat (bdg, defPoly, names)` constructs `Q(x)[y]/(defPoly)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-functionfieldrat.xname"></a>`xName` | `string` |  |
| <a name="fld-functionfieldrat.yname"></a>`yName` | `string` |  |

### <a name="val-functionfield"></a>`FunctionField`

```sml
val FunctionField :
    budget * 'a RingCtx.field_ctx * 'a RatFunc.rfrac PolyCtx.poly * {xName : string, yName : string}
    -> 'a fld
```

`FunctionField (bdg, baseCtx, defPoly, names)` constructs `K(x)[y]/(defPoly)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-functionfield.xname"></a>`xName` | `string` |  |
| <a name="fld-functionfield.yname"></a>`yName` | `string` |  |

### <a name="val-extend"></a>`Extend`

```sml
val Extend : 'a fld * 'a elt PolyCtx.poly * string -> 'a AlgFunField.tower_ext
```

`Extend (base, relPoly, genName)` builds tower `base[z]/(relPoly)`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a fld -> int
```

`Degree f` returns `[F : K(x)]`.

### <a name="val-genus"></a>`Genus`

```sml
val Genus : 'a fld -> int
```

`Genus f` returns the geometric genus `g(F)`.

### <a name="val-exactconstantfield"></a>`ExactConstantField`

```sml
val ExactConstantField : 'a fld -> 'a AlgFunField.constant_field_info
```

`ExactConstantField f` returns exact constant field information for `f`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : 'a fld -> 'a RatFunc.rfrac
```

`Discriminant f` returns the defining polynomial discriminant in `K(x)`.

### <a name="val-isseparable"></a>`IsSeparable`

```sml
val IsSeparable : 'a fld -> bool
```

`IsSeparable f` tests whether `f / K(x)` is separable.

### <a name="val-isglobal"></a>`IsGlobal`

```sml
val IsGlobal : 'a fld -> bool
```

`IsGlobal f` tests whether `f` is defined over a finite constant field.

### <a name="val-generator"></a>`Generator`

```sml
val Generator : 'a fld -> 'a elt
```

`Generator f` returns `y` in `f`.

### <a name="val-basegenerator"></a>`BaseGenerator`

```sml
val BaseGenerator : 'a fld -> 'a elt
```

`BaseGenerator f` returns `x` in `f`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : 'a fld * 'a elt -> 'a RatFunc.rfrac
```

`Norm (f, a)` computes `N_{F/K(x)}(a)`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : 'a fld * 'a elt -> 'a RatFunc.rfrac
```

`Trace (f, a)` computes `Tr_{F/K(x)}(a)`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'a fld * 'a elt -> 'a RatFunc.rfrac PolyCtx.poly
```

`MinimalPolynomial (f, a)` computes the minimal polynomial of `a` over `K(x)`.

### <a name="val-representationmatrix"></a>`RepresentationMatrix`

```sml
val RepresentationMatrix : 'a fld * 'a elt -> 'a RatFunc.rfrac MatCtx.mat
```

`RepresentationMatrix (f, a)` returns the row-convention multiplication matrix of `a` over `K(x)`.

### <a name="val-equationorderfinite"></a>`EquationOrderFinite`

```sml
val EquationOrderFinite : 'a fld -> 'a ord
```

`EquationOrderFinite f` returns `K[x][y_int]`.

### <a name="val-equationorderinfinite"></a>`EquationOrderInfinite`

```sml
val EquationOrderInfinite : 'a fld -> 'a ord
```

`EquationOrderInfinite f` returns `K[1/x][y_oo]`.

### <a name="val-maximalorderfinite"></a>`MaximalOrderFinite`

```sml
val MaximalOrderFinite : 'a fld -> 'a ord
```

`MaximalOrderFinite f` computes `O_{F,fin}` over `K[x]`.

### <a name="val-maximalorderinfinite"></a>`MaximalOrderInfinite`

```sml
val MaximalOrderInfinite : 'a fld -> 'a ord
```

`MaximalOrderInfinite f` computes `O_{F,oo}` over `K[1/x]`.

### <a name="val-different"></a>`Different`

```sml
val Different : 'a ord -> 'a idl
```

`Different ord` returns the different ideal of maximal order `ord`.

### <a name="val-infiniteplaces"></a>`InfinitePlaces`

```sml
val InfinitePlaces : 'a fld -> 'a place list
```

`InfinitePlaces f` returns all infinite places of `f`.

### <a name="val-decomposition"></a>`Decomposition`

```sml
val Decomposition : 'a fld * 'a PolyCtx.poly option -> ('a place * int) list
```

`Decomposition (f, polyOpt)` decomposes `polyOpt` (`NONE` for infinity) into `[(P, e_P)]`.

### <a name="val-places"></a>`Places`

```sml
val Places : 'a fld * int -> 'a place list
```

`Places (f, d)` returns all places of degree `d` of global `f / F_q`.

### <a name="val-rationalplaces"></a>`RationalPlaces`

```sml
val RationalPlaces : 'a fld -> 'a place list
```

`RationalPlaces f` returns all degree-1 places of global `f / F_q`.

### <a name="val-zeros"></a>`Zeros`

```sml
val Zeros : 'a fld * 'a elt -> ('a place * int) list
```

`Zeros (f, a)` returns all zero places and orders of `a`.

### <a name="val-poles"></a>`Poles`

```sml
val Poles : 'a fld * 'a elt -> ('a place * int) list
```

`Poles (f, a)` returns all pole places and orders of `a`.

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : 'a place * 'a elt -> int
```

`Valuation (p, a)` returns `v_p(a)`.

### <a name="val-uniformizingelement"></a>`UniformizingElement`

```sml
val UniformizingElement : 'a place -> 'a elt
```

`UniformizingElement p` returns a local uniformizer at `p`.

### <a name="val-residueclassfield"></a>`ResidueClassField`

```sml
val ResidueClassField : 'a place -> 'a res_elt RingCtx.field_ctx
```

`ResidueClassField p` exposes `kappa(p)` as a [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : 'a place * 'a elt -> 'a res_elt
```

`Evaluate (p, a)` evaluates `a mod p` in `kappa(p)`.

### <a name="val-expand"></a>`Expand`

```sml
val Expand : 'a place * 'a elt * int -> 'a res_elt PowerSeries.ser
```

`Expand (p, a, prec)` computes the local Laurent series expansion of `a` at `p`.

### <a name="val-divisorfromlist"></a>`DivisorFromList`

```sml
val DivisorFromList : 'a fld * ('a place * int) list -> 'a div_elt
```

`DivisorFromList (f, terms)` constructs divisor `sum n_P * P`.

### <a name="val-principaldivisor"></a>`PrincipalDivisor`

```sml
val PrincipalDivisor : 'a fld * 'a elt -> 'a div_elt
```

`PrincipalDivisor (f, a)` computes `div(a)`.

### <a name="val-canonicaldivisor"></a>`CanonicalDivisor`

```sml
val CanonicalDivisor : 'a fld -> 'a div_elt
```

`CanonicalDivisor f` computes `K_F = div(dx)`.

### <a name="val-differentdivisor"></a>`DifferentDivisor`

```sml
val DifferentDivisor : 'a fld -> 'a div_elt
```

`DifferentDivisor f` computes `Diff(F / K(x))`.

### <a name="val-differential"></a>`Differential`

```sml
val Differential : 'a fld * 'a elt -> 'a diff_elt
```

`Differential (f, a)` constructs `a * dx`.

### <a name="val-residue"></a>`Residue`

```sml
val Residue : 'a diff_elt * 'a place -> 'a res_elt
```

`Residue (w, p)` computes the exact local residue `res_p(w)`.

### <a name="val-cartier"></a>`Cartier`

```sml
val Cartier : 'a diff_elt -> 'a diff_elt
```

`Cartier w` applies the Cartier operator in char `p > 0`.

### <a name="val-riemannrochspace"></a>`RiemannRochSpace`

```sml
val RiemannRochSpace : 'a div_elt -> 'a RiemannRoch.rr_space
```

`RiemannRochSpace d` computes `L(d)` via Hess's algorithm.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'a div_elt -> int
```

`Dimension d` returns `l(d) = dim L(d)`.

### <a name="val-indexofspeciality"></a>`IndexOfSpeciality`

```sml
val IndexOfSpeciality : 'a div_elt -> int
```

`IndexOfSpeciality d` returns `i(d) = l(K_F - d)`.

### <a name="val-gapnumbers"></a>`GapNumbers`

```sml
val GapNumbers : 'a place -> int list
```

`GapNumbers p` returns the Weierstrass gap sequence at `p`.

### <a name="val-weierstrassplaces"></a>`WeierstrassPlaces`

```sml
val WeierstrassPlaces : 'a fld -> ('a place * int) list
```

`WeierstrassPlaces f` computes all Weierstrass places of `f`.

### <a name="val-isprincipaldivisor"></a>`IsPrincipalDivisor`

```sml
val IsPrincipalDivisor : 'a div_elt -> bool * 'a elt option
```

`IsPrincipalDivisor d` returns `(true, SOME alpha)` if `d = div(alpha)`, else `(false, NONE)`.

### <a name="val-automorphisms"></a>`Automorphisms`

```sml
val Automorphisms : 'a fld -> 'a RiemannRoch.field_auto list
```

`Automorphisms f` enumerates `K`\-automorphisms of `f`.

### <a name="val-classgroup"></a>`ClassGroup`

```sml
val ClassGroup : 'a fld -> 'a FunClassGroup.class_group
```

`ClassGroup f` computes `Pic^0(F / F_q)` for global function field `f`.

### <a name="val-classnumber"></a>`ClassNumber`

```sml
val ClassNumber : 'a fld -> IntInf.int
```

`ClassNumber f` returns `h_F = |Pic^0(F)|`.

### <a name="val-lpolynomial"></a>`LPolynomial`

```sml
val LPolynomial : 'a fld -> IntPoly.t
```

`LPolynomial f` computes the numerator `L`\-polynomial `L_F(T)`.

### <a name="val-zetafunction"></a>`ZetaFunction`

```sml
val ZetaFunction : 'a fld -> FunClassGroup.zeta_data
```

`ZetaFunction f` returns the zeta function data of global `f / F_q`.

### <a name="val-sunitgroup"></a>`SUnitGroup`

```sml
val SUnitGroup : 'a fld * 'a place list -> 'a FunClassGroup.s_unit_group
```

`SUnitGroup (f, places)` computes the `S`\-unit group `O_{F,S}^*`.

### <a name="val-regulator"></a>`Regulator`

```sml
val Regulator : 'a fld * 'a place list -> IntInf.int
```

`Regulator (f, places)` computes the exact `S`\-regulator of `f`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_fld\_fun\_sig.sml; do not edit.</sub>
