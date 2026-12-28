(* Pure-functional Optax-composable gradient transforms, optimizers (`SGD`,
   `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, `Muon`, `L-BFGS`),
   gradient accumulation, and `ModelEma`.

   Implements: NN_OPTIM *)
structure NnOptim :> NN_OPTIM =
struct
  structure D = TensorDtype

  datatype 'a state_node =
      EmptyState
    | StepState of int
    | TreeState of 'a ParamTree.t
    | PairState of 'a state_node * 'a state_node
    | ListState of 'a state_node list
    | LabeledState of (string * 'a state_node) list
    | AccumState of {step : int, accum : 'a ParamTree.t, inner : 'a state_node}

  type 'a transform_state = 'a state_node

  type 'a gradient_transform = {
    init : 'a ParamTree.t -> 'a transform_state,
    update : 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
             -> 'a ParamTree.t * 'a transform_state
  }

  type 'a lbfgs_state = {
    historySize : int,
    lr : real,
    maxLineSearch : int,
    pairs : ('a ParamTree.t * 'a ParamTree.t * real) list
  }

  type 'a ema_state = {
    decay : real,
    updates : int,
    shadow : 'a ParamTree.t
  }

  (* ---- Small Helpers ---- *)

  fun checkFinite (opName : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else NnError.argError (opName, label ^ " must be finite")

  fun checkNonNeg (opName : string, label : string, x : real) : unit =
    (checkFinite (opName, label, x);
     if x < 0.0 then NnError.argError (opName, label ^ " must be >= 0") else ())

  fun checkPos (opName : string, label : string, x : real) : unit =
    (checkFinite (opName, label, x);
     if x <= 0.0 then NnError.argError (opName, label ^ " must be > 0") else ())

  fun checkUnitInterval (opName : string, label : string, x : real) : unit =
    (checkFinite (opName, label, x);
     if x < 0.0 orelse x >= 1.0 then NnError.argError (opName, label ^ " must be in [0, 1)")
     else ())

  fun mapReal1 (f : real -> real) (t : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype t
      val shp = Tensor.shape t
    in
      if Tensor.dtypeId t = D.F64 then
        let
          val v = Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 t))
          val out = RealVector.tabulate (RealVector.length v, fn i => f (RealVector.sub (v, i)))
        in
          Tensor.cast dt (Tensor.fromRealVector (shp, out))
        end
      else
        Tensor.cast dt (Tensor.map D.f64 f (Tensor.cast D.f64 t))
    end

  fun mapReal2 (f : real * real -> real) (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype a
      val shp = Tensor.shape a
      val () =
        if shp = Tensor.shape b then ()
        else NnError.shapeError ("NnOptim", "tensor shape mismatch in optimizer update")
    in
      if Tensor.dtypeId a = D.F64 then
        let
          val va = Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 a))
          val vb = Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 b))
          val out = RealVector.tabulate (RealVector.length va, fn i =>
            f (RealVector.sub (va, i), RealVector.sub (vb, i)))
        in
          Tensor.cast dt (Tensor.fromRealVector (shp, out))
        end
      else
        Tensor.cast dt (Tensor.map2 D.f64 f (Tensor.cast D.f64 a, Tensor.cast D.f64 b))
    end

  fun mapReal3 (f : real * real * real -> real)
               (a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype a
      val shp = Tensor.shape a
      val () =
        if shp = Tensor.shape b andalso shp = Tensor.shape c then ()
        else NnError.shapeError ("NnOptim", "tensor shape mismatch in optimizer update")
      val va = Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 a))
      val vb = Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 b))
      val vc = Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 c))
      val out = RealVector.tabulate (RealVector.length va, fn i =>
        f (RealVector.sub (va, i), RealVector.sub (vb, i), RealVector.sub (vc, i)))
    in
      Tensor.cast dt (Tensor.fromRealVector (shp, out))
    end

  fun scaleTensor (s : real) (t : 'a Tensor.t) : 'a Tensor.t =
    mapReal1 (fn x => s * x) t

  fun addTensor (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    mapReal2 (fn (x, y) => x + y) (a, b)

  fun subTensor (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    mapReal2 (fn (x, y) => x - y) (a, b)

  fun zerosLikeTree (pt : 'a ParamTree.t) : 'a ParamTree.t =
    ParamTree.map Tensor.zerosLike pt

  fun onesLikeTree (pt : 'a ParamTree.t) : 'a ParamTree.t =
    ParamTree.map Tensor.onesLike pt

  fun expectTree (opName : string, st : 'a state_node) : 'a ParamTree.t =
    case st of
      TreeState pt => pt
    | _ => NnError.argError (opName, "invalid optimizer state (expected TreeState)")

  fun expectStep (opName : string, st : 'a state_node) : int =
    case st of
      StepState n => n
    | _ => NnError.argError (opName, "invalid optimizer state (expected StepState)")

  (* ---- Core API & Combinators ---- *)

  fun init (tx : 'a gradient_transform) (params : 'a ParamTree.t) : 'a transform_state =
    #init tx params

  fun update (tx : 'a gradient_transform)
      (args : 'a ParamTree.t * 'a ParamTree.t * 'a transform_state)
    : 'a ParamTree.t * 'a transform_state =
    #update tx args

  fun applyUpdates (params : 'a ParamTree.t, updates : 'a ParamTree.t) : 'a ParamTree.t =
    ParamTree.map2 addTensor (params, updates)

  fun step (tx : 'a gradient_transform)
      (grads : 'a ParamTree.t, params : 'a ParamTree.t, st : 'a transform_state)
    : 'a ParamTree.t * 'a transform_state =
    let
      val (updates, st') = #update tx (grads, params, st)
    in
      (applyUpdates (params, updates), st')
    end

  val identity : 'a gradient_transform = {
    init = (fn _ => EmptyState),
    update = (fn (g, _, st) => (g, st))
  }

  fun chain (txs : 'a gradient_transform list) : 'a gradient_transform = {
    init = (fn params => ListState (List.map (fn tx => #init tx params) txs)),
    update = (fn (grads0, params, st) =>
      let
        val sts =
          case st of
            ListState xs =>
              if List.length xs = List.length txs then xs
              else NnError.argError ("NnOptim.chain", "state length mismatch")
          | _ => NnError.argError ("NnOptim.chain", "invalid chain state")
        val (gFinal, revSt) =
          ListPair.foldl (fn (tx, s, (g, accSt)) =>
            let val (g', s') = #update tx (g, params, s)
            in (g', s' :: accSt) end) (grads0, []) (txs, sts)
      in
        (gFinal, ListState (List.rev revSt))
      end)
  }

  fun scale (factor : real) : 'a gradient_transform =
    let
      val () = checkFinite ("NnOptim.scale", "factor", factor)
    in
      {
        init = (fn _ => EmptyState),
        update = (fn (grads, _, st) => (ParamTree.map (scaleTensor factor) grads, st))
      }
    end

  fun scaleBySchedule (sched : int -> real) : 'a gradient_transform = {
    init = (fn _ => StepState 0),
    update = (fn (grads, _, st) =>
      let
        val s = expectStep ("NnOptim.scaleBySchedule", st)
        val factor = sched s
        val () = checkFinite ("NnOptim.scaleBySchedule", "schedule factor", factor)
      in
        (ParamTree.map (scaleTensor factor) grads, StepState (s + 1))
      end)
  }

  fun clipByGlobalNorm (maxNorm : real) : 'a gradient_transform =
    let
      val opName = "NnOptim.clipByGlobalNorm"
      val () = checkPos (opName, "maxNorm", maxNorm)
    in
      {
        init = (fn _ => EmptyState),
        update = (fn (grads, _, st) =>
          let
            val gn = ParamTree.globalNorm grads
          in
            if Real.isFinite gn andalso gn > maxNorm then
              let val coef = maxNorm / gn
              in (ParamTree.map (scaleTensor coef) grads, st) end
            else
              (grads, st)
          end)
      }
    end

  fun clipByValue {min : real, max : real} : 'a gradient_transform =
    let
      val opName = "NnOptim.clipByValue"
      val () = checkFinite (opName, "min", min)
      val () = checkFinite (opName, "max", max)
      val () = if min > max then NnError.argError (opName, "min must be <= max") else ()
    in
      {
        init = (fn _ => EmptyState),
        update = (fn (grads, _, st) =>
          (ParamTree.map (mapReal1 (fn x =>
             if Real.isNan x then x else Real.min (max, Real.max (min, x)))) grads, st))
      }
    end

  fun addDecayedWeights (wd : real) : 'a gradient_transform =
    let
      val opName = "NnOptim.addDecayedWeights"
      val () = checkNonNeg (opName, "weightDecay", wd)
    in
      {
        init = (fn _ => EmptyState),
        update = (fn (grads, params, st) =>
          if Real.== (wd, 0.0) then (grads, st)
          else
            (ParamTree.map2 (mapReal2 (fn (g, p) => g + wd * p)) (grads, params), st))
      }
    end

  val zeroNans : 'a gradient_transform = {
    init = (fn _ => EmptyState),
    update = (fn (grads, _, st) =>
      (ParamTree.map (mapReal1 (fn x => if Real.isNan x then 0.0 else x)) grads, st))
  }

  fun multiTransform (selector : string -> string)
                     (labeledTxs : (string * 'a gradient_transform) list)
    : 'a gradient_transform =
    let
      val opName = "NnOptim.multiTransform"
      val () =
        let
          fun chkDup ([], _) = ()
            | chkDup ((lbl, _) :: rest, seen) =
                if List.exists (fn s => s = lbl) seen then
                  NnError.argError (opName, "duplicate transform label '" ^ lbl ^ "'")
                else chkDup (rest, lbl :: seen)
        in
          chkDup (labeledTxs, [])
        end
      fun findTx lbl =
        case List.find (fn (l, _) => l = lbl) labeledTxs of
          SOME (_, tx) => tx
        | NONE => NnError.argError (opName, "unknown transform label '" ^ lbl ^ "'")
      fun partitionTree (pt : 'a ParamTree.t) : (string * 'a ParamTree.t) list =
        List.map (fn (lbl, _) =>
          (lbl, ParamTree.filter (fn (k, _) => selector k = lbl) pt)) labeledTxs
      fun validateAllKeys (pt : 'a ParamTree.t) : unit =
        List.app (fn k => ignore (findTx (selector k))) (ParamTree.keys pt)
    in
      {
        init = (fn params =>
          let
            val () = validateAllKeys params
            val parts = partitionTree params
            val sts = List.map (fn (lbl, subPt) =>
              (lbl, #init (findTx lbl) subPt)) parts
          in
            LabeledState sts
          end),
        update = (fn (grads, params, st) =>
          let
            val () = validateAllKeys grads
            val sts =
              case st of
                LabeledState xs => xs
              | _ => NnError.argError (opName, "invalid multiTransform state")
            val gradParts = partitionTree grads
            val paramParts = partitionTree params
            fun runAll ([], [], [], accUpd, accSt) = (accUpd, LabeledState (List.rev accSt))
              | runAll ((lbl, gSub) :: gRest, (_, pSub) :: pRest, (sLbl, s) :: sRest,
                        accUpd, accSt) =
                  let
                    val () =
                      if lbl = sLbl then ()
                      else NnError.argError (opName, "label order mismatch")
                    val tx = findTx lbl
                    val (uSub, s') = #update tx (gSub, pSub, s)
                  in
                    runAll (gRest, pRest, sRest, ParamTree.merge (accUpd, uSub), (lbl, s') :: accSt)
                  end
              | runAll _ = NnError.argError (opName, "multiTransform state mismatch")
          in
            runAll (gradParts, paramParts, sts, ParamTree.empty, [])
          end)
      }
    end

  fun gradAccum {everySteps : int, inner : 'a gradient_transform} : 'a gradient_transform =
    let
      val opName = "NnOptim.gradAccum"
      val () =
        if everySteps <= 0 then NnError.argError (opName, "everySteps must be positive")
        else ()
    in
      {
        init = (fn params =>
          AccumState {step = 0, accum = zerosLikeTree params, inner = #init inner params}),
        update = (fn (grads, params, st) =>
          case st of
            AccumState {step = k, accum, inner = innerSt} =>
              let
                val nextAccum = ParamTree.map2 addTensor (accum, grads)
                val nextStep = k + 1
              in
                if nextStep mod everySteps = 0 then
                  let
                    val invN = 1.0 / Real.fromInt everySteps
                    val avgGrads = ParamTree.map (scaleTensor invN) nextAccum
                    val (updates, nextInner) = #update inner (avgGrads, params, innerSt)
                  in
                    (updates, AccumState {step = nextStep, accum = zerosLikeTree params, inner = nextInner})
                  end
                else
                  (zerosLikeTree params, AccumState {step = nextStep, accum = nextAccum, inner = innerSt})
              end
          | _ => NnError.argError (opName, "invalid gradAccum state"))
      }
    end

  (* ---- Optimizers ---- *)

  fun sgd {lr : real, momentum : real, dampening : real, nesterov : bool, weightDecay : real}
    : 'a gradient_transform =
    let
      val opName = "NnOptim.sgd"
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkNonNeg (opName, "momentum", momentum)
      val () = checkFinite (opName, "dampening", dampening)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
      val () =
        if nesterov andalso (Real.<= (momentum, 0.0) orelse not (Real.== (dampening, 0.0))) then
          NnError.argError (opName, "nesterov requires momentum > 0 and dampening = 0")
        else ()
    in
      {
        init = (fn params => PairState (StepState 0, TreeState (zerosLikeTree params))),
        update = (fn (grads, params, st) =>
          let
            val (stepIdx, velTree) =
              case st of
                PairState (StepState s, TreeState v) => (s, v)
              | _ => NnError.argError (opName, "invalid sgd state")
            val effGrads =
              if Real.== (weightDecay, 0.0) then grads
              else ParamTree.map2 (mapReal2 (fn (g, p) => g + weightDecay * p)) (grads, params)
          in
            if Real.== (momentum, 0.0) then
              (ParamTree.map (scaleTensor (~lr)) effGrads,
               PairState (StepState (stepIdx + 1), TreeState velTree))
            else
              let
                val oneMinusDamp = 1.0 - dampening
                val nextVel =
                  if stepIdx = 0 then effGrads
                  else
                    ParamTree.map2 (mapReal2 (fn (v, g) =>
                      momentum * v + oneMinusDamp * g)) (velTree, effGrads)
                val dir =
                  if nesterov then
                    ParamTree.map2 (mapReal2 (fn (g, v) => g + momentum * v)) (effGrads, nextVel)
                  else nextVel
                val updates = ParamTree.map (scaleTensor (~lr)) dir
              in
                (updates, PairState (StepState (stepIdx + 1), TreeState nextVel))
              end
          end)
      }
    end

  fun adamImpl (opName : string, decoupled : bool)
      {lr : real, beta1 : real, beta2 : real, eps : real, weightDecay : real}
    : 'a gradient_transform =
    let
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkUnitInterval (opName, "beta1", beta1)
      val () = checkUnitInterval (opName, "beta2", beta2)
      val () = checkPos (opName, "eps", eps)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
    in
      {
        init = (fn params =>
          ListState [StepState 0, TreeState (zerosLikeTree params), TreeState (zerosLikeTree params)]),
        update = (fn (grads, params, st) =>
          let
            val (tStep, mTree, vTree) =
              case st of
                ListState [StepState s, TreeState m, TreeState v] => (s, m, v)
              | _ => NnError.argError (opName, "invalid adam state")
            val tNext = tStep + 1
            val bc1 = 1.0 - Math.pow (beta1, Real.fromInt tNext)
            val bc2 = 1.0 - Math.pow (beta2, Real.fromInt tNext)
            val effGrads =
              if decoupled orelse Real.== (weightDecay, 0.0) then grads
              else ParamTree.map2 (mapReal2 (fn (g, p) => g + weightDecay * p)) (grads, params)
            val mNext =
              ParamTree.map2 (mapReal2 (fn (m, g) => beta1 * m + (1.0 - beta1) * g)) (mTree, effGrads)
            val vNext =
              ParamTree.map2 (mapReal2 (fn (v, g) => beta2 * v + (1.0 - beta2) * g * g)) (vTree, effGrads)
            val updates =
              ParamTree.mapi (fn (k, m) =>
                let
                  val v = ParamTree.lookup (vNext, k)
                  val p = ParamTree.lookup (params, k)
                in
                  mapReal3 (fn (mi, vi, pi) =>
                    let
                      val mHat = mi / bc1
                      val vHat = vi / bc2
                      val stepCore = ~(lr * mHat / (Math.sqrt vHat + eps))
                    in
                      if decoupled andalso not (Real.== (weightDecay, 0.0)) then
                        stepCore - lr * weightDecay * pi
                      else stepCore
                    end) (m, v, p)
                end) mNext
          in
            (updates, ListState [StepState tNext, TreeState mNext, TreeState vNext])
          end)
      }
    end

  fun adam cfg = adamImpl ("NnOptim.adam", false) cfg
  fun adamW cfg = adamImpl ("NnOptim.adamW", true) cfg

  fun rmsprop {lr : real, alpha : real, eps : real, momentum : real,
               weightDecay : real, centered : bool} : 'a gradient_transform =
    let
      val opName = "NnOptim.rmsprop"
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkUnitInterval (opName, "alpha", alpha)
      val () = checkPos (opName, "eps", eps)
      val () = checkNonNeg (opName, "momentum", momentum)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
    in
      {
        init = (fn params =>
          ListState [TreeState (zerosLikeTree params),
                     TreeState (zerosLikeTree params),
                     TreeState (zerosLikeTree params)]),
        update = (fn (grads, params, st) =>
          let
            val (sqAvg, gradAvg, buf) =
              case st of
                ListState [TreeState s, TreeState ga, TreeState b] => (s, ga, b)
              | _ => NnError.argError (opName, "invalid rmsprop state")
            val effG =
              if Real.== (weightDecay, 0.0) then grads
              else ParamTree.map2 (mapReal2 (fn (g, p) => g + weightDecay * p)) (grads, params)
            val sqNext =
              ParamTree.map2 (mapReal2 (fn (s, g) => alpha * s + (1.0 - alpha) * g * g)) (sqAvg, effG)
            val gaNext =
              if centered then
                ParamTree.map2 (mapReal2 (fn (ga, g) => alpha * ga + (1.0 - alpha) * g)) (gradAvg, effG)
              else gradAvg
            val denom =
              if centered then
                ParamTree.map2 (mapReal2 (fn (s, ga) =>
                  if Real.isNan s orelse Real.isNan ga then 0.0 / 0.0
                  else Math.sqrt (Real.max (0.0, s - ga * ga)) + eps)) (sqNext, gaNext)
              else
                ParamTree.map (mapReal1 (fn s => Math.sqrt s + eps)) sqNext
            val rawRatio = ParamTree.map2 (mapReal2 (fn (g, d) => g / d)) (effG, denom)
            val (updates, bufNext) =
              if momentum > 0.0 then
                let
                  val bNext =
                    ParamTree.map2 (mapReal2 (fn (b, r) => momentum * b + r)) (buf, rawRatio)
                in
                  (ParamTree.map (scaleTensor (~lr)) bNext, bNext)
                end
              else
                (ParamTree.map (scaleTensor (~lr)) rawRatio, buf)
          in
            (updates, ListState [TreeState sqNext, TreeState gaNext, TreeState bufNext])
          end)
      }
    end

  fun adagrad {lr : real, lrDecay : real, weightDecay : real, eps : real, initialAccum : real}
    : 'a gradient_transform =
    let
      val opName = "NnOptim.adagrad"
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkNonNeg (opName, "lrDecay", lrDecay)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
      val () = checkPos (opName, "eps", eps)
      val () = checkNonNeg (opName, "initialAccum", initialAccum)
    in
      {
        init = (fn params =>
          PairState (StepState 0,
            TreeState (ParamTree.map (mapReal1 (fn _ => initialAccum)) params))),
        update = (fn (grads, params, st) =>
          let
            val (stepIdx, sumSq) =
              case st of
                PairState (StepState s, TreeState ss) => (s, ss)
              | _ => NnError.argError (opName, "invalid adagrad state")
            val clr = lr / (1.0 + Real.fromInt stepIdx * lrDecay)
            val effG =
              if Real.== (weightDecay, 0.0) then grads
              else ParamTree.map2 (mapReal2 (fn (g, p) => g + weightDecay * p)) (grads, params)
            val sumNext =
              ParamTree.map2 (mapReal2 (fn (s, g) => s + g * g)) (sumSq, effG)
            val updates =
              ParamTree.map2 (mapReal2 (fn (g, s) => ~(clr * g / (Math.sqrt s + eps))))
                (effG, sumNext)
          in
            (updates, PairState (StepState (stepIdx + 1), TreeState sumNext))
          end)
      }
    end

  fun adadelta {lr : real, rho : real, eps : real, weightDecay : real} : 'a gradient_transform =
    let
      val opName = "NnOptim.adadelta"
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkUnitInterval (opName, "rho", rho)
      val () = checkPos (opName, "eps", eps)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
    in
      {
        init = (fn params =>
          PairState (TreeState (zerosLikeTree params), TreeState (zerosLikeTree params))),
        update = (fn (grads, params, st) =>
          let
            val (sqAvg, accDelta) =
              case st of
                PairState (TreeState s, TreeState d) => (s, d)
              | _ => NnError.argError (opName, "invalid adadelta state")
            val effG =
              if Real.== (weightDecay, 0.0) then grads
              else ParamTree.map2 (mapReal2 (fn (g, p) => g + weightDecay * p)) (grads, params)
            val sqNext =
              ParamTree.map2 (mapReal2 (fn (s, g) => rho * s + (1.0 - rho) * g * g)) (sqAvg, effG)
            val delta =
              ParamTree.mapi (fn (k, g) =>
                let
                  val s = ParamTree.lookup (sqNext, k)
                  val d = ParamTree.lookup (accDelta, k)
                in
                  mapReal3 (fn (gi, si, di) =>
                    (Math.sqrt (di + eps) / Math.sqrt (si + eps)) * gi) (g, s, d)
                end) effG
            val accNext =
              ParamTree.map2 (mapReal2 (fn (d, del) => rho * d + (1.0 - rho) * del * del))
                (accDelta, delta)
            val updates = ParamTree.map (scaleTensor (~lr)) delta
          in
            (updates, PairState (TreeState sqNext, TreeState accNext))
          end)
      }
    end

  fun lion {lr : real, beta1 : real, beta2 : real, weightDecay : real} : 'a gradient_transform =
    let
      val opName = "NnOptim.lion"
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkUnitInterval (opName, "beta1", beta1)
      val () = checkUnitInterval (opName, "beta2", beta2)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
      fun sgn x =
        if Real.isNan x then x
        else if x > 0.0 then 1.0
        else if x < 0.0 then ~1.0
        else 0.0
    in
      {
        init = (fn params => TreeState (zerosLikeTree params)),
        update = (fn (grads, params, st) =>
          let
            val mTree = expectTree (opName, st)
            val updates =
              ParamTree.mapi (fn (k, g) =>
                let
                  val m = ParamTree.lookup (mTree, k)
                  val p = ParamTree.lookup (params, k)
                in
                  mapReal3 (fn (gi, mi, pi) =>
                    let val u = sgn (beta1 * mi + (1.0 - beta1) * gi)
                    in ~(lr * (u + weightDecay * pi)) end) (g, m, p)
                end) grads
            val mNext =
              ParamTree.map2 (mapReal2 (fn (m, g) => beta2 * m + (1.0 - beta2) * g)) (mTree, grads)
          in
            (updates, TreeState mNext)
          end)
      }
    end

  (* ---- Muon & Newton-Schulz Orthogonalization ---- *)

  fun newtonSchulz5 (steps : int) (mat : 'a Tensor.t) : 'a Tensor.t =
    let
      val opName = "NnOptim.newtonSchulz5"
      val () =
        if steps <= 0 then NnError.argError (opName, "steps must be positive")
        else ()
      val (m, n) =
        case Tensor.shape mat of
          [r, c] => (r, c)
        | _ => NnError.shapeError (opName, "newtonSchulz5 requires a 2-D matrix")
      val dt = Tensor.dtype mat
      val () =
        if D.isFloat (D.id dt) then ()
        else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name dt)
    in
      if m = 0 orelse n = 0 then mat
      else
        let
          val x64 = Tensor.cast D.f64 mat
          val transposed = m > n
          val xWork0 = if transposed then Tensor.contiguous (Tensor.transpose2d x64) else Tensor.contiguous x64
          val nrm = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} xWork0)
        in
          if Real.isNan nrm then mat
          else
            let
              val xInit = Blas.scal (1.0 / (nrm + 1.0e~7), xWork0)
              val aCoef = 3.4445
              val bCoef = ~4.7750
              val cCoef = 2.0315
              fun mm (p, q, tb) =
                Blas.gemm {transA = Blas.NoTrans, transB = tb, alpha = 1.0,
                           a = p, b = q, beta = 0.0, c = NONE}
              fun loop (k, x) =
                if k >= steps then x
                else
                  let
                    val a = mm (x, x, Blas.Trans)
                    val a2 = mm (a, a, Blas.NoTrans)
                    val b = Tensor.add (Blas.scal (bCoef, a), Blas.scal (cCoef, a2))
                    val bx = mm (b, x, Blas.NoTrans)
                    val xNext = Tensor.add (Blas.scal (aCoef, x), bx)
                  in
                    loop (k + 1, xNext)
                  end
              val xOrtho = loop (0, xInit)
              val xFinal = if transposed then Tensor.transpose2d xOrtho else xOrtho
            in
              Tensor.cast dt xFinal
            end
        end
    end

  fun muon {lr : real, momentum : real, nesterov : bool, nsSteps : int, weightDecay : real}
    : 'a gradient_transform =
    let
      val opName = "NnOptim.muon"
      val () = checkNonNeg (opName, "lr", lr)
      val () = checkUnitInterval (opName, "momentum", momentum)
      val () = checkNonNeg (opName, "weightDecay", weightDecay)
      val () = if nsSteps <= 0 then NnError.argError (opName, "nsSteps must be positive") else ()
    in
      {
        init = (fn params => TreeState (zerosLikeTree params)),
        update = (fn (grads, params, st) =>
          let
            val mTree = expectTree (opName, st)
            val mNext =
              ParamTree.map2 (mapReal2 (fn (m, g) => momentum * m + g)) (mTree, grads)
            val updates =
              ParamTree.mapi (fn (k, g) =>
                let
                  val m = ParamTree.lookup (mNext, k)
                  val p = ParamTree.lookup (params, k)
                  val u =
                    if nesterov then mapReal2 (fn (gi, mi) => gi + momentum * mi) (g, m)
                    else m
                in
                  case Tensor.shape u of
                    [rows, cols] =>
                      let
                        val uOrth = newtonSchulz5 nsSteps u
                        val rmsScale =
                          Math.sqrt (Real.max (1.0, Real.fromInt rows / Real.fromInt cols))
                      in
                        mapReal2 (fn (ui, pi) =>
                          ~(lr * (rmsScale * ui + weightDecay * pi))) (uOrth, p)
                      end
                  | _ =>
                      mapReal2 (fn (ui, pi) => ~(lr * (ui + weightDecay * pi))) (u, p)
                end) grads
          in
            (updates, TreeState mNext)
          end)
      }
    end

  (* ---- Closure-Based Two-Loop L-BFGS ---- *)

  fun treeDot (a : 'a ParamTree.t, b : 'a ParamTree.t) : real =
    let
      val prods = ParamTree.map2 (mapReal2 (fn (x, y) => x * y)) (a, b)
    in
      ParamTree.fold (fn (_, t, acc) =>
        acc + Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.cast D.f64 t)))
        0.0 prods
    end

  fun lbfgsInit {historySize : int, lr : real, maxLineSearch : int}
      (_ : 'a ParamTree.t) : 'a lbfgs_state =
    let
      val opName = "NnOptim.lbfgsInit"
      val () = checkPos (opName, "lr", lr)
      val () =
        if historySize <= 0 orelse maxLineSearch <= 0 then
          NnError.argError (opName, "historySize and maxLineSearch must be positive")
        else ()
    in
      {historySize = historySize, lr = lr, maxLineSearch = maxLineSearch, pairs = []}
    end

  fun lbfgsStep (valueAndGrad : 'a ParamTree.t -> 'a Tensor.t * 'a ParamTree.t)
      (params : 'a ParamTree.t, st as {historySize, lr, maxLineSearch, pairs} : 'a lbfgs_state)
    : 'a Tensor.t * 'a ParamTree.t * 'a lbfgs_state =
    let
      val (loss0, grad0) = valueAndGrad params
      val loss0Val = Tensor.item (Tensor.cast D.f64 loss0)
      (* Two-loop recursion: pairs stored most-recent-first *)
      val q0 = grad0
      val (alphasRev, qAfterFwd) =
        List.foldl (fn ((s, y, rho), (alps, q)) =>
          let
            val a = rho * treeDot (s, q)
            val q' = ParamTree.map2 (mapReal2 (fn (qi, yi) => qi - a * yi)) (q, y)
          in
            (a :: alps, q')
          end) ([], q0) pairs
      val gamma =
        case pairs of
          [] => 1.0
        | (_, y, rho0) :: _ =>
            let val yy = treeDot (y, y)
            in if yy > 1.0e~20 andalso rho0 > 0.0 then (1.0 / rho0) / yy else 1.0 end
      val r0 = ParamTree.map (scaleTensor gamma) qAfterFwd
      val pairsOldFirst = List.rev pairs
      val rFinal =
        ListPair.foldl (fn ((s, y, rho), alpha, r) =>
          let
            val beta = rho * treeDot (y, r)
          in
            ParamTree.map2 (mapReal2 (fn (ri, si) => ri + (alpha - beta) * si)) (r, s)
          end) r0 (pairsOldFirst, alphasRev)
      val dir0 = ParamTree.map (scaleTensor ~1.0) rFinal
      val dg0 = treeDot (grad0, dir0)
      val dir = if dg0 < 0.0 then dir0 else ParamTree.map (scaleTensor ~1.0) grad0
      val dg = if dg0 < 0.0 then dg0 else ~(treeDot (grad0, grad0))

      (* Armijo backtracking line search *)
      fun lineSearch (iter : int, stepSz : real) =
        let
          val candParams =
            ParamTree.map2 (mapReal2 (fn (pi, di) => pi + stepSz * di)) (params, dir)
          val (candLoss, candGrad) = valueAndGrad candParams
          val candVal = Tensor.item (Tensor.cast D.f64 candLoss)
        in
          if Real.isFinite candVal andalso candVal <= loss0Val + 1.0e~4 * stepSz * dg then
            (candLoss, candParams, candGrad)
          else if iter + 1 >= maxLineSearch then
            if Real.isFinite candVal orelse not (Real.isFinite loss0Val) then
              (candLoss, candParams, candGrad)
            else
              (loss0, params, grad0)
          else
            lineSearch (iter + 1, 0.5 * stepSz)
        end

      val (nextLoss, nextParams, nextGrad) = lineSearch (0, lr)
      val sVec = ParamTree.map2 subTensor (nextParams, params)
      val yVec = ParamTree.map2 subTensor (nextGrad, grad0)
      val sy = treeDot (sVec, yVec)
      val sNorm = ParamTree.globalNorm sVec
      val yNorm = ParamTree.globalNorm yVec
      val nextPairs =
        if sy > 1.0e~12 * sNorm * yNorm andalso sy > 0.0 then
          let val added = (sVec, yVec, 1.0 / sy) :: pairs
          in
            if List.length added > historySize then List.take (added, historySize)
            else added
          end
        else pairs
    in
      (nextLoss, nextParams,
       {historySize = historySize, lr = lr, maxLineSearch = maxLineSearch, pairs = nextPairs})
    end

  (* ---- ModelEma ---- *)

  fun emaInit {decay : real} (params : 'a ParamTree.t) : 'a ema_state =
    let
      val () = checkUnitInterval ("NnOptim.emaInit", "decay", decay)
    in
      {decay = decay, updates = 0, shadow = params}
    end

  fun emaUpdate (params : 'a ParamTree.t) ({decay, updates, shadow} : 'a ema_state) : 'a ema_state =
    let
      val u = updates + 1
      val d = Real.min (decay, Real.fromInt (1 + u) / Real.fromInt (10 + u))
      val oneMinusD = 1.0 - d
      val nextShadow =
        ParamTree.map2 (mapReal2 (fn (s, p) => d * s + oneMinusD * p)) (shadow, params)
    in
      {decay = decay, updates = u, shadow = nextShadow}
    end

  fun emaParams ({shadow, ...} : 'a ema_state) : 'a ParamTree.t = shadow
end
