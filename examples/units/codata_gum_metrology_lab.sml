(* Standalone Rune-only example: Re-deriving CODATA 2022 fundamental constants
   (alpha, R_inf, a_0, E_h, sigma) from PhysConst via both GUM correlated
   UncertainQuantity (with covariance cancellation and PDG parenthesis
   formatting) and certified 256-bit UnitBall interval enclosures.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure CodataGumMetrologyLabExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("codata_gum_metrology_lab failed: " ^ msg)

  fun approxRel (relTol : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmtSci (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.SCI (SOME n)) (~x)
    else Real.fmt (StringCvt.SCI (SOME n)) x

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

  fun reqEntry (id : string) : PhysConst.const_entry =
    case PhysConst.lookup id of
      SOME e => e
    | NONE => raise Fail ("missing CODATA constant: " ^ id)

  fun runExample (outOpt : string option) : unit =
    let
      (* 1. GUM UncertainQuantity re-derivations from CODATA 2022 building blocks *)
      val c = PhysConst.c
      val h = PhysConst.h
      val hbar = PhysConst.hbar
      val e = PhysConst.eCharge
      val kB = PhysConst.kB
      val eps0 = PhysConst.eps0
      val me = PhysConst.mElectron

      val fourPi = UncertainQuantity.exact (4.0 * Math.pi, Unit.dimensionless)
      val two = UncertainQuantity.exact (2.0, Unit.dimensionless)
      val fifteen = UncertainQuantity.exact (15.0, Unit.dimensionless)
      val twoPi5 = UncertainQuantity.exact (2.0 * Math.pow (Math.pi, 5.0), Unit.dimensionless)

      (* alpha = e^2 / (4 * pi * eps_0 * hbar * c) *)
      val alphaDen =
        UncertainQuantity.mul (fourPi,
          UncertainQuantity.mul (eps0, UncertainQuantity.mul (hbar, c)))
      val alphaGum = UncertainQuantity.to (
        UncertainQuantity.divOp (UncertainQuantity.pow (e, 2), alphaDen),
        Unit.dimensionless)

      (* R_inf = alpha^2 * m_e * c / (2 * h) *)
      val invMeter = Unit.inv SiUnits.meter
      val rInfGum = UncertainQuantity.to (
        UncertainQuantity.divOp (
          UncertainQuantity.mul (UncertainQuantity.pow (alphaGum, 2),
            UncertainQuantity.mul (me, c)),
          UncertainQuantity.mul (two, h)),
        invMeter)

      (* a_0 = hbar / (alpha * m_e * c) *)
      val a0Gum = UncertainQuantity.to (
        UncertainQuantity.divOp (hbar,
          UncertainQuantity.mul (alphaGum, UncertainQuantity.mul (me, c))),
        SiUnits.meter)

      (* E_h = 2 * R_inf * h * c *)
      val ehGum = UncertainQuantity.to (
        UncertainQuantity.mul (two,
          UncertainQuantity.mul (rInfGum, UncertainQuantity.mul (h, c))),
        SiUnits.joule)

      (* sigma = 2 * pi^5 * k_B^4 / (15 * h^3 * c^2) (exact 2019 SI) *)
      val sigmaUnit = Unit.divOp (SiUnits.watt,
        Unit.mul (Unit.pow (SiUnits.meter, 2), Unit.pow (SiUnits.kelvin, 4)))
      val sigmaGum = UncertainQuantity.to (
        UncertainQuantity.divOp (
          UncertainQuantity.mul (twoPi5, UncertainQuantity.pow (kB, 4)),
          UncertainQuantity.mul (fifteen,
            UncertainQuantity.mul (UncertainQuantity.pow (h, 3), UncertainQuantity.pow (c, 2)))),
        sigmaUnit)

      (* Verify GUM re-derivations match tabulated CODATA 2022 values *)
      val () = need (approxRel (1.0e~7, 0.0, UncertainQuantity.value alphaGum, UncertainQuantity.value PhysConst.alpha),
                     "alpha GUM mismatch")
      val () = need (approxRel (1.0e~7, 0.0, UncertainQuantity.value rInfGum, UncertainQuantity.value PhysConst.rydberg),
                     "R_inf GUM mismatch")
      val () = need (approxRel (1.0e~7, 0.0, UncertainQuantity.value a0Gum, UncertainQuantity.value PhysConst.bohrRadius),
                     "a_0 GUM mismatch")
      val () = need (approxRel (1.0e~7, 0.0, UncertainQuantity.value ehGum, UncertainQuantity.value PhysConst.hartreeEnergy),
                     "E_h GUM mismatch")
      val () = need (approxRel (1.0e~12, 0.0, UncertainQuantity.value sigmaGum, UncertainQuantity.value PhysConst.stefanBoltzmann),
                     "sigma GUM mismatch")
      val () = need (UncertainQuantity.stdUnc sigmaGum < 1.0e~20,
                     "sigma must be exact in 2019 SI")

      (* 2. GUM covariance cancellation tests *)
      (* (a) Identity E_h / (alpha^2 * m_e * c^2) = 1 +/- 0 through shared sensitivities *)
      val ehDirect = UncertainQuantity.to (
        UncertainQuantity.mul (UncertainQuantity.pow (alphaGum, 2),
          UncertainQuantity.mul (me, UncertainQuantity.pow (c, 2))),
        SiUnits.joule)
      val ehCancelRatio = UncertainQuantity.divOp (ehGum, ehDirect)
      val ehCancelDiff = UncertainQuantity.sub (ehGum, ehDirect)
      val () = need (approxRel (1.0e~12, 1.0e~15, UncertainQuantity.value ehCancelRatio, 1.0)
                     andalso UncertainQuantity.stdUnc ehCancelRatio < 1.0e~14,
                     "GUM self-cancellation failed in ratio")
      val () = need (UncertainQuantity.stdUnc ehCancelDiff < 1.0e~30,
                     "GUM self-cancellation failed in difference")

      (* (b) Correlated bridge measurement via fromCorrelated (rho = 0.90) *)
      val stdA = 0.05
      val stdB = 0.05
      val rho = 0.90
      val covAB = rho * stdA * stdB
      val corrVec = UncertainQuantity.fromCorrelated {
        means = Vector.fromList [100.000, 99.850],
        covMatrix = Vector.fromList [
          Vector.fromList [stdA * stdA, covAB],
          Vector.fromList [covAB, stdB * stdB]
        ],
        units = Vector.fromList [SiUnits.ohm, SiUnits.ohm],
        tags = Vector.fromList [SOME "R_ref", SOME "R_test"]
      }
      val rRef = Vector.sub (corrVec, 0)
      val rTest = Vector.sub (corrVec, 1)
      val rDiff = UncertainQuantity.sub (rRef, rTest)
      val corrMeasured = Option.valOf (UncertainQuantity.correlation (rRef, rTest))
      val expectedDiffUnc = Math.sqrt (stdA * stdA + stdB * stdB - 2.0 * covAB)
      val () = need (approxRel (1.0e~12, 0.0, corrMeasured, rho),
                     "correlation coefficient mismatch")
      val () = need (approxRel (1.0e~12, 0.0, UncertainQuantity.stdUnc rDiff, expectedDiffUnc),
                     "correlated difference uncertainty mismatch")

      (* 3. Certified 256-bit UnitBall interval enclosures *)
      val prec = 256
      val piBall = UnitBall.make (RealConst.pi prec, Unit.dimensionless)
      val cB = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "speed_of_light_in_vacuum")
      val hB = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "planck_constant")
      val hbarB = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "reduced_planck_constant")
      val eB = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "elementary_charge")
      val kBB = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "boltzmann_constant")
      val eps0B = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "vacuum_electric_permittivity")
      val meB = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "electron_mass")

      val twoB = UnitBall.make (RealBall.fromInt 2, Unit.dimensionless)
      val fourB = UnitBall.make (RealBall.fromInt 4, Unit.dimensionless)
      val fifteenB = UnitBall.make (RealBall.fromInt 15, Unit.dimensionless)

      val alphaB = UnitBall.to {prec = prec} (
        UnitBall.divOp {prec = prec} (
          UnitBall.pow {prec = prec} (eB, 2),
          UnitBall.mul {prec = prec} (
            UnitBall.mul {prec = prec} (fourB, piBall),
            UnitBall.mul {prec = prec} (eps0B, UnitBall.mul {prec = prec} (hbarB, cB)))),
        Unit.dimensionless)

      val rInfB = UnitBall.to {prec = prec} (
        UnitBall.divOp {prec = prec} (
          UnitBall.mul {prec = prec} (
            UnitBall.pow {prec = prec} (alphaB, 2),
            UnitBall.mul {prec = prec} (meB, cB)),
          UnitBall.mul {prec = prec} (twoB, hB)),
        invMeter)

      val a0B = UnitBall.to {prec = prec} (
        UnitBall.divOp {prec = prec} (hbarB,
          UnitBall.mul {prec = prec} (alphaB, UnitBall.mul {prec = prec} (meB, cB))),
        SiUnits.meter)

      val ehB = UnitBall.to {prec = prec} (
        UnitBall.mul {prec = prec} (twoB,
          UnitBall.mul {prec = prec} (rInfB, UnitBall.mul {prec = prec} (hB, cB))),
        SiUnits.joule)

      val sigmaB = UnitBall.to {prec = prec} (
        UnitBall.divOp {prec = prec} (
          UnitBall.mul {prec = prec} (
            UnitBall.mul {prec = prec} (twoB, UnitBall.pow {prec = prec} (piBall, 5)),
            UnitBall.pow {prec = prec} (kBB, 4)),
          UnitBall.mul {prec = prec} (fifteenB,
            UnitBall.mul {prec = prec} (UnitBall.pow {prec = prec} (hB, 3), UnitBall.pow {prec = prec} (cB, 2)))),
        sigmaUnit)

      (* Overlap checks against 3-sigma tabulated CODATA 2022 balls *)
      val alphaTab3 = UnitBall.fromCodata {prec = prec, k = 3.0} (reqEntry "fine_structure_constant")
      val rInfTab3 = UnitBall.fromCodata {prec = prec, k = 3.0} (reqEntry "rydberg_constant")
      val a0Tab3 = UnitBall.fromCodata {prec = prec, k = 3.0} (reqEntry "bohr_radius")
      val ehTab3 = UnitBall.fromCodata {prec = prec, k = 3.0} (reqEntry "hartree_energy")
      val sigmaTab = UnitBall.fromCodata {prec = prec, k = 1.0} (reqEntry "stefan_boltzmann_constant")

      val () = need (RealBall.overlaps (UnitBall.ball alphaB, UnitBall.ball alphaTab3), "256-bit alpha ball overlap failed")
      val () = need (RealBall.overlaps (UnitBall.ball rInfB, UnitBall.ball rInfTab3), "256-bit R_inf ball overlap failed")
      val () = need (RealBall.overlaps (UnitBall.ball a0B, UnitBall.ball a0Tab3), "256-bit a_0 ball overlap failed")
      val () = need (RealBall.overlaps (UnitBall.ball ehB, UnitBall.ball ehTab3), "256-bit E_h ball overlap failed")
      val () = need (RealBall.overlaps (UnitBall.ball sigmaB, UnitBall.ball sigmaTab), "256-bit sigma ball overlap failed")

      (* Exact RealInf conversion 180 deg -> pi rad -> 256-bit UnitBall *)
      val deg180Inf = UnitBall.makeRealInf (RealInf.fromRational (Rational.fromInt 180), SiUnits.degree)
      val radPiInf = UnitBall.realInfTo (deg180Inf, SiUnits.radian)
      val radPiBall = UnitBall.realInfToBall {prec = prec} radPiInf
      val () = need (RealBall.overlaps (UnitBall.ball radPiBall, RealConst.pi prec),
                     "RealInf 180 deg -> pi rad mismatch")

      val report = String.concat [
        "=== CODATA 2022 Metrology Lab (GUM + 256-bit Certified UnitBall) ===\n",
        "Catalog count: ", Int.toString (PhysConst.count ()), " (", PhysConst.codataVersion, ")\n\n",
        "-- GUM Correlated UncertainQuantity Re-derivations --\n",
        "  alpha (GUM paren): ", UncertainQuantity.formatParen {uncDigits = 2} alphaGum, "\n",
        "  alpha (tab paren): ", UncertainQuantity.formatParen {uncDigits = 2} PhysConst.alpha, "\n",
        "  R_inf (GUM paren): ", UncertainQuantity.formatParen {uncDigits = 2} rInfGum, "\n",
        "  R_inf (tab paren): ", UncertainQuantity.formatParen {uncDigits = 2} PhysConst.rydberg, "\n",
        "  a_0   (GUM paren): ", UncertainQuantity.formatParen {uncDigits = 2} a0Gum, "\n",
        "  a_0   (tab paren): ", UncertainQuantity.formatParen {uncDigits = 2} PhysConst.bohrRadius, "\n",
        "  E_h   (GUM paren): ", UncertainQuantity.formatParen {uncDigits = 2} ehGum, "\n",
        "  E_h   (tab paren): ", UncertainQuantity.formatParen {uncDigits = 2} PhysConst.hartreeEnergy, "\n",
        "  sigma (GUM +/-):   ", UncertainQuantity.formatPlusMinus {ascii = true, sigDigits = 10} sigmaGum, "\n\n",
        "-- GUM Covariance Cancellation --\n",
        "  E_h / (alpha^2 m_e c^2): ", UncertainQuantity.formatParen {uncDigits = 2} ehCancelRatio,
          " (stdUnc=", fmtSci (3, UncertainQuantity.stdUnc ehCancelRatio), ")\n",
        "  Correlated R_ref - R_test (rho=", fmtFix (2, corrMeasured), "): ",
          UncertainQuantity.formatParen {uncDigits = 2} rDiff,
          " vs uncorr=", fmtFix (5, Math.sqrt (stdA * stdA + stdB * stdB)), " ohm\n\n",
        "-- Certified 256-bit UnitBall Enclosures --\n",
        "  alpha (256-bit): ", UnitBall.formatBall {mode = RealBall.FmtBall, digits = 14} alphaB, "\n",
        "  R_inf (256-bit): ", UnitBall.formatBall {mode = RealBall.FmtBall, digits = 14} rInfB, "\n",
        "  a_0   (256-bit): ", UnitBall.formatBall {mode = RealBall.FmtBall, digits = 14} a0B, "\n",
        "  E_h   (256-bit): ", UnitBall.formatBall {mode = RealBall.FmtBall, digits = 14} ehB, "\n",
        "  sigma (256-bit): ", UnitBall.formatBall {mode = RealBall.FmtInterval, digits = 14} sigmaB, "\n",
        "  180 deg -> rad:  ", UnitBall.formatBall {mode = RealBall.FmtBall, digits = 20} radPiBall, "\n"
      ]

      val outBytes =
        withOutputDir (outOpt, fn dir =>
          let
            val p = OS.Path.concat (dir, "codata_gum_metrology_report.txt")
            val () = writeText (p, report)
            val sz = Position.toInt (OS.FileSys.fileSize p)
            val () = need (sz > 0, "empty metrology report")
          in sz end)
    in
      print "CODATA 2022 + GUM + 256-bit UnitBall Metrology Lab Example\n";
      print ("  alpha=" ^ UncertainQuantity.formatParen {uncDigits = 2} alphaGum ^
             " R_inf=" ^ UncertainQuantity.formatParen {uncDigits = 2} rInfGum ^ "\n");
      print ("  E_h_ratio_unc=" ^ fmtSci (2, UncertainQuantity.stdUnc ehCancelRatio) ^
             " corr_diff_unc=" ^ fmtFix (5, UncertainQuantity.stdUnc rDiff) ^
             " report=" ^ Int.toString outBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  saved: " ^ dir ^ " (codata_gum_metrology_report.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: codata_gum_metrology_lab [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CodataGumMetrologyLabExample.main ()
