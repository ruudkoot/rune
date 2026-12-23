# signature QUAD_FIELD

[Number Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **QUAD_FIELD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/quad\_field\_sig.sml](../../../../../lib/math/nf/quad_field_sig.sml) |

## Synopsis

```sml
signature QUAD_FIELD
structure QuadField :> QUAD_FIELD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuadField`](../str/QuadField.md) |  | [lib/math/nf/quad\_field.sml](../../../../../lib/math/nf/quad_field.sml) |

Specialized quadratic number field operations: discriminants, fundamental
units, regulators, class groups via binary quadratic forms, Hilbert class
fields, and ray class fields of quadratic fields.

**Equivalents** PARI/GP `quaddisc`, `quadpoly`, `quadgen`, `quadunit`,
`quadunitindex`, `quadunitnorm`, `quadregulator`, `quadclassunit`,
`quadhilbert`, `quadray`.

## Interface

<pre>
signature QUAD_FIELD =
sig
  eqtype <a href="#type-quad_elt">quad_elt</a>
  type <a href="#type-class_unit">class_unit</a> = {
    <a href="#fld-class_unit.disc">disc</a> : IntInf.int,
    <a href="#fld-class_unit.group">group</a> : AbelianGroup.t,
    <a href="#fld-class_unit.gens">gens</a> : Qfb.t list,
    <a href="#fld-class_unit.regulator">regulator</a> : RealBall.t,
    <a href="#fld-class_unit.status">status</a> : MathError.grh_status
  }
  val <a href="#val-disc">disc</a> : Rational.t -&gt; IntInf.int
  val <a href="#val-poly">poly</a> : IntInf.int -&gt; IntPoly.t
  val <a href="#val-gen">gen</a> : IntInf.int -&gt; quad_elt
  val <a href="#val-unit">unit</a> : IntInf.int -&gt; quad_elt
  val <a href="#val-unitindex">unitIndex</a> : IntInf.int -&gt; IntInf.int
  val <a href="#val-unitnorm">unitNorm</a> : IntInf.int -&gt; int
  val <a href="#val-regulator">regulator</a> : int -&gt; IntInf.int -&gt; RealBall.t
  val <a href="#val-classunit">classUnit</a> : int -&gt; IntInf.int -&gt; class_unit
  val <a href="#val-hilbert">hilbert</a> : IntInf.int -&gt; IntPoly.t
  val <a href="#val-ray">ray</a> : IntInf.int * IntInf.int -&gt; IntPoly.t
end
</pre>

### <a name="type-quad_elt"></a>`quad_elt`

```sml
eqtype quad_elt
```

Quadratic integer `a + b * w` where `w = (D + sqrt(D))/2` (`D = 0, 1 mod 4`).

### <a name="type-class_unit"></a>`class_unit`

```sml
type class_unit = {
  disc : IntInf.int,
  group : AbelianGroup.t,
  gens : Qfb.t list,
  regulator : RealBall.t,
  status : MathError.grh_status
}
```

Class group and regulator result for a quadratic order of discriminant `D`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_unit.disc"></a>`disc` | `IntInf.int` |  |
| <a name="fld-class_unit.group"></a>`group` | `AbelianGroup.t` |  |
| <a name="fld-class_unit.gens"></a>`gens` | `Qfb.t list` |  |
| <a name="fld-class_unit.regulator"></a>`regulator` | `RealBall.t` |  |
| <a name="fld-class_unit.status"></a>`status` | `MathError.grh_status` |  |

### <a name="val-disc"></a>`disc`

```sml
val disc : Rational.t -> IntInf.int
```

`disc x` returns the fundamental discriminant of `Q(sqrt(x))` for non-square rational `x`.

**Equivalents** PARI/GP `quaddisc`.

### <a name="val-poly"></a>`poly`

```sml
val poly : IntInf.int -> IntPoly.t
```

`poly d` returns the canonical minimal polynomial `x^2 - (d mod 2)*x + ((d mod 2) - d)/4` of discriminant `d`.

**Equivalents** PARI/GP `quadpoly`.

### <a name="val-gen"></a>`gen`

```sml
val gen : IntInf.int -> quad_elt
```

`gen d` returns the quadratic generator `w` of discriminant `d`.

**Equivalents** PARI/GP `quadgen`.

### <a name="val-unit"></a>`unit`

```sml
val unit : IntInf.int -> quad_elt
```

`unit d` returns the fundamental unit `epsilon > 1` of the real quadratic order of discriminant `d > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `d <= 0` or `d` is a square.

**Equivalents** PARI/GP `quadunit`.

### <a name="val-unitindex"></a>`unitIndex`

```sml
val unitIndex : IntInf.int -> IntInf.int
```

`unitIndex d` returns the Hasse unit index `[O_K^* : O_K^+*]` (or `[O^* : O_f^*]`) for discriminant `d`.

**Equivalents** PARI/GP `quadunitindex`.

### <a name="val-unitnorm"></a>`unitNorm`

```sml
val unitNorm : IntInf.int -> int
```

`unitNorm d` returns the norm `N(epsilon)` in `{~1, 1}` of the fundamental unit for `d > 0`.

**Equivalents** PARI/GP `quadunitnorm`.

### <a name="val-regulator"></a>`regulator`

```sml
val regulator : int -> IntInf.int -> RealBall.t
```

`regulator prec d` computes the regulator `ln(epsilon)` of real quadratic discriminant `d > 0` at `prec` bits.

**Equivalents** PARI/GP `quadregulator`.

### <a name="val-classunit"></a>`classUnit`

```sml
val classUnit : int -> IntInf.int -> class_unit
```

`classUnit prec d` computes the class group, generators, and regulator of discriminant `d` via subexponential McCurley/Buchmann.

**Equivalents** PARI/GP `quadclassunit`.

### <a name="val-hilbert"></a>`hilbert`

```sml
val hilbert : IntInf.int -> IntPoly.t
```

`hilbert d` computes a defining polynomial over `Q` of the Hilbert class field of `Q(sqrt(d))`.

**Equivalents** PARI/GP `quadhilbert`.

### <a name="val-ray"></a>`ray`

```sml
val ray : IntInf.int * IntInf.int -> IntPoly.t
```

`ray (d, conductor)` computes a defining polynomial of the ray class field modulo `conductor` over `Q(sqrt(d))`.

**Equivalents** PARI/GP `quadray`.

---

<sub>Generated by runedoc from lib/math/nf/quad\_field\_sig.sml; do not edit.</sub>
