(* Extended motivic L-functions (`H139`) built over `LSeries` and `LFun`:
   bridges from Dokchitser `ArtinRep`, function-field elliptic curves `EllFun`,
   Hilbert newforms `HilbertMF`, Bianchi newforms `BianchiMF`, algebraic
   modular eigenforms `AlgMF`, and modular abelian varieties `ModAbVar`, plus
   general motivic tensor products, symmetric and exterior powers, quadratic
   and Dirichlet twists, products/quotients, certified Taylor expansions,
   functional-equation verification, and critical-line zero finding.

   Implements: LFUN_EXT *)

structure LFunExt :> LFUN_EXT =
struct
  type ell_fun_lfun = {
    lPoly : RatPoly.t,
    degree : int,
    rootNumber : int,
    analyticRank : int,
    functionalEqOk : bool,
    riemannHypothesisOk : bool,
    rankBound : int
  }

  type feq_check = {
    residualBits : int,
    ok : bool
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3
  val z4 : IntInf.int = IntInf.fromInt 4
  val z8 : IntInf.int = IntInf.fromInt 8

  val r0 : Rational.t = Rational.zero
  val r1 : Rational.t = Rational.one

  val maxAnTerms : int = 2000000
  val maxSymPower : int = 64
  val maxTaylorOrder : int = 32

  (* ---- General arithmetic and precision helpers ---- *)

  fun checkPrec (oper : string, prec : int) : unit =
    if prec <= 0 then
      MathError.raiseError (MathError.Precision, oper, "precision must be positive")
    else if prec > BigFloat.maxPrecBits then
      MathError.raiseError (MathError.Budget, oper, "precision exceeds BigFloat.maxPrecBits")
    else ()

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = z0 then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = z0 orelse b = z0 then z0
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      if e < 0 then
        MathError.raiseError (MathError.Domain, "LFunExt.powInf", "negative exponent")
      else go (b, e, z1)
    end

  fun factInf (n : int) : IntInf.int =
    let
      fun go (i, acc) = if i > n then acc else go (i + 1, IntInf.* (acc, IntInf.fromInt i))
    in
      go (2, z1)
    end

  fun isqrtInf (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, z0) then z0
    else
      let
        fun newton x =
          let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), z2) in
            if IntInf.>= (y, x) then x else newton y
          end
      in
        newton n
      end

  fun exactNthRoot (n : IntInf.int, d : int) : IntInf.int option =
    if d <= 0 orelse IntInf.< (n, z0) then NONE
    else if d = 1 then SOME n
    else if n = z0 orelse n = z1 then SOME n
    else
      let
        fun findHi hi =
          if IntInf.>= (powInf (hi, d), n) then hi
          else findHi (IntInf.* (hi, z2))
        val hi0 = findHi z2
        fun bsearch (lo, hi) =
          if IntInf.> (lo, hi) then NONE
          else
            let
              val mid = IntInf.quot (IntInf.+ (lo, hi), z2)
              val p = powInf (mid, d)
            in
              case IntInf.compare (p, n) of
                EQUAL => SOME mid
              | LESS => bsearch (IntInf.+ (mid, z1), hi)
              | GREATER => bsearch (lo, IntInf.- (mid, z1))
            end
      in
        bsearch (z1, hi0)
      end

  fun valuationInf (n : IntInf.int, p : IntInf.int) : int =
    if n = z0 then 0
    else
      let
        fun go (x, v) =
          if IntInf.rem (x, p) = z0 then go (IntInf.quot (x, p), v + 1)
          else v
      in
        go (IntInf.abs n, 0)
      end

  fun logFloorInf (n : IntInf.int, p : IntInf.int) : int =
    let
      fun go (cur, e) =
        if IntInf.> (cur, n) then e
        else go (IntInf.* (cur, p), e + 1)
    in
      go (p, 0)
    end

  fun roundCBToInt (z : ComplexBall.t) : int option =
    if not (ComplexBall.isFinite z) then NONE
    else if not (RealBall.containsZero (ComplexBall.im z)) then NONE
    else
      case RealBall.roundInt (ComplexBall.re z) of
        SOME n =>
          if RealBall.contains (ComplexBall.re z, RealBall.fromIntInf n) then
            SOME (IntInf.toInt n)
          else NONE
      | NONE => NONE

  fun conductorAsIntInf (oper : string, spec : LSeries.spec) : IntInf.int =
    case RealBall.roundInt (#conductor spec) of
      SOME n =>
        if IntInf.>= (n, z1) andalso RealBall.contains (#conductor spec, RealBall.fromIntInf n) then n
        else MathError.raiseError (MathError.Domain, oper, "conductor must be a positive integer")
    | NONE => MathError.raiseError (MathError.Domain, oper, "conductor must be a positive integer")

  fun cbNear (prec : int, tolExp : int, a : ComplexBall.t, b : ComplexBall.t) : bool =
    let
      val diff = ComplexBall.abs prec (ComplexBall.sub prec (a, b))
      val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt tolExp)
    in
      ComplexBall.isFinite a andalso ComplexBall.isFinite b andalso
      RealBall.provablyLe (diff, tol)
    end

  fun sortByCmp (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (x, y) = GREATER then y :: merge (x :: xs', ys')
            else x :: merge (xs', y :: ys')
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val (l, r) = split (ys, [], []) in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  (* ---- Polynomial and local power-series helpers ---- *)

  fun mulRatPolyTrunc (a : Rational.t vector, b : Rational.t vector, maxDeg : int) : Rational.t vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val outLen = Int.min (maxDeg + 1, la + lb - 1)
    in
      if la = 0 orelse lb = 0 orelse outLen <= 0 then Vector.fromList []
      else
        let
          val arr = Array.array (outLen, r0)
          fun loopI i =
            if i >= la orelse i > maxDeg then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun loopJ j =
                  if j >= lb orelse i + j > maxDeg then ()
                  else
                    (Array.update (arr, i + j, Rational.+ (Array.sub (arr, i + j),
                                                           Rational.* (ai, Vector.sub (b, j))));
                     loopJ (j + 1))
              in
                if not (Rational.isZero ai) then loopJ 0 else ();
                loopI (i + 1)
              end
          val () = loopI 0
        in
          Array.vector arr
        end
    end

  (* Invert P(T) = 1 + c_1 T + ... + c_d T^d modulo T^(maxE + 1) over Q *)
  fun invUnitRatPolyTrunc (coeffs : Rational.t vector, maxE : int) : Rational.t vector =
    let
      val d = Vector.length coeffs - 1
      val arr = Array.array (maxE + 1, r0)
      val () = Array.update (arr, 0, r1)
      fun fill e =
        if e > maxE then ()
        else
          let
            val lim = Int.min (e, d)
            fun sumK (k, acc) =
              if k > lim then acc
              else sumK (k + 1, Rational.- (acc, Rational.* (Vector.sub (coeffs, k), Array.sub (arr, e - k))))
          in
            Array.update (arr, e, sumK (1, r0));
            fill (e + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  (* Invert P(T) = 1 + c_1 T + ... + c_d T^d modulo T^(maxE + 1) over ComplexBall.t *)
  fun invUnitComplexPolyTrunc (wp : int, coeffs : ComplexBall.t vector, maxE : int) : ComplexBall.t vector =
    let
      val d = Vector.length coeffs - 1
      val arr = Array.array (maxE + 1, ComplexBall.zero)
      val () = Array.update (arr, 0, ComplexBall.one)
      fun fill e =
        if e > maxE then ()
        else
          let
            val lim = Int.min (e, d)
            fun sumK (k, acc) =
              if k > lim then acc
              else sumK (k + 1, ComplexBall.sub wp (acc,
                     ComplexBall.mul wp (Vector.sub (coeffs, k), Array.sub (arr, e - k))))
          in
            Array.update (arr, e, sumK (1, ComplexBall.zero));
            fill (e + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun mulComplexPolyTrunc (wp : int, a : ComplexBall.t vector, b : ComplexBall.t vector, maxDeg : int)
      : ComplexBall.t vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val outLen = Int.min (maxDeg + 1, la + lb - 1)
    in
      if la = 0 orelse lb = 0 orelse outLen <= 0 then Vector.fromList []
      else
        let
          val arr = Array.array (outLen, ComplexBall.zero)
          fun loopI i =
            if i >= la orelse i > maxDeg then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun loopJ j =
                  if j >= lb orelse i + j > maxDeg then ()
                  else
                    (Array.update (arr, i + j, ComplexBall.add wp (Array.sub (arr, i + j),
                                                 ComplexBall.mul wp (ai, Vector.sub (b, j))));
                     loopJ (j + 1))
              in
                if not (ComplexBall.isZero ai) then loopJ 0 else ();
                loopI (i + 1)
              end
          val () = loopI 0
        in
          Array.vector arr
        end
    end

  (* Multiplicative Dirichlet sieve from local rational prime-power series *)
  fun sieveFromLocalRat (wp : int, nMax : int,
                         localSeriesFn : IntInf.int * int -> Rational.t vector) : ComplexBall.t vector =
    if nMax <= 0 then Vector.fromList []
    else
      let
        val arr = Array.array (nMax + 1, r0)
        val () = Array.update (arr, 1, r1)
        val nMaxInf = IntInf.fromInt nMax
        val primes = Prime.primesInRange (z2, nMaxInf)
        fun doPrime (p : IntInf.int) =
          let
            val pInt = IntInf.toInt p
            val maxE = logFloorInf (nMaxInf, p)
            val loc = localSeriesFn (p, maxE)
            fun collect (e, pe, acc) =
              if e > maxE orelse IntInf.> (pe, nMaxInf) then List.rev acc
              else
                let val c = Vector.sub (loc, e) in
                  if Rational.isZero c then collect (e + 1, IntInf.* (pe, p), acc)
                  else collect (e + 1, IntInf.* (pe, p), (IntInf.toInt pe, c) :: acc)
                end
            val pPows = collect (1, p, [])
          in
            List.app (fn (peInt, ape) =>
              let
                val maxM = nMax div peInt
                fun loopM m =
                  if m < 2 then ()
                  else
                    (if m mod pInt <> 0 andalso not (Rational.isZero (Array.sub (arr, m))) then
                       Array.update (arr, m * peInt, Rational.* (Array.sub (arr, m), ape))
                     else ();
                     loopM (m - 1))
              in
                loopM maxM;
                if peInt <= nMax then Array.update (arr, peInt, ape) else ()
              end) pPows
          end
        val () = Vector.app doPrime primes
      in
        Vector.tabulate (nMax, fn i => ComplexBall.fromRational wp (Array.sub (arr, i + 1)))
      end

  (* Multiplicative Dirichlet sieve from local complex prime-power series *)
  fun sieveFromLocalComplex (wp : int, nMax : int,
                             localSeriesFn : IntInf.int * int -> ComplexBall.t vector) : ComplexBall.t vector =
    if nMax <= 0 then Vector.fromList []
    else
      let
        val arr = Array.array (nMax + 1, ComplexBall.zero)
        val () = Array.update (arr, 1, ComplexBall.one)
        val nMaxInf = IntInf.fromInt nMax
        val primes = Prime.primesInRange (z2, nMaxInf)
        fun doPrime (p : IntInf.int) =
          let
            val pInt = IntInf.toInt p
            val maxE = logFloorInf (nMaxInf, p)
            val loc = localSeriesFn (p, maxE)
            fun collect (e, pe, acc) =
              if e > maxE orelse IntInf.> (pe, nMaxInf) then List.rev acc
              else
                let val c = Vector.sub (loc, e) in
                  if ComplexBall.isZero c then collect (e + 1, IntInf.* (pe, p), acc)
                  else collect (e + 1, IntInf.* (pe, p), (IntInf.toInt pe, c) :: acc)
                end
            val pPows = collect (1, p, [])
          in
            List.app (fn (peInt, ape) =>
              let
                val maxM = nMax div peInt
                fun loopM m =
                  if m < 2 then ()
                  else
                    (if m mod pInt <> 0 andalso not (ComplexBall.isZero (Array.sub (arr, m))) then
                       Array.update (arr, m * peInt, ComplexBall.mul wp (Array.sub (arr, m), ape))
                     else ();
                     loopM (m - 1))
              in
                loopM maxM;
                if peInt <= nMax then Array.update (arr, peInt, ape) else ()
              end) pPows
          end
        val () = Vector.app doPrime primes
      in
        Vector.tabulate (nMax, fn i => Array.sub (arr, i + 1))
      end

  (* ---- Power-sum Newton conversions over ComplexBall ---- *)

  (* Given local series S(T) = 1 + a_1 T + ... + a_E T^E, compute power sums s_1, ..., s_E
     where T * S'(T) / S(T) = sum_{k>=1} s_k T^k. *)
  fun seriesToPowerSums (wp : int, sVec : ComplexBall.t vector) : ComplexBall.t vector =
    let
      val maxE = Vector.length sVec - 1
    in
      if maxE <= 0 then Vector.fromList []
      else
        let
          val ps = Array.array (maxE + 1, ComplexBall.zero)
          fun fill k =
            if k > maxE then ()
            else
              let
                fun sumJ (j, acc) =
                  if j >= k then acc
                  else sumJ (j + 1, ComplexBall.add wp (acc,
                         ComplexBall.mul wp (Array.sub (ps, j), Vector.sub (sVec, k - j))))
                val lhs = ComplexBall.scale wp (RealBall.fromInt k, Vector.sub (sVec, k))
              in
                Array.update (ps, k, ComplexBall.sub wp (lhs, sumJ (1, ComplexBall.zero)));
                fill (k + 1)
              end
          val () = fill 1
        in
          Vector.tabulate (maxE, fn i => Array.sub (ps, i + 1))
        end
    end

  (* Given power sums [s_1, ..., s_E], recover local series S(T) = exp(sum s_k T^k / k) mod T^(E+1). *)
  fun powerSumsToSeries (wp : int, ps : ComplexBall.t vector) : ComplexBall.t vector =
    let
      val maxE = Vector.length ps
      val sArr = Array.array (maxE + 1, ComplexBall.zero)
      val () = Array.update (sArr, 0, ComplexBall.one)
      fun fill k =
        if k > maxE then ()
        else
          let
            fun sumJ (j, acc) =
              if j > k then acc
              else sumJ (j + 1, ComplexBall.add wp (acc,
                     ComplexBall.mul wp (Vector.sub (ps, j - 1), Array.sub (sArr, k - j))))
            val tot = sumJ (1, ComplexBall.zero)
          in
            Array.update (sArr, k, ComplexBall.divide wp (tot, ComplexBall.fromInt k));
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector sArr
    end

  (* Given Euler polynomial P(T) = 1 + c_1 T + ... + c_d T^d, compute power sums [s_1, ..., s_M]
     via Newton's recurrence: s_j + sum_{i=1}^{min(j-1,d)} c_i s_{j-i} + (j c_j if j<=d else 0) = 0. *)
  fun eulerPolyToPowerSums (wp : int, poly : ComplexBall.t vector, maxM : int) : ComplexBall.t vector =
    let
      val d = Vector.length poly - 1
      val ps = Array.array (maxM + 1, ComplexBall.zero)
      fun fill j =
        if j > maxM then ()
        else
          let
            val lim = Int.min (j - 1, d)
            fun sumI (i, acc) =
              if i > lim then acc
              else sumI (i + 1, ComplexBall.add wp (acc,
                     ComplexBall.mul wp (Vector.sub (poly, i), Array.sub (ps, j - i))))
            val base =
              if j <= d then ComplexBall.scale wp (RealBall.fromInt j, Vector.sub (poly, j))
              else ComplexBall.zero
            val s = ComplexBall.neg (ComplexBall.add wp (base, sumI (1, ComplexBall.zero)))
          in
            Array.update (ps, j, s);
            fill (j + 1)
          end
      val () = fill 1
    in
      Vector.tabulate (maxM, fn i => Array.sub (ps, i + 1))
    end

  (* ---- Exact Hodge-Deligne Gamma-Factor Algebra ---- *)

  datatype hodge_piece =
      HPair of int * int     (* (p, q) with p < q, contributes Gamma_C(s - p) = [-p, 1 - p]. *)
    | HMid of int * int      (* (r, eps) with eps in {~1, 1}, contributes Gamma_R(s - r + delta), (-1)^(r+delta) = eps. *)

  fun sortInts (xs : int list) : int list = sortByCmp Int.compare xs

  fun decodeGammaShifts (oper : string, weight : int, gammas : ComplexBall.t list) : hodge_piece list =
    let
      val w = weight - 1
      val intShifts =
        List.map (fn g =>
          case roundCBToInt g of
            SOME v => v
          | NONE => MathError.raiseError (MathError.Unsupported, oper,
                      "non-integer gammaShift not supported by motivic Hodge algebra")) gammas
      val sorted = sortInts intShifts
      val arr = Array.fromList (List.map SOME sorted)
      val n = Array.length arr
      fun findValDown (startIdx, target) =
        let
          fun go j =
            if j < 0 then NONE
            else
              case Array.sub (arr, j) of
                SOME v => if v = target then SOME j else go (j - 1)
              | NONE => go (j - 1)
        in
          go startIdx
        end
      (* Scan from largest shift downwards:
         Every HPair(p, q) with p < w/2 has upper shift a = 1 - p:
         - when w = 2r is even: a >= 2 - r, strictly above middle shifts {-r, 1 - r};
         - when w is odd: every shift comes from an HPair(p, q) and pairs (a - 1, a). *)
      fun collect (i, acc) =
        if i < 0 then acc
        else
          case Array.sub (arr, i) of
            NONE => collect (i - 1, acc)
          | SOME a =>
              if w mod 2 = 0 andalso (a = ~(w div 2) orelse a = 1 - (w div 2)) then
                let
                  val rMid = w div 2
                  val delta = a + rMid
                  val eps = if (rMid + delta) mod 2 = 0 then 1 else ~1
                in
                  Array.update (arr, i, NONE);
                  collect (i - 1, HMid (rMid, eps) :: acc)
                end
              else
                case findValDown (i - 1, a - 1) of
                  SOME j =>
                    let
                      val p = 1 - a
                      val q = w - p
                    in
                      Array.update (arr, i, NONE);
                      Array.update (arr, j, NONE);
                      collect (i - 1, HPair (p, q) :: acc)
                    end
                | NONE =>
                    MathError.raiseError (MathError.Unsupported, oper,
                      "unpaired gammaShift in Hodge decomposition")
    in
      collect (n - 1, [])
    end

  fun encodeHodgePieces (pieces : hodge_piece list) : ComplexBall.t list =
    let
      val shifts = List.concat (List.map (fn pc =>
        case pc of
          HPair (p, _) => [~p, 1 - p]
        | HMid (r, eps) =>
            let
              val rParity = if r mod 2 = 0 then 1 else ~1
              val delta = if rParity = eps then 0 else 1
            in
              [~r + delta]
            end) pieces)
    in
      List.map ComplexBall.fromInt (sortInts shifts)
    end

  fun tensorHodgePiece (a : hodge_piece, b : hodge_piece) : hodge_piece list =
    case (a, b) of
      (HMid (r1, e1), HMid (r2, e2)) => [HMid (r1 + r2, e1 * e2)]
    | (HMid (r, _), HPair (p, q)) => [HPair (p + r, q + r)]
    | (HPair (p, q), HMid (r, _)) => [HPair (p + r, q + r)]
    | (HPair (p1, q1), HPair (p2, q2)) =>
        let
          val first = HPair (p1 + p2, q1 + q2)
          val u = p1 + q2
          val v = q1 + p2
        in
          if u = v then [first, HMid (u, 1), HMid (u, ~1)]
          else if u < v then [first, HPair (u, v)]
          else [first, HPair (v, u)]
        end

  fun tensorHodge (hs1 : hodge_piece list, hs2 : hodge_piece list) : hodge_piece list =
    List.concat (List.map (fn a => List.concat (List.map (fn b => tensorHodgePiece (a, b)) hs2)) hs1)

  fun symHodgePiece (pc : hodge_piece, m : int) : hodge_piece list =
    if m = 0 then [HMid (0, 1)]
    else if m = 1 then [pc]
    else
      case pc of
        HMid (r, eps) => [HMid (m * r, if m mod 2 = 0 then 1 else eps)]
      | HPair (p, q) =>
          let
            val half = m div 2
            val pairs = List.tabulate (half, fn a =>
              HPair ((m - a) * p + a * q, a * p + (m - a) * q))
          in
            if m mod 2 = 0 then HMid (half * (p + q), 1) :: pairs
            else HPair ((half + 1) * p + half * q, half * p + (half + 1) * q) :: pairs
          end

  fun symHodge (hs : hodge_piece list, m : int) : hodge_piece list =
    if m = 0 then [HMid (0, 1)]
    else
      case hs of
        [] => []
      | [pc] => symHodgePiece (pc, m)
      | pc :: rest =>
          List.concat (List.tabulate (m + 1, fn j =>
            tensorHodge (symHodgePiece (pc, j), symHodge (rest, m - j))))

  fun extHodgePiece (pc : hodge_piece, m : int) : hodge_piece list =
    if m = 0 then [HMid (0, 1)]
    else if m = 1 then [pc]
    else
      case pc of
        HMid _ => []
      | HPair (p, q) => if m = 2 then [HMid (p + q, ~1)] else []

  fun extHodge (hs : hodge_piece list, m : int) : hodge_piece list =
    if m = 0 then [HMid (0, 1)]
    else
      case hs of
        [] => []
      | [pc] => extHodgePiece (pc, m)
      | pc :: rest =>
          List.concat (List.tabulate (Int.min (m, 2) + 1, fn j =>
            tensorHodge (extHodgePiece (pc, j), extHodge (rest, m - j))))

  (* ---- 1. fromArtinRep ---- *)

  fun fromArtinRep (r : ArtinRep.t) : LFun.t =
    let
      val cond = ArtinRep.conductor r
      val deg = ArtinRep.degree r
      val {dimPlus, dimMinus} = ArtinRep.complexConjEigenvalues r
      val gShifts =
        List.tabulate (dimPlus, fn _ => ComplexBall.zero) @
        List.tabulate (dimMinus, fn _ => ComplexBall.one)
      val triv = ArtinRep.trivial (ArtinRep.context r)
      val trivMult =
        case roundCBToInt (ArtinRep.innerProduct 64 (r, triv)) of
          SOME m => m
        | NONE => 0
      val poles =
        if trivMult <= 0 then []
        else if deg = 1 andalso trivMult = 1 then
          [{pole = ComplexBall.one, principalPart = [ComplexBall.one]}]
        else
          [{pole = ComplexBall.one, principalPart = []}]
      val isSD = ArtinRep.isSelfDual r
      val rootPrec = if deg = 1 andalso not isSD then 96 else 64
      val wRaw = ArtinRep.rootNumber rootPrec r
      val w =
        if isSD then
          let
            val nearPos = ComplexBall.overlaps (wRaw, ComplexBall.one)
            val nearNeg = ComplexBall.overlaps (wRaw, ComplexBall.fromInt ~1)
          in
            if nearPos andalso not nearNeg then ComplexBall.one
            else if nearNeg andalso not nearPos then ComplexBall.fromInt ~1
            else wRaw
          end
        else wRaw
      val anFn =
        if isSD then
          fn wp => fn nMax =>
            Vector.map (fn c =>
              if RealBall.containsZero (ComplexBall.im c) then
                ComplexBall.fromRealBall (ComplexBall.re c)
              else c) (ArtinRep.dirichletCoeffs wp (r, nMax))
        else
          fn wp => fn nMax => ArtinRep.dirichletCoeffs wp (r, nMax)
      val spec : LSeries.spec = {
        an = anFn,
        dualAn = NONE,
        gammaShifts = gShifts,
        weight = 1,
        conductor = RealBall.fromIntInf cond,
        rootNumber = SOME w,
        poles = poles
      }
    in
      LFun.create spec
    end

  (* ---- 2. fromEllFun (exact rational L-poly + Sturm RH certification) ---- *)

  (* Exact Sturm sign-variation count of squarefree polynomial s in Q[x] at rational x0. *)
  fun sturmSequence (p : RatPoly.t) : RatPoly.t list =
    let
      val g = RatPoly.gcd (p, RatPoly.deriv p)
      val (sqf, _) = if RatPoly.degree g > 0 then RatPoly.divRem (p, g) else (p, RatPoly.zero)
      val f0 = RatPoly.makeMonic sqf
      val f1 = RatPoly.deriv f0
      fun build (a, b, acc) =
        if RatPoly.isZero b then List.rev acc
        else
          let
            val (_, rem) = RatPoly.divRem (a, b)
            val next = RatPoly.neg rem
          in
            build (b, next, b :: acc)
          end
    in
      if RatPoly.degree f0 <= 0 then [f0]
      else build (f0, f1, [f0])
    end

  fun signVariationsAt (seq : RatPoly.t list, x : Rational.t) : int =
    let
      val signs = List.mapPartial (fn p =>
        let val v = RatPoly.eval (p, x) in
          case Rational.compare (v, r0) of
            EQUAL => NONE
          | GREATER => SOME 1
          | LESS => SOME ~1
        end) seq
      fun count ([], acc) = acc
        | count ([_], acc) = acc
        | count (s1 :: (rest as s2 :: _), acc) =
            count (rest, if s1 <> s2 then acc + 1 else acc)
    in
      count (signs, 0)
    end

  (* Certify that all roots of palindromic Q(U) with Q(1) <> 0, Q(-1) <> 0 lie on |U| = 1.
     Write U^(-m) Q(U) = R(U + U^(-1)) where deg Q = 2m; all roots lie on |U|=1 iff
     all roots of R(x) are real and lie in (-2, 2). *)
  fun certifyUnitCirclePalindromic (qPoly : RatPoly.t) : bool =
    let
      val degQ = RatPoly.degree qPoly
    in
      if degQ <= 0 then true
      else if degQ mod 2 <> 0 then false
      else
        let
          val m = degQ div 2
          (* Chebyshev-like polynomials C_k(x) with C_k(U + U^(-1)) = U^k + U^(-k):
             C_0 = 2, C_1 = x, C_{k+1} = x * C_k - C_{k-1}. *)
          val cArr = Array.array (m + 1, RatPoly.zero)
          val () = Array.update (cArr, 0, RatPoly.const (Rational.fromInt 2))
          val () = if m >= 1 then Array.update (cArr, 1, RatPoly.x) else ()
          fun fillC k =
            if k > m then ()
            else
              (Array.update (cArr, k,
                 RatPoly.sub (RatPoly.mul (RatPoly.x, Array.sub (cArr, k - 1)), Array.sub (cArr, k - 2)));
               fillC (k + 1))
          val () = fillC 2
          fun buildR (k, acc) =
            if k > m then acc
            else
              let val coef = RatPoly.coeff (qPoly, m - k) in
                buildR (k + 1, RatPoly.add (acc, RatPoly.scale (coef, Array.sub (cArr, k))))
              end
          val rPoly = buildR (1, RatPoly.const (RatPoly.coeff (qPoly, m)))
          val g = RatPoly.gcd (rPoly, RatPoly.deriv rPoly)
          val (sqf, _) = if RatPoly.degree g > 0 then RatPoly.divRem (rPoly, g) else (rPoly, RatPoly.zero)
          val degSqf = RatPoly.degree sqf
        in
          if degSqf <= 0 then true
          else
            let
              val seq = sturmSequence sqf
              val vNeg2 = signVariationsAt (seq, Rational.fromInt ~2)
              val vPos2 = signVariationsAt (seq, Rational.fromInt 2)
            in
              vNeg2 - vPos2 = degSqf
            end
        end
    end

  fun fromEllFun (e : FiniteField.elt EllFun.curve) : ell_fun_lfun =
    let
      val lf = EllFun.lFunction e
      val intP = #poly lf
      val deg = #degree lf
      val eps = #rootNumber lf
      val aRank = #analyticRank lf
      val feqOk = #functionalEqOk lf
      val ratP = RatPoly.fromIntPoly intP
      val sel = EllFun.twoSelmerRank e
      val rkBound = if feqOk then Int.min (aRank, #rankUpperBound sel) else #rankUpperBound sel

      (* Verify geometric functional equation and weight-2 Riemann Hypothesis |alpha_i| = q *)
      val (feqVerified, rhOk) =
        if not feqOk then (false, false)
        else if deg = 0 then (ratP = RatPoly.one, ratP = RatPoly.one)
        else
          let
            val cD = IntInf.abs (IntPoly.coeff (intP, deg))
          in
            case exactNthRoot (cD, deg) of
              NONE => (false, false)
            | SOME q =>
                if IntInf.< (q, z2) then (false, false)
                else
                  let
                    (* Normalized P(U) = L(E, U / q) = sum c_k q^(-k) U^k *)
                    val pNorm = RatPoly.fromCoeffs (Vector.tabulate (deg + 1, fn k =>
                      Rational.make (IntPoly.coeff (intP, k), powInf (q, k))))
                    (* Check U^deg * P(1/U) = eps * P(U) *)
                    val epsRat = Rational.fromInt eps
                    val feqExact =
                      List.all (fn k =>
                        RatPoly.coeff (pNorm, deg - k) = Rational.* (epsRat, RatPoly.coeff (pNorm, k)))
                        (List.tabulate (deg + 1, fn k => k))
                    (* Divide out (1 - U) and (1 + U) factors so remaining Q(U) is palindromic with Q(+-1) <> 0 *)
                    val facMinus = RatPoly.fromCoeffs (Vector.fromList [r1, Rational.fromInt ~1])
                    val facPlus = RatPoly.fromCoeffs (Vector.fromList [r1, r1])
                    fun stripFactor (poly, fac) =
                      let val (qt, rem) = RatPoly.divRem (poly, fac) in
                        if RatPoly.isZero rem then stripFactor (qt, fac) else poly
                      end
                    val qRem = stripFactor (stripFactor (pNorm, facMinus), facPlus)
                    val isPalin =
                      let val dq = RatPoly.degree qRem in
                        dq = 0 orelse
                        (dq mod 2 = 0 andalso
                         List.all (fn k => RatPoly.coeff (qRem, dq - k) = RatPoly.coeff (qRem, k))
                           (List.tabulate (dq + 1, fn k => k)))
                      end
                    val rhCert = feqExact andalso isPalin andalso certifyUnitCirclePalindromic qRem
                  in
                    (feqExact, rhCert)
                  end
          end
    in
      {
        lPoly = ratP,
        degree = deg,
        rootNumber = eps,
        analyticRank = aRank,
        functionalEqOk = feqVerified,
        riemannHypothesisOk = rhOk,
        rankBound = rkBound
      }
    end

  (* ---- 3. fromHilbertNewform ---- *)

  fun fromHilbertNewform (sp : HilbertMF.t, nf : HilbertMF.newform) : LFun.t =
    let
      val () =
        if #dimension nf <> 1 then
          MathError.raiseError (MathError.Unsupported, "LFunExt.fromHilbertNewform",
            "only rational Hilbert newforms (dimension = 1) are supported")
        else ()
      val wtList = HilbertMF.weight sp
      val kWt =
        case wtList of
          [] => MathError.raiseError (MathError.Domain, "LFunExt.fromHilbertNewform", "empty weight list")
        | k0 :: rest =>
            if List.all (fn w => w = k0) rest then k0
            else MathError.raiseError (MathError.Unsupported, "LFunExt.fromHilbertNewform",
                   "Hilbert newform must have parallel weight")
      val fld = HilbertMF.field sp
      val degF = Nf.degree fld
      val discAbs = IntInf.abs (Nf.fieldDisc fld)
      val lev = HilbertMF.level sp
      val levNorm = Rational.num (Ideal.norm (fld, lev))
      val cond = IntInf.* (IntInf.* (discAbs, discAbs), levNorm)
      val gammaShifts =
        List.tabulate (degF, fn _ => ComplexBall.zero) @
        List.tabulate (degF, fn _ => ComplexBall.one)
      val halfKm2 = (kWt - 2) div 2

      (* Precompute bad prime ideals dividing level and their GL_2 Atkin-Lehner signs on nf.
         For odd [F:Q], HilbertMF.hilbertSpace ramifies the definite quaternion algebra at the
         smallest-norm prime q || level; by Jacquet-Langlands, W_q^{GL_2} = -W_q^{quat} there. *)
      val levFacs = if levNorm = z1 then [] else Ideal.factor (fld, lev)
      val ramPrimeOpt : Ideal.t option =
        if degF mod 2 = 0 then NONE
        else
          let
            val exactOnes = List.filter (fn (_, e) => e = 1) levFacs
          in
            case exactOnes of
              [] => NONE
            | (p0, _) :: rest =>
                let
                  fun pNorm (pr : Nf.prime_ideal) = powInf (#p pr, #f pr)
                  val bestPr = List.foldl (fn ((pr, _), bp) =>
                    if IntInf.< (pNorm pr, pNorm bp) then pr else bp) p0 rest
                in
                  SOME (Ideal.fromPrime (fld, bestPr))
                end
          end
      val badPrimeInfo : (Ideal.t * int * int option) list =
        List.map (fn (pr, e) =>
          let
            val prIdl = Ideal.fromPrime (fld, pr)
            val wMat = HilbertMF.restrictOperator (sp, #basis nf, HilbertMF.atkinLehner (sp, prIdl))
            val w00 = RatMat.sub (wMat, 0, 0)
            val isRam = case ramPrimeOpt of SOME rIdl => rIdl = prIdl | NONE => false
            val wSignOpt =
              if w00 = r1 then SOME (if isRam then ~1 else 1)
              else if w00 = Rational.fromInt ~1 then SOME (if isRam then 1 else ~1)
              else NONE
          in
            (prIdl, e, wSignOpt)
          end) levFacs

      val rootNumOpt : ComplexBall.t option =
        let
          val archSign = if (degF * kWt div 2) mod 2 = 0 then 1 else ~1
          fun prodW ([], acc) = SOME acc
            | prodW ((_, _, SOME w) :: rest, acc) = prodW (rest, acc * w)
            | prodW ((_, _, NONE) :: _, _) = NONE
        in
          case prodW (badPrimeInfo, archSign) of
            SOME s => SOME (ComplexBall.fromInt s)
          | NONE => NONE
        end

      fun findBadInfo (prIdl : Ideal.t) : (int * int option) option =
        case List.find (fn (idl, _, _) => idl = prIdl) badPrimeInfo of
          SOME (_, e, wOpt) => SOME (e, wOpt)
        | NONE => NONE

      fun eulerPolyForPrime (p : IntInf.int, maxE : int, nMaxInf : IntInf.int) : Rational.t vector =
        let
          val prs = Ideal.primeDec (fld, p, NONE)
          fun factorForPr (pr : Nf.prime_ideal) : Rational.t vector =
            let
              val fDeg = #f pr
              val qNorm = powInf (p, fDeg)
            in
              if fDeg > maxE orelse IntInf.> (qNorm, nMaxInf) then
                Vector.fromList [r1]
              else
                let
                  val prIdl = Ideal.fromPrime (fld, pr)
                in
                  case findBadInfo prIdl of
                    NONE =>
                      let
                        val ap =
                          case #eigenvalue nf prIdl of
                            SOME v => v
                          | NONE => MathError.raiseError (MathError.Domain, "LFunExt.fromHilbertNewform",
                                      "missing rational Hecke eigenvalue at good prime")
                        val qPow = Rational.fromIntInf (powInf (qNorm, kWt - 1))
                        val len = Int.min (maxE + 1, 2 * fDeg + 1)
                      in
                        Vector.tabulate (len, fn i =>
                          if i = 0 then r1
                          else if i = fDeg then Rational.~ ap
                          else if i = 2 * fDeg then qPow
                          else r0)
                      end
                  | SOME (1, SOME wSign) =>
                      let
                        val aq = Rational.fromIntInf (IntInf.* (IntInf.fromInt (~wSign), powInf (qNorm, halfKm2)))
                      in
                        Vector.tabulate (fDeg + 1, fn i =>
                          if i = 0 then r1
                          else if i = fDeg then Rational.~ aq
                          else r0)
                      end
                  | SOME _ => Vector.fromList [r1]
                end
            end
        in
          List.foldl (fn (pr, acc) => mulRatPolyTrunc (acc, factorForPr pr, maxE))
            (Vector.fromList [r1]) prs
        end

      fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
        let val nMaxInf = IntInf.fromInt nMax in
          sieveFromLocalRat (wp, nMax, fn (p, maxE) =>
            invUnitRatPolyTrunc (eulerPolyForPrime (p, maxE, nMaxInf), maxE))
        end

      val spec : LSeries.spec = {
        an = anFn,
        dualAn = NONE,
        gammaShifts = gammaShifts,
        weight = kWt,
        conductor = RealBall.fromIntInf cond,
        rootNumber = rootNumOpt,
        poles = []
      }
    in
      LFun.create spec
    end

  (* ---- 4. fromBianchiNewform ---- *)

  fun fromBianchiNewform (sp : BianchiMF.t, nf : BianchiMF.newform) : LFun.t =
    let
      val () =
        if #dimension nf <> 1 then
          MathError.raiseError (MathError.Unsupported, "LFunExt.fromBianchiNewform",
            "only rational Bianchi newforms (dimension = 1) are supported")
        else if BianchiMF.weight sp <> 2 then
          MathError.raiseError (MathError.Unsupported, "LFunExt.fromBianchiNewform",
            "only weight-2 Bianchi newforms are supported")
        else ()
      val fld = BianchiMF.field sp
      val discAbs = IntInf.abs (BianchiMF.discriminant sp)
      val lev = BianchiMF.level sp
      val levNorm = Rational.num (Ideal.norm (fld, lev))
      val cond = IntInf.* (IntInf.* (discAbs, discAbs), levNorm)
      val gammaShifts = [ComplexBall.zero, ComplexBall.zero, ComplexBall.one, ComplexBall.one]
      val uBas = #basis nf

      val levFacs = if levNorm = z1 then [] else Ideal.factor (fld, lev)
      val badPrimeInfo : (Ideal.t * int * int option) list =
        List.map (fn (pr, e) =>
          let
            val prIdl = Ideal.fromPrime (fld, pr)
            val wOp = BianchiMF.atkinLehner (sp, prIdl)
            val wSignOpt =
              case RatMat.inverseImage (uBas, RatMat.mul (uBas, wOp)) of
                SOME wMat =>
                  let val w00 = RatMat.sub (wMat, 0, 0) in
                    if w00 = r1 then SOME 1
                    else if w00 = Rational.fromInt ~1 then SOME ~1
                    else NONE
                  end
              | NONE => NONE
          in
            (prIdl, e, wSignOpt)
          end) levFacs

      val rootNumOpt : ComplexBall.t option =
        let
          (* Weight-2 Bianchi global root number: eps = - prod_{q | N} w_q *)
          fun prodW ([], acc) = SOME acc
            | prodW ((_, _, SOME w) :: rest, acc) = prodW (rest, acc * w)
            | prodW ((_, _, NONE) :: _, _) = NONE
        in
          case prodW (badPrimeInfo, ~1) of
            SOME s => SOME (ComplexBall.fromInt s)
          | NONE => NONE
        end

      fun findBadInfo (prIdl : Ideal.t) : (int * int option) option =
        case List.find (fn (idl, _, _) => idl = prIdl) badPrimeInfo of
          SOME (_, e, wOpt) => SOME (e, wOpt)
        | NONE => NONE

      fun eulerPolyForPrime (p : IntInf.int, maxE : int, nMaxInf : IntInf.int) : Rational.t vector =
        let
          val prs = Ideal.primeDec (fld, p, NONE)
          fun factorForPr (pr : Nf.prime_ideal) : Rational.t vector =
            let
              val fDeg = #f pr
              val qNorm = powInf (p, fDeg)
            in
              if fDeg > maxE orelse IntInf.> (qNorm, nMaxInf) then
                Vector.fromList [r1]
              else
                let
                  val prIdl = Ideal.fromPrime (fld, pr)
                in
                  case findBadInfo prIdl of
                    NONE =>
                      let
                        val ap =
                          case #eigenvalue nf prIdl of
                            SOME v => v
                          | NONE => MathError.raiseError (MathError.Domain, "LFunExt.fromBianchiNewform",
                                      "missing rational Hecke eigenvalue at good prime")
                        val qRat = Rational.fromIntInf qNorm
                        val len = Int.min (maxE + 1, 2 * fDeg + 1)
                      in
                        Vector.tabulate (len, fn i =>
                          if i = 0 then r1
                          else if i = fDeg then Rational.~ ap
                          else if i = 2 * fDeg then qRat
                          else r0)
                      end
                  | SOME (1, SOME wSign) =>
                      let val aq = Rational.fromInt (~wSign) in
                        Vector.tabulate (fDeg + 1, fn i =>
                          if i = 0 then r1
                          else if i = fDeg then Rational.~ aq
                          else r0)
                      end
                  | SOME _ => Vector.fromList [r1]
                end
            end
        in
          List.foldl (fn (pr, acc) => mulRatPolyTrunc (acc, factorForPr pr, maxE))
            (Vector.fromList [r1]) prs
        end

      fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
        let val nMaxInf = IntInf.fromInt nMax in
          sieveFromLocalRat (wp, nMax, fn (p, maxE) =>
            invUnitRatPolyTrunc (eulerPolyForPrime (p, maxE, nMaxInf), maxE))
        end

      val spec : LSeries.spec = {
        an = anFn,
        dualAn = NONE,
        gammaShifts = gammaShifts,
        weight = 2,
        conductor = RealBall.fromIntInf cond,
        rootNumber = rootNumOpt,
        poles = []
      }
    in
      LFun.create spec
    end

  (* ---- 5. fromAlgNewform ---- *)

  (* Match missing Euler factors for a degree-2 weight-k L-series via Dokchitser's theta functional equation. *)
  fun matchMissingDeg2Factors (cond : IntInf.int, kWt : int,
                               baseEulerFn : IntInf.int -> Rational.t vector option,
                               missingPrimes : (IntInf.int * Rational.t vector list) list)
      : (IntInf.int * Rational.t vector) list * ComplexBall.t option =
    let
      fun allCombos [] = [[]]
        | allCombos ((p, polys) :: rest) =
            let val tails = allCombos rest in
              List.concat (List.map (fn pol =>
                List.map (fn tl => (p, pol) :: tl) tails) polys)
            end
      val combos = allCombos missingPrimes
      val wp = 48
      val tauB = RealConst.tau wp
      val scaleN = RealBall.rsqrt wp (RealBall.fromIntInf cond)
      val t1 = RealBall.fromRational wp (Rational.make (IntInf.fromInt 11, IntInf.fromInt 10))
      val t1Inv = RealBall.inv wp t1
      val t2 = RealBall.fromRational wp (Rational.make (IntInf.fromInt 13, IntInf.fromInt 11))
      val t2Inv = RealBall.inv wp t2
      val t1k = RealBall.powInt wp (t1, IntInf.fromInt kWt)
      val t2k = RealBall.powInt wp (t2, IntInf.fromInt kWt)
      val probeSpec : LSeries.spec = {
        an = fn _ => fn n => Vector.tabulate (n, fn _ => ComplexBall.one),
        dualAn = NONE,
        gammaShifts = [ComplexBall.zero, ComplexBall.one],
        weight = kWt,
        conductor = RealBall.fromIntInf cond,
        rootNumber = SOME ComplexBall.one,
        poles = []
      }
      val lim = Int.min (2000, LSeries.thetaCost 28 (probeSpec, t2Inv, 0))
      (* Precompute good-prime base coefficients once *)
      val baseGood : (IntInf.int * Rational.t vector) list =
        let
          val ps = Prime.primesInRange (z2, IntInf.fromInt lim)
          fun collect (i, acc) =
            if i >= Vector.length ps then List.rev acc
            else
              let val p = Vector.sub (ps, i) in
                case baseEulerFn p of
                  SOME poly => collect (i + 1, (p, poly) :: acc)
                | NONE => collect (i + 1, acc)
              end
        in
          collect (0, [])
        end
      fun lookupIn (tbl, p) =
        case List.find (fn (q, _) => q = p) tbl of
          SOME (_, v) => v
        | NONE => Vector.fromList [r1]
      fun evalTheta2 (anVec : ComplexBall.t vector, tB : RealBall.t) : RealBall.t =
        let
          val qStep = RealElem.exp wp (RealBall.neg (RealBall.mul wp (tauB, RealBall.mul wp (tB, scaleN))))
          fun loop (n, qPow, acc) =
            if n > lim then RealBall.mul2Exp (acc, z1)
            else
              let
                val an = ComplexBall.re (Vector.sub (anVec, n - 1))
                val nextQ = RealBall.mul wp (qPow, qStep)
              in
                if RealBall.isZero an then loop (n + 1, nextQ, acc)
                else loop (n + 1, nextQ, RealBall.add wp (acc, RealBall.mul wp (an, qPow)))
              end
        in
          loop (1, qStep, RealBall.zero)
        end
      val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt ~16)
      fun tryCombos [] = ([], NONE)
        | tryCombos (combo :: rest) =
            let
              val fullTbl = combo @ baseGood
              val anVec = sieveFromLocalRat (wp, lim, fn (p, maxE) =>
                invUnitRatPolyTrunc (lookupIn (fullTbl, p), maxE))
              val s1 = evalTheta2 (anVec, t1)
              val s1i = evalTheta2 (anVec, t1Inv)
              val d1 = RealBall.mul wp (t1k, s1)
            in
              if RealBall.containsZero d1 then tryCombos rest
              else
                let
                  val eps1 = RealBall.divide wp (s1i, d1)
                  val diff1 = RealBall.abs (RealBall.sub wp (RealBall.abs eps1, RealBall.one))
                in
                  if RealBall.provablyLe (diff1, tol) then
                    let
                      val s2 = evalTheta2 (anVec, t2)
                      val s2i = evalTheta2 (anVec, t2Inv)
                      val d2 = RealBall.mul wp (t2k, s2)
                    in
                      if RealBall.containsZero d2 then tryCombos rest
                      else
                        let
                          val eps2 = RealBall.divide wp (s2i, d2)
                          val agree = RealBall.abs (RealBall.sub wp (eps1, eps2))
                        in
                          if RealBall.provablyLe (agree, tol) then
                            let
                              val epsFinal =
                                case RealBall.roundInt eps1 of
                                  SOME s => ComplexBall.fromIntInf s
                                | NONE => ComplexBall.fromRealBall eps1
                            in
                              (combo, SOME epsFinal)
                            end
                          else tryCombos rest
                        end
                    end
                  else tryCombos rest
                end
            end
    in
      if List.length combos > 200 orelse IntInf.> (cond, IntInf.fromInt 5000) then
        (List.map (fn (p, ps) => (p, case ps of [] => Vector.fromList [r1] | h :: _ => h)) missingPrimes, NONE)
      else tryCombos combos
    end

  fun fromAlgNewform (sp : AlgMF.t, eig : AlgMF.eigenform, cond : IntInf.int) : LFun.t =
    let
      val () =
        if IntInf.< (cond, z1) then
          MathError.raiseError (MathError.Domain, "LFunExt.fromAlgNewform", "conductor must be >= 1")
        else if #dimension eig <> 1 then
          MathError.raiseError (MathError.Unsupported, "LFunExt.fromAlgNewform",
            "only rational algebraic eigenforms (dimension = 1) are supported")
        else ()
      val reps = AlgMF.genusRepresentatives sp
      val g0 =
        case reps of
          [] => MathError.raiseError (MathError.Domain, "LFunExt.fromAlgNewform", "empty genus")
        | h :: _ => h
      val rank = IntMat.rows g0
      val detG = IntInf.abs (IntMat.det g0)
      val isEvenLattice =
        List.all (fn i => IntInf.rem (IntMat.sub (g0, i, i), z2) = z0) (List.tabulate (rank, fn i => i))

      fun tryEigAt (p : IntInf.int) : Rational.t option =
        if IntInf.rem (detG, p) = z0 orelse (p = z2 andalso not isEvenLattice) then NONE
        else (#eigenvalue eig p handle MathError.Error _ => NONE)
    in
      if rank = 2 then
        (* Weight-1 degree-2 orthogonal binary modular form (theta difference / dihedral weight-1 form) *)
        let
          val dChar = QuadField.disc (Rational.fromIntInf (IntInf.~ detG))
          fun baseGoodEuler (p : IntInf.int) : Rational.t vector option =
            if IntInf.rem (cond, p) = z0 then NONE
            else
              case tryEigAt p of
                NONE => NONE
              | SOME ap =>
                  let val chiP = Rational.fromInt (ArithFn.kronecker (dChar, p)) in
                    SOME (Vector.fromList [r1, Rational.~ ap, chiP])
                  end
          val badPrimesList =
            let
              val raw = List.map #1 (#factors (FactorInt.factorInt (lcmInf (cond, IntInf.* (z2, detG)))))
            in
              List.filter (fn p => not (Option.isSome (baseGoodEuler p))) raw
            end
          val missingCands = List.map (fn p =>
            let val vC = valuationInf (cond, p) in
              if vC = 0 then
                let val chiP = Rational.fromInt (ArithFn.kronecker (dChar, p)) in
                  (p, List.map (fn a => Vector.fromList [r1, Rational.fromInt (~a), chiP]) [~2, ~1, 0, 1, 2])
                end
              else if vC = 1 then
                (p, [Vector.fromList [r1, Rational.fromInt ~1],
                     Vector.fromList [r1, r1],
                     Vector.fromList [r1]])
              else (p, [Vector.fromList [r1]])
            end) badPrimesList
          val (repaired, rootOpt) = matchMissingDeg2Factors (cond, 1, baseGoodEuler, missingCands)
          fun eulerAt (p : IntInf.int) : Rational.t vector =
            case List.find (fn (q, _) => q = p) repaired of
              SOME (_, poly) => poly
            | NONE =>
                (case baseGoodEuler p of
                   SOME poly => poly
                 | NONE => Vector.fromList [r1])
          fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
            sieveFromLocalRat (wp, nMax, fn (p, maxE) => invUnitRatPolyTrunc (eulerAt p, maxE))
        in
          LFun.create {
            an = anFn,
            dualAn = NONE,
            gammaShifts = [ComplexBall.zero, ComplexBall.one],
            weight = 1,
            conductor = RealBall.fromIntInf cond,
            rootNumber = rootOpt,
            poles = []
          }
        end
      else if rank = 3 then
        (* Weight-2 degree-2 Gross / Jacquet-Langlands SO(3) <-> PGL_2 eigenform *)
        let
          fun baseGoodEuler (p : IntInf.int) : Rational.t vector option =
            if IntInf.rem (cond, p) = z0 then NONE
            else
              case tryEigAt p of
                NONE => NONE
              | SOME ap => SOME (Vector.fromList [r1, Rational.~ ap, Rational.fromIntInf p])
          val badPrimesList =
            let
              val raw = List.map #1 (#factors (FactorInt.factorInt (lcmInf (cond, IntInf.* (z2, detG)))))
            in
              List.filter (fn p => not (Option.isSome (baseGoodEuler p))) raw
            end
          val missingCands = List.map (fn p =>
            let val vC = valuationInf (cond, p) in
              if vC = 0 then
                let
                  val bound = IntInf.toInt (isqrtInf (IntInf.* (z4, p)))
                  val pR = Rational.fromIntInf p
                  val cands = List.tabulate (2 * bound + 1, fn i =>
                    let val a = i - bound in Vector.fromList [r1, Rational.fromInt (~a), pR] end)
                in
                  (p, cands)
                end
              else if vC = 1 then
                (p, [Vector.fromList [r1, Rational.fromInt ~1],
                     Vector.fromList [r1, r1]])
              else (p, [Vector.fromList [r1]])
            end) badPrimesList
          val (repaired, rootOpt) = matchMissingDeg2Factors (cond, 2, baseGoodEuler, missingCands)
          fun eulerAt (p : IntInf.int) : Rational.t vector =
            case List.find (fn (q, _) => q = p) repaired of
              SOME (_, poly) => poly
            | NONE =>
                (case baseGoodEuler p of
                   SOME poly => poly
                 | NONE => Vector.fromList [r1])
          fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
            sieveFromLocalRat (wp, nMax, fn (p, maxE) => invUnitRatPolyTrunc (eulerAt p, maxE))
        in
          LFun.create {
            an = anFn,
            dualAn = NONE,
            gammaShifts = [ComplexBall.zero, ComplexBall.one],
            weight = 2,
            conductor = RealBall.fromIntInf cond,
            rootNumber = rootOpt,
            poles = []
          }
        end
      else if rank = 4 then
        (* Weight-3 degree-4 SO(4) Rankin-Selberg / spin L-function via T_p and T_{p,2} *)
        let
          val uBas = #basis eig
          fun tryEigK2 (p : IntInf.int) : Rational.t option =
            if IntInf.rem (detG, p) = z0 orelse (p = z2 andalso not isEvenLattice) then NONE
            else
              (let
                 val tk2 = AlgMF.heckeOperatorK (sp, p, 2)
                 (* Column-action restriction: op * B^T = B^T * res <=> res^T * B = B * op^T *)
                 val rhs = RatMat.mul (uBas, RatMat.transpose tk2)
               in
                 case RatMat.inverseImage (uBas, rhs) of
                   SOME resT => SOME (RatMat.sub (resT, 0, 0))
                 | NONE => NONE
               end handle MathError.Error _ => NONE)
          fun eulerAt (p : IntInf.int) : Rational.t vector =
            if IntInf.rem (cond, p) = z0 then Vector.fromList [r1]
            else
              case (tryEigAt p, tryEigK2 p) of
                (SOME l1, SOME l2) =>
                  let
                    val pR = Rational.fromIntInf p
                    val p2 = Rational.* (pR, pR)
                    val p4 = Rational.* (p2, p2)
                    val two = Rational.fromInt 2
                    val e2 = Rational.* (pR, Rational.- (Rational.- (Rational.* (l2, l2), Rational.* (two, l1)),
                                                         Rational.* (two, pR)))
                    val e3 = Rational.* (p2, l1)
                  in
                    Vector.fromList [r1, Rational.~ l1, e2, Rational.~ e3, p4]
                  end
              | (SOME l1, NONE) =>
                  let val p2 = Rational.fromIntInf (IntInf.* (p, p)) in
                    Vector.fromList [r1, Rational.~ l1, p2]
                  end
              | _ => Vector.fromList [r1]
          fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
            sieveFromLocalRat (wp, nMax, fn (p, maxE) => invUnitRatPolyTrunc (eulerAt p, maxE))
        in
          LFun.create {
            an = anFn,
            dualAn = NONE,
            gammaShifts = [ComplexBall.fromInt ~1, ComplexBall.zero, ComplexBall.zero, ComplexBall.one],
            weight = 3,
            conductor = RealBall.fromIntInf cond,
            rootNumber = NONE,
            poles = []
          }
        end
      else
        MathError.raiseError (MathError.Unsupported, "LFunExt.fromAlgNewform",
          "orthogonal algebraic modular form L-functions currently support ranks 2, 3, and 4")
    end

  (* ---- 6. fromModAbVar ---- *)

  (* Build exact degree-2g Euler polynomial det(I - T * A + p * T^2 * I) = sum c_j T^(g-j) (1 + p T^2)^j
     from charPoly(A) = sum c_j x^j. *)
  fun goodAbVarEulerPoly (charP : RatPoly.t, g : int, p : IntInf.int) : Rational.t vector =
    let
      val pR = Rational.fromIntInf p
      val qPoly = RatPoly.fromCoeffs (Vector.fromList [r1, r0, pR]) (* 1 + p * T^2 *)
      fun loop (j, qPow, acc) =
        if j > g then acc
        else
          let
            val cj = RatPoly.coeff (charP, j)
            val term = RatPoly.scale (cj, RatPoly.mul (RatPoly.pow (RatPoly.x, g - j), qPow))
          in
            loop (j + 1, RatPoly.mul (qPow, qPoly), RatPoly.add (acc, term))
          end
      val res = loop (0, RatPoly.one, RatPoly.zero)
    in
      Vector.tabulate (2 * g + 1, fn i => RatPoly.coeff (res, i))
    end

  (* Build exact Steinberg bad-prime Euler polynomial det(I + T * W_p) = sum c_j (-T)^(g-j). *)
  fun badAbVarEulerPoly (wCharP : RatPoly.t, g : int) : Rational.t vector =
    Vector.tabulate (g + 1, fn k =>
      let
        val j = g - k
        val cj = RatPoly.coeff (wCharP, j)
      in
        if k mod 2 = 1 then Rational.~ cj else cj
      end)

  fun fromSimpleModAbVar (a : ModAbVar.t, newLevel : int) : LSeries.spec =
    let
      val g = ModAbVar.dimension a
      val ldat = ModAbVar.lSeriesData a
      val spec0 = #spec ldat
    in
      if g = 1 orelse List.length (#gammaShifts spec0) = 2 * g then
        spec0
      else
        let
          val levInf = IntInf.fromInt newLevel
          val levFacs = #factors (FactorInt.factorInt levInf)
          val badEulerTbl : (IntInf.int * Rational.t vector) list =
            List.map (fn (p, e) =>
              if e = 1 then
                let
                  val wP = ModAbVar.atkinLehner (a, IntInf.toInt p)
                  val wChar = RatMat.charPoly wP
                in
                  (p, badAbVarEulerPoly (wChar, g))
                end
              else (p, Vector.fromList [r1])) levFacs
          val cond = powInf (levInf, g)
          val gShifts =
            List.tabulate (g, fn _ => ComplexBall.zero) @
            List.tabulate (g, fn _ => ComplexBall.one)
          fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
            sieveFromLocalRat (wp, nMax, fn (p, maxE) =>
              let
                val ep =
                  case List.find (fn (q, _) => q = p) badEulerTbl of
                    SOME (_, poly) => poly
                  | NONE =>
                      let
                        val tp = ModAbVar.heckeOperator (a, IntInf.toInt p)
                        val cp = RatMat.charPoly tp
                      in
                        goodAbVarEulerPoly (cp, g, p)
                      end
              in
                invUnitRatPolyTrunc (ep, maxE)
              end)
        in
          {
            an = anFn,
            dualAn = NONE,
            gammaShifts = gShifts,
            weight = 2,
            conductor = RealBall.fromIntInf cond,
            rootNumber = Option.map ComplexBall.fromInt (#rootNumber ldat),
            poles = []
          }
        end
    end

  fun fromModAbVar (a : ModAbVar.t) : LFun.t =
    let
      val d = ModAbVar.dimension a
    in
      if d <= 0 then
        MathError.raiseError (MathError.Domain, "LFunExt.fromModAbVar",
          "zero-dimensional abelian variety has no nontrivial L-function")
      else
        let
          val ldat = ModAbVar.lSeriesData a
          val spec0 = #spec ldat
        in
          if List.length (#gammaShifts spec0) = 2 * d then
            LFun.create spec0
          else
            let
              val facs = ModAbVar.isogenyDecomposition a
              fun powSpec (s, m) =
                if m <= 1 then s else LSeries.mul (s, powSpec (s, m - 1))
              val fullSpec =
                case facs of
                  [] => MathError.raiseError (MathError.Domain, "LFunExt.fromModAbVar",
                          "empty isogeny decomposition")
                | f0 :: rest =>
                    let
                      val s0 = powSpec (fromSimpleModAbVar (#variety f0, #newLevel f0), #multiplicity f0)
                    in
                      List.foldl (fn (f, acc) =>
                        LSeries.mul (acc, powSpec (fromSimpleModAbVar (#variety f, #newLevel f), #multiplicity f)))
                        s0 rest
                    end
            in
              LFun.create fullSpec
            end
        end
    end

  (* ---- Primitive Dirichlet character identification from small good primes ---- *)

  fun identifyDirichletChar (condBound : IntInf.int,
                             evalAtP : IntInf.int -> ComplexBall.t) : (ZnStar.group * ZnStar.dchar) option =
    let
      val primesToCheck =
        let
          val ps = Prime.primesInRange (z2, IntInf.fromInt 37)
          fun go (i, acc) =
            if i >= Vector.length ps then List.rev acc
            else
              let val p = Vector.sub (ps, i) in
                if IntInf.rem (condBound, p) <> z0 then go (i + 1, p :: acc)
                else go (i + 1, acc)
              end
        in
          go (0, [])
        end
      val targets = List.map (fn p => (p, evalAtP p)) primesToCheck
      val isTriv = List.all (fn (_, v) => cbNear (64, ~20, v, ComplexBall.one)) targets
    in
      if isTriv then
        let val g1 = ZnStar.init z1 in SOME (g1, ZnStar.conreyChar (g1, z1)) end
      else
        let
          (* Check moduli dividing lcm(condBound, 8) if small enough *)
          val searchMod =
            let
              val rad = List.foldl (fn ((p, _), acc) => IntInf.* (acc, p)) z1 (#factors (FactorInt.factorInt condBound))
              val m0 = lcmInf (condBound, if IntInf.rem (rad, z2) = z0 then z8 else z1)
            in
              if IntInf.<= (m0, IntInf.fromInt 400) then SOME m0
              else if IntInf.<= (rad, IntInf.fromInt 400) then SOME rad
              else NONE
            end
        in
          case searchMod of
            NONE => NONE
          | SOME m =>
              let
                val g = ZnStar.init m
                val invs = AbelianGroup.invariants (ZnStar.abelianGroup g)
                val ordTotal = AbelianGroup.order (ZnStar.abelianGroup g)
              in
                if IntInf.> (ordTotal, IntInf.fromInt 400) then NONE
                else
                  let
                    fun enumExps [] = [[]]
                      | enumExps (d :: ds) =
                          let
                            val rest = enumExps ds
                            val dInt = IntInf.toInt d
                          in
                            List.concat (List.tabulate (dInt, fn k =>
                              List.map (fn t => IntInf.fromInt k :: t) rest))
                          end
                    fun matches exps =
                      let val ch = ZnStar.charFromVec (g, exps) in
                        List.all (fn (p, tv) =>
                          cbNear (64, ~20, ZnStar.charEval 64 (g, ch, p), tv)) targets
                      end
                  in
                    case List.find matches (enumExps invs) of
                      SOME exps => SOME (ZnStar.charToPrimitive (g, ZnStar.charFromVec (g, exps)))
                    | NONE => NONE
                  end
              end
        end
    end

  (* ---- 7. tensorProduct ---- *)

  fun tensorProduct (l1 : LFun.t, l2 : LFun.t) : LFun.t =
    let
      val s1 = LFun.toSpec l1
      val s2 = LFun.toSpec l2
      val d1 = List.length (#gammaShifts s1)
      val d2 = List.length (#gammaShifts s2)
      val k1 = #weight s1
      val k2 = #weight s2
      val n1 = conductorAsIntInf ("LFunExt.tensorProduct", s1)
      val n2 = conductorAsIntInf ("LFunExt.tensorProduct", s2)
    in
      (* Special exact primitivization for 1D x 1D Dirichlet/shifted-Dirichlet products *)
      if d1 = 1 andalso d2 = 1 andalso gcdInf (n1, n2) <> z1 then
        let
          val kNew = k1 + k2 - 1
          val shiftNum = kNew - 1 (* shift by (kNew - 1)/2 *)
          val lcmN = lcmInf (n1, n2)
          val an1P = (#an s1) 96 40
          val an2P = (#an s2) 96 40
          fun evalCharAt p =
            let
              val pInt = IntInf.toInt p
              val prod = ComplexBall.mul 96 (Vector.sub (an1P, pInt - 1), Vector.sub (an2P, pInt - 1))
              val scale = RealElem.pow 96 (RealBall.fromInt pInt,
                            RealBall.fromRational 96 (Rational.make (IntInf.fromInt (~shiftNum), z2)))
            in
              ComplexBall.scale 96 (scale, prod)
            end
        in
          case identifyDirichletChar (lcmN, evalCharAt) of
            SOME (g0, chi0) =>
              let
                val baseL = LFun.fromDirichlet (g0, chi0)
                val shiftR = Rational.make (IntInf.fromInt shiftNum, z2)
              in
                if Rational.isZero shiftR then baseL else LFun.shift (baseL, shiftR)
              end
          | NONE =>
              MathError.raiseError (MathError.Domain, "LFunExt.tensorProduct",
                "could not primitivize overlapping 1D tensor product")
        end
      else
        let
          val h1 = decodeGammaShifts ("LFunExt.tensorProduct", k1, #gammaShifts s1)
          val h2 = decodeGammaShifts ("LFunExt.tensorProduct", k2, #gammaShifts s2)
          val newGammas = encodeHodgePieces (tensorHodge (h1, h2))
          val kNew = k1 + k2 - 1
          val newCond =
            if gcdInf (n1, n2) = z1 then
              IntInf.* (powInf (n1, d2), powInf (n2, d1))
            else
              (* Combine prime-by-prime: coprime primes exact, shared primes max(d2*v1, d1*v2) *)
              let
                val allP = List.map #1 (#factors (FactorInt.factorInt (lcmInf (n1, n2))))
              in
                List.foldl (fn (p, acc) =>
                  let
                    val v1 = valuationInf (n1, p)
                    val v2 = valuationInf (n2, p)
                    val e =
                      if v1 = 0 then d1 * v2
                      else if v2 = 0 then d2 * v1
                      else Int.max (d2 * v1, d1 * v2)
                  in
                    IntInf.* (acc, powInf (p, e))
                  end) z1 allP
              end

          fun makeTensorAn (f1 : int -> int -> ComplexBall.t vector,
                            f2 : int -> int -> ComplexBall.t vector)
              : int -> int -> ComplexBall.t vector =
            fn wp => fn nMax =>
              if nMax <= 0 then Vector.fromList []
              else
                let
                  val wpWork = Int.min (BigFloat.maxPrecBits, wp + 24)
                  val v1 = f1 wpWork nMax
                  val v2 = f2 wpWork nMax
                  fun localTens (p : IntInf.int, maxE : int) : ComplexBall.t vector =
                    let
                      val pInt = IntInf.toInt p
                      fun extractLocal (v : ComplexBall.t vector) : ComplexBall.t vector =
                        let
                          val arr = Array.array (maxE + 1, ComplexBall.zero)
                          val () = Array.update (arr, 0, ComplexBall.one)
                          fun fill (e, pe) =
                            if e > maxE then ()
                            else
                              (Array.update (arr, e, Vector.sub (v, pe - 1));
                               if e < maxE then fill (e + 1, pe * pInt) else ())
                          val () = fill (1, pInt)
                        in
                          Array.vector arr
                        end
                      val sLoc1 = extractLocal v1
                      val sLoc2 = extractLocal v2
                      val ps1 = seriesToPowerSums (wpWork, sLoc1)
                      val ps2 = seriesToPowerSums (wpWork, sLoc2)
                      val psProd = Vector.tabulate (maxE, fn i =>
                        ComplexBall.mul wpWork (Vector.sub (ps1, i), Vector.sub (ps2, i)))
                    in
                      powerSumsToSeries (wpWork, psProd)
                    end
                in
                  Vector.map (fn c => ComplexBall.add wp (c, ComplexBall.zero))
                    (sieveFromLocalComplex (wpWork, nMax, localTens))
                end

          val dualOpt =
            case (#dualAn s1, #dualAn s2) of
              (NONE, NONE) => NONE
            | (SOME dA1, SOME dA2) => SOME (makeTensorAn (dA1, dA2))
            | (SOME dA1, NONE) =>
                SOME (makeTensorAn (dA1, fn wp => fn n => Vector.map ComplexBall.conj ((#an s2) wp n)))
            | (NONE, SOME dA2) =>
                SOME (makeTensorAn (fn wp => fn n => Vector.map ComplexBall.conj ((#an s1) wp n), dA2))

          val poles =
            if d1 = 1 andalso d2 = 1 andalso n1 = z1 andalso n2 = z1 then
              [{pole = ComplexBall.fromInt kNew, principalPart = [ComplexBall.one]}]
            else []
        in
          LFun.create {
            an = makeTensorAn (#an s1, #an s2),
            dualAn = dualOpt,
            gammaShifts = newGammas,
            weight = kNew,
            conductor = RealBall.fromIntInf newCond,
            rootNumber = NONE,
            poles = poles
          }
        end
    end

  (* ---- 8. symmetricPower and exteriorPower ---- *)

  (* Degree-2 symmetric power Euler polynomial for P_p(T) = 1 - a_p T + q_p T^2. *)
  fun deg2SymPowEuler (wp : int, ap : ComplexBall.t, qp : ComplexBall.t, m : int) : ComplexBall.t vector =
    let
      val halfM = (m + 1) div 2
      val tv = Array.array (m + 1, ComplexBall.zero)
      val () = Array.update (tv, 0, ComplexBall.fromInt 2)
      val () = if m >= 1 then Array.update (tv, 1, ap) else ()
      fun fillT j =
        if j > m then ()
        else
          (Array.update (tv, j, ComplexBall.sub wp (
             ComplexBall.mul wp (ap, Array.sub (tv, j - 1)),
             ComplexBall.mul wp (qp, Array.sub (tv, j - 2))));
           fillT (j + 1))
      val () = fillT 2
      val qPows = Array.array (m + 1, ComplexBall.one)
      fun fillQ j =
        if j > m then ()
        else (Array.update (qPows, j, ComplexBall.mul wp (Array.sub (qPows, j - 1), qp)); fillQ (j + 1))
      val () = fillQ 1
      val qm = Array.sub (qPows, m)
      val initPoly =
        if m mod 2 = 0 then
          Vector.fromList [ComplexBall.one, ComplexBall.neg (Array.sub (qPows, m div 2))]
        else Vector.fromList [ComplexBall.one]
      fun loop (i, acc) =
        if i >= (m div 2) then
          if m mod 2 = 1 then
            let
              val j = m div 2
              val c1 = ComplexBall.neg (ComplexBall.mul wp (Array.sub (qPows, j), Array.sub (tv, m - 2 * j)))
              val fac = Vector.fromList [ComplexBall.one, c1, qm]
            in
              mulComplexPolyTrunc (wp, acc, fac, m + 1)
            end
          else acc
        else
          let
            val c1 = ComplexBall.neg (ComplexBall.mul wp (Array.sub (qPows, i), Array.sub (tv, m - 2 * i)))
            val fac = Vector.fromList [ComplexBall.one, c1, qm]
          in
            loop (i + 1, mulComplexPolyTrunc (wp, acc, fac, m + 1))
          end
      val _ = halfM
    in
      loop (0, initPoly)
    end

  (* From local power sums [s_1, ..., s_{m*maxE}] of a motive M, compute power sums [s_1', ..., s_maxE']
     of Sym^m M (isSym = true) or Lambda^m M (isSym = false). *)
  fun plethysmPowerSums (wp : int, ps : ComplexBall.t vector, m : int, maxE : int, isSym : bool)
      : ComplexBall.t vector =
    Vector.tabulate (maxE, fn idx =>
      let
        val r = idx + 1
        val arr = Array.array (m + 1, ComplexBall.zero)
        val () = Array.update (arr, 0, ComplexBall.one)
        fun fill j =
          if j > m then ()
          else
            let
              fun sumT (t, acc) =
                if t > j then acc
                else
                  let
                    val srt = Vector.sub (ps, r * t - 1)
                    val term0 = ComplexBall.mul wp (srt, Array.sub (arr, j - t))
                    val term = if (not isSym) andalso t mod 2 = 0 then ComplexBall.neg term0 else term0
                  in
                    sumT (t + 1, ComplexBall.add wp (acc, term))
                  end
              val tot = sumT (1, ComplexBall.zero)
            in
              Array.update (arr, j, ComplexBall.divide wp (tot, ComplexBall.fromInt j));
              fill (j + 1)
            end
        val () = fill 1
      in
        Array.sub (arr, m)
      end)

  (* Extract local Euler polynomial P_p(T) = 1 + c_1 T + ... + c_d T^d from S_p(T) = [1, a_p, ..., a_{p^d}]. *)
  fun extractEulerPolyFromAn (wp : int, anVec : ComplexBall.t vector, p : IntInf.int, d : int)
      : ComplexBall.t vector =
    let
      val pInt = IntInf.toInt p
      val nLen = Vector.length anVec
      val sArr = Array.array (d + 1, ComplexBall.zero)
      val () = Array.update (sArr, 0, ComplexBall.one)
      fun fill (e, pe) =
        if e > d orelse pe > nLen then e - 1
        else
          (Array.update (sArr, e, Vector.sub (anVec, pe - 1));
           if e < d andalso pe <= nLen div pInt then fill (e + 1, pe * pInt) else e)
      val eGot = fill (1, pInt)
      val sVec = Vector.tabulate (eGot + 1, fn i => Array.sub (sArr, i))
      val invVec = invUnitComplexPolyTrunc (wp, sVec, eGot)
      (* Strip trailing near-zero coefficients *)
      val tol = RealBall.mul2Exp (RealBall.one, IntInf.fromInt ~24)
      fun trim k =
        if k <= 0 then 0
        else if RealBall.provablyLe (ComplexBall.abs 64 (Vector.sub (invVec, k)), tol) then trim (k - 1)
        else k
      val deg = trim eGot
    in
      Vector.tabulate (deg + 1, fn i => Vector.sub (invVec, i))
    end

  fun symmetricPower (l : LFun.t, m : int) : LFun.t =
    if m < 0 then
      MathError.raiseError (MathError.Domain, "LFunExt.symmetricPower", "power m must be >= 0")
    else if m > maxSymPower then
      MathError.raiseError (MathError.Budget, "LFunExt.symmetricPower", "symmetric power exceeds budget")
    else if m = 0 then LFun.riemannZeta ()
    else if m = 1 then l
    else
      (* First delegate elliptic curves to exact Martin-Watkins implementation in LFun.symPow *)
      (LFun.symPow (l, m)
       handle MathError.Error {kind = MathError.Domain, ...} =>
         let
           val s = LFun.toSpec l
           val d = List.length (#gammaShifts s)
           val k = #weight s
           val condN = conductorAsIntInf ("LFunExt.symmetricPower", s)
           val hPieces = decodeGammaShifts ("LFunExt.symmetricPower", k, #gammaShifts s)
           val newGammas = encodeHodgePieces (symHodge (hPieces, m))
           val kNew = m * (k - 1) + 1
         in
           if d = 1 then
             (* Sym^m of a 1D character chi is chi^m *)
             let
               fun anFn wp nMax =
                 let val v = (#an s) (wp + 16) nMax in
                   Vector.map (fn c => ComplexBall.powInt wp (c, IntInf.fromInt m)) v
                 end
             in
               LFun.create {
                 an = anFn,
                 dualAn = NONE,
                 gammaShifts = newGammas,
                 weight = kNew,
                 conductor = #conductor s,
                 rootNumber = NONE,
                 poles = []
               }
             end
           else if d = 2 then
             (* Degree-2 motive (modular forms, 2D Artin reps, generic elliptic curves) *)
             let
               val probeMax = 1400
               val anProbe = (#an s) 96 probeMax
               fun evalDetAt p =
                 let
                   val pInt = IntInf.toInt p
                   val ap = Vector.sub (anProbe, pInt - 1)
                   val ap2 = Vector.sub (anProbe, pInt * pInt - 1)
                   val c2 = ComplexBall.sub 96 (ComplexBall.mul 96 (ap, ap), ap2)
                   val pKm1 = RealBall.powInt 96 (RealBall.fromInt pInt, IntInf.fromInt (k - 1))
                 in
                   ComplexBall.scale 96 (RealBall.inv 96 pKm1, c2)
                 end
               val chiOpt = identifyDirichletChar (condN, evalDetAt)
               val nFacs = if condN = z1 then [] else #factors (FactorInt.factorInt condN)
               (* Inspect bad primes dividing condN *)
               val (condNew, badPolys) =
                 List.foldl (fn ((p, vp), (cAcc, bAcc)) =>
                   let
                     val pInt = IntInf.toInt p
                     val ep =
                       if pInt * pInt <= probeMax then extractEulerPolyFromAn (96, anProbe, p, 2)
                       else if pInt <= probeMax then
                         let val ap = Vector.sub (anProbe, pInt - 1) in
                           if ComplexBall.isZero ap then Vector.fromList [ComplexBall.one]
                           else Vector.fromList [ComplexBall.one, ComplexBall.neg ap]
                         end
                       else Vector.fromList [ComplexBall.one]
                     val degEp = Vector.length ep - 1
                   in
                     if vp = 1 andalso degEp = 1 then
                       (* Steinberg local component: conductor p^m, Euler factor 1 - alpha^m T *)
                       let
                         val alpha = ComplexBall.neg (Vector.sub (ep, 1))
                         val am = ComplexBall.powInt 96 (alpha, IntInf.fromInt m)
                       in
                         (IntInf.* (cAcc, powInf (p, m)),
                          (p, Vector.fromList [ComplexBall.one, ComplexBall.neg am]) :: bAcc)
                       end
                     else if degEp = 0 then
                       (IntInf.* (cAcc, powInf (p, m * vp)),
                        (p, Vector.fromList [ComplexBall.one]) :: bAcc)
                     else if degEp = 1 then
                       let
                         val alpha = ComplexBall.neg (Vector.sub (ep, 1))
                         val am = ComplexBall.powInt 96 (alpha, IntInf.fromInt m)
                       in
                         (IntInf.* (cAcc, powInf (p, m * vp)),
                          (p, Vector.fromList [ComplexBall.one, ComplexBall.neg am]) :: bAcc)
                       end
                     else
                       let
                         val ap = ComplexBall.neg (Vector.sub (ep, 1))
                         val qp = Vector.sub (ep, 2)
                       in
                         (IntInf.* (cAcc, powInf (p, m * vp)),
                          (p, deg2SymPowEuler (96, ap, qp, m)) :: bAcc)
                       end
                   end) (z1, []) nFacs
               val rootOpt =
                 if condN = z1 andalso m = 2 andalso k mod 2 = 0 then SOME ComplexBall.one
                 else NONE
               fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
                 let
                   val wpWork = Int.min (BigFloat.maxPrecBits, wp + 24)
                   val baseAn = (#an s) wpWork nMax
                   fun localSym (p : IntInf.int, maxE : int) : ComplexBall.t vector =
                     case List.find (fn (q, _) => q = p) badPolys of
                       SOME (_, poly) => invUnitComplexPolyTrunc (wpWork, poly, maxE)
                     | NONE =>
                         let
                           val pInt = IntInf.toInt p
                           val ap = Vector.sub (baseAn, pInt - 1)
                           val qp =
                             if pInt * pInt <= nMax then
                               ComplexBall.sub wpWork (ComplexBall.mul wpWork (ap, ap),
                                                       Vector.sub (baseAn, pInt * pInt - 1))
                             else
                               let
                                 val pKm1 = RealBall.powInt wpWork (RealBall.fromInt pInt, IntInf.fromInt (k - 1))
                                 val chiP =
                                   case chiOpt of
                                     SOME (g0, c0) =>
                                       if ZnStar.modulus g0 = z1 then ComplexBall.one
                                       else ZnStar.charEval wpWork (g0, c0, p)
                                   | NONE => ComplexBall.one
                               in
                                 ComplexBall.scale wpWork (pKm1, chiP)
                               end
                           val ep = deg2SymPowEuler (wpWork, ap, qp, m)
                         in
                           invUnitComplexPolyTrunc (wpWork, ep, maxE)
                         end
                 in
                   Vector.map (fn c => ComplexBall.add wp (c, ComplexBall.zero))
                     (sieveFromLocalComplex (wpWork, nMax, localSym))
                 end
             in
               LFun.create {
                 an = anFn,
                 dualAn = NONE,
                 gammaShifts = newGammas,
                 weight = kNew,
                 conductor = RealBall.fromIntInf condNew,
                 rootNumber = rootOpt,
                 poles = []
               }
             end
           else
             (* General degree d >= 3 symmetric power via Newton power sums *)
             let
               val condExpMult =
                 let
                   fun binom (n, r) =
                     if r < 0 orelse r > n then 0
                     else IntInf.toInt (IntInf.quot (factInf n, IntInf.* (factInf r, factInf (n - r))))
                 in
                   binom (d + m - 2, m - 1)
                 end
               val condNew = powInf (condN, condExpMult)
               fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
                 let
                   val wpWork = Int.min (BigFloat.maxPrecBits, wp + 24)
                   val baseAn = (#an s) wpWork nMax
                   fun localSym (p : IntInf.int, maxE : int) : ComplexBall.t vector =
                     let
                       val pInt = IntInf.toInt p
                       val pDegMax = powInf (p, d)
                     in
                       if IntInf.<= (pDegMax, IntInf.fromInt nMax) then
                         let
                           val ep = extractEulerPolyFromAn (wpWork, baseAn, p, d)
                           val ps = eulerPolyToPowerSums (wpWork, ep, m * maxE)
                           val symPs = plethysmPowerSums (wpWork, ps, m, maxE, true)
                         in
                           powerSumsToSeries (wpWork, symPs)
                         end
                       else if maxE = 1 andalso IntInf.<= (powInf (p, m), IntInf.fromInt nMax) then
                         let val pmInt = IntInf.toInt (powInf (p, m)) in
                           Vector.fromList [ComplexBall.one, Vector.sub (baseAn, pmInt - 1)]
                         end
                       else
                         let
                           val cap = Int.min (50000, IntInf.toInt (if IntInf.> (pDegMax, IntInf.fromInt 50000)
                                                                   then IntInf.fromInt 50000 else pDegMax))
                           val anMore = if cap > nMax then (#an s) wpWork cap else baseAn
                           val ep = extractEulerPolyFromAn (wpWork, anMore, p, d)
                           val ps = eulerPolyToPowerSums (wpWork, ep, m * maxE)
                           val symPs = plethysmPowerSums (wpWork, ps, m, maxE, true)
                         in
                           powerSumsToSeries (wpWork, symPs)
                         end
                     end
                 in
                   Vector.map (fn c => ComplexBall.add wp (c, ComplexBall.zero))
                     (sieveFromLocalComplex (wpWork, nMax, localSym))
                 end
             in
               LFun.create {
                 an = anFn,
                 dualAn = NONE,
                 gammaShifts = newGammas,
                 weight = kNew,
                 conductor = RealBall.fromIntInf condNew,
                 rootNumber = NONE,
                 poles = []
               }
             end
         end)

  fun exteriorPower (l : LFun.t, m : int) : LFun.t =
    let
      val s = LFun.toSpec l
      val d = List.length (#gammaShifts s)
      val k = #weight s
    in
      if m < 0 orelse m > d then
        MathError.raiseError (MathError.Domain, "LFunExt.exteriorPower",
          "exterior power m must satisfy 0 <= m <= degree")
      else if m = 0 then LFun.riemannZeta ()
      else if m = 1 then l
      else if m = d then
        (* Determinant L-function L(det M, s) of degree 1: exact primitive character + shift! *)
        let
          val condN = conductorAsIntInf ("LFunExt.exteriorPower", s)
          val shiftNum = d * (k - 1) (* shift = d*(k-1)/2 *)
          val probeLimit =
            let val pMax = if d = 2 then 37 else if d = 3 then 13 else 7 in
              IntInf.toInt (powInf (IntInf.fromInt pMax, d))
            end
          val anProbe = (#an s) 96 (Int.max (probeLimit, 64))
          fun evalDetCharAt (p : IntInf.int) : ComplexBall.t =
            let
              val pPowD = powInf (p, d)
            in
              if IntInf.> (pPowD, IntInf.fromInt (Vector.length anProbe)) then ComplexBall.one
              else
                let
                  val ep = extractEulerPolyFromAn (96, anProbe, p, d)
                  val cdRaw =
                    if Vector.length ep > d then Vector.sub (ep, d)
                    else ComplexBall.zero
                  val detVal = if d mod 2 = 1 then ComplexBall.neg cdRaw else cdRaw
                  val scale = RealElem.pow 96 (RealBall.fromIntInf p,
                                RealBall.fromRational 96 (Rational.make (IntInf.fromInt (~shiftNum), z2)))
                in
                  ComplexBall.scale 96 (scale, detVal)
                end
            end
          val shiftR = Rational.make (IntInf.fromInt shiftNum, z2)
        in
          case identifyDirichletChar (condN, evalDetCharAt) of
            SOME (g0, chi0) =>
              let val baseL = LFun.fromDirichlet (g0, chi0) in
                if Rational.isZero shiftR then baseL else LFun.shift (baseL, shiftR)
              end
          | NONE =>
              let
                val hPieces = decodeGammaShifts ("LFunExt.exteriorPower", k, #gammaShifts s)
                val newGammas = encodeHodgePieces (extHodge (hPieces, d))
                val kNew = d * (k - 1) + 1
                fun anFn wp nMax =
                  let
                    val wpWork = Int.min (BigFloat.maxPrecBits, wp + 24)
                    val baseAn = (#an s) wpWork nMax
                    fun localDet (p, maxE) =
                      let
                        val ep = extractEulerPolyFromAn (wpWork, baseAn, p, d)
                        val cdRaw = if Vector.length ep > d then Vector.sub (ep, d) else ComplexBall.zero
                        val detVal = if d mod 2 = 1 then ComplexBall.neg cdRaw else cdRaw
                      in
                        Vector.tabulate (maxE + 1, fn e =>
                          if e = 0 then ComplexBall.one
                          else ComplexBall.powInt wpWork (detVal, IntInf.fromInt e))
                      end
                  in
                    Vector.map (fn c => ComplexBall.add wp (c, ComplexBall.zero))
                      (sieveFromLocalComplex (wpWork, nMax, localDet))
                  end
              in
                LFun.create {
                  an = anFn,
                  dualAn = NONE,
                  gammaShifts = newGammas,
                  weight = kNew,
                  conductor = RealBall.fromIntInf condN,
                  rootNumber = NONE,
                  poles = []
                }
              end
        end
      else
        (* 2 <= m < d: general exterior power via Hodge algebra + Newton plethysm *)
        let
          val condN = conductorAsIntInf ("LFunExt.exteriorPower", s)
          val hPieces = decodeGammaShifts ("LFunExt.exteriorPower", k, #gammaShifts s)
          val newGammas = encodeHodgePieces (extHodge (hPieces, m))
          val kNew = m * (k - 1) + 1
          val condExpMult =
            IntInf.toInt (IntInf.quot (factInf (d - 1), IntInf.* (factInf (m - 1), factInf (d - m))))
          val condNew = powInf (condN, condExpMult)
          fun anFn (wp : int) (nMax : int) : ComplexBall.t vector =
            let
              val wpWork = Int.min (BigFloat.maxPrecBits, wp + 24)
              val baseAn = (#an s) wpWork nMax
              fun localExt (p : IntInf.int, maxE : int) : ComplexBall.t vector =
                let
                  val pDegMax = powInf (p, d)
                  val cap = Int.min (50000, IntInf.toInt (if IntInf.> (pDegMax, IntInf.fromInt 50000)
                                                          then IntInf.fromInt 50000 else pDegMax))
                  val anUse = if cap > nMax then (#an s) wpWork cap else baseAn
                  val ep = extractEulerPolyFromAn (wpWork, anUse, p, d)
                  val ps = eulerPolyToPowerSums (wpWork, ep, m * maxE)
                  val extPs = plethysmPowerSums (wpWork, ps, m, maxE, false)
                in
                  powerSumsToSeries (wpWork, extPs)
                end
            in
              Vector.map (fn c => ComplexBall.add wp (c, ComplexBall.zero))
                (sieveFromLocalComplex (wpWork, nMax, localExt))
            end
        in
          LFun.create {
            an = anFn,
            dualAn = NONE,
            gammaShifts = newGammas,
            weight = kNew,
            conductor = RealBall.fromIntInf condNew,
            rootNumber = NONE,
            poles = []
          }
        end
    end

  (* ---- 9. Twists, products, and quotients ---- *)

  fun twistByDirichlet (l : LFun.t, g : ZnStar.group, chi : ZnStar.dchar) : LFun.t =
    let
      val (g0, chi0) = ZnStar.charToPrimitive (g, chi)
      val f = ZnStar.modulus g0
    in
      if f = z1 then l
      else
        let
          val s = LFun.toSpec l
          val nLOpt = RealBall.roundInt (#conductor s)
        in
          case nLOpt of
            SOME nL =>
              if gcdInf (nL, f) = z1 then LFun.twist (l, g0, chi0)
              else tensorProduct (l, LFun.fromDirichlet (g0, chi0))
          | NONE => LFun.twist (l, g0, chi0)
        end
    end

  fun twistByQuadratic (l : LFun.t, disc : IntInf.int) : LFun.t =
    if disc = z0 then
      MathError.raiseError (MathError.Domain, "LFunExt.twistByQuadratic", "discriminant cannot be zero")
    else
      let
        val dFund = QuadField.disc (Rational.fromIntInf disc)
      in
        if dFund = z1 then l
        else
          let
            val modD = IntInf.abs dFund
            val g = ZnStar.init modD
            val gens = ZnStar.gens g
            val cyc = AbelianGroup.invariants (ZnStar.abelianGroup g)
            val exps = ListPair.map (fn (gen, ord) =>
              if ArithFn.kronecker (dFund, gen) < 0 then IntInf.quot (ord, z2) else z0) (gens, cyc)
            val chi = ZnStar.charFromVec (g, exps)
          in
            twistByDirichlet (l, g, chi)
          end
      end

  fun product (l1 : LFun.t, l2 : LFun.t) : LFun.t = LFun.mul (l1, l2)

  fun quotient (l1 : LFun.t, l2 : LFun.t) : LFun.t = LFun.divL (l1, l2)

  (* ---- 10. Taylor expansion, central vanishing, functional equation, zeros ---- *)

  fun realMagUpper (x : RealBall.t) : Mag.t =
    Mag.add (BigFloat.magUpper (RealBall.mid x), RealBall.rad x)

  fun complexMagUpper (z : ComplexBall.t) : Mag.t =
    Mag.sqrt (Mag.add (Mag.sqr (realMagUpper (ComplexBall.re z)),
                       Mag.sqr (realMagUpper (ComplexBall.im z))))

  fun magToBits (prec : int, m : Mag.t) : int =
    if Mag.isInf m then prec
    else if Mag.isZero m then Int.~ prec
    else
      case Mag.toManExp m of
        NONE => prec
      | SOME {exp, ...} =>
          let
            val loClamp = IntInf.fromInt (Int.~ (Int.max (prec, 1000000)))
            val hiClamp = IntInf.fromInt 1000000
          in
            if IntInf.< (exp, loClamp) then IntInf.toInt loClamp
            else if IntInf.> (exp, hiClamp) then IntInf.toInt hiClamp
            else IntInf.toInt exp
          end

  fun evalThetaPolarContrib (wp : int, poles : LSeries.polar_part list, t : ComplexBall.t) : ComplexBall.t =
    if List.null poles then ComplexBall.zero
    else
      let
        val logT = ComplexElem.ln wp t
        fun foldP ([], acc) = acc
          | foldP ({pole, principalPart} :: rest, acc) =
              let
                val v = List.length principalPart
                val cVec = Vector.fromList principalPart
                fun horner (j, sAcc) =
                  if j < 0 then sAcc
                  else
                    let
                      val cj = Vector.sub (cVec, j)
                      val next =
                        if j = v - 1 then cj
                        else ComplexBall.add wp (cj, ComplexBall.divide wp (ComplexBall.mul wp (sAcc, logT),
                                                                            ComplexBall.fromInt (j + 1)))
                    in
                      horner (j - 1, next)
                    end
                val poly = if v = 0 then ComplexBall.zero else horner (v - 1, ComplexBall.zero)
                val term = ComplexBall.mul wp (poly, ComplexElem.pow wp (t, pole))
              in
                foldP (rest, ComplexBall.add wp (acc, term))
              end
      in
        foldP (poles, ComplexBall.zero)
      end

  fun completeReflectedPoles (wp : int, k : int, poles : LSeries.polar_part list,
                              hasDual : bool, eps : ComplexBall.t) : LSeries.polar_part list =
    if List.null poles orelse hasDual then poles
    else
      let
        val kBall = ComplexBall.fromInt k
        fun hasPole q = List.exists (fn p => ComplexBall.overlaps (#pole p, q)) poles
        fun addDual ([], acc) = List.rev acc
          | addDual ((p as {pole, principalPart}) :: rest, acc) =
              let
                val dualPole = ComplexBall.sub wp (kBall, ComplexBall.conj pole)
                val acc1 = p :: acc
              in
                if hasPole dualPole then addDual (rest, acc1)
                else
                  let
                    val (_, revCs) =
                      List.foldl (fn (cj, (sgn, cs)) =>
                        let
                          val scaled = ComplexBall.mul wp (eps, ComplexBall.conj cj)
                          val signed = if sgn < 0 then ComplexBall.neg scaled else scaled
                        in
                          (~sgn, signed :: cs)
                        end) (~1, []) principalPart
                  in
                    addDual (rest, {pole = dualPole, principalPart = List.rev revCs} :: acc1)
                  end
              end
      in
        addDual (poles, [])
      end

  fun realApprox64 (x : RealBall.t) : real =
    BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid x)

  (* Certified real modified Bessel function K_0(u) for u > 0:
     - Asymptotic expansion (DLMF 10.40.2, alternating remainder bound |R_N| <= |a_N|)
       when u >= max(10, 0.24*wp + 2.5);
     - Boosted-precision ascending power series with geometric tail bound for small u. *)
  fun fastBesselK0 (wp : int, u : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite u) orelse not (RealBall.isPositive u) then
      SpecialBall.besselKReal wp (RealBall.zero, u)
    else
      let
        val uRadMag = RealBall.rad u
        val uMid = realApprox64 u
        val uRad = Mag.toReal uRadMag
        val uLo = Real.max (1e~30, uMid - uRad)
        val uPt = RealBall.fromBigFloat (RealBall.mid u)
        val uThresh = Real.max (10.0, 0.24 * Real.fromInt wp + 2.5)
        val absTarget = Mag.from2Exp (IntInf.fromInt (~(wp + 6)))
        val kMid =
          if uMid >= uThresh then
            let
              val pref = RealBall.mul wp (
                           RealBall.sqrt wp (RealBall.divide wp (RealConst.halfPi wp, uPt)),
                           RealElem.exp wp (RealBall.neg uPt))
              val prefMag = realMagUpper pref
              val inv8u = RealBall.inv wp (RealBall.mul2Exp (uPt, z3))
              fun loop (k, term, acc) =
                let
                  val odd = IntInf.fromInt (2 * k - 1)
                  val num = RealBall.fromIntInf (IntInf.* (odd, odd))
                  val den = RealBall.fromInt k
                  val next = RealBall.neg (RealBall.mul wp (term,
                               RealBall.mul wp (RealBall.divide wp (num, den), inv8u)))
                  val nextAbs = Mag.mul (prefMag, realMagUpper next)
                in
                  if Mag.compare (nextAbs, absTarget) <> GREATER orelse
                     Real.fromInt (2 * k - 1) >= 4.0 * uMid orelse k >= 400 then
                    RealBall.addError (RealBall.mul wp (pref, acc), nextAbs)
                  else
                    loop (k + 1, next, RealBall.add wp (acc, next))
                end
            in
              loop (1, RealBall.one, RealBall.one)
            end
          else
            let
              val extra = if Real.isFinite uMid andalso uMid > 0.0 then Real.ceil (2.9 * uMid) + 24 else 48
              val wpSer = Int.min (BigFloat.maxPrecBits, wp + extra)
              val halfU = RealBall.mul2Exp (uPt, IntInf.fromInt ~1)
              val z = RealBall.sqr wpSer halfU
              val zUp = realMagUpper z
              val c0 = RealBall.neg (RealBall.add wpSer (RealElem.ln wpSer halfU, RealConst.eulerGamma wpSer))
              val c0Mag = realMagUpper c0
              val halfMag = Mag.from2Exp (IntInf.fromInt ~1)
              fun loop (k, tk, hk, sumI, sumH) =
                let
                  val kInf = IntInf.fromInt k
                  val k2 = RealBall.fromIntInf (IntInf.* (kInf, kInf))
                  val tk1 = RealBall.divide wpSer (RealBall.mul wpSer (tk, z), k2)
                  val hk1 = RealBall.add wpSer (hk, RealBall.inv wpSer (RealBall.fromInt k))
                  val sumI1 = RealBall.add wpSer (sumI, tk1)
                  val sumH1 = RealBall.add wpSer (sumH, RealBall.mul wpSer (hk1, tk1))
                  val kp1 = k + 1
                  val ratio = Mag.divide (zUp, Mag.fromIntInfLower (IntInf.* (IntInf.fromInt kp1, IntInf.fromInt kp1)))
                  val done =
                    if Mag.compare (ratio, halfMag) = LESS then
                      let
                        val tailFactor = Mag.add (Mag.mul2Exp (c0Mag, z1),
                                           Mag.add (Mag.mul2Exp (realMagUpper hk1, z1), Mag.fromInt 4))
                        val tailErr = Mag.mul (realMagUpper tk1, Mag.mul (ratio, tailFactor))
                      in
                        if Mag.compare (tailErr, absTarget) <> GREATER orelse k >= 500 then SOME tailErr
                        else NONE
                      end
                    else if k >= 500 then SOME Mag.posInf
                    else NONE
                in
                  case done of
                    SOME err =>
                      let val res = RealBall.add wp (RealBall.add wpSer (RealBall.mul wpSer (c0, sumI1), sumH1),
                                                     RealBall.zero) in
                        RealBall.addError (res, err)
                      end
                  | NONE => loop (k + 1, tk1, hk1, sumI1, sumH1)
                end
            in
              loop (1, RealBall.one, RealBall.zero, RealBall.one, RealBall.zero)
            end
      in
        if Mag.isZero uRadMag then kMid
        else
          (* Rigorous Lipschitz bound: |K_0'(x)| = K_1(x) <= (1 + 1/x) K_0(x), and
             K_0(u_lo) <= K_0(u_mid) * (u_mid / u_lo) * exp(u_rad) for u_lo > 0. *)
          let
            val kMag = realMagUpper kMid
            val ratioScale = Mag.fromReal ((1.0 + 1.0 / uLo) * (Real.max (1.0, uMid) / uLo))
            val lipErr = Mag.mul (uRadMag, Mag.mul (kMag, Mag.mul (ratioScale, Mag.exp uRadMag)))
          in
            RealBall.addError (kMid, lipErr)
          end
      end

  (* Certified inverse Mellin kernel for degree-3 shifts [a, a, a+1] (mExp = 0) and
     [a, a+1, a+1] (mExp = 1) via strictly positive double-exponential quadrature:
       K(x) = 4 * x^(a + m/3) * int_{-inf}^{inf} e^{-m*v} * exp(-A * (e^{-2v} + 2*e^v)) dv,
     where A = pi * x^(2/3).  Uses Poisson summation error bound on the strip |Im v| <= pi/5. *)
  fun fastMellinDeg3 (wp : int, a : int, mExp : int, x : RealBall.t) : RealBall.t =
    let
      fun powX (y : RealBall.t, e : int) : RealBall.t =
        if e = 0 then RealBall.one else RealBall.powInt wp (y, IntInf.fromInt e)
      val xCbrt = RealElem.pow wp (x, RealBall.fromRational wp (Rational.make (z1, z3)))
      val x23 = RealBall.sqr wp xCbrt
      val aVal = RealBall.mul wp (RealConst.pi wp, x23)
      val pref = RealBall.mul2Exp (RealBall.mul wp (powX (x, a), if mExp = 0 then RealBall.one else xCbrt), z2)
      val prefMag = realMagUpper pref
      val aMid = realApprox64 aVal
      val aRad = Mag.toReal (RealBall.rad aVal)
      val aLo = Real.max (1e~12, aMid - aRad)
      val absTarget = Mag.from2Exp (IntInf.fromInt (~(wp + 6)))
      val boundExp = 3.0 * aLo - (if mExp = 1 then 0.25 / aLo else 0.0)
    in
      if boundExp > Real.fromInt (wp + 8) * 0.69314718 then
        let
          val totBnd = Mag.mul (prefMag,
                         Mag.mul (Mag.fromReal (Math.sqrt (3.14159265359 / aLo)),
                                  Mag.expNeg (Mag.fromReal (Real.max (0.0, boundExp - 0.01)))))
        in
          RealBall.fromMidRad (BigFloat.zero, totBnd)
        end
      else
        let
          val stripExp = 0.9 * aLo - (if mExp = 1 then 0.84 / aLo else 0.0)
          val mStrip = Mag.mul (Mag.fromReal (Math.sqrt (3.14159265359 / (0.3 * aLo))),
                         if stripExp >= 0.0 then Mag.expNeg (Mag.fromReal (stripExp * 0.999))
                         else Mag.exp (Mag.fromReal (~stripExp * 1.001)))
          val lnPrefM = Math.ln (Real.max (1.0, Mag.toReal (Mag.mul (prefMag, mStrip))))
          val targetExp = Real.fromInt (wp + 8) * 0.69314718 + Real.max (0.0, lnPrefM)
          val hInv = Int.max (4, Int.min (200, Real.ceil (targetExp / 3.94)))
          val h = RealBall.inv wp (RealBall.fromInt hInv)
          val hReal = 1.0 / Real.fromInt hInv
          val hMag = realMagUpper h
          val eh = RealElem.exp wp h
          val emh = RealBall.inv wp eh
          val e2h = RealBall.sqr wp eh
          val em2h = RealBall.sqr wp emh
          val twoA = RealBall.mul2Exp (aVal, z1)
          val stepTarget = Mag.from2Exp (IntInf.fromInt (~(wp + 10)))
          val halfMag = Mag.from2Exp (IntInf.fromInt ~1)
          val g0 = RealElem.exp wp (RealBall.neg (RealBall.mul wp (RealBall.fromInt 3, aVal)))
          fun stepDir (isPos : bool, j : int, ev : RealBall.t, em2v : RealBall.t,
                       emv : RealBall.t, prevMag : Mag.t, acc : RealBall.t) : RealBall.t * Mag.t =
            let
              val expo = RealBall.neg (RealBall.add wp (RealBall.mul wp (aVal, em2v), RealBall.mul wp (twoA, ev)))
              val gRaw = RealElem.exp wp expo
              val gj = if mExp = 0 then gRaw else RealBall.mul wp (emv, gRaw)
              val acc1 = RealBall.add wp (acc, gj)
              val gMag = realMagUpper gj
              val contrib = Mag.mul (prefMag, Mag.mul (hMag, gMag))
              val pastPeak = Real.fromInt j * hReal >= (if mExp = 1 andalso not isPos then 0.5 + 0.5 / aLo else 0.4)
              val decayingFast = pastPeak andalso Mag.compare (gMag, Mag.mul (prevMag, halfMag)) <> GREATER
            in
              if (decayingFast andalso Mag.compare (contrib, stepTarget) <> GREATER) orelse j >= 400 then
                (acc1, Mag.mul2Exp (Mag.mul (hMag, gMag), z2))
              else if isPos then
                stepDir (true, j + 1, RealBall.mul wp (ev, eh), RealBall.mul wp (em2v, em2h),
                         if mExp = 0 then RealBall.one else RealBall.mul wp (emv, emh), gMag, acc1)
              else
                stepDir (false, j + 1, RealBall.mul wp (ev, emh), RealBall.mul wp (em2v, e2h),
                         if mExp = 0 then RealBall.one else RealBall.mul wp (emv, eh), gMag, acc1)
            end
          val g0Mag = realMagUpper g0
          val (posSum, posTail) = stepDir (true, 1, eh, em2h, emh, g0Mag, RealBall.zero)
          val (negSum, negTail) = stepDir (false, 1, emh, e2h, eh, g0Mag, RealBall.zero)
          val totalSum = RealBall.mul wp (h, RealBall.add wp (g0, RealBall.add wp (posSum, negSum)))
          (* Poisson error: 2 * M(pi/5) / (exp(2*pi^2 / (5*h)) - 1) <= 3 * M(pi/5) * exp(-3.9478 / h) *)
          val poisErr = Mag.mul (Mag.fromInt 3,
                          Mag.mul (mStrip, Mag.expNeg (Mag.fromReal (3.947 * Real.fromInt hInv))))
          val totalErr = Mag.mul (prefMag, Mag.add (poisErr, Mag.add (posTail, negTail)))
          val _ = absTarget
        in
          RealBall.addError (RealBall.mul wp (pref, totalSum), totalErr)
        end
    end

  (* Fast closed-form / quadrature inverse Mellin kernel K(x) for common motivic shift patterns.
     Returns (kernelFn, isFast, isNonExpFast) where isNonExpFast marks kernels faster than LSeries.init. *)
  fun makeFastMellinKernel (wp : int, gammas : ComplexBall.t list)
      : (RealBall.t -> ComplexBall.t) * bool * bool =
    let
      val intShiftsOpt =
        let
          fun collect ([], acc) = SOME (sortInts acc)
            | collect (g :: rest, acc) =
                case roundCBToInt g of
                  SOME v => collect (rest, v :: acc)
                | NONE => NONE
        in
          collect (gammas, [])
        end
      fun powX (x : RealBall.t, a : int) : RealBall.t =
        if a = 0 then RealBall.one else RealBall.powInt wp (x, IntInf.fromInt a)
    in
      case intShiftsOpt of
        SOME [a] =>
          let val piB = RealConst.pi wp in
            (fn x =>
              let
                val ex = RealElem.exp wp (RealBall.neg (RealBall.mul wp (piB, RealBall.sqr wp x)))
              in
                ComplexBall.fromRealBall (RealBall.mul2Exp (RealBall.mul wp (powX (x, a), ex), z1))
              end, true, false)
          end
      | SOME [a0, a1] =>
          if a1 = a0 + 1 then
            let val tauB = RealConst.tau wp in
              (fn x =>
                let
                  val ex = RealElem.exp wp (RealBall.neg (RealBall.mul wp (tauB, x)))
                in
                  ComplexBall.fromRealBall (RealBall.mul2Exp (RealBall.mul wp (powX (x, a0), ex), z1))
                end, true, false)
            end
          else if a1 = a0 then
            let val tauB = RealConst.tau wp in
              (fn x =>
                let
                  val k0 = fastBesselK0 (wp, RealBall.mul wp (tauB, x))
                in
                  ComplexBall.fromRealBall (RealBall.mul2Exp (RealBall.mul wp (powX (x, a0), k0), z2))
                end, true, true)
            end
          else
            let
              val md = SpecialBall.gammaMellinInvInit wp {gammaShifts = gammas, derivOrder = 0}
            in
              (fn x => SpecialBall.gammaMellinInv wp (md, ComplexBall.fromRealBall x), false, false)
            end
      | SOME [a0, a1, a2] =>
          if a0 = a1 andalso a2 = a0 + 1 then
            (fn x => ComplexBall.fromRealBall (fastMellinDeg3 (wp, a0, 0, x)), true, true)
          else if a1 = a0 + 1 andalso a2 = a0 + 1 then
            (fn x => ComplexBall.fromRealBall (fastMellinDeg3 (wp, a0, 1, x)), true, true)
          else
            let
              val md = SpecialBall.gammaMellinInvInit wp {gammaShifts = gammas, derivOrder = 0}
            in
              (fn x => SpecialBall.gammaMellinInv wp (md, ComplexBall.fromRealBall x), false, false)
            end
      | SOME [a0, a1, a2, a3] =>
          if a0 = a1 andalso a2 = a0 + 1 andalso a3 = a0 + 1 then
            let val fourPi = RealBall.mul2Exp (RealConst.pi wp, z2) in
              (fn x =>
                let
                  val arg = RealBall.mul wp (fourPi, RealBall.sqrt wp x)
                  val k0 = fastBesselK0 (wp, arg)
                in
                  ComplexBall.fromRealBall (RealBall.mul2Exp (RealBall.mul wp (powX (x, a0), k0), z3))
                end, true, true)
            end
          else
            let
              val md = SpecialBall.gammaMellinInvInit wp {gammaShifts = gammas, derivOrder = 0}
            in
              (fn x => SpecialBall.gammaMellinInv wp (md, ComplexBall.fromRealBall x), false, false)
            end
      | _ =>
          let
            val md = SpecialBall.gammaMellinInvInit wp {gammaShifts = gammas, derivOrder = 0}
          in
            (fn x => SpecialBall.gammaMellinInv wp (md, ComplexBall.fromRealBall x), false, false)
          end
    end

  (* Calibrated theta truncation count for fast closed-form kernels at precision `prec`. *)
  fun calibratedThetaTerms (prec : int, spec : LSeries.spec, tMinB : RealBall.t, isFast : bool) : int =
    let
      val fallback = LSeries.thetaCost (prec + 6) (spec, tMinB, 0)
    in
      if not isFast then fallback
      else
        let
          val d = List.length (#gammaShifts spec)
          val nCond = Real.max (1.0, realApprox64 (#conductor spec))
          val sqrtN = Math.sqrt nCond
          val tR = Real.max (1e~6, realApprox64 tMinB)
          val kR = Real.fromInt (#weight spec)
          val sumShift =
            List.foldl (fn (g, acc) => acc + realApprox64 (ComplexBall.re g)) 0.0 (#gammaShifts spec)
          val asympShift = (sumShift + Real.fromInt (1 - d)) / Real.fromInt d
          val polyExp = Real.max (0.0, 0.5 * (kR - 1.0) + asympShift)
          val bBase = Real.fromInt (prec + 2) * 0.69314718056 + 1.0
          val dPi = Real.fromInt d * 3.1415926535897932
          val halfD = 0.5 * Real.fromInt d
          fun solveN (iter, nEst) =
            if iter >= 5 then nEst
            else
              let
                val b = bBase + polyExp * Math.ln (Real.max (2.0, nEst))
                val x = Math.pow (b / dPi, halfD)
                val nNext = Real.max (4.0, x * sqrtN / tR + 2.0)
              in
                solveN (iter + 1, nNext)
              end
          val nEst = Real.ceil (solveN (0, 20.0))
        in
          Int.min (fallback, Int.max (8, nEst))
        end
    end

  (* Fast certified Taylor expansion for entire self-dual L-functions with fast non-exponential
     Mellin kernels (e.g. [a, a], [a, a, a+1], [a, a, a+1, a+1]) at real s0 via the exact Mellin
     integral Lambda^(m)(s0)/m! = (1/m!) int_0^inf u^m Theta(e^u) (e^(s0*u) + eps*(-1)^m e^((k-s0)*u)) du. *)
  fun fastEntireRealTaylorOpt (spec : LSeries.spec, s0 : ComplexBall.t, order : int, prec : int)
      : ComplexBall.t list option =
    if not (List.null (#poles spec)) orelse Option.isSome (#dualAn spec) orelse
       order > 2 orelse not (RealBall.isZero (ComplexBall.im s0)) then NONE
    else
      case #rootNumber spec of
        NONE => NONE
      | SOME eps =>
          if not (RealBall.isZero (ComplexBall.im eps)) then NONE
          else
            let
              val wp = Int.min (BigFloat.maxPrecBits, Int.max (prec + 20, 48))
              val (kFn, isFast, isNonExp) = makeFastMellinKernel (wp, #gammaShifts spec)
            in
              if not (isFast andalso isNonExp) then NONE
              else
                let
                  val k = #weight spec
                  val s0R = ComplexBall.re s0
                  val kMinusS0 = RealBall.sub wp (RealBall.fromInt k, s0R)
                  val epsR = ComplexBall.re eps
                  val nTerms = calibratedThetaTerms (prec + 4, spec, RealBall.one, true)
                  val anVec = (#an spec) wp nTerms
                  val isRealAn = Vector.all (fn c => RealBall.isZero (ComplexBall.im c)) anVec
                in
                  if not isRealAn then NONE
                  else
                    let
                      val anReal = Vector.map ComplexBall.re anVec
                      val isqrtN = RealBall.rsqrt wp (#conductor spec)
                      val d = List.length (#gammaShifts spec)
                      val nCond = Real.max (1.0, realApprox64 (#conductor spec))
                      val dPi = Real.fromInt d * 3.1415926535897932
                      val halfD = 0.5 * Real.fromInt d
                      val sMaxR = Real.max (realApprox64 s0R, Real.fromInt k - realApprox64 s0R)
                      val bU = Real.fromInt (wp + 12) * 0.69314718 + 6.0 + Real.max (0.0, sMaxR) * 8.0
                      val tCut = Real.max (2.0, Math.pow (bU / dPi, halfD) * Math.sqrt nCond)
                      val uMax = RealBall.fromInt (Int.max (3, Real.ceil (Math.ln tCut) + 1))
                      val isCentral = RealBall.containsZero (RealBall.sub wp (RealBall.mul2Exp (s0R, z1), RealBall.fromInt k))
                      val isEpsPos = RealBall.containsZero (RealBall.sub wp (epsR, RealBall.one))
                      val isEpsNeg = RealBall.containsZero (RealBall.add wp (epsR, RealBall.one))
                      fun evalThetaAt (tB : RealBall.t) : RealBall.t =
                        let
                          val sc = RealBall.mul wp (tB, isqrtN)
                          val nUse = Int.min (nTerms, calibratedThetaTerms (prec + 4, spec, tB, true))
                          fun loop (n, acc) =
                            if n > nUse then acc
                            else
                              let val an = Vector.sub (anReal, n - 1) in
                                if RealBall.isZero an then loop (n + 1, acc)
                                else
                                  let
                                    val arg = RealBall.mul wp (RealBall.fromInt n, sc)
                                    val kv = ComplexBall.re (kFn arg)
                                  in
                                    loop (n + 1, RealBall.add wp (acc, RealBall.mul wp (an, kv)))
                                  end
                              end
                        in
                          loop (1, RealBall.zero)
                        end
                      val qOpts : BallCalc.quad_opts = {
                        relTolBits = prec + 4,
                        absTolBits = prec + 4,
                        maxEvals = 256,
                        maxDepth = 5
                      }
                      val tailErr = Mag.from2Exp (IntInf.fromInt (~(prec + 8)))
                      fun lambdaTaylorCoeff (m : int) : ComplexBall.t =
                        if isCentral andalso ((isEpsNeg andalso m mod 2 = 0) orelse
                                              (isEpsPos andalso m mod 2 = 1)) then
                          ComplexBall.zero
                        else
                          let
                            val sgnEps = if m mod 2 = 0 then epsR else RealBall.neg epsR
                            fun integrand _ u =
                              let
                                val tB = RealElem.exp wp u
                                val th = evalThetaAt tB
                                val w1 = RealElem.exp wp (RealBall.mul wp (s0R, u))
                                val w2 = RealBall.mul wp (sgnEps, RealElem.exp wp (RealBall.mul wp (kMinusS0, u)))
                                val uPow = if m = 0 then RealBall.one else RealBall.powInt wp (u, IntInf.fromInt m)
                              in
                                RealBall.mul wp (uPow, RealBall.mul wp (th, RealBall.add wp (w1, w2)))
                              end
                            val rawInt = BallCalc.integrateRealTanhSinh prec qOpts (integrand, RealBall.zero, uMax)
                            val bounded = RealBall.addError (rawInt, tailErr)
                            val scaled =
                              if m <= 1 then bounded
                              else RealBall.divide wp (bounded, RealBall.fromIntInf (factInf m))
                          in
                            ComplexBall.fromRealBall scaled
                          end
                      val len = order + 1
                      val lamSer = BallSeries.complexFromList (List.tabulate (len, lambdaTaylorCoeff))
                      (* Build gamma(s0 + z) Taylor series up to z^order *)
                      val halfLnN = RealBall.mul2Exp (RealElem.ln wp (#conductor spec), IntInf.fromInt ~1)
                      val halfLnPi = RealBall.mul2Exp (RealConst.lnPi wp, IntInf.fromInt ~1)
                      fun expLinSer (c0 : ComplexBall.t, slope : ComplexBall.t) : BallSeries.complex_series =
                        let
                          val base = ComplexElem.exp wp c0
                          val c1 = ComplexBall.mul wp (base, slope)
                          val c2 = ComplexBall.mul2Exp (ComplexBall.mul wp (c1, slope), IntInf.fromInt ~1)
                        in
                          BallSeries.complexFromList (List.take ([base, c1, c2], len))
                        end
                      val nSer = expLinSer (ComplexBall.scale wp (halfLnN, s0), ComplexBall.fromRealBall halfLnN)
                      val gamSer =
                        List.foldl (fn (sh, acc) =>
                          let
                            val sPlus = ComplexBall.add wp (s0, sh)
                            val halfArg = ComplexBall.mul2Exp (sPlus, IntInf.fromInt ~1)
                            val piFac = expLinSer (ComplexBall.scale wp (RealBall.neg halfLnPi, sPlus),
                                                   ComplexBall.fromRealBall (RealBall.neg halfLnPi))
                            val g0 = SpecialBall.gammaComplex wp halfArg
                            val psi0 = if order >= 1 then SpecialBall.digammaComplex wp halfArg else ComplexBall.zero
                            val psi1 = if order >= 2 then SpecialBall.polygammaComplex wp (1, halfArg) else ComplexBall.zero
                            (* Gamma(c + z/2) = g0 * (1 + (psi0/2) z + ((psi0^2 + psi1)/8) z^2) *)
                            val g1 = ComplexBall.mul2Exp (ComplexBall.mul wp (g0, psi0), IntInf.fromInt ~1)
                            val g2 = ComplexBall.mul2Exp (ComplexBall.mul wp (g0,
                                       ComplexBall.add wp (ComplexBall.sqr wp psi0, psi1)), IntInf.fromInt ~3)
                            val gFac = BallSeries.complexFromList (List.take ([g0, g1, g2], len))
                          in
                            BallSeries.complexMul wp (len, acc, BallSeries.complexMul wp (len, piFac, gFac))
                          end) nSer (#gammaShifts spec)
                      val lSer = BallSeries.complexDivide wp (len, lamSer, gamSer)
                    in
                      SOME (List.tabulate (len, fn j =>
                        ComplexBall.add prec (BallSeries.complexCoeff (lSer, j), ComplexBall.zero)))
                    end
                end
            end

  fun taylorExpansion (l : LFun.t, s0 : ComplexBall.t, order : int, prec : int) : ComplexBall.t list =
    let
      val () = checkPrec ("LFunExt.taylorExpansion", prec)
      val () =
        if order < 0 then
          MathError.raiseError (MathError.Domain, "LFunExt.taylorExpansion", "order must be >= 0")
        else if order > maxTaylorOrder then
          MathError.raiseError (MathError.Budget, "LFunExt.taylorExpansion", "order exceeds budget")
        else if not (ComplexBall.isFinite s0) then
          MathError.raiseError (MathError.Domain, "LFunExt.taylorExpansion", "expansion point s0 must be finite")
        else ()
      val spec = LFun.toSpec l
    in
      case fastEntireRealTaylorOpt (spec, s0, order, prec) of
        SOME coeffs => coeffs
      | NONE =>
          let
            val box : LSeries.domain_box = {
              center = ComplexBall.re s0,
              halfWidth = RealBall.zero,
              tMax = RealBall.abs (ComplexBall.im s0),
              derivOrder = order
            }
            val h = LSeries.init prec (spec, box)
            val wp = Int.min (BigFloat.maxPrecBits, prec + 16)
          in
            List.tabulate (order + 1, fn j =>
              let
                val derivJ = #value (LSeries.eval wp (h, s0, j))
              in
                if j <= 1 then ComplexBall.add prec (derivJ, ComplexBall.zero)
                else
                  let val invFact = RealBall.inv wp (RealBall.fromIntInf (factInf j)) in
                    ComplexBall.scale prec (invFact, derivJ)
                  end
              end)
          end
    end

  fun centralOrderAndLeading (oper : string, l : LFun.t, prec : int) : {order : int, leadingCoeff : ComplexBall.t} =
    let
      val () = checkPrec (oper, prec)
      val spec = LFun.toSpec l
      val k = #weight spec
      val s0 = ComplexBall.fromRational (Int.max (prec + 16, 48)) (Rational.make (IntInf.fromInt k, z2))
    in
      case fastEntireRealTaylorOpt (spec, s0, 2, prec) of
        SOME coeffs =>
          let
            fun findNz (j, []) = NONE
              | findNz (j, c :: cs) =
                  if ComplexBall.isFinite c andalso not (ComplexBall.containsZero c) then SOME {order = j, leadingCoeff = c}
                  else findNz (j + 1, cs)
          in
            case findNz (0, coeffs) of
              SOME res => res
            | NONE =>
                let
                  val box : LSeries.domain_box = {
                    center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
                    halfWidth = RealBall.zero,
                    tMax = RealBall.zero,
                    derivOrder = 2
                  }
                  val h = LSeries.init prec (spec, box)
                  val {value = {order, leadingCoeff}, ...} = LSeries.orderZero prec (h, NONE)
                  val wp = Int.min (BigFloat.maxPrecBits, prec + 16)
                  val taylorLead =
                    if order <= 1 then leadingCoeff
                    else ComplexBall.scale prec (RealBall.inv wp (RealBall.fromIntInf (factInf order)), leadingCoeff)
                in
                  {order = order, leadingCoeff = taylorLead}
                end
          end
      | NONE =>
          let
            val box : LSeries.domain_box = {
              center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
              halfWidth = RealBall.zero,
              tMax = RealBall.zero,
              derivOrder = 2
            }
            val h = LSeries.init prec (spec, box)
            val {value = {order, leadingCoeff}, ...} = LSeries.orderZero prec (h, NONE)
            val wp = Int.min (BigFloat.maxPrecBits, prec + 16)
            val taylorLead =
              if order <= 1 then leadingCoeff
              else ComplexBall.scale prec (RealBall.inv wp (RealBall.fromIntInf (factInf order)), leadingCoeff)
          in
            {order = order, leadingCoeff = taylorLead}
          end
    end

  fun analyticOrderOfVanishing (l : LFun.t, prec : int) : int =
    #order (centralOrderAndLeading ("LFunExt.analyticOrderOfVanishing", l, prec))

  fun leadingCoefficient (l : LFun.t, prec : int) : ComplexBall.t =
    #leadingCoeff (centralOrderAndLeading ("LFunExt.leadingCoefficient", l, prec))

  fun verifyFunctionalEquation (l : LFun.t, prec : int) : feq_check =
    let
      val () = checkPrec ("LFunExt.verifyFunctionalEquation", prec)
      val spec = LFun.toSpec l
      val k = #weight spec
      val poles = #poles spec
      val hasUnknownPole = List.exists (fn p => List.null (#principalPart p)) poles
      val singleUnknownSimplePoleOpt =
        case (poles, #rootNumber spec, #dualAn spec) of
          ([{pole, principalPart = []}], SOME eps, NONE) => SOME (pole, eps)
        | _ => NONE
      val thresh = ~(Int.max (10, prec div 3))
    in
      if hasUnknownPole andalso not (Option.isSome singleUnknownSimplePoleOpt) then
        let
          val box : LSeries.domain_box = {
            center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
            halfWidth = RealBall.zero,
            tMax = RealBall.zero,
            derivOrder = 0
          }
          val h = LSeries.init prec (spec, box)
          val bits = LSeries.checkFeq prec (h, NONE)
        in
          {residualBits = bits, ok = bits < thresh}
        end
      else
        (* Fast exact theta functional-equation check using closed-form exp / Bessel K_0 /
           double-exponential degree-3 kernels (falling back to gammaMellinInv for general
           degrees) at off-unit points t1 = 11/10 and t2 = 13/11. *)
        let
          val d = List.length (#gammaShifts spec)
          val isOddSign =
            case #rootNumber spec of
              SOME eps => ComplexBall.overlaps (eps, ComplexBall.fromInt ~1)
            | NONE => false
          val precEff = if isOddSign then prec + 6 else prec
          val wp = Int.min (BigFloat.maxPrecBits, Int.max (precEff + 20, if d >= 3 then 56 else 48))
          val t1R =
            if d >= 4 andalso Option.isSome (#rootNumber spec) andalso List.null poles then
              Rational.make (IntInf.fromInt 21, IntInf.fromInt 20)
            else if isOddSign andalso d <= 2 then
              Rational.make (IntInf.fromInt 5, IntInf.fromInt 4)
            else
              Rational.make (IntInf.fromInt 11, IntInf.fromInt 10)
          val t2R = Rational.make (IntInf.fromInt 13, IntInf.fromInt 11)
          val t1B = RealBall.fromRational wp t1R
          val t1InvB = RealBall.fromRational wp (Rational.inv t1R)
          val t2B = RealBall.fromRational wp t2R
          val t2InvB = RealBall.fromRational wp (Rational.inv t2R)
          val needT2 = not (Option.isSome (#rootNumber spec)) orelse Option.isSome singleUnknownSimplePoleOpt
          val tMin = if needT2 then t2InvB else t1InvB
          val (evalK, isFast, _) = makeFastMellinKernel (wp, #gammaShifts spec)
          val nTerms = calibratedThetaTerms (precEff, spec, tMin, isFast)
          val () =
            if nTerms > maxAnTerms then
              MathError.raiseError (MathError.Budget, "LFunExt.verifyFunctionalEquation",
                "functional equation verification exceeds coefficient budget")
            else ()
          val anVec = (#an spec) wp nTerms
          val bnVecOpt = Option.map (fn fDual => fDual wp nTerms) (#dualAn spec)
          val isqrtN = RealBall.rsqrt wp (#conductor spec)
          fun evalThetaReal (coefs : ComplexBall.t vector, tB : RealBall.t) : ComplexBall.t =
            let
              val scale = RealBall.mul wp (tB, isqrtN)
              val nUse = Int.min (nTerms, calibratedThetaTerms (precEff, spec, tB, isFast))
              fun loop (n, acc) =
                if n > nUse then acc
                else
                  let val an = Vector.sub (coefs, n - 1) in
                    if ComplexBall.isZero an then loop (n + 1, acc)
                    else
                      let
                        val arg = RealBall.mul wp (RealBall.fromInt n, scale)
                        val kv = evalK arg
                      in
                        loop (n + 1, ComplexBall.add wp (acc, ComplexBall.mul wp (an, kv)))
                      end
                  end
            in
              loop (1, ComplexBall.zero)
            end
          fun evalRatio (epsOpt : ComplexBall.t option, tB : RealBall.t, tiB : RealBall.t) : ComplexBall.t option =
            let
              val tC = ComplexBall.fromRealBall tB
              val sI = evalThetaReal (anVec, tiB)
              val s =
                case bnVecOpt of
                  NONE => ComplexBall.conj (evalThetaReal (anVec, tB))
                | SOME bnVec => evalThetaReal (bnVec, tB)
              val tk = ComplexBall.fromRealBall (RealBall.powInt wp (tB, IntInf.fromInt k))
              val hasDual = Option.isSome bnVecOpt
              val (num, den) =
                case epsOpt of
                  SOME eps =>
                    let
                      val fullPoles = completeReflectedPoles (wp, k, poles, hasDual, eps)
                    in
                      (ComplexBall.sub wp (sI, evalThetaPolarContrib (wp, fullPoles, tC)),
                       ComplexBall.mul wp (s, tk))
                    end
                | NONE =>
                    let
                      val kC = ComplexBall.fromInt k
                      val unreflected =
                        if hasDual then []
                        else
                          List.filter (fn p =>
                            let val dp = ComplexBall.sub wp (kC, ComplexBall.conj (#pole p)) in
                              not (List.exists (fn q => ComplexBall.overlaps (#pole q, dp)) poles)
                            end) poles
                      val reflPoles = List.map (fn {pole, principalPart} =>
                        let
                          val dp = ComplexBall.sub wp (kC, ComplexBall.conj pole)
                          val (_, rcs) = List.foldl (fn (cj, (sgn, acc)) =>
                            let val c0 = ComplexBall.conj cj in
                              (~sgn, (if sgn < 0 then ComplexBall.neg c0 else c0) :: acc)
                            end) (~1, []) principalPart
                        in
                          {pole = dp, principalPart = List.rev rcs}
                        end) unreflected
                      val knownC = evalThetaPolarContrib (wp, poles, tC)
                      val reflUnit = evalThetaPolarContrib (wp, reflPoles, tC)
                    in
                      (ComplexBall.sub wp (sI, knownC),
                       ComplexBall.add wp (ComplexBall.mul wp (s, tk), reflUnit))
                    end
            in
              if not (ComplexBall.isFinite den) orelse ComplexBall.containsZero den then NONE
              else SOME (ComplexBall.divide wp (num, den))
            end
          val bits =
            case singleUnknownSimplePoleOpt of
              SOME (pole0, eps) =>
                (* Solve residue r(t) = (Theta(1/t) - eps * t^k * Theta(t)) / (t^p0 - eps * t^(k - conj(p0)))
                   at t1 and t2 and compare r(t1) vs r(t2). *)
                let
                  val kC = ComplexBall.fromInt k
                  val dualPole = ComplexBall.sub wp (kC, ComplexBall.conj pole0)
                  fun solveRes (tB, tiB) =
                    let
                      val tC = ComplexBall.fromRealBall tB
                      val sI = evalThetaReal (anVec, tiB)
                      val s = ComplexBall.conj (evalThetaReal (anVec, tB))
                      val tk = ComplexBall.fromRealBall (RealBall.powInt wp (tB, IntInf.fromInt k))
                      val lhs = ComplexBall.sub wp (sI, ComplexBall.mul wp (eps, ComplexBall.mul wp (tk, s)))
                      val tp = ComplexElem.pow wp (tC, pole0)
                      val tq = ComplexElem.pow wp (tC, dualPole)
                      val den = ComplexBall.sub wp (tp, ComplexBall.mul wp (eps, tq))
                    in
                      if not (ComplexBall.isFinite den) orelse ComplexBall.containsZero den then NONE
                      else SOME (ComplexBall.divide wp (lhs, den))
                    end
                in
                  case (solveRes (t1B, t1InvB), solveRes (t2B, t2InvB)) of
                    (SOME r1, SOME r2) =>
                      let
                        val denom = Mag.max (Mag.one, complexMagUpper r1)
                        val relDiff = Mag.divide (complexMagUpper (ComplexBall.sub wp (r1, r2)), denom)
                      in
                        magToBits (prec, relDiff)
                      end
                  | _ => prec
                end
            | NONE =>
                (case #rootNumber spec of
                   SOME eps =>
                     (case evalRatio (SOME eps, t1B, t1InvB) of
                        SOME w1 =>
                          let val diff = ComplexBall.sub wp (w1, eps) in
                            if not (ComplexBall.isFinite diff) then prec
                            else magToBits (prec, complexMagUpper diff)
                          end
                      | NONE =>
                          (case evalRatio (SOME eps, t2B, t2InvB) of
                             SOME w2 =>
                               let val diff = ComplexBall.sub wp (w2, eps) in
                                 if not (ComplexBall.isFinite diff) then prec
                                 else magToBits (prec, complexMagUpper diff)
                               end
                           | NONE => prec))
                 | NONE =>
                     (case (evalRatio (NONE, t1B, t1InvB), evalRatio (NONE, t2B, t2InvB)) of
                        (SOME w1, SOME w2) =>
                          let
                            val diffW = complexMagUpper (ComplexBall.sub wp (w1, w2))
                            val diffNorm = realMagUpper (RealBall.sub wp (ComplexBall.abs wp w1, RealBall.one))
                          in
                            magToBits (prec, Mag.max (diffW, diffNorm))
                          end
                      | _ => prec))
        in
          {residualBits = bits, ok = bits < thresh}
        end
    end

  fun zerosUpTo (l : LFun.t, tMax : Rational.t, prec : int) : RealBall.t list =
    let
      val () = checkPrec ("LFunExt.zerosUpTo", prec)
      val () =
        if Rational.< (tMax, r0) then
          MathError.raiseError (MathError.Domain, "LFunExt.zerosUpTo", "tMax must be >= 0")
        else ()
      val spec = LFun.toSpec l
      val k = #weight spec
      val tMaxBall = RealBall.fromRational prec tMax
      val box : LSeries.domain_box = {
        center = RealBall.fromRational prec (Rational.make (IntInf.fromInt k, z2)),
        halfWidth = RealBall.zero,
        tMax = tMaxBall,
        derivOrder = 1
      }
      val h = LSeries.init prec (spec, box)
      val {value = zs, ...} = LSeries.zeros prec (h, (RealBall.zero, tMaxBall))
    in
      zs
    end
end
