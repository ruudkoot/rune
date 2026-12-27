# signature CHEM_CIF

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_CIF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_cif\_sig.sml](../../../../lib/chem/io/chem_cif_sig.sml) |

## Synopsis

```sml
signature CHEM_CIF
structure ChemCif :> CHEM_CIF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemCif`](../str/ChemCif.md) | Unified STAR / CIF 1.1 and CIF 2.0 parser and serializer. | [lib/chem/io/chem\_cif.sml](../../../../lib/chem/io/chem_cif.sml) |

Unified STAR / CIF 1.1 and CIF 2.0 parser, AST, emitter, and typed lookup
helpers with pre-allocation resource limits.

## Interface

<pre>
signature CHEM_CIF =
sig
  datatype <a href="#type-value">value</a> =
      <a href="#con-vunknown">VUnknown</a>
    | <a href="#con-vinapplicable">VInapplicable</a>
    | <a href="#con-vscalar">VScalar</a> of string
    | <a href="#con-vlist">VList</a> of value list
    | <a href="#con-vtable">VTable</a> of (string * value) list
  type <a href="#type-loop_table">loop_table</a> = {
    <a href="#fld-loop_table.tags">tags</a> : string list,
    <a href="#fld-loop_table.rows">rows</a> : value list list
  }
  datatype <a href="#type-item">item</a> =
      <a href="#con-tagitem">TagItem</a> of string * value
    | <a href="#con-loopitem">LoopItem</a> of loop_table
  type <a href="#type-save_frame">save_frame</a> = {
    <a href="#fld-save_frame.name">name</a> : string,
    <a href="#fld-save_frame.items">items</a> : item list
  }
  type <a href="#type-block">block</a> = {
    <a href="#fld-block.name">name</a> : string,
    <a href="#fld-block.items">items</a> : item list,
    <a href="#fld-block.saveframes">saveFrames</a> : save_frame list
  }
  type <a href="#type-cif_doc">cif_doc</a> = {
    <a href="#fld-cif_doc.version">version</a> : string,
    <a href="#fld-cif_doc.blocks">blocks</a> : block list
  }
  val <a href="#val-parse">parse</a> : string -&gt; cif_doc
  val <a href="#val-parsewith">parseWith</a> : ChemLimits.limits -&gt; string -&gt; cif_doc
  val <a href="#val-tostring">toString</a> : cif_doc -&gt; string
  val <a href="#val-findblock">findBlock</a> : cif_doc * string -&gt; block option
  val <a href="#val-gettag">getTag</a> : block * string -&gt; value option
  val <a href="#val-getstring">getString</a> : block * string -&gt; string option
  val <a href="#val-getreal">getReal</a> : block * string -&gt; real option
  val <a href="#val-getint">getInt</a> : block * string -&gt; int option
  val <a href="#val-findloop">findLoop</a> : block * string -&gt; loop_table option
  val <a href="#val-loopcolumnindex">loopColumnIndex</a> : loop_table * string -&gt; int option
  val <a href="#val-valuetostring">valueToString</a> : value -&gt; string option
  val <a href="#val-valuetoreal">valueToReal</a> : value -&gt; real option
  val <a href="#val-valuetoint">valueToInt</a> : value -&gt; int option
end
</pre>

### <a name="type-value"></a>`value`

```sml
datatype value =
    VUnknown
  | VInapplicable
  | VScalar of string
  | VList of value list
  | VTable of (string * value) list
```

A CIF 1.1 or CIF 2.0 data value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vunknown"></a>`VUnknown` |  | Unquoted `?`, meaning unknown value. |
| <a name="con-vinapplicable"></a>`VInapplicable` |  | Unquoted `.`, meaning inapplicable value. |
| <a name="con-vscalar"></a>`VScalar` | `string` | Scalar string, number, quoted text, or semicolon block. |
| <a name="con-vlist"></a>`VList` | `value list` | CIF 2.0 `[...]` sequence value. |
| <a name="con-vtable"></a>`VTable` | `(string * value) list` | CIF 2.0 `{...}` key-value table. |

### <a name="type-loop_table"></a>`loop_table`

```sml
type loop_table = {
  tags : string list,
  rows : value list list
}
```

Tabular `loop_` block storing column tag names and row values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loop_table.tags"></a>`tags` | `string list` |  |
| <a name="fld-loop_table.rows"></a>`rows` | `value list list` |  |

### <a name="type-item"></a>`item`

```sml
datatype item =
    TagItem of string * value
  | LoopItem of loop_table
```

A single tag-value pair or `loop_` table inside a data block or save frame.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tagitem"></a>`TagItem` | `string * value` |  |
| <a name="con-loopitem"></a>`LoopItem` | `loop_table` |  |

### <a name="type-save_frame"></a>`save_frame`

```sml
type save_frame = {
  name : string,
  items : item list
}
```

A named `save_<name> ... save_` frame nested inside a data block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-save_frame.name"></a>`name` | `string` |  |
| <a name="fld-save_frame.items"></a>`items` | `item list` |  |

### <a name="type-block"></a>`block`

```sml
type block = {
  name : string,
  items : item list,
  saveFrames : save_frame list
}
```

A `data_<name>` block holding top-level items and save frames.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-block.name"></a>`name` | `string` |  |
| <a name="fld-block.items"></a>`items` | `item list` |  |
| <a name="fld-block.saveframes"></a>`saveFrames` | `save_frame list` |  |

