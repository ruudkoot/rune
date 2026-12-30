(* Official XGBoost JSON model interchange (`MlGbdt.regressor_model` and
   `MlGbdt.classifier_model`) with pre-allocation `MlError.limits`, nesting depth,
   and tree acyclicity verification.

   Implements: ML_XGBOOST_JSON *)
structure MlXgboostJson :> ML_XGBOOST_JSON =
struct
  val xgbLeafChild : int = ~1
  val xgbRootParent : int = 2147483647

  (* ---- Numeric Formatting & Parsing Helpers ---- *)

  fun ensureFloatLexeme (s : string) : string =
    let
      val n = String.size s
      val s1 = if n > 0 andalso String.sub (s, n - 1) = #"." then s ^ "0" else s
    in
      if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s1 then s1
      else s1 ^ ".0"
    end

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      MlError.fail (MlError.NonFiniteInput, "cannot encode non-finite real to XGBoost JSON")
    else if Real.== (x, 0.0) then "0.0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 17)) x
        val s = String.map (fn #"~" => #"-" | c => c) raw
      in
        ensureFloatLexeme s
      end

  fun fmtBaseScore (x : real) : string =
    if not (Real.isFinite x) then
      MlError.fail (MlError.NonFiniteInput, "cannot encode non-finite real to XGBoost JSON")
    else if Real.== (x, 0.0) then "0.0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 8)) x
        val s = String.map (fn #"~" => #"-" | c => c) raw
      in
        ensureFloatLexeme s
      end

  fun jsonReal (x : real) : Json.value =
    Json.Number (fmtReal x)

  fun trimStr (s : string) : string =
    let
      val ss = Substring.full s
      val ss1 = Substring.dropl Char.isSpace ss
      val ss2 = Substring.dropr Char.isSpace ss1
    in
      Substring.string ss2
    end

  fun validateLimits (lim : MlError.limits) : unit =
    let
      fun chkNonNeg (name : string, v : int) : unit =
        if v < 0 then
          MlError.fail (MlError.InvalidConfig, "MlLimits." ^ name ^ " cannot be negative")
        else ()
    in
      chkNonNeg ("maxSamples", #maxSamples lim);
      chkNonNeg ("maxFeatures", #maxFeatures lim);
      chkNonNeg ("maxClasses", #maxClasses lim);
      chkNonNeg ("maxTrees", #maxTrees lim);
      chkNonNeg ("maxTreeDepth", #maxTreeDepth lim);
      chkNonNeg ("maxNodes", #maxNodes lim);
      chkNonNeg ("maxSupportVectors", #maxSupportVectors lim);
      chkNonNeg ("maxBins", #maxBins lim);
      chkNonNeg ("maxClusters", #maxClusters lim);
      chkNonNeg ("maxComponents", #maxComponents lim);
      chkNonNeg ("maxIter", #maxIter lim);
      chkNonNeg ("maxJsonDepth", #maxJsonDepth lim);
      chkNonNeg ("maxPmmlDepth", #maxPmmlDepth lim);
      if IntInf.< (#maxBytes lim, IntInf.fromInt 0) then
        MlError.fail (MlError.InvalidConfig, "MlLimits.maxBytes cannot be negative")
      else ()
    end

  fun isAsciiDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun isSpecialNonFinite (s : string) : bool =
    let val sl = String.map Char.toLower s
    in
      sl = "nan" orelse sl = "+nan" orelse sl = "-nan"
      orelse sl = "inf" orelse sl = "+inf" orelse sl = "-inf"
      orelse sl = "infinity" orelse sl = "+infinity" orelse sl = "-infinity"
    end

  fun normalizeAsciiReal (t : string) : string option =
    let
      val n = String.size t
      fun scanDigits i =
        if i < n andalso isAsciiDigit (String.sub (t, i)) then scanDigits (i + 1)
        else i
    in
      if n = 0 then NONE
      else
        let
          val i0 =
            let val c = String.sub (t, 0)
            in if c = #"+" orelse c = #"-" then 1 else 0 end
          val i1 = scanDigits i0
          val nInt = i1 - i0
          val (dotPos, i2, nFrac) =
            if i1 < n andalso String.sub (t, i1) = #"." then
              let val j = scanDigits (i1 + 1)
              in (i1, j, j - (i1 + 1)) end
            else (~1, i1, 0)
        in
          if nInt + nFrac = 0 then NONE
          else
            let
              val okExp =
                if i2 = n then true
                else
                  let val c = String.sub (t, i2)
                  in
                    if c = #"e" orelse c = #"E" then
                      let
                        val e0 =
                          if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"+" orelse String.sub (t, i2 + 1) = #"-")
                          then i2 + 2
                          else i2 + 1
                        val e1 = scanDigits e0
                      in
                        e1 > e0 andalso e1 = n
                      end
                    else false
                  end
            in
              if not okExp then NONE
              else if dotPos >= 0 andalso nFrac = 0 then
                SOME (String.substring (t, 0, dotPos + 1) ^ "0" ^ String.extract (t, dotPos + 1, NONE))
              else SOME t
            end
        end
    end

  fun isAsciiInt (t : string) : bool =
    let
      val n = String.size t
      fun allDigits i =
        if i >= n then true
        else isAsciiDigit (String.sub (t, i)) andalso allDigits (i + 1)
    in
      if n = 0 then false
      else
        let val c = String.sub (t, 0)
        in
          if c = #"+" orelse c = #"-" then n >= 2 andalso allDigits 1
          else allDigits 0
        end
    end

  fun parseRealStr (label : string, s : string) : real =
    let
      val t = trimStr s
    in
      if isSpecialNonFinite t then
        MlError.fail (MlError.NonFiniteInput, label ^ " must be finite")
      else
        case normalizeAsciiReal t of
          NONE => MlError.fail (MlError.InvalidFormat, "invalid numeric string for " ^ label ^ ": '" ^ s ^ "'")
        | SOME norm =>
            (case Real.scan Substring.getc (Substring.full norm) of
               SOME (r, rem) =>
                 if not (Substring.isEmpty rem) then
                   MlError.fail (MlError.InvalidFormat, "invalid numeric string for " ^ label ^ ": '" ^ s ^ "'")
                 else if Real.isFinite r then r
                 else MlError.fail (MlError.NonFiniteInput, label ^ " must be finite")
             | NONE => MlError.fail (MlError.InvalidFormat, "invalid numeric string for " ^ label ^ ": '" ^ s ^ "'"))
    end

  fun parseBaseScores (lim : MlError.limits, v : Json.value) : real list =
    let
      val maxItems = Int.max (1, #maxClasses lim)
    in
      case v of
        Json.Number _ =>
          (case Json.toReal v of
             SOME r =>
               if Real.isFinite r then [r]
               else MlError.fail (MlError.NonFiniteInput, "base_score must be finite")
           | NONE => MlError.fail (MlError.InvalidFormat, "invalid base_score number"))
      | Json.Array xs =>
          let
            val nItems = List.length xs
            val () =
              if nItems = 0 then MlError.fail (MlError.InvalidFormat, "empty base_score array")
              else if nItems > maxItems then
                MlError.fail (MlError.LimitExceeded, "base_score array exceeds maxClasses")
              else ()
          in
            List.map (fn el =>
              case Json.toReal el of
                SOME r =>
                  if Real.isFinite r then r
                  else MlError.fail (MlError.NonFiniteInput, "base_score element must be finite")
              | NONE => MlError.fail (MlError.InvalidFormat, "invalid base_score array element")) xs
          end
      | Json.String s =>
          let
            val t = trimStr s
            val n = String.size t
          in
            if n >= 2 andalso String.sub (t, 0) = #"[" andalso String.sub (t, n - 1) = #"]" then
              let
                val inner = String.substring (t, 1, n - 2)
                val parts = String.fields (fn c => c = #",") inner
                val nItems = List.length parts
                val () =
                  if nItems = 0 then MlError.fail (MlError.InvalidFormat, "empty base_score vector")
                  else if nItems > maxItems then
                    MlError.fail (MlError.LimitExceeded, "base_score vector exceeds maxClasses")
                  else ()
              in
                List.map (fn p => parseRealStr ("base_score", p)) parts
              end
            else
              [parseRealStr ("base_score", t)]
          end
      | _ => MlError.fail (MlError.InvalidFormat, "invalid base_score value")
    end

  fun parseParamInt (label : string, obj : Json.value, key : string) : int =
    case Json.getField (key, obj) of
      NONE => MlError.fail (MlError.InvalidFormat, "missing field '" ^ key ^ "'")
    | SOME (Json.Number s) =>
        let val t = trimStr s
        in
          if isAsciiInt t then
            ((case Int.scan StringCvt.DEC Substring.getc (Substring.full t) of
                SOME (n, rem) =>
                  if Substring.isEmpty rem then n
                  else MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer")
              | NONE => MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer"))
             handle Overflow =>
               MlError.fail (MlError.LimitExceeded, label ^ " '" ^ key ^ "' overflows int"))
          else
            (case Json.toInt (Json.Number s) of
               SOME n2 => n2
             | NONE =>
                 (case Json.toIntInf (Json.Number s) of
                    SOME _ => MlError.fail (MlError.LimitExceeded, label ^ " '" ^ key ^ "' overflows int")
                  | NONE => MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer")))
        end
    | SOME (Json.String s) =>
        let val t = trimStr s
        in
          if not (isAsciiInt t) then
            MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer string")
          else
            ((case Int.scan StringCvt.DEC Substring.getc (Substring.full t) of
                SOME (n, rem) =>
                  if Substring.isEmpty rem then n
                  else MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer string")
              | NONE => MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer string"))
             handle Overflow =>
               MlError.fail (MlError.LimitExceeded, label ^ " '" ^ key ^ "' overflows int"))
        end
    | SOME _ => MlError.fail (MlError.InvalidFormat, label ^ " '" ^ key ^ "' must be an integer or integer string")

  fun parseParamRealOpt (obj : Json.value, key : string) : real option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME (Json.String s) => SOME (parseRealStr (key, s))
    | SOME (v as Json.Number _) =>
        (case Json.toReal v of
           SOME r =>
             if Real.isFinite r then SOME r
             else MlError.fail (MlError.NonFiniteInput, key ^ " must be finite")
         | NONE => MlError.fail (MlError.InvalidFormat, "invalid number for " ^ key))
    | SOME _ => MlError.fail (MlError.InvalidFormat, "invalid value for " ^ key)

  fun reqField (obj : Json.value, key : string) : Json.value =
    case Json.getField (key, obj) of
      SOME v => v
    | NONE => MlError.fail (MlError.InvalidFormat, "missing XGBoost JSON field '" ^ key ^ "'")

  fun reqObject (obj : Json.value, key : string) : Json.value =
    let val v = reqField (obj, key)
    in
      case Json.toObject v of
        SOME _ => v
      | NONE => MlError.fail (MlError.InvalidFormat, "XGBoost JSON field '" ^ key ^ "' must be an object")
    end

  fun reqArray (obj : Json.value, key : string) : Json.value list =
    case Json.toArray (reqField (obj, key)) of
      SOME xs => xs
    | NONE => MlError.fail (MlError.InvalidFormat, "XGBoost JSON field '" ^ key ^ "' must be an array")

  fun optIntArray (obj : Json.value, key : string) : int vector option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME v =>
        (case Json.toArray v of
           NONE => MlError.fail (MlError.InvalidFormat, "XGBoost JSON field '" ^ key ^ "' must be an array")
         | SOME xs =>
             SOME (Vector.fromList (List.map (fn el =>
               case Json.toInt el of
                 SOME n => n
               | NONE => MlError.fail (MlError.InvalidFormat, "non-integer element in '" ^ key ^ "'")) xs)))

  fun reqIntVector (obj : Json.value, key : string) : int vector =
    case optIntArray (obj, key) of
      SOME v => v
    | NONE => MlError.fail (MlError.InvalidFormat, "missing XGBoost JSON array '" ^ key ^ "'")

  fun reqRealOrNanVector (obj : Json.value, key : string) : real vector =
    let
      val xs = reqArray (obj, key)
    in
      Vector.fromList (List.map (fn el =>
        case el of
          Json.Null => 0.0 / 0.0
        | Json.Number s =>
            let val sl = String.map Char.toLower (trimStr s)
            in
              if sl = "nan" orelse sl = "+nan" orelse sl = "-nan" then 0.0 / 0.0
              else
                case Json.toReal el of
                  SOME r => r
                | NONE => MlError.fail (MlError.InvalidFormat, "non-numeric element in '" ^ key ^ "'")
            end
        | _ => MlError.fail (MlError.InvalidFormat, "non-numeric element in '" ^ key ^ "'")) xs)
    end

  fun optRealVector (obj : Json.value, key : string) : real vector option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME v =>
        (case Json.toArray v of
           NONE => MlError.fail (MlError.InvalidFormat, "XGBoost JSON field '" ^ key ^ "' must be an array")
         | SOME xs =>
             SOME (Vector.fromList (List.map (fn el =>
               case Json.toReal el of
                 SOME r =>
                   if Real.isFinite r then r
                   else MlError.fail (MlError.NonFiniteInput, "non-finite entry in '" ^ key ^ "'")
               | NONE => MlError.fail (MlError.InvalidFormat, "non-numeric element in '" ^ key ^ "'")) xs)))

  (* ---- Encoding Trees to XGBoost JSON ---- *)

  fun encodeTree (tIdx : int, nFeatures : int, lr : real, leafShift : real, t : MlGbdt.gbdt_tree) : Json.value =
    let
      val nodes = #nodes t
      val nn = Vector.length nodes
      val parents = Array.array (nn, xgbRootParent)
      val lcArr = Array.array (nn, xgbLeafChild)
      val rcArr = Array.array (nn, xgbLeafChild)
      val splitIdxArr = Array.array (nn, 0)
      val splitCondArr = Array.array (nn, 0.0)
      val defLeftArr = Array.array (nn, 0)
      val splitTypeArr = Array.array (nn, 0)
      val baseWArr = Array.array (nn, 0.0)
      val sumHessArr = Array.array (nn, 0.0)
      val lossChgArr = Array.array (nn, 0.0)
      val catNodesRev = ref ([] : int list)
      val catSegsRev = ref ([] : int list)
      val catSizesRev = ref ([] : int list)
      val catFlatRev = ref ([] : int list)
      val catOff = ref 0

      fun fillNode u =
        if u >= nn then ()
        else
          let
            val nd = Vector.sub (nodes, u)
            val f = #feature nd
          in
            Array.update (sumHessArr, u, #cover nd);
            if f = ~1 then
              let
                val vScaled = lr * #value nd + leafShift
              in
                Array.update (lcArr, u, xgbLeafChild);
                Array.update (rcArr, u, xgbLeafChild);
                Array.update (splitIdxArr, u, 0);
                Array.update (splitCondArr, u, vScaled);
                Array.update (defLeftArr, u, 0);
                Array.update (splitTypeArr, u, 0);
                Array.update (baseWArr, u, vScaled);
                Array.update (lossChgArr, u, 0.0)
              end
            else
              let
                val lc = #leftChild nd
                val rc = #rightChild nd
                val () = Array.update (parents, lc, u)
                val () = Array.update (parents, rc, u)
                val () = Array.update (splitIdxArr, u, f)
                val () = Array.update (baseWArr, u, lr * #value nd)
                val () = Array.update (lossChgArr, u, #gain nd)
              in
                case #catLeft nd of
                  NONE =>
                    (Array.update (lcArr, u, lc);
                     Array.update (rcArr, u, rc);
                     Array.update (splitCondArr, u, #threshold nd);
                     Array.update (defLeftArr, u, if #defaultLeft nd then 1 else 0);
                     Array.update (splitTypeArr, u, 0))
                | SOME cats =>
                    (* In XGBoost JSON, categories go to right_children; swap children and flip default_left. *)
                    let
                      val nCats = List.length cats
                    in
                      if nCats = 0 then
                        MlError.fail (MlError.InvalidFormat, "categorical split cannot have empty category list")
                      else
                        (Array.update (lcArr, u, rc);
                         Array.update (rcArr, u, lc);
                         Array.update (splitCondArr, u, 0.0);
                         Array.update (defLeftArr, u, if #defaultLeft nd then 0 else 1);
                         Array.update (splitTypeArr, u, 1);
                         catNodesRev := u :: !catNodesRev;
                         catSegsRev := !catOff :: !catSegsRev;
                         catSizesRev := nCats :: !catSizesRev;
                         List.app (fn c => catFlatRev := c :: !catFlatRev) cats;
                         catOff := !catOff + nCats)
                    end
              end;
            fillNode (u + 1)
          end

      val () = fillNode 0

      fun arrToIntJson a =
        Json.Array (List.tabulate (Array.length a, fn i => Json.int (Array.sub (a, i))))
      fun arrToRealJson a =
        Json.Array (List.tabulate (Array.length a, fn i => jsonReal (Array.sub (a, i))))
      fun listToIntJson xs =
        Json.Array (List.map Json.int xs)
    in
      Json.Object [
        ("id", Json.int tIdx),
        ("tree_param", Json.Object [
          ("num_deleted", Json.String "0"),
          ("num_feature", Json.String (Int.toString nFeatures)),
          ("num_nodes", Json.String (Int.toString nn)),
          ("size_leaf_vector", Json.String "1")
        ]),
        ("left_children", arrToIntJson lcArr),
        ("right_children", arrToIntJson rcArr),
        ("parents", arrToIntJson parents),
        ("split_indices", arrToIntJson splitIdxArr),
        ("split_conditions", arrToRealJson splitCondArr),
        ("default_left", arrToIntJson defLeftArr),
        ("split_type", arrToIntJson splitTypeArr),
        ("base_weights", arrToRealJson baseWArr),
        ("sum_hessian", arrToRealJson sumHessArr),
        ("loss_changes", arrToRealJson lossChgArr),
        ("categories", listToIntJson (List.rev (!catFlatRev))),
        ("categories_nodes", listToIntJson (List.rev (!catNodesRev))),
        ("categories_segments", listToIntJson (List.rev (!catSegsRev))),
        ("categories_sizes", listToIntJson (List.rev (!catSizesRev)))
      ]
    end

  fun buildLearnerJson {
      nFeatures : int,
      numClassParam : int,
      baseScoreStr : string,
      objJson : Json.value,
      treeInfo : int list,
      treeObjs : Json.value list,
      extraAttrs : (string * Json.value) list
    } : string =
    let
      val nTrees = List.length treeObjs
      val doc = Json.Object [
        ("version", Json.Array [Json.int 2, Json.int 0, Json.int 3]),
        ("learner", Json.Object [
          ("attributes", Json.Object extraAttrs),
          ("feature_names", Json.Array []),
          ("feature_types", Json.Array []),
          ("learner_model_param", Json.Object [
            ("base_score", Json.String baseScoreStr),
            ("boost_from_average", Json.String "1"),
            ("num_class", Json.String (Int.toString numClassParam)),
            ("num_feature", Json.String (Int.toString nFeatures)),
            ("num_target", Json.String "1")
          ]),
          ("objective", objJson),
          ("gradient_booster", Json.Object [
            ("name", Json.String "gbtree"),
            ("model", Json.Object [
              ("gbtree_model_param", Json.Object [
                ("num_parallel_tree", Json.String "1"),
                ("num_trees", Json.String (Int.toString nTrees))
              ]),
              ("tree_info", Json.Array (List.map Json.int treeInfo)),
              ("trees", Json.Array treeObjs)
            ])
          ])
        ])
      ]
    in
      Json.encode doc
      handle JsonPos.JsonError err =>
        MlError.fail (MlError.InvalidFormat, "XGBoost JSON encoding failed: " ^ #message err)
    end

  fun encodeRegressor (model : MlGbdt.regressor_model) : string =
    let
      val {baseScore, trees, nFeatures, learningRate, loss} = MlGbdt.regressorTrees model
      val (objJson, bsStr, tree0Shift) =
        case loss of
          MlGbdt.SquaredError =>
            let
              val s = fmtBaseScore baseScore
              val b32 = parseRealStr ("base_score", s)
            in
              (Json.Object [("name", Json.String "reg:squarederror"),
                            ("reg_loss_param", Json.Object [("scale_pos_weight", Json.String "1")])],
               s, baseScore - b32)
            end
        | MlGbdt.AbsoluteError =>
            let
              val s = fmtBaseScore baseScore
              val b32 = parseRealStr ("base_score", s)
            in
              (Json.Object [("name", Json.String "reg:absoluteerror")],
               s, baseScore - b32)
            end
        | MlGbdt.Huber d =>
            let
              val s = fmtBaseScore baseScore
              val b32 = parseRealStr ("base_score", s)
            in
              (Json.Object [("name", Json.String "reg:pseudohubererror"),
                            ("pseudo_huber_param", Json.Object [("huber_slope", Json.String (fmtReal d))])],
               s, baseScore - b32)
            end
        | MlGbdt.Quantile a =>
            let
              val s = fmtBaseScore baseScore
              val b32 = parseRealStr ("base_score", s)
            in
              (Json.Object [("name", Json.String "reg:quantileerror"),
                            ("quantile_loss_param", Json.Object [("quantile_alpha", Json.String (fmtReal a))])],
               s, baseScore - b32)
            end
        | MlGbdt.Poisson =>
            let
              val () =
                if not (Real.isFinite baseScore) then
                  MlError.fail (MlError.NonFiniteInput, "cannot encode non-finite Poisson baseScore")
                else ()
              val rawExp = Math.exp baseScore
              val safeExp =
                if not (Real.isFinite rawExp) then 1.0
                else if rawExp <= 0.0 then 1.0e~30
                else rawExp
              val s = fmtBaseScore safeExp
              val b32 = parseRealStr ("base_score", s)
              val rem = baseScore - Math.ln b32
            in
              (Json.Object [("name", Json.String "count:poisson"),
                            ("poisson_regression_param", Json.Object [("max_delta_step", Json.String "0.7")])],
               s, rem)
            end
        | _ =>
            MlError.fail (MlError.UnsupportedOperation,
              "XGBoost JSON regressor export does not support this loss function")
      val nTrees = Vector.length trees
      val treeInfo = List.tabulate (nTrees, fn _ => 0)
      val treeObjs = List.tabulate (nTrees, fn i =>
        encodeTree (i, nFeatures, learningRate, if i = 0 then tree0Shift else 0.0, Vector.sub (trees, i)))
    in
      buildLearnerJson {
        nFeatures = nFeatures,
        numClassParam = 0,
        baseScoreStr = bsStr,
        objJson = objJson,
        treeInfo = treeInfo,
        treeObjs = treeObjs,
        extraAttrs = []
      }
    end

  fun encodeClassifier (model : MlGbdt.classifier_model) : string =
    let
      val {classes, baseScores, trees, nFeatures, learningRate} = MlGbdt.classifierTrees model
      val k = Tensor.size classes
      val nTrees = Vector.length trees
      val isDefaultClasses =
        let
          val cv = Tensor.toVector classes
          fun lp i =
            if i >= k then true
            else Int64.toInt (Vector.sub (cv, i)) = i andalso lp (i + 1)
                 handle Overflow => false
        in lp 0 end
      val clsAttr =
        if isDefaultClasses then []
        else
          let
            val cv = Tensor.toVector classes
            val s = String.concatWith "," (List.tabulate (k, fn i =>
              let
                val v = Vector.sub (cv, i)
                val str = Int64.toString v
              in
                String.map (fn #"~" => #"-" | c => c) str
              end))
          in
            [("rune_classes", Json.String s)]
          end
    in
      if k = 2 then
        let
          val b0 = Vector.sub (baseScores, 0)
          val sigB =
            if b0 >= 0.0 then 1.0 / (1.0 + Math.exp (~b0))
            else let val e = Math.exp b0 in e / (1.0 + e) end
          val p0 = Real.max (1.0e~15, Real.min (1.0 - 1.0e~15, sigB))
          val bsStr = fmtBaseScore p0
          val p32 = Real.max (1.0e~15, Real.min (1.0 - 1.0e~15, parseRealStr ("base_score", bsStr)))
          val tree0Shift = b0 - Math.ln (p32 / (1.0 - p32))
          val treeInfo = List.tabulate (nTrees, fn _ => 0)
          val treeObjs = List.tabulate (nTrees, fn i =>
            encodeTree (i, nFeatures, learningRate, if i = 0 then tree0Shift else 0.0, Vector.sub (trees, i)))
          val objJson = Json.Object [
            ("name", Json.String "binary:logistic"),
            ("reg_loss_param", Json.Object [("scale_pos_weight", Json.String "1")])
          ]
        in
          buildLearnerJson {
            nFeatures = nFeatures,
            numClassParam = 0,
            baseScoreStr = bsStr,
            objJson = objJson,
            treeInfo = treeInfo,
            treeObjs = treeObjs,
            extraAttrs = clsAttr
          }
        end
      else
        let
          val treeInfo = List.tabulate (nTrees, fn i => i mod k)
          (* Shift round-0 trees by (baseScores[c] - 0.5) so multi:softprob base_score="0.5" preserves exact margins *)
          val treeObjs = List.tabulate (nTrees, fn i =>
            let
              val shift =
                if i < k then Vector.sub (baseScores, i) - 0.5
                else 0.0
            in
              encodeTree (i, nFeatures, learningRate, shift, Vector.sub (trees, i))
            end)
          val objJson = Json.Object [
            ("name", Json.String "multi:softprob"),
            ("softmax_multiclass_param", Json.Object [("num_class", Json.String (Int.toString k))])
          ]
        in
          buildLearnerJson {
            nFeatures = nFeatures,
            numClassParam = k,
            baseScoreStr = "0.5",
            objJson = objJson,
            treeInfo = treeInfo,
            treeObjs = treeObjs,
            extraAttrs = clsAttr
          }
        end
    end

  (* ---- Decoding XGBoost JSON ---- *)

  fun parseAndCheckTree (lim : MlError.limits, nFeatures : int, tJson : Json.value,
                         cumNodesRef : int ref) : MlGbdt.gbdt_tree =
    let
      val tParam = reqObject (tJson, "tree_param")
      val () =
        case Json.getField ("size_leaf_vector", tParam) of
          NONE => ()
        | SOME _ =>
            let val slv = parseParamInt ("tree_param", tParam, "size_leaf_vector")
            in
              if slv <> 0 andalso slv <> 1 then
                MlError.fail (MlError.UnsupportedOperation,
                  "XGBoost vector leaves (size_leaf_vector=" ^ Int.toString slv ^ ") are not supported")
              else ()
            end
      val nn = parseParamInt ("tree_param", tParam, "num_nodes")
      val () =
        if nn <= 0 then
          MlError.fail (MlError.InvalidFormat, "XGBoost tree num_nodes must be >= 1")
        else if nn > #maxNodes lim - !cumNodesRef then
          MlError.fail (MlError.LimitExceeded, "XGBoost total nodes exceed maxNodes")
        else cumNodesRef := !cumNodesRef + nn

      val lcV = reqIntVector (tJson, "left_children")
      val rcV = reqIntVector (tJson, "right_children")
      val splitIdxV = reqIntVector (tJson, "split_indices")
      val splitCondV = reqRealOrNanVector (tJson, "split_conditions")
      val defLeftV = reqIntVector (tJson, "default_left")
      val () =
        if Vector.length lcV <> nn orelse Vector.length rcV <> nn
           orelse Vector.length splitIdxV <> nn orelse Vector.length splitCondV <> nn
           orelse Vector.length defLeftV <> nn then
          MlError.fail (MlError.ShapeMismatch, "XGBoost tree array lengths do not match num_nodes")
        else ()

      val splitTypeV =
        case optIntArray (tJson, "split_type") of
          SOME v =>
            if Vector.length v <> nn then
              MlError.fail (MlError.ShapeMismatch, "split_type length does not match num_nodes")
            else v
        | NONE => Vector.tabulate (nn, fn _ => 0)

      val baseWV =
        case optRealVector (tJson, "base_weights") of
          SOME v =>
            if Vector.length v <> nn then
              MlError.fail (MlError.ShapeMismatch, "base_weights length does not match num_nodes")
            else v
        | NONE => Vector.tabulate (nn, fn _ => 0.0)

      val sumHessV =
        case optRealVector (tJson, "sum_hessian") of
          SOME v =>
            if Vector.length v <> nn then
              MlError.fail (MlError.ShapeMismatch, "sum_hessian length does not match num_nodes")
            else v
        | NONE => Vector.tabulate (nn, fn _ => 0.0)

      val lossChgV =
        case optRealVector (tJson, "loss_changes") of
          SOME v =>
            if Vector.length v <> nn then
              MlError.fail (MlError.ShapeMismatch, "loss_changes length does not match num_nodes")
            else v
        | NONE => Vector.tabulate (nn, fn _ => 0.0)

      val catsV = Option.getOpt (optIntArray (tJson, "categories"), Vector.fromList [])
      val catNodesV = Option.getOpt (optIntArray (tJson, "categories_nodes"), Vector.fromList [])
      val catSegsV = Option.getOpt (optIntArray (tJson, "categories_segments"), Vector.fromList [])
      val catSizesV = Option.getOpt (optIntArray (tJson, "categories_sizes"), Vector.fromList [])
      val nCatNodes = Vector.length catNodesV
      val () =
        if Vector.length catSegsV <> nCatNodes orelse Vector.length catSizesV <> nCatNodes then
          MlError.fail (MlError.ShapeMismatch, "XGBoost categories metadata array lengths mismatch")
        else ()

      val catLookup = Array.array (nn, NONE : int list option)
      val totalCats = Vector.length catsV
      val cumCats = ref 0
      val () =
        let
          fun lp k =
            if k >= nCatNodes then ()
            else
              let
                val nid = Vector.sub (catNodesV, k)
                val seg = Vector.sub (catSegsV, k)
                val sz = Vector.sub (catSizesV, k)
              in
                if nid < 0 orelse nid >= nn then
                  MlError.fail (MlError.InvalidFormat, "XGBoost categories_nodes index out of bounds")
                else if Option.isSome (Array.sub (catLookup, nid)) then
                  MlError.fail (MlError.InvalidFormat, "duplicate node id in XGBoost categories_nodes")
                else if seg < 0 orelse sz <= 0 orelse seg > totalCats orelse sz > totalCats - seg then
                  MlError.fail (MlError.InvalidFormat, "XGBoost categories segment out of bounds")
                else if sz > totalCats - !cumCats then
                  MlError.fail (MlError.InvalidFormat, "XGBoost overlapping categories segments exceed categories array")
                else
                  let
                    val cs = List.tabulate (sz, fn i =>
                      let val c = Vector.sub (catsV, seg + i)
                      in
                        if c < 0 then
                          MlError.fail (MlError.InvalidFormat, "negative category id in XGBoost JSON")
                        else c
                      end)
                  in
                    cumCats := !cumCats + sz;
                    Array.update (catLookup, nid, SOME cs);
                    lp (k + 1)
                  end
              end
        in
          lp 0
        end

      val nodes = Vector.tabulate (nn, fn u =>
        let
          val lc = Vector.sub (lcV, u)
          val rc = Vector.sub (rcV, u)
          val isLeaf = (lc = xgbLeafChild andalso rc = xgbLeafChild)
          val gain = Real.max (0.0, Vector.sub (lossChgV, u))
          val cover = Real.max (0.0, Vector.sub (sumHessV, u))
          val bw = Vector.sub (baseWV, u)
          val sc = Vector.sub (splitCondV, u)
          val defL = Vector.sub (defLeftV, u) <> 0
        in
          if isLeaf then
            if not (Real.isFinite sc) then
              MlError.fail (MlError.NonFiniteInput, "XGBoost leaf split_conditions must be finite")
            else
              {
                feature = ~1,
                threshold = 0.0,
                catLeft = NONE,
                defaultLeft = false,
                leftChild = ~1,
                rightChild = ~1,
                gain = 0.0,
                cover = cover,
                value = sc
              }
          else
            let
              val f = Vector.sub (splitIdxV, u)
              val st = Vector.sub (splitTypeV, u)
            in
              if f < 0 orelse f >= nFeatures then
                MlError.fail (MlError.InvalidFormat, "XGBoost split_indices out of bounds")
              else if lc < 0 orelse lc >= nn orelse rc < 0 orelse rc >= nn orelse lc = rc then
                MlError.fail (MlError.InvalidFormat, "XGBoost child index invalid or self-loop")
              else if st = 1 then
                (case Array.sub (catLookup, u) of
                   NONE => MlError.fail (MlError.InvalidFormat, "categorical split node missing categories entry")
                 | SOME cs =>
                     {
                       feature = f,
                       threshold = 0.0,
                       catLeft = SOME cs,
                       defaultLeft = not defL,
                       leftChild = rc,
                       rightChild = lc,
                       gain = gain,
                       cover = cover,
                       value = bw
                     })
              else if st = 0 then
                if not (Real.isFinite sc) then
                  MlError.fail (MlError.NonFiniteInput, "numerical split_conditions must be finite")
                else
                  {
                    feature = f,
                    threshold = sc,
                    catLeft = NONE,
                    defaultLeft = defL,
                    leftChild = lc,
                    rightChild = rc,
                    gain = gain,
                    cover = cover,
                    value = bw
                  }
              else
                MlError.fail (MlError.InvalidFormat, "unsupported XGBoost split_type " ^ Int.toString st)
            end
        end)

      (* Verify acyclicity, tree structure, reachability, and depth <= maxTreeDepth *)
      val color = Array.array (nn, 0)
      fun dfs (u : int, depth : int) : unit =
        if depth > #maxTreeDepth lim then
          MlError.fail (MlError.LimitExceeded, "XGBoost tree depth exceeds maxTreeDepth")
        else
          case Array.sub (color, u) of
            0 =>
              let val nd = Vector.sub (nodes, u)
              in
                Array.update (color, u, 1);
                if #feature nd <> ~1 then
                  (dfs (#leftChild nd, depth + 1); dfs (#rightChild nd, depth + 1))
                else ();
                Array.update (color, u, 2)
              end
          | _ => MlError.fail (MlError.InvalidFormat, "cycle or DAG sharing detected in XGBoost tree")
      val () = dfs (0, 0)
      val () =
        let
          fun chk u =
            if u >= nn then ()
            else if Array.sub (color, u) <> 2 then
              MlError.fail (MlError.InvalidFormat, "unreachable node in XGBoost tree")
            else chk (u + 1)
        in chk 0 end
    in
      {nodes = nodes}
    end

  fun parseCommonLearner (lim : MlError.limits, jsonStr : string) =
    let
      val () = validateLimits lim
      val () =
        if IntInf.> (IntInf.fromInt (String.size jsonStr), #maxBytes lim) then
          MlError.fail (MlError.LimitExceeded, "XGBoost JSON string exceeds maxBytes")
        else ()
      val maxIn = Int.max (1, String.size jsonStr)
      val jlim : JsonConfig.limits = {
        maxDepth = SOME (#maxJsonDepth lim),
        maxStringBytes = NONE,
        maxNumberBytes = NONE,
        maxArrayItems = NONE,
        maxObjectMembers = NONE,
        maxInputBytes = SOME maxIn,
        maxPatchCopyNodes = NONE
      }
      val cfg = JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate
                  (JsonConfig.withLimits jlim JsonConfig.json5)
      val root =
        Json.parseWith cfg jsonStr
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            MlError.fail (MlError.LimitExceeded, "XGBoost JSON limit exceeded: " ^ #message err)
          else
            MlError.fail (MlError.InvalidFormat, "malformed XGBoost JSON: " ^ #message err)
      val learner = reqObject (root, "learner")
      val lmp = reqObject (learner, "learner_model_param")
      val nFeatures = parseParamInt ("learner_model_param", lmp, "num_feature")
      val numClass = parseParamInt ("learner_model_param", lmp, "num_class")
      val () =
        if nFeatures < 1 then
          MlError.fail (MlError.InvalidFormat, "num_feature must be >= 1")
        else if nFeatures > #maxFeatures lim then
          MlError.fail (MlError.LimitExceeded, "num_feature exceeds maxFeatures")
        else if numClass < 0 then
          MlError.fail (MlError.InvalidFormat, "num_class cannot be negative")
        else if numClass > #maxClasses lim then
          MlError.fail (MlError.LimitExceeded, "num_class exceeds maxClasses")
        else ()
      val baseScores = parseBaseScores (lim, reqField (lmp, "base_score"))
      val obj = reqObject (learner, "objective")
      val objName =
        case Json.getField ("name", obj) of
          SOME v =>
            (case Json.toStringVal v of
               SOME s => s
             | NONE => MlError.fail (MlError.InvalidFormat, "objective.name must be a string"))
        | NONE => MlError.fail (MlError.InvalidFormat, "missing objective.name")
      val gb = reqObject (learner, "gradient_booster")
      val () =
        case Json.getField ("name", gb) of
          NONE => MlError.fail (MlError.InvalidFormat, "missing gradient_booster.name")
        | SOME v =>
            (case Json.toStringVal v of
               SOME "gbtree" => ()
             | SOME "dart" => ()
             | SOME s => MlError.fail (MlError.UnsupportedOperation,
                           "unsupported XGBoost gradient_booster '" ^ s ^ "'")
             | NONE => MlError.fail (MlError.InvalidFormat, "gradient_booster.name must be a string"))
      val gbModel = reqObject (gb, "model")
      val gbParam = reqObject (gbModel, "gbtree_model_param")
      val numTrees = parseParamInt ("gbtree_model_param", gbParam, "num_trees")
      val () =
        if numTrees < 1 then
          MlError.fail (MlError.EmptyData, "XGBoost model must contain at least 1 tree")
        else if numTrees > #maxTrees lim then
          MlError.fail (MlError.LimitExceeded, "num_trees exceeds maxTrees")
        else ()
      val treeArr = reqArray (gbModel, "trees")
      val () =
        if List.length treeArr <> numTrees then
          MlError.fail (MlError.ShapeMismatch, "trees array length does not match num_trees")
        else ()
      val treeInfoOpt = optIntArray (gbModel, "tree_info")
      val () =
        case treeInfoOpt of
          NONE => ()
        | SOME ti =>
            if Vector.length ti <> numTrees then
              MlError.fail (MlError.ShapeMismatch, "tree_info length does not match num_trees")
            else ()
      val cumNodes = ref 0
      val trees = Vector.fromList (List.map (fn tj => parseAndCheckTree (lim, nFeatures, tj, cumNodes)) treeArr)
      val attrsOpt = Json.getField ("attributes", learner)
    in
      {
        nFeatures = nFeatures,
        numClass = numClass,
        baseScores = baseScores,
        obj = obj,
        objName = objName,
        trees = trees,
        treeInfoOpt = treeInfoOpt,
        attrsOpt = attrsOpt
      }
    end

  fun decodeRegressor (lim : MlError.limits) (jsonStr : string) : MlGbdt.regressor_model =
    let
      val parsed = parseCommonLearner (lim, jsonStr)
      val objName = #objName parsed
      val obj = #obj parsed
      val rawBs =
        case #baseScores parsed of
          [b] => b
        | _ => MlError.fail (MlError.ShapeMismatch, "XGBoost regressor requires a single scalar base_score")
      val (loss, baseScore) =
        case objName of
          "reg:squarederror" => (MlGbdt.SquaredError, rawBs)
        | "reg:linear" => (MlGbdt.SquaredError, rawBs)
        | "reg:absoluteerror" => (MlGbdt.AbsoluteError, rawBs)
        | "reg:pseudohubererror" =>
            let
              val slope =
                case Json.getField ("pseudo_huber_param", obj) of
                  SOME p =>
                    (case Json.toObject p of
                       SOME _ => Option.getOpt (parseParamRealOpt (p, "huber_slope"), 1.0)
                     | NONE => MlError.fail (MlError.InvalidFormat, "pseudo_huber_param must be an object"))
                | NONE => 1.0
            in
              (MlGbdt.Huber slope, rawBs)
            end
        | "reg:quantileerror" =>
            let
              val q =
                case Json.getField ("quantile_loss_param", obj) of
                  SOME p =>
                    (case Json.toObject p of
                       SOME _ => Option.getOpt (parseParamRealOpt (p, "quantile_alpha"), 0.5)
                     | NONE => MlError.fail (MlError.InvalidFormat, "quantile_loss_param must be an object"))
                | NONE => 0.5
            in
              (MlGbdt.Quantile q, rawBs)
            end
        | "count:poisson" =>
            if rawBs <= 0.0 then
              MlError.fail (MlError.InvalidFormat, "count:poisson base_score must be > 0")
            else (MlGbdt.Poisson, Math.ln rawBs)
        | s => MlError.fail (MlError.UnsupportedOperation, "unsupported XGBoost regressor objective '" ^ s ^ "'")
    in
      MlGbdt.fromRegressorSpec {
        baseScore = baseScore,
        trees = #trees parsed,
        nFeatures = #nFeatures parsed,
        learningRate = 1.0,
        loss = loss
      }
    end

  fun parseClassesAttr (attrsOpt : Json.value option, k : int) : Tensor.i64 =
    let
      val defaultCls =
        Tensor.fromList TensorDtype.i64 ([k], List.tabulate (k, Int64.fromInt))
    in
      case attrsOpt of
        NONE => defaultCls
      | SOME attrs =>
          (case Json.getField ("rune_classes", attrs) of
             NONE => defaultCls
           | SOME v =>
               (case Json.toStringVal v of
                  NONE => MlError.fail (MlError.InvalidFormat, "rune_classes attribute must be a string")
                | SOME s =>
                    let
                      val parts = String.fields (fn c => c = #",") (trimStr s)
                      val cls = List.map (fn p =>
                        let val tp = trimStr p
                        in
                          if not (isAsciiInt tp) then
                            MlError.fail (MlError.InvalidFormat, "invalid rune_classes integer")
                          else
                            (case Int64.scan StringCvt.DEC Substring.getc (Substring.full tp) of
                               SOME (x, rem) =>
                                 if Substring.isEmpty rem then x
                                 else MlError.fail (MlError.InvalidFormat, "invalid rune_classes integer")
                             | NONE => MlError.fail (MlError.InvalidFormat, "invalid rune_classes integer"))
                            handle Overflow =>
                              MlError.fail (MlError.LimitExceeded, "rune_classes integer overflows Int64")
                        end) parts
                    in
                      if List.length cls <> k then
                        MlError.fail (MlError.ShapeMismatch, "rune_classes length mismatch")
                      else Tensor.fromList TensorDtype.i64 ([k], cls)
                    end))
    end

  fun decodeClassifier (lim : MlError.limits) (jsonStr : string) : MlGbdt.classifier_model =
    let
      val parsed = parseCommonLearner (lim, jsonStr)
      val objName = #objName parsed
      val numClass = #numClass parsed
      val nTrees = Vector.length (#trees parsed)
    in
      if objName = "binary:logistic" orelse objName = "binary:logitraw" then
        let
          val () =
            if numClass <> 0 andalso numClass <> 2 then
              MlError.fail (MlError.ShapeMismatch,
                "binary XGBoost objective incompatible with num_class=" ^ Int.toString numClass)
            else ()
          val p0 =
            case #baseScores parsed of
              [b] => b
            | _ => MlError.fail (MlError.ShapeMismatch, "binary XGBoost objective requires a single scalar base_score")
          val margin =
            if objName = "binary:logitraw" then p0
            else
              if p0 <= 0.0 orelse p0 >= 1.0 then
                MlError.fail (MlError.InvalidFormat, "binary:logistic base_score must lie in (0, 1)")
              else Math.ln (p0 / (1.0 - p0))
          val classes = parseClassesAttr (#attrsOpt parsed, 2)
        in
          MlGbdt.fromClassifierSpec {
            classes = classes,
            baseScores = Vector.fromList [margin],
            trees = #trees parsed,
            nFeatures = #nFeatures parsed,
            learningRate = 1.0
          }
        end
      else if objName = "multi:softprob" orelse objName = "multi:softmax" then
        let
          val k = numClass
          val () =
            if k < 3 then
              MlError.fail (MlError.InvalidFormat, "multiclass objective requires num_class >= 3")
            else if nTrees mod k <> 0 then
              MlError.fail (MlError.ShapeMismatch, "multiclass tree count must be a multiple of num_class")
            else ()
          val bsList = #baseScores parsed
          val baseScores =
            if List.length bsList = 1 then
              let val b = List.hd bsList in Vector.tabulate (k, fn _ => b) end
            else if List.length bsList = k then
              Vector.fromList bsList
            else
              MlError.fail (MlError.ShapeMismatch, "base_score length does not match num_class")
          (* Ensure trees are in round-major [0..k-1] order if tree_info is provided *)
          val treesOrdered =
            case #treeInfoOpt parsed of
              NONE => #trees parsed
            | SOME ti =>
                let
                  val rounds = nTrees div k
                  val buckets = Array.array (k, [] : MlGbdt.gbdt_tree list)
                  fun collect i =
                    if i >= nTrees then ()
                    else
                      let val c = Vector.sub (ti, i)
                      in
                        if c < 0 orelse c >= k then
                          MlError.fail (MlError.InvalidFormat, "tree_info class index out of range")
                        else
                          (Array.update (buckets, c, Vector.sub (#trees parsed, i) :: Array.sub (buckets, c));
                           collect (i + 1))
                      end
                  val () = collect 0
                  val revBuckets = Vector.tabulate (k, fn c =>
                    let val lst = List.rev (Array.sub (buckets, c))
                    in
                      if List.length lst <> rounds then
                        MlError.fail (MlError.ShapeMismatch, "unbalanced tree_info per-class tree counts")
                      else Vector.fromList lst
                    end)
                in
                  Vector.tabulate (nTrees, fn idx =>
                    let
                      val r = idx div k
                      val c = idx mod k
                    in
                      Vector.sub (Vector.sub (revBuckets, c), r)
                    end)
                end
          val classes = parseClassesAttr (#attrsOpt parsed, k)
        in
          MlGbdt.fromClassifierSpec {
            classes = classes,
            baseScores = baseScores,
            trees = treesOrdered,
            nFeatures = #nFeatures parsed,
            learningRate = 1.0
          }
        end
      else
        MlError.fail (MlError.UnsupportedOperation, "unsupported XGBoost classifier objective '" ^ objName ^ "'")
    end

  fun readRegressorFile (lim : MlError.limits) (path : string) : MlGbdt.regressor_model =
    let
      val () = validateLimits lim
      val text =
        FileIo.readTextBounded (#maxBytes lim, path)
        handle FileIo.FileTooLarge _ =>
          MlError.fail (MlError.LimitExceeded, "XGBoost JSON file exceeds maxBytes")
    in
      decodeRegressor lim text
    end

  fun writeRegressorFile (path : string, model : MlGbdt.regressor_model) : unit =
    FileIo.writeTextAtomic (path, encodeRegressor model)

  fun readClassifierFile (lim : MlError.limits) (path : string) : MlGbdt.classifier_model =
    let
      val () = validateLimits lim
      val text =
        FileIo.readTextBounded (#maxBytes lim, path)
        handle FileIo.FileTooLarge _ =>
          MlError.fail (MlError.LimitExceeded, "XGBoost JSON file exceeds maxBytes")
    in
      decodeClassifier lim text
    end

  fun writeClassifierFile (path : string, model : MlGbdt.classifier_model) : unit =
    FileIo.writeTextAtomic (path, encodeClassifier model)
end
