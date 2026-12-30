(* Finite incidence structures, t-(v, k, lambda) block designs, Steiner and
   Witt designs, difference sets, derived/residual/dual constructions,
   resolutions, incidence/block graphs, and nauty automorphism groups.

   Implements: DESIGN *)
structure Design :> DESIGN =
struct
  datatype t = D of {
    v : int,
    blocks : int list list
  }

  type design_params = {
    t : int,
    v : int,
    k : int,
    lambda : int
  }

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  (* ---- General sorting and comparison helpers ---- *)

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

  fun cmpBlockList ([], []) = EQUAL
    | cmpBlockList ([], _) = LESS
    | cmpBlockList (_, []) = GREATER
    | cmpBlockList (a :: sa, b :: sb) =
        case cmpIntList (a, b) of
          EQUAL => cmpBlockList (sa, sb)
        | ord => ord

  structure BlockMap = OrdMapFn (struct
    type ord_key = int list
    val compare = cmpIntList
  end)

  structure BlockSet = OrdSetFn (struct
    type ord_key = int list
    val compare = cmpIntList
  end)

  fun sortUniqueInts (xs : int list) : int list =
    let
      val sorted = ListSort.sort Int.compare xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, prev :: acc) =
            if x = prev then dedup (rest, prev :: acc)
            else dedup (rest, x :: prev :: acc)
    in
      dedup (sorted, [])
    end

  fun validatePoint (oper : string, v : int, p : int) : unit =
    if p < 1 orelse p > v then
      MathError.raiseError
        (MathError.Domain, oper,
         "point " ^ Int.toString p ^ " out of range 1.." ^ Int.toString v)
    else ()

  fun normalizeBlock (oper : string, v : int, blk : int list) : int list =
    let
      val () = List.app (fn p => validatePoint (oper, v, p)) blk
    in
      sortUniqueInts blk
    end

  (* ---- Construction ---- *)

  fun fromBlocks (v : int, blks : int list list) : t =
    if v < 0 then
      MathError.raiseError (MathError.Domain, "Design.fromBlocks", "v must be >= 0")
    else
      D {v = v, blocks = List.map (fn b => normalizeBlock ("Design.fromBlocks", v, b)) blks}

  fun fromIncidenceMatrix (m : IntMat.t) : t =
    let
      val v = IntMat.rows m
      val b = IntMat.cols m
      val z0 = IntInf.fromInt 0
      val z1 = IntInf.fromInt 1
      fun colBlock j =
        let
          fun loop (i, acc) =
            if i < 0 then acc
            else
              let val x = IntMat.sub (m, i, j)
              in
                if x = z0 then loop (i - 1, acc)
                else if x = z1 then loop (i - 1, (i + 1) :: acc)
                else
                  MathError.raiseError
                    (MathError.Domain, "Design.fromIncidenceMatrix",
                     "incidence matrix entries must be 0 or 1")
              end
        in
          loop (v - 1, [])
        end
    in
      D {v = v, blocks = List.tabulate (b, colBlock)}
    end

  fun differenceSet {modulus : int, blocks = baseBlocks : int list list} : t =
    let
      val oper = "Design.differenceSet"
      val () =
        if modulus <= 0 then
          MathError.raiseError (MathError.Domain, oper, "modulus must be > 0")
        else ()
      val totalCap = IntInf.* (IntInf.fromInt modulus, IntInf.fromInt (List.length baseBlocks))
      val () =
        if IntInf.> (totalCap, IntInf.fromInt (#maxIters MathBudget.default)) then
          MathError.raiseError (MathError.Budget, oper, "developed block count exceeds budget")
        else ()
      fun developBase (base : int list) : int list list =
        let
          fun step (s, seen, revAcc) =
            if s >= modulus then List.rev revAcc
            else
              let
                val shifted = sortUniqueInts (List.map (fn x => ((x + s) mod modulus) + 1) base)
              in
                if BlockSet.member (seen, shifted) then
                  step (s + 1, seen, revAcc)
                else
                  step (s + 1, BlockSet.add (seen, shifted), shifted :: revAcc)
              end
        in
          step (0, BlockSet.empty, [])
        end
      val allBlocks = List.concat (List.map developBase baseBlocks)
    in
      D {v = modulus, blocks = allBlocks}
    end

  (* Bose (v = 6k + 3) and Skolem (v = 6k + 1) constructions for STS(v). *)
  fun steinerTriple (v : int) : t =
    let
      val oper = "Design.steinerTriple"
    in
      if v < 1 orelse (v mod 6 <> 1 andalso v mod 6 <> 3) then
        MathError.raiseError (MathError.Domain, oper, "v must be >= 1 and congruent to 1 or 3 mod 6")
      else if v > 255 then
        MathError.raiseError (MathError.Budget, oper, "v exceeds STS construction budget (max 255)")
      else if v = 1 then
        D {v = 1, blocks = []}
      else if v = 3 then
        D {v = 3, blocks = [[1, 2, 3]]}
      else if v mod 6 = 3 then
        (* Bose construction: m = v / 3 is odd; points are (x, i) -> i * m + x + 1. *)
        let
          val m = v div 3
          val half = (m + 1) div 2
          fun pt (x, i) = i * m + x + 1
          fun qOp (x, y) = ((x + y) * half) mod m
          val type1 =
            List.tabulate (m, fn x => sortUniqueInts [pt (x, 0), pt (x, 1), pt (x, 2)])
          fun buildPairs (x, y, acc) =
            if x >= m then List.rev acc
            else if y >= m then buildPairs (x + 1, x + 2, acc)
            else
              let
                val z = qOp (x, y)
                val b0 = sortUniqueInts [pt (x, 0), pt (y, 0), pt (z, 1)]
                val b1 = sortUniqueInts [pt (x, 1), pt (y, 1), pt (z, 2)]
                val b2 = sortUniqueInts [pt (x, 2), pt (y, 2), pt (z, 0)]
              in
                buildPairs (x, y + 1, b2 :: b1 :: b0 :: acc)
              end
        in
          D {v = v, blocks = type1 @ buildPairs (0, 1, [])}
        end
      else
        (* Skolem construction: v = 6k + 1, m = 2k even; points (x, i) + inf = v. *)
        let
          val k = (v - 1) div 6
          val m = 2 * k
          val infPt = v
          fun pt (x, i) = i * m + x + 1
          fun qOp (x, y) =
            let val s = (x + y) mod m
            in
              if s mod 2 = 0 then s div 2
              else k + ((s - 1) div 2)
            end
          val type1 =
            List.tabulate (k, fn x => sortUniqueInts [pt (x, 0), pt (x, 1), pt (x, 2)])
          fun buildType2 (x, acc) =
            if x >= k then List.rev acc
            else
              let
                val b0 = sortUniqueInts [infPt, pt (x + k, 0), pt (x, 1)]
                val b1 = sortUniqueInts [infPt, pt (x + k, 1), pt (x, 2)]
                val b2 = sortUniqueInts [infPt, pt (x + k, 2), pt (x, 0)]
              in
                buildType2 (x + 1, b2 :: b1 :: b0 :: acc)
              end
          fun buildType3 (x, y, acc) =
            if x >= m then List.rev acc
            else if y >= m then buildType3 (x + 1, x + 2, acc)
            else
              let
                val z = qOp (x, y)
                val b0 = sortUniqueInts [pt (x, 0), pt (y, 0), pt (z, 1)]
                val b1 = sortUniqueInts [pt (x, 1), pt (y, 1), pt (z, 2)]
                val b2 = sortUniqueInts [pt (x, 2), pt (y, 2), pt (z, 0)]
              in
                buildType3 (x, y + 1, b2 :: b1 :: b0 :: acc)
              end
        in
          D {v = v, blocks = type1 @ buildType2 (0, []) @ buildType3 (0, 1, [])}
        end
    end

  (* Derived design helper needed early for Witt constructions. *)
  fun derived (D {v, blocks = blks} : t, p : int) : t =
    let
      val () = validatePoint ("Design.derived", v, p)
      fun shiftPt q = if q < p then q else q - 1
      fun filterBlock (b : int list, acc : int list list) : int list list =
        let
          fun split ([], found, revRest) =
                if found then List.rev revRest :: acc else acc
            | split (x :: xs, found, revRest) =
                if x = p then split (xs, true, revRest)
                else split (xs, found, shiftPt x :: revRest)
        in
          split (b, false, [])
        end
    in
      D {v = v - 1, blocks = List.rev (List.foldl filterBlock [] blks)}
    end

  (* S(5, 6, 12) from weight-6 supports of the extended ternary Golay code G_12. *)
  fun buildWitt12 () : t =
    let
      (* Generator matrix G = [I_6 | A_6] over F_3 where A_6 is bordered Paley_5. *)
      val genRows : int vector vector =
        Vector.fromList [
          Vector.fromList [1, 0, 0, 0, 0, 0,  0, 1, 1, 1, 1, 1],
          Vector.fromList [0, 1, 0, 0, 0, 0,  1, 0, 1, 2, 2, 1],
          Vector.fromList [0, 0, 1, 0, 0, 0,  1, 1, 0, 1, 2, 2],
          Vector.fromList [0, 0, 0, 1, 0, 0,  1, 2, 1, 0, 1, 2],
          Vector.fromList [0, 0, 0, 0, 1, 0,  1, 2, 2, 1, 0, 1],
          Vector.fromList [0, 0, 0, 0, 0, 1,  1, 1, 2, 2, 1, 0]
        ]
      fun decodeCoeffs (idx : int) : int vector =
        let
          fun go (r, q, acc) =
            if r >= 6 then Vector.fromList (List.rev acc)
            else go (r + 1, q div 3, (q mod 3) :: acc)
        in
          go (0, idx, [])
        end
      fun evalCodeword (cs : int vector) : int list * int =
        let
          fun colLoop (c, wt, revSupp) =
            if c >= 12 then (List.rev revSupp, wt)
            else
              let
                fun dot (r, acc) =
                  if r >= 6 then acc mod 3
                  else
                    let
                      val cr = Vector.sub (cs, r)
                      val g = Vector.sub (Vector.sub (genRows, r), c)
                    in
                      dot (r + 1, acc + cr * g)
                    end
                val entry = dot (0, 0)
              in
                if entry = 0 then colLoop (c + 1, wt, revSupp)
                else colLoop (c + 1, wt + 1, (c + 1) :: revSupp)
              end
        in
          colLoop (0, 0, [])
        end
      fun collect (idx, seen) =
        if idx >= 729 then BlockSet.toList seen
        else
          let
            val cs = decodeCoeffs idx
            val (supp, wt) = evalCodeword cs
          in
            if wt = 6 then collect (idx + 1, BlockSet.add (seen, supp))
            else collect (idx + 1, seen)
          end
    in
      D {v = 12, blocks = collect (1, BlockSet.empty)}
    end

  (* S(5, 8, 24) from weight-8 octads of the extended binary Golay code G_24. *)
  fun buildWitt24 () : t =
    let
      (* Quadratic residues mod 11 are {1, 3, 4, 5, 9}; complement S = {0, 2, 6, 7, 8, 10}. *)
      fun inS (d : int) : bool =
        let val r = d mod 11
        in r = 0 orelse r = 2 orelse r = 6 orelse r = 7 orelse r = 8 orelse r = 10 end
      fun bit (k : int) : Word.word = Word.<< (0w1, Word.fromInt k)
      (* Row r (0..11) of G = [I_12 | B_12] as a 24-bit word. *)
      val genWords : Word.word vector =
        Vector.tabulate (12, fn r =>
          let
            val leftPart = bit r
            val rightPart =
              if r = 0 then
                (* (0, 1, 1, ..., 1) in columns 12..23 *)
                let
                  fun mk (c, acc) =
                    if c >= 12 then acc
                    else mk (c + 1, Word.orb (acc, bit (12 + c)))
                in
                  mk (1, 0w0)
                end
              else
                let
                  val i = r - 1
                  fun mk (j, acc) =
                    if j >= 11 then acc
                    else if inS (j - i) then mk (j + 1, Word.orb (acc, bit (13 + j)))
                    else mk (j + 1, acc)
                in
                  mk (0, bit 12)
                end
          in
            Word.orb (leftPart, rightPart)
          end)
      fun popcount (w : Word.word) : int =
        let
          fun go (0w0, acc) = acc
            | go (x, acc) = go (Word.andb (x, x - 0w1), acc + 1)
        in
          go (w, 0)
        end
      fun wordToBlock (w : Word.word) : int list =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else if Word.andb (w, bit i) <> 0w0 then go (i - 1, (i + 1) :: acc)
            else go (i - 1, acc)
        in
          go (23, [])
        end
      fun collect (mask, acc) =
        if mask >= 4096 then ListSort.sort cmpIntList acc
        else
          let
            fun combine (r, m, cw) =
              if r >= 12 then cw
              else if (m mod 2) = 1 then
                combine (r + 1, m div 2, Word.xorb (cw, Vector.sub (genWords, r)))
              else
                combine (r + 1, m div 2, cw)
            val cw = combine (0, mask, 0w0)
          in
            if popcount cw = 8 then collect (mask + 1, wordToBlock cw :: acc)
            else collect (mask + 1, acc)
          end
    in
      D {v = 24, blocks = collect (1, [])}
    end

  fun wittDesign (n : int) : t =
    case n of
      12 => buildWitt12 ()
    | 11 => derived (buildWitt12 (), 12)
    | 10 => derived (derived (buildWitt12 (), 12), 11)
    | 9 => derived (derived (derived (buildWitt12 (), 12), 11), 10)
    | 24 => buildWitt24 ()
    | 23 => derived (buildWitt24 (), 24)
    | 22 => derived (derived (buildWitt24 (), 24), 23)
    | 21 => derived (derived (derived (buildWitt24 (), 24), 23), 22)
    | _ =>
        MathError.raiseError
          (MathError.Domain, "Design.wittDesign",
           "unsupported Witt design order " ^ Int.toString n
           ^ " (expected one of 9, 10, 11, 12, 21, 22, 23, 24)")

  (* Finite field element enumeration helper for PG(2, q) and AG(2, q). *)
  fun enumerateField (p : IntInf.int, deg : int) :
      FiniteField.field * FiniteField.elt vector * (FiniteField.elt -> int) =
    let
      val f = FiniteField.init (p, deg)
      val pInt = IntInf.toInt p
      val q = IntInf.toInt (FiniteField.order f)
      fun idxToCoeffs (idx : int) : IntInf.int vector =
        let
          fun go (k, rem, acc) =
            if k >= deg then Vector.fromList (List.rev acc)
            else go (k + 1, rem div pInt, IntInf.fromInt (rem mod pInt) :: acc)
        in
          go (0, idx, [])
        end
      val elts = Vector.tabulate (q, fn i => FiniteField.fromCoeffs (f, idxToCoeffs i))
      fun eltToIdx (x : FiniteField.elt) : int =
        let
          val cs = FiniteField.toCoeffs (f, x)
          val len = Vector.length cs
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, acc * pInt + IntInf.toInt (Vector.sub (cs, i)))
        in
          go (len - 1, 0)
        end
    in
      (f, elts, eltToIdx)
    end

  fun projectivePlane (q : int) : t =
    let
      val oper = "Design.projectivePlane"
      val (p, deg) =
        if q < 2 then
          MathError.raiseError (MathError.Domain, oper, "q must be a prime power >= 2")
        else
          case Prime.isPrimePower (IntInf.fromInt q) of
            SOME pd => pd
          | NONE =>
              MathError.raiseError (MathError.Domain, oper, "q must be a prime power")
      val () =
        if q > 47 then
          MathError.raiseError (MathError.Budget, oper, "projective plane order exceeds budget (max 47)")
        else ()
      val (f, elts, eltIdx) = enumerateField (p, deg)
      val zero = FiniteField.zero f
      val one = FiniteField.one f
      val v = q * q + q + 1
      fun pt1 (y, z) = 1 + eltIdx y * q + eltIdx z
      fun pt01 z = q * q + 1 + eltIdx z
      val pt001 = v
      (* Line (0, 0, 1): z = 0 *)
      val line001 =
        sortUniqueInts (pt01 zero :: List.tabulate (q, fn yi => pt1 (Vector.sub (elts, yi), zero)))
      (* Lines (0, 1, c): y + c*z = 0 *)
      val lines01 =
        List.tabulate (q, fn ci =>
          let
            val c = Vector.sub (elts, ci)
            val tailPt =
              if FiniteField.isZero c then pt001
              else pt01 (FiniteField.neg (f, FiniteField.inv (f, c)))
            val pts =
              List.tabulate (q, fn zi =>
                let
                  val z = Vector.sub (elts, zi)
                  val y = FiniteField.neg (f, FiniteField.mul (f, c, z))
                in
                  pt1 (y, z)
                end)
          in
            sortUniqueInts (tailPt :: pts)
          end)
      (* Lines (1, b, c): x + b*y + c*z = 0 *)
      val lines1 =
        List.concat (List.tabulate (q, fn bi =>
          let val b = Vector.sub (elts, bi)
          in
            List.tabulate (q, fn ci =>
              let val c = Vector.sub (elts, ci)
              in
                if FiniteField.isZero b andalso FiniteField.isZero c then
                  sortUniqueInts (pt001 :: List.tabulate (q, fn zi => pt01 (Vector.sub (elts, zi))))
                else if FiniteField.isZero b then
                  (* x + c*z = 0 with c <> 0 *)
                  let
                    val zVal = FiniteField.neg (f, FiniteField.inv (f, c))
                    val pts = List.tabulate (q, fn yi => pt1 (Vector.sub (elts, yi), zVal))
                  in
                    sortUniqueInts (pt01 zero :: pts)
                  end
                else
                  (* x + b*y + c*z = 0 with b <> 0 *)
                  let
                    val invB = FiniteField.inv (f, b)
                    val x0Pt =
                      if FiniteField.isZero c then pt001
                      else pt01 (FiniteField.neg (f, FiniteField.divF (f, b, c)))
                    val pts =
                      List.tabulate (q, fn zi =>
                        let
                          val z = Vector.sub (elts, zi)
                          val rhs = FiniteField.neg (f, FiniteField.add (f, one, FiniteField.mul (f, c, z)))
                          val y = FiniteField.mul (f, rhs, invB)
                        in
                          pt1 (y, z)
                        end)
                  in
                    sortUniqueInts (x0Pt :: pts)
                  end
              end)
          end))
    in
      D {v = v, blocks = line001 :: (lines01 @ lines1)}
    end

  fun affinePlane (q : int) : t =
    let
      val oper = "Design.affinePlane"
      val (p, deg) =
        if q < 2 then
          MathError.raiseError (MathError.Domain, oper, "q must be a prime power >= 2")
        else
          case Prime.isPrimePower (IntInf.fromInt q) of
            SOME pd => pd
          | NONE =>
              MathError.raiseError (MathError.Domain, oper, "q must be a prime power")
      val () =
        if q > 47 then
          MathError.raiseError (MathError.Budget, oper, "affine plane order exceeds budget (max 47)")
        else ()
      val (f, elts, eltIdx) = enumerateField (p, deg)
      fun pt (x, y) = 1 + eltIdx x * q + eltIdx y
      val verticals =
        List.tabulate (q, fn xi =>
          let val x = Vector.sub (elts, xi)
          in sortUniqueInts (List.tabulate (q, fn yi => pt (x, Vector.sub (elts, yi)))) end)
      val sloped =
        List.concat (List.tabulate (q, fn mi =>
          let val m = Vector.sub (elts, mi)
          in
            List.tabulate (q, fn bi =>
              let val b = Vector.sub (elts, bi)
              in
                sortUniqueInts (List.tabulate (q, fn xi =>
                  let
                    val x = Vector.sub (elts, xi)
                    val y = FiniteField.add (f, FiniteField.mul (f, m, x), b)
                  in
                    pt (x, y)
                  end))
              end)
          end))
    in
      D {v = q * q, blocks = verticals @ sloped}
    end

  (* ---- Inspection and t-design tests ---- *)

  fun numPoints (D {v, ...} : t) : int = v

  fun numBlocks (D {blocks = blks, ...} : t) : int = List.length blks

  fun blocks (D {blocks = blks, ...} : t) : int list list = blks

  fun blockSizes (D {blocks = blks, ...} : t) : int list = List.map List.length blks

  fun pointDegrees (D {v, blocks = blks} : t) : int list =
    let
      val deg = Array.array (v, 0)
      val () =
        List.app (fn blk =>
          List.app (fn p => Array.update (deg, p - 1, Array.sub (deg, p - 1) + 1)) blk) blks
    in
      List.tabulate (v, fn i => Array.sub (deg, i))
    end

  fun incidenceMatrix (D {v, blocks = blks} : t) : IntMat.t =
    let
      val b = List.length blks
      val () = MathBudget.checkMatrixDim (MathBudget.default, "Design.incidenceMatrix", v, b)
      val grid = Array.tabulate (v, fn _ => Array.array (b, IntInf.fromInt 0))
      val z1 = IntInf.fromInt 1
      fun fill (_, []) = ()
        | fill (j, blk :: rest) =
            (List.app (fn p => Array.update (Array.sub (grid, p - 1), j, z1)) blk;
             fill (j + 1, rest))
      val () = fill (0, blks)
    in
      IntMat.fromRows (Vector.tabulate (v, fn i => Array.vector (Array.sub (grid, i))))
    end

  fun isSimple (D {blocks = blks, ...} : t) : bool =
    let
      fun go ([], _) = true
        | go (b :: rest, seen) =
            if BlockSet.member (seen, b) then false
            else go (rest, BlockSet.add (seen, b))
    in
      go (blks, BlockSet.empty)
    end

  fun isUniform (D {blocks = blks, ...} : t) : int option =
    case blks of
      [] => NONE
    | b0 :: rest =>
        let
          val k = List.length b0
        in
          if List.all (fn b => List.length b = k) rest then SOME k else NONE
        end

  (* Build Pascal triangle of ints up to n x r (only called when C(v, t) fits safely). *)
  fun pascalTable (n : int, maxR : int) : int vector vector =
    let
      val arr = Array.tabulate (n + 1, fn _ => Array.array (maxR + 1, 0))
      fun fillRow i =
        if i > n then ()
        else
          let
            val row = Array.sub (arr, i)
            val () = Array.update (row, 0, 1)
            val lim = Int.min (i, maxR)
            fun fillCol j =
              if j > lim then ()
              else
                let
                  val prevRow = Array.sub (arr, i - 1)
                  val c = Array.sub (prevRow, j - 1) + Array.sub (prevRow, j)
                in
                  Array.update (row, j, c);
                  fillCol (j + 1)
                end
          in
            fillCol 1;
            fillRow (i + 1)
          end
      val () = fillRow 0
    in
      Vector.tabulate (n + 1, fn i => Array.vector (Array.sub (arr, i)))
    end

  fun isDesign (d as D {v, blocks = blks} : t, strength : int) : design_params option =
    let
      val oper = "Design.isDesign"
      val () =
        if strength < 0 then
          MathError.raiseError (MathError.Domain, oper, "strength must be >= 0")
        else ()
      val b = List.length blks
    in
      case isUniform d of
        NONE => NONE
      | SOME k =>
          if strength = 0 then
            SOME {t = 0, v = v, k = k, lambda = b}
          else if strength > k orelse k > v then
            NONE
          else
            let
              val num = IntInf.* (IntInf.fromInt b, Comb.binomial (IntInf.fromInt k, strength))
              val den = Comb.binomial (IntInf.fromInt v, strength)
            in
              if den = IntInf.fromInt 0 then NONE
              else
                let val (lamI, remI) = IntInf.divMod (num, den)
                in
                  if remI <> IntInf.fromInt 0 orelse IntInf.<= (lamI, IntInf.fromInt 0) then NONE
                  else
                    (* Check all intermediate divisibility conditions lambda_i *)
                    let
                      fun checkDiv i =
                        if i >= strength then true
                        else
                          let
                            val top = IntInf.* (lamI, Comb.binomial (IntInf.fromInt (v - i), strength - i))
                            val bot = Comb.binomial (IntInf.fromInt (k - i), strength - i)
                          in
                            IntInf.mod (top, bot) = IntInf.fromInt 0 andalso checkDiv (i + 1)
                          end
                    in
                      if not (checkDiv 1) then NONE
                      else if IntInf.> (den, IntInf.fromInt 2000000) then
                        MathError.raiseError
                          (MathError.Budget, oper,
                           "C(v, t) exceeds t-design verification table budget")
                      else
                        let
                          val numSubsets = IntInf.toInt den
                          val lam = IntInf.toInt lamI
                          val counts = Array.array (numSubsets, 0)
                          val bin = pascalTable (v, strength)
                          fun binAt (n, r) = Vector.sub (Vector.sub (bin, n), r)
                          (* Iterate all t-subsets of sorted block array and increment colex rank. *)
                          fun countBlock (blk : int list) : unit =
                            let
                              val vec = Vector.fromList blk
                              fun recSub (pos : int, chosen : int, rankAcc : int) : unit =
                                if chosen = strength then
                                  Array.update (counts, rankAcc, Array.sub (counts, rankAcc) + 1)
                                else if pos > k - (strength - chosen) then ()
                                else
                                  let
                                    val p0 = Vector.sub (vec, pos) - 1
                                    val rNext = rankAcc + binAt (p0, chosen + 1)
                                  in
                                    recSub (pos + 1, chosen + 1, rNext);
                                    recSub (pos + 1, chosen, rankAcc)
                                  end
                            in
                              recSub (0, 0, 0)
                            end
                          val () = List.app countBlock blks
                          fun allMatch i =
                            if i >= numSubsets then true
                            else Array.sub (counts, i) = lam andalso allMatch (i + 1)
                        in
                          if allMatch 0 then
                            SOME {t = strength, v = v, k = k, lambda = lam}
                          else NONE
                        end
                    end
                end
            end
    end

  fun isBalanced (d : t) : design_params option = isDesign (d, 2)

  fun isSymmetric (d : t) : bool =
    Option.isSome (isBalanced d) andalso numPoints d = numBlocks d

  fun isSteiner (d : t, strength : int) : bool =
    if strength < 1 then
      MathError.raiseError (MathError.Domain, "Design.isSteiner", "strength must be >= 1")
    else
      case isDesign (d, strength) of
        SOME {lambda, ...} => lambda = 1
      | NONE => false

  fun designParameters (d : t) : design_params option =
    case isDesign (d, 0) of
      NONE => NONE
    | SOME p0 =>
        let
          fun climb (tCur, best) =
            case isDesign (d, tCur) of
              SOME p => climb (tCur + 1, p)
            | NONE => best
        in
          SOME (climb (1, p0))
        end

  (* ---- Derived structures and associated graphs ---- *)

  fun dual (D {v, blocks = blks} : t) : t =
    let
      val b = List.length blks
      val revInc = Array.array (v, [] : int list)
      fun fill (_, []) = ()
        | fill (j, blk :: rest) =
            (List.app (fn p =>
               Array.update (revInc, p - 1, (j + 1) :: Array.sub (revInc, p - 1))) blk;
             fill (j + 1, rest))
      val () = fill (0, blks)
      val dualBlocks = List.tabulate (v, fn i => List.rev (Array.sub (revInc, i)))
    in
      D {v = b, blocks = dualBlocks}
    end

  fun complement (D {v, blocks = blks} : t) : t =
    let
      fun compBlock (blk : int list) : int list =
        let
          fun go (p, bs, revAcc) =
            if p > v then List.rev revAcc
            else
              case bs of
                [] => go (p + 1, [], p :: revAcc)
              | x :: xs =>
                  if x = p then go (p + 1, xs, revAcc)
                  else go (p + 1, bs, p :: revAcc)
        in
          go (1, blk, [])
        end
    in
      D {v = v, blocks = List.map compBlock blks}
    end

  fun residual (D {v, blocks = blks} : t, p : int) : t =
    let
      val () = validatePoint ("Design.residual", v, p)
      fun shiftPt q = if q < p then q else q - 1
      fun hasPt [] = false
        | hasPt (x :: xs) = if x = p then true else if x > p then false else hasPt xs
      val kept =
        List.foldr (fn (blk, acc) =>
          if hasPt blk then acc else (List.map shiftPt blk) :: acc) [] blks
    in
      D {v = v - 1, blocks = kept}
    end

  fun restriction (D {v, blocks = blks} : t, pts : int list) : t =
    let
      val () = List.app (fn p => validatePoint ("Design.restriction", v, p)) pts
      val sortedPts = sortUniqueInts pts
      val newV = List.length sortedPts
      val ptMap = Array.array (v, 0)
      fun fill (_, []) = ()
        | fill (idx, p :: rest) = (Array.update (ptMap, p - 1, idx); fill (idx + 1, rest))
      val () = fill (1, sortedPts)
      fun restrictBlock blk =
        let
          fun go ([], revAcc) = List.rev revAcc
            | go (p :: rest, revAcc) =
                let val np = Array.sub (ptMap, p - 1)
                in if np > 0 then go (rest, np :: revAcc) else go (rest, revAcc) end
        in
          go (blk, [])
        end
      val kept =
        List.foldr (fn (blk, acc) =>
          case restrictBlock blk of
            [] => acc
          | rb => rb :: acc) [] blks
    in
      D {v = newV, blocks = kept}
    end

  fun sortedIntersectNonEmpty ([], _) = false
    | sortedIntersectNonEmpty (_, []) = false
    | sortedIntersectNonEmpty (a :: sa, b :: sb) =
        if a = b then true
        else if a < b then sortedIntersectNonEmpty (sa, b :: sb)
        else sortedIntersectNonEmpty (a :: sa, sb)

  fun blockGraph (D {blocks = blks, ...} : t) : GraphCsr.t =
    let
      val vec = Vector.fromList blks
      val b = Vector.length vec
      fun build (i, j, acc) =
        if i >= b then List.rev acc
        else if j >= b then build (i + 1, i + 2, acc)
        else if sortedIntersectNonEmpty (Vector.sub (vec, i), Vector.sub (vec, j)) then
          build (i, j + 1, (i, j) :: acc)
        else
          build (i, j + 1, acc)
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = b,
        edges = build (0, 1, [])
      }
    end

  fun incidenceGraph (D {v, blocks = blks} : t) : GraphCsr.t =
    let
      val b = List.length blks
      fun collect (_, [], acc) = List.rev acc
        | collect (j, blk :: rest, acc) =
            let
              val acc' = List.foldl (fn (p, a) => (p - 1, v + j) :: a) acc blk
            in
              collect (j + 1, rest, acc')
            end
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = v + b,
        edges = collect (0, blks, [])
      }
    end

  fun pointGraph (D {v, blocks = blks} : t) : GraphCsr.t =
    let
      val adj = Array.tabulate (v, fn _ => Array.array (v, false))
      fun addBlock blk =
        let
          fun pairs [] = ()
            | pairs (p :: rest) =
                (List.app (fn q => Array.update (Array.sub (adj, p - 1), q - 1, true)) rest;
                 pairs rest)
        in
          pairs blk
        end
      val () = List.app addBlock blks
      fun collect (i, j, acc) =
        if i >= v then List.rev acc
        else if j >= v then collect (i + 1, i + 2, acc)
        else if Array.sub (Array.sub (adj, i), j) then collect (i, j + 1, (i, j) :: acc)
        else collect (i, j + 1, acc)
    in
      GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = v,
        edges = collect (0, 1, [])
      }
    end

  (* ---- Resolutions ---- *)

  fun enumerateParallelClassesRaw (oper : string, v : int, blks : int list vector, maxClasses : int)
      : (int list list * bool) =
    if v = 0 then ([[]], false)
    else
      let
        val m = Vector.length blks
        val stepLimit = #maxIters MathBudget.default
        val ptToBlksArr = Array.array (v, [] : int list)
        fun fillIdx bi =
          if bi >= m then ()
          else
            (List.app (fn p =>
               Array.update (ptToBlksArr, p - 1, bi :: Array.sub (ptToBlksArr, p - 1)))
               (Vector.sub (blks, bi));
             fillIdx (bi + 1))
        val () = fillIdx 0
        val ptToBlks = Vector.tabulate (v, fn i => Vector.fromList (List.rev (Array.sub (ptToBlksArr, i))))
        val covered = Array.array (v, false)
        val blocked = Array.array (m, 0)

        fun markBlock (bi : int, delta : int, covVal : bool) : unit =
          List.app (fn p =>
            let
              val p0 = p - 1
              val () = Array.update (covered, p0, covVal)
            in
              Vector.app (fn bj => Array.update (blocked, bj, Array.sub (blocked, bj) + delta))
                (Vector.sub (ptToBlks, p0))
            end) (Vector.sub (blks, bi))

        fun pickPoint () : int * int =
          let
            fun scan (p0, bestP, bestCnt) =
              if p0 >= v then (bestP, bestCnt)
              else if Array.sub (covered, p0) then scan (p0 + 1, bestP, bestCnt)
              else
                let
                  val bs = Vector.sub (ptToBlks, p0)
                  val cnt =
                    Vector.foldl (fn (bi, c) =>
                      if Array.sub (blocked, bi) = 0 then c + 1 else c) 0 bs
                in
                  if cnt = 0 then (p0, 0)
                  else if bestP < 0 orelse cnt < bestCnt then scan (p0 + 1, p0, cnt)
                  else scan (p0 + 1, bestP, bestCnt)
                end
          in
            scan (0, ~1, m + 1)
          end

        fun search (remPts : int, chosen : int list, steps : int, count : int, acc : int list list)
            : int * int * int list list * bool =
          if steps > stepLimit then
            MathError.raiseError (MathError.Budget, oper, "parallel class search exceeded iteration budget")
          else if remPts = 0 then
            let
              val cls = ListSort.sort Int.compare chosen
              val count' = count + 1
            in
              if count' > maxClasses then (steps, count, acc, true)
              else (steps, count', cls :: acc, false)
            end
          else
            let
              val (p0, cnt) = pickPoint ()
            in
              if p0 < 0 orelse cnt = 0 then (steps + 1, count, acc, false)
              else
                let
                  val cands = Vector.sub (ptToBlks, p0)
                  val nCands = Vector.length cands
                  fun tryIdx (ci, st, cntAcc, outAcc) =
                    if ci >= nCands then (st, cntAcc, outAcc, false)
                    else
                      let val bi = Vector.sub (cands, ci)
                      in
                        if Array.sub (blocked, bi) <> 0 then
                          tryIdx (ci + 1, st, cntAcc, outAcc)
                        else
                          let
                            val bLen = List.length (Vector.sub (blks, bi))
                            val () = markBlock (bi, 1, true)
                            val (st', cnt', out', trunc) =
                              search (remPts - bLen, bi :: chosen, st + 1, cntAcc, outAcc)
                            val () = markBlock (bi, ~1, false)
                          in
                            if trunc then (st', cnt', out', true)
                            else tryIdx (ci + 1, st', cnt', out')
                          end
                      end
                in
                  tryIdx (0, steps + 1, count, acc)
                end
            end
        val (_, _, classes, truncated) = search (v, [], 0, 0, [])
      in
        (List.rev classes, truncated)
      end

  fun parallelClasses (D {v, blocks = blks} : t) : int list list list =
    if v = 0 then [[]]
    else
      let
        (* Deduplicate non-empty blocks so each parallel class appears once. *)
        val uniqueNonEmpty =
          BlockSet.toList (List.foldl (fn (b, s) =>
            case b of [] => s | _ => BlockSet.add (s, b)) BlockSet.empty blks)
        val blkVec = Vector.fromList uniqueNonEmpty
        val maxCls = 100000
        val (idxClasses, truncated) =
          enumerateParallelClassesRaw ("Design.parallelClasses", v, blkVec, maxCls)
        val () =
          if truncated then
            MathError.raiseError
              (MathError.Budget, "Design.parallelClasses",
               "parallel class count exceeded budget (max " ^ Int.toString maxCls ^ ")")
          else ()
        val ptClasses =
          List.map (fn idxs =>
            ListSort.sort cmpIntList (List.map (fn i => Vector.sub (blkVec, i)) idxs)) idxClasses
      in
        ListSort.sort cmpBlockList ptClasses
      end

  fun resolution (d as D {v, blocks = blks} : t) : int list list list option =
    let
      val oper = "Design.resolution"
      val b = List.length blks
    in
      if v = 0 then
        if b = 0 then SOME [] else NONE
      else if b = 0 then
        NONE
      else if List.exists List.null blks then
        NONE
      else
        let
          val degs = pointDegrees d
          val r = List.hd degs
          val sameDeg = r > 0 andalso List.all (fn x => x = r) degs
        in
          if not sameDeg then NONE
          else
            let
              val blkVec = Vector.fromList blks
              val stepLimit = #maxIters MathBudget.default
              val simple = isSimple d
              val (candClasses, truncated) =
                if simple then
                  enumerateParallelClassesRaw (oper, v, blkVec, 10000)
                else ([], true)
            in
              if simple andalso not truncated then
                (* Exact cover of the b blocks by r disjoint parallel classes via MRV. *)
                let
                  val clsVec = Vector.fromList candClasses
                  val nCls = Vector.length clsVec
                  val blkToClsArr = Array.array (b, [] : int list)
                  fun fillC ci =
                    if ci >= nCls then ()
                    else
                      (List.app (fn bi =>
                         Array.update (blkToClsArr, bi, ci :: Array.sub (blkToClsArr, bi)))
                         (Vector.sub (clsVec, ci));
                       fillC (ci + 1))
                  val () = fillC 0
                  val blkToCls = Vector.tabulate (b, fn i => Vector.fromList (List.rev (Array.sub (blkToClsArr, i))))
                  val blkUsed = Array.array (b, false)
                  val clsBlocked = Array.array (nCls, 0)

                  fun markCls (ci : int, delta : int, usedVal : bool) : unit =
                    List.app (fn bi =>
                      (Array.update (blkUsed, bi, usedVal);
                       Vector.app (fn cj => Array.update (clsBlocked, cj, Array.sub (clsBlocked, cj) + delta))
                         (Vector.sub (blkToCls, bi)))) (Vector.sub (clsVec, ci))

                  fun pickBlock () : int * int =
                    let
                      fun scan (bi, bestB, bestCnt) =
                        if bi >= b then (bestB, bestCnt)
                        else if Array.sub (blkUsed, bi) then scan (bi + 1, bestB, bestCnt)
                        else
                          let
                            val cs = Vector.sub (blkToCls, bi)
                            val cnt =
                              Vector.foldl (fn (ci, c) =>
                                if Array.sub (clsBlocked, ci) = 0 then c + 1 else c) 0 cs
                          in
                            if cnt = 0 then (bi, 0)
                            else if bestB < 0 orelse cnt < bestCnt then scan (bi + 1, bi, cnt)
                            else scan (bi + 1, bestB, bestCnt)
                          end
                    in
                      scan (0, ~1, nCls + 1)
                    end

                  fun solve (remBlks : int, chosen : int list, steps : int) : (int list option) * int =
                    if steps > stepLimit then
                      MathError.raiseError (MathError.Budget, oper, "resolution search exceeded iteration budget")
                    else if remBlks = 0 then
                      (SOME (List.rev chosen), steps)
                    else
                      let val (bi, cnt) = pickBlock ()
                      in
                        if bi < 0 orelse cnt = 0 then (NONE, steps + 1)
                        else
                          let
                            val cands = Vector.sub (blkToCls, bi)
                            val lenC = Vector.length cands
                            fun tryC (idx, st) =
                              if idx >= lenC then (NONE, st)
                              else
                                let val ci = Vector.sub (cands, idx)
                                in
                                  if Array.sub (clsBlocked, ci) <> 0 then tryC (idx + 1, st)
                                  else
                                    let
                                      val cLen = List.length (Vector.sub (clsVec, ci))
                                      val () = markCls (ci, 1, true)
                                      val (res, st') = solve (remBlks - cLen, ci :: chosen, st + 1)
                                      val () = markCls (ci, ~1, false)
                                    in
                                      case res of
                                        SOME sol => (SOME sol, st')
                                      | NONE => tryC (idx + 1, st')
                                    end
                                end
                          in
                            tryC (0, steps + 1)
                          end
                      end
                  val (solOpt, _) = solve (b, [], 0)
                in
                  Option.map (fn clsIdxs =>
                    List.map (fn ci =>
                      ListSort.sort cmpIntList
                        (List.map (fn bi => Vector.sub (blkVec, bi)) (Vector.sub (clsVec, ci)))) clsIdxs) solOpt
                end
              else
                (* Direct class-by-class backtracking with symmetry breaking on smallest unused block. *)
                let
                  val ptToBlksArr = Array.array (v, [] : int list)
                  fun fillP bi =
                    if bi >= b then ()
                    else
                      (List.app (fn p =>
                         Array.update (ptToBlksArr, p - 1, bi :: Array.sub (ptToBlksArr, p - 1)))
                         (Vector.sub (blkVec, bi));
                       fillP (bi + 1))
                  val () = fillP 0
                  val ptToBlks = Vector.tabulate (v, fn i => Vector.fromList (List.rev (Array.sub (ptToBlksArr, i))))
                  val blkUsed = Array.array (b, false)
                  val ptCovered = Array.array (v, false)

                  fun firstUnused bi =
                    if bi >= b then ~1
                    else if not (Array.sub (blkUsed, bi)) then bi
                    else firstUnused (bi + 1)

                  fun blockFits bi =
                    not (Array.sub (blkUsed, bi))
                    andalso List.all (fn p => not (Array.sub (ptCovered, p - 1))) (Vector.sub (blkVec, bi))

                  fun setPts (bi, flag) =
                    List.app (fn p => Array.update (ptCovered, p - 1, flag)) (Vector.sub (blkVec, bi))

                  fun pickUncovered () =
                    let
                      fun scan (p0, bestP, bestCnt) =
                        if p0 >= v then (bestP, bestCnt)
                        else if Array.sub (ptCovered, p0) then scan (p0 + 1, bestP, bestCnt)
                        else
                          let
                            val bs = Vector.sub (ptToBlks, p0)
                            val cnt = Vector.foldl (fn (bi, c) => if blockFits bi then c + 1 else c) 0 bs
                          in
                            if cnt = 0 then (p0, 0)
                            else if bestP < 0 orelse cnt < bestCnt then scan (p0 + 1, p0, cnt)
                            else scan (p0 + 1, bestP, bestCnt)
                          end
                    in
                      scan (0, ~1, b + 1)
                    end

                  fun buildClass (remPts : int, curCls : int list, doneClasses : int list list,
                                  remClasses : int, steps : int) : (int list list option) * int =
                    if steps > stepLimit then
                      MathError.raiseError (MathError.Budget, oper, "resolution search exceeded iteration budget")
                    else if remPts = 0 then
                      let
                        val nextDone = List.rev curCls :: doneClasses
                      in
                        if remClasses = 1 then
                          (SOME (List.rev nextDone), steps)
                        else
                          (* Clear ptCovered for next class, start with first unused block *)
                          let
                            val () = Array.modify (fn _ => false) ptCovered
                            val b0 = firstUnused 0
                            val (res, st') =
                              if b0 < 0 then (NONE, steps + 1)
                              else
                                let
                                  val () = Array.update (blkUsed, b0, true)
                                  val () = setPts (b0, true)
                                  val b0Len = List.length (Vector.sub (blkVec, b0))
                                  val rPair = buildClass (v - b0Len, [b0], nextDone, remClasses - 1, steps + 1)
                                  val () = setPts (b0, false)
                                  val () = Array.update (blkUsed, b0, false)
                                in
                                  rPair
                                end
                            (* Restore ptCovered for current class before backtracking *)
                            val () = List.app (fn bi => setPts (bi, true)) curCls
                          in
                            (res, st')
                          end
                      end
                    else
                      let val (p0, cnt) = pickUncovered ()
                      in
                        if p0 < 0 orelse cnt = 0 then (NONE, steps + 1)
                        else
                          let
                            val cands = Vector.sub (ptToBlks, p0)
                            val nC = Vector.length cands
                            fun tryC (idx, st) =
                              if idx >= nC then (NONE, st)
                              else
                                let val bi = Vector.sub (cands, idx)
                                in
                                  if not (blockFits bi) then tryC (idx + 1, st)
                                  else
                                    let
                                      val () = Array.update (blkUsed, bi, true)
                                      val () = setPts (bi, true)
                                      val bLen = List.length (Vector.sub (blkVec, bi))
                                      val (res, st') =
                                        buildClass (remPts - bLen, bi :: curCls, doneClasses, remClasses, st + 1)
                                      val () = setPts (bi, false)
                                      val () = Array.update (blkUsed, bi, false)
                                    in
                                      case res of
                                        SOME sol => (SOME sol, st')
                                      | NONE => tryC (idx + 1, st')
                                    end
                                end
                          in
                            tryC (0, steps + 1)
                          end
                      end

                  val () = Array.update (blkUsed, 0, true)
                  val () = setPts (0, true)
                  val b0Len = List.length (Vector.sub (blkVec, 0))
                  val (solOpt, _) = buildClass (v - b0Len, [0], [], r, 0)
                in
                  Option.map (fn clsList =>
                    List.map (fn idxs =>
                      ListSort.sort cmpIntList
                        (List.map (fn bi => Vector.sub (blkVec, bi)) idxs)) clsList) solOpt
                end
            end
        end
    end

  fun isResolvable (d : t) : bool = Option.isSome (resolution d)

  (* ---- Automorphism group, canonical form, and isomorphism via GraphIso.canonicalNauty ---- *)

  (* Build reduced bipartite colored Levi graph:
     - vertices 0..v-1 are points (color 0)
     - vertices v..v+m-1 are distinct blocks with color = multiplicity >= 1
     Because distinct blocks have distinct point neighborhoods, the point action is faithful! *)
  fun buildReducedLevi (D {v, blocks = blks} : t) : GraphCsr.t * int vector * int =
    let
      val multMap =
        List.foldl (fn (blk, mp) =>
          case BlockMap.find (mp, blk) of
            NONE => BlockMap.insert (mp, blk, 1)
          | SOME c => BlockMap.insert (mp, blk, c + 1)) BlockMap.empty blks
      val distinct = BlockMap.toList multMap
      val m = List.length distinct
      val colorArr = Array.array (v + m, 0)
      fun collect (_, [], acc) = List.rev acc
        | collect (j, (blk, mult) :: rest, acc) =
            (Array.update (colorArr, v + j, mult);
             let val acc' = List.foldl (fn (p, a) => (p - 1, v + j) :: a) acc blk
             in collect (j + 1, rest, acc') end)
      val edges = collect (0, distinct, [])
      val csr =
        GraphCsr.fromEdgesUnweighted {
          direction = GraphCsr.Undirected,
          nodeCount = v + m,
          edges = edges
        }
    in
      (csr, Array.vector colorArr, m)
    end

  fun orbitsFromRepVector (v : int, repVec : int vector) : int list list =
    let
      val map0 =
        let
          fun go (i, mp) =
            if i >= v then mp
            else
              let
                val r = Vector.sub (repVec, i)
                val cur = case IntMap.find (mp, r) of NONE => [] | SOME xs => xs
              in
                go (i + 1, IntMap.insert (mp, r, (i + 1) :: cur))
              end
        in
          go (0, IntMap.empty)
        end
      val orbs = List.map (fn (_, xs) => List.rev xs) (IntMap.toList map0)
    in
      ListSort.sort cmpIntList orbs
    end

  fun applyPointPerm (D {v, blocks = blks} : t, perm : Perm.t) : t =
    let
      val mapped =
        List.map (fn blk =>
          sortUniqueInts (List.map (fn p => Perm.apply (perm, p)) blk)) blks
    in
      D {v = v, blocks = ListSort.sort cmpIntList mapped}
    end

  fun automorphismGroup (d as D {v, blocks = blks} : t) : aut_group =
    if v = 0 then
      {generators = [], order = IntInf.fromInt 1, orbits = []}
    else if List.null blks orelse List.all List.null blks then
      (* All points are completely symmetric: Aut(D) = S_v. *)
      let
        val gens =
          if v <= 1 then []
          else if v = 2 then [Perm.fromCycles (2, [[1, 2]])]
          else
            [Perm.fromCycles (v, [[1, 2]]),
             Perm.fromCycles (v, [List.tabulate (v, fn i => i + 1)])]
      in
        {
          generators = gens,
          order = Comb.factorial v,
          orbits = [List.tabulate (v, fn i => i + 1)]
        }
      end
    else
      let
        val (csr, colors, _) = buildReducedLevi d
        val res =
          GraphIso.canonicalNauty
            {limits = GraphLimits.defaultLimits, nodeColors = SOME colors}
            (GraphCsr.fullView csr)
        val ptGens =
          List.map (fn g =>
            Perm.fromImages (Vector.tabulate (v, fn i => Vector.sub (g, i) + 1)))
            (#generators res)
        val ptOrbs = orbitsFromRepVector (v, #orbits res)
      in
        {
          generators = ptGens,
          order = #groupSize res,
          orbits = ptOrbs
        }
      end

  fun canonicalForm (d as D {v, blocks = blks} : t) : t * Perm.t =
    if v = 0 then
      (D {v = 0, blocks = blks}, Perm.identity 0)
    else if List.null blks orelse List.all List.null blks then
      (D {v = v, blocks = blks}, Perm.identity v)
    else
      let
        val (csr, colors, _) = buildReducedLevi d
        val res =
          GraphIso.canonicalNauty
            {limits = GraphLimits.defaultLimits, nodeColors = SOME colors}
            (GraphCsr.fullView csr)
        val orderVec = #canonicalOrder res
        (* Color 0 vertices (points 0..v-1) always occupy indices 0..v-1 of canonicalOrder. *)
        val origToNew = Array.array (v, 0)
        fun fill pos =
          if pos >= v then ()
          else
            let val u = Vector.sub (orderVec, pos)
            in Array.update (origToNew, u, pos); fill (pos + 1) end
        val () = fill 0
        val perm = Perm.fromImages (Vector.tabulate (v, fn i => Array.sub (origToNew, i) + 1))
        val dCanon = applyPointPerm (d, perm)
      in
        (dCanon, perm)
      end

  fun isIsomorphic (d1 as D {v = v1, blocks = b1} : t, d2 as D {v = v2, blocks = b2} : t) : Perm.t option =
    if v1 <> v2 orelse List.length b1 <> List.length b2 then NONE
    else if v1 = 0 then SOME (Perm.identity 0)
    else
      let
        val deg1 = ListSort.sort Int.compare (pointDegrees d1)
        val deg2 = ListSort.sort Int.compare (pointDegrees d2)
        val sz1 = ListSort.sort Int.compare (blockSizes d1)
        val sz2 = ListSort.sort Int.compare (blockSizes d2)
      in
        if deg1 <> deg2 orelse sz1 <> sz2 then NONE
        else
          let
            val (c1, p1) = canonicalForm d1
            val (c2, p2) = canonicalForm d2
          in
            if c1 = c2 then
              SOME (Perm.compose (p1, Perm.inv p2))
            else NONE
          end
      end
end
