(* Polynomial ideal theory over arbitrary `RingCtx.field_ctx` domains:
   elimination, intersection, colon/quotient, saturation, Bayer-Stillman
   Hilbert series and Hilbert polynomials, exact Krull dimension and degree,
   radical, Gianni-Trager-Zacharias (GTZ) and Shimoyama-Yokoyama (SY) primary
   decomposition, Lazard triangular decomposition, zero-dimensional varieties
   over `K` and `AlgClosure`, and de Jong normalization with exact conductor.

   Implements: POLY_IDEAL *)

structure PolyIdeal :> POLY_IDEAL =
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

  type 'a ideal = {
    ring : GroebnerCtx.ring,
    gens : 'a MPoly.mpoly list,
    gbOpt : 'a GroebnerCtx.poly list option
  }

  type hilbert_data = {
    numerator : IntPoly.t,
    denominatorExp : int,
    hilbertPoly : RatPoly.t,
    dimension : int,
    degree : IntInf.int
  }

  type 'a primary_component = {
    primary : 'a ideal,
    associatedPrime : 'a ideal
  }

  type 'a triangular_set = {
    polys : 'a MPoly.mpoly list,
    initials : 'a MPoly.mpoly list
  }

  type 'a normalization_result = {
    algebraSpec : MPoly.ring_spec,
    relations : 'a MPoly.mpoly list,
    embedding : 'a MPoly.mpoly vector,
    conductor : 'a ideal
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Monomial, Spec, Ring, and Ordering Utilities ---- *)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun unitMono (n : int, idx : int) : MPoly.mono =
    Vector.tabulate (n, fn i => if i = idx then 1 else 0)

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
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

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    equalStringVec (#vars s1, #vars s2)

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
    equalSpec (#spec r1, #spec r2) andalso equalOrder (#order r1, #order r2)

  fun monoCompareLex (a : MPoly.mono, b : MPoly.mono) : order =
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
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  structure MonoMap = OrdMapFn (struct
    type ord_key = MPoly.mono
    val compare = monoCompareLex
  end)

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

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  (* Convert a canonical `GroebnerCtx.poly` to `MPoly.mpoly` without needing a `RingCtx`.
     Safe because `GroebnerCtx.toTerms` contains strictly nonzero, pairwise-distinct monomials. *)
  fun groebnerPolyToMPoly (p : 'a GroebnerCtx.poly) : 'a MPoly.mpoly =
    let
      val sp = #spec (GroebnerCtx.ringOf p)
      val terms = GroebnerCtx.toTerms p
    in
      case terms of
        [] => MPoly.zero sp
      | (c0, _) :: _ =>
          let
            val dummyCtx : 'a RingCtx.ring_ctx = {
              name = "poly_ideal_lift",
              isCommutative = true,
              characteristic = zeroI,
              zero = c0,
              one = c0,
              isZero = fn _ => false,
              equal = fn _ => false,
              compare = fn _ => EQUAL,
              toString = fn _ => "",
              add = fn (x, _) => x,
              sub = fn (x, _) => x,
              neg = fn x => x,
              mul = fn (x, _) => x,
              fromInt = fn _ => c0,
              invOpt = fn _ => NONE
            }
          in
            MPoly.fromTerms dummyCtx (sp, terms)
          end
    end

  fun freshVarNames (existing : string vector, prefix : string, count : int) : string list =
    let
      fun used name = Vector.exists (fn v => v = name) existing
      fun find (i, k, acc) =
        if i >= count then List.rev acc
        else
          let val cand = prefix ^ Int.toString k in
            if used cand orelse List.exists (fn v => v = cand) acc then
              find (i, k + 1, acc)
            else
              find (i + 1, k + 1, cand :: acc)
          end
    in
      find (0, 0, [])
    end

  fun isUnitGb (gb : 'a GroebnerCtx.poly list) : bool =
    List.exists (fn g =>
      case GroebnerCtx.leadMono g of
        SOME m => monoDeg m = 0
      | NONE => false) gb

  fun isDegCompatOrder GroebnerCtx.GrevLex = true
    | isDegCompatOrder GroebnerCtx.GrLex = true
    | isDegCompatOrder _ = false

  fun requireDecided (oper : string, d : ('a, 'p) MathError.decision) : 'a =
    case d of
      MathError.Decided v => v
    | MathError.Undetermined {reason, ...} =>
        MathError.raiseError (MathError.Budget, oper, reason)

  (* ---- Core Groebner Basis Engine Dispatch ---- *)

  fun computeGbInRing (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, mps : 'a MPoly.mpoly list)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars (#spec r))
      val nzGc =
        List.mapPartial (fn p =>
          if MPoly.isZero p then NONE
          else SOME (GroebnerCtx.fromMPoly rCtx (r, p))) mps
    in
      if List.null nzGc then MathError.Decided []
      else if GroebnerCtx.isGlobalOrder (n, #order r) then
        case F4.groebner bdg F4.defaultOptions fctx (r, nzGc) of
          MathError.Decided st => MathError.Decided (#basis st)
        | MathError.Undetermined {reason, partial} =>
            MathError.Undetermined {reason = reason, partial = #partialBasis partial}
      else
        case GroebnerCtx.groebnerField (CommAlgBudget.toGroebnerBudget bdg) fctx (r, nzGc) of
          MathError.Decided info => MathError.Decided (#basis info)
        | MathError.Undetermined {reason, partial} =>
            MathError.Undetermined {reason = reason, partial = #partialBasis partial}
    end

  (* ---- Construction and Basic Predicates ---- *)

  fun fromGens (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, gs : 'a MPoly.mpoly list) : 'a ideal =
    let
      val _ = GroebnerCtx.fromTerms (#ring fctx) (r, [])
      val sp = #spec r
      val () =
        List.app (fn g =>
          if equalSpec (MPoly.spec g, sp) then ()
          else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.fromGens",
                 "generator polynomial spec does not match ideal ring")) gs
    in
      {ring = r, gens = gs, gbOpt = NONE}
    end

  fun fromGroebnerBasis (r : GroebnerCtx.ring, gb : 'a GroebnerCtx.poly list) : 'a ideal =
    let
      val () =
        List.app (fn g =>
          if equalRing (GroebnerCtx.ringOf g, r) then ()
          else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.fromGroebnerBasis",
                 "Groebner basis polynomial belongs to a different ring")) gb
      val nzGb = List.filter (fn g => not (GroebnerCtx.isZero g)) gb
      val gs = List.map groebnerPolyToMPoly nzGb
    in
      {ring = r, gens = gs, gbOpt = SOME nzGb}
    end

  fun ringOf (id : 'a ideal) : GroebnerCtx.ring = #ring id

  fun gens (id : 'a ideal) : 'a MPoly.mpoly list = #gens id

  fun groebnerBasis (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : ('a ideal * 'a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.groebnerBasis", bdg)
    in
      case #gbOpt id of
        SOME gb => MathError.Decided (id, gb)
      | NONE =>
          (case computeGbInRing bdg fctx (#ring id, #gens id) of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided gb =>
               let
                 val id' : 'a ideal = {
                   ring = #ring id,
                   gens = #gens id,
                   gbOpt = SOME gb
                 }
               in
                 MathError.Decided (id', gb)
               end)
    end

  fun isZero (_ : budget) (_ : 'a RingCtx.field_ctx) (id : 'a ideal) : bool =
    case #gbOpt id of
      SOME gb => List.all GroebnerCtx.isZero gb
    | NONE => List.all MPoly.isZero (#gens id)

  fun isUnit (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal) : bool =
    let
      val (_, gb) = requireDecided ("PolyIdeal.isUnit", groebnerBasis bdg fctx id)
    in
      isUnitGb gb
    end

  fun isMember (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (id : 'a ideal, f : 'a MPoly.mpoly) : bool =
    let
      val r = #ring id
      val () =
        if equalSpec (MPoly.spec f, #spec r) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.isMember",
               "polynomial spec does not match ideal ring")
    in
      if MPoly.isZero f then true
      else
        let
          val (_, gb) = requireDecided ("PolyIdeal.isMember", groebnerBasis bdg fctx id)
          val fGc = GroebnerCtx.fromMPoly (#ring fctx) (r, f)
        in
          GroebnerCtx.isZero (GroebnerCtx.normalFormField fctx (fGc, gb))
        end
    end

  fun isSubset (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (i1 : 'a ideal, i2 : 'a ideal) : bool =
    let
      val r2 = #ring i2
      val () =
        if equalSpec (#spec (#ring i1), #spec r2) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.isSubset",
               "ideals belong to different polynomial rings")
    in
      if isZero bdg fctx i1 then true
      else
        let
          val (_, gb2) = requireDecided ("PolyIdeal.isSubset", groebnerBasis bdg fctx i2)
          val rCtx = #ring fctx
        in
          if isUnitGb gb2 then true
          else
            List.all (fn g =>
              MPoly.isZero g orelse
              GroebnerCtx.isZero
                (GroebnerCtx.normalFormField fctx (GroebnerCtx.fromMPoly rCtx (r2, g), gb2)))
              (#gens i1)
        end
    end

  fun equal (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (i1 : 'a ideal, i2 : 'a ideal) : bool =
    let
      val () =
        if equalSpec (#spec (#ring i1), #spec (#ring i2)) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.equal",
               "ideals belong to different polynomial rings")
    in
      isSubset bdg fctx (i1, i2) andalso isSubset bdg fctx (i2, i1)
    end

  fun isPolyHomogeneousMP (p : 'a MPoly.mpoly) : bool =
    case MPoly.toTerms p of
      [] => true
    | (_, m0) :: rest =>
        let val d0 = monoDeg m0 in
          List.all (fn (_, m) => monoDeg m = d0) rest
        end

  fun isHomogeneous (id : 'a ideal) : bool =
    List.all isPolyHomogeneousMP (#gens id)

  fun gbInGlobalOrder (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (id : 'a ideal, targetOrd : GroebnerCtx.mono_order)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val rTgt : GroebnerCtx.ring = {spec = #spec r, order = targetOrd}
    in
      case #gbOpt id of
        SOME gb =>
          if equalOrder (#order r, targetOrd) then MathError.Decided gb
          else computeGbInRing bdg fctx (rTgt, #gens id)
      | NONE => computeGbInRing bdg fctx (rTgt, #gens id)
    end

  fun isZeroDimensional (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal) : bool =
    let
      val r = #ring id
      val n = Vector.length (#vars (#spec r))
      val gb =
        if GroebnerCtx.isGlobalOrder (n, #order r) then
          #2 (requireDecided ("PolyIdeal.isZeroDimensional", groebnerBasis bdg fctx id))
        else
          requireDecided ("PolyIdeal.isZeroDimensional",
            gbInGlobalOrder bdg fctx (id, GroebnerCtx.GrevLex))
    in
      if n = 0 then true
      else if List.null gb then false
      else isUnitGb gb orelse Fglm.isZeroDimensional gb
    end

  (* ---- Ideal Algebra: add, mul, pow, eliminate, intersect, colon, saturation, leadingIdeal ---- *)

  fun add (fctx : 'a RingCtx.field_ctx) (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    let
      val r1 = #ring i1
      val () =
        if equalRing (r1, #ring i2) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.add",
               "ideals belong to different rings")
      val gs = List.filter (fn g => not (MPoly.isZero g)) (#gens i1 @ #gens i2)
    in
      fromGens fctx (r1, gs)
    end

  fun mul (fctx : 'a RingCtx.field_ctx) (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    let
      val r1 = #ring i1
      val () =
        if equalRing (r1, #ring i2) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.mul",
               "ideals belong to different rings")
      val rCtx = #ring fctx
      val gs1 = List.filter (fn g => not (MPoly.isZero g)) (#gens i1)
      val gs2 = List.filter (fn g => not (MPoly.isZero g)) (#gens i2)
      val prods =
        List.concat (List.map (fn g1 =>
          List.map (fn g2 => MPoly.mul rCtx (g1, g2)) gs2) gs1)
    in
      fromGens fctx (r1, prods)
    end

  fun pow (fctx : 'a RingCtx.field_ctx) (id : 'a ideal, k : int) : 'a ideal =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "PolyIdeal.pow", "exponent must be >= 0")
    else if k = 0 then
      fromGens fctx (#ring id, [MPoly.const (#ring fctx) (#spec (#ring id), #one (#ring fctx))])
    else if k = 1 then
      id
    else
      let
        fun binPow (base, e, acc) =
          if e = 0 then acc
          else
            let val acc' = if e mod 2 = 1 then mul fctx (acc, base) else acc in
              if e = 1 then acc' else binPow (mul fctx (base, base), e div 2, acc')
            end
        val unitId = fromGens fctx (#ring id, [MPoly.const (#ring fctx) (#spec (#ring id), #one (#ring fctx))])
      in
        binPow (id, k, unitId)
      end

  fun permuteMPoly (rCtx : 'a RingCtx.ring_ctx)
        (dstSpec : MPoly.ring_spec, perm : int vector, p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    (* New variable i corresponds to old variable perm[i] *)
    let
      val n = Vector.length perm
      val terms' =
        List.map (fn (c, m) =>
          (c, Vector.tabulate (n, fn i => Vector.sub (m, Vector.sub (perm, i)))))
          (MPoly.toTerms p)
    in
      MPoly.fromTerms rCtx (dstSpec, terms')
    end

  fun unpermuteMPoly (rCtx : 'a RingCtx.ring_ctx)
        (origSpec : MPoly.ring_spec, perm : int vector, p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val n = Vector.length perm
      val invPerm = Array.array (n, 0)
      val () = Vector.appi (fn (newIdx, oldIdx) => Array.update (invPerm, oldIdx, newIdx)) perm
      val terms' =
        List.map (fn (c, m) =>
          (c, Vector.tabulate (n, fn oldIdx => Vector.sub (m, Array.sub (invPerm, oldIdx)))))
          (MPoly.toTerms p)
    in
      MPoly.fromTerms rCtx (origSpec, terms')
    end

  fun monoUsesPrefix (m : MPoly.mono, k : int) : bool =
    let
      fun go i = i < k andalso (Vector.sub (m, i) > 0 orelse go (i + 1))
    in
      go 0
    end

  fun eliminate (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (id : 'a ideal, elimVars0 : int list)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.eliminate", bdg)
      val r = #ring id
      val sp = #spec r
      val vars = #vars sp
      val n = Vector.length vars
      val () =
        List.app (fn v =>
          if v < 0 orelse v >= n then
            MathError.raiseError (MathError.Domain, "PolyIdeal.eliminate",
              "elimination variable index out of bounds")
          else ()) elimVars0
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, acc) =
            if List.exists (fn y => y = x) acc then dedup (xs, acc)
            else dedup (xs, x :: acc)
      val elimVars = dedup (elimVars0, [])
      val k = List.length elimVars
    in
      if k = 0 then
        (case groebnerBasis bdg fctx id of
           MathError.Undetermined u => MathError.Undetermined u
         | MathError.Decided (id', _) => MathError.Decided id')
      else if isZero bdg fctx id then
        MathError.Decided (fromGroebnerBasis (r, []))
      else if k = n then
        (case groebnerBasis bdg fctx id of
           MathError.Undetermined u => MathError.Undetermined u
         | MathError.Decided (_, gb) =>
             if isUnitGb gb then
               MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one (#ring fctx) r]))
             else
               MathError.Decided (fromGroebnerBasis (r, [])))
      else
        let
          val rCtx = #ring fctx
          val keepVars =
            List.filter (fn i => not (List.exists (fn e => e = i) elimVars))
              (List.tabulate (n, fn i => i))
          val perm = Vector.fromList (elimVars @ keepVars)
          val permSpec : MPoly.ring_spec =
            {vars = Vector.tabulate (n, fn i => Vector.sub (vars, Vector.sub (perm, i)))}
          val permOrder = GroebnerCtx.Block (k, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
          val permRing : GroebnerCtx.ring = {spec = permSpec, order = permOrder}
          val permGens = List.map (fn g => permuteMPoly rCtx (permSpec, perm, g)) (#gens id)
        in
          case computeGbInRing bdg fctx (permRing, permGens) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided gbPerm =>
              let
                val kept =
                  List.mapPartial (fn g =>
                    let
                      val mp = GroebnerCtx.toMPoly rCtx g
                      val ok = List.all (fn (_, m) => not (monoUsesPrefix (m, k))) (MPoly.toTerms mp)
                    in
                      if ok then SOME (unpermuteMPoly rCtx (sp, perm, mp)) else NONE
                    end) gbPerm
              in
                MathError.Decided (fromGens fctx (r, kept))
              end
        end
    end

  fun intersect (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (i1 : 'a ideal, i2 : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.intersect", bdg)
      val r1 = #ring i1
      val () =
        if equalSpec (#spec r1, #spec (#ring i2)) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.intersect",
               "ideals belong to different polynomial rings")
    in
      if isZero bdg fctx i1 orelse isZero bdg fctx i2 then
        MathError.Decided (fromGroebnerBasis (r1, []))
      else
        case groebnerBasis bdg fctx i1 of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (_, gb1) =>
            if isUnitGb gb1 then
              MathError.Decided (fromGens fctx (r1, #gens i2))
            else
              (case groebnerBasis bdg fctx i2 of
                 MathError.Undetermined u => MathError.Undetermined u
               | MathError.Decided (_, gb2) =>
                   if isUnitGb gb2 then
                     MathError.Decided (fromGroebnerBasis (r1, gb1))
                   else
                     let
                       val rCtx = #ring fctx
                       val sp = #spec r1
                       val vars = #vars sp
                       val n = Vector.length vars
                       val tName = List.hd (freshVarNames (vars, "_tag", 1))
                       val extVars = Vector.tabulate (n + 1, fn i =>
                         if i = 0 then tName else Vector.sub (vars, i - 1))
                       val extSpec : MPoly.ring_spec = {vars = extVars}
                       val extOrd =
                         if n = 0 then GroebnerCtx.Lex
                         else GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
                       val extRing : GroebnerCtx.ring = {spec = extSpec, order = extOrd}
                       val tPoly = MPoly.var rCtx (extSpec, 0)
                       val oneMinusT = MPoly.sub rCtx (MPoly.const rCtx (extSpec, #one rCtx), tPoly)
                       fun liftP (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
                         MPoly.fromTerms rCtx (extSpec,
                           List.map (fn (c, m) =>
                             (c, Vector.tabulate (n + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                             (MPoly.toTerms p))
                       val gs1Ext = List.map (fn g =>
                         MPoly.mul rCtx (tPoly, liftP (GroebnerCtx.toMPoly rCtx g))) gb1
                       val gs2Ext = List.map (fn g =>
                         MPoly.mul rCtx (oneMinusT, liftP (GroebnerCtx.toMPoly rCtx g))) gb2
                     in
                       case computeGbInRing bdg fctx (extRing, gs1Ext @ gs2Ext) of
                         MathError.Undetermined u => MathError.Undetermined u
                       | MathError.Decided gbExt =>
                           let
                             val dropped =
                               List.mapPartial (fn g =>
                                 let
                                   val mp = GroebnerCtx.toMPoly rCtx g
                                   val ok = List.all (fn (_, m) => Vector.sub (m, 0) = 0) (MPoly.toTerms mp)
                                 in
                                   if ok then
                                     SOME (MPoly.fromTerms rCtx (sp,
                                       List.map (fn (c, m) =>
                                         (c, Vector.tabulate (n, fn i => Vector.sub (m, i + 1))))
                                         (MPoly.toTerms mp)))
                                   else NONE
                                 end) gbExt
                           in
                             MathError.Decided (fromGens fctx (r1, dropped))
                           end
                     end)
    end

  fun intersectMany (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, ids : 'a ideal list)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    case ids of
      [] => MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one (#ring fctx) r]))
    | [x] => MathError.Decided x
    | x :: xs =>
        let
          fun loop (acc, []) = MathError.Decided acc
            | loop (acc, y :: ys) =
                case intersect bdg fctx (acc, y) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided z => loop (z, ys)
        in
          loop (x, xs)
        end

  fun colonByPoly (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (id : 'a ideal, f : 'a MPoly.mpoly)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val rCtx = #ring fctx
    in
      if MPoly.isZero f then
        MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
      else if isZero bdg fctx id then
        MathError.Decided (fromGroebnerBasis (r, []))
      else if isMember bdg fctx (id, f) then
        MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
      else
        let
          val fIdeal = fromGens fctx (r, [f])
        in
          case intersect bdg fctx (id, fIdeal) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided interId =>
              let
                val quots =
                  List.mapPartial (fn h =>
                    if MPoly.isZero h then NONE
                    else
                      case MPoly.exactDivField fctx (h, f) of
                        SOME q => SOME q
                      | NONE =>
                          MathError.raiseError (MathError.Domain, "PolyIdeal.colon",
                            "internal exact division invariant failed in colon"))
                    (#gens interId)
              in
                MathError.Decided (fromGens fctx (r, quots))
              end
        end
    end

  fun colon (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (i1 : 'a ideal, i2 : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.colon", bdg)
      val r1 = #ring i1
      val () =
        if equalSpec (#spec r1, #spec (#ring i2)) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.colon",
               "ideals belong to different polynomial rings")
      val nz2 = List.filter (fn g => not (MPoly.isZero g)) (#gens i2)
    in
      if List.null nz2 then
        MathError.Decided (fromGroebnerBasis (r1, [GroebnerCtx.one (#ring fctx) r1]))
      else
        case groebnerBasis bdg fctx i1 of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (i1Gb, gb1) =>
            if isUnitGb gb1 then
              MathError.Decided i1Gb
            else if List.null gb1 then
              MathError.Decided (fromGroebnerBasis (r1, []))
            else
              let
                fun step ([], acc) = intersectMany bdg fctx (r1, List.rev acc)
                  | step (g :: gs, acc) =
                      case colonByPoly bdg fctx (i1Gb, g) of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided c =>
                          if isZero bdg fctx c then
                            MathError.Decided (fromGroebnerBasis (r1, []))
                          else
                            step (gs, c :: acc)
              in
                step (nz2, [])
              end
    end

  (* Rabinowitsch saturation `(I : f^oo)` in a single elimination Groebner basis *)
  fun saturateByPolyOnly (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (id : 'a ideal, f : 'a MPoly.mpoly)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val rCtx = #ring fctx
    in
      if MPoly.isZero f then
        MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
      else if isZero bdg fctx id then
        MathError.Decided (fromGroebnerBasis (r, []))
      else if MPoly.totalDegree f = 0 then
        MathError.Decided id
      else
        let
          val sp = #spec r
          val vars = #vars sp
          val n = Vector.length vars
          val tName = List.hd (freshVarNames (vars, "_sat", 1))
          val extVars = Vector.tabulate (n + 1, fn i =>
            if i = 0 then tName else Vector.sub (vars, i - 1))
          val extSpec : MPoly.ring_spec = {vars = extVars}
          val extOrd =
            if n = 0 then GroebnerCtx.Lex
            else GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
          val extRing : GroebnerCtx.ring = {spec = extSpec, order = extOrd}
          val tPoly = MPoly.var rCtx (extSpec, 0)
          fun liftP (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
            MPoly.fromTerms rCtx (extSpec,
              List.map (fn (c, m) =>
                (c, Vector.tabulate (n + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                (MPoly.toTerms p))
          val rabPoly = MPoly.sub rCtx (MPoly.mul rCtx (tPoly, liftP f), MPoly.const rCtx (extSpec, #one rCtx))
          val extGens = rabPoly :: List.map liftP (#gens id)
        in
          case computeGbInRing bdg fctx (extRing, extGens) of
            MathError.Undetermined u => MathError.Undetermined u
          | MathError.Decided gbExt =>
              let
                val kept =
                  List.mapPartial (fn g =>
                    let
                      val mp = GroebnerCtx.toMPoly rCtx g
                      val ok = List.all (fn (_, m) => Vector.sub (m, 0) = 0) (MPoly.toTerms mp)
                    in
                      if ok then
                        SOME (MPoly.fromTerms rCtx (sp,
                          List.map (fn (c, m) =>
                            (c, Vector.tabulate (n, fn i => Vector.sub (m, i + 1))))
                            (MPoly.toTerms mp)))
                      else NONE
                    end) gbExt
              in
                MathError.Decided (fromGens fctx (r, kept))
              end
        end
    end

  fun saturation (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (i1 : 'a ideal, i2 : 'a ideal)
        : ('a ideal * int, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.saturation", bdg)
      val r1 = #ring i1
      val rCtx = #ring fctx
      val () =
        if equalSpec (#spec r1, #spec (#ring i2)) then ()
        else MathError.raiseError (MathError.RingMismatch, "PolyIdeal.saturation",
               "ideals belong to different polynomial rings")
      val nz2 = List.filter (fn g => not (MPoly.isZero g)) (#gens i2)
    in
      case groebnerBasis bdg fctx i1 of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (i1Gb, gb1) =>
          if isUnitGb gb1 then
            MathError.Decided (i1Gb, 0)
          else if List.null nz2 then
            MathError.Decided (fromGroebnerBasis (r1, [GroebnerCtx.one rCtx r1]), 1)
          else if List.null gb1 then
            MathError.Decided (fromGroebnerBasis (r1, []), 0)
          else
            let
              fun satAll ([], acc) = intersectMany bdg fctx (r1, List.rev acc)
                | satAll (g :: gs, acc) =
                    case saturateByPolyOnly bdg fctx (i1Gb, g) of
                      MathError.Undetermined u => MathError.Undetermined u
                    | MathError.Decided s =>
                        if isZero bdg fctx s then
                          MathError.Decided (fromGroebnerBasis (r1, []))
                        else
                          satAll (gs, s :: acc)
            in
              case satAll (nz2, []) of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided satId =>
                  (case groebnerBasis bdg fctx satId of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided (satIdGb, gbSat) =>
                       let
                         (* Minimal k >= 0 such that (I : J^k) = satId <=> J^k * satId subseteq I *)
                         val gcJ = List.map (fn g => GroebnerCtx.fromMPoly rCtx (r1, g)) nz2
                         fun reduceList (ps : 'a GroebnerCtx.poly list) : 'a GroebnerCtx.poly list =
                           let
                             fun addUnique (p, acc) =
                               if GroebnerCtx.isZero p then acc
                               else if List.exists (fn q => GroebnerCtx.equal rCtx (p, q)) acc then acc
                               else p :: acc
                           in
                             List.foldl (fn (p, acc) =>
                               let val nf = GroebnerCtx.normalFormField fctx (p, gb1) in
                                 if GroebnerCtx.isZero nf then acc
                                 else
                                   let
                                     val lc = GroebnerCtx.leadCoeff rCtx nf
                                     val monic = GroebnerCtx.scale rCtx (#inv fctx lc, nf)
                                   in
                                     addUnique (monic, acc)
                                   end
                               end) [] ps
                           end
                         val initRem = reduceList gbSat
                         val maxSteps = Int.max (64, #maxDegree bdg * 4)
                         fun findExp (k, curRem) =
                           if List.null curRem then MathError.Decided (satIdGb, k)
                           else if k >= maxSteps then
                             MathError.Undetermined {
                               reason = "saturation exponent search exceeded budget",
                               partial = gbSat
                             }
                           else
                             let
                               val nextRaw =
                                 List.concat (List.map (fn j =>
                                   List.map (fn w => GroebnerCtx.mul rCtx (j, w)) curRem) gcJ)
                               val nextRem = reduceList nextRaw
                             in
                               findExp (k + 1, nextRem)
                             end
                       in
                         findExp (0, initRem)
                       end)
            end
    end

  fun leadingIdeal (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.leadingIdeal", bdg)
      val r = #ring id
      val rCtx = #ring fctx
    in
      case groebnerBasis bdg fctx id of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided (_, gb) =>
          let
            val lms =
              List.mapPartial (fn g =>
                case GroebnerCtx.leadMono g of
                  NONE => NONE
                | SOME m => SOME (GroebnerCtx.fromTerms rCtx (r, [(#one rCtx, m)]))) gb
          in
            MathError.Decided (fromGroebnerBasis (r, lms))
          end
    end

  (* ---- Independent Sets, Exact Krull Dimension, Hilbert Series & Hilbert Polynomial ---- *)

  fun monoSupportList (m : MPoly.mono) : int list =
    let
      val n = Vector.length m
      fun go (i, acc) =
        if i < 0 then acc
        else if Vector.sub (m, i) > 0 then go (i - 1, i :: acc)
        else go (i - 1, acc)
    in
      go (n - 1, [])
    end

  fun isSubsetSorted (xs : int list, ys : int list) : bool =
    case (xs, ys) of
      ([], _) => true
    | (_, []) => false
    | (x :: xr, y :: yr) =>
        if x = y then isSubsetSorted (xr, yr)
        else if x > y then isSubsetSorted (xs, yr)
        else false

  fun minimizeSupports (supps : int list list) : int list list =
    let
      val sorted = mergeSortBy (fn (a, b) => Int.compare (List.length a, List.length b)) supps
      fun keep ([], acc) = List.rev acc
        | keep (s :: rest, acc) =
            if List.exists (fn k => isSubsetSorted (k, s)) acc then keep (rest, acc)
            else keep (rest, s :: acc)
    in
      keep (sorted, [])
    end

  fun insertSortedInt (x : int, xs : int list) : int list =
    case xs of
      [] => [x]
    | y :: ys =>
        if x < y then x :: y :: ys
        else if x = y then xs
        else y :: insertSortedInt (x, ys)

  fun listCompareInt (a : int list, b : int list) : order =
    case (a, b) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xs, y :: ys) =>
        (case Int.compare (x, y) of
           EQUAL => listCompareInt (xs, ys)
         | ord => ord)

  (* Compute all maximal strongly independent sets of variables modulo `LM(gb)` via minimal hitting sets *)
  fun independentSetsFromLms (n : int, lms : MPoly.mono list) : int list list =
    if List.exists (fn m => monoDeg m = 0) lms then []
    else if List.null lms then [List.tabulate (n, fn i => i)]
    else
      let
        val supps = minimizeSupports (List.map monoSupportList lms)
        (* A set U is strongly independent iff complement V = {0..n-1} \ U hits every S in supps.
           Minimal hitting sets V correspond bijectively to maximal strongly independent sets U. *)
        fun hits (vSet : int list, s : int list) : bool =
          let
            fun go ([], _) = false
              | go (_, []) = false
              | go (x :: xs, y :: ys) =
                  if x = y then true
                  else if x < y then go (xs, y :: ys)
                  else go (x :: xs, ys)
          in
            go (vSet, s)
          end
        fun findMinHitting (uncovered : int list list, chosen : int list, acc : int list list) : int list list =
          case uncovered of
            [] => chosen :: acc
          | _ =>
              (* Pick smallest uncovered clause to minimize branching *)
              let
                fun pickMin ([], best) = best
                  | pickMin (c :: cs, best) =
                      if List.length c < List.length best then pickMin (cs, c)
                      else pickMin (cs, best)
                val clause = pickMin (List.tl uncovered, List.hd uncovered)
              in
                List.foldl (fn (v, a) =>
                  let
                    val chosen' = insertSortedInt (v, chosen)
                    val uncov' = List.filter (fn s => not (hits ([v], s))) uncovered
                  in
                    findMinHitting (uncov', chosen', a)
                  end) acc clause
              end
        val rawHitting = findMinHitting (supps, [], [])
        val minHitting = minimizeSupports rawHitting
        val allVars = List.tabulate (n, fn i => i)
        fun complement (vSet : int list) : int list =
          List.filter (fn i => not (hits ([i], vSet))) allVars
        val indepSets = List.map complement minHitting
      in
        mergeSortBy (fn (a, b) =>
          case Int.compare (List.length b, List.length a) of
            EQUAL => listCompareInt (a, b)
          | ord => ord) indepSets
      end

  fun independentSets (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : (int list list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.independentSets", bdg)
      val r = #ring id
      val n = Vector.length (#vars (#spec r))
      val gbDec =
        if GroebnerCtx.isGlobalOrder (n, #order r) then
          (case groebnerBasis bdg fctx id of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (_, gb) => MathError.Decided gb)
        else
          gbInGlobalOrder bdg fctx (id, GroebnerCtx.GrevLex)
    in
      case gbDec of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gb =>
          let
            val lms = List.mapPartial GroebnerCtx.leadMono gb
          in
            MathError.Decided (independentSetsFromLms (n, lms))
          end
    end

  fun dimension (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : (int, 'a GroebnerCtx.poly list) MathError.decision =
    case independentSets bdg fctx id of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided [] => MathError.Decided ~1
    | MathError.Decided (u0 :: _) => MathError.Decided (List.length u0)

  fun hilbertPolyFromSeries (num : IntPoly.t, d : int) : RatPoly.t =
    if IntPoly.isZero num orelse d <= 0 then RatPoly.zero
    else
      let
        val degQ = IntPoly.degree num
        (* binom(x - k + d - 1, d - 1) = prod_{j=1}^{d-1} (x - k + j) / (d - 1)! *)
        fun factInf k =
          let fun go (i, acc) = if i > k then acc else go (i + 1, IntInf.* (acc, IntInf.fromInt i)) in
            go (2, oneI)
          end
        val invFact = Rational.make (oneI, factInf (d - 1))
        fun binomShiftPoly (k : int) : RatPoly.t =
          let
            fun go (j, acc) =
              if j >= d then acc
              else
                let
                  val lin = RatPoly.add (RatPoly.x, RatPoly.const (Rational.fromInt (j - k)))
                in
                  go (j + 1, RatPoly.mul (acc, lin))
                end
          in
            RatPoly.scale (invFact, go (1, RatPoly.one))
          end
        fun sumTerms (k, acc) =
          if k > degQ then acc
          else
            let val ck = IntPoly.coeff (num, k) in
              if ck = zeroI then sumTerms (k + 1, acc)
              else
                let
                  val term = RatPoly.scale (Rational.fromIntInf ck, binomShiftPoly k)
                in
                  sumTerms (k + 1, RatPoly.add (acc, term))
                end
            end
      in
        sumTerms (0, RatPoly.zero)
      end

  fun hilbertData (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : (hilbert_data, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.hilbertData", bdg)
      val r = #ring id
      val n = Vector.length (#vars (#spec r))
      val homog = isHomogeneous id
      val gbDec =
        if (homog andalso GroebnerCtx.isGlobalOrder (n, #order r))
           orelse isDegCompatOrder (#order r)
        then
          (case groebnerBasis bdg fctx id of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided (_, gb) => MathError.Decided gb)
        else
          gbInGlobalOrder bdg fctx (id, GroebnerCtx.GrevLex)
    in
      case gbDec of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gb =>
          let
            val lms = List.mapPartial GroebnerCtx.leadMono gb
            val {numerator, denominatorExp} = HilbertGb.monomialHilbertSeries (n, lms)
          in
            if IntPoly.isZero numerator then
              MathError.Decided {
                numerator = IntPoly.zero,
                denominatorExp = 0,
                hilbertPoly = RatPoly.zero,
                dimension = ~1,
                degree = zeroI
              }
            else
              let
                val degVal = IntPoly.eval (numerator, oneI)
                val hPoly = hilbertPolyFromSeries (numerator, denominatorExp)
              in
                MathError.Decided {
                  numerator = numerator,
                  denominatorExp = denominatorExp,
                  hilbertPoly = hPoly,
                  dimension = denominatorExp,
                  degree = degVal
                }
              end
          end
    end

  (* ---- Zero-Dimensional Minimal Polynomial via Incremental Sparse Echelon ---- *)

  fun minPolyModGb (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, gb : 'a GroebnerCtx.poly list, f : 'a GroebnerCtx.poly, maxDeg : int)
        : 'a PolyCtx.poly =
    let
      val rCtx = #ring fctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val addF = #add rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val negF = #neg rCtx
      val isZeroF = #isZero rCtx
      val invF = #inv fctx

      (* Sparse polynomial vector represented as MonoMap: mono -> coeff, with leading monomial pivot *)
      type sparse_vec = 'a MonoMap.map
      fun polyToMap (p : 'a GroebnerCtx.poly) : sparse_vec =
        List.foldl (fn ((c, m), mp) =>
          if isZeroF c then mp else MonoMap.insert (mp, m, c)) MonoMap.empty (GroebnerCtx.toTerms p)

      fun mapScale (c : 'a, mp : sparse_vec) : sparse_vec =
        MonoMap.map (fn x => mulF (c, x)) mp

      fun mapSubScale (v : sparse_vec, c : 'a, u : sparse_vec) : sparse_vec =
        MonoMap.foldli (fn (m, um, acc) =>
          let
            val cur = case MonoMap.find (acc, m) of SOME x => x | NONE => zeroV
            val nxt = subF (cur, mulF (c, um))
          in
            if isZeroF nxt then MonoMap.remove (acc, m)
            else MonoMap.insert (acc, m, nxt)
          end) v u

      fun combSubScale (xs : (int * 'a) list, c : 'a, ys : (int * 'a) list) : (int * 'a) list =
        if isZeroF c then xs
        else
          let
            fun go ([], []) = []
              | go (a, []) = a
              | go ([], (j, y) :: bs) =
                  let val v = negF (mulF (c, y)) in
                    if isZeroF v then go ([], bs) else (j, v) :: go ([], bs)
                  end
              | go ((i, x) :: xs', (j, y) :: ys') =
                  if i < j then (i, x) :: go (xs', (j, y) :: ys')
                  else if j < i then
                    let val v = negF (mulF (c, y)) in
                      if isZeroF v then go ((i, x) :: xs', ys')
                      else (j, v) :: go ((i, x) :: xs', ys')
                    end
                  else
                    let val v = subF (x, mulF (c, y)) in
                      if isZeroF v then go (xs', ys') else (i, v) :: go (xs', ys')
                    end
          in
            go (xs, ys)
          end

      fun combScale (c : 'a, xs : (int * 'a) list) : (int * 'a) list =
        List.mapPartial (fn (i, x) =>
          let val v = mulF (c, x) in if isZeroF v then NONE else SOME (i, v) end) xs

      fun firstEntry (mp : sparse_vec) : (MPoly.mono * 'a) option =
        MonoMap.firsti mp

      fun reduceVec (pivs : (MPoly.mono * sparse_vec * (int * 'a) list) list, v0 : sparse_vec) =
        let
          fun go ([], v, comb) = (v, comb)
            | go ((pm, pVec, pComb) :: rest, v, comb) =
                case MonoMap.find (v, pm) of
                  NONE => go (rest, v, comb)
                | SOME c =>
                    go (rest, mapSubScale (v, c, pVec), combSubScale (comb, negF c, pComb))
        in
          go (pivs, v0, [])
        end

      val oneP = GroebnerCtx.normalFormField fctx (GroebnerCtx.one rCtx r, gb)
      val fRed = GroebnerCtx.normalFormField fctx (f, gb)

      fun loop (k : int, curP : 'a GroebnerCtx.poly,
                pivsRev : (MPoly.mono * sparse_vec * (int * 'a) list) list) : 'a PolyCtx.poly =
        let
          val v = polyToMap curP
          val (vRed, comb) = reduceVec (List.rev pivsRev, v)
        in
          case firstEntry vRed of
            NONE =>
              (* curP = sum_{(j, c) in comb} c * f^j => f^k - sum c * f^j = 0 *)
              let
                val arr = Array.array (k + 1, zeroV)
                val () = Array.update (arr, k, oneV)
                val () = List.app (fn (j, c) => Array.update (arr, j, negF c)) comb
              in
                PolyCtx.normalize rCtx (Array.vector arr)
              end
          | SOME (pm, pc) =>
              if k >= maxDeg then
                MathError.raiseError (MathError.Budget, "PolyIdeal.minPolyModGb",
                  "minimal polynomial degree exceeded limit")
              else
                let
                  val invC = invF pc
                  val pVec = mapScale (invC, vRed)
                  val pComb = combScale (invC, combSubScale ([(k, oneV)], oneV, comb))
                  val nextP = GroebnerCtx.normalFormField fctx (GroebnerCtx.mul rCtx (curP, fRed), gb)
                in
                  loop (k + 1, nextP, (pm, pVec, pComb) :: pivsRev)
                end
        end
    in
      loop (0, oneP, [])
    end

  fun evalUniAtMPoly (rCtx : 'a RingCtx.ring_ctx)
        (sp : MPoly.ring_spec, uni : 'a PolyCtx.poly, arg : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val d = Vector.length uni - 1
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.sub (uni, i)
            val term = MPoly.add rCtx (MPoly.mul rCtx (acc, arg), MPoly.const rCtx (sp, ci))
          in
            horner (i - 1, term)
          end
    in
      if d < 0 then MPoly.zero sp else horner (d, MPoly.zero sp)
    end

  fun uniToMPolyInVar (rCtx : 'a RingCtx.ring_ctx)
        (sp : MPoly.ring_spec, varIdx : int, uni : 'a PolyCtx.poly) : 'a MPoly.mpoly =
    let
      val n = Vector.length (#vars sp)
      val terms =
        Vector.foldli (fn (e, c, acc) =>
          if #isZero rCtx c then acc
          else
            let val m = Vector.tabulate (n, fn i => if i = varIdx then e else 0) in
              (c, m) :: acc
            end) [] uni
    in
      MPoly.fromTerms rCtx (sp, terms)
    end

  (* ---- Small Finite-Field Helper & Char-p Frobenius p-th Root Ideal ---- *)

  fun tryPrimeFieldCtx (fctx : 'a RingCtx.field_ctx) : 'a RingCtx.finite_field_ctx option =
    let
      val rCtx = #ring fctx
      val p = #characteristic rCtx
    in
      if IntInf.<= (p, zeroI) orelse IntInf.> (p, IntInf.fromInt 1000003) then NONE
      else
        let
          (* Check whether K is prime field F_p by checking a primitive generator or small elements *)
          val pm1 = IntInf.- (p, oneI)
          val {factors = pm1Facs, ...} = FactorInt.factorInt pm1
          fun findPrim k =
            if IntInf.>= (k, p) then #one rCtx
            else
              let
                val elem = #fromInt rCtx k
                val ok =
                  not (#isZero rCtx elem)
                  andalso List.all (fn (q, _) =>
                    not (#equal rCtx (RingCtx.pow rCtx (elem, IntInf.quot (pm1, q)), #one rCtx))) pm1Facs
              in
                if ok then elem else findPrim (IntInf.+ (k, oneI))
              end
          val prim = if p = twoI then #one rCtx else findPrim twoI
        in
          SOME {
            field = fctx,
            prime = p,
            degree = 1,
            order = p,
            primRoot = prim,
            frobenius = fn (c, _) => c
          }
        end
    end

  fun allCoeffsInPrimeField (fctx : 'a RingCtx.field_ctx, p : IntInf.int, cs : 'a list) : bool =
    let val rCtx = #ring fctx in
      List.all (fn c => #equal rCtx (RingCtx.pow rCtx (c, p), c)) cs
    end

  (* Compute c^(1/p) in a finite/perfect field of characteristic p > 0 *)
  fun invFrobeniusOpt (fctx : 'a RingCtx.field_ctx, p : IntInf.int, c : 'a) : 'a option =
    let
      val rCtx = #ring fctx
    in
      if #isZero rCtx c then SOME c
      else
        let
          val baseLen = String.size (#toString rCtx c)
          val maxLen = Int.max (128, baseLen * 8)
          fun loop (prev, cur, step) =
            if #equal rCtx (cur, c) then SOME prev
            else if step >= 12 orelse String.size (#toString rCtx cur) > maxLen then NONE
            else loop (cur, RingCtx.pow rCtx (cur, p), step + 1)
        in
          loop (c, RingCtx.pow rCtx (c, p), 1)
        end
    end

  (* Compute p-th root ideal I^[1/p] = { f : f^p in I } for small prime char p > 0 *)
  fun pthRootIdealOnce (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : ('a ideal * bool, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val rCtx = #ring fctx
      val p = #characteristic rCtx
    in
      if IntInf.<= (p, zeroI) orelse IntInf.> (p, IntInf.fromInt 13)
         orelse isZero bdg fctx id
      then
        MathError.Decided (id, false)
      else
        case groebnerBasis bdg fctx id of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (idGb, gb) =>
            if isUnitGb gb then MathError.Decided (idGb, false)
            else
              let
                val pInt = IntInf.toInt p
                val sp = #spec r
                val vars = #vars sp
                val n = Vector.length vars
                val yNames = freshVarNames (vars, "_fr", n)
                val extVars = Vector.tabulate (2 * n, fn i =>
                  if i < n then Vector.sub (vars, i) else List.nth (yNames, i - n))
                val extSpec : MPoly.ring_spec = {vars = extVars}
                val extRing : GroebnerCtx.ring = {
                  spec = extSpec,
                  order = GroebnerCtx.Block (n, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
                }
                fun liftX (g : 'a GroebnerCtx.poly) : 'a MPoly.mpoly =
                  MPoly.fromTerms rCtx (extSpec,
                    List.map (fn (c, m) =>
                      (c, Vector.tabulate (2 * n, fn i => if i < n then Vector.sub (m, i) else 0)))
                      (GroebnerCtx.toTerms g))
                val frobRels =
                  List.tabulate (n, fn i =>
                    let
                      val yi = MPoly.var rCtx (extSpec, n + i)
                      val xip = MPoly.pow rCtx (MPoly.var rCtx (extSpec, i), pInt)
                    in
                      MPoly.sub rCtx (yi, xip)
                    end)
                val extGens = List.map liftX gb @ frobRels
              in
                case computeGbInRing bdg fctx (extRing, extGens) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided gbExt =>
                    let
                      fun takeRootTerms ([], acc) = SOME (List.rev acc)
                        | takeRootTerms ((c, m) :: rest, acc) =
                            (case invFrobeniusOpt (fctx, p, c) of
                               NONE => NONE
                             | SOME cRoot =>
                                 let
                                   val mOrig = Vector.tabulate (n, fn i => Vector.sub (m, n + i))
                                 in
                                   takeRootTerms (rest, (cRoot, mOrig) :: acc)
                                 end)
                      val rootGens =
                        List.mapPartial (fn g =>
                          let
                            val terms = GroebnerCtx.toTerms g
                            val inYOnly = List.all (fn (_, m) => not (monoUsesPrefix (m, n))) terms
                          in
                            if not inYOnly then NONE
                            else
                              case takeRootTerms (terms, []) of
                                NONE => NONE
                              | SOME rTerms => SOME (MPoly.fromTerms rCtx (sp, rTerms))
                          end) gbExt
                      val expanded = fromGens fctx (r, #gens idGb @ rootGens)
                    in
                      if isSubset bdg fctx (expanded, idGb) then
                        MathError.Decided (idGb, false)
                      else
                        MathError.Decided (expanded, true)
                    end
              end
    end

  fun pthRootClosure (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val p = #characteristic (#ring fctx)
    in
      if IntInf.<= (p, zeroI) orelse IntInf.> (p, IntInf.fromInt 13) then
        MathError.Decided id
      else
        let
          fun loop (cur, steps) =
            if steps >= 16 then MathError.Decided cur
            else
              case pthRootIdealOnce bdg fctx cur of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided (nxt, changed) =>
                  if changed then loop (nxt, steps + 1) else MathError.Decided nxt
        in
          loop (id, 0)
        end
    end

  (* Robust multivariate factoring helper handling small prime fields cleanly *)
  fun factorMPolySafe (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (p : 'a MPoly.mpoly) : 'a * ('a MPoly.mpoly * int) list =
    (MPoly.factorField fctx factorUni p)
    handle MathError.Error {kind = MathError.Unsupported, ...} =>
      let
        val rCtx = #ring fctx
        val pChar = #characteristic rCtx
        val coeffs = List.map #1 (MPoly.toTerms p)
      in
        case tryPrimeFieldCtx fctx of
          SOME ffCtx =>
            if allCoeffsInPrimeField (fctx, pChar, coeffs) then
              MPoly.factorFiniteField ffCtx p
            else
              let
                val lc = case MPoly.toTerms p of [] => #zero rCtx | (c, _) :: _ => c
              in
                (lc, [(MPoly.scale rCtx (#inv fctx lc, p), 1)])
              end
        | NONE =>
            let
              val lc = case MPoly.toTerms p of [] => #zero rCtx | (c, _) :: _ => c
            in
              (lc, [(MPoly.scale rCtx (#inv fctx lc, p), 1)])
            end
      end

  (* ---- Multivariate Rational Function Field `K(U)` for Positive-Dim GTZ/SY Reduction ---- *)

  type 'a func_elt = {num : 'a MPoly.mpoly, den : 'a MPoly.mpoly}

  fun mkFuncFieldCtx (fctx : 'a RingCtx.field_ctx, uSpec : MPoly.ring_spec)
        : 'a func_elt RingCtx.field_ctx =
    let
      val rCtx = #ring fctx
      val zeroP = MPoly.zero uSpec
      val oneP = MPoly.const rCtx (uSpec, #one rCtx)
      fun leadCoeffP (p : 'a MPoly.mpoly) : 'a =
        case MPoly.toTerms p of
          [] => #zero rCtx
        | (c, _) :: _ => c
      fun makeFrac (num0 : 'a MPoly.mpoly, den0 : 'a MPoly.mpoly) : 'a func_elt =
        if MPoly.isZero den0 then
          MathError.raiseError (MathError.DivByZero, "PolyIdeal.funcField", "division by zero in K(U)")
        else if MPoly.isZero num0 then
          {num = zeroP, den = oneP}
        else
          let
            val g = MPoly.gcdField fctx (num0, den0)
            val n1 =
              if MPoly.totalDegree g <= 0 then num0
              else Option.valOf (MPoly.exactDivField fctx (num0, g))
            val d1 =
              if MPoly.totalDegree g <= 0 then den0
              else Option.valOf (MPoly.exactDivField fctx (den0, g))
            val lcD = leadCoeffP d1
            val invLc = #inv fctx lcD
          in
            {num = MPoly.scale rCtx (invLc, n1), den = MPoly.scale rCtx (invLc, d1)}
          end
      fun isZeroF ({num, ...} : 'a func_elt) = MPoly.isZero num
      fun eqF (a : 'a func_elt, b : 'a func_elt) =
        MPoly.equal rCtx (#num a, #num b) andalso MPoly.equal rCtx (#den a, #den b)
      fun cmpF (a : 'a func_elt, b : 'a func_elt) =
        case MPoly.compare rCtx (#num a, #num b) of
          EQUAL => MPoly.compare rCtx (#den a, #den b)
        | ord => ord
      fun toStrF ({num, den} : 'a func_elt) =
        if MPoly.equal rCtx (den, oneP) then MPoly.toString rCtx num
        else "(" ^ MPoly.toString rCtx num ^ ")/(" ^ MPoly.toString rCtx den ^ ")"
      fun addF (a : 'a func_elt, b : 'a func_elt) =
        if isZeroF a then b
        else if isZeroF b then a
        else
          makeFrac
            (MPoly.add rCtx (MPoly.mul rCtx (#num a, #den b), MPoly.mul rCtx (#num b, #den a)),
             MPoly.mul rCtx (#den a, #den b))
      fun subF (a : 'a func_elt, b : 'a func_elt) =
        if isZeroF b then a
        else
          makeFrac
            (MPoly.sub rCtx (MPoly.mul rCtx (#num a, #den b), MPoly.mul rCtx (#num b, #den a)),
             MPoly.mul rCtx (#den a, #den b))
      fun negF ({num, den} : 'a func_elt) = {num = MPoly.neg rCtx num, den = den}
      fun mulF (a : 'a func_elt, b : 'a func_elt) =
        if isZeroF a orelse isZeroF b then {num = zeroP, den = oneP}
        else makeFrac (MPoly.mul rCtx (#num a, #num b), MPoly.mul rCtx (#den a, #den b))
      fun invF (a : 'a func_elt) =
        if isZeroF a then
          MathError.raiseError (MathError.DivByZero, "PolyIdeal.funcField", "inverse of zero in K(U)")
        else makeFrac (#den a, #num a)
      fun invOptF (a : 'a func_elt) = if isZeroF a then NONE else SOME (invF a)
      fun fromIntF (k : IntInf.int) : 'a func_elt =
        let val ck = #fromInt rCtx k in
          if #isZero rCtx ck then {num = zeroP, den = oneP}
          else {num = MPoly.const rCtx (uSpec, ck), den = oneP}
        end
      fun fromRatF (q : Rational.t) : 'a func_elt =
        let val cq = #fromRational fctx q in
          if #isZero rCtx cq then {num = zeroP, den = oneP}
          else {num = MPoly.const rCtx (uSpec, cq), den = oneP}
        end
      val funcRing : 'a func_elt RingCtx.ring_ctx = {
        name = #name rCtx ^ "(U)",
        isCommutative = true,
        characteristic = #characteristic rCtx,
        zero = {num = zeroP, den = oneP},
        one = {num = oneP, den = oneP},
        isZero = isZeroF,
        equal = eqF,
        compare = cmpF,
        toString = toStrF,
        add = addF,
        sub = subF,
        neg = negF,
        mul = mulF,
        fromInt = fromIntF,
        invOpt = invOptF
      }
    in
      {
        ring = funcRing,
        inv = invF,
        divF = fn (a, b) => mulF (a, invF b),
        fromRational = fromRatF
      }
    end

  (* Univariate factorizer over `K(U)[T]` reducing via Gauss content to `MPoly.factorField` on `K[T, U]` *)
  fun mkFuncFieldFactorUni (fctx : 'a RingCtx.field_ctx,
                            factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
                            uSpec : MPoly.ring_spec,
                            kuFctx : 'a func_elt RingCtx.field_ctx)
        : 'a func_elt PolyCtx.poly -> 'a func_elt * ('a func_elt PolyCtx.poly * int) list =
    fn p0 =>
      let
        val rCtx = #ring fctx
        val kuR = #ring kuFctx
        val p = PolyCtx.normalize kuR p0
        val degT = PolyCtx.degree p
      in
        if degT < 0 then
          MathError.raiseError (MathError.Domain, "PolyIdeal.factorUniKU", "cannot factor zero polynomial")
        else
          let
            val lc = Vector.sub (p, degT)
          in
            if degT = 0 then (lc, [])
            else if degT = 1 then (lc, [(PolyCtx.makeMonic kuFctx p, 1)])
            else
              let
                val oneU = MPoly.const rCtx (uSpec, #one rCtx)
                (* Common denominator in K[U] *)
                val denLcm =
                  Vector.foldl (fn ({den, ...}, acc) =>
                    let
                      val g = MPoly.gcdField fctx (acc, den)
                      val q = Option.valOf (MPoly.exactDivField fctx (den, g))
                    in
                      MPoly.mul rCtx (acc, q)
                    end) oneU p
                val cleared : 'a MPoly.mpoly vector =
                  Vector.map (fn {num, den} =>
                    if MPoly.isZero num then MPoly.zero uSpec
                    else
                      let val q = Option.valOf (MPoly.exactDivField fctx (denLcm, den)) in
                        MPoly.mul rCtx (num, q)
                      end) p
                (* Divide out Gauss content in K[U] *)
                val contU =
                  Vector.foldl (fn (cp, g) =>
                    if MPoly.isZero cp then g
                    else if MPoly.isZero g then cp
                    else MPoly.gcdField fctx (g, cp)) (MPoly.zero uSpec) cleared
                val primU =
                  if MPoly.totalDegree contU <= 0 then cleared
                  else Vector.map (fn cp =>
                    if MPoly.isZero cp then cp
                    else Option.valOf (MPoly.exactDivField fctx (cp, contU))) cleared
                (* Convert to polynomial in K[T, U_0, ..., U_{d-1}] *)
                val uVars = #vars uSpec
                val d = Vector.length uVars
                val tName = List.hd (freshVarNames (uVars, "_T", 1))
                val tuSpec : MPoly.ring_spec = {
                  vars = Vector.tabulate (d + 1, fn i => if i = 0 then tName else Vector.sub (uVars, i - 1))
                }
                val termsTU =
                  Vector.foldli (fn (dt, cp, acc) =>
                    List.foldl (fn ((c, mU), a2) =>
                      (c, Vector.tabulate (d + 1, fn i => if i = 0 then dt else Vector.sub (mU, i - 1))) :: a2)
                      acc (MPoly.toTerms cp)) [] primU
                val polyTU = MPoly.fromTerms rCtx (tuSpec, termsTU)
                val (_, facsTU) = factorMPolySafe fctx factorUni polyTU
                fun toKuPoly (g : 'a MPoly.mpoly) : 'a func_elt PolyCtx.poly option =
                  let
                    val dg = MPoly.degreeIn (g, 0)
                  in
                    if dg <= 0 then NONE
                    else
                      let
                        val buckets = Array.array (dg + 1, [])
                        val () =
                          List.app (fn (c, m) =>
                            let
                              val dt = Vector.sub (m, 0)
                              val mU = Vector.tabulate (d, fn i => Vector.sub (m, i + 1))
                            in
                              Array.update (buckets, dt, (c, mU) :: Array.sub (buckets, dt))
                            end) (MPoly.toTerms g)
                        val vec =
                          Vector.tabulate (dg + 1, fn dt =>
                            let val mp = MPoly.fromTerms rCtx (uSpec, Array.sub (buckets, dt)) in
                              {num = mp, den = oneU}
                            end)
                      in
                        SOME (PolyCtx.makeMonic kuFctx vec)
                      end
                  end
                val facsKU =
                  List.mapPartial (fn (g, e) =>
                    case toKuPoly g of
                      NONE => NONE
                    | SOME gp => SOME (gp, e)) facsTU
              in
                (lc, facsKU)
              end
          end
      end

  (* ---- Zero-Dimensional Radical & GTZ Primary Decomposition (Polymorphic over any Field) ---- *)

  fun sqfreeFromFactorUni (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (f : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val rCtx = #ring fctx
      val (_, facs) = factorUni f
    in
      List.foldl (fn ((g, _), acc) => PolyCtx.mul rCtx (acc, g))
        (Vector.fromList [#one rCtx]) facs
    end

  (* Berlekamp Frobenius splitting `a |-> a^p - a` for zero-dim radical algebra over small prime field F_p *)
  fun berlekampSplitZeroDim (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, gbRad : 'a GroebnerCtx.poly list, p : IntInf.int)
        : 'a GroebnerCtx.poly option =
    let
      val rCtx = #ring fctx
    in
      case Fglm.quotientBasis gbRad of
        NONE => NONE
      | SOME stdMonos =>
          let
            val d = List.length stdMonos
          in
            if d <= 1 then NONE
            else
              let
                val idxMap =
                  let
                    fun go ([], _, acc) = acc
                      | go (m :: ms, i, acc) = go (ms, i + 1, MonoMap.insert (acc, m, i))
                  in
                    go (stdMonos, 0, MonoMap.empty)
                  end
                fun polyToVec (q : 'a GroebnerCtx.poly) : 'a vector =
                  let
                    val arr = Array.array (d, #zero rCtx)
                    val () = List.app (fn (c, m) =>
                      let val i = MonoMap.lookup (idxMap, m) in
                        Array.update (arr, i, #add rCtx (Array.sub (arr, i), c))
                      end) (GroebnerCtx.toTerms q)
                  in
                    Array.vector arr
                  end
                fun powModGb (base : 'a GroebnerCtx.poly, e : IntInf.int) : 'a GroebnerCtx.poly =
                  let
                    fun go (b, k, acc) =
                      if k = zeroI then acc
                      else
                        let
                          val (q, rem) = IntInf.quotRem (k, twoI)
                          val acc' =
                            if rem = oneI then
                              GroebnerCtx.normalFormField fctx (GroebnerCtx.mul rCtx (acc, b), gbRad)
                            else acc
                        in
                          if q = zeroI then acc'
                          else go (GroebnerCtx.normalFormField fctx (GroebnerCtx.mul rCtx (b, b), gbRad), q, acc')
                        end
                  in
                    go (base, e, GroebnerCtx.one rCtx r)
                  end
                val monoVec = Vector.fromList stdMonos
                (* Build d x d matrix M where row i is coords(m_i^p - m_i) *)
                val mat =
                  Vector.tabulate (d, fn i =>
                    let
                      val mi = GroebnerCtx.fromTerms rCtx (r, [(#one rCtx, Vector.sub (monoVec, i))])
                      val mip = powModGb (mi, p)
                      val diff = GroebnerCtx.sub rCtx (mip, mi)
                    in
                      polyToVec diff
                    end)
                val kerMat = MatCtx.ker fctx mat
                val kRows = Vector.length kerMat
              in
                if kRows <= 1 then NONE
                else
                  (* Find a non-constant element in the Berlekamp subalgebra *)
                  let
                    val oneIdx = MonoMap.lookup (idxMap, zeroMono (Vector.length (#vars (#spec r))))
                    fun isNonConst (row : 'a vector) : bool =
                      let
                        fun go j =
                          if j >= d then false
                          else if j <> oneIdx andalso not (#isZero rCtx (Vector.sub (row, j))) then true
                          else go (j + 1)
                      in
                        go 0
                      end
                    fun findRow i =
                      if i >= kRows then NONE
                      else
                        let val row = Vector.sub (kerMat, i) in
                          if isNonConst row then
                            let
                              val terms =
                                Vector.foldli (fn (j, c, acc) =>
                                  if #isZero rCtx c then acc
                                  else (c, Vector.sub (monoVec, j)) :: acc) [] row
                            in
                              SOME (GroebnerCtx.fromTerms rCtx (r, terms))
                            end
                          else findRow (i + 1)
                        end
                  in
                    findRow 0
                  end
              end
          end
    end

  fun radicalZeroDim (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (runPthRoot : bool)
        (id : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val sp = #spec r
      val n = Vector.length (#vars sp)
      val rCtx = #ring fctx
      val grevRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
    in
      case gbInGlobalOrder bdg fctx (id, GroebnerCtx.GrevLex) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gb =>
          if isUnitGb gb then MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
          else if n = 0 then MathError.Decided (fromGroebnerBasis (r, []))
          else
            let
              val dimQ =
                case Fglm.quotientBasis gb of
                  SOME ms => List.length ms
                | NONE => Int.max (1, #maxDegree bdg)
              val maxD = Int.max (dimQ + 2, #maxDegree bdg)
              fun addSqf (i, acc) =
                if i >= n then acc
                else
                  let
                    val xi = GroebnerCtx.fromTerms rCtx (grevRing, [(#one rCtx, unitMono (n, i))])
                    val mp = minPolyModGb fctx (grevRing, gb, xi, maxD)
                    val sqf = sqfreeFromFactorUni fctx factorUni mp
                    val sqfPoly = uniToMPolyInVar rCtx (sp, i, sqf)
                  in
                    addSqf (i + 1, sqfPoly :: acc)
                  end
              val radGens = addSqf (0, #gens id)
              val radCand = fromGens fctx (r, radGens)
            in
              if runPthRoot then pthRootClosure bdg fctx radCand
              else MathError.Decided radCand
            end
    end

  fun primaryDecompZeroDim (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (extraRadOpt : ('a ideal -> ('a ideal, 'a GroebnerCtx.poly list) MathError.decision) option)
        (id : 'a ideal)
        : ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val sp = #spec r
      val n = Vector.length (#vars sp)
      val rCtx = #ring fctx
      val grevRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
      val pChar = #characteristic rCtx

      fun decompose (curId : 'a ideal)
            : ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision =
        case gbInGlobalOrder bdg fctx (curId, GroebnerCtx.GrevLex) of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided gb =>
            if isUnitGb gb then MathError.Decided []
            else if n = 0 then
              MathError.Decided [{
                primary = fromGroebnerBasis (r, []),
                associatedPrime = fromGroebnerBasis (r, [])
              }]
            else
              let
                val dimQ =
                  case Fglm.quotientBasis gb of
                    SOME ms => List.length ms
                  | NONE =>
                      MathError.raiseError (MathError.Domain, "PolyIdeal.primaryDecompZeroDim",
                        "ideal is not zero-dimensional")
                val maxD = Int.max (dimQ + 2, #maxDegree bdg)

                (* Step 1: Split along each coordinate minimal polynomial *)
                fun scanVars (i, sqfAcc) =
                  if i >= n then MathError.Decided (NONE, sqfAcc)
                  else
                    let
                      val xi = GroebnerCtx.fromTerms rCtx (grevRing, [(#one rCtx, unitMono (n, i))])
                      val mp = minPolyModGb fctx (grevRing, gb, xi, maxD)
                      val (_, facs) = factorUni mp
                    in
                      case facs of
                        [] => MathError.Decided (NONE, sqfAcc)
                      | [(irred, _)] =>
                          let
                            val pUni = uniToMPolyInVar rCtx (sp, i, irred)
                          in
                            scanVars (i + 1, (i, PolyCtx.degree irred, pUni) :: sqfAcc)
                          end
                      | _ =>
                          (* CRT split: curId = cap_j (curId + <q_j(x_i)^e_j>) *)
                          let
                            val branches =
                              List.map (fn (q, e) =>
                                let
                                  val qe = RingCtx.pow (PolyCtx.polyRingCtx rCtx) (q, IntInf.fromInt e)
                                  val g = uniToMPolyInVar rCtx (sp, i, qe)
                                in
                                  fromGens fctx (r, g :: #gens curId)
                                end) facs
                          in
                            MathError.Decided (SOME branches, sqfAcc)
                          end
                    end

                fun decomposeBranches ([], acc) = MathError.Decided (List.rev acc)
                  | decomposeBranches (b :: bs, acc) =
                      case decompose b of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided comps => decomposeBranches (bs, List.revAppend (comps, acc))
              in
                case scanVars (0, []) of
                  MathError.Undetermined u => MathError.Undetermined u
                | MathError.Decided (SOME branches, _) => decomposeBranches (branches, [])
                | MathError.Decided (NONE, sqfInfo) =>
                    (* All coordinate minpolys are irreducible powers p_i(x_i)^e_i.
                       Form the radical candidate J = curId + <p_0, ..., p_{n-1}>. *)
                    let
                      val jBase = fromGens fctx (r, List.map #3 sqfInfo @ #gens curId)
                      val jDec =
                        case extraRadOpt of
                          SOME fRad => fRad jBase
                        | NONE => pthRootClosure bdg fctx jBase
                    in
                      case jDec of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided jRad =>
                          (case gbInGlobalOrder bdg fctx (jRad, GroebnerCtx.GrevLex) of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided gbJ =>
                               let
                                 val dimJ =
                                   case Fglm.quotientBasis gbJ of
                                     SOME ms => List.length ms
                                   | NONE => 0
                                 val maxCoordDeg =
                                   List.foldl (fn ((_, d, _), mx) => Int.max (d, mx)) 1 sqfInfo
                               in
                                 if dimJ = 0 then MathError.Decided []
                                 else if dimJ = maxCoordDeg then
                                   (* K[x]/J is isomorphic to K[x_i]/(p_i(x_i)), hence a FIELD! *)
                                   MathError.Decided [{
                                     primary = curId,
                                     associatedPrime = jRad
                                   }]
                                 else
                                   (* Check if small prime field Berlekamp splits J cleanly *)
                                   let
                                     val isSmallPrimeField =
                                       IntInf.> (pChar, zeroI)
                                       andalso IntInf.<= (pChar, IntInf.fromInt 257)
                                       andalso allCoeffsInPrimeField (fctx, pChar,
                                                 List.concat (List.map (fn g =>
                                                   List.map #1 (GroebnerCtx.toTerms g)) gbJ))
                                   in
                                     if isSmallPrimeField then
                                       case berlekampSplitZeroDim fctx (grevRing, gbJ, pChar) of
                                         NONE =>
                                           (* Berlekamp proved dim(ker(F - I)) = 1 => J is MAXIMAL! *)
                                           MathError.Decided [{
                                             primary = curId,
                                             associatedPrime = jRad
                                           }]
                                       | SOME splitter =>
                                           let
                                             val splitterMP = GroebnerCtx.toMPoly rCtx splitter
                                             val mpFull = minPolyModGb fctx (grevRing, gb, splitter, maxD)
                                             val (_, facs) = factorUni mpFull
                                           in
                                             if List.length facs <= 1 then
                                               MathError.Decided [{
                                                 primary = curId,
                                                 associatedPrime = jRad
                                               }]
                                             else
                                               let
                                                 val branches =
                                                   List.map (fn (q, e) =>
                                                     let
                                                       val qe = RingCtx.pow (PolyCtx.polyRingCtx rCtx) (q, IntInf.fromInt e)
                                                       val g = evalUniAtMPoly rCtx (sp, qe, splitterMP)
                                                     in
                                                       fromGens fctx (r, g :: #gens curId)
                                                     end) facs
                                               in
                                                 decomposeBranches (branches, [])
                                               end
                                           end
                                     else
                                       (* Deterministic generic separating linear form search *)
                                       let
                                         val activeVars =
                                           List.map #1 (List.filter (fn (_, d, _) => d > 1) sqfInfo)
                                         fun makeSeparatorForm (trial : int) : 'a MPoly.mpoly =
                                           let
                                             val kAct = List.length activeVars
                                           in
                                             if trial <= 20 orelse kAct < 2 then
                                               let
                                                 fun coeffFor (pos : int) : 'a =
                                                   if pos = 0 then #one rCtx
                                                   else
                                                     let
                                                       val raw = trial * (pos + 1) + pos
                                                       val signed = if trial mod 2 = 0 then raw else ~raw
                                                     in
                                                       #fromInt rCtx (IntInf.fromInt signed)
                                                     end
                                                 val terms =
                                                   List.foldl (fn ((pos, vIdx), acc) =>
                                                     let val c = coeffFor pos in
                                                       if #isZero rCtx c then acc
                                                       else (c, unitMono (n, vIdx)) :: acc
                                                     end) []
                                                     (List.tabulate (kAct, fn pos =>
                                                       (pos, List.nth (activeVars, pos))))
                                               in
                                                 MPoly.fromTerms rCtx (sp, terms)
                                               end
                                             else
                                               (* Nonlinear separator fallback for small non-prime finite fields *)
                                               let
                                                 val idxA = List.nth (activeVars, (trial - 21) mod kAct)
                                                 val idxB = List.nth (activeVars, ((trial - 21) div kAct + 1) mod kAct)
                                                 val xA = MPoly.var rCtx (sp, idxA)
                                                 val xB = MPoly.var rCtx (sp, idxB)
                                               in
                                                 MPoly.add rCtx (MPoly.mul rCtx (xA, xB), xA)
                                               end
                                           end
                                         val maxTrials = 48
                                         fun searchLinear (trial : int) =
                                           if trial > maxTrials then
                                             MathError.Decided [{
                                               primary = curId,
                                               associatedPrime = jRad
                                             }]
                                           else
                                             let
                                               val linMP = makeSeparatorForm trial
                                               val linGc = GroebnerCtx.fromMPoly rCtx (grevRing, linMP)
                                               val mpJ = minPolyModGb fctx (grevRing, gbJ, linGc, dimJ + 2)
                                               val (_, facsJ) = factorUni mpJ
                                             in
                                               case facsJ of
                                                 [(irred, _)] =>
                                                   if PolyCtx.degree irred = dimJ then
                                                     (* K[x]/J = K[lin]/(irred), unconditionally MAXIMAL! *)
                                                     MathError.Decided [{
                                                       primary = curId,
                                                       associatedPrime = jRad
                                                     }]
                                                   else
                                                     searchLinear (trial + 1)
                                               | _ :: _ :: _ =>
                                                   (* Splits! Compute minpoly of lin mod curId for exact primary powers *)
                                                   let
                                                     val mpI = minPolyModGb fctx (grevRing, gb, linGc, maxD)
                                                     val (_, facsI) = factorUni mpI
                                                     val branches =
                                                       List.map (fn (q, e) =>
                                                         let
                                                           val qe = RingCtx.pow (PolyCtx.polyRingCtx rCtx)
                                                                      (q, IntInf.fromInt e)
                                                           val g = evalUniAtMPoly rCtx (sp, qe, linMP)
                                                         in
                                                           fromGens fctx (r, g :: #gens curId)
                                                         end) facsI
                                                   in
                                                     decomposeBranches (branches, [])
                                                   end
                                               | [] => searchLinear (trial + 1)
                                             end
                                       in
                                         searchLinear 1
                                       end
                                   end
                               end)
                    end
              end
    in
      decompose id
    end

  (* ---- Extension/Contraction Helpers for Positive-Dimensional GTZ / Shimoyama-Yokoyama ---- *)

  (* Given block-GB of `I` in `K[V, U]` (`k = |V|` dependent vars first, `d = |U|` independent vars last),
     compute the LCM in `K[U]` of the leading V-coefficients of all basis polynomials. *)
  fun leadingUCoeffLcm (fctx : 'a RingCtx.field_ctx)
        (k : int, n : int, uSpec : MPoly.ring_spec, gbBlock : 'a GroebnerCtx.poly list)
        : 'a MPoly.mpoly =
    let
      val rCtx = #ring fctx
      val d = n - k
      val oneU = MPoly.const rCtx (uSpec, #one rCtx)
      fun leadUCoeff (g : 'a GroebnerCtx.poly) : 'a MPoly.mpoly =
        case GroebnerCtx.toTerms g of
          [] => oneU
        | (_, lm0) :: _ =>
            let
              val lmV = Vector.tabulate (k, fn i => Vector.sub (lm0, i))
              val uTerms =
                List.mapPartial (fn (c, m) =>
                  let
                    fun sameV i = i >= k orelse (Vector.sub (m, i) = Vector.sub (lmV, i) andalso sameV (i + 1))
                  in
                    if sameV 0 then
                      SOME (c, Vector.tabulate (d, fn j => Vector.sub (m, k + j)))
                    else NONE
                  end) (GroebnerCtx.toTerms g)
            in
              MPoly.fromTerms rCtx (uSpec, uTerms)
            end
    in
      List.foldl (fn (g, acc) =>
        let val cu = leadUCoeff g in
          if MPoly.totalDegree cu <= 0 then acc
          else
            let
              val gcdP = MPoly.gcdField fctx (acc, cu)
              val q = Option.valOf (MPoly.exactDivField fctx (cu, gcdP))
            in
              MPoly.mul rCtx (acc, q)
            end
        end) oneU gbBlock
    end

  (* Embed polynomial in `K[U]` back into `K[x_0, ..., x_{n-1}]` using `uVars` index map *)
  fun liftUPolyToOrig (rCtx : 'a RingCtx.ring_ctx)
        (origSpec : MPoly.ring_spec, uVars : int vector, pU : 'a MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val n = Vector.length (#vars origSpec)
      val terms =
        List.map (fn (c, mU) =>
          let
            val arr = Array.array (n, 0)
            val () = Vector.appi (fn (j, e) => Array.update (arr, Vector.sub (uVars, j), e)) mU
          in
            (c, Array.vector arr)
          end) (MPoly.toTerms pU)
    in
      MPoly.fromTerms rCtx (origSpec, terms)
    end

  (* Map a polynomial in `K[x_0..x_{n-1}]` to `K(U)[V]` *)
  fun mapOrigToKUV (fctx : 'a RingCtx.field_ctx)
        (vVars : int vector, uVars : int vector,
         vSpec : MPoly.ring_spec, uSpec : MPoly.ring_spec,
         kuFctx : 'a func_elt RingCtx.field_ctx,
         p : 'a MPoly.mpoly) : 'a func_elt MPoly.mpoly =
    let
      val rCtx = #ring fctx
      val kuR = #ring kuFctx
      val k = Vector.length vVars
      val d = Vector.length uVars
      val oneU = MPoly.const rCtx (uSpec, #one rCtx)
      (* Group terms by V-monomial *)
      val grouped =
        List.foldl (fn ((c, m), mp) =>
          let
            val mV = Vector.tabulate (k, fn i => Vector.sub (m, Vector.sub (vVars, i)))
            val mU = Vector.tabulate (d, fn j => Vector.sub (m, Vector.sub (uVars, j)))
            val cur = case MonoMap.find (mp, mV) of SOME xs => xs | NONE => []
          in
            MonoMap.insert (mp, mV, (c, mU) :: cur)
          end) MonoMap.empty (MPoly.toTerms p)
      val vTerms =
        MonoMap.foldli (fn (mV, uTerms, acc) =>
          let val cp = MPoly.fromTerms rCtx (uSpec, uTerms) in
            if MPoly.isZero cp then acc
            else ({num = cp, den = oneU}, mV) :: acc
          end) [] grouped
    in
      MPoly.fromTerms kuR (vSpec, vTerms)
    end

  (* Clear `K[U]` denominators of a polynomial in `K(U)[V]` to get a polynomial in `K[x_0..x_{n-1}]` *)
  fun clearDenomsKUVToOrig (fctx : 'a RingCtx.field_ctx)
        (origSpec : MPoly.ring_spec, vVars : int vector, uVars : int vector,
         uSpec : MPoly.ring_spec, p : 'a func_elt MPoly.mpoly) : 'a MPoly.mpoly =
    let
      val rCtx = #ring fctx
      val n = Vector.length (#vars origSpec)
      val oneU = MPoly.const rCtx (uSpec, #one rCtx)
      val terms = MPoly.toTerms p
      val denLcm =
        List.foldl (fn (({den, ...}, _), acc) =>
          let
            val g = MPoly.gcdField fctx (acc, den)
            val q = Option.valOf (MPoly.exactDivField fctx (den, g))
          in
            MPoly.mul rCtx (acc, q)
          end) oneU terms
      val origTerms =
        List.concat (List.map (fn ({num, den}, mV) =>
          let
            val q = Option.valOf (MPoly.exactDivField fctx (denLcm, den))
            val prodU = MPoly.mul rCtx (num, q)
          in
            List.map (fn (c, mU) =>
              let
                val arr = Array.array (n, 0)
                val () = Vector.appi (fn (i, e) => Array.update (arr, Vector.sub (vVars, i), e)) mV
                val () = Vector.appi (fn (j, e) => Array.update (arr, Vector.sub (uVars, j), e)) mU
              in
                (c, Array.vector arr)
              end) (MPoly.toTerms prodU)
          end) terms)
    in
      MPoly.fromTerms rCtx (origSpec, origTerms)
    end

  (* Contract an ideal `J_e subseteq K(U)[V]` to `J_e cap K[x_0..x_{n-1}]` via denominator clearing + saturation *)
  fun contractFromKUV (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (origRing : GroebnerCtx.ring, vVars : int vector, uVars : int vector,
         uSpec : MPoly.ring_spec, kuFctx : 'a func_elt RingCtx.field_ctx,
         idKU : 'a func_elt ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val origSpec = #spec origRing
      val origVars = #vars origSpec
      val n = Vector.length origVars
      val k = Vector.length vVars
      val perm = Vector.tabulate (n, fn i =>
        if i < k then Vector.sub (vVars, i) else Vector.sub (uVars, i - k))
      val permSpec : MPoly.ring_spec =
        {vars = Vector.tabulate (n, fn i => Vector.sub (origVars, Vector.sub (perm, i)))}
      val permRing : GroebnerCtx.ring = {
        spec = permSpec,
        order = GroebnerCtx.Block (k, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
      }
      val kuGb =
        case groebnerBasis bdg kuFctx idKU of
          MathError.Decided (_, gb) => List.map (GroebnerCtx.toMPoly (#ring kuFctx)) gb
        | MathError.Undetermined _ => #gens idKU
      val clearedOrig =
        List.map (fn g => clearDenomsKUVToOrig fctx (origSpec, vVars, uVars, uSpec, g)) kuGb
      val clearedPerm = List.map (fn g => permuteMPoly rCtx (permSpec, perm, g)) clearedOrig
    in
      case computeGbInRing bdg fctx (permRing, clearedPerm) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided gbPerm =>
          let
            val hU = leadingUCoeffLcm fctx (k, n, uSpec, gbPerm)
            val clearedIdeal = fromGens fctx (origRing, clearedOrig)
          in
            if MPoly.totalDegree hU <= 0 then
              MathError.Decided clearedIdeal
            else
              let
                val hOrig = liftUPolyToOrig rCtx (origSpec, uVars, hU)
              in
                saturateByPolyOnly bdg fctx (clearedIdeal, hOrig)
              end
          end
    end

  (* ---- Full Radical (Zero-Dim + Positive-Dim, Char 0 & Char p) ---- *)

  fun radical (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal)
        : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.radical", bdg)
      val r = #ring id
      val sp = #spec r
      val vars = #vars sp
      val n = Vector.length vars
      val rCtx = #ring fctx

      fun radRec (curId0 : 'a ideal)
            : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
        case pthRootClosure bdg fctx curId0 of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided curId =>
            (case groebnerBasis bdg fctx curId of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided (curIdGb, gb) =>
                 if List.null gb then MathError.Decided curIdGb
                 else if isUnitGb gb then MathError.Decided curIdGb
                 else if List.length gb = 1 then
                   (* Principal ideal fast path: UFD factorization *)
                   let
                     val f = GroebnerCtx.toMPoly rCtx (List.hd gb)
                     val (_, facs) = factorMPolySafe fctx factorUni f
                     val prod =
                       List.foldl (fn ((g, _), acc) => MPoly.mul rCtx (acc, g))
                         (MPoly.const rCtx (sp, #one rCtx)) facs
                   in
                     MathError.Decided (fromGens fctx (r, [prod]))
                   end
                 else
                   case independentSets bdg fctx curIdGb of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided [] => MathError.Decided curIdGb
                   | MathError.Decided (uList :: _) =>
                       let val d = List.length uList in
                         if d = 0 then
                           radicalZeroDim bdg fctx factorUni true curIdGb
                         else if d = n then
                           MathError.Decided (fromGroebnerBasis (r, []))
                         else
                           let
                             val uVars = Vector.fromList uList
                             val vList =
                               List.filter (fn i => not (List.exists (fn u => u = i) uList))
                                 (List.tabulate (n, fn i => i))
                             val vVars = Vector.fromList vList
                             val k = Vector.length vVars
                             val perm = Vector.fromList (vList @ uList)
                             val permSpec : MPoly.ring_spec = {
                               vars = Vector.tabulate (n, fn i => Vector.sub (vars, Vector.sub (perm, i)))
                             }
                             val permRing : GroebnerCtx.ring = {
                               spec = permSpec,
                               order = GroebnerCtx.Block (k, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
                             }
                             val permGens =
                               List.map (fn g => permuteMPoly rCtx (permSpec, perm, g)) (#gens curIdGb)
                             val uSpec : MPoly.ring_spec = {
                               vars = Vector.tabulate (d, fn j => Vector.sub (vars, Vector.sub (uVars, j)))
                             }
                             val vSpec : MPoly.ring_spec = {
                               vars = Vector.tabulate (k, fn i => Vector.sub (vars, Vector.sub (vVars, i)))
                             }
                           in
                             case computeGbInRing bdg fctx (permRing, permGens) of
                               MathError.Undetermined u => MathError.Undetermined u
                             | MathError.Decided gbPerm =>
                                 let
                                   val hU = leadingUCoeffLcm fctx (k, n, uSpec, gbPerm)
                                   val hOrig = liftUPolyToOrig rCtx (sp, uVars, hU)
                                   val kuFctx = mkFuncFieldCtx (fctx, uSpec)
                                   val kuFactorUni = mkFuncFieldFactorUni (fctx, factorUni, uSpec, kuFctx)
                                   val kuRing : GroebnerCtx.ring = {spec = vSpec, order = GroebnerCtx.GrevLex}
                                   val kuGens =
                                     List.map (fn g =>
                                       mapOrigToKUV fctx (vVars, uVars, vSpec, uSpec, kuFctx, g))
                                       (#gens curIdGb)
                                   val kuId = fromGens kuFctx (kuRing, kuGens)
                                 in
                                   case radicalZeroDim bdg kuFctx kuFactorUni false kuId of
                                     MathError.Undetermined {reason, ...} =>
                                       MathError.Undetermined {reason = reason, partial = gb}
                                   | MathError.Decided radKU =>
                                       (case contractFromKUV bdg fctx (r, vVars, uVars, uSpec, kuFctx, radKU) of
                                          MathError.Undetermined u => MathError.Undetermined u
                                        | MathError.Decided radEC0 =>
                                            (case pthRootClosure bdg fctx radEC0 of
                                               MathError.Undetermined u => MathError.Undetermined u
                                             | MathError.Decided radEC =>
                                                 if MPoly.totalDegree hU <= 0 then
                                                   MathError.Decided radEC
                                                 else
                                                   let
                                                     val (_, sExp) =
                                                       case saturation bdg fctx (curIdGb, fromGens fctx (r, [hOrig])) of
                                                         MathError.Decided res => res
                                                       | MathError.Undetermined _ => (curIdGb, 1)
                                                   in
                                                     if sExp = 0 then MathError.Decided radEC
                                                     else
                                                       (* sqrt(I) = sqrt(I : h^oo) cap sqrt(I + <h>) *)
                                                       let val branch2 = fromGens fctx (r, hOrig :: #gens curIdGb) in
                                                         case radRec branch2 of
                                                           MathError.Undetermined u => MathError.Undetermined u
                                                         | MathError.Decided rad2 =>
                                                             intersect bdg fctx (radEC, rad2)
                                                       end
                                                   end))
                                 end
                           end
                       end)
    in
      radRec id
    end

  (* ---- Full Primary Decomposition (GTZ dim 0 + Shimoyama-Yokoyama / GTZ dim > 0) ---- *)

  fun mergeAndPrunePrimary (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, raw : 'a primary_component list)
        : ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      (* 1. Drop unit primary components and merge components with equal associated primes *)
      fun insertComp (c : 'a primary_component, acc : 'a primary_component list)
            : ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision =
        if isUnit bdg fctx (#primary c) then MathError.Decided acc
        else
          let
            fun scan ([], seenRev) = MathError.Decided (List.rev (c :: seenRev))
              | scan (cur :: rest, seenRev) =
                  if equal bdg fctx (#associatedPrime c, #associatedPrime cur) then
                    (case intersect bdg fctx (#primary c, #primary cur) of
                       MathError.Undetermined u => MathError.Undetermined u
                     | MathError.Decided mergedQ =>
                         let val merged = {primary = mergedQ, associatedPrime = #associatedPrime cur} in
                           MathError.Decided (List.revAppend (seenRev, merged :: rest))
                         end)
                  else scan (rest, cur :: seenRev)
          in
            scan (acc, [])
          end
      fun mergeAll ([], acc) = MathError.Decided acc
        | mergeAll (c :: cs, acc) =
            case insertComp (c, acc) of
              MathError.Undetermined u => MathError.Undetermined u
            | MathError.Decided acc' => mergeAll (cs, acc')
    in
      case mergeAll (raw, []) of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided merged =>
          (* 2. Drop redundant components: Q_i redundant if cap_{j <> i} Q_j subseteq Q_i *)
          let
            fun prune ([], keptRev) = MathError.Decided (List.rev keptRev)
              | prune ((c : 'a primary_component) :: rest, keptRev) =
                  let val others = List.revAppend (keptRev, rest) in
                    if List.null others then MathError.Decided [c]
                    else
                      case intersectMany bdg fctx (r, List.map #primary others) of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided capOthers =>
                          if isSubset bdg fctx (capOthers, #primary c) then
                            prune (rest, keptRev)
                          else
                            prune (rest, c :: keptRev)
                  end
          in
            prune (merged, [])
          end
    end

  fun primaryDecomposition (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal)
        : ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.primaryDecomposition", bdg)
      val r = #ring id
      val sp = #spec r
      val vars = #vars sp
      val n = Vector.length vars
      val rCtx = #ring fctx
      val pChar = #characteristic rCtx

      fun pdRec (curId : 'a ideal)
            : ('a primary_component list, 'a GroebnerCtx.poly list) MathError.decision =
        case groebnerBasis bdg fctx curId of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (curIdGb, gb) =>
            if isUnitGb gb then MathError.Decided []
            else if List.null gb then
              MathError.Decided [{
                primary = fromGroebnerBasis (r, []),
                associatedPrime = fromGroebnerBasis (r, [])
              }]
            else if List.length gb = 1 then
              (* Principal ideal UFD fast path *)
              let
                val f = GroebnerCtx.toMPoly rCtx (List.hd gb)
                val (_, facs) = factorMPolySafe fctx factorUni f
                val comps =
                  List.map (fn (g, e) => {
                    primary = fromGens fctx (r, [MPoly.pow rCtx (g, e)]),
                    associatedPrime = fromGens fctx (r, [g])
                  }) facs
              in
                MathError.Decided comps
              end
            else
              case independentSets bdg fctx curIdGb of
                MathError.Undetermined u => MathError.Undetermined u
              | MathError.Decided [] => MathError.Decided []
              | MathError.Decided (uList :: _) =>
                  let val d = List.length uList in
                    if d = 0 then
                      primaryDecompZeroDim bdg fctx factorUni NONE curIdGb
                    else if d = n then
                      MathError.Decided [{
                        primary = fromGroebnerBasis (r, []),
                        associatedPrime = fromGroebnerBasis (r, [])
                      }]
                    else
                      let
                        val uVars = Vector.fromList uList
                        val vList =
                          List.filter (fn i => not (List.exists (fn u => u = i) uList))
                            (List.tabulate (n, fn i => i))
                        val vVars = Vector.fromList vList
                        val k = Vector.length vVars
                        val perm = Vector.fromList (vList @ uList)
                        val permSpec : MPoly.ring_spec = {
                          vars = Vector.tabulate (n, fn i => Vector.sub (vars, Vector.sub (perm, i)))
                        }
                        val permRing : GroebnerCtx.ring = {
                          spec = permSpec,
                          order = GroebnerCtx.Block (k, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
                        }
                        val permGens =
                          List.map (fn g => permuteMPoly rCtx (permSpec, perm, g)) (#gens curIdGb)
                        val uSpec : MPoly.ring_spec = {
                          vars = Vector.tabulate (d, fn j => Vector.sub (vars, Vector.sub (uVars, j)))
                        }
                        val vSpec : MPoly.ring_spec = {
                          vars = Vector.tabulate (k, fn i => Vector.sub (vars, Vector.sub (vVars, i)))
                        }
                      in
                        case computeGbInRing bdg fctx (permRing, permGens) of
                          MathError.Undetermined u => MathError.Undetermined u
                        | MathError.Decided gbPerm =>
                            let
                              val hU = leadingUCoeffLcm fctx (k, n, uSpec, gbPerm)
                              val hOrig = liftUPolyToOrig rCtx (sp, uVars, hU)
                              val kuFctx = mkFuncFieldCtx (fctx, uSpec)
                              val kuFactorUni = mkFuncFieldFactorUni (fctx, factorUni, uSpec, kuFctx)
                              val kuRing : GroebnerCtx.ring = {spec = vSpec, order = GroebnerCtx.GrevLex}
                              val kuGens =
                                List.map (fn g =>
                                  mapOrigToKUV fctx (vVars, uVars, vSpec, uSpec, kuFctx, g))
                                  (#gens curIdGb)
                              val kuId = fromGens kuFctx (kuRing, kuGens)
                              (* In small prime char p, pull K(U)[V] radical closure back through K[V,U]^[1/p] *)
                              val extraRadKU =
                                if IntInf.> (pChar, zeroI) andalso IntInf.<= (pChar, IntInf.fromInt 13) then
                                  SOME (fn jKU =>
                                    case contractFromKUV bdg fctx (r, vVars, uVars, uSpec, kuFctx, jKU) of
                                      MathError.Undetermined {reason, ...} =>
                                        MathError.Undetermined {reason = reason, partial = []}
                                    | MathError.Decided jOrig =>
                                        (case pthRootClosure bdg fctx jOrig of
                                           MathError.Undetermined {reason, ...} =>
                                             MathError.Undetermined {reason = reason, partial = []}
                                         | MathError.Decided jRootOrig =>
                                             let
                                               val jRootKU =
                                                 fromGens kuFctx (kuRing,
                                                   List.map (fn g =>
                                                     mapOrigToKUV fctx (vVars, uVars, vSpec, uSpec, kuFctx, g))
                                                     (#gens jRootOrig))
                                             in
                                               MathError.Decided jRootKU
                                             end))
                                else NONE
                            in
                              case primaryDecompZeroDim bdg kuFctx kuFactorUni extraRadKU kuId of
                                MathError.Undetermined {reason, ...} =>
                                  MathError.Undetermined {reason = reason, partial = gb}
                              | MathError.Decided compsKU =>
                                  let
                                    fun contractAll ([], acc) = MathError.Decided (List.rev acc)
                                      | contractAll ({primary, associatedPrime} :: rest, acc) =
                                          (case contractFromKUV bdg fctx (r, vVars, uVars, uSpec, kuFctx, primary) of
                                             MathError.Undetermined u => MathError.Undetermined u
                                           | MathError.Decided qOrig =>
                                               (case contractFromKUV bdg fctx (r, vVars, uVars, uSpec, kuFctx, associatedPrime) of
                                                  MathError.Undetermined u => MathError.Undetermined u
                                                | MathError.Decided pOrig =>
                                                    contractAll (rest,
                                                      {primary = qOrig, associatedPrime = pOrig} :: acc)))
                                  in
                                    case contractAll (compsKU, []) of
                                      MathError.Undetermined u => MathError.Undetermined u
                                    | MathError.Decided compsEC =>
                                        if MPoly.totalDegree hU <= 0 then
                                          MathError.Decided compsEC
                                        else
                                          (case saturation bdg fctx (curIdGb, fromGens fctx (r, [hOrig])) of
                                             MathError.Undetermined u => MathError.Undetermined u
                                           | MathError.Decided (_, sExp) =>
                                               if sExp = 0 then MathError.Decided compsEC
                                               else
                                                 let
                                                   val hs = MPoly.pow rCtx (hOrig, sExp)
                                                   val branch2 = fromGens fctx (r, hs :: #gens curIdGb)
                                                 in
                                                   case pdRec branch2 of
                                                     MathError.Undetermined u => MathError.Undetermined u
                                                   | MathError.Decided comps2 =>
                                                       mergeAndPrunePrimary bdg fctx (r, compsEC @ comps2)
                                                 end)
                                  end
                            end
                      end
                  end
    in
      case pdRec id of
        MathError.Undetermined u => MathError.Undetermined u
      | MathError.Decided comps => mergeAndPrunePrimary bdg fctx (r, comps)
    end

  fun associatedPrimes (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal)
        : ('a ideal list, 'a GroebnerCtx.poly list) MathError.decision =
    case primaryDecomposition bdg fctx factorUni id of
      MathError.Undetermined u => MathError.Undetermined u
    | MathError.Decided comps => MathError.Decided (List.map #associatedPrime comps)

  fun isRadical (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal) : bool =
    if isZero bdg fctx id orelse isUnit bdg fctx id then true
    else
      let
        val rad = requireDecided ("PolyIdeal.isRadical", radical bdg fctx factorUni id)
      in
        equal bdg fctx (id, rad)
      end

  fun isPrime (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal) : bool =
    if isUnit bdg fctx id then false
    else if isZero bdg fctx id then true
    else
      let
        val comps = requireDecided ("PolyIdeal.isPrime", primaryDecomposition bdg fctx factorUni id)
      in
        case comps of
          [{primary, associatedPrime}] => equal bdg fctx (primary, associatedPrime)
        | _ => false
      end

  fun isPrimary (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal) : bool =
    if isUnit bdg fctx id then false
    else if isZero bdg fctx id then true
    else
      let
        val comps = requireDecided ("PolyIdeal.isPrimary", primaryDecomposition bdg fctx factorUni id)
      in
        List.length comps = 1
      end

  (* ---- Lazard Zero-Dimensional Triangular Decomposition ---- *)

  fun lexGbZeroDim (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : ('a GroebnerCtx.poly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val sp = #spec r
      val lexRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.Lex}
    in
      case #gbOpt id of
        SOME gb =>
          if equalOrder (#order r, GroebnerCtx.Lex) then MathError.Decided gb
          else if GroebnerCtx.isGlobalOrder (Vector.length (#vars sp), #order r)
                  andalso not (List.null gb) andalso not (isUnitGb gb)
          then
            (case Fglm.convertToLex bdg fctx gb of
               MathError.Decided res => MathError.Decided (#basis res)
             | MathError.Undetermined _ => computeGbInRing bdg fctx (lexRing, #gens id))
          else computeGbInRing bdg fctx (lexRing, #gens id)
      | NONE =>
          (case computeGbInRing bdg fctx ({spec = sp, order = GroebnerCtx.GrevLex}, #gens id) of
             MathError.Undetermined u => MathError.Undetermined u
           | MathError.Decided gbGrev =>
               if List.null gbGrev orelse isUnitGb gbGrev then MathError.Decided gbGrev
               else if Fglm.isZeroDimensional gbGrev then
                 (case Fglm.convertToLex bdg fctx gbGrev of
                    MathError.Decided res => MathError.Decided (#basis res)
                  | MathError.Undetermined _ => computeGbInRing bdg fctx (lexRing, #gens id))
               else
                 MathError.raiseError (MathError.Domain, "PolyIdeal.triangularDecomposition",
                   "ideal must be zero-dimensional"))
    end

  fun mainVarOfMono (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go i = if i >= n then ~1 else if Vector.sub (m, i) > 0 then i else go (i + 1)
    in
      go 0
    end

  fun initialInVar (rCtx : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly, v : int) : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec p
      val n = Vector.length (#vars sp)
      val d = MPoly.degreeIn (p, v)
      val terms =
        List.mapPartial (fn (c, m) =>
          if Vector.sub (m, v) = d then
            SOME (c, Vector.tabulate (n, fn i => if i = v then 0 else Vector.sub (m, i)))
          else NONE) (MPoly.toTerms p)
    in
      MPoly.fromTerms rCtx (sp, terms)
    end

  (* Factor-free Lazard Lex-GB splitting producing regular monic zero-dimensional triangular sets *)
  fun lazardTriangularCore (bdg : budget) (fctx : 'a RingCtx.field_ctx) (id : 'a ideal)
        : ('a triangular_set list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val sp = #spec r
      val n = Vector.length (#vars sp)
      val rCtx = #ring fctx
      val oneMP = MPoly.const rCtx (sp, #one rCtx)

      fun splitRec (curId : 'a ideal)
            : ('a triangular_set list, 'a GroebnerCtx.poly list) MathError.decision =
        case lexGbZeroDim bdg fctx curId of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided gbLex =>
            if isUnitGb gbLex then MathError.Decided []
            else if n = 0 then MathError.Decided [{polys = [], initials = []}]
            else
              let
                val groups : 'a GroebnerCtx.poly list array = Array.array (n, [])
                val () =
                  List.app (fn g =>
                    case GroebnerCtx.leadMono g of
                      NONE => ()
                    | SOME lm =>
                        let val mv = mainVarOfMono lm in
                          if mv >= 0 then Array.update (groups, mv, g :: Array.sub (groups, mv))
                          else ()
                        end) gbLex
                (* Find largest variable index k (lowest in Lex) with |G_k| > 1 *)
                fun findSplitVar k =
                  if k < 0 then NONE
                  else if List.length (Array.sub (groups, k)) > 1 then SOME k
                  else findSplitVar (k - 1)
              in
                case findSplitVar (n - 1) of
                  NONE =>
                    (* Exactly 1 monic polynomial per variable: already a monic triangular set! *)
                    let
                      val polys =
                        List.tabulate (n, fn i =>
                          GroebnerCtx.toMPoly rCtx (List.hd (Array.sub (groups, i))))
                      val inits = List.tabulate (n, fn _ => oneMP)
                    in
                      MathError.Decided [{polys = polys, initials = inits}]
                    end
                | SOME k =>
                    let
                      val gk = Array.sub (groups, k)
                      (* Pick element of minimal positive degree in x_k (guaranteed to have non-constant initial) *)
                      val gkMP = List.map (GroebnerCtx.toMPoly rCtx) gk
                      val sortedGk =
                        mergeSortBy (fn (a, b) => Int.compare (MPoly.degreeIn (a, k), MPoly.degreeIn (b, k))) gkMP
                      val f = List.hd sortedGk
                      val c = initialInVar rCtx (f, k)
                      val cIdeal = fromGens fctx (r, [c])
                    in
                      case saturation bdg fctx (curId, cIdeal) of
                        MathError.Undetermined u => MathError.Undetermined u
                      | MathError.Decided (satId, sExp) =>
                          let
                            val sPos = Int.max (1, sExp)
                            val cs = MPoly.pow rCtx (c, sPos)
                            val addId = fromGens fctx (r, cs :: #gens curId)
                          in
                            case splitRec satId of
                              MathError.Undetermined u => MathError.Undetermined u
                            | MathError.Decided ts1 =>
                                (case splitRec addId of
                                   MathError.Undetermined u => MathError.Undetermined u
                                 | MathError.Decided ts2 => MathError.Decided (ts1 @ ts2))
                          end
                    end
              end
    in
      if not (isZeroDimensional bdg fctx id) then
        MathError.raiseError (MathError.Domain, "PolyIdeal.triangularDecomposition",
          "ideal must be zero-dimensional")
      else
        splitRec id
    end

  fun triangularDecomposition (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal)
        : ('a triangular_set list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.triangularDecomposition", bdg)
      val _ = factorUni
    in
      lazardTriangularCore bdg fctx id
    end

  (* ---- Zero-Dimensional Varieties over Base Field K and AlgClosure ---- *)

  fun evalMPolyPartialToUni (rCtx : 'a RingCtx.ring_ctx)
        (p : 'a MPoly.mpoly, varIdx : int, assigned : 'a option array) : 'a PolyCtx.poly =
    let
      val d = MPoly.degreeIn (p, varIdx)
    in
      if d < 0 then Vector.fromList []
      else
        let
          val arr = Array.array (d + 1, #zero rCtx)
          val () =
            List.app (fn (c, m) =>
              let
                val n = Vector.length m
                val eVar = Vector.sub (m, varIdx)
                fun evalOther (i, prod) =
                  if i >= n then prod
                  else if i = varIdx then evalOther (i + 1, prod)
                  else
                    let val ei = Vector.sub (m, i) in
                      if ei = 0 then evalOther (i + 1, prod)
                      else
                        case Array.sub (assigned, i) of
                          SOME v => evalOther (i + 1, #mul rCtx (prod, RingCtx.pow rCtx (v, IntInf.fromInt ei)))
                        | NONE =>
                            MathError.raiseError (MathError.Domain, "PolyIdeal.variety",
                              "triangular polynomial depends on unassigned higher variable")
                    end
                val contrib = evalOther (0, c)
              in
                Array.update (arr, eVar, #add rCtx (Array.sub (arr, eVar), contrib))
              end) (MPoly.toTerms p)
        in
          PolyCtx.normalize rCtx (Array.vector arr)
        end
    end

  fun variety (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal)
        : ('a vector list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.variety", bdg)
      val rCtx = #ring fctx
      val n = Vector.length (#vars (#spec (#ring id)))
    in
      if not (isZeroDimensional bdg fctx id) then
        MathError.raiseError (MathError.Domain, "PolyIdeal.variety", "ideal must be zero-dimensional")
      else if isUnit bdg fctx id then
        MathError.Decided []
      else if n = 0 then
        MathError.Decided [Vector.fromList []]
      else
        case radicalZeroDim bdg fctx factorUni true id of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided radId =>
            (case lazardTriangularCore bdg fctx radId of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided tsets =>
                 let
                   fun solveTSet (tset : 'a triangular_set) : 'a vector list =
                     let
                       val pVec = Vector.fromList (#polys tset)
                       fun backSub (idx : int, assigned : 'a option array, acc : 'a vector list) =
                         if idx < 0 then
                           Vector.tabulate (n, fn i => Option.valOf (Array.sub (assigned, i))) :: acc
                         else
                           let
                             val gi = Vector.sub (pVec, idx)
                             val uni = evalMPolyPartialToUni rCtx (gi, idx, assigned)
                             val (_, facs) = factorUni uni
                             val roots =
                               List.mapPartial (fn (fac, _) =>
                                 if PolyCtx.degree fac = 1 then
                                   let
                                     val c0 = Vector.sub (fac, 0)
                                     val c1 = Vector.sub (fac, 1)
                                   in
                                     SOME (#divF fctx (#neg rCtx c0, c1))
                                   end
                                 else NONE) facs
                           in
                             List.foldl (fn (rt, a) =>
                               let
                                 val nextArr = Array.tabulate (n, fn i =>
                                   if i = idx then SOME rt else Array.sub (assigned, i))
                               in
                                 backSub (idx - 1, nextArr, a)
                               end) acc roots
                           end
                     in
                       backSub (n - 1, Array.array (n, NONE), [])
                     end
                   val rawPts = List.concat (List.map solveTSet tsets)
                   fun eqPt (a : 'a vector, b : 'a vector) =
                     let
                       fun go i = i >= n orelse (#equal rCtx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
                     in
                       go 0
                     end
                   fun dedup ([], acc) = List.rev acc
                     | dedup (pt :: rest, acc) =
                         if List.exists (fn q => eqPt (pt, q)) acc then dedup (rest, acc)
                         else dedup (rest, pt :: acc)
                 in
                   MathError.Decided (dedup (rawPts, []))
                 end)
    end

  fun varietyAlgClosure (bdg : budget) (ac0 : 'k AlgClosure.closure, id : 'k ideal)
        : ('k AlgClosure.closure * 'k AlgClosure.elt vector list, 'k GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.varietyAlgClosure", bdg)
      val fctx = AlgClosure.baseField ac0
      val n = Vector.length (#vars (#spec (#ring id)))
    in
      if not (isZeroDimensional bdg fctx id) then
        MathError.raiseError (MathError.Domain, "PolyIdeal.varietyAlgClosure",
          "ideal must be zero-dimensional")
      else if isUnit bdg fctx id then
        MathError.Decided (ac0, [])
      else if n = 0 then
        MathError.Decided (ac0, [Vector.fromList []])
      else
        case lazardTriangularCore bdg fctx id of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided tsets =>
            let
              fun powAc (ac : 'k AlgClosure.closure, b : 'k AlgClosure.elt, e : int) : 'k AlgClosure.elt =
                let
                  fun go (base, k, acc) =
                    if k = 0 then acc
                    else
                      let val acc' = if k mod 2 = 1 then AlgClosure.mul (ac, acc, base) else acc in
                        if k = 1 then acc' else go (AlgClosure.mul (ac, base, base), k div 2, acc')
                      end
                in
                  go (b, e, AlgClosure.one ac)
                end

              fun evalPartialAc (ac : 'k AlgClosure.closure, p : 'k MPoly.mpoly,
                                 varIdx : int, assigned : 'k AlgClosure.elt option array)
                    : 'k AlgClosure.elt vector =
                let
                  val d = MPoly.degreeIn (p, varIdx)
                in
                  if d < 0 then Vector.fromList []
                  else
                    let
                      val arr = Array.array (d + 1, AlgClosure.zero ac)
                      val () =
                        List.app (fn (c, m) =>
                          let
                            val eVar = Vector.sub (m, varIdx)
                            fun evalOther (i, prod) =
                              if i >= n then prod
                              else if i = varIdx then evalOther (i + 1, prod)
                              else
                                let val ei = Vector.sub (m, i) in
                                  if ei = 0 then evalOther (i + 1, prod)
                                  else
                                    let val v = Option.valOf (Array.sub (assigned, i)) in
                                      evalOther (i + 1, AlgClosure.mul (ac, prod, powAc (ac, v, ei)))
                                    end
                                end
                            val contrib = evalOther (0, AlgClosure.fromBase (ac, c))
                          in
                            Array.update (arr, eVar, AlgClosure.add (ac, Array.sub (arr, eVar), contrib))
                          end) (MPoly.toTerms p)
                    in
                      Array.vector arr
                    end
                end

              fun solveTSet (tset : 'k triangular_set, acStart : 'k AlgClosure.closure)
                    : 'k AlgClosure.closure * 'k AlgClosure.elt vector list =
                let
                  val pVec = Vector.fromList (#polys tset)
                  fun backSub (idx : int, assigned : 'k AlgClosure.elt option array,
                               acCur : 'k AlgClosure.closure, acc : 'k AlgClosure.elt vector list) =
                    if idx < 0 then
                      (acCur, Vector.tabulate (n, fn i => Option.valOf (Array.sub (assigned, i))) :: acc)
                    else
                      let
                        val gi = Vector.sub (pVec, idx)
                        val uniAc = evalPartialAc (acCur, gi, idx, assigned)
                        val (ac1, rootMults) = AlgClosure.roots (acCur, uniAc)
                      in
                        List.foldl (fn ((rt, _), (acLoop, aLoop)) =>
                          let
                            val nextArr = Array.tabulate (n, fn i =>
                              if i = idx then SOME rt else Array.sub (assigned, i))
                          in
                            backSub (idx - 1, nextArr, acLoop, aLoop)
                          end) (ac1, acc) rootMults
                      end
                in
                  backSub (n - 1, Array.array (n, NONE), acStart, [])
                end

              val (acAll, rawPts) =
                List.foldl (fn (ts, (acC, acc)) =>
                  let val (acN, pts) = solveTSet (ts, acC) in (acN, List.revAppend (pts, acc)) end)
                  (ac0, []) tsets

              fun equalPtAc (ac : 'k AlgClosure.closure, a : 'k AlgClosure.elt vector, b : 'k AlgClosure.elt vector)
                    : 'k AlgClosure.closure * bool =
                let
                  fun go (i, acC) =
                    if i >= n then (acC, true)
                    else
                      let val (acN, eq) = AlgClosure.equal (acC, Vector.sub (a, i), Vector.sub (b, i)) in
                        if eq then go (i + 1, acN) else (acN, false)
                      end
                in
                  go (0, ac)
                end

              fun dedupAc ([], acC, acc) = (acC, List.rev acc)
                | dedupAc (pt :: rest, acC, acc) =
                    let
                      fun existsIn ([], ac1) = (ac1, false)
                        | existsIn (q :: qs, ac1) =
                            let val (ac2, eq) = equalPtAc (ac1, pt, q) in
                              if eq then (ac2, true) else existsIn (qs, ac2)
                            end
                      val (acN, dup) = existsIn (acc, acC)
                    in
                      if dup then dedupAc (rest, acN, acc)
                      else dedupAc (rest, acN, pt :: acc)
                    end

              val (acFinal, uniqPts) = dedupAc (rawPts, acAll, [])
            in
              MathError.Decided (acFinal, uniqPts)
            end
    end

  (* ---- de Jong's Normalization Algorithm for Affine Domains K[x]/I ---- *)

  fun matrixDetMPoly (rCtx : 'a RingCtx.ring_ctx, sp : MPoly.ring_spec,
                      mat : 'a MPoly.mpoly vector vector) : 'a MPoly.mpoly =
    let
      val k = Vector.length mat
    in
      if k = 0 then MPoly.const rCtx (sp, #one rCtx)
      else if k = 1 then Vector.sub (Vector.sub (mat, 0), 0)
      else if k = 2 then
        let
          val a = Vector.sub (Vector.sub (mat, 0), 0)
          val b = Vector.sub (Vector.sub (mat, 0), 1)
          val c = Vector.sub (Vector.sub (mat, 1), 0)
          val d = Vector.sub (Vector.sub (mat, 1), 1)
        in
          MPoly.sub rCtx (MPoly.mul rCtx (a, d), MPoly.mul rCtx (b, c))
        end
      else
        (* Cofactor expansion along row 0 *)
        let
          fun loop (col, acc) =
            if col >= k then acc
            else
              let val entry = Vector.sub (Vector.sub (mat, 0), col) in
                if MPoly.isZero entry then loop (col + 1, acc)
                else
                  let
                    val subMat =
                      Vector.tabulate (k - 1, fn r =>
                        Vector.tabulate (k - 1, fn c =>
                          Vector.sub (Vector.sub (mat, r + 1), if c < col then c else c + 1)))
                    val minor = matrixDetMPoly (rCtx, sp, subMat)
                    val prod = MPoly.mul rCtx (entry, minor)
                    val acc' = if col mod 2 = 0 then MPoly.add rCtx (acc, prod)
                               else MPoly.sub rCtx (acc, prod)
                  in
                    loop (col + 1, acc')
                  end
              end
        in
          loop (0, MPoly.zero sp)
        end
    end

  fun chooseKIndices (n : int, k : int) : int list list =
    if k = 0 then [[]]
    else if k > n then []
    else
      let
        fun go (start, left) =
          if left = 0 then [[]]
          else if start > n - left then []
          else
            let
              val withS = List.map (fn rest => start :: rest) (go (start + 1, left - 1))
              val withoutS = go (start + 1, left)
            in
              withS @ withoutS
            end
      in
        go (0, k)
      end

  fun jacobianIdeal (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (id : 'a ideal, codim : int) : ('a ideal, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val r = #ring id
      val sp = #spec r
      val n = Vector.length (#vars sp)
      val rCtx = #ring fctx
    in
      if codim <= 0 then
        MathError.Decided (fromGroebnerBasis (r, [GroebnerCtx.one rCtx r]))
      else
        case groebnerBasis bdg fctx id of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (_, gb) =>
            let
              val gs = Vector.fromList (List.map (GroebnerCtx.toMPoly rCtx) gb)
              val m = Vector.length gs
            in
              if m < codim then MathError.Decided id
              else
                let
                  val jac =
                    Vector.tabulate (m, fn i =>
                      let val fi = Vector.sub (gs, i) in
                        Vector.tabulate (n, fn j => MPoly.deriv rCtx (fi, j))
                      end)
                  val rowCombs = chooseKIndices (m, codim)
                  val colCombs = chooseKIndices (n, codim)
                  fun evalMinors ([], acc) = acc
                    | evalMinors (rs :: restR, acc) =
                        let
                          val rVec = Vector.fromList rs
                          fun evalCols ([], a) = a
                            | evalCols (cs :: restC, a) =
                                let
                                  val cVec = Vector.fromList cs
                                  val subM =
                                    Vector.tabulate (codim, fn i =>
                                      let val row = Vector.sub (jac, Vector.sub (rVec, i)) in
                                        Vector.tabulate (codim, fn j => Vector.sub (row, Vector.sub (cVec, j)))
                                      end)
                                  val detP = matrixDetMPoly (rCtx, sp, subM)
                                  val detRed =
                                    GroebnerCtx.toMPoly rCtx
                                      (GroebnerCtx.normalFormField fctx
                                        (GroebnerCtx.fromMPoly rCtx (r, detP), gb))
                                in
                                  if MPoly.isZero detRed then evalCols (restC, a)
                                  else if MPoly.totalDegree detRed = 0 then [MPoly.const rCtx (sp, #one rCtx)]
                                  else evalCols (restC, detRed :: a)
                                end
                          val acc' = evalCols (colCombs, acc)
                        in
                          case acc' of
                            [oneCand] => if MPoly.totalDegree oneCand = 0 then acc' else evalMinors (restR, acc')
                          | _ => evalMinors (restR, acc')
                        end
                  val minors = evalMinors (rowCombs, [])
                in
                  MathError.Decided (fromGens fctx (r, #gens id @ minors))
                end
            end
    end

  (* Evaluate polynomial `p` in `K[z_0..z_{m-1}]` by substituting `z_i -> num_i / den_i` in `Frac(K[x_0..x_{n-1}])` *)
  fun substFracsModI (fctx : 'a RingCtx.field_ctx)
        (origRing : GroebnerCtx.ring, gbOrig : 'a GroebnerCtx.poly list,
         fracs : ('a MPoly.mpoly * 'a MPoly.mpoly) vector,
         p : 'a MPoly.mpoly) : 'a MPoly.mpoly * 'a MPoly.mpoly =
    let
      val rCtx = #ring fctx
      val origSpec = #spec origRing
      val oneOrig = MPoly.const rCtx (origSpec, #one rCtx)
      val zeroOrig = MPoly.zero origSpec
      fun redOrig (q : 'a MPoly.mpoly) : 'a MPoly.mpoly =
        GroebnerCtx.toMPoly rCtx
          (GroebnerCtx.normalFormField fctx (GroebnerCtx.fromMPoly rCtx (origRing, q), gbOrig))
      fun addFr ((n1, d1), (n2, d2)) =
        if MPoly.isZero n1 then (n2, d2)
        else if MPoly.isZero n2 then (n1, d1)
        else if MPoly.equal rCtx (d1, d2) then (redOrig (MPoly.add rCtx (n1, n2)), d1)
        else
          let
            val g = MPoly.gcdField fctx (d1, d2)
            val q1 = Option.valOf (MPoly.exactDivField fctx (d1, g))
            val q2 = Option.valOf (MPoly.exactDivField fctx (d2, g))
            val num = redOrig (MPoly.add rCtx (MPoly.mul rCtx (n1, q2), MPoly.mul rCtx (n2, q1)))
            val den = MPoly.mul rCtx (d1, q2)
            val g2 = if MPoly.isZero num then den else MPoly.gcdField fctx (num, den)
          in
            if MPoly.isZero num then (zeroOrig, oneOrig)
            else if MPoly.totalDegree g2 <= 0 then (num, den)
            else
              (Option.valOf (MPoly.exactDivField fctx (num, g2)),
               Option.valOf (MPoly.exactDivField fctx (den, g2)))
          end
      fun mulFr ((n1, d1), (n2, d2)) =
        if MPoly.isZero n1 orelse MPoly.isZero n2 then (zeroOrig, oneOrig)
        else
          let
            val num = redOrig (MPoly.mul rCtx (n1, n2))
            val den = MPoly.mul rCtx (d1, d2)
            val g = if MPoly.isZero num then den else MPoly.gcdField fctx (num, den)
          in
            if MPoly.isZero num then (zeroOrig, oneOrig)
            else if MPoly.totalDegree g <= 0 then (num, den)
            else
              (Option.valOf (MPoly.exactDivField fctx (num, g)),
               Option.valOf (MPoly.exactDivField fctx (den, g)))
          end
      fun powFr (fr, e) =
        let
          fun go (b, k, acc) =
            if k = 0 then acc
            else
              let val acc' = if k mod 2 = 1 then mulFr (acc, b) else acc in
                if k = 1 then acc' else go (mulFr (b, b), k div 2, acc')
              end
        in
          go (fr, e, (oneOrig, oneOrig))
        end
    in
      List.foldl (fn ((c, m), acc) =>
        let
          val termFr =
            Vector.foldli (fn (i, e, tAcc) =>
              if e = 0 then tAcc
              else mulFr (tAcc, powFr (Vector.sub (fracs, i), e)))
              ((MPoly.const rCtx (origSpec, c), oneOrig)) m
        in
          addFr (acc, termFr)
        end) (zeroOrig, oneOrig) (MPoly.toTerms p)
    end

  (* Simplify presentation by eliminating variables that appear linearly as `z_k - h(other vars)` *)
  fun simplifyLinearPresentation (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (spec0 : MPoly.ring_spec, rels0 : 'a MPoly.mpoly list, emb0 : 'a MPoly.mpoly vector)
        : MPoly.ring_spec * 'a MPoly.mpoly list * 'a MPoly.mpoly vector =
    let
      val rCtx = #ring fctx
      fun findLinearElim (sp : MPoly.ring_spec, rels : 'a MPoly.mpoly list)
            : (int * 'a MPoly.mpoly) option =
        let
          val m = Vector.length (#vars sp)
          fun checkPoly (p : 'a MPoly.mpoly) : (int * 'a MPoly.mpoly) option =
            let
              fun scanVar v =
                if v >= m then NONE
                else if MPoly.degreeIn (p, v) = 1 then
                  let val initV = initialInVar rCtx (p, v) in
                    if MPoly.totalDegree initV = 0 then
                      (* p = c * z_v + rest(other vars), with c in K* *)
                      let
                        val c = case MPoly.toTerms initV of (cv, _) :: _ => cv | [] => #one rCtx
                        val zV = MPoly.var rCtx (sp, v)
                        val rest = MPoly.sub rCtx (p, MPoly.scale rCtx (c, zV))
                        val repl = MPoly.scale rCtx (#neg rCtx (#inv fctx c), rest)
                      in
                        SOME (v, repl)
                      end
                    else scanVar (v + 1)
                  end
                else scanVar (v + 1)
            in
              scanVar 0
            end
          fun scanList [] = NONE
            | scanList (p :: ps) =
                case checkPoly p of
                  SOME res => SOME res
                | NONE => scanList ps
        in
          scanList rels
        end

      fun dropVarFromMPoly (newSpec : MPoly.ring_spec, dropIdx : int, p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
        let
          val newN = Vector.length (#vars newSpec)
          val terms =
            List.map (fn (c, m) =>
              (c, Vector.tabulate (newN, fn i => Vector.sub (m, if i < dropIdx then i else i + 1))))
              (MPoly.toTerms p)
        in
          MPoly.fromTerms rCtx (newSpec, terms)
        end

      fun loop (sp : MPoly.ring_spec, rels : 'a MPoly.mpoly list, emb : 'a MPoly.mpoly vector) =
        let
          val curRing : GroebnerCtx.ring = {spec = sp, order = GroebnerCtx.GrevLex}
          val gbRels =
            case computeGbInRing bdg fctx (curRing, rels) of
              MathError.Decided gb => List.map (GroebnerCtx.toMPoly rCtx) gb
            | MathError.Undetermined _ => rels
        in
          case findLinearElim (sp, gbRels) of
            NONE => (sp, gbRels, emb)
          | SOME (vIdx, repl) =>
              let
                val oldVars = #vars sp
                val m = Vector.length oldVars
                val newSpec : MPoly.ring_spec = {
                  vars = Vector.tabulate (m - 1, fn i => Vector.sub (oldVars, if i < vIdx then i else i + 1))
                }
                val subVecIdx = Vector.fromList [vIdx]
                val subVecVal = Vector.fromList [repl]
                fun applyElim p =
                  dropVarFromMPoly (newSpec, vIdx, MPoly.substVec rCtx (p, subVecIdx, subVecVal))
                val rels' = List.filter (fn q => not (MPoly.isZero q)) (List.map applyElim gbRels)
                val emb' = Vector.map applyElim emb
              in
                loop (newSpec, rels', emb')
              end
        end
    in
      loop (spec0, rels0, emb0)
    end

  fun normalization (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list)
        (id : 'a ideal)
        : ('a normalization_result, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("PolyIdeal.normalization", bdg)
      val rOrig = #ring id
      val spOrig = #spec rOrig
      val origVars = #vars spOrig
      val nOrig = Vector.length origVars
      val rCtx = #ring fctx
      val oneOrig = MPoly.const rCtx (spOrig, #one rCtx)
    in
      if isUnit bdg fctx id then
        MathError.raiseError (MathError.Domain, "PolyIdeal.normalization",
          "unit ideal does not define an affine domain")
      else if isZero bdg fctx id then
        MathError.Decided {
          algebraSpec = spOrig,
          relations = [],
          embedding = Vector.tabulate (nOrig, fn i => MPoly.var rCtx (spOrig, i)),
          conductor = fromGroebnerBasis (rOrig, [GroebnerCtx.one rCtx rOrig])
        }
      else if not (isPrime bdg fctx factorUni id) then
        MathError.raiseError (MathError.NotPrime, "PolyIdeal.normalization",
          "de Jong normalization requires a prime ideal (affine domain)")
      else
        case groebnerBasis bdg fctx id of
          MathError.Undetermined u => MathError.Undetermined u
        | MathError.Decided (idOrigGb, gbOrig) =>
            (case dimension bdg fctx idOrigGb of
               MathError.Undetermined u => MathError.Undetermined u
             | MathError.Decided dimR =>
                 let
                   val initFracs =
                     Vector.tabulate (nOrig, fn i => (MPoly.var rCtx (spOrig, i), oneOrig))
                   val maxIter = 16

                   fun deJongLoop (iter : int,
                                   curRing : GroebnerCtx.ring,
                                   curId : 'a ideal,
                                   curFracs : ('a MPoly.mpoly * 'a MPoly.mpoly) vector,
                                   addedCount : int)
                         : (GroebnerCtx.ring * 'a ideal * ('a MPoly.mpoly * 'a MPoly.mpoly) vector * int,
                            'a GroebnerCtx.poly list) MathError.decision =
                     if iter >= maxIter then
                       MathError.Undetermined {
                         reason = "de Jong normalization iteration ceiling exceeded",
                         partial = gbOrig
                       }
                     else
                       let
                         val curSpec = #spec curRing
                         val curN = Vector.length (#vars curSpec)
                         val codim = curN - dimR
                       in
                         case jacobianIdeal bdg fctx (curId, codim) of
                           MathError.Undetermined u => MathError.Undetermined u
                         | MathError.Decided jacId =>
                             if isUnit bdg fctx jacId then
                               (* Smooth affine domain => already normal! *)
                               MathError.Decided (curRing, curId, curFracs, addedCount)
                             else
                               (case radical bdg fctx factorUni jacId of
                                  MathError.Undetermined u => MathError.Undetermined u
                                | MathError.Decided testJ =>
                                    if isSubset bdg fctx (testJ, curId) then
                                      MathError.Decided (curRing, curId, curFracs, addedCount)
                                    else
                                      (* Pick simplest generator g in testJ \ curId *)
                                      let
                                        val jGens =
                                          case groebnerBasis bdg fctx testJ of
                                            MathError.Decided (_, gbJ) => List.map (GroebnerCtx.toMPoly rCtx) gbJ
                                          | MathError.Undetermined _ => #gens testJ
                                        val candGs =
                                          mergeSortBy (fn (a, b) =>
                                            Int.compare (MPoly.totalDegree a, MPoly.totalDegree b))
                                            (List.filter (fn g => not (isMember bdg fctx (curId, g))) jGens)
                                      in
                                        case candGs of
                                          [] => MathError.Decided (curRing, curId, curFracs, addedCount)
                                        | g :: _ =>
                                            let
                                              (* Compute U = ((g * J + I) : J) = g * Hom_R(J, J) *)
                                              val gIdeal = fromGens fctx (curRing, [g])
                                              val gJPlusI = add fctx (mul fctx (gIdeal, testJ), curId)
                                              val gPlusI = add fctx (gIdeal, curId)
                                            in
                                              case colon bdg fctx (gJPlusI, testJ) of
                                                MathError.Undetermined u => MathError.Undetermined u
                                              | MathError.Decided uIdeal =>
                                                  if isSubset bdg fctx (uIdeal, gPlusI) then
                                                    (* Grauert-Remmert criterion: Hom_R(J, J) = R => NORMAL! *)
                                                    MathError.Decided (curRing, curId, curFracs, addedCount)
                                                  else
                                                    (* Extract minimal generators u_1, ..., u_r of U mod (g + I) *)
                                                    (case groebnerBasis bdg fctx gPlusI of
                                                       MathError.Undetermined u => MathError.Undetermined u
                                                     | MathError.Decided (_, gbGI) =>
                                                         (case groebnerBasis bdg fctx uIdeal of
                                                            MathError.Undetermined u => MathError.Undetermined u
                                                          | MathError.Decided (_, gbU) =>
                                                              let
                                                                val newUs =
                                                                  List.mapPartial (fn uGc =>
                                                                    let
                                                                      val nf = GroebnerCtx.normalFormField fctx (uGc, gbGI)
                                                                    in
                                                                      if GroebnerCtx.isZero nf then NONE
                                                                      else SOME (GroebnerCtx.toMPoly rCtx nf)
                                                                    end) gbU
                                                                val rNew = List.length newUs
                                                              in
                                                                if rNew = 0 then
                                                                  MathError.Decided (curRing, curId, curFracs, addedCount)
                                                                else
                                                                  (* Adjoin T_0, ..., T_{rNew-1} with T_i = u_i / g *)
                                                                  let
                                                                    val curVars = #vars curSpec
                                                                    val tNames = freshVarNames (curVars, "T", rNew)
                                                                    val nextN = rNew + curN
                                                                    val nextVars =
                                                                      Vector.tabulate (nextN, fn i =>
                                                                        if i < rNew then List.nth (tNames, i)
                                                                        else Vector.sub (curVars, i - rNew))
                                                                    val nextSpec : MPoly.ring_spec = {vars = nextVars}
                                                                    val nextRing : GroebnerCtx.ring = {
                                                                      spec = nextSpec,
                                                                      order = GroebnerCtx.GrevLex
                                                                    }
                                                                    fun liftCur (p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
                                                                      MPoly.fromTerms rCtx (nextSpec,
                                                                        List.map (fn (c, m) =>
                                                                          (c, Vector.tabulate (nextN, fn i =>
                                                                            if i < rNew then 0 else Vector.sub (m, i - rNew))))
                                                                          (MPoly.toTerms p))
                                                                    val gLift = liftCur g
                                                                    val linRels =
                                                                      List.tabulate (rNew, fn i =>
                                                                        let
                                                                          val ti = MPoly.var rCtx (nextSpec, i)
                                                                          val uiLift = liftCur (List.nth (newUs, i))
                                                                        in
                                                                          MPoly.sub rCtx (MPoly.mul rCtx (gLift, ti), uiLift)
                                                                        end)
                                                                    val preId =
                                                                      fromGens fctx (nextRing,
                                                                        List.map liftCur (#gens curId) @ linRels)
                                                                    (* Track exact fractions T_i = u_i / g in Frac(R_0) *)
                                                                    val (gNum0, gDen0) =
                                                                      substFracsModI fctx (rOrig, gbOrig, curFracs, g)
                                                                    val tFracs =
                                                                      List.map (fn ui =>
                                                                        let
                                                                          val (uNum0, uDen0) =
                                                                            substFracsModI fctx (rOrig, gbOrig, curFracs, ui)
                                                                          val num =
                                                                            GroebnerCtx.toMPoly rCtx
                                                                              (GroebnerCtx.normalFormField fctx
                                                                                (GroebnerCtx.fromMPoly rCtx (rOrig,
                                                                                   MPoly.mul rCtx (uNum0, gDen0)),
                                                                                 gbOrig))
                                                                          val den = MPoly.mul rCtx (uDen0, gNum0)
                                                                          val gc = MPoly.gcdField fctx (num, den)
                                                                        in
                                                                          if MPoly.totalDegree gc <= 0 then (num, den)
                                                                          else
                                                                            (Option.valOf (MPoly.exactDivField fctx (num, gc)),
                                                                             Option.valOf (MPoly.exactDivField fctx (den, gc)))
                                                                        end) newUs
                                                                    val nextFracs =
                                                                      Vector.tabulate (nextN, fn i =>
                                                                        if i < rNew then List.nth (tFracs, i)
                                                                        else Vector.sub (curFracs, i - rNew))
                                                                  in
                                                                    case saturateByPolyOnly bdg fctx (preId, gLift) of
                                                                      MathError.Undetermined u => MathError.Undetermined u
                                                                    | MathError.Decided nextId =>
                                                                        deJongLoop (iter + 1, nextRing, nextId,
                                                                          nextFracs, addedCount + rNew)
                                                                  end
                                                              end))
                                            end
                                      end)
                       end

                   val grevOrigRing : GroebnerCtx.ring = {spec = spOrig, order = GroebnerCtx.GrevLex}
                   val startId = fromGens fctx (grevOrigRing, #gens idOrigGb)
                 in
                   case deJongLoop (0, grevOrigRing, startId, initFracs, 0) of
                     MathError.Undetermined u => MathError.Undetermined u
                   | MathError.Decided (finalRing, finalId, finalFracs, addedCount) =>
                       if addedCount = 0 then
                         MathError.Decided {
                           algebraSpec = spOrig,
                           relations = List.map (GroebnerCtx.toMPoly rCtx) gbOrig,
                           embedding = Vector.tabulate (nOrig, fn i => MPoly.var rCtx (spOrig, i)),
                           conductor = fromGroebnerBasis (rOrig, [GroebnerCtx.one rCtx rOrig])
                         }
                       else
                         let
                           val finalSpec = #spec finalRing
                           val finalN = Vector.length (#vars finalSpec)
                           (* Compute exact conductor c = (R_0 :_{R_0} S) using finite standard T-monomials of S over R_0 *)
                           val blockRing : GroebnerCtx.ring = {
                             spec = finalSpec,
                             order = GroebnerCtx.Block (addedCount, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
                           }
                           val blockGbDec = computeGbInRing bdg fctx (blockRing, #gens finalId)
                         in
                           case blockGbDec of
                             MathError.Undetermined u => MathError.Undetermined u
                           | MathError.Decided gbBlock =>
                               let
                                 (* Pure-T monic leading monomials give finite module basis B_T of S over R_0 *)
                                 val pureTLms =
                                   List.mapPartial (fn g =>
                                     case GroebnerCtx.leadMono g of
                                       NONE => NONE
                                     | SOME lm =>
                                         let
                                           fun xPartZero i =
                                             i >= finalN orelse (Vector.sub (lm, i) = 0 andalso xPartZero (i + 1))
                                         in
                                           if xPartZero addedCount then
                                             SOME (Vector.tabulate (addedCount, fn j => Vector.sub (lm, j)))
                                           else NONE
                                         end) gbBlock
                                 val tSpec : MPoly.ring_spec = {
                                   vars = Vector.tabulate (addedCount, fn j => Vector.sub (#vars finalSpec, j))
                                 }
                                 val tRing : GroebnerCtx.ring = {spec = tSpec, order = GroebnerCtx.GrevLex}
                                 val tMonoGb =
                                   List.map (fn m => GroebnerCtx.fromTerms rCtx (tRing, [(#one rCtx, m)])) pureTLms
                                 val modBasisT =
                                   case Fglm.quotientBasis tMonoGb of
                                     SOME ms => ms
                                   | NONE => List.tabulate (addedCount, fn j => unitMono (addedCount, j))
                                 fun evalTMonoFrac (mT : MPoly.mono) =
                                   let
                                     val mFull = Vector.tabulate (finalN, fn i =>
                                       if i < addedCount then Vector.sub (mT, i) else 0)
                                     val p = MPoly.fromTerms rCtx (finalSpec, [(#one rCtx, mFull)])
                                   in
                                     substFracsModI fctx (rOrig, gbOrig, finalFracs, p)
                                   end
                                 fun condLoop ([], accCond) = MathError.Decided accCond
                                   | condLoop (mT :: restM, accCond) =
                                       if monoDeg mT = 0 then condLoop (restM, accCond)
                                       else
                                         let
                                           val (numM, denM) = evalTMonoFrac mT
                                           val dPlusI = fromGens fctx (rOrig, denM :: #gens idOrigGb)
                                         in
                                           case colonByPoly bdg fctx (dPlusI, numM) of
                                             MathError.Undetermined u => MathError.Undetermined u
                                           | MathError.Decided cM =>
                                               (case intersect bdg fctx (accCond, cM) of
                                                  MathError.Undetermined u => MathError.Undetermined u
                                                | MathError.Decided acc' => condLoop (restM, acc'))
                                         end
                                 val initCond = fromGroebnerBasis (rOrig, [GroebnerCtx.one rCtx rOrig])
                               in
                                 case condLoop (modBasisT, initCond) of
                                   MathError.Undetermined u => MathError.Undetermined u
                                 | MathError.Decided condId =>
                                     let
                                       val initEmb =
                                         Vector.tabulate (nOrig, fn i =>
                                           MPoly.var rCtx (finalSpec, addedCount + i))
                                       val (algSpec, algRels, algEmb) =
                                         simplifyLinearPresentation bdg fctx (finalSpec, #gens finalId, initEmb)
                                     in
                                       MathError.Decided {
                                         algebraSpec = algSpec,
                                         relations = algRels,
                                         embedding = algEmb,
                                         conductor = condId
                                       }
                                     end
                               end
                         end
                 end)
    end
end
