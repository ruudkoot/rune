(* Multiplicative groups `(Z/NZ)^*`, primitive roots, discrete logarithms,
   Coppersmith small-root attack, and Conrey Dirichlet characters with Gauss
   sums and conductor decomposition. *)

structure ZnStar :> ZN_STAR =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val eightI : IntInf.int = IntInf.fromInt 8

  type prim_comp = {
    p : IntInf.int,
    e : int,
    q : IntInf.int,
    gen : IntInf.int,
    order : IntInf.int,
    isTwoFlip : bool,
    isTwoFive : bool
  }

  type group = {
    modulus : IntInf.int,
    abGrp : AbelianGroup.t,
    gens : IntInf.int list,
    primary : prim_comp list,
    primGens : IntInf.int vector,
    primOrders : IntInf.int vector,
    uMat : IntInf.int vector vector,
    uInvMat : IntInf.int vector vector
  }

  type dchar = AbelianGroup.char_elem

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun powMod (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        val (b0, e0) =
          if IntInf.< (exp, zeroI) then
            let
              val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (base, m), m)
            in
              if g <> oneI then
                MathError.raiseError (MathError.DivByZero, "ZnStar.powMod", "non-invertible base")
              else (IntInf.mod (u, m), IntInf.~ exp)
            end
          else (IntInf.mod (base, m), exp)
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m)
                else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (b0, e0, oneI)
      end

  fun invModOpt (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g = oneI then SOME (IntInf.mod (u, m)) else NONE
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    case invModOpt (a, m) of
      SOME v => v
    | NONE => MathError.raiseError (MathError.DivByZero, "ZnStar.invMod", "non-invertible residue")

  (* ---- Primitive roots and element order ---- *)

  fun isPrimRootPrimePower (g : IntInf.int, p : IntInf.int, e : int, phiPFactors : (IntInf.int * int) list) : bool =
    if IntInf.rem (g, p) = zeroI then false
    else
      let
        val pm1 = IntInf.- (p, oneI)
        val okP =
          List.all (fn (q, _) => powMod (g, IntInf.quot (pm1, q), p) <> oneI) phiPFactors
      in
        if not okP then false
        else if e >= 2 then
          let
            val p2 = IntInf.* (p, p)
          in
            powMod (g, pm1, p2) <> oneI
          end
        else true
      end

  fun smallestPrimRootPrimePower (p : IntInf.int, e : int) : IntInf.int =
    if p = twoI then
      if e = 1 then oneI
      else threeI
    else
      let
        val {factors = pm1Factors, ...} = FactorInt.factorInt (IntInf.- (p, oneI))
        val q = powInf (p, e)
        fun search g =
          if isPrimRootPrimePower (g, p, e, pm1Factors) then IntInf.mod (g, q)
          else search (IntInf.+ (g, oneI))
      in
        search twoI
      end

  fun primRoot (n : IntInf.int) : IntInf.int option =
    if IntInf.< (n, oneI) then
      MathError.raiseError (MathError.Domain, "ZnStar.primRoot", "modulus must be >= 1")
    else if n = oneI then SOME zeroI
    else if n = twoI then SOME oneI
    else if n = fourI then SOME threeI
    else
      let
        val {factors, ...} = FactorInt.factorInt n
      in
        case factors of
          [(p, e)] =>
            if p = twoI then NONE
            else SOME (smallestPrimRootPrimePower (p, e))
        | [(p1, e1), (p2, e2)] =>
            if p1 = twoI andalso e1 = 1 andalso p2 <> twoI then
              let
                val {factors = pm1Factors, ...} = FactorInt.factorInt (IntInf.- (p2, oneI))
                (* Smallest odd g primitive mod p2^e2 *)
                fun searchOdd g =
                  if isPrimRootPrimePower (g, p2, e2, pm1Factors) then IntInf.mod (g, n)
                  else searchOdd (IntInf.+ (g, twoI))
              in
                SOME (searchOdd threeI)
              end
            else NONE
        | _ => NONE
      end

  fun elemOrder (a : IntInf.int, n : IntInf.int, orderOpt : (IntInf.int * int) list option) : IntInf.int =
    if IntInf.< (n, oneI) then
      MathError.raiseError (MathError.Domain, "ZnStar.elemOrder", "modulus must be >= 1")
    else if n = oneI then oneI
    else
      let
        val a0 = IntInf.mod (a, n)
      in
        if FactorInt.gcd (a0, n) <> oneI then
          MathError.raiseError (MathError.Domain, "ZnStar.elemOrder", "element is not coprime to modulus")
        else if a0 = oneI then oneI
        else
          let
            val facList =
              case orderOpt of
                SOME fs => fs
              | NONE =>
                  let
                    val {factors = nFacs, ...} = FactorInt.factorInt n
                    val phi =
                      List.foldl (fn ((p, e), acc) => IntInf.* (acc, IntInf.* (IntInf.- (p, oneI), powInf (p, e - 1)))) oneI nFacs
                  in
                    #factors (FactorInt.factorInt phi)
                  end
            val startOrd =
              List.foldl (fn ((p, e), acc) => IntInf.* (acc, powInf (p, e))) oneI facList
            fun reduce (ord, []) = ord
              | reduce (ord, (p, _) :: rest) =
                  let
                    fun divOut cur =
                      let
                        val (q, r) = IntInf.quotRem (cur, p)
                      in
                        if r = zeroI andalso powMod (a0, q, n) = oneI then divOut q
                        else cur
                      end
                  in
                    reduce (divOut ord, rest)
                  end
          in
            reduce (startOrd, facList)
          end
      end

  (* ---- Discrete logarithms: 2^e, prime-power p-adic lifting, BSGS / Pollard rho ---- *)

  fun dlog2Pow (x : IntInf.int, e : int) : int * IntInf.int =
    let
      val q = IntInf.<< (oneI, Word.fromInt e)
      val x0 = IntInf.mod (x, q)
    in
      if e <= 1 then (0, zeroI)
      else if e = 2 then (if x0 = threeI then 1 else 0, zeroI)
      else
        let
          val (eps, xPos) =
            if IntInf.andb (x0, threeI) = threeI then (1, IntInf.mod (IntInf.~ x0, q))
            else (0, x0)
          fun step (j, a, cur, st) =
            if j >= e - 2 then a
            else
              let
                val mask = IntInf.<< (oneI, Word.fromInt (j + 3))
                val curInv = invMod (cur, mask)
                val diff = IntInf.mod (IntInf.* (xPos, curInv), mask)
                val (a', cur') =
                  if diff <> oneI then
                    (IntInf.+ (a, IntInf.<< (oneI, Word.fromInt j)), IntInf.mod (IntInf.* (cur, st), q))
                  else (a, cur)
                val st' = IntInf.mod (IntInf.* (st, st), q)
              in
                step (j + 1, a', cur', st')
              end
        in
          (eps, step (0, zeroI, oneI, fiveI))
        end
    end

  fun bsgsPrimeOrder (x : IntInf.int, g : IntInf.int, p : IntInf.int, ell : IntInf.int) : IntInf.int option =
    let
      val m = IntInf.+ (#1 (MathBits.sqrtInt ell), oneI)
      val mInt = IntInf.toInt m
      (* Build baby-step table (g^j mod p, j) sorted by g^j *)
      fun buildBaby (j, cur, acc) =
        if j >= mInt then acc
        else buildBaby (j + 1, IntInf.mod (IntInf.* (cur, g), p), (cur, j) :: acc)
      val babyRaw = buildBaby (0, oneI, [])
      (* Simple merge sort for deterministic O(m log m) *)
      fun sortPairs [] = []
        | sortPairs [a] = [a]
        | sortPairs xs =
            let
              fun split ([], ls, rs) = (ls, rs)
                | split ([a], ls, rs) = (a :: ls, rs)
                | split (a :: b :: rest, ls, rs) = split (rest, a :: ls, b :: rs)
              fun merge ([], ys) = ys
                | merge (xs, []) = xs
                | merge (x :: xs', y :: ys') =
                    if IntInf.<= (#1 x, #1 y) then x :: merge (xs', y :: ys')
                    else y :: merge (x :: xs', ys')
              val (l, r) = split (xs, [], [])
            in
              merge (sortPairs l, sortPairs r)
            end
      val babyVec = Vector.fromList (sortPairs babyRaw)
      fun bsearch (lo, hi, target) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val (k, v) = Vector.sub (babyVec, mid)
          in
            case IntInf.compare (target, k) of
              LESS => bsearch (lo, mid - 1, target)
            | GREATER => bsearch (mid + 1, hi, target)
            | EQUAL => SOME v
          end
      val gInvM = powMod (invMod (g, p), m, p)
      val nVec = Vector.length babyVec
      fun giant (i, cur) =
        if i > mInt then NONE
        else
          case bsearch (0, nVec - 1, cur) of
            SOME j =>
              let
                val cand = IntInf.+ (IntInf.* (IntInf.fromInt i, m), IntInf.fromInt j)
              in
                if IntInf.< (cand, ell) then SOME cand else NONE
              end
          | NONE => giant (i + 1, IntInf.mod (IntInf.* (cur, gInvM), p))
    in
      giant (0, IntInf.mod (x, p))
    end

  fun rhoPrimeOrder (x : IntInf.int, g : IntInf.int, p : IntInf.int, ell : IntInf.int) : IntInf.int option =
    let
      val maxSteps = #maxIters MathBudget.default
      fun trySeed (seed : int) : IntInf.int option =
        if seed > 8 then NONE
        else
          let
            val a0 = IntInf.mod (IntInf.fromInt (seed * 7 + 1), ell)
            val b0 = IntInf.mod (IntInf.fromInt (seed * 13 + 2), ell)
            val z0 = IntInf.mod (IntInf.* (powMod (g, a0, p), powMod (x, b0, p)), p)
            fun step (z, a, b) =
              case IntInf.toInt (IntInf.rem (z, threeI)) of
                0 =>
                  (IntInf.mod (IntInf.* (z, z), p),
                   IntInf.mod (IntInf.* (twoI, a), ell),
                   IntInf.mod (IntInf.* (twoI, b), ell))
              | 1 =>
                  (IntInf.mod (IntInf.* (z, g), p),
                   IntInf.mod (IntInf.+ (a, oneI), ell),
                   b)
              | _ =>
                  (IntInf.mod (IntInf.* (z, x), p),
                   a,
                   IntInf.mod (IntInf.+ (b, oneI), ell))
            fun loop (z1, a1, b1, z2, a2, b2, steps) =
              if steps > maxSteps then
                MathError.raiseError (MathError.Budget, "ZnStar.dlog", "discrete log exceeded iteration budget")
              else
                let
                  val (z1', a1', b1') = step (z1, a1, b1)
                  val (zt, at, bt) = step (z2, a2, b2)
                  val (z2', a2', b2') = step (zt, at, bt)
                in
                  if z1' = z2' then
                    let
                      val da = IntInf.mod (IntInf.- (a1', a2'), ell)
                      val db = IntInf.mod (IntInf.- (b2', b1'), ell)
                    in
                      if db = zeroI then trySeed (seed + 1)
                      else
                        case invModOpt (db, ell) of
                          SOME invDb =>
                            let
                              val cand = IntInf.mod (IntInf.* (da, invDb), ell)
                            in
                              if powMod (g, cand, p) = x then SOME cand else trySeed (seed + 1)
                            end
                        | NONE => trySeed (seed + 1)
                    end
                  else loop (z1', a1', b1', z2', a2', b2', steps + 1)
                end
          in
            loop (z0, a0, b0, z0, a0, b0, 0)
          end
    in
      trySeed 0
    end

  fun dlogPrimeSubgroup (x : IntInf.int, g : IntInf.int, p : IntInf.int, ell : IntInf.int) : IntInf.int option =
    if ell = oneI then SOME zeroI
    else if x = oneI then SOME zeroI
    else if IntInf.<= (ell, IntInf.fromInt 2500000000) then bsgsPrimeOrder (x, g, p, ell)
    else rhoPrimeOrder (x, g, p, ell)

  fun pohligHellmanModP (x : IntInf.int, g : IntInf.int, p : IntInf.int, ord : IntInf.int, ordFacs : (IntInf.int * int) list)
      : IntInf.int option =
    let
      val rBase = Zn.make ord
      val _ = rBase
      fun solvePrimePower (ell, e) =
        let
          val q = powInf (ell, e)
          val gSub = powMod (g, IntInf.quot (ord, ell), p)
          fun digits (k, curX, acc, ellPow) =
            if k >= e then SOME (acc, q)
            else
              let
                val exp = IntInf.quot (ord, IntInf.* (ellPow, ell))
                val h = powMod (curX, exp, p)
              in
                case dlogPrimeSubgroup (h, gSub, p, ell) of
                  NONE => NONE
                | SOME dk =>
                    let
                      val acc' = IntInf.+ (acc, IntInf.* (dk, ellPow))
                      val gNeg = powMod (invMod (g, p), IntInf.* (dk, ellPow), p)
                      val curX' = IntInf.mod (IntInf.* (curX, gNeg), p)
                    in
                      digits (k + 1, curX', acc', IntInf.* (ellPow, ell))
                    end
              end
        in
          digits (0, x, zeroI, oneI)
        end
      fun loop ([], eqs) =
            (case eqs of
               [] =>
                 if IntInf.mod (x, p) = oneI then SOME zeroI else NONE
             | _ =>
                 (case Zn.chineseList eqs of
                    SOME (_, ans) =>
                      let
                        val a = Zn.lift ans
                      in
                        if powMod (g, a, p) = IntInf.mod (x, p) then SOME a else NONE
                      end
                  | NONE => NONE))
        | loop (pe :: rest, eqs) =
            (case solvePrimePower pe of
               NONE => NONE
             | SOME (rem, q) =>
                 let
                   val rz = Zn.make q
                 in
                   loop (rest, (rz, Zn.ofInt (rz, rem)) :: eqs)
                 end)
    in
      loop (ordFacs, [])
    end

  fun dlogOddPrimePower (x : IntInf.int, b : IntInf.int, p : IntInf.int, e : int, bOrdModPOpt : (IntInf.int * (IntInf.int * int) list) option)
      : (IntInf.int * IntInf.int) option =
    let
      val q = powInf (p, e)
      val x0 = IntInf.mod (x, q)
      val b0 = IntInf.mod (b, q)
      val pm1 = IntInf.- (p, oneI)
      val (ordP, ordPFacs) =
        case bOrdModPOpt of
          SOME (oP, fs) => (oP, fs)
        | NONE =>
            let
              val pm1Facs = #factors (FactorInt.factorInt pm1)
              val oP = elemOrder (b0, p, SOME pm1Facs)
              val oFacs = #factors (FactorInt.factorInt oP)
            in
              (oP, oFacs)
            end
    in
      case pohligHellmanModP (IntInf.mod (x0, p), IntInf.mod (b0, p), p, ordP, ordPFacs) of
        NONE => NONE
      | SOME k0 =>
          if e = 1 then SOME (k0, ordP)
          else
            let
              val gLift = powMod (b0, ordP, q)
              val bNegK0 = powMod (invMod (b0, q), k0, q)
              val y = IntInf.mod (IntInf.* (x0, bNegK0), q)
            in
              if gLift = oneI then
                if y = oneI then SOME (k0, ordP) else NONE
              else
                let
                  val (v0, _) = Option.valOf (MathBits.valuation (IntInf.- (gLift, oneI), p))
                  val t = e - v0
                  val pt = powInf (p, t)
                in
                  if y = oneI then SOME (k0, IntInf.* (ordP, pt))
                  else
                    let
                      val (vy, _) = Option.valOf (MathBits.valuation (IntInf.- (y, oneI), p))
                    in
                      if vy < v0 then NONE
                      else
                        let
                          fun liftStep (k, gk, rem, mAcc, pPow) =
                            if k >= t then
                              if rem = oneI then
                                SOME (IntInf.+ (k0, IntInf.* (ordP, mAcc)), IntInf.* (ordP, pt))
                              else NONE
                            else
                              let
                                val pMod = powInf (p, v0 + k)
                                val uk = IntInf.mod (IntInf.quot (IntInf.- (gk, oneI), pMod), p)
                                val wk = IntInf.mod (IntInf.quot (IntInf.- (rem, oneI), pMod), p)
                                val mk = IntInf.mod (IntInf.* (wk, invMod (uk, p)), p)
                                val mAcc' = IntInf.+ (mAcc, IntInf.* (mk, pPow))
                                val gkNegMk = powMod (invMod (gk, q), mk, q)
                                val rem' = IntInf.mod (IntInf.* (rem, gkNegMk), q)
                                val gk' = powMod (gk, p, q)
                              in
                                liftStep (k + 1, gk', rem', mAcc', IntInf.* (pPow, p))
                              end
                        in
                          liftStep (0, gLift, y, zeroI, oneI)
                        end
                    end
                end
            end
    end

  fun dlogTwoPower (x : IntInf.int, b : IntInf.int, e : int) : (IntInf.int * IntInf.int) option =
    let
      val q = IntInf.<< (oneI, Word.fromInt e)
      val x0 = IntInf.mod (x, q)
      val b0 = IntInf.mod (b, q)
    in
      if e = 1 then SOME (zeroI, oneI)
      else if e = 2 then
        if x0 = oneI then SOME (zeroI, if b0 = oneI then oneI else twoI)
        else if b0 = threeI then SOME (oneI, twoI)
        else NONE
      else
        let
          val (epsX, aX) = dlog2Pow (x0, e)
          val (epsB, aB) = dlog2Pow (b0, e)
          val modA = IntInf.<< (oneI, Word.fromInt (e - 2))
        in
          if epsB = 0 andalso epsX = 1 then NONE
          else
            let
              val gA = FactorInt.gcd (aB, modA)
              val (qX, rX) = IntInf.quotRem (aX, gA)
            in
              if rX <> zeroI then NONE
              else
                let
                  val mRed = IntInf.quot (modA, gA)
                  val bRed = IntInf.quot (aB, gA)
                  val kBase = IntInf.mod (IntInf.* (qX, invMod (bRed, mRed)), mRed)
                in
                  if epsB = 0 then SOME (kBase, mRed)
                  else
                    (* Need k = epsX (mod 2) and k = kBase (mod mRed) *)
                    let
                      val r1 = Zn.make twoI
                      val r2 = Zn.make mRed
                    in
                      case Zn.chinese ((r1, Zn.ofInt (r1, IntInf.fromInt epsX)), (r2, Zn.ofInt (r2, kBase))) of
                        NONE => NONE
                      | SOME (rz, ans) => SOME (Zn.lift ans, Zn.modulus rz)
                    end
                end
            end
        end
    end

  fun dlog (x : IntInf.int, base : IntInf.int, n : IntInf.int, orderOpt : (IntInf.int * int) list option)
      : IntInf.int option =
    if IntInf.< (n, oneI) then
      MathError.raiseError (MathError.Domain, "ZnStar.dlog", "modulus must be >= 1")
    else if n = oneI then SOME zeroI
    else
      let
        val x0 = IntInf.mod (x, n)
        val b0 = IntInf.mod (base, n)
      in
        if x0 = oneI then SOME zeroI
        else if FactorInt.gcd (x0, n) <> oneI orelse FactorInt.gcd (b0, n) <> oneI then NONE
        else if Prime.isPrime n then
          let
            val (ord, ordFacs) =
              case orderOpt of
                SOME fs =>
                  let
                    val oVal = elemOrder (b0, n, SOME fs)
                  in
                    (oVal, #factors (FactorInt.factorInt oVal))
                  end
              | NONE =>
                  let
                    val nm1Facs = #factors (FactorInt.factorInt (IntInf.- (n, oneI)))
                    val oVal = elemOrder (b0, n, SOME nm1Facs)
                  in
                    (oVal, #factors (FactorInt.factorInt oVal))
                  end
          in
            pohligHellmanModP (x0, b0, n, ord, ordFacs)
          end
        else
          let
            val {factors = nFacs, ...} = FactorInt.factorInt n
            fun solveAll ([], eqs) =
                  (case eqs of
                     [] => if x0 = oneI then SOME zeroI else NONE
                   | _ =>
                       (case Zn.chineseList eqs of
                          SOME (_, ans) =>
                            let
                              val a = Zn.lift ans
                            in
                              if powMod (b0, a, n) = x0 then SOME a else NONE
                            end
                        | NONE => NONE))
              | solveAll ((p, e) :: rest, eqs) =
                  let
                    val resOpt =
                      if p = twoI then dlogTwoPower (x0, b0, e)
                      else dlogOddPrimePower (x0, b0, p, e, NONE)
                  in
                    case resOpt of
                      NONE => NONE
                    | SOME (rem, ordModQ) =>
                        let
                          val rz = Zn.make ordModQ
                        in
                          solveAll (rest, (rz, Zn.ofInt (rz, rem)) :: eqs)
                        end
                  end
          in
            solveAll (nFacs, [])
          end
      end

  (* ---- Smith Normal Form for diagonal relations D = diag(po_0, ..., po_{r-1}) ---- *)

  fun diagSNF (poList : IntInf.int list) : IntInf.int list * IntInf.int vector vector * IntInf.int vector vector =
    let
      val r = List.length poList
    in
      if r = 0 then ([], Vector.fromList [], Vector.fromList [])
      else
        let
          val m = Array.tabulate (r, fn i => Array.tabulate (r, fn j => if i = j then List.nth (poList, i) else zeroI))
          val u = Array.tabulate (r, fn i => Array.tabulate (r, fn j => if i = j then oneI else zeroI))
          val uInv = Array.tabulate (r, fn i => Array.tabulate (r, fn j => if i = j then oneI else zeroI))
          fun get (arr, i, j) = Array.sub (Array.sub (arr, i), j)
          fun set (arr, i, j, v) = Array.update (Array.sub (arr, i), j, v)
          fun swapRows (arr, i, j) =
            if i = j then ()
            else
              let
                val tmp = Array.sub (arr, i)
              in
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, tmp)
              end
          fun swapCols (arr, i, j) =
            if i = j then ()
            else
              let
                fun go k =
                  if k >= r then ()
                  else
                    let
                      val tmp = get (arr, k, i)
                    in
                      set (arr, k, i, get (arr, k, j));
                      set (arr, k, j, tmp);
                      go (k + 1)
                    end
              in
                go 0
              end
          fun addRow (arr, dst, src, q) =
            let
              fun go k =
                if k >= r then ()
                else (set (arr, dst, k, IntInf.+ (get (arr, dst, k), IntInf.* (q, get (arr, src, k)))); go (k + 1))
            in
              go 0
            end
          fun addCol (arr, dst, src, q) =
            let
              fun go k =
                if k >= r then ()
                else (set (arr, k, dst, IntInf.+ (get (arr, k, dst), IntInf.* (q, get (arr, k, src)))); go (k + 1))
            in
              go 0
            end
          fun negRow (arr, i) =
            let
              fun go k = if k >= r then () else (set (arr, i, k, IntInf.~ (get (arr, i, k))); go (k + 1))
            in
              go 0
            end
          fun negCol (arr, j) =
            let
              fun go k = if k >= r then () else (set (arr, k, j, IntInf.~ (get (arr, k, j))); go (k + 1))
            in
              go 0
            end
          fun rowOpAdd (dst, src, q) =
            (addRow (m, dst, src, q);
             addRow (u, dst, src, q);
             addCol (uInv, src, dst, IntInf.~ q))
          fun rowOpSwap (i, j) =
            if i = j then ()
            else
              (swapRows (m, i, j);
               swapRows (u, i, j);
               swapCols (uInv, i, j))
          fun rowOpNeg i = (negRow (m, i); negRow (u, i); negCol (uInv, i))
          fun colOpAdd (dst, src, q) = addCol (m, dst, src, q)
          fun colOpSwap (i, j) = swapCols (m, i, j)
          fun colOpNeg j = negCol (m, j)

          (* Standard row/col Bezout SNF on pivot s..r-1 *)
          fun snfStep s =
            if s >= r then ()
            else
              let
                fun findMinNonzero () =
                  let
                    fun loop (i, j, best) =
                      if i >= r then best
                      else if j >= r then loop (i + 1, s, best)
                      else
                        let
                          val v = IntInf.abs (get (m, i, j))
                          val best' =
                            if v = zeroI then best
                            else
                              case best of
                                NONE => SOME (v, i, j)
                              | SOME (bv, _, _) => if IntInf.< (v, bv) then SOME (v, i, j) else best
                        in
                          loop (i, j + 1, best')
                        end
                  in
                    loop (s, s, NONE)
                  end
                fun pivotLoop () =
                  case findMinNonzero () of
                    NONE => ()
                  | SOME (_, pi, pj) =>
                      let
                        val () = rowOpSwap (s, pi)
                        val () = colOpSwap (s, pj)
                        val () = if IntInf.< (get (m, s, s), zeroI) then rowOpNeg s else ()
                        val piv = get (m, s, s)
                        fun elimRows (i, changed) =
                          if i >= r then changed
                          else
                            let
                              val v = get (m, i, s)
                            in
                              if v = zeroI then elimRows (i + 1, changed)
                              else
                                let
                                  val q = IntInf.quot (v, piv)
                                  val () = rowOpAdd (i, s, IntInf.~ q)
                                in
                                  elimRows (i + 1, true)
                                end
                            end
                        val cR = elimRows (s + 1, false)
                      in
                        if cR then pivotLoop ()
                        else
                          let
                            fun elimCols (j, changed) =
                              if j >= r then changed
                              else
                                let
                                  val v = get (m, s, j)
                                in
                                  if v = zeroI then elimCols (j + 1, changed)
                                  else
                                    let
                                      val q = IntInf.quot (v, piv)
                                      val () = colOpAdd (j, s, IntInf.~ q)
                                    in
                                      elimCols (j + 1, true)
                                    end
                                end
                            val cC = elimCols (s + 1, false)
                          in
                            if cC then pivotLoop ()
                            else
                              (* Check divisibility of submatrix by piv *)
                              let
                                fun findNonDiv (i, j) =
                                  if i >= r then NONE
                                  else if j >= r then findNonDiv (i + 1, s + 1)
                                  else if IntInf.rem (get (m, i, j), piv) <> zeroI then SOME i
                                  else findNonDiv (i, j + 1)
                              in
                                case findNonDiv (s + 1, s + 1) of
                                  SOME badI => (rowOpAdd (s, badI, oneI); pivotLoop ())
                                | NONE => ()
                              end
                          end
                      end
              in
                pivotLoop ();
                snfStep (s + 1)
              end
          val () = snfStep 0
          (* Collect indices where diagonal d_i > 1, sorted descending (reverse of ascending SNF) *)
          fun collectIdx (i, acc) =
            if i < 0 then acc
            else
              let
                val d = get (m, i, i)
              in
                if IntInf.> (d, oneI) then collectIdx (i - 1, i :: acc)
                else collectIdx (i - 1, acc)
              end
          (* Descending order: largest diagonal first *)
          val idxs = List.rev (collectIdx (r - 1, []))
          val cyc = List.map (fn i => get (m, i, i)) idxs
          val uRows =
            Vector.fromList
              (List.map
                 (fn i =>
                   let
                     val di = get (m, i, i)
                   in
                     Vector.tabulate (r, fn j => IntInf.mod (get (u, i, j), di))
                   end)
                 idxs)
          val uInvCols =
            Vector.fromList
              (List.map
                 (fn i =>
                   Vector.tabulate (r, fn j =>
                     let
                       val pj = List.nth (poList, j)
                     in
                       IntInf.mod (get (uInv, j, i), pj)
                     end))
                 idxs)
        in
          (cyc, uRows, uInvCols)
        end
    end

  (* ---- Group construction & accessors ---- *)

  fun init (n : IntInf.int) : group =
    if IntInf.< (n, oneI) then
      MathError.raiseError (MathError.Domain, "ZnStar.init", "modulus must be >= 1")
    else if n <= twoI then
      {modulus = n,
       abGrp = AbelianGroup.fromCyc [],
       gens = [],
       primary = [],
       primGens = Vector.fromList [],
       primOrders = Vector.fromList [],
       uMat = Vector.fromList [],
       uInvMat = Vector.fromList []}
    else
      let
        val {factors, ...} = FactorInt.factorInt n
        fun makeComps ((p, e), acc) =
          let
            val q = powInf (p, e)
          in
            if p = twoI then
              if e = 1 then acc
              else if e = 2 then
                {p = p, e = e, q = q, gen = threeI, order = twoI, isTwoFlip = true, isTwoFive = false} :: acc
              else
                let
                  val ord5 = IntInf.<< (oneI, Word.fromInt (e - 2))
                  val flipC = {p = p, e = e, q = q, gen = IntInf.- (q, oneI), order = twoI, isTwoFlip = true, isTwoFive = false}
                  val fiveC = {p = p, e = e, q = q, gen = fiveI, order = ord5, isTwoFlip = false, isTwoFive = true}
                in
                  fiveC :: flipC :: acc
                end
            else
              let
                val g = smallestPrimRootPrimePower (p, e)
                val ord = IntInf.* (IntInf.- (p, oneI), powInf (p, e - 1))
              in
                {p = p, e = e, q = q, gen = g, order = ord, isTwoFlip = false, isTwoFive = false} :: acc
              end
          end
        val comps = List.rev (List.foldl makeComps [] factors)
        fun liftPrimaryGen (c : prim_comp) : IntInf.int =
          let
            val q = #q c
            val other = IntInf.quot (n, q)
            val rQ = Zn.make q
            val rOther = Zn.make other
          in
            if other = oneI then #gen c
            else
              case Zn.chinese ((rQ, Zn.ofInt (rQ, #gen c)), (rOther, Zn.one rOther)) of
                SOME (_, ans) => Zn.lift ans
              | NONE => #gen c
          end
        val primGensList = List.map liftPrimaryGen comps
        val primOrdersList = List.map #order comps
        val (cycList, uMat, uInvMat) = diagSNF primOrdersList
        val primGens = Vector.fromList primGensList
        val primOrders = Vector.fromList primOrdersList
        val r = Vector.length primGens
        fun buildGen (col : IntInf.int vector) : IntInf.int =
          let
            fun go (j, acc) =
              if j >= r then acc
              else
                let
                  val exp = Vector.sub (col, j)
                  val pg = Vector.sub (primGens, j)
                in
                  go (j + 1, IntInf.mod (IntInf.* (acc, powMod (pg, exp, n)), n))
                end
          in
            go (0, oneI)
          end
        val gensList = List.tabulate (Vector.length uInvMat, fn i => buildGen (Vector.sub (uInvMat, i)))
      in
        {modulus = n,
         abGrp = AbelianGroup.fromCyc cycList,
         gens = gensList,
         primary = comps,
         primGens = primGens,
         primOrders = primOrders,
         uMat = uMat,
         uInvMat = uInvMat}
      end

  fun modulus (g : group) : IntInf.int = #modulus g
  fun abelianGroup (g : group) : AbelianGroup.t = #abGrp g
  fun gens (g : group) : IntInf.int list = #gens g

  fun conreyLog (g : group, m : IntInf.int) : IntInf.int list =
    let
      val n = #modulus g
    in
      if FactorInt.gcd (m, n) <> oneI then
        MathError.raiseError (MathError.Domain, "ZnStar.conreyLog", "m is not coprime to modulus")
      else
        let
          val m0 = IntInf.mod (m, n)
          fun logForComps [] = []
            | logForComps (c :: rest) =
                if #isTwoFlip c then
                  let
                    val (eps, a) = dlog2Pow (m0, #e c)
                  in
                    case rest of
                      c2 :: rest2 =>
                        if #isTwoFive c2 then
                          IntInf.fromInt eps :: a :: logForComps rest2
                        else IntInf.fromInt eps :: logForComps rest
                    | [] => [IntInf.fromInt eps]
                  end
                else
                  let
                    val pm1Facs = #factors (FactorInt.factorInt (IntInf.- (#p c, oneI)))
                    val ordP = IntInf.- (#p c, oneI)
                    val ordPFacs = pm1Facs
                  in
                    case dlogOddPrimePower (m0, #gen c, #p c, #e c, SOME (ordP, ordPFacs)) of
                      SOME (k, _) => IntInf.mod (k, #order c) :: logForComps rest
                    | NONE => zeroI :: logForComps rest
                  end
        in
          logForComps (#primary g)
        end
    end

  fun snfCoords (g : group, x : IntInf.int) : IntInf.int list =
    let
      val xLogs = Vector.fromList (conreyLog (g, x))
      val cycVec = Vector.fromList (AbelianGroup.cyc (#abGrp g))
      val r = Vector.length xLogs
      val k = Vector.length cycVec
      fun row i =
        let
          val uRow = Vector.sub (#uMat g, i)
          val di = Vector.sub (cycVec, i)
          fun sum (j, acc) =
            if j >= r then IntInf.mod (acc, di)
            else sum (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (uRow, j), Vector.sub (xLogs, j))))
        in
          sum (0, zeroI)
        end
    in
      List.tabulate (k, row)
    end

  fun subgroupGenerators (g : group, sub : AbelianGroup.subgroup) : IntInf.int list =
    let
      val n = #modulus g
      val genVec = Vector.fromList (#gens g)
      val rank = Vector.length genVec
      val cols = #hnfCols sub
      fun prodCol (col : IntInf.int vector) : IntInf.int =
        if Vector.length col <> rank then
          MathError.raiseError (MathError.DimensionMismatch, "ZnStar.subgroupGenerators", "subgroup rank mismatch")
        else
          let
            fun go (i, acc) =
              if i >= rank then acc
              else
                let
                  val e = Vector.sub (col, i)
                  val gi = Vector.sub (genVec, i)
                in
                  go (i + 1, IntInf.mod (IntInf.* (acc, powMod (gi, e, n)), n))
                end
          in
            go (0, oneI)
          end
      val raw = Vector.foldr (fn (col, acc) => prodCol col :: acc) [] cols
      fun dedup ([], seen) = List.rev seen
        | dedup (x :: xs, seen) =
            if x = oneI orelse List.exists (fn y => y = x) seen then dedup (xs, seen)
            else dedup (xs, x :: seen)
    in
      dedup (raw, [])
    end

  (* ---- Coppersmith small-root method with exact integer de Weger LLL ---- *)

  local
    fun lllReduce (rowsIn : IntInf.int array array) : IntInf.int array array =
      let
        val n = Array.length rowsIn
      in
        if n <= 1 then rowsIn
        else
          let
            val m = Array.length (Array.sub (rowsIn, 0))
            val b = Array.tabulate (n, fn i => Array.tabulate (m, fn j => Array.sub (Array.sub (rowsIn, i), j)))
            val d = Array.array (n + 1, oneI)
            val lam = Array.tabulate (n, fn _ => Array.array (n, zeroI))
            fun dot (r1, r2) =
              let
                val a1 = Array.sub (b, r1)
                val a2 = Array.sub (b, r2)
                fun go (j, acc) =
                  if j >= m then acc
                  else go (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (a1, j), Array.sub (a2, j))))
              in
                go (0, zeroI)
              end
            fun initGS i =
              if i >= n then ()
              else
                let
                  fun loopJ j =
                    if j > i then ()
                    else
                      let
                        val u0 = dot (i, j)
                        fun loopK (k, u) =
                          if k >= j then u
                          else
                            let
                              val u' =
                                IntInf.quot
                                  (IntInf.-
                                     (IntInf.* (Array.sub (d, k + 1), u),
                                      IntInf.* (Array.sub (Array.sub (lam, i), k),
                                                Array.sub (Array.sub (lam, j), k))),
                                   Array.sub (d, k))
                            in
                              loopK (k + 1, u')
                            end
                        val uFinal = loopK (0, u0)
                      in
                        if j < i then Array.update (Array.sub (lam, i), j, uFinal)
                        else Array.update (d, i + 1, if uFinal = zeroI then oneI else uFinal);
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  initGS (i + 1)
                end
            val () = initGS 0
            fun roundDiv (num : IntInf.int, den : IntInf.int) : IntInf.int =
              let
                val s = IntInf.>= (num, zeroI)
                val a = IntInf.abs num
                val q = IntInf.quot (IntInf.+ (IntInf.* (twoI, a), den), IntInf.* (twoI, den))
              in
                if s then q else IntInf.~ q
              end
            fun redi (k, l) =
              let
                val lkl = Array.sub (Array.sub (lam, k), l)
                val dl1 = Array.sub (d, l + 1)
              in
                if IntInf.> (IntInf.* (twoI, IntInf.abs lkl), dl1) then
                  let
                    val q = roundDiv (lkl, dl1)
                    val bk = Array.sub (b, k)
                    val bl = Array.sub (b, l)
                    fun subVec j =
                      if j >= m then ()
                      else
                        (Array.update (bk, j, IntInf.- (Array.sub (bk, j), IntInf.* (q, Array.sub (bl, j))));
                         subVec (j + 1))
                    val () = subVec 0
                    val () = Array.update (Array.sub (lam, k), l, IntInf.- (lkl, IntInf.* (q, dl1)))
                    fun subLam j =
                      if j >= l then ()
                      else
                        let
                          val lkj = Array.sub (Array.sub (lam, k), j)
                          val llj = Array.sub (Array.sub (lam, l), j)
                        in
                          Array.update (Array.sub (lam, k), j, IntInf.- (lkj, IntInf.* (q, llj)));
                          subLam (j + 1)
                        end
                  in
                    subLam 0
                  end
                else ()
              end
            fun swapg k =
              let
                val tmpRow = Array.sub (b, k)
                val () = Array.update (b, k, Array.sub (b, k - 1))
                val () = Array.update (b, k - 1, tmpRow)
                fun swapL j =
                  if j >= k - 1 then ()
                  else
                    let
                      val tmp = Array.sub (Array.sub (lam, k), j)
                    in
                      Array.update (Array.sub (lam, k), j, Array.sub (Array.sub (lam, k - 1), j));
                      Array.update (Array.sub (lam, k - 1), j, tmp);
                      swapL (j + 1)
                    end
                val () = swapL 0
                val mu = Array.sub (Array.sub (lam, k), k - 1)
                val dk = Array.sub (d, k)
                val dkm1 = Array.sub (d, k - 1)
                val dkp1 = Array.sub (d, k + 1)
                val bigB = IntInf.quot (IntInf.+ (IntInf.* (dkm1, dkp1), IntInf.* (mu, mu)), dk)
                fun updI i =
                  if i >= n then ()
                  else
                    let
                      val ti = Array.sub (Array.sub (lam, i), k)
                      val lim1 = Array.sub (Array.sub (lam, i), k - 1)
                      val newLik = IntInf.quot (IntInf.- (IntInf.* (dkp1, lim1), IntInf.* (mu, ti)), dk)
                      val newLikm1 = IntInf.quot (IntInf.+ (IntInf.* (mu, lim1), IntInf.* (dkm1, ti)), dk)
                    in
                      Array.update (Array.sub (lam, i), k, newLik);
                      Array.update (Array.sub (lam, i), k - 1, newLikm1);
                      updI (i + 1)
                    end
              in
                updI (k + 1);
                Array.update (d, k, if bigB = zeroI then oneI else bigB)
              end
            fun lllLoop (k, iters) =
              if k >= n then ()
              else if iters > #maxIters MathBudget.default then ()
              else
                let
                  val () = redi (k, k - 1)
                  val mu = Array.sub (Array.sub (lam, k), k - 1)
                  val dk = Array.sub (d, k)
                  val lhs = IntInf.* (fourI, IntInf.+ (IntInf.* (Array.sub (d, k + 1), Array.sub (d, k - 1)), IntInf.* (mu, mu)))
                  val rhs = IntInf.* (threeI, IntInf.* (dk, dk))
                in
                  if IntInf.< (lhs, rhs) then
                    (swapg k;
                     lllLoop (Int.max (1, k - 1), iters + 1))
                  else
                    let
                      fun redRest l =
                        if l < 0 then ()
                        else (redi (k, l); redRest (l - 1))
                    in
                      redRest (k - 2);
                      lllLoop (k + 1, iters + 1)
                    end
                end
          in
            lllLoop (1, 0);
            b
          end
      end

    fun evalPolyZ (cs : IntInf.int list, x : IntInf.int) : IntInf.int =
      List.foldr (fn (c, acc) => IntInf.+ (c, IntInf.* (x, acc))) zeroI cs

    fun polyMulZ (a : IntInf.int list, b : IntInf.int list) : IntInf.int list =
      let
        val la = List.length a
        val lb = List.length b
      in
        if la = 0 orelse lb = 0 then []
        else
          let
            val res = Array.array (la + lb - 1, zeroI)
            val bv = Vector.fromList b
            fun loopA ([], _) = ()
              | loopA (ca :: cas, ia) =
                  let
                    fun loopB jb =
                      if jb >= lb then ()
                      else
                        (Array.update
                           (res, ia + jb,
                            IntInf.+ (Array.sub (res, ia + jb), IntInf.* (ca, Vector.sub (bv, jb))));
                         loopB (jb + 1))
                  in
                    if ca <> zeroI then loopB 0 else ();
                    loopA (cas, ia + 1)
                  end
          in
            loopA (a, 0);
            Array.foldr (op ::) [] res
          end
      end

    fun trimPoly [] = []
      | trimPoly xs =
          let
            fun dropTrailing [] = []
              | dropTrailing (y :: ys) = if y = zeroI then dropTrailing ys else List.rev (y :: ys)
          in
            dropTrailing (List.rev xs)
          end

    fun findIntRootsInBound (hCoeffs : IntInf.int list, xBound : IntInf.int) : IntInf.int list =
      let
        val cs = trimPoly hCoeffs
      in
        if List.length cs <= 1 then []
        else
          let
            fun stripZero (k, []) = (k, [])
              | stripZero (k, c :: rest) = if c = zeroI then stripZero (true, rest) else (k, c :: rest)
            val (hasZero, nz) = stripZero (false, cs)
            val roots0 = if hasZero then [zeroI] else []
            val rootsFromBall =
              if List.length nz <= 1 then []
              else
                let
                  val ratCs = List.map Rational.fromIntInf nz
                  val balls = BallCalc.isolateRealPolyRoots 64 ratCs
                  val opts = BallCalc.defaultRootOpts
                  fun checkBallClean b =
                    let
                      val bRef =
                        case BallCalc.refinePolyRootReal opts (ratCs, b) of
                          BallCalc.UniqueRoot r => r
                        | BallCalc.Uncertified r => r
                        | BallCalc.NoRoot => b
                    in
                      case RealBall.roundInt bRef of
                        SOME r => if evalPolyZ (nz, r) = zeroI then [r] else []
                      | NONE =>
                          let
                            val lo = BigFloat.floor (RealBall.lower 64 bRef)
                            val hi = BigFloat.ceil (RealBall.upper 64 bRef)
                            fun scan (r, acc) =
                              if IntInf.> (r, hi) orelse IntInf.> (IntInf.- (r, lo), IntInf.fromInt 16) then acc
                              else if evalPolyZ (nz, r) = zeroI then scan (IntInf.+ (r, oneI), r :: acc)
                              else scan (IntInf.+ (r, oneI), acc)
                          in
                            scan (lo, [])
                          end
                    end
                in
                  List.concat (List.map checkBallClean balls)
                end
            val all = roots0 @ rootsFromBall
          in
            List.filter (fn r => IntInf.<= (IntInf.abs r, xBound)) all
          end
      end
  in
    fun coppersmith ({polyCoeffs, modulus = n, xBound, betaOpt} :
                      {polyCoeffs : IntInf.int vector, modulus : IntInf.int, xBound : IntInf.int, betaOpt : Rational.t option})
        : IntInf.int list =
      if IntInf.<= (n, zeroI) then
        MathError.raiseError (MathError.Domain, "ZnStar.coppersmith", "modulus must be > 0")
      else if IntInf.< (xBound, zeroI) then
        MathError.raiseError (MathError.Domain, "ZnStar.coppersmith", "xBound must be >= 0")
      else if n = oneI then []
      else
        let
          val beta =
            case betaOpt of
              NONE => Rational.one
            | SOME b => b
          val () =
            if Rational.<= (beta, Rational.zero) orelse Rational.> (beta, Rational.one) then
              MathError.raiseError (MathError.Domain, "ZnStar.coppersmith", "beta must lie in (0, 1]")
            else ()
          val bNum = IntInf.toInt (Rational.num beta)
          val bDen = IntInf.toInt (Rational.den beta)
          fun meetsBeta (b : IntInf.int) : bool =
            if beta = Rational.one then b = n
            else IntInf.>= (powInf (b, bDen), powInf (n, bNum))
          val rawList = trimPoly (Vector.foldr (op ::) [] polyCoeffs)
          val rawMod = trimPoly (List.map (fn c => IntInf.mod (c, n)) rawList)
        in
          case rawMod of
            [] =>
              MathError.raiseError (MathError.Domain, "ZnStar.coppersmith", "polynomial is zero modulo N")
          | [_] =>
              MathError.raiseError (MathError.Domain, "ZnStar.coppersmith", "polynomial must have degree >= 1 modulo N")
          | _ =>
              if xBound = zeroI then
                let
                  val c0 = hd rawMod
                  val b = if c0 = zeroI then n else FactorInt.gcd (c0, n)
                in
                  if meetsBeta b then [zeroI] else []
                end
              else
                let
                  fun reduceMod (curN, curPoly) =
                    let
                      val pMod = trimPoly (List.map (fn c => IntInf.mod (c, curN)) curPoly)
                    in
                      case pMod of
                        [] =>
                          MathError.raiseError
                            (MathError.Domain, "ZnStar.coppersmith",
                             "polynomial reduces to zero modulo reduced modulus")
                      | [_] =>
                          MathError.raiseError
                            (MathError.Domain, "ZnStar.coppersmith",
                             "polynomial reduces to constant modulo reduced modulus")
                      | _ =>
                          let
                            val lc = List.last pMod
                            val g = FactorInt.gcd (lc, curN)
                          in
                            if g = oneI then
                              let
                                val invL = invMod (lc, curN)
                              in
                                (curN, List.map (fn c => IntInf.mod (IntInf.* (c, invL), curN)) pMod)
                              end
                            else
                              let
                                val nextN = IntInf.quot (curN, g)
                              in
                                if nextN = oneI orelse not (meetsBeta nextN) then
                                  MathError.raiseError
                                    (MathError.Domain, "ZnStar.coppersmith",
                                     "leading coefficient shares too large a factor with modulus")
                                else reduceMod (nextN, pMod)
                              end
                          end
                    end
                  val (nEff, fMonic) = reduceMod (n, rawMod)
                  val dEff = List.length fMonic - 1
                  (* Choose Coppersmith shift parameters (m, t) *)
                  val nBits = Real.fromInt (MathBits.bitLength nEff)
                  val xBits = Real.fromInt (MathBits.bitLength xBound)
                  val betaReal = Rational.toReal beta
                  fun chooseM m =
                    if m >= 10 then m
                    else
                      let
                        val t = Real.floor (Real.fromInt (m * dEff) * (1.0 / betaReal - 1.0)) + 1
                        val dim = m * dEff + Int.max (0, t)
                        val lhs =
                          Real.fromInt (dEff * m * (m + 1)) * 0.5 * nBits
                          + Real.fromInt (dim * (dim - 1)) * 0.5 * xBits
                          + Real.fromInt (dim * dim) * 0.25
                        val rhs = Real.fromInt (dim * m) * betaReal * nBits
                      in
                        if lhs < rhs orelse dim >= 32 then m else chooseM (m + 1)
                      end
                  val mParam = chooseM 1
                  val tParam =
                    if betaReal >= 0.999999 then dEff
                    else Int.max (1, Real.floor (Real.fromInt (mParam * dEff) * (1.0 / betaReal - 1.0)) + 1)
                  val dim = Int.min (36, mParam * dEff + tParam)
                  (* Precompute powers fMonic^0 .. fMonic^mParam *)
                  val fPows =
                    let
                      fun build (i, cur, acc) =
                        if i > mParam then Vector.fromList (List.rev acc)
                        else build (i + 1, polyMulZ (cur, fMonic), cur :: acc)
                    in
                      build (0, [oneI], [])
                    end
                  (* Precompute powers X^0 .. X^(dim-1) and N^0 .. N^mParam *)
                  val xPows =
                    let
                      fun build (i, cur, acc) =
                        if i >= dim then Vector.fromList (List.rev acc)
                        else build (i + 1, IntInf.* (cur, xBound), cur :: acc)
                    in
                      build (0, oneI, [])
                    end
                  val nPows =
                    let
                      fun build (i, cur, acc) =
                        if i > mParam then Vector.fromList (List.rev acc)
                        else build (i + 1, IntInf.* (cur, nEff), cur :: acc)
                    in
                      build (0, oneI, [])
                    end
                  val rows = Array.tabulate (dim, fn _ => Array.array (dim, zeroI))
                  fun fillRows (rowIdx, i, j) =
                    if rowIdx >= dim then ()
                    else if i < mParam andalso j >= dEff then fillRows (rowIdx, i + 1, 0)
                    else
                      let
                        val poly = Vector.sub (fPows, i)
                        val nMul = Vector.sub (nPows, mParam - i)
                        val rArr = Array.sub (rows, rowIdx)
                        fun setCoeffs ([], _) = ()
                          | setCoeffs (c :: cs, degIdx) =
                              let
                                val col = degIdx + j
                              in
                                if col < dim then
                                  Array.update (rArr, col, IntInf.* (IntInf.* (c, nMul), Vector.sub (xPows, col)))
                                else ();
                                setCoeffs (cs, degIdx + 1)
                              end
                      in
                        setCoeffs (poly, 0);
                        fillRows (rowIdx + 1, i, j + 1)
                      end
                  val () = fillRows (0, 0, 0)
                  val reduced = lllReduce rows
                  fun extractPoly rIdx =
                    let
                      val rArr = Array.sub (reduced, rIdx)
                    in
                      List.tabulate (dim, fn k => IntInf.quot (Array.sub (rArr, k), Vector.sub (xPows, k)))
                    end
                  fun isValidRoot (r : IntInf.int) : bool =
                    let
                      val v = evalPolyZ (rawList, r)
                      val b = if v = zeroI then n else FactorInt.gcd (v, n)
                    in
                      meetsBeta b
                    end
                  fun collectFromRows (rIdx, acc) =
                    if rIdx >= Int.min (dim, 4) then acc
                    else
                      let
                        val h = extractPoly rIdx
                        val cands = findIntRootsInBound (h, xBound)
                        val good = List.filter isValidRoot cands
                      in
                        collectFromRows (rIdx + 1, good @ acc)
                      end
                  val found = collectFromRows (0, [])
                  fun sortDedup [] = []
                    | sortDedup (x :: xs) =
                        let
                          val (lt, gt) = List.partition (fn y => IntInf.< (y, x)) (List.filter (fn y => y <> x) xs)
                        in
                          sortDedup lt @ [x] @ sortDedup gt
                        end
                in
                  sortDedup found
                end
        end
  end

  (* ---- Dirichlet characters and Conrey numbering ---- *)

  fun charFromVec (g : group, exps : IntInf.int list) : dchar =
    let
      val cycs = AbelianGroup.cyc (#abGrp g)
    in
      if List.length exps <> List.length cycs then
        MathError.raiseError (MathError.DimensionMismatch, "ZnStar.charFromVec", "exponent vector length mismatch")
      else
        ListPair.map (fn (e, d) => IntInf.mod (e, d)) (exps, cycs)
    end

  fun charExps (g : group, chi : dchar) : IntInf.int list =
    let
      val cycs = AbelianGroup.cyc (#abGrp g)
    in
      if List.length chi <> List.length cycs then
        MathError.raiseError (MathError.DimensionMismatch, "ZnStar.charExps", "character rank mismatch")
      else
        ListPair.map (fn (e, d) => IntInf.mod (e, d)) (chi, cycs)
    end

  fun conreyFromLog (g : group, logs : IntInf.int list) : IntInf.int =
    let
      val n = #modulus g
      val r = Vector.length (#primGens g)
    in
      if List.length logs <> r then
        MathError.raiseError (MathError.DimensionMismatch, "ZnStar.conreyFromLog", "Conrey log length mismatch")
      else if n <= twoI then oneI
      else
        let
          fun go (_, [], acc) = if acc = zeroI then oneI else acc
            | go (j, l :: ls, acc) =
                let
                  val pg = Vector.sub (#primGens g, j)
                  val po = Vector.sub (#primOrders g, j)
                  val lj = IntInf.mod (l, po)
                in
                  go (j + 1, ls, IntInf.mod (IntInf.* (acc, powMod (pg, lj, n)), n))
                end
        in
          go (0, logs, oneI)
        end
    end

  fun conreyChar (g : group, m : IntInf.int) : dchar =
    let
      val logs = Vector.fromList (conreyLog (g, m))
      val r = Vector.length logs
      val cycs = AbelianGroup.cyc (#abGrp g)
      fun computeCoord (i, di) =
        let
          val col = Vector.sub (#uInvMat g, i)
          (* chi_m(g_i) = sum_j (log_j(m) * Uinv_{j, i} / po_j) mod 1 = c_i / d_i *)
          fun sumQ (j, acc) =
            if j >= r then acc
            else
              let
                val num = IntInf.* (Vector.sub (logs, j), Vector.sub (col, j))
                val den = Vector.sub (#primOrders g, j)
              in
                sumQ (j + 1, Rational.+ (acc, Rational.make (num, den)))
              end
          val qVal = Rational.* (sumQ (0, Rational.zero), Rational.fromIntInf di)
        in
          IntInf.mod (Rational.num qVal, di)
        end
      fun mapIdx (_, []) = []
        | mapIdx (i, d :: ds) = computeCoord (i, d) :: mapIdx (i + 1, ds)
    in
      mapIdx (0, cycs)
    end

  fun conreyExp (g : group, chi : dchar) : IntInf.int =
    let
      val n = #modulus g
      val cycs = AbelianGroup.cyc (#abGrp g)
    in
      if List.length chi <> List.length cycs then
        MathError.raiseError (MathError.DimensionMismatch, "ZnStar.conreyExp", "character rank mismatch")
      else if n = oneI then oneI
      else
        let
          val chiVec = Vector.fromList chi
          val cycVec = Vector.fromList cycs
          val k = Vector.length cycVec
          val r = Vector.length (#primGens g)
          fun computeLog j =
            let
              val poj = Vector.sub (#primOrders g, j)
              fun sumQ (i, acc) =
                if i >= k then acc
                else
                  let
                    val uij = Vector.sub (Vector.sub (#uMat g, i), j)
                    val ci = Vector.sub (chiVec, i)
                    val di = Vector.sub (cycVec, i)
                  in
                    sumQ (i + 1, Rational.+ (acc, Rational.make (IntInf.* (uij, ci), di)))
                  end
              val qVal = Rational.* (sumQ (0, Rational.zero), Rational.fromIntInf poj)
            in
              IntInf.mod (Rational.num qVal, poj)
            end
          fun buildM (j, acc) =
            if j >= r then acc
            else
              let
                val lj = computeLog j
                val pg = Vector.sub (#primGens g, j)
              in
                buildM (j + 1, IntInf.mod (IntInf.* (acc, powMod (pg, lj, n)), n))
              end
          val res = buildM (0, oneI)
        in
          if res = zeroI then oneI else res
        end
    end

  fun conreyConductor (g : group, m : IntInf.int) : IntInf.int =
    let
      val logs = conreyLog (g, m)
      fun condForComps ([], []) = oneI
        | condForComps (c :: rest, l :: lrest) =
            if #isTwoFlip c then
              let
                val e = #e c
              in
                if e = 2 then
                  let
                    val f2 = if l = zeroI then oneI else fourI
                  in
                    IntInf.* (f2, condForComps (rest, lrest))
                  end
                else
                  case (rest, lrest) of
                    (c2 :: rest2, a :: lrest2) =>
                      if #isTwoFive c2 then
                        let
                          val f2 =
                            if a = zeroI then
                              if l = zeroI then oneI else fourI
                            else
                              let
                                val (v, _) = Option.valOf (MathBits.valuation (a, twoI))
                                val k = e - v
                              in
                                IntInf.<< (oneI, Word.fromInt k)
                              end
                        in
                          IntInf.* (f2, condForComps (rest2, lrest2))
                        end
                      else condForComps (rest, lrest)
                  | _ => oneI
              end
            else
              let
                val p = #p c
                val e = #e c
                val fp =
                  if l = zeroI then oneI
                  else
                    let
                      val (v, _) = Option.valOf (MathBits.valuation (l, p))
                      val vCap = Int.min (v, e - 1)
                    in
                      powInf (p, e - vCap)
                    end
              in
                IntInf.* (fp, condForComps (rest, lrest))
              end
        | condForComps _ = oneI
    in
      condForComps (#primary g, logs)
    end

  fun charConductor (g : group, chi : dchar) : IntInf.int =
    conreyConductor (g, conreyExp (g, chi))

  fun charEvalRat (g : group, chi : dchar, x : IntInf.int) : Rational.t =
    if FactorInt.gcd (x, #modulus g) <> oneI then
      MathError.raiseError (MathError.Domain, "ZnStar.charEvalRat", "x is not coprime to modulus")
    else
      AbelianGroup.charEvalRational (#abGrp g, chi, snfCoords (g, x))

  fun charToPrimitive (g : group, chi : dchar) : group * dchar =
    let
      val n = #modulus g
      val f = charConductor (g, chi)
      val g0 = init f
      val other = IntInf.quot (n, f)
      val rF = Zn.make f
      fun liftToModN h =
        if other = oneI then h
        else
          let
            (* Find x = h (mod f) and gcd(x, other) = 1: make x = 1 mod p for primes p | other, p \nmid f *)
            val {factors = otherFacs, ...} = FactorInt.factorInt other
            val coprimeParts =
              List.filter (fn (p, _) => IntInf.rem (f, p) <> zeroI) otherFacs
            val mCoprime =
              List.foldl (fn ((p, e), acc) => IntInf.* (acc, powInf (p, e))) oneI coprimeParts
          in
            if mCoprime = oneI then h
            else
              let
                val rC = Zn.make mCoprime
              in
                case Zn.chinese ((rF, Zn.ofInt (rF, h)), (rC, Zn.one rC)) of
                  SOME (_, ans) => Zn.lift ans
                | NONE => h
              end
          end
      val cycs0 = AbelianGroup.cyc (#abGrp g0)
      val gens0 = #gens g0
      val chi0 =
        ListPair.map
          (fn (gen0, d0) =>
            let
              val r = charEvalRat (g, chi, liftToModN gen0)
              val q = Rational.* (r, Rational.fromIntInf d0)
            in
              IntInf.mod (Rational.num q, d0)
            end)
          (gens0, cycs0)
    in
      (g0, chi0)
    end

  fun charInduce (g : group, chi : dchar, newMod : IntInf.int) : group * dchar =
    let
      val n = #modulus g
    in
      if IntInf.<= (newMod, zeroI) orelse IntInf.rem (newMod, n) <> zeroI then
        MathError.raiseError (MathError.Domain, "ZnStar.charInduce", "modulus must divide newMod")
      else
        let
          val gNew = init newMod
          val cycsNew = AbelianGroup.cyc (#abGrp gNew)
          val gensNew = #gens gNew
          val chiNew =
            ListPair.map
              (fn (genNew, dNew) =>
                let
                  val r = charEvalRat (g, chi, IntInf.mod (genNew, n))
                  val q = Rational.* (r, Rational.fromIntInf dNew)
                in
                  IntInf.mod (Rational.num q, dNew)
                end)
              (gensNew, cycsNew)
        in
          (gNew, chiNew)
        end
    end

  fun charDecompose (g : group, chi : dchar, q : IntInf.int) : dchar * dchar =
    let
      val n = #modulus g
    in
      if IntInf.<= (q, zeroI) orelse IntInf.rem (n, q) <> zeroI then
        MathError.raiseError (MathError.Domain, "ZnStar.charDecompose", "q must divide modulus")
      else
        let
          val m = conreyExp (g, chi)
          val logs = conreyLog (g, m)
          fun splitLogs ([], [], lQ, lCop) = (List.rev lQ, List.rev lCop)
            | splitLogs (c :: rest, l :: lrest, lQ, lCop) =
                if IntInf.rem (q, #p c) = zeroI then
                  splitLogs (rest, lrest, l :: lQ, zeroI :: lCop)
                else
                  splitLogs (rest, lrest, zeroI :: lQ, l :: lCop)
            | splitLogs _ = ([], [])
          val (logsQ, logsCop) = splitLogs (#primary g, logs, [], [])
          fun expFromLogs ls =
            let
              fun go ([], [], acc) = acc
                | go (pg :: pgs, l :: lrest, acc) =
                    go (pgs, lrest, IntInf.mod (IntInf.* (acc, powMod (pg, l, n)), n))
                | go _ = oneI
              val pgList = Vector.foldr (op ::) [] (#primGens g)
            in
              go (pgList, ls, oneI)
            end
          val mQ = expFromLogs logsQ
          val mCop = expFromLogs logsCop
        in
          (conreyChar (g, mQ), conreyChar (g, mCop))
        end
    end

  fun charIsOdd (g : group, chi : dchar) : bool =
    let
      val n = #modulus g
    in
      if n <= twoI then false
      else
        let
          val r = charEvalRat (g, chi, IntInf.- (n, oneI))
        in
          r = Rational.make (oneI, twoI)
        end
    end

  fun charToKronecker (g : group, chi : dchar) : IntInf.int option =
    let
      val ord = AbelianGroup.charOrder (#abGrp g, chi)
    in
      if IntInf.> (ord, twoI) then NONE
      else
        let
          val f = charConductor (g, chi)
          val d = if charIsOdd (g, chi) then IntInf.~ f else f
        in
          SOME d
        end
    end

  fun charEval (prec : int) (g : group, chi : dchar, x : IntInf.int) : ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ZnStar.charEval", "prec must be >= 1")
    else
      let
        val n = #modulus g
      in
        if FactorInt.gcd (x, n) <> oneI then ComplexBall.zero
        else if n <= twoI then ComplexBall.one
        else
          let
            val r = charEvalRat (g, chi, x)
            val twoR = Rational.* (Rational.fromInt 2, r)
            val wp = prec + 16
            val (s, c) = RealElem.sinCosPi wp (RealBall.fromRational wp twoR)
          in
            ComplexBall.rect (c, s)
          end
      end

  fun charGauss (prec : int) (g : group, chi : dchar, a : IntInf.int) : ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ZnStar.charGauss", "prec must be >= 1")
    else
      let
        val n = #modulus g
        val wp = prec + 24
        val a0 = IntInf.mod (a, n)
        val f = charConductor (g, chi)
      in
        if f = oneI then
          (* Ramanujan sum c_n(a) = mu(n/d) * phi(n) / phi(n/d) where d = gcd(n, a) *)
          let
            val d = FactorInt.gcd (n, a0)
            val nOverD = IntInf.quot (n, d)
            val mu = ArithFn.moebius nOverD
          in
            if mu = 0 then ComplexBall.zero
            else
              let
                val valI = IntInf.* (IntInf.fromInt mu, IntInf.quot (ArithFn.eulerPhi n, ArithFn.eulerPhi nOverD))
              in
                ComplexBall.fromIntInf valI
              end
          end
        else if n = f andalso a0 = zeroI then
          ComplexBall.zero
        else
          (* Split by prime powers of N using CRT multiplicativity of Gauss sums *)
          let
            val m = conreyExp (g, chi)
            val {factors = nFacs, ...} = FactorInt.factorInt n
            fun gaussPrimePower (p, e) =
              let
                val q = powInf (p, e)
                val other = IntInf.quot (n, q)
                val mQ = IntInf.mod (m, q)
                val gQ = init q
                val chiQ = conreyChar (gQ, mQ)
                val fQ = charConductor (gQ, chiQ)
                val chiOtherVal =
                  if other = oneI then ComplexBall.one
                  else charEval wp (gQ, chiQ, IntInf.mod (other, q))
                val aq = IntInf.mod (a0, q)
                val localSum =
                  if fQ = oneI then
                    let
                      val d = FactorInt.gcd (q, aq)
                      val qd = IntInf.quot (q, d)
                      val mu = ArithFn.moebius qd
                    in
                      if mu = 0 then ComplexBall.zero
                      else ComplexBall.fromIntInf (IntInf.* (IntInf.fromInt mu, IntInf.quot (ArithFn.eulerPhi q, ArithFn.eulerPhi qd)))
                    end
                  else if fQ < q then
                    let
                      val ratio = IntInf.quot (q, fQ)
                    in
                      if IntInf.rem (aq, ratio) <> zeroI then ComplexBall.zero
                      else
                        let
                          val gF = init fQ
                          val (gPrim, chiPrim) = charToPrimitive (gQ, chiQ)
                          val _ = gF
                          val aRed = IntInf.quot (aq, ratio)
                        in
                          ComplexBall.scale wp (RealBall.fromIntInf ratio, charGauss wp (gPrim, chiPrim, aRed))
                        end
                    end
                  else
                    (* Primitive mod q = p^e *)
                    if IntInf.rem (aq, p) = zeroI then ComplexBall.zero
                    else if IntInf.> (q, IntInf.fromInt (#maxIters MathBudget.default)) then
                      MathError.raiseError (MathError.Budget, "ZnStar.charGauss", "modulus too large for Gauss sum")
                    else
                      let
                        val qInt = IntInf.toInt q
                        val pInt = IntInf.toInt p
                        fun sumLoop (x, acc) =
                          if x >= qInt then acc
                          else if x mod pInt = 0 then sumLoop (x + 1, acc)
                          else
                            let
                              val xI = IntInf.fromInt x
                              val cx = charEval wp (gQ, chiQ, xI)
                              val ang = Rational.make (IntInf.* (twoI, IntInf.mod (IntInf.* (aq, xI), q)), q)
                              val (s, c) = RealElem.sinCosPi wp (RealBall.fromRational wp ang)
                              val expTerm = ComplexBall.rect (c, s)
                              val term = ComplexBall.mul wp (cx, expTerm)
                            in
                              sumLoop (x + 1, ComplexBall.add wp (acc, term))
                            end
                      in
                        sumLoop (1, ComplexBall.zero)
                      end
              in
                ComplexBall.mul wp (chiOtherVal, localSum)
              end
            fun prodAll ([], acc) = acc
              | prodAll (pe :: rest, acc) =
                  let
                    val term = gaussPrimePower pe
                  in
                    if ComplexBall.isZero term then ComplexBall.zero
                    else prodAll (rest, ComplexBall.mul wp (acc, term))
                  end
          in
            prodAll (nFacs, ComplexBall.one)
          end
      end

  fun charMul (g : group, c1 : dchar, c2 : dchar) : dchar =
    AbelianGroup.charMul (#abGrp g, c1, c2)

  fun charDiv (g : group, c1 : dchar, c2 : dchar) : dchar =
    AbelianGroup.charDiv (#abGrp g, c1, c2)

  fun charConj (g : group, c : dchar) : dchar =
    AbelianGroup.charConj (#abGrp g, c)

  fun charPow (g : group, c : dchar, k : IntInf.int) : dchar =
    AbelianGroup.charPow (#abGrp g, c, k)

  fun charOrder (g : group, c : dchar) : IntInf.int =
    AbelianGroup.charOrder (#abGrp g, c)

  fun charKer (g : group, c : dchar) : AbelianGroup.subgroup =
    AbelianGroup.charKer (#abGrp g, c)

  fun charGalois (g : group, c : dchar) : dchar list =
    AbelianGroup.charGalois (#abGrp g, c)
end
