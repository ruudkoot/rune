(* Pure functional training/evaluation execution context carrying mode,
   splittable PRNG state, AMP dtype policy, and dynamic `GradScaler`.

   Implements: NN_CONTEXT *)
structure NnContext :> NN_CONTEXT =
struct
  datatype mode = Train | Eval
  datatype amp_dtype = AmpF16 | AmpBF16

  type grad_scaler = {
    scale : real,
    growthFactor : real,
    backoffFactor : real,
    growthInterval : int,
    growthTracker : int
  }

  type t = {
    mode : mode,
    rng : Random.gen,
    amp : amp_dtype option,
    scaler : grad_scaler option
  }

  fun validateScaler (opName : string, s : grad_scaler) : unit =
    if not (Real.isFinite (#scale s)) orelse #scale s <= 0.0 then
      NnError.argError (opName, "grad_scaler scale must be finite and positive")
    else if not (Real.isFinite (#growthFactor s)) orelse #growthFactor s < 1.0 then
      NnError.argError (opName, "grad_scaler growthFactor must be finite and >= 1.0")
    else if not (Real.isFinite (#backoffFactor s))
            orelse #backoffFactor s <= 0.0 orelse #backoffFactor s > 1.0 then
      NnError.argError (opName, "grad_scaler backoffFactor must be in (0.0, 1.0]")
    else if #growthInterval s <= 0 then
      NnError.argError (opName, "grad_scaler growthInterval must be positive")
    else if #growthTracker s < 0 then
      NnError.argError (opName, "grad_scaler growthTracker must be non-negative")
    else ()

  fun validateScalerOpt (opName : string, sOpt : grad_scaler option) : unit =
    case sOpt of
      NONE => ()
    | SOME s => validateScaler (opName, s)

  val defaultScaler : grad_scaler = {
    scale = 65536.0,
    growthFactor = 2.0,
    backoffFactor = 0.5,
    growthInterval = 2000,
    growthTracker = 0
  }

  fun makeScaler {initScale, growthFactor, backoffFactor, growthInterval} : grad_scaler =
    let
      val s = {
        scale = initScale,
        growthFactor = growthFactor,
        backoffFactor = backoffFactor,
        growthInterval = growthInterval,
        growthTracker = 0
      }
      val () = validateScaler ("NnContext.makeScaler", s)
    in
      s
    end

  fun make {mode = m, rng = r, amp = a, scaler = sOpt} : t =
    (validateScalerOpt ("NnContext.make", sOpt);
     {mode = m, rng = r, amp = a, scaler = sOpt})

  fun train (r : Random.gen) : t =
    {mode = Train, rng = r, amp = NONE, scaler = NONE}

  fun eval (r : Random.gen) : t =
    {mode = Eval, rng = r, amp = NONE, scaler = NONE}

  fun withMode (m : mode) ({rng = r, amp = a, scaler = s, ...} : t) : t =
    {mode = m, rng = r, amp = a, scaler = s}

  fun mode ({mode = m, ...} : t) : mode = m

  fun isTrain ({mode = m, ...} : t) : bool =
    case m of Train => true | Eval => false

  fun rng ({rng = r, ...} : t) : Random.gen = r

  fun splitRng ({mode = m, rng = r, amp = a, scaler = s} : t) : Random.gen * t =
    let
      val (child, nextRng) = Random.split r
    in
      (child, {mode = m, rng = nextRng, amp = a, scaler = s})
    end

  fun setRng (r : Random.gen) ({mode = m, amp = a, scaler = s, ...} : t) : t =
    {mode = m, rng = r, amp = a, scaler = s}

  fun ampDtype ({amp = a, ...} : t) : amp_dtype option = a

  fun withAmp (aOpt : amp_dtype option) (sOpt : grad_scaler option)
      ({mode = m, rng = r, ...} : t) : t =
    (validateScalerOpt ("NnContext.withAmp", sOpt);
     {mode = m, rng = r, amp = aOpt, scaler = sOpt})

  fun scaler ({scaler = s, ...} : t) : grad_scaler option = s

  fun setScaler (sOpt : grad_scaler option) ({mode = m, rng = r, amp = a, ...} : t) : t =
    (validateScalerOpt ("NnContext.setScaler", sOpt);
     {mode = m, rng = r, amp = a, scaler = sOpt})

  fun scaleLoss (ctx : t) (loss : 'a Autograd.var) : 'a Autograd.var =
    case #scaler ctx of
      NONE => loss
    | SOME s =>
        let
          val dt = Autograd.dtype loss
          val sc = Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 (#scale s)))
        in
          Autograd.scale (sc, loss)
        end

  fun isTensorFinite (t : 'a Tensor.t) : bool =
    Tensor.item (Tensor.all {axes = NONE, keepdims = false} (Tensor.isFinite t))

  fun unscaleTensor (scale : real) (t : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype t
      val id = Tensor.dtypeId t
      val invScale = 1.0 / scale
      val invOk64 = Real.isFinite invScale andalso invScale > 0.0
    in
      case id of
        TensorDtype.F64 =>
          if invOk64 then
            let val s = Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 invScale))
            in Tensor.mul (t, Tensor.scalar dt s) end
          else
            let val s = Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 scale))
            in Tensor.div (t, Tensor.scalar dt s) end
      | TensorDtype.F32 =>
          if invOk64 andalso invScale >= 1.0e~37 andalso invScale <= 1.0e37 then
            let val s = Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 invScale))
            in Tensor.mul (t, Tensor.scalar dt s) end
          else
            let
              val t64 = Tensor.cast TensorDtype.f64 t
              val scaled64 =
                if invOk64 then Tensor.mul (t64, Tensor.scalar TensorDtype.f64 invScale)
                else Tensor.div (t64, Tensor.scalar TensorDtype.f64 scale)
            in
              Tensor.cast dt scaled64
            end
      | _ =>
          let
            val t64 = Tensor.cast TensorDtype.f64 t
            val scaled64 =
              if invOk64 then Tensor.mul (t64, Tensor.scalar TensorDtype.f64 invScale)
              else Tensor.div (t64, Tensor.scalar TensorDtype.f64 scale)
          in
            Tensor.cast dt scaled64
          end
    end

  fun unscaleTree (ctx : t) (grads : 'a ParamTree.t) : 'a ParamTree.t * bool =
    let
      val unscaled =
        case #scaler ctx of
          NONE => grads
        | SOME s => ParamTree.map (unscaleTensor (#scale s)) grads
      val ok =
        ParamTree.fold (fn (_, t, acc) => acc andalso isTensorFinite t) true unscaled
    in
      (unscaled, ok)
    end

  fun updateScaler (isFinite : bool) (ctx as {mode = m, rng = r, amp = a, scaler = sOpt} : t) : t =
    case sOpt of
      NONE => ctx
    | SOME s =>
        let
          val nextScaler =
            if isFinite then
              let
                val nextTracker = #growthTracker s + 1
              in
                if nextTracker >= #growthInterval s then
                  let
                    val grown = #scale s * #growthFactor s
                    val safeScale = if Real.isFinite grown then grown else #scale s
                  in
                    {
                      scale = safeScale,
                      growthFactor = #growthFactor s,
                      backoffFactor = #backoffFactor s,
                      growthInterval = #growthInterval s,
                      growthTracker = 0
                    }
                  end
                else
                  {
                    scale = #scale s,
                    growthFactor = #growthFactor s,
                    backoffFactor = #backoffFactor s,
                    growthInterval = #growthInterval s,
                    growthTracker = nextTracker
                  }
              end
            else
              let
                val backedOff = #scale s * #backoffFactor s
                val safeScale =
                  if Real.isFinite backedOff andalso backedOff > 0.0 then backedOff
                  else #scale s
              in
                {
                  scale = safeScale,
                  growthFactor = #growthFactor s,
                  backoffFactor = #backoffFactor s,
                  growthInterval = #growthInterval s,
                  growthTracker = 0
                }
              end
        in
          {mode = m, rng = r, amp = a, scaler = SOME nextScaler}
        end

  fun stepAmp (ctx : t) (grads : 'a ParamTree.t) (applyFn : 'a ParamTree.t -> 'b) : 'b option * t =
    let
      val (unscaled, ok) = unscaleTree ctx grads
      val ctx' = updateScaler ok ctx
    in
      if ok then (SOME (applyFn unscaled), ctx')
      else (NONE, ctx')
    end
end
