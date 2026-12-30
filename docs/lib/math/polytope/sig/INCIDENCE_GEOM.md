# signature INCIDENCE_GEOM

[Convex Polytopes, Cones, Polyhedra, and Linear Programming](../README.md) &rsaquo; Mathematics &rsaquo; **INCIDENCE_GEOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/polytope/incidence\_geom\_sig.sml](../../../../../lib/math/polytope/incidence_geom_sig.sml) |

## Synopsis

```sml
signature INCIDENCE_GEOM
structure IncidenceGeom :> INCIDENCE_GEOM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IncidenceGeom`](../str/IncidenceGeom.md) | IncidenceGeom: Buekenhout-Tits incidence and coset geometries (Magma V2.30 H155). | [lib/math/polytope/incidence\_geom.sml](../../../../../lib/math/polytope/incidence_geom.sml) |

Buekenhout-Tits incidence geometries, coset geometries, residues,
truncations, Buekenhout diagrams, connectivity, and automorphism groups.

**Equivalents** Magma V2.30 H155 `IncidenceGeometry`, `CosetGeometry`,
[`Rank`](../../../collections/str/Rank.md), `Types`, `Residue`, `Truncation`, `Diagram`, `IsConnected`,
`IsResiduallyConnected`, `IsThin`, `IsFirm`, `IsThick`,
`IsFlagTransitive`, `AutomorphismGroup`, `CorrelationGroup`.

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection and flags](#inspection-and-flags) &middot;
[Buekenhout-Tits properties, diagrams, and automorphisms](#buekenhout-tits-properties-diagrams-and-automorphisms)

## Interface

<pre>
signature INCIDENCE_GEOM =
sig
  eqtype <a href="#type-t">t</a>
  type <a href="#type-element">element</a> = int
  type <a href="#type-elem_type">elem_type</a> = int
  type <a href="#type-flag">flag</a> = element list
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  type <a href="#type-gonality_entry">gonality_entry</a> = {
    <a href="#fld-gonality_entry.type1">type1</a> : elem_type,
    <a href="#fld-gonality_entry.type2">type2</a> : elem_type,
    <a href="#fld-gonality_entry.gonality">gonality</a> : int option,
    <a href="#fld-gonality_entry.diameter1">diameter1</a> : int option,
    <a href="#fld-gonality_entry.diameter2">diameter2</a> : int option
  }
  type <a href="#type-diagram">diagram</a> = {
    <a href="#fld-diagram.rank">rank</a> : int,
    <a href="#fld-diagram.orders">orders</a> : int option vector,
    <a href="#fld-diagram.edges">edges</a> : gonality_entry list
  }
  val <a href="#val-fromincidence">fromIncidence</a> : {<a href="#fld-fromincidence.numtypes">numTypes</a> : int, <a href="#fld-fromincidence.typeof">typeOf</a> : elem_type vector, <a href="#fld-fromincidence.incidences">incidences</a> : (element * element) list} -&gt; t
  val <a href="#val-fromcosets">fromCosets</a> : {<a href="#fld-fromcosets.groupgens">groupGens</a> : Perm.t list, <a href="#fld-fromcosets.parabolicgens">parabolicGens</a> : Perm.t list list} -&gt; t
  val <a href="#val-frompointlineblocks">fromPointLineBlocks</a> : int * int list list -&gt; t
  val <a href="#val-residue">residue</a> : t * flag -&gt; t
  val <a href="#val-truncation">truncation</a> : t * elem_type list -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-numelements">numElements</a> : t -&gt; int
  val <a href="#val-typeof">typeOf</a> : t * element -&gt; elem_type
  val <a href="#val-elementsoftype">elementsOfType</a> : t * elem_type -&gt; element list
  val <a href="#val-isincident">isIncident</a> : t * element * element -&gt; bool
  val <a href="#val-incidencematrix">incidenceMatrix</a> : t * elem_type * elem_type -&gt; IntMat.t
  val <a href="#val-isflag">isFlag</a> : t * element list -&gt; bool
  val <a href="#val-ischamber">isChamber</a> : t * element list -&gt; bool
  val <a href="#val-chambers">chambers</a> : t -&gt; flag list
  val <a href="#val-cotype">cotype</a> : t * flag -&gt; elem_type list
  val <a href="#val-isthin">isThin</a> : t -&gt; bool
  val <a href="#val-isfirm">isFirm</a> : t -&gt; bool
  val <a href="#val-isthick">isThick</a> : t -&gt; bool
  val <a href="#val-isconnected">isConnected</a> : t -&gt; bool
  val <a href="#val-isresiduallyconnected">isResiduallyConnected</a> : t -&gt; bool
  val <a href="#val-isflagtransitive">isFlagTransitive</a> : t -&gt; bool
  val <a href="#val-diagram">diagram</a> : t -&gt; diagram
  val <a href="#val-automorphismgroup">automorphismGroup</a> : t -&gt; aut_group
  val <a href="#val-correlationgroup">correlationGroup</a> : t -&gt; aut_group
  val <a href="#val-isisomorphic">isIsomorphic</a> : t * t -&gt; Perm.t option
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Immutable finite Buekenhout-Tits incidence geometry on 1-based elements and types.

### <a name="type-element"></a>`element`

```sml
type element = int
```

1-based element identifier in `1..numElements`.

### <a name="type-elem_type"></a>`elem_type`

```sml
type elem_type = int
```

1-based type identifier in `1..rank`.

### <a name="type-flag"></a>`flag`

```sml
type flag = element list
```

A flag: sorted list of pairwise incident elements of distinct types.

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Automorphism or correlation group summary with right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators on elements `1..n`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Generating set acting on elements `1..n`. |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact group order. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Disjoint element orbits. |

### <a name="type-gonality_entry"></a>`gonality_entry`

```sml
type gonality_entry = {
  type1 : elem_type,
  type2 : elem_type,
  gonality : int option,
  diameter1 : int option,
  diameter2 : int option
}
```

Rank-2 residue invariants `(g_{ij}, d_{ij}, d_{ji})` between two types `type1` and `type2`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gonality_entry.type1"></a>`type1` | `elem_type` | First type `i`. |
| <a name="fld-gonality_entry.type2"></a>`type2` | `elem_type` | Second type `j`. |
| <a name="fld-gonality_entry.gonality"></a>`gonality` | `int option` | Half the shortest cycle length in the rank-2 incidence graph (`NONE` if acyclic). |
| <a name="fld-gonality_entry.diameter1"></a>`diameter1` | `int option` | Point diameter `d_{ij}` from `type1` (`NONE` if disconnected). |
| <a name="fld-gonality_entry.diameter2"></a>`diameter2` | `int option` | Line diameter `d_{ji}` from `type2` (`NONE` if disconnected). |

### <a name="type-diagram"></a>`diagram`

```sml
type diagram = {
  rank : int,
  orders : int option vector,
  edges : gonality_entry list
}
```

Buekenhout diagram summarizing type orders and pairwise rank-2 residue gonalities and diameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagram.rank"></a>`rank` | `int` | Geometry rank `\|I\|`. |
| <a name="fld-diagram.orders"></a>`orders` | `int option vector` | Uniform order `s_i` at each type `i` (`NONE` if non-uniform). |
| <a name="fld-diagram.edges"></a>`edges` | `gonality_entry list` | Pairwise rank-2 residue parameters for all `1 <= i < j <= rank`. |

## Construction

### <a name="val-fromincidence"></a>`fromIncidence`

```sml
val fromIncidence : {numTypes : int, typeOf : elem_type vector, incidences : (element * element) list} -> t
```

`fromIncidence {numTypes, typeOf, incidences}` builds an incidence geometry from element types and symmetric incidence pairs.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numTypes < 0`, any type is outside `1..numTypes`, or any element is out of range.

**Equivalents** Magma V2.30 H155 `IncidenceGeometry`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromincidence.numtypes"></a>`numTypes` | `int` |  |
| <a name="fld-fromincidence.typeof"></a>`typeOf` | `elem_type vector` |  |
| <a name="fld-fromincidence.incidences"></a>`incidences` | `(element * element) list` |  |

### <a name="val-fromcosets"></a>`fromCosets`

```sml
val fromCosets : {groupGens : Perm.t list, parabolicGens : Perm.t list list} -> t
```

`fromCosets {groupGens, parabolicGens}` builds the Tits coset geometry `Gamma(G; (G_i))` from permutation generators.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on mismatched permutation degrees, or `Budget` if group order exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H155 `CosetGeometry`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcosets.groupgens"></a>`groupGens` | `Perm.t list` |  |
| <a name="fld-fromcosets.parabolicgens"></a>`parabolicGens` | `Perm.t list list` |  |

### <a name="val-frompointlineblocks"></a>`fromPointLineBlocks`

```sml
val fromPointLineBlocks : int * int list list -> t
```

`fromPointLineBlocks (numPts, blocks)` constructs a rank-2 point-line incidence geometry from 1-based point blocks.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numPts < 0` or any block point lies outside `1..numPts`.

**Equivalents** Magma V2.30 H155 `IncidenceGeometry`.

### <a name="val-residue"></a>`residue`

```sml
val residue : t * flag -> t
```

`residue (g, fl)` constructs the residue geometry `Gamma_fl` of all elements of cotype disjoint from `fl` incident with every element of `fl`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `fl` is not a valid flag of `g`.

**Equivalents** Magma V2.30 H155 `Residue`.

### <a name="val-truncation"></a>`truncation`

```sml
val truncation : t * elem_type list -> t
```

`truncation (g, keepTypes)` restricts `g` to elements whose type belongs to `keepTypes`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any type in `keepTypes` is outside `1..rank g`.

**Equivalents** Magma V2.30 H155 `Truncation`.

## Inspection and flags

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank g` returns the number of types `|I|` of `g`.

**Equivalents** Magma V2.30 H155 [`Rank`](../../../collections/str/Rank.md).

### <a name="val-numelements"></a>`numElements`

```sml
val numElements : t -> int
```

`numElements g` returns the total number of elements of `g`.

**Equivalents** Magma V2.30 H155 `NumberOfElements`.

### <a name="val-typeof"></a>`typeOf`

```sml
val typeOf : t * element -> elem_type
```

`typeOf (g, e)` returns the 1-based type of element `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e` is outside `1..numElements g`.

**Equivalents** Magma V2.30 H155 `Type`.

### <a name="val-elementsoftype"></a>`elementsOfType`

```sml
val elementsOfType : t * elem_type -> element list
```

`elementsOfType (g, ty)` returns the sorted list of all elements of type `ty`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ty` is outside `1..rank g`.

**Equivalents** Magma V2.30 H155 `Elements`.

### <a name="val-isincident"></a>`isIncident`

```sml
val isIncident : t * element * element -> bool
```

`isIncident (g, e1, e2)` tests whether elements `e1` and `e2` are incident in `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e1` or `e2` is out of range.

**Equivalents** Magma V2.30 H155 `IsIncident`.

### <a name="val-incidencematrix"></a>`incidenceMatrix`

```sml
val incidenceMatrix : t * elem_type * elem_type -> IntMat.t
```

`incidenceMatrix (g, ty1, ty2)` returns the 0-1 incidence matrix between elements of `ty1` and elements of `ty2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ty1` or `ty2` is out of range.

**Equivalents** Magma V2.30 H155 `IncidenceMatrix`.

### <a name="val-isflag"></a>`isFlag`

```sml
val isFlag : t * element list -> bool
```

`isFlag (g, elems)` tests whether `elems` consists of pairwise incident elements of distinct types.

**Equivalents** Magma V2.30 H155 `IsFlag`.

### <a name="val-ischamber"></a>`isChamber`

```sml
val isChamber : t * element list -> bool
```

`isChamber (g, elems)` tests whether `elems` is a maximal flag of cardinality `rank g`.

**Equivalents** Magma V2.30 H155 `IsChamber`.

### <a name="val-chambers"></a>`chambers`

```sml
val chambers : t -> flag list
```

`chambers g` enumerates all chambers (flags of cardinality `rank g`) under [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if the chamber count exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 H155 `Chambers`.

### <a name="val-cotype"></a>`cotype`

```sml
val cotype : t * flag -> elem_type list
```

`cotype (g, fl)` returns the sorted list of types in `1..rank g` not occurring in flag `fl`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `fl` is not a valid flag of `g`.

**Equivalents** Magma V2.30 H155 `Cotype`.

## Buekenhout-Tits properties, diagrams, and automorphisms

### <a name="val-isthin"></a>`isThin`

```sml
val isThin : t -> bool
```

`isThin g` tests whether every corank-1 flag of `g` lies in exactly two chambers.

**Equivalents** Magma V2.30 H155 `IsThin`.

### <a name="val-isfirm"></a>`isFirm`

```sml
val isFirm : t -> bool
```

`isFirm g` tests whether every corank-1 flag of `g` lies in at least two chambers.

**Equivalents** Magma V2.30 H155 `IsFirm`.

### <a name="val-isthick"></a>`isThick`

```sml
val isThick : t -> bool
```

`isThick g` tests whether every corank-1 flag of `g` lies in at least three chambers.

**Equivalents** Magma V2.30 H155 `IsThick`.

### <a name="val-isconnected"></a>`isConnected`

```sml
val isConnected : t -> bool
```

`isConnected g` tests whether the incidence graph of `g` is connected.

**Equivalents** Magma V2.30 H155 `IsConnected`.

### <a name="val-isresiduallyconnected"></a>`isResiduallyConnected`

```sml
val isResiduallyConnected : t -> bool
```

`isResiduallyConnected g` tests whether `g` and every residue of rank `>= 2` are connected and nonempty.

**Equivalents** Magma V2.30 H155 `IsResiduallyConnected`.

### <a name="val-isflagtransitive"></a>`isFlagTransitive`

```sml
val isFlagTransitive : t -> bool
```

`isFlagTransitive g` tests whether the type-preserving automorphism group acts transitively on chambers of `g`.

**Equivalents** Magma V2.30 H155 `IsFlagTransitive`.

### <a name="val-diagram"></a>`diagram`

```sml
val diagram : t -> diagram
```

`diagram g` computes the Buekenhout diagram of orders, gonalities, and diameters of `g`.

**Equivalents** Magma V2.30 H155 `Diagram`.

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : t -> aut_group
```

`automorphismGroup g` computes the type-preserving automorphism group `Aut_I(g)`.

**Equivalents** Magma V2.30 H155 `AutomorphismGroup`.

### <a name="val-correlationgroup"></a>`correlationGroup`

```sml
val correlationGroup : t -> aut_group
```

`correlationGroup g` computes the full correlation group (allowing type permutations) of `g`.

**Equivalents** Magma V2.30 H155 `CorrelationGroup`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : t * t -> Perm.t option
```

`isIsomorphic (g1, g2)` returns `SOME perm` giving a type-preserving element isomorphism from `g1` to `g2`, or `NONE`.

**Equivalents** Magma V2.30 H155 `IsIsomorphic`.

---

<sub>Generated by runedoc from lib/math/polytope/incidence\_geom\_sig.sml; do not edit.</sub>
