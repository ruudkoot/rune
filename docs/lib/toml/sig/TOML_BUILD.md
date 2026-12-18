# signature TOML_BUILD

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_build\_sig.sml](../../../../lib/toml/toml_build_sig.sml) |

## Synopsis

```sml
signature TOML_BUILD
structure TomlBuild :> TOML_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlBuild`](../str/TomlBuild.md) |  | [lib/toml/toml\_build.sml](../../../../lib/toml/toml_build.sml) |

Validating SML '97 combinators for constructing TOML values and styled
tables/documents guaranteed to serialize as valid TOML 1.1.0 / 1.0.0.

Every combinator validates UTF-8 strings, duplicate table keys, and temporal
year bounds eagerly.

## Contents

[Toml.value combinators](#tomlvalue-combinators) &middot;
[Key &amp; quoting helpers](#key--quoting-helpers)

## Interface

<pre>
signature TOML_BUILD =
sig
  val <a href="#val-bool">bool</a> : bool -&gt; Toml.value
  val <a href="#val-int">int</a> : int -&gt; Toml.value
  val <a href="#val-intinf">intInf</a> : IntInf.int -&gt; Toml.value
  val <a href="#val-real">real</a> : real -&gt; Toml.value
  val <a href="#val-str">str</a> : string -&gt; Toml.value
  val <a href="#val-offsetdatetime">offsetDateTime</a> : TomlDateTime.offset_datetime -&gt; Toml.value
  val <a href="#val-localdatetime">localDateTime</a> : TomlDateTime.local_datetime -&gt; Toml.value
  val <a href="#val-localdate">localDate</a> : TomlDateTime.local_date -&gt; Toml.value
  val <a href="#val-localtime">localTime</a> : TomlDateTime.local_time -&gt; Toml.value
  val <a href="#val-array">array</a> : Toml.value list -&gt; Toml.value
  val <a href="#val-field">field</a> : string * Toml.value -&gt; Toml.table
  val <a href="#val-optfield">optField</a> : string * Toml.value option -&gt; Toml.table
  val <a href="#val-table">table</a> : Toml.table list -&gt; Toml.value
  val <a href="#val-arrayoftables">arrayOfTables</a> : Toml.table list list -&gt; Toml.value
  val <a href="#val-isbarekey">isBareKey</a> : string -&gt; bool
  val <a href="#val-formatkey">formatKey</a> : string -&gt; string
  val <a href="#val-formatdottedkey">formatDottedKey</a> : string list -&gt; string
end
</pre>

## Toml.value combinators

### <a name="val-bool"></a>`bool`

```sml
val bool : bool -> Toml.value
```

`bool b` constructs `Toml.Bool b`.

### <a name="val-int"></a>`int`

```sml
val int : int -> Toml.value
```

`int n` constructs `Toml.Int (IntInf.fromInt n)`.

### <a name="val-intinf"></a>`intInf`

```sml
val intInf : IntInf.int -> Toml.value
```

`intInf n` constructs `Toml.Int n`.

### <a name="val-real"></a>`real`

```sml
val real : real -> Toml.value
```

`real x` constructs `Toml.Float x`.

### <a name="val-str"></a>`str`

```sml
val str : string -> Toml.value
```

`str s` constructs a validated UTF-8 `Toml.String s`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) ([`Utf8`](../../unicode/str/Utf8.md)) if `s` is ill-formed UTF-8.

### <a name="val-offsetdatetime"></a>`offsetDateTime`

```sml
val offsetDateTime : TomlDateTime.offset_datetime -> Toml.value
```

`offsetDateTime dt` constructs `Toml.OffsetDateTime dt`.

### <a name="val-localdatetime"></a>`localDateTime`

```sml
val localDateTime : TomlDateTime.local_datetime -> Toml.value
```

`localDateTime dt` constructs `Toml.LocalDateTime dt`.

### <a name="val-localdate"></a>`localDate`

```sml
val localDate : TomlDateTime.local_date -> Toml.value
```

`localDate d` constructs `Toml.LocalDate d` after checking `0000..9999`.

### <a name="val-localtime"></a>`localTime`

```sml
val localTime : TomlDateTime.local_time -> Toml.value
```

`localTime t` constructs `Toml.LocalTime t`.

### <a name="val-array"></a>`array`

```sml
val array : Toml.value list -> Toml.value
```

`array vs` constructs `Toml.Array vs`.

### <a name="val-field"></a>`field`

```sml
val field : string * Toml.value -> Toml.table
```

`field (k, v)` creates a validated single-entry table fragment `[(k, v)]`.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) ([`Utf8`](../../unicode/str/Utf8.md)) if `k` is ill-formed UTF-8.

### <a name="val-optfield"></a>`optField`

```sml
val optField : string * Toml.value option -> Toml.table
```

`optField (k, vo)` creates `[(k, v)]` when `vo = SOME v`, or `[]`.

### <a name="val-table"></a>`table`

```sml
val table : Toml.table list -> Toml.value
```

`table fragments` builds a [`Toml.Table`](../sig/TOML.md#con-table) by concatenating fragments and
rejecting duplicate keys.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`DuplicateKey`) on repeated keys.

**Example** `case Toml.getField ("name", TomlBuild.table [TomlBuild.field ("name", TomlBuild.str "rune")]) of SOME v => Toml.equal (v, Toml.String "rune") | NONE => false`

### <a name="val-arrayoftables"></a>`arrayOfTables`

```sml
val arrayOfTables : Toml.table list list -> Toml.value
```

`arrayOfTables tables` constructs a [`Toml.Array`](../sig/TOML.md#con-array) of table values.

## Key &amp; quoting helpers

### <a name="val-isbarekey"></a>`isBareKey`

```sml
val isBareKey : string -> bool
```

`isBareKey s` is `true` iff `s` is non-empty and consists solely of ASCII
letters, digits, `_`, and `-`.

**Example** `TomlBuild.isBareKey "serde_json-2" andalso not (TomlBuild.isBareKey "a.b")`

### <a name="val-formatkey"></a>`formatKey`

```sml
val formatKey : string -> string
```

`formatKey s` emits `s` as a bare key when legal, else as a properly
escaped basic quoted key.

**Example** `TomlBuild.formatKey "a.b" = "\"a.b\""`

### <a name="val-formatdottedkey"></a>`formatDottedKey`

```sml
val formatDottedKey : string list -> string
```

`formatDottedKey ks` joins key segments `ks` with `.` using [`formatKey`](#val-formatkey).

---

<sub>Generated by runedoc from lib/toml/toml\_build\_sig.sml; do not edit.</sub>
