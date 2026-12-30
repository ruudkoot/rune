(* Finitely generated abelian groups `Z^r (+) Z/d_1 Z (+) ... (+) Z/d_k Z`
   following Rune's global Magma/GAP ascending-invariant and row-HNF
   conventions, with exact integer Smith/Hermite normal forms, element
   arithmetic, subgroups, quotients, homomorphisms, subgroup lattices, and
   character duality. *)

structure AbelianGroup :> ABELIAN_GROUP =
struct
  type t = {
    freeRank : int,
    invariants : IntInf.int list
  }

  type elt = IntInf.int vector

  type char_elem = IntInf.int list

  type subgroup = {
    index : IntInf.int option,
    hnfRows : IntInf.int vector vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  val gcdInf : IntInf.int * IntInf.int -> IntInf.int = MathAlgNtInternal.gcdInf

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdInf (a, b)), b))

  val extGcd : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    MathAlgNtInternal.extGcdInf

  val distinctPrimes : IntInf.int -> IntInf.int list = MathAlgNtInternal.distinctPrimes
  val factorInt : IntInf.int -> (IntInf.int * int) list = MathAlgNtInternal.factorInt

  fun powInt (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 orelse b = oneI then oneI
    else if b = zeroI then zeroI
    else
      let
        fun go (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (IntInf.* (base, base), k', acc')
          end
      in
        go (b, e, oneI)
      end

  fun pVal (n : IntInf.int, p : IntInf.int) : int * IntInf.int =
    let
      fun go (x, v) =
        let
          val (q, r) = IntInf.quotRem (x, p)
        in
          if r = zeroI then go (q, v + 1) else (v, x)
        end
    in
      go (n, 0)
    end

  (* ---- Validation helpers ---- *)

  fun validatePositiveList (oper : string, ds : IntInf.int list) : unit =
    List.app
      (fn d =>
        if IntInf.<= (d, zeroI) then
          MathError.raiseError
            (MathError.Domain, oper,
             "invariant factor must be >= 1")
        else ())
      ds

  fun isAscDivChain ([] : IntInf.int list) : bool = true
    | isAscDivChain [_] = true
    | isAscDivChain (a :: (rest as b :: _)) =
        IntInf.rem (b, a) = zeroI andalso isAscDivChain rest

  fun validateGroup (oper : string, g : t) : unit =
    let
      val () =
        if #freeRank g < 0 then
          MathError.raiseError
            (MathError.Domain, oper,
             "free rank must be >= 0")
        else ()
      val () = validatePositiveList (oper, #invariants g)
    in
      if not (isAscDivChain (#invariants g)) then
        MathError.raiseError
          (MathError.Domain, oper,
           "group invariants must satisfy ascending divisibility d_i | d_{i+1}; normalize with fromInvariants")
      else ()
    end

  fun validateFiniteGroup (oper : string, g : t) : unit =
    let
      val () = validateGroup (oper, g)
    in
      if #freeRank g <> 0 then
        MathError.raiseError
          (MathError.Domain, oper,
           "operation requires a finite abelian group")
      else ()
    end

  fun groupName (g : t) : string =
    let
      val freePart =
        if #freeRank g = 0 then []
        else if #freeRank g = 1 then ["Z"]
        else ["Z^" ^ Int.toString (#freeRank g)]
      val torsParts =
        List.map (fn d => "Z/" ^ intInfToAscii d ^ "Z") (#invariants g)
    in
      case freePart @ torsParts of
        [] => "0"
      | ps => String.concatWith " (+) " ps
    end

  (* ---- Construction and structure ---- *)

  fun freeAbelian (r : int) : t =
    if r < 0 then
      MathError.raiseError
        (MathError.Domain, "AbelianGroup.freeAbelian",
         "free rank must be >= 0, got " ^ Int.toString r)
    else
      {freeRank = r, invariants = []}

  fun fromInvariants (r : int, ds : IntInf.int list) : t =
    let
      val () =
        if r < 0 then
          MathError.raiseError
            (MathError.Domain, "AbelianGroup.fromInvariants",
             "free rank must be >= 0, got " ^ Int.toString r)
        else ()
      val () = validatePositiveList ("AbelianGroup.fromInvariants", ds)
      val arr = Array.fromList ds
      val k = Array.length arr
      fun outer i =
        if i >= k then ()
        else
          let
            fun inner j =
              if j >= k then ()
              else
                let
                  val a = Array.sub (arr, i)
                  val b = Array.sub (arr, j)
                  val g = gcdInf (a, b)
                  val l = IntInf.* (IntInf.quot (a, g), b)
                in
                  Array.update (arr, i, g);
                  Array.update (arr, j, l);
                  inner (j + 1)
                end
          in
            inner (i + 1);
            outer (i + 1)
          end
      val () = outer 0
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let
            val d = Array.sub (arr, i)
          in
            if d = oneI then collect (i - 1, acc)
            else collect (i - 1, d :: acc)
          end
    in
      {freeRank = r, invariants = collect (k - 1, [])}
    end

  fun isFinite (g : t) : bool = (#freeRank g = 0)
  fun freeRank (g : t) : int = #freeRank g
  fun invariants (g : t) : IntInf.int list = #invariants g

  fun sortInfList (xs : IntInf.int list) : IntInf.int list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xt, y :: yt) =
            if IntInf.<= (x, y) then x :: merge (xt, y :: yt)
            else y :: merge (x :: xt, yt)
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (l, r) = split (ys, [], [])
            in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun primaryInvariants (g : t) : IntInf.int list =
    let
      val () = validateGroup ("AbelianGroup.primaryInvariants", g)
      val allPPs =
        List.concat
          (List.map
            (fn d => List.map (fn (p, e) => powInt (p, e)) (factorInt d))
            (#invariants g))
    in
      sortInfList allPPs
    end

  fun orderOpt (g : t) : IntInf.int option =
    let
      val () = validateGroup ("AbelianGroup.orderOpt", g)
    in
      if #freeRank g > 0 then NONE
      else SOME (List.foldl IntInf.* oneI (#invariants g))
    end

  fun order (g : t) : IntInf.int =
    case orderOpt g of
      SOME n => n
    | NONE =>
        MathError.raiseError
          (MathError.Domain, "AbelianGroup.order",
           "infinite abelian group has no finite order")

  fun torsionSubgroup (g : t) : t =
    let
      val () = validateGroup ("AbelianGroup.torsionSubgroup", g)
    in
      {freeRank = 0, invariants = #invariants g}
    end

  fun directSum (g1 : t, g2 : t) : t =
    let
      val () = validateGroup ("AbelianGroup.directSum", g1)
      val () = validateGroup ("AbelianGroup.directSum", g2)
    in
      fromInvariants (#freeRank g1 + #freeRank g2, #invariants g1 @ #invariants g2)
    end

  (* ---- Element arithmetic ---- *)

  fun totalRank (g : t) : int = #freeRank g + List.length (#invariants g)

  fun zero (g : t) : elt =
    let
      val () = validateGroup ("AbelianGroup.zero", g)
    in
      Vector.tabulate (totalRank g, fn _ => zeroI)
    end

  fun fromCoords (g : t, coords : IntInf.int vector) : elt =
    let
      val () = validateGroup ("AbelianGroup.fromCoords", g)
      val r = #freeRank g
      val invVec = Vector.fromList (#invariants g)
      val m = r + Vector.length invVec
    in
      if Vector.length coords <> m then
        MathError.raiseError
          (MathError.DimensionMismatch, "AbelianGroup.fromCoords",
           "coordinate length " ^ Int.toString (Vector.length coords)
           ^ " does not match group rank " ^ Int.toString m)
      else
        Vector.tabulate (m, fn i =>
          if i < r then Vector.sub (coords, i)
          else IntInf.mod (Vector.sub (coords, i), Vector.sub (invVec, i - r)))
    end

  fun toCoords (x : elt) : IntInf.int vector = x

  fun checkEltLen (oper : string, g : t, x : elt) : unit =
    let
      val m = totalRank g
    in
      if Vector.length x <> m then
        MathError.raiseError
          (MathError.DimensionMismatch, oper,
           "element length " ^ Int.toString (Vector.length x)
           ^ " does not match group rank " ^ Int.toString m)
      else ()
    end

  fun add (g : t, a : elt, b : elt) : elt =
    let
      val () = validateGroup ("AbelianGroup.add", g)
      val () = checkEltLen ("AbelianGroup.add", g, a)
      val () = checkEltLen ("AbelianGroup.add", g, b)
      val r = #freeRank g
      val invVec = Vector.fromList (#invariants g)
      val m = r + Vector.length invVec
    in
      Vector.tabulate (m, fn i =>
        let val s = IntInf.+ (Vector.sub (a, i), Vector.sub (b, i))
        in
          if i < r then s
          else IntInf.mod (s, Vector.sub (invVec, i - r))
        end)
    end

  fun sub (g : t, a : elt, b : elt) : elt =
    let
      val () = validateGroup ("AbelianGroup.sub", g)
      val () = checkEltLen ("AbelianGroup.sub", g, a)
      val () = checkEltLen ("AbelianGroup.sub", g, b)
      val r = #freeRank g
      val invVec = Vector.fromList (#invariants g)
      val m = r + Vector.length invVec
    in
      Vector.tabulate (m, fn i =>
        let val d = IntInf.- (Vector.sub (a, i), Vector.sub (b, i))
        in
          if i < r then d
          else IntInf.mod (d, Vector.sub (invVec, i - r))
        end)
    end

  fun neg (g : t, a : elt) : elt =
    let
      val () = validateGroup ("AbelianGroup.neg", g)
      val () = checkEltLen ("AbelianGroup.neg", g, a)
      val r = #freeRank g
      val invVec = Vector.fromList (#invariants g)
      val m = r + Vector.length invVec
    in
      Vector.tabulate (m, fn i =>
        let val v = IntInf.~ (Vector.sub (a, i))
        in
          if i < r then v
          else IntInf.mod (v, Vector.sub (invVec, i - r))
        end)
    end

  fun scale (g : t, k : IntInf.int, a : elt) : elt =
    let
      val () = validateGroup ("AbelianGroup.scale", g)
      val () = checkEltLen ("AbelianGroup.scale", g, a)
      val r = #freeRank g
      val invVec = Vector.fromList (#invariants g)
      val m = r + Vector.length invVec
    in
      Vector.tabulate (m, fn i =>
        let val p = IntInf.* (k, Vector.sub (a, i))
        in
          if i < r then p
          else IntInf.mod (p, Vector.sub (invVec, i - r))
        end)
    end

  fun elemOrderOpt (g : t, a : elt) : IntInf.int option =
    let
      val () = validateGroup ("AbelianGroup.elemOrderOpt", g)
      val () = checkEltLen ("AbelianGroup.elemOrderOpt", g, a)
      val r = #freeRank g
      fun hasNonZeroFree i =
        if i >= r then false
        else Vector.sub (a, i) <> zeroI orelse hasNonZeroFree (i + 1)
    in
      if hasNonZeroFree 0 then NONE
      else
        let
          val invVec = Vector.fromList (#invariants g)
          val k = Vector.length invVec
          fun loop (j, acc) =
            if j >= k then SOME acc
            else
              let
                val dj = Vector.sub (invVec, j)
                val aj = IntInf.mod (Vector.sub (a, r + j), dj)
              in
                if aj = zeroI then loop (j + 1, acc)
                else
                  let val ordJ = IntInf.quot (dj, gcdInf (dj, aj))
                  in loop (j + 1, lcmInf (acc, ordJ)) end
              end
        in
          loop (0, oneI)
        end
    end

  fun compareElt (a : elt, b : elt) : order =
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
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun eltToString (x : elt) : string =
    "[" ^ String.concatWith ", " (List.tabulate (Vector.length x, fn i => intInfToAscii (Vector.sub (x, i)))) ^ "]"

  fun groupCtx (g : t) : elt RingCtx.group_ctx =
    let
      val () = validateGroup ("AbelianGroup.groupCtx", g)
      val z = zero g
      val invVec = Vector.fromList (#invariants g)
      val k = Vector.length invVec
      val randOpt =
        if isFinite g then
          SOME (fn rng : Random.gen =>
            let
              fun draw (j, acc, rngCur) =
                if j >= k then (Vector.fromList (List.rev acc), rngCur)
                else
                  let
                    val (c, rngNxt) = MathAlgNtInternal.randomBelowInf (Vector.sub (invVec, j), rngCur)
                  in
                    draw (j + 1, c :: acc, rngNxt)
                  end
            in
              draw (0, [], rng)
            end)
        else NONE
    in
      {
        name = groupName g,
        isAbelian = true,
        identity = z,
        isIdentity = fn x => x = z,
        equal = fn (a, b) => a = b,
        compare = compareElt,
        toString = eltToString,
        mul = fn (a, b) => add (g, a, b),
        inv = fn a => neg (g, a),
        pow = fn (a, n) => scale (g, n, a),
        orderOpt = orderOpt g,
        randomOpt = randOpt
      }
    end

  (* ---- Exact integer Smith Normal Form (`U * R * V = S`, returning S diag, V, Vinv) ---- *)

  fun snfWithRightTransform (numRows : int, numCols : int, relRows : IntInf.int vector vector)
      : IntInf.int vector * IntInf.int vector vector * IntInf.int vector vector =
    let
      val mat =
        Array.tabulate (numRows, fn i =>
          let val row = Vector.sub (relRows, i)
          in Array.tabulate (numCols, fn j => Vector.sub (row, j)) end)
      val vMat =
        Array.tabulate (numCols, fn i =>
          Array.tabulate (numCols, fn j => if i = j then oneI else zeroI))
      val vInv =
        Array.tabulate (numCols, fn i =>
          Array.tabulate (numCols, fn j => if i = j then oneI else zeroI))

      fun swapRowsA (r1, r2) =
        if r1 = r2 then ()
        else
          let val t = Array.sub (mat, r1)
          in Array.update (mat, r1, Array.sub (mat, r2)); Array.update (mat, r2, t) end

      fun negateRowA r =
        let
          val row = Array.sub (mat, r)
          fun go j = if j >= numCols then () else (Array.update (row, j, IntInf.~ (Array.sub (row, j))); go (j + 1))
        in go 0 end

      fun addMulRowA (dstR, srcR, q) =
        if q = zeroI then ()
        else
          let
            val rd = Array.sub (mat, dstR)
            val rs = Array.sub (mat, srcR)
            fun go j =
              if j >= numCols then ()
              else (Array.update (rd, j, IntInf.+ (Array.sub (rd, j), IntInf.* (q, Array.sub (rs, j)))); go (j + 1))
          in go 0 end

      fun combineRowsA (r1, r2, u, v, qA, qB) =
        let
          val row1 = Array.sub (mat, r1)
          val row2 = Array.sub (mat, r2)
          fun go j =
            if j >= numCols then ()
            else
              let
                val x = Array.sub (row1, j)
                val y = Array.sub (row2, j)
              in
                Array.update (row1, j, IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)));
                Array.update (row2, j, IntInf.- (IntInf.* (qA, y), IntInf.* (qB, x)));
                go (j + 1)
              end
        in go 0 end

      fun swapCols (c1, c2) =
        if c1 = c2 then ()
        else
          let
            fun swapIn (arr, rows) =
              let
                fun go i =
                  if i >= rows then ()
                  else
                    let
                      val row = Array.sub (arr, i)
                      val t = Array.sub (row, c1)
                    in
                      Array.update (row, c1, Array.sub (row, c2));
                      Array.update (row, c2, t);
                      go (i + 1)
                    end
              in go 0 end
            val () = swapIn (mat, numRows)
            val () = swapIn (vMat, numCols)
            val t = Array.sub (vInv, c1)
          in
            Array.update (vInv, c1, Array.sub (vInv, c2));
            Array.update (vInv, c2, t)
          end

      fun addMulCol (dstC, srcC, q) =
        if q = zeroI then ()
        else
          let
            fun applyCol (arr, rows) =
              let
                fun go i =
                  if i >= rows then ()
                  else
                    let val row = Array.sub (arr, i)
                    in
                      Array.update (row, dstC, IntInf.+ (Array.sub (row, dstC), IntInf.* (q, Array.sub (row, srcC))));
                      go (i + 1)
                    end
              in go 0 end
            val () = applyCol (mat, numRows)
            val () = applyCol (vMat, numCols)
            (* Vinv: row(srcC) <- row(srcC) - q * row(dstC) *)
            val rSrc = Array.sub (vInv, srcC)
            val rDst = Array.sub (vInv, dstC)
            fun goInv j =
              if j >= numCols then ()
              else
                (Array.update (rSrc, j, IntInf.- (Array.sub (rSrc, j), IntInf.* (q, Array.sub (rDst, j))));
                 goInv (j + 1))
          in
            goInv 0
          end

      fun combineCols (c1, c2, u, v, qA, qB) =
        let
          fun applyCol (arr, rows) =
            let
              fun go i =
                if i >= rows then ()
                else
                  let
                    val row = Array.sub (arr, i)
                    val x = Array.sub (row, c1)
                    val y = Array.sub (row, c2)
                  in
                    Array.update (row, c1, IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)));
                    Array.update (row, c2, IntInf.- (IntInf.* (qA, y), IntInf.* (qB, x)));
                    go (i + 1)
                  end
            in go 0 end
          val () = applyCol (mat, numRows)
          val () = applyCol (vMat, numCols)
          (* Vinv: row'(c1) = qA * row(c1) + qB * row(c2); row'(c2) = -v * row(c1) + u * row(c2) *)
          val r1 = Array.sub (vInv, c1)
          val r2 = Array.sub (vInv, c2)
          fun goInv j =
            if j >= numCols then ()
            else
              let
                val x = Array.sub (r1, j)
                val y = Array.sub (r2, j)
              in
                Array.update (r1, j, IntInf.+ (IntInf.* (qA, x), IntInf.* (qB, y)));
                Array.update (r2, j, IntInf.- (IntInf.* (u, y), IntInf.* (v, x)));
                goInv (j + 1)
              end
        in
          goInv 0
        end

      fun findMinPivot (k : int) : (int * int) option =
        let
          fun scanRow (i, j, best) =
            if j >= numCols then best
            else
              let val v = IntInf.abs (Array.sub (Array.sub (mat, i), j))
              in
                if v = zeroI then scanRow (i, j + 1, best)
                else
                  case best of
                    NONE => scanRow (i, j + 1, SOME (i, j, v))
                  | SOME (_, _, bv) =>
                      if IntInf.< (v, bv) then scanRow (i, j + 1, SOME (i, j, v))
                      else scanRow (i, j + 1, best)
              end
          fun scanAll (i, best) =
            if i >= numRows then best
            else scanAll (i + 1, scanRow (i, k, best))
        in
          case scanAll (k, NONE) of
            NONE => NONE
          | SOME (bi, bj, _) => SOME (bi, bj)
        end

      fun findNonDivisible (k : int, piv : IntInf.int) : int option =
        let
          fun scanRow (i, j) =
            if j >= numCols then false
            else if IntInf.rem (Array.sub (Array.sub (mat, i), j), piv) <> zeroI then true
            else scanRow (i, j + 1)
          fun scanAll i =
            if i >= numRows then NONE
            else if scanRow (i, k + 1) then SOME i
            else scanAll (i + 1)
        in
          scanAll (k + 1)
        end

      fun elimPivot (k : int) : int =
        if k >= numRows orelse k >= numCols then k
        else
          case findMinPivot k of
            NONE => k
          | SOME (bi, bj) =>
              let
                val () = swapRowsA (k, bi)
                val () = swapCols (k, bj)
                val () = if IntInf.< (Array.sub (Array.sub (mat, k), k), zeroI) then negateRowA k else ()

                fun clearCol (i, changed) =
                  if i >= numRows then changed
                  else
                    let
                      val a = Array.sub (Array.sub (mat, k), k)
                      val b = Array.sub (Array.sub (mat, i), k)
                    in
                      if b = zeroI then clearCol (i + 1, changed)
                      else
                        let
                          val (q, r) = IntInf.quotRem (b, a)
                        in
                          if r = zeroI then
                            (addMulRowA (i, k, IntInf.~ q); clearCol (i + 1, changed))
                          else
                            let
                              val {g, u, v} = extGcd (a, b)
                              val qA = IntInf.quot (a, g)
                              val qB = IntInf.quot (b, g)
                            in
                              combineRowsA (k, i, u, v, qA, qB);
                              if IntInf.< (Array.sub (Array.sub (mat, k), k), zeroI) then negateRowA k else ();
                              clearCol (i + 1, true)
                            end
                        end
                    end

                fun clearRow (j, changed) =
                  if j >= numCols then changed
                  else
                    let
                      val a = Array.sub (Array.sub (mat, k), k)
                      val b = Array.sub (Array.sub (mat, k), j)
                    in
                      if b = zeroI then clearRow (j + 1, changed)
                      else
                        let
                          val (q, r) = IntInf.quotRem (b, a)
                        in
                          if r = zeroI then
                            (addMulCol (j, k, IntInf.~ q); clearRow (j + 1, changed))
                          else
                            let
                              val {g, u, v} = extGcd (a, b)
                              val qA = IntInf.quot (a, g)
                              val qB = IntInf.quot (b, g)
                            in
                              combineCols (k, j, u, v, qA, qB);
                              if IntInf.< (Array.sub (Array.sub (mat, k), k), zeroI) then negateRowA k else ();
                              clearRow (j + 1, true)
                            end
                        end
                    end

                fun checkRowZero j =
                  if j >= numCols then true
                  else Array.sub (Array.sub (mat, k), j) = zeroI andalso checkRowZero (j + 1)

                fun checkColZero i =
                  if i >= numRows then true
                  else Array.sub (Array.sub (mat, i), k) = zeroI andalso checkColZero (i + 1)

                fun loopClear () =
                  let
                    val c1 = clearCol (k + 1, false)
                    val c2 = clearRow (k + 1, false)
                  in
                    if c1 orelse c2 orelse not (checkRowZero (k + 1)) orelse not (checkColZero (k + 1)) then
                      loopClear ()
                    else
                      let
                        val piv = Array.sub (Array.sub (mat, k), k)
                      in
                        case findNonDivisible (k, piv) of
                          NONE => ()
                        | SOME badRow =>
                            (addMulRowA (k, badRow, oneI);
                             loopClear ())
                      end
                  end
                val () = loopClear ()
              in
                elimPivot (k + 1)
              end

      val rank = elimPivot 0
      val diag = Vector.tabulate (rank, fn i => Array.sub (Array.sub (mat, i), i))
      val vVec = Vector.tabulate (numCols, fn i => Array.vector (Array.sub (vMat, i)))
      val vInvVec = Vector.tabulate (numCols, fn i => Array.vector (Array.sub (vInv, i)))
    in
      (diag, vVec, vInvVec)
    end

  fun rowMulMat (x : IntInf.int vector, m : IntInf.int vector vector, numCols : int) : IntInf.int vector =
    let
      val n = Vector.length x
      val arr = Array.array (numCols, zeroI)
      fun outer i =
        if i >= n then ()
        else
          let
            val xi = Vector.sub (x, i)
            val row = Vector.sub (m, i)
            fun inner j =
              if j >= numCols then ()
              else (Array.update (arr, j, IntInf.+ (Array.sub (arr, j), IntInf.* (xi, Vector.sub (row, j))));
                    inner (j + 1))
          in
            if xi <> zeroI then inner 0 else ();
            outer (i + 1)
          end
      val () = outer 0
    in
      Array.vector arr
    end

  fun fromRelations (numGens : int, relRows : IntInf.int vector vector) : {
    group : t,
    project : IntInf.int vector -> elt,
    lift : elt -> IntInf.int vector
  } =
    if numGens < 0 then
      MathError.raiseError
        (MathError.Domain, "AbelianGroup.fromRelations",
         "number of generators must be >= 0")
    else
      let
        val m = Vector.length relRows
        fun checkRow i =
          if i >= m then ()
          else if Vector.length (Vector.sub (relRows, i)) <> numGens then
            MathError.raiseError
              (MathError.DimensionMismatch, "AbelianGroup.fromRelations",
               "relation row length does not match numGens")
          else checkRow (i + 1)
        val () = checkRow 0
        val (diag, vMat, vInvMat) = snfWithRightTransform (m, numGens, relRows)
        val p = Vector.length diag
        val freeR = numGens - p
        val torsIndices =
          let
            fun collect (j, acc) =
              if j >= p then List.rev acc
              else if IntInf.> (Vector.sub (diag, j), oneI) then collect (j + 1, j :: acc)
              else collect (j + 1, acc)
          in
            Vector.fromList (collect (0, []))
          end
        val k = Vector.length torsIndices
        val invs = List.tabulate (k, fn tIdx => Vector.sub (diag, Vector.sub (torsIndices, tIdx)))
        val grp : t = {freeRank = freeR, invariants = invs}
        val grpRank = freeR + k

        fun project (x : IntInf.int vector) : elt =
          if Vector.length x <> numGens then
            MathError.raiseError
              (MathError.DimensionMismatch, "AbelianGroup.fromRelations.project",
               "input vector length does not match numGens")
          else
            let
              val z = rowMulMat (x, vMat, numGens)
            in
              Vector.tabulate (grpRank, fn idx =>
                if idx < freeR then
                  Vector.sub (z, p + idx)
                else
                  let
                    val j = Vector.sub (torsIndices, idx - freeR)
                  in
                    IntInf.mod (Vector.sub (z, j), Vector.sub (diag, j))
                  end)
            end

        fun lift (e : elt) : IntInf.int vector =
          if Vector.length e <> grpRank then
            MathError.raiseError
              (MathError.DimensionMismatch, "AbelianGroup.fromRelations.lift",
               "element length does not match group rank")
          else
            let
              val zArr = Array.array (numGens, zeroI)
              fun setFree i =
                if i >= freeR then ()
                else (Array.update (zArr, p + i, Vector.sub (e, i)); setFree (i + 1))
              fun setTors tIdx =
                if tIdx >= k then ()
                else (Array.update (zArr, Vector.sub (torsIndices, tIdx), Vector.sub (e, freeR + tIdx));
                      setTors (tIdx + 1))
              val () = setFree 0
              val () = setTors 0
            in
              rowMulMat (Array.vector zArr, vInvMat, numGens)
            end
      in
        {group = grp, project = project, lift = lift}
      end

  (* ---- General row-HNF with unimodular left transform `U * M = H` ---- *)

  fun generalRowHnf (rows : IntInf.int vector list, numCols : int) : {
    rank : int,
    pivCols : int vector,
    hRows : IntInf.int vector vector,
    uRows : IntInf.int vector vector
  } =
    let
      val m = List.length rows
      val rowVec = Vector.fromList rows
      val mat =
        Array.tabulate (m, fn i =>
          let val rv = Vector.sub (rowVec, i)
          in Array.tabulate (numCols, fn j => Vector.sub (rv, j)) end)
      val uMat =
        Array.tabulate (m, fn i =>
          Array.tabulate (m, fn j => if i = j then oneI else zeroI))

      fun swapR (r1, r2) =
        if r1 = r2 then ()
        else
          let
            val tM = Array.sub (mat, r1)
            val tU = Array.sub (uMat, r1)
          in
            Array.update (mat, r1, Array.sub (mat, r2));
            Array.update (mat, r2, tM);
            Array.update (uMat, r1, Array.sub (uMat, r2));
            Array.update (uMat, r2, tU)
          end

      fun negateR r =
        let
          val rm = Array.sub (mat, r)
          val ru = Array.sub (uMat, r)
          fun goM j = if j >= numCols then () else (Array.update (rm, j, IntInf.~ (Array.sub (rm, j))); goM (j + 1))
          fun goU j = if j >= m then () else (Array.update (ru, j, IntInf.~ (Array.sub (ru, j))); goU (j + 1))
        in goM 0; goU 0 end

      fun subMulR (dstR, srcR, q) =
        if q = zeroI then ()
        else
          let
            val md = Array.sub (mat, dstR)
            val ms = Array.sub (mat, srcR)
            val ud = Array.sub (uMat, dstR)
            val us = Array.sub (uMat, srcR)
            fun goM j =
              if j >= numCols then ()
              else (Array.update (md, j, IntInf.- (Array.sub (md, j), IntInf.* (q, Array.sub (ms, j)))); goM (j + 1))
            fun goU j =
              if j >= m then ()
              else (Array.update (ud, j, IntInf.- (Array.sub (ud, j), IntInf.* (q, Array.sub (us, j)))); goU (j + 1))
          in goM 0; goU 0 end

      fun combineR (r1, r2, u, v, qA, qB) =
        let
          val m1 = Array.sub (mat, r1)
          val m2 = Array.sub (mat, r2)
          val u1 = Array.sub (uMat, r1)
          val u2 = Array.sub (uMat, r2)
          fun goM j =
            if j >= numCols then ()
            else
              let
                val x = Array.sub (m1, j)
                val y = Array.sub (m2, j)
              in
                Array.update (m1, j, IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)));
                Array.update (m2, j, IntInf.- (IntInf.* (qA, y), IntInf.* (qB, x)));
                goM (j + 1)
              end
          fun goU j =
            if j >= m then ()
            else
              let
                val x = Array.sub (u1, j)
                val y = Array.sub (u2, j)
              in
                Array.update (u1, j, IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)));
                Array.update (u2, j, IntInf.- (IntInf.* (qA, y), IntInf.* (qB, x)));
                goU (j + 1)
              end
        in goM 0; goU 0 end

      fun elim (curRow : int, col : int, pivsRev : int list) : int * int list =
        if curRow >= m orelse col >= numCols then (curRow, List.rev pivsRev)
        else
          let
            fun findFirst r =
              if r >= m then ~1
              else if Array.sub (Array.sub (mat, r), col) <> zeroI then r
              else findFirst (r + 1)
            val firstNz = findFirst curRow
          in
            if firstNz < 0 then elim (curRow, col + 1, pivsRev)
            else
              let
                val () = swapR (curRow, firstNz)
                val () = if IntInf.< (Array.sub (Array.sub (mat, curRow), col), zeroI) then negateR curRow else ()
                fun clearBelow r =
                  if r >= m then ()
                  else
                    let
                      val a = Array.sub (Array.sub (mat, curRow), col)
                      val b = Array.sub (Array.sub (mat, r), col)
                    in
                      if b = zeroI then clearBelow (r + 1)
                      else
                        let val (q, rem) = IntInf.quotRem (b, a)
                        in
                          if rem = zeroI then
                            (subMulR (r, curRow, q); clearBelow (r + 1))
                          else
                            let
                              val {g, u, v} = extGcd (a, b)
                              val qA = IntInf.quot (a, g)
                              val qB = IntInf.quot (b, g)
                            in
                              combineR (curRow, r, u, v, qA, qB);
                              if IntInf.< (Array.sub (Array.sub (mat, curRow), col), zeroI) then negateR curRow else ();
                              clearBelow (r + 1)
                            end
                        end
                    end
                val () = clearBelow (curRow + 1)
                val pivVal = Array.sub (Array.sub (mat, curRow), col)
                fun reduceAbove r =
                  if r >= curRow then ()
                  else
                    let
                      val v = Array.sub (Array.sub (mat, r), col)
                      val q = IntInf.div (v, pivVal)
                    in
                      subMulR (r, curRow, q);
                      reduceAbove (r + 1)
                    end
                val () = reduceAbove 0
              in
                elim (curRow + 1, col + 1, col :: pivsRev)
              end
          end

      val (rank, pivList) = elim (0, 0, [])
    in
      {
        rank = rank,
        pivCols = Vector.fromList pivList,
        hRows = Vector.tabulate (m, fn i => Array.vector (Array.sub (mat, i))),
        uRows = Vector.tabulate (m, fn i => Array.vector (Array.sub (uMat, i)))
      }
    end

  fun solveLeftHnf (hnf : {rank : int, pivCols : int vector, hRows : IntInf.int vector vector, uRows : IntInf.int vector vector},
                    target : IntInf.int vector) : IntInf.int vector option =
    let
      val rank = #rank hnf
      val pivCols = #pivCols hnf
      val hRows = #hRows hnf
      val uRows = #uRows hnf
      val numCols = Vector.length target
      val m = Vector.length uRows
      val rem = Array.tabulate (numCols, fn j => Vector.sub (target, j))
      val coeffs = Array.array (rank, zeroI)

      fun forward i =
        if i >= rank then true
        else
          let
            val pc = Vector.sub (pivCols, i)
            val hRow = Vector.sub (hRows, i)
            val piv = Vector.sub (hRow, pc)
            val (q, r) = IntInf.quotRem (Array.sub (rem, pc), piv)
          in
            if r <> zeroI then false
            else
              let
                val () = Array.update (coeffs, i, q)
                fun subJ j =
                  if j >= numCols then ()
                  else (Array.update (rem, j, IntInf.- (Array.sub (rem, j), IntInf.* (q, Vector.sub (hRow, j))));
                        subJ (j + 1))
                val () = if q <> zeroI then subJ pc else ()
              in
                forward (i + 1)
              end
          end

      fun allZero j =
        if j >= numCols then true
        else Array.sub (rem, j) = zeroI andalso allZero (j + 1)
    in
      if forward 0 andalso allZero 0 then
        let
          val w = Array.array (m, zeroI)
          fun combine i =
            if i >= rank then ()
            else
              let
                val zi = Array.sub (coeffs, i)
                val uRow = Vector.sub (uRows, i)
                fun addJ j =
                  if j >= m then ()
                  else (Array.update (w, j, IntInf.+ (Array.sub (w, j), IntInf.* (zi, Vector.sub (uRow, j))));
                        addJ (j + 1))
              in
                if zi <> zeroI then addJ 0 else ();
                combine (i + 1)
              end
          val () = combine 0
        in
          SOME (Array.vector w)
        end
      else NONE
    end

  fun torsionRelRows (g : t) : IntInf.int vector list =
    let
      val r = #freeRank g
      val invVec = Vector.fromList (#invariants g)
      val k = Vector.length invVec
      val m = r + k
    in
      List.tabulate (k, fn j =>
        Vector.tabulate (m, fn col =>
          if col = r + j then Vector.sub (invVec, j) else zeroI))
    end

  (* ---- Subgroups, quotients, and homomorphisms ---- *)

  fun subgroup (g : t, gens : elt list) : {sub : t, inclusion : (elt, elt) MathMap.hom} =
    let
      val () = validateGroup ("AbelianGroup.subgroup", g)
      val () = List.app (fn x => checkEltLen ("AbelianGroup.subgroup", g, x)) gens
      val s = List.length gens
      val m = totalRank g
      val genVec = Vector.fromList (List.map (fn x => fromCoords (g, x)) gens)
      val allRows = List.tabulate (s, fn i => Vector.sub (genVec, i)) @ torsionRelRows g
      val hnf = generalRowHnf (allRows, m)
      val totalRows = Vector.length (#uRows hnf)
      val kerRows =
        Vector.tabulate (totalRows - #rank hnf, fn idx =>
          let val uRow = Vector.sub (#uRows hnf, #rank hnf + idx)
          in Vector.tabulate (s, fn j => Vector.sub (uRow, j)) end)
      val {group = subG, project, lift} = fromRelations (s, kerRows)

      fun applyInc (x : elt) : elt =
        let
          val c = lift x
          fun acc (i, cur) =
            if i >= s then cur
            else acc (i + 1, add (g, cur, scale (g, Vector.sub (c, i), Vector.sub (genVec, i))))
        in
          acc (0, zero g)
        end

      fun preInc (y : elt) : elt option =
        let
          val () = checkEltLen ("AbelianGroup.subgroup.preimage", g, y)
        in
          case solveLeftHnf (hnf, toCoords (fromCoords (g, y))) of
            NONE => NONE
          | SOME w =>
              let val c = Vector.tabulate (s, fn j => Vector.sub (w, j))
              in SOME (project c) end
        end

      val subRank = totalRank subG
      val imgGens =
        List.tabulate (subRank, fn i =>
          let val basisE = Vector.tabulate (subRank, fn j => if i = j then oneI else zeroI)
          in applyInc (fromCoords (subG, basisE)) end)
      val isSurj =
        let
          val qHnf = generalRowHnf (allRows, m)
          val idRows = List.tabulate (m, fn i => Vector.tabulate (m, fn j => if i = j then oneI else zeroI))
        in
          List.all (fn eRow => Option.isSome (solveLeftHnf (qHnf, eRow))) idRows
        end

      val incHom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = groupName subG,
            codomainName = groupName g,
            apply = applyInc,
            preimageOpt = SOME preInc
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME isSurj,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME imgGens
        }
    in
      {sub = subG, inclusion = incHom}
    end

  fun quotient (g : t, gens : elt list) : {quot : t, projection : (elt, elt) MathMap.hom} =
    let
      val () = validateGroup ("AbelianGroup.quotient", g)
      val () = List.app (fn x => checkEltLen ("AbelianGroup.quotient", g, x)) gens
      val m = totalRank g
      val normGens = List.map (fn x => fromCoords (g, x)) gens
      val rels = Vector.fromList (torsionRelRows g @ normGens)
      val {group = quotG, project, lift} = fromRelations (m, rels)
      val zG = zero g
      val qRank = totalRank quotG
      val imgGens =
        List.tabulate (qRank, fn i =>
          fromCoords (quotG, Vector.tabulate (qRank, fn j => if i = j then oneI else zeroI)))
      val projHom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = groupName g,
            codomainName = groupName quotG,
            apply = fn x => (checkEltLen ("AbelianGroup.quotient.apply", g, x); project (toCoords x)),
            preimageOpt = SOME (fn y => SOME (fromCoords (g, lift y)))
          },
          isInjectiveOpt = SOME (List.all (fn x => x = zG) normGens),
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME normGens,
          imageGensOpt = SOME imgGens
        }
    in
      {quot = quotG, projection = projHom}
    end

  fun homFromImages (src : t, dst : t, genImages : elt list) : (elt, elt) MathMap.hom =
    let
      val () = validateGroup ("AbelianGroup.homFromImages", src)
      val () = validateGroup ("AbelianGroup.homFromImages", dst)
      val rSrc = #freeRank src
      val invSrc = Vector.fromList (#invariants src)
      val kSrc = Vector.length invSrc
      val mSrc = rSrc + kSrc
      val mDst = totalRank dst
      val () =
        if List.length genImages <> mSrc then
          MathError.raiseError
            (MathError.DimensionMismatch, "AbelianGroup.homFromImages",
             "number of generator images does not match source rank")
        else ()
      val () = List.app (fn y => checkEltLen ("AbelianGroup.homFromImages", dst, y)) genImages
      val imgVec = Vector.fromList (List.map (fn y => fromCoords (dst, y)) genImages)
      val zDst = zero dst
      fun checkTors j =
        if j >= kSrc then ()
        else
          let
            val dj = Vector.sub (invSrc, j)
            val yj = Vector.sub (imgVec, rSrc + j)
          in
            if scale (dst, dj, yj) <> zDst then
              MathError.raiseError
                (MathError.Domain, "AbelianGroup.homFromImages",
                 "generator image does not satisfy source torsion relation")
            else checkTors (j + 1)
          end
      val () = checkTors 0

      fun applyFn (x : elt) : elt =
        let
          val () = checkEltLen ("AbelianGroup.homFromImages.apply", src, x)
          fun acc (i, cur) =
            if i >= mSrc then cur
            else acc (i + 1, add (dst, cur, scale (dst, Vector.sub (x, i), Vector.sub (imgVec, i))))
        in
          acc (0, zDst)
        end

      val allRows = List.tabulate (mSrc, fn i => Vector.sub (imgVec, i)) @ torsionRelRows dst
      val hnf = generalRowHnf (allRows, mDst)
      val totalRows = Vector.length (#uRows hnf)
      val zSrc = zero src
      val kerGens =
        let
          fun collect (idx, acc) =
            if idx >= totalRows then List.rev acc
            else
              let
                val uRow = Vector.sub (#uRows hnf, idx)
                val c = fromCoords (src, Vector.tabulate (mSrc, fn j => Vector.sub (uRow, j)))
              in
                if c = zSrc then collect (idx + 1, acc)
                else collect (idx + 1, c :: acc)
              end
        in
          collect (#rank hnf, [])
        end
      val isInj = List.null kerGens
      val isSurj =
        let
          val idRows = List.tabulate (mDst, fn i => Vector.tabulate (mDst, fn j => if i = j then oneI else zeroI))
        in
          List.all (fn eRow => Option.isSome (solveLeftHnf (hnf, eRow))) idRows
        end

      fun preFn (y : elt) : elt option =
        let
          val () = checkEltLen ("AbelianGroup.homFromImages.preimage", dst, y)
        in
          case solveLeftHnf (hnf, toCoords (fromCoords (dst, y))) of
            NONE => NONE
          | SOME w => SOME (fromCoords (src, Vector.tabulate (mSrc, fn j => Vector.sub (w, j))))
        end
    in
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = groupName src,
          codomainName = groupName dst,
          apply = applyFn,
          preimageOpt = SOME preFn
        },
        isInjectiveOpt = SOME isInj,
        isSurjectiveOpt = SOME isSurj,
        kernelGensOpt = SOME kerGens,
        imageGensOpt = SOME (List.tabulate (mSrc, fn i => Vector.sub (imgVec, i)))
      }
    end

  (* ---- Canonical upper-triangular row-HNF modulo diagonal `invs` ---- *)

  fun rowHnfModId (rows : IntInf.int vector list, invVec : IntInf.int vector) : IntInf.int vector vector =
    let
      val k = Vector.length invVec
    in
      if k = 0 then Vector.fromList []
      else
        let
          val rowsVec = Vector.fromList rows
          val m = Vector.length rowsVec
          val totalRows = k + m
          val mat =
            Array.tabulate (totalRows, fn i =>
              if i < k then
                Array.tabulate (k, fn j => if i = j then Vector.sub (invVec, i) else zeroI)
              else
                let val rv = Vector.sub (rowsVec, i - k)
                in Array.tabulate (k, fn j => IntInf.mod (Vector.sub (rv, j), Vector.sub (invVec, j))) end)

          fun combineRows (pivR : int, othR : int, col : int) : unit =
            let
              val rPiv = Array.sub (mat, pivR)
              val rOth = Array.sub (mat, othR)
              val a = Array.sub (rPiv, col)
              val b = Array.sub (rOth, col)
            in
              if b = zeroI then ()
              else
                let
                  val {g, u, v} = extGcd (a, b)
                  val qA = IntInf.quot (a, g)
                  val qB = IntInf.quot (b, g)
                  fun updCol j =
                    if j >= k then ()
                    else if j = col then
                      (Array.update (rPiv, j, g);
                       Array.update (rOth, j, zeroI);
                       updCol (j + 1))
                    else
                      let
                        val dj = Vector.sub (invVec, j)
                        val xj = Array.sub (rPiv, j)
                        val yj = Array.sub (rOth, j)
                        val xj' = IntInf.mod (IntInf.+ (IntInf.* (u, xj), IntInf.* (v, yj)), dj)
                        val yj' = IntInf.mod (IntInf.- (IntInf.* (qA, yj), IntInf.* (qB, xj)), dj)
                      in
                        Array.update (rPiv, j, xj');
                        Array.update (rOth, j, yj');
                        updCol (j + 1)
                      end
                in
                  updCol col
                end
            end

          fun elimCol c =
            if c >= k then ()
            else
              let
                fun loopR r =
                  if r >= totalRows then ()
                  else (combineRows (c, r, c); loopR (r + 1))
              in
                loopR (c + 1);
                elimCol (c + 1)
              end
          val () = elimCol 0

          fun reduceAbove i =
            if i < 0 then ()
            else
              let
                val ri = Array.sub (mat, i)
                fun stepJ j =
                  if j >= k then ()
                  else
                    let
                      val rj = Array.sub (mat, j)
                      val diag = Array.sub (rj, j)
                      val v = Array.sub (ri, j)
                      val q = IntInf.div (v, diag)
                      fun subCols col =
                        if col >= k then ()
                        else
                          (Array.update (ri, col, IntInf.- (Array.sub (ri, col), IntInf.* (q, Array.sub (rj, col))));
                           subCols (col + 1))
                    in
                      if q <> zeroI then subCols j else ();
                      stepJ (j + 1)
                    end
              in
                stepJ (i + 1);
                reduceAbove (i - 1)
              end
          val () = reduceAbove (k - 2)
        in
          Vector.tabulate (k, fn i => Array.vector (Array.sub (mat, i)))
        end
    end

  fun hnfRowIndex (hnf : IntInf.int vector vector) : IntInf.int =
    let
      val k = Vector.length hnf
      fun go (i, acc) =
        if i >= k then acc
        else go (i + 1, IntInf.* (acc, Vector.sub (Vector.sub (hnf, i), i)))
    in
      go (0, oneI)
    end

  fun identityHnf (k : int) : IntInf.int vector vector =
    Vector.tabulate (k, fn i =>
      Vector.tabulate (k, fn j => if i = j then oneI else zeroI))

  fun reverseVec (v : IntInf.int vector) : IntInf.int vector =
    let val n = Vector.length v
    in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

  (* ---- Subgroup lattice enumeration (Sylow + Birkhoff, internal descending coords, converted to ascending row-HNF) ---- *)

  fun enumPSubgroups (p : IntInf.int, lVec : int vector, wMin : int, wMax : int)
      : (IntInf.int * IntInf.int vector list) list =
    let
      val l = Vector.length lVec
      val maxExp = Vector.sub (lVec, 0)
      val powTbl = Vector.tabulate (maxExp + 1, fn e => powInt (p, e))
      fun powP e = Vector.sub (powTbl, e)
      val wG = Vector.foldl (op +) 0 lVec

      fun enumTypes (i : int, maxPrev : int, wCur : int, mRev : int list, acc : int list list) : int list list =
        if i >= l then
          if wCur >= wMin andalso wCur <= wMax then List.rev mRev :: acc else acc
        else
          let
            val acc0 =
              if wCur >= wMin andalso wCur <= wMax then List.rev mRev :: acc else acc
            val hi = Int.min (maxPrev, Vector.sub (lVec, i))
            fun tryM (m, a) =
              if m > hi then a
              else if wCur + m > wMax then a
              else tryM (m + 1, enumTypes (i + 1, m, wCur + m, m :: mRev, a))
          in
            tryM (1, acc0)
          end

      val types = enumTypes (0, maxExp, 0, [], [])

      fun enumForType (mList : int list, accOut : (IntInf.int * IntInf.int vector list) list)
          : (IntInf.int * IntInf.int vector list) list =
        let
          val mVec = Vector.fromList mList
          val t = Vector.length mVec
          val wM = Vector.foldl (op +) 0 mVec
          val idxP = powInt (p, wG - wM)
        in
          if t = 0 then
            (idxP, []) :: accOut
          else if l = 1 then
            (idxP, [Vector.fromList [powP (Vector.sub (lVec, 0) - Vector.sub (mVec, 0))]]) :: accOut
          else
            let
              val maxC = Vector.tabulate (t, fn i =>
                let
                  val mi = Vector.sub (mVec, i)
                  fun scan r =
                    if r >= l then r
                    else if mi > Vector.sub (lVec, r) then r
                    else scan (r + 1)
                in
                  scan 0 - 1
                end)

              val cArr = Array.array (l, 0)
              val avail = Array.array (l, true)

              fun runColSelection (outAcc : (IntInf.int * IntInf.int vector list) list) =
                let
                  fun fillRem (pos, idx) =
                    if idx >= l then ()
                    else if Array.sub (avail, idx) then
                      (Array.update (cArr, pos, idx); fillRem (pos + 1, idx + 1))
                    else
                      fillRem (pos, idx + 1)
                  val () = fillRem (t, 0)
                  val cVec = Array.vector cArr

                  val pairs =
                    let
                      fun buildI (i, acc) =
                        if i >= t then List.rev acc
                        else
                          let
                            val mi = Vector.sub (mVec, i)
                            val ci = Vector.sub (cVec, i)
                            fun buildR (r, a) =
                              if r >= l then a
                              else
                                let
                                  val mr = if r < t then Vector.sub (mVec, r) else 0
                                  val cr = Vector.sub (cVec, r)
                                  val lcr = Vector.sub (lVec, cr)
                                  val expBound =
                                    if cr < ci then mi - mr - 1
                                    else if lcr < mi then lcr - mr
                                    else mi - mr
                                in
                                  buildR (r + 1, (i, r, powP expBound) :: a)
                                end
                          in
                            buildI (i + 1, buildR (i + 1, acc))
                          end
                    in
                      buildI (0, [])
                    end

                  val nParams = List.length pairs
                  val pairVec = Vector.fromList pairs
                  val gArr = Array.array (nParams, zeroI)

                  fun emitCurrent () : IntInf.int vector list =
                    let
                      val genMat = Array.tabulate (t, fn _ => Array.array (l, zeroI))
                      fun fillRow i =
                        if i >= t then ()
                        else
                          let
                            val row = Array.sub (genMat, i)
                            val ci = Vector.sub (cVec, i)
                            val mi = Vector.sub (mVec, i)
                          in
                            Array.update (row, ci, powP (Vector.sub (lVec, ci) - mi));
                            fillRow (i + 1)
                          end
                      val () = fillRow 0
                      fun fillParams k =
                        if k >= nParams then ()
                        else
                          let
                            val (i, r, _) = Vector.sub (pairVec, k)
                            val gVal = Array.sub (gArr, k)
                            val ci = Vector.sub (cVec, i)
                            val cr = Vector.sub (cVec, r)
                            val mi = Vector.sub (mVec, i)
                            val d = Vector.sub (lVec, cr) - mi
                            val entry =
                              if cr < ci then IntInf.* (gVal, powP (d + 1))
                              else if d > 0 then IntInf.* (gVal, powP d)
                              else gVal
                          in
                            Array.update (Array.sub (genMat, i), cr, entry);
                            fillParams (k + 1)
                          end
                      val () = fillParams 0
                    in
                      List.tabulate (t, fn i => Array.vector (Array.sub (genMat, i)))
                    end

                  fun iterParams (k : int, acc : (IntInf.int * IntInf.int vector list) list) =
                    if k >= nParams then
                      (idxP, emitCurrent ()) :: acc
                    else
                      let
                        val (_, _, lim) = Vector.sub (pairVec, k)
                        fun loopVal (v : IntInf.int, a) =
                          if IntInf.>= (v, lim) then a
                          else
                            (Array.update (gArr, k, v);
                             loopVal (IntInf.+ (v, oneI), iterParams (k + 1, a)))
                      in
                        loopVal (zeroI, acc)
                      end
                in
                  iterParams (0, outAcc)
                end

              fun chooseCols (r : int, acc) =
                if r >= t then runColSelection acc
                else
                  let
                    val startJ =
                      if r > 0 andalso Vector.sub (mVec, r - 1) = Vector.sub (mVec, r) then
                        Array.sub (cArr, r - 1) + 1
                      else 0
                    val hi = Vector.sub (maxC, r)
                    fun tryJ (j, a) =
                      if j > hi then a
                      else if Array.sub (avail, j) then
                        let
                          val () = Array.update (cArr, r, j)
                          val () = Array.update (avail, j, false)
                          val a' = chooseCols (r + 1, a)
                          val () = Array.update (avail, j, true)
                        in
                          tryJ (j + 1, a')
                        end
                      else
                        tryJ (j + 1, a)
                  in
                    tryJ (startJ, acc)
                  end
            in
              chooseCols (0, accOut)
            end
        end
    in
      List.foldl enumForType [] types
    end

  (* Enumerate subgroups of descending-modulus group `descList`, returning `(index, generatorRowsInDescCoords)`. *)
  fun enumSubgroupsDesc (descList : IntInf.int list, boundOpt : IntInf.int option, exactIndex : bool)
      : (IntInf.int * IntInf.int vector list) list =
    case descList of
      [] =>
        if exactIndex then
          case boundOpt of
            SOME b => if b = oneI then [(oneI, [])] else []
          | NONE => []
        else
          [(oneI, [])]
    | d1 :: _ =>
        let
          val k = List.length descList
          val descVec = Vector.fromList descList
          val primes = distinctPrimes d1
          fun pRank p =
            let
              fun go ([], acc) = acc
                | go (d :: ds, acc) =
                    let val (v, _) = pVal (d, p)
                    in if v > 0 then go (ds, v :: acc) else List.rev acc end
            in
              List.rev (go (descList, []))
            end
          val (bestP, bestL) =
            case primes of
              [] => (twoI, [])
            | p0 :: ps =>
                let val l0 = pRank p0
                in
                  List.foldl
                    (fn (p, (bp, bl)) =>
                      let val lp = pRank p
                      in if List.length lp > List.length bl then (p, lp) else (bp, bl) end)
                    (p0, l0) ps
                end
          val lVec = Vector.fromList bestL
          val lLen = Vector.length lVec
          val wG = Vector.foldl (op +) 0 lVec

          val (wMin, wMax) =
            case (exactIndex, boundOpt) of
              (true, SOME b) =>
                let
                  val (vpB, _) = pVal (b, bestP)
                  val wTarget = wG - vpB
                in
                  (wTarget, wTarget)
                end
            | (false, SOME b) =>
                let
                  fun maxW (w, pw) =
                    if w >= wG then wG
                    else
                      let val pw' = IntInf.* (pw, bestP)
                      in if IntInf.> (pw', b) then w else maxW (w + 1, pw') end
                  val maxAllowedDiff = maxW (0, oneI)
                in
                  (wG - maxAllowedDiff, wG)
                end
            | _ => (0, wG)

          val pSubs =
            if wMin > wMax orelse wMax < 0 then []
            else enumPSubgroups (bestP, lVec, Int.max (0, wMin), Int.min (wG, wMax))

          fun padToK (rows : IntInf.int vector list, srcLen : int) : IntInf.int vector list =
            if srcLen = k then rows
            else
              List.map
                (fn r => Vector.tabulate (k, fn i => if i < srcLen then Vector.sub (r, i) else zeroI))
                rows
        in
          if List.length primes <= 1 then
            List.map (fn (idx, rows) => (idx, padToK (rows, lLen))) pSubs
          else
            let
              val expoP = powInt (bestP, Vector.sub (lVec, 0))
              val descIAll =
                List.tabulate (k, fn i =>
                  let
                    val d = Vector.sub (descVec, i)
                    val vi = if i < lLen then Vector.sub (lVec, i) else 0
                  in
                    IntInf.quot (d, powInt (bestP, vi))
                  end)
              val descI = List.filter (fn x => IntInf.> (x, oneI)) descIAll
              val rI = List.length descI
              val expoI = case descI of [] => oneI | x :: _ => x
              val bIOpt =
                case (exactIndex, boundOpt) of
                  (true, SOME b) =>
                    let val (_, bRem) = pVal (b, bestP)
                    in SOME bRem end
                | (_, opt) => opt
              val subIList = enumSubgroupsDesc (descI, bIOpt, exactIndex)

              fun combine ((idxP, rowsP), acc) =
                let
                  val rowsPLifted =
                    List.map (Vector.map (fn x => IntInf.* (x, expoI))) (padToK (rowsP, lLen))
                in
                  List.foldl
                    (fn ((idxI, rowsI), a) =>
                      let
                        val totalIdx = IntInf.* (idxP, idxI)
                        val ok =
                          case boundOpt of
                            NONE => true
                          | SOME b =>
                              if exactIndex then totalIdx = b
                              else IntInf.<= (totalIdx, b)
                      in
                        if not ok then a
                        else
                          let
                            val rowsILifted =
                              List.map (Vector.map (fn x => IntInf.* (x, expoP))) (padToK (rowsI, rI))
                          in
                            (totalIdx, rowsPLifted @ rowsILifted) :: a
                          end
                      end)
                    acc subIList
                end
            in
              List.foldl combine [] pSubs
            end
        end

  fun subgroupList ({bound, exactIndex} : {bound : IntInf.int option, exactIndex : bool}) (g : t) : subgroup list =
    let
      val () = validateFiniteGroup ("AbelianGroup.subgroupList", g)
      val () =
        case bound of
          SOME b =>
            if IntInf.<= (b, zeroI) then
              MathError.raiseError (MathError.Domain, "AbelianGroup.subgroupList", "bound must be >= 1")
            else ()
        | NONE =>
            if exactIndex then
              MathError.raiseError (MathError.Domain, "AbelianGroup.subgroupList", "exactIndex requires SOME bound")
            else ()
      val invsOrig = #invariants g
      val origRank = List.length invsOrig
      val invVecOrig = Vector.fromList invsOrig
      val ordG = List.foldl IntInf.* oneI invsOrig
      val descAll = List.rev invsOrig

      (* Convert generator rows in reduced descending coordinates back into ascending row-HNF in `g`. *)
      fun finish (redDesc : IntInf.int list, raw : (IntInf.int * IntInf.int vector list) list) : subgroup list =
        let
          val redLen = List.length redDesc
          fun liftRow (rv : IntInf.int vector) : IntInf.int vector =
            let
              (* rv has length redLen in descending order; pad to origRank in descending order, then reverse to ascending *)
              val paddedDesc =
                Vector.tabulate (origRank, fn i => if i < redLen then Vector.sub (rv, i) else zeroI)
            in
              reverseVec paddedDesc
            end
        in
          List.map
            (fn (idx, genRows) =>
              let
                (* When moduli were reduced (d_i -> d'_i), we must also include multiples of d'_i * e_i so the
                   lifted subgroup contains all elements in the reduced quotient kernel! Wait: for exactIndex/bound
                   with d'_i | d_i, any subgroup of index dividing b contains d'_i * e_i automatically! *)
                val redAscVec = Vector.fromList (List.rev (redDesc @ List.tabulate (origRank - redLen, fn _ => oneI)))
                val redModRows =
                  List.tabulate (origRank, fn i =>
                    Vector.tabulate (origRank, fn j => if i = j then Vector.sub (redAscVec, i) else zeroI))
                val ascRows = List.map liftRow genRows @ redModRows
                val hnf = rowHnfModId (ascRows, invVecOrig)
              in
                {index = SOME idx, hnfRows = hnf}
              end)
            raw
        end
    in
      case (exactIndex, bound) of
        (true, SOME b) =>
          if IntInf.rem (ordG, b) <> zeroI then []
          else
            let
              val descRed = List.filter (fn d => IntInf.> (d, oneI)) (List.map (fn d => gcdInf (d, b)) descAll)
              val raw = enumSubgroupsDesc (descRed, SOME b, true)
            in
              finish (descRed, raw)
            end
      | (false, SOME b) =>
          if b = oneI then
            [{index = SOME oneI, hnfRows = identityHnf origRank}]
          else
            let
              val descRed =
                case descAll of
                  [] => []
                | d1 :: _ =>
                    let
                      val ps = distinctPrimes d1
                      val bigPs = List.filter (fn p => IntInf.> (p, b)) ps
                      fun stripBig d =
                        List.foldl (fn (p, acc) => #2 (pVal (acc, p))) d bigPs
                    in
                      List.filter (fn d => IntInf.> (d, oneI)) (List.map stripBig descAll)
                    end
              val raw = enumSubgroupsDesc (descRed, SOME b, false)
            in
              finish (descRed, raw)
            end
      | _ =>
          let
            val descNonTriv = List.filter (fn d => IntInf.> (d, oneI)) descAll
            val raw = enumSubgroupsDesc (descNonTriv, NONE, false)
          in
            finish (descNonTriv, raw)
          end
    end

  (* ---- Pontryagin dual character operations (finite groups) ---- *)

  fun checkCharLen (oper : string, g : t, c : char_elem) : unit =
    let
      val () = validateFiniteGroup (oper, g)
    in
      if List.length (#invariants g) <> List.length c then
        MathError.raiseError
          (MathError.DimensionMismatch, oper,
           "character length does not match group rank")
      else ()
    end

  fun charMul (g : t, c1 : char_elem, c2 : char_elem) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charMul", g, c1)
      val () = checkCharLen ("AbelianGroup.charMul", g, c2)
      fun go ([], [], []) = []
        | go (d :: ds, a :: xs, b :: ys) = IntInf.mod (IntInf.+ (a, b), d) :: go (ds, xs, ys)
        | go _ = []
    in
      go (#invariants g, c1, c2)
    end

  fun charDiv (g : t, c1 : char_elem, c2 : char_elem) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charDiv", g, c1)
      val () = checkCharLen ("AbelianGroup.charDiv", g, c2)
      fun go ([], [], []) = []
        | go (d :: ds, a :: xs, b :: ys) = IntInf.mod (IntInf.- (a, b), d) :: go (ds, xs, ys)
        | go _ = []
    in
      go (#invariants g, c1, c2)
    end

  fun charConj (g : t, c : char_elem) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charConj", g, c)
      fun go ([], []) = []
        | go (d :: ds, a :: xs) = IntInf.mod (IntInf.~ a, d) :: go (ds, xs)
        | go _ = []
    in
      go (#invariants g, c)
    end

  fun charPow (g : t, c : char_elem, k : IntInf.int) : char_elem =
    let
      val () = checkCharLen ("AbelianGroup.charPow", g, c)
      fun go ([], []) = []
        | go (d :: ds, a :: xs) = IntInf.mod (IntInf.* (a, k), d) :: go (ds, xs)
        | go _ = []
    in
      go (#invariants g, c)
    end

  fun charOrder (g : t, c : char_elem) : IntInf.int =
    let
      val () = checkCharLen ("AbelianGroup.charOrder", g, c)
      fun go ([], [], acc) = acc
        | go (d :: ds, a :: xs, acc) =
            let
              val a0 = IntInf.mod (a, d)
            in
              if a0 = zeroI then go (ds, xs, acc)
              else
                let
                  val g0 = gcdInf (d, a0)
                  val ordI = IntInf.quot (d, g0)
                in
                  go (ds, xs, lcmInf (acc, ordI))
                end
            end
        | go _ = oneI
    in
      go (#invariants g, c, oneI)
    end

  fun normalizeChar (g : t, c : char_elem) : IntInf.int * IntInf.int list =
    case #invariants g of
      [] => (oneI, [])
    | invs =>
        let
          val expAll = List.foldl lcmInf oneI invs
          val scaled =
            ListPair.map (fn (d, a) => IntInf.* (IntInf.mod (a, d), IntInf.quot (expAll, d))) (invs, c)
          val gAll = List.foldl gcdInf expAll scaled
          val ord = IntInf.quot (expAll, gAll)
          val reduced = List.map (fn x => IntInf.mod (IntInf.quot (x, gAll), ord)) scaled
        in
          (ord, reduced)
        end

  fun charKer (g : t, c : char_elem) : subgroup =
    let
      val () = checkCharLen ("AbelianGroup.charKer", g, c)
      val invs = #invariants g
      val k = List.length invs
    in
      if k = 0 then {index = SOME oneI, hnfRows = Vector.fromList []}
      else
        let
          val invVec = Vector.fromList invs
          val (ord, aList) = normalizeChar (g, c)
          val colArr = Array.fromList (aList @ [ord])
          val uRows = Array.tabulate (k + 1, fn i =>
            Array.tabulate (k, fn j => if i = j then oneI else zeroI))

          fun reduceLoop i =
            if i >= k then ()
            else
              let
                val x = Array.sub (colArr, i)
              in
                if x = zeroI then reduceLoop (i + 1)
                else
                  let
                    val y = Array.sub (colArr, k)
                    val {g = gg, u, v} = extGcd (x, y)
                    val qX = IntInf.quot (x, gg)
                    val qY = IntInf.quot (y, gg)
                    val rowI = Array.sub (uRows, i)
                    val rowK = Array.sub (uRows, k)
                    fun upd j =
                      if j >= k then ()
                      else
                        let
                          val dj = Vector.sub (invVec, j)
                          val ri = Array.sub (rowI, j)
                          val rk = Array.sub (rowK, j)
                        in
                          Array.update (rowI, j, IntInf.mod (IntInf.- (IntInf.* (qY, ri), IntInf.* (qX, rk)), dj));
                          Array.update (rowK, j, IntInf.mod (IntInf.+ (IntInf.* (u, ri), IntInf.* (v, rk)), dj));
                          upd (j + 1)
                        end
                  in
                    Array.update (colArr, i, zeroI);
                    Array.update (colArr, k, gg);
                    upd 0;
                    reduceLoop (i + 1)
                  end
              end
          val () = reduceLoop 0
          val kerRows =
            List.tabulate (k, fn i => Array.vector (Array.sub (uRows, i)))
          val hnf = rowHnfModId (kerRows, invVec)
        in
          {index = SOME (hnfRowIndex hnf), hnfRows = hnf}
        end
    end

  fun charEvalRational (g : t, c : char_elem, x : IntInf.int list) : Rational.t =
    let
      val () = checkCharLen ("AbelianGroup.charEvalRational", g, c)
      val () =
        if List.length x <> List.length (#invariants g) then
          MathError.raiseError
            (MathError.DimensionMismatch, "AbelianGroup.charEvalRational",
             "element length does not match group rank")
        else ()
    in
      case #invariants g of
        [] => Rational.zero
      | _ =>
          let
            val (ord, aList) = normalizeChar (g, c)
            val dot =
              List.foldl
                (fn ((a, xi), acc) => IntInf.+ (acc, IntInf.* (a, xi)))
                zeroI (ListPair.zip (aList, x))
            val num = IntInf.mod (dot, ord)
          in
            Rational.make (num, ord)
          end
    end

  fun charGalois (g : t, c : char_elem) : char_elem list =
    let
      val ord = charOrder (g, c)
    in
      if ord = oneI then
        [List.map (fn _ => zeroI) (#invariants g)]
      else
        let
          fun loop (k : IntInf.int, acc : char_elem list) =
            if IntInf.>= (k, ord) then List.rev acc
            else if gcdInf (k, ord) = oneI then
              loop (IntInf.+ (k, oneI), charPow (g, c, k) :: acc)
            else
              loop (IntInf.+ (k, oneI), acc)
        in
          loop (oneI, [])
        end
    end
end
