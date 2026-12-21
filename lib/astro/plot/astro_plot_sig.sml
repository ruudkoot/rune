(* Publication-grade astronomical vector graphics and plotting bridge over
   `lib/astro`, `lib/draw`, `lib/viz`, and `lib/plot`.

   Provides WCS-annotated sky images and finder charts with graticules,
   apertures, and regions, all-sky HEALPix and MOC projections, and
   astrophysical HR, SED, lightcurve, C_l, and visibility charts.

   Area: Science and engineering *)
signature ASTRO_PLOT =
sig
  (* ---- WCS Sky Image & Finder Charts ---- *)

  (* Configuration for rendering a 2D FITS image with curved celestial WCS graticules and overlays. *)
  type wcs_panel_config = {
    sizePt : real * real,
    title : string option,
    imageConfig : AstroImage.render_config,
    gridFrameOpt : AstroFrame.frame option, (* Coordinate frame for graticules; `NONE` uses WCS native frame. *)
    showGraticule : bool,
    graticuleColor : Color.t,
    showCompass : bool,           (* Draw North/East orientation compass arrow. *)
    scaleBarArcsec : real option, (* Optional angular scale bar length in arcseconds. *)
    apertures : AstroPhot.aperture list,
    regions : AstroVo.region list,
    matchedStars : AstroSolve.star_match list
  }

  (* Default WCS finder-chart panel config (`420 x 360 pt`, graticule + N/E compass enabled). *)
  val defaultWcsPanelConfig : wcs_panel_config

  (* `wcsImagePanel cfg {image, wcs, obsCtx}` builds a `VizFigure.panel` for a WCS-annotated 2D astronomical image.

     Combines the stretched raster image, curved RA/Dec graticules, HMS/DMS
     border ticks, N/E compass, apertures, regions, and matched stars. *)
  val wcsImagePanel : wcs_panel_config -> {
    image : FitsArray.t,
    wcs : Wcs.t,
    obsCtx : AstroFrame.obs_context
  } -> VizFigure.panel

  (* ---- All-Sky HEALPix & MOC Projections ---- *)

  (* All-sky or zenithal celestial map projection. *)
  datatype sky_projection =
      SkyMollweide
    | SkyAitoff
    | SkyHammer
    | SkyOrthographic of {centerLonDeg : real, centerLatDeg : real}
    | SkyGnomonic of {centerLonDeg : real, centerLatDeg : real, fovDeg : real}

  (* Configuration for rendering an all-sky HEALPix map, IVOA MOC, or catalog scatter projection. *)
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

  (* Default Mollweide all-sky map config (`480 x 260 pt`, `ColorPalette.viridis`, graticule + colorbar). *)
  val defaultAllSkyConfig : allsky_config

  (* `healpixPanel cfg {ordering, nside, values, mocOverlays, scatterPoints}` builds a `VizFigure.panel` rendering a HEALPix map.

     Supports all-sky and zenithal projections, optional IVOA SMOC outlines,
     catalog scatter markers, and a colorbar legend. *)
  val healpixPanel : allsky_config -> {
    ordering : Healpix.ordering,
    nside : Int64.int,
    values : real vector,
    mocOverlays : (AstroMoc.smoc * Color.t) list,
    scatterPoints : (AstroFrame.sky_coord * Color.t) list
  } -> VizFigure.panel

  (* `mocPanel cfg mocs` builds an all-sky `VizFigure.panel` plotting one or more labeled `(name, smoc, color)` footprints. *)
  val mocPanel : allsky_config -> (string * AstroMoc.smoc * Color.t) list -> VizFigure.panel

  (* ---- Astrophysical Scientific Charts (`Plot.plot2d`) ---- *)

  (* `hrDiagram {colorIndex, absMag, title, xLabel, yLabel}` builds a Hertzsprung-Russell color-magnitude diagram with inverted magnitude Y-axis. *)
  val hrDiagram : {
    colorIndex : real vector,
    absMag : real vector,
    title : string,
    xLabel : string,
    yLabel : string
  } -> Plot.plot2d

  (* `sedPlot {wavelengthAngstrom, flux, fluxErrOpt, title}` builds a log-log Spectral Energy Distribution plot. *)
  val sedPlot : {
    wavelengthAngstrom : real vector,
    flux : real vector,
    fluxErrOpt : real vector option,
    title : string
  } -> Plot.plot2d

  (* `lightCurvePlot {mjd, mag, magErrOpt, invertMag, title}` builds an astronomical time-series lightcurve plot (with optional inverted magnitude axis). *)
  val lightCurvePlot : {
    mjd : real vector,
    mag : real vector,
    magErrOpt : real vector option,
    invertMag : bool,
    title : string
  } -> Plot.plot2d

  (* `powerSpectrumPlot {cl, scaleDl, title}` plots a HEALPix angular power spectrum `C_l` (or `D_l = l*(l+1)*C_l / (2*pi)` when `scaleDl = true`). *)
  val powerSpectrumPlot : {
    cl : real vector,
    scaleDl : bool,
    title : string
  } -> Plot.plot2d

  (* `skyVisibilityPlot {obsCtx, targets, start, stop, samples}` plots target altitude (degrees) vs. UTC hours over an observing night.

     Renders civil, nautical, and astronomical twilight shading bands from the
     computed solar altitude curve. *)
  val skyVisibilityPlot : {
    obsCtx : AstroFrame.obs_context,
    targets : (string * AstroFrame.sky_coord) list,
    start : AstroTime.t,
    stop : AstroTime.t,
    samples : int
  } -> Plot.plot2d
end
