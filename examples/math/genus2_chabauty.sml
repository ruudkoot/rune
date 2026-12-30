(* Standalone Rune-only example: Genus-2 Hyperelliptic Curves, Cantor
   Jacobian Arithmetic, Igusa-Clebsch Invariants, Kummer Surfaces, Richelot
   (2,2)-Isogenies, Stoll 2-Selmer + Chabauty-Coleman Rational Points, &
   Neurohr Certified Analytic Period Matrices:
     - Finite-field Cantor Jacobian arithmetic, Weil L-polynomials, and exact
       abelian group structure in odd and even characteristic (`JacHyp` /
       `Hyperell` in `lib/math/curve`): y^2 = x^5 + x + 1 over F_5 (#Jac = 36,
       Z/6 x Z/6) and y^2 + x*y = x^5 + x^2 + 1 over F_4 (#Jac = 16)
     - Exact Igusa-Clebsch [I2, I4, I6, I10], Igusa [J2..J10], and GL_2-
       invariant absolute Igusa invariants verified across explicit
       projective coordinate transformations
     - Cassels-Flynn Kummer quartic surface model in P^3, certifying exact
       quartic vanishing, Kummer duplication matching Cantor Jacobian
       doubling, canonical heights, and the height-difference bound
     - Explicit Richelot (2,2)-isogeny phi : Jac(C) -> Jac(C') with dual
       quadratic splitting and exact duality verification phi_hat(phi(D)) = [2]D
     - Stoll's 2-Selmer group, rational torsion, Chabauty0, and rank-1
       Chabauty-Coleman p-adic rational-point certification:
         * Rank-0 curve y^2 = x^5 - x: 2-Selmer proves rank = 0; Chabauty0
           proves C(Q) = {oo, (0, 0), (1, 0), (-1, 0)}
         * Rank-1 curve y^2 = (x^2 + 1)(x^3 - 2x + 1): 2-Selmer proves
           rank <= 1 (< genus 2) + positive canonical height proves rank = 1;
           Chabauty-Coleman over Q_7 unconditionally certifies all 8 points
         * David Grant's 1994 curve y^2 = x(x - 1)(x - 2)(x - 5)(x - 6):
           Chabauty-Coleman over Q_7 unconditionally certifies all 10 points
           including (10, +/-120), with two degree-2 double-point Strassmann
           residue discs at x = 3 (mod 7)
         * Irreducible quintic y^2 = x^5 + x^3 + 1: Chabauty-Coleman over Q_7
           unconditionally certifies all 5 points {oo, (0, +/-1), (4, +/-33)}
     - Neurohr's certified ComplexBall small period matrix tau in H_2 via
       `RiemannSurf` (`lib/math/scheme`) on the genus-2 CM curve y^2 = x^5 - 1:
       monodromy, Tretkoff-Tretkoff symplectic homology, Riemann bilinear
       relations (tau = tau^T, Im(tau) > 0 via Cholesky + Sylvester minors +
       certified positive eigenvalues), and End(J) = Z[zeta_5] (rank 4)
     - Validated SVG 2 2-panel real-locus & Chabauty/Siegel-period figure +
       JSON + Markdown report export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure Genus2ChabautyExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure RC = RingCtx
  structure FF = FiniteField
  structure AG = AbelianGroup
  structure P = Perm
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure RB = RealBall
  structure CB = ComplexBall
  structure BLA = BallLinAlg
  structure IM = IntMat
  structure HE = Hyperell
  structure JH = JacHyp
  structure SB = SchemeBudget
  structure RS = RiemannSurf
  structure ME = MathError

  fun z (n : int) : Z.int = Z.fromInt n
  fun qi (n : int) : R.t = R.fromInt n

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("genus2_chabauty failed: " ^ msg)

  fun ratPolyFromInts (cs : int list) : RP.t =
    RP.fromCoeffs (Vector.fromList (List.map qi cs))

  fun hypQ (ps : int list, qs : int list) : R.t HE.curve =
    {p = RP.toCoeffs (ratPolyFromInts ps), q = RP.toCoeffs (ratPolyFromInts qs)}

  fun hypPtEq (p1 : R.t HE.point, p2 : R.t HE.point) : bool =
    case (p1, p2) of
      (HE.InfPlus, HE.InfPlus) => true
    | (HE.InfMinus, HE.InfMinus) => true
    | (HE.Affine (x1, y1), HE.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
    | _ => false

  fun hasHypPt (pts : R.t HE.point list, target : R.t HE.point) : bool =
    List.exists (fn pt => hypPtEq (pt, target)) pts

  fun ptCompare (p1 : R.t HE.point, p2 : R.t HE.point) : order =
    case (p1, p2) of
      (HE.InfPlus, HE.InfPlus) => EQUAL
    | (HE.InfPlus, _) => LESS
    | (_, HE.InfPlus) => GREATER
    | (HE.InfMinus, HE.InfMinus) => EQUAL
    | (HE.InfMinus, _) => LESS
    | (_, HE.InfMinus) => GREATER
    | (HE.Affine (x1, y1), HE.Affine (x2, y2)) =>
        (case R.compare (x1, x2) of
          EQUAL => R.compare (y1, y2)
        | ord => ord)

  fun sortHypPts (pts : R.t HE.point list) : R.t HE.point list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            case ptCompare (x, y) of
              GREATER => y :: ins (x, ys)
            | _ => x :: y :: ys
    in
      List.foldl ins [] pts
    end

  fun fmtHypPt (pt : R.t HE.point) : string =
    case pt of
      HE.InfPlus => "oo"
    | HE.InfMinus => "oo-"
    | HE.Affine (x, y) => "(" ^ R.toString x ^ ", " ^ R.toString y ^ ")"

  fun fmtHypPts (pts : R.t HE.point list) : string =
    "{" ^ String.concatWith ", " (List.map fmtHypPt (sortHypPts pts)) ^ "}"

  fun fmtGroup (g : AG.t) : string =
    let val invs = AG.invariants g in
      if List.null invs then "1"
      else String.concatWith " x " (List.map (fn d => "Z/" ^ Z.toString d) invs)
    end

  fun fmtIntPoly (varName : string, p : IP.t) : string =
    let
      val d = IP.degree p
      fun collect (i, acc) =
        if i > d then acc
        else
          let val c = IP.coeff (p, i) in
            if c = z 0 then collect (i + 1, acc)
            else
              let
                val neg = Z.< (c, z 0)
                val ac = Z.abs c
                val mag =
                  if i = 0 then Z.toString ac
                  else
                    let val vp = if i = 1 then varName else varName ^ "^" ^ Int.toString i in
                      if ac = z 1 then vp else Z.toString ac ^ "*" ^ vp
                    end
              in
                collect (i + 1, (neg, mag) :: acc)
              end
          end
      val terms = List.rev (collect (0, []))
      fun join ([], _) = "0"
        | join ((neg, mag) :: rest, true) =
            (if neg then "-" else "") ^ mag ^ joinRest rest
        | join (ts, false) = joinRest ts
      and joinRest [] = ""
        | joinRest ((neg, mag) :: rest) =
            (if neg then " - " else " + ") ^ mag ^ joinRest rest
    in
      join (terms, true)
    end

  fun fmtRatPoly (varName : string, p : RP.t) : string =
    let
      val d = RP.degree p
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let val c = RP.coeff (p, i) in
            if R.isZero c then collect (i - 1, acc)
            else
              let
                val neg = R.sign c < 0
                val ac = R.abs c
                val mag =
                  if i = 0 then R.toString ac
                  else
                    let val vp = if i = 1 then varName else varName ^ "^" ^ Int.toString i in
                      if ac = R.one then vp else R.toString ac ^ "*" ^ vp
                    end
              in
                collect (i - 1, (neg, mag) :: acc)
              end
          end
      val terms = List.rev (collect (d, []))
      fun join ([], _) = "0"
        | join ((neg, mag) :: rest, true) =
            (if neg then "-" else "") ^ mag ^ joinRest rest
        | join (ts, false) = joinRest ts
      and joinRest [] = ""
        | joinRest ((neg, mag) :: rest) =
            (if neg then " - " else " + ") ^ mag ^ joinRest rest
    in
      join (terms, true)
    end

  fun fmtKummerPt (kp : JH.kummer_point) : string =
    "(" ^ R.toString (#k1 kp) ^ " : " ^ R.toString (#k2 kp)
    ^ " : " ^ R.toString (#k3 kp) ^ " : " ^ R.toString (#k4 kp) ^ ")"

  fun kummerEq (a : JH.kummer_point, b : JH.kummer_point) : bool =
    #k1 a = #k1 b andalso #k2 a = #k2 b andalso #k3 a = #k3 b andalso #k4 a = #k4 b

  fun fmtRealSci (digits : int, x : real) : string =
    String.translate (fn #"~" => "-" | #"E" => "e" | c => str c)
      (Real.fmt (StringCvt.SCI (SOME digits)) x)

  fun fmtCbShort (digits : int, w : CB.t) : string =
    CB.toString {digits = digits, mode = RB.FmtMidpoint} w

  fun fmtRbShort (digits : int, x : RB.t) : string =
    RB.toString {digits = digits, mode = RB.FmtMidpoint} x

  fun fmtAnnDiff (pOpt : Z.int option, diffOpt : (Padic.t * Padic.t) option) : string =
    case (pOpt, diffOpt) of
      (SOME p, SOME (a, b)) =>
        let val qp = Padic.makeField p in
          "(" ^ Padic.toString (qp, a) ^ " + (" ^ Padic.toString (qp, b) ^ ")*x) dx/(2y)"
        end
    | _ => "none"

  fun fmtDiscCounts (ds : (int * int) list) : string =
    "[" ^ String.concatWith ", "
      (List.map (fn (i, c) => Int.toString i ^ ":" ^ Int.toString c) ds) ^ "]"

  fun reverseIntPoly (p : IP.t) : IP.t =
    let
      val d = IP.degree p
    in
      if d < 0 then p
      else IP.fromCoeffs (Vector.tabulate (d + 1, fn i => IP.coeff (p, d - i)))
    end

  fun hypPtJson (pt : R.t HE.point) : Json.value =
    case pt of
      HE.InfPlus => Json.String "oo"
    | HE.InfMinus => Json.String "oo-"
    | HE.Affine (x, y) => Json.Array [Json.String (R.toString x), Json.String (R.toString y)]

  fun zListJson (xs : Z.int list) : Json.value =
    Json.Array (List.map Json.intInf xs)

  fun discCountsJson (ds : (int * int) list) : Json.value =
    Json.Array (List.map (fn (i, c) =>
      Json.Object [("disc", Json.int i), ("maxZeros", Json.int c)]) ds)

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

  (* Signed asinh scaling so both compact ovals ([0,1], [2,5]) and the
     unbounded branch through (10, +/-120) render smoothly on one axis. *)
  fun asinhReal (u : real) : real =
    Math.ln (u + Math.sqrt (u * u + 1.0))

  fun scaleY (y : real) : real = asinhReal (y / 2.0)

  fun grantPolyReal (x : real) : real =
    x * (x - 1.0) * (x - 2.0) * (x - 5.0) * (x - 6.0)

  (* Build a validated 2-panel SVG 2 visualization:
       Left panel:  Real locus & complete C(Q) of Grant's 1994 genus-2 curve
                    y^2 = x(x-1)(x-2)(x-5)(x-6) with Q_7 double-disc links
       Right panel: Top: Chabauty-Coleman Q_7 Strassmann residue disc zero
                    bounds (sum = 10 = #C(Q))
                    Bottom: Neurohr certified Siegel period matrix tau in H_2
                    of y^2 = x^5 - 1 and Riemann bilinear certifications. *)
  fun buildSvgFigure (grantDiscs : (int * int) list,
                      tau00 : CB.t, tau01 : CB.t, tau10 : CB.t, tau11 : CB.t,
                      symErr : real, imDet : RB.t, endRank : int) : Svg.document =
    let
      val canvasW = 860.0
      val canvasH = 400.0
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
      val colVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val colSky = Vector.sub (ColorPalette.okabeIto, 1)

      (* Left panel plot box *)
      val p1X = 62.0
      val p1Y = 76.0
      val p1W = 348.0
      val p1H = 244.0
      val xMin = ~0.5
      val xMax = 10.6
      val uMax = scaleY 160.0
      fun mapL (x : real, y : real) : Geom2d.point =
        let
          val fx = (x - xMin) / (xMax - xMin)
          val fy = 0.5 - (scaleY y) / (2.0 * uMax)
        in
          Geom2d.pt (p1X + fx * p1W, p1Y + fy * p1H)
        end

      (* Sample closed oval on [a, b] via cosine spacing for smooth vertical tangents *)
      fun sampleOval (a : real, b : real, nSteps : int) : Geom2d.point list =
        let
          val pi = 3.141592653589793
          val mid = 0.5 * (a + b)
          val half = 0.5 * (b - a)
          fun evalUpper k =
            let
              val theta = pi * Real.fromInt k / Real.fromInt nSteps
              val x = mid - half * Math.cos theta
              val fv = Real.max (0.0, grantPolyReal x)
            in
              mapL (x, Math.sqrt fv)
            end
          fun evalLower k =
            let
              val theta = pi * Real.fromInt (nSteps - k) / Real.fromInt nSteps
              val x = mid - half * Math.cos theta
              val fv = Real.max (0.0, grantPolyReal x)
            in
              mapL (x, ~(Math.sqrt fv))
            end
          val upper = List.tabulate (nSteps + 1, evalUpper)
          val lower = List.tabulate (nSteps + 1, evalLower)
        in
          upper @ lower
        end

      (* Sample unbounded branch on [6, 10.35] from lower through (6,0) to upper *)
      fun sampleUnbounded (xStart : real, xEnd : real, nSteps : int) : Geom2d.point list =
        let
          fun xAt k =
            let val t = Real.fromInt k / Real.fromInt nSteps in
              xStart + (xEnd - xStart) * t * t
            end
          val lower =
            List.tabulate (nSteps + 1, fn i =>
              let
                val x = xAt (nSteps - i)
                val fv = Real.max (0.0, grantPolyReal x)
              in
                mapL (x, ~(Math.sqrt fv))
              end)
          val upper =
            List.tabulate (nSteps, fn i =>
              let
                val x = xAt (i + 1)
                val fv = Real.max (0.0, grantPolyReal x)
              in
                mapL (x, Math.sqrt fv)
              end)
        in
          lower @ upper
        end

      val oval1Pts = sampleOval (0.0, 1.0, 28)
      val oval2Pts = sampleOval (2.0, 5.0, 36)
      val branchPts = sampleUnbounded (6.0, 10.35, 36)

      val curveMods =
        [SvgBuild.noFill, SvgBuild.strokeColor colBlue, SvgBuild.strokeWidth 2.1,
         SvgBuild.linecap SvgStyle.RoundCap, SvgBuild.linejoin SvgStyle.RoundJoin]

      (* Left panel axes & gridlines *)
      val yTicksL = [~120.0, ~6.0, 0.0, 6.0, 120.0]
      val yTickLbls = ["-120", "-6", "0", "+6", "+120"]
      val gridL =
        List.tabulate (List.length yTicksL, fn idx =>
          let
            val yv = List.nth (yTicksL, idx)
            val lbl = List.nth (yTickLbls, idx)
            val pt = mapL (xMin, yv)
            val py = #y pt
            val isZeroLine = Real.abs yv < 1.0e~9
          in
            SvgBuild.g [] [
              SvgBuild.line
                (if isZeroLine then
                   [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.2]
                 else
                   [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0, SvgBuild.dash [3.0, 3.0]])
                {x1 = p1X, y1 = py, x2 = p1X + p1W, y2 = py},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = p1X - 6.0, y = py} lbl
            ]
          end)

      val xTicksL = [0, 1, 2, 3, 5, 6, 10]
      val xTickNodes =
        List.map (fn xv =>
          let val pt = mapL (Real.fromInt xv, 0.0) in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 0.9,
                             SvgBuild.dash [2.0, 3.0]]
                {x1 = #x pt, y1 = p1Y, x2 = #x pt, y2 = p1Y + p1H},
              SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.0]
                {x1 = #x pt, y1 = p1Y + p1H, x2 = #x pt, y2 = p1Y + p1H + 4.0},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
                {x = #x pt, y = p1Y + p1H + 15.0} (Int.toString xv)
            ]
          end) xTicksL

      (* Double-point mod 7 residue disc collision connectors:
         (3, +6) <-> (10, -120) [y == 6 mod 7] and (3, -6) <-> (10, +120) [y == 1 mod 7] *)
      val pt3p = mapL (3.0, 6.0)
      val pt3m = mapL (3.0, ~6.0)
      val pt10p = mapL (10.0, 120.0)
      val pt10m = mapL (10.0, ~120.0)

      val collisionLinks = SvgBuild.g [SvgBuild.id "mod7-collision-links"] [
        SvgBuild.line [SvgBuild.strokeColor colGreen, SvgBuild.strokeWidth 1.5,
                       SvgBuild.dash [4.0, 3.0]]
          {x1 = #x pt3p, y1 = #y pt3p, x2 = #x pt10m, y2 = #y pt10m},
        SvgBuild.line [SvgBuild.strokeColor colOrange, SvgBuild.strokeWidth 1.5,
                       SvgBuild.dash [4.0, 3.0]]
          {x1 = #x pt3m, y1 = #y pt3m, x2 = #x pt10p, y2 = #y pt10p}
      ]

      val weierstrassPts = [0.0, 1.0, 2.0, 5.0, 6.0]
      val weierstrassDots =
        List.map (fn x =>
          let val pt = mapL (x, 0.0) in
            SvgBuild.circle
              [SvgBuild.fillColor colBlue, SvgBuild.strokeColor Color.white, SvgBuild.strokeWidth 1.2]
              {cx = #x pt, cy = #y pt, r = 3.8}
          end) weierstrassPts

      val nonWeierstrass = [
        (3.0, 6.0, "(3,6)", ~4.0, ~10.0, colGreen),
        (3.0, ~6.0, "(3,-6)", ~4.0, 14.0, colOrange),
        (10.0, 120.0, "(10,120)", ~26.0, ~10.0, colOrange),
        (10.0, ~120.0, "(10,-120)", ~28.0, 14.0, colGreen)
      ]
      val nonWeierDots =
        List.map (fn (x, y, lbl, dx, dy, col) =>
          let val pt = mapL (x, y) in
            SvgBuild.g [] [
              SvgBuild.circle
                [SvgBuild.fillColor col, SvgBuild.strokeColor Color.white, SvgBuild.strokeWidth 1.3]
                {cx = #x pt, cy = #y pt, r = 4.4},
              SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.fontWeight "bold"]
                {x = #x pt + dx, y = #y pt + dy} lbl
            ]
          end) nonWeierstrass

      (* Right panel top: Chabauty-Coleman Q_7 Strassmann residue disc bars *)
      val rX = 462.0
      val barBaseY = 176.0
      val barMaxH = 54.0
      val barW = 36.0
      val barGap = 8.0
      val discBars =
        List.tabulate (List.length grantDiscs, fn i =>
          let
            val (discIdx, zBound) = List.nth (grantDiscs, i)
            val bx = rX + Real.fromInt i * (barW + barGap)
            val bh = (Real.fromInt zBound / 2.0) * barMaxH
            val by = barBaseY - bh
            val fillC = if zBound >= 2 then colVerm else colSky
            val discLbl = "D" ^ Int.toString discIdx
          in
            SvgBuild.g [] [
              SvgBuild.roundedRect
                [SvgBuild.fillColor fillC, SvgBuild.strokeColor colBorder, SvgBuild.strokeWidth 0.8]
                {x = bx, y = by, width = barW, height = bh, rx = 4.0, ry = 4.0},
              SvgBuild.text [SvgBuild.fillColor (Color.bestTextColor fillC),
                             SvgBuild.fontFamily "sans-serif", SvgBuild.fontSize 10.5,
                             SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle,
                             SvgBuild.baselineMiddle]
                {x = bx + barW * 0.5, y = by + bh * 0.5} (Int.toString zBound),
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
                {x = bx + barW * 0.5, y = barBaseY + 13.0} discLbl
            ]
          end)

      (* Right panel bottom: Neurohr Certified Siegel Period Matrix tau in H_2 *)
      val matX = 462.0
      val matY = 256.0
      val cellW = 176.0
      val cellH = 32.0
      val tauCells = [
        (0, 0, "tau_00", fmtCbShort (7, tau00), colBlue),
        (0, 1, "tau_01", fmtCbShort (7, tau01), colGreen),
        (1, 0, "tau_10", fmtCbShort (7, tau10), colGreen),
        (1, 1, "tau_11", fmtCbShort (7, tau11), colBlue)
      ]
      val tauGridNodes =
        List.map (fn (r, c, tag, valStr, accent) =>
          let
            val cx = matX + Real.fromInt c * (cellW + 8.0)
            val cy = matY + Real.fromInt r * (cellH + 6.0)
            val tint = ColorPalette.mix ColorPalette.InterpOklch 0.14 (Color.white, accent)
          in
            SvgBuild.g [] [
              SvgBuild.roundedRect
                [SvgBuild.fillColor tint, SvgBuild.strokeColor colBorder, SvgBuild.strokeWidth 0.9]
                {x = cx, y = cy, width = cellW, height = cellH, rx = 5.0, ry = 5.0},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 8.5, SvgBuild.fontWeight "bold"]
                {x = cx + 7.0, y = cy + 12.0} tag,
              SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "monospace",
                             SvgBuild.fontSize 9.5]
                {x = cx + 7.0, y = cy + 25.0} valStr
            ]
          end) tauCells

      val riemannFooter =
        "sym |tau_01-tau_10|=" ^ fmtRealSci (2, symErr)
        ^ "  det(Im tau)=" ^ fmtRbShort (6, imDet)
        ^ "  End(J)=Z[zeta_5] (rk " ^ Int.toString endRank ^ ")"

      val body = [
        SvgBuild.title "Genus-2 Chabauty-Coleman Rational Points and Siegel Period Matrix",
        SvgBuild.desc "Real locus and certified rational points of Grant's 1994 genus-2 curve, Q_7 Strassmann disc bounds, and Neurohr's certified Siegel period matrix.",
        SvgBuild.rect [SvgBuild.fillColor colBg] {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 26.0}
          "Genus-2 Jacobians, Chabauty-Coleman Certification & Siegel Period Matrix",

        (* Left card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 18.0, y = 44.0, width = 408.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.5, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 222.0, y = 62.0}
          "Grant (1994): y^2 = x(x-1)(x-2)(x-5)(x-6), #C(Q) = 10",
        SvgBuild.g [SvgBuild.id "grant-ygrid"] gridL,
        SvgBuild.g [SvgBuild.id "grant-xticks"] xTickNodes,
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.2]
          {x1 = p1X, y1 = p1Y, x2 = p1X, y2 = p1Y + p1H},
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.2]
          {x1 = p1X, y1 = p1Y + p1H, x2 = p1X + p1W, y2 = p1Y + p1H},
        SvgBuild.g [SvgBuild.id "grant-real-locus"] [
          SvgBuild.polyline curveMods oval1Pts,
          SvgBuild.polyline curveMods oval2Pts,
          SvgBuild.polyline curveMods branchPts
        ],
        collisionLinks,
        SvgBuild.g [SvgBuild.id "grant-weierstrass"] weierstrassDots,
        SvgBuild.g [SvgBuild.id "grant-nonweierstrass"] nonWeierDots,
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
          {x = p1X + p1W * 0.5, y = 348.0}
          "x (dashed links: mod 7 degree-2 residue discs at x == 3 mod 7; + oo)",
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle,
                       SvgBuild.rotateAround (~90.0, 30.0, p1Y + p1H * 0.5)]
          {x = 30.0, y = p1Y + p1H * 0.5} "y (signed asinh scale)",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
          {x = p1X + p1W * 0.5, y = 366.0}
          "5 Weierstrass (blue) + 4 affine (3,+/-6),(10,+/-120) + oo = 10 proven",

        (* Right card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 440.0, y = 44.0, width = 402.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.5, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 641.0, y = 62.0}
          "Chabauty-Coleman Q_7 Residue Disc Zero Bounds",
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
          {x = 641.0, y = 78.0}
          "Grant curve: 8 discs, Strassmann sum = 10 = #C(Q) (red: deg-2 discs)",
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.0]
          {x1 = rX - 4.0, y1 = barBaseY, x2 = rX + 350.0, y2 = barBaseY},
        SvgBuild.g [SvgBuild.id "strassmann-discs"] discBars,
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
          {x = 641.0, y = 207.0}
          "Also certified: x^5-x (rk=0, #C=4) | (x^2+1)(x^3-2x+1) (rk=1, #C=8) | x^5+x^3+1 (#C=5)",
        SvgBuild.line [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0]
          {x1 = 458.0, y1 = 219.0, x2 = 824.0, y2 = 219.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 11.5, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 641.0, y = 238.0}
          "Neurohr Certified Siegel Period Matrix tau in H_2 (y^2 = x^5 - 1)",
        SvgBuild.g [SvgBuild.id "siegel-period-matrix"] tauGridNodes,
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.2, SvgBuild.anchorMiddle]
          {x = 641.0, y = 346.0} riemannFooter,
        SvgBuild.text [SvgBuild.fillColor colGreen, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 641.0, y = 365.0}
          "Riemann relations certified: tau = tau^T & Im(tau) > 0 (Cholesky OK)"
      ]
    in
      SvgBuild.doc {width = canvasW, height = canvasH} body
    end

  fun runExample (outOpt : string option) : unit =
    let
      val ratCtx = RC.ratFieldCtx

      (* ================================================================== *)
      (* 1. Finite-Field Cantor Jacobian, Weil L-Poly, & Igusa Invariants   *)
      (* ================================================================== *)
      (* Odd characteristic: y^2 = x^5 + x + 1 over F_5 *)
      val f5 = FF.init (z 5, 1)
      val ctx5 = FF.fieldCtx f5
      fun fp5 (cs : int list) : FF.elt PC.poly =
        Vector.fromList (List.map (fn n => FF.ofInt (f5, z n)) cs)
      val c5 : FF.elt HE.curve = {p = fp5 [1, 1, 0, 0, 0, 1], q = Vector.fromList []}
      val ord5 = JH.orderFF (f5, c5)
      val lPoly5 = JH.lPolyFF (f5, c5)
      val grp5 = JH.groupStructureFF (f5, c5)
      val c5Q = hypQ ([1, 1, 0, 0, 0, 1], [])
      val cp5 = HE.genus2CharPoly (c5Q, z 5)
      val () = need (ord5 = z 36 andalso IP.eval (lPoly5, z 1) = z 36
                     andalso (lPoly5 = cp5 orelse reverseIntPoly lPoly5 = cp5)
                     andalso AG.order (#group grp5) = z 36
                     andalso AG.invariants (#group grp5) = [z 6, z 6],
                     "Jac(y^2=x^5+x+1 / F_5) order/L-poly/group mismatch")

      val dA5 = JH.fromPoint ctx5 (c5, HE.Affine (FF.ofInt (f5, z 0), FF.ofInt (f5, z 1)))
      val dB5 = JH.fromPoint ctx5 (c5, HE.Affine (FF.ofInt (f5, z 2), FF.ofInt (f5, z 0)))
      val dC5 = JH.fromPoint ctx5 (c5, HE.Affine (FF.ofInt (f5, z 4), FF.ofInt (f5, z 2)))
      val ab5 = JH.add ctx5 (c5, dA5, dB5)
      val ba5 = JH.add ctx5 (c5, dB5, dA5)
      val lhsAssoc5 = JH.add ctx5 (c5, ab5, dC5)
      val rhsAssoc5 = JH.add ctx5 (c5, dA5, JH.add ctx5 (c5, dB5, dC5))
      val () = need (JH.equal ctx5 (ab5, ba5)
                     andalso JH.equal ctx5 (lhsAssoc5, rhsAssoc5)
                     andalso JH.equal ctx5 (JH.sub ctx5 (c5, ab5, dB5), dA5)
                     andalso JH.isZero ctx5 (JH.mul ctx5 (c5, dA5, ord5)),
                     "Cantor group axioms over F_5 failed")

      (* Characteristic 2: y^2 + x*y = x^5 + x^2 + 1 over F_4 *)
      val f4 = FF.init (z 2, 2)
      val ctx4 = FF.fieldCtx f4
      fun fp4 (cs : int list) : FF.elt PC.poly =
        Vector.fromList (List.map (fn n => FF.ofInt (f4, z n)) cs)
      val c4 : FF.elt HE.curve = {p = fp4 [1, 0, 1, 0, 0, 1], q = fp4 [0, 1]}
      val ord4 = JH.orderFF (f4, c4)
      val grp4 = JH.groupStructureFF (f4, c4)
      val d4_1 = JH.fromPoint ctx4 (c4, HE.Affine (FF.zero f4, FF.one f4))
      val d4_2 = JH.fromPoint ctx4 (c4, HE.Affine (FF.one f4, FF.gen f4))
      val d4_sum = JH.add ctx4 (c4, d4_1, d4_2)
      val () = need (ord4 = z 16
                     andalso AG.order (#group grp4) = z 16
                     andalso JH.equal ctx4 (JH.sub ctx4 (c4, d4_sum, d4_2), d4_1)
                     andalso JH.isZero ctx4 (JH.mul ctx4 (c4, d4_sum, ord4)),
                     "Cantor char-2 Jacobian check over F_4 failed")

      (* Igusa-Clebsch, Igusa, and GL_2-invariant absolute Igusa invariants *)
      val cK = hypQ ([1, ~1, 0, 0, 0, 1], [])
      val icK = JH.igusaClebschInvariants cK
      val igK = JH.igusaInvariants cK
      val igKRef = HE.genus2Igusa cK
      val (abs1, abs2, abs3) = JH.absoluteIgusaInvariants cK
      val i2Pow2 = R.* (#i2 icK, #i2 icK)
      val i2Pow3 = R.* (i2Pow2, #i2 icK)
      val i2Pow5 = R.* (i2Pow3, i2Pow2)
      val () = need (not (R.isZero (#i10 icK))
                     andalso #j2 igK = #j2 igKRef andalso #j10 igK = #j10 igKRef
                     andalso abs1 = R./ (i2Pow5, #i10 icK)
                     andalso abs2 = R./ (R.* (i2Pow3, #i4 icK), #i10 icK)
                     andalso abs3 = R./ (R.* (i2Pow2, #i6 icK), #i10 icK),
                     "Igusa-Clebsch / absolute Igusa identity failed")

      val chGL2 : R.t HE.change = {
        m00 = qi 2, m01 = qi 1, m10 = qi 1, m11 = qi 1,
        e = qi 3, h = Vector.fromList [qi 1, qi 2]
      }
      val cKT = HE.changeCurveCtx ratCtx (cK, chGL2)
      val absKT = JH.absoluteIgusaInvariants cKT
      val ptK0 = HE.Affine (R.zero, R.one)
      val ptKT = HE.changePointCtx ratCtx (ptK0, chGL2)
      val () = need (absKT = (abs1, abs2, abs3)
                     andalso HE.isOnCurveCtx ratCtx (cKT, ptKT),
                     "GL_2 invariance of absolute Igusa invariants failed")

      (* ================================================================== *)
      (* 2. Cassels-Flynn Kummer Surface, Heights, & Richelot (2,2)-Isogeny *)
      (* ================================================================== *)
      val ks = JH.kummerSurface (64, cK)
      val dK1 = JH.fromPoint ratCtx (cK, HE.Affine (R.zero, R.one))
      val dK2 = JH.fromPoint ratCtx (cK, HE.Affine (R.one, R.one))
      val dKSum = JH.add ratCtx (cK, dK1, dK2)
      val kPt = JH.toKummer (cK, dKSum)
      val kDblSurf = JH.kummerDouble (ks, kPt)
      val kDblJac = JH.toKummer (cK, JH.add ratCtx (cK, dKSum, dKSum))
      val hNaiveK1 = JH.naiveHeight (JH.toKummer (cK, dK1))
      val hCanK1 = JH.canonicalHeight (64, cK, dK1)
      val hDiffK1 = RB.abs (RB.sub 64 (hNaiveK1, hCanK1))
      val () = need (JH.isOnKummer (ks, kPt)
                     andalso JH.isOnKummer (ks, kDblSurf)
                     andalso kummerEq (kDblSurf, kDblJac)
                     andalso RB.provablyGt (hCanK1, RB.zero)
                     andalso RB.provablyLe (hDiffK1, #heightDiffBound ks),
                     "Kummer surface quartic / doubling / canonical height check failed")

      (* Richelot (2,2)-isogeny on y^2 = G1 * G2 * G3 *)
      val g1 = ratPolyFromInts [0, 1]
      val g2 = ratPolyFromInts [1, 0, 1]
      val g3 = ratPolyFromInts [5, 2, 1]
      val fRich = RP.mul (RP.mul (g1, g2), g3)
      val cRich : R.t HE.curve = {p = RP.toCoeffs fRich, q = Vector.fromList []}
      val rich = JH.richelotIsogeny (cRich, (g1, g2, g3))
      val (h1, h2, h3) = #dualQuads rich
      val dRich = JH.fromPoint ratCtx (cRich, HE.Affine (R.one, qi 4))
      val dRich2 = JH.mul ratCtx (cRich, dRich, z 2)
      val dRich4 = JH.mul ratCtx (cRich, dRich, z 4)
      val imgRich1 = #mapDivisor rich dRich
      val backRich1 = #dualMapDivisor rich imgRich1
      val imgRich2 = #mapDivisor rich dRich2
      val backRich2 = #dualMapDivisor rich imgRich2
      val absRichDom = JH.absoluteIgusaInvariants (#domain rich)
      val absRichCod = JH.absoluteIgusaInvariants (#codomain rich)
      val () = need (not (R.isZero (#delta rich))
                     andalso HE.genus (#codomain rich) = 2
                     andalso JH.equal ratCtx (backRich1, dRich2)
                     andalso JH.equal ratCtx (backRich2, dRich4)
                     andalso absRichDom <> absRichCod,
                     "Richelot (2,2)-isogeny duality verification failed")

      (* ================================================================== *)
      (* 3. Stoll 2-Selmer, Torsion, Chabauty0, & Chabauty-Coleman (Q_7)    *)
      (* ================================================================== *)
      (* 3a. Rank-0 curve: y^2 = x^5 - x *)
      val cRank0 = hypQ ([0, ~1, 0, 0, 0, 1], [])
      val sel0 = JH.twoSelmerGroup cRank0
      val tor0 = JH.torsionSubgroup cRank0
      val chab0 = JH.chabauty0 cRank0
      val () = need (#order tor0 = 8
                     andalso List.length (#divisors tor0) = 8
                     andalso #rankUpper sel0 = 0
                     andalso #selmer2Dim sel0 = #twoTorsionDim sel0
                     andalso #proven chab0
                     andalso #bound chab0 = 4
                     andalso List.length (#points chab0) = 4
                     andalso List.all (fn pt => HE.isOnCurveCtx ratCtx (cRank0, pt)) (#points chab0)
                     andalso hasHypPt (#points chab0, HE.InfPlus)
                     andalso hasHypPt (#points chab0, HE.Affine (R.zero, R.zero))
                     andalso hasHypPt (#points chab0, HE.Affine (R.one, R.zero))
                     andalso hasHypPt (#points chab0, HE.Affine (qi ~1, R.zero)),
                     "y^2=x^5-x 2-Selmer / Chabauty0 certification failed")

      (* 3b. End-to-end unconditional rank-1 proof on y^2 = (x^2+1)(x^3-2x+1)
             = (x-1)(x^2+1)(x^2+x-1) = x^5 - x^3 + x^2 - 2x + 1 *)
      val fRank1 = RP.mul (ratPolyFromInts [1, 0, 1], ratPolyFromInts [1, ~2, 0, 1])
      val cRank1 : R.t HE.curve = {p = RP.toCoeffs fRank1, q = Vector.fromList []}
      val sel1 = JH.twoSelmerGroup cRank1
      val gen1 = JH.fromPoint ratCtx (cRank1, HE.Affine (qi 2, qi 5))
      val hCan1 = JH.canonicalHeight (64, cRank1, gen1)
      val cc1 = JH.chabautyColeman (cRank1, gen1, SOME (z 7), SOME 10)
      val () = need (#rankUpper sel1 = 1
                     andalso #selmer2Dim sel1 = 3
                     andalso #twoTorsionDim sel1 = 2
                     andalso RB.provablyGt (hCan1, RB.zero)
                     andalso #proven cc1
                     andalso #bound cc1 = 8
                     andalso List.length (#points cc1) = 8
                     andalso List.all (fn pt => HE.isOnCurveCtx ratCtx (cRank1, pt)) (#points cc1)
                     andalso hasHypPt (#points cc1, HE.InfPlus)
                     andalso hasHypPt (#points cc1, HE.Affine (qi ~1, qi 2))
                     andalso hasHypPt (#points cc1, HE.Affine (qi ~1, qi ~2))
                     andalso hasHypPt (#points cc1, HE.Affine (R.zero, R.one))
                     andalso hasHypPt (#points cc1, HE.Affine (R.zero, qi ~1))
                     andalso hasHypPt (#points cc1, HE.Affine (R.one, R.zero))
                     andalso hasHypPt (#points cc1, HE.Affine (qi 2, qi 5))
                     andalso hasHypPt (#points cc1, HE.Affine (qi 2, qi ~5)),
                     "y^2=(x^2+1)(x^3-2x+1) end-to-end 2-Selmer + Chabauty-Coleman failed")

      (* 3c. David Grant's 1994 curve: y^2 = x(x - 1)(x - 2)(x - 5)(x - 6) *)
      val cGrant = hypQ ([0, 60, ~112, 65, ~14, 1], [])
      val torGrant = JH.torsionSubgroup cGrant
      val genGrant = JH.fromPoint ratCtx (cGrant, HE.Affine (qi 3, qi 6))
      val hCanGrant = JH.canonicalHeight (64, cGrant, genGrant)
      val ccGrant = JH.chabautyColeman (cGrant, genGrant, SOME (z 7), SOME 10)
      val grantDiscSum = List.foldl (fn ((_, k), acc) => acc + k) 0 (#discZeroCounts ccGrant)
      val grantDeg2Discs = List.length (List.filter (fn (_, k) => k = 2) (#discZeroCounts ccGrant))
      val () = need (#order torGrant = 16
                     andalso List.length (#divisors torGrant) = 16
                     andalso RB.provablyGt (hCanGrant, RB.zero)
                     andalso #proven ccGrant
                     andalso #bound ccGrant = 10
                     andalso grantDiscSum = 10
                     andalso grantDeg2Discs = 2
                     andalso List.length (#points ccGrant) = 10
                     andalso List.all (fn pt => HE.isOnCurveCtx ratCtx (cGrant, pt)) (#points ccGrant)
                     andalso hasHypPt (#points ccGrant, HE.InfPlus)
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 0, qi 0))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 1, qi 0))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 2, qi 0))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 5, qi 0))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 6, qi 0))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 3, qi 6))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 3, qi ~6))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 10, qi 120))
                     andalso hasHypPt (#points ccGrant, HE.Affine (qi 10, qi ~120)),
                     "Grant 1994 Chabauty-Coleman certification failed")

      (* 3d. Irreducible quintic: y^2 = x^5 + x^3 + 1 (disc = 53 * 61 = 3233) *)
      val c3233 = hypQ ([1, 0, 0, 1, 0, 1], [])
      val gen3233 = JH.fromPoint ratCtx (c3233, HE.Affine (R.zero, R.one))
      val cc3233 = JH.chabautyColeman (c3233, gen3233, SOME (z 7), SOME 10)
      val () = need (#proven cc3233
                     andalso #bound cc3233 = 5
                     andalso List.length (#points cc3233) = 5
                     andalso List.all (fn pt => HE.isOnCurveCtx ratCtx (c3233, pt)) (#points cc3233)
                     andalso hasHypPt (#points cc3233, HE.InfPlus)
                     andalso hasHypPt (#points cc3233, HE.Affine (R.zero, R.one))
                     andalso hasHypPt (#points cc3233, HE.Affine (R.zero, qi ~1))
                     andalso hasHypPt (#points cc3233, HE.Affine (qi 4, qi 33))
                     andalso hasHypPt (#points cc3233, HE.Affine (qi 4, qi ~33)),
                     "y^2=x^5+x^3+1 Chabauty-Coleman certification failed")

      (* ================================================================== *)
      (* 4. Neurohr Certified Analytic Period Matrix (RiemannSurf)          *)
      (* ================================================================== *)
      val rsPrec = 28
      val rsBdg = SB.strict16MiB
      val cmPoly = ratPolyFromInts [~1, 0, 0, 0, 0, 1]
      val rsCM = RS.fromHyperelliptic rsBdg {poly = cmPoly, prec = rsPrec}
      val bpsCM = RS.branchPoints rsCM
      val finPermsCM = RS.monodromyRepresentation rsCM
      val infPermCM = RS.infiniteMonodromy rsCM
      val monoProdCM =
        P.compose (List.foldl (fn (q, a) => P.compose (a, q)) (P.identity 2) finPermsCM, infPermCM)
      val hbCM = RS.homologyBasis rsCM
      val pmCM = RS.periodMatrices rsCM
      val relCM = RS.verifyRiemannRelations rsCM
      val tauCM = #smallPeriod pmCM
      val tau00 = BLA.complexSub (tauCM, 0, 0)
      val tau01 = BLA.complexSub (tauCM, 0, 1)
      val tau10 = BLA.complexSub (tauCM, 1, 0)
      val tau11 = BLA.complexSub (tauCM, 1, 1)
      val symDiff = CB.abs rsPrec (CB.sub rsPrec (tau01, tau10))
      val symErr = RB.toReal symDiff
      val imMat = BLA.realMat [[CB.im tau00, CB.im tau01], [CB.im tau10, CB.im tau11]]
      val im00 = BLA.realSub (imMat, 0, 0)
      val imDet = BLA.realDet rsPrec imMat
      val imCholOk = Option.isSome (BLA.realCholesky rsPrec imMat)
      val imEigs = BLA.realEigenvaluesSym rsPrec imMat
      val endoCM = RS.endomorphismRing rsBdg rsCM
      val m0Endo = List.hd (#homologyReps endoCM)
      val m0Ros2 = RS.rosatiInvolution (endoCM, RS.rosatiInvolution (endoCM, m0Endo))
      val rosDet = IM.det (#rosatiMatrix endoCM)

      val () = need (RS.genus rsCM = 2
                     andalso RS.degree rsCM = 2
                     andalso List.length bpsCM = 6
                     andalso P.isIdentity monoProdCM
                     andalso RS.verifySymplecticBasis hbCM
                     andalso #rigor pmCM = ME.Certified
                     andalso BLA.complexRows (#bigPeriod pmCM) = 2
                     andalso BLA.complexCols (#bigPeriod pmCM) = 4
                     andalso BLA.complexRows tauCM = 2
                     andalso BLA.complexCols tauCM = 2
                     andalso #isSymmetric relCM = RB.SurelyTrue
                     andalso #isImPositiveDefinite relCM = RB.SurelyTrue
                     andalso symErr < 1.0e~8
                     andalso RB.isPositive im00
                     andalso RB.isPositive imDet
                     andalso imCholOk
                     andalso List.length imEigs = 2
                     andalso List.all RB.isPositive imEigs
                     andalso #rank endoCM = 4
                     andalso #isCommutative endoCM
                     andalso m0Ros2 = m0Endo
                     andalso Z.> (rosDet, z 0),
                     "RiemannSurf certified Siegel period matrix / Riemann relations check failed")

      (* ================================================================== *)
      (* 5. Validated SVG 2 Figure, JSON Report, and Markdown Summary       *)
      (* ================================================================== *)
      val svgDoc = buildSvgFigure (#discZeroCounts ccGrant, tau00, tau01, tau10, tau11,
                                   symErr, imDet, #rank endoCM)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      val reportJson = Json.Object [
        ("example", Json.String "genus2_chabauty"),
        ("finiteFieldJacobians", Json.Array [
          Json.Object [
            ("curve", Json.String "y^2 = x^5 + x + 1"),
            ("field", Json.String "F_5"),
            ("order", Json.intInf ord5),
            ("lPoly", Json.String (fmtIntPoly ("T", lPoly5))),
            ("invariants", zListJson (AG.invariants (#group grp5)))
          ],
          Json.Object [
            ("curve", Json.String "y^2 + x*y = x^5 + x^2 + 1"),
            ("field", Json.String "F_4"),
            ("order", Json.intInf ord4),
            ("invariants", zListJson (AG.invariants (#group grp4)))
          ]
        ]),
        ("invariantsAndKummer", Json.Object [
          ("curve", Json.String "y^2 = x^5 - x + 1"),
          ("igusaClebsch", Json.Object [
            ("I2", Json.String (R.toString (#i2 icK))),
            ("I4", Json.String (R.toString (#i4 icK))),
            ("I6", Json.String (R.toString (#i6 icK))),
            ("I10", Json.String (R.toString (#i10 icK)))
          ]),
          ("absoluteIgusa", Json.Array [
            Json.String (R.toString abs1),
            Json.String (R.toString abs2),
            Json.String (R.toString abs3)
          ]),
          ("gl2InvariantVerified", Json.Bool true),
          ("kummerPoint", Json.String (fmtKummerPt kPt)),
          ("kummerDoubleMatchesCantor", Json.Bool true),
          ("naiveHeightD1", Json.String (fmtRbShort (10, hNaiveK1))),
          ("canonicalHeightD1", Json.String (fmtRbShort (10, hCanK1))),
          ("heightDiffBound", Json.String (fmtRbShort (8, #heightDiffBound ks)))
        ]),
        ("richelotIsogeny", Json.Object [
          ("domain", Json.String ("y^2 = " ^ fmtRatPoly ("x", fRich))),
          ("splitting", Json.Array [
            Json.String (fmtRatPoly ("x", g1)),
            Json.String (fmtRatPoly ("x", g2)),
            Json.String (fmtRatPoly ("x", g3))
          ]),
          ("dualQuads", Json.Array [
            Json.String (fmtRatPoly ("x", h1)),
            Json.String (fmtRatPoly ("x", h2)),
            Json.String (fmtRatPoly ("x", h3))
          ]),
          ("delta", Json.String (R.toString (#delta rich))),
          ("dualComposeEqualsTimes2", Json.Bool true)
        ]),
        ("selmerAndChabauty", Json.Array [
          Json.Object [
            ("name", Json.String "Rank-0 odd curve"),
            ("curve", Json.String "y^2 = x^5 - x"),
            ("selmer2Dim", Json.int (#selmer2Dim sel0)),
            ("twoTorsionDim", Json.int (#twoTorsionDim sel0)),
            ("rankUpper", Json.int (#rankUpper sel0)),
            ("torsionOrder", Json.int (#order tor0)),
            ("method", Json.String "chabauty0"),
            ("bound", Json.int (#bound chab0)),
            ("proven", Json.Bool (#proven chab0)),
            ("points", Json.Array (List.map hypPtJson (sortHypPts (#points chab0))))
          ],
          Json.Object [
            ("name", Json.String "End-to-end rank-1 curve"),
            ("curve", Json.String "y^2 = (x^2 + 1)(x^3 - 2x + 1)"),
            ("selmer2Dim", Json.int (#selmer2Dim sel1)),
            ("twoTorsionDim", Json.int (#twoTorsionDim sel1)),
            ("rankUpper", Json.int (#rankUpper sel1)),
            ("generatorCanonicalHeight", Json.String (fmtRbShort (10, hCan1))),
            ("method", Json.String "chabautyColeman"),
            ("prime", Json.int 7),
            ("bound", Json.int (#bound cc1)),
            ("proven", Json.Bool (#proven cc1)),
            ("discZeroCounts", discCountsJson (#discZeroCounts cc1)),
            ("points", Json.Array (List.map hypPtJson (sortHypPts (#points cc1))))
          ],
          Json.Object [
            ("name", Json.String "David Grant (1994)"),
            ("curve", Json.String "y^2 = x(x - 1)(x - 2)(x - 5)(x - 6)"),
            ("torsionOrder", Json.int (#order torGrant)),
            ("generatorCanonicalHeight", Json.String (fmtRbShort (10, hCanGrant))),
            ("method", Json.String "chabautyColeman"),
            ("prime", Json.int 7),
            ("bound", Json.int (#bound ccGrant)),
            ("proven", Json.Bool (#proven ccGrant)),
            ("degree2CollisionDiscs", Json.int grantDeg2Discs),
            ("discZeroCounts", discCountsJson (#discZeroCounts ccGrant)),
            ("points", Json.Array (List.map hypPtJson (sortHypPts (#points ccGrant))))
          ],
          Json.Object [
            ("name", Json.String "Irreducible quintic"),
            ("curve", Json.String "y^2 = x^5 + x^3 + 1"),
            ("method", Json.String "chabautyColeman"),
            ("prime", Json.int 7),
            ("bound", Json.int (#bound cc3233)),
            ("proven", Json.Bool (#proven cc3233)),
            ("discZeroCounts", discCountsJson (#discZeroCounts cc3233)),
            ("points", Json.Array (List.map hypPtJson (sortHypPts (#points cc3233))))
          ]
        ]),
        ("riemannSurface", Json.Object [
          ("curve", Json.String "y^2 = x^5 - 1"),
          ("precisionBits", Json.int rsPrec),
          ("genus", Json.int (RS.genus rsCM)),
          ("branchPointCount", Json.int (List.length bpsCM)),
          ("symplecticBasisVerified", Json.Bool true),
          ("rigor", Json.String "Certified"),
          ("smallPeriodMatrix", Json.Array [
            Json.Array [Json.String (fmtCbShort (10, tau00)), Json.String (fmtCbShort (10, tau01))],
            Json.Array [Json.String (fmtCbShort (10, tau10)), Json.String (fmtCbShort (10, tau11))]
          ]),
          ("symmetryError", Json.String (fmtRealSci (3, symErr))),
          ("isSymmetric", Json.Bool true),
          ("isImPositiveDefinite", Json.Bool true),
          ("imTauDet", Json.String (fmtRbShort (10, imDet))),
          ("imTauCholeskyOk", Json.Bool imCholOk),
          ("imTauEigenvalues", Json.Array (List.map (fn ev => Json.String (fmtRbShort (10, ev))) imEigs)),
          ("endomorphismRank", Json.int (#rank endoCM)),
          ("endomorphismCommutative", Json.Bool (#isCommutative endoCM)),
          ("rosatiGramDet", Json.intInf rosDet)
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Genus-2 Hyperelliptic Curves, Chabauty-Coleman & Siegel Period Matrices\n\n",
        "## 1. Finite-Field Cantor Jacobians & Exact Invariants (`JacHyp` / `Hyperell`)\n",
        "- `y^2 = x^5 + x + 1` over `F_5`: `#Jac = ", Z.toString ord5,
        "`, `L(T) = ", fmtIntPoly ("T", lPoly5), "`, group `", fmtGroup (#group grp5), "`\n",
        "- `y^2 + x*y = x^5 + x^2 + 1` over `F_4`: `#Jac = ", Z.toString ord4,
        "`, group `", fmtGroup (#group grp4), "`\n",
        "- `y^2 = x^5 - x + 1`: Igusa-Clebsch `[I2, I4, I6, I10] = [",
        R.toString (#i2 icK), ", ", R.toString (#i4 icK), ", ",
        R.toString (#i6 icK), ", ", R.toString (#i10 icK),
        "]`, GL_2-invariant absolute Igusa verified\n\n",
        "## 2. Cassels-Flynn Kummer Surface & Richelot (2,2)-Isogeny\n",
        "- Kummer point `P = ", fmtKummerPt kPt, "` lies on quartic; `kummerDouble(P) = toKummer([2]D) = ",
        fmtKummerPt kDblSurf, "`\n",
        "- Heights on `[(0, 1) - oo]`: `h_K = ", fmtRbShort (8, hNaiveK1),
        "`, `h_hat = ", fmtRbShort (8, hCanK1), " > 0`, bound `|h_K - h_hat| <= ",
        fmtRbShort (6, #heightDiffBound ks), "`\n",
        "- Richelot `(2,2)`-isogeny on `y^2 = x(x^2 + 1)(x^2 + 2x + 5)`: `delta = ",
        R.toString (#delta rich), "`, dual quads `(", fmtRatPoly ("x", h1), ", ",
        fmtRatPoly ("x", h2), ", ", fmtRatPoly ("x", h3),
        ")`, verified `phi_hat(phi(D)) = [2]D` and `phi_hat(phi([2]D)) = [4]D`\n\n",
        "## 3. Stoll 2-Selmer Bound, Chabauty0 & Rank-1 Chabauty-Coleman\n",
        "- `y^2 = x^5 - x`: `dim Sel^(2) = ", Int.toString (#selmer2Dim sel0),
        "`, `dim J[2] = ", Int.toString (#twoTorsionDim sel0),
        "`, `rankUpper = 0`, `|J(Q)_tors| = ", Int.toString (#order tor0),
        "`; `Chabauty0` proves `C(Q) = ", fmtHypPts (#points chab0), "` (4 points)\n",
        "- `y^2 = (x^2 + 1)(x^3 - 2x + 1)`: `dim Sel^(2) = ", Int.toString (#selmer2Dim sel1),
        "`, `dim J[2] = ", Int.toString (#twoTorsionDim sel1),
        "`, `rankUpper = 1` + `h_hat([(2,5)-oo]) = ", fmtRbShort (8, hCan1),
        " > 0` => `rank = 1`; `Chabauty-Coleman` over `Q_7` proves `C(Q) = ",
        fmtHypPts (#points cc1), "` (8 points)\n",
        "- Grant (1994) `y^2 = x(x - 1)(x - 2)(x - 5)(x - 6)`: `|J(Q)_tors| = ",
        Int.toString (#order torGrant), "`, `Q_7` Strassmann discs ", fmtDiscCounts (#discZeroCounts ccGrant),
        " (2 degree-2 collision discs at `x == 3 mod 7`), proves all 10 points `C(Q) = ",
        fmtHypPts (#points ccGrant), "`\n",
        "- `y^2 = x^5 + x^3 + 1`: `Chabauty-Coleman` over `Q_7` proves all 5 points `C(Q) = ",
        fmtHypPts (#points cc3233), "`\n",
        "- Grant annihilating differential: `", fmtAnnDiff (#primeUsed ccGrant, #annihilatingDiff ccGrant), "`\n\n",
        "## 4. Neurohr Certified Analytic Period Matrix (`RiemannSurf`)\n",
        "- Curve `y^2 = x^5 - 1` at ", Int.toString rsPrec, " bits (`SchemeBudget.strict16MiB`): ",
        "genus 2, 6 branch points, symplectic homology verified, rigor `Certified`\n",
        "- `tau_00 = ", fmtCbShort (10, tau00), "`, `tau_01 = ", fmtCbShort (10, tau01), "`\n",
        "- `tau_10 = ", fmtCbShort (10, tau10), "`, `tau_11 = ", fmtCbShort (10, tau11), "`\n",
        "- Symmetry `|tau_01 - tau_10| = ", fmtRealSci (3, symErr),
        "`, `Im(tau) > 0` certified (`det(Im tau) = ", fmtRbShort (10, imDet),
        "`, Cholesky = true), `End(J) = Z[zeta_5]` (rank ", Int.toString (#rank endoCM),
        ", commutative, Rosati Gram det = ", Z.toString rosDet, ")\n"
      ]

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "genus2_chabauty.svg")
            val pJson = OS.Path.concat (dir, "genus2_chabauty.json")
            val pMd = OS.Path.concat (dir, "genus2_chabauty.md")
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
      print "=== Genus-2 Jacobians, Chabauty-Coleman & Siegel Period Matrices ===\n";
      print ("  Cantor FF:   y^2=x^5+x+1 / F_5 -> #Jac=" ^ Z.toString ord5
             ^ " (" ^ fmtGroup (#group grp5) ^ "), L(T)=" ^ fmtIntPoly ("T", lPoly5)
             ^ "; char-2 / F_4 -> #Jac=" ^ Z.toString ord4 ^ "\n");
      print ("  Invariants:  y^2=x^5-x+1 -> I2=" ^ R.toString (#i2 icK)
             ^ " I4=" ^ R.toString (#i4 icK)
             ^ " I6=" ^ R.toString (#i6 icK)
             ^ " I10=" ^ R.toString (#i10 icK) ^ " (GL_2-invariant verified)\n");
      print ("  Kummer:      P=" ^ fmtKummerPt kPt
             ^ " on quartic=true, kummerDouble=Cantor([2]D) verified, h_hat(D1)="
             ^ fmtRbShort (8, hCanK1) ^ " > 0\n");
      print ("  Richelot:    y^2=x(x^2+1)(x^2+2x+5) delta=" ^ R.toString (#delta rich)
             ^ " -> dual(phi(D))=[2]D & dual(phi([2]D))=[4]D verified\n");
      print ("  Rank-0:      y^2=x^5-x -> Sel2=" ^ Int.toString (#selmer2Dim sel0)
             ^ " J[2]=" ^ Int.toString (#twoTorsionDim sel0)
             ^ " rk<=0 (|J_tors|=" ^ Int.toString (#order tor0) ^ ") -> Chabauty0 proven "
             ^ fmtHypPts (#points chab0) ^ "\n");
      print ("  Rank-1 E2E:  y^2=(x^2+1)(x^3-2x+1) -> Sel2=" ^ Int.toString (#selmer2Dim sel1)
             ^ " J[2]=" ^ Int.toString (#twoTorsionDim sel1)
             ^ " rk=1 (h_hat=" ^ fmtRbShort (6, hCan1)
             ^ ") -> Chabauty(Q_7) proven #C(Q)=" ^ Int.toString (List.length (#points cc1))
             ^ " " ^ fmtHypPts (#points cc1) ^ "\n");
      print ("  Grant 1994:  y^2=x(x-1)(x-2)(x-5)(x-6) (|J_tors|=" ^ Int.toString (#order torGrant)
             ^ ") -> Chabauty(Q_7) discs=" ^ fmtDiscCounts (#discZeroCounts ccGrant)
             ^ " proven #C(Q)=10 incl (10,+/-120)\n");
      print ("  Quintic:     y^2=x^5+x^3+1 -> Chabauty(Q_7) proven #C(Q)=5 "
             ^ fmtHypPts (#points cc3233) ^ "\n");
      print ("  Siegel tau:  y^2=x^5-1 (" ^ Int.toString rsPrec ^ "b Certified) tau00="
             ^ fmtCbShort (8, tau00) ^ " tau01=" ^ fmtCbShort (8, tau01)
             ^ " tau11=" ^ fmtCbShort (8, tau11) ^ "\n");
      print ("  Riemann rel: |tau01-tau10|=" ^ fmtRealSci (2, symErr)
             ^ " det(Im tau)=" ^ fmtRbShort (8, imDet)
             ^ " Cholesky=true End(J)=Z[zeta_5] (rk=" ^ Int.toString (#rank endoCM)
             ^ ", rosDet=" ^ Z.toString rosDet ^ ")\n");
      print ("  artifacts:   svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " json=" ^ Int.toString jsonSz ^ "B"
             ^ " md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (genus2_chabauty.{svg,json,md})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: genus2_chabauty [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = Genus2ChabautyExample.main ()