### <a name="type-cif_doc"></a>`cif_doc`

```sml
type cif_doc = {
  version : string,
  blocks : block list
}
```

A parsed CIF document with detected version (`"1.1"` or `"2.0"`) and data blocks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cif_doc.version"></a>`version` | `string` |  |
| <a name="fld-cif_doc.blocks"></a>`blocks` | `block list` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> cif_doc
```

`parse s` parses a CIF 1.1 or CIF 2.0 document `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, structural, or resource-limit violations.

**Example** `List.length (#blocks (parse "data_demo\n_cell.length_a 5.43\n")) = 1`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : ChemLimits.limits -> string -> cif_doc
```

`parseWith lim s` parses a CIF 1.1 or CIF 2.0 document `s` enforcing limits `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, structural, or exceeded `lim`.

**Example** `#version (parseWith ChemLimits.strict "#\\#CIF_2.0\ndata_x\n_a [1 2]\n") = "2.0"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : cif_doc -> string
```

`toString doc` formats `doc` as valid CIF 1.1 or CIF 2.0 text with proper quoting.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) if a [`loop_table`](#type-loop_table) has inconsistent row widths or empty tags.

**Example** `case getString (hd (#blocks (parse (toString (parse "data_a\n_x 'hi there'\n")))), "_x") of SOME "hi there" => true | _ => false`

### <a name="val-findblock"></a>`findBlock`

```sml
val findBlock : cif_doc * string -> block option
```

`findBlock (doc, name)` returns the first block in `doc` matching `name` case-insensitively.

**Example** `Option.isSome (findBlock (parse "data_1CRN\n_a 1\n", "1crn"))`

### <a name="val-gettag"></a>`getTag`

```sml
val getTag : block * string -> value option
```

`getTag (blk, tag)` looks up [`TagItem`](#con-tagitem) matching `tag` case-insensitively in `blk`.

**Example** `getTag (hd (#blocks (parse "data_x\n_Cell.Length_A 10.0\n")), "_cell.length_a") = SOME (VScalar "10.0")`

### <a name="val-getstring"></a>`getString`

```sml
val getString : block * string -> string option
```

`getString (blk, tag)` looks up `tag` in `blk` and extracts a scalar string if applicable.

**Example** `getString (hd (#blocks (parse "data_x\n_title 'hello'\n")), "_title") = SOME "hello"`

### <a name="val-getreal"></a>`getReal`

```sml
val getReal : block * string -> real option
```

`getReal (blk, tag)` looks up `tag` in `blk` and parses a real, stripping any `(su)` suffix.

**Example** `case getReal (hd (#blocks (parse "data_x\n_a 5.4307(2)\n")), "_a") of SOME r => Real.abs (r - 5.4307) < 1e~6 | NONE => false`

### <a name="val-getint"></a>`getInt`

```sml
val getInt : block * string -> int option
```

`getInt (blk, tag)` looks up `tag` in `blk` and parses a 31-bit-safe integer if valid.

**Example** `getInt (hd (#blocks (parse "data_x\n_z 4\n")), "_z") = SOME 4`

### <a name="val-findloop"></a>`findLoop`

```sml
val findLoop : block * string -> loop_table option
```

`findLoop (blk, tagOrPrefix)` finds the first `loop_` in `blk` matching `tagOrPrefix` case-insensitively.

Matches exact tag names first, then falls back to tag-prefix matching.

**Example** `Option.isSome (findLoop (hd (#blocks (parse "data_x\nloop_\n_atom_site.id\n_atom_site.label\n1 CA\n")), "_atom_site."))`

### <a name="val-loopcolumnindex"></a>`loopColumnIndex`

```sml
val loopColumnIndex : loop_table * string -> int option
```

`loopColumnIndex (tbl, tag)` returns the 0-based column index of `tag` in `tbl`, ignoring case.

**Example** `case findLoop (hd (#blocks (parse "data_x\nloop_\n_a\n_b\n1 2\n")), "_a") of SOME t => loopColumnIndex (t, "_B") = SOME 1 | NONE => false`

### <a name="val-valuetostring"></a>`valueToString`

```sml
val valueToString : value -> string option
```

`valueToString v` extracts the string from [`VScalar`](#con-vscalar), returning `NONE` for `?`, `.`, lists, or tables.

**Example** `valueToString VUnknown = NONE andalso valueToString (VScalar "abc") = SOME "abc"`

### <a name="val-valuetoreal"></a>`valueToReal`

```sml
val valueToReal : value -> real option
```

`valueToReal v` parses a [`VScalar`](#con-vscalar) real number, stripping standard uncertainty `(digits)`.

**Example** `case valueToReal (VScalar "5.4307(2)") of SOME r => Real.abs (r - 5.4307) < 1e~6 | NONE => false`

### <a name="val-valuetoint"></a>`valueToInt`

```sml
val valueToInt : value -> int option
```

`valueToInt v` parses a [`VScalar`](#con-vscalar) integer, returning `NONE` on non-integers or overflow.

**Example** `valueToInt (VScalar "-42") = SOME ~42 andalso valueToInt VInapplicable = NONE`

## See also

`CHEM_ERROR`, `CHEM_LIMITS`

---

<sub>Generated by runedoc from lib/chem/io/chem\_cif\_sig.sml; do not edit.</sub>
