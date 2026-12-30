(* Exact dense rational linear algebra over `Q` (`Rational.t`) following Rune's
   global Magma/GAP row-vector convention: row-scaled `IntMat` determinant,
   exact Pfaffian, Gauss-Jordan and Dixon p-adic lifting solves (`solveOpt`
   for `X * A = B`, `solveRightOpt` for `A * X = B`), exact RREF with
   transform (`echelonForm`), left/right kernels (`ker`, `rightKer`), row/col
   spaces (`image`, `colSpace`), `inverseImage`, `imageCompl`, `intersect`,
   `supplement`, `directSum`, `kronecker`, upper Hessenberg reduction,
   `charPoly`, Krylov `minPoly`, and deterministic Frobenius, Primary Rational,
   and Jordan normal forms (`basis * A * basis^-1 = form`).

   Implements: RAT_MAT *)

structure RatMat :> RAT_MAT =
struct
  type t = {r : int, c : int, rows : Rational.t vector vector}

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Internal helpers ---- *)

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI else Rational.lcm (a, b)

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

  fun toArray2 (m : t) : Rational.t array array =
    Array.tabulate (#r m, fn i =>
      let val row = Vector.sub (#rows m, i) in
        Array.tabulate (#c m, fn j => Vector.sub (row, j))
      end)

  fun fromArray2 (r : int, c : int, arr : Rational.t array array) : t =
    {r = r, c = c, rows = Vector.tabulate (r, fn i => Array.vector (Array.sub (arr, i)))}

  fun zero (r : int, c : int) : t =
    let
      val () = MathBudget.checkMatrixDim (MathBudget.default, "RatMat.zero", r, c)
      val zRow = Vector.tabulate (c, fn _ => Rational.zero)
    in
      {r = r, c = c, rows = Vector.tabulate (r, fn _ => zRow)}
    end

  (* ---- Construction and inspection ---- *)

  fun fromRows (rows : Rational.t vector vector) : t =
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
              MathError.raiseError (MathError.DimensionMismatch, "RatMat.fromRows", "ragged row lengths")
            else check (i + 1)
          val () = check 1
          val () = MathBudget.checkMatrixDim (MathBudget.default, "RatMat.fromRows", r, c)
        in
          {r = r, c = c, rows = rows}
        end
    end

  fun fromCols (r : int, cols : Rational.t vector vector) : t =
    let
      val c = Vector.length cols
    in
      {r = r, c = c,
       rows = Vector.tabulate (r, fn i =>
         Vector.tabulate (c, fn j => Vector.sub (Vector.sub (cols, j), i)))}
    end

  fun fromIntMat (m : IntMat.t) : t =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      {r = r, c = c,
       rows = Vector.map (Vector.map Rational.fromIntInf) (IntMat.toRows m)}
    end

  fun clearDenom (m : t) : IntMat.t * IntInf.int =
    if #r m = 0 orelse #c m = 0 then
      (IntMat.zero (#r m, #c m), oneI)
    else
      let
        val denLcm =
          Vector.foldl (fn (row, acc) =>
            Vector.foldl (fn (q, a) => lcmInf (Rational.den q, a)) acc row)
            oneI (#rows m)
        val intRows =
          Vector.map (fn row =>
            Vector.map (fn q =>
              IntInf.* (Rational.num q, IntInf.quot (denLcm, Rational.den q))) row)
            (#rows m)
      in
        (IntMat.fromRows intRows, denLcm)
      end

  fun identity (n : int) : t =
    let
      val () = MathBudget.checkMatrixDim (MathBudget.default, "RatMat.identity", n, n)
      val rows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then Rational.one else Rational.zero))
    in
      {r = n, c = n, rows = rows}
    end

  fun hilbert (n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "RatMat.hilbert", "n must be >= 0")
    else
      let
        val () = MathBudget.checkMatrixDim (MathBudget.default, "RatMat.hilbert", n, n)
        val rows = Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            Rational.make (oneI, IntInf.fromInt (i + j + 1))))
      in
        {r = n, c = n, rows = rows}
      end

  fun rows (m : t) : int = #r m
  fun cols (m : t) : int = #c m

  fun sub (m : t, i : int, j : int) : Rational.t =
    if i < 0 orelse i >= #r m orelse j < 0 orelse j >= #c m then
      MathError.raiseError (MathError.Domain, "RatMat.sub", "index out of bounds")
    else
      Vector.sub (Vector.sub (#rows m, i), j)

  fun toRows (m : t) : Rational.t vector vector = #rows m

  fun transpose (m : t) : t =
    let
      val r = #r m
      val c = #c m
      val rowsOut = Vector.tabulate (c, fn j =>
        Vector.tabulate (r, fn i => Vector.sub (Vector.sub (#rows m, i), j)))
    in
      {r = c, c = r, rows = rowsOut}
    end

  fun directSum (mats : t list) : t =
    case mats of
      [] => zero (0, 0)
    | _ =>
        let
          val totalR = List.foldl (fn (m, acc) => acc + #r m) 0 mats
          val totalC = List.foldl (fn (m, acc) => acc + #c m) 0 mats
          val () = MathBudget.checkMatrixDim (MathBudget.default, "RatMat.directSum", totalR, totalC)
          val out = Array.tabulate (totalR, fn _ => Array.array (totalC, Rational.zero))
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
      val () = MathBudget.checkMatrixDim (MathBudget.default, "RatMat.kronecker", totalR, totalC)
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
               Rational.* (Vector.sub (rowA, c div cb), Vector.sub (rowB, c mod cb)))
           end)}
    end

  (* ---- Basic arithmetic ---- *)

  fun add (a : t, b : t) : t =
    if #r a <> #r b orelse #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.add", "matrix dimensions differ")
    else
      {r = #r a, c = #c a,
       rows = Vector.tabulate (#r a, fn i =>
         let
           val ra = Vector.sub (#rows a, i)
           val rb = Vector.sub (#rows b, i)
         in
           Vector.tabulate (#c a, fn j => Rational.+ (Vector.sub (ra, j), Vector.sub (rb, j)))
         end)}

  fun subMat (a : t, b : t) : t =
    if #r a <> #r b orelse #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.subMat", "matrix dimensions differ")
    else
      {r = #r a, c = #c a,
       rows = Vector.tabulate (#r a, fn i =>
         let
           val ra = Vector.sub (#rows a, i)
           val rb = Vector.sub (#rows b, i)
         in
           Vector.tabulate (#c a, fn j => Rational.- (Vector.sub (ra, j), Vector.sub (rb, j)))
         end)}

  fun mul (a : t, b : t) : t =
    if #c a <> #r b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.mul", "incompatible matrix dimensions")
    else
      let
        val m = #r a
        val k = #c a
        val n = #c b
      in
        if m = 0 orelse n = 0 orelse k = 0 then zero (m, n)
        else
          let
            val bCols = Vector.tabulate (n, fn j =>
              Vector.tabulate (k, fn l => Vector.sub (Vector.sub (#rows b, l), j)))
            val rowsOut = Vector.tabulate (m, fn i =>
              let val ai = Vector.sub (#rows a, i) in
                Vector.tabulate (n, fn j =>
                  let
                    val bj = Vector.sub (bCols, j)
                    fun dot (l, acc) =
                      if l >= k then acc
                      else dot (l + 1, Rational.+ (acc, Rational.* (Vector.sub (ai, l), Vector.sub (bj, l))))
                  in
                    dot (0, Rational.zero)
                  end)
              end)
          in
            {r = m, c = n, rows = rowsOut}
          end
      end

  fun scale (c : Rational.t, a : t) : t =
    if Rational.isZero c then zero (#r a, #c a)
    else if c = Rational.one then a
    else
      {r = #r a, c = #c a,
       rows = Vector.map (fn row => Vector.map (fn x => Rational.* (c, x)) row) (#rows a)}

  (* ---- Determinant, RREF, and solving ---- *)

  fun det (a : t) : Rational.t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.det", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then Rational.one
        else if n = 1 then sub (a, 0, 0)
        else
          let
            val rowDenoms = Vector.tabulate (n, fn i =>
              Vector.foldl (fn (q, acc) => lcmInf (Rational.den q, acc)) oneI (Vector.sub (#rows a, i)))
            val intRows = Vector.tabulate (n, fn i =>
              let
                val di = Vector.sub (rowDenoms, i)
                val row = Vector.sub (#rows a, i)
              in
                Vector.map (fn q => IntInf.* (Rational.num q, IntInf.quot (di, Rational.den q))) row
              end)
            val dInt = IntMat.det (IntMat.fromRows intRows)
            val denProd = Vector.foldl IntInf.* oneI rowDenoms
          in
            Rational.make (dInt, denProd)
          end
      end

  fun pfaffian (a : t) : Rational.t =
    if #r a <> #c a then
      MathError.raiseError (MathError.Domain, "RatMat.pfaffian", "matrix must be square and skew-symmetric")
    else
      let
        val n = #r a
        fun checkSkew i =
          if i >= n then ()
          else if not (Rational.isZero (sub (a, i, i))) then
            MathError.raiseError (MathError.Domain, "RatMat.pfaffian", "matrix is not skew-symmetric")
          else
            let
              fun checkJ j =
                if j >= n then ()
                else if sub (a, i, j) <> Rational.~ (sub (a, j, i)) then
                  MathError.raiseError (MathError.Domain, "RatMat.pfaffian", "matrix is not skew-symmetric")
                else checkJ (j + 1)
            in
              checkJ (i + 1);
              checkSkew (i + 1)
            end
        val () = checkSkew 0
      in
        if n = 0 then Rational.one
        else if n mod 2 = 1 then Rational.zero
        else if n = 2 then sub (a, 0, 1)
        else
          let
            val (intM, den) = clearDenom a
            val pfInt = IntMat.pfaffian intM
          in
            Rational.make (pfInt, IntInf.pow (den, n div 2))
          end
      end

  fun echelonForm (a : t) : {echelon : t, transform : t, pivots : int vector, rank : int} =
    let
      val m = #r a
      val n = #c a
    in
      if m = 0 then
        {echelon = zero (0, n), transform = zero (0, 0), pivots = Vector.fromList [], rank = 0}
      else if n = 0 then
        {echelon = zero (m, 0), transform = identity m, pivots = Vector.fromList [], rank = 0}
      else
        let
          val totC = n + m
          val arr = Array.tabulate (m, fn i =>
            let val ra = Vector.sub (#rows a, i) in
              Array.tabulate (totC, fn j =>
                if j < n then Vector.sub (ra, j)
                else if j - n = i then Rational.one
                else Rational.zero)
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
                  else if not (Rational.isZero (Array.sub (Array.sub (arr, i), j))) then i
                  else findPiv (i + 1)
                val pi = findPiv rowPiv
              in
                if pi < 0 then step (j + 1, rowPiv, pivColsRev)
                else
                  let
                    val () = swapRows (rowPiv, pi)
                    val rp = Array.sub (arr, rowPiv)
                    val piv = Array.sub (rp, j)
                    fun scaleRow l =
                      if l >= totC then ()
                      else (Array.update (rp, l, Rational./ (Array.sub (rp, l), piv)); scaleRow (l + 1))
                    val () = scaleRow j
                    fun elim i =
                      if i >= m then ()
                      else if i = rowPiv then elim (i + 1)
                      else
                        let
                          val ri = Array.sub (arr, i)
                          val f = Array.sub (ri, j)
                        in
                          if Rational.isZero f then elim (i + 1)
                          else
                            let
                              fun upd l =
                                if l >= totC then ()
                                else
                                  (Array.update (ri, l,
                                     Rational.- (Array.sub (ri, l), Rational.* (f, Array.sub (rp, l))));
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
          val pivList = step (0, 0, [])
          val pivVec = Vector.fromList pivList
          val echMat =
            {r = m, c = n,
             rows = Vector.tabulate (m, fn i =>
               let val ri = Array.sub (arr, i) in
                 Vector.tabulate (n, fn j => Array.sub (ri, j))
               end)}
          val trMat =
            {r = m, c = m,
             rows = Vector.tabulate (m, fn i =>
               let val ri = Array.sub (arr, i) in
                 Vector.tabulate (m, fn j => Array.sub (ri, n + j))
               end)}
        in
          {echelon = echMat, transform = trMat, pivots = pivVec, rank = Vector.length pivVec}
        end
    end

  (* Full RREF of m x n matrix, returning (rref, pivotCols) *)
  fun rref (mMat : t) : Rational.t array array * int list =
    let
      val r = #r mMat
      val c = #c mMat
      val arr = toArray2 mMat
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
              else if not (Rational.isZero (Array.sub (Array.sub (arr, i), j))) then i
              else findPiv (i + 1)
            val pi = findPiv rowPiv
          in
            if pi < 0 then step (j + 1, rowPiv, pivColsRev)
            else
              let
                val () = swapRows (rowPiv, pi)
                val rp = Array.sub (arr, rowPiv)
                val piv = Array.sub (rp, j)
                fun scaleRow l =
                  if l >= c then ()
                  else (Array.update (rp, l, Rational./ (Array.sub (rp, l), piv)); scaleRow (l + 1))
                val () = scaleRow j
                fun elim i =
                  if i >= r then ()
                  else if i = rowPiv then elim (i + 1)
                  else
                    let
                      val ri = Array.sub (arr, i)
                      val f = Array.sub (ri, j)
                    in
                      if Rational.isZero f then elim (i + 1)
                      else
                        let
                          fun upd l =
                            if l >= c then ()
                            else
                              (Array.update (ri, l,
                                 Rational.- (Array.sub (ri, l), Rational.* (f, Array.sub (rp, l))));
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

  fun solveGaussJordan (a : t, b : t) : t option =
    let
      val n = #r a
      val k = #c b
      val arr = Array.tabulate (n, fn i =>
        let
          val ra = Vector.sub (#rows a, i)
          val rb = Vector.sub (#rows b, i)
        in
          Array.tabulate (n + k, fn j =>
            if j < n then Vector.sub (ra, j) else Vector.sub (rb, j - n))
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
              else if not (Rational.isZero (Array.sub (Array.sub (arr, i), p))) then i
              else findPiv (i + 1)
            val pi = findPiv p
          in
            if pi < 0 then false
            else
              let
                val () = swapRows (p, pi)
                val rp = Array.sub (arr, p)
                val piv = Array.sub (rp, p)
                fun scaleRow j =
                  if j >= n + k then ()
                  else (Array.update (rp, j, Rational./ (Array.sub (rp, j), piv)); scaleRow (j + 1))
                val () = scaleRow p
                fun updRow i =
                  if i >= n then ()
                  else if i = p then updRow (i + 1)
                  else
                    let
                      val ri = Array.sub (arr, i)
                      val f = Array.sub (ri, p)
                    in
                      if Rational.isZero f then updRow (i + 1)
                      else
                        let
                          fun updCol j =
                            if j >= n + k then ()
                            else
                              (Array.update (ri, j,
                                 Rational.- (Array.sub (ri, j), Rational.* (f, Array.sub (rp, j))));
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
        SOME {r = n, c = k,
              rows = Vector.tabulate (n, fn i =>
                let val ri = Array.sub (arr, i) in
                  Vector.tabulate (k, fn j => Array.sub (ri, n + j))
                end)}
      else NONE
    end

  (* Dixon p-adic lifting for nonsingular square integer systems A_int * X = B_int *)
  fun invModPrimeMat (n : int, aInt : IntInf.int array array, p : IntInf.int) : IntInf.int array array option =
    let
      val mat = Array.tabulate (n, fn i =>
        let val ai = Array.sub (aInt, i) in
          Array.tabulate (2 * n, fn j =>
            if j < n then IntInf.mod (Array.sub (ai, j), p)
            else if j - n = i then oneI
            else zeroI)
        end)
      fun swapRows (i, j) =
        if i = j then ()
        else
          let val tmp = Array.sub (mat, i)
          in Array.update (mat, i, Array.sub (mat, j)); Array.update (mat, j, tmp) end
      fun invP (x : IntInf.int) : IntInf.int =
        let val {u, ...} = extGcdInf (IntInf.mod (x, p), p)
        in IntInf.mod (u, p) end
      fun elim k =
        if k >= n then true
        else
          let
            fun findPiv i =
              if i >= n then ~1
              else if Array.sub (Array.sub (mat, i), k) <> zeroI then i
              else findPiv (i + 1)
            val pi = findPiv k
          in
            if pi < 0 then false
            else
              let
                val () = swapRows (k, pi)
                val rk = Array.sub (mat, k)
                val invPiv = invP (Array.sub (rk, k))
                fun scaleRow j =
                  if j >= 2 * n then ()
                  else (Array.update (rk, j, IntInf.mod (IntInf.* (Array.sub (rk, j), invPiv), p));
                        scaleRow (j + 1))
                val () = scaleRow k
                fun updRow i =
                  if i >= n then ()
                  else if i = k then updRow (i + 1)
                  else
                    let
                      val ri = Array.sub (mat, i)
                      val f = Array.sub (ri, k)
                    in
                      if f = zeroI then updRow (i + 1)
                      else
                        let
                          fun updCol j =
                            if j >= 2 * n then ()
                            else
                              (Array.update (ri, j,
                                 IntInf.mod (IntInf.- (Array.sub (ri, j), IntInf.* (f, Array.sub (rk, j))), p));
                               updCol (j + 1))
                        in
                          updCol k;
                          updRow (i + 1)
                        end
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

  fun ratRecon (a : IntInf.int, m : IntInf.int, bound : IntInf.int) : Rational.t option =
    let
      val a0 = IntInf.mod (a, m)
      fun go (r0, r1, t0, t1) =
        if IntInf.<= (r1, bound) then
          if t1 = zeroI then NONE
          else
            let
              val (num, den) =
                if IntInf.< (t1, zeroI) then (IntInf.~ r1, IntInf.~ t1) else (r1, t1)
            in
              if IntInf.<= (den, bound) andalso Rational.gcd (num, den) = oneI then
                SOME (Rational.make (num, den))
              else NONE
            end
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
    in
      if a0 = zeroI then SOME Rational.zero
      else go (m, a0, zeroI, oneI)
    end

  fun solveDixon (a : t, b : t) : t option =
    let
      val n = #r a
      val k = #c b
    in
      if k = 0 then
        if Rational.isZero (det a) then NONE else SOME (zero (n, 0))
      else
        let
          val rowDenoms = Vector.tabulate (n, fn i =>
            let
              val da = Vector.foldl (fn (q, acc) => lcmInf (Rational.den q, acc)) oneI (Vector.sub (#rows a, i))
            in
              Vector.foldl (fn (q, acc) => lcmInf (Rational.den q, acc)) da (Vector.sub (#rows b, i))
            end)
          val aInt = Array.tabulate (n, fn i =>
            let
              val di = Vector.sub (rowDenoms, i)
              val ra = Vector.sub (#rows a, i)
            in
              Array.tabulate (n, fn j =>
                let val q = Vector.sub (ra, j) in
                  IntInf.* (Rational.num q, IntInf.quot (di, Rational.den q))
                end)
            end)
          val bInt = Array.tabulate (n, fn i =>
            let
              val di = Vector.sub (rowDenoms, i)
              val rb = Vector.sub (#rows b, i)
            in
              Array.tabulate (k, fn j =>
                let val q = Vector.sub (rb, j) in
                  IntInf.* (Rational.num q, IntInf.quot (di, Rational.den q))
                end)
            end)
          val p0 = IntInf.fromInt 1073741827
          fun pickPrime (p, tries) =
            if tries <= 0 then NONE
            else
              case invModPrimeMat (n, aInt, p) of
                SOME cMat => SOME (p, cMat)
              | NONE => pickPrime (Prime.nextPrime (IntInf.+ (p, twoI)), tries - 1)
        in
          case pickPrime (p0, 3) of
            NONE => solveGaussJordan (a, b)
          | SOME (p, cMat) =>
              let
                fun rowBound i =
                  let
                    val ai = Array.sub (aInt, i)
                    val bi = Array.sub (bInt, i)
                    fun sqA (j, acc) =
                      if j >= n then acc
                      else sqA (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (ai, j), Array.sub (ai, j))))
                    fun maxB (j, acc) =
                      if j >= k then acc
                      else maxB (j + 1, IntInf.max (acc, IntInf.abs (Array.sub (bi, j))))
                    val sA = sqA (0, zeroI)
                    val mB = maxB (0, zeroI)
                    val (sr, rem) = MathBits.sqrtInt (IntInf.+ (sA, IntInf.* (mB, mB)))
                    val cVal = if rem = zeroI then sr else IntInf.+ (sr, oneI)
                  in
                    IntInf.max (oneI, cVal)
                  end
                fun prodBounds (i, acc) =
                  if i >= n then acc
                  else prodBounds (i + 1, IntInf.* (acc, rowBound i))
                val hBound = prodBounds (0, oneI)
                val targetMod = IntInf.* (twoI, IntInf.* (hBound, hBound))
                val resArr = Array.tabulate (n, fn _ => Array.array (k, zeroI))
                val curR = Array.tabulate (n, fn i =>
                  Array.tabulate (k, fn j => Array.sub (Array.sub (bInt, i), j)))
                val xStep = Array.tabulate (n, fn _ => Array.array (k, zeroI))
                fun liftLoop (pPow : IntInf.int) : IntInf.int =
                  if IntInf.> (pPow, targetMod) then pPow
                  else
                    let
                      (* xStep = (cMat * curR) mod p *)
                      fun compX i =
                        if i >= n then ()
                        else
                          let
                            val ci = Array.sub (cMat, i)
                            val xi = Array.sub (xStep, i)
                            fun compJ j =
                              if j >= k then ()
                              else
                                let
                                  fun dot (l, acc) =
                                    if l >= n then IntInf.mod (acc, p)
                                    else dot (l + 1, IntInf.+ (acc, IntInf.* (Array.sub (ci, l),
                                                                              Array.sub (Array.sub (curR, l), j))))
                                in
                                  Array.update (xi, j, dot (0, zeroI));
                                  compJ (j + 1)
                                end
                          in
                            compJ 0;
                            compX (i + 1)
                          end
                      val () = compX 0
                      (* resArr += pPow * xStep; curR = (curR - aInt * xStep) / p *)
                      fun updRes i =
                        if i >= n then ()
                        else
                          let
                            val ri = Array.sub (resArr, i)
                            val xi = Array.sub (xStep, i)
                            val ai = Array.sub (aInt, i)
                            val rcur = Array.sub (curR, i)
                            fun updJ j =
                              if j >= k then ()
                              else
                                let
                                  val xij = Array.sub (xi, j)
                                  val () = Array.update (ri, j, IntInf.+ (Array.sub (ri, j), IntInf.* (pPow, xij)))
                                  fun dotA (l, acc) =
                                    if l >= n then acc
                                    else dotA (l + 1, IntInf.+ (acc, IntInf.* (Array.sub (ai, l),
                                                                               Array.sub (Array.sub (xStep, l), j))))
                                  val diff = IntInf.- (Array.sub (rcur, j), dotA (0, zeroI))
                                in
                                  Array.update (rcur, j, IntInf.quot (diff, p));
                                  updJ (j + 1)
                                end
                          in
                            updJ 0;
                            updRes (i + 1)
                          end
                      val () = updRes 0
                    in
                      liftLoop (IntInf.* (pPow, p))
                    end
                val modFinal = liftLoop oneI
                val outArr = Array.tabulate (n, fn _ => Array.array (k, Rational.zero))
                fun reconAll i =
                  if i >= n then true
                  else
                    let
                      val ri = Array.sub (resArr, i)
                      val oi = Array.sub (outArr, i)
                      fun reconJ j =
                        if j >= k then true
                        else
                          case ratRecon (Array.sub (ri, j), modFinal, hBound) of
                            NONE => false
                          | SOME q => (Array.update (oi, j, q); reconJ (j + 1))
                    in
                      if reconJ 0 then reconAll (i + 1) else false
                    end
              in
                if reconAll 0 then
                  let val sol = fromArray2 (n, k, outArr) in
                    if mul (a, sol) = b then SOME sol else solveGaussJordan (a, b)
                  end
                else
                  solveGaussJordan (a, b)
              end
        end
    end

  fun solveRightOpt (a : t, b : t) : t option =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.solveRightOpt", "matrix a must be square")
    else if #r a <> #r b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.solveRightOpt", "row counts differ")
    else if #r a = 0 then
      SOME (zero (0, #c b))
    else if #r a <= 16 then
      solveGaussJordan (a, b)
    else
      solveDixon (a, b)

  fun solveOpt (a : t, b : t) : t option =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.solveOpt", "matrix a must be square")
    else if #c b <> #r a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.solveOpt", "column count of b differs from size of a")
    else if #r a = 0 then
      SOME (zero (#r b, 0))
    else
      Option.map transpose (solveRightOpt (transpose a, transpose b))

  fun invOpt (a : t) : t option =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.invOpt", "matrix must be square")
    else
      solveRightOpt (a, identity (#r a))

  fun inverseImageRight (a : t, b : t) : t option =
    if #r a <> #r b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.inverseImage", "row counts differ")
    else
      let
        val m = #r a
        val na = #c a
        val nb = #c b
      in
        if m = 0 then SOME (zero (na, nb))
        else
          let
            val aug =
              {r = m, c = na + nb,
               rows = Vector.tabulate (m, fn i =>
                 let
                   val ra = Vector.sub (#rows a, i)
                   val rb = Vector.sub (#rows b, i)
                 in
                   Vector.tabulate (na + nb, fn j =>
                     if j < na then Vector.sub (ra, j) else Vector.sub (rb, j - na))
                 end)}
            val (refArr, pivCols) = rref aug
            val hasInconsistent = List.exists (fn p => p >= na) pivCols
          in
            if hasInconsistent then NONE
            else
              let
                val out = Array.tabulate (na, fn _ => Array.array (nb, Rational.zero))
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
                SOME (fromArray2 (na, nb, out))
              end
          end
      end

  fun inverseImage (a : t, b : t) : t option =
    if #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.inverseImage", "column counts differ")
    else if #r b = 0 then
      SOME (zero (0, #r a))
    else if #c a = 0 then
      SOME (zero (#r b, #r a))
    else
      Option.map transpose (inverseImageRight (transpose a, transpose b))

  fun rightKer (a : t) : t =
    let
      val n = #c a
    in
      if n = 0 then zero (0, 0)
      else if #r a = 0 then identity n
      else
        let
          val (refArr, pivCols) = rref a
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
              val colArr = Array.array (n, Rational.zero)
              val () = Array.update (colArr, fCol, Rational.one)
              fun fillPiv k =
                if k >= rk then ()
                else
                  let
                    val pCol = Vector.sub (pivVec, k)
                    val v = Rational.~ (Array.sub (Array.sub (refArr, k), fCol))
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

  fun ker (a : t) : t =
    let
      val m = #r a
    in
      if m = 0 then zero (0, 0)
      else if #c a = 0 then identity m
      else transpose (rightKer (transpose a))
    end

  fun colSpace (a : t) : t =
    let
      val m = #r a
      val (_, pivCols) = rref a
      val colsOut = Vector.fromList (List.map (fn j =>
        Vector.tabulate (m, fn i => sub (a, i, j))) pivCols)
    in
      fromCols (m, colsOut)
    end

  fun image (a : t) : t =
    let
      val n = #c a
      val (refArr, pivCols) = rref a
      val rk = List.length pivCols
    in
      if rk = 0 then zero (0, n)
      else
        {r = rk, c = n,
         rows = Vector.tabulate (rk, fn i => Array.vector (Array.sub (refArr, i)))}
    end

  fun imageCompl (a : t) : int vector =
    let
      val n = #c a
      val (_, pivCols) = rref a
      val inPiv = Array.array (n, false)
      val () = List.app (fn c => Array.update (inPiv, c, true)) pivCols
      fun collect (j, acc) =
        if j >= n then List.rev acc
        else if Array.sub (inPiv, j) then collect (j + 1, acc)
        else collect (j + 1, j :: acc)
    in
      Vector.fromList (collect (0, []))
    end

  fun intersect (a : t, b : t) : t =
    if #c a <> #c b then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.intersect", "column counts differ")
    else
      let
        val ma = #r a
        val mb = #r b
        val n = #c a
      in
        if ma = 0 orelse mb = 0 orelse n = 0 then zero (0, n)
        else
          let
            val combined =
              {r = ma + mb, c = n,
               rows = Vector.concat [#rows a, #rows b]}
            val kMat = ker combined
            val kLeft =
              {r = #r kMat, c = ma,
               rows = Vector.tabulate (#r kMat, fn i =>
                 let val rk = Vector.sub (#rows kMat, i) in
                   Vector.tabulate (ma, fn j => Vector.sub (rk, j))
                 end)}
          in
            image (mul (kLeft, a))
          end
      end

  fun rank (a : t) : int =
    let
      val (_, pivCols) = rref a
    in
      List.length pivCols
    end

  fun supplement (a : t) : t =
    let
      val m = #r a
      val n = #c a
    in
      if rank a < m then
        MathError.raiseError (MathError.Singular, "RatMat.supplement", "rows are not linearly independent")
      else
        let
          val comp = imageCompl a
          val compRows = Vector.map (fn cIdx =>
            Vector.tabulate (n, fn j => if j = cIdx then Rational.one else Rational.zero)) comp
          val allRows = Vector.concat [#rows a, compRows]
        in
          {r = n, c = n, rows = allRows}
        end
    end

  (* ---- Hessenberg, charPoly, minPoly, Frobenius ---- *)

  fun hessenbergArr (a : t) : Rational.t array array =
    let
      val n = #r a
      val h = toArray2 a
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
              else if not (Rational.isZero (Array.sub (Array.sub (h, i), k))) then i
              else findNz (i + 1)
            val pivRow = findNz (k + 1)
          in
            if pivRow < 0 then loopK (k + 1)
            else
              let
                val () = swapRowsCols (k + 1, pivRow)
                val piv = Array.sub (Array.sub (h, k + 1), k)
                val rKp1 = Array.sub (h, k + 1)
                fun elimI i =
                  if i >= n then ()
                  else
                    let
                      val ri = Array.sub (h, i)
                      val mik = Array.sub (ri, k)
                    in
                      if Rational.isZero mik then elimI (i + 1)
                      else
                        let
                          val f = Rational./ (mik, piv)
                          fun subRow j =
                            if j >= n then ()
                            else
                              (Array.update (ri, j,
                                 Rational.- (Array.sub (ri, j), Rational.* (f, Array.sub (rKp1, j))));
                               subRow (j + 1))
                          val () = Array.update (ri, k, Rational.zero)
                          val () = subRow (k + 1)
                          fun addCol r =
                            if r >= n then ()
                            else
                              let val rr = Array.sub (h, r) in
                                Array.update (rr, k + 1,
                                  Rational.+ (Array.sub (rr, k + 1), Rational.* (f, Array.sub (rr, i))));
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

  fun hessenberg (a : t) : t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.hessenberg", "matrix must be square")
    else
      fromArray2 (#r a, #c a, hessenbergArr a)

  fun charPoly (a : t) : RatPoly.t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.charPoly", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then RatPoly.one
        else if n = 1 then RatPoly.fromCoeffs (Vector.fromList [Rational.~ (sub (a, 0, 0)), Rational.one])
        else
          let
            val h = hessenbergArr a
            val polys = Array.array (n + 1, Array.fromList [])
            val () = Array.update (polys, 0, Array.fromList [Rational.one])
            fun build k =
              if k > n then ()
              else
                let
                  val m = k - 1
                  val pk = Array.array (k + 1, Rational.zero)
                  val pPrev = Array.sub (polys, m)
                  val hmm = Array.sub (Array.sub (h, m), m)
                  fun mulTerm j =
                    if j > m then ()
                    else
                      let val cj = Array.sub (pPrev, j) in
                        Array.update (pk, j + 1, Rational.+ (Array.sub (pk, j + 1), cj));
                        Array.update (pk, j, Rational.- (Array.sub (pk, j), Rational.* (hmm, cj)));
                        mulTerm (j + 1)
                      end
                  val () = mulTerm 0
                  fun subLoops (i, subProd) =
                    if i < 0 then ()
                    else
                      let
                        val newProd = Rational.* (subProd, Array.sub (Array.sub (h, i + 1), i))
                        val him = Array.sub (Array.sub (h, i), m)
                        val coeff = Rational.* (him, newProd)
                        val pi = Array.sub (polys, i)
                        fun subPoly j =
                          if j > i then ()
                          else
                            (Array.update (pk, j,
                               Rational.- (Array.sub (pk, j), Rational.* (coeff, Array.sub (pi, j))));
                             subPoly (j + 1))
                      in
                        if not (Rational.isZero coeff) then subPoly 0 else ();
                        subLoops (i - 1, newProd)
                      end
                  val () = subLoops (m - 1, Rational.one)
                in
                  Array.update (polys, k, pk);
                  build (k + 1)
                end
            val () = build 1
          in
            RatPoly.fromCoeffs (Array.vector (Array.sub (polys, n)))
          end
      end

  fun matVecQ (a : t, v : Rational.t vector) : Rational.t vector =
    let
      val n = #r a
    in
      Vector.tabulate (n, fn i =>
        let
          val row = Vector.sub (#rows a, i)
          fun dot (j, acc) =
            if j >= n then acc
            else dot (j + 1, Rational.+ (acc, Rational.* (Vector.sub (row, j), Vector.sub (v, j))))
        in
          dot (0, Rational.zero)
        end)
    end

  fun evalPolyMatVecQ (p : RatPoly.t, a : t, v : Rational.t vector) : Rational.t vector =
    let
      val n = #r a
      val d = RatPoly.degree p
    in
      if d < 0 then Vector.tabulate (n, fn _ => Rational.zero)
      else
        let
          val init = Vector.map (fn x => Rational.* (RatPoly.coeff (p, d), x)) v
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val aAcc = matVecQ (a, acc)
                val ck = RatPoly.coeff (p, k)
              in
                horner (k - 1, Vector.tabulate (n, fn i =>
                  Rational.+ (Vector.sub (aAcc, i), Rational.* (ck, Vector.sub (v, i)))))
              end
        in
          horner (d - 1, init)
        end
    end

  fun minPolyOfVecQ (a : t, w0 : Rational.t vector) : RatPoly.t =
    let
      val n = #r a
      fun loop (k, curV, basis : (int * Rational.t vector * Rational.t vector) list) =
        let
          val vArr = Array.tabulate (n, fn i => Vector.sub (curV, i))
          val cArr = Array.tabulate (k + 1, fn i => if i = k then Rational.one else Rational.zero)
          fun reduce [] = ()
            | reduce ((pivCol, bVec, bComb) :: rest) =
                let val f = Array.sub (vArr, pivCol) in
                  if Rational.isZero f then reduce rest
                  else
                    let
                      fun updV i =
                        if i >= n then ()
                        else (Array.update (vArr, i, Rational.- (Array.sub (vArr, i), Rational.* (f, Vector.sub (bVec, i))));
                              updV (i + 1))
                      fun updC i =
                        if i >= Vector.length bComb then ()
                        else (Array.update (cArr, i, Rational.- (Array.sub (cArr, i), Rational.* (f, Vector.sub (bComb, i))));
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
          if piv < 0 then RatPoly.fromCoeffs (Array.vector cArr)
          else
            let
              val pv = Array.sub (vArr, piv)
              val normV = Vector.tabulate (n, fn i => Rational./ (Array.sub (vArr, i), pv))
              val normC = Vector.tabulate (k + 1, fn i => Rational./ (Array.sub (cArr, i), pv))
            in
              loop (k + 1, matVecQ (a, curV), basis @ [(piv, normV, normC)])
            end
        end
    in
      loop (0, w0, [])
    end

  fun minPoly (a : t) : RatPoly.t =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.minPoly", "matrix must be square")
    else
      let
        val n = #r a
      in
        if n = 0 then RatPoly.one
        else
          let
            fun step (i, curM) =
              if i >= n orelse RatPoly.degree curM >= n then curM
              else
                let
                  val ei = Vector.tabulate (n, fn j => if j = i then Rational.one else Rational.zero)
                  val w = evalPolyMatVecQ (curM, a, ei)
                in
                  if Vector.all Rational.isZero w then step (i + 1, curM)
                  else step (i + 1, RatPoly.mul (curM, minPolyOfVecQ (a, w)))
                end
          in
            step (0, RatPoly.one)
          end
      end

  fun rowVecMatQ (v : Rational.t vector, a : t) : Rational.t vector =
    let
      val n = #r a
    in
      Vector.tabulate (n, fn j =>
        let
          fun dot (i, acc) =
            if i >= n then acc
            else dot (i + 1, Rational.+ (acc, Rational.* (Vector.sub (v, i), sub (a, i, j))))
        in
          dot (0, Rational.zero)
        end)
    end

  fun evalPolyRowVecQ (p : RatPoly.t, a : t, v : Rational.t vector) : Rational.t vector =
    let
      val n = #r a
      val d = RatPoly.degree p
    in
      if d < 0 then Vector.tabulate (n, fn _ => Rational.zero)
      else
        let
          val init = Vector.map (fn x => Rational.* (RatPoly.coeff (p, d), x)) v
          fun horner (k, acc) =
            if k < 0 then acc
            else
              let
                val accA = rowVecMatQ (acc, a)
                val ck = RatPoly.coeff (p, k)
              in
                horner (k - 1, Vector.tabulate (n, fn i =>
                  Rational.+ (Vector.sub (accA, i), Rational.* (ck, Vector.sub (v, i)))))
              end
        in
          horner (d - 1, init)
        end
    end

  fun minPolyOfRowVecQ (a : t, w0 : Rational.t vector) : RatPoly.t =
    let
      val n = #r a
      fun loop (k, curV, basis : (int * Rational.t vector * Rational.t vector) list) =
        let
          val vArr = Array.tabulate (n, fn i => Vector.sub (curV, i))
          val cArr = Array.tabulate (k + 1, fn i => if i = k then Rational.one else Rational.zero)
          fun reduce [] = ()
            | reduce ((pivCol, bVec, bComb) :: rest) =
                let val f = Array.sub (vArr, pivCol) in
                  if Rational.isZero f then reduce rest
                  else
                    let
                      fun updV i =
                        if i >= n then ()
                        else (Array.update (vArr, i, Rational.- (Array.sub (vArr, i), Rational.* (f, Vector.sub (bVec, i))));
                              updV (i + 1))
                      fun updC i =
                        if i >= Vector.length bComb then ()
                        else (Array.update (cArr, i, Rational.- (Array.sub (cArr, i), Rational.* (f, Vector.sub (bComb, i))));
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
          if piv < 0 then RatPoly.fromCoeffs (Array.vector cArr)
          else
            let
              val pv = Array.sub (vArr, piv)
              val normV = Vector.tabulate (n, fn i => Rational./ (Array.sub (vArr, i), pv))
              val normC = Vector.tabulate (k + 1, fn i => Rational./ (Array.sub (cArr, i), pv))
            in
              loop (k + 1, rowVecMatQ (curV, a), basis @ [(piv, normV, normC)])
            end
        end
    in
      loop (0, w0, [])
    end

  fun rowCompanionRat (p : RatPoly.t) : t =
    let
      val d = RatPoly.degree p
    in
      if d <= 0 then zero (0, 0)
      else
        {r = d, c = d,
         rows = Vector.tabulate (d, fn i =>
           Vector.tabulate (d, fn j =>
             if i = d - 1 then Rational.~ (RatPoly.coeff (p, j))
             else if j = i + 1 then Rational.one
             else Rational.zero))}
    end

  fun coprimeLcmSplitQ (m1 : RatPoly.t, m2 : RatPoly.t) : RatPoly.t * RatPoly.t =
    let
      val g = RatPoly.gcd (m1, m2)
      val x = #1 (RatPoly.divRem (m2, g))
      fun strip (a, prev) =
        if RatPoly.degree prev = 0 then a
        else
          let val t = RatPoly.gcd (a, prev) in
            if RatPoly.degree t = 0 then a
            else strip (#1 (RatPoly.divRem (a, t)), prev)
          end
      val f1 = RatPoly.makeMonic (strip (m1, x))
      val l = RatPoly.lcm (m1, m2)
      val f2 = RatPoly.makeMonic (#1 (RatPoly.divRem (l, f1)))
    in
      (f1, f2)
    end

  fun diagBlockCat (a : t, b : t) : t =
    let
      val na = #r a
      val nb = #r b
      val n = na + nb
    in
      {r = n, c = n,
       rows = Vector.tabulate (n, fn i =>
         if i < na then
           let val ra = Vector.sub (#rows a, i) in
             Vector.tabulate (n, fn j => if j < na then Vector.sub (ra, j) else Rational.zero)
           end
         else
           let val rb = Vector.sub (#rows b, i - na) in
             Vector.tabulate (n, fn j => if j < na then Rational.zero else Vector.sub (rb, j - na))
           end)}
    end

  fun frobenius (a : t) : {form : t, basis : t, invariantFactors : RatPoly.t list} =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.frobenius", "matrix must be square")
    else
      let
        fun solveRec (mat : t) : {form : t, basis : t, invariantFactors : RatPoly.t list} =
          let
            val n = #r mat
          in
            if n = 0 then
              {form = zero (0, 0), basis = zero (0, 0), invariantFactors = []}
            else
              let
                val e0 = Vector.tabulate (n, fn j => if j = 0 then Rational.one else Rational.zero)
                val m0 = minPolyOfRowVecQ (mat, e0)
                fun findMaxVec (i, vCur, mCur) =
                  if i >= n orelse RatPoly.degree mCur >= n then (vCur, mCur)
                  else
                    let
                      val ei = Vector.tabulate (n, fn j => if j = i then Rational.one else Rational.zero)
                      val w = evalPolyRowVecQ (mCur, mat, ei)
                    in
                      if Vector.all Rational.isZero w then findMaxVec (i + 1, vCur, mCur)
                      else
                        let
                          val mi = minPolyOfRowVecQ (mat, ei)
                          val (f1, f2) = coprimeLcmSplitQ (mCur, mi)
                          val q1 = #1 (RatPoly.divRem (mCur, f1))
                          val q2 = #1 (RatPoly.divRem (mi, f2))
                          val u1 = evalPolyRowVecQ (q1, mat, vCur)
                          val u2 = evalPolyRowVecQ (q2, mat, ei)
                          val vNext = Vector.tabulate (n, fn r =>
                            Rational.+ (Vector.sub (u1, r), Vector.sub (u2, r)))
                        in
                          findMaxVec (i + 1, vNext, RatPoly.mul (f1, f2))
                        end
                    end
                val (vMax, mPoly) = findMaxVec (1, e0, m0)
                val d = RatPoly.degree mPoly
                fun buildKrylov (k, cur, acc) =
                  if k >= d then Vector.fromList (List.rev acc)
                  else buildKrylov (k + 1, rowVecMatQ (cur, mat), cur :: acc)
                val kRows = buildKrylov (0, vMax, [])
                val kMat = {r = d, c = n, rows = kRows}
                val compM = rowCompanionRat mPoly
              in
                if d = n then
                  {form = compM, basis = kMat, invariantFactors = [mPoly]}
                else
                  let
                    val extMat = supplement kMat
                    val invExt =
                      case invOpt extMat of
                        SOME im => im
                      | NONE => MathError.raiseError (MathError.Singular, "RatMat.frobenius", "supplement inversion failed")
                    val pi0 = Vector.tabulate (n, fn i => sub (invExt, i, d - 1))
                    fun buildS (k, curCol, acc) =
                      if k >= d then fromCols (n, Vector.fromList (List.rev acc))
                      else buildS (k + 1, matVecQ (mat, curCol), curCol :: acc)
                    val sMat = buildS (0, pi0, [])
                    val bW = ker sMat
                    val aW =
                      case inverseImage (bW, mul (bW, mat)) of
                        SOME res => res
                      | NONE => MathError.raiseError (MathError.Singular, "RatMat.frobenius", "invariant subspace restriction failed")
                    val {form = fW, basis = pW, invariantFactors = invW} = solveRec aW
                    val wRows = #rows (mul (pW, bW))
                    val fullBasis = {r = n, c = n, rows = Vector.concat [kRows, wRows]}
                  in
                    {form = diagBlockCat (compM, fW),
                     basis = fullBasis,
                     invariantFactors = mPoly :: invW}
                  end
              end
          end
      in
        solveRec a
      end

  fun primaryRationalForm (a : t) : {form : t, basis : t, elementaryDivisors : (RatPoly.t * int) list} =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.primaryRationalForm", "matrix must be square")
    else if #r a = 0 then
      {form = zero (0, 0), basis = zero (0, 0), elementaryDivisors = []}
    else
      let
        val {basis = fBasis, invariantFactors, ...} = frobenius a
        fun splitInvariantFactor (f : RatPoly.t) : t * t list * (RatPoly.t * int) list =
          let
            val d = RatPoly.degree f
            val cf = rowCompanionRat f
            val (_, facsRaw) = PolyFactor.factorRatPoly f
            val facs = List.filter (fn (p, e) => RatPoly.degree p >= 1 andalso e >= 1) facsRaw
            fun buildForFactor (p, e) =
              let
                val pMonic = RatPoly.makeMonic p
                val q = RatPoly.pow (pMonic, e)
                val dq = RatPoly.degree q
                val g = #1 (RatPoly.divRem (f, q))
                val w0 = Vector.tabulate (d, fn j => RatPoly.coeff (g, j))
                fun buildRows (k, cur, acc) =
                  if k >= dq then List.rev acc
                  else buildRows (k + 1, rowVecMatQ (cur, cf), cur :: acc)
              in
                (buildRows (0, w0, []), rowCompanionRat q, (pMonic, e))
              end
            val pieces = List.map buildForFactor facs
            val pRows = Vector.fromList (List.concat (List.map #1 pieces))
            val pMat = {r = d, c = d, rows = pRows}
            val cBlocks = List.map #2 pieces
            val eds = List.map #3 pieces
          in
            (pMat, cBlocks, eds)
          end
        val splitAll = List.map splitInvariantFactor invariantFactors
        val pAll = directSum (List.map #1 splitAll)
        val formAll = directSum (List.concat (List.map #2 splitAll))
        val edsAll = List.concat (List.map #3 splitAll)
      in
        {form = formAll, basis = mul (pAll, fBasis), elementaryDivisors = edsAll}
      end

  fun jordanBlockRat (lambda : Rational.t, e : int) : t =
    {r = e, c = e,
     rows = Vector.tabulate (e, fn i =>
       Vector.tabulate (e, fn j =>
         if i = j then lambda
         else if j = i + 1 then Rational.one
         else Rational.zero))}

  fun jordanFormOpt (a : t) : {form : t, basis : t, blocks : (Rational.t * int) list} option =
    if #r a <> #c a then
      MathError.raiseError (MathError.DimensionMismatch, "RatMat.jordanFormOpt", "matrix must be square")
    else if #r a = 0 then
      SOME {form = zero (0, 0), basis = zero (0, 0), blocks = []}
    else
      let
        val {basis = pBasis, elementaryDivisors, ...} = primaryRationalForm a
        val allLinear = List.all (fn (p, _) => RatPoly.degree p = 1) elementaryDivisors
      in
        if not allLinear then NONE
        else
          let
            fun convertBlock (p, e) =
              let
                val lambda = Rational.~ (RatPoly.coeff (p, 0))
                val cBlk = rowCompanionRat (RatPoly.pow (p, e))
                val nMat = subMat (cBlk, scale (lambda, identity e))
                val e0 = Vector.tabulate (e, fn j => if j = 0 then Rational.one else Rational.zero)
                fun buildQ (k, cur, acc) =
                  if k >= e then {r = e, c = e, rows = Vector.fromList (List.rev acc)}
                  else buildQ (k + 1, rowVecMatQ (cur, nMat), cur :: acc)
                val qBlk = buildQ (0, e0, [])
                val jBlk = jordanBlockRat (lambda, e)
              in
                (qBlk, jBlk, (lambda, e))
              end
            val converted = List.map convertBlock elementaryDivisors
            val qAll = directSum (List.map #1 converted)
            val jForm = directSum (List.map #2 converted)
            val blocks = List.map #3 converted
          in
            SOME {form = jForm, basis = mul (qAll, pBasis), blocks = blocks}
          end
      end
end
