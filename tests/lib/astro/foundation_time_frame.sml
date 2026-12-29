(* libraries: test/unit test/property calendar io astro astro/io *)
(* Unit and QuickCheck property tests for AstroError, AstroConst, AstroTime,
   and AstroFrame. *)
structure AstroFoundationTimeFrameTests =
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

  fun isAstroErr expectedCode (AstroError.Error {code, ...}) = (code = expectedCode)
    | isAstroErr _ _ = false

  fun angSepDeg (ra1Deg, dec1Deg, ra2Deg, dec2Deg) =
    let
      val c1 = AstroFrame.icrsDeg (ra1Deg, dec1Deg)
      val c2 = AstroFrame.icrsDeg (ra2Deg, dec2Deg)
    in
      AstroConst.toDeg (AstroFrame.separation (c1, c2))
    end

  (* ---- AstroError ---- *)

  fun testAstroError () =
    let
      val def = AstroLimits.default
      val str = AstroLimits.strict
      val () = AstroLimits.validate def
      val () = AstroLimits.validate str
      val () = AstroLimits.validate AstroLimits.unlimited
      val bad : AstroLimits.t = {
        maxFileBytes = #maxFileBytes def,
        maxHeaderCards = 0,
        maxHdus = #maxHdus def,
        maxAxes = #maxAxes def,
        maxElements = #maxElements def,
        maxHeapBytes = #maxHeapBytes def,
        maxTileBytes = #maxTileBytes def,
        maxTableRows = #maxTableRows def,
        maxTableCols = #maxTableCols def,
        maxSpkSegments = #maxSpkSegments def,
        maxMocRanges = #maxMocRanges def,
        maxSources = #maxSources def,
        maxXmlDepth = #maxXmlDepth def
      }
      val badBytes : AstroLimits.t = {
        maxFileBytes = IntInf.fromInt ~1,
        maxHeaderCards = #maxHeaderCards def,
        maxHdus = #maxHdus def,
        maxAxes = #maxAxes def,
        maxElements = #maxElements def,
        maxHeapBytes = #maxHeapBytes def,
        maxTileBytes = #maxTileBytes def,
        maxSources = #maxSources def,
        maxTableRows = #maxTableRows def,
        maxTableCols = #maxTableCols def,
        maxSpkSegments = #maxSpkSegments def,
        maxMocRanges = #maxMocRanges def,
        maxXmlDepth = #maxXmlDepth def
      }
      val codes = [
        AstroError.InvalidArgument,
        AstroError.OutOfRange,
        AstroError.SingularTransform,
        AstroError.ConvergenceFailure,
        AstroError.FormatError,
        AstroError.ChecksumMismatch,
        AstroError.LimitExceeded,
        AstroError.UnsupportedFeature,
        AstroError.MissingData,
        AstroError.IoError,
        AstroError.SolveFailure
      ]
      val names = List.map AstroError.codeToString codes
      val fmt = AstroError.format {
        code = AstroError.FormatError,
        context = "Fits.read",
        message = "bad card"
      }
      val () = AstroRepl.installPrinters ()
      val savedOpts = AstroRepl.getPrintOptions ()
      val () = AstroRepl.setPrintOptions {ascii = true, maxItems = 8, precision = 2}
      fun renderP p =
        let val buf = ref []
        in Compiler.prettyPrint (fn s => buf := s :: (!buf), 80) p;
           String.concat (List.rev (!buf))
        end
      val angStr = renderP (AstroRepl.prettyAngle 2 () (AstroConst.deg 45.0))
      val tmStr = renderP (AstroRepl.prettyTime 2 () AstroTime.j2000TT)
      val wcsStr = renderP (AstroRepl.prettyWcs 2 () (Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (100.0, 100.0),
        crvalDeg = (180.0, 0.0),
        cdMatrix = ((~1.0/3600.0, 0.0), (0.0, 1.0/3600.0)),
        distortion = Wcs.NoDistortion
      }))
      val smocStr = renderP (AstroRepl.prettySmoc 2 () AstroMoc.emptySmoc)
      val cosmoStr = renderP (AstroRepl.prettyCosmo 2 () AstroCosmo.planck18)
      val () = AstroRepl.setPrintOptions savedOpts
    in
      check ("strictLimits tighter than defaultLimits",
        #maxFileBytes str < #maxFileBytes def
        andalso #maxElements str < #maxElements def
        andalso #maxTableRows str < #maxTableRows def);
      check ("unlimited exceeds default",
        #maxFileBytes AstroLimits.unlimited > #maxFileBytes def);
      check ("all 11 error codes non-empty distinct strings",
        List.all (fn s => String.size s > 0) names
        andalso List.length names = 11);
      check ("format includes code, context, message",
        String.isSubstring (AstroError.codeToString AstroError.FormatError) fmt
        andalso String.isSubstring "Fits.read" fmt
        andalso String.isSubstring "bad card" fmt);
      Expect.raises ("AstroError.fail raises Error",
        isAstroErr AstroError.MissingData,
        fn () => AstroError.fail (AstroError.MissingData, "absent"));
      Expect.raises ("validateLimits rejects zero maxHeaderCards",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroLimits.validate bad);
      Expect.raises ("validateLimits rejects negative maxFileBytes",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroLimits.validate badBytes);
      check ("AstroRepl printers format core opaque types",
        String.isSubstring "45.00 deg" angStr
        andalso String.isSubstring "AstroTime(" tmStr
        andalso String.isSubstring "Wcs(" wcsStr
        andalso String.isSubstring "SMOC(" smocStr
        andalso String.isSubstring "Cosmo(" cosmoStr
        andalso #ascii (AstroRepl.getPrintOptions ()) = false)
    end

  (* ---- AstroConst ---- *)

  fun testAstroConst () =
    let
      val a1 = AstroConst.deg 45.0
      val a2 = AstroConst.hours 3.0
      val dmsColon = AstroConst.parseDms "+12:34:56.78"
      val dmsNeg = AstroConst.parseDms "-12d34m56.78s"
      val dmsSpace = AstroConst.parseDms "-12 34 56.78"
      val dmsDec = AstroConst.parseDms "12.58243888888889"
      val hmsColon = AstroConst.parseHms "12:34:56.789"
      val hmsLet = AstroConst.parseHms "12h34m56.789s"
      val hmsSpace = AstroConst.parseHms "12 34 56.789"
      val hmsDec = AstroConst.parseHms "12.58244138888889"

      val rolloverDms = AstroConst.fromDms {negative = false, units = 10, minutes = 59, seconds = 59.99}
      val rolloverHms = AstroConst.fromHms {negative = false, units = 23, minutes = 59, seconds = 59.99}
      val sRoll = AstroConst.formatDms {precision = 1, sep = ":", alwaysSign = true} rolloverDms
      val sHmsRoll = AstroConst.formatHms {precision = 1, sep = ":"} rolloverHms

      val iauName = AstroConst.formatIauDesignation {
        prefix = "",
        ra = AstroConst.parseHms "12:34:56.789",
        dec = AstroConst.parseDms "-01:23:45.67"
      }
      val iauPrefixed = AstroConst.formatIauDesignation {
        prefix = "SDSS",
        ra = AstroConst.parseHms "12:34:56.789",
        dec = AstroConst.parseDms "-01:23:45.67"
      }

      val v = AstroConst.vec3 (3.0, 4.0, 12.0)
      val (u, len) = AstroConst.vecUnit v
      val sph = AstroConst.sphericalToUnit {lon = AstroConst.deg 120.0, lat = AstroConst.deg ~35.0}
      val backSph = AstroConst.unitToSpherical sph

      val rx = AstroConst.mat3RotX (AstroConst.deg 25.0)
      val ry = AstroConst.mat3RotY (AstroConst.deg ~40.0)
      val rz = AstroConst.mat3RotZ (AstroConst.deg 110.0)
      val r = AstroConst.mat3Mul (rz, AstroConst.mat3Mul (ry, rx))
      val rrt = AstroConst.mat3Mul (r, AstroConst.mat3Transpose r)
      val pv : AstroConst.pv3 = {
        pos = AstroConst.vec3 (1.0, ~2.0, 3.0),
        vel = AstroConst.vec3 (0.1, 0.2, ~0.3)
      }
      val pvRot = AstroConst.mat3ApplyPv (r, pv)
      val pvBack = AstroConst.mat3ApplyPv (AstroConst.mat3Transpose r, pvRot)
    in
      check ("pi and twoPi", approx (1.0e~15, AstroConst.twoPi, 2.0 * AstroConst.pi));
      check ("degToRad * radToDeg = 1", approx (1.0e~15, AstroConst.degToRad * AstroConst.radToDeg, 1.0));
      check ("arcsecToRad * radToArcsec = 1", approx (1.0e~15, AstroConst.arcsecToRad * AstroConst.radToArcsec, 1.0));
      check ("masToRad", approx (1.0e~18, AstroConst.masToRad * 1000.0, AstroConst.arcsecToRad));
      check ("SI / IAU constants",
        Real.== (AstroConst.c, 299792458.0)
        andalso Real.== (AstroConst.auMeters, 149597870700.0)
        andalso approxRel (1.0e~14, 0.0, AstroConst.pcMeters, (648000.0 / AstroConst.pi) * AstroConst.auMeters)
        andalso approxRel (1.0e~14, 0.0, AstroConst.lyMeters, AstroConst.c * 365.25 * 86400.0)
        andalso AstroConst.gmSun > 1.3e20
        andalso AstroConst.gmEarth > 3.9e14
        andalso Real.== (AstroConst.j2000Jd, 2451545.0));
      check ("angle conversions 45 deg = 3 hr",
        approx (1.0e~14, AstroConst.toRad a1, AstroConst.toRad a2)
        andalso approx (1.0e~12, AstroConst.toArcsec a1, 45.0 * 3600.0)
        andalso approx (1.0e~9, AstroConst.toMas a1, 45.0 * 3600000.0)
        andalso approx (1.0e~14, AstroConst.toHours a1, 3.0));
      check ("arcmin/arcsec/mas constructors",
        approx (1.0e~12, AstroConst.toArcsec (AstroConst.arcmin 2.0), 120.0)
        andalso approx (1.0e~11, AstroConst.toMas (AstroConst.arcsec 1.5), 1500.0)
        andalso approx (1.0e~14, AstroConst.toDeg (AstroConst.mas 3600000.0), 1.0));
      check ("DMS parsing variants match",
        approx (1.0e~12, AstroConst.toDeg dmsColon, 12.58243888888889)
        andalso approx (1.0e~12, AstroConst.toDeg dmsNeg, ~12.58243888888889)
        andalso approx (1.0e~12, AstroConst.toDeg dmsSpace, ~12.58243888888889)
        andalso approx (1.0e~12, AstroConst.toDeg dmsDec, 12.58243888888889));
      check ("HMS parsing variants match",
        approx (1.0e~12, AstroConst.toHours hmsColon, 12.58244138888889)
        andalso approx (1.0e~12, AstroConst.toHours hmsLet, 12.58244138888889)
        andalso approx (1.0e~12, AstroConst.toHours hmsSpace, 12.58244138888889)
        andalso approx (1.0e~12, AstroConst.toHours hmsDec, 12.58244138888889));
      check ("DMS/HMS rollover formatting",
        String.isPrefix "+11:00:00" sRoll
        andalso String.isPrefix "00:00:00" sHmsRoll);
      check ("toDms and toHms round-trip",
        let
          val d = AstroConst.toDms dmsNeg
          val h = AstroConst.toHms hmsColon
        in
          #negative d andalso #units d = 12 andalso #minutes d = 34
          andalso approx (1.0e~9, #seconds d, 56.78)
          andalso not (#negative h) andalso #units h = 12 andalso #minutes h = 34
          andalso approx (1.0e~9, #seconds h, 56.789)
        end);
      check ("wrap2Pi and wrapPi",
        approx (1.0e~14, AstroConst.toDeg (AstroConst.wrap2Pi (AstroConst.deg ~30.0)), 330.0)
        andalso approx (1.0e~14, AstroConst.toDeg (AstroConst.wrapPi (AstroConst.deg 270.0)), ~90.0));
      check ("IAU designation format",
        iauName = "J123456.78-012345.6"
        andalso iauPrefixed = "SDSS J123456.78-012345.6");
      Expect.raises ("rejects seconds >= 60.0 in fromDms", isAstroErr AstroError.InvalidArgument,
        fn () => AstroConst.fromDms {negative = false, units = 10, minutes = 59, seconds = 60.0});
      Expect.raises ("rejects NaN rad", isAstroErr AstroError.InvalidArgument, fn () => AstroConst.rad (0.0 / 0.0));
      Expect.raises ("rejects malformed DMS", isAstroErr AstroError.FormatError, fn () => AstroConst.parseDms "12:75:00");
      Expect.raises ("rejects malformed HMS", isAstroErr AstroError.FormatError, fn () => AstroConst.parseHms "12d34m56s");
      Expect.raises ("rejects zero vecUnit", isAstroErr AstroError.SingularTransform,
        fn () => AstroConst.vecUnit (AstroConst.vec3 (0.0, 0.0, 0.0)));
      check ("vec3 operations",
        approx (1.0e~14, len, 13.0)
        andalso approx (1.0e~14, AstroConst.vecNorm u, 1.0)
        andalso approx (1.0e~14, AstroConst.vecDot (v, v), 169.0)
        andalso approx (1.0e~14, AstroConst.vecNorm (AstroConst.vecCross (u, u)), 0.0)
        andalso approx (1.0e~14, #x (AstroConst.vecAdd (v, AstroConst.vecScale (~1.0, v))), 0.0));
      check ("iauS2c / iauC2s round-trip",
        approx (1.0e~13, AstroConst.toDeg (#lon backSph), 120.0)
        andalso approx (1.0e~13, AstroConst.toDeg (#lat backSph), ~35.0));
      check ("mat3 orthogonality and pv3 round-trip",
        approx (1.0e~14, #r00 rrt, 1.0) andalso approx (1.0e~14, #r11 rrt, 1.0) andalso approx (1.0e~14, #r22 rrt, 1.0)
        andalso approx (1.0e~14, #r01 rrt, 0.0) andalso approx (1.0e~14, #r12 rrt, 0.0)
        andalso approx (1.0e~14, #x (#pos pvBack), #x (#pos pv))
        andalso approx (1.0e~14, #y (#vel pvBack), #y (#vel pv)));
      let
        val nanVec = AstroConst.vec3 (0.0 / 0.0, 0.0, 0.0)
        val tinyWrap = AstroConst.toRad (AstroConst.wrapPi (AstroConst.rad 1.0e~17))
        val negZeroDms = AstroConst.parseDms "-00:30:00"
        val sciDotDms = AstroConst.parseDms "1.e2"
      in
        check ("vecNorm propagates NaN", not (Real.isFinite (AstroConst.vecNorm nanVec)));
        Expect.raises ("vecUnit rejects NaN vector",
          isAstroErr AstroError.SingularTransform,
          fn () => AstroConst.vecUnit nanVec);
        Expect.raises ("unitToSpherical rejects NaN vector",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroConst.unitToSpherical nanVec);
        check ("wrapPi preserves tiny angles without cancellation",
          approx (1.0e~30, tinyWrap, 1.0e~17));
        check ("parseDms preserves -00:30:00 sign and scientific 1.e2",
          approx (1.0e~12, AstroConst.toDeg negZeroDms, ~0.5)
          andalso approx (1.0e~12, AstroConst.toDeg sciDotDms, 100.0));
        Expect.raises ("parseDms rejects multiple decimal points 1.2.3",
          isAstroErr AstroError.FormatError, fn () => AstroConst.parseDms "1.2.3");
        Expect.raises ("parseDms rejects leading colon :12:34:56",
          isAstroErr AstroError.FormatError, fn () => AstroConst.parseDms ":12:34:56");
        Expect.raises ("parseDms rejects double colon 12::34",
          isAstroErr AstroError.FormatError, fn () => AstroConst.parseDms "12::34");
        Expect.raises ("parseDms rejects trailing colon 12:34:56:",
          isAstroErr AstroError.FormatError, fn () => AstroConst.parseDms "12:34:56:");
        Expect.raises ("parseDms rejects inverted units 12s34m56d",
          isAstroErr AstroError.FormatError, fn () => AstroConst.parseDms "12s34m56d");
        Expect.raises ("formatDms rejects huge overflowing angle with OutOfRange",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroConst.formatDms {precision = 3, sep = ":", alwaysSign = false} (AstroConst.rad 1.0e306));
        Expect.raises ("formatIauDesignation rejects huge overflowing dec with OutOfRange",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroConst.formatIauDesignation {prefix = "", ra = AstroConst.deg 10.0, dec = AstroConst.rad 1.0e306})
      end
    end

  fun propAngleDmsHmsRoundTrip () =
    let
      val gen = Gen.pair (Gen.intRange (~320000, 320000), Gen.intRange (0, 86399999))
      fun show (dMilli, ms) = "dMilli=" ^ Int.toString dMilli ^ " ms=" ^ Int.toString ms
    in
      runProp ("astroconst-angle-roundtrip", 100,
        Prop.forAllGen (gen, show) (fn (dMilli, ms) =>
          let
            val angD = AstroConst.deg (Real.fromInt dMilli / 3600.0)
            val txtD = AstroConst.formatDms {precision = 4, sep = ":", alwaysSign = true} angD
            val backD = AstroConst.parseDms txtD
            val angH = AstroConst.hours (Real.fromInt ms / 3600000.0)
            val txtH = AstroConst.formatHms {precision = 4, sep = ":"} angH
            val backH = AstroConst.parseHms txtH
          in
            Prop.holds (
              approx (1.0e~7, AstroConst.toArcsec angD, AstroConst.toArcsec backD)
              andalso approx (1.0e~7, AstroConst.toArcsec (AstroConst.wrap2Pi angH),
                              AstroConst.toArcsec (AstroConst.wrap2Pi backH))
            )
          end))
    end

  (* ---- AstroTime ---- *)

  fun testAstroTime () =
    let
      val ctx = AstroTime.defaultContext
      val scales = [
        AstroTime.UTC, AstroTime.TAI, AstroTime.TT, AstroTime.UT1,
        AstroTime.TCG, AstroTime.TCB, AstroTime.TDB, AstroTime.GPS
      ]
      val t0 = AstroTime.fromYmdHms (AstroTime.UTC, {
        year = 2024, month = 6, day = 15, hour = 12, minute = 34, second = 56.789123
      })
      val allRoundTripOk =
        List.all (fn sc =>
          let
            val tSc = AstroTime.convert ctx sc t0
            val tBack = AstroTime.convert ctx AstroTime.UTC tSc
            val diffD = Real.abs (AstroTime.diffDays ctx (tBack, t0))
          in
            AstroTime.scaleOf tSc = sc andalso diffD < 1.0e~14
          end) scales

      val tLeap = AstroTime.fromIsoUtc "2016-12-31T23:59:60.250"
      val tBefore = AstroTime.fromIsoUtc "2016-12-31T23:59:59.250"
      val tAfter = AstroTime.fromIsoUtc "2017-01-01T00:00:00.250"
      val dLeap1 = AstroTime.diffSeconds ctx (tLeap, tBefore)
      val dLeap2 = AstroTime.diffSeconds ctx (tAfter, tLeap)
      val isoBack = AstroTime.toIsoUtc 3 tLeap

      val site : AstroTime.tdb_site = {
        eastLonRad = AstroConst.toRad (AstroConst.deg ~70.7366),
        uKm = 5466.0,
        vKm = ~3263.0
      }
      val (jd1, jd2) = AstroTime.toJd2 AstroTime.j2000TT
      val dtdbVal = AstroTime.dtdb (jd1, jd2, 0.5, site)
      val tTdbSite = AstroTime.convertWithSite ctx site AstroTime.TDB t0

      (* Synthetic IERS finals2000A.all (Bulletin A columns 1-based: MJD 8..15, x 19..27, y 38..46, UT1-UTC 59..68, dX 98..106, dY 117..125) *)
      fun padTo (s, n) =
        if String.size s >= n then String.substring (s, 0, n)
        else s ^ CharVector.tabulate (n - String.size s, fn _ => #" ")
      fun makeFinalsLine (mjdStr, xStr, yStr, dut1Str, dxStr, dyStr) =
        let
          val buf = CharArray.array (135, #" ")
          fun put (col1, str) =
            CharVector.appi (fn (i, c) =>
              if col1 - 1 + i < 135 then CharArray.update (buf, col1 - 1 + i, c) else ()) str
        in
          put (1, "24 615");
          put (8, mjdStr);
          put (17, "I");
          put (19, xStr);
          put (38, yStr);
          put (58, "I");
          put (59, dut1Str);
          put (98, dxStr);
          put (117, dyStr);
          CharArray.vector buf
        end
      val finalsText = String.concatWith "\n" [
        makeFinalsLine ("60476.00", " 0.120000", " 0.340000", " 0.0500000", "  0.200", " -0.100"),
        makeFinalsLine ("60477.00", " 0.124000", " 0.342000", " 0.0480000", "  0.220", " -0.080")
      ]
      val eopFinals =
        AstroIo.parseIersFinals2000A AstroLimits.default (ByteSource.fromBytes (Byte.stringToBytes finalsText))

      (* Synthetic IERS EOP C04 line: YYYY MM DD MJD x y UT1-UTC LOD dX dY ... *)
      val eopc04Text = String.concatWith "\n" [
        "# EOP C04",
        "2024 06 15 60476 0.120000 0.340000 0.0500000 0.0010000 0.000200 -0.000100 0.0 0.0 0.0 0.0 0.0 0.0",
        "2024 06 16 60477 0.124000 0.342000 0.0480000 0.0010000 0.000220 -0.000080 0.0 0.0 0.0 0.0 0.0 0.0"
      ]
      val eopC04 =
        AstroIo.parseIersEopc04 AstroLimits.default (ByteSource.fromBytes (Byte.stringToBytes eopc04Text))

      val ctxFinals : AstroTime.context = {
        leapTable = DateTime.defaultIersLeapTable,
        eopTable = eopFinals,
        eopFallback = AstroTime.FallbackReject
      }
      val ctxC04 : AstroTime.context = {
        leapTable = DateTime.defaultIersLeapTable,
        eopTable = eopC04,
        eopFallback = AstroTime.FallbackReject
      }
      val tMid = AstroTime.fromMjd (AstroTime.UTC, 60476.5)
      val e1 = AstroTime.eopAt ctxFinals tMid
      val e2 = AstroTime.eopAt ctxC04 tMid

      (* Calendar bridge *)
      val calInst = AstroTime.toCalendarInstant ctx t0
      val tFromCal = AstroTime.fromCalendarInstant calInst
      val civ = CivilDate.fromYmd {year = 2025, month = 1, day = 1}
      val tCiv = AstroTime.fromCivilDate (AstroTime.TT, civ)

      (* ERA / GMST / GAST / LMST / LAST *)
      val era = AstroTime.earthRotationAngle ctx t0
      val gmst = AstroTime.gmst ctx t0
      val gast = AstroTime.gast ctx t0
      val lon = AstroConst.deg 15.0
      val lmst = AstroTime.lmst ctx lon t0
      val last = AstroTime.last ctx lon t0

      val tJ2000 = AstroTime.fromJulianEpoch (AstroTime.TT, 2000.0)
      val tB1950 = AstroTime.fromBesselianEpoch (AstroTime.TT, 1950.0)
    in
      check ("all 8 time scales round-trip < 1e-14 day", allRoundTripOk);
      check ("leap second 2016-12-31T23:59:60.250 continuous TAI",
        approx (1.0e~9, dLeap1, 1.0)
        andalso approx (1.0e~9, dLeap2, 1.0)
        andalso isoBack = "2016-12-31T23:59:60.250");
      check ("dtdb and convertWithSite",
        Real.isFinite dtdbVal andalso Real.abs dtdbVal < 0.005
        andalso AstroTime.scaleOf tTdbSite = AstroTime.TDB);
      check ("IERS finals2000A interpolation",
        approx (1.0e~9, #dut1Sec e1, 0.049)
        andalso approx (1.0e~9, #xpArcsec e1, 0.122)
        andalso approx (1.0e~9, #ypArcsec e1, 0.341));
      check ("IERS eopc04 interpolation matches finals",
        approx (1.0e~9, #dut1Sec e2, 0.049)
        andalso approx (1.0e~9, #xpArcsec e2, 0.122));
      Expect.raises ("FallbackReject raises MissingData out of bounds",
        isAstroErr AstroError.MissingData,
        fn () => AstroTime.eopAt ctxFinals (AstroTime.fromMjd (AstroTime.UTC, 50000.0)));
      check ("deltaTSeconds reasonable at 2000 and 1900",
        AstroTime.deltaTSeconds 2000.0 > 60.0 andalso AstroTime.deltaTSeconds 2000.0 < 70.0
        andalso AstroTime.deltaTSeconds 1900.0 > ~10.0 andalso AstroTime.deltaTSeconds 1900.0 < 10.0);
      check ("DateTime.instant and CivilDate bridges lossless to ns",
        Real.abs (AstroTime.diffSeconds ctx (tFromCal, t0)) < 1.0e~8
        andalso approx (1.0e~12, AstroTime.toJd tCiv, 2460676.5));
      check ("ERA / GMST / GAST / LMST / LAST",
        approx (1.0e~11,
          AstroConst.toDeg (AstroConst.wrap2Pi (AstroConst.rad (AstroConst.toRad lmst - AstroConst.toRad gmst))),
          15.0)
        andalso approx (1.0e~11,
          AstroConst.toDeg (AstroConst.wrap2Pi (AstroConst.rad (AstroConst.toRad last - AstroConst.toRad gast))),
          15.0)
        andalso AstroConst.toDeg era >= 0.0 andalso AstroConst.toDeg era < 360.0
        andalso AstroConst.toDeg gast >= 0.0 andalso AstroConst.toDeg gast < 360.0);
      check ("J2000 and B1950 epochs",
        approx (1.0e~12, AstroTime.toJulianEpoch tJ2000, 2000.0)
        andalso approx (1.0e~12, AstroTime.toBesselianEpoch tB1950, 1950.0)
        andalso AstroTime.compare ctx (tB1950, tJ2000) = LESS
        andalso AstroTime.scaleToString AstroTime.TDB = "TDB"
        andalso AstroTime.scaleFromString "tdb" = SOME AstroTime.TDB);
      let
        val eopEp = AstroTime.eopFromEntries [
          {mjdUtc = 57753.0, dut1Sec = ~0.59, xpArcsec = 0.0, ypArcsec = 0.0, dXMas = 0.0, dYMas = 0.0},
          {mjdUtc = 57754.0, dut1Sec = 0.41, xpArcsec = 0.0, ypArcsec = 0.0, dXMas = 0.0, dYMas = 0.0}
        ]
        val ctxEp : AstroTime.context = {
          leapTable = DateTime.defaultIersLeapTable,
          eopTable = eopEp,
          eopFallback = AstroTime.FallbackReject
        }
        val tFirst = AstroTime.fromMjd (AstroTime.UTC, 57753.0)
        val tLast = AstroTime.fromMjd (AstroTime.UTC, 57754.0)
        val rtFirst = AstroTime.convert ctxEp AstroTime.UTC
          (AstroTime.convert ctxEp AstroTime.TAI (AstroTime.convert ctxEp AstroTime.UT1 tFirst))
        val rtLast = AstroTime.convert ctxEp AstroTime.UTC
          (AstroTime.convert ctxEp AstroTime.TAI (AstroTime.convert ctxEp AstroTime.UT1 tLast))
      in
        check ("UTC->UT1->TAI->UTC round-trip at EOP endpoints",
          Real.abs (AstroTime.diffSeconds ctxEp (rtFirst, tFirst)) < 1.0e~10
          andalso Real.abs (AstroTime.diffSeconds ctxEp (rtLast, tLast)) < 1.0e~10);
        Expect.raises ("UT1 outside EOP span raises MissingData under FallbackReject",
          isAstroErr AstroError.MissingData,
          fn () => AstroTime.convert ctxEp AstroTime.UTC (AstroTime.fromMjd (AstroTime.UT1, 57755.5)));
        Expect.raises ("extreme JD 1e15 UTC->TAI raises OutOfRange (never CalendarError)",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroTime.convert AstroTime.defaultContext AstroTime.TAI (AstroTime.fromJd (AstroTime.UTC, 1.0e15)));
        (* Timezone offsets on leap-second days & strict ISO / EOP parsing regressions *)
        let
          val tTzLeapDay = AstroTime.fromIsoUtc "2016-12-31T12:00:00+02:00"
          val tUtcLeapDay = AstroTime.fromIsoUtc "2016-12-31T10:00:00Z"
          val tTzLeapSec = AstroTime.fromIsoUtc "2017-01-01T00:59:60.5+01:00"
          val tUtcLeapSec = AstroTime.fromIsoUtc "2016-12-31T23:59:60.5Z"
          val t1971End = AstroTime.fromIsoUtc "1971-12-31T23:59:59.999999Z"
          val t1972Start = AstroTime.fromIsoUtc "1972-01-01T00:00:00.000000Z"
          val d1971 = AstroTime.diffSeconds ctx (t1972Start, t1971End)
          val junkEop = "2024 06 15 60476 0.12abc 0.34 0.05 0.001 0.0002 -0.0001"
          val ovfEop = "2024 06 15 1" ^ CharVector.tabulate (320, fn _ => #"0") ^ " 0.12 0.34 0.05 0.001 0.0002 -0.0001"
        in
          check ("fromIsoUtc timezone offset exact on 86401s leap-second day",
            Real.abs (AstroTime.diffSeconds ctx (tTzLeapDay, tUtcLeapDay)) < 1.0e~9
            andalso Real.abs (AstroTime.diffSeconds ctx (tTzLeapSec, tUtcLeapSec)) < 1.0e~9);
          check ("utcToTai continuous across 1971-12-31 -> 1972-01-01 (no 3.23 ns jump)",
            approx (1.0e~9, d1971, 1.0e~6 * (86400.11035 / 86400.0)));
          Expect.raises ("fromIsoUtc rejects overflowing year string with FormatError",
            isAstroErr AstroError.FormatError,
            fn () => AstroTime.fromIsoUtc "99999999999999999999-01-01T00:00:00Z");
          Expect.raises ("parseIersEopc04Text rejects trailing junk in numeric field",
            isAstroErr AstroError.FormatError,
            fn () => AstroTime.parseIersEopc04Text AstroLimits.default junkEop);
          Expect.raises ("parseIersEopc04Text handles huge integer token without Overflow",
            isAstroErr AstroError.FormatError,
            fn () => AstroTime.parseIersEopc04Text AstroLimits.default ovfEop)
        end
      end
    end

  fun propTimeRoundTrip () =
    let
      val gen = Gen.pair (Gen.intRange (2445000, 2465000), Gen.intRange (0, 7))
      fun show (jdInt, scIdx) = "jd=" ^ Int.toString jdInt ^ " scale=" ^ Int.toString scIdx
      val allScales = Vector.fromList [
        AstroTime.UTC, AstroTime.TAI, AstroTime.TT, AstroTime.UT1,
        AstroTime.TCG, AstroTime.TCB, AstroTime.TDB, AstroTime.GPS
      ]
    in
      runProp ("astrotime-8scale-roundtrip", 120,
        Prop.forAllGen (gen, show) (fn (jdInt, scIdx) =>
          let
            val ctx = AstroTime.defaultContext
            val tm = AstroTime.fromJd2 (AstroTime.TT, Real.fromInt jdInt, 0.123456789012345)
            val sc = Vector.sub (allScales, scIdx)
            val tm2 = AstroTime.convert ctx sc tm
            val tmBack = AstroTime.convert ctx AstroTime.TT tm2
          in
            Prop.holds (Real.abs (AstroTime.diffDays ctx (tmBack, tm)) < 1.0e~14)
          end))
    end

  (* ---- AstroFrame ---- *)

  fun testAstroFrame () =
    let
      val tt = AstroTime.fromYmdHms (AstroTime.TT, {
        year = 2024, month = 3, day = 20, hour = 3, minute = 6, second = 0.0
      })
      val utc = AstroTime.convert AstroTime.defaultContext AstroTime.UTC tt
      val loc = AstroFrame.makeLocation {lonDeg = ~70.7366, latDeg = ~30.2407, heightM = 2737.0}
      val ctx : AstroFrame.obs_context = {
        time = utc,
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val ctxB : AstroFrame.obs_context = {
        time = utc,
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000B
      }

      (* IAU 2000A vs 2000B agreement within ~1 mas *)
      val nutA = AstroFrame.nutation (AstroFrame.Iau2006_2000A, tt)
      val nutB = AstroFrame.nutation (AstroFrame.Iau2006_2000B, tt)
      val dPsiMas = Real.abs (AstroConst.toMas (#dPsi nutA) - AstroConst.toMas (#dPsi nutB))
      val dEpsMas = Real.abs (AstroConst.toMas (#dEps nutA) - AstroConst.toMas (#dEps nutB))
      val cipA = AstroFrame.cipXY (AstroFrame.Iau2006_2000A, tt)
      val obl06 = AstroFrame.meanObliquity06 tt
      val c2i = AstroFrame.c2iMatrix ctx
      val c2t = AstroFrame.c2tMatrix ctx
      val c2tOrth = AstroConst.mat3Mul (c2t, AstroConst.mat3Transpose c2t)

      (* Geodetic <-> ITRS round-trip for all 3 ellipsoid variants *)
      val locs = [
        loc,
        {lon = AstroConst.deg 15.1, lat = AstroConst.deg 48.2, heightM = 500.0, ellipsoid = AstroFrame.Grs80},
        {lon = AstroConst.deg ~122.4, lat = AstroConst.deg 37.8, heightM = 120.0,
         ellipsoid = AstroFrame.CustomEllipsoid {equatorialRadiusM = 6378137.0, flattening = 1.0 / 298.25}}
      ]
      val geodeticOk =
        List.all (fn l =>
          let
            val xyz = AstroFrame.geodeticToItrs l
            val back = AstroFrame.itrsToGeodetic (#ellipsoid l, xyz)
          in
            approx (1.0e~9, AstroConst.toDeg (#lon back), AstroConst.toDeg (#lon l))
            andalso approx (1.0e~9, AstroConst.toDeg (#lat back), AstroConst.toDeg (#lat l))
            andalso approx (1.0e~5, #heightM back, #heightM l)
          end) locs

      (* All 15 frame round-trips back to ICRS *)
      val j2k = AstroTime.j2000TT
      val b50 = AstroTime.fromBesselianEpoch (AstroTime.TT, 1950.0)
      val frames = [
        AstroFrame.ICRS,
        AstroFrame.GCRS,
        AstroFrame.CIRS,
        AstroFrame.TIRS,
        AstroFrame.ITRS,
        AstroFrame.HADec,
        AstroFrame.AltAz,
        AstroFrame.Galactic,
        AstroFrame.Supergalactic,
        AstroFrame.GeocentricMeanEcliptic j2k,
        AstroFrame.GeocentricTrueEcliptic tt,
        AstroFrame.HeliocentricMeanEcliptic j2k,
        AstroFrame.BarycentricMeanEcliptic j2k,
        AstroFrame.FK5 j2k,
        AstroFrame.FK4 b50
      ]
      val c0 : AstroFrame.sky_coord = {
        frame = AstroFrame.ICRS,
        lon = AstroConst.deg 185.25,
        lat = AstroConst.deg ~17.75,
        distancePc = SOME 100.0
      }
      val all15Ok =
        List.all (fn fr =>
          let
            val cFr = AstroFrame.transform ctx fr c0
            val cBack = AstroFrame.transform ctx AstroFrame.ICRS cFr
            val sepArcsec = AstroConst.toArcsec (AstroFrame.separation (c0, cBack))
          in
            sepArcsec < 0.05
          end) frames

      (* Known Galactic center ICRS ~(266.405, -28.936) -> (l~0, b~0) *)
      val galCenter = AstroFrame.transform ctx AstroFrame.Galactic (AstroFrame.icrsDeg (266.4051, ~28.936175))

      (* 6D space motion + catalogToObserved / observedToIcrs *)
      val star : AstroFrame.catalog_star = {
        ra = AstroConst.deg 88.79293899,
        dec = AstroConst.deg 7.40706400,
        pmRaCosDecMasYr = 27.54,
        pmDecMasYr = 11.30,
        parallaxMas = 6.55,
        radialVelKmS = 21.91,
        epoch = AstroTime.j2000TT
      }
      val propStar = AstroFrame.propagateSpaceMotion (star, AstroTime.fromJulianEpoch (AstroTime.TT, 2024.0))
      val obs = AstroFrame.catalogToObserved ctx star
      val invIcrs = AstroFrame.observedToIcrs ctx {azimuth = #azimuth obs, altitude = #altitude obs}
      val atcoSepArcsec =
        AstroConst.toArcsec (AstroFrame.separation (AstroFrame.icrsDeg (AstroConst.toDeg (#ra propStar), AstroConst.toDeg (#dec propStar)), invIcrs))

      (* Refraction round-trip *)
      val rc = AstroFrame.refractionConstants AstroFrame.standardWeather
      val trueAlt = AstroConst.deg 25.0
      val appAlt = AstroFrame.applyRefraction (AstroFrame.standardWeather, trueAlt)
      val recAlt = AstroFrame.removeRefraction (AstroFrame.standardWeather, appAlt)

      (* Vincenty separation, PA, offsetBy *)
      val pA = AstroFrame.icrsDeg (10.0, 20.0)
      val pB = AstroFrame.offsetBy {origin = pA, posAngle = AstroConst.deg 42.0, separation = AstroConst.deg 5.0}
      val sepAB = AstroFrame.separation (pA, pB)
      val paAB = AstroFrame.positionAngle (pA, pB)
      val c2iNorm = AstroConst.vecNorm (AstroConst.mat3Apply (c2i, AstroConst.vec3 (1.0, 0.0, 0.0)))
    in
      check ("IAU 2000A vs 2000B nutation agrees < 1.5 mas",
        dPsiMas < 1.5 andalso dEpsMas < 1.5);
      check ("CIP x, y, s and obliquity reasonable",
        Real.abs (#x cipA) < 0.01 andalso Real.abs (#y cipA) < 0.01
        andalso approx (0.1, AstroConst.toDeg obl06, 23.439));
      check ("c2iMatrix and c2tMatrix orthogonal",
        approx (1.0e~13, c2iNorm, 1.0)
        andalso approx (1.0e~13, #r00 c2tOrth, 1.0)
        andalso approx (1.0e~13, #r11 c2tOrth, 1.0)
        andalso approx (1.0e~13, #r01 c2tOrth, 0.0));
      check ("geodetic <-> ITRS round-trip", geodeticOk);
      check ("all 15 frames round-trip to ICRS", all15Ok);
      check ("Galactic center near (0, 0)",
        Real.abs (AstroConst.toDeg (AstroConst.wrapPi (#lon galCenter))) < 0.05
        andalso Real.abs (AstroConst.toDeg (#lat galCenter)) < 0.05);
      check ("catalogToObserved <-> observedToIcrs round-trip < 1 arcsec",
        atcoSepArcsec < 1.0 andalso AstroConst.toDeg (#altitude obs) > ~90.0);
      check ("iauRefco refraction positive and invertible",
        #refa rc > 0.0 andalso AstroConst.toDeg appAlt > AstroConst.toDeg trueAlt
        andalso approx (1.0e~9, AstroConst.toArcsec recAlt, AstroConst.toArcsec trueAlt));
      check ("Vincenty offsetBy + separation + positionAngle",
        approx (1.0e~10, AstroConst.toDeg sepAB, 5.0)
        andalso approx (1.0e~10, AstroConst.toDeg paAB, 42.0));
      check ("2000B context compiles and transforms",
        AstroConst.toArcsec (AstroFrame.separation (c0, AstroFrame.transform ctxB AstroFrame.ICRS (AstroFrame.transform ctxB AstroFrame.GCRS c0))) < 0.01);
      (* Boiling/dry refraction & huge-coordinate geodetic overflow regressions *)
      let
        val wBoilDry : AstroFrame.weather = {
          pressureHpa = 1013.25, tempC = 100.0, relHumidity = 0.0, wavelengthUm = 0.55
        }
        val wHotLowP : AstroFrame.weather = {
          pressureHpa = 500.0, tempC = 120.0, relHumidity = 0.5, wavelengthUm = 0.55
        }
        val rcBoil = AstroFrame.refractionConstants wBoilDry
        val rcHot = AstroFrame.refractionConstants wHotLowP
        val appBoil = AstroFrame.applyRefraction (wBoilDry, AstroConst.deg 30.0)
        val recBoil = AstroFrame.removeRefraction (wBoilDry, appBoil)
        val hugeGeo = AstroFrame.itrsToGeodetic (AstroFrame.Wgs84, AstroConst.vec3 (1.0e200, 2.0e200, 3.0e200))
      in
        check ("refractionConstants finite at boiling/dry 100C 0%RH and hot low-P regimes",
          Real.isFinite (#refa rcBoil) andalso Real.isFinite (#refb rcBoil)
          andalso #refa rcBoil > 0.0
          andalso Real.isFinite (#refa rcHot) andalso Real.isFinite (#refb rcHot)
          andalso approx (1.0e~9, AstroConst.toArcsec recBoil, AstroConst.toArcsec (AstroConst.deg 30.0)));
        check ("itrsToGeodetic finite for huge 1e200 coordinates",
          Real.isFinite (AstroConst.toRad (#lon hugeGeo))
          andalso Real.isFinite (AstroConst.toRad (#lat hugeGeo))
          andalso Real.isFinite (#heightM hugeGeo)
          andalso #heightM hugeGeo > 1.0e200)
      end
    end

  fun propFrameAndVincenty () =
    let
      val gen = Gen.triple (Gen.intRange (0, 359), Gen.intRange (~80, 80), Gen.intRange (1, 150))
      fun show (raD, decD, paD) =
        "ra=" ^ Int.toString raD ^ " dec=" ^ Int.toString decD ^ " pa=" ^ Int.toString paD
    in
      runProp ("astroframe-vincenty-and-galactic-roundtrip", 80,
        Prop.forAllGen (gen, show) (fn (raD, decD, paD) =>
          let
            val p0 = AstroFrame.icrsDeg (Real.fromInt raD, Real.fromInt decD)
            val step = AstroConst.deg 2.5
            val pa = AstroConst.deg (Real.fromInt paD)
            val p1 = AstroFrame.offsetBy {origin = p0, posAngle = pa, separation = step}
            val sep = AstroConst.toDeg (AstroFrame.separation (p0, p1))
            val paBack = AstroConst.toDeg (AstroFrame.positionAngle (p0, p1))
            val ctx = AstroFrame.defaultObsContext AstroTime.j2000TT
            val pGal = AstroFrame.transform ctx AstroFrame.Galactic p0
            val pBack = AstroFrame.transform ctx AstroFrame.ICRS pGal
            val galErr = AstroConst.toArcsec (AstroFrame.separation (p0, pBack))
          in
            Prop.holds (
              approx (1.0e~10, sep, 2.5)
              andalso approx (1.0e~8, paBack, Real.fromInt paD)
              andalso galErr < 1.0e~6
            )
          end))
    end

  val tests =
    Test.describe "astro/foundation_time_frame"
      [Test.it "astro-error" testAstroError,
       Test.it "astro-const" testAstroConst,
       Test.it "prop-angle-roundtrip" propAngleDmsHmsRoundTrip,
       Test.it "astro-time" testAstroTime,
       Test.it "prop-time-8scale" propTimeRoundTrip,
       Test.it "astro-frame" testAstroFrame,
       Test.it "prop-frame-vincenty" propFrameAndVincenty]
end

structure AstroFoundationTimeFrameTestsMain =
  Main (struct val name = "astro/foundation_time_frame" val tests = AstroFoundationTimeFrameTests.tests end)
val () = AstroFoundationTimeFrameTestsMain.main ()
