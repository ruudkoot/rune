# signature INI_CURSOR

[INI](../README.md) &rsaquo; Data formats &rsaquo; **INI_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_cursor\_sig.sml](../../../../lib/ini/ini_cursor_sig.sml) |

## Synopsis

```sml
signature INI_CURSOR
structure IniCursor :> INI_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniCursor`](../str/IniCursor.md) |  | [lib/ini/ini\_cursor.sml](../../../../lib/ini/ini_cursor.sml) |

Pure functional Huet zipper over [`IniDoc.doc`](../sig/INI_DOC.md#type-doc).

Provides O(1) parent, child, and sibling navigation across root, sections,
and entries together with local lossless CST edits without mutable pointers,
mirroring `XmlCursor`, `YamlCursor`, `TomlCursor`, [`JsonCursor`](../../json/str/JsonCursor.md),
`MarkdownCursor`, and `Asn1Cursor`.

## Contents

[Focus inspection](#focus-inspection) &middot;
[O(1) navigation](#o1-navigation) &middot;
[Local lossless CST edits &amp; zip-back](#local-lossless-cst-edits--zip-back)

## Interface

<pre>
signature INI_CURSOR =
sig
  datatype <a href="#type-focus">focus</a> =
      <a href="#con-focusdoc">FocusDoc</a>
    | <a href="#con-focussection">FocusSection</a> of Ini.section_key
    | <a href="#con-focusentry">FocusEntry</a> of {
        <a href="#fld-focusentry.section">section</a> : Ini.section_key,
        <a href="#fld-focusentry.key">key</a> : string,
        <a href="#fld-focusentry.occurrence">occurrence</a> : int,
        <a href="#fld-focusentry.value">value</a> : string option
      }
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : IniDoc.doc -&gt; cursor
  val <a href="#val-currentfocus">currentFocus</a> : cursor -&gt; focus
  val <a href="#val-currentsection">currentSection</a> : cursor -&gt; Ini.section_key option
  val <a href="#val-currentkey">currentKey</a> : cursor -&gt; string option
  val <a href="#val-currentvalue">currentValue</a> : cursor -&gt; string option
  val <a href="#val-path">path</a> : cursor -&gt; IniPath.path
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-downsection">downSection</a> : cursor * Ini.section_key -&gt; cursor option
  val <a href="#val-downkey">downKey</a> : cursor * string -&gt; cursor option
  val <a href="#val-downkeyat">downKeyAt</a> : cursor * string * int -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-children">children</a> : cursor -&gt; cursor list
  val <a href="#val-replacevalue">replaceValue</a> : string -&gt; cursor -&gt; cursor
  val <a href="#val-modifyvalue">modifyValue</a> : (string -&gt; string) -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-insertafterentry">insertAfterEntry</a> : string * string -&gt; cursor -&gt; cursor
  val <a href="#val-insertbeforeentry">insertBeforeEntry</a> : string * string -&gt; cursor -&gt; cursor
  val <a href="#val-commentout">commentOut</a> : cursor -&gt; cursor
  val <a href="#val-setheadercomment">setHeaderComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-setinlinecomment">setInlineComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; IniDoc.doc
end
</pre>

### <a name="type-focus"></a>`focus`

```sml
datatype focus =
    FocusDoc
  | FocusSection of Ini.section_key
  | FocusEntry of {
      section : Ini.section_key,
      key : string,
      occurrence : int,
      value : string option
    }
```

What syntactic node a cursor is currently focused on. Pure `eqtype`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-focusdoc"></a>`FocusDoc` |  |  |
| <a name="con-focussection"></a>`FocusSection` | `Ini.section_key` |  |
| <a name="con-focusentry"></a>`FocusEntry` | `{ section : Ini.section_key, key : string, occurrence : int, value : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-focusentry.section"></a>`section` | `Ini.section_key` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-focusentry.key"></a>`key` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-focusentry.occurrence"></a>`occurrence` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-focusentry.value"></a>`value` | `string option` |  |

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on the document, a section, or an entry in [`IniDoc.doc`](../sig/INI_DOC.md#type-doc).

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : IniDoc.doc -> cursor
```

`fromDoc d` focuses on the document root of `d`.

**Example** `IniCursor.currentFocus (IniCursor.fromDoc (IniDoc.parse "[a]\nk=1\n")) = IniCursor.FocusDoc`

## Focus inspection

### <a name="val-currentfocus"></a>`currentFocus`

```sml
val currentFocus : cursor -> focus
```

`currentFocus c` describes the focused document, section, or entry.

### <a name="val-currentsection"></a>`currentSection`

```sml
val currentSection : cursor -> Ini.section_key option
```

`currentSection c` returns `SOME s` when focused on section `s` or an entry in `s`.

### <a name="val-currentkey"></a>`currentKey`

```sml
val currentKey : cursor -> string option
```

`currentKey c` returns `SOME k` when focused on an entry with key `k`.

### <a name="val-currentvalue"></a>`currentValue`

```sml
val currentValue : cursor -> string option
```

`currentValue c` returns `SOME v` when focused on a valued entry.

### <a name="val-path"></a>`path`

```sml
val path : cursor -> IniPath.path
```

`path c` returns the concrete [`IniPath.path`](../sig/INI_PATH.md#type-path) from root to `c`.

## O(1) navigation

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves up from entry -\> section -\> document, or `NONE` at root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves back to the document root.

### <a name="val-downsection"></a>`downSection`

```sml
val downSection : cursor * Ini.section_key -> cursor option
```

`downSection (c, s)` moves from document root to section `s`.

### <a name="val-downkey"></a>`downKey`

```sml
val downKey : cursor * string -> cursor option
```

`downKey (c, k)` moves from a section to the first occurrence of key `k`.

### <a name="val-downkeyat"></a>`downKeyAt`

```sml
val downKeyAt : cursor * string * int -> cursor option
```

`downKeyAt (c, k, idx)` moves from a section to occurrence `idx` of key `k`.

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first section (from doc) or first entry (from section).

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last section (from doc) or last entry (from section).

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the immediately following sibling section or entry.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the immediately preceding sibling section or entry.

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` lists cursors for every direct child of `c` in document order.

## Local lossless CST edits &amp; zip-back

### <a name="val-replacevalue"></a>`replaceValue`

```sml
val replaceValue : string -> cursor -> cursor
```

`replaceValue v c` updates the focused entry's value to `v` in place,
preserving delimiter, alignment, and inline comment.

### <a name="val-modifyvalue"></a>`modifyValue`

```sml
val modifyValue : (string -> string) -> cursor -> cursor
```

`modifyValue f c` applies `f` to the focused entry's string value.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused entry or section and focuses on its parent
(or `NONE` if deleting the document root).

### <a name="val-insertafterentry"></a>`insertAfterEntry`

```sml
val insertAfterEntry : string * string -> cursor -> cursor
```

`insertAfterEntry (k, v) c` inserts `k = v` immediately after the focused entry.

### <a name="val-insertbeforeentry"></a>`insertBeforeEntry`

```sml
val insertBeforeEntry : string * string -> cursor -> cursor
```

`insertBeforeEntry (k, v) c` inserts `k = v` immediately before the focused entry.

### <a name="val-commentout"></a>`commentOut`

```sml
val commentOut : cursor -> cursor
```

`commentOut c` comments out the focused entry in place.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : string option -> cursor -> cursor
```

`setHeaderComment opt c` sets or removes the header comment above `c`.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : string option -> cursor -> cursor
```

`setInlineComment opt c` sets or removes the inline comment on `c`.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> IniDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated lossless [`IniDoc.doc`](../sig/INI_DOC.md#type-doc).

---

<sub>Generated by runedoc from lib/ini/ini\_cursor\_sig.sml; do not edit.</sub>
