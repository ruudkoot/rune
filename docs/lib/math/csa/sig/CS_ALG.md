# signature CS_ALG

[Central Simple Algebras](../README.md) &rsaquo; Mathematics &rsaquo; **CS_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 62 of 62 entries documented |
| Tests | not listed |
| Source | [lib/math/csa/cs\_alg\_sig.sml](../../../../../lib/math/csa/cs_alg_sig.sml) |

## Synopsis

```sml
signature CS_ALG
structure CsAlg :> CS_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CsAlg`](../str/CsAlg.md) |  | [lib/math/csa/cs\_alg.sml](../../../../../lib/math/csa/cs_alg.sml) |

Central simple, cyclic, and quaternion algebras over number fields:
Hasse invariants, Schur index, ramified places, splitting and Skolem-Noether
isomorphisms, Eichler orders, residue reductions (`algmodpr`), and full
order/lattice arithmetic (`alglat*`).

**Equivalents** PARI/GP `alginit`, `algdegree`, `algdisc`, `algaut`, `algb`,
`algbasis`, `alginvbasis`, `algrelmultable`, `algalgtobasis`,
`algbasistoalg`, `algeltfromnf`, `algisquatalg`, `algquattobasis`,
`algbasistoquat`, `alghasse`, `alghassef`, `alghassei`, `algindex`,
`algisramified`, `algramifiedplaces`, `algissplit`, `algsplit`,
`algsplittingdata`, `algsplittingfield`, `algskolemnoether`,
`algeichlerbasis`, `algmakeintegral`, `algnewprec`, `algmodprinit`,
`algmodpr`, `algmodprlift`, `alglatadd`, `alglatcontains`, `alglatelement`,
`alglathnf`, `alglatindex`, `alglatinter`, `alglatlefttransporter`,
`alglatrighttransporter`, `alglatmul`, `alglatsubset`; Magma `AlgAss`,
`AlgQuat`.

## Contents

