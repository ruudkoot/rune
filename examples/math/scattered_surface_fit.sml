(* Standalone Rune-only example: Noisy 2D Scattered Terrain Fitting & Sobol
   QMC Volume Integration (NAG E01 / E02 / D01 / G05):
     - Smooth Franke-like multi-modal 2D topography (two hills, one basin, and
       sloped base) over [0, 1]^2 whose exact analytic volume integral is
       computed to machine precision via Special.erf and cross-checked by
       Genz-Malik cubature (Integrate.cubature)
     - Sobol-distributed 2D scattered sites (Qmc.Sobol) with both noiseless
       and deterministic Gaussian-noisy observations (sigma = 0.04)
     - Renka modified quadratic Shepard scattered interpolation
       (InterpScattered.shepard) verifying exact nodal reproduction, interior
       RMS accuracy, and gradient consistency
     - FITPACK Dierckx automatic-knot smoothing B-spline surface
       (BSplineFit.fitSurfaceSmooth) demonstrating denoising strictly below
       the observation noise floor and exact surface integration
     - Randomized Sobol QMC double integration (Integrate.quadQmc) over the
       fitted surfaces compared against the exact analytic terrain volume
     - Optional --out DIR (or --out=DIR) writes report.md and results.json. *)
structure ScatteredSurfaceFitExample =
struct
  val nSobolSites = 156
  val noiseSigma = 0.04

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("scattered_surface_fit failed: " ^ msg)

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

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

  (* ---- Smooth Franke-like multi-modal 2D terrain & exact analytic integral ---- *)

  fun franke (x : real, y : real) : real =
    let
      val u1 = 3.2 * x - 0.9
      val v1 = 3.2 * y - 0.9
      val t1 = 0.80 * Math.exp (~(u1 * u1 + v1 * v1))
      val u2 = 3.0 * x - 2.2
      val v2 = 2.8 * y - 1.1
      val t2 = 0.55 * Math.exp (~(u2 * u2 + v2 * v2))
      val u3 = 3.2 * x - 1.5
      val v3 = 3.2 * y - 2.3
      val t3 = ~0.30 * Math.exp (~(u3 * u3 + v3 * v3))
      val base = 0.25 * (1.0 - 0.4 * x + 0.3 * y)
    in
      t1 + t2 + t3 + base
    end

  (* Exact integral of exp(-((a*t + b)/s)^2) for t in [0, 1]:
     substitute w = (a*t + b)/s, dt = (s/a) dw =>
     (s * sqrt(pi) / (2 * a)) * (erf((a + b)/s) - erf(b/s)). *)
  fun gaussInt01 (a : real, b : real, s : real) : real =
    (s * Math.sqrt Math.pi / (2.0 * a))
    * (Special.erf ((a + b) / s) - Special.erf (b / s))

  val exactFrankeVolume : real =
    let
      val i1 = 0.80 * gaussInt01 (3.2, ~0.9, 1.0) * gaussInt01 (3.2, ~0.9, 1.0)
      val i2 = 0.55 * gaussInt01 (3.0, ~2.2, 1.0) * gaussInt01 (2.8, ~1.1, 1.0)
      val i3 = ~0.30 * gaussInt01 (3.2, ~1.5, 1.0) * gaussInt01 (3.2, ~2.3, 1.0)
      val iBase = 0.25 * (1.0 - 0.2 + 0.15)
    in
      i1 + i2 + i3 + iBase
    end

  fun boxMuller (g : Random.gen) : real * Random.gen =
    let
      val (u1Raw, g1) = Random.real g
      val (u2, g2) = Random.real g1
      val u1 = Real.max (1.0e~12, u1Raw)
      val z = Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
    in
      (z, g2)
    end

  fun rmsOnGrid (gridN : int, evalFn : real * real -> real) : real =
    let
      fun lpI (i, acc) =
        if i >= gridN then Math.sqrt (acc / Real.fromInt (gridN * gridN))
        else
          let
            val x = Real.fromInt i / Real.fromInt (gridN - 1)
            fun lpJ (j, a2) =
              if j >= gridN then a2
              else
                let
                  val y = Real.fromInt j / Real.fromInt (gridN - 1)
                  val d = evalFn (x, y) - franke (x, y)
                in
                  lpJ (j + 1, a2 + d * d)
                end
          in
            lpI (i + 1, lpJ (0, acc))
          end
    in
      lpI (0, 0.0)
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

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Cross-Check Exact Analytic Terrain Volume via Genz-Malik        *)
      (* ================================================================== *)
      val cubRef = Integrate.cubature {
        absTol = 1.0e~6,
        relTol = 1.0e~6,
        maxEval = 15000
      } {
        f = fn p => franke (RealVector.sub (p, 0), RealVector.sub (p, 1)),
        lower = rv [0.0, 0.0],
        upper = rv [1.0, 1.0]
      }
      val analyticVsCubErr = Real.abs (#value cubRef - exactFrankeVolume)
      val () = need (#converged cubRef andalso analyticVsCubErr < 1.0e~6,
                     "analytic Franke volume disagrees with Genz-Malik cubature: conv="
                     ^ Bool.toString (#converged cubRef)
                     ^ " cub=" ^ fmtReal 10 (#value cubRef)
                     ^ " analytic=" ^ fmtReal 10 exactFrankeVolume
                     ^ " diff=" ^ fmtSci 3 analyticVsCubErr
                     ^ " evals=" ^ Int.toString (#evaluations cubRef))

      (* ================================================================== *)
      (* 2. Scattered 2D Terrain Samples (Sobol Sites + Boundary Corners)   *)
      (* ================================================================== *)
      val qmc0 = Qmc.init {
        sequence = Qmc.Sobol,
        dim = 2,
        scrambling = Qmc.Unscrambled,
        skip = 1
      }
      val (sobolPts, _) = Qmc.take (nSobolSites, qmc0)
      val cornerList = [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)]
      val sobolList = List.tabulate (nSobolSites, fn i =>
        let val p = Vector.sub (sobolPts, i)
        in (RealVector.sub (p, 0), RealVector.sub (p, 1)) end)
      val siteList = cornerList @ sobolList
      val nSites = List.length siteList
      val xsVec = RealVector.fromList (List.map #1 siteList)
      val ysVec = RealVector.fromList (List.map #2 siteList)
      val ptsMat = Tensor.fromRealVector ([nSites, 2],
        RealVector.fromList (List.concat (List.map (fn (x, y) => [x, y]) siteList)))
      val zClean = RealVector.fromList (List.map franke siteList)

      val (noiseList, _) =
        let
          fun gen (0, acc, rng) = (List.rev acc, rng)
            | gen (k, acc, rng) =
                let val (z, rng') = boxMuller rng
                in gen (k - 1, noiseSigma * z :: acc, rng') end
        in gen (nSites, [], Random.fromSeed 0w20261230) end
      val noiseVec = RealVector.fromList noiseList
      val zNoisy = RealVector.tabulate (nSites, fn i =>
        RealVector.sub (zClean, i) + RealVector.sub (noiseVec, i))
      val empiricalNoiseRms =
        let
          fun sqSum (i, acc) =
            if i >= nSites then Math.sqrt (acc / Real.fromInt nSites)
            else
              let val e = RealVector.sub (noiseVec, i)
              in sqSum (i + 1, acc + e * e) end
        in sqSum (0, 0.0) end

      (* ================================================================== *)
      (* 3. Renka Modified Quadratic Shepard (Noiseless & Noisy)            *)
      (* ================================================================== *)
      val shepClean = InterpScattered.shepard {
        points = ptsMat,
        values = zClean,
        order = InterpScattered.ShepardQuadratic,
        nq = SOME 18,
        nw = SOME 24,
        limits = NONE
      }
      val shepNoisy = InterpScattered.shepard {
        points = ptsMat,
        values = zNoisy,
        order = InterpScattered.ShepardQuadratic,
        nq = SOME 18,
        nw = SOME 24,
        limits = NONE
      }

      (* Exact nodal reproduction on scattered data sites *)
      val shepMaxSiteErr =
        let
          fun go (i, acc) =
            if i >= nSites then acc
            else
              let
                val v = InterpScattered.eval (shepClean, rv [RealVector.sub (xsVec, i), RealVector.sub (ysVec, i)])
                val d = Real.abs (v - RealVector.sub (zClean, i))
              in go (i + 1, Real.max (acc, d)) end
        in go (0, 0.0) end

      (* Gradient check vs central finite differences at interior point (0.4, 0.5) *)
      val gx = 0.40
      val gy = 0.50
      val gh = 1.0e~6
      val gShep = InterpScattered.grad (shepClean, rv [gx, gy])
      val fdGx =
        (InterpScattered.eval (shepClean, rv [gx + gh, gy])
         - InterpScattered.eval (shepClean, rv [gx - gh, gy])) / (2.0 * gh)
      val fdGy =
        (InterpScattered.eval (shepClean, rv [gx, gy + gh])
         - InterpScattered.eval (shepClean, rv [gx, gy - gh])) / (2.0 * gh)
      val shepGradErr =
        Real.max (Real.abs (RealVector.sub (gShep, 0) - fdGx),
                  Real.abs (RealVector.sub (gShep, 1) - fdGy))

      val evalGridN = 21
      val rmsShepClean = rmsOnGrid (evalGridN, fn (x, y) => InterpScattered.eval (shepClean, rv [x, y]))
      val rmsShepNoisy = rmsOnGrid (evalGridN, fn (x, y) => InterpScattered.eval (shepNoisy, rv [x, y]))

      val () = need (shepMaxSiteErr < 1.0e~11,
                     "Shepard failed exact nodal interpolation: " ^ fmtSci 3 shepMaxSiteErr)
      val () = need (shepGradErr < 1.0e~5,
                     "Shepard analytic gradient disagrees with FD: " ^ fmtSci 3 shepGradErr)
      val () = need (rmsShepClean < 0.015,
                     "Shepard noiseless RMS error too high: " ^ fmtReal 5 rmsShepClean)

      (* ================================================================== *)
      (* 4. FITPACK Automatic-Knot Smoothing B-Spline Surface               *)
      (* ================================================================== *)
      (* Dierckx smoothing criterion: S ~ N * sigma^2 *)
      val smoothTarget = 1.10 * Real.fromInt nSites * noiseSigma * noiseSigma
      val fitLim : InterpLimits.t = {
        maxNodes = #maxNodes InterpLimits.default,
        maxDim = #maxDim InterpLimits.default,
        maxDegree = #maxDegree InterpLimits.default,
        maxKnots = #maxKnots InterpLimits.default,
        maxIter = 12,
        maxCells = #maxCells InterpLimits.default
      }
      val bspNoisy = BSplineFit.fitSurfaceSmooth {
        xs = xsVec,
        ys = ysVec,
        zs = zNoisy,
        weights = NONE,
        degreeX = 3,
        degreeY = 3,
        smoothing = smoothTarget,
        xRange = SOME (0.0, 1.0),
        yRange = SOME (0.0, 1.0),
        maxInteriorKnotsX = SOME 2,
        maxInteriorKnotsY = SOME 2,
        extrap = NONE,
        limits = SOME fitLim
      }
      val uniformInterior = rv [1.0 / 3.0, 2.0 / 3.0]
      val bspClean = BSplineFit.fitSurfaceLS {
        xs = xsVec,
        ys = ysVec,
        zs = zClean,
        weights = NONE,
        interiorKnotsX = uniformInterior,
        interiorKnotsY = uniformInterior,
        degreeX = 3,
        degreeY = 3,
        xRange = SOME (0.0, 1.0),
        yRange = SOME (0.0, 1.0),
        extrap = NONE,
        limits = NONE
      }

      val rmsBspNoisy = rmsOnGrid (evalGridN, fn (x, y) => BSplineFit.evalSurface (bspNoisy, x, y))
      val rmsBspClean = rmsOnGrid (evalGridN, fn (x, y) => BSplineFit.evalSurface (bspClean, x, y))
      val exactBspNoisyVol = BSplineFit.integrateSurface (bspNoisy, {xLo = 0.0, xHi = 1.0, yLo = 0.0, yHi = 1.0})
      val exactBspCleanVol = BSplineFit.integrateSurface (bspClean, {xLo = 0.0, xHi = 1.0, yLo = 0.0, yHi = 1.0})

      val nKnotsX = RealVector.length (BSplineFit.surfaceKnotsX bspNoisy)
      val nKnotsY = RealVector.length (BSplineFit.surfaceKnotsY bspNoisy)

      val () = need (rmsBspClean < 0.025,
                     "FITPACK noiseless B-spline RMS too high: " ^ fmtReal 5 rmsBspClean)
      val () = need (rmsBspNoisy < 0.70 * empiricalNoiseRms
                     andalso rmsBspNoisy < rmsShepNoisy,
                     "FITPACK smoothing B-spline did not beat noise floor: rms="
                     ^ fmtReal 5 rmsBspNoisy ^ " vs noise=" ^ fmtReal 5 empiricalNoiseRms)

      (* ================================================================== *)
      (* 5. Randomized Sobol QMC Volume Integration (Integrate.quadQmc)     *)
      (* ================================================================== *)
      val qmcRng0 = Random.fromSeed 0w77777
      val qmcTrue = Integrate.quadQmc {
        f = fn p => franke (RealVector.sub (p, 0), RealVector.sub (p, 1)),
        lower = rv [0.0, 0.0],
        upper = rv [1.0, 1.0],
        samples = 512,
        shifts = 4,
        sequence = Qmc.Sobol,
        rng = qmcRng0
      }
      val qmcBspNoisy = Integrate.quadQmc {
        f = fn p => BSplineFit.evalSurface (bspNoisy, RealVector.sub (p, 0), RealVector.sub (p, 1)),
        lower = rv [0.0, 0.0],
        upper = rv [1.0, 1.0],
        samples = 512,
        shifts = 4,
        sequence = Qmc.Sobol,
        rng = #rng qmcTrue
      }
      val qmcShepClean = Integrate.quadQmc {
        f = fn p => InterpScattered.eval (shepClean, p),
        lower = rv [0.0, 0.0],
        upper = rv [1.0, 1.0],
        samples = 256,
        shifts = 4,
        sequence = Qmc.Sobol,
        rng = #rng qmcBspNoisy
      }

      val qmcTrueErr = Real.abs (#value qmcTrue - exactFrankeVolume)
      val qmcBspVsExactBspErr = Real.abs (#value qmcBspNoisy - exactBspNoisyVol)
      val qmcBspVsTrueErr = Real.abs (#value qmcBspNoisy - exactFrankeVolume)
      val qmcShepVsTrueErr = Real.abs (#value qmcShepClean - exactFrankeVolume)

      val () = need (qmcTrueErr < 1.0e~3,
                     "Sobol QMC integral of exact Franke inaccurate: " ^ fmtSci 3 qmcTrueErr)
      val () = need (qmcBspVsExactBspErr < 2.0e~3,
                     "Sobol QMC integral disagrees with exact BSplineFit.integrateSurface")
      val () = need (qmcBspVsTrueErr < 0.015 andalso qmcShepVsTrueErr < 0.008,
                     "fitted surface QMC volume error too large")

      (* ================================================================== *)
      (* 6. JSON & Markdown Report Export                                   *)
      (* ================================================================== *)
      val reportJson = Json.Object [
        ("example", Json.String "scattered_surface_fit"),
        ("dataset", Json.Object [
          ("numSites", Json.int nSites),
          ("noiseSigma", jsonReal noiseSigma),
          ("empiricalNoiseRms", jsonReal empiricalNoiseRms),
          ("exactAnalyticVolume", jsonReal exactFrankeVolume),
          ("cubatureRefDiff", jsonReal analyticVsCubErr)
        ]),
        ("shepard", Json.Object [
          ("order", Json.String "ShepardQuadratic"),
          ("cleanMaxSiteError", jsonReal shepMaxSiteErr),
          ("cleanGradFdError", jsonReal shepGradErr),
          ("cleanGridRms", jsonReal rmsShepClean),
          ("noisyGridRms", jsonReal rmsShepNoisy)
        ]),
        ("bsplineFitpack", Json.Object [
          ("degree", Json.Array [Json.int 3, Json.int 3]),
          ("smoothingTarget", jsonReal smoothTarget),
          ("noisyKnotsX", Json.int nKnotsX),
          ("noisyKnotsY", Json.int nKnotsY),
          ("noisyResidual", jsonReal (BSplineFit.surfaceResidual bspNoisy)),
          ("noisyGridRms", jsonReal rmsBspNoisy),
          ("cleanGridRms", jsonReal rmsBspClean),
          ("exactIntegralNoisy", jsonReal exactBspNoisyVol),
          ("exactIntegralClean", jsonReal exactBspCleanVol)
        ]),
        ("sobolQmcVolume", Json.Object [
          ("trueSurfaceQmc", jsonReal (#value qmcTrue)),
          ("trueSurfaceErr", jsonReal qmcTrueErr),
          ("bsplineNoisyQmc", jsonReal (#value qmcBspNoisy)),
          ("bsplineNoisyVsExactSplineErr", jsonReal qmcBspVsExactBspErr),
          ("bsplineNoisyVsTrueErr", jsonReal qmcBspVsTrueErr),
          ("shepardCleanQmc", jsonReal (#value qmcShepClean)),
          ("shepardCleanVsTrueErr", jsonReal qmcShepVsTrueErr)
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Scattered 2D Terrain Fitting & Sobol QMC Volume Integration\n\n",
        "## 1. Benchmark Topography & Scattered Sampling\n",
        "- Franke-like multi-modal terrain on `[0, 1]^2`, N=", Int.toString nSites,
        " Sobol+corner sites, Gaussian noise sigma=", fmtReal 3 noiseSigma,
        " (empirical RMS=", fmtReal 5 empiricalNoiseRms, ")\n",
        "- Exact analytic volume = ", fmtReal 9 exactFrankeVolume,
        " (vs Genz-Malik cubature diff = ", fmtSci 2 analyticVsCubErr, ")\n\n",
        "## 2. Renka Modified Quadratic Shepard (`InterpScattered.shepard`)\n",
        "- Exact nodal interpolation error = ", fmtSci 2 shepMaxSiteErr,
        ", gradient FD check = ", fmtSci 2 shepGradErr, "\n",
        "- 21x21 grid RMS: noiseless = ", fmtReal 5 rmsShepClean,
        ", noisy = ", fmtReal 5 rmsShepNoisy, "\n\n",
        "## 3. FITPACK Automatic-Knot Smoothing B-Spline (`BSplineFit.fitSurfaceSmooth`)\n",
        "- Bicubic knots: nx=", Int.toString nKnotsX, ", ny=", Int.toString nKnotsY,
        ", target S=", fmtReal 5 smoothTarget, "\n",
        "- 21x21 grid RMS: noiseless = ", fmtReal 5 rmsBspClean,
        ", noisy denoised = ", fmtReal 5 rmsBspNoisy,
        " (beats noise floor ", fmtReal 5 empiricalNoiseRms, ")\n",
        "- Exact spline surface integral (noisy fit) = ", fmtReal 6 exactBspNoisyVol, "\n\n",
        "## 4. Randomized Sobol QMC Volume Integration (`Integrate.quadQmc`)\n",
        "- True surface QMC = ", fmtReal 6 (#value qmcTrue), " (err=", fmtSci 2 qmcTrueErr, ")\n",
        "- Noisy FITPACK B-spline QMC = ", fmtReal 6 (#value qmcBspNoisy),
        " (vs exact spline=", fmtSci 2 qmcBspVsExactBspErr,
        ", vs true=", fmtSci 2 qmcBspVsTrueErr, ")\n",
        "- Clean Shepard QMC = ", fmtReal 6 (#value qmcShepClean),
        " (vs true=", fmtSci 2 qmcShepVsTrueErr, ")\n"
      ]

      val (jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pJson)
            val s2 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size jsonText andalso s2 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2)
          end)
    in
      print "=== Scattered Surface Fit (Shepard + FITPACK) & Sobol QMC Volume ===\n";
      print ("  Dataset:        N=" ^ Int.toString nSites ^ " sigma=" ^ fmtReal 3 noiseSigma
             ^ " empNoiseRMS=" ^ fmtReal 4 empiricalNoiseRms
             ^ " exactVol=" ^ fmtReal 6 exactFrankeVolume ^ "\n");
      print ("  Renka Shepard:  siteErr=" ^ fmtSci 2 shepMaxSiteErr
             ^ " gradErr=" ^ fmtSci 2 shepGradErr
             ^ " cleanRMS=" ^ fmtReal 5 rmsShepClean
             ^ " noisyRMS=" ^ fmtReal 5 rmsShepNoisy ^ "\n");
      print ("  FITPACK Spline: knots=" ^ Int.toString nKnotsX ^ "x" ^ Int.toString nKnotsY
             ^ " cleanRMS=" ^ fmtReal 5 rmsBspClean
             ^ " denoisedRMS=" ^ fmtReal 5 rmsBspNoisy ^ " (< noise floor)\n");
      print ("  Sobol QMC Vol:  true=" ^ fmtReal 6 (#value qmcTrue)
             ^ " bspNoisy=" ^ fmtReal 6 (#value qmcBspNoisy)
             ^ " shepClean=" ^ fmtReal 6 (#value qmcShepClean) ^ "\n");
      print ("  Artifacts:      results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  Saved:          " ^ dir ^ " (results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: scattered_surface_fit [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ScatteredSurfaceFitExample.main ()
