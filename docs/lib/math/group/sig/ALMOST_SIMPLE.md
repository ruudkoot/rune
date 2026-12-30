# signature ALMOST_SIMPLE

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **ALMOST_SIMPLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/group/almost\_simple\_sig.sml](../../../../../lib/math/group/almost_simple_sig.sml) |

## Synopsis

```sml
signature ALMOST_SIMPLE
structure AlmostSimple :> ALMOST_SIMPLE where type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlmostSimple`](../str/AlmostSimple.md) | Almost simple groups (`H72`): simple group naming, exact orders, outer automorphism and Schur multiplier invariants, Atlas standard generators, and low-dimension classical maximal subgroup constructors. | [lib/math/group/almost\_simple.sml](../../../../../lib/math/group/almost_simple.sml) |

Almost simple groups (`H72`): simple group naming, standard generators, and
classical maximal subgroup constructors.

Identifies finite simple groups by order, element orders, and composition
factors, provides outer automorphism and Schur multiplier invariants, and
constructs low-dimension classical maximal subgroups.

**Equivalents** Magma V2.30 `H72` (`Almost Simple Groups`),
`SimpleGroupName`, `NameSimple`, `ClassicalMaximals`, `StandardGenerators`,
`IsAlmostSimple`, `Socle`; GAP 4.12.1 `IsomorphismTypeInfoFiniteSimpleGroup`.

## Contents

