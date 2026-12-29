(* Standalone Rune-only example: Streaming sparse LIBSVM ingestion via
   MlLibsvm.readSparseSource, LinearSvc + RBF Svc with KKT optimality check,
   Platt calibration, and LIBSVM .model round-trip. Supports --out DIR and -h/--help. *)
structure SvmLibsvmSparseExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("svm_libsvm_sparse failed: " ^ msg)

  fun fmt4 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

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
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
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
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun buildSparseDatasetText (nRows : int) : string =
    let
      fun fmtInt (n : int) : string =
        if n < 0 then "-" ^ Int.toString (~n) else Int.toString n
      fun fmtReal (x : real) : string =
        String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)
      fun row i =
        let
          val cls = if i mod 2 = 0 then 1 else ~1
          val sign = if cls = 1 then 1.0 else ~1.0
          val phase = Real.fromInt ((i * 17) mod 29) * 0.04
          val f1 = sign * (1.2 + phase)
          val f4 = sign * (0.8 - 0.5 * phase)
          val f9 = Real.fromInt ((i * 13) mod 11 - 5) * 0.15
          val extraCol = 5 + (i mod 6)
        in
          fmtInt cls
          ^ " 1:" ^ fmtReal f1
          ^ " 4:" ^ fmtReal f4
          ^ " " ^ Int.toString extraCol ^ ":" ^ fmtReal (0.4 + 0.1 * sign)
          ^ " 12:" ^ fmtReal f9
          ^ "\n"
        end
    in
      String.concat (List.tabulate (nRows, row))
    end

  fun runInDir (dir : string) : unit =
    let
      val libsvmText = buildSparseDatasetText 160
      val src = ByteSource.fromBytes (Byte.stringToBytes libsvmText)
      val {x = xCsr, y = yRaw, nFeatures} =
        (MlLibsvm.readSparseSource MlError.defaultLimits src
         before ByteSource.close src)
        handle ex => (ByteSource.close src; raise ex)
      val () = need (SparseMat.rows xCsr = 160 andalso nFeatures = 12, "unexpected sparse dimensions")

      val yLabels = Tensor.map TensorDtype.i64 (fn v => Int64.fromInt (if v > 0.0 then 1 else 0)) yRaw
      val sparsePath = OS.Path.concat (dir, "synthetic.libsvm")
      val () = MlLibsvm.writeSparseFile (sparsePath, {x = xCsr, y = yRaw})

      val trainIdx = Vector.tabulate (120, fn i => i)
      val testIdx = Vector.tabulate (40, fn i => 120 + i)
      val trainIdxT = Tensor.fromVector TensorDtype.i64 ([120], Vector.map Int64.fromInt trainIdx)
      val testIdxT = Tensor.fromVector TensorDtype.i64 ([40], Vector.map Int64.fromInt testIdx)

      val xTrainCsr = SparseMat.sliceRows (xCsr, trainIdx)
      val xTestCsr = SparseMat.sliceRows (xCsr, testIdx)
      val yTrain = MlMatrix.takeLabels (yLabels, trainIdxT)
      val yTest = MlMatrix.takeLabels (yLabels, testIdxT)

      (* 1. LIBLINEAR dual coordinate descent directly on sparse CSR *)
      val linSvc = MlSvm.fitLinearSvc MlSvm.defaultLinearConfig (MlMatrix.Sparse xTrainCsr, yTrain)
      val linPred = MlSvm.predictLinearSvc linSvc (MlMatrix.Sparse xTestCsr)
      val linAcc = MlMetrics.accuracy {yTrue = yTest, yPred = linPred, sampleWeight = NONE}
      val () = need (linAcc >= 0.90, "LinearSvc sparse accuracy < 0.90: " ^ fmt4 linAcc)

      (* 2. LIBSVM SMO RBF SVC + KKT violation diagnostic *)
      val xTrainDense = SparseMat.toTensor xTrainCsr
      val xTestDense = SparseMat.toTensor xTestCsr
      val dCfg = MlSvm.defaultSvcConfig
      val svcCfg : MlSvm.svc_config = {
        c = 2.0,
        kernel = MlSvm.RbfKernel (SOME 0.25),
        tol = 1.0e~4,
        maxIter = #maxIter dCfg,
        shrinking = true,
        cacheSizeMb = 50.0,
        probability = true,
        seed = 0w42
      }
      val svcModel = MlSvm.fitSvc svcCfg (xTrainDense, yTrain)
      val kkt = MlSvm.svcKktViolation svcModel
      val () = need (kkt <= 1.0e~3, "SVC KKT violation exceeded tol: " ^ fmt4 kkt)

      val svcPred = MlSvm.predictSvc svcModel xTestDense
      val svcAcc = MlMetrics.accuracy {yTrue = yTest, yPred = svcPred, sampleWeight = NONE}
      val () = need (svcAcc >= 0.90, "RBF SVC test accuracy < 0.90: " ^ fmt4 svcAcc)

      (* 3. Platt calibration on training decision scores *)
      val trainScores = MlSvm.decisionFunctionSvc svcModel xTrainDense
      val testScores = MlSvm.decisionFunctionSvc svcModel xTestDense
      val platt = MlCalibrate.fitPlatt {scores = trainScores, y = yTrain}
      val calProba = MlCalibrate.predictPlatt platt testScores
      val brier = MlMetrics.brierScore {yTrue = yTest, yProb = calProba}
      val () = need (brier <= 0.12, "Platt calibrated Brier score too high: " ^ fmt4 brier)

      (* 4. LIBSVM .model serialization & round-trip *)
      val modelPath = OS.Path.concat (dir, "rbf_svc.model")
      val () = MlLibsvm.writeSvcModelFile (modelPath, svcModel)
      val svcModelRt = MlLibsvm.readSvcModelFile MlError.defaultLimits modelPath
      val scoresRt = MlSvm.decisionFunctionSvc svcModelRt xTestDense
      val probaRt = MlSvm.predictProbaSvc svcModelRt xTestDense
      val () = need (
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (testScores, scoresRt)
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                  (MlSvm.predictProbaSvc svcModel xTestDense, probaRt),
        "LIBSVM .model round-trip mismatch")
    in
      print ("=== SVM + LIBSVM Sparse Streaming + Platt Calibration ===\n"
        ^ "  LinearSvc acc = " ^ fmt4 linAcc
        ^ ", RBF SVC acc = " ^ fmt4 svcAcc
        ^ ", KKT violation = " ^ fmt4 kkt
        ^ ", Platt Brier = " ^ fmt4 brier ^ "\n"
        ^ "  Wrote synthetic.libsvm & rbf_svc.model to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: svm_libsvm_sparse [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "svm_libsvm_sparse OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "svm_libsvm_sparse OK!\n")
end
