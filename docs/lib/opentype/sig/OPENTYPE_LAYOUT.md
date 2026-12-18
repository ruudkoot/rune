# signature OPENTYPE_LAYOUT

[OpenType and TrueType Fonts](../README.md) &rsaquo; Graphics &rsaquo; **OPENTYPE_LAYOUT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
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
[Layout and variable-font queries](#layout-and-variable-font-queries) &middot;
[Low-level OpenType Layout subtable helpers](#low-level-opentype-layout-subtable-helpers)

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
  type <a href="#type-gdef_info">gdef_info</a>
  type <a href="#type-lookup_header">lookup_header</a> = {
    <a href="#fld-lookup_header.lookuptype">lookupType</a> : int,
    <a href="#fld-lookup_header.lookupflag">lookupFlag</a> : int,
    <a href="#fld-lookup_header.subtableoffsets">subtableOffsets</a> : int list,
    <a href="#fld-lookup_header.markfilteringset">markFilteringSet</a> : int option
  }
  type <a href="#type-value_record">value_record</a> = {
    <a href="#fld-value_record.xpos">xPos</a> : int,
    <a href="#fld-value_record.ypos">yPos</a> : int,
    <a href="#fld-value_record.xadv">xAdv</a> : int,
    <a href="#fld-value_record.yadv">yAdv</a> : int
  }
  val <a href="#val-kerningpair">kerningPair</a> : OpenType.font * int * int -&gt; int
  val <a href="#val-glyphclass">glyphClass</a> : OpenType.font * int -&gt; glyph_class
  val <a href="#val-featuretags">featureTags</a> : OpenType.font -&gt; {<a href="#fld-featuretags.gsub">gsub</a> : string list, <a href="#fld-featuretags.gpos">gpos</a> : string list}
  val <a href="#val-variationaxes">variationAxes</a> : OpenType.font -&gt; variation_axis list
  val <a href="#val-applysimplesubstitutions">applySimpleSubstitutions</a> : OpenType.font * string list * int list -&gt; int list
  val <a href="#val-applyglyphfeature">applyGlyphFeature</a> : OpenType.font * string list * string option * string * int * int -&gt; int
  val <a href="#val-opticalsizefromgpos">opticalSizeFromGpos</a> : OpenType.font -&gt; real option
  val <a href="#val-isfixedpitch">isFixedPitch</a> : OpenType.font -&gt; bool
  val <a href="#val-lookupcoverage">lookupCoverage</a> : Word8Vector.vector * int * int -&gt; int option
  val <a href="#val-lookupclassdef">lookupClassDef</a> : Word8Vector.vector * int * int -&gt; int
  val <a href="#val-readgdef">readGdef</a> : OpenType.font -&gt; gdef_info
  val <a href="#val-gdefglyphclass">gdefGlyphClass</a> : gdef_info * int -&gt; glyph_class
  val <a href="#val-gdefmarkattachclass">gdefMarkAttachClass</a> : gdef_info * int -&gt; int
  val <a href="#val-gdefinmarkglyphset">gdefInMarkGlyphSet</a> : gdef_info * int * int -&gt; bool
  val <a href="#val-collectactivelookups">collectActiveLookups</a> : Word8Vector.vector * string list * string option * (string * int) list -&gt; (int * int) list
  val <a href="#val-readlookupheader">readLookupHeader</a> : Word8Vector.vector * int * int -&gt; lookup_header option
  val <a href="#val-readextensionsubtable">readExtensionSubtable</a> : Word8Vector.vector * int -&gt; {<a href="#fld-readextensionsubtable.lookuptype">lookupType</a> : int, <a href="#fld-readextensionsubtable.subtableoffset">subtableOffset</a> : int} option
  val <a href="#val-valuerecordsize">valueRecordSize</a> : int -&gt; int
  val <a href="#val-readvaluerecord">readValueRecord</a> : Word8Vector.vector * int * int -&gt; value_record
  val <a href="#val-querypairpossubtable">queryPairPosSubtable</a> : Word8Vector.vector * int * int * int -&gt; {<a href="#fld-querypairpossubtable.value1">value1</a> : value_record, <a href="#fld-querypairpossubtable.value2">value2</a> : value_record, <a href="#fld-querypairpossubtable.hassecond">hasSecond</a> : bool} option
  val <a href="#val-querylegacykern">queryLegacyKern</a> : Word8Vector.vector * int * int -&gt; int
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

### <a name="type-gdef_info"></a>`gdef_info`

```sml
type gdef_info
```

Pre-parsed `GDEF` table state for glyph-class, mark-attachment, and mark-set queries.

### <a name="type-lookup_header"></a>`lookup_header`

```sml
type lookup_header = {
  lookupType : int,
  lookupFlag : int,
  subtableOffsets : int list,
  markFilteringSet : int option
}
```

Header of a `GSUB` or `GPOS` LookupList entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookup_header.lookuptype"></a>`lookupType` | `int` |  |
| <a name="fld-lookup_header.lookupflag"></a>`lookupFlag` | `int` |  |
| <a name="fld-lookup_header.subtableoffsets"></a>`subtableOffsets` | `int list` |  |
| <a name="fld-lookup_header.markfilteringset"></a>`markFilteringSet` | `int option` |  |

### <a name="type-value_record"></a>`value_record`

```sml
type value_record = {
  xPos : int,
  yPos : int,
  xAdv : int,
  yAdv : int
}
```

Decoded positioning adjustments from a `GPOS` ValueRecord in font units.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-value_record.xpos"></a>`xPos` | `int` |  |
| <a name="fld-value_record.ypos"></a>`yPos` | `int` |  |
| <a name="fld-value_record.xadv"></a>`xAdv` | `int` |  |
| <a name="fld-value_record.yadv"></a>`yAdv` | `int` |  |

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

### <a name="val-applyglyphfeature"></a>`applyGlyphFeature`

```sml
val applyGlyphFeature : OpenType.font * string list * string option * string * int * int -> int
```

`applyGlyphFeature (font, scriptTags, langTagOpt, featureTag, featureVal, gid)`
applies a `GSUB` lookup for one glyph under `featureTag`.

Applies `GSUB` Single (Type 1) and Alternate (Type 3) lookups.

### <a name="val-opticalsizefromgpos"></a>`opticalSizeFromGpos`

```sml
val opticalSizeFromGpos : OpenType.font -> real option
```

`opticalSizeFromGpos font` extracts the optical design size in points from the `GPOS` `'size'` feature, or `NONE`.

### <a name="val-isfixedpitch"></a>`isFixedPitch`

```sml
val isFixedPitch : OpenType.font -> bool
```

`isFixedPitch font` returns `true` when the `post` table marks `font` as fixed-pitch.

## Low-level OpenType Layout subtable helpers

### <a name="val-lookupcoverage"></a>`lookupCoverage`

```sml
val lookupCoverage : Word8Vector.vector * int * int -> int option
```

`lookupCoverage (tbl, covOff, gid)` looks up `gid` in a Format 1 or 2 `Coverage` table at `covOff`, returning its coverage index or `NONE`.

### <a name="val-lookupclassdef"></a>`lookupClassDef`

```sml
val lookupClassDef : Word8Vector.vector * int * int -> int
```

`lookupClassDef (tbl, cdOff, gid)` looks up `gid` in a Format 1 or 2 `ClassDef` table at `cdOff`, returning its class (`0` when unassigned).

### <a name="val-readgdef"></a>`readGdef`

```sml
val readGdef : OpenType.font -> gdef_info
```

`readGdef font` parses the `GDEF` table of `font` (or an empty descriptor when absent) for repeated queries.

### <a name="val-gdefglyphclass"></a>`gdefGlyphClass`

```sml
val gdefGlyphClass : gdef_info * int -> glyph_class
```

`gdefGlyphClass (gdef, gid)` returns the `GDEF` `GlyphClassDef` class of `gid`.

### <a name="val-gdefmarkattachclass"></a>`gdefMarkAttachClass`

```sml
val gdefMarkAttachClass : gdef_info * int -> int
```

`gdefMarkAttachClass (gdef, gid)` returns the `GDEF` `MarkAttachClassDef` value for `gid` (`0` when absent).

### <a name="val-gdefinmarkglyphset"></a>`gdefInMarkGlyphSet`

```sml
val gdefInMarkGlyphSet : gdef_info * int * int -> bool
```

`gdefInMarkGlyphSet (gdef, setIdx, gid)` returns `true` when `gid` is in `GDEF` `MarkGlyphSetsDef` set `setIdx`.

### <a name="val-collectactivelookups"></a>`collectActiveLookups`

```sml
val collectActiveLookups : Word8Vector.vector * string list * string option * (string * int) list -> (int * int) list
```

`collectActiveLookups (tbl, scriptTags, langTagOpt, features)` resolves sorted `(lookupIndex, featureArg)` pairs in `GSUB` or `GPOS` `LookupList` order.

### <a name="val-readlookupheader"></a>`readLookupHeader`

```sml
val readLookupHeader : Word8Vector.vector * int * int -> lookup_header option
```

`readLookupHeader (tbl, lookupListOff, lookupIndex)` decodes a `LookupList` entry header, or `NONE` if out of bounds.

### <a name="val-readextensionsubtable"></a>`readExtensionSubtable`

```sml
val readExtensionSubtable : Word8Vector.vector * int -> {lookupType : int, subtableOffset : int} option
```

`readExtensionSubtable (tbl, subtableOff)` decodes a `GSUB` Type 7 or `GPOS` Type 9 Extension subtable header with overflow-safe 32-bit bounds checking.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readextensionsubtable.lookuptype"></a>`lookupType` | `int` |  |
| <a name="fld-readextensionsubtable.subtableoffset"></a>`subtableOffset` | `int` |  |

### <a name="val-valuerecordsize"></a>`valueRecordSize`

```sml
val valueRecordSize : int -> int
```

`valueRecordSize valueFormat` returns the byte length of a `GPOS` `ValueRecord` with bitmask `valueFormat`.

### <a name="val-readvaluerecord"></a>`readValueRecord`

```sml
val readValueRecord : Word8Vector.vector * int * int -> value_record
```

`readValueRecord (tbl, off, valueFormat)` decodes `xPos`, `yPos`, `xAdv`, `yAdv` from a `GPOS` `ValueRecord`.

### <a name="val-querypairpossubtable"></a>`queryPairPosSubtable`

```sml
val queryPairPosSubtable : Word8Vector.vector * int * int * int -> {value1 : value_record, value2 : value_record, hasSecond : bool} option
```

`queryPairPosSubtable (tbl, subtableOff, leftGid, rightGid)` evaluates a `GPOS` PairPos Format 1 or 2 subtable for `(leftGid, rightGid)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querypairpossubtable.value1"></a>`value1` | `value_record` |  |
| <a name="fld-querypairpossubtable.value2"></a>`value2` | `value_record` |  |
| <a name="fld-querypairpossubtable.hassecond"></a>`hasSecond` | `bool` |  |

### <a name="val-querylegacykern"></a>`queryLegacyKern`

```sml
val queryLegacyKern : Word8Vector.vector * int * int -> int
```

`queryLegacyKern (kernTbl, leftGid, rightGid)` evaluates Microsoft v0 and Apple AAT v1 `kern` Format 0 subtables for `(leftGid, rightGid)`.

---

<sub>Generated by runedoc from lib/opentype/opentype\_layout\_sig.sml; do not edit.</sub>
