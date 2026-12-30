(* ArviZ-compatible `InferenceData` JSON and `.npz` archive interchange over
   `lib/json` and `lib/tensor/io` with pre-allocation `StatsLimits.t`
   enforcement (`maxJsonDepth`, `maxChains`, `maxDraws`, `maxBytes`).

   Implements: STATS_ARVIZ_JSON *)
structure StatsArvizJson :> STATS_ARVIZ_JSON =
struct
  (* ---- Validation & Formatting Helpers ---- *)

  fun checkFiniteReal (label : string, x : real) : real =
    if Real.isFinite x then x
    else StatsError.fail (StatsError.NonFiniteInput, label ^ " contains non-finite real")

  fun checkFiniteF64 (label : string, t : Tensor.f64) : Tensor.f64 =
    let
      val c = Tensor.contiguous t
      val rv = Tensor.toRealVector c
      val n = RealVector.length rv
      fun lp i =
        if i >= n then c
        else if Real.isFinite (RealVector.sub (rv, i)) then lp (i + 1)
        else StatsError.fail (StatsError.NonFiniteInput, "tensor '" ^ label ^ "' contains NaN or Inf")
    in
      lp 0
    end

  fun checkIntRange (label : string, v : int, lo : int, hi : int) : unit =
    if v < lo then
      StatsError.fail (StatsError.InvalidFormat, label ^ " (" ^ Int.toString v ^ ") must be >= " ^ Int.toString lo)
    else if v > hi then
      StatsError.fail (StatsError.LimitExceeded, label ^ " (" ^ Int.toString v ^ ") exceeds limit " ^ Int.toString hi)
    else ()

  fun jsonReal (label : string, x : real) : Json.value =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, label ^ " must be finite")
    else if Real.== (x, 0.0) then Json.Number "0"
    else
      let val raw = Real.fmt (StringCvt.GEN (SOME 17)) x
      in Json.Number (String.map (fn #"~" => #"-" | c => c) raw) end

  fun validateInferenceData (idata : Mcmc.inference_data) : int * int =
    let
      val nc = #nChains idata
      val nd = #nDraws idata
      val () =
        if nc < 1 orelse nd < 1 then
          StatsError.fail (StatsError.InvalidInput, "InferenceData must have nChains >= 1 and nDraws >= 1")
        else ()
      fun checkNamed (grp : string, xs : (string * Tensor.f64) list) : unit =
        let
          fun go ([], _) = ()
            | go ((nm, t) :: rest, seen) =
                let
                  val () =
                    if nm = "" orelse StringSet.member (seen, nm) then
                      StatsError.fail (StatsError.InvalidInput,
                        "invalid or duplicate variable '" ^ nm ^ "' in " ^ grp)
                    else ()
                  val () =
                    case Tensor.shape t of
                      c :: d :: tail =>
                        if c <> nc orelse d <> nd then
                          StatsError.fail (StatsError.ShapeMismatch,
                            grp ^ "." ^ nm ^ " leading dims must be [nChains, nDraws]")
                        else if List.exists (fn x => x <= 0) tail then
                          StatsError.fail (StatsError.InvalidInput,
                            grp ^ "." ^ nm ^ " trailing dims must be positive")
                        else ()
                    | _ => StatsError.fail (StatsError.ShapeMismatch,
                        grp ^ "." ^ nm ^ " must have rank >= 2")
                  val _ = checkFiniteF64 (grp ^ "/" ^ nm, t)
                in
                  go (rest, StringSet.add (seen, nm))
                end
        in
          go (xs, StringSet.empty)
        end
      val () = checkNamed ("posterior", #posterior idata)
      val () = checkNamed ("posterior_predictive", #posteriorPredictive idata)
      val () =
        case #logLikelihood idata of
          NONE => ()
        | SOME ll =>
            (case Tensor.shape ll of
               [c, d, nObs] =>
                 if c <> nc orelse d <> nd orelse nObs < 1 then
                   StatsError.fail (StatsError.ShapeMismatch, "log_likelihood shape mismatch")
                 else ignore (checkFiniteF64 ("log_likelihood", ll))
             | _ => StatsError.fail (StatsError.ShapeMismatch, "log_likelihood must have shape [nChains, nDraws, nObs]"))
      val () =
        case #sampleStats idata of
          NONE => ()
        | SOME ss =>
            let
              fun chk (nm, sh, exp) =
                if sh = exp then ()
                else StatsError.fail (StatsError.ShapeMismatch, "sample_stats." ^ nm ^ " shape mismatch")
            in
              chk ("lp", Tensor.shape (#lp ss), [nc, nd]);
              chk ("divergent", Tensor.shape (#divergent ss), [nc, nd]);
              chk ("energy", Tensor.shape (#energy ss), [nc, nd]);
              chk ("tree_depth", Tensor.shape (#treeDepth ss), [nc, nd]);
              chk ("accept_stat", Tensor.shape (#acceptStat ss), [nc, nd]);
              chk ("step_size", Tensor.shape (#stepSize ss), [nc]);
              ignore (checkFiniteF64 ("sample_stats/lp", #lp ss));
              ignore (checkFiniteF64 ("sample_stats/energy", #energy ss));
              ignore (checkFiniteF64 ("sample_stats/accept_stat", #acceptStat ss));
              ignore (checkFiniteF64 ("sample_stats/step_size", #stepSize ss))
            end
    in
      (nc, nd)
    end

  (* ---- Nested JSON Array Encoding & Shape-Checked Decoding ---- *)

  fun dimsForVar (name : string, shape : int list) : string list =
    case shape of
      [_] => ["chain"]
    | _ :: _ :: tail =>
        let
          fun mkTail (_, []) = []
            | mkTail (k, _ :: ds) = (name ^ "_dim_" ^ Int.toString k) :: mkTail (k + 1, ds)
        in
          "chain" :: "draw" :: mkTail (0, tail)
        end
    | [] => []

  fun encodeNestedFromVec (shape : int list, elemAt : int -> Json.value) : Json.value =
    let
      fun build ([], off) = (elemAt off, off + 1)
        | build (d :: ds, off) =
            let
              fun lp (i, curOff, accRev) =
                if i >= d then (Json.Array (List.rev accRev), curOff)
                else
                  let val (v, nextOff) = build (ds, curOff)
                  in lp (i + 1, nextOff, v :: accRev) end
            in
              lp (0, off, [])
            end
    in
      #1 (build (shape, 0))
    end

  fun encodeF64Var (name : string, t : Tensor.f64) : Json.value =
    let
      val c = Tensor.contiguous t
      val sh = Tensor.shape c
      val rv = Tensor.toRealVector c
      val dims = dimsForVar (name, sh)
      val data = encodeNestedFromVec (sh, fn i => jsonReal (name, RealVector.sub (rv, i)))
    in
      Json.Object [
        ("dims", Json.Array (List.map Json.String dims)),
        ("attrs", Json.Object []),
        ("data", data)
      ]
    end

  fun encodeI64Var (name : string, t : Tensor.i64) : Json.value =
    let
      val c = Tensor.contiguous t
      val sh = Tensor.shape c
      val iv = Tensor.toVector c
      val dims = dimsForVar (name, sh)
      val data = encodeNestedFromVec (sh, fn i => Json.intInf (Int64.toLarge (Vector.sub (iv, i))))
    in
      Json.Object [
        ("dims", Json.Array (List.map Json.String dims)),
        ("attrs", Json.Object []),
        ("data", data)
      ]
    end

  fun encodeBoolVar (name : string, t : Tensor.mask) : Json.value =
    let
      val c = Tensor.contiguous t
      val sh = Tensor.shape c
      val bv = Tensor.toVector c
      val dims = dimsForVar (name, sh)
      val data = encodeNestedFromVec (sh, fn i => Json.Bool (Vector.sub (bv, i)))
    in
      Json.Object [
        ("dims", Json.Array (List.map Json.String dims)),
        ("attrs", Json.Object []),
        ("data", data)
      ]
    end

  fun buildGroupJson (nc : int, nd : int, vars : (string * string list * Json.value) list) : Json.value =
    let
      val dimsObj = Json.Object (List.map (fn (nm, ds, _) => (nm, Json.Array (List.map Json.String ds))) vars)
      val coordsObj = Json.Object [
        ("chain", Json.Array (List.tabulate (nc, Json.int))),
        ("draw", Json.Array (List.tabulate (nd, Json.int)))
      ]
      val varsObj = Json.Object (List.map (fn (nm, _, v) => (nm, v)) vars)
    in
      Json.Object [
        ("attrs", Json.Object [("inference_library", Json.String "rune")]),
        ("dims", dimsObj),
        ("coords", coordsObj),
        ("data_vars", varsObj)
      ]
    end

  fun buildArvizJsonValue (idata : Mcmc.inference_data) : Json.value =
    let
      val (nc, nd) = validateInferenceData idata
      val postVars =
        List.map (fn (nm, t) => (nm, dimsForVar (nm, Tensor.shape t), encodeF64Var (nm, t))) (#posterior idata)
      val postEntry = [("posterior", buildGroupJson (nc, nd, postVars))]
      val llEntry =
        case #logLikelihood idata of
          NONE => []
        | SOME ll =>
            [("log_likelihood",
              buildGroupJson (nc, nd, [("obs", dimsForVar ("obs", Tensor.shape ll), encodeF64Var ("obs", ll))]))]
      val ppEntry =
        if List.null (#posteriorPredictive idata) then []
        else
          let
            val ppVars =
              List.map (fn (nm, t) => (nm, dimsForVar (nm, Tensor.shape t), encodeF64Var (nm, t)))
                (#posteriorPredictive idata)
          in
            [("posterior_predictive", buildGroupJson (nc, nd, ppVars))]
          end
      val ssEntry =
        case #sampleStats idata of
          NONE => []
        | SOME ss =>
            let
              val ssVars = [
                ("lp", dimsForVar ("lp", [nc, nd]), encodeF64Var ("lp", #lp ss)),
                ("diverging", dimsForVar ("diverging", [nc, nd]), encodeBoolVar ("diverging", #divergent ss)),
                ("energy", dimsForVar ("energy", [nc, nd]), encodeF64Var ("energy", #energy ss)),
                ("tree_depth", dimsForVar ("tree_depth", [nc, nd]), encodeI64Var ("tree_depth", #treeDepth ss)),
                ("acceptance_rate", dimsForVar ("acceptance_rate", [nc, nd]), encodeF64Var ("acceptance_rate", #acceptStat ss)),
                ("step_size", dimsForVar ("step_size", [nc]), encodeF64Var ("step_size", #stepSize ss))
              ]
            in
              [("sample_stats", buildGroupJson (nc, nd, ssVars))]
            end
    in
      Json.Object (postEntry @ llEntry @ ppEntry @ ssEntry)
    end

  fun encode (idata : Mcmc.inference_data) : string =
    let
      val jv = buildArvizJsonValue idata
    in
      Json.encode jv
      handle JsonPos.JsonError err =>
        StatsError.fail (StatsError.InvalidFormat, "ArviZ JSON encoding failed: " ^ #message err)
    end

  fun encodePretty (idata : Mcmc.inference_data) : string =
    let
      val jv = buildArvizJsonValue idata
    in
      Json.encodeIndented 2 jv
      handle JsonPos.JsonError err =>
        StatsError.fail (StatsError.InvalidFormat, "ArviZ JSON encoding failed: " ^ #message err)
    end

  (* ---- Bounded JSON Parsing & Pre-Allocation Shape Verification ---- *)

  fun jsonConfigFor (lim : StatsLimits.t, byteLen : int) : JsonConfig.config =
    let
      val jlim : JsonConfig.limits = {
        maxDepth = SOME (#maxJsonDepth lim),
        maxStringBytes = NONE,
        maxNumberBytes = NONE,
        maxArrayItems = NONE,
        maxObjectMembers = NONE,
        maxInputBytes = SOME byteLen,
        maxPatchCopyNodes = NONE
      }
    in
      JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate
        (JsonConfig.withLimits jlim JsonConfig.default)
    end

  fun inferAndCheckShape (lim : StatsLimits.t, name : string, v : Json.value) : int list * int =
    let
      fun inferDepth (cur : Json.value, depth : int) : int list =
        if depth > 8 then
          StatsError.fail (StatsError.LimitExceeded, "JSON array rank for '" ^ name ^ "' exceeds max rank 8")
        else
          case cur of
            Json.Array [] => StatsError.fail (StatsError.InvalidFormat, "empty array in ArviZ variable '" ^ name ^ "'")
          | Json.Array (x :: xs) =>
              let val len = 1 + List.length xs
              in len :: inferDepth (x, depth + 1) end
          | _ => []
      val sh = inferDepth (v, 0)
      val () =
        if List.null sh then
          StatsError.fail (StatsError.InvalidFormat, "ArviZ variable '" ^ name ^ "' must be a JSON array")
        else ()
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val maxElems = IntInf.min (IntInf.min (maxIntInf, IntInf.fromInt RealArray.maxLen),
        IntInf.min (IntInf.div (#maxBytes lim, IntInf.fromInt 8),
          IntInf.* (IntInf.fromInt (Int.max (1, #maxChains lim)),
                    IntInf.* (IntInf.fromInt (Int.max (1, #maxDraws lim)),
                              IntInf.fromInt (Int.max (1, #maxFeatures lim))))))
      val prodInf =
        List.foldl (fn (d, acc) =>
          let val p = IntInf.* (acc, IntInf.fromInt d)
          in
            if IntInf.> (p, maxElems) then
              StatsError.fail (StatsError.LimitExceeded,
                "ArviZ variable '" ^ name ^ "' element count exceeds limits")
            else p
          end) (IntInf.fromInt 1) sh
      val () =
        case sh of
          [c] =>
            if name = "step_size" orelse name = "stepSize" then
              checkIntRange (name ^ " chains", c, 1, #maxChains lim)
            else
              StatsError.fail (StatsError.ShapeMismatch, "ArviZ variable '" ^ name ^ "' must have rank >= 2")
        | c :: d :: _ =>
            (checkIntRange (name ^ " chains", c, 1, #maxChains lim);
             checkIntRange (name ^ " draws", d, 1, #maxDraws lim))
        | _ => ()
      fun verifyRect (cur : Json.value, dims : int list) : unit =
        case (cur, dims) of
          (_, []) =>
            (case cur of
               Json.Array _ => StatsError.fail (StatsError.ShapeMismatch, "ragged JSON array in '" ^ name ^ "'")
             | _ => ())
        | (Json.Array xs, d :: ds) =>
            if List.length xs <> d then
              StatsError.fail (StatsError.ShapeMismatch, "ragged JSON array in '" ^ name ^ "'")
            else List.app (fn x => verifyRect (x, ds)) xs
        | _ => StatsError.fail (StatsError.ShapeMismatch, "ragged JSON array in '" ^ name ^ "'")
      val () = verifyRect (v, sh)
    in
      (sh, IntInf.toInt prodInf)
    end

  fun decodeF64Array (lim : StatsLimits.t, name : string, v : Json.value) : Tensor.f64 =
    let
      val (sh, total) = inferAndCheckShape (lim, name, v)
      val arr = RealArray.array (total, 0.0)
      val idx = ref 0
      fun fill (cur : Json.value) : unit =
        case cur of
          Json.Array xs => List.app fill xs
        | Json.Number s =>
            (case Json.toReal cur of
               SOME r =>
                 let val _ = checkFiniteReal (name, r)
                 in
                   RealArray.update (arr, !idx, r);
                   idx := !idx + 1
                 end
             | NONE => StatsError.fail (StatsError.NonFiniteInput, "non-finite number '" ^ s ^ "' in ArviZ variable '" ^ name ^ "'"))
        | _ => StatsError.fail (StatsError.InvalidFormat, "non-numeric element in ArviZ variable '" ^ name ^ "'")
      val () = fill v
    in
      Tensor.fromRealVector (sh, RealArray.vector arr)
    end

  fun decodeI64Array (lim : StatsLimits.t, name : string, v : Json.value) : Tensor.i64 =
    let
      val (sh, total) = inferAndCheckShape (lim, name, v)
      val arr = Array.array (total, Int64.fromInt 0)
      val idx = ref 0
      fun fill (cur : Json.value) : unit =
        case cur of
          Json.Array xs => List.app fill xs
        | _ =>
            (case Json.toIntInf cur of
               SOME ii =>
                 let
                   val v64 = Int64.fromLarge ii
                     handle Overflow => StatsError.fail (StatsError.LimitExceeded, "int64 overflow in '" ^ name ^ "'")
                 in
                   Array.update (arr, !idx, v64);
                   idx := !idx + 1
                 end
             | NONE => StatsError.fail (StatsError.InvalidFormat, "non-integer element in ArviZ variable '" ^ name ^ "'"))
      val () = fill v
    in
      Tensor.fromVector TensorDtype.i64 (sh, Array.vector arr)
    end

  fun decodeBoolArray (lim : StatsLimits.t, name : string, v : Json.value) : Tensor.mask =
    let
      val (sh, total) = inferAndCheckShape (lim, name, v)
      val arr = Array.array (total, false)
      val idx = ref 0
      fun fill (cur : Json.value) : unit =
        case cur of
          Json.Array xs => List.app fill xs
        | Json.Bool b =>
            (Array.update (arr, !idx, b); idx := !idx + 1)
        | _ =>
            (case Json.toInt cur of
               SOME 0 => (Array.update (arr, !idx, false); idx := !idx + 1)
             | SOME 1 => (Array.update (arr, !idx, true); idx := !idx + 1)
             | _ => StatsError.fail (StatsError.InvalidFormat, "non-boolean element in ArviZ variable '" ^ name ^ "'"))
      val () = fill v
    in
      Tensor.fromVector TensorDtype.bool (sh, Array.vector arr)
    end

  fun extractGroupDataVars (grpName : string, grpVal : Json.value) : (string * Json.value) list =
    case Json.toObject grpVal of
      NONE => StatsError.fail (StatsError.InvalidFormat, "ArviZ group '" ^ grpName ^ "' must be a JSON object")
    | SOME members =>
        (case Json.getField ("data_vars", grpVal) of
           SOME dvObj =>
             (case Json.toObject dvObj of
                SOME dvs =>
                  List.map (fn (k, entry) =>
                    case Json.getField ("data", entry) of
                      SOME d => (k, d)
                    | NONE => StatsError.fail (StatsError.InvalidFormat,
                                "ArviZ variable '" ^ grpName ^ "." ^ k ^ "' missing 'data'")) dvs
              | NONE => StatsError.fail (StatsError.InvalidFormat,
                          "ArviZ '" ^ grpName ^ ".data_vars' must be an object"))
         | NONE =>
             (* Also support compact group object mapping variable names directly to nested arrays *)
             List.filter (fn (k, _) => k <> "attrs" andalso k <> "dims" andalso k <> "coords") members)

  fun decode (lim : StatsLimits.t) (jsonStr : string) : Mcmc.inference_data =
    let
      val () = StatsLimits.validate lim
      val byteLen = String.size jsonStr
      val () =
        if IntInf.> (IntInf.fromInt byteLen, #maxBytes lim) then
          StatsError.fail (StatsError.LimitExceeded,
            "ArviZ JSON size " ^ Int.toString byteLen ^ " exceeds maxBytes")
        else ()
      val cfg = jsonConfigFor (lim, Int.max (1, byteLen))
      val root =
        Json.parseWith cfg jsonStr
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            StatsError.fail (StatsError.LimitExceeded, "ArviZ JSON limit exceeded: " ^ #message err)
          else
            StatsError.fail (StatsError.InvalidFormat, "malformed ArviZ JSON: " ^ #message err)
      val () =
        case Json.toObject root of
          SOME _ => ()
        | NONE => StatsError.fail (StatsError.InvalidFormat, "ArviZ JSON root must be an object")

      val postObj =
        case Json.getField ("posterior", root) of
          SOME v => v
        | NONE => StatsError.fail (StatsError.InvalidFormat, "ArviZ JSON missing required 'posterior' group")
      val postRaw = extractGroupDataVars ("posterior", postObj)
      val () =
        if List.null postRaw then
          StatsError.fail (StatsError.EmptyData, "ArviZ 'posterior' group is empty")
        else checkIntRange ("posterior variable count", List.length postRaw, 1, #maxFeatures lim)

      val posterior = List.map (fn (nm, dv) => (nm, decodeF64Array (lim, nm, dv))) postRaw
      val (nc, nd) =
        case Tensor.shape (#2 (List.hd posterior)) of
          c :: d :: _ => (c, d)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "posterior variable must have rank >= 2")

      val pp =
        case Json.getField ("posterior_predictive", root) of
          NONE => []
        | SOME Json.Null => []
        | SOME ppObj =>
            let
              val ppRaw = extractGroupDataVars ("posterior_predictive", ppObj)
              val () = checkIntRange ("posterior_predictive variable count", List.length ppRaw, 0, #maxFeatures lim)
            in
              List.map (fn (nm, dv) => (nm, decodeF64Array (lim, nm, dv))) ppRaw
            end

      val llOpt =
        case Json.getField ("log_likelihood", root) of
          NONE => NONE
        | SOME Json.Null => NONE
        | SOME llObj =>
            let
              val llRaw = extractGroupDataVars ("log_likelihood", llObj)
            in
              case llRaw of
                [] => NONE
              | [(nm, dv)] => SOME (decodeF64Array (lim, nm, dv))
              | _ =>
                  (case List.find (fn (nm, _) => nm = "obs") llRaw of
                     SOME (nm, dv) => SOME (decodeF64Array (lim, nm, dv))
                   | NONE => StatsError.fail (StatsError.InvalidFormat,
                               "ArviZ 'log_likelihood' must contain a single variable or 'obs'"))
            end

      val ssOpt =
        case Json.getField ("sample_stats", root) of
          NONE => NONE
        | SOME Json.Null => NONE
        | SOME ssObj =>
            let
              val ssRaw = extractGroupDataVars ("sample_stats", ssObj)
              fun findUniqueAlias (label : string, aliases : string list) : Json.value option =
                let
                  val matches = List.filter (fn (nm, _) => List.exists (fn k => k = nm) aliases) ssRaw
                in
                  case matches of
                    [] => NONE
                  | [(_, dv)] => SOME dv
                  | _ => StatsError.fail (StatsError.InvalidFormat,
                           "conflicting alias keys for ArviZ sample_stats '" ^ label ^ "'")
                end
            in
              if List.null ssRaw then NONE
              else
                let
                  val lp = case findUniqueAlias ("lp", ["lp"]) of SOME d => decodeF64Array (lim, "lp", d) | NONE => Tensor.zeros TensorDtype.f64 [nc, nd]
                  val divg = case findUniqueAlias ("diverging", ["diverging", "divergent"]) of SOME d => decodeBoolArray (lim, "diverging", d) | NONE => Tensor.full TensorDtype.bool ([nc, nd], false)
                  val en = case findUniqueAlias ("energy", ["energy"]) of SOME d => decodeF64Array (lim, "energy", d) | NONE => Tensor.zeros TensorDtype.f64 [nc, nd]
                  val td = case findUniqueAlias ("tree_depth", ["tree_depth", "treeDepth"]) of SOME d => decodeI64Array (lim, "tree_depth", d) | NONE => Tensor.zeros TensorDtype.i64 [nc, nd]
                  val acc = case findUniqueAlias ("acceptance_rate", ["acceptance_rate", "accept_stat", "acceptStat"]) of SOME d => decodeF64Array (lim, "acceptance_rate", d) | NONE => Tensor.zeros TensorDtype.f64 [nc, nd]
                  val ss = case findUniqueAlias ("step_size", ["step_size", "stepSize"]) of SOME d => decodeF64Array (lim, "step_size", d) | NONE => Tensor.zeros TensorDtype.f64 [nc]
                in
                  SOME {lp = lp, divergent = divg, energy = en, treeDepth = td, acceptStat = acc, stepSize = ss}
                end
            end

      val idata : Mcmc.inference_data = {
        nChains = nc,
        nDraws = nd,
        posterior = posterior,
        logLikelihood = llOpt,
        posteriorPredictive = pp,
        sampleStats = ssOpt
      }
      val _ = validateInferenceData idata
    in
      idata
    end

  fun readFile (lim : StatsLimits.t) (path : string) : Mcmc.inference_data =
    let
      val () = StatsLimits.validate lim
      val text =
        FileIo.readTextBounded (#maxBytes lim, path)
        handle FileIo.FileTooLarge _ =>
          StatsError.fail (StatsError.LimitExceeded, "ArviZ JSON file exceeds maxBytes")
    in
      decode lim text
    end

  fun writeFile (path : string, idata : Mcmc.inference_data) : unit =
    FileIo.writeTextAtomic (path, encode idata)

  (* ---- `.npz` + JSON Metadata Interchange ---- *)

  fun makeTensorLimits (lim : StatsLimits.t) : TensorError.limits =
    let
      val maxBytesPos = IntInf.max (IntInf.fromInt 1, #maxBytes lim)
      val maxHdr = IntInf.toInt (IntInf.max (IntInf.fromInt 1,
        IntInf.min (IntInf.fromInt 67108864, maxBytesPos)))
      val maxEntInf = IntInf.min (IntInf.fromInt 65536,
        IntInf.max (IntInf.fromInt 64,
          IntInf.+ (IntInf.* (IntInf.fromInt (#maxFeatures lim), IntInf.fromInt 3), IntInf.fromInt 16)))
    in
      {
        maxRank = 8,
        maxElements = maxBytesPos,
        maxBytes = maxBytesPos,
        maxHeaderBytes = maxHdr,
        maxEntries = IntInf.toInt maxEntInf,
        maxEinsumOperands = 8,
        maxLapackIter = Int.max (1, #maxIter lim)
      }
    end

  fun buildNpzPayload (idata : Mcmc.inference_data) : string * (string * DynTensor.t) list =
    let
      val (nc, nd) = validateInferenceData idata
      val postPairs = List.map (fn (nm, t) => ("posterior/" ^ nm, DynTensor.F64 (Tensor.contiguous t))) (#posterior idata)
      val ppPairs = List.map (fn (nm, t) => ("posterior_predictive/" ^ nm, DynTensor.F64 (Tensor.contiguous t))) (#posteriorPredictive idata)
      val llPairs =
        case #logLikelihood idata of
          NONE => []
        | SOME ll => [("log_likelihood/obs", DynTensor.F64 (Tensor.contiguous ll))]
      val ssPairs =
        case #sampleStats idata of
          NONE => []
        | SOME ss => [
            ("sample_stats/lp", DynTensor.F64 (Tensor.contiguous (#lp ss))),
            ("sample_stats/diverging", DynTensor.Bool (Tensor.contiguous (#divergent ss))),
            ("sample_stats/energy", DynTensor.F64 (Tensor.contiguous (#energy ss))),
            ("sample_stats/tree_depth", DynTensor.I64 (Tensor.contiguous (#treeDepth ss))),
            ("sample_stats/acceptance_rate", DynTensor.F64 (Tensor.contiguous (#acceptStat ss))),
            ("sample_stats/step_size", DynTensor.F64 (Tensor.contiguous (#stepSize ss)))
          ]
      val tensors = postPairs @ ppPairs @ llPairs @ ssPairs
      fun descGroup (pfx : string, vars : (string * DynTensor.t) list) : Json.value =
        Json.Object [
          ("attrs", Json.Object [("inference_library", Json.String "rune")]),
          ("dims", Json.Object (List.map (fn (key, dt) =>
            let val nm = String.extract (key, String.size pfx, NONE)
            in (nm, Json.Array (List.map Json.String (dimsForVar (nm, DynTensor.shape dt)))) end) vars)),
          ("coords", Json.Object [
            ("chain", Json.Array (List.tabulate (nc, Json.int))),
            ("draw", Json.Array (List.tabulate (nd, Json.int)))
          ]),
          ("data_vars", Json.Object (List.map (fn (key, dt) =>
            let val nm = String.extract (key, String.size pfx, NONE)
            in
              (nm, Json.Object [
                ("dims", Json.Array (List.map Json.String (dimsForVar (nm, DynTensor.shape dt)))),
                ("shape", Json.Array (List.map Json.int (DynTensor.shape dt))),
                ("dtype", Json.String (TensorDtype.idName (DynTensor.dtypeId dt))),
                ("npz_key", Json.String key)
              ])
            end) vars))
        ]
      val metaFields =
        [("format", Json.String "arviz-npz"),
         ("version", Json.int 1),
         ("n_chains", Json.int nc),
         ("n_draws", Json.int nd),
         ("posterior", descGroup ("posterior/", postPairs))]
        @ (if List.null ppPairs then [] else [("posterior_predictive", descGroup ("posterior_predictive/", ppPairs))])
        @ (if List.null llPairs then [] else [("log_likelihood", descGroup ("log_likelihood/", llPairs))])
        @ (if List.null ssPairs then [] else [("sample_stats", descGroup ("sample_stats/", ssPairs))])
      val metaJsonStr =
        Json.encodeCanonical (Json.Object metaFields)
        handle JsonPos.JsonError err =>
          StatsError.fail (StatsError.InvalidFormat, "ArviZ NPZ metadata encoding failed: " ^ #message err)
    in
      (metaJsonStr, tensors)
    end

  fun encodeNpz (opts : {compress : bool}) (idata : Mcmc.inference_data)
      : {json : string, npz : Word8Vector.vector} =
    let
      val (metaStr, tensors) = buildNpzPayload idata
      val npzBytes =
        TensorNpz.encode opts tensors
        handle TensorError.TensorError {code, message} =>
          if code = TensorError.LimitExceeded then StatsError.fail (StatsError.LimitExceeded, message)
          else StatsError.fail (StatsError.InvalidFormat, message)
    in
      {json = metaStr, npz = npzBytes}
    end

  fun decodeFromMetaAndTensors (lim : StatsLimits.t, metaOpt : Json.value option,
                                tensors : (string * DynTensor.t) list) : Mcmc.inference_data =
    let
      val () =
        case metaOpt of
          NONE => ()
        | SOME meta =>
            (case Json.getField ("n_chains", meta) of
               SOME v =>
                 (case Json.toInt v of
                    SOME nc => checkIntRange ("n_chains", nc, 1, #maxChains lim)
                  | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid n_chains in ArviZ metadata"))
             | NONE => ();
             case Json.getField ("n_draws", meta) of
               SOME v =>
                 (case Json.toInt v of
                    SOME nd => checkIntRange ("n_draws", nd, 1, #maxDraws lim)
                  | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid n_draws in ArviZ metadata"))
             | NONE => ())

      fun unpackF64 (key : string, dyn : DynTensor.t) : Tensor.f64 =
        let
          val t =
            DynTensor.unpackExn TensorDtype.f64 dyn
            handle TensorError.TensorError {message, ...} =>
              StatsError.fail (StatsError.InvalidFormat, "ArviZ NPZ tensor '" ^ key ^ "': " ^ message)
        in
          checkFiniteF64 (key, t)
        end

      fun unpackI64 (key : string, dyn : DynTensor.t) : Tensor.i64 =
        DynTensor.unpackExn TensorDtype.i64 dyn
        handle TensorError.TensorError {message, ...} =>
          StatsError.fail (StatsError.InvalidFormat, "ArviZ NPZ tensor '" ^ key ^ "': " ^ message)

      fun unpackBool (key : string, dyn : DynTensor.t) : Tensor.mask =
        DynTensor.unpackExn TensorDtype.bool dyn
        handle TensorError.TensorError {message, ...} =>
          StatsError.fail (StatsError.InvalidFormat, "ArviZ NPZ tensor '" ^ key ^ "': " ^ message)

      fun extractPrefix (pfx : string) : (string * DynTensor.t) list =
        List.mapPartial (fn (k, dyn) =>
          if String.isPrefix pfx k then
            SOME (String.extract (k, String.size pfx, NONE), dyn)
          else NONE) tensors

      val postRaw = extractPrefix "posterior/"
      val () =
        if List.null postRaw then
          StatsError.fail (StatsError.EmptyData, "ArviZ NPZ archive contains no 'posterior/' tensors")
        else checkIntRange ("posterior variable count", List.length postRaw, 1, #maxFeatures lim)

      val posterior = List.map (fn (nm, dyn) =>
        let
          val t = unpackF64 ("posterior/" ^ nm, dyn)
          val () =
            case Tensor.shape t of
              c :: d :: _ =>
                (checkIntRange ("posterior/" ^ nm ^ " chains", c, 1, #maxChains lim);
                 checkIntRange ("posterior/" ^ nm ^ " draws", d, 1, #maxDraws lim))
            | _ => StatsError.fail (StatsError.ShapeMismatch, "posterior/" ^ nm ^ " must have rank >= 2")
        in
          (nm, t)
        end) postRaw

      val (nc, nd) =
        case Tensor.shape (#2 (List.hd posterior)) of
          c :: d :: _ => (c, d)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "posterior must have rank >= 2")

      val ppRaw = extractPrefix "posterior_predictive/"
      val () = checkIntRange ("posterior_predictive variable count", List.length ppRaw, 0, #maxFeatures lim)
      val pp = List.map (fn (nm, dyn) => (nm, unpackF64 ("posterior_predictive/" ^ nm, dyn))) ppRaw

      val llRaw = extractPrefix "log_likelihood/"
      val llOpt =
        case llRaw of
          [] => NONE
        | [(nm, dyn)] => SOME (unpackF64 ("log_likelihood/" ^ nm, dyn))
        | _ =>
            (case List.find (fn (nm, _) => nm = "obs") llRaw of
               SOME (nm, dyn) => SOME (unpackF64 ("log_likelihood/" ^ nm, dyn))
             | NONE => StatsError.fail (StatsError.InvalidFormat,
                         "ArviZ NPZ 'log_likelihood/' must have a single tensor or 'obs'"))

      val ssRaw = extractPrefix "sample_stats/"
      val ssOpt =
        if List.null ssRaw then NONE
        else
          let
            fun findUniqueAlias (label : string, aliases : string list) : (string * DynTensor.t) option =
              let
                val matches = List.filter (fn (nm, _) => List.exists (fn k => k = nm) aliases) ssRaw
              in
                case matches of
                  [] => NONE
                | [(nm, dyn)] => SOME ("sample_stats/" ^ nm, dyn)
                | _ => StatsError.fail (StatsError.InvalidFormat,
                         "conflicting alias keys for ArviZ NPZ sample_stats '" ^ label ^ "'")
              end
            val lp = case findUniqueAlias ("lp", ["lp"]) of SOME (k, d) => unpackF64 (k, d) | NONE => Tensor.zeros TensorDtype.f64 [nc, nd]
            val divg = case findUniqueAlias ("diverging", ["diverging", "divergent"]) of SOME (k, d) => unpackBool (k, d) | NONE => Tensor.full TensorDtype.bool ([nc, nd], false)
            val en = case findUniqueAlias ("energy", ["energy"]) of SOME (k, d) => unpackF64 (k, d) | NONE => Tensor.zeros TensorDtype.f64 [nc, nd]
            val td = case findUniqueAlias ("tree_depth", ["tree_depth", "treeDepth"]) of SOME (k, d) => unpackI64 (k, d) | NONE => Tensor.zeros TensorDtype.i64 [nc, nd]
            val acc = case findUniqueAlias ("acceptance_rate", ["acceptance_rate", "accept_stat", "acceptStat"]) of SOME (k, d) => unpackF64 (k, d) | NONE => Tensor.zeros TensorDtype.f64 [nc, nd]
            val ss = case findUniqueAlias ("step_size", ["step_size", "stepSize"]) of SOME (k, d) => unpackF64 (k, d) | NONE => Tensor.zeros TensorDtype.f64 [nc]
          in
            SOME {lp = lp, divergent = divg, energy = en, treeDepth = td, acceptStat = acc, stepSize = ss}
          end

      val idata : Mcmc.inference_data = {
        nChains = nc,
        nDraws = nd,
        posterior = posterior,
        logLikelihood = llOpt,
        posteriorPredictive = pp,
        sampleStats = ssOpt
      }
      val _ = validateInferenceData idata
      val () =
        case metaOpt of
          NONE => ()
        | SOME meta =>
            let
              val () =
                case Json.getField ("n_chains", meta) of
                  NONE => ()
                | SOME v =>
                    (case Json.toInt v of
                       SOME metaNc =>
                         if metaNc <> nc then
                           StatsError.fail (StatsError.ShapeMismatch,
                             "ArviZ metadata n_chains (" ^ Int.toString metaNc ^
                             ") mismatches NPZ tensor chains (" ^ Int.toString nc ^ ")")
                         else ()
                     | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid n_chains in ArviZ metadata"))
              val () =
                case Json.getField ("n_draws", meta) of
                  NONE => ()
                | SOME v =>
                    (case Json.toInt v of
                       SOME metaNd =>
                         if metaNd <> nd then
                           StatsError.fail (StatsError.ShapeMismatch,
                             "ArviZ metadata n_draws (" ^ Int.toString metaNd ^
                             ") mismatches NPZ tensor draws (" ^ Int.toString nd ^ ")")
                         else ()
                     | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid n_draws in ArviZ metadata"))
              fun parseMetaShape (ctx : string, shVal : Json.value) : int list =
                case Json.toArray shVal of
                  NONE => StatsError.fail (StatsError.InvalidFormat, "ArviZ metadata '" ^ ctx ^ ".shape' must be a JSON array")
                | SOME xs =>
                    List.map (fn item =>
                      case Json.toInt item of
                        SOME d => d
                      | NONE => StatsError.fail (StatsError.InvalidFormat, "ArviZ metadata '" ^ ctx ^ ".shape' elements must be integers")) xs
              fun validateMetaGroup (grpName : string, actualShapes : (string * int list) list) : unit =
                case Json.getField (grpName, meta) of
                  NONE => ()
                | SOME Json.Null =>
                    if List.null actualShapes then ()
                    else StatsError.fail (StatsError.ShapeMismatch,
                      "ArviZ metadata '" ^ grpName ^ "' is null but NPZ contains tensors")
                | SOME grpVal =>
                    let
                      val () =
                        case Json.toObject grpVal of
                          SOME _ => ()
                        | NONE => StatsError.fail (StatsError.InvalidFormat,
                            "ArviZ metadata group '" ^ grpName ^ "' must be a JSON object")
                      val () =
                        case Json.getField ("coords", grpVal) of
                          NONE => ()
                        | SOME coordsObj =>
                            (case Json.getField ("chain", coordsObj) of
                               SOME (Json.Array xs) =>
                                 if List.length xs <> nc then
                                   StatsError.fail (StatsError.ShapeMismatch,
                                     "ArviZ metadata '" ^ grpName ^ ".coords.chain' length mismatches n_chains")
                                 else ()
                             | _ => ();
                             case Json.getField ("draw", coordsObj) of
                               SOME (Json.Array xs) =>
                                 if List.length xs <> nd then
                                   StatsError.fail (StatsError.ShapeMismatch,
                                     "ArviZ metadata '" ^ grpName ^ ".coords.draw' length mismatches n_draws")
                                 else ()
                             | _ => ())
                    in
                      case Json.getField ("data_vars", grpVal) of
                        NONE => ()
                      | SOME dvVal =>
                          (case Json.toObject dvVal of
                             NONE => StatsError.fail (StatsError.InvalidFormat,
                               "ArviZ metadata '" ^ grpName ^ ".data_vars' must be a JSON object")
                           | SOME dvMembers =>
                               let
                                 val actualMap =
                                   List.foldl (fn ((anm, ash), m) => StringMap.insert (m, anm, ash))
                                     StringMap.empty actualShapes
                                 val metaSet =
                                   List.foldl (fn ((nm, entry), s) =>
                                     (case StringMap.find (actualMap, nm) of
                                        NONE =>
                                          StatsError.fail (StatsError.ShapeMismatch,
                                            "ArviZ metadata '" ^ grpName ^ ".data_vars." ^ nm ^ "' missing from NPZ archive")
                                      | SOME actualSh =>
                                          (case Json.getField ("shape", entry) of
                                             NONE => ()
                                           | SOME shVal =>
                                               let val metaSh = parseMetaShape (grpName ^ ".data_vars." ^ nm, shVal)
                                               in
                                                 if metaSh <> actualSh then
                                                   StatsError.fail (StatsError.ShapeMismatch,
                                                     "ArviZ metadata '" ^ grpName ^ ".data_vars." ^ nm ^ "' shape mismatches NPZ tensor")
                                                 else ()
                                               end);
                                      StringSet.add (s, nm))) StringSet.empty dvMembers
                                 val () = List.app (fn (anm, _) =>
                                   if StringSet.member (metaSet, anm) then ()
                                   else
                                     StatsError.fail (StatsError.ShapeMismatch,
                                       "NPZ tensor '" ^ grpName ^ "/" ^ anm ^ "' missing from ArviZ metadata data_vars")) actualShapes
                               in
                                 ()
                               end)
                    end
              val postShapes = List.map (fn (nm, t) => (nm, Tensor.shape t)) posterior
              val ppShapes = List.map (fn (nm, t) => (nm, Tensor.shape t)) pp
              val llShapes = List.map (fn (nm, dyn) => (nm, DynTensor.shape dyn)) llRaw
              val ssShapes = List.map (fn (nm, dyn) => (nm, DynTensor.shape dyn)) ssRaw
            in
              validateMetaGroup ("posterior", postShapes);
              validateMetaGroup ("posterior_predictive", ppShapes);
              validateMetaGroup ("log_likelihood", llShapes);
              validateMetaGroup ("sample_stats", ssShapes)
            end
    in
      idata
    end

  fun parseMetaJson (lim : StatsLimits.t, jsonStr : string) : Json.value =
    let
      val byteLen = String.size jsonStr
      val () =
        if IntInf.> (IntInf.fromInt byteLen, #maxBytes lim) then
          StatsError.fail (StatsError.LimitExceeded, "ArviZ NPZ JSON metadata exceeds maxBytes")
        else ()
      val cfg = jsonConfigFor (lim, Int.max (1, byteLen))
      val meta =
        Json.parseWith cfg jsonStr
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            StatsError.fail (StatsError.LimitExceeded, "ArviZ JSON limit exceeded: " ^ #message err)
          else
            StatsError.fail (StatsError.InvalidFormat, "malformed ArviZ NPZ JSON metadata: " ^ #message err)
      val () =
        case Json.getField ("format", meta) of
          NONE => ()
        | SOME v =>
            (case Json.toStringVal v of
               SOME "arviz-npz" => ()
             | _ => StatsError.fail (StatsError.InvalidFormat, "unsupported ArviZ NPZ metadata format"))
      val () =
        case Json.getField ("version", meta) of
          NONE => ()
        | SOME v =>
            (case Json.toInt v of
               SOME 1 => ()
             | _ => StatsError.fail (StatsError.InvalidFormat, "unsupported ArviZ NPZ metadata version"))
      val () =
        case Json.getField ("n_chains", meta) of
          SOME v =>
            (case Json.toInt v of
               SOME nc => checkIntRange ("n_chains", nc, 1, #maxChains lim)
             | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid n_chains"))
        | NONE => ()
      val () =
        case Json.getField ("n_draws", meta) of
          SOME v =>
            (case Json.toInt v of
               SOME nd => checkIntRange ("n_draws", nd, 1, #maxDraws lim)
             | NONE => StatsError.fail (StatsError.InvalidFormat, "invalid n_draws"))
        | NONE => ()
    in
      meta
    end

  fun decodeNpz (lim : StatsLimits.t) ({json : string, npz : Word8Vector.vector}) : Mcmc.inference_data =
    let
      val () = StatsLimits.validate lim
      val () =
        if IntInf.> (IntInf.+ (IntInf.fromInt (String.size json), IntInf.fromInt (Word8Vector.length npz)), #maxBytes lim) then
          StatsError.fail (StatsError.LimitExceeded, "ArviZ NPZ bundle exceeds maxBytes")
        else ()
      val meta = parseMetaJson (lim, json)
      val tLim = makeTensorLimits lim
      val tensors =
        TensorNpz.decode tLim npz
        handle TensorError.TensorError {code, message} =>
          if code = TensorError.LimitExceeded then StatsError.fail (StatsError.LimitExceeded, message)
          else StatsError.fail (StatsError.InvalidFormat, message)
    in
      decodeFromMetaAndTensors (lim, SOME meta, tensors)
    end

  fun readNpzFiles (lim : StatsLimits.t) ({jsonPath : string, npzPath : string}) : Mcmc.inference_data =
    let
      val () = StatsLimits.validate lim
      val jsonText =
        FileIo.readTextBounded (#maxBytes lim, jsonPath)
        handle FileIo.FileTooLarge _ =>
          StatsError.fail (StatsError.LimitExceeded, "ArviZ JSON metadata file exceeds maxBytes")
      val npzBytes =
        FileIo.readBytesBounded (#maxBytes lim, npzPath)
        handle FileIo.FileTooLarge _ =>
          StatsError.fail (StatsError.LimitExceeded, "ArviZ NPZ file exceeds maxBytes")
    in
      decodeNpz lim {json = jsonText, npz = npzBytes}
    end

  fun writeNpzFiles (opts : {compress : bool}) ({jsonPath : string, npzPath : string}, idata : Mcmc.inference_data) : unit =
    let
      val {json, npz} = encodeNpz opts idata
    in
      FileIo.writeTextAtomic (jsonPath, json);
      FileIo.writeBytesAtomic (npzPath, npz)
    end

  fun encodeArchive (opts : {compress : bool}) (idata : Mcmc.inference_data) : Word8Vector.vector =
    let
      val (metaStr, tensors) = buildNpzPayload idata
      val metaBytes = Byte.stringToBytes metaStr
      val metaVec = Vector.tabulate (Word8Vector.length metaBytes, fn i => Word8Vector.sub (metaBytes, i))
      val metaDyn = DynTensor.U8 (Tensor.fromVector TensorDtype.u8 ([Vector.length metaVec], metaVec))
      val allTensors = ("__arviz_meta__", metaDyn) :: tensors
    in
      TensorNpz.encode opts allTensors
      handle TensorError.TensorError {code, message} =>
        if code = TensorError.LimitExceeded then StatsError.fail (StatsError.LimitExceeded, message)
        else StatsError.fail (StatsError.InvalidFormat, message)
    end

  fun decodeArchive (lim : StatsLimits.t) (bytes : Word8Vector.vector) : Mcmc.inference_data =
    let
      val () = StatsLimits.validate lim
      val () =
        if IntInf.> (IntInf.fromInt (Word8Vector.length bytes), #maxBytes lim) then
          StatsError.fail (StatsError.LimitExceeded, "ArviZ archive size exceeds maxBytes")
        else ()
      val tLim = makeTensorLimits lim
      val tensors =
        TensorNpz.decode tLim bytes
        handle TensorError.TensorError {code, message} =>
          if code = TensorError.LimitExceeded then StatsError.fail (StatsError.LimitExceeded, message)
          else StatsError.fail (StatsError.InvalidFormat, message)
      val metaOpt =
        case List.find (fn (k, _) => k = "__arviz_meta__") tensors of
          NONE => NONE
        | SOME (_, dyn) =>
            let
              val u8t =
                DynTensor.unpackExn TensorDtype.u8 dyn
                handle TensorError.TensorError {message, ...} =>
                  StatsError.fail (StatsError.InvalidFormat, "__arviz_meta__: " ^ message)
              val uv = Tensor.toVector (Tensor.contiguous u8t)
              val metaStr = Byte.bytesToString (Word8Vector.tabulate (Vector.length uv, fn i => Vector.sub (uv, i)))
            in
              SOME (parseMetaJson (lim, metaStr))
            end
    in
      decodeFromMetaAndTensors (lim, metaOpt, tensors)
    end

  fun readArchiveFile (lim : StatsLimits.t) (path : string) : Mcmc.inference_data =
    let
      val () = StatsLimits.validate lim
      val bytes =
        FileIo.readBytesBounded (#maxBytes lim, path)
        handle FileIo.FileTooLarge _ =>
          StatsError.fail (StatsError.LimitExceeded, "ArviZ archive file exceeds maxBytes")
    in
      decodeArchive lim bytes
    end

  fun writeArchiveFile (opts : {compress : bool}) (path : string, idata : Mcmc.inference_data) : unit =
    FileIo.writeBytesAtomic (path, encodeArchive opts idata)
end
