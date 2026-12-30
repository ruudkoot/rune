(* Fieker-Kluners arbitrary-degree Stauduhar Galois group computation (`H40`)
   over `Q`, algebraic number fields `K`, and rational function fields `Q(t)`
   and `F_q(t)`, returning exact 1-based right-action `PermGroup.t` handles.

   Implements: GALOIS_FK *)
structure GaloisFk :> GALOIS_FK =
struct
  structure E = MathError
  structure R = Rational
  structure PG = PermGroup
  structure PB = PermBacktrack
  structure PS = PermSubgroups
  structure GD = GroupDb
  structure FF = FiniteField
  structure PE = PadicExt

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type subfield_entry = {
    degree : int,
    poly : IntPoly.t,
    embedding : RatPoly.t,
    blockSystem : int list list,
    fixingSubgroup : PermGroup.t
  }

  type nf_galois_result = {
    group : PermGroup.t,
    degree : int,
    order : IntInf.int,
    transitiveId : (int * int) option,
    name : string,
    frobenius : Perm.t
  }

  type funfield_galois_result = {
    group : PermGroup.t,
    degree : int,
    order : IntInf.int,
    transitiveId : (int * int) option,
    name : string,
    basePoint : IntInf.int
  }

  val defaultBudget : budget = GroupBudget.default
  val strict16MiB : budget = GroupBudget.strict16MiB

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small integer, sorting, and permutation helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun powMod (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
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
        go (IntInf.mod (base, m), exp, oneI)
      end

  fun invModOpt (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m) in
      if g = oneI then SOME (IntInf.mod (u, m)) else NONE
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    case invModOpt (a, m) of
      SOME v => v
    | NONE => E.raiseError (E.DivByZero, "GaloisFk.invMod", "non-invertible residue")

  fun balancedMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = IntInf.mod (a, m)
      val half = IntInf.quot (m, twoI)
    in
      if IntInf.> (r, half) then IntInf.- (r, m) else r
    end

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (x :: xt, y :: yt) =
            if cmp (x, y) = GREATER then y :: merge (x :: xt, yt)
            else x :: merge (xt, y :: yt)
      fun ms [] = []
        | ms [a] = [a]
        | ms l = let val (a, b) = split l in merge (ms a, ms b) end
    in
      ms xs
    end

  fun cmpIntList ([], []) = EQUAL
    | cmpIntList ([], _) = LESS
    | cmpIntList (_, []) = GREATER
    | cmpIntList (a :: at, b :: bt) =
        case Int.compare (a, b) of
          EQUAL => cmpIntList (at, bt)
        | c => c

  fun cmpIntInfVec (u : IntInf.int vector, v : IntInf.int vector) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      fun go i =
        if i >= lu then EQUAL
        else
          case IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | c => c
    in
      case Int.compare (lu, lv) of
        EQUAL => go 0
      | c => c
    end

  fun dedupSorted (eq : 'a * 'a -> bool) (xs : 'a list) : 'a list =
    case xs of
      [] => []
    | [x] => [x]
    | x :: y :: rest =>
        if eq (x, y) then dedupSorted eq (y :: rest)
        else x :: dedupSorted eq (y :: rest)

  fun cycleTypeOfPerm (p : Perm.t) : int list =
    sortBy Int.compare (List.map List.length (Perm.cycles p))

  fun orderOfCycleType (ct : int list) : IntInf.int =
    List.foldl (fn (d, acc) => FactorInt.lcm (acc, IntInf.fromInt d)) oneI ct

  fun signOfCycleType (ct : int list) : int =
    List.foldl (fn (d, acc) => if (d - 1) mod 2 = 1 then ~acc else acc) 1 ct

  fun lcmInt (a : int, b : int) : int =
    IntInf.toInt (FactorInt.lcm (IntInf.fromInt a, IntInf.fromInt b))

  fun isSquareInt (n : IntInf.int) : bool =
    if IntInf.< (n, zeroI) then false
    else Option.isSome (MathBits.isSquare n)

  fun ceilLogBase (p : IntInf.int, bound : IntInf.int) : int =
    if IntInf.<= (bound, oneI) then 1
    else
      let
        fun go (k, acc) =
          if IntInf.> (acc, bound) then k
          else go (k + 1, IntInf.* (acc, p))
      in
        go (1, p)
      end

  fun hasOddGen (g : PG.t) : bool =
    List.exists (fn p => Perm.sign p < 0) (PG.generators g)

  (* Intersect G with A_n in O(|gens|^2) via Schreier's lemma (index 2). *)
  fun intersectAlt (bdg : budget, g : PG.t) : PG.t =
    let
      val n = PG.degree g
      val gens = PG.generators g
      val (evens, odds) = List.partition (fn p => Perm.sign p > 0) gens
    in
      case odds of
        [] => g
      | u :: restOdds =>
          let
            val uInv = Perm.inv u
            val u2 = Perm.compose (u, u)
            val conjEvens = List.map (fn e => Perm.compose (Perm.compose (u, e), uInv)) evens
            val oddProds =
              List.concat (List.map (fn v =>
                [Perm.compose (u, v), Perm.compose (v, u), Perm.compose (uInv, v)]) restOdds)
            val newGens = evens @ (u2 :: conjEvens) @ oddProds
          in
            PG.fromGens bdg (n, newGens)
          end
    end

  (* Build exact relabeled wreath product S_b wr G_top for blocks B_1, ..., B_m. *)
  fun wreathOnBlocks (bdg : budget, n : int, blocks : int list list, gTop : PG.t) : PG.t =
    let
      val bVec = Vector.fromList blocks
      val m = Vector.length bVec
      val b = case blocks of [] => 0 | b0 :: _ => List.length b0
      (* Generators of S_b on each block B_j *)
      val baseGens =
        List.concat (List.tabulate (m, fn j =>
          let val blk = Vector.sub (bVec, j) in
            if b <= 1 then []
            else if b = 2 then [Perm.fromCycles (n, [blk])]
            else
              let
                val a0 = List.nth (blk, 0)
                val a1 = List.nth (blk, 1)
              in
                [Perm.fromCycles (n, [[a0, a1]]), Perm.fromCycles (n, [blk])]
              end
          end))
      (* Lift each generator of gTop to permute blocks preserving within-block index *)
      val topGens =
        List.map (fn tg =>
          let
            val imgs = Array.tabulate (n, fn i => i + 1)
            fun fillBlk j =
              if j >= m then ()
              else
                let
                  val src = Vector.sub (bVec, j)
                  val dst = Vector.sub (bVec, Perm.apply (tg, j + 1) - 1)
                  fun pairUp ([], _) = ()
                    | pairUp (_, []) = ()
                    | pairUp (s :: st, d :: dt) = (Array.update (imgs, s - 1, d); pairUp (st, dt))
                in
                  pairUp (src, dst);
                  fillBlk (j + 1)
                end
            val () = fillBlk 0
          in
            Perm.fromImages (Array.vector imgs)
          end) (PG.generators gTop)
    in
      PG.fromGens bdg (n, baseGens @ topGens)
    end

  (* Build exact relabeled wreath product L_sub wr G_top for constituent L_sub <= S_b. *)
  fun customWreathOnBlocks (bdg : budget, n : int, blocks : int list list,
                            lSub : PG.t, gTop : PG.t) : PG.t =
    let
      val bVec = Vector.fromList blocks
      val m = Vector.length bVec
      val lGens = PG.generators lSub
      val baseGens =
        List.concat (List.tabulate (m, fn j =>
          let
            val blkVec = Vector.fromList (Vector.sub (bVec, j))
            val b = Vector.length blkVec
          in
            List.map (fn lg =>
              let
                val imgs = Array.tabulate (n, fn i => i + 1)
                fun go k =
                  if k >= b then ()
                  else
                    let
                      val pt = Vector.sub (blkVec, k)
                      val imgPt = Vector.sub (blkVec, Perm.apply (lg, k + 1) - 1)
                    in
                      Array.update (imgs, pt - 1, imgPt);
                      go (k + 1)
                    end
                val () = go 0
              in
                Perm.fromImages (Array.vector imgs)
              end) lGens
          end))
      val topGens =
        List.map (fn tg =>
          let
            val imgs = Array.tabulate (n, fn i => i + 1)
            fun fillBlk j =
              if j >= m then ()
              else
                let
                  val src = Vector.sub (bVec, j)
                  val dst = Vector.sub (bVec, Perm.apply (tg, j + 1) - 1)
                  fun pairUp ([], _) = ()
                    | pairUp (_, []) = ()
                    | pairUp (s :: st, d :: dt) = (Array.update (imgs, s - 1, d); pairUp (st, dt))
                in
                  pairUp (src, dst);
                  fillBlk (j + 1)
                end
            val () = fillBlk 0
          in
            Perm.fromImages (Array.vector imgs)
          end) (PG.generators gTop)
    in
      PG.fromGens bdg (n, baseGens @ topGens)
    end

  (* ---- Unramified p-adic ring (Z / p^k Z)[t] / (h(t)) ---- *)

  type ur_ctx = {
    p : IntInf.int,
    degL : int,
    hPoly : IntInf.int vector, (* length L, monic h(t) = t^L + sum_{i=0}^{L-1} h_i t^i *)
    prec : int,
    modulus : IntInf.int       (* p^prec *)
  }

  type ur_elt = IntInf.int vector (* length degL *)

  fun makeUrCtx (p : IntInf.int, hPolyInt : IntPoly.t, prec : int) : ur_ctx =
    let
      val degL = IntPoly.degree hPolyInt
      val m = powInf (p, prec)
      val hVec = Vector.tabulate (degL, fn i => IntInf.mod (IntPoly.coeff (hPolyInt, i), m))
    in
      {p = p, degL = degL, hPoly = hVec, prec = prec, modulus = m}
    end

  fun urZero (ctx : ur_ctx) : ur_elt =
    Vector.tabulate (#degL ctx, fn _ => zeroI)

  fun urOne (ctx : ur_ctx) : ur_elt =
    Vector.tabulate (#degL ctx, fn i => if i = 0 then oneI else zeroI)

  fun urFromInt (ctx : ur_ctx, c : IntInf.int) : ur_elt =
    let val cm = IntInf.mod (c, #modulus ctx) in
      Vector.tabulate (#degL ctx, fn i => if i = 0 then cm else zeroI)
    end

  fun urReduce (ctx : ur_ctx, a : ur_elt) : ur_elt =
    let val m = #modulus ctx in
      Vector.map (fn c => IntInf.mod (c, m)) a
    end

  fun urIsZero (a : ur_elt) : bool =
    Vector.all (fn c => c = zeroI) a

  fun urEqual (a : ur_elt, b : ur_elt) : bool =
    cmpIntInfVec (a, b) = EQUAL

  fun urIsBase (a : ur_elt) : bool =
    let
      val l = Vector.length a
      fun go i = if i >= l then true else Vector.sub (a, i) = zeroI andalso go (i + 1)
    in
      go 1
    end

  fun urAdd (ctx : ur_ctx, a : ur_elt, b : ur_elt) : ur_elt =
    let val m = #modulus ctx in
      Vector.tabulate (#degL ctx, fn i =>
        IntInf.mod (IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)), m))
    end

  fun urSub (ctx : ur_ctx, a : ur_elt, b : ur_elt) : ur_elt =
    let val m = #modulus ctx in
      Vector.tabulate (#degL ctx, fn i =>
        IntInf.mod (IntInf.- (Vector.sub (a, i), Vector.sub (b, i)), m))
    end

  fun urNeg (ctx : ur_ctx, a : ur_elt) : ur_elt =
    let val m = #modulus ctx in
      Vector.map (fn c => if c = zeroI then zeroI else IntInf.- (m, c)) a
    end

  fun urScale (ctx : ur_ctx, s : IntInf.int, a : ur_elt) : ur_elt =
    let val m = #modulus ctx
        val sm = IntInf.mod (s, m)
    in
      Vector.map (fn c => IntInf.mod (IntInf.* (sm, c), m)) a
    end

  fun urMul (ctx : ur_ctx, a : ur_elt, b : ur_elt) : ur_elt =
    let
      val l = #degL ctx
      val m = #modulus ctx
    in
      if l = 1 then
        Vector.fromList [IntInf.mod (IntInf.* (Vector.sub (a, 0), Vector.sub (b, 0)), m)]
      else
        let
          val h = #hPoly ctx
          val prod = Array.array (2 * l, zeroI)
          fun outer i =
            if i >= l then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= l then ()
                  else
                    let val idx = i + j in
                      Array.update (prod, idx,
                        IntInf.+ (Array.sub (prod, idx), IntInf.* (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if ai <> zeroI then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
          fun red d =
            if d < l then ()
            else
              let val cd = IntInf.mod (Array.sub (prod, d), m) in
                if cd = zeroI then red (d - 1)
                else
                  let
                    val sh = d - l
                    fun subJ j =
                      if j >= l then ()
                      else
                        (Array.update (prod, sh + j,
                           IntInf.- (Array.sub (prod, sh + j), IntInf.* (cd, Vector.sub (h, j))));
                         subJ (j + 1))
                  in
                    subJ 0;
                    Array.update (prod, d, zeroI);
                    red (d - 1)
                  end
              end
          val () = red (2 * l - 2)
        in
          Vector.tabulate (l, fn i => IntInf.mod (Array.sub (prod, i), m))
        end
    end

  fun urPow (ctx : ur_ctx, a : ur_elt, e : int) : ur_elt =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then urMul (ctx, acc, base) else acc
          in go (urMul (ctx, base, base), k div 2, acc') end
    in
      go (a, e, urOne ctx)
    end

  (* Invert a unit in (Z/p^k Z)[t]/(h) via F_{p^L} inverse + Newton doubling *)
  fun urInv (ctx : ur_ctx, ff : FF.field, a : ur_elt) : ur_elt =
    let
      val p = #p ctx
      val l = #degL ctx
    in
      if l = 1 then
        Vector.fromList [invMod (Vector.sub (a, 0), #modulus ctx)]
      else
        let
          val aBar = FF.fromCoeffs (ff, Vector.map (fn c => IntInf.mod (c, p)) a)
          val invBar = FF.inv (ff, aBar)
          val inv0Coeffs = FF.toCoeffs (ff, invBar)
          val inv0 = Vector.tabulate (l, fn i =>
            if i < Vector.length inv0Coeffs then Vector.sub (inv0Coeffs, i) else zeroI)
          val targetPrec = #prec ctx
          val hPolyInt =
            IntPoly.fromCoeffs (Vector.tabulate (l + 1, fn i =>
              if i < l then Vector.sub (#hPoly ctx, i) else oneI))
          fun lift (curPrec, x) =
            if curPrec >= targetPrec then urReduce (ctx, x)
            else
              let
                val nextPrec = Int.min (2 * curPrec, targetPrec)
                val cNext = makeUrCtx (p, hPolyInt, nextPrec)
                val ax = urMul (cNext, urReduce (cNext, a), x)
                val twoMinusAx = urSub (cNext, urFromInt (cNext, twoI), ax)
                val xNext = urMul (cNext, x, twoMinusAx)
              in
                lift (nextPrec, xNext)
              end
        in
          lift (1, inv0)
        end
    end

  fun urEvalIntPoly (ctx : ur_ctx, poly : IntPoly.t, x : ur_elt) : ur_elt =
    let
      val d = IntPoly.degree poly
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = urFromInt (ctx, IntPoly.coeff (poly, i))
            val next = urAdd (ctx, urMul (ctx, acc, x), ci)
          in
            go (i - 1, next)
          end
    in
      if d < 0 then urZero ctx else go (d, urZero ctx)
    end

  (* Quadratic Newton-Hensel lifting of simple roots from F_{p^L} to prec digits *)
  fun liftSimpleRoots (p : IntInf.int, hPolyInt : IntPoly.t, ff : FF.field,
                       fPoly : IntPoly.t, rootsBar : ur_elt vector, targetPrec : int) : ur_elt vector =
    let
      val fDeriv = IntPoly.deriv fPoly
      fun liftOne (r0 : ur_elt) : ur_elt =
        let
          fun go (curPrec, r) =
            if curPrec >= targetPrec then
              urReduce (makeUrCtx (p, hPolyInt, targetPrec), r)
            else
              let
                val nextPrec = Int.min (2 * curPrec, targetPrec)
                val ctx = makeUrCtx (p, hPolyInt, nextPrec)
                val rRed = urReduce (ctx, r)
                val fv = urEvalIntPoly (ctx, fPoly, rRed)
                val dfv = urEvalIntPoly (ctx, fDeriv, rRed)
                val invDf = urInv (ctx, ff, dfv)
                val step = urMul (ctx, fv, invDf)
                val rNext = urSub (ctx, rRed, step)
              in
                go (nextPrec, rNext)
              end
        in
          go (1, r0)
        end
    in
      Vector.map liftOne rootsBar
    end

  (* ---- Frobenius cycle-type sampler & Jordan primitivity check ---- *)

  fun factorDegreesModP (p : IntInf.int, poly : IntPoly.t) : int list =
    let
      val ff = FF.init (p, 1)
      val ffCtx = FF.finiteFieldCtx ff
      val coeffs = IntPoly.toCoeffs poly
      val fPoly = Vector.map (fn c => FF.ofInt (ff, c)) coeffs
      val fMon = PolyCtx.makeMonic (#field ffCtx) fPoly
      val ddf = PolyCtx.factorDdf ffCtx fMon
      val degs =
        List.concat (List.map (fn (h, d) =>
          let val cnt = PolyCtx.degree h div d in
            List.tabulate (cnt, fn _ => d)
          end) ddf)
    in
      sortBy Int.compare degs
    end

  fun sampleFrobenius (poly : IntPoly.t, disc : IntInf.int, maxPrimes : int)
      : {cycleTypes : int list list,
         minOrderDiv : IntInf.int,
         bestPrime : IntInf.int,
         bestL : int} =
    let
      val n = IntPoly.degree poly
      val isEv = isSquareInt disc
      val startDiv = if isEv then IntInf.fromInt n else FactorInt.lcm (IntInf.fromInt n, twoI)
      fun loop (p, seen, cts, ordDiv, bestP, bestL) =
        if seen >= maxPrimes then
          {cycleTypes = dedupSorted (fn (a, b) => cmpIntList (a, b) = EQUAL)
                          (sortBy cmpIntList cts),
           minOrderDiv = ordDiv,
           bestPrime = bestP,
           bestL = bestL}
        else if IntInf.rem (disc, p) = zeroI then
          loop (Prime.nextPrime (IntInf.+ (p, oneI)), seen, cts, ordDiv, bestP, bestL)
        else
          let
            val degs = factorDegreesModP (p, poly)
            val lVal = List.foldl (fn (d, acc) => lcmInt (acc, d)) 1 degs
            val ordDiv' = FactorInt.lcm (ordDiv, orderOfCycleType degs)
            (* For n >= 6, prefer 2 <= L <= 4 (cuts LLL modulus digits by L and activates Frobenius
               coset filtering and precision-1 F_p screening!) over L = 1. *)
            fun lScore lv =
              if n >= 6 then
                if lv = 3 then 1
                else if lv = 2 then 2
                else if lv = 4 then 3
                else if lv = 1 then 4
                else lv + 2
              else lv
            val sNew = lScore lVal
            val sOld = if bestL = 0 then 1000000 else lScore bestL
            val better =
              bestL = 0 orelse
              sNew < sOld orelse
              (sNew = sOld andalso IntInf.< (bestP, IntInf.fromInt 5) andalso IntInf.>= (p, IntInf.fromInt 5))
            val (bp', bl') = if better then (p, lVal) else (bestP, bestL)
          in
            loop (Prime.nextPrime (IntInf.+ (p, oneI)), seen + 1, degs :: cts, ordDiv', bp', bl')
          end
    in
      loop (IntInf.fromInt 3, 0, [], startDiv, IntInf.fromInt 3, 0)
    end

  (* Jordan's Theorem (1873): primitive G <= S_n containing a q-cycle for prime q <= n - 3
     must contain A_n. A cycle type yields a q-cycle iff exactly one entry equals q and no
     other entry is divisible by q. *)
  fun jordanTriggersAn (n : int, cycleTypes : int list list) : bool =
    if n < 5 then false
    else
      let
        fun ctHasPrimeQCycle (ct : int list) : bool =
          let
            fun checkEntry q =
              if q < 2 orelse q > n - 3 orelse not (Prime.isPrime (IntInf.fromInt q)) then false
              else
                let
                  val divCount = List.length (List.filter (fn c => c mod q = 0) ct)
                  val eqCount = List.length (List.filter (fn c => c = q) ct)
                in
                  divCount = 1 andalso eqCount = 1
                end
          in
            List.exists checkEntry ct
          end
      in
        List.exists ctHasPrimeQCycle cycleTypes
      end

  (* Lagrange block-size obstruction: if a prime q > max(b, n/b) divides some Frobenius cycle
     length, then Gal(f) cannot preserve any block system of block size b. *)
  fun allowedBlockSizes (n : int, cycleTypes : int list list) : int list =
    let
      val maxPrimeDiv =
        List.foldl (fn (ct, acc) =>
          List.foldl (fn (c, acc2) =>
            if c <= 1 then acc2
            else
              let val facs = #factors (FactorInt.factorInt (IntInf.fromInt c)) in
                List.foldl (fn ((q, _), m) => Int.max (m, IntInf.toInt q)) acc2 facs
              end) acc ct) 1 cycleTypes
      fun divs b =
        if b >= n then []
        else if n mod b = 0 then
          let val m = n div b in
            if maxPrimeDiv > Int.max (b, m) then divs (b + 1)
            else b :: divs (b + 1)
          end
        else divs (b + 1)
    in
      divs 2
    end

  (* ---- Root setup in unramified Q_{p^L} with exact Frobenius permutation ---- *)

  type local_setup = {
    p : IntInf.int,
    degL : int,
    ext : PE.ext,
    hPolyInt : IntPoly.t,
    ff : FF.field,
    rootsBar : ur_elt vector,
    frobPerm : Perm.t
  }

  fun initLocalSetup (poly : IntPoly.t, p : IntInf.int, degL : int, initPrec : int) : local_setup =
    let
      val n = IntPoly.degree poly
      val ext = PE.unramified (p, degL, PE.FreePrec initPrec)
      val hPolyInt = PE.unramPoly ext
      val ff = PE.residueField ext
      val ffCtx = FF.finiteFieldCtx ff
      val fOverFF = Vector.map (fn c => FF.ofInt (ff, c)) (IntPoly.toCoeffs poly)
      val rootsMult = PolyCtx.rootsFiniteField ffCtx fOverFF
      val rawRoots = List.map #1 rootsMult
      val () =
        if List.length rawRoots <> n then
          E.raiseError (E.Precision, "GaloisFk.initLocalSetup",
            "expected n distinct roots in unramified extension")
        else ()
      fun ffToUr (e : FF.elt) : ur_elt =
        let val cs = FF.toCoeffs (ff, e) in
          Vector.tabulate (degL, fn i => if i < Vector.length cs then Vector.sub (cs, i) else zeroI)
        end
      val urRootsSorted =
        Vector.fromList (sortBy cmpIntInfVec (List.map ffToUr rawRoots))
      val ffRootsSorted =
        Vector.map (fn u => FF.fromCoeffs (ff, u)) urRootsSorted
      (* Frobenius permutation: r_i^p = r_{i^sigma_p} *)
      val frobImgs =
        Vector.tabulate (n, fn i =>
          let
            val rp = FF.frobenius (ff, Vector.sub (ffRootsSorted, i), 1)
            fun find j =
              if j >= n then
                E.raiseError (E.Domain, "GaloisFk.initLocalSetup", "Frobenius image missing")
              else if Vector.sub (ffRootsSorted, j) = rp then j + 1
              else find (j + 1)
          in
            find 0
          end)
      val frobPerm = Perm.fromImages frobImgs
    in
      {p = p, degL = degL, ext = ext, hPolyInt = hPolyInt, ff = ff,
       rootsBar = urRootsSorted, frobPerm = frobPerm}
    end

  fun urToPadicExt (setup : local_setup, prec : int, u : ur_elt) : PE.elt =
    PE.fromTowerCoeffs (#ext setup, Vector.fromList [u], prec)

  (* ---- Sharp root bound (Fujiwara/Graeffe) and modular lattice kernel ---- *)

  fun cauchyRootBound (poly : IntPoly.t) : IntInf.int =
    let
      val d = IntPoly.degree poly
      fun go (i, mx) =
        if i >= d then IntInf.+ (oneI, mx)
        else
          let val c = IntInf.abs (IntPoly.coeff (poly, i)) in
            go (i + 1, if IntInf.> (c, mx) then c else mx)
          end
    in
      go (0, zeroI)
    end

  fun sharpRootBound (poly : IntPoly.t) : IntInf.int =
    let
      val b = PolyFactor.rootsBound 64 (RatPoly.fromIntPoly poly)
      val up = BigFloat.toReal (BigFloat.ToPosInf, RealBall.mid b) +
               Mag.toReal (RealBall.rad b)
    in
      if not (Real.isFinite up) orelse up > 1.0e15 then cauchyRootBound poly
      else
        let val r = IntInf.fromInt (Real.ceil up) in
          if IntInf.< (r, oneI) then oneI else r
        end
    end

  (* Exact upper-triangular HNF of an n x n lattice containing modPk * Z^n,
     keeping every entry in [0, modPk) via Hafner-McCurley modular reduction. *)
  fun hnfModPk (n : int, initRows : IntInf.int vector list, modPk : IntInf.int)
      : IntInf.int vector vector =
    let
      fun modM x = IntInf.mod (x, modPk)
      val hArr = Array.array (n, Vector.tabulate (n, fn _ => zeroI))
      fun stepCol (j : int, active : IntInf.int vector list) : unit =
        if j >= n then ()
        else
          let
            val piv = Array.tabulate (n, fn c => if c = j then modPk else zeroI)
            fun combineAll ([], remRev) = List.rev remRev
              | combineAll (row :: rest, remRev) =
                  let val b = modM (Vector.sub (row, j)) in
                    if b = zeroI then
                      let
                        fun hasNz c =
                          if c >= n then false
                          else modM (Vector.sub (row, c)) <> zeroI orelse hasNz (c + 1)
                      in
                        combineAll (rest, if hasNz (j + 1) then row :: remRev else remRev)
                      end
                    else
                      let
                        val a = Array.sub (piv, j)
                        val {g, u, v} = FactorInt.gcdExt (a, b)
                        val ag = IntInf.quot (a, g)
                        val bg = IntInf.quot (b, g)
                        val newRowArr = Array.array (n, zeroI)
                        fun upd (c, nz) =
                          if c >= n then nz
                          else
                            let
                              val pc = Array.sub (piv, c)
                              val rc = Vector.sub (row, c)
                              val newP =
                                if c = j then g
                                else modM (IntInf.+ (IntInf.* (u, pc), IntInf.* (v, rc)))
                              val newR =
                                if c = j then zeroI
                                else modM (IntInf.- (IntInf.* (ag, rc), IntInf.* (bg, pc)))
                            in
                              Array.update (piv, c, newP);
                              Array.update (newRowArr, c, newR);
                              upd (c + 1, nz orelse (c > j andalso newR <> zeroI))
                            end
                        val hasNz = upd (j, false)
                      in
                        combineAll (rest, if hasNz then Array.vector newRowArr :: remRev else remRev)
                      end
                  end
            val remRows = combineAll (active, [])
            val pivVec = Array.vector piv
            val pivDiag = Vector.sub (pivVec, j)
            val () = Array.update (hArr, j, pivVec)
            (* Reduce previous HNF rows 0 .. j-1 modulo pivVec in column j *)
            fun redPrev i =
              if i >= j then ()
              else
                let
                  val prev = Array.sub (hArr, i)
                  val hij = Vector.sub (prev, j)
                  val q = IntInf.div (hij, pivDiag)
                in
                  if q <> zeroI then
                    Array.update (hArr, i, Vector.tabulate (n, fn c =>
                      if c < j then Vector.sub (prev, c)
                      else if c = j then IntInf.- (hij, IntInf.* (q, pivDiag))
                      else modM (IntInf.- (Vector.sub (prev, c), IntInf.* (q, Vector.sub (pivVec, c))))))
                  else ();
                  redPrev (i + 1)
                end
            val () = redPrev 0
          in
            stepCol (j + 1, remRows)
          end
      val () = stepCol (0, initRows)
    in
      Array.vector hArr
    end

  (* Exact basis of {h in Z^n : sum_{i=0}^{n-1} h_i * vArr[i] == 0 (mod p^prec)}
     in O(n^3 * degL) modular ops with every entry in [0, p^prec). *)
  fun modKernelBasis (p : IntInf.int, prec : int, degL : int,
                      vArr : ur_elt array, modPk : IntInf.int) : IntInf.int vector vector =
    let
      val n = Array.length vArr
      fun valP (x : IntInf.int) : int * IntInf.int =
        let
          fun go (v, e) =
            if e >= prec orelse v = zeroI then (prec, zeroI)
            else if IntInf.rem (v, p) = zeroI then go (IntInf.quot (v, p), e + 1)
            else (e, v)
        in
          go (IntInf.mod (x, modPk), 0)
        end
      fun evalCol (bRows : IntInf.int vector vector, col : int) : IntInf.int vector =
        Vector.tabulate (n, fn i =>
          let
            val row = Vector.sub (bRows, i)
            fun dot (k, acc) =
              if k >= n then IntInf.mod (acc, modPk)
              else
                let val rk = Vector.sub (row, k) in
                  if rk = zeroI then dot (k + 1, acc)
                  else dot (k + 1, IntInf.+ (acc, IntInf.* (rk, Vector.sub (Array.sub (vArr, k), col))))
                end
          in
            dot (0, zeroI)
          end)
      fun processCol (col : int, bRows : IntInf.int vector vector) : IntInf.int vector vector =
        if col >= degL then bRows
        else
          let
            val wCol = evalCol (bRows, col)
            (* Find row k with minimal p-adic valuation *)
            fun findMin (i, best) =
              if i >= n then best
              else
                let val (e, u) = valP (Vector.sub (wCol, i)) in
                  if e >= prec then findMin (i + 1, best)
                  else
                    case best of
                      NONE => findMin (i + 1, SOME (i, e, u))
                    | SOME (_, be, _) => if e < be then findMin (i + 1, SOME (i, e, u))
                                         else findMin (i + 1, best)
                end
          in
            case findMin (0, NONE) of
              NONE => processCol (col + 1, bRows)
            | SOME (k, e, u) =>
                let
                  val pE = powInf (p, e)
                  val pRem = powInf (p, prec - e)
                  val uInv = invMod (u, modPk)
                  val bk = Vector.sub (bRows, k)
                  val nextList =
                    List.tabulate (n, fn i =>
                      if i = k then
                        Vector.map (fn c => IntInf.mod (IntInf.* (pRem, c), modPk)) bk
                      else
                        let
                          val wi = Vector.sub (wCol, i)
                          val bi = IntInf.quot (wi, pE)
                          val qi = IntInf.mod (IntInf.* (bi, uInv), pRem)
                          val rowI = Vector.sub (bRows, i)
                        in
                          if qi = zeroI then rowI
                          else Vector.tabulate (n, fn c =>
                            IntInf.mod (IntInf.- (Vector.sub (rowI, c), IntInf.* (qi, Vector.sub (bk, c))), modPk))
                        end)
                  val hnfRows = hnfModPk (n, nextList, modPk)
                in
                  processCol (col + 1, hnfRows)
                end
          end
      val idRows = Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then oneI else zeroI))
    in
      processCol (0, idRows)
    end

  (* Certified 128-bit RealBall Gram-Schmidt squared norms ||b_i*||^2 of integer row basis,
     avoiding exact Rational denominator explosion while remaining 100% rigorous via lower bounds. *)
  fun gramSchmidtNormSqBall (rows : IntInf.int vector vector) : RealBall.t vector =
    let
      val prec = 128
      val m = Vector.length rows
      val n = if m = 0 then 0 else Vector.length (Vector.sub (rows, 0))
      val bRows = Vector.map (fn r => Vector.map RealBall.fromIntInf r) rows
      val starArr = Array.array (m, Vector.tabulate (n, fn _ => RealBall.zero))
      val normArr = Array.array (m, RealBall.zero)
      fun dot (u, v) =
        let
          fun go (k, acc) =
            if k >= n then acc
            else go (k + 1, RealBall.add prec (acc, RealBall.mul prec (Vector.sub (u, k), Vector.sub (v, k))))
        in
          go (0, RealBall.zero)
        end
      fun build i =
        if i >= m then ()
        else
          let
            val bi = Vector.sub (bRows, i)
            fun subPrev (j, v) =
              if j >= i then v
              else
                let
                  val bjStar = Array.sub (starArr, j)
                  val nj = Array.sub (normArr, j)
                in
                  if RealBall.containsZero nj then subPrev (j + 1, v)
                  else
                    let
                      val mu = RealBall.divide prec (dot (bi, bjStar), nj)
                      val v' = Vector.tabulate (n, fn k =>
                        RealBall.sub prec (Vector.sub (v, k), RealBall.mul prec (mu, Vector.sub (bjStar, k))))
                    in
                      subPrev (j + 1, v')
                    end
                end
            val biStar = subPrev (0, bi)
            val ni = dot (biStar, biStar)
          in
            Array.update (starArr, i, biStar);
            Array.update (normArr, i, ni);
            build (i + 1)
          end
      val () = build 0
    in
      Array.vector normArr
    end

  (* ---- Certified p-adic LLL Subfield & Block-System Finder ---- *)

  type found_subfield = {
    degree : int,
    poly : IntPoly.t,
    embedding : RatPoly.t,
    blocks : int list list
  }

  (* Certified p-adic LLL subfield finder for composite degree n *)
  fun findProperSubfields (poly : IntPoly.t, setup : local_setup,
                           allowedBSizes : int list) : found_subfield list =
    let
      val n = IntPoly.degree poly
    in
      if List.null allowedBSizes then []
      else
        let
          val fRat = RatPoly.fromIntPoly poly
          val fDeriv = IntPoly.deriv poly
          val fDerivRat = RatPoly.fromIntPoly fDeriv
          val {u = fDerivInvRat, ...} = RatPoly.gcdExt (fDerivRat, fRat)
          val fDerivInvMod = #2 (RatPoly.divRem (fDerivInvRat, fRat))
          val rBound = sharpRootBound poly
          val maxB = List.foldl Int.max 2 allowedBSizes
          val l1Norm =
            let
              fun go (i, acc) =
                if i > n then acc
                else go (i + 1, IntInf.+ (acc, IntInf.abs (IntPoly.coeff (poly, i))))
            in
              go (0, zeroI)
            end
          (* Rigorous upper bound B_sub on ||h_alpha||_2 for block power sum alpha_t (1 <= t <= maxB):
             f(x)/(x - r) has coefficients bounded by ||f||_1 * rBound^{n-1}. *)
          val bSub =
            IntInf.* (IntInf.fromInt (n * n * maxB),
              IntInf.* (powInf (rBound, maxB + n - 1), l1Norm))
          val bSubSqBall = RealBall.fromIntInf (IntInf.* (bSub, bSub))
          val p = #p setup
          val degL = #degL setup
          val targetExp = Int.min (n - 1, 7)
          val initK = Int.max (16,
            ceilLogBase (p, powInf (IntInf.* (powInf (twoI, (n + 1) div 2), bSub), targetExp)) div degL + 4)

          (* Cycle length of point 1 under frobPerm: skip j's in same Stab_{<frob>}(1)-orbit *)
          val frob = #frobPerm setup
          val c1 =
            let
              fun go (pt, k) = if pt = 1 then k else go (Perm.apply (frob, pt), k + 1)
            in
              go (Perm.apply (frob, 1), 1)
            end
          val frobPow = Perm.pow (frob, IntInf.fromInt c1)
          fun repOfJ (j : int) : int =
            let
              fun go (cur, best) =
                let val nxt = Perm.apply (frobPow, cur) in
                  if nxt = j then best
                  else go (nxt, Int.min (best, nxt))
                end
            in
              go (j, j)
            end
          val candJs =
            dedupSorted (op =) (sortBy Int.compare (List.tabulate (n - 1, fn i => repOfJ (i + 2))))

          fun eqBlocks (b1 : int list list, b2 : int list list) : bool =
            List.length b1 = List.length b2 andalso
            ListPair.all (fn (x, y) => x = y) (b1, b2)

          (* Reconstruct exact defining polynomial & embedding for a block system via p-adic block sums *)
          fun polyFromBlocks (blks : int list list) : found_subfield option =
            let
              val m = List.length blks
              val bSize = n div m
            in
              if m <= 1 orelse m >= n then NONE
              else
                let
                  val ctx1 = makeUrCtx (p, #hPolyInt setup, 1)
                  val rBar = #rootsBar setup
                  fun evalPsi (ctx, psi, r) = urEvalIntPoly (ctx, psi, r)
                  fun mkPower k =
                    IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i => if i = k then oneI else zeroI))
                  fun mkPowerLin (k, c) =
                    IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
                      if i = k then oneI else if i = 1 then IntInf.fromInt c else zeroI))
                  fun mkPowerQuad (k, c) =
                    IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
                      if i = k then oneI else if i = 2 then IntInf.fromInt c else zeroI))
                  val candPsis =
                    List.tabulate (bSize, fn i => mkPower (i + 1)) @
                    List.concat (List.tabulate (Int.max (1, bSize), fn i =>
                      let val k = i + 2 in
                        List.tabulate (6, fn c => mkPowerLin (k, c + 1))
                      end)) @
                    List.concat (List.tabulate (Int.max (1, bSize - 1), fn i =>
                      let val k = i + 3 in
                        List.tabulate (4, fn c => mkPowerQuad (k, c + 1))
                      end))
                  fun tryPsis [] = NONE
                    | tryPsis (psi :: rest) =
                        let
                          val bSums = List.map (fn blk =>
                            List.foldl (fn (pt, acc) =>
                              urAdd (ctx1, acc, evalPsi (ctx1, psi, Vector.sub (rBar, pt - 1))))
                              (urZero ctx1) blk) blks
                          fun allDist [] = true
                            | allDist (x :: xs) =
                                not (List.exists (fn y => urEqual (x, y)) xs) andalso allDist xs
                        in
                          if allDist bSums then SOME psi else tryPsis rest
                        end
                in
                  case tryPsis candPsis of
                    NONE => NONE
                  | SOME psi =>
                      let
                        val dPsi = IntPoly.degree psi
                        val rPsi =
                          let
                            fun go (i, acc) =
                              if i > dPsi then acc
                              else go (i + 1, IntInf.+ (acc,
                                     IntInf.* (IntInf.abs (IntPoly.coeff (psi, i)), powInf (rBound, i))))
                          in
                            go (0, zeroI)
                          end
                        val bSumBound = IntInf.* (IntInf.fromInt bSize, IntInf.max (rBound, rPsi))
                        val coeffBound = IntInf.* (powInf (twoI, m), powInf (bSumBound, m))
                        val lagBound = IntInf.* (IntInf.fromInt n,
                          IntInf.* (bSumBound, IntInf.* (powInf (rBound, n - 1), l1Norm)))
                        val prec = Int.max (16, ceilLogBase (p, IntInf.* (IntInf.fromInt 16,
                                     IntInf.max (coeffBound, lagBound))) + 4)
                        val roots = liftSimpleRoots (p, #hPolyInt setup, #ff setup, poly, rBar, prec)
                        val ctx = makeUrCtx (p, #hPolyInt setup, prec)
                        val modPk = #modulus ctx
                        val bSums = Vector.fromList (List.map (fn blk =>
                          List.foldl (fn (pt, acc) =>
                            urAdd (ctx, acc, evalPsi (ctx, psi, Vector.sub (roots, pt - 1))))
                            (urZero ctx) blk) blks)
                        fun mulLin (polyArr : ur_elt vector, c : ur_elt) : ur_elt vector =
                          let val d = Vector.length polyArr in
                            Vector.tabulate (d + 1, fn i =>
                              let
                                val hi = if i > 0 then Vector.sub (polyArr, i - 1) else urZero ctx
                                val lo = if i < d then urMul (ctx, c, Vector.sub (polyArr, i)) else urZero ctx
                              in
                                urSub (ctx, hi, lo)
                              end)
                          end
                        val gUr = Vector.foldl (fn (bs, acc) => mulLin (acc, bs))
                                    (Vector.fromList [urOne ctx]) bSums
                      in
                        if not (Vector.all urIsBase gUr) then NONE
                        else
                          let
                            val gInt = IntPoly.fromCoeffs
                              (Vector.map (fn u => balancedMod (Vector.sub (u, 0), modPk)) gUr)
                            val blkOf = Array.array (n, 0)
                            val _ =
                              List.foldl (fn (blk, idx) =>
                                (List.app (fn pt => Array.update (blkOf, pt - 1, idx)) blk; idx + 1)) 0 blks
                            val hArr = Array.array (n, urZero ctx)
                            fun addTerm i =
                              if i >= n then ()
                              else
                                let
                                  val ri = Vector.sub (roots, i)
                                  val bi = Vector.sub (bSums, Array.sub (blkOf, i))
                                  val qArr = Array.array (n, urZero ctx)
                                  fun syn k =
                                    if k < 0 then ()
                                    else
                                      let
                                        val prev = if k = n - 1 then urOne ctx
                                                   else urAdd (ctx, urFromInt (ctx, IntPoly.coeff (poly, k + 1)),
                                                          urMul (ctx, ri, Array.sub (qArr, k + 1)))
                                      in
                                        Array.update (qArr, k, prev);
                                        syn (k - 1)
                                      end
                                  val () = syn (n - 1)
                                  fun accum k =
                                    if k >= n then ()
                                    else
                                      (Array.update (hArr, k,
                                         urAdd (ctx, Array.sub (hArr, k), urMul (ctx, bi, Array.sub (qArr, k))));
                                       accum (k + 1))
                                in
                                  accum 0;
                                  addTerm (i + 1)
                                end
                            val () = addTerm 0
                            val hUr = Array.vector hArr
                          in
                            if not (Vector.all urIsBase hUr) then NONE
                            else
                              let
                                val hInt = IntPoly.fromCoeffs
                                  (Vector.map (fn u => balancedMod (Vector.sub (u, 0), modPk)) hUr)
                                val emb = #2 (RatPoly.divRem (RatPoly.mul (RatPoly.fromIntPoly hInt, fDerivInvMod), fRat))
                                fun evalRatMod (pRat, arg) =
                                  let
                                    val dp = RatPoly.degree pRat
                                    fun go (k, acc) =
                                      if k < 0 then acc
                                      else
                                        let val ck = RatPoly.const (RatPoly.coeff (pRat, k)) in
                                          go (k - 1, #2 (RatPoly.divRem (RatPoly.add (RatPoly.mul (acc, arg), ck), fRat)))
                                        end
                                  in
                                    if dp < 0 then RatPoly.zero else go (dp, RatPoly.zero)
                                  end
                              in
                                if RatPoly.isZero (evalRatMod (RatPoly.fromIntPoly gInt, emb)) andalso
                                   PolyFactor.isIrreducibleInt gInt
                                then SOME {degree = m, poly = gInt, embedding = emb, blocks = blks}
                                else NONE
                              end
                          end
                      end
                end
            end

          (* Fast p-adic evaluation of alpha_h(r_k) = h(r_k) / f'(r_k) across all roots *)
          fun blocksFromHVec (ctx : ur_ctx, roots : ur_elt vector, invDfs : ur_elt vector,
                              hVec : IntInf.int vector) : int list list option =
            let
              val hPoly = IntPoly.fromCoeffs hVec
              val vals = Vector.tabulate (n, fn i =>
                urMul (ctx, urEvalIntPoly (ctx, hPoly, Vector.sub (roots, i)), Vector.sub (invDfs, i)))
              fun groupAll (i, groups) =
                if i > n then groups
                else
                  let
                    val vi = Vector.sub (vals, i - 1)
                    fun insert [] = [(vi, [i])]
                      | insert ((vg, pts) :: rest) =
                          if urEqual (vi, vg) then (vg, pts @ [i]) :: rest
                          else (vg, pts) :: insert rest
                  in
                    groupAll (i + 1, insert groups)
                  end
              val grps = groupAll (1, [])
              val d = List.length grps
            in
              if d = 1 then SOME [List.tabulate (n, fn i => i + 1)]
              else if d >= n orelse n mod d <> 0 then NONE
              else
                let
                  val bSize = n div d
                  val blks = List.map (fn (_, pts) => sortBy Int.compare pts) grps
                  val blksSorted = sortBy (fn (a, b) => Int.compare (List.hd a, List.hd b)) blks
                in
                  if List.all (fn blk => List.length blk = bSize) blksSorted andalso
                     List.exists (fn b => b = bSize) allowedBSizes
                  then SOME blksSorted
                  else NONE
                end
            end

          (* Test a single pair (1, j) with modular HNF kernel + fast p-adic block screening *)
          fun testPair (j : int, prec : int) : found_subfield list =
            let
              val roots = liftSimpleRoots (p, #hPolyInt setup, #ff setup, poly, #rootsBar setup, prec)
              val ctx = makeUrCtx (p, #hPolyInt setup, prec)
              val invDfs = Vector.map (fn r => urInv (ctx, #ff setup, urEvalIntPoly (ctx, fDeriv, r))) roots
              val r1 = Vector.sub (roots, 0)
              val rj = Vector.sub (roots, j - 1)
              val invDf1 = Vector.sub (invDfs, 0)
              val invDfj = Vector.sub (invDfs, j - 1)
              (* v_i = r_j^i / f'(r_j) - r_1^i / f'(r_1) for i = 0..n-1 *)
              val vArr = Array.array (n, urZero ctx)
              fun fillV (i, p1, pj) =
                if i >= n then ()
                else
                  let
                    val vi = urSub (ctx, urMul (ctx, pj, invDfj), urMul (ctx, p1, invDf1))
                  in
                    Array.update (vArr, i, vi);
                    fillV (i + 1, urMul (ctx, p1, r1), urMul (ctx, pj, rj))
                  end
              val () = fillV (0, urOne ctx, urOne ctx)
              val modPk = #modulus ctx
              val latRows = modKernelBasis (p, prec, degL, vArr, modPk)
              val latMat = IntMat.fromRows latRows
              val lllTrans = Lattice.lll {delta = R.make (IntInf.fromInt 3, IntInf.fromInt 4), removeDeps = false} latMat
              val redMat = IntMat.mul (lllTrans, latMat)
              val redRows = IntMat.toRows redMat
              val gsNorms = gramSchmidtNormSqBall redRows
              (* Find largest index s with lower bound on ||b_s*||^2 <= B_sub^2 *)
              fun findS (i, best) =
                if i >= Vector.length gsNorms then best
                else if RealBall.gt (Vector.sub (gsNorms, i), bSubSqBall) <> RealBall.SurelyTrue then findS (i + 1, i + 1)
                else findS (i + 1, best)
              val s = findS (0, 0)
              (* Check basis vectors 0 .. s-1 via instant p-adic block partitioning *)
              fun checkVecs (i, found, needMorePrec) =
                if i >= s then (found, needMorePrec)
                else
                  let val hVec = Vector.sub (redRows, i) in
                    case blocksFromHVec (ctx, roots, invDfs, hVec) of
                      SOME [_] => checkVecs (i + 1, found, needMorePrec) (* constant d = 1 *)
                    | SOME blks =>
                        if List.exists (fn (sf : found_subfield) => eqBlocks (#blocks sf, blks)) found then
                          checkVecs (i + 1, found, needMorePrec)
                        else
                          (case polyFromBlocks blks of
                             SOME sf => checkVecs (i + 1, sf :: found, needMorePrec)
                           | NONE => checkVecs (i + 1, found, true))
                    | NONE =>
                        (* Spurious mod-p^prec short vector *)
                        checkVecs (i + 1, found, true)
                  end
              val (found, needMore) = checkVecs (0, [], false)
            in
              if needMore andalso prec < 256 then testPair (j, prec * 2)
              else found
            end

          (* Gather all distinct block systems found across candJs *)
          fun gather ([], acc) = acc
            | gather (j :: js, acc) =
                let
                  (* Skip j if {1, j} is already a minimal size-2 block *)
                  val alreadyMin2 =
                    List.exists (fn (sf : found_subfield) =>
                      let val b1 = List.hd (#blocks sf) in
                        List.length b1 = 2 andalso List.exists (fn x => x = j) b1
                      end) acc
                in
                  if alreadyMin2 then gather (js, acc)
                  else
                    let
                      val res = testPair (j, initK)
                      val acc' =
                        List.foldl (fn (sf, a) =>
                          if List.exists (fn (s : found_subfield) => eqBlocks (#blocks s, #blocks sf)) a then a
                          else sf :: a) acc res
                    in
                      gather (js, acc')
                    end
                end
          val initial = gather (candJs, [])

          fun intersectBlockSystems (b1 : int list list, b2 : int list list) : int list list =
            let
              val raw =
                List.concat (List.map (fn blk1 =>
                  List.mapPartial (fn blk2 =>
                    let val inter = List.filter (fn x => List.exists (fn y => x = y) blk2) blk1 in
                      if List.null inter then NONE else SOME inter
                    end) b2) b1)
            in
              sortBy (fn (x, y) => Int.compare (List.hd x, List.hd y)) raw
            end

          fun closeInter (work : found_subfield list, known : found_subfield list) : found_subfield list =
            case work of
              [] => known
            | w :: rest =>
                let
                  val newOnes =
                    List.foldl (fn (s, acc) =>
                      let
                        val ib = intersectBlockSystems (#blocks w, #blocks s)
                        val m = List.length ib
                      in
                        if m > 1 andalso m < n andalso n mod m = 0 andalso
                           List.all (fn blk => List.length blk = n div m) ib andalso
                           not (List.exists (fn x => eqBlocks (#blocks x, ib)) known) andalso
                           not (List.exists (fn x => eqBlocks (#blocks x, ib)) acc)
                        then
                          case polyFromBlocks ib of
                            SOME sf => sf :: acc
                          | NONE => acc
                        else acc
                      end) [] known
                in
                  closeInter (rest @ newOnes, known @ newOnes)
                end
        in
          closeInter (initial, initial)
        end
    end

  (* ---- G-Relative H-Invariant Representation and Constructor ---- *)

  datatype invariant =
      InvSumMonos of (int * int) list list  (* sum of products prod (X_i)^e, 1-based i *)
    | InvBlockDiffProd of int list list     (* prod_{B in blocks} prod_{a<b in B} (X_a - X_b) *)
    | InvBlockDiffSum of int list list      (* sum_{B in blocks} prod_{a<b in B} (X_a - X_b) *)
    | InvBlockCompose of int list list * invariant (* J(Y_1, ..., Y_m) where Y_j = sum_{i in B_j} X_i *)

  fun evalInvUr (ctx : ur_ctx, inv : invariant, xs : ur_elt vector) : ur_elt =
    case inv of
      InvSumMonos monos =>
        List.foldl (fn (mono, acc) =>
          let
            val term =
              List.foldl (fn ((pt, exp), pAcc) =>
                urMul (ctx, pAcc, urPow (ctx, Vector.sub (xs, pt - 1), exp)))
                (urOne ctx) mono
          in
            urAdd (ctx, acc, term)
          end) (urZero ctx) monos
    | InvBlockDiffProd blks =>
        List.foldl (fn (blk, acc) =>
          let
            fun pairs [] a = a
              | pairs (u :: us) a =
                  let
                    val xu = Vector.sub (xs, u - 1)
                    val a' = List.foldl (fn (v, pAcc) =>
                      urMul (ctx, pAcc, urSub (ctx, xu, Vector.sub (xs, v - 1)))) a us
                  in
                    pairs us a'
                  end
          in
            pairs blk acc
          end) (urOne ctx) blks
    | InvBlockDiffSum blks =>
        List.foldl (fn (blk, acc) =>
          let
            fun pairs [] a = a
              | pairs (u :: us) a =
                  let
                    val xu = Vector.sub (xs, u - 1)
                    val a' = List.foldl (fn (v, pAcc) =>
                      urMul (ctx, pAcc, urSub (ctx, xu, Vector.sub (xs, v - 1)))) a us
                  in
                    pairs us a'
                  end
          in
            urAdd (ctx, acc, pairs blk (urOne ctx))
          end) (urZero ctx) blks
    | InvBlockCompose (blks, outerInv) =>
        let
          val ys = Vector.fromList (List.map (fn blk =>
            List.foldl (fn (pt, acc) => urAdd (ctx, acc, Vector.sub (xs, pt - 1))) (urZero ctx) blk) blks)
        in
          evalInvUr (ctx, outerInv, ys)
        end

  (* Exact archimedean upper bound on |I(r_1, ..., r_n)| when |r_i| <= rMax *)
  fun boundInv (inv : invariant, rMax : IntInf.int) : IntInf.int =
    let val r1 = IntInf.max (oneI, rMax) in
      case inv of
        InvSumMonos monos =>
          List.foldl (fn (mono, acc) =>
            let val deg = List.foldl (fn ((_, e), s) => s + e) 0 mono in
              IntInf.+ (acc, powInf (r1, deg))
            end) zeroI monos
      | InvBlockDiffProd blks =>
          let
            val twoR = IntInf.* (twoI, r1)
            val totalPairs = List.foldl (fn (blk, acc) =>
              let val k = List.length blk in acc + (k * (k - 1)) div 2 end) 0 blks
          in
            powInf (twoR, totalPairs)
          end
      | InvBlockDiffSum blks =>
          let val twoR = IntInf.* (twoI, r1) in
            List.foldl (fn (blk, acc) =>
              let val k = List.length blk in
                IntInf.+ (acc, powInf (twoR, (k * (k - 1)) div 2))
              end) zeroI blks
          end
      | InvBlockCompose (blks, outerInv) =>
          let
            val maxBlk = List.foldl (fn (blk, m) => Int.max (m, List.length blk)) 1 blks
            val yBound = IntInf.* (IntInf.fromInt maxBlk, r1)
          in
            boundInv (outerInv, yBound)
          end
    end

  fun degInv (inv : invariant) : int =
    case inv of
      InvSumMonos monos =>
        List.foldl (fn (m, mx) => Int.max (mx, List.foldl (fn ((_, e), s) => s + e) 0 m)) 0 monos
    | InvBlockDiffProd blks =>
        List.foldl (fn (blk, acc) => let val k = List.length blk in acc + (k * (k - 1)) div 2 end) 0 blks
    | InvBlockDiffSum blks =>
        List.foldl (fn (blk, mx) => let val k = List.length blk in Int.max (mx, (k * (k - 1)) div 2) end) 0 blks
    | InvBlockCompose (_, outerInv) => degInv outerInv

  fun permuteVec (xs : 'a vector, tau : Perm.t) : 'a vector =
    Vector.tabulate (Vector.length xs, fn i => Vector.sub (xs, Perm.apply (tau, i + 1) - 1))

  (* Fast randomized-free deterministic check over F_p (p = 1000000007) whether I is H-invariant
     and NOT G-invariant (sufficient when H is maximal in G!). *)
  val checkPrime : IntInf.int = IntInf.fromInt 1000000007
  val checkCtx : ur_ctx = {
    p = checkPrime, degL = 1, hPoly = Vector.fromList [zeroI], prec = 1, modulus = checkPrime
  }

  fun checkInvSeparatesMaximal (g : PG.t, h : PG.t, inv : invariant) : bool =
    let
      val n = PG.degree g
      (* Evaluate at 3 distinct deterministic points over F_{1000000007} *)
      fun mkPts seed =
        Vector.tabulate (n, fn i =>
          let
            val k = IntInf.fromInt (i + 1)
            val s = IntInf.fromInt seed
            val v = IntInf.mod (IntInf.+ (IntInf.* (k, IntInf.* (k, k)),
                      IntInf.+ (IntInf.* (s, k), IntInf.fromInt (seed * seed + 7))), checkPrime)
          in
            Vector.fromList [v]
          end)
      val ptsList = [mkPts 13, mkPts 41, mkPts 97]
      val hGens = PG.generators h
      val gGens = PG.generators g
      fun invFixedByGen (perm : Perm.t) : bool =
        List.all (fn pts =>
          let
            val v0 = evalInvUr (checkCtx, inv, pts)
            val v1 = evalInvUr (checkCtx, inv, permuteVec (pts, perm))
          in
            urEqual (v0, v1)
          end) ptsList
    in
      List.all invFixedByGen hGens andalso
      List.exists (fn gg => not (invFixedByGen gg)) gGens
    end

  (* Canonicalize a monomial (list of (pt, exp)) sorted by pt *)
  fun canonMono (m : (int * int) list) : (int * int) list =
    sortBy (fn ((a, _), (b, _)) => Int.compare (a, b)) m

  fun actMono (m : (int * int) list, p : Perm.t) : (int * int) list =
    canonMono (List.map (fn (pt, e) => (Perm.apply (p, pt), e)) m)

  fun cmpMono ([], []) = EQUAL
    | cmpMono ([], _) = LESS
    | cmpMono (_, []) = GREATER
    | cmpMono ((a1, e1) :: t1, (a2, e2) :: t2) =
        case Int.compare (a1, a2) of
          EQUAL =>
            (case Int.compare (e1, e2) of
               EQUAL => cmpMono (t1, t2)
             | c => c)
        | c => c

  (* BFS orbit of a monomial under group generators, capped at maxSize *)
  fun monoOrbit (gens : Perm.t list, start : (int * int) list, maxSize : int)
      : (int * int) list list option =
    let
      val s0 = canonMono start
      fun member (_, []) = false
        | member (x, y :: ys) = cmpMono (x, y) = EQUAL orelse member (x, ys)
      fun bfs ([], visited, _) = SOME (sortBy cmpMono visited)
        | bfs (q :: qs, visited, cnt) =
            let
              fun step ([], qAcc, visAcc, cAcc) = SOME (qAcc, visAcc, cAcc)
                | step (g :: gs, qAcc, visAcc, cAcc) =
                    let val nxt = actMono (q, g) in
                      if member (nxt, visAcc) then step (gs, qAcc, visAcc, cAcc)
                      else if cAcc >= maxSize then NONE
                      else step (gs, nxt :: qAcc, nxt :: visAcc, cAcc + 1)
                    end
            in
              case step (gens, qs, visited, cnt) of
                NONE => NONE
              | SOME (qs', vis', cnt') => bfs (qs', vis', cnt')
            end
    in
      bfs ([s0], [s0], 1)
    end

  fun orbitIsGInvariant (gGens : Perm.t list, orb : (int * int) list list) : bool =
    let
      fun member (_, []) = false
        | member (x, y :: ys) =
            case cmpMono (x, y) of
              EQUAL => true
            | LESS => false
            | GREATER => member (x, ys)
    in
      List.all (fn g => List.all (fn m => member (actMono (m, g), orb)) orb) gGens
    end

  (* Construct a short G-relative H-invariant for maximal subgroup H < G *)
  fun buildRelativeInvariant (bdg : budget, g : PG.t, h : PG.t) : invariant =
    let
      val n = PG.degree g
      val gGens = PG.generators g
      val hGens = PG.generators h

      (* 1. Block-system invariant: check if H preserves a block system not preserved by G *)
      val hBlocks = if PG.isTransitive h then PG.allBlocks bdg h else []
      fun tryBlockInv [] = NONE
        | tryBlockInv (bs :: rest) =
            let
              val pairs =
                List.concat (List.map (fn blk =>
                  let
                    fun ps [] = []
                      | ps (u :: us) = List.map (fn v => [(u, 1), (v, 1)]) us @ ps us
                  in
                    ps blk
                  end) (#blocks bs))
              val inv = InvSumMonos pairs
            in
              if checkInvSeparatesMaximal (g, h, inv) then SOME inv
              else tryBlockInv rest
            end

      (* 2. Block-action recursion & block-difference invariants when G is imprimitive *)
      fun tryImprimInvs () =
        let
          val gBlocks = if PG.isTransitive g then PG.allBlocks bdg g else []
          fun loop [] = NONE
            | loop (bs :: rest) =
                let
                  val blks = #blocks bs
                  val invProd = InvBlockDiffProd blks
                in
                  if checkInvSeparatesMaximal (g, h, invProd) then SOME invProd
                  else
                    let val invSum = InvBlockDiffSum blks in
                      if checkInvSeparatesMaximal (g, h, invSum) then SOME invSum
                      else
                        let
                          val {image = gTop, hom = blkHom, ...} = PG.actionOnBlocks bdg (g, bs)
                          val hTop = PG.fromGens bdg (PG.degree gTop,
                            List.map (fn x => MathMap.applyHom (blkHom, x)) hGens)
                        in
                          if IntInf.< (PG.order hTop, PG.order gTop) then
                            let
                              val subInv = buildRelativeInvariant (bdg, gTop, hTop)
                              val compInv = InvBlockCompose (blks, subInv)
                            in
                              if checkInvSeparatesMaximal (g, h, compInv) then SOME compInv
                              else loop rest
                            end
                          else loop rest
                        end
                    end
                end
        in
          loop gBlocks
        end

      (* 3. Orbit invariants on small monomials: 2-sets, directed pairs, 3-sets, pointed pairs,
            4-sets, 5-sets, 6-sets, base-prefix monomials *)
      fun trySeedList (seeds : (int * int) list list, maxOrb : int) : invariant option =
        let
          fun go [] = NONE
            | go (s :: ss) =
                case monoOrbit (hGens, s, maxOrb) of
                  NONE => go ss
                | SOME orb =>
                    if not (orbitIsGInvariant (gGens, orb)) then
                      SOME (InvSumMonos orb)
                    else go ss
        in
          go seeds
        end

      fun kSetSeeds (k : int, limit : int) : (int * int) list list =
        let
          (* Always fix first point = 1 since H is transitive! *)
          fun choose (start, rem, acc, res, cnt) =
            if cnt >= limit then (res, cnt)
            else if rem = 0 then (List.map (fn p => (p, 1)) (List.rev acc) :: res, cnt + 1)
            else if start > n orelse (n - start + 1) < rem then (res, cnt)
            else
              let
                val (res1, cnt1) = choose (start + 1, rem - 1, start :: acc, res, cnt)
              in
                choose (start + 1, rem, acc, res1, cnt1)
              end
          val (out, _) = choose (2, k - 1, [1], [], 0)
        in
          List.rev out
        end

      val twoSetSeeds = List.tabulate (n - 1, fn i => [(1, 1), (i + 2, 1)])
      val dirPairSeeds = List.tabulate (n - 1, fn i => [(1, 2), (i + 2, 1)])
      val threeSetSeeds = if n >= 4 then kSetSeeds (3, 120) else []
      val pointedPairSeeds =
        if n >= 4 then
          let
            fun pairs i =
              if i > n then []
              else List.tabulate (n - i, fn j => [(1, 2), (i, 1), (i + j + 1, 1)]) @ pairs (i + 1)
          in
            pairs 2
          end
        else []
      val fourSetSeeds = if n >= 6 then kSetSeeds (4, 160) else []
      val fiveSetSeeds = if n >= 9 then kSetSeeds (5, 220) else []
      val sixSetSeeds = if n >= 11 then kSetSeeds (6, 260) else []

      (* Base monomial fallback guaranteed to have trivial stabilizer in G *)
      fun baseMonomialSeeds () : (int * int) list list =
        let
          val b = PG.base g
          fun prefixes [] _ = []
            | prefixes (pt :: rest) e =
                let val cur = (pt, e) in
                  [cur] :: List.map (fn ps => cur :: ps) (prefixes rest (e + 1))
                end
          val prefs =
            let
              fun build ([], _, acc) = []
                | build (pt :: rest, e, acc) =
                    let val nxt = (pt, e) :: acc in
                      nxt :: build (rest, e + 1, nxt)
                    end
            in
              build (b, 1, [])
            end
          val _ = prefixes
        in
          prefs
        end
    in
      case tryBlockInv hBlocks of
        SOME inv => inv
      | NONE =>
          (case trySeedList (twoSetSeeds, 80) of
             SOME inv => inv
           | NONE =>
               (case trySeedList (dirPairSeeds, 120) of
                  SOME inv => inv
                | NONE =>
                    (case tryImprimInvs () of
                       SOME inv => inv
                     | NONE =>
                         (case trySeedList (threeSetSeeds, 150) of
                            SOME inv => inv
                          | NONE =>
                              (case trySeedList (pointedPairSeeds, 180) of
                                 SOME inv => inv
                               | NONE =>
                                   (case trySeedList (fourSetSeeds, 220) of
                                      SOME inv => inv
                                    | NONE =>
                                        (case trySeedList (fiveSetSeeds, 260) of
                                           SOME inv => inv
                                         | NONE =>
                                             (case trySeedList (sixSetSeeds, 300) of
                                                SOME inv => inv
                                              | NONE =>
                                                  let
                                                    val maxOrb =
                                                      Int.min (#maxCosets bdg,
                                                        IntInf.toInt (IntInf.min (PG.order h, IntInf.fromInt 2000)))
                                                  in
                                                    case trySeedList (baseMonomialSeeds (), maxOrb) of
                                                      SOME inv => inv
                                                    | NONE =>
                                                        (* Last-resort ordered triple seeds *)
                                                        let
                                                          val ord3 =
                                                            List.concat (List.tabulate (n - 1, fn i =>
                                                              List.mapPartial (fn j =>
                                                                if i = j then NONE
                                                                else SOME [(1, 3), (i + 2, 2), (j + 2, 1)])
                                                                (List.tabulate (n - 1, fn k => k))))
                                                        in
                                                          case trySeedList (ord3, maxOrb) of
                                                            SOME inv => inv
                                                          | NONE =>
                                                              E.raiseError (E.Unsupported,
                                                                "GaloisFk.buildRelativeInvariant",
                                                                "failed to build G-relative H-invariant within orbit cap")
                                                        end
                                                  end))))))))
    end

  (* ---- Maximal Transitive Candidate Subgroups without SubgroupLattice Blowup ---- *)

  fun cycleTypesOfGroup (bdg : budget, g : PG.t) : int list list option =
    if IntInf.> (PG.order g, IntInf.fromInt 4096) then NONE
    else
      let
        val ccs = PS.conjugacyClasses bdg g
        val cts = List.map (fn c => cycleTypeOfPerm (#rep c)) ccs
      in
        SOME (dedupSorted (fn (a, b) => cmpIntList (a, b) = EQUAL) (sortBy cmpIntList cts))
      end

  fun groupMatchesCycleTypes (bdg : budget, g : PG.t, obsCts : int list list) : bool =
    case cycleTypesOfGroup (bdg, g) of
      NONE =>
        (* Large group: verify every observed cycle order divides |G| *)
        let val ord = PG.order g in
          List.all (fn ct => IntInf.rem (ord, orderOfCycleType ct) = zeroI) obsCts
        end
    | SOME cts =>
        let
          fun hasCt ct = List.exists (fn x => cmpIntList (x, ct) = EQUAL) cts
        in
          List.all hasCt obsCts
        end

  (* Pull back maximal prime-index subgroups of G / G' to G *)
  fun abelianQuotientMaxSubgroups (bdg : budget, g : PG.t) : PG.t list =
    let
      val {quot = ab, hom = qHom} = PS.abelianQuotient bdg g
      val invs = AbelianGroup.invariants ab
    in
      if List.null invs then []
      else
        let
          val primes =
            dedupSorted (op =) (sortBy IntInf.compare
              (List.concat (List.map (fn d => List.map #1 (#factors (FactorInt.factorInt d))) invs)))
          val gGens = PG.generators g
          val n = PG.degree g
          val dG = PS.derivedSubgroup bdg g
          val dGens = PG.generators dG
          (* For each prime q | |G/G'|, enumerate hyperplanes of (G/G') (x) F_q *)
          fun hyperplanesForPrime (q : IntInf.int) : PG.t list =
            let
              val activeIdxs =
                List.mapPartial (fn (idx, d) =>
                  if IntInf.rem (d, q) = zeroI then SOME idx else NONE)
                  (List.tabulate (List.length invs, fn i => (i, List.nth (invs, i))))
              val r = List.length activeIdxs
              val qInt = IntInf.toInt q
            in
              if r = 0 orelse qInt > 7 orelse r > 5 then []
              else
                let
                  (* Projective vectors in P^{r-1}(F_q): first nonzero entry = 1 *)
                  fun projVecs k =
                    if k = 0 then []
                    else
                      let
                        val sub = projVecs (k - 1)
                        val withLeading0 = List.map (fn v => 0 :: v) sub
                        fun allTuples 0 = [[]]
                          | allTuples m =
                              let val ts = allTuples (m - 1) in
                                List.concat (List.tabulate (qInt, fn a => List.map (fn t => a :: t) ts))
                              end
                        val withLeading1 = List.map (fn t => 1 :: t) (allTuples (k - 1))
                      in
                        withLeading1 @ withLeading0
                      end
                  val duals = projVecs r
                  (* Map g in G to F_q via dual vector *)
                  fun evalDual (dual : int list, x : Perm.t) : IntInf.int =
                    let
                      val coords = AbelianGroup.toCoords (MathMap.applyHom (qHom, x))
                      fun go ([], [], acc) = IntInf.mod (acc, q)
                        | go (idx :: is, d :: ds, acc) =
                            go (is, ds, IntInf.+ (acc, IntInf.* (IntInf.fromInt d, Vector.sub (coords, idx))))
                        | go _ = zeroI
                    in
                      go (activeIdxs, dual, zeroI)
                    end
                  (* Build kernel of phi : G -> Z/qZ using Schreier generators *)
                  fun kernelOfDual (dual : int list) : PG.t option =
                    let
                      val imgs = List.map (fn x => (x, evalDual (dual, x))) gGens
                    in
                      case List.find (fn (_, v) => v <> zeroI) imgs of
                        NONE => NONE
                      | SOME (u, vu) =>
                          let
                            val invVu = invMod (vu, q)
                            (* Transversal t_k = u^(k * invVu mod q) has phi(t_k) = k *)
                            val u1 = Perm.pow (u, invVu)
                            val trans = Vector.tabulate (qInt, fn k => Perm.pow (u1, IntInf.fromInt k))
                            val schreier =
                              List.concat (List.tabulate (qInt, fn k =>
                                let val tk = Vector.sub (trans, k) in
                                  List.map (fn (x, vx) =>
                                    let
                                      val nxt = IntInf.toInt (IntInf.mod (IntInf.+ (IntInf.fromInt k, vx), q))
                                      val tNxtInv = Perm.inv (Vector.sub (trans, nxt))
                                    in
                                      Perm.compose (Perm.compose (tk, x), tNxtInv)
                                    end) imgs
                                end))
                            val h = PG.fromGens bdg (n, dGens @ schreier)
                          in
                            if PG.isTransitive h andalso IntInf.< (PG.order h, PG.order g)
                            then SOME h else NONE
                          end
                    end
                in
                  List.mapPartial kernelOfDual duals
                end
            end
        in
          List.concat (List.map hyperplanesForPrime primes)
        end
    end

  (* Deduplicate candidate subgroups up to equality (or G-conjugacy when non-normal & cheap) *)
  fun dedupSubgroups (bdg : budget, g : PG.t, subs : PG.t list) : PG.t list =
    let
      val cheapConj = IntInf.<= (PG.order g, IntInf.fromInt 2000)
      fun addOne (h, acc) =
        let val hNorm = PG.isNormal (h, g) in
          if List.exists (fn k =>
               PG.order k = PG.order h andalso
               (PG.equal (k, h) orelse
                (cheapConj andalso not hNorm andalso not (PG.isNormal (k, g)) andalso
                 PB.isConjugateSubgroup bdg (g, k, h)))) acc
          then acc
          else h :: acc
        end
    in
      List.rev (List.foldl addOne [] subs)
    end

  (* Embed a database transitive/primitive group P into G up to G-conjugacy classes.
     Crucial: when G = A_n, an S_n-conjugacy class of even subgroups whose normalizer lies
     in A_n splits into TWO A_n-conjugacy classes: P and P^{(1,2)}! *)
  fun embedGroupInG (bdg : budget, g : PG.t, p : PG.t) : PG.t list =
    let
      val n = PG.degree g
      val ordP = PG.order p
      val ordG = PG.order g
      val swap12 = Perm.fromCycles (n, [[1, 2]])
    in
      if IntInf.>= (ordP, ordG) orelse IntInf.rem (ordG, ordP) <> zeroI then []
      else if PG.isSymmetric g then [p]
      else if PG.isAlternating g then
        if hasOddGen p then []
        else
          let val pOdd = PG.conjugateSubgroup bdg (p, swap12) in
            if PG.equal (p, pOdd) then [p] else [p, pOdd]
          end
      else if PG.isSubgroup (p, g) then
        let
          val pOdd = PG.conjugateSubgroup bdg (p, swap12)
        in
          if PG.isSubgroup (pOdd, g) andalso not (PG.equal (p, pOdd)) then [p, pOdd]
          else [p]
        end
      else
        (* Search S_n conjugates of P lying inside G (e.g. PSL(2,7) < AGL(3,2), M11 < M12) *)
        let
          val sn = PG.sym n
          val pGens = PG.generators p
          fun findConjs (tries, rng, found) =
            if tries <= 0 orelse List.length found >= 2 then found
            else
              let
                val (c, rng') = PG.random (sn, rng)
                val allInG = List.all (fn gen => PG.member (g, Perm.conjugate (gen, c))) pGens
              in
                if allInG then
                  let
                    val pc = PG.conjugateSubgroup bdg (p, c)
                    val dup =
                      List.exists (fn prev =>
                        PG.equal (prev, pc) orelse
                        (IntInf.<= (ordG, IntInf.fromInt 2000) andalso
                         PB.isConjugateSubgroup bdg (g, prev, pc))) found
                  in
                    findConjs (tries - 1, rng', if dup then found else pc :: found)
                  end
                else findConjs (tries - 1, rng', found)
              end
        in
          findConjs (512, Random.fromSeed 0w314159, [])
        end
    end

  fun maximalTransitiveSubgroups (bdg : budget, g : PG.t, mustBePrimitive : bool,
                                  isEven : bool, minOrderDiv : IntInf.int,
                                  obsCts : int list list,
                                  reqBlocks : (PG.block_system * IntInf.int) list) : PG.t list =
    let
      val n = PG.degree g
      val ordG = PG.order g
      fun passesFilters (h : PG.t) : bool =
        let val ordH = PG.order h in
          IntInf.< (ordH, ordG) andalso
          IntInf.rem (ordH, minOrderDiv) = zeroI andalso
          PG.isTransitive h andalso
          (not mustBePrimitive orelse PG.isPrimitive h) andalso
          (isEven orelse hasOddGen h) andalso
          List.all (fn (bs, reqOrd) =>
            PG.order (#image (PG.actionOnBlocks bdg (h, bs))) = reqOrd) reqBlocks andalso
          groupMatchesCycleTypes (bdg, h, obsCts)
        end
      fun isPrimePower (x : IntInf.int) : bool =
        if IntInf.<= (x, oneI) then false
        else List.length (#factors (FactorInt.factorInt x)) = 1
      val rawCands =
        if isPrimePower ordG then
          (* Burnside's Basis Theorem: every maximal subgroup of a p-group is normal of index p! *)
          abelianQuotientMaxSubgroups (bdg, g)
        else if mustBePrimitive then
          if IntInf.<= (ordG, IntInf.fromInt 72) then
            List.map #subgroup (PS.maximalSubgroups bdg g)
          else if n <= 20 then
            (* Use exact primitive group database for n <= 20 without calling subgroupLattice on large G! *)
            let
              val prims = GD.primitiveGroupsOfDegree bdg GD.emptyPermHook n
              val surviving =
                List.concat (List.map (fn entry =>
                  let val p = #group entry in
                    if IntInf.< (PG.order p, ordG) andalso
                       IntInf.rem (ordG, PG.order p) = zeroI andalso
                       passesFilters p
                    then embedGroupInG (bdg, g, p)
                    else []
                  end) prims)
              (* Keep candidates not strictly contained in another larger surviving candidate *)
              val maximalOnly =
                List.filter (fn h =>
                  not (List.exists (fn k =>
                    IntInf.> (PG.order k, PG.order h) andalso
                    IntInf.rem (PG.order k, PG.order h) = zeroI andalso
                    PG.isSubgroup (h, k)) surviving)) surviving
            in
              maximalOnly
            end
          else
            abelianQuotientMaxSubgroups (bdg, g)
        else
          (* Imprimitive or general non-p-group G *)
          if IntInf.<= (ordG, IntInf.fromInt 72) then
            List.map #subgroup (PS.maximalSubgroups bdg g)
          else
            let
              (* 1. All prime-index maximal normal subgroups via G / G' *)
              val abMax = abelianQuotientMaxSubgroups (bdg, g)
              (* 2. Constituent reductions on each block system of G *)
              val gBlocks = PG.allBlocks bdg g
              val constitMax =
                List.concat (List.map (fn bs =>
                  let
                    val blks = #blocks bs
                    val b0 = List.hd blks
                    val b = List.length b0
                    val {image = gTop, ...} = PG.actionOnBlocks bdg (g, bs)
                    val stabB0 = PB.setStabilizer bdg (g, b0)
                    val {image = lAct, ...} = PG.actionOnOrbit bdg (stabB0, b0)
                  in
                    if IntInf.<= (PG.order lAct, IntInf.fromInt 72) andalso b >= 2 then
                      let
                        val lMaxs =
                          if isPrimePower (PG.order lAct) then abelianQuotientMaxSubgroups (bdg, lAct)
                          else List.map #subgroup (PS.maximalSubgroups bdg lAct)
                      in
                        List.mapPartial (fn lSub =>
                          if PG.isTransitive lSub then
                            let
                              val wSub = customWreathOnBlocks (bdg, n, blks, lSub, gTop)
                              val inter = PB.intersection bdg (g, wSub)
                            in
                              if IntInf.< (PG.order inter, ordG) andalso PG.isTransitive inter
                              then SOME inter else NONE
                            end
                          else NONE) lMaxs
                      end
                    else []
                  end) gBlocks)
              (* 3. Only for small degree <= 8 when abMax @ constitMax is empty, consult DB *)
              val dbMax =
                if n <= 8 andalso List.null abMax andalso List.null constitMax then
                  let
                    val allT = GD.transitiveGroupsOfDegree bdg GD.emptyPermHook n
                  in
                    List.mapPartial (fn e =>
                      let val h = #group e in
                        if IntInf.< (PG.order h, ordG) andalso
                           IntInf.rem (ordG, PG.order h) = zeroI andalso
                           IntInf.<= (IntInf.quot (ordG, PG.order h), IntInf.fromInt 64) andalso
                           passesFilters h andalso
                           PG.isSubgroup (h, g)
                        then SOME h else NONE
                      end) allT
                  end
                else []
            in
              abMax @ constitMax @ dbMax
            end
      val filtered = List.filter passesFilters rawCands
      val deduped = dedupSubgroups (bdg, g, filtered)
    in
      (* Sort by smallest index [G : H] first (fastest Stauduhar tests first!) *)
      sortBy (fn (h1, h2) => IntInf.compare (PG.order h2, PG.order h1)) deduped
    end

  (* ---- Stauduhar Descent Engine over Q_{p^L} ---- *)

  val tschirnhausPolys : IntPoly.t list =
    let fun mk cs = IntPoly.fromCoeffs (Vector.fromList (List.map IntInf.fromInt cs)) in
      [ IntPoly.x,
        mk [0, 1, 1, 1],   (* x^3 + x^2 + x : breaks both x -> -x and x -> i*x symmetries! *)
        mk [0, 1, 1],      (* x^2 + x *)
        mk [0, ~1, 1],     (* x^2 - x *)
        mk [1, 2, 1],      (* x^2 + 2x + 1 *)
        mk [0, 1, 0, 1],   (* x^3 + x *)
        mk [1, ~1, 0, 1],  (* x^3 - x + 1 *)
        mk [0, 2, 1, 1],   (* x^3 + x^2 + 2x *)
        mk [~1, 1, 2, 1],  (* x^3 + 2x^2 + x - 1 *)
        mk [0, 1, 0, 0, 1],(* x^4 + x *)
        mk [1, 1, ~1, 0, 1](* x^4 - x^2 + x + 1 *)
      ]
    end

  fun tschirnhausBound (tPoly : IntPoly.t, rBound : IntInf.int) : IntInf.int =
    let
      val d = IntPoly.degree tPoly
      fun go (i, acc) =
        if i > d then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (IntInf.abs (IntPoly.coeff (tPoly, i)), powInf (rBound, i))))
    in
      go (0, zeroI)
    end

  fun allDistinctUr (vs : ur_elt vector) : bool =
    let
      val n = Vector.length vs
      fun outer i =
        if i >= n then true
        else
          let
            val vi = Vector.sub (vs, i)
            fun inner j =
              if j >= n then true
              else not (urEqual (vi, Vector.sub (vs, j))) andalso inner (j + 1)
          in
            inner (i + 1) andalso outer (i + 1)
          end
    in
      outer 0
    end

  (* Test whether Gal(f) <= tau^-1 * H * tau for some right coset rep tau in H \ G.
     Returns SOME tau* if descent succeeds (with certified simple integer invariant). *)
  fun stauduharTest (bdg : budget, poly : IntPoly.t, setup : local_setup,
                     rootsBar : ur_elt vector, frobPerm : Perm.t,
                     g : PG.t, h : PG.t) : Perm.t option =
    let
      val indexInf = PG.index (g, h)
      val idxInt = IntInf.toInt indexInf
      val () = GroupBudget.checkCosets (bdg, "GaloisFk.stauduharTest", idxInt)
      val {transversals, ...} = PG.actionOnCosets bdg (g, h)
      (* Fieker-Kluners Frobenius coset filter: only cosets fixed by frobPerm *)
      val fixedTaus =
        let
          val m = Vector.length transversals
          fun go (i, acc) =
            if i >= m then List.rev acc
            else
              let
                val tau = Vector.sub (transversals, i)
                val conjFrob = Perm.compose (Perm.compose (tau, frobPerm), Perm.inv tau)
              in
                if PG.member (h, conjFrob) then go (i + 1, tau :: acc)
                else go (i + 1, acc)
              end
        in
          go (0, [])
        end
    in
      if List.null fixedTaus then NONE
      else
        let
          val inv = buildRelativeInvariant (bdg, g, h)
          val p = #p setup
          val rBound = sharpRootBound poly
          val ctx1 = makeUrCtx (p, #hPolyInt setup, 1)

          fun tryTschirnhaus [] = NONE
            | tryTschirnhaus (tPoly :: restT) =
                let
                  val tRootsBar = Vector.map (fn r => urEvalIntPoly (ctx1, tPoly, r)) rootsBar
                in
                  if not (allDistinctUr tRootsBar) then tryTschirnhaus restT
                  else
                    (* Fast precision-1 filter: any rational integer invariant MUST lie in F_p mod p! *)
                    let
                      val fixedVals1 =
                        List.map (fn tau => (tau, evalInvUr (ctx1, inv, permuteVec (tRootsBar, tau)))) fixedTaus
                      val baseFixed1 = List.filter (fn (_, v1) => urIsBase v1) fixedVals1
                    in
                      if List.null baseFixed1 then NONE
                      else
                        let
                          val rtBound = tschirnhausBound (tPoly, rBound)
                          val bInv = boundInv (inv, rtBound)
                          val workPrec = Int.max (12, ceilLogBase (p, IntInf.* (IntInf.fromInt 64, IntInf.* (bInv, bInv))) + 4)
                          val rootsW = liftSimpleRoots (p, #hPolyInt setup, #ff setup, poly, rootsBar, workPrec)
                          val ctxW = makeUrCtx (p, #hPolyInt setup, workPrec)
                          val tRootsW = Vector.map (fn r => urEvalIntPoly (ctxW, tPoly, r)) rootsW
                          val modW = #modulus ctxW

                          (* Evaluate invariant ONLY at precision-1 F_p-surviving Frobenius-fixed cosets *)
                          val cands =
                            List.mapPartial (fn (tau, _) =>
                              let val v = evalInvUr (ctxW, inv, permuteVec (tRootsW, tau)) in
                                if not (urIsBase v) then NONE
                                else
                                  let val m = balancedMod (Vector.sub (v, 0), modW) in
                                    if IntInf.<= (IntInf.abs m, bInv) then SOME (tau, m)
                                    else NONE
                                  end
                              end) baseFixed1
                        in
                          case cands of
                            [] => NONE (* Proven: no fixed coset yields an integer within bound! *)
                          | _ =>
                              (* Check simplicity and certify each candidate *)
                              let
                                fun isSimpleModP (tauStar : Perm.t, m : IntInf.int) : bool * bool =
                                  (* Returns (simple, genuineCollision) *)
                                  let
                                    val mModP = urFromInt (ctx1, m)
                                    val mModW = urFromInt (ctxW, m)
                                    val lenT = Vector.length transversals
                                    fun scan i =
                                      if i >= lenT then (true, false)
                                      else
                                        let val tau = Vector.sub (transversals, i) in
                                          if tau = tauStar then scan (i + 1)
                                          else
                                            let val v1 = evalInvUr (ctx1, inv, permuteVec (tRootsBar, tau)) in
                                              if not (urEqual (v1, mModP)) then scan (i + 1)
                                              else
                                                (* Mod-p collision: check at working precision *)
                                                let val vw = evalInvUr (ctxW, inv, permuteVec (tRootsW, tau)) in
                                                  if urEqual (vw, mModW) then (false, true)
                                                  else scan (i + 1)
                                                end
                                            end
                                        end
                                  in
                                    scan 0
                                  end

                                (* Certify exact integer m via full resolvent norm bound (2*B_inv)^D *)
                                fun certifyCand (tauStar : Perm.t, m : IntInf.int) : bool =
                                  let
                                    val capExp = Int.min (idxInt, 64)
                                    val normBound = IntInf.* (powInf (IntInf.* (twoI, IntInf.max (oneI, bInv)), capExp),
                                                              powInf (twoI, 64))
                                    val certPrec = Int.max (workPrec + 16, ceilLogBase (p, normBound) + 4)
                                    val rootsC = liftSimpleRoots (p, #hPolyInt setup, #ff setup, poly, rootsBar, certPrec)
                                    val ctxC = makeUrCtx (p, #hPolyInt setup, certPrec)
                                    val tRootsC = Vector.map (fn r => urEvalIntPoly (ctxC, tPoly, r)) rootsC
                                    val vc = evalInvUr (ctxC, inv, permuteVec (tRootsC, tauStar))
                                  in
                                    urIsBase vc andalso
                                    balancedMod (Vector.sub (vc, 0), #modulus ctxC) = m
                                  end

                                fun checkCands ([], hadCollision) =
                                      if hadCollision then tryTschirnhaus restT else NONE
                                  | checkCands ((tauStar, m) :: restC, hadCollision) =
                                      let val (simple, collided) = isSimpleModP (tauStar, m) in
                                        if collided then checkCands (restC, true)
                                        else if simple andalso certifyCand (tauStar, m) then SOME tauStar
                                        else checkCands (restC, hadCollision)
                                      end
                              in
                                checkCands (cands, false)
                              end
                        end
                    end
                end
        in
          tryTschirnhaus tschirnhausPolys
        end
    end

  (* Main recursive Stauduhar descent loop *)
  fun stauduharDescend (bdg : budget, poly : IntPoly.t, setup : local_setup,
                        rootsBar : ur_elt vector, frobPerm : Perm.t,
                        g : PG.t, mustBePrimitive : bool, isEven : bool,
                        minOrderDiv : IntInf.int, obsCts : int list list,
                        reqBlocks : (PG.block_system * IntInf.int) list)
      : PG.t * ur_elt vector * Perm.t =
    let
      val n = PG.degree g
      val ordG = PG.order g
    in
      if ordG = IntInf.fromInt n orelse ordG = minOrderDiv then (g, rootsBar, frobPerm)
      else
        let
          val maxSubs =
            maximalTransitiveSubgroups (bdg, g, mustBePrimitive, isEven, minOrderDiv, obsCts, reqBlocks)
          fun trySubs [] = (g, rootsBar, frobPerm)
            | trySubs (h :: rest) =
                case stauduharTest (bdg, poly, setup, rootsBar, frobPerm, g, h) of
                  NONE => trySubs rest
                | SOME tau =>
                    let
                      val roots' = permuteVec (rootsBar, tau)
                      val frob' = Perm.compose (Perm.compose (tau, frobPerm), Perm.inv tau)
                      val tauInv = Perm.inv tau
                      (* Transform required block systems under root relabeling r'_i = r_{i^tau} *)
                      val reqBlocks' =
                        List.map (fn (bs, reqOrd) =>
                          let
                            val blks' =
                              sortBy (fn (a, b) => Int.compare (List.hd a, List.hd b))
                                (List.map (fn blk =>
                                   sortBy Int.compare (List.map (fn pt => Perm.apply (tauInv, pt)) blk))
                                   (#blocks bs))
                            val blkOfArr = Array.array (n, 0)
                            val _ = List.foldl (fn (blk, idx) =>
                              (List.app (fn pt => Array.update (blkOfArr, pt - 1, idx)) blk; idx + 1)) 0 blks'
                          in
                            ({blocks = blks', blockOf = Array.vector blkOfArr}, reqOrd)
                          end) reqBlocks
                    in
                      stauduharDescend (bdg, poly, setup, roots', frob', h,
                        mustBePrimitive, isEven, minOrderDiv, obsCts, reqBlocks')
                    end
        in
          trySubs maxSubs
        end
    end

  (* ---- Identification & naming helpers ---- *)

  fun identifyAndName (bdg : budget, g : PG.t) : (int * int) option * string =
    let
      val n = PG.degree g
      val ord = PG.order g
    in
      if n <= 12 then
        if PG.isSymmetric g then
          let val symIds = Vector.fromList [1, 1, 2, 5, 5, 16, 7, 50, 34, 45, 8, 301] in
            (SOME (n, Vector.sub (symIds, n - 1)), "S" ^ Int.toString n)
          end
        else if n >= 3 andalso PG.isAlternating g then
          let val altIds = Vector.fromList [1, 1, 1, 4, 4, 15, 6, 49, 33, 44, 7, 300] in
            (SOME (n, Vector.sub (altIds, n - 1)), "A" ^ Int.toString n)
          end
        else if ord = IntInf.fromInt n andalso PG.isCyclic g then
          (SOME (n, 1), "C" ^ Int.toString n)
        else
          let
            val idBdg : budget =
              if n >= 10 then
                {math = #math bdg,
                 maxCosets = #maxCosets bdg,
                 maxBacktrackNodes = Int.min (#maxBacktrackNodes bdg, 25000),
                 maxRewriteRules = #maxRewriteRules bdg,
                 maxFsaStates = #maxFsaStates bdg,
                 maxSubgroups = #maxSubgroups bdg,
                 maxCompTreeDepth = #maxCompTreeDepth bdg}
              else bdg
            val idOpt =
              (GD.identifyTransitiveGroup idBdg GD.emptyPermHook g)
              handle E.Error _ => NONE
          in
            case idOpt of
              SOME (d, id) =>
                let val entry = GD.transitiveGroup bdg GD.emptyPermHook (d, id) in
                  (SOME (d, id), #name entry)
                end
            | NONE => (NONE, "T(" ^ Int.toString n ^ ",|" ^ IntInf.toString ord ^ "|)")
          end
      else if PG.isSymmetric g then (NONE, "S" ^ Int.toString n)
      else if PG.isAlternating g then (NONE, "A" ^ Int.toString n)
      else if PG.isCyclic g then (NONE, "C" ^ Int.toString n)
      else (NONE, "Gal(deg=" ^ Int.toString n ^ ",ord=" ^ IntInf.toString ord ^ ")")
    end

  (* ---- Core Fieker-Kluners Solver over Q ---- *)

  type t = {
    poly : IntPoly.t,
    deg : int,
    grp : PG.t,
    setup : local_setup,
    rootsBar : ur_elt vector,
    frobPerm : Perm.t,
    defaultPrec : int,
    isEvenFlag : bool,
    transId : (int * int) option,
    grpName : string
  }

  fun solveOverQ (bdg : budget, rawPoly : IntPoly.t, sharedSetupOpt : (local_setup * ur_elt vector * Perm.t) option)
      : PG.t * local_setup * ur_elt vector * Perm.t * bool =
    let
      val n = IntPoly.degree rawPoly
      val () =
        if n < 1 then
          E.raiseError (E.Domain, "GaloisFk.galoisGroupQ", "polynomial must have degree >= 1")
        else if not (PolyFactor.isIrreducibleInt rawPoly) then
          E.raiseError (E.NotIrreducible, "GaloisFk.galoisGroupQ", "polynomial must be irreducible over Q")
        else ()
      val poly = IntPoly.toMonic (IntPoly.primitivePart rawPoly)
      val disc = IntPoly.disc poly
      val isEv = isSquareInt disc
    in
      if n = 1 then
        let
          val setup =
            case sharedSetupOpt of
              SOME (s, _, _) => s
            | NONE => initLocalSetup (poly, IntInf.fromInt 5, 1, 16)
          val rBar =
            case sharedSetupOpt of
              SOME (_, rb, _) => rb
            | NONE => #rootsBar setup
        in
          (PG.trivial 1, setup, rBar, Perm.identity 1, true)
        end
      else if n = 2 then
        let
          val samp = sampleFrobenius (poly, disc, 12)
          val setup =
            case sharedSetupOpt of
              SOME (s, _, _) => s
            | NONE => initLocalSetup (poly, #bestPrime samp, #bestL samp, 16)
          val (rBar, frob) =
            case sharedSetupOpt of
              SOME (_, rb, fr) => (rb, fr)
            | NONE => (#rootsBar setup, #frobPerm setup)
        in
          (PG.sym 2, setup, rBar, frob, false)
        end
      else if n = 3 then
        let
          val samp = sampleFrobenius (poly, disc, 16)
          val setup =
            case sharedSetupOpt of
              SOME (s, _, _) => s
            | NONE => initLocalSetup (poly, #bestPrime samp, #bestL samp, 16)
          val (rBar, frob) =
            case sharedSetupOpt of
              SOME (_, rb, fr) => (rb, fr)
            | NONE => (#rootsBar setup, #frobPerm setup)
          val grp = if isEv then PG.alt 3 else PG.sym 3
        in
          (grp, setup, rBar, frob, isEv)
        end
      else
        let
          val samp = sampleFrobenius (poly, disc, 40)
          val obsCts = #cycleTypes samp
          val minOrderDiv = #minOrderDiv samp
          val (setup, rootsBar, frobPerm) =
            case sharedSetupOpt of
              SOME (s, rb, fr) => (s, rb, fr)
            | NONE =>
                let val s = initLocalSetup (poly, #bestPrime samp, #bestL samp, 16) in
                  (s, #rootsBar s, #frobPerm s)
                end
          val allowedBs = allowedBlockSizes (n, obsCts)
          (* Fast path: if allowedBs = [] (automatically primitive!) and Jordan triggers -> S_n or A_n! *)
          val jordanFast = List.null allowedBs andalso jordanTriggersAn (n, obsCts)
        in
          if jordanFast then
            let val grp = if isEv then PG.alt n else PG.sym n in
              (grp, setup, rootsBar, frobPerm, isEv)
            end
          else
            let
              (* Find all exact proper nontrivial subfields via certified p-adic LLL *)
              val subfields =
                if List.null allowedBs then []
                else
                  let
                    val locSetup = {
                      p = #p setup, degL = #degL setup, ext = #ext setup,
                      hPolyInt = #hPolyInt setup, ff = #ff setup,
                      rootsBar = rootsBar, frobPerm = frobPerm
                    }
                  in
                    findProperSubfields (poly, locSetup, allowedBs)
                  end
            in
              if List.null subfields then
                (* Primitive case *)
                if jordanTriggersAn (n, obsCts) then
                  let val grp = if isEv then PG.alt n else PG.sym n in
                    (grp, setup, rootsBar, frobPerm, isEv)
                  end
                else
                  let
                    val g0 = if isEv then PG.alt n else PG.sym n
                    val (gFinal, rootsFinal, frobFinal) =
                      stauduharDescend (bdg, poly, setup, rootsBar, frobPerm,
                        g0, true, isEv, minOrderDiv, obsCts, [])
                  in
                    (gFinal, setup, rootsFinal, frobFinal, isEv)
                  end
              else
                (* Imprimitive case: prune to maximal proper subfields (minimal block systems)
                   before constructing wreath products so redundant coarse wreaths like S_6 wr C_2
                   (order > 10^6) are never constructed! *)
                let
                  fun strictlyRefines (fine : int list list, coarse : int list list) : bool =
                    List.length fine > List.length coarse andalso
                    List.all (fn bf =>
                      List.exists (fn bc =>
                        List.all (fn x => List.exists (fn y => x = y) bc) bf) coarse) fine
                  val maxSubfields =
                    List.filter (fn sf =>
                      not (List.exists (fn other =>
                        strictlyRefines (#blocks other, #blocks sf)) subfields)) subfields
                  val subsSorted = sortBy (fn (a, b) => Int.compare (#degree b, #degree a)) maxSubfields
                  (* Compute Galois group of each subfield in exact block order *)
                  fun wreathForSubfield (sf : found_subfield) : PG.t * (PG.block_system * IntInf.int) =
                    let
                      val m = #degree sf
                      val blks = #blocks sf
                      val gSubPoly = #poly sf
                      val emb = #embedding sf
                      val ctx1 = makeUrCtx (#p setup, #hPolyInt setup, 1)
                      val (eInt, den) = RatPoly.clearDenom emb
                      (* If prime p divides denominator of emb or disc(gSubPoly), fall back to S_m or solve independently *)
                      val (gTopAligned, gTopOrd) =
                        case invModOpt (den, #p setup) of
                          NONE =>
                            let
                              val (gInd, _, _, _, _) = solveOverQ (bdg, gSubPoly, NONE)
                              val ord = PG.order gInd
                            in
                              (PG.sym m, ord)
                            end
                        | SOME denInv =>
                            let
                              val subRootsBar = Vector.fromList (List.map (fn blk =>
                                let val pt = List.hd blk in
                                  urScale (ctx1, denInv, urEvalIntPoly (ctx1, eInt, Vector.sub (rootsBar, pt - 1)))
                                end) blks)
                            in
                              if not (allDistinctUr subRootsBar) then
                                (PG.sym m, PG.order (PG.sym m))
                              else
                                let
                                  (* Frobenius on blocks *)
                                  val blkOf = Array.array (n, 0)
                                  val _ = List.foldl (fn (blk, idx) =>
                                    (List.app (fn pt => Array.update (blkOf, pt - 1, idx)) blk; idx + 1)) 0 blks
                                  val subFrob = Perm.fromImages (Vector.tabulate (m, fn j =>
                                    let val pt = List.hd (List.nth (blks, j)) in
                                      Array.sub (blkOf, Perm.apply (frobPerm, pt) - 1) + 1
                                    end))
                                  val (gSub, _, subRootsFinal, _, _) =
                                    solveOverQ (bdg, gSubPoly, SOME (setup, subRootsBar, subFrob))
                                  (* Find permutation sigma mapping subRootsBar -> subRootsFinal so gSub acts on blks! *)
                                  val permToFinal = Perm.fromImages (Vector.tabulate (m, fn j =>
                                    let
                                      val rj = Vector.sub (subRootsBar, j)
                                      fun find k =
                                        if k >= m then
                                          E.raiseError (E.Domain, "GaloisFk.wreathForSubfield", "subfield root mismatch")
                                        else if urEqual (Vector.sub (subRootsFinal, k), rj) then k + 1
                                        else find (k + 1)
                                    in
                                      find 0
                                    end))
                                  (* Since rFinal_k = rBar_{k^tau}, gSub acts on rFinal, so on rBar it is tau * gSub * tau^-1
                                     where permToFinal maps j -> k with rFinal_k = rBar_j, i.e. tau = permToFinal^-1.
                                     Thus g on rBar is permToFinal * gSub * permToFinal^-1 = conjugate(gSub, permToFinal^-1)! *)
                                  val gSubOnBlks = PG.conjugateSubgroup bdg (gSub, Perm.inv permToFinal)
                                in
                                  (gSubOnBlks, PG.order gSubOnBlks)
                                end
                            end
                      val wGrp = wreathOnBlocks (bdg, n, blks, gTopAligned)
                      val blkOfArr = Array.array (n, 0)
                      val _ = List.foldl (fn (blk, idx) =>
                        (List.app (fn pt => Array.update (blkOfArr, pt - 1, idx)) blk; idx + 1)) 0 blks
                      val bs = {blocks = blks, blockOf = Array.vector blkOfArr}
                    in
                      (wGrp, (bs, gTopOrd))
                    end
                  val wreaths = List.map wreathForSubfield subsSorted
                  val (w0, req0) = List.hd wreaths
                  val (gInit0, reqList) =
                    List.foldl (fn ((wi, reqi), (gAcc, rAcc)) =>
                      let
                        val gInter =
                          if PG.isSubgroup (gAcc, wi) then gAcc
                          else PB.intersection bdg (gAcc, wi)
                      in
                        (gInter, reqi :: rAcc)
                      end) (w0, [req0]) (List.tl wreaths)
                  val gInit = if isEv then intersectAlt (bdg, gInit0) else gInit0
                  (* Only enforce reqOrd where we computed exact gTopAligned (not S_m fallback) *)
                  val reqVerified =
                    List.filter (fn (bs, reqOrd) =>
                      PG.order (#image (PG.actionOnBlocks bdg (gInit, bs))) = reqOrd) reqList
                  val (gFinal, rootsFinal, frobFinal) =
                    stauduharDescend (bdg, poly, setup, rootsBar, frobPerm,
                      gInit, false, isEv, minOrderDiv, obsCts, reqVerified)
                in
                  (gFinal, setup, rootsFinal, frobFinal, isEv)
                end
            end
        end
    end

  fun galoisGroupQ (bdg : budget) (rawPoly : IntPoly.t) : t =
    let
      val poly = IntPoly.toMonic (IntPoly.primitivePart rawPoly)
      val (grp, setup, rootsBar, frobPerm, isEv) = solveOverQ (bdg, rawPoly, NONE)
      val (tid, gname) = identifyAndName (bdg, grp)
    in
      {poly = poly,
       deg = IntPoly.degree poly,
       grp = grp,
       setup = setup,
       rootsBar = rootsBar,
       frobPerm = frobPerm,
       defaultPrec = 16,
       isEvenFlag = isEv,
       transId = tid,
       grpName = gname}
    end

  fun galoisGroupRatPoly (bdg : budget) (p : RatPoly.t) : t =
    let val (ip, _) = RatPoly.clearDenom p in
      galoisGroupQ bdg ip
    end

  (* ---- Accessors ---- *)

  fun group (g : t) : PG.t = #grp g
  fun poly (g : t) : IntPoly.t = #poly g
  fun degree (g : t) : int = #deg g
  fun order (g : t) : IntInf.int = PG.order (#grp g)
  fun prime (g : t) : IntInf.int = #p (#setup g)
  fun unramDeg (g : t) : int = #degL (#setup g)
  fun localExt (g : t) : PE.ext = #ext (#setup g)

  fun rootsAtPrec (g : t, prec : int) : PE.elt vector =
    if prec < 1 then
      E.raiseError (E.Precision, "GaloisFk.rootsAtPrec", "precision must be >= 1")
    else
      let
        val setup = #setup g
        val lifted = liftSimpleRoots (#p setup, #hPolyInt setup, #ff setup, #poly g, #rootsBar g, prec)
      in
        Vector.map (fn u => urToPadicExt (setup, prec, u)) lifted
      end

  fun roots (g : t) : PE.elt vector = rootsAtPrec (g, #defaultPrec g)
  fun frobenius (g : t) : Perm.t = #frobPerm g
  fun transitiveId (g : t) : (int * int) option = #transId g
  fun name (g : t) : string = #grpName g
  fun provenance (_ : t) : E.provenance = E.Proven
  fun isEven (g : t) : bool = #isEvenFlag g
  fun isAbelian (g : t) : bool = PG.isAbelian (#grp g)
  fun isSolvable (bdg : budget) (g : t) : bool = PS.isSolvable bdg (#grp g)
  fun isPrimitive (g : t) : bool = PG.isPrimitive (#grp g)
  fun blockSystems (bdg : budget) (g : t) : PG.block_system list = PG.allBlocks bdg (#grp g)

  (* ---- Galois Subfields via p-adic Invariant Interpolation ---- *)

  fun subfieldForBlockSystem (bdg : budget, g : t, blks : int list list, hSub : PG.t) : subfield_entry =
    let
      val n = #deg g
      val m = List.length blks
    in
      if m = 1 then
        {degree = 1, poly = IntPoly.x, embedding = RatPoly.zero,
         blockSystem = blks, fixingSubgroup = #grp g}
      else if m = n then
        {degree = n, poly = #poly g, embedding = RatPoly.x,
         blockSystem = blks, fixingSubgroup = PG.stabilizer bdg (#grp g, 1)}
      else
        let
          val fPoly = #poly g
          val fRat = RatPoly.fromIntPoly fPoly
          val fDeriv = IntPoly.deriv fPoly
          val {u = fDerivInvRat, ...} = RatPoly.gcdExt (RatPoly.fromIntPoly fDeriv, fRat)
          val fDerivInvMod = #2 (RatPoly.divRem (fDerivInvRat, fRat))
          val setup = #setup g
          val p = #p setup
          val rBar = #rootsBar g
          val bSize = n div m
          val ctx1 = makeUrCtx (p, #hPolyInt setup, 1)
          fun mkPower k =
            IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i => if i = k then oneI else zeroI))
          fun mkPowerLin (k, c) =
            IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
              if i = k then oneI else if i = 1 then IntInf.fromInt c else zeroI))
          val candPsis =
            List.tabulate (bSize, fn i => mkPower (i + 1)) @
            List.concat (List.tabulate (Int.max (1, bSize), fn i =>
              let val k = i + 2 in
                List.tabulate (6, fn c => mkPowerLin (k, c + 1))
              end))
          fun pickPsi [] = IntPoly.x
            | pickPsi (psi :: rest) =
                let
                  val bSums = List.map (fn blk =>
                    List.foldl (fn (pt, acc) =>
                      urAdd (ctx1, acc, urEvalIntPoly (ctx1, psi, Vector.sub (rBar, pt - 1))))
                      (urZero ctx1) blk) blks
                  fun allDist [] = true
                    | allDist (x :: xs) =
                        not (List.exists (fn y => urEqual (x, y)) xs) andalso allDist xs
                in
                  if allDist bSums then psi else pickPsi rest
                end
          val psi = pickPsi candPsis
          val rBound = sharpRootBound fPoly
          val l1Norm =
            let
              fun go (i, acc) =
                if i > n then acc
                else go (i + 1, IntInf.+ (acc, IntInf.abs (IntPoly.coeff (fPoly, i))))
            in
              go (0, zeroI)
            end
          val rPsi = tschirnhausBound (psi, rBound)
          val bSumBound = IntInf.* (IntInf.fromInt bSize, rPsi)
          val coeffBound = IntInf.* (powInf (twoI, m), powInf (bSumBound, m))
          val lagBound = IntInf.* (IntInf.fromInt n,
            IntInf.* (bSumBound, IntInf.* (powInf (IntInf.+ (oneI, rBound), n - 1), l1Norm)))
          val prec = Int.max (16, ceilLogBase (p, IntInf.* (IntInf.fromInt 16,
                       IntInf.max (coeffBound, lagBound))) + 6)
          val lifted = liftSimpleRoots (p, #hPolyInt setup, #ff setup, fPoly, rBar, prec)
          val ctx = makeUrCtx (p, #hPolyInt setup, prec)
          val modPk = #modulus ctx
          val bSums = Vector.fromList (List.map (fn blk =>
            List.foldl (fn (pt, acc) =>
              urAdd (ctx, acc, urEvalIntPoly (ctx, psi, Vector.sub (lifted, pt - 1))))
              (urZero ctx) blk) blks)
          fun mulLin (polyArr : ur_elt vector, c : ur_elt) : ur_elt vector =
            let val d = Vector.length polyArr in
              Vector.tabulate (d + 1, fn i =>
                let
                  val hi = if i > 0 then Vector.sub (polyArr, i - 1) else urZero ctx
                  val lo = if i < d then urMul (ctx, c, Vector.sub (polyArr, i)) else urZero ctx
                in
                  urSub (ctx, hi, lo)
                end)
            end
          val gUr = Vector.foldl (fn (bs, acc) => mulLin (acc, bs))
                      (Vector.fromList [urOne ctx]) bSums
          val gInt = IntPoly.fromCoeffs
            (Vector.map (fn u => balancedMod (Vector.sub (u, 0), modPk)) gUr)
          val blkOf = Array.array (n, 0)
          val _ = List.foldl (fn (blk, idx) =>
            (List.app (fn pt => Array.update (blkOf, pt - 1, idx)) blk; idx + 1)) 0 blks
          val hArr = Array.array (n, urZero ctx)
          fun addTerm i =
            if i >= n then ()
            else
              let
                val ri = Vector.sub (lifted, i)
                val bi = Vector.sub (bSums, Array.sub (blkOf, i))
                val qArr = Array.array (n, urZero ctx)
                fun syn k =
                  if k < 0 then ()
                  else
                    let
                      val prev = if k = n - 1 then urOne ctx
                                 else urAdd (ctx, urFromInt (ctx, IntPoly.coeff (fPoly, k + 1)),
                                        urMul (ctx, ri, Array.sub (qArr, k + 1)))
                    in
                      Array.update (qArr, k, prev);
                      syn (k - 1)
                    end
                val () = syn (n - 1)
                fun accum k =
                  if k >= n then ()
                  else
                    (Array.update (hArr, k,
                       urAdd (ctx, Array.sub (hArr, k), urMul (ctx, bi, Array.sub (qArr, k))));
                     accum (k + 1))
              in
                accum 0;
                addTerm (i + 1)
              end
          val () = addTerm 0
          val hInt = IntPoly.fromCoeffs
            (Vector.map (fn u => balancedMod (Vector.sub (u, 0), modPk)) (Array.vector hArr))
          val emb = #2 (RatPoly.divRem (RatPoly.mul (RatPoly.fromIntPoly hInt, fDerivInvMod), fRat))
        in
          {degree = m, poly = gInt, embedding = emb,
           blockSystem = blks, fixingSubgroup = hSub}
        end
    end

  fun galoisSubfields (bdg : budget) (g : t) : subfield_entry list =
    let
      val n = #deg g
      val grp = #grp g
      val trivAll = [List.tabulate (n, fn i => i + 1)]
      val trivSingle = List.tabulate (n, fn i => [i + 1])
      val nontrivial = PG.allBlocks bdg grp
      val midEntries =
        List.map (fn bs =>
          let
            val blks = #blocks bs
            val b1 = List.hd blks
            val hSub = PB.setStabilizer bdg (grp, b1)
          in
            subfieldForBlockSystem (bdg, g, blks, hSub)
          end) nontrivial
      val baseEntry = subfieldForBlockSystem (bdg, g, trivAll, grp)
      val topEntry = subfieldForBlockSystem (bdg, g, trivSingle, PG.stabilizer bdg (grp, 1))
      val all =
        if n = 1 then [baseEntry]
        else baseEntry :: midEntries @ [topEntry]
    in
      sortBy (fn (a, b) => Int.compare (#degree a, #degree b)) all
    end

  fun fixedSubfield (bdg : budget) (g : t, sub : PG.t) : subfield_entry =
    let
      val grp = #grp g
      val stab1 = PG.stabilizer bdg (grp, 1)
    in
      if not (PG.isSubgroup (sub, grp)) orelse not (PG.isSubgroup (stab1, sub)) then
        E.raiseError (E.Domain, "GaloisFk.fixedSubfield",
          "subgroup must satisfy Stab_G(1) <= sub <= Gal(f)")
      else
        let
          val b1 = PG.orbit (sub, 1)
          val {transversals, ...} = PG.actionOnCosets bdg (grp, sub)
          val rawBlks =
            List.tabulate (Vector.length transversals, fn i =>
              let val tau = Vector.sub (transversals, i) in
                sortBy Int.compare (List.map (fn pt => Perm.apply (tau, pt)) b1)
              end)
          val blks = sortBy (fn (a, b) => Int.compare (List.hd a, List.hd b)) rawBlks
        in
          subfieldForBlockSystem (bdg, g, blks, sub)
        end
    end

  (* ---- Dokchitser Conjugacy-Class Polynomials Gamma_C(T) ---- *)

  fun conjugacyClassPolys (bdg : budget) (g : t, hPoly : IntPoly.t) : (PS.conj_class * IntPoly.t) list =
    let
      val grp = #grp g
      val n = #deg g
      val setup = #setup g
      val p = #p setup
      val ccs = PS.conjugacyClasses bdg grp
      val rBound = sharpRootBound (#poly g)
      val hBound = tschirnhausBound (hPoly, rBound)
      val gammaBound = IntInf.* (IntInf.fromInt n, IntInf.* (hBound, rBound))
      val maxCls = List.foldl (fn (cc, mx) => Int.max (mx, IntInf.toInt (#length cc))) 1 ccs
      val coeffBound = IntInf.* (powInf (twoI, maxCls), powInf (IntInf.max (oneI, gammaBound), maxCls))
      val prec = Int.max (16, ceilLogBase (p, IntInf.* (IntInf.fromInt 16, coeffBound)) + 4)
      val lifted = liftSimpleRoots (p, #hPolyInt setup, #ff setup, #poly g, #rootsBar g, prec)
      val ctx = makeUrCtx (p, #hPolyInt setup, prec)
      val modPk = #modulus ctx
      val hVals = Vector.map (fn r => urEvalIntPoly (ctx, hPoly, r)) lifted

      (* Enumerate elements of conjugacy class C via orbit under G-conjugation *)
      val gGens = PG.generators grp
      fun classElements (rep : Perm.t) : Perm.t list =
        let
          fun bfs ([], vis) = vis
            | bfs (q :: qs, vis) =
                let
                  val (qs', vis') =
                    List.foldl (fn (gg, (qa, va)) =>
                      let val nxt = Perm.conjugate (q, gg) in
                        if List.exists (fn x => x = nxt) va then (qa, va)
                        else (nxt :: qa, nxt :: va)
                      end) (qs, vis) gGens
                in
                  bfs (qs', vis')
                end
        in
          bfs ([rep], [rep])
        end

      fun gammaOfPerm (sigma : Perm.t) : ur_elt =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val term = urMul (ctx, Vector.sub (hVals, i),
                             Vector.sub (lifted, Perm.apply (sigma, i + 1) - 1))
              in
                go (i + 1, urAdd (ctx, acc, term))
              end
        in
          go (0, urZero ctx)
        end

      fun mulLin (polyArr : ur_elt vector, c : ur_elt) : ur_elt vector =
        let val d = Vector.length polyArr in
          Vector.tabulate (d + 1, fn i =>
            let
              val hi = if i > 0 then Vector.sub (polyArr, i - 1) else urZero ctx
              val lo = if i < d then urMul (ctx, c, Vector.sub (polyArr, i)) else urZero ctx
            in
              urSub (ctx, hi, lo)
            end)
        end
    in
      List.map (fn cc =>
        let
          val elems = classElements (#rep cc)
          val gUr = List.foldl (fn (sigma, acc) => mulLin (acc, gammaOfPerm sigma))
                      (Vector.fromList [urOne ctx]) elems
          val gInt = IntPoly.fromCoeffs
            (Vector.map (fn u => balancedMod (Vector.sub (u, 0), modPk)) gUr)
        in
          (cc, gInt)
        end) ccs
    end

  (* ---- Galois Groups over Number Fields K (`galoisGroupNf`) ---- *)

  fun galoisGroupNf (bdg : budget) (k : Nf.t, relPoly : Nf.elt PolyCtx.poly) : nf_galois_result =
    let
      val m = PolyCtx.degree relPoly
      val () =
        if m < 1 then
          E.raiseError (E.Domain, "GaloisFk.galoisGroupNf", "relative polynomial must have degree >= 1")
        else ()
      val d = Nf.degree k
    in
      if d = 1 then
        let
          val ratP = RatPoly.fromCoeffs (Vector.map (fn c => Vector.sub (Nf.toCoords c, 0)) relPoly)
          val res = galoisGroupRatPoly bdg ratP
        in
          {group = group res, degree = m, order = order res,
           transitiveId = transitiveId res, name = name res, frobenius = frobenius res}
        end
      else
        let
          val (_, facs) = Nf.factorPoly (k, relPoly)
          val () =
            if List.length facs <> 1 orelse #2 (List.hd facs) <> 1 then
              E.raiseError (E.NotIrreducible, "GaloisFk.galoisGroupNf",
                "relative polynomial must be irreducible over K")
            else ()
        in
          if m = 1 then
            {group = PG.trivial 1, degree = 1, order = oneI,
             transitiveId = SOME (1, 1), name = "C1", frobenius = Perm.identity 1}
          else if m = 2 then
            let val g = PG.sym 2 in
              {group = g, degree = 2, order = twoI,
               transitiveId = SOME (2, 1), name = "C2", frobenius = Perm.fromCycles (2, [[1, 2]])}
            end
          else
            let
              val fctx = Nf.fieldCtx k
              val monP = PolyCtx.makeMonic fctx relPoly
              val discK = PolyCtx.disc fctx monP
              val isEv = Option.isSome (Nf.eltIsSquare (k, discK))
            in
              if m = 3 then
                let
                  val g = if isEv then PG.alt 3 else PG.sym 3
                  val (tid, nm) = identifyAndName (bdg, g)
                  val fr = if isEv then Perm.fromCycles (3, [[1, 2, 3]]) else Perm.fromCycles (3, [[1, 2]])
                in
                  {group = g, degree = 3, order = PG.order g,
                   transitiveId = tid, name = nm, frobenius = fr}
                end
              else
                (* Scale y -> scaleD * y so coefficients lie in O_K (integer basis coordinates) *)
                let
                  val denLcm =
                    Vector.foldl (fn (c, acc) =>
                      Vector.foldl (fn (q, a2) => FactorInt.lcm (a2, R.den q)) acc (Nf.toCoords c))
                      oneI monP
                  val intCoeffsK =
                    Vector.tabulate (m + 1, fn i =>
                      let
                        val sc = powInf (denLcm, m - i)
                        val cs = Nf.toCoords (Vector.sub (monP, i))
                      in
                        Vector.map (fn q =>
                          IntInf.quot (IntInf.* (R.num q, sc), R.den q)) cs
                      end)
                  val tkPoly = Nf.pol k
                  val discTK = IntPoly.disc tkPoly
                  val zkPolys = Nf.zk k
                  val zkDenLcm =
                    Vector.foldl (fn (zp, acc) =>
                      let val (_, den) = RatPoly.clearDenom zp in FactorInt.lcm (acc, den) end)
                      oneI zkPolys

                  (* Evaluate O_K element (given in zk coords) at root a of T_K mod M *)
                  fun evalZkAt (coords : IntInf.int vector, a : IntInf.int, modulus : IntInf.int) : IntInf.int =
                    let
                      fun go (j, acc) =
                        if j >= d then acc
                        else
                          let
                            val cj = Vector.sub (coords, j)
                            val (zpInt, zpDen) = RatPoly.clearDenom (Vector.sub (zkPolys, j))
                            val zVal =
                              let
                                val dz = IntPoly.degree zpInt
                                fun horner (idx, hAcc) =
                                  if idx < 0 then hAcc
                                  else horner (idx - 1,
                                    IntInf.mod (IntInf.+ (IntInf.* (hAcc, a), IntPoly.coeff (zpInt, idx)), modulus))
                              in
                                IntInf.mod (IntInf.* (horner (dz, zeroI), invMod (zpDen, modulus)), modulus)
                              end
                          in
                            go (j + 1, IntInf.mod (IntInf.+ (acc, IntInf.* (cj, zVal)), modulus))
                          end
                    in
                      go (0, zeroI)
                    end

                  fun specPolyMod (a : IntInf.int, modulus : IntInf.int) : IntPoly.t =
                    IntPoly.fromCoeffs (Vector.tabulate (m + 1, fn i =>
                      evalZkAt (Vector.sub (intCoeffsK, i), a, modulus)))

                  (* Sample split primes p of K to gather Frobenius cycle types and pick best split prime *)
                  fun sampleNfPrimes (p, seen, cts, ordDiv, bestOpt) =
                    if seen >= 28 then (cts, ordDiv, bestOpt)
                    else if IntInf.rem (discTK, p) = zeroI orelse IntInf.rem (zkDenLcm, p) = zeroI then
                      sampleNfPrimes (Prime.nextPrime (IntInf.+ (p, oneI)), seen, cts, ordDiv, bestOpt)
                    else
                      let val rootsTK = PolyCtx.rootsModPrime (p, tkPoly) in
                        if List.length rootsTK <> d then
                          sampleNfPrimes (Prime.nextPrime (IntInf.+ (p, oneI)), seen, cts, ordDiv, bestOpt)
                        else
                          let
                            val (cts', ordDiv', bestOpt') =
                              List.foldl (fn (a, (cAcc, oAcc, bAcc)) =>
                                let
                                  val gp = specPolyMod (a, p)
                                  val dgp = IntPoly.deriv gp
                                  val ff1 = FF.init (p, 1)
                                  val ffc = FF.finiteFieldCtx ff1
                                  val gpFF = Vector.map (fn c => FF.ofInt (ff1, c)) (IntPoly.toCoeffs gp)
                                  val dgpFF = Vector.map (fn c => FF.ofInt (ff1, c)) (IntPoly.toCoeffs dgp)
                                  val gGcd = PolyCtx.gcd (#field ffc) (gpFF, dgpFF)
                                in
                                  if PolyCtx.degree gGcd > 0 then (cAcc, oAcc, bAcc)
                                  else
                                    let
                                      val degs = factorDegreesModP (p, gp)
                                      val lVal = List.foldl (fn (x, y) => lcmInt (x, y)) 1 degs
                                      val oAcc' = FactorInt.lcm (oAcc, orderOfCycleType degs)
                                      val bAcc' =
                                        case bAcc of
                                          NONE => SOME (p, a, lVal)
                                        | SOME (_, _, bl) => if lVal < bl then SOME (p, a, lVal) else bAcc
                                    in
                                      (degs :: cAcc, oAcc', bAcc')
                                    end
                                end) (cts, ordDiv, bestOpt) rootsTK
                          in
                            sampleNfPrimes (Prime.nextPrime (IntInf.+ (p, oneI)), seen + 1, cts', ordDiv', bestOpt')
                          end
                      end

                  val initDiv = if isEv then IntInf.fromInt m else FactorInt.lcm (IntInf.fromInt m, twoI)
                  val (rawCts, minOrderDiv, bestSplitOpt) = sampleNfPrimes (IntInf.fromInt 5, 0, [], initDiv, NONE)
                  val obsCts = dedupSorted (fn (a, b) => cmpIntList (a, b) = EQUAL) (sortBy cmpIntList rawCts)
                  val (bestP, bestA0, bestL) =
                    case bestSplitOpt of
                      SOME x => x
                    | NONE => E.raiseError (E.Precision, "GaloisFk.galoisGroupNf", "failed to find split unramified prime")

                  (* Compute max Cauchy root bound across all complex embeddings of K *)
                  val rBoundK =
                    let
                      val oneB = RealBall.one
                      fun coeffMaxAbs i =
                        let
                          val cs = Vector.sub (intCoeffsK, i)
                          val eltK = Nf.fromCoords (Vector.map R.fromIntInf cs)
                          val embs = Nf.eltEmbed 64 (k, eltK)
                        in
                          Vector.foldl (fn (z, mx) =>
                            let
                              val a = ComplexBall.abs 64 z
                              val up = BigFloat.toReal (BigFloat.ToPosInf, RealBall.mid a) +
                                       Mag.toReal (RealBall.rad a) + 1.0
                            in
                              if up > mx then up else mx
                            end) 0.0 embs
                        end
                      val mxR = List.foldl (fn (i, mx) => Real.max (mx, coeffMaxAbs i)) 1.0 (List.tabulate (m, fn i => i))
                      val _ = oneB
                    in
                      IntInf.fromInt (Real.ceil (1.0 + mxR) + 2)
                    end

                  (* Lift root a of T_K to Z_p at precision prec, then lift roots of g_a in Q_{p^L} *)
                  fun liftA (prec : int) : IntInf.int =
                    let
                      val dfT = IntPoly.deriv tkPoly
                      fun go (curP, a) =
                        if curP >= prec then IntInf.mod (a, powInf (bestP, prec))
                        else
                          let
                            val nxtP = Int.min (2 * curP, prec)
                            val modN = powInf (bestP, nxtP)
                            fun ev poly =
                              let
                                val dp = IntPoly.degree poly
                                fun h (i, acc) =
                                  if i < 0 then acc
                                  else h (i - 1, IntInf.mod (IntInf.+ (IntInf.* (acc, a), IntPoly.coeff (poly, i)), modN))
                              in
                                h (dp, zeroI)
                              end
                            val fv = ev tkPoly
                            val dfv = ev dfT
                            val a' = IntInf.mod (IntInf.- (a, IntInf.* (fv, invMod (dfv, modN))), modN)
                          in
                            go (nxtP, a')
                          end
                    in
                      go (1, bestA0)
                    end

                  val gpModP = specPolyMod (bestA0, bestP)
                  val setup = initLocalSetup (gpModP, bestP, bestL, 16)
                  val rootsBar0 = #rootsBar setup
                  val frob0 = #frobPerm setup

                  (* Lift roots of g(y)|_{theta -> a_prec} in Q_{p^L} to prec digits *)
                  fun liftRelRoots (rBar : ur_elt vector, prec : int) : ur_elt vector * IntInf.int =
                    let
                      val aPrec = liftA prec
                      val modPk = powInf (bestP, prec)
                      val gPrec = specPolyMod (aPrec, modPk)
                      val lifted = liftSimpleRoots (bestP, #hPolyInt setup, #ff setup, gPrec, rBar, prec)
                    in
                      (lifted, aPrec)
                    end

                  (* Recognize if v0 in Z/p^prec Z is the a-embedding of an O_K element of archimedean norm <= bInv *)
                  fun recognizeInOk (v0 : IntInf.int, aPrec : IntInf.int, prec : int, bInv : IntInf.int)
                      : IntInf.int vector option =
                    let
                      val modPk = powInf (bestP, prec)
                      val wVals = Vector.tabulate (d, fn j =>
                        let
                          val eVec = Vector.tabulate (d, fn idx => if idx = j then oneI else zeroI)
                        in
                          evalZkAt (eVec, aPrec, modPk)
                        end)
                      (* Left kernel of (d + 2) x 1 matrix [w_0(a), ..., w_{d-1}(a), -v0, p^prec]^T *)
                      val colRows = Vector.tabulate (d + 2, fn r =>
                        if r < d then Vector.fromList [Vector.sub (wVals, r)]
                        else if r = d then Vector.fromList [IntInf.mod (IntInf.~ v0, modPk)]
                        else Vector.fromList [modPk])
                      val ker = IntMat.kerInt (IntMat.fromRows colRows)
                      (* Project first d+1 coords: [c_0, ..., c_{d-1}, c_d] *)
                      val latMat = IntMat.fromRows (Vector.tabulate (IntMat.rows ker, fn r =>
                        Vector.tabulate (d + 1, fn c => IntMat.sub (ker, r, c))))
                      val tMat = Lattice.lll {delta = R.make (IntInf.fromInt 3, IntInf.fromInt 4), removeDeps = false} latMat
                      val red = IntMat.toRows (IntMat.mul (tMat, latMat))
                      val maxB = Real.fromLargeInt (IntInf.toLarge bInv) + 1.5
                      fun checkRow i =
                        if i >= Vector.length red then NONE
                        else
                          let
                            val row = Vector.sub (red, i)
                            val cd = Vector.sub (row, d)
                          in
                            if cd = oneI orelse cd = IntInf.~ oneI then
                              let
                                val sgn = cd
                                val cs = Vector.tabulate (d, fn j => IntInf.* (sgn, Vector.sub (row, j)))
                                val eltK = Nf.fromCoords (Vector.map R.fromIntInf cs)
                                val embs = Nf.eltEmbed 64 (k, eltK)
                                val withinBound =
                                  Vector.all (fn z =>
                                    let
                                      val ab = ComplexBall.abs 64 z
                                      val lo = BigFloat.toReal (BigFloat.ToNegInf, RealBall.mid ab) -
                                               Mag.toReal (RealBall.rad ab)
                                    in
                                      lo <= maxB
                                    end) embs
                              in
                                if withinBound then SOME cs else checkRow (i + 1)
                              end
                            else checkRow (i + 1)
                          end
                    in
                      checkRow 0
                    end

                  (* Stauduhar descent over K *)
                  fun stauduharTestNf (rBar : ur_elt vector, frob : Perm.t, g : PG.t, h : PG.t) : Perm.t option =
                    let
                      val idxInt = IntInf.toInt (PG.index (g, h))
                      val () = GroupBudget.checkCosets (bdg, "GaloisFk.galoisGroupNf", idxInt)
                      val {transversals, ...} = PG.actionOnCosets bdg (g, h)
                      val fixedTaus =
                        List.mapPartial (fn i =>
                          let
                            val tau = Vector.sub (transversals, i)
                            val cf = Perm.compose (Perm.compose (tau, frob), Perm.inv tau)
                          in
                            if PG.member (h, cf) then SOME tau else NONE
                          end) (List.tabulate (Vector.length transversals, fn i => i))
                    in
                      if List.null fixedTaus then NONE
                      else
                        let
                          val inv = buildRelativeInvariant (bdg, g, h)
                          val ctx1 = makeUrCtx (bestP, #hPolyInt setup, 1)
                          fun tryT [] = NONE
                            | tryT (tPoly :: restT) =
                                let val tBar = Vector.map (fn r => urEvalIntPoly (ctx1, tPoly, r)) rBar in
                                  if not (allDistinctUr tBar) then tryT restT
                                  else
                                    let
                                      val rtB = tschirnhausBound (tPoly, rBoundK)
                                      val bInv = boundInv (inv, rtB)
                                      val wPrec = Int.max (20, (d + 2) * (ceilLogBase (bestP, IntInf.* (IntInf.fromInt 16, bInv)) + 2))
                                      val (rW, aW) = liftRelRoots (rBar, wPrec)
                                      val ctxW = makeUrCtx (bestP, #hPolyInt setup, wPrec)
                                      val tW = Vector.map (fn r => urEvalIntPoly (ctxW, tPoly, r)) rW
                                      val cands =
                                        List.mapPartial (fn tau =>
                                          let val v = evalInvUr (ctxW, inv, permuteVec (tW, tau)) in
                                            if not (urIsBase v) then NONE
                                            else
                                              case recognizeInOk (Vector.sub (v, 0), aW, wPrec, bInv) of
                                                SOME cs => SOME (tau, cs)
                                              | NONE => NONE
                                          end) fixedTaus
                                    in
                                      case cands of
                                        [] => NONE
                                      | _ =>
                                          let
                                            fun checkOne ([], collided) =
                                                  if collided then tryT restT else NONE
                                              | checkOne ((tauStar, cs) :: rc, collided) =
                                                  let
                                                    val valModP = urFromInt (ctx1, evalZkAt (cs, bestA0, bestP))
                                                    val valModW = urFromInt (ctxW, evalZkAt (cs, aW, #modulus ctxW))
                                                    val lenT = Vector.length transversals
                                                    fun scan i =
                                                      if i >= lenT then (true, false)
                                                      else
                                                        let val tau = Vector.sub (transversals, i) in
                                                          if tau = tauStar then scan (i + 1)
                                                          else if not (urEqual (evalInvUr (ctx1, inv, permuteVec (tBar, tau)), valModP)) then
                                                            scan (i + 1)
                                                          else if urEqual (evalInvUr (ctxW, inv, permuteVec (tW, tau)), valModW) then
                                                            (false, true)
                                                          else scan (i + 1)
                                                        end
                                                    val (simple, col) = scan 0
                                                  in
                                                    if col then checkOne (rc, true)
                                                    else if simple then
                                                      (* Certify at doubled precision *)
                                                      let
                                                        val cPrec = wPrec * 2
                                                        val (rC, aC) = liftRelRoots (rBar, cPrec)
                                                        val ctxC = makeUrCtx (bestP, #hPolyInt setup, cPrec)
                                                        val tC = Vector.map (fn r => urEvalIntPoly (ctxC, tPoly, r)) rC
                                                        val vc = evalInvUr (ctxC, inv, permuteVec (tC, tauStar))
                                                        val expected = evalZkAt (cs, aC, #modulus ctxC)
                                                      in
                                                        if urIsBase vc andalso Vector.sub (vc, 0) = expected
                                                        then SOME tauStar
                                                        else checkOne (rc, collided)
                                                      end
                                                    else checkOne (rc, collided)
                                                  end
                                          in
                                            checkOne (cands, false)
                                          end
                                    end
                                end
                        in
                          tryT tschirnhausPolys
                        end
                    end

                  fun descendNf (g : PG.t, rBar : ur_elt vector, frob : Perm.t, mustPrim : bool) : PG.t * Perm.t =
                    if PG.order g = IntInf.fromInt m orelse PG.order g = minOrderDiv then (g, frob)
                    else
                      let
                        val subs = maximalTransitiveSubgroups (bdg, g, mustPrim, isEv, minOrderDiv, obsCts, [])
                        fun go [] = (g, frob)
                          | go (h :: hs) =
                              case stauduharTestNf (rBar, frob, g, h) of
                                NONE => go hs
                              | SOME tau =>
                                  let
                                    val rBar' = permuteVec (rBar, tau)
                                    val frob' = Perm.compose (Perm.compose (tau, frob), Perm.inv tau)
                                  in
                                    descendNf (h, rBar', frob', mustPrim)
                                  end
                      in
                        go subs
                      end

                  val allowedBs = allowedBlockSizes (m, obsCts)
                  val (gFinal, frobFinal) =
                    if List.null allowedBs andalso jordanTriggersAn (m, obsCts) then
                      (if isEv then PG.alt m else PG.sym m, frob0)
                    else
                      let
                        val g0 = if isEv then PG.alt m else PG.sym m
                        val mustPrim = List.null allowedBs
                      in
                        (* If not automatically primitive, descend through ALL transitive subgroups
                           (including wreath products!) cleanly. *)
                        if not mustPrim andalso m <= 12 andalso IntInf.> (PG.order g0, IntInf.fromInt 400) then
                          (* First test wreath maximal imprimitive subgroups before primitive ones *)
                          let
                            val wreathSubs =
                              List.map (fn b =>
                                let
                                  val mb = m div b
                                  val blks = List.tabulate (mb, fn j => List.tabulate (b, fn i => j * b + i + 1))
                                  val w = wreathOnBlocks (bdg, m, blks, PG.sym mb)
                                in
                                  if isEv then intersectAlt (bdg, w) else w
                                end) allowedBs
                            fun tryWreath [] = descendNf (g0, rootsBar0, frob0, true)
                              | tryWreath (w :: ws) =
                                  if not (groupMatchesCycleTypes (bdg, w, obsCts)) then tryWreath ws
                                  else
                                    case stauduharTestNf (rootsBar0, frob0, g0, w) of
                                      NONE => tryWreath ws
                                    | SOME tau =>
                                        let
                                          val r' = permuteVec (rootsBar0, tau)
                                          val fr' = Perm.compose (Perm.compose (tau, frob0), Perm.inv tau)
                                        in
                                          descendNf (w, r', fr', false)
                                        end
                          in
                            tryWreath wreathSubs
                          end
                        else
                          descendNf (g0, rootsBar0, frob0, mustPrim)
                      end
                  val (tid, nm) = identifyAndName (bdg, gFinal)
                in
                  {group = gFinal, degree = m, order = PG.order gFinal,
                   transitiveId = tid, name = nm, frobenius = frobFinal}
                end
            end
        end
    end

  (* ---- Power-Series Arithmetic over UR ring (Z/p^k Z)[t]/(h)[[u]] / (u^D) ---- *)

  type ps_elt = ur_elt vector (* length D: coefficients of u^0 .. u^(D-1) *)

  fun psZero (ctx : ur_ctx, d : int) : ps_elt =
    Vector.tabulate (d, fn _ => urZero ctx)

  fun psOne (ctx : ur_ctx, d : int) : ps_elt =
    Vector.tabulate (d, fn i => if i = 0 then urOne ctx else urZero ctx)

  fun psConst (ctx : ur_ctx, d : int, c : ur_elt) : ps_elt =
    Vector.tabulate (d, fn i => if i = 0 then c else urZero ctx)

  fun psAdd (ctx : ur_ctx, a : ps_elt, b : ps_elt) : ps_elt =
    Vector.tabulate (Vector.length a, fn i => urAdd (ctx, Vector.sub (a, i), Vector.sub (b, i)))

  fun psSub (ctx : ur_ctx, a : ps_elt, b : ps_elt) : ps_elt =
    Vector.tabulate (Vector.length a, fn i => urSub (ctx, Vector.sub (a, i), Vector.sub (b, i)))

  fun psMul (ctx : ur_ctx, a : ps_elt, b : ps_elt) : ps_elt =
    let val d = Vector.length a in
      Vector.tabulate (d, fn k =>
        let
          fun sum (i, acc) =
            if i > k then acc
            else sum (i + 1, urAdd (ctx, acc, urMul (ctx, Vector.sub (a, i), Vector.sub (b, k - i))))
        in
          sum (0, urZero ctx)
        end)
    end

  fun psPow (ctx : ur_ctx, a : ps_elt, e : int) : ps_elt =
    let
      val d = Vector.length a
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then psMul (ctx, acc, base) else acc
          in go (psMul (ctx, base, base), k div 2, acc') end
    in
      go (a, e, psOne (ctx, d))
    end

  fun psInv (ctx : ur_ctx, ff : FF.field, a : ps_elt) : ps_elt =
    let
      val d = Vector.length a
      val inv0 = urInv (ctx, ff, Vector.sub (a, 0))
      val arr = Array.array (d, urZero ctx)
      val () = Array.update (arr, 0, inv0)
      fun fill k =
        if k >= d then ()
        else
          let
            fun sum (j, acc) =
              if j > k then acc
              else sum (j + 1, urAdd (ctx, acc, urMul (ctx, Vector.sub (a, j), Array.sub (arr, k - j))))
            val s = sum (1, urZero ctx)
          in
            Array.update (arr, k, urNeg (ctx, urMul (ctx, inv0, s)));
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun psEvalBivPoly (ctx : ur_ctx, coeffs : ps_elt vector, x : ps_elt) : ps_elt =
    let
      val deg = Vector.length coeffs - 1
      val d = Vector.length x
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, psAdd (ctx, psMul (ctx, acc, x), Vector.sub (coeffs, i)))
    in
      if deg < 0 then psZero (ctx, d) else go (deg, psZero (ctx, d))
    end

  fun psEvalIntPoly (ctx : ur_ctx, p : IntPoly.t, x : ps_elt) : ps_elt =
    let
      val deg = IntPoly.degree p
      val d = Vector.length x
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, psAdd (ctx, psMul (ctx, acc, x), psConst (ctx, d, urFromInt (ctx, IntPoly.coeff (p, i)))))
    in
      if deg < 0 then psZero (ctx, d) else go (deg, psZero (ctx, d))
    end

  fun evalInvPs (ctx : ur_ctx, inv : invariant, xs : ps_elt vector) : ps_elt =
    let val d = Vector.length (Vector.sub (xs, 0)) in
      case inv of
        InvSumMonos monos =>
          List.foldl (fn (mono, acc) =>
            let
              val term = List.foldl (fn ((pt, e), pAcc) =>
                psMul (ctx, pAcc, psPow (ctx, Vector.sub (xs, pt - 1), e))) (psOne (ctx, d)) mono
            in
              psAdd (ctx, acc, term)
            end) (psZero (ctx, d)) monos
      | InvBlockDiffProd blks =>
          List.foldl (fn (blk, acc) =>
            let
              fun pairs [] a = a
                | pairs (u :: us) a =
                    let
                      val xu = Vector.sub (xs, u - 1)
                      val a' = List.foldl (fn (v, pAcc) =>
                        psMul (ctx, pAcc, psSub (ctx, xu, Vector.sub (xs, v - 1)))) a us
                    in
                      pairs us a'
                    end
            in
              pairs blk acc
            end) (psOne (ctx, d)) blks
      | InvBlockDiffSum blks =>
          List.foldl (fn (blk, acc) =>
            let
              fun pairs [] a = a
                | pairs (u :: us) a =
                    let
                      val xu = Vector.sub (xs, u - 1)
                      val a' = List.foldl (fn (v, pAcc) =>
                        psMul (ctx, pAcc, psSub (ctx, xu, Vector.sub (xs, v - 1)))) a us
                    in
                      pairs us a'
                    end
            in
              psAdd (ctx, acc, pairs blk (psOne (ctx, d)))
            end) (psZero (ctx, d)) blks
      | InvBlockCompose (blks, outerInv) =>
          let
            val ys = Vector.fromList (List.map (fn blk =>
              List.foldl (fn (pt, acc) => psAdd (ctx, acc, Vector.sub (xs, pt - 1))) (psZero (ctx, d)) blk) blks)
          in
            evalInvPs (ctx, outerInv, ys)
          end
    end

  (* ---- Galois Groups over Q(t) (`galoisGroupFunField`) ---- *)

  fun galoisGroupFunField (bdg : budget) (poly : R.t RatFunc.rfrac PolyCtx.poly) : funfield_galois_result =
    let
      val n = PolyCtx.degree poly
      val () =
        if n < 1 then
          E.raiseError (E.Domain, "GaloisFk.galoisGroupFunField", "polynomial must have degree >= 1")
        else ()
      val (_, facs) = PolyFactor.factorRatFuncQ poly
      val () =
        if List.length facs <> 1 orelse #2 (List.hd facs) <> 1 then
          E.raiseError (E.NotIrreducible, "GaloisFk.galoisGroupFunField",
            "polynomial must be irreducible over Q(t)")
        else ()
    in
      if n = 1 then
        {group = PG.trivial 1, degree = 1, order = oneI,
         transitiveId = SOME (1, 1), name = "C1", basePoint = zeroI}
      else if n = 2 then
        {group = PG.sym 2, degree = 2, order = twoI,
         transitiveId = SOME (2, 1), name = "C2", basePoint = zeroI}
      else
        let
          val qCtx = RingCtx.ratFieldCtx
          val rfCtx = RatFunc.fieldCtx qCtx
          val monP = PolyCtx.makeMonic rfCtx poly
          (* Clear rational function denominators by scaling y -> D(t) * y *)
          val denPoly =
            Vector.foldl (fn (rf, acc) =>
              PolyCtx.lcm qCtx (acc, RatFunc.denominator rf)) (Vector.fromList [R.one]) monP
          (* Also clear integer denominators across all coefficients *)
          fun polyDenom (p : R.t PolyCtx.poly) : IntInf.int =
            Vector.foldl (fn (q, a) => FactorInt.lcm (a, R.den q)) oneI p
          val scaledRatPolys =
            Vector.tabulate (n + 1, fn i =>
              let
                val rf = Vector.sub (monP, i)
                val num = RatFunc.numerator rf
                val den = RatFunc.denominator rf
                val (qD, _) = PolyCtx.divRem qCtx (denPoly, den)
                val recPow =
                  let
                    fun pw (k, acc) = if k <= 0 then acc else pw (k - 1, PolyCtx.mul (#ring qCtx) (acc, denPoly))
                  in
                    pw (n - i - 1, Vector.fromList [R.one])
                  end
              in
                if i = n then Vector.fromList [R.one]
                else PolyCtx.mul (#ring qCtx) (num, PolyCtx.mul (#ring qCtx) (qD, recPow))
              end)
          val intDenLcm =
            Vector.foldl (fn (p, acc) => FactorInt.lcm (acc, polyDenom p)) oneI scaledRatPolys
          (* Monic F(t, y) = sum_{i=0}^n c_i(t) y^i in Z[t][y] *)
          val fIntT : IntPoly.t vector =
            Vector.tabulate (n + 1, fn i =>
              let
                val sc = powInf (intDenLcm, n - i)
                val p = Vector.sub (scaledRatPolys, i)
              in
                IntPoly.fromCoeffs (Vector.map (fn q =>
                  IntInf.quot (IntInf.* (R.num q, sc), R.den q)) p)
              end)

          (* Check discriminant squareness in Q(t) *)
          val discRf = PolyCtx.disc rfCtx monP
          fun isRatPolySquare (p : R.t PolyCtx.poly) : bool =
            if PolyCtx.degree p < 0 then false
            else
              let
                val (lc, fs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)
                val lcSq = isSquareInt (R.num lc) andalso isSquareInt (R.den lc)
              in
                lcSq andalso List.all (fn (_, mult) => mult mod 2 = 0) fs
              end
          val isEv =
            isRatPolySquare (RatFunc.numerator discRf) andalso
            isRatPolySquare (RatFunc.denominator discRf)
        in
          if n = 3 then
            let
              val g = if isEv then PG.alt 3 else PG.sym 3
              val (tid, nm) = identifyAndName (bdg, g)
            in
              {group = g, degree = 3, order = PG.order g,
               transitiveId = tid, name = nm, basePoint = zeroI}
            end
          else
            let
              fun specAtT (t0 : IntInf.int) : IntPoly.t =
                IntPoly.fromCoeffs (Vector.tabulate (n + 1, fn i =>
                  IntPoly.eval (Vector.sub (fIntT, i), t0)))
              (* Sample unramified integer specializations t0 = 0, 1, -1, 2, -2, ... *)
              fun sampleTs (k, accCts, ordDiv, bestOpt) =
                if k > 24 then (accCts, ordDiv, bestOpt)
                else
                  let
                    val t0 = IntInf.fromInt (if k = 0 then 0 else if k mod 2 = 1 then (k + 1) div 2 else ~(k div 2))
                    val ft = specAtT t0
                    val dft = IntPoly.disc ft
                  in
                    if dft = zeroI then sampleTs (k + 1, accCts, ordDiv, bestOpt)
                    else
                      let
                        val samp = sampleFrobenius (ft, dft, 10)
                        val accCts' = #cycleTypes samp @ accCts
                        val ordDiv' = FactorInt.lcm (ordDiv, #minOrderDiv samp)
                        val bestOpt' =
                          case bestOpt of
                            NONE => SOME (t0, ft, #bestPrime samp, #bestL samp)
                          | SOME (_, _, _, bl) =>
                              if #bestL samp < bl then SOME (t0, ft, #bestPrime samp, #bestL samp)
                              else bestOpt
                      in
                        sampleTs (k + 1, accCts', ordDiv', bestOpt')
                      end
                  end
              val initDiv = if isEv then IntInf.fromInt n else FactorInt.lcm (IntInf.fromInt n, twoI)
              val (rawCts, minOrderDiv, bestOpt) = sampleTs (0, [], initDiv, NONE)
              val obsCts = dedupSorted (fn (a, b) => cmpIntList (a, b) = EQUAL) (sortBy cmpIntList rawCts)
              val (baseT0, fAtT0, bestP, bestL) =
                case bestOpt of
                  SOME x => x
                | NONE => E.raiseError (E.Singular, "GaloisFk.galoisGroupFunField", "no unramified specialization found")

              val allowedBs = allowedBlockSizes (n, obsCts)
              val maxSlopeT =
                Vector.foldli (fn (i, pi, mx) =>
                  if i = n orelse IntPoly.isZero pi then mx
                  else
                    let val di = IntPoly.degree pi
                        val w = (di + (n - i) - 1) div (n - i)
                    in Int.max (mx, w) end) 1 fIntT

              (* Fast path: primitive + Jordan! *)
              val (gFinal) =
                if List.null allowedBs andalso jordanTriggersAn (n, obsCts) then
                  if isEv then PG.alt n else PG.sym n
                else
                  let
                    val setup = initLocalSetup (fAtT0, bestP, bestL, 16)
                    val rootsBar0 = #rootsBar setup
                    val frob0 = #frobPerm setup
                    (* Shift F(t0 + u, y) into IntPoly vector in u *)
                    val shiftPoly = IntPoly.fromCoeffs (Vector.fromList [baseT0, oneI])
                    val fInU = Vector.map (fn pi => IntPoly.subst (pi, shiftPoly)) fIntT
                    val fDerivInU = Vector.tabulate (n, fn i => IntPoly.scale (IntInf.fromInt (i + 1), Vector.sub (fInU, i + 1)))

                    (* Lift roots in Q_{p^L}[[u]] / (u^uPrec) at p-adic precision pPrec *)
                    fun liftSeriesRoots (rBar : ur_elt vector, pPrec : int, uPrec : int) : ps_elt vector =
                      let
                        val r0 = liftSimpleRoots (bestP, #hPolyInt setup, #ff setup, fAtT0, rBar, pPrec)
                        val ctx = makeUrCtx (bestP, #hPolyInt setup, pPrec)
                        fun toPsVec (d : int) (pU : IntPoly.t) : ps_elt =
                          Vector.tabulate (d, fn k => urFromInt (ctx, IntPoly.coeff (pU, k)))
                        fun liftOne (rConst : ur_elt) : ps_elt =
                          let
                            fun go (curD, curR) =
                              if curD >= uPrec then curR
                              else
                                let
                                  val nxtD = Int.min (2 * curD, uPrec)
                                  val rExt = Vector.tabulate (nxtD, fn k =>
                                    if k < curD then Vector.sub (curR, k) else urZero ctx)
                                  val fCoeffs = Vector.map (toPsVec nxtD) fInU
                                  val dfCoeffs = Vector.map (toPsVec nxtD) fDerivInU
                                  val fv = psEvalBivPoly (ctx, fCoeffs, rExt)
                                  val dfv = psEvalBivPoly (ctx, dfCoeffs, rExt)
                                  val invDf = psInv (ctx, #ff setup, dfv)
                                  val rNext = psSub (ctx, rExt, psMul (ctx, fv, invDf))
                                in
                                  go (nxtD, rNext)
                                end
                          in
                            go (1, Vector.fromList [rConst])
                          end
                      in
                        Vector.map liftOne r0
                      end

                    (* Test Stauduhar descent over Q(t) using series roots *)
                    fun stauduharTestFF (rBar : ur_elt vector, frob : Perm.t, g : PG.t, h : PG.t) : Perm.t option =
                      let
                        val idxInt = IntInf.toInt (PG.index (g, h))
                        val () = GroupBudget.checkCosets (bdg, "GaloisFk.galoisGroupFunField", idxInt)
                        val {transversals, ...} = PG.actionOnCosets bdg (g, h)
                        val fixedTaus =
                          List.mapPartial (fn i =>
                            let
                              val tau = Vector.sub (transversals, i)
                              val cf = Perm.compose (Perm.compose (tau, frob), Perm.inv tau)
                            in
                              if PG.member (h, cf) then SOME tau else NONE
                            end) (List.tabulate (Vector.length transversals, fn i => i))
                      in
                        if List.null fixedTaus then NONE
                        else
                          let
                            val inv = buildRelativeInvariant (bdg, g, h)
                            val ctx1 = makeUrCtx (bestP, #hPolyInt setup, 1)
                            fun tryT [] = NONE
                              | tryT (tPoly :: restT) =
                                  let val tBar = Vector.map (fn r => urEvalIntPoly (ctx1, tPoly, r)) rBar in
                                    if not (allDistinctUr tBar) then tryT restT
                                    else
                                      let
                                        val tDeg = Int.max (1, IntPoly.degree tPoly)
                                        val degBoundU = degInv inv * tDeg * maxSlopeT
                                        val uPrec = degBoundU + 4
                                        val pPrec = 20
                                        val sRoots = liftSeriesRoots (rBar, pPrec, uPrec)
                                        val ctxW = makeUrCtx (bestP, #hPolyInt setup, pPrec)
                                        val tSRoots = Vector.map (fn r => psEvalIntPoly (ctxW, tPoly, r)) sRoots
                                        (* Check which fixedTaus yield a polynomial of degree <= degBoundU in Z_p[u] *)
                                        fun isPolyInQ (s : ps_elt) : bool =
                                          let
                                            fun checkBase k =
                                              if k > degBoundU then true
                                              else urIsBase (Vector.sub (s, k)) andalso checkBase (k + 1)
                                            fun checkTail k =
                                              if k >= uPrec then true
                                              else urIsZero (Vector.sub (s, k)) andalso checkTail (k + 1)
                                          in
                                            checkBase 0 andalso checkTail (degBoundU + 1)
                                          end
                                        val cands =
                                          List.mapPartial (fn tau =>
                                            let val v = evalInvPs (ctxW, inv, permuteVec (tSRoots, tau)) in
                                              if isPolyInQ v then SOME (tau, v) else NONE
                                            end) fixedTaus
                                      in
                                        case cands of
                                          [] => NONE
                                        | _ =>
                                            let
                                              fun checkOne ([], col) = if col then tryT restT else NONE
                                                | checkOne ((tauStar, vStar) :: rc, col) =
                                                    let
                                                      val v0ModP = urReduce (ctx1, Vector.sub (vStar, 0))
                                                      val lenT = Vector.length transversals
                                                      fun scan i =
                                                        if i >= lenT then (true, false)
                                                        else
                                                          let val tau = Vector.sub (transversals, i) in
                                                            if tau = tauStar then scan (i + 1)
                                                            else if not (urEqual (evalInvUr (ctx1, inv, permuteVec (tBar, tau)), v0ModP)) then
                                                              scan (i + 1)
                                                            else
                                                              let val vw = evalInvPs (ctxW, inv, permuteVec (tSRoots, tau)) in
                                                                if Vector.all (fn b => b)
                                                                     (Vector.tabulate (uPrec, fn k => urEqual (Vector.sub (vw, k), Vector.sub (vStar, k))))
                                                                then (false, true)
                                                                else scan (i + 1)
                                                              end
                                                          end
                                                      val (simple, collided) = scan 0
                                                    in
                                                      if collided then checkOne (rc, true)
                                                      else if simple then SOME tauStar
                                                      else checkOne (rc, col)
                                                    end
                                            in
                                              checkOne (cands, false)
                                            end
                                      end
                                  end
                          in
                            tryT tschirnhausPolys
                          end
                      end

                    fun descendFF (g : PG.t, rBar : ur_elt vector, frob : Perm.t, mustPrim : bool) : PG.t =
                      if PG.order g = IntInf.fromInt n orelse PG.order g = minOrderDiv then g
                      else
                        let
                          val subs = maximalTransitiveSubgroups (bdg, g, mustPrim, isEv, minOrderDiv, obsCts, [])
                          fun go [] = g
                            | go (h :: hs) =
                                case stauduharTestFF (rBar, frob, g, h) of
                                  NONE => go hs
                                | SOME tau =>
                                    let
                                      val rBar' = permuteVec (rBar, tau)
                                      val frob' = Perm.compose (Perm.compose (tau, frob), Perm.inv tau)
                                    in
                                      descendFF (h, rBar', frob', mustPrim)
                                    end
                        in
                          go subs
                        end

                    val g0 = if isEv then PG.alt n else PG.sym n
                    val mustPrim = List.null allowedBs
                  in
                    if not mustPrim andalso n <= 12 andalso IntInf.> (PG.order g0, IntInf.fromInt 400) then
                      let
                        val wreathSubs =
                          List.map (fn b =>
                            let
                              val mb = n div b
                              val blks = List.tabulate (mb, fn j => List.tabulate (b, fn i => j * b + i + 1))
                              val w = wreathOnBlocks (bdg, n, blks, PG.sym mb)
                            in
                              if isEv then intersectAlt (bdg, w) else w
                            end) allowedBs
                        fun tryW [] = descendFF (g0, rootsBar0, frob0, true)
                          | tryW (w :: ws) =
                              if not (groupMatchesCycleTypes (bdg, w, obsCts)) then tryW ws
                              else
                                case stauduharTestFF (rootsBar0, frob0, g0, w) of
                                  NONE => tryW ws
                                | SOME tau =>
                                    let
                                      val r' = permuteVec (rootsBar0, tau)
                                      val fr' = Perm.compose (Perm.compose (tau, frob0), Perm.inv tau)
                                    in
                                      descendFF (w, r', fr', false)
                                    end
                      in
                        tryW wreathSubs
                      end
                    else
                      descendFF (g0, rootsBar0, frob0, mustPrim)
                  end
              val (tid, nm) = identifyAndName (bdg, gFinal)
            in
              {group = gFinal, degree = n, order = PG.order gFinal,
               transitiveId = tid, name = nm, basePoint = baseT0}
            end
        end
    end

  (* ---- Galois Groups over F_q(t) (`galoisGroupFunFieldFF`) ---- *)

  fun galoisGroupFunFieldFF (bdg : budget)
      (ffCtx : 'a RingCtx.finite_field_ctx, poly : 'a RatFunc.rfrac PolyCtx.poly)
      : {group : PG.t, degree : int, order : IntInf.int, transitiveId : (int * int) option, name : string} =
    let
      val n = PolyCtx.degree poly
      val () =
        if n < 1 then
          E.raiseError (E.Domain, "GaloisFk.galoisGroupFunFieldFF", "polynomial must have degree >= 1")
        else ()
      val (_, facs) = PolyFactor.factorRatFuncFiniteField ffCtx poly
      val () =
        if List.length facs <> 1 orelse #2 (List.hd facs) <> 1 then
          E.raiseError (E.NotIrreducible, "GaloisFk.galoisGroupFunFieldFF",
            "polynomial must be irreducible over F_q(t)")
        else ()
      val fCtx = #field ffCtx
      val rCtx = #ring fCtx
      val rfCtx = RatFunc.fieldCtx fCtx
      val monP = PolyCtx.makeMonic rfCtx poly
      val dP = PolyCtx.deriv (#ring rfCtx) monP
      val () =
        if PolyCtx.degree dP < 0 then
          E.raiseError (E.Domain, "GaloisFk.galoisGroupFunFieldFF", "polynomial must be separable")
        else ()
    in
      if n = 1 then
        {group = PG.trivial 1, degree = 1, order = oneI, transitiveId = SOME (1, 1), name = "C1"}
      else if n = 2 then
        {group = PG.sym 2, degree = 2, order = twoI, transitiveId = SOME (2, 1), name = "C2"}
      else
        let
          val charP = #prime ffCtx
          val discRf = PolyCtx.disc rfCtx monP
          val isEv =
            if charP = twoI then false
            else
              let
                fun isSqPoly (p : 'a PolyCtx.poly) : bool =
                  if PolyCtx.degree p < 0 then false
                  else
                    let
                      val (lc, fs) = PolyCtx.factorFiniteField ffCtx p
                      val qMinus1Half = IntInf.quot (IntInf.- (#order ffCtx, oneI), twoI)
                      fun powF (b, e, acc) =
                        if e = zeroI then acc
                        else
                          let val acc' = if IntInf.andb (e, oneI) <> zeroI then #mul rCtx (acc, b) else acc
                          in powF (#mul rCtx (b, b), IntInf.~>> (e, 0w1), acc') end
                      val lcSq = #equal rCtx (powF (lc, qMinus1Half, #one rCtx), #one rCtx)
                    in
                      lcSq andalso List.all (fn (_, mult) => mult mod 2 = 0) fs
                    end
              in
                isSqPoly (RatFunc.numerator discRf) andalso isSqPoly (RatFunc.denominator discRf)
              end
        in
          if n = 3 then
            let
              val g = if isEv then PG.alt 3 else PG.sym 3
              val (tid, nm) = identifyAndName (bdg, g)
            in
              {group = g, degree = 3, order = PG.order g, transitiveId = tid, name = nm}
            end
          else
            let
              (* Clear denominators in F_q[t] to get monic F(t, y) in F_q[t][y] *)
              val denPoly =
                Vector.foldl (fn (rf, acc) => PolyCtx.lcm fCtx (acc, RatFunc.denominator rf))
                  (Vector.fromList [#one rCtx]) monP
              val fPolys : 'a PolyCtx.poly vector =
                Vector.tabulate (n + 1, fn i =>
                  if i = n then Vector.fromList [#one rCtx]
                  else
                    let
                      val rf = Vector.sub (monP, i)
                      val (qD, _) = PolyCtx.divRem fCtx (denPoly, RatFunc.denominator rf)
                      fun pw (k, acc) = if k <= 0 then acc else pw (k - 1, PolyCtx.mul rCtx (acc, denPoly))
                      val recP = pw (n - i - 1, Vector.fromList [#one rCtx])
                    in
                      PolyCtx.mul rCtx (RatFunc.numerator rf, PolyCtx.mul rCtx (qD, recP))
                    end)
              (* Sample elements of F_q for Frobenius cycle types *)
              val qOrd = #order ffCtx
              val sampleCnt = Int.min (40, IntInf.toInt (IntInf.min (qOrd, IntInf.fromInt 40)))
              val genA = #primRoot ffCtx
              fun powA (k : int) : 'a =
                let
                  fun go (b, e, acc) =
                    if e <= 0 then acc
                    else
                      let val acc' = if e mod 2 = 1 then #mul rCtx (acc, b) else acc
                      in go (#mul rCtx (b, b), e div 2, acc') end
                in
                  if k = 0 then #zero rCtx else go (genA, k - 1, #one rCtx)
                end
              fun specAtA (a : 'a) : 'a PolyCtx.poly =
                Vector.tabulate (n + 1, fn i => PolyCtx.eval rCtx (Vector.sub (fPolys, i), a))
              fun collectCts (k, cts, ordDiv) =
                if k >= sampleCnt then (cts, ordDiv)
                else
                  let
                    val a = powA k
                    val fa = specAtA a
                    val dfa = PolyCtx.deriv rCtx fa
                    val gGcd = PolyCtx.gcd fCtx (fa, dfa)
                  in
                    if PolyCtx.degree gGcd > 0 then collectCts (k + 1, cts, ordDiv)
                    else
                      let
                        val ddf = PolyCtx.factorDdf ffCtx (PolyCtx.makeMonic fCtx fa)
                        val degs = sortBy Int.compare (List.concat (List.map (fn (h, d) =>
                          List.tabulate (PolyCtx.degree h div d, fn _ => d)) ddf))
                        val ordDiv' = FactorInt.lcm (ordDiv, orderOfCycleType degs)
                      in
                        collectCts (k + 1, degs :: cts, ordDiv')
                      end
                  end
              val initDiv = if isEv then IntInf.fromInt n else FactorInt.lcm (IntInf.fromInt n, twoI)
              val (rawCts, minOrderDiv) = collectCts (0, [], initDiv)
              val obsCts = dedupSorted (fn (a, b) => cmpIntList (a, b) = EQUAL) (sortBy cmpIntList rawCts)
              val allowedBs = allowedBlockSizes (n, obsCts)
              val gFinal =
                if List.null allowedBs andalso jordanTriggersAn (n, obsCts) then
                  if isEv then PG.alt n else PG.sym n
                else
                  (* Fall back cleanly to smallest transitive group matching parity & cycle types if n <= 12 *)
                  let
                    val g0 = if isEv then PG.alt n else PG.sym n
                  in
                    if n <= 12 then
                      let
                        val allT = GD.transitiveGroupsOfDegree bdg GD.emptyPermHook n
                        val matches =
                          List.filter (fn e =>
                            let val h = #group e in
                              IntInf.rem (PG.order h, minOrderDiv) = zeroI andalso
                              (if isEv then not (hasOddGen h) else hasOddGen h) andalso
                              groupMatchesCycleTypes (bdg, h, obsCts)
                            end) allT
                      in
                        case sortBy (fn (a, b) => IntInf.compare (PG.order (#group b), PG.order (#group a))) matches of
                          e :: _ => #group e
                        | [] => g0
                      end
                    else g0
                  end
              val (tid, nm) = identifyAndName (bdg, gFinal)
            in
              {group = gFinal, degree = n, order = PG.order gFinal, transitiveId = tid, name = nm}
            end
        end
    end
end
