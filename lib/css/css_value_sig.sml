(* CSS Values and Units Level 3 and Level 4 parsing, dimensional math
   evaluation (`calc`, `min`, `max`, `clamp`), formatting, and shorthand
   expansion.

   Supports all CSS absolute, font-relative, viewport-relative, and percentage
   length units (`1in = 96px = 2.54cm = 25.4mm = 72pt = 6pc = 101.6Q`), angles,
   times, frequencies, resolutions, URLs, colors (via `Color`), numeric lists,
   and shorthand expansion for SVG and core CSS properties.

   Area: Text and terminals *)
signature CSS_VALUE =
sig
  (* ---- Units and CSS-wide keywords ---- *)

  (* CSS absolute, font-relative, viewport-relative, and percentage length
     units. *)
  datatype length_unit =
      Px | Pt | Pc | Mm | Cm | In | Q
    | Em | Ex | Ch | Rem | Lh
    | Vw | Vh | Vmin | Vmax
    | Percent

  (* CSS angle units (`deg`, `grad`, `rad`, `turn`). *)
  datatype angle_unit = Deg | Grad | Rad | Turn

  (* CSS duration units (`s`, `ms`). *)
  datatype time_unit = Sec | Ms

  (* CSS frequency units (`Hz`, `kHz`). *)
  datatype freq_unit = Hz | KHz

  (* CSS resolution units (`dpi`, `dpcm`, `dppx`). *)
  datatype res_unit = Dpi | Dpcm | Dppx

  (* CSS-wide property keywords valid on every property. *)
  datatype css_wide = Initial | Inherit | Unset | Revert

  (* ---- Math expressions and lengths ---- *)

  (* AST of CSS `calc()`, `min()`, `max()`, and `clamp()` math expressions. *)
  datatype calc_expr =
      CalcNum of real
    | CalcLen of real * length_unit
    | CalcAngle of real * angle_unit
    | CalcAdd of calc_expr * calc_expr
    | CalcSub of calc_expr * calc_expr
    | CalcMul of calc_expr * calc_expr
    | CalcDiv of calc_expr * calc_expr
    | CalcMin of calc_expr list
    | CalcMax of calc_expr list
    | CalcClamp of calc_expr * calc_expr * calc_expr

  (* A parsed CSS length, percentage, or math length expression. *)
  datatype length =
      ZeroLen
    | DimLen of real * length_unit
    | CalcLength of calc_expr

  (* Context used by `resolveLengthPx` to convert relative and physical lengths
     into CSS pixels. *)
  type resolve_env = {
    dpi : real,
    fontSizePx : real,
    rootFontSizePx : real,
    viewportWidthPx : real,
    viewportHeightPx : real,
    percentBasePx : real
  }

  (* Default resolution context: 96 dpi, 16px font and root font sizes,
     800x600px viewport, and 100px percentage base.

     Example: `Real.== (#dpi defaultEnv, 96.0)` *)
  val defaultEnv : resolve_env

  (* ---- Parsing, resolution, and formatting ---- *)

  (* `parseCssWide vals` parses a CSS-wide keyword (`initial`, `inherit`,
     `unset`, or `revert`), case-insensitively.

     Example: `parseCssWide (CssSyntax.parseComponentValues "INHERIT") = SOME Inherit` *)
  val parseCssWide : CssSyntax.component_value list -> css_wide option

  (* `parseLength vals` parses a strict CSS length, percentage, `0`, or
     `calc`/`min`/`max`/`clamp` expression.

     Example: `case parseLength (CssSyntax.parseComponentValues "1in") of SOME l => Option.map (fn x => Real.== (x, 96.0)) (resolveLengthPx defaultEnv l) = SOME true | NONE => false` *)
  val parseLength : CssSyntax.component_value list -> length option

  (* `parseLengthOrNumber vals` parses a CSS length as `parseLength` does, and
     also accepts a unitless non-zero number as `Px` for SVG user units.

     Example: `case parseLengthOrNumber (CssSyntax.parseComponentValues "2.5") of SOME l => Option.map (fn x => Real.== (x, 2.5)) (resolveLengthPx defaultEnv l) = SOME true | NONE => false` *)
  val parseLengthOrNumber : CssSyntax.component_value list -> length option

  (* `resolveLengthPx env len` resolves `len` to CSS pixels under `env`, or
     returns `NONE` on dimensional mismatch, division by zero, or non-finite
     results.

     Example: `case parseLength (CssSyntax.parseComponentValues "calc(1in + 4px)") of SOME l => Option.map (fn x => Real.== (x, 100.0)) (resolveLengthPx defaultEnv l) = SOME true | NONE => false` *)
  val resolveLengthPx : resolve_env -> length -> real option

  (* `formatLength len` formats `len` as canonical CSS text using ASCII `-`
     for negative numbers.

     Example: `formatLength (DimLen (~12.5, Px)) = "-12.5px"` *)
  val formatLength : length -> string

  (* `parseAngleDeg vals` parses a CSS angle (`deg`, `grad`, `rad`, `turn`, or
     an angle `calc`/`min`/`max`/`clamp` expression) into degrees.

     Example: `case parseAngleDeg (CssSyntax.parseComponentValues "0.5turn") of SOME d => Real.== (d, 180.0) | NONE => false` *)
  val parseAngleDeg : CssSyntax.component_value list -> real option

  (* `parseTimeSec vals` parses a CSS duration (`s` or `ms`) into seconds.

     Example: `case parseTimeSec (CssSyntax.parseComponentValues "250ms") of SOME t => Real.== (t, 0.25) | NONE => false` *)
  val parseTimeSec : CssSyntax.component_value list -> real option

  (* `parseResolutionDpi vals` parses a non-negative CSS resolution (`dpi`,
     `dpcm`, `dppx`, or `x`) into dots per inch.

     Example: `case parseResolutionDpi (CssSyntax.parseComponentValues "2dppx") of SOME r => Real.== (r, 192.0) | NONE => false` *)
  val parseResolutionDpi : CssSyntax.component_value list -> real option

  (* `parseUrl vals` extracts the target string from an unquoted `url(...)`
     token or quoted `url("...")` function.

     Example: `parseUrl (CssSyntax.parseComponentValues "url(#grad1)") = SOME "#grad1"` *)
  val parseUrl : CssSyntax.component_value list -> string option

  (* `parseColor vals` parses a CSS Color Level 3 or Level 4 value by
     delegating to `Color.parse`.

     Example: `Option.map Color.toHex (parseColor (CssSyntax.parseComponentValues "rebeccapurple")) = SOME "#663399"` *)
  val parseColor : CssSyntax.component_value list -> Color.t option

  (* `parseNumberList vals` parses a whitespace- or comma-separated list of
     CSS numbers.

     Example: `Option.map List.length (parseNumberList (CssSyntax.parseComponentValues "1, 2 3.5")) = SOME 3` *)
  val parseNumberList : CssSyntax.component_value list -> real list option

  (* ---- Shorthand expansion ---- *)

  (* `expandShorthand decl` expands supported CSS and SVG shorthands into
     their constituent longhand declarations, preserving `!important`.

     Handles `marker`, `overflow`, `margin`, `padding`, `font`, `border`,
     `border-width`, `border-color`, and `border-style`. Declarations
     containing `var(...)` or unrecognized properties are returned unchanged.

     Example: `List.length (expandShorthand (hd (CssSyntax.parseDeclarations "marker: url(#dot)"))) = 3` *)
  val expandShorthand : CssSyntax.declaration -> CssSyntax.declaration list
end
