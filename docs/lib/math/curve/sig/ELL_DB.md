# signature ELL_DB

[Elliptic &amp; Hyperelliptic Curves](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **ELL_DB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/ell\_db\_sig.sml](../../../../../lib/math/curve/ell_db_sig.sml) |

## Synopsis

```sml
signature ELL_DB
structure EllDb :> ELL_DB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`EllDb`](../str/EllDb.md) |  | [lib/math/curve/ell\_db.sml](../../../../../lib/math/curve/ell_db.sml) |

Cremona elliptic curve database: name conversion, lookup by label or
conductor, curve identification, and streaming iteration.

**Equivalents** PARI/GP `ellconvertname`, `ellidentify`, `ellsearch`, `forell`.

## Contents

[Types](#types) &middot;
[Database operations](#database-operations)

## Interface

<pre>
signature ELL_DB =
sig
  type <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.name">name</a> : string,
    <a href="#fld-entry.conductor">conductor</a> : int,
    <a href="#fld-entry.isoclass">isoClass</a> : string,
    <a href="#fld-entry.curvenum">curveNum</a> : int,
    <a href="#fld-entry.model">model</a> : Rational.t Ell.weierstrass,
    <a href="#fld-entry.generators">generators</a> : Rational.t Ell.point list
  }
  type <a href="#type-ell_hook">ell_hook</a> = Ell.ell_hook
  val <a href="#val-convertname">convertName</a> : string -&gt; {<a href="#fld-convertname.conductor">conductor</a> : int, <a href="#fld-convertname.isoclass">isoClass</a> : int, <a href="#fld-convertname.curvenum">curveNum</a> : int}
  val <a href="#val-formatname">formatName</a> : {<a href="#fld-formatname.conductor">conductor</a> : int, <a href="#fld-formatname.isoclass">isoClass</a> : int, <a href="#fld-formatname.curvenum">curveNum</a> : int} -&gt; string
  val <a href="#val-identify">identify</a> : ell_hook option * Ell.curve_q -&gt; (entry * Rational.t Ell.change) option
  val <a href="#val-searchbyname">searchByName</a> : ell_hook option * string -&gt; entry list
  val <a href="#val-searchbyconductor">searchByConductor</a> : ell_hook option * int -&gt; entry list
  val <a href="#val-forell">forEll</a> : ell_hook option * int * int * bool -&gt; entry MathIter.stream
end
</pre>

## Types

### <a name="type-entry"></a>`entry`

```sml
type entry = {
  name : string,
  conductor : int,
  isoClass : string,
  curveNum : int,
  model : Rational.t Ell.weierstrass,
  generators : Rational.t Ell.point list
}
```

Cremona database entry for an elliptic curve over `Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.name"></a>`name` | `string` | Cremona label such as `"11a1"`. |
| <a name="fld-entry.conductor"></a>`conductor` | `int` | Curve conductor `N`. |
| <a name="fld-entry.isoclass"></a>`isoClass` | `string` | Isogeny class letters such as `"a"`. |
| <a name="fld-entry.curvenum"></a>`curveNum` | `int` | Index `>= 1` within the isogeny class. |
| <a name="fld-entry.model"></a>`model` | `Rational.t Ell.weierstrass` | Minimal Weierstrass model. |
| <a name="fld-entry.generators"></a>`generators` | `Rational.t Ell.point list` | Known Mordell-Weil generators. |

### <a name="type-ell_hook"></a>`ell_hook`

```sml
type ell_hook = Ell.ell_hook
```

Pure `elldata` lookup hook mapping conductor `N` to Cremona curve records.

## Database operations

### <a name="val-convertname"></a>`convertName`

```sml
val convertName : string -> {conductor : int, isoClass : int, curveNum : int}
```

`convertName label` parses a Cremona label (e.g. `"11a1"`) into `{conductor, isoClass, curveNum}` where `isoClass` is zero-based (`"a" -> 0`).

**Equivalents** PARI/GP `ellconvertname`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertname.conductor"></a>`conductor` | `int` |  |
| <a name="fld-convertname.isoclass"></a>`isoClass` | `int` |  |
| <a name="fld-convertname.curvenum"></a>`curveNum` | `int` |  |

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : {conductor : int, isoClass : int, curveNum : int} -> string
```

`formatName parts` formats `{conductor, isoClass, curveNum}` back into a Cremona label string.

**Equivalents** PARI/GP `ellconvertname`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatname.conductor"></a>`conductor` | `int` |  |
| <a name="fld-formatname.isoclass"></a>`isoClass` | `int` |  |
| <a name="fld-formatname.curvenum"></a>`curveNum` | `int` |  |

### <a name="val-identify"></a>`identify`

```sml
val identify : ell_hook option * Ell.curve_q -> (entry * Rational.t Ell.change) option
```

`identify (hookOpt, e)` identifies the minimal model of `e / Q` in the Cremona database.

Consults `hookOpt` or built-in `N <= 100` tables, returning `(entry, change)` mapping `e` to the model of [`entry`](#type-entry).

**Equivalents** PARI/GP `ellidentify`.

### <a name="val-searchbyname"></a>`searchByName`

```sml
val searchByName : ell_hook option * string -> entry list
```

`searchByName (hookOpt, pattern)` finds database entries matching a Cremona label, isogeny class prefix (e.g. `"11a"`), or conductor string.

**Equivalents** PARI/GP `ellsearch`.

### <a name="val-searchbyconductor"></a>`searchByConductor`

```sml
val searchByConductor : ell_hook option * int -> entry list
```

`searchByConductor (hookOpt, conductor)` returns all Cremona database entries with conductor `conductor`.

**Equivalents** PARI/GP `ellsearch`.

### <a name="val-forell"></a>`forEll`

```sml
val forEll : ell_hook option * int * int * bool -> entry MathIter.stream
```

`forEll (hookOpt, lo, hi, optimalOnly)` streams Cremona entries with conductors in `[lo, hi]`; when `optimalOnly` is true, yields only curve `"1"` per isogeny class.

**Equivalents** PARI/GP `forell`.

---

<sub>Generated by runedoc from lib/math/curve/ell\_db\_sig.sml; do not edit.</sub>
