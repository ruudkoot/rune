# signature MAGMA_ALG_SYM

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_SYM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_SYM
structure MagmaAlgSym :> MAGMA_ALG_SYM where type 'a symfn = 'a SymFn.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgSym`](../str/MagmaAlgSym.md) | Magma V2.30 typed Symmetric Functions compatibility facade (`H159`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Symmetric Functions compatibility facade (`H159`).

**Equivalents** Magma V2.30 `H159` ([`Schur`](#val-schur), [`Elementary`](#val-elementary), [`Homogeneous`](#val-homogeneous),
[`PowerSum`](#val-powersum), [`Monomial`](#val-monomial), [`Omega`](#val-omega), [`KostkaNumber`](#val-kostkanumber), [`SymmetricCharacterValue`](#val-symmetriccharactervalue),
[`LittlewoodRichardsonTensor`](#val-littlewoodrichardsontensor), [`SkewSchur`](#val-skewschur), [`InnerProduct`](#val-innerproduct), [`Plethysm`](#val-plethysm),
[`FrobeniusImage`](#val-frobeniusimage), [`Polynomial`](#val-polynomial)).

## Interface

<pre>
signature MAGMA_ALG_SYM =
sig
  type 'a <a href="#type-symfn">symfn</a>
  type <a href="#type-partition">partition</a> = SymFn.partition
  type <a href="#type-basis">basis</a> = SymFn.basis
  val <a href="#val-zero">Zero</a> : basis -&gt; 'a symfn
  val <a href="#val-one">One</a> : 'a RingCtx.ring_ctx -&gt; basis -&gt; 'a symfn
  val <a href="#val-const">Const</a> : 'a RingCtx.ring_ctx -&gt; basis * 'a -&gt; 'a symfn
  val <a href="#val-basiselement">BasisElement</a> : 'a RingCtx.ring_ctx -&gt; basis * partition -&gt; 'a symfn
  val <a href="#val-schurelement">SchurElement</a> : 'a RingCtx.ring_ctx -&gt; partition -&gt; 'a symfn
  val <a href="#val-elementaryelement">ElementaryElement</a> : 'a RingCtx.ring_ctx -&gt; partition -&gt; 'a symfn
  val <a href="#val-homogeneouselement">HomogeneousElement</a> : 'a RingCtx.ring_ctx -&gt; partition -&gt; 'a symfn
  val <a href="#val-powersumelement">PowerSumElement</a> : 'a RingCtx.ring_ctx -&gt; partition -&gt; 'a symfn
  val <a href="#val-monomialelement">MonomialElement</a> : 'a RingCtx.ring_ctx -&gt; partition -&gt; 'a symfn
  val <a href="#val-fromterms">FromTerms</a> : 'a RingCtx.ring_ctx -&gt; basis * (partition * 'a) list -&gt; 'a symfn
  val <a href="#val-toterms">ToTerms</a> : 'a symfn -&gt; (partition * 'a) list
  val <a href="#val-basisof">BasisOf</a> : 'a symfn -&gt; basis
  val <a href="#val-iszero">IsZero</a> : 'a symfn -&gt; bool
  val <a href="#val-degree">Degree</a> : 'a symfn -&gt; int
  val <a href="#val-ishomogeneous">IsHomogeneous</a> : 'a symfn -&gt; bool
  val <a href="#val-coefficient">Coefficient</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * partition -&gt; 'a
  val <a href="#val-equal">Equal</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * 'a symfn -&gt; bool
  val <a href="#val-tostring">ToString</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; string
  val <a href="#val-add">Add</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * 'a symfn -&gt; 'a symfn
  val <a href="#val-sub">Sub</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * 'a symfn -&gt; 'a symfn
  val <a href="#val-neg">Neg</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-scale">Scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a symfn -&gt; 'a symfn
  val <a href="#val-mul">Mul</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * 'a symfn -&gt; 'a symfn
  val <a href="#val-pow">Pow</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * int -&gt; 'a symfn
  val <a href="#val-omega">Omega</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-tobasis">ToBasis</a> : 'a RingCtx.ring_ctx -&gt; basis -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-schur">Schur</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-elementary">Elementary</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-homogeneous">Homogeneous</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-powersum">PowerSum</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-monomial">Monomial</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn -&gt; 'a symfn
  val <a href="#val-kostkanumber">KostkaNumber</a> : partition * partition -&gt; IntInf.int
  val <a href="#val-symmetriccharactervalue">SymmetricCharacterValue</a> : partition * partition -&gt; IntInf.int
  val <a href="#val-centralizerorder">CentralizerOrder</a> : partition -&gt; IntInf.int
  val <a href="#val-littlewoodrichardsontensor">LittlewoodRichardsonTensor</a> : partition * partition * partition -&gt; IntInf.int
  val <a href="#val-skewschur">SkewSchur</a> : 'a RingCtx.ring_ctx -&gt; partition * partition -&gt; 'a symfn
  val <a href="#val-innerproduct">InnerProduct</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * 'a symfn -&gt; 'a
  val <a href="#val-plethysm">Plethysm</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * 'a symfn -&gt; 'a symfn
  val <a href="#val-frobeniusimage">FrobeniusImage</a> : 'a RingCtx.ring_ctx -&gt; int * (partition -&gt; 'a) -&gt; 'a symfn
  val <a href="#val-polynomial">Polynomial</a> : 'a RingCtx.ring_ctx -&gt; 'a symfn * MPoly.ring_spec -&gt; 'a MPoly.mpoly
end
</pre>

### <a name="type-symfn"></a>`symfn`

```sml
type 'a symfn
```

Symmetric function handle (`'a SymFn.t`, refined via `where type`).

