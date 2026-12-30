(* Finite soluble groups represented by consistent power-conjugate (PC)
   presentations (Magma V2.30 Chapter `H70`), canonical echelonized induced
   generating sequences (IGS/CGS), Leedham-Green special ag-systems,
   elementary-abelian lifting, 1-cocycle complements, Mecky-Neubuser conjugacy
   classes, Eick-Leedham-Green-O'Brien isomorphism testing, and Newman-O'Brien
   p-group generation.

   Implements: PC_GROUP
     where type collector = PcCollector.t
       and type perm_group = PermGroup.t *)
structure PcGroup :> PC_GROUP
  where type collector = PcCollector.t
    and type perm_group = PermGroup.t =
struct
  structure E = MathError

  type budget = GroupBudget.t

  type presentation = {
    relOrders : int vector,
    powers : (int * int) list vector,
    conjugates : (int * int * (int * int) list) list
  }

  type collector = PcCollector.t
  type perm_group = PermGroup.t

  type elt = int vector
  type igs = elt list

  type special_ag = {
    weights : (int * int * int) vector,
    sylowGens : (IntInf.int * elt list) list
  }

  type cgs_entry = {
    depth : int,
    lead : int,
    relOrd : int,
    elt : elt
  }

  (* Canonical presentation fingerprint of an ambient collector (immutable, zero-ref). *)
  type ambient_key = {
    relOrders : int vector,
    powers : elt vector,
    conjs : elt vector vector
  }

  type t = {
    ambient : PcCollector.t,
    ambientKey : ambient_key,
    cgs : cgs_entry vector,
    isFull : bool,
    subCol : PcCollector.t,
    order : IntInf.int
  }

  type conj_class = {
    rep : elt,
    order : IntInf.int,
    length : IntInf.int,
    centralizer : t
  }

  type subgroup_class = {
    subgroup : t,
    order : IntInf.int,
    length : IntInf.int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val defBdg : budget = GroupBudget.default

  (* ---- Small integer, vector, and comparison helpers ---- *)

  fun modPos (a : int, p : int) : int =
    let
      val r = a mod p
    in
      if r < 0 then r + p else r
    end

  fun mulModInt (a : int, b : int, p : int) : int =
    if p <= 30000 then
      modPos (a * b, p)
    else
      IntInf.toInt (IntInf.mod (IntInf.* (IntInf.fromInt a, IntInf.fromInt b), IntInf.fromInt p))

  fun gcdExtInt (a0 : int, b0 : int) : int * int * int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = 0 then
          if r0 < 0 then (~r0, ~s0, ~t0) else (r0, s0, t0)
        else
          let
            val q = r0 div r1
          in
            go (r1, r0 - q * r1, s1, s0 - q * s1, t1, t0 - q * t1)
          end
    in
      go (a0, b0, 1, 0, 0, 1)
    end

  fun invModInt (a : int, p : int) : int =
    let
      val (g, s, _) = gcdExtInt (modPos (a, p), p)
    in
      if g <> 1 then
        E.raiseError (E.DivByZero, "PcGroup.invModInt", "element not invertible modulo " ^ Int.toString p)
      else
        modPos (s, p)
    end

  fun powModInt (base : int, exp : int, m : int) : int =
    let
      fun go (b, e, acc) =
        if e <= 0 then acc
        else
          let
            val acc' = if e mod 2 = 1 then mulModInt (acc, b, m) else acc
          in
            go (mulModInt (b, b, m), e div 2, acc')
          end
    in
      go (modPos (base, m), exp, 1 mod m)
    end

  fun trialFactorInt (m : int) : int list =
    let
      fun strip (x, d, acc) =
        if x mod d = 0 then strip (x div d, d, d :: acc)
        else (x, acc)
      fun go (x, d, acc) =
        if d * d > x then
          if x > 1 then List.rev (x :: acc) else List.rev acc
        else if x mod d = 0 then
          let
            val (x', acc') = strip (x, d, acc)
          in
            go (x', if d = 2 then 3 else d + 2, acc')
          end
        else
          go (x, if d = 2 then 3 else d + 2, acc)
    in
      go (m, 2, [])
    end

  fun distinctPrimeFactorsIntInf (n : IntInf.int) : IntInf.int list =
    if IntInf.<= (n, oneI) then []
    else List.map #1 (#factors (FactorInt.factorInt n))

  fun intInfPow (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun compareIntVec (a : int vector, b : int vector) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun compareIntMat (a : int vector vector, b : int vector vector) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case compareIntVec (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun compareIntInfPair ((a1, b1), (a2, b2)) : order =
    case IntInf.compare (a1, a2) of
      EQUAL => IntInf.compare (b1, b2)
    | c => c

  fun compareIntList (xs : int list, ys : int list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xt, y :: yt) =>
        case Int.compare (x, y) of
          EQUAL => compareIntList (xt, yt)
        | c => c

  fun dedupSorted eq xs =
    let
      fun go ([], acc) = List.rev acc
        | go (x :: rest, []) = go (rest, [x])
        | go (x :: rest, acc as y :: _) =
            if eq (x, y) then go (rest, acc) else go (rest, x :: acc)
    in
      go (xs, [])
    end

  fun expVecToWord (v : elt) : (int * int) list =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val e = Vector.sub (v, i)
          in
            if e = 0 then go (i - 1, acc) else go (i - 1, (i, e) :: acc)
          end
    in
      go (n - 1, [])
    end

  fun isIdVec (v : elt) : bool =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then true
        else Vector.sub (v, i) = 0 andalso go (i + 1)
    in
      go 0
    end

  fun vecToString (v : int vector) : string =
    "[" ^ String.concatWith "," (List.tabulate (Vector.length v, fn i => Int.toString (Vector.sub (v, i)))) ^ "]"

  (* ---- Lightweight exact linear algebra over F_p (row-vector convention) ---- *)

  structure FpLA =
  struct
    type vec = int vector
    type mat = int vector vector

    fun zeroVec (n : int) : vec = Vector.tabulate (n, fn _ => 0)
    fun zeroMat (r : int, c : int) : mat = Vector.tabulate (r, fn _ => zeroVec c)
    fun idMat (n : int) : mat =
      Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then 1 else 0))

    fun vecAdd (p : int, a : vec, b : vec) : vec =
      Vector.tabulate (Vector.length a, fn i => modPos (Vector.sub (a, i) + Vector.sub (b, i), p))

    fun vecSub (p : int, a : vec, b : vec) : vec =
      Vector.tabulate (Vector.length a, fn i => modPos (Vector.sub (a, i) - Vector.sub (b, i), p))

    fun vecNeg (p : int, a : vec) : vec =
      Vector.tabulate (Vector.length a, fn i => modPos (~(Vector.sub (a, i)), p))

    fun vecScale (p : int, c : int, a : vec) : vec =
      let
        val c' = modPos (c, p)
      in
        if c' = 0 then zeroVec (Vector.length a)
        else if c' = 1 then a
        else Vector.tabulate (Vector.length a, fn i => mulModInt (c', Vector.sub (a, i), p))
      end

    fun vecMulMat (p : int, v : vec, m : mat) : vec =
      let
        val r = Vector.length m
      in
        if r = 0 then Vector.fromList []
        else
          let
            val c = Vector.length (Vector.sub (m, 0))
            val out = Array.array (c, 0)
            fun addRow i =
              if i >= r then ()
              else
                let
                  val vi = Vector.sub (v, i)
                in
                  if vi = 0 then addRow (i + 1)
                  else
                    let
                      val row = Vector.sub (m, i)
                      fun go j =
                        if j >= c then ()
                        else
                          let
                            val cur = Array.sub (out, j)
                            val prod = mulModInt (vi, Vector.sub (row, j), p)
                          in
                            Array.update (out, j, modPos (cur + prod, p));
                            go (j + 1)
                          end
                    in
                      go 0;
                      addRow (i + 1)
                    end
                end
          in
            addRow 0;
            Vector.tabulate (c, fn j => Array.sub (out, j))
          end
      end

    fun matAdd (p : int, a : mat, b : mat) : mat =
      Vector.tabulate (Vector.length a, fn i => vecAdd (p, Vector.sub (a, i), Vector.sub (b, i)))

    fun matSub (p : int, a : mat, b : mat) : mat =
      Vector.tabulate (Vector.length a, fn i => vecSub (p, Vector.sub (a, i), Vector.sub (b, i)))

    fun matNeg (p : int, a : mat) : mat =
      Vector.tabulate (Vector.length a, fn i => vecNeg (p, Vector.sub (a, i)))

    fun matMul (p : int, a : mat, b : mat) : mat =
      let
        val r = Vector.length a
      in
        if r = 0 then Vector.fromList []
        else if Vector.length b = 0 then Vector.tabulate (r, fn _ => Vector.fromList [])
        else Vector.tabulate (r, fn i => vecMulMat (p, Vector.sub (a, i), b))
      end

    fun transpose (r : int, c : int, m : mat) : mat =
      Vector.tabulate (c, fn j => Vector.tabulate (r, fn i => Vector.sub (Vector.sub (m, i), j)))

    (* Reduced Row Echelon Form of an r x c matrix over F_p.
       Returns {rref, pivots, rank} where rref has `rank` nonzero rows. *)
    fun rref (p : int, cols : int, rows : vec list) : {rref : mat, pivots : int vector, rank : int} =
      let
        val m = List.length rows
        val arr = Array.fromList (List.map (fn r => Array.tabulate (cols, fn j => modPos (Vector.sub (r, j), p))) rows)

        fun findPivot (startRow, col) =
          if startRow >= m then NONE
          else if Array.sub (Array.sub (arr, startRow), col) <> 0 then SOME startRow
          else findPivot (startRow + 1, col)

        fun swapRows (r1, r2) =
          if r1 = r2 then ()
          else
            let
              val tmp = Array.sub (arr, r1)
            in
              Array.update (arr, r1, Array.sub (arr, r2));
              Array.update (arr, r2, tmp)
            end

        fun scaleRow (r, factor) =
          let
            val row = Array.sub (arr, r)
            fun go j =
              if j >= cols then ()
              else (Array.update (row, j, mulModInt (Array.sub (row, j), factor, p)); go (j + 1))
          in
            go 0
          end

        fun elimRow (dst, src, factor) =
          let
            val rDst = Array.sub (arr, dst)
            val rSrc = Array.sub (arr, src)
            fun go j =
              if j >= cols then ()
              else
                let
                  val v = modPos (Array.sub (rDst, j) - mulModInt (factor, Array.sub (rSrc, j), p), p)
                in
                  Array.update (rDst, j, v);
                  go (j + 1)
                end
          in
            go 0
          end

        fun loop (curRow, col, pivAcc) =
          if curRow >= m orelse col >= cols then
            (curRow, List.rev pivAcc)
          else
            case findPivot (curRow, col) of
              NONE => loop (curRow, col + 1, pivAcc)
            | SOME pr =>
                let
                  val () = swapRows (curRow, pr)
                  val pv = Array.sub (Array.sub (arr, curRow), col)
                  val () = if pv <> 1 then scaleRow (curRow, invModInt (pv, p)) else ()
                  fun elimAll r =
                    if r >= m then ()
                    else
                      let
                        val f = Array.sub (Array.sub (arr, r), col)
                      in
                        if r <> curRow andalso f <> 0 then elimRow (r, curRow, f) else ();
                        elimAll (r + 1)
                      end
                  val () = elimAll 0
                in
                  loop (curRow + 1, col + 1, col :: pivAcc)
                end

        val (rk, pivs) = loop (0, 0, [])
        val rrefMat =
          Vector.tabulate (rk, fn i =>
            let
              val row = Array.sub (arr, i)
            in
              Vector.tabulate (cols, fn j => Array.sub (row, j))
            end)
      in
        {rref = rrefMat, pivots = Vector.fromList pivs, rank = rk}
      end

    (* Solve x * A = b over F_p where A is numVars x numEqs and b has length numEqs.
       Returns SOME (x0, kerBasis) where kerBasis is a list of basis vectors of {v : v * A = 0}. *)
    fun solveLeft (p : int, numVars : int, numEqs : int, aRows : vec vector, b : vec)
        : (vec * vec list) option =
      let
        (* Solve A^T * x^T = b^T via augmented RREF on numEqs x (numVars + 1). *)
        val augRows =
          List.tabulate (numEqs, fn eq =>
            Vector.tabulate (numVars + 1, fn col =>
              if col < numVars then modPos (Vector.sub (Vector.sub (aRows, col), eq), p)
              else modPos (Vector.sub (b, eq), p)))
        val {rref = rf, pivots = pivs, rank = rk} = rref (p, numVars + 1, augRows)
        val inconsistent =
          rk > 0 andalso Vector.sub (pivs, rk - 1) = numVars
      in
        if inconsistent then NONE
        else
          let
            val isPiv = Array.array (numVars, false)
            val () = Vector.app (fn c => Array.update (isPiv, c, true)) pivs
            val x0 = Array.array (numVars, 0)
            val () =
              let
                fun fill i =
                  if i >= rk then ()
                  else
                    let
                      val c = Vector.sub (pivs, i)
                    in
                      Array.update (x0, c, Vector.sub (Vector.sub (rf, i), numVars));
                      fill (i + 1)
                    end
              in
                fill 0
              end
            fun buildKer (fCol, acc) =
              if fCol >= numVars then List.rev acc
              else if Array.sub (isPiv, fCol) then buildKer (fCol + 1, acc)
              else
                let
                  val kv = Array.array (numVars, 0)
                  val () = Array.update (kv, fCol, 1)
                  fun fill i =
                    if i >= rk then ()
                    else
                      let
                        val pc = Vector.sub (pivs, i)
                        val v = Vector.sub (Vector.sub (rf, i), fCol)
                      in
                        if v <> 0 then Array.update (kv, pc, modPos (~v, p)) else ();
                        fill (i + 1)
                      end
                  val () = fill 0
                in
                  buildKer (fCol + 1, Vector.tabulate (numVars, fn i => Array.sub (kv, i)) :: acc)
                end
          in
            SOME (Vector.tabulate (numVars, fn i => Array.sub (x0, i)), buildKer (0, []))
          end
      end

    (* Left kernel {v : v * A = 0} where A is numVars x numEqs. *)
    fun leftKer (p : int, numVars : int, numEqs : int, aRows : vec vector) : vec list =
      case solveLeft (p, numVars, numEqs, aRows, zeroVec numEqs) of
        SOME (_, ker) => ker
      | NONE => []

    fun matInv (p : int, n : int, m : mat) : mat =
      let
        val augRows =
          List.tabulate (n, fn i =>
            Vector.tabulate (2 * n, fn j =>
              if j < n then modPos (Vector.sub (Vector.sub (m, i), j), p)
              else if j - n = i then 1 else 0))
        val {rref = rf, pivots = pivs, rank = rk} = rref (p, 2 * n, augRows)
      in
        if rk < n orelse (n > 0 andalso Vector.sub (pivs, n - 1) >= n) then
          E.raiseError (E.Singular, "PcGroup.FpLA.matInv", "singular matrix over F_p")
        else
          Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => Vector.sub (Vector.sub (rf, i), n + j)))
      end

    (* Reduce vector v modulo an RREF basis (rrefMat, pivots), returning canonical coset rep. *)
    fun reduceModRref (p : int, rrefMat : mat, pivs : int vector, v : vec) : vec =
      let
        val cols = Vector.length v
        val out = Array.tabulate (cols, fn j => modPos (Vector.sub (v, j), p))
        val rk = Vector.length pivs
        fun step i =
          if i >= rk then ()
          else
            let
              val pc = Vector.sub (pivs, i)
              val coeff = Array.sub (out, pc)
            in
              if coeff = 0 then step (i + 1)
              else
                let
                  val row = Vector.sub (rrefMat, i)
                  fun subCol j =
                    if j >= cols then ()
                    else
                      let
                        val nv = modPos (Array.sub (out, j) - mulModInt (coeff, Vector.sub (row, j), p), p)
                      in
                        Array.update (out, j, nv);
                        subCol (j + 1)
                      end
                in
                  subCol pc;
                  step (i + 1)
                end
            end
      in
        step 0;
        Vector.tabulate (cols, fn j => Array.sub (out, j))
      end

    (* Intersection of two subspaces given as row lists in F_p^d. *)
    fun intersectSubspaces (p : int, d : int, rowsA : vec list, rowsB : vec list) : vec list =
      let
        val {rref = rA, rank = kA, ...} = rref (p, d, rowsA)
        val {rref = rB, rank = kB, ...} = rref (p, d, rowsB)
      in
        if kA = 0 orelse kB = 0 then []
        else
          let
            val stacked =
              Vector.tabulate (kA + kB, fn i =>
                if i < kA then Vector.sub (rA, i)
                else vecNeg (p, Vector.sub (rB, i - kA)))
            val ker = leftKer (p, kA + kB, d, stacked)
            val interRows =
              List.map (fn kv =>
                let
                  val acc = Array.array (d, 0)
                  fun addI i =
                    if i >= kA then ()
                    else
                      let
                        val c = Vector.sub (kv, i)
                      in
                        if c <> 0 then
                          let
                            val row = Vector.sub (rA, i)
                            fun go j =
                              if j >= d then ()
                              else
                                (Array.update (acc, j, modPos (Array.sub (acc, j) + mulModInt (c, Vector.sub (row, j), p), p));
                                 go (j + 1))
                          in
                            go 0
                          end
                        else ();
                        addI (i + 1)
                      end
                in
                  addI 0;
                  Vector.tabulate (d, fn j => Array.sub (acc, j))
                end) ker
            val {rref = rI, ...} = rref (p, d, interRows)
          in
            Vector.foldr op:: [] rI
          end
      end

    (* Basis of a complement of subspace subRows inside superRows (both in F_p^d, sub <= super). *)
    fun complementBasis (p : int, d : int, subRows : vec list, superRows : vec list) : vec list =
      let
        val {rref = rSub, pivots = pSub, ...} = rref (p, d, subRows)
        fun loop ([], curMat, curPivs, acc) = List.rev acc
          | loop (v :: rest, curMat, curPivs, acc) =
              let
                val red = reduceModRref (p, curMat, curPivs, v)
              in
                if isIdVec red then loop (rest, curMat, curPivs, acc)
                else
                  let
                    val nextRows = Vector.foldr op:: [v] curMat
                    val {rref = nm, pivots = np, ...} = rref (p, d, nextRows)
                  in
                    loop (rest, nm, np, v :: acc)
                  end
              end
      in
        loop (superRows, rSub, pSub, [])
      end
  end

  (* ---- Balanced BST map for pure functional dictionaries (zero-ref!) ---- *)

  structure OrdMap =
  struct
    datatype ('k, 'v) tree =
        Empty
      | Node of int * 'k * 'v * ('k, 'v) tree * ('k, 'v) tree

    fun height Empty = 0
      | height (Node (h, _, _, _, _)) = h

    fun make (k, v, l, r) =
      Node (1 + Int.max (height l, height r), k, v, l, r)

    fun balance (k, v, l, r) =
      let
        val hl = height l
        val hr = height r
      in
        if hl > hr + 1 then
          case l of
            Node (_, lk, lv, ll, lr) =>
              if height ll >= height lr then make (lk, lv, ll, make (k, v, lr, r))
              else
                (case lr of
                   Node (_, lrk, lrv, lrl, lrr) =>
                     make (lrk, lrv, make (lk, lv, ll, lrl), make (k, v, lrr, r))
                 | Empty => make (k, v, l, r))
          | Empty => make (k, v, l, r)
        else if hr > hl + 1 then
          case r of
            Node (_, rk, rv, rl, rr) =>
              if height rr >= height rl then make (rk, rv, make (k, v, l, rl), rr)
              else
                (case rl of
                   Node (_, rlk, rlv, rll, rlr) =>
                     make (rlk, rlv, make (k, v, l, rll), make (rk, rv, rlr, rr))
                 | Empty => make (k, v, l, r))
          | Empty => make (k, v, l, r)
        else
          make (k, v, l, r)
      end

    fun find cmp (t, key) =
      case t of
        Empty => NONE
      | Node (_, k, v, l, r) =>
          (case cmp (key, k) of
             EQUAL => SOME v
           | LESS => find cmp (l, key)
           | GREATER => find cmp (r, key))

    fun insert cmp (t, key, value) =
      case t of
        Empty => Node (1, key, value, Empty, Empty)
      | Node (_, k, v, l, r) =>
          (case cmp (key, k) of
             EQUAL => make (key, value, l, r)
           | LESS => balance (k, v, insert cmp (l, key, value), r)
           | GREATER => balance (k, v, l, insert cmp (r, key, value)))

    fun size Empty = 0
      | size (Node (_, _, _, l, r)) = 1 + size l + size r

    fun toList t =
      let
        fun go (Empty, acc) = acc
          | go (Node (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
      in
        go (t, [])
      end
  end

  (* ---- Core Ambient Collector, CGS, Sifting, and Induced Sub-Collector ---- *)

  fun extractAmbientKey (col : PcCollector.t) : ambient_key =
    let
      val n = PcCollector.numGens col
      val ro = PcCollector.relOrders col
      val gens = Vector.tabulate (n, fn i => PcCollector.generator (col, i))
      val powers =
        Vector.tabulate (n, fn i =>
          PcCollector.pow defBdg (col, Vector.sub (gens, i), IntInf.fromInt (Vector.sub (ro, i))))
      val conjs =
        Vector.tabulate (n, fn j =>
          Vector.tabulate (j, fn i =>
            PcCollector.conjugate defBdg (col, Vector.sub (gens, j), Vector.sub (gens, i))))
    in
      {relOrders = ro, powers = powers, conjs = conjs}
    end

  fun sameAmbient (g1 : t, g2 : t) : bool =
    #ambientKey g1 = #ambientKey g2

  fun cgsOrder (cgs : cgs_entry vector) : IntInf.int =
    Vector.foldl (fn (e, acc) => IntInf.* (acc, IntInf.fromInt (#relOrd e))) oneI cgs

  fun validAmbientVec (col : PcCollector.t, x : elt) : bool =
    let
      val n = PcCollector.numGens col
      val ro = PcCollector.relOrders col
    in
      if Vector.length x <> n then false
      else
        let
          fun go i =
            if i >= n then true
            else
              let
                val e = Vector.sub (x, i)
              in
                e >= 0 andalso e < Vector.sub (ro, i) andalso go (i + 1)
              end
        in
          go 0
        end
    end

  (* Sift x through canonical CGS; returns SOME localExps if x is in the subgroup, else NONE. *)
  fun siftWithExps (col : PcCollector.t, cgs : cgs_entry vector, x : elt) : int vector option =
    if not (validAmbientVec (col, x)) then NONE
    else
      let
        val n = PcCollector.numGens col
        val k = Vector.length cgs
        val exps = Array.array (k, 0)
        fun go (idx : int, cur : elt) : bool =
          if idx >= k then isIdVec cur
          else
            let
              val entry = Vector.sub (cgs, idx)
              val d = #depth entry
              val cd = PcCollector.depth cur
            in
              if cd < d then false
              else if cd > d then go (idx + 1, cur)
              else
                let
                  val e = Vector.sub (cur, d)
                  val lead = #lead entry
                in
                  if e mod lead <> 0 then false
                  else
                    let
                      val q = e div lead
                      val () = Array.update (exps, idx, q)
                      val hq = PcCollector.pow defBdg (col, #elt entry, IntInf.fromInt q)
                      val hqInv = PcCollector.inv defBdg (col, hq)
                      val cur' = PcCollector.mul defBdg (col, hqInv, cur)
                    in
                      go (idx + 1, cur')
                    end
                end
            end
      in
        if go (0, x) then SOME (Vector.tabulate (k, fn i => Array.sub (exps, i)))
        else NONE
      end

  fun memberCgs (col : PcCollector.t, cgs : cgs_entry vector, x : elt) : bool =
    Option.isSome (siftWithExps (col, cgs, x))

  (* Build consistent induced collector for a subgroup CGS. *)
  fun buildSubCollector (col : PcCollector.t, cgs : cgs_entry vector, isFull : bool) : PcCollector.t =
    if isFull then col
    else
      let
        val k = Vector.length cgs
        val relOrders = Vector.tabulate (k, fn i => #relOrd (Vector.sub (cgs, i)))
        fun mustSift (oper : string, x : elt) : (int * int) list =
          case siftWithExps (col, cgs, x) of
            SOME v => expVecToWord v
          | NONE => E.raiseError (E.Domain, oper, "internal CGS closure error")
        val powers =
          Vector.tabulate (k, fn i =>
            let
              val e = Vector.sub (cgs, i)
              val p = PcCollector.pow defBdg (col, #elt e, IntInf.fromInt (#relOrd e))
            in
              mustSift ("PcGroup.buildSubCollector.pow", p)
            end)
        fun buildConjs (i, j, acc) =
          if i >= k - 1 then List.rev acc
          else if j >= k then buildConjs (i + 1, i + 2, acc)
          else
            let
              val gi = #elt (Vector.sub (cgs, i))
              val gj = #elt (Vector.sub (cgs, j))
              val c = PcCollector.conjugate defBdg (col, gj, gi)
              val w = mustSift ("PcGroup.buildSubCollector.conj", c)
            in
              buildConjs (i, j + 1, (j, i, w) :: acc)
            end
      in
        PcCollector.init {
          relOrders = relOrders,
          powers = powers,
          conjugates = buildConjs (0, 1, [])
        }
      end

  fun makeFromCgs (ambient : PcCollector.t, ambientKey : ambient_key, cgs : cgs_entry vector) : t =
    let
      val ord = cgsOrder cgs
      val fullOrd = PcCollector.order ambient
      val isFull = (ord = fullOrd) andalso (Vector.length cgs = PcCollector.numGens ambient)
      val subCol = buildSubCollector (ambient, cgs, isFull)
    in
      {
        ambient = ambient,
        ambientKey = ambientKey,
        cgs = cgs,
        isFull = isFull,
        subCol = subCol,
        order = ord
      }
    end

  fun makeFull (col : PcCollector.t) : t =
    let
      val n = PcCollector.numGens col
      val ro = PcCollector.relOrders col
      val cgs =
        Vector.tabulate (n, fn i => {
          depth = i,
          lead = 1,
          relOrd = Vector.sub (ro, i),
          elt = PcCollector.generator (col, i)
        })
      val key = extractAmbientKey col
    in
      {
        ambient = col,
        ambientKey = key,
        cgs = cgs,
        isFull = true,
        subCol = col,
        order = PcCollector.order col
      }
    end

  (* Canonical echelonized CGS (Sift-and-Close + Right-Echelonization) in ambient `col`. *)
  fun computeCgs (col : PcCollector.t, gens : elt list) : cgs_entry vector =
    let
      val n = PcCollector.numGens col
      val ro = PcCollector.relOrders col
      val table : (int * elt) option array = Array.array (n, NONE)

      fun pushComms (i : int, h : elt, q : elt list) : elt list =
        let
          fun go (j, acc) =
            if j >= n then acc
            else if j = i then go (j + 1, acc)
            else
              case Array.sub (table, j) of
                NONE => go (j + 1, acc)
              | SOME (_, hj) =>
                  let
                    val c = PcCollector.commutator defBdg (col, h, hj)
                  in
                    if isIdVec c then go (j + 1, acc)
                    else go (j + 1, c :: acc)
                  end
        in
          go (0, q)
        end

      fun processQueue ([]) = ()
        | processQueue (x :: rest) =
            if isIdVec x then processQueue rest
            else
              let
                val i = PcCollector.depth x
                val e = Vector.sub (x, i)
                val mi = Vector.sub (ro, i)
              in
                case Array.sub (table, i) of
                  NONE =>
                    let
                      val (g, u0, _) = gcdExtInt (e, mi)
                      val u = modPos (u0, mi)
                      val h = if u = 1 then x else PcCollector.pow defBdg (col, x, IntInf.fromInt u)
                      val () = Array.update (table, i, SOME (g, h))
                      val powH = PcCollector.pow defBdg (col, h, IntInf.fromInt (mi div g))
                      val q1 = if isIdVec powH then rest else powH :: rest
                      val remX =
                        let
                          val hq = PcCollector.pow defBdg (col, h, IntInf.fromInt (e div g))
                        in
                          PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq), x)
                        end
                      val q2 = if isIdVec remX then q1 else remX :: q1
                      val q3 = pushComms (i, h, q2)
                    in
                      processQueue q3
                    end
                | SOME (di, hi) =>
                    if e mod di = 0 then
                      let
                        val q = e div di
                        val hq = PcCollector.pow defBdg (col, hi, IntInf.fromInt q)
                        val x' = PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq), x)
                      in
                        processQueue (x' :: rest)
                      end
                    else
                      let
                        val (g, u0, v0) = gcdExtInt (di, e)
                        val u = modPos (u0, mi)
                        val v = modPos (v0, mi)
                        val hu = PcCollector.pow defBdg (col, hi, IntInf.fromInt u)
                        val xv = PcCollector.pow defBdg (col, x, IntInf.fromInt v)
                        val hNew = PcCollector.mul defBdg (col, hu, xv)
                        val () = Array.update (table, i, SOME (g, hNew))
                        val powH = PcCollector.pow defBdg (col, hNew, IntInf.fromInt (mi div g))
                        val remOld =
                          let
                            val hq = PcCollector.pow defBdg (col, hNew, IntInf.fromInt (di div g))
                          in
                            PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq), hi)
                          end
                        val remX =
                          let
                            val hq = PcCollector.pow defBdg (col, hNew, IntInf.fromInt (e div g))
                          in
                            PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq), x)
                          end
                        val q1 = if isIdVec powH then rest else powH :: rest
                        val q2 = if isIdVec remOld then q1 else remOld :: q1
                        val q3 = if isIdVec remX then q2 else remX :: q2
                        val q4 = pushComms (i, hNew, q3)
                      in
                        processQueue q4
                      end
              end

      val () = processQueue gens

      (* Canonical right-echelonization: for each i, reduce hi[j] into [0, dj - 1] for pivots j > i. *)
      fun echelonize i =
        if i < 0 then ()
        else
          (case Array.sub (table, i) of
             NONE => echelonize (i - 1)
           | SOME (di, hi0) =>
               let
                 fun reduceAt (j, cur) =
                   if j >= n then cur
                   else
                     case Array.sub (table, j) of
                       NONE => reduceAt (j + 1, cur)
                     | SOME (dj, hj) =>
                         let
                           val ej = Vector.sub (cur, j)
                         in
                           if ej < dj then reduceAt (j + 1, cur)
                           else
                             let
                               val q = ej div dj
                               val mj = Vector.sub (ro, j)
                               val rj = mj div dj
                               val factor = rj - q
                               val hjPow = PcCollector.pow defBdg (col, hj, IntInf.fromInt factor)
                               val cur' = PcCollector.mul defBdg (col, cur, hjPow)
                             in
                               reduceAt (j + 1, cur')
                             end
                         end
                 val hiCanon = reduceAt (i + 1, hi0)
                 val () = Array.update (table, i, SOME (di, hiCanon))
               in
                 echelonize (i - 1)
               end)

      val () = echelonize (n - 1)

      fun collect (i, acc) =
        if i < 0 then Vector.fromList acc
        else
          case Array.sub (table, i) of
            NONE => collect (i - 1, acc)
          | SOME (di, hi) =>
              collect (i - 1, {
                depth = i,
                lead = di,
                relOrd = Vector.sub (ro, i) div di,
                elt = hi
              } :: acc)
    in
      collect (n - 1, [])
    end

  fun trivialSubgroup (g : t) : t =
    makeFromCgs (#ambient g, #ambientKey g, Vector.fromList [])

  (* ---- Public Construction and Basic Inspection ---- *)

  fun fromCollector (col : collector) : t =
    if not (PcCollector.isConsistent defBdg col) then
      E.raiseError (E.Domain, "PcGroup.fromCollector", "collector presentation is not consistent")
    else
      makeFull col

  fun fromPresentation (bdg : budget) (pres : presentation) : t =
    let
      val col = PcCollector.init pres
    in
      if not (PcCollector.isConsistent bdg col) then
        E.raiseError (E.Domain, "PcGroup.fromPresentation", "PC presentation is not consistent")
      else
        makeFull col
    end

  fun collector (g : t) : collector = #subCol g
  fun order (g : t) : IntInf.int = #order g
  fun numPcGens (g : t) : int = Vector.length (#cgs g)
  fun pcGens (g : t) : elt list = Vector.foldr (fn (e, acc) => #elt e :: acc) [] (#cgs g)
  fun identity (g : t) : elt = PcCollector.identity (#ambient g)
  fun exponents (x : elt) : int vector = x

  fun member (g : t, x : elt) : bool =
    if #isFull g then validAmbientVec (#ambient g, x)
    else memberCgs (#ambient g, #cgs g, x)

  fun checkMember (oper : string, g : t, x : elt) : unit =
    let
      val n = PcCollector.numGens (#ambient g)
    in
      if Vector.length x <> n then
        E.raiseError
          (E.DimensionMismatch, oper,
           "exponent vector length " ^ Int.toString (Vector.length x)
           ^ " does not match ambient length " ^ Int.toString n)
      else if not (member (g, x)) then
        E.raiseError (E.Domain, oper, "element does not belong to PC group")
      else ()
    end

  fun fromExponents (g : t, v : int vector) : elt =
    let
      val () = checkMember ("PcGroup.fromExponents", g, v)
    in
      v
    end

  fun mul (g : t, a : elt, b : elt) : elt =
    (checkMember ("PcGroup.mul", g, a);
     checkMember ("PcGroup.mul", g, b);
     PcCollector.mul defBdg (#ambient g, a, b))

  fun inv (g : t, a : elt) : elt =
    (checkMember ("PcGroup.inv", g, a);
     PcCollector.inv defBdg (#ambient g, a))

  fun pow (g : t, a : elt, k : IntInf.int) : elt =
    (checkMember ("PcGroup.pow", g, a);
     PcCollector.pow defBdg (#ambient g, a, k))

  fun conjugate (g : t, x : elt, y : elt) : elt =
    (checkMember ("PcGroup.conjugate", g, x);
     checkMember ("PcGroup.conjugate", g, y);
     PcCollector.conjugate defBdg (#ambient g, x, y))

  fun commutator (g : t, x : elt, y : elt) : elt =
    (checkMember ("PcGroup.commutator", g, x);
     checkMember ("PcGroup.commutator", g, y);
     PcCollector.commutator defBdg (#ambient g, x, y))

  fun elemOrder (g : t, x : elt) : IntInf.int =
    (checkMember ("PcGroup.elemOrder", g, x);
     PcCollector.elemOrder defBdg (#ambient g, x))

  fun random (g : t, rng : Random.gen) : elt * Random.gen =
    let
      val cgs = #cgs g
      val k = Vector.length cgs
      val col = #ambient g
      fun go (i, acc, r) =
        if i >= k then (acc, r)
        else
          let
            val entry = Vector.sub (cgs, i)
            val (e, r') = Random.int (0, #relOrd entry - 1) r
            val acc' =
              if e = 0 then acc
              else PcCollector.mul defBdg (col, acc, PcCollector.pow defBdg (col, #elt entry, IntInf.fromInt e))
          in
            go (i + 1, acc', r')
          end
    in
      go (0, identity g, rng)
    end

  fun elements (bdg : budget) (g : t) : elt list =
    let
      val ord = #order g
      val maxC = IntInf.fromInt (#maxCosets bdg)
      val () =
        if IntInf.> (ord, maxC) then
          E.raiseError
            (E.Budget, "PcGroup.elements",
             "group order " ^ IntInf.toString ord ^ " exceeds maxCosets " ^ Int.toString (#maxCosets bdg))
        else ()
      val cgs = #cgs g
      val k = Vector.length cgs
      val col = #ambient g
      fun build (i, curList) =
        if i < 0 then curList
        else
          let
            val entry = Vector.sub (cgs, i)
            val r = #relOrd entry
            val hi = #elt entry
            val pows = Vector.tabulate (r, fn e => PcCollector.pow defBdg (col, hi, IntInf.fromInt e))
            val nextList =
              List.concat
                (List.tabulate (r, fn e =>
                  let
                    val pe = Vector.sub (pows, e)
                  in
                    if e = 0 then curList
                    else List.map (fn x => PcCollector.mul defBdg (col, pe, x)) curList
                  end))
          in
            build (i - 1, nextList)
          end
    in
      build (k - 1, [identity g])
    end

  fun isAbelian (g : t) : bool =
    let
      val cgs = #cgs g
      val k = Vector.length cgs
      val col = #ambient g
      fun check (i, j) =
        if i >= k - 1 then true
        else if j >= k then check (i + 1, i + 2)
        else
          let
            val c = PcCollector.commutator defBdg (col, #elt (Vector.sub (cgs, i)), #elt (Vector.sub (cgs, j)))
          in
            isIdVec c andalso check (i, j + 1)
          end
    in
      check (0, 1)
    end

  fun groupCtx (g : t) : elt RingCtx.group_ctx = {
    name = "PcGroup(|G|=" ^ IntInf.toString (#order g) ^ ")",
    isAbelian = isAbelian g,
    identity = identity g,
    isIdentity = isIdVec,
    equal = fn (a, b) => a = b,
    compare = compareIntVec,
    toString = vecToString,
    mul = fn (a, b) => mul (g, a, b),
    inv = fn a => inv (g, a),
    pow = fn (a, k) => pow (g, a, k),
    orderOpt = SOME (#order g),
    randomOpt = SOME (fn rng => random (g, rng))
  }

  (* ---- Standard Constructors ---- *)

  fun cyclic (n : int) : t =
    if n < 1 then
      E.raiseError (E.Domain, "PcGroup.cyclic", "cyclic order must be >= 1")
    else if n = 1 then
      makeFull (PcCollector.init {relOrders = Vector.fromList [], powers = Vector.fromList [], conjugates = []})
    else
      let
        val ps = trialFactorInt n
        val k = List.length ps
        val ro = Vector.fromList ps
        val powers = Vector.tabulate (k, fn i => if i + 1 < k then [(i + 1, 1)] else [])
      in
        makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = []})
      end

  fun dihedral (n : int) : t =
    if n < 2 then
      E.raiseError (E.Domain, "PcGroup.dihedral", "dihedral parameter must be >= 2")
    else
      let
        val cn = cyclic n
        val cCol = #ambient cn
        val k = PcCollector.numGens cCol
        val cRo = PcCollector.relOrders cCol
        val ro = Vector.tabulate (k + 1, fn i => if i = 0 then 2 else Vector.sub (cRo, i - 1))
        val powers =
          Vector.tabulate (k + 1, fn i =>
            if i = 0 then []
            else if i < k then [(i + 1, 1)]
            else [])
        val conjs =
          List.tabulate (k, fn j =>
            let
              val gjInv = PcCollector.inv defBdg (cCol, PcCollector.generator (cCol, j))
              val w = List.map (fn (idx, e) => (idx + 1, e)) (expVecToWord gjInv)
            in
              (j + 1, 0, w)
            end)
      in
        makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = conjs})
      end

  fun elementaryAbelian (p : int, k : int) : t =
    if p < 2 orelse not (Prime.isPrime (IntInf.fromInt p)) then
      E.raiseError (E.NotPrime, "PcGroup.elementaryAbelian", "p must be prime")
    else if k < 0 then
      E.raiseError (E.Domain, "PcGroup.elementaryAbelian", "rank must be >= 0")
    else
      makeFull (PcCollector.init {
        relOrders = Vector.tabulate (k, fn _ => p),
        powers = Vector.tabulate (k, fn _ => []),
        conjugates = []
      })

  fun extraspecial (pInf : IntInf.int, n : int, sign : int) : t =
    if not (Prime.isPrime pInf) then
      E.raiseError (E.NotPrime, "PcGroup.extraspecial", "p must be prime")
    else if n < 1 orelse (sign <> 1 andalso sign <> ~1) then
      E.raiseError (E.Domain, "PcGroup.extraspecial", "require n >= 1 and sign in {1, ~1}")
    else
      let
        val p = IntInf.toInt pInf handle Overflow =>
          E.raiseError (E.Domain, "PcGroup.extraspecial", "prime p exceeds int range")
        val numG = 2 * n + 1
        val zIdx = 2 * n
        val ro = Vector.tabulate (numG, fn _ => p)
        val powers =
          Vector.tabulate (numG, fn i =>
            if sign = 1 then []
            else if p = 2 then
              if i = 0 orelse i = 1 then [(zIdx, 1)] else []
            else
              if i = 0 then [(zIdx, 1)] else [])
        (* [x_i, y_i] = z => x_i^-1 * y_i * x_i = y_i * z^(p-1) *)
        val conjs =
          List.tabulate (n, fn i => (2 * i + 1, 2 * i, [(2 * i + 1, 1), (zIdx, p - 1)]))
      in
        makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = conjs})
      end

  fun directProduct (g : t, h : t) : t =
    let
      val c1 = #subCol g
      val c2 = #subCol h
      val n1 = PcCollector.numGens c1
      val n2 = PcCollector.numGens c2
      val k1 = extractAmbientKey c1
      val k2 = extractAmbientKey c2
      val ro = Vector.tabulate (n1 + n2, fn i =>
        if i < n1 then Vector.sub (#relOrders k1, i) else Vector.sub (#relOrders k2, i - n1))
      fun shiftWord (s, w) = List.map (fn (idx, e) => (idx + s, e)) w
      val powers = Vector.tabulate (n1 + n2, fn i =>
        if i < n1 then expVecToWord (Vector.sub (#powers k1, i))
        else shiftWord (n1, expVecToWord (Vector.sub (#powers k2, i - n1))))
      fun collectConjs (key : ambient_key, shift : int, acc) =
        let
          val m = Vector.length (#relOrders key)
          fun go (j, i, a) =
            if j >= m then a
            else if i >= j then go (j + 1, 0, a)
            else
              let
                val w = shiftWord (shift, expVecToWord (Vector.sub (Vector.sub (#conjs key, j), i)))
              in
                go (j, i + 1, (j + shift, i + shift, w) :: a)
              end
        in
          go (1, 0, acc)
        end
      val conjs = collectConjs (k2, n1, collectConjs (k1, 0, []))
    in
      makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = conjs})
    end

  fun wreathProduct (bdg : budget) (g : t, h : t) : t =
    let
      val hElems = elements bdg h
      val m = List.length hElems
      val cG = #subCol g
      val cH = #subCol h
      val nG = PcCollector.numGens cG
      val nH = PcCollector.numGens cH
      val totalN = nH + m * nG
      val () = GroupBudget.checkCosets (bdg, "PcGroup.wreathProduct", totalN)
      val keyG = extractAmbientKey cG
      val keyH = extractAmbientKey cH
      val hVec = Vector.fromList hElems
      val hIndexMap =
        let
          fun go (i, mp) =
            if i >= m then mp
            else go (i + 1, OrdMap.insert compareIntVec (mp, Vector.sub (hVec, i), i))
        in
          go (0, OrdMap.Empty)
        end
      fun idxOfH x =
        case OrdMap.find compareIntVec (hIndexMap, x) of
          SOME i => i
        | NONE => E.raiseError (E.Domain, "PcGroup.wreathProduct", "internal H index lookup failed")
      val ro = Vector.tabulate (totalN, fn idx =>
        if idx < nH then Vector.sub (#relOrders keyH, idx)
        else Vector.sub (#relOrders keyG, (idx - nH) mod nG))
      fun shiftWord (s, w) = List.map (fn (i, e) => (i + s, e)) w
      val powers = Vector.tabulate (totalN, fn idx =>
        if idx < nH then expVecToWord (Vector.sub (#powers keyH, idx))
        else
          let
            val copy = (idx - nH) div nG
            val r = (idx - nH) mod nG
          in
            shiftWord (nH + copy * nG, expVecToWord (Vector.sub (#powers keyG, r)))
          end)
      val hConjs =
        let
          fun go (j, i, acc) =
            if j >= nH then acc
            else if i >= j then go (j + 1, 0, acc)
            else
              go (j, i + 1, (j, i, expVecToWord (Vector.sub (Vector.sub (#conjs keyH, j), i))) :: acc)
        in
          go (1, 0, [])
        end
      val gCopyConjs =
        let
          fun goCopy (c, acc) =
            if c >= m then acc
            else
              let
                val base = nH + c * nG
                fun goPair (j, i, a) =
                  if j >= nG then a
                  else if i >= j then goPair (j + 1, 0, a)
                  else
                    let
                      val w = shiftWord (base, expVecToWord (Vector.sub (Vector.sub (#conjs keyG, j), i)))
                    in
                      goPair (j, i + 1, (base + j, base + i, w) :: a)
                    end
              in
                goCopy (c + 1, goPair (1, 0, acc))
              end
        in
          goCopy (0, hConjs)
        end
      val hGens = Vector.fromList (pcGens h)
      val crossConjs =
        let
          fun goH (hi, acc) =
            if hi >= nH then acc
            else
              let
                val xt = Vector.sub (hGens, hi)
                fun goCopy (c, a) =
                  if c >= m then a
                  else
                    let
                      val c' = idxOfH (mul (h, Vector.sub (hVec, c), xt))
                      fun goR (r, a2) =
                        if r >= nG then a2
                        else goR (r + 1, (nH + c * nG + r, hi, [(nH + c' * nG + r, 1)]) :: a2)
                    in
                      goCopy (c + 1, goR (0, a))
                    end
              in
                goH (hi + 1, goCopy (0, acc))
              end
        in
          goH (0, gCopyConjs)
        end
    in
      makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = crossConjs})
    end

  fun fromAbelianGroup (ab : AbelianGroup.t) : {group : t, iso : (AbelianGroup.elt, elt) MathMap.iso} =
    if not (AbelianGroup.isFinite ab) then
      E.raiseError (E.Domain, "PcGroup.fromAbelianGroup", "abelian group must be finite")
    else
      let
        val invs = AbelianGroup.invariants ab
        (* Factor each invariant d_j into primes so the PC presentation is prime-refined. *)
        val invFactors : (int * int list) list =
          List.map (fn d =>
            let
              val dInt = IntInf.toInt d handle Overflow =>
                E.raiseError (E.Domain, "PcGroup.fromAbelianGroup", "invariant exceeds int range")
            in
              (dInt, trialFactorInt dInt)
            end) invs
        val blockSlices : (int * int list) vector =
          let
            fun go ([], _, acc) = Vector.fromList (List.rev acc)
              | go ((_, ps) :: rest, off, acc) =
                  go (rest, off + List.length ps, (off, ps) :: acc)
          in
            go (invFactors, 0, [])
          end
        val flatPrimes : int list = List.concat (List.map #2 invFactors)
        val n = List.length flatPrimes
        val powersArr = Array.array (n, ([] : (int * int) list))
        val () =
          Vector.app (fn (off, ps) =>
            let
              val len = List.length ps
              fun go i =
                if i + 1 >= len then ()
                else (Array.update (powersArr, off + i, [(off + i + 1, 1)]); go (i + 1))
            in
              go 0
            end) blockSlices
        val pcg =
          makeFull (PcCollector.init {
            relOrders = Vector.fromList flatPrimes,
            powers = Vector.tabulate (n, fn i => Array.sub (powersArr, i)),
            conjugates = []
          })
        fun fwdFn (x : AbelianGroup.elt) : elt =
          let
            val coords = AbelianGroup.toCoords x
            val out = Array.array (n, 0)
            val () =
              Vector.appi (fn (bIdx, (off, ps)) =>
                let
                  val c0 = IntInf.toInt (Vector.sub (coords, bIdx))
                  fun decomp ([], _, _) = ()
                    | decomp (p :: rest, idx, rem) =
                        (Array.update (out, idx, rem mod p);
                         decomp (rest, idx + 1, rem div p))
                in
                  decomp (ps, off, c0)
                end) blockSlices
          in
            Vector.tabulate (n, fn i => Array.sub (out, i))
          end
        fun bwdFn (v : elt) : AbelianGroup.elt =
          let
            val () = checkMember ("PcGroup.fromAbelianGroup.bwd", pcg, v)
            val coords =
              Vector.tabulate (Vector.length blockSlices, fn bIdx =>
                let
                  val (off, ps) = Vector.sub (blockSlices, bIdx)
                  fun recomb ([], _, _, acc) = acc
                    | recomb (p :: rest, idx, mult, acc) =
                        recomb (rest, idx + 1, IntInf.* (mult, IntInf.fromInt p),
                                IntInf.+ (acc, IntInf.* (mult, IntInf.fromInt (Vector.sub (v, idx)))))
                in
                  recomb (ps, off, oneI, zeroI)
                end)
          in
            AbelianGroup.fromCoords (ab, coords)
          end
        val fwdMap = MathMap.totalMap {
          domainName = "AbelianGroup",
          codomainName = "PcGroup",
          apply = fwdFn,
          preimageOpt = SOME (fn y => if member (pcg, y) then SOME (bwdFn y) else NONE)
        }
        val bwdMap = MathMap.totalMap {
          domainName = "PcGroup",
          codomainName = "AbelianGroup",
          apply = bwdFn,
          preimageOpt = SOME (fn x => SOME (fwdFn x))
        }
        val fwdHom = MathMap.makeHom {
          kind = MathMap.GroupHom, map = fwdMap,
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME (pcGens pcg)
        }
        val bwdHom = MathMap.makeHom {
          kind = MathMap.GroupHom, map = bwdMap,
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME (GroupOps.abelianGenerators ab)
        }
      in
        {group = pcg, iso = MathMap.makeIso (fwdHom, bwdHom)}
      end

  (* ---- Subgroups, Membership, Normality, Index, Quotient ---- *)

  fun igs (g : t, gens : elt list) : igs =
    let
      val () = List.app (fn x => checkMember ("PcGroup.igs", g, x)) gens
      val cgs = computeCgs (#ambient g, gens)
    in
      Vector.foldr (fn (e, acc) => #elt e :: acc) [] cgs
    end

  fun subgroup (g : t, gens : elt list) : t =
    let
      val () = List.app (fn x => checkMember ("PcGroup.subgroup", g, x)) gens
      val cgs = computeCgs (#ambient g, gens)
    in
      makeFromCgs (#ambient g, #ambientKey g, cgs)
    end

  fun equal (g : t, h : t) : bool =
    sameAmbient (g, h) andalso #cgs g = #cgs h

  fun isSubgroup (h : t, g : t) : bool =
    sameAmbient (h, g) andalso
    Vector.all (fn entry => member (g, #elt entry)) (#cgs h)

  fun isNormal (n : t, g : t) : bool =
    isSubgroup (n, g) andalso
    let
      val col = #ambient g
      val cgsN = #cgs n
      val cgsG = #cgs g
    in
      Vector.all (fn en =>
        Vector.all (fn eg =>
          member (n, PcCollector.conjugate defBdg (col, #elt en, #elt eg))) cgsG) cgsN
    end

  fun index (g : t, h : t) : IntInf.int =
    if not (isSubgroup (h, g)) then
      E.raiseError (E.Domain, "PcGroup.index", "h is not a subgroup of g")
    else
      IntInf.quot (#order g, #order h)

  fun normalClosure (g : t, h : t) : t =
    if not (isSubgroup (h, g)) then
      E.raiseError (E.Domain, "PcGroup.normalClosure", "h is not a subgroup of g")
    else
      let
        val col = #ambient g
        val gGens = pcGens g
        fun loop (curCgs : cgs_entry vector) : cgs_entry vector =
          let
            val curGens = Vector.foldr (fn (e, acc) => #elt e :: acc) [] curCgs
            fun gather ([], acc) = acc
              | gather (a :: restA, acc) =
                  let
                    fun goG ([], acc2) = acc2
                      | goG (b :: restB, acc2) =
                          let
                            val c = PcCollector.conjugate defBdg (col, a, b)
                          in
                            if memberCgs (col, curCgs, c) then goG (restB, acc2)
                            else goG (restB, c :: acc2)
                          end
                  in
                    gather (restA, goG (gGens, acc))
                  end
            val extras = gather (curGens, [])
          in
            if List.null extras then curCgs
            else loop (computeCgs (col, extras @ curGens))
          end
      in
        makeFromCgs (#ambient g, #ambientKey g, loop (#cgs h))
      end

  fun commutatorSubgroup (g : t, a : t, b : t) : t =
    let
      val col = #ambient g
      val aGens = pcGens a
      val bGens = pcGens b
      val comms =
        List.concat
          (List.map (fn x =>
            List.map (fn y => PcCollector.commutator defBdg (col, x, y)) bGens) aGens)
      val base = subgroup (g, comms)
      val joinAB = subgroup (g, aGens @ bGens)
    in
      normalClosure (joinAB, base)
    end

  fun derivedSubgroup (g : t) : t = commutatorSubgroup (g, g, g)

  fun derivedSeries (g : t) : t list =
    let
      fun go (cur, acc) =
        if #order cur = oneI then List.rev (cur :: acc)
        else
          let
            val nxt = derivedSubgroup cur
          in
            if equal (nxt, cur) then List.rev (cur :: acc)
            else go (nxt, cur :: acc)
          end
    in
      go (g, [])
    end

  fun lowerCentralSeries (g : t) : t list =
    let
      fun go (cur, acc) =
        let
          val nxt = commutatorSubgroup (g, cur, g)
        in
          if equal (nxt, cur) then List.rev (cur :: acc)
          else go (nxt, cur :: acc)
        end
    in
      go (g, [])
    end

  fun isNilpotent (g : t) : bool =
    #order (List.last (lowerCentralSeries g)) = oneI

  fun isPGroup (g : t) : (IntInf.int * int) option =
    if IntInf.<= (#order g, oneI) then NONE
    else Prime.isPrimePower (#order g)

  fun pCentralSeries (g : t, p : IntInf.int) : t list =
    if not (Prime.isPrime p) then
      E.raiseError (E.NotPrime, "PcGroup.pCentralSeries", "p must be prime")
    else
      let
        val col = #ambient g
        fun nextTerm (cur : t) : t =
          let
            val comm = commutatorSubgroup (g, cur, g)
            val pows = List.map (fn x => PcCollector.pow defBdg (col, x, p)) (pcGens cur)
          in
            normalClosure (g, subgroup (g, pcGens comm @ pows))
          end
        fun go (cur, acc) =
          let
            val nxt = nextTerm cur
          in
            if equal (nxt, cur) then List.rev (cur :: acc)
            else go (nxt, cur :: acc)
          end
      in
        go (g, [])
      end

  fun quotient (g : t, n : t) : {quot : t, hom : (elt, elt) MathMap.hom} =
    if not (isNormal (n, g)) then
      E.raiseError (E.Domain, "PcGroup.quotient", "n is not a normal subgroup of g")
    else
      let
        val col = #ambient g
        val ambientN = PcCollector.numGens col
        val ambientRo = PcCollector.relOrders col
        val cgsG = #cgs g
        val cgsN = #cgs n
        val nByDepth : cgs_entry option vector =
          let
            val arr = Array.array (ambientN, NONE)
            val () = Vector.app (fn e => Array.update (arr, #depth e, SOME e)) cgsN
          in
            Vector.tabulate (ambientN, fn i => Array.sub (arr, i))
          end

        type step_info = {
          depth : int,
          dG : int,
          hG : elt,
          qOrd : int,
          qIdx : int,       (* ~1 if qOrd = 1 *)
          hNOpt : elt option
        }

        val (stepsVec, qGensVec, qRelOrdsVec) =
          let
            val kG = Vector.length cgsG
            fun build (idx, qIdx, sAcc, gAcc, rAcc) =
              if idx >= kG then
                (Vector.fromList (List.rev sAcc),
                 Vector.fromList (List.rev gAcc),
                 Vector.fromList (List.rev rAcc))
              else
                let
                  val eG = Vector.sub (cgsG, idx)
                  val d = #depth eG
                  val dG = #lead eG
                  val (dN, hNOpt) =
                    case Vector.sub (nByDepth, d) of
                      NONE => (Vector.sub (ambientRo, d), NONE)
                    | SOME eN => (#lead eN, SOME (#elt eN))
                  val qOrd = dN div dG
                in
                  if qOrd <= 1 then
                    build (idx + 1, qIdx,
                           {depth = d, dG = dG, hG = #elt eG, qOrd = 1, qIdx = ~1, hNOpt = hNOpt} :: sAcc,
                           gAcc, rAcc)
                  else
                    build (idx + 1, qIdx + 1,
                           {depth = d, dG = dG, hG = #elt eG, qOrd = qOrd, qIdx = qIdx, hNOpt = hNOpt} :: sAcc,
                           #elt eG :: gAcc, qOrd :: rAcc)
                end
          in
            build (0, 0, [], [], [])
          end

        val qN = Vector.length qRelOrdsVec

        fun projectChecked (x : elt) : elt =
          let
            val out = Array.array (qN, 0)
            val kS = Vector.length stepsVec
            fun go (idx, cur) =
              if idx >= kS then
                if isIdVec cur then Vector.tabulate (qN, fn i => Array.sub (out, i))
                else E.raiseError (E.Domain, "PcGroup.quotient.hom", "element not in domain group")
              else
                let
                  val st = Vector.sub (stepsVec, idx)
                  val d = #depth st
                  val e = Vector.sub (cur, d)
                  val dG = #dG st
                in
                  if e = 0 then go (idx + 1, cur)
                  else if e mod dG <> 0 then
                    E.raiseError (E.Domain, "PcGroup.quotient.hom", "element not in domain group")
                  else
                    let
                      val c = e div dG
                      val qOrd = #qOrd st
                      val k = c div qOrd
                      val a = c mod qOrd
                      val () = if #qIdx st >= 0 then Array.update (out, #qIdx st, a) else ()
                      val cur1 =
                        if a = 0 then cur
                        else
                          let
                            val ha = PcCollector.pow defBdg (col, #hG st, IntInf.fromInt a)
                          in
                            PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, ha), cur)
                          end
                      val cur2 =
                        if k = 0 then cur1
                        else
                          case #hNOpt st of
                            NONE => E.raiseError (E.Domain, "PcGroup.quotient", "internal quotient reduction error")
                          | SOME hN =>
                              let
                                val hk = PcCollector.pow defBdg (col, hN, IntInf.fromInt k)
                              in
                                PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hk), cur1)
                              end
                    in
                      go (idx + 1, cur2)
                    end
                end
          in
            if not (member (g, x)) then
              E.raiseError (E.Domain, "PcGroup.quotient.hom", "element does not belong to domain group")
            else
              go (0, x)
          end

        val qPowers =
          Vector.tabulate (qN, fn i =>
            let
              val gi = Vector.sub (qGensVec, i)
              val qi = Vector.sub (qRelOrdsVec, i)
            in
              expVecToWord (projectChecked (PcCollector.pow defBdg (col, gi, IntInf.fromInt qi)))
            end)

        val qConjs =
          let
            fun go (i, j, acc) =
              if i >= qN - 1 then List.rev acc
              else if j >= qN then go (i + 1, i + 2, acc)
              else
                let
                  val gi = Vector.sub (qGensVec, i)
                  val gj = Vector.sub (qGensVec, j)
                  val w = expVecToWord (projectChecked (PcCollector.conjugate defBdg (col, gj, gi)))
                in
                  go (i, j + 1, (j, i, w) :: acc)
                end
          in
            go (0, 1, [])
          end

        val qCol = PcCollector.init {
          relOrders = qRelOrdsVec,
          powers = qPowers,
          conjugates = qConjs
        }
        val quotGrp = makeFull qCol

        fun liftQ (y : elt) : elt option =
          if not (member (quotGrp, y)) then NONE
          else
            let
              fun go (i, acc) =
                if i >= qN then SOME acc
                else
                  let
                    val e = Vector.sub (y, i)
                  in
                    if e = 0 then go (i + 1, acc)
                    else
                      let
                        val gi = Vector.sub (qGensVec, i)
                        val p = PcCollector.pow defBdg (col, gi, IntInf.fromInt e)
                      in
                        go (i + 1, PcCollector.mul defBdg (col, acc, p))
                      end
                  end
            in
              go (0, identity g)
            end

        val m = MathMap.totalMap {
          domainName = "PcGroup",
          codomainName = "PcGroup/N",
          apply = projectChecked,
          preimageOpt = SOME liftQ
        }
        val hom = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = m,
          isInjectiveOpt = SOME (#order n = oneI),
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME (pcGens n),
          imageGensOpt = SOME (pcGens quotGrp)
        }
      in
        {quot = quotGrp, hom = hom}
      end

  fun abelianQuotient (g : t) : {quot : AbelianGroup.t, hom : (elt, AbelianGroup.elt) MathMap.hom} =
    let
      val g' = derivedSubgroup g
      val {quot = q, hom = qHom} = quotient (g, g')
      val k = numPcGens q
      val qCol = #ambient q
      val ro = PcCollector.relOrders qCol
      val relRows =
        Vector.tabulate (k, fn i =>
          let
            val ri = Vector.sub (ro, i)
            val powVec = PcCollector.pow defBdg (qCol, PcCollector.generator (qCol, i), IntInf.fromInt ri)
          in
            Vector.tabulate (k, fn j =>
              if j = i then IntInf.fromInt ri
              else if j > i then IntInf.~ (IntInf.fromInt (Vector.sub (powVec, j)))
              else zeroI)
          end)
      val {group = ab, project = abProj, lift = abLift} = AbelianGroup.fromRelations (k, relRows)
      fun applyFn (x : elt) : AbelianGroup.elt =
        let
          val qx = MathMap.applyHom (qHom, x)
        in
          abProj (Vector.tabulate (k, fn i => IntInf.fromInt (Vector.sub (qx, i))))
        end
      fun preFn (y : AbelianGroup.elt) : elt option =
        let
          val v = abLift y
          fun buildQ (i, acc) =
            if i >= k then acc
            else
              let
                val e = Vector.sub (v, i)
              in
                if e = zeroI then buildQ (i + 1, acc)
                else
                  let
                    val gi = PcCollector.generator (qCol, i)
                    val p = PcCollector.pow defBdg (qCol, gi, e)
                  in
                    buildQ (i + 1, PcCollector.mul defBdg (qCol, acc, p))
                  end
              end
          val qElt = buildQ (0, identity q)
        in
          MathMap.preimageHom (qHom, qElt)
        end
      val m = MathMap.totalMap {
        domainName = "PcGroup",
        codomainName = "AbelianGroup",
        apply = applyFn,
        preimageOpt = SOME preFn
      }
      val hom = MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = m,
        isInjectiveOpt = SOME (#order g' = oneI),
        isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME (pcGens g'),
        imageGensOpt = SOME (GroupOps.abelianGenerators ab)
      }
    in
      {quot = ab, hom = hom}
    end

  (* ---- Homomorphism from Generator Images ---- *)

  fun evalWordInCtx (ctx : 'g RingCtx.group_ctx, imgVec : 'g vector, w : (int * int) list) : 'g =
    List.foldl (fn ((idx, e), acc) =>
      if e = 0 then acc
      else #mul ctx (acc, #pow ctx (Vector.sub (imgVec, idx), IntInf.fromInt e)))
      (#identity ctx) w

  fun homFromImages (g : t, dst : 'g RingCtx.group_ctx, images : 'g list) : (elt, 'g) MathMap.hom =
    let
      val k = numPcGens g
      val () =
        if List.length images <> k then
          E.raiseError
            (E.Domain, "PcGroup.homFromImages",
             "expected " ^ Int.toString k ^ " generator images, got " ^ Int.toString (List.length images))
        else ()
      val imgVec = Vector.fromList images
      val subCol = #subCol g
      val key = extractAmbientKey subCol
      val ro = #relOrders key
      val eqDst = #equal dst
      (* Validate all power relations of subCol *)
      val () =
        let
          fun checkPow i =
            if i >= k then ()
            else
              let
                val lhs = #pow dst (Vector.sub (imgVec, i), IntInf.fromInt (Vector.sub (ro, i)))
                val rhs = evalWordInCtx (dst, imgVec, expVecToWord (Vector.sub (#powers key, i)))
              in
                if not (eqDst (lhs, rhs)) then
                  E.raiseError (E.Domain, "PcGroup.homFromImages", "images fail power relation at generator " ^ Int.toString i)
                else checkPow (i + 1)
              end
        in
          checkPow 0
        end
      (* Validate all conjugate relations of subCol *)
      val () =
        let
          fun checkConj (j, i) =
            if j >= k then ()
            else if i >= j then checkConj (j + 1, 0)
            else
              let
                val gi = Vector.sub (imgVec, i)
                val gj = Vector.sub (imgVec, j)
                val lhs = #mul dst (#mul dst (#inv dst gi, gj), gi)
                val rhs = evalWordInCtx (dst, imgVec, expVecToWord (Vector.sub (Vector.sub (#conjs key, j), i)))
              in
                if not (eqDst (lhs, rhs)) then
                  E.raiseError
                    (E.Domain, "PcGroup.homFromImages",
                     "images fail conjugate relation (" ^ Int.toString j ^ ", " ^ Int.toString i ^ ")")
                else checkConj (j, i + 1)
              end
        in
          checkConj (1, 0)
        end
      fun applyFn (x : elt) : 'g =
        case siftWithExps (#ambient g, #cgs g, x) of
          NONE => E.raiseError (E.Domain, "PcGroup.homFromImages.apply", "element not in domain group")
        | SOME localV => evalWordInCtx (dst, imgVec, expVecToWord localV)
      val m = MathMap.totalMap {
        domainName = "PcGroup",
        codomainName = #name dst,
        apply = applyFn,
        preimageOpt = NONE
      }
    in
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = m,
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME images
      }
    end

  (* ---- Build Isomorphic PC Presentation Aligned to a Normal Series ---- *)

  (* Given a descending normal series G = N_0 > N_1 > ... > N_m = 1 of G where each
     N_k / N_{k+1} is an elementary abelian p_k-group (or arbitrary finite soluble factor
     with chosen prime-order basis elements), builds an isomorphic full prime-refined PC
     group H whose PC series refines the layers, along with explicit forward/backward maps
     and layer slice metadata (startIdx, dim, prime). *)
  type eas_layer = {
    startIdx : int,
    dim : int,
    prime : int
  }

  type eas_aligned = {
    group : t,
    layers : eas_layer vector,
    toAligned : elt -> elt,
    fromAligned : elt -> elt
  }

  (* Compute a normal elementary abelian series G = N_0 > N_1 > ... > N_m = 1 of G,
     returning list of (N_k, N_{k+1}, p_k) layers. *)
  fun computeEasSeries (g : t) : (t * t * int) list =
    let
      val col = #ambient g
      val ds = derivedSeries g
      fun refineAbelian (hi : t, lo : t, acc) =
        let
          val qOrd = IntInf.quot (#order hi, #order lo)
        in
          if qOrd = oneI then acc
          else
            let
              val pInf = hd (distinctPrimeFactorsIntInf qOrd)
              val p = IntInf.toInt pInf
              val hiGens = pcGens hi
              val powGens = List.map (fn x => PcCollector.pow defBdg (col, x, pInf)) hiGens
              val mid = subgroup (g, pcGens lo @ powGens)
              (* Because hi/lo is abelian, mid is characteristic in hi mod lo, hence normal in g! *)
            in
              refineAbelian (mid, lo, (hi, mid, p) :: acc)
            end
        end
      fun walk ([], acc) = List.rev acc
        | walk ([_], acc) = List.rev acc
        | walk (a :: (rest as b :: _), acc) =
            walk (rest, refineAbelian (a, b, acc))
    in
      walk (ds, [])
    end

  (* Build an isomorphic PC group aligned with given normal series layers (N_k, N_{k+1}, p_k)
     where each N_k / N_{k+1} is an elementary abelian p_k-group (or p_k-layer with explicit
     basis elements optional). *)
  fun alignToSeries (g : t, seriesLayers : (t * t * int * elt list option) list) : eas_aligned =
    let
      val col = #ambient g
      (* For each layer (hi, lo, p, basisOpt), pick basis elements in hi generating hi/lo. *)
      fun buildLayers ([], curStart, layerAcc, genAcc, roAcc, chainAcc) =
            (Vector.fromList (List.rev layerAcc),
             Vector.fromList (List.rev genAcc),
             Vector.fromList (List.rev roAcc),
             Vector.fromList (List.rev chainAcc))
        | buildLayers ((hi, lo, p, basisOpt) :: rest, curStart, layerAcc, genAcc, roAcc, chainAcc) =
            let
              val basisElts : elt list =
                case basisOpt of
                  SOME bs => bs
                | NONE =>
                    let
                      val {quot = q, hom = qHom} = quotient (hi, lo)
                      val qGens = pcGens q
                    in
                      List.map (fn y =>
                        case MathMap.preimageHom (qHom, y) of
                          SOME x => x
                        | NONE => E.raiseError (E.Domain, "PcGroup.alignToSeries", "preimage failed")) qGens
                    end
              val dim = List.length basisElts
              (* Build descending chain from hi down to lo by adding basisElts from bottom up *)
              fun mkSubChain ([], curSub, subsAcc, eltsAcc, rosAcc) =
                    (subsAcc, eltsAcc, rosAcc)
                | mkSubChain (b :: bs, curSub, subsAcc, eltsAcc, rosAcc) =
                    let
                      val nextSub = subgroup (g, b :: pcGens curSub)
                    in
                      mkSubChain (bs, nextSub, curSub :: subsAcc, b :: eltsAcc, p :: rosAcc)
                    end
              val (subChainBelow, eltsOrdered, rosOrdered) =
                mkSubChain (List.rev basisElts, lo, [], [], [])
              val layer = {startIdx = curStart, dim = dim, prime = p}
            in
              buildLayers (rest, curStart + dim,
                           layer :: layerAcc,
                           List.revAppend (eltsOrdered, genAcc),
                           List.revAppend (rosOrdered, roAcc),
                           List.revAppend (subChainBelow, chainAcc))
            end

      val (layersVec, gensVec, roVec, chainBelowVec) = buildLayers (seriesLayers, 0, [], [], [], [])
      val n = Vector.length gensVec

      (* Express any x in g in the aligned basis via quotient-chain sifting.
         Note: since each layer is an elementary abelian p-group and we know chainBelowVec[i],
         sifting x mod chainBelowVec[i] is fast and exact! *)
      val sifters : (elt -> int) vector =
        Vector.tabulate (n, fn i =>
          let
            val gi = Vector.sub (gensVec, i)
            val pi = Vector.sub (roVec, i)
            val subBelow = Vector.sub (chainBelowVec, i)
            val subCur = subgroup (g, gi :: pcGens subBelow)
            val {quot = _, hom = qHom} = quotient (subCur, subBelow)
            val imgG = MathMap.applyHom (qHom, gi)
            val giExp = Vector.sub (imgG, 0)
            val invGi = invModInt (giExp, pi)
          in
            fn cur =>
              let
                val imgX = MathMap.applyHom (qHom, cur)
              in
                mulModInt (Vector.sub (imgX, 0), invGi, pi)
              end
          end)

      fun toAligned (x : elt) : elt =
        let
          val () = checkMember ("PcGroup.toAligned", g, x)
          val out = Array.array (n, 0)
          fun go (i, cur) =
            if i >= n then Vector.tabulate (n, fn j => Array.sub (out, j))
            else
              let
                val e = (Vector.sub (sifters, i)) cur
                val () = Array.update (out, i, e)
                val cur' =
                  if e = 0 then cur
                  else
                    let
                      val ge = PcCollector.pow defBdg (col, Vector.sub (gensVec, i), IntInf.fromInt e)
                    in
                      PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, ge), cur)
                    end
              in
                go (i + 1, cur')
              end
        in
          go (0, x)
        end

      fun fromAligned (v : elt) : elt =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val e = Vector.sub (v, i)
              in
                if e = 0 then go (i + 1, acc)
                else
                  let
                    val ge = PcCollector.pow defBdg (col, Vector.sub (gensVec, i), IntInf.fromInt e)
                  in
                    go (i + 1, PcCollector.mul defBdg (col, acc, ge))
                  end
              end
        in
          go (0, identity g)
        end

      val powers =
        Vector.tabulate (n, fn i =>
          let
            val gi = Vector.sub (gensVec, i)
            val pi = Vector.sub (roVec, i)
          in
            expVecToWord (toAligned (PcCollector.pow defBdg (col, gi, IntInf.fromInt pi)))
          end)

      val conjs =
        let
          fun go (i, j, acc) =
            if i >= n - 1 then List.rev acc
            else if j >= n then go (i + 1, i + 2, acc)
            else
              let
                val gi = Vector.sub (gensVec, i)
                val gj = Vector.sub (gensVec, j)
                val w = expVecToWord (toAligned (PcCollector.conjugate defBdg (col, gj, gi)))
              in
                go (i, j + 1, (j, i, w) :: acc)
              end
        in
          go (0, 1, [])
        end

      val alignedGrp = makeFull (PcCollector.init {
        relOrders = roVec,
        powers = powers,
        conjugates = conjs
      })
    in
      {group = alignedGrp, layers = layersVec, toAligned = toAligned, fromAligned = fromAligned}
    end

  fun alignToEas (g : t) : eas_aligned =
    let
      val layers = List.map (fn (hi, lo, p) => (hi, lo, p, NONE)) (computeEasSeries g)
    in
      alignToSeries (g, layers)
    end

  (* Fast quotient of an EAS-aligned group by tail N_k = <g_start, ..., g_{n-1}> (pure prefix slice!). *)
  fun sliceQuotient (aligned : t, cutIdx : int) : t =
    let
      val col = #ambient aligned
      val key = #ambientKey aligned
      val n = PcCollector.numGens col
    in
      if cutIdx >= n then aligned
      else if cutIdx <= 0 then cyclic 1
      else
        let
          val ro = Vector.tabulate (cutIdx, fn i => Vector.sub (#relOrders key, i))
          fun cutVec (v : elt) : (int * int) list =
            let
              fun go (i, acc) =
                if i < 0 then acc
                else
                  let
                    val e = Vector.sub (v, i)
                  in
                    if e = 0 then go (i - 1, acc) else go (i - 1, (i, e) :: acc)
                  end
            in
              go (cutIdx - 1, [])
            end
          val powers = Vector.tabulate (cutIdx, fn i => cutVec (Vector.sub (#powers key, i)))
          fun buildConjs (i, j, acc) =
            if i >= cutIdx - 1 then List.rev acc
            else if j >= cutIdx then buildConjs (i + 1, i + 2, acc)
            else buildConjs (i, j + 1, (j, i, cutVec (Vector.sub (Vector.sub (#conjs key, j), i))) :: acc)
        in
          makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = buildConjs (0, 1, [])})
        end
    end

  fun sliceVec (v : elt, cutIdx : int) : elt =
    Vector.tabulate (cutIdx, fn i => Vector.sub (v, i))

  fun padVec (v : elt, fullN : int) : elt =
    let
      val m = Vector.length v
    in
      Vector.tabulate (fullN, fn i => if i < m then Vector.sub (v, i) else 0)
    end

  fun layerSlice (v : elt, startIdx : int, dim : int) : int vector =
    Vector.tabulate (dim, fn i => Vector.sub (v, startIdx + i))

  fun embedLayerVec (fullN : int, startIdx : int, v : int vector) : elt =
    let
      val dim = Vector.length v
    in
      Vector.tabulate (fullN, fn i =>
        if i >= startIdx andalso i < startIdx + dim then Vector.sub (v, i - startIdx) else 0)
    end

  (* Action matrix M(x) of element x on elementary abelian layer [startIdx, startIdx + dim)
     in group Q (whose bottom layer is [startIdx, startIdx + dim), i.e., N_{k+1} = 1 in Q!).
     Row i of M(x) is the layer coordinates of x^-1 * e_i * x (right action!). *)
  fun layerActionMat (q : t, startIdx : int, dim : int, x : elt) : FpLA.mat =
    let
      val col = #ambient q
    in
      Vector.tabulate (dim, fn i =>
        let
          val ei = PcCollector.generator (col, startIdx + i)
          val conj = PcCollector.conjugate defBdg (col, ei, x)
        in
          layerSlice (conj, startIdx, dim)
        end)
    end

  (* ---- Bottom-Up Polycyclic Orbit-Stabilizer Engine ---- *)

  (* Given a PC subgroup Q (in ambient col) whose CGS elements [q_0, ..., q_{r-1}] all have
     PRIME relative orders (or arbitrary relative orders -- we handle prime directly and factor
     composite cleanly!) acting on the right on a point type `'pt` via `act (pt, g)`,
     computes:
     - `orbit`: map `pt -> cosetRep` (where `act (pt0, cosetRep) = pt`),
     - `stabGens`: list of generators of `Stab_Q(pt0)` (exact IGS when all relOrders prime!). *)
  fun pcOrbitStabilizer
      (bdg : budget,
       oper : string,
       col : PcCollector.t,
       qCgs : cgs_entry vector,
       act : 'pt * elt -> 'pt,
       cmp : 'pt * 'pt -> order,
       pt0 : 'pt)
      : {orbit : ('pt, elt) OrdMap.tree, stabGens : elt list} =
    let
      val idElt = PcCollector.identity col
      val maxPts = #maxCosets bdg

      (* Expand CGS into prime-step sequence from bottom up so every step has prime index! *)
      val primeSteps : (elt * int) list =
        let
          val k = Vector.length qCgs
          fun expandEntry (e : cgs_entry, acc) =
            let
              val r = #relOrd e
              val ps = trialFactorInt r
              fun go ([], _, a) = a
                | go (p :: rest, curElt, a) =
                    let
                      val nxtElt = PcCollector.pow defBdg (col, curElt, IntInf.fromInt p)
                    in
                      go (rest, nxtElt, (curElt, p) :: a)
                    end
            in
              go (ps, #elt e, acc)
            end
          fun go (i, acc) =
            if i >= k then acc
            else go (i + 1, expandEntry (Vector.sub (qCgs, i), acc))
        in
          go (0, [])
        end

      fun step ([], orbMap, orbList, stabAcc) =
            {orbit = orbMap, stabGens = List.rev stabAcc}
        | step ((gElt, p) :: rest, orbMap, orbList, stabAcc) =
            let
              val pt1 = act (pt0, gElt)
            in
              case OrdMap.find cmp (orbMap, pt1) of
                SOME w =>
                  (* gElt * w^-1 fixes pt0! *)
                  let
                    val s = PcCollector.mul defBdg (col, gElt, PcCollector.inv defBdg (col, w))
                  in
                    step (rest, orbMap, orbList, s :: stabAcc)
                  end
              | NONE =>
                  let
                    val curSz = List.length orbList
                    val () =
                      if curSz * p > maxPts then
                        E.raiseError
                          (E.Budget, oper,
                           "PC orbit size " ^ Int.toString (curSz * p) ^ " exceeds maxCosets " ^ Int.toString maxPts)
                      else ()
                    fun addPowers (e, gPow, mAcc, lAcc) =
                      if e >= p then (mAcc, lAcc)
                      else
                        let
                          val (mAcc', lAcc') =
                            List.foldl (fn ((pt, rep), (mp, ls)) =>
                              let
                                val pt' = act (pt, gPow)
                                val rep' = PcCollector.mul defBdg (col, rep, gPow)
                              in
                                (OrdMap.insert cmp (mp, pt', rep'), (pt', rep') :: ls)
                              end) (mAcc, lAcc) orbList
                        in
                          addPowers (e + 1, PcCollector.mul defBdg (col, gPow, gElt), mAcc', lAcc')
                        end
                    val (orbMap', orbList') = addPowers (1, gElt, orbMap, orbList)
                  in
                    step (rest, orbMap', orbList', stabAcc)
                  end
            end

      val initMap = OrdMap.insert cmp (OrdMap.Empty, pt0, idElt)
    in
      step (primeSteps, initMap, [(pt0, idElt)], [])
    end

  (* ---- 1-Cocycle Complements Engine (Elementary Abelian Layer + General Lifting) ---- *)

  (* Given group G and normal elementary abelian p-subgroup V <= G, where G is already in
     an aligned presentation with V = <g_start, ..., g_{n-1}> (bottom layer, dim = d = n - start),
     computes:
     - NONE if V has no complement in G,
     - SOME {rep0, z1Basis, b1Rref, b1Pivs, h1Basis, uLifts, qRelOrders, vStart, dim, prime}
       where every complement corresponds to v in rep0 + Z^1, and H^1 = Z^1 / B^1. *)
  type ea_comp_data = {
    rep0 : FpLA.vec,
    z1Basis : FpLA.vec list,
    b1Rref : FpLA.mat,
    b1Pivs : int vector,
    h1Basis : FpLA.vec list,
    uLifts : elt vector,
    vStart : int,
    dim : int,
    prime : int
  }

  fun solveEaComplements
      (g : t, vStart : int, dim : int, p : int) : ea_comp_data option =
    let
      val col = #ambient g
      val m = vStart  (* number of generators of Q = G / V *)
      val qKey = #ambientKey (sliceQuotient (g, m))
      val qRo = #relOrders qKey
      val uLifts = Vector.tabulate (m, fn i => PcCollector.generator (col, i))
      val uInvLifts = Vector.tabulate (m, fn i => PcCollector.inv defBdg (col, Vector.sub (uLifts, i)))
      val actMats = Vector.tabulate (m, fn i => layerActionMat (g, vStart, dim, Vector.sub (uLifts, i)))
      val actInvMats = Vector.tabulate (m, fn i => FpLA.matInv (p, dim, Vector.sub (actMats, i)))
      val idD = FpLA.idMat dim
      val zeroD = FpLA.zeroMat (dim, dim)

      (* Evaluate a signed generator word [(gen, sign), ...] (where sign in {+1, -1}) symbolically
         at k_t = u_t * v_t, producing (curU in V, coeffs[0..m-1] of d x d matrices). *)
      fun evalSignedWord (letters : (int * int) list) : elt * FpLA.mat vector =
        let
          fun step ([], curU, coeffs) = (curU, coeffs)
            | step ((s, sgn) :: rest, curU, coeffs) =
                if sgn = 1 then
                  let
                    val ms = Vector.sub (actMats, s)
                    val curU' = PcCollector.mul defBdg (col, curU, Vector.sub (uLifts, s))
                    val coeffs' =
                      Vector.tabulate (m, fn t =>
                        let
                          val prod = FpLA.matMul (p, Vector.sub (coeffs, t), ms)
                        in
                          if t = s then FpLA.matAdd (p, prod, idD) else prod
                        end)
                  in
                    step (rest, curU', coeffs')
                  end
                else
                  let
                    val msInv = Vector.sub (actInvMats, s)
                    val curU' = PcCollector.mul defBdg (col, curU, Vector.sub (uInvLifts, s))
                    val coeffs' =
                      Vector.tabulate (m, fn t =>
                        let
                          val prod = FpLA.matMul (p, Vector.sub (coeffs, t), msInv)
                        in
                          if t = s then FpLA.matSub (p, prod, msInv) else prod
                        end)
                  in
                    step (rest, curU', coeffs')
                  end
        in
          step (letters, identity g, Vector.tabulate (m, fn _ => zeroD))
        end

      fun expandPosWord (w : (int * int) list) : (int * int) list =
        List.concat (List.map (fn (s, e) => List.tabulate (e, fn _ => (s, 1))) w)

      fun invertPosWord (w : (int * int) list) : (int * int) list =
        List.rev (List.map (fn (s, _) => (s, ~1)) (expandPosWord w))

      (* Gather all PC relation equations for Q = G / V *)
      val relWords : (int * int) list list =
        let
          val powRels =
            List.tabulate (m, fn i =>
              let
                val ri = Vector.sub (qRo, i)
                val tailW = expVecToWord (Vector.sub (#powers qKey, i))
              in
                List.tabulate (ri, fn _ => (i, 1)) @ invertPosWord tailW
              end)
          fun conjRels (i, j, acc) =
            if i >= m - 1 then List.rev acc
            else if j >= m then conjRels (i + 1, i + 2, acc)
            else
              let
                val tailW = expVecToWord (Vector.sub (Vector.sub (#conjs qKey, j), i))
                val rel = [(i, ~1), (j, 1), (i, 1)] @ invertPosWord tailW
              in
                conjRels (i, j + 1, rel :: acc)
              end
        in
          powRels @ conjRels (0, 1, [])
        end

      val numRels = List.length relWords
      val numVars = m * dim
      val numEqs = numRels * dim
      val rhsArr = Array.array (numEqs, 0)
      val colArr = Array.tabulate (numVars, fn _ => Array.array (numEqs, 0))

      val () =
        let
          fun fillRel ([], _) = ()
            | fillRel (rw :: rest, rIdx) =
                let
                  val (tailElt, coeffs) = evalSignedWord rw
                  val tailV = layerSlice (tailElt, vStart, dim)
                  val eqOff = rIdx * dim
                  fun fillRhs c =
                    if c >= dim then ()
                    else (Array.update (rhsArr, eqOff + c, modPos (~(Vector.sub (tailV, c)), p)); fillRhs (c + 1))
                  val () = fillRhs 0
                  fun fillT t =
                    if t >= m then ()
                    else
                      let
                        val matT = Vector.sub (coeffs, t)
                        val varOff = t * dim
                        fun fillRow r =
                          if r >= dim then ()
                          else
                            let
                              val rowVec = Vector.sub (matT, r)
                              val dstArr = Array.sub (colArr, varOff + r)
                              fun fillCol c =
                                if c >= dim then ()
                                else (Array.update (dstArr, eqOff + c, Vector.sub (rowVec, c)); fillCol (c + 1))
                            in
                              fillCol 0;
                              fillRow (r + 1)
                            end
                      in
                        fillRow 0;
                        fillT (t + 1)
                      end
                  val () = fillT 0
                in
                  fillRel (rest, rIdx + 1)
                end
        in
          fillRel (relWords, 0)
        end

      val aMat = Vector.tabulate (numVars, fn i =>
        let
          val row = Array.sub (colArr, i)
        in
          Vector.tabulate (numEqs, fn j => Array.sub (row, j))
        end)
      val bVec = Vector.tabulate (numEqs, fn j => Array.sub (rhsArr, j))
    in
      case FpLA.solveLeft (p, numVars, numEqs, aMat, bVec) of
        NONE => NONE
      | SOME (rep0, z1Basis) =>
          let
            (* 1-coboundaries B^1: row r is [ (I - M_0)[r], (I - M_1)[r], ..., (I - M_{m-1})[r] ] *)
            val b1Rows =
              List.tabulate (dim, fn r =>
                Vector.tabulate (numVars, fn colIdx =>
                  let
                    val t = colIdx div dim
                    val c = colIdx mod dim
                    val mt = Vector.sub (actMats, t)
                    val entry = (if r = c then 1 else 0) - Vector.sub (Vector.sub (mt, r), c)
                  in
                    modPos (entry, p)
                  end))
            val {rref = b1Rref, pivots = b1Pivs, ...} = FpLA.rref (p, numVars, b1Rows)
            val h1Basis = FpLA.complementBasis (p, numVars, b1Rows, z1Basis)
          in
            SOME {
              rep0 = rep0,
              z1Basis = z1Basis,
              b1Rref = b1Rref,
              b1Pivs = b1Pivs,
              h1Basis = h1Basis,
              uLifts = uLifts,
              vStart = vStart,
              dim = dim,
              prime = p
            }
          end
    end

  fun complementSubgroupFromVec (g : t, data : ea_comp_data, vec : FpLA.vec) : t =
    let
      val col = #ambient g
      val n = PcCollector.numGens col
      val m = #vStart data
      val d = #dim data
      val uLifts = #uLifts data
      val gens =
        List.tabulate (m, fn t =>
          let
            val vt = Vector.tabulate (d, fn c => Vector.sub (vec, t * d + c))
            val vElt = embedLayerVec (n, m, vt)
          in
            PcCollector.mul defBdg (col, Vector.sub (uLifts, t), vElt)
          end)
    in
      subgroup (g, gens)
    end

  (* Enumerate all p^h linear combinations of basis vectors added to baseVec over F_p. *)
  fun enumerateAffineSpace (bdg : budget, oper : string, p : int, baseVec : FpLA.vec, basis : FpLA.vec list) : FpLA.vec list =
    let
      val maxSub = #maxSubgroups bdg
      fun go ([], acc) = acc
        | go (b :: rest, acc) =
            let
              val nextSz = List.length acc * p
              val () =
                if nextSz > maxSub then
                  E.raiseError (E.Budget, oper, "affine space size " ^ Int.toString nextSz ^ " exceeds maxSubgroups")
                else ()
              val nextAcc =
                List.concat
                  (List.tabulate (p, fn c =>
                    if c = 0 then acc
                    else
                      let
                        val cb = FpLA.vecScale (p, c, b)
                      in
                        List.map (fn v => FpLA.vecAdd (p, v, cb)) acc
                      end))
            in
              go (rest, nextAcc)
            end
    in
      go (basis, [baseVec])
    end

  (* ---- Centralizer, Conjugacy, Mecky-Neubuser Conjugacy Classes ---- *)

  (* Core affine action step on a single elementary abelian layer V = [vStart, vStart + d) in Q = C_k / N_{k+1}.
     Given element x in Q (with [x, Q] <= V, so Q/V centralizes x mod V),
     computes:
     - W = im(I - M(x)) (RREF basis in F_p^d),
     - C_V(x) = ker(I - M(x)) (basis in F_p^d),
     - Affine action of Q/V on V/W: `act (u + W, c) = (u * M(c) + [x, c]) mod W`,
     - Lifting helper `liftToCentralizer (x', s)` finding v in V such that [x', s * v] = 0. *)
  fun prepareLayerAffine (q : t, vStart : int, dim : int, p : int, x : elt) =
    let
      val col = #ambient q
      val n = PcCollector.numGens col
      val mx = layerActionMat (q, vStart, dim, x)
      val idD = FpLA.idMat dim
      val iMinusMx = FpLA.matSub (p, idD, mx)
      val cvBasis = FpLA.leftKer (p, dim, dim, iMinusMx)
      val wRows = Vector.foldr op:: [] iMinusMx
      val {rref = wRref, pivots = wPivs, rank = wRank} = FpLA.rref (p, dim, wRows)

      fun reduceModW (u : FpLA.vec) : FpLA.vec =
        FpLA.reduceModRref (p, wRref, wPivs, u)

      fun actAffine (u : FpLA.vec, c : elt) : FpLA.vec =
        let
          val mc = layerActionMat (q, vStart, dim, c)
          val commXC = layerSlice (PcCollector.commutator defBdg (col, x, c), vStart, dim)
          val raw = FpLA.vecAdd (p, FpLA.vecMulMat (p, u, mc), commXC)
        in
          reduceModW raw
        end

      fun solveInW (target : FpLA.vec) : FpLA.vec option =
        case FpLA.solveLeft (p, dim, dim, iMinusMx, target) of
          SOME (v, _) => SOME v
        | NONE => NONE

      fun liftCentGen (xTarget : elt, s : elt) : elt =
        let
          val comm = layerSlice (PcCollector.commutator defBdg (col, xTarget, s), vStart, dim)
          val negComm = FpLA.vecNeg (p, comm)
        in
          case solveInW negComm of
            SOME v => PcCollector.mul defBdg (col, s, embedLayerVec (n, vStart, v))
          | NONE => E.raiseError (E.Domain, "PcGroup.liftCentGen", "internal affine stabilizer mismatch")
        end

      val cvElts = List.map (fn v => embedLayerVec (n, vStart, v)) cvBasis
    in
      {
        mx = mx,
        cvElts = cvElts,
        wRref = wRref,
        wPivs = wPivs,
        wRank = wRank,
        reduceModW = reduceModW,
        actAffine = actAffine,
        solveInW = solveInW,
        liftCentGen = liftCentGen
      }
    end

  fun centralizerElemAligned (bdg : budget, aligned : eas_aligned, xA : elt) : t =
    let
      val gA = #group aligned
      val layers = #layers aligned
      val numL = Vector.length layers

      fun lift (k : int, curC : t) : t =
        if k >= numL then curC
        else
          let
            val layer = Vector.sub (layers, k)
            val vStart = #startIdx layer
            val d = #dim layer
            val p = #prime layer
            val cutNext = vStart + d
            val qFull = sliceQuotient (gA, cutNext)
            val qCol = #ambient qFull
            val xQ = sliceVec (xA, cutNext)
            (* curC currently lives in sliceQuotient (gA, vStart); lift its generators into qFull *)
            val topGens = List.map (fn u => padVec (u, cutNext)) (pcGens curC)
            val topCgs = computeCgs (qCol, topGens)
            val prep = prepareLayerAffine (qFull, vStart, d, p, xQ)
            val {stabGens, ...} =
              pcOrbitStabilizer
                (bdg, "PcGroup.centralizerElem", qCol, topCgs,
                 #actAffine prep, compareIntVec, FpLA.zeroVec d)
            val liftedGens = List.map (fn s => #liftCentGen prep (xQ, s)) stabGens
            val nextC = subgroup (qFull, liftedGens @ #cvElts prep)
          in
            lift (k + 1, nextC)
          end
    in
      if numL = 0 then gA
      else lift (0, cyclic 1)
    end

  fun centralizerElem (bdg : budget) (g : t, x : elt) : t =
    let
      val () = checkMember ("PcGroup.centralizerElem", g, x)
      val aligned = alignToEas g
      val cA = centralizerElemAligned (bdg, aligned, #toAligned aligned x)
    in
      subgroup (g, List.map (#fromAligned aligned) (pcGens cA))
    end

  fun centralizerSubgroup (bdg : budget) (g : t, h : t) : t =
    if not (sameAmbient (g, h)) then
      E.raiseError (E.Domain, "PcGroup.centralizerSubgroup", "subgroups have incompatible ambients")
    else
      let
        (* Iteratively restrict C := C_C(h_i) for each PC generator h_i of h.
           Note: h_i might not lie in C, so we compute C_g(h_i) and intersect, OR
           even cleaner: work inside K = <g, h>, restrict inside C via aligned EAS of K! *)
        val hGens = pcGens h
        val joined = subgroup (makeFull (#ambient g), pcGens g @ hGens)
        val aligned = alignToEas joined
        val gA = subgroup (#group aligned, List.map (#toAligned aligned) (pcGens g))
        val hAGens = List.map (#toAligned aligned) hGens
        val layers = #layers aligned
        val numL = Vector.length layers

        (* Restrict subgroup curSub <= slice(joined, n) to centralizer of element xA *)
        fun centralizeInSub (curSub : t, xA : elt) : t =
          let
            val fullG = #group aligned
            fun lift (k : int, curC : t) : t =
              if k >= numL then curC
              else
                let
                  val layer = Vector.sub (layers, k)
                  val vStart = #startIdx layer
                  val d = #dim layer
                  val p = #prime layer
                  val cutNext = vStart + d
                  val qFull = sliceQuotient (fullG, cutNext)
                  val qCol = #ambient qFull
                  val xQ = sliceVec (xA, cutNext)
                  (* Intersect curSub projected to cutNext with preimage of curC *)
                  val curSubQ = subgroup (qFull, List.map (fn u => sliceVec (u, cutNext)) (pcGens curSub))
                  (* Compute W_sub = curSubQ cap V *)
                  val vSubGens =
                    List.filter (fn u => PcCollector.depth u >= vStart) (pcGens curSubQ)
                  val vSubVecs = List.map (fn u => layerSlice (u, vStart, d)) vSubGens
                  val prep = prepareLayerAffine (qFull, vStart, d, p, xQ)
                  val cvVecs = List.map (fn u => layerSlice (u, vStart, d)) (#cvElts prep)
                  val cvInSub = FpLA.intersectSubspaces (p, d, vSubVecs, cvVecs)
                  val cvInSubElts = List.map (fn v => embedLayerVec (cutNext, vStart, v)) cvInSub

                  (* For each gen u of curC (in slice vStart), lift u into curSubQ! *)
                  val curSubTop = sliceQuotient (fullG, vStart)
                  val curSubTopProj = subgroup (curSubTop, List.map (fn u => sliceVec (u, vStart)) (pcGens curSubQ))
                  val _ = curSubTopProj
                  (* Build lift of curC into curSubQ via sifting in curSubQ mod V *)
                  val curSubQCgs = #cgs curSubQ
                  val topPartCgs =
                    Vector.fromList
                      (List.filter (fn e => #depth e < vStart) (Vector.foldr op:: [] curSubQCgs))
                  fun liftIntoCurSubQ (u : elt) : elt =
                    (* Express u in topPartCgs *)
                    let
                      val topCol = #ambient (sliceQuotient (fullG, vStart))
                      val topCgsSlice =
                        Vector.map (fn e => {
                          depth = #depth e,
                          lead = #lead e,
                          relOrd = #relOrd e,
                          elt = sliceVec (#elt e, vStart)
                        }) topPartCgs
                    in
                      case siftWithExps (topCol, topCgsSlice, u) of
                        NONE => E.raiseError (E.Domain, "PcGroup.centralizerSubgroup", "internal subgroup lift failed")
                      | SOME exps =>
                          let
                            val m = Vector.length exps
                            fun mulAll (i, acc) =
                              if i >= m then acc
                              else
                                let
                                  val e = Vector.sub (exps, i)
                                in
                                  if e = 0 then mulAll (i + 1, acc)
                                  else
                                    let
                                      val ge = PcCollector.pow defBdg (qCol, #elt (Vector.sub (topPartCgs, i)), IntInf.fromInt e)
                                    in
                                      mulAll (i + 1, PcCollector.mul defBdg (qCol, acc, ge))
                                    end
                                end
                          in
                            mulAll (0, identity qFull)
                          end
                    end

                  val topLiftedGens = List.map liftIntoCurSubQ (pcGens curC)
                  val topCgs = computeCgs (qCol, topLiftedGens)
                  (* Restrict W = im(I - M(x)) on vSubVecs instead of all of V! *)
                  val vSubMat = Vector.fromList vSubVecs
                  val kSub = Vector.length vSubMat
                  val idD = FpLA.idMat d
                  val iMinusMx = FpLA.matSub (p, idD, #mx prep)
                  val wSubMat = FpLA.matMul (p, vSubMat, iMinusMx)
                  val {rref = wSubRref, pivots = wSubPivs, ...} =
                    FpLA.rref (p, d, Vector.foldr op:: [] wSubMat)
                  fun actSub (u : FpLA.vec, c : elt) : FpLA.vec =
                    let
                      val mc = layerActionMat (qFull, vStart, d, c)
                      val commXC = layerSlice (PcCollector.commutator defBdg (qCol, xQ, c), vStart, d)
                      val raw = FpLA.vecAdd (p, FpLA.vecMulMat (p, u, mc), commXC)
                    in
                      FpLA.reduceModRref (p, wSubRref, wSubPivs, raw)
                    end
                  val {stabGens, ...} =
                    pcOrbitStabilizer
                      (bdg, "PcGroup.centralizerSubgroup", qCol, topCgs,
                       actSub, compareIntVec, FpLA.zeroVec d)
                  val liftedStab =
                    List.map (fn s =>
                      let
                        val comm = layerSlice (PcCollector.commutator defBdg (qCol, xQ, s), vStart, d)
                        val negComm = FpLA.vecNeg (p, comm)
                      in
                        case FpLA.solveLeft (p, kSub, d, wSubMat, negComm) of
                          SOME (coords, _) =>
                            let
                              val v =
                                if kSub = 0 then FpLA.zeroVec d
                                else FpLA.vecMulMat (p, coords, vSubMat)
                            in
                              PcCollector.mul defBdg (qCol, s, embedLayerVec (cutNext, vStart, v))
                            end
                        | NONE => E.raiseError (E.Domain, "PcGroup.centralizerSubgroup", "internal affine lift failed")
                      end) stabGens
                  val nextC = subgroup (qFull, liftedStab @ cvInSubElts)
                in
                  lift (k + 1, nextC)
                end
          in
            if numL = 0 then curSub else lift (0, cyclic 1)
          end

        val finalA = List.foldl (fn (hx, cur) => centralizeInSub (cur, hx)) gA hAGens
      in
        subgroup (g, List.map (#fromAligned aligned) (pcGens finalA))
      end

  fun center (bdg : budget) (g : t) : t =
    if isAbelian g then g
    else centralizerSubgroup bdg (g, g)

  fun upperCentralSeries (bdg : budget) (g : t) : t list =
    let
      fun go (curZ, acc) =
        let
          val {quot = q, hom = qHom} = quotient (g, curZ)
          val zq = center bdg q
        in
          if #order zq = oneI then List.rev (curZ :: acc)
          else
            let
              val lifts =
                List.map (fn y =>
                  case MathMap.preimageHom (qHom, y) of
                    SOME x => x
                  | NONE => E.raiseError (E.Domain, "PcGroup.upperCentralSeries", "preimage failed")) (pcGens zq)
              val nextZ = subgroup (g, pcGens curZ @ lifts)
            in
              go (nextZ, curZ :: acc)
            end
        end
    in
      go (trivialSubgroup g, [])
    end

  fun isConjugate (bdg : budget) (g : t, x : elt, y : elt) : elt option =
    let
      val () = checkMember ("PcGroup.isConjugate", g, x)
      val () = checkMember ("PcGroup.isConjugate", g, y)
    in
      if x = y then SOME (identity g)
      else if elemOrder (g, x) <> elemOrder (g, y) then NONE
      else
        let
          val aligned = alignToEas g
          val gA = #group aligned
          val colA = #ambient gA
          val layers = #layers aligned
          val numL = Vector.length layers
          val xA0 = #toAligned aligned x
          val yA = #toAligned aligned y

          fun lift (k : int, curC : t, curConj : elt) : elt option =
            if k >= numL then SOME curConj
            else
              let
                val layer = Vector.sub (layers, k)
                val vStart = #startIdx layer
                val d = #dim layer
                val p = #prime layer
                val cutNext = vStart + d
                val qFull = sliceQuotient (gA, cutNext)
                val qCol = #ambient qFull
                val xCur = PcCollector.conjugate defBdg (colA, xA0, curConj)
                val xQ = sliceVec (xCur, cutNext)
                val yQ = sliceVec (yA, cutNext)
                val diffQ = PcCollector.mul defBdg (qCol, PcCollector.inv defBdg (qCol, xQ), yQ)
                val zVec = layerSlice (diffQ, vStart, d)
                val topGens = List.map (fn u => padVec (u, cutNext)) (pcGens curC)
                val topCgs = computeCgs (qCol, topGens)
                val prep = prepareLayerAffine (qFull, vStart, d, p, xQ)
                val {orbit, stabGens} =
                  pcOrbitStabilizer
                    (bdg, "PcGroup.isConjugate", qCol, topCgs,
                     #actAffine prep, compareIntVec, FpLA.zeroVec d)
                val zModW = #reduceModW prep zVec
              in
                case OrdMap.find compareIntVec (orbit, zModW) of
                  NONE => NONE
                | SOME w =>
                    let
                      val commW = layerSlice (PcCollector.commutator defBdg (qCol, xQ, w), vStart, d)
                      val rem = FpLA.vecSub (p, zVec, commW)
                      val vSol =
                        case #solveInW prep rem of
                          SOME v => v
                        | NONE => E.raiseError (E.Domain, "PcGroup.isConjugate", "internal affine lift failed")
                      val stepConjQ = PcCollector.mul defBdg (qCol, w, embedLayerVec (cutNext, vStart, vSol))
                      val stepConjA = padVec (stepConjQ, PcCollector.numGens colA)
                      val nextConj = PcCollector.mul defBdg (colA, curConj, stepConjA)
                      (* Centralizer of xQ in qFull, conjugated by stepConjQ gives centralizer of yQ! *)
                      val liftedGens = List.map (fn s => #liftCentGen prep (xQ, s)) stabGens
                      val centX = subgroup (qFull, liftedGens @ #cvElts prep)
                      val centY =
                        subgroup (qFull, List.map (fn u => PcCollector.conjugate defBdg (qCol, u, stepConjQ)) (pcGens centX))
                    in
                      lift (k + 1, centY, nextConj)
                    end
              end
        in
          case (if numL = 0 then SOME (identity gA) else lift (0, cyclic 1, identity gA)) of
            NONE => NONE
          | SOME cA => SOME (#fromAligned aligned cA)
        end
    end

  (* Mecky-Neubuser conjugacy classes via elementary-abelian lifting *)
  fun conjugacyClasses (bdg : budget) (g : t) : conj_class list =
    if #order g = oneI then
      [{rep = identity g, order = oneI, length = oneI, centralizer = g}]
    else
      let
        val aligned = alignToEas g
        val gA = #group aligned
        val layers = #layers aligned
        val numL = Vector.length layers
        val maxSub = #maxSubgroups bdg

        (* Enumerate all canonical vectors in V / W = F_p^d reduced modulo W (free columns only!). *)
        fun enumerateQuotSpace (p : int, d : int, wPivs : int vector) : FpLA.vec list =
          let
            val isPiv = Array.array (d, false)
            val () = Vector.app (fn c => Array.update (isPiv, c, true)) wPivs
            fun freeCols (i, acc) =
              if i >= d then List.rev acc
              else if Array.sub (isPiv, i) then freeCols (i + 1, acc)
              else freeCols (i + 1, i :: acc)
            val fCols = freeCols (0, [])
            val baseBasis =
              List.map (fn c => Vector.tabulate (d, fn j => if j = c then 1 else 0)) fCols
          in
            enumerateAffineSpace (bdg, "PcGroup.conjugacyClasses", p, FpLA.zeroVec d, baseBasis)
          end

        fun lift (k : int, classes : (elt * t) list) : (elt * t) list =
          if k >= numL then classes
          else
            let
              val layer = Vector.sub (layers, k)
              val vStart = #startIdx layer
              val d = #dim layer
              val p = #prime layer
              val cutNext = vStart + d
              val qFull = sliceQuotient (gA, cutNext)
              val qCol = #ambient qFull

              fun liftOne ((xPrev, cPrev), accClasses) =
                let
                  val xQ = padVec (xPrev, cutNext)
                  val topGens = List.map (fn u => padVec (u, cutNext)) (pcGens cPrev)
                  val topCgs = computeCgs (qCol, topGens)
                  val prep = prepareLayerAffine (qFull, vStart, d, p, xQ)
                  val allPts = enumerateQuotSpace (p, d, #wPivs prep)

                  fun coverPts ([], visited, acc) = acc
                    | coverPts (pt :: rest, visited, acc) =
                        if Option.isSome (OrdMap.find compareIntVec (visited, pt)) then
                          coverPts (rest, visited, acc)
                        else
                          let
                            val {orbit, stabGens} =
                              pcOrbitStabilizer
                                (bdg, "PcGroup.conjugacyClasses", qCol, topCgs,
                                 #actAffine prep, compareIntVec, pt)
                            val visited' =
                              List.foldl (fn ((opPt, _), mp) => OrdMap.insert compareIntVec (mp, opPt, ()))
                                visited (OrdMap.toList orbit)
                            val xNew = PcCollector.mul defBdg (qCol, xQ, embedLayerVec (cutNext, vStart, pt))
                            val liftedStab = List.map (fn s => #liftCentGen prep (xNew, s)) stabGens
                            val cNew = subgroup (qFull, liftedStab @ #cvElts prep)
                            val acc' = (xNew, cNew) :: acc
                            val () =
                              if List.length acc' > maxSub then
                                E.raiseError (E.Budget, "PcGroup.conjugacyClasses", "conjugacy class count exceeds maxSubgroups")
                              else ()
                          in
                            coverPts (rest, visited', acc')
                          end
                in
                  coverPts (allPts, OrdMap.Empty, accClasses)
                end

              val nextClasses = List.foldl liftOne [] classes
            in
              lift (k + 1, nextClasses)
            end

        val rawClasses = lift (0, [(identity (cyclic 1), cyclic 1)])
        val totalOrd = #order g
      in
        List.map (fn (repA, centA) =>
          let
            val rep = #fromAligned aligned repA
            val cent = subgroup (g, List.map (#fromAligned aligned) (pcGens centA))
            val len = IntInf.quot (totalOrd, #order cent)
          in
            {rep = rep, order = elemOrder (g, rep), length = len, centralizer = cent}
          end) rawClasses
      end

  (* ---- Normalizer & Glasby Intersection via Elementary-Abelian Lifting ---- *)

  fun normalizer (bdg : budget) (g : t, h : t) : t =
    if not (isSubgroup (h, g)) then
      E.raiseError (E.Domain, "PcGroup.normalizer", "h is not a subgroup of g")
    else if isNormal (h, g) then g
    else
      let
        val aligned = alignToEas g
        val gA = #group aligned
        val hA = subgroup (gA, List.map (#toAligned aligned) (pcGens h))
        val layers = #layers aligned
        val numL = Vector.length layers

        fun lift (k : int, curU : t) : t =
          if k >= numL then curU
          else
            let
              val layer = Vector.sub (layers, k)
              val vStart = #startIdx layer
              val d = #dim layer
              val p = #prime layer
              val cutNext = vStart + d
              val qFull = sliceQuotient (gA, cutNext)
              val qCol = #ambient qFull
              val kSub = subgroup (qFull, List.map (fn u => sliceVec (u, cutNext)) (pcGens hA))
              val topUGens = List.map (fn u => padVec (u, cutNext)) (pcGens curU)
              val topUCgs = computeCgs (qCol, topUGens)

              (* W = kSub cap V *)
              val wGens = List.filter (fn u => PcCollector.depth u >= vStart) (pcGens kSub)
              val wVecs = List.map (fn u => layerSlice (u, vStart, d)) wGens
              val {rref = wRref, pivots = wPivs, rank = wRank} = FpLA.rref (p, d, wVecs)

              (* Step A: Q1 = N_U(W) via bottom-up PC orbit-stabilizer on RREF of W *)
              val q1TopCgs =
                if wRank = 0 orelse wRank = d then topUCgs
                else
                  let
                    fun actSubspace (rrefMat : FpLA.mat, c : elt) : FpLA.mat =
                      let
                        val mc = layerActionMat (qFull, vStart, d, c)
                        val mapped = FpLA.matMul (p, rrefMat, mc)
                        val {rref = rf, ...} = FpLA.rref (p, d, Vector.foldr op:: [] mapped)
                      in
                        rf
                      end
                    val {stabGens, ...} =
                      pcOrbitStabilizer
                        (bdg, "PcGroup.normalizer.subspace", qCol, topUCgs,
                         actSubspace, compareIntMat, wRref)
                  in
                    computeCgs (qCol, stabGens)
                  end

              (* Step B: modulo W, kBar is a complement of vBar = V/W in kBar*vBar *)
              val uBarElts = List.filter (fn u => PcCollector.depth u < vStart) (pcGens kSub)
              val r = List.length uBarElts
            in
              if wRank = d orelse r = 0 then
                (* Either V <= K or K <= V; in both cases all of Q1*V normalizes K! *)
                let
                  val vBasisElts = List.tabulate (d, fn i => PcCollector.generator (qCol, vStart + i))
                in
                  lift (k + 1, subgroup (qFull, Vector.foldr (fn (e, a) => #elt e :: a) vBasisElts q1TopCgs))
                end
              else
                let
                  (* Basis of complement of W in V (free columns of W's RREF!) *)
                  val isWPiv = Array.array (d, false)
                  val () = Vector.app (fn c => Array.update (isWPiv, c, true)) wPivs
                  val freeCols =
                    Vector.fromList
                      (let fun go (i, a) = if i >= d then List.rev a else if Array.sub (isWPiv, i) then go (i + 1, a) else go (i + 1, i :: a) in go (0, []) end)
                  val dBar = Vector.length freeCols  (* d - wRank > 0 *)

                  fun toVBar (v : FpLA.vec) : FpLA.vec =
                    let
                      val red = FpLA.reduceModRref (p, wRref, wPivs, v)
                    in
                      Vector.tabulate (dBar, fn j => Vector.sub (red, Vector.sub (freeCols, j)))
                    end

                  fun fromVBar (vb : FpLA.vec) : FpLA.vec =
                    let
                      val arr = Array.array (d, 0)
                      val () = Vector.appi (fn (j, x) => Array.update (arr, Vector.sub (freeCols, j), x)) vb
                    in
                      Vector.tabulate (d, fn i => Array.sub (arr, i))
                    end

                  (* Action matrices of u_i in uBarElts on VBar *)
                  val uBarVec = Vector.fromList uBarElts
                  val uBarMats =
                    Vector.tabulate (r, fn i =>
                      let
                        val mFull = layerActionMat (qFull, vStart, d, Vector.sub (uBarVec, i))
                      in
                        Vector.tabulate (dBar, fn row =>
                          toVBar (Vector.sub (mFull, Vector.sub (freeCols, row))))
                      end)

                  (* Coboundary matrix B : dBar x (r * dBar), row a has [ (I - M(u_0))[a], ..., (I - M(u_{r-1}))[a] ] *)
                  val totalDim = r * dBar
                  val b1Rows =
                    List.tabulate (dBar, fn a =>
                      Vector.tabulate (totalDim, fn colIdx =>
                        let
                          val i = colIdx div dBar
                          val c = colIdx mod dBar
                          val mi = Vector.sub (uBarMats, i)
                          val e = (if a = c then 1 else 0) - Vector.sub (Vector.sub (mi, a), c)
                        in
                          modPos (e, p)
                        end))
                  val b1Mat = Vector.fromList b1Rows
                  val {rref = b1Rref, pivots = b1Pivs, ...} = FpLA.rref (p, totalDim, b1Rows)
                  (* C_{VBar}(KBar) = ker(B) *)
                  val centVBar = FpLA.leftKer (p, dBar, totalDim, b1Mat)
                  val vNormElts =
                    wGens @ List.map (fn vb => embedLayerVec (cutNext, vStart, fromVBar vb)) centVBar

                  (* Convert complement vector z in F_p^{r*dBar} -> generators of L in qFull *)
                  fun vecToCompGens (z : FpLA.vec) : elt list =
                    List.tabulate (r, fn i =>
                      let
                        val vi = Vector.tabulate (dBar, fn c => Vector.sub (z, i * dBar + c))
                        val vElt = embedLayerVec (cutNext, vStart, fromVBar vi)
                      in
                        PcCollector.mul defBdg (qCol, Vector.sub (uBarVec, i), vElt)
                      end)

                  (* Extract complement vector z in F_p^{r*dBar} from a complement L of V/W in K*V/W *)
                  fun compGensToVec (lGens : elt list) : FpLA.vec =
                    let
                      val lPlusW = computeCgs (qCol, lGens @ wGens)
                      val lTopCgs =
                        Vector.fromList
                          (List.filter (fn e => #depth e < vStart) (Vector.foldr op:: [] lPlusW))
                      val topCol = #ambient (sliceQuotient (gA, vStart))
                      val topSliceCgs =
                        Vector.map (fn e => {
                          depth = #depth e, lead = #lead e, relOrd = #relOrd e,
                          elt = sliceVec (#elt e, vStart)
                        }) lTopCgs
                      val out = Array.array (totalDim, 0)
                      fun fillI i =
                        if i >= r then ()
                        else
                          let
                            val ui = Vector.sub (uBarVec, i)
                            val uiTop = sliceVec (ui, vStart)
                          in
                            case siftWithExps (topCol, topSliceCgs, uiTop) of
                              NONE => E.raiseError (E.Domain, "PcGroup.normalizer", "internal complement sift failed")
                            | SOME exps =>
                                let
                                  fun rebuild (s, acc) =
                                    if s >= Vector.length exps then acc
                                    else
                                      let
                                        val e = Vector.sub (exps, s)
                                      in
                                        if e = 0 then rebuild (s + 1, acc)
                                        else
                                          let
                                            val ge = PcCollector.pow defBdg (qCol, #elt (Vector.sub (lTopCgs, s)), IntInf.fromInt e)
                                          in
                                            rebuild (s + 1, PcCollector.mul defBdg (qCol, acc, ge))
                                          end
                                      end
                                  val wi = rebuild (0, identity qFull)
                                  val diff = PcCollector.mul defBdg (qCol, PcCollector.inv defBdg (qCol, ui), wi)
                                  val vb = toVBar (layerSlice (diff, vStart, d))
                                  fun writeC c =
                                    if c >= dBar then ()
                                    else (Array.update (out, i * dBar + c, Vector.sub (vb, c)); writeC (c + 1))
                                in
                                  writeC 0;
                                  fillI (i + 1)
                                end
                          end
                      val () = fillI 0
                    in
                      Vector.tabulate (totalDim, fn idx => Array.sub (out, idx))
                    end

                  fun actOnClass (zRed : FpLA.vec, c : elt) : FpLA.vec =
                    let
                      val lGens = vecToCompGens zRed
                      val conjGens = List.map (fn x => PcCollector.conjugate defBdg (qCol, x, c)) lGens
                      val zRaw = compGensToVec conjGens
                    in
                      FpLA.reduceModRref (p, b1Rref, b1Pivs, zRaw)
                    end

                  val zeroZ = FpLA.zeroVec totalDim
                  val {stabGens, ...} =
                    pcOrbitStabilizer
                      (bdg, "PcGroup.normalizer.comp", qCol, q1TopCgs,
                       actOnClass, compareIntVec, zeroZ)

                  (* Lift each s in stabGens: K^s has vec zRaw in B^1, solve v * B = -zRaw, s*v normalizes K! *)
                  val liftedStab =
                    List.map (fn s =>
                      let
                        val conjGens = List.map (fn x => PcCollector.conjugate defBdg (qCol, x, s)) uBarElts
                        val zRaw = compGensToVec conjGens
                        val negZ = FpLA.vecNeg (p, zRaw)
                      in
                        case FpLA.solveLeft (p, dBar, totalDim, b1Mat, negZ) of
                          SOME (vb, _) =>
                            PcCollector.mul defBdg (qCol, s, embedLayerVec (cutNext, vStart, fromVBar vb))
                        | NONE => E.raiseError (E.Domain, "PcGroup.normalizer", "internal B^1 lift failed")
                      end) stabGens
                  val nextU = subgroup (qFull, liftedStab @ vNormElts)
                in
                  lift (k + 1, nextU)
                end
            end
      in
        if numL = 0 then g
        else
          let
            val uA = lift (0, cyclic 1)
          in
            subgroup (g, List.map (#fromAligned aligned) (pcGens uA))
          end
      end

  (* Glasby elementary-abelian lifting intersection G cap H *)
  fun intersection (bdg : budget) (g : t, h : t) : t =
    if not (sameAmbient (g, h)) then
      E.raiseError (E.Domain, "PcGroup.intersection", "subgroups have incompatible ambients")
    else if isSubgroup (g, h) then g
    else if isSubgroup (h, g) then h
    else
      let
        val ambientFull = makeFull (#ambient g)
        val joinGH = subgroup (ambientFull, pcGens g @ pcGens h)
        val aligned = alignToEas joinGH
        val fullA = #group aligned
        val gA = subgroup (fullA, List.map (#toAligned aligned) (pcGens g))
        val hA = subgroup (fullA, List.map (#toAligned aligned) (pcGens h))
        val layers = #layers aligned
        val numL = Vector.length layers

        (* Invariant: gK <= gA, hK <= hA, gK*N_k = hK*N_k = (gA*N_k) cap (hA*N_k),
           and gK >= gA cap N_k, hK >= hA cap N_k. *)
        fun lift (k : int, gK : t, hK : t) : t =
          if k >= numL then gK
          else
            let
              val layer = Vector.sub (layers, k)
              val vStart = #startIdx layer
              val d = #dim layer
              val p = #prime layer
              val cutNext = vStart + d
              val qFull = sliceQuotient (fullA, cutNext)
              val qCol = #ambient qFull
              val topFull = sliceQuotient (fullA, vStart)
              val topCol = #ambient topFull

              (* Project gK and hK to cutNext *)
              val gQ = subgroup (qFull, List.map (fn u => sliceVec (u, cutNext)) (pcGens gK))
              val hQ = subgroup (qFull, List.map (fn u => sliceVec (u, cutNext)) (pcGens hK))

              (* Tail subgroups in V and in N_{k+1} *)
              val gTailNext = List.filter (fn u => PcCollector.depth u >= cutNext) (pcGens gK)
              val hTailNext = List.filter (fn u => PcCollector.depth u >= cutNext) (pcGens hK)

              val gVGens = List.filter (fn u => PcCollector.depth u >= vStart) (pcGens gQ)
              val hVGens = List.filter (fn u => PcCollector.depth u >= vStart) (pcGens hQ)
              val wgVecs = List.map (fn u => layerSlice (u, vStart, d)) gVGens
              val whVecs = List.map (fn u => layerSlice (u, vStart, d)) hVGens

              (* W_G cap W_H in V *)
              val interVecs = FpLA.intersectSubspaces (p, d, wgVecs, whVecs)
              val {rref = wSumRref, pivots = wSumPivs, rank = wSumRank} =
                FpLA.rref (p, d, wgVecs @ whVecs)

              (* Lift element of gQ / hQ back into gK / hK (using exact CGS sifting!) *)
              fun buildPullback (subFull : t, subQ : t) : elt -> elt =
                let
                  val fullGens = Vector.fromList (pcGens subFull)
                  val projGens = Vector.map (fn u => sliceVec (u, cutNext)) fullGens
                  (* Build table mapping each subQ CGS generator to a lift in subFull *)
                  val cgsFull = #cgs subFull
                  val topHalf =
                    Vector.fromList
                      (List.filter (fn e => #depth e < cutNext) (Vector.foldr op:: [] cgsFull))
                  val topHalfProj =
                    Vector.map (fn e => {
                      depth = #depth e, lead = #lead e, relOrd = #relOrd e,
                      elt = sliceVec (#elt e, cutNext)
                    }) topHalf
                  val _ = (projGens, subQ)
                in
                  fn uQ =>
                    case siftWithExps (qCol, topHalfProj, uQ) of
                      NONE => E.raiseError (E.Domain, "PcGroup.intersection", "internal pullback failed")
                    | SOME exps =>
                        let
                          val m = Vector.length exps
                          fun mulAll (i, acc) =
                            if i >= m then acc
                            else
                              let
                                val e = Vector.sub (exps, i)
                              in
                                if e = 0 then mulAll (i + 1, acc)
                                else
                                  let
                                    val ge = PcCollector.pow defBdg (#ambient fullA, #elt (Vector.sub (topHalf, i)), IntInf.fromInt e)
                                  in
                                    mulAll (i + 1, PcCollector.mul defBdg (#ambient fullA, acc, ge))
                                  end
                              end
                        in
                          mulAll (0, identity fullA)
                        end
                end

              val pullG = buildPullback (gK, gQ)
              val pullH = buildPullback (hK, hQ)

              val interGElts = List.map (fn v => pullG (embedLayerVec (cutNext, vStart, v))) interVecs
              val interHElts = List.map (fn v => pullH (embedLayerVec (cutNext, vStart, v))) interVecs

              (* Common top quotient Q = gQ*V / V = hQ*V / V *)
              val gTopEntries =
                Vector.fromList
                  (List.filter (fn e => #depth e < vStart) (Vector.foldr op:: [] (#cgs gQ)))
              val hTopEntries =
                Vector.fromList
                  (List.filter (fn e => #depth e < vStart) (Vector.foldr op:: [] (#cgs hQ)))
              val qTopCgs =
                Vector.map (fn e => {
                  depth = #depth e, lead = #lead e, relOrd = #relOrd e,
                  elt = sliceVec (#elt e, vStart)
                }) gTopEntries
              val hTopProjCgs =
                Vector.map (fn e => {
                  depth = #depth e, lead = #lead e, relOrd = #relOrd e,
                  elt = sliceVec (#elt e, vStart)
                }) hTopEntries

              fun liftTo (entries : cgs_entry vector, projCgs : cgs_entry vector, xTop : elt) : elt =
                case siftWithExps (topCol, projCgs, xTop) of
                  NONE => E.raiseError (E.Domain, "PcGroup.intersection", "internal top lift failed")
                | SOME exps =>
                    let
                      val m = Vector.length exps
                      fun mulAll (i, acc) =
                        if i >= m then acc
                        else
                          let
                            val e = Vector.sub (exps, i)
                          in
                            if e = 0 then mulAll (i + 1, acc)
                            else
                              let
                                val ge = PcCollector.pow defBdg (qCol, #elt (Vector.sub (entries, i)), IntInf.fromInt e)
                              in
                                mulAll (i + 1, PcCollector.mul defBdg (qCol, acc, ge))
                              end
                          end
                    in
                      mulAll (0, identity qFull)
                    end

              (* If W_G + W_H = V, every element of Q lifts directly! *)
              val (newGTopElts, newHTopElts) =
                if Vector.length qTopCgs = 0 then ([], [])
                else if wSumRank = d then
                  let
                    val kg = List.length wgVecs
                    val kh = List.length whVecs
                    val stackMat = Vector.fromList (wgVecs @ whVecs)
                    fun adjustOne (xTop : elt) : elt * elt =
                      let
                        val gx = liftTo (gTopEntries, qTopCgs, xTop)
                        val hx = liftTo (hTopEntries, hTopProjCgs, xTop)
                        val diff = layerSlice (PcCollector.mul defBdg (qCol, PcCollector.inv defBdg (qCol, gx), hx), vStart, d)
                      in
                        case FpLA.solveLeft (p, kg + kh, d, stackMat, diff) of
                          SOME (sol, _) =>
                            let
                              val wgPart =
                                if kg = 0 then FpLA.zeroVec d
                                else FpLA.vecMulMat (p, Vector.tabulate (kg, fn i => Vector.sub (sol, i)), Vector.fromList wgVecs)
                              val whPart =
                                if kh = 0 then FpLA.zeroVec d
                                else FpLA.vecMulMat (p, Vector.tabulate (kh, fn i => Vector.sub (sol, kg + i)), Vector.fromList whVecs)
                              val gx' = PcCollector.mul defBdg (qCol, gx, embedLayerVec (cutNext, vStart, wgPart))
                              val hx' = PcCollector.mul defBdg (qCol, hx, embedLayerVec (cutNext, vStart, FpLA.vecNeg (p, whPart)))
                            in
                              (pullG gx', pullH hx')
                            end
                        | NONE => E.raiseError (E.Domain, "PcGroup.intersection", "internal W_G+W_H decomposition failed")
                      end
                    val pairs = List.map (fn e => adjustOne (#elt e)) (Vector.foldr op:: [] qTopCgs)
                  in
                    (List.map #1 pairs, List.map #2 pairs)
                  end
                else
                  let
                    (* Affine 1-cocycle action of Q on V / (W_G + W_H):
                       u * y = (u * M(g(y)) + delta(y)) mod (W_G + W_H) *)
                    fun actCocycle (u : FpLA.vec, yTop : elt) : FpLA.vec =
                      let
                        val gy = liftTo (gTopEntries, qTopCgs, yTop)
                        val hy = liftTo (hTopEntries, hTopProjCgs, yTop)
                        val mgy = layerActionMat (qFull, vStart, d, gy)
                        val deltaY = layerSlice (PcCollector.mul defBdg (qCol, PcCollector.inv defBdg (qCol, gy), hy), vStart, d)
                        val raw = FpLA.vecAdd (p, FpLA.vecMulMat (p, u, mgy), deltaY)
                      in
                        FpLA.reduceModRref (p, wSumRref, wSumPivs, raw)
                      end
                    val {stabGens, ...} =
                      pcOrbitStabilizer
                        (bdg, "PcGroup.intersection", topCol, qTopCgs,
                         actCocycle, compareIntVec, FpLA.zeroVec d)
                    val kg = List.length wgVecs
                    val kh = List.length whVecs
                    val stackMat = Vector.fromList (wgVecs @ whVecs)
                    fun adjustStab (sTop : elt) : elt * elt =
                      let
                        val gs = liftTo (gTopEntries, qTopCgs, sTop)
                        val hs = liftTo (hTopEntries, hTopProjCgs, sTop)
                        val diff = layerSlice (PcCollector.mul defBdg (qCol, PcCollector.inv defBdg (qCol, gs), hs), vStart, d)
                      in
                        if kg + kh = 0 then (pullG gs, pullH hs)
                        else
                          case FpLA.solveLeft (p, kg + kh, d, stackMat, diff) of
                            SOME (sol, _) =>
                              let
                                val wgPart =
                                  if kg = 0 then FpLA.zeroVec d
                                  else FpLA.vecMulMat (p, Vector.tabulate (kg, fn i => Vector.sub (sol, i)), Vector.fromList wgVecs)
                                val whPart =
                                  if kh = 0 then FpLA.zeroVec d
                                  else FpLA.vecMulMat (p, Vector.tabulate (kh, fn i => Vector.sub (sol, kg + i)), Vector.fromList whVecs)
                                val gs' = PcCollector.mul defBdg (qCol, gs, embedLayerVec (cutNext, vStart, wgPart))
                                val hs' = PcCollector.mul defBdg (qCol, hs, embedLayerVec (cutNext, vStart, FpLA.vecNeg (p, whPart)))
                              in
                                (pullG gs', pullH hs')
                              end
                          | NONE => E.raiseError (E.Domain, "PcGroup.intersection", "internal cocycle stabilizer failed")
                      end
                    val pairs = List.map adjustStab stabGens
                  in
                    (List.map #1 pairs, List.map #2 pairs)
                  end

              val nextGK = subgroup (fullA, newGTopElts @ interGElts @ gTailNext)
              val nextHK = subgroup (fullA, newHTopElts @ interHElts @ hTailNext)
            in
              lift (k + 1, nextGK, nextHK)
            end

        val interA = lift (0, gA, hA)
      in
        subgroup (g, List.map (#fromAligned aligned) (pcGens interA))
      end

  fun core (bdg : budget) (g : t, h : t) : t =
    let
      val col = #ambient g
      val gGens = pcGens g
      fun loop (cur : t) : t =
        if #order cur = oneI then cur
        else
          let
            fun findNonNorm [] = NONE
              | findNonNorm (x :: rest) =
                  let
                    val conjH = subgroup (g, List.map (fn u => PcCollector.conjugate defBdg (col, u, x)) (pcGens cur))
                  in
                    if equal (conjH, cur) then findNonNorm rest
                    else SOME conjH
                  end
          in
            case findNonNorm gGens of
              NONE => cur
            | SOME conjH => loop (intersection bdg (cur, conjH))
          end
    in
      loop h
    end

  (* ---- General Complements (Celler-Neubuser-Wright 1-Cocycle Lifting) ---- *)

  fun complements (bdg : budget) (g : t, n : t) : t list =
    if not (isNormal (n, g)) then
      E.raiseError (E.Domain, "PcGroup.complements", "n is not a normal subgroup of g")
    else if #order n = oneI then [g]
    else if equal (n, g) then [trivialSubgroup g]
    else
      let
        (* Build a G-normal elementary abelian series for G passing through N:
           G/N layers followed by N layers! *)
        val {quot = qTop, hom = qTopHom} = quotient (g, n)
        val topEas = computeEasSeries qTop
        fun pullQ (subQ : t) : t =
          let
            val lifts = List.map (fn y =>
              case MathMap.preimageHom (qTopHom, y) of
                SOME x => x
              | NONE => E.raiseError (E.Domain, "PcGroup.complements", "preimage failed")) (pcGens subQ)
          in
            subgroup (g, pcGens n @ lifts)
          end
        val topLayers = List.map (fn (hi, lo, p) => (pullQ hi, pullQ lo, p, NONE)) topEas
        val botLayers = List.map (fn (hi, lo, p) => (hi, lo, p, NONE)) (computeEasSeries n)
        val numTop = List.length topLayers
        val aligned = alignToSeries (g, topLayers @ botLayers)
        val gA = #group aligned
        val layers = #layers aligned
        val numL = Vector.length layers
        val nStartIdx =
          if numTop = 0 then 0
          else
            let
              val lastTop = Vector.sub (layers, numTop - 1)
            in
              #startIdx lastTop + #dim lastTop
            end
        val nA = subgroup (gA, List.tabulate (PcCollector.numGens (#ambient gA) - nStartIdx,
                                              fn i => PcCollector.generator (#ambient gA, nStartIdx + i)))

        (* Lift complements down N's layers k = numTop .. numL - 1.
           Each candidate K lives in sliceQuotient(gA, vStart) and is a complement of N/N_k in G/N_k. *)
        fun lift (k : int, cands : t list) : t list =
          if k >= numL then cands
          else
            let
              val layer = Vector.sub (layers, k)
              val vStart = #startIdx layer
              val d = #dim layer
              val p = #prime layer
              val cutNext = vStart + d
              val qFull = sliceQuotient (gA, cutNext)
              val qCol = #ambient qFull
              val nQ = subgroup (qFull, List.map (fn u => sliceVec (u, cutNext)) (pcGens nA))
              val vElts = List.tabulate (d, fn i => PcCollector.generator (qCol, vStart + i))

              fun liftOne (kPrev : t, acc) =
                let
                  (* K_tilde = preimage of kPrev in qFull (contains V) *)
                  val kPreGens = List.map (fn u => padVec (u, cutNext)) (pcGens kPrev)
                  val kTilde = subgroup (qFull, kPreGens @ vElts)
                  (* Align kTilde with V at bottom *)
                  val vSub = subgroup (kTilde, vElts)
                  val {quot = kTop, hom = kTopHom} = quotient (kTilde, vSub)
                  val kTopCount = numPcGens kTop
                  val kTopLifts =
                    List.map (fn y =>
                      case MathMap.preimageHom (kTopHom, y) of
                        SOME x => x
                      | NONE => E.raiseError (E.Domain, "PcGroup.complements", "internal kTop lift failed")) (pcGens kTop)
                  (* Build standalone collector for kTilde with kTopLifts on top, vElts on bottom *)
                  val kTildeAligned =
                    let
                      val kCol = #ambient qFull
                      val totalK = kTopCount + d
                      val kTopRo = PcCollector.relOrders (#subCol kTop)
                      val ro = Vector.tabulate (totalK, fn i =>
                        if i < kTopCount then Vector.sub (kTopRo, i) else p)
                      val liftVec = Vector.fromList (kTopLifts @ vElts)
                      fun toLocal (x : elt) : elt =
                        let
                          val yTop = MathMap.applyHom (kTopHom, x)
                          fun mulTop (i, a) =
                            if i >= kTopCount then a
                            else
                              let
                                val e = Vector.sub (yTop, i)
                              in
                                if e = 0 then mulTop (i + 1, a)
                                else mulTop (i + 1, PcCollector.mul defBdg (kCol, a, PcCollector.pow defBdg (kCol, Vector.sub (liftVec, i), IntInf.fromInt e)))
                              end
                          val topPart = mulTop (0, identity qFull)
                          val vPart = PcCollector.mul defBdg (kCol, PcCollector.inv defBdg (kCol, topPart), x)
                          val vCoord = layerSlice (vPart, vStart, d)
                        in
                          Vector.tabulate (totalK, fn i =>
                            if i < kTopCount then Vector.sub (yTop, i) else Vector.sub (vCoord, i - kTopCount))
                        end
                      fun fromLocal (v : elt) : elt =
                        let
                          fun go (i, a) =
                            if i >= totalK then a
                            else
                              let
                                val e = Vector.sub (v, i)
                              in
                                if e = 0 then go (i + 1, a)
                                else go (i + 1, PcCollector.mul defBdg (kCol, a, PcCollector.pow defBdg (kCol, Vector.sub (liftVec, i), IntInf.fromInt e)))
                              end
                        in
                          go (0, identity qFull)
                        end
                      val powers = Vector.tabulate (totalK, fn i =>
                        expVecToWord (toLocal (PcCollector.pow defBdg (kCol, Vector.sub (liftVec, i), IntInf.fromInt (Vector.sub (ro, i))))))
                      fun mkC (i, j, a) =
                        if i >= totalK - 1 then List.rev a
                        else if j >= totalK then mkC (i + 1, i + 2, a)
                        else mkC (i, j + 1, (j, i, expVecToWord (toLocal (PcCollector.conjugate defBdg (kCol, Vector.sub (liftVec, j), Vector.sub (liftVec, i))))) :: a)
                      val grp = makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = mkC (0, 1, [])})
                    in
                      {grp = grp, fromLocal = fromLocal, toLocal = toLocal}
                    end
                in
                  case solveEaComplements (#grp kTildeAligned, kTopCount, d, p) of
                    NONE => acc
                  | SOME data =>
                      let
                        val h1Reps = enumerateAffineSpace (bdg, "PcGroup.complements", p, #rep0 data, #h1Basis data)
                        val liftedComps =
                          List.map (fn vec =>
                            let
                              val cLoc = complementSubgroupFromVec (#grp kTildeAligned, data, vec)
                            in
                              subgroup (qFull, List.map (#fromLocal kTildeAligned) (pcGens cLoc))
                            end) h1Reps
                        (* Deduplicate under N_N(kTilde) = N_{nQ}(kTilde) conjugation! *)
                        val nNorm =
                          if k = numTop then trivialSubgroup qFull
                          else intersection bdg (nQ, normalizer bdg (qFull, kTilde))
                        val normGens = pcGens nNorm
                        val deduped =
                          if List.null normGens orelse List.length liftedComps <= 1 then liftedComps
                          else
                            let
                              (* Map each complement to its canonical H^1 coordinate in F_p^{kTopCount*d} mod B^1 *)
                              fun toH1Coord (comp : t) : FpLA.vec =
                                let
                                  val cLoc = subgroup (#grp kTildeAligned, List.map (#toLocal kTildeAligned) (pcGens comp))
                                  val cCgs = #cgs cLoc
                                  val out = Array.array (kTopCount * d, 0)
                                  val () =
                                    Vector.app (fn e =>
                                      let
                                        val dp = #depth e
                                      in
                                        if dp < kTopCount then
                                          let
                                            val row = #elt e
                                            fun cp c =
                                              if c >= d then ()
                                              else (Array.update (out, dp * d + c, Vector.sub (row, kTopCount + c)); cp (c + 1))
                                          in
                                            cp 0
                                          end
                                        else ()
                                      end) cCgs
                                  val raw = Vector.tabulate (kTopCount * d, fn i => Array.sub (out, i))
                                in
                                  FpLA.reduceModRref (p, #b1Rref data, #b1Pivs data, FpLA.vecSub (p, raw, #rep0 data))
                                end
                              fun bfsOrbit (startComp : t) : (FpLA.vec, unit) OrdMap.tree =
                                let
                                  val k0 = toH1Coord startComp
                                  fun go ([], vis) = vis
                                    | go (cur :: queue, vis) =
                                        let
                                          val (q', vis') =
                                            List.foldl (fn (ng, (qq, vv)) =>
                                              let
                                                val nxt = subgroup (qFull, List.map (fn u => PcCollector.conjugate defBdg (qCol, u, ng)) (pcGens cur))
                                                val nk = toH1Coord nxt
                                              in
                                                case OrdMap.find compareIntVec (vv, nk) of
                                                  SOME _ => (qq, vv)
                                                | NONE => (nxt :: qq, OrdMap.insert compareIntVec (vv, nk, ()))
                                              end) (queue, vis) normGens
                                        in
                                          go (q', vis')
                                        end
                                in
                                  go ([startComp], OrdMap.insert compareIntVec (OrdMap.Empty, k0, ()))
                                end
                              fun filterOrbits ([], _, outAcc) = List.rev outAcc
                                | filterOrbits (c :: rest, seen, outAcc) =
                                    let
                                      val ck = toH1Coord c
                                    in
                                      case OrdMap.find compareIntVec (seen, ck) of
                                        SOME _ => filterOrbits (rest, seen, outAcc)
                                      | NONE =>
                                          let
                                            val orb = bfsOrbit c
                                            val seen' =
                                              List.foldl (fn ((ok, _), mp) => OrdMap.insert compareIntVec (mp, ok, ()))
                                                seen (OrdMap.toList orb)
                                          in
                                            filterOrbits (rest, seen', c :: outAcc)
                                          end
                                    end
                            in
                              filterOrbits (liftedComps, OrdMap.Empty, [])
                            end
                      in
                        deduped @ acc
                      end
                end

              val nextCands = List.foldl liftOne [] cands
            in
              lift (k + 1, nextCands)
            end

        val initTop = sliceQuotient (gA, nStartIdx)
        val compsA = lift (numTop, [initTop])
      in
        List.map (fn cA => subgroup (g, List.map (#fromAligned aligned) (pcGens cA))) compsA
      end

  (* ---- Hall Subgroups, Sylow Subgroups, Sylow Basis, Carter Subgroup ---- *)

  fun hallSubgroup (bdg : budget) (g : t, primes : IntInf.int list) : t =
    let
      val () =
        List.app (fn p =>
          if not (Prime.isPrime p) then
            E.raiseError (E.NotPrime, "PcGroup.hallSubgroup", "prime set contains non-prime " ^ IntInf.toString p)
          else ()) primes
      fun inPi (p : int) : bool =
        let
          val pI = IntInf.fromInt p
        in
          List.exists (fn q => q = pI) primes
        end
    in
      if #order g = oneI then g
      else
        let
          val aligned = alignToEas g
          val gA = #group aligned
          val layers = #layers aligned
          val numL = Vector.length layers

          (* Top-down Hall lifting: H contains N_k, H/N_k is Hall pi-subgroup of G/N_k *)
          fun lift (k : int, curH : t) : t =
            if k >= numL then curH
            else
              let
                val layer = Vector.sub (layers, k)
                val vStart = #startIdx layer
                val d = #dim layer
                val p = #prime layer
                val cutNext = vStart + d
                val qFull = sliceQuotient (gA, cutNext)
                val qCol = #ambient qFull
                val vElts = List.tabulate (d, fn i => PcCollector.generator (qCol, vStart + i))
                val curHPre = subgroup (qFull, List.map (fn u => padVec (u, cutNext)) (pcGens curH) @ vElts)
              in
                if inPi p then
                  lift (k + 1, curHPre)
                else
                  let
                    (* Coprime Schur-Zassenhaus complement of V in curHPre *)
                    val vSub = subgroup (curHPre, vElts)
                  in
                    case complements bdg (curHPre, vSub) of
                      comp :: _ => lift (k + 1, comp)
                    | [] => E.raiseError (E.Domain, "PcGroup.hallSubgroup", "Schur-Zassenhaus complement unexpectedly empty")
                  end
              end

          val hA = lift (0, cyclic 1)
        in
          subgroup (g, List.map (#fromAligned aligned) (pcGens hA))
        end
    end

  fun sylowSubgroup (bdg : budget) (g : t, p : IntInf.int) : t =
    if not (Prime.isPrime p) then
      E.raiseError (E.NotPrime, "PcGroup.sylowSubgroup", "p must be prime")
    else
      hallSubgroup bdg (g, [p])

  fun sylowBasis (bdg : budget) (g : t) : (IntInf.int * t) list =
    let
      val primes = distinctPrimeFactorsIntInf (#order g)
    in
      case primes of
        [] => []
      | [p] => [(p, g)]
      | _ =>
          let
            (* Compute Hall p'-complement K_p for each prime p | |G| *)
            val comps : (IntInf.int * t) list =
              List.map (fn p => (p, hallSubgroup bdg (g, List.filter (fn q => q <> p) primes))) primes
          in
            List.map (fn p =>
              let
                val others = List.map #2 (List.filter (fn (q, _) => q <> p) comps)
                val sp =
                  case others of
                    [] => g
                  | h0 :: rest => List.foldl (fn (k, acc) => intersection bdg (acc, k)) h0 rest
              in
                (p, sp)
              end) primes
          end
    end

  fun carterSubgroup (bdg : budget) (g : t) : t =
    if isNilpotent g then g
    else
      let
        val aligned = alignToEas g
        val gA = #group aligned
        val layers = #layers aligned
        val numL = Vector.length layers

        (* Carter lifting down EAS: C/N_k is Carter subgroup of G/N_k (nilpotent & self-normalizing) *)
        fun lift (k : int, curC : t) : t =
          if k >= numL then curC
          else
            let
              val layer = Vector.sub (layers, k)
              val vStart = #startIdx layer
              val d = #dim layer
              val p = #prime layer
              val pInf = IntInf.fromInt p
              val cutNext = vStart + d
              val qFull = sliceQuotient (gA, cutNext)
              val qCol = #ambient qFull
              val vElts = List.tabulate (d, fn i => PcCollector.generator (qCol, vStart + i))
              val q = subgroup (qFull, List.map (fn u => padVec (u, cutNext)) (pcGens curC) @ vElts)
              val qPrimes = distinctPrimeFactorsIntInf (#order q)
              val pPrimeSet = List.filter (fn r => r <> pInf) qPrimes
              val nextC =
                if List.null pPrimeSet then q
                else
                  let
                    val hallPPrime = hallSubgroup bdg (q, pPrimeSet)
                  in
                    normalizer bdg (q, hallPPrime)
                  end
            in
              lift (k + 1, nextC)
            end

        val cA = lift (0, cyclic 1)
      in
        subgroup (g, List.map (#fromAligned aligned) (pcGens cA))
      end

  (* ---- Fitting Subgroup, Chief Series, Maximal Subgroups, Frattini Subgroup ---- *)

  fun fittingSubgroup (bdg : budget) (g : t) : t =
    if isNilpotent g then g
    else
      let
        val primes = distinctPrimeFactorsIntInf (#order g)
        val pCores =
          List.map (fn p => core bdg (g, sylowSubgroup bdg (g, p))) primes
        val allGens = List.concat (List.map pcGens pCores)
      in
        subgroup (g, allGens)
      end

  (* Refine an elementary abelian F_p[G]-module layer (hi, lo, p) into irreducible G-chief factors
     using SpinBasis.compositionSeries over GF(p). *)
  fun refineLayerToChief (bdg : budget, g : t, hi : t, lo : t, p : int) : (t * t * int) list =
    let
      val {quot = q, hom = qHom} = quotient (hi, lo)
      val d = numPcGens q
    in
      if d <= 1 then [(hi, lo, p)]
      else
        let
          val ff = FiniteField.init (IntInf.fromInt p, 1)
          val ffCtx = FiniteField.finiteFieldCtx ff
          val col = #ambient g
          val basisLifts =
            Vector.tabulate (d, fn i =>
              case MathMap.preimageHom (qHom, PcCollector.generator (#ambient q, i)) of
                SOME x => x
              | NONE => E.raiseError (E.Domain, "PcGroup.refineLayerToChief", "preimage failed"))
          val gGens = pcGens g
          val matGens : FiniteField.elt MatCtx.mat list =
            List.map (fn x =>
              Vector.tabulate (d, fn r =>
                let
                  val conj = PcCollector.conjugate defBdg (col, Vector.sub (basisLifts, r), x)
                  val img = MathMap.applyHom (qHom, conj)
                in
                  Vector.tabulate (d, fn c => FiniteField.ofInt (ff, IntInf.fromInt (Vector.sub (img, c))))
                end)) gGens
          val act : FiniteField.elt SpinBasis.module_action = {dim = d, gens = matGens}
          val rng0 = Random.fromSeed 0wx517CC1B727220A95
          val ({basis = chBasis, factors}, _) = SpinBasis.compositionSeries bdg ffCtx (rng0, act)
          val factorDims = List.map #dim factors
          (* chBasis rows (0..d-1) are ordered bottom-up in SpinBasis:
             first dim(f_0) rows span submodule 1, next dim(f_1) rows span submodule 2 / sub 1, ... *)
          fun rowToElt (row : FiniteField.elt vector) : elt =
            let
              fun go (c, acc) =
                if c >= d then acc
                else
                  let
                    val cs = FiniteField.toCoeffs (ff, Vector.sub (row, c))
                    val e = if Vector.length cs = 0 then 0 else IntInf.toInt (Vector.sub (cs, 0))
                  in
                    if e = 0 then go (c + 1, acc)
                    else go (c + 1, PcCollector.mul defBdg (col, acc, PcCollector.pow defBdg (col, Vector.sub (basisLifts, c), IntInf.fromInt e)))
                  end
            in
              go (0, identity g)
            end
          val basisElts = Vector.tabulate (d, fn r => rowToElt (Vector.sub (chBasis, r)))
          fun buildChain ([], _, curLo, acc) = acc
            | buildChain (fd :: rest, rowOff, curLo, acc) =
                let
                  val newElts = List.tabulate (fd, fn i => Vector.sub (basisElts, rowOff + i))
                  val nextHi = subgroup (g, pcGens curLo @ newElts)
                in
                  buildChain (rest, rowOff + fd, nextHi, (nextHi, curLo, p) :: acc)
                end
        in
          buildChain (factorDims, 0, lo, [])
        end
    end

  fun computeChiefSeries (bdg : budget, g : t) : (t * t * int) list =
    let
      val eas = computeEasSeries g
    in
      List.concat (List.map (fn (hi, lo, p) => refineLayerToChief (bdg, g, hi, lo, p)) eas)
    end

  (* Eick's theorem: maximal subgroup conjugacy classes of finite soluble group G
     correspond bijectively to complements of chief factors C_i / C_{i+1} in G / C_{i+1}! *)
  fun maximalSubgroups (bdg : budget) (g : t) : subgroup_class list =
    if #order g = oneI then []
    else
      let
        val chief = computeChiefSeries (bdg, g)
        fun processLayer ((ci, ci1, _), acc) =
          let
            val {quot = q, hom = qHom} = quotient (g, ci1)
            val vQ = subgroup (q, List.map (fn x => MathMap.applyHom (qHom, x)) (pcGens ci))
            val comps = complements bdg (q, vQ)
            val classes =
              List.map (fn kQ =>
                let
                  val lifts =
                    List.map (fn y =>
                      case MathMap.preimageHom (qHom, y) of
                        SOME x => x
                      | NONE => E.raiseError (E.Domain, "PcGroup.maximalSubgroups", "preimage failed")) (pcGens kQ)
                  val mSub = subgroup (g, pcGens ci1 @ lifts)
                  val len = if isNormal (mSub, g) then oneI else index (g, mSub)
                in
                  {subgroup = mSub, order = #order mSub, length = len}
                end) comps
          in
            classes @ acc
          end
      in
        List.foldl processLayer [] chief
      end

  fun frattiniNilpotent (bdg : budget, g : t) : t =
    let
      val sb = sylowBasis bdg g
      val gens =
        List.concat
          (List.map (fn (p, sp) =>
            case pCentralSeries (sp, p) of
              _ :: p2 :: _ => pcGens p2
            | _ => []) sb)
    in
      subgroup (g, gens)
    end

  fun frattiniSubgroup (bdg : budget) (g : t) : t =
    if #order g = oneI then g
    else if isNilpotent g then frattiniNilpotent (bdg, g)
    else
      let
        val fit = fittingSubgroup bdg g
        val phiFit = frattiniNilpotent (bdg, fit)
        val {quot = q, hom = qHom} = quotient (g, phiFit)
        val fitQ = subgroup (q, List.map (fn x => MathMap.applyHom (qHom, x)) (pcGens fit))
        val maxs = maximalSubgroups bdg q
        val phiQ =
          List.foldl (fn ({subgroup = m, ...}, acc) =>
            if #order acc = oneI then acc
            else intersection bdg (acc, core bdg (q, m))) fitQ maxs
        val lifts =
          List.map (fn y =>
            case MathMap.preimageHom (qHom, y) of
              SOME x => x
            | NONE => E.raiseError (E.Domain, "PcGroup.frattiniSubgroup", "preimage failed")) (pcGens phiQ)
      in
        subgroup (g, pcGens phiFit @ lifts)
      end

  (* ---- Leedham-Green Special Ag-System (`specialPresentation`) ---- *)

  fun specialPresentation (bdg : budget) (g : t) : {group : t, iso : (elt, elt) MathMap.iso, ag : special_ag} =
    if #order g = oneI then
      let
        val idHom = MathMap.identityHom (MathMap.GroupHom, "PcGroup")
      in
        {
          group = g,
          iso = MathMap.makeIso (idHom, idHom),
          ag = {weights = Vector.fromList [], sylowGens = []}
        }
      end
    else
      let
        (* Step 1: Lower nilpotent series G = L_1 > L_2 > ... > L_{c+1} = 1 *)
        fun lowerNilpSeries (cur : t, acc : t list) : t list =
          if #order cur = oneI then List.rev (cur :: acc)
          else
            let
              val resid = List.last (lowerCentralSeries cur)
            in
              lowerNilpSeries (resid, cur :: acc)
            end
        val lSeries = lowerNilpSeries (g, [])
        val sb = sylowBasis bdg g

        (* Step 2: Refine each nilpotent factor L_{w1}/L_{w1+1} by lower p-central series per prime,
           picking basis elements INSIDE the Sylow basis S_p so the public Sylow system property holds! *)
        fun buildLgLayers ([], _, layerAcc, wtAcc) =
              (List.rev layerAcc, List.rev wtAcc)
          | buildLgLayers ([_], _, layerAcc, wtAcc) =
              (List.rev layerAcc, List.rev wtAcc)
          | buildLgLayers (li :: (rest as li1 :: _), w1, layerAcc, wtAcc) =
              let
                val {quot = qNilp, hom = qHom} = quotient (li, li1)
                val qPrimes = distinctPrimeFactorsIntInf (#order qNilp)

                (* Compute for each prime p its descending p-central series inside L_i/L_{i+1} *)
                val pChains : (IntInf.int * t list) list =
                  List.map (fn p =>
                    let
                      val spQ = sylowSubgroup bdg (qNilp, p)
                    in
                      (p, pCentralSeries (spQ, p))
                    end) qPrimes

                val maxW2 =
                  List.foldl (fn ((_, ch), m) => Int.max (m, List.length ch - 1)) 0 pChains

                (* Helper: pull back product of terms for layer w2 across all primes *)
                fun termAt (ch : t list, idx : int) : t =
                  if idx < List.length ch then List.nth (ch, idx)
                  else List.last ch

                fun pullTerm (subQ : t) : t =
                  let
                    val lifts = List.map (fn y =>
                      case MathMap.preimageHom (qHom, y) of
                        SOME x => x
                      | NONE => E.raiseError (E.Domain, "PcGroup.specialPresentation", "preimage failed")) (pcGens subQ)
                  in
                    subgroup (g, pcGens li1 @ lifts)
                  end

                (* Step through w2 = 1 .. maxW2, and within each w2 through primes p in ascending order *)
                fun walkW2 (w2, curSubQ, lAcc, wAcc) =
                  if w2 > maxW2 then (lAcc, wAcc)
                  else
                    let
                      fun walkPrimes ([], curHiQ, lA, wA) = (curHiQ, lA, wA)
                        | walkPrimes ((pInf, ch) :: restP, curHiQ, lA, wA) =
                            let
                              val pCur = termAt (ch, w2 - 1)
                              val pNext = termAt (ch, w2)
                            in
                              if equal (pCur, pNext) then
                                walkPrimes (restP, curHiQ, lA, wA)
                              else
                                let
                                  (* Drop ONLY prime p from pCur to pNext while keeping other primes at curHiQ *)
                                  val otherGens =
                                    List.concat
                                      (List.map (fn (qInf, qCh) =>
                                        if qInf = pInf then pcGens pNext
                                        else
                                          let
                                            (* other primes already processed are at w2, unprocessed at w2-1 *)
                                            val seen = IntInf.< (qInf, pInf)
                                          in
                                            pcGens (termAt (qCh, if seen then w2 else w2 - 1))
                                          end) pChains)
                                  val nextLoQ = subgroup (qNilp, otherGens)
                                  val hiG = pullTerm curHiQ
                                  val loG = pullTerm nextLoQ
                                  val pInt = IntInf.toInt pInf
                                  (* Pick basis elements of hiG / loG INSIDE S_p cap hiG! *)
                                  val spG =
                                    case List.find (fn (q, _) => q = pInf) sb of
                                      SOME (_, s) => s
                                    | NONE => E.raiseError (E.Domain, "PcGroup.specialPresentation", "missing Sylow subgroup")
                                  val spInHi = intersection bdg (spG, hiG)
                                  val {quot = layerQ, hom = layerHom} = quotient (hiG, loG)
                                  val layerDim = numPcGens layerQ
                                  (* Spin basis of layerQ using images of spInHi *)
                                  val spImgs = List.map (fn x => (x, MathMap.applyHom (layerHom, x))) (pcGens spInHi)
                                  val basisInSp =
                                    let
                                      fun pick ([], curSub, chosen) = List.rev chosen
                                        | pick ((x, img) :: restS, curSub, chosen) =
                                            if member (curSub, img) then pick (restS, curSub, chosen)
                                            else pick (restS, subgroup (layerQ, img :: pcGens curSub), x :: chosen)
                                    in
                                      pick (spImgs, trivialSubgroup layerQ, [])
                                    end
                                  val wts = List.tabulate (layerDim, fn _ => (w1, w2, pInt))
                                in
                                  walkPrimes (restP, nextLoQ,
                                              (hiG, loG, pInt, SOME basisInSp) :: lA,
                                              List.revAppend (wts, wA))
                                end
                            end
                      val (nextSubQ, lAcc', wAcc') = walkPrimes (pChains, curSubQ, lAcc, wAcc)
                    in
                      walkW2 (w2 + 1, nextSubQ, lAcc', wAcc')
                    end

                val (lAcc', wAcc') = walkW2 (1, qNilp, layerAcc, wtAcc)
              in
                buildLgLayers (rest, w1 + 1, lAcc', wAcc')
              end

        val (lgLayers, lgWeightsList) = buildLgLayers (lSeries, 1, [], [])
        val aligned = alignToSeries (g, lgLayers)
        val spGrp = #group aligned
        val weightsVec = Vector.fromList lgWeightsList
        val primes = distinctPrimeFactorsIntInf (#order g)
        val spPcGens = Vector.fromList (pcGens spGrp)
        val sylowGens =
          List.map (fn pInf =>
            let
              val pInt = IntInf.toInt pInf
              val gens =
                let
                  fun go (i, acc) =
                    if i >= Vector.length weightsVec then List.rev acc
                    else
                      let
                        val (_, _, wp) = Vector.sub (weightsVec, i)
                      in
                        go (i + 1, if wp = pInt then Vector.sub (spPcGens, i) :: acc else acc)
                      end
                in
                  go (0, [])
                end
            in
              (pInf, gens)
            end) primes

        val fwdMap = MathMap.totalMap {
          domainName = "PcGroup",
          codomainName = "SpecialPcGroup",
          apply = #toAligned aligned,
          preimageOpt = SOME (fn y => if member (spGrp, y) then SOME (#fromAligned aligned y) else NONE)
        }
        val bwdMap = MathMap.totalMap {
          domainName = "SpecialPcGroup",
          codomainName = "PcGroup",
          apply = #fromAligned aligned,
          preimageOpt = SOME (fn x => if member (g, x) then SOME (#toAligned aligned x) else NONE)
        }
        val fwdHom = MathMap.makeHom {
          kind = MathMap.GroupHom, map = fwdMap,
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME (pcGens spGrp)
        }
        val bwdHom = MathMap.makeHom {
          kind = MathMap.GroupHom, map = bwdMap,
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME (pcGens g)
        }
      in
        {
          group = spGrp,
          iso = MathMap.makeIso (fwdHom, bwdHom),
          ag = {weights = weightsVec, sylowGens = sylowGens}
        }
      end

  (* ---- Submodule Lattice Helper (for `normalSubgroups` and `subgroups`) ---- *)

  (* Enumerate all M-invariant subspaces of F_p^d (returned as canonical RREF matrices)
     under linear action matrices `actMats : FpLA.mat list`. *)
  fun enumerateInvariantSubspaces (bdg : budget, oper : string, p : int, d : int, actMats : FpLA.mat list) : FpLA.mat list =
    if d = 0 then [Vector.fromList []]
    else
      let
        val maxSub = #maxSubgroups bdg

        (* Spin a single vector v in F_p^d under actMats into canonical RREF subspace *)
        fun spinVec (v : FpLA.vec) : FpLA.mat =
          let
            fun close ([], curMat, curPivs) = curMat
              | close (u :: queue, curMat, curPivs) =
                  let
                    val (q', m', p') =
                      List.foldl (fn (m, (qq, cm, cp)) =>
                        let
                          val w = FpLA.vecMulMat (p, u, m)
                          val red = FpLA.reduceModRref (p, cm, cp, w)
                        in
                          if isIdVec red then (qq, cm, cp)
                          else
                            let
                              val {rref = nm, pivots = np, ...} =
                                FpLA.rref (p, d, w :: Vector.foldr op:: [] cm)
                            in
                              (w :: qq, nm, np)
                            end
                        end) (queue, curMat, curPivs) actMats
                  in
                    close (q', m', p')
                  end
            val {rref = m0, pivots = p0, ...} = FpLA.rref (p, d, [v])
          in
            close ([v], m0, p0)
          end

        (* Projective points of F_p^k (first nonzero entry = 1) *)
        fun projPoints (k : int) : FpLA.vec list =
          let
            fun build (pos, acc) =
              if pos >= k then acc
              else
                let
                  val tailDim = k - 1 - pos
                  val basis = List.tabulate (tailDim, fn j => Vector.tabulate (k, fn c => if c = pos + 1 + j then 1 else 0))
                  val base = Vector.tabulate (k, fn c => if c = pos then 1 else 0)
                  val pts = enumerateAffineSpace (bdg, oper, p, base, basis)
                in
                  build (pos + 1, pts @ acc)
                end
          in
            build (0, [])
          end

        (* Estimate projective space size (p^d - 1) / (p - 1) *)
        val projSz = IntInf.quot (IntInf.- (intInfPow (IntInf.fromInt p, d), oneI), IntInf.fromInt (p - 1))
        val useDirectSpin = IntInf.<= (projSz, IntInf.fromInt (Int.max (maxSub * 4, 2000)))

        val cyclicSubs : FpLA.mat list =
          if useDirectSpin then
            let
              val pts = projPoints d
              val mp =
                List.foldl (fn (v, m) =>
                  let
                    val s = spinVec v
                  in
                    OrdMap.insert compareIntMat (m, s, ())
                  end) OrdMap.Empty pts
            in
              List.map #1 (OrdMap.toList mp)
            end
          else
            (* Large projective space: use SpinBasis.compositionSeries + Norton splitting to find
               minimal invariant subspaces! *)
            let
              val ff = FiniteField.init (IntInf.fromInt p, 1)
              val ffCtx = FiniteField.finiteFieldCtx ff
              val ffMats =
                List.map (fn mat =>
                  Vector.tabulate (d, fn r =>
                    Vector.tabulate (d, fn c =>
                      FiniteField.ofInt (ff, IntInf.fromInt (Vector.sub (Vector.sub (mat, r), c)))))) actMats
              val rng0 = Random.fromSeed 0wxA5A5A5A55A5A5A5A
              val ({basis, factors}, _) = SpinBasis.compositionSeries bdg ffCtx (rng0, {dim = d, gens = ffMats})
              val basisRows =
                Vector.tabulate (d, fn r =>
                  Vector.tabulate (d, fn c =>
                    let
                      val cs = FiniteField.toCoeffs (ff, Vector.sub (Vector.sub (basis, r), c))
                    in
                      if Vector.length cs = 0 then 0 else IntInf.toInt (Vector.sub (cs, 0))
                    end))
              fun collectPrefixes ([], _, acc) = acc
                | collectPrefixes (f :: rest, off, acc) =
                    let
                      val nextOff = off + #dim f
                      val rows = List.tabulate (nextOff, fn i => Vector.sub (basisRows, i))
                      val {rref = rf, ...} = FpLA.rref (p, d, rows)
                    in
                      collectPrefixes (rest, nextOff, rf :: acc)
                    end
              val stdSpins = List.tabulate (d, fn i => spinVec (Vector.tabulate (d, fn j => if i = j then 1 else 0)))
              val raw = collectPrefixes (factors, 0, stdSpins)
              val mp = List.foldl (fn (s, m) => OrdMap.insert compareIntMat (m, s, ())) OrdMap.Empty raw
            in
              List.map #1 (OrdMap.toList mp)
            end

        (* Close {0} under sums with cyclicSubs (BFS over lattice of invariant subspaces!) *)
        val zeroSub : FpLA.mat = Vector.fromList []
        fun closeSums ([], vis) = List.map #1 (OrdMap.toList vis)
          | closeSums (cur :: queue, vis) =
              let
                val curRows = Vector.foldr op:: [] cur
                val (q', vis') =
                  List.foldl (fn (cyc, (qq, vv)) =>
                    let
                      val sumRows = Vector.foldr op:: curRows cyc
                      val {rref = sumRref, ...} = FpLA.rref (p, d, sumRows)
                    in
                      case OrdMap.find compareIntMat (vv, sumRref) of
                        SOME _ => (qq, vv)
                      | NONE =>
                          let
                            val vv' = OrdMap.insert compareIntMat (vv, sumRref, ())
                            val () =
                              if OrdMap.size vv' > maxSub then
                                E.raiseError (E.Budget, oper, "invariant subspace count exceeds maxSubgroups")
                              else ()
                          in
                            (sumRref :: qq, vv')
                          end
                    end) (queue, vis) cyclicSubs
              in
                closeSums (q', vis')
              end
      in
        closeSums ([zeroSub], OrdMap.insert compareIntMat (OrdMap.Empty, zeroSub, ()))
      end

  (* ---- Normal Subgroups (`normalSubgroups`) ---- *)

  fun normalSubgroups (bdg : budget) (g : t) : subgroup_class list =
    if #order g = oneI then
      [{subgroup = g, order = oneI, length = oneI}]
    else
      let
        val aligned = alignToEas g
        val gA = #group aligned
        val layers = #layers aligned
        val numL = Vector.length layers
        val maxSub = #maxSubgroups bdg

        fun lift (k : int, normSubs : t list) : t list =
          if k >= numL then normSubs
          else
            let
              val layer = Vector.sub (layers, k)
              val vStart = #startIdx layer
              val d = #dim layer
              val p = #prime layer
              val cutNext = vStart + d
              val qFull = sliceQuotient (gA, cutNext)
              val qCol = #ambient qFull
              val gGensQ = pcGens qFull
              val vElts = List.tabulate (d, fn i => PcCollector.generator (qCol, vStart + i))
              val gActMats = List.map (fn x => layerActionMat (qFull, vStart, d, x)) gGensQ
              (* All G-invariant subspaces of V *)
              val gInvSubs = enumerateInvariantSubspaces (bdg, "PcGroup.normalSubgroups", p, d, gActMats)

              fun liftOne (kPrev : t, acc) =
                let
                  val kPreGens = List.map (fn u => padVec (u, cutNext)) (pcGens kPrev)
                  val kTilde = subgroup (qFull, kPreGens @ vElts)
                  (* Necessary condition: [kTilde, V] <= W *)
                  val commKV =
                    List.concat
                      (List.map (fn u =>
                        List.map (fn v => layerSlice (PcCollector.commutator defBdg (qCol, u, v), vStart, d)) vElts)
                        kPreGens)
                  val {rref = commRref, ...} = FpLA.rref (p, d, commKV)

                  fun subContains (subMat : FpLA.mat, subPivs : int vector, reqMat : FpLA.mat) : bool =
                    Vector.all (fn r => isIdVec (FpLA.reduceModRref (p, subMat, subPivs, r))) reqMat

                  fun tryW (wRref : FpLA.mat, accW) =
                    let
                      val {rref = wR, pivots = wPivs, rank = wRank} =
                        FpLA.rref (p, d, Vector.foldr op:: [] wRref)
                    in
                      if not (subContains (wR, wPivs, commRref)) then accW
                      else
                        let
                          val wElts = List.map (fn r => embedLayerVec (cutNext, vStart, r)) (Vector.foldr op:: [] wR)
                        in
                          if wRank = d then
                            kTilde :: accW
                          else if List.null kPreGens then
                            subgroup (qFull, wElts) :: accW
                          else
                            (* Quotient qFull by W (which is normal in qFull!), solve complement + normality linear system! *)
                            let
                              val wSub = subgroup (qFull, wElts)
                              val {quot = qBar, hom = qBarHom} = quotient (qFull, wSub)
                              val vBarSub = subgroup (qBar, List.map (fn u => MathMap.applyHom (qBarHom, u)) vElts)
                              val kBarSub = subgroup (qBar, List.map (fn u => MathMap.applyHom (qBarHom, u)) (pcGens kTilde))
                              val dBar = numPcGens vBarSub
                              (* Align kBarSub with vBarSub on bottom, AND include G-normality equations! *)
                              val {quot = kTop, hom = kTopHom} = quotient (kBarSub, vBarSub)
                              val m = numPcGens kTop
                              val uLifts =
                                Vector.tabulate (m, fn i =>
                                  case MathMap.preimageHom (kTopHom, PcCollector.generator (#ambient kTop, i)) of
                                    SOME x => x
                                  | NONE => E.raiseError (E.Domain, "PcGroup.normalSubgroups", "preimage failed"))
                              val vBarGens = Vector.fromList (pcGens vBarSub)
                              val qBarCol = #ambient qBar
                              fun vBarCoords (x : elt) : FpLA.vec =
                                case siftWithExps (qBarCol, #cgs vBarSub, x) of
                                  SOME cv => cv
                                | NONE => E.raiseError (E.Domain, "PcGroup.normalSubgroups", "expected element in V/W")
                              fun vBarEmbed (cv : FpLA.vec) : elt =
                                let
                                  fun go (i, a) =
                                    if i >= dBar then a
                                    else
                                      let
                                        val e = Vector.sub (cv, i)
                                      in
                                        if e = 0 then go (i + 1, a)
                                        else go (i + 1, PcCollector.mul defBdg (qBarCol, a, PcCollector.pow defBdg (qBarCol, Vector.sub (vBarGens, i), IntInf.fromInt e)))
                                      end
                                in
                                  go (0, identity qBar)
                                end
                              fun vBarActMat (x : elt) : FpLA.mat =
                                Vector.tabulate (dBar, fn i =>
                                  vBarCoords (PcCollector.conjugate defBdg (qBarCol, Vector.sub (vBarGens, i), x)))

                              val uInvLifts = Vector.tabulate (m, fn i => PcCollector.inv defBdg (qBarCol, Vector.sub (uLifts, i)))
                              val uMats = Vector.tabulate (m, fn i => vBarActMat (Vector.sub (uLifts, i)))
                              val uInvMats = Vector.tabulate (m, fn i => FpLA.matInv (p, dBar, Vector.sub (uMats, i)))
                              val idD = FpLA.idMat dBar
                              val zeroD = FpLA.zeroMat (dBar, dBar)

                              fun evalWordBar (letters : (int * int) list) : elt * FpLA.mat vector =
                                let
                                  fun step ([], curU, coeffs) = (curU, coeffs)
                                    | step ((s, sgn) :: rest, curU, coeffs) =
                                        if sgn = 1 then
                                          let
                                            val ms = Vector.sub (uMats, s)
                                            val curU' = PcCollector.mul defBdg (qBarCol, curU, Vector.sub (uLifts, s))
                                            val coeffs' = Vector.tabulate (m, fn t =>
                                              let val pr = FpLA.matMul (p, Vector.sub (coeffs, t), ms)
                                              in if t = s then FpLA.matAdd (p, pr, idD) else pr end)
                                          in
                                            step (rest, curU', coeffs')
                                          end
                                        else
                                          let
                                            val msInv = Vector.sub (uInvMats, s)
                                            val curU' = PcCollector.mul defBdg (qBarCol, curU, Vector.sub (uInvLifts, s))
                                            val coeffs' = Vector.tabulate (m, fn t =>
                                              let val pr = FpLA.matMul (p, Vector.sub (coeffs, t), msInv)
                                              in if t = s then FpLA.matSub (p, pr, msInv) else pr end)
                                          in
                                            step (rest, curU', coeffs')
                                          end
                                in
                                  step (letters, identity qBar, Vector.tabulate (m, fn _ => zeroD))
                                end

                              fun expandPos w = List.concat (List.map (fn (s, e) => List.tabulate (e, fn _ => (s, 1))) w)
                              fun invertPos w = List.rev (List.map (fn (s, _) => (s, ~1)) (expandPos w))

                              val kTopKey = extractAmbientKey (#subCol kTop)
                              val kTopRo = #relOrders kTopKey
                              (* Complement equations (same as solveEaComplements) *)
                              val compEqs : (FpLA.vec * FpLA.mat vector) list =
                                let
                                  val pows = List.tabulate (m, fn i =>
                                    let
                                      val rw = List.tabulate (Vector.sub (kTopRo, i), fn _ => (i, 1))
                                               @ invertPos (expVecToWord (Vector.sub (#powers kTopKey, i)))
                                      val (tu, cs) = evalWordBar rw
                                    in
                                      (FpLA.vecNeg (p, vBarCoords tu), cs)
                                    end)
                                  fun conjs (i, j, a) =
                                    if i >= m - 1 then List.rev a
                                    else if j >= m then conjs (i + 1, i + 2, a)
                                    else
                                      let
                                        val rw = [(i, ~1), (j, 1), (i, 1)]
                                                 @ invertPos (expVecToWord (Vector.sub (Vector.sub (#conjs kTopKey, j), i)))
                                        val (tu, cs) = evalWordBar rw
                                      in
                                        conjs (i, j + 1, (FpLA.vecNeg (p, vBarCoords tu), cs) :: a)
                                      end
                                in
                                  pows @ conjs (0, 1, [])
                                end

                              (* Normality equations: for each gGen x in qBar and each i in 0..m-1,
                                 (u_i * v_i)^x must equal word_w(u_0*v_0, ..., u_{m-1}*v_{m-1})
                                 where w = proj(u_i^x) in kTop! *)
                              val gBarGens = pcGens qBar
                              val normEqs : (FpLA.vec * FpLA.mat vector) list =
                                List.concat
                                  (List.map (fn gx =>
                                    let
                                      val mgx = vBarActMat gx
                                    in
                                      List.tabulate (m, fn i =>
                                        let
                                          val uix = PcCollector.conjugate defBdg (qBarCol, Vector.sub (uLifts, i), gx)
                                          val wTop = expVecToWord (MathMap.applyHom (kTopHom, uix))
                                          val (wu, wCoeffs) = evalWordBar (expandPos wTop)
                                          (* We need: uix * (v_i * mgx) = wu * (\sum_t v_t * wCoeffs[t])
                                             <=> \sum_t v_t * (wCoeffs[t] - (if t=i then mgx else 0)) = wu^-1 * uix *)
                                          val diff = vBarCoords (PcCollector.mul defBdg (qBarCol, PcCollector.inv defBdg (qBarCol, wu), uix))
                                          val eqCoeffs =
                                            Vector.tabulate (m, fn t =>
                                              if t = i then FpLA.matSub (p, Vector.sub (wCoeffs, t), mgx)
                                              else Vector.sub (wCoeffs, t))
                                        in
                                          (diff, eqCoeffs)
                                        end)
                                    end) gBarGens)

                              val allEqs = compEqs @ normEqs
                              val numEqBlocks = List.length allEqs
                              val numVars = m * dBar
                              val numEqs = numEqBlocks * dBar
                              val rhsArr = Array.array (numEqs, 0)
                              val colArr = Array.tabulate (numVars, fn _ => Array.array (numEqs, 0))
                              val () =
                                let
                                  fun fill ([], _) = ()
                                    | fill ((rhsV, cs) :: rest, bIdx) =
                                        let
                                          val eqOff = bIdx * dBar
                                          fun fR c = if c >= dBar then () else (Array.update (rhsArr, eqOff + c, Vector.sub (rhsV, c)); fR (c + 1))
                                          val () = fR 0
                                          fun fT t =
                                            if t >= m then ()
                                            else
                                              let
                                                val mt = Vector.sub (cs, t)
                                                val vOff = t * dBar
                                                fun fRow r =
                                                  if r >= dBar then ()
                                                  else
                                                    let
                                                      val rv = Vector.sub (mt, r)
                                                      val dst = Array.sub (colArr, vOff + r)
                                                      fun fCol c = if c >= dBar then () else (Array.update (dst, eqOff + c, Vector.sub (rv, c)); fCol (c + 1))
                                                    in
                                                      fCol 0; fRow (r + 1)
                                                    end
                                              in
                                                fRow 0; fT (t + 1)
                                              end
                                          val () = fT 0
                                        in
                                          fill (rest, bIdx + 1)
                                        end
                                in
                                  fill (allEqs, 0)
                                end
                              val aMat = Vector.tabulate (numVars, fn i =>
                                let val row = Array.sub (colArr, i) in Vector.tabulate (numEqs, fn j => Array.sub (row, j)) end)
                              val bVec = Vector.tabulate (numEqs, fn j => Array.sub (rhsArr, j))
                            in
                              case FpLA.solveLeft (p, numVars, numEqs, aMat, bVec) of
                                NONE => accW
                              | SOME (v0, ker) =>
                                  let
                                    val sols = enumerateAffineSpace (bdg, "PcGroup.normalSubgroups", p, v0, ker)
                                    val newSubs =
                                      List.map (fn sol =>
                                        let
                                          val lBarGens =
                                            List.tabulate (m, fn t =>
                                              let
                                                val vt = Vector.tabulate (dBar, fn c => Vector.sub (sol, t * dBar + c))
                                              in
                                                PcCollector.mul defBdg (qBarCol, Vector.sub (uLifts, t), vBarEmbed vt)
                                              end)
                                          val preGens =
                                            List.map (fn y =>
                                              case MathMap.preimageHom (qBarHom, y) of
                                                SOME x => x
                                              | NONE => E.raiseError (E.Domain, "PcGroup.normalSubgroups", "preimage failed")) lBarGens
                                        in
                                          subgroup (qFull, preGens @ wElts)
                                        end) sols
                                    val res = newSubs @ accW
                                    val () =
                                      if List.length res > maxSub then
                                        E.raiseError (E.Budget, "PcGroup.normalSubgroups", "normal subgroup count exceeds maxSubgroups")
                                      else ()
                                  in
                                    res
                                  end
                            end
                        end
                    end
                in
                  List.foldl tryW acc gInvSubs
                end

              val nextNorms = List.foldl liftOne [] normSubs
            in
              lift (k + 1, nextNorms)
            end

        val normsA = lift (0, [cyclic 1])
      in
        List.map (fn nA =>
          let
            val sub = subgroup (g, List.map (#fromAligned aligned) (pcGens nA))
          in
            {subgroup = sub, order = #order sub, length = oneI}
          end) normsA
      end

  (* ---- All Conjugacy Classes of Subgroups (Hulpke Elementary-Abelian Lifting) ---- *)

  fun subgroups (bdg : budget) (opts : {orderEqual : IntInf.int option, orderDividing : IntInf.int option}) (g : t)
      : subgroup_class list =
    let
      val eqOpt = #orderEqual opts
      val divOpt = #orderDividing opts
      val () =
        case eqOpt of
          SOME e => if IntInf.<= (e, zeroI) then E.raiseError (E.Domain, "PcGroup.subgroups", "orderEqual must be positive") else ()
        | NONE => ()
      val () =
        case divOpt of
          SOME d => if IntInf.<= (d, zeroI) then E.raiseError (E.Domain, "PcGroup.subgroups", "orderDividing must be positive") else ()
        | NONE => ()

      fun matchesFinal (ord : IntInf.int) : bool =
        (case eqOpt of SOME e => ord = e | NONE => true) andalso
        (case divOpt of SOME d => IntInf.rem (d, ord) = zeroI | NONE => true)

      fun canReach (ord : IntInf.int, remMaxFactor : IntInf.int) : bool =
        (case divOpt of SOME d => IntInf.rem (d, ord) = zeroI | NONE => true) andalso
        (case eqOpt of
           SOME e => IntInf.rem (e, ord) = zeroI andalso IntInf.>= (IntInf.* (ord, remMaxFactor), e)
         | NONE => true)
    in
      if #order g = oneI then
        if matchesFinal oneI then [{subgroup = g, order = oneI, length = oneI}] else []
      else
        let
          val aligned = alignToEas g
          val gA = #group aligned
          val layers = #layers aligned
          val numL = Vector.length layers
          val maxSub = #maxSubgroups bdg

          (* Remaining layer order product |N_k| for pruning *)
          val remOrds =
            let
              val arr = Array.array (numL + 1, oneI)
              fun fill i =
                if i < 0 then ()
                else
                  let
                    val l = Vector.sub (layers, i)
                    val lOrd = intInfPow (IntInf.fromInt (#prime l), #dim l)
                  in
                    Array.update (arr, i, IntInf.* (lOrd, Array.sub (arr, i + 1)));
                    fill (i - 1)
                  end
              val () = fill (numL - 1)
            in
              Vector.tabulate (numL + 1, fn i => Array.sub (arr, i))
            end

          (* Each state at level k is (K, N_G(K)) in sliceQuotient (gA, startIdx_k) *)
          fun lift (k : int, classes : (t * t) list) : (t * t) list =
            if k >= numL then classes
            else
              let
                val layer = Vector.sub (layers, k)
                val vStart = #startIdx layer
                val d = #dim layer
                val p = #prime layer
                val cutNext = vStart + d
                val remAfter = Vector.sub (remOrds, k + 1)
                val qFull = sliceQuotient (gA, cutNext)
                val qCol = #ambient qFull
                val vElts = List.tabulate (d, fn i => PcCollector.generator (qCol, vStart + i))

                fun liftOne ((kPrev, nPrev), accClasses) =
                  let
                    val kPreGens = List.map (fn u => padVec (u, cutNext)) (pcGens kPrev)
                    val nPreGens = List.map (fn u => padVec (u, cutNext)) (pcGens nPrev)
                    val kTilde = subgroup (qFull, kPreGens @ vElts)
                    val nTilde = subgroup (qFull, nPreGens @ vElts)
                    val kActMats = List.map (fn x => layerActionMat (qFull, vStart, d, x)) kPreGens
                    val kInvSubs = enumerateInvariantSubspaces (bdg, "PcGroup.subgroups", p, d, kActMats)

                    (* Partition kInvSubs into orbits under N_tilde *)
                    val nTopCgs = computeCgs (qCol, nPreGens)
                    fun actSubspace (rrefMat : FpLA.mat, c : elt) : FpLA.mat =
                      let
                        val mc = layerActionMat (qFull, vStart, d, c)
                        val mapped = FpLA.matMul (p, rrefMat, mc)
                        val {rref = rf, ...} = FpLA.rref (p, d, Vector.foldr op:: [] mapped)
                      in
                        rf
                      end

                    fun splitSubOrbits ([], _, accOrbs) = accOrbs
                      | splitSubOrbits (w :: rest, visited, accOrbs) =
                          case OrdMap.find compareIntMat (visited, w) of
                            SOME _ => splitSubOrbits (rest, visited, accOrbs)
                          | NONE =>
                              let
                                val {orbit, stabGens} =
                                  pcOrbitStabilizer
                                    (bdg, "PcGroup.subgroups.subspace", qCol, nTopCgs,
                                     actSubspace, compareIntMat, w)
                                val visited' =
                                  List.foldl (fn ((pt, _), mp) => OrdMap.insert compareIntMat (mp, pt, ()))
                                    visited (OrdMap.toList orbit)
                                val nW = subgroup (qFull, stabGens @ vElts)
                              in
                                splitSubOrbits (rest, visited', (w, nW) :: accOrbs)
                              end

                    val wOrbs = splitSubOrbits (kInvSubs, OrdMap.Empty, [])

                    fun processW ((wRref, nW), accW) =
                      let
                        val wDim = Vector.length wRref
                        val targetOrd = IntInf.* (#order kPrev, intInfPow (IntInf.fromInt p, wDim))
                      in
                        if not (canReach (targetOrd, remAfter)) then accW
                        else
                          let
                            val wElts = List.map (fn r => embedLayerVec (cutNext, vStart, r)) (Vector.foldr op:: [] wRref)
                          in
                            if wDim = d then
                              let
                                val nNext = normalizer bdg (nW, kTilde)
                              in
                                (kTilde, nNext) :: accW
                              end
                            else if List.null kPreGens then
                              let
                                val lSub = subgroup (qFull, wElts)
                              in
                                (lSub, nW) :: accW
                              end
                            else
                              let
                                val wSub = subgroup (qFull, wElts)
                                val {quot = qBar, hom = qBarHom} = quotient (nW, wSub)
                                val vBarSub = subgroup (qBar, List.map (fn u => MathMap.applyHom (qBarHom, u)) vElts)
                                val kBarSub = subgroup (qBar, List.map (fn u => MathMap.applyHom (qBarHom, u)) (pcGens kTilde))
                                val compsBar = complements bdg (kBarSub, vBarSub)
                              in
                                if List.null compsBar then accW
                                else
                                  let
                                    (* Deduplicate complements under qBar = nW / W conjugation using canonical CGS *)
                                    val qBarCol = #ambient qBar
                                    val qBarGens = pcGens qBar
                                    (* Find orbits of V-classes of complements under qBar *)
                                    val vBarElts = elements bdg vBarSub
                                    fun compKey (cSub : t) : elt list =
                                      (* Canonical key of the V-conjugacy class of cSub: lex-min CGS across v in V! *)
                                      let
                                        fun cmpCgsList ([], []) = EQUAL
                                          | cmpCgsList ([], _) = LESS
                                          | cmpCgsList (_, []) = GREATER
                                          | cmpCgsList (a :: at, b :: bt) =
                                              case compareIntVec (a, b) of
                                                EQUAL => cmpCgsList (at, bt)
                                              | c => c
                                        val initKey = pcGens cSub
                                      in
                                        List.foldl (fn (v, best) =>
                                          let
                                            val cv = subgroup (qBar, List.map (fn u => PcCollector.conjugate defBdg (qBarCol, u, v)) (pcGens cSub))
                                            val kCv = pcGens cv
                                          in
                                            if cmpCgsList (kCv, best) = LESS then kCv else best
                                          end) initKey vBarElts
                                      end

                                    fun cmpKey ([], []) = EQUAL
                                      | cmpKey ([], _) = LESS
                                      | cmpKey (_, []) = GREATER
                                      | cmpKey (a :: at, b :: bt) =
                                          case compareIntVec (a, b) of
                                            EQUAL => cmpKey (at, bt)
                                          | c => c

                                    fun orbitOfComp (cStart : t) =
                                      let
                                        val k0 = compKey cStart
                                        fun bfs ([], vis) = vis
                                          | bfs (cur :: q, vis) =
                                              let
                                                val (q', vis') =
                                                  List.foldl (fn (x, (qq, vv)) =>
                                                    let
                                                      val nxt = subgroup (qBar, List.map (fn u => PcCollector.conjugate defBdg (qBarCol, u, x)) (pcGens cur))
                                                      val kn = compKey nxt
                                                    in
                                                      case OrdMap.find cmpKey (vv, kn) of
                                                        SOME _ => (qq, vv)
                                                      | NONE => (nxt :: qq, OrdMap.insert cmpKey (vv, kn, ()))
                                                    end) (q, vis) qBarGens
                                              in
                                                bfs (q', vis')
                                              end
                                      in
                                        bfs ([cStart], OrdMap.insert cmpKey (OrdMap.Empty, k0, ()))
                                      end

                                    fun dedupComps ([], _, out) = out
                                      | dedupComps (c :: rest, seen, out) =
                                          let
                                            val ck = compKey c
                                          in
                                            case OrdMap.find cmpKey (seen, ck) of
                                              SOME _ => dedupComps (rest, seen, out)
                                            | NONE =>
                                                let
                                                  val orb = orbitOfComp c
                                                  val seen' =
                                                    List.foldl (fn ((ok, _), mp) => OrdMap.insert cmpKey (mp, ok, ()))
                                                      seen (OrdMap.toList orb)
                                                  val lifts =
                                                    List.map (fn y =>
                                                      case MathMap.preimageHom (qBarHom, y) of
                                                        SOME x => x
                                                      | NONE => E.raiseError (E.Domain, "PcGroup.subgroups", "preimage failed")) (pcGens c)
                                                  val lFull = subgroup (qFull, lifts @ wElts)
                                                  val nFull = normalizer bdg (nW, lFull)
                                                  val out' = (lFull, nFull) :: out
                                                  val () =
                                                    if List.length out' > maxSub then
                                                      E.raiseError (E.Budget, "PcGroup.subgroups", "subgroup class count exceeds maxSubgroups")
                                                    else ()
                                                in
                                                  dedupComps (rest, seen', out')
                                                end
                                          end
                                  in
                                    dedupComps (compsBar, OrdMap.Empty, accW)
                                  end
                              end
                          end
                      end
                  in
                    List.foldl processW accClasses wOrbs
                  end

                val nextClasses = List.foldl liftOne [] classes
                val () =
                  if List.length nextClasses > maxSub then
                    E.raiseError (E.Budget, "PcGroup.subgroups", "subgroup class count exceeds maxSubgroups")
                  else ()
              in
                lift (k + 1, nextClasses)
              end

          val finalClasses =
            if canReach (oneI, #order g) then lift (0, [(cyclic 1, cyclic 1)]) else []
          val totalOrd = #order g
        in
          List.mapPartial (fn (subA, normA) =>
            if not (matchesFinal (#order subA)) then NONE
            else
              let
                val sub = subgroup (g, List.map (#fromAligned aligned) (pcGens subA))
                val len = IntInf.quot (totalOrd, #order normA)
              in
                SOME {subgroup = sub, order = #order sub, length = len}
              end) finalClasses
        end
    end

  (* ---- Permutation Group Conversions (`fromPermGroup` & `toPermGroup`) ---- *)

  fun fromPermGroup (bdg : budget) (pg : perm_group) : {group : t, iso : (Perm.t, elt) MathMap.iso} =
    if not (PermSubgroups.isSolvable bdg pg) then
      E.raiseError (E.Domain, "PcGroup.fromPermGroup", "permutation group is not solvable")
    else if PermGroup.order pg = oneI then
      let
        val triv = cyclic 1
        val idP = Perm.identity (PermGroup.degree pg)
        val idE = identity triv
        val fwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PermGroup", codomainName = "PcGroup",
            apply = fn p => if p = idP then idE else E.raiseError (E.Domain, "PcGroup.fromPermGroup.fwd", "element not in group"),
            preimageOpt = SOME (fn e => if e = idE then SOME idP else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME []
        }
        val bwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PcGroup", codomainName = "PermGroup",
            apply = fn e => if e = idE then idP else E.raiseError (E.Domain, "PcGroup.fromPermGroup.bwd", "element not in group"),
            preimageOpt = SOME (fn p => if p = idP then SOME idE else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME []
        }
      in
        {group = triv, iso = MathMap.makeIso (fwd, bwd)}
      end
    else
      let
        val series = PermSubgroups.compositionSeries bdg pg
        val deg = PermGroup.degree pg
        val idP = Perm.identity deg

        fun buildPairs ([], acc) = List.rev acc
          | buildPairs ([_], acc) = List.rev acc
          | buildPairs (hi :: (rest as lo :: _), acc) =
              let
                val pOrd = IntInf.toInt (IntInf.quot (PermGroup.order hi, PermGroup.order lo))
                val candGens = PermGroup.strongGens hi @ PermGroup.generators hi
                val gi =
                  case List.find (fn x => not (PermGroup.member (lo, x))) candGens of
                    SOME x => x
                  | NONE => E.raiseError (E.Domain, "PcGroup.fromPermGroup", "failed to find composition generator")
              in
                buildPairs (rest, (gi, Perm.inv gi, pOrd, lo) :: acc)
              end

        val chain = Vector.fromList (buildPairs (series, []))
        val n = Vector.length chain

        fun permToExp (x : Perm.t) : elt =
          if not (PermGroup.member (pg, x)) then
            E.raiseError (E.Domain, "PcGroup.fromPermGroup.fwd", "permutation does not belong to group")
          else
            let
              val out = Array.array (n, 0)
              fun go (i, cur) =
                if i >= n then Vector.tabulate (n, fn j => Array.sub (out, j))
                else
                  let
                    val (_, giInv, pOrd, lo) = Vector.sub (chain, i)
                    fun findExp (e, c) =
                      if e >= pOrd then
                        E.raiseError (E.Domain, "PcGroup.fromPermGroup.sift", "sifting failed along composition series")
                      else if PermGroup.member (lo, c) then (e, c)
                      else findExp (e + 1, Perm.compose (giInv, c))
                    val (ei, nextCur) = findExp (0, cur)
                    val () = Array.update (out, i, ei)
                  in
                    go (i + 1, nextCur)
                  end
            in
              go (0, x)
            end

        fun expToPerm (v : elt) : Perm.t =
          let
            fun go (i, acc) =
              if i >= n then acc
              else
                let
                  val e = Vector.sub (v, i)
                in
                  if e = 0 then go (i + 1, acc)
                  else
                    let
                      val (gi, _, _, _) = Vector.sub (chain, i)
                    in
                      go (i + 1, Perm.compose (acc, Perm.pow (gi, IntInf.fromInt e)))
                    end
                end
          in
            go (0, idP)
          end

        val ro = Vector.tabulate (n, fn i => #3 (Vector.sub (chain, i)))
        val powers =
          Vector.tabulate (n, fn i =>
            let
              val (gi, _, pi, _) = Vector.sub (chain, i)
            in
              expVecToWord (permToExp (Perm.pow (gi, IntInf.fromInt pi)))
            end)
        val conjs =
          let
            fun go (i, j, acc) =
              if i >= n - 1 then List.rev acc
              else if j >= n then go (i + 1, i + 2, acc)
              else
                let
                  val (gi, _, _, _) = Vector.sub (chain, i)
                  val (gj, _, _, _) = Vector.sub (chain, j)
                in
                  go (i, j + 1, (j, i, expVecToWord (permToExp (Perm.conjugate (gj, gi)))) :: acc)
                end
          in
            go (0, 1, [])
          end

        val pcg = makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = conjs})

        val fwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PermGroup", codomainName = "PcGroup",
            apply = permToExp,
            preimageOpt = SOME (fn v => if member (pcg, v) then SOME (expToPerm v) else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME (pcGens pcg)
        }
        val bwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PcGroup", codomainName = "PermGroup",
            apply = fn v => (checkMember ("PcGroup.fromPermGroup.bwd", pcg, v); expToPerm v),
            preimageOpt = SOME (fn p => if PermGroup.member (pg, p) then SOME (permToExp p) else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME (List.tabulate (n, fn i => #1 (Vector.sub (chain, i))))
        }
      in
        {group = pcg, iso = MathMap.makeIso (fwd, bwd)}
      end

  fun toPermGroup (bdg : budget) (g : t) : {group : perm_group, iso : (elt, Perm.t) MathMap.iso} =
    if #order g = oneI then
      let
        val triv = PermGroup.trivial 1
        val idP = Perm.identity 1
        val idE = identity g
        val fwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PcGroup", codomainName = "PermGroup",
            apply = fn e => (checkMember ("PcGroup.toPermGroup.fwd", g, e); idP),
            preimageOpt = SOME (fn p => if p = idP then SOME idE else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME []
        }
        val bwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PermGroup", codomainName = "PcGroup",
            apply = fn p => if p = idP then idE else E.raiseError (E.Domain, "PcGroup.toPermGroup.bwd", "element not in group"),
            preimageOpt = SOME (fn e => if member (g, e) then SOME idP else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME []
        }
      in
        {group = triv, iso = MathMap.makeIso (fwd, bwd)}
      end
    else
      let
        (* Try faithful small-degree coset action via maximal subgroups when |G| > 64;
           for |G| <= 64 (or fallback), regular representation is compact and exact! *)
        val ord = #order g
        val col = #ambient g
        val cgs = #cgs g
        val k = Vector.length cgs

        fun buildFromGenImages (deg : int, imgVec : Perm.t vector) : {group : perm_group, iso : (elt, Perm.t) MathMap.iso} =
          let
            val imgList = Vector.foldr op:: [] imgVec
            val pg = PermGroup.fromGens bdg (deg, imgList)
            (* Build descending chain P_0 > P_1 > ... > P_k = 1 for fast BSGS sifting *)
            val pChain =
              let
                fun build (i, curSub, acc) =
                  if i < 0 then Vector.fromList acc
                  else
                    let
                      val pi = Vector.sub (imgVec, i)
                      val nextSub = PermGroup.fromGens bdg (deg, pi :: PermGroup.strongGens curSub)
                    in
                      build (i - 1, nextSub, (pi, Perm.inv pi, #relOrd (Vector.sub (cgs, i)), curSub) :: acc)
                    end
              in
                build (k - 1, PermGroup.trivial deg, [])
              end
            fun fwdFn (x : elt) : Perm.t =
              case siftWithExps (col, cgs, x) of
                NONE => E.raiseError (E.Domain, "PcGroup.toPermGroup.fwd", "element not in group")
              | SOME exps =>
                  let
                    fun go (i, acc) =
                      if i >= k then acc
                      else
                        let
                          val e = Vector.sub (exps, i)
                        in
                          if e = 0 then go (i + 1, acc)
                          else go (i + 1, Perm.compose (acc, Perm.pow (Vector.sub (imgVec, i), IntInf.fromInt e)))
                        end
                  in
                    go (0, Perm.identity deg)
                  end
            fun bwdFn (p : Perm.t) : elt =
              if not (PermGroup.member (pg, p)) then
                E.raiseError (E.Domain, "PcGroup.toPermGroup.bwd", "permutation not in image group")
              else
                let
                  fun go (i, curP, accE) =
                    if i >= k then accE
                    else
                      let
                        val (_, piInv, rOrd, subBelow) = Vector.sub (pChain, i)
                        fun findE (e, c) =
                          if e >= rOrd then
                            E.raiseError (E.Domain, "PcGroup.toPermGroup.bwd", "internal sift error")
                          else if PermGroup.member (subBelow, c) then (e, c)
                          else findE (e + 1, Perm.compose (piInv, c))
                        val (ei, nextP) = findE (0, curP)
                        val accE' =
                          if ei = 0 then accE
                          else
                            PcCollector.mul defBdg (col, accE,
                              PcCollector.pow defBdg (col, #elt (Vector.sub (cgs, i)), IntInf.fromInt ei))
                      in
                        go (i + 1, nextP, accE')
                      end
                in
                  go (0, p, identity g)
                end
            val fwd = MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.totalMap {
                domainName = "PcGroup", codomainName = "PermGroup",
                apply = fwdFn,
                preimageOpt = SOME (fn p => if PermGroup.member (pg, p) then SOME (bwdFn p) else NONE)
              },
              isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [], imageGensOpt = SOME imgList
            }
            val bwd = MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.totalMap {
                domainName = "PermGroup", codomainName = "PcGroup",
                apply = bwdFn,
                preimageOpt = SOME (fn e => if member (g, e) then SOME (fwdFn e) else NONE)
              },
              isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [], imageGensOpt = SOME (pcGens g)
            }
          in
            {group = pg, iso = MathMap.makeIso (fwd, bwd)}
          end

        fun buildCosetRep (subs : t list) : (int * Perm.t vector) option =
          let
            (* Compute right cosets H\G for each H in subs via right-action BFS *)
            fun cosetsOf (h : t) : (int * Perm.t vector) option =
              let
                val idx = index (g, h)
              in
                if IntInf.> (idx, IntInf.fromInt (#maxCosets bdg)) then NONE
                else
                  let
                    val d = IntInf.toInt idx
                    val hCgs = #cgs h
                    (* Canonical coset rep for H*x via checking h_i*x^-1? Simpler:
                       for small d, test membership x * y^-1 in H! *)
                    val gGens = Vector.tabulate (k, fn i => #elt (Vector.sub (cgs, i)))
                    fun findCosetIdx (x : elt, reps : elt list) : int option =
                      let
                        val xInv = PcCollector.inv defBdg (col, x)
                        fun go ([], _) = NONE
                          | go (r :: rest, idx0) =
                              if memberCgs (col, hCgs, PcCollector.mul defBdg (col, r, xInv)) then SOME idx0
                              else go (rest, idx0 + 1)
                      in
                        go (reps, 0)
                      end
                    fun bfs ([], repsRev) = Vector.fromList (List.rev repsRev)
                      | bfs (r :: queue, repsRev) =
                          let
                            val repsNow = List.rev repsRev
                            val (q', rRev') =
                              Vector.foldl (fn (gi, (qq, rr)) =>
                                let
                                  val nxt = PcCollector.mul defBdg (col, r, gi)
                                in
                                  case findCosetIdx (nxt, List.rev rr) of
                                    SOME _ => (qq, rr)
                                  | NONE => (qq @ [nxt], nxt :: rr)
                                end) (queue, repsRev) gGens
                            val _ = repsNow
                          in
                            bfs (q', rRev')
                          end
                    val repVec = bfs ([identity g], [identity g])
                    val repList = Vector.foldr op:: [] repVec
                    val imgs =
                      Vector.tabulate (k, fn giIdx =>
                        let
                          val gi = Vector.sub (gGens, giIdx)
                          val im =
                            Vector.tabulate (d, fn cIdx =>
                              let
                                val prod = PcCollector.mul defBdg (col, Vector.sub (repVec, cIdx), gi)
                              in
                                case findCosetIdx (prod, repList) of
                                  SOME j => j + 1
                                | NONE => E.raiseError (E.Domain, "PcGroup.toPermGroup", "coset lookup failed")
                              end)
                        in
                          Perm.fromImages im
                        end)
                  in
                    SOME (d, imgs)
                  end
              end
            fun combine ([], curDeg, accPerms) = SOME (curDeg, accPerms)
              | combine (h :: rest, curDeg, accPerms) =
                  case cosetsOf h of
                    NONE => NONE
                  | SOME (d, imgs) =>
                      let
                        val nextPerms =
                          Vector.tabulate (k, fn giIdx =>
                            let
                              val prevV = Perm.toImages (Vector.sub (accPerms, giIdx))
                              val curV = Perm.toImages (Vector.sub (imgs, giIdx))
                            in
                              Perm.fromImages
                                (Vector.tabulate (curDeg + d, fn pt =>
                                  if pt < curDeg then Vector.sub (prevV, pt)
                                  else curDeg + Vector.sub (curV, pt - curDeg)))
                            end)
                      in
                        combine (rest, curDeg + d, nextPerms)
                      end
          in
            combine (subs, 0, Vector.tabulate (k, fn _ => Perm.identity 0))
          end

        fun tryReduced () : {group : perm_group, iso : (elt, Perm.t) MathMap.iso} option =
          if IntInf.<= (ord, IntInf.fromInt 64) then NONE
          else
            let
              (* Greedily pick maximal subgroups (smallest index first) until cores intersect to 1 *)
              val maxs = ListSort.sort (fn (a, b) => IntInf.compare (#order b, #order a)) (maximalSubgroups bdg g)
              fun pick ([], curCore, chosen) =
                    if #order curCore = oneI then SOME (List.rev chosen) else NONE
                | pick ({subgroup = m, ...} :: rest, curCore, chosen) =
                    let
                      val cm = core bdg (g, m)
                      val nextCore = intersection bdg (curCore, cm)
                    in
                      if equal (nextCore, curCore) then pick (rest, curCore, chosen)
                      else if #order nextCore = oneI then SOME (List.rev (m :: chosen))
                      else pick (rest, nextCore, m :: chosen)
                    end
            in
              case pick (maxs, g, []) of
                NONE => NONE
              | SOME subs =>
                  let
                    val sumIdx = List.foldl (fn (h, a) => IntInf.+ (a, index (g, h))) zeroI subs
                  in
                    if IntInf.>= (sumIdx, ord) then NONE
                    else
                      case buildCosetRep subs of
                        SOME (deg, imgs) => SOME (buildFromGenImages (deg, imgs))
                      | NONE => NONE
                  end
            end
      in
        case tryReduced () of
          SOME res => res
        | NONE =>
            (* Faithful regular representation on |G| points *)
            let
              val elts = elements bdg g
              val m = List.length elts
              val eltVec = Vector.fromList elts
              val idxMap =
                let
                  fun go (i, mp) =
                    if i >= m then mp
                    else go (i + 1, OrdMap.insert compareIntVec (mp, Vector.sub (eltVec, i), i + 1))
                in
                  go (0, OrdMap.Empty)
                end
              fun idxOf x =
                case OrdMap.find compareIntVec (idxMap, x) of
                  SOME i => i
                | NONE => E.raiseError (E.Domain, "PcGroup.toPermGroup", "element lookup failed")
              val imgs =
                Vector.tabulate (k, fn giIdx =>
                  let
                    val gi = #elt (Vector.sub (cgs, giIdx))
                  in
                    Perm.fromImages (Vector.tabulate (m, fn i => idxOf (PcCollector.mul defBdg (col, Vector.sub (eltVec, i), gi))))
                  end)
            in
              buildFromGenImages (m, imgs)
            end
      end

  (* ---- Eick-Leedham-Green-O'Brien Isomorphism Testing (`isIsomorphic`) ---- *)

  (* Build a minimal-ish generating set [a_0, ..., a_{d-1}] of g together with words expressing
     every PC generator of g in terms of a_0, ..., a_{d-1} (used by isomorphism & p-group auts). *)
  fun findSmallGeneratingSet (g : t) : elt list =
    let
      val gens0 =
        case isPGroup g of
          SOME (p, _) =>
            let
              val pcs = pCentralSeries (g, p)
              val p2 = case pcs of _ :: x :: _ => x | _ => trivialSubgroup g
              val {quot = q, hom = qHom} = quotient (g, p2)
            in
              List.map (fn y =>
                case MathMap.preimageHom (qHom, y) of
                  SOME x => x
                | NONE => E.raiseError (E.Domain, "PcGroup.findSmallGeneratingSet", "preimage failed")) (pcGens q)
            end
        | NONE =>
            (* Greedily drop redundant PC generators from top to bottom *)
            let
              val all = pcGens g
              fun shrink ([], kept) = List.rev kept
                | shrink (x :: rest, kept) =
                    if #order (subgroup (g, kept @ rest)) = #order g then shrink (rest, kept)
                    else shrink (rest, x :: kept)
            in
              shrink (all, [])
            end
    in
      gens0
    end

  (* Given generators [a_0, ..., a_{m-1}] of G, express every PC generator of G as a positive
     generator word in {0..m-1} via BFS / subgroup closure in G (for small/medium G) or
     via exact PC-power/commutator SLP definitions for p-groups! *)
  datatype slp_step =
      SlpGen of int
    | SlpMul of int * int
    | SlpInv of int
    | SlpPow of int * int
    | SlpComm of int * int

  fun evalSlp (col : PcCollector.t, gens : elt vector, steps : slp_step vector) : elt vector =
    let
      val m = Vector.length steps
      val arr = Array.array (m, PcCollector.identity col)
      fun go i =
        if i >= m then ()
        else
          let
            val v =
              case Vector.sub (steps, i) of
                SlpGen gIdx => Vector.sub (gens, gIdx)
              | SlpMul (a, b) => PcCollector.mul defBdg (col, Array.sub (arr, a), Array.sub (arr, b))
              | SlpInv a => PcCollector.inv defBdg (col, Array.sub (arr, a))
              | SlpPow (a, e) => PcCollector.pow defBdg (col, Array.sub (arr, a), IntInf.fromInt e)
              | SlpComm (a, b) => PcCollector.commutator defBdg (col, Array.sub (arr, a), Array.sub (arr, b))
          in
            Array.update (arr, i, v);
            go (i + 1)
          end
      val () = go 0
    in
      Vector.tabulate (m, fn i => Array.sub (arr, i))
    end

  (* Express every PC generator of g as an SLP over gensVec (exact closure tracking!). *)
  fun expressPcGensAsSlp (g : t, gensVec : elt vector) : {steps : slp_step vector, pcIndices : int vector} =
    let
      val col = #ambient g
      val n = PcCollector.numGens col
      val ro = PcCollector.relOrders col
      val d = Vector.length gensVec
      (* Track CGS table where each entry ALSO carries its SLP node index! *)
      val table : (int * elt * int) option array = Array.array (n, NONE)
      val initSteps = List.tabulate (d, fn i => SlpGen i)

      fun addNode (st : slp_step, sList : slp_step list, nextId : int) =
        (nextId, st :: sList, nextId + 1)

      fun pushComms (i : int, h : elt, hId : int, q : (elt * int) list, sList, nextId) =
        let
          fun go (j, qq, ss, nid) =
            if j >= n then (qq, ss, nid)
            else if j = i then go (j + 1, qq, ss, nid)
            else
              case Array.sub (table, j) of
                NONE => go (j + 1, qq, ss, nid)
              | SOME (_, hj, hjId) =>
                  let
                    val c = PcCollector.commutator defBdg (col, h, hj)
                  in
                    if isIdVec c then go (j + 1, qq, ss, nid)
                    else
                      let
                        val (cid, ss', nid') = addNode (SlpComm (hId, hjId), ss, nid)
                      in
                        go (j + 1, (c, cid) :: qq, ss', nid')
                      end
                  end
        in
          go (0, q, sList, nextId)
        end

      fun loop ([], sList, nextId) = (sList, nextId)
        | loop ((x, xId) :: rest, sList, nextId) =
            if isIdVec x then loop (rest, sList, nextId)
            else
              let
                val i = PcCollector.depth x
                val e = Vector.sub (x, i)
                val mi = Vector.sub (ro, i)
              in
                case Array.sub (table, i) of
                  NONE =>
                    let
                      val (g0, u0, _) = gcdExtInt (e, mi)
                      val u = modPos (u0, mi)
                      val (h, hId, s1, n1) =
                        if u = 1 then (x, xId, sList, nextId)
                        else
                          let
                            val (hid, s', n') = addNode (SlpPow (xId, u), sList, nextId)
                          in
                            (PcCollector.pow defBdg (col, x, IntInf.fromInt u), hid, s', n')
                          end
                      val () = Array.update (table, i, SOME (g0, h, hId))
                      val powH = PcCollector.pow defBdg (col, h, IntInf.fromInt (mi div g0))
                      val (q1, s2, n2) =
                        if isIdVec powH then (rest, s1, n1)
                        else
                          let val (pid, s', n') = addNode (SlpPow (hId, mi div g0), s1, n1)
                          in ((powH, pid) :: rest, s', n') end
                      val hq = PcCollector.pow defBdg (col, h, IntInf.fromInt (e div g0))
                      val remX = PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq), x)
                      val (q2, s3, n3) =
                        if isIdVec remX then (q1, s2, n2)
                        else
                          let
                            val (id1, sa, na) = addNode (SlpPow (hId, e div g0), s2, n2)
                            val (id2, sb, nb) = addNode (SlpInv id1, sa, na)
                            val (id3, sc, nc) = addNode (SlpMul (id2, xId), sb, nb)
                          in
                            ((remX, id3) :: q1, sc, nc)
                          end
                      val (q3, s4, n4) = pushComms (i, h, hId, q2, s3, n3)
                    in
                      loop (q3, s4, n4)
                    end
                | SOME (di, hi, hiId) =>
                    if e mod di = 0 then
                      let
                        val q = e div di
                        val hq = PcCollector.pow defBdg (col, hi, IntInf.fromInt q)
                        val x' = PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq), x)
                      in
                        if isIdVec x' then loop (rest, sList, nextId)
                        else
                          let
                            val (id1, sa, na) = addNode (SlpPow (hiId, q), sList, nextId)
                            val (id2, sb, nb) = addNode (SlpInv id1, sa, na)
                            val (id3, sc, nc) = addNode (SlpMul (id2, xId), sb, nb)
                          in
                            loop ((x', id3) :: rest, sc, nc)
                          end
                      end
                    else
                      let
                        val (g0, u0, v0) = gcdExtInt (di, e)
                        val u = modPos (u0, mi)
                        val v = modPos (v0, mi)
                        val hu = PcCollector.pow defBdg (col, hi, IntInf.fromInt u)
                        val xv = PcCollector.pow defBdg (col, x, IntInf.fromInt v)
                        val hNew = PcCollector.mul defBdg (col, hu, xv)
                        val (idU, s1, n1) = addNode (SlpPow (hiId, u), sList, nextId)
                        val (idV, s2, n2) = addNode (SlpPow (xId, v), s1, n1)
                        val (hNewId, s3, n3) = addNode (SlpMul (idU, idV), s2, n2)
                        val () = Array.update (table, i, SOME (g0, hNew, hNewId))
                        val powH = PcCollector.pow defBdg (col, hNew, IntInf.fromInt (mi div g0))
                        val (q1, s4, n4) =
                          if isIdVec powH then (rest, s3, n3)
                          else
                            let val (pid, sa, na) = addNode (SlpPow (hNewId, mi div g0), s3, n3)
                            in ((powH, pid) :: rest, sa, na) end
                        val hq1 = PcCollector.pow defBdg (col, hNew, IntInf.fromInt (di div g0))
                        val remOld = PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq1), hi)
                        val (q2, s5, n5) =
                          if isIdVec remOld then (q1, s4, n4)
                          else
                            let
                              val (i1, sa, na) = addNode (SlpPow (hNewId, di div g0), s4, n4)
                              val (i2, sb, nb) = addNode (SlpInv i1, sa, na)
                              val (i3, sc, nc) = addNode (SlpMul (i2, hiId), sb, nb)
                            in
                              ((remOld, i3) :: q1, sc, nc)
                            end
                        val hq2 = PcCollector.pow defBdg (col, hNew, IntInf.fromInt (e div g0))
                        val remX = PcCollector.mul defBdg (col, PcCollector.inv defBdg (col, hq2), x)
                        val (q3, s6, n6) =
                          if isIdVec remX then (q2, s5, n5)
                          else
                            let
                              val (i1, sa, na) = addNode (SlpPow (hNewId, e div g0), s5, n5)
                              val (i2, sb, nb) = addNode (SlpInv i1, sa, na)
                              val (i3, sc, nc) = addNode (SlpMul (i2, xId), sb, nb)
                            in
                              ((remX, i3) :: q2, sc, nc)
                            end
                        val (q4, s7, n7) = pushComms (i, hNew, hNewId, q3, s6, n6)
                      in
                        loop (q4, s7, n7)
                      end
              end

      val initQueue = List.tabulate (d, fn i => (Vector.sub (gensVec, i), i))
      val (sAfterClose, nAfterClose) = loop (initQueue, List.rev initSteps, d)

      (* Now echelonize table while tracking SLP ids to match g's canonical CGS exactly! *)
      fun ech (i, sList, nextId) =
        if i < 0 then (sList, nextId)
        else
          case Array.sub (table, i) of
            NONE => ech (i - 1, sList, nextId)
          | SOME (di, hi0, id0) =>
              let
                fun red (j, cur, curId, ss, nid) =
                  if j >= n then (cur, curId, ss, nid)
                  else
                    case Array.sub (table, j) of
                      NONE => red (j + 1, cur, curId, ss, nid)
                    | SOME (dj, hj, hjId) =>
                        let
                          val ej = Vector.sub (cur, j)
                        in
                          if ej < dj then red (j + 1, cur, curId, ss, nid)
                          else
                            let
                              val q = ej div dj
                              val rj = Vector.sub (ro, j) div dj
                              val fac = rj - q
                              val hjP = PcCollector.pow defBdg (col, hj, IntInf.fromInt fac)
                              val cur' = PcCollector.mul defBdg (col, cur, hjP)
                              val (pId, s1, n1) = addNode (SlpPow (hjId, fac), ss, nid)
                              val (mId, s2, n2) = addNode (SlpMul (curId, pId), s1, n1)
                            in
                              red (j + 1, cur', mId, s2, n2)
                            end
                        end
                val (hiC, idC, ss', nid') = red (i + 1, hi0, id0, sList, nextId)
                val () = Array.update (table, i, SOME (di, hiC, idC))
              in
                ech (i - 1, ss', nid')
              end

      val (sFinalRev, _) = ech (n - 1, sAfterClose, nAfterClose)
      val pcIdList =
        let
          fun gather (i, acc) =
            if i < 0 then acc
            else
              case Array.sub (table, i) of
                NONE => gather (i - 1, acc)
              | SOME (_, _, idC) => gather (i - 1, idC :: acc)
        in
          gather (n - 1, [])
        end
    in
      {steps = Vector.fromList (List.rev sFinalRev), pcIndices = Vector.fromList pcIdList}
    end

  (* Fast validation that candidate images for PC generators of g1 define a homomorphism into g2 *)
  fun checkPcImagesHom (g1 : t, g2 : t, pcImgs : elt vector) : bool =
    let
      val k = numPcGens g1
      val subCol1 = #subCol g1
      val key1 = extractAmbientKey subCol1
      val ro1 = #relOrders key1
      val col2 = #ambient g2
      val id2 = identity g2
      fun evalW w =
        List.foldl (fn ((idx, e), acc) =>
          if e = 0 then acc
          else PcCollector.mul defBdg (col2, acc, PcCollector.pow defBdg (col2, Vector.sub (pcImgs, idx), IntInf.fromInt e)))
          id2 w
      fun checkPows i =
        if i >= k then true
        else
          let
            val lhs = PcCollector.pow defBdg (col2, Vector.sub (pcImgs, i), IntInf.fromInt (Vector.sub (ro1, i)))
            val rhs = evalW (expVecToWord (Vector.sub (#powers key1, i)))
          in
            lhs = rhs andalso checkPows (i + 1)
          end
      fun checkConjs (i, j) =
        if i >= k - 1 then true
        else if j >= k then checkConjs (i + 1, i + 2)
        else
          let
            val gi = Vector.sub (pcImgs, i)
            val gj = Vector.sub (pcImgs, j)
            val lhs = PcCollector.conjugate defBdg (col2, gj, gi)
            val rhs = evalW (expVecToWord (Vector.sub (Vector.sub (#conjs key1, j), i)))
          in
            lhs = rhs andalso checkConjs (i, j + 1)
          end
    in
      checkPows 0 andalso checkConjs (0, 1)
    end

  fun buildIsoFromPcImages (g1 : t, g2 : t, pcImgs : elt vector) : (elt, elt) MathMap.iso =
    let
      val col1 = #ambient g1
      val col2 = #ambient g2
      val cgs1 = #cgs g1
      val k1 = Vector.length cgs1
      val id2 = identity g2
      fun fwdFn (x : elt) : elt =
        case siftWithExps (col1, cgs1, x) of
          NONE => E.raiseError (E.Domain, "PcGroup.isIsomorphic.fwd", "element not in domain group")
        | SOME exps =>
            let
              fun go (i, acc) =
                if i >= k1 then acc
                else
                  let
                    val e = Vector.sub (exps, i)
                  in
                    if e = 0 then go (i + 1, acc)
                    else go (i + 1, PcCollector.mul defBdg (col2, acc, PcCollector.pow defBdg (col2, Vector.sub (pcImgs, i), IntInf.fromInt e)))
                  end
            in
              go (0, id2)
            end
      (* Express PC generators of g2 in terms of pcImgs using SLP tracker, then evaluate on pcGens g1! *)
      val {steps = invSteps, pcIndices = invPcIdx} = expressPcGensAsSlp (g2, pcImgs)
      val g1PcVec = Vector.fromList (pcGens g1)
      val evalInv = evalSlp (col1, g1PcVec, invSteps)
      val bwdImgs = Vector.map (fn idx => Vector.sub (evalInv, idx)) invPcIdx
      val cgs2 = #cgs g2
      val k2 = Vector.length cgs2
      val id1 = identity g1
      fun bwdFn (y : elt) : elt =
        case siftWithExps (col2, cgs2, y) of
          NONE => E.raiseError (E.Domain, "PcGroup.isIsomorphic.bwd", "element not in codomain group")
        | SOME exps =>
            let
              fun go (i, acc) =
                if i >= k2 then acc
                else
                  let
                    val e = Vector.sub (exps, i)
                  in
                    if e = 0 then go (i + 1, acc)
                    else go (i + 1, PcCollector.mul defBdg (col1, acc, PcCollector.pow defBdg (col1, Vector.sub (bwdImgs, i), IntInf.fromInt e)))
                  end
            in
              go (0, id1)
            end
      val fwd = MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = "PcGroup", codomainName = "PcGroup",
          apply = fwdFn,
          preimageOpt = SOME (fn y => if member (g2, y) then SOME (bwdFn y) else NONE)
        },
        isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [], imageGensOpt = SOME (Vector.foldr op:: [] pcImgs)
      }
      val bwd = MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = "PcGroup", codomainName = "PcGroup",
          apply = bwdFn,
          preimageOpt = SOME (fn x => if member (g1, x) then SOME (fwdFn x) else NONE)
        },
        isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
        kernelGensOpt = SOME [], imageGensOpt = SOME (Vector.foldr op:: [] bwdImgs)
      }
    in
      MathMap.makeIso (fwd, bwd)
    end

  (* Helper: search for isomorphism (or ALL automorphisms when `collectAll = true`) from g1 to g2
     using structural fingerprints, Frattini/generator reduction, and pruned backtracking. *)
  fun searchIsomorphisms
      (bdg : budget, g1 : t, g2 : t, collectAll : bool) : elt vector list =
    let
      val maxNodes = #maxBacktrackNodes bdg
      val col1 = #ambient g1
      val col2 = #ambient g2

      (* Compute conjugacy classes of g1 and g2 for fine element fingerprints *)
      val cc1 = conjugacyClasses bdg g1
      val cc2 = conjugacyClasses bdg g2
      fun ccFingerprint (ccs : conj_class list) : (IntInf.int * IntInf.int) list =
        ListSort.sort compareIntInfPair (List.map (fn c => (#order c, #length c)) ccs)
    in
      if ccFingerprint cc1 <> ccFingerprint cc2 then []
      else
        let
          (* Small generating set of g1 *)
          val smallGens1 = findSmallGeneratingSet g1
          val d = List.length smallGens1
          val genVec1 = Vector.fromList smallGens1
          val {steps = slp1, pcIndices = pcIdx1} = expressPcGensAsSlp (g1, genVec1)

          (* Element signature: (order, |C(x)|, inDerived, inCenter) *)
          val der1 = derivedSubgroup g1
          val der2 = derivedSubgroup g2
          val z1 = center bdg g1
          val z2 = center bdg g2
          fun elemSig (g : t, der : t, z : t, x : elt) : IntInf.int * IntInf.int * bool * bool =
            (elemOrder (g, x), #order (centralizerElem bdg (g, x)), member (der, x), member (z, x))

          val sigs1 = Vector.tabulate (d, fn i => elemSig (g1, der1, z1, Vector.sub (genVec1, i)))

          (* For each conjugacy class of g2, compute full orbit elements lazily or by signature bucket *)
          val cc2WithSig =
            List.map (fn c =>
              let
                val r = #rep c
                val s = (elemOrder (g2, r), #order (#centralizer c), member (der2, r), member (z2, r))
              in
                (c, s)
              end) cc2

          (* Build full element bucket for each signature needed in sigs1 *)
          fun classElements (c : conj_class) : elt list =
            let
              val g2Gens = pcGens g2
              val r0 = #rep c
              fun bfs ([], vis) = List.map #1 (OrdMap.toList vis)
                | bfs (u :: queue, vis) =
                    let
                      val (q', vis') =
                        List.foldl (fn (x, (qq, vv)) =>
                          let
                            val v = PcCollector.conjugate defBdg (col2, u, x)
                          in
                            case OrdMap.find compareIntVec (vv, v) of
                              SOME _ => (qq, vv)
                            | NONE => (v :: qq, OrdMap.insert compareIntVec (vv, v, ()))
                          end) (queue, vis) g2Gens
                    in
                      bfs (q', vis')
                    end
            in
              bfs ([r0], OrdMap.insert compareIntVec (OrdMap.Empty, r0, ()))
            end

          (* When searching for a SINGLE isomorphism (collectAll = false), the first generator
             can be restricted to conjugacy class representatives (breaking inner-aut symmetry)! *)
          val candsByGen : elt list vector =
            Vector.tabulate (d, fn i =>
              let
                val targetSig = Vector.sub (sigs1, i)
                val matchingClasses = List.map #1 (List.filter (fn (_, s) => s = targetSig) cc2WithSig)
              in
                if i = 0 andalso not collectAll then
                  List.map #rep matchingClasses
                else
                  List.concat (List.map classElements matchingClasses)
              end)

          (* Pairwise order invariants for pruning *)
          val pairMulOrd =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (i, fn j =>
                elemOrder (g1, PcCollector.mul defBdg (col1, Vector.sub (genVec1, j), Vector.sub (genVec1, i)))))
          val pairCommOrd =
            Vector.tabulate (d, fn i =>
              Vector.tabulate (i, fn j =>
                elemOrder (g1, PcCollector.commutator defBdg (col1, Vector.sub (genVec1, j), Vector.sub (genVec1, i)))))
          val prefixOrds =
            Vector.tabulate (d, fn i =>
              #order (subgroup (g1, List.tabulate (i + 1, fn j => Vector.sub (genVec1, j)))))

          (* For p-groups, also prune by linear independence modulo Phi(G_2)! *)
          val pQuotOpt =
            case isPGroup g2 of
              SOME (p, _) =>
                let
                  val pcs2 = pCentralSeries (g2, p)
                  val phi2 = case pcs2 of _ :: x :: _ => x | _ => trivialSubgroup g2
                  val {quot = q2, hom = q2Hom} = quotient (g2, phi2)
                in
                  SOME (IntInf.toInt p, numPcGens q2, q2Hom)
                end
            | NONE => NONE

          fun checkFrattiniIndep (chosenRev : elt list) : bool =
            case pQuotOpt of
              NONE => true
            | SOME (pInt, rk, q2Hom) =>
                let
                  val rows = List.map (fn x => MathMap.applyHom (q2Hom, x)) chosenRev
                  val {rank = r, ...} = FpLA.rref (pInt, rk, rows)
                in
                  r = List.length chosenRev
                end

          fun checkPrefix (i : int, cand : elt, chosenArr : elt list) : bool =
            let
              (* chosenArr is in forward order [b_0, ..., b_{i-1}] *)
              fun checkPairs ([], _) = true
                | checkPairs (bj :: rest, j) =
                    elemOrder (g2, PcCollector.mul defBdg (col2, bj, cand)) = Vector.sub (Vector.sub (pairMulOrd, i), j)
                    andalso
                    elemOrder (g2, PcCollector.commutator defBdg (col2, bj, cand)) = Vector.sub (Vector.sub (pairCommOrd, i), j)
                    andalso
                    checkPairs (rest, j + 1)
            in
              checkPairs (chosenArr, 0)
              andalso checkFrattiniIndep (cand :: chosenArr)
              andalso #order (subgroup (g2, chosenArr @ [cand])) = Vector.sub (prefixOrds, i)
            end

          fun bt (i : int, chosenFwd : elt list, nodes : int, found : elt vector list)
              : int * elt vector list =
            if nodes > maxNodes then
              E.raiseError (E.Budget, "PcGroup.isIsomorphic", "backtrack search exceeded maxBacktrackNodes")
            else if (not collectAll) andalso not (List.null found) then
              (nodes, found)
            else if i >= d then
              let
                val bVec = Vector.fromList chosenFwd
                val evalV = evalSlp (col2, bVec, slp1)
                val pcImgs = Vector.map (fn idx => Vector.sub (evalV, idx)) pcIdx1
              in
                if checkPcImagesHom (g1, g2, pcImgs) then
                  (nodes + 1, pcImgs :: found)
                else
                  (nodes + 1, found)
              end
            else
              let
                val cands = Vector.sub (candsByGen, i)
                fun tryList ([], nCur, fCur) = (nCur, fCur)
                  | tryList (c :: rest, nCur, fCur) =
                      if (not collectAll) andalso not (List.null fCur) then (nCur, fCur)
                      else if checkPrefix (i, c, chosenFwd) then
                        let
                          val (n', f') = bt (i + 1, chosenFwd @ [c], nCur + 1, fCur)
                        in
                          tryList (rest, n', f')
                        end
                      else
                        tryList (rest, nCur + 1, fCur)
              in
                tryList (cands, nodes, found)
              end

          val (_, sols) = bt (0, [], 0, [])
        in
          sols
        end
    end

  fun isIsomorphic (bdg : budget) (g1 : t, g2 : t) : (elt, elt) MathMap.iso option =
    if #order g1 <> #order g2 then NONE
    else if #order g1 = oneI then
      let
        val id1 = identity g1
        val id2 = identity g2
        val fwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PcGroup", codomainName = "PcGroup",
            apply = fn x => (checkMember ("PcGroup.isIsomorphic", g1, x); id2),
            preimageOpt = SOME (fn y => if member (g2, y) then SOME id1 else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME []
        }
        val bwd = MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "PcGroup", codomainName = "PcGroup",
            apply = fn y => (checkMember ("PcGroup.isIsomorphic", g2, y); id1),
            preimageOpt = SOME (fn x => if member (g1, x) then SOME id2 else NONE)
          },
          isInjectiveOpt = SOME true, isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [], imageGensOpt = SOME []
        }
      in
        SOME (MathMap.makeIso (fwd, bwd))
      end
    else if isAbelian g1 <> isAbelian g2 then NONE
    else if isAbelian g1 then
      let
        val {quot = a1, hom = h1} = abelianQuotient g1
        val {quot = a2, hom = h2} = abelianQuotient g2
      in
        case GroupOps.abelianIsIsomorphic (a1, a2) of
          NONE => NONE
        | SOME abIso =>
            let
              val pcImgs =
                Vector.fromList
                  (List.map (fn x =>
                    let
                      val yAb = MathMap.applyHom (#forward abIso, MathMap.applyHom (h1, x))
                    in
                      case MathMap.preimageHom (h2, yAb) of
                        SOME y => y
                      | NONE => E.raiseError (E.Domain, "PcGroup.isIsomorphic", "abelian preimage failed")
                    end) (pcGens g1))
            in
              SOME (buildIsoFromPcImages (g1, g2, pcImgs))
            end
      end
    else
      (* Structural fast invariants *)
      let
        val ab1 = AbelianGroup.invariants (#quot (abelianQuotient g1))
        val ab2 = AbelianGroup.invariants (#quot (abelianQuotient g2))
        val ds1 = List.map #order (derivedSeries g1)
        val ds2 = List.map #order (derivedSeries g2)
        val lcs1 = List.map #order (lowerCentralSeries g1)
        val lcs2 = List.map #order (lowerCentralSeries g2)
      in
        if ab1 <> ab2 orelse ds1 <> ds2 orelse lcs1 <> lcs2 then NONE
        else if isNilpotent g1 andalso not (Option.isSome (isPGroup g1)) then
          (* Decompose non-p-group nilpotent group into direct product of Sylow p-subgroups! *)
          let
            val sb1 = sylowBasis bdg g1
            val sb2 = sylowBasis bdg g2
            fun matchSylows ([], [], acc) = SOME (List.rev acc)
              | matchSylows ((p1, s1) :: r1, (p2, s2) :: r2, acc) =
                  if p1 <> p2 then NONE
                  else
                    (case isIsomorphic bdg (s1, s2) of
                       NONE => NONE
                     | SOME iso => matchSylows (r1, r2, (s1, iso) :: acc))
              | matchSylows _ = NONE
          in
            case matchSylows (sb1, sb2, []) of
              NONE => NONE
            | SOME sylowIsos =>
                (* Map every PC generator of g1 by decomposing along the Sylow direct product *)
                let
                  val allS1Gens = Vector.fromList (List.concat (List.map (fn (s1, _) => pcGens s1) sylowIsos))
                  val allS2Imgs = Vector.fromList (List.concat (List.map (fn (s1, iso) =>
                    List.map (fn x => MathMap.applyHom (#forward iso, x)) (pcGens s1)) sylowIsos))
                  val {steps, pcIndices} = expressPcGensAsSlp (g1, allS1Gens)
                  val eval2 = evalSlp (#ambient g2, allS2Imgs, steps)
                  val pcImgs = Vector.map (fn idx => Vector.sub (eval2, idx)) pcIndices
                in
                  SOME (buildIsoFromPcImages (g1, g2, pcImgs))
                end
          end
        else
          let
            val z1 = center bdg g1
            val z2 = center bdg g2
          in
            if #order z1 <> #order z2 then NONE
            else
              let
                val pcsMatch =
                  case isPGroup g1 of
                    SOME (p, _) =>
                      List.map #order (pCentralSeries (g1, p)) = List.map #order (pCentralSeries (g2, p))
                  | NONE => true
              in
                if not pcsMatch then NONE
                else
                  case searchIsomorphisms (bdg, g1, g2, false) of
                    [] => NONE
                  | pcImgs :: _ => SOME (buildIsoFromPcImages (g1, g2, pcImgs))
              end
          end
      end

  (* ---- Newman-O'Brien p-Group Generation (`pGroupDescendants`) ---- *)

  datatype pgen_def =
      DefFree
    | DefPow of int            (* a_k = a_i^p *)
    | DefComm of int * int     (* a_k = [a_j, a_i] with i < d, j < k *)

  (* Build weighted p-central-series PC presentation of p-group G with exact zero-tail definitions. *)
  fun buildWeightedPPres (g : t, pInf : IntInf.int) =
    let
      val p = IntInf.toInt pInf
      val pcs = pCentralSeries (g, pInf)
      val c = List.length pcs - 1
      val col = #ambient g

      (* Layer 1: basis of G / P_2 *)
      val p2 = List.nth (pcs, 1)
      val {quot = q1, hom = q1Hom} = quotient (g, p2)
      val d = numPcGens q1
      val layer1Gens =
        List.map (fn y =>
          case MathMap.preimageHom (q1Hom, y) of
            SOME x => x
          | NONE => E.raiseError (E.Domain, "PcGroup.pGroupDescendants", "preimage failed")) (pcGens q1)
      val layer1Items = List.map (fn x => (x, 1, DefFree)) layer1Gens

      (* Build layers w = 2 .. c from layer w-1 via exact powers a_i^p and commutators [a_j, a_i] *)
      fun buildLayer (w : int, prevAllRev : (elt * int * pgen_def) list) : (elt * int * pgen_def) list =
        if w > c then List.rev prevAllRev
        else
          let
            val prevVec = Vector.fromList (List.rev prevAllRev)
            val prevLen = Vector.length prevVec
            val pw = List.nth (pcs, w - 1)
            val pw1 = List.nth (pcs, w)
            val {quot = qw, hom = qwHom} = quotient (pw, pw1)
            val targetDim = numPcGens qw

            (* Candidate definitions from weight w-1 generators *)
            val powCands =
              let
                fun go (i, acc) =
                  if i >= prevLen then List.rev acc
                  else
                    let
                      val (ai, wi, _) = Vector.sub (prevVec, i)
                    in
                      if wi = w - 1 then
                        go (i + 1, (PcCollector.pow defBdg (col, ai, pInf), DefPow i) :: acc)
                      else go (i + 1, acc)
                    end
              in
                go (0, [])
              end
            val commCands =
              let
                fun go (j, i, acc) =
                  if j >= prevLen then List.rev acc
                  else if i >= d orelse i >= j then go (j + 1, 0, acc)
                  else
                    let
                      val (aj, wj, _) = Vector.sub (prevVec, j)
                      val (ai, _, _) = Vector.sub (prevVec, i)
                    in
                      if wj = w - 1 then
                        go (j, i + 1, (PcCollector.commutator defBdg (col, aj, ai), DefComm (j, i)) :: acc)
                      else go (j + 1, 0, acc)
                    end
              in
                go (0, 0, [])
              end

            fun pickBasis ([], _, chosenRev) = chosenRev
              | pickBasis ((cand, defTag) :: rest, curSub, chosenRev) =
                  if List.length chosenRev >= targetDim then chosenRev
                  else if not (member (pw, cand)) then pickBasis (rest, curSub, chosenRev)
                  else
                    let
                      val img = MathMap.applyHom (qwHom, cand)
                    in
                      if member (curSub, img) then pickBasis (rest, curSub, chosenRev)
                      else
                        pickBasis (rest, subgroup (qw, img :: pcGens curSub), (cand, w, defTag) :: chosenRev)
                    end

            val chosenRev = pickBasis (powCands @ commCands, trivialSubgroup qw, [])
            val chosenFwd = List.rev chosenRev
          in
            buildLayer (w + 1, List.revAppend (chosenFwd, prevAllRev))
          end

      val allItems = buildLayer (2, List.rev layer1Items)
      val n = List.length allItems
      val weights = Vector.fromList (List.map #2 allItems)
      val defs = Vector.fromList (List.map #3 allItems)

      (* Build aligned PC group using the exact layer bases! *)
      val seriesForAlign =
        let
          fun go (w, acc) =
            if w > c then List.rev acc
            else
              let
                val hi = List.nth (pcs, w - 1)
                val lo = List.nth (pcs, w)
                val bs = List.map #1 (List.filter (fn (_, ww, _) => ww = w) allItems)
              in
                go (w + 1, (hi, lo, p, SOME bs) :: acc)
              end
        in
          go (1, [])
        end
      val aligned = alignToSeries (g, seriesForAlign)
    in
      {
        group = #group aligned,
        n = n,
        d = d,
        c = c,
        p = p,
        weights = weights,
        defs = defs
      }
    end

  (* Compute immediate descendants of a single p-group G via Newman-O'Brien p-group generation *)
  fun immediatePGroupDescendants (bdg : budget, g : t, pInf : IntInf.int, stepOpt : int option) : t list =
    let
      val wp = buildWeightedPPres (g, pInf)
      val gW = #group wp
      val n = #n wp
      val d = #d wp
      val c = #c wp
      val p = #p wp
      val wts = #weights wp
      val defs = #defs wp
      val key = extractAmbientKey (#ambient gW)
      val powersG = Vector.tabulate (n, fn i => expVecToWord (Vector.sub (#powers key, i)))
      val conjsG =
        Vector.tabulate (n, fn j =>
          Vector.tabulate (j, fn i => expVecToWord (Vector.sub (Vector.sub (#conjs key, j), i))))

      (* Assign fresh tail index 0..mRaw-1 to every non-defining power or conjugate relation! *)
      val powTailArr = Array.array (n, ~1)
      val conjTailArr = Array.tabulate (n, fn j => Array.array (j, ~1))
      val isDefPow = Array.array (n, false)
      val isDefConj = Array.tabulate (n, fn j => Array.array (j, false))
      val () =
        Vector.appi (fn (_, defTag) =>
          case defTag of
            DefFree => ()
          | DefPow i => Array.update (isDefPow, i, true)
          | DefComm (j, i) => Array.update (Array.sub (isDefConj, j), i, true)) defs

      val mRaw =
        let
          fun assignPows (i, nxt) =
            if i >= n then nxt
            else if Array.sub (isDefPow, i) then assignPows (i + 1, nxt)
            else (Array.update (powTailArr, i, nxt); assignPows (i + 1, nxt + 1))
          val afterPows = assignPows (0, 0)
          fun assignConjs (j, i, nxt) =
            if j >= n then nxt
            else if i >= j then assignConjs (j + 1, 0, nxt)
            else if Array.sub (Array.sub (isDefConj, j), i) then assignConjs (j, i + 1, nxt)
            else (Array.update (Array.sub (conjTailArr, j), i, nxt); assignConjs (j, i + 1, nxt + 1))
        in
          assignConjs (1, 0, afterPows)
        end

      val powTail = Vector.tabulate (n, fn i => Array.sub (powTailArr, i))
      val conjTail = Vector.tabulate (n, fn j => Vector.tabulate (j, fn i => Array.sub (Array.sub (conjTailArr, j), i)))

      (* CFTL collector in the raw p-covering group G^*_{raw} (central F_p^{mRaw} tail vector!).
         Collecting a positive syllable word returns (gExpVec, tailVec in F_p^{mRaw}). *)
      fun collectCover (initEv : int vector option, initTail : FpLA.vec option, initStk : ((int * int) list * int) list)
          : elt * FpLA.vec =
        let
          val ev =
            case initEv of
              NONE => Array.array (n, 0)
            | SOME v => Array.tabulate (n, fn i => Vector.sub (v, i))
          val tv =
            case initTail of
              NONE => Array.array (mRaw, 0)
            | SOME v => Array.tabulate (mRaw, fn i => Vector.sub (v, i))
          fun bumpTail (tIdx : int, mult : int) =
            if tIdx < 0 orelse mult = 0 then ()
            else Array.update (tv, tIdx, modPos (Array.sub (tv, tIdx) + mult, p))

          fun allZeroAfter g0 =
            let fun go j = if j >= n then true else Array.sub (ev, j) = 0 andalso go (j + 1)
            in go (g0 + 1) end

          fun pushTail (g0 : int, stk) =
            let
              fun go (j, acc) =
                if j <= g0 then acc
                else
                  let
                    val ej = Array.sub (ev, j)
                  in
                    if ej = 0 then go (j - 1, acc)
                    else
                      let
                        val () = Array.update (ev, j, 0)
                        val wjg = Vector.sub (Vector.sub (conjsG, j), g0)
                        val tIdx = Vector.sub (Vector.sub (conjTail, j), g0)
                        val () = bumpTail (tIdx, ej)
                      in
                        if List.null wjg then go (j - 1, acc)
                        else go (j - 1, (wjg, ej) :: acc)
                      end
                  end
            in
              go (n - 1, stk)
            end

          fun loop ([]) =
                (Vector.tabulate (n, fn i => Array.sub (ev, i)),
                 Vector.tabulate (mRaw, fn i => Array.sub (tv, i)))
            | loop (([], _) :: rest) = loop rest
            | loop ((_, 0) :: rest) = loop rest
            | loop ((w, rep) :: rest) =
                if rep > 1 then loop ((w, 1) :: (w, rep - 1) :: rest)
                else
                  case w of
                    [] => loop rest
                  | (g0, e) :: wRest =>
                      if e <= 0 then loop ((wRest, 1) :: rest)
                      else
                        let
                          val nextStk = if List.null wRest then rest else (wRest, 1) :: rest
                          val cur = Array.sub (ev, g0)
                        in
                          if allZeroAfter g0 then
                            let
                              val tot = cur + e
                            in
                              if tot < p then
                                (Array.update (ev, g0, tot); loop nextStk)
                              else
                                let
                                  val q = tot div p
                                  val r = tot mod p
                                  val () = Array.update (ev, g0, r)
                                  val () = bumpTail (Vector.sub (powTail, g0), q)
                                  val pw = Vector.sub (powersG, g0)
                                  val stk' = if List.null pw then nextStk else (pw, q) :: nextStk
                                in
                                  loop stk'
                                end
                            end
                          else
                            let
                              val stk1 = if e > 1 then ([(g0, e - 1)], 1) :: nextStk else nextStk
                              val stk2 = pushTail (g0, stk1)
                              val nxt = cur + 1
                            in
                              if nxt < p then
                                (Array.update (ev, g0, nxt); loop stk2)
                              else
                                let
                                  val () = Array.update (ev, g0, 0)
                                  val () = bumpTail (Vector.sub (powTail, g0), 1)
                                  val pw = Vector.sub (powersG, g0)
                                  val stk3 = if List.null pw then stk2 else (pw, 1) :: stk2
                                in
                                  loop stk3
                                end
                            end
                        end
        in
          loop initStk
        end

      fun mulCover ((e1, t1), (e2, t2)) =
        let
          val w2 = expVecToWord e2
          val (eRes, tRes) = collectCover (SOME e1, SOME t1, if List.null w2 then [] else [(w2, 1)])
        in
          (eRes, FpLA.vecAdd (p, tRes, t2))
        end

      fun genCover i = (Vector.tabulate (n, fn k => if k = i then 1 else 0), FpLA.zeroVec mRaw)
      fun genPowCover (i, e) = (Vector.tabulate (n, fn k => if k = i then e else 0), FpLA.zeroVec mRaw)
      fun powRhsCover i =
        let
          val (ev, tv) = collectCover (NONE, NONE, let val w = Vector.sub (powersG, i) in if List.null w then [] else [(w, 1)] end)
          val tIdx = Vector.sub (powTail, i)
        in
          if tIdx < 0 then (ev, tv)
          else (ev, Vector.tabulate (mRaw, fn k => if k = tIdx then modPos (Vector.sub (tv, k) + 1, p) else Vector.sub (tv, k)))
        end

      (* Collect all Newman-Vaughan-Lee consistency equations on the raw tail space F_p^{mRaw}! *)
      val consistencyRows : FpLA.vec list =
        let
          fun addEq ((_, tl), (_, tr), acc) =
            let
              val diff = FpLA.vecSub (p, tl, tr)
            in
              if isIdVec diff then acc else diff :: acc
            end
          fun checkTriples (i, j, k, acc) =
            if i >= n - 2 then acc
            else if j >= n - 1 then checkTriples (i + 1, i + 2, i + 3, acc)
            else if k >= n then checkTriples (i, j + 1, j + 2, acc)
            else
              let
                val gi = genCover i
                val gj = genCover j
                val gk = genCover k
                val lhs = mulCover (mulCover (gk, gj), gi)
                val rhs = mulCover (gk, mulCover (gj, gi))
              in
                checkTriples (i, j, k + 1, addEq (lhs, rhs, acc))
              end
          fun checkPairs (i, j, acc) =
            if i >= n - 1 then acc
            else if j >= n then checkPairs (i + 1, i + 2, acc)
            else
              let
                val gi = genCover i
                val gj = genCover j
                val ji = mulCover (gj, gi)
                val acc1 = addEq (mulCover (powRhsCover j, gi), mulCover (genPowCover (j, p - 1), ji), acc)
                val acc2 = addEq (mulCover (gj, powRhsCover i), mulCover (ji, genPowCover (i, p - 1)), acc1)
              in
                checkPairs (i, j + 1, acc2)
              end
          fun checkPows (i, acc) =
            if i >= n then acc
            else
              let
                val gi = genCover i
                val pi = powRhsCover i
              in
                checkPows (i + 1, addEq (mulCover (pi, gi), mulCover (gi, pi), acc))
              end
        in
          checkTriples (0, 1, 2, checkPairs (0, 1, checkPows (0, [])))
        end

      (* Multiplicator M(G) = F_p^{mRaw} / R, dimension q = mRaw - rank(R)! *)
      val {rref = rRref, pivots = rPivs, rank = rRank} = FpLA.rref (p, mRaw, consistencyRows)
      val q = mRaw - rRank
    in
      if q = 0 then []
      else
        let
          val isRPiv = Array.array (mRaw, false)
          val () = Vector.app (fn c0 => Array.update (isRPiv, c0, true)) rPivs
          val multFreeCols =
            Vector.fromList
              (let fun go (i, a) = if i >= mRaw then List.rev a else if Array.sub (isRPiv, i) then go (i + 1, a) else go (i + 1, i :: a) in go (0, []) end)

          fun toMult (rawV : FpLA.vec) : FpLA.vec =
            let
              val red = FpLA.reduceModRref (p, rRref, rPivs, rawV)
            in
              Vector.tabulate (q, fn j => Vector.sub (red, Vector.sub (multFreeCols, j)))
            end

          (* Compute Nucleus N(G) = P_{c+1}(Gstar) inside M(G) = F_p^q:
             spanned by a_k^p and [a_k, a_i] (i < d) for all a_k of weight c! *)
          fun coverInv (ev : elt, tv : FpLA.vec) : elt * FpLA.vec =
            let
              fun go (k0, curE, curT, accE, accT) =
                if k0 >= n then (accE, FpLA.vecSub (p, accT, curT))
                else
                  let
                    val ek = Vector.sub (curE, k0)
                  in
                    if ek = 0 then go (k0 + 1, curE, curT, accE, accT)
                    else
                      let
                        val dk = p - ek
                        val step = genPowCover (k0, dk)
                        val (ce', ct') = mulCover (step, (curE, curT))
                        val (ae', at') = mulCover (step, (accE, accT))
                      in
                        go (k0 + 1, ce', ct', ae', at')
                      end
                  end
            in
              go (0, ev, tv, Vector.tabulate (n, fn _ => 0), FpLA.zeroVec mRaw)
            end

          fun coverPow (x, k0) =
            let
              fun go (b, e, acc) =
                if e <= 0 then acc
                else
                  let val acc' = if e mod 2 = 1 then mulCover (acc, b) else acc
                  in go (mulCover (b, b), e div 2, acc') end
            in
              go (x, k0, (Vector.tabulate (n, fn _ => 0), FpLA.zeroVec mRaw))
            end

          fun coverComm (x, y) =
            mulCover (mulCover (coverInv x, coverInv y), mulCover (x, y))

          val nucRawVecs : FpLA.vec list =
            let
              fun go (k0, acc) =
                if k0 >= n then acc
                else if Vector.sub (wts, k0) <> c then go (k0 + 1, acc)
                else
                  let
                    val ak = genCover k0
                    val (_, tPow) = coverPow (ak, p)
                    val acc1 = toMult tPow :: acc
                    fun goI (i, a2) =
                      if i >= d then a2
                      else
                        let
                          val (_, tCom) = coverComm (ak, genCover i)
                        in
                          goI (i + 1, toMult tCom :: a2)
                        end
                  in
                    go (k0 + 1, goI (0, acc1))
                  end
            in
              go (0, [])
            end

          val {rref = nucRref, pivots = _, rank = nu} = FpLA.rref (p, q, nucRawVecs)
        in
          if nu = 0 then []
          else
            let
              (* Re-basis M(G) so the FIRST nu coordinates span N(G) and the last q - nu supplement N(G)! *)
              val idQ = FpLA.idMat q
              val nucRows = Vector.foldr op:: [] nucRref
              val suppRows = FpLA.complementBasis (p, q, nucRows, Vector.foldr op:: [] idQ)
              val basisMat = Vector.fromList (nucRows @ suppRows)   (* q x q invertible! *)
              val basisInv = FpLA.matInv (p, q, basisMat)
              fun toNucCoords (v : FpLA.vec) : FpLA.vec = FpLA.vecMulMat (p, v, basisInv)

              (* Build the consistent PC group G^* of order p^{n + q} in the (N(G) | supp) coordinates! *)
              val powMultVecs =
                Vector.tabulate (n, fn i =>
                  let
                    val tIdx = Vector.sub (powTail, i)
                  in
                    if tIdx < 0 then FpLA.zeroVec q
                    else toNucCoords (toMult (Vector.tabulate (mRaw, fn k0 => if k0 = tIdx then 1 else 0)))
                  end)
              val conjMultVecs =
                Vector.tabulate (n, fn j =>
                  Vector.tabulate (j, fn i =>
                    let
                      val tIdx = Vector.sub (Vector.sub (conjTail, j), i)
                    in
                      if tIdx < 0 then FpLA.zeroVec q
                      else toNucCoords (toMult (Vector.tabulate (mRaw, fn k0 => if k0 = tIdx then 1 else 0)))
                    end))

              (* Build quotient PC group G^* / U for an allowable subspace U (given as dual W : s x q RREF,
                 so G^* / U has s tail generators corresponding to the s rows of W:
                 mapping mult vector v in F_p^q to v * W^T in F_p^s!) *)
              fun buildQuotientFromDual (wMat : FpLA.mat) : t =
                let
                  val s = Vector.length wMat
                  val wT = FpLA.transpose (s, q, wMat)
                  val totalN = n + s
                  val ro = Vector.tabulate (totalN, fn _ => p)
                  fun tailToWord (mv : FpLA.vec) : (int * int) list =
                    let
                      val img = FpLA.vecMulMat (p, mv, wT)
                      fun go (j, a) =
                        if j < 0 then a
                        else
                          let val e = Vector.sub (img, j)
                          in if e = 0 then go (j - 1, a) else go (j - 1, (n + j, e) :: a) end
                    in
                      go (s - 1, [])
                    end
                  val powers =
                    Vector.tabulate (totalN, fn i =>
                      if i < n then Vector.sub (powersG, i) @ tailToWord (Vector.sub (powMultVecs, i))
                      else [])
                  fun mkConjs (j, i, a) =
                    if j >= n then List.rev a
                    else if i >= j then mkConjs (j + 1, 0, a)
                    else
                      let
                        val w = Vector.sub (Vector.sub (conjsG, j), i) @ tailToWord (Vector.sub (Vector.sub (conjMultVecs, j), i))
                      in
                        mkConjs (j, i + 1, (j, i, w) :: a)
                      end
                in
                  makeFull (PcCollector.init {relOrders = ro, powers = powers, conjugates = mkConjs (1, 0, [])})
                end

              (* Compute extended automorphism matrices M(alpha) on M(G) (in NucCoords!) *)
              fun autToMultMat (genImages : elt vector) : FpLA.mat =
                let
                  (* Lift the first d generator images into G^*_{raw} (zero tail) and apply definition tree! *)
                  val bArr = Array.array (n, (Vector.tabulate (n, fn _ => 0), FpLA.zeroVec mRaw))
                  val () =
                    let
                      fun fill i =
                        if i >= n then ()
                        else
                          let
                            val bi =
                              case Vector.sub (defs, i) of
                                DefFree => (Vector.sub (genImages, i), FpLA.zeroVec mRaw)
                              | DefPow k0 => coverPow (Array.sub (bArr, k0), p)
                              | DefComm (j0, i0) => coverComm (Array.sub (bArr, j0), Array.sub (bArr, i0))
                          in
                            Array.update (bArr, i, bi);
                            fill (i + 1)
                          end
                    in
                      fill 0
                    end
                  fun evalWordCover (w : (int * int) list) : elt * FpLA.vec =
                    List.foldl (fn ((idx, e), acc) =>
                      if e = 0 then acc
                      else mulCover (acc, coverPow (Array.sub (bArr, idx), e)))
                      (Vector.tabulate (n, fn _ => 0), FpLA.zeroVec mRaw) w

                  (* Image of each raw tail t_r in M(G) (in NucCoords) *)
                  val rawImgs = Array.array (mRaw, FpLA.zeroVec q)
                  val () =
                    let
                      fun doPows i =
                        if i >= n then ()
                        else
                          let
                            val tIdx = Vector.sub (powTail, i)
                          in
                            if tIdx >= 0 then
                              let
                                val lhs = coverPow (Array.sub (bArr, i), p)
                                val rhs = evalWordCover (Vector.sub (powersG, i))
                                val (_, diffT) = mulCover (lhs, coverInv rhs)
                              in
                                Array.update (rawImgs, tIdx, toNucCoords (toMult diffT))
                              end
                            else ();
                            doPows (i + 1)
                          end
                      fun doConjs (j, i) =
                        if j >= n then ()
                        else if i >= j then doConjs (j + 1, 0)
                        else
                          let
                            val tIdx = Vector.sub (Vector.sub (conjTail, j), i)
                          in
                            if tIdx >= 0 then
                              let
                                val bi = Array.sub (bArr, i)
                                val bj = Array.sub (bArr, j)
                                val lhs = mulCover (mulCover (coverInv bi, bj), bi)
                                val rhs = evalWordCover (Vector.sub (Vector.sub (conjsG, j), i))
                                val (_, diffT) = mulCover (lhs, coverInv rhs)
                              in
                                Array.update (rawImgs, tIdx, toNucCoords (toMult diffT))
                              end
                            else ();
                            doConjs (j, i + 1)
                          end
                    in
                      doPows 0;
                      doConjs (1, 0)
                    end

                  (* Matrix on basis of M(G): row j of basisMat expresses basis vector j in multFreeCols *)
                  val origMat =
                    Vector.tabulate (q, fn r =>
                      let
                        val brow = Vector.sub (basisMat, r)
                        val acc = Array.array (q, 0)
                        fun go k0 =
                          if k0 >= q then Vector.tabulate (q, fn c0 => Array.sub (acc, c0))
                          else
                            let
                              val coeff = Vector.sub (brow, k0)
                            in
                              if coeff = 0 then go (k0 + 1)
                              else
                                let
                                  val rawIdx = Vector.sub (multFreeCols, k0)
                                  val imgV = Array.sub (rawImgs, rawIdx)
                                  fun addC c0 =
                                    if c0 >= q then ()
                                    else (Array.update (acc, c0, modPos (Array.sub (acc, c0) + mulModInt (coeff, Vector.sub (imgV, c0), p), p)); addC (c0 + 1))
                                in
                                  addC 0;
                                  go (k0 + 1)
                                end
                            end
                      in
                        go 0
                      end)
                in
                  origMat
                end

              (* Generators of Aut(G) acting on M(G)!
                 - When c = 1 (elementary abelian C_p^d): exact standard generators of GL(d, F_p)!
                 - When c >= 2: collect all automorphisms of G via searchIsomorphisms (or GL + lifts)! *)
              val autMultMats : FpLA.mat list =
                if c = 1 then
                  let
                    fun primRootMod p0 =
                      if p0 = 2 then 1
                      else
                        let
                          val fs = List.map (fn q0 => (p0 - 1) div q0) (dedupSorted op= (trialFactorInt (p0 - 1)))
                          fun findG a =
                            if List.all (fn e => powModInt (a, e, p0) <> 1) fs then a
                            else findG (a + 1)
                        in
                          findG 2
                        end
                    val pr = primRootMod p
                    val glMats : FpLA.mat list =
                      if d = 1 then
                        if p = 2 then []
                        else [Vector.fromList [Vector.fromList [pr]]]
                      else
                        let
                          val scale0 =
                            Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then (if i = 0 then pr else 1) else 0))
                          val transv =
                            Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j orelse (i = 0 andalso j = 1) then 1 else 0))
                          val swap01 =
                            Vector.tabulate (d, fn i => Vector.tabulate (d, fn j =>
                              if i = 0 then (if j = 1 then 1 else 0)
                              else if i = 1 then (if j = 0 then 1 else 0)
                              else if i = j then 1 else 0))
                          val cycShift =
                            Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if j = (i + 1) mod d then 1 else 0))
                        in
                          if p = 2 then [transv, swap01, cycShift]
                          else [scale0, transv, swap01, cycShift]
                        end
                  in
                    List.map autToMultMat glMats
                  end
                else
                  let
                    val allAuts = searchIsomorphisms (bdg, gW, gW, true)
                    val firstDList =
                      List.map (fn fullImgs => Vector.tabulate (d, fn i => Vector.sub (fullImgs, i))) allAuts
                    (* Deduplicate distinct matrices on M(G) *)
                    val matMap =
                      List.foldl (fn (imgs, mp) =>
                        let val m = autToMultMat imgs
                        in OrdMap.insert compareIntMat (mp, m, ()) end) OrdMap.Empty firstDList
                  in
                    List.map #1 (OrdMap.toList matMap)
                  end

              (* Dual action matrices (M(alpha)^-1)^T acting on s x q RREF dual subspaces W! *)
              val dualAutMats : FpLA.mat list =
                List.map (fn m => FpLA.transpose (q, q, FpLA.matInv (p, q, m))) autMultMats

              (* Enumerate all allowable dual subspaces W (s x q RREF with all s pivots in 0..nu-1) *)
              fun enumerateAllowableDuals (s : int) : FpLA.mat list =
                let
                  val maxNodes = #maxBacktrackNodes bdg
                  (* Choose strictly increasing pivot tuples 0 <= c_0 < ... < c_{s-1} < nu *)
                  fun choosePivs (start, rem, acc) =
                    if rem = 0 then [List.rev acc]
                    else if start + rem > nu then []
                    else
                      choosePivs (start + 1, rem - 1, start :: acc)
                      @ choosePivs (start + 1, rem, acc)

                  val pivTuples = choosePivs (0, s, [])
                  fun expandPivTuple (pivsList : int list, accMats : FpLA.mat list) : FpLA.mat list =
                    let
                      val pivs = Vector.fromList pivsList
                      val isPiv = Array.array (q, false)
                      val () = List.app (fn c0 => Array.update (isPiv, c0, true)) pivsList
                      (* Free positions (r, c) where c > pivs[r] and not isPiv[c] *)
                      val freePos =
                        let
                          fun goR (r, acc) =
                            if r >= s then List.rev acc
                            else
                              let
                                val pr = Vector.sub (pivs, r)
                                fun goC (c0, a) =
                                  if c0 >= q then a
                                  else if Array.sub (isPiv, c0) then goC (c0 + 1, a)
                                  else goC (c0 + 1, (r, c0) :: a)
                              in
                                goR (r + 1, goC (pr + 1, acc))
                              end
                        in
                          goR (0, [])
                        end
                      val numFree = List.length freePos
                      val cnt = intInfPow (IntInf.fromInt p, numFree)
                      val () =
                        if IntInf.> (cnt, IntInf.fromInt maxNodes) then
                          E.raiseError (E.Budget, "PcGroup.pGroupDescendants", "allowable subspace count exceeds budget")
                        else ()
                      val baseMat =
                        Vector.tabulate (s, fn r =>
                          Vector.tabulate (q, fn c0 => if c0 = Vector.sub (pivs, r) then 1 else 0))
                      fun fillFree ([], curMats) = curMats
                        | fillFree ((r, c0) :: rest, curMats) =
                            let
                              val nextMats =
                                List.concat
                                  (List.tabulate (p, fn v =>
                                    if v = 0 then curMats
                                    else
                                      List.map (fn mat =>
                                        Vector.tabulate (s, fn rr =>
                                          if rr <> r then Vector.sub (mat, rr)
                                          else
                                            let val row = Vector.sub (mat, rr)
                                            in Vector.tabulate (q, fn cc => if cc = c0 then v else Vector.sub (row, cc)) end))
                                        curMats))
                              val () =
                                if List.length nextMats > maxNodes then
                                  E.raiseError (E.Budget, "PcGroup.pGroupDescendants", "allowable subspace count exceeds budget")
                                else ()
                            in
                              fillFree (rest, nextMats)
                            end
                    in
                      fillFree (freePos, [baseMat]) @ accMats
                    end
                in
                  List.foldl expandPivTuple [] pivTuples
                end

              fun stepDescendants (s : int) : t list =
                if s < 1 orelse s > nu then []
                else
                  let
                    val allW = enumerateAllowableDuals s
                    fun actW (w : FpLA.mat, dm : FpLA.mat) : FpLA.mat =
                      let
                        val prod = FpLA.matMul (p, w, dm)
                        val {rref = rf, ...} = FpLA.rref (p, q, Vector.foldr op:: [] prod)
                      in
                        rf
                      end
                    fun orbitW (w0 : FpLA.mat) =
                      let
                        fun bfs ([], vis) = vis
                          | bfs (cur :: qq, vis) =
                              let
                                val (qq', vis') =
                                  List.foldl (fn (dm, (qAcc, vAcc)) =>
                                    let
                                      val nxt = actW (cur, dm)
                                    in
                                      case OrdMap.find compareIntMat (vAcc, nxt) of
                                        SOME _ => (qAcc, vAcc)
                                      | NONE => (nxt :: qAcc, OrdMap.insert compareIntMat (vAcc, nxt, ()))
                                    end) (qq, vis) dualAutMats
                              in
                                bfs (qq', vis')
                              end
                      in
                        bfs ([w0], OrdMap.insert compareIntMat (OrdMap.Empty, w0, ()))
                      end
                    fun collectReps ([], _, reps) = List.rev reps
                      | collectReps (w :: rest, seen, reps) =
                          case OrdMap.find compareIntMat (seen, w) of
                            SOME _ => collectReps (rest, seen, reps)
                          | NONE =>
                              let
                                val orb = orbitW w
                                val seen' =
                                  List.foldl (fn ((ow, _), mp) => OrdMap.insert compareIntMat (mp, ow, ()))
                                    seen (OrdMap.toList orb)
                              in
                                collectReps (rest, seen', buildQuotientFromDual w :: reps)
                              end
                  in
                    collectReps (allW, OrdMap.Empty, [])
                  end

              val stepsToRun =
                case stepOpt of
                  SOME s => [s]
                | NONE => List.tabulate (nu, fn i => i + 1)
            in
              List.concat (List.map stepDescendants stepsToRun)
            end
        end
    end

  fun pGroupDescendants (bdg : budget) (opts : {group : t, stepSize : int option, pClass : int option}) : t list =
    let
      val g = #group opts
      val stepOpt = #stepSize opts
      val classOpt = #pClass opts
      val pInf =
        case isPGroup g of
          SOME (p, _) => p
        | NONE => E.raiseError (E.Domain, "PcGroup.pGroupDescendants", "group must be a nontrivial finite p-group")
      val () =
        case stepOpt of
          SOME s => if s < 1 then E.raiseError (E.Domain, "PcGroup.pGroupDescendants", "stepSize must be >= 1") else ()
        | NONE => ()
      val () =
        case classOpt of
          SOME c => if c < 1 then E.raiseError (E.Domain, "PcGroup.pGroupDescendants", "pClass must be >= 1") else ()
        | NONE => ()
      val baseClass = List.length (pCentralSeries (g, pInf)) - 1
    in
      case classOpt of
        NONE => immediatePGroupDescendants (bdg, g, pInf, stepOpt)
      | SOME maxC =>
          if maxC <= baseClass then []
          else if maxC = baseClass + 1 then immediatePGroupDescendants (bdg, g, pInf, stepOpt)
          else
            let
              val maxSub = #maxSubgroups bdg
              fun expand (curClass : int, frontier : t list, acc : t list) : t list =
                if curClass >= maxC orelse List.null frontier then List.rev acc
                else
                  let
                    val nextFrontier =
                      List.concat (List.map (fn h => immediatePGroupDescendants (bdg, h, pInf, stepOpt)) frontier)
                    val acc' = List.revAppend (nextFrontier, acc)
                    val () =
                      if List.length acc' > maxSub then
                        E.raiseError (E.Budget, "PcGroup.pGroupDescendants", "descendant count exceeds maxSubgroups")
                      else ()
                  in
                    expand (curClass + 1, nextFrontier, acc')
                  end
            in
              expand (baseClass, [g], [])
            end
    end
end
