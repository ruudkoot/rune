# signature OPENTYPE_LAYOUT

[OpenType and TrueType Fonts](../README.md) &rsaquo; Graphics &rsaquo; **OPENTYPE_LAYOUT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/opentype/opentype\_layout\_sig.sml](../../../../lib/opentype/opentype_layout_sig.sml) |

## Synopsis

```sml
signature OPENTYPE_LAYOUT
structure OpenTypeLayout :> OPENTYPE_LAYOUT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpenTypeLayout`](../str/OpenTypeLayout.md) |  | [lib/opentype/opentype\_layout.sml](../../../../lib/opentype/opentype_layout.sml) |

OpenType kern, GDEF, GSUB, GPOS kerning and substitution queries and fvar
variable-font axis inspection.

## Contents

[Types](#types) &middot;
[Layout and variable-font queries](#layout-and-variable-font-queries)

## Interface

<pre>
signature OPENTYPE_LAYOUT =
sig
  datatype <a href="#type-glyph_class">glyph_class</a> =
      <a href="#con-classunassigned">ClassUnassigned</a>
    | <a href="#con-classbase">ClassBase</a>
    | <a href="#con-classligature">ClassLigature</a>
    | <a href="#con-classmark">ClassMark</a>
    | <a href="#con-classcomponent">ClassComponent</a>
  type <a href="#type-variation_axis">variation_axis</a> = {
    <a href="#fld-variation_axis.tag">tag</a> : string,
    <a href="#fld-variation_axis.minvalue">minValue</a> : real,
    <a href="#fld-variation_axis.defaultvalue">defaultValue</a> : real,
    <a href="#fld-variation_axis.maxvalue">maxValue</a> : real,
    <a href="#fld-variation_axis.nameid">nameId</a> : int
  }
  val <a href="#val-kerningpair">kerningPair</a> : OpenType.font * int * int -&gt; int
  val <a href="#val-glyphclass">glyphClass</a> : OpenType.font * int -&gt; glyph_class
  val <a href="#val-featuretags">featureTags</a> : OpenType.font -&gt; {<a href="#fld-featuretags.gsub">gsub</a> : string list, <a href="#fld-featuretags.gpos">gpos</a> : string list}
  val <a href="#val-variationaxes">variationAxes</a> : OpenType.font -&gt; variation_axis list
  val <a href="#val-applysimplesubstitutions">applySimpleSubstitutions</a> : OpenType.font * string list * int list -&gt; int list
end
</pre>

## Types

### <a name="type-glyph_class"></a>`glyph_class`

```sml
datatype glyph_class =
    ClassUnassigned
  | ClassBase
  | ClassLigature
  | ClassMark
  | ClassComponent
```

Glyph classification from the OpenType `GDEF` GlyphClassDef table.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classunassigned"></a>`ClassUnassigned` |  | Glyph has no assigned `GDEF` class (class 0 or table absent). |
| <a name="con-classbase"></a>`ClassBase` |  | Single character spacing glyph (class 1). |
| <a name="con-classligature"></a>`ClassLigature` |  | Multiple character ligature glyph (class 2). |
| <a name="con-classmark"></a>`ClassMark` |  | Non-spacing combining mark glyph (class 3). |
| <a name="con-classcomponent"></a>`ClassComponent` |  | Part of a single character or ligature component (class 4). |

### <a name="type-variation_axis"></a>`variation_axis`

```sml
type variation_axis = {
  tag : string,
  minValue : real,
  defaultValue : real,
  maxValue : real,
  nameId : int
}
```

A single design-variation axis from the `fvar` table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-variation_axis.tag"></a>`tag` | `string` |  |
| <a name="fld-variation_axis.minvalue"></a>`minValue` | `real` |  |
| <a name="fld-variation_axis.defaultvalue"></a>`defaultValue` | `real` |  |
| <a name="fld-variation_axis.maxvalue"></a>`maxValue` | `real` |  |
| <a name="fld-variation_axis.nameid"></a>`nameId` | `int` |  |

## Layout and variable-font queries

### <a name="val-kerningpair"></a>`kerningPair`

```sml
val kerningPair : OpenType.font * int * int -> int
```

`kerningPair (font, leftGid, rightGid)` returns the horizontal kerning adjustment in font units.

Queries `GPOS` `kern` PairPos Format 1 and Format 2 lookups (including Extension Type 9),
falling back to the legacy `kern` Format 0 table when no `GPOS` `kern` lookup exists.

**Example** `let val f = OpenTypeOutline.createTrueType {familyName = "K", styleName = "Regular", postScriptName = "K-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = []} in kerningPair (f, 0, 0) = 0 end`

### <a name="val-glyphclass"></a>`glyphClass`

```sml
val glyphClass : OpenType.font * int -> glyph_class
```

`glyphClass (font, gid)` returns the `GDEF` glyph class of `gid`, or [`ClassUnassigned`](#con-classunassigned) if absent.

**Example** `let val f = OpenTypeOutline.createTrueType {familyName = "G", styleName = "Regular", postScriptName = "G-Regular", unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = []} in glyphClass (f, 0) = ClassUnassigned end`

### <a name="val-featuretags"></a>`featureTags`

```sml
val featureTags : OpenType.font -> {gsub : string list, gpos : string list}
```

`featureTags font` returns the sorted, deduplicated 4-byte feature tags in `GSUB` and `GPOS`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-featuretags.gsub"></a>`gsub` | `string list` |  |
| <a name="fld-featuretags.gpos"></a>`gpos` | `string list` |  |

### <a name="val-variationaxes"></a>`variationAxes`

```sml
val variationAxes : OpenType.font -> variation_axis list
```

`variationAxes font` returns all design-variation axes declared in the `fvar` table, or `[]` if absent.

### <a name="val-applysimplesubstitutions"></a>`applySimpleSubstitutions`

```sml
val applySimpleSubstitutions : OpenType.font * string list * int list -> int list
```

`applySimpleSubstitutions (font, features, gids)` applies `GSUB` Single, Multiple, and Ligature lookups for `features`.

Supports `GSUB` Lookup Types 1, 2, and 4 as well as Lookup Type 7 Extension wrappers in LookupList order.

---

<sub>Generated by runedoc from lib/opentype/opentype\_layout\_sig.sml; do not edit.</sub>
