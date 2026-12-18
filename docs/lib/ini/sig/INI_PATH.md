# signature INI_PATH

[INI](../README.md) &rsaquo; Data formats &rsaquo; **INI_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_path\_sig.sml](../../../../lib/ini/ini_path_sig.sml) |

## Synopsis

```sml
signature INI_PATH
structure IniPath :> INI_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniPath`](../str/IniPath.md) |  | [lib/ini/ini\_path.sml](../../../../lib/ini/ini_path.sml) |

Structured path expressions for addressing root keys, sections, Git
subsections, keys, and multi-valued entry occurrences in INI documents,
with RFC 6901 JSON Pointer interoperability.

## Interface

<pre>
signature INI_PATH =
sig
  datatype <a href="#type-target">target</a> =
      <a href="#con-docroot">DocRoot</a>
    | <a href="#con-sectiontarget">SectionTarget</a> of Ini.section_key
    | <a href="#con-keytarget">KeyTarget</a> of Ini.section_key * string
    | <a href="#con-indextarget">IndexTarget</a> of Ini.section_key * string * int
  type <a href="#type-path">path</a>
  val <a href="#val-root">root</a> : path
  val <a href="#val-section">section</a> : Ini.section_key -&gt; path
  val <a href="#val-key">key</a> : Ini.section_key * string -&gt; path
  val <a href="#val-index">index</a> : Ini.section_key * string * int -&gt; path
  val <a href="#val-targetof">targetOf</a> : path -&gt; target
  val <a href="#val-equal">equal</a> : path * path -&gt; bool
  val <a href="#val-parse">parse</a> : string -&gt; path
  val <a href="#val-tostring">toString</a> : path -&gt; string
  val <a href="#val-parsejsonpointer">parseJsonPointer</a> : string -&gt; path
  val <a href="#val-tojsonpointer">toJsonPointer</a> : path -&gt; string
  val <a href="#val-get">get</a> : path * Ini.document -&gt; string option
  val <a href="#val-getall">getAll</a> : path * Ini.document -&gt; string list
  val <a href="#val-exists">exists</a> : path * Ini.document -&gt; bool
end
</pre>

### <a name="type-target"></a>`target`

```sml
datatype target =
    DocRoot
  | SectionTarget of Ini.section_key
  | KeyTarget of Ini.section_key * string
  | IndexTarget of Ini.section_key * string * int
```

A concrete or indexed target inside an INI document. Pure `eqtype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-docroot"></a>`DocRoot` |  |  |
| <a name="con-sectiontarget"></a>`SectionTarget` | `Ini.section_key` |  |
| <a name="con-keytarget"></a>`KeyTarget` | `Ini.section_key * string` |  |
| <a name="con-indextarget"></a>`IndexTarget` | `Ini.section_key * string * int` |  |

### <a name="type-path"></a>`path`

```sml
type path
```

A compiled INI path. Pure `eqtype`.

### <a name="val-root"></a>`root`

```sml
val root : path
```

The document root path (`""`).

### <a name="val-section"></a>`section`

```sml
val section : Ini.section_key -> path
```

`section s` targets section `s`.

### <a name="val-key"></a>`key`

```sml
val key : Ini.section_key * string -> path
```

`key (s, k)` targets key `k` in section `s`.

### <a name="val-index"></a>`index`

```sml
val index : Ini.section_key * string * int -> path
```

`index (s, k, i)` targets occurrence `i` (0-based, or negative from end)
of multi-valued key `k` in section `s`.

### <a name="val-targetof"></a>`targetOf`

```sml
val targetOf : path -> target
```

`targetOf p` exposes the structured [`target`](#type-target) of `p`.

### <a name="val-equal"></a>`equal`

```sml
val equal : path * path -> bool
```

`equal (a, b)` tests structural path equality.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> path
```

`parse s` parses a native INI path string into a compiled [`path`](#type-path).

Accepts `""` ([`DocRoot`](#con-docroot)), `"[db]"` / `"db"` (section),
`"[remote \"origin\"]"` (Git subsection), `".root_key"` (root key),
`"db.host"` (section key), and `"remote.\"origin\".fetch[0]"` (indexed
multi-value).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`Path`) on malformed path syntax.

**Example** `IniPath.toString (IniPath.parse "db.host") = "db.host"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : path -> string
```

`toString p` renders `p` in canonical INI path syntax.

### <a name="val-parsejsonpointer"></a>`parseJsonPointer`

```sml
val parseJsonPointer : string -> path
```

`parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/db"`,
`"/db/host"`, `"/remote.origin/fetch/0"`, `"//root_key"`).

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`Path`) on malformed JSON Pointer.

### <a name="val-tojsonpointer"></a>`toJsonPointer`

```sml
val toJsonPointer : path -> string
```

`toJsonPointer p` renders `p` as an RFC 6901 JSON Pointer.

### <a name="val-get"></a>`get`

```sml
val get : path * Ini.document -> string option
```

`get (p, d)` evaluates `p` against `d`, returning the targeted string value
(or `NONE` if `p` points to a section/root or is absent).

### <a name="val-getall"></a>`getAll`

```sml
val getAll : path * Ini.document -> string list
```

`getAll (p, d)` returns all string values matched by `p` in `d`.

### <a name="val-exists"></a>`exists`

```sml
val exists : path * Ini.document -> bool
```

`exists (p, d)` is `true` iff `p` resolves to an existing section, key, or
occurrence in `d`.

---

<sub>Generated by runedoc from lib/ini/ini\_path\_sig.sml; do not edit.</sub>
