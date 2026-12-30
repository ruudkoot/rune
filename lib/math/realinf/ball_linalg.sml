(* Certified arbitrary-precision real and complex dense linear algebra,
   eigenvalues, Cholesky/Jacobi/QR decompositions, and vector norms
   (docs/plans/lib/realinf.md, Section 8 & D8). *)

structure BallLinAlg :> BALL_LINALG =
struct
  type real_mat = {rows : int, cols : int, data : RealBall.t vector}
  type complex_mat = {rows : int, cols : int, data : ComplexBall.t vector}

  val maxMatrixDim : int = 512

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  (* ---- Budget and dimension validation ---- *)

  fun checkPrec (prec : int) : unit =
    ignore (BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero))

  fun checkDims (r : int, c : int) : unit =
    if Int.<= (r, 0) orelse Int.<= (c, 0) then
      MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg",
        "matrix dimensions must be positive")
    else if Int.> (r, maxMatrixDim) orelse Int.> (c, maxMatrixDim) then
      MathError.raiseError (MathError.Budget, "BallLinAlg",
        "matrix dimension exceeds maxMatrixDim (" ^ Int.toString maxMatrixDim ^ ")")
    else ()

  fun checkSquare (r : int, c : int, name : string) : unit =
    if op <> (r, c) then
      MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg." ^ name,
        "expected square matrix, got " ^ Int.toString r ^ "x" ^ Int.toString c)
    else ()

  fun guardBits (n : int) : int =
    let
      val lgN = IntInf.log2 (IntInf.fromInt (Int.max (2, n)))
    in
      Int.max (32, Int.+ (Int.* (4, lgN), 28))
    end

  fun workPrec (prec : int, n : int) : int =
    Int.min (BigFloat.maxPrecBits, Int.+ (prec, guardBits n))

  fun idx (cols : int, r : int, c : int) : int =
    Int.+ (Int.* (r, cols), c)

  fun realRoundBall (prec : int, x : RealBall.t) : RealBall.t =
    RealBall.add prec (x, RealBall.zero)

  (* Safe sqrt of a non-negative sum-of-squares ball that may slightly straddle
     zero due to midpoint rounding errors accumulated across additions. *)
  fun safeSumSqSqrt (prec : int, wp : int, acc : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite acc) orelse RealBall.isNonNegative acc then
      RealBall.sqrt prec acc
    else
      let
        val hi = RealBall.upper wp acc
      in
        if BigFloat.isNan hi then RealBall.indeterminate
        else if BigFloat.isInf hi then
          if BigFloat.gt (hi, BigFloat.zero) then RealBall.posInf
          else RealBall.indeterminate
        else if BigFloat.le (hi, BigFloat.zero) then RealBall.zero
        else
          let
            val sqrtHi = BigFloat.sqrt (Int.max (prec, 30), BigFloat.ToPosInf, hi)
            val half = BigFloat.mul2Exp (sqrtHi, IntInf.fromInt ~1)
            val m = BigFloat.round (Int.min (prec, 30), BigFloat.ToPosInf, half)
            val r = BigFloat.magUpper m
          in
            RealBall.fromMidRad (m, r)
          end
      end

  fun complexRoundBall (prec : int, z : ComplexBall.t) : ComplexBall.t =
    ComplexBall.add prec (z, ComplexBall.zero)

  (* Exact Mag upper bound on |x| for RealBall.t *)
  fun realMagUpper (x : RealBall.t) : Mag.t =
    if not (RealBall.isFinite x) then Mag.posInf
    else Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  (* Exact Mag upper bound on |z| for ComplexBall.t *)
  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    if not (ComplexBall.isFinite z) then Mag.posInf
    else
      let
        val reU = realMagUpper (ComplexBall.re z)
        val imU = realMagUpper (ComplexBall.im z)
      in
        Mag.sqrt (Mag.add (Mag.sqr reU, Mag.sqr imU))
      end

  (* Exact Mag lower bound on |x| for RealBall.t *)
  fun realPivotLower (x : RealBall.t) : Mag.t =
    if not (RealBall.isFinite x) then Mag.zero
    else Mag.subLower (BigFloat.magLower (RealBall.mid x), RealBall.rad x)

  (* Exact Mag lower bound on max(|Re z|, |Im z|) <= |z| for ComplexBall.t *)
  fun complexPivotLower (z : ComplexBall.t) : Mag.t =
    if not (ComplexBall.isFinite z) then Mag.zero
    else Mag.max (realPivotLower (ComplexBall.re z), realPivotLower (ComplexBall.im z))

  (* ---- Generic array/vector matrix helpers ---- *)

  fun matFromRows (rows : 'a vector vector) : int * int * 'a vector =
    let
      val numRows = Vector.length rows
    in
      if numRows = 0 then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.fromRows",
          "empty matrix row vector")
      else
        let
          val numCols = Vector.length (Vector.sub (rows, 0))
          val () = checkDims (numRows, numCols)
          fun checkRagged i =
            if Int.>= (i, numRows) then ()
            else if op <> (Vector.length (Vector.sub (rows, i)), numCols) then
              MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.fromRows",
                "ragged matrix rows")
            else checkRagged (Int.+ (i, 1))
          val () = checkRagged 1
          val flat = Vector.tabulate (Int.* (numRows, numCols), fn k =>
            Vector.sub (Vector.sub (rows, Int.div (k, numCols)), Int.mod (k, numCols)))
        in
          (numRows, numCols, flat)
        end
    end

  fun matFromLists (rows : 'a list list) : int * int * 'a vector =
    case rows of
      [] => MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.fromLists",
              "empty matrix row list")
    | r0 :: rest =>
        let
          val numRows = Int.+ (1, List.length rest)
          val numCols = List.length r0
          val () = checkDims (numRows, numCols)
          fun checkRagged [] = ()
            | checkRagged (row :: tl) =
                if op <> (List.length row, numCols) then
                  MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.fromLists",
                    "ragged matrix rows")
                else checkRagged tl
          val () = checkRagged rest
        in
          (numRows, numCols, Vector.fromList (List.concat rows))
        end

  fun matToLists (rows : int, cols : int, data : 'a vector) : 'a list list =
    List.tabulate (rows, fn r =>
      List.tabulate (cols, fn c => Vector.sub (data, idx (cols, r, c))))

  fun matTranspose (rows : int, cols : int, data : 'a vector) : int * int * 'a vector =
    (cols, rows,
     Vector.tabulate (Int.* (rows, cols), fn k =>
       let
         val r = Int.div (k, rows)
         val c = Int.mod (k, rows)
       in
         Vector.sub (data, idx (cols, c, r))
       end))

  fun matToArr (data : 'a vector) : 'a array =
    Array.tabulate (Vector.length data, fn i => Vector.sub (data, i))

  fun arrToVec (arr : 'a array) : 'a vector =
    Vector.tabulate (Array.length arr, fn i => Array.sub (arr, i))

  fun matMulArr (addFn : int -> 'a * 'a -> 'a,
                 mulFn : int -> 'a * 'a -> 'a,
                 isZeroFn : 'a -> bool,
                 zeroVal : 'a)
                (wp : int, r1 : int, c1 : int, a : 'a array, c2 : int, b : 'a array) : 'a array =
    let
      val out = Array.array (Int.* (r1, c2), zeroVal)
      fun rowLoop i =
        if Int.>= (i, r1) then ()
        else
          let
            fun colLoop j =
              if Int.>= (j, c2) then ()
              else
                let
                  fun kLoop (k, acc) =
                    if Int.>= (k, c1) then acc
                    else
                      let
                        val aik = Array.sub (a, idx (c1, i, k))
                        val bkj = Array.sub (b, idx (c2, k, j))
                      in
                        if isZeroFn aik orelse isZeroFn bkj then
                          kLoop (Int.+ (k, 1), acc)
                        else
                          kLoop (Int.+ (k, 1), addFn wp (acc, mulFn wp (aik, bkj)))
                      end
                in
                  Array.update (out, idx (c2, i, j), kLoop (0, zeroVal));
                  colLoop (Int.+ (j, 1))
                end
          in
            colLoop 0;
            rowLoop (Int.+ (i, 1))
          end
    in
      rowLoop 0;
      out
    end

  (* ---- Real dense matrices: constructors, inspectors, norms, arithmetic ---- *)

  fun realFromRows (rows : RealBall.t vector vector) : real_mat =
    let val (r, c, d) = matFromRows rows
    in {rows = r, cols = c, data = d} end

  fun realFromLists (rows : RealBall.t list list) : real_mat =
    let val (r, c, d) = matFromLists rows
    in {rows = r, cols = c, data = d} end

  val realMat = realFromLists

  fun realIdentity (n : int) : real_mat =
    let
      val () = checkDims (n, n)
      val data = Vector.tabulate (Int.* (n, n), fn k =>
        let
          val r = Int.div (k, n)
          val c = Int.mod (k, n)
        in
          if r = c then RealBall.one else RealBall.zero
        end)
    in
      {rows = n, cols = n, data = data}
    end

  fun realZero (m : int, n : int) : real_mat =
    let
      val () = checkDims (m, n)
    in
      {rows = m, cols = n, data = Vector.tabulate (Int.* (m, n), fn _ => RealBall.zero)}
    end

  fun realRows ({rows, ...} : real_mat) : int = rows
  fun realCols ({cols, ...} : real_mat) : int = cols

  fun realSub ({rows, cols, data} : real_mat, r : int, c : int) : RealBall.t =
    if Int.< (r, 0) orelse Int.>= (r, rows) orelse Int.< (c, 0) orelse Int.>= (c, cols) then
      MathError.raiseError (MathError.Domain, "BallLinAlg.realSub", "index out of bounds")
    else Vector.sub (data, idx (cols, r, c))

  fun realToLists ({rows, cols, data} : real_mat) : RealBall.t list list =
    matToLists (rows, cols, data)

  fun realTranspose ({rows, cols, data} : real_mat) : real_mat =
    let val (r', c', d') = matTranspose (rows, cols, data)
    in {rows = r', cols = c', data = d'} end

  fun realFrobeniusNorm (prec : int) ({rows, cols, data} : real_mat) : RealBall.t =
    let
      val () = checkPrec prec
      val n = Int.* (rows, cols)
      val wp = workPrec (prec, n)
      fun loop (i, acc) =
        if Int.>= (i, n) then safeSumSqSqrt (prec, wp, acc)
        else
          let val x = Vector.sub (data, i)
          in
            if RealBall.isZero x then loop (Int.+ (i, 1), acc)
            else loop (Int.+ (i, 1), RealBall.add wp (acc, RealBall.sqr wp x))
          end
    in
      loop (0, RealBall.zero)
    end

  fun realInfNorm (prec : int) ({rows, cols, data} : real_mat) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, cols)
      fun rowSum (r, c, acc) =
        if Int.>= (c, cols) then acc
        else rowSum (r, Int.+ (c, 1),
               RealBall.add wp (acc, RealBall.abs (Vector.sub (data, idx (cols, r, c)))))
      fun maxRows (r, acc) =
        if Int.>= (r, rows) then realRoundBall (prec, acc)
        else
          let val s = rowSum (r, 0, RealBall.zero)
          in maxRows (Int.+ (r, 1), if r = 0 then s else RealBall.max wp (acc, s)) end
    in
      maxRows (0, RealBall.zero)
    end

  fun realAdd (prec : int) (a : real_mat, b : real_mat) : real_mat =
    let
      val () = checkPrec prec
    in
      if op <> (#rows a, #rows b) orelse op <> (#cols a, #cols b) then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.realAdd", "dimension mismatch")
      else
        let
          val da = #data a
          val db = #data b
          val data = Vector.tabulate (Vector.length da, fn i =>
            RealBall.add prec (Vector.sub (da, i), Vector.sub (db, i)))
        in
          {rows = #rows a, cols = #cols a, data = data}
        end
    end

  fun realSubMat (prec : int) (a : real_mat, b : real_mat) : real_mat =
    let
      val () = checkPrec prec
    in
      if op <> (#rows a, #rows b) orelse op <> (#cols a, #cols b) then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.realSubMat", "dimension mismatch")
      else
        let
          val da = #data a
          val db = #data b
          val data = Vector.tabulate (Vector.length da, fn i =>
            RealBall.sub prec (Vector.sub (da, i), Vector.sub (db, i)))
        in
          {rows = #rows a, cols = #cols a, data = data}
        end
    end

  fun realScale (prec : int) (s : RealBall.t, a : real_mat) : real_mat =
    let
      val () = checkPrec prec
    in
      {rows = #rows a, cols = #cols a,
       data = Vector.map (fn x => RealBall.mul prec (s, x)) (#data a)}
    end

  fun realMul (prec : int) (a : real_mat, b : real_mat) : real_mat =
    let
      val () = checkPrec prec
      val r1 = #rows a
      val c1 = #cols a
      val r2 = #rows b
      val c2 = #cols b
    in
      if op <> (c1, r2) then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.realMul",
          "inner dimensions do not match")
      else
        let
          val wp = workPrec (prec, c1)
          val da = #data a
          val db = #data b
          val data = Vector.tabulate (Int.* (r1, c2), fn k =>
            let
              val i = Int.div (k, c2)
              val j = Int.mod (k, c2)
              fun loop (t, acc) =
                if Int.>= (t, c1) then realRoundBall (prec, acc)
                else
                  let
                    val x = Vector.sub (da, idx (c1, i, t))
                    val y = Vector.sub (db, idx (c2, t, j))
                  in
                    if RealBall.isZero x orelse RealBall.isZero y then
                      loop (Int.+ (t, 1), acc)
                    else
                      loop (Int.+ (t, 1), RealBall.add wp (acc, RealBall.mul wp (x, y)))
                  end
            in
              loop (0, RealBall.zero)
            end)
        in
          {rows = r1, cols = c2, data = data}
        end
    end

  fun realPow (prec : int) (a : real_mat, n : int) : real_mat =
    let
      val () = checkPrec prec
      val r = #rows a
      val c = #cols a
      val () = checkSquare (r, c, "realPow")
    in
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "BallLinAlg.realPow", "negative exponent")
      else if n = 0 then realIdentity r
      else if n = 1 then
        {rows = r, cols = c, data = Vector.map (fn x => realRoundBall (prec, x)) (#data a)}
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (workPrec (prec, r), Int.* (2, IntInf.log2 (IntInf.fromInt n))))
          fun powLoop (base, exp, acc) =
            if exp = 0 then acc
            else
              let
                val acc' = if Int.mod (exp, 2) = 1 then realMul wp (acc, base) else acc
                val exp' = Int.div (exp, 2)
              in
                if exp' = 0 then acc'
                else powLoop (realMul wp (base, base), exp', acc')
              end
          val res = powLoop (a, n, realIdentity r)
        in
          {rows = r, cols = c, data = Vector.map (fn x => realRoundBall (prec, x)) (#data res)}
        end
    end

  fun realTrace (prec : int) (a : real_mat) : RealBall.t =
    let
      val () = checkPrec prec
      val r = #rows a
      val c = #cols a
      val () = checkSquare (r, c, "realTrace")
      val wp = workPrec (prec, r)
      val d = #data a
      fun loop (i, acc) =
        if Int.>= (i, r) then realRoundBall (prec, acc)
        else loop (Int.+ (i, 1), RealBall.add wp (acc, Vector.sub (d, idx (c, i, i))))
    in
      loop (0, RealBall.zero)
    end

  (* ---- Complex dense matrices: constructors, inspectors, norms, arithmetic ---- *)

  fun complexFromRows (rows : ComplexBall.t vector vector) : complex_mat =
    let val (r, c, d) = matFromRows rows
    in {rows = r, cols = c, data = d} end

  fun complexFromLists (rows : ComplexBall.t list list) : complex_mat =
    let val (r, c, d) = matFromLists rows
    in {rows = r, cols = c, data = d} end

  val complexMat = complexFromLists

  fun complexIdentity (n : int) : complex_mat =
    let
      val () = checkDims (n, n)
      val data = Vector.tabulate (Int.* (n, n), fn k =>
        let
          val r = Int.div (k, n)
          val c = Int.mod (k, n)
        in
          if r = c then ComplexBall.one else ComplexBall.zero
        end)
    in
      {rows = n, cols = n, data = data}
    end

  fun complexZero (m : int, n : int) : complex_mat =
    let
      val () = checkDims (m, n)
    in
      {rows = m, cols = n, data = Vector.tabulate (Int.* (m, n), fn _ => ComplexBall.zero)}
    end

  fun complexRows ({rows, ...} : complex_mat) : int = rows
  fun complexCols ({cols, ...} : complex_mat) : int = cols

  fun complexSub ({rows, cols, data} : complex_mat, r : int, c : int) : ComplexBall.t =
    if Int.< (r, 0) orelse Int.>= (r, rows) orelse Int.< (c, 0) orelse Int.>= (c, cols) then
      MathError.raiseError (MathError.Domain, "BallLinAlg.complexSub", "index out of bounds")
    else Vector.sub (data, idx (cols, r, c))

  fun complexToLists ({rows, cols, data} : complex_mat) : ComplexBall.t list list =
    matToLists (rows, cols, data)

  fun complexTranspose ({rows, cols, data} : complex_mat) : complex_mat =
    let val (r', c', d') = matTranspose (rows, cols, data)
    in {rows = r', cols = c', data = d'} end

  fun complexConjTranspose ({rows, cols, data} : complex_mat) : complex_mat =
    let
      val (r', c', d') = matTranspose (rows, cols, data)
    in
      {rows = r', cols = c', data = Vector.map ComplexBall.conj d'}
    end

  fun complexFrobeniusNorm (prec : int) ({rows, cols, data} : complex_mat) : RealBall.t =
    let
      val () = checkPrec prec
      val n = Int.* (rows, cols)
      val wp = workPrec (prec, n)
      fun loop (i, acc) =
        if Int.>= (i, n) then safeSumSqSqrt (prec, wp, acc)
        else
          let val z = Vector.sub (data, i)
          in
            if ComplexBall.isZero z then loop (Int.+ (i, 1), acc)
            else loop (Int.+ (i, 1), RealBall.add wp (acc, ComplexBall.absSq wp z))
          end
    in
      loop (0, RealBall.zero)
    end

  fun complexInfNorm (prec : int) ({rows, cols, data} : complex_mat) : RealBall.t =
    let
      val () = checkPrec prec
      val wp = workPrec (prec, cols)
      fun rowSum (r, c, acc) =
        if Int.>= (c, cols) then acc
        else rowSum (r, Int.+ (c, 1),
               RealBall.add wp (acc, ComplexBall.abs wp (Vector.sub (data, idx (cols, r, c)))))
      fun maxRows (r, acc) =
        if Int.>= (r, rows) then realRoundBall (prec, acc)
        else
          let val s = rowSum (r, 0, RealBall.zero)
          in maxRows (Int.+ (r, 1), if r = 0 then s else RealBall.max wp (acc, s)) end
    in
      maxRows (0, RealBall.zero)
    end

  fun complexAdd (prec : int) (a : complex_mat, b : complex_mat) : complex_mat =
    let
      val () = checkPrec prec
    in
      if op <> (#rows a, #rows b) orelse op <> (#cols a, #cols b) then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.complexAdd", "dimension mismatch")
      else
        let
          val da = #data a
          val db = #data b
          val data = Vector.tabulate (Vector.length da, fn i =>
            ComplexBall.add prec (Vector.sub (da, i), Vector.sub (db, i)))
        in
          {rows = #rows a, cols = #cols a, data = data}
        end
    end

  fun complexSubMat (prec : int) (a : complex_mat, b : complex_mat) : complex_mat =
    let
      val () = checkPrec prec
    in
      if op <> (#rows a, #rows b) orelse op <> (#cols a, #cols b) then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.complexSubMat", "dimension mismatch")
      else
        let
          val da = #data a
          val db = #data b
          val data = Vector.tabulate (Vector.length da, fn i =>
            ComplexBall.sub prec (Vector.sub (da, i), Vector.sub (db, i)))
        in
          {rows = #rows a, cols = #cols a, data = data}
        end
    end

  fun complexScale (prec : int) (s : ComplexBall.t, a : complex_mat) : complex_mat =
    let
      val () = checkPrec prec
    in
      {rows = #rows a, cols = #cols a,
       data = Vector.map (fn z => ComplexBall.mul prec (s, z)) (#data a)}
    end

  fun complexMul (prec : int) (a : complex_mat, b : complex_mat) : complex_mat =
    let
      val () = checkPrec prec
      val r1 = #rows a
      val c1 = #cols a
      val r2 = #rows b
      val c2 = #cols b
    in
      if op <> (c1, r2) then
        MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.complexMul",
          "inner dimensions do not match")
      else
        let
          val wp = workPrec (prec, c1)
          val da = #data a
          val db = #data b
          val data = Vector.tabulate (Int.* (r1, c2), fn k =>
            let
              val i = Int.div (k, c2)
              val j = Int.mod (k, c2)
              fun loop (t, acc) =
                if Int.>= (t, c1) then complexRoundBall (prec, acc)
                else
                  let
                    val x = Vector.sub (da, idx (c1, i, t))
                    val y = Vector.sub (db, idx (c2, t, j))
                  in
                    if ComplexBall.isZero x orelse ComplexBall.isZero y then
                      loop (Int.+ (t, 1), acc)
                    else
                      loop (Int.+ (t, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (x, y)))
                  end
            in
              loop (0, ComplexBall.zero)
            end)
        in
          {rows = r1, cols = c2, data = data}
        end
    end

  fun complexPow (prec : int) (a : complex_mat, n : int) : complex_mat =
    let
      val () = checkPrec prec
      val r = #rows a
      val c = #cols a
      val () = checkSquare (r, c, "complexPow")
    in
      if Int.< (n, 0) then
        MathError.raiseError (MathError.Domain, "BallLinAlg.complexPow", "negative exponent")
      else if n = 0 then complexIdentity r
      else if n = 1 then
        {rows = r, cols = c, data = Vector.map (fn z => complexRoundBall (prec, z)) (#data a)}
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (workPrec (prec, r), Int.* (2, IntInf.log2 (IntInf.fromInt n))))
          fun powLoop (base, exp, acc) =
            if exp = 0 then acc
            else
              let
                val acc' = if Int.mod (exp, 2) = 1 then complexMul wp (acc, base) else acc
                val exp' = Int.div (exp, 2)
              in
                if exp' = 0 then acc'
                else powLoop (complexMul wp (base, base), exp', acc')
              end
          val res = powLoop (a, n, complexIdentity r)
        in
          {rows = r, cols = c, data = Vector.map (fn z => complexRoundBall (prec, z)) (#data res)}
        end
    end

  fun complexTrace (prec : int) (a : complex_mat) : ComplexBall.t =
    let
      val () = checkPrec prec
      val r = #rows a
      val c = #cols a
      val () = checkSquare (r, c, "complexTrace")
      val wp = workPrec (prec, r)
      val d = #data a
      fun loop (i, acc) =
        if Int.>= (i, r) then complexRoundBall (prec, acc)
        else loop (Int.+ (i, 1), ComplexBall.add wp (acc, Vector.sub (d, idx (c, i, i))))
    in
      loop (0, ComplexBall.zero)
    end

  (* ---- Unverified BigFloat & BigFloat-Complex helpers for Rump / Eigenvalues ---- *)

  type bfc = BigFloat.t * BigFloat.t

  val bfcZero : bfc = (BigFloat.zero, BigFloat.zero)
  val bfcOne : bfc = (BigFloat.one, BigFloat.zero)

  fun bfcIsZero ((r, i) : bfc) : bool =
    BigFloat.isZero r andalso BigFloat.isZero i

  fun bfcIsFinite ((r, i) : bfc) : bool =
    BigFloat.isFinite r andalso BigFloat.isFinite i

  fun bfcNeg ((r, i) : bfc) : bfc =
    (BigFloat.neg r, BigFloat.neg i)

  fun bfcConj ((r, i) : bfc) : bfc =
    (r, BigFloat.neg i)

  fun bfcAdd (wp : int, (ar, ai) : bfc, (br, bi) : bfc) : bfc =
    (BigFloat.add (wp, BigFloat.ToNearestEven, ar, br),
     BigFloat.add (wp, BigFloat.ToNearestEven, ai, bi))

  fun bfcSub (wp : int, (ar, ai) : bfc, (br, bi) : bfc) : bfc =
    (BigFloat.sub (wp, BigFloat.ToNearestEven, ar, br),
     BigFloat.sub (wp, BigFloat.ToNearestEven, ai, bi))

  fun bfcMul (wp : int, (ar, ai) : bfc, (br, bi) : bfc) : bfc =
    let
      val ac = BigFloat.mul (wp, BigFloat.ToNearestEven, ar, br)
      val bd = BigFloat.mul (wp, BigFloat.ToNearestEven, ai, bi)
      val ad = BigFloat.mul (wp, BigFloat.ToNearestEven, ar, bi)
      val bc = BigFloat.mul (wp, BigFloat.ToNearestEven, ai, br)
    in
      (BigFloat.sub (wp, BigFloat.ToNearestEven, ac, bd),
       BigFloat.add (wp, BigFloat.ToNearestEven, ad, bc))
    end

  fun bfcScale (wp : int, s : BigFloat.t, (r, i) : bfc) : bfc =
    (BigFloat.mul (wp, BigFloat.ToNearestEven, s, r),
     BigFloat.mul (wp, BigFloat.ToNearestEven, s, i))

  fun bfcAbsSq (wp : int, (r, i) : bfc) : BigFloat.t =
    BigFloat.add (wp, BigFloat.ToNearestEven,
      BigFloat.sqr (wp, BigFloat.ToNearestEven, r),
      BigFloat.sqr (wp, BigFloat.ToNearestEven, i))

  fun bfcAbs (wp : int, z : bfc) : BigFloat.t =
    BigFloat.sqrt (wp, BigFloat.ToNearestEven, bfcAbsSq (wp, z))

  fun bfcDiv (wp : int, (ar, ai) : bfc, (br, bi) : bfc) : bfc =
    let
      val den = bfcAbsSq (wp, (br, bi))
      val numR = BigFloat.add (wp, BigFloat.ToNearestEven,
                   BigFloat.mul (wp, BigFloat.ToNearestEven, ar, br),
                   BigFloat.mul (wp, BigFloat.ToNearestEven, ai, bi))
      val numI = BigFloat.sub (wp, BigFloat.ToNearestEven,
                   BigFloat.mul (wp, BigFloat.ToNearestEven, ai, br),
                   BigFloat.mul (wp, BigFloat.ToNearestEven, ar, bi))
    in
      (BigFloat.divide (wp, BigFloat.ToNearestEven, numR, den),
       BigFloat.divide (wp, BigFloat.ToNearestEven, numI, den))
    end

  fun bfcSqrt (wp : int, (xr, xi) : bfc) : bfc =
    if BigFloat.isZero xi then
      if BigFloat.ge (xr, BigFloat.zero) then
        (BigFloat.sqrt (wp, BigFloat.ToNearestEven, xr), BigFloat.zero)
      else
        (BigFloat.zero, BigFloat.sqrt (wp, BigFloat.ToNearestEven, BigFloat.neg xr))
    else
      let
        val r = bfcAbs (wp, (xr, xi))
        val half = BigFloat.fromManExp (z1, IntInf.fromInt ~1)
      in
        if BigFloat.ge (xr, BigFloat.zero) then
          let
            val u = BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                      BigFloat.mul (wp, BigFloat.ToNearestEven, half,
                        BigFloat.add (wp, BigFloat.ToNearestEven, r, xr)))
            val twoU = BigFloat.mul2Exp (u, z1)
            val v = BigFloat.divide (wp, BigFloat.ToNearestEven, xi, twoU)
          in
            (u, v)
          end
        else
          let
            val vAbs = BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                         BigFloat.mul (wp, BigFloat.ToNearestEven, half,
                           BigFloat.sub (wp, BigFloat.ToNearestEven, r, xr)))
            val v = if BigFloat.ge (xi, BigFloat.zero) then vAbs else BigFloat.neg vAbs
            val twoVAbs = BigFloat.mul2Exp (vAbs, z1)
            val u = BigFloat.divide (wp, BigFloat.ToNearestEven, BigFloat.abs xi, twoVAbs)
          in
            (u, v)
          end
      end

  (* Approximate BigFloat LU factorization with partial pivoting *)
  fun bfLuFactor (wp : int, n : int, aMid : BigFloat.t vector)
      : (BigFloat.t array * int array) option =
    let
      val lu = matToArr aMid
      val perm = Array.tabulate (n, fn i => i)
      fun factor k =
        if Int.>= (k, n) then true
        else
          let
            fun findPivot (r, bestR, bestAbs) =
              if Int.>= (r, n) then (bestR, bestAbs)
              else
                let val v = BigFloat.abs (Array.sub (lu, idx (n, r, k)))
                in
                  if BigFloat.gt (v, bestAbs) then findPivot (Int.+ (r, 1), r, v)
                  else findPivot (Int.+ (r, 1), bestR, bestAbs)
                end
            val (p, pivAbs) = findPivot (Int.+ (k, 1), k, BigFloat.abs (Array.sub (lu, idx (n, k, k))))
          in
            if BigFloat.isZero pivAbs orelse not (BigFloat.isFinite pivAbs) then false
            else
              let
                val () =
                  if op <> (p, k) then
                    let
                      val tmpP = Array.sub (perm, k)
                      val () = Array.update (perm, k, Array.sub (perm, p))
                      val () = Array.update (perm, p, tmpP)
                      fun swapCol c =
                        if Int.>= (c, n) then ()
                        else
                          let
                            val t = Array.sub (lu, idx (n, k, c))
                          in
                            Array.update (lu, idx (n, k, c), Array.sub (lu, idx (n, p, c)));
                            Array.update (lu, idx (n, p, c), t);
                            swapCol (Int.+ (c, 1))
                          end
                    in
                      swapCol 0
                    end
                  else ()
                val piv = Array.sub (lu, idx (n, k, k))
                fun elimRow i =
                  if Int.>= (i, n) then ()
                  else
                    let
                      val lik = BigFloat.divide (wp, BigFloat.ToNearestEven,
                                  Array.sub (lu, idx (n, i, k)), piv)
                      val () = Array.update (lu, idx (n, i, k), lik)
                      fun elimCol j =
                        if Int.>= (j, n) then ()
                        else
                          let
                            val uij = Array.sub (lu, idx (n, i, j))
                            val ukj = Array.sub (lu, idx (n, k, j))
                          in
                            Array.update (lu, idx (n, i, j),
                              BigFloat.sub (wp, BigFloat.ToNearestEven, uij,
                                BigFloat.mul (wp, BigFloat.ToNearestEven, lik, ukj)));
                            elimCol (Int.+ (j, 1))
                          end
                    in
                      elimCol (Int.+ (k, 1));
                      elimRow (Int.+ (i, 1))
                    end
              in
                elimRow (Int.+ (k, 1));
                factor (Int.+ (k, 1))
              end
          end
    in
      if not (factor 0) then NONE
      else SOME (lu, perm)
    end

  fun bfLuApply (wp : int, n : int, lu : BigFloat.t array, perm : int array,
                 m : int, bMid : BigFloat.t vector) : BigFloat.t array =
    let
      val x = Array.array (Int.* (n, m), BigFloat.zero)
      fun solveCol c =
        if Int.>= (c, m) then ()
        else
          let
            fun fwd i =
              if Int.>= (i, n) then ()
              else
                let
                  val pi = Array.sub (perm, i)
                  val rhs = Vector.sub (bMid, idx (m, pi, c))
                  fun sumL (j, acc) =
                    if Int.>= (j, i) then acc
                    else sumL (Int.+ (j, 1),
                           BigFloat.sub (wp, BigFloat.ToNearestEven, acc,
                             BigFloat.mul (wp, BigFloat.ToNearestEven,
                               Array.sub (lu, idx (n, i, j)),
                               Array.sub (x, idx (m, j, c)))))
                in
                  Array.update (x, idx (m, i, c), sumL (0, rhs));
                  fwd (Int.+ (i, 1))
                end
            fun bwd i =
              if Int.< (i, 0) then ()
              else
                let
                  val rhs = Array.sub (x, idx (m, i, c))
                  fun sumU (j, acc) =
                    if Int.>= (j, n) then acc
                    else sumU (Int.+ (j, 1),
                           BigFloat.sub (wp, BigFloat.ToNearestEven, acc,
                             BigFloat.mul (wp, BigFloat.ToNearestEven,
                               Array.sub (lu, idx (n, i, j)),
                               Array.sub (x, idx (m, j, c)))))
                  val num = sumU (Int.+ (i, 1), rhs)
                  val uii = Array.sub (lu, idx (n, i, i))
                in
                  Array.update (x, idx (m, i, c),
                    BigFloat.divide (wp, BigFloat.ToNearestEven, num, uii));
                  bwd (Int.- (i, 1))
                end
          in
            fwd 0;
            bwd (Int.- (n, 1));
            solveCol (Int.+ (c, 1))
          end
    in
      solveCol 0;
      x
    end

  (* Approximate complex BigFloat LU factorization with partial pivoting *)
  fun bfcLuFactor (wp : int, n : int, aMid : bfc vector)
      : (bfc array * int array) option =
    let
      val lu = matToArr aMid
      val perm = Array.tabulate (n, fn i => i)
      fun factor k =
        if Int.>= (k, n) then true
        else
          let
            fun findPivot (r, bestR, bestAbsSq) =
              if Int.>= (r, n) then (bestR, bestAbsSq)
              else
                let val v = bfcAbsSq (wp, Array.sub (lu, idx (n, r, k)))
                in
                  if BigFloat.gt (v, bestAbsSq) then findPivot (Int.+ (r, 1), r, v)
                  else findPivot (Int.+ (r, 1), bestR, bestAbsSq)
                end
            val (p, pivAbsSq) = findPivot (Int.+ (k, 1), k, bfcAbsSq (wp, Array.sub (lu, idx (n, k, k))))
          in
            if BigFloat.isZero pivAbsSq orelse not (BigFloat.isFinite pivAbsSq) then false
            else
              let
                val () =
                  if op <> (p, k) then
                    let
                      val tmpP = Array.sub (perm, k)
                      val () = Array.update (perm, k, Array.sub (perm, p))
                      val () = Array.update (perm, p, tmpP)
                      fun swapCol c =
                        if Int.>= (c, n) then ()
                        else
                          let val t = Array.sub (lu, idx (n, k, c))
                          in
                            Array.update (lu, idx (n, k, c), Array.sub (lu, idx (n, p, c)));
                            Array.update (lu, idx (n, p, c), t);
                            swapCol (Int.+ (c, 1))
                          end
                    in
                      swapCol 0
                    end
                  else ()
                val piv = Array.sub (lu, idx (n, k, k))
                fun elimRow i =
                  if Int.>= (i, n) then ()
                  else
                    let
                      val lik = bfcDiv (wp, Array.sub (lu, idx (n, i, k)), piv)
                      val () = Array.update (lu, idx (n, i, k), lik)
                      fun elimCol j =
                        if Int.>= (j, n) then ()
                        else
                          let
                            val uij = Array.sub (lu, idx (n, i, j))
                            val ukj = Array.sub (lu, idx (n, k, j))
                          in
                            Array.update (lu, idx (n, i, j),
                              bfcSub (wp, uij, bfcMul (wp, lik, ukj)));
                            elimCol (Int.+ (j, 1))
                          end
                    in
                      elimCol (Int.+ (k, 1));
                      elimRow (Int.+ (i, 1))
                    end
              in
                elimRow (Int.+ (k, 1));
                factor (Int.+ (k, 1))
              end
          end
    in
      if not (factor 0) then NONE
      else SOME (lu, perm)
    end

  fun bfcLuApply (wp : int, n : int, lu : bfc array, perm : int array,
                  m : int, bMid : bfc vector) : bfc array =
    let
      val x = Array.array (Int.* (n, m), bfcZero)
      fun solveCol c =
        if Int.>= (c, m) then ()
        else
          let
            fun fwd i =
              if Int.>= (i, n) then ()
              else
                let
                  val pi = Array.sub (perm, i)
                  val rhs = Vector.sub (bMid, idx (m, pi, c))
                  fun sumL (j, acc) =
                    if Int.>= (j, i) then acc
                    else sumL (Int.+ (j, 1),
                           bfcSub (wp, acc,
                             bfcMul (wp, Array.sub (lu, idx (n, i, j)),
                               Array.sub (x, idx (m, j, c)))))
                in
                  Array.update (x, idx (m, i, c), sumL (0, rhs));
                  fwd (Int.+ (i, 1))
                end
            fun bwd i =
              if Int.< (i, 0) then ()
              else
                let
                  val rhs = Array.sub (x, idx (m, i, c))
                  fun sumU (j, acc) =
                    if Int.>= (j, n) then acc
                    else sumU (Int.+ (j, 1),
                           bfcSub (wp, acc,
                             bfcMul (wp, Array.sub (lu, idx (n, i, j)),
                               Array.sub (x, idx (m, j, c)))))
                  val num = sumU (Int.+ (i, 1), rhs)
                  val uii = Array.sub (lu, idx (n, i, i))
                in
                  Array.update (x, idx (m, i, c), bfcDiv (wp, num, uii));
                  bwd (Int.- (i, 1))
                end
          in
            fwd 0;
            bwd (Int.- (n, 1));
            solveCol (Int.+ (c, 1))
          end
    in
      solveCol 0;
      x
    end

  (* ---- Partial-pivot LU factorization ---- *)

  fun realLu (prec : int) (a : real_mat)
      : {perm : int list, l : real_mat, u : real_mat, sign : int} option =
    let
      val () = checkPrec prec
      val r = #rows a
      val c = #cols a
      val () = checkSquare (r, c, "realLu")
      val n = r
      val d = #data a
    in
      if not (Vector.all RealBall.isFinite d) then NONE
      else
        let
          val wp = workPrec (prec, n)
          val arr = Array.tabulate (Int.* (n, n), fn i => Vector.sub (d, i))
          val lArr = Array.array (Int.* (n, n), RealBall.zero)
          val perm = Array.tabulate (n, fn i => i)
          val signRef = ref 1
          fun factor k =
            if Int.>= (k, n) then true
            else
              let
                fun findPivot (row, bestR, bestMag) =
                  if Int.>= (row, n) then bestR
                  else
                    let val x = Array.sub (arr, idx (n, row, k))
                    in
                      if not (RealBall.isFinite x) orelse RealBall.containsZero x then
                        findPivot (Int.+ (row, 1), bestR, bestMag)
                      else
                        let val m = realPivotLower x
                        in
                          if case bestR of NONE => true | SOME _ => Mag.compare (m, bestMag) = GREATER then
                            findPivot (Int.+ (row, 1), SOME row, m)
                          else findPivot (Int.+ (row, 1), bestR, bestMag)
                        end
                    end
              in
                case findPivot (k, NONE, Mag.zero) of
                  NONE => false
                | SOME p =>
                    let
                      val () =
                        if op <> (p, k) then
                          let
                            val tp = Array.sub (perm, k)
                            val () = Array.update (perm, k, Array.sub (perm, p))
                            val () = Array.update (perm, p, tp)
                            val () = signRef := Int.~ (!signRef)
                            fun swapU col =
                              if Int.>= (col, n) then ()
                              else
                                let val t = Array.sub (arr, idx (n, k, col))
                                in
                                  Array.update (arr, idx (n, k, col), Array.sub (arr, idx (n, p, col)));
                                  Array.update (arr, idx (n, p, col), t);
                                  swapU (Int.+ (col, 1))
                                end
                            fun swapL col =
                              if Int.>= (col, k) then ()
                              else
                                let val t = Array.sub (lArr, idx (n, k, col))
                                in
                                  Array.update (lArr, idx (n, k, col), Array.sub (lArr, idx (n, p, col)));
                                  Array.update (lArr, idx (n, p, col), t);
                                  swapL (Int.+ (col, 1))
                                end
                          in
                            swapU k;
                            swapL 0
                          end
                        else ()
                      val () = Array.update (lArr, idx (n, k, k), RealBall.one)
                      val piv = Array.sub (arr, idx (n, k, k))
                      fun elimRow i =
                        if Int.>= (i, n) then ()
                        else
                          let
                            val factorVal = RealBall.divide wp (Array.sub (arr, idx (n, i, k)), piv)
                            val () = Array.update (lArr, idx (n, i, k), factorVal)
                            val () = Array.update (arr, idx (n, i, k), RealBall.zero)
                            fun elimCol j =
                              if Int.>= (j, n) then ()
                              else
                                let
                                  val uij = Array.sub (arr, idx (n, i, j))
                                  val ukj = Array.sub (arr, idx (n, k, j))
                                in
                                  Array.update (arr, idx (n, i, j),
                                    RealBall.sub wp (uij, RealBall.mul wp (factorVal, ukj)));
                                  elimCol (Int.+ (j, 1))
                                end
                          in
                            elimCol (Int.+ (k, 1));
                            elimRow (Int.+ (i, 1))
                          end
                    in
                      elimRow (Int.+ (k, 1));
                      factor (Int.+ (k, 1))
                    end
              end
        in
          if not (factor 0) then NONE
          else
            let
              val lVec = Vector.tabulate (Int.* (n, n), fn k =>
                let
                  val row = Int.div (k, n)
                  val col = Int.mod (k, n)
                in
                  if row = col then RealBall.one
                  else if Int.< (row, col) then RealBall.zero
                  else realRoundBall (prec, Array.sub (lArr, k))
                end)
              val uVec = Vector.tabulate (Int.* (n, n), fn k =>
                let
                  val row = Int.div (k, n)
                  val col = Int.mod (k, n)
                in
                  if Int.> (row, col) then RealBall.zero
                  else realRoundBall (prec, Array.sub (arr, k))
                end)
            in
              SOME {
                perm = List.tabulate (n, fn i => Array.sub (perm, i)),
                l = {rows = n, cols = n, data = lVec},
                u = {rows = n, cols = n, data = uVec},
                sign = !signRef
              }
            end
        end
    end

  fun complexLu (prec : int) (a : complex_mat)
      : {perm : int list, l : complex_mat, u : complex_mat, sign : int} option =
    let
      val () = checkPrec prec
      val r = #rows a
      val c = #cols a
      val () = checkSquare (r, c, "complexLu")
      val n = r
      val d = #data a
    in
      if not (Vector.all ComplexBall.isFinite d) then NONE
      else
        let
          val wp = workPrec (prec, n)
          val arr = Array.tabulate (Int.* (n, n), fn i => Vector.sub (d, i))
          val lArr = Array.array (Int.* (n, n), ComplexBall.zero)
          val perm = Array.tabulate (n, fn i => i)
          val signRef = ref 1
          fun factor k =
            if Int.>= (k, n) then true
            else
              let
                fun findPivot (row, bestR, bestMag) =
                  if Int.>= (row, n) then bestR
                  else
                    let val z = Array.sub (arr, idx (n, row, k))
                    in
                      if not (ComplexBall.isFinite z) orelse ComplexBall.containsZero z then
                        findPivot (Int.+ (row, 1), bestR, bestMag)
                      else
                        let val m = complexPivotLower z
                        in
                          if case bestR of NONE => true | SOME _ => Mag.compare (m, bestMag) = GREATER then
                            findPivot (Int.+ (row, 1), SOME row, m)
                          else findPivot (Int.+ (row, 1), bestR, bestMag)
                        end
                    end
              in
                case findPivot (k, NONE, Mag.zero) of
                  NONE => false
                | SOME p =>
                    let
                      val () =
                        if op <> (p, k) then
                          let
                            val tp = Array.sub (perm, k)
                            val () = Array.update (perm, k, Array.sub (perm, p))
                            val () = Array.update (perm, p, tp)
                            val () = signRef := Int.~ (!signRef)
                            fun swapU col =
                              if Int.>= (col, n) then ()
                              else
                                let val t = Array.sub (arr, idx (n, k, col))
                                in
                                  Array.update (arr, idx (n, k, col), Array.sub (arr, idx (n, p, col)));
                                  Array.update (arr, idx (n, p, col), t);
                                  swapU (Int.+ (col, 1))
                                end
                            fun swapL col =
                              if Int.>= (col, k) then ()
                              else
                                let val t = Array.sub (lArr, idx (n, k, col))
                                in
                                  Array.update (lArr, idx (n, k, col), Array.sub (lArr, idx (n, p, col)));
                                  Array.update (lArr, idx (n, p, col), t);
                                  swapL (Int.+ (col, 1))
                                end
                          in
                            swapU k;
                            swapL 0
                          end
                        else ()
                      val () = Array.update (lArr, idx (n, k, k), ComplexBall.one)
                      val piv = Array.sub (arr, idx (n, k, k))
                      fun elimRow i =
                        if Int.>= (i, n) then ()
                        else
                          let
                            val factorVal = ComplexBall.divide wp (Array.sub (arr, idx (n, i, k)), piv)
                            val () = Array.update (lArr, idx (n, i, k), factorVal)
                            val () = Array.update (arr, idx (n, i, k), ComplexBall.zero)
                            fun elimCol j =
                              if Int.>= (j, n) then ()
                              else
                                let
                                  val uij = Array.sub (arr, idx (n, i, j))
                                  val ukj = Array.sub (arr, idx (n, k, j))
                                in
                                  Array.update (arr, idx (n, i, j),
                                    ComplexBall.sub wp (uij, ComplexBall.mul wp (factorVal, ukj)));
                                  elimCol (Int.+ (j, 1))
                                end
                          in
                            elimCol (Int.+ (k, 1));
                            elimRow (Int.+ (i, 1))
                          end
                    in
                      elimRow (Int.+ (k, 1));
                      factor (Int.+ (k, 1))
                    end
              end
        in
          if not (factor 0) then NONE
          else
            let
              val lVec = Vector.tabulate (Int.* (n, n), fn k =>
                let
                  val row = Int.div (k, n)
                  val col = Int.mod (k, n)
                in
                  if row = col then ComplexBall.one
                  else if Int.< (row, col) then ComplexBall.zero
                  else complexRoundBall (prec, Array.sub (lArr, k))
                end)
              val uVec = Vector.tabulate (Int.* (n, n), fn k =>
                let
                  val row = Int.div (k, n)
                  val col = Int.mod (k, n)
                in
                  if Int.> (row, col) then ComplexBall.zero
                  else complexRoundBall (prec, Array.sub (arr, k))
                end)
            in
              SOME {
                perm = List.tabulate (n, fn i => Array.sub (perm, i)),
                l = {rows = n, cols = n, data = lVec},
                u = {rows = n, cols = n, data = uVec},
                sign = !signRef
              }
            end
        end
    end

  (* ---- Rump's verified linear solve and inverse ---- *)

  fun realInfNormMag (rows : int, cols : int, data : RealBall.t vector) : Mag.t =
    let
      fun rowSum (r, c, acc) =
        if Int.>= (c, cols) then acc
        else rowSum (r, Int.+ (c, 1), Mag.add (acc, realMagUpper (Vector.sub (data, idx (cols, r, c)))))
      fun loop (r, acc) =
        if Int.>= (r, rows) then acc
        else loop (Int.+ (r, 1), Mag.max (acc, rowSum (r, 0, Mag.zero)))
    in
      loop (0, Mag.zero)
    end

  fun complexInfNormMag (rows : int, cols : int, data : ComplexBall.t vector) : Mag.t =
    let
      fun rowSum (r, c, acc) =
        if Int.>= (c, cols) then acc
        else rowSum (r, Int.+ (c, 1), Mag.add (acc, complexMagUpper (Vector.sub (data, idx (cols, r, c)))))
      fun loop (r, acc) =
        if Int.>= (r, rows) then acc
        else loop (Int.+ (r, 1), Mag.max (acc, rowSum (r, 0, Mag.zero)))
    in
      loop (0, Mag.zero)
    end

  fun realSolve (prec : int) (a : real_mat, b : real_mat) : real_mat option =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realSolve")
      val m = #cols b
      val () =
        if op <> (#rows b, n) then
          MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.realSolve",
            "row dimension mismatch between A and B")
        else ()
      val aData = #data a
      val bData = #data b
    in
      if not (Vector.all RealBall.isFinite aData andalso Vector.all RealBall.isFinite bData) then
        NONE
      else
        let
          val aMid = Vector.map RealBall.mid aData
          val bMid = Vector.map RealBall.mid bData
          val idMid = Vector.tabulate (Int.* (n, n), fn k =>
            if Int.div (k, n) = Int.mod (k, n) then BigFloat.one else BigFloat.zero)
          val aExact = Vector.all RealBall.isExact aData
          val initWp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (64, Int.* (4, n))))
          val maxTryWp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (512, Int.* (12, n))))
          val refineThresh = Mag.from2Exp (IntInf.fromInt ~16)
          fun attempt wp =
            case bfLuFactor (wp, n, aMid) of
              NONE => NONE
            | SOME (lu, perm) =>
                let
                  val rArr = bfLuApply (wp, n, lu, perm, n, idMid)
                  val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 48))
                  val rBall : real_mat = {rows = n, cols = n, data = Vector.map RealBall.fromBigFloat (arrToVec rArr)}
                  val ra = realMul wp2 (rBall, a)
                  val eMat = realSubMat wp2 (realIdentity n, ra)
                  val alpha = realInfNormMag (n, n, #data eMat)
                  val shouldRetry =
                    Int.< (wp, maxTryWp) andalso
                    Mag.compare (alpha, refineThresh) <> LESS andalso
                    (aExact orelse
                     let
                       val aMidBall : real_mat = {rows = n, cols = n, data = Vector.map RealBall.fromBigFloat aMid}
                       val eMid = realSubMat wp2 (realIdentity n, realMul wp2 (rBall, aMidBall))
                       val alphaMid = realInfNormMag (n, n, #data eMid)
                     in
                       Mag.compare (alphaMid, refineThresh) <> LESS
                     end)
                in
                  if shouldRetry then
                    attempt (Int.min (maxTryWp, Int.* (2, wp)))
                  else if Mag.compare (alpha, Mag.one) <> LESS then NONE
                  else
                    let
                      val xArr = bfLuApply (wp, n, lu, perm, m, bMid)
                      val xTilde : real_mat = {rows = n, cols = m,
                        data = Vector.map RealBall.fromBigFloat (arrToVec xArr)}
                      val ax = realMul wp2 (a, xTilde)
                      val res = realSubMat wp2 (b, ax)
                      val fMat = realMul wp2 (rBall, res)
                      val fData = #data fMat
                      val xData = #data xTilde
                      val oneMinusAlpha = Mag.subLower (Mag.one, alpha)
                    in
                      if Mag.isZero oneMinusAlpha then NONE
                      else
                        let
                          val colErr = Vector.tabulate (m, fn j =>
                            let
                              fun maxRow (i, acc) =
                                if Int.>= (i, n) then acc
                                else maxRow (Int.+ (i, 1),
                                       Mag.max (acc, realMagUpper (Vector.sub (fData, idx (m, i, j)))))
                              val fj = maxRow (0, Mag.zero)
                            in
                              Mag.divide (Mag.mul (alpha, fj), oneMinusAlpha)
                            end)
                          val outData = Vector.tabulate (Int.* (n, m), fn k =>
                            let
                              val j = Int.mod (k, m)
                              val s = RealBall.add wp2 (Vector.sub (xData, k), Vector.sub (fData, k))
                            in
                              realRoundBall (prec, RealBall.addError (s, Vector.sub (colErr, j)))
                            end)
                        in
                          SOME {rows = n, cols = m, data = outData}
                        end
                    end
                end
        in
          attempt initWp
        end
    end

  fun realInv (prec : int) (a : real_mat) : real_mat option =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realInv")
    in
      if n = 1 then
        let val x = Vector.sub (#data a, 0)
        in
          if not (RealBall.isFinite x) orelse RealBall.containsZero x then NONE
          else SOME {rows = 1, cols = 1, data = Vector.fromList [RealBall.inv prec x]}
        end
      else realSolve prec (a, realIdentity n)
    end

  fun complexSolve (prec : int) (a : complex_mat, b : complex_mat) : complex_mat option =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexSolve")
      val m = #cols b
      val () =
        if op <> (#rows b, n) then
          MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.complexSolve",
            "row dimension mismatch between A and B")
        else ()
      val aData = #data a
      val bData = #data b
    in
      if not (Vector.all ComplexBall.isFinite aData andalso Vector.all ComplexBall.isFinite bData) then
        NONE
      else
        let
          fun cbMid z = (RealBall.mid (ComplexBall.re z), RealBall.mid (ComplexBall.im z))
          fun cbFromBfc (r, i) = ComplexBall.rect (RealBall.fromBigFloat r, RealBall.fromBigFloat i)
          val aMid = Vector.map cbMid aData
          val bMid = Vector.map cbMid bData
          val idMid = Vector.tabulate (Int.* (n, n), fn k =>
            if Int.div (k, n) = Int.mod (k, n) then bfcOne else bfcZero)
          val aExact = Vector.all ComplexBall.isExact aData
          val initWp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (64, Int.* (4, n))))
          val maxTryWp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (512, Int.* (12, n))))
          val refineThresh = Mag.from2Exp (IntInf.fromInt ~16)
          fun attempt wp =
            case bfcLuFactor (wp, n, aMid) of
              NONE => NONE
            | SOME (lu, perm) =>
                let
                  val rArr = bfcLuApply (wp, n, lu, perm, n, idMid)
                  val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (wp, 48))
                  val rBall : complex_mat = {rows = n, cols = n, data = Vector.map cbFromBfc (arrToVec rArr)}
                  val ra = complexMul wp2 (rBall, a)
                  val eMat = complexSubMat wp2 (complexIdentity n, ra)
                  val alpha = complexInfNormMag (n, n, #data eMat)
                  val shouldRetry =
                    Int.< (wp, maxTryWp) andalso
                    Mag.compare (alpha, refineThresh) <> LESS andalso
                    (aExact orelse
                     let
                       val aMidBall : complex_mat = {rows = n, cols = n, data = Vector.map cbFromBfc aMid}
                       val eMid = complexSubMat wp2 (complexIdentity n, complexMul wp2 (rBall, aMidBall))
                       val alphaMid = complexInfNormMag (n, n, #data eMid)
                     in
                       Mag.compare (alphaMid, refineThresh) <> LESS
                     end)
                in
                  if shouldRetry then
                    attempt (Int.min (maxTryWp, Int.* (2, wp)))
                  else if Mag.compare (alpha, Mag.one) <> LESS then NONE
                  else
                    let
                      val xArr = bfcLuApply (wp, n, lu, perm, m, bMid)
                      val xTilde : complex_mat = {rows = n, cols = m,
                        data = Vector.map cbFromBfc (arrToVec xArr)}
                      val ax = complexMul wp2 (a, xTilde)
                      val res = complexSubMat wp2 (b, ax)
                      val fMat = complexMul wp2 (rBall, res)
                      val fData = #data fMat
                      val xData = #data xTilde
                      val oneMinusAlpha = Mag.subLower (Mag.one, alpha)
                    in
                      if Mag.isZero oneMinusAlpha then NONE
                      else
                        let
                          val colErr = Vector.tabulate (m, fn j =>
                            let
                              fun maxRow (i, acc) =
                                if Int.>= (i, n) then acc
                                else maxRow (Int.+ (i, 1),
                                       Mag.max (acc, complexMagUpper (Vector.sub (fData, idx (m, i, j)))))
                              val fj = maxRow (0, Mag.zero)
                            in
                              Mag.divide (Mag.mul (alpha, fj), oneMinusAlpha)
                            end)
                          val outData = Vector.tabulate (Int.* (n, m), fn k =>
                            let
                              val j = Int.mod (k, m)
                              val s = ComplexBall.add wp2 (Vector.sub (xData, k), Vector.sub (fData, k))
                            in
                              complexRoundBall (prec, ComplexBall.addError (s, Vector.sub (colErr, j)))
                            end)
                        in
                          SOME {rows = n, cols = m, data = outData}
                        end
                    end
                end
        in
          attempt initWp
        end
    end

  fun complexInv (prec : int) (a : complex_mat) : complex_mat option =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexInv")
    in
      if n = 1 then
        let val z = Vector.sub (#data a, 0)
        in
          if not (ComplexBall.isFinite z) orelse ComplexBall.containsZero z then NONE
          else SOME {rows = 1, cols = 1, data = Vector.fromList [ComplexBall.inv prec z]}
        end
      else complexSolve prec (a, complexIdentity n)
    end

  (* ---- Berkowitz division-free characteristic polynomial ---- *)

  fun berkowitzPoly (addFn : int -> 'a * 'a -> 'a,
                     subFn : int -> 'a * 'a -> 'a,
                     mulFn : int -> 'a * 'a -> 'a,
                     negFn : 'a -> 'a,
                     isZeroFn : 'a -> bool,
                     zeroVal : 'a,
                     oneVal : 'a)
                    (wp : int, n : int, data : 'a vector) : 'a vector =
    let
      (* Border from bottom-right k = n-1 down to 0 *)
      fun step (k, p : 'a vector) : 'a vector =
        let
          val m = Int.- (n, Int.+ (k, 1)) (* size of M = (n-k-1) x (n-k-1) *)
          val a = Vector.sub (data, idx (n, k, k))
        in
          if m = 0 then Vector.fromList [negFn a, oneVal]
          else
            let
              (* R = row k, cols k+1..n-1; v = col k, rows k+1..n-1 *)
              val rVec = Vector.tabulate (m, fn j => Vector.sub (data, idx (n, k, Int.+ (k, Int.+ (1, j)))))
              val vArr = Array.tabulate (m, fn i => Vector.sub (data, idx (n, Int.+ (k, Int.+ (1, i)), k)))
              (* s_j = R * M^j * C for j = 0 .. m-1 *)
              val sArr = Array.array (m, zeroVal)
              fun computeS j =
                if Int.>= (j, m) then ()
                else
                  let
                    fun dotLoop (t, acc) =
                      if Int.>= (t, m) then acc
                      else
                        let
                          val rt = Vector.sub (rVec, t)
                          val vt = Array.sub (vArr, t)
                        in
                          if isZeroFn rt orelse isZeroFn vt then dotLoop (Int.+ (t, 1), acc)
                          else dotLoop (Int.+ (t, 1), addFn wp (acc, mulFn wp (rt, vt)))
                        end
                    val sj = dotLoop (0, zeroVal)
                    val () = Array.update (sArr, j, sj)
                  in
                    if Int.< (Int.+ (j, 1), m) then
                      let
                        val nextV = Array.tabulate (m, fn row =>
                          let
                            fun mvLoop (col, acc) =
                              if Int.>= (col, m) then acc
                              else
                                let
                                  val mrc = Vector.sub (data, idx (n, Int.+ (k, Int.+ (1, row)), Int.+ (k, Int.+ (1, col))))
                                  val vc = Array.sub (vArr, col)
                                in
                                  if isZeroFn mrc orelse isZeroFn vc then mvLoop (Int.+ (col, 1), acc)
                                  else mvLoop (Int.+ (col, 1), addFn wp (acc, mulFn wp (mrc, vc)))
                                end
                          in
                            mvLoop (0, zeroVal)
                          end)
                      in
                        Array.copy {src = nextV, dst = vArr, di = 0};
                        computeS (Int.+ (j, 1))
                      end
                    else ()
                  end
              val () = computeS 0
              val pNew = Vector.tabulate (Int.+ (m, 2), fn r =>
                if r = Int.+ (m, 1) then oneVal
                else
                  let
                    val pPrev = if Int.> (r, 0) then Vector.sub (p, Int.- (r, 1)) else zeroVal
                    val pr = Vector.sub (p, r)
                    val termA = if isZeroFn a orelse isZeroFn pr then pPrev
                                else subFn wp (pPrev, mulFn wp (a, pr))
                    val kMax = Int.- (m, r)
                    fun sLoop (j, acc) =
                      if Int.>= (j, kMax) then acc
                      else
                        let
                          val sj = Array.sub (sArr, j)
                          val pIdx = Vector.sub (p, Int.+ (r, Int.+ (1, j)))
                        in
                          if isZeroFn sj orelse isZeroFn pIdx then sLoop (Int.+ (j, 1), acc)
                          else sLoop (Int.+ (j, 1), subFn wp (acc, mulFn wp (sj, pIdx)))
                        end
                  in
                    sLoop (0, termA)
                  end)
            in
              pNew
            end
        end
      fun loop (k, p) =
        if Int.< (k, 0) then p
        else loop (Int.- (k, 1), step (k, p))
    in
      loop (Int.- (n, 1), Vector.fromList [oneVal])
    end

  fun realCharPoly (prec : int) (a : real_mat) : BallSeries.real_series =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realCharPoly")
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (64, Int.* (4, n))))
      val p = berkowitzPoly (RealBall.add, RealBall.sub, RealBall.mul, RealBall.neg,
                             RealBall.isZero, RealBall.zero, RealBall.one)
                            (wp, n, #data a)
      val coeffs = List.tabulate (Vector.length p, fn i => realRoundBall (prec, Vector.sub (p, i)))
    in
      BallSeries.realFromList coeffs
    end

  fun complexCharPoly (prec : int) (a : complex_mat) : BallSeries.complex_series =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexCharPoly")
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (64, Int.* (4, n))))
      val p = berkowitzPoly (ComplexBall.add, ComplexBall.sub, ComplexBall.mul, ComplexBall.neg,
                             ComplexBall.isZero, ComplexBall.zero, ComplexBall.one)
                            (wp, n, #data a)
      val coeffs = List.tabulate (Vector.length p, fn i => complexRoundBall (prec, Vector.sub (p, i)))
    in
      BallSeries.complexFromList coeffs
    end

  (* ---- Certified Determinant (LU + Hadamard fallback + Berkowitz intersect for small n) ---- *)

  fun realDet (prec : int) (a : real_mat) : RealBall.t =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realDet")
      val d = #data a
    in
      if n = 1 then realRoundBall (prec, Vector.sub (d, 0))
      else if n = 2 then
        let
          val wp = workPrec (prec, 4)
          val t1 = RealBall.mul wp (Vector.sub (d, 0), Vector.sub (d, 3))
          val t2 = RealBall.mul wp (Vector.sub (d, 1), Vector.sub (d, 2))
        in
          realRoundBall (prec, RealBall.sub wp (t1, t2))
        end
      else if not (Vector.all RealBall.isFinite d) then RealBall.indeterminate
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (64, Int.* (6, n))))
          val arr = matToArr d
          fun hadamardRem k =
            let
              fun colNorm j =
                let
                  fun sumSq (i, acc) =
                    if Int.>= (i, n) then Mag.sqrt acc
                    else sumSq (Int.+ (i, 1), Mag.add (acc, Mag.sqr (realMagUpper (Array.sub (arr, idx (n, i, j))))))
                in
                  sumSq (k, Mag.zero)
                end
              fun prodCols (j, acc) =
                if Int.>= (j, n) then acc
                else
                  let val cn = colNorm j
                  in
                    if Mag.isInf cn orelse Mag.isInf acc then Mag.posInf
                    else prodCols (Int.+ (j, 1), Mag.mul (acc, cn))
                  end
            in
              prodCols (k, Mag.one)
            end
          fun luStep (k, prod, sign) =
            if Int.>= (k, n) then
              if sign < 0 then RealBall.neg prod else prod
            else
              let
                fun findPivot (row, bestR, bestMag) =
                  if Int.>= (row, n) then bestR
                  else
                    let val x = Array.sub (arr, idx (n, row, k))
                    in
                      if not (RealBall.isFinite x) orelse RealBall.containsZero x then
                        findPivot (Int.+ (row, 1), bestR, bestMag)
                      else
                        let val m = realPivotLower x
                        in
                          if case bestR of NONE => true | SOME _ => Mag.compare (m, bestMag) = GREATER then
                            findPivot (Int.+ (row, 1), SOME row, m)
                          else findPivot (Int.+ (row, 1), bestR, bestMag)
                        end
                    end
              in
                case findPivot (k, NONE, Mag.zero) of
                  NONE =>
                    let
                      val remBound = hadamardRem k
                      val magProd = realMagUpper prod
                      val err =
                        if Mag.isInf remBound orelse Mag.isInf magProd then Mag.posInf
                        else Mag.mul (magProd, remBound)
                    in
                      if Mag.isInf err then RealBall.indeterminate
                      else if Mag.isZero err then RealBall.zero
                      else RealBall.fromMidRad (BigFloat.zero, err)
                    end
                | SOME p =>
                    let
                      val sign' =
                        if op <> (p, k) then
                          let
                            fun swapCol c =
                              if Int.>= (c, n) then ()
                              else
                                let val t = Array.sub (arr, idx (n, k, c))
                                in
                                  Array.update (arr, idx (n, k, c), Array.sub (arr, idx (n, p, c)));
                                  Array.update (arr, idx (n, p, c), t);
                                  swapCol (Int.+ (c, 1))
                                end
                          in
                            swapCol k;
                            Int.~ sign
                          end
                        else sign
                      val piv = Array.sub (arr, idx (n, k, k))
                      val prod' = RealBall.mul wp (prod, piv)
                      fun elimRow i =
                        if Int.>= (i, n) then ()
                        else
                          let
                            val xik = Array.sub (arr, idx (n, i, k))
                          in
                            if RealBall.isZero xik then elimRow (Int.+ (i, 1))
                            else
                              let
                                val f = RealBall.divide wp (xik, piv)
                                fun elimCol j =
                                  if Int.>= (j, n) then ()
                                  else
                                    let
                                      val uij = Array.sub (arr, idx (n, i, j))
                                      val ukj = Array.sub (arr, idx (n, k, j))
                                    in
                                      Array.update (arr, idx (n, i, j),
                                        RealBall.sub wp (uij, RealBall.mul wp (f, ukj)));
                                      elimCol (Int.+ (j, 1))
                                    end
                              in
                                elimCol (Int.+ (k, 1));
                                elimRow (Int.+ (i, 1))
                              end
                          end
                    in
                      elimRow (Int.+ (k, 1));
                      luStep (Int.+ (k, 1), prod', sign')
                    end
              end
          val detLu = luStep (0, RealBall.one, 1)
          val res =
            if Int.<= (n, 16) andalso Int.< (RealBall.relAccuracyBits detLu, prec) then
              let
                val cp = berkowitzPoly (RealBall.add, RealBall.sub, RealBall.mul, RealBall.neg,
                                        RealBall.isZero, RealBall.zero, RealBall.one)
                                       (wp, n, d)
                val c0 = Vector.sub (cp, 0)
                val detB = if Int.mod (n, 2) = 1 then RealBall.neg c0 else c0
              in
                case RealBall.intersect wp (detLu, detB) of
                  SOME b => b
                | NONE => detLu
              end
            else detLu
        in
          realRoundBall (prec, res)
        end
    end

  fun complexDet (prec : int) (a : complex_mat) : ComplexBall.t =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexDet")
      val d = #data a
    in
      if n = 1 then complexRoundBall (prec, Vector.sub (d, 0))
      else if n = 2 then
        let
          val wp = workPrec (prec, 4)
          val t1 = ComplexBall.mul wp (Vector.sub (d, 0), Vector.sub (d, 3))
          val t2 = ComplexBall.mul wp (Vector.sub (d, 1), Vector.sub (d, 2))
        in
          complexRoundBall (prec, ComplexBall.sub wp (t1, t2))
        end
      else if not (Vector.all ComplexBall.isFinite d) then ComplexBall.indeterminate
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.max (64, Int.* (6, n))))
          val arr = matToArr d
          fun hadamardRem k =
            let
              fun colNorm j =
                let
                  fun sumSq (i, acc) =
                    if Int.>= (i, n) then Mag.sqrt acc
                    else sumSq (Int.+ (i, 1), Mag.add (acc, Mag.sqr (complexMagUpper (Array.sub (arr, idx (n, i, j))))))
                in
                  sumSq (k, Mag.zero)
                end
              fun prodCols (j, acc) =
                if Int.>= (j, n) then acc
                else
                  let val cn = colNorm j
                  in
                    if Mag.isInf cn orelse Mag.isInf acc then Mag.posInf
                    else prodCols (Int.+ (j, 1), Mag.mul (acc, cn))
                  end
            in
              prodCols (k, Mag.one)
            end
          fun luStep (k, prod, sign) =
            if Int.>= (k, n) then
              if sign < 0 then ComplexBall.neg prod else prod
            else
              let
                fun findPivot (row, bestR, bestMag) =
                  if Int.>= (row, n) then bestR
                  else
                    let val z = Array.sub (arr, idx (n, row, k))
                    in
                      if not (ComplexBall.isFinite z) orelse ComplexBall.containsZero z then
                        findPivot (Int.+ (row, 1), bestR, bestMag)
                      else
                        let val m = complexPivotLower z
                        in
                          if case bestR of NONE => true | SOME _ => Mag.compare (m, bestMag) = GREATER then
                            findPivot (Int.+ (row, 1), SOME row, m)
                          else findPivot (Int.+ (row, 1), bestR, bestMag)
                        end
                    end
              in
                case findPivot (k, NONE, Mag.zero) of
                  NONE =>
                    let
                      val remBound = hadamardRem k
                      val magProd = complexMagUpper prod
                      val err =
                        if Mag.isInf remBound orelse Mag.isInf magProd then Mag.posInf
                        else Mag.mul (magProd, remBound)
                    in
                      if Mag.isInf err then ComplexBall.indeterminate
                      else if Mag.isZero err then ComplexBall.zero
                      else ComplexBall.addError (ComplexBall.zero, err)
                    end
                | SOME p =>
                    let
                      val sign' =
                        if op <> (p, k) then
                          let
                            fun swapCol c =
                              if Int.>= (c, n) then ()
                              else
                                let val t = Array.sub (arr, idx (n, k, c))
                                in
                                  Array.update (arr, idx (n, k, c), Array.sub (arr, idx (n, p, c)));
                                  Array.update (arr, idx (n, p, c), t);
                                  swapCol (Int.+ (c, 1))
                                end
                          in
                            swapCol k;
                            Int.~ sign
                          end
                        else sign
                      val piv = Array.sub (arr, idx (n, k, k))
                      val prod' = ComplexBall.mul wp (prod, piv)
                      fun elimRow i =
                        if Int.>= (i, n) then ()
                        else
                          let
                            val xik = Array.sub (arr, idx (n, i, k))
                          in
                            if ComplexBall.isZero xik then elimRow (Int.+ (i, 1))
                            else
                              let
                                val f = ComplexBall.divide wp (xik, piv)
                                fun elimCol j =
                                  if Int.>= (j, n) then ()
                                  else
                                    let
                                      val uij = Array.sub (arr, idx (n, i, j))
                                      val ukj = Array.sub (arr, idx (n, k, j))
                                    in
                                      Array.update (arr, idx (n, i, j),
                                        ComplexBall.sub wp (uij, ComplexBall.mul wp (f, ukj)));
                                      elimCol (Int.+ (j, 1))
                                    end
                              in
                                elimCol (Int.+ (k, 1));
                                elimRow (Int.+ (i, 1))
                              end
                          end
                    in
                      elimRow (Int.+ (k, 1));
                      luStep (Int.+ (k, 1), prod', sign')
                    end
              end
          val detLu = luStep (0, ComplexBall.one, 1)
          val res =
            if Int.<= (n, 16) andalso Int.< (ComplexBall.relAccuracyBits detLu, prec) then
              let
                val cp = berkowitzPoly (ComplexBall.add, ComplexBall.sub, ComplexBall.mul, ComplexBall.neg,
                                        ComplexBall.isZero, ComplexBall.zero, ComplexBall.one)
                                       (wp, n, d)
                val c0 = Vector.sub (cp, 0)
                val detB = if Int.mod (n, 2) = 1 then ComplexBall.neg c0 else c0
              in
                case ComplexBall.intersect wp (detLu, detB) of
                  SOME b => b
                | NONE => detLu
              end
            else detLu
        in
          complexRoundBall (prec, res)
        end
    end

  (* ---- Householder QR factorization ---- *)

  fun realQr (prec : int) (a : real_mat) : {q : real_mat, r : real_mat} =
    let
      val () = checkPrec prec
      val m = #rows a
      val n = #cols a
      val wp = workPrec (prec, Int.max (m, n))
      val rArr = matToArr (#data a)
      val qArr = Array.tabulate (Int.* (m, m), fn k =>
        if Int.div (k, m) = Int.mod (k, m) then RealBall.one else RealBall.zero)
      val steps = Int.min (Int.- (m, 1), n)
      fun step k =
        if Int.>= (k, steps) then ()
        else
          let
            val len = Int.- (m, k)
            fun allBelowZero i =
              if Int.>= (i, m) then true
              else if RealBall.isZero (Array.sub (rArr, idx (n, i, k))) then allBelowZero (Int.+ (i, 1))
              else false
          in
            if allBelowZero (Int.+ (k, 1)) then step (Int.+ (k, 1))
            else
              let
                fun sumSq (i, acc) =
                  if Int.>= (i, m) then safeSumSqSqrt (wp, wp, acc)
                  else sumSq (Int.+ (i, 1), RealBall.add wp (acc, RealBall.sqr wp (Array.sub (rArr, idx (n, i, k)))))
                val sigma = sumSq (k, RealBall.zero)
                val x0 = Array.sub (rArr, idx (n, k, k))
                val s = if BigFloat.ge (RealBall.mid x0, BigFloat.zero) then 1 else ~1
                val sSigma = if s > 0 then sigma else RealBall.neg sigma
                val v0 = RealBall.add wp (x0, sSigma)
                val v = Vector.tabulate (len, fn j =>
                  if j = 0 then v0 else Array.sub (rArr, idx (n, Int.+ (k, j), k)))
                fun vNormSq (j, acc) =
                  if Int.>= (j, len) then acc
                  else vNormSq (Int.+ (j, 1), RealBall.add wp (acc, RealBall.sqr wp (Vector.sub (v, j))))
                val v2 = vNormSq (0, RealBall.zero)
                val beta = RealBall.divide wp (RealBall.fromInt 2, v2)
                (* Update R[:, k+1..n-1] *)
                fun updRCol c =
                  if Int.>= (c, n) then ()
                  else
                    let
                      fun dot (j, acc) =
                        if Int.>= (j, len) then acc
                        else
                          let
                            val vj = Vector.sub (v, j)
                            val rc = Array.sub (rArr, idx (n, Int.+ (k, j), c))
                          in
                            if RealBall.isZero vj orelse RealBall.isZero rc then dot (Int.+ (j, 1), acc)
                            else dot (Int.+ (j, 1), RealBall.add wp (acc, RealBall.mul wp (vj, rc)))
                          end
                      val t = RealBall.mul wp (beta, dot (0, RealBall.zero))
                      fun subLoop j =
                        if Int.>= (j, len) then ()
                        else
                          let val pos = idx (n, Int.+ (k, j), c)
                          in
                            Array.update (rArr, pos,
                              RealBall.sub wp (Array.sub (rArr, pos), RealBall.mul wp (t, Vector.sub (v, j))));
                            subLoop (Int.+ (j, 1))
                          end
                    in
                      subLoop 0;
                      updRCol (Int.+ (c, 1))
                    end
                (* Update Q[0..m-1, k..m-1] *)
                fun updQRow r =
                  if Int.>= (r, m) then ()
                  else
                    let
                      fun dot (j, acc) =
                        if Int.>= (j, len) then acc
                        else
                          let
                            val vj = Vector.sub (v, j)
                            val qr = Array.sub (qArr, idx (m, r, Int.+ (k, j)))
                          in
                            if RealBall.isZero vj orelse RealBall.isZero qr then dot (Int.+ (j, 1), acc)
                            else dot (Int.+ (j, 1), RealBall.add wp (acc, RealBall.mul wp (qr, vj)))
                          end
                      val t = RealBall.mul wp (beta, dot (0, RealBall.zero))
                      fun subLoop j =
                        if Int.>= (j, len) then ()
                        else
                          let val pos = idx (m, r, Int.+ (k, j))
                          in
                            Array.update (qArr, pos,
                              RealBall.sub wp (Array.sub (qArr, pos), RealBall.mul wp (t, Vector.sub (v, j))));
                            subLoop (Int.+ (j, 1))
                          end
                    in
                      subLoop 0;
                      updQRow (Int.+ (r, 1))
                    end
                fun zeroCol i =
                  if Int.>= (i, m) then ()
                  else (Array.update (rArr, idx (n, i, k), RealBall.zero); zeroCol (Int.+ (i, 1)))
              in
                updRCol (Int.+ (k, 1));
                updQRow 0;
                Array.update (rArr, idx (n, k, k), RealBall.neg sSigma);
                zeroCol (Int.+ (k, 1));
                step (Int.+ (k, 1))
              end
          end
      val () = step 0
      val qVec = Vector.tabulate (Int.* (m, m), fn i => realRoundBall (prec, Array.sub (qArr, i)))
      val rVec = Vector.tabulate (Int.* (m, n), fn k =>
        let
          val row = Int.div (k, n)
          val col = Int.mod (k, n)
        in
          if Int.> (row, col) then RealBall.zero
          else realRoundBall (prec, Array.sub (rArr, k))
        end)
    in
      {q = {rows = m, cols = m, data = qVec},
       r = {rows = m, cols = n, data = rVec}}
    end

  fun complexQr (prec : int) (a : complex_mat) : {q : complex_mat, r : complex_mat} =
    let
      val () = checkPrec prec
      val m = #rows a
      val n = #cols a
      val wp = workPrec (prec, Int.max (m, n))
      val rArr = matToArr (#data a)
      val qArr = Array.tabulate (Int.* (m, m), fn k =>
        if Int.div (k, m) = Int.mod (k, m) then ComplexBall.one else ComplexBall.zero)
      val steps = Int.min (Int.- (m, 1), n)
      fun step k =
        if Int.>= (k, steps) then ()
        else
          let
            val len = Int.- (m, k)
            fun allBelowZero i =
              if Int.>= (i, m) then true
              else if ComplexBall.isZero (Array.sub (rArr, idx (n, i, k))) then allBelowZero (Int.+ (i, 1))
              else false
          in
            if allBelowZero (Int.+ (k, 1)) then step (Int.+ (k, 1))
            else
              let
                fun sumSq (i, acc) =
                  if Int.>= (i, m) then safeSumSqSqrt (wp, wp, acc)
                  else sumSq (Int.+ (i, 1), RealBall.add wp (acc, ComplexBall.absSq wp (Array.sub (rArr, idx (n, i, k)))))
                val sigma = sumSq (k, RealBall.zero)
                val x0 = Array.sub (rArr, idx (n, k, k))
                (* LAPACK-style unitary Householder reflector H = I - tau * v * v^H:
                   maps x -> -s * sigma * e_0 (real diagonal, no phase singularity at x0 = 0). *)
                val s = if BigFloat.ge (RealBall.mid (ComplexBall.re x0), BigFloat.zero) then 1 else ~1
                val sSigma = if s > 0 then sigma else RealBall.neg sigma
                val v0 = ComplexBall.add wp (x0, ComplexBall.fromRealBall sSigma)
                val newDiag = ComplexBall.fromRealBall (RealBall.neg sSigma)
                val v = Vector.tabulate (len, fn j =>
                  if j = 0 then v0 else Array.sub (rArr, idx (n, Int.+ (k, j), k)))
                val sx0 = if s > 0 then x0 else ComplexBall.neg x0
                val vhx = ComplexBall.scale wp (sigma, ComplexBall.add wp (ComplexBall.fromRealBall sigma, sx0))
                val tau = ComplexBall.inv wp vhx
                val tauConj = ComplexBall.conj tau
                (* Left multiply R[:, k+1..n-1] by H = I - tau * v * v^H *)
                fun updRCol c =
                  if Int.>= (c, n) then ()
                  else
                    let
                      fun dot (j, acc) =
                        if Int.>= (j, len) then acc
                        else
                          let
                            val vj = Vector.sub (v, j)
                            val rc = Array.sub (rArr, idx (n, Int.+ (k, j), c))
                          in
                            if ComplexBall.isZero vj orelse ComplexBall.isZero rc then dot (Int.+ (j, 1), acc)
                            else dot (Int.+ (j, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (ComplexBall.conj vj, rc)))
                          end
                      val t = ComplexBall.mul wp (tau, dot (0, ComplexBall.zero))
                      fun subLoop j =
                        if Int.>= (j, len) then ()
                        else
                          let val pos = idx (n, Int.+ (k, j), c)
                          in
                            Array.update (rArr, pos,
                              ComplexBall.sub wp (Array.sub (rArr, pos), ComplexBall.mul wp (t, Vector.sub (v, j))));
                            subLoop (Int.+ (j, 1))
                          end
                    in
                      subLoop 0;
                      updRCol (Int.+ (c, 1))
                    end
                (* Right multiply Q[0..m-1, k..m-1] by H^H = I - conj(tau) * v * v^H *)
                fun updQRow r =
                  if Int.>= (r, m) then ()
                  else
                    let
                      fun dot (j, acc) =
                        if Int.>= (j, len) then acc
                        else
                          let
                            val vj = Vector.sub (v, j)
                            val qr = Array.sub (qArr, idx (m, r, Int.+ (k, j)))
                          in
                            if ComplexBall.isZero vj orelse ComplexBall.isZero qr then dot (Int.+ (j, 1), acc)
                            else dot (Int.+ (j, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (qr, vj)))
                          end
                      val t = ComplexBall.mul wp (tauConj, dot (0, ComplexBall.zero))
                      fun subLoop j =
                        if Int.>= (j, len) then ()
                        else
                          let val pos = idx (m, r, Int.+ (k, j))
                          in
                            Array.update (qArr, pos,
                              ComplexBall.sub wp (Array.sub (qArr, pos),
                                ComplexBall.mul wp (t, ComplexBall.conj (Vector.sub (v, j)))));
                            subLoop (Int.+ (j, 1))
                          end
                    in
                      subLoop 0;
                      updQRow (Int.+ (r, 1))
                    end
                fun zeroCol i =
                  if Int.>= (i, m) then ()
                  else (Array.update (rArr, idx (n, i, k), ComplexBall.zero); zeroCol (Int.+ (i, 1)))
              in
                updRCol (Int.+ (k, 1));
                updQRow 0;
                Array.update (rArr, idx (n, k, k), newDiag);
                zeroCol (Int.+ (k, 1));
                step (Int.+ (k, 1))
              end
          end
      val () = step 0
      val qVec = Vector.tabulate (Int.* (m, m), fn i => complexRoundBall (prec, Array.sub (qArr, i)))
      val rVec = Vector.tabulate (Int.* (m, n), fn k =>
        let
          val row = Int.div (k, n)
          val col = Int.mod (k, n)
        in
          if Int.> (row, col) then ComplexBall.zero
          else complexRoundBall (prec, Array.sub (rArr, k))
        end)
    in
      {q = {rows = m, cols = m, data = qVec},
       r = {rows = m, cols = n, data = rVec}}
    end

  (* ---- Cholesky factorization ---- *)

  fun realCholesky (prec : int) (a : real_mat) : real_mat option =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realCholesky")
      val d = #data a
      fun checkSym i =
        if Int.>= (i, n) then true
        else
          let
            fun checkCol j =
              if Int.>= (j, i) then checkSym (Int.+ (i, 1))
              else if RealBall.overlaps (Vector.sub (d, idx (n, i, j)), Vector.sub (d, idx (n, j, i))) then
                checkCol (Int.+ (j, 1))
              else false
          in
            checkCol 0
          end
    in
      if not (Vector.all RealBall.isFinite d) orelse not (checkSym 0) then NONE
      else
        let
          val wp = workPrec (prec, n)
          val lArr = Array.array (Int.* (n, n), RealBall.zero)
          fun colLoop j =
            if Int.>= (j, n) then true
            else
              let
                fun sumSq (k, acc) =
                  if Int.>= (k, j) then acc
                  else sumSq (Int.+ (k, 1), RealBall.add wp (acc, RealBall.sqr wp (Array.sub (lArr, idx (n, j, k)))))
                val diag = RealBall.sub wp (Vector.sub (d, idx (n, j, j)), sumSq (0, RealBall.zero))
              in
                if not (RealBall.isPositive diag) then false
                else
                  let
                    val ljj = RealBall.sqrt wp diag
                    val () = Array.update (lArr, idx (n, j, j), ljj)
                    fun rowLoop i =
                      if Int.>= (i, n) then ()
                      else
                        let
                          val aij =
                            case RealBall.intersect wp (Vector.sub (d, idx (n, i, j)), Vector.sub (d, idx (n, j, i))) of
                              SOME v => v
                            | NONE => Vector.sub (d, idx (n, i, j))
                          fun dot (k, acc) =
                            if Int.>= (k, j) then acc
                            else dot (Int.+ (k, 1),
                                   RealBall.add wp (acc,
                                     RealBall.mul wp (Array.sub (lArr, idx (n, i, k)),
                                                      Array.sub (lArr, idx (n, j, k)))))
                          val num = RealBall.sub wp (aij, dot (0, RealBall.zero))
                        in
                          Array.update (lArr, idx (n, i, j), RealBall.divide wp (num, ljj));
                          rowLoop (Int.+ (i, 1))
                        end
                  in
                    rowLoop (Int.+ (j, 1));
                    colLoop (Int.+ (j, 1))
                  end
              end
        in
          if not (colLoop 0) then NONE
          else SOME {
            rows = n, cols = n,
            data = Vector.tabulate (Int.* (n, n), fn k =>
              let
                val r = Int.div (k, n)
                val c = Int.mod (k, n)
              in
                if Int.< (r, c) then RealBall.zero
                else realRoundBall (prec, Array.sub (lArr, k))
              end)
          }
        end
    end

  fun complexCholesky (prec : int) (a : complex_mat) : complex_mat option =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexCholesky")
      val d = #data a
      fun checkHerm i =
        if Int.>= (i, n) then true
        else
          let
            val dii = Vector.sub (d, idx (n, i, i))
          in
            if not (RealBall.containsZero (ComplexBall.im dii)) orelse
               not (RealBall.isPositive (ComplexBall.re dii)) then false
            else
              let
                fun checkCol j =
                  if Int.>= (j, i) then checkHerm (Int.+ (i, 1))
                  else if ComplexBall.overlaps (Vector.sub (d, idx (n, i, j)),
                                                ComplexBall.conj (Vector.sub (d, idx (n, j, i)))) then
                    checkCol (Int.+ (j, 1))
                  else false
              in
                checkCol 0
              end
          end
    in
      if not (Vector.all ComplexBall.isFinite d) orelse not (checkHerm 0) then NONE
      else
        let
          val wp = workPrec (prec, n)
          val lArr = Array.array (Int.* (n, n), ComplexBall.zero)
          fun colLoop j =
            if Int.>= (j, n) then true
            else
              let
                fun sumSq (k, acc) =
                  if Int.>= (k, j) then acc
                  else sumSq (Int.+ (k, 1), RealBall.add wp (acc, ComplexBall.absSq wp (Array.sub (lArr, idx (n, j, k)))))
                val aiiRe = ComplexBall.re (Vector.sub (d, idx (n, j, j)))
                val diag = RealBall.sub wp (aiiRe, sumSq (0, RealBall.zero))
              in
                if not (RealBall.isPositive diag) then false
                else
                  let
                    val ljjReal = RealBall.sqrt wp diag
                    val ljj = ComplexBall.fromRealBall ljjReal
                    val () = Array.update (lArr, idx (n, j, j), ljj)
                    fun rowLoop i =
                      if Int.>= (i, n) then ()
                      else
                        let
                          val aij =
                            case ComplexBall.intersect wp (Vector.sub (d, idx (n, i, j)),
                                                           ComplexBall.conj (Vector.sub (d, idx (n, j, i)))) of
                              SOME v => v
                            | NONE => Vector.sub (d, idx (n, i, j))
                          fun dot (k, acc) =
                            if Int.>= (k, j) then acc
                            else dot (Int.+ (k, 1),
                                   ComplexBall.add wp (acc,
                                     ComplexBall.mul wp (Array.sub (lArr, idx (n, i, k)),
                                                         ComplexBall.conj (Array.sub (lArr, idx (n, j, k))))))
                          val num = ComplexBall.sub wp (aij, dot (0, ComplexBall.zero))
                        in
                          Array.update (lArr, idx (n, i, j), ComplexBall.divide wp (num, ljj));
                          rowLoop (Int.+ (i, 1))
                        end
                  in
                    rowLoop (Int.+ (j, 1));
                    colLoop (Int.+ (j, 1))
                  end
              end
        in
          if not (colLoop 0) then NONE
          else SOME {
            rows = n, cols = n,
            data = Vector.tabulate (Int.* (n, n), fn k =>
              let
                val r = Int.div (k, n)
                val c = Int.mod (k, n)
              in
                if Int.< (r, c) then ComplexBall.zero
                else complexRoundBall (prec, Array.sub (lArr, k))
              end)
          }
        end
    end

  (* ---- Scaling-and-squaring matrix exponential ---- *)

  fun expMatTaylor (addFn : int -> 'a * 'a -> 'a,
                    mulFn : int -> 'a * 'a -> 'a,
                    scaleRealFn : int -> RealBall.t * 'a -> 'a,
                    mul2ExpFn : 'a * IntInf.int -> 'a,
                    addErrorFn : 'a * Mag.t -> 'a,
                    isZeroFn : 'a -> bool,
                    zeroVal : 'a,
                    oneVal : 'a,
                    indetVal : 'a,
                    infNormMagFn : int * int * 'a vector -> Mag.t,
                    roundFn : int * 'a -> 'a)
                   (prec : int, n : int, data : 'a vector, isAllFinite : bool) : 'a vector =
    let
      fun idVec () = Vector.tabulate (Int.* (n, n), fn k =>
        if Int.div (k, n) = Int.mod (k, n) then oneVal else zeroVal)
      fun indetVec () = Vector.tabulate (Int.* (n, n), fn _ => indetVal)
      fun matMulVec (wp, va, vb) =
        arrToVec (matMulArr (addFn, mulFn, isZeroFn, zeroVal) (wp, n, n, matToArr va, n, matToArr vb))
      fun matAddVec (wp, va, vb) =
        Vector.tabulate (Int.* (n, n), fn k => addFn wp (Vector.sub (va, k), Vector.sub (vb, k)))
      fun matScaleVec (wp, s, va) =
        Vector.map (fn x => scaleRealFn wp (s, x)) va
    in
      if not isAllFinite then indetVec ()
      else
        let
          val normA = infNormMagFn (n, n, data)
        in
          if Mag.isZero normA then idVec ()
          else if Mag.isInf normA then indetVec ()
          else
            let
              val kTarget = Int.min (16, Int.max (4, Int.div (prec, 64)))
              val sInf =
                case Mag.toManExp normA of
                  NONE => z0
                | SOME {exp, ...} =>
                    let val shift = IntInf.+ (exp, IntInf.fromInt kTarget)
                    in if IntInf.compare (shift, z0) = GREATER then shift else z0 end
            in
              if IntInf.compare (sInf, IntInf.fromInt 4096) = GREATER then indetVec ()
              else
                let
                  val s = IntInf.toInt sInf
                  val negS = IntInf.~ sInf
                  val bVec = Vector.map (fn x => mul2ExpFn (x, negS)) data
                  val bNorm = infNormMagFn (n, n, bVec)
                  val lgN = IntInf.log2 (IntInf.fromInt (Int.max (2, n)))
                  val wp = Int.min (BigFloat.maxPrecBits,
                             Int.+ (prec, Int.+ (s, Int.max (48, Int.+ (Int.* (4, lgN), 24)))))
                  val target = Mag.from2Exp (IntInf.~ (IntInf.fromInt (Int.+ (wp, 12))))
                  (* Find N and rigorous remainder bound tail = b^(N+1)/((N+1)! * (1 - b/(N+2))) *)
                  fun findN (k, tk) =
                    (* tk = b^k / k! ; test truncation at N = k - 1 *)
                    let
                      val nCand = Int.- (k, 1)
                      val ratio = Mag.divide (bNorm, Mag.fromInt (Int.+ (nCand, 2)))
                      val denom = Mag.subLower (Mag.one, ratio)
                      val tail =
                        if Mag.isZero denom then Mag.posInf
                        else Mag.divide (tk, denom)
                    in
                      if (Int.>= (nCand, 1) andalso Mag.compare (tail, target) <> GREATER) orelse Int.>= (k, 4096) then
                        (nCand, tail)
                      else
                        let val tk1 = Mag.divide (Mag.mul (tk, bNorm), Mag.fromInt (Int.+ (k, 1)))
                        in findN (Int.+ (k, 1), tk1) end
                    end
                  val (degN, tail) = findN (2, Mag.divide (Mag.sqr bNorm, Mag.fromInt 2))
                  (* Compute 1/j! for j = 0 .. degN *)
                  val invFacts = Array.array (Int.+ (degN, 1), RealBall.one)
                  fun fillFact j =
                    if Int.> (j, degN) then ()
                    else (
                      Array.update (invFacts, j,
                        RealBall.divide wp (Array.sub (invFacts, Int.- (j, 1)), RealBall.fromInt j));
                      fillFact (Int.+ (j, 1)))
                  val () = fillFact 1
                  (* Paterson-Stockmeyer evaluation of sum_{j=0}^{degN} (1/j!) B^j *)
                  val m =
                    let
                      fun isqrtLoop r =
                        if Int.>= (Int.* (r, r), Int.+ (degN, 1)) then r else isqrtLoop (Int.+ (r, 1))
                    in
                      Int.max (1, isqrtLoop 1)
                    end
                  val powers = Array.array (Int.+ (m, 1), idVec ())
                  val () = if Int.>= (m, 1) then Array.update (powers, 1, bVec) else ()
                  fun buildPowers j =
                    if Int.> (j, m) then ()
                    else (
                      Array.update (powers, j, matMulVec (wp, Array.sub (powers, Int.- (j, 1)), bVec));
                      buildPowers (Int.+ (j, 1)))
                  val () = buildPowers 2
                  val bm = Array.sub (powers, m)
                  val numBlocks = Int.div (degN, m)
                  fun evalBlock q =
                    let
                      val baseIdx = Int.* (q, m)
                      val hi = Int.min (Int.- (m, 1), Int.- (degN, baseIdx))
                      fun sumTerms (r, acc) =
                        if Int.> (r, hi) then acc
                        else
                          let
                            val cj = Array.sub (invFacts, Int.+ (baseIdx, r))
                            val term = matScaleVec (wp, cj, Array.sub (powers, r))
                          in
                            sumTerms (Int.+ (r, 1), if r = 0 then term else matAddVec (wp, acc, term))
                          end
                    in
                      sumTerms (0, idVec ())
                    end
                  fun horner (q, acc) =
                    if Int.< (q, 0) then acc
                    else
                      let val blk = evalBlock q
                      in horner (Int.- (q, 1), matAddVec (wp, blk, matMulVec (wp, acc, bm))) end
                  val polyVal = horner (Int.- (numBlocks, 1), evalBlock numBlocks)
                  val expB = Vector.map (fn x => addErrorFn (x, tail)) polyVal
                  fun squareLoop (i, cur) =
                    if Int.>= (i, s) then cur
                    else squareLoop (Int.+ (i, 1), matMulVec (wp, cur, cur))
                  val res = squareLoop (0, expB)
                in
                  Vector.map (fn x => roundFn (prec, x)) res
                end
            end
        end
    end

  fun realExpMat (prec : int) (a : real_mat) : real_mat =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realExpMat")
      val d = #data a
    in
      if n = 1 then
        {rows = 1, cols = 1, data = Vector.fromList [RealElem.exp prec (Vector.sub (d, 0))]}
      else
        {rows = n, cols = n,
         data = expMatTaylor (RealBall.add, RealBall.mul, RealBall.mul, RealBall.mul2Exp,
                              RealBall.addError, RealBall.isZero, RealBall.zero, RealBall.one,
                              RealBall.indeterminate, realInfNormMag, realRoundBall)
                             (prec, n, d, Vector.all RealBall.isFinite d)}
    end

  fun complexExpMat (prec : int) (a : complex_mat) : complex_mat =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexExpMat")
      val d = #data a
    in
      if n = 1 then
        {rows = 1, cols = 1, data = Vector.fromList [ComplexElem.exp prec (Vector.sub (d, 0))]}
      else
        {rows = n, cols = n,
         data = expMatTaylor (ComplexBall.add, ComplexBall.mul, ComplexBall.scale, ComplexBall.mul2Exp,
                              ComplexBall.addError, ComplexBall.isZero, ComplexBall.zero, ComplexBall.one,
                              ComplexBall.indeterminate, complexInfNormMag, complexRoundBall)
                             (prec, n, d, Vector.all ComplexBall.isFinite d)}
    end

  (* ---- Certified eigenvalues: real symmetric (Jacobi + Ostrowski/Gershgorin) ---- *)

  fun bfSymJacobi (wp : int, n : int, aMid : BigFloat.t vector) : BigFloat.t array =
    let
      val a = matToArr aMid
      val v = Array.tabulate (Int.* (n, n), fn k =>
        if Int.div (k, n) = Int.mod (k, n) then BigFloat.one else BigFloat.zero)
      val maxMat =
        let
          fun loop (i, acc) =
            if Int.>= (i, Int.* (n, n)) then acc
            else loop (Int.+ (i, 1), BigFloat.max (acc, BigFloat.abs (Array.sub (a, i))))
        in
          loop (0, BigFloat.zero)
        end
      val thresh = BigFloat.mul2Exp (maxMat, IntInf.fromInt (Int.~ (Int.- (wp, 4))))
      val maxSweeps = Int.+ (20, Int.* (2, IntInf.log2 (IntInf.fromInt (Int.max (2, wp)))))
      fun sweep s =
        if Int.>= (s, maxSweeps) orelse BigFloat.isZero maxMat then ()
        else
          let
            val maxOff = ref BigFloat.zero
            fun doPair (p, q) =
              let
                val apq = Array.sub (a, idx (n, p, q))
                val absApq = BigFloat.abs apq
                val () = if BigFloat.gt (absApq, !maxOff) then maxOff := absApq else ()
              in
                if BigFloat.le (absApq, thresh) then ()
                else
                  let
                    val app = Array.sub (a, idx (n, p, p))
                    val aqq = Array.sub (a, idx (n, q, q))
                    val tau = BigFloat.divide (wp, BigFloat.ToNearestEven,
                                BigFloat.sub (wp, BigFloat.ToNearestEven, aqq, app),
                                BigFloat.mul2Exp (apq, z1))
                    val tAbs = BigFloat.abs tau
                    val hyp = BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                                BigFloat.add (wp, BigFloat.ToNearestEven, BigFloat.one,
                                  BigFloat.sqr (wp, BigFloat.ToNearestEven, tAbs)))
                    val denom = BigFloat.add (wp, BigFloat.ToNearestEven, tAbs, hyp)
                    val t =
                      if BigFloat.ge (tau, BigFloat.zero) then BigFloat.inv (wp, BigFloat.ToNearestEven, denom)
                      else BigFloat.neg (BigFloat.inv (wp, BigFloat.ToNearestEven, denom))
                    val c = BigFloat.inv (wp, BigFloat.ToNearestEven,
                              BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                                BigFloat.add (wp, BigFloat.ToNearestEven, BigFloat.one,
                                  BigFloat.sqr (wp, BigFloat.ToNearestEven, t))))
                    val sn = BigFloat.mul (wp, BigFloat.ToNearestEven, t, c)
                    val tauRot = BigFloat.divide (wp, BigFloat.ToNearestEven, sn,
                                   BigFloat.add (wp, BigFloat.ToNearestEven, BigFloat.one, c))
                    val tapq = BigFloat.mul (wp, BigFloat.ToNearestEven, t, apq)
                    val () = Array.update (a, idx (n, p, p), BigFloat.sub (wp, BigFloat.ToNearestEven, app, tapq))
                    val () = Array.update (a, idx (n, q, q), BigFloat.add (wp, BigFloat.ToNearestEven, aqq, tapq))
                    val () = Array.update (a, idx (n, p, q), BigFloat.zero)
                    val () = Array.update (a, idx (n, q, p), BigFloat.zero)
                    fun rotOther r =
                      if Int.>= (r, n) then ()
                      else if r = p orelse r = q then rotOther (Int.+ (r, 1))
                      else
                        let
                          val arp = Array.sub (a, idx (n, r, p))
                          val arq = Array.sub (a, idx (n, r, q))
                          val arp' = BigFloat.sub (wp, BigFloat.ToNearestEven, arp,
                                       BigFloat.mul (wp, BigFloat.ToNearestEven, sn,
                                         BigFloat.add (wp, BigFloat.ToNearestEven, arq,
                                           BigFloat.mul (wp, BigFloat.ToNearestEven, tauRot, arp))))
                          val arq' = BigFloat.add (wp, BigFloat.ToNearestEven, arq,
                                       BigFloat.mul (wp, BigFloat.ToNearestEven, sn,
                                         BigFloat.sub (wp, BigFloat.ToNearestEven, arp,
                                           BigFloat.mul (wp, BigFloat.ToNearestEven, tauRot, arq))))
                        in
                          Array.update (a, idx (n, r, p), arp');
                          Array.update (a, idx (n, p, r), arp');
                          Array.update (a, idx (n, r, q), arq');
                          Array.update (a, idx (n, q, r), arq');
                          rotOther (Int.+ (r, 1))
                        end
                    fun rotV r =
                      if Int.>= (r, n) then ()
                      else
                        let
                          val vrp = Array.sub (v, idx (n, r, p))
                          val vrq = Array.sub (v, idx (n, r, q))
                        in
                          Array.update (v, idx (n, r, p),
                            BigFloat.sub (wp, BigFloat.ToNearestEven,
                              BigFloat.mul (wp, BigFloat.ToNearestEven, c, vrp),
                              BigFloat.mul (wp, BigFloat.ToNearestEven, sn, vrq)));
                          Array.update (v, idx (n, r, q),
                            BigFloat.add (wp, BigFloat.ToNearestEven,
                              BigFloat.mul (wp, BigFloat.ToNearestEven, sn, vrp),
                              BigFloat.mul (wp, BigFloat.ToNearestEven, c, vrq)));
                          rotV (Int.+ (r, 1))
                        end
                  in
                    rotOther 0;
                    rotV 0
                  end
              end
            fun pLoop p =
              if Int.>= (p, Int.- (n, 1)) then ()
              else
                let
                  fun qLoop q =
                    if Int.>= (q, n) then ()
                    else (doPair (p, q); qLoop (Int.+ (q, 1)))
                in
                  qLoop (Int.+ (p, 1));
                  pLoop (Int.+ (p, 1))
                end
          in
            pLoop 0;
            if BigFloat.le (!maxOff, thresh) then ()
            else sweep (Int.+ (s, 1))
          end
    in
      sweep 0;
      v
    end

  fun realEigenvaluesSym (prec : int) (a : real_mat) : RealBall.t list =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "realEigenvaluesSym")
      val d = #data a
      val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (prec, Int.max (64, Int.* (4, n)))))
      (* Symmetrize via intersection and reject provably non-symmetric matrices *)
      val symData = Vector.tabulate (Int.* (n, n), fn k =>
        let
          val r = Int.div (k, n)
          val c = Int.mod (k, n)
        in
          if r = c then Vector.sub (d, k)
          else
            let
              val a1 = Vector.sub (d, k)
              val a2 = Vector.sub (d, idx (n, c, r))
            in
              case RealBall.intersect wp (a1, a2) of
                SOME v => v
              | NONE => MathError.raiseError (MathError.Domain, "BallLinAlg.realEigenvaluesSym",
                          "matrix is not symmetric")
            end
        end)
    in
      if n = 1 then [realRoundBall (prec, Vector.sub (symData, 0))]
      else if not (Vector.all RealBall.isFinite symData) then
        List.tabulate (n, fn _ => RealBall.indeterminate)
      else
        let
          val symMat : real_mat = {rows = n, cols = n, data = symData}
          val aMid = Vector.map RealBall.mid symData
          val vArr = bfSymJacobi (wp, n, aMid)
          val vMat : real_mat = {rows = n, cols = n, data = Vector.map RealBall.fromBigFloat (arrToVec vArr)}
          val vtMat = realTranspose vMat
          val gMat = realSubMat wp (realIdentity n, realMul wp (vtMat, vMat))
          val eta = realInfNormMag (n, n, #data gMat)
          val (congFactor, targetMat) =
            if Mag.compare (eta, Mag.fromReal 0.5) = LESS then
              let
                val onePlusMinusEta =
                  RealBall.addError (RealBall.one, eta)
              in
                (RealBall.inv wp onePlusMinusEta, realMul wp (vtMat, realMul wp (symMat, vMat)))
              end
            else
              (RealBall.one, symMat)
          val tData = #data targetMat
          (* Gershgorin intervals on targetMat *)
          val rawIntervals = List.tabulate (n, fn i =>
            let
              val diag = Vector.sub (tData, idx (n, i, i))
              fun offSum (j, acc) =
                if Int.>= (j, n) then acc
                else if j = i then offSum (Int.+ (j, 1), acc)
                else offSum (Int.+ (j, 1), Mag.add (acc, realMagUpper (Vector.sub (tData, idx (n, i, j)))))
              val rOff = offSum (0, Mag.zero)
              val eigD = RealBall.addError (diag, rOff)
              val eigA = RealBall.mul wp (eigD, congFactor)
            in
              (RealBall.lower wp eigA, RealBall.upper wp eigA)
            end)
        in
          if not (List.all (fn (l, h) => BigFloat.isFinite l andalso BigFloat.isFinite h) rawIntervals) then
            List.tabulate (n, fn _ => RealBall.indeterminate)
          else
            let
              val sorted = ListSort.sort (fn ((l1, _), (l2, _)) => BigFloat.compare (l1, l2)) rawIntervals
              fun mergeComps ([], acc) = List.rev acc
                | mergeComps ((lo, hi) :: rest, acc) =
                    let
                      fun extend (cLo, cHi, cnt, []) = (cLo, cHi, cnt, [])
                        | extend (cLo, cHi, cnt, (l, h) :: tl) =
                            if BigFloat.le (l, cHi) then
                              extend (cLo, BigFloat.max (cHi, h), Int.+ (cnt, 1), tl)
                            else (cLo, cHi, cnt, (l, h) :: tl)
                      val (cLo, cHi, cnt, rem) = extend (lo, hi, 1, rest)
                      val b = realRoundBall (prec, RealBall.fromInterval wp (cLo, cHi))
                      fun emit (0, xs) = xs
                        | emit (k, xs) = emit (Int.- (k, 1), b :: xs)
                    in
                      mergeComps (rem, emit (cnt, acc))
                    end
            in
              mergeComps (sorted, [])
            end
        end
    end

  (* ---- Certified eigenvalues: general complex (Schur QR + Rump/Gershgorin) ---- *)

  fun bfcSchurQr (wp : int, n : int, aMid : bfc vector) : bfc array * bfc array =
    let
      val h = matToArr aMid
      val u = Array.tabulate (Int.* (n, n), fn k =>
        if Int.div (k, n) = Int.mod (k, n) then bfcOne else bfcZero)
      val two = BigFloat.fromInt 2
      (* 1. Hessenberg reduction *)
      fun hessStep k =
        if Int.>= (k, Int.- (n, 2)) then ()
        else
          let
            val len = Int.- (n, Int.+ (k, 1))
            fun sumSq (i, acc) =
              if Int.>= (i, n) then BigFloat.sqrt (wp, BigFloat.ToNearestEven, acc)
              else sumSq (Int.+ (i, 1), BigFloat.add (wp, BigFloat.ToNearestEven, acc,
                                         bfcAbsSq (wp, Array.sub (h, idx (n, i, k)))))
            val sigma = sumSq (Int.+ (k, 1), BigFloat.zero)
          in
            if BigFloat.isZero sigma then hessStep (Int.+ (k, 1))
            else
              let
                val x0 = Array.sub (h, idx (n, Int.+ (k, 1), k))
                val alpha =
                  if bfcIsZero x0 then (sigma, BigFloat.zero)
                  else
                    let val ax0 = bfcAbs (wp, x0)
                    in bfcScale (wp, BigFloat.divide (wp, BigFloat.ToNearestEven, sigma, ax0), x0) end
                val v = Array.tabulate (len, fn j =>
                  if j = 0 then bfcAdd (wp, x0, alpha)
                  else Array.sub (h, idx (n, Int.+ (k, Int.+ (1, j)), k)))
                fun vNormSq (j, acc) =
                  if Int.>= (j, len) then acc
                  else vNormSq (Int.+ (j, 1), BigFloat.add (wp, BigFloat.ToNearestEven, acc, bfcAbsSq (wp, Array.sub (v, j))))
                val v2 = vNormSq (0, BigFloat.zero)
              in
                if BigFloat.isZero v2 then hessStep (Int.+ (k, 1))
                else
                  let
                    val beta = BigFloat.divide (wp, BigFloat.ToNearestEven, two, v2)
                    (* Left apply to H[k+1..n-1, k..n-1] *)
                    fun leftCol c =
                      if Int.>= (c, n) then ()
                      else
                        let
                          fun dot (j, acc) =
                            if Int.>= (j, len) then acc
                            else dot (Int.+ (j, 1),
                                   bfcAdd (wp, acc, bfcMul (wp, bfcConj (Array.sub (v, j)),
                                                            Array.sub (h, idx (n, Int.+ (k, Int.+ (1, j)), c)))))
                          val t = bfcScale (wp, beta, dot (0, bfcZero))
                          fun subLoop j =
                            if Int.>= (j, len) then ()
                            else
                              let val pos = idx (n, Int.+ (k, Int.+ (1, j)), c)
                              in
                                Array.update (h, pos,
                                  bfcSub (wp, Array.sub (h, pos), bfcMul (wp, t, Array.sub (v, j))));
                                subLoop (Int.+ (j, 1))
                              end
                        in
                          subLoop 0;
                          leftCol (Int.+ (c, 1))
                        end
                    (* Right apply to H[0..n-1, k+1..n-1] and U[0..n-1, k+1..n-1] *)
                    fun rightRow (mat, r) =
                      if Int.>= (r, n) then ()
                      else
                        let
                          fun dot (j, acc) =
                            if Int.>= (j, len) then acc
                            else dot (Int.+ (j, 1),
                                   bfcAdd (wp, acc, bfcMul (wp, Array.sub (mat, idx (n, r, Int.+ (k, Int.+ (1, j)))),
                                                            Array.sub (v, j))))
                          val t = bfcScale (wp, beta, dot (0, bfcZero))
                          fun subLoop j =
                            if Int.>= (j, len) then ()
                            else
                              let val pos = idx (n, r, Int.+ (k, Int.+ (1, j)))
                              in
                                Array.update (mat, pos,
                                  bfcSub (wp, Array.sub (mat, pos), bfcMul (wp, t, bfcConj (Array.sub (v, j)))));
                                subLoop (Int.+ (j, 1))
                              end
                        in
                          subLoop 0;
                          rightRow (mat, Int.+ (r, 1))
                        end
                    fun zeroCol i =
                      if Int.>= (i, n) then ()
                      else (Array.update (h, idx (n, i, k), bfcZero); zeroCol (Int.+ (i, 1)))
                  in
                    leftCol k;
                    rightRow (h, 0);
                    rightRow (u, 0);
                    Array.update (h, idx (n, Int.+ (k, 1), k), bfcNeg alpha);
                    zeroCol (Int.+ (k, 2));
                    hessStep (Int.+ (k, 1))
                  end
              end
          end
      val () = hessStep 0

      (* 2. Shifted complex QR *)
      val epsShift = IntInf.fromInt (Int.~ (Int.- (wp, 6)))
      val maxIters = Int.* (Int.max (80, wp), n)
      val half = BigFloat.fromManExp (z1, IntInf.fromInt ~1)
      val hMaxNorm =
        let
          fun scanMax (i, acc) =
            if Int.>= (i, Int.* (n, n)) then acc
            else scanMax (Int.+ (i, 1), BigFloat.max (acc, bfcAbs (wp, Array.sub (h, i))))
        in
          scanMax (0, BigFloat.zero)
        end
      fun isSmallSubdiag k =
        let
          val hSub = bfcAbs (wp, Array.sub (h, idx (n, k, Int.- (k, 1))))
          val d1 = bfcAbs (wp, Array.sub (h, idx (n, Int.- (k, 1), Int.- (k, 1))))
          val d2 = bfcAbs (wp, Array.sub (h, idx (n, k, k)))
          val scale0 = BigFloat.add (wp, BigFloat.ToNearestEven, d1, d2)
          val scale = if BigFloat.isZero scale0 then hMaxNorm else scale0
          val bound = BigFloat.mul2Exp (scale, epsShift)
        in
          BigFloat.le (hSub, bound)
        end
      fun findActive (m, k) =
        if Int.<= (k, 0) then 0
        else if isSmallSubdiag k then k
        else findActive (m, Int.- (k, 1))
      fun qrLoop (m, iter, totalIters) =
        if Int.<= (m, 0) orelse Int.>= (totalIters, maxIters) then ()
        else
          let val l = findActive (m, m)
          in
            if l = m then
              (Array.update (h, idx (n, m, Int.- (m, 1)), bfcZero);
               qrLoop (Int.- (m, 1), 0, totalIters))
            else
              let
                val () =
                  if Int.> (l, 0) then
                    Array.update (h, idx (n, l, Int.- (l, 1)), bfcZero)
                  else ()
                (* Wilkinson shift on trailing 2x2 block [m-1..m, m-1..m] *)
                val mu =
                  if Int.mod (iter, 10) = 9 then
                    let
                      val hmm = Array.sub (h, idx (n, m, m))
                      val subMag = bfcAbs (wp, Array.sub (h, idx (n, m, Int.- (m, 1))))
                    in
                      bfcAdd (wp, hmm, (subMag, BigFloat.mul (wp, BigFloat.ToNearestEven, half, subMag)))
                    end
                  else
                    let
                      val a11 = Array.sub (h, idx (n, Int.- (m, 1), Int.- (m, 1)))
                      val a12 = Array.sub (h, idx (n, Int.- (m, 1), m))
                      val a21 = Array.sub (h, idx (n, m, Int.- (m, 1)))
                      val a22 = Array.sub (h, idx (n, m, m))
                      val tr = bfcScale (wp, half, bfcAdd (wp, a11, a22))
                      val diff = bfcScale (wp, half, bfcSub (wp, a11, a22))
                      val disc = bfcSqrt (wp, bfcAdd (wp, bfcMul (wp, diff, diff), bfcMul (wp, a12, a21)))
                      val l1 = bfcAdd (wp, tr, disc)
                      val l2 = bfcSub (wp, tr, disc)
                    in
                      if BigFloat.le (bfcAbsSq (wp, bfcSub (wp, l1, a22)),
                                      bfcAbsSq (wp, bfcSub (wp, l2, a22))) then l1 else l2
                    end
                val () =
                  let
                    fun shiftDiag k =
                      if Int.> (k, m) then ()
                      else (
                        Array.update (h, idx (n, k, k), bfcSub (wp, Array.sub (h, idx (n, k, k)), mu));
                        shiftDiag (Int.+ (k, 1)))
                  in shiftDiag l end
                val csList = Array.array (Int.- (m, l), (BigFloat.one, bfcZero))
                fun givensQR k =
                  if Int.>= (k, m) then ()
                  else
                    let
                      val x = Array.sub (h, idx (n, k, k))
                      val y = Array.sub (h, idx (n, Int.+ (k, 1), k))
                      val ax = bfcAbs (wp, x)
                      val ay = bfcAbs (wp, y)
                      val r = BigFloat.sqrt (wp, BigFloat.ToNearestEven,
                                BigFloat.add (wp, BigFloat.ToNearestEven,
                                  BigFloat.sqr (wp, BigFloat.ToNearestEven, ax),
                                  BigFloat.sqr (wp, BigFloat.ToNearestEven, ay)))
                      val (c, s) =
                        if BigFloat.isZero r then (BigFloat.one, bfcZero)
                        else if BigFloat.isZero ax then (BigFloat.zero, bfcOne)
                        else
                          let
                            val c' = BigFloat.divide (wp, BigFloat.ToNearestEven, ax, r)
                            val ux = bfcScale (wp, BigFloat.inv (wp, BigFloat.ToNearestEven, ax), x)
                            val s' = bfcScale (wp, BigFloat.inv (wp, BigFloat.ToNearestEven, r),
                                       bfcMul (wp, y, bfcConj ux))
                          in
                            (c', s')
                          end
                      val cs = bfcConj s
                      val () = Array.update (csList, Int.- (k, l), (c, s))
                      (* Apply left rotation across ALL columns k .. n-1 to preserve U^H * A * U = T *)
                      fun applyLeft col =
                        if Int.>= (col, n) then ()
                        else
                          let
                            val a = Array.sub (h, idx (n, k, col))
                            val b = Array.sub (h, idx (n, Int.+ (k, 1), col))
                          in
                            Array.update (h, idx (n, k, col),
                              bfcAdd (wp, bfcScale (wp, c, a), bfcMul (wp, cs, b)));
                            Array.update (h, idx (n, Int.+ (k, 1), col),
                              bfcSub (wp, bfcScale (wp, c, b), bfcMul (wp, s, a)));
                            applyLeft (Int.+ (col, 1))
                          end
                    in
                      applyLeft k;
                      Array.update (h, idx (n, Int.+ (k, 1), k), bfcZero);
                      givensQR (Int.+ (k, 1))
                    end
                val () = givensQR l
                fun applyRightLoop k =
                  if Int.>= (k, m) then ()
                  else
                    let
                      val (c, s) = Array.sub (csList, Int.- (k, l))
                      val cs = bfcConj s
                      fun applyRight (mat, rowMax, row) =
                        if Int.> (row, rowMax) then ()
                        else
                          let
                            val a = Array.sub (mat, idx (n, row, k))
                            val b = Array.sub (mat, idx (n, row, Int.+ (k, 1)))
                          in
                            Array.update (mat, idx (n, row, k),
                              bfcAdd (wp, bfcScale (wp, c, a), bfcMul (wp, s, b)));
                            Array.update (mat, idx (n, row, Int.+ (k, 1)),
                              bfcSub (wp, bfcScale (wp, c, b), bfcMul (wp, cs, a)));
                            applyRight (mat, rowMax, Int.+ (row, 1))
                          end
                    in
                      applyRight (h, m, 0);
                      applyRight (u, Int.- (n, 1), 0);
                      applyRightLoop (Int.+ (k, 1))
                    end
                val () = applyRightLoop l
                val () =
                  let
                    fun unshiftDiag k =
                      if Int.> (k, m) then ()
                      else (
                        Array.update (h, idx (n, k, k), bfcAdd (wp, Array.sub (h, idx (n, k, k)), mu));
                        unshiftDiag (Int.+ (k, 1)))
                  in unshiftDiag l end
              in
                qrLoop (m, Int.+ (iter, 1), Int.+ (totalIters, 1))
              end
          end
    in
      qrLoop (Int.- (n, 1), 0, 0);
      (h, u)
    end

  fun bfcSchurEigvecCol (wp : int, n : int, t : bfc array, u : bfc array, k : int) : bfc vector option =
    let
      val y = Array.array (n, bfcZero)
      val lam = Array.sub (t, idx (n, k, k))
      val () = Array.update (y, k, bfcOne)
      fun back i =
        if Int.< (i, 0) then true
        else
          let
            fun sumR (j, acc) =
              if Int.> (j, k) then acc
              else sumR (Int.+ (j, 1),
                     bfcAdd (wp, acc, bfcMul (wp, Array.sub (t, idx (n, i, j)), Array.sub (y, j))))
            val rhs = bfcNeg (sumR (Int.+ (i, 1), bfcZero))
            val denom = bfcSub (wp, Array.sub (t, idx (n, i, i)), lam)
          in
            if not (bfcIsFinite denom) orelse bfcIsZero denom then false
            else (
              Array.update (y, i, bfcDiv (wp, rhs, denom));
              back (Int.- (i, 1)))
          end
    in
      if not (back (Int.- (k, 1))) then NONE
      else
        let
          fun normSq (i, acc) =
            if Int.> (i, k) then BigFloat.sqrt (wp, BigFloat.ToNearestEven, acc)
            else normSq (Int.+ (i, 1), BigFloat.add (wp, BigFloat.ToNearestEven, acc,
                                        bfcAbsSq (wp, Array.sub (y, i))))
          val nrm = normSq (0, BigFloat.zero)
        in
          if not (BigFloat.isFinite nrm) orelse BigFloat.isZero nrm then NONE
          else
            let
              val invN = BigFloat.inv (wp, BigFloat.ToNearestEven, nrm)
              val w = Vector.tabulate (n, fn row =>
                let
                  fun dot (j, acc) =
                    if Int.> (j, k) then bfcScale (wp, invN, acc)
                    else dot (Int.+ (j, 1),
                           bfcAdd (wp, acc, bfcMul (wp, Array.sub (u, idx (n, row, j)), Array.sub (y, j))))
                in
                  dot (0, bfcZero)
                end)
            in
              SOME w
            end
        end
    end

  fun bfcSchurEigvecs (wp : int, n : int, t : bfc array, u : bfc array) : bfc vector option =
    let
      val cols = Array.array (n, Vector.fromList [])
      fun allCols k =
        if Int.>= (k, n) then true
        else
          case bfcSchurEigvecCol (wp, n, t, u, k) of
            NONE => false
          | SOME v => (Array.update (cols, k, v); allCols (Int.+ (k, 1)))
    in
      if not (allCols 0) then NONE
      else
        SOME (Vector.tabulate (Int.* (n, n), fn pos =>
          let
            val r = Int.div (pos, n)
            val c = Int.mod (pos, n)
          in
            Vector.sub (Array.sub (cols, c), r)
          end))
    end

  fun mergeComplexGershgorin (prec : int, disks : ComplexBall.t list) : ComplexBall.t list =
    let
      val n = List.length disks
    in
      if not (List.all ComplexBall.isFinite disks) then
        List.tabulate (n, fn _ => ComplexBall.indeterminate)
      else
        let
          val arr = Vector.fromList disks
          val visited = Array.array (n, false)
          fun bfs (queue, comp) =
            case queue of
              [] => comp
            | u :: rest =>
                let
                  val bu = Vector.sub (arr, u)
                  fun scan (v, q, c) =
                    if Int.>= (v, n) then (q, c)
                    else if Array.sub (visited, v) then scan (Int.+ (v, 1), q, c)
                    else if ComplexBall.overlaps (bu, Vector.sub (arr, v)) then
                      (Array.update (visited, v, true);
                       scan (Int.+ (v, 1), v :: q, Vector.sub (arr, v) :: c))
                    else scan (Int.+ (v, 1), q, c)
                  val (q', c') = scan (0, rest, comp)
                in
                  bfs (q', c')
                end
          fun collect (i, acc) =
            if Int.>= (i, n) then acc
            else if Array.sub (visited, i) then collect (Int.+ (i, 1), acc)
            else
              let
                val () = Array.update (visited, i, true)
                val comp = bfs ([i], [Vector.sub (arr, i)])
                val cnt = List.length comp
                val box =
                  case comp of
                    [] => ComplexBall.zero
                  | b0 :: tl => List.foldl (fn (b, u) => ComplexBall.union prec (u, b)) b0 tl
                fun emit (0, xs) = xs
                  | emit (k, xs) = emit (Int.- (k, 1), box :: xs)
              in
                collect (Int.+ (i, 1), emit (cnt, acc))
              end
          val merged = collect (0, [])
          fun cmpComplex (z1, z2) =
            case BigFloat.compare (RealBall.mid (ComplexBall.re z1), RealBall.mid (ComplexBall.re z2)) of
              EQUAL => BigFloat.compare (RealBall.mid (ComplexBall.im z1), RealBall.mid (ComplexBall.im z2))
            | ord => ord
        in
          ListSort.sort cmpComplex merged
        end
    end

  fun complexEigenvalues (prec : int) (a : complex_mat) : ComplexBall.t list =
    let
      val () = checkPrec prec
      val n = #rows a
      val () = checkSquare (n, #cols a, "complexEigenvalues")
      val d = #data a
    in
      if n = 1 then [complexRoundBall (prec, Vector.sub (d, 0))]
      else if not (Vector.all ComplexBall.isFinite d) then
        List.tabulate (n, fn _ => ComplexBall.indeterminate)
      else
        let
          fun cbMid z = (RealBall.mid (ComplexBall.re z), RealBall.mid (ComplexBall.im z))
          fun cbFromBfc (r, i) = ComplexBall.rect (RealBall.fromBigFloat r, RealBall.fromBigFloat i)
          val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (prec, Int.max (64, Int.* (4, n)))))
          val aMid = Vector.map cbMid d
          val (tArr, uArr) = bfcSchurQr (wp, n, aMid)
          fun gershgorinDisks (matData : ComplexBall.t vector) : ComplexBall.t list * Mag.t =
            let
              fun build (i, acc, maxR) =
                if Int.>= (i, n) then (List.rev acc, maxR)
                else
                  let
                    val diag = Vector.sub (matData, idx (n, i, i))
                    fun offSum (j, s) =
                      if Int.>= (j, n) then s
                      else if j = i then offSum (Int.+ (j, 1), s)
                      else offSum (Int.+ (j, 1), Mag.add (s, complexMagUpper (Vector.sub (matData, idx (n, i, j)))))
                    val rOff = offSum (0, Mag.zero)
                    val disk = complexRoundBall (prec, ComplexBall.addError (diag, rOff))
                  in
                    build (Int.+ (i, 1), disk :: acc, Mag.max (maxR, rOff))
                  end
            in
              build (0, [], Mag.zero)
            end
          (* Path 1: try eigenvector matrix W = U * Y with Rump inverse *)
          val eigResult =
            case bfcSchurEigvecs (wp, n, tArr, uArr) of
              NONE => NONE
            | SOME wMid =>
                let
                  val wMat : complex_mat = {rows = n, cols = n, data = Vector.map cbFromBfc wMid}
                in
                  case complexInv wp wMat of
                    NONE => NONE
                  | SOME wInv =>
                      let
                        val bMat = complexMul wp (wInv, complexMul wp (a, wMat))
                        val (disks, maxR) = gershgorinDisks (#data bMat)
                      in
                        SOME (disks, maxR)
                      end
                end
          (* Path 2: certified unitary similarity U^-1 * A * U + diagonal scaling D^-1 T D *)
          fun schurScaledDisks () =
            let
              val uMat : complex_mat = {rows = n, cols = n, data = Vector.map cbFromBfc (arrToVec uArr)}
              val uhMat = complexConjTranspose uMat
              val gMat = complexSubMat wp (complexIdentity n, complexMul wp (uhMat, uMat))
              val eta = complexInfNormMag (n, n, #data gMat)
              val tCert =
                if Mag.compare (eta, Mag.fromReal 0.25) = LESS then
                  let
                    val uhNorm = complexInfNormMag (n, n, #data uhMat)
                    val invErr = Mag.divide (Mag.mul (eta, uhNorm), Mag.subLower (Mag.one, eta))
                    val uInv : complex_mat = {rows = n, cols = n,
                      data = Vector.map (fn z => ComplexBall.addError (z, invErr)) (#data uhMat)}
                  in
                    complexMul wp (uInv, complexMul wp (a, uMat))
                  end
                else
                  case complexInv wp uMat of
                    SOME uInv => complexMul wp (uInv, complexMul wp (a, uMat))
                  | NONE => a
              val tData = #data tCert
              val maxK = Int.max (1, Int.div (wp, n))
              fun evalShift k =
                let
                  val kInf = IntInf.fromInt k
                  fun rowWorst (i, worst) =
                    if Int.>= (i, n) then worst
                    else
                      let
                        fun sumCol (j, acc) =
                          if Int.>= (j, n) then acc
                          else if i = j then sumCol (Int.+ (j, 1), acc)
                          else
                            let
                              val mag = complexMagUpper (Vector.sub (tData, idx (n, i, j)))
                              val scaled = Mag.mul2Exp (mag, IntInf.* (kInf, IntInf.fromInt (Int.- (i, j))))
                            in
                              sumCol (Int.+ (j, 1), Mag.add (acc, scaled))
                            end
                      in
                        rowWorst (Int.+ (i, 1), Mag.max (worst, sumCol (0, Mag.zero)))
                      end
                in
                  rowWorst (0, Mag.zero)
                end
              (* Scan candidate shifts k *)
              fun findBestK (step, bestK, bestR) =
                if Int.> (step, 20) then bestK
                else
                  let
                    val k = Int.div (Int.* (step, maxK), 20)
                    val r = evalShift k
                  in
                    if Mag.compare (r, bestR) = LESS then findBestK (Int.+ (step, 1), k, r)
                    else findBestK (Int.+ (step, 1), bestK, bestR)
                  end
              val bestK = findBestK (1, 0, evalShift 0)
              val kInf = IntInf.fromInt bestK
              val scaledData = Vector.tabulate (Int.* (n, n), fn pos =>
                let
                  val i = Int.div (pos, n)
                  val j = Int.mod (pos, n)
                  val z = Vector.sub (tData, pos)
                in
                  if i = j then z
                  else ComplexBall.mul2Exp (z, IntInf.* (kInf, IntInf.fromInt (Int.- (i, j))))
                end)
            in
              gershgorinDisks scaledData
            end
          val (disks1, maxR1) =
            case eigResult of
              SOME pair => pair
            | NONE => schurScaledDisks ()
          val (disksFinal, _) =
            if isSome eigResult then
              let
                val (disks2, maxR2) = schurScaledDisks ()
              in
                if Mag.compare (maxR2, maxR1) = LESS then (disks2, maxR2) else (disks1, maxR1)
              end
            else (disks1, maxR1)
        in
          mergeComplexGershgorin (prec, disksFinal)
        end
    end

  (* ---- Relocated decompositions, eigensystems, and vector norms ---- *)

  fun cholesky (prec : int) (g : real_mat) : real_mat option =
    let
      val () = checkPrec prec
      val r = realRows g
      val c = realCols g
      val () = checkSquare (r, c, "cholesky")
    in
      Option.map realTranspose (realCholesky prec g)
    end

  fun jacobi (prec : int) (g : real_mat) : {values : RealBall.t vector, vectors : real_mat} =
    let
      val () = checkPrec prec
      val n = realRows g
      val c = realCols g
      val () = checkSquare (n, c, "jacobi")
      val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (prec, Int.+ (64, Int.* (4, n)))))
      val symRows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          if i = j then realSub (g, i, i)
          else
            case RealBall.intersect wp (realSub (g, i, j), realSub (g, j, i)) of
              SOME v => v
            | NONE => MathError.raiseError (MathError.Domain, "BallLinAlg.jacobi", "matrix is not symmetric")))
      val symMat = realFromRows symRows
    in
      if n = 1 then
        {values = Vector.fromList [realRoundBall (prec, realSub (symMat, 0, 0))],
         vectors = realIdentity 1}
      else if not (Vector.all RealBall.isFinite (#data symMat)) then
        {values = Vector.tabulate (n, fn _ => RealBall.indeterminate),
         vectors = {rows = n, cols = n, data = Vector.tabulate (Int.* (n, n), fn _ => RealBall.indeterminate)}}
      else
        let
          val aMid = Vector.map RealBall.mid (#data symMat)
          val vArr = bfSymJacobi (wp, n, aMid)
          val v0Mat : real_mat = {rows = n, cols = n, data = Vector.map RealBall.fromBigFloat (arrToVec vArr)}
          val t0Mat = realMul wp (realTranspose v0Mat, realMul wp (symMat, v0Mat))
          val perm = List.tabulate (n, fn i => i)
          val sortedIdx = Vector.fromList (ListSort.sort (fn (i, j) =>
            BigFloat.compare (RealBall.mid (realSub (t0Mat, i, i)),
                              RealBall.mid (realSub (t0Mat, j, j)))) perm)

          val vMat = realFromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => realSub (v0Mat, i, Vector.sub (sortedIdx, j)))))
          val vtMat = realTranspose vMat
          val tMat = realMul wp (vtMat, realMul wp (symMat, vMat))
          val gMat = realSubMat wp (realIdentity n, realMul wp (vtMat, vMat))
          val eta = realInfNorm wp gMat
          val useCong = RealBall.provablyLt (eta, RealBall.fromRational wp (Rational.make (z1, z2)))
          val congFactor =
            if useCong then
              RealBall.inv wp (RealBall.fromMidRad (BigFloat.one, BigFloat.magUpper (RealBall.upper wp eta)))
            else RealBall.one
          val targetMat = if useCong then tMat else symMat
          val rawEigs = Vector.tabulate (n, fn i =>
            let
              val diag = realSub (targetMat, i, i)
              fun offSum (j, acc) =
                if Int.>= (j, n) then acc
                else if j = i then offSum (Int.+ (j, 1), acc)
                else offSum (Int.+ (j, 1), RealBall.add wp (acc, RealBall.abs (realSub (targetMat, i, j))))
              val rOff = offSum (0, RealBall.zero)
              val eigD = RealBall.fromInterval wp
                           (RealBall.lower wp (RealBall.sub wp (diag, rOff)),
                            RealBall.upper wp (RealBall.add wp (diag, rOff)))
            in
              RealBall.mul wp (eigD, congFactor)
            end)
        in
          if not (Vector.all RealBall.isFinite rawEigs) then
            {values = Vector.tabulate (n, fn _ => RealBall.indeterminate),
             vectors = {rows = n, cols = n, data = Vector.tabulate (Int.* (n, n), fn _ => RealBall.indeterminate)}}
          else
            let
              (* Merge overlapping Gershgorin intervals into certified connected components *)
              val rawBounds = Vector.tabulate (n, fn i =>
                let val b = Vector.sub (rawEigs, i)
                in (RealBall.lower wp b, RealBall.upper wp b) end)
              val visited = Array.array (n, false)
              val mergedArr = Array.array (n, RealBall.zero)
              fun fillComps i =
                if Int.>= (i, n) then ()
                else if Array.sub (visited, i) then fillComps (Int.+ (i, 1))
                else
                  let
                    val () = Array.update (visited, i, true)
                    val (l0, h0) = Vector.sub (rawBounds, i)
                    fun bfs ([], cLo, cHi, members) = (cLo, cHi, members)
                      | bfs (u :: rest, cLo, cHi, members) =
                          let
                            val (ul, uh) = Vector.sub (rawBounds, u)
                            fun scan (v, q, loAcc, hiAcc, mems) =
                              if Int.>= (v, n) then (q, loAcc, hiAcc, mems)
                              else if Array.sub (visited, v) then scan (Int.+ (v, 1), q, loAcc, hiAcc, mems)
                              else
                                let val (vl, vh) = Vector.sub (rawBounds, v)
                                in
                                  if BigFloat.le (vl, uh) andalso BigFloat.le (ul, vh) then
                                    (Array.update (visited, v, true);
                                     scan (Int.+ (v, 1), v :: q, BigFloat.min (loAcc, vl),
                                           BigFloat.max (hiAcc, vh), v :: mems))
                                  else scan (Int.+ (v, 1), q, loAcc, hiAcc, mems)
                                end
                            val (q', lo', hi', mems') = scan (0, rest, cLo, cHi, members)
                          in
                            bfs (q', lo', hi', mems')
                          end
                    val (cLo, cHi, mems) = bfs ([i], l0, h0, [i])
                    val compBall = RealBall.fromInterval wp (cLo, cHi)
                    val () = List.app (fn idxM => Array.update (mergedArr, idxM, compBall)) mems
                  in
                    fillComps (Int.+ (i, 1))
                  end
              val () = fillComps 0
              val mergedEigs = Array.vector mergedArr

              val avMat = realMul wp (symMat, vMat)
              val sqrt2Up = BigFloat.fromRealExact 1.4142135623730954
              val vecErrs = Vector.tabulate (n, fn j =>
                let
                  val lamJ = Vector.sub (mergedEigs, j)
                  fun gap (i, cur) =
                    if Int.>= (i, n) then cur
                    else if i = j then gap (Int.+ (i, 1), cur)
                    else
                      let
                        val d = RealBall.abs (RealBall.sub wp (lamJ, Vector.sub (mergedEigs, i)))
                        val dLo = RealBall.lower wp d
                      in
                        case cur of
                          NONE => SOME dLo
                        | SOME m => SOME (BigFloat.min (m, dLo))
                      end
                  val vNorm =
                    let
                      fun go (i, acc) =
                        if Int.>= (i, n) then acc
                        else go (Int.+ (i, 1), RealBall.add wp (acc, RealBall.sqr wp (realSub (vMat, i, j))))
                    in
                      safeSumSqSqrt (wp, wp, go (0, RealBall.zero))
                    end
                  val resSq =
                    let
                      fun go (i, acc) =
                        if Int.>= (i, n) then acc
                        else
                          let
                            val diff = RealBall.sub wp (realSub (avMat, i, j),
                                         RealBall.mul wp (lamJ, realSub (vMat, i, j)))
                          in
                            go (Int.+ (i, 1), RealBall.add wp (acc, RealBall.sqr wp diff))
                          end
                    in
                      safeSumSqSqrt (wp, wp, go (0, RealBall.zero))
                    end
                in
                  if RealBall.isZero resSq andalso
                     RealBall.eq (vNorm, RealBall.one) = RealBall.SurelyTrue then
                    SOME Mag.zero
                  else
                    let
                      val resUp = RealBall.upper wp resSq
                      val vNormLo = RealBall.lower wp vNorm
                      val vNormErr = realMagUpper (RealBall.sub wp (vNorm, RealBall.one))
                    in
                      case gap (0, NONE) of
                        NONE => NONE
                      | SOME gLo =>
                          if BigFloat.gt (gLo, BigFloat.zero) andalso
                             BigFloat.gt (vNormLo, BigFloat.zero) andalso
                             BigFloat.isFinite resUp then
                            let
                              val num = BigFloat.mul (wp, BigFloat.ToPosInf, sqrt2Up, resUp)
                              val den = BigFloat.mul (wp, BigFloat.ToNegInf, vNormLo, gLo)
                            in
                              if BigFloat.gt (den, BigFloat.zero) then
                                let
                                  val dk = BigFloat.divide (wp, BigFloat.ToPosInf, num, den)
                                in
                                  SOME (Mag.add (vNormErr, BigFloat.magUpper dk))
                                end
                              else NONE
                            end
                          else NONE
                    end
                end)

              val unitReal = RealBall.fromInterval prec (BigFloat.negOne, BigFloat.one)
              val certVecs = realFromRows (Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j =>
                  case Vector.sub (vecErrs, j) of
                    SOME err => realRoundBall (prec, RealBall.addError (realSub (vMat, i, j), err))
                  | NONE => unitReal)))
              val certVals = Vector.map (fn b => realRoundBall (prec, b)) mergedEigs
            in
              {values = certVals, vectors = certVecs}
            end
        end
    end

  fun matQr (prec : int) (a : complex_mat) : {q : complex_mat, r : complex_mat} =
    (checkPrec prec; complexQr prec a)

  fun matHouseholder (prec : int) (qFactor : complex_mat, rhs : complex_mat) : complex_mat =
    let
      val () = checkPrec prec
      val qr = complexRows qFactor
      val qc = complexCols qFactor
      val rr = complexRows rhs
      val () =
        if op <> (qr, qc) orelse op <> (qc, rr) then
          MathError.raiseError (MathError.DimensionMismatch, "BallLinAlg.matHouseholder", "dimension mismatch")
        else ()
    in
      complexMul prec (complexConjTranspose qFactor, rhs)
    end

  (* Approximate unit null vector of A - lam * I via complete-pivoting elimination *)
  fun bfcNullVec (wp : int, n : int, aMid : bfc vector, lamMid : bfc) : bfc vector =
    let
      val b = Array.tabulate (Int.* (n, n), fn pos =>
        let
          val r = Int.div (pos, n)
          val c = Int.mod (pos, n)
          val v = Vector.sub (aMid, pos)
        in
          if r = c then bfcSub (wp, v, lamMid) else v
        end)
      val colPerm = Array.tabulate (n, fn i => i)
      val maxB =
        let
          fun scan (i, acc) =
            if Int.>= (i, Int.* (n, n)) then acc
            else scan (Int.+ (i, 1), BigFloat.max (acc, bfcAbs (wp, Array.sub (b, i))))
        in
          scan (0, BigFloat.zero)
        end
      val tol = BigFloat.mul2Exp (maxB, IntInf.fromInt (Int.~ (Int.- (wp, 16))))
      fun elim k =
        if Int.>= (k, Int.- (n, 1)) then k
        else
          let
            fun findBest (r, c, bestR, bestC, bestSq) =
              if Int.>= (r, n) then (bestR, bestC, bestSq)
              else if Int.>= (c, n) then findBest (Int.+ (r, 1), k, bestR, bestC, bestSq)
              else
                let val sq = bfcAbsSq (wp, Array.sub (b, idx (n, r, c)))
                in
                  if BigFloat.gt (sq, bestSq) then findBest (r, Int.+ (c, 1), r, c, sq)
                  else findBest (r, Int.+ (c, 1), bestR, bestC, bestSq)
                end
            val (pR, pC, pivSq) = findBest (k, k, k, k, BigFloat.zero)
            val pivAbs = BigFloat.sqrt (wp, BigFloat.ToNearestEven, pivSq)
          in
            if BigFloat.isZero pivAbs orelse not (BigFloat.isFinite pivAbs) orelse
               BigFloat.le (pivAbs, tol) then k
            else
              let
                val () =
                  if op <> (pR, k) then
                    let
                      fun swapRow col =
                        if Int.>= (col, n) then ()
                        else
                          let val t = Array.sub (b, idx (n, k, col))
                          in
                            Array.update (b, idx (n, k, col), Array.sub (b, idx (n, pR, col)));
                            Array.update (b, idx (n, pR, col), t);
                            swapRow (Int.+ (col, 1))
                          end
                    in swapRow k end
                  else ()
                val () =
                  if op <> (pC, k) then
                    let
                      val tc = Array.sub (colPerm, k)
                      val () = Array.update (colPerm, k, Array.sub (colPerm, pC))
                      val () = Array.update (colPerm, pC, tc)
                      fun swapCol row =
                        if Int.>= (row, n) then ()
                        else
                          let val t = Array.sub (b, idx (n, row, k))
                          in
                            Array.update (b, idx (n, row, k), Array.sub (b, idx (n, row, pC)));
                            Array.update (b, idx (n, row, pC), t);
                            swapCol (Int.+ (row, 1))
                          end
                    in swapCol 0 end
                  else ()
                val piv = Array.sub (b, idx (n, k, k))
                fun elimRow i =
                  if Int.>= (i, n) then ()
                  else
                    let
                      val fac = bfcDiv (wp, Array.sub (b, idx (n, i, k)), piv)
                      fun elimCol j =
                        if Int.>= (j, n) then ()
                        else
                          (Array.update (b, idx (n, i, j),
                             bfcSub (wp, Array.sub (b, idx (n, i, j)),
                               bfcMul (wp, fac, Array.sub (b, idx (n, k, j)))));
                           elimCol (Int.+ (j, 1)))
                    in
                      elimCol (Int.+ (k, 1));
                      elimRow (Int.+ (i, 1))
                    end
              in
                elimRow (Int.+ (k, 1));
                elim (Int.+ (k, 1))
              end
          end
      val rank = elim 0
      val y = Array.array (n, bfcZero)
      val () = Array.update (y, rank, bfcOne)
      fun backSub i =
        if Int.< (i, 0) then ()
        else
          let
            fun sumR (j, acc) =
              if Int.> (j, rank) then acc
              else sumR (Int.+ (j, 1), bfcAdd (wp, acc, bfcMul (wp, Array.sub (b, idx (n, i, j)), Array.sub (y, j))))
            val rhs = bfcNeg (sumR (Int.+ (i, 1), bfcZero))
            val piv = Array.sub (b, idx (n, i, i))
          in
            Array.update (y, i, if bfcIsZero piv then bfcZero else bfcDiv (wp, rhs, piv));
            backSub (Int.- (i, 1))
          end
      val () = backSub (Int.- (rank, 1))
      val out = Array.array (n, bfcZero)
      fun unperm i =
        if Int.>= (i, n) then ()
        else (Array.update (out, Array.sub (colPerm, i), Array.sub (y, i)); unperm (Int.+ (i, 1)))
      val () = unperm 0
      val nrm =
        let
          fun go (i, acc) =
            if Int.>= (i, n) then BigFloat.sqrt (wp, BigFloat.ToNearestEven, acc)
            else go (Int.+ (i, 1), BigFloat.add (wp, BigFloat.ToNearestEven, acc, bfcAbsSq (wp, Array.sub (out, i))))
        in
          go (0, BigFloat.zero)
        end
    in
      if not (BigFloat.isFinite nrm) orelse BigFloat.isZero nrm then
        Vector.tabulate (n, fn i => if i = 0 then bfcOne else bfcZero)
      else
        let val invN = BigFloat.inv (wp, BigFloat.ToNearestEven, nrm)
        in Vector.tabulate (n, fn i => bfcScale (wp, invN, Array.sub (out, i))) end
    end

  (* Rump's Brouwer fixed-point certified simple eigenpair verification for A * x = lam * x *)
  fun rumpVerifyEigenpair (wp : int, n : int, a : complex_mat, lamMid : bfc, xMid : bfc vector)
      : (ComplexBall.t * ComplexBall.t vector) option =
    let
      fun cbMid z = (RealBall.mid (ComplexBall.re z), RealBall.mid (ComplexBall.im z))
      fun cbFromBfc (r, i) = ComplexBall.rect (RealBall.fromBigFloat r, RealBall.fromBigFloat i)
      fun findMaxK (i, bestK, bestSq) =
        if Int.>= (i, n) then (bestK, bestSq)
        else
          let val sq = bfcAbsSq (wp, Vector.sub (xMid, i))
          in
            if BigFloat.gt (sq, bestSq) then findMaxK (Int.+ (i, 1), i, sq)
            else findMaxK (Int.+ (i, 1), bestK, bestSq)
          end
      val (k, maxSq) = findMaxK (0, 0, BigFloat.zero)
    in
      if not (bfcIsFinite lamMid) orelse not (Vector.all bfcIsFinite xMid) orelse
         BigFloat.isZero maxSq orelse not (BigFloat.isFinite maxSq) then NONE
      else
        let
          val xk = Vector.sub (xMid, k)
          val xNorm = Vector.tabulate (n, fn i =>
            if i = k then bfcOne else bfcDiv (wp, Vector.sub (xMid, i), xk))
          val lamBall = cbFromBfc lamMid
          val mBall : complex_mat = {
            rows = n, cols = n,
            data = Vector.tabulate (Int.* (n, n), fn pos =>
              let
                val r = Int.div (pos, n)
                val c = Int.mod (pos, n)
              in
                if c = k then ComplexBall.neg (cbFromBfc (Vector.sub (xNorm, r)))
                else if r = c then ComplexBall.sub wp (Vector.sub (#data a, pos), lamBall)
                else Vector.sub (#data a, pos)
              end)
          }
          val mMid = Vector.map cbMid (#data mBall)
        in
          case bfcLuFactor (wp, n, mMid) of
            NONE => NONE
          | SOME (lu, perm) =>
              let
                val idMid = Vector.tabulate (Int.* (n, n), fn pos =>
                  if Int.div (pos, n) = Int.mod (pos, n) then bfcOne else bfcZero)
                val rArr = bfcLuApply (wp, n, lu, perm, n, idMid)
                val rBall : complex_mat = {rows = n, cols = n, data = Vector.map cbFromBfc (arrToVec rArr)}
                val xCol : complex_mat = {rows = n, cols = 1, data = Vector.map cbFromBfc xNorm}
                val resCol = complexSubMat wp (complexMul wp (a, xCol), complexScale wp (lamBall, xCol))
                val zCol = complexMul wp (rBall, complexScale wp (ComplexBall.neg ComplexBall.one, resCol))
                val cMat = complexSubMat wp (complexIdentity n, complexMul wp (rBall, mBall))
                val zeta = complexInfNormMag (n, 1, #data zCol)
                val gamma = complexInfNormMag (n, n, #data cMat)
                val rho = complexInfNormMag (n, n, #data rBall)
                val rCertOpt =
                  if Mag.compare (gamma, Mag.one) <> LESS orelse
                     not (Mag.isFinite zeta) orelse not (Mag.isFinite rho) then NONE
                  else if Mag.isZero zeta then SOME Mag.zero
                  else
                    let
                      val omGLo = Mag.subLower (Mag.one, gamma)
                      fun verifies r =
                        Mag.isFinite r andalso
                        Mag.compare (Mag.add (zeta, Mag.add (Mag.mul (gamma, r), Mag.mul (rho, Mag.sqr r))), r) = LESS
                    in
                      if Mag.isZero omGLo then NONE
                      else
                        let
                          val r1 = Mag.mul (Mag.divide (zeta, omGLo), Mag.fromReal 1.25)
                          val r2 = Mag.mul (Mag.divide (Mag.mul2Exp (zeta, z1), omGLo), Mag.fromReal 1.0625)
                        in
                          if verifies r1 then SOME r1
                          else if verifies r2 then SOME r2
                          else NONE
                        end
                    end
              in
                case rCertOpt of
                  NONE => NONE
                | SOME rCert =>
                    let
                      val lamCert = ComplexBall.addError (lamBall, rCert)
                      val xRaw = Vector.tabulate (n, fn i =>
                        if i = k then ComplexBall.one
                        else ComplexBall.addError (cbFromBfc (Vector.sub (xNorm, i)), rCert))
                      val xNormSq = Vector.foldl (fn (z, acc) => RealBall.add wp (acc, ComplexBall.absSq wp z))
                                      RealBall.zero xRaw
                      val xLen = safeSumSqSqrt (wp, wp, xNormSq)
                    in
                      if RealBall.isPositive xLen then
                        let
                          val xLenC = ComplexBall.fromRealBall xLen
                          val xUnit = Vector.map (fn z => ComplexBall.divide wp (z, xLenC)) xRaw
                        in
                          SOME (lamCert, xUnit)
                        end
                      else NONE
                    end
              end
        end
    end

  fun matEigen (prec : int) (a : complex_mat) : {values : ComplexBall.t list, vectors : complex_mat} =
    let
      val () = checkPrec prec
      val n = complexRows a
      val c = complexCols a
      val () = checkSquare (n, c, "matEigen")
      val values = complexEigenvalues prec a
    in
      if n = 1 then
        {values = values, vectors = complexIdentity 1}
      else if not (Vector.all ComplexBall.isFinite (#data a)) then
        {values = values,
         vectors = {rows = n, cols = n, data = Vector.tabulate (Int.* (n, n), fn _ => ComplexBall.indeterminate)}}
      else
        let
          fun cbMid z = (RealBall.mid (ComplexBall.re z), RealBall.mid (ComplexBall.im z))
          fun cbFromBfc (r, i) = ComplexBall.rect (RealBall.fromBigFloat r, RealBall.fromBigFloat i)
          val wp = Int.min (BigFloat.maxPrecBits, Int.max (128, Int.+ (prec, Int.+ (64, Int.* (4, n)))))
          val valArr = Vector.fromList values
          val aMid = Vector.map cbMid (#data a)
          val (tArr, uArr) = bfcSchurQr (wp, n, aMid)
          val usedT = Array.array (n, false)
          val unitReal = RealBall.fromInterval prec (BigFloat.negOne, BigFloat.one)
          val unitBox = ComplexBall.rect (unitReal, unitReal)

          fun isExactUnitEigvec (lam : ComplexBall.t, vBfc : bfc vector) : ComplexBall.t vector option =
            let
              val vRaw = Vector.map cbFromBfc vBfc
              val nSq = Vector.foldl (fn (z, acc) => RealBall.add wp (acc, ComplexBall.absSq wp z)) RealBall.zero vRaw
              val len = safeSumSqSqrt (wp, wp, nSq)
            in
              if not (RealBall.isPositive len) then NONE
              else
                let
                  val lenC = ComplexBall.fromRealBall len
                  val vUnit = Vector.map (fn z => ComplexBall.divide wp (z, lenC)) vRaw
                  fun checkRow r =
                    if Int.>= (r, n) then true
                    else
                      let
                        fun dot (col, acc) =
                          if Int.>= (col, n) then acc
                          else dot (Int.+ (col, 1), ComplexBall.add wp (acc, ComplexBall.mul wp (
                            complexSub (a, r, col), Vector.sub (vUnit, col))))
                        val res = ComplexBall.sub wp (dot (0, ComplexBall.zero),
                                    ComplexBall.mul wp (lam, Vector.sub (vUnit, r)))
                      in
                        ComplexBall.isZero res andalso checkRow (Int.+ (r, 1))
                      end
                in
                  if checkRow 0 then SOME (Vector.map (fn z => complexRoundBall (prec, z)) vUnit)
                  else NONE
                end
            end

          fun eigPairFor (lam : ComplexBall.t) : ComplexBall.t * ComplexBall.t vector =
            let
              val lamMid = cbMid lam
              (* Match closest unused Schur diagonal entry *)
              fun findClosest (k, bestK, bestD) =
                if Int.>= (k, n) then bestK
                else if Array.sub (usedT, k) then findClosest (Int.+ (k, 1), bestK, bestD)
                else
                  let
                    val d = bfcAbsSq (wp, bfcSub (wp, Array.sub (tArr, idx (n, k, k)), lamMid))
                  in
                    if case bestK of NONE => true | SOME _ => BigFloat.lt (d, bestD) then
                      findClosest (Int.+ (k, 1), SOME k, d)
                    else findClosest (Int.+ (k, 1), bestK, bestD)
                  end
              val schurCandOpt =
                case findClosest (0, NONE, BigFloat.zero) of
                  NONE => NONE
                | SOME k =>
                    let
                      val () = Array.update (usedT, k, true)
                      val tkk = Array.sub (tArr, idx (n, k, k))
                    in
                      case bfcSchurEigvecCol (wp, n, tArr, uArr, k) of
                        SOME v => SOME (tkk, v)
                      | NONE =>
                          SOME (tkk, Vector.tabulate (n, fn row => Array.sub (uArr, idx (n, row, k))))
                    end
              fun tryRump (lCand, vCand) =
                case rumpVerifyEigenpair (wp, n, a, lCand, vCand) of
                  SOME (lamCert, xUnit) =>
                    if ComplexBall.overlaps (lamCert, lam) then
                      let
                        val lamRefined =
                          case ComplexBall.intersect wp (lam, lamCert) of
                            SOME b => complexRoundBall (prec, b)
                          | NONE => lam
                      in
                        SOME (lamRefined, Vector.map (fn z => complexRoundBall (prec, z)) xUnit)
                      end
                    else NONE
                | NONE => NONE
            in
              case schurCandOpt of
                SOME (lC, vC) =>
                  (case tryRump (lC, vC) of
                     SOME res => res
                   | NONE =>
                       let val vNull = bfcNullVec (wp, n, aMid, lamMid)
                       in
                         case tryRump (lamMid, vNull) of
                           SOME res => res
                         | NONE =>
                             (case isExactUnitEigvec (lam, vC) of
                                SOME ev => (lam, ev)
                              | NONE =>
                                  (case isExactUnitEigvec (lam, vNull) of
                                     SOME ev => (lam, ev)
                                   | NONE => (lam, Vector.tabulate (n, fn _ => unitBox))))
                       end)
              | NONE =>
                  let val vNull = bfcNullVec (wp, n, aMid, lamMid)
                  in
                    case tryRump (lamMid, vNull) of
                      SOME res => res
                    | NONE =>
                        (case isExactUnitEigvec (lam, vNull) of
                           SOME ev => (lam, ev)
                         | NONE => (lam, Vector.tabulate (n, fn _ => unitBox)))
                  end
            end

          val pairs = Vector.tabulate (n, fn j => eigPairFor (Vector.sub (valArr, j)))
          val refinedVals = List.tabulate (n, fn j => #1 (Vector.sub (pairs, j)))
          val vecMat = complexFromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => Vector.sub (#2 (Vector.sub (pairs, j)), i))))
        in
          {values = refinedVals, vectors = vecMat}
        end
    end

  fun normL2 (prec : int) (xs : ComplexBall.t vector) : RealBall.t =
    let
      val () = checkPrec prec
      val n = Vector.length xs
      val wp = Int.max (Int.+ (prec, 16), 64)
      fun sumSq (i, acc) =
        if Int.>= (i, n) then acc
        else sumSq (Int.+ (i, 1), RealBall.add wp (acc, ComplexBall.absSq wp (Vector.sub (xs, i))))
    in
      if n = 0 then RealBall.zero
      else realRoundBall (prec, sumSq (0, RealBall.zero))
    end

  fun normLp (prec : int) (xs : ComplexBall.t vector, pOpt : RealBall.t option) : RealBall.t =
    let
      val () = checkPrec prec
      val n = Vector.length xs
      val wp = Int.max (Int.+ (prec, 24), 64)
    in
      if n = 0 then RealBall.zero
      else
        case pOpt of
          NONE =>
            let
              fun maxAbs (i, acc) =
                if Int.>= (i, n) then acc
                else maxAbs (Int.+ (i, 1), RealBall.max wp (acc, ComplexBall.abs wp (Vector.sub (xs, i))))
            in
              realRoundBall (prec, maxAbs (1, ComplexBall.abs wp (Vector.sub (xs, 0))))
            end
        | SOME p =>
            if not (RealBall.isFinite p) orelse not (RealBall.isPositive p) then
              MathError.raiseError (MathError.Domain, "BallLinAlg.normLp",
                "p must be strictly positive and finite")
            else if RealBall.eq (p, RealBall.one) = RealBall.SurelyTrue then
              let
                fun sumAbs (i, acc) =
                  if Int.>= (i, n) then acc
                  else sumAbs (Int.+ (i, 1), RealBall.add wp (acc, ComplexBall.abs wp (Vector.sub (xs, i))))
              in
                realRoundBall (prec, sumAbs (0, RealBall.zero))
              end
            else if RealBall.eq (p, RealBall.fromInt 2) = RealBall.SurelyTrue then
              RealBall.sqrt prec (normL2 wp xs)
            else
              let
                val absVec = Vector.tabulate (n, fn i => ComplexBall.abs wp (Vector.sub (xs, i)))
                val maxA = Vector.foldl (fn (a, acc) => RealBall.max wp (acc, a)) RealBall.zero absVec
              in
                if not (RealBall.isFinite maxA) then RealBall.indeterminate
                else if RealBall.isZero maxA then RealBall.zero
                else
                  let
                    val invP = RealBall.inv wp p
                    fun powNonNeg (a : RealBall.t, q : RealBall.t) : RealBall.t =
                      if not (RealBall.isFinite a) then RealBall.indeterminate
                      else if RealBall.isZero a then RealBall.zero
                      else if RealBall.isPositive a then RealElem.pow wp (a, q)
                      else
                        let
                          val upBf = RealBall.upper wp a
                        in
                          if not (BigFloat.isFinite upBf) then RealBall.indeterminate
                          else if BigFloat.le (upBf, BigFloat.zero) then RealBall.zero
                          else
                            let
                              val upPow = RealElem.pow wp (RealBall.fromBigFloat upBf, q)
                            in
                              RealBall.fromInterval wp (BigFloat.zero, RealBall.upper wp upPow)
                            end
                        end
                    val sumP =
                      if RealBall.isPositive maxA then
                        let
                          val midMax = RealBall.mid maxA
                          val scaleExp =
                            case BigFloat.toManExp midMax of
                              SOME {exp, ...} => IntInf.+ (exp, IntInf.fromInt (BigFloat.bitLength midMax))
                            | NONE => z0
                          val negScaleExp = IntInf.~ scaleExp
                          fun go (i, acc) =
                            if Int.>= (i, n) then acc
                            else
                              let val r = RealBall.mul2Exp (Vector.sub (absVec, i), negScaleExp) in
                                go (Int.+ (i, 1), RealBall.add wp (acc, powNonNeg (r, p)))
                              end
                        in
                          RealBall.mul2Exp (powNonNeg (go (0, RealBall.zero), invP), scaleExp)
                        end
                      else
                        let
                          fun go (i, acc) =
                            if Int.>= (i, n) then acc
                            else go (Int.+ (i, 1), RealBall.add wp (acc, powNonNeg (Vector.sub (absVec, i), p)))
                        in
                          powNonNeg (go (0, RealBall.zero), invP)
                        end
                  in
                    realRoundBall (prec, sumP)
                  end
              end
    end

end
