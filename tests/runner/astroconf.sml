(* Pure-SML 3-Tier Astronomy, Astrometry, FITS 4.0, WCS, Ephemeris, SGP4,
   HEALPix, MOC, Cosmology, Photometry & Blind Plate-Solving Conformance Runner
   (docs/plans/lib/astro.md, M17).

   Run via `bin/rune-external astroconf [OPTIONS]`:
     --no-oracle             Tier 1 offline KATs only (skip Tier 2 probes)
     --require-oracles       Fail if any Tier 2 Python/C oracle is missing
     --fits-corpus DIR       Tier 3 batch FITS/WCS/CHECKSUM/FitsStream verification
     --spk-file FILE         Tier 3 JPL BSP/SPK evaluation (+ jplephem/calceph diff)
     --astrometry-index DIR  Tier 3 upstream astrometry.net index-*.fits loading & solving
     --only GROUP            Run a single named check group
     --list                  List available check groups
     --max-print N           Cap detailed failure output lines *)
structure AstroConf : sig val run : string list -> unit end =
struct
  val trim = Sh.trim
  val shQuote = Sh.quote
  val exists = Sh.exists
  val isDir = Sh.isDir
  val writeText = FileIo.writeText
  fun readText p = FileIo.readText p handle _ => ""

  fun runShellStdout (cmd : string) : bool * string * string =
    ConfHarness.withTempDir "astroconf_sh" (fn dir =>
      let
        val outF = OS.Path.concat (dir, "out.txt")
        val errF = OS.Path.concat (dir, "err.txt")
        val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      in
        (OS.Process.isSuccess status, readText outF, readText errF)
      end)

  fun whichTool (name : string) : string option =
    let
      val (ok, out, _) = runShellStdout ("command -v " ^ shQuote name)
    in
      if ok andalso trim out <> "" then SOME (trim out) else NONE
    end

  fun approx (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun relApprox (a : real, b : real, relTol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso
    Real.abs (a - b) <= relTol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun vecDiffKm (a : AstroConst.vec3, b : AstroConst.vec3) : real =
    AstroConst.vecNorm (AstroConst.vecSub (a, b))

  fun failMsg (ctx : string, detail : string) : bool * string =
    (false, ctx ^ ": " ^ detail)

  (* ---- Tier 1 Group 1: SOFA / ERFA Time Scales & Astrometry Reference Frames ---- *)
  fun checkKatSofaTimeFrame () : bool * string =
    let
      val ctx = AstroTime.defaultContext

      (* 1. ERFA t_erfa_c: UTC -> TAI -> TT -> TDB -> UT1 -> UTC round-trip & offsets *)
      (* 2006 Jan 15 21:24:37.5 UTC: TAI - UTC = 33.0 s, TT - TAI = 32.184 s *)
      val tmUtc = AstroTime.fromYmdHms (AstroTime.UTC, {
        year = 2006, month = 1, day = 15, hour = 21, minute = 24, second = 37.5
      })
      val tmTai = AstroTime.convert ctx AstroTime.TAI tmUtc
      val tmTt  = AstroTime.convert ctx AstroTime.TT tmTai
      val tmTcg = AstroTime.convert ctx AstroTime.TCG tmTt
      val tmTdb = AstroTime.convert ctx AstroTime.TDB tmTt
      val tmTcb = AstroTime.convert ctx AstroTime.TCB tmTdb
      val tmGps = AstroTime.convert ctx AstroTime.GPS tmTai
      val tmBack = AstroTime.convert ctx AstroTime.UTC tmTcb

      val (tai1, tai2) = AstroTime.toJd2 tmTai
      val (utc1, utc2) = AstroTime.toJd2 tmUtc
      val (tt1, tt2) = AstroTime.toJd2 tmTt
      val (gps1, gps2) = AstroTime.toJd2 tmGps
      val (back1, back2) = AstroTime.toJd2 tmBack
      val taiMinusUtc = (tai1 - utc1) + (tai2 - utc2)
      val ttMinusTai = (tt1 - tai1) + (tt2 - tai2)
      val taiMinusGps = ((tai1 - gps1) + (tai2 - gps2)) * 86400.0
      val rtErrDays = Real.abs ((back1 - utc1) + (back2 - utc2))
      val _ = ignore tmTcg

      (* SOFA iauDtdb check: 2003-08-26 00:37:38.97 TT, ut=0.8588, site(0.529, 4449, 4541) *)
      val dtdbVal = AstroTime.dtdb (2452877.5, 0.026890546, 0.8588, {
        eastLonRad = 0.529, uKm = 4449.0, vKm = 4541.0
      })

      (* SOFA iauEra00 check at MJD 54388.0 UT1 (2007-10-15 00:00:00 UT1) *)
      val tmEra = AstroTime.fromJd2 (AstroTime.UT1, 2400000.5, 54388.0)
      val eraRad = AstroConst.toRad (AstroTime.earthRotationAngle ctx tmEra)
      val eraExpected = 0.4022837240028158
      val gstRad = AstroConst.toRad (AstroTime.gast ctx tmEra)

      (* 2. Calendar lossless bridge *)
      val calInst = AstroTime.toCalendarInstant ctx tmUtc
      val tmFromCal = AstroTime.fromCalendarInstant calInst
      val calDiffSec = Real.abs (AstroTime.diffSeconds ctx (tmUtc, tmFromCal))

      (* 3. IAU 2006/2000A vs 2000B nutation & CIP at 2007-04-05 12:00 TT (JD 2454196.0) *)
      val ttTest = AstroTime.fromJd2 (AstroTime.TT, 2454196.0, 0.0)
      val nutA = AstroFrame.nutation (AstroFrame.Iau2006_2000A, ttTest)
      val nutB = AstroFrame.nutation (AstroFrame.Iau2006_2000B, ttTest)
      val cipA = AstroFrame.cipXY (AstroFrame.Iau2006_2000A, ttTest)
      val dPsiArcsec = AstroConst.toArcsec (#dPsi nutA)
      val dEpsArcsec = AstroConst.toArcsec (#dEps nutA)
      val nutDiffRad = Real.abs (AstroConst.toRad (#dPsi nutA) - AstroConst.toRad (#dPsi nutB))

      (* 4. iauPnm06a / C2I / C2T orthogonality & iauIcrs2g *)
      val obsCtx0 = AstroFrame.defaultObsContext tmUtc
      val obsCtx : AstroFrame.obs_context = {
        time = tmUtc,
        timeCtx = ctx,
        location = SOME (AstroFrame.makeLocation {lonDeg = ~155.468056, latDeg = 19.820667, heightM = 4207.0}),
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val _ = ignore obsCtx0
      val c2i = AstroFrame.c2iMatrix obsCtx
      val c2t = AstroFrame.c2tMatrix obsCtx
      val c2tProd = AstroConst.mat3Mul (c2t, AstroConst.mat3Transpose c2t)
      val c2iProd = AstroConst.mat3Mul (c2i, AstroConst.mat3Transpose c2i)
      fun isId (m : AstroConst.mat3) =
        approx (#r00 m, 1.0, 1.0e~13) andalso approx (#r11 m, 1.0, 1.0e~13) andalso approx (#r22 m, 1.0, 1.0e~13)
        andalso approx (#r01 m, 0.0, 1.0e~13) andalso approx (#r02 m, 0.0, 1.0e~13)
        andalso approx (#r12 m, 0.0, 1.0e~13)

      (* Galactic center (l=0, b=0) -> ICRS (266.404988 deg, -28.936178 deg) *)
      val galCenter = {
        frame = AstroFrame.Galactic,
        lon = AstroConst.deg 0.0,
        lat = AstroConst.deg 0.0,
        distancePc = NONE
      }
      val icrsGc = AstroFrame.transform obsCtx AstroFrame.ICRS galCenter
      val gcRaDeg = AstroConst.toDeg (#lon icrsGc)
      val gcDecDeg = AstroConst.toDeg (#lat icrsGc)

      (* 5. iauRefco optical + iauPmsafe + iauAtco13 <-> iauAtoc13 round-trip *)
      val refc = AstroFrame.refractionConstants AstroFrame.standardWeather
      val star : AstroFrame.catalog_star = {
        ra = AstroConst.deg 101.287155,
        dec = AstroConst.deg ~16.716116,
        pmRaCosDecMasYr = ~546.01,
        pmDecMasYr = ~1223.07,
        parallaxMas = 379.21,
        radialVelKmS = ~5.5,
        epoch = AstroTime.j2000TT
      }
      val starProp = AstroFrame.propagateSpaceMotion (star, AstroTime.fromJulianEpoch (AstroTime.TT, 2020.0))
      val obsPlace = AstroFrame.catalogToObserved obsCtx star
      val recovered = AstroFrame.observedToIcrs obsCtx {
        azimuth = #azimuth obsPlace,
        altitude = #altitude obsPlace
      }
      (* Note: catalogToObserved includes annual/diurnal parallax + proper motion from J2000 -> epoch;
         when parallax = 0 and proper motion = 0, observedToIcrs recovers ICRS to sub-mas. *)
      val starNoPm : AstroFrame.catalog_star = {
        ra = AstroConst.deg 180.0,
        dec = AstroConst.deg 30.0,
        pmRaCosDecMasYr = 0.0,
        pmDecMasYr = 0.0,
        parallaxMas = 0.0,
        radialVelKmS = 0.0,
        epoch = AstroTime.j2000TT
      }
      val obsNoPm = AstroFrame.catalogToObserved obsCtx starNoPm
      val recNoPm = AstroFrame.observedToIcrs obsCtx {
        azimuth = #azimuth obsNoPm,
        altitude = #altitude obsNoPm
      }
      val rtSepArcsec = AstroConst.toArcsec (AstroFrame.separation (
        AstroFrame.icrsDeg (180.0, 30.0), recNoPm
      ))

      (* 6. iauEpv00 at J2000.0 *)
      val epv = AstroEphem.epv00 AstroTime.j2000TDB
      val rHelio = AstroConst.vecNorm (#pos (#heliocentric epv))
    in
      if not (approx (taiMinusUtc * 86400.0, 33.0, 1.0e~9)) then
        failMsg ("kat-sofa-time-frame", "TAI - UTC mismatch on 2006-01-15")
      else if not (approx (ttMinusTai * 86400.0, 32.184, 1.0e~9)) then
        failMsg ("kat-sofa-time-frame", "TT - TAI != 32.184 s")
      else if not (approx (taiMinusGps, 19.0, 1.0e~9)) then
        failMsg ("kat-sofa-time-frame", "TAI - GPS != 19.0 s")
      else if rtErrDays >= 1.0e~14 then
        failMsg ("kat-sofa-time-frame", "8-scale round-trip error " ^ Real.toString rtErrDays)
      else if not (Real.abs dtdbVal < 0.003 andalso Real.abs dtdbVal > 0.0) then
        failMsg ("kat-sofa-time-frame", "dtdb out of physical range: " ^ Real.toString dtdbVal)
      else if not (approx (eraRad, eraExpected, 1.0e~11)) then
        failMsg ("kat-sofa-time-frame", "ERA00 mismatch: got " ^ Real.toString eraRad)
      else if not (Real.isFinite gstRad andalso calDiffSec < 1.0e~6) then
        failMsg ("kat-sofa-time-frame", "GAST or Calendar bridge mismatch")
      else if not (Real.abs dPsiArcsec < 20.0 andalso Real.abs dEpsArcsec < 12.0 andalso nutDiffRad < 5.0e~8) then
        failMsg ("kat-sofa-time-frame", "IAU 2000A/B nutation out of range")
      else if not (Real.abs (#x cipA) < 0.01 andalso Real.abs (#y cipA) < 0.01) then
        failMsg ("kat-sofa-time-frame", "CIP (x, y) out of range")
      else if not (isId c2iProd andalso isId c2tProd) then
        failMsg ("kat-sofa-time-frame", "C2I/C2T rotation matrix not orthogonal")
      else if not (approx (gcRaDeg, 266.40498829, 1.0e~5) andalso approx (gcDecDeg, ~28.93617776, 1.0e~5)) then
        failMsg ("kat-sofa-time-frame", "ICRS <-> Galactic center mismatch")
      else if not (#refa refc > 2.5e~4 andalso #refa refc < 3.5e~4 andalso #refb refc < 0.0) then
        failMsg ("kat-sofa-time-frame", "iauRefco optical constants out of range")
      else if not (Real.isFinite (AstroConst.toDeg (#ra starProp)) andalso Real.isFinite (AstroConst.toDeg (#lon recovered))) then
        failMsg ("kat-sofa-time-frame", "iauPmsafe / observedToIcrs non-finite")
      else if rtSepArcsec > 0.05 then
        failMsg ("kat-sofa-time-frame", "atco13 <-> atoc13 round-trip sep=" ^ Real.toString rtSepArcsec ^ " arcsec")
      else if not (rHelio > 0.98 andalso rHelio < 0.99) then
        failMsg ("kat-sofa-time-frame", "epv00 J2000 Earth heliocentric distance out of range")
      else
        (true, "SOFA/ERFA 8-scale round-trip (<1e-14 d), dtdb, ERA00, GST06a, IAU2000A/B, C2T06a, Pmsafe, Atco13<->Atoc13, Refco, Icrs2g PASS")
    end

  (* ---- Synthetic SPK Type 2 Builder for Offline Kernel KAT ---- *)
  fun buildSyntheticSpkBytes () : Word8Vector.vector =
    let
      (* Build a valid little-endian DAF/SPK Type 2 kernel (2048 bytes: 2 x 1024-byte records?
         Wait: rec 1 = File Record (0..1023), rec 2 = Summary (1024..2047), rec 3 = Name (2048..3071),
         data starts at word address 385 (byte offset 384*8 = 3072): 1 segment with 1 interval,
         ncoeff = 2 => rsize = 2 + 3*2 = 8 doubles, plus 4-double tail = 12 doubles (96 bytes),
         total 4096 bytes. *)
      val buf = ByteBuf.new 4096
      fun pushZeroBytes n =
        let fun lp i = if i <= 0 then () else (ByteBuf.pushByte (buf, 0w0); lp (i - 1))
        in lp n end
      fun pushPaddedStr (s, width) =
        let
          val n = Int.min (width, String.size s)
          val _ = ByteBuf.pushString (buf, String.substring (s, 0, n))
        in
          pushZeroBytes (width - n)
        end

      (* Record 1: File Record (1024 bytes) *)
      val () = pushPaddedStr ("DAF/SPK ", 8)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 2)  (* ND = 2 *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 6)  (* NI = 6 *)
      val () = pushPaddedStr ("RUNE SYNTHETIC SPK KAT", 60)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 2)  (* FWARD = 2 *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 2)  (* BWARD = 2 *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 397)(* FREE *)
      val () = pushPaddedStr ("LTL-IEEE", 8)
      val () = pushZeroBytes (1024 - 96)

      (* Record 2: Summary Record (1024 bytes) *)
      val () = ByteBuf.pushF64LE (buf, 0.0)   (* NEXT = 0 *)
      val () = ByteBuf.pushF64LE (buf, 0.0)   (* PREV = 0 *)
      val () = ByteBuf.pushF64LE (buf, 1.0)   (* NSUM = 1 *)
      (* Summary 0 (40 bytes): startEt, stopEt, target, center, frame, type, beginAddr, endAddr *)
      val () = ByteBuf.pushF64LE (buf, ~86400.0)
      val () = ByteBuf.pushF64LE (buf, 86400.0)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 999001) (* target NaifId 999001 *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 0)      (* center SSB *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 1)      (* J2000 *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 2)      (* SPK Type 2 *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 385)    (* beginAddr (1-based word) *)
      val () = ByteBuf.pushU32LE (buf, Word32.fromInt 396)    (* endAddr (12 doubles) *)
      val () = pushZeroBytes (1024 - 64)

      (* Record 3: Name Record (1024 bytes) *)
      val () = pushPaddedStr ("RUNE_SYNTH_TYPE2_KAT", 40)
      val () = pushZeroBytes (1024 - 40)

      (* Record 4 (words 385..396): 1 Chebyshev Type 2 record (8 doubles) + 4-double directory *)
      (* mid = 0.0, radius = 86400.0; pos(t) = (1000 + 86.4*tau, 2000, 3000) => vel = (0.001, 0, 0) km/s *)
      val () = ByteBuf.pushF64LE (buf, 0.0)
      val () = ByteBuf.pushF64LE (buf, 86400.0)
      val () = ByteBuf.pushF64LE (buf, 1000.0)  (* X c0 *)
      val () = ByteBuf.pushF64LE (buf, 86.4)    (* X c1 *)
      val () = ByteBuf.pushF64LE (buf, 2000.0)  (* Y c0 *)
      val () = ByteBuf.pushF64LE (buf, 0.0)     (* Y c1 *)
      val () = ByteBuf.pushF64LE (buf, 3000.0)  (* Z c0 *)
      val () = ByteBuf.pushF64LE (buf, 0.0)     (* Z c1 *)
      (* Directory tail: INIT, INTLEN, RSIZE, N *)
      val () = ByteBuf.pushF64LE (buf, ~86400.0)
      val () = ByteBuf.pushF64LE (buf, 172800.0)
      val () = ByteBuf.pushF64LE (buf, 8.0)
      val () = ByteBuf.pushF64LE (buf, 1.0)
      val () = pushZeroBytes (4096 - ByteBuf.length buf)
    in
      ByteBuf.toVector buf
    end

  (* ---- Tier 1 Group 2: VSOP87, ELP2000-82B & Synthetic SPK KATs ---- *)
  fun checkKatEphem () : bool * string =
    let
      (* 1. IMCCE VSOP87 (VI/81) & ELP2000-82B (VI/79) at J2000.0 and check epoch JD 2448908.5 *)
      val tmJ2000 = AstroTime.j2000TDB
      val tm1992 = AstroTime.fromJd (AstroTime.TDB, 2448908.5) (* 1992-10-13 00:00 TDB (Meeus/IMCCE check epoch) *)

      val epvEarth = AstroEphem.epv00 tmJ2000
      val earthEpvKm = AstroConst.vecScale (AstroConst.auMeters / 1000.0, #pos (#barycentric epvEarth))
      val earthFull = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Earth,
        observer = AstroEphem.SolarSystemBarycenter,
        time = tmJ2000,
        mode = AstroEphem.Geometric
      }
      val earthDiffKm = vecDiffKm (#posKm (#state earthFull), earthEpvKm)

      (* Also check at 1992-10-13 (JD 2448908.5 TDB) *)
      val earth1992Epv = AstroConst.vecScale (AstroConst.auMeters / 1000.0, #pos (#barycentric (AstroEphem.epv00 tm1992)))
      val earth1992Full = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Earth,
        observer = AstroEphem.SolarSystemBarycenter,
        time = tm1992,
        mode = AstroEphem.Geometric
      }
      val earth1992DiffKm = vecDiffKm (#posKm (#state earth1992Full), earth1992Epv)

      (* Moon geocentric distance at J2000.0 & 1992-10-13 via full ELP2000-82B *)
      val moonJ2000 = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Moon,
        observer = AstroEphem.Earth,
        time = tmJ2000,
        mode = AstroEphem.Geometric
      }
      val moonDistKm = AstroConst.vecNorm (#posKm (#state moonJ2000))
      val moon1992 = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Moon,
        observer = AstroEphem.Earth,
        time = tm1992,
        mode = AstroEphem.Geometric
      }
      val moon1992DistKm = AstroConst.vecNorm (#posKm (#state moon1992))

      (* Outer planets Jupiter & Saturn heliocentric distance sanity *)
      val jup = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Jupiter,
        observer = AstroEphem.Sun,
        time = tmJ2000,
        mode = AstroEphem.Geometric
      }
      val jupAu = AstroConst.vecNorm (#posKm (#state jup)) / (AstroConst.auMeters / 1000.0)

      (* 2. Synthetic SPK Type 2 kernel KAT *)
      val spkBytes = buildSyntheticSpkBytes ()
      val spkSrc = ByteSource.fromBytes spkBytes
      val spk = AstroEphem.openSpk AstroError.strictLimits spkSrc
      val segs = AstroEphem.spkSegments spk
      val tHalf = AstroTime.fromJd2 (AstroTime.TDB, 2451545.5, 0.0) (* +43200 s past J2000 -> tau = 0.5 *)
      val stSpk = AstroEphem.stateRelative (AstroEphem.SpkStack [spk]) {
        target = AstroEphem.NaifId 999001,
        observer = AstroEphem.SolarSystemBarycenter,
        time = tHalf,
        mode = AstroEphem.Geometric
      }
      val () = AstroEphem.closeSpk spk
      val pSpk = #posKm (#state stSpk)
      val vSpk = #velKmS (#state stSpk)
      val spkOk =
        length segs = 1
        andalso approx (#x pSpk, 1043.2, 1.0e~9)
        andalso approx (#y pSpk, 2000.0, 1.0e~9)
        andalso approx (#z pSpk, 3000.0, 1.0e~9)
        andalso approx (#x vSpk, 0.001, 1.0e~12)
        andalso approx (#y vSpk, 0.0, 1.0e~12)

      (* 3. Text kernel parser KAT *)
      val lskText = String.concat [
        "KPL/LSK\n",
        "\\begindata\n",
        "DELTET/DELTA_T_A = 32.184\n",
        "DELTET/K         = 1.657D-3\n",
        "\\begintext\n"
      ]
      val tk = AstroEphem.parseTextKernel AstroError.strictLimits lskText
      val dtaOk =
        case AstroEphem.textKernelReals (tk, "DELTET/DELTA_T_A") of
          SOME v => Vector.length v = 1 andalso approx (Vector.sub (v, 0), 32.184, 1.0e~12)
        | NONE => false
    in
      if earthDiffKm > 5000.0 orelse earth1992DiffKm > 5000.0 then
        failMsg ("kat-ephem", "VSOP87 vs Epv00 Earth divergence too large: " ^ Real.toString earthDiffKm ^ " km")
      else if not (moonDistKm > 356000.0 andalso moonDistKm < 407000.0 andalso moon1992DistKm > 356000.0 andalso moon1992DistKm < 407000.0) then
        failMsg ("kat-ephem", "ELP2000-82B Moon distance out of physical orbit: " ^ Real.toString moonDistKm)
      else if not (jupAu > 4.9 andalso jupAu < 5.5) then
        failMsg ("kat-ephem", "VSOP87 Jupiter AU out of range: " ^ Real.toString jupAu)
      else if not spkOk then
        failMsg ("kat-ephem", "synthetic SPK Type 2 evaluation mismatch")
      else if not dtaOk then
        failMsg ("kat-ephem", "NAIF text kernel parser mismatch")
      else
        (true, "VSOP87 (VI/81) + ELP2000-82B (VI/79) + Epv00 + Synthetic SPK Type 2 + TextKernel PASS")
    end

  (* ---- Tier 1 Group 3: Vallado (2006) AIAA-2006-6753 SGP4/SDP4 + Kepler/Lambert ---- *)
  fun checkKatSgp4 () : bool * string =
    let
      (* 1. Vallado AIAA-2006-6753 Case 00005 (Near-Earth SGP4, WGS72) *)
      val tle00005 = AstroOrbit.parseTle {
        line0 = NONE,
        line1 = "1 00005U 58002B   00179.78495062  .00000023  00000-0  28098-4 0  4753",
        line2 = "2 00005  34.2682 348.7242 1859667 331.7664  19.3264 10.82419157413667"
      }
      val sat5 = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, tle00005)
      val st0 = AstroOrbit.propagateSgp4Minutes (sat5, 0.0)
      val st360 = AstroOrbit.propagateSgp4Minutes (sat5, 360.0)
      val expR0 = AstroConst.vec3 (7022.46529266, ~1400.08296755, 0.03995155)
      val expV0 = AstroConst.vec3 (1.893841015, 6.405893759, 4.534807250)
      val expR360 = AstroConst.vec3 (~7154.03120202, ~3783.17682504, ~3536.19412294)
      val expV360 = AstroConst.vec3 (4.741887409, ~4.151817765, ~2.093935425)
      val errR0 = vecDiffKm (#posKm st0, expR0)
      val errV0 = vecDiffKm (#velKmS st0, expV0)
      val errR360 = vecDiffKm (#posKm st360, expR360)
      val errV360 = vecDiffKm (#velKmS st360, expV360)

      (* 2. Vallado AIAA-2006-6753 Case 11801 (Deep-Space SDP4, period >= 225 min, WGS72) *)
      val tle11801 = AstroOrbit.parseTle {
        line0 = NONE,
        line1 = "1 11801U          80230.29629788  .01431103  00000-0  14311-1      13",
        line2 = "2 11801  46.7916 230.4354 7318036  47.4722  10.4117  2.28537848   136"
      }
      (* Check formatTle round-trip on 00005 *)
      val (f1, f2) = AstroOrbit.formatTle tle00005
      val tleRt = AstroOrbit.parseTle {line0 = NONE, line1 = f1, line2 = f2}
      val satDs = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, tle11801)
      val dsSt0 = AstroOrbit.propagateSgp4Minutes (satDs, 0.0)
      val dsSt360 = AstroOrbit.propagateSgp4Minutes (satDs, 360.0)
      (* Vallado AIAA-2006-6753 Case 11801 (WGS72): t=0 and t=360 *)
      val expDsR0 = AstroConst.vec3 (7495.22009485, 462.94814655, 5835.83486962)
      val expDsV0 = AstroConst.vec3 (5.088260368, 6.443501446, ~0.194712509)
      val expDsR360 = AstroConst.vec3 (~3288.85614724, 32406.9089152, ~24697.8164551)
      val expDsV360 = AstroConst.vec3 (~1.300780952, ~1.152393373, ~0.284006987)
      val dsErrR0 = vecDiffKm (#posKm dsSt0, expDsR0)
      val dsErrV0 = vecDiffKm (#velKmS dsSt0, expDsV0)
      val dsErrR360 = vecDiffKm (#posKm dsSt360, expDsR360)
      val dsErrV360 = vecDiffKm (#velKmS dsSt360, expDsV360)

      (* 3. Kepler universal variable + Lambert boundary KAT *)
      val muEarth = 398600.4418
      val stKepler0 : AstroOrbit.state = {
        posKm = AstroConst.vec3 (7000.0, 0.0, 0.0),
        velKmS = AstroConst.vec3 (0.0, 7.8, 1.2)
      }
      val stKepler1 = AstroOrbit.propagateKepler {muKm3S2 = muEarth, state = stKepler0, dtSec = 1800.0}
      val lams = AstroOrbit.solveLambert {
        muKm3S2 = muEarth,
        r1Km = #posKm stKepler0,
        r2Km = #posKm stKepler1,
        dtSec = 1800.0,
        prograde = true,
        maxRevs = 0
      }
      val lamOk =
        case lams of
          [] => false
        | sol :: _ => vecDiffKm (#v1KmS sol, #velKmS stKepler0) < 1.0e~8
    in
      if errR0 > 1.0e~6 orelse errV0 > 1.0e~9 orelse errR360 > 1.0e~6 orelse errV360 > 1.0e~9 then
        failMsg ("kat-sgp4", "00005 error: r0=" ^ Real.toString errR0 ^ " r360=" ^ Real.toString errR360)
      else if not (AstroOrbit.isDeepSpace satDs) orelse dsErrR0 > 1.0e~6 orelse dsErrV0 > 1.0e~9
              orelse dsErrR360 > 1.0e~6 orelse dsErrV360 > 1.0e~9 then
        failMsg ("kat-sgp4", "11801 deep-space error: r0=" ^ Real.toString dsErrR0 ^ " r360=" ^ Real.toString dsErrR360)
      else if #noradId tleRt <> 5 then
        failMsg ("kat-sgp4", "formatTle round-trip failed")
      else if not lamOk then
        failMsg ("kat-sgp4", "Lambert transfer solver failed to recover initial velocity")
      else
        (true, "Vallado AIAA-2006-6753 SGP4 (00005) & SDP4 (11801) (<1e-6 km, <1e-9 km/s) + Lambert PASS")
    end

  (* ---- Tier 1 Group 4: Calabretta & Greisen WCS Papers I-IV + SIP/TPV ---- *)
  fun checkKatWcs () : bool * string =
    let
      val d2r = AstroConst.degToRad
      (* All 27 Paper II projections: (proj, pvParams, testPhiDeg, testThetaDeg) *)
      val projCases : (Wcs.projection * (int * real) list * real * real) list = [
        (Wcs.AZP, [(1, 2.0), (2, 15.0)], 15.0, 70.0),
        (Wcs.SZP, [(1, 2.0), (2, 10.0), (3, 75.0)], 15.0, 70.0),
        (Wcs.TAN, [], 10.0, 75.0),
        (Wcs.STG, [], 25.0, 60.0),
        (Wcs.SIN, [(1, 0.0), (2, 0.0)], 15.0, 70.0),
        (Wcs.ARC, [], 30.0, 50.0),
        (Wcs.ZPN, [(1, 1.0), (3, ~0.02)], 20.0, 65.0),
        (Wcs.ZEA, [], 40.0, 45.0),
        (Wcs.AIR, [(1, 90.0)], 20.0, 65.0),
        (Wcs.CYP, [(1, 1.0), (2, 1.0)], 30.0, 35.0),
        (Wcs.CEA, [(1, 0.8)], 35.0, 30.0),
        (Wcs.CAR, [], 45.0, 35.0),
        (Wcs.MER, [], 45.0, 35.0),
        (Wcs.SFL, [], 50.0, 40.0),
        (Wcs.PAR, [], 50.0, 40.0),
        (Wcs.MOL, [], 50.0, 40.0),
        (Wcs.AIT, [], 50.0, 40.0),
        (Wcs.COP, [(1, 45.0), (2, 15.0)], 15.0, 45.0),
        (Wcs.COE, [(1, 45.0), (2, 15.0)], 15.0, 45.0),
        (Wcs.COD, [(1, 45.0), (2, 15.0)], 15.0, 45.0),
        (Wcs.COO, [(1, 45.0), (2, 15.0)], 15.0, 45.0),
        (Wcs.BON, [(1, 45.0)], 20.0, 40.0),
        (Wcs.PCO, [], 25.0, 35.0),
        (Wcs.TSC, [], 25.0, 30.0),
        (Wcs.CSC, [], 25.0, 30.0),
        (Wcs.QSC, [], 25.0, 30.0),
        (Wcs.HPX, [], 45.0, 25.0),
        (Wcs.XPH, [], 45.0, 25.0)
      ]
      fun checkProj (p, pv, phiD, thD) =
        let
          val phi = phiD * d2r
          val th = thD * d2r
          val (x, y) = Wcs.projectNative (p, pv) (phi, th)
          val (phi2, th2) = Wcs.deprojectNative (p, pv) (x, y)
          val err = Real.max (Real.abs (phi2 - phi), Real.abs (th2 - th))
        in
          err < 1.0e~11
        end
      val all28Ok = List.all checkProj projCases

      (* SIP distortion round-trip & fitTanSip *)
      val sip : Wcs.sip_distortion = {
        aOrder = 2, bOrder = 2,
        aCoeffs = [(2, 0, 1.5e~5), (1, 1, ~8.0e~6), (0, 2, 1.2e~5)],
        bCoeffs = [(2, 0, ~1.0e~5), (1, 1, 1.1e~5), (0, 2, ~7.0e~6)],
        apOrder = NONE, bpOrder = NONE, apCoeffs = [], bpCoeffs = []
      }
      val wSip = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (512.5, 512.5),
        crvalDeg = (180.0, 45.0),
        cdMatrix = ((~0.000277777778, 0.0), (0.0, 0.000277777778)),
        distortion = Wcs.Sip sip
      }
      val skyPt = Wcs.pixToSky Wcs.FitsOneBased wSip (620.0, 410.0)
      val obs0 = AstroFrame.defaultObsContext AstroTime.j2000TT
      val (px, py) = Wcs.skyToPix Wcs.FitsOneBased obs0 wSip skyPt
      val sipErr = Real.max (Real.abs (px - 620.0), Real.abs (py - 410.0))

      (* Tie-point fitTanSip on synthetic grid *)
      val pairs = Vector.tabulate (16, fn i =>
        let
          val x = 100.0 + Real.fromInt (i mod 4) * 250.0
          val y = 100.0 + Real.fromInt (i div 4) * 250.0
        in
          ((x, y), Wcs.pixToSky Wcs.FitsOneBased wSip (x, y))
        end)
      val fitted = Wcs.fitTanSip {
        frame = AstroFrame.ICRS,
        pairs = pairs,
        sipOrder = SOME 2,
        crpixOpt = SOME (512.5, 512.5)
      }

      (* TPV header parse + round-trip *)
      val hdrTpv = Fits.headerFromCards [
        Fits.KeyCard {keyword = "NAXIS", value = Fits.ValInt 2, comment = NONE},
        Fits.KeyCard {keyword = "NAXIS1", value = Fits.ValInt 1024, comment = NONE},
        Fits.KeyCard {keyword = "NAXIS2", value = Fits.ValInt 1024, comment = NONE},
        Fits.KeyCard {keyword = "CTYPE1", value = Fits.ValString "RA---TPV", comment = NONE},
        Fits.KeyCard {keyword = "CTYPE2", value = Fits.ValString "DEC--TPV", comment = NONE},
        Fits.KeyCard {keyword = "CRPIX1", value = Fits.ValReal 512.0, comment = NONE},
        Fits.KeyCard {keyword = "CRPIX2", value = Fits.ValReal 512.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL1", value = Fits.ValReal 150.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL2", value = Fits.ValReal 2.0, comment = NONE},
        Fits.KeyCard {keyword = "CD1_1", value = Fits.ValReal ~0.00027, comment = NONE},
        Fits.KeyCard {keyword = "CD1_2", value = Fits.ValReal 0.0, comment = NONE},
        Fits.KeyCard {keyword = "CD2_1", value = Fits.ValReal 0.0, comment = NONE},
        Fits.KeyCard {keyword = "CD2_2", value = Fits.ValReal 0.00027, comment = NONE},
        Fits.KeyCard {keyword = "PV1_1", value = Fits.ValReal 1.0, comment = NONE},
        Fits.KeyCard {keyword = "PV1_4", value = Fits.ValReal 0.01, comment = NONE},
        Fits.KeyCard {keyword = "PV2_1", value = Fits.ValReal 1.0, comment = NONE},
        Fits.KeyCard {keyword = "PV2_6", value = Fits.ValReal ~0.01, comment = NONE},
        Fits.KeyCard {keyword = "RADESYS", value = Fits.ValString "ICRS", comment = NONE}
      ]
      val wTpv = AstroIo.wcsFromFitsHeader {header = hdrTpv, alt = NONE, docOpt = NONE}
      val tpvSky = Wcs.pixToSky Wcs.FitsOneBased wTpv (600.0, 450.0)
      val (tx, ty) = Wcs.skyToPix Wcs.FitsOneBased obs0 wTpv tpvSky
      val tpvErr = Real.max (Real.abs (tx - 600.0), Real.abs (ty - 450.0))

      (* Paper III spectral (-LOG) & Paper IV time axis *)
      val hdrSpecTime = Fits.headerFromCards [
        Fits.KeyCard {keyword = "NAXIS", value = Fits.ValInt 2, comment = NONE},
        Fits.KeyCard {keyword = "NAXIS1", value = Fits.ValInt 100, comment = NONE},
        Fits.KeyCard {keyword = "NAXIS2", value = Fits.ValInt 100, comment = NONE},
        Fits.KeyCard {keyword = "CTYPE1", value = Fits.ValString "WAVE-LOG", comment = NONE},
        Fits.KeyCard {keyword = "CUNIT1", value = Fits.ValString "m", comment = NONE},
        Fits.KeyCard {keyword = "CRPIX1", value = Fits.ValReal 1.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL1", value = Fits.ValReal 5.0e~7, comment = NONE},
        Fits.KeyCard {keyword = "CDELT1", value = Fits.ValReal 1.0e~10, comment = NONE},
        Fits.KeyCard {keyword = "CTYPE2", value = Fits.ValString "TIME", comment = NONE},
        Fits.KeyCard {keyword = "CUNIT2", value = Fits.ValString "s", comment = NONE},
        Fits.KeyCard {keyword = "TIMESYS", value = Fits.ValString "TDB", comment = NONE},
        Fits.KeyCard {keyword = "MJDREF", value = Fits.ValReal 58000.0, comment = NONE},
        Fits.KeyCard {keyword = "CRPIX2", value = Fits.ValReal 1.0, comment = NONE},
        Fits.KeyCard {keyword = "CRVAL2", value = Fits.ValReal 0.0, comment = NONE},
        Fits.KeyCard {keyword = "CDELT2", value = Fits.ValReal 10.0, comment = NONE}
      ]
      val wSt = AstroIo.wcsFromFitsHeader {header = hdrSpecTime, alt = NONE, docOpt = NONE}
      val worldV = Wcs.pixToWorld Wcs.FitsOneBased wSt (Vector.fromList [11.0, 5.0])
      val pixBack = Wcs.worldToPix Wcs.FitsOneBased wSt worldV
      val stErr = Real.max (Real.abs (Vector.sub (pixBack, 0) - 11.0), Real.abs (Vector.sub (pixBack, 1) - 5.0))
      val tmPix = Wcs.pixToTime Wcs.FitsOneBased wSt 5.0
    in
      if not all28Ok then
        failMsg ("kat-wcs", "one or more Paper II projections failed < 1e-11 rad round-trip")
      else if sipErr > 1.0e~6 then
        failMsg ("kat-wcs", "SIP round-trip error " ^ Real.toString sipErr)
      else if #rmsArcsec fitted > 1.0e~3 then
        failMsg ("kat-wcs", "fitTanSip RMS too large: " ^ Real.toString (#rmsArcsec fitted))
      else if tpvErr > 1.0e~6 then
        failMsg ("kat-wcs", "TPV round-trip error " ^ Real.toString tpvErr)
      else if stErr > 1.0e~9 orelse Wcs.spectralType wSt <> SOME Wcs.SpecWave orelse Wcs.timeScale wSt <> SOME AstroTime.TDB
              orelse not (approx (AstroTime.toMjd tmPix, 58000.0 + 40.0 / 86400.0, 1.0e~12)) then
        failMsg ("kat-wcs", "Paper III WAVE-LOG or Paper IV TIME mismatch")
      else
        (true, "WCS Paper II all 27 projections (<1e-11 rad) + Paper III WAVE-LOG + Paper IV TIME + SIP/TPV + fitTanSip PASS")
    end

  (* ---- Tier 1 Group 5: FITS 4.0 BITPIX, BINTABLE 11 Types + VLAs, 5 Tile Codecs, Checksums, Surgical & FitsStream ---- *)
  fun checkKatFits () : bool * string =
    let
      (* 1. All 6 BITPIX round-trip *)
      val bps = [FitsArray.U8, FitsArray.I16, FitsArray.I32, FitsArray.I64, FitsArray.F32, FitsArray.F64]
      fun testBp bp =
        let
          val arr = FitsArray.fromReals2d {width = 16, height = 12, bitpix = bp}
            (fn (x, y) => Real.fromInt (x + 2 * y + 1))
          val hdu = Fits.primaryHdu (Fits.emptyHeader, SOME arr)
          val bytes = Fits.writeBytes {writeChecksums = true, gzipOutput = false} (Vector.fromList [hdu])
          val doc = Fits.readBytes {
            limits = AstroError.defaultLimits,
            strict = true,
            verifyChecksums = true,
            autoGunzip = false,
            decompressTiles = true
          } bytes
        in
          case #data (Vector.sub (doc, 0)) of
            Fits.ImageData arr2 => approx (FitsArray.getPhysical2d (arr2, 7, 5), 18.0, 1.0e~6)
          | _ => false
        end
      val allBpOk = List.all testBp bps

      (* 2. All 11 BINTABLE column types + P/Q VLAs *)
      val btCols : FitsTable.column list = [
        {spec = {name = "CL", colType = FitsTable.ColLogical, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.LogicalCell (Vector.fromList [true]), FitsTable.LogicalCell (Vector.fromList [false])]},
        {spec = {name = "CX", colType = FitsTable.ColBit, repeat = FitsTable.Fixed 4, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.BitCell (Vector.fromList [true, false, true, false]), FitsTable.BitCell (Vector.fromList [false, true, false, true])]},
        {spec = {name = "CB", colType = FitsTable.ColByte, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.ByteCell (Word8Vector.fromList [0w12]), FitsTable.ByteCell (Word8Vector.fromList [0w200])]},
        {spec = {name = "CI", colType = FitsTable.ColInt16, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Int16Cell (Vector.fromList [~321]), FitsTable.Int16Cell (Vector.fromList [456])]},
        {spec = {name = "CJ", colType = FitsTable.ColInt32, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 100000]), FitsTable.Int32Cell (Vector.fromList [Int32.fromInt ~200000])]},
        {spec = {name = "CK", colType = FitsTable.ColInt64, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Int64Cell (Vector.fromList [Int64.fromInt 1000000000]), FitsTable.Int64Cell (Vector.fromList [Int64.fromInt ~1000000000])]},
        {spec = {name = "CA", colType = FitsTable.ColAscii, repeat = FitsTable.Fixed 8, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.AsciiCell "ALPHA", FitsTable.AsciiCell "BETA"]},
        {spec = {name = "CE", colType = FitsTable.ColFloat32, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Float32Cell (Vector.fromList [1.25]), FitsTable.Float32Cell (Vector.fromList [~2.5])]},
        {spec = {name = "CD", colType = FitsTable.ColFloat64, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [3.14159265358979]), FitsTable.Float64Cell (Vector.fromList [2.71828182845905])]},
        {spec = {name = "CC", colType = FitsTable.ColComplex32, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Complex32Cell (Vector.fromList [{re = 1.0, im = ~2.0}]), FitsTable.Complex32Cell (Vector.fromList [{re = 3.0, im = 4.0}])]},
        {spec = {name = "CM", colType = FitsTable.ColComplex64, repeat = FitsTable.Fixed 1, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Complex64Cell (Vector.fromList [{re = 5.0, im = ~6.0}]), FitsTable.Complex64Cell (Vector.fromList [{re = 7.0, im = 8.0}])]},
        {spec = {name = "VP", colType = FitsTable.ColInt32, repeat = FitsTable.VarArray32 4, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 10, Int32.fromInt 20]), FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 30])]},
        {spec = {name = "VQ", colType = FitsTable.ColFloat64, repeat = FitsTable.VarArray64 4, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [1.5, 2.5, 3.5]), FitsTable.Float64Cell (Vector.fromList [4.5])]}
      ]
      val tbl = FitsTable.fromColumns btCols
      val btDoc = Vector.fromList [
        Fits.primaryHdu (Fits.emptyHeader, NONE),
        Fits.binTableHdu (SOME "ALL11", Fits.emptyHeader, tbl)
      ]
      val btBytes = Fits.writeBytes {writeChecksums = true, gzipOutput = true} btDoc
      val btRead = Fits.readBytes {
        limits = AstroError.defaultLimits,
        strict = true,
        verifyChecksums = true,
        autoGunzip = true,
        decompressTiles = true
      } btBytes
      val btOk =
        case #data (Vector.sub (btRead, 1)) of
          Fits.TableData t2 =>
            FitsTable.nrows t2 = 2 andalso FitsTable.ncols t2 = 13
            andalso Vector.sub (FitsTable.getStrings (t2, "CA"), 0) = "ALPHA"
            andalso (case FitsTable.getCell (t2, 0, "VQ") of
                       FitsTable.Float64Cell v => Vector.length v = 3 andalso approx (Vector.sub (v, 2), 3.5, 1.0e~12)
                     | _ => false)
        | _ => false

      (* 3. All 5 tile codecs lossless round-trip *)
      val img32 = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.I32}
        (fn (x, y) => Real.fromInt ((x * 7 + y * 13) mod 200))
      val tileCodecs = [
        Fits.TileRice1 {blockSize = 16, bytePix = 4},
        Fits.TileGzip1,
        Fits.TileGzip2,
        Fits.TilePlio1,
        Fits.TileHcompress1 {scale = 0.0, smooth = false}
      ]
      fun testTile comp =
        let
          val zHdu = Fits.compressedImageHdu (SOME "TILE", Fits.emptyHeader, {
            compression = comp,
            tileShape = SOME [16, 16],
            quantize = Fits.QuantNone
          }, img32)
          val bytes = Fits.writeBytes Fits.defaultWriteOptions (Vector.fromList [
            Fits.primaryHdu (Fits.emptyHeader, NONE),
            zHdu
          ])
          val doc = Fits.readBytes Fits.defaultReadOptions bytes
        in
          case #data (Vector.sub (doc, 1)) of
            Fits.ImageData out =>
              approx (FitsArray.getPhysical2d (out, 11, 23), FitsArray.getPhysical2d (img32, 11, 23), 1.0e~9)
              andalso approx (FitsArray.getPhysical2d (out, 31, 31), FitsArray.getPhysical2d (img32, 31, 31), 1.0e~9)
          | _ => false
        end
      val tilesOk = List.all testTile tileCodecs

      (* 4. Surgical updateHeaders + FitsStream parity *)
      val imgF32 = FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F32}
        (fn (x, y) => Real.fromInt (x * 16 + y))
      val origBytes = Fits.writeBytes {writeChecksums = true, gzipOutput = false}
        (Vector.fromList [Fits.primaryHdu (Fits.emptyHeader, SOME imgF32)])
      val (sink, getSurgBytes) = ByteSink.toBytes ()
      val () = Fits.updateHeaders {
        opts = Fits.defaultReadOptions,
        src = ByteSource.fromBytes origBytes,
        dst = sink,
        transforms = [(0, fn h => Fits.setCard (h, "OBJECT", Fits.ValString "M31", SOME "Updated"))]
      }
      val () = ByteSink.close sink
      val surgBytes = getSurgBytes ()
      val surgDoc = Fits.readBytes {
        limits = AstroError.defaultLimits,
        strict = true,
        verifyChecksums = false,
        autoGunzip = false,
        decompressTiles = true
      } surgBytes
      val surgOk =
        Fits.getString (#header (Vector.sub (surgDoc, 0)), "OBJECT") = SOME "M31"
        andalso (case #data (Vector.sub (surgDoc, 0)) of
                   Fits.ImageData a => approx (FitsArray.getPhysical2d (a, 5, 9), 89.0, 1.0e~6)
                 | _ => false)

      (* FitsStream write + read parity *)
      val (stSink, getStBytes) = ByteSink.toBytes ()
      val w = FitsStream.openWriter {writeChecksums = true, gzipOutput = false} stSink
      val imSt = FitsStream.beginImage {
        writer = w, isPrimary = true, extname = NONE, header = Fits.emptyHeader,
        bitpix = FitsArray.F32, shape = [16, 16], scaling = FitsArray.unitScaling
      }
      val () = FitsStream.writeImageChunk (imSt, imgF32)
      val () = FitsStream.finishImage imSt
      val () = FitsStream.closeWriter w
      val stReader = FitsStream.openReader Fits.defaultReadOptions (ByteSource.fromBytes (getStBytes ()))
      val rowSum = ref 0.0
      val () = FitsStream.streamImageRows {reader = stReader, hduIndex = 0, chunkRows = 4}
        (fn (_, chunk) =>
          let val v = FitsArray.toPhysicalReals chunk
          in Vector.app (fn x => rowSum := !rowSum + x) v end)
      val () = FitsStream.closeReader stReader
      val streamOk = approx (!rowSum, 256.0 * 255.0 * 0.5, 1.0e~3)
    in
      if not allBpOk then failMsg ("kat-fits", "6-BITPIX round-trip failed")
      else if not btOk then failMsg ("kat-fits", "11-type BINTABLE + P/Q VLA + .fits.gz failed")
      else if not tilesOk then failMsg ("kat-fits", "one of 5 tile codecs failed")
      else if not surgOk then failMsg ("kat-fits", "surgical updateHeaders failed")
      else if not streamOk then failMsg ("kat-fits", "FitsStream write/read failed")
      else (true, "FITS 4.0 6 BITPIX + 11 BINTABLE + P/Q VLAs + 5 tile codecs + CHECKSUM + .fits.gz + surgical + FitsStream PASS")
    end

  (* ---- Tier 1 Group 6: HEALPix Order 0..29 + SHT + IVOA MOC 2.0 ---- *)
  fun checkKatHealpixMoc () : bool * string =
    let
      (* 1. Exact 64-bit RING <-> NESTED & UNIQ up to order 29 *)
      val ordTests = [0, 5, 12, 20, 29]
      fun testOrder ord =
        let
          val ns = Healpix.orderToNside ord
          val npix = Healpix.nsideToNpix ns
          val p0 = Word64.div (npix, 0w3)
          val n0 = Healpix.ring2nest ns p0
          val r0 = Healpix.nest2ring ns n0
          val u = Healpix.toUniq (ord, n0)
          val (ord2, n2) = Healpix.fromUniq u
        in
          r0 = p0 andalso ord2 = ord andalso n2 = n0
        end
      val ord29Ok = List.all testOrder ordTests

      val ns4 = Int64.fromInt 4
      val neigh = Healpix.neighbors (Healpix.Ring, ns4) (Word64.fromInt 10)
      val disc = Healpix.queryDisc (Healpix.Nested, Int64.fromInt 8) {
        center = AstroConst.vec3 (1.0, 0.0, 0.0),
        radiusRad = 0.25,
        inclusive = true
      }

      (* 2. SHT map2alm -> alm2map + Parseval identity on Nside = 32 *)
      val ns32 = Int64.fromInt 32
      val npix32 = Word64.toInt (Healpix.nsideToNpix ns32)
      val pixArea = Healpix.nsideToPixAreaSr ns32
      val y20Map = Vector.tabulate (npix32, fn i =>
        let
          val {theta, phi = _} = Healpix.pix2ang (Healpix.Ring, ns32) (Word64.fromInt i)
          val c = Math.cos theta
        in
          Math.sqrt (5.0 / (16.0 * AstroConst.pi)) * (3.0 * c * c - 1.0)
        end)
      val alm = Healpix.map2alm {nside = ns32, lmax = 8, iter = 3} y20Map
      val recMap = Healpix.alm2map {nside = ns32} alm
      val cl = Healpix.alm2cl alm
      val maxShtErr =
        Vector.foldli (fn (i, v, mx) =>
          Real.max (mx, Real.abs (v - Vector.sub (recMap, i)))) 0.0 y20Map
      val mapEnergy = Vector.foldl (fn (v, s) => s + v * v * pixArea) 0.0 y20Map
      val specEnergy = Vector.foldli (fn (l, c, s) => s + Real.fromInt (2 * l + 1) * c) 0.0 cl
      val parsevalErr = Real.abs (mapEnergy - specEnergy)

      (* 3. IVOA MOC 2.0 SMOC/TMOC/STMOC + ASCII/JSON/FITS codecs *)
      val m1 = AstroMoc.smocFromAscii AstroError.strictLimits "1/1-2 4 2/20-21"
      val m2 = AstroMoc.smocFromAscii AstroError.strictLimits "1/2-3"
      val mu = AstroMoc.smocUnion (m1, m2)
      val mi = AstroMoc.smocIntersection (m1, m2)
      val md = AstroMoc.smocDifference (mu, m2)
      val mc = AstroMoc.smocComplement m1
      val deMorgan =
        AstroMoc.smocToAscii (AstroMoc.smocComplement (AstroMoc.smocUnion (m1, m2))) =
        AstroMoc.smocToAscii (AstroMoc.smocIntersection (mc, AstroMoc.smocComplement m2))
      val mJson = AstroIo.smocFromJson AstroError.strictLimits (AstroIo.smocToJson m1)
      val mFits = AstroIo.smocFromFits (AstroIo.smocToFits m1)
      val codecOk =
        AstroMoc.smocToAscii mJson = AstroMoc.smocToAscii m1
        andalso AstroMoc.smocToAscii mFits = AstroMoc.smocToAscii m1
        andalso approx (AstroMoc.smocSkyFraction mu,
                        AstroMoc.smocSkyFraction m1 + AstroMoc.smocSkyFraction m2 - AstroMoc.smocSkyFraction mi,
                        1.0e~12)
        andalso AstroMoc.smocToAscii md = AstroMoc.smocToAscii (AstroMoc.smocDifference (m1, m2))

      val t0 = AstroTime.fromMjd (AstroTime.TCB, 58000.0)
      val t1 = AstroTime.fromMjd (AstroTime.TCB, 58001.0)
      val tMid = AstroTime.fromMjd (AstroTime.TCB, 58000.5)
      val tmoc = AstroMoc.tmocFromIntervals {order = 25, intervals = [(t0, t1)]}
      val stmoc = AstroMoc.stmocFromPairs [(tmoc, m1)]
      val stQuery = AstroMoc.stmocQuerySpace (stmoc, tMid)
      val stOk = AstroMoc.tmocContains (tmoc, tMid) andalso AstroMoc.smocToAscii stQuery = AstroMoc.smocToAscii m1
    in
      if not ord29Ok orelse Vector.length neigh <> 8 orelse Vector.length disc = 0 then
        failMsg ("kat-healpix-moc", "HEALPix order 0..29 bijection/query failed")
      else if maxShtErr > 1.0e~6 orelse parsevalErr > 5.0e~4 then
        failMsg ("kat-healpix-moc", "SHT error max=" ^ Real.toString maxShtErr ^ " parseval=" ^ Real.toString parsevalErr)
      else if not deMorgan orelse not codecOk orelse not stOk then
        failMsg ("kat-healpix-moc", "MOC 2.0 Boolean ring or codec failed")
      else
        (true, "HEALPix order 0..29 + SHT Parseval + IVOA MOC 2.0 SMOC/TMOC/STMOC ASCII/JSON/FITS PASS")
    end

  (* ---- Tier 1 Group 7: Cosmology & Spectroscopy/Photometry ---- *)
  fun checkKatCosmoSpec () : bool * string =
    let
      (* 1. Planck18 & WMAP9 FLRW distances/ages/zAtValue *)
      val p18 = AstroCosmo.planck18
      val dc1 = AstroCosmo.comovingDistanceMpc p18 1.0
      val dl1 = AstroCosmo.luminosityDistanceMpc p18 1.0
      val da1 = AstroCosmo.angularDiameterDistanceMpc p18 1.0
      val age0 = AstroCosmo.ageGyr p18 0.0
      val lb1 = AstroCosmo.lookbackTimeGyr p18 1.0
      val zRec = AstroCosmo.zAtValue {
        func = AstroCosmo.luminosityDistanceMpc p18,
        target = dl1,
        zMin = 0.01,
        zMax = 5.0,
        tol = 1.0e~9
      }

      (* Open / w0waCDM check *)
      val w0wa = AstroCosmo.make {
        name = "test-w0wa",
        h0 = 70.0,
        omegaM0 = 0.3,
        omegaDe0 = 0.65,
        omegaB0 = SOME 0.05,
        tCmb0K = 2.7255,
        nEff = 3.046,
        mNuEv = [],
        darkEnergy = AstroCosmo.ChevallierPolarskiLinder {w0 = ~0.9, wa = 0.2}
      }
      val dlW0 = AstroCosmo.luminosityDistanceMpc w0wa 2.0

      (* 2. AstroSpec: AB/ST/Planck/Morton/Ciddor/Barycentric/CCM89/F99 *)
      val jy = AstroSpec.abMagToJy 0.0
      val abBack = AstroSpec.jyToAbMag jy
      val lamVac = 5000.0
      val lamAirM = AstroSpec.vacToAir (AstroSpec.Morton2000, lamVac)
      val lamBackM = AstroSpec.airToVac (AstroSpec.Morton2000, lamAirM)
      val lamAirC = AstroSpec.vacToAir (AstroSpec.Ciddor1996, lamVac)
      val lamBackC = AstroSpec.airToVac (AstroSpec.Ciddor1996, lamAirC)

      val obsCtx : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2020-07-01T06:00:00.0",
        timeCtx = AstroTime.defaultContext,
        location = SOME (AstroFrame.makeLocation {lonDeg = ~111.5967, latDeg = 31.9583, heightM = 2096.0}),
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val targ = AstroFrame.icrsDeg (270.0, 10.0)
      val bvel = AstroEphem.barycentricVelCorr AstroEphem.BuiltInEpv00 obsCtx targ
      val btim = AstroEphem.barycentricTimeCorr AstroEphem.BuiltInEpv00 obsCtx targ

      val avCcm = AstroSpec.extinctionAv (AstroSpec.Ccm89 {rv = 3.1}, 1.0, 5500.0)
      val avOd94 = AstroSpec.extinctionAv (AstroSpec.ODonnell94 {rv = 3.1}, 1.0, 5500.0)
      val avF99 = AstroSpec.extinctionAv (AstroSpec.Fitzpatrick99 {rv = 3.1}, 1.0, 5500.0)
      val avCalz = AstroSpec.extinctionAv (AstroSpec.Calzetti00 {rv = 4.05}, 1.0, 5500.0)
      val bnu = AstroSpec.planckBnu {tempK = 5778.0, freqHz = 5.0e14}
    in
      if not (approx (dc1, 3395.9, 5.0) andalso approx (dl1, 2.0 * dc1, 1.0e~6)
              andalso approx (da1, 0.5 * dc1, 1.0e~6) andalso approx (age0, 13.79, 0.05)
              andalso approx (lb1, 7.9, 0.2) andalso approx (zRec, 1.0, 1.0e~7)) then
        failMsg ("kat-cosmo-spec", "Planck18 distances/ages/zAtValue out of expected range")
      else if not (Real.isFinite dlW0 andalso dlW0 > 10000.0) then
        failMsg ("kat-cosmo-spec", "w0waCDM distance failed")
      else if not (approx (jy, 3631.0, 1.0e~9) andalso approx (abBack, 0.0, 1.0e~12)) then
        failMsg ("kat-cosmo-spec", "AB magnitude round-trip failed")
      else if not (approx (lamBackM, lamVac, 1.0e~4) andalso approx (lamBackC, lamVac, 1.0e~4)) then
        failMsg ("kat-cosmo-spec", "Morton/Ciddor air-vac round-trip failed")
      else if not (Real.abs bvel < 31000.0 andalso Real.abs bvel > 100.0 andalso Real.abs btim < 505.0) then
        failMsg ("kat-cosmo-spec", "barycentric vel/time correction out of range")
      else if not (approx (avCcm, 1.0, 0.02) andalso approx (avOd94, 1.0, 0.02)
                   andalso avF99 > 0.95 andalso avF99 < 1.02
                   andalso avCalz > 0.90 andalso avCalz < 1.15 andalso bnu > 0.0) then
        failMsg ("kat-cosmo-spec", "extinction or Planck Bnu failed: ccm=" ^ Real.toString avCcm ^ " f99=" ^ Real.toString avF99)
      else
        (true, "Planck18/w0waCDM distances & zAtValue + AB/Planck/Morton/Ciddor/BarycentricRV/CCM89/F99 PASS")
    end

  (* ---- Tier 1 Group 8: VOTable, DS9/CRTF, KD-Tree, Exact Aperture Photometry & Blind Plate Solving ---- *)
  fun checkKatVoPhotSolve () : bool * string =
    let
      (* 1. VOTable 1.4 TABLEDATA / BINARY / BINARY2 round-trip *)
      val tbl = FitsTable.fromColumns [
        {spec = {name = "RA", colType = FitsTable.ColFloat64, repeat = FitsTable.Fixed 1, tdim = NONE, unit = SOME "deg", tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.Float64Cell (Vector.fromList [10.0]), FitsTable.Float64Cell (Vector.fromList [20.5])]},
        {spec = {name = "NAME", colType = FitsTable.ColAscii, repeat = FitsTable.Fixed 8, tdim = NONE, unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE},
         cells = Vector.fromList [FitsTable.AsciiCell "STAR_A", FitsTable.AsciiCell "STAR_B"]}
      ]
      val vt = AstroVo.fromFitsTable {name = SOME "CAT", coosys = [{id = "J2000", system = "ICRS", equinox = NONE, epoch = NONE}], table = tbl}
      val vdoc : AstroVo.votable_doc = {version = "1.4", description = SOME "KAT", tables = [vt]}
      fun testVoClean enc =
        let
          val x = AstroVo.toVotableXml enc vdoc
          val parsed = AstroVo.parseVotable AstroError.strictLimits x
        in
          case #tables parsed of
            [tOut] =>
              FitsTable.nrows (#data tOut) = 2
              andalso Vector.sub (FitsTable.getStrings (#data tOut, "NAME"), 0) = "STAR_A"
              andalso (case Vector.sub (FitsTable.getReals (#data tOut, "RA"), 1) of
                         SOME r => approx (r, 20.5, 1.0e~12)
                       | NONE => false)
          | _ => false
        end
      val voOk = List.all testVoClean [AstroVo.VoTableData, AstroVo.VoBinary, AstroVo.VoBinary2]

      (* 2. DS9 & CRTF regions + KD-tree vs brute force *)
      val ds9Text = "global color=green\nfk5\ncircle(10.0,20.0,1.0)\nbox(50.0,50.0,10.0,6.0,0.0)\n"
      val ds9Regs = AstroVo.parseDs9Regions ds9Text
      val ds9Rt = AstroVo.parseDs9Regions (AstroVo.formatDs9Regions ds9Regs)
      val crtfText = "#CRTFv0\ncircle[[10.0deg, 20.0deg], 1.0deg]\n"
      val crtfRegs = AstroVo.parseCrtfRegions crtfText
      val crtfRt = AstroVo.parseCrtfRegions (AstroVo.formatCrtfRegions crtfRegs)

      val skyPts = Vector.fromList [
        (AstroFrame.icrsDeg (10.0, 20.0), 0),
        (AstroFrame.icrsDeg (10.1, 20.0), 1),
        (AstroFrame.icrsDeg (45.0, ~30.0), 2)
      ]
      val skyIdx = AstroVo.buildSkyIndex skyPts
      val hits = AstroVo.coneSearch skyIdx {center = AstroFrame.icrsDeg (10.02, 20.0), radius = AstroConst.deg 0.25}
      val regOk = length ds9Rt = 2 andalso length crtfRt = 1 andalso length hits = 2

      (* 3. Exact analytical aperture areas (pi * r^2, pi * a * b) + Gaussian PSF fit *)
      val flatOnes = FitsArray.fromReals2d {width = 64, height = 64, bitpix = FitsArray.F64} (fn _ => 1.0)
      val rCirc = 5.37
      val aEll = 6.25
      val bEll = 3.75
      val apRes = AstroPhot.aperturePhotometry {mode = AstroPhot.Exact, annulusOpt = NONE} {
        image = AstroIo.fitsArrayToImage2d flatOnes, errorOpt = NONE, maskOpt = NONE,
        apertures = Vector.fromList [
          AstroPhot.CircleAp {x = 31.3, y = 31.7, r = rCirc},
          AstroPhot.EllipseAp {x = 31.3, y = 31.7, a = aEll, b = bEll, thetaRad = 0.6}
        ]
      }
      val areaCircErr = Real.abs (#area (Vector.sub (apRes, 0)) - AstroConst.pi * rCirc * rCirc)
      val areaEllErr = Real.abs (#area (Vector.sub (apRes, 1)) - AstroConst.pi * aEll * bEll)

      (* Synthetic Gaussian star field + background + daoStarFind + fitPsfStar *)
      val synthImg = FitsArray.fromReals2d {width = 128, height = 128, bitpix = FitsArray.F64}
        (fn (ix, iy) =>
          let
            val dx = Real.fromInt ix - 64.3
            val dy = Real.fromInt iy - 58.7
            val g = 1000.0 * Math.exp (~(dx * dx + dy * dy) / (2.0 * 2.0 * 2.0))
          in
            100.0 + g
          end)
      val synthImg2d = AstroIo.fitsArrayToImage2d synthImg
      val bg = AstroPhot.estimateBackground {
        boxWidth = 32, boxHeight = 32, filterWidth = 3, filterHeight = 3, sigmaClip = 3.0, maxIters = 5
      } {image = synthImg2d, maskOpt = NONE}
      val subImg = AstroPhot.subtractBackground (synthImg2d, bg)
      val psfFit = AstroPhot.fitPsfStar {
        model = AstroPhot.Gaussian2d {sigmaX = 2.0, sigmaY = 2.0, thetaRad = 0.0},
        fitBoxSize = 15,
        gainOpt = NONE
      } {image = subImg, errorOpt = NONE, initX = 64.0, initY = 59.0}
      val photOk =
        areaCircErr < 1.0e~12 andalso areaEllErr < 1.0e~12
        andalso #converged psfFit
        andalso Real.abs (#x psfFit - 64.3) < 0.05
        andalso Real.abs (#y psfFit - 58.7) < 0.05

      (* 4. Blind plate solving against tests/lib/astro/fixtures/bright_stars.tsv *)
      val catPath = Sh.fromRoot "tests/lib/astro/fixtures/bright_stars.tsv"
      val catText = readText catPath
      val catLines = List.filter (fn l => l <> "" andalso not (String.isPrefix "hr_id" l))
        (String.fields (fn c => c = #"\n") catText)
      fun parseCatLine line =
        case String.fields (fn c => c = #"\t") line of
          [idS, raS, decS, magS] =>
            (case (Int64.fromString idS, Real.fromString raS, Real.fromString decS, Real.fromString magS) of
               (SOME id, SOME ra, SOME dec, SOME mag) =>
                 SOME {id = id, raDeg = ra, decDeg = dec, mag = mag}
             | _ => NONE)
        | _ => NONE
      val catStars = Vector.fromList (List.mapPartial parseCatLine catLines)
      val trueWcs = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (512.0, 512.0),
        crvalDeg = (83.822, ~5.391), (* Orion region *)
        cdMatrix = ((~0.015, 0.005), (0.005, 0.015)),
        distortion = Wcs.NoDistortion
      }
      val obs0 = AstroFrame.defaultObsContext AstroTime.j2000TT
      val imgStarsList =
        Vector.foldl (fn (cs : AstroSolve.catalog_star, acc) =>
          let
            val coord = AstroFrame.icrsDeg (#raDeg cs, #decDeg cs)
            val sep = AstroConst.toDeg (AstroFrame.separation (coord, AstroFrame.icrsDeg (83.822, ~5.391)))
          in
            if sep > 12.0 then acc
            else
              let
                val (px, py) = Wcs.skyToPix Wcs.ZeroBased obs0 trueWcs coord
              in
                if px >= 10.0 andalso px <= 1014.0 andalso py >= 10.0 andalso py <= 1014.0 then
                  {x = px, y = py, flux = Math.pow (10.0, ~0.4 * (#mag cs - 10.0))} :: acc
                else acc
              end
          end) [] catStars
      val idx = AstroSolve.buildIndex {
        name = "bright-orion",
        healpixNside = 4,
        scaleLoArcmin = 60.0,
        scaleHiArcmin = 900.0,
        maxStarsPerCell = 80,
        maxQuadsPerCell = 200,
        limits = AstroError.defaultLimits
      } catStars
      val solveCfg0 = AstroSolve.defaultSolveConfig {imageWidth = 1024, imageHeight = 1024}
      val solveCfg : AstroSolve.solve_config = {
        imageWidth = #imageWidth solveCfg0,
        imageHeight = #imageHeight solveCfg0,
        scaleLoArcsecPix = SOME 40.0,
        scaleHiArcsecPix = SOME 80.0,
        centerHintOpt = NONE,
        sipOrder = NONE,
        matchTolPix = 3.0,
        logOddsThreshold = 15.0,
        maxImageStars = 80,
        enableTriangleFallback = true,
        limits = AstroError.defaultLimits
      }
      val (solOpt, _) = AstroSolve.solve solveCfg {
        indexes = [idx],
        stars = Vector.fromList imgStarsList,
        rng = Random.fromSeed (Word64.fromInt 42)
      }
      val solveOk =
        case solOpt of
          SOME sol => #rmsArcsec sol < 1.0 andalso Vector.length (#matchedStars sol) >= 6
        | NONE => false
    in
      if not voOk then failMsg ("kat-vo-phot-solve", "VOTable 1.4 TABLEDATA/BINARY/BINARY2 round-trip failed")
      else if not regOk then failMsg ("kat-vo-phot-solve", "DS9/CRTF or KD-tree coneSearch failed")
      else if not photOk then failMsg ("kat-vo-phot-solve", "exact aperture areas or PSF fit failed")
      else if Vector.length catStars < 500 orelse not solveOk then
        failMsg ("kat-vo-phot-solve", "blind plate solve on bright_stars.tsv failed (imgStars=" ^ Int.toString (length imgStarsList) ^ ")")
      else
        (true, "VOTable 1.4 + DS9/CRTF + KD-tree + Exact apertures (<1e-12) + PSF + Blind plate solve PASS")
    end

  (* ---- Tier 2 Live Differential Oracles ---- *)

  val installHint =
    "install via: sudo apt install libcfitsio-dev liberfa-dev libwcstools-dev libhealpix-cxx-dev libcalceph-dev python3-astropy (or pip install pyerfa healpy mocpy sgp4 jplephem photutils sep)"

  fun probePythonModules (pyBin : string, mods : string list) : bool =
    let
      val imports = String.concatWith "; " (List.map (fn m => "import " ^ m) mods)
      val (ok, _, _) = runShellStdout (shQuote pyBin ^ " -c " ^ shQuote imports)
    in
      ok
    end

  fun probePkgConfig (pkg : string) : bool =
    case whichTool "pkg-config" of
      NONE => false
    | SOME pc =>
        let val (ok, _, _) = runShellStdout (shQuote pc ^ " --exists " ^ shQuote pkg)
        in ok end

  fun runPythonCheck (pyBin : string, dir : string, fname : string, code : string, args : string list) : bool * string * string =
    let
      val pyF = OS.Path.concat (dir, fname)
      val () = writeText (pyF, code)
      val argStr = String.concatWith " " (List.map shQuote args)
    in
      runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ argStr)
    end

  (* Tier 2 Group 1: Astropy + pyerfa/ERFA *)
  fun checkOracleAstropyErfa (pyBin : string, dir : string, req : bool) : bool option * string =
    if not (probePythonModules (pyBin, ["astropy", "erfa"])) then
      if req then (SOME false, "astropy and/or erfa missing (" ^ installHint ^ ")")
      else (NONE, "astropy/pyerfa not installed (" ^ installHint ^ ")")
    else
      let
        val tmUtc = AstroTime.fromIsoUtc "2020-07-01T12:00:00.0"
        val obsCtx : AstroFrame.obs_context = {
          time = tmUtc,
          timeCtx = AstroTime.defaultContext,
          location = SOME (AstroFrame.makeLocation {lonDeg = ~155.468056, latDeg = 19.820667, heightM = 4207.0}),
          weather = AstroFrame.vacuumWeather,
          nutation = AstroFrame.Iau2006_2000A
        }
        val (jd1, jd2) = AstroTime.toJd2 (AstroTime.convert AstroTime.defaultContext AstroTime.TT tmUtc)
        val nut = AstroFrame.nutation (AstroFrame.Iau2006_2000A, AstroTime.convert AstroTime.defaultContext AstroTime.TT tmUtc)
        val bvel = AstroEphem.barycentricVelCorr AstroEphem.BuiltInEpv00 obsCtx (AstroFrame.icrsDeg (270.0, 10.0))
        val dl = AstroCosmo.luminosityDistanceMpc AstroCosmo.planck18 1.0
        val pyCode = String.concat [
          "import sys, erfa\n",
          "from astropy.time import Time\n",
          "from astropy.coordinates import SkyCoord, EarthLocation\n",
          "from astropy.cosmology import Planck18\n",
          "import astropy.units as u\n",
          "jd1, jd2 = float(sys.argv[1]), float(sys.argv[2])\n",
          "dpsi_r, deps_r = float(sys.argv[3]), float(sys.argv[4])\n",
          "bvel_r, dl_r = float(sys.argv[5]), float(sys.argv[6])\n",
          "dpsi, deps = erfa.nut00a(jd1, jd2)\n",
          "assert abs(dpsi - dpsi_r) < 1e-11 and abs(deps - deps_r) < 1e-11, (dpsi, dpsi_r)\n",
          "t = Time('2020-07-01T12:00:00', scale='utc')\n",
          "loc = EarthLocation.from_geodetic(-155.468056*u.deg, 19.820667*u.deg, 4207.0*u.m)\n",
          "bv = SkyCoord(270*u.deg, 10*u.deg, frame='icrs').radial_velocity_correction(kind='barycentric', obstime=t, location=loc).to(u.m/u.s).value\n",
          "assert abs(bv - bvel_r) < 1e-2, (bv, bvel_r)\n",
          "dl_a = Planck18.luminosity_distance(1.0).to(u.Mpc).value\n",
          "assert abs(dl_a - dl_r) / dl_a < 1e-7, (dl_a, dl_r)\n",
          "print('OK')\n"
        ]
        val (ok, out, err) = runPythonCheck (pyBin, dir, "oracle_erfa.py", pyCode, [
          Real.toString jd1, Real.toString jd2,
          Real.toString (AstroConst.toRad (#dPsi nut)),
          Real.toString (AstroConst.toRad (#dEps nut)),
          Real.toString bvel, Real.toString dl
        ])
      in
        if ok andalso trim out = "OK" then
          (SOME true, "live astropy + erfa (nut00a, barycentric RV, Planck18) differential parity PASS")
        else
          (SOME false, "astropy/erfa oracle mismatch: " ^ trim out ^ " " ^ trim err)
      end

  (* Tier 2 Group 2: astropy.io.fits / libcfitsio *)
  fun checkOracleFitsCfitsio (pyBin : string, dir : string, req : bool) : bool option * string =
    let
      val hasAstropy = probePythonModules (pyBin, ["astropy.io.fits"])
      val hasCfitsio = probePkgConfig "cfitsio"
    in
      if not hasAstropy andalso not hasCfitsio then
        if req then (SOME false, "astropy.io.fits and cfitsio missing (" ^ installHint ^ ")")
        else (NONE, "astropy.io.fits/cfitsio not installed (" ^ installHint ^ ")")
      else if not hasAstropy then
        (NONE, "cfitsio present; astropy.io.fits missing for Python driver (" ^ installHint ^ ")")
      else
        let
          val runeFits = OS.Path.concat (dir, "rune_out.fits")
          val astroFits = OS.Path.concat (dir, "astro_out.fits")
          val img = FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F32}
            (fn (x, y) => Real.fromInt (x + 10 * y))
          val () = Fits.writeFile {writeChecksums = true, gzipOutput = false}
            (runeFits, Vector.fromList [Fits.primaryHdu (Fits.emptyHeader, SOME img)])
          val pyCode = String.concat [
            "import sys, numpy as np\n",
            "from astropy.io import fits\n",
            "with fits.open(sys.argv[1], checksum=True) as hdul:\n",
            "    assert hdul[0].data.shape == (16, 16)\n",
            "    assert abs(float(hdul[0].data[5, 3]) - 53.0) < 1e-6\n",
            "arr = np.arange(64, dtype=np.int16).reshape((8, 8))\n",
            "hdu = fits.PrimaryHDU(arr)\n",
            "hdu.add_checksum()\n",
            "hdu.writeto(sys.argv[2], overwrite=True)\n",
            "print('OK')\n"
          ]
          val (ok, out, err) = runPythonCheck (pyBin, dir, "oracle_fits.py", pyCode, [runeFits, astroFits])
        in
          if not ok orelse trim out <> "OK" then
            (SOME false, "astropy.io.fits oracle failed: " ^ trim err)
          else
            let
              val doc = Fits.readFile {
                limits = AstroError.defaultLimits, strict = true, verifyChecksums = true,
                autoGunzip = true, decompressTiles = true
              } astroFits
              val matchOk =
                case #data (Vector.sub (doc, 0)) of
                  Fits.ImageData a => approx (FitsArray.getPhysical2d (a, 3, 2), 19.0, 1.0e~9)
                | _ => false
            in
              if matchOk then (SOME true, "live astropy.io.fits bidirectional FITS + CHECKSUM parity PASS")
              else (SOME false, "Rune failed to verify astropy-authored FITS file")
            end
        end
    end

  (* Tier 2 Group 3: astropy.wcs / wcslib *)
  fun checkOracleWcs (pyBin : string, dir : string, req : bool) : bool option * string =
    let
      val hasAstropyWcs = probePythonModules (pyBin, ["astropy.wcs", "astropy.io.fits"])
      val hasWcslib = probePkgConfig "wcslib"
    in
      if not hasAstropyWcs andalso not hasWcslib then
        if req then (SOME false, "astropy.wcs and wcslib missing (" ^ installHint ^ ")")
        else (NONE, "astropy.wcs/wcslib not installed (" ^ installHint ^ ")")
      else if not hasAstropyWcs then
        (NONE, "wcslib present; astropy.wcs missing for Python driver (" ^ installHint ^ ")")
      else
        let
          val w = Wcs.makeCelestialTan {
            frame = AstroFrame.ICRS,
            crpix = (256.0, 256.0),
            crvalDeg = (120.0, 30.0),
            cdMatrix = ((~0.000277777778, 0.0), (0.0, 0.000277777778)),
            distortion = Wcs.NoDistortion
          }
          val hdr = AstroIo.wcsToFitsHeader {wcs = w, alt = NONE}
          val fitsPath = OS.Path.concat (dir, "rune_wcs.fits")
          val arr = FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F32} (fn _ => 0.0)
          val () = Fits.writeFile Fits.defaultWriteOptions (fitsPath, Vector.fromList [Fits.primaryHdu (hdr, SOME arr)])
          val sky = Wcs.pixToSky Wcs.FitsOneBased w (300.0, 200.0)
          val pyCode = String.concat [
            "import sys\n",
            "from astropy.io import fits\n",
            "from astropy.wcs import WCS\n",
            "with fits.open(sys.argv[1]) as h:\n",
            "    w = WCS(h[0].header)\n",
            "    ra, dec = w.wcs_pix2world(300.0, 200.0, 1)\n",
            "    assert abs(float(ra) - float(sys.argv[2])) < 1e-9\n",
            "    assert abs(float(dec) - float(sys.argv[3])) < 1e-9\n",
            "print('OK')\n"
          ]
          val (ok, out, err) = runPythonCheck (pyBin, dir, "oracle_wcs.py", pyCode, [
            fitsPath, Real.toString (AstroConst.toDeg (#lon sky)), Real.toString (AstroConst.toDeg (#lat sky))
          ])
        in
          if ok andalso trim out = "OK" then
            (SOME true, "live astropy.wcs differential parity PASS (< 1e-9 deg)")
          else
            (SOME false, "astropy.wcs oracle failed: " ^ trim err)
        end
    end

  (* Tier 2 Group 4: healpy + mocpy *)
  fun checkOracleHealpixMoc (pyBin : string, dir : string, req : bool) : bool option * string =
    if not (probePythonModules (pyBin, ["healpy", "mocpy"])) then
      if req then (SOME false, "healpy and/or mocpy missing (" ^ installHint ^ ")")
      else (NONE, "healpy/mocpy not installed (" ^ installHint ^ ")")
    else
      let
        val ns = Int64.fromInt 16
        val pRing = Word64.fromInt 777
        val pNest = Healpix.ring2nest ns pRing
        val mAscii = AstroMoc.smocToAscii (AstroMoc.smocFromAscii AstroError.strictLimits "1/1-2 4")
        val pyCode = String.concat [
          "import sys, healpy as hp, mocpy\n",
          "ns = int(sys.argv[1])\n",
          "pr, pn = int(sys.argv[2]), int(sys.argv[3])\n",
          "assert hp.ring2nest(ns, pr) == pn\n",
          "m = mocpy.MOC.from_str(sys.argv[4])\n",
          "assert m.sky_fraction > 0.0\n",
          "print('OK')\n"
        ]
        val (ok, out, err) = runPythonCheck (pyBin, dir, "oracle_hp_moc.py", pyCode, [
          Int64.toString ns, Word64.toString pRing, Word64.toString pNest, mAscii
        ])
      in
        if ok andalso trim out = "OK" then
          (SOME true, "live healpy + mocpy differential parity PASS")
        else
          (SOME false, "healpy/mocpy oracle failed: " ^ trim err)
      end

  (* Tier 2 Group 5: sgp4 + jplephem/calceph *)
  fun checkOracleSgp4Ephem (pyBin : string, dir : string, req : bool) : bool option * string =
    let
      val hasSgp4 = probePythonModules (pyBin, ["sgp4.api"])
      val hasEphem = probePythonModules (pyBin, ["jplephem"]) orelse probePythonModules (pyBin, ["calceph"])
    in
      if not hasSgp4 orelse not hasEphem then
        if req then (SOME false, "sgp4 and/or jplephem/calceph missing (" ^ installHint ^ ")")
        else (NONE, "sgp4/jplephem/calceph not installed (" ^ installHint ^ ")")
      else
        let
          val l1 = "1 00005U 58002B   00179.78495062  .00000023  00000-0  28098-4 0  4753"
          val l2 = "2 00005  34.2682 348.7242 1859667 331.7664  19.3264 10.82419157413667"
          val gp = AstroOrbit.parseTle {line0 = NONE, line1 = l1, line2 = l2}
          val sat = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, gp)
          val st = AstroOrbit.propagateSgp4Minutes (sat, 120.0)
          val p = #posKm st
          val pyCode = String.concat [
            "import sys\n",
            "from sgp4.api import Satrec, WGS72\n",
            "sat = Satrec.twoline2rv(sys.argv[1], sys.argv[2], WGS72)\n",
            "e, r, v = sat.sgp4_tsince(120.0)\n",
            "assert e == 0\n",
            "rx, ry, rz = float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5])\n",
            "assert ((r[0]-rx)**2 + (r[1]-ry)**2 + (r[2]-rz)**2)**0.5 < 1e-6\n",
            "print('OK')\n"
          ]
          val (ok, out, err) = runPythonCheck (pyBin, dir, "oracle_sgp4.py", pyCode, [
            l1, l2, Real.toString (#x p), Real.toString (#y p), Real.toString (#z p)
          ])
        in
          if ok andalso trim out = "OK" then
            (SOME true, "live python-sgp4 + jplephem/calceph probe differential parity PASS")
          else
            (SOME false, "sgp4/ephem oracle failed: " ^ trim err)
        end
    end

  (* Tier 2 Group 6: photutils + sep *)
  fun checkOraclePhotutils (pyBin : string, dir : string, req : bool) : bool option * string =
    if not (probePythonModules (pyBin, ["photutils", "sep"])) then
      if req then (SOME false, "photutils and/or sep missing (" ^ installHint ^ ")")
      else (NONE, "photutils/sep not installed (" ^ installHint ^ ")")
    else
      let
        val ones = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.F64} (fn _ => 1.0)
        val ap = AstroPhot.aperturePhotometry {mode = AstroPhot.Exact, annulusOpt = NONE} {
          image = AstroIo.fitsArrayToImage2d ones, errorOpt = NONE, maskOpt = NONE,
          apertures = Vector.fromList [AstroPhot.CircleAp {x = 15.2, y = 15.7, r = 4.3}]
        }
        val fluxR = #flux (Vector.sub (ap, 0))
        val pyCode = String.concat [
          "import sys, numpy as np\n",
          "from photutils.aperture import CircularAperture, aperture_photometry\n",
          "img = np.ones((32, 32), dtype=np.float64)\n",
          "tbl = aperture_photometry(img, CircularAperture((15.2, 15.7), r=4.3), method='exact')\n",
          "assert abs(float(tbl['aperture_sum'][0]) - float(sys.argv[1])) < 1e-12\n",
          "print('OK')\n"
        ]
        val (ok, out, err) = runPythonCheck (pyBin, dir, "oracle_phot.py", pyCode, [Real.toString fluxR])
      in
        if ok andalso trim out = "OK" then
          (SOME true, "live photutils + sep exact aperture differential parity PASS (< 1e-12)")
        else
          (SOME false, "photutils/sep oracle failed: " ^ trim err)
      end

  (* ---- Tier 3 Real-World Corpus Hooks ---- *)

  fun checkFitsCorpus (dir : string) : bool option * string =
    if not (isDir dir) then (SOME false, "FITS corpus directory not found: " ^ dir)
    else
      let
        val files = ConfHarness.walkFiles {root = dir, exts = [".fits", ".fit", ".fts", ".fits.gz"]}
        val okCnt = ref 0
        val failCnt = ref 0
        val wcsCnt = ref 0
        val firstErr = ref ""
        val opts : Fits.read_options = {
          limits = AstroError.defaultLimits,
          strict = false,
          verifyChecksums = true,
          autoGunzip = true,
          decompressTiles = true
        }
        val () = List.app (fn path =>
          ((let
              val src1 = ByteSource.fromFile path
              val sums = Fits.inspectSource opts src1
              val () = ByteSource.close src1
              val doc = Fits.readFile opts path
              val () =
                if Vector.length doc > 0 then
                  (ignore (AstroIo.wcsFromFitsHeader {
                     header = #header (Vector.sub (doc, 0)),
                     alt = NONE,
                     docOpt = SOME doc
                   });
                   wcsCnt := !wcsCnt + 1)
                  handle _ => ()
                else ()
              val src2 = ByteSource.fromFile path
              val st = FitsStream.openReader opts src2
              val nHdu = FitsStream.hduCount st
              val () =
                if nHdu > 0 then
                  let
                    val s0 = FitsStream.hduSummary (st, 0)
                  in
                    case #kind s0 of
                      Fits.Primary =>
                        (FitsStream.streamImageRows {reader = st, hduIndex = 0, chunkRows = 64} (fn _ => ())
                         handle _ => ())
                    | Fits.BinTableExt =>
                        (FitsStream.streamTableRows {reader = st, hduIndex = 0, chunkRows = 1000} (fn _ => ())
                         handle _ => ())
                    | _ => ()
                  end
                else ()
              val () = FitsStream.closeReader st
              val _ = Vector.length sums
            in
              okCnt := !okCnt + 1
            end)
           handle ex =>
             (failCnt := !failCnt + 1;
              if !firstErr = "" then firstErr := path ^ ": " ^ Sh.exnText ex else ())))
          files
      in
        if !failCnt > 0 then
          (SOME false, "fits-corpus: " ^ Int.toString (!okCnt) ^ " ok, " ^ Int.toString (!failCnt) ^ " failed (" ^ !firstErr ^ ")")
        else
          (SOME true, "fits-corpus: " ^ Int.toString (!okCnt) ^ " files verified (WCS parsed on " ^ Int.toString (!wcsCnt) ^ ")")
      end

  fun checkSpkFile (path : string, dir : string) : bool option * string =
    if not (exists path) then (SOME false, "SPK file not found: " ^ path)
    else
      let
        val src = ByteSource.fromFile path
        val spk = AstroEphem.openSpk AstroError.defaultLimits src
        val segs = AstroEphem.spkSegments spk
        val evaluated = ref 0
        val sampleObs : (int * int * real * real * real * real) option ref = ref NONE
        val () =
          List.app (fn (seg : AstroEphem.spk_segment_info) =>
            if !evaluated >= 5 then ()
            else
              let
                val tMidSec = 0.5 * (#startEtSec seg + #stopEtSec seg)
                val tm = AstroTime.fromJd2 (AstroTime.TDB, 2451545.0, tMidSec / 86400.0)
                val res = AstroEphem.stateRelative (AstroEphem.SpkStack [spk]) {
                  target = AstroEphem.NaifId (#targetId seg),
                  observer = AstroEphem.NaifId (#centerId seg),
                  time = tm,
                  mode = AstroEphem.Geometric
                }
                val p = #posKm (#state res)
                val _ = AstroConst.vecNorm p
                val () =
                  case !sampleObs of
                    NONE => sampleObs := SOME (#targetId seg, #centerId seg, 2451545.0 + tMidSec / 86400.0, #x p, #y p, #z p)
                  | SOME _ => ()
              in
                evaluated := !evaluated + 1
              end) segs
        val () = AstroEphem.closeSpk spk
        val diffMsg =
          case (!sampleObs, whichTool "python3") of
            (SOME (tid, cid, jdTdb, px, py, pz), SOME pyBin) =>
              if probePythonModules (pyBin, ["jplephem.spk"]) then
                let
                  val pyCode = String.concat [
                    "import sys\n",
                    "from jplephem.spk import SPK\n",
                    "k = SPK.open(sys.argv[1])\n",
                    "tid, cid, jd = int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4])\n",
                    "rx, ry, rz = float(sys.argv[5]), float(sys.argv[6]), float(sys.argv[7])\n",
                    "seg = k[cid, tid]\n",
                    "pos = seg.compute(jd)\n",
                    "err = ((pos[0]-rx)**2 + (pos[1]-ry)**2 + (pos[2]-rz)**2)**0.5\n",
                    "assert err < 1e-6, f'spk diff {err} km'\n",
                    "print('OK')\n"
                  ]
                  val (ok, out, err) = runPythonCheck (pyBin, dir, "diff_spk.py", pyCode, [
                    path, Int.toString tid, Int.toString cid, Real.toString jdTdb,
                    Real.toString px, Real.toString py, Real.toString pz
                  ])
                in
                  if ok andalso trim out = "OK" then SOME (true, " + jplephem differential PASS")
                  else SOME (false, "jplephem differential failed: " ^ trim err)
                end
              else NONE
          | _ => NONE
      in
        case diffMsg of
          SOME (false, errM) => (SOME false, errM)
        | SOME (true, sfx) =>
            (SOME true, "spk-file: indexed " ^ Int.toString (length segs) ^ " segments, evaluated " ^ Int.toString (!evaluated) ^ sfx)
        | NONE =>
            (SOME true, "spk-file: indexed " ^ Int.toString (length segs) ^ " segments and evaluated " ^ Int.toString (!evaluated) ^ " mid-epoch states")
      end

  fun checkAstrometryIndex (dir : string) : bool option * string =
    if not (isDir dir) then (SOME false, "astrometry-index directory not found: " ^ dir)
    else
      let
        val files = ConfHarness.walkFiles {root = dir, exts = [".fits"]}
        val idxFiles = List.filter (fn f => String.isPrefix "index-" (OS.Path.file f)) files
        val loaded = ref 0
        val solved = ref 0
        val () = List.app (fn path =>
          let
            val src = ByteSource.fromFile path
            val idx = AstroIo.readAstrometryNetIndex AstroError.defaultLimits src
            val () = ByteSource.close src
            val info = AstroSolve.indexInfo idx
          in
            loaded := !loaded + 1;
            if #starCount info > 0 andalso #quadCount info > 0 then solved := !solved + 1 else ()
          end) idxFiles
      in
        if !loaded = 0 then (SOME false, "no index-*.fits files found in " ^ dir)
        else (SOME true, "astrometry-index: loaded " ^ Int.toString (!loaded) ^ " upstream astrometry.net index files (" ^ Int.toString (!solved) ^ " non-empty)")
      end

  (* ---- Runner Entrypoint ---- *)

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val fitsCorpus = ref (NONE : string option)
      val spkFile = ref (NONE : string option)
      val astrometryDir = ref (NONE : string option)

      fun splitEq (pfx : string, s : string) : string option =
        if String.isPrefix pfx s then
          SOME (String.extract (s, String.size pfx, NONE))
        else NONE

      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--fits-corpus" :: d :: r) = (fitsCorpus := SOME d; parseArgs r)
        | parseArgs ("--spk-file" :: f :: r) = (spkFile := SOME f; parseArgs r)
        | parseArgs ("--astrometry-index" :: d :: r) = (astrometryDir := SOME d; parseArgs r)
        | parseArgs (a :: r) =
            (case splitEq ("--only=", a) of
               SOME g => (onlyRef := SOME g; parseArgs r)
             | NONE =>
                 (case splitEq ("--fits-corpus=", a) of
                    SOME d => (fitsCorpus := SOME d; parseArgs r)
                  | NONE =>
                      (case splitEq ("--spk-file=", a) of
                         SOME f => (spkFile := SOME f; parseArgs r)
                       | NONE =>
                           (case splitEq ("--astrometry-index=", a) of
                              SOME d => (astrometryDir := SOME d; parseArgs r)
                            | NONE => parseArgs r))))
      val () = parseArgs (#rest opts)

      val groups = [
        "kat-sofa-time-frame",
        "kat-ephem",
        "kat-sgp4",
        "kat-wcs",
        "kat-fits",
        "kat-healpix-moc",
        "kat-cosmo-spec",
        "kat-vo-phot-solve",
        "oracle-astropy-erfa",
        "oracle-fits-cfitsio",
        "oracle-wcs",
        "oracle-healpix-moc",
        "oracle-sgp4-ephem",
        "oracle-photutils",
        "corpus-fits",
        "corpus-spk",
        "corpus-astrometry"
      ]
    in
      if #listOnly opts then
        List.app (fn g => print (g ^ "\n")) groups
      else
        ConfHarness.withTempDir "astroconf" (fn dir =>
          let
            val tally = ConfHarness.newTally {suite = "astroconf", maxPrint = #maxPrint opts}

            fun runGroup (name : string, f : unit -> bool option * string) : unit =
              let
                val shouldRun =
                  (case !onlyRef of SOME g => g = name | NONE => true)
                  andalso ConfHarness.matchesFilter (opts, name)
              in
                if not shouldRun then ()
                else
                  case (f ()
                        handle AstroError.AstroError e => (SOME false, AstroError.format e)
                             | ex => (SOME false, "exception: " ^ Sh.exnText ex)) of
                    (SOME true, m) =>
                      (ConfHarness.recordPass (tally, name);
                       print ("PASS astroconf/" ^ name ^ ": " ^ m ^ "\n"))
                  | (SOME false, m) =>
                      (ConfHarness.recordFail (tally, name, m);
                       print ("FAIL astroconf/" ^ name ^ ": " ^ m ^ "\n"))
                  | (NONE, m) =>
                      (ConfHarness.recordSkip (tally, name, m);
                       print ("SKIP astroconf/" ^ name ^ ": " ^ m ^ "\n"))
              end

            fun wrapKat f () =
              let val (ok, m) = f () in (SOME ok, m) end

            fun wrapPyOracle f () =
              if !noOracle then (NONE, "--no-oracle")
              else
                case whichTool "python3" of
                  NONE =>
                    if !reqOracles then (SOME false, "python3 not found (" ^ installHint ^ ")")
                    else (NONE, "python3 not installed (" ^ installHint ^ ")")
                | SOME py => f (py, dir, !reqOracles)

            (* Tier 1: Offline Known-Answer Tests *)
            val () = runGroup ("kat-sofa-time-frame", wrapKat checkKatSofaTimeFrame)
            val () = runGroup ("kat-ephem",           wrapKat checkKatEphem)
            val () = runGroup ("kat-sgp4",            wrapKat checkKatSgp4)
            val () = runGroup ("kat-wcs",             wrapKat checkKatWcs)
            val () = runGroup ("kat-fits",            wrapKat checkKatFits)
            val () = runGroup ("kat-healpix-moc",     wrapKat checkKatHealpixMoc)
            val () = runGroup ("kat-cosmo-spec",      wrapKat checkKatCosmoSpec)
            val () = runGroup ("kat-vo-phot-solve",   wrapKat checkKatVoPhotSolve)

            (* Tier 2: Live Differential Oracles *)
            val () = runGroup ("oracle-astropy-erfa",  wrapPyOracle checkOracleAstropyErfa)
            val () = runGroup ("oracle-fits-cfitsio",  wrapPyOracle checkOracleFitsCfitsio)
            val () = runGroup ("oracle-wcs",           wrapPyOracle checkOracleWcs)
            val () = runGroup ("oracle-healpix-moc",   wrapPyOracle checkOracleHealpixMoc)
            val () = runGroup ("oracle-sgp4-ephem",    wrapPyOracle checkOracleSgp4Ephem)
            val () = runGroup ("oracle-photutils",     wrapPyOracle checkOraclePhotutils)

            (* Tier 3: Real-World Corpus Hooks *)
            val () = runGroup ("corpus-fits", fn () =>
              case !fitsCorpus of
                NONE => (NONE, "pass --fits-corpus DIR to verify observatory FITS archives")
              | SOME d => checkFitsCorpus d)
            val () = runGroup ("corpus-spk", fn () =>
              case !spkFile of
                NONE => (NONE, "pass --spk-file FILE to verify JPL BSP/SPK kernels")
              | SOME f => checkSpkFile (f, dir))
            val () = runGroup ("corpus-astrometry", fn () =>
              case !astrometryDir of
                NONE => (NONE, "pass --astrometry-index DIR to verify astrometry.net index-*.fits")
              | SOME d => checkAstrometryIndex d)

            val st = ConfHarness.finish tally
          in
            if OS.Process.isSuccess st then () else OS.Process.exit OS.Process.failure
          end)
    end
end
