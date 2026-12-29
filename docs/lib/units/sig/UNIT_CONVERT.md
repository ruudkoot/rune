# signature UNIT_CONVERT

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_CONVERT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/units/unit\_convert\_sig.sml](../../../../lib/units/unit_convert_sig.sml) |

## Synopsis

```sml
signature UNIT_CONVERT
structure UnitConvert :> UNIT_CONVERT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitConvert`](../str/UnitConvert.md) | Unit conversion planning and execution across linear, affine, and non-linear scales, plus simplification, auto-prefixing, and mixed-unit decomposition. | [lib/units/unit\_convert.sml](../../../../lib/units/unit_convert.sml) |

Unit conversion planning and execution across linear, affine, and non-linear
scales, plus simplification, auto-prefixing, and mixed-unit decomposition.

Supports linear, affine (Point vs Delta), logarithmic, UCUM special, and
context-equivalent conversions, smart simplification, system conversion,
and mixed-unit decomposition/composition.

## Contents

[Planning &amp; Raw Conversions](#planning--raw-conversions) &middot;
[Simplification, Auto-Prefixing &amp; Unit Systems](#simplification-auto-prefixing--unit-systems) &middot;
[Compound Mixed-Unit Decomposition &amp; Composition](#compound-mixed-unit-decomposition--composition)

## Interface

<pre>
signature UNIT_CONVERT =
sig
  datatype <a href="#type-conversion_plan">conversion_plan</a> =
      <a href="#con-convlinear">ConvLinear</a> of {<a href="#fld-convlinear.scale">scale</a> : Unit.factor}
    | <a href="#con-convaffine">ConvAffine</a> of {<a href="#fld-convaffine.scale">scale</a> : Unit.factor, <a href="#fld-convaffine.offset">offset</a> : Unit.factor}
    | <a href="#con-convnonlinear">ConvNonLinear</a> of {<a href="#fld-convnonlinear.forward">forward</a> : real -&gt; real, <a href="#fld-convnonlinear.inverse">inverse</a> : real -&gt; real}
  type <a href="#type-policy">policy</a> = {
    <a href="#fld-policy.kindpolicy">kindPolicy</a> : Dimension.kind_policy,
    <a href="#fld-policy.context">context</a> : UnitRegistry.context option
  }
  val <a href="#val-defaultpolicy">defaultPolicy</a> : policy
  val <a href="#val-ignorekindspolicy">ignoreKindsPolicy</a> : policy
  val <a href="#val-withcontext">withContext</a> : UnitRegistry.context -&gt; policy
  val <a href="#val-plan">plan</a> : {<a href="#fld-plan.src">src</a> : Unit.t, <a href="#fld-plan.dst">dst</a> : Unit.t, <a href="#fld-plan.policy">policy</a> : policy} -&gt; conversion_plan
  val <a href="#val-canconvert">canConvert</a> : {<a href="#fld-canconvert.src">src</a> : Unit.t, <a href="#fld-canconvert.dst">dst</a> : Unit.t, <a href="#fld-canconvert.policy">policy</a> : policy} -&gt; bool
  val <a href="#val-convertreal">convertReal</a> : {<a href="#fld-convertreal.src">src</a> : Unit.t, <a href="#fld-convertreal.dst">dst</a> : Unit.t, <a href="#fld-convertreal.value">value</a> : real} -&gt; real
  val <a href="#val-convertrealwith">convertRealWith</a> : policy -&gt; {<a href="#fld-convertrealwith.src">src</a> : Unit.t, <a href="#fld-convertrealwith.dst">dst</a> : Unit.t, <a href="#fld-convertrealwith.value">value</a> : real} -&gt; real
  val <a href="#val-convertrealdelta">convertRealDelta</a> : {<a href="#fld-convertrealdelta.src">src</a> : Unit.t, <a href="#fld-convertrealdelta.dst">dst</a> : Unit.t, <a href="#fld-convertrealdelta.delta">delta</a> : real} -&gt; real
  val <a href="#val-convertrationalopt">convertRationalOpt</a> : {<a href="#fld-convertrationalopt.src">src</a> : Unit.t, <a href="#fld-convertrationalopt.dst">dst</a> : Unit.t, <a href="#fld-convertrationalopt.value">value</a> : Rational.t} -&gt; Rational.t option
  val <a href="#val-convertrationaldeltaopt">convertRationalDeltaOpt</a> : {<a href="#fld-convertrationaldeltaopt.src">src</a> : Unit.t, <a href="#fld-convertrationaldeltaopt.dst">dst</a> : Unit.t, <a href="#fld-convertrationaldeltaopt.delta">delta</a> : Rational.t} -&gt; Rational.t option
  val <a href="#val-tobaseunit">toBaseUnit</a> : UnitRegistry.t * Unit.t -&gt; Unit.t
  val <a href="#val-toreducedunit">toReducedUnit</a> : Unit.t -&gt; {<a href="#fld-toreducedunit.scale">scale</a> : Unit.factor, <a href="#fld-toreducedunit.unit">unit</a> : Unit.t}
  val <a href="#val-topreferredunit">toPreferredUnit</a> : UnitRegistry.t * Unit.t -&gt; Unit.t option
  val <a href="#val-tocompactprefix">toCompactPrefix</a> : {<a href="#fld-tocompactprefix.value">value</a> : real, <a href="#fld-tocompactprefix.unit">unit</a> : Unit.t, <a href="#fld-tocompactprefix.binary">binary</a> : bool} -&gt; {value : real, unit : Unit.t}
  val <a href="#val-insystem">inSystem</a> : UnitRegistry.t * UnitRegistry.system * Unit.t -&gt; Unit.t
  val <a href="#val-decomposereal">decomposeReal</a> : {<a href="#fld-decomposereal.value">value</a> : real, <a href="#fld-decomposereal.src">src</a> : Unit.t, <a href="#fld-decomposereal.targets">targets</a> : Unit.t list} -&gt; (real * Unit.t) list
  val <a href="#val-composereal">composeReal</a> : {<a href="#fld-composereal.parts">parts</a> : (real * Unit.t) list, <a href="#fld-composereal.dst">dst</a> : Unit.t} -&gt; real
  val <a href="#val-decomposerational">decomposeRational</a> : {<a href="#fld-decomposerational.value">value</a> : Rational.t, <a href="#fld-decomposerational.src">src</a> : Unit.t, <a href="#fld-decomposerational.targets">targets</a> : Unit.t list} -&gt; (Rational.t * Unit.t) list
  val <a href="#val-composerational">composeRational</a> : {<a href="#fld-composerational.parts">parts</a> : (Rational.t * Unit.t) list, <a href="#fld-composerational.dst">dst</a> : Unit.t} -&gt; Rational.t
end
</pre>

### <a name="type-conversion_plan"></a>`conversion_plan`

```sml
datatype conversion_plan =
    ConvLinear of {scale : Unit.factor}
  | ConvAffine of {scale : Unit.factor, offset : Unit.factor}
  | ConvNonLinear of {forward : real -> real, inverse : real -> real}
```

Compiled conversion plan between two compatible units.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-convlinear"></a>`ConvLinear` | `{scale : Unit.factor}` | `y = scale * x`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convlinear.scale"></a>`scale` | `Unit.factor` |  |
| <a name="con-convaffine"></a>`ConvAffine` | `{scale : Unit.factor, offset : Unit.factor}` | `y = scale * x + offset`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convaffine.scale"></a>`scale` | `Unit.factor` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convaffine.offset"></a>`offset` | `Unit.factor` |  |
| <a name="con-convnonlinear"></a>`ConvNonLinear` | `{forward : real -> real, inverse : real -> real}` | General monotone non-linear transform. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convnonlinear.forward"></a>`forward` | `real -> real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convnonlinear.inverse"></a>`inverse` | `real -> real` |  |

### <a name="type-policy"></a>`policy`

```sml
type policy = {
  kindPolicy : Dimension.kind_policy,
  context : UnitRegistry.context option
}
```

Policy governing quantity-kind checking and optional equivalency context during conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-policy.kindpolicy"></a>`kindPolicy` | `Dimension.kind_policy` |  |
| <a name="fld-policy.context"></a>`context` | `UnitRegistry.context option` |  |

### <a name="val-defaultpolicy"></a>`defaultPolicy`

```sml
val defaultPolicy : policy
```

Default safe policy (`kindPolicy = Dimension.StrictKinds`, `context = NONE`).

### <a name="val-ignorekindspolicy"></a>`ignoreKindsPolicy`

```sml
val ignoreKindsPolicy : policy
```

Permissive policy ignoring ISO 80000 quantity kinds (`kindPolicy = Dimension.IgnoreKinds`, `context = NONE`).

### <a name="val-withcontext"></a>`withContext`

```sml
val withContext : UnitRegistry.context -> policy
```

`withContext ctx` returns a `StrictKinds` policy enabling equivalency context `ctx`.

## Planning &amp; Raw Conversions

### <a name="val-plan"></a>`plan`

```sml
val plan : {src : Unit.t, dst : Unit.t, policy : policy} -> conversion_plan
```

`plan {src, dst, policy}` computes a [`conversion_plan`](#type-conversion_plan) from `src` to `dst`; raises [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) if incompatible.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plan.src"></a>`src` | `Unit.t` |  |
| <a name="fld-plan.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-plan.policy"></a>`policy` | `policy` |  |

### <a name="val-canconvert"></a>`canConvert`

```sml
val canConvert : {src : Unit.t, dst : Unit.t, policy : policy} -> bool
```

`canConvert {src, dst, policy}` returns `true` iff a valid conversion exists from `src` to `dst` under `policy`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-canconvert.src"></a>`src` | `Unit.t` |  |
| <a name="fld-canconvert.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-canconvert.policy"></a>`policy` | `policy` |  |

### <a name="val-convertreal"></a>`convertReal`

```sml
val convertReal : {src : Unit.t, dst : Unit.t, value : real} -> real
```

`convertReal {src, dst, value}` converts an absolute/linear IEEE-754 `value` from `src` to `dst` under [`defaultPolicy`](#val-defaultpolicy).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertreal.src"></a>`src` | `Unit.t` |  |
| <a name="fld-convertreal.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-convertreal.value"></a>`value` | `real` |  |

### <a name="val-convertrealwith"></a>`convertRealWith`

```sml
val convertRealWith : policy -> {src : Unit.t, dst : Unit.t, value : real} -> real
```

`convertRealWith policy {src, dst, value}` converts `value` from `src` to `dst` under `policy`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertrealwith.src"></a>`src` | `Unit.t` |  |
| <a name="fld-convertrealwith.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-convertrealwith.value"></a>`value` | `real` |  |

### <a name="val-convertrealdelta"></a>`convertRealDelta`

```sml
val convertRealDelta : {src : Unit.t, dst : Unit.t, delta : real} -> real
```

`convertRealDelta {src, dst, delta}` converts a relative/delta value between linear or affine units (ignoring zero offsets).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertrealdelta.src"></a>`src` | `Unit.t` |  |
| <a name="fld-convertrealdelta.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-convertrealdelta.delta"></a>`delta` | `real` |  |

### <a name="val-convertrationalopt"></a>`convertRationalOpt`

```sml
val convertRationalOpt : {src : Unit.t, dst : Unit.t, value : Rational.t} -> Rational.t option
```

`convertRationalOpt {src, dst, value}` converts an exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) between exact linear or affine units, returning `NONE` if irrational or empirical.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertrationalopt.src"></a>`src` | `Unit.t` |  |
| <a name="fld-convertrationalopt.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-convertrationalopt.value"></a>`value` | `Rational.t` |  |

### <a name="val-convertrationaldeltaopt"></a>`convertRationalDeltaOpt`

```sml
val convertRationalDeltaOpt : {src : Unit.t, dst : Unit.t, delta : Rational.t} -> Rational.t option
```

`convertRationalDeltaOpt {src, dst, delta}` converts an exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) delta between exact linear or affine units.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertrationaldeltaopt.src"></a>`src` | `Unit.t` |  |
| <a name="fld-convertrationaldeltaopt.dst"></a>`dst` | `Unit.t` |  |
| <a name="fld-convertrationaldeltaopt.delta"></a>`delta` | `Rational.t` |  |

## Simplification, Auto-Prefixing &amp; Unit Systems

### <a name="val-tobaseunit"></a>`toBaseUnit`

```sml
val toBaseUnit : UnitRegistry.t * Unit.t -> Unit.t
```

`toBaseUnit (reg, u)` returns the coherent SI base compound unit corresponding to `Unit.dimension u`.

### <a name="val-toreducedunit"></a>`toReducedUnit`

```sml
val toReducedUnit : Unit.t -> {scale : Unit.factor, unit : Unit.t}
```

`toReducedUnit u` cancels commensurate duplicate terms inside `u` (e.g., `m * km / cm` \-\> `m` with scale factor).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toreducedunit.scale"></a>`scale` | `Unit.factor` |  |
| <a name="fld-toreducedunit.unit"></a>`unit` | `Unit.t` |  |

### <a name="val-topreferredunit"></a>`toPreferredUnit`

```sml
val toPreferredUnit : UnitRegistry.t * Unit.t -> Unit.t option
```

`toPreferredUnit (reg, u)` chooses the registered preferred unit in `reg` for `Unit.dimension u` (e.g., `kg*m^2/s^2` \-\> `J`), if any.

### <a name="val-tocompactprefix"></a>`toCompactPrefix`

```sml
val toCompactPrefix : {value : real, unit : Unit.t, binary : bool} -> {value : real, unit : Unit.t}
```

`toCompactPrefix {value, unit, binary}` selects an SI (or IEC binary when `binary = true`) prefix keeping `|scaled|` in `[1, 1000)` (or `[1, 1024)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocompactprefix.value"></a>`value` | `real` |  |
| <a name="fld-tocompactprefix.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-tocompactprefix.binary"></a>`binary` | `bool` |  |

### <a name="val-insystem"></a>`inSystem`

```sml
val inSystem : UnitRegistry.t * UnitRegistry.system * Unit.t -> Unit.t
```

`inSystem (reg, sys, u)` computes the target unit for `Unit.dimension u` expressed in coherent units of `sys`.

## Compound Mixed-Unit Decomposition &amp; Composition

### <a name="val-decomposereal"></a>`decomposeReal`

```sml
val decomposeReal : {value : real, src : Unit.t, targets : Unit.t list} -> (real * Unit.t) list
```

`decomposeReal {value, src, targets}` decomposes `value` in `src` greedily across descending `targets` (e.g., `1.82 m` \-\> `[(5.0, ft), (11.6535, in)]`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decomposereal.value"></a>`value` | `real` |  |
| <a name="fld-decomposereal.src"></a>`src` | `Unit.t` |  |
| <a name="fld-decomposereal.targets"></a>`targets` | `Unit.t list` |  |

### <a name="val-composereal"></a>`composeReal`

```sml
val composeReal : {parts : (real * Unit.t) list, dst : Unit.t} -> real
```

`composeReal {parts, dst}` sums mixed-unit `parts` and converts the total into `dst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-composereal.parts"></a>`parts` | `(real * Unit.t) list` |  |
| <a name="fld-composereal.dst"></a>`dst` | `Unit.t` |  |

### <a name="val-decomposerational"></a>`decomposeRational`

```sml
val decomposeRational : {value : Rational.t, src : Unit.t, targets : Unit.t list} -> (Rational.t * Unit.t) list
```

`decomposeRational {value, src, targets}` performs exact integer-quotient greedy decomposition with an exact rational remainder in the final unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decomposerational.value"></a>`value` | `Rational.t` |  |
| <a name="fld-decomposerational.src"></a>`src` | `Unit.t` |  |
| <a name="fld-decomposerational.targets"></a>`targets` | `Unit.t list` |  |

### <a name="val-composerational"></a>`composeRational`

```sml
val composeRational : {parts : (Rational.t * Unit.t) list, dst : Unit.t} -> Rational.t
```

`composeRational {parts, dst}` sums exact mixed-unit `parts` into `dst`.

**Raises** [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) (`NonExactConversion`) if any factor is irrational or empirical.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-composerational.parts"></a>`parts` | `(Rational.t * Unit.t) list` |  |
| <a name="fld-composerational.dst"></a>`dst` | `Unit.t` |  |

---

<sub>Generated by runedoc from lib/units/unit\_convert\_sig.sml; do not edit.</sub>
