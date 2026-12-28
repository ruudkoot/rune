(* libraries: test/unit test/property calendar io xml json astro astro/io astro/ephem *)
(* Unit and QuickCheck property tests for AstroEphem and AstroOrbit. *)
structure AstroEphemOrbitTests =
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

  (* ---- Pure-Basis Binary Helpers for Synthetic SPK & JPL DE ---- *)

  fun putStr (arr : Word8Array.array, off : int, s : string) : unit =
    CharVector.appi (fn (i, c) =>
      Word8Array.update (arr, off + i, Word8.fromInt (Char.ord c))) s

  fun putI32 (big : bool) (arr : Word8Array.array, off : int, v : int) : unit =
    let
      val w = Word32.fromInt v
      fun byteAt shift = Word8.fromLargeWord (Word32.toLargeWord (Word32.andb (Word32.>> (w, shift), 0wxFF)))
    in
      if big then (
        Word8Array.update (arr, off, byteAt 0w24);
        Word8Array.update (arr, off + 1, byteAt 0w16);
        Word8Array.update (arr, off + 2, byteAt 0w8);
        Word8Array.update (arr, off + 3, byteAt 0w0)
      ) else (
        Word8Array.update (arr, off, byteAt 0w0);
        Word8Array.update (arr, off + 1, byteAt 0w8);
        Word8Array.update (arr, off + 2, byteAt 0w16);
        Word8Array.update (arr, off + 3, byteAt 0w24)
      )
    end

  fun putF64 (big : bool) (arr : Word8Array.array, off : int, r : real) : unit =
    let
      val tmp = Word8Array.array (8, 0w0)
      val _ = if big then PackRealBig.update (tmp, 0, r) else PackRealLittle.update (tmp, 0, r)
      fun copy i =
        if i >= 8 then ()
        else (Word8Array.update (arr, off + i, Word8Array.sub (tmp, i)); copy (i + 1))
    in
      copy 0
    end

  (* Build a valid synthetic DAF/SPK binary file from a list of segments:
     (targetId, centerId, frameId, dataType, startEt, stopEt, desc, payloadDoubles). *)
  fun buildSyntheticSpk (big : bool, segs : (int * int * int * int * real * real * string * real list) list,
                         cyclicRecord : bool) : Word8Vector.vector =
    let
      (* Record 1 (0..1023): File record
         Record 2 (1024..2047): Summary record (max 25 segs here)
         Record 3 (2048..3071): Name record
         Record 4+ (3072..): Data words (1-based DAF word address starts at 385) *)
      val nSeg = List.length segs
      val totalPayloadWords = List.foldl (fn ((_, _, _, _, _, _, _, ds), acc) => acc + List.length ds) 0 segs
      val dataBytes = totalPayloadWords * 8
      val totalBytes = 3072 + ((dataBytes + 1023) div 1024) * 1024
      val arr = Word8Array.array (totalBytes, 0w0)

      val _ = putStr (arr, 0, "DAF/SPK ")
      val _ = putI32 big (arr, 8, 2)   (* ND = 2 *)
      val _ = putI32 big (arr, 12, 6)  (* NI = 6 *)
      val _ = putStr (arr, 16, "SYNTHETIC SPK TEST")
      val _ = putI32 big (arr, 76, 2)  (* FWARD = 2 *)
      val _ = putI32 big (arr, 80, 2)  (* BWARD = 2 *)
      val _ = putI32 big (arr, 84, 385 + totalPayloadWords) (* FREE *)
      val _ = putStr (arr, 88, if big then "BIG-IEEE" else "LTL-IEEE")

      (* Record 2: Summary record *)
      val _ = putF64 big (arr, 1024, if cyclicRecord then 2.0 else 0.0) (* NEXT *)
      val _ = putF64 big (arr, 1032, 0.0) (* PREV *)
      val _ = putF64 big (arr, 1040, Real.fromInt nSeg) (* NSUM *)

      fun emitSegs ([], _, _) = ()
        | emitSegs ((tid, cid, fid, dtype, sEt, eEt, desc, ds) :: rest, i, wordAddr) =
            let
              val sOff = 1048 + i * 40
              val nOff = 2048 + i * 40
              val endAddr = wordAddr + List.length ds - 1
              val _ = putF64 big (arr, sOff, sEt)
              val _ = putF64 big (arr, sOff + 8, eEt)
              val _ = putI32 big (arr, sOff + 16, tid)
              val _ = putI32 big (arr, sOff + 20, cid)
              val _ = putI32 big (arr, sOff + 24, fid)
              val _ = putI32 big (arr, sOff + 28, dtype)
              val _ = putI32 big (arr, sOff + 32, wordAddr)
              val _ = putI32 big (arr, sOff + 36, endAddr)
              val shortDesc = if String.size desc > 40 then String.substring (desc, 0, 40) else desc
              val _ = putStr (arr, nOff, shortDesc)
              fun writeDoubles ([], _) = ()
                | writeDoubles (d :: dr, wa) = (
                    putF64 big (arr, (wa - 1) * 8, d);
                    writeDoubles (dr, wa + 1)
                  )
              val _ = writeDoubles (ds, wordAddr)
            in
              emitSegs (rest, i + 1, endAddr + 1)
            end
      val _ = emitSegs (segs, 0, 385)
    in
      Word8Array.vector arr
    end

  (* Build payload lists for each of SPK Types 1, 2, 3, 5, 8, 9, 12, 13, 20, 21
     encoding a simple smooth test trajectory around r = (10000 + 2*t, 20000 - t, 5000 + 0.5*t) km. *)
  fun makeType2Payload (t0, intLen) =
    (* 1 record: mid, radius, 2 coeffs per axis: c0 = pos(mid), c1 = vel * radius *)
    let
      val mid = t0 + 0.5 * intLen
      val rad = 0.5 * intLen
      val px0 = 10000.0 + 2.0 * mid
      val py0 = 20000.0 - 1.0 * mid
      val pz0 = 5000.0 + 0.5 * mid
    in
      [mid, rad, px0, 2.0 * rad, py0, ~1.0 * rad, pz0, 0.5 * rad,
       t0, intLen, 8.0, 1.0]
    end

  fun makeType3Payload (t0, intLen) =
    let
      val mid = t0 + 0.5 * intLen
      val rad = 0.5 * intLen
      val px0 = 10000.0 + 2.0 * mid
      val py0 = 20000.0 - 1.0 * mid
      val pz0 = 5000.0 + 0.5 * mid
    in
      [mid, rad,
       px0, 2.0 * rad, py0, ~1.0 * rad, pz0, 0.5 * rad,
       2.0, 0.0, ~1.0, 0.0, 0.5, 0.0,
       t0, intLen, 14.0, 1.0]
    end

  fun makeType5Payload (gm, t0, t1) =
    (* 2 two-body states propagated from a single Keplerian circular orbit at t0 *)
    let
      val r0 = 10000.0
      val v0 = Math.sqrt (gm / r0)
      val st0 : AstroOrbit.state = {
        posKm = AstroConst.vec3 (r0, 0.0, 0.0),
        velKmS = AstroConst.vec3 (0.0, v0, 0.0)
      }
      val st1 = AstroOrbit.propagateKepler {muKm3S2 = gm, state = st0, dtSec = t1 - t0}
      fun flat {posKm = p, velKmS = v} = [#x p, #y p, #z p, #x v, #y v, #z v]
    in
      flat st0 @ flat st1 @ [t0, t1, gm, 2.0]
    end

  fun makeType8Payload (t0, step) =
    let
      fun st i =
        let val t = t0 + Real.fromInt i * step
        in [10000.0 + 2.0 * t, 20000.0 - t, 5000.0 + 0.5 * t, 2.0, ~1.0, 0.5] end
    in
      st 0 @ st 1 @ st 2 @ st 3 @ [t0, step, 1.0, 4.0]
    end

  fun makeType9Payload (t0, step) =
    let
      val ts = [t0, t0 + step, t0 + 2.5 * step, t0 + 4.0 * step]
      fun st t = [10000.0 + 2.0 * t, 20000.0 - t, 5000.0 + 0.5 * t, 2.0, ~1.0, 0.5]
    in
      List.concat (List.map st ts) @ ts @ [1.0, 4.0]
    end

  fun makeType12Payload (t0, step) =
    let
      fun st i =
        let val t = t0 + Real.fromInt i * step
        in [10000.0 + 2.0 * t, 20000.0 - t, 5000.0 + 0.5 * t, 2.0, ~1.0, 0.5] end
    in
      st 0 @ st 1 @ st 2 @ st 3 @ [t0, step, 3.0, 4.0]
    end

  fun makeType13Payload (t0, step) =
    let
      val ts = [t0, t0 + step, t0 + 2.5 * step, t0 + 4.0 * step]
      fun st t = [10000.0 + 2.0 * t, 20000.0 - t, 5000.0 + 0.5 * t, 2.0, ~1.0, 0.5]
    in
      List.concat (List.map st ts) @ ts @ [3.0, 4.0]
    end

  fun makeType20Payload (t0, intDays) =
    (* dscale=1000, tscale=1, initJd=2451545.0, initFr=0.0, intLen=intDays, rsize=9 (ncoeff=2), n=1 *)
    let
      val jd0 = 2451545.0 + t0 / 86400.0
      val midDays = 0.5 * intDays
      val midEt = t0 + midDays * 86400.0
      val dscale = 1000.0
      val pxMid = (10000.0 + 2.0 * midEt) / dscale
      val pyMid = (20000.0 - 1.0 * midEt) / dscale
      val pzMid = (5000.0 + 0.5 * midEt) / dscale
    in
      [
        2.0 / dscale, 0.0, pxMid,
        ~1.0 / dscale, 0.0, pyMid,
        0.5 / dscale, 0.0, pzMid,
        dscale, 1.0, jd0, 0.0, intDays, 9.0, 1.0
      ]
    end

  fun makeType1or21Payload (isType21 : bool, tl : real) =
    (* Constant velocity motion: refPos + delta * refVel, with kqmax1 = 2, kq = 0 *)
    let
      val dlSize = if isType21 then 3 else 15
      val recSize = 4 * dlSize + 11
      val arr = Array.array (recSize, 0.0)
      val _ = Array.update (arr, 0, tl)
      val _ = Array.update (arr, 1, 100.0) (* g1 *)
      val _ = Array.update (arr, 2, 200.0) (* g2 *)
      val _ = Array.update (arr, dlSize + 1, 10000.0 + 2.0 * tl)
      val _ = Array.update (arr, dlSize + 2, 2.0)
      val _ = Array.update (arr, dlSize + 3, 20000.0 - 1.0 * tl)
      val _ = Array.update (arr, dlSize + 4, ~1.0)
      val _ = Array.update (arr, dlSize + 5, 5000.0 + 0.5 * tl)
      val _ = Array.update (arr, dlSize + 6, 0.5)
      val _ = Array.update (arr, 4 * dlSize + 7, 2.0) (* kqmax1 = 2 -> mq2 = 0 *)
      val _ = Array.update (arr, 4 * dlSize + 8, 0.0)
      val _ = Array.update (arr, 4 * dlSize + 9, 0.0)
      val _ = Array.update (arr, 4 * dlSize + 10, 0.0)
      val recList = List.tabulate (recSize, fn i => Array.sub (arr, i))
    in
      if isType21 then recList @ [tl, Real.fromInt dlSize, 1.0]
      else recList @ [tl, 1.0]
    end

  (* ---- Synthetic JPL DE440 Builder ---- *)

  fun buildSyntheticJplDe440 () : Word8Vector.vector =
    let
      (* 12 primary bodies (indices 0..11) + ipt12 (index 12) = 13 IPT triples.
         Let's keep ncf=2, nsub=1, 3 components per body (except body 11 nutations = 2 comps).
         Words 1..2 are block t0, t1. Body 0 starts at word 3. *)
      val ncf = 30
      val nsub = 1
      val stride = 3 * ncf * nsub (* 90 words per body *)
      val ncoeff = 2 + 13 * stride
      val recBytes = ncoeff * 8
      val startJd = 2451540.0
      val stepDays = 32.0
      val stopJd = 2451572.0
      val totalBytes = 3 * recBytes
      val arr = Word8Array.array (totalBytes, 0w0)
      val big = false
      val _ = putStr (arr, 0, "JPL Planetary Ephemeris DE440/LE440")
      val _ = putF64 big (arr, 2652, startJd)
      val _ = putF64 big (arr, 2660, stopJd)
      val _ = putF64 big (arr, 2668, stepDays)
      val _ = putI32 big (arr, 2676, 3) (* ncon *)
      val _ = putF64 big (arr, 2680, 149597870.7) (* AU km *)
      val _ = putF64 big (arr, 2688, 81.300568) (* EMRAT *)
      fun writeIpt (idx, off1, nc, ns) =
        let
          val base = if idx < 12 then 2696 + idx * 12 else 2844
        in
          putI32 big (arr, base, off1);
          putI32 big (arr, base + 4, nc);
          putI32 big (arr, base + 8, ns)
        end
      val _ = List.tabulate (13, fn i => writeIpt (i, 3 + i * stride, ncf, nsub))
      val _ = putI32 big (arr, 2840, 440) (* DE440 *)

      (* Block 0 starts at 2 * recBytes *)
      val bOff = 2 * recBytes
      val _ = putF64 big (arr, bOff, startJd)
      val _ = putF64 big (arr, bOff + 8, stopJd)
      (* Populate EMB (index 2 -> off1 = 3 + 2*6 = 15) at ~ (1.496e8, 0, 0) km *)
      val embWord = 3 + 2 * stride
      val _ = putF64 big (arr, bOff + (embWord - 1) * 8, 1.496e8)
      (* Populate Moon geocentric (index 9 -> off1 = 3 + 9*6 = 57) at ~ (384400, 0, 0) km *)
      val moonWord = 3 + 9 * stride
      val _ = putF64 big (arr, bOff + (moonWord - 1) * 8, 384400.0)
      (* Populate Sun (index 10 -> off1 = 3 + 10*6 = 63) at ~ (0, 0, 0) km *)
      val sunWord = 3 + 10 * stride
      val _ = putF64 big (arr, bOff + (sunWord - 1) * 8, 1000.0)
    in
      ignore startJd;
      Word8Array.vector arr
    end

  (* ---- AstroEphem Tests ---- *)

  fun testEpv00AndBuiltInFull () =
    let
      val j2kTdb = AstroTime.j2000TDB
      val {heliocentric, barycentric} = AstroEphem.epv00 j2kTdb
      val rHel = AstroConst.vecNorm (#pos heliocentric)
      val vHelKmS = AstroConst.vecNorm (#vel heliocentric) * (AstroConst.auMeters / 1000.0) / 86400.0
      val baryDiff = AstroConst.vecNorm (AstroConst.vecSub (#pos barycentric, #pos heliocentric))

      val stMars = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Mars,
        observer = AstroEphem.Earth,
        time = j2kTdb,
        mode = AstroEphem.Geometric
      }
      val stMarsLt = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Mars,
        observer = AstroEphem.Earth,
        time = j2kTdb,
        mode = AstroEphem.LightTime
      }
      val stMoon = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Moon,
        observer = AstroEphem.Earth,
        time = j2kTdb,
        mode = AstroEphem.Geometric
      }
      val rMoonKm = AstroConst.vecNorm (#posKm (#state stMoon))
      val stPluto = AstroEphem.stateRelative AstroEphem.BuiltInFull {
        target = AstroEphem.Pluto,
        observer = AstroEphem.SolarSystemBarycenter,
        time = j2kTdb,
        mode = AstroEphem.Geometric
      }
      val rPlutoAu = AstroConst.vecNorm (#posKm (#state stPluto)) * 1000.0 / AstroConst.auMeters

      val loc = AstroFrame.makeLocation {lonDeg = ~70.7366, latDeg = ~30.2407, heightM = 2737.0}
      val obsCtx : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2024-06-15T04:00:00.000",
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val skySun = AstroEphem.skyPosition AstroEphem.BuiltInFull obsCtx AstroEphem.Apparent AstroEphem.Sun
      val physVenus = AstroEphem.physicalEphem AstroEphem.BuiltInFull obsCtx AstroEphem.Venus
      val physMoon = AstroEphem.physicalEphem AstroEphem.BuiltInFull obsCtx AstroEphem.Moon
      val bodies = [
        AstroEphem.Mercury, AstroEphem.Venus, AstroEphem.Earth, AstroEphem.Mars,
        AstroEphem.Jupiter, AstroEphem.Saturn, AstroEphem.Uranus, AstroEphem.Neptune
      ]
      val allPlanetsFinite =
        List.all (fn b =>
          let
            val res = AstroEphem.stateRelative AstroEphem.BuiltInFull {
              target = b, observer = AstroEphem.Sun, time = j2kTdb, mode = AstroEphem.Geometric
            }
            val r = AstroConst.vecNorm (#posKm (#state res))
          in
            Real.isFinite r andalso r > 4.0e7 andalso r < 6.0e9
          end) bodies
    in
      check ("epv00 Earth perihelion ~0.983 AU and ~30.29 km/s",
        approx (0.002, rHel, 0.9833)
        andalso approx (0.2, vHelKmS, 30.29)
        andalso baryDiff > 0.001 andalso baryDiff < 0.02);
      check ("BuiltInFull all 8 planets finite heliocentric radii", allPlanetsFinite);
      check ("BuiltInFull Moon distance ~384400 km",
        rMoonKm > 350000.0 andalso rMoonKm < 410000.0);
      check ("BuiltInFull Pluto heliocentric ~30 AU",
        rPlutoAu > 28.0 andalso rPlutoAu < 50.0);
      check ("Mars lightTimeSec ~ distance / c",
        #lightTimeSec stMarsLt > 100.0 andalso #lightTimeSec stMars > 100.0);
      check ("skyPosition Sun ~1 AU",
        approx (0.03, #distanceAu skySun, 1.016));
      check ("physicalEphem Venus and Moon valid",
        #illuminatedFraction physVenus >= 0.0 andalso #illuminatedFraction physVenus <= 1.0
        andalso #illuminatedFraction physMoon >= 0.0 andalso #illuminatedFraction physMoon <= 1.0
        andalso AstroConst.toArcsec (#angularDiameter physMoon) > 1600.0
        andalso Option.isSome (#apparentMag physVenus))
    end

  fun testPhenomena () =
    let
      val loc = AstroFrame.makeLocation {lonDeg = 0.0, latDeg = 51.477, heightM = 0.0}
      val tStart = AstroTime.fromIsoUtc "2024-06-20T00:00:00.000"
      val tStop = AstroTime.fromIsoUtc "2024-06-21T00:00:00.000"
      val obsCtx : AstroFrame.obs_context = {
        time = tStart,
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val sunEvents = AstroEphem.findRiseSetTransit AstroEphem.BuiltInFull obsCtx {
        body = AstroEphem.Sun,
        horizon = AstroEphem.StandardRefracted,
        start = tStart,
        stop = tStop
      }
      val civilEvents = AstroEphem.findRiseSetTransit AstroEphem.BuiltInFull obsCtx {
        body = AstroEphem.Sun,
        horizon = AstroEphem.CivilTwilight,
        start = tStart,
        stop = tStop
      }
      val hasRise = List.exists (fn e => #kind e = AstroEphem.Rise) sunEvents
      val hasSet = List.exists (fn e => #kind e = AstroEphem.Set) sunEvents
      val hasTransit = List.exists (fn e => #kind e = AstroEphem.UpperTransit) sunEvents

      val tPhase0 = AstroTime.fromIsoUtc "2024-04-01T00:00:00.000"
      val pNew = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull AstroTime.defaultContext {
        phase = AstroEphem.NewMoon, after = tPhase0
      }
      val pFq = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull AstroTime.defaultContext {
        phase = AstroEphem.FirstQuarter, after = pNew
      }
      val pFull = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull AstroTime.defaultContext {
        phase = AstroEphem.FullMoon, after = pFq
      }
      val pLq = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull AstroTime.defaultContext {
        phase = AstroEphem.LastQuarter, after = pFull
      }
      val pNextNew = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull AstroTime.defaultContext {
        phase = AstroEphem.NewMoon, after = AstroTime.addDays (pNew, 1.0)
      }
      val synodicDays = AstroTime.diffDays AstroTime.defaultContext (pNextNew, pNew)

      val eclList = AstroEphem.findEclipses AstroEphem.BuiltInFull AstroTime.defaultContext {
        start = AstroTime.fromIsoUtc "2024-03-01T00:00:00.000",
        stop = AstroTime.fromIsoUtc "2024-05-01T00:00:00.000"
      }
      val hasApril8Total =
        List.exists (fn e =>
          (#kind e = AstroEphem.SolarTotal orelse #kind e = AstroEphem.SolarHybrid)
          andalso #magnitude e >= 1.0) eclList
    in
      check ("findRiseSetTransit finds Sun rise, upper transit, and set",
        hasRise andalso hasSet andalso hasTransit andalso List.length civilEvents >= 2);
      check ("nextMoonPhase chronological and ~29.53 day synodic month",
        AstroTime.compare AstroTime.defaultContext (pNew, pFq) = LESS
        andalso AstroTime.compare AstroTime.defaultContext (pFq, pFull) = LESS
        andalso AstroTime.compare AstroTime.defaultContext (pFull, pLq) = LESS
        andalso approx (1.5, synodicDays, 29.53));
      check ("findEclipses detects April 2024 total solar eclipse",
        List.length eclList >= 1 andalso hasApril8Total)
    end

  fun testSyntheticSpkDeAndTextKernels () =
    let
      val t0 = 0.0
      val t1 = 1000.0
      val step = 200.0
      val tQuery = AstroTime.addSeconds (AstroTime.j2000TDB, 300.0)
      val expPos = AstroConst.vec3 (10000.0 + 2.0 * 300.0, 20000.0 - 300.0, 5000.0 + 0.5 * 300.0)

      val segs1 = [
        (2001, 399, 1, 1, t0, t1, "T1", makeType1or21Payload (false, 250.0)),
        (2002, 399, 1, 2, t0, t1, "T2", makeType2Payload (t0, 1000.0)),
        (2003, 399, 1, 3, t0, t1, "T3", makeType3Payload (t0, 1000.0)),
        (2005, 399, 1, 5, t0, t1, "T5", makeType5Payload (398600.4, t0, t1)),
        (2008, 399, 1, 8, t0, t1, "T8", makeType8Payload (t0, step)),
        (2009, 399, 1, 9, t0, t1, "T9", makeType9Payload (t0, step)),
        (2012, 399, 1, 12, t0, t1, "T12", makeType12Payload (t0, step)),
        (2013, 399, 1, 13, t0, t1, "T13", makeType13Payload (t0, step)),
        (2020, 399, 1, 20, t0, t1, "T20", makeType20Payload (t0, 1000.0 / 86400.0)),
        (2021, 399, 1, 21, t0, t1, "T21", makeType1or21Payload (true, 250.0))
      ]
      val spkBytesLE = buildSyntheticSpk (false, segs1, false)
      val spkBytesBE = buildSyntheticSpk (true, [(2002, 399, 1, 2, t0, t1, "BE-T2", makeType2Payload (t0, 1000.0))], false)
      val spkBytesChain = buildSyntheticSpk (false, [(3001, 2002, 1, 2, t0, t1, "CHAIN", makeType2Payload (t0, 1000.0))], false)
      val spkCyclicDaf = buildSyntheticSpk (false, [(2002, 399, 1, 2, t0, t1, "CYC", makeType2Payload (t0, 1000.0))], true)
      val spkCyclicChain = buildSyntheticSpk (false, [
        (4001, 4002, 1, 2, t0, t1, "C1", makeType2Payload (t0, 1000.0)),
        (4002, 4001, 1, 2, t0, t1, "C2", makeType2Payload (t0, 1000.0))
      ], false)

      val kLE = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkBytesLE)
      val kBE = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkBytesBE)
      val kChain = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkBytesChain)
      val kCyc = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkCyclicChain)

      val linearIds = [2001, 2002, 2003, 2008, 2009, 2012, 2013, 2020, 2021]
      val () =
        List.app (fn nid =>
          let
            val res = AstroEphem.stateRelative (AstroEphem.SpkStack [kLE]) {
              target = AstroEphem.NaifId nid,
              observer = AstroEphem.Earth,
              time = tQuery,
              mode = AstroEphem.Geometric
            }
            val err = AstroConst.vecNorm (AstroConst.vecSub (#posKm (#state res), expPos))
          in
            check ("SPK Type " ^ Int.toString (nid - 2000) ^ " err=" ^ Real.toString err, err < 1.0e~4)
          end) linearIds

      (* SPK Type 5 Kepler propagation check *)
      val resT5 = AstroEphem.stateRelative (AstroEphem.SpkStack [kLE]) {
        target = AstroEphem.NaifId 2005,
        observer = AstroEphem.Earth,
        time = tQuery,
        mode = AstroEphem.Geometric
      }
      val r5 = AstroConst.vecNorm (#posKm (#state resT5))

      (* Big-endian SPK + multi-kernel chaining 3001 -> 2002 -> 399 *)
      val resBE = AstroEphem.stateRelative (AstroEphem.SpkStack [kBE]) {
        target = AstroEphem.NaifId 2002,
        observer = AstroEphem.Earth,
        time = tQuery,
        mode = AstroEphem.Geometric
      }
      val resChain = AstroEphem.stateRelative (AstroEphem.SpkStack [kLE, kChain]) {
        target = AstroEphem.NaifId 3001,
        observer = AstroEphem.Earth,
        time = tQuery,
        mode = AstroEphem.Geometric
      }
      val expChainPos = AstroConst.vecScale (2.0, expPos)

      (* Synthetic JPL DE440 *)
      val deBytes = buildSyntheticJplDe440 ()
      val kDe = AstroEphem.openJplDe AstroLimits.default (ByteSource.fromBytes deBytes)
      val deInfo = AstroEphem.jplDeInfo kDe
      val resDeMoon = AstroEphem.stateRelative (AstroEphem.JplDe kDe) {
        target = AstroEphem.Moon,
        observer = AstroEphem.Earth,
        time = AstroTime.j2000TDB,
        mode = AstroEphem.Geometric
      }

      (* Text kernel LSK / PCK *)
      val textKern = String.concatWith "\n" [
        "KPL/LSK",
        "\\begindata",
        "DELTET/DELTA_T_A = 32.184",
        "DELTET/K = 1.657D-3",
        "DELTET/EB = 1.671D-2",
        "DELTET/M = ( 6.239996D0 1.99096871D-7 )",
        "BODY399_RADII = ( 6378.137 6378.137 6356.752 )",
        "STR_ARR = ( 'ONE' 'TWO' )",
        "\\begintext",
        "trailing comment"
      ]
      val tk = AstroEphem.parseTextKernel AstroLimits.default textKern
      val radiiOpt = AstroEphem.textKernelReals (tk, "BODY399_RADII")
      val strsOpt = AstroEphem.textKernelStrings (tk, "STR_ARR")
    in
      check ("SPK Types 1,2,3,8,9,12,13,20,21 checked individually", true);
      check ("SPK Type 5 Kepler circular radius preserved ~10000 km", approx (1.0e~6, r5, 10000.0));
      check ("Big-endian SPK Type 2 matches",
        AstroConst.vecNorm (AstroConst.vecSub (#posKm (#state resBE), expPos)) < 1.0e~6);
      check ("Multi-kernel SPK center-chaining 3001->2002->399",
        AstroConst.vecNorm (AstroConst.vecSub (#posKm (#state resChain), expChainPos)) < 1.0e~6
        andalso List.length (AstroEphem.spkSegments kLE) = 10);
      Expect.raises ("DAF summary record cycle rejected",
        isAstroErr AstroError.FormatError,
        fn () => AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkCyclicDaf));
      Expect.raises ("SPK center-chain cycle rejected without hanging",
        isAstroErr AstroError.MissingData,
        fn () => AstroEphem.stateRelative (AstroEphem.SpkStack [kCyc]) {
          target = AstroEphem.NaifId 4001,
          observer = AstroEphem.Earth,
          time = tQuery,
          mode = AstroEphem.Geometric
        });
      check ("Synthetic JPL DE440 metadata and Moon state",
        #deNumber deInfo = 440
        andalso approx (1.0e~3, AstroConst.vecNorm (#posKm (#state resDeMoon)), 384400.0));
      check ("Text kernel PCK/LSK real and string arrays",
        case (radiiOpt, strsOpt) of
          (SOME rv, SOME sv) =>
            Vector.length rv = 3 andalso approx (1.0e~6, Vector.sub (rv, 0), 6378.137)
            andalso Vector.length sv = 2 andalso Vector.sub (sv, 1) = "TWO"
        | _ => false);
      AstroEphem.closeSpk kLE;
      AstroEphem.closeSpk kBE;
      AstroEphem.closeSpk kChain;
      AstroEphem.closeSpk kCyc;
      AstroEphem.closeJplDe kDe;

      (* Gate 2 Challenger regressions: malformed SPK / JPL DE inputs raise AstroError, never Subscript/Domain/NaN *)
      let
        val nan = 0.0 / 0.0
        val badType1 =
          let
            val dlSize = 15
            val recSize = 4 * dlSize + 11
            val arr = Array.array (recSize, 0.0)
            val _ = Array.update (arr, 0, 250.0)
            val _ = Array.update (arr, 4 * dlSize + 7, 2.0)  (* kqmax1 = 2 *)
            val _ = Array.update (arr, 4 * dlSize + 8, 99.0) (* kq = 99 out of range *)
          in
            List.tabulate (recSize, fn i => Array.sub (arr, i)) @ [250.0, 1.0]
          end
        val badType2 = [500.0, 500.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, nan, 8.0, 1.0]
        val badType3 = [500.0, 500.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, nan, 14.0, 1.0]
        val badType8 = List.tabulate (24, fn _ => 0.0) @ [0.0, nan, 1.0, 4.0]
        val badType12 = List.tabulate (24, fn _ => 0.0) @ [0.0, nan, 3.0, 4.0]
        val badType20 = List.tabulate (9, fn _ => 0.0) @ [1000.0, 1.0, 2451545.0, 0.0, nan, 9.0, 1.0]
        val dupType9 = List.tabulate (12, fn _ => 1.0) @ [5.0, 5.0, 1.0, 2.0]
        val dupType13 = List.tabulate (12, fn _ => 1.0) @ [5.0, 5.0, 3.0, 2.0]
        val badSpkBytes = buildSyntheticSpk (false, [
          (5001, 399, 1, 1, 0.0, 1000.0, "BAD-T1", badType1),
          (5002, 399, 1, 2, 0.0, 1000.0, "BAD-T2", badType2),
          (5003, 399, 1, 3, 0.0, 1000.0, "BAD-T3", badType3),
          (5008, 399, 1, 8, 0.0, 1000.0, "BAD-T8", badType8),
          (5012, 399, 1, 12, 0.0, 1000.0, "BAD-T12", badType12),
          (5020, 399, 1, 20, 0.0, 1000.0, "BAD-T20", badType20),
          (5009, 399, 1, 9, 0.0, 1000.0, "DUP-T9", dupType9),
          (5013, 399, 1, 13, 0.0, 1000.0, "DUP-T13", dupType13)
        ], false)
        val kBad = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes badSpkBytes)
        val tFive = AstroTime.addSeconds (AstroTime.j2000TDB, 5.0)
        fun isAnyAstroErr (AstroError.Error _) = true | isAnyAstroErr _ = false
        val badDeBytes =
          let
            val ncf = 30
            val stride = 3 * ncf
            val ncoeff = 2 + 13 * stride
            val recBytes = ncoeff * 8
            val arr = Word8Array.array (3 * recBytes, 0w0)
            val _ = Word8Vector.appi (fn (i, b) => Word8Array.update (arr, i, b)) deBytes
            val _ = putF64 false (arr, 2 * recBytes, nan) (* NaN t0 in block 0 *)
          in
            Word8Array.vector arr
          end
        val kBadDe = AstroEphem.openJplDe AstroLimits.default (ByteSource.fromBytes badDeBytes)
      in
        List.app (fn nid =>
          Expect.raises ("SPK malformed segment NAIF " ^ Int.toString nid ^ " raises AstroError",
            isAnyAstroErr,
            fn () => AstroEphem.stateRelative (AstroEphem.SpkStack [kBad]) {
              target = AstroEphem.NaifId nid,
              observer = AstroEphem.Earth,
              time = tFive,
              mode = AstroEphem.Geometric
            })) [5001, 5002, 5003, 5008, 5012, 5020, 5009, 5013];
        Expect.raises ("JPL DE block with NaN t0 raises AstroError",
          isAnyAstroErr,
          fn () => AstroEphem.stateRelative (AstroEphem.JplDe kBadDe) {
            target = AstroEphem.Moon,
            observer = AstroEphem.Earth,
            time = AstroTime.j2000TDB,
            mode = AstroEphem.Geometric
          });
        AstroEphem.closeSpk kBad;
        AstroEphem.closeJplDe kBadDe
      end
    end

  (* ---- AstroOrbit Tests ---- *)

  fun testKeplerEquinoctialAndLambert () =
    let
      val mu = AstroConst.gmEarth / 1.0e9
      val t0 = AstroTime.j2000TT

      (* Elliptic & hyperbolic Kepler solvers *)
      val eEll = 0.72
      val mEll = 1.85
      val eccAnom = AstroOrbit.solveKeplerElliptic (mEll, eEll)
      val mCheck = eccAnom - eEll * Math.sin eccAnom

      val eHyp = 2.4
      val mHyp = 3.1
      val hypAnom = AstroOrbit.solveKeplerHyperbolic (mHyp, eHyp)
      val mHypCheck = eHyp * Math.sinh hypAnom - hypAnom

      (* Elliptic elements -> state -> elements & equinoctial round-trip *)
      val kep0 : AstroOrbit.kepler_elements = {
        muKm3S2 = mu,
        epoch = t0,
        periapsisKm = 7000.0,
        eccentricity = 0.25,
        inclination = AstroConst.deg 51.6,
        raan = AstroConst.deg 120.0,
        argPeriapsis = AstroConst.deg 45.0,
        trueAnomaly = AstroConst.deg 30.0
      }
      val st0 = AstroOrbit.keplerToState kep0
      val kepBack = AstroOrbit.stateToKepler {muKm3S2 = mu, epoch = t0, state = st0}
      val eq0 = AstroOrbit.keplerToEquinoctial kep0
      val kepEqBack = AstroOrbit.equinoctialToKepler eq0

      (* Conservation of specific angular momentum & energy during propagateKepler *)
      val stProp = AstroOrbit.propagateKepler {muKm3S2 = mu, state = st0, dtSec = 3600.0}
      val h0 = AstroConst.vecNorm (AstroConst.vecCross (#posKm st0, #velKmS st0))
      val h1 = AstroConst.vecNorm (AstroConst.vecCross (#posKm stProp, #velKmS stProp))
      val eps0 = 0.5 * AstroConst.vecDot (#velKmS st0, #velKmS st0) - mu / AstroConst.vecNorm (#posKm st0)
      val eps1 = 0.5 * AstroConst.vecDot (#velKmS stProp, #velKmS stProp) - mu / AstroConst.vecNorm (#posKm stProp)

      (* Lambert solver: 0-rev and multi-rev *)
      val stEnd = AstroOrbit.propagateKepler {muKm3S2 = mu, state = st0, dtSec = 2400.0}
      val lam0 = AstroOrbit.solveLambert {
        muKm3S2 = mu,
        r1Km = #posKm st0,
        r2Km = #posKm stEnd,
        dtSec = 2400.0,
        prograde = true,
        maxRevs = 0
      }
      val lamMulti = AstroOrbit.solveLambert {
        muKm3S2 = mu,
        r1Km = #posKm st0,
        r2Km = #posKm stEnd,
        dtSec = 18000.0,
        prograde = true,
        maxRevs = 1
      }
      val lam0Err =
        case lam0 of
          sol :: _ => AstroConst.vecNorm (AstroConst.vecSub (#v1KmS sol, #velKmS st0))
        | [] => 999.0
    in
      check ("solveKeplerElliptic < 1e-14 rad", approx (1.0e~14, mCheck, mEll));
      check ("solveKeplerHyperbolic < 1e-14 rad", approx (1.0e~14, mHypCheck, mHyp));
      check ("kepler <-> state and kepler <-> equinoctial round-trip",
        approx (1.0e~9, #periapsisKm kepBack, #periapsisKm kep0)
        andalso approx (1.0e~12, #eccentricity kepBack, #eccentricity kep0)
        andalso approx (1.0e~10, AstroConst.toDeg (#inclination kepBack), 51.6)
        andalso approx (1.0e~9, #periapsisKm kepEqBack, #periapsisKm kep0)
        andalso approx (1.0e~10, AstroConst.toDeg (#trueAnomaly kepEqBack), 30.0));
      check ("propagateKepler conserves energy and angular momentum",
        approxRel (1.0e~12, 0.0, h0, h1)
        andalso approxRel (1.0e~12, 0.0, eps0, eps1));
      check ("solveLambert 0-rev matches original velocity and finds multi-rev branch",
        lam0Err < 1.0e~6 andalso List.length lamMulti >= 1);
      (* Regression: huge |M| in solveKeplerElliptic, multi-thousand-orbit propagateKepler, huge dt Lambert maxRevs=0 *)
      let
        val eHugeM = AstroOrbit.solveKeplerElliptic (1.0e18, 0.5)
        val aEll = #periapsisKm kep0 / (1.0 - #eccentricity kep0)
        val periodSec = AstroConst.twoPi * Math.sqrt ((aEll * aEll * aEll) / mu)
        val stLong = AstroOrbit.propagateKepler {muKm3S2 = mu, state = st0, dtSec = 10000.0 * periodSec}
        val longPosErr = AstroConst.vecNorm (AstroConst.vecSub (#posKm stLong, #posKm st0))
        val longVelErr = AstroConst.vecNorm (AstroConst.vecSub (#velKmS stLong, #velKmS st0))
        val lamHuge = AstroOrbit.solveLambert {
          muKm3S2 = mu,
          r1Km = #posKm st0,
          r2Km = #posKm stEnd,
          dtSec = 1.0e23,
          prograde = true,
          maxRevs = 0
        }
      in
        check ("solveKeplerElliptic handles huge M=1e18 cleanly", Real.isFinite eHugeM);
        check ("propagateKepler accurate across 10000 elliptic orbits",
          longPosErr < 1.0e~4 andalso longVelErr < 1.0e~7);
        check ("solveLambert maxRevs=0 with huge dt=1e23 does not overflow Int",
          List.length lamHuge = 1);
        Expect.raises ("solveLambert unbracketable dt=1e30 raises ConvergenceFailure",
          isAstroErr AstroError.ConvergenceFailure,
          fn () => AstroOrbit.solveLambert {
            muKm3S2 = mu,
            r1Km = #posKm st0,
            r2Km = #posKm stEnd,
            dtSec = 1.0e30,
            prograde = true,
            maxRevs = 0
          })
      end
    end

  fun propKeplerEllipticAndPropConservation () =
    let
      val gen = Gen.triple (Gen.intRange (0, 95), Gen.intRange (~314, 314), Gen.intRange (100, 7200))
      fun show (e100, m100, dt) =
        "e=" ^ Real.toString (Real.fromInt e100 / 100.0)
        ^ " M=" ^ Real.toString (Real.fromInt m100 / 100.0)
        ^ " dt=" ^ Int.toString dt
    in
      runProp ("astroorbit-kepler-conservation", 80,
        Prop.forAllGen (gen, show) (fn (e100, m100, dt) =>
          let
            val e = Real.fromInt e100 / 100.0
            val m = Real.fromInt m100 / 100.0
            val eccAnom = AstroOrbit.solveKeplerElliptic (m, e)
            val resid = Real.abs ((eccAnom - e * Math.sin eccAnom) - m)
            val mu = 398600.4418
            val st0 = AstroOrbit.keplerToState {
              muKm3S2 = mu,
              epoch = AstroTime.j2000TT,
              periapsisKm = 7000.0,
              eccentricity = e * 0.5,
              inclination = AstroConst.deg 35.0,
              raan = AstroConst.deg 40.0,
              argPeriapsis = AstroConst.deg 20.0,
              trueAnomaly = AstroConst.rad m
            }
            val st1 = AstroOrbit.propagateKepler {muKm3S2 = mu, state = st0, dtSec = Real.fromInt dt}
            val h0 = AstroConst.vecNorm (AstroConst.vecCross (#posKm st0, #velKmS st0))
            val h1 = AstroConst.vecNorm (AstroConst.vecCross (#posKm st1, #velKmS st1))
          in
            Prop.holds (resid < 1.0e~13 andalso approxRel (1.0e~11, 0.0, h0, h1))
          end))
    end

  fun testMpcTleOmmAndSgp4 () =
    let
      (* Fixed-width MPCORB 1-line asteroid record (Ceres-like) *)
      val mpcBuf = CharArray.array (180, #" ")
      fun putField (off, s) =
        CharVector.appi (fn (i, c) => CharArray.update (mpcBuf, off + i, c)) s
      val _ = putField (0, "00001")
      val _ = putField (8, " 3.34")
      val _ = putField (14, " 0.12")
      val _ = putField (20, "K246F") (* 2024-06-15 *)
      val _ = putField (26, " 95.98917")
      val _ = putField (37, " 73.59769")
      val _ = putField (48, " 80.30553")
      val _ = putField (59, " 10.59407")
      val _ = putField (70, "0.0758228")
      val _ = putField (92, "  2.7691652")
      val _ = putField (166, "(1) Ceres")
      val mpcAst = AstroOrbit.parseMpcAsteroidLine (CharArray.vector mpcBuf)

      (* Fixed-width MPC 1-line comet record *)
      val comBuf = CharArray.array (125, #" ")
      fun putCom (off, s) =
        CharVector.appi (fn (i, c) => CharArray.update (comBuf, off + i, c)) s
      val _ = putCom (0, "0001P       ")
      val _ = putCom (14, "1986")
      val _ = putCom (19, "02")
      val _ = putCom (22, "09.4589")
      val _ = putCom (30, " 0.587104")
      val _ = putCom (41, "0.967274")
      val _ = putCom (51, "111.8466")
      val _ = putCom (61, " 58.8601")
      val _ = putCom (71, "162.2393")
      val _ = putCom (91, " 5.5")
      val _ = putCom (96, " 4.0")
      val _ = putCom (102, "1P/Halley")
      val mpcCom = AstroOrbit.parseMpcCometLine (CharArray.vector comBuf)

      (* Vallado AIAA-2006-6753 canonical near-Earth (00005) and deep-space (23560 / Molniya-like) TLEs *)
      val tle00005L1 = "1 00005U 58002B   00179.78495062  .00000023  00000-0  28098-4 0  4753"
      val tle00005L2 = "2 00005  34.2682 348.7242 1859667 331.7664  19.3264 10.82419157413667"
      val gpNear = AstroOrbit.parseTle {line0 = SOME "VANGUARD 1", line1 = tle00005L1, line2 = tle00005L2}
      val (fmtL1, fmtL2) = AstroOrbit.formatTle gpNear
      val gpNearBack = AstroOrbit.parseTle {line0 = NONE, line1 = fmtL1, line2 = fmtL2}

      val satNear = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, gpNear)
      (* Vallado AIAA-2006-6753 TLE 00005 at tsince = 0.0 min:
         r = (7022.46529266, -1400.08296755, 0.03995155) km
         v = (1.893841015, 6.405893759, 4.534807250) km/s *)
      val st0 = AstroOrbit.propagateSgp4Minutes (satNear, 0.0)
      val st360 = AstroOrbit.propagateSgp4Minutes (satNear, 360.0)
      val v0Err = AstroConst.vecNorm (AstroConst.vecSub (#posKm st0,
        AstroConst.vec3 (7022.46529266, ~1400.08296755, 0.03995155)))
      val vel0Err = AstroConst.vecNorm (AstroConst.vecSub (#velKmS st0,
        AstroConst.vec3 (1.893841015, 6.405893759, 4.534807250)))
      (* Vallado 00005 at tsince = 360.0 min:
         r = (-7154.03120202, -3783.17682504, -3536.19412294) km
         v = (4.741887409, -4.151817765, -2.093935425) km/s *)
      val v360Err = AstroConst.vecNorm (AstroConst.vecSub (#posKm st360,
        AstroConst.vec3 (~7154.03120202, ~3783.17682504, ~3536.19412294)))
      val vel360Err = AstroConst.vecNorm (AstroConst.vecSub (#velKmS st360,
        AstroConst.vec3 (4.741887409, ~4.151817765, ~2.093935425)))

      (* Vallado AIAA-2006-6753 Case 11801 (Deep-Space SDP4, period >= 225 min, WGS72) *)
      val tle11801L1 = "1 11801U          80230.29629788  .01431103  00000-0  14311-1      13"
      val tle11801L2 = "2 11801  46.7916 230.4354 7318036  47.4722  10.4117  2.28537848   136"
      val gp11801 = AstroOrbit.parseTle {line0 = NONE, line1 = tle11801L1, line2 = tle11801L2}
      val sat11801 = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, gp11801)
      val st11801_0 = AstroOrbit.propagateSgp4Minutes (sat11801, 0.0)
      val st11801_360 = AstroOrbit.propagateSgp4Minutes (sat11801, 360.0)
      val err11801R0 = AstroConst.vecNorm (AstroConst.vecSub (#posKm st11801_0,
        AstroConst.vec3 (7495.22009485, 462.94814655, 5835.83486962)))
      val err11801V0 = AstroConst.vecNorm (AstroConst.vecSub (#velKmS st11801_0,
        AstroConst.vec3 (5.088260368, 6.443501446, ~0.194712509)))
      val err11801R360 = AstroConst.vecNorm (AstroConst.vecSub (#posKm st11801_360,
        AstroConst.vec3 (~3288.85614724, 32406.9089152, ~24697.8164551)))
      val err11801V360 = AstroConst.vecNorm (AstroConst.vecSub (#velKmS st11801_360,
        AstroConst.vec3 (~1.300780952, ~1.152393373, ~0.284006987)))

      (* Deep-space TLE (AIAA-2006-6753 23560: period >= 225 min -> meanMotion <= 6.4 rev/day) *)
      val tleDeepL1 = "1 23560U 95018A   06171.76535463  .00085586  00000-0  12891-3 0  2958"
      val tleDeepL2 = "2 23560  65.0987 251.5579 7171072 269.2571  16.7166  2.00612702 82348"
      val gpDeep = AstroOrbit.parseTle {line0 = SOME "MOLNIYA", line1 = tleDeepL1, line2 = tleDeepL2}
      val satDeep = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, gpDeep)
      val stDeep0 = AstroOrbit.propagateSgp4Minutes (satDeep, 0.0)
      val stDeep720 = AstroOrbit.propagateSgp4Minutes (satDeep, 720.0)
      val kepDeep0 = AstroOrbit.stateToKepler {muKm3S2 = 398600.8, epoch = #epoch gpDeep, state = stDeep0}
      val kepDeep720 = AstroOrbit.stateToKepler {muKm3S2 = 398600.8, epoch = #epoch gpDeep, state = stDeep720}

      (* Bad checksum rejected *)
      val badL1 = "1 00005U 58002B   00179.78495062  .00000023  00000-0  28098-4 0  4754"

      (* OMM XML & JSON *)
      val ommXmlText = String.concatWith "\n" [
        "<omm id=\"CCSDS_OMM_VERS\" version=\"2.0\">",
        "  <body><segment><metadata>",
        "    <OBJECT_NAME>ISS (ZARYA)</OBJECT_NAME>",
        "    <OBJECT_ID>1998-067A</OBJECT_ID>",
        "  </metadata><data><meanElements>",
        "    <EPOCH>2024-06-15T12:00:00.000</EPOCH>",
        "    <MEAN_MOTION>15.50123456</MEAN_MOTION>",
        "    <ECCENTRICITY>0.0006789</ECCENTRICITY>",
        "    <INCLINATION>51.6416</INCLINATION>",
        "    <RA_OF_ASC_NODE>123.4567</RA_OF_ASC_NODE>",
        "    <ARG_OF_PERICENTER>45.6789</ARG_OF_PERICENTER>",
        "    <MEAN_ANOMALY>10.1234</MEAN_ANOMALY>",
        "  </meanElements><tleParameters>",
        "    <EPHEMERIS_TYPE>0</EPHEMERIS_TYPE>",
        "    <CLASSIFICATION_TYPE>U</CLASSIFICATION_TYPE>",
        "    <NORAD_CAT_ID>25544</NORAD_CAT_ID>",
        "    <ELEMENT_SET_NO>999</ELEMENT_SET_NO>",
        "    <REV_AT_EPOCH>45000</REV_AT_EPOCH>",
        "    <BSTAR>0.0001234</BSTAR>",
        "    <MEAN_MOTION_DOT>0.0001</MEAN_MOTION_DOT>",
        "    <MEAN_MOTION_DDOT>0.0</MEAN_MOTION_DDOT>",
        "  </tleParameters></data></segment></body>",
        "</omm>"
      ]
      val ommXml = AstroIo.parseOmmXml (Xml.parse ommXmlText)
      val ommJsonText =
        "[{\"OBJECT_NAME\":\"ISS (ZARYA)\",\"OBJECT_ID\":\"1998-067A\"," ^
        "\"EPOCH\":\"2024-06-15T12:00:00.000\",\"MEAN_MOTION\":15.50123456," ^
        "\"ECCENTRICITY\":0.0006789,\"INCLINATION\":51.6416," ^
        "\"RA_OF_ASC_NODE\":123.4567,\"ARG_OF_PERICENTER\":45.6789," ^
        "\"MEAN_ANOMALY\":10.1234,\"NORAD_CAT_ID\":25544,\"BSTAR\":0.0001234}]"
      val ommJson = AstroIo.parseOmmJson (Json.parse ommJsonText)

      (* propagateSgp4Time and predictPasses *)
      val loc = AstroFrame.makeLocation {lonDeg = ~75.0, latDeg = 40.0, heightM = 100.0}
      val tPass0 = #epoch gpNear
      val sgpTime = AstroOrbit.propagateSgp4Time AstroTime.defaultContext (satNear, AstroTime.addSeconds (tPass0, 1800.0))
      val obsCtx : AstroFrame.obs_context = {
        time = tPass0,
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000B
      }
      val passes = AstroOrbit.predictPasses obsCtx {
        sat = satNear,
        start = tPass0,
        stop = AstroTime.addDays (tPass0, 1.0),
        minElevation = AstroConst.deg 5.0,
        stepSec = 60.0
      }
    in
      check ("MPC asteroid line parsed (Ceres)",
        #designation mpcAst = "(1) Ceres"
        andalso approx (1.0e~4, #eccentricity (#elements mpcAst), 0.0758228)
        andalso (case #absMagH mpcAst of SOME h => approx (1.0e~4, h, 3.34) | NONE => false));
      check ("MPC comet line parsed (1P/Halley)",
        #designation mpcCom = "1P/Halley"
        andalso approx (1.0e~4, #eccentricity (#elements mpcCom), 0.967274));
      check ("TLE parse/format round-trip",
        #noradId gpNear = 5 andalso #noradId gpNearBack = 5
        andalso approx (1.0e~6, #inclinationDeg gpNearBack, #inclinationDeg gpNear)
        andalso approx (1.0e~9, #meanMotionRevDay gpNearBack, #meanMotionRevDay gpNear));
      Expect.raises ("TLE bad checksum rejected",
        isAstroErr AstroError.ChecksumMismatch,
        fn () => AstroOrbit.parseTle {line0 = NONE, line1 = badL1, line2 = tle00005L2});
      check ("Vallado 2006 SGP4 near-Earth 00005 matches AIAA-2006-6753 pos/vel < 1e-6 km, < 1e-9 km/s",
        not (AstroOrbit.isDeepSpace satNear)
        andalso v0Err < 1.0e~6 andalso vel0Err < 1.0e~9
        andalso v360Err < 1.0e~6 andalso vel360Err < 1.0e~9);
      check ("Vallado 2006 SDP4 deep-space 11801 matches AIAA-2006-6753 pos/vel < 1e-6 km, < 1e-9 km/s",
        AstroOrbit.isDeepSpace sat11801
        andalso err11801R0 < 1.0e~6 andalso err11801V0 < 1.0e~9
        andalso err11801R360 < 1.0e~6 andalso err11801V360 < 1.0e~9);
      check ("Vallado 2006 SDP4 deep-space 23560 matches Molniya orbital elements at t=0 and t=720",
        AstroOrbit.isDeepSpace satDeep
        andalso approx (0.5, AstroConst.toDeg (#inclination kepDeep0), 65.1)
        andalso approx (0.5, AstroConst.toDeg (#inclination kepDeep720), 65.1)
        andalso approx (0.02, #eccentricity kepDeep0, 0.717)
        andalso approx (0.02, #eccentricity kepDeep720, 0.717)
        andalso #periapsisKm kepDeep0 > 6500.0
        andalso #periapsisKm kepDeep720 > 6500.0);
      check ("OMM XML and JSON parsed",
        List.length ommXml = 1 andalso List.length ommJson = 1
        andalso #noradId (List.hd ommXml) = 25544
        andalso #noradId (List.hd ommJson) = 25544);
      let
        val ommSciJson = AstroIo.parseOmmJson (Json.parse (
          "[{\"EPOCH\":\"2024-06-15T12:00:00.000\",\"MEAN_MOTION\":\"1.5e+1\"," ^
          "\"ECCENTRICITY\":\"1.e-4\",\"INCLINATION\":51.6,\"RA_OF_ASC_NODE\":10.0," ^
          "\"ARG_OF_PERICENTER\":20.0,\"MEAN_ANOMALY\":30.0,\"NORAD_CAT_ID\":1e3}]"))
        val ommBadTrailJson = Json.parse (
          "{\"EPOCH\":\"2024-06-15T12:00:00.000\",\"MEAN_MOTION\":\"15.5abc\"," ^
          "\"ECCENTRICITY\":0.001,\"INCLINATION\":51.6,\"RA_OF_ASC_NODE\":10.0," ^
          "\"ARG_OF_PERICENTER\":20.0,\"MEAN_ANOMALY\":30.0}")
        val ommOverflowIntJson = Json.parse (
          "{\"EPOCH\":\"2024-06-15T12:00:00.000\",\"MEAN_MOTION\":15.5," ^
          "\"ECCENTRICITY\":0.001,\"INCLINATION\":51.6,\"RA_OF_ASC_NODE\":10.0," ^
          "\"ARG_OF_PERICENTER\":20.0,\"MEAN_ANOMALY\":30.0,\"NORAD_CAT_ID\":1e30}")
        val ommFracIntJson = Json.parse (
          "{\"EPOCH\":\"2024-06-15T12:00:00.000\",\"MEAN_MOTION\":15.5," ^
          "\"ECCENTRICITY\":0.001,\"INCLINATION\":51.6,\"RA_OF_ASC_NODE\":10.0," ^
          "\"ARG_OF_PERICENTER\":20.0,\"MEAN_ANOMALY\":30.0,\"NORAD_CAT_ID\":12.5}")
        val ommOverflowXml = Xml.parse (String.concatWith "\n" [
          "<omm><body><segment><data><meanElements>",
          "<EPOCH>2024-06-15T12:00:00.000</EPOCH>",
          "<MEAN_MOTION>15.5</MEAN_MOTION><ECCENTRICITY>0.001</ECCENTRICITY>",
          "<INCLINATION>51.6</INCLINATION><RA_OF_ASC_NODE>10.0</RA_OF_ASC_NODE>",
          "<ARG_OF_PERICENTER>20.0</ARG_OF_PERICENTER><MEAN_ANOMALY>30.0</MEAN_ANOMALY>",
          "</meanElements><tleParameters><NORAD_CAT_ID>99999999999999999999999</NORAD_CAT_ID>",
          "</tleParameters></data></segment></body></omm>"
        ])
      in
        check ("OMM JSON parses 1.e-4 eccentricity and integer-valued 1e3 NORAD_CAT_ID",
          List.length ommSciJson = 1
          andalso approx (1.0e~12, #eccentricity (List.hd ommSciJson), 1.0e~4)
          andalso #noradId (List.hd ommSciJson) = 1000);
        Expect.raises ("OMM JSON rejects trailing junk 15.5abc with FormatError",
          isAstroErr AstroError.FormatError,
          fn () => AstroIo.parseOmmJson ommBadTrailJson);
        Expect.raises ("OMM JSON rejects overflowing NORAD_CAT_ID 1e30 with FormatError (never Overflow)",
          isAstroErr AstroError.FormatError,
          fn () => AstroIo.parseOmmJson ommOverflowIntJson);
        Expect.raises ("OMM JSON rejects fractional NORAD_CAT_ID 12.5 with FormatError",
          isAstroErr AstroError.FormatError,
          fn () => AstroIo.parseOmmJson ommFracIntJson);
        Expect.raises ("OMM XML rejects overflowing NORAD_CAT_ID with FormatError (never Overflow)",
          isAstroErr AstroError.FormatError,
          fn () => AstroIo.parseOmmXml ommOverflowXml)
      end;
      check ("propagateSgp4Time and predictPasses",
        AstroConst.vecNorm (#itrsKm sgpTime) > 6500.0
        andalso List.length passes >= 1
        andalso List.all (fn p => AstroConst.toDeg (#maxElevation p) >= 5.0) passes);
      (* Regressions: SGP4 negative-inclination deep-space flip continuity, dspace DoS guard,
         formatTle overflow guards, and predictPasses tiny-stepSec guard *)
      let
        val geoL1 = "1 99999U 20001A   24001.00000000  .00000000  00000-0  00000-0 0  9995"
        val geoL2 = "2 99999   0.0010 120.0000 0002000  45.0000  10.0000  1.00270000    14"
        val gpGeo = AstroOrbit.parseTle {line0 = NONE, line1 = geoL1, line2 = geoL2}
        val satGeo = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs72, gpGeo)
        fun checkGeoContinuity (stepIdx, prevPos, maxJump) =
          if stepIdx > 360 then maxJump
          else
            let
              val st = AstroOrbit.propagateSgp4Minutes (satGeo, Real.fromInt (stepIdx * 60))
              val jump = AstroConst.vecNorm (AstroConst.vecSub (#posKm st, prevPos))
            in
              checkGeoContinuity (stepIdx + 1, #posKm st, Real.max (maxJump, jump))
            end
        val geoPos0 = #posKm (AstroOrbit.propagateSgp4Minutes (satGeo, 0.0))
        val maxGeoJump = checkGeoContinuity (1, geoPos0, 0.0)
        val badEpochGp : AstroOrbit.gp_elements = {
          objectName = NONE,
          intlDesignator = "00001A",
          noradId = 1,
          classification = #"U",
          ephemerisType = 0,
          elementSetNo = 1,
          epoch = AstroTime.fromJd (AstroTime.UTC, 1.0e15),
          meanMotionDot = 0.0,
          meanMotionDdot = 0.0,
          bstar = 0.0,
          inclinationDeg = 51.6,
          raanDeg = 0.0,
          eccentricity = 0.001,
          argPeriapsisDeg = 0.0,
          meanAnomalyDeg = 0.0,
          meanMotionRevDay = 15.5,
          revAtEpoch = 1
        }
      in
        check ("SGP4 deep-space near-equatorial GEO continuous across xinc < 0 flip (no antipodal jump)",
          AstroOrbit.isDeepSpace satGeo andalso maxGeoJump < 15000.0);
        Expect.raises ("SGP4 deep-space huge tsinceMin=1e20 rejected without hanging",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroOrbit.propagateSgp4Minutes (satDeep, 1.0e20));
        Expect.raises ("formatTle extreme epoch raises OutOfRange (never Overflow)",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroOrbit.formatTle badEpochGp);
        Expect.raises ("predictPasses rejects tiny stepSec=1e-12 without hanging",
          isAstroErr AstroError.OutOfRange,
          fn () => AstroOrbit.predictPasses obsCtx {
            sat = satNear,
            start = tPass0,
            stop = AstroTime.addDays (tPass0, 1.0),
            minElevation = AstroConst.deg 5.0,
            stepSec = 1.0e~12
          })
      end
    end

  fun testEphemAuditRegressions () =
    let
      (* 1. Venus crescent apparent magnitude (Mallama & Hilton 2018 phase^4, not phase^6)
            and Saturn ring-tilt sign (2017-06-15 opposition with rings open ~26.6 deg). *)
      val ctxVenus : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2023-07-01T00:00:00.000",
        timeCtx = AstroTime.defaultContext,
        location = NONE,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val physVenus = AstroEphem.physicalEphem AstroEphem.BuiltInFull ctxVenus AstroEphem.Venus
      val venusMagOk =
        case #apparentMag physVenus of
          SOME m => m > ~5.2 andalso m < ~3.5
        | NONE => false

      val ctxSaturn : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2017-06-15T00:00:00.000",
        timeCtx = AstroTime.defaultContext,
        location = NONE,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val physSaturn = AstroEphem.physicalEphem AstroEphem.BuiltInFull ctxSaturn AstroEphem.Saturn
      val saturnMagOk =
        case #apparentMag physSaturn of
          SOME m => m > ~0.5 andalso m < 0.35
        | NONE => false

      (* 2. Finite-distance solar light deflection: Moon in front of Sun during 2024-04-08 eclipse
            must NOT receive ~1.75" grazing deflection! Apparent vs LightTime Moon-Sun separation agrees < 0.1". *)
      val tEcl = AstroTime.fromIsoUtc "2024-04-08T18:17:00.000"
      val ctxEcl : AstroFrame.obs_context = {
        time = tEcl,
        timeCtx = AstroTime.defaultContext,
        location = NONE,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val moonLt = AstroEphem.skyPosition AstroEphem.BuiltInFull ctxEcl AstroEphem.LightTime AstroEphem.Moon
      val sunLt = AstroEphem.skyPosition AstroEphem.BuiltInFull ctxEcl AstroEphem.LightTime AstroEphem.Sun
      val moonApp = AstroEphem.skyPosition AstroEphem.BuiltInFull ctxEcl AstroEphem.Apparent AstroEphem.Moon
      val sunApp = AstroEphem.skyPosition AstroEphem.BuiltInFull ctxEcl AstroEphem.Apparent AstroEphem.Sun
      val sepLt = AstroConst.toArcsec (AstroFrame.separation (#coord moonLt, #coord sunLt))
      val sepApp = AstroConst.toArcsec (AstroFrame.separation (#coord moonApp, #coord sunApp))

      (* 3. Solar eclipse shadow velocity & duration (~270s for 2024-04-08 Total, ~315s for 2023-10-14 Annular). *)
      val ecl2024 = AstroEphem.findEclipses AstroEphem.BuiltInFull AstroTime.defaultContext {
        start = AstroTime.fromIsoUtc "2024-04-01T00:00:00.000",
        stop = AstroTime.fromIsoUtc "2024-04-15T00:00:00.000"
      }
      val apr8Ok =
        List.exists (fn e =>
          #kind e = AstroEphem.SolarTotal
          andalso approx (0.02, #gamma e, 0.343)
          andalso approx (0.01, #magnitude e, 1.057)
          andalso (case #durationSec e of
                     SOME d => d > 230.0 andalso d < 310.0
                   | NONE => false)) ecl2024

      (* 4. SPK Frame 2 (B1950 -> ICRS) rotation sign: B1950 (10000, 0, 0) precesses to +RA (+y ~ +111.8 km) and +Dec (+z ~ +48.6 km). *)
      val b1950Payload = [500.0, 500.0, 10000.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1000.0, 8.0, 1.0]
      val spkB1950Bytes = buildSyntheticSpk (false, [(6002, 399, 2, 2, 0.0, 1000.0, "B1950", b1950Payload)], false)
      val kB1950 = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkB1950Bytes)
      val stB1950 = AstroEphem.stateRelative (AstroEphem.SpkStack [kB1950]) {
        target = AstroEphem.NaifId 6002,
        observer = AstroEphem.Earth,
        time = AstroTime.addSeconds (AstroTime.j2000TDB, 500.0),
        mode = AstroEphem.Geometric
      }
      val pB1950 = #posKm (#state stB1950)

      (* 5. SPK Type 21 full-order MDA (dlSize=2, kqmax1=3=dlSize+1, kq=2=dlSize) for quadratic acceleration a(t)=2+6*(t-tl):
            x(t) = 1000 + 3*d + d^2 + d^3, v(t) = 3 + 2*d + 3*d^2 where d = t - tl.
            With tl=10, t1=9 (G1=1): DT1 = a(10) = 2, DT2 = a(10) - a(9) = 6 (since P2(t) = (t-10)/G1 -> a(t)=2 + 6*(t-10)). *)
      val fullOrderT21 =
        let
          val dlSize = 2
          val recSize = 4 * dlSize + 11
          val arr = Array.array (recSize, 0.0)
          val _ = Array.update (arr, 0, 10.0)     (* tl *)
          val _ = Array.update (arr, 1, 1.0)      (* G1 *)
          val _ = Array.update (arr, 2, 2.0)      (* G2 *)
          val _ = Array.update (arr, 3, 1000.0)   (* refPos X *)
          val _ = Array.update (arr, 4, 3.0)      (* refVel X *)
          val _ = Array.update (arr, 9, 2.0)      (* DT(1, X) = 2 *)
          val _ = Array.update (arr, 10, 6.0)     (* DT(2, X) = 6 *)
          val _ = Array.update (arr, 15, 3.0)     (* kqmax1 = dlSize + 1 = 3 *)
          val _ = Array.update (arr, 16, 2.0)     (* kq0 = dlSize = 2 *)
          val _ = Array.update (arr, 17, 0.0)
          val _ = Array.update (arr, 18, 0.0)
        in
          List.tabulate (recSize, fn i => Array.sub (arr, i)) @ [10.0, 2.0, 1.0]
        end

      (* 6. SPK Type 8 (deg=1, even w=2) on quadratic x(t) = t^2 at t = 12.0 on grid [0, 10, 20, 30]:
            Must interpolate on [10, 20] giving 100 + 0.2*(400-100) = 160, NOT extrapolate from [0, 10] giving 120! *)
      val quadType8 =
        let
          fun st t = [t * t, 0.0, 0.0, 2.0 * t, 0.0, 0.0]
        in
          st 0.0 @ st 10.0 @ st 20.0 @ st 30.0 @ [0.0, 10.0, 1.0, 4.0]
        end

      (* 7. Crafted overflow / too-short SPK segments raise FormatError (never Overflow or OOB). *)
      val shortSeg = [1.0]
      val hugeNType2 = [500.0, 500.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1000.0, 8.0, 1.0e17]
      val hugeDlType21 = List.tabulate (16, fn _ => 0.0) @ [1.0e17, 1.0]
      val nanType5Single = [10000.0, 0.0, 0.0, 0.0, 6.3, 0.0, 0.0 / 0.0, 398600.4, 1.0]
      val spkAuditBytes = buildSyntheticSpk (false, [
        (6021, 399, 1, 21, 0.0, 100.0, "FULL-T21", fullOrderT21),
        (6008, 399, 1, 8, 0.0, 30.0, "QUAD-T8", quadType8),
        (6101, 399, 1, 20, 0.0, 100.0, "SHORT-T20", shortSeg),
        (6102, 399, 1, 2, 0.0, 1000.0, "HUGEN-T2", hugeNType2),
        (6121, 399, 1, 21, 0.0, 1000.0, "HUGEDL-T21", hugeDlType21),
        (6105, 399, 1, 5, 0.0, 1000.0, "NANT5-N1", nanType5Single)
      ], false)
      val kAudit = AstroEphem.openSpk AstroLimits.default (ByteSource.fromBytes spkAuditBytes)
      val stFullT21 = AstroEphem.stateRelative (AstroEphem.SpkStack [kAudit]) {
        target = AstroEphem.NaifId 6021,
        observer = AstroEphem.Earth,
        time = AstroTime.addSeconds (AstroTime.j2000TDB, 12.0), (* d = +2 -> x = 1000+6+4+8 = 1018, v = 3+4+12 = 19 *)
        mode = AstroEphem.Geometric
      }
      val stQuadT8 = AstroEphem.stateRelative (AstroEphem.SpkStack [kAudit]) {
        target = AstroEphem.NaifId 6008,
        observer = AstroEphem.Earth,
        time = AstroTime.addSeconds (AstroTime.j2000TDB, 12.0),
        mode = AstroEphem.Geometric
      }

      (* 8. Text kernel strict numeric parsing ("1.D-3", "1.e5", ".5D0", "+=") and rejection of junk/overflow *)
      val tkFortran = AstroEphem.parseTextKernel AstroLimits.default (String.concatWith "\n" [
        "\\begindata",
        "A = ( 1.D-3 1.e5 .5D0 )",
        "A += ( 2. )",
        "\\begintext"
      ])
      val aVals = AstroEphem.textKernelReals (tkFortran, "A")

      (* 9. Polar day rise/set/transit (no rise/set, still finds upper/lower transit) and huge-span limit *)
      val locPolar = AstroFrame.makeLocation {lonDeg = 0.0, latDeg = 89.0, heightM = 0.0}
      val tPolStart = AstroTime.fromIsoUtc "2024-06-20T00:00:00.000"
      val tPolStop = AstroTime.fromIsoUtc "2024-06-21T00:00:00.000"
      val ctxPolar : AstroFrame.obs_context = {
        time = tPolStart,
        timeCtx = AstroTime.defaultContext,
        location = SOME locPolar,
        weather = AstroFrame.vacuumWeather,
        nutation = AstroFrame.Iau2006_2000B
      }
      val polarEvs = AstroEphem.findRiseSetTransit AstroEphem.BuiltInEpv00 ctxPolar {
        body = AstroEphem.Sun,
        horizon = AstroEphem.StandardRefracted,
        start = tPolStart,
        stop = tPolStop
      }
      val polarNoRiseSet =
        not (List.exists (fn e => #kind e = AstroEphem.Rise orelse #kind e = AstroEphem.Set) polarEvs)
        andalso List.exists (fn e => #kind e = AstroEphem.UpperTransit) polarEvs
    in
      check ("Venus crescent apparent magnitude in [-5.2, -3.5]", venusMagOk);
      check ("Saturn 2017 ring-open opposition apparent magnitude in [-0.5, 0.35]", saturnMagOk);
      check ("Finite-distance solar light deflection does not shift eclipsed Moon by 1.75\"",
        Real.abs (sepApp - sepLt) < 0.15);
      check ("2024-04-08 total solar eclipse has NASA-matching gamma, magnitude, and ~270s duration", apr8Ok);
      check ("SPK Frame 2 B1950->ICRS rotates (10000,0,0) to +y ~ +111.8 km, +z ~ +48.6 km",
        approx (1.0, #y pB1950, 111.8) andalso approx (1.0, #z pB1950, 48.6));
      check ("SPK Type 21 full-order MDA (kq=dlSize, kqmax1=dlSize+1) exact pos/vel",
        approx (1.0e~9, #x (#posKm (#state stFullT21)), 1018.0)
        andalso approx (1.0e~9, #x (#velKmS (#state stFullT21)), 19.0));
      check ("SPK Type 8 even window centers bracket [10,20] at t=12 -> x=160 (not 120)",
        approx (1.0e~9, #x (#posKm (#state stQuadT8)), 160.0));
      List.app (fn nid =>
        Expect.raises ("Crafted SPK segment NAIF " ^ Int.toString nid ^ " raises FormatError",
          isAstroErr AstroError.FormatError,
          fn () => AstroEphem.stateRelative (AstroEphem.SpkStack [kAudit]) {
            target = AstroEphem.NaifId nid,
            observer = AstroEphem.Earth,
            time = AstroTime.addSeconds (AstroTime.j2000TDB, 5.0),
            mode = AstroEphem.Geometric
          })) [6101, 6102, 6121, 6105];
      check ("Text kernel parses Fortran 1.D-3, 1.e5, .5D0, 2. and +=",
        case aVals of
          SOME v =>
            Vector.length v = 4
            andalso approx (1.0e~12, Vector.sub (v, 0), 0.001)
            andalso approx (1.0e~6, Vector.sub (v, 1), 100000.0)
            andalso approx (1.0e~12, Vector.sub (v, 2), 0.5)
            andalso approx (1.0e~12, Vector.sub (v, 3), 2.0)
        | NONE => false);
      Expect.raises ("Text kernel rejects trailing junk in number",
        isAstroErr AstroError.FormatError,
        fn () => AstroEphem.parseTextKernel AstroLimits.default "\\begindata\nX = 123abc\n\\begintext");
      Expect.raises ("Text kernel rejects overflowing integer in @date",
        isAstroErr AstroError.FormatError,
        fn () => AstroEphem.parseTextKernel AstroLimits.default "\\begindata\nT = @99999999999999999999-JAN-1\n\\begintext");
      Expect.raises ("ELP2000 extreme JD raises OutOfRange (never NaN)",
        isAstroErr AstroError.OutOfRange,
        fn () => AstroEphem.stateRelative AstroEphem.BuiltInFull {
          target = AstroEphem.Moon,
          observer = AstroEphem.Earth,
          time = AstroTime.fromJd (AstroTime.TDB, 1.0e12),
          mode = AstroEphem.Geometric
        });
      check ("Polar day at +89 deg has no rise/set and finds upper transit", polarNoRiseSet);
      Expect.raises ("findRiseSetTransit rejects huge search window with LimitExceeded",
        isAstroErr AstroError.LimitExceeded,
        fn () => AstroEphem.findRiseSetTransit AstroEphem.BuiltInEpv00 ctxPolar {
          body = AstroEphem.Sun,
          horizon = AstroEphem.StandardRefracted,
          start = tPolStart,
          stop = AstroTime.addDays (tPolStart, 100000.0)
        });
      AstroEphem.closeSpk kB1950;
      AstroEphem.closeSpk kAudit
    end

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.Error e => Expect.fail (AstroError.format e)

  val tests =
    Test.describe "astro/ephem_orbit"
      [Test.it "epv00-and-builtin-full" (fn () => wrapDiag testEpv00AndBuiltInFull),
       Test.it "phenomena-rise-phases-eclipses" (fn () => wrapDiag testPhenomena),
       Test.it "synthetic-spk-de-text-kernels" (fn () => wrapDiag testSyntheticSpkDeAndTextKernels),
       Test.it "ephem-audit-regressions" (fn () => wrapDiag testEphemAuditRegressions),
       Test.it "kepler-equinoctial-lambert" (fn () => wrapDiag testKeplerEquinoctialAndLambert),
       Test.it "prop-kepler-conservation" propKeplerEllipticAndPropConservation,
       Test.it "mpc-tle-omm-sgp4" (fn () => wrapDiag testMpcTleOmmAndSgp4)]
end

structure AstroEphemOrbitTestsMain =
  Main (struct val name = "astro/ephem_orbit" val tests = AstroEphemOrbitTests.tests end)
val () = AstroEphemOrbitTestsMain.main ()
