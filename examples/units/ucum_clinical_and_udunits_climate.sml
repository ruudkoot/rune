(* Standalone Rune-only example: HL7/FHIR clinical lab conversions via UCUM
   (mg/dL <-> mmol/L via UnitRegistry.chemistry, [pH], {RBC}, Cel <-> [degF])
   and CF-1.11 climate time series via Udunits ("days since 1850-01-01 00:00:00 UTC",
   CfNoLeap / Cf360Day) loaded into unit-checked UnitRel DataFrames with
   alignJoin and UnitRel.pretty.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure UcumClinicalAndUdunitsClimateExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("ucum_clinical_and_udunits_climate failed: " ^ msg)

  fun approxRel (relTol : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmtYmd (inst : DateTime.instant) : string =
    let
      val ymd = CivilDate.toYmd (DateTime.plainDate (DateTime.instantToUtcPlain inst))
      fun pad2 k = if k < 10 then "0" ^ Int.toString k else Int.toString k
    in
      Int.toString (#year ymd) ^ "-" ^ pad2 (#month ymd) ^ "-" ^ pad2 (#day ymd)
    end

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
      (* 1. HL7/FHIR Clinical Lab Conversions via UCUM v2.1 *)
      val uMgDl = #unit (Ucum.parse "mg/dL")
      val uMmolL = #unit (Ucum.parse "mmol/L")
      val rbcParsed = Ucum.parse "10*6.{RBC}/uL"
      val () = need (List.exists (fn a => #text a = "RBC") (#annotations rbcParsed),
                     "expected {RBC} UCUM annotation")
      val () = need (not (Option.isSome (Ucum.validate {mode = Ucum.CaseSensitive} "mg/dL")),
                     "valid UCUM mg/dL rejected")

      (* Fasting blood glucose: 90.0 mg/dL <-> mmol/L using glucose molar mass 180.156 g/mol *)
      val glucoseCtx = UnitRegistry.chemistry {molarMassKgPerMol = 0.180156}
      val glucosePolicy = UnitConvert.withContext glucoseCtx
      val fastingMgDl = 90.0
      val fastingMmolL = UnitConvert.convertRealWith glucosePolicy {
        src = uMgDl, dst = uMmolL, value = fastingMgDl
      }
      val backMgDl = UnitConvert.convertRealWith glucosePolicy {
        src = uMmolL, dst = uMgDl, value = fastingMmolL
      }
      val () = need (approxRel (1.0e~4, 0.0, fastingMmolL, 4.99567),
                     "glucose mg/dL -> mmol/L mismatch")
      val () = need (approxRel (1.0e~12, 0.0, backMgDl, fastingMgDl),
                     "glucose mmol/L -> mg/dL round-trip mismatch")

      (* Arterial blood pH 7.40 <-> [H+] mol/L *)
      val hPlusMolL = Ucum.convert {value = 7.40, fromCode = "[pH]", toCode = "mol/L"}
      val phRoundTrip = Ucum.convert {value = hPlusMolL, fromCode = "mol/L", toCode = "[pH]"}
      val () = need (approxRel (1.0e~10, 0.0, phRoundTrip, 7.40), "pH round-trip failed")

      (* Body temperature Cel <-> [degF] *)
      val bodyDegF = Ucum.convert {value = 37.0, fromCode = "Cel", toCode = "[degF]"}
      val feverCel = Ucum.convert {value = 101.3, fromCode = "[degF]", toCode = "Cel"}
      val () = need (approxRel (1.0e~12, 0.0, bodyDegF, 98.6), "37 Cel != 98.6 degF")
      val () = need (approxRel (1.0e~12, 0.0, feverCel, 38.5), "101.3 degF != 38.5 Cel")

      (* Clinical lab UnitRel DataFrame *)
      val patCol = RelCol.int "patient_id"
      val glucCol = RelCol.real "glucose"
      val bodyTempCol = RelCol.real "body_temp"
      val clinRaw = Rel.fromColumns [
        RelCol.fromList patCol [101, 102, 103],
        RelCol.fromRealVector glucCol (RealVector.fromList [85.0, 99.0, 142.0]),
        RelCol.fromRealVector bodyTempCol (RealVector.fromList [36.8, 37.0, 38.5])
      ]
      val clinSch =
        UnitRel.bindUnit ("glucose", uMgDl,
          UnitRel.bindUnit ("body_temp", SiUnits.degC, UnitRel.emptySchema))
      val clinUr = UnitRel.attach (clinRaw, clinSch)
      val clinMmol = UnitRel.convertColWith glucosePolicy (clinUr, glucCol, uMmolL)
      val clinFinal = UnitRel.convertCol (clinMmol, bodyTempCol, SiUnits.degF)
      val clinPretty = Pretty.render 100 (UnitRel.pretty {maxRows = 10, fmtConfig = UnitFormat.defaultConfig} clinFinal)

      (* 2. CF-1.11 Climate Time Series via Udunits *)
      val trNoLeap = Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 1850-01-01 00:00:00 UTC"
      val tr360 = Udunits.parseTimeRef {calendar = Udunits.Cf360Day} "days since 1850-01-01 00:00:00 UTC"
      val trNoLeap1950 = Udunits.parseTimeRef {calendar = Udunits.CfNoLeap} "days since 1950-01-01 00:00:00 UTC"

      (* 100 model years in CfNoLeap = 36500 days -> 1950-01-01; in Cf360Day = 36000 days -> 1950-01-01 *)
      val instNoLeap100 = Udunits.offsetToInstant (trNoLeap, 36500.0)
      val inst360_100 = Udunits.offsetToInstant (tr360, 36000.0)
      val offsetFrom1950 = Udunits.convertTimeRef {src = trNoLeap, dst = trNoLeap1950, offset = 36500.0}
      val () = need (fmtYmd instNoLeap100 = "1950-01-01", "CfNoLeap 36500d != 1950-01-01")
      val () = need (fmtYmd inst360_100 = "1950-01-01", "Cf360Day 36000d != 1950-01-01")
      val () = need (approxRel (1.0e~12, 1.0e~12, offsetFrom1950, 0.0), "CfNoLeap epoch shift mismatch")

      (* 3. Climate UnitRel DataFrames + alignJoin across compatible time units (days vs hours) *)
      val uHpa = Udunits.parseUnit "hPa"
      val uWm2 = Udunits.parseUnit "W m-2"
      val dayKeyCol = RelCol.real "time_axis"
      val hourKeyCol = RelCol.real "obs_hours"
      val tAirCol = RelCol.real "t_air"
      val pSfcCol = RelCol.real "p_sfc"
      val swFluxCol = RelCol.real "sw_flux"

      val metRel = Rel.fromColumns [
        RelCol.fromRealVector dayKeyCol (RealVector.fromList [0.0, 365.0, 730.0]),
        RelCol.fromRealVector tAirCol (RealVector.fromList [14.2, 14.5, 14.9]),
        RelCol.fromRealVector pSfcCol (RealVector.fromList [1013.25, 1008.40, 1016.10])
      ]
      val metSch = UnitRel.fromUdunitsMeta [
        ("time_axis", "day"),
        ("t_air", "degC"),
        ("p_sfc", "hPa")
      ]
      val metUr = UnitRel.attach (metRel, metSch)

      val radRel = Rel.fromColumns [
        RelCol.fromRealVector hourKeyCol (RealVector.fromList [0.0, 8760.0, 17520.0]),
        RelCol.fromRealVector swFluxCol (RealVector.fromList [340.2, 341.1, 340.8])
      ]
      val radSch =
        UnitRel.bindUnit ("obs_hours", SiUnits.hour,
          UnitRel.bindUnit ("sw_flux", uWm2, UnitRel.emptySchema))
      val radUr = UnitRel.attach (radRel, radSch)

      val joinedUr = UnitRel.alignJoin {
        left = metUr,
        right = radUr,
        leftKey = dayKeyCol,
        rightKey = hourKeyCol
      }
      val () = need (Rel.nrows (UnitRel.rel joinedUr) = 3, "alignJoin row count mismatch")

      val joinedPa = UnitRel.convertCol (joinedUr, pSfcCol, SiUnits.pascal)
      val joinedKelvin = UnitRel.convertCol (joinedPa, tAirCol, SiUnits.kelvin)
      val meanTempK = UnitRel.meanCol (joinedKelvin, tAirCol)
      val meanFlux = UnitRel.meanCol (joinedKelvin, swFluxCol)
      val () = need (approxRel (1.0e~6, 0.0, Quantity.value meanTempK, 287.6833333),
                     "mean air temperature K mismatch")
      val () = need (Unit.sameUnit (Option.valOf (UnitRel.lookupUnit (UnitRel.schema joinedPa, "p_sfc")),
                                    SiUnits.pascal),
                     "p_sfc unit not updated to Pa")
      val _ = uHpa

      val udMeta = UnitRel.toUdunitsMeta (UnitRel.schema joinedKelvin)
      val metaLines = String.concat (List.map (fn (c, s) => "    " ^ c ^ ": " ^ s ^ "\n") udMeta)
      val climPretty = Pretty.render 100 (UnitRel.pretty {maxRows = 10, fmtConfig = UnitFormat.defaultConfig} joinedKelvin)

      val report = String.concat [
        "=== UCUM v2.1 Clinical & UDUNITS-2/CF-1.11 Climate Report ===\n\n",
        "-- Clinical Lab (UCUM v", Ucum.ucumVersion, ") --\n",
        "  Glucose 90.0 mg/dL -> ", fmtFix (4, fastingMmolL), " mmol/L\n",
        "  Arterial pH 7.40   -> ", Real.fmt (StringCvt.SCI (SOME 4)) hPlusMolL, " mol/L H+\n",
        "  Body temp 37.0 Cel -> ", fmtFix (1, bodyDegF), " [degF]\n",
        "  RBC code '10*6.{RBC}/uL' canonical: ", #canonicalCode rbcParsed, "\n\n",
        "Clinical UnitRel DataFrame (converted to mmol/L and degF):\n",
        clinPretty, "\n\n",
        "-- Climate Time Axis (UDUNITS-2 ", Udunits.udunitsVersion, " / CF-1.11) --\n",
        "  CfNoLeap 36500 d since 1850-01-01 -> ", fmtYmd instNoLeap100, "\n",
        "  Cf360Day 36000 d since 1850-01-01 -> ", fmtYmd inst360_100, "\n",
        "  CfNoLeap shifted to 1950-01-01    -> ", fmtFix (1, offsetFrom1950), " d\n",
        "  Mean T_air = ", UnitFormat.formatQuantity UnitFormat.defaultConfig meanTempK,
        ", Mean SW flux = ", UnitFormat.formatQuantity UnitFormat.defaultConfig meanFlux, "\n",
        "  Joined UDUNITS metadata:\n", metaLines, "\n",
        "Joined Climate UnitRel DataFrame (alignJoin days <-> hours, converted to K & Pa):\n",
        climPretty, "\n"
      ]

      val outBytes =
        withOutputDir (outOpt, fn dir =>
          let
            val p = OS.Path.concat (dir, "ucum_udunits_report.txt")
            val () = writeText (p, report)
            val sz = Position.toInt (OS.FileSys.fileSize p)
            val () = need (sz > 0, "empty UCUM/UDUNITS report")
          in sz end)
    in
      print "UCUM v2.1 Clinical & UDUNITS-2/CF-1.11 Climate Example\n";
      print ("  glucose: 90 mg/dL = " ^ fmtFix (3, fastingMmolL) ^ " mmol/L" ^
             ", 37.0 Cel = " ^ fmtFix (1, bodyDegF) ^ " degF\n");
      print ("  joined_rows=" ^ Int.toString (Rel.nrows (UnitRel.rel joinedKelvin)) ^
             " meanT=" ^ fmtFix (2, Quantity.value meanTempK) ^ "K" ^
             " report=" ^ Int.toString outBytes ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  saved: " ^ dir ^ " (ucum_udunits_report.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: ucum_clinical_and_udunits_climate [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = UcumClinicalAndUdunitsClimateExample.main ()
