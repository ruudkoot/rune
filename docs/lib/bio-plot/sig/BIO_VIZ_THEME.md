# signature BIO_VIZ_THEME

[Bio Visualization and Plotting](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_VIZ_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/bio/plot/bio\_viz\_theme\_sig.sml](../../../../lib/bio/plot/bio_viz_theme_sig.sml) |

## Synopsis

```sml
signature BIO_VIZ_THEME
structure BioVizTheme :> BIO_VIZ_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioVizTheme`](../str/BioVizTheme.md) |  | [lib/bio/plot/bio\_viz\_theme.sml](../../../../lib/bio/plot/bio_viz_theme.sml) |

Colorblind-safe bioinformatics palettes and visual themes for nucleotides,
amino acids, Phred qualities, gene features, and phylogenetic clades.

## Contents

[Types](#types) &middot;
[Presets](#presets)

## Interface

<pre>
signature BIO_VIZ_THEME =
sig
  datatype <a href="#type-protein_palette">protein_palette</a> =
      <a href="#con-clustalx">ClustalX</a>
    | <a href="#con-rasmol">RasMol</a>
    | <a href="#con-hydrophobicity">Hydrophobicity</a>
    | <a href="#con-zappo">Zappo</a>
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.base">base</a> : VizTheme.t,
    <a href="#fld-t.nucleotidecolor">nucleotideColor</a> : char -&gt; Color.t,
    <a href="#fld-t.proteincolor">proteinColor</a> : protein_palette -&gt; char -&gt; Color.t,
    <a href="#fld-t.qualcolor">qualColor</a> : int -&gt; Color.t,
    <a href="#fld-t.exonfill">exonFill</a> : Color.t,
    <a href="#fld-t.cdsfill">cdsFill</a> : Color.t,
    <a href="#fld-t.utrfill">utrFill</a> : Color.t,
    <a href="#fld-t.intronstroke">intronStroke</a> : Color.t,
    <a href="#fld-t.plusstrandfill">plusStrandFill</a> : Color.t,
    <a href="#fld-t.minusstrandfill">minusStrandFill</a> : Color.t,
    <a href="#fld-t.mismatchfill">mismatchFill</a> : Color.t,
    <a href="#fld-t.indelstroke">indelStroke</a> : Color.t,
    <a href="#fld-t.branchstroke">branchStroke</a> : Color.t,
    <a href="#fld-t.cladepalette">cladePalette</a> : Color.t vector
  }
  val <a href="#val-publication">publication</a> : t
  val <a href="#val-dark">dark</a> : t
  val <a href="#val-grayscale">grayscale</a> : t
  val <a href="#val-withbase">withBase</a> : VizTheme.t -&gt; t -&gt; t
end
</pre>

## Types

### <a name="type-protein_palette"></a>`protein_palette`

```sml
datatype protein_palette =
    ClustalX
  | RasMol
  | Hydrophobicity
  | Zappo
```

Standard amino-acid coloring schemes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-clustalx"></a>`ClustalX` |  |  |
| <a name="con-rasmol"></a>`RasMol` |  |  |
| <a name="con-hydrophobicity"></a>`Hydrophobicity` |  |  |
| <a name="con-zappo"></a>`Zappo` |  |  |

### <a name="type-t"></a>`t`

```sml
type t = {
  base : VizTheme.t,
  nucleotideColor : char -> Color.t,
  proteinColor : protein_palette -> char -> Color.t,
  qualColor : int -> Color.t,
  exonFill : Color.t,
  cdsFill : Color.t,
  utrFill : Color.t,
  intronStroke : Color.t,
  plusStrandFill : Color.t,
  minusStrandFill : Color.t,
  mismatchFill : Color.t,
  indelStroke : Color.t,
  branchStroke : Color.t,
  cladePalette : Color.t vector
}
```

Complete bioinformatics visualization theme extending [`VizTheme.t`](../../viz/sig/VIZ_THEME.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.base"></a>`base` | `VizTheme.t` |  |
| <a name="fld-t.nucleotidecolor"></a>`nucleotideColor` | `char -> Color.t` |  |
| <a name="fld-t.proteincolor"></a>`proteinColor` | `protein_palette -> char -> Color.t` |  |
| <a name="fld-t.qualcolor"></a>`qualColor` | `int -> Color.t` |  |
| <a name="fld-t.exonfill"></a>`exonFill` | `Color.t` |  |
| <a name="fld-t.cdsfill"></a>`cdsFill` | `Color.t` |  |
| <a name="fld-t.utrfill"></a>`utrFill` | `Color.t` |  |
| <a name="fld-t.intronstroke"></a>`intronStroke` | `Color.t` |  |
| <a name="fld-t.plusstrandfill"></a>`plusStrandFill` | `Color.t` |  |
| <a name="fld-t.minusstrandfill"></a>`minusStrandFill` | `Color.t` |  |
| <a name="fld-t.mismatchfill"></a>`mismatchFill` | `Color.t` |  |
| <a name="fld-t.indelstroke"></a>`indelStroke` | `Color.t` |  |
| <a name="fld-t.branchstroke"></a>`branchStroke` | `Color.t` |  |
| <a name="fld-t.cladepalette"></a>`cladePalette` | `Color.t vector` |  |

## Presets

### <a name="val-publication"></a>`publication`

```sml
val publication : t
```

Clean light publication theme with Okabe-Ito colorblind-safe nucleotide and clade colors.

### <a name="val-dark"></a>`dark`

```sml
val dark : t
```

High-contrast dark-background theme for screens and slide decks.

### <a name="val-grayscale"></a>`grayscale`

```sml
val grayscale : t
```

Grayscale print-safe theme using luminance and stroke-pattern distinctions.

### <a name="val-withbase"></a>`withBase`

```sml
val withBase : VizTheme.t -> t -> t
```

`withBase base theme` returns `theme` re-anchored onto `base`, adapting branch and intron contrast.

**Example** `#name (#base (withBase (#base dark) publication)) = "dark"`

---

<sub>Generated by runedoc from lib/bio/plot/bio\_viz\_theme\_sig.sml; do not edit.</sub>
