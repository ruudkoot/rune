(* Deterministic neural-network parameter initializers parameterized by
   `'a TensorDtype.dtype` and splittable `Random.gen`.

   Implements: NN_INIT *)
structure NnInit :> NN_INIT =
struct
  datatype fan_mode = FanIn | FanOut

  datatype nonlinearity =
      Linear
    | Conv1d
    | Conv2d
    | Conv3d
    | Sigmoid
    | Tanh
    | ReLU
    | LeakyReLU of real
    | SELU

  val invSqrt2 = 0.70710678118654752440
  val sqrt2 = 1.41421356237309504880

  fun checkFloat (opName : string, dt : 'a TensorDtype.dtype) : unit =
    if TensorDtype.isFloat (TensorDtype.id dt) then ()
    else
      NnError.dtypeError (opName,
        "expected floating-point dtype, got " ^ TensorDtype.name dt)

  fun checkFinite (opName : string, label : string, x : real) : unit =
    if Real.isFinite x then ()
    else NnError.argError (opName, label ^ " must be finite")

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun validateShape (opName : string, shape : int list) : int =
    let
      fun checkNeg ([], hasZero) = hasZero
        | checkNeg (d :: ds, hasZero) =
            if d < 0 then NnError.shapeError (opName, "negative dimension " ^ Int.toString d)
            else checkNeg (ds, hasZero orelse d = 0)
      val hasZero = checkNeg (shape, false)
    in
      if hasZero then 0
      else
        let
          val () = NnLimits.validateTensorSize NnLimits.defaultLimits shape 8
          val total =
            List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shape
        in
          if IntInf.> (total, maxIntInf) then
            NnError.limitError (opName, "tensor element count overflows int")
          else
            IntInf.toInt total
        end
    end

  fun mapTensorExn (opName : string, ex : exn) : 'a =
    case ex of
      NnError.NnError _ => raise ex
    | TensorError.TensorError {code = TensorError.DtypeMismatch, message} =>
        NnError.dtypeError (opName, message)
    | TensorError.TensorError {code = TensorError.UnsupportedDtype, message} =>
        NnError.dtypeError (opName, message)
    | TensorError.TensorError {code = TensorError.NonFiniteInput, message} =>
        NnError.argError (opName, message)
    | TensorError.TensorError {message, ...} =>
        NnError.shapeError (opName, message)
    | _ => raise ex

  fun calculateGain (nl : nonlinearity) : real =
    case nl of
      Linear => 1.0
    | Conv1d => 1.0
    | Conv2d => 1.0
    | Conv3d => 1.0
    | Sigmoid => 1.0
    | Tanh => 5.0 / 3.0
    | ReLU => sqrt2
    | LeakyReLU slope =>
        (checkFinite ("NnInit.calculateGain", "negativeSlope", slope);
         sqrt2 / Special.hypot (1.0, slope))
    | SELU => 0.75

  fun calculateFans (shape : int list) : int * int =
    let
      val opName = "NnInit.calculateFans"
      fun checkNeg [] = ()
        | checkNeg (d :: ds) =
            if d < 0 then NnError.shapeError (opName, "negative dimension " ^ Int.toString d)
            else checkNeg ds
      val () = checkNeg shape
      fun toCheckedInt (v : IntInf.int) : int =
        if IntInf.> (v, maxIntInf) then
          NnError.limitError (opName, "fan calculation overflows int")
        else
          IntInf.toInt v
    in
      case shape of
        [] => NnError.shapeError (opName, "fan_in and fan_out require rank >= 2, got 0")
      | [_] => NnError.shapeError (opName, "fan_in and fan_out require rank >= 2, got 1")
      | [outF, inF] => (inF, outF)
      | outC :: inC :: rest =>
          if List.exists (fn d => d = 0) rest orelse (inC = 0 andalso outC = 0) then
            (0, 0)
          else
            let
              fun prodBounded ([], acc) = acc
                | prodBounded (d :: ds, acc) =
                    let val next = IntInf.* (acc, IntInf.fromInt d)
                    in
                      if IntInf.> (next, maxIntInf) then
                        NnError.limitError (opName, "receptive field size overflows int")
                      else prodBounded (ds, next)
                    end
              val rf = prodBounded (rest, IntInf.fromInt 1)
              val fanIn = IntInf.* (IntInf.fromInt inC, rf)
              val fanOut = IntInf.* (IntInf.fromInt outC, rf)
            in
              (toCheckedInt fanIn, toCheckedInt fanOut)
            end
    end

  fun zeros (dt : 'a TensorDtype.dtype) (shape : int list) : 'a Tensor.t =
    let
      val opName = "NnInit.zeros"
      val _ = validateShape (opName, shape)
    in
      Tensor.zeros dt shape handle ex => mapTensorExn (opName, ex)
    end

  fun ones (dt : 'a TensorDtype.dtype) (shape : int list) : 'a Tensor.t =
    let
      val opName = "NnInit.ones"
      val _ = validateShape (opName, shape)
    in
      Tensor.ones dt shape handle ex => mapTensorExn (opName, ex)
    end

  fun constant (dt : 'a TensorDtype.dtype) (shape : int list) (v : real) : 'a Tensor.t =
    let
      val opName = "NnInit.constant"
      val _ = validateShape (opName, shape)
    in
      Tensor.cast dt (Tensor.full TensorDtype.f64 (shape, v))
      handle ex => mapTensorExn (opName, ex)
    end

  fun uniform {low : real, high : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.uniform"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "low", low)
      val () = checkFinite (opName, "high", high)
      val () = if low > high then NnError.argError (opName, "low must be <= high") else ()
      val _ = validateShape (opName, shape)
      val (t64, g') =
        Tensor.randUniform {low = low, high = high} shape gen
        handle ex => mapTensorExn (opName, ex)
    in
      (Tensor.cast dt t64, g')
    end

  fun normal {mean : real, std : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.normal"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "mean", mean)
      val () = checkFinite (opName, "std", std)
      val () = if std < 0.0 then NnError.argError (opName, "std must be >= 0") else ()
      val _ = validateShape (opName, shape)
      val (t64, g') =
        Tensor.randNormal {mean = mean, std = std} shape gen
        handle ex => mapTensorExn (opName, ex)
    in
      (Tensor.cast dt t64, g')
    end

  fun truncNormal {mean : real, std : real, a : real, b : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.truncNormal"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "mean", mean)
      val () = checkFinite (opName, "std", std)
      val () = checkFinite (opName, "a", a)
      val () = checkFinite (opName, "b", b)
      val () = if std < 0.0 then NnError.argError (opName, "std must be >= 0") else ()
      val () = if a > b then NnError.argError (opName, "requires a <= b") else ()
      val n = validateShape (opName, shape)
    in
      if n = 0 then (zeros dt shape, gen)
      else if Real.== (std, 0.0) orelse Real.== (a, b) then
        let val clamped = Real.min (b, Real.max (a, mean))
        in (constant dt shape clamped, gen) end
      else
        let
          fun normCdf z = 0.5 * (1.0 + Special.erf (z * invSqrt2))
          val l = normCdf ((a - mean) / std)
          val u = normCdf ((b - mean) / std)
        in
          if u <= l orelse Real.abs (u - l) <= 1.0e~15 then
            let val clamped = Real.min (b, Real.max (a, mean))
            in (constant dt shape clamped, gen) end
          else
            let
              val arr = RealArray.array (n, 0.0)
              val span = u - l
              val maxQ = 1.0 - 1.0e~15
              fun loop (i, g) =
                if i >= n then g
                else
                  let
                    val (p, g') = Random.real g
                    val q0 = 2.0 * (l + span * p) - 1.0
                    val q = Real.min (maxQ, Real.max (~maxQ, q0))
                    val z = sqrt2 * Special.erfinv q
                    val v = Real.min (b, Real.max (a, mean + std * z))
                  in
                    RealArray.update (arr, i, v);
                    loop (i + 1, g')
                  end
              val gEnd = loop (0, gen)
              val t64 = Tensor.fromRealVector (shape, RealArray.vector arr)
            in
              (Tensor.cast dt t64, gEnd)
            end
        end
    end

  fun xavierUniform {gain : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.xavierUniform"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "gain", gain)
      val () = if gain < 0.0 then NnError.argError (opName, "gain must be >= 0") else ()
      val _ = validateShape (opName, shape)
      val (fanIn, fanOut) = calculateFans shape
      val () =
        if fanIn <= 0 orelse fanOut <= 0 then
          NnError.shapeError (opName, "fanIn and fanOut must be positive")
        else ()
      val (t64, g') =
        Tensor.xavierUniform {fanIn = fanIn, fanOut = fanOut, gain = gain} shape gen
        handle ex => mapTensorExn (opName, ex)
    in
      (Tensor.cast dt t64, g')
    end

  fun xavierNormal {gain : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.xavierNormal"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "gain", gain)
      val () = if gain < 0.0 then NnError.argError (opName, "gain must be >= 0") else ()
      val _ = validateShape (opName, shape)
      val (fanIn, fanOut) = calculateFans shape
      val () =
        if fanIn <= 0 orelse fanOut <= 0 then
          NnError.shapeError (opName, "fanIn and fanOut must be positive")
        else ()
      val (t64, g') =
        Tensor.xavierNormal {fanIn = fanIn, fanOut = fanOut, gain = gain} shape gen
        handle ex => mapTensorExn (opName, ex)
    in
      (Tensor.cast dt t64, g')
    end

  fun selectFan (opName : string, mode : fan_mode, shape : int list) : int =
    let
      val (fanIn, fanOut) = calculateFans shape
      val fan = case mode of FanIn => fanIn | FanOut => fanOut
    in
      if fan <= 0 then NnError.shapeError (opName, "selected fan must be positive")
      else fan
    end

  fun kaimingUniform {mode : fan_mode, nonlinearity : nonlinearity}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.kaimingUniform"
      val () = checkFloat (opName, dt)
      val fan = selectFan (opName, mode, shape)
      val gain = calculateGain nonlinearity
      val bound = gain * Math.sqrt (3.0 / Real.fromInt fan)
    in
      uniform {low = ~bound, high = bound} dt shape gen
    end

  fun kaimingNormal {mode : fan_mode, nonlinearity : nonlinearity}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.kaimingNormal"
      val () = checkFloat (opName, dt)
      val fan = selectFan (opName, mode, shape)
      val gain = calculateGain nonlinearity
      val std = gain / Math.sqrt (Real.fromInt fan)
    in
      normal {mean = 0.0, std = std} dt shape gen
    end

  fun orthogonal {gain : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.orthogonal"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "gain", gain)
      val _ = validateShape (opName, shape)
      val (rows, cols) =
        case shape of
          r :: rest =>
            if List.null rest then
              NnError.shapeError (opName, "orthogonal requires tensor rank >= 2, got 1")
            else
              let
                val cInf =
                  List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d))
                    (IntInf.fromInt 1) rest
              in
                if IntInf.> (cInf, maxIntInf) then
                  NnError.limitError (opName, "orthogonal column product overflows int")
                else
                  (r, IntInf.toInt cInf)
              end
        | [] => NnError.shapeError (opName, "orthogonal requires tensor rank >= 2, got 0")
    in
      if rows = 0 orelse cols = 0 then (zeros dt shape, gen)
      else
        let
          val m = Int.max (rows, cols)
          val n = Int.min (rows, cols)
          val (flattened, g') = Tensor.randNormal {mean = 0.0, std = 1.0} [m, n] gen
          val {q, r} = Lapack.qr {mode = Lapack.QrReduced} flattened
          val d = Tensor.diag (r, 0)
          val signVec =
            RealVector.tabulate (n, fn i =>
              if Tensor.get (d, [i]) >= 0.0 then 1.0 else ~1.0)
          val signRow = Tensor.fromRealVector ([1, n], signVec)
          val qHaar = Tensor.mul (q, signRow)
          val qOriented = if rows < cols then Tensor.transpose2d qHaar else qHaar
          val qScaled =
            if Real.== (gain, 1.0) then qOriented
            else Blas.scal (gain, qOriented)
          val qReshaped = Tensor.reshape (qScaled, shape)
        in
          (Tensor.cast dt qReshaped, g')
        end
    end

  fun dirac {groups : int} (dt : 'a TensorDtype.dtype) (shape : int list) : 'a Tensor.t =
    let
      val opName = "NnInit.dirac"
      val () = checkFloat (opName, dt)
      val () = if groups <= 0 then NnError.argError (opName, "groups must be positive") else ()
      val rk = List.length shape
      val () =
        if rk < 3 orelse rk > 5 then
          NnError.shapeError (opName, "dirac requires 3-D, 4-D, or 5-D tensor, got rank " ^ Int.toString rk)
        else ()
      val _ = validateShape (opName, shape)
      val outC = List.nth (shape, 0)
      val inC = List.nth (shape, 1)
      val spatial = List.drop (shape, 2)
      val () =
        if outC <= 0 orelse inC <= 0 orelse List.exists (fn d => d <= 0) spatial then
          NnError.shapeError (opName, "all dimensions must be positive for dirac")
        else if outC mod groups <> 0 then
          NnError.shapeError (opName, "outChannels must be divisible by groups")
        else ()
      val outPerGroup = outC div groups
      val minC = Int.min (outPerGroup, inC)
      val centers = List.map (fn d => d div 2) spatial
      val mut = Tensor.Mut.zeros TensorDtype.f64 shape
      fun fillGroup g =
        if g >= groups then ()
        else
          let
            fun fillChan c =
              if c >= minC then ()
              else
                (Tensor.Mut.set (mut, (g * outPerGroup + c) :: c :: centers, 1.0);
                 fillChan (c + 1))
          in
            fillChan 0;
            fillGroup (g + 1)
          end
      val () = fillGroup 0
    in
      Tensor.cast dt (Tensor.Mut.freeze mut)
    end

  fun sparse {sparsity : real, std : real}
      (dt : 'a TensorDtype.dtype) (shape : int list) (gen : Random.gen)
    : 'a Tensor.t * Random.gen =
    let
      val opName = "NnInit.sparse"
      val () = checkFloat (opName, dt)
      val () = checkFinite (opName, "sparsity", sparsity)
      val () = checkFinite (opName, "std", std)
      val () =
        if sparsity < 0.0 orelse sparsity > 1.0 then
          NnError.argError (opName, "sparsity must be in [0, 1]")
        else if std < 0.0 then
          NnError.argError (opName, "std must be >= 0")
        else ()
      val (rows, cols) =
        case shape of
          [r, c] =>
            if r < 0 orelse c < 0 then
              NnError.shapeError (opName, "negative dimension in sparse shape")
            else (r, c)
        | _ => NnError.shapeError (opName,
                 "sparse requires 2-D tensor, got rank " ^ Int.toString (List.length shape))
      val (base, g1) = Tensor.randNormal {mean = 0.0, std = std} [rows, cols] gen
      val numZeros =
        Int.min (rows, Int.max (0, Real.floor (sparsity * Real.fromInt rows)))
    in
      if rows = 0 orelse cols = 0 orelse numZeros = 0 then
        (Tensor.cast dt base, g1)
      else
        let
          val mut = Tensor.Mut.thaw base
          fun zeroCol (j, g) =
            if j >= cols then g
            else
              let
                val (perm, g') = Tensor.randPerm rows g
                fun zeroRows k =
                  if k >= numZeros then ()
                  else
                    let
                      val r = Int64.toInt (Tensor.get (perm, [k]))
                    in
                      Tensor.Mut.set (mut, [r, j], 0.0);
                      zeroRows (k + 1)
                    end
              in
                zeroRows 0;
                zeroCol (j + 1, g')
              end
          val gEnd = zeroCol (0, g1)
        in
          (Tensor.cast dt (Tensor.Mut.freeze mut), gEnd)
        end
    end
end
