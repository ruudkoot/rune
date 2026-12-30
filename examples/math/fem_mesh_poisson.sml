(* Standalone Rune-only example: Multi-Hole 2D CDT Mesh Generation, P1/P2
   Lagrange FEM Poisson Solve & FEAST Interior Eigenmodes (NAG D06 / D03 / F12):
     - Planar multi-hole domain: outer square [0, 2] x [0, 2] with two interior
       circular holes discretized via Geom2dFemMesh.discretizeBoundary
     - Unrefined CDT vs Ruppert quality refinement (Geom2dFemMesh.refineRuppert)
       plus inversion-free SmartLaplacian smoothing (Geom2dFemMesh.smoothMesh)
     - P1 and P2 Lagrange triangular FEM Poisson solves (PdeFem2d.solveElliptic)
       against a smooth manufactured solution with exact L2 and H1 error norms
     - Generalized symmetric Dirichlet Laplacian interior eigenmodes via FEAST
       contour integration (SparseEigen.feastGenHermitian) with independent
       residual checks ||K_II v - lambda M_II v||
     - Validated SVG 2 mesh + Poisson/eigenmode visualization (mesh.svg), plus
       report.md and results.json via --out DIR (or --out=DIR). *)
structure FemMeshPoissonExample =
struct
  structure G = Geom2d
  structure FM = Geom2dFemMesh
  structure FE = PdeFem2d
  structure SM = SparseMat
  structure SE = SparseEigen
  structure SB = SvgBuild

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("fem_mesh_poisson failed: " ^ msg)

  fun fmtInt (n : int) : string =
    String.translate (fn #"~" => "-" | c => str c) (Int.toString n)

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun fmtSci (prec : int) (x : real) : string =
    let
      val s = Real.fmt (StringCvt.SCI (SOME prec)) x
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  (* ---- Manufactured smooth Poisson solution on [0, 2] x [0, 2] ---- *)

  val halfPi = 0.5 * Math.pi

  fun uExact ({x, y} : G.point) : real =
    Math.sin (halfPi * x) * Math.sin (halfPi * y)
    + 0.25 * (x - 1.0) * (x - 1.0)
    - 0.15 * (y - 1.0) * (y - 1.0)

  fun gradExact ({x, y} : G.point) : G.vec =
    {
      dx = halfPi * Math.cos (halfPi * x) * Math.sin (halfPi * y) + 0.5 * (x - 1.0),
      dy = halfPi * Math.sin (halfPi * x) * Math.cos (halfPi * y) - 0.3 * (y - 1.0)
    }

  (* -Delta uExact = (pi^2 / 2) * sin(pi*x/2) * sin(pi*y/2) - 0.2 *)
  fun rhsSource ({x, y} : G.point) : real =
    0.5 * Math.pi * Math.pi * Math.sin (halfPi * x) * Math.sin (halfPi * y) - 0.2

  (* ---- Color ramp helpers for validated SVG 2 mesh visualization ---- *)

  fun hexByte (n : int) : string =
    let
      val clamped = Int.max (0, Int.min (255, n))
      val digits = "0123456789abcdef"
      val hi = String.sub (digits, clamped div 16)
      val lo = String.sub (digits, clamped mod 16)
    in
      String.implode [hi, lo]
    end

  fun rgbHex (r : int, g : int, b : int) : string =
    "#" ^ hexByte r ^ hexByte g ^ hexByte b

  fun lerpInt (a : int, b : int, t : real) : int =
    Real.round (Real.fromInt a + t * Real.fromInt (b - a))

  (* Sequential blue -> cyan -> gold heatmap for Poisson solution *)
  fun seqPalette (tRaw : real) : string =
    let
      val t = Real.max (0.0, Real.min (1.0, tRaw))
    in
      if t < 0.5 then
        let val s = 2.0 * t
        in rgbHex (lerpInt (28, 56, s), lerpInt (58, 163, s), lerpInt (128, 185, s)) end
      else
        let val s = 2.0 * (t - 0.5)
        in rgbHex (lerpInt (56, 244, s), lerpInt (163, 211, s), lerpInt (185, 94, s)) end
    end

  (* Diverging navy -> light gray -> crimson heatmap for Dirichlet eigenmode *)
  fun divPalette (tRaw : real) : string =
    let
      val t = Real.max (~1.0, Real.min (1.0, tRaw))
    in
      if t < 0.0 then
        let val s = 1.0 + t
        in rgbHex (lerpInt (33, 242, s), lerpInt (102, 242, s), lerpInt (172, 242, s)) end
      else
        let val s = t
        in rgbHex (lerpInt (242, 178, s), lerpInt (242, 24, s), lerpInt (242, 43, s)) end
    end

  fun buildMeshSvg (mesh : FM.fem_mesh,
                    p2Sol : FE.solution,
                    modeFull : RealVector.vector,
                    eigVals : real list,
                    l2P1 : real,
                    l2P2 : real) : Svg.document =
    let
      val pts = #points mesh
      val tris = #triangles mesh
      val bEdges = #boundaryEdges mesh
      val nTris = Vector.length tris

      (* Centroid values of P2 solution and fundamental eigenmode *)
      val p2Cent = Vector.tabulate (nTris, fn e =>
        let
          val (a, b, c) = Vector.sub (tris, e)
          val pa = Vector.sub (pts, a)
          val pb = Vector.sub (pts, b)
          val pc = Vector.sub (pts, c)
          val mid = G.pt ((#x pa + #x pb + #x pc) / 3.0, (#y pa + #y pb + #y pc) / 3.0)
        in
          case #evalAt p2Sol mid of
            SOME v => v
          | NONE =>
              (RealVector.sub (#values p2Sol, a)
               + RealVector.sub (#values p2Sol, b)
               + RealVector.sub (#values p2Sol, c)) / 3.0
        end)

      val modeCent = Vector.tabulate (nTris, fn e =>
        let
          val (a, b, c) = Vector.sub (tris, e)
        in
          (RealVector.sub (modeFull, a)
           + RealVector.sub (modeFull, b)
           + RealVector.sub (modeFull, c)) / 3.0
        end)

      val (uMin, uMax) =
        Vector.foldl (fn (v, (lo, hi)) => (Real.min (lo, v), Real.max (hi, v)))
          (1.0e30, ~1.0e30) p2Cent
      val uSpan = Real.max (1.0e~12, uMax - uMin)

      val mMax =
        Vector.foldl (fn (v, acc) => Real.max (acc, Real.abs v)) 1.0e~12 modeCent

      fun mapPt (ox : real, oy : real, sz : real) ({x, y} : G.point) : G.point =
        G.pt (ox + (x / 2.0) * sz, oy + (1.0 - y / 2.0) * sz)

      fun renderPanel (ox : real, oy : real, sz : real,
                       colorOf : int -> string) : Svg.node list =
        let
          val triNodes = List.tabulate (nTris, fn e =>
            let
              val (a, b, c) = Vector.sub (tris, e)
              val p1 = mapPt (ox, oy, sz) (Vector.sub (pts, a))
              val p2 = mapPt (ox, oy, sz) (Vector.sub (pts, b))
              val p3 = mapPt (ox, oy, sz) (Vector.sub (pts, c))
            in
              SB.polygon [SB.fillHex (colorOf e), SB.strokeHex "#334155", SB.strokeWidth 0.45]
                [p1, p2, p3]
            end)
          val bEdgeNodes = List.tabulate (Vector.length bEdges, fn i =>
            let
              val (u, v, _) = Vector.sub (bEdges, i)
              val p1 = mapPt (ox, oy, sz) (Vector.sub (pts, u))
              val p2 = mapPt (ox, oy, sz) (Vector.sub (pts, v))
            in
              SB.line [SB.strokeHex "#0f172a", SB.strokeWidth 1.6]
                {x1 = #x p1, y1 = #y p1, x2 = #x p2, y2 = #y p2}
            end)
        in
          triNodes @ bEdgeNodes
        end

      val panelSize = 310.0
      val leftNodes = renderPanel (45.0, 58.0, panelSize, fn e =>
        seqPalette ((Vector.sub (p2Cent, e) - uMin) / uSpan))
      val rightNodes = renderPanel (435.0, 58.0, panelSize, fn e =>
        divPalette (Vector.sub (modeCent, e) / mMax))

      val lamSummary =
        "FEAST eigenvalues: "
        ^ String.concatWith ", " (List.map (fmtReal 3) eigVals)

      val allNodes =
        [SB.title "Multi-Hole 2D FEM Poisson Solution and FEAST Eigenmode",
         SB.rect [SB.fillHex "#f8fafc"] {x = 0.0, y = 0.0, width = 790.0, height = 430.0},
         SB.text [SB.fillHex "#0f172a", SB.fontFamily "sans-serif",
                  SB.fontSize 15.0, SB.fontWeight "bold", SB.anchorMiddle]
           {x = 395.0, y = 26.0}
           "Multi-Hole 2D Ruppert CDT Mesh: P2 FEM Poisson & FEAST Fundamental Mode",
         SB.text [SB.fillHex "#1e293b", SB.fontFamily "sans-serif",
                  SB.fontSize 12.0, SB.anchorMiddle]
           {x = 200.0, y = 48.0}
           ("P2 Poisson Solution (L2: P1=" ^ fmtSci 2 l2P1 ^ ", P2=" ^ fmtSci 2 l2P2 ^ ")"),
         SB.text [SB.fillHex "#1e293b", SB.fontFamily "sans-serif",
                  SB.fontSize 12.0, SB.anchorMiddle]
           {x = 590.0, y = 48.0}
           "FEAST Dirichlet Laplacian Fundamental Mode (v0)",
         SB.g [SB.id "poisson-panel"] leftNodes,
         SB.g [SB.id "eigenmode-panel"] rightNodes,
         SB.text [SB.fillHex "#334155", SB.fontFamily "monospace",
                  SB.fontSize 11.0, SB.anchorMiddle]
           {x = 395.0, y = 395.0}
           ("V=" ^ Int.toString (Vector.length pts)
            ^ "  T=" ^ Int.toString nTris
            ^ "  |  " ^ lamSummary)]
    in
      SB.doc {width = 790.0, height = 430.0} allNodes
    end

  (* ---- I/O & CLI helpers ---- *)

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

  fun l2Norm (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun go (i, acc) =
        if i >= n then Math.sqrt acc
        else
          let val x = RealVector.sub (v, i)
          in go (i + 1, acc + x * x) end
    in
      go (0, 0.0)
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Multi-Hole Planar Domain & Ruppert CDT Quality Refinement       *)
      (* ================================================================== *)
      val rHole1 = 0.25
      val rHole2 = 0.22
      val outerLoop = FM.PolyLoop (Vector.fromList [
        G.pt (0.0, 0.0), G.pt (2.0, 0.0), G.pt (2.0, 2.0), G.pt (0.0, 2.0)
      ])
      val hole1Loop = FM.ParametricLoop {
        eval = fn t => G.pt (0.65 + rHole1 * Math.cos t, 1.0 + rHole1 * Math.sin t),
        t0 = 0.0,
        t1 = 2.0 * Math.pi
      }
      val hole2Loop = FM.ParametricLoop {
        eval = fn t => G.pt (1.40 + rHole2 * Math.cos t, 1.0 + rHole2 * Math.sin t),
        t0 = 0.0,
        t1 = 2.0 * Math.pi
      }
      fun holeSizing ({x, y} : G.point) : real =
        let
          val d1 = Math.sqrt ((x - 0.65) * (x - 0.65) + (y - 1.0) * (y - 1.0))
          val d2 = Math.sqrt ((x - 1.40) * (x - 1.40) + (y - 1.0) * (y - 1.0))
          val dMin = Real.min (Real.abs (d1 - rHole1), Real.abs (d2 - rHole2))
        in
          if dMin < 0.08 then 0.11 else 0.28
        end
      val pslg = FM.discretizeBoundary {
        exterior = outerLoop,
        holes = [hole1Loop, hole2Loop],
        sizing = holeSizing,
        minEdgeLength = SOME 0.06,
        maxEdgeLength = SOME 0.32,
        exteriorMarker = 1,
        holeMarkers = [2, 3],
        maxVertices = 250
      }

      val rawMesh = FM.constrainedDelaunay pslg
      val qRaw = FM.meshQuality rawMesh

      val refinedRaw = FM.refineRuppert {
        minAngleDeg = 28.0,
        maxArea = SOME 0.045,
        sizing = NONE,
        maxVertices = 450,
        maxTriangles = 900,
        allowBoundarySplit = true
      } pslg
      val mesh = FM.smoothMesh {
        method = FM.SmartLaplacian,
        iterations = 4,
        relaxation = 0.5,
        freezeBoundary = true
      } refinedRaw
      val qRef = FM.meshQuality mesh

      val analyticArea = 4.0 - Math.pi * (rHole1 * rHole1 + rHole2 * rHole2)
      val areaErr = Real.abs (#totalArea qRef - analyticArea)

      val () = need (#allPositiveOrientation qRaw andalso #invertedTriangles qRaw = 0,
                     "initial CDT has inverted triangles")
      val () = need (#allPositiveOrientation qRef andalso #invertedTriangles qRef = 0
                     andalso #minArea qRef > 0.0,
                     "refined mesh has non-positive triangle area")
      val () = need (#eulerCharacteristic qRef = ~1,
                     "two-hole planar domain must have Euler characteristic -1, got "
                     ^ Int.toString (#eulerCharacteristic qRef))
      val () = need (areaErr < 0.04,
                     "mesh area deviates from analytic area: " ^ fmtReal 4 areaErr)
      val () = need (#minAngleDeg qRef >= 25.0
                     andalso #minAngleDeg qRef > #minAngleDeg qRaw
                     andalso #numTriangles qRef > #numTriangles qRaw,
                     "Ruppert refinement did not improve mesh quality")

      (* ================================================================== *)
      (* 2. P1 & P2 Lagrange Triangular FEM Poisson Solves                  *)
      (* ================================================================== *)
      val poissonProb : FE.elliptic_problem = {
        diffusion = fn _ => FE.isotropic 1.0,
        convection = NONE,
        reaction = NONE,
        source = rhsSource,
        bcForMarker = fn mk =>
          if mk = 1 orelse mk = 2 orelse mk = 3 then SOME (FE.FemDirichlet uExact)
          else NONE
      }
      val optsP1 : FE.elliptic_options = {
        order = FM.P1,
        quadDegree = 6,
        solver = FE.FemDirect,
        tol = 1.0e~11,
        maxIter = 500,
        limits = NONE
      }
      val optsP2 : FE.elliptic_options = {
        order = FM.P2,
        quadDegree = 6,
        solver = FE.FemDirect,
        tol = 1.0e~11,
        maxIter = 500,
        limits = NONE
      }
      val solP1 = FE.solveElliptic optsP1 mesh poissonProb
      val solP2 = FE.solveElliptic optsP2 mesh poissonProb
      val errP1 = FE.h1Error solP1 uExact gradExact
      val errP2 = FE.h1Error solP2 uExact gradExact

      fun maxBoundaryErr (sol : FE.solution) : real =
        let
          val dmap = #dofMap sol
          val coords = #dofCoords dmap
          val marks = #dofMarkers dmap
          val vals = #values sol
          val n = #numDofs dmap
          fun go (i, acc) =
            if i >= n then acc
            else
              let val m = Vector.sub (marks, i) in
                if m = 1 orelse m = 2 orelse m = 3 then
                  let val d = Real.abs (RealVector.sub (vals, i) - uExact (Vector.sub (coords, i)))
                  in go (i + 1, Real.max (acc, d)) end
                else go (i + 1, acc)
              end
        in
          go (0, 0.0)
        end

      val bcErrP1 = maxBoundaryErr solP1
      val bcErrP2 = maxBoundaryErr solP2
      val () = need (#converged solP1 andalso #converged solP2, "FEM elliptic solve did not converge")
      val () = need (#residualNorm solP1 < 1.0e~10 andalso #residualNorm solP2 < 1.0e~10,
                     "FEM linear residual too large")
      val () = need (bcErrP1 < 1.0e~11 andalso bcErrP2 < 1.0e~11,
                     "FEM Dirichlet boundary condition violated")
      val () = need (#l2 errP2 < 0.10 * #l2 errP1
                     andalso #h1 errP2 < 0.15 * #h1 errP1
                     andalso #l2 errP2 < 2.0e~3,
                     "P2 FEM did not achieve superior accuracy over P1: P1=(L2="
                     ^ fmtSci 3 (#l2 errP1) ^ ", H1=" ^ fmtSci 3 (#h1 errP1)
                     ^ ") P2=(L2=" ^ fmtSci 3 (#l2 errP2) ^ ", H1=" ^ fmtSci 3 (#h1 errP2) ^ ")")

      (* ================================================================== *)
      (* 3. FEAST Generalized Interior Eigenmodes of Dirichlet Laplacian    *)
      (* ================================================================== *)
      val eigProb : FE.elliptic_problem = {
        diffusion = fn _ => FE.isotropic 1.0,
        convection = NONE,
        reaction = NONE,
        source = fn _ => 0.0,
        bcForMarker = fn mk =>
          if mk = 1 orelse mk = 2 orelse mk = 3 then SOME (FE.FemDirichlet (fn _ => 0.0))
          else NONE
      }
      val asm = FE.assembleElliptic optsP1 mesh eigProb
      val nFull = #numDofs (#dofMap asm)
      val isDir = Array.array (nFull, false)
      val () = Vector.app (fn (d, _) => Array.update (isDir, d, true)) (#dirichletDofs asm)
      val freeList =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else if Array.sub (isDir, i) then go (i - 1, acc)
            else go (i - 1, i :: acc)
        in
          go (nFull - 1, [])
        end
      val freeVec = Vector.fromList freeList
      val nFree = Vector.length freeVec
      val () = need (nFree >= 20, "too few interior DOFs for FEAST eigensolve")

      val kInt = SM.sliceCols (SM.sliceRows (#stiffness asm, freeVec), freeVec)
      val mInt = SM.sliceCols (SM.sliceRows (#mass asm, freeVec), freeVec)

      val emin = 2.0
      val emax = 45.0
      val feastOpts : SE.feast_options = {
        m0 = 10,
        numNodes = 8,
        quadrature = SE.FeastGaussLegendre,
        linearSolver = SE.FeastDirectLu,
        tol = 1.0e~9,
        maxIter = 20,
        adaptive = true,
        seed = 0w20261230,
        limits = SparseLimits.default
      }
      val feastRes = SE.feastGenHermitian feastOpts {
        a = kInt, b = mInt, emin = emin, emax = emax
      }
      val nModes = #count feastRes
      val () = need (#converged feastRes andalso nModes >= 3,
                     "FEAST did not converge with >= 3 modes in [2, 45]")

      val eigVals = List.tabulate (nModes, fn j => Tensor.get (#values feastRes, [j]))
      val eigFeastResids = List.tabulate (nModes, fn j => Tensor.get (#residuals feastRes, [j]))

      (* Independent residual check ||K_II v_j - lambda_j M_II v_j||_2 *)
      val eigDirectRelResids = List.tabulate (nModes, fn j =>
        let
          val lam = Tensor.get (#values feastRes, [j])
          val v = RealVector.tabulate (nFree, fn i => Tensor.get (#vectors feastRes, [i, j]))
          val kv = SM.matVecReal (kInt, v)
          val mv = SM.matVecReal (mInt, v)
          val diff = RealVector.tabulate (nFree, fn i =>
            RealVector.sub (kv, i) - lam * RealVector.sub (mv, i))
          val denom = Real.max (1.0, l2Norm kv + Real.abs lam * l2Norm mv)
        in
          l2Norm diff / denom
        end)

      val maxRelResid = List.foldl Real.max 0.0 eigDirectRelResids
      val maxFeastResid = List.foldl Real.max 0.0 eigFeastResids
      val () = need (maxRelResid < 1.0e~7,
                     "FEAST direct eigenpair residual too large: " ^ fmtSci 3 maxRelResid)

      fun isAscending [] = true
        | isAscending [_] = true
        | isAscending (a :: (rest as (b :: _))) = a <= b + 1.0e~9 andalso isAscending rest

      val () = need (isAscending eigVals
                     andalso List.all (fn l => l >= emin andalso l <= emax) eigVals,
                     "FEAST eigenvalues out of interval or unsorted")

      (* Lift fundamental mode v0 back to full P1 vertex DOF vector (0 on Dirichlet boundary) *)
      val mode0Arr = RealArray.array (nFull, 0.0)
      val () =
        let
          fun fill i =
            if i >= nFree then ()
            else (
              RealArray.update (mode0Arr, Vector.sub (freeVec, i),
                Tensor.get (#vectors feastRes, [i, 0]));
              fill (i + 1)
            )
        in fill 0 end
      val mode0Full = RealArray.vector mode0Arr

      (* ================================================================== *)
      (* 4. Validated SVG 2 Visualization, JSON & Markdown Report           *)
      (* ================================================================== *)
      val svgDoc = buildMeshSvg (mesh, solP2, mode0Full, eigVals, #l2 errP1, #l2 errP2)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc
      val reparsedSvg = Svg.parse svgText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg, "reparsed SVG 2 invalid")

      val reportJson = Json.Object [
        ("example", Json.String "fem_mesh_poisson"),
        ("mesh", Json.Object [
          ("rawVertices", Json.int (#numVertices qRaw)),
          ("rawTriangles", Json.int (#numTriangles qRaw)),
          ("rawMinAngleDeg", jsonReal (#minAngleDeg qRaw)),
          ("refinedVertices", Json.int (#numVertices qRef)),
          ("refinedTriangles", Json.int (#numTriangles qRef)),
          ("refinedMinAngleDeg", jsonReal (#minAngleDeg qRef)),
          ("refinedMeanQuality", jsonReal (#meanQuality qRef)),
          ("eulerCharacteristic", Json.int (#eulerCharacteristic qRef)),
          ("totalArea", jsonReal (#totalArea qRef)),
          ("analyticArea", jsonReal analyticArea),
          ("minArea", jsonReal (#minArea qRef)),
          ("invertedTriangles", Json.int (#invertedTriangles qRef))
        ]),
        ("poissonFem", Json.Object [
          ("p1Dofs", Json.int (#numDofs (#dofMap solP1))),
          ("p1L2Error", jsonReal (#l2 errP1)),
          ("p1H1Error", jsonReal (#h1 errP1)),
          ("p1BoundaryError", jsonReal bcErrP1),
          ("p1ResidualNorm", jsonReal (#residualNorm solP1)),
          ("p2Dofs", Json.int (#numDofs (#dofMap solP2))),
          ("p2L2Error", jsonReal (#l2 errP2)),
          ("p2H1Error", jsonReal (#h1 errP2)),
          ("p2BoundaryError", jsonReal bcErrP2),
          ("p2ResidualNorm", jsonReal (#residualNorm solP2)),
          ("p1OverP2L2Ratio", jsonReal (#l2 errP1 / Real.max (1.0e~15, #l2 errP2)))
        ]),
        ("feastEigenmodes", Json.Object [
          ("interiorDofs", Json.int nFree),
          ("interval", Json.Array [jsonReal emin, jsonReal emax]),
          ("count", Json.int nModes),
          ("iterations", Json.int (#iterations feastRes)),
          ("converged", Json.Bool (#converged feastRes)),
          ("eigenvalues", Json.Array (List.map jsonReal eigVals)),
          ("directRelResiduals", Json.Array (List.map jsonReal eigDirectRelResids)),
          ("maxDirectRelResidual", jsonReal maxRelResid),
          ("maxFeastResidual", jsonReal maxFeastResid)
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Multi-Hole 2D CDT Mesh, P1/P2 FEM Poisson & FEAST Eigenmodes\n\n",
        "## 1. Domain & Ruppert Quality Refinement (`Geom2dFemMesh`)\n",
        "- Domain: `[0, 2] x [0, 2]` with two circular holes (r=0.25 at (0.65, 1.0), r=0.22 at (1.40, 1.0))\n",
        "- Initial CDT: V=", Int.toString (#numVertices qRaw), ", T=", Int.toString (#numTriangles qRaw),
        ", minAngle=", fmtReal 2 (#minAngleDeg qRaw), " deg\n",
        "- Refined + smoothed: V=", Int.toString (#numVertices qRef), ", T=", Int.toString (#numTriangles qRef),
        ", minAngle=", fmtReal 2 (#minAngleDeg qRef), " deg, meanQuality=", fmtReal 4 (#meanQuality qRef),
        ", chi=", fmtInt (#eulerCharacteristic qRef), ", inverted=0\n",
        "- Area: mesh=", fmtReal 5 (#totalArea qRef), " vs analytic=", fmtReal 5 analyticArea, "\n\n",
        "## 2. Manufactured Poisson FEM Accuracy (`PdeFem2d`)\n",
        "- P1 (", Int.toString (#numDofs (#dofMap solP1)), " DOFs): L2=", fmtSci 3 (#l2 errP1),
        ", H1=", fmtSci 3 (#h1 errP1), ", bcErr=", fmtSci 2 bcErrP1, "\n",
        "- P2 (", Int.toString (#numDofs (#dofMap solP2)), " DOFs): L2=", fmtSci 3 (#l2 errP2),
        ", H1=", fmtSci 3 (#h1 errP2), ", bcErr=", fmtSci 2 bcErrP2, "\n",
        "- L2 improvement factor (P1 / P2): ", fmtReal 1 (#l2 errP1 / Real.max (1.0e~15, #l2 errP2)), "x\n\n",
        "## 3. FEAST Dirichlet Laplacian Interior Eigenmodes (`SparseEigen.feastGenHermitian`)\n",
        "- Interior DOFs: ", Int.toString nFree, ", interval [", fmtReal 1 emin, ", ", fmtReal 1 emax, "]\n",
        "- Converged ", Int.toString nModes, " modes in ", Int.toString (#iterations feastRes), " iterations\n",
        "- Eigenvalues: [", String.concatWith ", " (List.map (fmtReal 5) eigVals), "]\n",
        "- Max relative residual ||K v - lam M v|| / (||K v|| + |lam| ||M v||) = ", fmtSci 3 maxRelResid, "\n"
      ]

      val (svgSz, jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "mesh.svg")
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")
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
      print "=== Multi-Hole 2D FEM Mesh, Poisson P1/P2 & FEAST Eigenmodes ===\n";
      print ("  CDT -> Ruppert: V=" ^ Int.toString (#numVertices qRaw) ^ "->" ^ Int.toString (#numVertices qRef)
             ^ " T=" ^ Int.toString (#numTriangles qRaw) ^ "->" ^ Int.toString (#numTriangles qRef)
             ^ " minAngle=" ^ fmtReal 1 (#minAngleDeg qRaw) ^ "->" ^ fmtReal 1 (#minAngleDeg qRef)
             ^ "deg chi=" ^ fmtInt (#eulerCharacteristic qRef) ^ "\n");
      print ("  Poisson P1:     DOFs=" ^ Int.toString (#numDofs (#dofMap solP1))
             ^ " L2=" ^ fmtSci 3 (#l2 errP1) ^ " H1=" ^ fmtSci 3 (#h1 errP1)
             ^ " bcErr=" ^ fmtSci 2 bcErrP1 ^ "\n");
      print ("  Poisson P2:     DOFs=" ^ Int.toString (#numDofs (#dofMap solP2))
             ^ " L2=" ^ fmtSci 3 (#l2 errP2) ^ " H1=" ^ fmtSci 3 (#h1 errP2)
             ^ " bcErr=" ^ fmtSci 2 bcErrP2 ^ "\n");
      print ("  FEAST modes:    count=" ^ Int.toString nModes
             ^ " iters=" ^ Int.toString (#iterations feastRes)
             ^ " lam0=" ^ fmtReal 4 (List.hd eigVals)
             ^ " maxRelResid=" ^ fmtSci 2 maxRelResid ^ "\n");
      print ("  Artifacts:      mesh.svg=" ^ Int.toString svgSz
             ^ "B(svg2-valid) results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  Saved:          " ^ dir ^ " (mesh.svg, results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: fem_mesh_poisson [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = FemMeshPoissonExample.main ()