[Types](#types) &middot;
[Naming, orders, and identification](#naming-orders-and-identification) &middot;
[Standard generators, invariants, and classical maximals](#standard-generators-invariants-and-classical-maximals)

## Interface

<pre>
signature ALMOST_SIMPLE =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-perm_group">perm_group</a>
  datatype <a href="#type-lie_family">lie_family</a> =
      <a href="#con-fama">FamA</a>
    | <a href="#con-famb">FamB</a>
    | <a href="#con-famc">FamC</a>
    | <a href="#con-famd">FamD</a>
    | <a href="#con-fam2a">Fam2A</a>
    | <a href="#con-fam2b">Fam2B</a>
    | <a href="#con-fam2d">Fam2D</a>
    | <a href="#con-fam2e6">Fam2E6</a>
    | <a href="#con-fam2f4">Fam2F4</a>
    | <a href="#con-fam2g2">Fam2G2</a>
    | <a href="#con-fam3d4">Fam3D4</a>
    | <a href="#con-fame6">FamE6</a>
    | <a href="#con-fame7">FamE7</a>
    | <a href="#con-fame8">FamE8</a>
    | <a href="#con-famf4">FamF4</a>
    | <a href="#con-famg2">FamG2</a>
  datatype <a href="#type-simple_name">simple_name</a> =
      <a href="#con-cyclicprime">CyclicPrime</a> of IntInf.int
    | <a href="#con-alternating">Alternating</a> of int
    | <a href="#con-liesimple">LieSimple</a> of {<a href="#fld-liesimple.family">family</a> : lie_family, <a href="#fld-liesimple.rank">rank</a> : int, <a href="#fld-liesimple.fieldorder">fieldOrder</a> : IntInf.int}
    | <a href="#con-sporadic">Sporadic</a> of string
    | <a href="#con-unknownsimple">UnknownSimple</a> of IntInf.int
  val <a href="#val-formatname">formatName</a> : simple_name -&gt; string
  val <a href="#val-simplegrouporder">simpleGroupOrder</a> : simple_name -&gt; IntInf.int
  val <a href="#val-identifysimplebyorder">identifySimpleByOrder</a> : IntInf.int -&gt; simple_name list
  val <a href="#val-identifysimpleperm">identifySimplePerm</a> : budget -&gt; perm_group -&gt; simple_name
  val <a href="#val-isalmostsimple">isAlmostSimple</a> : budget -&gt; perm_group -&gt; bool
  val <a href="#val-soclesimplename">socleSimpleName</a> : budget -&gt; perm_group -&gt; simple_name option
  val <a href="#val-standardgenerators">standardGenerators</a> : budget -&gt; simple_name -&gt; {<a href="#fld-standardgenerators.permgroup">permGroup</a> : perm_group, <a href="#fld-standardgenerators.stdgens">stdGens</a> : Perm.t list} option
  val <a href="#val-outerautorder">outerAutOrder</a> : simple_name -&gt; IntInf.int
  val <a href="#val-schurmultiplierinvariants">schurMultiplierInvariants</a> : simple_name -&gt; IntInf.int list
  val <a href="#val-classicalmaximals">classicalMaximals</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; {<a href="#fld-classicalmaximals.family">family</a> : string, <a href="#fld-classicalmaximals.degree">degree</a> : int}
      -&gt; 'a MatCtx.mat list list
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-lie_family"></a>`lie_family`

```sml
datatype lie_family =
    FamA
  | FamB
  | FamC
  | FamD
  | Fam2A
  | Fam2B
  | Fam2D
  | Fam2E6
  | Fam2F4
  | Fam2G2
  | Fam3D4
  | FamE6
  | FamE7
  | FamE8
  | FamF4
  | FamG2
```

Finite simple group of Lie type family tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fama"></a>`FamA` |  | `A_n(q) = PSL(n+1, q)` |
| <a name="con-famb"></a>`FamB` |  | `B_n(q) = Omega(2n+1, q)` |
| <a name="con-famc"></a>`FamC` |  | `C_n(q) = PSp(2n, q)` |
| <a name="con-famd"></a>`FamD` |  | `D_n(q) = POmega^+(2n, q)` |
| <a name="con-fam2a"></a>`Fam2A` |  | `2A_n(q) = PSU(n+1, q)` |
| <a name="con-fam2b"></a>`Fam2B` |  | Suzuki `2B_2(2^(2k+1))` |
| <a name="con-fam2d"></a>`Fam2D` |  | `2D_n(q) = POmega^-(2n, q)` |
| <a name="con-fam2e6"></a>`Fam2E6` |  | Twisted `2E_6(q)` |
| <a name="con-fam2f4"></a>`Fam2F4` |  | Ree `2F_4(2^(2k+1))` and Tits group |
| <a name="con-fam2g2"></a>`Fam2G2` |  | Ree `2G_2(3^(2k+1))` |
| <a name="con-fam3d4"></a>`Fam3D4` |  | Triality `3D_4(q)` |
| <a name="con-fame6"></a>`FamE6` |  | Exceptional `E_6(q)` |
| <a name="con-fame7"></a>`FamE7` |  | Exceptional `E_7(q)` |
| <a name="con-fame8"></a>`FamE8` |  | Exceptional `E_8(q)` |
| <a name="con-famf4"></a>`FamF4` |  | Exceptional `F_4(q)` |
| <a name="con-famg2"></a>`FamG2` |  | Exceptional `G_2(q)` |

### <a name="type-simple_name"></a>`simple_name`

```sml
datatype simple_name =
    CyclicPrime of IntInf.int
  | Alternating of int
  | LieSimple of {family : lie_family, rank : int, fieldOrder : IntInf.int}
  | Sporadic of string
  | UnknownSimple of IntInf.int
```

Classification tag of a finite simple group.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cyclicprime"></a>`CyclicPrime` | `IntInf.int` | Cyclic group `C_p` of prime order `p`. |
| <a name="con-alternating"></a>`Alternating` | `int` | Alternating group `A_n` (`n >= 5`). |
| <a name="con-liesimple"></a>`LieSimple` | `{family : lie_family, rank : int, fieldOrder : IntInf.int}` | Simple group of Lie type. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-liesimple.family"></a>`family` | `lie_family` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-liesimple.rank"></a>`rank` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-liesimple.fieldorder"></a>`fieldOrder` | `IntInf.int` |  |
| <a name="con-sporadic"></a>`Sporadic` | `string` | One of the 26 sporadic simple groups or Tits `2F_4(2)'`. |
| <a name="con-unknownsimple"></a>`UnknownSimple` | `IntInf.int` | Unclassified simple group of given exact order. |

## Naming, orders, and identification

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : simple_name -> string
```

`formatName s` formats `s` in canonical Atlas/Magma notation (e.g. `"A5"`, `"PSL(2, 7)"`, `"M11"`).

### <a name="val-simplegrouporder"></a>`simpleGroupOrder`

```sml
val simpleGroupOrder : simple_name -> IntInf.int
```

`simpleGroupOrder s` returns the exact order of finite simple group `s`.

### <a name="val-identifysimplebyorder"></a>`identifySimpleByOrder`

```sml
val identifySimpleByOrder : IntInf.int -> simple_name list
```

`identifySimpleByOrder n` returns all known finite simple groups of exact order `n`.

**Equivalents** Magma V2.30 `SimpleGroupName` (order lookup).

### <a name="val-identifysimpleperm"></a>`identifySimplePerm`

```sml
val identifySimplePerm : budget -> perm_group -> simple_name
```

`identifySimplePerm bdg g` identifies the exact simple group isomorphism type of simple `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not simple.

**Equivalents** Magma V2.30 `NameSimple`, `SimpleGroupName`.

### <a name="val-isalmostsimple"></a>`isAlmostSimple`

```sml
val isAlmostSimple : budget -> perm_group -> bool
```

`isAlmostSimple bdg g` returns `true` iff `g` is almost simple (`S <= g <= Aut(S)` for non-abelian simple `S`).

**Equivalents** Magma V2.30 `IsAlmostSimple`.

### <a name="val-soclesimplename"></a>`socleSimpleName`

```sml
val socleSimpleName : budget -> perm_group -> simple_name option
```

`socleSimpleName bdg g` identifies the non-abelian simple socle of almost-simple `g`, or returns `NONE`.

## Standard generators, invariants, and classical maximals

### <a name="val-standardgenerators"></a>`standardGenerators`

```sml
val standardGenerators : budget -> simple_name -> {permGroup : perm_group, stdGens : Perm.t list} option
```

`standardGenerators bdg s` constructs a permutation rep with Atlas standard generators for small simple `s`, or `NONE`.

**Equivalents** Magma V2.30 `StandardGenerators`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-standardgenerators.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-standardgenerators.stdgens"></a>`stdGens` | `Perm.t list` |  |

### <a name="val-outerautorder"></a>`outerAutOrder`

```sml
val outerAutOrder : simple_name -> IntInf.int
```

`outerAutOrder s` returns `|Out(s)|` for finite simple group `s`.

### <a name="val-schurmultiplierinvariants"></a>`schurMultiplierInvariants`

```sml
val schurMultiplierInvariants : simple_name -> IntInf.int list
```

`schurMultiplierInvariants s` returns the ascending abelian invariants of the Schur multiplier `M(s)`.

### <a name="val-classicalmaximals"></a>`classicalMaximals`

```sml
val classicalMaximals :
    budget -> 'a RingCtx.finite_field_ctx -> {family : string, degree : int}
    -> 'a MatCtx.mat list list
```

`classicalMaximals bdg ctx spec` returns generator lists for conjugacy class reps of maximal subgroups of classical groups.

Supports low-dimension families `"L"` (`SL`), `"S"` (`Sp`), `"U"` (`SU`), `"O+"`, `"O-"`, `"O"`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) for unsupported dimensions or invalid families.

**Equivalents** Magma V2.30 `ClassicalMaximals`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classicalmaximals.family"></a>`family` | `string` |  |
| <a name="fld-classicalmaximals.degree"></a>`degree` | `int` |  |

---

<sub>Generated by runedoc from lib/math/group/almost\_simple\_sig.sml; do not edit.</sub>
