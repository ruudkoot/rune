(* libraries: test/unit units/relation units collections pretty relation *)
(* Unit tests for W5c (`lib/units/relation`): `UnitRel` unit-tagged columnar
   DataFrames, schema management, null-preserving conversions and derived
   arithmetic, unit-aligned joins, reductions, CF/UDUNITS metadata, and
   `Pretty` rendering. *)
structure UnitsRelationTests =
struct
  val check = Expect.that

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun testSchemaManagement () =
    let
      val s0 = UnitRel.emptySchema
      val s1 = UnitRel.bindUnit ("zeta", SiUnits.second, s0)
      val s2 = UnitRel.bindUnit ("alpha", SiUnits.meter, s1)
      val s3 = UnitRel.bindUnit ("mid", SiUnits.kilogram, s2)
      val bindings = UnitRel.schemaBindings s3
      val s4 = UnitRel.bindUnit ("alpha", SiUnits.foot, s3)
      val s5 = UnitRel.unbindUnit ("mid", s4)
      val s6 = UnitRel.unbindUnit ("nonexistent", s5)
    in
      check ("emptySchema has 0 bindings",
        List.null (UnitRel.schemaBindings s0));
      check ("schemaBindings returns deterministic lexicographical order",
        List.map #1 bindings = ["alpha", "mid", "zeta"]);
      check ("lookupUnit finds bound units",
        (case UnitRel.lookupUnit (s3, "alpha") of
          SOME u => Unit.sameUnit (u, SiUnits.meter)
        | NONE => false)
        andalso not (Option.isSome (UnitRel.lookupUnit (s3, "missing"))));
      check ("bindUnit overwrites existing column binding",
        case UnitRel.lookupUnit (s4, "alpha") of
          SOME u => Unit.sameUnit (u, SiUnits.foot)
        | NONE => false);
      check ("unbindUnit removes column and is no-op on absent column",
        not (Option.isSome (UnitRel.lookupUnit (s5, "mid")))
        andalso List.length (UnitRel.schemaBindings s6) = 2)
    end

  fun testAttachAndQuantityVec () =
    let
      val idCol = RelCol.int "id"
      val distCol = RelCol.real "dist"
      val optCol = RelCol.real "opt_mass"
      val r = Rel.fromColumns [
        RelCol.fromList idCol [1, 2, 3],
        RelCol.fromRealVector distCol (RealVector.fromList [1.5, 2.5, 4.0]),
        RelCol.fromOptList optCol [SOME 10.0, NONE, SOME 30.0]
      ]
      val sch = UnitRel.bindUnit ("dist", SiUnits.kilometer,
        UnitRel.bindUnit ("opt_mass", SiUnits.kilogram, UnitRel.emptySchema))
      val ur = UnitRel.attach (r, sch)
      val qv = UnitRel.toQuantityVec (ur, distCol)
      val qOpts = UnitRel.toQuantities (ur, optCol)

      val qv2 = QuantityVec.fromList ([100.0, 200.0], SiUnits.centimeter)
      val ur2 = UnitRel.fromQuantityVec (distCol, qv2)
      val qv2Back = UnitRel.toQuantityVec (ur2, distCol)

      val badSch = UnitRel.bindUnit ("missing_col", SiUnits.meter, sch)
    in
      check ("attach preserves Rel.t nrows and schema",
        Rel.nrows (UnitRel.rel ur) = 3
        andalso List.length (UnitRel.schemaBindings (UnitRel.schema ur)) = 2);
      check ("toQuantityVec extracts exact values and unit",
        QuantityVec.length qv = 3
        andalso Unit.sameUnit (QuantityVec.unit qv, SiUnits.kilometer)
        andalso approx (Quantity.value (QuantityVec.sub (qv, 1)), 2.5, 1e~12));
      check ("toQuantities preserves NONE nulls",
        Vector.length qOpts = 3
        andalso (case Vector.sub (qOpts, 0) of SOME q => approx (Quantity.value q, 10.0, 1e~12) | NONE => false)
        andalso not (Option.isSome (Vector.sub (qOpts, 1)))
        andalso (case Vector.sub (qOpts, 2) of SOME q => Unit.sameUnit (Quantity.unit q, SiUnits.kilogram) | NONE => false));
      check ("fromQuantityVec round-trips cleanly",
        Unit.sameUnit (QuantityVec.unit qv2Back, SiUnits.centimeter)
        andalso approx (Quantity.value (QuantityVec.sub (qv2Back, 0)), 100.0, 1e~12)
        andalso approx (Quantity.value (QuantityVec.sub (qv2Back, 1)), 200.0, 1e~12));
      Expect.raises ("attach missing column raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.attach (r, badSch)));
      Expect.raises ("toQuantityVec rejects null-containing column",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.toQuantityVec (ur, optCol)));
      Expect.raises ("toQuantityVec rejects unbound column",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.toQuantityVec (ur, RelCol.real "unbound")));
      Expect.raises ("toQuantityVec rejects non-real column",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.toQuantityVec (ur, RelCol.real "id")))
    end

  fun testConversionsAndContexts () =
    let
      val tempCol = RelCol.real "temp"
      val waveCol = RelCol.real "lambda"
      val r = Rel.fromColumns [
        RelCol.fromOptList tempCol [SOME 0.0, NONE, SOME 100.0]
      ]
      val urC = UnitRel.attach (r, UnitRel.bindUnit ("temp", SiUnits.degC, UnitRel.emptySchema))
      val urF = UnitRel.convertCol (urC, tempCol, SiUnits.degF)
      val urK = UnitRel.convertCol (urF, tempCol, SiUnits.kelvin)
      val fVals = Rel.getColOpt tempCol (UnitRel.rel urF)
      val kVals = Rel.getColOpt tempCol (UnitRel.rel urK)

      val urSpec = UnitRel.fromQuantityVec (waveCol, QuantityVec.fromList ([500.0], SiUnits.nanometer))
      val policySpec = UnitConvert.withContext (UnitRegistry.spectroscopy ())
      val freqUnit = Unit.withPrefix (Option.valOf (Unit.lookupPrefix "T"), SiUnits.hertz)
      val urFreq = UnitRel.convertColWith policySpec (urSpec, waveCol, freqUnit)
      val freqQv = UnitRel.toQuantityVec (urFreq, waveCol)
      val cOver500nmTHz = 299792458.0 / 500.0e~9 / 1.0e12
    in
      check ("degC -> degF converts 0 -> 32, NONE -> NONE, 100 -> 212",
        (case Vector.sub (fVals, 0) of SOME x => approx (x, 32.0, 1e~9) | NONE => false)
        andalso not (Option.isSome (Vector.sub (fVals, 1)))
        andalso (case Vector.sub (fVals, 2) of SOME x => approx (x, 212.0, 1e~9) | NONE => false)
        andalso (case UnitRel.lookupUnit (UnitRel.schema urF, "temp") of
                  SOME u => Unit.sameUnit (u, SiUnits.degF)
                | NONE => false));
      check ("degF -> K converts 32 -> 273.15, 212 -> 373.15",
        (case Vector.sub (kVals, 0) of SOME x => approx (x, 273.15, 1e~9) | NONE => false)
        andalso not (Option.isSome (Vector.sub (kVals, 1)))
        andalso (case Vector.sub (kVals, 2) of SOME x => approx (x, 373.15, 1e~9) | NONE => false));
      check ("convertColWith spectroscopy converts 500 nm -> THz",
        approx (Quantity.value (QuantityVec.sub (freqQv, 0)), cOver500nmTHz, 1e~6));
      Expect.raises ("convertCol incompatible dimension raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitRel.convertCol (urC, tempCol, SiUnits.meter)));
      Expect.raises ("toQuantityVec rejects affine degC column",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.toQuantityVec (urC, tempCol)));
      Expect.raises ("toQuantities rejects affine degC column",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.toQuantities (urC, tempCol)))
    end

  fun testDerivedArithmetic () =
    let
      val d1Col = RelCol.real "d1"
      val d2Col = RelCol.real "d2"
      val tCol = RelCol.real "dt"
      val sumCol = RelCol.real "sum_d"
      val diffCol = RelCol.real "diff_d"
      val areaCol = RelCol.real "area"
      val speedCol = RelCol.real "speed"

      val r = Rel.fromColumns [
        RelCol.fromOptList d1Col [SOME 2.0, NONE, SOME 5.0, SOME 10.0],
        RelCol.fromOptList d2Col [SOME 50.0, SOME 100.0, NONE, SOME 250.0],
        RelCol.fromOptList tCol [SOME 2.0, SOME 1.0, SOME 4.0, SOME 5.0]
      ]
      val sch =
        UnitRel.bindUnit ("d1", SiUnits.meter,
          UnitRel.bindUnit ("d2", SiUnits.centimeter,
            UnitRel.bindUnit ("dt", SiUnits.second, UnitRel.emptySchema)))
      val ur0 = UnitRel.attach (r, sch)
      val ur1 = UnitRel.deriveAdd {ur = ur0, left = d1Col, right = d2Col, dst = sumCol}
      val ur2 = UnitRel.deriveSub {ur = ur1, left = d1Col, right = d2Col, dst = diffCol}
      val ur3 = UnitRel.deriveMul {ur = ur2, left = d1Col, right = d2Col, dst = areaCol}
      val ur4 = UnitRel.deriveDiv {ur = ur3, left = d1Col, right = tCol, dst = speedCol}

      val sumQs = UnitRel.toQuantities (ur4, sumCol)
      val diffQs = UnitRel.toQuantities (ur4, diffCol)
      val areaQs = UnitRel.toQuantities (ur4, areaCol)
      val speedQs = UnitRel.toQuantities (ur4, speedCol)

      val zeroR = Rel.fromColumns [
        RelCol.fromList d1Col [1.0],
        RelCol.fromList tCol [0.0]
      ]
      val urZero = UnitRel.attach (zeroR,
        UnitRel.bindUnit ("d1", SiUnits.meter,
          UnitRel.bindUnit ("dt", SiUnits.second, UnitRel.emptySchema)))

      val kindR = Rel.fromColumns [
        RelCol.fromList (RelCol.real "e") [10.0],
        RelCol.fromList (RelCol.real "tau") [5.0]
      ]
      val urKind = UnitRel.attach (kindR,
        UnitRel.bindUnit ("e", SiUnits.joule,
          UnitRel.bindUnit ("tau", SiUnits.newtonMeter, UnitRel.emptySchema)))
    in
      check ("deriveAdd converts cm -> m and propagates nulls",
        (case Vector.sub (sumQs, 0) of SOME q => approx (Quantity.value q, 2.5, 1e~12) andalso Unit.sameUnit (Quantity.unit q, SiUnits.meter) | NONE => false)
        andalso not (Option.isSome (Vector.sub (sumQs, 1)))
        andalso not (Option.isSome (Vector.sub (sumQs, 2)))
        andalso (case Vector.sub (sumQs, 3) of SOME q => approx (Quantity.value q, 12.5, 1e~12) | NONE => false));
      check ("deriveSub converts cm -> m and propagates nulls",
        (case Vector.sub (diffQs, 0) of SOME q => approx (Quantity.value q, 1.5, 1e~12) | NONE => false)
        andalso not (Option.isSome (Vector.sub (diffQs, 1)))
        andalso not (Option.isSome (Vector.sub (diffQs, 2)))
        andalso (case Vector.sub (diffQs, 3) of SOME q => approx (Quantity.value q, 7.5, 1e~12) | NONE => false));
      check ("deriveMul computes product unit m*cm and converts to m^2",
        (case Vector.sub (areaQs, 0) of
          SOME q => approx (Quantity.value (Quantity.to (q, Unit.pow (SiUnits.meter, 2))), 1.0, 1e~12)
        | NONE => false)
        andalso not (Option.isSome (Vector.sub (areaQs, 1))));
      check ("deriveDiv computes quotient unit m/s",
        (case Vector.sub (speedQs, 0) of
          SOME q => approx (Quantity.value q, 1.0, 1e~12)
                    andalso Unit.sameUnit (Quantity.unit q, Unit.divOp (SiUnits.meter, SiUnits.second))
        | NONE => false)
        andalso (case Vector.sub (speedQs, 3) of
          SOME q => approx (Quantity.value q, 2.0, 1e~12)
        | NONE => false));
      Expect.raises ("deriveDiv by zero raises Overflow",
        isUnitErr UnitError.Overflow,
        fn () => ignore (UnitRel.deriveDiv {ur = urZero, left = d1Col, right = tCol, dst = speedCol}));
      Expect.raises ("deriveAdd Energy + Torque raises KindMismatch",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitRel.deriveAdd {
          ur = urKind, left = RelCol.real "e", right = RelCol.real "tau", dst = RelCol.real "out"
        }));
      Expect.raises ("deriveAdd m + s raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitRel.deriveAdd {ur = ur0, left = d1Col, right = tCol, dst = sumCol}))
    end

  fun testAlignJoinAndReductions () =
    let
      val lenMCol = RelCol.real "length"
      val lenFtCol = RelCol.real "len_ft"
      val massCol = RelCol.real "mass"
      val forceCol = RelCol.real "force"
      val labelCol = RelCol.string "label"

      (* Left relation: lengths in meters *)
      val rLeft = Rel.fromColumns [
        RelCol.fromList lenMCol [0.3048, 1.0, 2.0],
        RelCol.fromList massCol [5.0, 10.0, 15.0]
      ]
      val urLeft = UnitRel.attach (rLeft,
        UnitRel.bindUnit ("length", SiUnits.meter,
          UnitRel.bindUnit ("mass", SiUnits.kilogram, UnitRel.emptySchema)))

      (* Right relation with SAME key name in feet *)
      val rRightSame = Rel.fromColumns [
        RelCol.fromList lenMCol [1.0, 3.280839895013123, 10.0],
        RelCol.fromList forceCol [100.0, 200.0, 300.0]
      ]
      val urRightSame = UnitRel.attach (rRightSame,
        UnitRel.bindUnit ("length", SiUnits.foot,
          UnitRel.bindUnit ("force", SiUnits.newton, UnitRel.emptySchema)))

      (* Join m against ft on shared column "length" (1.0 ft = 0.3048 m exact!) *)
      val joinedSame = UnitRel.alignJoin {
        left = urLeft,
        right = urRightSame,
        leftKey = lenMCol,
        rightKey = lenMCol
      }
      val joinedLenQv = UnitRel.toQuantityVec (joinedSame, lenMCol)
      val joinedForceQv = UnitRel.toQuantityVec (joinedSame, forceCol)

      (* Right relation with DIFFERENT key name in cm *)
      val rRightDiff = Rel.fromColumns [
        RelCol.fromList lenFtCol [200.0, 100.0],
        RelCol.fromList labelCol ["two_m", "one_m"]
      ]
      val urRightDiff = UnitRel.attach (rRightDiff,
        UnitRel.bindUnit ("len_ft", SiUnits.centimeter, UnitRel.emptySchema))

      val joinedDiff = UnitRel.alignJoin {
        left = urLeft,
        right = urRightDiff,
        leftKey = lenMCol,
        rightKey = lenFtCol
      }

      (* Conflicting non-key column *)
      val rConflict = Rel.fromColumns [
        RelCol.fromList lenFtCol [100.0],
        RelCol.fromList massCol [99.0]
      ]
      val urConflict = UnitRel.attach (rConflict,
        UnitRel.bindUnit ("len_ft", SiUnits.centimeter,
          UnitRel.bindUnit ("mass", SiUnits.gram, UnitRel.emptySchema)))

      (* Time key in seconds vs length key in meters *)
      val rTime = Rel.fromColumns [
        RelCol.fromList (RelCol.real "t") [1.0]
      ]
      val urTime = UnitRel.attach (rTime,
        UnitRel.bindUnit ("t", SiUnits.second, UnitRel.emptySchema))

      (* Reductions with nulls *)
      val valCol = RelCol.real "v"
      val rNulls = Rel.fromColumns [
        RelCol.fromOptList valCol [SOME 10.0, NONE, SOME 20.0, SOME 30.0]
      ]
      val urNulls = UnitRel.attach (rNulls,
        UnitRel.bindUnit ("v", SiUnits.meter, UnitRel.emptySchema))
      val rAllNull = Rel.fromColumns [
        RelCol.fromOptList valCol [NONE, NONE]
      ]
      val urAllNull = UnitRel.attach (rAllNull,
        UnitRel.bindUnit ("v", SiUnits.meter, UnitRel.emptySchema))
    in
      check ("alignJoin (m vs ft on same key) matches 0.3048 m = 1.0 ft",
        Rel.nrows (UnitRel.rel joinedSame) = 1
        andalso Unit.sameUnit (QuantityVec.unit joinedLenQv, SiUnits.meter)
        andalso approx (Quantity.value (QuantityVec.sub (joinedLenQv, 0)), 0.3048, 1e~12)
        andalso approx (Quantity.value (QuantityVec.sub (joinedForceQv, 0)), 100.0, 1e~12)
        andalso (case UnitRel.lookupUnit (UnitRel.schema joinedSame, "force") of
                  SOME u => Unit.sameUnit (u, SiUnits.newton)
                | NONE => false)
        andalso (case UnitRel.lookupUnit (UnitRel.schema joinedSame, "mass") of
                  SOME u => Unit.sameUnit (u, SiUnits.kilogram)
                | NONE => false));
      check ("alignJoin (m vs cm on distinct keys) matches 1.0 m = 100 cm and 2.0 m = 200 cm",
        Rel.nrows (UnitRel.rel joinedDiff) = 2
        andalso (case UnitRel.lookupUnit (UnitRel.schema joinedDiff, "len_ft") of
                  SOME u => Unit.sameUnit (u, SiUnits.meter)
                | NONE => false));
      Expect.raises ("alignJoin rejects conflicting non-key column",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.alignJoin {
          left = urLeft, right = urConflict, leftKey = lenMCol, rightKey = lenFtCol
        }));
      Expect.raises ("alignJoin rejects incompatible key dimensions",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitRel.alignJoin {
          left = urLeft, right = urTime, leftKey = lenMCol, rightKey = RelCol.real "t"
        }));
      check ("sumCol skips nulls and preserves unit",
        let val q = UnitRel.sumCol (urNulls, valCol)
        in approx (Quantity.value q, 60.0, 1e~12) andalso Unit.sameUnit (Quantity.unit q, SiUnits.meter) end);
      check ("meanCol divides by non-null count",
        let val q = UnitRel.meanCol (urNulls, valCol)
        in approx (Quantity.value q, 20.0, 1e~12) andalso Unit.sameUnit (Quantity.unit q, SiUnits.meter) end);
      Expect.raises ("sumCol on all-null column raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.sumCol (urAllNull, valCol)));
      Expect.raises ("meanCol on all-null column raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.meanCol (urAllNull, valCol)))
    end

  fun testUdunitsMetaAndPretty () =
    let
      val metaIn = [
        ("temp", "degC"),
        ("vel", "m s-1"),
        ("time", "seconds since 1970-01-01 00:00:00 UTC")
      ]
      val sch = UnitRel.fromUdunitsMeta metaIn
      val metaOut = UnitRel.toUdunitsMeta sch
      val schRoundTrip = UnitRel.fromUdunitsMeta metaOut

      val stationCol = RelCol.string "station"
      val tempCol = RelCol.real "temp"
      val velCol = RelCol.real "vel"
      val r = Rel.fromColumns [
        RelCol.fromList stationCol ["A", "B", "C"],
        RelCol.fromOptList tempCol [SOME 20.5, NONE, SOME ~5.0],
        RelCol.fromList velCol [1.25, 2.5, 3.75]
      ]
      val ur = UnitRel.attach (r,
        UnitRel.unbindUnit ("time", sch))
      val doc2 = UnitRel.pretty {maxRows = 2, fmtConfig = UnitFormat.defaultConfig} ur
      val rendered2 = Pretty.render 120 doc2
      val doc0 = UnitRel.pretty {maxRows = 0, fmtConfig = UnitFormat.defaultConfig} ur
      val rendered0 = Pretty.render 120 doc0
      val emptyUr = UnitRel.attach (Rel.empty [], UnitRel.emptySchema)
      val renderedEmpty = Pretty.render 80
        (UnitRel.pretty {maxRows = 5, fmtConfig = UnitFormat.defaultConfig} emptyUr)
    in
      check ("fromUdunitsMeta parses degC, m s-1, and CF epoch time",
        (case UnitRel.lookupUnit (sch, "temp") of
          SOME u => Unit.isAffine u andalso Unit.isCompatible (u, SiUnits.degC)
        | NONE => false)
        andalso (case UnitRel.lookupUnit (sch, "vel") of
                  SOME u => Unit.isCompatible (u, Unit.divOp (SiUnits.meter, SiUnits.second))
                | NONE => false)
        andalso (case UnitRel.lookupUnit (sch, "time") of
                  SOME u => Unit.isCompatible (u, SiUnits.second)
                | NONE => false));
      check ("toUdunitsMeta produces sorted metadata and round-trips",
        List.map #1 metaOut = ["temp", "time", "vel"]
        andalso (case (UnitRel.lookupUnit (sch, "vel"), UnitRel.lookupUnit (schRoundTrip, "vel")) of
                  (SOME u1, SOME u2) => Unit.sameMagnitude (u1, u2)
                | _ => false));
      check ("pretty renders unit-annotated headers, NULL, negative real, and truncation",
        String.isSubstring "station" rendered2
        andalso String.isSubstring "temp (degC)" rendered2
        andalso String.isSubstring "vel (m/s)" rendered2
        andalso String.isSubstring "NULL" rendered2
        andalso String.isSubstring "... (1 more rows)" rendered2);
      check ("pretty with maxRows=0 renders header and truncation",
        String.isSubstring "temp (degC)" rendered0
        andalso String.isSubstring "... (3 more rows)" rendered0);
      check ("pretty on 0-column relation renders empty notice",
        renderedEmpty = "(empty relation)");
      Expect.raises ("fromUdunitsMeta rejects invalid UDUNITS spec",
        isUnitErr UnitError.UnknownUnit,
        fn () => ignore (UnitRel.fromUdunitsMeta [("bad", "not_a_real_unit_xyz")]));
      Expect.raises ("pretty rejects negative maxRows",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitRel.pretty {maxRows = ~1, fmtConfig = UnitFormat.defaultConfig} ur))
    end

  fun testAuditRegressions () =
    let
      val lenCol = RelCol.real "len"
      val tagCol = RelCol.string "tag"
      val outCol = RelCol.real "out"

      (* Regression 1: exact 1/N division preserves 35 cm = 0.35 m & 9 mm = 0.009 m for alignJoin *)
      val rL = Rel.fromColumns [
        RelCol.fromList lenCol [0.35, 0.009]
      ]
      val urL = UnitRel.attach (rL, UnitRel.bindUnit ("len", SiUnits.meter, UnitRel.emptySchema))
      val rCm = Rel.fromColumns [
        RelCol.fromList lenCol [35.0],
        RelCol.fromList tagCol ["exact_35cm"]
      ]
      val urCm = UnitRel.attach (rCm, UnitRel.bindUnit ("len", SiUnits.centimeter, UnitRel.emptySchema))
      val jCm = UnitRel.alignJoin {left = urL, right = urCm, leftKey = lenCol, rightKey = lenCol}
      val rMm = Rel.fromColumns [
        RelCol.fromList lenCol [9.0],
        RelCol.fromList tagCol ["exact_9mm"]
      ]
      val urMm = UnitRel.attach (rMm, UnitRel.bindUnit ("len", SiUnits.millimeter, UnitRel.emptySchema))
      val jMm = UnitRel.alignJoin {left = urL, right = urMm, leftKey = lenCol, rightKey = lenCol}

      (* Regression 2: meanCol scaled fallback handles [1e308, 1e308] without spurious Overflow,
         while still rejecting NaN/Inf with Overflow *)
      val bigCol = RelCol.real "big"
      val urBig = UnitRel.attach (
        Rel.fromColumns [RelCol.fromOptList bigCol [SOME 1.0e308, NONE, SOME 1.0e308]],
        UnitRel.bindUnit ("big", SiUnits.meter, UnitRel.emptySchema))
      val meanBig = UnitRel.meanCol (urBig, bigCol)

      val nanCol = RelCol.real "nan_c"
      val urNan = UnitRel.attach (
        Rel.fromColumns [RelCol.fromList nanCol [1.0, 0.0 / 0.0]],
        UnitRel.bindUnit ("nan_c", SiUnits.meter, UnitRel.emptySchema))
      val urInf = UnitRel.attach (
        Rel.fromColumns [RelCol.fromList nanCol [1.0, 1.0 / 0.0]],
        UnitRel.bindUnit ("nan_c", SiUnits.meter, UnitRel.emptySchema))

      (* Regression 3: affine degC / log dBm forbidden in deriveAdd/Sub/Mul/Div and sumCol/meanCol *)
      val tCol = RelCol.real "t"
      val urDegC = UnitRel.attach (
        Rel.fromColumns [RelCol.fromList tCol [20.0, 25.0]],
        UnitRel.bindUnit ("t", SiUnits.degC, UnitRel.emptySchema))
      val urDbm = UnitRel.attach (
        Rel.fromColumns [RelCol.fromList tCol [10.0, 20.0]],
        UnitRel.bindUnit ("t", SiUnits.dBm, UnitRel.emptySchema))

      (* Regression 4: 0-row relation deriveAdd preserves schema *)
      val urEmpty = UnitRel.attach (
        Rel.fromColumns [RelCol.fromList lenCol [], RelCol.fromList bigCol []],
        UnitRel.bindUnit ("len", SiUnits.meter,
          UnitRel.bindUnit ("big", SiUnits.centimeter, UnitRel.emptySchema)))
      val urEmptySum = UnitRel.deriveAdd {ur = urEmpty, left = lenCol, right = bigCol, dst = outCol}
    in
      check ("alignJoin matches exact 35.0 cm = 0.35 m and 9.0 mm = 0.009 m",
        Rel.nrows (UnitRel.rel jCm) = 1
        andalso Rel.nrows (UnitRel.rel jMm) = 1);
      check ("meanCol handles [1e308, NONE, 1e308] without overflow",
        approx (Quantity.value meanBig, 1.0e308, 1.0e296)
        andalso Unit.sameUnit (Quantity.unit meanBig, SiUnits.meter));
      check ("deriveAdd on 0-row relation preserves schema",
        Rel.nrows (UnitRel.rel urEmptySum) = 0
        andalso (case UnitRel.lookupUnit (UnitRel.schema urEmptySum, "out") of
                  SOME u => Unit.sameUnit (u, SiUnits.meter)
                | NONE => false));
      Expect.raises ("meanCol rejects NaN with Overflow",
        isUnitErr UnitError.Overflow,
        fn () => ignore (UnitRel.meanCol (urNan, nanCol)));
      Expect.raises ("meanCol rejects Inf with Overflow",
        isUnitErr UnitError.Overflow,
        fn () => ignore (UnitRel.meanCol (urInf, nanCol)));
      Expect.raises ("convertCol identity rejects NaN with Overflow",
        isUnitErr UnitError.Overflow,
        fn () => ignore (UnitRel.convertCol (urNan, nanCol, SiUnits.meter)));
      Expect.raises ("deriveAdd rejects affine degC",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.deriveAdd {ur = urDegC, left = tCol, right = tCol, dst = outCol}));
      Expect.raises ("deriveSub rejects affine degC",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.deriveSub {ur = urDegC, left = tCol, right = tCol, dst = outCol}));
      Expect.raises ("deriveMul rejects affine degC",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.deriveMul {ur = urDegC, left = tCol, right = tCol, dst = outCol}));
      Expect.raises ("deriveDiv rejects log dBm",
        isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitRel.deriveDiv {ur = urDbm, left = tCol, right = tCol, dst = outCol}));
      Expect.raises ("sumCol rejects affine degC",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.sumCol (urDegC, tCol)));
      Expect.raises ("meanCol rejects affine degC",
        isUnitErr UnitError.AffineScaleError,
        fn () => ignore (UnitRel.meanCol (urDegC, tCol)))
    end

  val suite = Test.describe "units/relation" [
    Test.it "schema management" testSchemaManagement,
    Test.it "attach, fromQuantityVec, toQuantityVec, toQuantities" testAttachAndQuantityVec,
    Test.it "convertCol & convertColWith (affine + context)" testConversionsAndContexts,
    Test.it "deriveAdd, deriveSub, deriveMul, deriveDiv" testDerivedArithmetic,
    Test.it "alignJoin, sumCol & meanCol" testAlignJoinAndReductions,
    Test.it "fromUdunitsMeta, toUdunitsMeta & pretty" testUdunitsMetaAndPretty,
    Test.it "audit regressions (exact 1/N, meanCol overflow, NaN, affine/log)" testAuditRegressions
  ]
end

structure UnitsRelationTestsMain =
  Main (struct val name = "units/relation" val tests = UnitsRelationTests.suite end)
val () = UnitsRelationTestsMain.main ()
