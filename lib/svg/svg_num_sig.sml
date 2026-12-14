(* Finite ASCII numeric formatting and SVG/CSS number and point-list parsing.

   All formatters emit ASCII `-` rather than Standard ML `~`, canonicalize
   negative zero to `"0"`, trim redundant trailing fractional zeros, and reject
   non-finite reals (`NaN`, `+inf`, `-inf`) by raising `SvgNumberError`.

   Area: Graphics *)
signature SVG_NUM =
sig
  (* ---- Exceptions and defaults ---- *)

  (* Raised when a non-finite real (`NaN` or infinity) is passed to a formatter. *)
  exception SvgNumberError of string

  (* Default fractional digit precision used by `format` (6 fractional digits).

     Example: `defaultPrecision = 6` *)
  val defaultPrecision : int

  (* ---- Formatting ---- *)

  (* `format x` formats finite real `x` at `defaultPrecision` with ASCII `-`, trimming trailing zeros.

     Normalizes `~0.0` to `"0"` and switches large magnitudes (`|x| >= 1e15`)
     to compact scientific notation without `~`.

     Raises: `SvgNumberError` if `x` is `NaN` or infinite.

     Example: `format (~12.5) = "-12.5"`

     Example: `format (~0.0) = "0"` *)
  val format : real -> string

  (* `formatWith prec x` formats finite real `x` with `prec` fractional digits and ASCII `-`.

     Precision `prec` is clamped to `[0, 17]`. Trailing fractional zeros and
     any trailing decimal point are stripped, and negative zero becomes `"0"`.

     Raises: `SvgNumberError` if `x` is `NaN` or infinite.

     Example: `formatWith 2 3.14159 = "3.14"`

     Example: `formatWith 0 (~7.6) = "-8"` *)
  val formatWith : int -> real -> string

  (* `formatInt n` formats integer `n` in base 10 using ASCII `-` for negative values.

     Example: `formatInt (~42) = "-42"`

     Example: `formatInt 0 = "0"` *)
  val formatInt : int -> string

  (* ---- Parsing ---- *)

  (* `parse s` parses a single SVG/CSS number from `s`, returning `NONE` on syntax errors or overflow.

     Accepts `[+-]?([0-9]+(\.[0-9]+)?|[0-9]+\.|\.[0-9]+)([eE][+-]?[0-9]+)?` with optional
     surrounding whitespace, rejecting SML `~`, trailing garbage, and non-finite
     values.

     Example: `case parse " -3.5e2 " of SOME x => Real.== (x, ~350.0) | NONE => false`

     Example: `not (isSome (parse "~1.5"))` *)
  val parse : string -> real option

  (* `parseList s` parses an SVG whitespace- or comma-separated list of numbers from `s`.

     Handles packed negative signs (`"10-20"`) and chained decimals (`".5.3"`),
     while rejecting leading, trailing, or doubled commas.

     Example: `case parseList "10-20.5.3" of SOME [a, b, c] => Real.== (a, 10.0) andalso Real.== (b, ~20.5) andalso Real.== (c, 0.3) | _ => false` *)
  val parseList : string -> real list option

  (* `parsePointList s` parses an SVG `points` coordinate pair list into `Geom2d.point` values.

     Returns `NONE` on invalid syntax or an odd number of coordinates.

     Example: `case parsePointList "1,2 3-4" of SOME [p1, p2] => Real.== (#x p1, 1.0) andalso Real.== (#y p2, ~4.0) | _ => false`

     Example: `not (isSome (parsePointList "1 2 3"))` *)
  val parsePointList : string -> Geom2d.point list option

  (* `formatPointList prec pts` formats `pts` as space-separated `"x,y"` pairs at precision `prec`.

     Raises: `SvgNumberError` if any coordinate in `pts` is non-finite.

     Example: `formatPointList 2 [Geom2d.pt (1.0, ~2.5), Geom2d.pt (3.25, 0.0)] = "1,-2.5 3.25,0"` *)
  val formatPointList : int -> Geom2d.point list -> string
end
