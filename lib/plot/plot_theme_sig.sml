(* Publication and scientific plot visual themes controlling typography,
   colorblind-safe series cycles, spines, gridlines, and layout margins.

   Area: Graphics *)
signature PLOT_THEME =
sig
  (* ---- Types ---- *)

  (* Visual theme record specifying dimensions, colors, gridlines, spines, typography, and palettes. *)
  type t = {
    name : string,
    widthPt : real,
    heightPt : real,
    background : Color.t,
    panelBackground : Color.t,
    foreground : Color.t,
    gridColor : Color.t,
    minorGridColor : Color.t option,
    showMajorGrid : bool,
    showMinorGrid : bool,
    showTopRightSpines : bool,
    typeface : FontBook.typeface_pair,
    titleSizePt : real,
    axisLabelSizePt : real,
    tickLabelSizePt : real,
    legendSizePt : real,
    lineWidthPt : real,
    palette : Color.t vector,
    colormap : (real * Color.t) list
  }

  (* ---- Curated scientific themes ---- *)

  (* Clean journal-ready theme using `FontBook.latinModernPair`, Okabe-Ito series colors, and Viridis colormap.

     Figure: Two-series damped wave comparison rendered with the `publication` theme.

         Plot.toDraw (FontBook.default ())
           (Plot.single
             (Plot.withSizePt (360.0, 220.0)
               (Plot.withTheme publication
                 (Plot.withTitle "Theme: publication"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$y$"
                       (Plot.plot2d [
                         Plot.withLabel "Damped wave"
                           (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x) * Math.sin (2.0 * x))),
                         Plot.withLabel "Envelope"
                           (Plot.withDash [4.0, 3.0]
                             (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x))))
                       ])))))))

     Example: `#name publication = "publication" andalso not (#showTopRightSpines publication)` *)
  val publication : t

  (* Traditional four-spine scientific plot theme with major and minor gridlines.

     Figure: Two-series damped wave comparison rendered with the `classic` theme.

         Plot.toDraw (FontBook.default ())
           (Plot.single
             (Plot.withSizePt (360.0, 220.0)
               (Plot.withTheme classic
                 (Plot.withTitle "Theme: classic"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$y$"
                       (Plot.plot2d [
                         Plot.withLabel "Damped wave"
                           (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x) * Math.sin (2.0 * x))),
                         Plot.withLabel "Envelope"
                           (Plot.withDash [4.0, 3.0]
                             (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x))))
                       ])))))))

     Example: `#name classic = "classic" andalso #showTopRightSpines classic` *)
  val classic : t

  (* Low-clutter light theme with subtle gridlines, Tableau-10 palette, and Cividis colormap.

     Figure: Two-series damped wave comparison rendered with the `minimal` theme.

         Plot.toDraw (FontBook.default ())
           (Plot.single
             (Plot.withSizePt (360.0, 220.0)
               (Plot.withTheme minimal
                 (Plot.withTitle "Theme: minimal"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$y$"
                       (Plot.plot2d [
                         Plot.withLabel "Damped wave"
                           (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x) * Math.sin (2.0 * x))),
                         Plot.withLabel "Envelope"
                           (Plot.withDash [4.0, 3.0]
                             (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x))))
                       ])))))))

     Example: `#name minimal = "minimal" andalso #showMajorGrid minimal` *)
  val minimal : t

  (* Grammar-of-Graphics gray panel theme with crisp white major and minor gridlines.

     Figure: Two-series damped wave comparison rendered with the `ggplotGray` theme.

         Plot.toDraw (FontBook.default ())
           (Plot.single
             (Plot.withSizePt (360.0, 220.0)
               (Plot.withTheme ggplotGray
                 (Plot.withTitle "Theme: ggplotGray"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$y$"
                       (Plot.plot2d [
                         Plot.withLabel "Damped wave"
                           (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x) * Math.sin (2.0 * x))),
                         Plot.withLabel "Envelope"
                           (Plot.withDash [4.0, 3.0]
                             (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x))))
                       ])))))))

     Example: `#name ggplotGray = "ggplotGray" andalso #showMinorGrid ggplotGray` *)
  val ggplotGray : t

  (* High-contrast dark-background scientific theme with bright colorblind-safe series palette and Plasma colormap.

     Figure: Two-series damped wave comparison rendered with the `dark` theme.

         Plot.toDraw (FontBook.default ())
           (Plot.single
             (Plot.withSizePt (360.0, 220.0)
               (Plot.withTheme dark
                 (Plot.withTitle "Theme: dark"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$y$"
                       (Plot.plot2d [
                         Plot.withLabel "Damped wave"
                           (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x) * Math.sin (2.0 * x))),
                         Plot.withLabel "Envelope"
                           (Plot.withDash [4.0, 3.0]
                             (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x))))
                       ])))))))

     Example: `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1` *)
  val dark : t

  (* Edward Tufte high data-ink ratio theme without background grids or top/right spines.

     Figure: Two-series damped wave comparison rendered with the `tufte` theme.

         Plot.toDraw (FontBook.default ())
           (Plot.single
             (Plot.withSizePt (360.0, 220.0)
               (Plot.withTheme tufte
                 (Plot.withTitle "Theme: tufte"
                   (Plot.withXLabel "$x$"
                     (Plot.withYLabel "$y$"
                       (Plot.plot2d [
                         Plot.withLabel "Damped wave"
                           (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x) * Math.sin (2.0 * x))),
                         Plot.withLabel "Envelope"
                           (Plot.withDash [4.0, 3.0]
                             (Plot.fun2dRange ((0.0, 10.0), fn x => Math.exp (~0.15 * x))))
                       ])))))))

     Example: `#name tufte = "tufte" andalso not (#showMajorGrid tufte)` *)
  val tufte : t
end
