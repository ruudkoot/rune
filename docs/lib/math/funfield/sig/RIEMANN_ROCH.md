# signature RIEMANN_ROCH

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **RIEMANN_ROCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/riemann\_roch\_sig.sml](../../../../../lib/math/funfield/riemann_roch_sig.sml) |

## Synopsis

```sml
signature RIEMANN_ROCH
structure RiemannRoch :> RIEMANN_ROCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RiemannRoch`](../str/RiemannRoch.md) |  | [lib/math/funfield/riemann\_roch.sml](../../../../../lib/math/funfield/riemann_roch.sml) |

Hess's Riemann-Roch algorithm for algebraic function fields: computing
Riemann-Roch spaces `L(D)` via Paulus-Hess ideal lattice reduction over
`K[x]` and `O_{F,oo}`, explicit [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom) embeddings `K^l(D) -> F`,
index of speciality, gap numbers, Weierstrass places, holomorphic
differentials, and function field automorphisms.

**Equivalents** Magma V2.30 H46 `RiemannRochSpace`, `Dimension`,
`IndexOfSpeciality`, `GapNumbers`, `WeierstrassPlaces`,
`DifferentialSpace`, `CanonicalMap`, `Automorphisms`.

## Contents

[Types](#types) &middot;
[Riemann-Roch spaces and dimensions](#riemann-roch-spaces-and-dimensions) &middot;
[Gap numbers, Weierstrass places, and reduction](#gap-numbers-weierstrass-places-and-reduction) &middot;
[Function field automorphisms](#function-field-automorphisms)

## Interface

<pre>
signature RIEMANN_ROCH =
sig
  type 'a <a href="#type-rr_space">rr_space</a> = {
    <a href="#fld-rr_space.divisor">divisor</a> : 'a Divisor.divisor,
    <a href="#fld-rr_space.dim">dim</a> : int,
    <a href="#fld-rr_space.basis">basis</a> : 'a AlgFunField.elt vector,
    <a href="#fld-rr_space.map">map</a> : ('a vector, 'a AlgFunField.elt) MathMap.hom
  }
  type 'a <a href="#type-diff_space">diff_space</a> = {
    <a href="#fld-diff_space.divisor">divisor</a> : 'a Divisor.divisor,
    <a href="#fld-diff_space.dim">dim</a> : int,
    <a href="#fld-diff_space.basis">basis</a> : 'a Divisor.differential vector,
    <a href="#fld-diff_space.map">map</a> : ('a vector, 'a Divisor.differential) MathMap.hom
  }
  type 'a <a href="#type-field_auto">field_auto</a> = {
    <a href="#fld-field_auto.field">field</a> : 'a AlgFunField.field,
    <a href="#fld-field_auto.ximage">xImage</a> : 'a AlgFunField.elt,
    <a href="#fld-field_auto.yimage">yImage</a> : 'a AlgFunField.elt,
    <a href="#fld-field_auto.hom">hom</a> : ('a AlgFunField.elt, 'a AlgFunField.elt) MathMap.hom
  }
  val <a href="#val-riemannrochspace">riemannRochSpace</a> : 'a Divisor.divisor -&gt; 'a rr_space
  val <a href="#val-dimension">dimension</a> : 'a Divisor.divisor -&gt; int
  val <a href="#val-basis">basis</a> : 'a Divisor.divisor -&gt; 'a AlgFunField.elt vector
  val <a href="#val-indexofspeciality">indexOfSpeciality</a> : 'a Divisor.divisor -&gt; int
  val <a href="#val-isspecial">isSpecial</a> : 'a Divisor.divisor -&gt; bool
  val <a href="#val-differentialspace">differentialSpace</a> : 'a Divisor.divisor -&gt; 'a diff_space
  val <a href="#val-holomorphicdifferentials">holomorphicDifferentials</a> : 'a AlgFunField.field -&gt; 'a diff_space
  val <a href="#val-gapnumbers">gapNumbers</a> : 'a Places.place -&gt; int list
  val <a href="#val-weierstrassweight">weierstrassWeight</a> : 'a Places.place -&gt; int
  val <a href="#val-isweierstrassplace">isWeierstrassPlace</a> : 'a Places.place -&gt; bool
  val <a href="#val-weierstrassplaces">weierstrassPlaces</a> : 'a AlgFunField.field -&gt; ('a Places.place * int) list
  val <a href="#val-reduction">reduction</a> : 'a Divisor.divisor * 'a Divisor.divisor -&gt; {<a href="#fld-reduction.reduced">reduced</a> : 'a Divisor.divisor, <a href="#fld-reduction.shift">shift</a> : int, <a href="#fld-reduction.witness">witness</a> : 'a AlgFunField.elt}
  val <a href="#val-isprincipaldivisor">isPrincipalDivisor</a> : 'a Divisor.divisor -&gt; 'a AlgFunField.elt option
  val <a href="#val-islinearlyequivalent">isLinearlyEquivalent</a> : 'a Divisor.divisor * 'a Divisor.divisor -&gt; 'a AlgFunField.elt option
  val <a href="#val-automorphisms">automorphisms</a> : 'a AlgFunField.field -&gt; 'a field_auto list