[Types](#types) &middot;
[Initialization (cyclic, quaternion, and Hasse-invariant)](#initialization-cyclic-quaternion-and-hasse-invariant) &middot;
[Structure invariants, bases, and conversions](#structure-invariants-bases-and-conversions) &middot;
[Element arithmetic, norms, traces, and characteristic polynomials](#element-arithmetic-norms-traces-and-characteristic-polynomials) &middot;
[Hasse invariants, splitting, Skolem-Noether, Eichler orders, and \`modpr\`](#hasse-invariants-splitting-skolem-noether-eichler-orders-and-modpr) &middot;
[Lattice and order arithmetic (\`alglat\*\`)](#lattice-and-order-arithmetic-alglat) &middot;
[Relative quaternion hook for \`AssocAlg\`](#relative-quaternion-hook-for-assocalg)

## Interface

<pre>
signature CS_ALG =
sig
  type <a href="#type-t">t</a>
  eqtype <a href="#type-elt">elt</a>
  eqtype <a href="#type-lattice">lattice</a>
  type <a href="#type-modpr">modpr</a>
  datatype <a href="#type-place">place</a> =
      <a href="#con-finiteplace">FinitePlace</a> of Nf.prime_ideal
    | <a href="#con-realplace">RealPlace</a> of int
  val <a href="#val-initcyclic">initCyclic</a> : {<a href="#fld-initcyclic.center">center</a> : Nf.t, <a href="#fld-initcyclic.relpoly">relPoly</a> : Nf.elt PolyCtx.poly, <a href="#fld-initcyclic.aut">aut</a> : Nf.elt PolyCtx.poly, <a href="#fld-initcyclic.b">b</a> : Nf.elt, <a href="#fld-initcyclic.maxorder">maxOrder</a> : bool} -&gt; t
  val <a href="#val-initquaternion">initQuaternion</a> : {<a href="#fld-initquaternion.center">center</a> : Nf.t, <a href="#fld-initquaternion.a">a</a> : Nf.elt, <a href="#fld-initquaternion.b">b</a> : Nf.elt, <a href="#fld-initquaternion.maxorder">maxOrder</a> : bool} -&gt; t
  val <a href="#val-initfromhasse">initFromHasse</a> : {<a href="#fld-initfromhasse.center">center</a> : Nf.t, <a href="#fld-initfromhasse.degree">degree</a> : int, <a href="#fld-initfromhasse.finitehasse">finiteHasse</a> : (Nf.prime_ideal * int) list, <a href="#fld-initfromhasse.realhasse">realHasse</a> : int vector, <a href="#fld-initfromhasse.maxorder">maxOrder</a> : bool} -&gt; t
  val <a href="#val-newprec">newPrec</a> : t * int -&gt; t
  val <a href="#val-centernf">centerNf</a> : t -&gt; Nf.t
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-disc">disc</a> : t -&gt; IntInf.int
  val <a href="#val-aut">aut</a> : t -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-belem">bElem</a> : t -&gt; Nf.elt
  val <a href="#val-basis">basis</a> : t -&gt; RatMat.t
  val <a href="#val-invbasis">invBasis</a> : t -&gt; RatMat.t
  val <a href="#val-relmultable">relMulTable</a> : t -&gt; Nf.elt vector vector vector
  val <a href="#val-algtobasis">algToBasis</a> : t * elt -&gt; Rational.t vector
  val <a href="#val-basistoalg">basisToAlg</a> : t * Rational.t vector -&gt; elt
  val <a href="#val-eltfromnf">eltFromNf</a> : t * Nf.elt -&gt; elt
  val <a href="#val-isquatalg">isQuatAlg</a> : t -&gt; (Nf.elt * Nf.elt) option
  val <a href="#val-quattobasis">quatToBasis</a> : t * Nf.elt vector -&gt; Rational.t vector
  val <a href="#val-basistoquat">basisToQuat</a> : t * Rational.t vector -&gt; Nf.elt vector
  val <a href="#val-makeintegral">makeIntegral</a> : RatMat.t vector * bool -&gt; IntMat.t vector * IntInf.int
  val <a href="#val-zero">zero</a> : t -&gt; elt
  val <a href="#val-one">one</a> : t -&gt; elt
  val <a href="#val-add">add</a> : t * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : t * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : t * elt -&gt; elt
  val <a href="#val-mul">mul</a> : t * elt * elt -&gt; elt
  val <a href="#val-sqr">sqr</a> : t * elt -&gt; elt
  val <a href="#val-pow">pow</a> : t * elt * IntInf.int -&gt; elt
  val <a href="#val-invopt">invOpt</a> : t * elt -&gt; elt option
  val <a href="#val-norm">norm</a> : t * elt -&gt; Nf.elt
  val <a href="#val-trace">trace</a> : t * elt -&gt; Nf.elt
  val <a href="#val-charpoly">charPoly</a> : t * elt -&gt; Nf.elt PolyCtx.poly
  val <a href="#val-hasse">hasse</a> : t * place -&gt; Rational.t
  val <a href="#val-hassefinite">hasseFinite</a> : t -&gt; (Nf.prime_ideal * Rational.t) list
  val <a href="#val-hasseinf">hasseInf</a> : t -&gt; Rational.t vector
  val <a href="#val-index">index</a> : t * place option -&gt; int
  val <a href="#val-isramified">isRamified</a> : t * place -&gt; bool
  val <a href="#val-ramifiedplaces">ramifiedPlaces</a> : t -&gt; place list
  val <a href="#val-issplit">isSplit</a> : t -&gt; bool
  val <a href="#val-split">split</a> : t -&gt; (elt -&gt; Nf.elt vector vector) option
  val <a href="#val-splittingdata">splittingData</a> : t -&gt; Rnf.t * Nf.elt PolyCtx.poly * Nf.elt
  val <a href="#val-splittingfield">splittingField</a> : t -&gt; Rnf.t
  val <a href="#val-skolemnoether">skolemNoether</a> : t * (elt -&gt; elt) -&gt; elt
  val <a href="#val-eichlerbasis">eichlerBasis</a> : t * Ideal.t -&gt; lattice
  val <a href="#val-modprinit">modPrInit</a> : t * Nf.prime_ideal -&gt; modpr
  val <a href="#val-modpr">modPr</a> : t * elt * modpr -&gt; FiniteField.elt vector vector
  val <a href="#val-modprlift">modPrLift</a> : t * FiniteField.elt vector vector * modpr -&gt; elt
  val <a href="#val-lathnf">latHnf</a> : t * RatMat.t -&gt; lattice
  val <a href="#val-latadd">latAdd</a> : t * lattice * lattice -&gt; lattice
  val <a href="#val-latinter">latInter</a> : t * lattice * lattice -&gt; lattice
  val <a href="#val-latmul">latMul</a> : t * lattice * lattice -&gt; lattice
  val <a href="#val-latcontains">latContains</a> : t * lattice * elt -&gt; IntInf.int vector option
  val <a href="#val-latelement">latElement</a> : t * lattice * IntInf.int vector -&gt; elt
  val <a href="#val-latindex">latIndex</a> : t * lattice * lattice -&gt; Rational.t
  val <a href="#val-latsubset">latSubset</a> : t * lattice * lattice -&gt; IntInf.int option
  val <a href="#val-latlefttransporter">latLeftTransporter</a> : t * lattice * lattice -&gt; lattice
  val <a href="#val-latrighttransporter">latRightTransporter</a> : t * lattice * lattice -&gt; lattice
  val <a href="#val-relquathook">relQuatHook</a> : AssocAlg.rel_quat_hook
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Central simple / cyclic / quaternion algebra `A` over a center number field `K` with a maximal order `O_A`.

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element in algebraic (cyclic) or `Z`\-basis coordinates of `O_A`.

### <a name="type-lattice"></a>`lattice`

```sml
eqtype lattice
```

Full `Z`\-lattice (or fractional order/ideal) inside `A` stored in HNF.

### <a name="type-modpr"></a>`modpr`

```sml
type modpr
```

Residue algebra reduction `O_A / pr * O_A` (`algmodprinit`).

### <a name="type-place"></a>`place`

```sml
datatype place =
    FinitePlace of Nf.prime_ideal
  | RealPlace of int
```

Place of center field `K` (finite prime ideal or 0-based real embedding index).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finiteplace"></a>`FinitePlace` | `Nf.prime_ideal` | Finite prime ideal `pr` of `O_K`. |
| <a name="con-realplace"></a>`RealPlace` | `int` | 0-based real embedding index in `[0, r1)`. |

## Initialization (cyclic, quaternion, and Hasse-invariant)

### <a name="val-initcyclic"></a>`initCyclic`

```sml
val initCyclic : {center : Nf.t, relPoly : Nf.elt PolyCtx.poly, aut : Nf.elt PolyCtx.poly, b : Nf.elt, maxOrder : bool} -> t
```

`initCyclic {center, relPoly, aut, b, maxOrder}` constructs cyclic algebra `(L/K, aut, b)`.

**Equivalents** PARI/GP `alginit(nf, [P, aut, b])`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initcyclic.center"></a>`center` | `Nf.t` |  |
| <a name="fld-initcyclic.relpoly"></a>`relPoly` | `Nf.elt PolyCtx.poly` |  |
| <a name="fld-initcyclic.aut"></a>`aut` | `Nf.elt PolyCtx.poly` |  |
| <a name="fld-initcyclic.b"></a>`b` | `Nf.elt` |  |
| <a name="fld-initcyclic.maxorder"></a>`maxOrder` | `bool` |  |

### <a name="val-initquaternion"></a>`initQuaternion`

```sml
val initQuaternion : {center : Nf.t, a : Nf.elt, b : Nf.elt, maxOrder : bool} -> t
```

`initQuaternion {center, a, b, maxOrder}` constructs quaternion algebra `(a, b)_K`.

**Equivalents** PARI/GP `alginit(nf, [a, b])`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initquaternion.center"></a>`center` | `Nf.t` |  |
| <a name="fld-initquaternion.a"></a>`a` | `Nf.elt` |  |
| <a name="fld-initquaternion.b"></a>`b` | `Nf.elt` |  |
| <a name="fld-initquaternion.maxorder"></a>`maxOrder` | `bool` |  |

### <a name="val-initfromhasse"></a>`initFromHasse`

```sml
val initFromHasse : {center : Nf.t, degree : int, finiteHasse : (Nf.prime_ideal * int) list, realHasse : int vector, maxOrder : bool} -> t
```

`initFromHasse {center, degree, finiteHasse, realHasse, maxOrder}` constructs a CSA over `center` with prescribed local Hasse invariants.

**Equivalents** PARI/GP `alginit(nf, [d, hf, hi])`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-initfromhasse.center"></a>`center` | `Nf.t` |  |
| <a name="fld-initfromhasse.degree"></a>`degree` | `int` |  |
| <a name="fld-initfromhasse.finitehasse"></a>`finiteHasse` | `(Nf.prime_ideal * int) list` |  |
| <a name="fld-initfromhasse.realhasse"></a>`realHasse` | `int vector` |  |
| <a name="fld-initfromhasse.maxorder"></a>`maxOrder` | `bool` |  |

### <a name="val-newprec"></a>`newPrec`

```sml
val newPrec : t * int -> t
```

`newPrec (a, prec)` increases numerical precision of the underlying center/splitting fields of `a`.

**Equivalents** PARI/GP `algnewprec`.

## Structure invariants, bases, and conversions

### <a name="val-centernf"></a>`centerNf`

```sml
val centerNf : t -> Nf.t
```

`centerNf a` returns the center number field `K`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree a` returns the degree `d` (`dim_K A = d^2`).

**Equivalents** PARI/GP `algdegree`.

### <a name="val-disc"></a>`disc`

```sml
val disc : t -> IntInf.int
```

`disc a` returns the discriminant of the maximal order `O_A`.

**Equivalents** PARI/GP `algdisc`.

### <a name="val-aut"></a>`aut`

```sml
val aut : t -> Nf.elt PolyCtx.poly
```

`aut a` returns the cyclic Galois automorphism `sigma` of `L/K`.

**Equivalents** PARI/GP `algaut`.

### <a name="val-belem"></a>`bElem`

```sml
val bElem : t -> Nf.elt
```

`bElem a` returns the cyclic parameter `b in K^*`.

**Equivalents** PARI/GP `algb`.

### <a name="val-basis"></a>`basis`

```sml
val basis : t -> RatMat.t
```

`basis a` returns the `Z`\-basis matrix of the maximal order `O_A`.

**Equivalents** PARI/GP `algbasis`.

### <a name="val-invbasis"></a>`invBasis`

```sml
val invBasis : t -> RatMat.t
```

`invBasis a` returns the inverse of `basis a`.

**Equivalents** PARI/GP `alginvbasis`.

### <a name="val-relmultable"></a>`relMulTable`

```sml
val relMulTable : t -> Nf.elt vector vector vector
```

`relMulTable a` returns the relative multiplication table of `A` over its center `K`.

**Equivalents** PARI/GP `algrelmultable`.

### <a name="val-algtobasis"></a>`algToBasis`

```sml
val algToBasis : t * elt -> Rational.t vector
```

`algToBasis (a, x)` converts cyclic/algebraic element `x` into `O_A` basis coordinates.

**Equivalents** PARI/GP `algalgtobasis`.

### <a name="val-basistoalg"></a>`basisToAlg`

```sml
val basisToAlg : t * Rational.t vector -> elt
```

`basisToAlg (a, coords)` converts `O_A` basis coordinates back to algebraic form.

**Equivalents** PARI/GP `algbasistoalg`.

### <a name="val-eltfromnf"></a>`eltFromNf`

```sml
val eltFromNf : t * Nf.elt -> elt
```

`eltFromNf (a, x)` embeds a center-field element `x in K` into `A`.

**Equivalents** PARI/GP `algeltfromnf`.

### <a name="val-isquatalg"></a>`isQuatAlg`

```sml
val isQuatAlg : t -> (Nf.elt * Nf.elt) option
```

`isQuatAlg a` returns `SOME (x, y)` if `a` is isomorphic to quaternion algebra `(x, y)_K`, else `NONE`.

**Equivalents** PARI/GP `algisquatalg`.

### <a name="val-quattobasis"></a>`quatToBasis`

```sml
val quatToBasis : t * Nf.elt vector -> Rational.t vector
```

`quatToBasis (a, qCoords)` converts quaternion `(1, i, j, k)` coordinates to `O_A` basis.

**Equivalents** PARI/GP `algquattobasis`.

### <a name="val-basistoquat"></a>`basisToQuat`

```sml
val basisToQuat : t * Rational.t vector -> Nf.elt vector
```

`basisToQuat (a, coords)` converts `O_A` basis coordinates to quaternion `(1, i, j, k)` coordinates.

**Equivalents** PARI/GP `algbasistoquat`.

### <a name="val-makeintegral"></a>`makeIntegral`

```sml
val makeIntegral : RatMat.t vector * bool -> IntMat.t vector * IntInf.int
```

`makeIntegral (mulTables, maxOrder)` constructs an integral multiplication table representation.

**Equivalents** PARI/GP `algmakeintegral`.

## Element arithmetic, norms, traces, and characteristic polynomials

### <a name="val-zero"></a>`zero`

```sml
val zero : t -> elt
```

`zero a` returns the additive identity `0` of `a`.

### <a name="val-one"></a>`one`

```sml
val one : t -> elt
```

`one a` returns the multiplicative identity `1` of `a`.

### <a name="val-add"></a>`add`

```sml
val add : t * elt * elt -> elt
```

`add (a, x, y)` returns `x + y` in `a`.

**Equivalents** PARI/GP `algadd`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * elt * elt -> elt
```

`sub (a, x, y)` returns `x - y` in `a`.

**Equivalents** PARI/GP `algsub`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * elt -> elt
```

`neg (a, x)` returns `-x` in `a`.

**Equivalents** PARI/GP `algneg`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * elt * elt -> elt
```

`mul (a, x, y)` returns `x * y` in `a`.

**Equivalents** PARI/GP `algmul`.

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : t * elt -> elt
```

`sqr (a, x)` returns `x^2` in `a`.

**Equivalents** PARI/GP `algsqr`.

### <a name="val-pow"></a>`pow`

```sml
val pow : t * elt * IntInf.int -> elt
```

`pow (a, x, n)` returns `x^n` in `a` for signed integer `n`.

**Equivalents** PARI/GP `algpow`.

### <a name="val-invopt"></a>`invOpt`

```sml
val invOpt : t * elt -> elt option
```

`invOpt (a, x)` returns `SOME (x^-1)` if `x` is invertible in `a`, else `NONE`.

**Equivalents** PARI/GP `alginv`, `algisinv`.

### <a name="val-norm"></a>`norm`

```sml
val norm : t * elt -> Nf.elt
```

`norm (a, x)` returns the reduced norm `nrd_{A/K}(x) in K`.

**Equivalents** PARI/GP `algnorm`.

### <a name="val-trace"></a>`trace`

```sml
val trace : t * elt -> Nf.elt
```

`trace (a, x)` returns the reduced trace `trd_{A/K}(x) in K`.

**Equivalents** PARI/GP `algtrace`.

### <a name="val-charpoly"></a>`charPoly`

```sml
val charPoly : t * elt -> Nf.elt PolyCtx.poly
```

`charPoly (a, x)` returns the reduced characteristic polynomial of `x` over `K`.

**Equivalents** PARI/GP `algcharpoly`.

## Hasse invariants, splitting, Skolem-Noether, Eichler orders, and \`modpr\`

### <a name="val-hasse"></a>`hasse`

```sml
val hasse : t * place -> Rational.t
```

`hasse (a, pl)` computes the local Hasse invariant `inv_pl(A) in Q/Z` at place `pl`.

**Equivalents** PARI/GP `alghasse`.

### <a name="val-hassefinite"></a>`hasseFinite`

```sml
val hasseFinite : t -> (Nf.prime_ideal * Rational.t) list
```

`hasseFinite a` returns all non-trivial finite-place Hasse invariants `[(pr, h_pr)]`.

**Equivalents** PARI/GP `alghassef`.

### <a name="val-hasseinf"></a>`hasseInf`

```sml
val hasseInf : t -> Rational.t vector
```

`hasseInf a` returns the Hasse invariants at all real embeddings of `K`.

**Equivalents** PARI/GP `alghassei`.

### <a name="val-index"></a>`index`

```sml
val index : t * place option -> int
```

`index (a, plOpt)` returns the global Schur index (when `NONE`) or local index at `pl` (when `SOME pl`).

**Equivalents** PARI/GP `algindex`.

### <a name="val-isramified"></a>`isRamified`

```sml
val isRamified : t * place -> bool
```

`isRamified (a, pl)` returns `true` iff `A` is ramified at `pl`.

**Equivalents** PARI/GP `algisramified`.

### <a name="val-ramifiedplaces"></a>`ramifiedPlaces`

```sml
val ramifiedPlaces : t -> place list
```

`ramifiedPlaces a` lists all finite and infinite places where `A` ramifies.

**Equivalents** PARI/GP `algramifiedplaces`.

### <a name="val-issplit"></a>`isSplit`

```sml
val isSplit : t -> bool
```

`isSplit a` returns `true` iff `A ~= M_d(K)` is globally split.

**Equivalents** PARI/GP `algissplit`.

### <a name="val-split"></a>`split`

```sml
val split : t -> (elt -> Nf.elt vector vector) option
```

`split a` computes an explicit isomorphism `A -> M_d(K)` when `A` is split, or `NONE`.

**Equivalents** PARI/GP `algsplit`.

### <a name="val-splittingdata"></a>`splittingData`

```sml
val splittingData : t -> Rnf.t * Nf.elt PolyCtx.poly * Nf.elt
```

`splittingData a` returns the cyclic splitting extension data `(L, sigma, b)`.

**Equivalents** PARI/GP `algsplittingdata`.

### <a name="val-splittingfield"></a>`splittingField`

```sml
val splittingField : t -> Rnf.t
```

`splittingField a` returns the cyclic splitting field `L` of `A`.

**Equivalents** PARI/GP `algsplittingfield`.

### <a name="val-skolemnoether"></a>`skolemNoether`

```sml
val skolemNoether : t * (elt -> elt) -> elt
```

`skolemNoether (a, subAlgEmbed)` finds an invertible `u in A^*` realizing an automorphism/embedding by conjugation `x |-> u*x*u^-1`.

**Equivalents** PARI/GP `algskolemnoether`.

### <a name="val-eichlerbasis"></a>`eichlerBasis`

```sml
val eichlerBasis : t * Ideal.t -> lattice
```

`eichlerBasis (a, levelIdeal)` computes a basis of an Eichler order of level `levelIdeal` inside `O_A`.

**Equivalents** PARI/GP `algeichlerbasis`.

### <a name="val-modprinit"></a>`modPrInit`

```sml
val modPrInit : t * Nf.prime_ideal -> modpr
```

`modPrInit (a, pr)` initializes the residue matrix algebra `O_A / pr * O_A ~= M_d(F_q)` at unramified `pr`.

**Equivalents** PARI/GP `algmodprinit`.

### <a name="val-modpr"></a>`modPr`

```sml
val modPr : t * elt * modpr -> FiniteField.elt vector vector
```

`modPr (a, x, mp)` reduces an integral element `x in O_A` into `M_d(F_q)`.

**Equivalents** PARI/GP `algmodpr`.

### <a name="val-modprlift"></a>`modPrLift`

```sml
val modPrLift : t * FiniteField.elt vector vector * modpr -> elt
```

`modPrLift (a, m, mp)` lifts a matrix in `M_d(F_q)` back to `O_A`.

**Equivalents** PARI/GP `algmodprlift`.

## Lattice and order arithmetic (\`alglat\*\`)

### <a name="val-lathnf"></a>`latHnf`

```sml
val latHnf : t * RatMat.t -> lattice
```

`latHnf (a, mat)` constructs a canonical HNF `Z`\-lattice in `A` from column generators.

**Equivalents** PARI/GP `alglathnf`.

### <a name="val-latadd"></a>`latAdd`

```sml
val latAdd : t * lattice * lattice -> lattice
```

`latAdd (a, l1, l2)` returns the sum lattice `l1 + l2`.

**Equivalents** PARI/GP `alglatadd`.

### <a name="val-latinter"></a>`latInter`

```sml
val latInter : t * lattice * lattice -> lattice
```

`latInter (a, l1, l2)` returns the intersection lattice `l1 cap l2`.

**Equivalents** PARI/GP `alglatinter`.

### <a name="val-latmul"></a>`latMul`

```sml
val latMul : t * lattice * lattice -> lattice
```

`latMul (a, l1, l2)` returns the product lattice `l1 * l2`.

**Equivalents** PARI/GP `alglatmul`.

### <a name="val-latcontains"></a>`latContains`

```sml
val latContains : t * lattice * elt -> IntInf.int vector option
```

`latContains (a, l, x)` tests membership `x in l`, returning `SOME coords` if so.

**Equivalents** PARI/GP `alglatcontains`.

### <a name="val-latelement"></a>`latElement`

```sml
val latElement : t * lattice * IntInf.int vector -> elt
```

`latElement (a, l, coords)` reconstructs the element of `l` from integer lattice coordinates.

**Equivalents** PARI/GP `alglatelement`.

### <a name="val-latindex"></a>`latIndex`

```sml
val latIndex : t * lattice * lattice -> Rational.t
```

`latIndex (a, l1, l2)` computes the generalized index `[l2 : l1] = det(l1) / det(l2) in Q_{>0}`.

**Equivalents** PARI/GP `alglatindex`.

### <a name="val-latsubset"></a>`latSubset`

```sml
val latSubset : t * lattice * lattice -> IntInf.int option
```

`latSubset (a, l1, l2)` returns `SOME index` if `l1 <= l2`, else `NONE`.

**Equivalents** PARI/GP `alglatsubset`.

### <a name="val-latlefttransporter"></a>`latLeftTransporter`

```sml
val latLeftTransporter : t * lattice * lattice -> lattice
```

`latLeftTransporter (a, l1, l2)` computes `{x in A : x * l2 <= l1}` (left order when `l1 = l2`).

**Equivalents** PARI/GP `alglatlefttransporter`.

### <a name="val-latrighttransporter"></a>`latRightTransporter`

```sml
val latRightTransporter : t * lattice * lattice -> lattice
```

`latRightTransporter (a, l1, l2)` computes `{x in A : l2 * x <= l1}` (right order when `l1 = l2`).

**Equivalents** PARI/GP `alglatrighttransporter`.

## Relative quaternion hook for \`AssocAlg\`

### <a name="val-relquathook"></a>`relQuatHook`

```sml
val relQuatHook : AssocAlg.rel_quat_hook
```

Pure number-field hook for [`AssocAlg.isDivisionWithHook`](../../ncalg/sig/ASSOC_ALG.md#val-isdivisionwithhook) and [`AssocAlg.isIsomWithHook`](../../ncalg/sig/ASSOC_ALG.md#val-isisomwithhook) on relative quaternion algebras.

Handles algebras with number-field center (`dim Z > 1`, `d = 4 * dim Z`).

---

<sub>Generated by runedoc from lib/math/csa/cs\_alg\_sig.sml; do not edit.</sub>
