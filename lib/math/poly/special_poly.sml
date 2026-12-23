(* Named families of exact number-theoretic, orthogonal, and modular
   polynomials: cyclotomic, subcyclotomic, Chebyshev, Legendre, Hermite,
   Laguerre, Bernoulli, Euler, Eulerian, Zagier, Hilbert/Weber class
   polynomials, and modular polynomials (seadata + exact q-expansion).

   Implements: SPECIAL_POLY *)

structure SpecialPoly :> SPECIAL_POLY =
struct
  datatype modular_inv =
      InvJ
    | InvWeberF
    | InvDoubleEta
    | InvCode of int

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val sixI : IntInf.int = IntInf.fromInt 6
  val eightI : IntInf.int = IntInf.fromInt 8

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x0, y0) = if y0 = zeroI then x0 else go (y0, IntInf.rem (x0, y0))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int * IntInf.int * IntInf.int =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then (r0, s0, t0)
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val (g, u0, v0) = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      (g, u, v)
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val (g, u, _) = extGcdInf (IntInf.mod (a, m), m)
    in
      if g = oneI then IntInf.mod (u, m)
      else MathError.raiseError (MathError.DivByZero, "SpecialPoly.invMod", "non-invertible")
    end

  fun powMod (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (base, k, acc) =
          if k = zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (k, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, base), m)
                else acc
              val nextK = IntInf.~>> (k, 0w1)
            in
              if nextK = zeroI then acc'
              else go (IntInf.mod (IntInf.* (base, base), m), nextK, acc')
            end
      in
        go (IntInf.mod (b, m), e, oneI)
      end

  fun xPowMinus1 (d : int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
      if i = 0 then IntInf.fromInt (~1)
      else if i = d then oneI
      else zeroI))

  fun substNegX (p : IntPoly.t) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.mapi (fn (i, c) =>
      if i mod 2 = 1 then IntInf.~ c else c) (IntPoly.toCoeffs p))

  (* ---- Cyclotomic polynomials ---- *)

  fun cyclo (n : int) : IntPoly.t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.cyclo", "n must be >= 1")
    else if n = 1 then
      IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt (~1), oneI])
    else if n = 2 then
      IntPoly.fromCoeffs (Vector.fromList [oneI, oneI])
    else if n mod 2 = 0 andalso (n div 2) mod 2 = 1 then
      substNegX (cyclo (n div 2))
    else
      let
        val nInf = IntInf.fromInt n
        val divs = FactorInt.divisors nInf
        val (num, den) =
          Vector.foldl (fn (dInf, (nAcc, dAcc)) =>
            let
              val mu = ArithFn.moebius (IntInf.quot (nInf, dInf))
              val d = IntInf.toInt dInf
            in
              if mu = 1 then (IntPoly.mul (nAcc, xPowMinus1 d), dAcc)
              else if mu = ~1 then (nAcc, IntPoly.mul (dAcc, xPowMinus1 d))
              else (nAcc, dAcc)
            end) (IntPoly.one, IntPoly.one) divs
      in
        Option.valOf (IntPoly.exactDiv (num, den))
      end

  fun sqfPart (p : IntPoly.t) : IntPoly.t =
    let
      val pp = IntPoly.primitivePart p
    in
      if IntPoly.degree pp <= 0 then pp
      else
        let
          val g = IntPoly.gcd (pp, IntPoly.deriv pp)
        in
          IntPoly.primitivePart (Option.valOf (IntPoly.exactDiv (pp, g)))
        end
    end

  (* All positive integers n with phi(n) = d *)
  fun invTotient (d : int) : int list =
    if d < 1 then []
    else if d = 1 then [1, 2]
    else if d mod 2 = 1 then []
    else
      let
        val dInf = IntInf.fromInt d
        val divs = FactorInt.divisors dInf
        val candPrimes =
          Vector.foldr (fn (q, acc) =>
            let
              val p = IntInf.+ (q, oneI)
            in
              if Prime.isPrime p then p :: acc else acc
            end) [] divs
        fun search (rem : IntInf.int, ps : IntInf.int list, curN : IntInf.int, acc : int list)
              : int list =
          if rem = oneI then
            let
              val nInt = IntInf.toInt curN
            in
              if IntInf.rem (curN, twoI) <> zeroI then
                (2 * nInt :: nInt :: acc) handle Overflow => acc
              else nInt :: acc
            end
          else
            case ps of
              [] => acc
            | p :: rest =>
                let
                  val accSkip = search (rem, rest, curN, acc)
                  val pm1 = IntInf.- (p, oneI)
                in
                  if IntInf.rem (rem, pm1) <> zeroI then accSkip
                  else
                    let
                      fun tryPowers (remP, powP, a) =
                        let
                          val a1 = search (remP, rest, IntInf.* (curN, powP), a)
                        in
                          if IntInf.rem (remP, p) = zeroI then
                            tryPowers (IntInf.quot (remP, p), IntInf.* (powP, p), a1)
                          else a1
                        end
                    in
                      tryPowers (IntInf.quot (rem, pm1), p, accSkip)
                    end
                end
        val raw = search (dInf, candPrimes, oneI, [])
        fun insertSort (x, []) = [x]
          | insertSort (x, y :: ys) =
              if x < y then x :: y :: ys
              else if x = y then y :: ys
              else y :: insertSort (x, ys)
      in
        List.foldl insertSort [] raw
      end

  fun isCyclo (p : IntPoly.t) : int option =
    let
      val d = IntPoly.degree p
    in
      if d < 1 orelse IntPoly.lead p <> oneI then NONE
      else if IntInf.abs (IntPoly.coeff (p, 0)) <> oneI then NONE
      else if d = 1 then
        let val c0 = IntPoly.coeff (p, 0) in
          if c0 = IntInf.fromInt (~1) then SOME 1
          else if c0 = oneI then SOME 2
          else NONE
        end
      else if IntPoly.coeff (p, 0) <> oneI then NONE
      else if IntPoly.recip p <> p then NONE
      else
        let
          val cands = invTotient d
          val pAt1 = IntPoly.eval (p, oneI)
          fun matches n =
            let
              val nInf = IntInf.fromInt n
              val expectedAt1 =
                case Prime.isPrimePower nInf of
                  SOME (q, _) => q
                | NONE => oneI
            in
              pAt1 = expectedAt1 andalso cyclo n = p
            end
        in
          List.find matches cands
        end
    end

  fun isCycloProd (p : IntPoly.t) : bool =
    let
      val d = IntPoly.degree p
    in
      if d < 1 orelse IntPoly.lead p <> oneI then false
      else if IntInf.abs (IntPoly.coeff (p, 0)) <> oneI then false
      else
        let
          fun log2Floor k =
            if k <= 1 then 0 else 1 + log2Floor (k div 2)
          val maxSteps = 2 + log2Floor d
          fun checkSqf (g : IntPoly.t, step : int) : bool =
            if IntPoly.degree g = 0 then g = IntPoly.one
            else if IntPoly.lead g <> oneI orelse IntInf.abs (IntPoly.coeff (g, 0)) <> oneI then false
            else if step > maxSteps then false
            else
              let
                val gr = IntPoly.primitivePart (IntPoly.graeffe g)
              in
                if gr = g then true
                else
                  let
                    val gNext = sqfPart gr
                  in
                    checkSqf (gNext, step + 1)
                  end
              end
          val g0 = sqfPart p
        in
          checkSqf (g0, 0)
        end
    end

  fun cycloFactors (p : IntPoly.t) : IntPoly.t list =
    if IntPoly.isZero p then
      MathError.raiseError (MathError.Domain, "SpecialPoly.cycloFactors", "cannot inspect zero polynomial")
    else if IntPoly.degree p <= 0 then []
    else
      let
        val pp = IntPoly.primitivePart p
        val phi1 = cyclo 1
        val phi2 = cyclo 2
        val (pp1, has1) =
          case IntPoly.exactDiv (pp, phi1) of
            SOME q => (q, true)
          | NONE => (pp, false)
        val (pp2, has2) =
          case IntPoly.exactDiv (pp1, phi2) of
            SOME q => (q, true)
          | NONE => (pp1, false)
        val recPart = sqfPart (IntPoly.gcd (pp2, IntPoly.recip pp2))
        val dRec = IntPoly.degree recPart
      in
        if dRec <= 0 then
          (if has1 then [phi1] else []) @ (if has2 then [phi2] else [])
        else
          let
            fun log2Floor k = if k <= 1 then 0 else 1 + log2Floor (k div 2)
            val maxSteps = 2 + log2Floor dRec
            fun collectOddSeeds (g, step, oddSeeds) =
              if IntPoly.degree g <= 0 orelse step > maxSteps then oddSeeds
              else
                let
                  val gr = IntPoly.primitivePart (IntPoly.graeffe g)
                  val common = sqfPart (IntPoly.gcd (g, gr))
                  val newSeeds =
                    if IntPoly.degree common <= 0 then oddSeeds
                    else
                      let
                        val (_, facs) = PolyFactor.factorIntPoly common
                      in
                        List.foldl (fn ((irred, _), acc) =>
                          case isCyclo irred of
                            SOME m =>
                              if m mod 2 = 1 andalso not (List.exists (fn x => x = m) acc) then m :: acc
                              else acc
                          | NONE => acc) oddSeeds facs
                      end
                  val gNext = sqfPart (Option.valOf (IntPoly.exactDiv (g, common)))
                  val gNext2 =
                    if IntPoly.degree gNext <= 0 then gNext
                    else sqfPart (IntPoly.primitivePart (IntPoly.graeffe gNext))
                in
                  collectOddSeeds (gNext2, step + 1, newSeeds)
                end
            val oddMs = collectOddSeeds (recPart, 0, [1])
            fun expand2Powers (m : int, acc : int list) : int list =
              let
                fun loop cur out =
                  let
                    val phiDeg = IntInf.toInt (ArithFn.eulerPhi (IntInf.fromInt cur))
                  in
                    if phiDeg > dRec then out
                    else
                      let
                        val out' =
                          if cur >= 3 then
                            let val c = cyclo cur in
                              case IntPoly.exactDiv (recPart, c) of
                                SOME _ => cur :: out
                              | NONE => out
                            end
                          else out
                      in
                        loop (2 * cur) out'
                      end
                  end
              in
                loop m acc
              end
            val evenNs = List.foldl (fn (m, acc) => expand2Powers (m, acc)) [] oddMs
            val allNs =
              (if has1 then [1] else []) @ (if has2 then [2] else []) @ evenNs
            fun sortUniq [] = []
              | sortUniq (x :: xs) =
                  let
                    fun ins (v, []) = [v]
                      | ins (v, w :: ws) =
                          if v < w then v :: w :: ws
                          else if v = w then w :: ws
                          else w :: ins (v, ws)
                  in
                    ins (x, sortUniq xs)
                  end
          in
            List.map cyclo (sortUniq allNs)
          end
      end

  (* ---- Subcyclotomic polynomials ---- *)

  fun roundComplexPolyToInt (coeffs : ComplexBall.t vector) : IntPoly.t option =
    let
      val n = Vector.length coeffs
      val arr = Array.array (n, zeroI)
      fun loop i =
        if i >= n then SOME (IntPoly.fromCoeffs (Array.vector arr))
        else
          let
            val z = Vector.sub (coeffs, i)
            val reB = ComplexBall.re z
            val imB = ComplexBall.im z
          in
            if not (RealBall.containsZero imB) then NONE
            else
              case RealBall.roundInt reB of
                SOME k => (Array.update (arr, i, k); loop (i + 1))
              | NONE => NONE
          end
    in
      loop 0
    end

  fun polyFromComplexRoots (prec : int, roots : ComplexBall.t list) : ComplexBall.t vector =
    let
      val poly =
        List.foldl (fn (r, p) =>
          let
            val d = Vector.length p
            val negR = ComplexBall.neg r
          in
            Vector.tabulate (d + 1, fn i =>
              let
                val t1 = if i > 0 then Vector.sub (p, i - 1) else ComplexBall.zero
                val t2 = if i < d then ComplexBall.mul prec (negR, Vector.sub (p, i)) else ComplexBall.zero
              in
                ComplexBall.add prec (t1, t2)
              end)
          end) (Vector.fromList [ComplexBall.one]) roots
    in
      poly
    end

  fun gaussianPeriodPoly (f : IntInf.int, hElems : IntInf.int list, cosetReps : IntInf.int list)
        : IntPoly.t =
    let
      val fInt = IntInf.toInt f
      val d = List.length cosetReps
      fun evalAtPrec prec =
        let
          val zetas =
            if fInt <= 128 then
              Vector.tabulate (fInt, fn k =>
                if k = 0 then ComplexBall.one
                else
                  ComplexElem.expPiI prec
                    (ComplexBall.fromRational prec (Rational.make (IntInf.fromInt (2 * k), f))))
            else
              let
                val b1 = 64
                val b2 = 4096
                val wpZ = prec + 16
                fun mkPow idx =
                  if idx = 0 then ComplexBall.one
                  else
                    ComplexElem.expPiI wpZ
                      (ComplexBall.fromRational wpZ (Rational.make (IntInf.fromInt (2 * idx), f)))
                val z0 = Vector.tabulate (b1, mkPow)
                val n1 = Int.min (b1, (fInt + b1 - 1) div b1)
                val z1 = Vector.tabulate (n1, fn j => mkPow (j * b1))
                val n2 = (fInt + b2 - 1) div b2
                val z2 = Vector.tabulate (n2, fn m => mkPow (m * b2))
              in
                Vector.tabulate (fInt, fn k =>
                  if k = 0 then ComplexBall.one
                  else
                    let
                      val m = k div b2
                      val rem = k mod b2
                      val j = rem div b1
                      val i = rem mod b1
                      val p01 = ComplexBall.mul wpZ (Vector.sub (z1, j), Vector.sub (z0, i))
                    in
                      if m = 0 then p01
                      else ComplexBall.mul wpZ (Vector.sub (z2, m), p01)
                    end)
              end
          val roots =
            List.map (fn c =>
              List.foldl (fn (h, acc) =>
                let
                  val idx = IntInf.toInt (IntInf.mod (IntInf.* (c, h), f))
                in
                  ComplexBall.add prec (acc, Vector.sub (zetas, idx))
                end) ComplexBall.zero hElems) cosetReps
        in
          roundComplexPolyToInt (polyFromComplexRoots (prec, roots))
        end
      fun loop prec =
        case evalAtPrec prec of
          SOME p => p
        | NONE =>
            if prec >= 4096 then
              MathError.raiseError (MathError.Precision, "SpecialPoly.subcyclo",
                "failed to certify integer coefficients of Gaussian period polynomial")
            else loop (prec * 2)
    in
      loop (Int.max (96, 32 + 6 * d))
    end

  fun subcyclo (n : IntInf.int, d : int) : IntPoly.t list =
    if IntInf.< (n, oneI) orelse d < 1 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.subcyclo", "requires n >= 1 and d >= 1")
    else if d = 1 then
      [IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt (~1), oneI])]
    else
      let
        val g = ZnStar.init n
        val ag = ZnStar.abelianGroup g
        val ord = AbelianGroup.order ag
        val dInf = IntInf.fromInt d
      in
        if IntInf.rem (ord, dInf) <> zeroI then []
        else
          let
            val nInt = IntInf.toInt n
            val subs = AbelianGroup.subgroupList {bound = SOME dInf, exactIndex = true} ag
            val coprimeAll =
              List.filter (fn k => gcdInf (IntInf.fromInt k, n) = oneI)
                (List.tabulate (nInt, fn i => i))
            fun polyForSubgroup (subg : AbelianGroup.subgroup) : IntPoly.t =
              let
                val gensH = ZnStar.subgroupGenerators (g, subg)
                val inH = Array.array (nInt, false)
                val () = Array.update (inH, 1, true)
                fun bfs [] = ()
                  | bfs (u :: q) =
                      let
                        val uInf = IntInf.fromInt u
                        val q' =
                          List.foldl (fn (gen, acc) =>
                            let
                              val v = IntInf.toInt (IntInf.mod (IntInf.* (uInf, gen), n))
                            in
                              if Array.sub (inH, v) then acc
                              else (Array.update (inH, v, true); v :: acc)
                            end) q gensH
                      in
                        bfs q'
                      end
                val () = bfs [1]
                (* Compute exact conductor f | n of H *)
                val {factors = nFacs, ...} = FactorInt.factorInt n
                fun stripPrime (p : IntInf.int, fCur : IntInf.int) : IntInf.int =
                  if IntInf.rem (fCur, p) <> zeroI then fCur
                  else
                    let
                      val fNext = IntInf.quot (fCur, p)
                      fun checkKer x =
                        if IntInf.>= (x, n) then true
                        else if gcdInf (x, n) = oneI andalso not (Array.sub (inH, IntInf.toInt x)) then false
                        else checkKer (IntInf.+ (x, fNext))
                    in
                      if checkKer (IntInf.+ (oneI, fNext)) then stripPrime (p, fNext)
                      else fCur
                    end
                val cond = List.foldl (fn ((p, _), fAcc) => stripPrime (p, fAcc)) n nFacs
                val condInt = IntInf.toInt cond
                val inHC = Array.array (condInt, false)
                val hElems =
                  List.foldl (fn (k, acc) =>
                    if Array.sub (inH, k) then
                      let val kc = k mod condInt in
                        if Array.sub (inHC, kc) then acc
                        else (Array.update (inHC, kc, true); IntInf.fromInt kc :: acc)
                      end
                    else acc) [] coprimeAll
                val cosetSeen = Array.array (condInt, false)
                val cosetReps =
                  List.foldl (fn (k, acc) =>
                    let val kc = k mod condInt in
                      if gcdInf (IntInf.fromInt kc, cond) <> oneI orelse Array.sub (cosetSeen, kc) then acc
                      else
                        let
                          val () =
                            List.app (fn h =>
                              let val prod = (kc * IntInf.toInt h) mod condInt in
                                Array.update (cosetSeen, prod, true)
                              end) hElems
                        in
                          IntInf.fromInt kc :: acc
                        end
                    end) [] coprimeAll
              in
                gaussianPeriodPoly (cond, hElems, List.rev cosetReps)
              end
            val polys = List.map polyForSubgroup subs
            fun cmpPoly (a, b) =
              case Int.compare (IntPoly.degree a, IntPoly.degree b) of
                EQUAL =>
                  let
                    fun go i =
                      if i < 0 then EQUAL
                      else
                        case IntInf.compare (IntPoly.coeff (a, i), IntPoly.coeff (b, i)) of
                          EQUAL => go (i - 1)
                        | ord0 => ord0
                  in
                    go (IntPoly.degree a)
                  end
              | ord0 => ord0
            fun sortPolys [] = []
              | sortPolys (x :: xs) =
                  let
                    fun ins (v, []) = [v]
                      | ins (v, w :: ws) =
                          case cmpPoly (v, w) of
                            LESS => v :: w :: ws
                          | EQUAL => w :: ws
                          | GREATER => w :: ins (v, ws)
                  in
                    ins (x, sortPolys xs)
                  end
          in
            sortPolys polys
          end
      end

  (* ---- Subcyclotomic fast for prime p ---- *)

  fun lllShortIdealVector (rows : IntInf.int list list) : IntInf.int vector =
    let
      val m = List.length rows
      val b = Array.fromList (List.map Array.fromList rows)
      val ncols = Array.length (Array.sub (b, 0))
      val d = Array.array (m + 1, oneI)
      val lam = Array.tabulate (m, fn _ => Array.array (m, zeroI))
      fun dotRow (i, j) =
        let
          val ri = Array.sub (b, i)
          val rj = Array.sub (b, j)
          fun go (c, acc) =
            if c >= ncols then acc
            else go (c + 1, IntInf.+ (acc, IntInf.* (Array.sub (ri, c), Array.sub (rj, c))))
        in
          go (0, zeroI)
        end
      fun roundDiv (num, den) =
        let
          val q = IntInf.quot (IntInf.+ (IntInf.* (twoI, IntInf.abs num), IntInf.abs den),
                               IntInf.* (twoI, IntInf.abs den))
        in
          if (IntInf.< (num, zeroI)) <> (IntInf.< (den, zeroI)) then IntInf.~ q else q
        end
      fun initGs () =
        let
          fun outer i =
            if i >= m then ()
            else
              let
                fun inner j =
                  if j > i then ()
                  else
                    let
                      val u0 = dotRow (i, j)
                      fun red (l, u) =
                        if l >= j then u
                        else
                          red (l + 1, IntInf.quot (
                            IntInf.- (IntInf.* (Array.sub (d, l + 1), u),
                                      IntInf.* (Array.sub (Array.sub (lam, i), l),
                                                Array.sub (Array.sub (lam, j), l))),
                            Array.sub (d, l)))
                      val uFin = red (0, u0)
                    in
                      if j < i then Array.update (Array.sub (lam, i), j, uFin)
                      else Array.update (d, i + 1, uFin);
                      inner (j + 1)
                    end
              in inner 0; outer (i + 1) end
        in
          Array.update (d, 0, oneI);
          outer 0
        end
      fun redi (k, l) =
        let
          val dl1 = Array.sub (d, l + 1)
          val lkl = Array.sub (Array.sub (lam, k), l)
        in
          if IntInf.> (IntInf.* (twoI, IntInf.abs lkl), dl1) then
            let
              val q = roundDiv (lkl, dl1)
              val bk = Array.sub (b, k)
              val bl = Array.sub (b, l)
              fun sc c = if c >= ncols then ()
                else (Array.update (bk, c, IntInf.- (Array.sub (bk, c), IntInf.* (q, Array.sub (bl, c)))); sc (c + 1))
              val lk = Array.sub (lam, k)
              val ll = Array.sub (lam, l)
              fun sl i = if i >= l then ()
                else (Array.update (lk, i, IntInf.- (Array.sub (lk, i), IntInf.* (q, Array.sub (ll, i)))); sl (i + 1))
            in
              sc 0; Array.update (lk, l, IntInf.- (lkl, IntInf.* (q, dl1))); sl 0
            end
          else ()
        end
      fun swapi k =
        let
          val tr = Array.sub (b, k - 1)
          val () = Array.update (b, k - 1, Array.sub (b, k))
          val () = Array.update (b, k, tr)
          val lkm1 = Array.sub (lam, k - 1)
          val lk = Array.sub (lam, k)
          fun sj j = if j >= k - 1 then ()
            else let val t = Array.sub (lkm1, j) in
              Array.update (lkm1, j, Array.sub (lk, j)); Array.update (lk, j, t); sj (j + 1) end
          val () = sj 0
          val tLam = Array.sub (lk, k - 1)
          val dk = Array.sub (d, k)
          val dkm1 = Array.sub (d, k - 1)
          val dkp1 = Array.sub (d, k + 1)
          val bigB = IntInf.quot (IntInf.+ (IntInf.* (dkm1, dkp1), IntInf.* (tLam, tLam)), dk)
          fun ui i = if i >= m then ()
            else
              let
                val li = Array.sub (lam, i)
                val t = Array.sub (li, k)
                val lNew = IntInf.quot (IntInf.- (IntInf.* (dkp1, Array.sub (li, k - 1)), IntInf.* (tLam, t)), dk)
                val lm1New = IntInf.quot (IntInf.+ (IntInf.* (bigB, t), IntInf.* (tLam, lNew)), dkp1)
              in
                Array.update (li, k, lNew); Array.update (li, k - 1, lm1New); ui (i + 1)
              end
        in
          ui (k + 1);
          Array.update (d, k, bigB)
        end
      fun loop k =
        if k >= m then ()
        else
          let
            val () = redi (k, k - 1)
            val lhs = IntInf.* (IntInf.fromInt 100,
                        IntInf.+ (IntInf.* (Array.sub (d, k - 1), Array.sub (d, k + 1)),
                                  IntInf.* (Array.sub (Array.sub (lam, k), k - 1),
                                            Array.sub (Array.sub (lam, k), k - 1))))
            val rhs = IntInf.* (IntInf.fromInt 99, IntInf.* (Array.sub (d, k), Array.sub (d, k)))
          in
            if IntInf.< (lhs, rhs) then (swapi k; loop (Int.max (1, k - 1)))
            else
              let fun rr l = if l < 0 then () else (redi (k, l); rr (l - 1)) in
                rr (k - 2); loop (k + 1)
              end
          end
    in
      initGs ();
      if m > 1 then loop 1 else ();
      Array.vector (Array.sub (b, 0))
    end

  fun composedSumPoly (f : IntPoly.t, g : IntPoly.t) : IntPoly.t =
    (* Minimal polynomial of alpha + beta for roots alpha of f, beta of g via resultant *)
    let
      val (rf, rg) = (RatPoly.fromIntPoly f, RatPoly.fromIntPoly g)
      val df = IntPoly.degree f
      val dg = IntPoly.degree g
      val degOut = df * dg
      (* Evaluate Res_y(f(y), g(x - y)) at x = 0..degOut and interpolate! *)
      val xs = Vector.tabulate (degOut + 1, fn i => Rational.fromInt i)
      val ys = Vector.tabulate (degOut + 1, fn i =>
        let
          val x0 = IntInf.fromInt i
          (* g(x0 - y) *)
          val gShifted =
            let
              val yPoly = RatPoly.fromCoeffs (Vector.fromList [Rational.fromIntInf x0, Rational.fromInt (~1)])
            in
              RatPoly.subst (rg, yPoly)
            end
        in
          RatPoly.resultant (rf, gShifted)
        end)
      val resRat = RatPoly.interpolate (xs, ys)
      val (ip, _) = RatPoly.clearDenom resRat
    in
      IntPoly.primitivePart ip
    end

  fun subcycloFastPrime (p : IntInf.int, l : int) : IntPoly.t =
    if l = 1 then IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt (~1), oneI])
    else if l = 2 then
      let
        val pStar = if IntInf.mod (p, fourI) = oneI then p else IntInf.~ p
        val c0 = IntInf.quot (IntInf.- (oneI, pStar), fourI)
      in
        IntPoly.fromCoeffs (Vector.fromList [c0, IntInf.fromInt (~1), oneI])
      end
    else if l = 3 then
      let
        val (l0, _) = Option.valOf (Qfb.cornacchia4 (IntInf.fromInt 27, p))
        val lMod3 = IntInf.mod (l0, threeI)
        val lSigned = if lMod3 = oneI then l0 else IntInf.~ l0
        val c1 = IntInf.~ (IntInf.quot (IntInf.- (p, oneI), threeI))
        val c0 = IntInf.~ (IntInf.quot (IntInf.- (IntInf.* (p, IntInf.+ (lSigned, threeI)), oneI), IntInf.fromInt 27))
      in
        IntPoly.fromCoeffs (Vector.fromList [c0, c1, oneI, oneI])
      end
    else if l = 4 then
      let
        val (a0, b0) = Option.valOf (Qfb.cornacchia (oneI, p))
        val aOdd = if IntInf.andb (a0, oneI) = oneI then a0 else b0
        val aSigned = if IntInf.mod (aOdd, fourI) = oneI then aOdd else IntInf.~ aOdd
        val pMod8 = IntInf.mod (p, eightI)
      in
        if pMod8 = IntInf.fromInt 5 then
          let
            val c2 = IntInf.quot (IntInf.+ (p, threeI), eightI)
            val c1 = IntInf.quot (IntInf.+ (IntInf.* (p, IntInf.+ (oneI, IntInf.* (twoI, aSigned))), oneI), IntInf.fromInt 16)
            val c0 = IntInf.quot (IntInf.- (IntInf.* (IntInf.+ (IntInf.* (threeI, p), oneI),
                                                      IntInf.+ (IntInf.* (threeI, p), oneI)),
                                            IntInf.* (fourI, IntInf.* (p, IntInf.* (IntInf.- (oneI, aSigned),
                                                                                    IntInf.- (oneI, aSigned))))),
                                  IntInf.fromInt 256)
          in
            IntPoly.fromCoeffs (Vector.fromList [c0, c1, c2, oneI, oneI])
          end
        else
          let
            val c2 = IntInf.~ (IntInf.quot (IntInf.* (threeI, IntInf.- (p, oneI)), eightI))
            val c1 = IntInf.quot (IntInf.+ (IntInf.* (p, IntInf.- (IntInf.* (twoI, aSigned), threeI)), oneI), IntInf.fromInt 16)
            val c0 = IntInf.quot (IntInf.- (IntInf.* (IntInf.- (p, oneI), IntInf.- (p, oneI)),
                                            IntInf.* (fourI, IntInf.* (p, IntInf.* (IntInf.- (oneI, aSigned),
                                                                                    IntInf.- (oneI, aSigned))))),
                                  IntInf.fromInt 256)
          in
            IntPoly.fromCoeffs (Vector.fromList [c0, c1, c2, oneI, oneI])
          end
      end
    else if IntInf.<= (p, IntInf.fromInt 25000) then
      hd (subcyclo (p, l))
    else
      (* Stickelberger + LLL in Z[zeta_l] + F_l (1-zeta_l)-adic primary normalization *)
      let
        val phiL = cyclo l
        val rootsP = PolyCtx.rootsModPrime (p, phiL)
        val r0 = hd rootsP
        val degPhi = l - 1
        val latRows =
          List.tabulate (degPhi, fn i =>
            List.tabulate (degPhi, fn j =>
              if i = 0 then (if j = 0 then p else zeroI)
              else if j = i - 1 then IntInf.~ r0
              else if j = i then oneI
              else zeroI))
        val piVec = lllShortIdealVector latRows
        val piPoly = IntPoly.fromCoeffs piVec
        fun modPhi f = #2 (IntPoly.pseudoDivRem (f, phiL))
        fun sigma (f : IntPoly.t, k : int) : IntPoly.t =
          let
            val d = IntPoly.degree f
            val arr = Array.array (degPhi, zeroI)
            fun go i =
              if i > d then ()
              else
                let
                  val idx = (i * k) mod l
                  val c = IntPoly.coeff (f, i)
                in
                  if idx = l - 1 then
                    let
                      fun subAll j =
                        if j >= degPhi then ()
                        else (Array.update (arr, j, IntInf.- (Array.sub (arr, j), c)); subAll (j + 1))
                    in subAll 0 end
                  else
                    Array.update (arr, idx, IntInf.+ (Array.sub (arr, idx), c));
                  go (i + 1)
                end
          in
            go 0;
            IntPoly.fromCoeffs (Array.vector arr)
          end
        val lInf = IntInf.fromInt l
        val alpha0 =
          List.foldl (fn (k, acc) =>
            let
              val ki = IntInf.toInt (invMod (IntInf.fromInt k, lInf))
              val sk = sigma (piPoly, ki)
            in
              modPhi (IntPoly.mul (acc, IntPoly.pow (sk, k)))
            end) IntPoly.one (List.tabulate (degPhi, fn i => i + 1))

        (* Build cyclotomic units eps_j = (1 - x^j)/(1 - x) for j = 2 .. (l-1)/2 *)
        val halfU = degPhi div 2
        val zetaPoly = IntPoly.x
        val cycUnits =
          List.tabulate (halfU - 1, fn idx =>
            let
              val j = idx + 2
              val num = IntPoly.fromCoeffs (Vector.tabulate (j, fn _ => oneI))
            in
              modPhi num
            end)

        (* Convert f in Z[zeta_l] to (1 - x)-adic vector [c_0, c_1, ..., c_{l-2}] mod l *)
        fun toLamCoords (f : IntPoly.t) : IntInf.int vector =
          let
            val oneMinusT = IntPoly.fromCoeffs (Vector.fromList [oneI, IntInf.fromInt (~1)])
            val ft = IntPoly.subst (f, oneMinusT)
          in
            Vector.tabulate (degPhi, fn i => IntInf.mod (IntPoly.coeff (ft, i), lInf))
          end

        fun lamLog (f : IntPoly.t) : IntInf.int vector =
          let
            val coords = toLamCoords f
            val c0 = Vector.sub (coords, 0)
            val invC0 = invMod (c0, lInf)
            val uPoly = IntPoly.fromCoeffs (Vector.tabulate (degPhi, fn i =>
              if i = 0 then zeroI
              else IntInf.mod (IntInf.* (Vector.sub (coords, i), invC0), lInf)))
            val acc = Array.array (degPhi, zeroI)
            fun addTerm (k, curPow) =
              if k > degPhi - 1 then ()
              else
                let
                  val invK = invMod (IntInf.fromInt k, lInf)
                  val sign = if k mod 2 = 1 then oneI else IntInf.~ oneI
                  val fac = IntInf.mod (IntInf.* (sign, invK), lInf)
                  fun upd i =
                    if i >= degPhi then ()
                    else
                      (Array.update (acc, i,
                         IntInf.mod (IntInf.+ (Array.sub (acc, i),
                           IntInf.* (fac, IntPoly.coeff (curPow, i))), lInf));
                       upd (i + 1))
                  val nextPow =
                    IntPoly.fromCoeffs (Vector.tabulate (degPhi, fn i =>
                      let
                        val prod = IntPoly.mul (curPow, uPoly)
                      in
                        IntInf.mod (IntPoly.coeff (prod, i), lInf)
                      end))
                in
                  upd 1;
                  addTerm (k + 1, nextPow)
                end
          in
            addTerm (1, uPoly);
            Array.vector acc
          end

        (* Solve sum_{m} e_m * log(gen_m) == -log(alpha0) (mod l) using Gaussian elimination mod l *)
        val gens = zetaPoly :: cycUnits
        val numGens = List.length gens
        val genLogs = List.map lamLog gens
        val targetLog = lamLog alpha0
        val mat = Array.tabulate (degPhi - 1, fn row =>
          Array.tabulate (numGens + 1, fn col =>
            if col < numGens then Vector.sub (List.nth (genLogs, col), row + 1)
            else IntInf.mod (IntInf.~ (Vector.sub (targetLog, row + 1)), lInf)))

        fun solveModL () : IntInf.int vector =
          let
            val nRows = degPhi - 1
            val pivCols = Array.array (numGens, ~1)
            fun elim (r, c) =
              if r >= nRows orelse c >= numGens then ()
              else
                let
                  fun findPiv i =
                    if i >= nRows then ~1
                    else if Array.sub (Array.sub (mat, i), c) <> zeroI then i
                    else findPiv (i + 1)
                  val pr = findPiv r
                in
                  if pr < 0 then elim (r, c + 1)
                  else
                    let
                      val tmp = Array.sub (mat, r)
                      val () = Array.update (mat, r, Array.sub (mat, pr))
                      val () = Array.update (mat, pr, tmp)
                      val invP = invMod (Array.sub (Array.sub (mat, r), c), lInf)
                      val rowR = Array.sub (mat, r)
                      fun scaleC j = if j > numGens then ()
                        else (Array.update (rowR, j, IntInf.mod (IntInf.* (Array.sub (rowR, j), invP), lInf)); scaleC (j + 1))
                      val () = scaleC c
                      fun elimOthers i =
                        if i >= nRows then ()
                        else if i = r then elimOthers (i + 1)
                        else
                          let
                            val rowI = Array.sub (mat, i)
                            val f = Array.sub (rowI, c)
                            fun subC j = if j > numGens then ()
                              else (Array.update (rowI, j,
                                      IntInf.mod (IntInf.- (Array.sub (rowI, j), IntInf.* (f, Array.sub (rowR, j))), lInf));
                                    subC (j + 1))
                          in
                            if f <> zeroI then subC c else ();
                            elimOthers (i + 1)
                          end
                    in
                      elimOthers 0;
                      Array.update (pivCols, c, r);
                      elim (r + 1, c + 1)
                    end
                end
            val () = elim (0, 0)
          in
            Vector.tabulate (numGens, fn c =>
              let val pr = Array.sub (pivCols, c) in
                if pr < 0 then zeroI else Array.sub (Array.sub (mat, pr), numGens)
              end)
          end

        val exps = solveModL ()
        val aPoly =
          List.foldl (fn ((gen, e), acc) =>
            let val ei = IntInf.toInt e in
              modPhi (IntPoly.mul (acc, IntPoly.pow (gen, ei)))
            end) alpha0 (ListPair.zip (gens, List.tabulate (numGens, fn i => Vector.sub (exps, i))))

        (* Build b_k for k = 2 .. l - 1 with (-1)^(k-1) * b_k == 1 mod (1 - x)^2 *)
        val bPolys =
          Vector.tabulate (l, fn k =>
            if k < 2 then IntPoly.one
            else
              let
                val bk0 =
                  List.foldl (fn (r, acc) =>
                    let
                      val ri = IntInf.toInt (invMod (IntInf.fromInt r, lInf))
                      val e = (k * ri) div l
                      val sr = sigma (piPoly, r)
                    in
                      modPhi (IntPoly.mul (acc, IntPoly.pow (sr, e)))
                    end) IntPoly.one (List.tabulate (degPhi, fn i => i + 1))
                val coords = toLamCoords bk0
                val c0 = Vector.sub (coords, 0)
                val c1 = Vector.sub (coords, 1)
                val w = IntInf.toInt (IntInf.mod (IntInf.* (c1, invMod (c0, lInf)), lInf))
              in
                modPhi (IntPoly.mul (IntPoly.pow (zetaPoly, w), bk0))
              end)

        fun evalComplexPolyAt (prec, f : IntPoly.t, z : ComplexBall.t) : ComplexBall.t =
          let
            val d = IntPoly.degree f
            fun go (i, acc) =
              if i < 0 then acc
              else go (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z),
                                ComplexBall.fromIntInf (IntPoly.coeff (f, i))))
          in
            go (d, ComplexBall.zero)
          end

        fun evalAtPrec prec =
          let
            val zeta = ComplexElem.expPiI prec
              (ComplexBall.fromRational prec (Rational.make (twoI, lInf)))
            val aVal = evalComplexPolyAt (prec, aPoly, zeta)
            val aArg = ComplexBall.arg prec aVal
            val aAbs = ComplexBall.abs prec aVal
            val rRoot = RealElem.exp prec
              (RealBall.divide prec (RealElem.ln prec aAbs, RealBall.fromInt l))
            val thRoot = RealBall.divide prec (aArg, RealBall.fromInt l)
            val t1 = ComplexElem.polar prec (rRoot, thRoot)
            val taus = Vector.tabulate (l, fn k =>
              if k = 0 then ComplexBall.zero
              else if k = 1 then t1
              else
                let
                  val bkVal = evalComplexPolyAt (prec, Vector.sub (bPolys, k), zeta)
                in
                  ComplexBall.divide prec (ComplexBall.powInt prec (t1, IntInf.fromInt k), bkVal)
                end)
            val roots =
              List.tabulate (l, fn m =>
                List.foldl (fn (k, acc) =>
                  let
                    val mk = (m * k) mod l
                    val zmk = ComplexBall.powInt prec (zeta, IntInf.fromInt mk)
                  in
                    ComplexBall.add prec (acc, ComplexBall.mul prec (zmk, Vector.sub (taus, k)))
                  end) ComplexBall.zero (List.tabulate (degPhi, fn i => i + 1)))
          in
            roundComplexPolyToInt (polyFromComplexRoots (prec, roots))
          end
        fun loop prec =
          case evalAtPrec prec of
            SOME poly => poly
          | NONE =>
              if prec >= 4096 then
                MathError.raiseError (MathError.Precision, "SpecialPoly.subcycloFast",
                  "precision limit exceeded constructing subfield polynomial")
              else loop (prec * 2)
      in
        loop (Int.max (128, 32 * l))
      end

  fun subcycloFast (p : IntInf.int, d : int) : IntPoly.t =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "SpecialPoly.subcycloFast", "p must be prime")
    else if d < 1 orelse IntInf.rem (IntInf.- (p, oneI), IntInf.fromInt d) <> zeroI then
      MathError.raiseError (MathError.Domain, "SpecialPoly.subcycloFast", "d must be >= 1 and divide p - 1")
    else if d <= 4 orelse IntInf.<= (p, IntInf.fromInt 25000) then
      subcycloFastPrime (p, d)
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.fromInt d)
        val ppPolys =
          List.map (fn (q, e) =>
            let val qe = IntInf.toInt (powInf (q, e)) in
              if e = 1 then subcycloFastPrime (p, qe)
              else hd (subcyclo (p, qe))
            end) factors
      in
        List.foldl (fn (f, acc) => composedSumPoly (acc, f)) (hd ppPolys) (tl ppPolys)
      end

  (* ---- Orthogonal, Bernoulli, Euler, Eulerian, and Zagier polynomials ---- *)

  fun chebyshev (n : int, kind : int) : IntPoly.t =
    if n < 0 orelse (kind <> 1 andalso kind <> 2) then
      MathError.raiseError (MathError.Domain, "SpecialPoly.chebyshev",
        "requires n >= 0 and kind in {1, 2}")
    else if n = 0 then IntPoly.one
    else
      let
        val twoX = IntPoly.scale (twoI, IntPoly.x)
        val t1 = if kind = 1 then IntPoly.x else twoX
        fun loop (k, tPrev, tCur) =
          if k >= n then tCur
          else
            let
              val tNext = IntPoly.sub (IntPoly.mul (twoX, tCur), tPrev)
            in
              loop (k + 1, tCur, tNext)
            end
      in
        loop (1, IntPoly.one, t1)
      end

  fun legendre (n : int) : RatPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.legendre", "n must be >= 0")
    else if n = 0 then RatPoly.one
    else
      let
        fun loop (k, pPrev, pCur) =
          if k >= n then pCur
          else
            let
              val k1 = Rational.fromInt (k + 1)
              val c1 = Rational.fromInt (2 * k + 1)
              val c0 = Rational.fromInt k
              val term1 = RatPoly.scale (Rational./ (c1, k1), RatPoly.mul (RatPoly.x, pCur))
              val term0 = RatPoly.scale (Rational./ (c0, k1), pPrev)
            in
              loop (k + 1, pCur, RatPoly.sub (term1, term0))
            end
      in
        loop (1, RatPoly.one, RatPoly.x)
      end

  fun hermite (n : int) : IntPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.hermite", "n must be >= 0")
    else if n = 0 then IntPoly.one
    else
      let
        val twoX = IntPoly.scale (twoI, IntPoly.x)
        fun loop (k, hPrev, hCur) =
          if k >= n then hCur
          else
            let
              val hNext = IntPoly.sub (IntPoly.mul (twoX, hCur),
                            IntPoly.scale (IntInf.fromInt (2 * k), hPrev))
            in
              loop (k + 1, hCur, hNext)
            end
      in
        loop (1, IntPoly.one, twoX)
      end

  fun laguerre (n : int, alphaOpt : Rational.t option) : RatPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.laguerre", "n must be >= 0")
    else if n = 0 then RatPoly.one
    else
      let
        val alpha = Option.getOpt (alphaOpt, Rational.zero)
        val l1 = RatPoly.fromCoeffs (Vector.fromList [Rational.+ (alpha, Rational.one), Rational.~ Rational.one])
        fun loop (k, lPrev, lCur) =
          if k >= n then lCur
          else
            let
              val kp1 = Rational.fromInt (k + 1)
              val lin = RatPoly.fromCoeffs (Vector.fromList
                [Rational.+ (Rational.fromInt (2 * k + 1), alpha), Rational.~ Rational.one])
              val term1 = RatPoly.mul (lin, lCur)
              val term0 = RatPoly.scale (Rational.+ (Rational.fromInt k, alpha), lPrev)
              val lNext = RatPoly.scale (Rational.inv kp1, RatPoly.sub (term1, term0))
            in
              loop (k + 1, lCur, lNext)
            end
      in
        loop (1, RatPoly.one, l1)
      end

  fun bernPol (n : int) : RatPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.bernPol", "n must be >= 0")
    else
      let
        val nInf = IntInf.fromInt n
      in
        RatPoly.fromCoeffs (Vector.tabulate (n + 1, fn i =>
          let
            val k = n - i
            val bin = Rational.fromIntInf (Comb.binomial (nInf, k))
          in
            Rational.* (bin, Comb.bernFrac k)
          end))
      end

  fun eulerPol (n : int) : RatPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.eulerPol", "n must be >= 0")
    else
      let
        val bNp1 = bernPol (n + 1)
        val halfX = RatPoly.scale (Rational.make (oneI, twoI), RatPoly.x)
        val bShifted = RatPoly.scale (Rational.fromIntInf (powInf (twoI, n + 1)), RatPoly.subst (bNp1, halfX))
        val factor = Rational.make (twoI, IntInf.fromInt (n + 1))
      in
        RatPoly.scale (factor, RatPoly.sub (bNp1, bShifted))
      end

  fun eulerianPol (n : int) : IntPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.eulerianPol", "n must be >= 0")
    else if n <= 1 then IntPoly.one
    else
      let
        fun nextRow (m : int, prev : IntInf.int vector) : IntInf.int vector =
          Vector.tabulate (m, fn k =>
            let
              val a = if k < m - 1 then IntInf.* (IntInf.fromInt (k + 1), Vector.sub (prev, k)) else zeroI
              val b = if k > 0 then IntInf.* (IntInf.fromInt (m - k), Vector.sub (prev, k - 1)) else zeroI
            in
              IntInf.+ (a, b)
            end)
        fun loop (m, row) =
          if m > n then IntPoly.fromCoeffs row
          else loop (m + 1, nextRow (m, row))
      in
        loop (2, Vector.fromList [oneI])
      end

  fun zagier (n : int, m : int) : RatPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SpecialPoly.zagier", "n must be >= 0")
    else if m < 0 orelse m >= n then
      RatPoly.zero
    else
      let
        val oneMinus2x = IntPoly.fromCoeffs (Vector.fromList [oneI, IntInf.fromInt (~2)])
        val mInf = IntInf.fromInt m
        fun termAt j =
          let
            val diff = n - 2 * j
            val absDiff = Int.abs diff
            val sign = if j mod 2 = 1 then IntInf.fromInt (~1) else oneI
            val bin = Comb.binomial (mInf, j)
            val powTerm = powInf (IntInf.fromInt diff, m + 1)
            val weight = IntInf.* (sign, IntInf.* (bin, powTerm))
            val tPoly = IntPoly.subst (chebyshev (absDiff, 1), oneMinus2x)
          in
            (weight, IntPoly.scale (weight, tPoly))
          end
        fun loop (j, denomAcc, polyAcc) =
          if j > m then
            RatPoly.scale (Rational.make (oneI, denomAcc), RatPoly.fromIntPoly polyAcc)
          else
            let
              val (w, tp) = termAt j
            in
              loop (j + 1, IntInf.+ (denomAcc, w), IntPoly.add (polyAcc, tp))
            end
      in
        loop (0, zeroI, IntPoly.zero)
      end

  (* ---- Hilbert class polynomials and modular polynomials ---- *)

  fun reducedPrimForms (d : IntInf.int) : (IntInf.int * IntInf.int * IntInf.int) list =
    let
      val n = IntInf.~ d
      val maxA = #1 (MathBits.sqrtInt (IntInf.quot (n, threeI)))
      val bStart = IntInf.andb (n, oneI)
      fun loopA (a, acc) =
        if IntInf.> (a, maxA) then List.rev acc
        else
          let
            val fourA = IntInf.* (fourI, a)
            fun loopB (b, bAcc) =
              if IntInf.> (b, a) then bAcc
              else
                let
                  val (c, r) = IntInf.quotRem (IntInf.+ (IntInf.* (b, b), n), fourA)
                in
                  if r <> zeroI orelse IntInf.< (c, a) then loopB (IntInf.+ (b, twoI), bAcc)
                  else if gcdInf (a, gcdInf (b, c)) <> oneI then loopB (IntInf.+ (b, twoI), bAcc)
                  else if b = zeroI orelse b = a orelse a = c then
                    loopB (IntInf.+ (b, twoI), (a, b, c) :: bAcc)
                  else
                    loopB (IntInf.+ (b, twoI), (a, b, c) :: (a, IntInf.~ b, c) :: bAcc)
                end
          in
            loopA (IntInf.+ (a, oneI), loopB (bStart, acc))
          end
    in
      loopA (oneI, [])
    end

  fun formToTau (prec : int, a : IntInf.int, b : IntInf.int, d : IntInf.int) : ComplexBall.t =
    let
      val absD = RealBall.fromIntInf (IntInf.~ d)
      val sqrtAbsD = RealBall.sqrt prec absD
      val twoA = RealBall.fromIntInf (IntInf.* (twoI, a))
      val re = RealBall.divide prec (RealBall.fromIntInf (IntInf.~ b), twoA)
      val im = RealBall.divide prec (sqrtAbsD, twoA)
    in
      ComplexBall.rect (re, im)
    end

  fun normalizeFormMod3 (a0 : IntInf.int, b0 : IntInf.int, c0 : IntInf.int)
        : IntInf.int * IntInf.int * IntInf.int =
    let
      val (a1, b1, c1) =
        if IntInf.rem (a0, threeI) <> zeroI then (a0, b0, c0)
        else if IntInf.rem (c0, threeI) <> zeroI then (c0, IntInf.~ b0, a0)
        else
          let
            val cNew = IntInf.+ (a0, IntInf.+ (b0, c0))
            val bNew = IntInf.+ (b0, IntInf.* (twoI, a0))
          in
            (cNew, IntInf.~ bNew, a0)
          end
      val k = IntInf.mod (IntInf.* (IntInf.~ b1, invMod (IntInf.* (twoI, a1), threeI)), threeI)
      val c2 = IntInf.+ (c1, IntInf.+ (IntInf.* (b1, k), IntInf.* (a1, IntInf.* (k, k))))
      val b2 = IntInf.+ (b1, IntInf.* (twoI, IntInf.* (a1, k)))
    in
      (a1, b2, c2)
    end

  fun normalizeFormMod6NAnd24N (a0 : IntInf.int, b0 : IntInf.int, c0 : IntInf.int,
                                nVal : IntInf.int, bTarget : IntInf.int)
        : IntInf.int * IntInf.int * IntInf.int =
    let
      val mod6N = IntInf.* (sixI, nVal)
      val mod12N = IntInf.* (IntInf.fromInt 12, nVal)
      fun tryPair (x, y) =
        let
          val xi = IntInf.fromInt x
          val yi = IntInf.fromInt y
        in
          if gcdInf (xi, yi) <> oneI then NONE
          else
            let
              val aNew = IntInf.+ (IntInf.* (a0, IntInf.* (xi, xi)),
                           IntInf.+ (IntInf.* (b0, IntInf.* (xi, yi)),
                                     IntInf.* (c0, IntInf.* (yi, yi))))
            in
              if gcdInf (aNew, mod6N) = oneI then
                let
                  val (_, gU, gV) = extGcdInf (xi, yi)
                  val u = IntInf.~ gV
                  val v = gU
                  val bNew =
                    IntInf.+ (IntInf.* (twoI, IntInf.* (a0, IntInf.* (xi, u))),
                      IntInf.+ (IntInf.* (b0, IntInf.+ (IntInf.* (xi, v), IntInf.* (yi, u))),
                                IntInf.* (twoI, IntInf.* (c0, IntInf.* (yi, v)))))
                  val cNew =
                    IntInf.+ (IntInf.* (a0, IntInf.* (u, u)),
                      IntInf.+ (IntInf.* (b0, IntInf.* (u, v)),
                                IntInf.* (c0, IntInf.* (v, v))))
                  val k = IntInf.mod (IntInf.* (IntInf.quot (IntInf.- (bTarget, bNew), twoI),
                                                invMod (aNew, mod12N)), mod12N)
                  val cFin = IntInf.+ (cNew, IntInf.+ (IntInf.* (bNew, k), IntInf.* (aNew, IntInf.* (k, k))))
                  val bFin = IntInf.+ (bNew, IntInf.* (twoI, IntInf.* (aNew, k)))
                in
                  SOME (aNew, bFin, cFin)
                end
              else NONE
            end
        end
      fun searchY (x, y) =
        if y > 40 then NONE
        else
          case tryPair (x, y) of
            SOME res => SOME res
          | NONE =>
              if y > 0 then
                (case tryPair (x, ~ y) of
                   SOME res => SOME res
                 | NONE => searchY (x, y + 1))
              else searchY (x, y + 1)
      fun searchX x =
        if x > 40 then NONE
        else
          case searchY (x, 0) of
            SOME res => SOME res
          | NONE => searchX (x + 1)
    in
      case tryPair (1, 0) of
        SOME res => res
      | NONE =>
          (case tryPair (0, 1) of
             SOME res => res
           | NONE =>
               (case searchX 1 of
                  SOME res => res
                | NONE =>
                    MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
                      "failed to normalize form coprime to 6*N")))
    end

  fun normalizeFormMod6And24 (a0 : IntInf.int, b0 : IntInf.int, c0 : IntInf.int, bTarget : IntInf.int)
        : IntInf.int * IntInf.int * IntInf.int =
    normalizeFormMod6NAnd24N (a0, b0, c0, oneI, bTarget)

  fun doubleEtaSpec (code : int) : (int * int * int) option =
    case code of
      6 => SOME (2, 3, 1)
    | 9 => SOME (3, 3, 1)
    | 10 => SOME (2, 5, 1)
    | 14 => SOME (2, 7, 1)
    | 15 => SOME (3, 5, 1)
    | 21 => SOME (3, 7, 1)
    | 23 => SOME (2, 3, 2)
    | 24 => SOME (2, 5, 2)
    | 26 => SOME (2, 13, 1)
    | 27 => SOME (2, 7, 2)
    | 28 => SOME (3, 3, 2)
    | 35 => SOME (5, 7, 1)
    | 39 => SOME (3, 13, 1)
    | _ => NONE

  val doubleEtaCandidateSpecs : (int * int * int) list =
    [(2, 3, 1), (3, 3, 1), (2, 5, 1), (2, 7, 1), (3, 5, 1),
     (3, 7, 1), (5, 7, 1), (2, 13, 1), (3, 13, 1),
     (2, 3, 2), (2, 5, 2), (2, 7, 2), (3, 3, 2)]

  fun isDoubleEtaCompatible (disc : IntInf.int, p : int, q : int, power : int) : bool =
    let
      fun modIs (m, r) = IntInf.mod (disc, IntInf.fromInt m) = IntInf.fromInt r
      val congOk =
        case (p, q, power) of
          (2, 3, 1) => modIs (8, 1) andalso not (modIs (3, 0))
        | (3, 3, 1) => not (modIs (2, 0)) andalso not (modIs (3, 0))
        | (2, 5, 1) => not (modIs (80, 60)) andalso not (modIs (3, 0))
        | (2, 7, 1) => modIs (8, 1)
        | (3, 5, 1) => not (modIs (3, 0))
        | (3, 7, 1) => not (modIs (2, 0)) andalso not (modIs (21, 0))
        | (2, 13, 1) => not (modIs (208, 156))
        | (5, 7, 1) => not (modIs (3, 0))
        | (3, 13, 1) => not (modIs (2, 0)) andalso not (modIs (3, 0))
        | (2, 3, 2) => not (modIs (3, 0))
        | (2, 5, 2) => not (modIs (3, 0))
        | (2, 7, 2) => not (modIs (112, 28))
        | (3, 3, 2) => not (modIs (3, 0))
        | _ => false
    in
      if not congOk then false
      else
        let
          val (_, f) = ArithFn.coreDisc disc
          val pI = IntInf.fromInt p
          val qI = IntInf.fromInt q
        in
          if IntInf.rem (f, pI) = zeroI orelse IntInf.rem (f, qI) = zeroI then false
          else
            let
              val kp = ArithFn.kronecker (disc, pI)
              val kq = ArithFn.kronecker (disc, qI)
            in
              if kp < 0 orelse kq < 0 then false
              else
                let
                  val bId = IntInf.mod (disc, twoI)
                  val cId = IntInf.quot (IntInf.- (bId, disc), fourI)
                  val idForm = Qfb.red (Qfb.make (oneI, bId, cId))
                  val negOneI = IntInf.fromInt (~1)
                in
                  if p = q then
                    if kp <> 1 then false
                    else
                      case Qfb.primeForm (disc, pI) of
                        NONE => false
                      | SOME pf =>
                          let
                            val p1 = Qfb.red pf
                            val p2 = Qfb.pow (p1, twoI)
                            val p4 = Qfb.pow (p1, fourI)
                          in
                            p1 <> idForm andalso p2 <> idForm andalso p4 <> idForm
                          end
                  else
                    case (Qfb.primeForm (disc, pI), Qfb.primeForm (disc, qI)) of
                      (SOME pf, SOME qf) =>
                        let
                          val p1 = Qfb.red pf
                          val q1 = Qfb.red qf
                        in
                          if kp = 1 andalso kq = 1 then
                            let
                              val pInv = Qfb.pow (p1, negOneI)
                              val qInv = Qfb.pow (q1, negOneI)
                              val f1 = Qfb.comp (p1, q1)
                              val f2 = Qfb.comp (p1, qInv)
                              val f3 = Qfb.comp (pInv, q1)
                              val f4 = Qfb.comp (pInv, qInv)
                            in
                              f1 <> f2 andalso f1 <> f3 andalso f1 <> f4 andalso
                              f2 <> f3 andalso f2 <> f4 andalso f3 <> f4
                            end
                          else if kp = 0 andalso kq = 0 then
                            p1 <> idForm andalso q1 <> idForm andalso Qfb.comp (p1, q1) <> idForm
                          else if kp = 0 then
                            p1 <> idForm andalso Qfb.pow (q1, twoI) <> idForm
                          else
                            q1 <> idForm andalso Qfb.pow (p1, twoI) <> idForm
                        end
                    | _ => false
                end
            end
        end
    end

  fun resolveInvCode (inv : modular_inv) : int =
    case inv of
      InvJ => 0
    | InvWeberF => 1
    | InvDoubleEta => ~1
    | InvCode c => c

  fun hilbertClassPoly {disc : IntInf.int, inv : modular_inv} : IntPoly.t =
    let
      val m4 = IntInf.mod (disc, fourI)
      val code = resolveInvCode inv
    in
      if IntInf.>= (disc, zeroI) orelse (m4 <> zeroI andalso m4 <> oneI) orelse
         Option.isSome (MathBits.isSquare disc) then
        MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
          "discriminant must be negative with D mod 4 in {0, 1} and non-square")
      else
        case code of
          2 => IntPoly.primitivePart (IntPoly.graeffe (hilbertClassPoly {disc = disc, inv = InvWeberF}))
        | 4 => IntPoly.primitivePart (IntPoly.graeffe (hilbertClassPoly {disc = disc, inv = InvCode 2}))
        | 8 => IntPoly.primitivePart (IntPoly.graeffe (hilbertClassPoly {disc = disc, inv = InvCode 4}))
        | _ =>
            let
              val deChoice : (int * int * int) option =
                if code = ~1 then
                  List.find (fn (p, q, pw) => isDoubleEtaCompatible (disc, p, q, pw)) doubleEtaCandidateSpecs
                else
                  case doubleEtaSpec code of
                    SOME (p, q, pw) =>
                      if isDoubleEtaCompatible (disc, p, q, pw) then SOME (p, q, pw)
                      else
                        MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
                          "discriminant incompatible with requested double-eta invariant")
                  | NONE => NONE
              val () =
                if code = ~1 then
                  (case deChoice of
                     SOME _ => ()
                   | NONE =>
                       MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
                         "no compatible double-eta invariant for discriminant"))
                else
                  case deChoice of
                    SOME _ => ()
                  | NONE =>
                      case code of
                        0 => ()
                      | 1 =>
                          if IntInf.mod (disc, eightI) <> oneI orelse IntInf.rem (disc, threeI) = zeroI then
                            MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
                              "Weber f invariant requires D == 1 (mod 8) and 3 not dividing D")
                          else ()
                      | 3 =>
                          if IntInf.mod (disc, eightI) <> oneI then
                            MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
                              "Weber f^3 invariant requires D == 1 (mod 8)")
                          else ()
                      | 5 =>
                          if IntInf.rem (disc, threeI) = zeroI then
                            MathError.raiseError (MathError.Domain, "SpecialPoly.hilbertClassPoly",
                              "gamma_2 invariant requires 3 not dividing D")
                          else ()
                      | _ =>
                          MathError.raiseError (MathError.Unsupported, "SpecialPoly.hilbertClassPoly",
                            "unsupported modular invariant code")
              val forms = reducedPrimForms disc
              val absDReal = Real.fromLargeInt (IntInf.toLarge (IntInf.~ disc))
              val estBits =
                List.foldl (fn ((a, _, _), s) =>
                  let val aR = Real.fromLargeInt (IntInf.toLarge a) in
                    s + Real.ceil (4.6 * Math.sqrt absDReal / aR)
                  end) 96 forms
              val b0Weber =
                if code = 1 orelse code = 3 then
                  let
                    val m32 = IntInf.fromInt 32
                    fun findB t =
                      if t >= 96 then threeI
                      else
                        let val tI = IntInf.fromInt t in
                          if IntInf.rem (IntInf.- (IntInf.* (tI, tI), disc), m32) = zeroI then tI
                          else findB (t + 6)
                        end
                  in
                    findB 3
                  end
                else zeroI
              val b0Double =
                case deChoice of
                  NONE => zeroI
                | SOME (pDE, qDE, _) =>
                    let
                      val nI = IntInf.fromInt (pDE * qDE)
                      val fourN = IntInf.* (fourI, nI)
                      val twoN = IntInf.* (twoI, nI)
                      fun findBD t =
                        if IntInf.>= (t, twoN) then zeroI
                        else if IntInf.rem (IntInf.- (t, disc), twoI) = zeroI andalso
                                IntInf.rem (IntInf.- (IntInf.* (t, t), disc), fourN) = zeroI then t
                        else findBD (IntInf.+ (t, oneI))
                    in
                      findBD zeroI
                    end
              fun computeAtPrec prec =
                case deChoice of
                  SOME (pDE, qDE, powDE) =>
                    let
                      val nDE = pDE * qDE
                      val nI = IntInf.fromInt nDE
                      val pairs =
                        List.map (fn (a, b, c) =>
                          let
                            val (a', b', _) = normalizeFormMod6NAnd24N (a, b, c, nI, b0Double)
                            val tau = formToTau (prec, a', b', disc)
                            val eta1 = SpecialBall.dedekindEta prec tau
                            val etaP = SpecialBall.dedekindEta prec
                              (ComplexBall.divide prec (tau, ComplexBall.fromInt pDE))
                            val etaQ = SpecialBall.dedekindEta prec
                              (ComplexBall.divide prec (tau, ComplexBall.fromInt qDE))
                            val etaN = SpecialBall.dedekindEta prec
                              (ComplexBall.divide prec (tau, ComplexBall.fromInt nDE))
                            val wRaw = ComplexBall.divide prec
                              (ComplexBall.mul prec (etaP, etaQ), ComplexBall.mul prec (eta1, etaN))
                            val wPow = if powDE = 2 then ComplexBall.mul prec (wRaw, wRaw) else wRaw
                          in
                            (a', wPow)
                          end) forms
                      val m24 = IntInf.fromInt 24
                      val m0 = (~ ((pDE - 1) * (qDE - 1))) mod 24
                      val m0Alt = (m0 + 12) mod 24
                      val m1Order = m0 :: m0Alt :: List.tabulate (24, fn i => i)
                      fun tryM1 [] = NONE
                        | tryM1 (m1 :: ms) =
                            let
                              val roots =
                                List.map (fn (a', w) =>
                                  let
                                    val exp24 = IntInf.mod (IntInf.* (a', IntInf.fromInt (m1 * powDE)), m24)
                                    val zeta24 = ComplexElem.expPiI prec
                                      (ComplexBall.fromRational prec
                                        (Rational.make (IntInf.* (twoI, exp24), m24)))
                                  in
                                    ComplexBall.mul prec (zeta24, w)
                                  end) pairs
                            in
                              case roundComplexPolyToInt (polyFromComplexRoots (prec, roots)) of
                                SOME poly => SOME poly
                              | NONE => tryM1 ms
                            end
                    in
                      tryM1 m1Order
                    end
                | NONE =>
                    let
                      val roots =
                        List.map (fn (a, b, c) =>
                          case code of
                            0 =>
                              let
                                val tau = formToTau (prec, a, b, disc)
                                val {g2, delta, ...} = SpecialBall.weierstrassInvariants prec tau
                                val g2Cube = ComplexBall.powInt prec (g2, threeI)
                              in
                                ComplexBall.divide prec (ComplexBall.mul prec (ComplexBall.fromInt 1728, g2Cube), delta)
                              end
                          | 5 =>
                              let
                                val (a', b', _) = normalizeFormMod3 (a, b, c)
                                val tau = formToTau (prec, a', b', disc)
                                val w = SpecialBall.weber prec (0, tau)
                                val w8 = ComplexBall.powInt prec (w, eightI)
                                val w24 = ComplexBall.powInt prec (w8, threeI)
                              in
                                ComplexBall.divide prec
                                  (ComplexBall.sub prec (w24, ComplexBall.fromInt 16), w8)
                              end
                          | 1 =>
                              let
                                val (a', b', _) = normalizeFormMod6And24 (a, b, c, b0Weber)
                                val tau = formToTau (prec, a', b', disc)
                                val w2 = SpecialBall.weber prec (2, tau)
                                val m48 = IntInf.fromInt 48
                                val exp48 = IntInf.mod (IntInf.+ (IntInf.* (a', b0Weber), IntInf.fromInt 24), m48)
                                val zeta48 = ComplexElem.expPiI prec
                                  (ComplexBall.fromRational prec (Rational.make (IntInf.* (twoI, exp48), m48)))
                              in
                                ComplexBall.mul prec (zeta48, w2)
                              end
                          | 3 =>
                              let
                                val (a', b', _) = normalizeFormMod6And24 (a, b, c, b0Weber)
                                val tau = formToTau (prec, a', b', disc)
                                val w2 = SpecialBall.weber prec (2, tau)
                                val m48 = IntInf.fromInt 48
                                val exp48 = IntInf.mod (IntInf.+ (IntInf.* (a', b0Weber), IntInf.fromInt 24), m48)
                                val zeta48 = ComplexElem.expPiI prec
                                  (ComplexBall.fromRational prec (Rational.make (IntInf.* (twoI, exp48), m48)))
                                val root1 = ComplexBall.mul prec (zeta48, w2)
                              in
                                ComplexBall.powInt prec (root1, threeI)
                              end
                          | _ => ComplexBall.indeterminate) forms
                    in
                      roundComplexPolyToInt (polyFromComplexRoots (prec, roots))
                    end
              fun loop prec =
                case computeAtPrec prec of
                  SOME poly => poly
                | NONE =>
                    if prec >= 8192 then
                      MathError.raiseError (MathError.Precision, "SpecialPoly.hilbertClassPoly",
                        "precision limit exceeded computing class polynomial")
                    else loop (prec * 2)
            in
              loop (Int.max (96, estBits))
            end
    end

  fun isClassPoly (p : IntPoly.t, discOpt : IntInf.int option)
        : (IntInf.int * modular_inv) option =
    let
      val d = IntPoly.degree p
    in
      if d < 1 orelse IntPoly.lead p <> oneI orelse not (PolyFactor.isIrreducibleInt p) then NONE
      else
        let
          fun checkDisc (disc : IntInf.int) : (IntInf.int * modular_inv) option =
            let
              val m4 = IntInf.mod (disc, fourI)
            in
              if IntInf.>= (disc, zeroI) orelse (m4 <> zeroI andalso m4 <> oneI) orelse
                 Option.isSome (MathBits.isSquare disc) then NONE
              else if IntInf.fromInt d <> Qfb.classNo disc then NONE
              else
                let
                  val pNeg = substNegX p
                  val pNegNorm = if d mod 2 = 1 then IntPoly.neg pNeg else pNeg
                  fun tryInv (inv, cond) =
                    if not cond then NONE
                    else
                      (let
                         val h = hilbertClassPoly {disc = disc, inv = inv}
                       in
                         if h = p orelse h = pNegNorm then SOME (disc, inv) else NONE
                       end
                       handle MathError.Error _ => NONE)
                  val isMod8 = (IntInf.mod (disc, eightI) = oneI)
                  val no3 = (IntInf.rem (disc, threeI) <> zeroI)
                in
                  case tryInv (InvJ, true) of
                    SOME res => SOME res
                  | NONE =>
                    (case tryInv (InvCode 5, no3) of
                       SOME res => SOME res
                     | NONE =>
                       (case tryInv (InvWeberF, isMod8 andalso no3) of
                          SOME res => SOME res
                        | NONE =>
                          (case tryInv (InvCode 2, isMod8 andalso no3) of
                             SOME res => SOME res
                           | NONE =>
                             (case tryInv (InvCode 3, isMod8) of
                                SOME res => SOME res
                              | NONE =>
                                (case tryInv (InvCode 4, isMod8 andalso no3) of
                                   SOME res => SOME res
                                 | NONE => tryInv (InvDoubleEta, true))))))
                end
            end
            handle MathError.Error _ => NONE
        in
          case discOpt of
            SOME disc => checkDisc disc
          | NONE =>
              let
                val roots =
                  PolyFactor.rootsComplex 64 (RatPoly.fromIntPoly p)
                  handle MathError.Error _ => []
                val maxAbs =
                  List.foldl (fn ((z, _), mx) =>
                    let val r = RealBall.toReal (ComplexBall.abs 32 z) in
                      if Real.isFinite r andalso r > mx then r else mx
                    end) 0.0 roots
                val pi = 3.14159265358979323846
                val candEstimates =
                  if maxAbs > 2.0 then
                    let
                      val l = Math.ln maxAbs / pi
                      val dJ = Real.round (l * l)
                      val dG2 = Real.round (9.0 * l * l)
                      fun around k =
                        List.tabulate (11, fn i => IntInf.fromInt (~ (k + i - 5)))
                    in
                      around dJ @ around dG2
                    end
                  else []
                fun findInCands [] = NONE
                  | findInCands (disc :: ds) =
                      case checkDisc disc of
                        SOME res => SOME res
                      | NONE => findInCands ds
              in
                case findInCands candEstimates of
                  SOME res => SOME res
                | NONE =>
                    let
                      val scanBound = Int.min (2000, 120 + 40 * d * d)
                      fun scan k =
                        if k > scanBound then NONE
                        else
                          let
                            val disc = IntInf.fromInt (~ k)
                          in
                            case checkDisc disc of
                              SOME res => SOME res
                            | NONE => scan (k + 1)
                          end
                    in
                      scan 3
                    end
              end
        end
    end

  (* ---- Modular polynomials Phi_L(X, Y) ---- *)

  fun seriesInv (s : IntInf.int vector, len : int) : IntInf.int vector =
    (* Invert s(t) with s[0] = 1 modulo t^len *)
    let
      val arr = Array.array (len, zeroI)
      val () = Array.update (arr, 0, oneI)
      fun fill k =
        if k >= len then ()
        else
          let
            val lim = Int.min (k, Vector.length s - 1)
            fun sum (j, acc) =
              if j > lim then acc
              else sum (j + 1, IntInf.- (acc, IntInf.* (Vector.sub (s, j), Array.sub (arr, k - j))))
          in
            Array.update (arr, k, sum (1, zeroI));
            fill (k + 1)
          end
    in
      fill 1;
      Array.vector arr
    end

  fun seriesMul (a : IntInf.int vector, b : IntInf.int vector, len : int) : IntInf.int vector =
    let
      val na = Int.min (len, Vector.length a)
      val nb = Int.min (len, Vector.length b)
      val arr = Array.array (len, zeroI)
      fun outer i =
        if i >= na then ()
        else
          let
            val ai = Vector.sub (a, i)
            val jMax = Int.min (nb - 1, len - 1 - i)
            fun inner j =
              if j > jMax then ()
              else
                (Array.update (arr, i + j, IntInf.+ (Array.sub (arr, i + j),
                   IntInf.* (ai, Vector.sub (b, j))));
                 inner (j + 1))
          in
            if ai <> zeroI then inner 0 else ();
            outer (i + 1)
          end
    in
      outer 0;
      Array.vector arr
    end

  fun seriesPow (s : IntInf.int vector, e : int, len : int) : IntInf.int vector =
    if e = 0 then Vector.tabulate (len, fn i => if i = 0 then oneI else zeroI)
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then seriesMul (acc, base, len) else acc in
              if k = 1 then acc' else go (seriesMul (base, base, len), k div 2, acc')
            end
      in
        go (s, e, Vector.tabulate (len, fn i => if i = 0 then oneI else zeroI))
      end

  fun eulerProdPow (e : int, len : int) : IntInf.int vector =
    (* (prod_{n>=1} (1 - q^n))^e up to q^(len-1) *)
    let
      (* Use Jacobi identity for cube: (prod (1 - q^n))^3 = sum_{k>=0} (-1)^k (2k+1) q^{k(k+1)/2} *)
      val arr = Array.array (len, zeroI)
      fun fillCube k =
        let val tri = k * (k + 1) div 2 in
          if tri >= len then ()
          else
            let
              val v = IntInf.fromInt (if k mod 2 = 1 then ~(2 * k + 1) else (2 * k + 1))
            in
              Array.update (arr, tri, v);
              fillCube (k + 1)
            end
        end
    in
      if e mod 3 = 0 then
        (fillCube 0; seriesPow (Array.vector arr, e div 3, len))
      else
        let
          (* Pentagonal number theorem for prod (1 - q^n) *)
          val pArr = Array.array (len, zeroI)
          fun fillPent k =
            let
              val p1 = k * (3 * k - 1) div 2
              val p2 = k * (3 * k + 1) div 2
              val sgn = if k mod 2 = 1 then IntInf.fromInt (~1) else oneI
            in
              if p1 < len then Array.update (pArr, p1, sgn) else ();
              if p2 < len then Array.update (pArr, p2, sgn) else ();
              if p1 < len orelse p2 < len then fillPent (k + 1) else ()
            end
          val () = Array.update (pArr, 0, oneI)
          val () = fillPent 1
          val base = Array.vector pArr
        in
          if e >= 0 then seriesPow (base, e, len)
          else seriesInv (seriesPow (base, ~e, len), len)
        end
    end

  fun sigma3Series (len : int) : IntInf.int vector =
    let
      val arr = Array.array (len, zeroI)
      val () = Array.update (arr, 0, oneI)
      val c240 = IntInf.fromInt 240
      fun loopD d =
        if d >= len then ()
        else
          let
            val dInf = IntInf.fromInt d
            val d3 = IntInf.* (c240, IntInf.* (dInf, IntInf.* (dInf, dInf)))
            fun multM m =
              if m >= len then ()
              else (Array.update (arr, m, IntInf.+ (Array.sub (arr, m), d3)); multM (m + d))
          in
            multM d;
            loopD (d + 1)
          end
    in
      loopD 1;
      Array.vector arr
    end

  (* Triangular peeling of symmetric Phi_L(X, Y) from X = f(q), Y = f(q^L),
     where f(q) = q^(-1/step) * (1 + sum_{k>=1} c_k q^k) with pole step >= 1.
     Here f(t^step) = t^(-1) * F(t^step). Two monomials (i1, j1) and (i2, j2)
     only interact when (i1 + L*j1) mod step = (i2 + L*j2) mod step. *)
  fun peelModularPoly (level : int, fSeries : IntInf.int vector, step : int) : IntPoly.t vector =
    let
      val l = level
      val maxPole = l * l + l
      val needLen = (maxPole div step) + 2
      val fPows = Vector.tabulate (l + 2, fn i => seriesPow (fSeries, i, needLen))
      val gSeries =
        Vector.tabulate (needLen, fn k =>
          if k mod l = 0 then Vector.sub (fSeries, k div l) else zeroI)
      val gPows = Vector.tabulate (l + 2, fn j => seriesPow (gSeries, j, needLen))
      val coeffs = Array.tabulate (l + 2, fn _ => Array.array (l + 2, zeroI))
      val () = Array.update (Array.sub (coeffs, 0), l + 1, oneI)
      val () = Array.update (Array.sub (coeffs, l + 1), 0, oneI)

      (* For each residue r in 0 .. step - 1, build the Laurent polynomial of known terms
         in t^(-k * step - r) and peel in decreasing pole order! *)
      fun monSeries (i : int, j : int, targetRes : int, maxPoleOrder : int)
            : IntInf.int array =
        let
          val pole = i + l * j
          val lenOut = maxPoleOrder + 1
          val out = Array.array (lenOut, zeroI)
          fun addScaled (aDeg : int, ser : IntInf.int vector) =
            if aDeg mod step <> targetRes then ()
            else
              let
                val sLen = Vector.length ser
                fun go k =
                  if k >= sLen then ()
                  else
                    let val pOrd = aDeg - k * step in
                      if pOrd >= 0 andalso pOrd < lenOut then
                        Array.update (out, pOrd, IntInf.+ (Array.sub (out, pOrd), Vector.sub (ser, k)))
                      else ();
                      go (k + 1)
                    end
              in
                go 0
              end
          val p1 = seriesMul (Vector.sub (fPows, i), Vector.sub (gPows, j), needLen)
          val () = addScaled (pole, p1)
          val () =
            if i <> j then
              let
                val pole2 = j + l * i
                val p2 = seriesMul (Vector.sub (fPows, j), Vector.sub (gPows, i), needLen)
              in
                addScaled (pole2, p2)
              end
            else ()
        in
          out
        end

      (* Sort all pairs (i, j) with 0 <= i <= j <= l by descending pole (i + l*j) *)
      val pairs =
        let
          fun collectI (i, acc) =
            if i > l then acc
            else
              let
                fun collectJ (j, acc2) =
                  if j > l then acc2
                  else collectJ (j + 1, (i, j) :: acc2)
              in
                collectI (i + 1, collectJ (i, acc))
              end
          fun cmp ((i1, j1), (i2, j2)) =
            Int.compare (i2 + l * j2, i1 + l * j1)
          fun sort [] = []
            | sort [x] = [x]
            | sort xs =
                let
                  fun sp [] = ([], []) | sp [a] = ([a], [])
                    | sp (a :: b :: t) = let val (l0, r0) = sp t in (a :: l0, b :: r0) end
                  fun mg ([], ys) = ys | mg (xs0, []) = xs0
                    | mg (a :: as0, b :: bs0) =
                        case cmp (a, b) of GREATER => b :: mg (a :: as0, bs0) | _ => a :: mg (as0, b :: bs0)
                  val (l0, r0) = sp xs
                in mg (sort l0, sort r0) end
        in
          sort (collectI (0, []))
        end

      (* Residue buckets: residAcc[r][p] stores current sum of known terms at pole p *)
      val residAcc = Array.tabulate (step, fn _ => Array.array (maxPole + 1, zeroI))
      val rTop = (l * (l + 1)) mod step
      val rX = (l + 1) mod step
      val () =
        let
          val initTop = monSeries (0, l + 1, rTop, maxPole)
          val arrTop = Array.sub (residAcc, rTop)
          fun copy k = if k > maxPole then ()
            else (Array.update (arrTop, k, Array.sub (initTop, k)); copy (k + 1))
        in
          copy 0
        end
      val () =
        if rX <> rTop then
          let
            val initX = monSeries (0, l + 1, rX, maxPole)
            val arrX = Array.sub (residAcc, rX)
            fun copy k = if k > maxPole then ()
              else (Array.update (arrX, k, Array.sub (initX, k)); copy (k + 1))
          in
            copy 0
          end
        else ()

      fun processPair (i, j) =
        let
          val pole = i + l * j
          val res = pole mod step
          val arr = Array.sub (residAcc, res)
          val cij = IntInf.~ (Array.sub (arr, pole))
        in
          Array.update (Array.sub (coeffs, i), j, cij);
          Array.update (Array.sub (coeffs, j), i, cij);
          if cij <> zeroI then
            let
              (* Update ALL residue buckets where (i + L*j) or (j + L*i) contributes *)
              val res1 = (i + l * j) mod step
              val ser1 = monSeries (i, j, res1, maxPole)
              val arr1 = Array.sub (residAcc, res1)
              fun upd1 k = if k > maxPole then ()
                else (Array.update (arr1, k, IntInf.+ (Array.sub (arr1, k), IntInf.* (cij, Array.sub (ser1, k))));
                      upd1 (k + 1))
              val () = upd1 0
              val res2 = (j + l * i) mod step
            in
              if i <> j andalso res2 <> res1 then
                let
                  val ser2 = monSeries (i, j, res2, maxPole)
                  val arr2 = Array.sub (residAcc, res2)
                  fun upd2 k = if k > maxPole then ()
                    else (Array.update (arr2, k, IntInf.+ (Array.sub (arr2, k), IntInf.* (cij, Array.sub (ser2, k))));
                          upd2 (k + 1))
                in
                  upd2 0
                end
              else ()
            end
          else ()
        end
      val () = List.app processPair pairs
    in
      Vector.tabulate (l + 2, fn i =>
        IntPoly.fromCoeffs (Vector.tabulate (l + 2, fn j =>
          Array.sub (Array.sub (coeffs, i), j))))
    end

  fun parseSeaData (level : int, dataCfg : MathData.config) : IntPoly.t vector option =
    if not (MathData.hasPackage (dataCfg, MathData.SeaData)) then NONE
    else
      let
        val d = MathData.loadPackageFile (dataCfg, MathData.SeaData, "sea" ^ Int.toString level)
        fun evalInt (MathData.DInt k) = SOME k
          | evalInt (MathData.DNeg x) = Option.map IntInf.~ (evalInt x)
          | evalInt _ = NONE
        fun datumToPoly (MathData.DVec v) =
              let
                val items = Vector.foldr (fn (e, acc) =>
                  case acc of NONE => NONE
                  | SOME l => (case evalInt e of SOME k => SOME (k :: l) | NONE => NONE)) (SOME []) v
              in
                Option.map (fn l => IntPoly.fromCoeffs (Vector.fromList l)) items
              end
          | datumToPoly _ = NONE
      in
        case d of
          MathData.DVec rows =>
            if Vector.length rows = level + 2 then
              let
                val polys = Vector.foldr (fn (e, acc) =>
                  case acc of NONE => NONE
                  | SOME l => (case datumToPoly e of SOME p => SOME (p :: l) | NONE => NONE)) (SOME []) rows
              in
                Option.map Vector.fromList polys
              end
            else NONE
        | _ => NONE
      end
      handle MathError.Error _ => NONE

  fun modularPoly {level : int, inv : modular_inv, dataCfg : MathData.config} : IntPoly.t vector =
    let
      val code = resolveInvCode inv
      val lInf = IntInf.fromInt level
    in
      if level < 2 then
        MathError.raiseError (MathError.Domain, "SpecialPoly.modularPoly", "level must be >= 2")
      else if not (Prime.isPrime lInf) then
        MathError.raiseError (MathError.NotPrime, "SpecialPoly.modularPoly", "level must be prime")
      else
        case (code, parseSeaData (level, dataCfg)) of
          (0, SOME v) => v
        | _ =>
            let
              val maxPole = level * level + level
            in
              case code of
                0 =>
                  let
                    val len = maxPole + 2
                    val e4 = sigma3Series len
                    val e4Cube = seriesPow (e4, 3, len)
                    val deltaOverQ = eulerProdPow (24, len)
                    val jSeries = seriesMul (e4Cube, seriesInv (deltaOverQ, len), len)
                  in
                    peelModularPoly (level, jSeries, 1)
                  end
              | 5 =>
                  if level = 3 then
                    MathError.raiseError (MathError.Domain, "SpecialPoly.modularPoly",
                      "gamma_2 invariant incompatible with level 3")
                  else
                    let
                      val len = (maxPole div 3) + 2
                      val e4 = sigma3Series len
                      val eta8 = eulerProdPow (8, len)
                      val g2Series = seriesMul (e4, seriesInv (eta8, len), len)
                    in
                      peelModularPoly (level, g2Series, 3)
                    end
              | 1 =>
                  if level = 2 orelse level = 3 then
                    MathError.raiseError (MathError.Domain, "SpecialPoly.modularPoly",
                      "Weber f invariant incompatible with levels 2 and 3")
                  else
                    let
                      (* f(q) = q^(-1/48) * prod_{m>=1} (1 + q^(m - 1/2)) = t^(-1) * F(u), u = q^(1/2) = t^24 *)
                      val lenU = (maxPole div 24) + 3
                      (* prod_{m>=1} (1 + u^(2m - 1)) = prod (1 - u^(4m-2)) / prod (1 - u^(2m-1)) *)
                      val arr = Array.array (lenU, zeroI)
                      val () = Array.update (arr, 0, oneI)
                      fun mulFactor m =
                        let val degM = 2 * m - 1 in
                          if degM >= lenU then ()
                          else
                            let
                              fun down i =
                                if i < degM then ()
                                else (Array.update (arr, i, IntInf.+ (Array.sub (arr, i),
                                        Array.sub (arr, i - degM))); down (i - 1))
                            in
                              down (lenU - 1);
                              mulFactor (m + 1)
                            end
                        end
                      val () = mulFactor 1
                    in
                      peelModularPoly (level, Array.vector arr, 24)
                    end
              | 6 =>
                  if level = 2 orelse level = 3 then
                    MathError.raiseError (MathError.Domain, "SpecialPoly.modularPoly",
                      "double-eta w_{2,3} invariant incompatible with levels 2 and 3")
                  else
                    let
                      (* w_{2,3}(q) = (eta(tau/2) eta(tau/3)) / (eta(tau) eta(tau/6))
                         Let u = q^(1/6), w_{2,3}(u^6) = u^(-1/2) * ... => u = t^2, q = t^12, step = 12 *)
                      val lenT = (maxPole div 12) + 3
                      (* Expand in u = q^(1/6) directly: (eta(u^3) * eta(u^2)) / (eta(u^6) * eta(u)) *)
                      fun scaleEuler (scale : int, exp : int) : IntInf.int vector =
                        let
                          val subLen = (lenT + scale - 1) div scale + 1
                          val base = eulerProdPow (exp, subLen)
                        in
                          Vector.tabulate (lenT, fn i =>
                            if i mod scale = 0 andalso (i div scale) < Vector.length base then
                              Vector.sub (base, i div scale)
                            else zeroI)
                        end
                      val n2 = scaleEuler (2, 1)
                      val n3 = scaleEuler (3, 1)
                      val d1 = scaleEuler (1, ~1)
                      val d6 = scaleEuler (6, ~1)
                      val wSeries = seriesMul (seriesMul (n2, n3, lenT), seriesMul (d1, d6, lenT), lenT)
                    in
                      peelModularPoly (level, wSeries, 12)
                    end
              | _ =>
                  MathError.raiseError (MathError.Unsupported, "SpecialPoly.modularPoly",
                    "unsupported modular invariant code")
            end
    end
end
