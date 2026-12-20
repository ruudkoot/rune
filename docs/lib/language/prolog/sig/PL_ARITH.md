# signature PL_ARITH

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_ARITH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_arith\_sig.sml](../../../../../lib/language/prolog/runtime/pl_arith_sig.sml) |

## Synopsis

```sml
signature PL_ARITH
structure PlArith : PL_ARITH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlArith`](../str/PlArith.md) | ISO/IEC 13211-1 Clause 9, TC2, and opt-in rational arithmetic evaluator (pl\_arith\_sig.sml). | [lib/language/prolog/runtime/pl\_arith.sml](../../../../../lib/language/prolog/runtime/pl_arith.sml) |

ISO/IEC 13211-1 Clause 9, TC2, and opt-in rational arithmetic evaluator
over [`PlTerm.term`](../sig/PL_TERM.md#type-term) values (docs/plans/language/prolog.md, M11 and M17).

Evaluates arbitrary-precision integer ([`IntInf.int`](../../../basis/sig/INTEGER.md#type-int)), IEEE-754 binary64
floating-point ([`real`](../../../basis/sig/REAL.md#val-fromint)), and optional exact rational ([`Rational.t`](../../../rational/sig/RATIONAL.md#type-t))
expressions, throwing exact ISO 7.12 `error(ErrorTerm, ImpDef)` terms via
[`IsoError`](#exn-isoerror). Numeric comparisons compare integers, rationals, and finite
floats without precision loss via [`Rational.fromRealExact`](../../../rational/sig/RATIONAL.md#val-fromrealexact).

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Configurations](#configurations) &middot;
[Evaluation and conversion](#evaluation-and-conversion) &middot;
[Exact numeric comparison](#exact-numeric-comparison)

## Interface

<pre>
signature PL_ARITH =
sig
  datatype <a href="#type-arith_val">arith_val</a> =
      <a href="#con-aint">AInt</a> of IntInf.int
    | <a href="#con-afloat">AFloat</a> of real
    | <a href="#con-arat">ARat</a> of Rational.t
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.rationals">rationals</a> : bool,
    <a href="#fld-config.preferrationals">preferRationals</a> : bool
  }
  exception <a href="#exn-isoerror">IsoError</a> of PlTerm.term
  val <a href="#val-strictisoconfig">strictIsoConfig</a> : config
  val <a href="#val-rationalconfig">rationalConfig</a> : config
  val <a href="#val-toterm">toTerm</a> : arith_val -&gt; PlTerm.term
  val <a href="#val-eval">eval</a> : PlTerm.state * config * PlTerm.term -&gt; arith_val
  val <a href="#val-evaltoterm">evalToTerm</a> : PlTerm.state * config * PlTerm.term -&gt; PlTerm.term
  val <a href="#val-comparevals">compareVals</a> : arith_val * arith_val -&gt; order
  val <a href="#val-compare">compare</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; order
  val <a href="#val-eq">eq</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-neq">neq</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-lt">lt</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-le">le</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-gt">gt</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-ge">ge</a> : PlTerm.state * config * PlTerm.term * PlTerm.term -&gt; bool
end
</pre>

## Types and exceptions

### <a name="type-arith_val"></a>`arith_val`

```sml
datatype arith_val =
    AInt of IntInf.int
  | AFloat of real
  | ARat of Rational.t
```

Evaluated numeric result of an arithmetic expression.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-aint"></a>`AInt` | `IntInf.int` | arbitrary-precision integer |
| <a name="con-afloat"></a>`AFloat` | `real` | finite IEEE-754 binary64 floating-point number |
| <a name="con-arat"></a>`ARat` | `Rational.t` | exact canonical rational (under `rationals` mode) |

### <a name="type-config"></a>`config`

```sml
type config = {
  rationals : bool,
  preferRationals : bool
}
```

Arithmetic evaluator configuration controlling strict ISO versus rational mode.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.rationals"></a>`rationals` | `bool` | enable `Rat` literals and `rdiv`/`numerator`/`denominator`/`rational`/`rationalize` |
| <a name="fld-config.preferrationals"></a>`preferRationals` | `bool` | keep exact rationals for `/` and negative integer exponents |

### <a name="exn-isoerror"></a>`IsoError`

```sml
exception IsoError of PlTerm.term
```

Raised on any ISO arithmetic or numeric error, carrying the ISO
`error(ErrorTerm, ImpDef)` term.

## Configurations

### <a name="val-strictisoconfig"></a>`strictIsoConfig`

```sml
val strictIsoConfig : config
```

Strict ISO/IEC 13211-1 (TC1/TC2/TC3) configuration with rational extensions disabled.

### <a name="val-rationalconfig"></a>`rationalConfig`

```sml
val rationalConfig : config
```

SWI-Prolog rational arithmetic configuration with exact rational division enabled.

## Evaluation and conversion

### <a name="val-toterm"></a>`toTerm`

```sml
val toTerm : arith_val -> PlTerm.term
```

`toTerm v` converts an evaluated arithmetic value `v` back to a [`PlTerm.term`](../sig/PL_TERM.md#type-term).

Integral [`ARat`](#con-arat) values normalize to [`PlTerm.Int`](../sig/PL_TERM.md#con-int); non-integral rationals
become [`PlTerm.Rat`](../sig/PL_TERM.md#con-rat).

### <a name="val-eval"></a>`eval`

```sml
val eval : PlTerm.state * config * PlTerm.term -> arith_val
```

`eval (st, cfg, term)` evaluates `term` as an ISO arithmetic expression under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) on instantiation, type, domain, or evaluation errors.

### <a name="val-evaltoterm"></a>`evalToTerm`

```sml
val evalToTerm : PlTerm.state * config * PlTerm.term -> PlTerm.term
```

`evalToTerm (st, cfg, term)` evaluates `term` and converts the result to a [`PlTerm.term`](../sig/PL_TERM.md#type-term).

**Raises** [`IsoError`](#exn-isoerror) on instantiation, type, domain, or evaluation errors.

## Exact numeric comparison

### <a name="val-comparevals"></a>`compareVals`

```sml
val compareVals : arith_val * arith_val -> order
```

`compareVals (a, b)` compares two evaluated numeric values exactly in mathematical order.

Compares large [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) and [`Rational.t`](../../../rational/sig/RATIONAL.md#type-t) values against finite [`real`](../../../basis/sig/REAL.md#val-fromint)
values without rounding loss via [`Rational.fromRealExact`](../../../rational/sig/RATIONAL.md#val-fromrealexact).

### <a name="val-compare"></a>`compare`

```sml
val compare : PlTerm.state * config * PlTerm.term * PlTerm.term -> order
```

`compare (st, cfg, t1, t2)` evaluates `t1` and `t2` and returns their exact numeric order.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

### <a name="val-eq"></a>`eq`

```sml
val eq : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
```

`eq (st, cfg, t1, t2)` is `true` iff `t1 =:= t2` numerically under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

### <a name="val-neq"></a>`neq`

```sml
val neq : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
```

`neq (st, cfg, t1, t2)` is `true` iff `t1 =\= t2` numerically under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

### <a name="val-lt"></a>`lt`

```sml
val lt : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
```

`lt (st, cfg, t1, t2)` is `true` iff `t1 < t2` numerically under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

### <a name="val-le"></a>`le`

```sml
val le : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
```

`le (st, cfg, t1, t2)` is `true` iff `t1 =< t2` numerically under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

### <a name="val-gt"></a>`gt`

```sml
val gt : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
```

`gt (st, cfg, t1, t2)` is `true` iff `t1 > t2` numerically under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

### <a name="val-ge"></a>`ge`

```sml
val ge : PlTerm.state * config * PlTerm.term * PlTerm.term -> bool
```

`ge (st, cfg, t1, t2)` is `true` iff `t1 >= t2` numerically under `cfg`.

**Raises** [`IsoError`](#exn-isoerror) if either expression fails to evaluate.

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_arith\_sig.sml; do not edit.</sub>
