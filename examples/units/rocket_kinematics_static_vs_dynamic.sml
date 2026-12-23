(* Standalone Rune-only example: Two-stage orbital launch kinematics using
   compile-time `StaticQty`, custom `StaticDimFn` specific impulse, affine
   temperature point/delta tracking, lossless `toDyn`/`fromDyn` handoff, and
   `UnitFormat` (`StyleUnicode` and `StyleSiunitx`) telemetry reporting.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure RocketKinematicsStaticVsDynamicExample =
struct
  structure SpecificImpulse = StaticDimFn (val unit = SiUnits.second)

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("rocket_kinematics_static_vs_dynamic failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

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
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* 1. Standard gravity and vehicle stage parameters via compile-time StaticQty. *)
      val g0Dyn = PhysConst.asQuantity (Option.valOf (PhysConst.lookup "standard_acceleration_of_gravity"))
      val g0 = StaticQty.fromDyn StaticQty.tagAcceleration g0Dyn

      (* Stage 1 (booster + upper stack) *)
      val m0Stage1 = StaticQty.kilograms 549054.0
      val mfStage1 = StaticQty.kilograms 137000.0
      val thrust1 = StaticQty.newtons 7607000.0
      val burn1 = StaticQty.seconds 162.0
      val isp1 = SpecificImpulse.fromCanonical 282.0

      (* Stage 2 (orbital upper stage + payload) *)
      val m0Stage2 = StaticQty.kilograms 111500.0
      val mfStage2 = StaticQty.kilograms 18500.0
      val thrust2 = StaticQty.newtons 981000.0
      val burn2 = StaticQty.seconds 397.0
      val isp2 = SpecificImpulse.fromCanonical 348.0

      (* Tsiolkovsky delta-v: dv = Isp * g0 * ln(m0 / mf) *)
      fun stageDeltaV (isp : SpecificImpulse.t, m0 : StaticQty.mass StaticQty.qty, mf : StaticQty.mass StaticQty.qty) : StaticQty.velocity StaticQty.qty =
        let
          val ve = StaticQty.scale (SpecificImpulse.toCanonical isp, StaticQty.velocityFromAccelTime (g0, StaticQty.seconds 1.0))
          val massRatio = StaticQty.ratio (m0, mf)
        in
          StaticQty.scale (Math.ln massRatio, ve)
        end

      val dv1 = stageDeltaV (isp1, m0Stage1, mfStage1)
      val dv2 = stageDeltaV (isp2, m0Stage2, mfStage2)
      val dvTotal = StaticQty.add (dv1, dv2)
      val () = need (StaticQty.inMetersPerSec dvTotal > 9000.0,
                     "total delta-v insufficient for LEO")

      (* Liftoff net acceleration and thrust-to-weight ratio *)
      val weight1 = StaticQty.forceFromMassAccel (m0Stage1, g0)
      val netForce1 = StaticQty.sub (thrust1, weight1)
      val accelLiftoff = StaticQty.accelFromForceMass (netForce1, m0Stage1)
      val twrLiftoff = StaticQty.ratio (thrust1, weight1)
      val () = need (twrLiftoff > 1.3 andalso StaticQty.inMetersPerSec2 accelLiftoff > 3.0,
                     "liftoff TWR out of expected range")

      (* Max-Q dynamic pressure at v = 420 m/s, rho = 0.413 kg/m^3 *)
      val vMaxQ = StaticQty.metersPerSec 420.0
      val qMax = StaticQty.pascals (0.5 * 0.413 * StaticQty.inMetersPerSec vMaxQ * StaticQty.inMetersPerSec vMaxQ)
      val fairingArea = StaticQty.areaFromLengths (StaticQty.meters 5.2, StaticQty.meters 3.141592653589793)
      val aeroLoad = StaticQty.forceFromPressureArea (qMax, fairingArea)

      (* Payload orbital kinetic energy at MECO & fairing latch torque (distinct static kinds) *)
      val payloadMass = StaticQty.kilograms 5200.0
      val kePayload = StaticQty.kineticEnergy (payloadMass, dvTotal)
      val latchTorque = StaticQty.torqueFromForceLength (StaticQty.newtons 4200.0, StaticQty.meters 0.45)

      (* 2. Affine temperature point/delta tracking for LOX tank & pad telemetry *)
      val padTemp = StaticQty.celsiusPoint 21.5
      val solarHeating = StaticQty.kelvinDelta 4.2
      val padTempWarmed = StaticQty.pointAdd (padTemp, solarHeating)
      val tempRise = StaticQty.pointSub (padTempWarmed, padTemp)
      val () = need (approx (1.0e~12, StaticQty.inCelsius padTempWarmed, 25.7),
                     "affine temperature addition mismatch")
      val () = need (approx (1.0e~12, StaticQty.inKelvinDelta tempRise, 4.2),
                     "affine temperature subtraction mismatch")

      (* Lossless pointToDyn / pointFromDyn across degC -> degF -> K -> StaticQty *)
      val padDynC = StaticQty.pointToDyn StaticQty.tagTemp padTempWarmed
      val padDynF = Quantity.pointTo (padDynC, SiUnits.degF)
      val padDynK = Quantity.pointTo (padDynF, SiUnits.kelvin)
      val padRoundTrip = StaticQty.pointFromDyn StaticQty.tagTemp padDynK
      val () = need (approx (1.0e~11, StaticQty.inCelsius padRoundTrip, 25.7),
                     "temperature pointToDyn/pointFromDyn round-trip failed")

      (* 3. Lossless toDyn / fromDyn handoff for linear & custom SpecificImpulse quantities *)
      val dvDyn = StaticQty.toDyn StaticQty.tagVelocity dvTotal
      val kmPerH = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      val mph = Unit.divOp (SiUnits.mile, SiUnits.hour)
      val dvKmh = Quantity.to (dvDyn, kmPerH)
      val dvMph = Quantity.to (dvKmh, mph)
      val dvRoundTrip = StaticQty.fromDyn StaticQty.tagVelocity (Quantity.to (dvMph, Unit.divOp (SiUnits.meter, SiUnits.second)))
      val () = need (StaticQty.close {relTol = 1.0e~12, absTol = 1.0e~9} (dvTotal, dvRoundTrip),
                     "velocity toDyn/fromDyn round-trip failed")

      val isp1Dyn = SpecificImpulse.toDyn isp1
      val isp1Ms = Quantity.to (isp1Dyn, SiUnits.millisecond)
      val isp1Back = SpecificImpulse.fromDyn isp1Ms
      val () = need (approx (1.0e~12, SpecificImpulse.toCanonical isp1Back, 282.0),
                     "SpecificImpulse toDyn/fromDyn round-trip failed")

      (* 4. Mixed Imperial / SI formatting & UnitFormat (StyleUnicode + StyleSiunitx) *)
      val fairHeightDyn = StaticQty.toDyn StaticQty.tagLength (StaticQty.meters 1.82)
      val fairMixedImp = Quantity.decompose (fairHeightDyn, [SiUnits.foot, SiUnits.inch])
      val leoAltDyn = StaticQty.toDyn StaticQty.tagLength (StaticQty.kilometers 408.65)
      val leoMixedSi = Quantity.decompose (leoAltDyn, [SiUnits.kilometer, SiUnits.meter])

      val keDyn = StaticQty.toDyn StaticQty.tagEnergy kePayload
      val keCompact = Quantity.toCompact {binary = false} keDyn
      val torqueDyn = StaticQty.toDyn StaticQty.tagTorque latchTorque
      val accelDyn = StaticQty.toDyn StaticQty.tagAcceleration accelLiftoff
      val totalBurnDyn = StaticQty.toDyn StaticQty.tagTime (StaticQty.add (burn1, burn2))
      val burnMixed = Quantity.decompose (totalBurnDyn, [SiUnits.minute, SiUnits.second])

      val fmtAsc = UnitFormat.defaultConfig
      val fmtUni = UnitFormat.unicodeConfig
      val fmtSi = UnitFormat.siunitxConfig

      val report = String.concat [
        "=== Two-Stage Orbital Launch Telemetry Report ===\n",
        "Stage 1 delta-v (Unicode):   ", UnitFormat.formatQuantity fmtUni (StaticQty.toDyn StaticQty.tagVelocity dv1), "\n",
        "Stage 1 delta-v (siunitx):   ", UnitFormat.formatQuantity fmtSi (StaticQty.toDyn StaticQty.tagVelocity dv1), "\n",
        "Stage 2 delta-v (Unicode):   ", UnitFormat.formatQuantity fmtUni (StaticQty.toDyn StaticQty.tagVelocity dv2), "\n",
        "Total delta-v (m/s):         ", UnitFormat.formatQuantity fmtUni dvDyn, "\n",
        "Total delta-v (km/h):        ", UnitFormat.formatQuantity fmtUni dvKmh, "\n",
        "Total delta-v (mph):         ", UnitFormat.formatQuantity fmtAsc dvMph, "\n",
        "Total delta-v (siunitx):     ", UnitFormat.formatQuantity fmtSi dvDyn, "\n",
        "Stage 1 Isp (custom dim):    ", UnitFormat.formatQuantity fmtUni isp1Dyn,
          " (", UnitFormat.formatQuantity fmtSi isp1Ms, ")\n",
        "Stage 2 Isp (custom dim):    ", UnitFormat.formatQuantity fmtUni (SpecificImpulse.toDyn isp2), "\n",
        "Liftoff TWR:                 ", fmtFix (3, twrLiftoff), "\n",
        "Liftoff accel (Unicode):     ", UnitFormat.formatQuantity fmtUni accelDyn, "\n",
        "Liftoff accel (siunitx):     ", UnitFormat.formatQuantity fmtSi accelDyn, "\n",
        "Max-Q dynamic pressure:      ", UnitFormat.formatQuantity fmtUni (StaticQty.toDyn StaticQty.tagPressure qMax), "\n",
        "Fairing aero load:           ", UnitFormat.formatQuantity fmtUni (StaticQty.toDyn StaticQty.tagForce aeroLoad), "\n",
        "Payload MECO kinetic energy: ", UnitFormat.formatQuantity fmtUni keCompact, "\n",
        "Payload KE (siunitx):        ", UnitFormat.formatQuantity fmtSi keCompact, "\n",
        "Fairing latch torque:        ", UnitFormat.formatQuantity fmtUni torqueDyn, "\n",
        "Total burn time (mixed):     ", UnitFormat.formatMixed fmtAsc burnMixed, "\n",
        "LEO target alt (mixed SI):   ", UnitFormat.formatMixed fmtUni leoMixedSi, "\n",
        "Vehicle datum (mixed Imp):   ", UnitFormat.formatMixed fmtAsc fairMixedImp, "\n",
        "Pad temp warmed (degC):      ", UnitFormat.formatPoint fmtUni padDynC, " -> ",
                                           UnitFormat.formatPoint fmtAsc padDynF, "\n",
        "Pad temp warmed (K, siunitx):", UnitFormat.formatPoint fmtSi padDynK, "\n",
        "Temp rise delta (Unicode):   ", UnitFormat.formatQuantity fmtUni (StaticQty.toDyn StaticQty.tagTemp tempRise), "\n"
      ]

      val () = need (String.isSubstring "\\qty{" report, "missing siunitx formatting")
      val () = need (String.isSubstring "\194\183" report orelse String.isSubstring "\194\178" report,
                     "missing Unicode formatting")

      val outBytes =
        withOutputDir (outOpt, fn dir =>
          let
            val p = OS.Path.concat (dir, "rocket_telemetry_report.txt")
            val () = writeText (p, report)
            val sz = Position.toInt (OS.FileSys.fileSize p)
            val () = need (sz > 0, "empty telemetry report")
          in sz end)
    in
      print "Rocket Kinematics (StaticQty vs Dynamic Quantity) Example\n";
      print ("  dv1=" ^ fmtFix (1, StaticQty.inMetersPerSec dv1) ^
             " m/s dv2=" ^ fmtFix (1, StaticQty.inMetersPerSec dv2) ^
             " m/s total=" ^ fmtFix (1, StaticQty.inMetersPerSec dvTotal) ^ " m/s\n");
      print ("  TWR=" ^ fmtFix (3, twrLiftoff) ^
             " pad=" ^ fmtFix (1, StaticQty.inCelsius padRoundTrip) ^ " degC" ^
             " report=" ^ Int.toString outBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  saved: " ^ dir ^ " (rocket_telemetry_report.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: rocket_kinematics_static_vs_dynamic [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = RocketKinematicsStaticVsDynamicExample.main ()
