(* Capped-heap bomb-resistance and bounded-memory streaming proof for
   `lib/ml` and `lib/ml/io` inside a strict 16 MiB VM heap cap
   (`--heap-size 16777216 --heap-limit 16777216`):
     1. .rml header nFeatures / nTrees pre-allocation bombs -> LimitExceeded
     2. .rml tree bombs (cyclic, OOB, depth > maxTreeDepth, negative feature, NaN/Inf)
     3. XGBoost JSON tree bombs (cyclic, OOB, depth > maxTreeDepth, negative feature, NaN/Inf)
     4. Deeply nested JSON (> maxJsonDepth = 512) & PMML XML (> maxPmmlDepth = 512)
     5. Streaming LIBSVM sparse bombs via virtual ByteSource (0, -1, 2e9, unsorted, > maxSamples, > maxBytes)
     6. PolynomialFeatures degree explosion (nFeatures = 500, degree = 6) -> LimitExceeded
     7. NonFiniteInput fast-fail (NaN & Inf) across 8 core estimators
     8. Bounded-memory streaming 50,000+ rows: virtual ByteSource -> readSparseSource -> partialFitSgdClassifier
     9. Bounded-memory incremental 50,000+ rows: partialFitIncrementalPca + partialFitMiniBatchKMeans *)