end
</pre>

## Types

### <a name="type-rr_space"></a>`rr_space`

```sml
type 'a rr_space = {
  divisor : 'a Divisor.divisor,
  dim : int,
  basis : 'a AlgFunField.elt vector,
  map : ('a vector, 'a AlgFunField.elt) MathMap.hom
}
```

Computed Riemann-Roch space `L(D) = {f in F^* : div(f) + D >= 0} U {0}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rr_space.divisor"></a>`divisor` | `'a Divisor.divisor` | Input divisor `D`. |
| <a name="fld-rr_space.dim"></a>`dim` | `int` | Exact dimension `l(D) = dim_K L(D)`. |
| <a name="fld-rr_space.basis"></a>`basis` | `'a AlgFunField.elt vector` | `K`\-basis of `L(D)` inside `F`. |
| <a name="fld-rr_space.map"></a>`map` | `('a vector, 'a AlgFunField.elt) MathMap.hom` | Linear isomorphism `K^l(D) -> L(D) <= F` with preimage. |

### <a name="type-diff_space"></a>`diff_space`

```sml
type 'a diff_space = {
  divisor : 'a Divisor.divisor,
  dim : int,
  basis : 'a Divisor.differential vector,
  map : ('a vector, 'a Divisor.differential) MathMap.hom
}
```

Space of differentials `Omega(D) = {w in Omega_F : div(w) >= D} U {0}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_space.divisor"></a>`divisor` | `'a Divisor.divisor` | Lower bound divisor `D`. |
| <a name="fld-diff_space.dim"></a>`dim` | `int` | Dimension `i(D) = dim_K Omega(D)`. |
| <a name="fld-diff_space.basis"></a>`basis` | `'a Divisor.differential vector` | `K`\-basis of `Omega(D)`. |
| <a name="fld-diff_space.map"></a>`map` | `('a vector, 'a Divisor.differential) MathMap.hom` | Linear map `K^i(D) -> Omega(D)`. |

### <a name="type-field_auto"></a>`field_auto`

```sml
type 'a field_auto = {
  field : 'a AlgFunField.field,
  xImage : 'a AlgFunField.elt,
  yImage : 'a AlgFunField.elt,
  hom : ('a AlgFunField.elt, 'a AlgFunField.elt) MathMap.hom
}
```

Function field automorphism `sigma in Aut_K(F)` given by images of `(x, y)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_auto.field"></a>`field` | `'a AlgFunField.field` | Parent function field `F`. |
| <a name="fld-field_auto.ximage"></a>`xImage` | `'a AlgFunField.elt` | Image `sigma(x) in F`. |
| <a name="fld-field_auto.yimage"></a>`yImage` | `'a AlgFunField.elt` | Image `sigma(y) in F`. |
| <a name="fld-field_auto.hom"></a>`hom` | `('a AlgFunField.elt, 'a AlgFunField.elt) MathMap.hom` | Field automorphism homomorphism. |

## Riemann-Roch spaces and dimensions

### <a name="val-riemannrochspace"></a>`riemannRochSpace`

```sml
val riemannRochSpace : 'a Divisor.divisor -> 'a rr_space
```

`riemannRochSpace d` computes `L(d)` via Hess's ideal-lattice reduction over finite and infinite maximal orders.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` or `Unsupported` if lattice dimension exceeds budget or field is inseparable.

