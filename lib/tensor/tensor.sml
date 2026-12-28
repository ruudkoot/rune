(* Immutable N-dimensional strided unboxed/boxed tensors (`'a t`), explicit
   mutable tensor buffers (`'a Mut.t`), NumPy Array API indexing/broadcasting,
   elementwise ufuncs, pairwise-compensated reductions, sorting, random
   initializers, and shared numerical/ML helpers.

   Implements: TENSOR *)
structure Tensor : TENSOR =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal

  type 'a t = 'a I.t
  type 'a tensor = 'a t

  type f64 = real t
  type f32 = Real32.real t
  type f16 = TensorDtype.Float16.t t
  type bf16 = TensorDtype.BFloat16.t t
  type c128 = TensorDtype.complex128 t
  type c64 = TensorDtype.complex64 t
  type i64 = Int64.int t
  type i32 = Int32.int t
  type u8 = Word8.word t
  type mask = bool t
  type z_t = IntInf.int t
  type q_t = Rational.t t

  datatype order = datatype I.order
  datatype slice_item = datatype I.slice_item

  datatype search_side = SearchLeft | SearchRight

  datatype norm_kind =
      NormL1 | NormL2 | NormInf | NormNegInf | NormFrobenius | NormLp of real

  datatype dist_metric =
      DistEuclidean
    | DistSqEuclidean
    | DistManhattan
    | DistChebyshev
    | DistCosine
    | DistMinkowski of real

  type reduce_opts = {axes : int list option, keepdims : bool}

  structure Mut =
  struct
    type 'a t = 'a I.mut

    val zeros = I.mutZeros
    val full = I.mutFull
    val empty = I.mutEmpty
    val thaw = I.mutThaw
    val freeze = I.mutFreeze
    val withMut = I.mutWithMut
    val shape = I.mutShape
    val strides = I.mutStrides
    val rank = I.mutRank
    val size = I.mutSize
    val dtype = I.mutDtype
    val get = I.mutGet
    val set = I.mutSet
    val fill = I.mutFill
    val sliceView = I.mutSliceView
    val transposeView = I.mutTransposeView
    val copyInto = I.mutCopyInto
    val addInto = I.mutAddInto
    val mulInto = I.mutMulInto
    val scaleInto = I.mutScaleInto
  end

  val dtype = I.dtype
  val dtypeId = I.dtypeId
  val shape = I.shape
  val shapeVec = I.shapeVec
  val strides = I.strides
  val rank = I.rank
  val dim = I.dim
  val size = I.size
  val offset = I.offset
  val isScalar = I.isScalar
  val isEmpty = I.isEmpty
  val isCContiguous = I.isCContiguous
  val isFContiguous = I.isFContiguous
  val isContiguous = I.isContiguous
  val contiguous = I.contiguous
  val asOrder = I.asOrder
  val copy = I.copy

  val scalar = I.scalar
  val zeros = I.zeros
  fun zerosLike (x : 'a t) : 'a t = I.zeros (I.dtype x) (I.shape x)
  val ones = I.ones
  fun onesLike (x : 'a t) : 'a t = I.ones (I.dtype x) (I.shape x)
  val full = I.full
  fun fullLike (x : 'a t, v : 'a) : 'a t = I.full (I.dtype x) (I.shape x, v)
  val fromList = I.fromList
  val fromVector = I.fromVector
  val fromRealVector = I.fromRealVector
  val toRealVector = I.toRealVector
  val fromComplex128RealVector = I.fromComplex128RealVector
  val toComplex128RealVector = I.toComplex128RealVector
  val fromBytes = I.fromBytes
  val toCompactBytes = I.toCompactBytes
  val tabulate = I.tabulate

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun checkDimInf (opName : string, d : IntInf.int) : int =
    if IntInf.< (d, IntInf.fromInt 0) then
      TensorError.fail (TensorError.InvalidShape,
        opName ^ ": negative dimension " ^ IntInf.toString d)
    else if IntInf.> (d, maxIntInf) then
      TensorError.fail (TensorError.LimitExceeded,
        opName ^ ": dimension " ^ IntInf.toString d ^ " exceeds integer limit")
    else
      IntInf.toInt d

  fun arange {start : real, stop : real, step : real} : f64 =
    let
      val () =
        if not (Real.isFinite start andalso Real.isFinite stop andalso Real.isFinite step) then
          TensorError.fail (TensorError.NonFiniteInput, "arange: non-finite start, stop, or step")
        else if Real.== (step, 0.0) then
          TensorError.fail (TensorError.InvalidStride, "arange: step cannot be zero")
        else ()
      val empty =
        (step > 0.0 andalso stop <= start) orelse (step < 0.0 andalso stop >= start)
    in
      if empty then I.zeros TensorDtype.f64 [0]
      else
        let
          val diff = stop - start
          val nReal =
            if Real.isFinite diff then Real.realCeil (diff / step)
            else Real.realCeil (stop / step - start / step)
          val maxElemR = Real.fromLargeInt (#maxElements TensorError.defaultLimits)
          val () =
            if not (Real.isFinite nReal) orelse nReal > maxElemR then
              TensorError.fail (TensorError.LimitExceeded, "arange: element count exceeds limit")
            else ()
          val n = if nReal <= 0.0 then 0 else Real.trunc nReal
          val _ = I.validateShapeForDtype (TensorDtype.f64, [n])
          val v = RealVector.tabulate (n, fn i => start + Real.fromInt i * step)
        in
          I.fromRealVector ([n], v)
        end
    end

  fun arangeInt {start : int, stop : int, step : int} : i64 =
    let
      val () =
        if step = 0 then
          TensorError.fail (TensorError.InvalidStride, "arangeInt: step cannot be zero")
        else ()
      val empty =
        (step > 0 andalso stop <= start) orelse (step < 0 andalso stop >= start)
    in
      if empty then I.zeros TensorDtype.i64 [0]
      else
        let
          val diff = IntInf.abs (IntInf.- (IntInf.fromInt stop, IntInf.fromInt start))
          val aStep = IntInf.abs (IntInf.fromInt step)
          val nInf = IntInf.div (IntInf.+ (diff, IntInf.- (aStep, IntInf.fromInt 1)), aStep)
          val n = checkDimInf ("arangeInt", nInf)
          val _ = I.validateShapeForDtype (TensorDtype.i64, [n])
          val start64 = Int64.fromInt start
          val step64 = Int64.fromInt step
        in
          I.fromVector TensorDtype.i64
            ([n], Vector.tabulate (n, fn i => Int64.+ (start64, Int64.* (Int64.fromInt i, step64))))
        end
    end

  fun linspace {start : real, stop : real, num : int, endpoint : bool} : f64 =
    let
      val () =
        if num < 0 then
          TensorError.fail (TensorError.InvalidShape, "linspace: num must be non-negative")
        else if not (Real.isFinite start andalso Real.isFinite stop) then
          TensorError.fail (TensorError.NonFiniteInput, "linspace: non-finite start or stop")
        else ()
      val _ = I.validateShapeForDtype (TensorDtype.f64, [num])
    in
      if num = 0 then I.zeros TensorDtype.f64 [0]
      else if num = 1 then I.fromRealVector ([1], RealVector.fromList [start])
      else
        let
          val denom = Real.fromInt (if endpoint then num - 1 else num)
          val diff = stop - start
          val step =
            if Real.isFinite diff then diff / denom
            else stop / denom - start / denom
          val v = RealVector.tabulate (num, fn i =>
            if endpoint andalso i = num - 1 then stop
            else start + Real.fromInt i * step)
        in
          I.fromRealVector ([num], v)
        end
    end

  fun logspace {start : real, stop : real, num : int, base : real, endpoint : bool} : f64 =
    let
      val () =
        if not (Real.isFinite base) then
          TensorError.fail (TensorError.NonFiniteInput, "logspace: non-finite base")
        else ()
      val lin = linspace {start = start, stop = stop, num = num, endpoint = endpoint}
      val v = I.toRealVector lin
      val out = RealVector.tabulate (RealVector.length v, fn i =>
        Math.pow (base, RealVector.sub (v, i)))
    in
      I.fromRealVector ([num], out)
    end

  fun eye (dt : 'a TensorDtype.dtype) {rows : int, cols : int, k : int} : 'a t =
    let
      val () =
        if rows < 0 orelse cols < 0 then
          TensorError.fail (TensorError.InvalidShape, "eye: negative rows or cols")
        else ()
      val oneVal =
        case D.oneOf dt of
          SOME v => v
        | NONE =>
            TensorError.fail (TensorError.UnsupportedDtype,
              "eye: dtype " ^ D.name dt ^ " has no identity element")
      val m = I.mutZeros dt [rows, cols]
      val () =
        if rows > 0 andalso cols > 0 then
          let
            val kInf = IntInf.fromInt k
            val rInf = IntInf.fromInt rows
            val cInf = IntInf.fromInt cols
            val iStartInf = IntInf.max (IntInf.fromInt 0, IntInf.~ kInf)
            val iEndInf = IntInf.min (rInf, IntInf.- (cInf, kInf))
          in
            if IntInf.< (iStartInf, iEndInf) then
              let
                val iStart = IntInf.toInt iStartInf
                val iEnd = IntInf.toInt iEndInf
                val ms = I.mutStore m
                fun loop i =
                  if i >= iEnd then ()
                  else (D.updateArr dt (ms, i * cols + (i + k), oneVal); loop (i + 1))
              in
                loop iStart
              end
            else ()
          end
        else ()
    in
      I.mutFreeze m
    end

  fun identity (dt : 'a TensorDtype.dtype) (n : int) : 'a t =
    eye dt {rows = n, cols = n, k = 0}

  fun diag (x : 'a t, k : int) : 'a t =
    case I.rank x of
      1 =>
        let
          val n = I.dim (x, 0)
          val szInf = IntInf.+ (IntInf.fromInt n, IntInf.abs (IntInf.fromInt k))
          val sz = checkDimInf ("diag", szInf)
          val dt = I.dtype x
          val m = I.mutZeros dt [sz, sz]
          fun loop i =
            if i >= n then ()
            else
              let
                val (r, c) = if k >= 0 then (i, i + k) else (i - k, i)
              in
                I.mutSet (m, [r, c], I.get (x, [i]));
                loop (i + 1)
              end
          val () = loop 0
        in
          I.mutFreeze m
        end
    | 2 => I.diagonal {offset = k, axis1 = 0, axis2 = 1} x
    | rk =>
        TensorError.fail (TensorError.ShapeMismatch,
          "diag expects 1-D or 2-D tensor, got rank " ^ Int.toString rk)

  fun meshgrid {indexing : order} (xs : 'a t list) : 'a t list =
    let
      val k = List.length xs
    in
      if k = 0 then []
      else
        let
          val () =
            List.app (fn t =>
              if I.rank t <> 1 then
                TensorError.fail (TensorError.ShapeMismatch,
                  "meshgrid: all inputs must be 1-D, got rank " ^ Int.toString (I.rank t))
              else ()) xs
          val lens = List.map (fn t => I.dim (t, 0)) xs
          val outShp =
            case (indexing, lens) of
              (FOrder, l0 :: l1 :: rest) => l1 :: l0 :: rest
            | _ => lens
          val _ = I.validateShape outShp
          fun mkGrid (idx, t) =
            let
              val targetAxis =
                case (indexing, k >= 2) of
                  (FOrder, true) => if idx = 0 then 1 else if idx = 1 then 0 else idx
                | _ => idx
              val shp = List.tabulate (k, fn j => if j = targetAxis then I.dim (t, 0) else 1)
              val reshaped = I.reshape (t, shp)
            in
              I.broadcastTo (reshaped, outShp)
            end
          fun mapIdx (_, []) = []
            | mapIdx (i, t :: ts) = mkGrid (i, t) :: mapIdx (i + 1, ts)
        in
          mapIdx (0, xs)
        end
    end

  (* ---- Random & Neural-Network Initializers ---- *)

  fun randUniform {low : real, high : real} (shp : int list) (g0 : Random.gen) : f64 * Random.gen =
    let
      val () =
        if not (Real.isFinite low andalso Real.isFinite high) then
          TensorError.fail (TensorError.NonFiniteInput, "randUniform: non-finite bounds")
        else if low > high then
          TensorError.fail (TensorError.InvalidShape, "randUniform: low > high")
        else ()
      val n = I.validateShapeForDtype (TensorDtype.f64, shp)
      val arr = RealArray.array (n, 0.0)
      val span = high - low
      val finiteSpan = Real.isFinite span
      fun loop (i, g) =
        if i >= n then g
        else
          let
            val (u, g') = Random.real g
            val v = if finiteSpan then low + span * u else low * (1.0 - u) + high * u
          in
            RealArray.update (arr, i, v);
            loop (i + 1, g')
          end
      val gEnd = loop (0, g0)
    in
      (I.fromRealVector (shp, RealArray.vector arr), gEnd)
    end

  fun randNormal {mean : real, std : real} (shp : int list) (g0 : Random.gen) : f64 * Random.gen =
    let
      val () =
        if not (Real.isFinite mean andalso Real.isFinite std) then
          TensorError.fail (TensorError.NonFiniteInput, "randNormal: non-finite mean or std")
        else if std < 0.0 then
          TensorError.fail (TensorError.InvalidShape, "randNormal: negative std")
        else ()
      val n = I.validateShapeForDtype (TensorDtype.f64, shp)
      val arr = RealArray.array (n, 0.0)
      val minPos = 1.1102230246251565e~16 (* 2^-53 *)
      val twoPi = 2.0 * Math.pi
      fun drawPos g =
        let
          val (u, g') = Random.real g
        in
          if u > 0.0 then (u, g') else (minPos, g')
        end
      fun loop (i, g) =
        if i >= n then g
        else
          let
            val (u1, g1) = drawPos g
            val (u2, g2) = Random.real g1
            val r = Math.sqrt (~2.0 * Math.ln u1)
            val theta = twoPi * u2
            val z0 = mean + std * (r * Math.cos theta)
            val () = RealArray.update (arr, i, z0)
          in
            if i + 1 < n then
              let
                val z1 = mean + std * (r * Math.sin theta)
              in
                RealArray.update (arr, i + 1, z1);
                loop (i + 2, g2)
              end
            else g2
          end
      val gEnd = loop (0, g0)
    in
      (I.fromRealVector (shp, RealArray.vector arr), gEnd)
    end

  fun randInt {low : int, high : int} (shp : int list) (g0 : Random.gen) : i64 * Random.gen =
    let
      val () =
        if high <= low then
          TensorError.fail (TensorError.InvalidShape, "randInt: requires low < high")
        else ()
      val n = I.validateShape shp
      val spanInf = IntInf.- (IntInf.fromInt high, IntInf.fromInt low)
      val spanW = Word64.fromLargeInt spanInf
      val lowInf = IntInf.fromInt low
      val m = I.mutZeros TensorDtype.i64 shp
      val st = I.mutStore m
      fun loop (i, g) =
        if i >= n then g
        else
          let
            val (w, g') = Random.below spanW g
            val v = Int64.fromLarge (IntInf.+ (lowInf, Word64.toLargeInt w))
          in
            D.updateArr TensorDtype.i64 (st, i, v);
            loop (i + 1, g')
          end
      val gEnd = loop (0, g0)
    in
      (I.mutFreeze m, gEnd)
    end

  fun randPerm (n : int) (g0 : Random.gen) : i64 * Random.gen =
    let
      val () =
        if n < 0 then
          TensorError.fail (TensorError.InvalidShape, "randPerm: negative n")
        else ()
      val _ = I.validateShape [n]
      val arr = Array.tabulate (n, Int64.fromInt)
      fun shuffle (i, g) =
        if i <= 0 then g
        else
          let
            val (w, g') = Random.below (Word64.fromInt (i + 1)) g
            val j = Word64.toInt w
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            shuffle (i - 1, g')
          end
      val gEnd = shuffle (n - 1, g0)
    in
      (I.fromVector TensorDtype.i64 ([n], Array.vector arr), gEnd)
    end

  fun randChoice {n : int, k : int, replace : bool, weights : f64 option} (g0 : Random.gen) : i64 * Random.gen =
    let
      val () =
        if n < 0 orelse k < 0 then
          TensorError.fail (TensorError.InvalidShape, "randChoice: negative n or k")
        else if not replace andalso k > n then
          TensorError.fail (TensorError.InvalidShape, "randChoice: k exceeds n without replacement")
        else if n = 0 andalso k > 0 then
          TensorError.fail (TensorError.InvalidShape, "randChoice: cannot draw k > 0 from empty population")
        else ()
      val _ = I.validateShape [k]
    in
      case weights of
        NONE =>
          if k = 0 then (I.zeros TensorDtype.i64 [0], g0)
          else if replace then
            let
              val nw = Word64.fromInt n
              val arr = Array.array (k, Int64.fromInt 0)
              fun loop (i, g) =
                if i >= k then g
                else
                  let
                    val (w, g') = Random.below nw g
                  in
                    Array.update (arr, i, Int64.fromLarge (Word64.toLargeInt w));
                    loop (i + 1, g')
                  end
              val gEnd = loop (0, g0)
            in
              (I.fromVector TensorDtype.i64 ([k], Array.vector arr), gEnd)
            end
          else if k < n div 4 andalso n > 4096 then
            let
              val seen = IntTable.new (Int.max (16, k * 2))
              val out = Array.array (k, Int64.fromInt 0)
              fun floyd (i, g) =
                if i >= k then g
                else
                  let
                    val j = n - k + i
                    val (w, g') = Random.below (Word64.fromInt (j + 1)) g
                    val t = Word64.toInt w
                    val picked = if IntTable.member (seen, t) then j else t
                  in
                    IntTable.insert (seen, picked, ());
                    Array.update (out, i, Int64.fromInt picked);
                    floyd (i + 1, g')
                  end
              val g1 = floyd (0, g0)
              fun shuffle (i, g) =
                if i <= 0 then g
                else
                  let
                    val (w, g') = Random.below (Word64.fromInt (i + 1)) g
                    val j = Word64.toInt w
                    val tmp = Array.sub (out, i)
                  in
                    Array.update (out, i, Array.sub (out, j));
                    Array.update (out, j, tmp);
                    shuffle (i - 1, g')
                  end
              val gEnd = shuffle (k - 1, g1)
            in
              (I.fromVector TensorDtype.i64 ([k], Array.vector out), gEnd)
            end
          else
            let
              val arr = Array.tabulate (n, Int64.fromInt)
              fun loop (i, g) =
                if i >= k then g
                else
                  let
                    val (w, g') = Random.below (Word64.fromInt (n - i)) g
                    val j = i + Word64.toInt w
                    val tmp = Array.sub (arr, i)
                  in
                    Array.update (arr, i, Array.sub (arr, j));
                    Array.update (arr, j, tmp);
                    loop (i + 1, g')
                  end
              val gEnd = loop (0, g0)
            in
              (I.fromVector TensorDtype.i64 ([k], Vector.tabulate (k, fn i => Array.sub (arr, i))), gEnd)
            end
      | SOME w =>
          let
            val () =
              if I.shape w <> [n] then
                TensorError.fail (TensorError.ShapeMismatch,
                  "randChoice: weights must have shape [" ^ Int.toString n ^ "]")
              else ()
            val wVec = I.toRealVector w
            fun scanWeights (i, posCnt, lastPos, maxW) =
              if i >= n then (posCnt, lastPos, maxW)
              else
                let
                  val wi = RealVector.sub (wVec, i)
                in
                  if not (Real.isFinite wi) then
                    TensorError.fail (TensorError.NonFiniteInput, "randChoice: non-finite weight")
                  else if wi < 0.0 then
                    TensorError.fail (TensorError.InvalidShape, "randChoice: negative weight")
                  else if wi > 0.0 then
                    scanWeights (i + 1, posCnt + 1, i, Real.max (maxW, wi))
                  else
                    scanWeights (i + 1, posCnt, lastPos, maxW)
                end
            val (posCnt, lastPos, maxW) = scanWeights (0, 0, ~1, 0.0)
            val () =
              if n > 0 andalso posCnt = 0 then
                TensorError.fail (TensorError.InvalidShape, "randChoice: weights must have positive sum")
              else if not replace andalso posCnt < k then
                TensorError.fail (TensorError.InvalidShape,
                  "randChoice: fewer positive weights than k without replacement")
              else ()
          in
            if k = 0 then (I.zeros TensorDtype.i64 [0], g0)
            else if replace then
              let
                val cdf = RealArray.array (n, 0.0)
                fun buildCdf (i, acc) =
                  if i >= n then acc
                  else
                    let
                      val wi = RealVector.sub (wVec, i) / maxW
                      val acc' = acc + wi
                    in
                      RealArray.update (cdf, i, acc');
                      buildCdf (i + 1, acc')
                    end
                val total = buildCdf (0, 0.0)
                val out = Array.array (k, Int64.fromInt 0)
                fun bsearch (target, lo, hi) =
                  if lo >= hi then lo
                  else
                    let
                      val mid = lo + Int.div (hi - lo, 2)
                    in
                      if RealArray.sub (cdf, mid) > target then bsearch (target, lo, mid)
                      else bsearch (target, mid + 1, hi)
                    end
                fun drawLoop (i, g) =
                  if i >= k then g
                  else
                    let
                      val (u, g') = Random.real g
                      val idx0 = bsearch (u * total, 0, n)
                      val idx =
                        if idx0 >= n orelse RealVector.sub (wVec, idx0) <= 0.0 then lastPos
                        else idx0
                    in
                      Array.update (out, i, Int64.fromInt idx);
                      drawLoop (i + 1, g')
                    end
                val gEnd = drawLoop (0, g0)
              in
                (I.fromVector TensorDtype.i64 ([k], Array.vector out), gEnd)
              end
            else
              let
                val keys = Array.array (posCnt, (0.0, 0))
                fun fillKeys (i, p, g) =
                  if i >= n then g
                  else
                    let
                      val wi = RealVector.sub (wVec, i)
                    in
                      if wi <= 0.0 then fillKeys (i + 1, p, g)
                      else
                        let
                          val (u, g') = Random.real g
                          val uPos = Real.max (u, 1.0e~300)
                          val negLnU = Real.max (~ (Math.ln uPos), 1.0e~300)
                          val key = Math.ln negLnU - Math.ln wi
                        in
                          Array.update (keys, p, (key, i));
                          fillKeys (i + 1, p + 1, g')
                        end
                    end
                val gEnd = fillKeys (0, 0, g0)
                val () =
                  ArraySort.sort (fn ((k1, i1), (k2, i2)) =>
                    case Real.compare (k1, k2) of
                      EQUAL => Int.compare (i1, i2)
                    | ord => ord) keys
                val resVec = Vector.tabulate (k, fn i => Int64.fromInt (#2 (Array.sub (keys, i))))
              in
                (I.fromVector TensorDtype.i64 ([k], resVec), gEnd)
              end
          end
    end

  fun xavierUniform {fanIn : int, fanOut : int, gain : real} (shp : int list) (g : Random.gen) =
    if fanIn <= 0 orelse fanOut <= 0 then
      TensorError.fail (TensorError.InvalidShape, "xavierUniform: fanIn and fanOut must be positive")
    else
      let
        val limit = gain * Math.sqrt (6.0 / (Real.fromInt fanIn + Real.fromInt fanOut))
      in
        randUniform {low = ~limit, high = limit} shp g
      end

  fun xavierNormal {fanIn : int, fanOut : int, gain : real} (shp : int list) (g : Random.gen) =
    if fanIn <= 0 orelse fanOut <= 0 then
      TensorError.fail (TensorError.InvalidShape, "xavierNormal: fanIn and fanOut must be positive")
    else
      let
        val s = gain * Math.sqrt (2.0 / (Real.fromInt fanIn + Real.fromInt fanOut))
      in
        randNormal {mean = 0.0, std = s} shp g
      end

  fun kaimingUniform {fanIn : int, negativeSlope : real} (shp : int list) (g : Random.gen) =
    if fanIn <= 0 then
      TensorError.fail (TensorError.InvalidShape, "kaimingUniform: fanIn must be positive")
    else if not (Real.isFinite negativeSlope) then
      TensorError.fail (TensorError.NonFiniteInput, "kaimingUniform: non-finite negativeSlope")
    else
      let
        val gain = Math.sqrt (2.0 / (1.0 + negativeSlope * negativeSlope))
        val bound = gain * Math.sqrt (3.0 / Real.fromInt fanIn)
      in
        randUniform {low = ~bound, high = bound} shp g
      end

  fun kaimingNormal {fanIn : int, negativeSlope : real} (shp : int list) (g : Random.gen) =
    if fanIn <= 0 then
      TensorError.fail (TensorError.InvalidShape, "kaimingNormal: fanIn must be positive")
    else if not (Real.isFinite negativeSlope) then
      TensorError.fail (TensorError.NonFiniteInput, "kaimingNormal: non-finite negativeSlope")
    else
      let
        val gain = Math.sqrt (2.0 / (1.0 + negativeSlope * negativeSlope))
        val s = gain / Math.sqrt (Real.fromInt fanIn)
      in
        randNormal {mean = 0.0, std = s} shp g
      end

  val item = I.item
  val get = I.get
  val toList = I.toList
  val toVector = I.toVector

  val reshape = I.reshape
  val flatten = I.flatten
  val ravel = I.ravel
  val transpose = I.transpose
  val transpose2d = I.transpose2d
  val permute = I.permute
  val swapAxes = I.swapAxes
  val moveAxis = I.moveAxis
  val squeeze = I.squeeze
  val unsqueeze = I.unsqueeze
  val broadcastShapes = I.broadcastShapes
  val broadcastTo = I.broadcastTo
  val broadcastArrays = I.broadcastArrays
  val slice = I.slice
  val flip = I.flip
  val diagonal = I.diagonal
  val asStrided = I.asStrided
  val unfold = I.unfold

  (* ---- Structural Composition, Advanced Indexing & Convolution Patching ---- *)

  fun checkSameDtypeList (t0 : 'a t, ts : 'a t list) : unit =
    let
      val id0 = I.dtypeId t0
    in
      List.app (fn t =>
        if I.sameId (id0, I.dtypeId t) then ()
        else TensorError.fail (TensorError.DtypeMismatch,
               "dtype mismatch: " ^ TensorDtype.idName id0 ^ " vs " ^ TensorDtype.idName (I.dtypeId t))) ts
    end

  fun concat {axis : int} (ts : 'a t list) : 'a t =
    case ts of
      [] => TensorError.fail (TensorError.InvalidShape, "concat: empty tensor list")
    | t0 :: rest =>
        let
          val () = checkSameDtypeList (t0, rest)
          val rk = I.rank t0
          val () =
            if rk = 0 then
              TensorError.fail (TensorError.ShapeMismatch, "concat: zero-dimensional arrays cannot be concatenated")
            else ()
          val ax = I.normAxis (rk, axis)
          val shp0 = I.shape t0
          val axSum = ref (IntInf.fromInt (I.dim (t0, ax)))
          val () =
            List.app (fn t =>
              if I.rank t <> rk then
                TensorError.fail (TensorError.ShapeMismatch, "concat: all inputs must have same rank")
              else
                let
                  fun cmpDims (_, [], []) = ()
                    | cmpDims (i, d0 :: ds0, d :: ds) =
                        if i = ax then (axSum := IntInf.+ (!axSum, IntInf.fromInt d); cmpDims (i + 1, ds0, ds))
                        else if d0 <> d then
                          TensorError.fail (TensorError.ShapeMismatch,
                            "concat: non-concat axis " ^ Int.toString i ^ " dimension mismatch")
                        else cmpDims (i + 1, ds0, ds)
                    | cmpDims _ = ()
                in
                  cmpDims (0, shp0, I.shape t)
                end) rest
          val axTotal = checkDimInf ("concat", !axSum)
          val outShp = List.tabulate (rk, fn i => if i = ax then axTotal else List.nth (shp0, i))
          val dt = I.dtype t0
          val _ = I.validateShapeForDtype (dt, outShp)
          val outM = I.mutZeros dt outShp
          val prefixItems = List.tabulate (ax, fn _ => All)
          fun copyAll (_, []) = ()
            | copyAll (off, t :: more) =
                let
                  val d = I.dim (t, ax)
                  val () =
                    if d > 0 andalso I.size t > 0 then
                      let
                        val view = I.mutSliceView (outM, prefixItems @ [Range {start = SOME off, stop = SOME (off + d), step = SOME 1}])
                      in
                        I.mutCopyInto {src = t, dst = view}
                      end
                    else ()
                in
                  copyAll (off + d, more)
                end
          val () = copyAll (0, ts)
        in
          I.mutFreeze outM
        end

  fun stack {axis : int} (ts : 'a t list) : 'a t =
    case ts of
      [] => TensorError.fail (TensorError.InvalidShape, "stack: empty tensor list")
    | t0 :: rest =>
        let
          val () = checkSameDtypeList (t0, rest)
          val shp0 = I.shape t0
          val () =
            List.app (fn t =>
              if I.shape t <> shp0 then
                TensorError.fail (TensorError.ShapeMismatch, "stack: all inputs must have the same shape")
              else ()) rest
          val rk1 = I.rank t0 + 1
          val na = if axis < 0 then rk1 + axis else axis
          val () =
            if na < 0 orelse na > I.rank t0 then
              TensorError.fail (TensorError.InvalidAxis, "stack: axis out of bounds")
            else ()
        in
          concat {axis = na} (List.map (fn t => I.unsqueeze (t, na)) ts)
        end

  fun vstack (ts : 'a t list) : 'a t =
    case ts of
      [] => TensorError.fail (TensorError.InvalidShape, "vstack: empty tensor list")
    | _ =>
        let
          val promoted = List.map (fn t =>
            case I.rank t of
              0 => I.reshape (t, [1, 1])
            | 1 => I.unsqueeze (t, 0)
            | _ => t) ts
        in
          concat {axis = 0} promoted
        end

  fun hstack (ts : 'a t list) : 'a t =
    case ts of
      [] => TensorError.fail (TensorError.InvalidShape, "hstack: empty tensor list")
    | _ =>
        let
          val promoted = List.map (fn t =>
            if I.rank t = 0 then I.unsqueeze (t, 0) else t) ts
        in
          case promoted of
            t0 :: _ =>
              if I.rank t0 = 1 then concat {axis = 0} promoted
              else concat {axis = 1} promoted
          | [] => TensorError.fail (TensorError.InvalidShape, "hstack: empty tensor list")
        end

  fun split {axis : int, sizes : int list} (x : 'a t) : 'a t list =
    let
      val rk = I.rank x
      val ax = I.normAxis (rk, axis)
      val d = I.dim (x, ax)
      val total = List.foldl (fn (s, acc) =>
        if s < 0 then TensorError.fail (TensorError.InvalidShape, "split: negative size")
        else IntInf.+ (acc, IntInf.fromInt s)) (IntInf.fromInt 0) sizes
      val () =
        if total <> IntInf.fromInt d then
          TensorError.fail (TensorError.ShapeMismatch,
            "split: sizes sum to " ^ IntInf.toString total ^ ", expected " ^ Int.toString d)
        else ()
      val prefix = List.tabulate (ax, fn _ => All)
      fun go (_, []) = []
        | go (off, sz :: more) =
            let
              val s = I.slice (x, prefix @ [Range {start = SOME off, stop = SOME (off + sz), step = SOME 1}])
            in
              s :: go (off + sz, more)
            end
    in
      go (0, sizes)
    end

  fun chunk {axis : int, chunks : int} (x : 'a t) : 'a t list =
    let
      val () =
        if chunks <= 0 then
          TensorError.fail (TensorError.InvalidShape, "chunk: chunks must be positive")
        else ()
      val ax = I.normAxis (I.rank x, axis)
      val d = I.dim (x, ax)
    in
      if d = 0 then []
      else
        let
          val cSize = 1 + (d - 1) div chunks
          fun buildSizes rem =
            if rem <= 0 then []
            else if rem <= cSize then [rem]
            else cSize :: buildSizes (rem - cSize)
        in
          split {axis = ax, sizes = buildSizes d} x
        end
    end

  fun tile (x : 'a t, reps : int list) : 'a t =
    let
      val () =
        List.app (fn r =>
          if r < 0 then TensorError.fail (TensorError.InvalidShape, "tile: negative repetition")
          else ()) reps
      val rx = I.rank x
      val rr = List.length reps
      val r = Int.max (rx, rr)
      val shp = List.tabulate (r - rx, fn _ => 1) @ I.shape x
      val rps = List.tabulate (r - rr, fn _ => 1) @ reps
      val outShp =
        ListPair.map (fn (d, rp) => checkDimInf ("tile", IntInf.* (IntInf.fromInt d, IntInf.fromInt rp))) (shp, rps)
      val dt = I.dtype x
      val outSize = I.validateShapeForDtype (dt, outShp)
    in
      if outSize = 0 then I.zeros dt outShp
      else if r = 0 then I.copy x
      else
        let
          val xR = I.reshape (x, shp)
          val xShpV = Vector.fromList shp
          val xStrV = Vector.fromList (I.strides xR)
          val xOff = I.offset xR
          val st = I.store xR
          val m = I.mutZeros dt outShp
          val ms = I.mutStore m
          val outShpV = Vector.fromList outShp
          val coords = Array.array (r, 0)
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (outShpV, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun loop i =
            if i >= outSize then ()
            else
              let
                fun srcIdx (k, acc) =
                  if k >= r then acc
                  else
                    let
                      val c = Array.sub (coords, k) mod Vector.sub (xShpV, k)
                    in
                      srcIdx (k + 1, acc + c * Vector.sub (xStrV, k))
                    end
              in
                D.updateArr dt (ms, i, D.subVec dt (st, srcIdx (0, xOff)));
                bump (r - 1);
                loop (i + 1)
              end
          val () = loop 0
        in
          I.mutFreeze m
        end
    end

  fun repeat {axis : int option, repeats : int} (x : 'a t) : 'a t =
    let
      val () =
        if repeats < 0 then
          TensorError.fail (TensorError.InvalidShape, "repeat: negative repeats")
        else ()
      val dt = I.dtype x
    in
      case axis of
        NONE =>
          let
            val n = I.size x
            val outDim = checkDimInf ("repeat", IntInf.* (IntInf.fromInt n, IntInf.fromInt repeats))
            val outLen = I.validateShapeForDtype (dt, [outDim])
          in
            if outLen = 0 then I.zeros dt [0]
            else
              let
                val flat = I.toVector x
                val m = I.mutZeros dt [outLen]
                val ms = I.mutStore m
                fun loop i =
                  if i >= n then ()
                  else
                    let
                      val v = Vector.sub (flat, i)
                      val base = i * repeats
                      fun rep j =
                        if j >= repeats then ()
                        else (D.updateArr dt (ms, base + j, v); rep (j + 1))
                    in
                      rep 0;
                      loop (i + 1)
                    end
                val () = loop 0
              in
                I.mutFreeze m
              end
          end
      | SOME ax0 =>
          let
            val rk = I.rank x
            val ax = I.normAxis (rk, ax0)
            val d = I.dim (x, ax)
            val newD = checkDimInf ("repeat", IntInf.* (IntInf.fromInt d, IntInf.fromInt repeats))
            val outShp = List.tabulate (rk, fn i => if i = ax then newD else I.dim (x, i))
            val outSize = I.validateShapeForDtype (dt, outShp)
          in
            if outSize = 0 then I.zeros dt outShp
            else
              let
                val xShpV = Vector.fromList (I.shape x)
                val xStrV = Vector.fromList (I.strides x)
                val xOff = I.offset x
                val st = I.store x
                val m = I.mutZeros dt outShp
                val ms = I.mutStore m
                val outShpV = Vector.fromList outShp
                val coords = Array.array (rk, 0)
                fun bump k =
                  if k < 0 then ()
                  else
                    let val next = Array.sub (coords, k) + 1
                    in
                      if next < Vector.sub (outShpV, k) then Array.update (coords, k, next)
                      else (Array.update (coords, k, 0); bump (k - 1))
                    end
                fun loop i =
                  if i >= outSize then ()
                  else
                    let
                      fun srcIdx (k, acc) =
                        if k >= rk then acc
                        else
                          let
                            val c = Array.sub (coords, k)
                            val c' = if k = ax then c div repeats else c
                          in
                            srcIdx (k + 1, acc + c' * Vector.sub (xStrV, k))
                          end
                    in
                      D.updateArr dt (ms, i, D.subVec dt (st, srcIdx (0, xOff)));
                      bump (rk - 1);
                      loop (i + 1)
                    end
                val () = loop 0
              in
                I.mutFreeze m
              end
          end
    end

  fun roll {shifts : int list, axes : int list} (x : 'a t) : 'a t =
    if null axes andalso null shifts then I.copy x
    else if null axes andalso List.length shifts = 1 then
      let
        val shp = I.shape x
        val flat = I.flatten x
        val rolled = roll {shifts = shifts, axes = [0]} flat
      in
        I.reshape (rolled, shp)
      end
    else if List.length shifts <> List.length axes then
      TensorError.fail (TensorError.ShapeMismatch, "roll: shifts and axes must have equal length")
    else
      let
        val rk = I.rank x
        val dt = I.dtype x
        val n = I.size x
        val shpV = Vector.fromList (I.shape x)
        val shArr = Array.array (rk, 0)
        val () =
          ListPair.app (fn (s, a) =>
            let
              val na = I.normAxis (rk, a)
              val d = Vector.sub (shpV, na)
            in
              if d > 0 then
                let
                  val cur = IntInf.fromInt (Array.sub (shArr, na))
                  val next = IntInf.mod (IntInf.+ (cur, IntInf.fromInt s), IntInf.fromInt d)
                in
                  Array.update (shArr, na, IntInf.toInt next)
                end
              else ()
            end) (shifts, axes)
      in
        if n = 0 orelse rk = 0 then I.copy x
        else
          let
            val strV = Vector.fromList (I.strides x)
            val m = I.mutZeros dt (I.shape x)
            val ms = I.mutStore m
            val st = I.store x
            val xOff = I.offset x
            val coords = Array.array (rk, 0)
            fun bump k =
              if k < 0 then ()
              else
                let val next = Array.sub (coords, k) + 1
                in
                  if next < Vector.sub (shpV, k) then Array.update (coords, k, next)
                  else (Array.update (coords, k, 0); bump (k - 1))
                end
            fun loop i =
              if i >= n then ()
              else
                let
                  fun srcIdx (k, acc) =
                    if k >= rk then acc
                    else
                      let
                        val d = Vector.sub (shpV, k)
                        val c = (Array.sub (coords, k) - Array.sub (shArr, k) + d) mod d
                      in
                        srcIdx (k + 1, acc + c * Vector.sub (strV, k))
                      end
                in
                  D.updateArr dt (ms, i, D.subVec dt (st, srcIdx (0, xOff)));
                  bump (rk - 1);
                  loop (i + 1)
                end
            val () = loop 0
          in
            I.mutFreeze m
          end
      end

  datatype pad_mode = PadConst | PadReflect | PadSymmetric | PadEdge | PadWrap

  fun padImpl (mode : pad_mode, fillValOpt : 'a option, widths : (int * int) list) (x : 'a t) : 'a t =
    let
      val rk = I.rank x
      val () =
        if List.length widths <> rk then
          TensorError.fail (TensorError.ShapeMismatch,
            "pad: widths length " ^ Int.toString (List.length widths) ^ " <> rank " ^ Int.toString rk)
        else ()
      val shp = I.shape x
      val outShp =
        ListPair.map (fn ((lo, hi), d) =>
          if lo < 0 orelse hi < 0 then
            TensorError.fail (TensorError.InvalidShape, "pad: negative pad width")
          else
            let
              val () =
                case mode of
                  PadConst => ()
                | _ =>
                    if d = 0 andalso (lo > 0 orelse hi > 0) then
                      TensorError.fail (TensorError.InvalidShape, "pad: cannot pad zero-length axis in non-constant mode")
                    else ()
            in
              checkDimInf ("pad",
                IntInf.+ (IntInf.fromInt lo, IntInf.+ (IntInf.fromInt d, IntInf.fromInt hi)))
            end) (widths, shp)
      val dt = I.dtype x
      val outSize = I.validateShapeForDtype (dt, outShp)
    in
      if outSize = 0 then I.zeros dt outShp
      else if rk = 0 then I.copy x
      else
        let
          val fillVal = case fillValOpt of SOME v => v | NONE => D.zeroOf dt
          val shpV = Vector.fromList shp
          val strV = Vector.fromList (I.strides x)
          val loV = Vector.fromList (List.map #1 widths)
          val outShpV = Vector.fromList outShp
          val m = I.mutZeros dt outShp
          val ms = I.mutStore m
          val st = I.store x
          val xOff = I.offset x
          val coords = Array.array (rk, 0)
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (outShpV, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun mapCoord (d : int, p : int) : int option =
            if p >= 0 andalso p < d then SOME p
            else
              case mode of
                PadConst => NONE
              | PadEdge => SOME (if p < 0 then 0 else d - 1)
              | PadWrap => SOME (Int.mod (p, d))
              | PadReflect =>
                  if d = 1 then SOME 0
                  else
                    let
                      val per = 2 * (d - 1)
                      val q = Int.mod (Int.abs p, per)
                    in
                      SOME (if q >= d then per - q else q)
                    end
              | PadSymmetric =>
                  let
                    val per = 2 * d
                    val q = Int.mod (p, per)
                  in
                    SOME (if q < d then q else per - 1 - q)
                  end
          fun loop i =
            if i >= outSize then ()
            else
              let
                fun srcIdx (k, acc) =
                  if k >= rk then SOME acc
                  else
                    let
                      val p = Array.sub (coords, k) - Vector.sub (loV, k)
                      val d = Vector.sub (shpV, k)
                    in
                      case mapCoord (d, p) of
                        NONE => NONE
                      | SOME idx => srcIdx (k + 1, acc + idx * Vector.sub (strV, k))
                    end
                val v =
                  case srcIdx (0, xOff) of
                    SOME si => D.subVec dt (st, si)
                  | NONE => fillVal
              in
                D.updateArr dt (ms, i, v);
                bump (rk - 1);
                loop (i + 1)
              end
          val () = loop 0
        in
          I.mutFreeze m
        end
    end

  fun padConstant {widths, value} x = padImpl (PadConst, SOME value, widths) x
  fun padReflect {widths} x = padImpl (PadReflect, NONE, widths) x
  fun padSymmetric {widths} x = padImpl (PadSymmetric, NONE, widths) x
  fun padEdge {widths} x = padImpl (PadEdge, NONE, widths) x
  fun padWrap {widths} x = padImpl (PadWrap, NONE, widths) x

  fun triHelper (isUpper : bool, x : 'a t, k : int) : 'a t =
    let
      val rk = I.rank x
      val () =
        if rk < 2 then
          TensorError.fail (TensorError.InvalidShape,
            (if isUpper then "triu" else "tril") ^ " requires rank >= 2")
        else ()
      val dt = I.dtype x
      val shp = I.shape x
      val n = I.size x
    in
      if n = 0 then I.zeros dt shp
      else
        let
          val m = I.mutZeros dt shp
          val ms = I.mutStore m
          val st = I.store x
          val xOff = I.offset x
          val shpV = Vector.fromList shp
          val strV = Vector.fromList (I.strides x)
          val z0 = D.zeroOf dt
          val coords = Array.array (rk, 0)
          fun bump j =
            if j < 0 then ()
            else
              let val next = Array.sub (coords, j) + 1
              in
                if next < Vector.sub (shpV, j) then Array.update (coords, j, next)
                else (Array.update (coords, j, 0); bump (j - 1))
              end
          fun loop i =
            if i >= n then ()
            else
              let
                val row = Array.sub (coords, rk - 2)
                val col = Array.sub (coords, rk - 1)
                val keep = if isUpper then col - row >= k else col - row <= k
                val v =
                  if keep then
                    let
                      fun sIdx (j, acc) =
                        if j >= rk then acc
                        else sIdx (j + 1, acc + Array.sub (coords, j) * Vector.sub (strV, j))
                    in
                      D.subVec dt (st, sIdx (0, xOff))
                    end
                  else z0
              in
                D.updateArr dt (ms, i, v);
                bump (rk - 1);
                loop (i + 1)
              end
          val () = loop 0
        in
          I.mutFreeze m
        end
    end

  fun triu (x, k) = triHelper (true, x, k)
  fun tril (x, k) = triHelper (false, x, k)

  fun i64ToIntIdx (idx64 : Int64.int, bound : int) : int =
    let
      val inf = Int64.toLarge idx64
      val bInf = IntInf.fromInt bound
      val norm = if IntInf.< (inf, IntInf.fromInt 0) then IntInf.+ (inf, bInf) else inf
    in
      if IntInf.< (norm, IntInf.fromInt 0) orelse IntInf.>= (norm, bInf) then
        TensorError.fail (TensorError.OutOfBounds,
          "index " ^ IntInf.toString inf ^ " out of bounds for size " ^ Int.toString bound)
      else IntInf.toInt norm
    end

  fun take {axis = NONE} (x : 'a t, indices : i64) : 'a t =
        let
          val xVec = I.toVector x
          val nx = Vector.length xVec
          val dt = I.dtype x
          val outShp = I.shape indices
          val outSize = I.size indices
        in
          if outSize = 0 then I.zeros dt outShp
          else
            let
              val idxVec = I.toVector indices
              val m = I.mutZeros dt outShp
              val ms = I.mutStore m
              fun loop i =
                if i >= outSize then ()
                else
                  let
                    val idx = i64ToIntIdx (Vector.sub (idxVec, i), nx)
                  in
                    D.updateArr dt (ms, i, Vector.sub (xVec, idx));
                    loop (i + 1)
                  end
              val () = loop 0
            in
              I.mutFreeze m
            end
        end
    | take {axis = SOME ax0} (x : 'a t, indices : i64) : 'a t =
        let
          val rkX = I.rank x
          val ax = I.normAxis (rkX, ax0)
          val dAx = I.dim (x, ax)
          val xShp = I.shape x
          val xStrV = Vector.fromList (I.strides x)
          val xOff = I.offset x
          val idxShp = I.shape indices
          val rkIdx = I.rank indices
          val preShp = List.take (xShp, ax)
          val postShp = List.drop (xShp, ax + 1)
          val outShp = preShp @ idxShp @ postShp
          val dt = I.dtype x
          val outSize = I.validateShapeForDtype (dt, outShp)
          val idxVec = I.toVector indices
          val idxSize = Vector.length idxVec
          val idxNorm = Vector.tabulate (idxSize, fn i => i64ToIntIdx (Vector.sub (idxVec, i), dAx))
        in
          if outSize = 0 then I.zeros dt outShp
          else
            let
              val preLen = List.foldl op * 1 preShp
              val postLen = List.foldl op * 1 postShp
              val m = I.mutZeros dt outShp
              val ms = I.mutStore m
              val st = I.store x
              val preShpV = Vector.fromList preShp
              val postShpV = Vector.fromList postShp
              val preCoords = Array.array (ax, 0)
              val postCoords = Array.array (List.length postShp, 0)
              fun bumpArr (arr, shpV, k) =
                if k < 0 then ()
                else
                  let val next = Array.sub (arr, k) + 1
                  in
                    if next < Vector.sub (shpV, k) then Array.update (arr, k, next)
                    else (Array.update (arr, k, 0); bumpArr (arr, shpV, k - 1))
                  end
              fun preBase () =
                let
                  fun go (k, acc) =
                    if k >= ax then acc
                    else go (k + 1, acc + Array.sub (preCoords, k) * Vector.sub (xStrV, k))
                in
                  go (0, xOff)
                end
              fun postOff () =
                let
                  val pLen = List.length postShp
                  fun go (k, acc) =
                    if k >= pLen then acc
                    else go (k + 1, acc + Array.sub (postCoords, k) * Vector.sub (xStrV, ax + 1 + k))
                in
                  go (0, 0)
                end
              val axStride = Vector.sub (xStrV, ax)
              val outAt = ref 0
              fun loopPre p =
                if p >= preLen then ()
                else
                  let
                    val pBase = preBase ()
                    fun loopIdx j =
                      if j >= idxSize then ()
                      else
                        let
                          val ijBase = pBase + Vector.sub (idxNorm, j) * axStride
                          fun loopPost q =
                            if q >= postLen then ()
                            else
                              let
                                val si = ijBase + postOff ()
                                val di = !outAt
                              in
                                outAt := di + 1;
                                D.updateArr dt (ms, di, D.subVec dt (st, si));
                                bumpArr (postCoords, postShpV, List.length postShp - 1);
                                loopPost (q + 1)
                              end
                        in
                          loopPost 0;
                          loopIdx (j + 1)
                        end
                  in
                    loopIdx 0;
                    bumpArr (preCoords, preShpV, ax - 1);
                    loopPre (p + 1)
                  end
              val () = loopPre 0
            in
              I.mutFreeze m
            end
        end

  fun indexSelect {axis : int} (x : 'a t, indices : int vector) : 'a t =
    let
      val i64Vec = Vector.tabulate (Vector.length indices, fn i => Int64.fromInt (Vector.sub (indices, i)))
      val idxTensor = I.fromVector TensorDtype.i64 ([Vector.length indices], i64Vec)
    in
      take {axis = SOME axis} (x, idxTensor)
    end

  fun gatherImpl (broadcastNonAxis : bool) {axis : int} (x : 'a t, indices : i64) : 'a t =
    let
      val rk = I.rank x
      val () =
        if rk <> I.rank indices then
          TensorError.fail (TensorError.ShapeMismatch,
            "gather/takeAlongAxis: rank mismatch (" ^ Int.toString rk ^ " vs "
            ^ Int.toString (I.rank indices) ^ ")")
        else ()
      val () =
        if rk = 0 then
          TensorError.fail (TensorError.ShapeMismatch, "gather/takeAlongAxis requires rank >= 1")
        else ()
      val ax = I.normAxis (rk, axis)
      val xShp = I.shape x
      val idxShp = I.shape indices
      val (effX, effIdx, outShp) =
        if broadcastNonAxis then
          let
            val bxShp =
              ListPair.map (fn ((i, dx), di) =>
                if i = ax then dx
                else if dx = di then dx
                else if dx = 1 then di
                else if di = 1 then dx
                else TensorError.fail (TensorError.BroadcastError,
                       "takeAlongAxis: non-axis dims incompatible"))
                (ListPair.zip (List.tabulate (rk, fn i => i), xShp), idxShp)
            val biShp =
              ListPair.map (fn ((i, _), d) => if i = ax then List.nth (idxShp, ax) else d)
                (ListPair.zip (List.tabulate (rk, fn i => i), xShp), bxShp)
          in
            (I.broadcastTo (x, bxShp), I.broadcastTo (indices, biShp), biShp)
          end
        else
          let
            val () =
              ListPair.app (fn ((i, dx), di) =>
                if i <> ax andalso di > dx then
                  TensorError.fail (TensorError.ShapeMismatch,
                    "gather: index dim " ^ Int.toString di ^ " exceeds source dim " ^ Int.toString dx)
                else ()) (ListPair.zip (List.tabulate (rk, fn i => i), xShp), idxShp)
          in
            (x, indices, idxShp)
          end
      val outSize = I.validateShape outShp
      val dt = I.dtype x
    in
      if outSize = 0 then I.zeros dt outShp
      else
        let
          val dAx = I.dim (effX, ax)
          val xStrV = Vector.fromList (I.strides effX)
          val xOff = I.offset effX
          val stX = I.store effX
          val idxStrV = Vector.fromList (I.strides effIdx)
          val idxOff = I.offset effIdx
          val stIdx = I.store effIdx
          val outShpV = Vector.fromList outShp
          val m = I.mutZeros dt outShp
          val ms = I.mutStore m
          val coords = Array.array (rk, 0)
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (outShpV, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun loop i =
            if i >= outSize then ()
            else
              let
                fun getIdxPos (k, acc) =
                  if k >= rk then acc
                  else getIdxPos (k + 1, acc + Array.sub (coords, k) * Vector.sub (idxStrV, k))
                val rawIdx = D.subVec TensorDtype.i64 (stIdx, getIdxPos (0, idxOff))
                val normIdx = i64ToIntIdx (rawIdx, dAx)
                fun getXPos (k, acc) =
                  if k >= rk then acc
                  else
                    let val c = if k = ax then normIdx else Array.sub (coords, k)
                    in getXPos (k + 1, acc + c * Vector.sub (xStrV, k)) end
              in
                D.updateArr dt (ms, i, D.subVec dt (stX, getXPos (0, xOff)));
                bump (rk - 1);
                loop (i + 1)
              end
          val () = loop 0
        in
          I.mutFreeze m
        end
    end

  fun gather {axis} pair = gatherImpl false {axis = axis} pair
  fun takeAlongAxis {axis} pair = gatherImpl true {axis = axis} pair

  fun scatterImpl (addMode : bool) {axis : int}
                  {dst : 'a t, index : i64, src : 'a t} : 'a t =
    let
      val dt = I.dtype dst
      val () =
        if not (I.sameId (I.dtypeId dst, I.dtypeId src)) then
          TensorError.fail (TensorError.DtypeMismatch, "scatter: dst and src dtypes differ")
        else ()
      val rk = I.rank dst
      val () =
        if rk = 0 then
          TensorError.fail (TensorError.ShapeMismatch, "scatter requires rank >= 1")
        else if rk <> I.rank index orelse rk <> I.rank src then
          TensorError.fail (TensorError.ShapeMismatch, "scatter: dst, index, and src must have equal rank")
        else ()
      val ax = I.normAxis (rk, axis)
      val dstShp = I.shape dst
      val idxShp = I.shape index
      val srcB = I.broadcastTo (src, idxShp)
      val () =
        ListPair.app (fn ((i, dd), di) =>
          if i <> ax andalso di > dd then
            TensorError.fail (TensorError.ShapeMismatch, "scatter: index shape exceeds dst shape")
          else ()) (ListPair.zip (List.tabulate (rk, fn i => i), dstShp), idxShp)
      val addOp =
        if addMode then
          case D.ringOps dt of
            SOME r => #add r
          | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                      "scatterAdd: dtype " ^ D.name dt ^ " does not support addition")
        else fn (_, v) => v
      val outM = I.mutThaw dst
      val nIdx = I.size index
    in
      if nIdx = 0 then I.mutFreeze outM
      else
        let
          val dAx = I.dim (dst, ax)
          val idxShpV = Vector.fromList idxShp
          val idxStrV = Vector.fromList (I.strides index)
          val idxOff = I.offset index
          val stIdx = I.store index
          val srcStrV = Vector.fromList (I.strides srcB)
          val srcOff = I.offset srcB
          val stSrc = I.store srcB
          val dstStrV = Vector.fromList (I.mutStrides outM)
          val ms = I.mutStore outM
          val coords = Array.array (rk, 0)
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (idxShpV, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun loop i =
            if i >= nIdx then ()
            else
              let
                fun pos (k, strV, off, acc) =
                  if k >= rk then acc
                  else pos (k + 1, strV, off, acc + Array.sub (coords, k) * Vector.sub (strV, k))
                val idxVal = i64ToIntIdx (D.subVec TensorDtype.i64 (stIdx, pos (0, idxStrV, idxOff, idxOff)), dAx)
                val sVal = D.subVec dt (stSrc, pos (0, srcStrV, srcOff, srcOff))
                fun dstPos (k, acc) =
                  if k >= rk then acc
                  else
                    let val c = if k = ax then idxVal else Array.sub (coords, k)
                    in dstPos (k + 1, acc + c * Vector.sub (dstStrV, k)) end
                val dp = dstPos (0, 0)
                val newVal = if addMode then addOp (D.subArr dt (ms, dp), sVal) else sVal
              in
                D.updateArr dt (ms, dp, newVal);
                bump (rk - 1);
                loop (i + 1)
              end
          val () = loop 0
        in
          I.mutFreeze outM
        end
    end

  fun scatter {axis} args = scatterImpl false {axis = axis} args
  fun scatterAdd {axis} args = scatterImpl true {axis = axis} args

  fun booleanMask (x : 'a t, m : mask) : 'a t =
    let
      val rx = I.rank x
      val rm = I.rank m
      val () =
        if rm > rx then
          TensorError.fail (TensorError.ShapeMismatch,
            "booleanMask: mask rank " ^ Int.toString rm ^ " > tensor rank " ^ Int.toString rx)
        else ()
      val xShp = I.shape x
      val mShp = I.shape m
      val () =
        if List.take (xShp, rm) <> mShp then
          TensorError.fail (TensorError.ShapeMismatch,
            "booleanMask: mask shape does not match tensor leading dimensions")
        else ()
      val tailShp = List.drop (xShp, rm)
      val tailLen = List.foldl op * 1 tailShp
      val mVec = I.toVector m
      val nMask = Vector.length mVec
      val nTrue = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 mVec
      val outShp = nTrue :: tailShp
      val _ = I.validateShape outShp
      val dt = I.dtype x
    in
      if nTrue = 0 orelse tailLen = 0 then I.zeros dt outShp
      else
        let
          val xVec = I.toVector x
          val outM = I.mutZeros dt outShp
          val ms = I.mutStore outM
          fun loop (mi, outAt) =
            if mi >= nMask then ()
            else if Vector.sub (mVec, mi) then
              let
                val xBase = mi * tailLen
                val oBase = outAt * tailLen
                fun cp j =
                  if j >= tailLen then ()
                  else (D.updateArr dt (ms, oBase + j, Vector.sub (xVec, xBase + j)); cp (j + 1))
              in
                cp 0;
                loop (mi + 1, outAt + 1)
              end
            else loop (mi + 1, outAt)
          val () = loop (0, 0)
        in
          I.mutFreeze outM
        end
    end

  fun where' (cond : mask, x : 'a t, y : 'a t) : 'a t =
    let
      val () =
        if not (I.sameId (I.dtypeId x, I.dtypeId y)) then
          TensorError.fail (TensorError.DtypeMismatch, "where': x and y must have identical dtype")
        else ()
      val outShp = I.broadcastShapes (I.shape cond, I.broadcastShapes (I.shape x, I.shape y))
      val dt = I.dtype x
      val n = I.validateShapeForDtype (dt, outShp)
      val bc = I.broadcastTo (cond, outShp)
      val bx = I.broadcastTo (x, outShp)
      val by = I.broadcastTo (y, outShp)
    in
      if n = 0 then I.zeros dt outShp
      else
        let
          val outM = I.mutZeros dt outShp
          val ms = I.mutStore outM
          val sc = I.store bc
          val sx = I.store bx
          val sy = I.store by
          val outStr = I.cStrides outShp
          val () =
            case (D.id dt, sc, sx, sy, ms) of
              (D.F64, D.SBytes vc, D.SReal64 vx, D.SReal64 vy, D.MReal64 mo) =>
                I.forEach4 (outShp, I.strides bc, I.offset bc, I.strides bx, I.offset bx,
                            I.strides by, I.offset by, outStr, 0,
                  fn (ic, ix, iy, io) =>
                    RealArray.update (mo, io,
                      if Word8Vector.sub (vc, ic) <> 0w0 then RealVector.sub (vx, ix)
                      else RealVector.sub (vy, iy)))
            | _ =>
                I.forEach4 (outShp, I.strides bc, I.offset bc, I.strides bx, I.offset bx,
                            I.strides by, I.offset by, outStr, 0,
                  fn (ic, ix, iy, io) =>
                    D.updateArr dt (ms, io,
                      if D.subVec TensorDtype.bool (sc, ic) then D.subVec dt (sx, ix)
                      else D.subVec dt (sy, iy)))
        in
          I.mutFreeze outM
        end
    end

  fun isNonZeroAt (dt : 'a TensorDtype.dtype, st : D.vec_store, i : int) : bool =
    let
      val v = D.subVec dt (st, i)
    in
      case D.toBoolOpt dt of
        SOME f => f v
      | NONE =>
          case D.ringOps dt of
            SOME r => not (#eq r (v, #zero r))
          | NONE =>
              case D.ordOps dt of
                SOME oop => not (#eq oop (v, D.zeroOf dt))
              | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                          "nonzero: dtype " ^ D.name dt ^ " has no zero comparison")
    end

  fun argwhere (x : 'a t) : i64 =
    let
      val rk = I.rank x
      val dt = I.dtype x
      val n = I.size x
      val shp = I.shape x
    in
      if n = 0 then I.zeros TensorDtype.i64 [0, rk]
      else if rk = 0 then
        if isNonZeroAt (dt, I.store x, I.offset x) then I.zeros TensorDtype.i64 [1, 0]
        else I.zeros TensorDtype.i64 [0, 0]
      else
        let
          val st = I.store x
          val shpV = Vector.fromList shp
          val strV = Vector.fromList (I.strides x)
          val xOff = I.offset x
          val coords = Array.array (rk, 0)
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (shpV, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          val acc = ref ([] : Int64.int list)
          val cnt = ref 0
          fun loop i =
            if i >= n then ()
            else
              let
                fun pos (k, p) =
                  if k >= rk then p
                  else pos (k + 1, p + Array.sub (coords, k) * Vector.sub (strV, k))
                val () =
                  if isNonZeroAt (dt, st, pos (0, xOff)) then
                    (cnt := !cnt + 1;
                     let
                       fun push k =
                         if k >= rk then ()
                         else (acc := Int64.fromInt (Array.sub (coords, k)) :: !acc; push (k + 1))
                     in
                       push 0
                     end)
                  else ()
              in
                bump (rk - 1);
                loop (i + 1)
              end
          val () = loop 0
          (* Because we prepended coordinates 0..rk-1 per row, reversing gives row-major forward order *)
          val flat = List.rev (!acc)
        in
          I.fromList TensorDtype.i64 ([!cnt, rk], flat)
        end
    end

  fun nonzero (x : 'a t) : i64 list =
    let
      val rk = I.rank x
      val aw = argwhere x
      val nnz = I.dim (aw, 0)
    in
      if rk = 0 then [I.zeros TensorDtype.i64 [nnz]]
      else
        List.tabulate (rk, fn ax =>
          I.contiguous (I.slice (aw, [All, Idx ax])))
    end

  fun validateConvParams (kh, kw, sh, sw, ph, pw, dh, dw) : unit =
    if kh <= 0 orelse kw <= 0 then
      TensorError.fail (TensorError.InvalidShape, "im2col/col2im: kernel dimensions must be positive")
    else if sh <= 0 orelse sw <= 0 then
      TensorError.fail (TensorError.InvalidStride, "im2col/col2im: strides must be positive")
    else if ph < 0 orelse pw < 0 then
      TensorError.fail (TensorError.InvalidShape, "im2col/col2im: padding must be non-negative")
    else if dh <= 0 orelse dw <= 0 then
      TensorError.fail (TensorError.InvalidStride, "im2col/col2im: dilations must be positive")
    else ()

  fun validateConvParams1d (k, s, p, d) : unit =
    if k <= 0 then
      TensorError.fail (TensorError.InvalidShape, "im2col1d/col2im1d: kernel must be positive")
    else if s <= 0 then
      TensorError.fail (TensorError.InvalidStride, "im2col1d/col2im1d: stride must be positive")
    else if p < 0 then
      TensorError.fail (TensorError.InvalidShape, "im2col1d/col2im1d: padding must be non-negative")
    else if d <= 0 then
      TensorError.fail (TensorError.InvalidStride, "im2col1d/col2im1d: dilation must be positive")
    else ()

  fun validateConvParams3d (kd, kh, kw, sd, sh, sw, pd, ph, pw, dd, dh, dw) : unit =
    if kd <= 0 orelse kh <= 0 orelse kw <= 0 then
      TensorError.fail (TensorError.InvalidShape, "im2col3d/col2im3d: kernel dimensions must be positive")
    else if sd <= 0 orelse sh <= 0 orelse sw <= 0 then
      TensorError.fail (TensorError.InvalidStride, "im2col3d/col2im3d: strides must be positive")
    else if pd < 0 orelse ph < 0 orelse pw < 0 then
      TensorError.fail (TensorError.InvalidShape, "im2col3d/col2im3d: padding must be non-negative")
    else if dd <= 0 orelse dh <= 0 orelse dw <= 0 then
      TensorError.fail (TensorError.InvalidStride, "im2col3d/col2im3d: dilations must be positive")
    else ()

  fun convOutDim (opName : string, inLen : int, k : int, s : int, p : int, d : int) : int =
    let
      val effK = IntInf.+ (IntInf.* (IntInf.fromInt d, IntInf.fromInt (k - 1)), IntInf.fromInt 1)
      val num = IntInf.- (IntInf.+ (IntInf.fromInt inLen, IntInf.* (IntInf.fromInt 2, IntInf.fromInt p)), effK)
    in
      if IntInf.< (num, IntInf.fromInt 0) then
        TensorError.fail (TensorError.InvalidShape, opName ^ ": effective kernel exceeds padded input size")
      else
        checkDimInf (opName, IntInf.+ (IntInf.div (num, IntInf.fromInt s), IntInf.fromInt 1))
    end

  fun im2col1d {kernel = k, stride = s, padding = p, dilation = d} (x : 'a t) : 'a t =
    let
      val () = validateConvParams1d (k, s, p, d)
      val rk = I.rank x
      val was2d = rk = 2
      val x3 =
        if rk = 3 then x
        else if was2d then I.unsqueeze (x, 0)
        else TensorError.fail (TensorError.ShapeMismatch,
               "im2col1d expects 2-D [C,L] or 3-D [N,C,L], got rank " ^ Int.toString rk)
      val (n, c, l) =
        case I.shape x3 of
          [n', c', l'] => (n', c', l')
        | _ => (0, 0, 0)
      val lOut = convOutDim ("im2col1d", l, k, s, p, d)
      val cCol = checkDimInf ("im2col1d", IntInf.* (IntInf.fromInt c, IntInf.fromInt k))
      val outShp3 = [n, cCol, lOut]
      val dt = I.dtype x
      val outSize = I.validateShapeForDtype (dt, outShp3)
      val x3c = I.contiguous x3
      val st = I.store x3c
      val xOff = I.offset x3c
      val cl = c * l
      val res3 =
        if outSize = 0 then I.zeros dt outShp3
        else
          let
            val m = I.mutZeros dt outShp3
            val ms = I.mutStore m
            val id = D.id dt
            fun loopN ni =
              if ni >= n then ()
              else
                let
                  val xNBase = xOff + ni * cl
                  val mNBase = ni * cCol * lOut
                  fun loopC ci =
                    if ci >= c then ()
                    else
                      let
                        val xCBase = xNBase + ci * l
                        fun loopKx kx =
                          if kx >= k then ()
                          else
                            let
                              val rowIdx = ci * k + kx
                              val mRowBase = mNBase + rowIdx * lOut
                              val kOff = kx * d - p
                              val () =
                                case (id, st, ms) of
                                  (D.F64, D.SReal64 sv, D.MReal64 ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < l then
                                              RealArray.update (ma, mRowBase + ox, RealVector.sub (sv, xCBase + ix))
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | (D.F32, D.SBytes sv, D.MBytes ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < l then
                                              let val sp = 4 * (xCBase + ix)
                                                  val dp = 4 * (mRowBase + ox)
                                              in
                                                Word8Array.update (ma, dp, Word8Vector.sub (sv, sp));
                                                Word8Array.update (ma, dp + 1, Word8Vector.sub (sv, sp + 1));
                                                Word8Array.update (ma, dp + 2, Word8Vector.sub (sv, sp + 2));
                                                Word8Array.update (ma, dp + 3, Word8Vector.sub (sv, sp + 3))
                                              end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | (D.F16, D.SBytes sv, D.MBytes ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < l then
                                              let val sp = 2 * (xCBase + ix)
                                                  val dp = 2 * (mRowBase + ox)
                                              in
                                                Word8Array.update (ma, dp, Word8Vector.sub (sv, sp));
                                                Word8Array.update (ma, dp + 1, Word8Vector.sub (sv, sp + 1))
                                              end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | (D.BF16, D.SBytes sv, D.MBytes ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < l then
                                              let val sp = 2 * (xCBase + ix)
                                                  val dp = 2 * (mRowBase + ox)
                                              in
                                                Word8Array.update (ma, dp, Word8Vector.sub (sv, sp));
                                                Word8Array.update (ma, dp + 1, Word8Vector.sub (sv, sp + 1))
                                              end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | _ =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < l then
                                              D.updateArr dt (ms, mRowBase + ox, D.subVec dt (st, xCBase + ix))
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                            in
                              loopKx (kx + 1)
                            end
                      in
                        loopKx 0;
                        loopC (ci + 1)
                      end
                in
                  loopC 0;
                  loopN (ni + 1)
                end
            val () = loopN 0
          in
            I.mutFreeze m
          end
    in
      if was2d then I.squeeze (res3, SOME [0]) else res3
    end

  fun col2im1d {outputLen, kernel = k, stride = s, padding = p, dilation = d} (col : 'a t) : 'a t =
    let
      val () = validateConvParams1d (k, s, p, d)
      val () =
        if outputLen < 0 then
          TensorError.fail (TensorError.InvalidShape, "col2im1d: negative outputLen")
        else ()
      val dt = I.dtype col
      val addOp =
        case D.ringOps dt of
          SOME r => #add r
        | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                    "col2im1d: dtype " ^ D.name dt ^ " does not support addition")
      val rk = I.rank col
      val was2d = rk = 2
      val col3 =
        if rk = 3 then col
        else if was2d then I.unsqueeze (col, 0)
        else TensorError.fail (TensorError.ShapeMismatch,
               "col2im1d expects 2-D [C*k,L] or 3-D [N,C*k,L], got rank " ^ Int.toString rk)
      val (n, cCol, l) =
        case I.shape col3 of
          [n', cc', l'] => (n', cc', l')
        | _ => (0, 0, 0)
      val () =
        if cCol mod k <> 0 then
          TensorError.fail (TensorError.ShapeMismatch,
            "col2im1d: channel*kernel dim " ^ Int.toString cCol ^ " not divisible by kernel " ^ Int.toString k)
        else ()
      val c = cCol div k
      val lOut = convOutDim ("col2im1d", outputLen, k, s, p, d)
      val () =
        if l <> lOut then
          TensorError.fail (TensorError.ShapeMismatch,
            "col2im1d: L=" ^ Int.toString l ^ " does not match expected lOut=" ^ Int.toString lOut)
        else ()
      val outShp3 = [n, c, outputLen]
      val outSize = I.validateShapeForDtype (dt, outShp3)
      val col3c = I.contiguous col3
      val st = I.store col3c
      val cOff = I.offset col3c
      val cl = c * outputLen
      val res3 =
        if outSize = 0 then I.zeros dt outShp3
        else
          let
            val m = I.mutZeros dt outShp3
            val ms = I.mutStore m
            val id = D.id dt
            fun loopN ni =
              if ni >= n then ()
              else
                let
                  val xNBase = ni * cl
                  val cNBase = cOff + ni * cCol * lOut
                  fun loopC ci =
                    if ci >= c then ()
                    else
                      let
                        val xCBase = xNBase + ci * outputLen
                        fun loopKx kx =
                          if kx >= k then ()
                          else
                            let
                              val rowIdx = ci * k + kx
                              val cRowBase = cNBase + rowIdx * lOut
                              val kOff = kx * d - p
                              val () =
                                case (id, st, ms) of
                                  (D.F64, D.SReal64 sv, D.MReal64 ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < outputLen then
                                              let val dp = xCBase + ix
                                              in RealArray.update (ma, dp, RealArray.sub (ma, dp) + RealVector.sub (sv, cRowBase + ox)) end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | (D.F32, D.SBytes sv, D.MBytes ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < outputLen then
                                              let
                                                val dp4 = 4 * (xCBase + ix)
                                                val sp4 = 4 * (cRowBase + ox)
                                                val cur = Real32.fromLarge IEEEReal.TO_NEAREST (BinaryFloat.getF32LEArr (ma, dp4))
                                                val addV = Real32.fromLarge IEEEReal.TO_NEAREST (BinaryFloat.getF32LE (sv, sp4))
                                              in
                                                BinaryFloat.setF32LE (ma, dp4, Real32.toLarge (Real32.+ (cur, addV)))
                                              end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | (D.F16, D.SBytes sv, D.MBytes ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < outputLen then
                                              let
                                                val dp2 = 2 * (xCBase + ix)
                                                val sp2 = 2 * (cRowBase + ox)
                                                val cur = TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits (Word16.fromInt (Binary.getU16LEArr (ma, dp2))))
                                                val addV = TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits (Word16.fromInt (Binary.getU16LE (sv, sp2))))
                                                val bits = Word16.toInt (TensorDtype.Float16.toBits (TensorDtype.Float16.fromReal (cur + addV)))
                                              in
                                                Binary.setU16LE (ma, dp2, bits)
                                              end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | (D.BF16, D.SBytes sv, D.MBytes ma) =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < outputLen then
                                              let
                                                val dp2 = 2 * (xCBase + ix)
                                                val sp2 = 2 * (cRowBase + ox)
                                                val cur = TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits (Word16.fromInt (Binary.getU16LEArr (ma, dp2))))
                                                val addV = TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits (Word16.fromInt (Binary.getU16LE (sv, sp2))))
                                                val bits = Word16.toInt (TensorDtype.BFloat16.toBits (TensorDtype.BFloat16.fromReal (cur + addV)))
                                              in
                                                Binary.setU16LE (ma, dp2, bits)
                                              end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                                | _ =>
                                    let
                                      fun loopOx ox =
                                        if ox >= lOut then ()
                                        else
                                          let val ix = ox * s + kOff
                                          in
                                            if ix >= 0 andalso ix < outputLen then
                                              let val dp = xCBase + ix
                                              in D.updateArr dt (ms, dp, addOp (D.subArr dt (ms, dp), D.subVec dt (st, cRowBase + ox))) end
                                            else ();
                                            loopOx (ox + 1)
                                          end
                                    in loopOx 0 end
                            in
                              loopKx (kx + 1)
                            end
                      in
                        loopKx 0;
                        loopC (ci + 1)
                      end
                in
                  loopC 0;
                  loopN (ni + 1)
                end
            val () = loopN 0
          in
            I.mutFreeze m
          end
    in
      if was2d then I.squeeze (res3, SOME [0]) else res3
    end

  fun im2col {kernel = (kh, kw), stride = (sh, sw), padding = (ph, pw), dilation = (dh, dw)}
             (x : 'a t) : 'a t =
    let
      val () = validateConvParams (kh, kw, sh, sw, ph, pw, dh, dw)
      val rk = I.rank x
      val was3d = rk = 3
      val x4 =
        if rk = 4 then x
        else if was3d then I.unsqueeze (x, 0)
        else TensorError.fail (TensorError.ShapeMismatch,
               "im2col expects 3-D [C,H,W] or 4-D [N,C,H,W], got rank " ^ Int.toString rk)
      val (n, c, h, w) =
        case I.shape x4 of
          [n', c', h', w'] => (n', c', h', w')
        | _ => (0, 0, 0, 0)
      val hOut = convOutDim ("im2col", h, kh, sh, ph, dh)
      val wOut = convOutDim ("im2col", w, kw, sw, pw, dw)
      val l = checkDimInf ("im2col", IntInf.* (IntInf.fromInt hOut, IntInf.fromInt wOut))
      val cCol = checkDimInf ("im2col",
        IntInf.* (IntInf.fromInt c, IntInf.* (IntInf.fromInt kh, IntInf.fromInt kw)))
      val outShp4 = [n, cCol, l]
      val dt = I.dtype x
      val outSize = I.validateShapeForDtype (dt, outShp4)
      val x4c = I.contiguous x4
      val st = I.store x4c
      val xOff = I.offset x4c
      val hw = h * w
      val chw = c * hw
      val res4 =
        if outSize = 0 then I.zeros dt outShp4
        else
          let
            val m = I.mutZeros dt outShp4
            val ms = I.mutStore m
            fun loopN ni =
              if ni >= n then ()
              else
                let
                  val xNBase = xOff + ni * chw
                  val mNBase = ni * cCol * l
                  fun loopC ci =
                    if ci >= c then ()
                    else
                      let
                        val xCBase = xNBase + ci * hw
                        fun loopKy ky =
                          if ky >= kh then ()
                          else
                            let
                              fun loopKx kx =
                                if kx >= kw then ()
                                else
                                  let
                                    val rowIdx = (ci * kh + ky) * kw + kx
                                    val mRowBase = mNBase + rowIdx * l
                                    fun loopOy oy =
                                      if oy >= hOut then ()
                                      else
                                        let
                                          val iy = oy * sh - ph + ky * dh
                                        in
                                          if iy >= 0 andalso iy < h then
                                            let
                                              val xRowBase = xCBase + iy * w
                                              val mOyBase = mRowBase + oy * wOut
                                              fun loopOx ox =
                                                if ox >= wOut then ()
                                                else
                                                  let
                                                    val ix = ox * sw - pw + kx * dw
                                                  in
                                                    if ix >= 0 andalso ix < w then
                                                      D.updateArr dt (ms, mOyBase + ox,
                                                        D.subVec dt (st, xRowBase + ix))
                                                    else ();
                                                    loopOx (ox + 1)
                                                  end
                                            in
                                              loopOx 0
                                            end
                                          else ();
                                          loopOy (oy + 1)
                                        end
                                  in
                                    loopOy 0;
                                    loopKx (kx + 1)
                                  end
                            in
                              loopKx 0;
                              loopKy (ky + 1)
                            end
                      in
                        loopKy 0;
                        loopC (ci + 1)
                      end
                in
                  loopC 0;
                  loopN (ni + 1)
                end
            val () = loopN 0
          in
            I.mutFreeze m
          end
    in
      if was3d then I.squeeze (res4, SOME [0]) else res4
    end

  fun col2im {outputSize = (oh, ow), kernel = (kh, kw), stride = (sh, sw),
              padding = (ph, pw), dilation = (dh, dw)} (col : 'a t) : 'a t =
    let
      val () = validateConvParams (kh, kw, sh, sw, ph, pw, dh, dw)
      val () =
        if oh < 0 orelse ow < 0 then
          TensorError.fail (TensorError.InvalidShape, "col2im: negative outputSize")
        else ()
      val dt = I.dtype col
      val addOp =
        case D.ringOps dt of
          SOME r => #add r
        | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                    "col2im: dtype " ^ D.name dt ^ " does not support addition")
      val rk = I.rank col
      val was2d = rk = 2
      val col3 =
        if rk = 3 then col
        else if was2d then I.unsqueeze (col, 0)
        else TensorError.fail (TensorError.ShapeMismatch,
               "col2im expects 2-D [C*kH*kW,L] or 3-D [N,C*kH*kW,L], got rank " ^ Int.toString rk)
      val (n, cCol, l) =
        case I.shape col3 of
          [n', cc', l'] => (n', cc', l')
        | _ => (0, 0, 0)
      val kSize = checkDimInf ("col2im", IntInf.* (IntInf.fromInt kh, IntInf.fromInt kw))
      val () =
        if cCol mod kSize <> 0 then
          TensorError.fail (TensorError.ShapeMismatch,
            "col2im: channel*kernel dim " ^ Int.toString cCol ^ " not divisible by kernel area " ^ Int.toString kSize)
        else ()
      val c = cCol div kSize
      val hOut = convOutDim ("col2im", oh, kh, sh, ph, dh)
      val wOut = convOutDim ("col2im", ow, kw, sw, pw, dw)
      val expL = checkDimInf ("col2im", IntInf.* (IntInf.fromInt hOut, IntInf.fromInt wOut))
      val () =
        if l <> expL then
          TensorError.fail (TensorError.ShapeMismatch,
            "col2im: L=" ^ Int.toString l ^ " does not match expected hOut*wOut=" ^ Int.toString expL)
        else ()
      val outShp4 = [n, c, oh, ow]
      val outSize = I.validateShapeForDtype (dt, outShp4)
      val col3c = I.contiguous col3
      val st = I.store col3c
      val cOff = I.offset col3c
      val hw = oh * ow
      val chw = c * hw
      val res4 =
        if outSize = 0 then I.zeros dt outShp4
        else
          let
            val m = I.mutZeros dt outShp4
            val ms = I.mutStore m
            fun loopN ni =
              if ni >= n then ()
              else
                let
                  val xNBase = ni * chw
                  val cNBase = cOff + ni * cCol * l
                  fun loopC ci =
                    if ci >= c then ()
                    else
                      let
                        val xCBase = xNBase + ci * hw
                        fun loopKy ky =
                          if ky >= kh then ()
                          else
                            let
                              fun loopKx kx =
                                if kx >= kw then ()
                                else
                                  let
                                    val rowIdx = (ci * kh + ky) * kw + kx
                                    val cRowBase = cNBase + rowIdx * l
                                    fun loopOy oy =
                                      if oy >= hOut then ()
                                      else
                                        let
                                          val iy = oy * sh - ph + ky * dh
                                        in
                                          if iy >= 0 andalso iy < oh then
                                            let
                                              val xRowBase = xCBase + iy * ow
                                              val cOyBase = cRowBase + oy * wOut
                                              fun loopOx ox =
                                                if ox >= wOut then ()
                                                else
                                                  let
                                                    val ix = ox * sw - pw + kx * dw
                                                  in
                                                    if ix >= 0 andalso ix < ow then
                                                      let
                                                        val dp = xRowBase + ix
                                                        val cur = D.subArr dt (ms, dp)
                                                        val addV = D.subVec dt (st, cOyBase + ox)
                                                      in
                                                        D.updateArr dt (ms, dp, addOp (cur, addV))
                                                      end
                                                    else ();
                                                    loopOx (ox + 1)
                                                  end
                                            in
                                              loopOx 0
                                            end
                                          else ();
                                          loopOy (oy + 1)
                                        end
                                  in
                                    loopOy 0;
                                    loopKx (kx + 1)
                                  end
                            in
                              loopKx 0;
                              loopKy (ky + 1)
                            end
                      in
                        loopKy 0;
                        loopC (ci + 1)
                      end
                in
                  loopC 0;
                  loopN (ni + 1)
                end
            val () = loopN 0
          in
            I.mutFreeze m
          end
    in
      if was2d then I.squeeze (res4, SOME [0]) else res4
    end

  fun im2col3d {kernel = (kd, kh, kw), stride = (sd, sh, sw),
                padding = (pd, ph, pw), dilation = (dd, dh, dw)} (x : 'a t) : 'a t =
    let
      val () = validateConvParams3d (kd, kh, kw, sd, sh, sw, pd, ph, pw, dd, dh, dw)
      val rk = I.rank x
      val was4d = rk = 4
      val x5 =
        if rk = 5 then x
        else if was4d then I.unsqueeze (x, 0)
        else TensorError.fail (TensorError.ShapeMismatch,
               "im2col3d expects 4-D [C,D,H,W] or 5-D [N,C,D,H,W], got rank " ^ Int.toString rk)
      val (n, c, d, h, w) =
        case I.shape x5 of
          [n', c', d', h', w'] => (n', c', d', h', w')
        | _ => (0, 0, 0, 0, 0)
      val dOut = convOutDim ("im2col3d", d, kd, sd, pd, dd)
      val hOut = convOutDim ("im2col3d", h, kh, sh, ph, dh)
      val wOut = convOutDim ("im2col3d", w, kw, sw, pw, dw)
      val _ = I.validateShape [kd, kh, kw]
      val _ = I.validateShape [dOut, hOut, wOut]
      val hwOut = checkDimInf ("im2col3d", IntInf.* (IntInf.fromInt hOut, IntInf.fromInt wOut))
      val l = checkDimInf ("im2col3d", IntInf.* (IntInf.fromInt dOut, IntInf.fromInt hwOut))
      val cCol = checkDimInf ("im2col3d",
        IntInf.* (IntInf.fromInt c, IntInf.* (IntInf.fromInt kd, IntInf.* (IntInf.fromInt kh, IntInf.fromInt kw))))
      val outShp3 = [n, cCol, l]
      val dt = I.dtype x
      val outSize = I.validateShapeForDtype (dt, outShp3)
      val x5c = I.contiguous x5
      val st = I.store x5c
      val xOff = I.offset x5c
      val hw = h * w
      val dhw = d * hw
      val cdhw = c * dhw
      val res3 =
        if outSize = 0 then I.zeros dt outShp3
        else
          let
            val m = I.mutZeros dt outShp3
            val ms = I.mutStore m
            val id = D.id dt
            fun loopN ni =
              if ni >= n then ()
              else
                let
                  val xNBase = xOff + ni * cdhw
                  val mNBase = ni * cCol * l
                  fun loopC ci =
                    if ci >= c then ()
                    else
                      let
                        val xCBase = xNBase + ci * dhw
                        fun loopKz kz =
                          if kz >= kd then ()
                          else
                            let
                              fun loopKy ky =
                                if ky >= kh then ()
                                else
                                  let
                                    fun loopKx kx =
                                      if kx >= kw then ()
                                      else
                                        let
                                          val rowIdx = ((ci * kd + kz) * kh + ky) * kw + kx
                                          val mRowBase = mNBase + rowIdx * l
                                          val zOff = kz * dd - pd
                                          val yOff = ky * dh - ph
                                          val xKOff = kx * dw - pw
                                          fun loopOz oz =
                                            if oz >= dOut then ()
                                            else
                                              let
                                                val iz = oz * sd + zOff
                                              in
                                                if iz >= 0 andalso iz < d then
                                                  let
                                                    val xDBase = xCBase + iz * hw
                                                    val mOzBase = mRowBase + oz * hwOut
                                                    fun loopOy oy =
                                                      if oy >= hOut then ()
                                                      else
                                                        let
                                                          val iy = oy * sh + yOff
                                                        in
                                                          if iy >= 0 andalso iy < h then
                                                            let
                                                              val xRowBase = xDBase + iy * w
                                                              val mOyBase = mOzBase + oy * wOut
                                                              val () =
                                                                case (id, st, ms) of
                                                                  (D.F64, D.SReal64 sv, D.MReal64 ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < w then
                                                                              RealArray.update (ma, mOyBase + ox, RealVector.sub (sv, xRowBase + ix))
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | (D.F32, D.SBytes sv, D.MBytes ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < w then
                                                                              let val sp = 4 * (xRowBase + ix)
                                                                                  val dp = 4 * (mOyBase + ox)
                                                                              in
                                                                                Word8Array.update (ma, dp, Word8Vector.sub (sv, sp));
                                                                                Word8Array.update (ma, dp + 1, Word8Vector.sub (sv, sp + 1));
                                                                                Word8Array.update (ma, dp + 2, Word8Vector.sub (sv, sp + 2));
                                                                                Word8Array.update (ma, dp + 3, Word8Vector.sub (sv, sp + 3))
                                                                              end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | (D.F16, D.SBytes sv, D.MBytes ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < w then
                                                                              let val sp = 2 * (xRowBase + ix)
                                                                                  val dp = 2 * (mOyBase + ox)
                                                                              in
                                                                                Word8Array.update (ma, dp, Word8Vector.sub (sv, sp));
                                                                                Word8Array.update (ma, dp + 1, Word8Vector.sub (sv, sp + 1))
                                                                              end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | (D.BF16, D.SBytes sv, D.MBytes ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < w then
                                                                              let val sp = 2 * (xRowBase + ix)
                                                                                  val dp = 2 * (mOyBase + ox)
                                                                              in
                                                                                Word8Array.update (ma, dp, Word8Vector.sub (sv, sp));
                                                                                Word8Array.update (ma, dp + 1, Word8Vector.sub (sv, sp + 1))
                                                                              end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | _ =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < w then
                                                                              D.updateArr dt (ms, mOyBase + ox, D.subVec dt (st, xRowBase + ix))
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                            in
                                                              ()
                                                            end
                                                          else ();
                                                          loopOy (oy + 1)
                                                        end
                                                  in
                                                    loopOy 0
                                                  end
                                                else ();
                                                loopOz (oz + 1)
                                              end
                                        in
                                          loopOz 0;
                                          loopKx (kx + 1)
                                        end
                                  in
                                    loopKx 0;
                                    loopKy (ky + 1)
                                  end
                            in
                              loopKy 0;
                              loopKz (kz + 1)
                            end
                      in
                        loopKz 0;
                        loopC (ci + 1)
                      end
                in
                  loopC 0;
                  loopN (ni + 1)
                end
            val () = loopN 0
          in
            I.mutFreeze m
          end
    in
      if was4d then I.squeeze (res3, SOME [0]) else res3
    end

  fun col2im3d {outputSize = (od, oh, ow), kernel = (kd, kh, kw), stride = (sd, sh, sw),
                padding = (pd, ph, pw), dilation = (dd, dh, dw)} (col : 'a t) : 'a t =
    let
      val () = validateConvParams3d (kd, kh, kw, sd, sh, sw, pd, ph, pw, dd, dh, dw)
      val () =
        if od < 0 orelse oh < 0 orelse ow < 0 then
          TensorError.fail (TensorError.InvalidShape, "col2im3d: negative outputSize")
        else ()
      val dt = I.dtype col
      val addOp =
        case D.ringOps dt of
          SOME r => #add r
        | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                    "col2im3d: dtype " ^ D.name dt ^ " does not support addition")
      val rk = I.rank col
      val was2d = rk = 2
      val col3 =
        if rk = 3 then col
        else if was2d then I.unsqueeze (col, 0)
        else TensorError.fail (TensorError.ShapeMismatch,
               "col2im3d expects 2-D [C*kD*kH*kW,L] or 3-D [N,C*kD*kH*kW,L], got rank " ^ Int.toString rk)
      val (n, cCol, l) =
        case I.shape col3 of
          [n', cc', l'] => (n', cc', l')
        | _ => (0, 0, 0)
      val kVol = checkDimInf ("col2im3d",
        IntInf.* (IntInf.fromInt kd, IntInf.* (IntInf.fromInt kh, IntInf.fromInt kw)))
      val () =
        if cCol mod kVol <> 0 then
          TensorError.fail (TensorError.ShapeMismatch,
            "col2im3d: channel*kernel dim " ^ Int.toString cCol ^ " not divisible by kernel volume " ^ Int.toString kVol)
        else ()
      val c = cCol div kVol
      val dOut = convOutDim ("col2im3d", od, kd, sd, pd, dd)
      val hOut = convOutDim ("col2im3d", oh, kh, sh, ph, dh)
      val wOut = convOutDim ("col2im3d", ow, kw, sw, pw, dw)
      val _ = I.validateShape [dOut, hOut, wOut]
      val hwOut = checkDimInf ("col2im3d", IntInf.* (IntInf.fromInt hOut, IntInf.fromInt wOut))
      val expL = checkDimInf ("col2im3d", IntInf.* (IntInf.fromInt dOut, IntInf.fromInt hwOut))
      val () =
        if l <> expL then
          TensorError.fail (TensorError.ShapeMismatch,
            "col2im3d: L=" ^ Int.toString l ^ " does not match expected dOut*hOut*wOut=" ^ Int.toString expL)
        else ()
      val outShp5 = [n, c, od, oh, ow]
      val outSize = I.validateShapeForDtype (dt, outShp5)
      val col3c = I.contiguous col3
      val st = I.store col3c
      val cOff = I.offset col3c
      val hw = oh * ow
      val dhw = od * hw
      val cdhw = c * dhw
      val res5 =
        if outSize = 0 then I.zeros dt outShp5
        else
          let
            val m = I.mutZeros dt outShp5
            val ms = I.mutStore m
            val id = D.id dt
            fun loopN ni =
              if ni >= n then ()
              else
                let
                  val xNBase = ni * cdhw
                  val cNBase = cOff + ni * cCol * l
                  fun loopC ci =
                    if ci >= c then ()
                    else
                      let
                        val xCBase = xNBase + ci * dhw
                        fun loopKz kz =
                          if kz >= kd then ()
                          else
                            let
                              fun loopKy ky =
                                if ky >= kh then ()
                                else
                                  let
                                    fun loopKx kx =
                                      if kx >= kw then ()
                                      else
                                        let
                                          val rowIdx = ((ci * kd + kz) * kh + ky) * kw + kx
                                          val cRowBase = cNBase + rowIdx * l
                                          val zOff = kz * dd - pd
                                          val yOff = ky * dh - ph
                                          val xKOff = kx * dw - pw
                                          fun loopOz oz =
                                            if oz >= dOut then ()
                                            else
                                              let
                                                val iz = oz * sd + zOff
                                              in
                                                if iz >= 0 andalso iz < od then
                                                  let
                                                    val xDBase = xCBase + iz * hw
                                                    val cOzBase = cRowBase + oz * hwOut
                                                    fun loopOy oy =
                                                      if oy >= hOut then ()
                                                      else
                                                        let
                                                          val iy = oy * sh + yOff
                                                        in
                                                          if iy >= 0 andalso iy < oh then
                                                            let
                                                              val xRowBase = xDBase + iy * ow
                                                              val cOyBase = cOzBase + oy * wOut
                                                              val () =
                                                                case (id, st, ms) of
                                                                  (D.F64, D.SReal64 sv, D.MReal64 ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < ow then
                                                                              let val dp = xRowBase + ix
                                                                              in RealArray.update (ma, dp, RealArray.sub (ma, dp) + RealVector.sub (sv, cOyBase + ox)) end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | (D.F32, D.SBytes sv, D.MBytes ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < ow then
                                                                              let
                                                                                val dp4 = 4 * (xRowBase + ix)
                                                                                val sp4 = 4 * (cOyBase + ox)
                                                                                val cur = Real32.fromLarge IEEEReal.TO_NEAREST (BinaryFloat.getF32LEArr (ma, dp4))
                                                                                val addV = Real32.fromLarge IEEEReal.TO_NEAREST (BinaryFloat.getF32LE (sv, sp4))
                                                                              in
                                                                                BinaryFloat.setF32LE (ma, dp4, Real32.toLarge (Real32.+ (cur, addV)))
                                                                              end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | (D.F16, D.SBytes sv, D.MBytes ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < ow then
                                                                              let
                                                                                val dp2 = 2 * (xRowBase + ix)
                                                                                val sp2 = 2 * (cOyBase + ox)
                                                                                val cur = TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits (Word16.fromInt (Binary.getU16LEArr (ma, dp2))))
                                                                                val addV = TensorDtype.Float16.toReal (TensorDtype.Float16.fromBits (Word16.fromInt (Binary.getU16LE (sv, sp2))))
                                                                                val bits = Word16.toInt (TensorDtype.Float16.toBits (TensorDtype.Float16.fromReal (cur + addV)))
                                                                              in
                                                                                Binary.setU16LE (ma, dp2, bits)
                                                                              end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | (D.BF16, D.SBytes sv, D.MBytes ma) =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < ow then
                                                                              let
                                                                                val dp2 = 2 * (xRowBase + ix)
                                                                                val sp2 = 2 * (cOyBase + ox)
                                                                                val cur = TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits (Word16.fromInt (Binary.getU16LEArr (ma, dp2))))
                                                                                val addV = TensorDtype.BFloat16.toReal (TensorDtype.BFloat16.fromBits (Word16.fromInt (Binary.getU16LE (sv, sp2))))
                                                                                val bits = Word16.toInt (TensorDtype.BFloat16.toBits (TensorDtype.BFloat16.fromReal (cur + addV)))
                                                                              in
                                                                                Binary.setU16LE (ma, dp2, bits)
                                                                              end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                                | _ =>
                                                                    let
                                                                      fun loopOx ox =
                                                                        if ox >= wOut then ()
                                                                        else
                                                                          let val ix = ox * sw + xKOff
                                                                          in
                                                                            if ix >= 0 andalso ix < ow then
                                                                              let val dp = xRowBase + ix
                                                                              in D.updateArr dt (ms, dp, addOp (D.subArr dt (ms, dp), D.subVec dt (st, cOyBase + ox))) end
                                                                            else ();
                                                                            loopOx (ox + 1)
                                                                          end
                                                                    in loopOx 0 end
                                                            in
                                                              ()
                                                            end
                                                          else ();
                                                          loopOy (oy + 1)
                                                        end
                                                  in
                                                    loopOy 0
                                                  end
                                                else ();
                                                loopOz (oz + 1)
                                              end
                                        in
                                          loopOz 0;
                                          loopKx (kx + 1)
                                        end
                                  in
                                    loopKx 0;
                                    loopKy (ky + 1)
                                  end
                            in
                              loopKy 0;
                              loopKz (kz + 1)
                            end
                      in
                        loopKz 0;
                        loopC (ci + 1)
                      end
                in
                  loopC 0;
                  loopN (ni + 1)
                end
            val () = loopN 0
          in
            I.mutFreeze m
          end
    in
      if was2d then I.squeeze (res5, SOME [0]) else res5
    end

  (* ---- Casting, Higher-Order Maps & Elementwise Ufuncs ---- *)

  val cast = I.cast

  fun map (dstDt : 'b TensorDtype.dtype) (f : 'a -> 'b) (x : 'a t) : 'b t =
    let
      val srcDt = I.dtype x
      val shp = I.shape x
      val n = I.size x
    in
      if n = 0 then I.zeros dstDt shp
      else
        let
          val m = I.mutZeros dstDt shp
          val ms = I.mutStore m
          val st = I.store x
          val dstStr = I.cStrides shp
          val () =
            I.forEach2 (shp, I.strides x, I.offset x, dstStr, 0, fn (si, di) =>
              D.updateArr dstDt (ms, di, f (D.subVec srcDt (st, si))))
        in
          I.mutFreeze m
        end
    end

  fun map2 (dstDt : 'c TensorDtype.dtype) (f : 'a * 'b -> 'c) (a : 'a t, b : 'b t) : 'c t =
    let
      val dtA = I.dtype a
      val dtB = I.dtype b
      val outShp = I.broadcastShapes (I.shape a, I.shape b)
      val ba = I.broadcastTo (a, outShp)
      val bb = I.broadcastTo (b, outShp)
      val n = I.size ba
    in
      if n = 0 then I.zeros dstDt outShp
      else
        let
          val m = I.mutZeros dstDt outShp
          val ms = I.mutStore m
          val sa = I.store ba
          val sb = I.store bb
          val dstStr = I.cStrides outShp
          val () =
            I.forEach3 (outShp, I.strides ba, I.offset ba, I.strides bb, I.offset bb, dstStr, 0,
              fn (ia, ib, ic) =>
                D.updateArr dstDt (ms, ic, f (D.subVec dtA (sa, ia), D.subVec dtB (sb, ib))))
        in
          I.mutFreeze m
        end
    end

  val add = I.add
  val sub = I.sub
  val mul = I.mul
  val op div = I.div

  fun checkPairDtype (opName : string, a : 'a t, b : 'b t) : unit =
    if I.sameId (I.dtypeId a, I.dtypeId b) then ()
    else TensorError.fail (TensorError.DtypeMismatch,
           opName ^ ": dtype mismatch (" ^ TensorDtype.idName (I.dtypeId a) ^ " vs "
           ^ TensorDtype.idName (I.dtypeId b) ^ ")")

  fun unaryViaReal (opName : string, f : real -> real) (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if not (D.isFloat id) then
        TensorError.fail (TensorError.UnsupportedDtype,
          opName ^ ": unsupported dtype " ^ D.name dt)
      else
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            if id = D.F64 andalso I.isCContiguous x then
              let val n = I.size x
              in
                if n = 0 then I.zeros dt (I.shape x)
                else
                  case I.store x of
                    D.SReal64 v =>
                      let
                        val off = I.offset x
                        val out = RealVector.tabulate (n, fn i =>
                          f (RealVector.sub (v, off + i)))
                      in
                        I.makeRaw {dtype = dt, shape = I.shape x, strides = I.cStrides (I.shape x),
                                   offset = 0, size = n, cap = n,
                                   store = D.SReal64 out}
                      end
                  | _ => map dt (fromR o f o toR) x
              end
            else
              map dt (fromR o f o toR) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported dtype")
    end

  (* ---- C99 Complex Elementary Helpers ---- *)
  val nanVal = 0.0 / 0.0
  fun cHypot (x : real, y : real) : real =
    if (not (Real.isFinite x) andalso not (Real.isNan x))
       orelse (not (Real.isFinite y) andalso not (Real.isNan y)) then Real.posInf
    else if Real.isNan x orelse Real.isNan y then nanVal
    else
      let
        val a = Real.abs x
        val b = Real.abs y
        val mx = Real.max (a, b)
        val mn = Real.min (a, b)
      in
        if Real.== (mx, 0.0) then 0.0
        else let val r = mn / mx in mx * Math.sqrt (1.0 + r * r) end
      end

  fun cLogAbs ({re, im} : TensorDtype.complex128) : real =
    if (not (Real.isFinite re) andalso not (Real.isNan re))
       orelse (not (Real.isFinite im) andalso not (Real.isNan im)) then Real.posInf
    else if Real.isNan re orelse Real.isNan im then nanVal
    else
      let
        val a = Real.abs re
        val b = Real.abs im
        val mx = Real.max (a, b)
        val mn = Real.min (a, b)
      in
        if Real.== (mx, 0.0) then Real.negInf
        else let val r = mn / mx in Math.ln mx + 0.5 * Math.ln (1.0 + r * r) end
      end

  fun cExp ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    if Real.isNan re orelse not (Real.isFinite im) then
      if Real.== (im, 0.0) then {re = nanVal, im = Real.copySign (0.0, im)}
      else if Real.isNan re then {re = nanVal, im = nanVal}
      else if not (Real.isFinite re) andalso re < 0.0 then {re = 0.0, im = 0.0}
      else {re = nanVal, im = nanVal}
    else if not (Real.isFinite re) then
      if re > 0.0 then
        if Real.== (im, 0.0) then {re = Real.posInf, im = Real.copySign (0.0, im)}
        else {re = Real.posInf * Math.cos im, im = Real.posInf * Math.sin im}
      else {re = Real.copySign (0.0, Math.cos im), im = Real.copySign (0.0, Math.sin im)}
    else if Real.== (im, 0.0) then {re = Math.exp re, im = Real.copySign (0.0, im)}
    else let val r = Math.exp re in {re = r * Math.cos im, im = r * Math.sin im} end

  fun cLn (z : TensorDtype.complex128) : TensorDtype.complex128 =
    {re = cLogAbs z, im = Math.atan2 (#im z, #re z)}

  fun cMul ({re = a, im = b} : TensorDtype.complex128, {re = c, im = d} : TensorDtype.complex128) =
    {re = a * c - b * d, im = a * d + b * c}

  fun cDiv ({re = a, im = b} : TensorDtype.complex128, {re = c, im = d} : TensorDtype.complex128) =
    case D.fieldOps TensorDtype.c128 of
      SOME fops => #div fops ({re = a, im = b}, {re = c, im = d})
    | NONE => {re = nanVal, im = nanVal}

  fun cSqrt ({re, im} : TensorDtype.complex128) : TensorDtype.complex128 =
    if not (Real.isFinite im) andalso not (Real.isNan im) then
      {re = Real.posInf, im = Real.copySign (Real.posInf, im)}
    else if Real.isNan re orelse Real.isNan im then {re = nanVal, im = nanVal}
    else if not (Real.isFinite re) then
      if re < 0.0 then {re = 0.0, im = Real.copySign (Real.posInf, im)}
      else {re = Real.posInf, im = Real.copySign (0.0, im)}
    else if Real.== (re, 0.0) andalso Real.== (im, 0.0) then
      {re = 0.0, im = Real.copySign (0.0, im)}
    else
      let val r = cHypot (re, im)
      in
        if re >= 0.0 then
          let val u = Math.sqrt (0.5 * r + 0.5 * re)
          in {re = u, im = if Real.== (u, 0.0) then Real.copySign (0.0, im) else im / (2.0 * u)} end
        else
          let
            val vMag = Math.sqrt (0.5 * r - 0.5 * re)
            val v = if Real.signBit im then ~vMag else vMag
          in {re = if Real.== (vMag, 0.0) then 0.0 else Real.abs im / (2.0 * vMag), im = v} end
      end

  fun cPow (z : TensorDtype.complex128, w : TensorDtype.complex128) : TensorDtype.complex128 =
    if Real.== (#re w, 0.0) andalso Real.== (#im w, 0.0) then {re = 1.0, im = 0.0}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) andalso #re w > 0.0 then {re = 0.0, im = 0.0}
    else cExp (cMul (w, cLn z))

  fun realLn1p u =
    if Real.isNan u then nanVal
    else
      let val y = 1.0 + u
      in
        if Real.== (y, 1.0) then u
        else if not (Real.isFinite y) then Math.ln y
        else Math.ln y * (u / (y - 1.0))
      end

  fun realExpm1 u =
    if Real.isNan u then nanVal
    else
      let val au = Real.abs u
      in
        if au < 1.0e~4 then
          u * (1.0 + u * (0.5 + u * (1.0 / 6.0 + u * (1.0 / 24.0 + u / 120.0))))
        else if au < 0.5 then
          let val y = Math.exp u
          in (y - 1.0) * (u / Math.ln y) end
        else Math.exp u - 1.0
      end

  fun cSin ({re = x, im = y} : TensorDtype.complex128) =
    if Real.== (y, 0.0) andalso Real.isFinite x then {re = Math.sin x, im = Real.copySign (0.0, Math.cos x * y)}
    else {re = Math.sin x * Math.cosh y, im = Math.cos x * Math.sinh y}

  fun cCos ({re = x, im = y} : TensorDtype.complex128) =
    if Real.== (y, 0.0) andalso Real.isFinite x then {re = Math.cos x, im = ~(Math.sin x * y)}
    else {re = Math.cos x * Math.cosh y, im = ~(Math.sin x * Math.sinh y)}

  fun cSinh ({re = x, im = y} : TensorDtype.complex128) =
    if Real.== (y, 0.0) andalso Real.isFinite x then {re = Math.sinh x, im = Real.copySign (0.0, y)}
    else {re = Math.sinh x * Math.cos y, im = Math.cosh x * Math.sin y}

  fun cCosh ({re = x, im = y} : TensorDtype.complex128) =
    if Real.== (y, 0.0) andalso Real.isFinite x then
      {re = Math.cosh x, im = Real.copySign (0.0, if Real.signBit x then ~y else y)}
    else {re = Math.cosh x * Math.cos y, im = Math.sinh x * Math.sin y}

  fun cTanh (z as {re = x, im = y} : TensorDtype.complex128) =
    if Real.isNan x orelse Real.isNan y then
      if Real.== (y, 0.0) andalso Real.isNan x then {re = nanVal, im = Real.copySign (0.0, y)}
      else {re = nanVal, im = nanVal}
    else if not (Real.isFinite x) then
      {re = Real.copySign (1.0, x),
       im = if Real.isFinite y then Real.copySign (0.0, Math.sin (2.0 * y)) else 0.0}
    else if Real.== (y, 0.0) then {re = Math.tanh x, im = Real.copySign (0.0, y)}
    else if Real.abs x >= 1.0 andalso Real.isFinite y then
      let
        val e = Math.exp (~2.0 * Real.abs x)
        val s = if x >= 0.0 then 1.0 else ~1.0
        val e2 = e * e
        val y2 = 2.0 * y
        val den = 1.0 + 2.0 * e * Math.cos y2 + e2
      in
        {re = (s * (1.0 - e2)) / den, im = (2.0 * e * Math.sin y2) / den}
      end
    else cDiv (cSinh z, cCosh z)

  fun cTan ({re = x, im = y} : TensorDtype.complex128) =
    if Real.== (y, 0.0) andalso Real.isFinite x then {re = Math.tan x, im = Real.copySign (0.0, y)}
    else
      let val {re = u, im = v} = cTanh {re = y, im = ~x}
      in {re = ~v, im = u} end

  fun cExpm1 (z as {re = x, im = y} : TensorDtype.complex128) : TensorDtype.complex128 =
    if Real.isFinite x andalso Real.isFinite y andalso Real.abs x < 0.5 andalso Real.abs y < 0.5 then
      let
        val s = Math.sin (0.5 * y)
        val cosm1 = ~2.0 * s * s
        val exm1 = realExpm1 x
      in
        {re = exm1 * Math.cos y + cosm1, im = Math.exp x * Math.sin y}
      end
    else
      let val {re, im} = cExp z in {re = re - 1.0, im = im} end

  fun cLog1p ({re = x, im = y} : TensorDtype.complex128) : TensorDtype.complex128 =
    if Real.isFinite x andalso Real.isFinite y andalso Real.abs x < 0.5 andalso Real.abs y < 0.5 then
      {re = 0.5 * realLn1p (2.0 * x + x * x + y * y), im = Math.atan2 (y, 1.0 + x)}
    else
      cLn {re = 1.0 + x, im = y}

  fun realAcosh a =
    if a <= 1.0 then 0.0
    else if a > 1.0e8 then Math.ln 2.0 + Math.ln a
    else let val t = a - 1.0 in realLn1p (t + Math.sqrt (t * (a + 1.0))) end

  fun cAsinAcosParts ({re = x, im = y} : TensorDtype.complex128) =
    if Real.abs x > 1.0e8 orelse Real.abs y > 1.0e8 then
      let
        val m = Real.max (Real.abs x, Real.abs y)
        val xs = x / m
        val ys = y / m
        val bRaw = xs / cHypot (xs, ys)
        val b = if bRaw > 1.0 then 1.0 else if bRaw < ~1.0 then ~1.0 else bRaw
      in
        (b, Math.ln 2.0 + cLogAbs {re = x, im = y})
      end
    else
      let
        val r = cHypot (x + 1.0, y)
        val s = cHypot (x - 1.0, y)
        val a = 0.5 * (r + s)
        val bRaw = if Real.== (x, 0.0) then Real.copySign (0.0, x) else 0.5 * (r - s)
        val b = if bRaw > 1.0 then 1.0 else if bRaw < ~1.0 then ~1.0 else bRaw
      in
        (b, realAcosh a)
      end

  fun cAsin (z as {re = x, im = y} : TensorDtype.complex128) =
    if Real.isNan x orelse Real.isNan y orelse not (Real.isFinite x) orelse not (Real.isFinite y) then
      cLn (cMul ({re = 0.0, im = 1.0}, z)) (* fallback/nan *)
    else
      let val (b, imMag) = cAsinAcosParts z
      in {re = if Real.== (b, 0.0) then Real.copySign (0.0, x) else Math.asin b,
          im = Real.copySign (imMag, y)} end

  fun cAcos (z as {re = x, im = y} : TensorDtype.complex128) =
    if Real.isNan x orelse Real.isNan y orelse not (Real.isFinite x) orelse not (Real.isFinite y) then
      {re = nanVal, im = nanVal}
    else
      let
        val negSignY = if Real.signBit y then 1.0 else ~1.0
        val (b, imMag) = cAsinAcosParts z
      in
        {re = Math.acos b, im = Real.copySign (imMag, negSignY)}
      end

  fun cAsinh ({re = x, im = y} : TensorDtype.complex128) =
    let val {re = u, im = v} = cAsin {re = ~y, im = x}
    in {re = v, im = ~u} end

  fun cAcosh (z as {re = x, im = y} : TensorDtype.complex128) =
    if Real.isNan x orelse Real.isNan y orelse not (Real.isFinite x) orelse not (Real.isFinite y) then
      {re = nanVal, im = nanVal}
    else
      let val (b, imMag) = cAsinAcosParts z
      in {re = imMag, im = Real.copySign (Math.acos b, y)} end

  fun cAtanh ({re = x, im = y} : TensorDtype.complex128) =
    if Real.isNan x orelse Real.isNan y orelse not (Real.isFinite x) orelse not (Real.isFinite y) then
      {re = nanVal, im = nanVal}
    else
      let
        val m = Real.max (Real.abs x, Real.abs y)
        val rePart =
          if Real.== (x, 0.0) then Real.copySign (0.0, x)
          else if m > 1.0e8 then
            let val xs = x / m val ys = y / m val inv = 1.0 / m val dx = inv - xs
            in 0.25 * realLn1p ((4.0 * xs * inv) / (dx * dx + ys * ys)) end
          else
            let
              val y2 = y * y
              val dxM = 1.0 - x
              val dxP = 1.0 + x
              val den = dxM * dxM + y2
              val num = dxP * dxP + y2
            in
              if Real.== (den, 0.0) then Real.posInf
              else if Real.== (num, 0.0) then Real.negInf
              else if Real.abs (4.0 * x) < 0.5 * den then 0.25 * realLn1p ((4.0 * x) / den)
              else 0.25 * (Math.ln num - Math.ln den)
            end
        val imPart =
          if Real.== (y, 0.0) then
            if Real.abs x > 1.0 then Real.copySign (0.5 * Math.pi, y) else Real.copySign (0.0, y)
          else if m > 1.0e8 then
            let val xs = x / m val ys = y / m val inv = 1.0 / m
            in 0.5 * Math.atan2 (2.0 * ys * inv, inv * inv - xs * xs - ys * ys) end
          else
            0.5 * Math.atan2 (2.0 * y, (1.0 - x) * (1.0 + x) - y * y)
      in
        {re = rePart, im = imPart}
      end

  fun cAtan ({re = x, im = y} : TensorDtype.complex128) =
    let val {re = u, im = v} = cAtanh {re = ~y, im = x}
    in {re = v, im = ~u} end

  fun unaryRealOrComplex (opName : string, fR : real -> real,
                          fC : TensorDtype.complex128 -> TensorDtype.complex128)
                         (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then unaryViaReal (opName, fR) x
      else if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) => map dt (fromC o fC o toC) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported complex dtype")
      else
        TensorError.fail (TensorError.UnsupportedDtype,
          opName ^ ": unsupported dtype " ^ D.name dt)
    end

  val ln2 = Math.ln 2.0
  val ln10 = Math.ln 10.0

  fun exp x = unaryRealOrComplex ("exp", Math.exp, cExp) x
  fun exp2 x = unaryRealOrComplex ("exp2", fn r => Math.pow (2.0, r),
                 fn {re, im} => cExp {re = re * ln2, im = im * ln2}) x
  fun expm1 x = unaryRealOrComplex ("expm1", realExpm1, cExpm1) x
  fun ln x = unaryRealOrComplex ("ln", Math.ln, cLn) x
  fun log2 x = unaryRealOrComplex ("log2", fn r => Math.ln r / ln2,
                 fn z => let val {re, im} = cLn z in {re = re / ln2, im = im / ln2} end) x
  fun log10 x = unaryRealOrComplex ("log10", Math.log10,
                  fn z => let val {re, im} = cLn z in {re = re / ln10, im = im / ln10} end) x
  fun log1p x = unaryRealOrComplex ("log1p", realLn1p, cLog1p) x
  fun sqrt x = unaryRealOrComplex ("sqrt", Math.sqrt, cSqrt) x
  fun cbrt x = unaryViaReal ("cbrt", fn r =>
    if Real.isNan r orelse not (Real.isFinite r) orelse Real.== (r, 0.0) then r
    else
      let
        val a = Real.abs r
        val y0 = Math.exp (Math.ln a / 3.0)
        val y1 = (2.0 * y0 + a / (y0 * y0)) / 3.0
        val y2 = (2.0 * y1 + a / (y1 * y1)) / 3.0
      in Real.copySign (y2, r) end) x

  fun sin x = unaryRealOrComplex ("sin", Math.sin, cSin) x
  fun cos x = unaryRealOrComplex ("cos", Math.cos, cCos) x
  fun tan x = unaryRealOrComplex ("tan", Math.tan, cTan) x
  fun asin x = unaryRealOrComplex ("asin", Math.asin, cAsin) x
  fun acos x = unaryRealOrComplex ("acos", Math.acos, cAcos) x
  fun atan x = unaryRealOrComplex ("atan", Math.atan, cAtan) x

  fun atan2 (y : f64, x : f64) : f64 =
    map2 TensorDtype.f64 Math.atan2 (y, x)

  fun sinh x = unaryRealOrComplex ("sinh", Math.sinh, cSinh) x
  fun cosh x = unaryRealOrComplex ("cosh", Math.cosh, cCosh) x
  fun tanh x = unaryRealOrComplex ("tanh", Math.tanh, cTanh) x
  fun realAsinh r =
    if Real.isNan r orelse not (Real.isFinite r) then r
    else
      let val a = Real.abs r
      in
        if a > 1.0e8 then Real.copySign (ln2 + Math.ln a, r)
        else Real.copySign (realLn1p (a + (a * a) / (1.0 + Math.sqrt (1.0 + a * a))), r)
      end

  fun asinh x = unaryRealOrComplex ("asinh", realAsinh, cAsinh) x
  fun acosh x = unaryRealOrComplex ("acosh",
                  fn r => if r < 1.0 then nanVal else if not (Real.isFinite r) then r else realAcosh r,
                  cAcosh) x
  fun atanh x = unaryRealOrComplex ("atanh",
                  fn r => if Real.isNan r then r else 0.5 * (realLn1p r - realLn1p (~r)),
                  cAtanh) x

  fun floor x = unaryViaReal ("floor", Real.realFloor) x
  fun ceil x = unaryViaReal ("ceil", Real.realCeil) x
  fun round x = unaryViaReal ("round", Real.realRound) x
  fun trunc x = unaryViaReal ("trunc", Real.realTrunc) x

  fun conj (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) => map dt (fn v => let val {re, im} = toC v in fromC {re = re, im = ~im} end) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "conj: unsupported complex dtype")
      else I.copy x
    end

  fun realPartC128 (z : c128) : f64 = map TensorDtype.f64 #re z
  fun imagPartC128 (z : c128) : f64 = map TensorDtype.f64 #im z
  fun realPartC64 (z : c64) : f32 = map TensorDtype.f32 #re z
  fun imagPartC64 (z : c64) : f32 = map TensorDtype.f32 #im z
  fun makeComplex128 (r : f64, im : f64) : c128 =
    map2 TensorDtype.c128 (fn (a, b) => {re = a, im = b}) (r, im)
  fun makeComplex64 (r : f32, im : f32) : c64 =
    map2 TensorDtype.c64 (fn (a, b) => {re = a, im = b}) (r, im)
  fun angleC128 (z : c128) : f64 =
    map TensorDtype.f64 (fn {re, im} => Math.atan2 (im, re)) z
  fun angleC64 (z : c64) : f32 =
    map TensorDtype.f32 (fn {re, im} =>
      Real32.fromLarge IEEEReal.TO_NEAREST (Math.atan2 (Real32.toLarge im, Real32.toLarge re))) z
  fun absC128 (z : c128) : f64 =
    map TensorDtype.f64 (fn {re, im} => cHypot (re, im)) z
  fun absC64 (z : c64) : f32 =
    map TensorDtype.f32 (fn {re, im} =>
      Real32.fromLarge IEEEReal.TO_NEAREST (cHypot (Real32.toLarge re, Real32.toLarge im))) z

  fun floorDiv (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("floorDiv", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) => map2 dt (fn (x, y) => fromR (Real.realFloor (toR x / toR y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "floorDiv: unsupported dtype")
      else if D.isInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) => map2 dt (fn (x, y) => fromZ (IntInf.div (toZ x, toZ y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "floorDiv: unsupported int dtype")
      else if id = D.Rational then
        case (D.toRationalOpt dt, D.fromRationalOpt dt) of
          (SOME toQ, SOME fromQ) => map2 dt (fn (x, y) => fromQ (Rational.fromIntInf (Rational.floor (Rational./ (toQ x, toQ y))))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "floorDiv: unsupported rational")
      else TensorError.fail (TensorError.UnsupportedDtype, "floorDiv: unsupported dtype " ^ D.name dt)
    end

  fun bitMaskFor (id : D.dtype_id) : IntInf.int option =
    case id of
      D.I8 => SOME 8 | D.U8 => SOME 8
    | D.I16 => SOME 16 | D.U16 => SOME 16
    | D.I32 => SOME 32 | D.U32 => SOME 32
    | D.I64 => SOME 64 | D.U64 => SOME 64
    | _ => NONE

  val maxIntInfBits : IntInf.int =
    IntInf.min (IntInf.fromInt 1048576,
                IntInf.* (#maxBytes TensorError.defaultLimits, IntInf.fromInt 8))

  fun realFloorRem (rx : real, ry : real) : real =
    if Real.isNan rx orelse Real.isNan ry orelse not (Real.isFinite rx) orelse Real.== (ry, 0.0) then
      nanVal
    else if not (Real.isFinite ry) then
      if Real.== (rx, 0.0) then Real.copySign (0.0, ry)
      else if (rx < 0.0) <> (ry < 0.0) then ry
      else rx
    else
      let
        val r = Real.rem (rx, ry)
      in
        if Real.== (r, 0.0) then Real.copySign (0.0, ry)
        else if (r < 0.0) <> (ry < 0.0) then r + ry
        else r
      end

  fun rem (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("rem", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            map2 dt (fn (x, y) => fromR (realFloorRem (toR x, toR y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "rem: unsupported dtype")
      else if D.isInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) => map2 dt (fn (x, y) => fromZ (IntInf.mod (toZ x, toZ y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "rem: unsupported int dtype")
      else TensorError.fail (TensorError.UnsupportedDtype, "rem: unsupported dtype " ^ D.name dt)
    end

  fun intPowMod2 (base : IntInf.int, exp : IntInf.int, bits : int) : IntInf.int =
    if IntInf.< (exp, IntInf.fromInt 0) then
      TensorError.fail (TensorError.InvalidShape, "pow: negative integer exponent")
    else if exp = IntInf.fromInt 0 then IntInf.fromInt 1
    else
      let
        val m = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
        fun loop (b, e, acc) =
          if e = IntInf.fromInt 0 then acc
          else
            let
              val acc' =
                if IntInf.mod (e, IntInf.fromInt 2) = IntInf.fromInt 1 then
                  IntInf.mod (IntInf.* (acc, b), m)
                else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              loop (b', IntInf.div (e, IntInf.fromInt 2), acc')
            end
      in
        loop (IntInf.mod (base, m), exp, IntInf.fromInt 1)
      end

  fun intPowInf (base : IntInf.int, exp : IntInf.int) : IntInf.int =
    if IntInf.< (exp, IntInf.fromInt 0) then
      TensorError.fail (TensorError.InvalidShape, "pow: negative integer exponent")
    else if exp = IntInf.fromInt 0 then IntInf.fromInt 1
    else if base = IntInf.fromInt 0 then IntInf.fromInt 0
    else if base = IntInf.fromInt 1 then IntInf.fromInt 1
    else if base = IntInf.fromInt ~1 then
      if IntInf.mod (exp, IntInf.fromInt 2) = IntInf.fromInt 0 then IntInf.fromInt 1
      else IntInf.fromInt ~1
    else
      let
        val baseBits = IntInf.fromInt (IntInf.log2 (IntInf.abs base))
        val () =
          if IntInf.> (IntInf.* (exp, baseBits), maxIntInfBits) then
            TensorError.fail (TensorError.LimitExceeded, "pow: IntInf result exceeds bit limit")
          else ()
      in
        IntInf.pow (base, IntInf.toInt exp)
        handle Size =>
          TensorError.fail (TensorError.LimitExceeded, "pow: IntInf result exceeds runtime bit limit")
      end

  fun pow (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("pow", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) => map2 dt (fn (x, y) => fromR (Math.pow (toR x, toR y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "pow: unsupported dtype")
      else if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) => map2 dt (fn (x, y) => fromC (cPow (toC x, toC y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "pow: unsupported complex dtype")
      else if D.isInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) =>
            (case bitMaskFor id of
               SOME bw =>
                 let val bwi = IntInf.toInt bw
                 in map2 dt (fn (x, y) => fromZ (intPowMod2 (toZ x, toZ y, bwi))) (a, b) end
             | NONE => map2 dt (fn (x, y) => fromZ (intPowInf (toZ x, toZ y))) (a, b))
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "pow: unsupported int dtype")
      else TensorError.fail (TensorError.UnsupportedDtype, "pow: unsupported dtype " ^ D.name dt)
    end

  fun neg (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
    in
      case D.ringOps dt of
        SOME r => map dt (#neg r) x
      | NONE => TensorError.fail (TensorError.UnsupportedDtype, "neg: unsupported dtype " ^ D.name dt)
    end

  fun abs (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) => map dt (fromR o Real.abs o toR) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "abs: unsupported float")
      else if D.isUnsignedInt id then I.copy x
      else if D.isSignedInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) => map dt (fromZ o IntInf.abs o toZ) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "abs: unsupported int")
      else if id = D.Rational then
        case (D.toRationalOpt dt, D.fromRationalOpt dt) of
          (SOME toQ, SOME fromQ) => map dt (fromQ o Rational.abs o toQ) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "abs: unsupported rational")
      else TensorError.fail (TensorError.UnsupportedDtype,
             "abs: use absC128/absC64 for complex or unsupported dtype " ^ D.name dt)
    end

  fun sign (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            map dt (fn v =>
              let val r = toR v
              in if Real.isNan r then fromR r
                 else if r > 0.0 then fromR 1.0
                 else if r < 0.0 then fromR (~1.0)
                 else fromR 0.0
              end) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "sign: unsupported float")
      else if D.isInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) =>
            map dt (fn v =>
              let val z = toZ v val c = IntInf.compare (z, IntInf.fromInt 0)
              in fromZ (IntInf.fromInt (case c of GREATER => 1 | LESS => ~1 | EQUAL => 0)) end) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "sign: unsupported int")
      else if id = D.Rational then
        case (D.toRationalOpt dt, D.fromRationalOpt dt) of
          (SOME toQ, SOME fromQ) =>
            map dt (fn v => fromQ (Rational.fromInt (Rational.sign (toQ v)))) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "sign: unsupported rational")
      else TensorError.fail (TensorError.UnsupportedDtype, "sign: unsupported dtype " ^ D.name dt)
    end

  fun clip {min = minOpt : 'a option, max = maxOpt : 'a option} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            map dt (fn v =>
              let
                val rv = toR v
              in
                if Real.isNan rv then v
                else
                  let
                    val v1 =
                      case minOpt of
                        NONE => v
                      | SOME lo =>
                          let val rlo = toR lo
                          in if Real.isNan rlo then lo else if rv < rlo then lo else v end
                    val rv1 = toR v1
                  in
                    if Real.isNan rv1 then v1
                    else
                      case maxOpt of
                        NONE => v1
                      | SOME hi =>
                          let val rhi = toR hi
                          in if Real.isNan rhi then hi else if rv1 > rhi then hi else v1 end
                  end
              end) x
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "clip: unsupported float")
      else
        case D.ordOps dt of
          SOME ord =>
            let val cmp = #compare ord
            in
              map dt (fn v =>
                let
                  val v1 = case minOpt of NONE => v | SOME lo => if cmp (v, lo) = LESS then lo else v
                in
                  case maxOpt of NONE => v1 | SOME hi => if cmp (v1, hi) = GREATER then hi else v1
                end) x
            end
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "clip: unordered dtype " ^ D.name dt)
    end

  fun fma (a : 'a t, b : 'a t, c : 'a t) : 'a t =
    add (mul (a, b), c)

  fun maximum (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("maximum", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            map2 dt (fn (x, y) =>
              let val rx = toR x val ry = toR y
              in if Real.isNan rx then x
                 else if Real.isNan ry then y
                 else if rx >= ry then x else y
              end) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "maximum: unsupported")
      else
        case D.ordOps dt of
          SOME ord => map2 dt (fn (x, y) => if #compare ord (x, y) <> LESS then x else y) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "maximum: unordered dtype " ^ D.name dt)
    end

  fun minimum (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("minimum", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            map2 dt (fn (x, y) =>
              let val rx = toR x val ry = toR y
              in if Real.isNan rx then x
                 else if Real.isNan ry then y
                 else if rx <= ry then x else y
              end) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "minimum: unsupported")
      else
        case D.ordOps dt of
          SOME ord => map2 dt (fn (x, y) => if #compare ord (x, y) <> GREATER then x else y) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "minimum: unordered dtype " ^ D.name dt)
    end

  (* ---- Comparisons & Close ---- *)

  fun eq (a : 'a t, b : 'a t) : mask =
    let
      val () = checkPairDtype ("eq", a, b)
      val dt = I.dtype a
      val eqFn =
        case D.ordOps dt of
          SOME oop => #eq oop
        | NONE =>
            case D.ringOps dt of
              SOME rop => #eq rop
            | NONE => TensorError.fail (TensorError.UnsupportedDtype, "eq: unsupported dtype " ^ D.name dt)
    in
      map2 TensorDtype.bool eqFn (a, b)
    end

  fun ne (a : 'a t, b : 'a t) : mask =
    let
      val () = checkPairDtype ("ne", a, b)
      val dt = I.dtype a
      val eqFn =
        case D.ordOps dt of
          SOME oop => #eq oop
        | NONE =>
            case D.ringOps dt of
              SOME rop => #eq rop
            | NONE => TensorError.fail (TensorError.UnsupportedDtype, "ne: unsupported dtype " ^ D.name dt)
    in
      map2 TensorDtype.bool (not o eqFn) (a, b)
    end

  fun ordCmp (opName : string, pred : General.order -> bool) (a : 'a t, b : 'a t) : mask =
    let
      val () = checkPairDtype (opName, a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            map2 TensorDtype.bool (fn (x, y) =>
              let val rx = toR x val ry = toR y
              in if Real.isNan rx orelse Real.isNan ry then false
                 else pred (Real.compare (rx, ry))
              end) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported")
      else
        case D.ordOps dt of
          SOME oop => map2 TensorDtype.bool (fn (x, y) => pred (#compare oop (x, y))) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unordered dtype " ^ D.name dt)
    end

  fun lt pair = ordCmp ("lt", fn LESS => true | _ => false) pair
  fun le pair = ordCmp ("le", fn GREATER => false | _ => true) pair
  fun gt pair = ordCmp ("gt", fn GREATER => true | _ => false) pair
  fun ge pair = ordCmp ("ge", fn LESS => false | _ => true) pair

  fun isClose {rtol : real, atol : real, equalNan : bool} (a : 'a t, b : 'a t) : mask =
    let
      val () = checkPairDtype ("isClose", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            map2 TensorDtype.bool (fn (x, y) =>
              let
                val rx = toR x
                val ry = toR y
              in
                if Real.isNan rx andalso Real.isNan ry then equalNan
                else if Real.isNan rx orelse Real.isNan ry then false
                else if Real.isFinite rx andalso Real.isFinite ry then
                  Real.abs (rx - ry) <= atol + rtol * Real.abs ry
                else
                  Real.== (rx, ry)
              end) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "isClose: unsupported")
      else if D.isComplex id then
        case D.toC128Opt dt of
          SOME toC =>
            map2 TensorDtype.bool (fn (x, y) =>
              let
                val {re = xr, im = xi} = toC x
                val {re = yr, im = yi} = toC y
                val xn = Real.isNan xr orelse Real.isNan xi
                val yn = Real.isNan yr orelse Real.isNan yi
              in
                if xn andalso yn then equalNan
                else if xn orelse yn then false
                else if Real.isFinite xr andalso Real.isFinite xi andalso Real.isFinite yr andalso Real.isFinite yi then
                  cHypot (xr - yr, xi - yi) <= atol + rtol * cHypot (yr, yi)
                else
                  Real.== (xr, yr) andalso Real.== (xi, yi)
              end) (a, b)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "isClose: unsupported")
      else if D.isInt id then
        case D.toIntInfOpt dt of
          SOME toZ =>
            map2 TensorDtype.bool (fn (x, y) =>
              let
                val zx = toZ x
                val zy = toZ y
              in
                if zx = zy then true
                else
                  Real.fromLargeInt (IntInf.abs (IntInf.- (zx, zy)))
                  <= atol + rtol * Real.fromLargeInt (IntInf.abs zy)
              end) (a, b)
        | NONE => eq (a, b)
      else if id = D.Rational then
        case D.toRationalOpt dt of
          SOME toQ =>
            map2 TensorDtype.bool (fn (x, y) =>
              let
                val qx = toQ x
                val qy = toQ y
              in
                if qx = qy then true
                else
                  Rational.toReal (Rational.abs (Rational.- (qx, qy)))
                  <= atol + rtol * Rational.toReal (Rational.abs qy)
              end) (a, b)
        | NONE => eq (a, b)
      else if id = D.Bool then
        case D.toRealOpt dt of
          SOME toR =>
            map2 TensorDtype.bool (fn (x, y) =>
              Real.abs (toR x - toR y) <= atol + rtol * Real.abs (toR y)) (a, b)
        | NONE => eq (a, b)
      else
        case D.fieldOps dt of
          SOME {abs = SOME absFn, ring, ...} =>
            map2 TensorDtype.bool (fn (x, y) =>
              absFn (#sub ring (x, y)) <= atol + rtol * absFn y) (a, b)
        | _ => eq (a, b)
    end

  fun allClose opts (a : 'a t, b : 'a t) : bool =
    let
      val m = isClose opts (a, b)
      val v = I.toVector m
      val n = Vector.length v
      fun loop i =
        if i >= n then true
        else Vector.sub (v, i) andalso loop (i + 1)
    in
      loop 0
    end

  fun isNan (x : 'a t) : mask =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR => map TensorDtype.bool (Real.isNan o toR) x
        | NONE => I.zeros TensorDtype.bool (I.shape x)
      else if D.isComplex id then
        case D.toC128Opt dt of
          SOME toC => map TensorDtype.bool (fn z => let val {re, im} = toC z in Real.isNan re orelse Real.isNan im end) x
        | NONE => I.zeros TensorDtype.bool (I.shape x)
      else I.zeros TensorDtype.bool (I.shape x)
    end

  fun isInf (x : 'a t) : mask =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR => map TensorDtype.bool (fn v => let val r = toR v in not (Real.isFinite r) andalso not (Real.isNan r) end) x
        | NONE => I.zeros TensorDtype.bool (I.shape x)
      else if D.isComplex id then
        case D.toC128Opt dt of
          SOME toC => map TensorDtype.bool (fn z =>
            let val {re, im} = toC z
                val reInf = not (Real.isFinite re) andalso not (Real.isNan re)
                val imInf = not (Real.isFinite im) andalso not (Real.isNan im)
            in reInf orelse imInf end) x
        | NONE => I.zeros TensorDtype.bool (I.shape x)
      else I.zeros TensorDtype.bool (I.shape x)
    end

  fun isFinite (x : 'a t) : mask =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR => map TensorDtype.bool (Real.isFinite o toR) x
        | NONE => I.full TensorDtype.bool (I.shape x, true)
      else if D.isComplex id then
        case D.toC128Opt dt of
          SOME toC => map TensorDtype.bool (fn z => let val {re, im} = toC z in Real.isFinite re andalso Real.isFinite im end) x
        | NONE => I.full TensorDtype.bool (I.shape x, true)
      else I.full TensorDtype.bool (I.shape x, true)
    end

  (* ---- Logical & Bitwise ---- *)

  fun logicalAnd (a : mask, b : mask) : mask = map2 TensorDtype.bool (fn (x, y) => x andalso y) (a, b)
  fun logicalOr (a : mask, b : mask) : mask = map2 TensorDtype.bool (fn (x, y) => x orelse y) (a, b)
  fun logicalXor (a : mask, b : mask) : mask = map2 TensorDtype.bool (fn (x, y) => x <> y) (a, b)
  fun logicalNot (x : mask) : mask = map TensorDtype.bool not x

  fun wrapSigned (bits : int, z : IntInf.int) : IntInf.int =
    let
      val m = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
      val half = IntInf.<< (IntInf.fromInt 1, Word.fromInt (bits - 1))
      val u = IntInf.mod (z, m)
    in
      if IntInf.>= (u, half) then IntInf.- (u, m) else u
    end

  fun wrapUnsigned (bits : int, z : IntInf.int) : IntInf.int =
    let
      val m = IntInf.<< (IntInf.fromInt 1, Word.fromInt bits)
    in
      IntInf.mod (z, m)
    end

  fun bitBinOp (opName : string, fnInf : IntInf.int * IntInf.int -> IntInf.int,
                fnBool : bool * bool -> bool) (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype (opName, a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if id = D.Bool then
        case (D.toBoolOpt dt, D.fromBoolOpt dt) of
          (SOME toB, SOME fromB) => map2 dt (fn (x, y) => fromB (fnBool (toB x, toB y))) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported")
      else if D.isInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) =>
            map2 dt (fn (x, y) =>
              let
                val raw = fnInf (toZ x, toZ y)
                val res =
                  case bitMaskFor id of
                    NONE => raw
                  | SOME bw =>
                      if D.isSignedInt id then wrapSigned (IntInf.toInt bw, raw)
                      else wrapUnsigned (IntInf.toInt bw, raw)
              in
                fromZ res
              end) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported int")
      else TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported dtype " ^ D.name dt)
    end

  fun bitAnd pair = bitBinOp ("bitAnd", IntInf.andb, fn (x, y) => x andalso y) pair
  fun bitOr pair = bitBinOp ("bitOr", IntInf.orb, fn (x, y) => x orelse y) pair
  fun bitXor pair = bitBinOp ("bitXor", IntInf.xorb, fn (x, y) => x <> y) pair

  fun bitNot (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if id = D.Bool then
        case (D.toBoolOpt dt, D.fromBoolOpt dt) of
          (SOME toB, SOME fromB) => map dt (fromB o not o toB) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "bitNot: unsupported")
      else if D.isInt id then
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) =>
            map dt (fn v =>
              let
                val raw = IntInf.notb (toZ v)
                val res =
                  case bitMaskFor id of
                    NONE => raw
                  | SOME bw =>
                      if D.isSignedInt id then wrapSigned (IntInf.toInt bw, raw)
                      else wrapUnsigned (IntInf.toInt bw, raw)
              in fromZ res end) x
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "bitNot: unsupported int")
      else TensorError.fail (TensorError.UnsupportedDtype, "bitNot: unsupported dtype " ^ D.name dt)
    end

  fun shiftL (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("shiftL", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if not (D.isInt id) then
        TensorError.fail (TensorError.UnsupportedDtype, "shiftL: unsupported dtype " ^ D.name dt)
      else
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) =>
            map2 dt (fn (x, y) =>
              let
                val s = toZ y
                val () =
                  if IntInf.< (s, IntInf.fromInt 0) then
                    TensorError.fail (TensorError.InvalidStride, "bit shift count cannot be negative")
                  else ()
              in
                case bitMaskFor id of
                  NONE =>
                    let val xv = toZ x
                    in
                      if xv = IntInf.fromInt 0 orelse s = IntInf.fromInt 0 then fromZ xv
                      else
                        let val curBits = IntInf.fromInt (IntInf.log2 (IntInf.abs xv))
                        in
                          if IntInf.> (s, maxIntInfBits) orelse IntInf.> (IntInf.+ (curBits, s), maxIntInfBits) then
                            TensorError.fail (TensorError.LimitExceeded, "shiftL: IntInf result exceeds bit limit")
                          else
                            (fromZ (IntInf.<< (xv, Word.fromInt (IntInf.toInt s)))
                             handle Size =>
                               TensorError.fail (TensorError.LimitExceeded, "shiftL: IntInf result exceeds runtime bit limit"))
                        end
                    end
                | SOME bw =>
                    let val bwi = IntInf.toInt bw
                    in
                      if IntInf.>= (s, bw) then fromZ (IntInf.fromInt 0)
                      else
                        let val raw = IntInf.<< (toZ x, Word.fromInt (IntInf.toInt s))
                        in fromZ (if D.isSignedInt id then wrapSigned (bwi, raw) else wrapUnsigned (bwi, raw)) end
                    end
              end) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "shiftL: unsupported int")
    end

  fun shiftR (a : 'a t, b : 'a t) : 'a t =
    let
      val () = checkPairDtype ("shiftR", a, b)
      val dt = I.dtype a
      val id = D.id dt
    in
      if not (D.isInt id) then
        TensorError.fail (TensorError.UnsupportedDtype, "shiftR: unsupported dtype " ^ D.name dt)
      else
        case (D.toIntInfOpt dt, D.fromIntInfOpt dt) of
          (SOME toZ, SOME fromZ) =>
            map2 dt (fn (x, y) =>
              let
                val s = toZ y
                val () =
                  if IntInf.< (s, IntInf.fromInt 0) then
                    TensorError.fail (TensorError.InvalidStride, "bit shift count cannot be negative")
                  else ()
                val xv = toZ x
              in
                case bitMaskFor id of
                  NONE =>
                    if xv = IntInf.fromInt 0 orelse s = IntInf.fromInt 0 then fromZ xv
                    else
                      let val maxBits = IntInf.fromInt (IntInf.log2 (IntInf.abs xv) + 1)
                      in
                        if IntInf.> (s, maxBits) then
                          fromZ (if IntInf.< (xv, IntInf.fromInt 0) then IntInf.fromInt ~1 else IntInf.fromInt 0)
                        else fromZ (IntInf.~>> (xv, Word.fromInt (IntInf.toInt s)))
                      end
                | SOME bw =>
                    if IntInf.>= (s, bw) then
                      fromZ (if D.isSignedInt id andalso IntInf.< (xv, IntInf.fromInt 0) then IntInf.fromInt ~1
                             else IntInf.fromInt 0)
                    else fromZ (IntInf.~>> (xv, Word.fromInt (IntInf.toInt s)))
              end) (a, b)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "shiftR: unsupported int")
    end

  (* ---- Pairwise Summation & Axis Reduction Helpers ---- *)

  val pairwiseBlock : int = 128

  fun pairwiseSumRealVec (v : RealVector.vector, lo : int, hi : int) : real =
    let
      val len = hi - lo
    in
      if len <= 0 then 0.0
      else if len <= pairwiseBlock then
        let
          fun loop (i, acc) =
            if i >= hi then acc else loop (i + 1, acc + RealVector.sub (v, i))
        in
          loop (lo, 0.0)
        end
      else
        let
          val mid = lo + Int.div (len, 2)
        in
          pairwiseSumRealVec (v, lo, mid) + pairwiseSumRealVec (v, mid, hi)
        end
    end

  fun pairwiseSumRealArr (a : RealArray.array, lo : int, hi : int) : real =
    let
      val len = hi - lo
    in
      if len <= 0 then 0.0
      else if len <= pairwiseBlock then
        let
          fun loop (i, acc) =
            if i >= hi then acc else loop (i + 1, acc + RealArray.sub (a, i))
        in
          loop (lo, 0.0)
        end
      else
        let
          val mid = lo + Int.div (len, 2)
        in
          pairwiseSumRealArr (a, lo, mid) + pairwiseSumRealArr (a, mid, hi)
        end
    end

  fun pairwiseSumRealFn (n : int, getAt : int -> real) : real =
    if n <= 0 then 0.0
    else if n <= pairwiseBlock then
      let
        fun loop (i, acc) = if i >= n then acc else loop (i + 1, acc + getAt i)
      in
        loop (0, 0.0)
      end
    else
      let
        fun recSum (lo, hi) =
          if hi - lo <= pairwiseBlock then
            let
              fun loop (i, acc) = if i >= hi then acc else loop (i + 1, acc + getAt i)
            in
              loop (lo, 0.0)
            end
          else
            let val mid = lo + Int.div (hi - lo, 2)
            in recSum (lo, mid) + recSum (mid, hi) end
      in
        recSum (0, n)
      end

  fun planReduction (rk : int, axesOpt : int list option, keepdims : bool)
    : {reduceAxes : bool array, keepAxes : int list, redAxes : int list, outShape : int list} =
    let
      val redFlag = Array.array (rk, false)
      val () =
        case axesOpt of
          NONE => Array.modify (fn _ => true) redFlag
        | SOME axList =>
            List.app (fn a =>
              let val na = I.normAxis (rk, a)
              in
                if Array.sub (redFlag, na) then
                  TensorError.fail (TensorError.InvalidAxis, "duplicate axis in reduction: " ^ Int.toString a)
                else Array.update (redFlag, na, true)
              end) axList
      fun collect (i, ks, rs) =
        if i >= rk then (List.rev ks, List.rev rs)
        else if Array.sub (redFlag, i) then collect (i + 1, ks, i :: rs)
        else collect (i + 1, i :: ks, rs)
      val (keepAxes, redAxes) = collect (0, [], [])
      val _ = keepAxes
      val _ = redAxes
    in
      {reduceAxes = redFlag, keepAxes = keepAxes, redAxes = redAxes, outShape = []}
    end

  fun reduceSliceRunner (x : 'a t, axesOpt : int list option, keepdims : bool,
                         outDt : 'b TensorDtype.dtype,
                         reduceSlice : int * (int -> 'a) -> 'b) : 'b t =
    let
      val rk = I.rank x
      val shp = I.shape x
      val shpV = Vector.fromList shp
      val strV = Vector.fromList (I.strides x)
      val xOff = I.offset x
      val st = I.store x
      val dt = I.dtype x
      val {reduceAxes, keepAxes, redAxes, ...} = planReduction (rk, axesOpt, keepdims)
      val outShp =
        if keepdims then List.tabulate (rk, fn i => if Array.sub (reduceAxes, i) then 1 else Vector.sub (shpV, i))
        else List.map (fn i => Vector.sub (shpV, i)) keepAxes
      val outSize = I.validateShape outShp
      val sliceShape = List.map (fn i => Vector.sub (shpV, i)) redAxes
      val sliceSize = List.foldl op * 1 sliceShape
    in
      if outSize = 0 then I.zeros outDt outShp
      else if null redAxes then
        (* No axes reduced: copy mapped elements *)
        map outDt (fn v => reduceSlice (1, fn _ => v)) (if keepdims then x else x)
      else
        let
          val outM = I.mutZeros outDt outShp
          val ms = I.mutStore outM
          val keepLen = List.length keepAxes
          val keepShpV = Vector.fromList (List.map (fn i => Vector.sub (shpV, i)) keepAxes)
          val keepStrV = Vector.fromList (List.map (fn i => Vector.sub (strV, i)) keepAxes)
          val redStrs = List.map (fn i => Vector.sub (strV, i)) redAxes
          val linearStepOpt : int option =
            if sliceSize = 0 then SOME 0
            else
              case (sliceShape, redStrs) of
                ([_], [s]) => SOME s
              | _ =>
                  let
                    fun findBase ([], []) = NONE
                      | findBase (d :: ds, s :: ss) =
                          if d <= 1 then findBase (ds, ss) else SOME (s, d, ds, ss)
                      | findBase _ = NONE
                  in
                    case findBase (List.rev sliceShape, List.rev redStrs) of
                      NONE => SOME 0
                    | SOME (step, d0, ds, ss) =>
                        let
                          fun chk ([], [], _) = SOME step
                            | chk (d :: ds', s :: ss', expS) =
                                if d <= 1 then chk (ds', ss', expS)
                                else if IntInf.fromInt s = expS then
                                  chk (ds', ss', IntInf.* (expS, IntInf.fromInt d))
                                else NONE
                            | chk _ = NONE
                        in
                          chk (ds, ss, IntInf.* (IntInf.fromInt step, IntInf.fromInt d0))
                        end
                  end
          val kCoords = Array.array (keepLen, 0)
          fun bumpK k =
            if k < 0 then ()
            else
              let val next = Array.sub (kCoords, k) + 1
              in
                if next < Vector.sub (keepShpV, k) then Array.update (kCoords, k, next)
                else (Array.update (kCoords, k, 0); bumpK (k - 1))
              end
          fun kPos (k, acc) =
            if k >= keepLen then acc
            else kPos (k + 1, acc + Array.sub (kCoords, k) * Vector.sub (keepStrV, k))
          val () =
            case linearStepOpt of
              SOME step =>
                let
                  fun loopOut oi =
                    if oi >= outSize then ()
                    else
                      let
                        val base = kPos (0, xOff)
                        val v = reduceSlice (sliceSize, fn j => D.subVec dt (st, base + j * step))
                      in
                        D.updateArr outDt (ms, oi, v);
                        bumpK (keepLen - 1);
                        loopOut (oi + 1)
                      end
                in
                  loopOut 0
                end
            | NONE =>
                let
                  val redLen = List.length redAxes
                  val redShpV = Vector.fromList sliceShape
                  val redStrV = Vector.fromList redStrs
                  val arr = Array.array (sliceSize, 0)
                  val rCoords = Array.array (redLen, 0)
                  fun bumpR k =
                    if k < 0 then ()
                    else
                      let val next = Array.sub (rCoords, k) + 1
                      in
                        if next < Vector.sub (redShpV, k) then Array.update (rCoords, k, next)
                        else (Array.update (rCoords, k, 0); bumpR (k - 1))
                      end
                  fun fillR i =
                    if i >= sliceSize then ()
                    else
                      let
                        fun pos (k, acc) =
                          if k >= redLen then acc
                          else pos (k + 1, acc + Array.sub (rCoords, k) * Vector.sub (redStrV, k))
                      in
                        Array.update (arr, i, pos (0, 0));
                        bumpR (redLen - 1);
                        fillR (i + 1)
                      end
                  val () = fillR 0
                  val redOffsets = Array.vector arr
                  fun loopOut oi =
                    if oi >= outSize then ()
                    else
                      let
                        val base = kPos (0, xOff)
                        val v = reduceSlice (sliceSize, fn j => D.subVec dt (st, base + Vector.sub (redOffsets, j)))
                      in
                        D.updateArr outDt (ms, oi, v);
                        bumpK (keepLen - 1);
                        loopOut (oi + 1)
                      end
                in
                  loopOut 0
                end
        in
          I.mutFreeze outM
        end
    end

  fun sum {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if id = D.F64 andalso not (Option.isSome axes) andalso I.isCContiguous x then
        (case (I.store x, D.fromRealOpt dt) of
           (D.SReal64 v, SOME fromR) =>
             let
               val total = pairwiseSumRealVec (v, I.offset x, I.offset x + I.size x)
               val outShp = if keepdims then List.map (fn _ => 1) (I.shape x) else []
             in
               I.full dt (outShp, fromR total)
             end
         | _ =>
             case (D.toRealOpt dt, D.fromRealOpt dt) of
               (SOME toR, SOME fromR) =>
                 reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
                   fromR (pairwiseSumRealFn (n, toR o getAt)))
             | _ => TensorError.fail (TensorError.UnsupportedDtype, "sum: unsupported"))
      else if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              fromR (pairwiseSumRealFn (n, toR o getAt)))
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "sum: unsupported")
      else if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                val re = pairwiseSumRealFn (n, fn i => #re (toC (getAt i)))
                val im = pairwiseSumRealFn (n, fn i => #im (toC (getAt i)))
              in fromC {re = re, im = im} end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "sum: unsupported complex")
      else
        case D.ringOps dt of
          SOME rops =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                fun loop (i, acc) = if i >= n then acc else loop (i + 1, #add rops (acc, getAt i))
              in loop (0, #zero rops) end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "sum: unsupported dtype " ^ D.name dt)
    end

  fun prod {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
    in
      case D.ringOps dt of
        SOME rops =>
          reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
            let
              fun loop (i, acc) = if i >= n then acc else loop (i + 1, #mul rops (acc, getAt i))
            in loop (0, #one rops) end)
      | NONE => TensorError.fail (TensorError.UnsupportedDtype, "prod: unsupported dtype " ^ D.name dt)
    end

  fun mean {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then fromR nanVal
              else fromR (pairwiseSumRealFn (n, toR o getAt) / Real.fromInt n))
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "mean: unsupported")
      else if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then fromC {re = nanVal, im = nanVal}
              else
                let
                  val dn = Real.fromInt n
                  val re = pairwiseSumRealFn (n, fn i => #re (toC (getAt i))) / dn
                  val im = pairwiseSumRealFn (n, fn i => #im (toC (getAt i))) / dn
                in fromC {re = re, im = im} end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "mean: unsupported complex")
      else if id = D.Rational then
        case (D.toRationalOpt dt, D.fromRationalOpt dt) of
          (SOME toQ, SOME fromQ) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "mean of empty rational slice")
              else
                let
                  fun loop (i, acc) = if i >= n then acc else loop (i + 1, Rational.+ (acc, toQ (getAt i)))
                in fromQ (Rational./ (loop (0, Rational.zero), Rational.fromInt n)) end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "mean: unsupported")
      else TensorError.fail (TensorError.UnsupportedDtype, "mean: unsupported dtype " ^ D.name dt)
    end

  fun variance {axes, keepdims, ddof} (x : 'a t) : 'a t =
    let
      val () = if ddof < 0 then TensorError.fail (TensorError.InvalidShape, "variance: negative ddof") else ()
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                val denom = n - ddof
              in
                if n = 0 orelse denom <= 0 then fromR nanVal
                else
                  let
                    val vals = RealArray.tabulate (n, toR o getAt)
                    val mu = pairwiseSumRealArr (vals, 0, n) / Real.fromInt n
                    val sq = RealArray.tabulate (n, fn i => let val d = RealArray.sub (vals, i) - mu in d * d end)
                  in
                    fromR (pairwiseSumRealArr (sq, 0, n) / Real.fromInt denom)
                  end
              end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "variance: unsupported")
      else TensorError.fail (TensorError.UnsupportedDtype, "variance: unsupported dtype " ^ D.name dt)
    end

  fun std {axes, keepdims, ddof} (x : 'a t) : 'a t =
    sqrt (variance {axes = axes, keepdims = keepdims, ddof = ddof} x)

  fun min {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "min: zero-size reduction slice")
              else
                let
                  fun loop (i, acc, rAcc) =
                    if i >= n then acc
                    else
                      let
                        val v = getAt i
                        val rv = toR v
                      in
                        if Real.isNan rAcc then acc
                        else if Real.isNan rv then v
                        else if rv < rAcc then loop (i + 1, v, rv)
                        else loop (i + 1, acc, rAcc)
                      end
                  val v0 = getAt 0
                in
                  loop (1, v0, toR v0)
                end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "min: unsupported")
      else
        case D.ordOps dt of
          SOME oop =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "min: zero-size reduction slice")
              else
                let
                  val cmp = #compare oop
                  fun loop (i, acc) =
                    if i >= n then acc
                    else let val v = getAt i in loop (i + 1, if cmp (v, acc) = LESS then v else acc) end
                in loop (1, getAt 0) end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "min: unordered dtype " ^ D.name dt)
    end

  fun max {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "max: zero-size reduction slice")
              else
                let
                  fun loop (i, acc, rAcc) =
                    if i >= n then acc
                    else
                      let
                        val v = getAt i
                        val rv = toR v
                      in
                        if Real.isNan rAcc then acc
                        else if Real.isNan rv then v
                        else if rv > rAcc then loop (i + 1, v, rv)
                        else loop (i + 1, acc, rAcc)
                      end
                  val v0 = getAt 0
                in
                  loop (1, v0, toR v0)
                end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "max: unsupported")
      else
        case D.ordOps dt of
          SOME oop =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "max: zero-size reduction slice")
              else
                let
                  val cmp = #compare oop
                  fun loop (i, acc) =
                    if i >= n then acc
                    else let val v = getAt i in loop (i + 1, if cmp (v, acc) = GREATER then v else acc) end
                in loop (1, getAt 0) end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "max: unordered dtype " ^ D.name dt)
    end

  fun argMinMax (isMax : bool) {axis : int option, keepdims : bool} (x : 'a t) : i64 =
    let
      val dt = I.dtype x
      val id = D.id dt
      val axesOpt = Option.map (fn ax => [ax]) axis
      val wantOrder = if isMax then GREATER else LESS
    in
      if D.isFloat id then
        case D.toRealOpt dt of
          SOME toR =>
            reduceSliceRunner (x, axesOpt, keepdims, TensorDtype.i64, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "argmin/argmax: empty reduction slice")
              else
                let
                  fun loop (i, bestI, bestR) =
                    if i >= n then Int64.fromInt bestI
                    else if Real.isNan bestR then Int64.fromInt bestI
                    else
                      let val rv = toR (getAt i)
                      in
                        if Real.isNan rv then Int64.fromInt i
                        else if (if isMax then rv > bestR else rv < bestR) then loop (i + 1, i, rv)
                        else loop (i + 1, bestI, bestR)
                      end
                in loop (1, 0, toR (getAt 0)) end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "argmin/argmax: unsupported")
      else
        case D.ordOps dt of
          SOME oop =>
            reduceSliceRunner (x, axesOpt, keepdims, TensorDtype.i64, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "argmin/argmax: empty reduction slice")
              else
                let
                  val cmp = #compare oop
                  fun loop (i, bestI, bestV) =
                    if i >= n then Int64.fromInt bestI
                    else
                      let val v = getAt i
                      in if cmp (v, bestV) = wantOrder then loop (i + 1, i, v) else loop (i + 1, bestI, bestV) end
                in loop (1, 0, getAt 0) end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "argmin/argmax: unordered dtype " ^ D.name dt)
    end

  fun argmin opts x = argMinMax false opts x
  fun argmax opts x = argMinMax true opts x

  fun all {axes, keepdims} (m : mask) : mask =
    reduceSliceRunner (m, axes, keepdims, TensorDtype.bool, fn (n, getAt) =>
      let fun loop i = if i >= n then true else getAt i andalso loop (i + 1)
      in loop 0 end)

  fun any {axes, keepdims} (m : mask) : mask =
    reduceSliceRunner (m, axes, keepdims, TensorDtype.bool, fn (n, getAt) =>
      let fun loop i = if i >= n then false else getAt i orelse loop (i + 1)
      in loop 0 end)

  fun nanSum {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              fromR (pairwiseSumRealFn (n, fn i => let val r = toR (getAt i) in if Real.isNan r then 0.0 else r end)))
        | _ => sum {axes = axes, keepdims = keepdims} x
      else if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                val re = pairwiseSumRealFn (n, fn i =>
                  let val {re = r, im = im} = toC (getAt i)
                  in if Real.isNan r orelse Real.isNan im then 0.0 else r end)
                val im = pairwiseSumRealFn (n, fn i =>
                  let val {re = r, im = im} = toC (getAt i)
                  in if Real.isNan r orelse Real.isNan im then 0.0 else im end)
              in fromC {re = re, im = im} end)
        | _ => sum {axes = axes, keepdims = keepdims} x
      else sum {axes = axes, keepdims = keepdims} x
    end

  fun nanMean {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                val buf = RealArray.array (n, 0.0)
                fun collect (i, cnt) =
                  if i >= n then cnt
                  else
                    let val r = toR (getAt i)
                    in
                      if Real.isNan r then collect (i + 1, cnt)
                      else (RealArray.update (buf, cnt, r); collect (i + 1, cnt + 1))
                    end
                val cnt = collect (0, 0)
              in
                if cnt = 0 then fromR nanVal
                else fromR (pairwiseSumRealArr (buf, 0, cnt) / Real.fromInt cnt)
              end)
        | _ => mean {axes = axes, keepdims = keepdims} x
      else if D.isComplex id then
        case (D.toC128Opt dt, D.fromC128Opt dt) of
          (SOME toC, SOME fromC) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                val reBuf = RealArray.array (n, 0.0)
                val imBuf = RealArray.array (n, 0.0)
                fun collect (i, cnt) =
                  if i >= n then cnt
                  else
                    let val {re, im} = toC (getAt i)
                    in
                      if Real.isNan re orelse Real.isNan im then collect (i + 1, cnt)
                      else
                        (RealArray.update (reBuf, cnt, re);
                         RealArray.update (imBuf, cnt, im);
                         collect (i + 1, cnt + 1))
                    end
                val cnt = collect (0, 0)
              in
                if cnt = 0 then fromC {re = nanVal, im = nanVal}
                else
                  let val d = Real.fromInt cnt
                  in fromC {re = pairwiseSumRealArr (reBuf, 0, cnt) / d,
                            im = pairwiseSumRealArr (imBuf, 0, cnt) / d} end
              end)
        | _ => mean {axes = axes, keepdims = keepdims} x
      else mean {axes = axes, keepdims = keepdims} x
    end

  fun nanMin {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "nanMin: zero-size reduction slice")
              else
                let
                  fun loop (i, found, best) =
                    if i >= n then (if found then fromR best else fromR nanVal)
                    else
                      let val r = toR (getAt i)
                      in
                        if Real.isNan r then loop (i + 1, found, best)
                        else if not found orelse r < best then loop (i + 1, true, r)
                        else loop (i + 1, found, best)
                      end
                in loop (0, false, 0.0) end)
        | _ => min {axes = axes, keepdims = keepdims} x
      else min {axes = axes, keepdims = keepdims} x
    end

  fun nanMax {axes, keepdims} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then TensorError.fail (TensorError.InvalidShape, "nanMax: zero-size reduction slice")
              else
                let
                  fun loop (i, found, best) =
                    if i >= n then (if found then fromR best else fromR nanVal)
                    else
                      let val r = toR (getAt i)
                      in
                        if Real.isNan r then loop (i + 1, found, best)
                        else if not found orelse r > best then loop (i + 1, true, r)
                        else loop (i + 1, found, best)
                      end
                in loop (0, false, 0.0) end)
        | _ => max {axes = axes, keepdims = keepdims} x
      else max {axes = axes, keepdims = keepdims} x
    end

  fun nanVar {axes, keepdims, ddof} (x : 'a t) : 'a t =
    let
      val () = if ddof < 0 then TensorError.fail (TensorError.InvalidShape, "nanVar: negative ddof") else ()
      val dt = I.dtype x
      val id = D.id dt
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              let
                val buf = RealArray.array (n, 0.0)
                fun collect (i, cnt) =
                  if i >= n then cnt
                  else
                    let val r = toR (getAt i)
                    in
                      if Real.isNan r then collect (i + 1, cnt)
                      else (RealArray.update (buf, cnt, r); collect (i + 1, cnt + 1))
                    end
                val cnt = collect (0, 0)
                val denom = cnt - ddof
              in
                if cnt = 0 orelse denom <= 0 then fromR nanVal
                else
                  let
                    val mu = pairwiseSumRealArr (buf, 0, cnt) / Real.fromInt cnt
                    val sq = RealArray.tabulate (cnt, fn i => let val d = RealArray.sub (buf, i) - mu in d * d end)
                  in
                    fromR (pairwiseSumRealArr (sq, 0, cnt) / Real.fromInt denom)
                  end
              end)
        | _ => variance {axes = axes, keepdims = keepdims, ddof = ddof} x
      else variance {axes = axes, keepdims = keepdims, ddof = ddof} x
    end

  fun nanStd {axes, keepdims, ddof} (x : 'a t) : 'a t =
    sqrt (nanVar {axes = axes, keepdims = keepdims, ddof = ddof} x)

  (* ---- Axis Scan / Transform Runner ---- *)

  fun axisLineRunner (x : 'a t, axis : int, outDt : 'b TensorDtype.dtype,
                      outAxisLen : int,
                      processLine : int * (int -> 'a) * (int * 'b -> unit) -> unit) : 'b t =
    let
      val rk = I.rank x
      val ax = I.normAxis (rk, axis)
      val shp = I.shape x
      val shpV = Vector.fromList shp
      val strV = Vector.fromList (I.strides x)
      val dAx = Vector.sub (shpV, ax)
      val sAx = Vector.sub (strV, ax)
      val outShp = List.tabulate (rk, fn i => if i = ax then outAxisLen else Vector.sub (shpV, i))
      val outSize = I.validateShapeForDtype (outDt, outShp)
      val dt = I.dtype x
    in
      if outSize = 0 then I.zeros outDt outShp
      else
        let
          val otherAxes = List.filter (fn i => i <> ax) (List.tabulate (rk, fn i => i))
          val oLen = List.length otherAxes
          val oShpV = Vector.fromList (List.map (fn i => Vector.sub (shpV, i)) otherAxes)
          val oStrV = Vector.fromList (List.map (fn i => Vector.sub (strV, i)) otherAxes)
          val outM = I.mutZeros outDt outShp
          val ms = I.mutStore outM
          val outStrV = Vector.fromList (I.mutStrides outM)
          val outAxStr = Vector.sub (outStrV, ax)
          val oOutStrV = Vector.fromList (List.map (fn i => Vector.sub (outStrV, i)) otherAxes)
          val st = I.store x
          val xOff = I.offset x
          val nLines = List.foldl op * 1 (List.map (fn i => Vector.sub (shpV, i)) otherAxes)
          val coords = Array.array (oLen, 0)
          fun bump k =
            if k < 0 then ()
            else
              let val next = Array.sub (coords, k) + 1
              in
                if next < Vector.sub (oShpV, k) then Array.update (coords, k, next)
                else (Array.update (coords, k, 0); bump (k - 1))
              end
          fun loop l =
            if l >= nLines then ()
            else
              let
                fun bases (k, sAcc, dAcc) =
                  if k >= oLen then (sAcc, dAcc)
                  else
                    let val c = Array.sub (coords, k)
                    in bases (k + 1, sAcc + c * Vector.sub (oStrV, k), dAcc + c * Vector.sub (oOutStrV, k)) end
                val (sBase, dBase) = bases (0, xOff, 0)
                val () = processLine (dAx,
                  fn j => D.subVec dt (st, sBase + j * sAx),
                  fn (j, v) => D.updateArr outDt (ms, dBase + j * outAxStr, v))
              in
                bump (oLen - 1);
                loop (l + 1)
              end
          val () = loop 0
        in
          I.mutFreeze outM
        end
    end

  (* ---- Shared ML Helpers: logsumexp, softmax, logSoftmax ---- *)

  fun logsumexp {axes : int list option, keepdims : bool} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
    in
      if not (D.isFloat id) then
        TensorError.fail (TensorError.UnsupportedDtype, "logsumexp: requires float dtype, got " ^ D.name dt)
      else
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            reduceSliceRunner (x, axes, keepdims, dt, fn (n, getAt) =>
              if n = 0 then fromR Real.negInf
              else
                let
                  val vals = RealArray.tabulate (n, toR o getAt)
                  fun findMax (i, mx) =
                    if i >= n then mx
                    else if Real.isNan mx then mx
                    else
                      let val v = RealArray.sub (vals, i)
                      in if Real.isNan v then v else findMax (i + 1, Real.max (mx, v)) end
                  val m = findMax (1, RealArray.sub (vals, 0))
                in
                  if Real.isNan m then fromR m
                  else if not (Real.isFinite m) then
                    if m < 0.0 then fromR Real.negInf (* all -inf *)
                    else fromR Real.posInf
                  else
                    let
                      val exps = RealArray.tabulate (n, fn i => Math.exp (RealArray.sub (vals, i) - m))
                      val s = pairwiseSumRealArr (exps, 0, n)
                    in
                      fromR (m + Math.ln s)
                    end
                end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "logsumexp: unsupported")
    end

  fun softmax {axis : int} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
    in
      if not (D.isFloat id) then
        TensorError.fail (TensorError.UnsupportedDtype, "softmax: requires float dtype")
      else if dAx = 0 orelse I.size x = 0 then
        I.zeros dt (I.shape x)
      else
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            axisLineRunner (x, ax, dt, dAx, fn (n, getAt, setAt) =>
              let
                val vals = RealArray.tabulate (n, toR o getAt)
                fun findMax (i, mx) =
                  if i >= n then mx
                  else if Real.isNan mx then mx
                  else
                    let val v = RealArray.sub (vals, i)
                    in if Real.isNan v then v else findMax (i + 1, Real.max (mx, v)) end
                val m = findMax (1, RealArray.sub (vals, 0))
                val exps = RealArray.tabulate (n, fn i => Math.exp (RealArray.sub (vals, i) - m))
                val denom = pairwiseSumRealArr (exps, 0, n)
                fun wr i =
                  if i >= n then ()
                  else (setAt (i, fromR (RealArray.sub (exps, i) / denom)); wr (i + 1))
              in
                wr 0
              end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "softmax: unsupported")
    end

  fun logSoftmax {axis : int} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
    in
      if not (D.isFloat id) then
        TensorError.fail (TensorError.UnsupportedDtype, "logSoftmax: requires float dtype")
      else if dAx = 0 orelse I.size x = 0 then
        I.zeros dt (I.shape x)
      else
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            axisLineRunner (x, ax, dt, dAx, fn (n, getAt, setAt) =>
              let
                val vals = RealArray.tabulate (n, toR o getAt)
                fun findMax (i, mx) =
                  if i >= n then mx
                  else if Real.isNan mx then mx
                  else
                    let val v = RealArray.sub (vals, i)
                    in if Real.isNan v then v else findMax (i + 1, Real.max (mx, v)) end
                val m = findMax (1, RealArray.sub (vals, 0))
              in
                if Real.isNan m then
                  let fun wr i = if i >= n then () else (setAt (i, fromR m); wr (i + 1))
                  in wr 0 end
                else if not (Real.isFinite m) then
                  let
                    val lse = if m < 0.0 then Real.negInf else Real.posInf
                    fun wr i =
                      if i >= n then ()
                      else (setAt (i, fromR (RealArray.sub (vals, i) - lse)); wr (i + 1))
                  in wr 0 end
                else
                  let
                    val exps = RealArray.tabulate (n, fn i => Math.exp (RealArray.sub (vals, i) - m))
                    val lnS = Math.ln (pairwiseSumRealArr (exps, 0, n))
                    fun wr i =
                      if i >= n then ()
                      else (setAt (i, fromR ((RealArray.sub (vals, i) - m) - lnS)); wr (i + 1))
                  in wr 0 end
              end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "logSoftmax: unsupported")
    end

  fun cumsum {axis : int} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val id = D.id dt
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
    in
      if D.isFloat id then
        case (D.toRealOpt dt, D.fromRealOpt dt) of
          (SOME toR, SOME fromR) =>
            axisLineRunner (x, ax, dt, dAx, fn (n, getAt, setAt) =>
              (* Neumaier compensated cumulative sum *)
              let
                fun loop (i, s, c) =
                  if i >= n then ()
                  else
                    let
                      val xi = toR (getAt i)
                      val t = s + xi
                      val c' =
                        if not (Real.isFinite t) orelse not (Real.isFinite s) orelse not (Real.isFinite xi) then 0.0
                        else if Real.abs s >= Real.abs xi then c + ((s - t) + xi)
                        else c + ((xi - t) + s)
                    in
                      setAt (i, fromR (t + c'));
                      loop (i + 1, t, c')
                    end
              in
                loop (0, 0.0, 0.0)
              end)
        | _ => TensorError.fail (TensorError.UnsupportedDtype, "cumsum: unsupported")
      else
        case D.ringOps dt of
          SOME rops =>
            axisLineRunner (x, ax, dt, dAx, fn (n, getAt, setAt) =>
              let
                fun loop (i, acc) =
                  if i >= n then ()
                  else
                    let val acc' = #add rops (acc, getAt i)
                    in setAt (i, acc'); loop (i + 1, acc') end
              in
                loop (0, #zero rops)
              end)
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "cumsum: unsupported dtype " ^ D.name dt)
    end

  fun cumprod {axis : int} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
    in
      case D.ringOps dt of
        SOME rops =>
          axisLineRunner (x, ax, dt, dAx, fn (n, getAt, setAt) =>
            let
              fun loop (i, acc) =
                if i >= n then ()
                else
                  let val acc' = #mul rops (acc, getAt i)
                  in setAt (i, acc'); loop (i + 1, acc') end
            in
              loop (0, #one rops)
            end)
      | NONE => TensorError.fail (TensorError.UnsupportedDtype, "cumprod: unsupported dtype " ^ D.name dt)
    end

  fun diff {axis : int, n : int} (x : 'a t) : 'a t =
    if n < 0 then TensorError.fail (TensorError.InvalidShape, "diff: order n must be non-negative")
    else if n = 0 then I.copy x
    else
      let
        val dt = I.dtype x
        val _ =
          case D.ringOps dt of
            SOME _ => ()
          | NONE => TensorError.fail (TensorError.UnsupportedDtype, "diff: unsupported dtype " ^ D.name dt)
        val rk = I.rank x
        val ax = I.normAxis (rk, axis)
        val pre = List.tabulate (ax, fn _ => All)
        fun step (cur, 0) = cur
          | step (cur, k) =
              let
                val d = I.dim (cur, ax)
              in
                if d <= 1 then
                  I.zeros dt (List.tabulate (rk, fn i => if i = ax then 0 else I.dim (cur, i)))
                else
                  let
                    val hi = I.slice (cur, pre @ [Range {start = SOME 1, stop = NONE, step = SOME 1}])
                    val lo = I.slice (cur, pre @ [Range {start = SOME 0, stop = SOME (d - 1), step = SOME 1}])
                  in
                    step (sub (hi, lo), k - 1)
                  end
              end
      in
        step (x, n)
      end

  fun norm {kind : norm_kind, axes : int list option, keepdims : bool} (x : 'a t) : f64 =
    let
      val dt = I.dtype x
      val id = D.id dt
      val absAt : ('a -> real) =
        if D.isFloat id then
          (case D.toRealOpt dt of SOME toR => Real.abs o toR | NONE => fn _ => 0.0)
        else if D.isComplex id then
          (case D.toC128Opt dt of SOME toC => (fn z => let val {re, im} = toC z in cHypot (re, im) end) | NONE => fn _ => 0.0)
        else
          TensorError.fail (TensorError.UnsupportedDtype,
            "norm: requires float or complex dtype, got " ^ D.name dt)
    in
      reduceSliceRunner (x, axes, keepdims, TensorDtype.f64, fn (n, getAt) =>
        if n = 0 then 0.0
        else
          case kind of
            NormL1 => pairwiseSumRealFn (n, absAt o getAt)
          | NormInf =>
              let
                fun loop (i, mx) =
                  if i >= n then mx
                  else if Real.isNan mx then mx
                  else
                    let val v = absAt (getAt i)
                    in if Real.isNan v then v else loop (i + 1, Real.max (mx, v)) end
              in loop (1, absAt (getAt 0)) end
          | NormNegInf =>
              let
                fun loop (i, mn) =
                  if i >= n then mn
                  else if Real.isNan mn then mn
                  else
                    let val v = absAt (getAt i)
                    in if Real.isNan v then v else loop (i + 1, Real.min (mn, v)) end
              in loop (1, absAt (getAt 0)) end
          | NormLp p =>
              if Real.== (p, 0.0) then
                Real.fromInt (let fun cnt (i, c) = if i >= n then c else cnt (i + 1, if Real.== (absAt (getAt i), 0.0) then c else c + 1) in cnt (0, 0) end)
              else if not (Real.isFinite p) then
                if Real.isNan p then nanVal
                else if p > 0.0 then
                  let
                    fun lp (i, mx) =
                      if i >= n then mx
                      else if Real.isNan mx then mx
                      else
                        let val v = absAt (getAt i)
                        in if Real.isNan v then v else lp (i + 1, Real.max (mx, v)) end
                  in lp (1, absAt (getAt 0)) end
                else
                  let
                    fun lp (i, mn) =
                      if i >= n then mn
                      else if Real.isNan mn then mn
                      else
                        let val v = absAt (getAt i)
                        in if Real.isNan v then v else lp (i + 1, Real.min (mn, v)) end
                  in lp (1, absAt (getAt 0)) end
              else if p < 0.0 then
                let
                  val mags = RealArray.tabulate (n, absAt o getAt)
                  fun scanNeg (i, hasNan, hasZero, minPos) =
                    if i >= n then (hasNan, hasZero, minPos)
                    else
                      let val v = RealArray.sub (mags, i)
                      in
                        if Real.isNan v then (true, hasZero, minPos)
                        else if Real.== (v, 0.0) then scanNeg (i + 1, hasNan, true, minPos)
                        else if Real.isFinite v then
                          scanNeg (i + 1, hasNan, hasZero,
                            if Real.== (minPos, 0.0) orelse v < minPos then v else minPos)
                        else scanNeg (i + 1, hasNan, hasZero, minPos)
                      end
                  val (hasNan, hasZero, minPos) = scanNeg (0, false, false, 0.0)
                in
                  if hasNan then nanVal
                  else if hasZero then 0.0
                  else if Real.== (minPos, 0.0) then Real.posInf
                  else
                    let
                      val scaled = RealArray.tabulate (n, fn i =>
                        let val v = RealArray.sub (mags, i)
                        in if Real.isFinite v then Math.pow (v / minPos, p) else 0.0 end)
                    in
                      minPos * Math.pow (pairwiseSumRealArr (scaled, 0, n), 1.0 / p)
                    end
                end
              else
                let
                  val mags = RealArray.tabulate (n, absAt o getAt)
                  fun findMax (i, m) =
                    if i >= n then m
                    else if Real.isNan m then m
                    else
                      let val v = RealArray.sub (mags, i)
                      in if Real.isNan v then v else findMax (i + 1, Real.max (m, v)) end
                  val mx = findMax (1, RealArray.sub (mags, 0))
                in
                  if Real.isNan mx orelse not (Real.isFinite mx) orelse Real.== (mx, 0.0) then mx
                  else
                    let
                      val scaled = RealArray.tabulate (n, fn i => Math.pow (RealArray.sub (mags, i) / mx, p))
                    in
                      mx * Math.pow (pairwiseSumRealArr (scaled, 0, n), 1.0 / p)
                    end
                end
          | _ => (* NormL2 or NormFrobenius: overflow-safe Blue/Hammarling scaled SOS *)
              let
                val mags = RealArray.tabulate (n, absAt o getAt)
                fun findMax (i, m) =
                  if i >= n then m
                  else if Real.isNan m then m
                  else
                    let val v = RealArray.sub (mags, i)
                    in if Real.isNan v then v else findMax (i + 1, Real.max (m, v)) end
                val mx = findMax (1, RealArray.sub (mags, 0))
              in
                if Real.isNan mx orelse not (Real.isFinite mx) orelse Real.== (mx, 0.0) then mx
                else
                  let
                    val scaledSq = RealArray.tabulate (n, fn i => let val r = RealArray.sub (mags, i) / mx in r * r end)
                  in
                    mx * Math.sqrt (pairwiseSumRealArr (scaledSq, 0, n))
                  end
              end)
    end

  fun quantile {q : real, axis : int option, keepdims : bool} (x : 'a t) : f64 =
    let
      val () =
        if not (Real.isFinite q) orelse q < 0.0 orelse q > 1.0 then
          TensorError.fail (TensorError.InvalidShape, "quantile: q must be in [0.0, 1.0]")
        else ()
      val dt = I.dtype x
      val () =
        if D.isComplex (D.id dt) then
          TensorError.fail (TensorError.UnsupportedDtype, "quantile: unsupported complex dtype " ^ D.name dt)
        else ()
      val toR =
        case D.toRealOpt dt of
          SOME f => f
        | NONE => TensorError.fail (TensorError.UnsupportedDtype, "quantile: unsupported dtype " ^ D.name dt)
      val axesOpt = Option.map (fn ax => [ax]) axis
    in
      reduceSliceRunner (x, axesOpt, keepdims, TensorDtype.f64, fn (n, getAt) =>
        if n = 0 then TensorError.fail (TensorError.InvalidShape, "quantile: empty slice")
        else
          let
            val arr = Array.tabulate (n, toR o getAt)
            val hasNan = Array.exists Real.isNan arr
          in
            if hasNan then nanVal
            else
              let
                val () = ArraySort.sort Real.compare arr
                val pos = q * Real.fromInt (n - 1)
                val lo = Real.trunc pos
                val hi = if lo + 1 < n then lo + 1 else lo
                val frac = pos - Real.fromInt lo
                val vLo = Array.sub (arr, lo)
                val vHi = Array.sub (arr, hi)
              in
                if Real.== (frac, 0.0) orelse Real.== (vLo, vHi) then vLo
                else if Real.== (frac, 1.0) then vHi
                else
                  let val d = vHi - vLo
                  in if Real.isFinite d then vLo + frac * d else (1.0 - frac) * vLo + frac * vHi end
              end
          end)
    end

  fun trace {offset : int, axis1 : int, axis2 : int} (x : 'a t) : 'a t =
    let
      val d = I.diagonal {offset = offset, axis1 = axis1, axis2 = axis2} x
    in
      sum {axes = SOME [I.rank d - 1], keepdims = false} d
    end

  (* ---- Sorting, Selection & Set Operations ---- *)

  fun makeElementCmp (dt : 'a TensorDtype.dtype, descending : bool) : ('a * 'a -> General.order) =
    if D.isFloat (D.id dt) then
      case D.toRealOpt dt of
        SOME toR =>
          (fn (a, b) =>
            let
              val ra = toR a
              val rb = toR b
              val na = Real.isNan ra
              val nb = Real.isNan rb
            in
              if na andalso nb then EQUAL
              else if na then GREATER
              else if nb then LESS
              else
                let val ord = Real.compare (ra, rb)
                in if descending then (case ord of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else ord end
            end)
      | NONE => TensorError.fail (TensorError.UnsupportedDtype, "sort: unsupported float")
    else
      case D.ordOps dt of
        SOME oop =>
          let val cmp = #compare oop
          in
            if descending then
              (fn (a, b) => case cmp (a, b) of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
            else cmp
          end
      | NONE => TensorError.fail (TensorError.UnsupportedDtype, "sort: unordered dtype " ^ D.name dt)

  fun sort {axis : int, descending : bool} (x : 'a t) : 'a t =
    let
      val dt = I.dtype x
      val cmp = makeElementCmp (dt, descending)
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
    in
      axisLineRunner (x, ax, dt, dAx, fn (n, getAt, setAt) =>
        let
          val arr = Array.tabulate (n, getAt)
          val () = ArraySort.sort cmp arr
          fun wr i = if i >= n then () else (setAt (i, Array.sub (arr, i)); wr (i + 1))
        in
          wr 0
        end)
    end

  fun argsort {axis : int, descending : bool} (x : 'a t) : i64 =
    let
      val dt = I.dtype x
      val cmp = makeElementCmp (dt, descending)
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
    in
      axisLineRunner (x, ax, TensorDtype.i64, dAx, fn (n, getAt, setAt) =>
        let
          val arr = Array.tabulate (n, fn i => (getAt i, i))
          val () = ArraySort.sort (fn ((v1, i1), (v2, i2)) =>
            case cmp (v1, v2) of
              EQUAL => Int.compare (i1, i2)
            | other => other) arr
          fun wr i = if i >= n then () else (setAt (i, Int64.fromInt (#2 (Array.sub (arr, i)))); wr (i + 1))
        in
          wr 0
        end)
    end

  fun topk {axis : int, k : int, largest : bool, sorted : bool} (x : 'a t)
    : {values : 'a t, indices : i64} =
    let
      val dt = I.dtype x
      val cmp = makeElementCmp (dt, largest)
      val ax = I.normAxis (I.rank x, axis)
      val dAx = I.dim (x, ax)
      val () =
        if k < 0 orelse k > dAx then
          TensorError.fail (TensorError.InvalidShape,
            "topk: k=" ^ Int.toString k ^ " out of bounds for axis length " ^ Int.toString dAx)
        else ()
      val rk = I.rank x
      val outShp = List.tabulate (rk, fn i => if i = ax then k else I.dim (x, i))
      val outSize = I.validateShape outShp
    in
      if outSize = 0 then {values = I.zeros dt outShp, indices = I.zeros TensorDtype.i64 outShp}
      else
        let
          val idxAll = argsort {axis = ax, descending = largest} x
          val pre = List.tabulate (ax, fn _ => All)
          val idxK = I.contiguous (I.slice (idxAll, pre @ [Range {start = SOME 0, stop = SOME k, step = SOME 1}]))
          val valsK = gather {axis = ax} (x, idxK)
          val _ = sorted
          val _ = cmp
        in
          {values = valsK, indices = idxK}
        end
    end

  fun partition {axis : int, kth : int} (x : 'a t) : 'a t =
    let
      val ax = I.normAxis (I.rank x, axis)
      val d = I.dim (x, ax)
      val k = if kth < 0 then d + kth else kth
      val () =
        if k < 0 orelse k >= d then
          TensorError.fail (TensorError.OutOfBounds,
            "partition: kth=" ^ Int.toString kth ^ " out of bounds for axis length " ^ Int.toString d)
        else ()
    in
      sort {axis = ax, descending = false} x
    end

  fun searchsorted {side : search_side} (sortedSeq : 'a t, values : 'a t) : i64 =
    let
      val () = checkPairDtype ("searchsorted", sortedSeq, values)
      val () =
        if I.rank sortedSeq <> 1 then
          TensorError.fail (TensorError.ShapeMismatch, "searchsorted requires 1-D sorted sequence")
        else ()
      val dt = I.dtype sortedSeq
      val cmp = makeElementCmp (dt, false)
      val seqVec = I.toVector sortedSeq
      val nSeq = Vector.length seqVec
      fun bsearch v =
        let
          fun loop (lo, hi) =
            if lo >= hi then Int64.fromInt lo
            else
              let
                val mid = lo + Int.div (hi - lo, 2)
                val goRight =
                  case cmp (Vector.sub (seqVec, mid), v) of
                    LESS => true
                  | EQUAL => (case side of SearchLeft => false | SearchRight => true)
                  | GREATER => false
              in
                if goRight then loop (mid + 1, hi) else loop (lo, mid)
              end
        in
          loop (0, nSeq)
        end
    in
      map TensorDtype.i64 bsearch values
    end

  fun unique (x : 'a t) : {values : 'a t, inverse : i64, counts : i64} =
    let
      val dt = I.dtype x
      val cmp = makeElementCmp (dt, false)
      val n = I.size x
    in
      if n = 0 then
        {values = I.zeros dt [0],
         inverse = I.zeros TensorDtype.i64 [0],
         counts = I.zeros TensorDtype.i64 [0]}
      else
        let
          val flat = I.toVector x
          val arr = Array.tabulate (n, fn i => (Vector.sub (flat, i), i))
          val () = ArraySort.sort (fn ((a, ia), (b, ib)) =>
            case cmp (a, b) of EQUAL => Int.compare (ia, ib) | other => other) arr
          val invArr = Array.array (n, Int64.fromInt 0)
          val valsRev = ref ([] : 'a list)
          val cntsRev = ref ([] : Int64.int list)
          fun scan (i, uIdx, curVal, curCnt) =
            if i >= n then
              (valsRev := curVal :: !valsRev;
               cntsRev := Int64.fromInt curCnt :: !cntsRev;
               uIdx + 1)
            else
              let
                val (v, origI) = Array.sub (arr, i)
              in
                if cmp (curVal, v) = EQUAL then
                  (Array.update (invArr, origI, Int64.fromInt uIdx);
                   scan (i + 1, uIdx, curVal, curCnt + 1))
                else
                  (valsRev := curVal :: !valsRev;
                   cntsRev := Int64.fromInt curCnt :: !cntsRev;
                   Array.update (invArr, origI, Int64.fromInt (uIdx + 1));
                   scan (i + 1, uIdx + 1, v, 1))
              end
          val (v0, i0) = Array.sub (arr, 0)
          val () = Array.update (invArr, i0, Int64.fromInt 0)
          val nUniq = scan (1, 0, v0, 1)
        in
          {values = I.fromList dt ([nUniq], List.rev (!valsRev)),
           inverse = I.fromVector TensorDtype.i64 ([n], Array.vector invArr),
           counts = I.fromList TensorDtype.i64 ([nUniq], List.rev (!cntsRev))}
        end
    end

  fun bincount {minlength : int} (ids : i64) : i64 =
    let
      val () =
        if minlength < 0 then
          TensorError.fail (TensorError.InvalidShape, "bincount: negative minlength")
        else if I.rank ids <> 1 then
          TensorError.fail (TensorError.ShapeMismatch, "bincount requires 1-D i64 tensor")
        else ()
      val v = I.toVector ids
      val n = Vector.length v
      val maxId =
        let
          fun loop (i, mx) =
            if i >= n then mx
            else
              let
                val x = Int64.toLarge (Vector.sub (v, i))
              in
                if IntInf.< (x, IntInf.fromInt 0) then
                  TensorError.fail (TensorError.OutOfBounds, "bincount: negative ID " ^ IntInf.toString x)
                else if IntInf.> (x, #maxElements TensorError.defaultLimits) then
                  TensorError.fail (TensorError.LimitExceeded, "bincount: ID exceeds maxElements limit")
                else
                  loop (i + 1, Int.max (mx, IntInf.toInt x))
              end
        in
          loop (0, ~1)
        end
      val outLen = Int.max (minlength, maxId + 1)
      val _ = I.validateShape [outLen]
      val counts = Array.array (outLen, 0)
      val () =
        Vector.app (fn id64 =>
          let val idx = Int64.toInt id64
          in Array.update (counts, idx, Array.sub (counts, idx) + 1) end) v
    in
      I.fromVector TensorDtype.i64 ([outLen], Vector.tabulate (outLen, fn i => Int64.fromInt (Array.sub (counts, i))))
    end

  (* ---- Pairwise Distances ---- *)

  fun validateDistMetric (metric : dist_metric) : unit =
    case metric of
      DistMinkowski p =>
        if not (Real.isFinite p) then
          TensorError.fail (TensorError.NonFiniteInput, "dist_metric: Minkowski p must be finite")
        else if p <= 0.0 then
          TensorError.fail (TensorError.InvalidShape, "dist_metric: Minkowski p must be > 0")
        else ()
    | _ => ()

  fun checkFiniteRealVec (opName : string, v : RealVector.vector, len : int) : unit =
    let
      fun loop i =
        if i >= len then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else TensorError.fail (TensorError.NonFiniteInput,
               opName ^ ": non-finite input at index " ^ Int.toString i)
    in
      loop 0
    end

  fun directSqDiffRow (xVec : RealVector.vector, xOff : int, yVec : RealVector.vector, yOff : int, d : int) : real =
    let
      fun loop (k, acc) =
        if k >= d then acc
        else
          let
            val diff = RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k)
          in
            loop (k + 1, acc + diff * diff)
          end
    in
      loop (0, 0.0)
    end

  fun directL2DiffRow (xVec : RealVector.vector, xOff : int, yVec : RealVector.vector, yOff : int, d : int) : real =
    let
      val sq = directSqDiffRow (xVec, xOff, yVec, yOff, d)
    in
      if Real.isFinite sq andalso sq > 1.0e~280 then Math.sqrt sq
      else
        let
          fun findMax (k, mx) =
            if k >= d then mx
            else findMax (k + 1, Real.max (mx, Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k))))
          val mx = findMax (0, 0.0)
        in
          if Real.== (mx, 0.0) then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              fun sumScaled (k, acc) =
                if k >= d then acc
                else
                  let
                    val r = (RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k)) / mx
                  in
                    sumScaled (k + 1, acc + r * r)
                  end
            in
              mx * Math.sqrt (sumScaled (0, 0.0))
            end
        end
    end

  fun normalizeRowsL2 (src : RealVector.vector, nRows : int, d : int) : RealVector.vector =
    let
      val arr = RealArray.array (nRows * d, 0.0)
      fun doRow i =
        if i >= nRows then ()
        else
          let
            val rowOff = i * d
            fun findMax (k, mx) =
              if k >= d then mx
              else findMax (k + 1, Real.max (mx, Real.abs (RealVector.sub (src, rowOff + k))))
            val mx = findMax (0, 0.0)
          in
            if Real.== (mx, 0.0) then ()
            else
              let
                fun sumSq (k, acc) =
                  if k >= d then acc
                  else
                    let val r = RealVector.sub (src, rowOff + k) / mx
                    in sumSq (k + 1, acc + r * r) end
                val s = Math.sqrt (sumSq (0, 0.0))
                val scale = mx * s
              in
                if Real.isFinite scale andalso scale > 0.0 then
                  let
                    fun writeK k =
                      if k >= d then ()
                      else (RealArray.update (arr, rowOff + k, RealVector.sub (src, rowOff + k) / scale);
                            writeK (k + 1))
                  in
                    writeK 0
                  end
                else
                  let
                    fun writeK k =
                      if k >= d then ()
                      else (RealArray.update (arr, rowOff + k, (RealVector.sub (src, rowOff + k) / mx) / s);
                            writeK (k + 1))
                  in
                    writeK 0
                  end
              end;
            doRow (i + 1)
          end
      val () = doRow 0
    in
      RealArray.vector arr
    end

  fun cdistRaw (metric : dist_metric, xVec : RealVector.vector, m : int,
                yVec : RealVector.vector, n : int, d : int) : RealArray.array =
    let
      val out = RealArray.array (m * n, 0.0)
      fun sqRowNorms (v : RealVector.vector, rows : int) : RealArray.array * bool array =
        let
          val norms = RealArray.array (rows, 0.0)
          val tiny = Array.array (rows, false)
          fun doRow i =
            if i >= rows then ()
            else
              let
                val off = i * d
                fun loop (k, acc, mx) =
                  if k >= d then (acc, mx)
                  else
                    let
                      val xk = RealVector.sub (v, off + k)
                      val ax = Real.abs xk
                    in
                      loop (k + 1, acc + xk * xk, Real.max (mx, ax))
                    end
                val (sq, mx) = loop (0, 0.0, 0.0)
              in
                RealArray.update (norms, i, sq);
                if mx > 0.0 andalso mx < 1.0e~140 then Array.update (tiny, i, true) else ();
                doRow (i + 1)
              end
          val () = doRow 0
        in
          (norms, tiny)
        end
    in
      case metric of
        DistSqEuclidean =>
          let
            val (rNorms, rTiny) = sqRowNorms (xVec, m)
            val (sNorms, sTiny) = sqRowNorms (yVec, n)
            val () = I.dgemm {
              transA = I.gemmNoTrans, transB = I.gemmTrans,
              m = m, n = n, k = d,
              alpha = ~2.0, a = xVec, aOff = 0, lda = d,
              b = yVec, bOff = 0, ldb = d,
              beta = 0.0, c = out, cOff = 0, ldc = n
            }
            fun fixI i =
              if i >= m then ()
              else
                let
                  val ri = RealArray.sub (rNorms, i)
                  val ti = Array.sub (rTiny, i)
                  val rowBase = i * n
                  val xOff = i * d
                  fun fixJ j =
                    if j >= n then ()
                    else
                      let
                        val sj = RealArray.sub (sNorms, j)
                        val idx = rowBase + j
                        val gij = RealArray.sub (out, idx)
                        val raw = ri + sj + gij
                        val d2 =
                          if ti orelse Array.sub (sTiny, j) orelse not (Real.isFinite raw) orelse raw < 1.0e~8 * (ri + sj) then
                            directSqDiffRow (xVec, xOff, yVec, j * d, d)
                          else if raw < 0.0 then 0.0
                          else raw
                      in
                        RealArray.update (out, idx, d2);
                        fixJ (j + 1)
                      end
                in
                  fixJ 0;
                  fixI (i + 1)
                end
            val () = fixI 0
          in
            out
          end
      | DistEuclidean =>
          let
            val (rNorms, rTiny) = sqRowNorms (xVec, m)
            val (sNorms, sTiny) = sqRowNorms (yVec, n)
            val () = I.dgemm {
              transA = I.gemmNoTrans, transB = I.gemmTrans,
              m = m, n = n, k = d,
              alpha = ~2.0, a = xVec, aOff = 0, lda = d,
              b = yVec, bOff = 0, ldb = d,
              beta = 0.0, c = out, cOff = 0, ldc = n
            }
            fun fixI i =
              if i >= m then ()
              else
                let
                  val ri = RealArray.sub (rNorms, i)
                  val ti = Array.sub (rTiny, i)
                  val rowBase = i * n
                  val xOff = i * d
                  fun fixJ j =
                    if j >= n then ()
                    else
                      let
                        val sj = RealArray.sub (sNorms, j)
                        val idx = rowBase + j
                        val gij = RealArray.sub (out, idx)
                        val raw = ri + sj + gij
                        val dist =
                          if ti orelse Array.sub (sTiny, j) orelse not (Real.isFinite raw) orelse raw < 1.0e~8 * (ri + sj) then
                            directL2DiffRow (xVec, xOff, yVec, j * d, d)
                          else if raw <= 0.0 then 0.0
                          else Math.sqrt raw
                      in
                        RealArray.update (out, idx, dist);
                        fixJ (j + 1)
                      end
                in
                  fixJ 0;
                  fixI (i + 1)
                end
            val () = fixI 0
          in
            out
          end
      | DistCosine =>
          let
            val xHat = normalizeRowsL2 (xVec, m, d)
            val yHat = normalizeRowsL2 (yVec, n, d)
            val () = I.dgemm {
              transA = I.gemmNoTrans, transB = I.gemmTrans,
              m = m, n = n, k = d,
              alpha = 1.0, a = xHat, aOff = 0, lda = d,
              b = yHat, bOff = 0, ldb = d,
              beta = 0.0, c = out, cOff = 0, ldc = n
            }
            val total = m * n
            fun fix idx =
              if idx >= total then ()
              else
                let
                  val dVal = 1.0 - RealArray.sub (out, idx)
                  val clamped =
                    if not (Real.isFinite dVal) then 1.0
                    else if dVal < 0.0 then 0.0
                    else if dVal > 2.0 then 2.0
                    else dVal
                in
                  RealArray.update (out, idx, clamped);
                  fix (idx + 1)
                end
            val () = fix 0
          in
            out
          end
      | DistManhattan =>
          let
            fun loopI i =
              if i >= m then ()
              else
                let
                  val xOff = i * d
                  val rowBase = i * n
                  fun loopJ j =
                    if j >= n then ()
                    else
                      let
                        val yOff = j * d
                        fun sumK (k, acc) =
                          if k >= d then acc
                          else sumK (k + 1, acc + Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k)))
                      in
                        RealArray.update (out, rowBase + j, sumK (0, 0.0));
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  loopI (i + 1)
                end
            val () = loopI 0
          in
            out
          end
      | DistChebyshev =>
          let
            fun loopI i =
              if i >= m then ()
              else
                let
                  val xOff = i * d
                  val rowBase = i * n
                  fun loopJ j =
                    if j >= n then ()
                    else
                      let
                        val yOff = j * d
                        fun maxK (k, mx) =
                          if k >= d then mx
                          else maxK (k + 1, Real.max (mx, Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k))))
                      in
                        RealArray.update (out, rowBase + j, maxK (0, 0.0));
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  loopI (i + 1)
                end
            val () = loopI 0
          in
            out
          end
      | DistMinkowski p =>
          if Real.== (p, 1.0) then cdistRaw (DistManhattan, xVec, m, yVec, n, d)
          else if Real.== (p, 2.0) then cdistRaw (DistEuclidean, xVec, m, yVec, n, d)
          else
            let
              val invP = 1.0 / p
              fun loopI i =
                if i >= m then ()
                else
                  let
                    val xOff = i * d
                    val rowBase = i * n
                    fun loopJ j =
                      if j >= n then ()
                      else
                        let
                          val yOff = j * d
                          fun maxK (k, mx) =
                            if k >= d then mx
                            else maxK (k + 1, Real.max (mx, Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k))))
                          val mx = maxK (0, 0.0)
                          val dist =
                            if Real.== (mx, 0.0) then 0.0
                            else if not (Real.isFinite mx) then Real.posInf
                            else
                              let
                                fun sumK (k, acc) =
                                  if k >= d then acc
                                  else
                                    let
                                      val ad = Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (yVec, yOff + k))
                                    in
                                      if Real.== (ad, 0.0) then sumK (k + 1, acc)
                                      else sumK (k + 1, acc + Math.pow (ad / mx, p))
                                    end
                              in
                                mx * Math.pow (sumK (0, 0.0), invP)
                              end
                        in
                          RealArray.update (out, rowBase + j, dist);
                          loopJ (j + 1)
                        end
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              out
            end
    end

  fun cdist (metric : dist_metric) (x : f64, y : f64) : f64 =
    let
      val () = validateDistMetric metric
      val (m, dx) =
        case I.shape x of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch,
                 "cdist: expected rank-2 x [m, d], got rank " ^ Int.toString (I.rank x))
      val (n, dy) =
        case I.shape y of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch,
                 "cdist: expected rank-2 y [n, d], got rank " ^ Int.toString (I.rank y))
      val () =
        if dx <> dy then
          TensorError.fail (TensorError.ShapeMismatch,
            "cdist: feature dimension mismatch " ^ Int.toString dx ^ " vs " ^ Int.toString dy)
        else ()
      val d = dx
      val _ = I.validateShapeForDtype (TensorDtype.f64, [m, n])
      val xc = I.contiguous x
      val yc = I.contiguous y
      val xVec = I.toRealVector xc
      val yVec = I.toRealVector yc
      val () = checkFiniteRealVec ("cdist", xVec, m * d)
      val () = checkFiniteRealVec ("cdist", yVec, n * d)
    in
      if m = 0 orelse n = 0 then I.zeros TensorDtype.f64 [m, n]
      else if d = 0 then
        (case metric of
           DistCosine => I.full TensorDtype.f64 ([m, n], 1.0)
         | _ => I.zeros TensorDtype.f64 [m, n])
      else
        I.fromRealVector ([m, n], RealArray.vector (cdistRaw (metric, xVec, m, yVec, n, d)))
    end

  fun pdist (metric : dist_metric) (x : f64) : f64 =
    let
      val () = validateDistMetric metric
      val (n, d) =
        case I.shape x of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch,
                 "pdist: expected rank-2 x [n, d], got rank " ^ Int.toString (I.rank x))
      val _ = I.validateShapeForDtype (TensorDtype.f64, [n, n])
      val xc = I.contiguous x
      val xVec = I.toRealVector xc
      val () = checkFiniteRealVec ("pdist", xVec, n * d)
    in
      if n = 0 then I.zeros TensorDtype.f64 [0, 0]
      else if n = 1 then I.zeros TensorDtype.f64 [1, 1]
      else if d = 0 then
        (case metric of
           DistCosine =>
             let
               val out = RealArray.array (n * n, 1.0)
               fun diagZero i =
                 if i >= n then ()
                 else (RealArray.update (out, i * n + i, 0.0); diagZero (i + 1))
               val () = diagZero 0
             in
               I.fromRealVector ([n, n], RealArray.vector out)
             end
         | _ => I.zeros TensorDtype.f64 [n, n])
      else
        let
          val isGramMetric =
            case metric of
              DistEuclidean => true
            | DistSqEuclidean => true
            | DistCosine => true
            | DistMinkowski p => Real.== (p, 2.0)
            | _ => false
        in
          if isGramMetric then
            let
              val out = cdistRaw (metric, xVec, n, xVec, n, d)
              fun symDiag i =
                if i >= n then ()
                else
                  let
                    val () = RealArray.update (out, i * n + i, 0.0)
                    fun symJ j =
                      if j >= n then ()
                      else
                        let
                          val v = RealArray.sub (out, i * n + j)
                        in
                          RealArray.update (out, j * n + i, v);
                          symJ (j + 1)
                        end
                  in
                    symJ (i + 1);
                    symDiag (i + 1)
                  end
              val () = symDiag 0
            in
              I.fromRealVector ([n, n], RealArray.vector out)
            end
          else
            let
              val out = RealArray.array (n * n, 0.0)
              fun pairDist (xOff, yOff) : real =
                case metric of
                  DistManhattan =>
                    let
                      fun sumK (k, acc) =
                        if k >= d then acc
                        else sumK (k + 1, acc + Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (xVec, yOff + k)))
                    in sumK (0, 0.0) end
                | DistChebyshev =>
                    let
                      fun maxK (k, mx) =
                        if k >= d then mx
                        else maxK (k + 1, Real.max (mx, Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (xVec, yOff + k))))
                    in maxK (0, 0.0) end
                | DistMinkowski p =>
                    if Real.== (p, 1.0) then
                      let
                        fun sumK (k, acc) =
                          if k >= d then acc
                          else sumK (k + 1, acc + Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (xVec, yOff + k)))
                      in sumK (0, 0.0) end
                    else
                      let
                        fun maxK (k, mx) =
                          if k >= d then mx
                          else maxK (k + 1, Real.max (mx, Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (xVec, yOff + k))))
                        val mx = maxK (0, 0.0)
                      in
                        if Real.== (mx, 0.0) then 0.0
                        else if not (Real.isFinite mx) then Real.posInf
                        else
                          let
                            val invP = 1.0 / p
                            fun sumK (k, acc) =
                              if k >= d then acc
                              else
                                let
                                  val ad = Real.abs (RealVector.sub (xVec, xOff + k) - RealVector.sub (xVec, yOff + k))
                                in
                                  if Real.== (ad, 0.0) then sumK (k + 1, acc)
                                  else sumK (k + 1, acc + Math.pow (ad / mx, p))
                                end
                          in
                            mx * Math.pow (sumK (0, 0.0), invP)
                          end
                      end
                | _ => 0.0
              fun loopI i =
                if i >= n then ()
                else
                  let
                    val xOff = i * d
                    fun loopJ j =
                      if j >= n then ()
                      else
                        let
                          val v = pairDist (xOff, j * d)
                        in
                          RealArray.update (out, i * n + j, v);
                          RealArray.update (out, j * n + i, v);
                          loopJ (j + 1)
                        end
                  in
                    loopJ (i + 1);
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              I.fromRealVector ([n, n], RealArray.vector out)
            end
        end
    end
end
