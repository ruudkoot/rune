(* Standalone Rune-only example: Compare IsolationForest, LocalOutlierFactor,
   OneClassSvm, and FastMCD EllipticEnvelope on contaminated Gaussian data,
   persist detectors to .rml (MlPersist) with round-trip parity, and export
   DMG PMML 4.4 XML via MlPmml. Supports --out DIR and -h/--help. *)
structure AnomalyDetectionPmmlExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("anomaly_detection_pmml failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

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

  fun makeContaminatedData (nInliers : int, nOutliers : int, seed : Word64.word)
      : Tensor.f64 * Tensor.i64 * Tensor.i64 =
    let
      val total = nInliers + nOutliers
      fun genIn (i, g, xAcc, yAcc, y01Acc) =
        if i >= nInliers then (g, xAcc, yAcc, y01Acc)
        else
          let
            val (u1, g1) = Random.real g
            val (u2, g2) = Random.real g1
            val r = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
            val th = 6.283185307179586 * u2
            val x0 = 0.55 * r * Math.cos th
            val x1 = 0.55 * r * Math.sin th
          in
            genIn (i + 1, g2, x1 :: x0 :: xAcc, Int64.fromInt 1 :: yAcc, Int64.fromInt 0 :: y01Acc)
          end
      val (gMid, xAcc0, yAcc0, y01Acc0) = genIn (0, Random.fromSeed seed, [], [], [])
      fun genOut (i, g, xAcc, yAcc, y01Acc) =
        if i >= nOutliers then
          (Tensor.fromList TensorDtype.f64 ([total, 2], List.rev xAcc),
           Tensor.fromList TensorDtype.i64 ([total], List.rev yAcc),
           Tensor.fromList TensorDtype.i64 ([total], List.rev y01Acc))
        else
          let
            val (u1, g1) = Random.real g
            val (u2, g2) = Random.real g1
            val rad = 4.2 + 1.8 * u1
            val ang = 6.283185307179586 * u2
            val x0 = rad * Math.cos ang
            val x1 = rad * Math.sin ang
          in
            genOut (i + 1, g2, x1 :: x0 :: xAcc, Int64.fromInt (~1) :: yAcc, Int64.fromInt 1 :: y01Acc)
          end
    in
      genOut (0, gMid, xAcc0, yAcc0, y01Acc0)
    end

  fun runInDir (dir : string) : unit =
    let
      val nIn = 150
      val nOut = 18
      val contam = Real.fromInt nOut / Real.fromInt (nIn + nOut)
      val (x, yAnom, yBin) = makeContaminatedData (nIn, nOut, 0w55)

      (* 1. IsolationForest *)
      val iforest = MlAnomaly.fitIForest {
        nEstimators = 100,
        maxSamples = SOME 128,
        contamination = SOME contam,
        maxFeatures = 1.0,
        bootstrap = false,
        seed = 0w11
      } x
      val ifPred = MlAnomaly.predictIForest iforest x
      val ifDec = MlAnomaly.decisionFunctionIForest iforest x
      val ifAcc = MlMetrics.accuracy {yTrue = yAnom, yPred = ifPred, sampleWeight = NONE}
      val () = need (ifAcc >= 0.88, "IsolationForest accuracy too low: " ^ fmt3 ifAcc)

      (* 2. LocalOutlierFactor *)
      val lof = MlAnomaly.fitLof {
        nNeighbors = 15,
        algo = MlNeighbors.AutoAlgo,
        metric = MlNeighbors.MetricEuclidean,
        leafSize = 30,
        contamination = SOME contam,
        novelty = true
      } x
      val lofPred = MlAnomaly.predictLof lof x
      val lofAcc = MlMetrics.accuracy {yTrue = yAnom, yPred = lofPred, sampleWeight = NONE}
      val () = need (lofAcc >= 0.88, "LOF accuracy too low: " ^ fmt3 lofAcc)

      (* 3. OneClassSvm *)
      val ocsvm = MlSvm.fitOneClassSvm {
        nu = contam,
        kernel = MlSvm.RbfKernel (SOME 0.5),
        tol = 1.0e~4,
        maxIter = 5000,
        shrinking = true,
        cacheSizeMb = 50.0
      } x
      val ocPred = MlSvm.predictOneClass ocsvm x
      val ocAcc = MlMetrics.accuracy {yTrue = yAnom, yPred = ocPred, sampleWeight = NONE}
      val () = need (ocAcc >= 0.85, "OneClassSvm accuracy too low: " ^ fmt3 ocAcc)

      (* 4. FastMCD EllipticEnvelope *)
      val env = MlAnomaly.fitEllipticEnvelope {
        contamination = contam,
        supportFraction = NONE,
        assumeCentered = false,
        seed = 0w29
      } x
      val envPred = MlAnomaly.predictEllipticEnvelope env x
      val envDec = MlAnomaly.decisionFunctionEllipticEnvelope env x
      val envAcc = MlMetrics.accuracy {yTrue = yAnom, yPred = envPred, sampleWeight = NONE}
      val () = need (envAcc >= 0.90, "EllipticEnvelope accuracy too low: " ^ fmt3 envAcc)

      (* 5. .rml Persistence Round-Trip (MlPersist) *)
      val ifPath = OS.Path.concat (dir, "iforest.rml")
      val envPath = OS.Path.concat (dir, "elliptic_envelope.rml")
      val () = MlPersist.writeFile (ifPath, MlPersist.IForest iforest)
      val () = MlPersist.writeFile (envPath, MlPersist.EllipticEnvelope env)
      val ifRt =
        case MlPersist.readFile MlError.defaultLimits ifPath of
          MlPersist.IForest m => m
        | _ => raise Fail "expected IForest from .rml"
      val envRt =
        case MlPersist.readFile MlError.defaultLimits envPath of
          MlPersist.EllipticEnvelope m => m
        | _ => raise Fail "expected EllipticEnvelope from .rml"
      val () = need (
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (ifDec, MlAnomaly.decisionFunctionIForest ifRt x),
        "IForest .rml round-trip mismatch")
      val () = need (
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (envDec, MlAnomaly.decisionFunctionEllipticEnvelope envRt x),
        "EllipticEnvelope .rml round-trip mismatch")

      (* 6. DMG PMML 4.4 XML Export & Structural Parse Check (MlPmml) *)
      val svcSurrogate = MlSvm.fitSvc {
        c = 2.0,
        kernel = MlSvm.RbfKernel (SOME 0.5),
        tol = 1.0e~4,
        maxIter = 5000,
        shrinking = true,
        cacheSizeMb = 50.0,
        probability = false,
        seed = 0w42
      } (x, yBin)
      val fNames = SOME (Vector.fromList ["x0", "x1"])
      val pmmlDoc = MlPmml.exportSvc {featureNames = fNames, targetName = SOME "is_anomaly"} svcSurrogate
      val pmmlStr = MlPmml.toString pmmlDoc
      val parsed = Xml.parse pmmlStr
      val root = #root parsed
      val () = need (
        #localName (#name root) = "PMML"
        andalso #uri (#name root) = SOME MlPmml.pmmlNamespace
        andalso Xml.attrVal (root, "version") = SOME MlPmml.pmmlVersion,
        "invalid PMML 4.4 XML document")
      val pmmlPath = OS.Path.concat (dir, "anomaly_svc.pmml")
      val () = MlPmml.writeFile (pmmlPath, pmmlDoc)
    in
      print ("=== Anomaly Detection, .rml Persistence & PMML 4.4 Export ===\n"
        ^ "  IForest acc=" ^ fmt3 ifAcc
        ^ ", LOF acc=" ^ fmt3 lofAcc
        ^ ", OneClassSvm acc=" ^ fmt3 ocAcc
        ^ ", EllipticEnvelope acc=" ^ fmt3 envAcc ^ "\n"
        ^ "  Wrote iforest.rml, elliptic_envelope.rml & anomaly_svc.pmml to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: anomaly_detection_pmml [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "anomaly_detection_pmml OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "anomaly_detection_pmml OK!\n")
end
