# signature NLP_VIZ_THEME

[NLP and Speech Drawing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_VIZ_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/nlp/draw/nlp\_viz\_theme\_sig.sml](../../../../lib/nlp/draw/nlp_viz_theme_sig.sml) |

## Synopsis

```sml
signature NLP_VIZ_THEME
structure NlpVizTheme :> NLP_VIZ_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpVizTheme`](../str/NlpVizTheme.md) | Curated NLP and speech visualization themes for UPOS tags, NER labels, subword bands, dependency arcs, and acoustic spectrogram colormaps. | [lib/nlp/draw/nlp\_viz\_theme.sml](../../../../lib/nlp/draw/nlp_viz_theme.sml) |

Curated NLP and speech visualization themes for UPOS tags, NER labels,
subword bands, dependency arcs, and acoustic spectrogram colormaps.

## Contents

[Types](#types) &middot;
[Curated theme presets](#curated-theme-presets) &middot;
[Palette lookup and color utilities](#palette-lookup-and-color-utilities)

## Interface

<pre>
signature NLP_VIZ_THEME =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.name">name</a> : string,
    <a href="#fld-t.base">base</a> : VizTheme.t,
    <a href="#fld-t.upospalette">uposPalette</a> : (string * Color.t) list,
    <a href="#fld-t.nerpalette">nerPalette</a> : (string * Color.t) list,
    <a href="#fld-t.subwordpalette">subwordPalette</a> : Color.t vector,
    <a href="#fld-t.defaulttagcolor">defaultTagColor</a> : Color.t,
    <a href="#fld-t.arcstroke">arcStroke</a> : Color.t,
    <a href="#fld-t.rootstroke">rootStroke</a> : Color.t,
    <a href="#fld-t.arclabelfill">arcLabelFill</a> : Color.t,
    <a href="#fld-t.arclabeltext">arcLabelText</a> : Color.t,
    <a href="#fld-t.tokenfill">tokenFill</a> : Color.t,
    <a href="#fld-t.tokenborder">tokenBorder</a> : Color.t,
    <a href="#fld-t.spectrogramcmap">spectrogramCmap</a> : (real * Color.t) list,
    <a href="#fld-t.waveformcolor">waveformColor</a> : Color.t,
    <a href="#fld-t.f0color">f0Color</a> : Color.t,
    <a href="#fld-t.f0halocolor">f0HaloColor</a> : Color.t,
    <a href="#fld-t.vadfill">vadFill</a> : Color.t,
    <a href="#fld-t.vadborder">vadBorder</a> : Color.t,
    <a href="#fld-t.tierbg">tierBg</a> : Color.t,
    <a href="#fld-t.tierborder">tierBorder</a> : Color.t
  }
  val <a href="#val-light">light</a> : t
  val <a href="#val-dark">dark</a> : t
  val <a href="#val-monochrome">monochrome</a> : t
  val <a href="#val-colorblindsafe">colorblindSafe</a> : t
  val <a href="#val-allpresets">allPresets</a> : t list
  val <a href="#val-uposcolor">uposColor</a> : t -&gt; string -&gt; Color.t
  val <a href="#val-nercolor">nerColor</a> : t -&gt; string -&gt; Color.t
  val <a href="#val-subwordbandcolor">subwordBandColor</a> : t -&gt; int -&gt; Color.t
  val <a href="#val-samplespectrogram">sampleSpectrogram</a> : t -&gt; real -&gt; Color.t
  val <a href="#val-withspectrogramcmap">withSpectrogramCmap</a> : (real * Color.t) list -&gt; t -&gt; t
  val <a href="#val-withbase">withBase</a> : VizTheme.t -&gt; t -&gt; t
  val <a href="#val-contrasttextcolor">contrastTextColor</a> : Color.t -&gt; Color.t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  name : string,
  base : VizTheme.t,
  uposPalette : (string * Color.t) list,
  nerPalette : (string * Color.t) list,
  subwordPalette : Color.t vector,
  defaultTagColor : Color.t,
  arcStroke : Color.t,
  rootStroke : Color.t,
  arcLabelFill : Color.t,
  arcLabelText : Color.t,
  tokenFill : Color.t,
  tokenBorder : Color.t,
  spectrogramCmap : (real * Color.t) list,
  waveformColor : Color.t,
  f0Color : Color.t,
  f0HaloColor : Color.t,
  vadFill : Color.t,
  vadBorder : Color.t,
  tierBg : Color.t,
  tierBorder : Color.t
}
```

Visual theme extending [`VizTheme.t`](../../viz/sig/VIZ_THEME.md#type-t) with NLP and speech color palettes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.name"></a>`name` | `string` | Theme preset identifier. |
| <a name="fld-t.base"></a>`base` | `VizTheme.t` | Underlying `VizTheme.t` surface, typography, and border settings. |
| <a name="fld-t.upospalette"></a>`uposPalette` | `(string * Color.t) list` | Mapping from Universal Dependencies UPOS tags to badge colors. |
| <a name="fld-t.nerpalette"></a>`nerPalette` | `(string * Color.t) list` | Mapping from NER entity labels to highlight colors. |
| <a name="fld-t.subwordpalette"></a>`subwordPalette` | `Color.t vector` | Cyclic color vector for subword boundary chips. |
| <a name="fld-t.defaulttagcolor"></a>`defaultTagColor` | `Color.t` | Fallback badge color for unknown POS/NER tags. |
| <a name="fld-t.arcstroke"></a>`arcStroke` | `Color.t` | Primary stroke color for dependency parse arcs. |
| <a name="fld-t.rootstroke"></a>`rootStroke` | `Color.t` | Accent stroke color for ROOT dependency arrows. |
| <a name="fld-t.arclabelfill"></a>`arcLabelFill` | `Color.t` | Background fill color for dependency relation labels. |
| <a name="fld-t.arclabeltext"></a>`arcLabelText` | `Color.t` | Text color for dependency relation labels. |
| <a name="fld-t.tokenfill"></a>`tokenFill` | `Color.t` | Card/pill background fill for token boxes. |
| <a name="fld-t.tokenborder"></a>`tokenBorder` | `Color.t` | Outline stroke for token boxes and constituency nodes. |
| <a name="fld-t.spectrogramcmap"></a>`spectrogramCmap` | `(real * Color.t) list` | Normalized `[0, 1]` colormap stops for log-Mel spectrograms. |
| <a name="fld-t.waveformcolor"></a>`waveformColor` | `Color.t` | Primary stroke/envelope color for speech waveforms. |
| <a name="fld-t.f0color"></a>`f0Color` | `Color.t` | High-contrast stroke color for overlaid YIN F0 contours. |
| <a name="fld-t.f0halocolor"></a>`f0HaloColor` | `Color.t` | Contrasting halo color behind F0 contours over spectrograms. |
| <a name="fld-t.vadfill"></a>`vadFill` | `Color.t` | Translucent fill color for detected VAD speech intervals. |
| <a name="fld-t.vadborder"></a>`vadBorder` | `Color.t` | Border color for VAD interval boundaries. |
| <a name="fld-t.tierbg"></a>`tierBg` | `Color.t` | Background fill for word and phoneme alignment tiers. |
| <a name="fld-t.tierborder"></a>`tierBorder` | `Color.t` | Separator border color between Praat-style speech tiers. |

## Curated theme presets

### <a name="val-light"></a>`light`

```sml
val light : t
```

Clean light publication theme using [`VizTheme.publication`](../../viz/sig/VIZ_THEME.md#val-publication) and Magma spectrograms.

**Example** `#name NlpVizTheme.light = "light" andalso Color.luminance (#background (#base NlpVizTheme.light)) > 0.9`

### <a name="val-dark"></a>`dark`

```sml
val dark : t
```

High-contrast dark-mode theme using [`VizTheme.dark`](../../viz/sig/VIZ_THEME.md#val-dark) and Plasma spectrograms.

**Example** `#name NlpVizTheme.dark = "dark" andalso Color.luminance (#background (#base NlpVizTheme.dark)) < 0.1`

### <a name="val-monochrome"></a>`monochrome`

```sml
val monochrome : t
```

Print-safe grayscale theme relying on luminance steps and crisp borders.

**Example** `#name NlpVizTheme.monochrome = "monochrome" andalso Vector.length (#subwordPalette NlpVizTheme.monochrome) >= 4`

### <a name="val-colorblindsafe"></a>`colorblindSafe`

```sml
val colorblindSafe : t
```

Strictly colorblind-safe Okabe-Ito and Cividis theme for accessible publishing.

**Example** `#name NlpVizTheme.colorblindSafe = "colorblindSafe" andalso List.length (#spectrogramCmap NlpVizTheme.colorblindSafe) = 11`

### <a name="val-allpresets"></a>`allPresets`

```sml
val allPresets : t list
```

List of all four curated [`NlpVizTheme`](../str/NlpVizTheme.md) presets in canonical order.

**Example** `List.length NlpVizTheme.allPresets = 4`

## Palette lookup and color utilities

### <a name="val-uposcolor"></a>`uposColor`

```sml
val uposColor : t -> string -> Color.t
```

`uposColor theme tag` resolves a badge color for Universal POS tag `tag` in `theme`.

Normalizes ASCII case and falls back deterministically for custom tags.

**Example** `Color.alpha (NlpVizTheme.uposColor NlpVizTheme.light "NOUN") > 0.9`

### <a name="val-nercolor"></a>`nerColor`

```sml
val nerColor : t -> string -> Color.t
```

`nerColor theme label` resolves a highlight color for entity label `label` in `theme`.

Strips leading BIO/BILOU/IOBES prefixes (`B-`, `I-`, `L-`, `U-`, `E-`, `S-`) before lookup.

**Example** `Color.approxEqual 1e~6 (NlpVizTheme.nerColor NlpVizTheme.light "B-PER", NlpVizTheme.nerColor NlpVizTheme.light "PER")`

### <a name="val-subwordbandcolor"></a>`subwordBandColor`

```sml
val subwordBandColor : t -> int -> Color.t
```

`subwordBandColor theme idx` returns the cyclic subword highlight color at 0-based index `idx`.

**Example** `Color.alpha (NlpVizTheme.subwordBandColor NlpVizTheme.colorblindSafe 0) > 0.5`

### <a name="val-samplespectrogram"></a>`sampleSpectrogram`

```sml
val sampleSpectrogram : t -> real -> Color.t
```

`sampleSpectrogram theme t` samples the perceptual spectrogram colormap of `theme` at `t` in `[0.0, 1.0]`.

**Example** `Color.alpha (NlpVizTheme.sampleSpectrogram NlpVizTheme.light 0.5) > 0.9`

### <a name="val-withspectrogramcmap"></a>`withSpectrogramCmap`

```sml
val withSpectrogramCmap : (real * Color.t) list -> t -> t
```

`withSpectrogramCmap cmap theme` returns a copy of `theme` using colormap stops `cmap`.

**Example** `List.length (#spectrogramCmap (NlpVizTheme.withSpectrogramCmap ColorPalette.viridis NlpVizTheme.light)) = 11`

### <a name="val-withbase"></a>`withBase`

```sml
val withBase : VizTheme.t -> t -> t
```

`withBase base theme` returns `theme` re-anchored onto `base`, adapting token, arc, and tier surfaces.

**Example** `#name (#base (NlpVizTheme.withBase (#base NlpVizTheme.dark) NlpVizTheme.light)) = "dark"`

### <a name="val-contrasttextcolor"></a>`contrastTextColor`

```sml
val contrastTextColor : Color.t -> Color.t
```

`contrastTextColor bg` returns high-contrast foreground text color ([`Color.black`](../../color/sig/COLOR.md#val-black) or [`Color.white`](../../color/sig/COLOR.md#val-white)) for `bg`.

**Example** `Color.contrastRatio (Color.black, NlpVizTheme.contrastTextColor Color.black) >= 7.0`

## See also

`VIZ_THEME`, `COLOR_PALETTE`

---

<sub>Generated by runedoc from lib/nlp/draw/nlp\_viz\_theme\_sig.sml; do not edit.</sub>
