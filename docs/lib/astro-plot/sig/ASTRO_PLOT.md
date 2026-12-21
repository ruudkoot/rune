# signature ASTRO_PLOT

[Astronomical image rendering and plotting](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/astro/plot/astro\_plot\_sig.sml](../../../../lib/astro/plot/astro_plot_sig.sml) |

## Synopsis

```sml
signature ASTRO_PLOT
structure AstroPlot :> ASTRO_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroPlot`](../str/AstroPlot.md) | Publication-grade astronomical vector graphics and plotting bridge over `lib/astro`, `lib/draw`, `lib/viz`, and `lib/plot`. | [lib/astro/plot/astro\_plot.sml](../../../../lib/astro/plot/astro_plot.sml) |

Publication-grade astronomical vector graphics and plotting bridge over
`lib/astro`, `lib/draw`, `lib/viz`, and `lib/plot`.

Provides WCS-annotated sky images and finder charts with graticules,
apertures, and regions, all-sky HEALPix and MOC projections, and
astrophysical HR, SED, lightcurve, C\_l, and visibility charts.

## Contents

[WCS Sky Image &amp; Finder Charts](#wcs-sky-image--finder-charts) &middot;
[All-Sky HEALPix &amp; MOC Projections](#all-sky-healpix--moc-projections) &middot;
[Astrophysical Scientific Charts (\`Plot.plot2d\`)](#astrophysical-scientific-charts-plotplot2d)

## Interface

<pre>
signature ASTRO_PLOT =
sig
  type <a href="#type-wcs_panel_config">wcs_panel_config</a> = {
    <a href="#fld-wcs_panel_config.sizept">sizePt</a> : real * real,
    <a href="#fld-wcs_panel_config.title">title</a> : string option,
    <a href="#fld-wcs_panel_config.imageconfig">imageConfig</a> : AstroImage.render_config,
    <a href="#fld-wcs_panel_config.gridframeopt">gridFrameOpt</a> : AstroFrame.frame option,
    <a href="#fld-wcs_panel_config.showgraticule">showGraticule</a> : bool,
    <a href="#fld-wcs_panel_config.graticulecolor">graticuleColor</a> : Color.t,
    <a href="#fld-wcs_panel_config.showcompass">showCompass</a> : bool,
    <a href="#fld-wcs_panel_config.scalebararcsec">scaleBarArcsec</a> : real option,
    <a href="#fld-wcs_panel_config.apertures">apertures</a> : AstroPhot.aperture list,
    <a href="#fld-wcs_panel_config.regions">regions</a> : AstroVo.region list,
    <a href="#fld-wcs_panel_config.matchedstars">matchedStars</a> : AstroSolve.star_match list
  }
  val <a href="#val-defaultwcspanelconfig">defaultWcsPanelConfig</a> : wcs_panel_config
  val <a href="#val-wcsimagepanel">wcsImagePanel</a> : wcs_panel_config -&gt; {
    <a href="#fld-wcsimagepanel.image">image</a> : FitsArray.t,
    <a href="#fld-wcsimagepanel.wcs">wcs</a> : Wcs.t,
    <a href="#fld-wcsimagepanel.obsctx">obsCtx</a> : AstroFrame.obs_context
  } -&gt; VizFigure.panel
  datatype <a href="#type-sky_projection">sky_projection</a> =
      <a href="#con-skymollweide">SkyMollweide</a>
    | <a href="#con-skyaitoff">SkyAitoff</a>
    | <a href="#con-skyhammer">SkyHammer</a>
    | <a href="#con-skyorthographic">SkyOrthographic</a> of {<a href="#fld-skyorthographic.centerlondeg">centerLonDeg</a> : real, <a href="#fld-skyorthographic.centerlatdeg">centerLatDeg</a> : real}
    | <a href="#con-skygnomonic">SkyGnomonic</a> of {<a href="#fld-skygnomonic.centerlondeg">centerLonDeg</a> : real, <a href="#fld-skygnomonic.centerlatdeg">centerLatDeg</a> : real, <a href="#fld-skygnomonic.fovdeg">fovDeg</a> : real}
  type <a href="#type-allsky_config">allsky_config</a> = {
    <a href="#fld-allsky_config.sizept">sizePt</a> : real * real,
    <a href="#fld-allsky_config.title">title</a> : string option,
    <a href="#fld-allsky_config.projection">projection</a> : sky_projection,
    <a href="#fld-allsky_config.palette">palette</a> : (real * Color.t) list,
    <a href="#fld-allsky_config.stretch">stretch</a> : AstroImage.stretch,
    <a href="#fld-allsky_config.vminopt">vminOpt</a> : real option,
    <a href="#fld-allsky_config.vmaxopt">vmaxOpt</a> : real option,
    <a href="#fld-allsky_config.showgraticule">showGraticule</a> : bool,
    <a href="#fld-allsky_config.showcolorbar">showColorbar</a> : bool,
    <a href="#fld-allsky_config.unitlabel">unitLabel</a> : string option
  }
  val <a href="#val-defaultallskyconfig">defaultAllSkyConfig</a> : allsky_config
  val <a href="#val-healpixpanel">healpixPanel</a> : allsky_config -&gt; {
    <a href="#fld-healpixpanel.ordering">ordering</a> : Healpix.ordering,
    <a href="#fld-healpixpanel.nside">nside</a> : Int64.int,
    <a href="#fld-healpixpanel.values">values</a> : real vector,
    <a href="#fld-healpixpanel.mocoverlays">mocOverlays</a> : (AstroMoc.smoc * Color.t) list,
    <a href="#fld-healpixpanel.scatterpoints">scatterPoints</a> : (AstroFrame.sky_coord * Color.t) list
  } -&gt; VizFigure.panel
  val <a href="#val-mocpanel">mocPanel</a> : allsky_config -&gt; (string * AstroMoc.smoc * Color.t) list -&gt; VizFigure.panel
  val <a href="#val-hrdiagram">hrDiagram</a> : {
    <a href="#fld-hrdiagram.colorindex">colorIndex</a> : real vector,
    <a href="#fld-hrdiagram.absmag">absMag</a> : real vector,
    <a href="#fld-hrdiagram.title">title</a> : string,
    <a href="#fld-hrdiagram.xlabel">xLabel</a> : string,
    <a href="#fld-hrdiagram.ylabel">yLabel</a> : string
  } -&gt; Plot.plot2d
  val <a href="#val-sedplot">sedPlot</a> : {
    <a href="#fld-sedplot.wavelengthangstrom">wavelengthAngstrom</a> : real vector,
    <a href="#fld-sedplot.flux">flux</a> : real vector,
    <a href="#fld-sedplot.fluxerropt">fluxErrOpt</a> : real vector option,
    <a href="#fld-sedplot.title">title</a> : string
  } -&gt; Plot.plot2d
  val <a href="#val-lightcurveplot">lightCurvePlot</a> : {
    <a href="#fld-lightcurveplot.mjd">mjd</a> : real vector,
    <a href="#fld-lightcurveplot.mag">mag</a> : real vector,
    <a href="#fld-lightcurveplot.magerropt">magErrOpt</a> : real vector option,
    <a href="#fld-lightcurveplot.invertmag">invertMag</a> : bool,
    <a href="#fld-lightcurveplot.title">title</a> : string
  } -&gt; Plot.plot2d
  val <a href="#val-powerspectrumplot">powerSpectrumPlot</a> : {
    <a href="#fld-powerspectrumplot.cl">cl</a> : real vector,
    <a href="#fld-powerspectrumplot.scaledl">scaleDl</a> : bool,
    <a href="#fld-powerspectrumplot.title">title</a> : string
  } -&gt; Plot.plot2d
  val <a href="#val-skyvisibilityplot">skyVisibilityPlot</a> : {
    <a href="#fld-skyvisibilityplot.obsctx">obsCtx</a> : AstroFrame.obs_context,
    <a href="#fld-skyvisibilityplot.targets">targets</a> : (string * AstroFrame.sky_coord) list,
    <a href="#fld-skyvisibilityplot.start">start</a> : AstroTime.t,
    <a href="#fld-skyvisibilityplot.stop">stop</a> : AstroTime.t,
    <a href="#fld-skyvisibilityplot.samples">samples</a> : int
  } -&gt; Plot.plot2d
end
</pre>

## WCS Sky Image &amp; Finder Charts

### <a name="type-wcs_panel_config"></a>`wcs_panel_config`

```sml
type wcs_panel_config = {
  sizePt : real * real,
  title : string option,
  imageConfig : AstroImage.render_config,
  gridFrameOpt : AstroFrame.frame option,
  showGraticule : bool,
  graticuleColor : Color.t,
  showCompass : bool,
  scaleBarArcsec : real option,
  apertures : AstroPhot.aperture list,
  regions : AstroVo.region list,
  matchedStars : AstroSolve.star_match list
}
```

Configuration for rendering a 2D FITS image with curved celestial WCS graticules and overlays.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcs_panel_config.sizept"></a>`sizePt` | `real * real` |  |
| <a name="fld-wcs_panel_config.title"></a>`title` | `string option` |  |
| <a name="fld-wcs_panel_config.imageconfig"></a>`imageConfig` | `AstroImage.render_config` |  |
| <a name="fld-wcs_panel_config.gridframeopt"></a>`gridFrameOpt` | `AstroFrame.frame option` | Coordinate frame for graticules; `NONE` uses WCS native frame. |
| <a name="fld-wcs_panel_config.showgraticule"></a>`showGraticule` | `bool` |  |
| <a name="fld-wcs_panel_config.graticulecolor"></a>`graticuleColor` | `Color.t` |  |
| <a name="fld-wcs_panel_config.showcompass"></a>`showCompass` | `bool` | Draw North/East orientation compass arrow. |
| <a name="fld-wcs_panel_config.scalebararcsec"></a>`scaleBarArcsec` | `real option` | Optional angular scale bar length in arcseconds. |
| <a name="fld-wcs_panel_config.apertures"></a>`apertures` | `AstroPhot.aperture list` |  |
| <a name="fld-wcs_panel_config.regions"></a>`regions` | `AstroVo.region list` |  |
| <a name="fld-wcs_panel_config.matchedstars"></a>`matchedStars` | `AstroSolve.star_match list` |  |

### <a name="val-defaultwcspanelconfig"></a>`defaultWcsPanelConfig`

```sml
val defaultWcsPanelConfig : wcs_panel_config
```

Default WCS finder-chart panel config (`420 x 360 pt`, graticule + N/E compass enabled).

### <a name="val-wcsimagepanel"></a>`wcsImagePanel`

```sml
val wcsImagePanel : wcs_panel_config -> {
  image : FitsArray.t,
  wcs : Wcs.t,
  obsCtx : AstroFrame.obs_context
} -> VizFigure.panel
```

`wcsImagePanel cfg {image, wcs, obsCtx}` builds a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) for a WCS-annotated 2D astronomical image.

Combines the stretched raster image, curved RA/Dec graticules, HMS/DMS
border ticks, N/E compass, apertures, regions, and matched stars.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcsimagepanel.image"></a>`image` | `FitsArray.t` |  |
| <a name="fld-wcsimagepanel.wcs"></a>`wcs` | `Wcs.t` |  |
| <a name="fld-wcsimagepanel.obsctx"></a>`obsCtx` | `AstroFrame.obs_context` |  |

## All-Sky HEALPix &amp; MOC Projections

### <a name="type-sky_projection"></a>`sky_projection`

```sml
datatype sky_projection =
    SkyMollweide
  | SkyAitoff
  | SkyHammer
  | SkyOrthographic of {centerLonDeg : real, centerLatDeg : real}
  | SkyGnomonic of {centerLonDeg : real, centerLatDeg : real, fovDeg : real}
```

All-sky or zenithal celestial map projection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-skymollweide"></a>`SkyMollweide` |  |  |
| <a name="con-skyaitoff"></a>`SkyAitoff` |  |  |
| <a name="con-skyhammer"></a>`SkyHammer` |  |  |
| <a name="con-skyorthographic"></a>`SkyOrthographic` | `{centerLonDeg : real, centerLatDeg : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skyorthographic.centerlondeg"></a>`centerLonDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skyorthographic.centerlatdeg"></a>`centerLatDeg` | `real` |  |
| <a name="con-skygnomonic"></a>`SkyGnomonic` | `{centerLonDeg : real, centerLatDeg : real, fovDeg : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skygnomonic.centerlondeg"></a>`centerLonDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skygnomonic.centerlatdeg"></a>`centerLatDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-skygnomonic.fovdeg"></a>`fovDeg` | `real` |  |

### <a name="type-allsky_config"></a>`allsky_config`

```sml
type allsky_config = {
  sizePt : real * real,
  title : string option,
  projection : sky_projection,
  palette : (real * Color.t) list,
  stretch : AstroImage.stretch,
  vminOpt : real option,
  vmaxOpt : real option,
  showGraticule : bool,
  showColorbar : bool,
  unitLabel : string option
}
```

Configuration for rendering an all-sky HEALPix map, IVOA MOC, or catalog scatter projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-allsky_config.sizept"></a>`sizePt` | `real * real` |  |
| <a name="fld-allsky_config.title"></a>`title` | `string option` |  |
| <a name="fld-allsky_config.projection"></a>`projection` | `sky_projection` |  |
| <a name="fld-allsky_config.palette"></a>`palette` | `(real * Color.t) list` |  |
| <a name="fld-allsky_config.stretch"></a>`stretch` | `AstroImage.stretch` |  |
| <a name="fld-allsky_config.vminopt"></a>`vminOpt` | `real option` |  |
| <a name="fld-allsky_config.vmaxopt"></a>`vmaxOpt` | `real option` |  |
| <a name="fld-allsky_config.showgraticule"></a>`showGraticule` | `bool` |  |
| <a name="fld-allsky_config.showcolorbar"></a>`showColorbar` | `bool` |  |
| <a name="fld-allsky_config.unitlabel"></a>`unitLabel` | `string option` |  |

### <a name="val-defaultallskyconfig"></a>`defaultAllSkyConfig`

```sml
val defaultAllSkyConfig : allsky_config
```

Default Mollweide all-sky map config (`480 x 260 pt`, [`ColorPalette.viridis`](../../color/sig/COLOR_PALETTE.md#val-viridis), graticule + colorbar).

### <a name="val-healpixpanel"></a>`healpixPanel`

```sml
val healpixPanel : allsky_config -> {
  ordering : Healpix.ordering,
  nside : Int64.int,
  values : real vector,
  mocOverlays : (AstroMoc.smoc * Color.t) list,
  scatterPoints : (AstroFrame.sky_coord * Color.t) list
} -> VizFigure.panel
```

`healpixPanel cfg {ordering, nside, values, mocOverlays, scatterPoints}` builds a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) rendering a HEALPix map.

Supports all-sky and zenithal projections, optional IVOA SMOC outlines,
catalog scatter markers, and a colorbar legend.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-healpixpanel.ordering"></a>`ordering` | `Healpix.ordering` |  |
| <a name="fld-healpixpanel.nside"></a>`nside` | `Int64.int` |  |
| <a name="fld-healpixpanel.values"></a>`values` | `real vector` |  |
| <a name="fld-healpixpanel.mocoverlays"></a>`mocOverlays` | `(AstroMoc.smoc * Color.t) list` |  |
| <a name="fld-healpixpanel.scatterpoints"></a>`scatterPoints` | `(AstroFrame.sky_coord * Color.t) list` |  |

### <a name="val-mocpanel"></a>`mocPanel`

```sml
val mocPanel : allsky_config -> (string * AstroMoc.smoc * Color.t) list -> VizFigure.panel
```

`mocPanel cfg mocs` builds an all-sky [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) plotting one or more labeled `(name, smoc, color)` footprints.

## Astrophysical Scientific Charts (\`Plot.plot2d\`)

### <a name="val-hrdiagram"></a>`hrDiagram`

```sml
val hrDiagram : {
  colorIndex : real vector,
  absMag : real vector,
  title : string,
  xLabel : string,
  yLabel : string
} -> Plot.plot2d
```

`hrDiagram {colorIndex, absMag, title, xLabel, yLabel}` builds a Hertzsprung-Russell color-magnitude diagram with inverted magnitude Y-axis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hrdiagram.colorindex"></a>`colorIndex` | `real vector` |  |
| <a name="fld-hrdiagram.absmag"></a>`absMag` | `real vector` |  |
| <a name="fld-hrdiagram.title"></a>`title` | `string` |  |
| <a name="fld-hrdiagram.xlabel"></a>`xLabel` | `string` |  |
| <a name="fld-hrdiagram.ylabel"></a>`yLabel` | `string` |  |

### <a name="val-sedplot"></a>`sedPlot`

```sml
val sedPlot : {
  wavelengthAngstrom : real vector,
  flux : real vector,
  fluxErrOpt : real vector option,
  title : string
} -> Plot.plot2d
```

`sedPlot {wavelengthAngstrom, flux, fluxErrOpt, title}` builds a log-log Spectral Energy Distribution plot.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sedplot.wavelengthangstrom"></a>`wavelengthAngstrom` | `real vector` |  |
| <a name="fld-sedplot.flux"></a>`flux` | `real vector` |  |
| <a name="fld-sedplot.fluxerropt"></a>`fluxErrOpt` | `real vector option` |  |
| <a name="fld-sedplot.title"></a>`title` | `string` |  |

### <a name="val-lightcurveplot"></a>`lightCurvePlot`

```sml
val lightCurvePlot : {
  mjd : real vector,
  mag : real vector,
  magErrOpt : real vector option,
  invertMag : bool,
  title : string
} -> Plot.plot2d
```

`lightCurvePlot {mjd, mag, magErrOpt, invertMag, title}` builds an astronomical time-series lightcurve plot (with optional inverted magnitude axis).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lightcurveplot.mjd"></a>`mjd` | `real vector` |  |
| <a name="fld-lightcurveplot.mag"></a>`mag` | `real vector` |  |
| <a name="fld-lightcurveplot.magerropt"></a>`magErrOpt` | `real vector option` |  |
| <a name="fld-lightcurveplot.invertmag"></a>`invertMag` | `bool` |  |
| <a name="fld-lightcurveplot.title"></a>`title` | `string` |  |

### <a name="val-powerspectrumplot"></a>`powerSpectrumPlot`

```sml
val powerSpectrumPlot : {
  cl : real vector,
  scaleDl : bool,
  title : string
} -> Plot.plot2d
```

`powerSpectrumPlot {cl, scaleDl, title}` plots a HEALPix angular power spectrum `C_l` (or `D_l = l*(l+1)*C_l / (2*pi)` when `scaleDl = true`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powerspectrumplot.cl"></a>`cl` | `real vector` |  |
| <a name="fld-powerspectrumplot.scaledl"></a>`scaleDl` | `bool` |  |
| <a name="fld-powerspectrumplot.title"></a>`title` | `string` |  |

### <a name="val-skyvisibilityplot"></a>`skyVisibilityPlot`

```sml
val skyVisibilityPlot : {
  obsCtx : AstroFrame.obs_context,
  targets : (string * AstroFrame.sky_coord) list,
  start : AstroTime.t,
  stop : AstroTime.t,
  samples : int
} -> Plot.plot2d
```

`skyVisibilityPlot {obsCtx, targets, start, stop, samples}` plots target altitude (degrees) vs. UTC hours over an observing night.

Renders civil, nautical, and astronomical twilight shading bands from the
computed solar altitude curve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skyvisibilityplot.obsctx"></a>`obsCtx` | `AstroFrame.obs_context` |  |
| <a name="fld-skyvisibilityplot.targets"></a>`targets` | `(string * AstroFrame.sky_coord) list` |  |
| <a name="fld-skyvisibilityplot.start"></a>`start` | `AstroTime.t` |  |
| <a name="fld-skyvisibilityplot.stop"></a>`stop` | `AstroTime.t` |  |
| <a name="fld-skyvisibilityplot.samples"></a>`samples` | `int` |  |

---

<sub>Generated by runedoc from lib/astro/plot/astro\_plot\_sig.sml; do not edit.</sub>
