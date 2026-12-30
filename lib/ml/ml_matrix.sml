(* Design matrix abstraction (`Tensor.f64` dense or `SparseMat.f64`
   sparse), dataset/label/target/weight validators, and row indexing utilities.

   Implements: ML_MATRIX *)
structure MlMatrix :> ML_MATRIX =
struct
  datatype design =
      Dense of Tensor.f64
    | Sparse of SparseMat.f64

  fun shape2d (x : Tensor.f64) : int * int =
    case Tensor.shape x of
      [n, p] => (n, p)
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          "expected rank-2 feature matrix, got rank " ^ Int.toString (List.length s))

  fun nSamples (d : design) : int =
    case d of
      Dense x => #1 (shape2d x)
    | Sparse a => SparseMat.rows a

  fun nFeatures (d : design) : int =
    case d of
      Dense x => #2 (shape2d x)
    | Sparse a => SparseMat.cols a

  fun checkDims (n : int, p : int) : unit =
    let
      val lim = MlError.defaultLimits
    in
      if n <= 0 orelse p <= 0 then
        MlError.fail (MlError.EmptyData,
          "feature matrix must have positive dimensions, got [" ^
          Int.toString n ^ ", " ^ Int.toString p ^ "]")
      else if n > #maxSamples lim then
        MlError.fail (MlError.LimitExceeded,
          "sample count " ^ Int.toString n ^ " exceeds maxSamples")
      else if p > #maxFeatures lim then
        MlError.fail (MlError.LimitExceeded,
          "feature count " ^ Int.toString p ^ " exceeds maxFeatures")
      else
        ()
    end

  fun checkDenseBytes (n : int, p : int) : unit =
    let
      val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt p), IntInf.fromInt 8)
    in
      if IntInf.> (bytes, #maxBytes MlError.defaultLimits) then
        MlError.fail (MlError.LimitExceeded, "dense matrix size exceeds maxBytes")
      else
        ()
    end

  fun checkFiniteRealVec (allowNaN : bool, rv : RealVector.vector) : unit =
    let
      val len = RealVector.length rv
      fun lp i =
        if i >= len then ()
        else
          let
            val v = RealVector.sub (rv, i)
          in
            if Real.isFinite v then
              lp (i + 1)
            else if allowNaN andalso Real.isNan v then
              lp (i + 1)
            else if Real.isNan v then
              MlError.fail (MlError.NonFiniteInput, "input contains NaN")
            else
              MlError.fail (MlError.NonFiniteInput, "input contains Inf")
          end
    in
      lp 0
    end

  fun validateDense2d ({allowNaN} : {allowNaN : bool}) (x : Tensor.f64) : int * int =
    let
      val (n, p) = shape2d x
      val () = checkDims (n, p)
      val () = checkDenseBytes (n, p)
      val rv = Tensor.toRealVector (Tensor.contiguous x)
      val () = checkFiniteRealVec (allowNaN, rv)
    in
      (n, p)
    end

  fun validateSparse (a : SparseMat.f64) : int * int =
    let
      val n = SparseMat.rows a
      val p = SparseMat.cols a
      val () = checkDims (n, p)
      val csr = SparseMat.toCsr a
      val () = checkFiniteRealVec (false, SparseMat.valuesReal csr)
    in
      (n, p)
    end

  fun toDense (d : design) : Tensor.f64 =
    case d of
      Dense x =>
        let
          val (n, p) = shape2d x
          val () = checkDenseBytes (n, p)
        in
          Tensor.contiguous x
        end
    | Sparse a =>
        let
          val n = SparseMat.rows a
          val p = SparseMat.cols a
          val lim = MlError.defaultLimits
          val prod = IntInf.* (IntInf.fromInt n, IntInf.fromInt p)
          val bytes = IntInf.* (prod, IntInf.fromInt 8)
        in
          if n > #maxSamples lim orelse p > #maxFeatures lim orelse IntInf.> (bytes, #maxBytes lim) then
            MlError.fail (MlError.LimitExceeded, "dense conversion exceeds resource limits")
          else
            SparseMat.toTensor a
        end

  fun validateLabels (n : int, y : Tensor.i64) : {classes : Tensor.i64, counts : Tensor.i64} =
    let
      val m =
        case Tensor.shape y of
          [len] => len
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "expected 1-D label vector, got rank " ^ Int.toString (List.length s))
      val () =
        if m <= 0 then
          MlError.fail (MlError.EmptyData, "label vector is empty")
        else if m > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded,
            "label count " ^ Int.toString m ^ " exceeds maxSamples")
        else if m <> n then
          MlError.fail (MlError.ShapeMismatch,
            "label count " ^ Int.toString m ^ " does not match sample count " ^ Int.toString n)
        else
          ()
      val {values = classes, counts, ...} = Tensor.unique y
      val nClasses = Tensor.size classes
    in
      if nClasses > #maxClasses MlError.defaultLimits then
        MlError.fail (MlError.LimitExceeded,
          "class count " ^ Int.toString nClasses ^ " exceeds maxClasses")
      else
        {classes = classes, counts = counts}
    end

  fun validateTarget1d (n : int, y : Tensor.f64) : unit =
    let
      val m =
        case Tensor.shape y of
          [len] => len
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "expected 1-D target vector, got rank " ^ Int.toString (List.length s))
      val () =
        if m <= 0 then
          MlError.fail (MlError.EmptyData, "target vector is empty")
        else if m > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded,
            "target count " ^ Int.toString m ^ " exceeds maxSamples")
        else if m <> n then
          MlError.fail (MlError.ShapeMismatch,
            "target count " ^ Int.toString m ^ " does not match sample count " ^ Int.toString n)
        else
          ()
    in
      checkFiniteRealVec (false, Tensor.toRealVector (Tensor.contiguous y))
    end

  fun validateTarget2d (n : int, y : Tensor.f64) : int =
    let
      val (m, t) =
        case Tensor.shape y of
          [rows, cols] => (rows, cols)
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "expected 2-D target matrix, got rank " ^ Int.toString (List.length s))
      val () =
        if m <= 0 orelse t <= 0 then
          MlError.fail (MlError.EmptyData, "target matrix is empty")
        else if m > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded,
            "target sample count " ^ Int.toString m ^ " exceeds maxSamples")
        else if m <> n then
          MlError.fail (MlError.ShapeMismatch,
            "target sample count " ^ Int.toString m ^ " does not match " ^ Int.toString n)
        else if t > #maxFeatures MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded,
            "target column count " ^ Int.toString t ^ " exceeds maxFeatures")
        else
          checkDenseBytes (m, t)
      val () = checkFiniteRealVec (false, Tensor.toRealVector (Tensor.contiguous y))
    in
      t
    end

  fun validateWeights (n : int, wOpt : Tensor.f64 option) : Tensor.f64 =
    if n <= 0 then
      MlError.fail (MlError.EmptyData, "sample count must be positive")
    else if n > #maxSamples MlError.defaultLimits then
      MlError.fail (MlError.LimitExceeded, "sample count exceeds maxSamples")
    else
      case wOpt of
        NONE => Tensor.ones TensorDtype.f64 [n]
      | SOME w =>
          let
            val m =
              case Tensor.shape w of
                [len] => len
              | s =>
                  MlError.fail (MlError.ShapeMismatch,
                    "expected 1-D sampleWeight vector, got rank " ^ Int.toString (List.length s))
            val () =
              if m <> n then
                MlError.fail (MlError.ShapeMismatch,
                  "sampleWeight length " ^ Int.toString m ^ " does not match " ^ Int.toString n)
              else
                ()
            val cw = Tensor.contiguous w
            val rv = Tensor.toRealVector cw
            fun lp (i, acc) =
              if i >= n then acc
              else
                let
                  val v = RealVector.sub (rv, i)
                in
                  if not (Real.isFinite v) then
                    MlError.fail (MlError.NonFiniteInput, "sampleWeight contains non-finite value")
                  else if v < 0.0 then
                    MlError.fail (MlError.InvalidInput, "sampleWeight contains negative value")
                  else
                    lp (i + 1, acc + v)
                end
            val total = lp (0, 0.0)
          in
            if not (Real.isFinite total) orelse total <= 0.0 then
              MlError.fail (MlError.InvalidInput, "sampleWeight sum must be finite and positive")
            else
              cw
          end

  fun checkIndexVec (n : int, idx : Tensor.i64) : int vector =
    let
      val k =
        case Tensor.shape idx of
          [len] => len
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "expected 1-D index tensor, got rank " ^ Int.toString (List.length s))
      val () =
        if k > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "index length exceeds maxSamples")
        else
          ()
      val raw = Tensor.toVector idx
    in
      Vector.tabulate (k, fn j =>
        let
          val iv = Int64.toInt (Vector.sub (raw, j))
            handle Overflow => MlError.fail (MlError.InvalidInput, "row index overflows int")
        in
          if iv < 0 orelse iv >= n then
            MlError.fail (MlError.InvalidInput,
              "row index " ^ Int.toString iv ^ " out of bounds [0, " ^ Int.toString n ^ ")")
          else
            iv
        end)
    end

  fun takeRows (x : Tensor.f64, idx : Tensor.i64) : Tensor.f64 =
    let
      val (n, p) = shape2d x
      val idxs = checkIndexVec (n, idx)
      val k = Vector.length idxs
      val () = checkDenseBytes (k, p)
      val () = checkDenseBytes (n, p)
      val rv = Tensor.toRealVector (Tensor.contiguous x)
      val out = RealArray.array (k * p, 0.0)
      fun copyRow (r, c, srcBase, dstBase) =
        if c >= p then ()
        else
          (RealArray.update (out, dstBase + c, RealVector.sub (rv, srcBase + c));
           copyRow (r, c + 1, srcBase, dstBase))
      fun lp r =
        if r >= k then ()
        else
          let
            val srcRow = Vector.sub (idxs, r)
          in
            copyRow (r, 0, srcRow * p, r * p);
            lp (r + 1)
          end
      val () = lp 0
    in
      Tensor.fromRealVector ([k, p], RealArray.vector out)
    end

  fun takeRowsDesign (d : design, idx : Tensor.i64) : design =
    case d of
      Dense x => Dense (takeRows (x, idx))
    | Sparse a =>
        let
          val n = SparseMat.rows a
          val idxs = checkIndexVec (n, idx)
        in
          Sparse (SparseMat.sliceRows (a, idxs))
        end

  fun takeLabels (y : Tensor.i64, idx : Tensor.i64) : Tensor.i64 =
    let
      val n =
        case Tensor.shape y of
          [len] => len
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "expected 1-D label tensor, got rank " ^ Int.toString (List.length s))
      val idxs = checkIndexVec (n, idx)
      val yv = Tensor.toVector y
      val k = Vector.length idxs
    in
      Tensor.fromVector TensorDtype.i64
        ([k], Vector.tabulate (k, fn j => Vector.sub (yv, Vector.sub (idxs, j))))
    end

  fun takeTargets (y : Tensor.f64, idx : Tensor.i64) : Tensor.f64 =
    case Tensor.shape y of
      [n] =>
        let
          val idxs = checkIndexVec (n, idx)
          val k = Vector.length idxs
          val rv = Tensor.toRealVector (Tensor.contiguous y)
          val out = RealVector.tabulate (k, fn j => RealVector.sub (rv, Vector.sub (idxs, j)))
        in
          Tensor.fromRealVector ([k], out)
        end
    | [_, _] => takeRows (y, idx)
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          "expected 1-D or 2-D target tensor, got rank " ^ Int.toString (List.length s))
end
