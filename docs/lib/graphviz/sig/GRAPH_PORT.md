# signature GRAPH_PORT

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_PORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_port\_sig.sml](../../../../lib/graphviz/graph_port_sig.sml) |

## Synopsis

```sml
signature GRAPH_PORT
structure GraphPort :> GRAPH_PORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphPort`](../str/GraphPort.md) | First-class port model supporting ELK/yFiles port sides, ordering and ratio constraints, border offsets, and Graphviz compass point resolution. | [lib/graphviz/graph\_port.sml](../../../../lib/graphviz/graph_port.sml) |

First-class port model supporting ELK/yFiles port sides, ordering and
ratio constraints, border offsets, and Graphviz compass point resolution.

## Contents

[Types](#types) &middot;
[Defaults and compass helpers](#defaults-and-compass-helpers) &middot;
[Coordinate resolution](#coordinate-resolution)

## Interface

<pre>
signature GRAPH_PORT =
sig
  type <a href="#type-port_id">port_id</a> = string
  datatype <a href="#type-port_side">port_side</a> =
      <a href="#con-portnorth">PortNorth</a>
    | <a href="#con-portsouth">PortSouth</a>
    | <a href="#con-porteast">PortEast</a>
    | <a href="#con-portwest">PortWest</a>
    | <a href="#con-portfree">PortFree</a>
  datatype <a href="#type-port_constraint">port_constraint</a> =
      <a href="#con-portsfree">PortsFree</a>
    | <a href="#con-portsfixedside">PortsFixedSide</a>
    | <a href="#con-portsfixedorder">PortsFixedOrder</a>
    | <a href="#con-portsfixedratio">PortsFixedRatio</a>
    | <a href="#con-portsfixedpos">PortsFixedPos</a>
  datatype <a href="#type-compass">compass</a> =
      <a href="#con-compassn">CompassN</a>
    | <a href="#con-compassne">CompassNE</a>
    | <a href="#con-compasse">CompassE</a>
    | <a href="#con-compassse">CompassSE</a>
    | <a href="#con-compasss">CompassS</a>
    | <a href="#con-compasssw">CompassSW</a>
    | <a href="#con-compassw">CompassW</a>
    | <a href="#con-compassnw">CompassNW</a>
    | <a href="#con-compassc">CompassC</a>
  type <a href="#type-port_spec">port_spec</a> = {
    <a href="#fld-port_spec.id">id</a> : port_id,
    <a href="#fld-port_spec.side">side</a> : port_side,
    <a href="#fld-port_spec.order">order</a> : int,
    <a href="#fld-port_spec.ratio">ratio</a> : real option,
    <a href="#fld-port_spec.borderoffsetpt">borderOffsetPt</a> : real,
    <a href="#fld-port_spec.localoffset">localOffset</a> : Geom2d.vec option,
    <a href="#fld-port_spec.size">size</a> : Geom2d.size
  }
  val <a href="#val-defaultspec">defaultSpec</a> : port_id -&gt; port_spec
  val <a href="#val-parsecompass">parseCompass</a> : string -&gt; compass option
  val <a href="#val-compasstostring">compassToString</a> : compass -&gt; string
  val <a href="#val-compassside">compassSide</a> : compass -&gt; port_side
  val <a href="#val-compassdir">compassDir</a> : compass -&gt; Geom2d.vec
  val <a href="#val-sidenormal">sideNormal</a> : port_side -&gt; Geom2d.vec
  val <a href="#val-resolvecompassbox">resolveCompassBox</a> : Geom2d.box * compass -&gt; Geom2d.point
  val <a href="#val-resolvecompassshape">resolveCompassShape</a> : GraphShape.t * Geom2d.box * compass -&gt; Geom2d.point
  val <a href="#val-resolveportbox">resolvePortBox</a> : Geom2d.box * port_spec -&gt; Geom2d.point
  val <a href="#val-resolveportshape">resolvePortShape</a> : GraphShape.t * Geom2d.box * port_spec -&gt; Geom2d.point
  val <a href="#val-distributesideports">distributeSidePorts</a> : Geom2d.box * port_side * port_spec list -&gt; (port_id * Geom2d.point) list
  val <a href="#val-distributesideportsshape">distributeSidePortsShape</a> : GraphShape.t * Geom2d.box * port_side * port_spec list -&gt; (port_id * Geom2d.point) list
end
</pre>

## Types

### <a name="type-port_id"></a>`port_id`

```sml
type port_id = string
```

Unique port identifier within a node.

### <a name="type-port_side"></a>`port_side`

```sml
datatype port_side =
    PortNorth
  | PortSouth
  | PortEast
  | PortWest
  | PortFree
```

Side of a node boundary to which a port is attached.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-portnorth"></a>`PortNorth` |  | Top side (`minY`) of the node. |
| <a name="con-portsouth"></a>`PortSouth` |  | Bottom side (`maxY`) of the node. |
| <a name="con-porteast"></a>`PortEast` |  | Right side (`maxX`) of the node. |
| <a name="con-portwest"></a>`PortWest` |  | Left side (`minX`) of the node. |
| <a name="con-portfree"></a>`PortFree` |  | Unconstrained side chosen by layout or routing. |

### <a name="type-port_constraint"></a>`port_constraint`

```sml
datatype port_constraint =
    PortsFree
  | PortsFixedSide
  | PortsFixedOrder
  | PortsFixedRatio
  | PortsFixedPos
```

Degree of port placement constraint enforced by layout engines.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-portsfree"></a>`PortsFree` |  | Layout may assign both port sides and positions. |
| <a name="con-portsfixedside"></a>`PortsFixedSide` |  | Port side is fixed; order and ratio are free. |
| <a name="con-portsfixedorder"></a>`PortsFixedOrder` |  | Port side and relative order along each side are fixed. |
| <a name="con-portsfixedratio"></a>`PortsFixedRatio` |  | Port side and normalized position ratio in `[0, 1]` are fixed. |
| <a name="con-portsfixedpos"></a>`PortsFixedPos` |  | Exact local port offset relative to node center is fixed. |

### <a name="type-compass"></a>`compass`

```sml
datatype compass =
    CompassN
  | CompassNE
  | CompassE
  | CompassSE
  | CompassS
  | CompassSW
  | CompassW
  | CompassNW
  | CompassC
```

Graphviz 9-way compass attachment point on a node boundary or center.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-compassn"></a>`CompassN` |  | North (top center). |
| <a name="con-compassne"></a>`CompassNE` |  | Northeast (top right). |
| <a name="con-compasse"></a>`CompassE` |  | East (middle right). |
| <a name="con-compassse"></a>`CompassSE` |  | Southeast (bottom right). |
| <a name="con-compasss"></a>`CompassS` |  | South (bottom center). |
| <a name="con-compasssw"></a>`CompassSW` |  | Southwest (bottom left). |
| <a name="con-compassw"></a>`CompassW` |  | West (middle left). |
| <a name="con-compassnw"></a>`CompassNW` |  | Northwest (top left). |
| <a name="con-compassc"></a>`CompassC` |  | Center of the node. |

### <a name="type-port_spec"></a>`port_spec`

```sml
type port_spec = {
  id : port_id,
  side : port_side,
  order : int,
  ratio : real option,
  borderOffsetPt : real,
  localOffset : Geom2d.vec option,
  size : Geom2d.size
}
```

Declarative port specification with side, order, ratio, border offset, and dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-port_spec.id"></a>`id` | `port_id` |  |
| <a name="fld-port_spec.side"></a>`side` | `port_side` |  |
| <a name="fld-port_spec.order"></a>`order` | `int` |  |
| <a name="fld-port_spec.ratio"></a>`ratio` | `real option` |  |
| <a name="fld-port_spec.borderoffsetpt"></a>`borderOffsetPt` | `real` |  |
| <a name="fld-port_spec.localoffset"></a>`localOffset` | `Geom2d.vec option` |  |
| <a name="fld-port_spec.size"></a>`size` | `Geom2d.size` |  |

## Defaults and compass helpers

### <a name="val-defaultspec"></a>`defaultSpec`

```sml
val defaultSpec : port_id -> port_spec
```

`defaultSpec id` constructs a free port named `id` with zero border offset and zero size.

**Example** `#id (defaultSpec "p0") = "p0" andalso #side (defaultSpec "p0") = PortFree`

### <a name="val-parsecompass"></a>`parseCompass`

```sml
val parseCompass : string -> compass option
```

`parseCompass s` parses a Graphviz compass name (`n`, `ne`, `e`, `se`, `s`, `sw`, `w`, `nw`, `c`, `_`).

**Example** `parseCompass "nw" = SOME CompassNW andalso parseCompass "bad" = NONE`

### <a name="val-compasstostring"></a>`compassToString`

```sml
val compassToString : compass -> string
```

`compassToString c` formats `c` as its lowercase Graphviz compass token.

**Example** `compassToString CompassSE = "se"`

### <a name="val-compassside"></a>`compassSide`

```sml
val compassSide : compass -> port_side
```

`compassSide c` maps compass point `c` to its primary [`port_side`](#type-port_side).

**Example** `compassSide CompassN = PortNorth andalso compassSide CompassC = PortFree`

### <a name="val-compassdir"></a>`compassDir`

```sml
val compassDir : compass -> Geom2d.vec
```

`compassDir c` returns the outward direction vector for `c` in top-down 2D coordinates.

**Example** `Real.== (#dy (compassDir CompassN), ~1.0)`

### <a name="val-sidenormal"></a>`sideNormal`

```sml
val sideNormal : port_side -> Geom2d.vec
```

`sideNormal side` returns the unit outward normal vector of `side`, or [`Geom2d.zeroVec`](../../geom2d/sig/GEOM2D.md#val-zerovec) for [`PortFree`](#con-portfree).

**Example** `Real.== (#dx (sideNormal PortEast), 1.0)`

## Coordinate resolution

### <a name="val-resolvecompassbox"></a>`resolveCompassBox`

```sml
val resolveCompassBox : Geom2d.box * compass -> Geom2d.point
```

`resolveCompassBox (box, c)` resolves compass point `c` on axis-aligned `box`.

**Example** `let val p = resolveCompassBox ({minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, CompassSE) in Real.== (#x p, 20.0) andalso Real.== (#y p, 10.0) end`

### <a name="val-resolvecompassshape"></a>`resolveCompassShape`

```sml
val resolveCompassShape : GraphShape.t * Geom2d.box * compass -> Geom2d.point
```

`resolveCompassShape (shape, box, c)` resolves compass point `c` on the boundary of `shape` fitted to `box`.

**Example** `let val p = resolveCompassShape (GraphShape.Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, CompassE) in Real.abs (#x p - 20.0) < 1.0e~9 andalso Real.abs (#y p - 10.0) < 1.0e~9 end`

### <a name="val-resolveportbox"></a>`resolvePortBox`

```sml
val resolvePortBox : Geom2d.box * port_spec -> Geom2d.point
```

`resolvePortBox (box, spec)` computes the resolved 2D port position on `box` honoring `localOffset`, `ratio`, and `borderOffsetPt`.

**Example** `let val sp = {id = "in", side = PortWest, order = 0, ratio = SOME 0.5, borderOffsetPt = 3.0, localOffset = NONE, size = {width = 4.0, height = 4.0}} val p = resolvePortBox ({minX = 10.0, minY = 0.0, maxX = 50.0, maxY = 20.0}, sp) in Real.== (#x p, 7.0) andalso Real.== (#y p, 10.0) end`

### <a name="val-resolveportshape"></a>`resolvePortShape`

```sml
val resolvePortShape : GraphShape.t * Geom2d.box * port_spec -> Geom2d.point
```

`resolvePortShape (shape, box, spec)` resolves `spec` onto the true boundary of `shape` plus `borderOffsetPt`.

**Example** `let val sp = {id = "e", side = PortEast, order = 0, ratio = SOME 0.5, borderOffsetPt = 0.0, localOffset = NONE, size = {width = 0.0, height = 0.0}} val p = resolvePortShape (GraphShape.Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, sp) in Real.abs (#x p - 20.0) < 1.0e~9 end`

### <a name="val-distributesideports"></a>`distributeSidePorts`

```sml
val distributeSidePorts : Geom2d.box * port_side * port_spec list -> (port_id * Geom2d.point) list
```

`distributeSidePorts (box, side, specs)` orders `specs` by `#order`, assigns missing ratios evenly along `side`, and resolves positions on `box`.

**Example** `let val ps = distributeSidePorts ({minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 10.0}, PortNorth, [defaultSpec "b", defaultSpec "a"]) in List.length ps = 2 end`

### <a name="val-distributesideportsshape"></a>`distributeSidePortsShape`

```sml
val distributeSidePortsShape : GraphShape.t * Geom2d.box * port_side * port_spec list -> (port_id * Geom2d.point) list
```

`distributeSidePortsShape (shape, box, side, specs)` orders `specs` by `#order` and resolves positions onto `shape`.

**Example** `let val ps = distributeSidePortsShape (GraphShape.Ellipse, {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0}, PortSouth, [defaultSpec "p"]) in List.length ps = 1 end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_port\_sig.sml; do not edit.</sub>
