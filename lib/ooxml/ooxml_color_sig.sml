(* DrawingML, WordprocessingML, and SpreadsheetML color model, all 28 DrawingML
   color transforms, Theme color/font/format schemes, and `lib/color` bridge.

   Area: Data formats *)
signature OOXML_COLOR =
sig
  (* DrawingML Theme color scheme slots (`ST_SchemeColorVal`). *)
  datatype scheme_slot =
      Dk1 | Lt1 | Dk2 | Lt2
    | Accent1 | Accent2 | Accent3 | Accent4 | Accent5 | Accent6
    | Hlink | FolHlink
    | Bg1 | Tx1 | Bg2 | Tx2 | PhClr

  (* All 28 ECMA-376 section 20.1.2.3 DrawingML color transform modifiers. *)
  datatype color_transform =
      Tint of real | Shade of real
    | Alpha of real | AlphaMod of real | AlphaOff of real
    | Hue of real | HueMod of real | HueOff of real
    | Sat of real | SatMod of real | SatOff of real
    | Lum of real | LumMod of real | LumOff of real
    | Red of real | RedMod of real | RedOff of real
    | Green of real | GreenMod of real | GreenOff of real
    | Blue of real | BlueMod of real | BlueOff of real
    | Comp | Inv | Gray | Gamma | InvGamma

  (* Unified OOXML color specification. *)
  datatype color_spec =
      Srgb of string * color_transform list
    | Scrgb of {r : real, g : real, b : real, transforms : color_transform list}
    | Hsl of {h : real, s : real, l : real, transforms : color_transform list}
    | Preset of string * color_transform list
    | System of {name : string, lastClr : string option, transforms : color_transform list}
    | Scheme of scheme_slot * color_transform list
    | ExcelIndexed of int * real option

  (* Major or minor font collection inside `theme/theme1.xml`. *)
  type font_collection = {
    latin : string,
    eastAsia : string,
    complexScript : string,
    scripts : (string * string) list
  }

  (* Parsed DrawingML Theme (`a:theme`). *)
  type theme = {
    name : string,
    clrSchemeName : string,
    colors : (scheme_slot * color_spec) list,
    fontSchemeName : string,
    majorFont : font_collection,
    minorFont : font_collection,
    raw : Xml.document option
  }

  (* Color map remapping logical `bg1`/`tx1`/`bg2`/`tx2` slots onto theme slots. *)
  type color_map = (scheme_slot * scheme_slot) list

  (* Standard Office theme (`Office` palette + `Calibri`/`Calibri Light`). *)
  val defaultOfficeTheme : theme

  (* `parseTheme doc` parses `a:theme` (`theme/theme1.xml`). *)
  val parseTheme : Xml.document -> theme

  (* `writeTheme conf th` serializes `th` into a schema-valid `a:theme` XML document. *)
  val writeTheme : OoxmlNs.conformance -> theme -> Xml.document

  (* `parseColorElement el` parses any DrawingML color element (`a:srgbClr`, `a:schemeClr`, `a:prstClr`, etc.). *)
  val parseColorElement : Xml.element -> color_spec option

  (* `writeColorElement conf spec` serializes `spec` into a DrawingML color element. *)
  val writeColorElement : OoxmlNs.conformance -> color_spec -> Xml.element

  (* `resolve ctx spec` evaluates theme lookup, color mapping, Excel tinting,
     and all 28 DrawingML transforms directly into `lib/color` `Color.t`.

     Example: `Color.toHex6 (resolve {theme = NONE, colorMap = [], phClr = NONE} (Srgb ("4472C4", []))) = "#4472c4"` *)
  val resolve : {theme : theme option, colorMap : color_map, phClr : Color.t option} -> color_spec -> Color.t

  (* `presetColor name` resolves any of the 140 DrawingML `ST_PresetColorVal` names to `Color.t`. *)
  val presetColor : string -> Color.t option

  (* `excelIndexedColor idx` resolves legacy 64-entry Excel indexed color palette (`0..63`) to `Color.t`. *)
  val excelIndexedColor : int -> Color.t option
end
