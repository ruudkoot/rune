(* Finite projective and affine planes, non-Desarguesian translation, Hall, and
   Hughes planes over finite fields and nearfields, Hall coordinatization
   Desarguesian testing, subplanes, Baer subplanes, arcs, ovals, hyperovals,
   unitals, central collineations, collineation groups, and isomorphism. *)

(* FinitePlane: finite projective and affine planes (Magma V2.30 H154).

   Implements: FINITE_PLANE *)
structure FinitePlane :> FINITE_PLANE =
struct
  datatype plane_kind =
      Projective
    | Affine

  type point = int
  type line = int

  type aut_group = {
    generators : Perm.t list,
    order : IntInf.int,
    orbits : int list list
  }

  datatype t = Plane of {
    kind : plane_kind,
    order : int,
    numPoints : int,
    numLines : int,
    lines : int vector vector,
    pencils : int vector vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  fun maxPlaneLines () : int = #maxDegree MathBudget.default

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, z0) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  fun checkOrderBudget (oper : string, k : plane_kind, q : IntInf.int) : int =
    let
      val linesInf =
        case k of
          Projective => IntInf.+ (IntInf.+ (IntInf.* (q, q), q), z1)
        | Affine => IntInf.+ (IntInf.* (q, q), q)
      val cap = IntInf.fromInt (maxPlaneLines ())
    in
      if IntInf.> (linesInf, cap) then
        MathError.raiseError
          (MathError.Budget, oper,
           "plane of order " ^ intInfToAscii q ^ " (" ^ intInfToAscii linesInf
           ^ " lines) exceeds budget (" ^ Int.toString (maxPlaneLines ()) ^ ")")
      else
        IntInf.toInt q
    end

  fun isqrt (n : int) : int =
    if n <= 0 then 0
    else
      let
        fun loop (lo, hi) =
          if lo >= hi then lo
          else
            let
              val mid = lo + (hi - lo + 1) div 2
            in
              if mid <= n div mid then loop (mid, hi)
              else loop (lo, mid - 1)
            end
      in
        loop (1, Int.min (n, 46340))
      end

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (x :: xs, y :: ys) =
        case Int.compare (x, y) of
          EQUAL => cmpIntList (xs, ys)
        | ord => ord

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

  fun vecMemberSorted (v : int vector, x : int) : bool =
    let
      fun bsearch (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val mv = Vector.sub (v, mid)
          in
            if x = mv then true
            else if x < mv then bsearch (lo, mid - 1)
            else bsearch (mid + 1, hi)
          end
    in
      bsearch (0, Vector.length v - 1)
    end

  fun vecCommonSorted (a : int vector, b : int vector) : int option =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go (ia, ib) =
        if ia >= na orelse ib >= nb then NONE
        else
          let
            val va = Vector.sub (a, ia)
            val vb = Vector.sub (b, ib)
          in
            if va = vb then SOME va
            else if va < vb then go (ia + 1, ib)
            else go (ia, ib + 1)
          end
    in
      go (0, 0)
    end

  fun buildPencils (numPts : int, lineVecs : int vector vector) : int vector vector =
    let
      val numL = Vector.length lineVecs
      val counts = Array.array (numPts, 0)
      fun countLine l =
        if l >= numL then ()
        else
          (Vector.app (fn pt => Array.update (counts, pt - 1, Array.sub (counts, pt - 1) + 1))
             (Vector.sub (lineVecs, l));
           countLine (l + 1))
      val () = countLine 0
      val arrs = Vector.tabulate (numPts, fn i => Array.array (Array.sub (counts, i), 0))
      val curs = Array.array (numPts, 0)
      fun fillLine l =
        if l >= numL then ()
        else
          (Vector.app (fn pt =>
             let
               val pi = pt - 1
               val pos = Array.sub (curs, pi)
             in
               Array.update (Vector.sub (arrs, pi), pos, l + 1);
               Array.update (curs, pi, pos + 1)
             end) (Vector.sub (lineVecs, l));
           fillLine (l + 1))
      val () = fillLine 0
    in
      Vector.tabulate (numPts, fn i => Array.vector (Vector.sub (arrs, i)))
    end

  fun validatePoint (oper : string, Plane r : t, pt : point) : unit =
    if pt < 1 orelse pt > #numPoints r then
      MathError.raiseError
        (MathError.Domain, oper,
         "point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString (#numPoints r))
    else ()

  fun validateLine (oper : string, Plane r : t, l : line) : unit =
    if l < 1 orelse l > #numLines r then
      MathError.raiseError
        (MathError.Domain, oper,
         "line " ^ Int.toString l ^ " out of range 1.." ^ Int.toString (#numLines r))
    else ()

  (* ---- Validated construction from lines ---- *)

  fun inferOrder (oper : string, k : plane_kind, numPts : int, numL : int) : int =
    case k of
      Projective =>
        if numPts < 7 then
          MathError.raiseError (MathError.Domain, oper, "projective plane requires at least 7 points")
        else
          let
            val q = isqrt (numPts - 1)
          in
            if q < 2 orelse q * q + q + 1 <> numPts orelse numL <> numPts then
              MathError.raiseError
                (MathError.Domain, oper,
                 "invalid projective plane point/line counts: (" ^ Int.toString numPts
                 ^ ", " ^ Int.toString numL ^ ")")
            else q
          end
    | Affine =>
        if numPts < 4 then
          MathError.raiseError (MathError.Domain, oper, "affine plane requires at least 4 points")
        else
          let
            val q = isqrt numPts
          in
            if q < 2 orelse q * q <> numPts orelse numL <> q * q + q then
              MathError.raiseError
                (MathError.Domain, oper,
                 "invalid affine plane point/line counts: (" ^ Int.toString numPts
                 ^ ", " ^ Int.toString numL ^ ")")
            else q
          end

  fun fromLinesOper (oper : string, k : plane_kind, numPts : int, rawLines : point list list) : t =
    let
      val numL = List.length rawLines
      val () =
        if numL > maxPlaneLines () then
          MathError.raiseError
            (MathError.Budget, oper,
             "line count " ^ Int.toString numL ^ " exceeds budget ("
             ^ Int.toString (maxPlaneLines ()) ^ ")")
        else ()
      val q = inferOrder (oper, k, numPts, numL)
      val expectedLineSize =
        case k of
          Projective => q + 1
        | Affine => q
      fun normLine (pts : point list) : int vector =
        let
          val () =
            List.app (fn pt =>
              if pt < 1 orelse pt > numPts then
                MathError.raiseError
                  (MathError.Domain, oper,
                   "point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString numPts)
              else ()) pts
          val uniq = sortUniqueInts pts
        in
          if List.length uniq <> List.length pts then
            MathError.raiseError (MathError.Domain, oper, "line contains duplicate points")
          else if List.length uniq <> expectedLineSize then
            MathError.raiseError
              (MathError.Domain, oper,
               "expected line size " ^ Int.toString expectedLineSize
               ^ ", got " ^ Int.toString (List.length uniq))
          else
            Vector.fromList uniq
        end
      val lineVecs = Vector.fromList (List.map normLine rawLines)
      val pencils = buildPencils (numPts, lineVecs)
      (* Verify every point lies on exactly q + 1 lines *)
      val () =
        Vector.appi (fn (pi, pen) =>
          if Vector.length pen <> q + 1 then
            MathError.raiseError
              (MathError.Domain, oper,
               "point " ^ Int.toString (pi + 1) ^ " lies on "
               ^ Int.toString (Vector.length pen) ^ " lines, expected " ^ Int.toString (q + 1))
          else ()) pencils
      (* Verify every pair of distinct points lies on at most one (hence exactly one) line.
         Using a compact per-point check avoids O(v^2) memory for large planes while keeping O(q^4) time. *)
      val mark = Array.array (numPts, ~1)
      fun checkPoint pt0 =
        if pt0 >= numPts then ()
        else
          let
            val pen = Vector.sub (pencils, pt0)
            val nPen = Vector.length pen
            fun scanLines i =
              if i >= nPen then ()
              else
                let
                  val lv = Vector.sub (lineVecs, Vector.sub (pen, i) - 1)
                  val nLv = Vector.length lv
                  fun scanPts j =
                    if j >= nLv then ()
                    else
                      let val u0 = Vector.sub (lv, j) - 1
                      in
                        if u0 = pt0 then scanPts (j + 1)
                        else if Array.sub (mark, u0) = pt0 then
                          MathError.raiseError
                            (MathError.Domain, oper,
                             "points " ^ Int.toString (pt0 + 1) ^ " and "
                             ^ Int.toString (u0 + 1) ^ " lie on multiple lines")
                        else
                          (Array.update (mark, u0, pt0); scanPts (j + 1))
                      end
                in
                  scanPts 0;
                  scanLines (i + 1)
                end
          in
            scanLines 0;
            checkPoint (pt0 + 1)
          end
      val () = checkPoint 0
    in
      Plane {
        kind = k,
        order = q,
        numPoints = numPts,
        numLines = numL,
        lines = lineVecs,
        pencils = pencils
      }
    end

  fun fromLines (k : plane_kind, numPts : int, rawLines : point list list) : t =
    fromLinesOper ("FinitePlane.fromLines", k, numPts, rawLines)

  (* ---- Small finite-field table builder ---- *)

  type ff_tables = {
    q : int,
    add : int vector,
    sub : int vector,
    neg : int vector,
    mul : int vector,
    inv : int vector
  }

  fun buildFieldTables (f : FiniteField.field, q : int) : ff_tables =
    let
      val pInf = FiniteField.prime f
      val p = IntInf.toInt pInf
      val n = FiniteField.degree f
      fun idxToElt (idx : int) : FiniteField.elt =
        let
          fun go (x, acc) =
            if x = 0 then List.rev acc
            else go (x div p, IntInf.fromInt (x mod p) :: acc)
        in
          FiniteField.fromCoeffs (f, Vector.fromList (go (idx, [])))
        end
      fun eltToIdx (e : FiniteField.elt) : int =
        let
          val cs = FiniteField.toCoeffs (f, e)
          val len = Vector.length cs
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, acc * p + IntInf.toInt (Vector.sub (cs, i)))
        in
          go (Int.min (len, n) - 1, 0)
        end
      val elems = Vector.tabulate (q, idxToElt)
      val addArr = Array.array (q * q, 0)
      val subArr = Array.array (q * q, 0)
      val mulArr = Array.array (q * q, 0)
      val negArr = Array.array (q, 0)
      val invArr = Array.array (q, ~1)
      fun fillI i =
        if i >= q then ()
        else
          let
            val ei = Vector.sub (elems, i)
            val () = Array.update (negArr, i, eltToIdx (FiniteField.neg (f, ei)))
            val () =
              if i > 0 then Array.update (invArr, i, eltToIdx (FiniteField.inv (f, ei)))
              else ()
            fun fillJ j =
              if j >= q then ()
              else
                let
                  val ej = Vector.sub (elems, j)
                  val off = i * q + j
                in
                  Array.update (addArr, off, eltToIdx (FiniteField.add (f, ei, ej)));
                  Array.update (subArr, off, eltToIdx (FiniteField.sub (f, ei, ej)));
                  Array.update (mulArr, off, eltToIdx (FiniteField.mul (f, ei, ej)));
                  fillJ (j + 1)
                end
          in
            fillJ 0;
            fillI (i + 1)
          end
      val () = fillI 0
    in
      {
        q = q,
        add = Array.vector addArr,
        sub = Array.vector subArr,
        neg = Array.vector negArr,
        mul = Array.vector mulArr,
        inv = Array.vector invArr
      }
    end

  (* ---- Desarguesian constructions ---- *)

  fun projectiveOverField (f : FiniteField.field) : t =
    let
      val oper = "FinitePlane.projectiveOverField"
      val q = checkOrderBudget (oper, Projective, FiniteField.order f)
      val ft = buildFieldTables (f, q)
      val addV = #add ft
      val mulV = #mul ft
      val negV = #neg ft
      val invV = #inv ft
      fun addF (a, b) = Vector.sub (addV, a * q + b)
      fun mulF (a, b) = Vector.sub (mulV, a * q + b)
      fun negF a = Vector.sub (negV, a)
      fun invF a = Vector.sub (invV, a)
      val numPts = q * q + q + 1
      (* Normalized point indices:
         [x : y : 1] -> 1 + x*q + y
         [x : 1 : 0] -> 1 + q*q + x
         [1 : 0 : 0] -> q*q + q + 1 *)
      fun ptId (x, y, z) =
        if z <> 0 then
          let val iz = invF z
          in 1 + mulF (x, iz) * q + mulF (y, iz) end
        else if y <> 0 then
          let val iy = invF y
          in 1 + q * q + mulF (x, iy) end
        else
          q * q + q + 1
      (* Line [a : b : c]: a*x + b*y + c*z = 0, same normalization for (a, b, c) *)
      fun lineOf (a, b, c) : point list =
        let
          (* Affine points [x : y : 1] *)
          val aff =
            if b <> 0 then
              let val ib = invF b
              in
                List.tabulate (q, fn x =>
                  let val y = mulF (negF (addF (mulF (a, x), c)), ib)
                  in ptId (x, y, 1) end)
              end
            else if a <> 0 then
              let val x0 = mulF (negF c, invF a)
              in List.tabulate (q, fn y => ptId (x0, y, 1)) end
            else
              [] (* line at infinity z = 0 *)
          (* Points at infinity [x : 1 : 0] and [1 : 0 : 0] *)
          val inf =
            if a = 0 andalso b = 0 then
              (q * q + q + 1) :: List.tabulate (q, fn x => 1 + q * q + x)
            else if a <> 0 then
              [ptId (mulF (negF b, invF a), 1, 0)]
            else
              [q * q + q + 1]
        in
          sortUniqueInts (aff @ inf)
        end
      val linesAff =
        List.concat (List.tabulate (q, fn a =>
          List.tabulate (q, fn b => lineOf (a, b, 1))))
      val linesMid = List.tabulate (q, fn a => lineOf (a, 1, 0))
      val lineLast = [lineOf (1, 0, 0)]
      val lineVecs = Vector.fromList (List.map Vector.fromList (linesAff @ linesMid @ lineLast))
      val pencils = buildPencils (numPts, lineVecs)
    in
      Plane {
        kind = Projective,
        order = q,
        numPoints = numPts,
        numLines = numPts,
        lines = lineVecs,
        pencils = pencils
      }
    end

  fun affineOverField (f : FiniteField.field) : t =
    let
      val oper = "FinitePlane.affineOverField"
      val q = checkOrderBudget (oper, Affine, FiniteField.order f)
      val ft = buildFieldTables (f, q)
      val addV = #add ft
      val mulV = #mul ft
      fun addF (a, b) = Vector.sub (addV, a * q + b)
      fun mulF (a, b) = Vector.sub (mulV, a * q + b)
      val numPts = q * q
      fun ptId (x, y) = 1 + x * q + y
      val nonVert =
        List.concat (List.tabulate (q, fn m =>
          List.tabulate (q, fn b =>
            sortUniqueInts (List.tabulate (q, fn x => ptId (x, addF (mulF (m, x), b)))))))
      val vert =
        List.tabulate (q, fn c =>
          sortUniqueInts (List.tabulate (q, fn y => ptId (c, y))))
      val lineVecs = Vector.fromList (List.map Vector.fromList (nonVert @ vert))
      val pencils = buildPencils (numPts, lineVecs)
    in
      Plane {
        kind = Affine,
        order = q,
        numPoints = numPts,
        numLines = q * q + q,
        lines = lineVecs,
        pencils = pencils
      }
    end

  fun requirePrimePower (oper : string, q : int) : IntInf.int * int =
    if q < 2 then
      MathError.raiseError (MathError.Domain, oper, "order must be a prime power >= 2, got " ^ Int.toString q)
    else
      case Prime.isPrimePower (IntInf.fromInt q) of
        SOME pk => pk
      | NONE =>
          MathError.raiseError
            (MathError.Domain, oper,
             "order " ^ Int.toString q ^ " is not a prime power")

  fun projective (q : int) : t =
    let
      val (p, k) = requirePrimePower ("FinitePlane.projective", q)
      val _ = checkOrderBudget ("FinitePlane.projective", Projective, IntInf.fromInt q)
    in
      projectiveOverField (FiniteField.init (p, k))
    end

  fun affine (q : int) : t =
    let
      val (p, k) = requirePrimePower ("FinitePlane.affine", q)
      val _ = checkOrderBudget ("FinitePlane.affine", Affine, IntInf.fromInt q)
    in
      affineOverField (FiniteField.init (p, k))
    end

  (* ---- Non-Desarguesian planes: Translation (NearField), Hall, Hughes ---- *)

  type nf_tables = {
    q : int,
    add : int vector,
    neg : int vector,
    mul : int vector,
    inv : int vector
  }

  fun buildNearFieldTables (nf : NearField.t, q : int) : nf_tables =
    let
      val zeroE = NearField.zero nf
      val oneE = NearField.one nf
      val rawElems = NearField.elements nf
      val restElems = List.filter (fn e => e <> zeroE andalso e <> oneE) rawElems
      val elems = Vector.fromList (zeroE :: oneE :: restElems)
      fun findIdx e =
        let
          fun go i =
            if i >= q then
              MathError.raiseError (MathError.Domain, "FinitePlane", "internal nearfield lookup failure")
            else if Vector.sub (elems, i) = e then i
            else go (i + 1)
        in
          go 0
        end
      val addArr = Array.array (q * q, 0)
      val mulArr = Array.array (q * q, 0)
      val negArr = Array.array (q, 0)
      val invArr = Array.array (q, ~1)
      fun fillI i =
        if i >= q then ()
        else
          let
            val ei = Vector.sub (elems, i)
            val () = Array.update (negArr, i, findIdx (NearField.neg (nf, ei)))
            val () =
              if i > 0 then Array.update (invArr, i, findIdx (NearField.inv (nf, ei)))
              else ()
            fun fillJ j =
              if j >= q then ()
              else
                let
                  val ej = Vector.sub (elems, j)
                  val off = i * q + j
                in
                  Array.update (addArr, off, findIdx (NearField.add (nf, ei, ej)));
                  Array.update (mulArr, off, findIdx (NearField.mul (nf, ei, ej)));
                  fillJ (j + 1)
                end
          in
            fillJ 0;
            fillI (i + 1)
          end
      val () = fillI 0
    in
      {
        q = q,
        add = Array.vector addArr,
        neg = Array.vector negArr,
        mul = Array.vector mulArr,
        inv = Array.vector invArr
      }
    end

  (* Affine translation plane over a finite right nearfield:
     lines are `y = x * m + b` and `x = c`, so translations `(x, y) |-> (x + u, y + v)`
     preserve every line by right distributivity `(x - u) * m = x * m - u * m`. *)
  fun translationPlane (nf : NearField.t) : t =
    let
      val oper = "FinitePlane.translationPlane"
      val q = checkOrderBudget (oper, Affine, NearField.order nf)
      val nt = buildNearFieldTables (nf, q)
      val addV = #add nt
      val mulV = #mul nt
      fun addN (a, b) = Vector.sub (addV, a * q + b)
      fun mulN (a, b) = Vector.sub (mulV, a * q + b)
      fun ptId (x, y) = 1 + x * q + y
      val nonVert =
        List.concat (List.tabulate (q, fn m =>
          List.tabulate (q, fn b =>
            sortUniqueInts (List.tabulate (q, fn x => ptId (x, addN (mulN (x, m), b)))))))
      val vert =
        List.tabulate (q, fn c =>
          sortUniqueInts (List.tabulate (q, fn y => ptId (c, y))))
    in
      fromLinesOper (oper, Affine, q * q, nonVert @ vert)
    end

  fun projectiveClosure (Plane r : t) : t =
    let
      val oper = "FinitePlane.projectiveClosure"
    in
      case #kind r of
        Projective =>
          MathError.raiseError (MathError.Domain, oper, "plane is already projective")
      | Affine =>
          let
            val q = #order r
            val numAff = #numPoints r
            val numAffLines = #numLines r
            val lineVecs = #lines r
            val pencils = #pencils r
            (* Every parallel class contains exactly one line through point 1. *)
            val repLines = Vector.sub (pencils, 0) (* length q + 1 *)
            (* Map each affine line to its parallel class index 0..q. *)
            val classOf = Array.array (numAffLines, ~1)
            val () =
              Vector.appi (fn (c, l) => Array.update (classOf, l - 1, c)) repLines
            (* For every line l not through point 1, l meets q of the repLines and misses 1. *)
            val hit = Array.array (q + 1, ~1)
            fun assignClass l0 =
              if l0 >= numAffLines then ()
              else if Array.sub (classOf, l0) >= 0 then assignClass (l0 + 1)
              else
                let
                  val lv = Vector.sub (lineVecs, l0)
                  (* Each point pt on l lies on a unique repLine (the line through pt and point 1). *)
                  val () =
                    Vector.app (fn pt =>
                      let
                        val penPt = Vector.sub (pencils, pt - 1)
                      in
                        case vecCommonSorted (repLines, penPt) of
                          SOME rl =>
                            let val c = Array.sub (classOf, rl - 1)
                            in Array.update (hit, c, l0) end
                        | NONE => ()
                      end) lv
                  fun findMissing c =
                    if c > q then
                      MathError.raiseError (MathError.Domain, oper, "parallel class failure")
                    else if Array.sub (hit, c) <> l0 then c
                    else findMissing (c + 1)
                in
                  Array.update (classOf, l0, findMissing 0);
                  assignClass (l0 + 1)
                end
            val () = assignClass 0
            val newNumPts = numAff + q + 1
            val extLines =
              List.tabulate (numAffLines, fn l0 =>
                let
                  val c = Array.sub (classOf, l0)
                  val infPt = numAff + 1 + c
                  val lv = Vector.sub (lineVecs, l0)
                in
                  Vector.foldr (op ::) [infPt] lv
                end)
            val lineAtInf = List.tabulate (q + 1, fn c => numAff + 1 + c)
            val allLines = Vector.fromList (List.map Vector.fromList (extLines @ [lineAtInf]))
            val newPencils = buildPencils (newNumPts, allLines)
          in
            Plane {
              kind = Projective,
              order = q,
              numPoints = newNumPts,
              numLines = newNumPts,
              lines = allLines,
              pencils = newPencils
            }
          end
    end

  fun affineRestriction (p as Plane r : t, delLine : line) : t =
    let
      val oper = "FinitePlane.affineRestriction"
      val () =
        case #kind r of
          Projective => ()
        | Affine => MathError.raiseError (MathError.Domain, oper, "plane must be projective")
      val () = validateLine (oper, p, delLine)
      val q = #order r
      val numPts = #numPoints r
      val numL = #numLines r
      val delPts = Vector.sub (#lines r, delLine - 1)
      val isDel = Array.array (numPts, false)
      val () = Vector.app (fn pt => Array.update (isDel, pt - 1, true)) delPts
      val oldToNew = Array.array (numPts, 0)
      fun renumber (i, nxt) =
        if i >= numPts then ()
        else if Array.sub (isDel, i) then renumber (i + 1, nxt)
        else (Array.update (oldToNew, i, nxt); renumber (i + 1, nxt + 1))
      val () = renumber (0, 1)
      fun buildLines (l0, acc) =
        if l0 >= numL then List.rev acc
        else if l0 + 1 = delLine then buildLines (l0 + 1, acc)
        else
          let
            val lv = Vector.sub (#lines r, l0)
            val pts =
              Vector.foldr
                (fn (pt, a) =>
                  let val np = Array.sub (oldToNew, pt - 1)
                  in if np > 0 then np :: a else a end)
                [] lv
          in
            buildLines (l0 + 1, Vector.fromList pts :: acc)
          end
      val newLines = Vector.fromList (buildLines (0, []))
      val newNumPts = q * q
      val newPencils = buildPencils (newNumPts, newLines)
    in
      Plane {
        kind = Affine,
        order = q,
        numPoints = newNumPts,
        numLines = q * q + q,
        lines = newLines,
        pencils = newPencils
      }
    end

  fun dual (Plane r : t) : t =
    case #kind r of
      Affine =>
        MathError.raiseError (MathError.Domain, "FinitePlane.dual", "dual requires a projective plane")
    | Projective =>
        Plane {
          kind = Projective,
          order = #order r,
          numPoints = #numLines r,
          numLines = #numPoints r,
          lines = #pencils r,
          pencils = #lines r
        }

  (* Hall projective plane of order q^2 for any prime power q >= 3 via the
     right-distributive Hall quasifield over an irreducible quadratic t^2 - r*t - s in F_q[t]. *)
  fun hallPlane (q : int) : t =
    let
      val oper = "FinitePlane.hallPlane"
      val () =
        if q < 3 then
          MathError.raiseError (MathError.Domain, oper, "Hall plane requires prime power q >= 3")
        else ()
      val (p, h) = requirePrimePower (oper, q)
      val q2Inf = IntInf.* (IntInf.fromInt q, IntInf.fromInt q)
      val q2 = checkOrderBudget (oper, Projective, q2Inf)
      val f = FiniteField.init (p, h)
      val ft = buildFieldTables (f, q)
      val addV = #add ft
      val subV = #sub ft
      val negV = #neg ft
      val mulV = #mul ft
      val invV = #inv ft
      fun addF (a, b) = Vector.sub (addV, a * q + b)
      fun subF (a, b) = Vector.sub (subV, a * q + b)
      fun negF a = Vector.sub (negV, a)
      fun mulF (a, b) = Vector.sub (mulV, a * q + b)
      fun invF a = Vector.sub (invV, a)
      fun isIrredQuad (rC, sC) =
        let
          fun chk t =
            if t >= q then true
            else
              let val v = subF (subF (mulF (t, t), mulF (rC, t)), sC)
              in v <> 0 andalso chk (t + 1) end
        in
          chk 0
        end
      val (rCoeff, sCoeff) =
        let
          val rTry = if q mod 2 = 0 then 1 else 0
          fun findS s =
            if s >= q then
              MathError.raiseError (MathError.Domain, oper, "failed to locate irreducible quadratic over F_q")
            else if isIrredQuad (rTry, s) then (rTry, s)
            else findS (s + 1)
        in
          findS 1
        end
      (* Encode (a0, a1) in F_q^2 as a1 * q + a0 so F_q = 0..q-1, 0 = (0,0), 1 = (1,0). *)
      fun hallAdd (a, b) =
        let
          val a0 = a mod q val a1 = a div q
          val b0 = b mod q val b1 = b div q
        in
          addF (a1, b1) * q + addF (a0, b0)
        end
      fun hallMul (x, m) =
        let
          val x0 = x mod q val x1 = x div q
          val m0 = m mod q val m1 = m div q
        in
          if m1 = 0 then
            mulF (x1, m0) * q + mulF (x0, m0)
          else
            let
              val fm0 = subF (subF (mulF (m0, m0), mulF (rCoeff, m0)), sCoeff)
              val c = negF (mulF (fm0, invF m1))
              val d = subF (rCoeff, m0)
              val out0 = addF (mulF (x0, m0), mulF (x1, c))
              val out1 = addF (mulF (x0, m1), mulF (x1, d))
            in
              out1 * q + out0
            end
        end
      fun ptId (x, y) = 1 + x * q2 + y
      val nonVert =
        List.concat (List.tabulate (q2, fn m =>
          List.tabulate (q2, fn b =>
            sortUniqueInts (List.tabulate (q2, fn x => ptId (x, hallAdd (hallMul (x, m), b)))))))
      val vert =
        List.tabulate (q2, fn c =>
          sortUniqueInts (List.tabulate (q2, fn y => ptId (c, y))))
      val affPlane = fromLinesOper (oper, Affine, q2 * q2, nonVert @ vert)
    in
      projectiveClosure affPlane
    end

  (* Hughes projective plane of order q^2 for odd prime power q >= 3 via the
     Dickson nearfield R = DN(q, 2) with center/kernel F_q and a Singer cycle
     of PGL(3, F_q) acting on base lines x + t*y + z = 0 (t in {1} U (R \ F_q)). *)
  fun hughesPlane (q : int) : t =
    let
      val oper = "FinitePlane.hughesPlane"
      val () =
        if q < 3 orelse q mod 2 = 0 then
          MathError.raiseError (MathError.Domain, oper, "Hughes plane requires odd prime power q >= 3")
        else ()
      val _ = requirePrimePower (oper, q)
      val q2Inf = IntInf.* (IntInf.fromInt q, IntInf.fromInt q)
      val q2 = checkOrderBudget (oper, Projective, q2Inf)
      val nf = NearField.dickson (IntInf.fromInt q, 2)
      val nt = buildNearFieldTables (nf, q2)
      val addV = #add nt
      val negV = #neg nt
      val mulV = #mul nt
      val invV = #inv nt
      fun addR (a, b) = Vector.sub (addV, a * q2 + b)
      fun negR a = Vector.sub (negV, a)
      fun mulR (a, b) = Vector.sub (mulV, a * q2 + b)
      fun invR a = Vector.sub (invV, a)
      (* Identify center/kernel subfield F_q = {k in R : k * x = x * k for all x in R}. *)
      val inKernel = Array.array (q2, false)
      val kernelList =
        let
          fun isCentral k =
            let
              fun chk x =
                if x >= q2 then true
                else mulR (k, x) = mulR (x, k) andalso chk (x + 1)
            in
              chk 0
            end
          fun collect (k, acc) =
            if k >= q2 then List.rev acc
            else if isCentral k then
              (Array.update (inKernel, k, true); collect (k + 1, k :: acc))
            else collect (k + 1, acc)
        in
          collect (0, [])
        end
      val () =
        if List.length kernelList <> q then
          MathError.raiseError (MathError.Domain, oper, "internal nearfield kernel mismatch")
        else ()
      (* 3x3 matrix arithmetic over central subfield F_q subset R *)
      type mat3 = int * int * int * int * int * int * int * int * int
      val idM : mat3 = (1, 0, 0, 0, 1, 0, 0, 0, 1)
      fun matMul3 ((a00, a01, a02, a10, a11, a12, a20, a21, a22) : mat3,
                   (b00, b01, b02, b10, b11, b12, b20, b21, b22) : mat3) : mat3 =
        let
          fun dot (x0, x1, x2, y0, y1, y2) =
            addR (addR (mulR (x0, y0), mulR (x1, y1)), mulR (x2, y2))
        in
          (dot (a00, a01, a02, b00, b10, b20),
           dot (a00, a01, a02, b01, b11, b21),
           dot (a00, a01, a02, b02, b12, b22),
           dot (a10, a11, a12, b00, b10, b20),
           dot (a10, a11, a12, b01, b11, b21),
           dot (a10, a11, a12, b02, b12, b22),
           dot (a20, a21, a22, b00, b10, b20),
           dot (a20, a21, a22, b01, b11, b21),
           dot (a20, a21, a22, b02, b12, b22))
        end
      fun matPow3 (m : mat3, e : int) : mat3 =
        let
          fun go (base, k, acc) =
            if k <= 0 then acc
            else
              let
                val acc' = if k mod 2 = 1 then matMul3 (acc, base) else acc
                val k' = k div 2
              in
                if k' = 0 then acc' else go (matMul3 (base, base), k', acc')
              end
        in
          go (m, e, idM)
        end
      fun isScalar3 ((a00, a01, a02, a10, a11, a12, a20, a21, a22) : mat3) : bool =
        a00 <> 0 andalso a00 = a11 andalso a11 = a22
        andalso a01 = 0 andalso a02 = 0 andalso a10 = 0
        andalso a12 = 0 andalso a20 = 0 andalso a21 = 0
      val singerOrder = q * q + q + 1
      val primeDivs =
        List.map (fn (pr, _) => IntInf.toInt pr) (#factors (FactorInt.factorInt (IntInf.fromInt singerOrder)))
      val kNonZero = List.filter (fn k => k <> 0) kernelList
      fun isSingerMat (m : mat3) : bool =
        isScalar3 (matPow3 (m, singerOrder))
        andalso List.all (fn pr => not (isScalar3 (matPow3 (m, singerOrder div pr)))) primeDivs
      fun findSinger () : mat3 =
        let
          fun tryC0 [] = MathError.raiseError (MathError.Domain, oper, "failed to find Singer cycle")
            | tryC0 (c0 :: r0) =
                let
                  fun tryC1 [] = tryC0 r0
                    | tryC1 (c1 :: r1) =
                        let
                          fun tryC2 [] = tryC1 r1
                            | tryC2 (c2 :: r2) =
                                let val m = (0, 0, c0, 1, 0, c1, 0, 1, c2)
                                in if isSingerMat m then m else tryC2 r2 end
                        in
                          tryC2 kernelList
                        end
                in
                  tryC1 kernelList
                end
        in
          tryC0 kNonZero
        end
      val singerGen = findSinger ()
      val singerMats =
        let
          fun build (k, cur, acc) =
            if k >= singerOrder then Vector.fromList (List.rev acc)
            else build (k + 1, matMul3 (cur, singerGen), cur :: acc)
        in
          build (0, idM, [])
        end
      (* Right 1-spaces [x, y, z] = [x*r, y*r, z*r] normalized with rightmost nonzero = 1 *)
      val numPts = q2 * q2 + q2 + 1
      fun ptId (x, y, z) =
        if z <> 0 then
          let val iz = invR z
          in 1 + mulR (x, iz) * q2 + mulR (y, iz) end
        else if y <> 0 then
          let val iy = invR y
          in 1 + q2 * q2 + mulR (x, iy) end
        else
          q2 * q2 + q2 + 1
      fun applyMat ((a00, a01, a02, a10, a11, a12, a20, a21, a22) : mat3, (x, y, z)) =
        let
          val x' = addR (addR (mulR (a00, x), mulR (a01, y)), mulR (a02, z))
          val y' = addR (addR (mulR (a10, x), mulR (a11, y)), mulR (a12, z))
          val z' = addR (addR (mulR (a20, x), mulR (a21, y)), mulR (a22, z))
        in
          ptId (x', y', z')
        end
      (* Base parameter set: {1} U (R \ F_q), size q^2 - q + 1 *)
      val baseParams =
        let
          fun collect (t, acc) =
            if t >= q2 then List.rev acc
            else if t = 1 orelse not (Array.sub (inKernel, t)) then collect (t + 1, t :: acc)
            else collect (t + 1, acc)
        in
          collect (0, [])
        end
      fun baseLineCoords (tVal : int) : (int * int * int) list =
        (negR tVal, 1, 0)
        :: List.tabulate (q2, fn y => (negR (addR (mulR (tVal, y), 1)), y, 1))
      val allLines =
        List.concat (List.map (fn tVal =>
          let val baseCoords = baseLineCoords tVal
          in
            List.tabulate (singerOrder, fn k =>
              let val m = Vector.sub (singerMats, k)
              in sortUniqueInts (List.map (fn xyz => applyMat (m, xyz)) baseCoords) end)
          end) baseParams)
    in
      fromLinesOper (oper, Projective, numPts, allLines)
    end

  (* ---- Inspection and incidence ---- *)

  fun kind (Plane r : t) : plane_kind = #kind r
  fun order (Plane r : t) : int = #order r
  fun numPoints (Plane r : t) : int = #numPoints r
  fun numLines (Plane r : t) : int = #numLines r

  fun linePoints (p as Plane r : t, l : line) : point list =
    (validateLine ("FinitePlane.linePoints", p, l);
     Vector.foldr (op ::) [] (Vector.sub (#lines r, l - 1)))

  fun pointLines (p as Plane r : t, pt : point) : line list =
    (validatePoint ("FinitePlane.pointLines", p, pt);
     Vector.foldr (op ::) [] (Vector.sub (#pencils r, pt - 1)))

  fun isIncident (p as Plane r : t, pt : point, l : line) : bool =
    (validatePoint ("FinitePlane.isIncident", p, pt);
     validateLine ("FinitePlane.isIncident", p, l);
     vecMemberSorted (Vector.sub (#lines r, l - 1), pt))

  fun lineThrough (p as Plane r : t, pt1 : point, pt2 : point) : line =
    (validatePoint ("FinitePlane.lineThrough", p, pt1);
     validatePoint ("FinitePlane.lineThrough", p, pt2);
     if pt1 = pt2 then
       MathError.raiseError (MathError.Domain, "FinitePlane.lineThrough", "points must be distinct")
     else
       case vecCommonSorted (Vector.sub (#pencils r, pt1 - 1), Vector.sub (#pencils r, pt2 - 1)) of
         SOME l => l
       | NONE => MathError.raiseError (MathError.Domain, "FinitePlane.lineThrough", "no joining line"))

  fun intersectionPoint (p as Plane r : t, l1 : line, l2 : line) : point option =
    (validateLine ("FinitePlane.intersectionPoint", p, l1);
     validateLine ("FinitePlane.intersectionPoint", p, l2);
     if l1 = l2 then
       MathError.raiseError (MathError.Domain, "FinitePlane.intersectionPoint", "lines must be distinct")
     else
       vecCommonSorted (Vector.sub (#lines r, l1 - 1), Vector.sub (#lines r, l2 - 1)))

  fun areParallel (p : t, l1 : line, l2 : line) : bool =
    (validateLine ("FinitePlane.areParallel", p, l1);
     validateLine ("FinitePlane.areParallel", p, l2);
     l1 = l2 orelse not (Option.isSome (intersectionPoint (p, l1, l2))))

  fun parallelClass (p as Plane r : t, l : line) : line list =
    (case #kind r of
       Projective =>
         MathError.raiseError (MathError.Domain, "FinitePlane.parallelClass", "parallelClass requires an affine plane")
     | Affine => ();
     validateLine ("FinitePlane.parallelClass", p, l);
     let
       val numL = #numLines r
       fun collect (cur, acc) =
         if cur < 1 then acc
         else if cur = l orelse not (Option.isSome (intersectionPoint (p, l, cur))) then
           collect (cur - 1, cur :: acc)
         else collect (cur - 1, acc)
     in
       collect (numL, [])
     end)

  fun incidenceMatrix (Plane r : t) : IntMat.t =
    let
      val v = #numPoints r
      val b = #numLines r
      val pencils = #pencils r
      val rows =
        Vector.tabulate (v, fn i =>
          let
            val rowArr = Array.array (b, z0)
            val () = Vector.app (fn l => Array.update (rowArr, l - 1, z1)) (Vector.sub (pencils, i))
          in
            Array.vector rowArr
          end)
    in
      IntMat.fromRows rows
    end

  (* ---- Fast Hall Coordinatization & Exact Desarguesian Certification ---- *)

  type hall_field = {
    q : int,
    add : int vector,
    mul : int vector,
    inv : int vector,
    affPt : int vector,   (* x*q + y -> 1-based point of projective plane *)
    slopePt : int vector, (* m -> 1-based point on l_inf \ {Y} *)
    yInfPt : point        (* Y = [0 : 1 : 0] *)
  }

  (* Coordinatize projective plane `p` using line `infLine` as line at infinity.
     Returns `SOME hf` iff the Hall planar ternary ring is a field (hence `p` is
     Desarguesian and isomorphic to PG(2, hf)), or `NONE` if non-Desarguesian. *)
  fun coordinatizeAsField (p as Plane r : t, infLine : line) : hall_field option =
    let
      val q = #order r
      val v = #numPoints r
      val lineVecs = #lines r
      val l0 = Vector.sub (lineVecs, infLine - 1)
      val ptX = Vector.sub (l0, 0)
      val ptY = Vector.sub (l0, 1)
      val ptE = Vector.sub (l0, 2)
      val isInf = Array.array (v, false)
      val () = Vector.app (fn pt => Array.update (isInf, pt - 1, true)) l0
      fun firstAff pt =
        if pt > v then MathError.raiseError (MathError.Domain, "FinitePlane", "no affine point")
        else if not (Array.sub (isInf, pt - 1)) then pt
        else firstAff (pt + 1)
      val ptO = firstAff 1
      val lOI = lineThrough (p, ptO, ptE)
      val oiPts = Vector.sub (lineVecs, lOI - 1)
      (* Build R = OI \ {E} with r_0 = O, r_1 = I *)
      val rArr = Array.array (q, 0)
      val () = Array.update (rArr, 0, ptO)
      fun fillR (i, pos) =
        if i >= Vector.length oiPts then ()
        else
          let val pt = Vector.sub (oiPts, i)
          in
            if pt = ptO orelse pt = ptE then fillR (i + 1, pos)
            else (Array.update (rArr, pos, pt); fillR (i + 1, pos + 1))
          end
      val () = fillR (0, 1)
      (* Vertical lines xY and horizontal lines yX give affine coordinates in O(q^2) *)
      val coordX = Array.array (v, ~1)
      val coordY = Array.array (v, ~1)
      val affPt = Array.array (q * q, 0)
      val isVertLine = Array.array (#numLines r, false)
      fun markAxes i =
        if i >= q then ()
        else
          let
            val ri = Array.sub (rArr, i)
            val vl = lineThrough (p, ri, ptY)
            val hl = lineThrough (p, ri, ptX)
          in
            Array.update (isVertLine, vl - 1, true);
            Vector.app (fn pt => if pt <> ptY then Array.update (coordX, pt - 1, i) else ())
              (Vector.sub (lineVecs, vl - 1));
            Vector.app (fn pt => if pt <> ptX then Array.update (coordY, pt - 1, i) else ())
              (Vector.sub (lineVecs, hl - 1));
            markAxes (i + 1)
          end
      val () = markAxes 0
      fun fillAffPt pt0 =
        if pt0 >= v then ()
        else
          let
            val cx = Array.sub (coordX, pt0)
            val cy = Array.sub (coordY, pt0)
          in
            if cx >= 0 andalso cy >= 0 then Array.update (affPt, cx * q + cy, pt0 + 1) else ();
            fillAffPt (pt0 + 1)
          end
      val () = fillAffPt 0
      (* Slopes: [m] = O(1, m) cap l0 *)
      val slopePt = Array.array (q, 0)
      val infSlope = Array.array (v, ~1)
      fun fillSlopes m =
        if m >= q then ()
        else
          let
            val pt1m = Array.sub (affPt, 1 * q + m)
            val lm = lineThrough (p, ptO, pt1m)
            val sp = Option.valOf (intersectionPoint (p, lm, infLine))
          in
            Array.update (slopePt, m, sp);
            Array.update (infSlope, sp - 1, m);
            fillSlopes (m + 1)
          end
      val () = fillSlopes 0
      (* Populate Hall ternary ring T(x, m, b) in O(q^3) time *)
      val tern = Array.array (q * q * q, ~1)
      val numL = #numLines r
      fun fillTern l0Idx =
        if l0Idx >= numL then ()
        else if l0Idx + 1 = infLine orelse Array.sub (isVertLine, l0Idx) then fillTern (l0Idx + 1)
        else
          let
            val lv = Vector.sub (lineVecs, l0Idx)
            val len = Vector.length lv
            fun findMB (i, mAcc, bAcc) =
              if i >= len then (mAcc, bAcc)
              else
                let val pt = Vector.sub (lv, i)
                in
                  if Array.sub (isInf, pt - 1) then
                    findMB (i + 1, Array.sub (infSlope, pt - 1), bAcc)
                  else if Array.sub (coordX, pt - 1) = 0 then
                    findMB (i + 1, mAcc, Array.sub (coordY, pt - 1))
                  else findMB (i + 1, mAcc, bAcc)
                end
            val (m, b) = findMB (0, ~1, ~1)
            fun writePts i =
              if i >= len then ()
              else
                let val pt = Vector.sub (lv, i)
                in
                  if not (Array.sub (isInf, pt - 1)) then
                    let
                      val x = Array.sub (coordX, pt - 1)
                      val y = Array.sub (coordY, pt - 1)
                    in
                      Array.update (tern, (x * q + m) * q + b, y)
                    end
                  else ();
                  writePts (i + 1)
                end
          in
            writePts 0;
            fillTern (l0Idx + 1)
          end
      val () = fillTern 0
      (* Extract add(a, b) = T(a, 1, b) and mul(a, b) = T(a, b, 0) *)
      val addArr = Array.tabulate (q * q, fn idx =>
        let val a = idx div q val b = idx mod q
        in Array.sub (tern, (a * q + 1) * q + b) end)
      val mulArr = Array.tabulate (q * q, fn idx =>
        let val a = idx div q val b = idx mod q
        in Array.sub (tern, (a * q + b) * q + 0) end)
      fun addF (a, b) = Array.sub (addArr, a * q + b)
      fun mulF (a, b) = Array.sub (mulArr, a * q + b)
      (* Verify all field axioms: linearity, add/mul associativity, left & right distributivity *)
      fun checkTriples (a, b, c) =
        if a >= q then true
        else if b >= q then checkTriples (a + 1, 0, 0)
        else if c >= q then checkTriples (a, b + 1, 0)
        else
          let
            val linOk = Array.sub (tern, (a * q + b) * q + c) = addF (mulF (a, b), c)
            val addAssoc = addF (addF (a, b), c) = addF (a, addF (b, c))
            val mulAssoc = mulF (mulF (a, b), c) = mulF (a, mulF (b, c))
            val leftDist = mulF (a, addF (b, c)) = addF (mulF (a, b), mulF (a, c))
            val rightDist = mulF (addF (a, b), c) = addF (mulF (a, c), mulF (b, c))
          in
            linOk andalso addAssoc andalso mulAssoc andalso leftDist andalso rightDist
            andalso checkTriples (a, b, c + 1)
          end
    in
      if not (checkTriples (0, 0, 0)) then NONE
      else
        let
          val invArr = Array.array (q, ~1)
          fun fillInv a =
            if a >= q then ()
            else
              let
                fun findB b =
                  if b >= q then ()
                  else if mulF (a, b) = 1 then Array.update (invArr, a, b)
                  else findB (b + 1)
              in
                findB 1;
                fillInv (a + 1)
              end
          val () = fillInv 1
        in
          SOME {
            q = q,
            add = Array.vector addArr,
            mul = Array.vector mulArr,
            inv = Array.vector invArr,
            affPt = Array.vector affPt,
            slopePt = Array.vector slopePt,
            yInfPt = ptY
          }
        end
    end

  fun isDesarguesian (p as Plane r : t) : bool =
    let
      val proj =
        case #kind r of
          Projective => p
        | Affine => projectiveClosure p
    in
      Option.isSome (coordinatizeAsField (proj, 1))
    end

  (* ---- Subplanes, Baer subplanes, arcs, ovals, hyperovals, unitals ---- *)

  fun validatePointSet (oper : string, p : t, pts : point list) : point list =
    (List.app (fn pt => validatePoint (oper, p, pt)) pts;
     sortUniqueInts pts)

  fun isSubplane (p as Plane r : t, pts : point list) : bool =
    let
      val oper = "FinitePlane.isSubplane"
      val uniq = validatePointSet (oper, p, pts)
      val n = List.length uniq
      val q = #order r
      val numL = #numLines r
    in
      case #kind r of
        Projective =>
          if n < 7 then false
          else
            let val m = isqrt (n - 1)
            in
              if m < 2 orelse m > q orelse m * m + m + 1 <> n then false
              else
                let
                  val cnt = Array.array (numL, 0)
                  val pencils = #pencils r
                  val () =
                    List.app (fn pt =>
                      Vector.app (fn l => Array.update (cnt, l - 1, Array.sub (cnt, l - 1) + 1))
                        (Vector.sub (pencils, pt - 1))) uniq
                  fun chk l0 =
                    if l0 >= numL then true
                    else
                      let val c = Array.sub (cnt, l0)
                      in (c <= 1 orelse c = m + 1) andalso chk (l0 + 1) end
                in
                  chk 0
                end
            end
      | Affine =>
          if n < 4 then false
          else
            let val m = isqrt n
            in
              if m < 2 orelse m > q orelse m * m <> n then false
              else
                let
                  val cnt = Array.array (numL, 0)
                  val pencils = #pencils r
                  val () =
                    List.app (fn pt =>
                      Vector.app (fn l => Array.update (cnt, l - 1, Array.sub (cnt, l - 1) + 1))
                        (Vector.sub (pencils, pt - 1))) uniq
                  val inSub = Array.array (#numPoints r, false)
                  val () = List.app (fn pt => Array.update (inSub, pt - 1, true)) uniq
                  fun collectSubLines (l0, acc) =
                    if l0 >= numL then SOME (List.rev acc)
                    else
                      let val c = Array.sub (cnt, l0)
                      in
                        if c <= 1 then collectSubLines (l0 + 1, acc)
                        else if c = m then collectSubLines (l0 + 1, (l0 + 1) :: acc)
                        else NONE
                      end
                in
                  case collectSubLines (0, []) of
                    NONE => false
                  | SOME subLines =>
                      (* Two induced lines disjoint inside `uniq` must be parallel in `p`. *)
                      let
                        val subVec = Vector.fromList subLines
                        val k = Vector.length subVec
                        fun chkPairs (i, j) =
                          if i >= k then true
                          else if j >= k then chkPairs (i + 1, i + 2)
                          else
                            let
                              val l1 = Vector.sub (subVec, i)
                              val l2 = Vector.sub (subVec, j)
                            in
                              case intersectionPoint (p, l1, l2) of
                                NONE => chkPairs (i, j + 1)
                              | SOME pt => Array.sub (inSub, pt - 1) andalso chkPairs (i, j + 1)
                            end
                      in
                        chkPairs (0, 1)
                      end
                end
            end
    end

  (* Compute the projective subplane closure generated by `seedPts`, aborting as soon as
     the point count exceeds `maxPts`. Returns `SOME pts` (sorted) or `NONE` if exceeded. *)
  fun subplaneClosure (p as Plane r : t, seedPts : point list, maxPts : int) : point list option =
    let
      val v = #numPoints r
      val b = #numLines r
      val inP = Array.array (v, false)
      val inL = Array.array (b, false)
      val ptsDyn = DynArray.new (Int.min (maxPts + 2, 64), 0)
      val linesDyn = DynArray.new (Int.min (maxPts + 2, 64), 0)
      fun addPt pt =
        if Array.sub (inP, pt - 1) then true
        else if DynArray.length ptsDyn >= maxPts then false
        else (Array.update (inP, pt - 1, true); DynArray.push (ptsDyn, pt); true)
      fun addLine l =
        if Array.sub (inL, l - 1) then true
        else if DynArray.length linesDyn >= maxPts then false
        else (Array.update (inL, l - 1, true); DynArray.push (linesDyn, l); true)
      val okSeed = List.all addPt seedPts
      fun close (pIdx, lIdx) =
        if pIdx < DynArray.length ptsDyn then
          let
            val ptNew = DynArray.sub (ptsDyn, pIdx)
            fun joinPrev j =
              if j >= pIdx then true
              else
                let
                  val ptOld = DynArray.sub (ptsDyn, j)
                  val l = lineThrough (p, ptOld, ptNew)
                in
                  addLine l andalso joinPrev (j + 1)
                end
          in
            if joinPrev 0 then close (pIdx + 1, lIdx) else false
          end
        else if lIdx < DynArray.length linesDyn then
          let
            val lNew = DynArray.sub (linesDyn, lIdx)
            fun meetPrev j =
              if j >= lIdx then true
              else
                let
                  val lOld = DynArray.sub (linesDyn, j)
                in
                  case intersectionPoint (p, lOld, lNew) of
                    NONE => meetPrev (j + 1)
                  | SOME pt => addPt pt andalso meetPrev (j + 1)
                end
          in
            if meetPrev 0 then close (pIdx, lIdx + 1) else false
          end
        else true
    in
      if okSeed andalso close (0, 0) then
        let
          val n = DynArray.length ptsDyn
          val out = List.tabulate (n, fn i => DynArray.sub (ptsDyn, i))
        in
          SOME (sortUniqueInts out)
        end
      else NONE
    end

  fun isArc (p as Plane r : t, pts : point list) : bool =
    let
      val uniq = validatePointSet ("FinitePlane.isArc", p, pts)
      val numL = #numLines r
      val cnt = Array.array (numL, 0)
      val pencils = #pencils r
      fun addPts [] = true
        | addPts (pt :: rest) =
            let
              val pen = Vector.sub (pencils, pt - 1)
              val len = Vector.length pen
              fun scan i =
                if i >= len then true
                else
                  let
                    val l0 = Vector.sub (pen, i) - 1
                    val c = Array.sub (cnt, l0) + 1
                  in
                    if c >= 3 then false
                    else (Array.update (cnt, l0, c); scan (i + 1))
                  end
            in
              scan 0 andalso addPts rest
            end
    in
      addPts uniq
    end

  fun isOval (p as Plane r : t, pts : point list) : bool =
    let
      val uniq = validatePointSet ("FinitePlane.isOval", p, pts)
    in
      List.length uniq = #order r + 1 andalso isArc (p, uniq)
    end

  fun isHyperoval (p as Plane r : t, pts : point list) : bool =
    let
      val uniq = validatePointSet ("FinitePlane.isHyperoval", p, pts)
    in
      case #kind r of
        Affine => false
      | Projective =>
          #order r mod 2 = 0
          andalso List.length uniq = #order r + 2
          andalso isArc (p, uniq)
    end

  fun isUnital (p as Plane r : t, pts : point list) : bool =
    let
      val uniq = validatePointSet ("FinitePlane.isUnital", p, pts)
    in
      case #kind r of
        Affine => false
      | Projective =>
          let
            val q = #order r
            val m = isqrt q
          in
            if m < 2 orelse m * m <> q orelse List.length uniq <> q * m + 1 then false
            else
              let
                val numL = #numLines r
                val cnt = Array.array (numL, 0)
                val pencils = #pencils r
                val () =
                  List.app (fn pt =>
                    Vector.app (fn l => Array.update (cnt, l - 1, Array.sub (cnt, l - 1) + 1))
                      (Vector.sub (pencils, pt - 1))) uniq
                fun chk l0 =
                  if l0 >= numL then true
                  else
                    let val c = Array.sub (cnt, l0)
                    in (c = 1 orelse c = m + 1) andalso chk (l0 + 1) end
              in
                chk 0
              end
          end
    end

  (* ---- Central collineations ---- *)

  fun centralCollineations (p as Plane r : t, center : point, axis : line) : Perm.t list =
    let
      val oper = "FinitePlane.centralCollineations"
      val () =
        case #kind r of
          Projective => ()
        | Affine =>
            MathError.raiseError (MathError.Domain, oper, "centralCollineations requires a projective plane")
      val () = validatePoint (oper, p, center)
      val () = validateLine (oper, p, axis)
      val v = #numPoints r
      val b = #numLines r
      val lineVecs = #lines r
      val axisPts = Vector.sub (lineVecs, axis - 1)
      val onAxis = Array.array (v, false)
      val () = Vector.app (fn pt => Array.update (onAxis, pt - 1, true)) axisPts
      (* Pick base point X <> center, X not on axis *)
      fun findBase pt =
        if pt > v then MathError.raiseError (MathError.Domain, oper, "no base point found")
        else if pt <> center andalso not (Array.sub (onAxis, pt - 1)) then pt
        else findBase (pt + 1)
      val ptX = findBase 1
      val lineCX = lineThrough (p, center, ptX)
      val cxPts = Vector.sub (lineVecs, lineCX - 1)
      val onCX = Array.array (v, false)
      val () = Vector.app (fn pt => Array.update (onCX, pt - 1, true)) cxPts
      (* Pick auxiliary point Z not on axis and not on lineCX *)
      fun findAux pt =
        if pt > v then MathError.raiseError (MathError.Domain, oper, "no auxiliary point found")
        else if not (Array.sub (onAxis, pt - 1)) andalso not (Array.sub (onCX, pt - 1)) then pt
        else findAux (pt + 1)
      val ptZ = findAux 1
      val lineCZ = lineThrough (p, center, ptZ)
      (* Candidate images X' on lineCX \ ({center} U axis) *)
      val targets =
        Vector.foldr
          (fn (pt, acc) =>
            if pt <> center andalso not (Array.sub (onAxis, pt - 1)) then pt :: acc else acc)
          [] cxPts
      fun verifyCollineation (img : int array) : bool =
        let
          val seen = Array.array (v, false)
          fun chkBij i =
            if i >= v then true
            else
              let val y = Array.sub (img, i)
              in
                if y < 1 orelse y > v orelse Array.sub (seen, y - 1) then false
                else (Array.update (seen, y - 1, true); chkBij (i + 1))
              end
          fun chkLines l0 =
            if l0 >= b then true
            else
              let
                val lv = Vector.sub (lineVecs, l0)
                val p1 = Array.sub (img, Vector.sub (lv, 0) - 1)
                val p2 = Array.sub (img, Vector.sub (lv, 1) - 1)
                val imgLine = Vector.sub (lineVecs, lineThrough (p, p1, p2) - 1)
                val len = Vector.length lv
                fun chkRest j =
                  if j >= len then true
                  else
                    vecMemberSorted (imgLine, Array.sub (img, Vector.sub (lv, j) - 1))
                    andalso chkRest (j + 1)
              in
                chkRest 2 andalso chkLines (l0 + 1)
              end
        in
          chkBij 0 andalso chkLines 0
        end
      fun buildForTarget (ptX' : point) : Perm.t option =
        if ptX' = ptX then SOME (Perm.identity v)
        else
          let
            val img = Array.array (v, 0)
            (* First map fixed points and points off lineCX *)
            fun mapPass1 pt =
              if pt > v then ()
              else
                (if pt = center orelse Array.sub (onAxis, pt - 1) then
                   Array.update (img, pt - 1, pt)
                 else if pt = ptX then
                   Array.update (img, pt - 1, ptX')
                 else if not (Array.sub (onCX, pt - 1)) then
                   let
                     val lXY = lineThrough (p, ptX, pt)
                     val ptR = Option.valOf (intersectionPoint (p, lXY, axis))
                     val lX'R = lineThrough (p, ptX', ptR)
                     val lCY = lineThrough (p, center, pt)
                     val y' = Option.valOf (intersectionPoint (p, lX'R, lCY))
                   in
                     Array.update (img, pt - 1, y')
                   end
                 else ();
                 mapPass1 (pt + 1))
            val () = mapPass1 1
            val ptZ' = Array.sub (img, ptZ - 1)
            (* Now map remaining points on lineCX using (Z, Z') *)
            fun mapPass2 i =
              if i >= Vector.length cxPts then ()
              else
                let val pt = Vector.sub (cxPts, i)
                in
                  if Array.sub (img, pt - 1) = 0 then
                    let
                      val lZY = lineThrough (p, ptZ, pt)
                      val ptR = Option.valOf (intersectionPoint (p, lZY, axis))
                      val lZ'R = lineThrough (p, ptZ', ptR)
                      val y' = Option.valOf (intersectionPoint (p, lZ'R, lineCX))
                    in
                      Array.update (img, pt - 1, y')
                    end
                  else ();
                  mapPass2 (i + 1)
                end
            val () = mapPass2 0
          in
            if verifyCollineation img then
              SOME (Perm.fromImages (Array.vector img))
            else NONE
          end
      val _ = lineCZ
    in
      List.mapPartial buildForTarget targets
    end

  (* ---- Baer subplane finder ---- *)

  fun extendToBaer (p as Plane r : t, subPts : point list, targetSize : int) : point list option =
    let
      val n = List.length subPts
    in
      if n = targetSize then
        if isSubplane (p, subPts) then SOME subPts else NONE
      else if n > targetSize then NONE
      else
        (* Pick a line containing two points of subPts and try adjoining one new point on it *)
        case subPts of
          p1 :: p2 :: _ =>
            let
              val l = lineThrough (p, p1, p2)
              val lv = Vector.sub (#lines r, l - 1)
              val inS = Array.array (#numPoints r, false)
              val () = List.app (fn pt => Array.update (inS, pt - 1, true)) subPts
              fun tryIdx i =
                if i >= Vector.length lv then NONE
                else
                  let val pt = Vector.sub (lv, i)
                  in
                    if Array.sub (inS, pt - 1) then tryIdx (i + 1)
                    else
                      case subplaneClosure (p, pt :: subPts, targetSize) of
                        NONE => tryIdx (i + 1)
                      | SOME cl =>
                          (case extendToBaer (p, cl, targetSize) of
                             SOME found => SOME found
                           | NONE => tryIdx (i + 1))
                  end
            in
              tryIdx 0
            end
        | _ => NONE
    end

  fun tryQuadrangle (p : t, a : point, b : point, c : point, d : point, targetSize : int) : point list option =
    if a = b orelse a = c orelse a = d orelse b = c orelse b = d orelse c = d then NONE
    else
      let
        val lab = lineThrough (p, a, b)
        val lac = lineThrough (p, a, c)
        val lbc = lineThrough (p, b, c)
      in
        if isIncident (p, c, lab) orelse isIncident (p, d, lab)
           orelse isIncident (p, d, lac) orelse isIncident (p, d, lbc)
        then NONE
        else
          case subplaneClosure (p, [a, b, c, d], targetSize) of
            NONE => NONE
          | SOME cl => extendToBaer (p, cl, targetSize)
      end

  (* ---- Fast geometric tables and central-collineation engine for projective planes ---- *)

  type fast_plane = {
    q : int,
    v : int,
    lines0 : int vector vector,
    pencils0 : int vector vector,
    join : int array,  (* u * v + w -> l0 *)
    meet : int array,  (* l1 * v + l2 -> u0 *)
    inc : bool array   (* u0 * v + l0 -> bool *)
  }

  fun buildFastPlane (oper : string, Plane r : t) : fast_plane =
    let
      val q = #order r
      val v = #numPoints r
      val () =
        if v > 700 then
          MathError.raiseError
            (MathError.Budget, oper,
             "non-Desarguesian plane size " ^ Int.toString v
             ^ " exceeds collineation/isomorphism table budget (700)")
        else ()
      val lines0 = Vector.map (fn lv => Vector.map (fn pt => pt - 1) lv) (#lines r)
      val pencils0 = Vector.map (fn pv => Vector.map (fn l => l - 1) pv) (#pencils r)
      val join = Array.array (v * v, ~1)
      val meet = Array.array (v * v, ~1)
      val inc = Array.array (v * v, false)
      fun fillLines l0 =
        if l0 >= v then ()
        else
          let
            val lv = Vector.sub (lines0, l0)
            val len = Vector.length lv
            fun loopI i =
              if i >= len then ()
              else
                let val u = Vector.sub (lv, i)
                in
                  Array.update (inc, u * v + l0, true);
                  let
                    fun loopJ j =
                      if j >= len then ()
                      else
                        let val w = Vector.sub (lv, j)
                        in
                          Array.update (join, u * v + w, l0);
                          Array.update (join, w * v + u, l0);
                          loopJ (j + 1)
                        end
                  in loopJ (i + 1) end;
                  loopI (i + 1)
                end
          in
            loopI 0;
            fillLines (l0 + 1)
          end
      fun fillPencils u0 =
        if u0 >= v then ()
        else
          let
            val pv = Vector.sub (pencils0, u0)
            val len = Vector.length pv
            fun loopI i =
              if i >= len then ()
              else
                let val l1 = Vector.sub (pv, i)
                in
                  let
                    fun loopJ j =
                      if j >= len then ()
                      else
                        let val l2 = Vector.sub (pv, j)
                        in
                          Array.update (meet, l1 * v + l2, u0);
                          Array.update (meet, l2 * v + l1, u0);
                          loopJ (j + 1)
                        end
                  in loopJ (i + 1) end;
                  loopI (i + 1)
                end
          in
            loopI 0;
            fillPencils (u0 + 1)
          end
      val () = fillLines 0
      val () = fillPencils 0
    in
      {q = q, v = v, lines0 = lines0, pencils0 = pencils0, join = join, meet = meet, inc = inc}
    end

  (* Fast Desargues-prefiltered non-trivial (c0, axis0)-central collineations as 0-based image vectors. *)
  fun fastNonTrivialCentralColls (fp : fast_plane, c0 : int, axis0 : int) : int vector list =
    let
      val v = #v fp
      val lines0 = #lines0 fp
      val join = #join fp
      val meet = #meet fp
      val inc = #inc fp
      fun jn (a, b) = Array.sub (join, a * v + b)
      fun mt (a, b) = Array.sub (meet, a * v + b)
      fun onL (u, l) = Array.sub (inc, u * v + l)
      (* Pick x0 <> c0, x0 not on axis0 *)
      fun findX u = if u <> c0 andalso not (onL (u, axis0)) then u else findX (u + 1)
      val x0 = findX 0
      val cx0 = jn (c0, x0)
      (* Pick z0 not on axis0 and not on cx0 *)
      fun findZ u = if not (onL (u, axis0)) andalso not (onL (u, cx0)) then u else findZ (u + 1)
      val z0 = findZ 0
      val cz0 = jn (c0, z0)
      val xz0 = jn (x0, z0)
      val rXZ = mt (xz0, axis0)
      (* Pick test point w0 not on axis0, cx0, cz0, xz0 for 6-lookup Desargues pre-filter *)
      fun findW u =
        if u >= v then ~1
        else if not (onL (u, axis0)) andalso not (onL (u, cx0))
                andalso not (onL (u, cz0)) andalso not (onL (u, xz0))
        then u
        else findW (u + 1)
      val w0 = findW 0
      val cw0 = if w0 >= 0 then jn (c0, w0) else ~1
      val rXW = if w0 >= 0 then mt (jn (x0, w0), axis0) else ~1
      val rZW = if w0 >= 0 then mt (jn (z0, w0), axis0) else ~1
      val cxPts = Vector.sub (lines0, cx0)
      val nCx = Vector.length cxPts
      val img = Array.array (v, 0)
      val seen = Array.array (v, ~1)
      fun verifyLines () =
        let
          fun chkL l0 =
            if l0 >= v then true
            else
              let
                val lv = Vector.sub (lines0, l0)
                val p1 = Array.sub (img, Vector.sub (lv, 0))
                val p2 = Array.sub (img, Vector.sub (lv, 1))
                val imgL = jn (p1, p2)
                val len = Vector.length lv
                fun chkRest i =
                  if i >= len then true
                  else onL (Array.sub (img, Vector.sub (lv, i)), imgL) andalso chkRest (i + 1)
              in
                chkRest 2 andalso chkL (l0 + 1)
              end
        in
          chkL 0
        end
      fun tryTargets (ti, acc) =
        if ti >= nCx then List.rev acc
        else
          let val x' = Vector.sub (cxPts, ti)
          in
            if x' = c0 orelse x' = x0 orelse onL (x', axis0) then tryTargets (ti + 1, acc)
            else
              let
                val z' = mt (jn (x', rXZ), cz0)
                val preOk =
                  if w0 < 0 then true
                  else mt (jn (x', rXW), cw0) = mt (jn (z', rZW), cw0)
              in
                if not preOk then tryTargets (ti + 1, acc)
                else
                  let
                    fun pass1 u =
                      if u >= v then ()
                      else
                        (if u = c0 orelse onL (u, axis0) then Array.update (img, u, u)
                         else if u = x0 then Array.update (img, u, x')
                         else if not (onL (u, cx0)) then
                           let
                             val r = mt (jn (x0, u), axis0)
                             val y' = mt (jn (x', r), jn (c0, u))
                           in
                             Array.update (img, u, y')
                           end
                         else Array.update (img, u, ~1);
                         pass1 (u + 1))
                    val () = pass1 0
                    fun pass2 i =
                      if i >= nCx then ()
                      else
                        let val u = Vector.sub (cxPts, i)
                        in
                          if Array.sub (img, u) < 0 then
                            let
                              val r = mt (jn (z0, u), axis0)
                              val y' = mt (jn (z', r), cx0)
                            in
                              Array.update (img, u, y')
                            end
                          else ();
                          pass2 (i + 1)
                        end
                    val () = pass2 0
                    val stamp = ti + 1
                    fun chkBij u =
                      if u >= v then true
                      else
                        let val y = Array.sub (img, u)
                        in
                          if y < 0 orelse y >= v orelse Array.sub (seen, y) = stamp then false
                          else (Array.update (seen, y, stamp); chkBij (u + 1))
                        end
                  in
                    if chkBij 0 andalso verifyLines () then
                      tryTargets (ti + 1, Array.vector img :: acc)
                    else tryTargets (ti + 1, acc)
                  end
              end
          end
    in
      tryTargets (0, [])
    end

  fun baerSubplane (p as Plane r : t) : point list option =
    case #kind r of
      Affine => NONE
    | Projective =>
        let
          val q = #order r
          val m = isqrt q
        in
          if m < 2 orelse m * m <> q then NONE
          else
            let
              val v = #numPoints r
              val targetSize = m * m + m + 1
              (* Step 1: Canonical coordinate quadrangle {1, 2, q+1, q+2} hits PG, Hall, Hughes immediately *)
              val try1 =
                if q + 2 <= v then tryQuadrangle (p, 1, 2, q + 1, q + 2, targetSize)
                else NONE
            in
              case try1 of
                SOME b => SOME b
              | NONE =>
                  (* Step 2: Fast deterministic seeded quadrangle sampling *)
                  let
                    fun sampleLoop (rng, remaining) =
                      if remaining <= 0 then NONE
                      else
                        let
                          val (a0, r1) = Random.int (1, v) rng
                          val (b0, r2) = Random.int (1, v) r1
                          val (c0, r3) = Random.int (1, v) r2
                          val (d0, r4) = Random.int (1, v) r3
                        in
                          case tryQuadrangle (p, a0, b0, c0, d0, targetSize) of
                            SOME b => SOME b
                          | NONE => sampleLoop (r4, remaining - 1)
                        end
                    val sampleRes = sampleLoop (Random.fromSeed 0w20261229, 25000)
                  in
                    case sampleRes of
                      SOME b => SOME b
                    | NONE =>
                        (* Step 3: Fast Desargues-prefiltered homology centers (e.g. relabeled Hughes) *)
                        if v <= 400 then
                          let
                            val fp = buildFastPlane ("FinitePlane.baerSubplane", p)
                            val inc = #inc fp
                            fun scanCenter (c0, acc) =
                              if c0 >= v then List.rev acc
                              else
                                let
                                  fun hasHom l0 =
                                    if l0 >= v then false
                                    else if Array.sub (inc, c0 * v + l0) then hasHom (l0 + 1)
                                    else if not (List.null (fastNonTrivialCentralColls (fp, c0, l0))) then true
                                    else hasHom (l0 + 1)
                                in
                                  if hasHom 0 then scanCenter (c0 + 1, (c0 + 1) :: acc)
                                  else scanCenter (c0 + 1, acc)
                                end
                            val cands = scanCenter (0, [])
                          in
                            if List.length cands = targetSize andalso isSubplane (p, cands) then
                              SOME cands
                            else NONE
                          end
                        else NONE
                  end
            end
        end

  (* ---- Compact Right-Action Schreier-Sims BSGS on 0..v-1 ---- *)

  fun perm0Id (v : int) : int vector = Vector.tabulate (v, fn i => i)

  fun perm0IsId (p : int vector) : bool =
    let
      val n = Vector.length p
      fun go i = if i >= n then true else Vector.sub (p, i) = i andalso go (i + 1)
    in go 0 end

  fun perm0Comp (p : int vector, q : int vector) : int vector =
    Vector.tabulate (Vector.length p, fn i => Vector.sub (q, Vector.sub (p, i)))

  fun perm0Inv (p : int vector) : int vector =
    let
      val n = Vector.length p
      val arr = Array.array (n, 0)
      fun go i = if i >= n then Array.vector arr else (Array.update (arr, Vector.sub (p, i), i); go (i + 1))
    in go 0 end

  type bsgs_level = {
    basePt : int,
    inOrb : bool array,
    trans : int vector option array,
    orb : int list ref,
    gens : int vector list ref
  }

  type plane_bsgs = {
    v : int,
    levels : bsgs_level DynArray.t,
    strongGens : int vector DynArray.t
  }

  fun mkBsgsLevel (v : int, b : int) : bsgs_level =
    let
      val inOrb = Array.array (v, false)
      val trans = Array.array (v, NONE : int vector option)
      val () = Array.update (inOrb, b, true)
      val () = Array.update (trans, b, SOME (perm0Id v))
    in
      {basePt = b, inOrb = inOrb, trans = trans, orb = ref [b], gens = ref []}
    end

  fun bsgsCreate (v : int, basePts : int list) : plane_bsgs =
    let
      val lvls = DynArray.new (Int.max (8, List.length basePts), mkBsgsLevel (v, 0))
      val () = DynArray.clear lvls
      val () = List.app (fn b => DynArray.push (lvls, mkBsgsLevel (v, b))) basePts
      val sgs = DynArray.new (16, perm0Id v)
      val () = DynArray.clear sgs
    in
      {v = v, levels = lvls, strongGens = sgs}
    end

  fun bsgsInOrbit (bs : plane_bsgs, lvlIdx : int, y : int) : bool =
    lvlIdx < DynArray.length (#levels bs)
    andalso Array.sub (#inOrb (DynArray.sub (#levels bs, lvlIdx)), y)

  fun bsgsAddGen (bs : plane_bsgs, g0 : int vector) : bool =
    if perm0IsId g0 then false
    else
      let
        val v = #v bs
        val levels = #levels bs
        val pending = DynArray.new (16, (0, g0))
        val () = DynArray.push (pending, (0, g0))
        val addedTop = ref false

        fun insertGenAt (lvlIdx : int, gen : int vector) =
          let
            val lv = DynArray.sub (levels, lvlIdx)
            val inOrb = #inOrb lv
            val trans = #trans lv
            val orbRef = #orb lv
            val gensRef = #gens lv
            val oldPts = !orbRef
            val () = gensRef := gen :: !gensRef
            val qRef = ref ([] : int list)
            fun step (p, s) =
              let
                val uP = Option.valOf (Array.sub (trans, p))
                val q = Vector.sub (s, p)
              in
                if not (Array.sub (inOrb, q)) then
                  (Array.update (inOrb, q, true);
                   Array.update (trans, q, SOME (perm0Comp (uP, s)));
                   orbRef := q :: !orbRef;
                   qRef := q :: !qRef)
                else
                  let
                    val uQ = Option.valOf (Array.sub (trans, q))
                    val sch = perm0Comp (perm0Comp (uP, s), perm0Inv uQ)
                  in
                    if not (perm0IsId sch) then DynArray.push (pending, (lvlIdx + 1, sch)) else ()
                  end
              end
            val () = List.app (fn p => step (p, gen)) oldPts
            fun drain () =
              case !qRef of
                [] => ()
              | p :: rest =>
                  (qRef := rest;
                   List.app (fn s => step (p, s)) (!gensRef);
                   drain ())
          in
            drain ()
          end

        fun insertUpTo (targetLvl : int, gen : int vector) =
          let
            fun lp j = if j > targetLvl then () else (insertGenAt (j, gen); lp (j + 1))
          in lp 0 end

        fun siftOne (startLvl : int, perm0 : int vector) : bool =
          let
            val numLvls = DynArray.length levels
            fun loop (lvl, perm) =
              if perm0IsId perm then false
              else if lvl >= numLvls then
                let
                  fun firstMoved i =
                    if i >= v then ~1
                    else if Vector.sub (perm, i) <> i then i
                    else firstMoved (i + 1)
                  val bNew = firstMoved 0
                in
                  if bNew < 0 then false
                  else
                    (DynArray.push (levels, mkBsgsLevel (v, bNew));
                     insertUpTo (numLvls, perm);
                     true)
                end
              else
                let
                  val lv = DynArray.sub (levels, lvl)
                  val b = #basePt lv
                  val y = Vector.sub (perm, b)
                in
                  if Array.sub (#inOrb lv, y) then
                    let
                      val uY = Option.valOf (Array.sub (#trans lv, y))
                    in
                      loop (lvl + 1, perm0Comp (perm, perm0Inv uY))
                    end
                  else
                    (insertUpTo (lvl, perm); true)
                end
          in
            loop (startLvl, perm0)
          end

        fun process idx =
          if idx >= DynArray.length pending then ()
          else
            let
              val (lvl, h) = DynArray.sub (pending, idx)
              val res = siftOne (lvl, h)
            in
              if idx = 0 andalso res then
                (addedTop := true; DynArray.push (#strongGens bs, g0))
              else ();
              process (idx + 1)
            end
        val () = process 0
      in
        !addedTop
      end

  fun bsgsOrder (bs : plane_bsgs) : IntInf.int =
    let
      val levels = #levels bs
      val n = DynArray.length levels
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, IntInf.* (acc, IntInf.fromInt (List.length (!(#orb (DynArray.sub (levels, i)))))))
    in
      go (0, z1)
    end

  fun bsgsStrongGens (bs : plane_bsgs) : Perm.t list =
    let
      val sgs = #strongGens bs
      val n = DynArray.length sgs
    in
      List.tabulate (n, fn i =>
        let val g = DynArray.sub (sgs, i)
        in Perm.fromImages (Vector.tabulate (Vector.length g, fn j => Vector.sub (g, j) + 1)) end)
    end

  fun bsgsOrbits (bs : plane_bsgs) : int list list =
    let
      val v = #v bs
      val parent = Array.tabulate (v, fn i => i)
      fun find x =
        let val p = Array.sub (parent, x)
        in if p = x then x else let val r = find p in Array.update (parent, x, r); r end end
      fun union (a, b) =
        let val ra = find a val rb = find b
        in if ra <> rb then (if ra < rb then Array.update (parent, rb, ra) else Array.update (parent, ra, rb)) else () end
      val sgs = #strongGens bs
      val nSg = DynArray.length sgs
      fun applyAll i =
        if i >= nSg then ()
        else
          let val g = DynArray.sub (sgs, i)
          in
            Vector.appi (fn (u, w) => union (u, w)) g;
            applyAll (i + 1)
          end
      val () = applyAll 0
      fun group (u, mp) =
        if u >= v then mp
        else
          let
            val r = find u
            val cur = case IntMap.find (mp, r) of NONE => [] | SOME xs => xs
          in
            group (u + 1, IntMap.insert (mp, r, (u + 1) :: cur))
          end
      val orbs = List.map (fn (_, xs) => List.rev xs) (IntMap.toList (group (0, IntMap.empty)))
    in
      ListSort.sort cmpIntList orbs
    end

  (* ---- Invariant Point/Line Coloring + Staged Basis Propagation for Non-Desarguesian Planes ---- *)

  type plane_coloring = {
    ptColor : int vector,
    lineColor : int vector,
    ptHist : (int * int * int * int) list,
    lineHist : (int * int * int * int) list,
    refinedPtCounts : int list,
    refinedLnCounts : int list,
    seedGens : int vector list
  }

  fun cmpInt3 ((a1, b1, c1), (a2, b2, c2)) =
    case Int.compare (a1, a2) of
      EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (c1, c2) | o2 => o2)
    | o1 => o1

  fun cmpInt4 ((a1, b1, c1, d1), (a2, b2, c2, d2)) =
    case Int.compare (a1, a2) of
      EQUAL => cmpInt3 ((b1, c1, d1), (b2, c2, d2))
    | o1 => o1

  fun cmpRefSig ((c1, l1 : int list), (c2, l2 : int list)) =
    case Int.compare (c1, c2) of
      EQUAL => cmpIntList (l1, l2)
    | o1 => o1

  fun computeInvariantColoring (fp : fast_plane, fixedLine0Opt : int option) : plane_coloring =
    let
      val v = #v fp
      val lines0 = #lines0 fp
      val pencils0 = #pencils0 fp
      val inc = #inc fp
      val elatPt = Array.array (v, 0)
      val elatLine = Array.array (v, 0)
      val homPt = Array.array (v, 0)
      val homLine = Array.array (v, 0)
      val seedAcc = ref ([] : int vector list)
      (* Helper: if fixedLine0Opt is SOME fl0, only keep seed collineations fixing fl0 *)
      fun keepsFixed (g : int vector) : bool =
        case fixedLine0Opt of
          NONE => true
        | SOME fl0 =>
            let val lv = Vector.sub (lines0, fl0)
            in Vector.all (fn u => Array.sub (inc, Vector.sub (g, u) * v + fl0)) lv end
      (* Pass 1: Elations (incident pairs) *)
      fun scanElat l0 =
        if l0 >= v then ()
        else
          let
            val lv = Vector.sub (lines0, l0)
            val len = Vector.length lv
            fun loop i =
              if i >= len then ()
              else
                let
                  val c0 = Vector.sub (lv, i)
                  val cols = fastNonTrivialCentralColls (fp, c0, l0)
                  val cnt = List.length cols
                in
                  if cnt > 0 then
                    (Array.update (elatPt, c0, Array.sub (elatPt, c0) + cnt);
                     Array.update (elatLine, l0, Array.sub (elatLine, l0) + cnt);
                     List.app (fn g => if keepsFixed g then seedAcc := g :: !seedAcc else ()) cols)
                  else ();
                  loop (i + 1)
                end
          in
            loop 0;
            scanElat (l0 + 1)
          end
      val () = scanElat 0
      fun isUniformArr (arr : int array) : bool =
        let
          val x0 = Array.sub (arr, 0)
          fun chk i = if i >= v then true else Array.sub (arr, i) = x0 andalso chk (i + 1)
        in chk 1 end
      (* Pass 2: Homologies (only when elations do not split points or lines, e.g. Hughes planes) *)
      val () =
        if isUniformArr elatPt andalso isUniformArr elatLine andalso v <= 300 then
          let
            fun scanHom c0 =
              if c0 >= v then ()
              else
                let
                  fun loopL l0 =
                    if l0 >= v then ()
                    else if Array.sub (inc, c0 * v + l0) then loopL (l0 + 1)
                    else
                      let
                        val cols = fastNonTrivialCentralColls (fp, c0, l0)
                        val cnt = List.length cols
                      in
                        if cnt > 0 then
                          (Array.update (homPt, c0, Array.sub (homPt, c0) + cnt);
                           Array.update (homLine, l0, Array.sub (homLine, l0) + cnt);
                           List.app (fn g => if keepsFixed g then seedAcc := g :: !seedAcc else ()) cols)
                        else ();
                        loopL (l0 + 1)
                      end
                in
                  loopL 0;
                  scanHom (c0 + 1)
                end
          in
            scanHom 0
          end
        else ()
      fun ptKey0 u =
        let
          val onF =
            case fixedLine0Opt of
              NONE => 0
            | SOME fl0 => if Array.sub (inc, u * v + fl0) then 1 else 0
        in
          (onF, Array.sub (elatPt, u), Array.sub (homPt, u))
        end
      fun lineKey0 l =
        let
          val isF =
            case fixedLine0Opt of
              NONE => 0
            | SOME fl0 => if l = fl0 then 1 else 0
        in
          (isF, Array.sub (elatLine, l), Array.sub (homLine, l))
        end
      fun compressKeys (cmp : 'a * 'a -> order, keys : 'a vector) : int vector * ('a * int) list =
        let
          val pairs = List.tabulate (v, fn i => (Vector.sub (keys, i), i))
          val sorted = ListSort.sort (fn ((k1, _), (k2, _)) => cmp (k1, k2)) pairs
          val colArr = Array.array (v, 0)
          fun assign ([], _, _, _, hist) = List.rev hist
            | assign ((k, idx) :: rest, prevOpt, cid, cnt, hist) =
                case prevOpt of
                  NONE =>
                    (Array.update (colArr, idx, 0);
                     assign (rest, SOME k, 0, 1, hist))
                | SOME pk =>
                    if cmp (k, pk) = EQUAL then
                      (Array.update (colArr, idx, cid);
                       assign (rest, prevOpt, cid, cnt + 1, hist))
                    else
                      (Array.update (colArr, idx, cid + 1);
                       assign (rest, SOME k, cid + 1, 1, (pk, cnt) :: hist))
          val hist0 =
            case sorted of
              [] => []
            | _ =>
                let
                  fun assignAll ([], _, _, _) = []
                    | assignAll ((k0, i0) :: rest, _, _, _) =
                        let
                          val () = Array.update (colArr, i0, 0)
                          fun go ([], pk, cid, cnt, acc) = List.rev ((pk, cnt) :: acc)
                            | go ((k, idx) :: xs, pk, cid, cnt, acc) =
                                if cmp (k, pk) = EQUAL then
                                  (Array.update (colArr, idx, cid);
                                   go (xs, pk, cid, cnt + 1, acc))
                                else
                                  (Array.update (colArr, idx, cid + 1);
                                   go (xs, k, cid + 1, 1, (pk, cnt) :: acc))
                        in
                          go (rest, k0, 0, 1, [])
                        end
                in
                  assignAll (sorted, NONE, 0, 0)
                end
          val _ = assign
        in
          (Array.vector colArr, hist0)
        end
      val (ptC0, ptH0) = compressKeys (cmpInt3, Vector.tabulate (v, ptKey0))
      val (lnC0, lnH0) = compressKeys (cmpInt3, Vector.tabulate (v, lineKey0))
      fun refine (ptC, lnC, ptCnts, lnCnts, round) =
        if round >= 8 then (ptC, lnC, ptCnts, lnCnts)
        else
          let
            val lnSigs = Vector.tabulate (v, fn l =>
              (Vector.sub (lnC, l),
               ListSort.sort Int.compare (Vector.foldr (fn (u, a) => Vector.sub (ptC, u) :: a) [] (Vector.sub (lines0, l)))))
            val (lnC', lnH') = compressKeys (cmpRefSig, lnSigs)
            val ptSigs = Vector.tabulate (v, fn u =>
              (Vector.sub (ptC, u),
               ListSort.sort Int.compare (Vector.foldr (fn (l, a) => Vector.sub (lnC', l) :: a) [] (Vector.sub (pencils0, u)))))
            val (ptC', ptH') = compressKeys (cmpRefSig, ptSigs)
            val nextPtCnts = List.map #2 ptH'
            val nextLnCnts = List.map #2 lnH'
          in
            if List.length nextPtCnts = List.length ptCnts
               andalso List.length nextLnCnts = List.length lnCnts
            then (ptC', lnC', nextPtCnts, nextLnCnts)
            else refine (ptC', lnC', nextPtCnts, nextLnCnts, round + 1)
          end
      val (ptColor, lineColor, refPtCnts, refLnCnts) =
        refine (ptC0, lnC0, List.map #2 ptH0, List.map #2 lnH0, 0)
      fun hist4 (h : ((int * int * int) * int) list) =
        List.map (fn ((a, b, c), cnt) => (a, b, c, cnt)) h
    in
      {
        ptColor = ptColor,
        lineColor = lineColor,
        ptHist = hist4 ptH0,
        lineHist = hist4 lnH0,
        refinedPtCounts = refPtCnts,
        refinedLnCounts = refLnCnts,
        seedGens = !seedAcc
      }
    end

  datatype prop_step =
      LineFromPts of int * int * int   (* line l = join(p1, p2) *)
    | PtFromLines of int * int * int   (* point p = meet(l1, l2) *)

  type basis_stage = {
    basePt : int,
    baseColor : int,
    onLineOpt : int option,
    reqLines : (int * bool) list,
    steps : prop_step list
  }

  type basis_plan = {
    initPts : (int * int) list,    (* singleton (pt0, color) *)
    initLines : (int * int) list,  (* singleton (line0, color) *)
    initSteps : prop_step list,
    stages : basis_stage list
  }

  fun buildBasisPlan (fp : fast_plane, ptColor : int vector, lineColor : int vector) : basis_plan =
    let
      val v = #v fp
      val lines0 = #lines0 fp
      val join = #join fp
      val meet = #meet fp
      val inc = #inc fp
      (* Count color cell sizes *)
      val maxPC = Vector.foldl Int.max 0 ptColor
      val maxLC = Vector.foldl Int.max 0 lineColor
      val ptCellCnt = Array.array (maxPC + 1, 0)
      val lnCellCnt = Array.array (maxLC + 1, 0)
      val () = Vector.app (fn c => Array.update (ptCellCnt, c, Array.sub (ptCellCnt, c) + 1)) ptColor
      val () = Vector.app (fn c => Array.update (lnCellCnt, c, Array.sub (lnCellCnt, c) + 1)) lineColor
      val knownPt = Array.array (v, false)
      val knownLn = Array.array (v, false)
      val knownPtList = DynArray.new (v, 0)
      val knownLnList = DynArray.new (v, 0)
      fun markPt u =
        if Array.sub (knownPt, u) then false
        else (Array.update (knownPt, u, true); DynArray.push (knownPtList, u); true)
      fun markLn l =
        if Array.sub (knownLn, l) then false
        else (Array.update (knownLn, l, true); DynArray.push (knownLnList, l); true)
      (* Seed singleton color cells *)
      val initPts =
        let
          fun go (u, acc) =
            if u >= v then List.rev acc
            else
              let val c = Vector.sub (ptColor, u)
              in
                if Array.sub (ptCellCnt, c) = 1 then
                  (ignore (markPt u); go (u + 1, (u, c) :: acc))
                else go (u + 1, acc)
              end
        in go (0, []) end
      val initLines =
        let
          fun go (l, acc) =
            if l >= v then List.rev acc
            else
              let val c = Vector.sub (lineColor, l)
              in
                if Array.sub (lnCellCnt, c) = 1 then
                  (ignore (markLn l); go (l + 1, (l, c) :: acc))
                else go (l + 1, acc)
              end
        in go (0, []) end
      val pCursor = ref 0
      val lCursor = ref 0
      fun propagate () : prop_step list =
        let
          val steps = ref ([] : prop_step list)
          fun loop () =
            if !pCursor < DynArray.length knownPtList then
              let
                val idx = !pCursor
                val () = pCursor := idx + 1
                val pNew = DynArray.sub (knownPtList, idx)
                fun joinPrev j =
                  if j >= idx then ()
                  else
                    let
                      val pOld = DynArray.sub (knownPtList, j)
                      val l = Array.sub (join, pOld * v + pNew)
                    in
                      if markLn l then steps := LineFromPts (l, pOld, pNew) :: !steps else ();
                      joinPrev (j + 1)
                    end
              in
                joinPrev 0;
                loop ()
              end
            else if !lCursor < DynArray.length knownLnList then
              let
                val idx = !lCursor
                val () = lCursor := idx + 1
                val lNew = DynArray.sub (knownLnList, idx)
                fun meetPrev j =
                  if j >= idx then ()
                  else
                    let
                      val lOld = DynArray.sub (knownLnList, j)
                      val pt = Array.sub (meet, lOld * v + lNew)
                    in
                      if markPt pt then steps := PtFromLines (pt, lOld, lNew) :: !steps else ();
                      meetPrev (j + 1)
                    end
              in
                meetPrev 0;
                loop ()
              end
            else List.rev (!steps)
        in
          loop ()
        end
      val initSteps = propagate ()
      (* Greedily pick next unknown basis point minimizing candidate branching,
         ensuring we form a non-collinear quadrangle first (never picking a 3rd point
         on a line already containing >= 2 known points while knownPtCount < 4 or
         all known lines have no quadrangle yet). *)
      fun lineHasTwoKnown (l0 : int) : bool =
        let
          val lv = Vector.sub (lines0, l0)
          val len = Vector.length lv
          fun cnt (i, c) =
            if c >= 2 then true
            else if i >= len then false
            else if Array.sub (knownPt, Vector.sub (lv, i)) then cnt (i + 1, c + 1)
            else cnt (i + 1, c)
        in
          cnt (0, 0)
        end
      fun countKnownJoinLines () : int =
        let
          val nKL = DynArray.length knownLnList
          fun go (i, c) =
            if i >= nKL then c
            else if lineHasTwoKnown (DynArray.sub (knownLnList, i)) then go (i + 1, c + 1)
            else go (i + 1, c)
        in
          go (0, 0)
        end
      fun pickNext () : (int * int option) option =
        let
          val needQuad = countKnownJoinLines () < 6
          fun isBlockedByCollinearity (u : int) : bool =
            if not needQuad then false
            else
              let
                val nKL = DynArray.length knownLnList
                fun chk i =
                  if i >= nKL then false
                  else
                    let val l0 = DynArray.sub (knownLnList, i)
                    in
                      (Array.sub (inc, u * v + l0) andalso lineHasTwoKnown l0)
                      orelse chk (i + 1)
                    end
              in
                chk 0
              end
          (* Look for an unknown point on an already-known line with smallest matching-color count *)
          val nKL = DynArray.length knownLnList
          fun scanLines (li, bestOpt) =
            if li >= nKL then bestOpt
            else
              let
                val l0 = DynArray.sub (knownLnList, li)
              in
                if needQuad andalso lineHasTwoKnown l0 then scanLines (li + 1, bestOpt)
                else
                  let
                    val lv = Vector.sub (lines0, l0)
                    val len = Vector.length lv
                    fun scanPts (pi, bOpt) =
                      if pi >= len then bOpt
                      else
                        let val u = Vector.sub (lv, pi)
                        in
                          if Array.sub (knownPt, u) orelse isBlockedByCollinearity u then
                            scanPts (pi + 1, bOpt)
                          else
                            let
                              val cu = Vector.sub (ptColor, u)
                              val cnt =
                                Vector.foldl (fn (w, a) =>
                                  if not (Array.sub (knownPt, w)) andalso Vector.sub (ptColor, w) = cu then a + 1 else a)
                                  0 lv
                              val bOpt' =
                                case bOpt of
                                  NONE => SOME (cnt, u, SOME l0)
                                | SOME (bc, _, _) => if cnt < bc then SOME (cnt, u, SOME l0) else bOpt
                            in
                              scanPts (pi + 1, bOpt')
                            end
                        end
                  in
                    scanLines (li + 1, scanPts (0, bestOpt))
                  end
              end
          (* Also check all unknown points globally by remaining cell size *)
          fun scanGlobal (u, bestOpt) =
            if u >= v then bestOpt
            else if Array.sub (knownPt, u) orelse isBlockedByCollinearity u then scanGlobal (u + 1, bestOpt)
            else
              let
                val cu = Vector.sub (ptColor, u)
                val cnt = Array.sub (ptCellCnt, cu)
                val bestOpt' =
                  case bestOpt of
                    NONE => SOME (cnt, u, NONE)
                  | SOME (bc, _, _) => if cnt < bc then SOME (cnt, u, NONE) else bestOpt
              in
                scanGlobal (u + 1, bestOpt')
              end
          val best0 = scanLines (0, NONE)
          val best1 = scanGlobal (0, best0)
        in
          case best1 of
            NONE => NONE
          | SOME (_, u, lOpt) => SOME (u, lOpt)
        end
      fun buildStages acc =
        if DynArray.length knownPtList >= v then List.rev acc
        else
          case pickNext () of
            NONE => List.rev acc
          | SOME (u, onLineOpt) =>
              let
                val nKL = DynArray.length knownLnList
                (* Capture incidence constraints with all currently known lines (cap at 16 for O(1) filtering) *)
                val reqLines =
                  let
                    fun collect (i, a) =
                      if i >= nKL orelse i >= 16 then List.rev a
                      else
                        let val l0 = DynArray.sub (knownLnList, i)
                        in collect (i + 1, (l0, Array.sub (inc, u * v + l0)) :: a) end
                  in collect (0, []) end
                val _ = markPt u
                val steps = propagate ()
                val st = {
                  basePt = u,
                  baseColor = Vector.sub (ptColor, u),
                  onLineOpt = onLineOpt,
                  reqLines = reqLines,
                  steps = steps
                }
              in
                buildStages (st :: acc)
              end
    in
      {
        initPts = initPts,
        initLines = initLines,
        initSteps = initSteps,
        stages = buildStages []
      }
    end

  (* Shared mutable propagation state for staged backtrack search mapping fp1 -> fp2 *)
  fun runPropSteps (fp2 : fast_plane, ptColor1 : int vector, lineColor1 : int vector,
                    ptColor2 : int vector, lineColor2 : int vector,
                    imgPt : int array, imgLn : int array,
                    usedPt : bool array, usedLn : bool array,
                    steps : prop_step list)
      : (int list * int list) option =
    let
      val v = #v fp2
      val join2 = #join fp2
      val meet2 = #meet fp2
      fun undo (pts, lns) =
        (List.app (fn p1 =>
           let val p2 = Array.sub (imgPt, p1)
           in Array.update (imgPt, p1, ~1); if p2 >= 0 then Array.update (usedPt, p2, false) else () end) pts;
         List.app (fn l1 =>
           let val l2 = Array.sub (imgLn, l1)
           in Array.update (imgLn, l1, ~1); if l2 >= 0 then Array.update (usedLn, l2, false) else () end) lns)
      fun exec ([], addedP, addedL) = SOME (addedP, addedL)
        | exec (LineFromPts (l1, p1a, p1b) :: rest, addedP, addedL) =
            let
              val q1 = Array.sub (imgPt, p1a)
              val q2 = Array.sub (imgPt, p1b)
            in
              if q1 < 0 orelse q2 < 0 orelse q1 = q2 then (undo (addedP, addedL); NONE)
              else
                let val l2 = Array.sub (join2, q1 * v + q2)
                in
                  if Vector.sub (lineColor2, l2) <> Vector.sub (lineColor1, l1)
                     orelse Array.sub (usedLn, l2)
                  then (undo (addedP, addedL); NONE)
                  else
                    (Array.update (imgLn, l1, l2);
                     Array.update (usedLn, l2, true);
                     exec (rest, addedP, l1 :: addedL))
                end
            end
        | exec (PtFromLines (p1, l1a, l1b) :: rest, addedP, addedL) =
            let
              val m1 = Array.sub (imgLn, l1a)
              val m2 = Array.sub (imgLn, l1b)
            in
              if m1 < 0 orelse m2 < 0 orelse m1 = m2 then (undo (addedP, addedL); NONE)
              else
                let val p2 = Array.sub (meet2, m1 * v + m2)
                in
                  if Vector.sub (ptColor2, p2) <> Vector.sub (ptColor1, p1)
                     orelse Array.sub (usedPt, p2)
                  then (undo (addedP, addedL); NONE)
                  else
                    (Array.update (imgPt, p1, p2);
                     Array.update (usedPt, p2, true);
                     exec (rest, p1 :: addedP, addedL))
                end
            end
    in
      exec (steps, [], [])
    end

  fun verifyFastIso (fp1 : fast_plane, fp2 : fast_plane, imgPt : int array, imgLn : int array) : bool =
    let
      val v = #v fp1
      val lines1 = #lines0 fp1
      val inc2 = #inc fp2
      fun chkLine l1 =
        if l1 >= v then true
        else
          let
            val l2 = Array.sub (imgLn, l1)
            val lv = Vector.sub (lines1, l1)
            val len = Vector.length lv
            fun chkPts i =
              if i >= len then true
              else
                let val p2 = Array.sub (imgPt, Vector.sub (lv, i))
                in
                  p2 >= 0 andalso Array.sub (inc2, p2 * v + l2) andalso chkPts (i + 1)
                end
          in
            l2 >= 0 andalso chkPts 0 andalso chkLine (l1 + 1)
          end
    in
      chkLine 0
    end

  fun stageCandidates (fp2 : fast_plane, ptColor2 : int vector,
                       imgLn : int array, usedPt : bool array, st : basis_stage) : int list =
    let
      val v = #v fp2
      val inc2 = #inc fp2
      val lines2 = #lines0 fp2
      val targetC = #baseColor st
      val reqs = #reqLines st
      fun okCand q =
        not (Array.sub (usedPt, q))
        andalso Vector.sub (ptColor2, q) = targetC
        andalso List.all (fn (l1, wantOn) =>
          let val l2 = Array.sub (imgLn, l1)
          in l2 >= 0 andalso Array.sub (inc2, q * v + l2) = wantOn end) reqs
    in
      case #onLineOpt st of
        SOME l1 =>
          let
            val l2 = Array.sub (imgLn, l1)
            val lv = Vector.sub (lines2, l2)
          in
            Vector.foldr (fn (q, acc) => if okCand q then q :: acc else acc) [] lv
          end
      | NONE =>
          let
            fun collect (q, acc) =
              if q < 0 then acc
              else if okCand q then collect (q - 1, q :: acc)
              else collect (q - 1, acc)
          in
            collect (v - 1, [])
          end
    end

  (* Exact bottom-up stabilizer search for Aut(P) (optionally fixing line `fixedLine0Opt`). *)
  fun nonDesarguesCollineationGroup (proj : t, fixedLine0Opt : int option) : plane_bsgs =
    let
      val fp = buildFastPlane ("FinitePlane.collineationGroup", proj)
      val v = #v fp
      val col = computeInvariantColoring (fp, fixedLine0Opt)
      val ptColor = #ptColor col
      val lineColor = #lineColor col
      val plan = buildBasisPlan (fp, ptColor, lineColor)
      val stageVec = Vector.fromList (#stages plan)
      val k = Vector.length stageVec
      val basePts = List.tabulate (k, fn i => #basePt (Vector.sub (stageVec, i)))
      val bs = bsgsCreate (v, basePts)
      val () = List.app (fn g => ignore (bsgsAddGen (bs, g))) (#seedGens col)
      val imgPt = Array.array (v, ~1)
      val imgLn = Array.array (v, ~1)
      val usedPt = Array.array (v, false)
      val usedLn = Array.array (v, false)
      (* Apply stage 0 singletons *)
      val () = List.app (fn (u, _) => (Array.update (imgPt, u, u); Array.update (usedPt, u, true))) (#initPts plan)
      val () = List.app (fn (l, _) => (Array.update (imgLn, l, l); Array.update (usedLn, l, true))) (#initLines plan)
      val _ = runPropSteps (fp, ptColor, lineColor, ptColor, lineColor, imgPt, imgLn, usedPt, usedLn, #initSteps plan)
      fun undoList (pts, lns) =
        (List.app (fn p1 =>
           let val p2 = Array.sub (imgPt, p1)
           in Array.update (imgPt, p1, ~1); if p2 >= 0 then Array.update (usedPt, p2, false) else () end) pts;
         List.app (fn l1 =>
           let val l2 = Array.sub (imgLn, l1)
           in Array.update (imgLn, l1, ~1); if l2 >= 0 then Array.update (usedLn, l2, false) else () end) lns)
      fun pruneCandsByBsgs (fixedQ : int list, cands : int list) : int list =
        let
          val sgs = #strongGens bs
          val nSg = DynArray.length sgs
          fun collectStab (i, acc) =
            if i >= nSg then acc
            else
              let val g = DynArray.sub (sgs, i)
              in
                if List.all (fn x => Vector.sub (g, x) = x) fixedQ then collectStab (i + 1, g :: acc)
                else collectStab (i + 1, acc)
              end
          val stabGens = collectStab (0, [])
        in
          if List.null stabGens then cands
          else
            let
              val parent = Array.tabulate (v, fn i => i)
              fun find x =
                let val p = Array.sub (parent, x)
                in if p = x then x else let val r = find p in Array.update (parent, x, r); r end end
              fun union (a, b) =
                let val ra = find a val rb = find b
                in if ra <> rb then (if ra < rb then Array.update (parent, rb, ra) else Array.update (parent, ra, rb)) else () end
              val () = List.app (fn g => Vector.appi (fn (u, w) => union (u, w)) g) stabGens
              val seenRep = Array.array (v, false)
              fun keep ([], acc) = List.rev acc
                | keep (q :: qs, acc) =
                    let val r = find q
                    in
                      if Array.sub (seenRep, r) then keep (qs, acc)
                      else (Array.update (seenRep, r, true); keep (qs, q :: acc))
                    end
            in
              keep (cands, [])
            end
        end
      (* Search for ONE valid automorphism completing stages depth .. k-1 *)
      fun findOne (depth : int, fixedQ : int list) : int vector option =
        if depth >= k then
          if verifyFastIso (fp, fp, imgPt, imgLn) then SOME (Array.vector imgPt) else NONE
        else
          let
            val st = Vector.sub (stageVec, depth)
            val bp = #basePt st
            val rawCands = stageCandidates (fp, ptColor, imgLn, usedPt, st)
            val cands = pruneCandsByBsgs (fixedQ, rawCands)
            fun tryCands [] = NONE
              | tryCands (q :: qs) =
                  let
                    val () = Array.update (imgPt, bp, q)
                    val () = Array.update (usedPt, q, true)
                    val propRes =
                      runPropSteps (fp, ptColor, lineColor, ptColor, lineColor, imgPt, imgLn, usedPt, usedLn, #steps st)
                  in
                    case propRes of
                      NONE =>
                        (Array.update (imgPt, bp, ~1);
                         Array.update (usedPt, q, false);
                         tryCands qs)
                    | SOME (ap, al) =>
                        let val found = findOne (depth + 1, q :: fixedQ)
                        in
                          undoList (ap, al);
                          Array.update (imgPt, bp, ~1);
                          Array.update (usedPt, q, false);
                          case found of
                            SOME perm => SOME perm
                          | NONE => tryCands qs
                        end
                  end
          in
            tryCands cands
          end
      (* Bottom-up: compute G^{(k-1)}, then G^{(k-2)}, ..., down to G^{(0)} *)
      fun fixPrefixAndSolve (d : int) =
        if d < 0 then ()
        else
          let
            (* Fix stages 0 .. d - 1 to identity *)
            fun applyPrefix (i, undoAcc, fixedAcc) =
              if i >= d then (undoAcc, fixedAcc)
              else
                let
                  val st = Vector.sub (stageVec, i)
                  val bp = #basePt st
                  val () = Array.update (imgPt, bp, bp)
                  val () = Array.update (usedPt, bp, true)
                  val (ap, al) =
                    Option.valOf
                      (runPropSteps (fp, ptColor, lineColor, ptColor, lineColor, imgPt, imgLn, usedPt, usedLn, #steps st))
                in
                  applyPrefix (i + 1, (bp :: ap, al) :: undoAcc, bp :: fixedAcc)
                end
            val (prefixUndo, prefixFixed) = applyPrefix (0, [], [])
            val stD = Vector.sub (stageVec, d)
            val bpD = #basePt stD
            val candsD = stageCandidates (fp, ptColor, imgLn, usedPt, stD)
            val () =
              List.app (fn q =>
                if bsgsInOrbit (bs, d, q) then ()
                else
                  let
                    val () = Array.update (imgPt, bpD, q)
                    val () = Array.update (usedPt, q, true)
                    val propRes =
                      runPropSteps (fp, ptColor, lineColor, ptColor, lineColor, imgPt, imgLn, usedPt, usedLn, #steps stD)
                  in
                    case propRes of
                      NONE =>
                        (Array.update (imgPt, bpD, ~1);
                         Array.update (usedPt, q, false))
                    | SOME (ap, al) =>
                        let val found = findOne (d + 1, q :: prefixFixed)
                        in
                          undoList (ap, al);
                          Array.update (imgPt, bpD, ~1);
                          Array.update (usedPt, q, false);
                          case found of
                            SOME perm => ignore (bsgsAddGen (bs, perm))
                          | NONE => ()
                        end
                  end) candsD
            val () = List.app undoList prefixUndo
          in
            fixPrefixAndSolve (d - 1)
          end
      val () = fixPrefixAndSolve (k - 1)
    in
      bs
    end

  (* Exact geometric isomorphism search between non-Desarguesian projective planes (with optional fixed line). *)
  fun nonDesarguesIsomorphic (proj1 : t, fixed1Opt : int option,
                              proj2 : t, fixed2Opt : int option) : int vector option =
    let
      val fp1 = buildFastPlane ("FinitePlane.isIsomorphic", proj1)
      val fp2 = buildFastPlane ("FinitePlane.isIsomorphic", proj2)
      val v = #v fp1
      val col1 = computeInvariantColoring (fp1, fixed1Opt)
      val col2 = computeInvariantColoring (fp2, fixed2Opt)
    in
      if #ptHist col1 <> #ptHist col2 orelse #lineHist col1 <> #lineHist col2
         orelse #refinedPtCounts col1 <> #refinedPtCounts col2
         orelse #refinedLnCounts col1 <> #refinedLnCounts col2
      then NONE
      else
        let
          val ptC1 = #ptColor col1
          val lnC1 = #lineColor col1
          val ptC2 = #ptColor col2
          val lnC2 = #lineColor col2
          val plan = buildBasisPlan (fp1, ptC1, lnC1)
          val stageVec = Vector.fromList (#stages plan)
          val k = Vector.length stageVec
          (* Seed a known subgroup H <= Aut(proj2) for orbit pruning of candidates in proj2 *)
          val bs2 = bsgsCreate (v, [])
          val () = List.app (fn g => ignore (bsgsAddGen (bs2, g))) (#seedGens col2)
          val hGens =
            List.tabulate (DynArray.length (#strongGens bs2), fn i => DynArray.sub (#strongGens bs2, i))
          fun pruneByStabilizer (fixedQ : int list, cands : int list) : int list =
            let
              val stabGens = List.filter (fn g => List.all (fn x => Vector.sub (g, x) = x) fixedQ) hGens
            in
              if List.null stabGens then cands
              else
                let
                  val parent = Array.tabulate (v, fn i => i)
                  fun find x =
                    let val p = Array.sub (parent, x)
                    in if p = x then x else let val r = find p in Array.update (parent, x, r); r end end
                  fun union (a, b) =
                    let val ra = find a val rb = find b
                    in if ra <> rb then (if ra < rb then Array.update (parent, rb, ra) else Array.update (parent, ra, rb)) else () end
                  val () = List.app (fn g => Vector.appi (fn (u, w) => union (u, w)) g) stabGens
                  val seenRep = Array.array (v, false)
                  fun keep ([], acc) = List.rev acc
                    | keep (q :: qs, acc) =
                        let val r = find q
                        in
                          if Array.sub (seenRep, r) then keep (qs, acc)
                          else (Array.update (seenRep, r, true); keep (qs, q :: acc))
                        end
                in
                  keep (cands, [])
                end
            end
          val imgPt = Array.array (v, ~1)
          val imgLn = Array.array (v, ~1)
          val usedPt = Array.array (v, false)
          val usedLn = Array.array (v, false)
          (* Match stage-0 singletons of proj1 to unique same-color singletons of proj2 *)
          fun findUniqueColor (vec : int vector, c : int) : int option =
            let
              fun go (i, found) =
                if i >= v then found
                else if Vector.sub (vec, i) = c then
                  (case found of NONE => go (i + 1, SOME i) | SOME _ => NONE)
                else go (i + 1, found)
            in go (0, NONE) end
          val okInitP =
            List.all (fn (u1, c) =>
              case findUniqueColor (ptC2, c) of
                SOME u2 => (Array.update (imgPt, u1, u2); Array.update (usedPt, u2, true); true)
              | NONE => false) (#initPts plan)
          val okInitL =
            okInitP andalso
            List.all (fn (l1, c) =>
              case findUniqueColor (lnC2, c) of
                SOME l2 => (Array.update (imgLn, l1, l2); Array.update (usedLn, l2, true); true)
              | NONE => false) (#initLines plan)
          fun undoList (pts, lns) =
            (List.app (fn p1 =>
               let val p2 = Array.sub (imgPt, p1)
               in Array.update (imgPt, p1, ~1); if p2 >= 0 then Array.update (usedPt, p2, false) else () end) pts;
             List.app (fn l1 =>
               let val l2 = Array.sub (imgLn, l1)
               in Array.update (imgLn, l1, ~1); if l2 >= 0 then Array.update (usedLn, l2, false) else () end) lns)
        in
          if not okInitL then NONE
          else
            case runPropSteps (fp2, ptC1, lnC1, ptC2, lnC2, imgPt, imgLn, usedPt, usedLn, #initSteps plan) of
              NONE => NONE
            | SOME _ =>
                let
                  fun search (depth : int, fixedQ : int list) : int vector option =
                    if depth >= k then
                      if verifyFastIso (fp1, fp2, imgPt, imgLn) then SOME (Array.vector imgPt) else NONE
                    else
                      let
                        val st = Vector.sub (stageVec, depth)
                        val bp = #basePt st
                        val rawCands = stageCandidates (fp2, ptC2, imgLn, usedPt, st)
                        val cands = pruneByStabilizer (fixedQ, rawCands)
                        fun tryCands [] = NONE
                          | tryCands (q :: qs) =
                              let
                                val () = Array.update (imgPt, bp, q)
                                val () = Array.update (usedPt, q, true)
                                val propRes =
                                  runPropSteps (fp2, ptC1, lnC1, ptC2, lnC2, imgPt, imgLn, usedPt, usedLn, #steps st)
                              in
                                case propRes of
                                  NONE =>
                                    (Array.update (imgPt, bp, ~1);
                                     Array.update (usedPt, q, false);
                                     tryCands qs)
                                | SOME (ap, al) =>
                                    let val found = search (depth + 1, q :: fixedQ)
                                    in
                                      undoList (ap, al);
                                      Array.update (imgPt, bp, ~1);
                                      Array.update (usedPt, q, false);
                                      case found of
                                        SOME perm => SOME perm
                                      | NONE => tryCands qs
                                    end
                              end
                      in
                        tryCands cands
                      end
                in
                  search (0, [])
                end
        end
    end

  (* ---- Explicit PGammaL(3, q) / AGammaL(2, q) and Field Isomorphism for Desarguesian Planes ---- *)

  fun fieldPow (mulV : int vector, q : int, base : int, e : int) : int =
    let
      fun go (b, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then Vector.sub (mulV, acc * q + b) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (Vector.sub (mulV, b * q + b), k', acc')
          end
    in
      go (base, e, 1)
    end

  fun findFieldPrimRoot (mulV : int vector, q : int) : int =
    if q = 2 then 1
    else
      let
        val qm1 = q - 1
        val primes =
          List.map (fn (pr, _) => IntInf.toInt pr) (#factors (FactorInt.factorInt (IntInf.fromInt qm1)))
        fun isPrim g =
          List.all (fn pr => fieldPow (mulV, q, g, qm1 div pr) <> 1) primes
        fun scan g =
          if g >= q then 1
          else if isPrim g then g
          else scan (g + 1)
      in
        scan 2
      end

  fun pgCollineationGroupDesargues (p as Plane r : t, hf : hall_field) : aut_group =
    let
      val q = #q hf
      val v = #numPoints r
      val (pInf, e) = Option.valOf (Prime.isPrimePower (IntInf.fromInt q))
      val primeP = IntInf.toInt pInf
      val addV = #add hf
      val mulV = #mul hf
      val invV = #inv hf
      fun addF (a, b) = Vector.sub (addV, a * q + b)
      fun mulF (a, b) = Vector.sub (mulV, a * q + b)
      fun invF a = Vector.sub (invV, a)
      val affPt = #affPt hf
      val slopePt = #slopePt hf
      val yInf = #yInfPt hf
      (* Coordinate lookup: point -> (x, y, z) normalized as [x:y:1], [1:m:0], [0:1:0] *)
      val coords = Array.array (v, (0, 0, 0))
      val () =
        let
          fun fillXY (x, y) =
            if x >= q then ()
            else if y >= q then fillXY (x + 1, 0)
            else
              (Array.update (coords, Vector.sub (affPt, x * q + y) - 1, (x, y, 1));
               fillXY (x, y + 1))
          val () = fillXY (0, 0)
          fun fillM m =
            if m >= q then ()
            else
              (Array.update (coords, Vector.sub (slopePt, m) - 1, (1, m, 0));
               fillM (m + 1))
          val () = fillM 0
          val () = Array.update (coords, yInf - 1, (0, 1, 0))
        in () end
      fun encode (x, y, z) : point =
        if z <> 0 then
          let val iz = invF z
          in Vector.sub (affPt, mulF (x, iz) * q + mulF (y, iz)) end
        else if x <> 0 then
          let val ix = invF x
          in Vector.sub (slopePt, mulF (y, ix)) end
        else yInf
      fun mkPerm (f : int * int * int -> int * int * int) : Perm.t =
        Perm.fromImages (Vector.tabulate (v, fn i => encode (f (Array.sub (coords, i)))))
      (* Generators of PGammaL(3, q):
         1) Cyclic shift (x, y, z) -> (y, z, x)
         2) Transvection (x, y, z) -> (x + y, y, z)
         3) Scaling (x, y, z) -> (g * x, y, z) for primitive g (when q > 2)
         4) Frobenius (x, y, z) -> (x^p, y^p, z^p) (when e > 1) *)
      val genShift = mkPerm (fn (x, y, z) => (y, z, x))
      val genTrans = mkPerm (fn (x, y, z) => (addF (x, y), y, z))
      val gens0 = [genShift, genTrans]
      val gens1 =
        if q > 2 then
          let val g = findFieldPrimRoot (mulV, q)
          in gens0 @ [mkPerm (fn (x, y, z) => (mulF (g, x), y, z))] end
        else gens0
      val gens2 =
        if e > 1 then
          let
            val frobV = Vector.tabulate (q, fn a => if a = 0 then 0 else fieldPow (mulV, q, a, primeP))
          in
            gens1 @ [mkPerm (fn (x, y, z) =>
              (Vector.sub (frobV, x), Vector.sub (frobV, y), Vector.sub (frobV, z)))]
          end
        else gens1
      val qInf = IntInf.fromInt q
      val q2Inf = IntInf.* (qInf, qInf)
      val q3Inf = IntInf.* (q2Inf, qInf)
      val ord =
        IntInf.* (IntInf.fromInt e,
          IntInf.* (q3Inf,
            IntInf.* (IntInf.- (q3Inf, z1), IntInf.- (q2Inf, z1))))
    in
      {
        generators = gens2,
        order = ord,
        orbits = [List.tabulate (v, fn i => i + 1)]
      }
    end

  fun agCollineationGroupDesargues (a as Plane r : t, hf : hall_field) : aut_group =
    let
      val q = #q hf
      val v = #numPoints r
      val (pInf, e) = Option.valOf (Prime.isPrimePower (IntInf.fromInt q))
      val primeP = IntInf.toInt pInf
      val addV = #add hf
      val mulV = #mul hf
      fun addF (x, y) = Vector.sub (addV, x * q + y)
      fun mulF (x, y) = Vector.sub (mulV, x * q + y)
      val affPt = #affPt hf
      val coords = Array.array (v, (0, 0))
      fun fillXY (x, y) =
        if x >= q then ()
        else if y >= q then fillXY (x + 1, 0)
        else
          (Array.update (coords, Vector.sub (affPt, x * q + y) - 1, (x, y));
           fillXY (x, y + 1))
      val () = fillXY (0, 0)
      fun encode (x, y) = Vector.sub (affPt, x * q + y)
      fun mkPerm (f : int * int -> int * int) : Perm.t =
        Perm.fromImages (Vector.tabulate (v, fn i => encode (f (Array.sub (coords, i)))))
      (* Generators of AGammaL(2, q):
         1) Translation (x, y) -> (x + 1, y)
         2) Swap (x, y) -> (y, x)
         3) Shear (x, y) -> (x + y, y)
         4) Scaling (x, y) -> (g * x, y) (when q > 2)
         5) Frobenius (x, y) -> (x^p, y^p) (when e > 1) *)
      val gens0 = [
        mkPerm (fn (x, y) => (addF (x, 1), y)),
        mkPerm (fn (x, y) => (y, x)),
        mkPerm (fn (x, y) => (addF (x, y), y))
      ]
      val gens1 =
        if q > 2 then
          let val g = findFieldPrimRoot (mulV, q)
          in gens0 @ [mkPerm (fn (x, y) => (mulF (g, x), y))] end
        else gens0
      val gens2 =
        if e > 1 then
          let
            val frobV = Vector.tabulate (q, fn x => if x = 0 then 0 else fieldPow (mulV, q, x, primeP))
          in
            gens1 @ [mkPerm (fn (x, y) => (Vector.sub (frobV, x), Vector.sub (frobV, y)))]
          end
        else gens1
      val qInf = IntInf.fromInt q
      val q2Inf = IntInf.* (qInf, qInf)
      val ord =
        IntInf.* (IntInf.fromInt e,
          IntInf.* (q2Inf,
            IntInf.* (IntInf.- (q2Inf, z1), IntInf.- (q2Inf, qInf))))
    in
      {
        generators = gens2,
        order = ord,
        orbits = [List.tabulate (v, fn i => i + 1)]
      }
    end

  fun collineationGroup (p as Plane r : t) : aut_group =
    case #kind r of
      Projective =>
        (case coordinatizeAsField (p, 1) of
           SOME hf => pgCollineationGroupDesargues (p, hf)
         | NONE =>
             let
               val bs = nonDesarguesCollineationGroup (p, NONE)
             in
               {
                 generators = bsgsStrongGens bs,
                 order = bsgsOrder bs,
                 orbits = bsgsOrbits bs
               }
             end)
    | Affine =>
        let
          val pc = projectiveClosure p
          val infLine = numLines pc (* projectiveClosure places line at infinity last *)
        in
          case coordinatizeAsField (pc, infLine) of
            SOME hf => agCollineationGroupDesargues (p, hf)
          | NONE =>
              let
                val vAff = #numPoints r
                val bs = nonDesarguesCollineationGroup (pc, SOME (infLine - 1))
                (* Restrict generators and orbits from pc (points 1..vAff are affine!) to 1..vAff *)
                val affGens =
                  List.map (fn g =>
                    Perm.fromImages (Vector.tabulate (vAff, fn i => Perm.apply (g, i + 1))))
                    (bsgsStrongGens bs)
                val affOrbs =
                  List.filter (fn orb => not (List.null orb))
                    (List.map (fn orb => List.filter (fn pt => pt <= vAff) orb) (bsgsOrbits bs))
              in
                {
                  generators = affGens,
                  order = bsgsOrder bs,
                  orbits = affOrbs
                }
              end
        end

  (* Build explicit field isomorphism psi : hf1 -> hf2 (0..q-1 -> 0..q-1) for fields of order q. *)
  fun fieldIsomorphism (hf1 : hall_field, hf2 : hall_field) : int vector =
    let
      val q = #q hf1
      val (pInf, e) = Option.valOf (Prime.isPrimePower (IntInf.fromInt q))
      val primeP = IntInf.toInt pInf
      val add1 = #add hf1
      val mul1 = #mul hf1
      val add2 = #add hf2
      val mul2 = #mul hf2
      fun a1 (x, y) = Vector.sub (add1, x * q + y)
      fun m1 (x, y) = Vector.sub (mul1, x * q + y)
      fun a2 (x, y) = Vector.sub (add2, x * q + y)
      fun m2 (x, y) = Vector.sub (mul2, x * q + y)
      val fp1 = Array.array (primeP, 0)
      val fp2 = Array.array (primeP, 0)
      val fp1ToInt = Array.array (q, ~1)
      fun fillFp k =
        if k >= primeP then ()
        else
          let
            val v1 = if k = 0 then 0 else a1 (Array.sub (fp1, k - 1), 1)
            val v2 = if k = 0 then 0 else a2 (Array.sub (fp2, k - 1), 1)
          in
            Array.update (fp1, k, v1);
            Array.update (fp2, k, v2);
            Array.update (fp1ToInt, v1, k);
            fillFp (k + 1)
          end
      val () = fillFp 0
    in
      if e = 1 then
        let
          val psi = Array.array (q, 0)
          fun fill k =
            if k >= primeP then Array.vector psi
            else (Array.update (psi, Array.sub (fp1, k), Array.sub (fp2, k)); fill (k + 1))
        in
          fill 0
        end
      else
        let
          val g = findFieldPrimRoot (mul1, q)
          fun neg1 x =
            let fun find y = if a1 (x, y) = 0 then y else find (y + 1)
            in find 0 end
          fun polyMulLinear (coeffs : int list, root : int) : int list =
            let
              val nr = neg1 root
              fun combine ([], prev, acc) = List.rev (prev :: acc)
                | combine (c :: cs, prev, acc) = combine (cs, c, a1 (m1 (c, nr), prev) :: acc)
            in
              combine (coeffs, 0, [])
            end
          fun buildMinPoly (k, conj, poly) =
            if k >= e then poly
            else buildMinPoly (k + 1, fieldPow (mul1, q, conj, primeP), polyMulLinear (poly, conj))
          val minPolyFp =
            List.map (fn c => Array.sub (fp2, Array.sub (fp1ToInt, c))) (buildMinPoly (0, g, [1]))
          fun evalPoly2 (h : int) : int =
            List.foldr (fn (c, acc) => a2 (c, m2 (h, acc))) 0 minPolyFp
          fun findRoot h =
            if h >= q then
              MathError.raiseError (MathError.Domain, "FinitePlane.isIsomorphic", "field isomorphism root failure")
            else if evalPoly2 h = 0 then h
            else findRoot (h + 1)
          val h = findRoot 1
          val psi = Array.array (q, 0)
          fun fillPows (k, pg, ph) =
            if k >= q - 1 then Array.vector psi
            else
              (Array.update (psi, pg, ph);
               fillPows (k + 1, m1 (pg, g), m2 (ph, h)))
        in
          fillPows (0, 1, 1)
        end
    end

  fun verifyPointIsomorphism (Plane r1 : t, Plane r2 : t, perm : Perm.t) : bool =
    let
      val b = #numLines r1
      val l1 = #lines r1
      val l2 = #lines r2
      val p2 = #pencils r2
      fun chkLine l0 =
        if l0 >= b then true
        else
          let
            val lv = Vector.sub (l1, l0)
            val u1 = Perm.apply (perm, Vector.sub (lv, 0))
            val u2 = Perm.apply (perm, Vector.sub (lv, 1))
          in
            case vecCommonSorted (Vector.sub (p2, u1 - 1), Vector.sub (p2, u2 - 1)) of
              NONE => false
            | SOME imgL =>
                let
                  val target = Vector.sub (l2, imgL - 1)
                  val len = Vector.length lv
                  fun chkPts j =
                    if j >= len then true
                    else vecMemberSorted (target, Perm.apply (perm, Vector.sub (lv, j)))
                         andalso chkPts (j + 1)
                in
                  chkPts 2 andalso chkLine (l0 + 1)
                end
          end
    in
      chkLine 0
    end

  fun isIsomorphic (p1 as Plane r1 : t, p2 as Plane r2 : t) : Perm.t option =
    if #kind r1 <> #kind r2 orelse #order r1 <> #order r2 then NONE
    else
      case #kind r1 of
        Projective =>
          (case (coordinatizeAsField (p1, 1), coordinatizeAsField (p2, 1)) of
             (SOME hf1, SOME hf2) =>
               let
                 val q = #q hf1
                 val v = #numPoints r1
                 val psi = fieldIsomorphism (hf1, hf2)
                 val img = Array.array (v, 0)
                 fun fillAff (x, y) =
                   if x >= q then ()
                   else if y >= q then fillAff (x + 1, 0)
                   else
                     let
                       val src = Vector.sub (#affPt hf1, x * q + y)
                       val dst = Vector.sub (#affPt hf2, Vector.sub (psi, x) * q + Vector.sub (psi, y))
                     in
                       Array.update (img, src - 1, dst);
                       fillAff (x, y + 1)
                     end
                 val () = fillAff (0, 0)
                 fun fillSlope m =
                   if m >= q then ()
                   else
                     let
                       val src = Vector.sub (#slopePt hf1, m)
                       val dst = Vector.sub (#slopePt hf2, Vector.sub (psi, m))
                     in
                       Array.update (img, src - 1, dst);
                       fillSlope (m + 1)
                     end
                 val () = fillSlope 0
                 val () = Array.update (img, #yInfPt hf1 - 1, #yInfPt hf2)
                 val perm = Perm.fromImages (Array.vector img)
               in
                 if verifyPointIsomorphism (p1, p2, perm) then SOME perm else NONE
               end
           | (SOME _, NONE) => NONE
           | (NONE, SOME _) => NONE
           | (NONE, NONE) =>
               (case nonDesarguesIsomorphic (p1, NONE, p2, NONE) of
                  NONE => NONE
                | SOME img0 =>
                    let val perm = Perm.fromImages (Vector.map (fn x => x + 1) img0)
                    in if verifyPointIsomorphism (p1, p2, perm) then SOME perm else NONE end))
      | Affine =>
          let
            val pc1 = projectiveClosure p1
            val pc2 = projectiveClosure p2
            val inf1 = numLines pc1
            val inf2 = numLines pc2
          in
            case (coordinatizeAsField (pc1, inf1), coordinatizeAsField (pc2, inf2)) of
              (SOME hf1, SOME hf2) =>
                let
                  val q = #q hf1
                  val v = #numPoints r1
                  val psi = fieldIsomorphism (hf1, hf2)
                  val img = Array.array (v, 0)
                  fun fillAff (x, y) =
                    if x >= q then ()
                    else if y >= q then fillAff (x + 1, 0)
                    else
                      let
                        val src = Vector.sub (#affPt hf1, x * q + y)
                        val dst = Vector.sub (#affPt hf2, Vector.sub (psi, x) * q + Vector.sub (psi, y))
                      in
                        Array.update (img, src - 1, dst);
                        fillAff (x, y + 1)
                      end
                  val () = fillAff (0, 0)
                  val perm = Perm.fromImages (Array.vector img)
                in
                  if verifyPointIsomorphism (p1, p2, perm) then SOME perm else NONE
                end
            | (SOME _, NONE) => NONE
            | (NONE, SOME _) => NONE
            | (NONE, NONE) =>
                (case nonDesarguesIsomorphic (pc1, SOME (inf1 - 1), pc2, SOME (inf2 - 1)) of
                   NONE => NONE
                 | SOME img0 =>
                     let
                       val vAff = #numPoints r1
                       val perm = Perm.fromImages (Vector.tabulate (vAff, fn i => Vector.sub (img0, i) + 1))
                     in
                       if verifyPointIsomorphism (p1, p2, perm) then SOME perm else NONE
                     end)
          end
end
