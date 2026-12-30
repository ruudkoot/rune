(* Collart-Kalkbrener-Mall Groebner Walk for converting Groebner bases of
   arbitrary (including positive-dimensional) polynomial ideals between global
   monomial orders via straight-line, perturbed, and fractal walks across the
   Groebner fan with pure immutable state.

   Implements: GB_WALK *)

structure GbWalk :> GB_WALK =
struct
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  datatype walk_mode =
      StandardWalk
    | PerturbedWalk
    | FractalWalk

  type 'a walk_result = {
    basis : 'a GroebnerCtx.poly list,
    steps : int,
    facetsCrossed : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Vector, monomial, and order helpers ---- *)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

  fun equalMono (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun monoDivides (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) <= Vector.sub (b, i) andalso go (i + 1))
    in
      go 0
    end

  fun dotWeightMono (w : IntInf.int vector, m : MPoly.mono) : IntInf.int =
    let
      val n = Vector.length w
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (w, i), IntInf.fromInt (Vector.sub (m, i)))))
    in
      go (0, zeroI)
    end

  fun dotWeightDiff (w : IntInf.int vector, a : MPoly.mono, b : MPoly.mono) : IntInf.int =
    let
      val n = Vector.length w
      fun go (i, acc) =
        if i >= n then acc
        else
          let val d = IntInf.fromInt (Vector.sub (a, i) - Vector.sub (b, i)) in
            go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (w, i), d)))
          end
    in
      go (0, zeroI)
    end

  fun normalizeWeight (w : IntInf.int vector) : IntInf.int vector =
    let
      val n = Vector.length w
      fun gcdAll (i, g) =
        if i >= n then g
        else gcdAll (i + 1, Rational.gcd (g, Vector.sub (w, i)))
      val g = gcdAll (0, zeroI)
    in
      if g = zeroI orelse g = oneI then w
      else Vector.map (fn x => IntInf.quot (x, g)) w
    end

  fun equalIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfVec (a : IntInf.int vector, b : IntInf.int vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalInfMat (a : IntInf.int vector vector, b : IntInf.int vector vector) : bool =
    let
      val m = Vector.length a
      fun go i = i >= m orelse (equalInfVec (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
    in
      m = Vector.length b andalso go 0
    end

  fun equalStringVec (a : string vector, b : string vector) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalOrder (GroebnerCtx.Lex, GroebnerCtx.Lex) = true
    | equalOrder (GroebnerCtx.GrLex, GroebnerCtx.GrLex) = true
    | equalOrder (GroebnerCtx.GrevLex, GroebnerCtx.GrevLex) = true
    | equalOrder (GroebnerCtx.NegLex, GroebnerCtx.NegLex) = true
    | equalOrder (GroebnerCtx.NegGrevLex, GroebnerCtx.NegGrevLex) = true
    | equalOrder (GroebnerCtx.Block (k1, a1, b1), GroebnerCtx.Block (k2, a2, b2)) =
        k1 = k2 andalso equalOrder (a1, a2) andalso equalOrder (b1, b2)
    | equalOrder (GroebnerCtx.ProductOrder bs1, GroebnerCtx.ProductOrder bs2) =
        let
          fun go ([], []) = true
            | go ((k1, o1) :: r1, (k2, o2) :: r2) =
                k1 = k2 andalso equalOrder (o1, o2) andalso go (r1, r2)
            | go _ = false
        in
          go (bs1, bs2)
        end
    | equalOrder (GroebnerCtx.Weighted (w1, t1), GroebnerCtx.Weighted (w2, t2)) =
        equalIntVec (w1, w2) andalso equalOrder (t1, t2)
    | equalOrder (GroebnerCtx.MatrixOrder m1, GroebnerCtx.MatrixOrder m2) = equalInfMat (m1, m2)
    | equalOrder _ = false

  fun equalRing (r1 : GroebnerCtx.ring, r2 : GroebnerCtx.ring) : bool =
    equalStringVec (#vars (#spec r1), #vars (#spec r2))
    andalso equalOrder (#order r1, #order r2)

  fun mergeSortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun sort [] = []
        | sort [a] = [a]
        | sort l =
            let val (l1, l2) = split l in merge (sort l1, sort l2) end
    in
      sort xs
    end

  fun makeMonic (fctx : 'a RingCtx.field_ctx) (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
    case GroebnerCtx.leadTerm p of
      NONE => p
    | SOME (lc, _) =>
        let val rCtx = #ring fctx in
          if #equal rCtx (lc, #one rCtx) then p
          else GroebnerCtx.scale rCtx (#inv fctx lc, p)
        end

  (* ---- Initial form and facet crossing ---- *)

  fun initialForm (ctx : 'a RingCtx.ring_ctx) (w : IntInf.int vector, p : 'a GroebnerCtx.poly)
        : 'a GroebnerCtx.poly =
    let
      val r = GroebnerCtx.ringOf p
      val n = Vector.length (#vars (#spec r))
      val () =
        if Vector.length w <> n then
          MathError.raiseError (MathError.DimensionMismatch, "GbWalk.initialForm",
            "weight vector length does not match number of variables")
        else ()
    in
      case GroebnerCtx.toTerms p of
        [] => p
      | (t0 as (_, m0)) :: rest =>
          let
            val w0 = dotWeightMono (w, m0)
            fun scan ([], _, acc) = List.rev acc
              | scan ((t as (_, m)) :: ts, bestW, acc) =
                  let val wm = dotWeightMono (w, m) in
                    case IntInf.compare (wm, bestW) of
                      GREATER => scan (ts, wm, [t])
                    | EQUAL => scan (ts, bestW, t :: acc)
                    | LESS => scan (ts, bestW, acc)
                  end
            val maxTerms = scan (rest, w0, [t0])
          in
            GroebnerCtx.fromTerms ctx (r, maxTerms)
          end
    end

  fun nextWeight (wCur : IntInf.int vector, wTarget : IntInf.int vector, gb : 'a GroebnerCtx.poly list)
        : (Rational.t * IntInf.int vector) option =
    let
      val n = Vector.length wCur
      val () =
        if Vector.length wTarget <> n then
          MathError.raiseError (MathError.DimensionMismatch, "GbWalk.nextWeight",
            "wCur and wTarget have different lengths")
        else ()
      fun scanPoly (g : 'a GroebnerCtx.poly, bestOpt : Rational.t option) : Rational.t option =
        let
          val gn = Vector.length (#vars (#spec (GroebnerCtx.ringOf g)))
          val () =
            if gn <> n then
              MathError.raiseError (MathError.DimensionMismatch, "GbWalk.nextWeight",
                "polynomial variable count mismatches weight vector length")
            else ()
        in
          case GroebnerCtx.toTerms g of
            [] => bestOpt
          | (_, lm) :: tail =>
              List.foldl (fn ((_, m), acc) =>
                let
                  val a = dotWeightDiff (wCur, lm, m)
                  val b = dotWeightDiff (wTarget, lm, m)
                in
                  if IntInf.> (a, zeroI) andalso IntInf.<= (b, zeroI) then
                    let
                      val cand = Rational.make (a, IntInf.- (a, b))
                    in
                      case acc of
                        NONE => SOME cand
                      | SOME prev =>
                          if Rational.< (cand, prev) then SOME cand else acc
                    end
                  else acc
                end) bestOpt tail
        end
      val tOpt = List.foldl scanPoly NONE gb
    in
      case tOpt of
        NONE => NONE
      | SOME tMin =>
          let
            val p = Rational.num tMin
            val q = Rational.den tMin
            val qmp = IntInf.- (q, p)
            val wRaw =
              Vector.tabulate (n, fn i =>
                IntInf.+ (IntInf.* (qmp, Vector.sub (wCur, i)),
                          IntInf.* (p, Vector.sub (wTarget, i))))
          in
            SOME (tMin, normalizeWeight wRaw)
          end
    end

  (* ---- Robbiano Matrix Representation of Global Monomial Orders ---- *)

  fun padVec (leftZeros : int, v : IntInf.int vector, rightZeros : int) : IntInf.int vector =
    let val len = Vector.length v in
      Vector.tabulate (leftZeros + len + rightZeros, fn i =>
        if i < leftZeros orelse i >= leftZeros + len then zeroI
        else Vector.sub (v, i - leftZeros))
    end

  fun orderToMatrix (n : int, ord : GroebnerCtx.mono_order) : IntInf.int vector list =
    if n = 0 then []
    else
      case ord of
        GroebnerCtx.Lex =>
          List.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => if i = j then oneI else zeroI))
      | GroebnerCtx.GrLex =>
          let
            val degRow = Vector.tabulate (n, fn _ => oneI)
            val rest = List.tabulate (n, fn i =>
              Vector.tabulate (n, fn j => if i = j then oneI else zeroI))
          in
            degRow :: rest
          end
      | GroebnerCtx.GrevLex =>
          let
            val degRow = Vector.tabulate (n, fn _ => oneI)
            val rest = List.tabulate (n, fn i =>
              let val idx = n - 1 - i in
                Vector.tabulate (n, fn j => if j = idx then IntInf.~ oneI else zeroI)
              end)
          in
            degRow :: rest
          end
      | GroebnerCtx.Block (k, o1, o2) =>
          let
            val m1 = List.map (fn r => padVec (0, r, n - k)) (orderToMatrix (k, o1))
            val m2 = List.map (fn r => padVec (k, r, 0)) (orderToMatrix (n - k, o2))
          in
            m1 @ m2
          end
      | GroebnerCtx.ProductOrder blocks =>
          let
            fun build ([], _) = []
              | build ((k, subOrd) :: rest, offset) =
                  let
                    val rows = List.map (fn r => padVec (offset, r, n - offset - k))
                                 (orderToMatrix (k, subOrd))
                  in
                    rows @ build (rest, offset + k)
                  end
          in
            build (blocks, 0)
          end
      | GroebnerCtx.Weighted (w, tie) =>
          Vector.map IntInf.fromInt w :: orderToMatrix (n, tie)
      | GroebnerCtx.MatrixOrder rows =>
          Vector.foldr (op ::) [] rows
      | GroebnerCtx.NegLex =>
          MathError.raiseError (MathError.Domain, "GbWalk", "NegLex is not a global order")
      | GroebnerCtx.NegGrevLex =>
          MathError.raiseError (MathError.Domain, "GbWalk", "NegGrevLex is not a global order")

  fun combineMatrixRows (n : int, rows : IntInf.int vector list, base : IntInf.int) : IntInf.int vector =
    let
      val acc =
        List.foldl (fn (row, prev) =>
          Vector.tabulate (n, fn i =>
            IntInf.+ (IntInf.* (base, Vector.sub (prev, i)), Vector.sub (row, i))))
          (Vector.tabulate (n, fn _ => zeroI))
          rows
    in
      normalizeWeight acc
    end

  fun allStrictlyPositive (w : IntInf.int vector) : bool =
    let
      val n = Vector.length w
      fun go i = i >= n orelse (IntInf.> (Vector.sub (w, i), zeroI) andalso go (i + 1))
    in
      go 0
    end

  fun weightStrictlySeparates (w : IntInf.int vector, gb : 'a GroebnerCtx.poly list) : bool =
    allStrictlyPositive w
    andalso
    List.all (fn g =>
      case GroebnerCtx.toTerms g of
        [] => true
      | (_, lm) :: tail =>
          List.all (fn (_, m) => IntInf.> (dotWeightDiff (w, lm, m), zeroI)) tail) gb

  fun weightStrictlyMatchesOrder (n : int, ord : GroebnerCtx.mono_order,
                                  w : IntInf.int vector, gb : 'a GroebnerCtx.poly list) : bool =
    let
      val cmp = GroebnerCtx.compareMono (n, ord)
    in
      allStrictlyPositive w
      andalso
      List.all (fn g =>
        case GroebnerCtx.toTerms g of
          [] => true
        | ts =>
            let
              val bestM =
                List.foldl (fn ((_, m), best) =>
                  case cmp (m, best) of GREATER => m | _ => best)
                  (#2 (List.hd ts)) (List.tl ts)
            in
              List.all (fn (_, m) =>
                equalMono (m, bestM) orelse IntInf.> (dotWeightDiff (w, bestM, m), zeroI)) ts
            end) gb
    end

  fun findStrictWeightForBasis (n : int, mat : IntInf.int vector list,
                                gb : 'a GroebnerCtx.poly list) : IntInf.int vector =
    let
      fun search b =
        let val w = combineMatrixRows (n, mat, b) in
          if weightStrictlySeparates (w, gb) then w
          else search (IntInf.* (b, twoI))
        end
    in
      search twoI
    end

  fun findStrictTargetWeight (n : int, ordTgt : GroebnerCtx.mono_order,
                              matTgt : IntInf.int vector list,
                              gb : 'a GroebnerCtx.poly list,
                              startBase : IntInf.int) : IntInf.int vector * IntInf.int =
    let
      fun search b =
        let val w = combineMatrixRows (n, matTgt, b) in
          if weightStrictlyMatchesOrder (n, ordTgt, w, gb) then (w, b)
          else search (IntInf.* (b, twoI))
        end
    in
      search startBase
    end

  fun reOrderPoly (rCtx : 'a RingCtx.ring_ctx) (rDst : GroebnerCtx.ring, p : 'a GroebnerCtx.poly)
        : 'a GroebnerCtx.poly =
    GroebnerCtx.fromTerms rCtx (rDst, GroebnerCtx.toTerms p)

  fun targetOrderMatches (n : int, targetOrder : GroebnerCtx.mono_order,
                          gb : 'a GroebnerCtx.poly list) : bool =
    let
      val cmpTgt = GroebnerCtx.compareMono (n, targetOrder)
    in
      List.all (fn g =>
        case GroebnerCtx.toTerms g of
          [] => true
        | (_, lm) :: tail =>
            List.all (fn (_, m) => cmpTgt (lm, m) = GREATER) tail) gb
    end

  fun interReduceInRing (fctx : 'a RingCtx.field_ctx)
        (n : int, ring : GroebnerCtx.ring, ps : 'a GroebnerCtx.poly list)
        : 'a GroebnerCtx.poly list =
    let
      val nz = List.map (makeMonic fctx) (List.filter (fn p => not (GroebnerCtx.isZero p)) ps)
      val indexed = List.tabulate (List.length nz, fn i =>
        let
          val p = List.nth (nz, i)
          val lm = case GroebnerCtx.leadMono p of SOME m => m | NONE => zeroMono n
        in
          (i, p, lm)
        end)
      val minimal =
        List.filter (fn (i, _, lmi) =>
          not (List.exists (fn (j, _, lmj) =>
            j <> i andalso monoDivides (lmj, lmi)
            andalso (not (equalMono (lmj, lmi)) orelse j < i)) indexed)) indexed
      val minPolys = List.map #2 minimal
      val k = List.length minPolys
      fun redAll (idx, vec) =
        if idx >= k then Vector.foldr (op ::) [] vec
        else
          let
            val p = Vector.sub (vec, idx)
            val others =
              List.mapPartial (fn j => if j = idx then NONE else SOME (Vector.sub (vec, j)))
                (List.tabulate (k, fn j => j))
            val pRed = makeMonic fctx (GroebnerCtx.normalFormField fctx (p, others))
            val vec' = Vector.tabulate (k, fn j => if j = idx then pRed else Vector.sub (vec, j))
          in
            redAll (idx + 1, vec')
          end
      val reduced = redAll (0, Vector.fromList minPolys)
      val cmp = GroebnerCtx.compareMono (n, #order ring)
    in
      mergeSortBy (fn (p1, p2) =>
        case (GroebnerCtx.leadMono p1, GroebnerCtx.leadMono p2) of
          (SOME m1, SOME m2) =>
            (case cmp (m1, m2) of GREATER => LESS | LESS => GREATER | EQUAL => EQUAL)
        | _ => EQUAL) reduced
    end

  fun mkMatrixRing (spec : MPoly.ring_spec, rows : IntInf.int vector list) : GroebnerCtx.ring =
    {spec = spec, order = GroebnerCtx.MatrixOrder (Vector.fromList rows)}

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  fun sameLms (a : 'a GroebnerCtx.poly list, b : 'a GroebnerCtx.poly list) : bool =
    let
      val lmsA = List.mapPartial GroebnerCtx.leadMono a
      val lmsB = List.mapPartial GroebnerCtx.leadMono b
      fun eqList ([], []) = true
        | eqList (x :: xs, y :: ys) = equalMono (x, y) andalso eqList (xs, ys)
        | eqList _ = false
    in
      eqList (lmsA, lmsB)
    end

  (* Perturbation vector avoiding symmetric codimension >= 2 intersections *)
  fun perturbVector (n : int, salt : int) : IntInf.int vector =
    Vector.tabulate (n, fn i =>
      let
        val x = i + 1 + salt
      in
        IntInf.fromInt (x * x + 3 * i + 1)
      end)

  fun perturbStrict (n : int, w : IntInf.int vector, gb : 'a GroebnerCtx.poly list, salt : int)
        : IntInf.int vector =
    let
      val pv = perturbVector (n, salt)
      fun tryScale s =
        let
          val cand =
            normalizeWeight (Vector.tabulate (n, fn i =>
              IntInf.+ (IntInf.* (s, Vector.sub (w, i)), Vector.sub (pv, i))))
        in
          if weightStrictlySeparates (cand, gb) then cand
          else tryScale (IntInf.* (s, twoI))
        end
    in
      tryScale (IntInf.fromInt 16)
    end

  fun perturbPositive (n : int, w : IntInf.int vector, salt : int) : IntInf.int vector =
    let
      val pv = perturbVector (n, salt)
      val scale = IntInf.fromInt 64
    in
      normalizeWeight (Vector.tabulate (n, fn i =>
        IntInf.+ (IntInf.* (scale, Vector.sub (w, i)), Vector.sub (pv, i))))
    end

  (* ---- Core Walk Engine (Standard, Perturbed, and Fractal) ---- *)

  fun walk (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        ({sourceGb, targetOrder, mode}
         : {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order, mode : walk_mode})
        : ('a walk_result, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("GbWalk.walk", bdg)
      val rCtx = #ring fctx
      val rSrc =
        case sourceGb of
          [] => MathError.raiseError (MathError.Domain, "GbWalk.walk",
                  "source Groebner basis must be non-empty")
        | p0 :: _ => GroebnerCtx.ringOf p0
      val spec = #spec rSrc
      val n = Vector.length (#vars spec)
      val () =
        List.app (fn g =>
          if equalRing (GroebnerCtx.ringOf g, rSrc) then ()
          else MathError.raiseError (MathError.RingMismatch, "GbWalk.walk",
                 "source Groebner basis polynomials belong to different rings")) sourceGb
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order rSrc) then ()
        else MathError.raiseError (MathError.Domain, "GbWalk.walk",
               "source Groebner basis must use a global monomial order")
      val () =
        if GroebnerCtx.isGlobalOrder (n, targetOrder) then ()
        else MathError.raiseError (MathError.Domain, "GbWalk.walk",
               "targetOrder must be a global monomial order")
      val rTgt : GroebnerCtx.ring = {spec = spec, order = targetOrder}
      val nzSrc = List.filter (fn p => not (GroebnerCtx.isZero p)) sourceGb
      val f4Opts : F4.options = {
        strategy = F4.Normal,
        useModularQ = false,
        verifyModular = false,
        interReduce = true
      }
      val maxSteps = Int.max (64, #maxSPolys bdg)
    in
      if List.null nzSrc then
        MathError.Decided {basis = [], steps = 0, facetsCrossed = 0}
      else if List.exists (fn g => case GroebnerCtx.leadMono g of SOME m => monoDeg m = 0 | NONE => false) nzSrc then
        MathError.Decided {basis = [GroebnerCtx.one rCtx rTgt], steps = 0, facetsCrossed = 0}
      else if equalOrder (#order rSrc, targetOrder) orelse targetOrderMatches (n, targetOrder, nzSrc) then
        let
          val converted = List.map (fn g => reOrderPoly rCtx (rTgt, g)) nzSrc
        in
          MathError.Decided {
            basis = interReduceInRing fctx (n, rTgt, converted),
            steps = 0,
            facetsCrossed = 0
          }
        end
      else
        let
          val matSrc = orderToMatrix (n, #order rSrc)
          val matTgt = orderToMatrix (n, targetOrder)

          fun liftAcrossFacet (gCur : 'a GroebnerCtx.poly list,
                               rCur : GroebnerCtx.ring,
                               wFacet : IntInf.int vector,
                               wDst : IntInf.int vector,
                               dstMat : IntInf.int vector list,
                               fractalDepth : int)
                : ('a GroebnerCtx.poly list * GroebnerCtx.ring * bool, 'a GroebnerCtx.poly list) MathError.decision =
            let
              val rNext = mkMatrixRing (spec, wFacet :: wDst :: dstMat)
              val inGOld = List.map (fn g => initialForm rCtx (wFacet, g)) gCur
              val allMonomial =
                List.all (fn p => List.length (GroebnerCtx.toTerms p) <= 1) inGOld
            in
              if allMonomial then
                let
                  val gReord = List.map (fn g => reOrderPoly rCtx (rNext, g)) gCur
                  val gRed = interReduceInRing fctx (n, rNext, gReord)
                in
                  MathError.Decided (gRed, rNext, false)
                end
              else
                let
                  val inGNew = List.map (fn p => reOrderPoly rCtx (rNext, p)) inGOld
                  val hDec =
                    if mode = FractalWalk andalso fractalDepth < n andalso List.length inGOld > 1 then
                      (* Fractal recursive sub-walk on the smaller initial ideal *)
                      let
                        val subTarget = #order rNext
                        val subWalkMat = dstMat
                        val wSubStart = findStrictWeightForBasis (n, wFacet :: matSrc, inGOld)
                        val wSubEnd = perturbPositive (n, wDst, fractalDepth + 3)
                        val subRes =
                          walkSegment (inGOld, rCur, wSubStart, wSubEnd, subWalkMat,
                                       fractalDepth + 1, 0, 0, maxSteps div 2 + 16)
                      in
                        case subRes of
                          MathError.Undetermined _ =>
                            (case F4.groebner bdg f4Opts fctx (rNext, inGNew) of
                               MathError.Decided st => MathError.Decided (#basis st)
                             | MathError.Undetermined {reason, ...} =>
                                 MathError.Undetermined {reason = reason, partial = gCur})
                        | MathError.Decided (hSub, _, _, _) =>
                            let
                              val hInNext = List.map (fn p => reOrderPoly rCtx (rNext, p)) hSub
                            in
                              if targetOrderMatches (n, subTarget, hSub) then
                                MathError.Decided (interReduceInRing fctx (n, rNext, hInNext))
                              else
                                (case F4.groebner bdg f4Opts fctx (rNext, hInNext) of
                                   MathError.Decided st => MathError.Decided (#basis st)
                                 | MathError.Undetermined {reason, ...} =>
                                     MathError.Undetermined {reason = reason, partial = gCur})
                            end
                      end
                    else
                      (case F4.groebner bdg f4Opts fctx (rNext, inGNew) of
                         MathError.Decided st => MathError.Decided (#basis st)
                       | MathError.Undetermined {reason, ...} =>
                           MathError.Undetermined {reason = reason, partial = gCur})
                in
                  case hDec of
                    MathError.Undetermined u => MathError.Undetermined u
                  | MathError.Decided hBasis =>
                      let
                        val gCurInNext = List.map (fn g => reOrderPoly rCtx (rNext, g)) gCur
                        fun liftOne (h : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
                          let
                            val hOld = reOrderPoly rCtx (rCur, h)
                            val cert = GroebnerCtx.divModField fctx (hOld, inGOld)
                            val qs = #quotients cert
                            fun accum ([], [], acc) = acc
                              | accum (q :: qRest, gN :: gRest, acc) =
                                  if GroebnerCtx.isZero q then accum (qRest, gRest, acc)
                                  else
                                    let val qNext = reOrderPoly rCtx (rNext, q) in
                                      accum (qRest, gRest,
                                             GroebnerCtx.add rCtx (acc, GroebnerCtx.mul rCtx (qNext, gN)))
                                    end
                              | accum (_, _, acc) = acc
                          in
                            accum (qs, gCurInNext, GroebnerCtx.zero rNext)
                          end
                        val lifted = List.map liftOne hBasis
                        val gNext = interReduceInRing fctx (n, rNext, lifted)
                        val crossed = not (sameLms (gCur, gNext))
                      in
                        if List.length gNext > #maxBasisSize bdg then
                          MathError.Undetermined {reason = "maxBasisSize limit exceeded", partial = gNext}
                        else
                          MathError.Decided (gNext, rNext, crossed)
                      end
                end
            end

          and walkSegment (gCur : 'a GroebnerCtx.poly list,
                           rCur : GroebnerCtx.ring,
                           wCur : IntInf.int vector,
                           wDst : IntInf.int vector,
                           dstMat : IntInf.int vector list,
                           fractalDepth : int,
                           steps : int,
                           facets : int,
                           stepCap : int)
                : ('a GroebnerCtx.poly list * GroebnerCtx.ring * int * int,
                   'a GroebnerCtx.poly list) MathError.decision =
            if steps >= stepCap then
              MathError.Undetermined {reason = "Groebner walk step budget exceeded", partial = gCur}
            else if equalInfVec (wCur, wDst) then
              MathError.Decided (gCur, rCur, steps, facets)
            else
              case nextWeight (wCur, wDst, gCur) of
                NONE =>
                  (* No facet crossed: move directly into cone of wDst *)
                  let
                    val rDst = mkMatrixRing (spec, wDst :: dstMat)
                    val gDst = interReduceInRing fctx (n, rDst,
                                 List.map (fn g => reOrderPoly rCtx (rDst, g)) gCur)
                  in
                    MathError.Decided (gDst, rDst, steps + 1, facets)
                  end
              | SOME (tMin, wFacet) =>
                  (case liftAcrossFacet (gCur, rCur, wFacet, wDst, dstMat, fractalDepth) of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided (gNext, rNext, crossed) =>
                       let
                         val facets' = if crossed then facets + 1 else facets
                         val steps' = steps + 1
                       in
                         if Rational.compare (tMin, Rational.one) = EQUAL then
                           MathError.Decided (gNext, rNext, steps', facets')
                         else
                           walkSegment (gNext, rNext, wFacet, wDst, dstMat,
                                        fractalDepth, steps', facets', stepCap)
                       end)

          val gInit = interReduceInRing fctx (n, rSrc, nzSrc)
          val wSrcStrict = findStrictWeightForBasis (n, matSrc, gInit)
          val (wTgt0, base0) = findStrictTargetWeight (n, targetOrder, matTgt, gInit, twoI)

          fun refineLoop (gCur, rCur, wCur, wTgt, curBase, steps, facets) =
            case walkSegment (gCur, rCur, wCur, wTgt, matTgt, 0, steps, facets, maxSteps) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided (gAtTgt, rAtTgt, steps', facets') =>
                if targetOrderMatches (n, targetOrder, gAtTgt) then
                  let
                    val finalPolys =
                      interReduceInRing fctx (n, rTgt,
                        List.map (fn g => reOrderPoly rCtx (rTgt, g)) gAtTgt)
                  in
                    MathError.Decided {
                      basis = finalPolys,
                      steps = steps',
                      facetsCrossed = facets'
                    }
                  end
                else
                  let
                    val (wTgtNext, nextBase) =
                      findStrictTargetWeight (n, targetOrder, matTgt, gAtTgt, IntInf.* (curBase, twoI))
                  in
                    refineLoop (gAtTgt, rAtTgt, wTgt, wTgtNext, nextBase, steps', facets')
                  end
        in
          case mode of
            StandardWalk =>
              let
                val rStart = mkMatrixRing (spec, wSrcStrict :: matSrc)
                val gStart = List.map (fn g => reOrderPoly rCtx (rStart, g)) gInit
              in
                refineLoop (gStart, rStart, wSrcStrict, wTgt0, base0, 0, 0)
              end
          | PerturbedWalk =>
              let
                val wStartP = perturbStrict (n, wSrcStrict, gInit, 1)
                val wMidTgtP = perturbPositive (n, wTgt0, 2)
                val rStart = mkMatrixRing (spec, wStartP :: matSrc)
                val gStart = List.map (fn g => reOrderPoly rCtx (rStart, g)) gInit
              in
                case walkSegment (gStart, rStart, wStartP, wMidTgtP, matTgt, 0, 0, 0, maxSteps) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided (gMid, rMid, steps1, facets1) =>
                    let
                      val (wTgtRef, baseRef) =
                        findStrictTargetWeight (n, targetOrder, matTgt, gMid, base0)
                    in
                      refineLoop (gMid, rMid, wMidTgtP, wTgtRef, baseRef, steps1, facets1)
                    end
              end
          | FractalWalk =>
              let
                val rStart = mkMatrixRing (spec, wSrcStrict :: matSrc)
                val gStart = List.map (fn g => reOrderPoly rCtx (rStart, g)) gInit
              in
                refineLoop (gStart, rStart, wSrcStrict, wTgt0, base0, 0, 0)
              end
        end
    end
end
