# signature FUN_CLASS_GROUP

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **FUN_CLASS_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/fun\_class\_group\_sig.sml](../../../../../lib/math/funfield/fun_class_group_sig.sml) |

## Synopsis

```sml
signature FUN_CLASS_GROUP
structure FunClassGroup :> FUN_CLASS_GROUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FunClassGroup`](../str/FunClassGroup.md) |  | [lib/math/funfield/fun\_class\_group.sml](../../../../../lib/math/funfield/fun_class_group.sml) |

Global function field divisor class groups `Pic^0(F / F_q)`, `L`\-polynomials
and zeta functions via place counts and functional equation, principal
divisor testing, and `S`\-unit groups with exact regulators.

**Equivalents** Magma V2.30 H46 `ClassGroup`, `ClassNumber`, `LPolynomial`,
`ZetaFunction`, `NumberOfPlacesOfDegreeOne`, `NumberOfPlacesOfDegreeExact`,
`SUnitGroup`, `Regulator`, `IsPrincipal`.

## Contents

[Types](#types) &middot;
[Place counts, \`L\`-polynomials, and zeta functions](#place-counts-l-polynomials-and-zeta-functions) &middot;
[Divisor class group \`Pic^0(F / F\_q)\`](#divisor-class-group-pic0f--fq) &middot;
[\`S\`-unit groups and regulators](#s-unit-groups-and-regulators)

## Interface

<pre>
signature FUN_CLASS_GROUP =
sig
  type 'a <a href="#type-class_group">class_group</a> = {
    <a href="#fld-class_group.field">field</a> : 'a AlgFunField.field,
    <a href="#fld-class_group.group">group</a> : AbelianGroup.t,
    <a href="#fld-class_group.classnumber">classNumber</a> : IntInf.int,
    <a href="#fld-class_group.generators">generators</a> : 'a Divisor.divisor vector,
    <a href="#fld-class_group.todivisor">toDivisor</a> : (AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom,
    <a href="#fld-class_group.fromdivisor">fromDivisor</a> : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom
  }
  type <a href="#type-zeta_data">zeta_data</a> = {
    <a href="#fld-zeta_data.constfieldorder">constFieldOrder</a> : IntInf.int,
    <a href="#fld-zeta_data.genus">genus</a> : int,
    <a href="#fld-zeta_data.lpoly">lPoly</a> : IntPoly.t,
    <a href="#fld-zeta_data.denpoly">denPoly</a> : IntPoly.t,
    <a href="#fld-zeta_data.classnumber">classNumber</a> : IntInf.int
  }
  type 'a <a href="#type-s_unit_group">s_unit_group</a> = {
    <a href="#fld-s_unit_group.field">field</a> : 'a AlgFunField.field,
    <a href="#fld-s_unit_group.places">places</a> : 'a Places.place vector,
    <a href="#fld-s_unit_group.group">group</a> : AbelianGroup.t,
    <a href="#fld-s_unit_group.fundamentalunits">fundamentalUnits</a> : 'a AlgFunField.elt vector,
    <a href="#fld-s_unit_group.torsiongen">torsionGen</a> : 'a AlgFunField.elt,
    <a href="#fld-s_unit_group.regulator">regulator</a> : IntInf.int,
    <a href="#fld-s_unit_group.toelement">toElement</a> : (AbelianGroup.elt, 'a AlgFunField.elt) MathMap.hom
  }
  val <a href="#val-numberofplacesofdegree">numberOfPlacesOfDegree</a> : 'a AlgFunField.field * int -&gt; IntInf.int
  val <a href="#val-lpolynomial">lPolynomial</a> : 'a AlgFunField.field -&gt; IntPoly.t
  val <a href="#val-zetafunction">zetaFunction</a> : 'a AlgFunField.field -&gt; zeta_data
  val <a href="#val-classnumber">classNumber</a> : 'a AlgFunField.field -&gt; IntInf.int
  val <a href="#val-classgroup">classGroup</a> : 'a AlgFunField.field -&gt; 'a class_group
  val <a href="#val-divisorclass">divisorClass</a> : 'a class_group * 'a Divisor.divisor -&gt; AbelianGroup.elt
  val <a href="#val-isprincipal">isPrincipal</a> : 'a class_group * 'a Divisor.divisor -&gt; 'a AlgFunField.elt option
  val <a href="#val-divisororder">divisorOrder</a> : 'a class_group * 'a Divisor.divisor -&gt; IntInf.int
  val <a href="#val-sunitgroup">sUnitGroup</a> : 'a AlgFunField.field * 'a Places.place list -&gt; 'a s_unit_group
  val <a href="#val-regulator">regulator</a> : 'a AlgFunField.field * 'a Places.place list -&gt; IntInf.int
end
</pre>

## Types

### <a name="type-class_group"></a>`class_group`

```sml
type 'a class_group = {
  field : 'a AlgFunField.field,
  group : AbelianGroup.t,
  classNumber : IntInf.int,
  generators : 'a Divisor.divisor vector,
  toDivisor : (AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom,
  fromDivisor : ('a Divisor.divisor, AbelianGroup.elt) MathMap.hom
}
```

Computed degree-0 divisor class group `Pic^0(F / F_q)` with explicit maps to and from `Div^0(F)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_group.field"></a>`field` | `'a AlgFunField.field` | Parent global function field `F / F_q`. |
| <a name="fld-class_group.group"></a>`group` | `AbelianGroup.t` | Finite abelian group structure `Pic^0(F)`. |
| <a name="fld-class_group.classnumber"></a>`classNumber` | `IntInf.int` | Exact class number `h_F = \|Pic^0(F)\|`. |
| <a name="fld-class_group.generators"></a>`generators` | `'a Divisor.divisor vector` | Degree-0 divisor representatives of canonical generators. |
| <a name="fld-class_group.todivisor"></a>`toDivisor` | `(AbelianGroup.elt, 'a Divisor.divisor) MathMap.hom` | Representative lift `Pic^0(F) -> Div^0(F)`. |
| <a name="fld-class_group.fromdivisor"></a>`fromDivisor` | `('a Divisor.divisor, AbelianGroup.elt) MathMap.hom` | Discrete logarithm `Div^0(F) -> Pic^0(F)`. |

### <a name="type-zeta_data"></a>`zeta_data`

```sml
type zeta_data = {
  constFieldOrder : IntInf.int,
  genus : int,
  lPoly : IntPoly.t,
  denPoly : IntPoly.t,
  classNumber : IntInf.int
}
```

Zeta function `Z_F(T) = L_F(T) / ((1 - T)(1 - q*T))` of a global function field `F / F_q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zeta_data.constfieldorder"></a>`constFieldOrder` | `IntInf.int` | Exact constant field size `q_tilde`. |
| <a name="fld-zeta_data.genus"></a>`genus` | `int` | Geometric genus `g(F)`. |
| <a name="fld-zeta_data.lpoly"></a>`lPoly` | `IntPoly.t` | Numerator `L`\-polynomial `L_F(T)` of degree `2*g`. |
| <a name="fld-zeta_data.denpoly"></a>`denPoly` | `IntPoly.t` | Denominator `(1 - T)(1 - q_tilde * T)`. |
| <a name="fld-zeta_data.classnumber"></a>`classNumber` | `IntInf.int` | `L_F(1) = h_F`. |

### <a name="type-s_unit_group"></a>`s_unit_group`

```sml
type 'a s_unit_group = {
  field : 'a AlgFunField.field,
  places : 'a Places.place vector,
  group : AbelianGroup.t,
  fundamentalUnits : 'a AlgFunField.elt vector,
  torsionGen : 'a AlgFunField.elt,
  regulator : IntInf.int,
  toElement : (AbelianGroup.elt, 'a AlgFunField.elt) MathMap.hom
}
```

`S`\-unit group `O_{F,S}^*` for a finite nonempty set of places `S`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-s_unit_group.field"></a>`field` | `'a AlgFunField.field` | Parent global function field. |
| <a name="fld-s_unit_group.places"></a>`places` | `'a Places.place vector` | Defining finite nonempty place set `S`. |
| <a name="fld-s_unit_group.group"></a>`group` | `AbelianGroup.t` | `Z^(\|S\|-1) (+) F_{q_tilde}^*`. |
| <a name="fld-s_unit_group.fundamentalunits"></a>`fundamentalUnits` | `'a AlgFunField.elt vector` | Independent fundamental `S`\-units generating the free part. |
| <a name="fld-s_unit_group.torsiongen"></a>`torsionGen` | `'a AlgFunField.elt` | Generator of the cyclic constant-field unit group. |
| <a name="fld-s_unit_group.regulator"></a>`regulator` | `IntInf.int` | Exact `S`\-regulator `R_S`. |
| <a name="fld-s_unit_group.toelement"></a>`toElement` | `(AbelianGroup.elt, 'a AlgFunField.elt) MathMap.hom` | Explicit homomorphism `G -> O_{F,S}^*`. |

## Place counts, \`L\`-polynomials, and zeta functions

### <a name="val-numberofplacesofdegree"></a>`numberOfPlacesOfDegree`

```sml
val numberOfPlacesOfDegree : 'a AlgFunField.field * int -> IntInf.int
```

`numberOfPlacesOfDegree (f, d)` counts places of exact degree `d >= 1` over the exact constant field of global `f / F_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` on invalid `d`, non-global `f`, or budget overflow.

**Equivalents** Magma V2.30 H46 `NumberOfPlacesOfDegreeExact`.

### <a name="val-lpolynomial"></a>`lPolynomial`

```sml
val lPolynomial : 'a AlgFunField.field -> IntPoly.t
```

`lPolynomial f` computes the exact numerator `L`\-polynomial `L_F(T) in Z[T]` via place counts up to degree `g` and functional equation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or `Budget` on non-global `f` or budget overflow.

**Equivalents** Magma V2.30 H46 `LPolynomial`.

### <a name="val-zetafunction"></a>`zetaFunction`

```sml
val zetaFunction : 'a AlgFunField.field -> zeta_data
```

`zetaFunction f` returns the complete rational zeta function `Z_F(T)` and class number `L_F(1)` of global `f / F_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or `Budget` on non-global `f` or budget overflow.

**Equivalents** Magma V2.30 H46 `ZetaFunction`.

### <a name="val-classnumber"></a>`classNumber`

```sml
val classNumber : 'a AlgFunField.field -> IntInf.int
```

`classNumber f` returns the exact divisor class number `h_F = L_F(1) = |Pic^0(F)|`.

**Equivalents** Magma V2.30 H46 `ClassNumber`.

## Divisor class group \`Pic^0(F / F\_q)\`

### <a name="val-classgroup"></a>`classGroup`

```sml
val classGroup : 'a AlgFunField.field -> 'a class_group
```

`classGroup f` computes `Pic^0(F / F_q)` via Hess's relation-lattice algorithm certified against `L_F(1)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or `Budget` on non-global `f` or budget overflow.

**Equivalents** Magma V2.30 H46 `ClassGroup`.

### <a name="val-divisorclass"></a>`divisorClass`

```sml
val divisorClass : 'a class_group * 'a Divisor.divisor -> AbelianGroup.elt
```

`divisorClass (cg, d)` maps degree-`0` divisor `d` to its class in `cg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `Divisor.degree d <> 0`.

### <a name="val-isprincipal"></a>`isPrincipal`

```sml
val isPrincipal : 'a class_group * 'a Divisor.divisor -> 'a AlgFunField.elt option
```

`isPrincipal (cg, d)` tests whether degree-`0` divisor `d` is principal, returning `SOME alpha` with `div(alpha) = d` or `NONE`.

**Equivalents** Magma V2.30 H46 `IsPrincipal`.

### <a name="val-divisororder"></a>`divisorOrder`

```sml
val divisorOrder : 'a class_group * 'a Divisor.divisor -> IntInf.int
```

`divisorOrder (cg, d)` returns the exact finite order of degree-`0` divisor `d` in `Pic^0(F)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `Divisor.degree d <> 0`.

## \`S\`-unit groups and regulators

### <a name="val-sunitgroup"></a>`sUnitGroup`

```sml
val sUnitGroup : 'a AlgFunField.field * 'a Places.place list -> 'a s_unit_group
```

`sUnitGroup (f, places)` computes the `S`\-unit group `O_{F,S}^*` and exact regulator for nonempty `places`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` if `places` is empty, `f` is non-global, or budget is exceeded.

**Equivalents** Magma V2.30 H46 `SUnitGroup`, `Regulator`.

### <a name="val-regulator"></a>`regulator`

```sml
val regulator : 'a AlgFunField.field * 'a Places.place list -> IntInf.int
```

`regulator (f, places)` returns the exact `S`\-regulator of global `f / F_q` at nonempty `places`.

**Equivalents** Magma V2.30 H46 `Regulator`.

---

<sub>Generated by runedoc from lib/math/funfield/fun\_class\_group\_sig.sml; do not edit.</sub>