structure MlBombBound =
struct
  structure E = MlError
  structure D = TensorDtype
  structure T = Tensor

  val lim = E.defaultLimits

  fun expectMl (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.MlError {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun expectXmlLimit (name : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn XmlPos.XmlError err => #category err = XmlPos.Limit
                    | _ => false
    }

  fun withMaxSamples (base : E.limits, ms : int) : E.limits = {
    maxSamples = ms,
    maxFeatures = #maxFeatures base,
    maxClasses = #maxClasses base,
    maxTrees = #maxTrees base,
    maxTreeDepth = #maxTreeDepth base,
    maxNodes = #maxNodes base,
    maxSupportVectors = #maxSupportVectors base,
    maxBins = #maxBins base,
    maxClusters = #maxClusters base,
    maxComponents = #maxComponents base,
    maxIter = #maxIter base,
    maxBytes = #maxBytes base,
    maxJsonDepth = #maxJsonDepth base,
    maxPmmlDepth = #maxPmmlDepth base
  }

  fun putU32LE (arr : Word8Array.array, off : int, v : int) : unit =
    let
      val w = Word.fromInt v
    in
      Word8Array.update (arr, off, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))));
      Word8Array.update (arr, off + 1, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      Word8Array.update (arr, off + 2, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))));
      Word8Array.update (arr, off + 3, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w24), 0wxFF))))
    end

  fun putU64LE (arr : Word8Array.array, off : int, v : IntInf.int) : unit =
    let
      val b256 = IntInf.fromInt 256
      fun lp (i, rem) =
        if i >= 8 then ()
        else
          let
            val byte = IntInf.toInt (IntInf.mod (rem, b256))
          in
            Word8Array.update (arr, off + i, Word8.fromInt byte);
            lp (i + 1, IntInf.div (rem, b256))
          end
    in
      lp (0, v)
    end

  fun mkRmlRaw (metaStr : string, weightsBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val metaBytes = Byte.stringToBytes metaStr
      val hdr = Word8Array.array (24, 0w0)
      val () =
        (Word8Array.update (hdr, 0, Word8.fromInt (Char.ord #"R"));
         Word8Array.update (hdr, 1, Word8.fromInt (Char.ord #"M"));
         Word8Array.update (hdr, 2, Word8.fromInt (Char.ord #"L"));
         Word8Array.update (hdr, 3, Word8.fromInt (Char.ord #"1"));
         putU32LE (hdr, 4, 1);
         putU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes));
         putU64LE (hdr, 16, IntInf.fromInt (Word8Vector.length weightsBytes)))
    in
      Word8Vector.concat [Word8Array.vector hdr, metaBytes, weightsBytes]
    end

  fun mkRmlCartTreeBytes (nFeat : int,
                          featL : int list, thrL : real list,
                          lcL : int list, rcL : int list,
                          valL : real list) : Word8Vector.vector =
    let
      val nn = List.length featL
      val meta =
        "{\"format\":\"rml\",\"model_type\":\"DtRegressor\",\"params\":{" ^
        "\"n_features\":" ^ Int.toString nFeat ^
        ",\"n_nodes\":" ^ Int.toString nn ^
        ",\"n_trees\":1},\"version\":1}"
      val st = TensorSafetensors.encode {
        metadata = [],
        tensors = [
          ("tree_node_counts", DynTensor.I64 (T.fromList D.i64 ([1], [Int64.fromInt nn]))),
          ("tree_feature", DynTensor.I64 (T.fromList D.i64 ([nn], List.map Int64.fromInt featL))),
          ("tree_threshold", DynTensor.F64 (T.fromList D.f64 ([nn], thrL))),
          ("tree_left_child", DynTensor.I64 (T.fromList D.i64 ([nn], List.map Int64.fromInt lcL))),
          ("tree_right_child", DynTensor.I64 (T.fromList D.i64 ([nn], List.map Int64.fromInt rcL))),
          ("tree_impurity", DynTensor.F64 (T.zeros D.f64 [nn])),
          ("tree_n_samples", DynTensor.I64 (T.fromList D.i64 ([nn], List.tabulate (nn, fn _ => Int64.fromInt 1)))),
          ("tree_w_samples", DynTensor.F64 (T.ones D.f64 [nn])),
          ("tree_value", DynTensor.F64 (T.fromList D.f64 ([nn, 1], valL)))
        ]
      }
    in
      mkRmlRaw (meta, st)
    end

  fun mkXgbJson (nFeat : int, nn : int,
                 lcStr : string, rcStr : string,
                 splitIdxStr : string, splitCondStr : string,
                 baseWStr : string, baseScoreStr : string) : string =
    "{\"version\":[2,0,3],\"learner\":{" ^
    "\"learner_model_param\":{\"base_score\":\"" ^ baseScoreStr ^ "\",\"num_class\":\"0\",\"num_feature\":\"" ^ Int.toString nFeat ^ "\"}," ^
    "\"objective\":{\"name\":\"reg:squarederror\"}," ^
    "\"gradient_booster\":{\"name\":\"gbtree\",\"model\":{" ^
    "\"gbtree_model_param\":{\"num_trees\":\"1\"}," ^
    "\"tree_info\":[0]," ^
    "\"trees\":[{\"tree_param\":{\"num_nodes\":\"" ^ Int.toString nn ^ "\"}," ^
    "\"left_children\":" ^ lcStr ^ "," ^
    "\"right_children\":" ^ rcStr ^ "," ^
    "\"split_indices\":" ^ splitIdxStr ^ "," ^
    "\"split_conditions\":" ^ splitCondStr ^ "," ^
    "\"default_left\":[" ^ String.concatWith "," (List.tabulate (nn, fn _ => "0")) ^ "]," ^
    "\"base_weights\":" ^ baseWStr ^ "}]}}}}"

  fun intArrayJson (xs : int list) : string =
    "[" ^ String.concatWith "," (List.map (fn i =>
      if i < 0 then "-" ^ Int.toString (~i) else Int.toString i) xs) ^ "]"

  fun realArrayJson (xs : string list) : string =
    "[" ^ String.concatWith "," xs ^ "]"

  (* 1. .rml header nFeatures / nTrees pre-allocation bombs *)
  fun bomb1RmlHeaderLimits () : bool =
    let
      val featBomb = mkRmlRaw (
        "{\"format\":\"rml\",\"model_type\":\"LinearRegression\",\"params\":{\"n_features\":1000000000},\"version\":1}",
        Word8Vector.fromList [])
      val treeBomb = mkRmlRaw (
        "{\"format\":\"rml\",\"model_type\":\"RfClassifier\",\"params\":{\"n_features\":4,\"n_trees\":100000000},\"version\":1}",
        Word8Vector.fromList [])
      (* Also test lying SafeTensors header inside .rml via streaming ByteSource without payload *)
      val stLieJson = "{\"coef\":{\"dtype\":\"F64\",\"shape\":[50000000],\"data_offsets\":[0,400000000]}}"
      val stLieJsonBytes = Byte.stringToBytes stLieJson
      val stLieBuf = Word8Array.array (8 + Word8Vector.length stLieJsonBytes, 0w0)
      val () = putU64LE (stLieBuf, 0, IntInf.fromInt (Word8Vector.length stLieJsonBytes))
      val () = Word8Array.copyVec {src = stLieJsonBytes, dst = stLieBuf, di = 8}
      val stLiePrefix = Word8Array.vector stLieBuf
      val metaStr = "{\"format\":\"rml\",\"model_type\":\"LinearRegression\",\"params\":{\"n_features\":4},\"version\":1}"
      val metaBytes = Byte.stringToBytes metaStr
      val wLen = IntInf.+ (IntInf.fromInt (Word8Vector.length stLiePrefix), IntInf.fromInt 400000000)
      val rmlPrefix =
        let
          val hdr = Word8Array.array (24, 0w0)
          val () =
            (Word8Array.update (hdr, 0, Word8.fromInt (Char.ord #"R"));
             Word8Array.update (hdr, 1, Word8.fromInt (Char.ord #"M"));
             Word8Array.update (hdr, 2, Word8.fromInt (Char.ord #"L"));
             Word8Array.update (hdr, 3, Word8.fromInt (Char.ord #"1"));
             putU32LE (hdr, 4, 1);
             putU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes));
             putU64LE (hdr, 16, wLen))
        in
          Word8Vector.concat [Word8Array.vector hdr, metaBytes, stLiePrefix]
        end
      val pLen = Word8Vector.length rmlPrefix
      val totLen = IntInf.+ (IntInf.fromInt 24, IntInf.+ (IntInf.fromInt (Word8Vector.length metaBytes), wLen))
      val lieSrc = ByteSource.fromReader {
        size = totLen,
        readAt = fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
            raise Fail "inspectSource read beyond header!"
          else
            let
              val start = IntInf.toInt off
              val avail = Int.max (0, Int.min (len, pLen - start))
            in
              if avail <= 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (rmlPrefix, start, SOME avail))
            end,
        close = fn () => ()
      }
      val okRealLie =
        expectMl ("rml-inspectSource-shape-lie", [E.LimitExceeded],
          fn () => MlPersist.inspectSource lim lieSrc)
        andalso expectMl ("rml-readSource-shape-lie", [E.LimitExceeded],
          fn () => MlPersist.readSource lim lieSrc)
      val () = ByteSource.close lieSrc
    in
      expectMl ("rml-nfeatures-1e9-inspect", [E.LimitExceeded], fn () => MlPersist.inspectHeader lim featBomb)
      andalso expectMl ("rml-nfeatures-1e9-decode", [E.LimitExceeded], fn () => MlPersist.decode lim featBomb)
      andalso expectMl ("rml-ntrees-1e8-inspect", [E.LimitExceeded], fn () => MlPersist.inspectHeader lim treeBomb)
      andalso expectMl ("rml-ntrees-1e8-decode", [E.LimitExceeded], fn () => MlPersist.decode lim treeBomb)
      andalso okRealLie
    end

  (* 2. .rml tree bombs *)
  fun bomb2RmlTreeBombs () : bool =
    let
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      (* Cyclic child pointer: node 0 points leftChild=0 *)
      val cycBytes = mkRmlCartTreeBytes (2, [0], [1.0], [0], [0], [0.5])
      (* Out-of-bounds child pointer: leftChild=99 *)
      val oobBytes = mkRmlCartTreeBytes (2, [0, ~1, ~1], [1.0, 0.0, 0.0], [99, ~1, ~1], [2, ~1, ~1], [0.0, 0.1, 0.2])
      (* Depth > maxTreeDepth (64): chain of 65 internal nodes -> leaves at depth 65 *)
      val depthN = 65
      val nnDeep = 2 * depthN + 1
      val deepFeat = List.tabulate (nnDeep, fn i => if i = nnDeep - 1 orelse i mod 2 = 1 then ~1 else 0)
      val deepThr = List.tabulate (nnDeep, fn _ => 0.5)
      val deepLc = List.tabulate (nnDeep, fn i => if i = nnDeep - 1 orelse i mod 2 = 1 then ~1 else i + 1)
      val deepRc = List.tabulate (nnDeep, fn i => if i = nnDeep - 1 orelse i mod 2 = 1 then ~1 else i + 2)
      val deepVal = List.tabulate (nnDeep, fn _ => 0.1)
      val deepBytes = mkRmlCartTreeBytes (2, deepFeat, deepThr, deepLc, deepRc, deepVal)
      (* Negative feature index on internal node *)
      val negFeatBytes = mkRmlCartTreeBytes (2, [~2, ~1, ~1], [0.5, 0.0, 0.0], [1, ~1, ~1], [2, ~1, ~1], [0.0, 0.1, 0.2])
      (* NaN threshold and Inf weight *)
      val nanThrBytes = mkRmlCartTreeBytes (2, [0, ~1, ~1], [nanVal, 0.0, 0.0], [1, ~1, ~1], [2, ~1, ~1], [0.0, 0.1, 0.2])
      val infValBytes = mkRmlCartTreeBytes (2, [0, ~1, ~1], [0.5, 0.0, 0.0], [1, ~1, ~1], [2, ~1, ~1], [0.0, infVal, 0.2])

      (* Cyclic GBDT tree inside .rml *)
      val gbdtMeta =
        "{\"format\":\"rml\",\"model_type\":\"HistGbdtRegressor\",\"params\":{\"loss\":{\"kind\":\"squared_error\"},\"n_features\":2,\"n_nodes\":3,\"n_trees\":1},\"version\":1}"
      val gbdtSt = TensorSafetensors.encode {
        metadata = [],
        tensors = [
          ("base_score", DynTensor.F64 (T.fromList D.f64 ([1], [0.0]))),
          ("learning_rate", DynTensor.F64 (T.fromList D.f64 ([1], [0.1]))),
          ("gbdt_node_counts", DynTensor.I64 (T.fromList D.i64 ([1], [Int64.fromInt 3]))),
          ("gbdt_feature", DynTensor.I64 (T.fromList D.i64 ([3], List.map Int64.fromInt [0, 1, ~1]))),
          ("gbdt_threshold", DynTensor.F64 (T.fromList D.f64 ([3], [0.5, 0.5, 0.0]))),
          ("gbdt_default_left", DynTensor.U8 (T.fromList D.u8 ([3], [0w0, 0w0, 0w0]))),
          ("gbdt_left_child", DynTensor.I64 (T.fromList D.i64 ([3], List.map Int64.fromInt [1, 0, ~1]))),
          ("gbdt_right_child", DynTensor.I64 (T.fromList D.i64 ([3], List.map Int64.fromInt [2, 2, ~1]))),
          ("gbdt_gain", DynTensor.F64 (T.zeros D.f64 [3])),
          ("gbdt_cover", DynTensor.F64 (T.ones D.f64 [3])),
          ("gbdt_value", DynTensor.F64 (T.fromList D.f64 ([3], [0.0, 0.0, 1.0]))),
          ("gbdt_has_cat", DynTensor.U8 (T.fromList D.u8 ([3], [0w0, 0w0, 0w0]))),
          ("gbdt_cat_offsets", DynTensor.I64 (T.fromList D.i64 ([4], List.map Int64.fromInt [0, 0, 0, 0]))),
          ("gbdt_cat_values", DynTensor.I64 (T.fromList D.i64 ([0], [])))
        ]
      }
      val gbdtCycBytes = mkRmlRaw (gbdtMeta, gbdtSt)
    in
      expectMl ("rml-cart-cyclic", [E.InvalidFormat], fn () => MlPersist.decode lim cycBytes)
      andalso expectMl ("rml-cart-oob", [E.InvalidFormat], fn () => MlPersist.decode lim oobBytes)
      andalso expectMl ("rml-cart-depth-gt-64", [E.LimitExceeded], fn () => MlPersist.decode lim deepBytes)
      andalso expectMl ("rml-cart-neg-feature", [E.InvalidInput, E.InvalidFormat], fn () => MlPersist.decode lim negFeatBytes)
      andalso expectMl ("rml-cart-nan-threshold", [E.NonFiniteInput], fn () => MlPersist.decode lim nanThrBytes)
      andalso expectMl ("rml-cart-inf-weight", [E.NonFiniteInput], fn () => MlPersist.decode lim infValBytes)
      andalso expectMl ("rml-gbdt-cyclic", [E.InvalidFormat], fn () => MlPersist.decode lim gbdtCycBytes)
    end

  (* 3. XGBoost JSON tree bombs *)
  fun bomb3XgbTreeBombs () : bool =
    let
      val cycJson = mkXgbJson (2, 3, "[1,0,-1]", "[2,2,-1]", "[0,1,0]", "[1.0,2.0,0.5]", "[0.0,0.0,0.5]", "0.5")
      val oobJson = mkXgbJson (2, 3, "[1,99,-1]", "[2,-1,-1]", "[0,0,0]", "[1.0,0.1,0.2]", "[0.0,0.1,0.2]", "0.5")
      val depthN = 65
      val nnDeep = 2 * depthN + 1
      val deepLc = intArrayJson (List.tabulate (nnDeep, fn i => if i = nnDeep - 1 orelse i mod 2 = 1 then ~1 else i + 1))
      val deepRc = intArrayJson (List.tabulate (nnDeep, fn i => if i = nnDeep - 1 orelse i mod 2 = 1 then ~1 else i + 2))
      val deepSi = intArrayJson (List.tabulate (nnDeep, fn _ => 0))
      val deepSc = realArrayJson (List.tabulate (nnDeep, fn _ => "0.5"))
      val deepBw = realArrayJson (List.tabulate (nnDeep, fn _ => "0.0"))
      val deepJson = mkXgbJson (2, nnDeep, deepLc, deepRc, deepSi, deepSc, deepBw, "0.5")
      val negFeatJson = mkXgbJson (2, 3, "[1,-1,-1]", "[2,-1,-1]", "[-1,0,0]", "[0.5,0.1,0.2]", "[0.0,0.1,0.2]", "0.5")
      val nanThrJson = mkXgbJson (2, 3, "[1,-1,-1]", "[2,-1,-1]", "[0,0,0]", "[NaN,0.1,0.2]", "[0.0,0.1,0.2]", "0.5")
      val nanLeafJson = mkXgbJson (2, 3, "[1,-1,-1]", "[2,-1,-1]", "[0,0,0]", "[0.5,NaN,0.2]", "[0.0,0.1,0.2]", "0.5")
      val infWeightJson = mkXgbJson (2, 3, "[1,-1,-1]", "[2,-1,-1]", "[0,0,0]", "[0.5,0.1,0.2]", "[0.0,1e500,0.2]", "0.5")
      val infBaseJson = mkXgbJson (2, 3, "[1,-1,-1]", "[2,-1,-1]", "[0,0,0]", "[0.5,0.1,0.2]", "[0.0,0.1,0.2]", "1e500")
    in
      expectMl ("xgb-cyclic", [E.InvalidFormat], fn () => MlXgboostJson.decodeRegressor lim cycJson)
      andalso expectMl ("xgb-oob", [E.InvalidFormat], fn () => MlXgboostJson.decodeRegressor lim oobJson)
      andalso expectMl ("xgb-depth-gt-64", [E.LimitExceeded], fn () => MlXgboostJson.decodeRegressor lim deepJson)
      andalso expectMl ("xgb-neg-feature", [E.InvalidFormat], fn () => MlXgboostJson.decodeRegressor lim negFeatJson)
      andalso expectMl ("xgb-nan-threshold", [E.NonFiniteInput], fn () => MlXgboostJson.decodeRegressor lim nanThrJson)
      andalso expectMl ("xgb-nan-leaf", [E.NonFiniteInput], fn () => MlXgboostJson.decodeRegressor lim nanLeafJson)
      andalso expectMl ("xgb-inf-weight", [E.NonFiniteInput, E.InvalidFormat], fn () => MlXgboostJson.decodeRegressor lim infWeightJson)
      andalso expectMl ("xgb-inf-base-score", [E.NonFiniteInput, E.InvalidFormat], fn () => MlXgboostJson.decodeRegressor lim infBaseJson)
    end

  (* 4. Deeply nested JSON (> maxJsonDepth = 512) and PMML XML (> maxPmmlDepth = 512) *)
  fun bomb4DeepNesting () : bool =
    let
      val depth = 600
      val openArr = BombHarness.repeatStr ("[", depth)
      val closeArr = BombHarness.repeatStr ("]", depth)
      val deepRmlMeta =
        "{\"format\":\"rml\",\"model_type\":\"LabelEncoder\",\"params\":{\"classes\":" ^
        openArr ^ "\"a\"" ^ closeArr ^ "},\"version\":1}"
      val deepRmlBytes = mkRmlRaw (deepRmlMeta, Word8Vector.fromList [])
      val deepXgbJson = "{\"version\":[2,0,3],\"bomb\":" ^ openArr ^ "0" ^ closeArr ^ "}"
      val deepPmmlXml =
        "<PMML xmlns=\"http://www.dmg.org/PMML-4_4\" version=\"4.4\">" ^
        BombHarness.repeatStr ("<Node>", depth) ^ "<True/>" ^
        BombHarness.repeatStr ("</Node>", depth) ^ "</PMML>"
      val baseXmlLim = XmlConfig.defaultLimits
      val pmmlXmlLim : XmlConfig.limits = {
        maxInputBytes = #maxInputBytes baseXmlLim,
        maxElementDepth = SOME (#maxPmmlDepth lim),
        maxEntityDepth = #maxEntityDepth baseXmlLim,
        maxEntityExpansions = #maxEntityExpansions baseXmlLim,
        maxExpandedBytes = #maxExpandedBytes baseXmlLim,
        maxAttributes = #maxAttributes baseXmlLim,
        maxTokenBytes = #maxTokenBytes baseXmlLim,
        maxDtdStates = #maxDtdStates baseXmlLim
      }
      val pmmlXmlCfg = XmlConfig.withLimits pmmlXmlLim XmlConfig.default
    in
      expectMl ("rml-json-depth-600-inspect", [E.LimitExceeded], fn () => MlPersist.inspectHeader lim deepRmlBytes)
      andalso expectMl ("rml-json-depth-600-decode", [E.LimitExceeded], fn () => MlPersist.decode lim deepRmlBytes)
      andalso expectMl ("xgb-json-depth-600-reg", [E.LimitExceeded], fn () => MlXgboostJson.decodeRegressor lim deepXgbJson)
      andalso expectMl ("xgb-json-depth-600-cls", [E.LimitExceeded], fn () => MlXgboostJson.decodeClassifier lim deepXgbJson)
      andalso expectXmlLimit ("pmml-xml-depth-600", fn () => Xml.parseWith pmmlXmlCfg deepPmmlXml)
    end

  (* 5. Streaming LIBSVM sparse bombs via virtual ByteSource *)
  fun mkRepeatingLibsvmSource (firstLine : string, fillerLine : string,
                               totalBytes : IntInf.int, maxReadEnd : IntInf.int) : ByteSource.source =
    let
      val firstBytes = Byte.stringToBytes firstLine
      val fillBytes = Byte.stringToBytes fillerLine
      val fLen = Word8Vector.length firstBytes
      val rLen = Word8Vector.length fillBytes
    in
      ByteSource.fromReader {
        size = totalBytes,
        readAt = fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), maxReadEnd) then
            raise Fail "readSparseSource buffered beyond streaming limit!"
          else if IntInf.>= (off, totalBytes) then
            Word8Vector.fromList []
          else
            let
              val rem = IntInf.- (totalBytes, off)
              val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
              val start = IntInf.toInt off
            in
              Word8Vector.tabulate (takeN, fn i =>
                let val pos = start + i
                in
                  if pos < fLen then Word8Vector.sub (firstBytes, pos)
                  else Word8Vector.sub (fillBytes, (pos - fLen) mod rLen)
                end)
            end,
        close = fn () => ()
      }
    end

  fun bomb5LibsvmStreamingBombs () : bool =
    let
      val size128M = IntInf.fromInt (128 * 1024 * 1024)
      val size1G = IntInf.* (IntInf.fromInt 1024, IntInf.fromInt (1024 * 1024))
      val maxRead = IntInf.fromInt 262144
      val fill = "1 1:1.0\n"
      fun checkStream (nm, codes, curLim, firstLine, tot, maxR) =
        let
          val src = mkRepeatingLibsvmSource (firstLine, fill, tot, maxR)
          val ok = expectMl (nm, codes, fn () => MlLibsvm.readSparseSource curLim src)
          val () = ByteSource.close src
        in
          ok
        end
    in
      checkStream ("libsvm-index-0", [E.InvalidFormat], lim, "1 0:1.0\n", size128M, maxRead)
      andalso checkStream ("libsvm-index-neg", [E.InvalidFormat], lim, "1 -1:1.0\n", size128M, maxRead)
      andalso checkStream ("libsvm-index-2e9", [E.LimitExceeded], lim, "1 2000000000:1.0\n", size128M, maxRead)
      andalso checkStream ("libsvm-unsorted-idx", [E.InvalidFormat], lim, "1 5:1.0 2:2.0\n", size128M, maxRead)
      andalso checkStream ("libsvm-max-samples", [E.LimitExceeded], withMaxSamples (lim, 500), fill, size128M, maxRead)
      andalso checkStream ("libsvm-max-bytes", [E.LimitExceeded], lim, fill, size1G, IntInf.fromInt 0)
    end

  (* 6. PolynomialFeatures degree explosion (nFeatures = 500, degree = 6) *)
  fun bomb6PolyExplosion () : bool =
    let
      val x = T.zeros D.f64 [2, 500]
    in
      expectMl ("poly-500-deg6-full", [E.LimitExceeded],
        fn () => MlPreproc.fitPolynomialFeatures {degree = 6, interactionOnly = false, includeBias = true} x)
      andalso expectMl ("poly-500-deg6-interaction", [E.LimitExceeded],
        fn () => MlPreproc.fitPolynomialFeatures {degree = 6, interactionOnly = true, includeBias = true} x)
    end

  (* 7. NonFiniteInput fast-fail across 8 core estimators *)
  fun bomb7NonFiniteFastFail () : bool =
    let
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val xNan = T.fromList D.f64 ([6, 2], [
        1.0, 2.0,  2.0, nanVal,  3.0, 1.0,
        0.0, 1.0,  1.0, 0.0,     2.0, 2.0
      ])
      val xInf = T.fromList D.f64 ([6, 2], [
        1.0, 2.0,  2.0, infVal,  3.0, 1.0,
        0.0, 1.0,  1.0, 0.0,     2.0, 2.0
      ])
      val xClean = T.fromList D.f64 ([6, 2], [
        1.0, 2.0,  2.0, 3.0,  3.0, 1.0,
        0.0, 1.0,  1.0, 0.0,  2.0, 2.0
      ])
      val yReg = T.fromList D.f64 ([6], [1.0, 2.0, 3.0, 0.5, 1.5, 2.5])
      val yRegNan = T.fromList D.f64 ([6], [1.0, nanVal, 3.0, 0.5, 1.5, 2.5])
      val yCls = T.fromList D.i64 ([6], List.map Int64.fromInt [0, 0, 0, 1, 1, 1])

      val ridgeCfg = {alpha = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 100}
      val lassoCfg = {alpha = 0.1, fitIntercept = true, tol = 1.0e~6, maxIter = 100, positive = false}
      val kmCfg = {nClusters = 2, init = MlCluster.KMeansPlusPlus, algo = MlCluster.Elkan, nInit = 1, maxIter = 10, tol = 1.0e~4, seed = 0w1}
      val gmmCfg = {nComponents = 2, covType = MlCluster.FullCov, regCovar = 1.0e~4, tol = 1.0e~3, maxIter = 10, nInit = 1, seed = 0w1}
    in
      expectMl ("ridge-nan-x", [E.NonFiniteInput], fn () => MlLinear.fitRidge ridgeCfg (MlMatrix.Dense xNan, yReg))
      andalso expectMl ("ridge-inf-x", [E.NonFiniteInput], fn () => MlLinear.fitRidge ridgeCfg (MlMatrix.Dense xInf, yReg))
      andalso expectMl ("ridge-nan-y", [E.NonFiniteInput], fn () => MlLinear.fitRidge ridgeCfg (MlMatrix.Dense xClean, yRegNan))
      andalso expectMl ("lasso-nan-x", [E.NonFiniteInput], fn () => MlLinear.fitLasso lassoCfg (xNan, yReg))
      andalso expectMl ("lasso-inf-x", [E.NonFiniteInput], fn () => MlLinear.fitLasso lassoCfg (xInf, yReg))
      andalso expectMl ("logistic-nan-x", [E.NonFiniteInput], fn () => MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xNan, yCls))
      andalso expectMl ("logistic-inf-x", [E.NonFiniteInput], fn () => MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense xInf, yCls))
      andalso expectMl ("svc-nan-x", [E.NonFiniteInput], fn () => MlSvm.fitSvc MlSvm.defaultSvcConfig (xNan, yCls))
      andalso expectMl ("svc-inf-x", [E.NonFiniteInput], fn () => MlSvm.fitSvc MlSvm.defaultSvcConfig (xInf, yCls))
      andalso expectMl ("pca-nan-x", [E.NonFiniteInput], fn () => MlDimReduce.fitPca MlDimReduce.defaultPcaConfig xNan)
      andalso expectMl ("pca-inf-x", [E.NonFiniteInput], fn () => MlDimReduce.fitPca MlDimReduce.defaultPcaConfig xInf)
      andalso expectMl ("kmeans-nan-x", [E.NonFiniteInput], fn () => MlCluster.fitKMeans kmCfg xNan)
      andalso expectMl ("kmeans-inf-x", [E.NonFiniteInput], fn () => MlCluster.fitKMeans kmCfg xInf)
      andalso expectMl ("gmm-nan-x", [E.NonFiniteInput], fn () => MlCluster.fitGmm gmmCfg xNan)
      andalso expectMl ("gmm-inf-x", [E.NonFiniteInput], fn () => MlCluster.fitGmm gmmCfg xInf)
      andalso expectMl ("gpr-nan-x", [E.NonFiniteInput], fn () => MlGp.fitGpr MlGp.defaultGprConfig (xNan, yReg))
      andalso expectMl ("gpr-inf-x", [E.NonFiniteInput], fn () => MlGp.fitGpr MlGp.defaultGprConfig (xInf, yReg))
      andalso expectMl ("gpr-nan-y", [E.NonFiniteInput], fn () => MlGp.fitGpr MlGp.defaultGprConfig (xClean, yRegNan))
    end

  (* 8. Bounded-memory streaming 50,000+ rows:
        virtual ByteSource -> MlLibsvm.readSparseSource -> MlLinear.partialFitSgdClassifier *)
  fun bomb8Stream50kSparseSgd () : bool =
    let
      val nRows = 51200
      val row0 = Byte.stringToBytes "0 1:1.0 3:0.5\n"
      val row1 = Byte.stringToBytes "1 2:1.0 4:0.5\n"
      val rLen = Word8Vector.length row0
      val totalBytes = IntInf.fromInt (nRows * rLen)
      val src = ByteSource.fromReader {
        size = totalBytes,
        readAt = fn (off, len) =>
          if IntInf.>= (off, totalBytes) then Word8Vector.fromList []
          else
            let
              val rem = IntInf.- (totalBytes, off)
              val takeN = if IntInf.< (IntInf.fromInt len, rem) then len else IntInf.toInt rem
              val start = IntInf.toInt off
            in
              Word8Vector.tabulate (takeN, fn i =>
                let
                  val pos = start + i
                  val rowIdx = pos div rLen
                  val colPos = pos mod rLen
                in
                  if rowIdx mod 2 = 0 then Word8Vector.sub (row0, colPos)
                  else Word8Vector.sub (row1, colPos)
                end)
            end,
        close = fn () => ()
      }
      val {x, y, nFeatures} = MlLibsvm.readSparseSource lim src
      val () = ByteSource.close src
      val yRv = T.toRealVector (T.contiguous y)
      val cls = T.fromList D.i64 ([2], [Int64.fromInt 0, Int64.fromInt 1])
      val sgdCfg : MlLinear.sgd_config = {
        loss = MlLinear.SgdLogLoss,
        penalty = MlLinear.PenaltyL2,
        alpha = 1.0e~4,
        eta0 = 0.05,
        learningRate = "constant",
        fitIntercept = true,
        maxIter = 1,
        tol = 0.0,
        seed = 0w17
      }
      val batchSize = 1024
      fun trainBatches (start : int, modelOpt : MlLinear.sgd_classifier_model option) : MlLinear.sgd_classifier_model =
        if start >= nRows then valOf modelOpt
        else
          let
            val cnt = Int.min (batchSize, nRows - start)
            val idxVec = Vector.tabulate (cnt, fn i => start + i)
            val xb = SparseMat.sliceRows (x, idxVec)
            val yb = T.fromVector D.i64 ([cnt], Vector.tabulate (cnt, fn i =>
              Int64.fromInt (Real.round (RealVector.sub (yRv, start + i)))))
            val m' = MlLinear.partialFitSgdClassifier sgdCfg modelOpt {x = MlMatrix.Sparse xb, y = yb, classes = SOME cls}
          in
            trainBatches (start + cnt, SOME m')
          end
      val fitted = trainBatches (0, NONE)
      val probe = SparseMat.fromTriplets TensorDtype.f64 {
        rows = 2,
        cols = nFeatures,
        entries = [(0, 0, 1.0), (0, 2, 0.5), (1, 1, 1.0), (1, 3, 0.5)]
      }
      val preds = T.toList (MlLinear.predictSgdClassifier fitted (MlMatrix.Sparse probe))
    in
      SparseMat.rows x = nRows
      andalso nFeatures = 4
      andalso preds = [Int64.fromInt 0, Int64.fromInt 1]
    end

  (* 9. Bounded-memory incremental 50,000+ rows:
        partialFitIncrementalPca + partialFitMiniBatchKMeans *)
  fun bomb9Incremental50kIpcaAndMiniBatchKMeans () : bool =
    let
      val nBatches = 100
      val batchSize = 512
      val p = 6
      val ipcaCfg : MlDimReduce.ipca_config = {nComponents = SOME 2, batchSize = SOME batchSize, whiten = false}
      val mbCfg : MlCluster.minibatch_config = {
        nClusters = 2,
        batchSize = batchSize,
        maxIter = 1,
        tol = 0.0,
        maxNoImprovement = 10,
        reassignmentRatio = 0.01,
        seed = 0w9
      }
      fun makeBatch (b : int) : T.f64 =
        let
          val rv = RealVector.tabulate (batchSize * p, fn idx =>
            let
              val r = idx div p
              val c = idx mod p
              val sign = if (b * batchSize + r) mod 2 = 0 then 1.0 else ~1.0
              val jitter = Real.fromInt ((r mod 7) - 3) * 0.05
            in
              if c = 0 then sign * 4.0 + jitter
              else if c = 1 then sign * 2.0 - jitter
              else jitter * 0.5
            end)
        in
          T.fromRealVector ([batchSize, p], rv)
        end
      fun step (b : int, ipcaOpt : MlDimReduce.ipca_model option, mbOpt : MlCluster.kmeans_model option) =
        if b >= nBatches then (valOf ipcaOpt, valOf mbOpt)
        else
          let
            val xb = makeBatch b
            val ipca' = MlDimReduce.partialFitIncrementalPca ipcaCfg ipcaOpt xb
            val mb' = MlCluster.partialFitMiniBatchKMeans mbCfg mbOpt xb
          in
            step (b + 1, SOME ipca', SOME mb')
          end
      val (ipcaModel, mbModel) = step (0, NONE, NONE)
      val ipcaMeta = MlDimReduce.ipcaInfo ipcaModel
      val kmMeta = MlCluster.kmeansInfo mbModel
      val probe = makeBatch 0
      val proj = MlDimReduce.transformIncrementalPca ipcaModel probe
    in
      #nSamplesSeen ipcaMeta = nBatches * batchSize
      andalso #nComponents ipcaMeta = 2
      andalso T.shape proj = [batchSize, 2]
      andalso T.shape (#centers kmMeta) = [2, p]
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "ml-bomb-bound",
      checks = [
        ("rml-header-limits", bomb1RmlHeaderLimits),
        ("rml-tree-bombs", bomb2RmlTreeBombs),
        ("xgb-json-tree-bombs", bomb3XgbTreeBombs),
        ("deep-json-and-xml-nesting", bomb4DeepNesting),
        ("libsvm-streaming-bombs", bomb5LibsvmStreamingBombs),
        ("poly-degree-explosion", bomb6PolyExplosion),
        ("non-finite-fast-fail", bomb7NonFiniteFastFail),
        ("streaming-50k-sparse-sgd", bomb8Stream50kSparseSgd),
        ("incremental-50k-ipca-mbkmeans", bomb9Incremental50kIpcaAndMiniBatchKMeans)
      ]
    }
end

val () = MlBombBound.main ()
