(* Hadamard matrices over {-1, +1}: validation, Sylvester, Paley I/II, and
   Williamson constructions, normalization, 4-profiles, McKay graph-reduction
   canonical form, signed-permutation equivalence, and automorphism groups.

   Implements: HADAMARD *)
structure Hadamard :> HADAMARD =
struct
  datatype t = H of {
    n : int,
    rows : int vector vector
  }

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  type profile4 = (int * int) list

  type equiv_transform = {
    rowPerm : Perm.t,
    rowSigns : int vector,
    colPerm : Perm.t,
    colSigns : int vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zm1 : IntInf.int = IntInf.fromInt ~1

  (* ---- Validation and conversions ---- *)

  fun extractPm1Rows (m : IntMat.t) : int vector vector option =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      if r <= 0 orelse r <> c then NONE
      else
        let
          fun checkRow (i, revRows) =
            if i >= r then SOME (Vector.fromList (List.rev revRows))
            else
              let
                fun checkCol (j, revRow) =
                  if j >= c then SOME (Vector.fromList (List.rev revRow))
                  else
                    let val x = IntMat.sub (m, i, j)
                    in
                      if x = z1 then checkCol (j + 1, 1 :: revRow)
                      else if x = zm1 then checkCol (j + 1, ~1 :: revRow)
                      else NONE
                    end
              in
                case checkCol (0, []) of
                  NONE => NONE
                | SOME rowV => checkRow (i + 1, rowV :: revRows)
              end
        in
          checkRow (0, [])
        end
    end

  fun rowsOrthogonal (n : int, rows : int vector vector) : bool =
    let
      fun dot (r1 : int vector, r2 : int vector) : int =
        let
          fun go (k, acc) =
            if k >= n then acc
            else go (k + 1, acc + Vector.sub (r1, k) * Vector.sub (r2, k))
        in
          go (0, 0)
        end
      fun loop (i, j) =
        if i >= n then true
        else if j >= n then loop (i + 1, i + 2)
        else if dot (Vector.sub (rows, i), Vector.sub (rows, j)) <> 0 then false
        else loop (i, j + 1)
    in
      loop (0, 1)
    end

  fun isHadamard (m : IntMat.t) : bool =
    case extractPm1Rows m of
      NONE => false
    | SOME rows => rowsOrthogonal (Vector.length rows, rows)

  fun fromIntMat (m : IntMat.t) : t =
    case extractPm1Rows m of
      NONE =>
        MathError.raiseError
          (MathError.Domain, "Hadamard.fromIntMat",
           "matrix must be non-empty square with entries in {-1, +1}")
    | SOME rows =>
        let val n = Vector.length rows
        in
          if rowsOrthogonal (n, rows) then H {n = n, rows = rows}
          else
            MathError.raiseError
              (MathError.Domain, "Hadamard.fromIntMat",
               "matrix rows are not mutually orthogonal (H * H^T <> n * I)")
        end

  fun toIntMat (H {n, rows} : t) : IntMat.t =
    IntMat.fromRows (Vector.tabulate (n, fn i =>
      let val row = Vector.sub (rows, i)
      in Vector.tabulate (n, fn j => IntInf.fromInt (Vector.sub (row, j))) end))

  fun order (H {n, ...} : t) : int = n

  (* ---- Classical constructions ---- *)

  fun popcountInt (x : int) : int =
    let
      fun go (w : Word.word, acc : int) =
        if w = 0w0 then acc
        else go (Word.andb (w, w - 0w1), acc + 1)
    in
      go (Word.fromInt x, 0)
    end

  fun sylvester (k : int) : t =
    let
      val oper = "Hadamard.sylvester"
    in
      if k < 0 then
        MathError.raiseError (MathError.Domain, oper, "k must be >= 0")
      else if k > 30 then
        MathError.raiseError (MathError.Budget, oper, "2^k exceeds matrix dimension budget")
      else
        let
          val n = Word.toInt (Word.<< (0w1, Word.fromInt k))
          val () = MathBudget.checkMatrixDim (MathBudget.default, oper, n, n)
          val rows =
            Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j =>
                let
                  val bits = Word.toInt (Word.andb (Word.fromInt i, Word.fromInt j))
                in
                  if popcountInt bits mod 2 = 0 then 1 else ~1
                end))
        in
          H {n = n, rows = rows}
        end
    end

  (* Build the q x q Jacobsthal matrix Q over F_q: Q[i, j] = chi(elts[i] - elts[j]). *)
  fun jacobsthalMatrix (p : IntInf.int, deg : int) : int vector vector =
    let
      val f = FiniteField.init (p, deg)
      val pInt = IntInf.toInt p
      val q = IntInf.toInt (FiniteField.order f)
      fun idxToCoeffs idx =
        let
          fun go (k, rem, acc) =
            if k >= deg then Vector.fromList (List.rev acc)
            else go (k + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
        in
          go (0, idx, [])
        end
      val elts = Vector.tabulate (q, fn i => FiniteField.fromCoeffs (f, idxToCoeffs i))
      fun eltIdx x =
        let
          val cs = FiniteField.toCoeffs (f, x)
          val len = Vector.length cs
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, acc * pInt + IntInf.toInt (Vector.sub (cs, i)))
        in
          go (len - 1, 0)
        end
      val chiArr = Array.array (q, ~1)
      val () = Array.update (chiArr, 0, 0)
      fun markSquares i =
        if i >= q then ()
        else
          let
            val x = Vector.sub (elts, i)
            val sq = FiniteField.mul (f, x, x)
          in
            Array.update (chiArr, eltIdx sq, 1);
            markSquares (i + 1)
          end
      val () = markSquares 1
    in
      Vector.tabulate (q, fn i =>
        let val ei = Vector.sub (elts, i)
        in
          Vector.tabulate (q, fn j =>
            let val diff = FiniteField.sub (f, ei, Vector.sub (elts, j))
            in Array.sub (chiArr, eltIdx diff) end)
        end)
    end

  fun paley1 (q : IntInf.int) : t =
    let
      val oper = "Hadamard.paley1"
      val (p, deg) =
        if IntInf.< (q, IntInf.fromInt 3) orelse IntInf.mod (q, IntInf.fromInt 4) <> IntInf.fromInt 3 then
          MathError.raiseError (MathError.Domain, oper, "q must be a prime power congruent to 3 (mod 4)")
        else
          case Prime.isPrimePower q of
            SOME pd => pd
          | NONE =>
              MathError.raiseError (MathError.Domain, oper, "q must be a prime power congruent to 3 (mod 4)")
      val maxDim = IntInf.fromInt (#maxMatrixDim MathBudget.default)
      val () =
        if IntInf.> (IntInf.+ (q, z1), maxDim) then
          MathError.raiseError (MathError.Budget, oper, "q + 1 exceeds matrix dimension budget")
        else ()
      val qInt = IntInf.toInt q
      val n = qInt + 1
      val qMat = jacobsthalMatrix (p, deg)
      (* Normalized Paley I: border of +1s and Q - I_q in the core. *)
      val rows =
        Vector.tabulate (n, fn i =>
          if i = 0 then Vector.tabulate (n, fn _ => 1)
          else
            Vector.tabulate (n, fn j =>
              if j = 0 then 1
              else if i = j then ~1
              else Vector.sub (Vector.sub (qMat, i - 1), j - 1)))
    in
      H {n = n, rows = rows}
    end

  fun paley2 (q : IntInf.int) : t =
    let
      val oper = "Hadamard.paley2"
      val (p, deg) =
        if IntInf.< (q, IntInf.fromInt 5) orelse IntInf.mod (q, IntInf.fromInt 4) <> z1 then
          MathError.raiseError (MathError.Domain, oper, "q must be a prime power congruent to 1 (mod 4)")
        else
          case Prime.isPrimePower q of
            SOME pd => pd
          | NONE =>
              MathError.raiseError (MathError.Domain, oper, "q must be a prime power congruent to 1 (mod 4)")
      val maxDim = IntInf.fromInt (#maxMatrixDim MathBudget.default)
      val nInf = IntInf.* (IntInf.fromInt 2, IntInf.+ (q, z1))
      val () =
        if IntInf.> (nInf, maxDim) then
          MathError.raiseError (MathError.Budget, oper, "2(q + 1) exceeds matrix dimension budget")
        else ()
      val qInt = IntInf.toInt q
      val sDim = qInt + 1
      val n = 2 * sDim
      val qMat = jacobsthalMatrix (p, deg)
      (* Symmetric conference matrix S of order q + 1: S[0,0] = 0, border +1, core Q. *)
      fun sAt (i, j) =
        if i = 0 andalso j = 0 then 0
        else if i = 0 orelse j = 0 then 1
        else Vector.sub (Vector.sub (qMat, i - 1), j - 1)
      (* Replace 0 by A = [[1, -1], [-1, -1]], +1 by B = [[1, 1], [1, -1]], -1 by -B. *)
      fun blockA (bi, bj) = if bi = 0 andalso bj = 0 then 1 else ~1
      fun blockB (bi, bj) = if bi = 1 andalso bj = 1 then ~1 else 1
      val rows =
        Vector.tabulate (n, fn r =>
          let
            val si = r div 2
            val bi = r mod 2
          in
            Vector.tabulate (n, fn c =>
              let
                val sj = c div 2
                val bj = c mod 2
                val sv = sAt (si, sj)
              in
                if sv = 0 then blockA (bi, bj)
                else sv * blockB (bi, bj)
              end)
          end)
    in
      H {n = n, rows = rows}
    end

  fun williamson (a : IntMat.t, b : IntMat.t, c : IntMat.t, d : IntMat.t) : t =
    let
      val oper = "Hadamard.williamson"
      val (ra, ca) = IntMat.size a
      val (rb, cb) = IntMat.size b
      val (rc, cc) = IntMat.size c
      val (rd, cd) = IntMat.size d
      val () =
        if ra <> ca orelse rb <> cb orelse rc <> cc orelse rd <> cd
           orelse ra <> rb orelse ra <> rc orelse ra <> rd then
          MathError.raiseError
            (MathError.DimensionMismatch, oper,
             "Williamson matrices must all be square of the same dimension")
        else ()
      val m = ra
      val () =
        if m <= 0 then
          MathError.raiseError (MathError.Domain, oper, "Williamson dimension must be >= 1")
        else ()
      val () = MathBudget.checkMatrixDim (MathBudget.default, oper, 4 * m, 4 * m)
      fun checkPm1 mat =
        case extractPm1Rows mat of
          SOME rows => rows
        | NONE =>
            MathError.raiseError
              (MathError.Domain, oper, "Williamson matrices must have entries in {-1, +1}")
      val raV = checkPm1 a
      val rbV = checkPm1 b
      val rcV = checkPm1 c
      val rdV = checkPm1 d
      fun isSymmetric (rows : int vector vector) : bool =
        let
          fun loop (i, j) =
            if i >= m then true
            else if j >= m then loop (i + 1, i + 2)
            else
              Vector.sub (Vector.sub (rows, i), j) = Vector.sub (Vector.sub (rows, j), i)
              andalso loop (i, j + 1)
        in
          loop (0, 1)
        end
      val () =
        if not (isSymmetric raV andalso isSymmetric rbV andalso isSymmetric rcV andalso isSymmetric rdV) then
          MathError.raiseError (MathError.Domain, oper, "Williamson matrices must be symmetric")
        else ()
      fun matMul (x : int vector vector, y : int vector vector) : int vector vector =
        Vector.tabulate (m, fn i =>
          let val xi = Vector.sub (x, i)
          in
            Vector.tabulate (m, fn j =>
              let
                fun go (k, acc) =
                  if k >= m then acc
                  else go (k + 1, acc + Vector.sub (xi, k) * Vector.sub (Vector.sub (y, k), j))
              in
                go (0, 0)
              end)
          end)
      fun commutes (x, y) = matMul (x, y) = matMul (y, x)
      val () =
        if not (commutes (raV, rbV) andalso commutes (raV, rcV) andalso commutes (raV, rdV)
                andalso commutes (rbV, rcV) andalso commutes (rbV, rdV) andalso commutes (rcV, rdV)) then
          MathError.raiseError (MathError.Domain, oper, "Williamson matrices must pairwise commute")
        else ()
      val a2 = matMul (raV, raV)
      val b2 = matMul (rbV, rbV)
      val c2 = matMul (rcV, rcV)
      val d2 = matMul (rdV, rdV)
      fun checkSumSq (i, j) =
        if i >= m then true
        else if j >= m then checkSumSq (i + 1, 0)
        else
          let
            val s =
              Vector.sub (Vector.sub (a2, i), j)
              + Vector.sub (Vector.sub (b2, i), j)
              + Vector.sub (Vector.sub (c2, i), j)
              + Vector.sub (Vector.sub (d2, i), j)
            val target = if i = j then 4 * m else 0
          in
            s = target andalso checkSumSq (i, j + 1)
          end
      val () =
        if not (checkSumSq (0, 0)) then
          MathError.raiseError
            (MathError.Domain, oper, "Williamson identity A^2 + B^2 + C^2 + D^2 = 4m * I failed")
        else ()
      fun getAt (mat, i, j) = Vector.sub (Vector.sub (mat, i), j)
      val n = 4 * m
      val rows =
        Vector.tabulate (n, fn r =>
          let
            val br = r div m
            val ir = r mod m
          in
            Vector.tabulate (n, fn col =>
              let
                val bc = col div m
                val jc = col mod m
              in
                case (br, bc) of
                  (0, 0) => getAt (raV, ir, jc)
                | (0, 1) => getAt (rbV, ir, jc)
                | (0, 2) => getAt (rcV, ir, jc)
                | (0, 3) => getAt (rdV, ir, jc)
                | (1, 0) => ~(getAt (rbV, ir, jc))
                | (1, 1) => getAt (raV, ir, jc)
                | (1, 2) => ~(getAt (rdV, ir, jc))
                | (1, 3) => getAt (rcV, ir, jc)
                | (2, 0) => ~(getAt (rcV, ir, jc))
                | (2, 1) => getAt (rdV, ir, jc)
                | (2, 2) => getAt (raV, ir, jc)
                | (2, 3) => ~(getAt (rbV, ir, jc))
                | (3, 0) => ~(getAt (rdV, ir, jc))
                | (3, 1) => ~(getAt (rcV, ir, jc))
                | (3, 2) => getAt (rbV, ir, jc)
                | _ => getAt (raV, ir, jc)
              end)
          end)
    in
      H {n = n, rows = rows}
    end

  fun kronecker (H {n = n1, rows = r1} : t, H {n = n2, rows = r2} : t) : t =
    let
      val n = n1 * n2
      val () = MathBudget.checkMatrixDim (MathBudget.default, "Hadamard.kronecker", n, n)
      val rows =
        Vector.tabulate (n, fn r =>
          let
            val row1 = Vector.sub (r1, r div n2)
            val row2 = Vector.sub (r2, r mod n2)
          in
            Vector.tabulate (n, fn c =>
              Vector.sub (row1, c div n2) * Vector.sub (row2, c mod n2))
          end)
    in
      H {n = n, rows = rows}
    end

  fun transpose (H {n, rows} : t) : t =
    H {
      n = n,
      rows = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => Vector.sub (Vector.sub (rows, j), i)))
    }

  (* ---- Normalization and 4-profile ---- *)

  fun normalize (H {n, rows} : t) : t =
    let
      val h00 = Vector.sub (Vector.sub (rows, 0), 0)
      val row0 = Vector.sub (rows, 0)
      val colSigns = Vector.tabulate (n, fn j => h00 * Vector.sub (row0, j))
      val newRows =
        Vector.tabulate (n, fn i =>
          let
            val rowI = Vector.sub (rows, i)
            val rs = Vector.sub (rowI, 0)
          in
            Vector.tabulate (n, fn j => rs * Vector.sub (rowI, j) * Vector.sub (colSigns, j))
          end)
    in
      H {n = n, rows = newRows}
    end

  fun isNormalized (H {n, rows} : t) : bool =
    let
      val row0 = Vector.sub (rows, 0)
      fun checkRow0 j = j >= n orelse (Vector.sub (row0, j) = 1 andalso checkRow0 (j + 1))
      fun checkCol0 i = i >= n orelse (Vector.sub (Vector.sub (rows, i), 0) = 1 andalso checkCol0 (i + 1))
    in
      checkRow0 0 andalso checkCol0 0
    end

  fun popcount64 (w0 : Word64.word) : int =
    let
      fun go (0w0, acc) = acc
        | go (w, acc) = go (Word64.andb (w, Word64.- (w, 0w1)), acc + 1)
    in
      go (w0, 0)
    end

  fun profile4 (H {n, rows} : t) : profile4 =
    if n < 4 then []
    else
      let
        val nWords = (n + 63) div 64
        (* Bit j is 1 iff entry = -1. *)
        val bitRows : Word64.word vector vector =
          Vector.tabulate (n, fn i =>
            let val row = Vector.sub (rows, i)
            in
              Vector.tabulate (nWords, fn wIdx =>
                let
                  val base = wIdx * 64
                  val lim = Int.min (64, n - base)
                  fun mk (b, acc) =
                    if b >= lim then acc
                    else if Vector.sub (row, base + b) < 0 then
                      mk (b + 1, Word64.orb (acc, Word64.<< (0w1, Word.fromInt b)))
                    else
                      mk (b + 1, acc)
                in
                  mk (0, 0w0)
                end)
            end)
        val hist = Array.array (n + 1, 0)
        val tmp12 = Array.array (nWords, 0w0 : Word64.word)
        val tmp123 = Array.array (nWords, 0w0 : Word64.word)

        fun loop4 (i1, i2, i3, i4) =
          if i4 >= n then ()
          else
            let
              val r4 = Vector.sub (bitRows, i4)
              fun countNeg (w, acc) =
                if w >= nWords then acc
                else
                  let val x = Word64.xorb (Array.sub (tmp123, w), Vector.sub (r4, w))
                  in countNeg (w + 1, acc + popcount64 x) end
              val negs = countNeg (0, 0)
              val s = Int.abs (n - 2 * negs)
            in
              Array.update (hist, s, Array.sub (hist, s) + 1);
              loop4 (i1, i2, i3, i4 + 1)
            end

        fun loop3 (i1, i2, i3) =
          if i3 >= n - 1 then ()
          else
            let
              val r3 = Vector.sub (bitRows, i3)
              fun fill w =
                if w >= nWords then ()
                else
                  (Array.update (tmp123, w, Word64.xorb (Array.sub (tmp12, w), Vector.sub (r3, w)));
                   fill (w + 1))
              val () = fill 0
            in
              loop4 (i1, i2, i3, i3 + 1);
              loop3 (i1, i2, i3 + 1)
            end

        fun loop2 (i1, i2) =
          if i2 >= n - 2 then ()
          else
            let
              val r1 = Vector.sub (bitRows, i1)
              val r2 = Vector.sub (bitRows, i2)
              fun fill w =
                if w >= nWords then ()
                else
                  (Array.update (tmp12, w, Word64.xorb (Vector.sub (r1, w), Vector.sub (r2, w)));
                   fill (w + 1))
              val () = fill 0
            in
              loop3 (i1, i2, i2 + 1);
              loop2 (i1, i2 + 1)
            end

        fun loop1 i1 =
          if i1 >= n - 3 then ()
          else (loop2 (i1, i1 + 1); loop1 (i1 + 1))
        val () = loop1 0

        fun collect (s, acc) =
          if s > n then List.rev acc
          else
            let val c = Array.sub (hist, s)
            in if c > 0 then collect (s + 1, (s, c) :: acc) else collect (s + 1, acc) end
      in
        collect (0, [])
      end

  (* ---- McKay 4n-vertex graph reduction ----
     Vertices 0..n-1:     +row_0 .. +row_{n-1}  (color 0)
     Vertices n..2n-1:    -row_0 .. -row_{n-1}  (color 0)
     Vertices 2n..3n-1:   +col_0 .. +col_{n-1}  (color 1)
     Vertices 3n..4n-1:   -col_0 .. -col_{n-1}  (color 1)
     Edges:
       H[i,j] = +1  =>  (i, 2n + j) and (n + i, 3n + j)
       H[i,j] = -1  =>  (i, 3n + j) and (n + i, 2n + j) *)
  fun buildMcKayGraph (H {n, rows} : t) : GraphCsr.t * int vector =
    let
      val colors = Vector.tabulate (4 * n, fn u => if u < 2 * n then 0 else 1)
      fun collect (i, j, acc) =
        if i >= n then List.rev acc
        else if j >= n then collect (i + 1, 0, acc)
        else
          let
            val entry = Vector.sub (Vector.sub (rows, i), j)
            val (e1, e2) =
              if entry > 0 then ((i, 2 * n + j), (n + i, 3 * n + j))
              else ((i, 3 * n + j), (n + i, 2 * n + j))
          in
            collect (i, j + 1, e2 :: e1 :: acc)
          end
      val csr =
        GraphCsr.fromEdgesUnweighted {
          direction = GraphCsr.Undirected,
          nodeCount = 4 * n,
          edges = collect (0, 0, [])
        }
    in
      (csr, colors)
    end

  type raw_canon = {
    canonMat : t,
    rowOrig : (int * int) vector, (* canonRow a -> (origRow i, sign sr) *)
    colOrig : (int * int) vector  (* canonCol b -> (origCol j, sign sc) *)
  }

  fun rawCanonical (h as H {n, rows} : t) : raw_canon * GraphIso.nauty_result =
    let
      val (csr, colors) = buildMcKayGraph h
      val res =
        GraphIso.canonicalNauty
          {limits = GraphLimits.defaultLimits, nodeColors = SOME colors}
          (GraphCsr.fullView csr)
      val ord = #canonicalOrder res
      (* Sweep color-0 positions 0..2n-1, keeping first occurrence of each antipodal row pair. *)
      val seenR = Array.array (n, false)
      fun pickRows (pos, acc) =
        if pos >= 2 * n then Vector.fromList (List.rev acc)
        else
          let
            val u = Vector.sub (ord, pos)
            val orig = if u < n then u else u - n
            val sgn = if u < n then 1 else ~1
          in
            if Array.sub (seenR, orig) then pickRows (pos + 1, acc)
            else (Array.update (seenR, orig, true); pickRows (pos + 1, (orig, sgn) :: acc))
          end
      val rowOrig = pickRows (0, [])

      (* Sweep color-1 positions 2n..4n-1, keeping first occurrence of each antipodal col pair. *)
      val seenC = Array.array (n, false)
      fun pickCols (pos, acc) =
        if pos >= 4 * n then Vector.fromList (List.rev acc)
        else
          let
            val v = Vector.sub (ord, pos) - 2 * n
            val orig = if v < n then v else v - n
            val sgn = if v < n then 1 else ~1
          in
            if Array.sub (seenC, orig) then pickCols (pos + 1, acc)
            else (Array.update (seenC, orig, true); pickCols (pos + 1, (orig, sgn) :: acc))
          end
      val colOrig = pickCols (2 * n, [])

      val canonRows =
        Vector.tabulate (n, fn a =>
          let val (ri, sr) = Vector.sub (rowOrig, a)
              val rVec = Vector.sub (rows, ri)
          in
            Vector.tabulate (n, fn b =>
              let val (cj, sc) = Vector.sub (colOrig, b)
              in sr * sc * Vector.sub (rVec, cj) end)
          end)
    in
      ({canonMat = H {n = n, rows = canonRows}, rowOrig = rowOrig, colOrig = colOrig}, res)
    end

  fun canonicalForm (h : t) : t =
    let val ({canonMat, ...}, _) = rawCanonical h
    in normalize canonMat end

  (* Equivalence witness satisfies (for 1-based i, j in 1..n):
       h2[i^rowPerm - 1, j^colPerm - 1] = rowSigns[i - 1] * h1[i - 1, j - 1] * colSigns[j - 1],
     i.e. P_r * S_r * H1 * S_c * P_c^T = H2. *)
  fun equivalenceTransform (h1 as H {n = n1, ...} : t, h2 as H {n = n2, ...} : t) : equiv_transform option =
    if n1 <> n2 then NONE
    else if profile4 h1 <> profile4 h2 then NONE
    else
      let
        val ({canonMat = c1, rowOrig = ro1, colOrig = co1}, _) = rawCanonical h1
        val ({canonMat = c2, rowOrig = ro2, colOrig = co2}, _) = rawCanonical h2
      in
        if c1 <> c2 then NONE
        else
          let
            val n = n1
            val rImg = Array.array (n, 0)
            val rSgn = Array.array (n, 1)
            val cImg = Array.array (n, 0)
            val cSgn = Array.array (n, 1)
            fun fill a =
              if a >= n then ()
              else
                let
                  val (i1, sr1) = Vector.sub (ro1, a)
                  val (i2, sr2) = Vector.sub (ro2, a)
                  val (j1, sc1) = Vector.sub (co1, a)
                  val (j2, sc2) = Vector.sub (co2, a)
                in
                  Array.update (rImg, i1, i2 + 1);
                  Array.update (rSgn, i1, sr1 * sr2);
                  Array.update (cImg, j1, j2 + 1);
                  Array.update (cSgn, j1, sc1 * sc2);
                  fill (a + 1)
                end
            val () = fill 0
          in
            SOME {
              rowPerm = Perm.fromImages (Array.vector rImg),
              rowSigns = Array.vector rSgn,
              colPerm = Perm.fromImages (Array.vector cImg),
              colSigns = Array.vector cSgn
            }
          end
      end

  fun isEquivalent (h1 : t, h2 : t) : bool =
    Option.isSome (equivalenceTransform (h1, h2))

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  (* Faithful right-action representation on the 2n signed row vertices 1..2n:
     1..n = +row_1..+row_n, n+1..2n = -row_1..-row_n. *)
  fun automorphismGroup (h as H {n, ...} : t) : aut_group =
    let
      val (_, res) = rawCanonical h
      val deg = 2 * n
      val gens =
        List.map (fn g =>
          Perm.fromImages (Vector.tabulate (deg, fn i => Vector.sub (g, i) + 1)))
          (#generators res)
      val orbVec = #orbits res
      val orbMap =
        let
          fun go (i, mp) =
            if i >= deg then mp
            else
              let
                val r = Vector.sub (orbVec, i)
                val cur = case IntMap.find (mp, r) of NONE => [] | SOME xs => xs
              in
                go (i + 1, IntMap.insert (mp, r, (i + 1) :: cur))
              end
        in
          go (0, IntMap.empty)
        end
      val orbits =
        ListSort.sort cmpIntList (List.map (fn (_, xs) => List.rev xs) (IntMap.toList orbMap))
    in
      {
        generators = gens,
        order = #groupSize res,
        orbits = orbits
      }
    end

  fun toDesignIncidence (h as H {n, ...} : t) : IntMat.t =
    if n < 4 then
      MathError.raiseError
        (MathError.Domain, "Hadamard.toDesignIncidence",
         "Hadamard 2-design requires order >= 4")
    else
      let
        val H {rows = nr, ...} = normalize h
        val d = n - 1
      in
        IntMat.fromRows (Vector.tabulate (d, fn i =>
          let val row = Vector.sub (nr, i + 1)
          in
            Vector.tabulate (d, fn j =>
              if Vector.sub (row, j + 1) > 0 then z1 else z0)
          end))
      end
end
