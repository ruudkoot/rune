(* Human / Pint / SI expression parser and multi-style formatter for units and
   quantities.

   Supports ASCII, Unicode superscripts and symbols, `lib/pretty` documents,
   LaTeX math, LaTeX `siunitx` (`\qty{...}{...}`), UCUM, UDUNITS-2, mixed
   compound quantities (`5 ft 11 in`), and metrological uncertainty notation.

   Area: Science and engineering *)
signature UNIT_FORMAT =
sig
  (* Output notation style for units and quantities. *)
  datatype style =
      StyleAscii    (* 7-bit ASCII notation (`"m/s^2"`, `"degC"`, `"um"`, `"ohm"`). *)
    | StyleUnicode  (* Rich UTF-8 notation (`m*s^-2` with middle dot, superscripts, degree/mu/ohm). *)
    | StyleLatex    (* LaTeX math mode (`"\\mathrm{m\\cdot s^{-2}}"`). *)
    | StyleSiunitx  (* LaTeX `siunitx` macros (`"\\qty{9.81}{\\metre\\per\\second\\squared}"`). *)
    | StyleUcum     (* Canonical UCUM v2.1 case-sensitive notation (`"m.s-2"`). *)
    | StyleUdunits  (* Canonical UDUNITS-2 notation (`"m s-2"`). *)

  (* Display style for `UncertainQuantity.t` values. *)
  datatype unc_style =
      UncParen          (* Concise PDG/CODATA parenthesis notation (`"1.234(56) m/s"`). *)
    | UncPlusMinus      (* UTF-8 plus-minus notation. *)
    | UncPlusMinusAscii (* 7-bit ASCII `"+/-"` notation (`"1.234 +/- 0.056 m/s"`). *)

  (* Formatting options for units, dimensions, and quantities. *)
  type fmt_config = {
    style : style,          (* Target output notation style. *)
    sigDigits : int option, (* Optional significant-digit count (`NONE` uses shortest round-trip). *)
    uncStyle : unc_style,   (* Uncertainty formatting convention. *)
    uncDigits : int,        (* Significant uncertainty digits for `UncParen` (`1` or `2`). *)
    useSlash : bool,        (* Render negative powers with `/` (`"m/s"`) instead of `"m*s^-1"`. *)
    showKind : bool         (* Append ISO 80000 kind annotation when non-plain. *)
  }

  (* Default ASCII-safe configuration (`StyleAscii`, `useSlash = true`, `uncDigits = 2`, `showKind = false`). *)
  val defaultConfig : fmt_config

  (* Default Unicode publication configuration (`StyleUnicode`, `UncPlusMinus`). *)
  val unicodeConfig : fmt_config

  (* Default LaTeX `siunitx` configuration (`StyleSiunitx`). *)
  val siunitxConfig : fmt_config

  (* ---- Parsing (Human / Pint / Unicode / Mixed Units) ---- *)

  (* `parseUnit text` parses a human/Pint/SI unit expression against `UnitRegistry.default` (accepting ASCII and UTF-8 superscripts/symbols). *)
  val parseUnit : string -> Unit.t

  (* `parseUnitWith {registry, limits} text` parses a unit expression against `registry` under DoS `limits`. *)
  val parseUnitWith : {registry : UnitRegistry.t, limits : UnitLimits.t} -> string -> Unit.t

  (* `parseQuantity text` parses `"value unit"` (e.g., `"9.80665 m/s^2"`, `"60 mph"`, `"25 degC"` rejected for affine) into `Quantity.t`. *)
  val parseQuantity : string -> Quantity.t

  (* `parseQuantityWith {registry, limits} text` parses a linear quantity against `registry` under `limits`. *)
  val parseQuantityWith : {registry : UnitRegistry.t, limits : UnitLimits.t} -> string -> Quantity.t

  (* `parsePoint text` parses an affine or linear absolute quantity such as `"25 degC"` or `"68 degF"` into `Quantity.point`. *)
  val parsePoint : string -> Quantity.point

  (* `parseExact text` parses an exact decimal or rational quantity `"p/q unit"` into `ExactQuantity.t`. *)
  val parseExact : string -> ExactQuantity.t

  (* `parseUncertain text` parses `"1.234(56) m/s"` or `"1.234 +/- 0.056 m/s"` into `UncertainQuantity.t`. *)
  val parseUncertain : string -> UncertainQuantity.t

  (* `parseMixed text` parses a compound mixed-unit string such as `"5 ft 11.5 in"` or `"2 h 30 min 15 s"` into a list of `Quantity.t` terms. *)
  val parseMixed : string -> Quantity.t list

  (* ---- Formatting ---- *)

  (* `formatUnit cfg u` renders `u` according to `cfg`. *)
  val formatUnit : fmt_config -> Unit.t -> string

  (* `formatDimension cfg d` renders `d` according to `cfg`. *)
  val formatDimension : fmt_config -> Dimension.t -> string

  (* `formatQuantity cfg q` renders `q` according to `cfg`. *)
  val formatQuantity : fmt_config -> Quantity.t -> string

  (* `formatPoint cfg p` renders affine point `p` according to `cfg`. *)
  val formatPoint : fmt_config -> Quantity.point -> string

  (* `formatExact cfg q` renders exact rational quantity `q` according to `cfg`. *)
  val formatExact : fmt_config -> ExactQuantity.t -> string

  (* `formatUncertain cfg q` renders uncertain quantity `q` according to `cfg`. *)
  val formatUncertain : fmt_config -> UncertainQuantity.t -> string

  (* `formatMixed cfg parts` renders a mixed-unit decomposition such as `"5 ft 11.65 in"`. *)
  val formatMixed : fmt_config -> Quantity.t list -> string

  (* `prettyUnit cfg u` builds a Wadler-Lindig `unit Pretty.doc` for `u`. *)
  val prettyUnit : fmt_config -> Unit.t -> unit Pretty.doc

  (* `prettyQuantity cfg q` builds a `unit Pretty.doc` for `q`. *)
  val prettyQuantity : fmt_config -> Quantity.t -> unit Pretty.doc

  (* `prettyUncertain cfg q` builds a `unit Pretty.doc` for `q`. *)
  val prettyUncertain : fmt_config -> UncertainQuantity.t -> unit Pretty.doc
end
