# signature MAGMA_INC_GEOM

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_INC_GEOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_inc\_geom\_sig.sml](../../../../../lib/compat/magma/geom/magma_inc_geom_sig.sml) |

## Synopsis

```sml
signature MAGMA_INC_GEOM
structure MagmaIncGeom :> MAGMA_INC_GEOM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaIncGeom`](../str/MagmaIncGeom.md) | Typed Magma V2.30 Buekenhout-Tits incidence and coset geometry facade (`H155`: `IncGeom`, `CosetGeom`), dispatching directly to `IncidenceGeom`. | [lib/compat/magma/geom/magma\_inc\_geom.sml](../../../../../lib/compat/magma/geom/magma_inc_geom.sml) |

Typed Magma V2.30 Buekenhout-Tits incidence and coset geometry facade
(`H155`: `IncGeom`, `CosetGeom`), wrapping [`IncidenceGeom`](../../../math/polytope/str/IncidenceGeom.md).

**Equivalents** Magma V2.30 Handbook Chapter H155 (`Incidence Geometry`).

## Contents

[Construction](#construction) &middot;
[Inspection, flags, diagrams, and automorphisms](#inspection-flags-diagrams-and-automorphisms)

## Interface

<pre>
signature MAGMA_INC_GEOM =
sig
  val <a href="#val-incidencegeometry">IncidenceGeometry</a> :
      {<a href="#fld-incidencegeometry.numtypes">numTypes</a> : int, <a href="#fld-incidencegeometry.typeof">typeOf</a> : IncidenceGeom.elem_type vector,
       <a href="#fld-incidencegeometry.incidences">incidences</a> : (IncidenceGeom.element * IncidenceGeom.element) list}
      -&gt; IncidenceGeom.t
  val <a href="#val-cosetgeometry">CosetGeometry</a> : {<a href="#fld-cosetgeometry.groupgens">groupGens</a> : Perm.t list, <a href="#fld-cosetgeometry.parabolicgens">parabolicGens</a> : Perm.t list list} -&gt; IncidenceGeom.t
  val <a href="#val-pointlinegeometry">PointLineGeometry</a> : int * int list list -&gt; IncidenceGeom.t
  val <a href="#val-residue">Residue</a> : IncidenceGeom.t * IncidenceGeom.flag -&gt; IncidenceGeom.t
  val <a href="#val-truncation">Truncation</a> : IncidenceGeom.t * IncidenceGeom.elem_type list -&gt; IncidenceGeom.t
  val <a href="#val-rank">Rank</a> : IncidenceGeom.t -&gt; int
  val <a href="#val-numberofelements">NumberOfElements</a> : IncidenceGeom.t -&gt; int
  val <a href="#val-type">Type</a> : IncidenceGeom.t * IncidenceGeom.element -&gt; IncidenceGeom.elem_type
  val <a href="#val-elements">Elements</a> : IncidenceGeom.t * IncidenceGeom.elem_type -&gt; IncidenceGeom.element list
  val <a href="#val-isincident">IsIncident</a> : IncidenceGeom.t * IncidenceGeom.element * IncidenceGeom.element -&gt; bool
  val <a href="#val-incidencematrix">IncidenceMatrix</a> :
      IncidenceGeom.t * IncidenceGeom.elem_type * IncidenceGeom.elem_type -&gt; IntMat.t
  val <a href="#val-isflag">IsFlag</a> : IncidenceGeom.t * IncidenceGeom.element list -&gt; bool
  val <a href="#val-ischamber">IsChamber</a> : IncidenceGeom.t * IncidenceGeom.element list -&gt; bool
  val <a href="#val-chambers">Chambers</a> : IncidenceGeom.t -&gt; IncidenceGeom.flag list
  val <a href="#val-isthin">IsThin</a> : IncidenceGeom.t -&gt; bool
  val <a href="#val-isfirm">IsFirm</a> : IncidenceGeom.t -&gt; bool
  val <a href="#val-isthick">IsThick</a> : IncidenceGeom.t -&gt; bool
  val <a href="#val-isconnected">IsConnected</a> : IncidenceGeom.t -&gt; bool
  val <a href="#val-isresiduallyconnected">IsResiduallyConnected</a> : IncidenceGeom.t -&gt; bool
  val <a href="#val-isflagtransitive">IsFlagTransitive</a> : IncidenceGeom.t -&gt; bool
  val <a href="#val-diagram">Diagram</a> : IncidenceGeom.t -&gt; IncidenceGeom.diagram
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : IncidenceGeom.t -&gt; IncidenceGeom.aut_group
  val <a href="#val-correlationgroup">CorrelationGroup</a> : IncidenceGeom.t -&gt; IncidenceGeom.aut_group
  val <a href="#val-isisomorphic">IsIsomorphic</a> : IncidenceGeom.t * IncidenceGeom.t -&gt; bool * Perm.t option
end
</pre>

## Construction

### <a name="val-incidencegeometry"></a>`IncidenceGeometry`

```sml
val IncidenceGeometry :
    {numTypes : int, typeOf : IncidenceGeom.elem_type vector,
     incidences : (IncidenceGeom.element * IncidenceGeom.element) list}
    -> IncidenceGeom.t
```

`IncidenceGeometry args` builds an incidence geometry from types and symmetric incidence pairs.

**Equivalents** Magma V2.30 H155 [`IncidenceGeometry`](#val-incidencegeometry).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-incidencegeometry.numtypes"></a>`numTypes` | `int` |  |
| <a name="fld-incidencegeometry.typeof"></a>`typeOf` | `IncidenceGeom.elem_type vector` |  |
| <a name="fld-incidencegeometry.incidences"></a>`incidences` | `(IncidenceGeom.element * IncidenceGeom.element) list` |  |

### <a name="val-cosetgeometry"></a>`CosetGeometry`

```sml
val CosetGeometry : {groupGens : Perm.t list, parabolicGens : Perm.t list list} -> IncidenceGeom.t
```

`CosetGeometry args` builds the Tits coset geometry `Gamma(G; (G_i))` from permutation generators.

**Equivalents** Magma V2.30 H155 [`CosetGeometry`](#val-cosetgeometry).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cosetgeometry.groupgens"></a>`groupGens` | `Perm.t list` |  |
| <a name="fld-cosetgeometry.parabolicgens"></a>`parabolicGens` | `Perm.t list list` |  |

### <a name="val-pointlinegeometry"></a>`PointLineGeometry`

```sml
val PointLineGeometry : int * int list list -> IncidenceGeom.t
```

`PointLineGeometry (numPts, blocks)` builds a rank-2 point-line incidence geometry.

**Equivalents** Magma V2.30 H155 [`IncidenceGeometry`](#val-incidencegeometry).

### <a name="val-residue"></a>`Residue`

```sml
val Residue : IncidenceGeom.t * IncidenceGeom.flag -> IncidenceGeom.t
```

`Residue (g, fl)` computes the residue geometry `Gamma_fl`.

**Equivalents** Magma V2.30 H155 [`Residue`](#val-residue).

### <a name="val-truncation"></a>`Truncation`

```sml
val Truncation : IncidenceGeom.t * IncidenceGeom.elem_type list -> IncidenceGeom.t
```

`Truncation (g, keepTypes)` restricts `g` to elements of types `keepTypes`.

**Equivalents** Magma V2.30 H155 [`Truncation`](#val-truncation).

## Inspection, flags, diagrams, and automorphisms

### <a name="val-rank"></a>`Rank`

```sml
val Rank : IncidenceGeom.t -> int
```

`Rank g` returns the rank `|I|` of `g`.

**Equivalents** Magma V2.30 H155 [`Rank`](#val-rank).

### <a name="val-numberofelements"></a>`NumberOfElements`

```sml
val NumberOfElements : IncidenceGeom.t -> int
```

`NumberOfElements g` returns the total element count of `g`.

**Equivalents** Magma V2.30 H155 [`NumberOfElements`](#val-numberofelements).

### <a name="val-type"></a>`Type`

```sml
val Type : IncidenceGeom.t * IncidenceGeom.element -> IncidenceGeom.elem_type
```

`Type (g, e)` returns the 1-based type of element `e`.

**Equivalents** Magma V2.30 H155 [`Type`](#val-type).

### <a name="val-elements"></a>`Elements`

```sml
val Elements : IncidenceGeom.t * IncidenceGeom.elem_type -> IncidenceGeom.element list
```

`Elements (g, ty)` returns all elements of type `ty`.

**Equivalents** Magma V2.30 H155 [`Elements`](#val-elements).

### <a name="val-isincident"></a>`IsIncident`

```sml
val IsIncident : IncidenceGeom.t * IncidenceGeom.element * IncidenceGeom.element -> bool
```

`IsIncident (g, e1, e2)` tests incidence between `e1` and `e2`.

**Equivalents** Magma V2.30 H155 [`IsIncident`](#val-isincident).

### <a name="val-incidencematrix"></a>`IncidenceMatrix`

```sml
val IncidenceMatrix :
    IncidenceGeom.t * IncidenceGeom.elem_type * IncidenceGeom.elem_type -> IntMat.t
```

`IncidenceMatrix (g, ty1, ty2)` returns the 0-1 incidence matrix between types `ty1` and `ty2`.

**Equivalents** Magma V2.30 H155 [`IncidenceMatrix`](#val-incidencematrix).

### <a name="val-isflag"></a>`IsFlag`

```sml
val IsFlag : IncidenceGeom.t * IncidenceGeom.element list -> bool
```

`IsFlag (g, elems)` tests whether `elems` is a valid flag of `g`.

**Equivalents** Magma V2.30 H155 [`IsFlag`](#val-isflag).

### <a name="val-ischamber"></a>`IsChamber`

```sml
val IsChamber : IncidenceGeom.t * IncidenceGeom.element list -> bool
```

`IsChamber (g, elems)` tests whether `elems` is a chamber (maximal flag) of `g`.

**Equivalents** Magma V2.30 H155 [`IsChamber`](#val-ischamber).

### <a name="val-chambers"></a>`Chambers`

```sml
val Chambers : IncidenceGeom.t -> IncidenceGeom.flag list
```

`Chambers g` enumerates all chambers of `g`.

**Equivalents** Magma V2.30 H155 [`Chambers`](#val-chambers).

### <a name="val-isthin"></a>`IsThin`

```sml
val IsThin : IncidenceGeom.t -> bool
```

`IsThin g` tests thinness of `g`.

**Equivalents** Magma V2.30 H155 [`IsThin`](#val-isthin).

### <a name="val-isfirm"></a>`IsFirm`

```sml
val IsFirm : IncidenceGeom.t -> bool
```

`IsFirm g` tests firmness of `g`.

**Equivalents** Magma V2.30 H155 [`IsFirm`](#val-isfirm).

### <a name="val-isthick"></a>`IsThick`

```sml
val IsThick : IncidenceGeom.t -> bool
```

`IsThick g` tests thickness of `g`.

**Equivalents** Magma V2.30 H155 [`IsThick`](#val-isthick).

### <a name="val-isconnected"></a>`IsConnected`

```sml
val IsConnected : IncidenceGeom.t -> bool
```

`IsConnected g` tests connectivity of `g`.

**Equivalents** Magma V2.30 H155 [`IsConnected`](#val-isconnected).

### <a name="val-isresiduallyconnected"></a>`IsResiduallyConnected`

```sml
val IsResiduallyConnected : IncidenceGeom.t -> bool
```

`IsResiduallyConnected g` tests residual connectivity of `g`.

**Equivalents** Magma V2.30 H155 [`IsResiduallyConnected`](#val-isresiduallyconnected).

### <a name="val-isflagtransitive"></a>`IsFlagTransitive`

```sml
val IsFlagTransitive : IncidenceGeom.t -> bool
```

`IsFlagTransitive g` tests flag transitivity of `g`.

**Equivalents** Magma V2.30 H155 [`IsFlagTransitive`](#val-isflagtransitive).

### <a name="val-diagram"></a>`Diagram`

```sml
val Diagram : IncidenceGeom.t -> IncidenceGeom.diagram
```

`Diagram g` computes the Buekenhout diagram of `g`.

**Equivalents** Magma V2.30 H155 [`Diagram`](#val-diagram).

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : IncidenceGeom.t -> IncidenceGeom.aut_group
```

`AutomorphismGroup g` computes the type-preserving automorphism group of `g`.

**Equivalents** Magma V2.30 H155 [`AutomorphismGroup`](#val-automorphismgroup).

### <a name="val-correlationgroup"></a>`CorrelationGroup`

```sml
val CorrelationGroup : IncidenceGeom.t -> IncidenceGeom.aut_group
```

`CorrelationGroup g` computes the full correlation group of `g`.

**Equivalents** Magma V2.30 H155 [`CorrelationGroup`](#val-correlationgroup).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : IncidenceGeom.t * IncidenceGeom.t -> bool * Perm.t option
```

`IsIsomorphic (g1, g2)` returns `(true, SOME perm)` if `g1` and `g2` are isomorphic, else `(false, NONE)`.

**Equivalents** Magma V2.30 H155 [`IsIsomorphic`](#val-isisomorphic).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_inc\_geom\_sig.sml; do not edit.</sub>
