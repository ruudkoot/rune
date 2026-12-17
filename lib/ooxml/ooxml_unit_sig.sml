(* Exact typed OOXML measurement, coordinate, percentage, and angle codecs.
   1 inch = 914400 EMU = 72 pt = 1440 twips (dxa) = 144 half-points.

   Area: Data formats *)
signature OOXML_UNIT =
sig
  (* English Metric Units (`1 inch = 914400 EMU`). *)
  type emu = IntInf.int

  (* Twentieths of a typographic point (`1 pt = 20 twips`, `1 twip = 635 EMU`). *)
  type twip = IntInf.int

  (* English Metric Units per inch (`914400`). *)
  val emuPerInch : emu
  (* English Metric Units per typographic point (`12700`). *)
  val emuPerPt : emu
  (* English Metric Units per centimeter (`360000`). *)
  val emuPerCm : emu
  (* English Metric Units per millimeter (`36000`). *)
  val emuPerMm : emu
  (* English Metric Units per twip (`635`). *)
  val emuPerTwip : emu

  (* `ptToEmu pt` converts typographic points `pt` to EMU. *)
  val ptToEmu : real -> emu
  (* `emuToPt e` converts EMU `e` to typographic points. *)
  val emuToPt : emu -> real
  (* `inchToEmu i` converts inches `i` to EMU. *)
  val inchToEmu : real -> emu
  (* `emuToInch e` converts EMU `e` to inches. *)
  val emuToInch : emu -> real
  (* `mmToEmu m` converts millimeters `m` to EMU. *)
  val mmToEmu : real -> emu
  (* `emuToMm e` converts EMU `e` to millimeters. *)
  val emuToMm : emu -> real
  (* `twipToEmu tw` converts twips `tw` to EMU. *)
  val twipToEmu : twip -> emu
  (* `emuToTwip e` converts EMU `e` to twips. *)
  val emuToTwip : emu -> twip
  (* `halfPtToPt hp` converts WordprocessingML half-points `hp` to points. *)
  val halfPtToPt : int -> real
  (* `ptToHalfPt pt` converts points `pt` to WordprocessingML half-points. *)
  val ptToHalfPt : real -> int

  (* `degToAngle60000 deg` converts degrees `deg` to DrawingML `1/60000`-degree angle units. *)
  val degToAngle60000 : real -> IntInf.int
  (* `angle60000ToDeg a` converts DrawingML `1/60000`-degree angle units `a` to degrees. *)
  val angle60000ToDeg : IntInf.int -> real
  (* `fracToPct1000 f` converts a fraction `f` (`1.0` = 100%) to DrawingML `1/1000`-percent units. *)
  val fracToPct1000 : real -> IntInf.int
  (* `pct1000ToFrac p` converts DrawingML `1/1000`-percent units `p` to a fraction. *)
  val pct1000ToFrac : IntInf.int -> real

  (* `parseUniversalMeasure s` parses `ST_UniversalMeasure` (e.g. `"12.5pt"`, `"1.5in"`, `"20mm"`) to EMU.

     Example: `parseUniversalMeasure "1in" = SOME emuPerInch` *)
  val parseUniversalMeasure : string -> emu option

  (* `parseOnOff s` parses `ST_OnOff` across Transitional (`"1"`/`"0"`/`"true"`/`"false"`/`"on"`/`"off"`) and Strict (`"true"`/`"false"`).

     Example: `parseOnOff "1" = SOME true andalso parseOnOff "false" = SOME false` *)
  val parseOnOff : string -> bool option

  (* `formatOnOff conf b` formats `b` for conformance class `conf`. *)
  val formatOnOff : OoxmlNs.conformance -> bool -> string
end
