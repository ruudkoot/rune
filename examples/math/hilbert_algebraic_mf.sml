(* Standalone Rune-only example: Hilbert, Bianchi, & Orthogonal/Unitary
   Algebraic Modular Forms via Eichler Orders and Kneser p-Neighbors:
     - Hilbert modular forms over F = Q(sqrt(5)) (`HilbertMF`):
         * Level (1), parallel weight [2, 2]: h = 1, w_1 = 60, certified
           Eichler mass 1/60, cuspidalDimension = 0
         * Level p_31 = (9 + 16*w) (LMFDB 2.2.5.1-31.1-a), weight [2, 2]:
           certified Eichler mass 8/15 = sum 1/w_i, 1-dim cusp space,
           unit-weighted self-adjoint Hecke operators T_p4, T_p5, T_p9,
           Hecke commutativity, Atkin-Lehner W_{p_31}^2 = I, and direct
           verification of all 3 Hecke eigenvalues a_p against exact point
           counting #E(F_p) on the conductor-31 elliptic curve
           E : y^2 + x*y + w*y = x^3 - (1 + w)*x^2
     - Bianchi modular forms over K = Q(sqrt(-3)) (`BianchiMF`):
         * Level (1) & level p_7: cuspidalDimension = 0
         * Cremona non-base-change level p_73 (LMFDB 2.0.3.1-73.1-a):
           1-dim cusp space, commuting Hecke operators T_q3, T_q4, T_q7a,
           T_q7b, Atkin-Lehner involution W_{p_73}^2 = I, and Hasse bounds
         * Base-change level (5)*p_3 (norm 75, 15a1 base change): 1-dim cusp
           space, commuting Atkin-Lehner involutions W_{p_3}, W_{(5)}, and
           exact base-change eigenvalues a_p4 = -3, a_p7 = 0
     - V2.29 orthogonal & unitary algebraic modular forms (`AlgMF`,
       `BrandtMod`, `LatticeExt`):
         * Ternary Gross even lattice [[2,0,0],[0,2,1],[0,1,6]] (det 22,
           half-disc 11): exact Jacquet-Langlands correspondence between
           Kneser p-neighbor Hecke operators on AlgMF and BrandtMod(11, 1)
           / classical elliptic curve 11a1 (a_3 = -1, a_5 = 1, a_7 = -2),
           matching Eichler trace formula and q-expansion
         * Quaternary even lattice of discriminant 121 (3 genus classes with
           |Aut| = 24, 32, 72, exact Smith-Minkowski-Siegel mass 25/288):
           Conway-Sloane genus verification, Kneser p-neighbor operators
           T_2, T_3, T_5, and higher isotropic T_{2,2}, Petersson
           self-adjointness W*T_p = T_p^T*W, exact Hecke commutativity,
           and cuspidal eigenform decomposition certifying Sym^2(M_2(11))
           functorial lifts (a_p(11a1)^2 and (p+1)*a_p(11a1))
         * Unitary algebraic modular form on Hermitian diag(1, 5) over Z[i]:
           unitary Kneser Hecke operators T_3, T_7, Petersson
           self-adjointness, Hecke commutativity, and eigenform structure
     - Validated SVG 2 2-panel Hecke-eigenvalue & Kneser-neighbor/mass
       figure + JSON + Markdown report export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure HilbertAlgebraicMfExample =
struct
  structure Z = IntInf
  structure R = Rational
  structure RP = RatPoly
  structure IM = IntMat
  structure RM = RatMat
  structure FF = FiniteField
  structure LE = LatticeExt
  structure HM = HilbertMF
  structure BM = BianchiMF
  structure AM = AlgMF
  structure BR = BrandtMod

  fun z (n : int) : Z.int = Z.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("hilbert_algebraic_mf failed: " ^ msg)

  fun unwrapDecided (label : string, d : ('a, 'p) MathError.decision) : 'a =
    case d of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        raise Fail ("hilbert_algebraic_mf undetermined in " ^ label ^ ": " ^ reason)

  fun intMat (rows : int list list) : IM.t =
    IM.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun matTrace (m : RM.t) : R.t =
    let
      val n = RM.rows m
      fun loop (i, acc) =
        if i >= n then acc else loop (i + 1, R.+ (acc, RM.sub (m, i, i)))
    in
      loop (0, R.zero)
    end

  fun diagRatMat (ws : R.t vector) : RM.t =
    let
      val n = Vector.length ws
    in
      RM.fromRows (Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then Vector.sub (ws, i) else R.zero)))
    end

  fun isWeightedSelfAdjoint (ws : R.t vector, opMat : RM.t) : bool =
    let
      val w = diagRatMat ws
    in
      RM.mul (w, opMat) = RM.mul (RM.transpose opMat, w)
    end

  fun commutes (a : RM.t, b : RM.t) : bool =
    RM.mul (a, b) = RM.mul (b, a)

  fun isInvolution (w : RM.t) : bool =
    RM.mul (w, w) = RM.identity (RM.rows w)

  (* Extract exact eigenvalue lambda of column-acting operator opMat on 1D
     subspace spanned by the single row of basisMat, verifying opMat * v = lambda * v. *)
  fun restrictEigenval (label : string, basisMat : RM.t, opMat : RM.t) : R.t =
    let
      val () = need (RM.rows basisMat = 1, label ^ ": expected 1D eigenform basis")
      val v = RM.transpose basisMat
      val w = RM.mul (opMat, v)
      val n = RM.rows v
      fun findPivot i =
        if i >= n then raise Fail (label ^ ": zero eigenvector")
        else
          let val vi = RM.sub (v, i, 0) in
            if not (R.isZero vi) then (i, vi) else findPivot (i + 1)
          end
      val (piv, vp) = findPivot 0
      val lam = R./ (RM.sub (w, piv, 0), vp)
      val () = need (w = RM.scale (lam, v), label ^ ": basis vector not an eigenvector")
    in
      lam
    end

  fun sortInfList (xs : Z.int list) : Z.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if Z.<= (x, y) then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun vecToList (v : 'a vector) : 'a list =
    Vector.foldr (op ::) [] v

  fun fmtIntList (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun fmtInfList (xs : Z.int list) : string =
    "[" ^ String.concatWith ", " (List.map Z.toString xs) ^ "]"

  fun fmtRatList (xs : R.t list) : string =
    "[" ^ String.concatWith ", " (List.map R.toString xs) ^ "]"

  fun fmtRatMat (m : RM.t) : string =
    let
      val rows = vecToList (RM.toRows m)
      fun fmtRow r = fmtRatList (vecToList r)
    in
      "[" ^ String.concatWith "; " (List.map fmtRow rows) ^ "]"
    end

  fun fmtLinearMinPoly (varName : string, lam : R.t) : string =
    if R.isZero lam then varName
    else if R.sign lam > 0 then varName ^ " - " ^ R.toString lam
    else varName ^ " + " ^ R.toString (R.abs lam)

  fun ratToReal (r : R.t) : real =
    Real.fromLargeInt (R.num r) / Real.fromLargeInt (R.den r)

  fun ratPolyConst (p : RP.t) : R.t =
    if RP.isZero p then R.zero else RP.coeff (p, 0)

  fun primeIdealNorm (k : Nf.t, idl : Ideal.t) : Z.int =
    R.num (Ideal.norm (k, idl))

  fun firstPrimeAbove (k : Nf.t, p : int) : Ideal.t =
    Ideal.fromPrime (k, List.hd (Ideal.primeDec (k, z p, NONE)))

  fun primesAbove (k : Nf.t, p : int) : Ideal.t list =
    List.map (fn pr => Ideal.fromPrime (k, pr)) (Ideal.primeDec (k, z p, NONE))

  (* Exact Hasse-Ramanujan bound check: a_p^2 <= 4 * N(p). *)
  fun hasseBoundOk (ap : R.t, normP : Z.int) : bool =
    R.<= (R.* (ap, ap), R.fromIntInf (Z.* (z 4, normP)))

  (* Direct exact point counting #E(F_pr) for Weierstrass elliptic curve
     y^2 + a1*x*y + a3*y = x^3 + a2*x^2 + a4*x + a6 over residue field O_K / pr. *)
  fun countCurvePointsModPr (k : Nf.t, pr : Nf.prime_ideal,
                             a1 : Nf.elt, a2 : Nf.elt, a3 : Nf.elt,
                             a4 : Nf.elt, a6 : Nf.elt) : Z.int =
    let
      val mp = Nf.modPrInit (k, pr)
      val p = #p pr
      val f = #f pr
      val ff =
        if f = 1 then FF.init (p, 1)
        else
          let
            val ffTmp = FF.init (p, f)
            val tElt = FF.fromCoeffs (ffTmp, Vector.fromList [z 0, z 1])
            val genK = Nf.modPrLift (k, tElt, mp)
            val genFPow = Nf.eltPowModPr (k, genK, z f, mp)
            val remFF = Nf.modPr (k, genFPow, mp)
            val remCs = FF.toCoeffs (ffTmp, remFF)
            val modCs = Vector.tabulate (f + 1, fn i =>
              if i = f then z 1
              else
                let
                  val ci = if i < Vector.length remCs then Vector.sub (remCs, i) else z 0
                  val r = Z.rem (Z.~ ci, p)
                in
                  if Z.< (r, z 0) then Z.+ (r, p) else r
                end)
          in
            FF.fromPoly (p, modCs)
          end
      val ffBase = FF.init (p, f)
      fun red x =
        let val cs = FF.toCoeffs (ffBase, Nf.modPr (k, x, mp)) in
          FF.fromCoeffs (ff, cs)
        end
      val c1 = red a1
      val c2 = red a2
      val c3 = red a3
      val c4 = red a4
      val c6 = red a6
      val pInt = Z.toInt p
      fun genElems 0 = [[]]
        | genElems d =
            let val rest = genElems (d - 1) in
              List.concat (List.tabulate (pInt, fn c =>
                List.map (fn xs => z c :: xs) rest))
            end
      val allElts = List.map (fn cs => FF.fromCoeffs (ff, Vector.fromList cs)) (genElems f)
      fun add (u, v) = FF.add (ff, u, v)
      fun mul (u, v) = FF.mul (ff, u, v)
      val affineCount = List.foldl (fn (x, accX) =>
        let
          val x2 = mul (x, x)
          val x3 = mul (x2, x)
          val rhs = add (add (x3, mul (c2, x2)), add (mul (c4, x), c6))
        in
          List.foldl (fn (y, accY) =>
            let
              val lhs = add (add (mul (y, y), mul (mul (c1, x), y)), mul (c3, y))
            in
              if lhs = rhs then accY + 1 else accY
            end) accX allElts
        end) 0 allElts
    in
      z (affineCount + 1)
    end

  fun curveApModPr (k : Nf.t, pr : Nf.prime_ideal,
                    a1 : Nf.elt, a2 : Nf.elt, a3 : Nf.elt,
                    a4 : Nf.elt, a6 : Nf.elt) : R.t =
    let
      fun powZ (b, e) = if e <= 0 then z 1 else Z.* (b, powZ (b, e - 1))
      val qNorm = powZ (#p pr, #f pr)
      val pts = countCurvePointsModPr (k, pr, a1, a2, a3, a4, a6)
    in
      R.fromIntInf (Z.- (Z.+ (qNorm, z 1), pts))
    end

  fun intListJson (xs : int list) : Json.value =
    Json.Array (List.map Json.int xs)

  fun infListJson (xs : Z.int list) : Json.value =
    Json.Array (List.map Json.intInf xs)

  fun ratMatJson (m : RM.t) : Json.value =
    Json.Array (List.map (fn row =>
      Json.Array (List.map (fn c => Json.String (R.toString c)) (vecToList row)))
      (vecToList (RM.toRows m)))

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  (* Build a validated 2-panel SVG 2 visualization:
       Left panel:  Exact rational Hecke eigenvalues a_p across Hilbert
                    (2.2.5.1-31.1-a), Bianchi (2.0.3.1-73.1-a), and
                    Gross Ternary / BrandtMod(11,1) (11a1) with Hasse bounds
       Right panel: Quaternary disc-121 Kneser p-neighbor Hecke matrices
                    T_2 & T_3 (3x3 heatmaps) and Smith-Minkowski-Siegel mass
                    decomposition 1/24 + 1/32 + 1/72 = 25/288 *)
  fun buildSvgFigure (hilbBars : (string * R.t * Z.int) list,
                      bianchiBars : (string * R.t * Z.int) list,
                      grossBars : (string * R.t * Z.int) list,
                      t121_2 : RM.t,
                      t121_3 : RM.t,
                      auts121 : Z.int list,
                      mass121 : R.t) : Svg.document =
    let
      val canvasW = 880.0
      val canvasH = 420.0
      val colBg = Color.fromRgb8 (250, 251, 253)
      val colCard = Color.white
      val colBorder = Color.fromRgb8 (203, 213, 225)
      val colAxis = Color.fromRgb8 (30, 41, 59)
      val colGrid = Color.fromRgb8 (226, 232, 240)
      val colText = Color.fromRgb8 (15, 23, 42)
      val colMuted = Color.fromRgb8 (71, 85, 105)
      val colBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val colOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val colGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val colPurple = Vector.sub (ColorPalette.okabeIto, 6)

      (* Left panel: signed Hecke eigenvalue bar chart with Hasse-Weil envelopes *)
      val p1X = 56.0
      val p1Y = 84.0
      val p1W = 368.0
      val p1H = 248.0
      val taggedBars =
        List.map (fn (lbl, v, np) => (lbl, v, np, colBlue)) hilbBars
        @ List.map (fn (lbl, v, np) => (lbl, v, np, colOrange)) bianchiBars
        @ List.map (fn (lbl, v, np) => (lbl, v, np, colGreen)) grossBars
      val nBars = List.length taggedBars
      val yMax = 8.0
      val yMin = ~8.0
      fun mapY (v : real) : real =
        p1Y + ((yMax - v) / (yMax - yMin)) * p1H
      val yZero = mapY 0.0

      val yTicks = [~8, ~6, ~4, ~2, 0, 2, 4, 6, 8]
      val gridL =
        List.map (fn yv =>
          let
            val py = mapY (Real.fromInt yv)
            val isZero = (yv = 0)
            val lineMods =
              if isZero then [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.3]
              else [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0, SvgBuild.dash [3.0, 3.0]]
          in
            SvgBuild.g [] [
              SvgBuild.line lineMods {x1 = p1X, y1 = py, x2 = p1X + p1W, y2 = py},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = p1X - 7.0, y = py} (Int.toString yv)
            ]
          end) yTicks

      val slotW = p1W / Real.fromInt nBars
      val barW = slotW * 0.56
      val barNodes =
        List.tabulate (nBars, fn idx =>
          let
            val (lbl, ap, np, col) = List.nth (taggedBars, idx)
            val cx = p1X + (Real.fromInt idx + 0.5) * slotW
            val vr = ratToReal ap
            val clampedV = Real.max (yMin, Real.min (yMax, vr))
            val yVal = mapY clampedV
            val topY = Real.min (yZero, yVal)
            val hVal = Real.max (2.0, Real.abs (yVal - yZero))
            val hasse = Real.min (yMax, 2.0 * Math.sqrt (Real.fromLargeInt np))
            val yHPos = mapY hasse
            val yHNeg = mapY (~hasse)
            val valTxtY = if vr >= 0.0 then topY - 5.0 else topY + hVal + 11.0
          in
            SvgBuild.g [] [
              (* Hasse-Weil bracket ticks +/- 2*sqrt(N(p)) *)
              SvgBuild.line [SvgBuild.strokeColor colMuted, SvgBuild.strokeWidth 1.0,
                             SvgBuild.dash [2.0, 2.0]]
                {x1 = cx - barW * 0.55, y1 = yHPos, x2 = cx + barW * 0.55, y2 = yHPos},
              SvgBuild.line [SvgBuild.strokeColor colMuted, SvgBuild.strokeWidth 1.0,
                             SvgBuild.dash [2.0, 2.0]]
                {x1 = cx - barW * 0.55, y1 = yHNeg, x2 = cx + barW * 0.55, y2 = yHNeg},
              SvgBuild.roundedRect [SvgBuild.fillColor col, SvgBuild.strokeColor colAxis,
                                    SvgBuild.strokeWidth 0.6]
                {x = cx - barW * 0.5, y = topY, width = barW, height = hVal, rx = 2.0, ry = 2.0},
              SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
                {x = cx, y = valTxtY} (R.toString ap),
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 8.5, SvgBuild.anchorMiddle]
                {x = cx, y = p1Y + p1H + 15.0} lbl
            ]
          end)

      fun legendChip (x : real, y : real, col : Color.t, label : string) =
        SvgBuild.g [] [
          SvgBuild.roundedRect [SvgBuild.fillColor col]
            {x = x, y = y - 5.0, width = 10.0, height = 10.0, rx = 2.0, ry = 2.0},
          SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                         SvgBuild.fontSize 9.5, SvgBuild.baselineMiddle]
            {x = x + 14.0, y = y} label
        ]

      (* Right panel top: 3x3 Kneser p-neighbor Hecke matrix heatmaps for disc-121 *)
      fun matHeatmap (originX : real, originY : real, heading : string,
                      accent : Color.t, m : RM.t) =
        let
          val n = RM.rows m
          val cellS = 40.0
          val maxEntry =
            let
              fun scan (i, j, mx) =
                if i >= n then mx
                else if j >= n then scan (i + 1, 0, mx)
                else
                  let val v = Real.abs (ratToReal (RM.sub (m, i, j))) in
                    scan (i, j + 1, Real.max (mx, v))
                  end
            in
              Real.max (1.0, scan (0, 0, 0.0))
            end
          val titleNode =
            SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                           SvgBuild.fontSize 11.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
              {x = originX + 26.0 + Real.fromInt n * cellS * 0.5, y = originY} heading
          val colHdrs =
            List.tabulate (n, fn c =>
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
                {x = originX + 26.0 + (Real.fromInt c + 0.5) * cellS, y = originY + 15.0}
                ("L" ^ Int.toString (c + 1)))
          val rowNodes =
            List.tabulate (n, fn r =>
              let
                val ry = originY + 22.0 + Real.fromInt r * cellS
                val lbl =
                  SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                                 SvgBuild.fontSize 9.0, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                    {x = originX + 20.0, y = ry + cellS * 0.5}
                    ("L" ^ Int.toString (r + 1))
                val cells =
                  List.tabulate (n, fn c =>
                    let
                      val v = RM.sub (m, r, c)
                      val vr = Real.abs (ratToReal v)
                      val cx = originX + 26.0 + Real.fromInt c * cellS
                      val fillC =
                        if R.isZero v then Color.fromRgb8 (241, 245, 249)
                        else
                          let val t = Real.min (1.0, vr / maxEntry) in
                            ColorPalette.mix ColorPalette.InterpOklch (0.20 + 0.70 * t)
                              (Color.white, accent)
                          end
                      val txtC = if R.isZero v then colMuted else Color.bestTextColor fillC
                    in
                      SvgBuild.g [] [
                        SvgBuild.roundedRect [SvgBuild.fillColor fillC, SvgBuild.strokeColor colBorder,
                                              SvgBuild.strokeWidth 0.8]
                          {x = cx + 2.0, y = ry + 2.0, width = cellS - 4.0, height = cellS - 4.0,
                           rx = 4.0, ry = 4.0},
                        SvgBuild.text [SvgBuild.fillColor txtC, SvgBuild.fontFamily "sans-serif",
                                       SvgBuild.fontSize 10.5, SvgBuild.fontWeight "bold",
                                       SvgBuild.anchorMiddle, SvgBuild.baselineMiddle]
                          {x = cx + cellS * 0.5, y = ry + cellS * 0.5} (R.toString v)
                      ]
                    end)
              in
                SvgBuild.g [] (lbl :: cells)
              end)
        in
          SvgBuild.g [] (titleNode :: colHdrs @ rowNodes)
        end

      (* Right panel bottom: Smith-Minkowski-Siegel mass stacked bar *)
      val massX = 468.0
      val massY = 290.0
      val massW = 368.0
      val massH = 28.0
      val totalMassR = ratToReal mass121
      val segColors = [colBlue, colOrange, colPurple]
      fun buildMassSegments (_, [], _, acc) = List.rev acc
        | buildMassSegments (idx, aut :: rest, curX, acc) =
            let
              val wi = R.make (z 1, aut)
              val frac = ratToReal wi / totalMassR
              val segW = frac * massW
              val col = List.nth (segColors, idx mod List.length segColors)
              val txtC = Color.bestTextColor col
              val segLbl = "1/" ^ Z.toString aut
              val node =
                SvgBuild.g [] [
                  SvgBuild.rect [SvgBuild.fillColor col, SvgBuild.strokeColor Color.white,
                                 SvgBuild.strokeWidth 1.2]
                    {x = curX, y = massY, width = segW, height = massH},
                  SvgBuild.text [SvgBuild.fillColor txtC, SvgBuild.fontFamily "sans-serif",
                                 SvgBuild.fontSize 10.0, SvgBuild.fontWeight "bold",
                                 SvgBuild.anchorMiddle, SvgBuild.baselineMiddle]
                    {x = curX + segW * 0.5, y = massY + massH * 0.5} segLbl
                ]
            in
              buildMassSegments (idx + 1, rest, curX + segW, node :: acc)
            end
      val massSegNodes = buildMassSegments (0, auts121, massX, [])

      val body = [
        SvgBuild.title "Hilbert, Bianchi, and Orthogonal/Unitary Algebraic Modular Forms",
        SvgBuild.desc "Hecke eigenvalues with Hasse bounds, disc-121 Kneser p-neighbor Hecke matrices, and Smith-Minkowski-Siegel mass decomposition.",
        SvgBuild.rect [SvgBuild.fillColor colBg] {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 26.0}
          "Hilbert, Bianchi & Algebraic Modular Forms: Hecke Operators & Mass",

        (* Left card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 16.0, y = 44.0, width = 420.0, height = 358.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 226.0, y = 64.0}
          "Certified Hecke Eigenvalues a_p & Hasse Bounds",
        SvgBuild.g [SvgBuild.id "hecke-grid"] gridL,
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.3]
          {x1 = p1X, y1 = p1Y, x2 = p1X, y2 = p1Y + p1H},
        SvgBuild.g [SvgBuild.id "hecke-bars"] barNodes,
        SvgBuild.g [SvgBuild.id "hecke-legend"] [
          legendChip (38.0, 366.0, colBlue, "Hilbert Q(sqrt(5)) p_31"),
          legendChip (188.0, 366.0, colOrange, "Bianchi Q(sqrt(-3)) p_73"),
          legendChip (38.0, 384.0, colGreen, "Gross / Brandt(11,1) [B:p = 11a1]"),
          SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                         SvgBuild.fontSize 9.0, SvgBuild.baselineMiddle]
            {x = 248.0, y = 384.0} "dashed: +/-2*sqrt(N(p))"
        ],
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 10.5, SvgBuild.anchorMiddle,
                       SvgBuild.rotateAround (~90.0, 28.0, p1Y + p1H * 0.5)]
          {x = 28.0, y = p1Y + p1H * 0.5} "Hecke Eigenvalue a_p",

        (* Right card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 448.0, y = 44.0, width = 416.0, height = 358.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 656.0, y = 64.0}
          "Disc-121 Quaternary Genus: Kneser Hecke & Mass",
        matHeatmap (468.0, 88.0, "Kneser T_2 (3x3)", colBlue, t121_2),
        matHeatmap (668.0, 88.0, "Kneser T_3 (3x3)", colOrange, t121_3),
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
          {x = 656.0, y = 246.0}
          "W * T_p = T_p^T * W (Petersson self-adjoint) & T_2 * T_3 = T_3 * T_2",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.0, SvgBuild.fontWeight "bold"]
          {x = massX, y = 276.0}
          ("Smith-Minkowski-Siegel Mass = " ^ R.toString mass121 ^ " (|Aut| = " ^ fmtInfList auts121 ^ ")"),
        SvgBuild.g [SvgBuild.id "sms-mass-bar"] massSegNodes,
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5]
          {x = massX, y = 338.0}
          "12/288 (|Aut|=24) + 9/288 (|Aut|=32) + 4/288 (|Aut|=72) = 25/288",
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5]
          {x = massX, y = 360.0}
          "Jacquet-Langlands: Gross ternary (det 22) = BrandtMod(11, 1) = 11a1",
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5]
          {x = massX, y = 380.0}
          "Unitary AlgMF: Hermitian diag(1, 5) over Z[i], T_3 * T_7 = T_7 * T_3"
      ]
    in
      SvgBuild.doc {width = canvasW, height = canvasH} body
    end

  fun runExample (outOpt : string option) : unit =
    let
      val bud : MathBudget.t = MathBudget.strict16MiB

      (* ================================================================== *)
      (* 1. Hilbert Modular Forms over Q(sqrt(5)) (`HilbertMF`)             *)
      (* ================================================================== *)
      val f5 = Nf.init {poly = QuadField.poly (z 5), prec = 64, partialMaxOrder = false}
      val oneIdl5 = Ideal.fromInt (f5, z 1)

      (* Level (1), parallel weight [2, 2]: cuspidalDim = 0, mass = 1/60, h = 1 *)
      val sp5One = HM.hilbertSpace {field = f5, level = oneIdl5, weight = [2, 2], budget = bud}
      val h5One = HM.leftIdealClassCount sp5One
      val cuspDim5One = HM.cuspidalDimension sp5One
      val mass5One = HM.mass sp5One
      val w5One = HM.unitIndices sp5One
      val () = need (h5One = 1 andalso cuspDim5One = 0 andalso mass5One = q (1, 60)
                     andalso Vector.sub (w5One, 0) = 60,
                     "Q(sqrt(5)) level (1) invariants mismatch")

      (* Level p_31 = (9 + 16*w) (LMFDB 2.2.5.1-31.1-a):
         Conductor of elliptic curve E : y^2 + x*y + w*y = x^3 - (1+w)*x^2
         with discriminant Delta = 9 + 16*w of norm -31. *)
      val zero5 = Nf.zero f5
      val one5 = Nf.one f5
      val w5 = Nf.algToBasis (f5, RP.x)
      val delta31 = Nf.algToBasis (f5, RP.fromCoeffs (Vector.fromList [qi 9, qi 16]))
      val p31 = Ideal.hnf (f5, [delta31])
      val norm31 = primeIdealNorm (f5, p31)
      val () = need (norm31 = z 31, "p_31 norm <> 31")

      val sp31 = HM.hilbertSpace {field = f5, level = p31, weight = [2, 2], budget = bud}
      val h31 = HM.leftIdealClassCount sp31
      val dim31 = HM.dimension sp31
      val cuspDim31 = HM.cuspidalDimension sp31
      val mass31 = HM.mass sp31
      val uIdx31 = HM.unitIndices sp31
      val petW31 = Vector.map (fn wi => R.make (z 1, z wi)) uIdx31
      val sumInvW31 = Vector.foldl R.+ R.zero petW31
      val () = need (h31 = 2 andalso dim31 = 2 andalso cuspDim31 = 1
                     andalso mass31 = q (8, 15) andalso sumInvW31 = mass31,
                     "Q(sqrt(5)) level p_31 Eichler mass/dimension mismatch")

      val p4 = firstPrimeAbove (f5, 2)
      val p5 = firstPrimeAbove (f5, 5)
      val p9 = firstPrimeAbove (f5, 3)

      val t31_p4 = HM.heckeOperator (sp31, p4)
      val t31_p5 = HM.heckeOperator (sp31, p5)
      val t31_p9 = HM.heckeOperator (sp31, p9)
      val w31 = HM.atkinLehner (sp31, p31)
      val cuspBasis31 = HM.cuspidalSubspace sp31
      val w31Cusp = HM.restrictOperator (sp31, cuspBasis31, w31)
      val w31Sign = RM.sub (w31Cusp, 0, 0)

      val () = need (isWeightedSelfAdjoint (petW31, t31_p4)
                     andalso isWeightedSelfAdjoint (petW31, t31_p5)
                     andalso isWeightedSelfAdjoint (petW31, t31_p9),
                     "Hilbert p_31 Hecke operator not unit-weighted self-adjoint")
      val () = need (commutes (t31_p4, t31_p5)
                     andalso commutes (t31_p5, t31_p9)
                     andalso commutes (t31_p4, t31_p9),
                     "Hilbert p_31 Hecke operators fail to commute")
      val () = need (isInvolution w31
                     andalso commutes (w31, t31_p4)
                     andalso commutes (w31, t31_p5)
                     andalso (w31Sign = R.one orelse w31Sign = qi ~1),
                     "Hilbert p_31 Atkin-Lehner W_{p_31} check failed")

      val nfs31 = HM.newformDecomposition (sp31, [p4])
      val () = need (List.length nfs31 = 1 andalso #dimension (List.hd nfs31) = 1,
                     "Hilbert p_31 newformDecomposition mismatch")
      val nf31 = List.hd nfs31
      val nf31Basis = #basis nf31

      (* Independently verify every Hecke eigenvalue via exact point counting on E(F_p)! *)
      val a2Curve31 = Nf.eltSub (f5, zero5, Nf.eltAdd (f5, one5, w5))
      fun verifyHilbertPrime (lbl : string, prIdl : Ideal.t, opMat : RM.t) : string * R.t * Z.int =
        let
          val np = primeIdealNorm (f5, prIdl)
          val pr = valOf (Ideal.isMaximal (f5, prIdl))
          val expAp = curveApModPr (f5, pr, one5, a2Curve31, w5, zero5, zero5)
          val gotAp = RM.sub (HM.restrictOperator (sp31, nf31Basis, opMat), 0, 0)
          val () = need (gotAp = expAp, "Hilbert 2.2.5.1-31.1-a a_" ^ lbl ^ " <> #E(F_p)")
          val () = need (hasseBoundOk (gotAp, np), "Hilbert Hasse bound failed at " ^ lbl)
        in
          (lbl, gotAp, np)
        end
      val hilbChecks = [
        verifyHilbertPrime ("p4", p4, t31_p4),
        verifyHilbertPrime ("p5", p5, t31_p5),
        verifyHilbertPrime ("p9", p9, t31_p9)
      ]

      (* ================================================================== *)
      (* 2. Bianchi Modular Forms over Q(sqrt(-3)) (`BianchiMF`)            *)
      (* ================================================================== *)
      val k3 = Nf.init {poly = QuadField.poly (z ~3), prec = 64, partialMaxOrder = false}
      val sp3One = BM.bianchiSpace {disc = z ~3, level = Ideal.fromInt (k3, z 1), weight = 2, budget = bud}
      val p3_7List = primesAbove (k3, 7)
      val p3_7a = List.nth (p3_7List, 0)
      val p3_7b = List.nth (p3_7List, 1)
      val sp3_7 = BM.fromField {field = k3, level = p3_7a, weight = 2, budget = bud}
      val () = need (BM.cuspidalDimension sp3One = 0 andalso BM.cuspCount sp3One = 1
                     andalso BM.cuspidalDimension sp3_7 = 0,
                     "Bianchi Q(sqrt(-3)) trivial-space checks failed")

      (* Cremona level p_73 (LMFDB 2.0.3.1-73.1-a, non-base-change dim-1 newform) *)
      val p3_73 = firstPrimeAbove (k3, 73)
      val sp3_73 = BM.fromField {field = k3, level = p3_73, weight = 2, budget = bud}
      val cuspDim73 = BM.cuspidalDimension sp3_73
      val cusps73 = BM.cuspCount sp3_73
      val homDim73 = BM.homologyDim sp3_73
      val () = need (cuspDim73 = 1, "Bianchi 2.0.3.1-73.1-a cuspidalDim <> 1")

      val p3_3 = firstPrimeAbove (k3, 3) (* ramified, norm 3 *)
      val p3_2 = firstPrimeAbove (k3, 2) (* inert, norm 4 *)
      val p3_5 = firstPrimeAbove (k3, 5) (* inert, norm 25 *)
      val t73_p3 = BM.heckeOperator (sp3_73, p3_3)
      val t73_p4 = BM.heckeOperator (sp3_73, p3_2)
      val t73_p7a = BM.heckeOperator (sp3_73, p3_7a)
      val t73_p7b = BM.heckeOperator (sp3_73, p3_7b)
      val w73 = BM.atkinLehner (sp3_73, p3_73)
      val w73Sign = RM.sub (w73, 0, 0)
      val () = need (commutes (t73_p4, t73_p3)
                     andalso commutes (t73_p4, t73_p7a)
                     andalso commutes (t73_p7a, t73_p7b)
                     andalso isInvolution w73
                     andalso (w73Sign = R.one orelse w73Sign = qi ~1),
                     "Bianchi p_73 Hecke/Atkin-Lehner checks failed")

      val nfs73 = BM.newformDecomposition (sp3_73, [p3_3])
      val () = need (List.length nfs73 = 1 andalso #dimension (List.hd nfs73) = 1,
                     "Bianchi p_73 newformDecomposition mismatch")
      val nf73 = List.hd nfs73
      val a73_p3 = RM.sub (t73_p3, 0, 0)
      val a73_p4 = RM.sub (t73_p4, 0, 0)
      val a73_p7a = RM.sub (t73_p7a, 0, 0)
      val a73_p7b = RM.sub (t73_p7b, 0, 0)
      val () = need (#eigenvalue nf73 p3_3 = SOME a73_p3
                     andalso hasseBoundOk (a73_p3, z 3)
                     andalso hasseBoundOk (a73_p4, z 4)
                     andalso hasseBoundOk (a73_p7a, z 7)
                     andalso hasseBoundOk (a73_p7b, z 7),
                     "Bianchi p_73 eigenvalue/Hasse bound check failed")
      val bianchiChecks = [
        ("q3", a73_p3, z 3),
        ("q4", a73_p4, z 4),
        ("q7a", a73_p7a, z 7),
        ("q7b", a73_p7b, z 7)
      ]

      (* Base-change level (5)*p_3 (norm 75): base change of 15a1 (a_2 = -1 -> a_p4 = -3, a_p7 = 0) *)
      val idl75 = Ideal.mul (k3, p3_5, p3_3)
      val sp3_75 = BM.fromField {field = k3, level = idl75, weight = 2, budget = bud}
      val cuspDim75 = BM.cuspidalDimension sp3_75
      val t75_p4 = BM.heckeOperator (sp3_75, p3_2)
      val t75_p7 = BM.heckeOperator (sp3_75, p3_7a)
      val w75_p3 = BM.atkinLehner (sp3_75, p3_3)
      val w75_p25 = BM.atkinLehner (sp3_75, p3_5)
      val a75_p4 = RM.sub (t75_p4, 0, 0)
      val a75_p7 = RM.sub (t75_p7, 0, 0)
      val () = need (cuspDim75 = 1
                     andalso commutes (t75_p4, t75_p7)
                     andalso isInvolution w75_p3
                     andalso isInvolution w75_p25
                     andalso commutes (w75_p3, w75_p25)
                     andalso a75_p4 = qi ~3
                     andalso a75_p7 = R.zero,
                     "Bianchi norm-75 (15a1 base change) checks failed")

      (* ================================================================== *)
      (* 3a. Gross Ternary Even Lattice (half-disc 11) <-> BrandtMod(11, 1) *)
      (* ================================================================== *)
      val gGross11 = intMat [[2, 0, 0], [0, 2, 1], [0, 1, 6]]
      val latGross11 = LE.fromGram gGross11
      val () = need (LE.isEven latGross11 andalso LE.discriminant latGross11 = qi 22,
                     "Gross ternary lattice invariants mismatch")

      val spGross11 = unwrapDecided ("Gross AlgMF",
        AM.orthogonalSpace {gram = gGross11, weight = 0, character = NONE, budget = bud})
      val grossReps = List.map LE.fromGram (AM.genusRepresentatives spGross11)
      val grossAuts = sortInfList (vecToList (AM.automorphismOrders spGross11))
      val grossMass = AM.mass spGross11
      val grossPetW = AM.peterssonWeights spGross11
      val () = need (AM.genusSize spGross11 = 2
                     andalso List.all (fn l => LE.isSameGenus (latGross11, l)) grossReps
                     andalso grossMass = LE.mass latGross11
                     andalso Vector.foldl R.+ R.zero grossPetW = grossMass,
                     "Gross ternary AlgMF/LatticeExt mass/genus mismatch")

      val tg3 = AM.heckeOperator (spGross11, z 3)
      val tg5 = AM.heckeOperator (spGross11, z 5)
      val tg7 = AM.heckeOperator (spGross11, z 7)
      val () = need (AM.isSelfAdjoint (spGross11, tg3) andalso isWeightedSelfAdjoint (grossPetW, tg3)
                     andalso AM.isSelfAdjoint (spGross11, tg5) andalso isWeightedSelfAdjoint (grossPetW, tg5)
                     andalso AM.isSelfAdjoint (spGross11, tg7) andalso isWeightedSelfAdjoint (grossPetW, tg7)
                     andalso commutes (tg3, tg5) andalso commutes (tg3, tg7) andalso commutes (tg5, tg7),
                     "Gross ternary Hecke self-adjointness/commutativity failed")

      val eigsGross = AM.eigenformDecomposition (spGross11, [z 3])
      val () = need (List.length eigsGross = 1 andalso #dimension (List.hd eigsGross) = 1,
                     "Gross ternary eigenformDecomposition mismatch")
      val eigGross = List.hd eigsGross
      val ag3 = restrictEigenval ("Gross T_3", #basis eigGross, tg3)
      val ag5 = restrictEigenval ("Gross T_5", #basis eigGross, tg5)
      val ag7 = restrictEigenval ("Gross T_7", #basis eigGross, tg7)
      val () = need (#eigenvalue eigGross (z 3) = SOME ag3,
                     "Gross ternary eigenvalue closure mismatch at p=3")

      (* BrandtMod(11, 1) and classical elliptic curve 11a1 Jacquet-Langlands certification *)
      val bm11 = BR.init {disc = z 11, level = z 1, weight = 2}
      val bmCusp11 = BR.cuspidalSubspace bm11
      val bmMass11 = BR.mass bm11
      val bmQExp11 = BR.eigenformQExpansion (bm11, bmCusp11, 7)
      val bmCoeffs11 = List.map ratPolyConst (vecToList (#coeffs bmQExp11))
      val b11_2 = BR.brandtMatrix (bm11, 2)
      val b11_3 = BR.brandtMatrix (bm11, 3)
      val b11_4 = BR.brandtMatrix (bm11, 4)
      val b11_5 = BR.brandtMatrix (bm11, 5)
      val b11_7 = BR.brandtMatrix (bm11, 7)
      val trB3 = R.fromIntInf (IM.trace b11_3)
      val trB5 = R.fromIntInf (IM.trace b11_5)
      val trB7 = R.fromIntInf (IM.trace b11_7)
      val () = need (BR.classNumber bm11 = AM.genusSize spGross11
                     andalso bmMass11 = q (5, 12)
                     andalso BR.subspaceDim bmCusp11 = 1
                     andalso b11_4 = IM.subMat (IM.mul (b11_2, b11_2), IM.scale (z 2, IM.identity 2))
                     andalso trB3 = BR.eichlerTrace (bm11, 3) andalso trB3 = matTrace tg3
                     andalso trB5 = BR.eichlerTrace (bm11, 5) andalso trB5 = matTrace tg5
                     andalso trB7 = BR.eichlerTrace (bm11, 7) andalso trB7 = matTrace tg7
                     andalso ag3 = qi ~1 andalso ag5 = qi 1 andalso ag7 = qi ~2
                     andalso bmCoeffs11 = [qi 1, qi ~2, qi ~1, qi 2, qi 1, qi 2, qi ~2]
                     andalso ag3 = RM.sub (BR.restrictHecke (bm11, bmCusp11, 3), 0, 0)
                     andalso ag5 = RM.sub (BR.restrictHecke (bm11, bmCusp11, 5), 0, 0)
                     andalso ag7 = RM.sub (BR.restrictHecke (bm11, bmCusp11, 7), 0, 0),
                     "Jacquet-Langlands Gross ternary <-> BrandtMod(11,1) / 11a1 mismatch")

      val grossChecks = [
        ("B:3", ag3, z 3),
        ("B:5", ag5, z 5),
        ("B:7", ag7, z 7)
      ]

      (* ================================================================== *)
      (* 3b. Quaternary Even Lattice of Discriminant 121 (`AlgMF` + `LE`)   *)
      (* ================================================================== *)
      val g121 = intMat [
        [2, 1, 0, 0],
        [1, 6, 0, 0],
        [0, 0, 2, 1],
        [0, 0, 1, 6]
      ]
      val lat121 = LE.fromGram g121
      val lev121 = LE.level lat121
      val mass121LE = LE.mass lat121
      val () = need (LE.isEven lat121
                     andalso LE.discriminant lat121 = qi 121
                     andalso lev121 = z 11
                     andalso mass121LE = q (25, 288),
                     "disc-121 LatticeExt invariants mismatch")

      val sp121 = unwrapDecided ("disc-121 AlgMF",
        AM.orthogonalSpace {gram = g121, weight = 0, character = NONE, budget = bud})
      val reps121 = List.map LE.fromGram (AM.genusRepresentatives sp121)
      val auts121 = sortInfList (vecToList (AM.automorphismOrders sp121))
      val mass121 = AM.mass sp121
      val petW121 = AM.peterssonWeights sp121
      val sumW121 = Vector.foldl R.+ R.zero petW121
      val () = need (AM.genusSize sp121 = 3
                     andalso AM.dimension sp121 = 3
                     andalso List.all (fn l => LE.isSameGenus (lat121, l)) reps121
                     andalso auts121 = [z 24, z 32, z 72]
                     andalso mass121 = q (25, 288)
                     andalso sumW121 = mass121,
                     "disc-121 AlgMF mass/automorphism/genus mismatch")

      val t121_2 = AM.heckeOperator (sp121, z 2)
      val t121_3 = AM.heckeOperator (sp121, z 3)
      val t121_5 = AM.heckeOperator (sp121, z 5)
      val t121_22 = AM.heckeOperatorK (sp121, z 2, 2)
      val () = need (AM.isSelfAdjoint (sp121, t121_2) andalso isWeightedSelfAdjoint (petW121, t121_2)
                     andalso AM.isSelfAdjoint (sp121, t121_3) andalso isWeightedSelfAdjoint (petW121, t121_3)
                     andalso AM.isSelfAdjoint (sp121, t121_5) andalso isWeightedSelfAdjoint (petW121, t121_5)
                     andalso AM.isSelfAdjoint (sp121, t121_22) andalso isWeightedSelfAdjoint (petW121, t121_22)
                     andalso commutes (t121_2, t121_3)
                     andalso commutes (t121_2, t121_5)
                     andalso commutes (t121_3, t121_5)
                     andalso commutes (t121_2, t121_22),
                     "disc-121 Kneser Hecke self-adjointness/commutativity failed")

      val eigs121Raw = AM.eigenformDecomposition (sp121, [z 2])
      val cuspDim121 = List.foldl (fn (e, s) => s + #dimension e) 0 eigs121Raw
      val () = need (cuspDim121 = 2 andalso List.length eigs121Raw = 2,
                     "disc-121 cuspidal eigenform decomposition mismatch")

      (* Extract exact eigenvalues once from already-computed T_2, T_3, T_5
         and sort canonically by descending a_2 for deterministic output. *)
      type eig_summary = {dim : int, ops : (int * R.t) list}
      fun extract121 (e : AM.eigenform) : eig_summary =
        let
          val b = #basis e
          val l2 = restrictEigenval ("disc-121 T_2", b, t121_2)
          val l3 = restrictEigenval ("disc-121 T_3", b, t121_3)
          val l5 = restrictEigenval ("disc-121 T_5", b, t121_5)
          val () = need (#eigenvalue e (z 2) = SOME l2, "disc-121 eigenvalue closure mismatch at p=2")
        in
          {dim = #dimension e, ops = [(2, l2), (3, l3), (5, l5)]}
        end
      val eigs121 =
        case List.map extract121 eigs121Raw of
          [eA, eB] =>
            if R.>= (#2 (List.hd (#ops eA)), #2 (List.hd (#ops eB))) then [eA, eB]
            else [eB, eA]
        | xs => xs

      (* Certify Sym^2(M_2(11)) functorial lift on SO(4) of discriminant 11^2 = 121:
         f1 has a_p = a_p(11a1)^2 = (4, 1, 1); f2 has a_p = (p+1)*a_p(11a1) = (-6, -4, 6). *)
      val a2_11 = List.nth (bmCoeffs11, 1) (* -2 *)
      val a3_11 = List.nth (bmCoeffs11, 2) (* -1 *)
      val a5_11 = List.nth (bmCoeffs11, 4) (*  1 *)
      val () = need (
        #ops (List.nth (eigs121, 0)) =
          [(2, R.* (a2_11, a2_11)), (3, R.* (a3_11, a3_11)), (5, R.* (a5_11, a5_11))]
        andalso
        #ops (List.nth (eigs121, 1)) =
          [(2, R.* (qi 3, a2_11)), (3, R.* (qi 4, a3_11)), (5, R.* (qi 6, a5_11))],
        "disc-121 Sym^2(M_2(11)) functorial lift verification failed")

      fun describeEig (s : eig_summary) : string =
        let
          val parts = List.map (fn (p, v) => "a_" ^ Int.toString p ^ "=" ^ R.toString v) (#ops s)
        in
          "dim=" ^ Int.toString (#dim s) ^ " (" ^ String.concatWith ", " parts ^ ")"
        end

      fun eigToJson (s : eig_summary) : Json.value =
        Json.Object [
          ("dimension", Json.int (#dim s)),
          ("operators", Json.Array (List.map (fn (p, v) =>
            Json.Object [
              ("p", Json.int p),
              ("eigenvalue", Json.String (R.toString v)),
              ("minPoly", Json.String (fmtLinearMinPoly ("x", v)))
            ]) (#ops s)))
        ]

      (* ================================================================== *)
      (* 3c. Unitary Algebraic Modular Form on diag(1, 5) over Z[i]         *)
      (* ================================================================== *)
      val hUnit : (R.t * R.t) vector vector = Vector.fromList [
        Vector.fromList [(qi 1, R.zero), (R.zero, R.zero)],
        Vector.fromList [(R.zero, R.zero), (qi 5, R.zero)]
      ]
      val spUnit = unwrapDecided ("unitary diag(1,5) AlgMF",
        AM.unitarySpace {hermitianGram = hUnit, disc = z ~4, budget = bud})
      val unitSize = AM.genusSize spUnit
      val unitAuts = sortInfList (vecToList (AM.automorphismOrders spUnit))
      val unitMass = AM.mass spUnit
      val unitPetW = AM.peterssonWeights spUnit
      val tu3 = AM.heckeOperator (spUnit, z 3)
      val tu7 = AM.heckeOperator (spUnit, z 7)
      val eigsUnitRaw = AM.eigenformDecomposition (spUnit, [z 3])
      val unitCuspDim = List.foldl (fn (e, s) => s + #dimension e) 0 eigsUnitRaw
      val () = need (unitSize = 2
                     andalso unitAuts = [z 8, z 16]
                     andalso unitMass = q (3, 16)
                     andalso Vector.foldl R.+ R.zero unitPetW = unitMass
                     andalso AM.isSelfAdjoint (spUnit, tu3) andalso isWeightedSelfAdjoint (unitPetW, tu3)
                     andalso AM.isSelfAdjoint (spUnit, tu7) andalso isWeightedSelfAdjoint (unitPetW, tu7)
                     andalso commutes (tu3, tu7)
                     andalso unitCuspDim = 1 andalso List.length eigsUnitRaw = 1,
                     "unitary diag(1,5) over Z[i] checks failed")
      val eigUnit0 = List.hd eigsUnitRaw
      val au3 = restrictEigenval ("unitary T_3", #basis eigUnit0, tu3)
      val au7 = restrictEigenval ("unitary T_7", #basis eigUnit0, tu7)
      val () = need (#eigenvalue eigUnit0 (z 3) = SOME au3
                     andalso au3 = R.zero andalso au7 = qi ~4,
                     "unitary diag(1,5) eigenvalue check failed")
      val eigsUnit : eig_summary list = [{dim = #dimension eigUnit0, ops = [(3, au3), (7, au7)]}]

      (* ================================================================== *)
      (* 4. Validated SVG 2 Figure, JSON Report, and Markdown Summary       *)
      (* ================================================================== *)
      val svgDoc = buildSvgFigure (hilbChecks, bianchiChecks, grossChecks,
                                   t121_2, t121_3, auts121, mass121)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      fun checksJson (xs : (string * R.t * Z.int) list) : Json.value =
        Json.Array (List.map (fn (lbl, ap, np) =>
          Json.Object [
            ("prime", Json.String lbl),
            ("norm", Json.intInf np),
            ("a_p", Json.String (R.toString ap))
          ]) xs)

      val reportJson = Json.Object [
        ("example", Json.String "hilbert_algebraic_mf"),
        ("hilbert", Json.Object [
          ("field", Json.String "Q(sqrt(5))"),
          ("level1", Json.Object [
            ("classCount", Json.int h5One),
            ("cuspidalDim", Json.int cuspDim5One),
            ("mass", Json.String (R.toString mass5One)),
            ("unitIndices", intListJson (vecToList w5One))
          ]),
          ("levelP31", Json.Object [
            ("lmfdb", Json.String "2.2.5.1-31.1-a"),
            ("levelNorm", Json.intInf norm31),
            ("classCount", Json.int h31),
            ("dimension", Json.int dim31),
            ("cuspidalDim", Json.int cuspDim31),
            ("mass", Json.String (R.toString mass31)),
            ("unitIndices", intListJson (vecToList uIdx31)),
            ("atkinLehnerSign", Json.String (R.toString w31Sign)),
            ("curveVerifiedEigenvalues", checksJson hilbChecks)
          ])
        ]),
        ("bianchi", Json.Object [
          ("field", Json.String "Q(sqrt(-3))"),
          ("level1CuspidalDim", Json.int (BM.cuspidalDimension sp3One)),
          ("levelP7CuspidalDim", Json.int (BM.cuspidalDimension sp3_7)),
          ("levelP73", Json.Object [
            ("lmfdb", Json.String "2.0.3.1-73.1-a"),
            ("cuspidalDim", Json.int cuspDim73),
            ("cuspCount", Json.int cusps73),
            ("homologyDim", Json.int homDim73),
            ("atkinLehnerSign", Json.String (R.toString w73Sign)),
            ("eigenvalues", checksJson bianchiChecks)
          ]),
          ("levelNorm75BaseChange15a1", Json.Object [
            ("cuspidalDim", Json.int cuspDim75),
            ("a_p4", Json.String (R.toString a75_p4)),
            ("a_p7", Json.String (R.toString a75_p7))
          ])
        ]),
        ("algebraicModularForms", Json.Object [
          ("grossTernaryHalfDisc11", Json.Object [
            ("genusSize", Json.int (AM.genusSize spGross11)),
            ("automorphismOrders", infListJson grossAuts),
            ("mass", Json.String (R.toString grossMass)),
            ("brandtMass", Json.String (R.toString bmMass11)),
            ("brandtQExp1to7", Json.Array (List.map (fn c => Json.String (R.toString c)) bmCoeffs11)),
            ("jacquetLanglands11a1", checksJson grossChecks)
          ]),
          ("quaternaryDisc121", Json.Object [
            ("genusSize", Json.int (AM.genusSize sp121)),
            ("level", Json.intInf lev121),
            ("automorphismOrders", infListJson auts121),
            ("mass", Json.String (R.toString mass121)),
            ("T2", ratMatJson t121_2),
            ("T3", ratMatJson t121_3),
            ("T5", ratMatJson t121_5),
            ("T2_2", ratMatJson t121_22),
            ("cuspidalDim", Json.int cuspDim121),
            ("eigenforms", Json.Array (List.map eigToJson eigs121))
          ]),
          ("unitaryDiag15OverZi", Json.Object [
            ("disc", Json.int ~4),
            ("genusSize", Json.int unitSize),
            ("automorphismOrders", infListJson unitAuts),
            ("mass", Json.String (R.toString unitMass)),
            ("cuspidalDim", Json.int unitCuspDim),
            ("T3", ratMatJson tu3),
            ("T7", ratMatJson tu7),
            ("eigenforms", Json.Array (List.map eigToJson eigsUnit))
          ])
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      fun fmtCheckPair (lbl, ap, _) = lbl ^ "=" ^ R.toString ap
      val mdText = String.concat [
        "# Hilbert, Bianchi & Algebraic Modular Forms Report\n\n",
        "## 1. Hilbert Modular Forms over Q(sqrt(5)) (`HilbertMF`)\n",
        "- Level `(1)`, weight `[2, 2]`: h=", Int.toString h5One,
        ", unitIndices=", fmtIntList (vecToList w5One),
        ", mass=", R.toString mass5One,
        ", cuspidalDim=", Int.toString cuspDim5One, "\n",
        "- Level `p_31 = (9 + 16*w)` (`2.2.5.1-31.1-a`): h=", Int.toString h31,
        ", unitIndices=", fmtIntList (vecToList uIdx31),
        ", Eichler mass=", R.toString mass31,
        ", cuspidalDim=", Int.toString cuspDim31,
        ", W_{p_31} sign=", R.toString w31Sign, "\n",
        "- Curve `y^2 + x*y + w*y = x^3 - (1+w)*x^2` verified eigenvalues: ",
        String.concatWith ", " (List.map fmtCheckPair hilbChecks), "\n\n",
        "## 2. Bianchi Modular Forms over Q(sqrt(-3)) (`BianchiMF`)\n",
        "- Level `(1)` cuspidalDim=0 (cusps=1); level `p_7` cuspidalDim=0\n",
        "- Level `p_73` (`2.0.3.1-73.1-a`): cuspidalDim=", Int.toString cuspDim73,
        ", cusps=", Int.toString cusps73,
        ", H_1 dim=", Int.toString homDim73,
        ", W_{p_73} sign=", R.toString w73Sign,
        ", eigenvalues: ", String.concatWith ", " (List.map fmtCheckPair bianchiChecks), "\n",
        "- Level `(5)*p_3` (norm 75, `15a1` base change): cuspidalDim=", Int.toString cuspDim75,
        ", a_p4=", R.toString a75_p4, ", a_p7=", R.toString a75_p7, "\n\n",
        "## 3. Orthogonal & Unitary Algebraic Modular Forms (`AlgMF`, `BrandtMod`, `LatticeExt`)\n",
        "- Gross ternary even lattice `[[2,0,0],[0,2,1],[0,1,6]]` (det 22, half-disc 11): genusSize=",
        Int.toString (AM.genusSize spGross11), ", |Aut|=", fmtInfList grossAuts,
        ", mass=", R.toString grossMass,
        "; matches `BrandtMod(11, 1)` (mass=", R.toString bmMass11,
        ", q-exp 1..7=", fmtRatList bmCoeffs11,
        ") & `11a1` (", String.concatWith ", " (List.map fmtCheckPair grossChecks), ")\n",
        "- Quaternary even lattice disc 121 (level ", Z.toString lev121, "): genusSize=3, |Aut|=",
        fmtInfList auts121, ", SMS mass=", R.toString mass121,
        ", cuspidalDim=", Int.toString cuspDim121, " (Sym^2(M_2(11)) lifts)\n",
        "  - `T_2` = ", fmtRatMat t121_2, "\n",
        "  - `T_3` = ", fmtRatMat t121_3, "\n",
        "  - `T_5` = ", fmtRatMat t121_5, "\n",
        "  - `T_{2,2}` = ", fmtRatMat t121_22, "\n",
        "  - Eigenforms: ", String.concatWith "; " (List.map describeEig eigs121), "\n",
        "- Unitary `diag(1, 5)` over `Z[i]`: genusSize=", Int.toString unitSize,
        ", |Aut|=", fmtInfList unitAuts, ", mass=", R.toString unitMass,
        ", cuspidalDim=", Int.toString unitCuspDim,
        ", `T_3`=", fmtRatMat tu3, ", `T_7`=", fmtRatMat tu7,
        ", eigenforms: ", String.concatWith "; " (List.map describeEig eigsUnit), "\n"
      ]

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "hilbert_algebraic_mf.svg")
            val pJson = OS.Path.concat (dir, "hilbert_algebraic_mf.json")
            val pMd = OS.Path.concat (dir, "hilbert_algebraic_mf.md")
            val () = writeText (pSvg, svgText)
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pJson)
            val s3 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size svgText
                           andalso s2 = String.size jsonText
                           andalso s3 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2, s3)
          end)
    in
      print "=== Hilbert, Bianchi & Orthogonal/Unitary Algebraic Modular Forms ===\n";
      print ("  Hilbert Q(sqrt(5)) (1):   h=" ^ Int.toString h5One
             ^ " w=" ^ fmtIntList (vecToList w5One)
             ^ " mass=" ^ R.toString mass5One
             ^ " cuspDim=" ^ Int.toString cuspDim5One ^ "\n");
      print ("  Hilbert Q(sqrt(5)) p_31:  h=" ^ Int.toString h31
             ^ " w=" ^ fmtIntList (vecToList uIdx31)
             ^ " mass=" ^ R.toString mass31
             ^ " cuspDim=" ^ Int.toString cuspDim31
             ^ " W_31=" ^ R.toString w31Sign
             ^ " [2.2.5.1-31.1-a = #E(F_p): "
             ^ String.concatWith ", " (List.map fmtCheckPair hilbChecks) ^ "]\n");
      print ("  Bianchi Q(sqrt(-3)) p_73: cuspDim=" ^ Int.toString cuspDim73
             ^ " cusps=" ^ Int.toString cusps73
             ^ " H1=" ^ Int.toString homDim73
             ^ " W_73=" ^ R.toString w73Sign
             ^ " [" ^ String.concatWith ", " (List.map fmtCheckPair bianchiChecks) ^ "]\n");
      print ("  Bianchi Q(sqrt(-3)) (75): cuspDim=" ^ Int.toString cuspDim75
             ^ " (15a1 BC: a_p4=" ^ R.toString a75_p4
             ^ ", a_p7=" ^ R.toString a75_p7 ^ ")\n");
      print ("  AlgMF Gross ternary (11): genus=" ^ Int.toString (AM.genusSize spGross11)
             ^ " |Aut|=" ^ fmtInfList grossAuts
             ^ " mass=" ^ R.toString grossMass
             ^ " == BrandtMod(11,1) (mass=" ^ R.toString bmMass11
             ^ ", 11a1: " ^ String.concatWith ", " (List.map fmtCheckPair grossChecks) ^ ")\n");
      print ("  AlgMF Quat disc=121:      genus=3 |Aut|=" ^ fmtInfList auts121
             ^ " mass=" ^ R.toString mass121
             ^ " cuspDim=" ^ Int.toString cuspDim121
             ^ " eigs=[" ^ String.concatWith "; " (List.map describeEig eigs121) ^ "]\n");
      print ("  AlgMF Unitary diag(1,5):  genus=" ^ Int.toString unitSize
             ^ " |Aut|=" ^ fmtInfList unitAuts
             ^ " mass=" ^ R.toString unitMass
             ^ " cuspDim=" ^ Int.toString unitCuspDim
             ^ " eigs=[" ^ String.concatWith "; " (List.map describeEig eigsUnit) ^ "]\n");
      print ("  artifacts: svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " json=" ^ Int.toString jsonSz ^ "B"
             ^ " md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (hilbert_algebraic_mf.{svg,json,md})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: hilbert_algebraic_mf [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = HilbertAlgebraicMfExample.main ()
