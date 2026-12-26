(* libraries: test/unit io math/float random astro astro/io astro/ephem astro/healpix *)
(* Performance benchmark suite for lib/astro.

   Default invocation (no --bench argument) runs a fast (< 2.0 s) unit-test
   smoke check of all 7 benchmark workloads under Test.describe "astro/bench"
   + Main so `make test-lib` stays fast.
   Passing `--bench` runs the full-scale -O2 --count benchmark workloads and
   prints a Markdown results table. *)
structure AstroBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun fmtRate (opsPerSec : real, unitLabel : string) : string =
    if opsPerSec >= 1.0e6 then
      fmt 2 (opsPerSec / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if opsPerSec >= 1.0e3 then
      fmt 1 (opsPerSec / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else
      fmt 1 opsPerSec ^ " " ^ unitLabel ^ "/s"

  fun printMdHeader () : unit = (
    print "Astro Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (22, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (18, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (19, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (18, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Workload 1: AstroFrame (IAU 2000A vs 2000B) ---- *)

  fun runFrameWork (nStars : int) : real * real * real =
    let
      val loc = AstroFrame.makeLocation {lonDeg = ~70.7366, latDeg = ~30.2407, heightM = 2737.0}
      val utc = AstroTime.fromIsoUtc "2024-06-15T04:00:00.000"
      val ctxA : AstroFrame.obs_context = {
        time = utc, timeCtx = AstroTime.defaultContext,
        location = SOME loc, weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val ctxB : AstroFrame.obs_context = {
        time = utc, timeCtx = AstroTime.defaultContext,
        location = SOME loc, weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000B
      }
      val stars = Vector.tabulate (nStars, fn i => {
        ra = AstroConst.deg (Real.fromInt ((i * 37) mod 360)),
        dec = AstroConst.deg (Real.fromInt (((i * 19) mod 140) - 70)),
        pmRaCosDecMasYr = 10.0,
        pmDecMasYr = ~5.0,
        parallaxMas = 5.0,
        radialVelKmS = 15.0,
        epoch = AstroTime.j2000TT
      } : AstroFrame.catalog_star)
      fun evalAll ctx =
        let
          fun loop (i, acc) =
            if i >= nStars then acc
            else
              let val p = AstroFrame.catalogToObserved ctx (Vector.sub (stars, i))
              in loop (i + 1, acc + AstroConst.toDeg (#altitude p)) end
        in
          loop (0, 0.0)
        end
      val (sumA, msA) = timeMs (fn () => evalAll ctxA)
      val (sumB, msB) = timeMs (fn () => evalAll ctxB)
    in
      (msA, msB, Real.abs (sumA - sumB) / Real.fromInt nStars)
    end

  (* ---- Workload 2: AstroEphem (Epv00 vs BuiltInFull) ---- *)

  fun runEphemWork (nEpv : int, nFull : int) : real * real * real =
    let
      val t0 = AstroTime.j2000TDB
      val (sumEpv, msEpv) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nEpv then acc
            else
              let
                val t = AstroTime.addDays (t0, Real.fromInt i * 0.5)
                val {heliocentric, ...} = AstroEphem.epv00 t
              in
                loop (i + 1, acc + AstroConst.vecNorm (#pos heliocentric))
              end
        in
          loop (0, 0.0)
        end)
      val (sumFull, msFull) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nFull then acc
            else
              let
                val t = AstroTime.addDays (t0, Real.fromInt i * 1.0)
                val res = AstroEphem.stateRelative AstroEphem.BuiltInFull {
                  target = AstroEphem.Earth,
                  observer = AstroEphem.Sun,
                  time = t,
                  mode = AstroEphem.Geometric
                }
              in
                loop (i + 1, acc + AstroConst.vecNorm (#posKm (#state res)))
              end
        in
          loop (0, 0.0)
        end)
    in
      (msEpv, msFull, sumEpv + sumFull)
    end

  (* ---- Workload 3: FITS Image & Tile Compression ---- *)

  fun runFitsWork (dim : int) : real * real * real * real * int =
    let
      val arr = FitsArray.fromReals2d {width = dim, height = dim, bitpix = FitsArray.I16}
        (fn (x, y) => Real.fromInt (((x * 13 + y * 29) mod 500) + 1000))
      fun benchRoundTrip (cmpOpt : Fits.tile_compression option) : real * int =
        let
          val doc =
            case cmpOpt of
              NONE => Vector.fromList [Fits.primaryHdu (Fits.emptyHeader, SOME arr)]
            | SOME cmp =>
                Vector.fromList [
                  Fits.primaryHdu (Fits.emptyHeader, NONE),
                  Fits.compressedImageHdu (SOME "Z", Fits.emptyHeader, {
                    compression = cmp,
                    tileShape = SOME [dim, Int.min (dim, 64)],
                    quantize = Fits.QuantNone
                  }, arr)
                ]
          val (bytes, ms) = timeMs (fn () =>
            let
              val bs = Fits.writeBytes Fits.defaultWriteOptions doc
              val dBack = Fits.readBytes Fits.defaultReadOptions bs
            in
              ignore dBack; bs
            end)
        in
          (ms, Word8Vector.length bytes)
        end
      val (msUnc, lenUnc) = benchRoundTrip NONE
      val (msRice, _) = benchRoundTrip (SOME (Fits.TileRice1 {blockSize = 32, bytePix = 2}))
      val (msGzip2, _) = benchRoundTrip (SOME Fits.TileGzip2)
      val (msHcmp, _) = benchRoundTrip (SOME (Fits.TileHcompress1 {scale = 0.0, smooth = false}))
    in
      (msUnc, msRice, msGzip2, msHcmp, lenUnc)
    end

  (* ---- Workload 4: WCS 2D Pixels ---- *)

  fun runWcsWork (nPix : int) : real * real =
    let
      val w = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (512.0, 512.0),
        crvalDeg = (180.0, 30.0),
        cdMatrix = ((~2.7777778e~4, 0.0), (0.0, 2.7777778e~4)),
        distortion = Wcs.Sip {
          aOrder = 2, bOrder = 2,
          aCoeffs = [(2, 0, 1.0e~5), (0, 2, ~1.0e~5)],
          bCoeffs = [(1, 1, 1.0e~5)],
          apOrder = NONE, bpOrder = NONE, apCoeffs = [], bpCoeffs = []
        }
      }
      val ctx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val (acc, ms) = timeMs (fn () =>
        let
          fun loop (i, s) =
            if i >= nPix then s
            else
              let
                val x = Real.fromInt (i mod 1000)
                val y = Real.fromInt ((i * 7) mod 1000)
                val sky = Wcs.pixToSky Wcs.ZeroBased w (x, y)
                val (bx, by) = Wcs.skyToPix Wcs.ZeroBased ctx w sky
              in
                loop (i + 1, s + Real.abs (bx - x) + Real.abs (by - y))
              end
        in
          loop (0, 0.0)
        end)
    in
      (ms, acc / Real.fromInt nPix)
    end

  (* ---- Workload 5: Healpix Queries + SHT ---- *)

  fun runHealpixWork (nQueries : int, nsideInt : int, lmax : int) : real * real * int =
    let
      val nsideQ = Int64.fromInt 1024
      val (qSum, msQ) = timeMs (fn () =>
        let
          fun loop (i, acc) =
            if i >= nQueries then acc
            else
              let
                val th = 0.2 + 2.7 * Real.fromInt (i mod 1000) / 1000.0
                val ph = 6.2 * Real.fromInt ((i * 13) mod 997) / 997.0
                val p = Healpix.ang2pix (Healpix.Ring, nsideQ) {theta = th, phi = ph}
                val n = Healpix.ring2nest nsideQ p
              in
                loop (i + 1, Word64.+ (acc, n))
              end
        in
          loop (0, Word64.fromInt 0)
        end)
      val nsideSht = Int64.fromInt nsideInt
      val npix = Word64.toInt (Healpix.nsideToNpix nsideSht)
      val map = Vector.tabulate (npix, fn i =>
        let val v = Healpix.pix2vec (Healpix.Ring, nsideSht) (Word64.fromInt i)
        in #x v + 0.5 * #z v * #z v end)
      val (cl, msSht) = timeMs (fn () =>
        Healpix.anafast {nside = nsideSht, lmax = lmax, iter = 1} map)
      val _ = ignore qSum
    in
      (msQ, msSht, Vector.length cl)
    end

  (* ---- Workload 6: AstroPhot ---- *)

  fun runPhotWork (dim : int) : real * int * int =
    let
      val img = FitsArray.fromReals2d {width = dim, height = dim, bitpix = FitsArray.F64} (fn (x, y) =>
        let
          val fx = Real.fromInt x
          val fy = Real.fromInt y
          val cx = Real.fromInt (dim div 2)
          val cy = Real.fromInt (dim div 2)
          val d2 = (fx - cx) * (fx - cx) + (fy - cy) * (fy - cy)
          val cx2 = Real.fromInt (dim div 3)
          val cy2 = Real.fromInt (dim div 3)
          val d2b = (fx - cx2) * (fx - cx2) + (fy - cy2) * (fy - cy2)
        in
          100.0 + 0.1 * Math.sin (0.3 * fx) + 3000.0 * Math.exp (~0.15 * d2) + 2500.0 * Math.exp (~0.15 * d2b)
        end)
      val ((nSrc, nAp), ms) = timeMs (fn () =>
        let
          val img2d = AstroIo.fitsArrayToImage2d img
          val bg = AstroPhot.estimateBackground {
            boxWidth = Int.min (dim, 64), boxHeight = Int.min (dim, 64),
            filterWidth = 3, filterHeight = 3, sigmaClip = 3.0, maxIters = 4
          } {image = img2d, maskOpt = NONE}
          val sub = AstroPhot.subtractBackground (img2d, bg)
          val srcs = AstroPhot.daoStarFind {
            fwhm = 4.2, threshold = 10.0, sharpLo = 0.1, sharpHi = 1.5,
            roundLo = ~1.0, roundHi = 1.0, excludeBorder = true, limits = AstroError.defaultLimits
          } {image = sub, maskOpt = NONE}
          val aps = Vector.map (fn s => AstroPhot.CircleAp {x = #x s, y = #y s, r = 4.0}) srcs
          val res = AstroPhot.aperturePhotometry {mode = AstroPhot.Exact, annulusOpt = NONE} {
            image = sub, errorOpt = NONE, maskOpt = NONE, apertures = aps
          }
        in
          (Vector.length srcs, Vector.length res)
        end)
    in
      (ms, nSrc, nAp)
    end

  (* ---- Workload 7: AstroSolve Blind Plate Solve ---- *)

  fun runSolveWork (nCat : int) : real * bool * int =
    let
      val rng0 = Random.fromSeed 0w202607
      fun genCat (i, g, acc) =
        if i >= nCat then Vector.fromList (List.rev acc)
        else
          let
            val (u1, g1) = Random.real g
            val (u2, g2) = Random.real g1
            val (u3, g3) = Random.real g2
            val st : AstroSolve.catalog_star = {
              id = Int64.fromInt (i + 1),
              raDeg = 180.0 + (u1 - 0.5) * 4.0,
              decDeg = 20.0 + (u2 - 0.5) * 4.0,
              mag = 8.0 + u3 * 4.0
            }
          in
            genCat (i + 1, g3, st :: acc)
          end
      val cat = genCat (0, rng0, [])
      val idx = AstroSolve.buildIndex {
        name = "bench-solve",
        healpixNside = 8,
        scaleLoArcmin = 10.0,
        scaleHiArcmin = 240.0,
        maxStarsPerCell = 60,
        maxQuadsPerCell = 120,
        limits = AstroError.defaultLimits
      } cat
      val wcsTrue = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (500.0, 500.0),
        crvalDeg = (180.0, 20.0),
        cdMatrix = ((~0.004, 0.0), (0.0, 0.004)),
        distortion = Wcs.NoDistortion
      }
      val ctx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val imgStars =
        Vector.fromList (List.mapPartial (fn i =>
          let
            val st = Vector.sub (cat, i)
            val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx wcsTrue (AstroFrame.icrsDeg (#raDeg st, #decDeg st))
          in
            if px >= 10.0 andalso px <= 990.0 andalso py >= 10.0 andalso py <= 990.0 then
              SOME ({x = px, y = py, flux = Math.pow (10.0, ~0.4 * (#mag st - 10.0))} : AstroSolve.image_star)
            else NONE
          end) (List.tabulate (nCat, fn i => i)))
      val cfg : AstroSolve.solve_config = {
        imageWidth = 1000, imageHeight = 1000,
        scaleLoArcsecPix = SOME 10.0, scaleHiArcsecPix = SOME 20.0,
        centerHintOpt = NONE, sipOrder = NONE,
        matchTolPix = 2.5, logOddsThreshold = 15.0,
        maxImageStars = 60, enableTriangleFallback = true,
        limits = AstroError.defaultLimits
      }
      val ((resOpt, _), ms) = timeMs (fn () =>
        AstroSolve.solve cfg {indexes = [idx], stars = imgStars, rng = rng0})
      val (solved, nMatch) =
        case resOpt of
          SOME r => (true, Vector.length (#matchedStars r))
        | NONE => (false, 0)
    in
      (ms, solved, nMatch)
    end

  (* ---- Fast Smoke Tests (< 2.0 s for default run) ---- *)

  fun smokeFrame () =
    let val (_, _, diff) = runFrameWork 20
    in check ("frame A vs B smoke agrees < 0.01 deg", diff < 0.01) end

  fun smokeEphem () =
    let val (_, _, sum) = runEphemWork (20, 5)
    in check ("ephem epv00 + BuiltInFull smoke finite", Real.isFinite sum andalso sum > 1.0e8) end

  fun smokeFits () =
    let val (_, _, _, _, lenUnc) = runFitsWork 32
    in check ("fits uncompressed + tile codecs smoke valid", lenUnc >= 2880) end

  fun smokeWcs () =
    let val (_, resid) = runWcsWork 200
    in check ("wcs SIP round-trip smoke < 1e-5 pix", resid < 1.0e~5) end

  fun smokeHealpix () =
    let val (_, _, nCl) = runHealpixWork (500, 8, 16)
    in check ("healpix queries + SHT smoke produces lmax+1 Cl", nCl = 17) end

  fun smokePhot () =
    let val (_, nSrc, nAp) = runPhotWork 64
    in check ("photometry background + DAO + exact aperture smoke", nSrc >= 2 andalso nAp = nSrc) end

  fun smokeSolve () =
    let val (_, solved, nMatch) = runSolveWork 40
    in check ("blind plate solve smoke locks", solved andalso nMatch >= 4) end

  val tests =
    Test.describe "astro/bench"
      [Test.it "frame-a-vs-b" smokeFrame,
       Test.it "ephem-epv00-vs-full" smokeEphem,
       Test.it "fits-tile-codecs" smokeFits,
       Test.it "wcs-roundtrip" smokeWcs,
       Test.it "healpix-and-sht" smokeHealpix,
       Test.it "phot-pipeline" smokePhot,
       Test.it "solve-blind" smokeSolve]

  (* ---- Full -O2 Benchmark Mode (`--bench`) ---- *)

  fun runBench () : unit =
    let
      val () = printMdHeader ()
      val (msA, msB, diff) = runFrameWork 1000
      val () = printMdRow ("1a. AstroFrame IAU 2000A (1000 stars)", "1,000 stars", msA,
        fmtRate (ratePerSec (1000.0, msA), "star"), "mean |A-B|=" ^ fmt 6 diff ^ " deg")
      val () = printMdRow ("1b. AstroFrame IAU 2000B (1000 stars)", "1,000 stars", msB,
        fmtRate (ratePerSec (1000.0, msB), "star"), "fast 77-term nutation")

      val (msEpv, msFull, _) = runEphemWork (1000, 200)
      val () = printMdRow ("2a. AstroEphem Epv00 (1000 evals)", "1,000 evals", msEpv,
        fmtRate (ratePerSec (1000.0, msEpv), "eval"), "Earth helio+bary")
      val () = printMdRow ("2b. AstroEphem BuiltInFull (200 evals)", "200 evals", msFull,
        fmtRate (ratePerSec (200.0, msFull), "eval"), "VSOP87 full")

      val (msUnc, msRice, msGz2, msHcmp, lenUnc) = runFitsWork 2048
      val pix2k = 2048.0 * 2048.0
      val () = printMdRow ("3a. Fits 2048x2048 I16 Uncompressed", "4.19 Mpx", msUnc,
        fmtRate (ratePerSec (pix2k, msUnc), "px"), Int.toString lenUnc ^ " bytes")
      val () = printMdRow ("3b. Fits 2048x2048 I16 RICE_1", "4.19 Mpx", msRice,
        fmtRate (ratePerSec (pix2k, msRice), "px"), "tile 2048x64")
      val () = printMdRow ("3c. Fits 2048x2048 I16 GZIP_2", "4.19 Mpx", msGz2,
        fmtRate (ratePerSec (pix2k, msGz2), "px"), "byte-shuffled deflate")
      val () = printMdRow ("3d. Fits 2048x2048 I16 HCOMPRESS_1", "4.19 Mpx", msHcmp,
        fmtRate (ratePerSec (pix2k, msHcmp), "px"), "2D Haar wavelet")

      val (msWcs, resid) = runWcsWork 10000
      val () = printMdRow ("4. Wcs TAN+SIP pixToSky+skyToPix", "10,000 pixels", msWcs,
        fmtRate (ratePerSec (10000.0, msWcs), "px"), "mean resid=" ^ fmt 8 resid ^ " px")

      val (msHq, msSht, nCl) = runHealpixWork (100000, 64, 128)
      val () = printMdRow ("5a. Healpix ang2pix+ring2nest", "100,000 queries", msHq,
        fmtRate (ratePerSec (100000.0, msHq), "qry"), "Nside=1024")
      val () = printMdRow ("5b. Healpix SHT anafast", "Nside=64, lmax=128", msSht,
        fmtRate (ratePerSec (Real.fromInt (12 * 64 * 64), msSht), "px"),
        "C_l bins=" ^ Int.toString nCl)

      val (msPhot, nSrc, nAp) = runPhotWork 1024
      val () = printMdRow ("6. AstroPhot bg+dao+exact aperture", "1024x1024 F64", msPhot,
        fmtRate (ratePerSec (1024.0 * 1024.0, msPhot), "px"),
        "sources=" ^ Int.toString nSrc ^ ", aps=" ^ Int.toString nAp)

      val (msSolve, solved, nMatch) = runSolveWork 100
      val () = printMdRow ("7. AstroSolve 100-star blind solve", "100 catalog stars", msSolve,
        fmtRate (ratePerSec (100.0, msSolve), "star"),
        "solved=" ^ Bool.toString solved ^ ", matches=" ^ Int.toString nMatch)

      val total = msA + msB + msEpv + msFull + msUnc + msRice + msGz2 + msHcmp + msWcs + msHq + msSht + msPhot + msSolve
    in
      printMdRow ("TOTAL", "7 workloads", total, "-", "pure-SML lib/astro")
    end
end

structure AstroBenchMain =
  Main (struct val name = "astro/bench" val tests = AstroBench.tests end)

val () =
  if List.exists (fn a => a = "--bench") (CommandLine.arguments ()) then
    AstroBench.runBench ()
  else
    AstroBenchMain.main ()