### <a name="type-partition"></a>`partition`

```sml
type partition = SymFn.partition
```

Partition index ([`SymFn.partition`](../../../math/comb/sig/SYM_FN.md#type-partition)).

### <a name="type-basis"></a>`basis`

```sml
type basis = SymFn.basis
```

Classical symmetric function basis tag ([`SymFn.basis`](../../../math/comb/sig/SYM_FN.md#type-basis)).

### <a name="val-zero"></a>`Zero`

```sml
val Zero : basis -> 'a symfn
```

`Zero b` returns the zero symmetric function in basis `b`.

### <a name="val-one"></a>`One`

```sml
val One : 'a RingCtx.ring_ctx -> basis -> 'a symfn
```

`One ctx b` returns `1` in basis `b` over commutative ring `ctx`.

### <a name="val-const"></a>`Const`

```sml
val Const : 'a RingCtx.ring_ctx -> basis * 'a -> 'a symfn
```

`Const ctx (b, c)` returns constant `c * 1` in basis `b`.

### <a name="val-basiselement"></a>`BasisElement`

```sml
val BasisElement : 'a RingCtx.ring_ctx -> basis * partition -> 'a symfn
```

`BasisElement ctx (b, lambda)` returns the basis element indexed by `lambda` in basis `b`.

### <a name="val-schurelement"></a>`SchurElement`

```sml
val SchurElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn
```

`SchurElement ctx lambda` returns the Schur basis element `s_lambda`.

### <a name="val-elementaryelement"></a>`ElementaryElement`

```sml
val ElementaryElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn
```

`ElementaryElement ctx lambda` returns the elementary basis element `e_lambda`.

### <a name="val-homogeneouselement"></a>`HomogeneousElement`

```sml
val HomogeneousElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn
```

`HomogeneousElement ctx lambda` returns the complete homogeneous basis element `h_lambda`.

### <a name="val-powersumelement"></a>`PowerSumElement`

```sml
val PowerSumElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn
```

`PowerSumElement ctx lambda` returns the power-sum basis element `p_lambda`.

### <a name="val-monomialelement"></a>`MonomialElement`

```sml
val MonomialElement : 'a RingCtx.ring_ctx -> partition -> 'a symfn
```

`MonomialElement ctx lambda` returns the monomial basis element `m_lambda`.

### <a name="val-fromterms"></a>`FromTerms`

```sml
val FromTerms : 'a RingCtx.ring_ctx -> basis * (partition * 'a) list -> 'a symfn
```

`FromTerms ctx (b, terms)` builds a symmetric function in basis `b` from `(partition, coeff)` pairs.

### <a name="val-toterms"></a>`ToTerms`

```sml
val ToTerms : 'a symfn -> (partition * 'a) list
```

`ToTerms f` returns canonical `(partition, coeff)` terms of `f`.

### <a name="val-basisof"></a>`BasisOf`

```sml
val BasisOf : 'a symfn -> basis
```

`BasisOf f` returns the active basis of `f`.

### <a name="val-iszero"></a>`IsZero`

```sml
val IsZero : 'a symfn -> bool
```

`IsZero f` returns `true` iff `f = 0`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : 'a symfn -> int
```

`Degree f` returns the maximum degree of nonzero terms in `f` (or `~1` if zero).

### <a name="val-ishomogeneous"></a>`IsHomogeneous`

```sml
val IsHomogeneous : 'a symfn -> bool
```

`IsHomogeneous f` returns `true` iff `f` is homogeneous.

### <a name="val-coefficient"></a>`Coefficient`

```sml
val Coefficient : 'a RingCtx.ring_ctx -> 'a symfn * partition -> 'a
```

`Coefficient ctx (f, lambda)` returns the coefficient of `lambda` in `f`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> bool
```

`Equal ctx (f, g)` tests mathematical equality of symmetric functions `f` and `g`.

### <a name="val-tostring"></a>`ToString`

```sml
val ToString : 'a RingCtx.ring_ctx -> 'a symfn -> string
```

`ToString ctx f` formats `f` in ASCII notation.

### <a name="val-add"></a>`Add`

```sml
val Add : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn
```

`Add ctx (f, g)` computes `f + g`.

### <a name="val-sub"></a>`Sub`

```sml
val Sub : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn
```

`Sub ctx (f, g)` computes `f - g`.

### <a name="val-neg"></a>`Neg`

```sml
val Neg : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`Neg ctx f` computes `-f`.

### <a name="val-scale"></a>`Scale`

```sml
val Scale : 'a RingCtx.ring_ctx -> 'a * 'a symfn -> 'a symfn
```

`Scale ctx (c, f)` computes `c * f`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn
```

`Mul ctx (f, g)` computes the symmetric-function product `f * g`.

### <a name="val-pow"></a>`Pow`

```sml
val Pow : 'a RingCtx.ring_ctx -> 'a symfn * int -> 'a symfn
```

`Pow ctx (f, n)` computes `f^n` (`n >= 0`).

### <a name="val-omega"></a>`Omega`

```sml
val Omega : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`Omega ctx f` applies the fundamental involution `omega` to `f`.

### <a name="val-tobasis"></a>`ToBasis`

```sml
val ToBasis : 'a RingCtx.ring_ctx -> basis -> 'a symfn -> 'a symfn
```

`ToBasis ctx b f` converts `f` into basis `b`.

### <a name="val-schur"></a>`Schur`

```sml
val Schur : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`Schur ctx f` coerces `f` into the Schur basis.

### <a name="val-elementary"></a>`Elementary`

```sml
val Elementary : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`Elementary ctx f` coerces `f` into the elementary basis.

### <a name="val-homogeneous"></a>`Homogeneous`

```sml
val Homogeneous : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`Homogeneous ctx f` coerces `f` into the complete homogeneous basis.

### <a name="val-powersum"></a>`PowerSum`

```sml
val PowerSum : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`PowerSum ctx f` coerces `f` into the power-sum basis.

### <a name="val-monomial"></a>`Monomial`

```sml
val Monomial : 'a RingCtx.ring_ctx -> 'a symfn -> 'a symfn
```

`Monomial ctx f` coerces `f` into the monomial basis.

### <a name="val-kostkanumber"></a>`KostkaNumber`

```sml
val KostkaNumber : partition * partition -> IntInf.int
```

`KostkaNumber (lambda, mu)` computes the Kostka number `K_{lambda, mu}`.

### <a name="val-symmetriccharactervalue"></a>`SymmetricCharacterValue`

```sml
val SymmetricCharacterValue : partition * partition -> IntInf.int
```

`SymmetricCharacterValue (lambda, mu)` computes `chi^lambda(mu)` via Murnaghan-Nakayama.

### <a name="val-centralizerorder"></a>`CentralizerOrder`

```sml
val CentralizerOrder : partition -> IntInf.int
```

`CentralizerOrder mu` computes `z_mu` for cycle type `mu`.

### <a name="val-littlewoodrichardsontensor"></a>`LittlewoodRichardsonTensor`

```sml
val LittlewoodRichardsonTensor : partition * partition * partition -> IntInf.int
```

`LittlewoodRichardsonTensor (lambda, mu, nu)` computes the LR coefficient `c^lambda_{mu, nu}`.

### <a name="val-skewschur"></a>`SkewSchur`

```sml
val SkewSchur : 'a RingCtx.ring_ctx -> partition * partition -> 'a symfn
```

`SkewSchur ctx (lambda, mu)` computes the skew Schur function `s_{lambda / mu}`.

### <a name="val-innerproduct"></a>`InnerProduct`

```sml
val InnerProduct : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a
```

`InnerProduct ctx (f, g)` computes the Hall inner product `<f, g>`.

### <a name="val-plethysm"></a>`Plethysm`

```sml
val Plethysm : 'a RingCtx.ring_ctx -> 'a symfn * 'a symfn -> 'a symfn
```

`Plethysm ctx (f, g)` computes the plethysm `f[g]`.

### <a name="val-frobeniusimage"></a>`FrobeniusImage`

```sml
val FrobeniusImage : 'a RingCtx.ring_ctx -> int * (partition -> 'a) -> 'a symfn
```

`FrobeniusImage ctx (n, classFn)` computes the Frobenius characteristic of `classFn` on `S_n`.

### <a name="val-polynomial"></a>`Polynomial`

```sml
val Polynomial : 'a RingCtx.ring_ctx -> 'a symfn * MPoly.ring_spec -> 'a MPoly.mpoly
```

`Polynomial ctx (f, spec)` expands `f` into a multivariate polynomial over `spec`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
