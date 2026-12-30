(* Exact dense integer linear algebra over `Z` (`IntInf.int`) following Rune's
   global Magma/GAP row-vector convention: Bareiss and CRT modular
   determinants, exact Bareiss Pfaffian, `detInt`, adjugate, Ryser/Glynn
   permanent, rank, `indexRank`, CRT-Hessenberg `charPoly`, Krylov `minPoly`,
   row Hermite Normal Form (`hnf`, `hnfWithTransform`, `hnfMod`, `hnfModId`),
   explicit column HNF (`colHnf`, `colHnfWithTransform`), ascending Smith
   Normal Form (`snf`, `elementaryDivisors`, `snfWithTransforms`, `snfRank`),
   exact LLL-reduced left/right integer kernels (`kerInt`, `rightKerInt`),
   block direct sum / Kronecker product, and row saturation (`saturate`).

   Implements: INT_MAT *)

structure IntMat :> INT_MAT =
struct
  type t = {r : int, c : int, rows : IntInf.int vector vector}

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Internal helpers ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun invModPrime (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val a0 = IntInf.mod (a, p)
      val {g, u, ...} = extGcdInf (a0, p)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "IntMat.invModPrime", "not invertible mod p")
      else
        IntInf.mod (u, p)
    end

  fun roundDiv (num : IntInf.int, den : IntInf.int) : IntInf.int =
    (* Nearest integer to num / den (den > 0). *)
    let
      val twoNum = IntInf.* (twoI, num)
      val shifted =
        if IntInf.>= (num, zeroI) then IntInf.+ (twoNum, den)
        else IntInf.- (twoNum, den)
      val twoDen = IntInf.* (twoI, den)
    in
      IntInf.quot (shifted, twoDen)
    end

  fun toArray2 (m : t) : IntInf.int array array =
    Array.tabulate (#r m, fn i =>
      let
        val row = Vector.sub (#rows m, i)
      in
        Array.tabulate (#c m, fn j => Vector.sub (row, j))
      end)

  fun fromArray2 (r : int, c : int, arr : IntInf.int array array) : t =
    {r = r, c = c, rows = Vector.tabulate (r, fn i => Array.vector (Array.sub (arr, i)))}

  fun sortAsc (xs : int list) : int list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) = if x <= y then x :: y :: ys else y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  (* ---- Construction and inspection ---- *)

  fun fromRows (rows : IntInf.int vector vector) : t =
    let
      val r = Vector.length rows
    in
      if r = 0 then
        {r = 0, c = 0, rows = Vector.fromList []}
      else
        let
          val c = Vector.length (Vector.sub (rows, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (rows, i)) <> c then
              MathError.raiseError
                (MathError.DimensionMismatch, "IntMat.fromRows", "ragged row lengths")
            else check (i + 1)
          val () = check 1
          val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.fromRows", r, c)
        in
          {r = r, c = c, rows = rows}
        end
    end

  fun fromCols (cols : IntInf.int vector vector) : t =
    let
      val c = Vector.length cols
    in
      if c = 0 then
        {r = 0, c = 0, rows = Vector.fromList []}
      else
        let
          val r = Vector.length (Vector.sub (cols, 0))
          fun check j =
            if j >= c then ()
            else if Vector.length (Vector.sub (cols, j)) <> r then
              MathError.raiseError
                (MathError.DimensionMismatch, "IntMat.fromCols", "ragged column lengths")
            else check (j + 1)
          val () = check 1
          val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.fromCols", r, c)
          val rows = Vector.tabulate (r, fn i =>
            Vector.tabulate (c, fn j => Vector.sub (Vector.sub (cols, j), i)))
        in
          {r = r, c = c, rows = rows}
        end
    end

  fun tabulate (r : int, c : int, f : int * int -> IntInf.int) : t =
    let
      val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.tabulate", r, c)
      val rows = Vector.tabulate (r, fn i =>
        Vector.tabulate (c, fn j => f (i, j)))
    in
      {r = r, c = c, rows = rows}
    end

  fun zero (r : int, c : int) : t =
    let
      val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.zero", r, c)
      val zRow = Vector.tabulate (c, fn _ => zeroI)
    in
      {r = r, c = c, rows = Vector.tabulate (r, fn _ => zRow)}
    end

  fun identity (n : int) : t =
    let
      val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.identity", n, n)
      val rows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then oneI else zeroI))
    in
      {r = n, c = n, rows = rows}
    end

  fun diagonal (ds : IntInf.int vector) : t =
    let
      val n = Vector.length ds
      val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.diagonal", n, n)
      val rows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then Vector.sub (ds, i) else zeroI))
    in
      {r = n, c = n, rows = rows}
    end

  fun pascal (n : int, qOpt : IntInf.int option) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "IntMat.pascal", "order n must be >= 0")
    else
      let
        val dim = n + 1
        val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.pascal", dim, dim)
        val arr = Array.tabulate (dim, fn _ => Array.array (dim, zeroI))
        val () =
          case qOpt of
            NONE =>
              let
                fun rowLoop i =
                  if i >= dim then ()
                  else
                    let
                      val ri = Array.sub (arr, i)
                      val () = Array.update (ri, 0, oneI)
                      val () = Array.update (ri, i, oneI)
                      fun colLoop j =
                        if j >= i then ()
                        else
                          let
                            val prev = Array.sub (arr, i - 1)
                            val v = IntInf.+ (Array.sub (prev, j - 1), Array.sub (prev, j))
                          in
                            Array.update (ri, j, v);
                            colLoop (j + 1)
                          end
                    in
                      colLoop 1;
                      rowLoop (i + 1)
                    end
              in
                rowLoop 0
              end
          | SOME q =>
              let
                val qPows = Array.array (dim, oneI)
                fun fillQ (j, acc) =
                  if j >= dim then ()
                  else (Array.update (qPows, j, acc); fillQ (j + 1, IntInf.* (acc, q)))
                val () = fillQ (0, oneI)
                fun rowLoop i =
                  if i >= dim then ()
                  else
                    let
                      val ri = Array.sub (arr, i)
                      val () = Array.update (ri, 0, oneI)
                      val () = Array.update (ri, i, oneI)
                      fun colLoop j =
                        if j >= i then ()
                        else
                          let
                            val prev = Array.sub (arr, i - 1)
                            val v = IntInf.+ (IntInf.* (Array.sub (qPows, j), Array.sub (prev, j)),
                                              Array.sub (prev, j - 1))
                          in
                            Array.update (ri, j, v);
                            colLoop (j + 1)
                          end
                    in
                      colLoop 1;
                      rowLoop (i + 1)
                    end
              in
                rowLoop 0
              end
      in
        fromArray2 (dim, dim, arr)
      end

  fun companion (p : IntPoly.t) : t =
    let
      val d = IntPoly.degree p
    in
      if d < 0 then
        MathError.raiseError (MathError.Domain, "IntMat.companion", "polynomial must be nonzero")
      else if IntPoly.lead p <> oneI then
        MathError.raiseError (MathError.Domain, "IntMat.companion", "polynomial must be monic")
      else if d = 0 then
        zero (0, 0)
      else
        tabulate (d, d, fn (i, j) =>
          if j = d - 1 then IntInf.~ (IntPoly.coeff (p, i))
          else if i = j + 1 then oneI
          else zeroI)
    end

  fun rows (m : t) : int = #r m
  fun cols (m : t) : int = #c m
  fun size (m : t) : int * int = (#r m, #c m)

  fun sub (m : t, i : int, j : int) : IntInf.int =
    if i < 0 orelse i >= #r m orelse j < 0 orelse j >= #c m then
      MathError.raiseError (MathError.Domain, "IntMat.sub", "index out of bounds")
    else
      Vector.sub (Vector.sub (#rows m, i), j)

  fun toRows (m : t) : IntInf.int vector vector = #rows m

  fun toCols (m : t) : IntInf.int vector vector =
    Vector.tabulate (#c m, fn j =>
      Vector.tabulate (#r m, fn i => Vector.sub (Vector.sub (#rows m, i), j)))

  fun isDiagonal (m : t) : bool =
    if #r m <> #c m then false
    else
      let
        val n = #r m
        fun checkRow i =
          if i >= n then true
          else
            let
              val row = Vector.sub (#rows m, i)
              fun checkCol j =
                if j >= n then true
                else if j <> i andalso Vector.sub (row, j) <> zeroI then false
                else checkCol (j + 1)
            in
              if checkCol 0 then checkRow (i + 1) else false
            end
      in
        checkRow 0
      end

  (* ---- Basic arithmetic and block assembly ---- *)

  fun transpose (m : t) : t =
    {r = #c m, c = #r m, rows = toCols m}

  fun concatBlocks (blocks : t vector vector) : t =
    let
      val br = Vector.length blocks
    in
      if br = 0 then zero (0, 0)
      else
        let
          val bc = Vector.length (Vector.sub (blocks, 0))
          fun checkBlockCols bi =
            if bi >= br then ()
            else if Vector.length (Vector.sub (blocks, bi)) <> bc then
              MathError.raiseError
                (MathError.DimensionMismatch, "IntMat.concatBlocks", "ragged block row lengths")
            else checkBlockCols (bi + 1)
          val () = checkBlockCols 1
        in
          if bc = 0 then zero (0, 0)
          else
            let
              val rowHeights = Vector.tabulate (br, fn bi =>
                let
                  val brow = Vector.sub (blocks, bi)
                  val h = rows (Vector.sub (brow, 0))
                  fun check bj =
                    if bj >= bc then ()
                    else if rows (Vector.sub (brow, bj)) <> h then
                      MathError.raiseError
                        (MathError.DimensionMismatch, "IntMat.concatBlocks",
                         "incompatible block row heights")
                    else check (bj + 1)
                  val () = check 1
                in
                  h
                end)
              val colWidths = Vector.tabulate (bc, fn bj =>
                let
                  val w = cols (Vector.sub (Vector.sub (blocks, 0), bj))
                  fun check bi =
                    if bi >= br then ()
                    else if cols (Vector.sub (Vector.sub (blocks, bi), bj)) <> w then
                      MathError.raiseError
                        (MathError.DimensionMismatch, "IntMat.concatBlocks",
                         "incompatible block column widths")
                    else check (bi + 1)
                  val () = check 1
                in
                  w
                end)
              val totalR = Vector.foldl (op +) 0 rowHeights
              val totalC = Vector.foldl (op +) 0 colWidths
              val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.concatBlocks", totalR, totalC)
              val out = Array.tabulate (totalR, fn _ => Array.array (totalC, zeroI))
              fun fillBlocks (bi, rOff) =
                if bi >= br then ()
                else
                  let
                    val h = Vector.sub (rowHeights, bi)
                    val brow = Vector.sub (blocks, bi)
                    fun fillCols (bj, cOff) =
                      if bj >= bc then ()
                      else
                        let
                          val blk = Vector.sub (brow, bj)
                          val w = Vector.sub (colWidths, bj)
                          fun copyR i =
                            if i >= h then ()
                            else
                              let
                                val srcRow = Vector.sub (#rows blk, i)
                                val dstRow = Array.sub (out, rOff + i)
                                fun copyC j =
                                  if j >= w then ()
                                  else (Array.update (dstRow, cOff + j, Vector.sub (srcRow, j));
                                        copyC (j + 1))
                              in
                                copyC 0;
                                copyR (i + 1)
                              end
                        in
                          copyR 0;
                          fillCols (bj + 1, cOff + w)
                        end
                  in
                    fillCols (0, 0);
                    fillBlocks (bi + 1, rOff + h)
                  end
              val () = fillBlocks (0, 0)
            in
              fromArray2 (totalR, totalC, out)
            end
        end
    end

  fun directSum (mats : t list) : t =
    case mats of
      [] => zero (0, 0)
    | _ =>
        let
          val totalR = List.foldl (fn (m, acc) => acc + #r m) 0 mats
          val totalC = List.foldl (fn (m, acc) => acc + #c m) 0 mats
          val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.directSum", totalR, totalC)
          val out = Array.tabulate (totalR, fn _ => Array.array (totalC, zeroI))
          fun copyBlocks ([], _, _) = ()
            | copyBlocks (m :: rest, rOff, cOff) =
                let
                  val rm = #r m
                  val cm = #c m
                  fun copyR i =
                    if i >= rm then ()
                    else
                      let
                        val src = Vector.sub (#rows m, i)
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
                  copyBlocks (rest, rOff + rm, cOff + cm)
                end
          val () = copyBlocks (mats, 0, 0)
        in
          fromArray2 (totalR, totalC, out)
        end

  fun kronecker (a : t, b : t) : t =
    let
      val ra = #r a
      val ca = #c a
      val rb = #r b
      val cb = #c b
      val totalR = ra * rb
      val totalC = ca * cb
      val () = MathBudget.checkMatrixDim (MathBudget.default, "IntMat.kronecker", totalR, totalC)
    in
      if totalR = 0 orelse totalC = 0 then zero (totalR, totalC)
      else
        {r = totalR, c = totalC,
         rows = Vector.tabulate (totalR, fn r =>
           let
             val rowA = Vector.sub (#rows a, r div rb)
             val rowB = Vector.sub (#rows b, r mod rb)
           in
             Vector.tabulate (totalC, fn c =>
               IntInf.* (Vector.sub (rowA, c div cb), Vector.sub (rowB, c mod cb)))
           end)}
    end

  fun add (a : t, b : t) : t =
    if #r a <> #r b orelse #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.add", "matrix dimensions differ")
    else
      {r = #r a, c = #c a,
       rows = Vector.tabulate (#r a, fn i =>
         let
           val ra = Vector.sub (#rows a, i)
           val rb = Vector.sub (#rows b, i)
         in
           Vector.tabulate (#c a, fn j => IntInf.+ (Vector.sub (ra, j), Vector.sub (rb, j)))
         end)}

  fun subMat (a : t, b : t) : t =
    if #r a <> #r b orelse #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.subMat", "matrix dimensions differ")
    else
      {r = #r a, c = #c a,
       rows = Vector.tabulate (#r a, fn i =>
         let
           val ra = Vector.sub (#rows a, i)
           val rb = Vector.sub (#rows b, i)
         in
           Vector.tabulate (#c a, fn j => IntInf.- (Vector.sub (ra, j), Vector.sub (rb, j)))
         end)}

  fun neg (a : t) : t =
    {r = #r a, c = #c a,
     rows = Vector.map (fn row => Vector.map IntInf.~ row) (#rows a)}

  fun scale (c : IntInf.int, a : t) : t =
    if c = zeroI then zero (#r a, #c a)
    else if c = oneI then a
    else
      {r = #r a, c = #c a,
       rows = Vector.map (fn row => Vector.map (fn x => IntInf.* (c, x)) row) (#rows a)}

  fun mul (a : t, b : t) : t =
    if #c a <> #r b then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.mul", "incompatible matrix dimensions")
    else
      let
        val m = #r a
        val k = #c a
        val n = #c b
      in
        if m = 0 orelse n = 0 orelse k = 0 then zero (m, n)
        else
          let
            val bCols = toCols b
            val rowsOut = Vector.tabulate (m, fn i =>
              let
                val ai = Vector.sub (#rows a, i)
              in
                Vector.tabulate (n, fn j =>
                  let
                    val bj = Vector.sub (bCols, j)
                    fun dot (l, acc) =
                      if l >= k then acc
                      else dot (l + 1, IntInf.+ (acc, IntInf.* (Vector.sub (ai, l), Vector.sub (bj, l))))
                  in
                    dot (0, zeroI)
                  end)
              end)
          in
            {r = m, c = n, rows = rowsOut}
          end
      end

  fun mulDiag (a : t, diagVec : IntInf.int vector) : t =
    if #c a <> Vector.length diagVec then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.mulDiag", "vector length <> cols")
    else
      {r = #r a, c = #c a,
       rows = Vector.map (fn row =>
         Vector.tabulate (#c a, fn j => IntInf.* (Vector.sub (row, j), Vector.sub (diagVec, j))))
         (#rows a)}

  fun mulToDiag (a : t, b : t) : IntInf.int vector =
    if #c a <> #r b orelse #r a <> #c b then
      MathError.raiseError
        (MathError.DimensionMismatch, "IntMat.mulToDiag", "incompatible dimensions for diagonal product")
    else
      let
        val m = #r a
        val k = #c a
      in
        Vector.tabulate (m, fn i =>
          let
            val ai = Vector.sub (#rows a, i)
            fun dot (l, acc) =
              if l >= k then acc
              else
                let
                  val bl = Vector.sub (Vector.sub (#rows b, l), i)
                in
                  dot (l + 1, IntInf.+ (acc, IntInf.* (Vector.sub (ai, l), bl)))
                end
          in
            dot (0, zeroI)
          end)
      end

  fun pow (a : t, n : IntInf.int) : t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.pow", "matrix must be square")
    else if IntInf.< (n, zeroI) then
      MathError.raiseError (MathError.Domain, "IntMat.pow", "exponent must be >= 0")
    else
      let
        val dim = #r a
        fun go (base, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then mul (acc, base) else acc
              val e' = IntInf.~>> (e, 0w1)
            in
              if e' = zeroI then acc' else go (mul (base, base), e', acc')
            end
      in
        go (a, n, identity dim)
      end

  fun trace (a : t) : IntInf.int =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.trace", "matrix must be square")
    else
      let
        val n = #r a
        fun go (i, acc) =
          if i >= n then acc
          else go (i + 1, IntInf.+ (acc, Vector.sub (Vector.sub (#rows a, i), i)))
      in
        go (0, zeroI)
      end

  (* ---- Exact determinants, adjoint, permanent, rank, and polynomials ---- *)

  fun bareissDet (a : t) : IntInf.int =
    let
      val n = #r a
      val mat = toArray2 a
      fun swapRows (i, j) =
        if i = j then ()
        else
          let
            val tmp = Array.sub (mat, i)
          in
            Array.update (mat, i, Array.sub (mat, j));
            Array.update (mat, j, tmp)
          end
      fun step (k, sign, prevPiv) =
        if k >= n - 1 then
          IntInf.* (IntInf.fromInt sign, Array.sub (Array.sub (mat, n - 1), n - 1))
        else
          let
            fun findPiv i =
              if i >= n then ~1
              else if Array.sub (Array.sub (mat, i), k) <> zeroI then i
              else findPiv (i + 1)
            val pi = findPiv k
          in
            if pi < 0 then zeroI
            else
              let
                val sign' = if pi <> k then (swapRows (k, pi); ~sign) else sign
                val rk = Array.sub (mat, k)
                val piv = Array.sub (rk, k)
                fun updRow i =
                  if i >= n then ()
                  else
                    let
                      val ri = Array.sub (mat, i)
                      val rik = Array.sub (ri, k)
                      fun updCol j =
                        if j >= n then ()
                        else
                          let
                            val num = IntInf.- (IntInf.* (Array.sub (ri, j), piv),
                                                IntInf.* (rik, Array.sub (rk, j)))
                          in
                            Array.update (ri, j, IntInf.quot (num, prevPiv));
                            updCol (j + 1)
                          end
                    in
                      updCol (k + 1);
                      updRow (i + 1)
                    end
              in
                updRow (k + 1);
                step (k + 1, sign', piv)
              end
          end
    in
      step (0, 1, oneI)
    end

  fun detModPrimeArr (n : int, a : t, p : IntInf.int) : IntInf.int =
    let
      val mat = Array.tabulate (n, fn i =>
        let
          val row = Vector.sub (#rows a, i)
        in
          Array.tabulate (n, fn j => IntInf.mod (Vector.sub (row, j), p))
        end)
      fun swapRows (i, j) =
        if i = j then ()
        else
          let val tmp = Array.sub (mat, i)
          in Array.update (mat, i, Array.sub (mat, j)); Array.update (mat, j, tmp) end
      fun step (k, acc) =
        if k >= n then acc
        else
          let
            fun findPiv i =
              if i >= n then ~1
              else if Array.sub (Array.sub (mat, i), k) <> zeroI then i
              else findPiv (i + 1)
            val pi = findPiv k
          in
            if pi < 0 then zeroI
            else
              let
                val acc0 =
                  if pi <> k then (swapRows (k, pi); IntInf.mod (IntInf.~ acc, p))
                  else acc
                val rk = Array.sub (mat, k)
                val piv = Array.sub (rk, k)
                val acc1 = IntInf.mod (IntInf.* (acc0, piv), p)
                val invP = invModPrime (piv, p)
                fun elim i =
                  if i >= n then ()
                  else
                    let
                      val ri = Array.sub (mat, i)
                      val rik = Array.sub (ri, k)
                    in
                      if rik = zeroI then elim (i + 1)
                      else
                        let
                          val factor = IntInf.mod (IntInf.* (rik, invP), p)
                          fun upd j =
                            if j >= n then ()
                            else
                              let
                                val v = IntInf.- (Array.sub (ri, j),
                                                  IntInf.* (factor, Array.sub (rk, j)))
                              in
                                Array.update (ri, j, IntInf.mod (v, p));
                                upd (j + 1)
                              end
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
      step (0, oneI)
    end

  fun centerLift (x : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = IntInf.mod (x, m)
    in
      if IntInf.> (IntInf.* (twoI, r), m) then IntInf.- (r, m) else r
    end

  fun crtDet (a : t) : IntInf.int =
    let
      val n = #r a
      fun rowSqSum row =
        Vector.foldl (fn (x, acc) => IntInf.+ (acc, IntInf.* (x, x))) zeroI row
      val prodSq =
        Vector.foldl (fn (row, acc) => IntInf.* (acc, rowSqSum row)) oneI (#rows a)
    in
      if prodSq = zeroI then zeroI
      else
        let
          val (s, rem) = MathBits.sqrtInt prodSq
          val bound = if rem = zeroI then s else IntInf.+ (s, oneI)
          val twoBound = IntInf.* (twoI, bound)
          val startP = IntInf.fromInt 1073741827
          fun loop (p, modProd, accVal) =
            if IntInf.> (modProd, twoBound) then
              centerLift (accVal, modProd)
            else
              let
                val rp = detModPrimeArr (n, a, p)
                val invM = invModPrime (modProd, p)
                val k = IntInf.mod (IntInf.* (IntInf.- (rp, accVal), invM), p)
                val newAcc = IntInf.+ (accVal, IntInf.* (modProd, k))
                val newProd = IntInf.* (modProd, p)
                val nextP = Prime.nextPrime (IntInf.+ (p, twoI))
              in
                loop (nextP, newProd, newAcc)
              end
        in
          loop (startP, oneI, zeroI)
        end
    end

  fun det (a : t) : IntInf.int =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.det", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then oneI
        else if n = 1 then sub (a, 0, 0)
        else if n = 2 then
          IntInf.- (IntInf.* (sub (a, 0, 0), sub (a, 1, 1)),
                    IntInf.* (sub (a, 0, 1), sub (a, 1, 0)))
        else if n <= 20 then bareissDet a
        else crtDet a
      end

  fun bareissPfaffian (n : int, a : t) : IntInf.int =
    let
      val mat = toArray2 a
      fun swapRC (r1, r2) =
        if r1 = r2 then ()
        else
          let
            val tmp = Array.sub (mat, r1)
            val () = Array.update (mat, r1, Array.sub (mat, r2))
            val () = Array.update (mat, r2, tmp)
            fun swC i =
              if i >= n then ()
              else
                let
                  val ri = Array.sub (mat, i)
                  val v = Array.sub (ri, r1)
                in
                  Array.update (ri, r1, Array.sub (ri, r2));
                  Array.update (ri, r2, v);
                  swC (i + 1)
                end
          in
            swC 0
          end
      fun step (k, sgn, prevPiv) =
        if k >= n - 2 then
          IntInf.* (IntInf.fromInt sgn, Array.sub (Array.sub (mat, n - 2), n - 1))
        else
          let
            val rk = Array.sub (mat, k)
            fun findNz j =
              if j >= n then ~1
              else if Array.sub (rk, j) <> zeroI then j
              else findNz (j + 1)
            val pj = findNz (k + 1)
          in
            if pj < 0 then zeroI
            else
              let
                val sgn' = if pj <> k + 1 then (swapRC (k + 1, pj); ~sgn) else sgn
                val rk' = Array.sub (mat, k)
                val rkp1 = Array.sub (mat, k + 1)
                val piv = Array.sub (rk', k + 1)
                fun updI i =
                  if i >= n then ()
                  else
                    let
                      val ri = Array.sub (mat, i)
                      val aki = Array.sub (rk', i)
                      val akp1i = Array.sub (rkp1, i)
                      fun updJ j =
                        if j >= n then ()
                        else
                          let
                            val num =
                              IntInf.- (
                                IntInf.+ (IntInf.* (piv, Array.sub (ri, j)),
                                          IntInf.* (akp1i, Array.sub (rk', j))),
                                IntInf.* (aki, Array.sub (rkp1, j)))
                            val q = IntInf.quot (num, prevPiv)
                          in
                            Array.update (ri, j, q);
                            Array.update (Array.sub (mat, j), i, IntInf.~ q);
                            updJ (j + 1)
                          end
                    in
                      Array.update (ri, i, zeroI);
                      updJ (i + 1);
                      updI (i + 1)
                    end
              in
                updI (k + 2);
                step (k + 2, sgn', piv)
              end
          end
    in
      step (0, 1, oneI)
    end

  fun pfaffian (a : t) : IntInf.int =
    if #r a <> #c a then
      MathError.raiseError (MathError.Domain, "IntMat.pfaffian", "matrix must be square and skew-symmetric")
    else
      let
        val n = #r a
        fun checkSkew i =
          if i >= n then ()
          else if sub (a, i, i) <> zeroI then
            MathError.raiseError (MathError.Domain, "IntMat.pfaffian", "matrix is not skew-symmetric")
          else
            let
              fun checkJ j =
                if j >= n then ()
                else if sub (a, i, j) <> IntInf.~ (sub (a, j, i)) then
                  MathError.raiseError (MathError.Domain, "IntMat.pfaffian", "matrix is not skew-symmetric")
                else checkJ (j + 1)
            in
              checkJ (i + 1);
              checkSkew (i + 1)
            end
        val () = checkSkew 0
      in
        if n = 0 then oneI
        else if n mod 2 = 1 then zeroI
        else if n = 2 then sub (a, 0, 1)
        else bareissPfaffian (n, a)
      end

  fun detInt (a : t) : IntInf.int =
    let
      val r = #r a
      val c = #c a
    in
      if r = 0 then oneI
      else if c < r then zeroI
      else
        let
          val mat = toArray2 a
          fun swapRows (i, j) =
            if i = j then ()
            else
              let val tmp = Array.sub (mat, i)
              in Array.update (mat, i, Array.sub (mat, j)); Array.update (mat, j, tmp) end
          fun swapCols (j1, j2) =
            if j1 = j2 then ()
            else
              let
                fun go i =
                  if i >= r then ()
                  else
                    let
                      val ri = Array.sub (mat, i)
                      val tmp = Array.sub (ri, j1)
                    in
                      Array.update (ri, j1, Array.sub (ri, j2));
                      Array.update (ri, j2, tmp);
                      go (i + 1)
                    end
              in
                go 0
              end
          fun findBestPivot k =
            let
              fun scanRow (i, best) =
                if i >= r then best
                else
                  let
                    val ri = Array.sub (mat, i)
                    fun scanCol (j, b) =
                      if j >= c then b
                      else
                        let val v = IntInf.abs (Array.sub (ri, j)) in
                          if v = zeroI then scanCol (j + 1, b)
                          else
                            case b of
                              NONE => scanCol (j + 1, SOME (i, j, v))
                            | SOME (_, _, bv) =>
                                if IntInf.< (v, bv) then scanCol (j + 1, SOME (i, j, v))
                                else scanCol (j + 1, b)
                        end
                  in
                    scanRow (i + 1, scanCol (k, best))
                  end
            in
              scanRow (k, NONE)
            end
          fun step (k, prevPiv) =
            if k >= r then
              let
                val lastRow = Array.sub (mat, r - 1)
                fun gcdTail (j, g) =
                  if j >= c then g
                  else gcdTail (j + 1, gcdInf (g, Array.sub (lastRow, j)))
              in
                gcdTail (r - 1, zeroI)
              end
            else
              case findBestPivot k of
                NONE => zeroI
              | SOME (pi, pj, _) =>
                  let
                    val () = swapRows (k, pi)
                    val () = swapCols (k, pj)
                    val rk = Array.sub (mat, k)
                    val piv = Array.sub (rk, k)
                    fun updRow i =
                      if i >= r then ()
                      else
                        let
                          val ri = Array.sub (mat, i)
                          val rik = Array.sub (ri, k)
                          fun updCol j =
                            if j >= c then ()
                            else
                              let
                                val num = IntInf.- (IntInf.* (Array.sub (ri, j), piv),
                                                    IntInf.* (rik, Array.sub (rk, j)))
                              in
                                Array.update (ri, j, IntInf.quot (num, prevPiv));
                                updCol (j + 1)
                              end
                        in
                          updCol (k + 1);
                          updRow (i + 1)
                        end
                  in
                    updRow (k + 1);
                    step (k + 1, piv)
                  end
        in
          step (0, oneI)
        end
    end

  (* Bareiss row-echelon giving rank and 0-indexed (rowIndices, colIndices) *)
  fun indexRank (a : t) : int vector * int vector =
    let
      val r = #r a
      val c = #c a
    in
      if r = 0 orelse c = 0 then (Vector.fromList [], Vector.fromList [])
      else
        let
          val mat = toArray2 a
          val rowIdx = Array.tabulate (r, fn i => i)
          fun swapRows (i, j) =
            if i = j then ()
            else
              let
                val tmp = Array.sub (mat, i)
                val ti = Array.sub (rowIdx, i)
              in
                Array.update (mat, i, Array.sub (mat, j));
                Array.update (mat, j, tmp);
                Array.update (rowIdx, i, Array.sub (rowIdx, j));
                Array.update (rowIdx, j, ti)
              end
          fun step (j, rowPiv, prevPiv, pRows, pCols) =
            if j >= c orelse rowPiv >= r then
              (Vector.fromList (sortAsc pRows), Vector.fromList (List.rev pCols))
            else
              let
                fun findPiv i =
                  if i >= r then ~1
                  else if Array.sub (Array.sub (mat, i), j) <> zeroI then i
                  else findPiv (i + 1)
                val pi = findPiv rowPiv
              in
                if pi < 0 then
                  step (j + 1, rowPiv, prevPiv, pRows, pCols)
                else
                  let
                    val () = swapRows (rowPiv, pi)
                    val rPiv = Array.sub (mat, rowPiv)
                    val piv = Array.sub (rPiv, j)
                    val origRow = Array.sub (rowIdx, rowPiv)
                    fun updRow i =
                      if i >= r then ()
                      else
                        let
                          val ri = Array.sub (mat, i)
                          val rij = Array.sub (ri, j)
                          fun updCol l =
                            if l >= c then ()
                            else
                              let
                                val num = IntInf.- (IntInf.* (Array.sub (ri, l), piv),
                                                    IntInf.* (rij, Array.sub (rPiv, l)))
                              in
                                Array.update (ri, l, IntInf.quot (num, prevPiv));
                                updCol (l + 1)
                              end
                        in
                          updCol (j + 1);
                          updRow (i + 1)
                        end
                  in
                    updRow (rowPiv + 1);
                    step (j + 1, rowPiv + 1, piv, origRow :: pRows, j :: pCols)
                  end
              end
        in
          step (0, 0, oneI, [], [])
        end
    end

  fun rank (a : t) : int =
    let
      val (_, colsIdx) = indexRank a
    in
      Vector.length colsIdx
    end

  (* ---- Characteristic polynomial via CRT modular Hessenberg ---- *)

  fun hessenbergModPrime (n : int, a : t, p : IntInf.int) : IntInf.int array array =
    let
      val h = Array.tabulate (n, fn i =>
        let
          val row = Vector.sub (#rows a, i)
        in
          Array.tabulate (n, fn j => IntInf.mod (Vector.sub (row, j), p))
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
              else if Array.sub (Array.sub (h, i), k) <> zeroI then i
              else findNz (i + 1)
            val pivRow = findNz (k + 1)
          in
            if pivRow < 0 then loopK (k + 1)
            else
              let
                val () = swapRowsCols (k + 1, pivRow)
                val piv = Array.sub (Array.sub (h, k + 1), k)
                val invP = invModPrime (piv, p)
                val rKp1 = Array.sub (h, k + 1)
                fun elimI i =
                  if i >= n then ()
                  else
                    let
                      val ri = Array.sub (h, i)
                      val mik = Array.sub (ri, k)
                    in
                      if mik = zeroI then elimI (i + 1)
                      else
                        let
                          val f = IntInf.mod (IntInf.* (mik, invP), p)
                          fun subRow j =
                            if j >= n then ()
                            else
                              let
                                val v = IntInf.- (Array.sub (ri, j),
                                                  IntInf.* (f, Array.sub (rKp1, j)))
                              in
                                Array.update (ri, j, IntInf.mod (v, p));
                                subRow (j + 1)
                              end
                          val () = Array.update (ri, k, zeroI)
                          val () = subRow (k + 1)
                          fun addCol r =
                            if r >= n then ()
                            else
                              let
                                val rr = Array.sub (h, r)
                                val v = IntInf.+ (Array.sub (rr, k + 1),
                                                  IntInf.* (f, Array.sub (rr, i)))
                              in
                                Array.update (rr, k + 1, IntInf.mod (v, p));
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

  fun charPolyModPrime (n : int, a : t, p : IntInf.int) : IntInf.int vector =
    let
      val h = hessenbergModPrime (n, a, p)
      (* polys[k] is polynomial P_k(x) of degree k as length-(k+1) array *)
      val polys = Array.array (n + 1, Array.fromList [])
      val () = Array.update (polys, 0, Array.fromList [oneI])
      fun build k =
        if k > n then ()
        else
          let
            val m = k - 1
            val pk = Array.array (k + 1, zeroI)
            val pPrev = Array.sub (polys, m)
            val hm = Array.sub (h, m)
            val hmm = Array.sub (hm, m)
            (* pk = (x - hmm) * pPrev *)
            fun mulTerm j =
              if j > m then ()
              else
                let
                  val cj = Array.sub (pPrev, j)
                in
                  Array.update (pk, j + 1, IntInf.mod (IntInf.+ (Array.sub (pk, j + 1), cj), p));
                  Array.update (pk, j, IntInf.mod (IntInf.- (Array.sub (pk, j), IntInf.* (hmm, cj)), p));
                  mulTerm (j + 1)
                end
            val () = mulTerm 0
            fun subLoops (i, subProd) =
              if i < 0 then ()
              else
                let
                  val newProd = IntInf.mod (IntInf.* (subProd, Array.sub (Array.sub (h, i + 1), i)), p)
                  val him = Array.sub (Array.sub (h, i), m)
                  val coeff = IntInf.mod (IntInf.* (him, newProd), p)
                  val pi = Array.sub (polys, i)
                  fun subPoly j =
                    if j > i then ()
                    else
                      let
                        val v = IntInf.- (Array.sub (pk, j), IntInf.* (coeff, Array.sub (pi, j)))
                      in
                        Array.update (pk, j, IntInf.mod (v, p));
                        subPoly (j + 1)
                      end
                in
                  if coeff <> zeroI then subPoly 0 else ();
                  subLoops (i - 1, newProd)
                end
            val () = subLoops (m - 1, oneI)
          in
            Array.update (polys, k, pk);
            build (k + 1)
          end
      val () = build 1
    in
      Array.vector (Array.sub (polys, n))
    end

  fun charPoly (a : t) : IntPoly.t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.charPoly", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then IntPoly.one
        else if n = 1 then IntPoly.fromCoeffs (Vector.fromList [IntInf.~ (sub (a, 0, 0)), oneI])
        else
          let
            fun rowNormCeil row =
              let
                val sq = Vector.foldl (fn (x, acc) => IntInf.+ (acc, IntInf.* (x, x))) zeroI row
                val (s, rem) = MathBits.sqrtInt sq
                val ceilS = if rem = zeroI then s else IntInf.+ (s, oneI)
              in
                IntInf.max (oneI, ceilS)
              end
            val prodNorm =
              Vector.foldl (fn (row, acc) => IntInf.* (acc, rowNormCeil row)) oneI (#rows a)
            val bound = IntInf.<< (prodNorm, Word.fromInt n)
            val twoBound = IntInf.* (twoI, bound)
            val acc = Array.array (n + 1, zeroI)
            val startP = IntInf.fromInt 1073741827
            fun loop (p, modProd) =
              if IntInf.> (modProd, twoBound) then
                IntPoly.fromCoeffs (Vector.tabulate (n + 1, fn i =>
                  centerLift (Array.sub (acc, i), modProd)))
              else
                let
                  val cp = charPolyModPrime (n, a, p)
                  val invM = invModPrime (modProd, p)
                  fun upd i =
                    if i > n then ()
                    else
                      let
                        val cur = Array.sub (acc, i)
                        val r = Vector.sub (cp, i)
                        val k = IntInf.mod (IntInf.* (IntInf.- (r, cur), invM), p)
                      in
                        Array.update (acc, i, IntInf.+ (cur, IntInf.* (modProd, k)));
                        upd (i + 1)
                      end
                  val () = upd 0
                  val nextP = Prime.nextPrime (IntInf.+ (p, twoI))
                in
                  loop (nextP, IntInf.* (modProd, p))
                end
          in
            loop (startP, oneI)
          end
      end

  (* ---- Minimal polynomial via rational Krylov cyclic subspaces ---- *)

  fun minPoly (a : t) : IntPoly.t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.minPoly", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then IntPoly.one
        else
          let
            val qMat = Vector.map (Vector.map Rational.fromIntInf) (#rows a)
            fun matVec (v : Rational.t vector) : Rational.t vector =
              Vector.tabulate (n, fn i =>
                let
                  val row = Vector.sub (qMat, i)
                  fun dot (j, acc) =
                    if j >= n then acc
                    else dot (j + 1, Rational.+ (acc, Rational.* (Vector.sub (row, j), Vector.sub (v, j))))
                in
                  dot (0, Rational.zero)
                end)
            fun evalPolyVec (p : Rational.t vector, v : Rational.t vector) : Rational.t vector =
              let
                val d = Vector.length p - 1
              in
                if d < 0 then Vector.tabulate (n, fn _ => Rational.zero)
                else
                  let
                    val init = Vector.map (fn x => Rational.* (Vector.sub (p, d), x)) v
                    fun horner (k, acc) =
                      if k < 0 then acc
                      else
                        let
                          val aAcc = matVec acc
                          val ck = Vector.sub (p, k)
                        in
                          horner (k - 1, Vector.tabulate (n, fn i =>
                            Rational.+ (Vector.sub (aAcc, i), Rational.* (ck, Vector.sub (v, i)))))
                        end
                  in
                    horner (d - 1, init)
                  end
              end
            fun isZeroVec v = Vector.all Rational.isZero v
            fun mulPoly (p : Rational.t vector, q : Rational.t vector) : Rational.t vector =
              let
                val np = Vector.length p
                val nq = Vector.length q
              in
                if np = 0 orelse nq = 0 then Vector.fromList []
                else
                  let
                    val out = Array.array (np + nq - 1, Rational.zero)
                    fun outer i =
                      if i >= np then ()
                      else
                        let
                          val pi = Vector.sub (p, i)
                          fun inner j =
                            if j >= nq then ()
                            else
                              (Array.update (out, i + j,
                                 Rational.+ (Array.sub (out, i + j), Rational.* (pi, Vector.sub (q, j))));
                               inner (j + 1))
                        in
                          inner 0;
                          outer (i + 1)
                        end
                    val () = outer 0
                  in
                    Array.vector out
                  end
              end
            fun minPolyOfVec (w0 : Rational.t vector) : Rational.t vector =
              let
                (* Each basis item: (pivotCol, echelonVec[n], polyComb[deg+1]) *)
                fun loop (k, curV, basis : (int * Rational.t vector * Rational.t vector) list) =
                  let
                    val curComb = Vector.tabulate (k + 1, fn i =>
                      if i = k then Rational.one else Rational.zero)
                    val vArr = Array.tabulate (n, fn i => Vector.sub (curV, i))
                    val cArr = Array.tabulate (k + 1, fn i => Vector.sub (curComb, i))
                    fun reduce [] = ()
                      | reduce ((pivCol, bVec, bComb) :: rest) =
                          let
                            val f = Array.sub (vArr, pivCol)
                          in
                            if Rational.isZero f then reduce rest
                            else
                              let
                                fun updV i =
                                  if i >= n then ()
                                  else
                                    (Array.update (vArr, i,
                                       Rational.- (Array.sub (vArr, i), Rational.* (f, Vector.sub (bVec, i))));
                                     updV (i + 1))
                                fun updC i =
                                  if i >= Vector.length bComb then ()
                                  else
                                    (Array.update (cArr, i,
                                       Rational.- (Array.sub (cArr, i), Rational.* (f, Vector.sub (bComb, i))));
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
                      else if not (Rational.isZero (Array.sub (vArr, i))) then i
                      else findPiv (i + 1)
                    val piv = findPiv 0
                  in
                    if piv < 0 then
                      Array.vector cArr
                    else
                      let
                        val pv = Array.sub (vArr, piv)
                        val normV = Vector.tabulate (n, fn i => Rational./ (Array.sub (vArr, i), pv))
                        val normC = Vector.tabulate (k + 1, fn i => Rational./ (Array.sub (cArr, i), pv))
                        val nextV = matVec curV
                      in
                        loop (k + 1, nextV, basis @ [(piv, normV, normC)])
                      end
                  end
              in
                loop (0, w0, [])
              end
            fun step (i, curM : Rational.t vector) =
              if i >= n orelse Vector.length curM - 1 >= n then curM
              else
                let
                  val ei = Vector.tabulate (n, fn j => if j = i then Rational.one else Rational.zero)
                  val w = evalPolyVec (curM, ei)
                in
                  if isZeroVec w then step (i + 1, curM)
                  else
                    let
                      val gi = minPolyOfVec w
                    in
                      step (i + 1, mulPoly (curM, gi))
                    end
                end
            val resQ = step (0, Vector.fromList [Rational.one])
          in
            IntPoly.fromCoeffs (Vector.map Rational.num resQ)
          end
      end

  (* ---- Adjoint and Permanent ---- *)

  fun invRatMat (a : t) : Rational.t array array option =
    let
      val n = #r a
      val mat = Array.tabulate (n, fn i =>
        let val row = Vector.sub (#rows a, i) in
          Array.tabulate (2 * n, fn j =>
            if j < n then Rational.fromIntInf (Vector.sub (row, j))
            else if j - n = i then Rational.one
            else Rational.zero)
        end)
      fun swapRows (i, j) =
        if i = j then ()
        else
          let val tmp = Array.sub (mat, i)
          in Array.update (mat, i, Array.sub (mat, j)); Array.update (mat, j, tmp) end
      fun elim k =
        if k >= n then true
        else
          let
            fun findPiv i =
              if i >= n then ~1
              else if not (Rational.isZero (Array.sub (Array.sub (mat, i), k))) then i
              else findPiv (i + 1)
            val pi = findPiv k
          in
            if pi < 0 then false
            else
              let
                val () = swapRows (k, pi)
                val rk = Array.sub (mat, k)
                val piv = Array.sub (rk, k)
                fun scaleRow j =
                  if j >= 2 * n then ()
                  else (Array.update (rk, j, Rational./ (Array.sub (rk, j), piv)); scaleRow (j + 1))
                val () = scaleRow k
                fun updRow i =
                  if i >= n then ()
                  else if i = k then updRow (i + 1)
                  else
                    let
                      val ri = Array.sub (mat, i)
                      val f = Array.sub (ri, k)
                      fun updCol j =
                        if j >= 2 * n then ()
                        else
                          (Array.update (ri, j,
                             Rational.- (Array.sub (ri, j), Rational.* (f, Array.sub (rk, j))));
                           updCol (j + 1))
                    in
                      if not (Rational.isZero f) then updCol k else ();
                      updRow (i + 1)
                    end
              in
                updRow 0;
                elim (k + 1)
              end
          end
    in
      if elim 0 then
        SOME (Array.tabulate (n, fn i =>
          let val ri = Array.sub (mat, i) in
            Array.tabulate (n, fn j => Array.sub (ri, n + j))
          end))
      else NONE
    end

  fun adjoint (a : t) : t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.adjoint", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then zero (0, 0)
        else if n = 1 then identity 1
        else if n = 2 then
          fromRows (Vector.fromList [
            Vector.fromList [sub (a, 1, 1), IntInf.~ (sub (a, 0, 1))],
            Vector.fromList [IntInf.~ (sub (a, 1, 0)), sub (a, 0, 0)]
          ])
        else
          let
            val d = det a
          in
            if d <> zeroI then
              case invRatMat a of
                SOME invM =>
                  tabulate (n, n, fn (i, j) =>
                    Rational.num (Rational.* (Rational.fromIntInf d, Array.sub (Array.sub (invM, i), j))))
              | NONE => zero (n, n)
            else if rank a < n - 1 then
              zero (n, n)
            else
              let
                val cp = charPoly a
                fun horner (k, acc) =
                  if k < 1 then acc
                  else
                    let
                      val ck = IntPoly.coeff (cp, k)
                      val prod = mul (a, acc)
                      val next =
                        if ck = zeroI then prod
                        else add (prod, scale (ck, identity n))
                    in
                      horner (k - 1, next)
                    end
                val b = horner (n - 1, identity n)
              in
                if n mod 2 = 0 then neg b else b
              end
          end
      end

  fun permanent (a : t) : IntInf.int =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "IntMat.permanent", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then oneI
        else if n = 1 then sub (a, 0, 0)
        else if n > 20 then
          MathError.raiseError
            (MathError.Budget, "IntMat.permanent",
             "dimension " ^ Int.toString n ^ " exceeds permanent budget (max 20)")
        else
          let
            val colsA = Array.tabulate (n, fn j =>
              Array.tabulate (n, fn i => sub (a, i, j)))
            val rowSum = Array.tabulate (n, fn i =>
              Vector.foldl IntInf.+ zeroI (Vector.sub (#rows a, i)))
            val signs = Array.array (n - 1, true)
            fun prodRowSums () =
              let
                fun go (i, acc) =
                  if i >= n then acc
                  else
                    let val v = Array.sub (rowSum, i) in
                      if v = zeroI then zeroI else go (i + 1, IntInf.* (acc, v))
                    end
              in
                go (0, oneI)
              end
            val total = IntInf.toInt (IntInf.<< (oneI, Word.fromInt (n - 1)))
            fun ctz x =
              let
                fun go (w, k) = if w mod 2 = 1 then k else go (w div 2, k + 1)
              in
                go (x, 0)
              end
            fun step (k, curSign, acc) =
              if k >= total then acc
              else
                let
                  val bit = ctz k
                  val wasPos = Array.sub (signs, bit)
                  val () = Array.update (signs, bit, not wasPos)
                  val colB = Array.sub (colsA, bit)
                  fun upd i =
                    if i >= n then ()
                    else
                      let
                        val delta = IntInf.* (twoI, Array.sub (colB, i))
                        val cur = Array.sub (rowSum, i)
                        val nxt = if wasPos then IntInf.- (cur, delta) else IntInf.+ (cur, delta)
                      in
                        Array.update (rowSum, i, nxt);
                        upd (i + 1)
                      end
                  val () = upd 0
                  val nextSign = ~curSign
                  val p = prodRowSums ()
                  val acc' = if nextSign > 0 then IntInf.+ (acc, p) else IntInf.- (acc, p)
                in
                  step (k + 1, nextSign, acc')
                end
            val initP = prodRowSums ()
            val raw = step (1, 1, initP)
          in
            IntInf.quot (raw, IntInf.<< (oneI, Word.fromInt (n - 1)))
          end
      end

  (* ---- Hermite Normal Form (Row HNF default + explicit Column HNF helpers) ---- *)

  fun colHnfModCore (a : t, d : IntInf.int) : t =
    let
      val m = #r a
      val n = #c a
    in
      if m = 0 then zero (0, 0)
      else
        let
          (* H is column-major m x m: H[j][i] is entry (i, j) *)
          val hCols = Array.tabulate (m, fn j =>
            Array.tabulate (m, fn i => if i = j then d else zeroI))
          fun foldCol (vArr : IntInf.int array) : unit =
            let
              fun rowLoop i =
                if i < 0 then ()
                else
                  let
                    val vi = IntInf.mod (Array.sub (vArr, i), d)
                  in
                    Array.update (vArr, i, vi);
                    if vi = zeroI then rowLoop (i - 1)
                    else
                      let
                        val hCol = Array.sub (hCols, i)
                        val hii = Array.sub (hCol, i)
                        val (q0, r0) = IntInf.divMod (vi, hii)
                      in
                        if r0 = zeroI then
                          let
                            fun subRows k =
                              if k > i then ()
                              else
                                (Array.update (vArr, k,
                                   IntInf.mod (IntInf.- (Array.sub (vArr, k),
                                                         IntInf.* (q0, Array.sub (hCol, k))), d));
                                 subRows (k + 1))
                          in
                            subRows 0;
                            rowLoop (i - 1)
                          end
                        else
                          let
                            val {g, u, v} = extGcdInf (hii, r0)
                            val q1 = IntInf.quot (hii, g)
                            val q2 = IntInf.quot (r0, g)
                            fun updRows k =
                              if k > i then ()
                              else if k = i then
                                (Array.update (hCol, i, g);
                                 Array.update (vArr, i, zeroI);
                                 updRows (k + 1))
                              else
                                let
                                  val hk = Array.sub (hCol, k)
                                  val vk = IntInf.mod (IntInf.- (Array.sub (vArr, k),
                                                                 IntInf.* (q0, hk)), d)
                                  val hk' = IntInf.mod (IntInf.+ (IntInf.* (u, hk), IntInf.* (v, vk)), d)
                                  val vk' = IntInf.mod (IntInf.- (IntInf.* (q2, hk), IntInf.* (q1, vk)), d)
                                in
                                  Array.update (hCol, k, hk');
                                  Array.update (vArr, k, vk');
                                  updRows (k + 1)
                                end
                          in
                            updRows 0;
                            rowLoop (i - 1)
                          end
                      end
                  end
            in
              rowLoop (m - 1)
            end
          fun colLoop j =
            if j >= n then ()
            else
              let
                val vArr = Array.tabulate (m, fn i =>
                  IntInf.mod (Vector.sub (Vector.sub (#rows a, i), j), d))
              in
                foldCol vArr;
                colLoop (j + 1)
              end
          val () = colLoop 0
          fun reduceRow i =
            if i < 0 then ()
            else
              let
                val ci = Array.sub (hCols, i)
                val diag = Array.sub (ci, i)
                fun reduceCol j =
                  if j >= m then ()
                  else
                    let
                      val cj = Array.sub (hCols, j)
                      val q = IntInf.div (Array.sub (cj, i), diag)
                      fun subRows k =
                        if k > i then ()
                        else
                          (Array.update (cj, k,
                             IntInf.- (Array.sub (cj, k), IntInf.* (q, Array.sub (ci, k))));
                           subRows (k + 1))
                    in
                      if q <> zeroI then subRows 0 else ();
                      reduceCol (j + 1)
                    end
              in
                reduceCol (i + 1);
                reduceRow (i - 1)
              end
          val () = reduceRow (m - 2)
        in
          tabulate (m, m, fn (i, j) => Array.sub (Array.sub (hCols, j), i))
        end
    end

  fun colHnfInternal (a : t, withU : bool) : {h : t, u : t, nzCount : int} =
    let
      val m = #r a
      val n = #c a
      val wCols = Array.tabulate (n, fn j =>
        Array.tabulate (m, fn i => Vector.sub (Vector.sub (#rows a, i), j)))
      val uCols =
        if withU then
          Array.tabulate (n, fn j =>
            Array.tabulate (n, fn i => if i = j then oneI else zeroI))
        else Array.fromList []
      fun negateCol j =
        let
          val wc = Array.sub (wCols, j)
          fun negW i = if i >= m then () else (Array.update (wc, i, IntInf.~ (Array.sub (wc, i))); negW (i + 1))
          val () = negW 0
        in
          if withU then
            let
              val uc = Array.sub (uCols, j)
              fun negU i = if i >= n then () else (Array.update (uc, i, IntInf.~ (Array.sub (uc, i))); negU (i + 1))
            in
              negU 0
            end
          else ()
        end
      fun swapCols (j1, j2) =
        if j1 = j2 then ()
        else
          let
            val tmpW = Array.sub (wCols, j1)
            val () = Array.update (wCols, j1, Array.sub (wCols, j2))
            val () = Array.update (wCols, j2, tmpW)
          in
            if withU then
              let
                val tmpU = Array.sub (uCols, j1)
              in
                Array.update (uCols, j1, Array.sub (uCols, j2));
                Array.update (uCols, j2, tmpU)
              end
            else ()
          end
      fun addMulCol (dst, src, factor) =
        if factor = zeroI then ()
        else
          let
            val wd = Array.sub (wCols, dst)
            val ws = Array.sub (wCols, src)
            fun updW i =
              if i >= m then ()
              else (Array.update (wd, i, IntInf.+ (Array.sub (wd, i), IntInf.* (factor, Array.sub (ws, i))));
                    updW (i + 1))
            val () = updW 0
          in
            if withU then
              let
                val ud = Array.sub (uCols, dst)
                val us = Array.sub (uCols, src)
                fun updU i =
                  if i >= n then ()
                  else (Array.update (ud, i, IntInf.+ (Array.sub (ud, i), IntInf.* (factor, Array.sub (us, i))));
                        updU (i + 1))
              in
                updU 0
              end
            else ()
          end
      fun reduceRow (i, colLim) =
        if i < 0 orelse colLim < 0 then colLim
        else
          let
            fun gcdPhase () =
              let
                fun scanMin (j, best) =
                  if j > colLim then best
                  else
                    let val v = IntInf.abs (Array.sub (Array.sub (wCols, j), i)) in
                      if v = zeroI then scanMin (j + 1, best)
                      else
                        case best of
                          NONE => scanMin (j + 1, SOME (j, v))
                        | SOME (_, bv) =>
                            if IntInf.< (v, bv) then scanMin (j + 1, SOME (j, v))
                            else scanMin (j + 1, best)
                    end
              in
                case scanMin (0, NONE) of
                  NONE => ~1
                | SOME (p, _) =>
                    let
                      val () =
                        if IntInf.< (Array.sub (Array.sub (wCols, p), i), zeroI) then negateCol p else ()
                      val piv = Array.sub (Array.sub (wCols, p), i)
                      fun reduceOthers (j, changed) =
                        if j > colLim then changed
                        else if j = p then reduceOthers (j + 1, changed)
                        else
                          let val v = Array.sub (Array.sub (wCols, j), i) in
                            if v = zeroI then reduceOthers (j + 1, changed)
                            else
                              let val q = IntInf.div (v, piv) in
                                addMulCol (j, p, IntInf.~ q);
                                reduceOthers (j + 1, true)
                              end
                          end
                    in
                      if reduceOthers (0, false) then gcdPhase () else p
                    end
              end
            val p = gcdPhase ()
          in
            if p < 0 then
              reduceRow (i - 1, colLim)
            else
              let
                val () = swapCols (p, colLim)
                val piv = Array.sub (Array.sub (wCols, colLim), i)
                fun reduceRight j =
                  if j >= n then ()
                  else
                    let
                      val v = Array.sub (Array.sub (wCols, j), i)
                      val q = IntInf.div (v, piv)
                    in
                      if q <> zeroI then addMulCol (j, colLim, IntInf.~ q) else ();
                      reduceRight (j + 1)
                    end
                val () = reduceRight (colLim + 1)
              in
                reduceRow (i - 1, colLim - 1)
              end
          end
      val finalLim = reduceRow (m - 1, n - 1)
      val nzCount = n - 1 - finalLim
      val h = tabulate (m, n, fn (i, j) => Array.sub (Array.sub (wCols, j), i))
      val u =
        if withU then tabulate (n, n, fn (i, j) => Array.sub (Array.sub (uCols, j), i))
        else zero (0, 0)
    in
      {h = h, u = u, nzCount = nzCount}
    end

  fun colHnfWithTransform (a : t) : {h : t, u : t} =
    let
      val {h, u, ...} = colHnfInternal (a, true)
    in
      {h = h, u = u}
    end

  fun colHnf (a : t) : t =
    let
      val m = #r a
      val n = #c a
    in
      if m = 0 orelse n = 0 then zero (m, 0)
      else
        let
          val d = if n >= m then detInt a else zeroI
        in
          if d <> zeroI then colHnfModCore (a, d)
          else
            let
              val {h, nzCount, ...} = colHnfInternal (a, false)
              val off = n - nzCount
            in
              tabulate (m, nzCount, fn (i, j) => sub (h, i, off + j))
            end
        end
    end

  (* Modular row HNF of [a; d * I_n] (upper-triangular n x n, positive pivots, entries above pivots in [0, pivot)) *)
  fun rowHnfModCore (a : t, d : IntInf.int) : t =
    let
      val m = #r a
      val n = #c a
    in
      if n = 0 then zero (0, 0)
      else
        let
          val hRows = Array.tabulate (n, fn i =>
            Array.tabulate (n, fn j => if i = j then d else zeroI))
          fun foldRow (vArr : IntInf.int array) : unit =
            let
              fun colLoop j =
                if j >= n then ()
                else
                  let
                    val vj = IntInf.mod (Array.sub (vArr, j), d)
                  in
                    Array.update (vArr, j, vj);
                    if vj = zeroI then colLoop (j + 1)
                    else
                      let
                        val hRow = Array.sub (hRows, j)
                        val hjj = Array.sub (hRow, j)
                        val (q0, r0) = IntInf.divMod (vj, hjj)
                      in
                        if r0 = zeroI then
                          let
                            fun subCols k =
                              if k >= n then ()
                              else
                                (Array.update (vArr, k,
                                   IntInf.mod (IntInf.- (Array.sub (vArr, k),
                                                         IntInf.* (q0, Array.sub (hRow, k))), d));
                                 subCols (k + 1))
                          in
                            subCols j;
                            colLoop (j + 1)
                          end
                        else
                          let
                            val {g, u, v} = extGcdInf (hjj, r0)
                            val q1 = IntInf.quot (hjj, g)
                            val q2 = IntInf.quot (r0, g)
                            fun updCols k =
                              if k >= n then ()
                              else if k = j then
                                (Array.update (hRow, j, g);
                                 Array.update (vArr, j, zeroI);
                                 updCols (k + 1))
                              else
                                let
                                  val hk = Array.sub (hRow, k)
                                  val vk = IntInf.mod (IntInf.- (Array.sub (vArr, k),
                                                                 IntInf.* (q0, hk)), d)
                                  val hk' = IntInf.mod (IntInf.+ (IntInf.* (u, hk), IntInf.* (v, vk)), d)
                                  val vk' = IntInf.mod (IntInf.- (IntInf.* (q2, hk), IntInf.* (q1, vk)), d)
                                in
                                  Array.update (hRow, k, hk');
                                  Array.update (vArr, k, vk');
                                  updCols (k + 1)
                                end
                          in
                            updCols j;
                            colLoop (j + 1)
                          end
                      end
                  end
            in
              colLoop 0
            end
          fun rowLoop i =
            if i >= m then ()
            else
              let
                val src = Vector.sub (#rows a, i)
                val vArr = Array.tabulate (n, fn j => IntInf.mod (Vector.sub (src, j), d))
              in
                foldRow vArr;
                rowLoop (i + 1)
              end
          val () = rowLoop 0
          (* Final canonical reduction of entries strictly above pivot j into [0, H[j, j]) *)
          fun reduceCol j =
            if j >= n then ()
            else
              let
                val rj = Array.sub (hRows, j)
                val diag = Array.sub (rj, j)
                fun reduceRow i =
                  if i >= j then ()
                  else
                    let
                      val ri = Array.sub (hRows, i)
                      val q = IntInf.div (Array.sub (ri, j), diag)
                      fun subCols k =
                        if k >= n then ()
                        else
                          (Array.update (ri, k,
                             IntInf.- (Array.sub (ri, k), IntInf.* (q, Array.sub (rj, k))));
                           subCols (k + 1))
                    in
                      if q <> zeroI then subCols j else ();
                      reduceRow (i + 1)
                    end
              in
                reduceRow 0;
                reduceCol (j + 1)
              end
          val () = reduceCol 1
        in
          fromArray2 (n, n, hRows)
        end
    end

  fun hnfMod (a : t, detMultiple : IntInf.int) : t =
    if IntInf.<= (detMultiple, zeroI) then
      MathError.raiseError (MathError.Domain, "IntMat.hnfMod", "detMultiple must be > 0")
    else if #c a = 0 then zero (0, 0)
    else if #r a < #c a orelse rank a < #c a then
      MathError.raiseError (MathError.Singular, "IntMat.hnfMod", "matrix does not have full column rank")
    else
      rowHnfModCore (a, detMultiple)

  fun hnfModId (a : t, d : IntInf.int) : t =
    if IntInf.<= (d, zeroI) then
      MathError.raiseError (MathError.Domain, "IntMat.hnfModId", "modulus d must be > 0")
    else
      rowHnfModCore (a, d)

  fun rowHnfInternal (a : t, withT : bool) : {h : t, t : t, nzCount : int} =
    let
      val m = #r a
      val n = #c a
      val wRows = toArray2 a
      val tRows =
        if withT then
          Array.tabulate (m, fn i =>
            Array.tabulate (m, fn j => if i = j then oneI else zeroI))
        else Array.fromList []
      fun negateRow i =
        let
          val wr = Array.sub (wRows, i)
          fun negW j = if j >= n then () else (Array.update (wr, j, IntInf.~ (Array.sub (wr, j))); negW (j + 1))
          val () = negW 0
        in
          if withT then
            let
              val tr = Array.sub (tRows, i)
              fun negT j = if j >= m then () else (Array.update (tr, j, IntInf.~ (Array.sub (tr, j))); negT (j + 1))
            in
              negT 0
            end
          else ()
        end
      fun swapRows (i1, i2) =
        if i1 = i2 then ()
        else
          let
            val tmpW = Array.sub (wRows, i1)
            val () = Array.update (wRows, i1, Array.sub (wRows, i2))
            val () = Array.update (wRows, i2, tmpW)
          in
            if withT then
              let
                val tmpT = Array.sub (tRows, i1)
              in
                Array.update (tRows, i1, Array.sub (tRows, i2));
                Array.update (tRows, i2, tmpT)
              end
            else ()
          end
      fun addMulRow (dst, src, factor) =
        if factor = zeroI then ()
        else
          let
            val wd = Array.sub (wRows, dst)
            val ws = Array.sub (wRows, src)
            fun updW j =
              if j >= n then ()
              else (Array.update (wd, j, IntInf.+ (Array.sub (wd, j), IntInf.* (factor, Array.sub (ws, j))));
                    updW (j + 1))
            val () = updW 0
          in
            if withT then
              let
                val td = Array.sub (tRows, dst)
                val ts = Array.sub (tRows, src)
                fun updT j =
                  if j >= m then ()
                  else (Array.update (td, j, IntInf.+ (Array.sub (td, j), IntInf.* (factor, Array.sub (ts, j))));
                        updT (j + 1))
              in
                updT 0
              end
            else ()
          end
      fun reduceCol (j, rowIdx) =
        if j >= n orelse rowIdx >= m then rowIdx
        else
          let
            fun gcdPhase () =
              let
                fun scanMin (i, best) =
                  if i >= m then best
                  else
                    let val v = IntInf.abs (Array.sub (Array.sub (wRows, i), j)) in
                      if v = zeroI then scanMin (i + 1, best)
                      else
                        case best of
                          NONE => scanMin (i + 1, SOME (i, v))
                        | SOME (_, bv) =>
                            if IntInf.< (v, bv) then scanMin (i + 1, SOME (i, v))
                            else scanMin (i + 1, best)
                    end
              in
                case scanMin (rowIdx, NONE) of
                  NONE => ~1
                | SOME (p, _) =>
                    let
                      val () =
                        if IntInf.< (Array.sub (Array.sub (wRows, p), j), zeroI) then negateRow p else ()
                      val piv = Array.sub (Array.sub (wRows, p), j)
                      fun reduceOthers (i, changed) =
                        if i >= m then changed
                        else if i = p then reduceOthers (i + 1, changed)
                        else
                          let val v = Array.sub (Array.sub (wRows, i), j) in
                            if v = zeroI then reduceOthers (i + 1, changed)
                            else
                              let val q = IntInf.div (v, piv) in
                                addMulRow (i, p, IntInf.~ q);
                                reduceOthers (i + 1, true)
                              end
                          end
                    in
                      if reduceOthers (rowIdx, false) then gcdPhase () else p
                    end
              end
            val p = gcdPhase ()
          in
            if p < 0 then
              reduceCol (j + 1, rowIdx)
            else
              let
                val () = swapRows (p, rowIdx)
                val piv = Array.sub (Array.sub (wRows, rowIdx), j)
                fun reduceAbove i =
                  if i >= rowIdx then ()
                  else
                    let
                      val v = Array.sub (Array.sub (wRows, i), j)
                      val q = IntInf.div (v, piv)
                    in
                      if q <> zeroI then addMulRow (i, rowIdx, IntInf.~ q) else ();
                      reduceAbove (i + 1)
                    end
                val () = reduceAbove 0
              in
                reduceCol (j + 1, rowIdx + 1)
              end
          end
      val nzCount = reduceCol (0, 0)
      val h = fromArray2 (m, n, wRows)
      val t = if withT then fromArray2 (m, m, tRows) else zero (0, 0)
    in
      {h = h, t = t, nzCount = nzCount}
    end

  fun hnfWithTransform (a : t) : {h : t, t : t} =
    let
      val {h, t, ...} = rowHnfInternal (a, true)
    in
      {h = h, t = t}
    end

  fun hnf (a : t) : t =
    let
      val m = #r a
      val n = #c a
    in
      if m = 0 orelse n = 0 then zero (m, n)
      else
        let
          val d = if m >= n then detInt (transpose a) else zeroI
        in
          if d <> zeroI then
            let
              val hTop = rowHnfModCore (a, d)
            in
              if m = n then hTop
              else
                tabulate (m, n, fn (i, j) =>
                  if i < n then sub (hTop, i, j) else zeroI)
            end
          else
            #h (rowHnfInternal (a, false))
        end
    end

  (* ---- Smith Normal Form ---- *)

  fun snfInternal (a : t, withUV : bool) : {u : t, v : t, d : IntInf.int vector} =
    let
      val m = #r a
      val n = #c a
      val k = Int.min (m, n)
    in
      if k = 0 then
        {u = if withUV then identity m else zero (0, 0),
         v = if withUV then identity n else zero (0, 0),
         d = Vector.fromList []}
      else
        let
          val w = toArray2 a
          val uArr =
            if withUV then Array.tabulate (m, fn i => Array.tabulate (m, fn j => if i = j then oneI else zeroI))
            else Array.fromList []
          val vArr =
            if withUV then Array.tabulate (n, fn i => Array.tabulate (n, fn j => if i = j then oneI else zeroI))
            else Array.fromList []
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
          fun negateRow (arr, numC, r) =
            let
              val rr = Array.sub (arr, r)
              fun go j = if j >= numC then () else (Array.update (rr, j, IntInf.~ (Array.sub (rr, j))); go (j + 1))
            in
              go 0
            end
          fun addMulRow (arr, numC, dst, src, f) =
            if f = zeroI then ()
            else
              let
                val rd = Array.sub (arr, dst)
                val rs = Array.sub (arr, src)
                fun go j =
                  if j >= numC then ()
                  else (Array.update (rd, j, IntInf.+ (Array.sub (rd, j), IntInf.* (f, Array.sub (rs, j))));
                        go (j + 1))
              in
                go 0
              end
          fun addMulCol (arr, numR, dst, src, f) =
            if f = zeroI then ()
            else
              let
                fun go i =
                  if i >= numR then ()
                  else
                    let val ri = Array.sub (arr, i) in
                      Array.update (ri, dst, IntInf.+ (Array.sub (ri, dst), IntInf.* (f, Array.sub (ri, src))));
                      go (i + 1)
                    end
              in
                go 0
              end
          fun combineRows (arr, numC, r1, r2, u, v, negB, aCoeff) =
            (* r1' = u*r1 + v*r2, r2' = negB*r1 + aCoeff*r2 *)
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
                    Array.update (row1, j, IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)));
                    Array.update (row2, j, IntInf.+ (IntInf.* (negB, x), IntInf.* (aCoeff, y)));
                    go (j + 1)
                  end
            in
              go 0
            end
          fun combineCols (arr, numR, c1, c2, u, v, negB, aCoeff) =
            (* c1' = u*c1 + v*c2, c2' = negB*c1 + aCoeff*c2 *)
            let
              fun go i =
                if i >= numR then ()
                else
                  let
                    val ri = Array.sub (arr, i)
                    val x = Array.sub (ri, c1)
                    val y = Array.sub (ri, c2)
                  in
                    Array.update (ri, c1, IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)));
                    Array.update (ri, c2, IntInf.+ (IntInf.* (negB, x), IntInf.* (aCoeff, y)));
                    go (i + 1)
                  end
            in
              go 0
            end
          fun doSwapRows (r1, r2) =
            (swapRows (w, r1, r2); if withUV then swapRows (uArr, r1, r2) else ())
          fun doSwapCols (c1, c2) =
            (swapCols (w, m, c1, c2); if withUV then swapCols (vArr, n, c1, c2) else ())
          fun doNegRow r =
            (negateRow (w, n, r); if withUV then negateRow (uArr, m, r) else ())
          fun doAddMulRow (dst, src, f) =
            (addMulRow (w, n, dst, src, f); if withUV then addMulRow (uArr, m, dst, src, f) else ())
          fun doAddMulCol (dst, src, f) =
            (addMulCol (w, m, dst, src, f); if withUV then addMulCol (vArr, n, dst, src, f) else ())
          fun doCombineRows (r1, r2, u, v, negB, aCoeff) =
            (combineRows (w, n, r1, r2, u, v, negB, aCoeff);
             if withUV then combineRows (uArr, m, r1, r2, u, v, negB, aCoeff) else ())
          fun doCombineCols (c1, c2, u, v, negB, aCoeff) =
            (combineCols (w, m, c1, c2, u, v, negB, aCoeff);
             if withUV then combineCols (vArr, n, c1, c2, u, v, negB, aCoeff) else ())

          fun findMinNz t =
            let
              fun scanR (i, best) =
                if i >= m then best
                else
                  let
                    val ri = Array.sub (w, i)
                    fun scanC (j, b) =
                      if j >= n then b
                      else
                        let val av = IntInf.abs (Array.sub (ri, j)) in
                          if av = zeroI then scanC (j + 1, b)
                          else
                            case b of
                              NONE => scanC (j + 1, SOME (i, j, av))
                            | SOME (_, _, bv) =>
                                if IntInf.< (av, bv) then scanC (j + 1, SOME (i, j, av))
                                else scanC (j + 1, b)
                        end
                  in
                    scanR (i + 1, scanC (t, best))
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
                    if x = zeroI then clearCol (i + 1)
                    else
                      let val (q, r) = IntInf.quotRem (x, p) in
                        if r = zeroI then
                          (doAddMulRow (i, t, IntInf.~ q); clearCol (i + 1))
                        else
                          let
                            val {g, u, v} = extGcdInf (p, x)
                            val aC = IntInf.quot (p, g)
                            val bC = IntInf.quot (x, g)
                          in
                            doCombineRows (t, i, u, v, IntInf.~ bC, aC);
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
                    if x = zeroI then clearRow (j + 1)
                    else
                      let val (q, r) = IntInf.quotRem (x, p) in
                        if r = zeroI then
                          (doAddMulCol (j, t, IntInf.~ q); clearRow (j + 1))
                        else
                          let
                            val {g, u, v} = extGcdInf (p, x)
                            val aC = IntInf.quot (p, g)
                            val bC = IntInf.quot (x, g)
                          in
                            doCombineCols (t, j, u, v, IntInf.~ bC, aC);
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
                    else if Array.sub (Array.sub (w, i), t) <> zeroI then true
                    else hasNzCol (i + 1)
                in
                  if cChanged orelse rChanged orelse hasNzCol (t + 1) then loopClear ()
                  else ()
                end
              val () = loopClear ()
              val () =
                if IntInf.< (Array.sub (Array.sub (w, t), t), zeroI) then doNegRow t else ()
              val p = Array.sub (Array.sub (w, t), t)
              fun findNonDiv i =
                if i >= m then NONE
                else
                  let
                    val ri = Array.sub (w, i)
                    fun scan j =
                      if j >= n then NONE
                      else if IntInf.rem (Array.sub (ri, j), p) <> zeroI then SOME i
                      else scan (j + 1)
                  in
                    case scan (t + 1) of
                      NONE => findNonDiv (i + 1)
                    | someI => someI
                  end
            in
              case findNonDiv (t + 1) of
                NONE => ()
              | SOME i =>
                  (doAddMulRow (t, i, oneI);
                   eliminateStep t)
            end

          fun loopT t =
            if t >= k then ()
            else
              case findMinNz t of
                NONE => ()
              | SOME (pi, pj, _) =>
                  (doSwapRows (t, pi);
                   doSwapCols (t, pj);
                   if IntInf.< (Array.sub (Array.sub (w, t), t), zeroI) then doNegRow t else ();
                   eliminateStep t;
                   loopT (t + 1))
          val () = loopT 0

          (* Ascending Smith order: d_0 | d_1 | ... | d_{r-1} > 0 followed by zeros *)
          val dVec = Vector.tabulate (k, fn i => Array.sub (Array.sub (w, i), i))
          val uMat = if withUV then fromArray2 (m, m, uArr) else zero (0, 0)
          val vMat = if withUV then fromArray2 (n, n, vArr) else zero (0, 0)
        in
          {u = uMat, v = vMat, d = dVec}
        end
    end

  fun snf (a : t) : IntInf.int vector =
    let
      val m = #r a
      val n = #c a
      val k = Int.min (m, n)
    in
      if k = 0 then Vector.fromList []
      else
        let
          val aWork =
            if m > 2 * n andalso n > 0 then
              let val h = hnf a in
                tabulate (n, n, fn (i, j) => sub (h, i, j))
              end
            else if n > 2 * m andalso m > 0 then
              colHnf a
            else a
          val {d, ...} = snfInternal (aWork, false)
          val lenD = Vector.length d
        in
          if lenD = k then d
          else
            Vector.tabulate (k, fn i =>
              if i < lenD then Vector.sub (d, i) else zeroI)
        end
    end

  fun elementaryDivisors (a : t) : IntInf.int list =
    let
      val d = snf a
      val len = Vector.length d
      fun collect (i, acc) =
        if i >= len then List.rev acc
        else
          let val x = Vector.sub (d, i) in
            if IntInf.> (x, zeroI) then collect (i + 1, x :: acc)
            else collect (i + 1, acc)
          end
    in
      collect (0, [])
    end

  fun snfWithTransforms (a : t) : {u : t, v : t, d : IntInf.int vector} =
    snfInternal (a, true)

  fun snfRank (d : IntInf.int vector, rankOpt : int option) : int =
    let
      val len = Vector.length d
      fun countNonOnes (lo, hi) =
        let
          fun go (i, acc) =
            if i >= hi then acc
            else
              let val acc' = if Vector.sub (d, i) = oneI then acc else acc + 1 in
                go (i + 1, acc')
              end
        in
          go (lo, 0)
        end
    in
      case rankOpt of
        NONE => countNonOnes (0, len)
      | SOME r =>
          if r < 0 then
            MathError.raiseError (MathError.Domain, "IntMat.snfRank", "rank must be >= 0")
          else if r >= len then
            (r - len) + countNonOnes (0, len)
          else
            countNonOnes (len - r, len)
    end

  (* ---- Exact integer LLL (Cohen Algorithm 2.6.7) and kerInt ---- *)

  fun lllCols (nRows : int, colsList : IntInf.int vector list) : IntInf.int vector vector =
    let
      val k = List.length colsList
    in
      if k <= 1 then Vector.fromList colsList
      else
        let
          val colsVec = Vector.fromList colsList
          val b = Array.tabulate (k, fn j =>
            let val col = Vector.sub (colsVec, j) in
              Array.tabulate (nRows, fn i => Vector.sub (col, i))
            end)
          fun dotCol (i, j) =
            let
              val bi = Array.sub (b, i)
              val bj = Array.sub (b, j)
              fun go (r, acc) =
                if r >= nRows then acc
                else go (r + 1, IntInf.+ (acc, IntInf.* (Array.sub (bi, r), Array.sub (bj, r))))
            in
              go (0, zeroI)
            end
          val d = Array.array (k + 1, oneI)
          val lam = Array.tabulate (k, fn _ => Array.array (k, zeroI))
          fun initGS i =
            if i >= k then ()
            else
              let
                fun loopJ j =
                  if j > i then ()
                  else
                    let
                      fun inner (l, u) =
                        if l >= j then u
                        else
                          let
                            val num = IntInf.- (IntInf.* (Array.sub (d, l + 1), u),
                                                IntInf.* (Array.sub (Array.sub (lam, i), l),
                                                          Array.sub (Array.sub (lam, j), l)))
                          in
                            inner (l + 1, IntInf.quot (num, Array.sub (d, l)))
                          end
                      val uFinal = inner (0, dotCol (i, j))
                    in
                      if j < i then Array.update (Array.sub (lam, i), j, uFinal)
                      else Array.update (d, i + 1, uFinal);
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                initGS (i + 1)
              end
          val () = initGS 0
          fun redi (kIdx, l) =
            let
              val lamKL = Array.sub (Array.sub (lam, kIdx), l)
              val dLp1 = Array.sub (d, l + 1)
            in
              if IntInf.> (IntInf.* (twoI, IntInf.abs lamKL), dLp1) then
                let
                  val q = roundDiv (lamKL, dLp1)
                  val bk = Array.sub (b, kIdx)
                  val bl = Array.sub (b, l)
                  fun subB r =
                    if r >= nRows then ()
                    else (Array.update (bk, r, IntInf.- (Array.sub (bk, r), IntInf.* (q, Array.sub (bl, r))));
                          subB (r + 1))
                  val () = subB 0
                  val lamK = Array.sub (lam, kIdx)
                  val lamL = Array.sub (lam, l)
                  val () = Array.update (lamK, l, IntInf.- (lamKL, IntInf.* (q, dLp1)))
                  fun updLam i =
                    if i >= l then ()
                    else
                      (Array.update (lamK, i, IntInf.- (Array.sub (lamK, i), IntInf.* (q, Array.sub (lamL, i))));
                       updLam (i + 1))
                in
                  updLam 0
                end
              else ()
            end
          fun swapi kIdx =
            let
              val tmpB = Array.sub (b, kIdx)
              val () = Array.update (b, kIdx, Array.sub (b, kIdx - 1))
              val () = Array.update (b, kIdx - 1, tmpB)
              val lamK = Array.sub (lam, kIdx)
              val lamKm1 = Array.sub (lam, kIdx - 1)
              fun swapPrev j =
                if j >= kIdx - 1 then ()
                else
                  let val t = Array.sub (lamK, j) in
                    Array.update (lamK, j, Array.sub (lamKm1, j));
                    Array.update (lamKm1, j, t);
                    swapPrev (j + 1)
                  end
              val () = swapPrev 0
              val lamVal = Array.sub (lamK, kIdx - 1)
              val dKm1 = Array.sub (d, kIdx - 1)
              val dK = Array.sub (d, kIdx)
              val dKp1 = Array.sub (d, kIdx + 1)
              val newDK = IntInf.quot (IntInf.+ (IntInf.* (dKp1, dKm1), IntInf.* (lamVal, lamVal)), dK)
              fun updRest i =
                if i >= k then ()
                else
                  let
                    val lamI = Array.sub (lam, i)
                    val t = Array.sub (lamI, kIdx)
                    val likm1 = Array.sub (lamI, kIdx - 1)
                    val newLikm1 = IntInf.quot (IntInf.+ (IntInf.* (lamVal, likm1), IntInf.* (dKm1, t)), dK)
                    val newLik = IntInf.quot (IntInf.- (IntInf.* (dKp1, likm1), IntInf.* (lamVal, t)), dK)
                  in
                    Array.update (lamI, kIdx - 1, newLikm1);
                    Array.update (lamI, kIdx, newLik);
                    updRest (i + 1)
                  end
            in
              updRest (kIdx + 1);
              Array.update (d, kIdx, newDK)
            end
          val aLov = IntInf.fromInt 99
          val bLov = IntInf.fromInt 100
          fun mainLoop kIdx =
            if kIdx >= k then ()
            else
              let
                val () = redi (kIdx, kIdx - 1)
                val lamVal = Array.sub (Array.sub (lam, kIdx), kIdx - 1)
                val lhs = IntInf.* (bLov, IntInf.+ (IntInf.* (Array.sub (d, kIdx + 1), Array.sub (d, kIdx - 1)),
                                                    IntInf.* (lamVal, lamVal)))
                val rhs = IntInf.* (aLov, IntInf.* (Array.sub (d, kIdx), Array.sub (d, kIdx)))
              in
                if IntInf.< (lhs, rhs) then
                  (swapi kIdx;
                   mainLoop (Int.max (1, kIdx - 1)))
                else
                  let
                    fun redRest l =
                      if l < 0 then ()
                      else (redi (kIdx, l); redRest (l - 1))
                  in
                    redRest (kIdx - 2);
                    mainLoop (kIdx + 1)
                  end
              end
          val () = mainLoop 1
        in
          Vector.tabulate (k, fn j => Array.vector (Array.sub (b, j)))
        end
    end

  fun rightKerInt (a : t) : t =
    let
      val n = #c a
    in
      if n = 0 then zero (0, 0)
      else if #r a = 0 then identity n
      else
        let
          val {u, nzCount, ...} = colHnfInternal (a, true)
          val kDim = n - nzCount
        in
          if kDim = 0 then zero (n, 0)
          else
            let
              val rawCols = List.tabulate (kDim, fn j =>
                Vector.tabulate (n, fn i => sub (u, i, j)))
              val reduced = lllCols (n, rawCols)
            in
              fromCols reduced
            end
        end
    end

  fun kerInt (a : t) : t =
    let
      val m = #r a
    in
      if m = 0 then zero (0, 0)
      else if #c a = 0 then identity m
      else transpose (rightKerInt (transpose a))
    end

  (* ---- Row-lattice saturation (`saturate`) ---- *)

  fun saturate (a : t, p : IntInf.int) : t =
    let
      val m = #r a
      val n = #c a
    in
      if IntInf.< (p, IntInf.fromInt (~2)) then
        MathError.raiseError (MathError.Domain, "IntMat.saturate", "p must be >= ~2")
      else if IntInf.> (p, zeroI) andalso not (Prime.isPrime p) then
        MathError.raiseError (MathError.NotPrime, "IntMat.saturate", "p must be prime")
      else if m = 0 orelse n = 0 then zero (0, n)
      else if p = IntInf.fromInt (~1) then
        let
          val {h, nzCount, ...} = rowHnfInternal (a, false)
        in
          if nzCount = 0 then zero (0, n)
          else tabulate (nzCount, n, fn (i, j) => sub (h, i, j))
        end
      else
        let
          val {v, d, ...} = snfWithTransforms a
          val k = Vector.length d
          fun countNz i =
            if i >= k then k
            else if Vector.sub (d, i) = zeroI then i
            else countNz (i + 1)
          val r = countNz 0
        in
          if r = 0 then zero (0, n)
          else
            let
              val vInv =
                case invRatMat v of
                  SOME invM => invM
                | NONE => MathError.raiseError (MathError.Singular, "IntMat.saturate", "internal unimodular inverse failed")
              fun stripPrime (x, pr) =
                let
                  val (q, rem) = IntInf.quotRem (x, pr)
                in
                  if rem = zeroI then stripPrime (q, pr) else x
                end
              val rowsNew = Vector.tabulate (r, fn i =>
                let
                  val mult =
                    if p = zeroI orelse p = IntInf.fromInt (~2) then oneI
                    else stripPrime (Vector.sub (d, i), p)
                  val vRow = Array.sub (vInv, i)
                in
                  Vector.tabulate (n, fn j =>
                    IntInf.* (mult, Rational.num (Array.sub (vRow, j))))
                end)
            in
              hnf (fromRows rowsNew)
            end
        end
    end
end