**Equivalents** Magma V2.30 H46 `RiemannRochSpace`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'a Divisor.divisor -> int
```

`dimension d` returns the exact Riemann-Roch dimension `l(d) = dim L(d)`.

**Equivalents** Magma V2.30 H46 `Dimension`.

### <a name="val-basis"></a>`basis`

```sml
val basis : 'a Divisor.divisor -> 'a AlgFunField.elt vector
```

`basis d` returns a `K`\-basis of `L(d)` inside `F`.

**Equivalents** Magma V2.30 H46 `Basis(D)`.

### <a name="val-indexofspeciality"></a>`indexOfSpeciality`

```sml
val indexOfSpeciality : 'a Divisor.divisor -> int
```

`indexOfSpeciality d` returns `i(d) = l(K_F - d) = l(d) - deg(d) + g - 1`.

**Equivalents** Magma V2.30 H46 `IndexOfSpeciality`.

### <a name="val-isspecial"></a>`isSpecial`

```sml
val isSpecial : 'a Divisor.divisor -> bool
```

`isSpecial d` returns `true` iff `indexOfSpeciality d > 0`.

**Equivalents** Magma V2.30 H46 `IsSpecial`.

### <a name="val-differentialspace"></a>`differentialSpace`

```sml
val differentialSpace : 'a Divisor.divisor -> 'a diff_space
```

`differentialSpace d` computes `Omega(d) = {w : div(w) >= d} U {0}` and its linear embedding.

**Equivalents** Magma V2.30 H46 `DifferentialSpace`.

### <a name="val-holomorphicdifferentials"></a>`holomorphicDifferentials`

```sml
val holomorphicDifferentials : 'a AlgFunField.field -> 'a diff_space
```

`holomorphicDifferentials f` computes the `g`\-dimensional space `Omega(0)` of holomorphic differentials of `f`.

## Gap numbers, Weierstrass places, and reduction

### <a name="val-gapnumbers"></a>`gapNumbers`

```sml
val gapNumbers : 'a Places.place -> int list
```

`gapNumbers p` computes the Weierstrass gap sequence `1 <= n_1 < ... < n_g <= 2*g - 1` at place `p`.

**Equivalents** Magma V2.30 H46 `GapNumbers`.

### <a name="val-weierstrassweight"></a>`weierstrassWeight`

```sml
val weierstrassWeight : 'a Places.place -> int
```

`weierstrassWeight p` returns the Weierstrass weight `sum (n_i - i)` of place `p`.

### <a name="val-isweierstrassplace"></a>`isWeierstrassPlace`

```sml
val isWeierstrassPlace : 'a Places.place -> bool
```

`isWeierstrassPlace p` returns `true` iff `weierstrassWeight p > 0`.

### <a name="val-weierstrassplaces"></a>`weierstrassPlaces`

```sml
val weierstrassPlaces : 'a AlgFunField.field -> ('a Places.place * int) list
```

`weierstrassPlaces f` computes all Weierstrass places of `f` (for `genus f >= 2`) via the Wronskian divisor of holomorphic differentials.

**Equivalents** Magma V2.30 H46 `WeierstrassPlaces`.

### <a name="val-reduction"></a>`reduction`

```sml
val reduction : 'a Divisor.divisor * 'a Divisor.divisor -> {reduced : 'a Divisor.divisor, shift : int, witness : 'a AlgFunField.elt}
```

`reduction (d, baseDiv)` reduces `d` modulo principal divisors relative to `baseDiv`, returning `(effDiv, shift, witness)`.

**Equivalents** Magma V2.30 H46 `Reduction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reduction.reduced"></a>`reduced` | `'a Divisor.divisor` |  |
| <a name="fld-reduction.shift"></a>`shift` | `int` |  |
| <a name="fld-reduction.witness"></a>`witness` | `'a AlgFunField.elt` |  |

### <a name="val-isprincipaldivisor"></a>`isPrincipalDivisor`

```sml
val isPrincipalDivisor : 'a Divisor.divisor -> 'a AlgFunField.elt option
```

`isPrincipalDivisor d` tests whether degree-`0` divisor `d` is principal, returning `SOME alpha` with `div(alpha) = d` or `NONE`.

**Equivalents** Magma V2.30 H46 `IsPrincipal`.

### <a name="val-islinearlyequivalent"></a>`isLinearlyEquivalent`

```sml
val isLinearlyEquivalent : 'a Divisor.divisor * 'a Divisor.divisor -> 'a AlgFunField.elt option
```

`isLinearlyEquivalent (d1, d2)` tests whether `d1 - d2` is principal, returning `SOME alpha` with `d1 - d2 = div(alpha)` or `NONE`.

**Equivalents** Magma V2.30 H46 `IsLinearlyEquivalent`.

## Function field automorphisms

### <a name="val-automorphisms"></a>`automorphisms`

```sml
val automorphisms : 'a AlgFunField.field -> 'a field_auto list
```

`automorphisms f` enumerates `K`\-automorphisms of global or low-genus function field `f` bounded by `AlgFunField.budget f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` or `Unsupported` when automorphism group is infinite or exceeds budget.

**Equivalents** Magma V2.30 H46 `Automorphisms`.

---

<sub>Generated by runedoc from lib/math/funfield/riemann\_roch\_sig.sml; do not edit.</sub>
