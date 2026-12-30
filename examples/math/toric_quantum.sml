(* Standalone Rune-only example: Reflexive Lattice Polytopes, Toric Fano
   Varieties, & Quantum Stabilizer / CSS Error-Correcting Codes:
     - 2D & 3D reflexive lattice polytopes in lib/math/polytope (Polytope, Cone):
       P^2, P^1 x P^1, self-dual del Pezzo dP_6 hexagon, singular P(1,1,2),
       and 3D reflexive P^3 simplex & 3-octahedron / centered 3-cube (P^1)^3:
       polar duality (P^oo = P), Ehrhart polynomials & palindromic h*-vectors,
       Noether's 12-theorem across all 16 reflexive 2D polygons, and normal fans
     - Toric Fano varieties in lib/math/scheme (ToricVar): smoothness, Fano &
       Gorenstein certification, Picard rank, Betti numbers, anticanonical
       degree (-K_X)^d = Vol_norm(P^o), Riemann-Roch sections h^0(-K_X),
       Nef/Mori cone duality, and crepant toric resolution of P(1,1,2) -> F_2
     - Quantum stabilizer & CSS codes in lib/math/code (QuantumCode, LinCode):
       5-qubit [[5,1,3]], Steane CSS [[7,1,3]], degenerate Shor CSS [[9,1,3]],
       Golay CSS [[23,1,7]], and Kitaev toric codes [[8,2,2]] & [[18,2,3]]:
       Pauli commutation H_x H_z^T - H_z H_x^T = 0, symplectic weight
       enumerators (A(z), B(z)), quantum MacWilliams duality, exact quantum
       minimum distance, purity vs degeneracy, and logical operator witnesses
     - Validated SVG 2 2-panel reflexive polygon + quantum weight-enumerator
       figure + JSON + Markdown report export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure ToricQuantumExample =
struct
  structure R = Rational
  structure Z = IntInf
  structure FF = FiniteField
  structure AG = AbelianGroup
  structure IP = IntPoly
  structure C = Cone
  structure Poly = Polytope
  structure SB = SchemeBudget
  structure TV = ToricVar
  structure CB = CodeBudget
  structure LC = LinCode
  structure QC = QuantumCode

  fun z (n : int) : Z.int = Z.fromInt n
  fun qi (n : int) : R.t = R.fromInt n

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("toric_quantum failed: " ^ msg)

  fun ratToReal (r : R.t) : real =
    Real.fromLargeInt (R.num r) / Real.fromLargeInt (R.den r)

  fun fmtIntList (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun fmtZVec (v : Z.int vector) : string =
    "[" ^ String.concatWith ", " (Vector.foldr (fn (x, acc) => Z.toString x :: acc) [] v) ^ "]"

  fun fmtEhrhart (cs : R.t vector) : string =
    let
      val n = Vector.length cs
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val c = Vector.sub (cs, i) in
            if R.isZero c then collect (i + 1, acc)
            else
              let
                val term =
                  if i = 0 then R.toString c
                  else if i = 1 then
                    (if c = R.one then "t" else R.toString c ^ "*t")
                  else
                    (if c = R.one then "t^" ^ Int.toString i
                     else R.toString c ^ "*t^" ^ Int.toString i)
              in
                collect (i + 1, term :: acc)
              end
          end
      val terms = collect (0, [])
    in
      if List.null terms then "0" else String.concatWith " + " terms
    end

  fun fmtPolyZ (varName : string, p : IP.t) : string =
    let
      val cs = IP.toCoeffs p
      val n = Vector.length cs
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = Vector.sub (cs, i) in
            if c = z 0 then collect (i + 1, acc)
            else
              let
                val s =
                  if i = 0 then Z.toString c
                  else if c = z 1 then varName ^ "^" ^ Int.toString i
                  else Z.toString c ^ "*" ^ varName ^ "^" ^ Int.toString i
              in
                collect (i + 1, s :: acc)
              end
          end
      val parts = collect (0, [])
    in
      if List.null parts then "0" else String.concatWith " + " parts
    end

  fun isPalindromic (v : Z.int vector) : bool =
    let
      val n = Vector.length v
      fun go i =
        if i >= n div 2 then true
        else Vector.sub (v, i) = Vector.sub (v, n - 1 - i) andalso go (i + 1)
    in
      go 0
    end

  fun weightDistJson (wd : QC.weight_dist) : Json.value =
    Json.Array (List.map (fn (w, c) =>
      Json.Object [("weight", Json.int w), ("count", Json.intInf c)]) wd)

  fun intListJson (xs : int list) : Json.value =
    Json.Array (List.map Json.int xs)

  fun zVecJson (v : Z.int vector) : Json.value =
    Json.Array (Vector.foldr (fn (x, acc) => Json.intInf x :: acc) [] v)

  type toric_summary = {
    name : string,
    dim : int,
    verts : int,
    dualVerts : int,
    dualPts : int,
    ehrhart : string,
    hStar : Z.int vector,
    picardRank : int,
    euler : int,
    betti : int list,
    antiKDeg : R.t,
    h0AntiK : int,
    smooth : bool,
    fano : bool
  }

  fun analyzeReflexiveFano (sBdg : SB.t, name : string, pFan : Poly.t,
                            expSmooth : bool, expPic : int, expAntiK : R.t,
                            expH0 : int, expEuler : int, expBetti : int list) : toric_summary =
    let
      val d = Poly.dimension pFan
      val () = need (Poly.isReflexive pFan, name ^ ": fan polytope not reflexive")
      val pDual = Poly.polar pFan
      val () = need (Poly.isReflexive pDual, name ^ ": polar dual not reflexive")
      val () = need (Poly.polar pDual = pFan, name ^ ": polar involution P^oo <> P")

      (* Ehrhart polynomial & palindromic Hibi h*-vector of dual section polytope P^o *)
      val ehr = Poly.ehrhartPolynomial pDual
      val hStar = Poly.hStarVector pDual
      val ptsDual = List.length (Poly.points pDual)
      val () = need (isPalindromic hStar, name ^ ": reflexive h*-vector not palindromic")
      val () = need (Poly.evalEhrhart (ehr, z 0) = R.one
                     andalso Poly.evalEhrhart (ehr, z 1) = R.fromInt ptsDual
                     andalso Poly.evalEhrhart (ehr, z 2) = R.fromIntInf (Poly.countDilate (pDual, z 2)),
                     name ^ ": Ehrhart evaluation mismatch")

      (* Inner normal fan of P^o agrees with face-spanning fan of P *)
      val nFan = Poly.normalFan pDual
      val () = need (C.isCompleteFan nFan, name ^ ": normalFan not complete")

      val nV = List.length (Poly.vertices pFan)
      val varNames = Vector.tabulate (nV, fn i => "x" ^ Int.toString i)
      val xVar = TV.fromFanoPolytope (pFan, varNames)
      val antiK = TV.anticanonicalDivisor xVar
      val secP = TV.sectionPolytope sBdg antiK
      val () = need (secP = pDual, name ^ ": sectionPolytope(-K_X) <> P^o")

      val pic = TV.picardInfo xVar
      val antiKDeg = TV.selfIntersection sBdg antiK
      val h0AntiK = TV.riemannRochDim sBdg antiK
      val euler = TV.eulerCharacteristic xVar
      val betti = TV.bettiNumbers xVar
      val smooth = TV.isSmooth xVar
      val fano = TV.isFano sBdg xVar

      val () = need (TV.dimension xVar = d
                     andalso TV.isComplete xVar
                     andalso TV.isProjective sBdg xVar
                     andalso TV.isGorenstein xVar
                     andalso fano
                     andalso smooth = expSmooth
                     andalso #picardRank pic = expPic
                     andalso List.null (AG.invariants (#picardGroup pic))
                     andalso antiKDeg = expAntiK
                     andalso antiKDeg = Poly.normalizedVolume pDual
                     andalso h0AntiK = expH0
                     andalso h0AntiK = ptsDual
                     andalso euler = expEuler
                     andalso betti = expBetti,
                     name ^ ": toric Fano invariant check failed")

      val nef = TV.nefCone sBdg xVar
      val mori = TV.moriCone sBdg xVar
      val () = need (C.dual nef = mori, name ^ ": Mori cone <> dual(Nef cone)")
    in
      {
        name = name,
        dim = d,
        verts = nV,
        dualVerts = List.length (Poly.vertices pDual),
        dualPts = ptsDual,
        ehrhart = fmtEhrhart ehr,
        hStar = hStar,
        picardRank = #picardRank pic,
        euler = euler,
        betti = betti,
        antiKDeg = antiKDeg,
        h0AntiK = h0AntiK,
        smooth = smooth,
        fano = fano
      }
    end

  type quantum_summary = {
    name : string,
    n : int,
    k : int,
    d : int,
    isCss : bool,
    isPure : bool,
    qSingleton : int,
    aPolyOpt : string option,
    bPolyOpt : string option,
    aDistOpt : QC.weight_dist option,
    bDistOpt : QC.weight_dist option
  }

  fun analyzeQuantumCode (cBdg : CB.t, name : string, qc : QC.t,
                          expN : int, expK : int, expD : int,
                          expCss : bool, expPure : bool,
                          computeWeights : bool) : quantum_summary =
    let
      val ff = QC.field qc
      val (hx, hz) = QC.stabilizerMatrix qc
      val () = need (QC.isCommuting (ff, hx, hz), name ^ ": Pauli commutation H_x H_z^T - H_z H_x^T = 0 failed")
      val n = QC.length qc
      val k = QC.dimension qc
      val s = QC.stabilizerRank qc
      val () = need (n = expN andalso k = expK andalso s = n - k
                     andalso QC.isCss qc = expCss,
                     name ^ ": basic parameters mismatch")
      val qSing = QC.quantumSingletonBound (n, k)
      val bkqc = QC.bkqcBounds (z 2, n, k)
      val () = need (expD <= qSing andalso expD <= #dMax bkqc,
                     name ^ ": distance violates quantum Singleton / BKQC upper bound")

      val (dist, pure, witOpt) =
        case QC.minimumDistance cBdg qc of
          MathError.Decided {distance, isPure, witness} => (distance, isPure, witness)
        | MathError.Undetermined _ => raise Fail (name ^ ": minimumDistance undetermined")
      val () = need (dist = expD andalso pure = expPure,
                     name ^ ": exact minimum distance or purity mismatch")
      val () =
        case witOpt of
          NONE => ()
        | SOME wit =>
            need (QC.symplecticWeight wit = dist
                  andalso QC.inNormalizer (qc, wit)
                  andalso not (QC.inStabilizer (qc, wit)),
                  name ^ ": logical operator witness invalid")

      val (aPolyOpt, bPolyOpt, aDistOpt, bDistOpt) =
        if not computeWeights then (NONE, NONE, NONE, NONE)
        else
          let
            val {aDist, bDist} = QC.weightDistributions cBdg qc
            val (aPoly, bPoly) = QC.weightEnumerators cBdg qc
            val stabCard = Z.pow (z 2, s)
            val normCard = Z.pow (z 2, n + k)
            val macB = QC.quantumMacWilliams {
              q = z 2, length = n, stabilizerCard = stabCard, aDist = aDist
            }
            val () = need (macB = bDist, name ^ ": quantum MacWilliams identity A(z) -> B(z) failed")
            val () = need (IP.eval (aPoly, z 1) = stabCard
                           andalso IP.eval (bPoly, z 1) = normCard,
                           name ^ ": weight enumerator totals mismatch")
            (* Verify minimum weight w > 0 with B_w > A_w equals exact quantum distance d *)
            fun countAt (wd : QC.weight_dist, w : int) : Z.int =
              case List.find (fn (wi, _) => wi = w) wd of
                SOME (_, c) => c
              | NONE => z 0
            fun firstDiff w =
              if w > n then ~1
              else if countAt (bDist, w) > countAt (aDist, w) then w
              else firstDiff (w + 1)
            val () = need (firstDiff 1 = dist,
                           name ^ ": first logical weight B_w > A_w <> exact distance")
          in
            (SOME (fmtPolyZ ("z", aPoly)), SOME (fmtPolyZ ("z", bPoly)), SOME aDist, SOME bDist)
          end
    in
      {
        name = name,
        n = n,
        k = k,
        d = dist,
        isCss = QC.isCss qc,
        isPure = pure,
        qSingleton = qSing,
        aPolyOpt = aPolyOpt,
        bPolyOpt = bPolyOpt,
        aDistOpt = aDistOpt,
        bDistOpt = bDistOpt
      }
    end

  (* Sort 2D polygon vertices counter-clockwise around the origin for SVG drawing. *)
  fun sortCCW (vs : R.t vector list) : Geom2d.point list =
    let
      val pts =
        List.map (fn v =>
          let
            val x = ratToReal (Vector.sub (v, 0))
            val y = ratToReal (Vector.sub (v, 1))
          in
            (Math.atan2 (y, x), Geom2d.pt (x, y))
          end) vs
      fun ins (item as (a, _), []) = [item]
        | ins (item as (a, _), (h as (b, _)) :: rest) =
            if a <= b then item :: h :: rest else h :: ins (item, rest)
      val sorted = List.foldl ins [] pts
    in
      List.map #2 sorted
    end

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

  (* Build validated 2-panel SVG 2 figure:
       Left panel:  2D reflexive lattice polygons (P^2, P^1xP^1, dP_6 hexagon) and polar duals
       Right panel: Symplectic weight enumerators (A_w vs B_w) for [[5,1,3]] and Steane [[7,1,3]] *)
  fun buildSvgFigure (pP2 : Poly.t, pP1P1 : Poly.t, pDP6 : Poly.t,
                      q5 : quantum_summary, qSteane : quantum_summary) : Svg.document =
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
      val colPurple = Vector.sub (ColorPalette.okabeIto, 6)

      (* Left panel: three mini lattice boxes for P^2, P^1xP^1, dP_6 *)
      fun polyTile (cx : real, cy : real, scale : real, title : string,
                    sub : string, col : Color.t, pFan : Poly.t) =
        let
          val pDual = Poly.polar pFan
          fun toPx (pt : Geom2d.point) : Geom2d.point =
            Geom2d.pt (cx + #x pt * scale, cy - #y pt * scale)
          val dualPts = List.map toPx (sortCCW (Poly.vertices pDual))
          val fanPts = List.map toPx (sortCCW (Poly.vertices pFan))
          val latticeDots =
            List.concat (List.tabulate (5, fn ix =>
              let val lx = ix - 2 in
                List.tabulate (5, fn iy =>
                  let val ly = iy - 2 in
                    SvgBuild.circle [SvgBuild.fillColor (Color.fromRgb8 (203, 213, 225))]
                      {cx = cx + Real.fromInt lx * scale, cy = cy - Real.fromInt ly * scale, r = 1.6}
                  end)
              end))
          val fanRays =
            List.map (fn pt =>
              SvgBuild.line [SvgBuild.strokeColor col, SvgBuild.strokeWidth 1.2,
                             SvgBuild.dash [3.0, 2.0]]
                {x1 = cx, y1 = cy, x2 = #x pt, y2 = #y pt}) fanPts
        in
          SvgBuild.g [] (
            latticeDots
            @ [SvgBuild.polygon [SvgBuild.fillColor col, SvgBuild.fillOpacity 0.14,
                                 SvgBuild.strokeColor col, SvgBuild.strokeWidth 1.4,
                                 SvgBuild.dash [4.0, 2.5]] dualPts,
               SvgBuild.polygon [SvgBuild.fillColor col, SvgBuild.fillOpacity 0.34,
                                 SvgBuild.strokeColor col, SvgBuild.strokeWidth 2.0] fanPts]
            @ fanRays
            @ [SvgBuild.circle [SvgBuild.fillColor colText] {cx = cx, cy = cy, r = 3.0},
               SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                              SvgBuild.fontSize 11.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
                 {x = cx, y = cy + 68.0} title,
               SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                              SvgBuild.fontSize 9.2, SvgBuild.anchorMiddle]
                 {x = cx, y = cy + 82.0} sub]
          )
        end

      (* Right panel: Symplectic weight enumerators A_w (stabilizer) vs B_w (normalizer) for Steane [[7,1,3]] *)
      val p2X = 486.0
      val p2Y = 82.0
      val p2W = 336.0
      val p2H = 196.0
      val maxLog = 2.5 (* Steane max B_w <= 126 -> log10(127) ~ 2.10 *)
      val log10 = fn x => Math.ln x / Math.ln 10.0
      val aSteane = Option.valOf (#aDistOpt qSteane)
      val bSteane = Option.valOf (#bDistOpt qSteane)
      fun countAt (wd : QC.weight_dist, w : int) : Z.int =
        case List.find (fn (wi, _) => wi = w) wd of SOME (_, c) => c | NONE => z 0
      val slotW = p2W / 8.0

      val gridR =
        List.map (fn lv =>
          let val py = p2Y + p2H - (Real.fromInt lv / maxLog) * p2H in
            SvgBuild.g [] [
              SvgBuild.line [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0,
                             SvgBuild.dash [3.0, 3.0]]
                {x1 = p2X, y1 = py, x2 = p2X + p2W, y2 = py},
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = p2X - 8.0, y = py} ("10^" ^ Int.toString lv)
            ]
          end) [0, 1, 2]

      val barsR =
        List.concat (List.tabulate (8, fn w =>
          let
            val ca = countAt (aSteane, w)
            val cb = countAt (bSteane, w)
            val ha = if ca = z 0 then 0.0 else (log10 (Real.fromLargeInt ca + 1.0) / maxLog) * p2H
            val hb = if cb = z 0 then 0.0 else (log10 (Real.fromLargeInt cb + 1.0) / maxLog) * p2H
            val bx = p2X + Real.fromInt w * slotW
            val bw = slotW * 0.36
            val tick =
              SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                             SvgBuild.fontSize 9.5, SvgBuild.anchorMiddle]
                {x = bx + slotW * 0.5, y = p2Y + p2H + 16.0} (Int.toString w)
          in
            [SvgBuild.rect [SvgBuild.fillColor colBlue]
               {x = bx + slotW * 0.12, y = p2Y + p2H - ha, width = bw, height = ha},
             SvgBuild.rect [SvgBuild.fillColor colOrange]
               {x = bx + slotW * 0.52, y = p2Y + p2H - hb, width = bw, height = hb},
             tick]
          end))

      val q5SummaryLine =
        "5-qubit [[5,1,3]]: A(z) = " ^ Option.valOf (#aPolyOpt q5)
        ^ " | B(z) = " ^ Option.valOf (#bPolyOpt q5)

      val body = [
        SvgBuild.title "Reflexive Toric Fano Polytopes and Quantum Stabilizer Weight Enumerators",
        SvgBuild.desc "2D reflexive lattice polygons with polar duals and Steane [[7,1,3]] symplectic weight spectra.",
        SvgBuild.rect [SvgBuild.fillColor colBg] {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 26.0}
          "Reflexive Polytopes, Toric Fano Varieties & Quantum Stabilizer Codes",
        (* Left card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 18.0, y = 44.0, width = 406.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 221.0, y = 64.0}
          "Reflexive Lattice Polygons (Solid: Fan P, Dashed: Polar P^o)",
        polyTile (115.0, 145.0, 22.0, "P^2 (rho=1)", "(-K)^2=9, bdy 3+9=12", colBlue, pP2),
        polyTile (315.0, 145.0, 22.0, "P^1 x P^1 (rho=2)", "(-K)^2=8, bdy 4+8=12", colGreen, pP1P1),
        polyTile (215.0, 286.0, 24.0, "del Pezzo dP_6 (rho=4, self-dual)", "(-K)^2=6, bdy 6+6=12", colPurple, pDP6),
        (* Right card *)
        SvgBuild.roundedRect [SvgBuild.fillColor colCard, SvgBuild.strokeColor colBorder,
                              SvgBuild.strokeWidth 1.0]
          {x = 438.0, y = 44.0, width = 404.0, height = 336.0, rx = 8.0, ry = 8.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 12.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = 640.0, y = 64.0}
          "Steane [[7, 1, 3]] Symplectic Weights: A_w (Stab) vs B_w (Norm)",
        SvgBuild.g [SvgBuild.id "q-grid"] gridR,
        SvgBuild.g [SvgBuild.id "q-bars"] barsR,
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p2X, y1 = p2Y + p2H, x2 = p2X + p2W, y2 = p2Y + p2H},
        SvgBuild.line [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.4]
          {x1 = p2X, y1 = p2Y + p2H, x2 = p2X, y2 = p2Y},
        SvgBuild.rect [SvgBuild.fillColor colBlue] {x = 500.0, y = 84.0, width = 10.0, height = 10.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.baselineMiddle]
          {x = 515.0, y = 89.0} "Stabilizer A_w (|C|=64)",
        SvgBuild.rect [SvgBuild.fillColor colOrange] {x = 656.0, y = 84.0, width = 10.0, height = 10.0},
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.5, SvgBuild.baselineMiddle]
          {x = 671.0, y = 89.0} "Normalizer B_w (|C^perp|=256)",
        SvgBuild.text [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 10.5, SvgBuild.anchorMiddle]
          {x = p2X + p2W * 0.5, y = 312.0}
          "Symplectic Weight w (first logical weight d = 3)",
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
          {x = 640.0, y = 342.0} q5SummaryLine,
        SvgBuild.text [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                       SvgBuild.fontSize 9.0, SvgBuild.anchorMiddle]
          {x = 640.0, y = 358.0}
          "Verified: Shor [[9,1,3]] (degenerate), Golay [[23,1,7]] CSS, Toric [[8,2,2]] & [[18,2,3]]"
      ]
    in
      SvgBuild.doc {width = canvasW, height = canvasH} body
    end

  fun runExample (outOpt : string option) : unit =
    let
      val sBdg = SB.strict16MiB
      val cBdg = CB.strict16MiB

      (* ================================================================== *)
      (* 1. Reflexive 2D & 3D Lattice Polytopes -> Toric Fano Varieties     *)
      (* ================================================================== *)
      val pP2   = Poly.reflexivePolygon 1   (* P^2 fan simplex *)
      val pP1P1 = Poly.reflexivePolygon 3   (* cross-polytope -> P^1 x P^1 *)
      val pDP6  = Poly.reflexivePolygon 10  (* self-dual smooth hexagon -> dP_6 *)
      val pP112 = Poly.reflexivePolygon 2   (* singular P(1, 1, 2) *)
      val pP3   = Poly.reflexivePolytope3D 1 (* 3D P^3 Fano simplex *)
      val pOct3 = Poly.reflexivePolytope3D 3 (* 3D octahedron -> (P^1)^3 *)

      val () = need (Poly.polar pP1P1 = Poly.centeredCube 2, "polar(cross_2) <> centeredCube 2")
      val () = need (Poly.polar pOct3 = Poly.centeredCube 3, "polar(oct_3) <> centeredCube 3")
      val () = need (Poly.isSmooth (Poly.polar pP2)
                     andalso Poly.isSmooth (Poly.polar pP1P1)
                     andalso Poly.isSmooth pDP6,
                     "expected Delzant-smooth dual polygons for P^2, P^1xP^1, dP_6")

      (* Certify Noether's 12-theorem across all 16 reflexive 2D polygons:
         |boundary(P) cap Z^2| + |boundary(P^o) cap Z^2| = 12 *)
      val () =
        let
          fun checkAll16 k =
            if k > 16 then ()
            else
              let
                val pk = Poly.reflexivePolygon k
                val dk = Poly.polar pk
                val b1 = List.length (Poly.boundaryPoints pk)
                val b2 = List.length (Poly.boundaryPoints dk)
              in
                need (Poly.isReflexive pk andalso b1 + b2 = 12,
                      "Noether 12-theorem failed for reflexive polygon #" ^ Int.toString k);
                checkAll16 (k + 1)
              end
        in
          checkAll16 1
        end

      val tP2   = analyzeReflexiveFano (sBdg, "P^2", pP2, true, 1, qi 9, 10, 3, [1, 1, 1])
      val tP1P1 = analyzeReflexiveFano (sBdg, "P^1 x P^1", pP1P1, true, 2, qi 8, 9, 4, [1, 2, 1])
      val tDP6  = analyzeReflexiveFano (sBdg, "del Pezzo dP_6", pDP6, true, 4, qi 6, 7, 6, [1, 4, 1])
      val tP112 = analyzeReflexiveFano (sBdg, "P(1,1,2)", pP112, false, 1, qi 8, 9, 3, [1, 1, 1])
      val tP3   = analyzeReflexiveFano (sBdg, "P^3", pP3, true, 1, qi 64, 35, 4, [1, 1, 1, 1])
      val tCub3 = analyzeReflexiveFano (sBdg, "(P^1)^3", pOct3, true, 3, qi 48, 27, 8, [1, 3, 3, 1])

      (* Crepant toric resolution of singular P(1,1,2) -> smooth weak-Fano Hirzebruch F_2 *)
      val xP112 = TV.fromFanoPolytope (pP112, Vector.fromList ["x0", "x1", "x2"])
      val (resF2, piCrep) = TV.resolution sBdg xP112
      val pulledAntiK = TV.pullbackDivisor (piCrep, TV.anticanonicalDivisor xP112)
      val () = need (TV.isSmooth resF2
                     andalso TV.isWeakFano sBdg resF2
                     andalso not (TV.isFano sBdg resF2)
                     andalso TV.isBirationalMap piCrep
                     andalso TV.isProperMap piCrep
                     andalso TV.divisorCoeffs pulledAntiK = TV.divisorCoeffs (TV.anticanonicalDivisor resF2),
                     "crepant resolution P(1,1,2) -> F_2 failed")

      val toricList = [tP2, tP1P1, tDP6, tP112, tP3, tCub3]

      (* ================================================================== *)
      (* 2. Quantum Stabilizer & CSS Codes (QuantumCode + LinCode)          *)
      (* ================================================================== *)
      val f2 = FF.init (z 2, 1)
      val q5Code = QC.fiveQubitCode ()
      val steaneCode = QC.steaneCode ()
      val steaneFromCss = QC.cssCodeFromDualOrthogonal (LC.hammingCode (f2, 3))
      val () = need (QC.length steaneFromCss = 7 andalso QC.dimension steaneFromCss = 1
                     andalso QC.weightDistributions cBdg steaneFromCss = QC.weightDistributions cBdg steaneCode,
                     "Steane CSS construction from Hamming(3) mismatch")
      val shorCode = QC.shorCode ()
      val golayCode = QC.golayQuantumCode ()
      val golayFromCss = QC.cssCodeFromDualOrthogonal (LC.binaryGolay23 ())
      val () = need (QC.length golayFromCss = 23 andalso QC.dimension golayFromCss = 1
                     andalso QC.isCss golayFromCss,
                     "Golay CSS construction from G_23 mismatch")
      val toric2 = QC.toricCode 2
      val toric3 = QC.toricCode 3

      val q5     = analyzeQuantumCode (cBdg, "5-qubit [[5,1,3]]", q5Code, 5, 1, 3, false, true, true)
      val qSt    = analyzeQuantumCode (cBdg, "Steane CSS [[7,1,3]]", steaneCode, 7, 1, 3, true, true, true)
      val qSh    = analyzeQuantumCode (cBdg, "Shor CSS [[9,1,3]]", shorCode, 9, 1, 3, true, false, true)
      val qGol   = analyzeQuantumCode (cBdg, "Golay CSS [[23,1,7]]", golayCode, 23, 1, 7, true, true, false)
      val qTor2  = analyzeQuantumCode (cBdg, "Kitaev Toric [[8,2,2]]", toric2, 8, 2, 2, true, true, true)
      val qTor3  = analyzeQuantumCode (cBdg, "Kitaev Toric [[18,2,3]]", toric3, 18, 2, 3, true, true, false)

      val quantumList = [q5, qSt, qSh, qGol, qTor2, qTor3]

      (* ================================================================== *)
      (* 3. Validated SVG 2 Figure, JSON Report, and Markdown Summary       *)
      (* ================================================================== *)
      val svgDoc = buildSvgFigure (pP2, pP1P1, pDP6, q5, qSt)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      fun toricToJson (t : toric_summary) : Json.value =
        Json.Object [
          ("name", Json.String (#name t)),
          ("dim", Json.int (#dim t)),
          ("fanVertices", Json.int (#verts t)),
          ("dualVertices", Json.int (#dualVerts t)),
          ("dualLatticePoints", Json.int (#dualPts t)),
          ("ehrhartPolynomial", Json.String (#ehrhart t)),
          ("hStarVector", zVecJson (#hStar t)),
          ("picardRank", Json.int (#picardRank t)),
          ("eulerCharacteristic", Json.int (#euler t)),
          ("bettiNumbers", intListJson (#betti t)),
          ("anticanonicalDegree", Json.String (R.toString (#antiKDeg t))),
          ("h0AntiCanonical", Json.int (#h0AntiK t)),
          ("smooth", Json.Bool (#smooth t)),
          ("fano", Json.Bool (#fano t))
        ]

      fun quantumToJson (q : quantum_summary) : Json.value =
        let
          val baseFields = [
            ("name", Json.String (#name q)),
            ("n", Json.int (#n q)),
            ("k", Json.int (#k q)),
            ("d", Json.int (#d q)),
            ("isCss", Json.Bool (#isCss q)),
            ("isPure", Json.Bool (#isPure q)),
            ("quantumSingletonBound", Json.int (#qSingleton q))
          ]
          val wFields =
            case (#aDistOpt q, #bDistOpt q) of
              (SOME ad, SOME bd) =>
                [("stabilizerWeights", weightDistJson ad),
                 ("normalizerWeights", weightDistJson bd)]
            | _ => []
        in
          Json.Object (baseFields @ wFields)
        end

      val reportJson = Json.Object [
        ("example", Json.String "toric_quantum"),
        ("noether12All16Reflexive2D", Json.Bool true),
        ("crepantResolutionP112ToF2", Json.Bool true),
        ("toricVarieties", Json.Array (List.map toricToJson toricList)),
        ("quantumCodes", Json.Array (List.map quantumToJson quantumList))
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      fun toricMdLine (t : toric_summary) : string =
        "- `" ^ #name t ^ "` (dim " ^ Int.toString (#dim t) ^ "): "
        ^ "smooth=" ^ Bool.toString (#smooth t)
        ^ ", Fano=" ^ Bool.toString (#fano t)
        ^ ", rho=" ^ Int.toString (#picardRank t)
        ^ ", (-K)^d=" ^ R.toString (#antiKDeg t)
        ^ ", h^0(-K)=" ^ Int.toString (#h0AntiK t)
        ^ ", Ehrhart=`" ^ #ehrhart t ^ "`"
        ^ ", h*=" ^ fmtZVec (#hStar t) ^ "\n"

      fun quantumMdLine (q : quantum_summary) : string =
        "- `" ^ #name q ^ "`: CSS=" ^ Bool.toString (#isCss q)
        ^ ", pure=" ^ Bool.toString (#isPure q)
        ^ ", d=" ^ Int.toString (#d q)
        ^ " (Q-Singleton<=" ^ Int.toString (#qSingleton q) ^ ")"
        ^ (case (#aPolyOpt q, #bPolyOpt q) of
             (SOME ap, SOME bp) => ", A(z)=`" ^ ap ^ "`, B(z)=`" ^ bp ^ "`"
           | _ => "")
        ^ "\n"

      val mdText = String.concat (
        ["# Reflexive Polytopes, Toric Fano Varieties & Quantum Stabilizer Codes\n\n",
         "## 1. Reflexive Polytopes & Toric Fano Varieties (`Polytope`, `Cone`, `ToricVar`)\n",
         "- Noether's 12-theorem certified across all 16 reflexive 2D lattice polygons.\n",
         "- Crepant toric resolution `P(1,1,2) -> F_2` certified (`pi^*(-K) = -K_{F_2}`).\n"]
        @ List.map toricMdLine toricList
        @ ["\n## 2. Quantum Stabilizer & CSS Codes (`QuantumCode`, `LinCode`)\n"]
        @ List.map quantumMdLine quantumList
      )

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "toric_quantum.svg")
            val pJson = OS.Path.concat (dir, "toric_quantum.json")
            val pMd = OS.Path.concat (dir, "toric_quantum.md")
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
      print "=== Reflexive Polytopes, Toric Fano Varieties & Quantum Stabilizer Codes ===\n";
      print "  Noether 12-theorem verified on all 16 reflexive 2D polygons; crepant P(1,1,2)->F_2 verified\n";
      List.app (fn t =>
        print ("  Toric " ^ #name t ^ " (dim=" ^ Int.toString (#dim t)
               ^ "): smooth=" ^ Bool.toString (#smooth t)
               ^ " fano=" ^ Bool.toString (#fano t)
               ^ " rho=" ^ Int.toString (#picardRank t)
               ^ " (-K)^d=" ^ R.toString (#antiKDeg t)
               ^ " h0=" ^ Int.toString (#h0AntiK t)
               ^ " h*=" ^ fmtZVec (#hStar t) ^ "\n")) toricList;
      List.app (fn q =>
        print ("  Quantum " ^ #name q
               ^ ": css=" ^ Bool.toString (#isCss q)
               ^ " pure=" ^ Bool.toString (#isPure q)
               ^ " d=" ^ Int.toString (#d q)
               ^ " (QSing<=" ^ Int.toString (#qSingleton q) ^ ")"
               ^ (case #aPolyOpt q of
                    SOME ap => " A(z)=" ^ ap
                  | NONE => "") ^ "\n")) quantumList;
      print ("  artifacts: svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " json=" ^ Int.toString jsonSz ^ "B"
             ^ " md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (toric_quantum.{svg,json,md})\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: toric_quantum [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ToricQuantumExample.main ()
