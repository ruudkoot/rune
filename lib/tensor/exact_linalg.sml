(* Exact linear algebra over `Rational.t`, arbitrary boxed fields (`TensorDtype.field`),
   and exact `IntInf.int` matrices including fraction-free Bareiss elimination,
   Hermite Normal Form (HNF), Smith Normal Form (SNF) with unimodular certificates,
   and integer lattice kernels.

   Implements: EXACT_LIN_ALG *)
structure ExactLinAlg :> EXACT_LIN_ALG =
struct
  datatype hnf_mode = RowHnf | ColHnf

  (* ---- Validation & Array Helpers ---- *)

  fun checkRank2 (opName : string, a : 'a Tensor.t) : int * int =
    case Tensor.shape a of
      [m, n] => (m, n)
    | _ => TensorError.fail (TensorError.ShapeMismatch,
             opName ^ ": expected rank-2 matrix, got rank " ^ Int.toString (Tensor.rank a))

  fun checkSquare (opName : string, a : 'a Tensor.t) : int =
    let
      val (m, n) = checkRank2 (opName, a)
    in
      if m <> n then
        TensorError.fail (TensorError.ShapeMismatch,
          opName ^ ": expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
      else m
    end

  fun checkExactField (opName : string, a : 'a Tensor.t) : 'a TensorDtype.dtype * 'a TensorDtype.field_ops =
    let
      val dt = Tensor.dtype a
      val id = Tensor.dtypeId a
      val () =
        if TensorDtype.isExact id then ()
        else TensorError.fail (TensorError.UnsupportedDtype,
               opName ^ ": requires exact field dtype, got " ^ TensorDtype.name dt)
    in
      case TensorDtype.fieldOps dt of
        SOME f => (dt, f)
      | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                  opName ^ ": dtype " ^ TensorDtype.name dt ^ " has no field operations")
    end

  fun checkExactRing (opName : string, a : 'a Tensor.t) : 'a TensorDtype.dtype * 'a TensorDtype.ring_ops =
    let
      val dt = Tensor.dtype a
      val id = Tensor.dtypeId a
      val () =
        if TensorDtype.isExact id then ()
        else TensorError.fail (TensorError.UnsupportedDtype,
               opName ^ ": requires exact ring dtype, got " ^ TensorDtype.name dt)
    in
      case TensorDtype.ringOps dt of
        SOME r => (dt, r)
      | NONE => TensorError.fail (TensorError.UnsupportedDtype,
                  opName ^ ": dtype " ^ TensorDtype.name dt ^ " has no ring operations")
    end

  fun checkIntInf (opName : string, a : Tensor.z_t) : unit =
    if Tensor.dtypeId a = TensorDtype.IntInf then ()
    else TensorError.fail (TensorError.UnsupportedDtype,
           opName ^ ": expected IntInf dtype, got " ^ TensorDtype.idName (Tensor.dtypeId a))

  fun toMatArr (a : 'a Tensor.t, m : int, n : int) : 'a array =
    let
      val v = Tensor.toVector a
    in
      Array.tabulate (m * n, fn i => Vector.sub (v, i))
    end

  fun fromMatArr (dt : 'a TensorDtype.dtype, m : int, n : int, arr : 'a array) : 'a Tensor.t =
    Tensor.fromVector dt ([m, n], Array.vector arr)

  fun idMatArr (one : 'a, zero : 'a, m : int) : 'a array =
    Array.tabulate (m * m, fn idx =>
      let val i = idx div m val j = idx mod m
      in if i = j then one else zero end)

  fun swapArrRows (arr : 'a array, cols : int, r1 : int, r2 : int) : unit =
    if r1 = r2 then ()
    else
      let
        val b1 = r1 * cols
        val b2 = r2 * cols
        fun loop c =
          if c >= cols then ()
          else
            let val tmp = Array.sub (arr, b1 + c)
            in
              Array.update (arr, b1 + c, Array.sub (arr, b2 + c));
              Array.update (arr, b2 + c, tmp);
              loop (c + 1)
            end
      in
        loop 0
      end

  fun swapArrCols (arr : 'a array, rows : int, cols : int, c1 : int, c2 : int) : unit =
    if c1 = c2 then ()
    else
      let
        fun loop r =
          if r >= rows then ()
          else
            let
              val i1 = r * cols + c1
              val i2 = r * cols + c2
              val tmp = Array.sub (arr, i1)
            in
              Array.update (arr, i1, Array.sub (arr, i2));
              Array.update (arr, i2, tmp);
              loop (r + 1)
            end
      in
        loop 0
      end

  (* ---- Exact Field Linear Algebra ---- *)

  fun rrefWithTransform (a : 'a Tensor.t)
    : {rref : 'a Tensor.t, transform : 'a Tensor.t, pivots : int list, rank : int} =
    let
      val (dt, fops) = checkExactField ("rrefWithTransform", a)
      val rops = #ring fops
      val zero = #zero rops
      val one = #one rops
      val sub = #sub rops
      val mul = #mul rops
      val inv = #inv fops
      val isZero = #isZero fops
      val (m, n) = checkRank2 ("rrefWithTransform", a)
      val wArr = toMatArr (a, m, n)
      val eArr = idMatArr (one, zero, m)

      fun findPivot (r, col) =
        if r >= m then NONE
        else if not (isZero (Array.sub (wArr, r * n + col))) then SOME r
        else findPivot (r + 1, col)

      fun scaleRow (arr, cols, r, sc) =
        let
          val base = r * cols
          fun loop c =
            if c >= cols then ()
            else (Array.update (arr, base + c, mul (sc, Array.sub (arr, base + c))); loop (c + 1))
        in
          loop 0
        end

      fun elimOtherRow (arr, cols, dstRow, pivRow, factor, startCol) =
        let
          val dBase = dstRow * cols
          val pBase = pivRow * cols
          fun loop c =
            if c >= cols then ()
            else
              let
                val v = sub (Array.sub (arr, dBase + c), mul (factor, Array.sub (arr, pBase + c)))
              in
                Array.update (arr, dBase + c, v);
                loop (c + 1)
              end
        in
          loop startCol
        end

      fun colLoop (col, pivRow, pivotsAcc) =
        if col >= n orelse pivRow >= m then (List.rev pivotsAcc, pivRow)
        else
          case findPivot (pivRow, col) of
            NONE => colLoop (col + 1, pivRow, pivotsAcc)
          | SOME p =>
              let
                val () = swapArrRows (wArr, n, pivRow, p)
                val () = swapArrRows (eArr, m, pivRow, p)
                val pivVal = Array.sub (wArr, pivRow * n + col)
                val invPiv = inv pivVal
                val () = scaleRow (wArr, n, pivRow, invPiv)
                val () = Array.update (wArr, pivRow * n + col, one)
                val () = scaleRow (eArr, m, pivRow, invPiv)
                fun elimRows r =
                  if r >= m then ()
                  else
                    (if r <> pivRow then
                       let val factor = Array.sub (wArr, r * n + col)
                       in
                         if not (isZero factor) then
                           (elimOtherRow (wArr, n, r, pivRow, factor, col);
                            Array.update (wArr, r * n + col, zero);
                            elimOtherRow (eArr, m, r, pivRow, factor, 0))
                         else ()
                       end
                     else ();
                     elimRows (r + 1))
                val () = elimRows 0
              in
                colLoop (col + 1, pivRow + 1, col :: pivotsAcc)
              end

      val (pivots, rk) = colLoop (0, 0, [])
    in
      {
        rref = fromMatArr (dt, m, n, wArr),
        transform = fromMatArr (dt, m, m, eArr),
        pivots = pivots,
        rank = rk
      }
    end

  fun rref (a : 'a Tensor.t) : {rref : 'a Tensor.t, pivots : int list, rank : int} =
    let
      val {rref = r, pivots, rank = rk, ...} = rrefWithTransform a
    in
      {rref = r, pivots = pivots, rank = rk}
    end

  fun lu (a : 'a Tensor.t) : {perm : int vector, l : 'a Tensor.t, u : 'a Tensor.t, sign : int} =
    let
      val (dt, fops) = checkExactField ("lu", a)
      val rops = #ring fops
      val zero = #zero rops
      val one = #one rops
      val sub = #sub rops
      val mul = #mul rops
      val divF = #div fops
      val isZero = #isZero fops
      val (m, n) = checkRank2 ("lu", a)
      val k = Int.min (m, n)
      val permArr = Array.tabulate (m, fn i => i)
      val uArr = toMatArr (a, m, n)
      val lArr = Array.tabulate (m * k, fn idx =>
        let val i = idx div k val j = idx mod k
        in if i = j then one else zero end)
      val signRef = ref 1

      fun swapLPrefix (r1, r2, lim) =
        if r1 = r2 then ()
        else
          let
            fun loop c =
              if c >= lim then ()
              else
                let
                  val i1 = r1 * k + c
                  val i2 = r2 * k + c
                  val tmp = Array.sub (lArr, i1)
                in
                  Array.update (lArr, i1, Array.sub (lArr, i2));
                  Array.update (lArr, i2, tmp);
                  loop (c + 1)
                end
          in
            loop 0
          end

      fun step j =
        if j >= k then ()
        else
          let
            fun findPiv r =
              if r >= m then NONE
              else if not (isZero (Array.sub (uArr, r * n + j))) then SOME r
              else findPiv (r + 1)
          in
            case findPiv j of
              NONE => step (j + 1)
            | SOME p =>
                let
                  val () =
                    if p <> j then
                      let
                        val tp = Array.sub (permArr, j)
                      in
                        Array.update (permArr, j, Array.sub (permArr, p));
                        Array.update (permArr, p, tp);
                        swapArrRows (uArr, n, j, p);
                        swapLPrefix (j, p, j);
                        signRef := ~ (!signRef)
                      end
                    else ()
                  val piv = Array.sub (uArr, j * n + j)
                  fun elimRow i =
                    if i >= m then ()
                    else
                      let
                        val uij = Array.sub (uArr, i * n + j)
                      in
                        if not (isZero uij) then
                          let
                            val factor = divF (uij, piv)
                            val () = Array.update (lArr, i * k + j, factor)
                            val () = Array.update (uArr, i * n + j, zero)
                            fun updCol c =
                              if c >= n then ()
                              else
                                let
                                  val v = sub (Array.sub (uArr, i * n + c),
                                               mul (factor, Array.sub (uArr, j * n + c)))
                                in
                                  Array.update (uArr, i * n + c, v);
                                  updCol (c + 1)
                                end
                          in
                            updCol (j + 1)
                          end
                        else ();
                        elimRow (i + 1)
                      end
                in
                  elimRow (j + 1);
                  step (j + 1)
                end
          end

      val () = step 0
      val uTop = Array.tabulate (k * n, fn idx => Array.sub (uArr, idx))
    in
      {
        perm = Array.vector permArr,
        l = fromMatArr (dt, m, k, lArr),
        u = fromMatArr (dt, k, n, uTop),
        sign = !signRef
      }
    end

  fun det (a : 'a Tensor.t) : 'a =
    let
      val (dt, fops) = checkExactField ("det", a)
      val rops = #ring fops
      val one = #one rops
      val zero = #zero rops
      val mul = #mul rops
      val neg = #neg rops
      val n = checkSquare ("det", a)
    in
      if n = 0 then one
      else
        let
          val {u, sign, ...} = lu a
          val uVec = Tensor.toVector u
          fun prodDiag (i, acc) =
            if i >= n then acc
            else prodDiag (i + 1, mul (acc, Vector.sub (uVec, i * n + i)))
          val d = prodDiag (0, one)
          val _ = zero
          val _ = dt
        in
          if sign < 0 then neg d else d
        end
    end

  fun inv (a : 'a Tensor.t) : 'a Tensor.t =
    let
      val n = checkSquare ("inv", a)
      val {transform, rank = rk, ...} = rrefWithTransform a
    in
      if rk < n then
        TensorError.fail (TensorError.SingularMatrix, "inv: matrix is singular")
      else
        transform
    end

  fun solve (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val (dt, fops) = checkExactField ("solve", a)
      val () =
        if Tensor.dtypeId a = Tensor.dtypeId b then ()
        else TensorError.fail (TensorError.DtypeMismatch, "solve: dtype mismatch")
      val n = checkSquare ("solve", a)
      val (isVec, nrhs) =
        case Tensor.shape b of
          [nb] =>
            if nb <> n then
              TensorError.fail (TensorError.ShapeMismatch, "solve: rhs length mismatch")
            else (true, 1)
        | [nb, k] =>
            if nb <> n then
              TensorError.fail (TensorError.ShapeMismatch, "solve: rhs row count mismatch")
            else (false, k)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "solve: expected 1-D or 2-D rhs")
    in
      if n = 0 then
        if isVec then Tensor.zeros dt [0] else Tensor.zeros dt [0, nrhs]
      else
        let
          val rops = #ring fops
          val zero = #zero rops
          val sub = #sub rops
          val mul = #mul rops
          val divF = #div fops
          val isZero = #isZero fops
          val {perm, l, u, ...} = lu a
          val lVec = Tensor.toVector l
          val uVec = Tensor.toVector u
          val bVec = Tensor.toVector b
          (* Check non-singularity *)
          fun checkU i =
            if i >= n then ()
            else if isZero (Vector.sub (uVec, i * n + i)) then
              TensorError.fail (TensorError.SingularMatrix, "solve: matrix is singular")
            else checkU (i + 1)
          val () = checkU 0

          (* Forward & backward substitution on permuted RHS *)
          val yArr = Array.array (n * nrhs, zero)
          val xArr = Array.array (n * nrhs, zero)

          fun fwd i =
            if i >= n then ()
            else
              let
                val pi = Vector.sub (perm, i)
                fun colLoop c =
                  if c >= nrhs then ()
                  else
                    let
                      fun dot (j, acc) =
                        if j >= i then acc
                        else dot (j + 1, sub (acc, mul (Vector.sub (lVec, i * n + j), Array.sub (yArr, j * nrhs + c))))
                    in
                      Array.update (yArr, i * nrhs + c, dot (0, Vector.sub (bVec, pi * nrhs + c)));
                      colLoop (c + 1)
                    end
              in
                colLoop 0;
                fwd (i + 1)
              end
          val () = fwd 0

          fun bwd i =
            if i < 0 then ()
            else
              let
                val uii = Vector.sub (uVec, i * n + i)
                fun colLoop c =
                  if c >= nrhs then ()
                  else
                    let
                      fun dot (j, acc) =
                        if j >= n then acc
                        else dot (j + 1, sub (acc, mul (Vector.sub (uVec, i * n + j), Array.sub (xArr, j * nrhs + c))))
                    in
                      Array.update (xArr, i * nrhs + c, divF (dot (i + 1, Array.sub (yArr, i * nrhs + c)), uii));
                      colLoop (c + 1)
                    end
              in
                colLoop 0;
                bwd (i - 1)
              end
          val () = bwd (n - 1)
        in
          if isVec then Tensor.fromVector dt ([n], Array.vector xArr)
          else Tensor.fromVector dt ([n, nrhs], Array.vector xArr)
        end
    end

  fun buildNullspaceFromRref (dt : 'a TensorDtype.dtype, rops : 'a TensorDtype.ring_ops,
                              rVec : 'a vector, n : int, pivots : int list) : 'a Tensor.t list =
    let
      val zero = #zero rops
      val one = #one rops
      val neg = #neg rops
      fun mem (x, xs) = List.exists (fn y => y = x) xs
      val freeCols = List.filter (fn c => not (mem (c, pivots))) (List.tabulate (n, fn i => i))
    in
      List.map (fn f =>
        let
          val arr = Array.array (n, zero)
          val () = Array.update (arr, f, one)
          val () =
            let
              fun setPiv (_, []) = ()
                | setPiv (rowIdx, pivCol :: rest) =
                    (Array.update (arr, pivCol, neg (Vector.sub (rVec, rowIdx * n + f)));
                     setPiv (rowIdx + 1, rest))
            in
              setPiv (0, pivots)
            end
        in
          Tensor.fromVector dt ([n], Array.vector arr)
        end) freeCols
    end

  fun solveAll (a : 'a Tensor.t, b : 'a Tensor.t)
    : {particular : 'a Tensor.t, nullBasis : 'a Tensor.t list} option =
    let
      val (dt, fops) = checkExactField ("solveAll", a)
      val () =
        if Tensor.dtypeId a = Tensor.dtypeId b then ()
        else TensorError.fail (TensorError.DtypeMismatch, "solveAll: dtype mismatch")
      val (m, n) = checkRank2 ("solveAll", a)
      val () =
        case Tensor.shape b of
          [nb] =>
            if nb <> m then
              TensorError.fail (TensorError.ShapeMismatch, "solveAll: rhs length mismatch")
            else ()
        | _ => TensorError.fail (TensorError.ShapeMismatch, "solveAll: expected 1-D rhs vector")
      val rops = #ring fops
      val zero = #zero rops
      val add = #add rops
      val mul = #mul rops
      val isZero = #isZero fops
      val {rref = rMat, transform = eMat, pivots, rank = rk} = rrefWithTransform a
      val eVec = Tensor.toVector eMat
      val bVec = Tensor.toVector b
      val rhs =
        Vector.tabulate (m, fn i =>
          let
            fun dot (j, acc) =
              if j >= m then acc
              else dot (j + 1, add (acc, mul (Vector.sub (eVec, i * m + j), Vector.sub (bVec, j))))
          in
            dot (0, zero)
          end)
      fun checkConsistent i =
        if i >= m then true
        else if isZero (Vector.sub (rhs, i)) then checkConsistent (i + 1)
        else false
    in
      if not (checkConsistent rk) then NONE
      else
        let
          val partArr = Array.array (n, zero)
          val () =
            let
              fun setPart (_, []) = ()
                | setPart (rowIdx, pivCol :: rest) =
                    (Array.update (partArr, pivCol, Vector.sub (rhs, rowIdx));
                     setPart (rowIdx + 1, rest))
            in
              setPart (0, pivots)
            end
          val rVec = Tensor.toVector rMat
          val nullB = buildNullspaceFromRref (dt, rops, rVec, n, pivots)
        in
          SOME {
            particular = Tensor.fromVector dt ([n], Array.vector partArr),
            nullBasis = nullB
          }
        end
    end

  fun rank (a : 'a Tensor.t) : int = #rank (rref a)

  fun nullspace (a : 'a Tensor.t) : 'a Tensor.t list =
    let
      val (dt, fops) = checkExactField ("nullspace", a)
      val (_, n) = checkRank2 ("nullspace", a)
      val {rref = rMat, pivots, ...} = rref a
      val rVec = Tensor.toVector rMat
    in
      buildNullspaceFromRref (dt, #ring fops, rVec, n, pivots)
    end

  fun colspace (a : 'a Tensor.t) : 'a Tensor.t list =
    let
      val _ = checkExactField ("colspace", a)
      val _ = checkRank2 ("colspace", a)
      val {pivots, ...} = rref a
    in
      List.map (fn c => Tensor.copy (Tensor.slice (a, [Tensor.All, Tensor.Idx c]))) pivots
    end

  (* ---- Berkowitz Division-Free Characteristic Polynomial ---- *)

  fun charPoly (a : 'a Tensor.t) : 'a vector =
    let
      val (_, rops) = checkExactRing ("charPoly", a)
      val n = checkSquare ("charPoly", a)
      val zero = #zero rops
      val one = #one rops
      val add = #add rops
      val sub = #sub rops
      val mul = #mul rops
      val neg = #neg rops
    in
      if n = 0 then Vector.fromList [one]
      else
        let
          val aVec = Tensor.toVector a
          fun getA (i, j) = Vector.sub (aVec, i * n + j)

          (* Step from trailing index k = n - 1 down to 0.
             `qDesc` holds coefficients of det(x I - A[k+1..n-1, k+1..n-1]) in
             descending degree order: [1, c_{m-1}, ..., c_0]. *)
          fun step (k, qDesc : 'a vector) : 'a vector =
            if k < 0 then qDesc
            else
              let
                val m = n - 1 - k (* dimension of trailing submatrix M *)
                val a00 = getA (k, k)
              in
                if m = 0 then
                  step (k - 1, Vector.fromList [one, neg a00])
                else
                  let
                    (* Compute t_0 = 1, t_1 = -a00, t_p = -(R * M^{p-2} * C) for p = 2..m+1 *)
                    val tArr = Array.array (m + 2, zero)
                    val () = Array.update (tArr, 0, one)
                    val () = Array.update (tArr, 1, neg a00)
                    (* Start vector v = C = A[k+1..n-1, k] *)
                    val vArr = Array.tabulate (m, fn i => getA (k + 1 + i, k))
                    fun compT p =
                      if p > m + 1 then ()
                      else
                        let
                          (* dot R * v *)
                          fun dotR (j, acc) =
                            if j >= m then acc
                            else dotR (j + 1, add (acc, mul (getA (k, k + 1 + j), Array.sub (vArr, j))))
                          val () = Array.update (tArr, p, neg (dotR (0, zero)))
                        in
                          if p < m + 1 then
                            let
                              val vNext = Array.tabulate (m, fn i =>
                                let
                                  fun dotM (j, acc) =
                                    if j >= m then acc
                                    else dotM (j + 1, add (acc, mul (getA (k + 1 + i, k + 1 + j), Array.sub (vArr, j))))
                                in
                                  dotM (0, zero)
                                end)
                              val () = Array.copy {src = vNext, dst = vArr, di = 0}
                            in
                              compT (p + 1)
                            end
                          else ()
                        end
                    val () = compT 2
                    (* Toeplitz product: qNew[i] = sum_{j=0}^{min(i, m)} t[i - j] * qDesc[j] *)
                    val qNew = Vector.tabulate (m + 2, fn i =>
                      let
                        val jMax = Int.min (i, m)
                        fun sumJ (j, acc) =
                          if j > jMax then acc
                          else sumJ (j + 1, add (acc, mul (Array.sub (tArr, i - j), Vector.sub (qDesc, j))))
                      in
                        sumJ (0, zero)
                      end)
                  in
                    step (k - 1, qNew)
                  end
              end

          val desc = step (n - 1, Vector.fromList [one])
          val len = Vector.length desc
        in
          Vector.tabulate (len, fn i => Vector.sub (desc, len - 1 - i))
        end
    end

  (* ---- Fraction-Free Bareiss Elimination (`IntInf`) ---- *)

  val zZero = IntInf.fromInt 0
  val zOne = IntInf.fromInt 1

  fun bareissDet (a : Tensor.z_t) : IntInf.int =
    let
      val () = checkIntInf ("bareissDet", a)
      val n = checkSquare ("bareissDet", a)
    in
      if n = 0 then zOne
      else if n = 1 then Tensor.get (a, [0, 0])
      else
        let
          val mArr = toMatArr (a, n, n)
          fun findBestPivot k =
            let
              fun loop (r, bestOpt) =
                if r >= n then bestOpt
                else
                  let val v = IntInf.abs (Array.sub (mArr, r * n + k))
                  in
                    if v = zZero then loop (r + 1, bestOpt)
                    else
                      case bestOpt of
                        NONE => loop (r + 1, SOME (r, v))
                      | SOME (_, bv) =>
                          if IntInf.< (v, bv) then loop (r + 1, SOME (r, v))
                          else loop (r + 1, bestOpt)
                  end
            in
              Option.map #1 (loop (k, NONE))
            end

          fun elim (k, prevPiv, sign) =
            if k >= n - 1 then IntInf.* (IntInf.fromInt sign, Array.sub (mArr, (n - 1) * n + (n - 1)))
            else
              case findBestPivot k of
                NONE => zZero
              | SOME p =>
                  let
                    val sign' = if p <> k then (swapArrRows (mArr, n, k, p); ~sign) else sign
                    val piv = Array.sub (mArr, k * n + k)
                    fun rowLoop i =
                      if i >= n then ()
                      else
                        let
                          val mik = Array.sub (mArr, i * n + k)
                          fun colLoop j =
                            if j >= n then ()
                            else
                              let
                                val num = IntInf.- (IntInf.* (Array.sub (mArr, i * n + j), piv),
                                                    IntInf.* (mik, Array.sub (mArr, k * n + j)))
                              in
                                Array.update (mArr, i * n + j, IntInf.quot (num, prevPiv));
                                colLoop (j + 1)
                              end
                        in
                          colLoop (k + 1);
                          rowLoop (i + 1)
                        end
                    val () = rowLoop (k + 1)
                  in
                    elim (k + 1, piv, sign')
                  end
        in
          elim (0, zOne, 1)
        end
    end

  fun bareissSolve (a : Tensor.z_t, b : Tensor.z_t) : {numer : Tensor.z_t, denom : IntInf.int} =
    let
      val () = checkIntInf ("bareissSolve", a)
      val () =
        if Tensor.dtypeId b = TensorDtype.IntInf then ()
        else TensorError.fail (TensorError.DtypeMismatch, "bareissSolve: b must have IntInf dtype")
      val n = checkSquare ("bareissSolve", a)
      val (isVec, nrhs) =
        case Tensor.shape b of
          [nb] =>
            if nb <> n then
              TensorError.fail (TensorError.ShapeMismatch, "bareissSolve: rhs length mismatch")
            else (true, 1)
        | [nb, k] =>
            if nb <> n then
              TensorError.fail (TensorError.ShapeMismatch, "bareissSolve: rhs row count mismatch")
            else (false, k)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "bareissSolve: expected 1-D or 2-D rhs")
    in
      if n = 0 then
        {numer = Tensor.copy b, denom = zOne}
      else
        let
          val cols = n + nrhs
          val aVec = Tensor.toVector a
          val bVec = Tensor.toVector b
          val mArr = Array.tabulate (n * cols, fn idx =>
            let
              val i = idx div cols
              val j = idx mod cols
            in
              if j < n then Vector.sub (aVec, i * n + j)
              else Vector.sub (bVec, i * nrhs + (j - n))
            end)

          fun findBestPivot k =
            let
              fun loop (r, bestOpt) =
                if r >= n then bestOpt
                else
                  let val v = IntInf.abs (Array.sub (mArr, r * cols + k))
                  in
                    if v = zZero then loop (r + 1, bestOpt)
                    else
                      case bestOpt of
                        NONE => loop (r + 1, SOME (r, v))
                      | SOME (_, bv) =>
                          if IntInf.< (v, bv) then loop (r + 1, SOME (r, v))
                          else loop (r + 1, bestOpt)
                  end
            in
              Option.map #1 (loop (k, NONE))
            end

          fun elim (k, prevPiv) =
            if k >= n then prevPiv
            else
              case findBestPivot k of
                NONE => TensorError.fail (TensorError.SingularMatrix, "bareissSolve: matrix is singular")
              | SOME p =>
                  let
                    val () = if p <> k then swapArrRows (mArr, cols, k, p) else ()
                    val piv = Array.sub (mArr, k * cols + k)
                    fun rowLoop i =
                      if i >= n then ()
                      else
                        (if i <> k then
                           let
                             val mik = Array.sub (mArr, i * cols + k)
                             fun colLoop j =
                               if j >= cols then ()
                               else
                                 let
                                   val num = IntInf.- (IntInf.* (Array.sub (mArr, i * cols + j), piv),
                                                       IntInf.* (mik, Array.sub (mArr, k * cols + j)))
                                 in
                                   Array.update (mArr, i * cols + j, IntInf.quot (num, prevPiv));
                                   colLoop (j + 1)
                                 end
                           in
                             colLoop (k + 1);
                             Array.update (mArr, i * cols + k, zZero)
                           end
                         else ();
                         rowLoop (i + 1))
                    val () = rowLoop 0
                  in
                    elim (k + 1, piv)
                  end

          val rawDenom = elim (0, zOne)
          val flip = IntInf.< (rawDenom, zZero)
          val denom = if flip then IntInf.~ rawDenom else rawDenom
          val numVec = Vector.tabulate (n * nrhs, fn idx =>
            let
              val i = idx div nrhs
              val c = idx mod nrhs
              val v = Array.sub (mArr, i * cols + n + c)
            in
              if flip then IntInf.~ v else v
            end)
          val numer =
            if isVec then Tensor.fromVector TensorDtype.intInf ([n], numVec)
            else Tensor.fromVector TensorDtype.intInf ([n, nrhs], numVec)
        in
          {numer = numer, denom = denom}
        end
    end

  (* ---- Hermite Normal Form (HMM Pivot Selection + LLL Kernel Reduction) ---- *)

  fun nearestIntDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      val posB = IntInf.abs b
      val q = IntInf.div (a, posB)
      val r = IntInf.mod (a, posB)
      val q' =
        if IntInf.> (IntInf.* (IntInf.fromInt 2, r), posB) then IntInf.+ (q, zOne)
        else q
    in
      if IntInf.< (b, zZero) then IntInf.~ q' else q'
    end

  fun rowL1Norm (arr : IntInf.int array, cols : int, r : int) : IntInf.int =
    let
      val base = r * cols
      fun loop (c, acc) =
        if c >= cols then acc
        else loop (c + 1, IntInf.+ (acc, IntInf.abs (Array.sub (arr, base + c))))
    in
      loop (0, zZero)
    end

  fun negateArrRow (arr : IntInf.int array, cols : int, r : int) : unit =
    let
      val base = r * cols
      fun loop c =
        if c >= cols then ()
        else (Array.update (arr, base + c, IntInf.~ (Array.sub (arr, base + c))); loop (c + 1))
    in
      loop 0
    end

  fun subScaledArrRow (arr : IntInf.int array, cols : int, dstRow : int, srcRow : int, q : IntInf.int) : unit =
    if q = zZero then ()
    else
      let
        val dBase = dstRow * cols
        val sBase = srcRow * cols
        fun loop c =
          if c >= cols then ()
          else
            let
              val v = IntInf.- (Array.sub (arr, dBase + c), IntInf.* (q, Array.sub (arr, sBase + c)))
            in
              Array.update (arr, dBase + c, v);
              loop (c + 1)
            end
      in
        loop 0
      end

  fun dotArrRows (arr : IntInf.int array, cols : int, r1 : int, r2 : int) : IntInf.int =
    let
      val b1 = r1 * cols
      val b2 = r2 * cols
      fun loop (c, acc) =
        if c >= cols then acc
        else loop (c + 1, IntInf.+ (acc, IntInf.* (Array.sub (arr, b1 + c), Array.sub (arr, b2 + c))))
    in
      loop (0, zZero)
    end

  (* Unimodular pairwise Euclidean size-reduction on rows [startRow .. endRow - 1]
     of `uArr` (kernel rows where `H` is zero, keeping `U * A = H` invariant!). *)
  fun reduceKernelBasis (uArr : IntInf.int array, m : int, r : int) : unit =
    let
      val kCount = m - r
    in
      if kCount <= 1 then ()
      else
        let
          fun pass changed i =
            if i >= m then
              if changed then pass false r else ()
            else
              let
                val chRef = ref changed
                fun inner j =
                  if j >= m then ()
                  else
                    (if i <> j then
                       let
                         val normJ = dotArrRows (uArr, m, j, j)
                       in
                         if normJ <> zZero then
                           let
                             val dij = dotArrRows (uArr, m, i, j)
                             val q = nearestIntDiv (dij, normJ)
                           in
                             if q <> zZero then
                               (subScaledArrRow (uArr, m, i, j, q);
                                chRef := true)
                             else ()
                           end
                         else ()
                       end
                     else ();
                     inner (j + 1))
              in
                inner r;
                pass (!chRef) (i + 1)
              end
        in
          pass false r
        end
    end

  (* Reduce pivot rows `0 .. r - 1` of `uArr` modulo kernel rows `r .. m - 1` of `uArr`
     (preserves `U * A = H` identically and keeps `|det U| = 1`). *)
  fun reducePivotsModKernel (uArr : IntInf.int array, m : int, r : int) : unit =
    if r = 0 orelse r >= m then ()
    else
      let
        fun row i =
          if i >= r then ()
          else
            let
              fun pass changed =
                let
                  val chRef = ref false
                  fun kLoop kz =
                    if kz >= m then ()
                    else
                      let
                        val normK = dotArrRows (uArr, m, kz, kz)
                      in
                        if normK <> zZero then
                          let
                            val dik = dotArrRows (uArr, m, i, kz)
                            val q = nearestIntDiv (dik, normK)
                          in
                            if q <> zZero then
                              (subScaledArrRow (uArr, m, i, kz, q);
                               chRef := true)
                            else ()
                          end
                        else ();
                        kLoop (kz + 1)
                      end
                in
                  kLoop r;
                  if !chRef then pass true else ()
                end
            in
              pass false;
              row (i + 1)
            end
      in
        row 0
      end

  fun rowHnfKernel (hArr : IntInf.int array, uArr : IntInf.int array, m : int, n : int, computeU : bool) : int =
    let
      fun elimCol (col, pivRow) =
        if col >= n orelse pivRow >= m then pivRow
        else
          let
            (* Havas-Majewski-Matthews greedy Euclidean reduction in column `col` *)
            fun gcdLoop () =
              let
                fun findBest (i, bestOpt) =
                  if i >= m then bestOpt
                  else
                    let
                      val v = IntInf.abs (Array.sub (hArr, i * n + col))
                    in
                      if v = zZero then findBest (i + 1, bestOpt)
                      else
                        let
                          val norm =
                            if computeU then IntInf.+ (rowL1Norm (hArr, n, i), rowL1Norm (uArr, m, i))
                            else rowL1Norm (hArr, n, i)
                        in
                          case bestOpt of
                            NONE => findBest (i + 1, SOME (i, v, norm))
                          | SOME (_, bv, bn) =>
                              if IntInf.< (v, bv) orelse (v = bv andalso IntInf.< (norm, bn)) then
                                findBest (i + 1, SOME (i, v, norm))
                              else
                                findBest (i + 1, bestOpt)
                        end
                    end
              in
                case findBest (pivRow, NONE) of
                  NONE => false
                | SOME (bestI, _, _) =>
                    let
                      val () =
                        if bestI <> pivRow then
                          (swapArrRows (hArr, n, pivRow, bestI);
                           if computeU then swapArrRows (uArr, m, pivRow, bestI) else ())
                        else ()
                      val () =
                        if IntInf.< (Array.sub (hArr, pivRow * n + col), zZero) then
                          (negateArrRow (hArr, n, pivRow);
                           if computeU then negateArrRow (uArr, m, pivRow) else ())
                        else ()
                      val piv = Array.sub (hArr, pivRow * n + col)
                      val reducedAny = ref false
                      fun redRow i =
                        if i >= m then ()
                        else
                          let
                            val x = Array.sub (hArr, i * n + col)
                          in
                            if x <> zZero then
                              let
                                val q = nearestIntDiv (x, piv)
                                val q' = if q = zZero then (if IntInf.> (x, zZero) then zOne else IntInf.~ zOne) else q
                              in
                                subScaledArrRow (hArr, n, i, pivRow, q');
                                if computeU then subScaledArrRow (uArr, m, i, pivRow, q') else ();
                                reducedAny := true
                              end
                            else ();
                            redRow (i + 1)
                          end
                      val () = redRow (pivRow + 1)
                    in
                      if !reducedAny then gcdLoop () else true
                    end
              end
          in
            if not (gcdLoop ()) then elimCol (col + 1, pivRow)
            else
              let
                val piv = Array.sub (hArr, pivRow * n + col)
                (* Canonical upper reduction: 0 <= H[k, col] < piv for k < pivRow *)
                fun redAbove k =
                  if k >= pivRow then ()
                  else
                    let
                      val x = Array.sub (hArr, k * n + col)
                      val q = IntInf.div (x, piv)
                    in
                      if q <> zZero then
                        (subScaledArrRow (hArr, n, k, pivRow, q);
                         if computeU then subScaledArrRow (uArr, m, k, pivRow, q) else ())
                      else ();
                      redAbove (k + 1)
                    end
                val () = redAbove 0
              in
                elimCol (col + 1, pivRow + 1)
              end
          end

      val rk = elimCol (0, 0)
      val () =
        if computeU andalso rk < m then
          (reduceKernelBasis (uArr, m, rk);
           reducePivotsModKernel (uArr, m, rk))
        else ()
    in
      rk
    end

  fun hnfWithTransform (mode : hnf_mode) (a : Tensor.z_t) : {h : Tensor.z_t, u : Tensor.z_t, rank : int} =
    let
      val () = checkIntInf ("hnfWithTransform", a)
      val (m, n) = checkRank2 ("hnfWithTransform", a)
    in
      case mode of
        RowHnf =>
          let
            val hArr = toMatArr (a, m, n)
            val uArr = idMatArr (zOne, zZero, m)
            val rk = rowHnfKernel (hArr, uArr, m, n, true)
          in
            {
              h = fromMatArr (TensorDtype.intInf, m, n, hArr),
              u = fromMatArr (TensorDtype.intInf, m, m, uArr),
              rank = rk
            }
          end
      | ColHnf =>
          (* PARI/GP `mathnf` duality: reverse-transpose A into B (n x m) where
             B[r, c] = A[m - 1 - c, n - 1 - r], compute RowHnf U_B * B = H_B,
             and un-reverse-transpose back to A * U = H. *)
          let
            val aVec = Tensor.toVector a
            val bArr = Array.tabulate (n * m, fn idx =>
              let
                val r = idx div m
                val c = idx mod m
              in
                Vector.sub (aVec, (m - 1 - c) * n + (n - 1 - r))
              end)
            val ubArr = idMatArr (zOne, zZero, n)
            val rk = rowHnfKernel (bArr, ubArr, n, m, true)
            val hOut = Array.tabulate (m * n, fn idx =>
              let
                val i = idx div n
                val j = idx mod n
              in
                Array.sub (bArr, (n - 1 - j) * m + (m - 1 - i))
              end)
            val uOut = Array.tabulate (n * n, fn idx =>
              let
                val r = idx div n
                val c = idx mod n
              in
                Array.sub (ubArr, (n - 1 - c) * n + (n - 1 - r))
              end)
          in
            {
              h = fromMatArr (TensorDtype.intInf, m, n, hOut),
              u = fromMatArr (TensorDtype.intInf, n, n, uOut),
              rank = rk
            }
          end
    end

  fun hnf (mode : hnf_mode) (a : Tensor.z_t) : Tensor.z_t =
    let
      val () = checkIntInf ("hnf", a)
      val (m, n) = checkRank2 ("hnf", a)
    in
      case mode of
        RowHnf =>
          let
            val hArr = toMatArr (a, m, n)
            val uDummy = Array.array (0, zZero)
            val _ = rowHnfKernel (hArr, uDummy, m, n, false)
          in
            fromMatArr (TensorDtype.intInf, m, n, hArr)
          end
      | ColHnf =>
          let
            val aVec = Tensor.toVector a
            val bArr = Array.tabulate (n * m, fn idx =>
              let
                val r = idx div m
                val c = idx mod m
              in
                Vector.sub (aVec, (m - 1 - c) * n + (n - 1 - r))
              end)
            val uDummy = Array.array (0, zZero)
            val _ = rowHnfKernel (bArr, uDummy, n, m, false)
            val hOut = Array.tabulate (m * n, fn idx =>
              let
                val i = idx div n
                val j = idx mod n
              in
                Array.sub (bArr, (n - 1 - j) * m + (m - 1 - i))
              end)
          in
            fromMatArr (TensorDtype.intInf, m, n, hOut)
          end
    end

  (* ---- Smith Normal Form (Kannan-Bachem / Havas-Majewski) ---- *)

  fun negateArrCol (arr : IntInf.int array, rows : int, cols : int, c : int) : unit =
    let
      fun loop r =
        if r >= rows then ()
        else
          let val idx = r * cols + c
          in Array.update (arr, idx, IntInf.~ (Array.sub (arr, idx))); loop (r + 1) end
    in
      loop 0
    end

  fun subScaledArrCol (arr : IntInf.int array, rows : int, cols : int, dstCol : int, srcCol : int, q : IntInf.int) : unit =
    if q = zZero then ()
    else
      let
        fun loop r =
          if r >= rows then ()
          else
            let
              val dIdx = r * cols + dstCol
              val sIdx = r * cols + srcCol
              val v = IntInf.- (Array.sub (arr, dIdx), IntInf.* (q, Array.sub (arr, sIdx)))
            in
              Array.update (arr, dIdx, v);
              loop (r + 1)
            end
      in
        loop 0
      end

  fun snfCore (a : Tensor.z_t, computeUV : bool)
    : {s : Tensor.z_t, u : Tensor.z_t, v : Tensor.z_t, invariantFactors : IntInf.int list} =
    let
      val () = checkIntInf ("snf", a)
      val (m, n) = checkRank2 ("snf", a)
      val sArr = toMatArr (a, m, n)
      val uArr = if computeUV then idMatArr (zOne, zZero, m) else Array.array (0, zZero)
      val vArr = if computeUV then idMatArr (zOne, zZero, n) else Array.array (0, zZero)
      val minDim = Int.min (m, n)

      fun findMinEntry k =
        let
          fun loopI (i, bestOpt) =
            if i >= m then bestOpt
            else
              let
                fun loopJ (j, bOpt) =
                  if j >= n then bOpt
                  else
                    let
                      val v = IntInf.abs (Array.sub (sArr, i * n + j))
                    in
                      if v = zZero then loopJ (j + 1, bOpt)
                      else
                        case bOpt of
                          NONE => loopJ (j + 1, SOME (i, j, v))
                        | SOME (_, _, bv) =>
                            if IntInf.< (v, bv) then loopJ (j + 1, SOME (i, j, v))
                            else loopJ (j + 1, bOpt)
                    end
              in
                loopI (i + 1, loopJ (k, bestOpt))
              end
        in
          loopI (k, NONE)
        end

      fun step (k, factorsAcc) =
        if k >= minDim then List.rev factorsAcc
        else
          let
            fun reduceK () =
              case findMinEntry k of
                NONE => NONE
              | SOME (pi, pj, _) =>
                  let
                    val () =
                      if pi <> k then
                        (swapArrRows (sArr, n, k, pi);
                         if computeUV then swapArrRows (uArr, m, k, pi) else ())
                      else ()
                    val () =
                      if pj <> k then
                        (swapArrCols (sArr, m, n, k, pj);
                         if computeUV then swapArrCols (vArr, n, n, k, pj) else ())
                      else ()
                    val () =
                      if IntInf.< (Array.sub (sArr, k * n + k), zZero) then
                        (negateArrRow (sArr, n, k);
                         if computeUV then negateArrRow (uArr, m, k) else ())
                      else ()
                    val piv = Array.sub (sArr, k * n + k)

                    (* Eliminate column k below row k *)
                    val colRem = ref false
                    fun elimCol i =
                      if i >= m then ()
                      else
                        let val x = Array.sub (sArr, i * n + k)
                        in
                          if x <> zZero then
                            let
                              val q = nearestIntDiv (x, piv)
                              val q' = if q = zZero then (if IntInf.> (x, zZero) then zOne else IntInf.~ zOne) else q
                            in
                              subScaledArrRow (sArr, n, i, k, q');
                              if computeUV then subScaledArrRow (uArr, m, i, k, q') else ();
                              if Array.sub (sArr, i * n + k) <> zZero then colRem := true else ()
                            end
                          else ();
                          elimCol (i + 1)
                        end
                    val () = elimCol (k + 1)
                  in
                    if !colRem then reduceK ()
                    else
                      let
                        (* Eliminate row k right of col k *)
                        val rowRem = ref false
                        fun elimRow j =
                          if j >= n then ()
                          else
                            let val x = Array.sub (sArr, k * n + j)
                            in
                              if x <> zZero then
                                let
                                  val q = nearestIntDiv (x, piv)
                                  val q' = if q = zZero then (if IntInf.> (x, zZero) then zOne else IntInf.~ zOne) else q
                                in
                                  subScaledArrCol (sArr, m, n, j, k, q');
                                  if computeUV then subScaledArrCol (vArr, n, n, j, k, q') else ();
                                  if Array.sub (sArr, k * n + j) <> zZero then rowRem := true else ()
                                end
                              else ();
                              elimRow (j + 1)
                            end
                        val () = elimRow (k + 1)
                      in
                        if !rowRem then reduceK ()
                        else
                          (* Check that col k is also zero (col elimination didn't get undone?
                             Wait: col k only had zeros at row k except (k,k) so col ops preserved col k = 0!).
                             Now check that piv divides every entry in S[k+1.., k+1..]. *)
                          let
                            fun findNonDiv (i, j) =
                              if i >= m then NONE
                              else if j >= n then findNonDiv (i + 1, k + 1)
                              else
                                let val x = Array.sub (sArr, i * n + j)
                                in
                                  if IntInf.mod (x, piv) <> zZero then SOME i
                                  else findNonDiv (i, j + 1)
                                end
                          in
                            case findNonDiv (k + 1, k + 1) of
                              SOME badRow =>
                                (subScaledArrRow (sArr, n, k, badRow, IntInf.~ zOne);
                                 if computeUV then subScaledArrRow (uArr, m, k, badRow, IntInf.~ zOne) else ();
                                 reduceK ())
                            | NONE => SOME piv
                          end
                      end
                  end
          in
            case reduceK () of
              NONE => List.rev factorsAcc
            | SOME d => step (k + 1, d :: factorsAcc)
          end

      val invFactors = step (0, [])
    in
      {
        s = fromMatArr (TensorDtype.intInf, m, n, sArr),
        u = if computeUV then fromMatArr (TensorDtype.intInf, m, m, uArr) else Tensor.zeros TensorDtype.intInf [0, 0],
        v = if computeUV then fromMatArr (TensorDtype.intInf, n, n, vArr) else Tensor.zeros TensorDtype.intInf [0, 0],
        invariantFactors = invFactors
      }
    end

  fun snfWithTransforms (a : Tensor.z_t)
    : {s : Tensor.z_t, u : Tensor.z_t, v : Tensor.z_t, invariantFactors : IntInf.int list} =
    snfCore (a, true)

  fun snf (a : Tensor.z_t) : {s : Tensor.z_t, invariantFactors : IntInf.int list} =
    let
      val {s, invariantFactors, ...} = snfCore (a, false)
    in
      {s = s, invariantFactors = invariantFactors}
    end

  (* ---- Integer Kernel & Lattice Saturation ---- *)

  fun intKernel (a : Tensor.z_t) : Tensor.z_t list =
    let
      val () = checkIntInf ("intKernel", a)
      val (_, n) = checkRank2 ("intKernel", a)
      val {u, rank = rk, ...} = hnfWithTransform ColHnf a
      val nulDim = n - rk
      val uVec = Tensor.toVector u
    in
      List.tabulate (nulDim, fn col =>
        Tensor.fromVector TensorDtype.intInf ([n],
          Vector.tabulate (n, fn row => Vector.sub (uVec, row * n + col))))
    end

  fun saturate (b : Tensor.z_t) : Tensor.z_t =
    let
      val () = checkIntInf ("saturate", b)
      val (_, n) = checkRank2 ("saturate", b)
      val kPerp = intKernel b
      val perpLen = List.length kPerp
    in
      if perpLen = n then
        (* Zero sublattice *)
        Tensor.zeros TensorDtype.intInf [0, n]
      else if perpLen = 0 then
        (* Full rank Z^n lattice *)
        Tensor.identity TensorDtype.intInf n
      else
        let
          val mRows = List.concat (List.map Tensor.toList kPerp)
          val mMat = Tensor.fromList TensorDtype.intInf ([perpLen, n], mRows)
          val satBasis = intKernel mMat
          val r = List.length satBasis
          val sRows = List.concat (List.map Tensor.toList satBasis)
          val sMat = Tensor.fromList TensorDtype.intInf ([r, n], sRows)
          val h = hnf RowHnf sMat
        in
          Tensor.slice (h, [Tensor.Range {start = SOME 0, stop = SOME r, step = SOME 1}, Tensor.All])
        end
    end
end
