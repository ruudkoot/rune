(* W3C SVG 1.1 and CSS Transforms 1 transform list parsing, serialization, and
   2D affine matrix composition.

   Parses both unitless SVG 1.1 transform lists (`matrix`, `translate`, `scale`,
   `rotate`, `skewX`, `skewY`) and CSS Transforms 1 unit syntax (`px`, `deg`,
   `grad`, `rad`, `turn`), composes transform lists left-to-right per SVG 1.1
   section 7.6, and formats SVG 1.1-compatible unitless output.

   Area: Graphics *)
signature SVG_TRANSFORM =
sig
  (* ---- Types and exceptions ---- *)

  (* A single 2D SVG transform function. *)
  datatype transform =
      (* Explicit 2D affine transformation matrix `matrix(a b c d e f)`. *)
      Matrix of Geom2d.matrix
      (* Translation by `tx` and optional `ty` (defaulting to `0.0`). *)
    | Translate of real * real option
      (* Scaling by `sx` and optional `sy` (defaulting to `sx`). *)
    | Scale of real * real option
      (* Rotation by `angleDeg` degrees around optional pivot `(cx, cy)` (defaulting to origin). *)
    | Rotate of {angleDeg : real, center : (real * real) option}
      (* Horizontal skew along the X axis by angle in degrees. *)
    | SkewX of real
      (* Vertical skew along the Y axis by angle in degrees. *)
    | SkewY of real

  (* An ordered list of SVG 2D transforms composed left-to-right. *)
  type t = transform list

  (* Raised by `parse` on invalid transform syntax, unknown functions, wrong arities, or unsupported units. *)
  exception TransformError of {offset : int, message : string}

  (* ---- Parsing, serialization, and composition ---- *)

  (* `parse s` parses an SVG 1.1 or CSS Transforms 1 transform list from `s`.

     Accepts unitless SVG 1.1 arguments as well as `px` lengths on `translate`
     and `rotate` pivots, and `deg`, `grad`, `rad`, or `turn` angles on
     `rotate`, `skewX`, and `skewY`.

     Raises: `TransformError` on syntax errors, invalid units, or wrong argument counts.

     Example: `case parse "translate(10px, -20px) rotate(0.25turn)" of [Translate (tx, SOME ty), Rotate {angleDeg, center = NONE}] => Real.== (tx, 10.0) andalso Real.== (ty, ~20.0) andalso Real.== (angleDeg, 90.0) | _ => false` *)
  val parse : string -> t

  (* `toString ts` formats transform list `ts` as SVG 1.1 unitless syntax at default precision.

     Raises: `SvgNum.SvgNumberError` if any numeric parameter is non-finite.

     Example: `toString [Translate (10.0, SOME (~5.0)), Rotate {angleDeg = 45.0, center = SOME (50.0, 50.0)}] = "translate(10 -5) rotate(45 50 50)"` *)
  val toString : t -> string

  (* `toStringWith prec ts` formats transform list `ts` as SVG 1.1 unitless syntax at precision `prec`.

     Raises: `SvgNum.SvgNumberError` if any numeric parameter is non-finite.

     Example: `toStringWith 2 [Scale (1.234, NONE), SkewX (~30.0)] = "scale(1.23) skewX(-30)"` *)
  val toStringWith : int -> t -> string

  (* `toMatrix ts` composes `ts` left-to-right into a single `Geom2d.matrix` per SVG 1.1 section 7.6.

     `toMatrix [t1, t2, ..., tn]` computes `M1 * M2 * ... * Mn`, returning
     `Geom2d.identity` for `[]`.

     Example: `Real.== (#x (Geom2d.applyPoint (toMatrix (parse "translate(10 0) scale(2)"), Geom2d.pt (3.0, 0.0))), 16.0)` *)
  val toMatrix : t -> Geom2d.matrix
end
