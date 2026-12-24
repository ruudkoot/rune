(* M16 16 MiB fixed-heap adversarial bomb-resistance & bounded-memory throughput
   proof for `lib/units` (`--heap-size 16777216 --heap-limit 16777216`):
     1. Rational exponent & IntInf explosion bombs
     2. Deep parenthesis nesting bombs (10,000 parens)
     3. Token / term flood bombs (50,000 factors)
     4. UCUM annotation & arbitrary bracket bombs
     5. Registry cyclic alias & exponential definition chain bombs
     6. 200,000-line registry flood bomb
     7. 1,000-variable Buckingham Pi matrix bomb
     8. UDUNITS-2 extreme year epoch bomb
     9. QuantityVec 100,000,000-element pre-allocation bomb
    10. UncertainQuantity non-PSD / non-symmetric / oversized Cholesky bombs
    11. Bounded-memory throughput inside 16 MiB heap:
        - 250,000-element QuantityVec m/s -> mph -> km/h + sum/mean/norm2
        - 10,000 sequential UCUM & UDUNITS-2 parse + convert + format loops
        - Simultaneous CODATA 2022 + UCUM v2.1 + UDUNITS-2 verification *)
structure UnitsBombBound =
struct
  fun expectUnit (name : string, codes : UnitError.code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn UnitError.Error {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  (* 1. Rational exponent & IntInf explosion bombs *)
  fun bomb1ExponentExplosion () : bool =
    let
      val eLimit = [UnitError.LimitExceeded]
    in
      expectUnit ("format-10pow9999999", eLimit,
        fn () => UnitFormat.parseUnit "(10^9999999) m")
      andalso expectUnit ("format-km-pow-1000000", eLimit,
        fn () => UnitFormat.parseUnit "km^1000000")
      andalso expectUnit ("format-nested-km100-pow3", eLimit,
        fn () => UnitFormat.parseUnit "((km^100)^100)^100")
      andalso expectUnit ("format-nested-m100-pow101", eLimit,
        fn () => UnitFormat.parseUnit "((m^100)^100)^101")
      andalso expectUnit ("ucum-10star9999999", eLimit,
        fn () => Ucum.parse "10*9999999.m")
      andalso expectUnit ("ucum-km9999999", eLimit,
        fn () => Ucum.parse "km9999999")
      andalso expectUnit ("udunits-km-pow-1000000", eLimit,
        fn () => Udunits.parseUnit "km^1000000")
      andalso expectUnit ("unit-factorPow-bits", eLimit,
        fn () => Unit.factorPow (Unit.factorFromInt 10, 5000))
    end

  (* 2. Deep parenthesis nesting bombs (10,000 parens) *)
  fun bomb2DeepParens () : bool =
    let
      val deep = BombHarness.repeatStr ("(", 10000) ^ "m" ^ BombHarness.repeatStr (")", 10000)
      val eLimit = [UnitError.LimitExceeded]
    in
      expectUnit ("format-10k-parens", eLimit, fn () => UnitFormat.parseUnit deep)
      andalso expectUnit ("ucum-10k-parens", eLimit, fn () => Ucum.parse deep)
      andalso expectUnit ("udunits-10k-parens", eLimit, fn () => Udunits.parseUnit deep)
    end

  (* 3. Token / term flood bombs (50,000 factors) *)
  fun bomb3TokenTermFlood () : bool =
    let
      val eLimit = [UnitError.LimitExceeded]
      val r1 = expectUnit ("format-50k-terms", eLimit,
        fn () => UnitFormat.parseUnit ("m" ^ BombHarness.repeatStr ("*m", 50000)))
      val r2 = expectUnit ("ucum-50k-terms", eLimit,
        fn () => Ucum.parse ("m" ^ BombHarness.repeatStr (".m", 50000)))
      val r3 = expectUnit ("udunits-50k-terms", eLimit,
        fn () => Udunits.parseUnit ("m" ^ BombHarness.repeatStr (" m", 50000)))
      val () = Runtime.collect ()
    in
      r1 andalso r2 andalso r3
    end

  (* 4. UCUM annotation & arbitrary bracket bombs *)
  fun bomb4UcumAnnAndBracket () : bool =
    let
      val r1 = expectUnit ("ucum-2mb-unterm-brace", [UnitError.LimitExceeded],
        fn () => Ucum.parse ("m{" ^ BombHarness.repeatStr ("a", 1100000)))
      val r2 = expectUnit ("ucum-2mb-unterm-bracket", [UnitError.LimitExceeded],
        fn () => Ucum.parse ("m[" ^ BombHarness.repeatStr ("a", 1100000)))
      val r3 = expectUnit ("ucum-nested-braces", [UnitError.ParseError],
        fn () => Ucum.parse "m{{{a}}}")
      val r4 = expectUnit ("ucum-nested-brackets", [UnitError.ParseError],
        fn () => Ucum.parse "m[[a]]")
      val r5 = expectUnit ("ucum-multi-mb-input", [UnitError.LimitExceeded],
        fn () => Ucum.parse (BombHarness.repeatStr ("m.", 600000) ^ "m"))
      val () = Runtime.collect ()
    in
      r1 andalso r2 andalso r3 andalso r4 andalso r5
    end

  (* 5. Registry cyclic alias & exponential definition chain bombs *)
  fun bomb5RegistryCycleAndChain () : bool =
    let
      val cycText = "cyc_a = cyc_b\ncyc_b = cyc_c\ncyc_c = cyc_a\n"
      val expChain =
        "u0 = 1000 * m\n"
        ^ String.concat (List.tabulate (40, fn i =>
            "u" ^ Int.toString (i + 1) ^ " = u" ^ Int.toString i
            ^ " * u" ^ Int.toString i ^ "\n"))
    in
      expectUnit ("registry-cycle-3", [UnitError.CyclicDefinition],
        fn () => UnitRegistry.loadDefinitions {sourceName = NONE, text = cycText} UnitRegistry.default)
      andalso expectUnit ("registry-exp-chain-40", [UnitError.LimitExceeded],
        fn () => UnitRegistry.loadDefinitions {sourceName = NONE, text = expChain} UnitRegistry.default)
    end

  (* 6. 200,000-line registry flood & maxDefinitionLines *)
  fun bomb6RegistryLineFlood () : bool =
    let
      val strictReg = UnitRegistry.withLimits UnitLimits.strict UnitRegistry.default
      val r1 = expectUnit ("registry-200k-def-lines", [UnitError.LimitExceeded],
        fn () => UnitRegistry.loadDefinitions
          {sourceName = NONE, text = BombHarness.repeatStr ("x = m\n", 200000)}
          UnitRegistry.default)
      val r2 = expectUnit ("registry-strict-maxDefinitionLines", [UnitError.LimitExceeded],
        fn () => UnitRegistry.loadDefinitions
          {sourceName = NONE, text = BombHarness.repeatStr ("# c\n", 3000)}
          strictReg)
      val () = Runtime.collect ()
    in
      r1 andalso r2
    end

  (* 7. 1,000-variable Buckingham Pi matrix *)
  fun bomb7BuckinghamPi1000 () : bool =
    let
      val vars : DimAnalysis.var_spec list =
        List.tabulate (1000, fn i => {
          name = "v" ^ Int.toString i,
          dim = Dimension.fromExponents [
            (Dimension.Length, Rational.make (IntInf.fromInt ((i mod 7) - 3), 2)),
            (Dimension.Mass, Rational.make (IntInf.fromInt ((i mod 5) - 2), 3)),
            (Dimension.Time, Rational.make (IntInf.fromInt ((i mod 9) - 4), 5))
          ]
        })
    in
      expectUnit ("dim-analysis-1000-vars", [UnitError.LimitExceeded],
        fn () => DimAnalysis.buckinghamPi vars)
    end

  (* 8. UDUNITS-2 extreme year epoch bomb *)
  fun bomb8UdunitsExtremeYear () : bool =
    expectUnit ("udunits-year-999999999999", [UnitError.Overflow],
      fn () => Udunits.parseTimeRef {calendar = Udunits.CfProlepticGregorian}
                 "nanoseconds since 999999999999-01-01 00:00:00")
    andalso expectUnit ("udunits-parse-extreme-year", [UnitError.Overflow],
      fn () => Udunits.parse "seconds since 999999999999-01-01")

  (* 9. QuantityVec 100,000,000-element pre-allocation bomb *)
  fun bomb9QuantityVecAlloc () : bool =
    expectUnit ("quantity-vec-1e8-tabulate", [UnitError.LimitExceeded],
      fn () => QuantityVec.tabulate (100000000, fn i => Real.fromInt i, SiUnits.meter))
    andalso expectUnit ("quantity-vec-1e8-fill", [UnitError.LimitExceeded],
      fn () => QuantityVec.fill (100000000, 1.0, SiUnits.meter))

  (* 10. UncertainQuantity non-PSD / non-symmetric / oversized Cholesky bombs *)
  fun bomb10UncertainCholesky () : bool =
    let
      val nonSym = Vector.fromList [
        Vector.fromList [1.0, 0.5],
        Vector.fromList [0.0, 1.0]
      ]
      val negEig = Vector.fromList [
        Vector.fromList [1.0, 2.0],
        Vector.fromList [2.0, 1.0]
      ]
      val indef = Vector.fromList [
        Vector.fromList [0.0, 1.0],
        Vector.fromList [1.0, 0.0]
      ]
      val means2 = Vector.fromList [1.0, 2.0]
      val units2 = Vector.fromList [SiUnits.meter, SiUnits.meter]
      val tags2 = Vector.fromList [NONE, NONE]

      val nBig = 300
      val bigMeans = Vector.tabulate (nBig, fn _ => 1.0)
      val bigUnits = Vector.tabulate (nBig, fn _ => SiUnits.meter)
      val bigTags = Vector.tabulate (nBig, fn _ => NONE)
      val bigCov = Vector.tabulate (nBig, fn i =>
        Vector.tabulate (nBig, fn j => if i = j then 1.0 else 0.0))
    in
      expectUnit ("uncertain-non-symmetric", [UnitError.InvalidArgument],
        fn () => UncertainQuantity.fromCorrelated {
          means = means2, covMatrix = nonSym, units = units2, tags = tags2
        })
      andalso expectUnit ("uncertain-negative-eigenvalue", [UnitError.InvalidArgument],
        fn () => UncertainQuantity.fromCorrelated {
          means = means2, covMatrix = negEig, units = units2, tags = tags2
        })
      andalso expectUnit ("uncertain-indefinite", [UnitError.InvalidArgument],
        fn () => UncertainQuantity.fromCorrelated {
          means = means2, covMatrix = indef, units = units2, tags = tags2
        })
      andalso expectUnit ("uncertain-oversized-300", [UnitError.LimitExceeded],
        fn () => UncertainQuantity.fromCorrelated {
          means = bigMeans, covMatrix = bigCov, units = bigUnits, tags = bigTags
        })
    end

  (* 11a. 250,000-element QuantityVec conversion + sum/mean/norm2 inside 16 MiB heap *)
  fun throughput1QuantityVec250k () : bool =
    let
      val mph = Option.valOf (UnitRegistry.lookup (UnitRegistry.default, "mph"))
      val kmh = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      val mps = Unit.divOp (SiUnits.meter, SiUnits.second)
      val n = 250000
      val vKmh =
        let
          val vMps = QuantityVec.tabulate (n, fn i => Real.fromInt (i mod 100) * 0.25 + 1.0, mps)
          val vMph = QuantityVec.convert (vMps, mph)
        in
          QuantityVec.convert (vMph, kmh)
        end
      val s = QuantityVec.sum vKmh
      val m = QuantityVec.mean vKmh
      val n2 = QuantityVec.norm2 vKmh
      val () = Runtime.collect ()
      (* Mean of 1.0 + 0.25*(0..99) m/s = (1.0 + 0.25*49.5) m/s = 13.375 m/s = 48.15 km/h *)
      val meanVal = Quantity.value m
      val sumVal = Quantity.value s
      val normVal = Quantity.value n2
    in
      QuantityVec.length vKmh = n
      andalso Real.abs (meanVal - 48.15) < 1.0e~9
      andalso Real.abs (sumVal - 48.15 * Real.fromInt n) < 1.0e~4
      andalso Real.isFinite normVal andalso normVal > 0.0
    end

  (* 11b. Sequential parse + convert + format of 10,000 UCUM & UDUNITS-2 expressions *)
  fun throughput2Standards10k () : bool =
    let
      val ucumCodes = Vector.fromList ["mg/dL", "kg.m/s2", "Cel", "dB[W]", "10*3/{RBC}"]
      val udSpecs = Vector.fromList ["m s-1", "kg m2 s-2", "degree_Celsius", "0.1 lg(re 1 mW)", "km/h"]
      fun loop (i, acc) =
        if i >= 10000 then acc
        else
          let
            val idx = i mod 5
            val uc = Vector.sub (ucumCodes, idx)
            val ud = Vector.sub (udSpecs, idx)
            val pUc = Ucum.parse uc
            val sUc = Ucum.format {mode = Ucum.CaseSensitive} (#unit pUc)
            val cUc =
              if idx = 0 then Ucum.convert {value = 100.0, fromCode = uc, toCode = "g/L"}
              else if idx = 2 then Ucum.convert {value = 25.0, fromCode = uc, toCode = "[degF]"}
              else 1.0
            val uUd = Udunits.parseUnit ud
            val sUd = Udunits.format uUd
            val cUd =
              if idx = 0 then Udunits.convert {value = 10.0, fromSpec = ud, toSpec = "km/h"}
              else if idx = 2 then Udunits.convert {value = 25.0, fromSpec = ud, toSpec = "degree_Fahrenheit"}
              else 1.0
          in
            loop (i + 1, acc + cUc + cUd + Real.fromInt (String.size sUc + String.size sUd))
          end
      val total = loop (0, 0.0)
      val () = Runtime.collect ()
    in
      Real.isFinite total andalso total > 0.0
    end

  (* 11c. Simultaneous CODATA 2022 + UCUM v2.1 + UDUNITS-2 tables inside 16 MiB heap *)
  fun throughput3SimultaneousTables () : bool =
    let
      val entries = PhysConst.all ()
      val cnt = PhysConst.count ()
      val specIds = Ucum.specialUnitIds ()
      val reg = UnitRegistry.default
      val tr = Udunits.parseTimeRef {calendar = Udunits.CfStandard} "days since 1970-01-01 00:00:00 UTC"
      val inst = Udunits.offsetToInstant (tr, 365.0)
      val offBack = Udunits.instantToOffset (tr, inst)
      val diffR = UncertainQuantity.sub (
        PhysConst.gasConstantR,
        UncertainQuantity.mul (PhysConst.nA, PhysConst.kB))
      val () = Runtime.collect ()
    in
      cnt >= 354
      andalso List.length entries = cnt
      andalso List.length specIds = 21
      andalso UnitRegistry.unitCount reg > 50
      andalso Real.abs (offBack - 365.0) < 1.0e~9
      andalso Real.abs (UncertainQuantity.value diffR) < 1.0e~15
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "units-bomb-bound",
      checks = [
        ("exponent-explosion", bomb1ExponentExplosion),
        ("deep-parenthesis-nesting", bomb2DeepParens),
        ("token-term-flood", bomb3TokenTermFlood),
        ("ucum-annotation-bracket-bombs", bomb4UcumAnnAndBracket),
        ("registry-cycle-and-exp-chain", bomb5RegistryCycleAndChain),
        ("registry-200k-line-flood", bomb6RegistryLineFlood),
        ("buckingham-pi-1000-vars", bomb7BuckinghamPi1000),
        ("udunits-extreme-year", bomb8UdunitsExtremeYear),
        ("quantity-vec-1e8-alloc", bomb9QuantityVecAlloc),
        ("uncertain-cholesky-bombs", bomb10UncertainCholesky),
        ("throughput-250k-vec-16mib", throughput1QuantityVec250k),
        ("throughput-10k-standards-16mib", throughput2Standards10k),
        ("throughput-simultaneous-tables-16mib", throughput3SimultaneousTables)
      ]
    }
end

val () = UnitsBombBound.main ()
