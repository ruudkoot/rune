(* libraries: test/unit collections tensor math/float stats/core relation ml ml/relation *)
(* Unit tests for MlRel: feature extraction (zero-copy KReal fast path and
   nullable fallbacks), supervised dataset extraction, RelColumnTransformer,
   attachment helpers, and end-to-end GBDT + TreeSHAP tabular integration. *)
structure MlRelTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  val nan = 0.0 / 0.0
  val posInf = 1.0 / 0.0

  fun testFeatureMatrix () =
    let
      val cReal = RelCol.real "f_real"
      val cRealNull = RelCol.real "f_real_null"
      val cInt = RelCol.int "f_int"
      val cIntNull = RelCol.int "f_int_null"
      val cI64 = RelCol.int64 "f_i64"
      val cI64Null = RelCol.int64 "f_i64_null"
      val cBool = RelCol.bool "f_bool"
      val cBoolNull = RelCol.bool "f_bool_null"
      val cStr = RelCol.string "f_str"

      val rawRv = RealVector.fromList [1.5, 2.5, 3.5, 4.5]
      val rel = Rel.fromColumns [
        RelCol.fromRealVector cReal rawRv,
        RelCol.fromOptList cRealNull [SOME 10.0, NONE, SOME 30.0, SOME 40.0],
        RelCol.fromList cInt [1, ~2, 3, 4],
        RelCol.fromOptList cIntNull [NONE, SOME 20, SOME 30, NONE],
        RelCol.fromList cI64 [Int64.fromInt 100, Int64.fromInt 200, Int64.fromInt ~300, Int64.fromInt 400],
        RelCol.fromOptList cI64Null [SOME (Int64.fromInt 5), SOME (Int64.fromInt 6), NONE, SOME (Int64.fromInt 8)],
        RelCol.fromList cBool [true, false, true, false],
        RelCol.fromOptList cBoolNull [SOME false, NONE, SOME true, SOME true],
        RelCol.fromList cStr ["a", "b", "c", "d"]
      ]

      (* Single non-null KReal fast path *)
      val xFast = MlRel.toFeatureMatrix ["f_real"] rel
      (* Nullable KReal alone: must NOT raise RelCol.NullValue *)
      val xRealNull = MlRel.toFeatureMatrix ["f_real_null"] rel
      (* All numeric/bool columns combined *)
      val xAll = MlRel.toFeatureMatrix
        ["f_real", "f_real_null", "f_int", "f_int_null", "f_i64", "f_i64_null", "f_bool", "f_bool_null"]
        rel
      (* Lazy plan input *)
      val xLazy = MlRel.toFeatureMatrix ["f_real", "f_int"] (Rel.limit 2 rel)
      val emptyRel = Rel.empty [RelCol.any cReal]
    in
      check ("single non-null KReal fast path",
        Tensor.shape xFast = [4, 1]
        andalso approx (1.0e~12, Tensor.get (xFast, [0, 0]), 1.5)
        andalso approx (1.0e~12, Tensor.get (xFast, [3, 0]), 4.5));
      check ("nullable KReal maps NONE to NaN without NullValue",
        Tensor.shape xRealNull = [4, 1]
        andalso approx (1.0e~12, Tensor.get (xRealNull, [0, 0]), 10.0)
        andalso Real.isNan (Tensor.get (xRealNull, [1, 0]))
        andalso approx (1.0e~12, Tensor.get (xRealNull, [2, 0]), 30.0));
      check ("multi-column numeric/bool extraction and NONE -> NaN",
        Tensor.shape xAll = [4, 8]
        andalso Real.isNan (Tensor.get (xAll, [1, 1]))
        andalso approx (1.0e~12, Tensor.get (xAll, [1, 2]), ~2.0)
        andalso Real.isNan (Tensor.get (xAll, [0, 3]))
        andalso approx (1.0e~12, Tensor.get (xAll, [2, 4]), ~300.0)
        andalso Real.isNan (Tensor.get (xAll, [2, 5]))
        andalso approx (1.0e~12, Tensor.get (xAll, [0, 6]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xAll, [1, 6]), 0.0)
        andalso Real.isNan (Tensor.get (xAll, [1, 7]))
        andalso approx (1.0e~12, Tensor.get (xAll, [2, 7]), 1.0));
      check ("lazy Rel.limit extraction",
        Tensor.shape xLazy = [2, 2]
        andalso approx (1.0e~12, Tensor.get (xLazy, [1, 0]), 2.5)
        andalso approx (1.0e~12, Tensor.get (xLazy, [1, 1]), ~2.0));
      Expect.raises ("rejects KString column", isMlErr MlError.InvalidInput,
        fn () => MlRel.toFeatureMatrix ["f_real", "f_str"] rel);
      Expect.raises ("rejects missing column", isMlErr MlError.InvalidInput,
        fn () => MlRel.toFeatureMatrix ["missing"] rel);
      Expect.raises ("rejects empty feature list", isMlErr MlError.EmptyData,
        fn () => MlRel.toFeatureMatrix [] rel);
      Expect.raises ("rejects empty relation", isMlErr MlError.EmptyData,
        fn () => MlRel.toFeatureMatrix ["f_real"] emptyRel)
    end

  fun testSupervisedExtraction () =
    let
      val rel = Rel.fromColumns [
        RelCol.fromList (RelCol.real "x1") [1.0, 2.0, 3.0, 4.0],
        RelCol.fromList (RelCol.int "x2") [10, 20, 30, 40],
        RelCol.fromList (RelCol.string "y_str") ["cat", "dog", "cat", "bird"],
        RelCol.fromList (RelCol.int "y_int") [2, 0, 2, 1],
        RelCol.fromList (RelCol.int64 "y_i64") [Int64.fromInt 5, Int64.fromInt 3, Int64.fromInt 5, Int64.fromInt 3],
        RelCol.fromList (RelCol.bool "y_bool") [false, true, true, false],
        RelCol.fromList (RelCol.real "y_real") [1.5, 2.5, 3.5, 4.5],
        RelCol.fromOptList (RelCol.string "y_str_null") [SOME "a", NONE, SOME "b", SOME "a"],
        RelCol.fromOptList (RelCol.real "y_real_null") [SOME 1.0, NONE, SOME 3.0, SOME 4.0],
        RelCol.fromList (RelCol.real "y_real_inf") [1.0, posInf, 3.0, 4.0]
      ]

      val clsStr = MlRel.extractSupervisedClass {features = ["x1", "x2"], target = "y_str"} rel
      val clsInt = MlRel.extractSupervisedClass {features = ["x1"], target = "y_int"} rel
      val clsI64 = MlRel.extractSupervisedClass {features = ["x1"], target = "y_i64"} rel
      val clsBool = MlRel.extractSupervisedClass {features = ["x1"], target = "y_bool"} rel

      val regReal = MlRel.extractSupervisedReg {features = ["x1", "x2"], target = "y_real"} rel
      val regInt = MlRel.extractSupervisedReg {features = ["x1"], target = "y_int"} rel
      val regBool = MlRel.extractSupervisedReg {features = ["x1"], target = "y_bool"} rel
    in
      check ("extractSupervisedClass string target + labelEncoder roundtrip",
        Tensor.shape (#x clsStr) = [4, 2]
        andalso Tensor.shape (#y clsStr) = [4]
        andalso MlPreproc.labelClasses (#labelEncoder clsStr) = Vector.fromList ["bird", "cat", "dog"]
        andalso MlPreproc.decodeLabels (#labelEncoder clsStr) (#y clsStr)
                = Vector.fromList ["cat", "dog", "cat", "bird"]);
      check ("extractSupervisedClass int target",
        Tensor.toList (#y clsInt) = List.map Int64.fromInt [2, 0, 2, 1]
        andalso MlPreproc.labelClasses (#labelEncoder clsInt) = Vector.fromList ["0", "1", "2"]);
      check ("extractSupervisedClass int64 target",
        Tensor.toList (#y clsI64) = List.map Int64.fromInt [1, 0, 1, 0]
        andalso MlPreproc.labelClasses (#labelEncoder clsI64) = Vector.fromList ["3", "5"]);
      check ("extractSupervisedClass bool target",
        Tensor.toList (#y clsBool) = List.map Int64.fromInt [0, 1, 1, 0]
        andalso MlPreproc.labelClasses (#labelEncoder clsBool) = Vector.fromList ["false", "true"]);
      check ("extractSupervisedReg real, int, and bool targets",
        Tensor.shape (#x regReal) = [4, 2]
        andalso Tensor.shape (#y regReal) = [4]
        andalso approx (1.0e~12, Tensor.get (#y regReal, [2]), 3.5)
        andalso approx (1.0e~12, Tensor.get (#y regInt, [1]), 0.0)
        andalso approx (1.0e~12, Tensor.get (#y regBool, [1]), 1.0));
      Expect.raises ("extractSupervisedClass rejects null target", isMlErr MlError.InvalidLabel,
        fn () => MlRel.extractSupervisedClass {features = ["x1"], target = "y_str_null"} rel);
      Expect.raises ("extractSupervisedClass rejects KReal target", isMlErr MlError.InvalidInput,
        fn () => MlRel.extractSupervisedClass {features = ["x1"], target = "y_real"} rel);
      Expect.raises ("extractSupervisedReg rejects null target", isMlErr MlError.NonFiniteInput,
        fn () => MlRel.extractSupervisedReg {features = ["x1"], target = "y_real_null"} rel);
      Expect.raises ("extractSupervisedReg rejects Inf target", isMlErr MlError.NonFiniteInput,
        fn () => MlRel.extractSupervisedReg {features = ["x1"], target = "y_real_inf"} rel);
      Expect.raises ("extractSupervisedReg rejects string target", isMlErr MlError.InvalidInput,
        fn () => MlRel.extractSupervisedReg {features = ["x1"], target = "y_str"} rel)
    end

  fun testRelColumnTransformer () =
    let
      val trainRel = Rel.fromColumns [
        RelCol.fromList (RelCol.real "num") [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        RelCol.fromOptList (RelCol.real "imp") [SOME 10.0, NONE, SOME 30.0, SOME 40.0, NONE, SOME 20.0],
        RelCol.fromOptList (RelCol.string "cat_ohe") [SOME "red", SOME "blue", NONE, SOME "red", SOME "blue", SOME "red"],
        RelCol.fromList (RelCol.string "cat_ord") ["low", "high", "mid", "low", "mid", "high"],
        RelCol.fromList (RelCol.int "int_ohe") [2, 1, 2, 1, 2, 1],
        RelCol.fromList (RelCol.bool "flag") [true, false, true, false, true, false],
        RelCol.fromList (RelCol.real "pass_col") [0.5, 1.5, 2.5, 3.5, 4.5, 5.5],
        RelCol.fromList (RelCol.string "drop_me") ["x", "y", "z", "x", "y", "z"],
        RelCol.fromList (RelCol.string "tgt_bin") ["yes", "no", "yes", "no", "yes", "no"]
      ]

      val tr = MlRel.fitRelTransformer {
        columns = [
          ("num", MlRel.NumericScale),
          ("imp", MlRel.NumericImpute MlPreproc.ImputeMean),
          ("cat_ohe", MlRel.OneHotEncode),
          ("cat_ord", MlRel.OrdinalEncode),
          ("int_ohe", MlRel.OneHotEncode),
          ("cat_ohe", MlRel.Drop) (* wait -> test duplicate later, keep unique here! *)
        ],
        target = SOME "tgt_bin",
        remainder = "passthrough"
      } trainRel handle _ =>
        MlRel.fitRelTransformer {
          columns = [
            ("num", MlRel.NumericScale),
            ("imp", MlRel.NumericImpute MlPreproc.ImputeMean),
            ("cat_ohe", MlRel.OneHotEncode),
            ("cat_ord", MlRel.OrdinalEncode),
            ("int_ohe", MlRel.OneHotEncode),
            ("drop_me", MlRel.Drop)
          ],
          target = SOME "tgt_bin",
          remainder = "passthrough"
        } trainRel

      val _ = tr
      (* Proper transformer without duplicate *)
      val trMain = MlRel.fitRelTransformer {
        columns = [
          ("num", MlRel.NumericScale),
          ("imp", MlRel.NumericImpute MlPreproc.ImputeMean),
          ("cat_ohe", MlRel.OneHotEncode),
          ("cat_ord", MlRel.OrdinalEncode),
          ("int_ohe", MlRel.OneHotEncode),
          ("drop_me", MlRel.Drop)
        ],
        target = SOME "tgt_bin",
        remainder = "passthrough"
      } trainRel

      val {x = xTrain, featureNames = fnTrain} = MlRel.transformRelTransformer trMain trainRel
      val expectedNames = Vector.fromList [
        "num", "imp", "cat_ohe_blue", "cat_ohe_red", "cat_ord", "int_ohe_1", "int_ohe_2", "flag", "pass_col"
      ]

      (* Test relation without tgt_bin and with unseen category in cat_ohe *)
      val testRel = Rel.fromColumns [
        RelCol.fromList (RelCol.real "num") [3.5, 1.0],
        RelCol.fromOptList (RelCol.real "imp") [NONE, SOME 5.0],
        RelCol.fromOptList (RelCol.string "cat_ohe") [SOME "green", SOME "blue"],
        RelCol.fromList (RelCol.string "cat_ord") ["mid", "high"],
        RelCol.fromList (RelCol.int "int_ohe") [1, 99],
        RelCol.fromList (RelCol.bool "flag") [false, true],
        RelCol.fromList (RelCol.real "pass_col") [9.0, 10.0],
        RelCol.fromList (RelCol.string "drop_me") ["u", "v"]
      ]
      val {x = xTest, featureNames = fnTest} = MlRel.transformRelTransformer trMain testRel

      (* TargetEncode tests: regression + binary + multiclass *)
      val trTarget = MlRel.fitRelTransformer {
        columns = [
          ("cat_ord", MlRel.TargetEncode (SOME 1.0)),
          ("int_ohe", MlRel.TargetEncode NONE)
        ],
        target = SOME "tgt_bin",
        remainder = "drop"
      } trainRel
      val {x = xTeTrain, featureNames = fnTe} = MlRel.transformRelTransformer trTarget trainRel
      val {x = xTeTest, ...} = MlRel.transformRelTransformer trTarget testRel

      (* Multiclass TargetEncode *)
      val multiRel = Rel.fromColumns [
        RelCol.fromOptList (RelCol.string "city") [SOME "nyc", SOME "sf", SOME "la", SOME "nyc", SOME "sf", NONE],
        RelCol.fromList (RelCol.string "cls") ["A", "B", "C", "A", "B", "C"]
      ]
      val trMulti = MlRel.fitRelTransformer {
        columns = [("city", MlRel.TargetEncode (SOME 0.5))],
        target = SOME "cls",
        remainder = "drop"
      } multiRel
      val {x = xMulti, featureNames = fnMulti} = MlRel.transformRelTransformer trMulti multiRel
    in
      check ("RelColumnTransformer featureNames exclude Drop and target",
        fnTrain = expectedNames
        andalso MlRel.relTransformerFeatureNames trMain = expectedNames
        andalso fnTest = expectedNames
        andalso Tensor.shape xTrain = [6, 9]
        andalso Tensor.shape xTest = [2, 9]);
      check ("NumericScale mean=0 and NumericImpute mean=25.0",
        approx (1.0e~12, Tensor.get (Tensor.mean {axes = SOME [0], keepdims = false} xTrain, [0]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTrain, [1, 1]), 25.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [0, 1]), 25.0));
      check ("OneHotEncode nullable and unseen -> all zeros, OrdinalEncode sorted",
        approx (1.0e~12, Tensor.get (xTrain, [0, 2]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTrain, [0, 3]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xTrain, [2, 2]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTrain, [2, 3]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [0, 2]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [0, 3]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [1, 2]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [0, 5]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [1, 5]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [1, 6]), 0.0)
        (* "high"=0, "low"=1, "mid"=2 *)
        andalso approx (1.0e~12, Tensor.get (xTrain, [0, 4]), 1.0)
        andalso approx (1.0e~12, Tensor.get (xTrain, [1, 4]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTrain, [2, 4]), 2.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [0, 7]), 0.0)
        andalso approx (1.0e~12, Tensor.get (xTest, [0, 8]), 9.0));
      check ("TargetEncode binary & multiclass shapes, names, and unseen fallback",
        fnTe = Vector.fromList ["cat_ord", "int_ohe"]
        andalso Tensor.shape xTeTrain = [6, 2]
        andalso Tensor.shape xTeTest = [2, 2]
        andalso approx (1.0e~12, Tensor.get (xTeTest, [1, 1]), 0.5)
        andalso fnMulti = Vector.fromList ["city_A", "city_B", "city_C"]
        andalso Tensor.shape xMulti = [6, 3]);
      Expect.raises ("duplicate column in columns raises InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.fitRelTransformer {
          columns = [("num", MlRel.NumericScale), ("num", MlRel.Passthrough)],
          target = NONE,
          remainder = "drop"
        } trainRel);
      Expect.raises ("invalid remainder raises InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.fitRelTransformer {
          columns = [("num", MlRel.NumericScale)],
          target = NONE,
          remainder = "keep"
        } trainRel);
      Expect.raises ("TargetEncode without target raises InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.fitRelTransformer {
          columns = [("cat_ord", MlRel.TargetEncode NONE)],
          target = NONE,
          remainder = "drop"
        } trainRel);
      Expect.raises ("all Drop produces 0 features -> InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.fitRelTransformer {
          columns = [("num", MlRel.Drop)],
          target = NONE,
          remainder = "drop"
        } trainRel);
      Expect.raises ("OrdinalEncode unseen string raises InvalidLabel", isMlErr MlError.InvalidLabel,
        fn () =>
          let
            val unseenRel = Rel.fromColumns [
              RelCol.fromList (RelCol.real "num") [1.0],
              RelCol.fromOptList (RelCol.real "imp") [SOME 1.0],
              RelCol.fromOptList (RelCol.string "cat_ohe") [SOME "red"],
              RelCol.fromList (RelCol.string "cat_ord") ["unseen_tier"],
              RelCol.fromList (RelCol.int "int_ohe") [1],
              RelCol.fromList (RelCol.bool "flag") [true],
              RelCol.fromList (RelCol.real "pass_col") [0.0],
              RelCol.fromList (RelCol.string "drop_me") ["x"]
            ]
          in
            MlRel.transformRelTransformer trMain unseenRel
          end)
    end

  fun testAttachmentsAndEndToEnd () =
    let
      val cId = RelCol.int "id"
      val cX1 = RelCol.real "x1"
      val cX2 = RelCol.real "x2"
      val cCat = RelCol.string "group"
      val baseRel = Rel.fromColumnsWithKey [RelCol.any cId] [
        RelCol.fromList cId [10, 20, 30, 40, 50, 60],
        RelCol.fromList cX1 [1.0, 2.0, 3.0, 4.0, 5.0, 6.0],
        RelCol.fromList cX2 [0.5, 1.0, 1.5, 2.0, 2.5, 3.0],
        RelCol.fromList cCat ["a", "b", "a", "b", "a", "b"]
      ]

      val yPred = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 1, 0, 1, 0, 1])
      val yReg = Tensor.fromList TensorDtype.f64 ([6], [1.1, 2.2, 3.3, 4.4, 5.5, 6.6])
      val proba = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.9, 0.1,
        0.2, 0.8,
        0.7, 0.3,
        0.1, 0.9,
        0.8, 0.2,
        0.3, 0.7
      ])
      val clusters = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [0, 0, 1, 1, 2, 2])
      val anomLab = Tensor.fromList TensorDtype.i64 ([6], List.map Int64.fromInt [1, 1, ~1, 1, 1, ~1])
      val anomSco = Tensor.fromList TensorDtype.f64 ([6], [0.2, 0.1, ~0.4, 0.3, 0.15, ~0.8])
      val confLo = Tensor.fromList TensorDtype.f64 ([6], [0.8, 1.8, 2.8, 3.8, 4.8, 5.8])
      val confHi = Tensor.fromList TensorDtype.f64 ([6], [1.4, 2.6, 3.8, 4.9, 6.2, 7.4])
      val emb = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.0, 0.1,
        0.2, 0.3,
        0.4, 0.5,
        0.6, 0.7,
        0.8, 0.9,
        1.0, 1.1
      ])

      (* End-to-end Rel -> RelColumnTransformer -> MlGbdt -> MlExplain.treeShapGbdtRegressor -> attachShapValues *)
      val tr = MlRel.fitRelTransformer {
        columns = [("x1", MlRel.Passthrough), ("x2", MlRel.Passthrough), ("group", MlRel.OneHotEncode)],
        target = NONE,
        remainder = "drop"
      } baseRel
      val {x, featureNames} = MlRel.transformRelTransformer tr baseRel
      val dCfg = MlGbdt.defaultConfig
      val gCfg : MlGbdt.config = {
        nEstimators = 5,
        learningRate = 0.2,
        maxDepth = 2,
        growth = MlGbdt.DepthWise,
        splitMethod = MlGbdt.Exact,
        minChildWeight = #minChildWeight dCfg,
        minSamplesLeaf = 1,
        regLambda = 0.1,
        regAlpha = 0.0,
        minSplitGain = 0.0,
        subsample = 1.0,
        colsampleByTree = 1.0,
        colsampleByLevel = 1.0,
        categoricalFeatures = [],
        monotonicConstraints = NONE,
        interactionConstraints = NONE,
        earlyStoppingRounds = NONE,
        valFraction = #valFraction dCfg,
        seed = 0w7
      }
      val gModel = MlGbdt.fitRegressor {config = gCfg, loss = MlGbdt.SquaredError} (x, yReg)
      val gPred = MlGbdt.predictRegressor gModel x
      val explReg = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent gModel x

      (* Also 3-D multiclass SHAP attachment *)
      val explMulti : MlExplain.shap_explanation = {
        baseValues = Tensor.fromList TensorDtype.f64 ([3], [0.1, 0.2, 0.3]),
        values = Tensor.tabulate TensorDtype.f64 ([6, 2, 3], fn idx =>
          case idx of
            [r, f, c] => Real.fromInt (r * 10 + f * 3 + c) * 0.01
          | _ => 0.0)
      }

      val r1 = MlRel.attachPredictions "pred_cls" yPred baseRel
      val r2 = MlRel.attachRegPredictions "pred_reg" gPred r1
      val r3 = MlRel.attachProbabilities ["p0", "p1"] proba r2
      val r4 = MlRel.attachClusters "cluster" clusters r3
      val r5 = MlRel.attachAnomalyScores {labelCol = "anom_lbl", scoreCol = "anom_score"} {labels = anomLab, scores = anomSco} r4
      val r6 = MlRel.attachConformalIntervals {predCol = "c_pred", lowerCol = "c_lo", upperCol = "c_hi"}
                 {pred = yReg, lower = confLo, upper = confHi} r5
      val r7 = MlRel.attachEmbedding ["umap_1", "umap_2"] emb r6
      val r8 = MlRel.attachShapValues {prefix = "shap_", featureNames = Vector.foldr op :: [] featureNames} explReg r7
      val rOut = MlRel.attachShapValues {prefix = "mshap_", featureNames = ["x1", "x2"]} explMulti r8

      (* Overwrite an existing column cleanly *)
      val rOver = MlRel.attachPredictions "pred_cls" clusters rOut

      val p0Col = Rel.getCol (RelCol.real "p0") rOut
      val shapX1 = Rel.getCol (RelCol.real "shap_x1") rOut
      val shapX2 = Rel.getCol (RelCol.real "shap_x2") rOut
      val shapGa = Rel.getCol (RelCol.real "shap_group_a") rOut
      val shapGb = Rel.getCol (RelCol.real "shap_group_b") rOut
      val baseVal = Tensor.get (#baseValues explReg, [])
      val shapRow0Sum =
        baseVal + Vector.sub (shapX1, 0) + Vector.sub (shapX2, 0)
        + Vector.sub (shapGa, 0) + Vector.sub (shapGb, 0)
    in
      check ("all attached columns exist with expected kinds and candidate keys preserved",
        Rel.nrows rOut = 6
        andalso Rel.hasCol (rOut, "pred_cls")
        andalso Rel.colKind (rOut, "pred_cls") = RelCol.KInt64
        andalso Rel.colKind (rOut, "pred_reg") = RelCol.KReal
        andalso Rel.hasCol (rOut, "p0") andalso Rel.hasCol (rOut, "p1")
        andalso Rel.hasCol (rOut, "cluster")
        andalso Rel.hasCol (rOut, "anom_lbl") andalso Rel.hasCol (rOut, "anom_score")
        andalso Rel.hasCol (rOut, "c_pred") andalso Rel.hasCol (rOut, "c_lo") andalso Rel.hasCol (rOut, "c_hi")
        andalso Rel.hasCol (rOut, "umap_1") andalso Rel.hasCol (rOut, "umap_2")
        andalso Rel.hasCol (rOut, "shap_x1") andalso Rel.hasCol (rOut, "shap_group_b")
        andalso Rel.hasCol (rOut, "mshap_x1_c0") andalso Rel.hasCol (rOut, "mshap_x2_c2")
        andalso not (List.null (Rel.keyCols rOut)));
      check ("attached values and TreeSHAP additivity in Rel.t",
        approx (1.0e~12, Vector.sub (p0Col, 0), 0.9)
        andalso approx (1.0e~10, shapRow0Sum, Tensor.get (gPred, [0]))
        andalso approx (1.0e~12, Vector.sub (Rel.getCol (RelCol.real "mshap_x2_c2") rOut, 5), 0.55)
        andalso Vector.sub (Rel.getCol (RelCol.int64 "pred_cls") rOver, 4) = Int64.fromInt 2);
      Expect.raises ("attachPredictions length mismatch raises ShapeMismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlRel.attachPredictions "bad" (Tensor.zeros TensorDtype.i64 [3]) baseRel);
      Expect.raises ("attachProbabilities duplicate colNames raises InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.attachProbabilities ["p", "p"] proba baseRel);
      Expect.raises ("attachProbabilities col count mismatch raises ShapeMismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlRel.attachProbabilities ["p0", "p1", "p2"] proba baseRel);
      Expect.raises ("attachAnomalyScores duplicate col names raises InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.attachAnomalyScores {labelCol = "a", scoreCol = "a"} {labels = anomLab, scores = anomSco} baseRel);
      Expect.raises ("attachConformalIntervals duplicate col names raises InvalidConfig", isMlErr MlError.InvalidConfig,
        fn () => MlRel.attachConformalIntervals {predCol = "a", lowerCol = "b", upperCol = "a"}
                   {pred = yReg, lower = confLo, upper = confHi} baseRel);
      Expect.raises ("attachShapValues feature count mismatch raises ShapeMismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlRel.attachShapValues {prefix = "s_", featureNames = ["only_one"]} explReg baseRel)
    end

  fun testHardeningEdgeCases () =
    let
      val maxI64 = Option.getOpt (Int64.maxInt, Int64.fromInt 1000000)
      val edgeRel = Rel.fromColumns [
        RelCol.fromList (RelCol.int64 "big_i64") [Int64.fromInt 0, maxI64, Int64.fromInt 0],
        RelCol.fromList (RelCol.real "close_r") [1.0, 1.0 + 1.0e~14, 1.0],
        RelCol.fromList (RelCol.real "zero_r") [0.0, ~0.0, 1.0],
        RelCol.fromOptList (RelCol.string "unused_tgt") [SOME "only", NONE, SOME "only"]
      ]
      val trEdge = MlRel.fitRelTransformer {
        columns = [
          ("big_i64", MlRel.OneHotEncode),
          ("close_r", MlRel.OneHotEncode),
          ("zero_r", MlRel.OneHotEncode)
        ],
        target = SOME "unused_tgt",
        remainder = "passthrough"
      } edgeRel
      val {x = xEdge, featureNames = fnEdge} = MlRel.transformRelTransformer trEdge edgeRel
      val emptyRel = Rel.empty [RelCol.any (RelCol.real "x")]
      val emptyAttached =
        MlRel.attachRegPredictions "pred" (Tensor.zeros TensorDtype.f64 [0])
          (MlRel.attachPredictions "cls" (Tensor.zeros TensorDtype.i64 [0]) emptyRel)
    in
      check ("Int64.maxInt OneHot no overflow, close reals distinct names, -0.0==0.0 collapsed, unused nullable target excluded",
        Tensor.shape xEdge = [3, 6]
        andalso Vector.length fnEdge = 6
        andalso Vector.sub (fnEdge, 2) <> Vector.sub (fnEdge, 3));
      check ("attachPredictions/attachRegPredictions work on 0-row relation",
        Rel.nrows emptyAttached = 0
        andalso Rel.hasCol (emptyAttached, "cls")
        andalso Rel.hasCol (emptyAttached, "pred"));
      Expect.raises ("fitRelTransformer rejects missing target even without TargetEncode", isMlErr MlError.InvalidInput,
        fn () => MlRel.fitRelTransformer {
          columns = [("zero_r", MlRel.Passthrough)],
          target = SOME "no_such_target",
          remainder = "drop"
        } edgeRel)
    end

  val tests =
    Test.describe "ml/relation"
      [Test.it "feature-matrix" testFeatureMatrix,
       Test.it "supervised-extraction" testSupervisedExtraction,
       Test.it "rel-column-transformer" testRelColumnTransformer,
       Test.it "attachments-and-end-to-end" testAttachmentsAndEndToEnd,
       Test.it "hardening-edge-cases" testHardeningEdgeCases]
end

structure MlRelTestsMain =
  Main (struct val name = "ml/relation" val tests = MlRelTests.tests end)
val () = MlRelTestsMain.main ()
