(* libraries: test/unit test/property json math/float random astro astro/io astro/ephem astro/healpix *)
(* Unit and QuickCheck property tests for Healpix, AstroMoc, AstroCosmo,
   and AstroSpec. *)
structure AstroHealpixMocCosmoSpecTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.Error e => Expect.fail (AstroError.format e)

  fun isAstroErr expectedCode (AstroError.Error {code, ...}) = (code = expectedCode)
    | isAstroErr _ _ = false

  (* ---- Healpix ---- *)

  fun testHealpixGeometryAndFits () =
    let
      (* 64-bit order 0..29 nest2ring / ring2nest / toUniq / fromUniq *)
      val ordersOk =
        List.all (fn ord =>
          let
            val nside = Healpix.orderToNside ord
            val npix = Healpix.nsideToNpix nside
            val pNest = Word64.div (npix, Word64.fromInt 3)
            val pRing = Healpix.nest2ring nside pNest
            val pBack = Healpix.ring2nest nside pRing
            val u = Healpix.toUniq (ord, pNest)
            val (ordBack, pUniqBack) = Healpix.fromUniq u
          in
            Healpix.nsideToOrder nside = SOME ord
            andalso pBack = pNest
            andalso ordBack = ord
            andalso pUniqBack = pNest
          end) [0, 1, 2, 5, 10, 14, 20, 25, 29]

      val nside = Int64.fromInt 8
      val npix = Word64.toInt (Healpix.nsideToNpix nside)
      val pixArea = Healpix.nsideToPixAreaSr nside
      val resRad = Healpix.nsideToResolutionRad nside
      val angPt = {theta = 1.1, phi = 2.3}
      val pAng = Healpix.ang2pix (Healpix.Ring, nside) angPt
      val centerAng = Healpix.pix2ang (Healpix.Ring, nside) pAng
      val pLonLat = Healpix.lonLat2pix (Healpix.Nested, nside) {
        lon = AstroConst.deg 45.0, lat = AstroConst.deg ~20.0
      }
      val llBack = Healpix.pix2lonLat (Healpix.Nested, nside) pLonLat
      val vCenter = Healpix.pix2vec (Healpix.Ring, nside) pAng
      val pFromVec = Healpix.vec2pix (Healpix.Ring, nside) vCenter

      val nbrs = Healpix.neighbors (Healpix.Nested, nside) pLonLat
      val validNbrCount = Vector.foldl (fn (opt, c) => if Option.isSome opt then c + 1 else c) 0 nbrs
      val bnd = Healpix.boundaries (Healpix.Ring, nside) {pix = pAng, step = 4}

      (* Interpolation exact on constant map & smooth dipole *)
      val dipoleMap = Vector.tabulate (npix, fn i =>
        let val v = Healpix.pix2vec (Healpix.Ring, nside) (Word64.fromInt i)
        in 2.0 + 0.5 * #x v - 0.3 * #z v end)
      val interpVal = Healpix.interpolate (Healpix.Ring, nside, dipoleMap) angPt
      val interpWts = Healpix.getInterpWeights (Healpix.Ring, nside) angPt
      val wtSum = Vector.foldl (fn ((_, w), s) => s + w) 0.0 interpWts

      (* Disc, Polygon, Strip queries *)
      val discPix = Healpix.queryDisc (Healpix.Ring, nside) {
        center = AstroConst.vec3 (1.0, 0.0, 0.0),
        radiusRad = AstroConst.degToRad * 25.0,
        inclusive = false
      }
      val polyVerts = Vector.fromList [
        AstroConst.sphericalToUnit {lon = AstroConst.deg 0.0, lat = AstroConst.deg 0.0},
        AstroConst.sphericalToUnit {lon = AstroConst.deg 30.0, lat = AstroConst.deg 0.0},
        AstroConst.sphericalToUnit {lon = AstroConst.deg 15.0, lat = AstroConst.deg 25.0}
      ]
      val polyPix = Healpix.queryPolygon (Healpix.Nested, nside) {
        vertices = polyVerts,
        inclusive = true
      }
      val stripPix = Healpix.queryStrip (Healpix.Ring, nside) {
        theta1 = 1.2, theta2 = 1.9, inclusive = false
      }

      (* udGrade Mean & Sum *)
      val upMean = Healpix.udGrade {
        fromOrd = Healpix.Ring, fromNside = nside,
        toOrd = Healpix.Nested, toNside = Int64.fromInt 16,
        mode = Healpix.GradeMean
      } dipoleMap
      val downSum = Healpix.udGrade {
        fromOrd = Healpix.Nested, fromNside = Int64.fromInt 16,
        toOrd = Healpix.Ring, toNside = Int64.fromInt 4,
        mode = Healpix.GradeSum
      } (Vector.tabulate (12 * 16 * 16, fn _ => 1.0))
      val totalSumDown = Vector.foldl op+ 0.0 downSum

      (* FITS HEALPix round-trip *)
      val hdu = Healpix.writeFitsMap {
        ordering = Healpix.Ring,
        nside = nside,
        coordsys = SOME "G",
        columns = [("TEMPERATURE", dipoleMap)]
      }
      val mBack = Healpix.readFitsMap hdu
      val colBack = #2 (List.hd (#columns mBack))

      (* Boundary regression: |z| = 2/3 polar/equatorial cap seam with phi near 0 / 2*pi *)
      val seamOk =
        let
          val thetas = [Math.acos (2.0 / 3.0), Math.acos (~2.0 / 3.0)]
          val phis = [~1.0e~17, 2.0 * Math.pi - 1.0e~16]
          val zs = [2.0 / 3.0, ~2.0 / 3.0]
          val nsides = [Int64.fromInt 1, Int64.fromInt 8, Int64.fromInt 64]
          val ords = [Healpix.Ring, Healpix.Nested]
        in
          List.all (fn ns =>
            let val np = Healpix.nsideToNpix ns
            in
              List.all (fn ord =>
                List.all (fn th =>
                  List.all (fn ph =>
                    let
                      val pA = Healpix.ang2pix (ord, ns) {theta = th, phi = ph}
                      val st = Math.sin th
                      val v = AstroConst.vec3 (st * Math.cos ph, st * Math.sin ph, Math.cos th)
                      val pV = Healpix.vec2pix (ord, ns) v
                    in
                      Word64.< (pA, np) andalso Word64.< (pV, np)
                    end) phis) thetas
                andalso
                List.all (fn z =>
                  let
                    val rxy = Math.sqrt (1.0 - z * z)
                    val pV1 = Healpix.vec2pix (ord, ns) (AstroConst.vec3 (rxy, ~1.0e~17, z))
                    val pV2 = Healpix.vec2pix (ord, ns) (AstroConst.vec3 (rxy, ~1.0e~16, z))
                  in
                    Word64.< (pV1, np) andalso Word64.< (pV2, np)
                  end) zs) ords
            end) nsides
        end
    in
      check ("64-bit order 0..29 nest2ring/ring2nest/uniq round-trip", ordersOk);
      check ("ang2pix and vec2pix cap/phi boundary regression (no face=12 Subscript)", seamOk);
      check ("area and resolution",
        approxRel (1.0e~12, 0.0, pixArea * Real.fromInt npix, 4.0 * Math.pi)
        andalso resRad > 0.0);
      check ("ang2pix/pix2ang/lonLat2pix/vec2pix round-trip",
        pFromVec = pAng
        andalso Real.abs (#theta centerAng - #theta angPt) < resRad
        andalso approx (resRad * AstroConst.radToDeg * 2.0, AstroConst.toDeg (#lat llBack), ~20.0));
      check ("neighbors (7 or 8) and boundaries (4*step)",
        Vector.length nbrs = 8 andalso (validNbrCount = 7 orelse validNbrCount = 8)
        andalso Vector.length bnd = 16);
      check ("interpolate and weights sum to 1",
        approx (1.0e~12, wtSum, 1.0) andalso Real.abs (interpVal - 2.0) < 1.0);
      check ("queryDisc, queryPolygon, queryStrip non-empty",
        Vector.length discPix > 5 andalso Vector.length polyPix > 3 andalso Vector.length stripPix > 10);
      check ("udGrade Mean and Sum preserve invariants",
        Vector.length upMean = 12 * 16 * 16
        andalso approx (1.0e~9, totalSumDown, Real.fromInt (12 * 16 * 16)));
      check ("FITS HEALPix BINTABLE round-trip",
        #ordering mBack = Healpix.Ring andalso #nside mBack = nside
        andalso #coordsys mBack = SOME "G"
        andalso approx (1.0e~6, Vector.sub (colBack, 0), Vector.sub (dipoleMap, 0)));

      (* Audit regressions for lib/astro/healpix *)
      let
        (* 1. Wide inclusive queryDisc (effRad = radiusRad + maxPixRad > pi) must not cosine-wrap *)
        val ns2 = Int64.fromInt 2
        val farVec = AstroConst.sphericalToUnit {lon = AstroConst.deg 145.0, lat = AstroConst.deg 0.0}
        val farRing = Healpix.vec2pix (Healpix.Ring, ns2) farVec
        val farNest = Healpix.vec2pix (Healpix.Nested, ns2) farVec
        val wideRing = Healpix.queryDisc (Healpix.Ring, ns2) {
          center = AstroConst.vec3 (1.0, 0.0, 0.0),
          radiusRad = AstroConst.degToRad * 150.0,
          inclusive = true
        }
        val wideNest = Healpix.queryDisc (Healpix.Nested, ns2) {
          center = AstroConst.vec3 (1.0, 0.0, 0.0),
          radiusRad = AstroConst.degToRad * 150.0,
          inclusive = true
        }

        (* 2. Extreme Nside = 2^29 near-pole precision in getInterpWeights, queryDisc, queryStrip, boundaries *)
        val nsMax = Healpix.orderToNside 29
        val wNearNorth = Healpix.getInterpWeights (Healpix.Ring, nsMax) {theta = 5.0e~9, phi = 0.7}
        val wNearNorth2 = Healpix.getInterpWeights (Healpix.Ring, nsMax) {theta = 5.5e~9, phi = 0.7}
        val wNearSouth = Healpix.getInterpWeights (Healpix.Ring, nsMax) {theta = Math.pi - 5.0e~9, phi = 1.2}
        val sumNorth = Vector.foldl (fn ((_, w), s) => s + w) 0.0 wNearNorth
        val sumSouth = Vector.foldl (fn ((_, w), s) => s + w) 0.0 wNearSouth
        val allNonNegNorth = Vector.all (fn (_, w) => Real.isFinite w andalso w >= 0.0 andalso w <= 1.0) wNearNorth
        val allNonNegSouth = Vector.all (fn (_, w) => Real.isFinite w andalso w >= 0.0 andalso w <= 1.0) wNearSouth
        (* At theta=5e-9 and 5.5e-9 (ring 3..4 at nside=2^29), weights must NOT collapse to 0.5 or pole *)
        val weightsVaryAtOrder29 =
          Real.abs (#2 (Vector.sub (wNearNorth, 0)) - #2 (Vector.sub (wNearNorth2, 0))) > 1.0e~3
        val poleDisc = Healpix.queryDisc (Healpix.Ring, nsMax) {
          center = AstroConst.vec3 (Math.sin 5.0e~9, 0.0, Math.cos 5.0e~9),
          radiusRad = 2.0e~9,
          inclusive = false
        }
        val poleStrip = Healpix.queryStrip (Healpix.Ring, nsMax) {
          theta1 = 0.0, theta2 = 4.0e~9, inclusive = true
        }
        val bndMax = Healpix.boundaries (Healpix.Nested, nsMax) {pix = 0w0, step = 1}

        (* 3. Wide convex polygon with maxVertRad > pi/2 whose edge midpoint exceeds maxVertRad *)
        val widePolyVerts = Vector.fromList [
          AstroConst.vec3 (1.0, ~0.05, 0.1),
          AstroConst.vec3 (1.0,  0.0,  0.1),
          AstroConst.vec3 (1.0,  0.05, 0.1),
          AstroConst.vec3 (~0.5, 0.866, 0.1),
          AstroConst.vec3 (~0.5, ~0.866, 0.1)
        ]
        val widePolyPix = Healpix.queryPolygon (Healpix.Ring, Int64.fromInt 4) {
          vertices = widePolyVerts,
          inclusive = false
        }
        val midEdgePix = Healpix.vec2pix (Healpix.Ring, Int64.fromInt 4) (AstroConst.vec3 (~1.0, 0.0, 0.4))

        (* 4. Non-convex / collinear polygons rejected cleanly *)
        val collinearVerts = Vector.fromList [
          AstroConst.vec3 (1.0, 0.0, 0.0),
          AstroConst.vec3 (0.0, 1.0, 0.0),
          AstroConst.vec3 (~0.5, 0.8660254, 0.0)
        ]
        val nonConvexVerts = Vector.fromList [
          AstroConst.sphericalToUnit {lon = AstroConst.deg 0.0, lat = AstroConst.deg 0.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 20.0, lat = AstroConst.deg 0.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 10.0, lat = AstroConst.deg 5.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 20.0, lat = AstroConst.deg 20.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 0.0, lat = AstroConst.deg 20.0}
        ]

        (* 5. FITS readFitsMap with small BAD_DATA (-9999.0) in IMPLICIT and EXPLICIT (including vector cells) *)
        val ns1 = Int64.fromInt 1
        val vals12 = Vector.tabulate (12, fn i => if i = 3 then ~9999.0 else 2.725 + Real.fromInt i)
        val impSp : FitsTable.column_spec = {
          name = "TEMP", colType = FitsTable.ColFloat64, repeat = FitsTable.Fixed 1,
          tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE
        }
        val impTbl = FitsTable.fromColumns [{
          spec = impSp,
          cells = Vector.tabulate (12, fn i => FitsTable.Float64Cell (Vector.fromList [Vector.sub (vals12, i)]))
        }]
        val impHdr =
          Fits.setCard (
            Fits.setCard (
              Fits.setCard (
                Fits.setCard (
                  Fits.setCard (Fits.emptyHeader, "PIXTYPE", Fits.ValString "HEALPIX", NONE),
                  "ORDERING", Fits.ValString "RING", NONE),
                "NSIDE", Fits.ValInt 1, NONE),
              "INDXSCHM", Fits.ValString "IMPLICIT", NONE),
            "BAD_DATA", Fits.ValReal ~9999.0, NONE)
        val impMap = Healpix.readFitsMap (Fits.binTableHdu (SOME "HEALPIX", impHdr, impTbl))
        val impVec = #2 (List.hd (#columns impMap))

        (* EXPLICIT vector-cell table (repeat = 2) with small BAD_DATA *)
        val expPixSp : FitsTable.column_spec = {
          name = "PIXEL", colType = FitsTable.ColInt64, repeat = FitsTable.Fixed 2,
          tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE
        }
        val expValSp : FitsTable.column_spec = {
          name = "SIGNAL", colType = FitsTable.ColFloat64, repeat = FitsTable.Fixed 2,
          tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE
        }
        val expTbl = FitsTable.fromColumns [
          {spec = expPixSp, cells = Vector.fromList [FitsTable.Int64Cell (Vector.fromList [Int64.fromInt 1, Int64.fromInt 5])]},
          {spec = expValSp, cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [4.5, ~9999.0])]}
        ]
        val expHdr =
          Fits.setCard (
            Fits.setCard (
              Fits.setCard (
                Fits.setCard (
                  Fits.setCard (Fits.emptyHeader, "PIXTYPE", Fits.ValString "HEALPIX", NONE),
                  "ORDERING", Fits.ValString "NESTED", NONE),
                "NSIDE", Fits.ValInt 1, NONE),
              "INDXSCHM", Fits.ValString "EXPLICIT", NONE),
            "BAD_DATA", Fits.ValReal ~9999.0, NONE)
        val expMap = Healpix.readFitsMap (Fits.binTableHdu (SOME "HEALPIX", expHdr, expTbl))
        val expVec = #2 (List.hd (#columns expMap))

        (* Crafted OOM-bomb EXPLICIT HDU with NSIDE = 16384 and 0 rows *)
        val oomHdr =
          Fits.setCard (
            Fits.setCard (
              Fits.setCard (
                Fits.setCard (Fits.emptyHeader, "PIXTYPE", Fits.ValString "HEALPIX", NONE),
                "ORDERING", Fits.ValString "RING", NONE),
              "NSIDE", Fits.ValInt 16384, NONE),
            "INDXSCHM", Fits.ValString "EXPLICIT", NONE)
        val oomTbl = FitsTable.empty [expPixSp, expValSp]
        val oomHdu = Fits.binTableHdu (SOME "HEALPIX", oomHdr, oomTbl)
      in
        check ("wide queryDisc (effRad > pi) covers far hemisphere in Ring and Nested",
          Vector.exists (fn p => p = farRing) wideRing
          andalso Vector.exists (fn p => p = farNest) wideNest
          andalso Vector.length wideRing >= 44
          andalso Vector.length wideRing = Vector.length wideNest);
        check ("order 29 polar precision in getInterpWeights, queryDisc, queryStrip, boundaries",
          approx (1.0e~12, sumNorth, 1.0)
          andalso approx (1.0e~12, sumSouth, 1.0)
          andalso allNonNegNorth andalso allNonNegSouth
          andalso weightsVaryAtOrder29
          andalso Vector.length poleDisc > 0
          andalso Vector.length poleStrip >= 12
          andalso Vector.length bndMax = 4
          andalso Vector.all (fn v => Real.isFinite (#x v) andalso Real.isFinite (#y v) andalso Real.isFinite (#z v)) bndMax);
        check ("wide convex queryPolygon (boundRad > pi/2) includes far edge midpoint",
          Vector.exists (fn p => p = midEdgePix) widePolyPix);
        check ("readFitsMap preserves valid pixels when BAD_DATA is small (-9999.0) in IMPLICIT and vector EXPLICIT",
          approx (1.0e~9, Vector.sub (impVec, 0), 2.725)
          andalso approx (1.0e~9, Vector.sub (impVec, 11), 13.725)
          andalso Real.== (Vector.sub (impVec, 3), Healpix.unseen)
          andalso approx (1.0e~9, Vector.sub (expVec, 1), 4.5)
          andalso Real.== (Vector.sub (expVec, 5), Healpix.unseen)
          andalso Real.== (Vector.sub (expVec, 0), Healpix.unseen));
        Expect.raises ("queryPolygon rejects collinear vertices",
          isAstroErr AstroError.InvalidArgument,
          fn () => Healpix.queryPolygon (Healpix.Ring, Int64.fromInt 4) {vertices = collinearVerts, inclusive = false});
        Expect.raises ("queryPolygon rejects non-convex vertices",
          isAstroErr AstroError.InvalidArgument,
          fn () => Healpix.queryPolygon (Healpix.Ring, Int64.fromInt 4) {vertices = nonConvexVerts, inclusive = false});
        Expect.raises ("readFitsMap rejects huge NSIDE EXPLICIT OOM bomb",
          isAstroErr AstroError.LimitExceeded,
          fn () => Healpix.readFitsMap oomHdu);
        Expect.raises ("queryDisc rejects huge-area order-29 disc in O(1)",
          isAstroErr AstroError.LimitExceeded,
          fn () => Healpix.queryDisc (Healpix.Ring, nsMax) {
            center = AstroConst.vec3 (1.0, 0.0, 0.0), radiusRad = 0.5, inclusive = false
          });
        Expect.raises ("queryStrip rejects full-sky order-29 strip in O(1)",
          isAstroErr AstroError.LimitExceeded,
          fn () => Healpix.queryStrip (Healpix.Ring, nsMax) {theta1 = 0.0, theta2 = Math.pi, inclusive = false});
        Expect.raises ("boundaries rejects huge step without Overflow",
          isAstroErr AstroError.LimitExceeded,
          fn () => Healpix.boundaries (Healpix.Ring, ns1) {pix = 0w0, step = 100000000});
        Expect.raises ("almFromFn rejects huge lmax without Overflow",
          isAstroErr AstroError.LimitExceeded,
          fn () => Healpix.almFromFn {lmax = 100000000} (fn _ => Complex.zero));
        Expect.raises ("ang2pix rejects NaN theta",
          isAstroErr AstroError.InvalidArgument,
          fn () => Healpix.ang2pix (Healpix.Ring, ns1) {theta = 0.0 / 0.0, phi = 0.0})
      end
    end

  fun testHealpixSht () =
    let
      val nside = Int64.fromInt 16
      val lmax = 24
      val almIn = Healpix.almFromFn {lmax = lmax} (fn (l, m) =>
        if l = 0 andalso m = 0 then Complex.fromReal 1.5
        else if l = 2 andalso m = 1 then Complex.rect (0.6, ~0.4)
        else if l = 4 andalso m = 0 then Complex.fromReal 0.35
        else Complex.zero)
      val skyMap = Healpix.alm2map {nside = nside} almIn
      val almOut = Healpix.map2alm {nside = nside, lmax = lmax, iter = 3} skyMap
      val clIn = Healpix.alm2cl almIn
      val clOut = Healpix.alm2cl almOut
      val clCross = Healpix.alm2clCross (almIn, almOut)
      val clAna = Healpix.anafast {nside = nside, lmax = lmax, iter = 3} skyMap

      (* Parseval theorem on the sphere: integral f^2 dOmega ~ sum (2l+1) C_l *)
      val dOmega = Healpix.nsideToPixAreaSr nside
      val mapEnergy = Vector.foldl (fn (v, s) => s + v * v * dOmega) 0.0 skyMap
      val specEnergy =
        let
          fun sumL (l, acc) =
            if l > lmax then acc
            else sumL (l + 1, acc + Real.fromInt (2 * l + 1) * Vector.sub (clOut, l))
        in
          sumL (0, 0.0)
        end

      (* smoothAlm & smoothMap dampen high-l *)
      val smoothedMap = Healpix.smoothMap {
        nside = nside, lmax = lmax, fwhmRad = AstroConst.degToRad * 10.0, iter = 2
      } skyMap
      val clSmooth = Healpix.anafast {nside = nside, lmax = lmax, iter = 2} smoothedMap

      (* synfast *)
      val clSyn = Vector.tabulate (lmax + 1, fn l => if l >= 2 then 1.0 / Real.fromInt (l * (l + 1)) else 0.0)
      val (synMap, _) = Healpix.synfast {nside = nside, cl = clSyn, fwhmRadOpt = NONE} (Random.fromSeed 0w42)
    in
      check ("SHT alm2map -> map2alm recovers a_{l,m} and C_l",
        Healpix.almLmax almOut = lmax
        andalso approx (1.0e~4, #re (Healpix.almGet (almOut, 0, 0)), 1.5)
        andalso approx (1.0e~4, #re (Healpix.almGet (almOut, 2, 1)), 0.6)
        andalso approx (1.0e~4, #im (Healpix.almGet (almOut, 2, 1)), ~0.4)
        andalso approx (1.0e~4, Vector.sub (clOut, 2), Vector.sub (clIn, 2))
        andalso approx (1.0e~4, Vector.sub (clCross, 2), Vector.sub (clIn, 2))
        andalso approx (1.0e~6, Vector.sub (clAna, 4), Vector.sub (clOut, 4)));
      check ("SHT Parseval energy conservation on sphere",
        approxRel (1.0e~3, 1.0e~6, mapEnergy, specEnergy));
      check ("smoothMap reduces high-l power while preserving monopole",
        approx (1.0e~3, Vector.sub (clSmooth, 0), Vector.sub (clOut, 0))
        andalso Vector.sub (clSmooth, 4) < Vector.sub (clOut, 4));
      check ("synfast produces expected Npix finite map",
        Vector.length synMap = Word64.toInt (Healpix.nsideToNpix nside)
        andalso Vector.all Real.isFinite synMap);
      (* High-m near-pole scaling & upfront validation regressions *)
      let
        val nsHi = Int64.fromInt 32
        val lmaxHi = 64
        val almHi = Healpix.almFromFn {lmax = lmaxHi} (fn (l, m) =>
          if l = 60 andalso m = 55 then Complex.rect (0.8, ~0.3)
          else Complex.zero)
        val mapHi = Healpix.alm2map {nside = nsHi} almHi
        val recHi = Healpix.map2alm {nside = nsHi, lmax = lmaxHi, iter = 2} mapHi
        val cRec = Healpix.almGet (recHi, 60, 55)
      in
        check ("SHT high-m (l=60, m=55) round-trip preserves accuracy with power-of-2 scaling",
          Vector.all Real.isFinite mapHi
          andalso approx (1.0e~3, #re cRec, 0.8)
          andalso approx (1.0e~3, #im cRec, ~0.3));
        Expect.raises ("smoothMap rejects negative fwhmRad upfront",
          isAstroErr AstroError.InvalidArgument,
          fn () => Healpix.smoothMap {nside = nside, lmax = 4, fwhmRad = ~0.1, iter = 0} skyMap);
        Expect.raises ("synfast rejects NaN fwhmRad upfront",
          isAstroErr AstroError.InvalidArgument,
          fn () => Healpix.synfast {nside = nside, cl = clSyn, fwhmRadOpt = SOME (0.0 / 0.0)} (Random.fromSeed 0w1));
        Expect.raises ("synfast rejects huge nside upfront",
          isAstroErr AstroError.LimitExceeded,
          fn () => Healpix.synfast {nside = Healpix.orderToNside 29, cl = Vector.fromList [1.0], fwhmRadOpt = NONE} (Random.fromSeed 0w1))
      end
    end

  (* ---- AstroMoc ---- *)

  fun testAstroMoc () =
    let
      val cone1 = AstroMoc.smocFromCone {
        order = 5,
        lon = AstroConst.deg 120.0,
        lat = AstroConst.deg 30.0,
        radius = AstroConst.deg 5.0
      }
      val cone2 = AstroMoc.smocFromCone {
        order = 5,
        lon = AstroConst.deg 124.0,
        lat = AstroConst.deg 30.0,
        radius = AstroConst.deg 5.0
      }
      val poly = AstroMoc.smocFromPolygon {
        order = 4,
        vertices = Vector.fromList [
          AstroConst.sphericalToUnit {lon = AstroConst.deg 10.0, lat = AstroConst.deg 10.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 25.0, lat = AstroConst.deg 10.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 18.0, lat = AstroConst.deg 22.0}
        ]
      }
      val u = AstroMoc.smocUnion (cone1, cone2)
      val i = AstroMoc.smocIntersection (cone1, cone2)
      val d = AstroMoc.smocDifference (cone1, cone2)
      val sym = AstroMoc.smocSymmetricDiff (cone1, cone2)
      val comp = AstroMoc.smocComplement cone1
      val degM = AstroMoc.smocDegrade (3, cone1)

      (* ASCII, JSON, FITS codecs *)
      val asciiStr = AstroMoc.smocToAscii cone1
      val backAscii = AstroMoc.smocFromAscii AstroLimits.default asciiStr
      val jsonVal = AstroIo.smocToJson cone1
      val backJson = AstroIo.smocFromJson AstroLimits.default jsonVal
      val fitsHdu = AstroIo.smocToFits cone1
      val backFits = AstroIo.smocFromFits fitsHdu

      (* TMOC & STMOC *)
      val t0 = AstroTime.fromIsoUtc "2024-01-01T00:00:00.000"
      val t1 = AstroTime.fromIsoUtc "2024-01-02T00:00:00.000"
      val t2 = AstroTime.fromIsoUtc "2024-01-03T00:00:00.000"
      val tMid = AstroTime.fromIsoUtc "2024-01-01T12:00:00.000"
      val tm1 = AstroMoc.tmocFromIntervals {order = 35, intervals = [(t0, t1)]}
      val tm2 = AstroMoc.tmocFromIntervals {order = 35, intervals = [(t1, t2)]}
      val tmU = AstroMoc.tmocUnion (tm1, tm2)
      val tmI = AstroMoc.tmocIntersection (tm1, tm2)
      val tmD = AstroMoc.tmocDifference (tmU, tm2)
      val tmAsc = AstroMoc.tmocToAscii tm1
      val tmBack = AstroMoc.tmocFromAscii AstroLimits.default tmAsc

      val st1 = AstroMoc.stmocFromPairs [(tm1, cone1)]
      val st2 = AstroMoc.stmocFromPairs [(tm2, cone2)]
      val stU = AstroMoc.stmocUnion (st1, st2)
      val stI = AstroMoc.stmocIntersection (st1, st1)
      val qSpace = AstroMoc.stmocQuerySpace (stU, tMid)
      val qTime = AstroMoc.stmocQueryTime (stU, {lon = AstroConst.deg 120.0, lat = AstroConst.deg 30.0})
    in
      check ("SMOC containment and algebra",
        AstroMoc.smocContains (cone1, {lon = AstroConst.deg 120.0, lat = AstroConst.deg 30.0})
        andalso AstroMoc.smocContains (i, {lon = AstroConst.deg 122.0, lat = AstroConst.deg 30.0})
        andalso not (AstroMoc.smocContains (d, {lon = AstroConst.deg 122.0, lat = AstroConst.deg 30.0}))
        andalso approx (1.0e~12,
          AstroMoc.smocSkyFraction u,
          AstroMoc.smocSkyFraction cone1 + AstroMoc.smocSkyFraction cone2 - AstroMoc.smocSkyFraction i)
        andalso approx (1.0e~12,
          AstroMoc.smocSkyFraction sym,
          AstroMoc.smocSkyFraction u - AstroMoc.smocSkyFraction i)
        andalso approx (1.0e~12, AstroMoc.smocSkyFraction cone1 + AstroMoc.smocSkyFraction comp, 1.0)
        andalso AstroMoc.smocMaxOrder degM <= 3
        andalso AstroMoc.smocSkyFraction degM >= AstroMoc.smocSkyFraction cone1
        andalso AstroMoc.smocContains (poly, {lon = AstroConst.deg 18.0, lat = AstroConst.deg 14.0}));
      check ("SMOC ASCII, JSON, and FITS codecs lossless",
        AstroMoc.smocToUniqs backAscii = AstroMoc.smocToUniqs cone1
        andalso AstroMoc.smocToUniqs backJson = AstroMoc.smocToUniqs cone1
        andalso AstroMoc.smocToUniqs backFits = AstroMoc.smocToUniqs cone1);
      check ("TMOC and STMOC algebra & ASCII round-trip",
        AstroMoc.tmocContains (tm1, tMid)
        andalso AstroMoc.tmocContains (tmU, tMid)
        andalso AstroMoc.tmocContains (tmD, tMid)
        andalso not (AstroMoc.tmocContains (tmI, tMid))
        andalso AstroMoc.tmocContains (tmBack, tMid)
        andalso AstroMoc.smocContains (qSpace, {lon = AstroConst.deg 120.0, lat = AstroConst.deg 30.0})
        andalso AstroMoc.tmocContains (qTime, tMid)
        andalso AstroMoc.smocContains (AstroMoc.stmocQuerySpace (stI, tMid),
          {lon = AstroConst.deg 120.0, lat = AstroConst.deg 30.0}));
      (* Audit regressions: wide cone effRad > pi, cone lat validation, ASCII maxFileBytes & huge int DoS, extreme TMOC JD *)
      let
        val wideCone = AstroMoc.smocFromCone {
          order = 1,
          lon = AstroConst.deg 0.0,
          lat = AstroConst.deg 0.0,
          radius = AstroConst.deg 150.0
        }
        val tightBytesLim : AstroLimits.t = {
          maxFileBytes = IntInf.fromInt 16,
          maxHeaderCards = #maxHeaderCards AstroLimits.default,
          maxHdus = #maxHdus AstroLimits.default,
          maxAxes = #maxAxes AstroLimits.default,
          maxElements = #maxElements AstroLimits.default,
          maxHeapBytes = #maxHeapBytes AstroLimits.default,
          maxTileBytes = #maxTileBytes AstroLimits.default,
          maxTableRows = #maxTableRows AstroLimits.default,
          maxTableCols = #maxTableCols AstroLimits.default,
          maxSpkSegments = #maxSpkSegments AstroLimits.default,
          maxMocRanges = #maxMocRanges AstroLimits.default,
          maxSources = #maxSources AstroLimits.default,
          maxXmlDepth = #maxXmlDepth AstroLimits.default
        }
        val hugeDigits = "29/0-" ^ CharVector.tabulate (100, fn _ => #"9")
      in
        check ("wide smocFromCone (effRad > pi) covers far hemisphere without cosine wrap",
          AstroMoc.smocContains (wideCone, {lon = AstroConst.deg 145.0, lat = AstroConst.deg 0.0})
          andalso AstroMoc.smocSkyFraction wideCone >= 0.93);
        Expect.raises ("smocFromCone rejects lat > 90 deg",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroMoc.smocFromCone {
            order = 2, lon = AstroConst.deg 0.0, lat = AstroConst.deg 95.0, radius = AstroConst.deg 5.0
          });
        Expect.raises ("smocFromAscii enforces maxFileBytes",
          isAstroErr AstroError.LimitExceeded,
          fn () => AstroMoc.smocFromAscii tightBytesLim "0/0 1 2 3 4 5 6 7 8 9 10 11");
        Expect.raises ("tmocFromAscii enforces maxFileBytes",
          isAstroErr AstroError.LimitExceeded,
          fn () => AstroMoc.tmocFromAscii tightBytesLim "t10/0 1 2 3 4 5 6 7 8 9");
        Expect.raises ("smocFromAscii rejects 100-digit integer token without bignum DoS",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroMoc.smocFromAscii AstroLimits.default hugeDigits);
        Expect.raises ("tmocContains rejects extreme JD 1e308 with OutOfRange (never Overflow)",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroMoc.tmocContains (tm1, AstroTime.fromJd (AstroTime.TCB, 1.0e308)))
      end
    end

  fun propMocBooleanRing () =
    let
      val gen = Gen.triple (Gen.intRange (0, 11), Gen.intRange (0, 11), Gen.intRange (0, 11))
      fun show (a, b, c) =
        "a=" ^ Int.toString a ^ " b=" ^ Int.toString b ^ " c=" ^ Int.toString c
      fun cellMoc k =
        AstroMoc.smocFromCells {
          maxOrder = 2,
          cells = Vector.fromList [(1, Word64.fromInt k), (1, Word64.fromInt ((k + 5) mod 48))]
        }
      fun mocEq (x, y) = AstroMoc.smocToUniqs x = AstroMoc.smocToUniqs y
    in
      runProp ("astromoc-boolean-ring", 80,
        Prop.forAllGen (gen, show) (fn (a, b, c) =>
          let
            val ma = cellMoc a
            val mb = cellMoc b
            val mc = cellMoc c
            val distL = AstroMoc.smocIntersection (ma, AstroMoc.smocUnion (mb, mc))
            val distR = AstroMoc.smocUnion (
              AstroMoc.smocIntersection (ma, mb),
              AstroMoc.smocIntersection (ma, mc))
            val deMorganL = AstroMoc.smocComplement (AstroMoc.smocUnion (ma, mb))
            val deMorganR = AstroMoc.smocIntersection (
              AstroMoc.smocComplement ma,
              AstroMoc.smocComplement mb)
            val xorSelf = AstroMoc.smocSymmetricDiff (ma, ma)
          in
            Prop.holds (
              mocEq (distL, distR)
              andalso mocEq (deMorganL, deMorganR)
              andalso mocEq (xorSelf, AstroMoc.emptySmoc)
              andalso mocEq (AstroMoc.smocComplement (AstroMoc.smocComplement ma), ma)
            )
          end))
    end

  (* ---- AstroCosmo ---- *)

  fun testAstroCosmo () =
    let
      val p18 = AstroCosmo.planck18
      val p15 = AstroCosmo.planck15
      val w9 = AstroCosmo.wmap9
      val w7 = AstroCosmo.wmap7
      val flat = AstroCosmo.flatLambdaCdm {h0 = 70.0, omegaM0 = 0.3, tCmb0K = 2.7255}
      val curved = AstroCosmo.make {
        name = "OpenLCDM",
        h0 = 70.0,
        omegaM0 = 0.3,
        omegaDe0 = 0.5,
        omegaB0 = SOME 0.045,
        tCmb0K = 2.7255,
        nEff = 3.046,
        mNuEv = [],
        darkEnergy = AstroCosmo.Lambda
      }
      val w0wa = AstroCosmo.make {
        name = "w0wa",
        h0 = 68.0,
        omegaM0 = 0.31,
        omegaDe0 = 0.69,
        omegaB0 = NONE,
        tCmb0K = 0.0,
        nEff = 0.0,
        mNuEv = [],
        darkEnergy = AstroCosmo.ChevallierPolarskiLinder {w0 = ~0.95, wa = ~0.2}
      }

      val z = 1.0
      val dc = AstroCosmo.comovingDistanceMpc p18 z
      val dm = AstroCosmo.comovingTransverseDistanceMpc p18 z
      val da = AstroCosmo.angularDiameterDistanceMpc p18 z
      val dl = AstroCosmo.luminosityDistanceMpc p18 z
      val da12 = AstroCosmo.angularDiameterDistanceZ1Z2Mpc p18 (0.5, 1.5)
      val age0 = AstroCosmo.ageGyr p18 0.0
      val age1 = AstroCosmo.ageGyr p18 1.0
      val lb1 = AstroCosmo.lookbackTimeGyr p18 1.0
      val mu1 = AstroCosmo.distanceModulus p18 1.0
      val vc = AstroCosmo.comovingVolumeMpc3 p18 1.0
      val dvc = AstroCosmo.differentialComovingVolumeMpc3Sr p18 1.0
      val kpcAm = AstroCosmo.kpcProperPerArcmin p18 1.0
      val asKpc = AstroCosmo.arcsecPerKpcProper p18 1.0
      val zBack = AstroCosmo.zAtValue {
        func = AstroCosmo.luminosityDistanceMpc p18,
        target = dl,
        zMin = 0.01,
        zMax = 5.0,
        tol = 1.0e~8
      }
    in
      check ("Planck18 presets & flatness",
        approx (1.0e~3, AstroCosmo.omegaK0 p18, 0.0)
        andalso approx (1.0e~3, AstroCosmo.omegaK0 flat, 0.0)
        andalso AstroCosmo.omegaK0 curved > 0.15
        andalso #h0 (AstroCosmo.paramsOf p15) > 67.0
        andalso #h0 (AstroCosmo.paramsOf w9) > 69.0
        andalso #h0 (AstroCosmo.paramsOf w7) > 70.0
        andalso approx (1.0e~12, AstroCosmo.efunc p18 0.0, 1.0)
        andalso AstroCosmo.hubbleZ w0wa 1.0 > 68.0);
      check ("Etherington reciprocity D_L = (1+z)^2 D_A & age = age(z)+lookback(z)",
        approx (1.0e~9, dc, dm)
        andalso approxRel (1.0e~12, 0.0, dl, (1.0 + z) * (1.0 + z) * da)
        andalso approx (1.0e~6, age0, age1 + lb1)
        andalso age0 > 13.5 andalso age0 < 14.0
        andalso da12 > 0.0 andalso mu1 > 43.0 andalso mu1 < 45.0
        andalso vc > 0.0 andalso dvc > 0.0
        andalso approx (1.0e~9, kpcAm * asKpc, 60.0));
      check ("curved & w0wa distances positive and zAtValue recovers z=1.0",
        AstroCosmo.luminosityDistanceMpc curved 1.0 > 0.0
        andalso AstroCosmo.comovingDistanceMpc w0wa 1.0 > 0.0
        andalso approx (1.0e~7, zBack, 1.0));
      (* Audit regressions: stiff w0=0.5, phantom w0=-1.5, and positive-wa CPL models as s -> 0 *)
      let
        fun mkDe (nm, tcmb, neff, de) = AstroCosmo.make {
          name = nm, h0 = 70.0, omegaM0 = 0.3, omegaDe0 = 0.7, omegaB0 = NONE,
          tCmb0K = tcmb, nEff = neff, mNuEv = [], darkEnergy = de
        }
        val stiffRad = mkDe ("stiffRad", 2.7255, 3.046, AstroCosmo.ConstantW 0.5)
        val stiffNoRad = mkDe ("stiffNoRad", 0.0, 0.0, AstroCosmo.ConstantW 0.5)
        val phantRad = mkDe ("phantRad", 2.7255, 3.046, AstroCosmo.ConstantW ~1.5)
        val cplPosWa = mkDe ("cplPosWa", 2.7255, 3.046, AstroCosmo.ChevallierPolarskiLinder {w0 = ~0.8, wa = 1.5})
        val cplNoRad = mkDe ("cplNoRad", 0.0, 0.0, AstroCosmo.ChevallierPolarskiLinder {w0 = ~0.8, wa = 1.5})
      in
        check ("stiff/phantom/CPL ageGyr and high-z comovingDistanceMpc match scipy oracle (no s->0 NaN)",
          approx (1.0e~4, AstroCosmo.ageGyr stiffRad 0.0, 6.63838318)
          andalso approx (1.0e~2, AstroCosmo.comovingDistanceMpc stiffRad 20.0, 3671.151707)
          andalso approx (1.0e~4, AstroCosmo.ageGyr stiffNoRad 0.0, 6.63850163)
          andalso approx (1.0e~4, AstroCosmo.ageGyr phantRad 0.0, 14.26792365)
          andalso approx (1.0e~2, AstroCosmo.comovingDistanceMpc phantRad 20.0, 11167.120874)
          andalso approx (1.0e~4, AstroCosmo.ageGyr cplPosWa 0.0, 10.65750937)
          andalso approx (1.0e~2, AstroCosmo.comovingDistanceMpc cplPosWa 20.0, 7176.276799)
          andalso approx (1.0e~4, AstroCosmo.ageGyr cplNoRad 0.0, 10.65842704))
      end
    end

  (* ---- AstroSpec ---- *)

  fun testAstroSpec () =
    let
      val jy0 = AstroSpec.abMagToJy 0.0
      val abBack = AstroSpec.jyToAbMag jy0
      val fl0 = AstroSpec.stMagToFlam 0.0
      val stBack = AstroSpec.flamToStMag fl0
      val flam5000 = AstroSpec.fnuToFlam {fnuCgs = 3.631e~20, wavelengthAngstrom = 5000.0}
      val fnuBack = AstroSpec.flamToFnu {flamCgs = flam5000, wavelengthAngstrom = 5000.0}
      val lupton = AstroSpec.luptonAsinhMag {flux = 0.0, f0 = 1.0, softeningB = 1.0e~10}
      val absM = AstroSpec.absoluteMag {apparentMag = 5.0, distancePc = 100.0}

      val temp = 5778.0
      val lamPeak = AstroSpec.wienPeakWavelengthM temp
      val sbFlux = AstroSpec.stefanBoltzmannFlux temp
      val bLam = AstroSpec.planckBlambda {tempK = temp, wavelengthM = lamPeak}
      val bNu = AstroSpec.planckBnu {tempK = temp, freqHz = AstroConst.c / lamPeak}

      val lamVac = 5000.0
      val airM = AstroSpec.vacToAir (AstroSpec.Morton2000, lamVac)
      val vacMBack = AstroSpec.airToVac (AstroSpec.Morton2000, airM)
      val airC = AstroSpec.vacToAir (AstroSpec.Ciddor1996, lamVac)
      val vacCBack = AstroSpec.airToVac (AstroSpec.Ciddor1996, airC)

      val zTest = 0.5
      val vOpt = AstroSpec.redshiftToVelocity (AstroSpec.DopplerOptical, zTest)
      val vRad = AstroSpec.redshiftToVelocity (AstroSpec.DopplerRadio, zTest)
      val vRel = AstroSpec.redshiftToVelocity (AstroSpec.DopplerRelativistic, zTest)
      val zBackRel = AstroSpec.velocityToRedshift (AstroSpec.DopplerRelativistic, vRel)

      (* Barycentric RV & BJD corrections *)
      val loc = AstroFrame.makeLocation {lonDeg = ~70.7366, latDeg = ~30.2407, heightM = 2737.0}
      val obsCtx : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2024-04-08T18:00:00.000",
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val eclTarget = AstroFrame.icrsDeg (180.0, 0.0)
      val rvBary = AstroEphem.barycentricVelCorr AstroEphem.BuiltInEpv00 obsCtx eclTarget
      val rvHelio = AstroEphem.heliocentricVelCorr AstroEphem.BuiltInEpv00 obsCtx eclTarget
      val tBjd = AstroEphem.barycentricTimeCorr AstroEphem.BuiltInEpv00 obsCtx eclTarget

      (* Airmass & extinction laws *)
      val altZ = AstroConst.deg 90.0
      val alt30 = AstroConst.deg 30.0
      val laws = [
        AstroSpec.Ccm89 {rv = 3.1},
        AstroSpec.ODonnell94 {rv = 3.1},
        AstroSpec.Fitzpatrick99 {rv = 3.1},
        AstroSpec.Calzetti00 {rv = 4.05}
      ]
      val extOk =
        List.all (fn law =>
          let
            val aV = AstroSpec.extinctionAv (law, 1.0, 5500.0)
            val aUV = AstroSpec.extinctionAv (law, 1.0, 2500.0)
            val aIR = AstroSpec.extinctionAv (law, 1.0, 22000.0)
            val dered = AstroSpec.dereddenFlux (law, 0.3, 5500.0, 1.0)
          in
            approx (0.15, aV, 1.0)
            andalso aUV > aV andalso aV > aIR andalso aIR > 0.0
            andalso dered > 1.0
          end) laws
    in
      check ("AB/ST/Fnu/Flam/Lupton/AbsMag conversions",
        approx (1.0e~9, jy0, 3631.0)
        andalso approx (1.0e~12, abBack, 0.0)
        andalso approx (1.0e~12, stBack, 0.0)
        andalso approxRel (1.0e~12, 0.0, fnuBack, 3.631e~20)
        andalso Real.isFinite lupton andalso lupton > 20.0
        andalso approx (1.0e~12, absM, 0.0));
      check ("Planck blackbody, Wien peak, Stefan-Boltzmann",
        approx (1.0e~9, lamPeak, 2.897771955e~3 / temp)
        andalso sbFlux > 6.3e7 andalso sbFlux < 6.4e7
        andalso bLam > 0.0 andalso bNu > 0.0);
      check ("Morton2000 and Ciddor1996 air-vac round-trip",
        airM < lamVac andalso approx (1.0e~9, vacMBack, lamVac)
        andalso airC < lamVac andalso approx (1.0e~9, vacCBack, lamVac));
      check ("Doppler optical/radio/relativistic",
        vOpt > vRel andalso vRel > vRad
        andalso approx (1.0e~12, zBackRel, zTest));
      check ("Barycentric/heliocentric RV & BJD time corr bounded",
        Real.abs rvBary <= 31000.0 andalso Real.abs rvHelio <= 31000.0
        andalso Real.abs tBjd <= 510.0);
      check ("Airmass at zenith=1 and at 30deg ~2",
        approx (1.0e~3, AstroSpec.airmass (AstroSpec.KastenYoung1989, altZ), 1.0)
        andalso approx (1.0e~12, AstroSpec.airmass (AstroSpec.PlaneParallel, alt30), 2.0)
        andalso approx (0.05, AstroSpec.airmass (AstroSpec.Pickering2002, alt30), 2.0)
        andalso approx (0.05, AstroSpec.airmass (AstroSpec.Young1994, alt30), 2.0));
      check ("CCM89, OD94, F99, Calzetti00 dust laws monotonic UV > V > IR", extOk);
      (* Audit regressions: Planck Rayleigh-Jeans & tiny-T underflow, NaN state vector validation, deredden overflow *)
      let
        val bNuRj = AstroSpec.planckBnu {tempK = 1.0e300, freqHz = 1.0e~100}
        val bNuRjExpected = (2.0 * AstroConst.kBoltzmann * 1.0e300 * 1.0e~200) / (AstroConst.c * AstroConst.c)
        val bLamRj = AstroSpec.planckBlambda {tempK = 1.0e300, wavelengthM = 1.0e50}
        val bLamRjExpected = (2.0 * AstroConst.c * AstroConst.kBoltzmann * 1.0e300) / 1.0e200
        val bNuTinyT = AstroSpec.planckBnu {tempK = 1.0e~300, freqHz = 1.0e~290}
        val nanVec = AstroConst.vec3 (0.0 / 0.0, 0.0, 0.0)
        val zeroVec = AstroConst.vec3 (0.0, 0.0, 0.0)
      in
        check ("planckBnu and planckBlambda exact in extreme Rayleigh-Jeans and tiny-T regimes",
          approxRel (1.0e~12, 0.0, bNuRj, bNuRjExpected)
          andalso approxRel (1.0e~12, 0.0, bLamRj, bLamRjExpected)
          andalso Real.isFinite bNuTinyT andalso bNuTinyT >= 0.0);
        Expect.raises ("barycentricVelCorrFromState rejects NaN state vector",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroSpec.barycentricVelCorrFromState {
            earthBaryState = {posKm = zeroVec, velKmS = nanVec}
          } obsCtx eclTarget);
        Expect.raises ("barycentricTimeCorrFromState rejects NaN sunBaryPosKm",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroSpec.barycentricTimeCorrFromState {
            earthBaryPosKm = zeroVec, sunBaryPosKm = nanVec
          } obsCtx eclTarget);
        Expect.raises ("dereddenFlux huge ebv product overflow raises OutOfRange",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroSpec.dereddenFlux (AstroSpec.Ccm89 {rv = 3.1}, 100.0, 5500.0, 1.0e250))
      end
    end

  val tests =
    Test.describe "astro/healpix_moc_cosmo_spec"
      [Test.it "healpix-geometry-and-fits" (fn () => wrapDiag testHealpixGeometryAndFits),
       Test.it "healpix-sht-parseval" (fn () => wrapDiag testHealpixSht),
       Test.it "astro-moc" (fn () => wrapDiag testAstroMoc),
       Test.it "prop-moc-boolean-ring" propMocBooleanRing,
       Test.it "astro-cosmo" (fn () => wrapDiag testAstroCosmo),
       Test.it "astro-spec" (fn () => wrapDiag testAstroSpec)]
end

structure AstroHealpixMocCosmoSpecTestsMain =
  Main (struct val name = "astro/healpix_moc_cosmo_spec" val tests = AstroHealpixMocCosmoSpecTests.tests end)
val () = AstroHealpixMocCosmoSpecTestsMain.main ()
