(* Generic exact matrices over compile-time `RING` (`MatFn`) and runtime
   `RingCtx`/`EuclideanCtx`/`FieldCtx` (`MatCtx`) following Rune's global
   Magma/GAP row-vector convention: directSum, kronecker, division-free
   Pfaffian, Euclidean row HNF and ascending SNF, RREF with transform, left
   and right solves/kernels/spaces, Frobenius/PrimaryRational/Jordan canonical
   forms, and arbitrary-modulus `Z/dZ` row-Howell modular linear algebra.

   Implements: MAT_CTX *)

structure MatCtx :> MAT_CTX =
struct
  type 'a mat = 'a vector vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Internal integer helpers ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdInf (a, b)), b))

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let val (q, r2) = IntInf.quotRem (r0, r1) in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  (* ---- Generic field & ring matrix helpers ---- *)

  fun dims (oper : string, m : 'a mat) : int * int =
    let
      val r = Vector.length m
    in
      if r = 0 then (0, 0)
      else
        let
          val c = Vector.length (Vector.sub (m, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (m, i)) <> c then
              MathError.raiseError (MathError.DimensionMismatch, oper, "ragged matrix rows")
            else check (i + 1)
          val () = check 1
          val () = MathBudget.checkMatrixDim (MathBudget.default, oper, r, c)
        in
          (r, c)
        end
    end

  fun zeroMat (r : 'a RingCtx.ring_ctx) (m : int, n : int) : 'a mat =
    let
      val zRow = Vector.tabulate (n, fn _ => #zero r)
    in
      Vector.tabulate (m, fn _ => zRow)
    end

  fun idMat (r : 'a RingCtx.ring_ctx) (n : int) : 'a mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one r else #zero r))

  fun add (ctx : 'a RingCtx.ring_ctx) (a : 'a mat, b : 'a mat) : 'a mat =
    let
      val (ra, ca) = dims ("MatCtx.add", a)
      val (rb, cb) = dims ("MatCtx.add", b)
    in
      if ra <> rb orelse ca <> cb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.add", "matrix dimensions differ")
      else
        Vector.tabulate (ra, fn i =>
          let
            val rowA = Vector.sub (a, i)
            val rowB = Vector.sub (b, i)
          in
            Vector.tabulate (ca, fn j => #add ctx (Vector.sub (rowA, j), Vector.sub (rowB, j)))
          end)
    end

  fun subMat (ctx : 'a RingCtx.ring_ctx) (a : 'a mat, b : 'a mat) : 'a mat =
    let
      val (ra, ca) = dims ("MatCtx.subMat", a)
      val (rb, cb) = dims ("MatCtx.subMat", b)
    in
      if ra <> rb orelse ca <> cb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.subMat", "matrix dimensions differ")
      else
        Vector.tabulate (ra, fn i =>
          let
            val rowA = Vector.sub (a, i)
            val rowB = Vector.sub (b, i)
          in
            Vector.tabulate (ca, fn j => #sub ctx (Vector.sub (rowA, j), Vector.sub (rowB, j)))
          end)
    end

  fun mul (ctx : 'a RingCtx.ring_ctx) (a : 'a mat, b : 'a mat) : 'a mat =
    let
      val (ra, ca) = dims ("MatCtx.mul", a)
      val (rb, cb) = dims ("MatCtx.mul", b)
    in
      if ca <> rb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.mul", "incompatible matrix dimensions")
      else if ra = 0 then
        Vector.fromList []
      else if cb = 0 orelse ca = 0 then
        zeroMat ctx (ra, cb)
      else
        let
          val bCols = Vector.tabulate (cb, fn j =>
            Vector.tabulate (ca, fn l => Vector.sub (Vector.sub (b, l), j)))
        in
          Vector.tabulate (ra, fn i =>
            let val rowA = Vector.sub (a, i) in
              Vector.tabulate (cb, fn j =>
                let
                  val colB = Vector.sub (bCols, j)
                  fun dot (l, acc) =
                    if l >= ca then acc
                    else dot (l + 1, #add ctx (acc, #mul ctx (Vector.sub (rowA, l), Vector.sub (colB, l))))
                in
                  dot (0, #zero ctx)
                end)
            end)
        end
    end

  fun transpose (m : 'a mat) : 'a mat =
    let
      val (r, c) = dims ("MatCtx.transpose", m)
    in
      if r = 0 orelse c = 0 then Vector.fromList []
      else
        Vector.tabulate (c, fn j =>
          Vector.tabulate (r, fn i => Vector.sub (Vector.sub (m, i), j)))
    end

  fun directSum (ctx : 'a RingCtx.ring_ctx) (mats : 'a mat list) : 'a mat =
    case mats of
      [] => Vector.fromList []
    | _ =>
        let
          val dimList = List.map (fn m => dims ("MatCtx.directSum", m)) mats
          val totalR = List.foldl (fn ((r, _), acc) => acc + r) 0 dimList
          val totalC = List.foldl (fn ((_, c), acc) => acc + c) 0 dimList
          val () = MathBudget.checkMatrixDim (MathBudget.default, "MatCtx.directSum", totalR, totalC)
        in
          if totalR = 0 then Vector.fromList []
          else
            let
              val out = Array.tabulate (totalR, fn _ => Array.array (totalC, #zero ctx))
              fun copyBlocks ([], [], _, _) = ()
                | copyBlocks (m :: ms, (rm, cm) :: ds, rOff, cOff) =
                    let
                      fun copyR i =
                        if i >= rm then ()
                        else
                          let
                            val src = Vector.sub (m, i)
                            val dst = Array.sub (out, rOff + i)
                            fun copyC j =
                              if j >= cm then ()
                              else (Array.update (dst, cOff + j, Vector.sub (src, j)); copyC (j + 1))
                          in
                            copyC 0;
                            copyR (i + 1)
                          end
                    in
                      copyR 0;
                      copyBlocks (ms, ds, rOff + rm, cOff + cm)
                    end
                | copyBlocks _ = ()
              val () = copyBlocks (mats, dimList, 0, 0)
            in
              Vector.tabulate (totalR, fn i => Array.vector (Array.sub (out, i)))
            end
        end

  fun kronecker (ctx : 'a RingCtx.ring_ctx) (a : 'a mat, b : 'a mat) : 'a mat =
    let
      val (ra, ca) = dims ("MatCtx.kronecker", a)
      val (rb, cb) = dims ("MatCtx.kronecker", b)
      val totalR = ra * rb
      val totalC = ca * cb
      val () = MathBudget.checkMatrixDim (MathBudget.default, "MatCtx.kronecker", totalR, totalC)
    in
      if totalR = 0 then Vector.fromList []
      else if totalC = 0 then zeroMat ctx (totalR, 0)
      else
        Vector.tabulate (totalR, fn r =>
          let
            val rowA = Vector.sub (a, r div rb)
            val rowB = Vector.sub (b, r mod rb)
          in
            Vector.tabulate (totalC, fn c =>
              #mul ctx (Vector.sub (rowA, c div cb), Vector.sub (rowB, c mod cb)))
          end)
    end

  (* Division-free Mahajan-Subramanya-Vinay / Rote O(n^4) alternating closed-walk
     Pfaffian over any commutative ring (including char 2 and zero-divisors). *)
  fun pfaffian (ctx : 'a RingCtx.ring_ctx) (a : 'a mat) : 'a =
    let
      val (r, c) = dims ("MatCtx.pfaffian", a)
    in
      if r <> c then
        MathError.raiseError (MathError.Domain, "MatCtx.pfaffian", "matrix must be square and skew-symmetric")
      else
        let
          val n = r
          fun checkSkew i =
            if i >= n then ()
            else if not (#isZero ctx (Vector.sub (Vector.sub (a, i), i))) then
              MathError.raiseError (MathError.Domain, "MatCtx.pfaffian", "matrix is not skew-symmetric")
            else
              let
                fun checkJ j =
                  if j >= n then ()
                  else
                    let
                      val aij = Vector.sub (Vector.sub (a, i), j)
                      val aji = Vector.sub (Vector.sub (a, j), i)
                    in
                      if not (#equal ctx (aij, #neg ctx aji)) then
                        MathError.raiseError (MathError.Domain, "MatCtx.pfaffian", "matrix is not skew-symmetric")
                      else checkJ (j + 1)
                    end
              in
                checkJ (i + 1);
                checkSkew (i + 1)
              end
          val () = checkSkew 0
        in
          if n = 0 then #one ctx
          else if n mod 2 = 1 then #zero ctx
          else if n = 2 then Vector.sub (Vector.sub (a, 0), 1)
          else
            let
              val m = n div 2
              (* B = A * J where J has 2x2 blocks [[0, 1], [-1, 0]] *)
              val bMat = Array.tabulate (n, fn i =>
                let val rowA = Vector.sub (a, i) in
                  Array.tabulate (n, fn j =>
                    if j mod 2 = 1 then Vector.sub (rowA, j - 1)
                    else #neg ctx (Vector.sub (rowA, j + 1)))
                end)
              fun makeDP () = Array.tabulate (m, fn _ => Array.array (n, #zero ctx))
              val cur0 = makeDP ()
              val () = Array.update (Array.sub (cur0, 0), 1, #one ctx)
              fun runSteps (step, cur) =
                if step >= m - 1 then cur
                else
                  let
                    val nxt = makeDP ()
                    fun loopH h =
                      if h >= m then ()
                      else
                        let
                          val curH = Array.sub (cur, h)
                          val nxtH = Array.sub (nxt, h)
                          val closeCol = 2 * h + 1
                          val minNextV = 2 * h + 2
                          fun loopV (v, closedSum) =
                            if v >= n then closedSum
                            else
                              let val cv = Array.sub (curH, v) in
                                if #isZero ctx cv then loopV (v + 1, closedSum)
                                else
                                  let
                                    val bRow = Array.sub (bMat, v)
                                    fun contV vp =
                                      if vp >= n then ()
                                      else
                                        let val bvvp = Array.sub (bRow, vp) in
                                          if #isZero ctx bvvp then contV (vp + 1)
                                          else
                                            (Array.update (nxtH, vp,
                                               #add ctx (Array.sub (nxtH, vp), #mul ctx (cv, bvvp)));
                                             contV (vp + 1))
                                        end
                                    val () = contV minNextV
                                    val bClose = Array.sub (bRow, closeCol)
                                    val closedSum' =
                                      if #isZero ctx bClose then closedSum
                                      else #sub ctx (closedSum, #mul ctx (cv, bClose))
                                  in
                                    loopV (v + 1, closedSum')
                                  end
                              end
                          val cSum = loopV (2 * h, #zero ctx)
                          fun openNext hp =
                            if hp >= m then ()
                            else
                              let val nxtHp = Array.sub (nxt, hp) in
                                Array.update (nxtHp, 2 * hp + 1,
                                  #add ctx (Array.sub (nxtHp, 2 * hp + 1), cSum));
                                openNext (hp + 1)
                              end
                        in
                          if not (#isZero ctx cSum) then openNext (h + 1) else ();
                          loopH (h + 1)
                        end
                    val () = loopH 0
                  in
                    runSteps (step + 1, nxt)
                  end
              val finalDP = runSteps (0, cur0)
              fun sumFinal (h, acc) =
                if h >= m then acc
                else
                  let
                    val curH = Array.sub (finalDP, h)
                    val closeCol = 2 * h + 1
                    fun loopV (v, s) =
                      if v >= n then s
                      else
                        let val cv = Array.sub (curH, v) in
                          if #isZero ctx cv then loopV (v + 1, s)
                          else
                            let val bClose = Array.sub (Array.sub (bMat, v), closeCol) in
                              if #isZero ctx bClose then loopV (v + 1, s)
                              else loopV (v + 1, #sub ctx (s, #mul ctx (cv, bClose)))
                            end
                        end
                  in
                    sumFinal (h + 1, loopV (2 * h, acc))
                  end
            in
              sumFinal (0, #zero ctx)
            end
        end
    end

  (* ---- Generic Euclidean-domain row HNF and ascending SNF ---- *)

  fun hnfEuclidean (ctx : 'a RingCtx.euclidean_ctx) (a : 'a mat) : {h : 'a mat, t : 'a mat} =
    let
      val rCtx = #ring ctx
      val (m, n) = dims ("MatCtx.hnfEuclidean", a)
    in
      if m = 0 then {h = Vector.fromList [], t = Vector.fromList []}
      else if n = 0 then {h = a, t = idMat rCtx m}
      else
        let
          val w = Array.tabulate (m, fn i =>
            let val row = Vector.sub (a, i) in
              Array.tabulate (n, fn j => Vector.sub (row, j))
            end)
          val tArr = Array.tabulate (m, fn i =>
            Array.tabulate (m, fn j => if i = j then #one rCtx else #zero rCtx))
          fun swapRows (arr, i1, i2) =
            if i1 = i2 then ()
            else
              let val tmp = Array.sub (arr, i1)
              in Array.update (arr, i1, Array.sub (arr, i2)); Array.update (arr, i2, tmp) end
          fun doSwap (i1, i2) = (swapRows (w, i1, i2); swapRows (tArr, i1, i2))
          fun scaleRowArr (arr, numC, r, c) =
            let
              val rr = Array.sub (arr, r)
              fun go j = if j >= numC then () else (Array.update (rr, j, #mul rCtx (c, Array.sub (rr, j))); go (j + 1))
            in
              go 0
            end
          fun doScale (r, c) = (scaleRowArr (w, n, r, c); scaleRowArr (tArr, m, r, c))
          fun subMulRowArr (arr, numC, dst, src, q) =
            if #isZero rCtx q then ()
            else
              let
                val rd = Array.sub (arr, dst)
                val rs = Array.sub (arr, src)
                fun go j =
                  if j >= numC then ()
                  else
                    (Array.update (rd, j, #sub rCtx (Array.sub (rd, j), #mul rCtx (q, Array.sub (rs, j))));
                     go (j + 1))
              in
                go 0
              end
          fun doSubMul (dst, src, q) = (subMulRowArr (w, n, dst, src, q); subMulRowArr (tArr, m, dst, src, q))
          fun combineRowArr (arr, numC, r1, r2, u, v, negB, aC) =
            let
              val row1 = Array.sub (arr, r1)
              val row2 = Array.sub (arr, r2)
              fun go j =
                if j >= numC then ()
                else
                  let
                    val x = Array.sub (row1, j)
                    val y = Array.sub (row2, j)
                  in
                    Array.update (row1, j, #add rCtx (#mul rCtx (u, x), #mul rCtx (v, y)));
                    Array.update (row2, j, #add rCtx (#mul rCtx (negB, x), #mul rCtx (aC, y)));
                    go (j + 1)
                  end
            in
              go 0
            end
          fun doCombine (r1, r2, u, v, negB, aC) =
            (combineRowArr (w, n, r1, r2, u, v, negB, aC);
             combineRowArr (tArr, m, r1, r2, u, v, negB, aC))
          fun exactQ (x, g) =
            case #exactDiv ctx (x, g) of
              SOME q => q
            | NONE => MathError.raiseError (MathError.Domain, "MatCtx.hnfEuclidean", "exactDiv by gcd failed")
          fun unitInv u =
            case #invOpt rCtx u of
              SOME invU => invU
            | NONE => MathError.raiseError (MathError.Domain, "MatCtx.hnfEuclidean", "unitNormal unitPart not invertible")

          fun step (j, rowIdx) =
            if j >= n orelse rowIdx >= m then ()
            else
              let
                fun findNz i =
                  if i >= m then ~1
                  else if not (#isZero rCtx (Array.sub (Array.sub (w, i), j))) then i
                  else findNz (i + 1)
                val firstNz = findNz rowIdx
              in
                if firstNz < 0 then step (j + 1, rowIdx)
                else
                  let
                    val () = doSwap (rowIdx, firstNz)
                    fun elimBelow k =
                      if k >= m then ()
                      else
                        let
                          val x = Array.sub (Array.sub (w, k), j)
                        in
                          if #isZero rCtx x then elimBelow (k + 1)
                          else
                            let
                              val p = Array.sub (Array.sub (w, rowIdx), j)
                              val (q, rem) = #divRem ctx (x, p)
                            in
                              if #isZero rCtx rem then
                                (doSubMul (k, rowIdx, q); elimBelow (k + 1))
                              else
                                let
                                  val {g, u, v} = #gcdExt ctx (p, x)
                                  val aC = exactQ (p, g)
                                  val bC = exactQ (x, g)
                                in
                                  doCombine (rowIdx, k, u, v, #neg rCtx bC, aC);
                                  elimBelow (k + 1)
                                end
                            end
                        end
                    val () = elimBelow (rowIdx + 1)
                    val piv0 = Array.sub (Array.sub (w, rowIdx), j)
                    val {unitPart, ...} = #unitNormal ctx piv0
                    val () =
                      if #equal rCtx (unitPart, #one rCtx) then ()
                      else doScale (rowIdx, unitInv unitPart)
                    val piv = Array.sub (Array.sub (w, rowIdx), j)
                    fun reduceAbove i =
                      if i >= rowIdx then ()
                      else
                        let
                          val vij = Array.sub (Array.sub (w, i), j)
                        in
                          if #isZero rCtx vij then reduceAbove (i + 1)
                          else
                            let val (q, _) = #divRem ctx (vij, piv) in
                              if not (#isZero rCtx q) then doSubMul (i, rowIdx, q) else ();
                              reduceAbove (i + 1)
                            end
                        end
                    val () = reduceAbove 0
                  in
                    step (j + 1, rowIdx + 1)
                  end
              end
          val () = step (0, 0)
        in
          {h = Vector.tabulate (m, fn i => Array.vector (Array.sub (w, i))),
           t = Vector.tabulate (m, fn i => Array.vector (Array.sub (tArr, i)))}
        end
    end

  fun snfEuclidean (ctx : 'a RingCtx.euclidean_ctx) (a : 'a mat) : {u : 'a mat, v : 'a mat, d : 'a vector} =
    let
      val rCtx = #ring ctx
      val (m, n) = dims ("MatCtx.snfEuclidean", a)
      val k = Int.min (m, n)
    in
      if k = 0 then
        {u = if m = 0 then Vector.fromList [] else idMat rCtx m,
         v = if n = 0 then Vector.fromList [] else idMat rCtx n,
         d = Vector.fromList []}
      else
        let
          val w = Array.tabulate (m, fn i =>
            let val row = Vector.sub (a, i) in
              Array.tabulate (n, fn j => Vector.sub (row, j))
            end)
          val uArr = Array.tabulate (m, fn i =>
            Array.tabulate (m, fn j => if i = j then #one rCtx else #zero rCtx))
          val vArr = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => if i = j then #one rCtx else #zero rCtx))
          fun swapRows (arr, r1, r2) =
            if r1 = r2 then ()
            else
              let val tmp = Array.sub (arr, r1)
              in Array.update (arr, r1, Array.sub (arr, r2)); Array.update (arr, r2, tmp) end
          fun swapCols (arr, numR, c1, c2) =
            if c1 = c2 then ()
            else
              let
                fun go i =
                  if i >= numR then ()
                  else
                    let
                      val ri = Array.sub (arr, i)
                      val tmp = Array.sub (ri, c1)
                    in
                      Array.update (ri, c1, Array.sub (ri, c2));
                      Array.update (ri, c2, tmp);
                      go (i + 1)
                    end
              in
                go 0
              end
          fun scaleRowArr (arr, numC, r, c) =
            let
              val rr = Array.sub (arr, r)
              fun go j = if j >= numC then () else (Array.update (rr, j, #mul rCtx (c, Array.sub (rr, j))); go (j + 1))
            in
              go 0
            end
          fun addMulRowArr (arr, numC, dst, src, f) =
            if #isZero rCtx f then ()
            else
              let
                val rd = Array.sub (arr, dst)
                val rs = Array.sub (arr, src)
                fun go j =
                  if j >= numC then ()
                  else
                    (Array.update (rd, j, #add rCtx (Array.sub (rd, j), #mul rCtx (f, Array.sub (rs, j))));
                     go (j + 1))
              in
                go 0
              end
          fun addMulColArr (arr, numR, dst, src, f) =
            if #isZero rCtx f then ()
            else
              let
                fun go i =
                  if i >= numR then ()
                  else
                    let val ri = Array.sub (arr, i) in
                      Array.update (ri, dst, #add rCtx (Array.sub (ri, dst), #mul rCtx (f, Array.sub (ri, src))));
                      go (i + 1)
                    end
              in
                go 0
              end
          fun combineRowArr (arr, numC, r1, r2, bu, bv, negB, aC) =
            let
              val row1 = Array.sub (arr, r1)
              val row2 = Array.sub (arr, r2)
              fun go j =
                if j >= numC then ()
                else
                  let
                    val x = Array.sub (row1, j)
                    val y = Array.sub (row2, j)
                  in
                    Array.update (row1, j, #add rCtx (#mul rCtx (bu, x), #mul rCtx (bv, y)));
                    Array.update (row2, j, #add rCtx (#mul rCtx (negB, x), #mul rCtx (aC, y)));
                    go (j + 1)
                  end
            in
              go 0
            end
          fun combineColArr (arr, numR, c1, c2, bu, bv, negB, aC) =
            let
              fun go i =
                if i >= numR then ()
                else
                  let
                    val ri = Array.sub (arr, i)
                    val x = Array.sub (ri, c1)
                    val y = Array.sub (ri, c2)
                  in
                    Array.update (ri, c1, #add rCtx (#mul rCtx (bu, x), #mul rCtx (bv, y)));
                    Array.update (ri, c2, #add rCtx (#mul rCtx (negB, x), #mul rCtx (aC, y)));
                    go (i + 1)
                  end
            in
              go 0
            end
          fun doSwapRows (r1, r2) = (swapRows (w, r1, r2); swapRows (uArr, r1, r2))
          fun doSwapCols (c1, c2) = (swapCols (w, m, c1, c2); swapCols (vArr, n, c1, c2))
          fun doScaleRow (r, c) = (scaleRowArr (w, n, r, c); scaleRowArr (uArr, m, r, c))
          fun doAddMulRow (dst, src, f) = (addMulRowArr (w, n, dst, src, f); addMulRowArr (uArr, m, dst, src, f))
          fun doAddMulCol (dst, src, f) = (addMulColArr (w, m, dst, src, f); addMulColArr (vArr, n, dst, src, f))
          fun doCombineRows (r1, r2, bu, bv, negB, aC) =
            (combineRowArr (w, n, r1, r2, bu, bv, negB, aC);
             combineRowArr (uArr, m, r1, r2, bu, bv, negB, aC))
          fun doCombineCols (c1, c2, bu, bv, negB, aC) =
            (combineColArr (w, m, c1, c2, bu, bv, negB, aC);
             combineColArr (vArr, n, c1, c2, bu, bv, negB, aC))
          fun exactQ (x, g) =
            case #exactDiv ctx (x, g) of
              SOME q => q
            | NONE => MathError.raiseError (MathError.Domain, "MatCtx.snfEuclidean", "exactDiv by gcd failed")
          fun unitInv u =
            case #invOpt rCtx u of
              SOME invU => invU
            | NONE => MathError.raiseError (MathError.Domain, "MatCtx.snfEuclidean", "unitNormal unitPart not invertible")

          fun findPivot t =
            let
              fun scanR (i, fallback) =
                if i >= m then fallback
                else
                  let
                    val ri = Array.sub (w, i)
                    fun scanC (j, fb) =
                      if j >= n then scanR (i + 1, fb)
                      else
                        let val x = Array.sub (ri, j) in
                          if #isZero rCtx x then scanC (j + 1, fb)
                          else if Option.isSome (#invOpt rCtx x) then SOME (i, j)
                          else
                            case fb of
                              NONE => scanC (j + 1, SOME (i, j))
                            | SOME _ => scanC (j + 1, fb)
                        end
                  in
                    scanC (t, fallback)
                  end
            in
              scanR (t, NONE)
            end

          fun eliminateStep t =
            let
              fun clearCol i =
                if i >= m then false
                else
                  let
                    val p = Array.sub (Array.sub (w, t), t)
                    val x = Array.sub (Array.sub (w, i), t)
                  in
                    if #isZero rCtx x then clearCol (i + 1)
                    else
                      let val (q, rem) = #divRem ctx (x, p) in
                        if #isZero rCtx rem then
                          (doAddMulRow (i, t, #neg rCtx q); clearCol (i + 1))
                        else
                          let
                            val {g, u = bu, v = bv} = #gcdExt ctx (p, x)
                            val aC = exactQ (p, g)
                            val bC = exactQ (x, g)
                          in
                            doCombineRows (t, i, bu, bv, #neg rCtx bC, aC);
                            ignore (clearCol (i + 1));
                            true
                          end
                      end
                  end
              fun clearRow j =
                if j >= n then false
                else
                  let
                    val p = Array.sub (Array.sub (w, t), t)
                    val x = Array.sub (Array.sub (w, t), j)
                  in
                    if #isZero rCtx x then clearRow (j + 1)
                    else
                      let val (q, rem) = #divRem ctx (x, p) in
                        if #isZero rCtx rem then
                          (doAddMulCol (j, t, #neg rCtx q); clearRow (j + 1))
                        else
                          let
                            val {g, u = bu, v = bv} = #gcdExt ctx (p, x)
                            val aC = exactQ (p, g)
                            val bC = exactQ (x, g)
                          in
                            doCombineCols (t, j, bu, bv, #neg rCtx bC, aC);
                            ignore (clearRow (j + 1));
                            true
                          end
                      end
                  end
              fun loopClear () =
                let
                  val cChanged = clearCol (t + 1)
                  val rChanged = clearRow (t + 1)
                  fun hasNzCol i =
                    if i >= m then false
                    else if not (#isZero rCtx (Array.sub (Array.sub (w, i), t))) then true
                    else hasNzCol (i + 1)
                in
                  if cChanged orelse rChanged orelse hasNzCol (t + 1) then loopClear ()
                  else ()
                end
              val () = loopClear ()
              val piv0 = Array.sub (Array.sub (w, t), t)
              val {unitPart, ...} = #unitNormal ctx piv0
              val () =
                if #equal rCtx (unitPart, #one rCtx) then ()
                else doScaleRow (t, unitInv unitPart)
              val p = Array.sub (Array.sub (w, t), t)
              fun findNonDiv i =
                if i >= m then NONE
                else
                  let
                    val ri = Array.sub (w, i)
                    fun scan j =
                      if j >= n then NONE
                      else
                        let val v = Array.sub (ri, j) in
                          if #isZero rCtx v then scan (j + 1)
                          else
                            case #exactDiv ctx (v, p) of
                              SOME _ => scan (j + 1)
                            | NONE => SOME i
                        end
                  in
                    case scan (t + 1) of
                      NONE => findNonDiv (i + 1)
                    | someI => someI
                  end
            in
              case findNonDiv (t + 1) of
                NONE => ()
              | SOME i =>
                  (doAddMulRow (t, i, #one rCtx);
                   eliminateStep t)
            end

          fun loopT t =
            if t >= k then ()
            else
              case findPivot t of
                NONE => ()
              | SOME (pi, pj) =>
                  (doSwapRows (t, pi);
                   doSwapCols (t, pj);
                   eliminateStep t;
                   loopT (t + 1))
          val () = loopT 0
        in
          {u = Vector.tabulate (m, fn i => Array.vector (Array.sub (uArr, i))),
           v = Vector.tabulate (n, fn i => Array.vector (Array.sub (vArr, i))),
           d = Vector.tabulate (k, fn i => Array.sub (Array.sub (w, i), i))}
        end
    end

  fun det (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a =
    let
      val rCtx = #ring ctx
      val (r, c) = dims ("MatCtx.det", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.det", "matrix must be square")
      else if r = 0 then #one rCtx
      else if r = 1 then Vector.sub (Vector.sub (a, 0), 0)
      else
        let
          val arr = Array.tabulate (r, fn i =>
            let val row = Vector.sub (a, i) in
              Array.tabulate (r, fn j => Vector.sub (row, j))
            end)
          fun swapRows (i, j) =
            if i = j then ()
            else
              let val tmp = Array.sub (arr, i)
              in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, tmp) end
          fun step (k, acc) =
            if k >= r then acc
            else
              let
                fun findPiv i =
                  if i >= r then ~1
                  else if not (#isZero rCtx (Array.sub (Array.sub (arr, i), k))) then i
                  else findPiv (i + 1)
                val pi = findPiv k
              in
                if pi < 0 then #zero rCtx
                else
                  let
                    val acc0 = if pi <> k then (swapRows (k, pi); #neg rCtx acc) else acc
                    val rk = Array.sub (arr, k)
                    val piv = Array.sub (rk, k)
                    val acc1 = #mul rCtx (acc0, piv)
                    val invP = #inv ctx piv
                    fun elim i =
                      if i >= r then ()
                      else
                        let
                          val ri = Array.sub (arr, i)
                          val rik = Array.sub (ri, k)
                        in
                          if #isZero rCtx rik then elim (i + 1)
                          else
                            let
                              val f = #mul rCtx (rik, invP)
                              fun upd j =
                                if j >= r then ()
                                else
                                  (Array.update (ri, j,
                                     #sub rCtx (Array.sub (ri, j), #mul rCtx (f, Array.sub (rk, j))));
                                   upd (j + 1))
                            in
                              upd (k + 1);
                              elim (i + 1)
                            end
                        end
                  in
                    elim (k + 1);
                    step (k + 1, acc1)
                  end
              end
        in
          step (0, #one rCtx)
        end
    end

  fun rrefCtx (ctx : 'a RingCtx.field_ctx) (r : int, c : int, m : 'a mat) : 'a array array * int list =
    let
      val rCtx = #ring ctx
      val arr = Array.tabulate (r, fn i =>
        let val row = Vector.sub (m, i) in
          Array.tabulate (c, fn j => Vector.sub (row, j))
        end)
      fun swapRows (i, j) =
        if i = j then ()
        else
          let val tmp = Array.sub (arr, i)
          in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, tmp) end
      fun step (j, rowPiv, pivColsRev) =
        if j >= c orelse rowPiv >= r then (arr, List.rev pivColsRev)
        else
          let
            fun findPiv i =
              if i >= r then ~1
              else if not (#isZero rCtx (Array.sub (Array.sub (arr, i), j))) then i
              else findPiv (i + 1)
            val pi = findPiv rowPiv
          in
            if pi < 0 then step (j + 1, rowPiv, pivColsRev)
            else
              let
                val () = swapRows (rowPiv, pi)
                val rp = Array.sub (arr, rowPiv)
                val invP = #inv ctx (Array.sub (rp, j))
                fun scaleRow l =
                  if l >= c then ()
                  else (Array.update (rp, l, #mul rCtx (Array.sub (rp, l), invP)); scaleRow (l + 1))
                val () = scaleRow j
                fun elim i =
                  if i >= r then ()
                  else if i = rowPiv then elim (i + 1)
                  else
                    let
                      val ri = Array.sub (arr, i)
                      val f = Array.sub (ri, j)
                    in
                      if #isZero rCtx f then elim (i + 1)
                      else
                        let
                          fun upd l =
                            if l >= c then ()
                            else
                              (Array.update (ri, l,
                                 #sub rCtx (Array.sub (ri, l), #mul rCtx (f, Array.sub (rp, l))));
                               upd (l + 1))
                        in
                          upd j;
                          elim (i + 1)
                        end
                    end
              in
                elim 0;
                step (j + 1, rowPiv + 1, j :: pivColsRev)
              end
          end
    in
      step (0, 0, [])
    end

  fun rank (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : int =
    let
      val (r, c) = dims ("MatCtx.rank", a)
      val (_, pivCols) = rrefCtx ctx (r, c, a)
    in
      List.length pivCols
    end

  fun echelonForm (ctx : 'a RingCtx.field_ctx) (a : 'a mat)
      : {echelon : 'a mat, transform : 'a mat, pivots : int vector, rank : int} =
    let
      val rCtx = #ring ctx
      val (m, n) = dims ("MatCtx.echelonForm", a)
    in
      if m = 0 then
        {echelon = Vector.fromList [], transform = Vector.fromList [], pivots = Vector.fromList [], rank = 0}
      else if n = 0 then
        {echelon = a, transform = idMat rCtx m, pivots = Vector.fromList [], rank = 0}
      else
        let
          val totC = n + m
          val arr = Array.tabulate (m, fn i =>
            let val ra = Vector.sub (a, i) in
              Array.tabulate (totC, fn j =>
                if j < n then Vector.sub (ra, j)
                else if j - n = i then #one rCtx
                else #zero rCtx)
            end)
          fun swapRows (i, j) =
            if i = j then ()
            else
              let val tmp = Array.sub (arr, i)
              in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, tmp) end
          fun step (j, rowPiv, pivColsRev) =
            if j >= n orelse rowPiv >= m then List.rev pivColsRev
            else
              let
                fun findPiv i =
                  if i >= m then ~1
                  else if not (#isZero rCtx (Array.sub (Array.sub (arr, i), j))) then i
                  else findPiv (i + 1)
                val pi = findPiv rowPiv
              in
                if pi < 0 then step (j + 1, rowPiv, pivColsRev)
                else
                  let
                    val () = swapRows (rowPiv, pi)
                    val rp = Array.sub (arr, rowPiv)
                    val invP = #inv ctx (Array.sub (rp, j))
                    fun scaleRow l =
                      if l >= totC then ()
                      else (Array.update (rp, l, #mul rCtx (Array.sub (rp, l), invP)); scaleRow (l + 1))
                    val () = scaleRow j
                    fun elim i =
                      if i >= m then ()
                      else if i = rowPiv then elim (i + 1)
                      else
                        let
                          val ri = Array.sub (arr, i)
                          val f = Array.sub (ri, j)
                        in
                          if #isZero rCtx f then elim (i + 1)
                          else
                            let
                              fun upd l =
                                if l >= totC then ()
                                else
                                  (Array.update (ri, l,
                                     #sub rCtx (Array.sub (ri, l), #mul rCtx (f, Array.sub (rp, l))));
                                   upd (l + 1))
                            in
                              upd j;
                              elim (i + 1)
                            end
                        end
                  in
                    elim 0;
                    step (j + 1, rowPiv + 1, j :: pivColsRev)
                  end
              end
          val pivVec = Vector.fromList (step (0, 0, []))
          val echMat = Vector.tabulate (m, fn i =>
            let val ri = Array.sub (arr, i) in
              Vector.tabulate (n, fn j => Array.sub (ri, j))
            end)
          val trMat = Vector.tabulate (m, fn i =>
            let val ri = Array.sub (arr, i) in
              Vector.tabulate (m, fn j => Array.sub (ri, n + j))
            end)
        in
          {echelon = echMat, transform = trMat, pivots = pivVec, rank = Vector.length pivVec}
        end
    end

  fun solveRightOpt (ctx : 'a RingCtx.field_ctx) (a : 'a mat, b : 'a mat) : 'a mat option =
    let
      val rCtx = #ring ctx
      val (ra, ca) = dims ("MatCtx.solveRightOpt", a)
      val (rb, cb) = dims ("MatCtx.solveRightOpt", b)
    in
      if ra <> ca then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveRightOpt", "matrix a must be square")
      else if ra <> rb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveRightOpt", "row counts differ")
      else if ra = 0 then
        SOME (Vector.fromList [])
      else
        let
          val n = ra
          val arr = Array.tabulate (n, fn i =>
            let
              val rowA = Vector.sub (a, i)
              val rowB = Vector.sub (b, i)
            in
              Array.tabulate (n + cb, fn j =>
                if j < n then Vector.sub (rowA, j) else Vector.sub (rowB, j - n))
            end)
          fun swapRows (i, j) =
            if i = j then ()
            else
              let val tmp = Array.sub (arr, i)
              in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, tmp) end
          fun elim p =
            if p >= n then true
            else
              let
                fun findPiv i =
                  if i >= n then ~1
                  else if not (#isZero rCtx (Array.sub (Array.sub (arr, i), p))) then i
                  else findPiv (i + 1)
                val pi = findPiv p
              in
                if pi < 0 then false
                else
                  let
                    val () = swapRows (p, pi)
                    val rp = Array.sub (arr, p)
                    val invP = #inv ctx (Array.sub (rp, p))
                    fun scaleRow j =
                      if j >= n + cb then ()
                      else (Array.update (rp, j, #mul rCtx (Array.sub (rp, j), invP)); scaleRow (j + 1))
                    val () = scaleRow p
                    fun updRow i =
                      if i >= n then ()
                      else if i = p then updRow (i + 1)
                      else
                        let
                          val ri = Array.sub (arr, i)
                          val f = Array.sub (ri, p)
                        in
                          if #isZero rCtx f then updRow (i + 1)
                          else
                            let
                              fun updCol j =
                                if j >= n + cb then ()
                                else
                                  (Array.update (ri, j,
                                     #sub rCtx (Array.sub (ri, j), #mul rCtx (f, Array.sub (rp, j))));
                                   updCol (j + 1))
                            in
                              updCol p;
                              updRow (i + 1)
                            end
                        end
                  in
                    updRow 0;
                    elim (p + 1)
                  end
              end
        in
          if elim 0 then
            SOME (Vector.tabulate (n, fn i =>
              let val ri = Array.sub (arr, i) in
                Vector.tabulate (cb, fn j => Array.sub (ri, n + j))
              end))
          else NONE
        end
    end

  fun solveOpt (ctx : 'a RingCtx.field_ctx) (a : 'a mat, b : 'a mat) : 'a mat option =
    let
      val (ra, ca) = dims ("MatCtx.solveOpt", a)
      val (rb, cb) = dims ("MatCtx.solveOpt", b)
    in
      if ra <> ca then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveOpt", "matrix a must be square")
      else if ra = 0 then
        if cb <> 0 then
          MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveOpt", "column count of b differs from size of a")
        else SOME (zeroMat (#ring ctx) (rb, 0))
      else if rb = 0 then
        if #isZero (#ring ctx) (det ctx a) then NONE else SOME (Vector.fromList [])
      else if cb <> ra then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveOpt", "column count of b differs from size of a")
      else
        Option.map transpose (solveRightOpt ctx (transpose a, transpose b))
    end

  fun invOpt (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a mat option =
    let
      val (r, c) = dims ("MatCtx.invOpt", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.invOpt", "matrix must be square")
      else
        solveRightOpt ctx (a, idMat (#ring ctx) r)
    end

  fun inverseImageRight (ctx : 'a RingCtx.field_ctx) (a : 'a mat, b : 'a mat) : 'a mat option =
    let
      val rCtx = #ring ctx
      val (m, na) = dims ("MatCtx.inverseImage", a)
      val (mb, nb) = dims ("MatCtx.inverseImage", b)
    in
      if m <> mb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.inverseImage", "row counts differ")
      else if m = 0 then
        SOME (zeroMat rCtx (na, nb))
      else
        let
          val aug = Vector.tabulate (m, fn i =>
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
            in
              Vector.tabulate (na + nb, fn j =>
                if j < na then Vector.sub (ra, j) else Vector.sub (rb, j - na))
            end)
          val (refArr, pivCols) = rrefCtx ctx (m, na + nb, aug)
          val hasInconsistent = List.exists (fn p => p >= na) pivCols
        in
          if hasInconsistent then NONE
          else
            let
              val out = Array.tabulate (na, fn _ => Array.array (nb, #zero rCtx))
              fun fillPiv ([], _) = ()
                | fillPiv (p :: ps, rowIdx) =
                    let
                      val src = Array.sub (refArr, rowIdx)
                      val dst = Array.sub (out, p)
                      fun copyJ j =
                        if j >= nb then ()
                        else (Array.update (dst, j, Array.sub (src, na + j)); copyJ (j + 1))
                    in
                      copyJ 0;
                      fillPiv (ps, rowIdx + 1)
                    end
              val () = fillPiv (pivCols, 0)
            in
              SOME (Vector.tabulate (na, fn i => Array.vector (Array.sub (out, i))))
            end
        end
    end

  fun inverseImage (ctx : 'a RingCtx.field_ctx) (a : 'a mat, b : 'a mat) : 'a mat option =
    let
      val rCtx = #ring ctx
      val (m, na) = dims ("MatCtx.inverseImage", a)
      val (kb, nb) = dims ("MatCtx.inverseImage", b)
    in
      if kb = 0 then
        SOME (Vector.fromList [])
      else if na <> nb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.inverseImage", "column counts differ")
      else if na = 0 then
        SOME (zeroMat rCtx (kb, m))
      else
        Option.map transpose (inverseImageRight ctx (transpose a, transpose b))
    end

  fun fromCols (r : int, cols : 'a vector vector) : 'a mat =
    Vector.tabulate (r, fn i =>
      Vector.tabulate (Vector.length cols, fn j => Vector.sub (Vector.sub (cols, j), i)))

  fun rightKer (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a mat =
    let
      val rCtx = #ring ctx
      val (r, n) = dims ("MatCtx.rightKer", a)
    in
      if n = 0 then Vector.fromList []
      else if r = 0 then idMat rCtx n
      else
        let
          val (refArr, pivCols) = rrefCtx ctx (r, n, a)
          val isPiv = Array.array (n, false)
          val () = List.app (fn p => Array.update (isPiv, p, true)) pivCols
          val pivVec = Vector.fromList pivCols
          val rk = Vector.length pivVec
          fun collectFree (j, acc) =
            if j >= n then List.rev acc
            else if Array.sub (isPiv, j) then collectFree (j + 1, acc)
            else collectFree (j + 1, j :: acc)
          val freeVec = Vector.fromList (collectFree (0, []))
          val basisCols = Vector.tabulate (Vector.length freeVec, fn cIdx =>
            let
              val fCol = Vector.sub (freeVec, cIdx)
              val colArr = Array.array (n, #zero rCtx)
              val () = Array.update (colArr, fCol, #one rCtx)
              fun fillPiv k =
                if k >= rk then ()
                else
                  let
                    val pCol = Vector.sub (pivVec, k)
                    val v = #neg rCtx (Array.sub (Array.sub (refArr, k), fCol))
                  in
                    Array.update (colArr, pCol, v);
                    fillPiv (k + 1)
                  end
              val () = fillPiv 0
            in
              Array.vector colArr
            end)
        in
          fromCols (n, basisCols)
        end
    end

  fun ker (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a mat =
    let
      val rCtx = #ring ctx
      val (m, n) = dims ("MatCtx.ker", a)
    in
      if m = 0 then Vector.fromList []
      else if n = 0 then idMat rCtx m
      else transpose (rightKer ctx (transpose a))
    end

  fun colSpace (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a mat =
    let
      val (m, n) = dims ("MatCtx.colSpace", a)
    in
      if m = 0 then Vector.fromList []
      else
        let
          val (_, pivCols) = rrefCtx ctx (m, n, a)
          val colsOut = Vector.fromList (List.map (fn j =>
            Vector.tabulate (m, fn i => Vector.sub (Vector.sub (a, i), j))) pivCols)
        in
          fromCols (m, colsOut)
        end
    end

  fun image (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a mat =
    let
      val (m, n) = dims ("MatCtx.image", a)
    in
      if m = 0 orelse n = 0 then Vector.fromList []
      else
        let
          val (refArr, pivCols) = rrefCtx ctx (m, n, a)
          val rk = List.length pivCols
        in
          if rk = 0 then Vector.fromList []
          else Vector.tabulate (rk, fn i => Array.vector (Array.sub (refArr, i)))
        end
    end

  fun intersect (ctx : 'a RingCtx.field_ctx) (a : 'a mat, b : 'a mat) : 'a mat =
    let
      val (ma, na) = dims ("MatCtx.intersect", a)
      val (mb, nb) = dims ("MatCtx.intersect", b)
    in
      if ma = 0 orelse mb = 0 then Vector.fromList []
      else if na <> nb then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.intersect", "column counts differ")
      else if na = 0 then
        Vector.fromList []
      else
        let
          val combined = Vector.concat [a, b]
          val kMat = ker ctx combined
          val kr = Vector.length kMat
        in
          if kr = 0 then Vector.fromList []
          else
            let
              val kLeft = Vector.tabulate (kr, fn i =>
                let val rk = Vector.sub (kMat, i) in
                  Vector.tabulate (ma, fn j => Vector.sub (rk, j))
                end)
            in
              image ctx (mul (#ring ctx) (kLeft, a))
            end
        end
    end

  fun supplement (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a mat =
    let
      val rCtx = #ring ctx
      val (m, n) = dims ("MatCtx.supplement", a)
    in
      if m = 0 then Vector.fromList []
      else
        let
          val (_, pivCols) = rrefCtx ctx (m, n, a)
        in
          if List.length pivCols < m then
            MathError.raiseError (MathError.Singular, "MatCtx.supplement", "rows are not linearly independent")
          else
            let
              val inPiv = Array.array (n, false)
              val () = List.app (fn c => Array.update (inPiv, c, true)) pivCols
              fun collect (j, acc) =
                if j >= n then List.rev acc
                else if Array.sub (inPiv, j) then collect (j + 1, acc)
                else collect (j + 1, j :: acc)
              val compIdx = collect (0, [])
              val compRows = Vector.fromList (List.map (fn cIdx =>
                Vector.tabulate (n, fn j => if j = cIdx then #one rCtx else #zero rCtx)) compIdx)
            in
              Vector.concat [a, compRows]
            end
        end
    end

  fun hessenbergArr (ctx : 'a RingCtx.field_ctx) (n : int, a : 'a mat) : 'a array array =
    let
      val rCtx = #ring ctx
      val h = Array.tabulate (n, fn i =>
        let val row = Vector.sub (a, i) in
          Array.tabulate (n, fn j => Vector.sub (row, j))
        end)
      fun swapRowsCols (i, j) =
        if i = j then ()
        else
          let
            val tmp = Array.sub (h, i)
            val () = Array.update (h, i, Array.sub (h, j))
            val () = Array.update (h, j, tmp)
            fun swapC r =
              if r >= n then ()
              else
                let
                  val rr = Array.sub (h, r)
                  val v = Array.sub (rr, i)
                in
                  Array.update (rr, i, Array.sub (rr, j));
                  Array.update (rr, j, v);
                  swapC (r + 1)
                end
          in
            swapC 0
          end
      fun loopK k =
        if k >= n - 2 then ()
        else
          let
            fun findNz i =
              if i >= n then ~1
              else if not (#isZero rCtx (Array.sub (Array.sub (h, i), k))) then i
              else findNz (i + 1)
            val pivRow = findNz (k + 1)
          in
            if pivRow < 0 then loopK (k + 1)
            else
              let
                val () = swapRowsCols (k + 1, pivRow)
                val piv = Array.sub (Array.sub (h, k + 1), k)
                val invP = #inv ctx piv
                val rKp1 = Array.sub (h, k + 1)
                fun elimI i =
                  if i >= n then ()
                  else
                    let
                      val ri = Array.sub (h, i)
                      val mik = Array.sub (ri, k)
                    in
                      if #isZero rCtx mik then elimI (i + 1)
                      else
                        let
                          val f = #mul rCtx (mik, invP)
                          fun subRow j =
                            if j >= n then ()
                            else
                              (Array.update (ri, j,
                                 #sub rCtx (Array.sub (ri, j), #mul rCtx (f, Array.sub (rKp1, j))));
                               subRow (j + 1))
                          val () = Array.update (ri, k, #zero rCtx)
                          val () = subRow (k + 1)
                          fun addCol r =
                            if r >= n then ()
                            else
                              let val rr = Array.sub (h, r) in
                                Array.update (rr, k + 1,
                                  #add rCtx (Array.sub (rr, k + 1), #mul rCtx (f, Array.sub (rr, i))));
                                addCol (r + 1)
                              end
                        in
                          addCol 0;
                          elimI (i + 1)
                        end
                    end
              in
                elimI (k + 2);
                loopK (k + 1)
              end
          end
      val () = loopK 0
    in
      h
    end

  fun charPoly (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a PolyCtx.poly =
    let
      val rCtx = #ring ctx
      val (r, c) = dims ("MatCtx.charPoly", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.charPoly", "matrix must be square")
      else if r = 0 then Vector.fromList [#one rCtx]
      else if r = 1 then Vector.fromList [#neg rCtx (Vector.sub (Vector.sub (a, 0), 0)), #one rCtx]
      else
        let
          val n = r
          val h = hessenbergArr ctx (n, a)
          val polys = Array.array (n + 1, Array.fromList [])
          val () = Array.update (polys, 0, Array.fromList [#one rCtx])
          fun build k =
            if k > n then ()
            else
              let
                val m = k - 1
                val pk = Array.array (k + 1, #zero rCtx)
                val pPrev = Array.sub (polys, m)
                val hmm = Array.sub (Array.sub (h, m), m)
                fun mulTerm j =
                  if j > m then ()
                  else
                    let val cj = Array.sub (pPrev, j) in
                      Array.update (pk, j + 1, #add rCtx (Array.sub (pk, j + 1), cj));
                      Array.update (pk, j, #sub rCtx (Array.sub (pk, j), #mul rCtx (hmm, cj)));
                      mulTerm (j + 1)
                    end
                val () = mulTerm 0
                fun subLoops (i, subProd) =
                  if i < 0 then ()
                  else
                    let
                      val newProd = #mul rCtx (subProd, Array.sub (Array.sub (h, i + 1), i))
                      val him = Array.sub (Array.sub (h, i), m)
                      val coeff = #mul rCtx (him, newProd)
                      val pi = Array.sub (polys, i)
                      fun subPoly j =
                        if j > i then ()
                        else
                          (Array.update (pk, j,
                             #sub rCtx (Array.sub (pk, j), #mul rCtx (coeff, Array.sub (pi, j))));
                           subPoly (j + 1))
                    in
                      if not (#isZero rCtx coeff) then subPoly 0 else ();
                      subLoops (i - 1, newProd)
                    end
                val () = subLoops (m - 1, #one rCtx)
              in
                Array.update (polys, k, pk);
                build (k + 1)
              end
          val () = build 1
        in
          PolyCtx.normalize rCtx (Array.vector (Array.sub (polys, n)))
        end
    end

  fun matVecCtx (rCtx : 'a RingCtx.ring_ctx) (n : int, a : 'a mat, v : 'a vector) : 'a vector =
    Vector.tabulate (n, fn i =>
      let
        val row = Vector.sub (a, i)
        fun dot (j, acc) =
          if j >= n then acc
          else dot (j + 1, #add rCtx (acc, #mul rCtx (Vector.sub (row, j), Vector.sub (v, j))))
      in
        dot (0, #zero rCtx)
      end)

  fun evalPolyMatVecCtx (rCtx : 'a RingCtx.ring_ctx) (n : int, p : 'a PolyCtx.poly, a : 'a mat, v : 'a vector) : 'a vector =
    let
      val d = PolyCtx.degree p
    in
      if d < 0 then Vector.tabulate (n, fn _ => #zero rCtx)
      else
        let
          val init = Vector.map (fn x => #mul rCtx (Vector.sub (p, d), x)) v
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val aAcc = matVecCtx rCtx (n, a, acc)
                val ck = Vector.sub (p, k)
              in
                horner (k - 1, Vector.tabulate (n, fn i =>
                  #add rCtx (Vector.sub (aAcc, i), #mul rCtx (ck, Vector.sub (v, i)))))
              end
        in
          horner (d - 1, init)
        end
    end

  fun minPolyOfVecCtx (ctx : 'a RingCtx.field_ctx) (n : int, a : 'a mat, w0 : 'a vector) : 'a PolyCtx.poly =
    let
      val rCtx = #ring ctx
      fun loop (k, curV, basis : (int * 'a vector * 'a vector) list) =
        let
          val vArr = Array.tabulate (n, fn i => Vector.sub (curV, i))
          val cArr = Array.tabulate (k + 1, fn i => if i = k then #one rCtx else #zero rCtx)
          fun reduce [] = ()
            | reduce ((pivCol, bVec, bComb) :: rest) =
                let val f = Array.sub (vArr, pivCol) in
                  if #isZero rCtx f then reduce rest
                  else
                    let
                      fun updV i =
                        if i >= n then ()
                        else (Array.update (vArr, i, #sub rCtx (Array.sub (vArr, i), #mul rCtx (f, Vector.sub (bVec, i))));
                              updV (i + 1))
                      fun updC i =
                        if i >= Vector.length bComb then ()
                        else (Array.update (cArr, i, #sub rCtx (Array.sub (cArr, i), #mul rCtx (f, Vector.sub (bComb, i))));
                              updC (i + 1))
                    in
                      updV 0;
                      updC 0;
                      reduce rest
                    end
                end
          val () = reduce basis
          fun findPiv i =
            if i >= n then ~1
            else if not (#isZero rCtx (Array.sub (vArr, i))) then i
            else findPiv (i + 1)
          val piv = findPiv 0
        in
          if piv < 0 then PolyCtx.normalize rCtx (Array.vector cArr)
          else
            let
              val invP = #inv ctx (Array.sub (vArr, piv))
              val normV = Vector.tabulate (n, fn i => #mul rCtx (Array.sub (vArr, i), invP))
              val normC = Vector.tabulate (k + 1, fn i => #mul rCtx (Array.sub (cArr, i), invP))
            in
              loop (k + 1, matVecCtx rCtx (n, a, curV), basis @ [(piv, normV, normC)])
            end
        end
    in
      loop (0, w0, [])
    end

  fun minPoly (ctx : 'a RingCtx.field_ctx) (a : 'a mat) : 'a PolyCtx.poly =
    let
      val rCtx = #ring ctx
      val (r, c) = dims ("MatCtx.minPoly", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.minPoly", "matrix must be square")
      else if r = 0 then Vector.fromList [#one rCtx]
      else
        let
          val n = r
          fun step (i, curM) =
            if i >= n orelse PolyCtx.degree curM >= n then curM
            else
              let
                val ei = Vector.tabulate (n, fn j => if j = i then #one rCtx else #zero rCtx)
                val w = evalPolyMatVecCtx rCtx (n, curM, a, ei)
              in
                if Vector.all (#isZero rCtx) w then step (i + 1, curM)
                else step (i + 1, PolyCtx.mul rCtx (curM, minPolyOfVecCtx ctx (n, a, w)))
              end
        in
          step (0, Vector.fromList [#one rCtx])
        end
    end

  fun makeMonicCtx (ctx : 'a RingCtx.field_ctx) (p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val rCtx = #ring ctx
      val p0 = PolyCtx.normalize rCtx p
      val d = PolyCtx.degree p0
    in
      if d < 0 then p0
      else
        let val invL = #inv ctx (Vector.sub (p0, d)) in
          Vector.map (fn c => #mul rCtx (c, invL)) p0
        end
    end

  fun coprimeLcmSplitCtx (ctx : 'a RingCtx.field_ctx) (m1 : 'a PolyCtx.poly, m2 : 'a PolyCtx.poly)
      : 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val rCtx = #ring ctx
      val g = PolyCtx.gcd ctx (m1, m2)
      val x = #1 (PolyCtx.divRem ctx (m2, g))
      fun strip (a, prev) =
        if PolyCtx.degree prev = 0 then a
        else
          let val t = PolyCtx.gcd ctx (a, prev) in
            if PolyCtx.degree t = 0 then a
            else strip (#1 (PolyCtx.divRem ctx (a, t)), prev)
          end
      val f1 = makeMonicCtx ctx (strip (m1, x))
      val l = makeMonicCtx ctx (PolyCtx.mul rCtx (m1, x))
      val f2 = makeMonicCtx ctx (#1 (PolyCtx.divRem ctx (l, f1)))
    in
      (f1, f2)
    end

  fun rowVecMatCtx (rCtx : 'a RingCtx.ring_ctx) (n : int, v : 'a vector, a : 'a mat) : 'a vector =
    Vector.tabulate (n, fn j =>
      let
        fun dot (i, acc) =
          if i >= n then acc
          else dot (i + 1, #add rCtx (acc, #mul rCtx (Vector.sub (v, i), Vector.sub (Vector.sub (a, i), j))))
      in
        dot (0, #zero rCtx)
      end)

  fun evalPolyRowVecCtx (rCtx : 'a RingCtx.ring_ctx) (n : int, p : 'a PolyCtx.poly, a : 'a mat, v : 'a vector) : 'a vector =
    let
      val d = PolyCtx.degree p
    in
      if d < 0 then Vector.tabulate (n, fn _ => #zero rCtx)
      else
        let
          val init = Vector.map (fn x => #mul rCtx (Vector.sub (p, d), x)) v
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val accA = rowVecMatCtx rCtx (n, acc, a)
                val ck = Vector.sub (p, k)
              in
                horner (k - 1, Vector.tabulate (n, fn i =>
                  #add rCtx (Vector.sub (accA, i), #mul rCtx (ck, Vector.sub (v, i)))))
              end
        in
          horner (d - 1, init)
        end
    end

  fun minPolyOfRowVecCtx (ctx : 'a RingCtx.field_ctx) (n : int, a : 'a mat, w0 : 'a vector) : 'a PolyCtx.poly =
    let
      val rCtx = #ring ctx
      fun loop (k, curV, basis : (int * 'a vector * 'a vector) list) =
        let
          val vArr = Array.tabulate (n, fn i => Vector.sub (curV, i))
          val cArr = Array.tabulate (k + 1, fn i => if i = k then #one rCtx else #zero rCtx)
          fun reduce [] = ()
            | reduce ((pivCol, bVec, bComb) :: rest) =
                let val f = Array.sub (vArr, pivCol) in
                  if #isZero rCtx f then reduce rest
                  else
                    let
                      fun updV i =
                        if i >= n then ()
                        else (Array.update (vArr, i, #sub rCtx (Array.sub (vArr, i), #mul rCtx (f, Vector.sub (bVec, i))));
                              updV (i + 1))
                      fun updC i =
                        if i >= Vector.length bComb then ()
                        else (Array.update (cArr, i, #sub rCtx (Array.sub (cArr, i), #mul rCtx (f, Vector.sub (bComb, i))));
                              updC (i + 1))
                    in
                      updV 0;
                      updC 0;
                      reduce rest
                    end
                end
          val () = reduce basis
          fun findPiv i =
            if i >= n then ~1
            else if not (#isZero rCtx (Array.sub (vArr, i))) then i
            else findPiv (i + 1)
          val piv = findPiv 0
        in
          if piv < 0 then PolyCtx.normalize rCtx (Array.vector cArr)
          else
            let
              val invP = #inv ctx (Array.sub (vArr, piv))
              val normV = Vector.tabulate (n, fn i => #mul rCtx (Array.sub (vArr, i), invP))
              val normC = Vector.tabulate (k + 1, fn i => #mul rCtx (Array.sub (cArr, i), invP))
            in
              loop (k + 1, rowVecMatCtx rCtx (n, curV, a), basis @ [(piv, normV, normC)])
            end
        end
    in
      loop (0, w0, [])
    end

  fun rowCompanionCtx (rCtx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly) : 'a mat =
    let
      val d = PolyCtx.degree p
    in
      if d <= 0 then Vector.fromList []
      else
        Vector.tabulate (d, fn i =>
          Vector.tabulate (d, fn j =>
            if i = d - 1 then #neg rCtx (Vector.sub (p, j))
            else if j = i + 1 then #one rCtx
            else #zero rCtx))
    end

  fun diagBlockCatCtx (rCtx : 'a RingCtx.ring_ctx) (a : 'a mat, b : 'a mat) : 'a mat =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val n = na + nb
    in
      Vector.tabulate (n, fn i =>
        if i < na then
          let val ra = Vector.sub (a, i) in
            Vector.tabulate (n, fn j => if j < na then Vector.sub (ra, j) else #zero rCtx)
          end
        else
          let val rb = Vector.sub (b, i - na) in
            Vector.tabulate (n, fn j => if j < na then #zero rCtx else Vector.sub (rb, j - na))
          end)
    end

  fun frobenius (ctx : 'a RingCtx.field_ctx) (a : 'a mat)
      : {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list} =
    let
      val rCtx = #ring ctx
      val (r, c) = dims ("MatCtx.frobenius", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.frobenius", "matrix must be square")
      else
        let
          fun solveRec (n : int, mat : 'a mat) : {form : 'a mat, basis : 'a mat, invariantFactors : 'a PolyCtx.poly list} =
            if n = 0 then
              {form = Vector.fromList [], basis = Vector.fromList [], invariantFactors = []}
            else
              let
                val e0 = Vector.tabulate (n, fn j => if j = 0 then #one rCtx else #zero rCtx)
                val m0 = minPolyOfRowVecCtx ctx (n, mat, e0)
                fun findMaxVec (i, vCur, mCur) =
                  if i >= n orelse PolyCtx.degree mCur >= n then (vCur, mCur)
                  else
                    let
                      val ei = Vector.tabulate (n, fn j => if j = i then #one rCtx else #zero rCtx)
                      val w = evalPolyRowVecCtx rCtx (n, mCur, mat, ei)
                    in
                      if Vector.all (#isZero rCtx) w then findMaxVec (i + 1, vCur, mCur)
                      else
                        let
                          val mi = minPolyOfRowVecCtx ctx (n, mat, ei)
                          val (f1, f2) = coprimeLcmSplitCtx ctx (mCur, mi)
                          val q1 = #1 (PolyCtx.divRem ctx (mCur, f1))
                          val q2 = #1 (PolyCtx.divRem ctx (mi, f2))
                          val u1 = evalPolyRowVecCtx rCtx (n, q1, mat, vCur)
                          val u2 = evalPolyRowVecCtx rCtx (n, q2, mat, ei)
                          val vNext = Vector.tabulate (n, fn k =>
                            #add rCtx (Vector.sub (u1, k), Vector.sub (u2, k)))
                        in
                          findMaxVec (i + 1, vNext, PolyCtx.mul rCtx (f1, f2))
                        end
                    end
                val (vMax, mPoly) = findMaxVec (1, e0, m0)
                val d = PolyCtx.degree mPoly
                fun buildKrylov (k, cur, acc) =
                  if k >= d then Vector.fromList (List.rev acc)
                  else buildKrylov (k + 1, rowVecMatCtx rCtx (n, cur, mat), cur :: acc)
                val kRows = buildKrylov (0, vMax, [])
                val compM = rowCompanionCtx rCtx mPoly
              in
                if d = n then
                  {form = compM, basis = kRows, invariantFactors = [mPoly]}
                else
                  let
                    val extMat = supplement ctx kRows
                    val invExt =
                      case invOpt ctx extMat of
                        SOME im => im
                      | NONE => MathError.raiseError (MathError.Singular, "MatCtx.frobenius", "supplement inversion failed")
                    val pi0 = Vector.tabulate (n, fn i => Vector.sub (Vector.sub (invExt, i), d - 1))
                    fun buildS (k, curCol, acc) =
                      if k >= d then fromCols (n, Vector.fromList (List.rev acc))
                      else buildS (k + 1, matVecCtx rCtx (n, mat, curCol), curCol :: acc)
                    val sMat = buildS (0, pi0, [])
                    val bW = ker ctx sMat
                    val aW =
                      case inverseImage ctx (bW, mul rCtx (bW, mat)) of
                        SOME res => res
                      | NONE => MathError.raiseError (MathError.Singular, "MatCtx.frobenius", "invariant subspace restriction failed")
                    val {form = fW, basis = pW, invariantFactors = invW} = solveRec (n - d, aW)
                    val fullBasis = Vector.concat [kRows, mul rCtx (pW, bW)]
                  in
                    {form = diagBlockCatCtx rCtx (compM, fW),
                     basis = fullBasis,
                     invariantFactors = mPoly :: invW}
                  end
              end
        in
          solveRec (r, a)
        end
    end

  fun polyPowCtx (rCtx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, e : int) : 'a PolyCtx.poly =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else if k mod 2 = 1 then go (PolyCtx.mul rCtx (base, base), k div 2, PolyCtx.mul rCtx (acc, base))
        else go (PolyCtx.mul rCtx (base, base), k div 2, acc)
    in
      go (p, e, Vector.fromList [#one rCtx])
    end

  fun polyEqualCtx (rCtx : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, q : 'a PolyCtx.poly) : bool =
    let
      val p0 = PolyCtx.normalize rCtx p
      val q0 = PolyCtx.normalize rCtx q
      val np = Vector.length p0
    in
      if np <> Vector.length q0 then false
      else
        let
          fun go i =
            if i >= np then true
            else if #equal rCtx (Vector.sub (p0, i), Vector.sub (q0, i)) then go (i + 1)
            else false
        in
          go 0
        end
    end

  fun normalizeFactorsCtx (ctx : 'a RingCtx.field_ctx) (facs : ('a PolyCtx.poly * int) list)
      : ('a PolyCtx.poly * int) list =
    let
      val rCtx = #ring ctx
      fun mergeOne ((p, e), acc) =
        let val pm = makeMonicCtx ctx p in
          if PolyCtx.degree pm <= 0 orelse e <= 0 then acc
          else
            let
              fun ins [] = [(pm, e)]
                | ins ((q, eq) :: rest) =
                    if polyEqualCtx rCtx (pm, q) then (q, eq + e) :: rest
                    else (q, eq) :: ins rest
            in
              ins acc
            end
        end
    in
      List.foldl mergeOne [] facs
    end

  fun primaryRationalForm
      (ctx : 'a RingCtx.field_ctx)
      (factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      (a : 'a mat)
      : {form : 'a mat, basis : 'a mat, elementaryDivisors : ('a PolyCtx.poly * int) list} =
    let
      val rCtx = #ring ctx
      val (r, c) = dims ("MatCtx.primaryRationalForm", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.primaryRationalForm", "matrix must be square")
      else if r = 0 then
        {form = Vector.fromList [], basis = Vector.fromList [], elementaryDivisors = []}
      else
        let
          val {basis = fBasis, invariantFactors, ...} = frobenius ctx a
          fun splitInvariantFactor (f : 'a PolyCtx.poly) : 'a mat * 'a mat list * ('a PolyCtx.poly * int) list =
            let
              val d = PolyCtx.degree f
              val cf = rowCompanionCtx rCtx f
              val facs = normalizeFactorsCtx ctx (factorPoly f)
              fun buildForFactor (pMonic, e) =
                let
                  val q = polyPowCtx rCtx (pMonic, e)
                  val dq = PolyCtx.degree q
                  val g = #1 (PolyCtx.divRem ctx (f, q))
                  val gl = Vector.length g
                  val w0 = Vector.tabulate (d, fn j => if j < gl then Vector.sub (g, j) else #zero rCtx)
                  fun buildRows (k, cur, acc) =
                    if k >= dq then List.rev acc
                    else buildRows (k + 1, rowVecMatCtx rCtx (d, cur, cf), cur :: acc)
                in
                  (buildRows (0, w0, []), rowCompanionCtx rCtx q, (pMonic, e))
                end
              val pieces = List.map buildForFactor facs
              val pMat = Vector.fromList (List.concat (List.map #1 pieces))
              val cBlocks = List.map #2 pieces
              val eds = List.map #3 pieces
            in
              (pMat, cBlocks, eds)
            end
          val splitAll = List.map splitInvariantFactor invariantFactors
          val pAll = directSum rCtx (List.map #1 splitAll)
          val formAll = directSum rCtx (List.concat (List.map #2 splitAll))
          val edsAll = List.concat (List.map #3 splitAll)
        in
          {form = formAll, basis = mul rCtx (pAll, fBasis), elementaryDivisors = edsAll}
        end
    end

  fun jordanBlockCtx (rCtx : 'a RingCtx.ring_ctx) (lambda : 'a, e : int) : 'a mat =
    Vector.tabulate (e, fn i =>
      Vector.tabulate (e, fn j =>
        if i = j then lambda
        else if j = i + 1 then #one rCtx
        else #zero rCtx))

  fun jordanFormOpt
      (ctx : 'a RingCtx.field_ctx)
      (factorPoly : 'a PolyCtx.poly -> ('a PolyCtx.poly * int) list)
      (a : 'a mat)
      : {form : 'a mat, basis : 'a mat, blocks : ('a * int) list} option =
    let
      val rCtx = #ring ctx
      val (r, c) = dims ("MatCtx.jordanFormOpt", a)
    in
      if r <> c then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.jordanFormOpt", "matrix must be square")
      else if r = 0 then
        SOME {form = Vector.fromList [], basis = Vector.fromList [], blocks = []}
      else
        let
          val {basis = pBasis, elementaryDivisors, ...} = primaryRationalForm ctx factorPoly a
          val allLinear = List.all (fn (p, _) => PolyCtx.degree p = 1) elementaryDivisors
        in
          if not allLinear then NONE
          else
            let
              fun convertBlock (p, e) =
                let
                  val lambda = #neg rCtx (Vector.sub (p, 0))
                  val cBlk = rowCompanionCtx rCtx (polyPowCtx rCtx (p, e))
                  val lamI = Vector.tabulate (e, fn i =>
                    Vector.tabulate (e, fn j => if i = j then lambda else #zero rCtx))
                  val nMat = subMat rCtx (cBlk, lamI)
                  val e0 = Vector.tabulate (e, fn j => if j = 0 then #one rCtx else #zero rCtx)
                  fun buildQ (k, cur, acc) =
                    if k >= e then Vector.fromList (List.rev acc)
                    else buildQ (k + 1, rowVecMatCtx rCtx (e, cur, nMat), cur :: acc)
                  val qBlk = buildQ (0, e0, [])
                  val jBlk = jordanBlockCtx rCtx (lambda, e)
                in
                  (qBlk, jBlk, (lambda, e))
                end
              val converted = List.map convertBlock elementaryDivisors
              val qAll = directSum rCtx (List.map #1 converted)
              val jForm = directSum rCtx (List.map #2 converted)
              val blocks = List.map #3 converted
            in
              SOME {form = jForm, basis = mul rCtx (qAll, pBasis), blocks = blocks}
            end
        end
    end

  (* ---- Modular integer matrix operations over Z/dZ ---- *)

  fun detMod (a : IntMat.t, d : IntInf.int) : IntInf.int =
    if IntInf.<= (d, zeroI) then
      MathError.raiseError (MathError.Domain, "MatCtx.detMod", "modulus d must be >= 1")
    else if IntMat.rows a <> IntMat.cols a then
      MathError.raiseError (MathError.DimensionMismatch, "MatCtx.detMod", "matrix must be square")
    else if d = oneI then zeroI
    else
      let
        val n = IntMat.rows a
      in
        if n = 0 then oneI
        else
          let
            val mat = Array.tabulate (n, fn i =>
              Array.tabulate (n, fn j => IntInf.mod (IntMat.sub (a, i, j), d)))
            fun swapRows (i, j) =
              if i = j then ()
              else
                let val tmp = Array.sub (mat, i)
                in Array.update (mat, i, Array.sub (mat, j)); Array.update (mat, j, tmp) end
            fun step (k, signAcc) =
              if k >= n then
                let
                  fun prodDiag (i, acc) =
                    if i >= n then acc
                    else prodDiag (i + 1, IntInf.mod (IntInf.* (acc, Array.sub (Array.sub (mat, i), i)), d))
                in
                  prodDiag (0, IntInf.mod (IntInf.fromInt signAcc, d))
                end
              else
                let
                  fun elimRows (i, sgn) =
                    if i >= n then sgn
                    else
                      let
                        val rk = Array.sub (mat, k)
                        val ri = Array.sub (mat, i)
                        val akk = Array.sub (rk, k)
                        val aik = Array.sub (ri, k)
                      in
                        if aik = zeroI then elimRows (i + 1, sgn)
                        else if akk = zeroI then
                          (swapRows (k, i); elimRows (i + 1, ~sgn))
                        else
                          let
                            val {g, u, v} = extGcdInf (akk, aik)
                            val q1 = IntInf.quot (akk, g)
                            val q2 = IntInf.quot (aik, g)
                            fun updCol j =
                              if j >= n then ()
                              else
                                let
                                  val x = Array.sub (rk, j)
                                  val y = Array.sub (ri, j)
                                  val x' = IntInf.mod (IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)), d)
                                  val y' = IntInf.mod (IntInf.- (IntInf.* (q1, y), IntInf.* (q2, x)), d)
                                in
                                  Array.update (rk, j, x');
                                  Array.update (ri, j, y');
                                  updCol (j + 1)
                                end
                          in
                            updCol k;
                            elimRows (i + 1, sgn)
                          end
                      end
                  val sgn' = elimRows (k + 1, signAcc)
                in
                  if Array.sub (Array.sub (mat, k), k) = zeroI then zeroI
                  else step (k + 1, sgn')
                end
          in
            step (0, 1)
          end
      end

  fun modHnf (a : IntMat.t, d : IntInf.int) : IntMat.t =
    if IntInf.<= (d, zeroI) then
      MathError.raiseError (MathError.Domain, "MatCtx.modHnf", "modulus d must be >= 1")
    else
      let
        val n = IntMat.cols a
      in
        if n = 0 then IntMat.zero (0, 0)
        else if d = oneI then IntMat.zero (0, n)
        else
          let
            val h = IntMat.hnfModId (a, d)
            fun keepRows (i, acc) =
              if i >= n then List.rev acc
              else if IntInf.< (IntMat.sub (h, i, i), d) then
                keepRows (i + 1, Vector.tabulate (n, fn j => IntMat.sub (h, i, j)) :: acc)
              else
                keepRows (i + 1, acc)
            val rowsKept = keepRows (0, [])
          in
            if null rowsKept then IntMat.zero (0, n)
            else IntMat.fromRows (Vector.fromList rowsKept)
          end
      end

  fun imageMod (a : IntMat.t, d : IntInf.int) : IntMat.t = modHnf (a, d)

  fun kerMod (a : IntMat.t, d : IntInf.int) : IntMat.t =
    if IntInf.<= (d, zeroI) then
      MathError.raiseError (MathError.Domain, "MatCtx.kerMod", "modulus d must be >= 1")
    else
      let
        val m = IntMat.rows a
        val n = IntMat.cols a
      in
        if m = 0 then IntMat.zero (0, 0)
        else if d = oneI then IntMat.zero (0, m)
        else if n = 0 then IntMat.identity m
        else
          let
            val {u, d = s, ...} = IntMat.snfWithTransforms a
            val k = Vector.length s
            val uScaled = IntMat.tabulate (m, m, fn (i, j) =>
              let
                val mult =
                  if i < k andalso Vector.sub (s, i) <> zeroI then
                    IntInf.quot (d, gcdInf (Vector.sub (s, i), d))
                  else
                    oneI
              in
                IntInf.* (mult, IntMat.sub (u, i, j))
              end)
          in
            modHnf (uScaled, d)
          end
      end

  fun invMod (a : IntMat.t, d : IntInf.int) : IntMat.t option =
    if IntInf.<= (d, zeroI) then
      MathError.raiseError (MathError.Domain, "MatCtx.invMod", "modulus d must be >= 1")
    else if IntMat.rows a <> IntMat.cols a then
      MathError.raiseError (MathError.DimensionMismatch, "MatCtx.invMod", "matrix must be square")
    else
      let
        val n = IntMat.rows a
      in
        if n = 0 then SOME (IntMat.identity 0)
        else if d = oneI then SOME (IntMat.zero (n, n))
        else
          let
            val aug = Array.tabulate (n, fn i =>
              Array.tabulate (2 * n, fn j =>
                if j < n then IntInf.mod (IntMat.sub (a, i, j), d)
                else if j - n = i then oneI
                else zeroI))
            fun swapRows (i, j) =
              if i = j then ()
              else
                let val tmp = Array.sub (aug, i)
                in Array.update (aug, i, Array.sub (aug, j)); Array.update (aug, j, tmp) end
            fun forward k =
              if k >= n then true
              else
                let
                  fun elimRows i =
                    if i >= n then ()
                    else
                      let
                        val rk = Array.sub (aug, k)
                        val ri = Array.sub (aug, i)
                        val akk = Array.sub (rk, k)
                        val aik = Array.sub (ri, k)
                      in
                        if aik = zeroI then elimRows (i + 1)
                        else if akk = zeroI then
                          (swapRows (k, i); elimRows (i + 1))
                        else
                          let
                            val {g, u, v} = extGcdInf (akk, aik)
                            val q1 = IntInf.quot (akk, g)
                            val q2 = IntInf.quot (aik, g)
                            fun updCol j =
                              if j >= 2 * n then ()
                              else
                                let
                                  val x = Array.sub (rk, j)
                                  val y = Array.sub (ri, j)
                                  val x' = IntInf.mod (IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)), d)
                                  val y' = IntInf.mod (IntInf.- (IntInf.* (q1, y), IntInf.* (q2, x)), d)
                                in
                                  Array.update (rk, j, x');
                                  Array.update (ri, j, y');
                                  updCol (j + 1)
                                end
                          in
                            updCol k;
                            elimRows (i + 1)
                          end
                      end
                  val () = elimRows (k + 1)
                  val rk = Array.sub (aug, k)
                  val {g, u, ...} = extGcdInf (Array.sub (rk, k), d)
                in
                  if g <> oneI then false
                  else
                    let
                      val invP = IntInf.mod (u, d)
                      fun scaleRow j =
                        if j >= 2 * n then ()
                        else (Array.update (rk, j, IntInf.mod (IntInf.* (Array.sub (rk, j), invP), d));
                              scaleRow (j + 1))
                    in
                      scaleRow k;
                      forward (k + 1)
                    end
                end
            fun backward k =
              if k < 0 then ()
              else
                let
                  val rk = Array.sub (aug, k)
                  fun elimAbove i =
                    if i < 0 then ()
                    else
                      let
                        val ri = Array.sub (aug, i)
                        val f = Array.sub (ri, k)
                        fun updCol j =
                          if j >= 2 * n then ()
                          else
                            (Array.update (ri, j,
                               IntInf.mod (IntInf.- (Array.sub (ri, j), IntInf.* (f, Array.sub (rk, j))), d));
                             updCol (j + 1))
                      in
                        if f <> zeroI then updCol k else ();
                        elimAbove (i - 1)
                      end
                in
                  elimAbove (k - 1);
                  backward (k - 1)
                end
          in
            if forward 0 then
              (backward (n - 1);
               SOME (IntMat.tabulate (n, n, fn (i, j) => Array.sub (Array.sub (aug, i), n + j))))
            else NONE
          end
      end

  fun solveMod (a : IntMat.t, dVec : IntInf.int vector, b : IntInf.int vector, allFlag : bool)
      : (IntInf.int vector * IntMat.t) option =
    let
      val m = IntMat.rows a
      val n = IntMat.cols a
      val dl = Vector.length dVec
    in
      if Vector.length b <> n then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveMod", "rhs length <> cols")
      else if dl <> n andalso dl <> 1 then
        MathError.raiseError (MathError.DimensionMismatch, "MatCtx.solveMod", "modulus vector length <> cols")
      else
        let
          val () =
            if dl = 1 andalso IntInf.<= (Vector.sub (dVec, 0), zeroI) then
              MathError.raiseError (MathError.Domain, "MatCtx.solveMod", "moduli must be >= 1")
            else ()
          val dExpanded = Vector.tabulate (n, fn j =>
            let val dj = Vector.sub (dVec, if dl = 1 then 0 else j) in
              if IntInf.<= (dj, zeroI) then
                MathError.raiseError (MathError.Domain, "MatCtx.solveMod", "moduli must be >= 1")
              else dj
            end)
        in
          if n = 0 then
            let
              val x0 = Vector.tabulate (m, fn _ => zeroI)
              val kerB = if allFlag then IntMat.identity m else IntMat.zero (0, m)
            in
              SOME (x0, kerB)
            end
          else if m = 0 then
            let
              fun checkZero j =
                if j >= n then true
                else if IntInf.mod (Vector.sub (b, j), Vector.sub (dExpanded, j)) <> zeroI then false
                else checkZero (j + 1)
            in
              if checkZero 0 then SOME (Vector.fromList [], IntMat.zero (0, 0))
              else NONE
            end
          else
            let
              val aug = IntMat.concatBlocks (Vector.fromList [
                Vector.fromList [a],
                Vector.fromList [IntMat.diagonal dExpanded]
              ])
              val {h, t} = IntMat.hnfWithTransform aug
              val zArr = Array.array (n, zeroI)
              fun fwdSolve j =
                if j >= n then true
                else
                  let
                    fun sumAbove (i, acc) =
                      if i >= j then acc
                      else sumAbove (i + 1, IntInf.+ (acc, IntInf.* (Array.sub (zArr, i), IntMat.sub (h, i, j))))
                    val rhs = IntInf.- (Vector.sub (b, j), sumAbove (0, zeroI))
                    val diag = IntMat.sub (h, j, j)
                    val (q, r) = IntInf.quotRem (rhs, diag)
                  in
                    if r <> zeroI then false
                    else (Array.update (zArr, j, q); fwdSolve (j + 1))
                  end
            in
              if not (fwdSolve 0) then NONE
              else
                let
                  val xArr = Array.tabulate (m, fn k =>
                    let
                      fun dot (i, acc) =
                        if i >= n then acc
                        else dot (i + 1, IntInf.+ (acc, IntInf.* (Array.sub (zArr, i), IntMat.sub (t, i, k))))
                    in
                      dot (0, zeroI)
                    end)
                in
                  if allFlag then
                    let
                      val tKerLeft = IntMat.tabulate (m, m, fn (i, j) => IntMat.sub (t, n + i, j))
                      val hSol = IntMat.hnf tKerLeft
                      fun reduceX i =
                        if i >= m then ()
                        else
                          let
                            val diag = IntMat.sub (hSol, i, i)
                            val q = IntInf.div (Array.sub (xArr, i), diag)
                            fun subRow k =
                              if k >= m then ()
                              else
                                (Array.update (xArr, k,
                                   IntInf.- (Array.sub (xArr, k), IntInf.* (q, IntMat.sub (hSol, i, k))));
                                 subRow (k + 1))
                          in
                            if q <> zeroI then subRow i else ();
                            reduceX (i + 1)
                          end
                      val () = reduceX 0
                    in
                      SOME (Array.vector xArr, hSol)
                    end
                  else
                    let
                      val lcmMod = Vector.foldl lcmInf oneI dExpanded
                      val xRed = Vector.tabulate (m, fn i => IntInf.mod (Array.sub (xArr, i), lcmMod))
                    in
                      SOME (xRed, IntMat.zero (0, m))
                    end
                end
            end
        end
    end

  fun mergePairs (cmp : 'k * 'k -> order, xs : ('k * IntInf.int) list, ys : ('k * IntInf.int) list)
      : ('k * IntInf.int) list =
    let
      fun go (a : ('k * IntInf.int) list, b : ('k * IntInf.int) list, acc : ('k * IntInf.int) list)
          : ('k * IntInf.int) list =
        case (a, b) of
          ([], _) => List.revAppend (acc, b)
        | (_, []) => List.revAppend (acc, a)
        | (x :: xs', y :: ys') =>
            if cmp (#1 x, #1 y) = GREATER then go (a, ys', y :: acc)
            else go (xs', b, x :: acc)
    in
      go (xs, ys, [])
    end

  fun splitPairs (xs : ('k * IntInf.int) list, a : ('k * IntInf.int) list, b : ('k * IntInf.int) list)
      : ('k * IntInf.int) list * ('k * IntInf.int) list =
    case xs of
      [] => (List.rev a, List.rev b)
    | [x] => (List.rev (x :: a), List.rev b)
    | x :: y :: rest => splitPairs (rest, x :: a, y :: b)

  fun msortPairs (cmp : 'k * 'k -> order, xs : ('k * IntInf.int) list) : ('k * IntInf.int) list =
    case xs of
      [] => []
    | [x] => [x]
    | _ =>
        let val (l, r) = splitPairs (xs, [], []) in
          mergePairs (cmp, msortPairs (cmp, l), msortPairs (cmp, r))
        end

  fun combineSorted (cmp : 'k * 'k -> order, xs : ('k * IntInf.int) list) : ('k * IntInf.int) list =
    let
      fun go ([], acc) = List.rev acc
        | go ([(k, c)], acc) =
            if c = zeroI then List.rev acc else List.rev ((k, c) :: acc)
        | go ((k1, c1) :: (k2, c2) :: rest, acc) =
            if cmp (k1, k2) = EQUAL then go ((k1, IntInf.+ (c1, c2)) :: rest, acc)
            else if c1 = zeroI then go ((k2, c2) :: rest, acc)
            else go ((k2, c2) :: rest, (k1, c1) :: acc)
    in
      go (xs, [])
    end

  fun matReduce (cmp : 'a * 'a -> order) (pairs : ('a * IntInf.int) list) : ('a * IntInf.int) list =
    combineSorted (cmp, msortPairs (cmp, pairs))
end

(* MatFn: static functor building dense matrices over any compile-time `RING`.

   Implements: MATRIX where type elem = R.t *)
functor MatFn (structure R : RING) :> MATRIX where type elem = R.t =
struct
  type elem = R.t
  type t = {r : int, c : int, rows : elem vector vector}

  fun fromRows (rows : elem vector vector) : t =
    let
      val r = Vector.length rows
    in
      if r = 0 then {r = 0, c = 0, rows = Vector.fromList []}
      else
        let
          val c = Vector.length (Vector.sub (rows, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (rows, i)) <> c then
              MathError.raiseError (MathError.DimensionMismatch, "MatFn.fromRows", "ragged row lengths")
            else check (i + 1)
          val () = check 1
          val () = MathBudget.checkMatrixDim (MathBudget.default, "MatFn.fromRows", r, c)
        in
          {r = r, c = c, rows = rows}
        end
    end

  fun identity (n : int) : t =
    let
      val () = MathBudget.checkMatrixDim (MathBudget.default, "MatFn.identity", n, n)
      val rows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then R.one else R.zero))
    in
      {r = n, c = n, rows = rows}
    end

  fun rows (m : t) : int = #r m
  fun cols (m : t) : int = #c m

  fun sub (m : t, i : int, j : int) : elem =
    if i < 0 orelse i >= #r m orelse j < 0 orelse j >= #c m then
      MathError.raiseError (MathError.Domain, "MatFn.sub", "index out of bounds")
    else
      Vector.sub (Vector.sub (#rows m, i), j)

  fun transpose (m : t) : t =
    {r = #c m, c = #r m,
     rows = Vector.tabulate (#c m, fn j =>
       Vector.tabulate (#r m, fn i => Vector.sub (Vector.sub (#rows m, i), j)))}

  fun add (a : t, b : t) : t =
    if #r a <> #r b orelse #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "MatFn.add", "matrix dimensions differ")
    else
      {r = #r a, c = #c a,
       rows = Vector.tabulate (#r a, fn i =>
         let
           val ra = Vector.sub (#rows a, i)
           val rb = Vector.sub (#rows b, i)
         in
           Vector.tabulate (#c a, fn j => R.add (Vector.sub (ra, j), Vector.sub (rb, j)))
         end)}

  fun subMat (a : t, b : t) : t =
    if #r a <> #r b orelse #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "MatFn.subMat", "matrix dimensions differ")
    else
      {r = #r a, c = #c a,
       rows = Vector.tabulate (#r a, fn i =>
         let
           val ra = Vector.sub (#rows a, i)
           val rb = Vector.sub (#rows b, i)
         in
           Vector.tabulate (#c a, fn j => R.sub (Vector.sub (ra, j), Vector.sub (rb, j)))
         end)}

  fun mul (a : t, b : t) : t =
    if #c a <> #r b then
      MathError.raiseError (MathError.DimensionMismatch, "MatFn.mul", "incompatible matrix dimensions")
    else
      let
        val m = #r a
        val k = #c a
        val n = #c b
      in
        if m = 0 orelse n = 0 orelse k = 0 then
          let val zRow = Vector.tabulate (n, fn _ => R.zero) in
            {r = m, c = n, rows = Vector.tabulate (m, fn _ => zRow)}
          end
        else
          let
            val bCols = Vector.tabulate (n, fn j =>
              Vector.tabulate (k, fn l => Vector.sub (Vector.sub (#rows b, l), j)))
          in
            {r = m, c = n,
             rows = Vector.tabulate (m, fn i =>
               let val ai = Vector.sub (#rows a, i) in
                 Vector.tabulate (n, fn j =>
                   let
                     val bj = Vector.sub (bCols, j)
                     fun dot (l, acc) =
                       if l >= k then acc
                       else dot (l + 1, R.add (acc, R.mul (Vector.sub (ai, l), Vector.sub (bj, l))))
                   in
                     dot (0, R.zero)
                   end)
               end)}
          end
      end

  fun trace (a : t) : elem =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "MatFn.trace", "matrix must be square")
    else
      let
        val n = #r a
        fun go (i, acc) =
          if i >= n then acc
          else go (i + 1, R.add (acc, Vector.sub (Vector.sub (#rows a, i), i)))
      in
        go (0, R.zero)
      end
end
