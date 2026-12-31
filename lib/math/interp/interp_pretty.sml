(* Pretty-printing layout documents and summaries for `lib/math/interp`.

   Implements: INTERP_PRETTY *)
structure InterpPretty :> INTERP_PRETTY =
struct
  type print_options = {
    precision : int,
    maxItems : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    precision = 6,
    maxItems = 8,
    lineWidth = 80
  }

  fun fmtReal (opts : print_options) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (1, Int.min (16, #precision opts))
        val raw = Real.fmt (StringCvt.GEN (SOME p)) x
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun fmtRealVec (opts : print_options) (v : RealVector.vector) : unit Pretty.doc =
    let
      val n = RealVector.length v
      val lim = Int.max (1, #maxItems opts)
      val items =
        if n <= lim then
          List.tabulate (n, fn i => Pretty.text (fmtReal opts (RealVector.sub (v, i))))
        else
          let
            val headN = Int.max (1, lim div 2)
            val tailN = Int.max (1, lim - headN)
          in
            List.tabulate (headN, fn i => Pretty.text (fmtReal opts (RealVector.sub (v, i))))
            @ [Pretty.ellipsis]
            @ List.tabulate (tailN, fn i => Pretty.text (fmtReal opts (RealVector.sub (v, n - tailN + i))))
          end
    in
      Pretty.sequence {opening = "[", closing = "]", separator = ","} items
    end

  fun fmtInterval (opts : print_options) (lo : real, hi : real) : string =
    "[" ^ fmtReal opts lo ^ ", " ^ fmtReal opts hi ^ "]"

  fun mkSummary (title : string, fields : (string * unit Pretty.doc) list) : unit Pretty.doc =
    let
      val kvDocs =
        List.map (fn (k, v) => Pretty.concat [Pretty.text (k ^ "="), v]) fields
    in
      Pretty.group (Pretty.concat [
        Pretty.text title,
        Pretty.sequence {opening = "(", closing = ")", separator = ","} kvDocs
      ])
    end

  fun doc1d (opts : print_options) (p : Interp1d.t) : unit Pretty.doc =
    mkSummary ("Interp1d", [
      ("kind", Pretty.text (Interp1d.kindName p)),
      ("domain", Pretty.text (fmtInterval opts (Interp1d.domain p)))
    ])

  fun docGrid (opts : print_options) (g : InterpGrid.t) : unit Pretty.doc =
    let
      val shpStr = "[" ^ String.concatWith ", " (List.map Int.toString (InterpGrid.shape g)) ^ "]"
    in
      mkSummary ("InterpGrid", [
        ("method", Pretty.text (InterpGrid.methodName g)),
        ("dim", Pretty.text (Int.toString (InterpGrid.dim g))),
        ("shape", Pretty.text shpStr),
        ("precision", Pretty.text (Int.toString (#precision opts)))
      ])
    end

  fun docScattered (_ : print_options) (s : InterpScattered.t) : unit Pretty.doc =
    mkSummary ("InterpScattered", [
      ("method", Pretty.text (InterpScattered.methodName s)),
      ("dim", Pretty.text (Int.toString (InterpScattered.dim s))),
      ("points", Pretty.text (Int.toString (InterpScattered.numPoints s)))
    ])

  fun docCurve (opts : print_options) (c : BSplineFit.curve) : unit Pretty.doc =
    mkSummary ("BSplineCurve", [
      ("degree", Pretty.text (Int.toString (BSplineFit.curveDegree c))),
      ("knots", Pretty.text (Int.toString (RealVector.length (BSplineFit.curveKnots c)))),
      ("domain", Pretty.text (fmtInterval opts (BSplineFit.curveDomain c))),
      ("rss", Pretty.text (fmtReal opts (BSplineFit.curveResidual c))),
      ("coeffs", fmtRealVec opts (BSplineFit.curveCoeffs c))
    ])

  fun docSurface (opts : print_options) (s : BSplineFit.surface) : unit Pretty.doc =
    let
      val (dx, dy) = BSplineFit.surfaceDegrees s
      val (xr, yr) = BSplineFit.surfaceDomain s
    in
      mkSummary ("BSplineSurface", [
        ("degrees", Pretty.text ("(" ^ Int.toString dx ^ ", " ^ Int.toString dy ^ ")")),
        ("xDomain", Pretty.text (fmtInterval opts xr)),
        ("yDomain", Pretty.text (fmtInterval opts yr)),
        ("rss", Pretty.text (fmtReal opts (BSplineFit.surfaceResidual s)))
      ])
    end

  fun docCheb1d (opts : print_options) (p : ChebFit.poly1d) : unit Pretty.doc =
    mkSummary ("ChebPoly1d", [
      ("degree", Pretty.text (Int.toString (ChebFit.degree1d p))),
      ("domain", Pretty.text (fmtInterval opts (ChebFit.domain1d p))),
      ("coeffs", fmtRealVec opts (ChebFit.coeffs1d p))
    ])

  fun docCheb2d (opts : print_options) (p : ChebFit.poly2d) : unit Pretty.doc =
    let
      val (dx, dy) = ChebFit.degrees2d p
      val (xr, yr) = ChebFit.domain2d p
    in
      mkSummary ("ChebPoly2d", [
        ("degrees", Pretty.text ("(" ^ Int.toString dx ^ ", " ^ Int.toString dy ^ ")")),
        ("xDomain", Pretty.text (fmtInterval opts xr)),
        ("yDomain", Pretty.text (fmtInterval opts yr))
      ])
    end

  fun docRemez (opts : print_options) (r : MinimaxFit.remez_result) : unit Pretty.doc =
    mkSummary ("RemezResult", [
      ("degree", Pretty.text (Int.toString (ChebFit.degree1d (#poly r)))),
      ("maxError", Pretty.text (fmtReal opts (#maxError r))),
      ("levelError", Pretty.text (fmtReal opts (#levelError r))),
      ("iterations", Pretty.text (Int.toString (#iterations r))),
      ("converged", Pretty.text (Bool.toString (#converged r)))
    ])

  fun docRational (opts : print_options) (r : RationalApprox.t) : unit Pretty.doc =
    let
      val (m, n) = RationalApprox.degrees r
      val kStr = case RationalApprox.kind r of RationalApprox.ReprPade => "pade" | RationalApprox.ReprAaa => "aaa"
    in
      mkSummary ("RationalApprox", [
        ("kind", Pretty.text kStr),
        ("degrees", Pretty.text ("(" ^ Int.toString m ^ ", " ^ Int.toString n ^ ")")),
        ("maxError", Pretty.text (fmtReal opts (RationalApprox.maxError r)))
      ])
    end

  fun docRationalComplex (opts : print_options) (r : RationalApprox.complex_t) : unit Pretty.doc =
    let
      val nSupport =
        case RationalApprox.aaaComplexData r of
          SOME {nodes, ...} => Vector.length nodes
        | NONE => 0
    in
      mkSummary ("RationalApproxComplex", [
        ("support", Pretty.text (Int.toString nSupport)),
        ("maxError", Pretty.text (fmtReal opts (RationalApprox.maxErrorComplex r)))
      ])
    end

  fun renderDef (d : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, #lineWidth defaultOptions)) d

  fun toString1d p = renderDef (doc1d defaultOptions p)
  fun toStringGrid g = renderDef (docGrid defaultOptions g)
  fun toStringScattered s = renderDef (docScattered defaultOptions s)
  fun toStringCurve c = renderDef (docCurve defaultOptions c)
  fun toStringSurface s = renderDef (docSurface defaultOptions s)
  fun toStringCheb1d p = renderDef (docCheb1d defaultOptions p)
  fun toStringCheb2d p = renderDef (docCheb2d defaultOptions p)
  fun toStringRemez r = renderDef (docRemez defaultOptions r)
  fun toStringRational r = renderDef (docRational defaultOptions r)
  fun toStringRationalComplex r = renderDef (docRationalComplex defaultOptions r)
end
