# signature REL_FMT

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_FMT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_fmt\_sig.sml](../../../../lib/relation/rel_fmt_sig.sml) |

## Synopsis

```sml
signature REL_FMT
structure RelFmt :> REL_FMT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelFmt`](../str/RelFmt.md) | Demand-loaded `Pretty.doc` Unicode and ASCII tabular rendering for [`Rel.t`](../sig/REL.md#type-t), [`Rel.ordered`](../sig/REL.md#type-ordered), and [`RelOltp.t`](../sig/REL_OLTP.md#type-t). | [lib/relation/rel\_fmt.sml](../../../../lib/relation/rel_fmt.sml) |

Demand-loaded [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) Unicode and ASCII tabular rendering for [`Rel.t`](../sig/REL.md#type-t),
[`Rel.ordered`](../sig/REL.md#type-ordered), and [`RelOltp.t`](../sig/REL_OLTP.md#type-t).

## Interface

<pre>
signature REL_FMT =
sig
  datatype <a href="#type-role">role</a> =
      <a href="#con-roleborder">RoleBorder</a>
    | <a href="#con-roleheader">RoleHeader</a>
    | <a href="#con-roletype">RoleType</a>
    | <a href="#con-rolenumber">RoleNumber</a>
    | <a href="#con-rolenull">RoleNull</a>
    | <a href="#con-roletext">RoleText</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.maxrows">maxRows</a> : int,
    <a href="#fld-options.maxcols">maxCols</a> : int,
    <a href="#fld-options.maxcellwidth">maxCellWidth</a> : int,
    <a href="#fld-options.ascii">ascii</a> : bool,
    <a href="#fld-options.showtypes">showTypes</a> : bool,
    <a href="#fld-options.showfds">showFds</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-todoc">toDoc</a> : options -&gt; Rel.t -&gt; role Pretty.doc
  val <a href="#val-tostring">toString</a> : Rel.t -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : options -&gt; Rel.t -&gt; string
  val <a href="#val-orderedtodoc">orderedToDoc</a> : options -&gt; Rel.ordered -&gt; role Pretty.doc
  val <a href="#val-orderedtostring">orderedToString</a> : Rel.ordered -&gt; string
  type <a href="#type-box_chars">box_chars</a> = {
    <a href="#fld-box_chars.tl">tl</a> : string, <a href="#fld-box_chars.tm">tm</a> : string, <a href="#fld-box_chars.tr">tr</a> : string,
    <a href="#fld-box_chars.ml">ml</a> : string, <a href="#fld-box_chars.mm">mm</a> : string, <a href="#fld-box_chars.mr">mr</a> : string,
    <a href="#fld-box_chars.bl">bl</a> : string, <a href="#fld-box_chars.bm">bm</a> : string, <a href="#fld-box_chars.br">br</a> : string,
    <a href="#fld-box_chars.hz">hz</a> : string, <a href="#fld-box_chars.vt">vt</a> : string
  }
  val <a href="#val-unicodebox">unicodeBox</a> : box_chars
  val <a href="#val-asciibox">asciiBox</a> : box_chars
  val <a href="#val-sanitizecell">sanitizeCell</a> : string -&gt; string
  val <a href="#val-truncatecell">truncateCell</a> : int * string -&gt; string * int
  val <a href="#val-repeatstr">repeatStr</a> : string * int -&gt; string
  val <a href="#val-padleft">padLeft</a> : string * int * int -&gt; string
  val <a href="#val-padright">padRight</a> : string * int * int -&gt; string
  val <a href="#val-padcenter">padCenter</a> : string * int * int -&gt; string
  val <a href="#val-oltptodoc">oltpToDoc</a> : options -&gt; RelOltp.t -&gt; role Pretty.doc
end
</pre>

### <a name="type-role"></a>`role`

```sml
datatype role =
    RoleBorder
  | RoleHeader
  | RoleType
  | RoleNumber
  | RoleNull
  | RoleText
```

Semantic style role attached to [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) annotations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-roleborder"></a>`RoleBorder` |  | Box-drawing borders and separators. |
| <a name="con-roleheader"></a>`RoleHeader` |  | Column names. |
| <a name="con-roletype"></a>`RoleType` |  | Column type tags and key/FD banner. |
| <a name="con-rolenumber"></a>`RoleNumber` |  | Right-aligned numeric values. |
| <a name="con-rolenull"></a>`RoleNull` |  | Faint missing/null markers. |
| <a name="con-roletext"></a>`RoleText` |  | Ordinary cell text. |

### <a name="type-options"></a>`options`

```sml
type options = {
  maxRows : int,
  maxCols : int,
  maxCellWidth : int,
  ascii : bool,
  showTypes : bool,
  showFds : bool
}
```

Table rendering budget and style options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.maxrows"></a>`maxRows` | `int` | Maximum rows displayed before eliding the middle with `...`. |
| <a name="fld-options.maxcols"></a>`maxCols` | `int` | Maximum columns displayed before eliding trailing columns. |
| <a name="fld-options.maxcellwidth"></a>`maxCellWidth` | `int` | Maximum display columns per cell before truncation. |
| <a name="fld-options.ascii"></a>`ascii` | `bool` | `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. |
| <a name="fld-options.showtypes"></a>`showTypes` | `bool` | Show column kind row under headers. |
| <a name="fld-options.showfds"></a>`showFds` | `bool` | Show candidate key / FD summary banner. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default formatting options (`maxRows = 20`, `maxCols = 12`, `maxCellWidth = 32`, Unicode borders).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : options -> Rel.t -> role Pretty.doc
```

`toDoc opts r` lays out `r` as an annotated `role Pretty.doc`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : Rel.t -> string
```

`toString r` renders `r` to a plain string using [`defaultOptions`](#val-defaultoptions).

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : options -> Rel.t -> string
```

`toStringWith opts r` renders `r` to a plain string under `opts`.

### <a name="val-orderedtodoc"></a>`orderedToDoc`

```sml
val orderedToDoc : options -> Rel.ordered -> role Pretty.doc
```

`orderedToDoc opts ord` lays out Tier-2 ordered sequence `ord` as a `role Pretty.doc`.

### <a name="val-orderedtostring"></a>`orderedToString`

```sml
val orderedToString : Rel.ordered -> string
```

`orderedToString ord` renders `ord` using [`defaultOptions`](#val-defaultoptions).

### <a name="type-box_chars"></a>`box_chars`

```sml
type box_chars = {
  tl : string, tm : string, tr : string,
  ml : string, mm : string, mr : string,
  bl : string, bm : string, br : string,
  hz : string, vt : string
}
```

Box-drawing character set for Unicode and ASCII table borders.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box_chars.tl"></a>`tl` | `string` |  |
| <a name="fld-box_chars.tm"></a>`tm` | `string` |  |
| <a name="fld-box_chars.tr"></a>`tr` | `string` |  |
| <a name="fld-box_chars.ml"></a>`ml` | `string` |  |
| <a name="fld-box_chars.mm"></a>`mm` | `string` |  |
| <a name="fld-box_chars.mr"></a>`mr` | `string` |  |
| <a name="fld-box_chars.bl"></a>`bl` | `string` |  |
| <a name="fld-box_chars.bm"></a>`bm` | `string` |  |
| <a name="fld-box_chars.br"></a>`br` | `string` |  |
| <a name="fld-box_chars.hz"></a>`hz` | `string` |  |
| <a name="fld-box_chars.vt"></a>`vt` | `string` |  |

### <a name="val-unicodebox"></a>`unicodeBox`

```sml
val unicodeBox : box_chars
```

Standard UTF-8 light box-drawing characters.

### <a name="val-asciibox"></a>`asciiBox`

```sml
val asciiBox : box_chars
```

7-bit ASCII box-drawing characters (`+-|`).

### <a name="val-sanitizecell"></a>`sanitizeCell`

```sml
val sanitizeCell : string -> string
```

`sanitizeCell s` escapes `\n`, `\r`, `\t` and replaces other ASCII control characters in `s` with spaces for single-line tabular display.

**Example** `RelFmt.sanitizeCell "a\tb\nc" = "a\\tb\\nc"`

### <a name="val-truncatecell"></a>`truncateCell`

```sml
val truncateCell : int * string -> string * int
```

`truncateCell (maxW, raw)` sanitizes `raw`, truncates to at most `maxW` display columns using [`DisplayWidth`](../../unicode/str/DisplayWidth.md), and returns `(text, colWidth)`.

**Example** `RelFmt.truncateCell (5, "abcdef") = ("ab...", 5)`

### <a name="val-repeatstr"></a>`repeatStr`

```sml
val repeatStr : string * int -> string
```

`repeatStr (unitStr, k)` repeats `unitStr` `k` times (`""` when `k <= 0`).

**Example** `RelFmt.repeatStr ("ab", 3) = "ababab"`

### <a name="val-padleft"></a>`padLeft`

```sml
val padLeft : string * int * int -> string
```

`padLeft (s, w, targetW)` left-pads `s` (whose display width is `w`) with spaces to `targetW` columns.

**Example** `RelFmt.padLeft ("42", 2, 5) = "   42"`

### <a name="val-padright"></a>`padRight`

```sml
val padRight : string * int * int -> string
```

`padRight (s, w, targetW)` right-pads `s` (whose display width is `w`) with spaces to `targetW` columns.

**Example** `RelFmt.padRight ("hi", 2, 5) = "hi   "`

### <a name="val-padcenter"></a>`padCenter`

```sml
val padCenter : string * int * int -> string
```

`padCenter (s, w, targetW)` center-pads `s` (whose display width is `w`) with spaces to `targetW` columns.

**Example** `RelFmt.padCenter ("hi", 2, 6) = "  hi  "`

### <a name="val-oltptodoc"></a>`oltpToDoc`

```sml
val oltpToDoc : options -> RelOltp.t -> role Pretty.doc
```

`oltpToDoc opts tbl` lays out persistent OLTP table `tbl` as a `role Pretty.doc`.

---

<sub>Generated by runedoc from lib/relation/rel\_fmt\_sig.sml; do not edit.</sub>
