(* Bomb-bounded versioned `.rstat` persistence combining RFC 8785 canonical JSON
   metadata with `.safetensors` tensor payloads across `lib/stats` models and
   `Mcmc.inference_data`.

   Implements: STATS_PERSIST *)
structure StatsPersist :> STATS_PERSIST =
struct
  type ols_snapshot = {
    coefTable : Regression.coef_row vector,
    params : Tensor.f64,
    covParams : Tensor.f64,
    fittedValues : Tensor.f64,
    residuals : Tensor.f64,
    summary : {
      n : int,
      rank : int,
      dfModel : int,
      dfResid : int,
      rSquared : real,
      adjRSquared : real,
      fStat : real,
      fPValue : real,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      sigma : real
    }
  }

  type glm_snapshot = {
    coefTable : Regression.coef_row vector,
    residuals : Tensor.f64,
    summary : {
      n : int,
      dfNull : int,
      dfResid : int,
      deviance : real,
      nullDeviance : real,
      pearsonChi2 : real,
      dispersion : real,
      theta : real option,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      pseudoR2McFadden : real,
      pseudoR2Nagelkerke : real,
      iterations : int,
      converged : bool
    }
  }

  type gam_snapshot = {
    coefTable : Regression.coef_row vector,
    smoothTable : Gam.smooth_row vector,
    effectiveDf : real,
    summary : {
      n : int,
      edf : real,
      dfResid : real,
      deviance : real,
      nullDeviance : real,
      devianceExplained : real,
      scale : real,
      gcv : real,
      ubre : real,
      reml : real,
      logLik : real,
      aic : real,
      bic : real,
      iterations : int,
      converged : bool
    }
  }

  type lmer_snapshot = {
    fixedEffects : MixedEffects.fixed_effect_row vector,
    randomEffects : MixedEffects.random_effect_block vector,
    varianceComponents : MixedEffects.var_comp_row vector,
    icc : {adjusted : real, unadjusted : real},
    params : Tensor.f64,
    covParams : Tensor.f64,
    fitted : Tensor.f64,
    residuals : Tensor.f64,
    summary : {
      n : int,
      p : int,
      q : int,
      nGroups : int vector,
      reml : bool,
      sigma : real,
      logLik : real,
      deviance : real,
      aic : real,
      bic : real,
      remlGradientNorm : real,
      iterations : int,
      converged : bool
    }
  }

  type glmer_snapshot = {
    fixedEffects : MixedEffects.fixed_effect_row vector,
    randomEffects : MixedEffects.random_effect_block vector,
    varianceComponents : MixedEffects.var_comp_row vector,
    summary : {
      n : int,
      p : int,
      q : int,
      nGroups : int vector,
      nAgq : int,
      dispersion : real,
      logLik : real,
      deviance : real,
      aic : real,
      bic : real,
      iterations : int,
      converged : bool
    }
  }

  type cox_snapshot = {
    coefTable : Regression.coef_row vector,
    params : Tensor.f64,
    covParams : Tensor.f64,
    linearPredictors : Tensor.f64,
    summary : {
      n : int,
      nEvents : int,
      rank : int,
      logLik : real,
      nullLogLik : real,
      lrtStat : real,
      lrtPValue : real,
      scoreStat : real,
      scorePValue : real,
      waldStat : real,
      waldPValue : real,
      concordance : real,
      concordanceSe : real,
      scoreNorm : real,
      iterations : int,
      converged : bool
    }
  }

  type aft_snapshot = {
    coefTable : Regression.coef_row vector,
    params : Tensor.f64,
    scale : real,
    shape : real option,
    covParams : Tensor.f64,
    summary : {
      dist : Survival.aft_dist,
      n : int,
      nEvents : int,
      scale : real,
      scaleSe : real,
      shape : real option,
      logLik : real,
      nullLogLik : real,
      lrtStat : real,
      lrtPValue : real,
      aic : real,
      bic : real,
      scoreNorm : real,
      iterations : int,
      converged : bool
    }
  }

  type arima_snapshot = {
    coefTable : Regression.coef_row vector,
    params : {
      ar : Tensor.f64,
      ma : Tensor.f64,
      sar : Tensor.f64,
      sma : Tensor.f64,
      trend : real option,
      exog : Tensor.f64 option
    },
    residuals : Tensor.f64,
    fitted : Tensor.f64,
    summary : {
      order : TimeSeries.arima_order,
      seasonal : TimeSeries.seasonal_order,
      n : int,
      nEff : int,
      sigma2 : real,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      converged : bool
    }
  }

  type var_snapshot = {
    coefs : {
      coefs : Tensor.f64,
      intercept : Tensor.f64 option,
      cov : Tensor.f64
    },
    residuals : Tensor.f64,
    summary : {
      lags : int,
      k : int,
      nObs : int,
      logLik : real,
      aic : real,
      bic : real,
      hqic : real,
      fpe : real,
      isStable : bool
    }
  }

  type garch_snapshot = {
    coefTable : Regression.coef_row vector,
    qmlCoefTable : Regression.coef_row vector,
    volatility : Tensor.f64,
    residuals : Tensor.f64,
    stdResiduals : Tensor.f64,
    summary : {
      model : TimeSeries.garch_model,
      dist : TimeSeries.garch_dist,
      p : int,
      q : int,
      n : int,
      logLik : real,
      aic : real,
      bic : real,
      persistence : real,
      converged : bool
    }
  }

  datatype model =
      Ols of ols_snapshot
    | Glm of glm_snapshot
    | Gam of gam_snapshot
    | Lmer of lmer_snapshot
    | Glmer of glmer_snapshot
    | Cox of cox_snapshot
    | Aft of aft_snapshot
    | Arima of arima_snapshot
    | Var of var_snapshot
    | Garch of garch_snapshot
    | InferenceData of Mcmc.inference_data

  type rstat_header = {
    version : int,
    modelType : string,
    metadata : (string * string) list,
    tensors : TensorSafetensors.entry_info list
  }

  val formatVersion : int = 1
  val magicTag : string = "RST1"
  val headerFixedBytes : int = 24

  fun modelTypeName (m : model) : string =
    case m of
      Ols _ => "Ols"
    | Glm _ => "Glm"
    | Gam _ => "Gam"
    | Lmer _ => "Lmer"
    | Glmer _ => "Glmer"
    | Cox _ => "Cox"
    | Aft _ => "Aft"
    | Arima _ => "Arima"
    | Var _ => "Var"
    | Garch _ => "Garch"
    | InferenceData _ => "InferenceData"

  (* ---- Numeric / Finite / JSON Helpers ---- *)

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

  fun jsonReal (label : string, x : real) : Json.value =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, label ^ " must be finite")
    else if Real.== (x, 0.0) then Json.Number "0"
    else
      let
        val raw = Real.fmt (StringCvt.GEN (SOME 17)) x
      in
        Json.Number (String.map (fn #"~" => #"-" | c => c) raw)
      end

  fun jsonOptReal (label : string, xOpt : real option) : Json.value =
    case xOpt of
      NONE => Json.Null
    | SOME x => jsonReal (label, x)

  fun jsonStringVec (v : string vector) : Json.value =
    Json.Array (Vector.foldr (fn (s, acc) => Json.String s :: acc) [] v)

  fun jsonIntVec (v : int vector) : Json.value =
    Json.Array (Vector.foldr (fn (i, acc) => Json.int i :: acc) [] v)

  fun reqField (obj : Json.value, key : string) : Json.value =
    case Json.getField (key, obj) of
      SOME v => v
    | NONE => StatsError.fail (StatsError.InvalidFormat, "missing JSON field '" ^ key ^ "'")

  fun reqString (obj : Json.value, key : string) : string =
    case Json.toStringVal (reqField (obj, key)) of
      SOME s => s
    | NONE => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must be a string")

  fun reqInt (obj : Json.value, key : string) : int =
    case Json.toInt (reqField (obj, key)) of
      SOME n => n
    | NONE => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must fit in int")

  fun optInt (obj : Json.value, key : string) : int option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v =>
        (case Json.toInt v of
           SOME n => SOME n
         | NONE => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must fit in int"))

  fun reqBool (obj : Json.value, key : string) : bool =
    case Json.toBool (reqField (obj, key)) of
      SOME b => b
    | NONE => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must be a bool")

  fun reqReal (obj : Json.value, key : string) : real =
    case reqField (obj, key) of
      v as Json.Number s =>
        (case Json.toReal v of
           SOME r => checkFiniteReal ("JSON field '" ^ key ^ "'", r)
         | NONE => StatsError.fail (StatsError.NonFiniteInput, "JSON field '" ^ key ^ "' overflows to non-finite: " ^ s))
    | _ => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must be a finite number")

  fun optReal (obj : Json.value, key : string) : real option =
    case Json.getField (key, obj) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (v as Json.Number s) =>
        (case Json.toReal v of
           SOME r => SOME (checkFiniteReal ("JSON field '" ^ key ^ "'", r))
         | NONE => StatsError.fail (StatsError.NonFiniteInput, "JSON field '" ^ key ^ "' overflows to non-finite: " ^ s))
    | SOME _ => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must be a finite number")

  fun reqStringVec (obj : Json.value, key : string, maxLen : int) : string vector =
    case Json.toArray (reqField (obj, key)) of
      NONE => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must be an array")
    | SOME xs =>
        let
          val n = List.length xs
          val () =
            if n > maxLen then
              StatsError.fail (StatsError.LimitExceeded, "JSON array '" ^ key ^ "' length exceeds limit")
            else ()
        in
          Vector.fromList (List.map (fn v =>
            case Json.toStringVal v of
              SOME s => s
            | NONE => StatsError.fail (StatsError.InvalidFormat, "JSON array '" ^ key ^ "' must contain strings")) xs)
        end

  fun reqIntVec (obj : Json.value, key : string, maxLen : int) : int vector =
    case Json.toArray (reqField (obj, key)) of
      NONE => StatsError.fail (StatsError.InvalidFormat, "JSON field '" ^ key ^ "' must be an array")
    | SOME xs =>
        let
          val n = List.length xs
          val () =
            if n > maxLen then
              StatsError.fail (StatsError.LimitExceeded, "JSON array '" ^ key ^ "' length exceeds limit")
            else ()
        in
          Vector.fromList (List.map (fn v =>
            case Json.toInt v of
              SOME i => i
            | NONE => StatsError.fail (StatsError.InvalidFormat, "JSON array '" ^ key ^ "' must contain ints")) xs)
        end

  fun checkIntRange (label : string, v : int, lo : int, hi : int) : unit =
    if v < lo then
      StatsError.fail (StatsError.InvalidFormat, label ^ " (" ^ Int.toString v ^ ") must be >= " ^ Int.toString lo)
    else if v > hi then
      StatsError.fail (StatsError.LimitExceeded, label ^ " (" ^ Int.toString v ^ ") exceeds limit " ^ Int.toString hi)
    else ()

  (* ---- Tensor Lookup & Packing Helpers ---- *)

  type tensor_table = DynTensor.t StringMap.map

  fun buildTensorTable (tbl : (string * DynTensor.t) list) : tensor_table =
    List.foldl (fn ((k, v), acc) =>
      if StringMap.member (acc, k) then
        StatsError.fail (StatsError.InvalidFormat, "duplicate tensor '" ^ k ^ "' in .rstat payload")
      else
        StringMap.insert (acc, k, v)) StringMap.empty tbl

  fun findTensor (tbl : tensor_table, name : string) : DynTensor.t =
    case StringMap.find (tbl, name) of
      SOME t => t
    | NONE => StatsError.fail (StatsError.InvalidFormat, "missing tensor '" ^ name ^ "' in .rstat payload")

  fun findOptTensor (tbl : tensor_table, name : string) : DynTensor.t option =
    StringMap.find (tbl, name)

  fun getF64 (tbl, name) : Tensor.f64 =
    let
      val t =
        DynTensor.unpackExn TensorDtype.f64 (findTensor (tbl, name))
        handle TensorError.TensorError {message, ...} =>
          StatsError.fail (StatsError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)
    in
      checkFiniteF64 (name, t)
    end

  fun getOptF64 (tbl, name) : Tensor.f64 option =
    case findOptTensor (tbl, name) of
      NONE => NONE
    | SOME dyn =>
        let
          val t =
            DynTensor.unpackExn TensorDtype.f64 dyn
            handle TensorError.TensorError {message, ...} =>
              StatsError.fail (StatsError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)
        in
          SOME (checkFiniteF64 (name, t))
        end

  fun getI64 (tbl, name) : Tensor.i64 =
    DynTensor.unpackExn TensorDtype.i64 (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      StatsError.fail (StatsError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun getU8 (tbl, name) : Tensor.u8 =
    DynTensor.unpackExn TensorDtype.u8 (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      StatsError.fail (StatsError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun getMask (tbl, name) : Tensor.mask =
    DynTensor.unpackExn TensorDtype.bool (findTensor (tbl, name))
    handle TensorError.TensorError {message, ...} =>
      StatsError.fail (StatsError.InvalidFormat, "tensor '" ^ name ^ "': " ^ message)

  fun checkShape (name : string, t : 'a Tensor.t, expected : int list) : unit =
    if Tensor.shape t = expected then ()
    else StatsError.fail (StatsError.ShapeMismatch, "tensor '" ^ name ^ "' has unexpected shape")

  fun packCoefTable (prefix : string, rows : Regression.coef_row vector)
      : (string * DynTensor.t) list * Json.value =
    let
      val p = Vector.length rows
      val vals = RealArray.array (p * 6, 0.0)
      val alArr = Word8Array.array (p, 0w0)
      fun fill i =
        if i >= p then ()
        else
          let
            val r = Vector.sub (rows, i)
            val base = i * 6
            val _ = checkFiniteReal (prefix ^ ".estimate", #estimate r)
            val _ = checkFiniteReal (prefix ^ ".se", #se r)
            val _ = checkFiniteReal (prefix ^ ".stat", #stat r)
            val _ = checkFiniteReal (prefix ^ ".pValue", #pValue r)
            val _ = checkFiniteReal (prefix ^ ".ciLo", #ciLo r)
            val _ = checkFiniteReal (prefix ^ ".ciHi", #ciHi r)
          in
            RealArray.update (vals, base, #estimate r);
            RealArray.update (vals, base + 1, #se r);
            RealArray.update (vals, base + 2, #stat r);
            RealArray.update (vals, base + 3, #pValue r);
            RealArray.update (vals, base + 4, #ciLo r);
            RealArray.update (vals, base + 5, #ciHi r);
            Word8Array.update (alArr, i, if #aliased r then 0w1 else 0w0);
            fill (i + 1)
          end
      val () = fill 0
      val names = jsonStringVec (Vector.map #name rows)
      val tensors = [
        (prefix ^ "_values", DynTensor.F64 (Tensor.fromRealVector ([p, 6], RealArray.vector vals))),
        (prefix ^ "_aliased", DynTensor.U8 (Tensor.fromVector TensorDtype.u8 ([p],
           Vector.tabulate (p, fn i => Word8Array.sub (alArr, i)))))
      ]
    in
      (tensors, names)
    end

  fun unpackCoefTable (lim : StatsLimits.t, prefix : string, namesJson : Json.value,
                       tbl : tensor_table) : Regression.coef_row vector =
    let
      val names =
        case Json.toArray namesJson of
          NONE => StatsError.fail (StatsError.InvalidFormat, prefix ^ " names must be a JSON array")
        | SOME xs =>
            let
              val p = List.length xs
              val () = checkIntRange (prefix ^ " length", p, 0, #maxFeatures lim)
            in
              Vector.fromList (List.map (fn v =>
                case Json.toStringVal v of
                  SOME s => s
                | NONE => StatsError.fail (StatsError.InvalidFormat, prefix ^ " names must be strings")) xs)
            end
      val p = Vector.length names
      val valsT = getF64 (tbl, prefix ^ "_values")
      val alT = getU8 (tbl, prefix ^ "_aliased")
      val () = checkShape (prefix ^ "_values", valsT, [p, 6])
      val () = checkShape (prefix ^ "_aliased", alT, [p])
      val rv = Tensor.toRealVector valsT
      val av = Tensor.toVector (Tensor.contiguous alT)
    in
      Vector.tabulate (p, fn i =>
        let val base = i * 6
        in
          {
            name = Vector.sub (names, i),
            estimate = RealVector.sub (rv, base),
            se = RealVector.sub (rv, base + 1),
            stat = RealVector.sub (rv, base + 2),
            pValue = RealVector.sub (rv, base + 3),
            ciLo = RealVector.sub (rv, base + 4),
            ciHi = RealVector.sub (rv, base + 5),
            aliased = Vector.sub (av, i) <> 0w0
          }
        end)
    end

  fun packFixedEffects (prefix : string, rows : MixedEffects.fixed_effect_row vector)
      : (string * DynTensor.t) list * Json.value =
    let
      val p = Vector.length rows
      val vals = RealArray.array (p * 6, 0.0)
      val hasDf = Word8Array.array (p, 0w0)
      val dfArr = RealArray.array (p, 0.0)
      fun fill i =
        if i >= p then ()
        else
          let
            val r = Vector.sub (rows, i)
            val base = i * 6
            val _ = checkFiniteReal (prefix ^ ".estimate", #estimate r)
            val _ = checkFiniteReal (prefix ^ ".se", #se r)
            val _ = checkFiniteReal (prefix ^ ".stat", #stat r)
            val _ = checkFiniteReal (prefix ^ ".pValue", #pValue r)
            val _ = checkFiniteReal (prefix ^ ".ciLo", #ciLo r)
            val _ = checkFiniteReal (prefix ^ ".ciHi", #ciHi r)
          in
            RealArray.update (vals, base, #estimate r);
            RealArray.update (vals, base + 1, #se r);
            RealArray.update (vals, base + 2, #stat r);
            RealArray.update (vals, base + 3, #pValue r);
            RealArray.update (vals, base + 4, #ciLo r);
            RealArray.update (vals, base + 5, #ciHi r);
            (case #df r of
               NONE => Word8Array.update (hasDf, i, 0w0)
             | SOME d =>
                 (ignore (checkFiniteReal (prefix ^ ".df", d));
                  Word8Array.update (hasDf, i, 0w1);
                  RealArray.update (dfArr, i, d)));
            fill (i + 1)
          end
      val () = fill 0
      val names = jsonStringVec (Vector.map #name rows)
      val tensors = [
        (prefix ^ "_values", DynTensor.F64 (Tensor.fromRealVector ([p, 6], RealArray.vector vals))),
        (prefix ^ "_has_df", DynTensor.U8 (Tensor.fromVector TensorDtype.u8 ([p],
           Vector.tabulate (p, fn i => Word8Array.sub (hasDf, i))))),
        (prefix ^ "_df", DynTensor.F64 (Tensor.fromRealVector ([p], RealArray.vector dfArr)))
      ]
    in
      (tensors, names)
    end

  fun unpackFixedEffects (lim : StatsLimits.t, prefix : string, namesJson : Json.value,
                          tbl : tensor_table) : MixedEffects.fixed_effect_row vector =
    let
      val names =
        case Json.toArray namesJson of
          NONE => StatsError.fail (StatsError.InvalidFormat, prefix ^ " names must be a JSON array")
        | SOME xs =>
            let
              val p = List.length xs
              val () = checkIntRange (prefix ^ " length", p, 0, #maxFeatures lim)
            in
              Vector.fromList (List.map (fn v =>
                case Json.toStringVal v of
                  SOME s => s
                | NONE => StatsError.fail (StatsError.InvalidFormat, prefix ^ " names must be strings")) xs)
            end
      val p = Vector.length names
      val valsT = getF64 (tbl, prefix ^ "_values")
      val hasDfT = getU8 (tbl, prefix ^ "_has_df")
      val dfT = getF64 (tbl, prefix ^ "_df")
      val () = checkShape (prefix ^ "_values", valsT, [p, 6])
      val () = checkShape (prefix ^ "_has_df", hasDfT, [p])
      val () = checkShape (prefix ^ "_df", dfT, [p])
      val rv = Tensor.toRealVector valsT
      val hv = Tensor.toVector (Tensor.contiguous hasDfT)
      val dv = Tensor.toRealVector dfT
    in
      Vector.tabulate (p, fn i =>
        let val base = i * 6
        in
          {
            name = Vector.sub (names, i),
            estimate = RealVector.sub (rv, base),
            se = RealVector.sub (rv, base + 1),
            df = if Vector.sub (hv, i) <> 0w0 then SOME (RealVector.sub (dv, i)) else NONE,
            stat = RealVector.sub (rv, base + 2),
            pValue = RealVector.sub (rv, base + 3),
            ciLo = RealVector.sub (rv, base + 4),
            ciHi = RealVector.sub (rv, base + 5)
          }
        end)
    end

  fun packMixedBlocks (reBlocks : MixedEffects.random_effect_block vector,
                       vcRows : MixedEffects.var_comp_row vector)
      : (string * DynTensor.t) list * Json.value * Json.value =
    let
      val nRe = Vector.length reBlocks
      val nVc = Vector.length vcRows
      fun goRe (i, tAcc, jAcc) =
        if i >= nRe then (List.rev tAcc, Json.Array (List.rev jAcc))
        else
          let
            val b = Vector.sub (reBlocks, i)
            val pfx = "re_" ^ Int.toString i
            val lbls = Tensor.contiguous (#groupLabels b)
            val ests = checkFiniteF64 (pfx ^ "_estimates", #estimates b)
            val cv = checkFiniteF64 (pfx ^ "_cond_var", #condVar b)
            val meta = Json.Object [
              ("term_name", Json.String (#termName b)),
              ("col_names", jsonStringVec (#colNames b))
            ]
          in
            goRe (i + 1,
              (pfx ^ "_cond_var", DynTensor.F64 cv) ::
              (pfx ^ "_estimates", DynTensor.F64 ests) ::
              (pfx ^ "_group_labels", DynTensor.I64 lbls) :: tAcc,
              meta :: jAcc)
          end
      fun goVc (i, tAcc, jAcc) =
        if i >= nVc then (List.rev tAcc, Json.Array (List.rev jAcc))
        else
          let
            val r = Vector.sub (vcRows, i)
            val pfx = "vc_" ^ Int.toString i
            val cov = checkFiniteF64 (pfx ^ "_cov", #cov r)
            val corr = checkFiniteF64 (pfx ^ "_corr", #corr r)
            val sd = checkFiniteF64 (pfx ^ "_sd", #sd r)
            val meta = Json.Object [
              ("term_name", Json.String (#termName r)),
              ("col_names", jsonStringVec (#colNames r))
            ]
          in
            goVc (i + 1,
              (pfx ^ "_sd", DynTensor.F64 sd) ::
              (pfx ^ "_corr", DynTensor.F64 corr) ::
              (pfx ^ "_cov", DynTensor.F64 cov) :: tAcc,
              meta :: jAcc)
          end
      val (reT, reJ) = goRe (0, [], [])
      val (vcT, vcJ) = goVc (0, [], [])
    in
      (reT @ vcT, reJ, vcJ)
    end

  fun unpackMixedBlocks (lim : StatsLimits.t, reJson : Json.value, vcJson : Json.value,
                         tbl : tensor_table)
      : MixedEffects.random_effect_block vector * MixedEffects.var_comp_row vector =
    let
      val reList =
        case Json.toArray reJson of
          SOME xs => xs
        | NONE => StatsError.fail (StatsError.InvalidFormat, "random_effects must be a JSON array")
      val vcList =
        case Json.toArray vcJson of
          SOME xs => xs
        | NONE => StatsError.fail (StatsError.InvalidFormat, "variance_components must be a JSON array")
      val () = checkIntRange ("n_random_blocks", List.length reList, 0, #maxGroups lim)
      val () = checkIntRange ("n_var_comps", List.length vcList, 0, #maxGroups lim)
      val reVec = Vector.fromList (ListPair.map (fn (i, j) =>
        let
          val pfx = "re_" ^ Int.toString i
          val tn = reqString (j, "term_name")
          val cn = reqStringVec (j, "col_names", #maxFeatures lim)
          val lbls = getI64 (tbl, pfx ^ "_group_labels")
          val ests = getF64 (tbl, pfx ^ "_estimates")
          val cv = getF64 (tbl, pfx ^ "_cond_var")
          val nG = case Tensor.shape lbls of [g] => g | _ => StatsError.fail (StatsError.ShapeMismatch, pfx ^ "_group_labels must be 1-D")
          val () = checkIntRange (pfx ^ " group count", nG, 0, #maxGroups lim)
          val q = Vector.length cn
          val () = checkShape (pfx ^ "_estimates", ests, [nG, q])
          val () = checkShape (pfx ^ "_cond_var", cv, [nG, q])
        in
          {termName = tn, groupLabels = lbls, colNames = cn, estimates = ests, condVar = cv}
        end) (List.tabulate (List.length reList, fn i => i), reList))
      val vcVec = Vector.fromList (ListPair.map (fn (i, j) =>
        let
          val pfx = "vc_" ^ Int.toString i
          val tn = reqString (j, "term_name")
          val cn = reqStringVec (j, "col_names", #maxFeatures lim)
          val cov = getF64 (tbl, pfx ^ "_cov")
          val corr = getF64 (tbl, pfx ^ "_corr")
          val sd = getF64 (tbl, pfx ^ "_sd")
          val q = Vector.length cn
          val () = checkShape (pfx ^ "_cov", cov, [q, q])
          val () = checkShape (pfx ^ "_corr", corr, [q, q])
          val () = checkShape (pfx ^ "_sd", sd, [q])
        in
          {termName = tn, colNames = cn, cov = cov, corr = corr, sd = sd}
        end) (List.tabulate (List.length vcList, fn i => i), vcList))
    in
      (reVec, vcVec)
    end

  (* ---- Enum String Codecs ---- *)

  fun aftDistToString (d : Survival.aft_dist) : string =
    case d of
      Survival.AftWeibull => "Weibull"
    | Survival.AftExponential => "Exponential"
    | Survival.AftLogNormal => "LogNormal"
    | Survival.AftLogLogistic => "LogLogistic"
    | Survival.AftGenGamma => "GenGamma"

  fun stringToAftDist (s : string) : Survival.aft_dist =
    case s of
      "Weibull" => Survival.AftWeibull
    | "Exponential" => Survival.AftExponential
    | "LogNormal" => Survival.AftLogNormal
    | "LogLogistic" => Survival.AftLogLogistic
    | "GenGamma" => Survival.AftGenGamma
    | _ => StatsError.fail (StatsError.InvalidFormat, "unknown AFT dist '" ^ s ^ "'")

  fun garchModelToString (m : TimeSeries.garch_model) : string =
    case m of
      TimeSeries.Garch => "Garch"
    | TimeSeries.Egarch => "Egarch"
    | TimeSeries.GjrGarch => "GjrGarch"
    | TimeSeries.Aparch => "Aparch"

  fun stringToGarchModel (s : string) : TimeSeries.garch_model =
    case s of
      "Garch" => TimeSeries.Garch
    | "Egarch" => TimeSeries.Egarch
    | "GjrGarch" => TimeSeries.GjrGarch
    | "Aparch" => TimeSeries.Aparch
    | _ => StatsError.fail (StatsError.InvalidFormat, "unknown GARCH model '" ^ s ^ "'")

  fun garchDistToString (d : TimeSeries.garch_dist) : string =
    case d of
      TimeSeries.InnovNormal => "Normal"
    | TimeSeries.InnovStudentT => "StudentT"
    | TimeSeries.InnovSkewT => "SkewT"
    | TimeSeries.InnovGed => "Ged"

  fun stringToGarchDist (s : string) : TimeSeries.garch_dist =
    case s of
      "Normal" => TimeSeries.InnovNormal
    | "StudentT" => TimeSeries.InnovStudentT
    | "SkewT" => TimeSeries.InnovSkewT
    | "Ged" => TimeSeries.InnovGed
    | _ => StatsError.fail (StatsError.InvalidFormat, "unknown GARCH dist '" ^ s ^ "'")

  (* ---- Snapshot Extractors ---- *)

  fun snapshotOls (fit : Regression.ols_fit) : ols_snapshot = {
    coefTable = Regression.coefTable fit,
    params = Regression.params fit,
    covParams = Regression.covParams fit,
    fittedValues = Regression.fittedValues fit,
    residuals = Regression.residuals fit,
    summary = Regression.summary fit
  }

  fun snapshotGlm (fit : Glm.glm_fit) : glm_snapshot = {
    coefTable = Glm.coefTable fit,
    residuals = Glm.residuals Glm.ResidResponse fit,
    summary = Glm.summary fit
  }

  fun snapshotGam (fit : Gam.gam_fit) : gam_snapshot = {
    coefTable = Gam.coefTable fit,
    smoothTable = Gam.smoothTable fit,
    effectiveDf = Gam.effectiveDf fit,
    summary = Gam.summary fit
  }

  fun snapshotLmer (fit : MixedEffects.lmer_fit) : lmer_snapshot = {
    fixedEffects = MixedEffects.fixedEffects MixedEffects.DfAsymptotic fit,
    randomEffects = MixedEffects.randomEffects fit,
    varianceComponents = MixedEffects.varianceComponents fit,
    icc = MixedEffects.icc fit,
    params = MixedEffects.lmerParams fit,
    covParams = MixedEffects.lmerCovParams MixedEffects.DfAsymptotic fit,
    fitted = MixedEffects.lmerFitted fit,
    residuals = MixedEffects.lmerResiduals fit,
    summary = MixedEffects.summaryLmer fit
  }

  fun snapshotGlmer (fit : MixedEffects.glmer_fit) : glmer_snapshot = {
    fixedEffects = MixedEffects.glmerFixedEffects fit,
    randomEffects = MixedEffects.glmerRandomEffects fit,
    varianceComponents = MixedEffects.glmerVarianceComponents fit,
    summary = MixedEffects.glmerSummary fit
  }

  fun snapshotCox (fit : Survival.cox_fit) : cox_snapshot = {
    coefTable = Survival.coxCoefTable fit,
    params = Survival.coxParams fit,
    covParams = Survival.coxCovParams fit,
    linearPredictors = Survival.coxLinearPredictors fit,
    summary = Survival.coxSummary fit
  }

  fun snapshotAft (fit : Survival.aft_fit) : aft_snapshot = {
    coefTable = Survival.aftCoefTable fit,
    params = Survival.aftParams fit,
    scale = Survival.aftScale fit,
    shape = Survival.aftShape fit,
    covParams = Survival.aftCovParams fit,
    summary = Survival.aftSummary fit
  }

  fun snapshotArima (fit : TimeSeries.arima_fit) : arima_snapshot = {
    coefTable = TimeSeries.arimaCoefTable fit,
    params = TimeSeries.arimaParams fit,
    residuals = TimeSeries.arimaResiduals fit,
    fitted = TimeSeries.arimaFitted fit,
    summary = TimeSeries.arimaSummary fit
  }

  fun snapshotVar (fit : TimeSeries.var_fit) : var_snapshot = {
    coefs = TimeSeries.varCoefs fit,
    residuals = TimeSeries.varResiduals fit,
    summary = TimeSeries.varSummary fit
  }

  fun snapshotGarch (fit : TimeSeries.garch_fit) : garch_snapshot = {
    coefTable = TimeSeries.garchCoefTable fit,
    qmlCoefTable = TimeSeries.garchQmlCoefTable fit,
    volatility = TimeSeries.garchVolatility fit,
    residuals = TimeSeries.garchResiduals fit,
    stdResiduals = TimeSeries.garchStdResiduals fit,
    summary = TimeSeries.garchSummary fit
  }

  (* ---- Serialization of Models ---- *)

  fun serializeModel (m : model) : string * (string * Json.value) list * (string * DynTensor.t) list =
    case m of
      Ols s =>
        let
          val sm = #summary s
          val p = Tensor.size (#params s)
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val paramsT = checkFiniteF64 ("params", #params s)
          val covT = checkFiniteF64 ("cov_params", #covParams s)
          val fitT = checkFiniteF64 ("fitted_values", #fittedValues s)
          val resT = checkFiniteF64 ("residuals", #residuals s)
        in
          ("Ols",
           [("n_samples", Json.int (#n sm)),
            ("n_features", Json.int p),
            ("rank", Json.int (#rank sm)),
            ("df_model", Json.int (#dfModel sm)),
            ("df_resid", Json.int (#dfResid sm)),
            ("r_squared", jsonReal ("r_squared", #rSquared sm)),
            ("adj_r_squared", jsonReal ("adj_r_squared", #adjRSquared sm)),
            ("f_stat", jsonReal ("f_stat", #fStat sm)),
            ("f_p_value", jsonReal ("f_p_value", #fPValue sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("aicc", jsonReal ("aicc", #aicc sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("sigma", jsonReal ("sigma", #sigma sm)),
            ("coef_names", coefNames)],
           [("params", DynTensor.F64 paramsT),
            ("cov_params", DynTensor.F64 covT),
            ("fitted_values", DynTensor.F64 fitT),
            ("residuals", DynTensor.F64 resT)] @ coefT)
        end
    | Glm s =>
        let
          val sm = #summary s
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val resT = checkFiniteF64 ("residuals", #residuals s)
        in
          ("Glm",
           [("n_samples", Json.int (#n sm)),
            ("n_features", Json.int (Vector.length (#coefTable s))),
            ("df_null", Json.int (#dfNull sm)),
            ("df_resid", Json.int (#dfResid sm)),
            ("deviance", jsonReal ("deviance", #deviance sm)),
            ("null_deviance", jsonReal ("null_deviance", #nullDeviance sm)),
            ("pearson_chi2", jsonReal ("pearson_chi2", #pearsonChi2 sm)),
            ("dispersion", jsonReal ("dispersion", #dispersion sm)),
            ("theta", jsonOptReal ("theta", #theta sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("aicc", jsonReal ("aicc", #aicc sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("pseudo_r2_mcfadden", jsonReal ("pseudo_r2_mcfadden", #pseudoR2McFadden sm)),
            ("pseudo_r2_nagelkerke", jsonReal ("pseudo_r2_nagelkerke", #pseudoR2Nagelkerke sm)),
            ("iterations", Json.int (#iterations sm)),
            ("converged", Json.Bool (#converged sm)),
            ("coef_names", coefNames)],
           [("residuals", DynTensor.F64 resT)] @ coefT)
        end
    | Gam s =>
        let
          val sm = #summary s
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val smoothJson = Json.Array (Vector.foldr (fn (sr : Gam.smooth_row, acc) =>
            Json.Object [
              ("name", Json.String (#name sr)),
              ("edf", jsonReal ("smooth.edf", #edf sr)),
              ("ref_df", jsonReal ("smooth.ref_df", #refDf sr)),
              ("stat", jsonReal ("smooth.stat", #stat sr)),
              ("p_value", jsonReal ("smooth.p_value", #pValue sr)),
              ("lambda", Json.Array (Vector.foldr (fn (l, a) => jsonReal ("smooth.lambda", l) :: a) [] (#lambda sr)))
            ] :: acc) [] (#smoothTable s))
        in
          ("Gam",
           [("n_samples", Json.int (#n sm)),
            ("n_features", Json.int (Vector.length (#coefTable s))),
            ("n_smooths", Json.int (Vector.length (#smoothTable s))),
            ("effective_df", jsonReal ("effective_df", #effectiveDf s)),
            ("edf", jsonReal ("edf", #edf sm)),
            ("df_resid", jsonReal ("df_resid", #dfResid sm)),
            ("deviance", jsonReal ("deviance", #deviance sm)),
            ("null_deviance", jsonReal ("null_deviance", #nullDeviance sm)),
            ("deviance_explained", jsonReal ("deviance_explained", #devianceExplained sm)),
            ("scale", jsonReal ("scale", #scale sm)),
            ("gcv", jsonReal ("gcv", #gcv sm)),
            ("ubre", jsonReal ("ubre", #ubre sm)),
            ("reml", jsonReal ("reml", #reml sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("iterations", Json.int (#iterations sm)),
            ("converged", Json.Bool (#converged sm)),
            ("coef_names", coefNames),
            ("smooth_table", smoothJson)],
           coefT)
        end
    | Lmer s =>
        let
          val sm = #summary s
          val (feT, feNames) = packFixedEffects ("fe", #fixedEffects s)
          val (blkT, reJson, vcJson) = packMixedBlocks (#randomEffects s, #varianceComponents s)
          val paramsT = checkFiniteF64 ("params", #params s)
          val covT = checkFiniteF64 ("cov_params", #covParams s)
          val fitT = checkFiniteF64 ("fitted", #fitted s)
          val resT = checkFiniteF64 ("residuals", #residuals s)
        in
          ("Lmer",
           [("n_samples", Json.int (#n sm)),
            ("n_features", Json.int (#p sm)),
            ("q", Json.int (#q sm)),
            ("n_groups", jsonIntVec (#nGroups sm)),
            ("reml", Json.Bool (#reml sm)),
            ("sigma", jsonReal ("sigma", #sigma sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("deviance", jsonReal ("deviance", #deviance sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("reml_gradient_norm", jsonReal ("reml_gradient_norm", #remlGradientNorm sm)),
            ("iterations", Json.int (#iterations sm)),
            ("converged", Json.Bool (#converged sm)),
            ("icc_adjusted", jsonReal ("icc_adjusted", #adjusted (#icc s))),
            ("icc_unadjusted", jsonReal ("icc_unadjusted", #unadjusted (#icc s))),
            ("fe_names", feNames),
            ("random_effects", reJson),
            ("variance_components", vcJson)],
           [("params", DynTensor.F64 paramsT),
            ("cov_params", DynTensor.F64 covT),
            ("fitted", DynTensor.F64 fitT),
            ("residuals", DynTensor.F64 resT)] @ feT @ blkT)
        end
    | Glmer s =>
        let
          val sm = #summary s
          val (feT, feNames) = packFixedEffects ("fe", #fixedEffects s)
          val (blkT, reJson, vcJson) = packMixedBlocks (#randomEffects s, #varianceComponents s)
        in
          ("Glmer",
           [("n_samples", Json.int (#n sm)),
            ("n_features", Json.int (#p sm)),
            ("q", Json.int (#q sm)),
            ("n_groups", jsonIntVec (#nGroups sm)),
            ("n_agq", Json.int (#nAgq sm)),
            ("dispersion", jsonReal ("dispersion", #dispersion sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("deviance", jsonReal ("deviance", #deviance sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("iterations", Json.int (#iterations sm)),
            ("converged", Json.Bool (#converged sm)),
            ("fe_names", feNames),
            ("random_effects", reJson),
            ("variance_components", vcJson)],
           feT @ blkT)
        end
    | Cox s =>
        let
          val sm = #summary s
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val paramsT = checkFiniteF64 ("params", #params s)
          val covT = checkFiniteF64 ("cov_params", #covParams s)
          val lpT = checkFiniteF64 ("linear_predictors", #linearPredictors s)
        in
          ("Cox",
           [("n_samples", Json.int (#n sm)),
            ("n_events", Json.int (#nEvents sm)),
            ("n_features", Json.int (Tensor.size (#params s))),
            ("rank", Json.int (#rank sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("null_log_lik", jsonReal ("null_log_lik", #nullLogLik sm)),
            ("lrt_stat", jsonReal ("lrt_stat", #lrtStat sm)),
            ("lrt_p_value", jsonReal ("lrt_p_value", #lrtPValue sm)),
            ("score_stat", jsonReal ("score_stat", #scoreStat sm)),
            ("score_p_value", jsonReal ("score_p_value", #scorePValue sm)),
            ("wald_stat", jsonReal ("wald_stat", #waldStat sm)),
            ("wald_p_value", jsonReal ("wald_p_value", #waldPValue sm)),
            ("concordance", jsonReal ("concordance", #concordance sm)),
            ("concordance_se", jsonReal ("concordance_se", #concordanceSe sm)),
            ("score_norm", jsonReal ("score_norm", #scoreNorm sm)),
            ("iterations", Json.int (#iterations sm)),
            ("converged", Json.Bool (#converged sm)),
            ("coef_names", coefNames)],
           [("params", DynTensor.F64 paramsT),
            ("cov_params", DynTensor.F64 covT),
            ("linear_predictors", DynTensor.F64 lpT)] @ coefT)
        end
    | Aft s =>
        let
          val sm = #summary s
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val paramsT = checkFiniteF64 ("params", #params s)
          val covT = checkFiniteF64 ("cov_params", #covParams s)
        in
          ("Aft",
           [("dist", Json.String (aftDistToString (#dist sm))),
            ("n_samples", Json.int (#n sm)),
            ("n_events", Json.int (#nEvents sm)),
            ("n_features", Json.int (Tensor.size (#params s))),
            ("scale", jsonReal ("scale", #scale s)),
            ("shape", jsonOptReal ("shape", #shape s)),
            ("scale_se", jsonReal ("scale_se", #scaleSe sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("null_log_lik", jsonReal ("null_log_lik", #nullLogLik sm)),
            ("lrt_stat", jsonReal ("lrt_stat", #lrtStat sm)),
            ("lrt_p_value", jsonReal ("lrt_p_value", #lrtPValue sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("score_norm", jsonReal ("score_norm", #scoreNorm sm)),
            ("iterations", Json.int (#iterations sm)),
            ("converged", Json.Bool (#converged sm)),
            ("coef_names", coefNames)],
           [("params", DynTensor.F64 paramsT),
            ("cov_params", DynTensor.F64 covT)] @ coefT)
        end
    | Arima s =>
        let
          val sm = #summary s
          val ps = #params s
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val arT = checkFiniteF64 ("ar", #ar ps)
          val maT = checkFiniteF64 ("ma", #ma ps)
          val sarT = checkFiniteF64 ("sar", #sar ps)
          val smaT = checkFiniteF64 ("sma", #sma ps)
          val resT = checkFiniteF64 ("residuals", #residuals s)
          val fitT = checkFiniteF64 ("fitted", #fitted s)
          val exogList =
            case #exog ps of
              NONE => []
            | SOME e => [("exog", DynTensor.F64 (checkFiniteF64 ("exog", e)))]
        in
          ("Arima",
           [("n_samples", Json.int (#n sm)),
            ("n_eff", Json.int (#nEff sm)),
            ("n_features", Json.int (Vector.length (#coefTable s))),
            ("p", Json.int (#p (#order sm))),
            ("d", Json.int (#d (#order sm))),
            ("q", Json.int (#q (#order sm))),
            ("sp", Json.int (#P (#seasonal sm))),
            ("sd", Json.int (#D (#seasonal sm))),
            ("sq", Json.int (#Q (#seasonal sm))),
            ("s_period", Json.int (#s (#seasonal sm))),
            ("trend", jsonOptReal ("trend", #trend ps)),
            ("sigma2", jsonReal ("sigma2", #sigma2 sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("aicc", jsonReal ("aicc", #aicc sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("converged", Json.Bool (#converged sm)),
            ("coef_names", coefNames)],
           [("ar", DynTensor.F64 arT),
            ("ma", DynTensor.F64 maT),
            ("sar", DynTensor.F64 sarT),
            ("sma", DynTensor.F64 smaT),
            ("residuals", DynTensor.F64 resT),
            ("fitted", DynTensor.F64 fitT)] @ exogList @ coefT)
        end
    | Var s =>
        let
          val sm = #summary s
          val cs = #coefs s
          val coefsT = checkFiniteF64 ("coefs", #coefs cs)
          val covT = checkFiniteF64 ("cov", #cov cs)
          val resT = checkFiniteF64 ("residuals", #residuals s)
          val icList =
            case #intercept cs of
              NONE => []
            | SOME ic => [("intercept", DynTensor.F64 (checkFiniteF64 ("intercept", ic)))]
        in
          ("Var",
           [("lags", Json.int (#lags sm)),
            ("k", Json.int (#k sm)),
            ("n_obs", Json.int (#nObs sm)),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("hqic", jsonReal ("hqic", #hqic sm)),
            ("fpe", jsonReal ("fpe", #fpe sm)),
            ("is_stable", Json.Bool (#isStable sm))],
           [("coefs", DynTensor.F64 coefsT),
            ("cov", DynTensor.F64 covT),
            ("residuals", DynTensor.F64 resT)] @ icList)
        end
    | Garch s =>
        let
          val sm = #summary s
          val (coefT, coefNames) = packCoefTable ("coef", #coefTable s)
          val (qmlT, qmlNames) = packCoefTable ("qml_coef", #qmlCoefTable s)
          val volT = checkFiniteF64 ("volatility", #volatility s)
          val resT = checkFiniteF64 ("residuals", #residuals s)
          val stdT = checkFiniteF64 ("std_residuals", #stdResiduals s)
        in
          ("Garch",
           [("model", Json.String (garchModelToString (#model sm))),
            ("dist", Json.String (garchDistToString (#dist sm))),
            ("p", Json.int (#p sm)),
            ("q", Json.int (#q sm)),
            ("n_samples", Json.int (#n sm)),
            ("n_features", Json.int (Vector.length (#coefTable s))),
            ("log_lik", jsonReal ("log_lik", #logLik sm)),
            ("aic", jsonReal ("aic", #aic sm)),
            ("bic", jsonReal ("bic", #bic sm)),
            ("persistence", jsonReal ("persistence", #persistence sm)),
            ("converged", Json.Bool (#converged sm)),
            ("coef_names", coefNames),
            ("qml_coef_names", qmlNames)],
           [("volatility", DynTensor.F64 volT),
            ("residuals", DynTensor.F64 resT),
            ("std_residuals", DynTensor.F64 stdT)] @ coefT @ qmlT)
        end
    | InferenceData idata =>
        let
          val nc = #nChains idata
          val nd = #nDraws idata
          val () =
            if nc < 1 orelse nd < 1 then
              StatsError.fail (StatsError.InvalidInput, "InferenceData must have nChains >= 1 and nDraws >= 1")
            else ()
          fun packNamed (pfx : string, xs : (string * Tensor.f64) list) =
            let
              fun go ([], _, tAcc, nAcc) = (List.rev tAcc, List.rev nAcc)
                | go ((nm, t) :: rest, seen, tAcc, nAcc) =
                    let
                      val () =
                        if nm = "" orelse StringSet.member (seen, nm) then
                          StatsError.fail (StatsError.InvalidInput, "invalid or duplicate InferenceData variable '" ^ nm ^ "'")
                        else ()
                      val () =
                        case Tensor.shape t of
                          c :: d :: _ =>
                            if c = nc andalso d = nd then ()
                            else StatsError.fail (StatsError.ShapeMismatch,
                              "InferenceData variable '" ^ nm ^ "' leading dims must be [nChains, nDraws]")
                        | _ => StatsError.fail (StatsError.ShapeMismatch,
                            "InferenceData variable '" ^ nm ^ "' must have rank >= 2")
                      val ft = checkFiniteF64 (pfx ^ "/" ^ nm, t)
                    in
                      go (rest, StringSet.add (seen, nm), (pfx ^ "/" ^ nm, DynTensor.F64 ft) :: tAcc, Json.String nm :: nAcc)
                    end
            in
              go (xs, StringSet.empty, [], [])
            end
          val (postT, postNames) = packNamed ("posterior", #posterior idata)
          val (ppT, ppNames) = packNamed ("posterior_predictive", #posteriorPredictive idata)
          val llT =
            case #logLikelihood idata of
              NONE => []
            | SOME ll =>
                (case Tensor.shape ll of
                   [c, d, _] =>
                     if c = nc andalso d = nd then
                       [("log_likelihood", DynTensor.F64 (checkFiniteF64 ("log_likelihood", ll)))]
                     else StatsError.fail (StatsError.ShapeMismatch, "log_likelihood leading dims must be [nChains, nDraws]")
                 | _ => StatsError.fail (StatsError.ShapeMismatch, "log_likelihood must have shape [nChains, nDraws, nObs]"))
          val ssT =
            case #sampleStats idata of
              NONE => []
            | SOME ss =>
                let
                  val () = checkShape ("sample_stats/lp", #lp ss, [nc, nd])
                  val () = checkShape ("sample_stats/divergent", #divergent ss, [nc, nd])
                  val () = checkShape ("sample_stats/energy", #energy ss, [nc, nd])
                  val () = checkShape ("sample_stats/tree_depth", #treeDepth ss, [nc, nd])
                  val () = checkShape ("sample_stats/accept_stat", #acceptStat ss, [nc, nd])
                  val () = checkShape ("sample_stats/step_size", #stepSize ss, [nc])
                in
                  [("sample_stats/lp", DynTensor.F64 (checkFiniteF64 ("sample_stats/lp", #lp ss))),
                   ("sample_stats/divergent", DynTensor.Bool (Tensor.contiguous (#divergent ss))),
                   ("sample_stats/energy", DynTensor.F64 (checkFiniteF64 ("sample_stats/energy", #energy ss))),
                   ("sample_stats/tree_depth", DynTensor.I64 (Tensor.contiguous (#treeDepth ss))),
                   ("sample_stats/accept_stat", DynTensor.F64 (checkFiniteF64 ("sample_stats/accept_stat", #acceptStat ss))),
                   ("sample_stats/step_size", DynTensor.F64 (checkFiniteF64 ("sample_stats/step_size", #stepSize ss)))]
                end
        in
          ("InferenceData",
           [("n_chains", Json.int nc),
            ("n_draws", Json.int nd),
            ("n_features", Json.int (List.length (#posterior idata))),
            ("posterior_names", Json.Array postNames),
            ("posterior_predictive_names", Json.Array ppNames),
            ("has_log_likelihood", Json.Bool (Option.isSome (#logLikelihood idata))),
            ("has_sample_stats", Json.Bool (Option.isSome (#sampleStats idata)))],
           postT @ ppT @ llT @ ssT)
        end

  (* ---- Pre-Allocation Limit Validation ---- *)

  fun checkParamsLimits (lim : StatsLimits.t, modelType : string, params : Json.value) : unit =
    let
      val () =
        case optInt (params, "n_samples") of
          SOME n => checkIntRange ("n_samples", n, 0, #maxSamples lim)
        | NONE => ()
      val () =
        case optInt (params, "n_features") of
          SOME p => checkIntRange ("n_features", p, 0, #maxFeatures lim)
        | NONE => ()
      val () =
        case optInt (params, "n_chains") of
          SOME c => checkIntRange ("n_chains", c, 1, #maxChains lim)
        | NONE => ()
      val () =
        case optInt (params, "n_draws") of
          SOME d => checkIntRange ("n_draws", d, 1, #maxDraws lim)
        | NONE => ()
      val () =
        case optInt (params, "n_obs") of
          SOME n => checkIntRange ("n_obs", n, 0, #maxSamples lim)
        | NONE => ()
      val () =
        case optInt (params, "lags") of
          SOME l => checkIntRange ("lags", l, 0, #maxLag lim)
        | NONE => ()
      val () =
        if modelType = "Gam" then
          (case optInt (params, "n_smooths") of
             SOME ns => checkIntRange ("n_smooths", ns, 0, #maxFeatures lim)
           | NONE => ())
        else ()
    in
      ()
    end

  fun makeTensorLimits (lim : StatsLimits.t) : TensorError.limits =
    let
      val maxBytesPos = IntInf.max (IntInf.fromInt 1, #maxBytes lim)
      val maxHdr = IntInf.toInt (IntInf.max (IntInf.fromInt 1,
        IntInf.min (IntInf.fromInt 67108864, maxBytesPos)))
      val maxEntInf = IntInf.min (IntInf.fromInt 65536,
        IntInf.max (IntInf.fromInt 256, IntInf.* (IntInf.fromInt (#maxFeatures lim), IntInf.fromInt 4)))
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

  fun checkEntryLimits (lim : StatsLimits.t, modelType : string,
                        entries : TensorSafetensors.entry_info list) : unit =
    let
      val maxDim = Int.max (#maxSamples lim,
                    Int.max (#maxFeatures lim,
                      Int.max (#maxGroups lim,
                        Int.max (#maxChains lim,
                          Int.max (#maxDraws lim,
                            Int.max (#maxLag lim, #maxOrder lim))))))
      val maxCovDim =
        if #maxFeatures lim > (case Int.maxInt of SOME m => m - 2 | NONE => 1073741821) then
          #maxFeatures lim
        else #maxFeatures lim + 2
      fun checkSpecific (name : string, shape : int list) : unit =
        if modelType = "InferenceData" then
          case shape of
            c :: d :: _ =>
              (checkIntRange ("tensor '" ^ name ^ "' chains", c, 1, #maxChains lim);
               checkIntRange ("tensor '" ^ name ^ "' draws", d, 1, #maxDraws lim))
          | [c] =>
              if name = "sample_stats/step_size" then
                checkIntRange ("step_size chains", c, 1, #maxChains lim)
              else ()
          | [] => ()
        else
          case (name, shape) of
            ("params", [p]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("cov_params", [r, c]) =>
              let val cap = if modelType = "Aft" then maxCovDim else #maxFeatures lim
              in
                checkIntRange ("cov_params rows", r, 0, cap);
                checkIntRange ("cov_params cols", c, 0, cap)
              end
          | ("fitted_values", [n]) => checkIntRange ("n_samples", n, 0, #maxSamples lim)
          | ("fitted", [n]) => checkIntRange ("n_samples", n, 0, #maxSamples lim)
          | ("residuals", [n]) => checkIntRange ("n_samples", n, 0, #maxSamples lim)
          | ("residuals", [n, k]) =>
              (checkIntRange ("n_obs", n, 0, #maxSamples lim);
               checkIntRange ("k", k, 0, #maxFeatures lim))
          | ("linear_predictors", [n]) => checkIntRange ("n_samples", n, 0, #maxSamples lim)
          | ("volatility", [n]) => checkIntRange ("n_samples", n, 0, #maxSamples lim)
          | ("std_residuals", [n]) => checkIntRange ("n_samples", n, 0, #maxSamples lim)
          | ("coef_values", [p, _]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("coef_aliased", [p]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("qml_coef_values", [p, _]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("qml_coef_aliased", [p]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("fe_values", [p, _]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("fe_has_df", [p]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("fe_df", [p]) => checkIntRange ("n_features", p, 0, #maxFeatures lim)
          | ("ar", [p]) => checkIntRange ("ar order", p, 0, #maxOrder lim)
          | ("ma", [q]) => checkIntRange ("ma order", q, 0, #maxOrder lim)
          | ("sar", [p]) => checkIntRange ("sar order", p, 0, #maxOrder lim)
          | ("sma", [q]) => checkIntRange ("sma order", q, 0, #maxOrder lim)
          | ("coefs", [l, k1, k2]) =>
              (checkIntRange ("lags", l, 0, #maxLag lim);
               checkIntRange ("k", k1, 0, #maxFeatures lim);
               checkIntRange ("k", k2, 0, #maxFeatures lim))
          | ("cov", [k1, k2]) =>
              (checkIntRange ("k", k1, 0, #maxFeatures lim);
               checkIntRange ("k", k2, 0, #maxFeatures lim))
          | ("intercept", [k]) => checkIntRange ("k", k, 0, #maxFeatures lim)
          | _ => ()
    in
      List.app (fn e =>
        (List.app (fn d =>
           if d < 0 then
             StatsError.fail (StatsError.InvalidFormat, "negative tensor dimension in .rstat")
           else if d > maxDim then
             StatsError.fail (StatsError.LimitExceeded,
               "tensor '" ^ #name e ^ "' dimension " ^ Int.toString d ^ " exceeds resource limits")
           else ()) (#shape e);
         checkSpecific (#name e, #shape e))) entries
    end

  (* ---- Model Reconstruction ---- *)

  fun reconstructModel (lim : StatsLimits.t, modelType : string, params : Json.value,
                        tbl : tensor_table) : model =
    case modelType of
      "Ols" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 1, #maxFeatures lim)
          val ps = getF64 (tbl, "params")
          val cov = getF64 (tbl, "cov_params")
          val fitV = getF64 (tbl, "fitted_values")
          val resV = getF64 (tbl, "residuals")
          val () = checkShape ("params", ps, [p])
          val () = checkShape ("cov_params", cov, [p, p])
          val () = checkShape ("fitted_values", fitV, [n])
          val () = checkShape ("residuals", resV, [n])
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val () = if Vector.length ct <> p then StatsError.fail (StatsError.ShapeMismatch, "Ols coefTable length mismatch") else ()
        in
          Ols {
            coefTable = ct,
            params = ps,
            covParams = cov,
            fittedValues = fitV,
            residuals = resV,
            summary = {
              n = n,
              rank = reqInt (params, "rank"),
              dfModel = reqInt (params, "df_model"),
              dfResid = reqInt (params, "df_resid"),
              rSquared = reqReal (params, "r_squared"),
              adjRSquared = reqReal (params, "adj_r_squared"),
              fStat = reqReal (params, "f_stat"),
              fPValue = reqReal (params, "f_p_value"),
              logLik = reqReal (params, "log_lik"),
              aic = reqReal (params, "aic"),
              aicc = reqReal (params, "aicc"),
              bic = reqReal (params, "bic"),
              sigma = reqReal (params, "sigma")
            }
          }
        end
    | "Glm" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 1, #maxFeatures lim)
          val resV = getF64 (tbl, "residuals")
          val () = checkShape ("residuals", resV, [n])
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val () = if Vector.length ct <> p then StatsError.fail (StatsError.ShapeMismatch, "Glm coefTable length mismatch") else ()
        in
          Glm {
            coefTable = ct,
            residuals = resV,
            summary = {
              n = n,
              dfNull = reqInt (params, "df_null"),
              dfResid = reqInt (params, "df_resid"),
              deviance = reqReal (params, "deviance"),
              nullDeviance = reqReal (params, "null_deviance"),
              pearsonChi2 = reqReal (params, "pearson_chi2"),
              dispersion = reqReal (params, "dispersion"),
              theta = optReal (params, "theta"),
              logLik = reqReal (params, "log_lik"),
              aic = reqReal (params, "aic"),
              aicc = reqReal (params, "aicc"),
              bic = reqReal (params, "bic"),
              pseudoR2McFadden = reqReal (params, "pseudo_r2_mcfadden"),
              pseudoR2Nagelkerke = reqReal (params, "pseudo_r2_nagelkerke"),
              iterations = reqInt (params, "iterations"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Gam" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val ns = reqInt (params, "n_smooths")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 0, #maxFeatures lim)
          val () = checkIntRange ("n_smooths", ns, 0, #maxFeatures lim)
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val () = if Vector.length ct <> p then StatsError.fail (StatsError.ShapeMismatch, "Gam coefTable length mismatch") else ()
          val smoothArr =
            case Json.toArray (reqField (params, "smooth_table")) of
              SOME xs => xs
            | NONE => StatsError.fail (StatsError.InvalidFormat, "smooth_table must be a JSON array")
          val () = if List.length smoothArr <> ns then StatsError.fail (StatsError.ShapeMismatch, "smooth_table length mismatch") else ()
          val stVec = Vector.fromList (List.map (fn sj =>
            let
              val lamArr =
                case Json.toArray (reqField (sj, "lambda")) of
                  SOME ys => ys
                | NONE => StatsError.fail (StatsError.InvalidFormat, "smooth lambda must be a JSON array")
              val lamVec = Vector.fromList (List.map (fn y =>
                case Json.toReal y of
                  SOME r => checkFiniteReal ("smooth.lambda", r)
                | NONE => StatsError.fail (StatsError.InvalidFormat, "smooth lambda entry must be real")) lamArr)
            in
              {
                name = reqString (sj, "name"),
                edf = reqReal (sj, "edf"),
                refDf = reqReal (sj, "ref_df"),
                stat = reqReal (sj, "stat"),
                pValue = reqReal (sj, "p_value"),
                lambda = lamVec
              }
            end) smoothArr)
        in
          Gam {
            coefTable = ct,
            smoothTable = stVec,
            effectiveDf = reqReal (params, "effective_df"),
            summary = {
              n = n,
              edf = reqReal (params, "edf"),
              dfResid = reqReal (params, "df_resid"),
              deviance = reqReal (params, "deviance"),
              nullDeviance = reqReal (params, "null_deviance"),
              devianceExplained = reqReal (params, "deviance_explained"),
              scale = reqReal (params, "scale"),
              gcv = reqReal (params, "gcv"),
              ubre = reqReal (params, "ubre"),
              reml = reqReal (params, "reml"),
              logLik = reqReal (params, "log_lik"),
              aic = reqReal (params, "aic"),
              bic = reqReal (params, "bic"),
              iterations = reqInt (params, "iterations"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Lmer" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val q = reqInt (params, "q")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 1, #maxFeatures lim)
          val nGroups = reqIntVec (params, "n_groups", #maxGroups lim)
          val fe = unpackFixedEffects (lim, "fe", reqField (params, "fe_names"), tbl)
          val () = if Vector.length fe <> p then StatsError.fail (StatsError.ShapeMismatch, "Lmer fe length mismatch") else ()
          val (reVec, vcVec) = unpackMixedBlocks (lim, reqField (params, "random_effects"), reqField (params, "variance_components"), tbl)
          val ps = getF64 (tbl, "params")
          val cov = getF64 (tbl, "cov_params")
          val fitV = getF64 (tbl, "fitted")
          val resV = getF64 (tbl, "residuals")
          val () = checkShape ("params", ps, [p])
          val () = checkShape ("cov_params", cov, [p, p])
          val () = checkShape ("fitted", fitV, [n])
          val () = checkShape ("residuals", resV, [n])
        in
          Lmer {
            fixedEffects = fe,
            randomEffects = reVec,
            varianceComponents = vcVec,
            icc = {
              adjusted = reqReal (params, "icc_adjusted"),
              unadjusted = reqReal (params, "icc_unadjusted")
            },
            params = ps,
            covParams = cov,
            fitted = fitV,
            residuals = resV,
            summary = {
              n = n,
              p = p,
              q = q,
              nGroups = nGroups,
              reml = reqBool (params, "reml"),
              sigma = reqReal (params, "sigma"),
              logLik = reqReal (params, "log_lik"),
              deviance = reqReal (params, "deviance"),
              aic = reqReal (params, "aic"),
              bic = reqReal (params, "bic"),
              remlGradientNorm = reqReal (params, "reml_gradient_norm"),
              iterations = reqInt (params, "iterations"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Glmer" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val q = reqInt (params, "q")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 1, #maxFeatures lim)
          val nGroups = reqIntVec (params, "n_groups", #maxGroups lim)
          val fe = unpackFixedEffects (lim, "fe", reqField (params, "fe_names"), tbl)
          val () = if Vector.length fe <> p then StatsError.fail (StatsError.ShapeMismatch, "Glmer fe length mismatch") else ()
          val (reVec, vcVec) = unpackMixedBlocks (lim, reqField (params, "random_effects"), reqField (params, "variance_components"), tbl)
        in
          Glmer {
            fixedEffects = fe,
            randomEffects = reVec,
            varianceComponents = vcVec,
            summary = {
              n = n,
              p = p,
              q = q,
              nGroups = nGroups,
              nAgq = reqInt (params, "n_agq"),
              dispersion = reqReal (params, "dispersion"),
              logLik = reqReal (params, "log_lik"),
              deviance = reqReal (params, "deviance"),
              aic = reqReal (params, "aic"),
              bic = reqReal (params, "bic"),
              iterations = reqInt (params, "iterations"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Cox" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 1, #maxFeatures lim)
          val ps = getF64 (tbl, "params")
          val cov = getF64 (tbl, "cov_params")
          val lp = getF64 (tbl, "linear_predictors")
          val () = checkShape ("params", ps, [p])
          val () = checkShape ("cov_params", cov, [p, p])
          val () = checkShape ("linear_predictors", lp, [n])
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val () = if Vector.length ct <> p then StatsError.fail (StatsError.ShapeMismatch, "Cox coefTable length mismatch") else ()
        in
          Cox {
            coefTable = ct,
            params = ps,
            covParams = cov,
            linearPredictors = lp,
            summary = {
              n = n,
              nEvents = reqInt (params, "n_events"),
              rank = reqInt (params, "rank"),
              logLik = reqReal (params, "log_lik"),
              nullLogLik = reqReal (params, "null_log_lik"),
              lrtStat = reqReal (params, "lrt_stat"),
              lrtPValue = reqReal (params, "lrt_p_value"),
              scoreStat = reqReal (params, "score_stat"),
              scorePValue = reqReal (params, "score_p_value"),
              waldStat = reqReal (params, "wald_stat"),
              waldPValue = reqReal (params, "wald_p_value"),
              concordance = reqReal (params, "concordance"),
              concordanceSe = reqReal (params, "concordance_se"),
              scoreNorm = reqReal (params, "score_norm"),
              iterations = reqInt (params, "iterations"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Aft" =>
        let
          val n = reqInt (params, "n_samples")
          val p = reqInt (params, "n_features")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", p, 1, #maxFeatures lim)
          val dist = stringToAftDist (reqString (params, "dist"))
          val ps = getF64 (tbl, "params")
          val cov = getF64 (tbl, "cov_params")
          val () = checkShape ("params", ps, [p])
          val covDim =
            case dist of
              Survival.AftExponential => p
            | Survival.AftGenGamma => p + 2
            | _ => p + 1
          val () = checkShape ("cov_params", cov, [covDim, covDim])
          val sc = reqReal (params, "scale")
          val shOpt = optReal (params, "shape")
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val () = if Vector.length ct <> p then StatsError.fail (StatsError.ShapeMismatch, "Aft coefTable length mismatch") else ()
        in
          Aft {
            coefTable = ct,
            params = ps,
            scale = sc,
            shape = shOpt,
            covParams = cov,
            summary = {
              dist = dist,
              n = n,
              nEvents = reqInt (params, "n_events"),
              scale = sc,
              scaleSe = reqReal (params, "scale_se"),
              shape = shOpt,
              logLik = reqReal (params, "log_lik"),
              nullLogLik = reqReal (params, "null_log_lik"),
              lrtStat = reqReal (params, "lrt_stat"),
              lrtPValue = reqReal (params, "lrt_p_value"),
              aic = reqReal (params, "aic"),
              bic = reqReal (params, "bic"),
              scoreNorm = reqReal (params, "score_norm"),
              iterations = reqInt (params, "iterations"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Arima" =>
        let
          val n = reqInt (params, "n_samples")
          val pCoef = reqInt (params, "n_features")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", pCoef, 0, #maxFeatures lim)
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val () = if Vector.length ct <> pCoef then StatsError.fail (StatsError.ShapeMismatch, "Arima coefTable length mismatch") else ()
          val pOrd = reqInt (params, "p")
          val dOrd = reqInt (params, "d")
          val qOrd = reqInt (params, "q")
          val spOrd = reqInt (params, "sp")
          val sdOrd = reqInt (params, "sd")
          val sqOrd = reqInt (params, "sq")
          val sPer = reqInt (params, "s_period")
          val () = checkIntRange ("Arima p", pOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Arima d", dOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Arima q", qOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Arima sp", spOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Arima sd", sdOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Arima sq", sqOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Arima s_period", sPer, 0, #maxLag lim)
          val nEff = reqInt (params, "n_eff")
          val () = checkIntRange ("n_eff", nEff, 1, n)
          val () =
            if dOrd = 0 andalso sdOrd = 0 andalso nEff <> n then
              StatsError.fail (StatsError.ShapeMismatch, "Arima n_eff mismatches n_samples")
            else ()
          val arT = getF64 (tbl, "ar")
          val maT = getF64 (tbl, "ma")
          val sarT = getF64 (tbl, "sar")
          val smaT = getF64 (tbl, "sma")
          val resT = getF64 (tbl, "residuals")
          val fitT = getF64 (tbl, "fitted")
          val exogOpt = getOptF64 (tbl, "exog")
          val () = checkShape ("ar", arT, [pOrd])
          val () = checkShape ("ma", maT, [qOrd])
          val () = checkShape ("sar", sarT, [spOrd])
          val () = checkShape ("sma", smaT, [sqOrd])
          val () = checkShape ("residuals", resT, [nEff])
          val () = checkShape ("fitted", fitT, [nEff])
          val () =
            case exogOpt of
              NONE => ()
            | SOME ex =>
                (case Tensor.shape ex of
                   [_] => ()
                 | _ => StatsError.fail (StatsError.ShapeMismatch, "Arima exog must be 1-D"))
        in
          Arima {
            coefTable = ct,
            params = {
              ar = arT,
              ma = maT,
              sar = sarT,
              sma = smaT,
              trend = optReal (params, "trend"),
              exog = exogOpt
            },
            residuals = resT,
            fitted = fitT,
            summary = {
              order = {p = pOrd, d = dOrd, q = qOrd},
              seasonal = {P = spOrd, D = sdOrd, Q = sqOrd, s = sPer},
              n = n,
              nEff = nEff,
              sigma2 = reqReal (params, "sigma2"),
              logLik = reqReal (params, "log_lik"),
              aic = reqReal (params, "aic"),
              aicc = reqReal (params, "aicc"),
              bic = reqReal (params, "bic"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "Var" =>
        let
          val lags = reqInt (params, "lags")
          val k = reqInt (params, "k")
          val nObs = reqInt (params, "n_obs")
          val () = checkIntRange ("lags", lags, 1, #maxLag lim)
          val () = checkIntRange ("k", k, 1, #maxFeatures lim)
          val () = checkIntRange ("n_obs", nObs, 1, #maxSamples lim)
          val coefsT = getF64 (tbl, "coefs")
          val covT = getF64 (tbl, "cov")
          val resT = getF64 (tbl, "residuals")
          val icOpt = getOptF64 (tbl, "intercept")
          val () = checkShape ("coefs", coefsT, [lags, k, k])
          val () = checkShape ("cov", covT, [k, k])
          val () = checkShape ("residuals", resT, [nObs, k])
          val () = case icOpt of NONE => () | SOME ic => checkShape ("intercept", ic, [k])
        in
          Var {
            coefs = {coefs = coefsT, intercept = icOpt, cov = covT},
            residuals = resT,
            summary = {
              lags = lags,
              k = k,
              nObs = nObs,
              logLik = reqReal (params, "log_lik"),
              aic = reqReal (params, "aic"),
              bic = reqReal (params, "bic"),
              hqic = reqReal (params, "hqic"),
              fpe = reqReal (params, "fpe"),
              isStable = reqBool (params, "is_stable")
            }
          }
        end
    | "Garch" =>
        let
          val mKind = stringToGarchModel (reqString (params, "model"))
          val dKind = stringToGarchDist (reqString (params, "dist"))
          val pOrd = reqInt (params, "p")
          val qOrd = reqInt (params, "q")
          val () = checkIntRange ("Garch p", pOrd, 0, #maxOrder lim)
          val () = checkIntRange ("Garch q", qOrd, 0, #maxOrder lim)
          val n = reqInt (params, "n_samples")
          val pCoef = reqInt (params, "n_features")
          val () = checkIntRange ("n_samples", n, 1, #maxSamples lim)
          val () = checkIntRange ("n_features", pCoef, 0, #maxFeatures lim)
          val ct = unpackCoefTable (lim, "coef", reqField (params, "coef_names"), tbl)
          val qml = unpackCoefTable (lim, "qml_coef", reqField (params, "qml_coef_names"), tbl)
          val () = if Vector.length ct <> pCoef then StatsError.fail (StatsError.ShapeMismatch, "Garch coefTable length mismatch") else ()
          val () = if Vector.length qml <> pCoef then StatsError.fail (StatsError.ShapeMismatch, "Garch qmlCoefTable length mismatch") else ()
          val volT = getF64 (tbl, "volatility")
          val resT = getF64 (tbl, "residuals")
          val stdT = getF64 (tbl, "std_residuals")
          val () = checkShape ("volatility", volT, [n])
          val () = checkShape ("residuals", resT, [n])
          val () = checkShape ("std_residuals", stdT, [n])
        in
          Garch {
            coefTable = ct,
            qmlCoefTable = qml,
            volatility = volT,
            residuals = resT,
            stdResiduals = stdT,
            summary = {
              model = mKind,
              dist = dKind,
              p = pOrd,
              q = qOrd,
              n = n,
              logLik = reqReal (params, "log_lik"),
              aic = reqReal (params, "aic"),
              bic = reqReal (params, "bic"),
              persistence = reqReal (params, "persistence"),
              converged = reqBool (params, "converged")
            }
          }
        end
    | "InferenceData" =>
        let
          val nc = reqInt (params, "n_chains")
          val nd = reqInt (params, "n_draws")
          val () = checkIntRange ("n_chains", nc, 1, #maxChains lim)
          val () = checkIntRange ("n_draws", nd, 1, #maxDraws lim)
          val postNames = reqStringVec (params, "posterior_names", #maxFeatures lim)
          val ppNames = reqStringVec (params, "posterior_predictive_names", #maxFeatures lim)
          fun checkUniqueNonEmpty (ctx : string, names : string vector) : unit =
            let
              val _ = Vector.foldl (fn (nm, seen) =>
                if nm = "" then
                  StatsError.fail (StatsError.InvalidFormat, ctx ^ " contains empty variable name")
                else if StringSet.member (seen, nm) then
                  StatsError.fail (StatsError.InvalidFormat, ctx ^ " contains duplicate variable '" ^ nm ^ "'")
                else StringSet.add (seen, nm)) StringSet.empty names
            in
              ()
            end
          val () = checkUniqueNonEmpty ("posterior_names", postNames)
          val () = checkUniqueNonEmpty ("posterior_predictive_names", ppNames)
          val hasLl = reqBool (params, "has_log_likelihood")
          val hasSs = reqBool (params, "has_sample_stats")
          fun loadNamed (pfx : string, names : string vector) =
            Vector.foldr (fn (nm, acc) =>
              let
                val t = getF64 (tbl, pfx ^ "/" ^ nm)
                val () =
                  case Tensor.shape t of
                    c :: d :: _ =>
                      if c = nc andalso d = nd then ()
                      else StatsError.fail (StatsError.ShapeMismatch,
                        "tensor '" ^ pfx ^ "/" ^ nm ^ "' leading dims mismatch [nChains, nDraws]")
                  | _ => StatsError.fail (StatsError.ShapeMismatch,
                      "tensor '" ^ pfx ^ "/" ^ nm ^ "' must have rank >= 2")
              in
                (nm, t) :: acc
              end) [] names
          val post = loadNamed ("posterior", postNames)
          val pp = loadNamed ("posterior_predictive", ppNames)
          val llOpt =
            if not hasLl then NONE
            else
              let
                val ll = getF64 (tbl, "log_likelihood")
                val () =
                  case Tensor.shape ll of
                    [c, d, _] =>
                      if c = nc andalso d = nd then ()
                      else StatsError.fail (StatsError.ShapeMismatch, "log_likelihood dims mismatch")
                  | _ => StatsError.fail (StatsError.ShapeMismatch, "log_likelihood must be 3-D")
              in
                SOME ll
              end
          val ssOpt =
            if not hasSs then NONE
            else
              let
                val lp = getF64 (tbl, "sample_stats/lp")
                val divg = getMask (tbl, "sample_stats/divergent")
                val energy = getF64 (tbl, "sample_stats/energy")
                val td = getI64 (tbl, "sample_stats/tree_depth")
                val acc = getF64 (tbl, "sample_stats/accept_stat")
                val ss = getF64 (tbl, "sample_stats/step_size")
                val () = checkShape ("sample_stats/lp", lp, [nc, nd])
                val () = checkShape ("sample_stats/divergent", divg, [nc, nd])
                val () = checkShape ("sample_stats/energy", energy, [nc, nd])
                val () = checkShape ("sample_stats/tree_depth", td, [nc, nd])
                val () = checkShape ("sample_stats/accept_stat", acc, [nc, nd])
                val () = checkShape ("sample_stats/step_size", ss, [nc])
              in
                SOME {
                  lp = lp,
                  divergent = divg,
                  energy = energy,
                  treeDepth = td,
                  acceptStat = acc,
                  stepSize = ss
                }
              end
        in
          InferenceData {
            nChains = nc,
            nDraws = nd,
            posterior = post,
            logLikelihood = llOpt,
            posteriorPredictive = pp,
            sampleStats = ssOpt
          }
        end
    | _ => StatsError.fail (StatsError.InvalidFormat, "unsupported .rstat model_type '" ^ modelType ^ "'")

  (* ---- Container Header Parsing & Validation ---- *)

  fun jsonLimitsFor (lim : StatsLimits.t, maxInBytes : int) : JsonConfig.config =
    let
      val jlim : JsonConfig.limits = {
        maxDepth = SOME (#maxJsonDepth lim),
        maxStringBytes = NONE,
        maxNumberBytes = NONE,
        maxArrayItems = NONE,
        maxObjectMembers = NONE,
        maxInputBytes = SOME maxInBytes,
        maxPatchCopyNodes = NONE
      }
    in
      JsonConfig.withDuplicateKeys JsonConfig.RejectDuplicate
        (JsonConfig.withLimits jlim JsonConfig.default)
    end

  val bundleSpec : TensorBundle.format_spec = {
    magic = magicTag,
    version = formatVersion,
    formatName = ".rstat"
  }

  fun mapTensorErr (ex : exn) : 'a =
    case ex of
      TensorError.TensorError {code = TensorError.LimitExceeded, message} =>
        StatsError.fail (StatsError.LimitExceeded, message)
    | TensorError.TensorError {message, ...} =>
        StatsError.fail (StatsError.InvalidFormat, message)
    | _ => raise ex

  fun parseRstatHeaderAndMeta (lim : StatsLimits.t, src : ByteSource.source)
      : {version : int, modelType : string, params : Json.value, metaLen : int, weightsLen : IntInf.int,
         stHdrOpt : TensorSafetensors.file_header option} =
    let
      val () = StatsLimits.validate lim
      val totalSize = ByteSource.size src
      val () =
        if IntInf.> (totalSize, #maxBytes lim) then
          StatsError.fail (StatsError.LimitExceeded,
            ".rstat payload size " ^ IntInf.toString totalSize ^ " exceeds maxBytes")
        else ()
      val tLim = makeTensorLimits lim
      val hdr =
        TensorBundle.inspectSource bundleSpec tLim src
        handle ex as TensorError.TensorError _ => mapTensorErr ex
      val metaLenInf = #jsonBytes hdr
      val weightsLenInf = #safetensorsBytes hdr
      val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
      val () =
        if IntInf.> (metaLenInf, maxIntInf) then
          StatsError.fail (StatsError.LimitExceeded, ".rstat metadata length exceeds int range")
        else ()
      val metaLen = IntInf.toInt metaLenInf
      val metaBytes =
        ByteSource.readExact (src, IntInf.fromInt headerFixedBytes, metaLen)
        handle IO.Io _ => StatsError.fail (StatsError.InvalidFormat, "truncated .rstat JSON metadata")
      val jsonCfg = jsonLimitsFor (lim, Int.max (1, metaLen))
      val metaJson =
        Json.parseBytes jsonCfg metaBytes
        handle JsonPos.JsonError err =>
          if #category err = JsonPos.Limit then
            StatsError.fail (StatsError.LimitExceeded, ".rstat JSON limit exceeded: " ^ #message err)
          else
            StatsError.fail (StatsError.InvalidFormat, "malformed .rstat JSON metadata: " ^ #message err)
      val fmtStr = reqString (metaJson, "format")
      val jVer = reqInt (metaJson, "version")
      val modelType = reqString (metaJson, "model_type")
      val params = reqField (metaJson, "params")
      val () =
        if fmtStr <> "rstat" orelse jVer <> formatVersion then
          StatsError.fail (StatsError.InvalidFormat, "invalid .rstat JSON header metadata")
        else ()
      val () = checkParamsLimits (lim, modelType, params)
      val stHdrOpt =
        if weightsLenInf = IntInf.fromInt 0 then NONE
        else
          let
            val baseOff = IntInf.+ (IntInf.fromInt headerFixedBytes, metaLenInf)
            val subSrc = ByteSource.fromReader {
              size = weightsLenInf,
              readAt = fn (off, n) =>
                if IntInf.< (off, IntInf.fromInt 0) orelse n < 0 then raise Subscript
                else if IntInf.>= (off, weightsLenInf) then Word8Vector.fromList []
                else
                  let
                    val avail = IntInf.- (weightsLenInf, off)
                    val takeN = if IntInf.< (IntInf.fromInt n, avail) then n else IntInf.toInt avail
                  in
                    ByteSource.readAt (src, IntInf.+ (baseOff, off), takeN)
                  end,
              close = fn () => ()
            }
            val stHdr =
              TensorSafetensors.inspectSource tLim subSrc
              handle ex as TensorError.TensorError _ => mapTensorErr ex
            val () = checkEntryLimits (lim, modelType, #entries stHdr)
          in
            SOME stHdr
          end
    in
      {
        version = #version hdr,
        modelType = modelType,
        params = params,
        metaLen = metaLen,
        weightsLen = weightsLenInf,
        stHdrOpt = stHdrOpt
      }
    end

  fun toBundlePayload (m : model) : TensorBundle.payload =
    let
      val (modelType, paramFields, tensors) = serializeModel m
      val metaJson = Json.Object [
        ("format", Json.String "rstat"),
        ("version", Json.int formatVersion),
        ("model_type", Json.String modelType),
        ("params", Json.Object paramFields)
      ]
    in
      {meta = metaJson, tensors = tensors}
    end

  (* ---- Public API ---- *)

  fun inspectSource (lim : StatsLimits.t) (src : ByteSource.source) : rstat_header =
    let
      val parsed = parseRstatHeaderAndMeta (lim, src)
      val (metaList, tensors) =
        case #stHdrOpt parsed of
          NONE => ([], [])
        | SOME h => (#metadata h, #entries h)
    in
      {
        version = #version parsed,
        modelType = #modelType parsed,
        metadata = metaList,
        tensors = tensors
      }
    end

  fun inspectHeader (lim : StatsLimits.t) (bytes : Word8Vector.vector) : rstat_header =
    let
      val src = ByteSource.fromBytes bytes
      val res = inspectSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun inspectFile (lim : StatsLimits.t) (path : string) : rstat_header =
    let
      val src = ByteSource.fromFile path
      val res = inspectSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun encode (m : model) : Word8Vector.vector =
    TensorBundle.encode bundleSpec (toBundlePayload m)
    handle ex as TensorError.TensorError _ => mapTensorErr ex

  fun readSource (lim : StatsLimits.t) (src : ByteSource.source) : model =
    let
      val parsed = parseRstatHeaderAndMeta (lim, src)
      val wLenInf = #weightsLen parsed
      val tbl =
        if wLenInf = IntInf.fromInt 0 then StringMap.empty
        else
          let
            val maxIntInf = case Int.maxInt of SOME m => IntInf.fromInt m | NONE => IntInf.fromInt 1073741823
            val () =
              if IntInf.> (wLenInf, maxIntInf) then
                StatsError.fail (StatsError.LimitExceeded, ".rstat weights section exceeds int range")
              else ()
            val wLen = IntInf.toInt wLenInf
            val wOff = IntInf.+ (IntInf.fromInt headerFixedBytes, IntInf.fromInt (#metaLen parsed))
            val wBytes =
              ByteSource.readExact (src, wOff, wLen)
              handle IO.Io _ => StatsError.fail (StatsError.InvalidFormat, "truncated .rstat tensor payload")
            val tLim = makeTensorLimits lim
            val decoded =
              TensorSafetensors.decode tLim wBytes
              handle ex as TensorError.TensorError _ => mapTensorErr ex
          in
            buildTensorTable (#tensors decoded)
          end
    in
      reconstructModel (lim, #modelType parsed, #params parsed, tbl)
    end

  fun decode (lim : StatsLimits.t) (bytes : Word8Vector.vector) : model =
    let
      val src = ByteSource.fromBytes bytes
      val res = readSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun readFile (lim : StatsLimits.t) (path : string) : model =
    let
      val src = ByteSource.fromFile path
      val res = readSource lim src handle ex => (ByteSource.close src; raise ex)
      val () = ByteSource.close src
    in
      res
    end

  fun writeFile (path : string, m : model) : unit =
    TensorBundle.writeAtomic bundleSpec (path, toBundlePayload m)
    handle ex as TensorError.TensorError _ => mapTensorErr ex

  (* ---- Per-Model Convenience Functions ---- *)

  fun encodeOls f = encode (Ols (snapshotOls f))
  fun decodeOls lim b = case decode lim b of Ols s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Ols model, got " ^ modelTypeName m)
  fun encodeGlm f = encode (Glm (snapshotGlm f))
  fun decodeGlm lim b = case decode lim b of Glm s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Glm model, got " ^ modelTypeName m)
  fun encodeGam f = encode (Gam (snapshotGam f))
  fun decodeGam lim b = case decode lim b of Gam s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Gam model, got " ^ modelTypeName m)
  fun encodeLmer f = encode (Lmer (snapshotLmer f))
  fun decodeLmer lim b = case decode lim b of Lmer s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Lmer model, got " ^ modelTypeName m)
  fun encodeGlmer f = encode (Glmer (snapshotGlmer f))
  fun decodeGlmer lim b = case decode lim b of Glmer s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Glmer model, got " ^ modelTypeName m)
  fun encodeCox f = encode (Cox (snapshotCox f))
  fun decodeCox lim b = case decode lim b of Cox s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Cox model, got " ^ modelTypeName m)
  fun encodeAft f = encode (Aft (snapshotAft f))
  fun decodeAft lim b = case decode lim b of Aft s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Aft model, got " ^ modelTypeName m)
  fun encodeArima f = encode (Arima (snapshotArima f))
  fun decodeArima lim b = case decode lim b of Arima s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Arima model, got " ^ modelTypeName m)
  fun encodeVar f = encode (Var (snapshotVar f))
  fun decodeVar lim b = case decode lim b of Var s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Var model, got " ^ modelTypeName m)
  fun encodeGarch f = encode (Garch (snapshotGarch f))
  fun decodeGarch lim b = case decode lim b of Garch s => s | m => StatsError.fail (StatsError.InvalidFormat, "expected Garch model, got " ^ modelTypeName m)
  fun encodeInferenceData idata = encode (InferenceData idata)
  fun decodeInferenceData lim b = case decode lim b of InferenceData d => d | m => StatsError.fail (StatsError.InvalidFormat, "expected InferenceData, got " ^ modelTypeName m)
  fun readInferenceDataFile lim path = case readFile lim path of InferenceData d => d | m => StatsError.fail (StatsError.InvalidFormat, "expected InferenceData, got " ^ modelTypeName m)
  fun writeInferenceDataFile (path, idata) = writeFile (path, InferenceData idata)
end
