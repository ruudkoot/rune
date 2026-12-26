# signature FFT_PLOT_THEME

[Spectral, time-frequency, and wavelet plots](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **FFT_PLOT_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/fft/plot/fft\_plot\_theme\_sig.sml](../../../../lib/fft/plot/fft_plot_theme_sig.sml) |

## Synopsis

```sml
signature FFT_PLOT_THEME
structure FftPlotTheme :> FFT_PLOT_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftPlotTheme`](../str/FftPlotTheme.md) | Visual themes, series palettes, and colormap configurations for spectral, time-frequency, and wavelet diagnostic figures (`lib/fft/plot`). | [lib/fft/plot/fft\_plot\_theme.sml](../../../../lib/fft/plot/fft_plot_theme.sml) |

Visual themes, series palettes, and colormap configurations for spectral,
time-frequency, and wavelet diagnostic figures (`lib/fft/plot`).

**Equivalents** `matplotlib` style sheets (`seaborn-paper`, `dark_background`),
`librosa.display` colormaps, and `scipy.signal` publication figures.

## Contents

[Types](#types) &middot;
[Curated domain themes](#curated-domain-themes) &middot;
[Theme modifiers](#theme-modifiers)

## Interface

<pre>
signature FFT_PLOT_THEME =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.plottheme">plotTheme</a> : PlotTheme.t,
    <a href="#fld-t.palette">palette</a> : Color.t vector,
    <a href="#fld-t.spectrogramcmap">spectrogramCmap</a> : (real * Color.t) list,
    <a href="#fld-t.scalogramcmap">scalogramCmap</a> : (real * Color.t) list,
    <a href="#fld-t.spectrum2dcmap">spectrum2dCmap</a> : (real * Color.t) list,
    <a href="#fld-t.coicolor">coiColor</a> : Color.t,
    <a href="#fld-t.thresholdcolor">thresholdColor</a> : Color.t,
    <a href="#fld-t.peakcolor">peakColor</a> : Color.t,
    <a href="#fld-t.bandalpha">bandAlpha</a> : real
  }
  val <a href="#val-publication">publication</a> : t
  val <a href="#val-dark">dark</a> : t
  val <a href="#val-scientific">scientific</a> : t
  val <a href="#val-audio">audio</a> : t
  val <a href="#val-withplottheme">withPlotTheme</a> : PlotTheme.t -&gt; t -&gt; t
  val <a href="#val-withsizept">withSizePt</a> : real * real -&gt; t -&gt; t
  val <a href="#val-withspectrogramcmap">withSpectrogramCmap</a> : (real * Color.t) list -&gt; t -&gt; t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  plotTheme : PlotTheme.t,
  palette : Color.t vector,
  spectrogramCmap : (real * Color.t) list,
  scalogramCmap : (real * Color.t) list,
  spectrum2dCmap : (real * Color.t) list,
  coiColor : Color.t,
  thresholdColor : Color.t,
  peakColor : Color.t,
  bandAlpha : real
}
```

Visual theme record extending [`PlotTheme.t`](../../plot/sig/PLOT_THEME.md#type-t) with spectral colormaps and overlay colors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.plottheme"></a>`plotTheme` | `PlotTheme.t` |  |
| <a name="fld-t.palette"></a>`palette` | `Color.t vector` |  |
| <a name="fld-t.spectrogramcmap"></a>`spectrogramCmap` | `(real * Color.t) list` |  |
| <a name="fld-t.scalogramcmap"></a>`scalogramCmap` | `(real * Color.t) list` |  |
| <a name="fld-t.spectrum2dcmap"></a>`spectrum2dCmap` | `(real * Color.t) list` |  |
| <a name="fld-t.coicolor"></a>`coiColor` | `Color.t` |  |
| <a name="fld-t.thresholdcolor"></a>`thresholdColor` | `Color.t` |  |
| <a name="fld-t.peakcolor"></a>`peakColor` | `Color.t` |  |
| <a name="fld-t.bandalpha"></a>`bandAlpha` | `real` |  |

## Curated domain themes

### <a name="val-publication"></a>`publication`

```sml
val publication : t
```

Clean journal-ready theme built over [`PlotTheme.publication`](../../plot/sig/PLOT_THEME.md#val-publication), Okabe-Ito palette, and Viridis/Magma colormaps.

**Example** `#name (#base (#plotTheme publication)) = "publication" andalso not (#showTopRightSpines (#plotTheme publication))`

### <a name="val-dark"></a>`dark`

```sml
val dark : t
```

High-contrast dark theme built over [`PlotTheme.dark`](../../plot/sig/PLOT_THEME.md#val-dark) and Plasma/Magma colormaps.

**Example** `Color.luminance (#background (#base (#plotTheme dark))) < 0.1`

### <a name="val-scientific"></a>`scientific`

```sml
val scientific : t
```

Traditional four-spine engineering theme built over [`PlotTheme.classic`](../../plot/sig/PLOT_THEME.md#val-classic) with major/minor grids and Cividis/Viridis colormaps.

**Example** `#showTopRightSpines (#plotTheme scientific) andalso #showMinorGrid (#plotTheme scientific)`

### <a name="val-audio"></a>`audio`

```sml
val audio : t
```

Studio dark-surface acoustic theme tuned for audio spectrograms with high-dynamic-range Magma ramps and electric cyan/amber accents.

**Example** `Color.luminance (#panelBackground (#plotTheme audio)) < 0.1 andalso Vector.length (#palette audio) >= 6`

## Theme modifiers

### <a name="val-withplottheme"></a>`withPlotTheme`

```sml
val withPlotTheme : PlotTheme.t -> t -> t
```

`withPlotTheme pt theme` returns `theme` with its underlying [`PlotTheme.t`](../../plot/sig/PLOT_THEME.md#type-t) and `palette` replaced by `pt`.

**Example** `#name (#base (#plotTheme (withPlotTheme PlotTheme.minimal publication))) = "minimal"`

### <a name="val-withsizept"></a>`withSizePt`

```sml
val withSizePt : real * real -> t -> t
```

`withSizePt (w, h) theme` returns `theme` with canvas dimensions updated to `(w, h)` typographic points.

**Example** `let val th = withSizePt (520.0, 320.0) publication in Real.== (#widthPt (#plotTheme th), 520.0) andalso Real.== (#heightPt (#plotTheme th), 320.0) end`

### <a name="val-withspectrogramcmap"></a>`withSpectrogramCmap`

```sml
val withSpectrogramCmap : (real * Color.t) list -> t -> t
```

`withSpectrogramCmap cmap theme` returns `theme` with its spectrogram and scalogram colormaps updated to `cmap`.

**Example** `List.length (#spectrogramCmap (withSpectrogramCmap ColorPalette.cividis publication)) = List.length ColorPalette.cividis`

---

<sub>Generated by runedoc from lib/fft/plot/fft\_plot\_theme\_sig.sml; do not edit.</sub>
