(* Unit-aware 2D scientific plotting over `lib/units`, `lib/plot`, and
   `lib/viz`: automatic series conversion to target display axis units,
   auto-formatted axis labels (`"Velocity (km/h)"`), unit-checked error bars
   directly from `UncertainQuantity.t`, and delayed adaptive function plotting
   over `Quantity.t -> Quantity.t`.

   Area: Science and engineering *)
signature UNIT_PLOT =
sig
  (* Axis display specification binding a physical display `Unit.t` and human label. *)
  type axis_spec = {
    label : string,
    unit : Unit.t,
    fmtConfig : UnitFormat.fmt_config
  }

  (* Visual style options for one plotted unit-checked series. *)
  type series_style = {
    name : string option,
    color : Color.t option,
    marker : Plot.marker,
    lineWidthPt : real option
  }

  (* Unit-checked 2D plot layer awaiting target X/Y axis units during assembly. *)
  type unit_layer

  (* Complete configured unit-aware 2D plot. *)
  type unit_plot2d

  (* Default series style (`name = NONE`, automatic theme color, `Plot.MarkerNone`, default width). *)
  val defaultSeriesStyle : series_style

  (* `axis {label, unit}` creates an `axis_spec` using `UnitFormat.unicodeConfig`. *)
  val axis : {label : string, unit : Unit.t} -> axis_spec

  (* ---- Unit-Checked 2D Layers ---- *)

  (* `line2d style {x, y}` creates a line series from unit-checked `QuantityVec.t` vectors `x` and `y`. *)
  val line2d : series_style -> {x : QuantityVec.t, y : QuantityVec.t} -> unit_layer

  (* `scatter2d style {x, y}` creates a scatter series from unit-checked `QuantityVec.t` vectors. *)
  val scatter2d : series_style -> {x : QuantityVec.t, y : QuantityVec.t} -> unit_layer

  (* `errorBars2d style {x, y, k}` creates a scatter + error-bar layer directly from `UncertainQuantity.t vector` inputs using `k`-sigma half-widths. *)
  val errorBars2d : series_style -> {
    x : UncertainQuantity.t vector,
    y : UncertainQuantity.t vector,
    k : real
  } -> unit_layer

  (* `band2d style {x, yLo, yHi}` creates a shaded confidence/envelope band between compatible `yLo` and `yHi`. *)
  val band2d : series_style -> {
    x : QuantityVec.t,
    yLo : QuantityVec.t,
    yHi : QuantityVec.t
  } -> unit_layer

  (* `fun2d style {xDomain, f}` creates an adaptive curve layer sampling physical function `f : Quantity.t -> Quantity.t` over `[#1 xDomain, #2 xDomain]`. *)
  val fun2d : series_style -> {
    xDomain : Quantity.t * Quantity.t,
    f : Quantity.t -> Quantity.t
  } -> unit_layer

  (* `histogram style {values, bins}` creates a unit-checked histogram over `QuantityVec.t` values. *)
  val histogram : series_style -> {
    values : QuantityVec.t,
    bins : int
  } -> unit_layer

  (* ---- Plot Assembly & Rendering Bridges ---- *)

  (* `unitPlot2d {xAxis, yAxis, title, sizePt, policy, layers}` validates and converts every layer onto `xAxis` and `yAxis`, formatting axis labels as `"label (unit)"`. *)
  val unitPlot2d : {
    xAxis : axis_spec,
    yAxis : axis_spec,
    title : string option,
    sizePt : (real * real) option,
    policy : UnitConvert.policy,
    layers : unit_layer list
  } -> unit_plot2d

  (* `toPlot2d up` lowers `up` into a native `Plot.plot2d` for further styling or `Plot.toDraw` export. *)
  val toPlot2d : unit_plot2d -> Plot.plot2d

  (* `toPanel up` lowers `up` into a `VizFigure.panel` for heterogeneous multi-panel compositions. *)
  val toPanel : unit_plot2d -> VizFigure.panel
end
