(* Affine commutative algebras `A = K[x_1, ..., x_n] / I` over any
   `RingCtx.field_ctx`, providing canonical normal-form arithmetic, `RingCtx`
   and `AlgebraCtx` adapters, Logar / Greuel-Pfister Noether normalization,
   finite-dimensional vector-space bases and multiplication representations,
   and `MathMap.hom` algebra homomorphisms.

   Implements: AFFINE_ALG *)

structure AffineAlg :> AFFINE_ALG =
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

  type 'a alg = {
    fctx : 'a RingCtx.field_ctx,
    ring : GroebnerCtx.ring,
    gb : 'a GroebnerCtx.poly list,
    dim : int,
    stdMonosOpt : MPoly.mono list option
  }

  type 'a elt = 'a GroebnerCtx.poly

  type 'a noether_norm = {
    freeVars : int list,
    transform : 'a MPoly.mpoly vector,
    inverseTransform : 'a MPoly.mpoly vector,
    integralGenerators : 'a MPoly.mpoly list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Monomial, Spec, Ring, and Helper Utilities ---- *)

  fun zeroMono (n : int) : MPoly.mono = Vector.tabulate (n, fn _ => 0)

  fun monoDeg (m : MPoly.mono) : int =
    let
      val n = Vector.length m
      fun go (i, acc) = if i >= n then acc else go (i + 1, acc + Vector.sub (m, i))
    in
      go (0, 0)
    end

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

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxSPolys bdg < 0 orelse #maxMatrixRows bdg < 0 orelse #maxMatrixCols bdg < 0
       orelse #maxNnz bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxDegree bdg < 0 orelse #maxTerms bdg < 0
    then
      MathError.raiseError (MathError.Domain, oper, "budget limits must be non-negative")
    else
      MathBudget.checkDegree (#math bdg, oper, #maxDegree bdg)

  fun isUnitGb (gb : 'a GroebnerCtx.poly list) : bool =
    List.exists (fn g =>
      case GroebnerCtx.leadMono g of
        SOME m => monoDeg m = 0
      | NONE => false) gb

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
              name = "affine_alg_lift",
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

  fun requireSameAlgRing (oper : string, a : 'a alg, x : 'a elt) : unit =
    if equalRing (#ring a, GroebnerCtx.ringOf x) then ()
    else MathError.raiseError (MathError.RingMismatch, oper, "element does not belong to this affine algebra")

  fun computeDimFromGb (n : int, gb : 'a GroebnerCtx.poly list) : int =
    if isUnitGb gb then ~1
    else if List.null gb then n
    else
      let
        val lms = List.mapPartial GroebnerCtx.leadMono gb
        val {numerator, denominatorExp} = HilbertGb.monomialHilbertSeries (n, lms)
      in
        if IntPoly.isZero numerator then ~1 else denominatorExp
      end

  fun buildAlg (fctx : 'a RingCtx.field_ctx, r : GroebnerCtx.ring, gb0 : 'a GroebnerCtx.poly list) : 'a alg =
    let
      val n = Vector.length (#vars (#spec r))
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order r) then ()
        else MathError.raiseError (MathError.Domain, "AffineAlg",
               "affine algebra requires a global monomial order")
      val gb = List.filter (fn g => not (GroebnerCtx.isZero g)) gb0
      val d = computeDimFromGb (n, gb)
      val stdOpt =
        if d < 0 then SOME []
        else if d = 0 then
          if List.null gb then SOME [zeroMono n]
          else Fglm.quotientBasis gb
        else NONE
    in
      {
        fctx = fctx,
        ring = r,
        gb = gb,
        dim = d,
        stdMonosOpt = stdOpt
      }
    end

  (* ---- Construction and Inspection ---- *)

  fun init (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, gens : 'a MPoly.mpoly list)
        : ('a alg, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("AffineAlg.init", bdg)
      val rCtx = #ring fctx
      val _ = GroebnerCtx.fromTerms rCtx (r, [])
      val n = Vector.length (#vars (#spec r))
      val () =
        if GroebnerCtx.isGlobalOrder (n, #order r) then ()
        else MathError.raiseError (MathError.Domain, "AffineAlg.init",
               "affine algebra requires a global monomial order")
      val () =
        List.app (fn g =>
          if equalSpec (MPoly.spec g, #spec r) then ()
          else MathError.raiseError (MathError.RingMismatch, "AffineAlg.init",
                 "generator spec does not match algebra ring")) gens
      val gcGens =
        List.mapPartial (fn g =>
          if MPoly.isZero g then NONE else SOME (GroebnerCtx.fromMPoly rCtx (r, g))) gens
    in
      if List.null gcGens then
        MathError.Decided (buildAlg (fctx, r, []))
      else
        case F4.groebner bdg F4.defaultOptions fctx (r, gcGens) of
          MathError.Undetermined {reason, partial} =>
            MathError.Undetermined {reason = reason, partial = #partialBasis partial}
        | MathError.Decided st =>
            MathError.Decided (buildAlg (fctx, r, #basis st))
    end

  fun fromGroebnerBasis (fctx : 'a RingCtx.field_ctx)
        (r : GroebnerCtx.ring, gb : 'a GroebnerCtx.poly list) : 'a alg =
    let
      val _ = GroebnerCtx.fromTerms (#ring fctx) (r, [])
      val () =
        List.app (fn g =>
          if equalRing (GroebnerCtx.ringOf g, r) then ()
          else MathError.raiseError (MathError.RingMismatch, "AffineAlg.fromGroebnerBasis",
                 "Groebner basis polynomial belongs to a different ring")) gb
    in
      buildAlg (fctx, r, gb)
    end

  fun spec (a : 'a alg) : MPoly.ring_spec = #spec (#ring a)

  fun definingBasis (a : 'a alg) : 'a GroebnerCtx.poly list = #gb a

  (* ---- Element Arithmetic ---- *)

  fun zero (a : 'a alg) : 'a elt = GroebnerCtx.zero (#ring a)

  fun one (a : 'a alg) : 'a elt =
    let
      val fctx = #fctx a
      val oneP = GroebnerCtx.one (#ring fctx) (#ring a)
    in
      if #dim a < 0 then GroebnerCtx.zero (#ring a)
      else GroebnerCtx.normalFormField fctx (oneP, #gb a)
    end

  fun fromMPoly (a : 'a alg, p : 'a MPoly.mpoly) : 'a elt =
    let
      val () =
        if equalSpec (MPoly.spec p, #spec (#ring a)) then ()
        else MathError.raiseError (MathError.RingMismatch, "AffineAlg.fromMPoly",
               "polynomial spec does not match affine algebra")
      val fctx = #fctx a
      val gcP = GroebnerCtx.fromMPoly (#ring fctx) (#ring a, p)
    in
      if #dim a < 0 then GroebnerCtx.zero (#ring a)
      else GroebnerCtx.normalFormField fctx (gcP, #gb a)
    end

  fun lift (x : 'a elt) : 'a MPoly.mpoly = groebnerPolyToMPoly x

  fun add (a : 'a alg, x : 'a elt, y : 'a elt) : 'a elt =
    (requireSameAlgRing ("AffineAlg.add", a, x);
     requireSameAlgRing ("AffineAlg.add", a, y);
     GroebnerCtx.add (#ring (#fctx a)) (x, y))

  fun sub (a : 'a alg, x : 'a elt, y : 'a elt) : 'a elt =
    (requireSameAlgRing ("AffineAlg.sub", a, x);
     requireSameAlgRing ("AffineAlg.sub", a, y);
     GroebnerCtx.sub (#ring (#fctx a)) (x, y))

  fun neg (a : 'a alg, x : 'a elt) : 'a elt =
    (requireSameAlgRing ("AffineAlg.neg", a, x);
     GroebnerCtx.neg (#ring (#fctx a)) x)

  fun scale (a : 'a alg, c : 'a, x : 'a elt) : 'a elt =
    (requireSameAlgRing ("AffineAlg.scale", a, x);
     GroebnerCtx.scale (#ring (#fctx a)) (c, x))

  fun mul (a : 'a alg, x : 'a elt, y : 'a elt) : 'a elt =
    (requireSameAlgRing ("AffineAlg.mul", a, x);
     requireSameAlgRing ("AffineAlg.mul", a, y);
     let
       val fctx = #fctx a
       val prod = GroebnerCtx.mul (#ring fctx) (x, y)
     in
       GroebnerCtx.normalFormField fctx (prod, #gb a)
     end)

  fun equal (a : 'a alg, x : 'a elt, y : 'a elt) : bool =
    (requireSameAlgRing ("AffineAlg.equal", a, x);
     requireSameAlgRing ("AffineAlg.equal", a, y);
     GroebnerCtx.equal (#ring (#fctx a)) (x, y))

  fun isZero (a : 'a alg, x : 'a elt) : bool =
    (requireSameAlgRing ("AffineAlg.isZero", a, x);
     GroebnerCtx.isZero x)

  fun toString (a : 'a alg, x : 'a elt) : string =
    (requireSameAlgRing ("AffineAlg.toString", a, x);
     GroebnerCtx.toString (#ring (#fctx a)) x)

  (* ---- Structural Invariants and Finite-Dimensional Linear Representations ---- *)

  fun dimension (a : 'a alg) : int = #dim a

  fun isFiniteDimensional (a : 'a alg) : bool = #dim a <= 0

  fun vectorSpaceBasis (a : 'a alg) : 'a elt vector option =
    case #stdMonosOpt a of
      NONE => NONE
    | SOME monos =>
        let
          val rCtx = #ring (#fctx a)
          val r = #ring a
        in
          SOME (Vector.fromList
            (List.map (fn m => GroebnerCtx.fromTerms rCtx (r, [(#one rCtx, m)])) monos))
        end

  fun coordinates (a : 'a alg, x : 'a elt) : 'a vector option =
    (requireSameAlgRing ("AffineAlg.coordinates", a, x);
     case #stdMonosOpt a of
       NONE => NONE
     | SOME monos =>
         let
           val rCtx = #ring (#fctx a)
           val d = List.length monos
         in
           if d = 0 then SOME (Vector.fromList [])
           else
             let
               val idxMap =
                 let
                   fun go ([], _, acc) = acc
                     | go (m :: ms, i, acc) = go (ms, i + 1, MonoMap.insert (acc, m, i))
                 in
                   go (monos, 0, MonoMap.empty)
                 end
               val arr = Array.array (d, #zero rCtx)
               val () =
                 List.app (fn (c, m) =>
                   let val i = MonoMap.lookup (idxMap, m) in
                     Array.update (arr, i, #add rCtx (Array.sub (arr, i), c))
                   end) (GroebnerCtx.toTerms x)
             in
               SOME (Array.vector arr)
             end
         end)

  fun representationMatrix (a : 'a alg, x : 'a elt) : 'a MatCtx.mat option =
    (requireSameAlgRing ("AffineAlg.representationMatrix", a, x);
     case vectorSpaceBasis a of
       NONE => NONE
     | SOME basis =>
         let
           val d = Vector.length basis
         in
           SOME (Vector.tabulate (d, fn i =>
             Option.valOf (coordinates (a, mul (a, Vector.sub (basis, i), x)))))
         end)

  fun minimalPolynomial (a : 'a alg, x : 'a elt) : 'a PolyCtx.poly option =
    (requireSameAlgRing ("AffineAlg.minimalPolynomial", a, x);
     case #stdMonosOpt a of
       NONE => NONE
     | SOME monos =>
         let
           val fctx = #fctx a
           val rCtx = #ring fctx
           val d = List.length monos
         in
           if d = 0 then SOME (Vector.fromList [#one rCtx])
           else
             let
               val zeroV = #zero rCtx
               val oneV = #one rCtx
               val isZeroF = #isZero rCtx
               val addF = #add rCtx
               val subF = #sub rCtx
               val mulF = #mul rCtx
               val negF = #neg rCtx
               val invF = #inv fctx

               fun firstNz (v : 'a vector) : (int * 'a) option =
                 let
                   fun go i =
                     if i >= d then NONE
                     else
                       let val vi = Vector.sub (v, i) in
                         if isZeroF vi then go (i + 1) else SOME (i, vi)
                       end
                 in
                   go 0
                 end

               fun vecSubScale (v : 'a vector, c : 'a, u : 'a vector) : 'a vector =
                 Vector.tabulate (d, fn i =>
                   let val ui = Vector.sub (u, i) in
                     if isZeroF ui then Vector.sub (v, i)
                     else subF (Vector.sub (v, i), mulF (c, ui))
                   end)

               fun combSubScale (xs : (int * 'a) list, c : 'a, ys : (int * 'a) list) =
                 if isZeroF c then xs
                 else
                   let
                     fun go ([], []) = []
                       | go (p, []) = p
                       | go ([], (j, y) :: bs) =
                           let val v = negF (mulF (c, y)) in
                             if isZeroF v then go ([], bs) else (j, v) :: go ([], bs)
                           end
                       | go ((i, xv) :: xs', (j, yv) :: ys') =
                           if i < j then (i, xv) :: go (xs', (j, yv) :: ys')
                           else if j < i then
                             let val v = negF (mulF (c, yv)) in
                               if isZeroF v then go ((i, xv) :: xs', ys')
                               else (j, v) :: go ((i, xv) :: xs', ys')
                             end
                           else
                             let val v = subF (xv, mulF (c, yv)) in
                               if isZeroF v then go (xs', ys') else (i, v) :: go (xs', ys')
                             end
                   in
                     go (xs, ys)
                   end

               fun combScale (c : 'a, xs : (int * 'a) list) =
                 List.mapPartial (fn (i, xv) =>
                   let val v = mulF (c, xv) in if isZeroF v then NONE else SOME (i, v) end) xs

               fun reduceEch (pivs, v0) =
                 let
                   fun go ([], v, comb) = (v, comb)
                     | go ((pCol, pVec, pComb) :: rest, v, comb) =
                         let val c = Vector.sub (v, pCol) in
                           if isZeroF c then go (rest, v, comb)
                           else go (rest, vecSubScale (v, c, pVec), combSubScale (comb, negF c, pComb))
                         end
                 in
                   go (pivs, v0, [])
                 end

               fun krylov (k : int, curElt : 'a elt, pivsRev) : 'a PolyCtx.poly =
                 let
                   val v = Option.valOf (coordinates (a, curElt))
                   val (vRed, comb) = reduceEch (List.rev pivsRev, v)
                 in
                   case firstNz vRed of
                     NONE =>
                       let
                         val arr = Array.array (k + 1, zeroV)
                         val () = Array.update (arr, k, oneV)
                         val () = List.app (fn (j, c) => Array.update (arr, j, negF c)) comb
                       in
                         PolyCtx.normalize rCtx (Array.vector arr)
                       end
                   | SOME (pCol, pVal) =>
                       let
                         val invP = invF pVal
                         val echRow = Vector.map (fn z => mulF (invP, z)) vRed
                         val combNew = combScale (invP, combSubScale ([(k, oneV)], oneV, comb))
                       in
                         krylov (k + 1, mul (a, curElt, x), (pCol, echRow, combNew) :: pivsRev)
                       end
                 end
               val _ = addF
             in
               SOME (krylov (0, one a, []))
             end
         end)

  fun invOpt (bdg : budget) (a : 'a alg, x : 'a elt) : 'a elt option =
    (validateBudget ("AffineAlg.invOpt", bdg);
     requireSameAlgRing ("AffineAlg.invOpt", a, x);
     if #dim a < 0 then SOME (zero a)
     else if isZero (a, x) then NONE
     else
       case (vectorSpaceBasis a, representationMatrix (a, x)) of
         (SOME basis, SOME mX) =>
           let
             val e1 = Option.valOf (coordinates (a, one a))
             val rhs = Vector.fromList [e1]
           in
             case MatCtx.solveOpt (#fctx a) (mX, rhs) of
               NONE => NONE
             | SOME solMat =>
                 let
                   val row = Vector.sub (solMat, 0)
                   val rCtx = #ring (#fctx a)
                   val invElt =
                     Vector.foldli (fn (i, c, acc) =>
                       if #isZero rCtx c then acc
                       else add (a, acc, scale (a, c, Vector.sub (basis, i))))
                       (zero a) row
                 in
                   SOME invElt
                 end
           end
       | _ =>
           (* Infinite-dimensional: tag-variable cofactor elimination `I + <t * x - 1>` in Block(1, Lex, GrevLex) *)
           let
             val fctx = #fctx a
             val rCtx = #ring fctx
             val sp = #spec (#ring a)
             val vars = #vars sp
             val n = Vector.length vars
             val tName = List.hd (freshVarNames (vars, "_inv", 1))
             val extSpec : MPoly.ring_spec = {
               vars = Vector.tabulate (n + 1, fn i => if i = 0 then tName else Vector.sub (vars, i - 1))
             }
             val extOrd =
               if n = 0 then GroebnerCtx.Lex
               else GroebnerCtx.Block (1, GroebnerCtx.Lex, GroebnerCtx.GrevLex)
             val extRing : GroebnerCtx.ring = {spec = extSpec, order = extOrd}
             fun liftGc (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
               GroebnerCtx.fromTerms rCtx (extRing,
                 List.map (fn (c, m) =>
                   (c, Vector.tabulate (n + 1, fn i => if i = 0 then 0 else Vector.sub (m, i - 1))))
                   (GroebnerCtx.toTerms p))
             val tPoly =
               GroebnerCtx.fromTerms rCtx (extRing,
                 [(#one rCtx, Vector.tabulate (n + 1, fn i => if i = 0 then 1 else 0))])
             val txMinus1 =
               GroebnerCtx.sub rCtx (GroebnerCtx.mul rCtx (tPoly, liftGc x), GroebnerCtx.one rCtx extRing)
             val extGens = txMinus1 :: List.map liftGc (#gb a)
           in
             case F4.groebner bdg F4.defaultOptions fctx (extRing, extGens) of
               MathError.Undetermined {reason, ...} =>
                 MathError.raiseError (MathError.Budget, "AffineAlg.invOpt", reason)
             | MathError.Decided st =>
                 let
                   fun isTLinear (g : 'a GroebnerCtx.poly) : bool =
                     case GroebnerCtx.leadMono g of
                       NONE => false
                     | SOME lm =>
                         Vector.sub (lm, 0) = 1
                         andalso monoDeg lm = 1
                 in
                   case List.find isTLinear (#basis st) of
                     NONE => NONE
                   | SOME g =>
                       let
                         (* g = t + tail(x) => inverse = -tail(x) *)
                         val lc = GroebnerCtx.leadCoeff rCtx g
                         val gMonic = GroebnerCtx.scale rCtx (#inv fctx lc, g)
                         val tailTerms =
                           List.mapPartial (fn (c, m) =>
                             if Vector.sub (m, 0) > 0 then NONE
                             else SOME (#neg rCtx c, Vector.tabulate (n, fn i => Vector.sub (m, i + 1))))
                             (GroebnerCtx.toTerms gMonic)
                         val invPoly = GroebnerCtx.fromTerms rCtx (#ring a, tailTerms)
                       in
                         SOME (GroebnerCtx.normalFormField fctx (invPoly, #gb a))
                       end
                 end
           end)

  (* ---- Logar / Greuel-Pfister Noether Normalization ---- *)

  fun purePowerIdx (m : MPoly.mono) : (int * int) option =
    let
      val n = Vector.length m
      fun scan (i, found) =
        if i >= n then found
        else
          let val e = Vector.sub (m, i) in
            if e = 0 then scan (i + 1, found)
            else
              case found of
                NONE => scan (i + 1, SOME (i, e))
              | SOME _ => NONE
          end
    in
      scan (0, NONE)
    end

  fun permuteMPoly (rCtx : 'a RingCtx.ring_ctx)
        (dstSpec : MPoly.ring_spec, perm : int vector, p : 'a MPoly.mpoly) : 'a MPoly.mpoly =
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

  (* Verify exact Noether position for transformed ideal `J` with `freeVars` (length d):
     1) `J cap K[freeVars] = (0)`, and
     2) Under Block(depVars >> freeVars), every dependent variable `x_i` has a pure power `x_i^{e_i}` in `LM(GB(J))`. *)
  fun checkNoetherPosition (bdg : budget) (fctx : 'a RingCtx.field_ctx)
        (origSpec : MPoly.ring_spec, gensJ : 'a MPoly.mpoly list, freeVars : int list)
        : ('a MPoly.mpoly list option, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val rCtx = #ring fctx
      val vars = #vars origSpec
      val n = Vector.length vars
      val d = List.length freeVars
      val k = n - d
      val depVars =
        List.filter (fn i => not (List.exists (fn u => u = i) freeVars))
          (List.tabulate (n, fn i => i))
      val perm = Vector.fromList (depVars @ freeVars)
      val permSpec : MPoly.ring_spec = {
        vars = Vector.tabulate (n, fn i => Vector.sub (vars, Vector.sub (perm, i)))
      }
      val permOrd =
        if k = 0 orelse d = 0 then GroebnerCtx.GrevLex
        else GroebnerCtx.Block (k, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
      val permRing : GroebnerCtx.ring = {spec = permSpec, order = permOrd}
      val gcPerm =
        List.mapPartial (fn g =>
          if MPoly.isZero g then NONE
          else SOME (GroebnerCtx.fromMPoly rCtx (permRing, permuteMPoly rCtx (permSpec, perm, g))))
          gensJ
    in
      case F4.groebner bdg F4.defaultOptions fctx (permRing, gcPerm) of
        MathError.Undetermined {reason, partial} =>
          MathError.Undetermined {reason = reason, partial = #partialBasis partial}
      | MathError.Decided st =>
          let
            val gb = #basis st
            val lms = List.mapPartial GroebnerCtx.leadMono gb
            (* Condition 1: no basis element lies in K[freeVars] alone *)
            fun hasDepVar (m : MPoly.mono) : bool =
              let fun go i = i < k andalso (Vector.sub (m, i) > 0 orelse go (i + 1)) in
                go 0
              end
            val freeIndep = List.all hasDepVar lms
            (* Condition 2: every dependent variable i in 0..k-1 has a pure power in lms *)
            fun hasPurePower v =
              List.exists (fn m =>
                case purePowerIdx m of
                  SOME (idx, e) => idx = v andalso e > 0
                | NONE => false) lms
            fun allDepIntegral v = v >= k orelse (hasPurePower v andalso allDepIntegral (v + 1))
          in
            if freeIndep andalso allDepIntegral 0 then
              let
                val intGens =
                  List.map (fn g => unpermuteMPoly rCtx (origSpec, perm, GroebnerCtx.toMPoly rCtx g)) gb
              in
                MathError.Decided (SOME intGens)
              end
            else
              MathError.Decided NONE
          end
    end

  fun matToLinTransform (rCtx : 'a RingCtx.ring_ctx)
        (sp : MPoly.ring_spec, mat : 'a MatCtx.mat) : 'a MPoly.mpoly vector =
    let
      val n = Vector.length (#vars sp)
    in
      Vector.tabulate (n, fn i =>
        let
          val row = Vector.sub (mat, i)
          val terms =
            Vector.foldli (fn (j, c, acc) =>
              if #isZero rCtx c then acc
              else (c, Vector.tabulate (n, fn k => if k = j then 1 else 0)) :: acc) [] row
        in
          MPoly.fromTerms rCtx (sp, terms)
        end)
    end

  fun noetherNormalization (bdg : budget) (rng0 : Random.gen, a : 'a alg)
        : ('a noether_norm * Random.gen, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("AffineAlg.noetherNormalization", bdg)
      val fctx = #fctx a
      val rCtx = #ring fctx
      val sp = #spec (#ring a)
      val n = Vector.length (#vars sp)
      val d = #dim a
      val idVec = Vector.tabulate (n, fn i => MPoly.var rCtx (sp, i))
      val gensOrig = List.map (GroebnerCtx.toMPoly rCtx) (#gb a)
      val allIdxs = Vector.tabulate (n, fn i => i)
    in
      if d <= 0 then
        MathError.Decided ({
          freeVars = [],
          transform = idVec,
          inverseTransform = idVec,
          integralGenerators = gensOrig
        }, rng0)
      else if d = n then
        MathError.Decided ({
          freeVars = List.tabulate (n, fn i => i),
          transform = idVec,
          inverseTransform = idVec,
          integralGenerators = []
        }, rng0)
      else
        let
          (* Step 1: Check if any maximal strongly independent set of size d is ALREADY in Noether position *)
          val ideal0 = PolyIdeal.fromGroebnerBasis (#ring a, #gb a)
          val maxIndepSets =
            case PolyIdeal.independentSets bdg fctx ideal0 of
              MathError.Decided sets => List.filter (fn u => List.length u = d) sets
            | MathError.Undetermined _ => [List.tabulate (d, fn j => n - d + j)]

          fun tryIdentity [] = MathError.Decided NONE
            | tryIdentity (u :: us) =
                (case checkNoetherPosition bdg fctx (sp, gensOrig, u) of
                   MathError.Undetermined uErr => MathError.Undetermined uErr
                 | MathError.Decided (SOME intGens) =>
                     MathError.Decided (SOME {
                       freeVars = u,
                       transform = idVec,
                       inverseTransform = idVec,
                       integralGenerators = intGens
                     })
                 | MathError.Decided NONE => tryIdentity us)

          val targetFree =
            case maxIndepSets of
              u :: _ => u
            | [] => List.tabulate (d, fn j => n - d + j)
          val targetDep =
            List.filter (fn i => not (List.exists (fn u => u = i) targetFree))
              (List.tabulate (n, fn i => i))
        in
          case tryIdentity maxIndepSets of
            MathError.Undetermined uErr => MathError.Undetermined uErr
          | MathError.Decided (SOME res) => MathError.Decided (res, rng0)
          | MathError.Decided NONE =>
              (* Step 2: Unit-diagonal shears `x_u |-> x_u + sum_{v in dep} c_{u,v} x_v`,
                 followed by general lower-triangular unit-diagonal linear shears `M in GL_n(K)` *)
              let
                fun tryMatrix (mat : 'a MatCtx.mat, freeVars : int list)
                      : ('a noether_norm option, 'a GroebnerCtx.poly list) MathError.decision =
                  case MatCtx.invOpt fctx mat of
                    NONE => MathError.Decided NONE
                  | SOME invMat =>
                      let
                        val tr = matToLinTransform rCtx (sp, mat)
                        val invTr = matToLinTransform rCtx (sp, invMat)
                        val gensJ = List.map (fn g => MPoly.substVec rCtx (g, allIdxs, tr)) gensOrig
                      in
                        case checkNoetherPosition bdg fctx (sp, gensJ, freeVars) of
                          MathError.Undetermined uErr => MathError.Undetermined uErr
                        | MathError.Decided (SOME intGens) =>
                            MathError.Decided (SOME {
                              freeVars = freeVars,
                              transform = tr,
                              inverseTransform = invTr,
                              integralGenerators = intGens
                            })
                        | MathError.Decided NONE => MathError.Decided NONE
                      end

                (* Try simple deterministic unit shears first: x_u |-> x_u + x_v *)
                fun simpleShearMat (scaleVal : int) : 'a MatCtx.mat =
                  let val c = #fromInt rCtx (IntInf.fromInt scaleVal) in
                    Vector.tabulate (n, fn i =>
                      let val isFreeI = List.exists (fn u => u = i) targetFree in
                        Vector.tabulate (n, fn j =>
                          if i = j then #one rCtx
                          else if isFreeI andalso List.exists (fn v => v = j) targetDep then c
                          else #zero rCtx)
                      end)
                  end

                fun drawSmallNonzero (rng : Random.gen, bound : int) : 'a * Random.gen =
                  let
                    val (raw, rng1) = Random.int (1, bound) rng
                    val (signB, rng2) = Random.bool rng1
                    val k = if signB then raw else ~raw
                    val c = #fromInt rCtx (IntInf.fromInt k)
                  in
                    if #isZero rCtx c then (#one rCtx, rng2) else (c, rng2)
                  end

                fun drawTriangularMat (rng : Random.gen, bound : int) : 'a MatCtx.mat * Random.gen =
                  let
                    val arr = Array.tabulate (n, fn i =>
                      Array.tabulate (n, fn j => if i = j then #one rCtx else #zero rCtx))
                    fun fillRows (i, rCur) =
                      if i >= n then rCur
                      else
                        let
                          fun fillCols (j, rC) =
                            if j >= i then rC
                            else
                              let val (c, rN) = drawSmallNonzero (rC, bound) in
                                Array.update (Array.sub (arr, i), j, c);
                                fillCols (j + 1, rN)
                              end
                        in
                          fillRows (i + 1, fillCols (0, rCur))
                        end
                    val rng' = fillRows (0, rng)
                    val mat = Vector.tabulate (n, fn i => Array.vector (Array.sub (arr, i)))
                  in
                    (mat, rng')
                  end

                val lastFree = List.tabulate (d, fn j => n - d + j)

                fun searchRandom (trial : int, rngCur : Random.gen)
                      : ('a noether_norm * Random.gen, 'a GroebnerCtx.poly list) MathError.decision =
                  if trial > 24 then
                    (* Nagata polynomial automorphism fallback (handles small finite fields like F_2!) *)
                    let
                      fun tryNagata (degShift : int) =
                        if degShift > 6 then
                          MathError.Undetermined {
                            reason = "Noether normalization search exceeded trial limit",
                            partial = #gb a
                          }
                        else
                          let
                            val tr =
                              Vector.tabulate (n, fn i =>
                                let
                                  val xi = MPoly.var rCtx (sp, i)
                                  val isFreeI = List.exists (fn u => u = i) targetFree
                                in
                                  if not isFreeI then xi
                                  else
                                    List.foldl (fn ((idxPos, v), acc) =>
                                      let
                                        val exp = degShift + idxPos + 1
                                        val xv = MPoly.pow rCtx (MPoly.var rCtx (sp, v), exp)
                                      in
                                        MPoly.add rCtx (acc, xv)
                                      end) xi
                                      (List.tabulate (List.length targetDep, fn p => (p, List.nth (targetDep, p))))
                                end)
                            val invTr =
                              Vector.tabulate (n, fn i =>
                                let
                                  val xi = MPoly.var rCtx (sp, i)
                                  val isFreeI = List.exists (fn u => u = i) targetFree
                                in
                                  if not isFreeI then xi
                                  else
                                    List.foldl (fn ((idxPos, v), acc) =>
                                      let
                                        val exp = degShift + idxPos + 1
                                        val xv = MPoly.pow rCtx (MPoly.var rCtx (sp, v), exp)
                                      in
                                        MPoly.sub rCtx (acc, xv)
                                      end) xi
                                      (List.tabulate (List.length targetDep, fn p => (p, List.nth (targetDep, p))))
                                end)
                            val gensJ = List.map (fn g => MPoly.substVec rCtx (g, allIdxs, tr)) gensOrig
                          in
                            case checkNoetherPosition bdg fctx (sp, gensJ, targetFree) of
                              MathError.Undetermined uErr => MathError.Undetermined uErr
                            | MathError.Decided (SOME intGens) =>
                                MathError.Decided ({
                                  freeVars = targetFree,
                                  transform = tr,
                                  inverseTransform = invTr,
                                  integralGenerators = intGens
                                }, rngCur)
                            | MathError.Decided NONE => tryNagata (degShift + 1)
                          end
                    in
                      tryNagata 1
                    end
                  else
                    let
                      val bound = Int.min (17, 2 + trial * 2)
                      val (mat, rngNext) =
                        if trial = 1 then (simpleShearMat 1, rngCur)
                        else drawTriangularMat (rngCur, bound)
                      val freeUse = if trial = 1 then targetFree else lastFree
                    in
                      case tryMatrix (mat, freeUse) of
                        MathError.Undetermined uErr => MathError.Undetermined uErr
                      | MathError.Decided (SOME res) => MathError.Decided (res, rngNext)
                      | MathError.Decided NONE => searchRandom (trial + 1, rngNext)
                    end
              in
                searchRandom (1, rng0)
              end
        end
    end

  (* ---- Algebraic Contexts (`RingCtx`, `AlgebraCtx`) and `MathMap.hom` ---- *)

  fun ringCtx (a : 'a alg) : 'a elt RingCtx.ring_ctx =
    let
      val fctx = #fctx a
      val rCtx = #ring fctx
      val varStr =
        String.concatWith ","
          (List.tabulate (Vector.length (#vars (#spec (#ring a))),
             fn i => Vector.sub (#vars (#spec (#ring a)), i)))
      val bdgDef : budget = {
        math = MathBudget.default,
        maxSPolys = 5000,
        maxMatrixRows = 4096,
        maxMatrixCols = 8192,
        maxNnz = 2000000,
        maxBasisSize = 256,
        maxDegree = 64,
        maxTerms = 20000
      }
    in
      {
        name = #name rCtx ^ "[" ^ varStr ^ "]/I",
        isCommutative = true,
        characteristic = #characteristic rCtx,
        zero = zero a,
        one = one a,
        isZero = fn x => isZero (a, x),
        equal = fn (x, y) => equal (a, x, y),
        compare = fn (x, y) => MPoly.compare rCtx (lift x, lift y),
        toString = fn x => toString (a, x),
        add = fn (x, y) => add (a, x, y),
        sub = fn (x, y) => sub (a, x, y),
        neg = fn x => neg (a, x),
        mul = fn (x, y) => mul (a, x, y),
        fromInt = fn k =>
          fromMPoly (a, MPoly.const rCtx (#spec (#ring a), #fromInt rCtx k)),
        invOpt = fn x => invOpt bdgDef (a, x)
      }
    end

  fun algebraCtx (a : 'a alg) : ('a, 'a elt) RingCtx.algebra_ctx =
    let
      val fctx = #fctx a
      val rCtx = #ring fctx
      val aRing = ringCtx a
      val modCtx : ('a, 'a elt) RingCtx.module_ctx = {
        name = #name aRing,
        ring = rCtx,
        zero = zero a,
        isZero = fn x => isZero (a, x),
        equal = fn (x, y) => equal (a, x, y),
        compare = #compare aRing,
        toString = fn x => toString (a, x),
        add = fn (x, y) => add (a, x, y),
        sub = fn (x, y) => sub (a, x, y),
        neg = fn x => neg (a, x),
        scale = fn (c, x) => scale (a, c, x),
        isFree = isFiniteDimensional a,
        rankOpt = Option.map List.length (#stdMonosOpt a)
      }
    in
      {
        moduleCtx = modCtx,
        oneOpt = SOME (one a),
        mul = fn (x, y) => mul (a, x, y),
        isAssociative = true,
        isCommutative = true,
        dimOpt = Option.map List.length (#stdMonosOpt a)
      }
    end

  fun evalInAlg (dst : 'a alg, images : 'a elt vector, p : 'a GroebnerCtx.poly) : 'a elt =
    let
      fun powDst (b : 'a elt, e : int) : 'a elt =
        let
          fun go (base, k, acc) =
            if k = 0 then acc
            else
              let val acc' = if k mod 2 = 1 then mul (dst, acc, base) else acc in
                if k = 1 then acc' else go (mul (dst, base, base), k div 2, acc')
              end
        in
          go (b, e, one dst)
        end
    in
      List.foldl (fn ((c, m), acc) =>
        let
          val termVal =
            Vector.foldli (fn (i, e, tAcc) =>
              if e = 0 then tAcc
              else mul (dst, tAcc, powDst (Vector.sub (images, i), e)))
              (scale (dst, c, one dst)) m
        in
          add (dst, acc, termVal)
        end) (zero dst) (GroebnerCtx.toTerms p)
    end

  fun validateHomImages (oper : string, src : 'a alg, dst : 'a alg, images : 'a elt vector) : unit =
    let
      val nSrc = Vector.length (#vars (#spec (#ring src)))
      val () =
        if Vector.length images = nSrc then ()
        else MathError.raiseError (MathError.DimensionMismatch, oper,
               "number of image elements must equal number of variables in source algebra")
      val () =
        Vector.app (fn img => requireSameAlgRing (oper, dst, img)) images
      val valid =
        List.all (fn g => isZero (dst, evalInAlg (dst, images, g))) (#gb src)
    in
      if valid then ()
      else MathError.raiseError (MathError.Domain, oper,
             "images do not satisfy defining relations of source algebra")
    end

  fun hom (src : 'a alg, dst : 'a alg, images : 'a elt vector) : ('a elt, 'a elt) MathMap.hom =
    let
      val () = validateHomImages ("AffineAlg.hom", src, dst, images)
      val srcName = #name (ringCtx src)
      val dstName = #name (ringCtx dst)
      val m = MathMap.totalMap {
        domainName = srcName,
        codomainName = dstName,
        apply = fn x =>
          (requireSameAlgRing ("AffineAlg.hom.apply", src, x);
           evalInAlg (dst, images, x)),
        preimageOpt = NONE
      }
    in
      MathMap.makeHom {
        kind = MathMap.AlgebraHom,
        map = m,
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = NONE
      }
    end

  fun kernel (bdg : budget) (src : 'a alg, dst : 'a alg, images : 'a elt vector)
        : ('a MPoly.mpoly list, 'a GroebnerCtx.poly list) MathError.decision =
    let
      val () = validateBudget ("AffineAlg.kernel", bdg)
      val () = validateHomImages ("AffineAlg.kernel", src, dst, images)
      val fctx = #fctx src
      val rCtx = #ring fctx
      val srcSpec = #spec (#ring src)
      val dstSpec = #spec (#ring dst)
      val n = Vector.length (#vars srcSpec)
      val m = Vector.length (#vars dstSpec)
      (* Graph elimination ring K[y_0..y_{m-1}, x_0..x_{n-1}] with Block(m, GrevLex, GrevLex) *)
      val yNames = List.tabulate (m, fn j => "y_" ^ Int.toString j)
      val xNames = List.tabulate (n, fn i => "x_" ^ Int.toString i)
      val graphSpec : MPoly.ring_spec = {vars = Vector.fromList (yNames @ xNames)}
      val graphOrd =
        if m = 0 orelse n = 0 then GroebnerCtx.GrevLex
        else GroebnerCtx.Block (m, GroebnerCtx.GrevLex, GroebnerCtx.GrevLex)
      val graphRing : GroebnerCtx.ring = {spec = graphSpec, order = graphOrd}

      fun liftY (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
        GroebnerCtx.fromTerms rCtx (graphRing,
          List.map (fn (c, mn) =>
            (c, Vector.tabulate (m + n, fn idx => if idx < m then Vector.sub (mn, idx) else 0)))
            (GroebnerCtx.toTerms p))

      fun liftX (p : 'a GroebnerCtx.poly) : 'a GroebnerCtx.poly =
        GroebnerCtx.fromTerms rCtx (graphRing,
          List.map (fn (c, mn) =>
            (c, Vector.tabulate (m + n, fn idx => if idx < m then 0 else Vector.sub (mn, idx - m))))
            (GroebnerCtx.toTerms p))

      val graphRels =
        List.tabulate (n, fn i =>
          let
            val xi =
              GroebnerCtx.fromTerms rCtx (graphRing,
                [(#one rCtx, Vector.tabulate (m + n, fn idx => if idx = m + i then 1 else 0))])
            val hi = liftY (Vector.sub (images, i))
          in
            GroebnerCtx.sub rCtx (xi, hi)
          end)
      val allGens = List.map liftY (#gb dst) @ List.map liftX (#gb src) @ graphRels
    in
      case F4.groebner bdg F4.defaultOptions fctx (graphRing, allGens) of
        MathError.Undetermined {reason, partial} =>
          MathError.Undetermined {reason = reason, partial = #partialBasis partial}
      | MathError.Decided st =>
          let
            fun noYVars (mn : MPoly.mono) : bool =
              let fun go j = j >= m orelse (Vector.sub (mn, j) = 0 andalso go (j + 1)) in
                go 0
              end
            val kerPolys =
              List.mapPartial (fn g =>
                let val terms = GroebnerCtx.toTerms g in
                  if List.all (fn (_, mn) => noYVars mn) terms then
                    let
                      val xTerms =
                        List.map (fn (c, mn) =>
                          (c, Vector.tabulate (n, fn i => Vector.sub (mn, m + i)))) terms
                      val gx = GroebnerCtx.fromTerms rCtx (#ring src, xTerms)
                      val nf = GroebnerCtx.normalFormField fctx (gx, #gb src)
                    in
                      if GroebnerCtx.isZero nf then NONE
                      else SOME (GroebnerCtx.toMPoly rCtx nf)
                    end
                  else NONE
                end) (#basis st)
          in
            MathError.Decided kerPolys
          end
    end
end
