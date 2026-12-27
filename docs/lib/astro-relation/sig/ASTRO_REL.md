# signature ASTRO_REL

[Relational bridges for astronomy](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/astro/relation/astro\_rel\_sig.sml](../../../../lib/astro/relation/astro_rel_sig.sml) |

## Synopsis

```sml
signature ASTRO_REL
structure AstroRel :> ASTRO_REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroRel`](../str/AstroRel.md) | Bidirectional relational DataFrame bridge between `lib/astro` catalogs (`FitsTable.t`, `AstroVo.votable_table`, `AstroPhot.source`) and `lib/relation` (`Rel.t`), plus spherical spatial catalog cross-match joins. | [lib/astro/relation/astro\_rel.sml](../../../../lib/astro/relation/astro_rel.sml) |

Bidirectional relational DataFrame bridge between `lib/astro` catalogs
([`FitsTable.t`](../../astro-io/sig/FITS_TABLE.md#type-t), [`AstroVo.votable_table`](../../astro-io/sig/ASTRO_VO.md#type-votable_table), [`AstroPhot.source`](../../astro/sig/ASTRO_PHOT.md#type-source)) and
`lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t)), plus spherical spatial catalog cross-match joins.

## Contents

[FITS &amp; VOTable \<-\> \`Rel.t\` Conversions](#fits--votable---relt-conversions) &middot;
[Photometry Catalogs &amp; Spherical Cross-Match Joins](#photometry-catalogs--spherical-cross-match-joins)

## Interface

<pre>
signature ASTRO_REL =
sig
  val <a href="#val-fitstabletorel">fitsTableToRel</a> : FitsTable.t -&gt; Rel.t
  val <a href="#val-reltofitstable">relToFitsTable</a> : Rel.t -&gt; FitsTable.t
  val <a href="#val-votabletorel">votableToRel</a> : AstroVo.votable_table -&gt; Rel.t
  val <a href="#val-reltovotable">relToVotable</a> : {
    <a href="#fld-reltovotable.name">name</a> : string option,
    <a href="#fld-reltovotable.coosys">coosys</a> : AstroVo.votable_coosys list,
    <a href="#fld-reltovotable.rel">rel</a> : Rel.t
  } -&gt; AstroVo.votable_table
  val <a href="#val-sourcestorel">sourcesToRel</a> : AstroPhot.source vector -&gt; Rel.t
  val <a href="#val-skyjoin">skyJoin</a> : {
    <a href="#fld-skyjoin.left">left</a> : Rel.t,
    <a href="#fld-skyjoin.right">right</a> : Rel.t,
    <a href="#fld-skyjoin.leftra">leftRa</a> : real RelCol.col,
    <a href="#fld-skyjoin.leftdec">leftDec</a> : real RelCol.col,
    <a href="#fld-skyjoin.rightra">rightRa</a> : real RelCol.col,
    <a href="#fld-skyjoin.rightdec">rightDec</a> : real RelCol.col,
    <a href="#fld-skyjoin.maxsep">maxSep</a> : AstroConst.angle,
    <a href="#fld-skyjoin.sepcol">sepCol</a> : real RelCol.col
  } -&gt; Rel.t
end
</pre>

## FITS &amp; VOTable \<-\> \`Rel.t\` Conversions

### <a name="val-fitstabletorel"></a>`fitsTableToRel`

```sml
val fitsTableToRel : FitsTable.t -> Rel.t
```

`fitsTableToRel tbl` converts scalar and 1D-string columns of `tbl` into an unboxed columnar [`Rel.t`](../../relation/sig/REL.md#type-t) preserving `TNULLn`/`NaN` nulls.

### <a name="val-reltofitstable"></a>`relToFitsTable`

```sml
val relToFitsTable : Rel.t -> FitsTable.t
```

`relToFitsTable r` encodes a materialized [`Rel.t`](../../relation/sig/REL.md#type-t) into a FITS `BINTABLE`\-ready [`FitsTable.t`](../../astro-io/sig/FITS_TABLE.md#type-t).

### <a name="val-votabletorel"></a>`votableToRel`

```sml
val votableToRel : AstroVo.votable_table -> Rel.t
```

`votableToRel vt` converts an IVOA [`AstroVo.votable_table`](../../astro-io/sig/ASTRO_VO.md#type-votable_table) into a [`Rel.t`](../../relation/sig/REL.md#type-t).

### <a name="val-reltovotable"></a>`relToVotable`

```sml
val relToVotable : {
  name : string option,
  coosys : AstroVo.votable_coosys list,
  rel : Rel.t
} -> AstroVo.votable_table
```

`relToVotable {name, coosys, rel}` converts a [`Rel.t`](../../relation/sig/REL.md#type-t) into an IVOA [`AstroVo.votable_table`](../../astro-io/sig/ASTRO_VO.md#type-votable_table).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reltovotable.name"></a>`name` | `string option` |  |
| <a name="fld-reltovotable.coosys"></a>`coosys` | `AstroVo.votable_coosys list` |  |
| <a name="fld-reltovotable.rel"></a>`rel` | `Rel.t` |  |

## Photometry Catalogs &amp; Spherical Cross-Match Joins

### <a name="val-sourcestorel"></a>`sourcesToRel`

```sml
val sourcesToRel : AstroPhot.source vector -> Rel.t
```

`sourcesToRel srcs` exports `AstroPhot.source vector` detections into a typed [`Rel.t`](../../relation/sig/REL.md#type-t).

Columns emitted are `id`, `x`, `y`, `flux`, `peak`, `fwhm`, `a`, `b`, `theta`, `kron_r`, `sharpness`, `roundness`, `npix`, and `flags`.

### <a name="val-skyjoin"></a>`skyJoin`

```sml
val skyJoin : {
  left : Rel.t,
  right : Rel.t,
  leftRa : real RelCol.col,
  leftDec : real RelCol.col,
  rightRa : real RelCol.col,
  rightDec : real RelCol.col,
  maxSep : AstroConst.angle,
  sepCol : real RelCol.col
} -> Rel.t
```

`skyJoin {left, right, leftRa, leftDec, rightRa, rightDec, maxSep, sepCol}` performs an angular cross-match inner join between two [`Rel.t`](../../relation/sig/REL.md#type-t) sky catalogs.

Coordinates in `leftRa`/`leftDec` and `rightRa`/`rightDec` are in degrees and indexed via [`AstroVo`](../../astro-io/str/AstroVo.md) spherical KD-trees within `maxSep`, appending match separation in arcseconds as `sepCol`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skyjoin.left"></a>`left` | `Rel.t` |  |
| <a name="fld-skyjoin.right"></a>`right` | `Rel.t` |  |
| <a name="fld-skyjoin.leftra"></a>`leftRa` | `real RelCol.col` |  |
| <a name="fld-skyjoin.leftdec"></a>`leftDec` | `real RelCol.col` |  |
| <a name="fld-skyjoin.rightra"></a>`rightRa` | `real RelCol.col` |  |
| <a name="fld-skyjoin.rightdec"></a>`rightDec` | `real RelCol.col` |  |
| <a name="fld-skyjoin.maxsep"></a>`maxSep` | `AstroConst.angle` |  |
| <a name="fld-skyjoin.sepcol"></a>`sepCol` | `real RelCol.col` |  |

---

<sub>Generated by runedoc from lib/astro/relation/astro\_rel\_sig.sml; do not edit.</sub>
