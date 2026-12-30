(* Quaternion algebras `(a, b)_K` (char <> 2) and Artin-Schreier `[a, b)_K`
   (char = 2) over `Q`, number fields `K`, and rational function fields `K(t)`:
   Hilbert symbols, ramified places, explicit matrix-ring splitting, maximal
   and Eichler orders (`ModDed` pseudomatrices over `O_K` and `K[t]` HNF),
   Kirschmer-Voight `p`-neighbor left ideal classes, Eichler mass formula,
   definite unit groups, theta series, and norm conics (Magma V2.30 H95).

   Implements: QUAT_ALG *)

structure QuatAlg :> QUAT_ALG =
struct
  structure R = Rational

  (* ---- Shared integer, rational, and finite-field utilities ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    FactorInt.gcd (a, b)

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    FactorInt.lcm (a, b)

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun invMod (oper : string, a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val x = modPos (a, m)
      val {g, u, ...} = FactorInt.gcdExt (x, m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, oper, "element not invertible modulo modulus")
      else modPos (u, m)
    end

  fun exactSqrtInf (oper : string, n : IntInf.int) : IntInf.int =
    if IntInf.< (n, zeroI) then
      MathError.raiseError (MathError.Domain, oper, "negative discriminant square")
    else if n = zeroI then zeroI
    else
      let
        fun newton x =
          let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI) in
            if IntInf.>= (y, x) then x else newton y
          end
        val s = newton n
      in
        if IntInf.* (s, s) = n then s
        else MathError.raiseError (MathError.Domain, oper, "discriminant determinant is not a square")
      end

  fun isRatSquare (r : R.t) : R.t option =
    if R.<= (r, R.zero) then NONE
    else
      let
        val n = R.num r
        val d = R.den r
        fun sqrtOpt k =
          let
            fun newton x =
              let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (k, x)), twoI) in
                if IntInf.>= (y, x) then x else newton y
              end
            val s = newton k
          in
            if IntInf.* (s, s) = k then SOME s else NONE
          end
      in
        case (sqrtOpt n, sqrtOpt d) of
          (SOME sn, SOME sd) => SOME (R.make (sn, sd))
        | _ => NONE
      end

  fun ratToFp (oper : string, p : IntInf.int, r : R.t) : IntInf.int =
    let
      val n = modPos (R.num r, p)
      val d = modPos (R.den r, p)
    in
      if d = zeroI then
        MathError.raiseError (MathError.DivByZero, oper, "denominator divisible by prime")
      else if d = oneI then n
      else modPos (IntInf.* (n, invMod (oper, d, p)), p)
    end

  fun mkFpFiniteFieldCtx (p : IntInf.int) : IntInf.int RingCtx.finite_field_ctx =
    let
      val ring : IntInf.int RingCtx.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => modPos (x, p) = zeroI,
        equal = fn (a, b) => modPos (IntInf.- (a, b), p) = zeroI,
        compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
        toString = IntInf.toString,
        add = fn (a, b) => modPos (IntInf.+ (a, b), p),
        sub = fn (a, b) => modPos (IntInf.- (a, b), p),
        neg = fn a => modPos (IntInf.~ a, p),
        mul = fn (a, b) => modPos (IntInf.* (a, b), p),
        fromInt = fn a => modPos (a, p),
        invOpt = fn a =>
          let val x = modPos (a, p) in
            if x = zeroI then NONE else SOME (invMod ("QuatAlg.Fp", x, p))
          end
      }
      val field : IntInf.int RingCtx.field_ctx = {
        ring = ring,
        inv = fn a => invMod ("QuatAlg.Fp.inv", a, p),
        divF = fn (a, b) => modPos (IntInf.* (a, invMod ("QuatAlg.Fp.divF", b, p)), p),
        fromRational = fn r => ratToFp ("QuatAlg.Fp.fromRational", p, r)
      }
      val prim : IntInf.int =
        if p = twoI then oneI
        else
          let
            val pm1 = IntInf.- (p, oneI)
            val qFacs = List.map #1 (#factors (FactorInt.factorInt pm1))
            fun powM (base, e, acc) =
              if e <= zeroI then acc
              else
                let val acc' = if IntInf.rem (e, twoI) = oneI then modPos (IntInf.* (acc, base), p) else acc in
                  if e = oneI then acc'
                  else powM (modPos (IntInf.* (base, base), p), IntInf.quot (e, twoI), acc')
                end
            fun search g =
              if List.all (fn q => powM (g, IntInf.quot (pm1, q), oneI) <> oneI) qFacs then g
              else search (IntInf.+ (g, oneI))
          in
            search twoI
          end
    in
      {
        field = field,
        prime = p,
        degree = 1,
        order = p,
        primRoot = prim,
        frobenius = fn (x, _) => modPos (x, p)
      }
    end

  fun sortUniqueInf (xs : IntInf.int list) : IntInf.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            case IntInf.compare (x, y) of
              LESS => x :: y :: ys
            | EQUAL => y :: ys
            | GREATER => y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun sortUniqueInt (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            case Int.compare (x, y) of
              LESS => x :: y :: ys
            | EQUAL => y :: ys
            | GREATER => y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun crtPair (a1 : IntInf.int, m1 : IntInf.int, a2 : IntInf.int, m2 : IntInf.int)
        : IntInf.int * IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (m1, m2)
      val m = IntInf.* (IntInf.quot (m1, g), m2)
      val diff = IntInf.quot (IntInf.- (a2, a1), g)
      val k = modPos (IntInf.* (diff, u), IntInf.quot (m2, g))
    in
      (modPos (IntInf.+ (a1, IntInf.* (m1, k)), m), m)
    end

  (* ---- Polymorphic 4-dim residue algebra analyzer over any finite field ---- *)

  datatype 'k residue_class =
      ResMatrix of 'k vector * 'k vector    (* A ~= M_2(kappa); returns (E_11, E_12) *)
    | ResSplit2 of 'k vector                (* A/J ~= kappa x kappa; returns idempotent e mod J *)
    | ResField2                             (* A/J ~= kappa_2 (quadratic field) *)
    | ResLocal1                             (* A/J ~= kappa (dim 1) *)

  type 'k residue_analysis = {
    radical : 'k vector vector,
    classification : 'k residue_class
  }

  fun analyzeResidue4 (ffCtx : 'k RingCtx.finite_field_ctx)
        {oneVec : 'k vector,
         mulA : 'k vector * 'k vector -> 'k vector,
         trdA : 'k vector -> 'k,
         nrdA : 'k vector -> 'k,
         trdPair : 'k vector * 'k vector -> 'k} : 'k residue_analysis =
    let
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val zeroK = #zero rctx
      val oneK = #one rctx
      val isZeroK = #isZero rctx
      val addK = #add rctx
      val subK = #sub rctx
      val negK = #neg rctx
      val mulK = #mul rctx
      val invK = #inv fctx

      fun stdBasis (idx : int) : 'k vector =
        Vector.tabulate (4, fn j => if j = idx then oneK else zeroK)

      fun vecAdd (u : 'k vector, v : 'k vector) : 'k vector =
        Vector.tabulate (4, fn i => addK (Vector.sub (u, i), Vector.sub (v, i)))

      fun vecSub (u : 'k vector, v : 'k vector) : 'k vector =
        Vector.tabulate (4, fn i => subK (Vector.sub (u, i), Vector.sub (v, i)))

      fun vecScale (c : 'k, u : 'k vector) : 'k vector =
        Vector.map (fn x => mulK (c, x)) u

      fun vecIsZero (u : 'k vector) : bool =
        Vector.all isZeroK u

      val stdVecs = Vector.tabulate (4, stdBasis)

      (* 1. Trace radical K = {x : trd(x * b_j) = 0 for all j} *)
      val trMat = Vector.tabulate (4, fn i =>
        Vector.tabulate (4, fn j => trdPair (Vector.sub (stdVecs, i), Vector.sub (stdVecs, j))))
      val kBasis = MatCtx.ker fctx trMat

      (* 2. Exact Jacobson radical J = {x in K : nrd(x) = 0} *)
      val jBasis =
        if Vector.length kBasis = 0 then kBasis
        else if #prime ffCtx <> twoI then kBasis
        else
          let
            val degF = #degree ffCtx
            val nrdCol = Vector.map (fn row =>
              let
                val nv = nrdA row
                val rt = if degF <= 1 then nv else #frobenius ffCtx (nv, degF - 1)
              in
                Vector.fromList [rt]
              end) kBasis
            val kerN = MatCtx.ker fctx nrdCol
          in
            if Vector.length kerN = 0 then Vector.fromList []
            else MatCtx.mul rctx (kerN, kBasis)
          end

      val dJ = Vector.length jBasis

      fun charPolyA (x : 'k vector) : 'k PolyCtx.poly =
        PolyCtx.normalize rctx (Vector.fromList [nrdA x, negK (trdA x), oneK])

      fun trySplitElement (x : 'k vector) : 'k vector option =
        let
          val cp = charPolyA x
          val roots = PolyCtx.rootsFiniteField ffCtx cp
        in
          case roots of
            (r1, _) :: (r2, _) :: _ =>
              let val diff = subK (r1, r2) in
                if isZeroK diff then NONE
                else SOME (vecScale (invK diff, vecSub (x, vecScale (r2, oneVec))))
              end
          | _ => NONE
        end

      fun idempotentFromZeroDivisor (z : 'k vector) : 'k vector option =
        let
          val tz = trdA z
        in
          if not (isZeroK tz) then SOME (vecScale (invK tz, z))
          else
            let
              fun scan s =
                if s >= 4 then NONE
                else
                  let
                    val w = mulA (z, Vector.sub (stdVecs, s))
                    val tw = trdA w
                  in
                    if not (isZeroK tw) then SOME (vecScale (invK tw, w))
                    else scan (s + 1)
                  end
            in
              scan 0
            end
        end

      fun findMatrixIdempotent () : 'k vector =
        let
          val cands =
            [Vector.sub (stdVecs, 0), Vector.sub (stdVecs, 1),
             Vector.sub (stdVecs, 2), Vector.sub (stdVecs, 3),
             vecAdd (Vector.sub (stdVecs, 0), Vector.sub (stdVecs, 1)),
             vecAdd (Vector.sub (stdVecs, 0), Vector.sub (stdVecs, 2)),
             vecAdd (Vector.sub (stdVecs, 0), Vector.sub (stdVecs, 3)),
             vecAdd (Vector.sub (stdVecs, 1), Vector.sub (stdVecs, 2)),
             vecAdd (Vector.sub (stdVecs, 1), Vector.sub (stdVecs, 3)),
             vecAdd (Vector.sub (stdVecs, 2), Vector.sub (stdVecs, 3))]
          fun tryDirect [] = NONE
            | tryDirect (x :: xs) =
                if vecIsZero x then tryDirect xs
                else if isZeroK (nrdA x) then
                  (case idempotentFromZeroDivisor x of
                     SOME e => SOME e
                   | NONE => tryDirect xs)
                else
                  (case trySplitElement x of
                     SOME e => SOME e
                   | NONE => tryDirect xs)
        in
          case tryDirect cands of
            SOME e => e
          | NONE =>
              let
                (* Every basis element not in kappa*1 generates kappa_2: pick one *)
                fun isScalar x =
                  let
                    val mat = Vector.fromList [oneVec, x]
                  in
                    MatCtx.rank fctx mat <= 1
                  end
                fun pickV1 i =
                  if i >= 4 then
                    MathError.raiseError (MathError.Singular, "QuatAlg.analyzeResidue4",
                      "failed to find non-scalar element in M_2(kappa)")
                  else
                    let val v = Vector.sub (stdVecs, i) in
                      if isScalar v then pickV1 (i + 1) else v
                    end
                val v1 = pickV1 0
                val t1 = trdA v1
                val n1 = nrdA v1
                val v1Bar = vecSub (vecScale (t1, oneVec), v1)
                (* Solve x * v1 - v1Bar * x = 0 for left row vector x *)
                val antiMat = Vector.tabulate (4, fn r =>
                  let
                    val br = Vector.sub (stdVecs, r)
                    val diff = vecSub (mulA (br, v1), mulA (v1Bar, br))
                  in
                    diff
                  end)
                val antiKer = MatCtx.ker fctx antiMat
                val v2 = Vector.sub (antiKer, 0)
                val beta = nrdA v2
              in
                if isZeroK beta then
                  case idempotentFromZeroDivisor v2 of
                    SOME e => e
                  | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.analyzeResidue4",
                              "unexpected degenerate zero divisor")
                else
                  let
                    val prim = #primRoot ffCtx
                    val ord = #order ffCtx
                    fun searchC1 (c1 : 'k, step : int) : 'k vector =
                      if IntInf.fromInt step > ord then
                        MathError.raiseError (MathError.Singular, "QuatAlg.analyzeResidue4",
                          "norm equation search failed over finite field")
                      else
                        let
                          val bCoef = mulK (t1, c1)
                          val cCoef = addK (mulK (n1, mulK (c1, c1)), beta)
                          val qPoly = PolyCtx.normalize rctx (Vector.fromList [cCoef, bCoef, oneK])
                          val rts = PolyCtx.rootsFiniteField ffCtx qPoly
                        in
                          case rts of
                            (c0, _) :: _ =>
                              let
                                val y = vecAdd (vecAdd (vecScale (c0, oneVec), vecScale (c1, v1)), v2)
                              in
                                case idempotentFromZeroDivisor y of
                                  SOME e => e
                                | NONE =>
                                    let val nextC1 = if step = 0 then oneK else mulK (c1, prim) in
                                      searchC1 (nextC1, step + 1)
                                    end
                              end
                          | [] =>
                              let val nextC1 = if step = 0 then oneK else mulK (c1, prim) in
                                searchC1 (nextC1, step + 1)
                              end
                        end
                  in
                    searchC1 (zeroK, 0)
                  end
              end
        end

      fun findE12 (e11 : 'k vector) : 'k vector =
        let
          val e22 = vecSub (oneVec, e11)
          fun scan s =
            if s >= 4 then
              MathError.raiseError (MathError.Singular, "QuatAlg.analyzeResidue4",
                "failed to find E_12 in M_2(kappa)")
            else
              let val m = mulA (mulA (e11, Vector.sub (stdVecs, s)), e22) in
                if not (vecIsZero m) then m else scan (s + 1)
              end
        in
          scan 0
        end

      val cls =
        if dJ = 0 then
          let
            val e11 = findMatrixIdempotent ()
            val e12 = findE12 e11
          in
            ResMatrix (e11, e12)
          end
        else if dJ = 3 then ResLocal1
        else if dJ = 2 then
          let
            val spanMat = Vector.fromList (oneVec :: List.tabulate (dJ, fn i => Vector.sub (jBasis, i)))
            val baseRank = MatCtx.rank fctx spanMat
            fun pickOutside i =
              if i >= 4 then
                MathError.raiseError (MathError.Singular, "QuatAlg.analyzeResidue4",
                  "failed to find generator of A / J")
              else
                let
                  val v = Vector.sub (stdVecs, i)
                  val testMat = Vector.fromList (v :: oneVec :: List.tabulate (dJ, fn k => Vector.sub (jBasis, k)))
                in
                  if MatCtx.rank fctx testMat > baseRank then v else pickOutside (i + 1)
                end
            val x = pickOutside 0
          in
            case trySplitElement x of
              SOME e => ResSplit2 e
            | NONE => ResField2
          end
        else ResLocal1
    in
      {radical = jBasis, classification = cls}
    end

  (* ===================================================================== *)
  (* ==== Section 1: Quaternion Algebras, Orders & Ideals over Q      ==== *)
  (* ===================================================================== *)

  datatype q_place =
      FiniteQ of IntInf.int
    | InfQ

  datatype elt_q = EltQ of R.t * R.t * R.t * R.t

  type quat_q = {
    a : R.t,
    b : R.t,
    ramPrimes : IntInf.int list,
    ramInf : bool,
    disc : IntInf.int
  }

  type matrix_iso_q = {
    toMatrix : elt_q -> RatMat.t,
    fromMatrix : RatMat.t -> elt_q
  }

  type order_q = {
    alg : quat_q,
    hnf : IntMat.t,
    denom : IntInf.int
  }

  type ideal_q = {
    alg : quat_q,
    hnf : IntMat.t,
    denom : IntInf.int
  }

  fun sameQuatQ (q1 : quat_q, q2 : quat_q) : bool =
    #a q1 = #a q2 andalso #b q1 = #b q2

  fun checkSameQuatQ (oper : string, q1 : quat_q, q2 : quat_q) : unit =
    if sameQuatQ (q1, q2) then ()
    else MathError.raiseError (MathError.RingMismatch, oper,
           "orders or ideals belong to different quaternion algebras")

  fun hilbertSymbolQ (a : R.t, b : R.t, pl : q_place) : int =
    if R.isZero a orelse R.isZero b then
      MathError.raiseError (MathError.Domain, "QuatAlg.hilbertSymbolQ",
        "Hilbert symbol arguments must be nonzero")
    else
      case pl of
        InfQ => ArithFn.hilbert (a, b, NONE)
      | FiniteQ p => ArithFn.hilbert (a, b, SOME p)

  fun fromHilbertQ (a : R.t, b : R.t) : quat_q =
    if R.isZero a orelse R.isZero b then
      MathError.raiseError (MathError.Domain, "QuatAlg.fromHilbertQ",
        "Hilbert symbol parameters must be nonzero")
    else
      let
        val prod = IntInf.* (twoI,
          IntInf.* (IntInf.* (IntInf.abs (R.num a), R.den a),
                    IntInf.* (IntInf.abs (R.num b), R.den b)))
        val candPrimes = List.map #1 (#factors (FactorInt.factorInt prod))
        val ramPs = sortUniqueInf (List.filter (fn p => ArithFn.hilbert (a, b, SOME p) < 0) candPrimes)
        val ramInf = ArithFn.hilbert (a, b, NONE) < 0
        val disc = List.foldl IntInf.* oneI ramPs
      in
        {a = a, b = b, ramPrimes = ramPs, ramInf = ramInf, disc = disc}
      end

  fun fromDiscQ (ramPrimesRaw : IntInf.int list, ramInf : bool) : quat_q =
    let
      val () = List.app (fn p =>
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "QuatAlg.fromDiscQ",
            "ramified finite place must be prime")
        else ()) ramPrimesRaw
      val ramPs = sortUniqueInf ramPrimesRaw
      val () =
        if List.length ramPs <> List.length ramPrimesRaw then
          MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscQ",
            "ramified primes must be distinct")
        else ()
      val totalCount = List.length ramPs + (if ramInf then 1 else 0)
      val () =
        if totalCount mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscQ",
            "total number of ramified places must be even (Hilbert reciprocity)")
        else ()
    in
      if List.null ramPs andalso not ramInf then
        fromHilbertQ (R.one, R.one)
      else if ramInf andalso ramPs = [twoI] then
        fromHilbertQ (R.fromInt ~1, R.fromInt ~1)
      else
        let
          val disc = List.foldl IntInf.* oneI ramPs
          val ram2 = List.exists (fn p => p = twoI) ramPs
          val oddPs = List.filter (fn p => p <> twoI) ramPs
          val aInt = if ramInf then IntInf.~ disc else disc
          val aRat = R.fromIntInf aInt
          fun checkCandidate (bInt : IntInf.int) : quat_q option =
            if bInt = zeroI then NONE
            else
              let val q = fromHilbertQ (aRat, R.fromIntInf bInt) in
                if #ramPrimes q = ramPs andalso #ramInf q = ramInf then SOME q
                else NONE
              end
        in
          case checkCandidate (IntInf.fromInt ~1) of
            SOME q => q
          | NONE =>
              let
                val target2 = if ram2 then ~1 else 1
                fun findMod8 [] =
                      MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscQ",
                        "failed to match 2-adic Hilbert symbol")
                  | findMod8 (c :: cs) =
                      if ArithFn.hilbert (aRat, R.fromInt c, SOME twoI) = target2
                      then IntInf.fromInt c
                      else findMod8 cs
                val bMod8 = findMod8 [1, 3, 5, 7]
                fun smallestNonResidue (p : IntInf.int) : IntInf.int =
                  let
                    fun go n =
                      if ArithFn.kronecker (n, p) = ~1 then n
                      else go (IntInf.+ (n, oneI))
                  in
                    go twoI
                  end
                val (b0, modM) = List.foldl (fn (p, (rAcc, mAcc)) =>
                  crtPair (rAcc, mAcc, smallestNonResidue p, p)) (bMod8, IntInf.fromInt 8) oddPs
                fun searchPrime (qCand : IntInf.int) : quat_q =
                  if Prime.isPrime qCand then
                    let
                      val bInt = if ramInf then IntInf.~ qCand else qCand
                      val q = fromHilbertQ (aRat, R.fromIntInf bInt)
                    in
                      if #ramPrimes q = ramPs andalso #ramInf q = ramInf then q
                      else searchPrime (IntInf.+ (qCand, modM))
                    end
                  else searchPrime (IntInf.+ (qCand, modM))
                val startQ =
                  let
                    val r0 = if ramInf then modPos (IntInf.~ b0, modM) else modPos (b0, modM)
                  in
                    if r0 = zeroI then modM else r0
                  end
              in
                searchPrime startQ
              end
        end
    end

  fun paramsQ (alg : quat_q) : R.t * R.t = (#a alg, #b alg)
  fun zeroQ (_ : quat_q) : elt_q = EltQ (R.zero, R.zero, R.zero, R.zero)
  fun oneQ (_ : quat_q) : elt_q = EltQ (R.one, R.zero, R.zero, R.zero)
  fun iGenQ (_ : quat_q) : elt_q = EltQ (R.zero, R.one, R.zero, R.zero)
  fun jGenQ (_ : quat_q) : elt_q = EltQ (R.zero, R.zero, R.one, R.zero)
  fun kGenQ (_ : quat_q) : elt_q = EltQ (R.zero, R.zero, R.zero, R.one)
  fun fromBaseQ (_ : quat_q, c : R.t) : elt_q = EltQ (c, R.zero, R.zero, R.zero)
  fun fromCoordsQ (x0, x1, x2, x3) : elt_q = EltQ (x0, x1, x2, x3)
  fun toCoordsQ (EltQ (x0, x1, x2, x3)) = (x0, x1, x2, x3)

  fun eltQToVec (EltQ (x0, x1, x2, x3)) : R.t vector =
    Vector.fromList [x0, x1, x2, x3]

  fun vecToEltQ (v : R.t vector) : elt_q =
    EltQ (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))

  fun addQ (_ : quat_q, EltQ (x0, x1, x2, x3), EltQ (y0, y1, y2, y3)) : elt_q =
    EltQ (R.+ (x0, y0), R.+ (x1, y1), R.+ (x2, y2), R.+ (x3, y3))

  fun subQ (_ : quat_q, EltQ (x0, x1, x2, x3), EltQ (y0, y1, y2, y3)) : elt_q =
    EltQ (R.- (x0, y0), R.- (x1, y1), R.- (x2, y2), R.- (x3, y3))

  fun negQ (_ : quat_q, EltQ (x0, x1, x2, x3)) : elt_q =
    EltQ (R.~ x0, R.~ x1, R.~ x2, R.~ x3)

  fun scaleQ (_ : quat_q, c : R.t, EltQ (x0, x1, x2, x3)) : elt_q =
    EltQ (R.* (c, x0), R.* (c, x1), R.* (c, x2), R.* (c, x3))

  fun mulQ (alg : quat_q, EltQ (x0, x1, x2, x3), EltQ (y0, y1, y2, y3)) : elt_q =
    let
      val a = #a alg
      val b = #b alg
      val ab = R.* (a, b)
      val z0 = R.- (R.+ (R.+ (R.* (x0, y0), R.* (a, R.* (x1, y1))), R.* (b, R.* (x2, y2))),
                    R.* (ab, R.* (x3, y3)))
      val z1 = R.+ (R.- (R.+ (R.* (x0, y1), R.* (x1, y0)), R.* (b, R.* (x2, y3))),
                    R.* (b, R.* (x3, y2)))
      val z2 = R.- (R.+ (R.+ (R.* (x0, y2), R.* (x2, y0)), R.* (a, R.* (x1, y3))),
                    R.* (a, R.* (x3, y1)))
      val z3 = R.- (R.+ (R.+ (R.* (x0, y3), R.* (x3, y0)), R.* (x1, y2)),
                    R.* (x2, y1))
    in
      EltQ (z0, z1, z2, z3)
    end

  fun sqrQ (alg : quat_q, x : elt_q) : elt_q = mulQ (alg, x, x)

  fun traceQ (_ : quat_q, EltQ (x0, _, _, _)) : R.t = R.+ (x0, x0)

  fun normQ (alg : quat_q, EltQ (x0, x1, x2, x3)) : R.t =
    let
      val a = #a alg
      val b = #b alg
    in
      R.+ (R.- (R.- (R.* (x0, x0), R.* (a, R.* (x1, x1))), R.* (b, R.* (x2, x2))),
           R.* (R.* (a, b), R.* (x3, x3)))
    end

  fun conjugateQ (_ : quat_q, EltQ (x0, x1, x2, x3)) : elt_q =
    EltQ (x0, R.~ x1, R.~ x2, R.~ x3)

  fun charPolyQ (alg : quat_q, x : elt_q) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList [normQ (alg, x), R.~ (traceQ (alg, x)), R.one])

  fun invOptQ (alg : quat_q, x : elt_q) : elt_q option =
    let val n = normQ (alg, x) in
      if R.isZero n then NONE
      else SOME (scaleQ (alg, R.inv n, conjugateQ (alg, x)))
    end

  fun powQ (alg : quat_q, x : elt_q, n : IntInf.int) : elt_q =
    if n = zeroI then oneQ alg
    else if IntInf.< (n, zeroI) then
      (case invOptQ (alg, x) of
         NONE => MathError.raiseError (MathError.DivByZero, "QuatAlg.powQ", "element not invertible")
       | SOME xInv => powQ (alg, xInv, IntInf.~ n))
    else
      let
        fun go (base, e, acc) =
          if e <= zeroI then acc
          else
            let val acc' = if IntInf.rem (e, twoI) = oneI then mulQ (alg, acc, base) else acc in
              if e = oneI then acc'
              else go (sqrQ (alg, base), IntInf.quot (e, twoI), acc')
            end
      in
        go (x, n, oneQ alg)
      end

  fun ramifiedPlacesQ (alg : quat_q) : q_place list =
    List.map FiniteQ (#ramPrimes alg) @ (if #ramInf alg then [InfQ] else [])

  fun discriminantQ (alg : quat_q) : IntInf.int = #disc alg
  fun isDefiniteQ (alg : quat_q) : bool = #ramInf alg
  fun isSplitQ (alg : quat_q) : bool = List.null (#ramPrimes alg) andalso not (#ramInf alg)

  fun normSpaceQ (alg : quat_q) : RatMat.t =
    let
      val a = #a alg
      val b = #b alg
    in
      RatMat.fromRows (Vector.fromList [
        Vector.fromList [R.one, R.zero, R.zero, R.zero],
        Vector.fromList [R.zero, R.~ a, R.zero, R.zero],
        Vector.fromList [R.zero, R.zero, R.~ b, R.zero],
        Vector.fromList [R.zero, R.zero, R.zero, R.* (a, b)]
      ])
    end

  fun normConicQ (alg : quat_q) : RatMat.t =
    let
      val a = #a alg
      val b = #b alg
    in
      RatMat.fromRows (Vector.fromList [
        Vector.fromList [a, R.zero, R.zero],
        Vector.fromList [R.zero, b, R.zero],
        Vector.fromList [R.zero, R.zero, R.~ (R.* (a, b))]
      ])
    end

  fun toCsAlgQ (alg : quat_q) : CsAlg.t =
    let
      val kQ = Nf.init {poly = IntPoly.fromDescCoeffs [oneI, zeroI], prec = 64, partialMaxOrder = false}
      val aNf = Nf.algToBasis (kQ, RatPoly.const (#a alg))
      val bNf = Nf.algToBasis (kQ, RatPoly.const (#b alg))
    in
      CsAlg.initQuaternion {center = kQ, a = aNf, b = bNf, maxOrder = true}
    end

  fun isMatrixRingQ (alg : quat_q) : matrix_iso_q option =
    if not (isSplitQ alg) then NONE
    else
      let
        val a = #a alg
        val b = #b alg
        fun mkMat (m00, m01, m10, m11) =
          RatMat.fromRows (Vector.fromList [
            Vector.fromList [m00, m01],
            Vector.fromList [m10, m11]
          ])
        val (img1, imgI, imgJ, imgK) =
          case isRatSquare a of
            SOME s =>
              (mkMat (R.one, R.zero, R.zero, R.one),
               mkMat (s, R.zero, R.zero, R.~ s),
               mkMat (R.zero, b, R.one, R.zero),
               mkMat (R.zero, R.* (s, b), R.~ s, R.zero))
          | NONE =>
              (case isRatSquare b of
                 SOME s =>
                   (mkMat (R.one, R.zero, R.zero, R.one),
                    mkMat (R.zero, a, R.one, R.zero),
                    mkMat (s, R.zero, R.zero, R.~ s),
                    mkMat (R.zero, R.~ (R.* (a, s)), s, R.zero))
               | NONE =>
                   let
                     val l = lcmInf (R.den a, R.den b)
                     val c0 = l
                     val c1 = IntInf.~ (R.num (R.* (a, R.fromIntInf l)))
                     val c2 = IntInf.~ (R.num (R.* (b, R.fromIntInf l)))
                     val qForm = IntMat.diagonal (Vector.fromList [c0, c1, c2])
                   in
                     case QuadForm.solve qForm of
                       QuadForm.Isotropic xyz =>
                         let
                           val xv = Vector.sub (xyz, 0)
                           val yv = Vector.sub (xyz, 1)
                           val zv = Vector.sub (xyz, 2)
                           val u = R.make (xv, zv)
                           val v = R.make (yv, zv)
                           val mi = mkMat (R.zero, a, R.one, R.zero)
                           val mj = mkMat (u, R.~ (R.* (a, v)), v, R.~ u)
                           val mk = RatMat.mul (mi, mj)
                         in
                           (RatMat.identity 2, mi, mj, mk)
                         end
                     | QuadForm.LocalObstruction _ =>
                         MathError.raiseError (MathError.Domain, "QuatAlg.isMatrixRingQ",
                           "split quaternion algebra failed QuadForm.solve")
                   end)
        val imgs = Vector.fromList [img1, imgI, imgJ, imgK]
        fun flatten2x2 (m : RatMat.t) : R.t vector =
          Vector.fromList [RatMat.sub (m, 0, 0), RatMat.sub (m, 0, 1),
                           RatMat.sub (m, 1, 0), RatMat.sub (m, 1, 1)]
        val fwdRows = RatMat.fromRows (Vector.map flatten2x2 imgs)
        val invFwd =
          case RatMat.invOpt fwdRows of
            SOME m => m
          | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.isMatrixRingQ",
                      "splitting isomorphism matrix is singular")
        fun toMatrix (EltQ (x0, x1, x2, x3)) : RatMat.t =
          let
            val m0 = RatMat.scale (x0, img1)
            val m1 = RatMat.scale (x1, imgI)
            val m2 = RatMat.scale (x2, imgJ)
            val m3 = RatMat.scale (x3, imgK)
          in
            RatMat.add (RatMat.add (m0, m1), RatMat.add (m2, m3))
          end
        fun fromMatrix (m : RatMat.t) : elt_q =
          if RatMat.rows m <> 2 orelse RatMat.cols m <> 2 then
            MathError.raiseError (MathError.DimensionMismatch, "QuatAlg.isMatrixRingQ.fromMatrix",
              "expected 2x2 matrix")
          else
            let
              val flat = RatMat.fromRows (Vector.fromList [flatten2x2 m])
              val coords = RatMat.mul (flat, invFwd)
            in
              EltQ (RatMat.sub (coords, 0, 0), RatMat.sub (coords, 0, 1),
                    RatMat.sub (coords, 0, 2), RatMat.sub (coords, 0, 3))
            end
      in
        SOME {toMatrix = toMatrix, fromMatrix = fromMatrix}
      end

  (* ---- Canonical Z-lattice arithmetic in quat_q (row-HNF in (1, i, j, k)) ---- *)

  fun normalizeLatQ (hnfM : IntMat.t, denom : IntInf.int) : IntMat.t * IntInf.int =
    let
      val top4 = IntMat.tabulate (4, 4, fn (r, c) => IntMat.sub (hnfM, r, c))
      val g0 =
        let
          fun loop (r, c, g) =
            if g = oneI then oneI
            else if r >= 4 then g
            else if c >= 4 then loop (r + 1, 0, g)
            else loop (r, c + 1, gcdInf (g, IntMat.sub (top4, r, c)))
        in
          loop (0, 0, IntInf.abs denom)
        end
      val g = if IntInf.<= (g0, zeroI) then oneI else g0
      val dOut = IntInf.quot (IntInf.abs denom, g)
      val hOut =
        if g = oneI then top4
        else IntMat.tabulate (4, 4, fn (r, c) => IntInf.quot (IntMat.sub (top4, r, c), g))
    in
      (hOut, dOut)
    end

  fun canonicalLatQFromRatRows (oper : string, mat : RatMat.t) : IntMat.t * IntInf.int =
    if RatMat.cols mat <> 4 then
      MathError.raiseError (MathError.DimensionMismatch, oper, "expected 4 columns")
    else
      let
        val (intM, den) = RatMat.clearDenom mat
        val hFull = IntMat.hnf intM
        val rk =
          if IntMat.rows hFull < 4 then 0
          else if IntMat.sub (hFull, 3, 3) = zeroI then 0
          else 4
      in
        if rk < 4 then
          MathError.raiseError (MathError.Domain, oper, "lattice generators must have full rank 4")
        else normalizeLatQ (hFull, den)
      end

  fun canonicalLatQFromElts (oper : string, elts : elt_q list) : IntMat.t * IntInf.int =
    if List.null elts then
      MathError.raiseError (MathError.Domain, oper, "empty generator list")
    else
      canonicalLatQFromRatRows (oper, RatMat.fromRows (Vector.fromList (List.map eltQToVec elts)))

  fun latBasisEltsQ (hnf : IntMat.t, denom : IntInf.int) : elt_q vector =
    Vector.tabulate (4, fn r =>
      EltQ (R.make (IntMat.sub (hnf, r, 0), denom),
            R.make (IntMat.sub (hnf, r, 1), denom),
            R.make (IntMat.sub (hnf, r, 2), denom),
            R.make (IntMat.sub (hnf, r, 3), denom)))

  fun latCoordsOptQ (hnf : IntMat.t, denom : IntInf.int, x : elt_q) : IntInf.int vector option =
    let
      val xv = eltQToVec x
      val dRat = R.fromIntInf denom
      val rhs0 = R.* (dRat, Vector.sub (xv, 0))
      val rhs1 = R.* (dRat, Vector.sub (xv, 1))
      val rhs2 = R.* (dRat, Vector.sub (xv, 2))
      val rhs3 = R.* (dRat, Vector.sub (xv, 3))
      fun checkInt (r : R.t) : IntInf.int option =
        if R.den r = oneI then SOME (R.num r) else NONE
      val c0Opt = checkInt (R./ (rhs0, R.fromIntInf (IntMat.sub (hnf, 0, 0))))
    in
      case c0Opt of
        NONE => NONE
      | SOME c0 =>
          let
            val r1 = R.- (rhs1, R.fromIntInf (IntInf.* (c0, IntMat.sub (hnf, 0, 1))))
            val c1Opt = checkInt (R./ (r1, R.fromIntInf (IntMat.sub (hnf, 1, 1))))
          in
            case c1Opt of
              NONE => NONE
            | SOME c1 =>
                let
                  val r2 = R.- (rhs2, R.fromIntInf (IntInf.+ (
                    IntInf.* (c0, IntMat.sub (hnf, 0, 2)),
                    IntInf.* (c1, IntMat.sub (hnf, 1, 2)))))
                  val c2Opt = checkInt (R./ (r2, R.fromIntInf (IntMat.sub (hnf, 2, 2))))
                in
                  case c2Opt of
                    NONE => NONE
                  | SOME c2 =>
                      let
                        val r3 = R.- (rhs3, R.fromIntInf (IntInf.+ (
                          IntInf.+ (IntInf.* (c0, IntMat.sub (hnf, 0, 3)),
                                    IntInf.* (c1, IntMat.sub (hnf, 1, 3))),
                          IntInf.* (c2, IntMat.sub (hnf, 2, 3)))))
                        val c3Opt = checkInt (R./ (r3, R.fromIntInf (IntMat.sub (hnf, 3, 3))))
                      in
                        case c3Opt of
                          NONE => NONE
                        | SOME c3 => SOME (Vector.fromList [c0, c1, c2, c3])
                      end
                end
          end
    end

  fun latContainsQ (hnf : IntMat.t, denom : IntInf.int, x : elt_q) : bool =
    Option.isSome (latCoordsOptQ (hnf, denom, x))

  fun latSubsetQ (h1 : IntMat.t, d1 : IntInf.int, h2 : IntMat.t, d2 : IntInf.int) : bool =
    Vector.all (fn e => latContainsQ (h2, d2, e)) (latBasisEltsQ (h1, d1))

  fun latAddRawQ (h1 : IntMat.t, d1 : IntInf.int, h2 : IntMat.t, d2 : IntInf.int) : IntMat.t * IntInf.int =
    let
      val l = lcmInf (d1, d2)
      val m1 = IntInf.quot (l, d1)
      val m2 = IntInf.quot (l, d2)
      val comb = IntMat.tabulate (8, 4, fn (r, c) =>
        if r < 4 then IntInf.* (m1, IntMat.sub (h1, r, c))
        else IntInf.* (m2, IntMat.sub (h2, r - 4, c)))
    in
      normalizeLatQ (IntMat.hnf comb, l)
    end

  fun latInterRawQ (h1 : IntMat.t, d1 : IntInf.int, h2 : IntMat.t, d2 : IntInf.int) : IntMat.t * IntInf.int =
    let
      val l = lcmInf (d1, d2)
      val m1 = IntInf.quot (l, d1)
      val m2 = IntInf.quot (l, d2)
      val a = IntMat.scale (m1, h1)
      val b = IntMat.scale (m2, h2)
      val comb = IntMat.tabulate (8, 4, fn (r, c) =>
        if r < 4 then IntMat.sub (a, r, c) else IntInf.~ (IntMat.sub (b, r - 4, c)))
      val ker = IntMat.kerInt comb
      val uLeft = IntMat.tabulate (IntMat.rows ker, 4, fn (r, c) => IntMat.sub (ker, r, c))
      val interRows = IntMat.mul (uLeft, a)
    in
      normalizeLatQ (IntMat.hnf interRows, l)
    end

  fun latMulRawQ (alg : quat_q, h1 : IntMat.t, d1 : IntInf.int, h2 : IntMat.t, d2 : IntInf.int)
        : IntMat.t * IntInf.int =
    let
      val b1 = latBasisEltsQ (h1, d1)
      val b2 = latBasisEltsQ (h2, d2)
      val prods = List.concat (List.tabulate (4, fn r =>
        List.tabulate (4, fn s => mulQ (alg, Vector.sub (b1, r), Vector.sub (b2, s)))))
    in
      canonicalLatQFromElts ("QuatAlg.idealMulQ", prods)
    end

  fun latConjRawQ (alg : quat_q, h : IntMat.t, d : IntInf.int) : IntMat.t * IntInf.int =
    let
      val bs = latBasisEltsQ (h, d)
      val cbs = List.tabulate (4, fn r => conjugateQ (alg, Vector.sub (bs, r)))
    in
      canonicalLatQFromElts ("QuatAlg.conjugateIdealQ", cbs)
    end

  (* Left colon {x : x * J <= I} (leftSide = true) or right colon {x : J * x <= I} (leftSide = false) *)
  fun latColonRawQ (alg : quat_q, hI : IntMat.t, dI : IntInf.int,
                    hJ : IntMat.t, dJ : IntInf.int, leftSide : bool) : IntMat.t * IntInf.int =
    let
      val std = Vector.fromList [oneQ alg, iGenQ alg, jGenQ alg, kGenQ alg]
      val bJ = latBasisEltsQ (hJ, dJ)
      val hIRat = RatMat.scale (R.make (oneI, dI), RatMat.fromIntMat hI)
      val hIInv =
        case RatMat.invOpt hIRat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.idealColonQ", "singular ideal basis")
      (* For each s = 0..3, row r of M_s is (e_r * w_s) * hIInv (or w_s * e_r) *)
      val mBlocks = Vector.tabulate (4, fn s =>
        let
          val ws = Vector.sub (bJ, s)
          val mulM = RatMat.fromRows (Vector.tabulate (4, fn r =>
            let
              val er = Vector.sub (std, r)
              val prod = if leftSide then mulQ (alg, er, ws) else mulQ (alg, ws, er)
            in
              eltQToVec prod
            end))
        in
          RatMat.mul (mulM, hIInv)
        end)
      (* Stack transposed 4x4 blocks vertically into 16x4 rational matrix B = A^T *)
      val bMatRat = RatMat.fromRows (Vector.tabulate (16, fn rowIdx =>
        let
          val s = rowIdx div 4
          val col = rowIdx mod 4
          val ms = Vector.sub (mBlocks, s)
        in
          Vector.tabulate (4, fn r => RatMat.sub (ms, r, col))
        end))
      val (bInt, denD) = RatMat.clearDenom bMatRat
      val hB = IntMat.hnf bInt
      val rTop = RatMat.fromIntMat (IntMat.tabulate (4, 4, fn (r, c) => IntMat.sub (hB, r, c)))
      val rInvT =
        case RatMat.invOpt rTop of
          SOME m => RatMat.transpose m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.idealColonQ", "singular colon system")
      val basisRat = RatMat.scale (R.fromIntInf denD, rInvT)
    in
      canonicalLatQFromRatRows ("QuatAlg.idealColonQ", basisRat)
    end

  fun latNormQ (alg : quat_q, h : IntMat.t, d : IntInf.int) : R.t =
    let
      val bs = latBasisEltsQ (h, d)
      val vals =
        List.tabulate (4, fn r => normQ (alg, Vector.sub (bs, r))) @
        List.concat (List.tabulate (4, fn r =>
          List.tabulate (3 - r, fn off =>
            let val s = r + 1 + off in
              traceQ (alg, mulQ (alg, Vector.sub (bs, r), conjugateQ (alg, Vector.sub (bs, s))))
            end)))
      val denLcm = List.foldl (fn (v, acc) => lcmInf (acc, R.den v)) oneI vals
      val gNum = List.foldl (fn (v, acc) =>
        let val numScaled = R.num (R.* (v, R.fromIntInf denLcm)) in
          gcdInf (acc, numScaled)
        end) zeroI vals
    in
      R.make (gNum, denLcm)
    end

  fun latDiscQ (alg : quat_q, h : IntMat.t, d : IntInf.int) : IntInf.int =
    let
      val bs = latBasisEltsQ (h, d)
      val gramRat = RatMat.fromRows (Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn s =>
          traceQ (alg, mulQ (alg, Vector.sub (bs, r), conjugateQ (alg, Vector.sub (bs, s)))))))
      val detG = RatMat.det gramRat
    in
      if R.den detG <> oneI then
        MathError.raiseError (MathError.Domain, "QuatAlg.orderDiscriminantQ",
          "order Gram determinant is not an integer")
      else exactSqrtInf ("QuatAlg.orderDiscriminantQ", IntInf.abs (R.num detG))
    end

  fun orderFromBasisQ (alg : quat_q, basis : elt_q vector) : order_q =
    if Vector.length basis <> 4 then
      MathError.raiseError (MathError.DimensionMismatch, "QuatAlg.orderFromBasisQ",
        "order basis must have 4 elements")
    else
      let
        val (h, d) = canonicalLatQFromElts ("QuatAlg.orderFromBasisQ",
          List.tabulate (4, fn i => Vector.sub (basis, i)))
        val () =
          if not (latContainsQ (h, d, oneQ alg)) then
            MathError.raiseError (MathError.Domain, "QuatAlg.orderFromBasisQ",
              "lattice does not contain 1")
          else ()
        val bs = latBasisEltsQ (h, d)
        val closed =
          Vector.all (fn x =>
            Vector.all (fn y => latContainsQ (h, d, mulQ (alg, x, y))) bs) bs
        val () =
          if not closed then
            MathError.raiseError (MathError.Domain, "QuatAlg.orderFromBasisQ",
              "lattice is not closed under multiplication")
          else ()
      in
        {alg = alg, hnf = h, denom = d}
      end

  fun orderEqualQ (o1 : order_q, o2 : order_q) : bool =
    sameQuatQ (#alg o1, #alg o2) andalso #denom o1 = #denom o2 andalso #hnf o1 = #hnf o2

  fun orderAlgQ (ord : order_q) : quat_q = #alg ord
  fun orderBasisQ (ord : order_q) : elt_q vector = latBasisEltsQ (#hnf ord, #denom ord)
  fun orderContainsQ (ord : order_q, x : elt_q) : bool = latContainsQ (#hnf ord, #denom ord, x)
  fun orderDiscriminantQ (ord : order_q) : IntInf.int = latDiscQ (#alg ord, #hnf ord, #denom ord)

  fun orderLevelQ (ord : order_q) : IntInf.int =
    let
      val dOrd = orderDiscriminantQ ord
      val dAlg = discriminantQ (#alg ord)
    in
      if IntInf.rem (dOrd, dAlg) <> zeroI then
        MathError.raiseError (MathError.Domain, "QuatAlg.orderLevelQ",
          "order discriminant is not divisible by algebra discriminant")
      else IntInf.quot (dOrd, dAlg)
    end

  fun isMaximalOrderQ (ord : order_q) : bool =
    orderDiscriminantQ ord = discriminantQ (#alg ord)

  (* Analyze O / p*O over F_p for an order_q *)
  fun analyzeOrderModPQ (ord : order_q, p : IntInf.int) : IntInf.int residue_analysis =
    let
      val alg = #alg ord
      val h = #hnf ord
      val d = #denom ord
      val bs = latBasisEltsQ (h, d)
      val ffCtx = mkFpFiniteFieldCtx p
      fun toFpCoords (x : elt_q) : IntInf.int vector =
        case latCoordsOptQ (h, d, x) of
          SOME cs => Vector.map (fn c => modPos (c, p)) cs
        | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.analyzeOrderModPQ",
                    "element not in order")
      val mulTabs = Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn s =>
          toFpCoords (mulQ (alg, Vector.sub (bs, r), Vector.sub (bs, s)))))
      fun mulA (x : IntInf.int vector, y : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (4, fn t =>
          let
            fun sumR (r, acc) =
              if r >= 4 then modPos (acc, p)
              else
                let val xr = Vector.sub (x, r) in
                  if xr = zeroI then sumR (r + 1, acc)
                  else
                    let
                      fun sumS (s, a2) =
                        if s >= 4 then a2
                        else
                          let
                            val ys = Vector.sub (y, s)
                            val c = Vector.sub (Vector.sub (Vector.sub (mulTabs, r), s), t)
                          in
                            sumS (s + 1, IntInf.+ (a2, IntInf.* (IntInf.* (xr, ys), c)))
                          end
                    in
                      sumR (r + 1, sumS (0, acc))
                    end
                end
          in
            sumR (0, zeroI)
          end)
      fun liftVec (v : IntInf.int vector) : elt_q =
        let
          fun go (r, acc) =
            if r >= 4 then acc
            else go (r + 1, addQ (alg, acc, scaleQ (alg, R.fromIntInf (Vector.sub (v, r)), Vector.sub (bs, r))))
        in
          go (0, zeroQ alg)
        end
      val trdVals = Vector.map (fn e => ratToFp ("QuatAlg.trdModP", p, traceQ (alg, e))) bs
      fun trdA (v : IntInf.int vector) : IntInf.int =
        let
          fun go (i, acc) =
            if i >= 4 then modPos (acc, p)
            else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), Vector.sub (trdVals, i))))
        in
          go (0, zeroI)
        end
      fun nrdA (v : IntInf.int vector) : IntInf.int =
        ratToFp ("QuatAlg.nrdModP", p, normQ (alg, liftVec v))
      fun trdPair (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
        trdA (mulA (u, v))
      val oneVec = toFpCoords (oneQ alg)
    in
      analyzeResidue4 ffCtx {
        oneVec = oneVec,
        mulA = mulA,
        trdA = trdA,
        nrdA = nrdA,
        trdPair = trdPair
      }
    end

  fun liftFpVecInOrderQ (ord : order_q, v : IntInf.int vector) : elt_q =
    let
      val alg = #alg ord
      val bs = orderBasisQ ord
      fun go (r, acc) =
        if r >= 4 then acc
        else go (r + 1, addQ (alg, acc, scaleQ (alg, R.fromIntInf (Vector.sub (v, r)), Vector.sub (bs, r))))
    in
      go (0, zeroQ alg)
    end

  fun pMaximalOrderQ (ord : order_q, p : IntInf.int) : order_q =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "QuatAlg.pMaximalOrderQ", "p must be prime")
    else
      let
        val alg = #alg ord
        fun step (cur : order_q) : order_q =
          let
            val dCur = orderDiscriminantQ cur
          in
            if IntInf.rem (dCur, p) <> zeroI then cur
            else
              let
                val {radical, classification} = analyzeOrderModPQ (cur, p)
              in
                if Vector.length radical = 0 then cur
                else
                  let
                    val bs = orderBasisQ cur
                    val pBs = List.tabulate (4, fn i => scaleQ (alg, R.fromIntInf p, Vector.sub (bs, i)))
                    val radElts = List.tabulate (Vector.length radical, fn i =>
                      liftFpVecInOrderQ (cur, Vector.sub (radical, i)))
                    val (hIp, dIp) = canonicalLatQFromElts ("QuatAlg.pMaximalOrderQ", pBs @ radElts)
                    val (hNext, dNext) = latColonRawQ (alg, hIp, dIp, hIp, dIp, true)
                    val nextOrd = {alg = alg, hnf = hNext, denom = dNext}
                  in
                    if not (orderEqualQ (nextOrd, cur)) then step nextOrd
                    else
                      case classification of
                        ResField2 => cur
                      | ResMatrix _ => cur
                      | ResSplit2 eVec =>
                          let
                            val eElt = liftFpVecInOrderQ (cur, eVec)
                            val oeGens = List.tabulate (4, fn i => mulQ (alg, Vector.sub (bs, i), eElt))
                            val ipBs = latBasisEltsQ (hIp, dIp)
                            val ipList = List.tabulate (4, fn i => Vector.sub (ipBs, i))
                            val (hM, dM) = canonicalLatQFromElts ("QuatAlg.pMaximalOrderQ", oeGens @ ipList)
                            val (hMax, dMax) = latColonRawQ (alg, hM, dM, hM, dM, false)
                          in
                            step {alg = alg, hnf = hMax, denom = dMax}
                          end
                      | ResLocal1 => cur
                  end
              end
          end
      in
        step ord
      end

  fun maximalOrderQ (alg : quat_q) : order_q =
    let
      val a = #a alg
      val b = #b alg
      (* Scale i, j to squarefree integers a0, b0 *)
      val (a0, uA) = ArithFn.core (IntInf.* (R.num a, R.den a))
      val (b0, uB) = ArithFn.core (IntInf.* (R.num b, R.den b))
      val sI = R.make (R.den a, uA)
      val sJ = R.make (R.den b, uB)
      val sK = R.* (sI, sJ)
      val initBasis = Vector.fromList [
        oneQ alg,
        scaleQ (alg, sI, iGenQ alg),
        scaleQ (alg, sJ, jGenQ alg),
        scaleQ (alg, sK, kGenQ alg)
      ]
      val ord0 = orderFromBasisQ (alg, initBasis)
      val d0 = orderDiscriminantQ ord0
      val primes = List.map #1 (#factors (FactorInt.factorInt d0))
    in
      List.foldl (fn (p, acc) => pMaximalOrderQ (acc, p)) ord0 primes
    end

  fun isEichlerOrderQ (ord : order_q) : bool =
    let
      val dOrd = orderDiscriminantQ ord
      val dAlg = discriminantQ (#alg ord)
    in
      if IntInf.rem (dOrd, dAlg) <> zeroI then false
      else
        let
          val facs = #factors (FactorInt.factorInt dOrd)
          fun checkPrime (p : IntInf.int, e : int) : bool =
            if IntInf.rem (dAlg, p) = zeroI then e = 1
            else
              case #classification (analyzeOrderModPQ (ord, p)) of
                ResSplit2 _ => true
              | ResMatrix _ => true
              | _ => false
        in
          List.all checkPrime facs
        end
    end

  fun orderIntersectionQ (o1 : order_q, o2 : order_q) : order_q =
    let
      val () = checkSameQuatQ ("QuatAlg.orderIntersectionQ", #alg o1, #alg o2)
      val (h, d) = latInterRawQ (#hnf o1, #denom o1, #hnf o2, #denom o2)
    in
      {alg = #alg o1, hnf = h, denom = d}
    end

  fun eichlerOrderQ (omax : order_q, level : IntInf.int) : order_q =
    let
      val alg = #alg omax
      val dAlg = discriminantQ alg
      val () =
        if not (isMaximalOrderQ omax) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderQ",
            "base order must be maximal")
        else if IntInf.< (level, oneI) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderQ",
            "level must be positive")
        else if gcdInf (level, dAlg) <> oneI then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderQ",
            "level must be coprime to algebra discriminant")
        else ()
    in
      if level = oneI then omax
      else
        let
          val bs = orderBasisQ omax
          val hO = #hnf omax
          val dO = #denom omax
          fun reduceModQ (x : elt_q, qMod : IntInf.int) : elt_q =
            case latCoordsOptQ (hO, dO, x) of
              SOME cs => liftFpVecInOrderQ (omax, Vector.map (fn c => modPos (c, qMod)) cs)
            | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderQ",
                        "element left maximal order during Hensel lift")
          fun eichlerAtPrimePow (p : IntInf.int, ePow : int) : order_q =
            case #classification (analyzeOrderModPQ (omax, p)) of
              ResMatrix (e11Vec, _) =>
                let
                  val pPow = powInf (p, ePow)
                  val eInit = liftFpVecInOrderQ (omax, e11Vec)
                  val threeQ = R.fromInt 3
                  val twoQ = R.fromInt 2
                  fun hensel (cur : elt_q, kPow : int) : elt_q =
                    if kPow >= ePow then cur
                    else
                      let
                        val cur2 = sqrQ (alg, cur)
                        val cur3 = mulQ (alg, cur2, cur)
                        val next = reduceModQ (
                          subQ (alg, scaleQ (alg, threeQ, cur2), scaleQ (alg, twoQ, cur3)), pPow)
                      in
                        hensel (next, 2 * kPow)
                      end
                  val eLifted = hensel (eInit, 1)
                  (* Right ideal L = e * O + p^e * O; O_max cap O_L(L) is Eichler of level p^e *)
                  val eGens = List.tabulate (4, fn i => mulQ (alg, eLifted, Vector.sub (bs, i)))
                  val pGens = List.tabulate (4, fn i => scaleQ (alg, R.fromIntInf pPow, Vector.sub (bs, i)))
                  val (hL, dL) = canonicalLatQFromElts ("QuatAlg.eichlerOrderQ", eGens @ pGens)
                  val (hOL, dOL) = latColonRawQ (alg, hL, dL, hL, dL, true)
                  val (hEich, dEich) = latInterRawQ (hO, dO, hOL, dOL)
                in
                  {alg = alg, hnf = hEich, denom = dEich}
                end
            | _ => MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderQ",
                     "maximal order failed to split modulo unramified prime")
          val facs = #factors (FactorInt.factorInt level)
        in
          List.foldl (fn ((p, e), acc) =>
            orderIntersectionQ (acc, eichlerAtPrimePow (p, e))) omax facs
        end
    end

  fun idealFromOrderQ (ord : order_q) : ideal_q = ord

  fun idealFromBasisQ (alg : quat_q, basis : elt_q vector) : ideal_q =
    if Vector.length basis <> 4 then
      MathError.raiseError (MathError.DimensionMismatch, "QuatAlg.idealFromBasisQ",
        "ideal basis must have 4 elements")
    else
      let
        val (h, d) = canonicalLatQFromElts ("QuatAlg.idealFromBasisQ",
          List.tabulate (4, fn i => Vector.sub (basis, i)))
      in
        {alg = alg, hnf = h, denom = d}
      end

  fun idealFromGensQ (ord : order_q, gens : elt_q list) : ideal_q =
    let
      val alg = #alg ord
      val bs = orderBasisQ ord
      val all = List.concat (List.map (fn g =>
        List.tabulate (4, fn i => mulQ (alg, Vector.sub (bs, i), g))) gens)
      val (h, d) = canonicalLatQFromElts ("QuatAlg.idealFromGensQ", all)
    in
      {alg = alg, hnf = h, denom = d}
    end

  fun idealEqualQ (i1 : ideal_q, i2 : ideal_q) : bool =
    sameQuatQ (#alg i1, #alg i2) andalso #denom i1 = #denom i2 andalso #hnf i1 = #hnf i2

  fun idealAlgQ (idl : ideal_q) : quat_q = #alg idl
  fun idealBasisQ (idl : ideal_q) : elt_q vector = latBasisEltsQ (#hnf idl, #denom idl)
  fun idealContainsQ (idl : ideal_q, x : elt_q) : bool = latContainsQ (#hnf idl, #denom idl, x)

  fun idealSubsetQ (i1 : ideal_q, i2 : ideal_q) : bool =
    let val () = checkSameQuatQ ("QuatAlg.idealSubsetQ", #alg i1, #alg i2) in
      latSubsetQ (#hnf i1, #denom i1, #hnf i2, #denom i2)
    end

  fun idealNormQ (idl : ideal_q) : R.t = latNormQ (#alg idl, #hnf idl, #denom idl)

  fun leftOrderQ (idl : ideal_q) : order_q =
    let val (h, d) = latColonRawQ (#alg idl, #hnf idl, #denom idl, #hnf idl, #denom idl, true) in
      {alg = #alg idl, hnf = h, denom = d}
    end

  fun rightOrderQ (idl : ideal_q) : order_q =
    let val (h, d) = latColonRawQ (#alg idl, #hnf idl, #denom idl, #hnf idl, #denom idl, false) in
      {alg = #alg idl, hnf = h, denom = d}
    end

  fun conjugateIdealQ (idl : ideal_q) : ideal_q =
    let val (h, d) = latConjRawQ (#alg idl, #hnf idl, #denom idl) in
      {alg = #alg idl, hnf = h, denom = d}
    end

  fun idealAddQ (i1 : ideal_q, i2 : ideal_q) : ideal_q =
    let
      val () = checkSameQuatQ ("QuatAlg.idealAddQ", #alg i1, #alg i2)
      val (h, d) = latAddRawQ (#hnf i1, #denom i1, #hnf i2, #denom i2)
    in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun idealIntersectQ (i1 : ideal_q, i2 : ideal_q) : ideal_q =
    let
      val () = checkSameQuatQ ("QuatAlg.idealIntersectQ", #alg i1, #alg i2)
      val (h, d) = latInterRawQ (#hnf i1, #denom i1, #hnf i2, #denom i2)
    in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun idealMulQ (i1 : ideal_q, i2 : ideal_q) : ideal_q =
    let
      val () = checkSameQuatQ ("QuatAlg.idealMulQ", #alg i1, #alg i2)
      val (h, d) = latMulRawQ (#alg i1, #hnf i1, #denom i1, #hnf i2, #denom i2)
    in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun idealColonLeftQ (i1 : ideal_q, i2 : ideal_q) : ideal_q =
    let
      val () = checkSameQuatQ ("QuatAlg.idealColonLeftQ", #alg i1, #alg i2)
      val (h, d) = latColonRawQ (#alg i1, #hnf i1, #denom i1, #hnf i2, #denom i2, true)
    in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun idealColonRightQ (i1 : ideal_q, i2 : ideal_q) : ideal_q =
    let
      val () = checkSameQuatQ ("QuatAlg.idealColonRightQ", #alg i1, #alg i2)
      val (h, d) = latColonRawQ (#alg i1, #hnf i1, #denom i1, #hnf i2, #denom i2, false)
    in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun scaleIdealQ (c : R.t, idl : ideal_q) : ideal_q =
    let
      val alg = #alg idl
      val bs = idealBasisQ idl
      val scaled = List.tabulate (4, fn i => scaleQ (alg, c, Vector.sub (bs, i)))
      val (h, d) = canonicalLatQFromElts ("QuatAlg.scaleIdealQ", scaled)
    in
      {alg = alg, hnf = h, denom = d}
    end

  fun makeIntegralInQ (ord : order_q, idl : ideal_q) : ideal_q =
    let
      val bs = idealBasisQ idl
      val hO = #hnf ord
      val dO = #denom ord
      val hORat = RatMat.scale (R.make (oneI, dO), RatMat.fromIntMat hO)
      val hOInv =
        case RatMat.invOpt hORat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.makeIntegralInQ", "singular order")
      val bMat = RatMat.fromRows (Vector.map eltQToVec bs)
      val coords = RatMat.mul (bMat, hOInv)
      val (_, den) = RatMat.clearDenom coords
    in
      scaleIdealQ (R.fromIntInf den, idl)
    end

  (* Endpoint maximal orders M1, M2 of a local Eichler order at p^e || level *)
  fun localEichlerEndpointsQ (ord : order_q, p : IntInf.int) : order_q * order_q =
    let
      val alg = #alg ord
      fun climb (cur : order_q, useFirst : bool) : order_q =
        if IntInf.rem (orderDiscriminantQ cur, p) <> zeroI then cur
        else
          let
            val {radical, classification} = analyzeOrderModPQ (cur, p)
          in
            case classification of
              ResSplit2 eVec =>
                let
                  val bs = orderBasisQ cur
                  val pBs = List.tabulate (4, fn i => scaleQ (alg, R.fromIntInf p, Vector.sub (bs, i)))
                  val radElts = List.tabulate (Vector.length radical, fn i =>
                    liftFpVecInOrderQ (cur, Vector.sub (radical, i)))
                  val (hIp, dIp) = canonicalLatQFromElts ("QuatAlg.localEichlerEndpointsQ", pBs @ radElts)
                  val ipBs = latBasisEltsQ (hIp, dIp)
                  val ipList = List.tabulate (4, fn i => Vector.sub (ipBs, i))
                  val e1 = liftFpVecInOrderQ (cur, eVec)
                  val e2 = subQ (alg, oneQ alg, e1)
                in
                  if useFirst then
                    let
                      val gens = List.tabulate (4, fn i => mulQ (alg, Vector.sub (bs, i), e1))
                      val (hM, dM) = canonicalLatQFromElts ("QuatAlg.localEichlerEndpointsQ", gens @ ipList)
                      val (hNext, dNext) = latColonRawQ (alg, hM, dM, hM, dM, false)
                    in
                      climb ({alg = alg, hnf = hNext, denom = dNext}, true)
                    end
                  else
                    let
                      val gens = List.tabulate (4, fn i => mulQ (alg, e2, Vector.sub (bs, i)))
                      val (hM, dM) = canonicalLatQFromElts ("QuatAlg.localEichlerEndpointsQ", gens @ ipList)
                      val (hNext, dNext) = latColonRawQ (alg, hM, dM, hM, dM, true)
                    in
                      climb ({alg = alg, hnf = hNext, denom = dNext}, false)
                    end
                end
            | _ => pMaximalOrderQ (cur, p)
          end
    in
      (climb (ord, true), climb (ord, false))
    end

  fun connectingIdealQ (o1 : order_q, o2 : order_q) : ideal_q =
    let
      val () = checkSameQuatQ ("QuatAlg.connectingIdealQ", #alg o1, #alg o2)
      val d1 = orderDiscriminantQ o1
      val d2 = orderDiscriminantQ o2
      val () =
        if d1 <> d2 orelse not (isEichlerOrderQ o1) orelse not (isEichlerOrderQ o2) then
          MathError.raiseError (MathError.Domain, "QuatAlg.connectingIdealQ",
            "orders must be Eichler orders of the same discriminant")
        else ()
      val prod0 = makeIntegralInQ (o1, idealMulQ (idealFromOrderQ o1, idealFromOrderQ o2))
    in
      if orderEqualQ (leftOrderQ prod0, o1) andalso orderEqualQ (rightOrderQ prod0, o2) then prod0
      else
        let
          val level = orderLevelQ o1
          val pFacs = #factors (FactorInt.factorInt level)
          fun pValRat (r : R.t, p : IntInf.int) : int =
            let
              fun cnt (x, acc) =
                if x <> zeroI andalso IntInf.rem (x, p) = zeroI
                then cnt (IntInf.quot (x, p), acc + 1)
                else acc
            in
              cnt (IntInf.abs (R.num r), 0) - cnt (R.den r, 0)
            end
          fun fixAtPrime ((p, _), curI : ideal_q) : ideal_q =
            let
              val (m1a, m1b) = localEichlerEndpointsQ (o1, p)
              val (m2a, m2b) = localEichlerEndpointsQ (o2, p)
              fun tryPair (x1, x2, y1, y2) : ideal_q option =
                let
                  val ia = idealMulQ (idealFromOrderQ x1, idealFromOrderQ x2)
                  val ib = idealMulQ (idealFromOrderQ y1, idealFromOrderQ y2)
                  val va = pValRat (idealNormQ ia, p)
                  val vb = pValRat (idealNormQ ib, p)
                  val diff = va - vb
                  val ibAdj =
                    if diff = 0 then ib
                    else if diff > 0 then scaleIdealQ (R.fromIntInf (powInf (p, diff)), ib)
                    else scaleIdealQ (R.make (oneI, powInf (p, ~diff)), ib)
                  val cand = idealIntersectQ (ia, ibAdj)
                  val lCand = leftOrderQ cand
                  val rCand = rightOrderQ cand
                in
                  if IntInf.rem (orderDiscriminantQ lCand, p) = IntInf.rem (d1, p) andalso
                     orderEqualQ (orderIntersectionQ (lCand, o1), o1) andalso
                     orderEqualQ (orderIntersectionQ (rCand, o2), o2) then
                    SOME cand
                  else NONE
                end
              val localBest =
                case tryPair (m1a, m2a, m1b, m2b) of
                  SOME c => c
                | NONE =>
                    (case tryPair (m1a, m2b, m1b, m2a) of
                       SOME c => c
                     | NONE => curI)
              (* Blend localBest at p with curI outside p via scaling *)
              val vCur = pValRat (idealNormQ curI, p)
              val vLoc = pValRat (idealNormQ localBest, p)
              val diff = vCur - vLoc
              val locAdj =
                if diff = 0 then localBest
                else if diff > 0 then scaleIdealQ (R.fromIntInf (powInf (p, diff)), localBest)
                else scaleIdealQ (R.make (oneI, powInf (p, ~diff)), localBest)
              val prodRes = idealMulQ (idealFromOrderQ o1, idealMulQ (locAdj, idealFromOrderQ o2))
            in
              if orderEqualQ (leftOrderQ prodRes, o1) andalso orderEqualQ (rightOrderQ prodRes, o2)
              then prodRes
              else idealIntersectQ (curI, locAdj)
            end
          val res = List.foldl fixAtPrime prod0 pFacs
        in
          makeIntegralInQ (o1, res)
        end
    end

  (* ---- Definite quaternion arithmetic over Q: Gram, units, mass, p-neighbors, classes ---- *)

  fun gramMatrixQ (idl : ideal_q) : IntMat.t =
    let
      val alg = #alg idl
      val bs = idealBasisQ idl
      val nIdl = idealNormQ idl
      fun entry (r, s) =
        let
          val q = R./ (traceQ (alg, mulQ (alg, Vector.sub (bs, r), conjugateQ (alg, Vector.sub (bs, s)))), nIdl)
        in
          if R.den q <> oneI then
            MathError.raiseError (MathError.Domain, "QuatAlg.gramMatrixQ",
              "rescaled Gram entry is not an integer")
          else R.num q
        end
    in
      IntMat.tabulate (4, 4, entry)
    end

  fun eltFromLatCoordsQ (idl : ideal_q, coords : IntInf.int vector) : elt_q =
    let
      val alg = #alg idl
      val bs = idealBasisQ idl
      fun go (r, acc) =
        if r >= 4 then acc
        else go (r + 1, addQ (alg, acc, scaleQ (alg, R.fromIntInf (Vector.sub (coords, r)), Vector.sub (bs, r))))
    in
      go (0, zeroQ alg)
    end

  fun unitGroupQ (ord : order_q) : elt_q list =
    if not (isDefiniteQ (#alg ord)) then
      MathError.raiseError (MathError.Domain, "QuatAlg.unitGroupQ",
        "unit group is infinite for indefinite quaternion orders")
    else
      let
        val alg = #alg ord
        val g = gramMatrixQ (idealFromOrderQ ord)
        val {vectors, ...} = Lattice.qfMinim {gram = g, boundOpt = SOME twoI, maxVecsOpt = NONE}
      in
        List.concat (List.map (fn v =>
          let val u = eltFromLatCoordsQ (idealFromOrderQ ord, v) in
            [u, negQ (alg, u)]
          end) vectors)
      end

  fun unitGroupOrderQ (ord : order_q) : int =
    if not (isDefiniteQ (#alg ord)) then
      MathError.raiseError (MathError.Domain, "QuatAlg.unitGroupOrderQ",
        "unit group is infinite for indefinite quaternion orders")
    else
      let
        val g = gramMatrixQ (idealFromOrderQ ord)
        val {count, ...} = Lattice.qfMinim {gram = g, boundOpt = SOME twoI, maxVecsOpt = SOME 0}
      in
        IntInf.toInt count
      end

  fun eichlerMassQ (ord : order_q) : R.t =
    if not (isDefiniteQ (#alg ord)) then
      MathError.raiseError (MathError.Domain, "QuatAlg.eichlerMassQ",
        "Eichler mass is defined only for definite quaternion orders")
    else if not (isEichlerOrderQ ord) then
      MathError.raiseError (MathError.Domain, "QuatAlg.eichlerMassQ",
        "order is not an Eichler order")
    else
      let
        val dFacs = #ramPrimes (#alg ord)
        val level = orderLevelQ ord
        val nFacs = if level = oneI then [] else #factors (FactorInt.factorInt level)
        val phiD = List.foldl (fn (p, acc) => IntInf.* (acc, IntInf.- (p, oneI))) oneI dFacs
        val psiN = List.foldl (fn ((p, e), acc) =>
          IntInf.* (acc, IntInf.* (powInf (p, e - 1), IntInf.+ (p, oneI)))) oneI nFacs
      in
        R.make (IntInf.* (phiD, psiN), IntInf.fromInt 12)
      end

  fun isIsomorphicIdealQ (i1 : ideal_q, i2 : ideal_q) : elt_q option =
    let
      val () = checkSameQuatQ ("QuatAlg.isIsomorphicIdealQ", #alg i1, #alg i2)
      val alg = #alg i1
      val () =
        if not (isDefiniteQ alg) then
          MathError.raiseError (MathError.Domain, "QuatAlg.isIsomorphicIdealQ",
            "ideal isomorphism test requires a definite quaternion algebra")
        else ()
    in
      if not (orderEqualQ (leftOrderQ i1, leftOrderQ i2)) then NONE
      else
        let
          (* M = (i2 :_R i1) = {x : i1 * x <= i2}; i1 * alpha = i2 iff alpha in M and nrd(alpha) = nrd(M) *)
          val mIdl = idealColonRightQ (i2, i1)
          val gM = gramMatrixQ mIdl
          val {vectors, ...} = Lattice.qfMinim {gram = gM, boundOpt = SOME twoI, maxVecsOpt = SOME 1}
        in
          case vectors of
            [] => NONE
          | v :: _ =>
              let val alpha = eltFromLatCoordsQ (mIdl, v) in
                SOME alpha
              end
        end
    end

  fun reduceIdealQ (ord : order_q, idl : ideal_q) : ideal_q =
    let
      val alg = #alg idl
      val cIdl = conjugateIdealQ idl
      val gC = gramMatrixQ cIdl
      val {vectors, ...} = Lattice.qfMinim {gram = gC, boundOpt = NONE, maxVecsOpt = SOME 1}
    in
      case vectors of
        [] => idl
      | v :: _ =>
          let
            val alpha = eltFromLatCoordsQ (cIdl, v)
            val beta = scaleQ (alg, R.inv (idealNormQ idl), alpha)
            val bs = idealBasisQ idl
            val redElts = List.tabulate (4, fn i => mulQ (alg, Vector.sub (bs, i), beta))
            val (h, d) = canonicalLatQFromElts ("QuatAlg.reduceIdealQ", redElts)
          in
            {alg = alg, hnf = h, denom = d}
          end
    end

  fun pNeighborsQ (idl : ideal_q, p : IntInf.int) : ideal_q list =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "QuatAlg.pNeighborsQ", "p must be prime")
    else
      let
        val alg = #alg idl
        val rOrd = rightOrderQ idl
        val dOrd = orderDiscriminantQ rOrd
        val () =
          if IntInf.rem (dOrd, p) = zeroI then
            MathError.raiseError (MathError.Domain, "QuatAlg.pNeighborsQ",
              "p cannot divide discriminant of right order")
          else ()
      in
        case #classification (analyzeOrderModPQ (rOrd, p)) of
          ResMatrix (e11Vec, e12Vec) =>
            let
              val e11 = liftFpVecInOrderQ (rOrd, e11Vec)
              val e12 = liftFpVecInOrderQ (rOrd, e12Vec)
              val bsI = idealBasisQ idl
              val pBsI = List.tabulate (4, fn i => scaleQ (alg, R.fromIntInf p, Vector.sub (bsI, i)))
              fun mkNeighbor (g : elt_q) : ideal_q =
                let
                  val gGens = List.tabulate (4, fn i => mulQ (alg, Vector.sub (bsI, i), g))
                  val (h, d) = canonicalLatQFromElts ("QuatAlg.pNeighborsQ", gGens @ pBsI)
                in
                  {alg = alg, hnf = h, denom = d}
                end
              val pInt = IntInf.toInt p
              val finiteNeighbors = List.tabulate (pInt, fn c =>
                mkNeighbor (addQ (alg, e12, scaleQ (alg, R.fromInt c, e11))))
            in
              mkNeighbor e11 :: finiteNeighbors
            end
        | _ => MathError.raiseError (MathError.Domain, "QuatAlg.pNeighborsQ",
                 "right order failed to split modulo p")
      end

  fun representationNumbersQ (idl : ideal_q, bound : int) : IntInf.int vector =
    if not (isDefiniteQ (#alg idl)) then
      MathError.raiseError (MathError.Domain, "QuatAlg.representationNumbersQ",
        "representation numbers require a definite quaternion algebra")
    else if bound < 0 then
      MathError.raiseError (MathError.Domain, "QuatAlg.representationNumbersQ",
        "bound must be non-negative")
    else if bound = 0 then Vector.fromList [oneI]
    else
      let
        val g = gramMatrixQ idl
        val half = Lattice.qfRep {gram = g, bound = bound, oddOnly = false}
      in
        Vector.tabulate (bound + 1, fn k =>
          if k = 0 then oneI
          else IntInf.* (twoI, Vector.sub (half, k - 1)))
      end

  fun thetaSeriesQ (idl : ideal_q, prec : int) : IntInf.int vector =
    representationNumbersQ (idl, prec)

  fun leftIdealClassesQ (ord : order_q) : ideal_q list =
    let
      val alg = #alg ord
      val () =
        if not (isDefiniteQ alg) then
          MathError.raiseError (MathError.Domain, "QuatAlg.leftIdealClassesQ",
            "left ideal class enumeration requires a definite quaternion order")
        else if not (isEichlerOrderQ ord) then
          MathError.raiseError (MathError.Domain, "QuatAlg.leftIdealClassesQ",
            "left ideal class enumeration requires an Eichler order")
        else ()
      val targetMass = eichlerMassQ ord
      val dOrd = orderDiscriminantQ ord
      fun nextGoodPrime (p : IntInf.int) : IntInf.int =
        let val p' = Prime.nextPrime p in
          if IntInf.rem (dOrd, p') <> zeroI then p'
          else nextGoodPrime (IntInf.+ (p', oneI))
        end

      type class_entry = {
        ideal : ideal_q,
        isomData : Lattice.isom_data,
        thetaKey : IntInf.int vector
      }

      fun mkEntry (idl : ideal_q) : class_entry =
        let
          val g = gramMatrixQ idl
          val iso = Lattice.qfIsomInit (g, NONE)
          val th = representationNumbersQ (idl, 4)
        in
          {ideal = idl, isomData = iso, thetaKey = th}
        end

      fun isAlreadyFound (cand : ideal_q, candG : IntMat.t, candTh : IntInf.int vector,
                          found : class_entry list) : bool =
        List.exists (fn ent =>
          #thetaKey ent = candTh andalso
          Option.isSome (Lattice.qfIsom (#isomData ent, candG)) andalso
          Option.isSome (isIsomorphicIdealQ (#ideal ent, cand))) found

      val i0 = idealFromOrderQ ord
      val e0 = mkEntry i0
      val m0 = R.make (twoI, IntInf.fromInt (unitGroupOrderQ ord))

      fun bfs (p : IntInf.int, queue : ideal_q list, found : class_entry list, curMass : R.t)
            : class_entry list =
        if curMass = targetMass then found
        else if R.> (curMass, targetMass) then
          MathError.raiseError (MathError.Domain, "QuatAlg.leftIdealClassesQ",
            "accumulated mass exceeded Eichler mass")
        else
          case queue of
            [] =>
              (* Exhausted current prime graph: switch to next good prime *)
              let val pNext = nextGoodPrime (IntInf.+ (p, oneI)) in
                bfs (pNext, List.map #ideal found, found, curMass)
              end
          | curI :: restQ =>
              let
                val nbrs = pNeighborsQ (curI, p)
                fun processNbrs ([], qAcc, fAcc, mAcc) = (qAcc, fAcc, mAcc)
                  | processNbrs (nb :: nbs, qAcc, fAcc, mAcc) =
                      if mAcc = targetMass then (qAcc, fAcc, mAcc)
                      else
                        let
                          val redNb = reduceIdealQ (ord, nb)
                          val gNb = gramMatrixQ redNb
                          val thNb = representationNumbersQ (redNb, 4)
                        in
                          if isAlreadyFound (redNb, gNb, thNb, fAcc) then
                            processNbrs (nbs, qAcc, fAcc, mAcc)
                          else
                            let
                              val rOrd = rightOrderQ redNb
                              val uOrd = unitGroupOrderQ rOrd
                              val dm = R.make (twoI, IntInf.fromInt uOrd)
                              val ent = {ideal = redNb, isomData = Lattice.qfIsomInit (gNb, NONE), thetaKey = thNb}
                            in
                              processNbrs (nbs, qAcc @ [redNb], ent :: fAcc, R.+ (mAcc, dm))
                            end
                        end
                val (nextQ, nextFound, nextMass) = processNbrs (nbrs, restQ, found, curMass)
              in
                bfs (p, nextQ, nextFound, nextMass)
              end

      val p0 = nextGoodPrime twoI
      val allEntries = bfs (p0, [i0], [e0], m0)
    in
      List.rev (List.map #ideal allEntries)
    end

  fun classNumberQ (ord : order_q) : int = List.length (leftIdealClassesQ ord)

  (* ===================================================================== *)
  (* ==== Section 2: Quaternion Algebras & Orders over Number Fields  ==== *)
  (* ===================================================================== *)

  datatype nf_place =
      FiniteNf of Nf.prime_ideal
    | RealNf of int

  datatype elt_nf = EltNf of Nf.elt * Nf.elt * Nf.elt * Nf.elt

  type quat_nf = {
    center : Nf.t,
    a : Nf.elt,
    b : Nf.elt,
    ramPrimes : Nf.prime_ideal list,
    ramReals : int list,
    disc : Ideal.t
  }

  type matrix_iso_nf = {
    toMatrix : elt_nf -> Nf.elt MatCtx.mat,
    fromMatrix : Nf.elt MatCtx.mat -> elt_nf
  }

  type order_nf = {
    alg : quat_nf,
    pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat
  }

  type ideal_nf = {
    alg : quat_nf,
    pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat
  }

  fun nfFromInt (k : Nf.t, n : IntInf.int) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const (R.fromIntInf n))

  fun nfFromRat (k : Nf.t, r : R.t) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const r)

  fun nfIsZero (x : Nf.elt) : bool =
    Vector.all R.isZero (Nf.toCoords x)

  fun checkNfEltDim (oper : string, k : Nf.t, x : Nf.elt) : unit =
    if Vector.length (Nf.toCoords x) <> Nf.degree k then
      MathError.raiseError (MathError.DimensionMismatch, oper, "number field element degree mismatch")
    else ()

  fun sameQuatNf (q1 : quat_nf, q2 : quat_nf) : bool =
    Nf.pol (#center q1) = Nf.pol (#center q2) andalso #a q1 = #a q2 andalso #b q1 = #b q2

  fun checkSameQuatNf (oper : string, q1 : quat_nf, q2 : quat_nf) : unit =
    if sameQuatNf (q1, q2) then ()
    else MathError.raiseError (MathError.RingMismatch, oper,
           "orders or ideals belong to different number-field quaternion algebras")

  fun hilbertSymbolNf (k : Nf.t, a : Nf.elt, b : Nf.elt, pl : nf_place) : int =
    let
      val () = checkNfEltDim ("QuatAlg.hilbertSymbolNf", k, a)
      val () = checkNfEltDim ("QuatAlg.hilbertSymbolNf", k, b)
      val () =
        if nfIsZero a orelse nfIsZero b then
          MathError.raiseError (MathError.Domain, "QuatAlg.hilbertSymbolNf",
            "Hilbert symbol parameters must be nonzero")
        else ()
    in
      case pl of
        FiniteNf pr =>
          let val () = checkNfEltDim ("QuatAlg.hilbertSymbolNf", k, #gen pr) in
            Nf.hilbert (k, a, b, SOME pr)
          end
      | RealNf idx =>
          let
            val (r1, _) = Nf.sign k
          in
            if idx < 0 orelse idx >= r1 then
              MathError.raiseError (MathError.Domain, "QuatAlg.hilbertSymbolNf",
                "real place index out of range")
            else
              let
                val sa = Vector.sub (Nf.eltSign (k, a), idx)
                val sb = Vector.sub (Nf.eltSign (k, b), idx)
              in
                if sa < 0 andalso sb < 0 then ~1 else 1
              end
          end
    end

  fun fromHilbertNf (k : Nf.t, a : Nf.elt, b : Nf.elt) : quat_nf =
    let
      val () = checkNfEltDim ("QuatAlg.fromHilbertNf", k, a)
      val () = checkNfEltDim ("QuatAlg.fromHilbertNf", k, b)
      val () =
        if nfIsZero a orelse nfIsZero b then
          MathError.raiseError (MathError.Domain, "QuatAlg.fromHilbertNf",
            "Hilbert symbol parameters must be nonzero")
        else ()
      val (r1, _) = Nf.sign k
      val sa = Nf.eltSign (k, a)
      val sb = Nf.eltSign (k, b)
      fun collectReals (i, acc) =
        if i >= r1 then List.rev acc
        else if Vector.sub (sa, i) < 0 andalso Vector.sub (sb, i) < 0 then
          collectReals (i + 1, i :: acc)
        else collectReals (i + 1, acc)
      val ramReals = collectReals (0, [])
      val na = Nf.eltNorm (k, a)
      val nb = Nf.eltNorm (k, b)
      val prodInt = IntInf.* (twoI,
        IntInf.* (IntInf.* (IntInf.abs (R.num na), R.den na),
                  IntInf.* (IntInf.abs (R.num nb), R.den nb)))
      val ratPrimes = sortUniqueInf (List.map #1 (#factors (FactorInt.factorInt prodInt)))
      val candPrs = List.concat (List.map (fn p => Ideal.primeDec (k, p, NONE)) ratPrimes)
      val ramPrs = List.filter (fn pr => Nf.hilbert (k, a, b, SOME pr) < 0) candPrs
      val disc = List.foldl (fn (pr, acc) => Ideal.mul (k, acc, Ideal.fromPrime (k, pr)))
        (Ideal.fromInt (k, oneI)) ramPrs
    in
      {center = k, a = a, b = b, ramPrimes = ramPrs, ramReals = ramReals, disc = disc}
    end

  fun fromDiscNf (k : Nf.t, ramPrimes : Nf.prime_ideal list, ramRealsRaw : int list) : quat_nf =
    let
      val (r1, _) = Nf.sign k
      val ramReals = sortUniqueInt ramRealsRaw
      val () = List.app (fn i =>
        if i < 0 orelse i >= r1 then
          MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscNf", "real place index out of range")
        else ()) ramReals
      val () =
        if List.length ramReals <> List.length ramRealsRaw then
          MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscNf", "duplicate real place")
        else ()
      val total = List.length ramPrimes + List.length ramReals
      val () =
        if total mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscNf",
            "total number of ramified places must be even")
        else ()
    in
      if List.null ramPrimes andalso List.null ramReals then
        fromHilbertNf (k, Nf.one k, Nf.one k)
      else
        let
          val m1 = nfFromInt (k, IntInf.fromInt ~1)
          fun samePrimeList (l1 : Nf.prime_ideal list, l2 : Nf.prime_ideal list) : bool =
            List.length l1 = List.length l2 andalso
            List.all (fn p1 => List.exists (fn p2 =>
              Ideal.fromPrime (k, p1) = Ideal.fromPrime (k, p2)) l2) l1
          val fastHit =
            if List.null ramPrimes andalso List.length ramReals = r1 then
              let val cand = fromHilbertNf (k, m1, m1) in
                if List.null (#ramPrimes cand) andalso #ramReals cand = ramReals then SOME cand
                else NONE
              end
            else NONE
        in
          case fastHit of
            SOME q => q
          | NONE =>
              let
                val realHasse = Vector.tabulate (r1, fn i =>
                  if List.exists (fn j => j = i) ramReals then 1 else 0)
                val finHasse = List.map (fn pr => (pr, 1)) ramPrimes
                val cs = CsAlg.initFromHasse {
                  center = k, degree = 2,
                  finiteHasse = finHasse,
                  realHasse = realHasse,
                  maxOrder = false
                }
              in
                case CsAlg.isQuatAlg cs of
                  SOME (a, b) =>
                    let val q = fromHilbertNf (k, a, b) in
                      if samePrimeList (#ramPrimes q, ramPrimes) andalso #ramReals q = ramReals then q
                      else MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscNf",
                             "constructed algebra did not match target ramification")
                    end
                | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.fromDiscNf",
                            "failed to extract quaternion presentation")
              end
        end
    end

  fun centerNf (alg : quat_nf) : Nf.t = #center alg
  fun paramsNf (alg : quat_nf) : Nf.elt * Nf.elt = (#a alg, #b alg)
  fun zeroNf (alg : quat_nf) : elt_nf = let val z = Nf.zero (#center alg) in EltNf (z, z, z, z) end
  fun oneNf (alg : quat_nf) : elt_nf = let val z = Nf.zero (#center alg) in EltNf (Nf.one (#center alg), z, z, z) end
  fun iGenNf (alg : quat_nf) : elt_nf = let val z = Nf.zero (#center alg) in EltNf (z, Nf.one (#center alg), z, z) end
  fun jGenNf (alg : quat_nf) : elt_nf = let val z = Nf.zero (#center alg) in EltNf (z, z, Nf.one (#center alg), z) end
  fun kGenNf (alg : quat_nf) : elt_nf = let val z = Nf.zero (#center alg) in EltNf (z, z, z, Nf.one (#center alg)) end
  fun fromBaseNf (alg : quat_nf, c : Nf.elt) : elt_nf =
    let val z = Nf.zero (#center alg) in EltNf (c, z, z, z) end
  fun fromCoordsNf (x0, x1, x2, x3) : elt_nf = EltNf (x0, x1, x2, x3)
  fun toCoordsNf (EltNf (x0, x1, x2, x3)) = (x0, x1, x2, x3)

  fun eltNfToVec (EltNf (x0, x1, x2, x3)) : Nf.elt vector =
    Vector.fromList [x0, x1, x2, x3]

  fun vecToEltNf (v : Nf.elt vector) : elt_nf =
    EltNf (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))

  fun addNf (alg : quat_nf, EltNf (x0, x1, x2, x3), EltNf (y0, y1, y2, y3)) : elt_nf =
    let val k = #center alg in
      EltNf (Nf.eltAdd (k, x0, y0), Nf.eltAdd (k, x1, y1),
             Nf.eltAdd (k, x2, y2), Nf.eltAdd (k, x3, y3))
    end

  fun subNf (alg : quat_nf, EltNf (x0, x1, x2, x3), EltNf (y0, y1, y2, y3)) : elt_nf =
    let val k = #center alg in
      EltNf (Nf.eltSub (k, x0, y0), Nf.eltSub (k, x1, y1),
             Nf.eltSub (k, x2, y2), Nf.eltSub (k, x3, y3))
    end

  fun negNf (alg : quat_nf, EltNf (x0, x1, x2, x3)) : elt_nf =
    let val k = #center alg val z = Nf.zero k in
      EltNf (Nf.eltSub (k, z, x0), Nf.eltSub (k, z, x1),
             Nf.eltSub (k, z, x2), Nf.eltSub (k, z, x3))
    end

  fun scaleNf (alg : quat_nf, c : Nf.elt, EltNf (x0, x1, x2, x3)) : elt_nf =
    let val k = #center alg in
      EltNf (Nf.eltMul (k, c, x0), Nf.eltMul (k, c, x1),
             Nf.eltMul (k, c, x2), Nf.eltMul (k, c, x3))
    end

  fun mulNf (alg : quat_nf, EltNf (x0, x1, x2, x3), EltNf (y0, y1, y2, y3)) : elt_nf =
    let
      val k = #center alg
      val a = #a alg
      val b = #b alg
      val ab = Nf.eltMul (k, a, b)
      fun add (u, v) = Nf.eltAdd (k, u, v)
      fun sub (u, v) = Nf.eltSub (k, u, v)
      fun mul (u, v) = Nf.eltMul (k, u, v)
      val z0 = sub (add (add (mul (x0, y0), mul (a, mul (x1, y1))), mul (b, mul (x2, y2))),
                    mul (ab, mul (x3, y3)))
      val z1 = add (sub (add (mul (x0, y1), mul (x1, y0)), mul (b, mul (x2, y3))),
                    mul (b, mul (x3, y2)))
      val z2 = sub (add (add (mul (x0, y2), mul (x2, y0)), mul (a, mul (x1, y3))),
                    mul (a, mul (x3, y1)))
      val z3 = sub (add (add (mul (x0, y3), mul (x3, y0)), mul (x1, y2)),
                    mul (x2, y1))
    in
      EltNf (z0, z1, z2, z3)
    end

  fun sqrNf (alg : quat_nf, x : elt_nf) : elt_nf = mulNf (alg, x, x)

  fun traceNf (alg : quat_nf, EltNf (x0, _, _, _)) : Nf.elt =
    Nf.eltAdd (#center alg, x0, x0)

  fun normNf (alg : quat_nf, EltNf (x0, x1, x2, x3)) : Nf.elt =
    let
      val k = #center alg
      val a = #a alg
      val b = #b alg
      fun add (u, v) = Nf.eltAdd (k, u, v)
      fun sub (u, v) = Nf.eltSub (k, u, v)
      fun mul (u, v) = Nf.eltMul (k, u, v)
    in
      add (sub (sub (mul (x0, x0), mul (a, mul (x1, x1))), mul (b, mul (x2, x2))),
           mul (mul (a, b), mul (x3, x3)))
    end

  fun conjugateNf (alg : quat_nf, EltNf (x0, x1, x2, x3)) : elt_nf =
    let val k = #center alg val z = Nf.zero k in
      EltNf (x0, Nf.eltSub (k, z, x1), Nf.eltSub (k, z, x2), Nf.eltSub (k, z, x3))
    end

  fun charPolyNf (alg : quat_nf, x : elt_nf) : Nf.elt PolyCtx.poly =
    let
      val k = #center alg
      val rCtx = #ring (Nf.fieldCtx k)
    in
      PolyCtx.normalize rCtx (Vector.fromList [
        normNf (alg, x), Nf.eltSub (k, Nf.zero k, traceNf (alg, x)), Nf.one k
      ])
    end

  fun invOptNf (alg : quat_nf, x : elt_nf) : elt_nf option =
    let
      val k = #center alg
      val n = normNf (alg, x)
    in
      if nfIsZero n then NONE
      else SOME (scaleNf (alg, Nf.eltDiv (k, Nf.one k, n), conjugateNf (alg, x)))
    end

  fun powNf (alg : quat_nf, x : elt_nf, n : IntInf.int) : elt_nf =
    if n = zeroI then oneNf alg
    else if IntInf.< (n, zeroI) then
      (case invOptNf (alg, x) of
         NONE => MathError.raiseError (MathError.DivByZero, "QuatAlg.powNf", "element not invertible")
       | SOME xInv => powNf (alg, xInv, IntInf.~ n))
    else
      let
        fun go (base, e, acc) =
          if e <= zeroI then acc
          else
            let val acc' = if IntInf.rem (e, twoI) = oneI then mulNf (alg, acc, base) else acc in
              if e = oneI then acc'
              else go (sqrNf (alg, base), IntInf.quot (e, twoI), acc')
            end
      in
        go (x, n, oneNf alg)
      end

  fun ramifiedPlacesNf (alg : quat_nf) : nf_place list =
    List.map FiniteNf (#ramPrimes alg) @ List.map RealNf (#ramReals alg)

  fun discriminantNf (alg : quat_nf) : Ideal.t = #disc alg

  fun isDefiniteNf (alg : quat_nf) : bool =
    let val (r1, r2) = Nf.sign (#center alg) in
      r2 = 0 andalso List.length (#ramReals alg) = r1
    end

  fun isSplitNf (alg : quat_nf) : bool =
    List.null (#ramPrimes alg) andalso List.null (#ramReals alg)

  fun normSpaceNf (alg : quat_nf) : Nf.elt MatCtx.mat =
    let
      val k = #center alg
      val z = Nf.zero k
      val o1 = Nf.one k
      val a = #a alg
      val b = #b alg
    in
      Vector.fromList [
        Vector.fromList [o1, z, z, z],
        Vector.fromList [z, Nf.eltSub (k, z, a), z, z],
        Vector.fromList [z, z, Nf.eltSub (k, z, b), z],
        Vector.fromList [z, z, z, Nf.eltMul (k, a, b)]
      ]
    end

  fun normConicNf (alg : quat_nf) : Nf.elt MatCtx.mat =
    let
      val k = #center alg
      val z = Nf.zero k
      val a = #a alg
      val b = #b alg
    in
      Vector.fromList [
        Vector.fromList [a, z, z],
        Vector.fromList [z, b, z],
        Vector.fromList [z, z, Nf.eltSub (k, z, Nf.eltMul (k, a, b))]
      ]
    end

  fun toCsAlgNf (alg : quat_nf) : CsAlg.t =
    CsAlg.initQuaternion {center = #center alg, a = #a alg, b = #b alg, maxOrder = true}

  fun isMatrixRingNf (alg : quat_nf) : matrix_iso_nf option =
    if not (isSplitNf alg) then NONE
    else
      let
        val k = #center alg
        val fctx = Nf.fieldCtx k
        val rctx = #ring fctx
        val z = Nf.zero k
        val o1 = Nf.one k
        val a = #a alg
        val b = #b alg
        fun mkMat (m00, m01, m10, m11) =
          Vector.fromList [Vector.fromList [m00, m01], Vector.fromList [m10, m11]]
        fun buildIsoFromImgs (img1, imgI, imgJ, imgK) : matrix_iso_nf =
          let
            val imgs = Vector.fromList [img1, imgI, imgJ, imgK]
            fun flat (m : Nf.elt MatCtx.mat) =
              Vector.fromList [Vector.sub (Vector.sub (m, 0), 0), Vector.sub (Vector.sub (m, 0), 1),
                               Vector.sub (Vector.sub (m, 1), 0), Vector.sub (Vector.sub (m, 1), 1)]
            val fwd = Vector.map flat imgs
            val invFwd =
              case MatCtx.invOpt fctx fwd of
                SOME m => m
              | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.isMatrixRingNf",
                          "splitting matrix is singular")
            fun scaleM (c, m) = Vector.map (Vector.map (fn v => Nf.eltMul (k, c, v))) m
            fun toMatrix (EltNf (x0, x1, x2, x3)) =
              MatCtx.add rctx (
                MatCtx.add rctx (scaleM (x0, img1), scaleM (x1, imgI)),
                MatCtx.add rctx (scaleM (x2, imgJ), scaleM (x3, imgK)))
            fun fromMatrix (m : Nf.elt MatCtx.mat) =
              if Vector.length m <> 2 orelse Vector.length (Vector.sub (m, 0)) <> 2 orelse
                 Vector.length (Vector.sub (m, 1)) <> 2 then
                MathError.raiseError (MathError.DimensionMismatch, "QuatAlg.isMatrixRingNf.fromMatrix",
                  "expected 2x2 matrix")
              else
                let
                  val res = MatCtx.mul rctx (Vector.fromList [flat m], invFwd)
                  val row = Vector.sub (res, 0)
                in
                  EltNf (Vector.sub (row, 0), Vector.sub (row, 1),
                         Vector.sub (row, 2), Vector.sub (row, 3))
                end
          in
            {toMatrix = toMatrix, fromMatrix = fromMatrix}
          end
      in
        case Nf.eltIsSquare (k, a) of
          SOME s =>
            SOME (buildIsoFromImgs (
              mkMat (o1, z, z, o1),
              mkMat (s, z, z, Nf.eltSub (k, z, s)),
              mkMat (z, b, o1, z),
              mkMat (z, Nf.eltMul (k, s, b), Nf.eltSub (k, z, s), z)))
        | NONE =>
            (case Nf.eltIsSquare (k, b) of
               SOME s =>
                 SOME (buildIsoFromImgs (
                   mkMat (o1, z, z, o1),
                   mkMat (z, a, o1, z),
                   mkMat (s, z, z, Nf.eltSub (k, z, s)),
                   mkMat (z, Nf.eltSub (k, z, Nf.eltMul (k, a, s)), s, z)))
             | NONE =>
                 let
                   val cs = CsAlg.initQuaternion {center = k, a = a, b = b, maxOrder = false}
                 in
                   case CsAlg.split cs of
                     NONE => NONE
                   | SOME phi =>
                       let
                         fun qImg coords =
                           phi (CsAlg.basisToAlg (cs, CsAlg.quatToBasis (cs, coords)))
                         val img1 = qImg (Vector.fromList [o1, z, z, z])
                         val imgI = qImg (Vector.fromList [z, o1, z, z])
                         val imgJ = qImg (Vector.fromList [z, z, o1, z])
                         val imgK = qImg (Vector.fromList [z, z, z, o1])
                       in
                         SOME (buildIsoFromImgs (img1, imgI, imgJ, imgK))
                       end
                 end)
      end

  (* ---- O_K-orders and ideals via ModDed pseudomatrices ---- *)

  fun normalizePmNf (oper : string, k : Nf.t, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat)
        : (Nf.elt, Ideal.t) ModDed.pseudo_mat =
    let
      val dom = ModDed.nfDomain k
      val h = ModDed.pseudoHnf (dom, pm)
    in
      if Vector.length (#rows h) <> 4 orelse Vector.length (Vector.sub (#rows h, 0)) <> 4 then
        MathError.raiseError (MathError.Domain, oper, "pseudomatrix must have full rank 4 in K^4")
      else h
    end

  fun pmToModNf (k : Nf.t, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : (Nf.elt, Ideal.t) ModDed.t =
    ModDed.fromPseudoMat (ModDed.nfDomain k, pm)

  fun pmContainsNf (k : Nf.t, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat, x : elt_nf) : bool =
    ModDed.member (pmToModNf (k, pm), eltNfToVec x)

  fun pmEqualNf (k : Nf.t, pm1 : (Nf.elt, Ideal.t) ModDed.pseudo_mat,
                 pm2 : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : bool =
    ModDed.equal (pmToModNf (k, pm1), pmToModNf (k, pm2))

  fun pmMulNf (alg : quat_nf, pm1 : (Nf.elt, Ideal.t) ModDed.pseudo_mat,
               pm2 : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : (Nf.elt, Ideal.t) ModDed.pseudo_mat =
    let
      val k = #center alg
      val r1 = #rows pm1
      val i1 = #ideals pm1
      val r2 = #rows pm2
      val i2 = #ideals pm2
      val pairs = List.concat (List.tabulate (4, fn a =>
        List.tabulate (4, fn b =>
          let
            val prodElt = mulNf (alg, vecToEltNf (Vector.sub (r1, a)), vecToEltNf (Vector.sub (r2, b)))
            val prodIdl = Ideal.mul (k, Vector.sub (i1, a), Vector.sub (i2, b))
          in
            (eltNfToVec prodElt, prodIdl)
          end)))
      val pm = {rows = Vector.fromList (List.map #1 pairs),
                ideals = Vector.fromList (List.map #2 pairs)}
    in
      normalizePmNf ("QuatAlg.idealMulNf", k, pm)
    end

  fun pmConjNf (alg : quat_nf, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat)
        : (Nf.elt, Ideal.t) ModDed.pseudo_mat =
    let
      val k = #center alg
      val rows' = Vector.map (fn r => eltNfToVec (conjugateNf (alg, vecToEltNf r))) (#rows pm)
    in
      normalizePmNf ("QuatAlg.conjugateIdealNf", k, {rows = rows', ideals = #ideals pm})
    end

  (* Exact Dedekind dual colon: {x in K^4 : x * J <= I} (leftSide=true) or {x : J * x <= I} *)
  fun pmColonNf (alg : quat_nf, pmI : (Nf.elt, Ideal.t) ModDed.pseudo_mat,
                 pmJ : (Nf.elt, Ideal.t) ModDed.pseudo_mat, leftSide : bool)
        : (Nf.elt, Ideal.t) ModDed.pseudo_mat =
    let
      val k = #center alg
      val fctx = Nf.fieldCtx k
      val rctx = #ring fctx
      val std = Vector.fromList [oneNf alg, iGenNf alg, jGenNf alg, kGenNf alg]
      val vMat = #rows pmI
      val aIdls = #ideals pmI
      val wRows = #rows pmJ
      val bIdls = #ideals pmJ
      val vInv =
        case MatCtx.invOpt fctx vMat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.idealColonNf", "singular ideal pseudomatrix")
      (* x * (b_s * w_s) <= sum a_r * v_r  <=>  forall s, r: <x, ell_{s,r}> in a_r * b_s^-1
         <=> forall s, r: <x, (a_r^-1 * b_s) * ell_{s,r}> <= O_K *)
      val dualTerms = List.concat (List.tabulate (4, fn s =>
        let
          val ws = vecToEltNf (Vector.sub (wRows, s))
          val bs = Vector.sub (bIdls, s)
          val mulMat = Vector.tabulate (4, fn i =>
            let
              val ei = Vector.sub (std, i)
              val prod = if leftSide then mulNf (alg, ei, ws) else mulNf (alg, ws, ei)
            in
              eltNfToVec prod
            end)
          val cMat = MatCtx.mul rctx (mulMat, vInv)
        in
          List.tabulate (4, fn r =>
            let
              val ell = Vector.tabulate (4, fn i => Vector.sub (Vector.sub (cMat, i), r))
              val dualIdl = Ideal.divI (k, bs, Vector.sub (aIdls, r))
            in
              (ell, dualIdl)
            end)
        end))
      val dualPmRaw = {rows = Vector.fromList (List.map #1 dualTerms),
                       ideals = Vector.fromList (List.map #2 dualTerms)}
      val dualHnf = normalizePmNf ("QuatAlg.idealColonNf", k, dualPmRaw)
      val dRows = #rows dualHnf
      val dIdls = #ideals dualHnf
      val dInvT =
        case MatCtx.invOpt fctx dRows of
          SOME m => MatCtx.transpose m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.idealColonNf", "singular dual pseudomatrix")
      val resIdls = Vector.map (fn idl => Ideal.inv (k, idl)) dIdls
    in
      normalizePmNf ("QuatAlg.idealColonNf", k, {rows = dInvT, ideals = resIdls})
    end

  fun pmDiscNf (alg : quat_nf, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : Ideal.t =
    let
      val k = #center alg
      val fctx = Nf.fieldCtx k
      val rs = #rows pm
      val idls = #ideals pm
      val gMat = Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn s =>
          traceNf (alg, mulNf (alg, vecToEltNf (Vector.sub (rs, r)),
                               conjugateNf (alg, vecToEltNf (Vector.sub (rs, s)))))))
      val detG = MatCtx.det fctx gMat
      val idlProd = Vector.foldl (fn (idl, acc) => Ideal.mul (k, acc, idl)) (Ideal.fromInt (k, oneI)) idls
      val dSq = Ideal.mul (k, Ideal.hnf (k, [detG]), Ideal.mul (k, idlProd, idlProd))
    in
      case Ideal.isPower (k, dSq, 2) of
        SOME d => d
      | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.orderDiscriminantNf",
                  "order Gram discriminant ideal is not a square")
    end

  fun pmNormNf (alg : quat_nf, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : Ideal.t =
    let
      val k = #center alg
      val rs = #rows pm
      val idls = #ideals pm
      fun addNonZero (x : Nf.elt, idl : Ideal.t, accOpt : Ideal.t option) : Ideal.t option =
        if nfIsZero x then accOpt
        else
          let val term = Ideal.mul (k, Ideal.hnf (k, [x]), idl) in
            case accOpt of
              NONE => SOME term
            | SOME acc => SOME (Ideal.add (k, acc, term))
          end
      val acc1 =
        let
          fun loop (r, acc) =
            if r >= 4 then acc
            else
              let
                val ar = Vector.sub (idls, r)
                val nr = normNf (alg, vecToEltNf (Vector.sub (rs, r)))
              in
                loop (r + 1, addNonZero (nr, Ideal.mul (k, ar, ar), acc))
              end
        in
          loop (0, NONE)
        end
      val acc2 =
        let
          fun loopR (r, acc) =
            if r >= 4 then acc
            else
              let
                fun loopS (s, a2) =
                  if s >= 4 then a2
                  else
                    let
                      val tr = traceNf (alg, mulNf (alg, vecToEltNf (Vector.sub (rs, r)),
                                                    conjugateNf (alg, vecToEltNf (Vector.sub (rs, s)))))
                      val prodA = Ideal.mul (k, Vector.sub (idls, r), Vector.sub (idls, s))
                    in
                      loopS (s + 1, addNonZero (tr, prodA, a2))
                    end
              in
                loopR (r + 1, loopS (r + 1, acc))
              end
        in
          loopR (0, acc1)
        end
    in
      case acc2 of
        SOME idl => idl
      | NONE => Ideal.fromInt (k, zeroI)
    end

  fun orderFromPseudoMatNf (alg : quat_nf, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : order_nf =
    let
      val k = #center alg
      val h = normalizePmNf ("QuatAlg.orderFromPseudoMatNf", k, pm)
      val () =
        if not (pmContainsNf (k, h, oneNf alg)) then
          MathError.raiseError (MathError.Domain, "QuatAlg.orderFromPseudoMatNf",
            "pseudomatrix does not contain 1")
        else ()
      val prodH = pmMulNf (alg, h, h)
      val () =
        if not (pmEqualNf (k, prodH, h)) then
          MathError.raiseError (MathError.Domain, "QuatAlg.orderFromPseudoMatNf",
            "pseudomatrix is not closed under multiplication")
        else ()
    in
      {alg = alg, pm = h}
    end

  fun orderPseudoMatNf (ord : order_nf) = #pm ord
  fun orderAlgNf (ord : order_nf) = #alg ord
  fun orderEqualNf (o1 : order_nf, o2 : order_nf) : bool =
    sameQuatNf (#alg o1, #alg o2) andalso pmEqualNf (#center (#alg o1), #pm o1, #pm o2)
  fun orderContainsNf (ord : order_nf, x : elt_nf) : bool =
    pmContainsNf (#center (#alg ord), #pm ord, x)
  fun orderDiscriminantNf (ord : order_nf) : Ideal.t = pmDiscNf (#alg ord, #pm ord)

  fun orderLevelNf (ord : order_nf) : Ideal.t =
    let
      val k = #center (#alg ord)
      val dOrd = orderDiscriminantNf ord
      val dAlg = discriminantNf (#alg ord)
      val qIdl = Ideal.divI (k, dOrd, dAlg)
      val (_, den) = Ideal.numDen (k, qIdl)
    in
      if Ideal.norm (k, den) <> R.one then
        MathError.raiseError (MathError.Domain, "QuatAlg.orderLevelNf",
          "order discriminant is not divisible by algebra discriminant")
      else qIdl
    end

  fun isMaximalOrderNf (ord : order_nf) : bool =
    orderDiscriminantNf ord = discriminantNf (#alg ord)

  fun residueFieldFromNfModPr (k : Nf.t, pr : Nf.prime_ideal, mp : Nf.modpr) : FiniteField.field =
    let
      val p = #p pr
      val f = #f pr
    in
      if f = 1 then FiniteField.init (p, 1)
      else
        let
          val ffTmp = FiniteField.init (p, f)
          val tElt = FiniteField.fromCoeffs (ffTmp, Vector.fromList [zeroI, oneI])
          val genK = Nf.modPrLift (k, tElt, mp)
          val genFPow = Nf.eltPowModPr (k, genK, IntInf.fromInt f, mp)
          val remFF = Nf.modPr (k, genFPow, mp)
          val remCs = FiniteField.toCoeffs (ffTmp, remFF)
          val modCoeffs = Vector.tabulate (f + 1, fn i =>
            if i = f then oneI
            else
              let val ci = if i < Vector.length remCs then Vector.sub (remCs, i) else zeroI in
                modPos (IntInf.~ ci, p)
              end)
        in
          FiniteField.fromPoly (p, modCoeffs)
        end
    end

  (* Build local pr-basis [e0, e1, e2, e3] of O/pr*O with e_r in O and v_pr(coeff) = v_pr(a_r) *)
  fun localPrBasisNf (ord : order_nf, pr : Nf.prime_ideal) : elt_nf vector =
    let
      val alg = #alg ord
      val k = #center alg
      val prIdl = Ideal.fromPrime (k, pr)
      val rs = #rows (#pm ord)
      val idls = #ideals (#pm ord)
    in
      Vector.tabulate (4, fn r =>
        let
          val ar = Vector.sub (idls, r)
          val alpha = Ideal.coprime (k, Ideal.inv (k, ar), prIdl)
        in
          scaleNf (alg, alpha, vecToEltNf (Vector.sub (rs, r)))
        end)
    end

  fun analyzeOrderModPrNf (ord : order_nf, pr : Nf.prime_ideal)
        : {localBasis : elt_nf vector, mp : Nf.modpr, ff : FiniteField.field,
           analysis : FiniteField.elt residue_analysis} =
    let
      val alg = #alg ord
      val k = #center alg
      val fctxK = Nf.fieldCtx k
      val mp = Nf.modPrInit (k, pr)
      val ff = residueFieldFromNfModPr (k, pr, mp)
      val ffCtx = FiniteField.finiteFieldCtx ff
      val eBasis = localPrBasisNf (ord, pr)
      val eMat = Vector.map eltNfToVec eBasis
      val eMatInv =
        case MatCtx.invOpt fctxK eMat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.analyzeOrderModPrNf",
                    "singular local basis")
      fun eltToFFCoords (x : elt_nf) : FiniteField.elt vector =
        let
          val row = Vector.sub (MatCtx.mul (#ring fctxK) (Vector.fromList [eltNfToVec x], eMatInv), 0)
        in
          Vector.map (fn c => Nf.modPr (k, c, mp)) row
        end
      val mulTabs = Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn s =>
          eltToFFCoords (mulNf (alg, Vector.sub (eBasis, r), Vector.sub (eBasis, s)))))
      fun mulA (x : FiniteField.elt vector, y : FiniteField.elt vector) : FiniteField.elt vector =
        Vector.tabulate (4, fn t =>
          let
            fun sumR (r, acc) =
              if r >= 4 then acc
              else
                let val xr = Vector.sub (x, r) in
                  if FiniteField.isZero xr then sumR (r + 1, acc)
                  else
                    let
                      fun sumS (s, a2) =
                        if s >= 4 then a2
                        else
                          let
                            val ys = Vector.sub (y, s)
                            val c = Vector.sub (Vector.sub (Vector.sub (mulTabs, r), s), t)
                          in
                            sumS (s + 1, FiniteField.add (ff, a2,
                              FiniteField.mul (ff, FiniteField.mul (ff, xr, ys), c)))
                          end
                    in
                      sumR (r + 1, sumS (0, acc))
                    end
                end
          in
            sumR (0, FiniteField.zero ff)
          end)
      val trdVals = Vector.map (fn e => Nf.modPr (k, traceNf (alg, e), mp)) eBasis
      fun trdA (v : FiniteField.elt vector) : FiniteField.elt =
        let
          fun go (i, acc) =
            if i >= 4 then acc
            else go (i + 1, FiniteField.add (ff, acc,
              FiniteField.mul (ff, Vector.sub (v, i), Vector.sub (trdVals, i))))
        in
          go (0, FiniteField.zero ff)
        end
      fun liftVec (v : FiniteField.elt vector) : elt_nf =
        let
          fun go (i, acc) =
            if i >= 4 then acc
            else
              let val ci = Nf.modPrLift (k, Vector.sub (v, i), mp) in
                go (i + 1, addNf (alg, acc, scaleNf (alg, ci, Vector.sub (eBasis, i))))
              end
        in
          go (0, zeroNf alg)
        end
      fun nrdA (v : FiniteField.elt vector) : FiniteField.elt =
        Nf.modPr (k, normNf (alg, liftVec v), mp)
      fun trdPair (u, v) = trdA (mulA (u, v))
      val oneVec = eltToFFCoords (oneNf alg)
      val analysis = analyzeResidue4 ffCtx {
        oneVec = oneVec,
        mulA = mulA,
        trdA = trdA,
        nrdA = nrdA,
        trdPair = trdPair
      }
    in
      {localBasis = eBasis, mp = mp, ff = ff, analysis = analysis}
    end

  fun liftFFVecInOrderNf (alg : quat_nf, localBasis : elt_nf vector, mp : Nf.modpr,
                          v : FiniteField.elt vector) : elt_nf =
    let
      val k = #center alg
      fun go (i, acc) =
        if i >= 4 then acc
        else
          let val ci = Nf.modPrLift (k, Vector.sub (v, i), mp) in
            go (i + 1, addNf (alg, acc, scaleNf (alg, ci, Vector.sub (localBasis, i))))
          end
    in
      go (0, zeroNf alg)
    end

  fun pMaximalOrderNf (ord : order_nf, pr : Nf.prime_ideal) : order_nf =
    let
      val alg = #alg ord
      val k = #center alg
      val () = checkNfEltDim ("QuatAlg.pMaximalOrderNf", k, #gen pr)
      val prIdl = Ideal.fromPrime (k, pr)
      val oneIdl = Ideal.fromInt (k, oneI)
      fun step (cur : order_nf) : order_nf =
        if Ideal.valAt (k, orderDiscriminantNf cur, pr) = 0 then cur
        else
          let
            val {localBasis, mp, analysis = {radical, classification}, ...} =
              analyzeOrderModPrNf (cur, pr)
          in
            if Vector.length radical = 0 then cur
            else
              let
                val curPm = #pm cur
                val prRows = #rows curPm
                val prIdls = Vector.map (fn idl => Ideal.mul (k, prIdl, idl)) (#ideals curPm)
                val radRows = Vector.map (fn rv =>
                  eltNfToVec (liftFFVecInOrderNf (alg, localBasis, mp, rv))) radical
                val radIdls = Vector.tabulate (Vector.length radRows, fn _ => oneIdl)
                val ipPm = normalizePmNf ("QuatAlg.pMaximalOrderNf", k, {
                  rows = Vector.concat [prRows, radRows],
                  ideals = Vector.concat [prIdls, radIdls]
                })
                val nextPm = pmColonNf (alg, ipPm, ipPm, true)
                val nextOrd = {alg = alg, pm = nextPm}
              in
                if not (orderEqualNf (nextOrd, cur)) then step nextOrd
                else
                  case classification of
                    ResField2 => cur
                  | ResMatrix _ => cur
                  | ResSplit2 eVec =>
                      let
                        val eElt = liftFFVecInOrderNf (alg, localBasis, mp, eVec)
                        val oeRows = Vector.map (fn r =>
                          eltNfToVec (mulNf (alg, vecToEltNf r, eElt))) (#rows curPm)
                        val mPm = normalizePmNf ("QuatAlg.pMaximalOrderNf", k, {
                          rows = Vector.concat [oeRows, #rows ipPm],
                          ideals = Vector.concat [#ideals curPm, #ideals ipPm]
                        })
                        val maxPm = pmColonNf (alg, mPm, mPm, false)
                      in
                        step {alg = alg, pm = maxPm}
                      end
                  | ResLocal1 => cur
              end
          end
    in
      step ord
    end

  fun maximalOrderNf (alg : quat_nf) : order_nf =
    let
      val k = #center alg
      val cs = CsAlg.initQuaternion {center = k, a = #a alg, b = #b alg, maxOrder = true}
      val dimQ = RatMat.rows (CsAlg.basis cs)
      val oneIdl = Ideal.fromInt (k, oneI)
      val rows = Vector.tabulate (dimQ, fn j =>
        let
          val ej = Vector.tabulate (dimQ, fn i => if i = j then R.one else R.zero)
        in
          CsAlg.basisToQuat (cs, ej)
        end)
      val ideals = Vector.tabulate (dimQ, fn _ => oneIdl)
      val pm = normalizePmNf ("QuatAlg.maximalOrderNf", k, {rows = rows, ideals = ideals})
    in
      {alg = alg, pm = pm}
    end

  fun isEichlerOrderNf (ord : order_nf) : bool =
    let
      val k = #center (#alg ord)
      val dOrd = orderDiscriminantNf ord
      val dAlg = discriminantNf (#alg ord)
      val qIdl = Ideal.divI (k, dOrd, dAlg)
      val (_, den) = Ideal.numDen (k, qIdl)
    in
      if Ideal.norm (k, den) <> R.one then false
      else
        let
          val facs = Ideal.factor (k, dOrd)
          fun checkPr (pr : Nf.prime_ideal, e : int) : bool =
            if Ideal.valAt (k, dAlg, pr) > 0 then e = 1
            else
              case #classification (#analysis (analyzeOrderModPrNf (ord, pr))) of
                ResSplit2 _ => true
              | ResMatrix _ => true
              | _ => false
        in
          List.all checkPr facs
        end
    end

  fun orderIntersectionNf (o1 : order_nf, o2 : order_nf) : order_nf =
    let
      val () = checkSameQuatNf ("QuatAlg.orderIntersectionNf", #alg o1, #alg o2)
      val k = #center (#alg o1)
      val m1 = pmToModNf (k, #pm o1)
      val m2 = pmToModNf (k, #pm o2)
      val pmInter = ModDed.generatorPseudoMat (ModDed.intersect (m1, m2))
    in
      {alg = #alg o1, pm = pmInter}
    end

  fun eichlerOrderNf (omax : order_nf, levelIdeal : Ideal.t) : order_nf =
    let
      val alg = #alg omax
      val k = #center alg
      val dAlg = discriminantNf alg
      val () =
        if not (isMaximalOrderNf omax) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderNf",
            "base order must be maximal")
        else ()
      val (numIdl, denIdl) = Ideal.numDen (k, levelIdeal)
      val () =
        if Ideal.norm (k, levelIdeal) = R.zero orelse Ideal.norm (k, denIdl) <> R.one then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderNf",
            "level ideal must be nonzero integral")
        else if Ideal.add (k, numIdl, dAlg) <> Ideal.fromInt (k, oneI) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderNf",
            "level ideal must be coprime to algebra discriminant")
        else ()
      val facs = Ideal.factor (k, numIdl)
      val pmO = #pm omax
      val threeK = nfFromInt (k, threeI)
      val twoK = nfFromInt (k, twoI)
      fun eichlerAtPrPow (pr : Nf.prime_ideal, ePow : int) : order_nf =
        let
          val {localBasis, mp, analysis = {classification, ...}, ...} =
            analyzeOrderModPrNf (omax, pr)
          val peIdl = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt ePow)
          val (peMat, _) = Ideal.toMatrix peIdl
          val fctxK = Nf.fieldCtx k
          val eMat = Vector.map eltNfToVec localBasis
          val eMatInv =
            case MatCtx.invOpt fctxK eMat of
              SOME m => m
            | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.eichlerOrderNf", "singular local basis")
          fun reduceModPe (x : elt_nf) : elt_nf =
            let
              val coords = Vector.sub (MatCtx.mul (#ring fctxK) (Vector.fromList [eltNfToVec x], eMatInv), 0)
              val redCs = Vector.map (fn c =>
                if Vector.all (fn r => R.den r = oneI) (Nf.toCoords c)
                then Nf.eltReduce (k, c, peMat)
                else c) coords
              fun build (i, acc) =
                if i >= 4 then acc
                else build (i + 1, addNf (alg, acc, scaleNf (alg, Vector.sub (redCs, i), Vector.sub (localBasis, i))))
            in
              build (0, zeroNf alg)
            end
        in
          case classification of
            ResMatrix (e11Vec, _) =>
              let
                val eInit = liftFFVecInOrderNf (alg, localBasis, mp, e11Vec)
                fun hensel (cur : elt_nf, kPow : int) : elt_nf =
                  if kPow >= ePow then cur
                  else
                    let
                      val cur2 = sqrNf (alg, cur)
                      val cur3 = mulNf (alg, cur2, cur)
                      val next = reduceModPe (
                        subNf (alg, scaleNf (alg, threeK, cur2), scaleNf (alg, twoK, cur3)))
                    in
                      hensel (next, 2 * kPow)
                    end
                val eLifted = hensel (eInit, 1)
                val eRows = Vector.map (fn r =>
                  eltNfToVec (mulNf (alg, eLifted, vecToEltNf r))) (#rows pmO)
                val peIdls = Vector.map (fn idl => Ideal.mul (k, peIdl, idl)) (#ideals pmO)
                val lPm = normalizePmNf ("QuatAlg.eichlerOrderNf", k, {
                  rows = Vector.concat [eRows, #rows pmO],
                  ideals = Vector.concat [#ideals pmO, peIdls]
                })
                val oLPm = pmColonNf (alg, lPm, lPm, true)
              in
                orderIntersectionNf (omax, {alg = alg, pm = oLPm})
              end
          | _ => MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderNf",
                   "maximal order failed to split modulo unramified prime ideal")
        end
    in
      List.foldl (fn ((pr, e), acc) =>
        orderIntersectionNf (acc, eichlerAtPrPow (pr, e))) omax facs
    end

  fun idealFromOrderNf (ord : order_nf) : ideal_nf = ord

  fun idealFromPseudoMatNf (alg : quat_nf, pm : (Nf.elt, Ideal.t) ModDed.pseudo_mat) : ideal_nf =
    {alg = alg, pm = normalizePmNf ("QuatAlg.idealFromPseudoMatNf", #center alg, pm)}

  fun idealPseudoMatNf (idl : ideal_nf) = #pm idl
  fun idealAlgNf (idl : ideal_nf) = #alg idl

  fun idealFromGensNf (ord : order_nf, gens : elt_nf list) : ideal_nf =
    let
      val alg = #alg ord
      val k = #center alg
      val pmO = #pm ord
      val rO = #rows pmO
      val iO = #ideals pmO
      val pairs = List.concat (List.map (fn g =>
        List.tabulate (4, fn i =>
          (eltNfToVec (mulNf (alg, vecToEltNf (Vector.sub (rO, i)), g)), Vector.sub (iO, i)))) gens)
      val pm = normalizePmNf ("QuatAlg.idealFromGensNf", k, {
        rows = Vector.fromList (List.map #1 pairs),
        ideals = Vector.fromList (List.map #2 pairs)
      })
    in
      {alg = alg, pm = pm}
    end

  fun idealEqualNf (i1 : ideal_nf, i2 : ideal_nf) : bool =
    sameQuatNf (#alg i1, #alg i2) andalso pmEqualNf (#center (#alg i1), #pm i1, #pm i2)

  fun idealContainsNf (idl : ideal_nf, x : elt_nf) : bool =
    pmContainsNf (#center (#alg idl), #pm idl, x)

  fun idealSubsetNf (i1 : ideal_nf, i2 : ideal_nf) : bool =
    let
      val () = checkSameQuatNf ("QuatAlg.idealSubsetNf", #alg i1, #alg i2)
      val k = #center (#alg i1)
    in
      ModDed.isSubmodule (pmToModNf (k, #pm i1), pmToModNf (k, #pm i2))
    end

  fun idealNormNf (idl : ideal_nf) : Ideal.t = pmNormNf (#alg idl, #pm idl)

  fun leftOrderNf (idl : ideal_nf) : order_nf =
    {alg = #alg idl, pm = pmColonNf (#alg idl, #pm idl, #pm idl, true)}

  fun rightOrderNf (idl : ideal_nf) : order_nf =
    {alg = #alg idl, pm = pmColonNf (#alg idl, #pm idl, #pm idl, false)}

  fun conjugateIdealNf (idl : ideal_nf) : ideal_nf =
    {alg = #alg idl, pm = pmConjNf (#alg idl, #pm idl)}

  fun idealAddNf (i1 : ideal_nf, i2 : ideal_nf) : ideal_nf =
    let
      val () = checkSameQuatNf ("QuatAlg.idealAddNf", #alg i1, #alg i2)
      val k = #center (#alg i1)
      val m = ModDed.sum (pmToModNf (k, #pm i1), pmToModNf (k, #pm i2))
    in
      {alg = #alg i1, pm = ModDed.generatorPseudoMat m}
    end

  fun idealIntersectNf (i1 : ideal_nf, i2 : ideal_nf) : ideal_nf =
    let
      val () = checkSameQuatNf ("QuatAlg.idealIntersectNf", #alg i1, #alg i2)
      val k = #center (#alg i1)
      val m = ModDed.intersect (pmToModNf (k, #pm i1), pmToModNf (k, #pm i2))
    in
      {alg = #alg i1, pm = ModDed.generatorPseudoMat m}
    end

  fun idealMulNf (i1 : ideal_nf, i2 : ideal_nf) : ideal_nf =
    let val () = checkSameQuatNf ("QuatAlg.idealMulNf", #alg i1, #alg i2) in
      {alg = #alg i1, pm = pmMulNf (#alg i1, #pm i1, #pm i2)}
    end

  fun idealColonLeftNf (i1 : ideal_nf, i2 : ideal_nf) : ideal_nf =
    let val () = checkSameQuatNf ("QuatAlg.idealColonLeftNf", #alg i1, #alg i2) in
      {alg = #alg i1, pm = pmColonNf (#alg i1, #pm i1, #pm i2, true)}
    end

  fun idealColonRightNf (i1 : ideal_nf, i2 : ideal_nf) : ideal_nf =
    let val () = checkSameQuatNf ("QuatAlg.idealColonRightNf", #alg i1, #alg i2) in
      {alg = #alg i1, pm = pmColonNf (#alg i1, #pm i1, #pm i2, false)}
    end

  fun scaleIdealByNfIdl (idl : ideal_nf, cIdl : Ideal.t) : ideal_nf =
    let
      val k = #center (#alg idl)
      val pm = #pm idl
      val idls' = Vector.map (fn a => Ideal.mul (k, cIdl, a)) (#ideals pm)
    in
      {alg = #alg idl, pm = normalizePmNf ("QuatAlg.scaleIdealByNfIdl", k, {rows = #rows pm, ideals = idls'})}
    end

  fun makeIntegralInNf (ord : order_nf, idl : ideal_nf) : ideal_nf =
    let
      val k = #center (#alg ord)
    in
      if idealSubsetNf (idl, idealFromOrderNf ord) then idl
      else
        let
          val snfRes = ModDed.pseudoSnf (ModDed.nfDomain k, #pm (idealAddNf (idealFromOrderNf ord, idl)), #pm ord)
          val denomIdl = List.foldl (fn (d, acc) => Ideal.mul (k, acc, d)) (Ideal.fromInt (k, oneI)) (#invariantFactors snfRes)
        in
          scaleIdealByNfIdl (idl, denomIdl)
        end
    end

  fun localEichlerEndpointsNf (ord : order_nf, pr : Nf.prime_ideal) : order_nf * order_nf =
    let
      val alg = #alg ord
      val k = #center alg
      val prIdl = Ideal.fromPrime (k, pr)
      val oneIdl = Ideal.fromInt (k, oneI)
      fun climb (cur : order_nf, useFirst : bool) : order_nf =
        if Ideal.valAt (k, orderDiscriminantNf cur, pr) = 0 then cur
        else
          let
            val {localBasis, mp, analysis = {radical, classification}, ...} =
              analyzeOrderModPrNf (cur, pr)
          in
            case classification of
              ResSplit2 eVec =>
                let
                  val curPm = #pm cur
                  val prRows = #rows curPm
                  val prIdls = Vector.map (fn idl => Ideal.mul (k, prIdl, idl)) (#ideals curPm)
                  val radRows = Vector.map (fn rv =>
                    eltNfToVec (liftFFVecInOrderNf (alg, localBasis, mp, rv))) radical
                  val radIdls = Vector.tabulate (Vector.length radRows, fn _ => oneIdl)
                  val ipPm = normalizePmNf ("QuatAlg.localEichlerEndpointsNf", k, {
                    rows = Vector.concat [prRows, radRows],
                    ideals = Vector.concat [prIdls, radIdls]
                  })
                  val e1 = liftFFVecInOrderNf (alg, localBasis, mp, eVec)
                  val e2 = subNf (alg, oneNf alg, e1)
                in
                  if useFirst then
                    let
                      val oeRows = Vector.map (fn r =>
                        eltNfToVec (mulNf (alg, vecToEltNf r, e1))) (#rows curPm)
                      val mPm = normalizePmNf ("QuatAlg.localEichlerEndpointsNf", k, {
                        rows = Vector.concat [oeRows, #rows ipPm],
                        ideals = Vector.concat [#ideals curPm, #ideals ipPm]
                      })
                      val nextPm = pmColonNf (alg, mPm, mPm, false)
                    in
                      climb ({alg = alg, pm = nextPm}, true)
                    end
                  else
                    let
                      val eoRows = Vector.map (fn r =>
                        eltNfToVec (mulNf (alg, e2, vecToEltNf r))) (#rows curPm)
                      val mPm = normalizePmNf ("QuatAlg.localEichlerEndpointsNf", k, {
                        rows = Vector.concat [eoRows, #rows ipPm],
                        ideals = Vector.concat [#ideals curPm, #ideals ipPm]
                      })
                      val nextPm = pmColonNf (alg, mPm, mPm, true)
                    in
                      climb ({alg = alg, pm = nextPm}, false)
                    end
                end
            | _ => pMaximalOrderNf (cur, pr)
          end
    in
      (climb (ord, true), climb (ord, false))
    end

  fun connectingIdealNf (o1 : order_nf, o2 : order_nf) : ideal_nf =
    let
      val () = checkSameQuatNf ("QuatAlg.connectingIdealNf", #alg o1, #alg o2)
      val k = #center (#alg o1)
      val d1 = orderDiscriminantNf o1
      val d2 = orderDiscriminantNf o2
      val () =
        if d1 <> d2 orelse not (isEichlerOrderNf o1) orelse not (isEichlerOrderNf o2) then
          MathError.raiseError (MathError.Domain, "QuatAlg.connectingIdealNf",
            "orders must be Eichler orders of the same discriminant")
        else ()
      val prod0 = makeIntegralInNf (o1, idealMulNf (idealFromOrderNf o1, idealFromOrderNf o2))
    in
      if orderEqualNf (leftOrderNf prod0, o1) andalso orderEqualNf (rightOrderNf prod0, o2) then prod0
      else
        let
          val levelIdl = orderLevelNf o1
          val facs = if levelIdl = Ideal.fromInt (k, oneI) then [] else Ideal.factor (k, levelIdl)
          fun fixAtPr ((pr, _), curI : ideal_nf) : ideal_nf =
            let
              val (m1a, m1b) = localEichlerEndpointsNf (o1, pr)
              val (m2a, m2b) = localEichlerEndpointsNf (o2, pr)
              val prIdl = Ideal.fromPrime (k, pr)
              fun scaleByPrPow (idl : ideal_nf, diff : int) : ideal_nf =
                if diff = 0 then idl
                else scaleIdealByNfIdl (idl, Ideal.pow (k, prIdl, IntInf.fromInt diff))
              fun tryPair (x1, x2, y1, y2) : ideal_nf option =
                let
                  val ia = idealMulNf (idealFromOrderNf x1, idealFromOrderNf x2)
                  val ib = idealMulNf (idealFromOrderNf y1, idealFromOrderNf y2)
                  val va = Ideal.valAt (k, idealNormNf ia, pr)
                  val vb = Ideal.valAt (k, idealNormNf ib, pr)
                  val cand = idealIntersectNf (ia, scaleByPrPow (ib, va - vb))
                  val lCand = leftOrderNf cand
                  val rCand = rightOrderNf cand
                in
                  if Ideal.valAt (k, orderDiscriminantNf lCand, pr) = Ideal.valAt (k, d1, pr) andalso
                     orderEqualNf (orderIntersectionNf (lCand, o1), o1) andalso
                     orderEqualNf (orderIntersectionNf (rCand, o2), o2) then
                    SOME cand
                  else NONE
                end
              val localBest =
                case tryPair (m1a, m2a, m1b, m2b) of
                  SOME c => c
                | NONE =>
                    (case tryPair (m1a, m2b, m1b, m2a) of
                       SOME c => c
                     | NONE => curI)
              val vCur = Ideal.valAt (k, idealNormNf curI, pr)
              val vLoc = Ideal.valAt (k, idealNormNf localBest, pr)
              val locAdj = scaleByPrPow (localBest, vCur - vLoc)
              val prodRes = idealMulNf (idealFromOrderNf o1, idealMulNf (locAdj, idealFromOrderNf o2))
            in
              if orderEqualNf (leftOrderNf prodRes, o1) andalso orderEqualNf (rightOrderNf prodRes, o2)
              then prodRes
              else idealIntersectNf (curI, locAdj)
            end
          val res = List.foldl fixAtPr prod0 facs
        in
          makeIntegralInNf (o1, res)
        end
    end

  (* ---- Definite NF arithmetic: Z-basis, Gram, units, zeta_K(-1), Eichler mass, classes ---- *)

  fun idealZBasisNf (idl : ideal_nf) : elt_nf vector =
    let
      val alg = #alg idl
      val k = #center alg
      val n = Nf.degree k
      val rs = #rows (#pm idl)
      val idls = #ideals (#pm idl)
      val zElts = List.concat (List.tabulate (4, fn r =>
        let
          val vr = vecToEltNf (Vector.sub (rs, r))
          val (hM, den) = Ideal.toMatrix (Vector.sub (idls, r))
        in
          List.tabulate (n, fn col =>
            let
              val wk = Nf.fromCoords (Vector.tabulate (n, fn row =>
                R.make (IntMat.sub (hM, row, col), den)))
            in
              scaleNf (alg, wk, vr)
            end)
        end))
    in
      Vector.fromList zElts
    end

  fun gramMatrixNfWithScale (idl : ideal_nf, nuInv : Nf.elt) : IntMat.t * elt_nf vector =
    let
      val alg = #alg idl
      val k = #center alg
      val zBas = idealZBasisNf idl
      val dim = Vector.length zBas
      fun entry (r, s) =
        let
          val prod = mulNf (alg, Vector.sub (zBas, r), conjugateNf (alg, Vector.sub (zBas, s)))
          val trK = traceNf (alg, prod)
          val trQ = Nf.eltTrace (k, Nf.eltMul (k, nuInv, trK))
        in
          if R.den trQ <> oneI then
            MathError.raiseError (MathError.Domain, "QuatAlg.gramMatrixNf",
              "scaled trace Gram entry is not an integer")
          else R.num trQ
        end
    in
      (IntMat.tabulate (dim, dim, entry), zBas)
    end

  fun eltFromZCoordsNf (alg : quat_nf, zBas : elt_nf vector, coords : IntInf.int vector) : elt_nf =
    let
      val k = #center alg
      val dim = Vector.length zBas
      fun go (i, acc) =
        if i >= dim then acc
        else
          let val ci = Vector.sub (coords, i) in
            if ci = zeroI then go (i + 1, acc)
            else go (i + 1, addNf (alg, acc, scaleNf (alg, nfFromInt (k, ci), Vector.sub (zBas, i))))
          end
    in
      go (0, zeroNf alg)
    end

  fun unitGroupNormOneNf (ord : order_nf) : elt_nf list =
    let
      val alg = #alg ord
      val k = #center alg
      val () =
        if not (isDefiniteNf alg) then
          MathError.raiseError (MathError.Domain, "QuatAlg.unitGroupNormOneNf",
            "unit group requires a totally definite quaternion algebra")
        else ()
      val n = Nf.degree k
      val (g, zBas) = gramMatrixNfWithScale (idealFromOrderNf ord, Nf.one k)
      val {vectors, ...} = Lattice.qfMinim {gram = g, boundOpt = SOME (IntInf.fromInt (2 * n)), maxVecsOpt = NONE}
    in
      List.concat (List.map (fn v =>
        let val u = eltFromZCoordsNf (alg, zBas, v) in
          [u, negNf (alg, u)]
        end) vectors)
    end

  (* Compute coset representatives of totally positive units modulo squares and sign matrix of unit generators *)
  fun totallyPositiveUnitCosets (bnf : Bnf.t)
        : {uGens : Nf.elt vector, signMatF2 : bool MatCtx.mat, posCosets : Nf.elt list} =
    let
      val k = Bnf.nf bnf
      val (r1, _) = Nf.sign k
      val m1 = nfFromInt (k, IntInf.fromInt ~1)
      val fu = Bnf.fundUnits bnf
      val uGens = Vector.fromList (m1 :: fu)
      val m = Vector.length uGens
      val f2 = #field RingCtx.gf2FiniteFieldCtx
      val signMat = Vector.tabulate (m, fn j =>
        let val sg = Nf.eltSign (k, Vector.sub (uGens, j)) in
          Vector.tabulate (r1, fn i => Vector.sub (sg, i) < 0)
        end)
      val ker = MatCtx.ker f2 signMat
      val kDim = Vector.length ker
      fun evalBitVec (bv : bool vector) : Nf.elt =
        let
          fun go (j, acc) =
            if j >= m then acc
            else if Vector.sub (bv, j) then go (j + 1, Nf.eltMul (k, acc, Vector.sub (uGens, j)))
            else go (j + 1, acc)
        in
          go (0, Nf.one k)
        end
      val basisUnits = List.tabulate (kDim, fn r => evalBitVec (Vector.sub (ker, r)))
      val posCosets = List.foldl (fn (u, acc) =>
        acc @ List.map (fn x => Nf.eltMul (k, x, u)) acc) [Nf.one k] basisUnits
    in
      {uGens = uGens, signMatF2 = signMat, posCosets = posCosets}
    end

  fun unitIndexNf (bnf : Bnf.t, ord : order_nf) : int =
    let
      val alg = #alg ord
      val k = #center alg
      val () =
        if not (isDefiniteNf alg) then
          MathError.raiseError (MathError.Domain, "QuatAlg.unitIndexNf",
            "unit index requires a totally definite quaternion algebra")
        else if Nf.pol (Bnf.nf bnf) <> Nf.pol k then
          MathError.raiseError (MathError.RingMismatch, "QuatAlg.unitIndexNf",
            "Bnf does not match center field")
        else ()
      val n = Nf.degree k
      val normOneCount = List.length (unitGroupNormOneNf ord)
      val {posCosets, ...} = totallyPositiveUnitCosets bnf
      val bound = IntInf.fromInt (2 * n)
      val cosetHits = List.foldl (fn (v, acc) =>
        if v = Nf.one k then acc + 1
        else
          let
            val vInv = Nf.eltDiv (k, Nf.one k, v)
            val (gv, _) = gramMatrixNfWithScale (idealFromOrderNf ord, vInv)
            val {vectors, ...} = Lattice.qfMinim {gram = gv, boundOpt = SOME bound, maxVecsOpt = SOME 1}
          in
            if List.null vectors then acc else acc + 1
          end) 0 posCosets
    in
      (normOneCount div 2) * cosetHits
    end

  (* Exact Dedekind zeta value zeta_K(-1) for totally real K *)
  fun dedekindZetaMinusOne (k : Nf.t) : R.t =
    let
      val (r1, r2) = Nf.sign k
      val () =
        if r2 <> 0 then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerMassNf",
            "center field must be totally real")
        else ()
    in
      if r1 = 1 then R.make (IntInf.fromInt ~1, IntInf.fromInt 12)
      else if r1 = 2 then
        (* Siegel's exact formula for real quadratic fields:
           zeta_K(-1) = (1/60) * sum_{b^2 < d_K, b^2 = d_K (mod 4)} sigma_1((d_K - b^2)/4) *)
        let
          val dK = Nf.fieldDisc k
          val b0 = if IntInf.rem (dK, twoI) = zeroI then zeroI else oneI
          fun loop (b : IntInf.int, acc : IntInf.int) : IntInf.int =
            let val b2 = IntInf.* (b, b) in
              if IntInf.>= (b2, dK) then acc
              else
                let
                  val m = IntInf.quot (IntInf.- (dK, b2), fourI)
                  val s = ArithFn.sigma (m, 1)
                  val term = if b = zeroI then s else IntInf.* (twoI, s)
                in
                  loop (IntInf.+ (b, twoI), IntInf.+ (acc, term))
                end
            end
        in
          R.make (loop (b0, zeroI), IntInf.fromInt 60)
        end
      else
        MathError.raiseError (MathError.Unsupported, "QuatAlg.eichlerMassNf",
          "exact zeta_K(-1) currently supported for totally real fields of degree <= 2")
    end

  fun eichlerMassNf (bnf : Bnf.t, ord : order_nf) : R.t =
    let
      val alg = #alg ord
      val k = #center alg
      val () =
        if Nf.pol (Bnf.nf bnf) <> Nf.pol k then
          MathError.raiseError (MathError.RingMismatch, "QuatAlg.eichlerMassNf",
            "Bnf does not match center field")
        else if not (isDefiniteNf alg) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerMassNf",
            "Eichler mass requires a totally definite quaternion algebra")
        else if not (isEichlerOrderNf ord) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerMassNf",
            "order is not an Eichler order")
        else ()
      val n = Nf.degree k
      val zetaM1 = R.abs (dedekindZetaMinusOne k)
      val hK = AbelianGroup.order (#group (Bnf.classGroup bnf))
      val dFacs = #ramPrimes alg
      val levelIdl = orderLevelNf ord
      val nFacs = if levelIdl = Ideal.fromInt (k, oneI) then [] else Ideal.factor (k, levelIdl)
      val phiD = List.foldl (fn (pr, acc) =>
        let val qPr = powInf (#p pr, #f pr) in
          IntInf.* (acc, IntInf.- (qPr, oneI))
        end) oneI dFacs
      val psiN = List.foldl (fn ((pr, e), acc) =>
        let val qPr = powInf (#p pr, #f pr) in
          IntInf.* (acc, IntInf.* (powInf (qPr, e - 1), IntInf.+ (qPr, oneI)))
        end) oneI nFacs
      val twoScale = R.make (oneI, powInf (twoI, n - 1))
    in
      R.* (R.* (twoScale, zetaM1), R.fromIntInf (IntInf.* (hK, IntInf.* (phiD, psiN))))
    end

  fun isIsomorphicIdealNf (bnf : Bnf.t, i1 : ideal_nf, i2 : ideal_nf) : elt_nf option =
    let
      val () = checkSameQuatNf ("QuatAlg.isIsomorphicIdealNf", #alg i1, #alg i2)
      val alg = #alg i1
      val k = #center alg
      val () =
        if Nf.pol (Bnf.nf bnf) <> Nf.pol k then
          MathError.raiseError (MathError.RingMismatch, "QuatAlg.isIsomorphicIdealNf",
            "Bnf does not match center field")
        else if not (isDefiniteNf alg) then
          MathError.raiseError (MathError.Domain, "QuatAlg.isIsomorphicIdealNf",
            "ideal isomorphism test requires a totally definite quaternion algebra")
        else ()
    in
      if not (orderEqualNf (leftOrderNf i1, leftOrderNf i2)) then NONE
      else
        let
          val mIdl = idealColonRightNf (i2, i1)
          val nIdl = idealNormNf mIdl
        in
          case #generator (Bnf.isPrincipal (bnf, nIdl)) of
            NONE => NONE
          | SOME g =>
              let
                val n = Nf.degree k
                val {uGens, signMatF2, posCosets} = totallyPositiveUnitCosets bnf
                val f2 = #field RingCtx.gf2FiniteFieldCtx
                val sg = Nf.eltSign (k, g)
                val targetVec = Vector.tabulate (n, fn i => Vector.sub (sg, i) < 0)
                val rhsMat = Vector.fromList [targetVec]
              in
                case MatCtx.inverseImage f2 (signMatF2, rhsMat) of
                  NONE => NONE
                | SOME solMat =>
                    let
                      val solRow = Vector.sub (solMat, 0)
                      val m = Vector.length uGens
                      fun buildNu0 (j, acc) =
                        if j >= m then acc
                        else if Vector.sub (solRow, j) then
                          buildNu0 (j + 1, Nf.eltMul (k, acc, Vector.sub (uGens, j)))
                        else buildNu0 (j + 1, acc)
                      val nu0 = buildNu0 (0, g)
                      val bound = IntInf.fromInt (2 * n)
                      fun tryCosets [] = NONE
                        | tryCosets (v :: vs) =
                            let
                              val nu = Nf.eltMul (k, nu0, v)
                              val nuInv = Nf.eltDiv (k, Nf.one k, nu)
                              val (gNu, zBas) = gramMatrixNfWithScale (mIdl, nuInv)
                              val {vectors, ...} = Lattice.qfMinim {
                                gram = gNu, boundOpt = SOME bound, maxVecsOpt = SOME 1
                              }
                            in
                              case vectors of
                                [] => tryCosets vs
                              | vec :: _ => SOME (eltFromZCoordsNf (alg, zBas, vec))
                            end
                    in
                      tryCosets posCosets
                    end
              end
        end
    end

  fun allFiniteFieldElems (ff : FiniteField.field) : FiniteField.elt list =
    let
      val p = IntInf.toInt (FiniteField.prime ff)
      val d = FiniteField.degree ff
      fun gen 0 = [[]]
        | gen k =
            let val rest = gen (k - 1) in
              List.concat (List.tabulate (p, fn c =>
                List.map (fn xs => IntInf.fromInt c :: xs) rest))
            end
    in
      List.map (fn cs => FiniteField.fromCoeffs (ff, Vector.fromList cs)) (gen d)
    end

  fun pNeighborsNf (idl : ideal_nf, pr : Nf.prime_ideal) : ideal_nf list =
    let
      val alg = #alg idl
      val k = #center alg
      val () = checkNfEltDim ("QuatAlg.pNeighborsNf", k, #gen pr)
      val rOrd = rightOrderNf idl
      val () =
        if Ideal.valAt (k, orderDiscriminantNf rOrd, pr) > 0 then
          MathError.raiseError (MathError.Domain, "QuatAlg.pNeighborsNf",
            "prime ideal cannot divide discriminant of right order")
        else ()
      val {localBasis, mp, ff, analysis = {classification, ...}} = analyzeOrderModPrNf (rOrd, pr)
    in
      case classification of
        ResMatrix (e11Vec, e12Vec) =>
          let
            val e11 = liftFFVecInOrderNf (alg, localBasis, mp, e11Vec)
            val e12 = liftFFVecInOrderNf (alg, localBasis, mp, e12Vec)
            val prIdl = Ideal.fromPrime (k, pr)
            val pmI = #pm idl
            val rowsI = #rows pmI
            val idlsI = #ideals pmI
            val prIdlsI = Vector.map (fn a => Ideal.mul (k, prIdl, a)) idlsI
            fun mkNeighbor (g : elt_nf) : ideal_nf =
              let
                val gRows = Vector.map (fn r =>
                  eltNfToVec (mulNf (alg, vecToEltNf r, g))) rowsI
                val pm = normalizePmNf ("QuatAlg.pNeighborsNf", k, {
                  rows = Vector.concat [gRows, rowsI],
                  ideals = Vector.concat [idlsI, prIdlsI]
                })
              in
                {alg = alg, pm = pm}
              end
            val ffElems = allFiniteFieldElems ff
            val finNbrs = List.map (fn c =>
              let val cK = Nf.modPrLift (k, c, mp) in
                mkNeighbor (addNf (alg, e12, scaleNf (alg, cK, e11)))
              end) ffElems
          in
            mkNeighbor e11 :: finNbrs
          end
      | _ => MathError.raiseError (MathError.Domain, "QuatAlg.pNeighborsNf",
               "right order failed to split modulo pr")
    end

  fun leftIdealClassesNf (bnf : Bnf.t, ord : order_nf) : ideal_nf list =
    let
      val alg = #alg ord
      val k = #center alg
      val targetMass = eichlerMassNf (bnf, ord)
      val dOrd = orderDiscriminantNf ord
      val i0 = idealFromOrderNf ord
      val m0 = R.make (oneI, IntInf.fromInt (unitIndexNf (bnf, ord)))
      fun nextGoodPrimes (p : IntInf.int) : Nf.prime_ideal list * IntInf.int =
        let
          val p' = Prime.nextPrime p
          val prs = List.filter (fn pr => Ideal.valAt (k, dOrd, pr) = 0) (Ideal.primeDec (k, p', NONE))
        in
          if List.null prs then nextGoodPrimes (IntInf.+ (p', oneI))
          else (prs, IntInf.+ (p', oneI))
        end
      fun isFound (cand : ideal_nf, found : ideal_nf list) : bool =
        List.exists (fn x => Option.isSome (isIsomorphicIdealNf (bnf, x, cand))) found
      fun bfs (curPrs : Nf.prime_ideal list, nextRatP : IntInf.int,
               queue : ideal_nf list, found : ideal_nf list, curMass : R.t) : ideal_nf list =
        if curMass = targetMass then List.rev found
        else if R.> (curMass, targetMass) then
          MathError.raiseError (MathError.Domain, "QuatAlg.leftIdealClassesNf",
            "accumulated mass exceeded Eichler mass")
        else
          case curPrs of
            [] =>
              let val (prs', np') = nextGoodPrimes nextRatP in
                bfs (prs', np', List.rev found, found, curMass)
              end
          | pr :: restPrs =>
              (case queue of
                 [] => bfs (restPrs, nextRatP, List.rev found, found, curMass)
               | curI :: restQ =>
                   let
                     val nbrs = pNeighborsNf (curI, pr)
                     fun stepNbrs ([], qAcc, fAcc, mAcc) = (qAcc, fAcc, mAcc)
                       | stepNbrs (nb :: nbs, qAcc, fAcc, mAcc) =
                           if mAcc = targetMass then (qAcc, fAcc, mAcc)
                           else if isFound (nb, fAcc) then stepNbrs (nbs, qAcc, fAcc, mAcc)
                           else
                             let
                               val rOrd = rightOrderNf nb
                               val w = unitIndexNf (bnf, rOrd)
                               val dm = R.make (oneI, IntInf.fromInt w)
                             in
                               stepNbrs (nbs, qAcc @ [nb], nb :: fAcc, R.+ (mAcc, dm))
                             end
                     val (q', f', m') = stepNbrs (nbrs, restQ, found, curMass)
                   in
                     bfs (curPrs, nextRatP, q', f', m')
                   end)
      val (prs0, np0) = nextGoodPrimes twoI
    in
      bfs (prs0, np0, [i0], [i0], m0)
    end

  fun classNumberNf (bnf : Bnf.t, ord : order_nf) : int =
    List.length (leftIdealClassesNf (bnf, ord))

  (* ===================================================================== *)
  (* ==== Section 3: Quaternion Algebras & Orders over Function Fields ==== *)
  (* ===================================================================== *)

  datatype 'a fun_place =
      FiniteFunPlace of 'a PolyCtx.poly
    | InfFunPlace

  datatype 'a elt_fun =
    EltFun of 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt * 'a RatFunField.uni_elt

  type 'a quat_fun = {
    field : 'a RatFunField.uni_field,
    ffCtxOpt : 'a RingCtx.finite_field_ctx option,
    isChar2 : bool,
    a : 'a RatFunField.uni_elt,
    b : 'a RatFunField.uni_elt
  }

  type 'a matrix_iso_fun = {
    toMatrix : 'a elt_fun -> 'a RatFunField.uni_elt MatCtx.mat,
    fromMatrix : 'a RatFunField.uni_elt MatCtx.mat -> 'a elt_fun
  }

  type 'a order_fun = {
    alg : 'a quat_fun,
    hnf : 'a PolyCtx.poly MatCtx.mat,
    denom : 'a PolyCtx.poly
  }

  type 'a ideal_fun = {
    alg : 'a quat_fun,
    hnf : 'a PolyCtx.poly MatCtx.mat,
    denom : 'a PolyCtx.poly
  }

  fun fromHilbertFun (f : 'a RatFunField.uni_field, a : 'a RatFunField.uni_elt,
                      b : 'a RatFunField.uni_elt) : 'a quat_fun =
    let
      val baseCtx = RatFunField.uniBaseCtx f
    in
      if #characteristic (#ring baseCtx) = twoI then
        MathError.raiseError (MathError.Domain, "QuatAlg.fromHilbertFun",
          "use fromArtinSchreierFun in characteristic 2")
      else if RatFunField.uniIsZero (f, a) orelse RatFunField.uniIsZero (f, b) then
        MathError.raiseError (MathError.Domain, "QuatAlg.fromHilbertFun",
          "Hilbert symbol parameters must be nonzero")
      else
        {field = f, ffCtxOpt = NONE, isChar2 = false, a = a, b = b}
    end

  fun fromHilbertFunFF (f : 'a RatFunField.uni_field, ffCtx : 'a RingCtx.finite_field_ctx,
                        a : 'a RatFunField.uni_elt, b : 'a RatFunField.uni_elt) : 'a quat_fun =
    if #prime ffCtx = twoI then
      MathError.raiseError (MathError.Domain, "QuatAlg.fromHilbertFunFF",
        "use fromArtinSchreierFunFF in characteristic 2")
    else if RatFunField.uniIsZero (f, a) orelse RatFunField.uniIsZero (f, b) then
      MathError.raiseError (MathError.Domain, "QuatAlg.fromHilbertFunFF",
        "Hilbert symbol parameters must be nonzero")
    else
      {field = f, ffCtxOpt = SOME ffCtx, isChar2 = false, a = a, b = b}

  fun fromArtinSchreierFun (f : 'a RatFunField.uni_field, a : 'a RatFunField.uni_elt,
                            b : 'a RatFunField.uni_elt) : 'a quat_fun =
    let
      val baseCtx = RatFunField.uniBaseCtx f
    in
      if #characteristic (#ring baseCtx) <> twoI then
        MathError.raiseError (MathError.Domain, "QuatAlg.fromArtinSchreierFun",
          "Artin-Schreier constructor requires characteristic 2")
      else if RatFunField.uniIsZero (f, b) then
        MathError.raiseError (MathError.Domain, "QuatAlg.fromArtinSchreierFun",
          "parameter b must be nonzero")
      else
        {field = f, ffCtxOpt = NONE, isChar2 = true, a = a, b = b}
    end

  fun fromArtinSchreierFunFF (f : 'a RatFunField.uni_field, ffCtx : 'a RingCtx.finite_field_ctx,
                              a : 'a RatFunField.uni_elt, b : 'a RatFunField.uni_elt) : 'a quat_fun =
    if #prime ffCtx <> twoI then
      MathError.raiseError (MathError.Domain, "QuatAlg.fromArtinSchreierFunFF",
        "Artin-Schreier constructor requires characteristic 2")
    else if RatFunField.uniIsZero (f, b) then
      MathError.raiseError (MathError.Domain, "QuatAlg.fromArtinSchreierFunFF",
        "parameter b must be nonzero")
    else
      {field = f, ffCtxOpt = SOME ffCtx, isChar2 = true, a = a, b = b}

  fun baseFieldFun (alg : 'a quat_fun) = #field alg
  fun paramsFun (alg : 'a quat_fun) = (#a alg, #b alg)
  fun isArtinSchreierFun (alg : 'a quat_fun) = #isChar2 alg

  fun zeroFun (alg : 'a quat_fun) : 'a elt_fun =
    let val z = RatFunField.uniZero (#field alg) in EltFun (z, z, z, z) end

  fun oneFun (alg : 'a quat_fun) : 'a elt_fun =
    let val f = #field alg val z = RatFunField.uniZero f in
      EltFun (RatFunField.uniOne f, z, z, z)
    end

  fun iGenFun (alg : 'a quat_fun) : 'a elt_fun =
    let val f = #field alg val z = RatFunField.uniZero f in
      EltFun (z, RatFunField.uniOne f, z, z)
    end

  fun jGenFun (alg : 'a quat_fun) : 'a elt_fun =
    let val f = #field alg val z = RatFunField.uniZero f in
      EltFun (z, z, RatFunField.uniOne f, z)
    end

  fun kGenFun (alg : 'a quat_fun) : 'a elt_fun =
    let val f = #field alg val z = RatFunField.uniZero f in
      EltFun (z, z, z, RatFunField.uniOne f)
    end

  fun fromBaseFun (alg : 'a quat_fun, c : 'a RatFunField.uni_elt) : 'a elt_fun =
    let val z = RatFunField.uniZero (#field alg) in EltFun (c, z, z, z) end

  fun fromCoordsFun (x0, x1, x2, x3) = EltFun (x0, x1, x2, x3)
  fun toCoordsFun (EltFun (x0, x1, x2, x3)) = (x0, x1, x2, x3)

  fun eltFunToVec (EltFun (x0, x1, x2, x3)) = Vector.fromList [x0, x1, x2, x3]
  fun vecToEltFun v = EltFun (Vector.sub (v, 0), Vector.sub (v, 1), Vector.sub (v, 2), Vector.sub (v, 3))

  fun equalEltFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3), EltFun (y0, y1, y2, y3)) : bool =
    let val f = #field alg in
      RatFunField.uniEqual (f, x0, y0) andalso RatFunField.uniEqual (f, x1, y1) andalso
      RatFunField.uniEqual (f, x2, y2) andalso RatFunField.uniEqual (f, x3, y3)
    end

  fun addFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3), EltFun (y0, y1, y2, y3)) : 'a elt_fun =
    let val f = #field alg in
      EltFun (RatFunField.uniAdd (f, x0, y0), RatFunField.uniAdd (f, x1, y1),
              RatFunField.uniAdd (f, x2, y2), RatFunField.uniAdd (f, x3, y3))
    end

  fun subFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3), EltFun (y0, y1, y2, y3)) : 'a elt_fun =
    let val f = #field alg in
      EltFun (RatFunField.uniSub (f, x0, y0), RatFunField.uniSub (f, x1, y1),
              RatFunField.uniSub (f, x2, y2), RatFunField.uniSub (f, x3, y3))
    end

  fun negFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3)) : 'a elt_fun =
    let val f = #field alg in
      EltFun (RatFunField.uniNeg (f, x0), RatFunField.uniNeg (f, x1),
              RatFunField.uniNeg (f, x2), RatFunField.uniNeg (f, x3))
    end

  fun scaleFun (alg : 'a quat_fun, c : 'a RatFunField.uni_elt, EltFun (x0, x1, x2, x3)) : 'a elt_fun =
    let val f = #field alg in
      EltFun (RatFunField.uniMul (f, c, x0), RatFunField.uniMul (f, c, x1),
              RatFunField.uniMul (f, c, x2), RatFunField.uniMul (f, c, x3))
    end

  fun mulFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3), EltFun (y0, y1, y2, y3)) : 'a elt_fun =
    let
      val f = #field alg
      val a = #a alg
      val b = #b alg
      val ab = RatFunField.uniMul (f, a, b)
      fun add (u, v) = RatFunField.uniAdd (f, u, v)
      fun sub (u, v) = RatFunField.uniSub (f, u, v)
      fun mul (u, v) = RatFunField.uniMul (f, u, v)
    in
      if not (#isChar2 alg) then
        let
          val z0 = sub (add (add (mul (x0, y0), mul (a, mul (x1, y1))), mul (b, mul (x2, y2))),
                        mul (ab, mul (x3, y3)))
          val z1 = add (sub (add (mul (x0, y1), mul (x1, y0)), mul (b, mul (x2, y3))),
                        mul (b, mul (x3, y2)))
          val z2 = sub (add (add (mul (x0, y2), mul (x2, y0)), mul (a, mul (x1, y3))),
                        mul (a, mul (x3, y1)))
          val z3 = sub (add (add (mul (x0, y3), mul (x3, y0)), mul (x1, y2)),
                        mul (x2, y1))
        in
          EltFun (z0, z1, z2, z3)
        end
      else
        (* Char 2 [a, b)_F: i^2 = a + i, j^2 = b, ij = k, ji = j + k,
           ik = aj + k, ki = aj, jk = b + bi, kj = bi, k^2 = ab *)
        let
          val z0 = add (add (mul (x0, y0), mul (a, mul (x1, y1))),
                        add (mul (b, add (mul (x2, y2), mul (x2, y3))), mul (ab, mul (x3, y3))))
          val z1 = add (add (mul (x0, y1), mul (x1, add (y0, y1))),
                        mul (b, add (mul (x2, y3), mul (x3, y2))))
          val z2 = add (add (mul (x0, y2), mul (x2, add (y0, y1))),
                        mul (a, add (mul (x1, y3), mul (x3, y1))))
          val z3 = add (add (mul (x0, y3), mul (x1, add (y2, y3))),
                        add (mul (x2, y1), mul (x3, y0)))
        in
          EltFun (z0, z1, z2, z3)
        end
    end

  fun sqrFun (alg : 'a quat_fun, x : 'a elt_fun) : 'a elt_fun = mulFun (alg, x, x)

  fun traceFun (alg : 'a quat_fun, EltFun (x0, x1, _, _)) : 'a RatFunField.uni_elt =
    if #isChar2 alg then x1
    else RatFunField.uniAdd (#field alg, x0, x0)

  fun normFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3)) : 'a RatFunField.uni_elt =
    let
      val f = #field alg
      val a = #a alg
      val b = #b alg
      fun add (u, v) = RatFunField.uniAdd (f, u, v)
      fun sub (u, v) = RatFunField.uniSub (f, u, v)
      fun mul (u, v) = RatFunField.uniMul (f, u, v)
    in
      if not (#isChar2 alg) then
        add (sub (sub (mul (x0, x0), mul (a, mul (x1, x1))), mul (b, mul (x2, x2))),
             mul (mul (a, b), mul (x3, x3)))
      else
        let
          val nU = add (add (mul (x0, x0), mul (x0, x1)), mul (a, mul (x1, x1)))
          val nV = add (add (mul (x2, x2), mul (x2, x3)), mul (a, mul (x3, x3)))
        in
          add (nU, mul (b, nV))
        end
    end

  fun conjugateFun (alg : 'a quat_fun, EltFun (x0, x1, x2, x3)) : 'a elt_fun =
    let val f = #field alg in
      if #isChar2 alg then EltFun (RatFunField.uniAdd (f, x0, x1), x1, x2, x3)
      else EltFun (x0, RatFunField.uniNeg (f, x1), RatFunField.uniNeg (f, x2), RatFunField.uniNeg (f, x3))
    end

  fun charPolyFun (alg : 'a quat_fun, x : 'a elt_fun) : 'a RatFunField.uni_elt PolyCtx.poly =
    let
      val f = #field alg
      val rCtx = #ring (RatFunField.uniFieldCtx f)
    in
      PolyCtx.normalize rCtx (Vector.fromList [
        normFun (alg, x), RatFunField.uniNeg (f, traceFun (alg, x)), RatFunField.uniOne f
      ])
    end

  fun invOptFun (alg : 'a quat_fun, x : 'a elt_fun) : 'a elt_fun option =
    let
      val f = #field alg
      val n = normFun (alg, x)
    in
      if RatFunField.uniIsZero (f, n) then NONE
      else SOME (scaleFun (alg, RatFunField.uniInv (f, n), conjugateFun (alg, x)))
    end

  fun powFun (alg : 'a quat_fun, x : 'a elt_fun, n : IntInf.int) : 'a elt_fun =
    if n = zeroI then oneFun alg
    else if IntInf.< (n, zeroI) then
      (case invOptFun (alg, x) of
         NONE => MathError.raiseError (MathError.DivByZero, "QuatAlg.powFun", "element not invertible")
       | SOME xInv => powFun (alg, xInv, IntInf.~ n))
    else
      let
        fun go (base, e, acc) =
          if e <= zeroI then acc
          else
            let val acc' = if IntInf.rem (e, twoI) = oneI then mulFun (alg, acc, base) else acc in
              if e = oneI then acc'
              else go (sqrFun (alg, base), IntInf.quot (e, twoI), acc')
            end
      in
        go (x, n, oneFun alg)
      end

  fun normSpaceFun (alg : 'a quat_fun) : 'a RatFunField.uni_elt MatCtx.mat =
    let
      val f = #field alg
      val z = RatFunField.uniZero f
      val o1 = RatFunField.uniOne f
      val a = #a alg
      val b = #b alg
      val ab = RatFunField.uniMul (f, a, b)
    in
      if not (#isChar2 alg) then
        Vector.fromList [
          Vector.fromList [o1, z, z, z],
          Vector.fromList [z, RatFunField.uniNeg (f, a), z, z],
          Vector.fromList [z, z, RatFunField.uniNeg (f, b), z],
          Vector.fromList [z, z, z, ab]
        ]
      else
        Vector.fromList [
          Vector.fromList [o1, o1, z, z],
          Vector.fromList [z, a, z, z],
          Vector.fromList [z, z, b, b],
          Vector.fromList [z, z, z, ab]
        ]
    end

  fun normConicFun (alg : 'a quat_fun) : 'a RatFunField.uni_elt MatCtx.mat =
    let
      val f = #field alg
      val z = RatFunField.uniZero f
      val o1 = RatFunField.uniOne f
      val a = #a alg
      val b = #b alg
      val ab = RatFunField.uniMul (f, a, b)
    in
      if not (#isChar2 alg) then
        Vector.fromList [
          Vector.fromList [a, z, z],
          Vector.fromList [z, b, z],
          Vector.fromList [z, z, RatFunField.uniNeg (f, ab)]
        ]
      else
        Vector.fromList [
          Vector.fromList [o1, z, z],
          Vector.fromList [z, b, b],
          Vector.fromList [z, z, ab]
        ]
    end

  (* ---- Local Hilbert / Artin-Schreier-Witt symbols over F_q(t) ---- *)

  fun requireFunFF (oper : string, alg : 'a quat_fun) : 'a RingCtx.finite_field_ctx =
    case #ffCtxOpt alg of
      SOME ctx => ctx
    | NONE => MathError.raiseError (MathError.Unsupported, oper,
                "local invariants require a global function field over a finite field (use *FunFF)")

  fun polyEqual (fctx : 'a RingCtx.field_ctx, p1 : 'a PolyCtx.poly, p2 : 'a PolyCtx.poly) : bool =
    PolyCtx.degree (PolyCtx.sub (#ring fctx) (p1, p2)) < 0

  fun polyPow (rctx : 'a RingCtx.ring_ctx, p : 'a PolyCtx.poly, e : int) : 'a PolyCtx.poly =
    let
      val oneP = Vector.fromList [#one rctx]
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then PolyCtx.mul rctx (acc, base) else acc in
            if k = 1 then acc' else go (PolyCtx.mul rctx (base, base), k div 2, acc')
          end
    in
      go (p, e, oneP)
    end

  fun polyConst (rctx : 'a RingCtx.ring_ctx, c : 'a) : 'a PolyCtx.poly =
    PolyCtx.normalize rctx (Vector.fromList [c])

  fun traceToF2 (ffCtx : 'a RingCtx.finite_field_ctx, c : 'a) : bool =
    let
      val rctx = #ring (#field ffCtx)
      val d = #degree ffCtx
      fun go (k, acc) =
        if k >= d then not (#isZero rctx acc)
        else go (k + 1, #add rctx (acc, #frobenius ffCtx (c, k)))
    in
      go (0, #zero rctx)
    end

  fun evalRationalModPoly (fctx : 'a RingCtx.field_ctx, x : 'a RatFunField.uni_elt,
                           p : 'a PolyCtx.poly, v : int) : 'a PolyCtx.poly =
    let
      val rctx = #ring fctx
      val num0 = RatFunField.uniNumerator x
      val den0 = RatFunField.uniDenominator x
      val (num1, den1) =
        if v = 0 then (num0, den0)
        else if v > 0 then
          let
            val pv = polyPow (rctx, p, v)
            val (q, _) = PolyCtx.divRem fctx (num0, pv)
          in
            (q, den0)
          end
        else
          let
            val pv = polyPow (rctx, p, ~v)
            val (q, _) = PolyCtx.divRem fctx (den0, pv)
          in
            (num0, q)
          end
      val (_, nr) = PolyCtx.divRem fctx (num1, p)
      val (_, dr) = PolyCtx.divRem fctx (den1, p)
      val {g, u, ...} = PolyCtx.gcdExt fctx (dr, p)
      val g0Inv = #inv fctx (Vector.sub (g, 0))
      val drInv = PolyCtx.normalize rctx (Vector.map (fn c => #mul rctx (c, g0Inv)) u)
      val (_, prod) = PolyCtx.divRem fctx (PolyCtx.mul rctx (nr, drInv), p)
    in
      prod
    end

  fun hilbertSymbolFun (alg : 'a quat_fun, pl : 'a fun_place) : int =
    let
      val ffCtx = requireFunFF ("QuatAlg.hilbertSymbolFun", alg)
      val f = #field alg
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val a = #a alg
      val b = #b alg
    in
      if not (#isChar2 alg) then
        let
          val q = #order ffCtx
        in
          case pl of
            FiniteFunPlace pRaw =>
              let
                val p = PolyCtx.makeMonic fctx pRaw
                val degP = PolyCtx.degree p
                val () =
                  if degP < 1 orelse not (PolyCtx.isIrreducibleFiniteField ffCtx p) then
                    MathError.raiseError (MathError.Domain, "QuatAlg.hilbertSymbolFun",
                      "finite place must be a non-constant irreducible polynomial")
                  else ()
                val m = RatFunField.uniValuationAtPoly (f, a, p)
                val n = RatFunField.uniValuationAtPoly (f, b, p)
                val mOdd = m mod 2 <> 0
                val nOdd = n mod 2 <> 0
              in
                if not mOdd andalso not nOdd then 1
                else
                  let
                    val u = evalRationalModPoly (fctx, a, p, m)
                    val w = evalRationalModPoly (fctx, b, p, n)
                    val oneP = polyConst (rctx, #one rctx)
                    val c0 = if mOdd andalso nOdd then polyConst (rctx, #neg rctx (#one rctx)) else oneP
                    val c1 = if nOdd then #2 (PolyCtx.divRem fctx (PolyCtx.mul rctx (c0, u), p)) else c0
                    val c2 = if mOdd then #2 (PolyCtx.divRem fctx (PolyCtx.mul rctx (c1, w), p)) else c1
                    val exp = IntInf.quot (IntInf.- (powInf (q, degP), oneI), twoI)
                    val res = PolyCtx.powMod fctx (c2, exp, p)
                  in
                    if polyEqual (fctx, res, oneP) then 1 else ~1
                  end
              end
          | InfFunPlace =>
              let
                val m = RatFunField.uniValuationAtInf (f, a)
                val n = RatFunField.uniValuationAtInf (f, b)
                val mOdd = m mod 2 <> 0
                val nOdd = n mod 2 <> 0
              in
                if not mOdd andalso not nOdd then 1
                else
                  let
                    val numA = RatFunField.uniNumerator a
                    val numB = RatFunField.uniNumerator b
                    val u = Vector.sub (numA, PolyCtx.degree numA)
                    val w = Vector.sub (numB, PolyCtx.degree numB)
                    val c0 = if mOdd andalso nOdd then #neg rctx (#one rctx) else #one rctx
                    val c1 = if nOdd then #mul rctx (c0, u) else c0
                    val c2 = if mOdd then #mul rctx (c1, w) else c1
                    val exp = IntInf.quot (IntInf.- (q, oneI), twoI)
                    val res = RingCtx.pow rctx (c2, exp)
                  in
                    if #equal rctx (res, #one rctx) then 1 else ~1
                  end
              end
        end
      else
        (* Char 2: Schmid-Witt residue Tr_{kappa_v / F_2}(Res_v(a * db/b)) *)
        let
          val bDeriv = RatFunField.uniDeriv (f, b)
          val diffForm = RatFunField.uniMul (f, a, RatFunField.uniDivF (f, bDeriv, b))
        in
          if RatFunField.uniIsZero (f, diffForm) then 1
          else
            case pl of
              InfFunPlace =>
                let
                  val num = RatFunField.uniNumerator diffForm
                  val den = RatFunField.uniDenominator diffForm
                  val degD = PolyCtx.degree den
                in
                  if degD < 1 then 1
                  else
                    let
                      val (_, rem) = PolyCtx.divRem fctx (num, den)
                      val degR = PolyCtx.degree rem
                      val resInf =
                        if degR = degD - 1 then Vector.sub (rem, degR)
                        else #zero rctx
                    in
                      if traceToF2 (ffCtx, resInf) then ~1 else 1
                    end
                end
            | FiniteFunPlace pRaw =>
                let
                  val p = PolyCtx.makeMonic fctx pRaw
                  val degP = PolyCtx.degree p
                  val () =
                    if degP < 1 orelse not (PolyCtx.isIrreducibleFiniteField ffCtx p) then
                      MathError.raiseError (MathError.Domain, "QuatAlg.hilbertSymbolFun",
                        "finite place must be a non-constant irreducible polynomial")
                    else ()
                  val {terms, ...} = RatFunField.partialFractions (f, diffForm)
                  fun findSimple [] = #zero rctx
                    | findSimple ((base, exp, num) :: rest) =
                        if exp = 1 andalso polyEqual (fctx, base, p) then
                          if PolyCtx.degree num = degP - 1 then Vector.sub (num, degP - 1)
                          else #zero rctx
                        else findSimple rest
                  val trP = findSimple terms
                in
                  if traceToF2 (ffCtx, trP) then ~1 else 1
                end
        end
    end

  fun dedupPolys (fctx : 'a RingCtx.field_ctx, ps : 'a PolyCtx.poly list) : 'a PolyCtx.poly list =
    let
      fun addP (p, acc) =
        let val pm = PolyCtx.makeMonic fctx p in
          if PolyCtx.degree pm < 1 then acc
          else if List.exists (fn q => polyEqual (fctx, q, pm)) acc then acc
          else pm :: acc
        end
    in
      List.rev (List.foldl addP [] ps)
    end

  fun ramifiedPlacesFun (alg : 'a quat_fun) : 'a fun_place list =
    let
      val ffCtx = requireFunFF ("QuatAlg.ramifiedPlacesFun", alg)
      val f = #field alg
      val fctx = #field ffCtx
      val a = #a alg
      val b = #b alg
    in
      if not (#isChar2 alg) then
        let
          fun facsOf p =
            if PolyCtx.degree p < 1 then []
            else List.map #1 (#2 (PolyCtx.factorFiniteField ffCtx p))
          val cands = dedupPolys (fctx,
            facsOf (RatFunField.uniNumerator a) @ facsOf (RatFunField.uniDenominator a) @
            facsOf (RatFunField.uniNumerator b) @ facsOf (RatFunField.uniDenominator b))
          val ramFin = List.map FiniteFunPlace
            (List.filter (fn p => hilbertSymbolFun (alg, FiniteFunPlace p) < 0) cands)
          val ramInf = if hilbertSymbolFun (alg, InfFunPlace) < 0 then [InfFunPlace] else []
        in
          ramFin @ ramInf
        end
      else
        let
          val bDeriv = RatFunField.uniDeriv (f, b)
          val diffForm = RatFunField.uniMul (f, a, RatFunField.uniDivF (f, bDeriv, b))
        in
          if RatFunField.uniIsZero (f, diffForm) then []
          else
            let
              val {terms, ...} = RatFunField.partialFractions (f, diffForm)
              val ramFin = List.foldl (fn ((base, exp, num), acc) =>
                if exp <> 1 then acc
                else
                  let
                    val d = PolyCtx.degree base
                    val c = if PolyCtx.degree num = d - 1 then Vector.sub (num, d - 1) else #zero (#ring fctx)
                  in
                    if traceToF2 (ffCtx, c) then FiniteFunPlace base :: acc else acc
                  end) [] terms
              val ramInf = if hilbertSymbolFun (alg, InfFunPlace) < 0 then [InfFunPlace] else []
            in
              List.rev ramFin @ ramInf
            end
        end
    end

  fun discriminantFun (alg : 'a quat_fun) : 'a PolyCtx.poly =
    let
      val ffCtx = requireFunFF ("QuatAlg.discriminantFun", alg)
      val rctx = #ring (#field ffCtx)
      val ram = ramifiedPlacesFun alg
      val oneP = polyConst (rctx, #one rctx)
    in
      List.foldl (fn (pl, acc) =>
        case pl of
          FiniteFunPlace p => PolyCtx.mul rctx (acc, p)
        | InfFunPlace => acc) oneP ram
    end

  fun isSplitFun (alg : 'a quat_fun) : bool =
    List.null (ramifiedPlacesFun alg)

  (* ---- Explicit splitting of split function-field quaternion algebras ---- *)

  fun sqrtInFF (ffCtx : 'a RingCtx.finite_field_ctx, c : 'a) : 'a option =
    let
      val fctx = #field ffCtx
      val rctx = #ring fctx
    in
      if #isZero rctx c then SOME c
      else if #prime ffCtx = twoI then
        SOME (if #degree ffCtx <= 1 then c else #frobenius ffCtx (c, #degree ffCtx - 1))
      else
        let
          val poly = PolyCtx.normalize rctx (Vector.fromList [#neg rctx c, #zero rctx, #one rctx])
        in
          case PolyCtx.rootsFiniteField ffCtx poly of
            (r, _) :: _ => SOME r
          | [] => NONE
        end
    end

  fun sqrtInUniFunFF (f : 'a RatFunField.uni_field, ffCtx : 'a RingCtx.finite_field_ctx,
                      x : 'a RatFunField.uni_elt) : 'a RatFunField.uni_elt option =
    let
      val fctx = #field ffCtx
      val rctx = #ring fctx
      fun sqrtPoly p =
        if PolyCtx.degree p < 0 then SOME p
        else
          let val (lc, facs) = PolyCtx.factorFiniteField ffCtx p in
            case sqrtInFF (ffCtx, lc) of
              NONE => NONE
            | SOME sLc =>
                if List.all (fn (_, e) => e mod 2 = 0) facs then
                  SOME (List.foldl (fn ((q, e), acc) =>
                    PolyCtx.mul rctx (acc, polyPow (rctx, q, e div 2))) (polyConst (rctx, sLc)) facs)
                else NONE
          end
    in
      case (sqrtPoly (RatFunField.uniNumerator x), sqrtPoly (RatFunField.uniDenominator x)) of
        (SOME sn, SOME sd) => SOME (RatFunField.uniMake (f, sn, sd))
      | _ => NONE
    end

  fun stripSquarePolyFF (ffCtx : 'a RingCtx.finite_field_ctx, p : 'a PolyCtx.poly)
        : 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val (lc, facs) = PolyCtx.factorFiniteField ffCtx p
      val (cSqf, cSq) =
        case sqrtInFF (ffCtx, lc) of
          SOME s => (#one rctx, s)
        | NONE => (lc, #one rctx)
      val (sqfP, sqP) = List.foldl (fn ((q, e), (sf, sq)) =>
        let
          val sq' = if e >= 2 then PolyCtx.mul rctx (sq, polyPow (rctx, q, e div 2)) else sq
          val sf' = if e mod 2 = 1 then PolyCtx.mul rctx (sf, q) else sf
        in
          (sf', sq')
        end) (polyConst (rctx, cSqf), polyConst (rctx, cSq)) facs
    in
      (sqfP, sqP)
    end

  (* Build extension finite_field_ctx for kappa_p = F_q[t]/(p(t)) *)
  fun mkPolyResidueFFCtx (ffCtx : 'a RingCtx.finite_field_ctx, p : 'a PolyCtx.poly)
        : 'a PolyCtx.poly RingCtx.finite_field_ctx =
    let
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val d = PolyCtx.degree p
      val extF = PolyCtx.algExtFieldCtx fctx (p, "w")
      val q = #order ffCtx
      val qd = powInf (q, d)
      val pChar = #prime ffCtx
      val totDeg = #degree ffCtx * d
      fun frob (x : 'a PolyCtx.poly, k : int) : 'a PolyCtx.poly =
        let
          val kMod = ((k mod totDeg) + totDeg) mod totDeg
        in
          if kMod = 0 then x
          else PolyCtx.powMod fctx (x, powInf (pChar, kMod), p)
        end
      val prim : 'a PolyCtx.poly =
        if d = 1 then polyConst (rctx, #primRoot ffCtx)
        else
          let
            val qdm1 = IntInf.- (qd, oneI)
            val qFacs = List.map #1 (#factors (FactorInt.factorInt qdm1))
            val oneP = polyConst (rctx, #one rctx)
            val tP = PolyCtx.normalize rctx (Vector.fromList [#zero rctx, #one rctx])
            fun isPrim cand =
              PolyCtx.degree cand >= 0 andalso
              List.all (fn qf => not (polyEqual (fctx, PolyCtx.powMod fctx (cand, IntInf.quot (qdm1, qf), p), oneP))) qFacs
            fun allBaseElems () : 'a list =
              let
                fun loop (cur, step, acc) =
                  if IntInf.fromInt step >= q then List.rev acc
                  else
                    let val nextC = if step = 0 then #one rctx else #mul rctx (cur, #primRoot ffCtx) in
                      loop (nextC, step + 1, cur :: acc)
                    end
              in
                loop (#zero rctx, 0, [])
              end
            val baseElems = allBaseElems ()
            fun searchDeg (degTarget : int) : 'a PolyCtx.poly option =
              let
                fun genCoeffs 0 = [[]]
                  | genCoeffs k =
                      let val rest = genCoeffs (k - 1) in
                        List.concat (List.map (fn c => List.map (fn xs => c :: xs) rest) baseElems)
                      end
                fun scan [] = NONE
                  | scan (cs :: rest) =
                      let val cand = PolyCtx.normalize rctx (Vector.fromList (cs @ [#one rctx])) in
                        if isPrim cand then SOME cand else scan rest
                      end
              in
                scan (genCoeffs degTarget)
              end
            fun findPrim degTarget =
              if degTarget >= d then tP
              else
                case searchDeg degTarget of
                  SOME g => g
                | NONE => findPrim (degTarget + 1)
          in
            findPrim 1
          end
    in
      {
        field = extF,
        prime = pChar,
        degree = totDeg,
        order = qd,
        primRoot = prim,
        frobenius = frob
      }
    end

  fun crtPolys (fctx : 'a RingCtx.field_ctx, pairs : ('a PolyCtx.poly * 'a PolyCtx.poly) list)
        : 'a PolyCtx.poly =
    let
      val rctx = #ring fctx
      val oneP = polyConst (rctx, #one rctx)
      val zeroP = Vector.fromList []
      fun combine ((r1, m1), (r2, m2)) =
        let
          val {g, u, ...} = PolyCtx.gcdExt fctx (m1, m2)
          val g0Inv = #inv fctx (Vector.sub (g, 0))
          val uNorm = PolyCtx.normalize rctx (Vector.map (fn c => #mul rctx (c, g0Inv)) u)
          val diff = PolyCtx.sub rctx (r2, r1)
          val (_, k) = PolyCtx.divRem fctx (PolyCtx.mul rctx (diff, uNorm), m2)
          val m = PolyCtx.mul rctx (m1, m2)
          val (_, res) = PolyCtx.divRem fctx (PolyCtx.add rctx (r1, PolyCtx.mul rctx (m1, k)), m)
        in
          (res, m)
        end
    in
      #1 (List.foldl (fn (pm, acc) => combine (acc, pm)) (zeroP, oneP) pairs)
    end

  (* Exact polynomial Legendre descent: solve a*x^2 + b*y^2 = z^2 for split squarefree a, b in F_q[t] *)
  fun solveConicOddFF (ffCtx : 'a RingCtx.finite_field_ctx,
                       a0 : 'a PolyCtx.poly, b0 : 'a PolyCtx.poly)
        : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val oneP = polyConst (rctx, #one rctx)
      val zeroP = Vector.fromList []
      fun solve (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) =
        let
          val da = PolyCtx.degree a
          val db = PolyCtx.degree b
        in
          if da < db then
            let val (x, y, z) = solve (b, a) in (y, x, z) end
          else if da = 0 then
            let
              val ac = Vector.sub (a, 0)
              val bc = Vector.sub (b, 0)
              val acInv = #inv fctx ac
              val prim = #primRoot ffCtx
              fun scan (y : 'a, step : int) =
                let
                  val rhs = #mul rctx (#sub rctx (#one rctx, #mul rctx (bc, #mul rctx (y, y))), acInv)
                in
                  case sqrtInFF (ffCtx, rhs) of
                    SOME x => (polyConst (rctx, x), polyConst (rctx, y), oneP)
                  | NONE =>
                      let val nextY = if step = 0 then #one rctx else #mul rctx (y, prim) in
                        scan (nextY, step + 1)
                      end
                end
            in
              scan (#zero rctx, 0)
            end
          else
            let
              val (_, aFacs) = PolyCtx.factorFiniteField ffCtx a
              val crtPairs = List.map (fn (p, _) =>
                let
                  val (_, bModP) = PolyCtx.divRem fctx (b, p)
                in
                  if PolyCtx.degree bModP < 0 then (zeroP, p)
                  else
                    let
                      val kapCtx = mkPolyResidueFFCtx (ffCtx, p)
                      val rP =
                        case sqrtInFF (kapCtx, bModP) of
                          SOME rt => rt
                        | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.solveConicOddFF",
                                    "local square root missing in split conic")
                    in
                      (rP, p)
                    end
                end) aFacs
              val r = crtPolys (fctx, crtPairs)
              val h = PolyCtx.sub rctx (PolyCtx.mul rctx (r, r), b)
            in
              if PolyCtx.degree h < 0 then (zeroP, oneP, r)
              else
                let
                  val (dPoly, rem) = PolyCtx.divRem fctx (h, a)
                  val () =
                    if PolyCtx.degree rem >= 0 then
                      MathError.raiseError (MathError.Domain, "QuatAlg.solveConicOddFF",
                        "CRT remainder did not divide evenly")
                    else ()
                  val (d0, s) = stripSquarePolyFF (ffCtx, dPoly)
                  val (x0, y, z) = solve (d0, b)
                  val xOut = PolyCtx.mul rctx (PolyCtx.mul rctx (d0, s), x0)
                  val yOut = PolyCtx.add rctx (PolyCtx.mul rctx (r, y), z)
                  val zOut = PolyCtx.add rctx (PolyCtx.mul rctx (b, y), PolyCtx.mul rctx (r, z))
                in
                  (xOut, yOut, zOut)
                end
            end
        end
    in
      solve (a0, b0)
    end

  fun isMatrixRingFun (alg : 'a quat_fun) : 'a matrix_iso_fun option =
    let
      val f = #field alg
      val fctxU = RatFunField.uniFieldCtx f
      val rctxU = #ring fctxU
      val zU = RatFunField.uniZero f
      val oU = RatFunField.uniOne f
      val a = #a alg
      val b = #b alg
      fun mkMat (m00, m01, m10, m11) =
        Vector.fromList [Vector.fromList [m00, m01], Vector.fromList [m10, m11]]
      fun buildIso (img1, imgI, imgJ, imgK) : 'a matrix_iso_fun =
        let
          val imgs = Vector.fromList [img1, imgI, imgJ, imgK]
          fun flat m =
            Vector.fromList [Vector.sub (Vector.sub (m, 0), 0), Vector.sub (Vector.sub (m, 0), 1),
                             Vector.sub (Vector.sub (m, 1), 0), Vector.sub (Vector.sub (m, 1), 1)]
          val fwd = Vector.map flat imgs
          val invFwd =
            case MatCtx.invOpt fctxU fwd of
              SOME m => m
            | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.isMatrixRingFun",
                        "splitting matrix is singular")
          fun scaleM (c, m) = Vector.map (Vector.map (fn v => RatFunField.uniMul (f, c, v))) m
          fun toMatrix (EltFun (x0, x1, x2, x3)) =
            MatCtx.add rctxU (
              MatCtx.add rctxU (scaleM (x0, img1), scaleM (x1, imgI)),
              MatCtx.add rctxU (scaleM (x2, imgJ), scaleM (x3, imgK)))
          fun fromMatrix (m : 'a RatFunField.uni_elt MatCtx.mat) =
            if Vector.length m <> 2 orelse Vector.length (Vector.sub (m, 0)) <> 2 orelse
               Vector.length (Vector.sub (m, 1)) <> 2 then
              MathError.raiseError (MathError.DimensionMismatch, "QuatAlg.isMatrixRingFun.fromMatrix",
                "expected 2x2 matrix")
            else
              let
                val res = MatCtx.mul rctxU (Vector.fromList [flat m], invFwd)
                val row = Vector.sub (res, 0)
              in
                EltFun (Vector.sub (row, 0), Vector.sub (row, 1),
                        Vector.sub (row, 2), Vector.sub (row, 3))
              end
        in
          {toMatrix = toMatrix, fromMatrix = fromMatrix}
        end
    in
      case #ffCtxOpt alg of
        NONE =>
          MathError.raiseError (MathError.Unsupported, "QuatAlg.isMatrixRingFun",
            "splitting test requires a finite base field (use *FunFF)")
      | SOME ffCtx =>
          if not (isSplitFun alg) then NONE
          else if not (#isChar2 alg) then
            (case sqrtInUniFunFF (f, ffCtx, a) of
               SOME s =>
                 let
                   val mi = mkMat (s, zU, zU, RatFunField.uniNeg (f, s))
                   val mj = mkMat (zU, b, oU, zU)
                   val mk = MatCtx.mul rctxU (mi, mj)
                 in
                   SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                 end
             | NONE =>
                 (case sqrtInUniFunFF (f, ffCtx, b) of
                    SOME s =>
                      let
                        val mi = mkMat (zU, a, oU, zU)
                        val mj = mkMat (s, zU, zU, RatFunField.uniNeg (f, s))
                        val mk = MatCtx.mul rctxU (mi, mj)
                      in
                        SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                      end
                  | NONE =>
                      let
                        val rctx = #ring (#field ffCtx)
                        val aProd = PolyCtx.mul rctx (RatFunField.uniNumerator a, RatFunField.uniDenominator a)
                        val bProd = PolyCtx.mul rctx (RatFunField.uniNumerator b, RatFunField.uniDenominator b)
                        val (a0, sA) = stripSquarePolyFF (ffCtx, aProd)
                        val (b0, sB) = stripSquarePolyFF (ffCtx, bProd)
                        val (x, y, z) = solveConicOddFF (ffCtx, a0, b0)
                        (* a0 * x^2 + b0 * y^2 = z^2 => (z / (y * sB/denB))^2 - a * (x * sA/denA / (y * sB/denB))^2 = b *)
                        val aScale = RatFunField.uniMake (f, sA, RatFunField.uniDenominator a)
                        val bScale = RatFunField.uniMake (f, sB, RatFunField.uniDenominator b)
                        val xU = RatFunField.uniMul (f, RatFunField.uniFromPoly (f, x), aScale)
                        val yU = RatFunField.uniMul (f, RatFunField.uniFromPoly (f, y), bScale)
                        val zU0 = RatFunField.uniFromPoly (f, z)
                        val u = RatFunField.uniDivF (f, zU0, yU)
                        val v = RatFunField.uniDivF (f, xU, yU)
                        val mi = mkMat (zU, a, oU, zU)
                        val mj = mkMat (u, RatFunField.uniNeg (f, RatFunField.uniMul (f, a, v)),
                                        v, RatFunField.uniNeg (f, u))
                        val mk = MatCtx.mul rctxU (mi, mj)
                      in
                        SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                      end))
          else
            (* Char 2: [a, b)_F split *)
            (case sqrtInUniFunFF (f, ffCtx, b) of
               SOME s =>
                 let
                   val mi = mkMat (zU, a, oU, oU)
                   val mj = mkMat (s, s, zU, s)
                   val mk = MatCtx.mul rctxU (mi, mj)
                 in
                   SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                 end
             | NONE =>
                 let
                   (* Check if a = c^2 + c via Artin-Schreier reduction *)
                   val fctx = #field ffCtx
                   val rctx = #ring fctx
                   fun tryASPoly (p : 'a PolyCtx.poly) : 'a PolyCtx.poly option =
                     let
                       fun reduce (cur : 'a PolyCtx.poly, cAcc : 'a PolyCtx.poly) =
                         let val d = PolyCtx.degree cur in
                           if d < 0 then SOME cAcc
                           else if d = 0 then
                             let
                               val c0 = Vector.sub (cur, 0)
                               val qP = PolyCtx.normalize rctx (Vector.fromList [c0, #one rctx, #one rctx])
                             in
                               case PolyCtx.rootsFiniteField ffCtx qP of
                                 (rt, _) :: _ => SOME (PolyCtx.add rctx (cAcc, polyConst (rctx, rt)))
                               | [] => NONE
                             end
                           else if d mod 2 = 1 then NONE
                           else
                             let
                               val lc = Vector.sub (cur, d)
                               val sLc = valOf (sqrtInFF (ffCtx, lc))
                               val halfD = d div 2
                               val term = PolyCtx.normalize rctx (Vector.tabulate (halfD + 1, fn i =>
                                 if i = halfD then sLc else #zero rctx))
                               val t2 = PolyCtx.mul rctx (term, term)
                               val next = PolyCtx.add rctx (cur, PolyCtx.add rctx (t2, term))
                             in
                               reduce (next, PolyCtx.add rctx (cAcc, term))
                             end
                         end
                     in
                       reduce (p, Vector.fromList [])
                     end
                   val aDen = RatFunField.uniDenominator a
                 in
                   if PolyCtx.degree aDen = 0 then
                     case tryASPoly (RatFunField.uniNumerator a) of
                       SOME cPoly =>
                         let
                           val cU = RatFunField.uniFromPoly (f, cPoly)
                           val mi = mkMat (cU, zU, zU, RatFunField.uniAdd (f, cU, oU))
                           val mj = mkMat (zU, b, oU, zU)
                           val mk = MatCtx.mul rctxU (mi, mj)
                         in
                           SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                         end
                     | NONE =>
                         (* Check if a / b is a square s^2 => N(s^-1 * i) = a / s^2 = b *)
                         (case sqrtInUniFunFF (f, ffCtx, RatFunField.uniDivF (f, a, b)) of
                            SOME s =>
                              let
                                val v = RatFunField.uniInv (f, s)
                                val mi = mkMat (zU, a, oU, oU)
                                val mj = mkMat (zU, RatFunField.uniMul (f, a, v), v, zU)
                                val mk = MatCtx.mul rctxU (mi, mj)
                              in
                                SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                              end
                          | NONE =>
                              (* Polynomial norm descent N_L(u + v*i) = u^2 + u*v + a*v^2 = b *)
                              let
                                val aP = RatFunField.uniNumerator a
                                val bProd = PolyCtx.mul rctx (RatFunField.uniNumerator b, RatFunField.uniDenominator b)
                                val (b0, sB) = stripSquarePolyFF (ffCtx, bProd)
                                fun solveNormAS (curB : 'a PolyCtx.poly, depth : int)
                                      : 'a RatFunField.uni_elt * 'a RatFunField.uni_elt =
                                  if depth > 64 then
                                    MathError.raiseError (MathError.Budget, "QuatAlg.isMatrixRingFun",
                                      "char-2 norm descent exceeded iteration budget")
                                  else if PolyCtx.degree curB = 0 then
                                    let val s = valOf (sqrtInFF (ffCtx, Vector.sub (curB, 0))) in
                                      (RatFunField.uniFromBase (f, s), zU)
                                    end
                                  else
                                    let
                                      val (_, facs) = PolyCtx.factorFiniteField ffCtx curB
                                      val crtPairs = List.map (fn (p, _) =>
                                        let
                                          val kapCtx = mkPolyResidueFFCtx (ffCtx, p)
                                          val kapR = #ring (#field kapCtx)
                                          val (_, aModP) = PolyCtx.divRem fctx (aP, p)
                                          val asPoly = PolyCtx.normalize kapR
                                            (Vector.fromList [aModP, #one kapR, #one kapR])
                                          val rP =
                                            case PolyCtx.rootsFiniteField kapCtx asPoly of
                                              (rt, _) :: _ => rt
                                            | [] => MathError.raiseError (MathError.Domain,
                                                      "QuatAlg.isMatrixRingFun",
                                                      "Artin-Schreier local root missing")
                                        in
                                          (rP, p)
                                        end) facs
                                      val r = crtPolys (fctx, crtPairs)
                                      val h = PolyCtx.add rctx (PolyCtx.add rctx (PolyCtx.mul rctx (r, r), r), aP)
                                    in
                                      if PolyCtx.degree h < 0 then
                                        MathError.raiseError (MathError.Domain, "QuatAlg.isMatrixRingFun",
                                          "unexpected trivial Artin-Schreier norm")
                                      else
                                        let
                                          val (dPoly, _) = PolyCtx.divRem fctx (h, curB)
                                          val (d0, sD) = stripSquarePolyFF (ffCtx, dPoly)
                                          val () =
                                            if PolyCtx.degree d0 >= PolyCtx.degree curB then
                                              MathError.raiseError (MathError.Unsupported, "QuatAlg.isMatrixRingFun",
                                                "char-2 norm descent did not reduce degree")
                                            else ()
                                          val (u0, v0) = solveNormAS (d0, depth + 1)
                                          (* Multiply (u0 + v0*i) * (r + i) / (d0 * sD) *)
                                          val rU = RatFunField.uniFromPoly (f, r)
                                          val uNum = RatFunField.uniAdd (f, RatFunField.uniMul (f, u0, rU),
                                                       RatFunField.uniMul (f, v0, a))
                                          val vNum = RatFunField.uniAdd (f, u0,
                                                       RatFunField.uniMul (f, v0, RatFunField.uniAdd (f, rU, oU)))
                                          val denU = RatFunField.uniFromPoly (f, PolyCtx.mul rctx (d0, sD))
                                        in
                                          (RatFunField.uniDivF (f, uNum, denU),
                                           RatFunField.uniDivF (f, vNum, denU))
                                        end
                                    end
                                val (u0, v0) = solveNormAS (b0, 0)
                                val bScale = RatFunField.uniMake (f, sB, RatFunField.uniDenominator b)
                                val u = RatFunField.uniMul (f, u0, bScale)
                                val v = RatFunField.uniMul (f, v0, bScale)
                                val mi = mkMat (zU, a, oU, oU)
                                val mj = mkMat (u, RatFunField.uniAdd (f, u, RatFunField.uniMul (f, a, v)), v, u)
                                val mk = MatCtx.mul rctxU (mi, mj)
                              in
                                SOME (buildIso (mkMat (oU, zU, zU, oU), mi, mj, mk))
                              end)
                   else
                     MathError.raiseError (MathError.Unsupported, "QuatAlg.isMatrixRingFun",
                       "char-2 splitting with poles in a requires integral Artin-Schreier form")
                 end)
    end

  (* ---- K[t]-orders and ideals in quat_fun (row-HNF over K[t]) ---- *)

  fun normalizeLatFun (fctx : 'a RingCtx.field_ctx, hnfM : 'a PolyCtx.poly MatCtx.mat,
                       denom : 'a PolyCtx.poly) : 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly =
    let
      val top4 = Vector.tabulate (4, fn r => Vector.sub (hnfM, r))
      val monDen = PolyCtx.makeMonic fctx denom
      val g0 =
        let
          fun loop (r, c, g) =
            if PolyCtx.degree g = 0 then g
            else if r >= 4 then g
            else if c >= 4 then loop (r + 1, 0, g)
            else loop (r, c + 1, PolyCtx.gcd fctx (g, Vector.sub (Vector.sub (top4, r), c)))
        in
          loop (0, 0, monDen)
        end
    in
      if PolyCtx.degree g0 <= 0 then (top4, monDen)
      else
        let
          val dOut = PolyCtx.makeMonic fctx (#1 (PolyCtx.divRem fctx (monDen, g0)))
          val hOut = Vector.map (Vector.map (fn p => #1 (PolyCtx.divRem fctx (p, g0)))) top4
        in
          (hOut, dOut)
        end
    end

  fun clearDenomFunMat (f : 'a RatFunField.uni_field, rows : 'a RatFunField.uni_elt MatCtx.mat)
        : 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly =
    let
      val fctx = RatFunField.uniBaseCtx f
      val rctx = #ring fctx
      val oneP = polyConst (rctx, #one rctx)
      val denLcm = Vector.foldl (fn (row, acc) =>
        Vector.foldl (fn (x, a2) => PolyCtx.lcm fctx (a2, RatFunField.uniDenominator x)) acc row) oneP rows
      val polyMat = Vector.map (Vector.map (fn x =>
        let
          val (q, _) = PolyCtx.divRem fctx (denLcm, RatFunField.uniDenominator x)
        in
          PolyCtx.mul rctx (RatFunField.uniNumerator x, q)
        end)) rows
    in
      (polyMat, PolyCtx.makeMonic fctx denLcm)
    end

  fun canonicalLatFunFromElts (oper : string, f : 'a RatFunField.uni_field, elts : 'a elt_fun list)
        : 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly =
    if List.null elts then
      MathError.raiseError (MathError.Domain, oper, "empty generator list")
    else
      let
        val fctx = RatFunField.uniBaseCtx f
        val ectx = PolyCtx.polyEuclideanCtx fctx
        val (pMat, den) = clearDenomFunMat (f, Vector.fromList (List.map eltFunToVec elts))
        val {h, ...} = MatCtx.hnfEuclidean ectx pMat
      in
        if Vector.length h < 4 orelse PolyCtx.degree (Vector.sub (Vector.sub (h, 3), 3)) < 0 then
          MathError.raiseError (MathError.Domain, oper, "lattice generators must have full rank 4")
        else normalizeLatFun (fctx, h, den)
      end

  fun latBasisEltsFun (f : 'a RatFunField.uni_field, hnf : 'a PolyCtx.poly MatCtx.mat,
                       denom : 'a PolyCtx.poly) : 'a elt_fun vector =
    Vector.tabulate (4, fn r =>
      let val row = Vector.sub (hnf, r) in
        EltFun (RatFunField.uniMake (f, Vector.sub (row, 0), denom),
                RatFunField.uniMake (f, Vector.sub (row, 1), denom),
                RatFunField.uniMake (f, Vector.sub (row, 2), denom),
                RatFunField.uniMake (f, Vector.sub (row, 3), denom))
      end)

  fun latCoordsOptFun (f : 'a RatFunField.uni_field, hnf : 'a PolyCtx.poly MatCtx.mat,
                       denom : 'a PolyCtx.poly, x : 'a elt_fun) : 'a PolyCtx.poly vector option =
    let
      val fctx = RatFunField.uniBaseCtx f
      val fctxU = RatFunField.uniFieldCtx f
      val rctxU = #ring fctxU
      val hMatU = Vector.map (Vector.map (fn p => RatFunField.uniMake (f, p, denom))) hnf
    in
      case MatCtx.solveOpt fctxU (hMatU, Vector.fromList [eltFunToVec x]) of
        NONE => NONE
      | SOME sol =>
          let
            val row = Vector.sub (sol, 0)
          in
            if Vector.all (fn c => PolyCtx.degree (RatFunField.uniDenominator c) = 0) row then
              SOME (Vector.map RatFunField.uniNumerator row)
            else NONE
          end
    end

  fun latContainsFun (f, hnf, denom, x) = Option.isSome (latCoordsOptFun (f, hnf, denom, x))

  fun latEqualFun (fctx : 'a RingCtx.field_ctx, h1 : 'a PolyCtx.poly MatCtx.mat, d1 : 'a PolyCtx.poly,
                   h2 : 'a PolyCtx.poly MatCtx.mat, d2 : 'a PolyCtx.poly) : bool =
    polyEqual (fctx, d1, d2) andalso
    let
      fun chk (r, c) =
        if r >= 4 then true
        else if c >= 4 then chk (r + 1, 0)
        else if polyEqual (fctx, Vector.sub (Vector.sub (h1, r), c), Vector.sub (Vector.sub (h2, r), c))
        then chk (r, c + 1)
        else false
    in
      chk (0, 0)
    end

  fun latMulRawFun (alg : 'a quat_fun, h1, d1, h2, d2) =
    let
      val f = #field alg
      val b1 = latBasisEltsFun (f, h1, d1)
      val b2 = latBasisEltsFun (f, h2, d2)
      val prods = List.concat (List.tabulate (4, fn r =>
        List.tabulate (4, fn s => mulFun (alg, Vector.sub (b1, r), Vector.sub (b2, s)))))
    in
      canonicalLatFunFromElts ("QuatAlg.idealMulFun", f, prods)
    end

  fun latConjRawFun (alg : 'a quat_fun, h, d) =
    let
      val f = #field alg
      val bs = latBasisEltsFun (f, h, d)
      val cbs = List.tabulate (4, fn r => conjugateFun (alg, Vector.sub (bs, r)))
    in
      canonicalLatFunFromElts ("QuatAlg.conjugateIdealFun", f, cbs)
    end

  (* Exact K[t]-dual colon {x : x * J <= I} (leftSide = true) or {x : J * x <= I} *)
  fun latColonRawFun (alg : 'a quat_fun, hI, dI, hJ, dJ, leftSide : bool)
        : 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly =
    let
      val f = #field alg
      val fctx = RatFunField.uniBaseCtx f
      val fctxU = RatFunField.uniFieldCtx f
      val rctxU = #ring fctxU
      val ectx = PolyCtx.polyEuclideanCtx fctx
      val std = Vector.fromList [oneFun alg, iGenFun alg, jGenFun alg, kGenFun alg]
      val bJ = latBasisEltsFun (f, hJ, dJ)
      val hIMatU = Vector.map (Vector.map (fn p => RatFunField.uniMake (f, p, dI))) hI
      val hIInv =
        case MatCtx.invOpt fctxU hIMatU of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.idealColonFun", "singular ideal basis")
      val mBlocks = Vector.tabulate (4, fn s =>
        let
          val ws = Vector.sub (bJ, s)
          val mulM = Vector.tabulate (4, fn r =>
            let
              val er = Vector.sub (std, r)
              val prod = if leftSide then mulFun (alg, er, ws) else mulFun (alg, ws, er)
            in
              eltFunToVec prod
            end)
        in
          MatCtx.mul rctxU (mulM, hIInv)
        end)
      val bMatU = Vector.tabulate (16, fn rowIdx =>
        let
          val s = rowIdx div 4
          val col = rowIdx mod 4
          val ms = Vector.sub (mBlocks, s)
        in
          Vector.tabulate (4, fn r => Vector.sub (Vector.sub (ms, r), col))
        end)
      val (bPoly, denD) = clearDenomFunMat (f, bMatU)
      val {h = hB, ...} = MatCtx.hnfEuclidean ectx bPoly
      val rTopU = Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn c => RatFunField.uniFromPoly (f, Vector.sub (Vector.sub (hB, r), c))))
      val rInvT =
        case MatCtx.invOpt fctxU rTopU of
          SOME m => MatCtx.transpose m
        | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.idealColonFun", "singular colon system")
      val denU = RatFunField.uniFromPoly (f, denD)
      val basisElts = List.tabulate (4, fn r =>
        vecToEltFun (Vector.map (fn v => RatFunField.uniMul (f, denU, v)) (Vector.sub (rInvT, r))))
    in
      canonicalLatFunFromElts ("QuatAlg.idealColonFun", f, basisElts)
    end

  fun latInterRawFun (alg : 'a quat_fun, h1, d1, h2, d2) : 'a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly =
    let
      (* I1 cap I2 = (I1^vee + I2^vee)^vee via exact K[t] duality *)
      val f = #field alg
      val fctx = RatFunField.uniBaseCtx f
      val fctxU = RatFunField.uniFieldCtx f
      val ectx = PolyCtx.polyEuclideanCtx fctx
      fun dualLat (h, d) =
        let
          val mU = Vector.map (Vector.map (fn p => RatFunField.uniMake (f, p, d))) h
          val invT =
            case MatCtx.invOpt fctxU mU of
              SOME m => MatCtx.transpose m
            | NONE => MathError.raiseError (MathError.Singular, "QuatAlg.orderIntersectionFun", "singular lattice")
          val (pMat, den) = clearDenomFunMat (f, invT)
          val {h = hD, ...} = MatCtx.hnfEuclidean ectx pMat
        in
          normalizeLatFun (fctx, hD, den)
        end
      val (hd1, dd1) = dualLat (h1, d1)
      val (hd2, dd2) = dualLat (h2, d2)
      val b1 = latBasisEltsFun (f, hd1, dd1)
      val b2 = latBasisEltsFun (f, hd2, dd2)
      val sumList = List.tabulate (4, fn i => Vector.sub (b1, i)) @
                    List.tabulate (4, fn i => Vector.sub (b2, i))
      val (hSum, dSum) = canonicalLatFunFromElts ("QuatAlg.orderIntersectionFun", f, sumList)
    in
      dualLat (hSum, dSum)
    end

  fun exactPolySqrt (ffCtxOpt : 'a RingCtx.finite_field_ctx option, fctx : 'a RingCtx.field_ctx,
                     p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val rctx = #ring fctx
      val pm = PolyCtx.makeMonic fctx p
      val d = PolyCtx.degree pm
    in
      if d < 0 then pm
      else if d = 0 then polyConst (rctx, #one rctx)
      else if #characteristic rctx = twoI then
        case ffCtxOpt of
          SOME ffCtx =>
            let
              val degF = #degree ffCtx
              fun sqrtC c = if degF <= 1 then c else #frobenius ffCtx (c, degF - 1)
            in
              PolyCtx.normalize rctx (Vector.tabulate (d div 2 + 1, fn i =>
                sqrtC (Vector.sub (pm, 2 * i))))
            end
        | NONE => MathError.raiseError (MathError.Unsupported, "QuatAlg.orderDiscriminantFun",
                    "char-2 polynomial square root requires a finite base field")
      else
        let
          val sqf = PolyCtx.factorSqfField fctx pm
          val oneP = polyConst (rctx, #one rctx)
        in
          PolyCtx.makeMonic fctx (List.foldl (fn ((g, e), acc) =>
            if e mod 2 <> 0 then
              MathError.raiseError (MathError.Domain, "QuatAlg.orderDiscriminantFun",
                "order Gram determinant is not a square polynomial")
            else PolyCtx.mul rctx (acc, polyPow (rctx, g, e div 2))) oneP sqf)
        end
    end

  fun orderDiscriminantFun (ord : 'a order_fun) : 'a PolyCtx.poly =
    let
      val alg = #alg ord
      val f = #field alg
      val fctx = RatFunField.uniBaseCtx f
      val fctxU = RatFunField.uniFieldCtx f
      val bs = latBasisEltsFun (f, #hnf ord, #denom ord)
      val gMat = Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn s =>
          traceFun (alg, mulFun (alg, Vector.sub (bs, r), conjugateFun (alg, Vector.sub (bs, s))))))
      val detU = MatCtx.det fctxU gMat
    in
      if PolyCtx.degree (RatFunField.uniDenominator detU) <> 0 then
        MathError.raiseError (MathError.Domain, "QuatAlg.orderDiscriminantFun",
          "order Gram determinant is not integral in K[t]")
      else exactPolySqrt (#ffCtxOpt alg, fctx, RatFunField.uniNumerator detU)
    end

  fun orderAlgFun (ord : 'a order_fun) = #alg ord
  fun orderBasisFun (ord : 'a order_fun) = latBasisEltsFun (#field (#alg ord), #hnf ord, #denom ord)
  fun orderContainsFun (ord : 'a order_fun, x : 'a elt_fun) =
    latContainsFun (#field (#alg ord), #hnf ord, #denom ord, x)
  fun orderEqualFun (o1 : 'a order_fun, o2 : 'a order_fun) =
    latEqualFun (RatFunField.uniBaseCtx (#field (#alg o1)), #hnf o1, #denom o1, #hnf o2, #denom o2)

  fun orderLevelFun (ord : 'a order_fun) : 'a PolyCtx.poly =
    let
      val alg = #alg ord
      val fctx = RatFunField.uniBaseCtx (#field alg)
      val dOrd = orderDiscriminantFun ord
      val dAlg = discriminantFun alg
    in
      case PolyCtx.exactDiv fctx (dOrd, dAlg) of
        SOME q => PolyCtx.makeMonic fctx q
      | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.orderLevelFun",
                  "order discriminant not divisible by algebra discriminant")
    end

  fun isMaximalOrderFun (ord : 'a order_fun) : bool =
    let val fctx = RatFunField.uniBaseCtx (#field (#alg ord)) in
      polyEqual (fctx, orderDiscriminantFun ord, discriminantFun (#alg ord))
    end

  fun analyzeOrderModPFun (ord : 'a order_fun, pRaw : 'a PolyCtx.poly)
        : 'a PolyCtx.poly residue_analysis =
    let
      val alg = #alg ord
      val ffCtx = requireFunFF ("QuatAlg.analyzeOrderModPFun", alg)
      val f = #field alg
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val p = PolyCtx.makeMonic fctx pRaw
      val kapCtx = mkPolyResidueFFCtx (ffCtx, p)
      val kapR = #ring (#field kapCtx)
      val bs = orderBasisFun ord
      val h = #hnf ord
      val d = #denom ord
      fun toKapCoords (x : 'a elt_fun) : 'a PolyCtx.poly vector =
        case latCoordsOptFun (f, h, d, x) of
          SOME cs => Vector.map (fn q => #2 (PolyCtx.divRem fctx (q, p))) cs
        | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.analyzeOrderModPFun",
                    "element not in order")
      val mulTabs = Vector.tabulate (4, fn r =>
        Vector.tabulate (4, fn s =>
          toKapCoords (mulFun (alg, Vector.sub (bs, r), Vector.sub (bs, s)))))
      fun mulA (x : 'a PolyCtx.poly vector, y : 'a PolyCtx.poly vector) : 'a PolyCtx.poly vector =
        Vector.tabulate (4, fn t =>
          let
            fun sumR (r, acc) =
              if r >= 4 then acc
              else
                let val xr = Vector.sub (x, r) in
                  if #isZero kapR xr then sumR (r + 1, acc)
                  else
                    let
                      fun sumS (s, a2) =
                        if s >= 4 then a2
                        else
                          let
                            val ys = Vector.sub (y, s)
                            val c = Vector.sub (Vector.sub (Vector.sub (mulTabs, r), s), t)
                          in
                            sumS (s + 1, #add kapR (a2, #mul kapR (#mul kapR (xr, ys), c)))
                          end
                    in
                      sumR (r + 1, sumS (0, acc))
                    end
                end
          in
            sumR (0, #zero kapR)
          end)
      fun liftVec (v : 'a PolyCtx.poly vector) : 'a elt_fun =
        let
          fun go (r, acc) =
            if r >= 4 then acc
            else go (r + 1, addFun (alg, acc,
              scaleFun (alg, RatFunField.uniFromPoly (f, Vector.sub (v, r)), Vector.sub (bs, r))))
        in
          go (0, zeroFun alg)
        end
      val trdVals = Vector.map (fn e =>
        let val t = traceFun (alg, e) in
          #2 (PolyCtx.divRem fctx (RatFunField.uniNumerator t, p))
        end) bs
      fun trdA (v : 'a PolyCtx.poly vector) : 'a PolyCtx.poly =
        let
          fun go (i, acc) =
            if i >= 4 then acc
            else go (i + 1, #add kapR (acc, #mul kapR (Vector.sub (v, i), Vector.sub (trdVals, i))))
        in
          go (0, #zero kapR)
        end
      fun nrdA (v : 'a PolyCtx.poly vector) : 'a PolyCtx.poly =
        let val n = normFun (alg, liftVec v) in
          #2 (PolyCtx.divRem fctx (RatFunField.uniNumerator n, p))
        end
      fun trdPair (u, v) = trdA (mulA (u, v))
      val oneVec = toKapCoords (oneFun alg)
    in
      analyzeResidue4 kapCtx {
        oneVec = oneVec,
        mulA = mulA,
        trdA = trdA,
        nrdA = nrdA,
        trdPair = trdPair
      }
    end

  fun liftKapVecInOrderFun (ord : 'a order_fun, v : 'a PolyCtx.poly vector) : 'a elt_fun =
    let
      val alg = #alg ord
      val f = #field alg
      val bs = orderBasisFun ord
      fun go (r, acc) =
        if r >= 4 then acc
        else go (r + 1, addFun (alg, acc,
          scaleFun (alg, RatFunField.uniFromPoly (f, Vector.sub (v, r)), Vector.sub (bs, r))))
    in
      go (0, zeroFun alg)
    end

  fun pMaximalOrderFun (ord : 'a order_fun, pRaw : 'a PolyCtx.poly) : 'a order_fun =
    let
      val alg = #alg ord
      val ffCtx = requireFunFF ("QuatAlg.pMaximalOrderFun", alg)
      val f = #field alg
      val fctx = #field ffCtx
      val p = PolyCtx.makeMonic fctx pRaw
      val () =
        if PolyCtx.degree p < 1 then
          MathError.raiseError (MathError.Domain, "QuatAlg.pMaximalOrderFun",
            "p must be non-constant")
        else if not (PolyCtx.isIrreducibleFiniteField ffCtx p) then
          MathError.raiseError (MathError.NotIrreducible, "QuatAlg.pMaximalOrderFun",
            "p must be irreducible over base finite field")
        else ()
      val pU = RatFunField.uniFromPoly (f, p)
      fun step (cur : 'a order_fun) : 'a order_fun =
        let
          val dCur = orderDiscriminantFun cur
        in
          if not (Option.isSome (PolyCtx.exactDiv fctx (dCur, p))) then cur
          else
            let
              val {radical, classification} = analyzeOrderModPFun (cur, p)
            in
              if Vector.length radical = 0 then cur
              else
                let
                  val bs = orderBasisFun cur
                  val pBs = List.tabulate (4, fn i => scaleFun (alg, pU, Vector.sub (bs, i)))
                  val radElts = List.tabulate (Vector.length radical, fn i =>
                    liftKapVecInOrderFun (cur, Vector.sub (radical, i)))
                  val (hIp, dIp) = canonicalLatFunFromElts ("QuatAlg.pMaximalOrderFun", f, pBs @ radElts)
                  val (hNext, dNext) = latColonRawFun (alg, hIp, dIp, hIp, dIp, true)
                  val nextOrd = {alg = alg, hnf = hNext, denom = dNext}
                in
                  if not (orderEqualFun (nextOrd, cur)) then step nextOrd
                  else
                    case classification of
                      ResField2 => cur
                    | ResMatrix _ => cur
                    | ResSplit2 eVec =>
                        let
                          val eElt = liftKapVecInOrderFun (cur, eVec)
                          val oeGens = List.tabulate (4, fn i => mulFun (alg, Vector.sub (bs, i), eElt))
                          val ipBs = latBasisEltsFun (f, hIp, dIp)
                          val ipList = List.tabulate (4, fn i => Vector.sub (ipBs, i))
                          val (hM, dM) = canonicalLatFunFromElts ("QuatAlg.pMaximalOrderFun", f, oeGens @ ipList)
                          val (hMax, dMax) = latColonRawFun (alg, hM, dM, hM, dM, false)
                        in
                          step {alg = alg, hnf = hMax, denom = dMax}
                        end
                    | ResLocal1 => cur
                end
            end
        end
    in
      step ord
    end

  fun maximalOrderFun (alg : 'a quat_fun) : 'a order_fun =
    let
      val ffCtx = requireFunFF ("QuatAlg.maximalOrderFun", alg)
      val f = #field alg
      val a = #a alg
      val b = #b alg
      val dA = RatFunField.uniFromPoly (f, RatFunField.uniDenominator a)
      val dB = RatFunField.uniFromPoly (f, RatFunField.uniDenominator b)
      val initElts = [
        oneFun alg,
        scaleFun (alg, dA, iGenFun alg),
        scaleFun (alg, dB, jGenFun alg),
        scaleFun (alg, RatFunField.uniMul (f, dA, dB), kGenFun alg)
      ]
      val (h0, d0) = canonicalLatFunFromElts ("QuatAlg.maximalOrderFun", f, initElts)
      val ord0 = {alg = alg, hnf = h0, denom = d0}
      val disc0 = orderDiscriminantFun ord0
      val facs = if PolyCtx.degree disc0 < 1 then [] else #2 (PolyCtx.factorFiniteField ffCtx disc0)
    in
      List.foldl (fn ((p, _), acc) => pMaximalOrderFun (acc, p)) ord0 facs
    end

  fun orderIntersectionFun (o1 : 'a order_fun, o2 : 'a order_fun) : 'a order_fun =
    let
      val (h, d) = latInterRawFun (#alg o1, #hnf o1, #denom o1, #hnf o2, #denom o2)
    in
      {alg = #alg o1, hnf = h, denom = d}
    end

  fun isEichlerOrderFun (ord : 'a order_fun) : bool =
    let
      val alg = #alg ord
      val ffCtx = requireFunFF ("QuatAlg.isEichlerOrderFun", alg)
      val fctx = #field ffCtx
      val dOrd = orderDiscriminantFun ord
      val dAlg = discriminantFun alg
    in
      case PolyCtx.exactDiv fctx (dOrd, dAlg) of
        NONE => false
      | SOME _ =>
          let
            val facs = if PolyCtx.degree dOrd < 1 then [] else #2 (PolyCtx.factorFiniteField ffCtx dOrd)
            fun checkP (p : 'a PolyCtx.poly, e : int) : bool =
              if Option.isSome (PolyCtx.exactDiv fctx (dAlg, p)) then e = 1
              else
                case #classification (analyzeOrderModPFun (ord, p)) of
                  ResSplit2 _ => true
                | ResMatrix _ => true
                | _ => false
          in
            List.all checkP facs
          end
    end

  fun eichlerOrderFun (omax : 'a order_fun, levelPolyRaw : 'a PolyCtx.poly) : 'a order_fun =
    let
      val alg = #alg omax
      val ffCtx = requireFunFF ("QuatAlg.eichlerOrderFun", alg)
      val f = #field alg
      val fctx = #field ffCtx
      val rctx = #ring fctx
      val () =
        if not (isMaximalOrderFun omax) then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderFun",
            "base order must be maximal")
        else if PolyCtx.degree levelPolyRaw < 0 then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderFun",
            "level polynomial must be nonzero")
        else ()
      val levelPoly = PolyCtx.makeMonic fctx levelPolyRaw
      val dAlg = discriminantFun alg
      val () =
        if PolyCtx.degree (PolyCtx.gcd fctx (levelPoly, dAlg)) > 0 then
          MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderFun",
            "level polynomial must be coprime to algebra discriminant")
        else ()
    in
      if PolyCtx.degree levelPoly = 0 then omax
      else
        let
          val bs = orderBasisFun omax
          val hO = #hnf omax
          val dO = #denom omax
          fun reduceModQ (x : 'a elt_fun, qMod : 'a PolyCtx.poly) : 'a elt_fun =
            case latCoordsOptFun (f, hO, dO, x) of
              SOME cs => liftKapVecInOrderFun (omax, Vector.map (fn c => #2 (PolyCtx.divRem fctx (c, qMod))) cs)
            | NONE => MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderFun",
                        "element left maximal order during Hensel lift")
          val threeU = RatFunField.uniFromBase (f, #fromInt rctx threeI)
          val twoU = RatFunField.uniFromBase (f, #fromInt rctx twoI)
          fun eichlerAtPrPow (p : 'a PolyCtx.poly, ePow : int) : 'a order_fun =
            case #classification (analyzeOrderModPFun (omax, p)) of
              ResMatrix (e11Vec, _) =>
                let
                  val pPow = polyPow (rctx, p, ePow)
                  val eInit = liftKapVecInOrderFun (omax, e11Vec)
                  fun hensel (cur : 'a elt_fun, kPow : int) : 'a elt_fun =
                    if kPow >= ePow then cur
                    else
                      let
                        val cur2 = sqrFun (alg, cur)
                        val next =
                          if #isChar2 alg then reduceModQ (cur2, pPow)
                          else
                            let val cur3 = mulFun (alg, cur2, cur) in
                              reduceModQ (subFun (alg, scaleFun (alg, threeU, cur2),
                                                       scaleFun (alg, twoU, cur3)), pPow)
                            end
                      in
                        hensel (next, 2 * kPow)
                      end
                  val eLifted = hensel (eInit, 1)
                  val pPowU = RatFunField.uniFromPoly (f, pPow)
                  val eGens = List.tabulate (4, fn i => mulFun (alg, eLifted, Vector.sub (bs, i)))
                  val pGens = List.tabulate (4, fn i => scaleFun (alg, pPowU, Vector.sub (bs, i)))
                  val (hL, dL) = canonicalLatFunFromElts ("QuatAlg.eichlerOrderFun", f, eGens @ pGens)
                  val (hOL, dOL) = latColonRawFun (alg, hL, dL, hL, dL, true)
                in
                  orderIntersectionFun (omax, {alg = alg, hnf = hOL, denom = dOL})
                end
            | _ => MathError.raiseError (MathError.Domain, "QuatAlg.eichlerOrderFun",
                     "maximal order failed to split modulo unramified prime")
          val (_, facs) = PolyCtx.factorFiniteField ffCtx levelPoly
        in
          List.foldl (fn ((p, e), acc) =>
            orderIntersectionFun (acc, eichlerAtPrPow (p, e))) omax facs
        end
    end

  fun idealFromOrderFun (ord : 'a order_fun) : 'a ideal_fun = ord

  fun idealFromGensFun (ord : 'a order_fun, gens : 'a elt_fun list) : 'a ideal_fun =
    let
      val alg = #alg ord
      val f = #field alg
      val bs = orderBasisFun ord
      val all = List.concat (List.map (fn g =>
        List.tabulate (4, fn i => mulFun (alg, Vector.sub (bs, i), g))) gens)
      val (h, d) = canonicalLatFunFromElts ("QuatAlg.idealFromGensFun", f, all)
    in
      {alg = alg, hnf = h, denom = d}
    end

  fun idealEqualFun (i1 : 'a ideal_fun, i2 : 'a ideal_fun) : bool =
    latEqualFun (RatFunField.uniBaseCtx (#field (#alg i1)), #hnf i1, #denom i1, #hnf i2, #denom i2)

  fun idealAlgFun (idl : 'a ideal_fun) = #alg idl
  fun idealBasisFun (idl : 'a ideal_fun) = latBasisEltsFun (#field (#alg idl), #hnf idl, #denom idl)
  fun idealContainsFun (idl : 'a ideal_fun, x : 'a elt_fun) =
    latContainsFun (#field (#alg idl), #hnf idl, #denom idl, x)

  fun idealNormFun (idl : 'a ideal_fun) : 'a RatFunField.uni_elt =
    let
      val alg = #alg idl
      val f = #field alg
      val fctx = RatFunField.uniBaseCtx f
      val rctx = #ring fctx
      val bs = idealBasisFun idl
      val vals =
        List.tabulate (4, fn r => normFun (alg, Vector.sub (bs, r))) @
        List.concat (List.tabulate (4, fn r =>
          List.tabulate (3 - r, fn off =>
            let val s = r + 1 + off in
              traceFun (alg, mulFun (alg, Vector.sub (bs, r), conjugateFun (alg, Vector.sub (bs, s))))
            end)))
      val oneP = polyConst (rctx, #one rctx)
      val denLcm = List.foldl (fn (v, acc) => PolyCtx.lcm fctx (acc, RatFunField.uniDenominator v)) oneP vals
      val gNum = List.foldl (fn (v, acc) =>
        let
          val (q, _) = PolyCtx.divRem fctx (denLcm, RatFunField.uniDenominator v)
          val numScaled = PolyCtx.mul rctx (RatFunField.uniNumerator v, q)
        in
          PolyCtx.gcd fctx (acc, numScaled)
        end) (Vector.fromList []) vals
    in
      RatFunField.uniMake (f, PolyCtx.makeMonic fctx gNum, PolyCtx.makeMonic fctx denLcm)
    end

  fun leftOrderFun (idl : 'a ideal_fun) : 'a order_fun =
    let val (h, d) = latColonRawFun (#alg idl, #hnf idl, #denom idl, #hnf idl, #denom idl, true) in
      {alg = #alg idl, hnf = h, denom = d}
    end

  fun rightOrderFun (idl : 'a ideal_fun) : 'a order_fun =
    let val (h, d) = latColonRawFun (#alg idl, #hnf idl, #denom idl, #hnf idl, #denom idl, false) in
      {alg = #alg idl, hnf = h, denom = d}
    end

  fun conjugateIdealFun (idl : 'a ideal_fun) : 'a ideal_fun =
    let val (h, d) = latConjRawFun (#alg idl, #hnf idl, #denom idl) in
      {alg = #alg idl, hnf = h, denom = d}
    end

  fun idealMulFun (i1 : 'a ideal_fun, i2 : 'a ideal_fun) : 'a ideal_fun =
    let val (h, d) = latMulRawFun (#alg i1, #hnf i1, #denom i1, #hnf i2, #denom i2) in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun idealColonLeftFun (i1 : 'a ideal_fun, i2 : 'a ideal_fun) : 'a ideal_fun =
    let val (h, d) = latColonRawFun (#alg i1, #hnf i1, #denom i1, #hnf i2, #denom i2, true) in
      {alg = #alg i1, hnf = h, denom = d}
    end

  fun idealColonRightFun (i1 : 'a ideal_fun, i2 : 'a ideal_fun) : 'a ideal_fun =
    let val (h, d) = latColonRawFun (#alg i1, #hnf i1, #denom i1, #hnf i2, #denom i2, false) in
      {alg = #alg i1, hnf = h, denom = d}
    end
end
