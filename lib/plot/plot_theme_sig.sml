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

     Example: `#name publication = "publication" andalso not (#showTopRightSpines publication)` *)
  val publication : t

  (* Traditional four-spine scientific plot theme with major and minor gridlines.

     Example: `#name classic = "classic" andalso #showTopRightSpines classic` *)
  val classic : t

  (* Low-clutter light theme with subtle gridlines, Tableau-10 palette, and Cividis colormap.

     Example: `#name minimal = "minimal" andalso #showMajorGrid minimal` *)
  val minimal : t

  (* Grammar-of-Graphics gray panel theme with crisp white major and minor gridlines.

     Example: `#name ggplotGray = "ggplotGray" andalso #showMinorGrid ggplotGray` *)
  val ggplotGray : t

  (* High-contrast dark-background scientific theme with bright colorblind-safe series palette and Plasma colormap.

     Example: `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1` *)
  val dark : t

  (* Edward Tufte high data-ink ratio theme without background grids or top/right spines.

     Example: `#name tufte = "tufte" andalso not (#showMajorGrid tufte)` *)
  val tufte : t
end
