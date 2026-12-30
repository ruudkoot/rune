(* Arbitrary finite fields `F_{p^n}` with deterministic sparse defining
   polynomials, fast Frobenius matrix endomorphisms, discrete logarithms
   (Pohlig-Hellman + BSGS / Pollard-rho), canonical commuting subfield
   embeddings, extensions, and `FieldCtx` / `FiniteFieldCtx` adapters. *)

structure FiniteField :> FINITE_FIELD_MOD =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val pow2_64 : IntInf.int = IntInf.<< (oneI, 0w64)

  type elt = IntInf.int vector

  type conway_hook = IntInf.int * int -> IntInf.int vector option

  type field = {
    p : IntInf.int,
    n : int,
    q : IntInf.int,
    modPoly : IntInf.int vector,
    frobCols : IntInf.int vector vector,
    conway : bool
  }

  (* ---- Integer helpers ---- *)

  fun intInfToAscii (x : IntInf.int) : string =
    if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.~ x)
    else IntInf.toString x

  val bitLen : IntInf.int -> int = MathAlgNtInternal.bitLen
  val gcdInf : IntInf.int * IntInf.int -> IntInf.int = MathAlgNtInternal.gcdInf
  val extGcdInf : IntInf.int * IntInf.int -> {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    MathAlgNtInternal.extGcdInf

  fun powInt (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 orelse b = oneI then oneI
    else if b = zeroI then zeroI
    else
      let
        fun go (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (IntInf.* (base, base), k', acc')
          end
      in
        go (b, e, oneI)
      end

  fun invModP (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val a0 = IntInf.mod (a, p)
      val {g, u, ...} = extGcdInf (a0, p)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "FiniteField", "element not invertible modulo p")
      else
        IntInf.mod (u, p)
    end

  (* ---- Primality and integer factorization ---- *)
  val isPrime : IntInf.int -> bool = MathAlgNtInternal.isPrime
  val mergeFactors : (IntInf.int * int) list * (IntInf.int * int) list -> (IntInf.int * int) list =
    MathAlgNtInternal.mergeFactors
  val factorInt : IntInf.int -> (IntInf.int * int) list = MathAlgNtInternal.factorInt

    fun divisorsSmall (n : int) : int list =
      let
        fun collect (d, accLo, accHi) =
          if d > n div d then List.revAppend (accLo, accHi)
          else if n mod d = 0 then
            let
              val q = n div d
            in
              if q = d then collect (d + 1, d :: accLo, accHi)
              else collect (d + 1, d :: accLo, q :: accHi)
            end
          else
            collect (d + 1, accLo, accHi)
      in
        collect (1, [], [])
      end

    fun distinctPrimeDivisorsSmall (n : int) : int list =
      let
        fun go (x, d, acc) =
          if x <= 1 then List.rev acc
          else if d > x div d then List.rev (x :: acc)
          else if x mod d = 0 then
            let
              fun strip m = if m mod d = 0 then strip (m div d) else m
            in
              go (strip x, d + (if d = 2 then 1 else 2), d :: acc)
            end
          else
            go (x, d + (if d = 2 then 1 else 2), acc)
      in
        go (n, 2, [])
      end

    fun factorPnm1 (p : IntInf.int, n : int) : (IntInf.int * int) list =
      if n <= 1 then factorInt (IntInf.- (p, oneI))
      else
        let
          val divs = divisorsSmall n
          val tbl = Array.array (List.length divs, oneI)
          val divVec = Vector.fromList divs
          fun computePhi i =
            if i >= Vector.length divVec then ()
            else
              let
                val d = Vector.sub (divVec, i)
                val pdm1 = IntInf.- (powInt (p, d), oneI)
                fun divProper (j, cur) =
                  if j >= i then cur
                  else if d mod Vector.sub (divVec, j) = 0 then
                    divProper (j + 1, IntInf.quot (cur, Array.sub (tbl, j)))
                  else
                    divProper (j + 1, cur)
              in
                Array.update (tbl, i, divProper (0, pdm1));
                computePhi (i + 1)
              end
          val () = computePhi 0
        in
          Array.foldl (fn (v, acc) => mergeFactors (acc, factorInt v)) [] tbl
        end

  (* ---- Polynomial operations over F_p (ascending IntInf.int vector) ---- *)

  val zeroV : IntInf.int vector = Vector.fromList []
  val oneV : IntInf.int vector = Vector.fromList [oneI]

  fun trimP (p : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    let
      val len = Vector.length v
      val arr = Array.tabulate (len, fn i => IntInf.mod (Vector.sub (v, i), p))
      fun findTop i =
        if i < 0 then ~1
        else if Array.sub (arr, i) = zeroI then findTop (i - 1)
        else i
      val top = findTop (len - 1)
    in
      if top < 0 then zeroV
      else Vector.tabulate (top + 1, fn i => Array.sub (arr, i))
    end

  fun trimNorm (v : IntInf.int vector) : IntInf.int vector =
    let
      fun findTop i =
        if i < 0 then ~1
        else if Vector.sub (v, i) = zeroI then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then zeroV
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun coeffP (v : IntInf.int vector, i : int) : IntInf.int =
    if i < Vector.length v then Vector.sub (v, i) else zeroI

  fun addP (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val len = Int.max (Vector.length a, Vector.length b)
    in
      trimNorm (Vector.tabulate (len, fn i =>
        let
          val s = IntInf.+ (coeffP (a, i), coeffP (b, i))
        in
          if IntInf.>= (s, p) then IntInf.- (s, p) else s
        end))
    end

  fun subP (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val len = Int.max (Vector.length a, Vector.length b)
    in
      trimNorm (Vector.tabulate (len, fn i =>
        let
          val d = IntInf.- (coeffP (a, i), coeffP (b, i))
        in
          if IntInf.< (d, zeroI) then IntInf.+ (d, p) else d
        end))
    end

  fun negP (p : IntInf.int, a : IntInf.int vector) : IntInf.int vector =
    Vector.map (fn c => if c = zeroI then zeroI else IntInf.- (p, c)) a

  fun scaleP (p : IntInf.int, c : IntInf.int, a : IntInf.int vector) : IntInf.int vector =
    let
      val c0 = IntInf.mod (c, p)
    in
      if c0 = zeroI orelse Vector.length a = 0 then zeroV
      else if c0 = oneI then a
      else trimNorm (Vector.map (fn ci => IntInf.mod (IntInf.* (c0, ci), p)) a)
    end

  fun mulP (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then zeroV
      else
        let
          val arr = Array.array (na + nb - 1, zeroI)
          fun outer i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= nb then ()
                  else
                    let
                      val idx = i + j
                    in
                      Array.update (arr, idx, IntInf.+ (Array.sub (arr, idx), IntInf.* (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if ai <> zeroI then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
          fun modAll i =
            if i >= na + nb - 1 then ()
            else (Array.update (arr, i, IntInf.mod (Array.sub (arr, i), p)); modAll (i + 1))
          val () = modAll 0
        in
          trimNorm (Array.vector arr)
        end
    end

  fun divRemP (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector)
      : IntInf.int vector * IntInf.int vector =
    let
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "FiniteField", "polynomial division by zero")
      else if da < db then (zeroV, a)
      else
        let
          val invLc = invModP (Vector.sub (b, db), p)
          val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
          val qArr = Array.array (da - db + 1, zeroI)
          fun step k =
            if k < db then ()
            else
              let
                val ck = IntInf.mod (Array.sub (rem, k), p)
              in
                if ck = zeroI then
                  (Array.update (rem, k, zeroI); step (k - 1))
                else
                  let
                    val qCoeff = IntInf.mod (IntInf.* (ck, invLc), p)
                    val shift = k - db
                    val () = Array.update (qArr, shift, qCoeff)
                    fun subLoop j =
                      if j >= db then ()
                      else
                        let
                          val idx = shift + j
                          val v = IntInf.- (Array.sub (rem, idx), IntInf.* (qCoeff, Vector.sub (b, j)))
                        in
                          Array.update (rem, idx, v);
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0;
                    step (k - 1)
                  end
              end
          val () = step da
          fun normRem i =
            if i >= db then ()
            else (Array.update (rem, i, IntInf.mod (Array.sub (rem, i), p)); normRem (i + 1))
          val () = normRem 0
          val remVec = Vector.tabulate (db, fn i => Array.sub (rem, i))
        in
          (trimNorm (Array.vector qArr), trimNorm remVec)
        end
    end

  fun remP (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    #2 (divRemP (p, a, b))

  fun gcdP (p : IntInf.int, a0 : IntInf.int vector, b0 : IntInf.int vector) : IntInf.int vector =
    let
      fun go (a, b) =
        if Vector.length b = 0 then a
        else go (b, remP (p, a, b))
      val g = go (a0, b0)
    in
      if Vector.length g = 0 then zeroV
      else
        let
          val lc = Vector.sub (g, Vector.length g - 1)
        in
          if lc = oneI then g else scaleP (p, invModP (lc, p), g)
        end
    end

  fun gcdExtP (p : IntInf.int, a0 : IntInf.int vector, b0 : IntInf.int vector)
      : IntInf.int vector * IntInf.int vector * IntInf.int vector =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if Vector.length r1 = 0 then (r0, s0, t0)
        else
          let
            val (q, r2) = divRemP (p, r0, r1)
            val s2 = subP (p, s0, mulP (p, q, s1))
            val t2 = subP (p, t0, mulP (p, q, t1))
          in
            go (r1, r2, s1, s2, t1, t2)
          end
      val (g, s, t) = go (a0, b0, oneV, zeroV, zeroV, oneV)
    in
      if Vector.length g = 0 then (zeroV, zeroV, zeroV)
      else
        let
          val lc = Vector.sub (g, Vector.length g - 1)
          val invLc = invModP (lc, p)
        in
          (scaleP (p, invLc, g), scaleP (p, invLc, s), scaleP (p, invLc, t))
        end
    end

  fun polyPowModP (p : IntInf.int, base : IntInf.int vector, exp : IntInf.int, modP : IntInf.int vector)
      : IntInf.int vector =
    if exp = zeroI then remP (p, oneV, modP)
    else
      let
        fun go (b, e, acc) =
          let
            val acc' = if IntInf.andb (e, oneI) <> zeroI then remP (p, mulP (p, acc, b), modP) else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else go (remP (p, mulP (p, b, b), modP), e', acc')
          end
      in
        go (remP (p, base, modP), exp, remP (p, oneV, modP))
      end

  fun polyComposeModP (p : IntInf.int, f : IntInf.int vector, g : IntInf.int vector, modP : IntInf.int vector)
      : IntInf.int vector =
    let
      val len = Vector.length f
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.sub (f, i)
            val shifted = remP (p, mulP (p, acc, g), modP)
            val acc' = if ci = zeroI then shifted else addP (p, shifted, Vector.fromList [ci])
          in
            horner (i - 1, acc')
          end
    in
      if len = 0 then zeroV else horner (len - 1, zeroV)
    end

  fun polyFrobPowP (p : IntInf.int, frob1 : IntInf.int vector, k : int, modP : IntInf.int vector)
      : IntInf.int vector =
    if k = 0 then remP (p, Vector.fromList [zeroI, oneI], modP)
    else
      let
        fun go (cur, e, acc) =
          if e = 0 then acc
          else
            let
              val acc' = if e mod 2 = 1 then polyComposeModP (p, acc, cur, modP) else acc
              val cur' = if e > 1 then polyComposeModP (p, cur, cur, modP) else cur
            in
              go (cur', e div 2, acc')
            end
      in
        go (frob1, k, Vector.fromList [zeroI, oneI])
      end

  fun isIrredOverFp (p : IntInf.int, f : IntInf.int vector) : bool =
    let
      val n = Vector.length f - 1
    in
      if n < 1 then false
      else if n = 1 then true
      else if Vector.sub (f, 0) = zeroI then false
      else if p = twoI andalso
              let
                val wt = Vector.foldl (fn (c, acc) => if c <> zeroI then acc + 1 else acc) 0 f
              in wt mod 2 = 0 end then false
      else
        let
          val xPoly = Vector.fromList [zeroI, oneI]
          val frob1 = polyPowModP (p, xPoly, p, f)
          val primes = distinctPrimeDivisorsSmall n
          val exps = List.rev (List.map (fn q => n div q) primes)
          fun checkExps ([], _, _) = true
            | checkExps (e :: es, prevK, prevH) =
                let
                  val h =
                    if e - prevK = 1 then polyComposeModP (p, prevH, frob1, f)
                    else polyComposeModP (p, prevH, polyFrobPowP (p, frob1, e - prevK, f), f)
                  val g = gcdP (p, f, subP (p, h, xPoly))
                in
                  if Vector.length g > 1 then false
                  else checkExps (es, e, h)
                end
          (* First verify gcd(f, t^p - t) = 1? Wait: handled by checkExps or fast check *)
        in
          if not (checkExps (exps, 0, xPoly)) then false
          else
            let
              val hN = polyFrobPowP (p, frob1, n, f)
            in
              hN = xPoly
            end
        end
    end

  fun selectSparseIrred (p : IntInf.int, n : int) : IntInf.int vector =
    if n = 1 then Vector.fromList [zeroI, oneI]
    else
      let
        fun makeDense (terms : (int * IntInf.int) list) : IntInf.int vector =
          let
            val arr = Array.array (n + 1, zeroI)
            val () = Array.update (arr, n, oneI)
            val () = List.app (fn (deg, c) => Array.update (arr, deg, IntInf.mod (c, p))) terms
          in
            Array.vector arr
          end

        val smallCoeffs : IntInf.int list =
          let
            val pm1 = IntInf.- (p, oneI)
            fun build (k, acc) =
              if k > 32 orelse IntInf.>= (IntInf.fromInt k, p) then List.rev acc
              else
                let
                  val ck = IntInf.fromInt k
                  val negCk = IntInf.- (p, ck)
                  val acc1 = ck :: acc
                  val acc2 = if negCk <> ck andalso IntInf.> (negCk, ck) then negCk :: acc1 else acc1
                in
                  build (k + 1, acc2)
                end
          in
            if IntInf.<= (p, IntInf.fromInt 64) then
              List.tabulate (IntInf.toInt pm1, fn i => IntInf.fromInt (i + 1))
            else
              build (1, [])
          end

        (* 1. Binomials: t^n + c *)
        fun searchBinomials () =
          let
            fun go [] = NONE
              | go (c :: cs) =
                  let val cand = makeDense [(0, c)]
                  in if isIrredOverFp (p, cand) then SOME cand else go cs end
          in
            go smallCoeffs
          end

        (* 2. Trinomials: t^n + a*t^k + c *)
        fun searchTrinomials () =
          let
            val aList = if p = twoI then [oneI] else List.take (smallCoeffs, Int.min (8, List.length smallCoeffs))
            val cList = smallCoeffs
            fun loopK k =
              if k >= n then NONE
              else
                let
                  fun loopA [] = loopK (k + 1)
                    | loopA (a :: asRest) =
                        let
                          fun loopC [] = loopA asRest
                            | loopC (c :: cs) =
                                let val cand = makeDense [(k, a), (0, c)]
                                in if isIrredOverFp (p, cand) then SOME cand else loopC cs end
                        in
                          loopC cList
                        end
                in
                  loopA aList
                end
          in
            loopK 1
          end

        (* 3. 4-term (p > 2) and 5-term (p = 2 and p > 2) sparse polynomials *)
        fun searchQuad () =
          if p = twoI then NONE
          else
            let
              fun loopA a =
                if a >= n then NONE
                else
                  let
                    fun loopB b =
                      if b >= a then loopA (a + 1)
                      else
                        let
                          fun loopC [] = loopB (b + 1)
                            | loopC (c :: cs) =
                                let val cand = makeDense [(a, oneI), (b, oneI), (0, c)]
                                in if isIrredOverFp (p, cand) then SOME cand else loopC cs end
                        in
                          loopC (List.take (smallCoeffs, Int.min (12, List.length smallCoeffs)))
                        end
                  in
                    loopB 1
                  end
            in
              loopA 2
            end

        fun searchPenta () =
          let
            fun loopA a =
              if a >= n then NONE
              else
                let
                  fun loopB b =
                    if b >= a then loopA (a + 1)
                    else
                      let
                        fun loopC c =
                          if c >= b then loopB (b + 1)
                          else
                            let
                              val cand = makeDense [(a, oneI), (b, oneI), (c, oneI), (0, oneI)]
                            in
                              if isIrredOverFp (p, cand) then SOME cand else loopC (c + 1)
                            end
                      in
                        loopC 1
                      end
                in
                  loopB 2
                end
          in
            loopA 3
          end

        (* 4. Deterministic dense fallback *)
        fun searchFallback (idx : IntInf.int) =
          let
            val arr = Array.array (n + 1, zeroI)
            val () = Array.update (arr, n, oneI)
            fun fill (pos, x) =
              if pos >= n then ()
              else
                let
                  val (q, r) = IntInf.quotRem (x, p)
                in
                  Array.update (arr, pos, r);
                  fill (pos + 1, q)
                end
            val () = fill (0, idx)
            val cand = Array.vector arr
          in
            if Array.sub (arr, 0) <> zeroI andalso isIrredOverFp (p, cand) then cand
            else searchFallback (IntInf.+ (idx, oneI))
          end
      in
        case searchBinomials () of
          SOME poly => poly
        | NONE =>
            case searchTrinomials () of
              SOME poly => poly
            | NONE =>
                case searchQuad () of
                  SOME poly => poly
                | NONE =>
                    case searchPenta () of
                      SOME poly => poly
                    | NONE => searchFallback oneI
      end

  fun buildField (p : IntInf.int, modPoly : IntInf.int vector, conway : bool) : field =
    let
      val n = Vector.length modPoly - 1
      val q = powInt (p, n)
      val xPoly = Vector.fromList [zeroI, oneI]
      val frob1 =
        if n = 1 then oneV
        else polyPowModP (p, xPoly, p, modPoly)
      val colsArr = Array.array (n, zeroV)
      val () = Array.update (colsArr, 0, oneV)
      fun fillCols j =
        if j >= n then ()
        else
          let
            val prev = Array.sub (colsArr, j - 1)
            val nxt = remP (p, mulP (p, prev, frob1), modPoly)
          in
            Array.update (colsArr, j, nxt);
            fillCols (j + 1)
          end
      val () = fillCols 1
    in
      {
        p = p,
        n = n,
        q = q,
        modPoly = modPoly,
        frobCols = Array.vector colsArr,
        conway = conway
      }
    end

  (* ---- Verified Conway polynomial tables and degree 1-2 generators ---- *)

  fun vecOfInts (xs : int list) : IntInf.int vector =
    Vector.fromList (List.map IntInf.fromInt xs)

  fun smallestPrimRootModP (p : IntInf.int) : IntInf.int =
    if p = twoI then oneI
    else
      let
        val pm1 = IntInf.- (p, oneI)
        val qs = MathAlgNtInternal.distinctPrimes pm1
        val exps = List.map (fn q => IntInf.quot (pm1, q)) qs
        fun search g =
          if List.all (fn e => MathAlgNtInternal.modPow (g, e, p) <> oneI) exps then g
          else search (IntInf.+ (g, oneI))
      in
        search twoI
      end

  fun isPrimitivePoly (p : IntInf.int, f : IntInf.int vector) : bool =
    let
      val n = Vector.length f - 1
    in
      if not (isIrredOverFp (p, f)) then false
      else
        let
          val qm1 = IntInf.- (powInt (p, n), oneI)
          val facs = factorPnm1 (p, n)
          val xPoly = remP (p, Vector.fromList [zeroI, oneI], f)
        in
          List.all (fn (qi, _) => polyPowModP (p, xPoly, IntInf.quot (qm1, qi), f) <> oneV) facs
        end
    end

  (* Official Lubeck/GAP/Magma Conway polynomials C_{p,n}(t) in ascending order. *)
  fun lookupConwayTable (p : IntInf.int, n : int) : IntInf.int vector option =
    if IntInf.> (p, IntInf.fromInt 31) then NONE
    else
      case (IntInf.toInt p, n) of
        (* p = 2, degrees 1..24 *)
        (2, 1) => SOME (vecOfInts [1, 1])
      | (2, 2) => SOME (vecOfInts [1, 1, 1])
      | (2, 3) => SOME (vecOfInts [1, 1, 0, 1])
      | (2, 4) => SOME (vecOfInts [1, 1, 0, 0, 1])
      | (2, 5) => SOME (vecOfInts [1, 0, 1, 0, 0, 1])
      | (2, 6) => SOME (vecOfInts [1, 1, 0, 1, 1, 0, 1])
      | (2, 7) => SOME (vecOfInts [1, 1, 0, 0, 0, 0, 0, 1])
      | (2, 8) => SOME (vecOfInts [1, 0, 1, 1, 1, 0, 0, 0, 1])
      | (2, 9) => SOME (vecOfInts [1, 0, 0, 0, 1, 0, 0, 0, 0, 1])
      | (2, 10) => SOME (vecOfInts [1, 1, 1, 1, 0, 1, 1, 0, 0, 0, 1])
      | (2, 11) => SOME (vecOfInts [1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 12) => SOME (vecOfInts [1, 1, 0, 1, 0, 1, 1, 1, 0, 0, 0, 0, 1])
      | (2, 13) => SOME (vecOfInts [1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 14) => SOME (vecOfInts [1, 0, 0, 1, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 1])
      | (2, 15) => SOME (vecOfInts [1, 0, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 16) => SOME (vecOfInts [1, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 17) => SOME (vecOfInts [1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 18) => SOME (vecOfInts [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 1])
      | (2, 19) => SOME (vecOfInts [1, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 20) => SOME (vecOfInts [1, 1, 0, 0, 1, 1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 21) => SOME (vecOfInts [1, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 22) => SOME (vecOfInts [1, 0, 0, 0, 0, 1, 1, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 23) => SOME (vecOfInts [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (2, 24) => SOME (vecOfInts [1, 0, 0, 1, 0, 1, 0, 1, 0, 1, 1, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1])
        (* p = 3, degrees 1..14 *)
      | (3, 1) => SOME (vecOfInts [1, 1])
      | (3, 2) => SOME (vecOfInts [2, 2, 1])
      | (3, 3) => SOME (vecOfInts [1, 2, 0, 1])
      | (3, 4) => SOME (vecOfInts [2, 0, 0, 2, 1])
      | (3, 5) => SOME (vecOfInts [1, 2, 0, 0, 0, 1])
      | (3, 6) => SOME (vecOfInts [2, 2, 1, 0, 2, 0, 1])
      | (3, 7) => SOME (vecOfInts [1, 0, 2, 0, 0, 0, 0, 1])
      | (3, 8) => SOME (vecOfInts [2, 2, 2, 0, 1, 2, 0, 0, 1])
      | (3, 9) => SOME (vecOfInts [1, 1, 2, 2, 0, 0, 0, 0, 0, 1])
      | (3, 10) => SOME (vecOfInts [2, 1, 0, 0, 2, 2, 2, 0, 0, 0, 1])
      | (3, 11) => SOME (vecOfInts [1, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (3, 12) => SOME (vecOfInts [2, 0, 1, 0, 1, 1, 1, 0, 0, 0, 0, 0, 1])
      | (3, 13) => SOME (vecOfInts [1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
      | (3, 14) => SOME (vecOfInts [2, 0, 1, 2, 0, 1, 2, 1, 1, 2, 0, 0, 0, 0, 1])
        (* p = 5, degrees 1..10 *)
      | (5, 1) => SOME (vecOfInts [3, 1])
      | (5, 2) => SOME (vecOfInts [2, 4, 1])
      | (5, 3) => SOME (vecOfInts [3, 3, 0, 1])
      | (5, 4) => SOME (vecOfInts [2, 4, 4, 0, 1])
      | (5, 5) => SOME (vecOfInts [3, 4, 0, 0, 0, 1])
      | (5, 6) => SOME (vecOfInts [2, 0, 1, 4, 1, 0, 1])
      | (5, 7) => SOME (vecOfInts [3, 3, 0, 0, 0, 0, 0, 1])
      | (5, 8) => SOME (vecOfInts [2, 4, 3, 0, 1, 0, 0, 0, 1])
      | (5, 9) => SOME (vecOfInts [3, 1, 0, 2, 0, 0, 0, 0, 0, 1])
      | (5, 10) => SOME (vecOfInts [2, 1, 4, 2, 3, 3, 0, 0, 0, 0, 1])
        (* p = 7, degrees 1..8 *)
      | (7, 1) => SOME (vecOfInts [4, 1])
      | (7, 2) => SOME (vecOfInts [3, 6, 1])
      | (7, 3) => SOME (vecOfInts [4, 0, 6, 1])
      | (7, 4) => SOME (vecOfInts [3, 4, 5, 0, 1])
      | (7, 5) => SOME (vecOfInts [4, 1, 0, 0, 0, 1])
      | (7, 6) => SOME (vecOfInts [3, 6, 4, 5, 1, 0, 1])
      | (7, 7) => SOME (vecOfInts [4, 6, 0, 0, 0, 0, 0, 1])
      | (7, 8) => SOME (vecOfInts [3, 2, 6, 4, 0, 0, 0, 0, 1])
        (* p = 11, degrees 1..6 *)
      | (11, 1) => SOME (vecOfInts [9, 1])
      | (11, 2) => SOME (vecOfInts [2, 7, 1])
      | (11, 3) => SOME (vecOfInts [9, 2, 0, 1])
      | (11, 4) => SOME (vecOfInts [2, 10, 8, 0, 1])
      | (11, 5) => SOME (vecOfInts [9, 0, 10, 0, 0, 1])
      | (11, 6) => SOME (vecOfInts [2, 7, 6, 4, 3, 0, 1])
        (* p = 13, degrees 1..6 *)
      | (13, 1) => SOME (vecOfInts [11, 1])
      | (13, 2) => SOME (vecOfInts [2, 12, 1])
      | (13, 3) => SOME (vecOfInts [11, 2, 0, 1])
      | (13, 4) => SOME (vecOfInts [2, 12, 3, 0, 1])
      | (13, 5) => SOME (vecOfInts [11, 4, 0, 0, 0, 1])
      | (13, 6) => SOME (vecOfInts [2, 11, 11, 10, 0, 0, 1])
        (* p = 17, 19, 23, 29, 31, degrees 1..4 *)
      | (17, 1) => SOME (vecOfInts [14, 1])
      | (17, 2) => SOME (vecOfInts [3, 16, 1])
      | (17, 3) => SOME (vecOfInts [14, 1, 0, 1])
      | (17, 4) => SOME (vecOfInts [3, 10, 7, 0, 1])
      | (19, 1) => SOME (vecOfInts [17, 1])
      | (19, 2) => SOME (vecOfInts [2, 18, 1])
      | (19, 3) => SOME (vecOfInts [17, 4, 0, 1])
      | (19, 4) => SOME (vecOfInts [2, 11, 2, 0, 1])
      | (23, 1) => SOME (vecOfInts [18, 1])
      | (23, 2) => SOME (vecOfInts [5, 21, 1])
      | (23, 3) => SOME (vecOfInts [18, 2, 0, 1])
      | (23, 4) => SOME (vecOfInts [5, 19, 3, 0, 1])
      | (29, 1) => SOME (vecOfInts [27, 1])
      | (29, 2) => SOME (vecOfInts [2, 24, 1])
      | (29, 3) => SOME (vecOfInts [27, 2, 0, 1])
      | (29, 4) => SOME (vecOfInts [2, 15, 2, 0, 1])
      | (31, 1) => SOME (vecOfInts [28, 1])
      | (31, 2) => SOME (vecOfInts [3, 29, 1])
      | (31, 3) => SOME (vecOfInts [28, 1, 0, 1])
      | (31, 4) => SOME (vecOfInts [3, 16, 3, 0, 1])
      | _ => NONE

  fun conwayPolyOpt (p : IntInf.int, n : int) : IntInf.int vector option =
    case lookupConwayTable (p, n) of
      SOME poly => SOME poly
    | NONE =>
        if n = 1 then
          let val g = smallestPrimRootModP p
          in SOME (Vector.fromList [IntInf.mod (IntInf.~ g, p), oneI]) end
        else if n = 2 then
          let
            val g = smallestPrimRootModP p
            fun search b =
              if IntInf.>= (b, p) then NONE
              else
                let
                  val a1 = IntInf.mod (IntInf.~ b, p)
                  val cand = Vector.fromList [g, a1, oneI]
                in
                  if isPrimitivePoly (p, cand) then SOME cand
                  else search (IntInf.+ (b, oneI))
                end
          in
            search zeroI
          end
        else NONE

  fun isKnownConway (p : IntInf.int, n : int, monic : IntInf.int vector) : bool =
    case conwayPolyOpt (p, n) of
      SOME cp => cp = monic
    | NONE => false

  (* ---- Field construction and inspection ---- *)

  fun init (p : IntInf.int, n : int) : field =
    if not (isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "FiniteField.init",
         "characteristic " ^ intInfToAscii p ^ " is not prime")
    else if n < 1 then
      MathError.raiseError
        (MathError.Domain, "FiniteField.init",
         "degree must be >= 1, got " ^ Int.toString n)
    else
      case conwayPolyOpt (p, n) of
        SOME cp => buildField (p, cp, true)
      | NONE => buildField (p, selectSparseIrred (p, n), false)

  fun initWithHook (hook : conway_hook) (p : IntInf.int, n : int) : field =
    if not (isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "FiniteField.initWithHook",
         "characteristic " ^ intInfToAscii p ^ " is not prime")
    else if n < 1 then
      MathError.raiseError
        (MathError.Domain, "FiniteField.initWithHook",
         "degree must be >= 1, got " ^ Int.toString n)
    else
      case hook (p, n) of
        NONE => init (p, n)
      | SOME rawPoly =>
          let
            val trimmed = trimP (p, rawPoly)
            val deg = Vector.length trimmed - 1
          in
            if deg <> n then
              MathError.raiseError
                (MathError.NotIrreducible, "FiniteField.initWithHook",
                 "hook polynomial degree does not match requested degree")
            else
              let
                val lc = Vector.sub (trimmed, deg)
                val monic = if lc = oneI then trimmed else scaleP (p, invModP (lc, p), trimmed)
              in
                if not (isIrredOverFp (p, monic)) then
                  MathError.raiseError
                    (MathError.NotIrreducible, "FiniteField.initWithHook",
                     "hook polynomial is reducible over F_p")
                else
                  buildField (p, monic, true)
              end
          end

  fun initSparse (p : IntInf.int, n : int) : field =
    if not (isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "FiniteField.initSparse",
         "characteristic " ^ intInfToAscii p ^ " is not prime")
    else if n < 1 then
      MathError.raiseError
        (MathError.Domain, "FiniteField.initSparse",
         "degree must be >= 1, got " ^ Int.toString n)
    else
      let
        val poly = selectSparseIrred (p, n)
      in
        buildField (p, poly, isKnownConway (p, n, poly))
      end

  fun fromPoly (p : IntInf.int, coeffs : IntInf.int vector) : field =
    if not (isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "FiniteField.fromPoly",
         "characteristic " ^ intInfToAscii p ^ " is not prime")
    else
      let
        val trimmed = trimP (p, coeffs)
        val deg = Vector.length trimmed - 1
      in
        if deg < 1 then
          MathError.raiseError
            (MathError.NotIrreducible, "FiniteField.fromPoly",
             "defining polynomial must have degree >= 1")
        else
          let
            val lc = Vector.sub (trimmed, deg)
            val monic = if lc = oneI then trimmed else scaleP (p, invModP (lc, p), trimmed)
          in
            if not (isIrredOverFp (p, monic)) then
              MathError.raiseError
                (MathError.NotIrreducible, "FiniteField.fromPoly",
                 "defining polynomial is reducible over F_p")
            else
              buildField (p, monic, isKnownConway (p, deg, monic))
          end
      end

  fun isConway (f : field) : bool = #conway f
  fun prime (f : field) : IntInf.int = #p f
  fun degree (f : field) : int = #n f
  fun order (f : field) : IntInf.int = #q f
  fun modulusPoly (f : field) : IntInf.int vector = #modPoly f

  fun fromCoeffs (f : field, cs : IntInf.int vector) : elt =
    let
      val trimmed = trimP (#p f, cs)
    in
      if Vector.length trimmed <= #n f then trimmed
      else remP (#p f, trimmed, #modPoly f)
    end

  fun toCoeffs (_ : field, x : elt) : IntInf.int vector = x

  fun gen (f : field) : elt =
    fromCoeffs (f, Vector.fromList [zeroI, oneI])

  fun nbIrred (p : IntInf.int, n : int) : IntInf.int =
    if not (isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "FiniteField.nbIrred",
         "characteristic " ^ intInfToAscii p ^ " is not prime")
    else if n < 1 then
      MathError.raiseError
        (MathError.Domain, "FiniteField.nbIrred",
         "degree must be >= 1, got " ^ Int.toString n)
    else
      let
        fun mobius (m : int) : IntInf.int =
          let
            fun go (x, d, sign) =
              if x = 1 then sign
              else if d > x div d then IntInf.~ sign
              else if x mod d = 0 then
                let
                  val x1 = x div d
                in
                  if x1 mod d = 0 then zeroI
                  else go (x1, d + (if d = 2 then 1 else 2), IntInf.~ sign)
                end
              else
                go (x, d + (if d = 2 then 1 else 2), sign)
          in
            go (m, 2, oneI)
          end
        val divs = divisorsSmall n
        val total =
          List.foldl
            (fn (d, acc) =>
              let val mu = mobius (n div d)
              in if mu = zeroI then acc else IntInf.+ (acc, IntInf.* (mu, powInt (p, d))) end)
            zeroI divs
      in
        IntInf.quot (total, IntInf.fromInt n)
      end

  (* ---- Element arithmetic ---- *)

  fun zero (_ : field) : elt = zeroV
  fun one (_ : field) : elt = oneV

  fun ofInt (f : field, k : IntInf.int) : elt =
    let
      val c = IntInf.mod (k, #p f)
    in
      if c = zeroI then zeroV else Vector.fromList [c]
    end

  fun isZero (x : elt) : bool = Vector.length x = 0

  fun add (f : field, a : elt, b : elt) : elt = addP (#p f, a, b)
  fun sub (f : field, a : elt, b : elt) : elt = subP (#p f, a, b)
  fun neg (f : field, a : elt) : elt = negP (#p f, a)

  fun mul (f : field, a : elt, b : elt) : elt =
    let
      val prod = mulP (#p f, a, b)
    in
      if Vector.length prod <= #n f then prod
      else remP (#p f, prod, #modPoly f)
    end

  fun inv (f : field, a : elt) : elt =
    if isZero a then
      MathError.raiseError (MathError.DivByZero, "FiniteField.inv", "division by zero")
    else
      let
        val (g, s, _) = gcdExtP (#p f, a, #modPoly f)
      in
        if Vector.length g <> 1 then
          MathError.raiseError (MathError.DivByZero, "FiniteField.inv", "element is not invertible")
        else
          s
      end

  fun divF (f : field, a : elt, b : elt) : elt =
    if isZero b then
      MathError.raiseError (MathError.DivByZero, "FiniteField.divF", "division by zero")
    else
      mul (f, a, inv (f, b))

  fun pow (f : field, a : elt, e : IntInf.int) : elt =
    if isZero a then
      if IntInf.< (e, zeroI) then
        MathError.raiseError (MathError.DivByZero, "FiniteField.pow", "zero with negative exponent")
      else if e = zeroI then oneV
      else zeroV
    else if e = zeroI orelse a = oneV then oneV
    else
      let
        val q = #q f
        val qm1 = IntInf.- (q, oneI)
        fun binPow (base, exp) =
          if exp = zeroI then oneV
          else
            let
              fun go (b, k, acc) =
                let
                  val acc' = if IntInf.andb (k, oneI) <> zeroI then mul (f, acc, b) else acc
                  val k' = IntInf.~>> (k, 0w1)
                in
                  if k' = zeroI then acc'
                  else go (mul (f, b, b), k', acc')
                end
            in
              go (base, exp, oneV)
            end
      in
        if IntInf.< (e, zeroI) then
          let
            val absE = IntInf.~ e
          in
            if IntInf.> (absE, q) then binPow (a, IntInf.mod (e, qm1))
            else binPow (inv (f, a), absE)
          end
        else if IntInf.> (e, q) then
          binPow (a, IntInf.mod (e, qm1))
        else
          binPow (a, e)
      end

  (* ---- Frobenius, trace, norm, minimal and characteristic polynomials ---- *)

  fun frob1 (f : field, x : elt) : elt =
    let
      val p = #p f
      val n = #n f
      val len = Vector.length x
    in
      if len > n then
        MathError.raiseError
          (MathError.RingMismatch, "FiniteField.frobenius",
           "element degree exceeds field degree")
      else if len <= 1 then x
      else
        let
          val acc = Array.array (n, zeroI)
          val fCols = #frobCols f
          fun addTerm j =
            if j >= len then ()
            else
              let
                val xj = Vector.sub (x, j)
                val col = Vector.sub (fCols, j)
                val clen = Vector.length col
                fun inner i =
                  if i >= clen then ()
                  else
                    (Array.update (acc, i, IntInf.+ (Array.sub (acc, i), IntInf.* (xj, Vector.sub (col, i))));
                     inner (i + 1))
              in
                if xj <> zeroI then inner 0 else ();
                addTerm (j + 1)
              end
          val () = addTerm 0
          fun modAll i =
            if i >= n then ()
            else (Array.update (acc, i, IntInf.mod (Array.sub (acc, i), p)); modAll (i + 1))
          val () = modAll 0
        in
          trimNorm (Array.vector acc)
        end
    end

  fun frobenius (f : field, x : elt, k : int) : elt =
    let
      val n = #n f
      val () =
        if Vector.length x > n then
          MathError.raiseError
            (MathError.RingMismatch, "FiniteField.frobenius",
             "element degree exceeds field degree")
        else ()
      val kMod = k mod n
    in
      if kMod = 0 orelse Vector.length x <= 1 then x
      else if kMod = 1 then frob1 (f, x)
      else if kMod <= 4 then
        let
          fun rep (0, cur) = cur
            | rep (m, cur) = rep (m - 1, frob1 (f, cur))
        in
          rep (kMod, x)
        end
      else
        let
          val p = #p f
          val modPoly = #modPoly f
          val frobGen1 = Vector.sub (#frobCols f, 1)
          val frobGenK = polyFrobPowP (p, frobGen1, kMod, modPoly)
        in
          polyComposeModP (p, x, frobGenK, modPoly)
        end
    end

  fun trace (f : field, x : elt) : IntInf.int =
    let
      val n = #n f
      fun go (k, cur, acc) =
        if k >= n then
          if Vector.length acc = 0 then zeroI else Vector.sub (acc, 0)
        else
          go (k + 1, frob1 (f, cur), add (f, acc, cur))
    in
      go (0, x, zeroV)
    end

  fun norm (f : field, x : elt) : IntInf.int =
    if isZero x then zeroI
    else
      let
        val n = #n f
        fun go (k, cur, acc) =
          if k >= n then
            if Vector.length acc = 0 then zeroI else Vector.sub (acc, 0)
          else
            go (k + 1, frob1 (f, cur), mul (f, acc, cur))
      in
        go (0, x, oneV)
      end

  fun minPoly (f : field, x : elt) : IntInf.int vector =
    let
      (* Orbit {x, x^p, ..., x^{p^{d-1}}} *)
      fun collectOrbit (cur, acc) =
        let
          val nxt = frob1 (f, cur)
          val acc' = cur :: acc
        in
          if nxt = x then List.rev acc'
          else collectOrbit (nxt, acc')
        end
      val roots = collectOrbit (x, [])
      (* Multiply prod (Y - r) in F_q[Y] *)
      fun mulLinear (r : elt, poly : elt list) : elt list =
        let
          val negR = neg (f, r)
          fun go (prev, []) = [prev]
            | go (prev, c :: cs) = add (f, prev, mul (f, negR, c)) :: go (c, cs)
        in
          go (zeroV, poly)
        end
      val polyElt = List.foldl mulLinear [oneV] roots
    in
      Vector.fromList (List.map (fn c => if Vector.length c = 0 then zeroI else Vector.sub (c, 0)) polyElt)
    end

  fun charPoly (f : field, x : elt) : IntInf.int vector =
    let
      val p = #p f
      val mp = minPoly (f, x)
      val d = Vector.length mp - 1
      val e = (#n f) div d
      fun powPoly (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then mulP (p, acc, base) else acc
            val base' = if k > 1 then mulP (p, base, base) else base
          in
            powPoly (base', k div 2, acc')
          end
    in
      powPoly (mp, e, oneV)
    end

  (* ---- Multiplicative group, discrete log, and square root ---- *)

  fun compareElt (a : elt, b : elt) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        LESS => LESS
      | GREATER => GREATER
      | EQUAL =>
          let
            fun go i =
              if i < 0 then EQUAL
              else
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i - 1)
                | ord => ord
          in
            go (na - 1)
          end
    end

  fun primRoot (f : field) : {gen : elt, groupOrderFactors : (IntInf.int * int) list} =
    let
      val p = #p f
      val n = #n f
      val qm1 = IntInf.- (#q f, oneI)
      val factors = factorPnm1 (p, n)
      val exps = List.map (fn (qi, _) => IntInf.quot (qm1, qi)) factors
      fun isPrim g =
        not (isZero g) andalso List.all (fn e => pow (f, g, e) <> oneV) exps
      val genF = gen f
    in
      if #conway f andalso isPrim genF then
        {gen = genF, groupOrderFactors = factors}
      else
        let
          fun decodeIndex (idx : IntInf.int) : elt =
            let
              fun collect (x, acc) =
                if x = zeroI then List.rev acc
                else
                  let val (q, r) = IntInf.quotRem (x, p)
                  in collect (q, r :: acc) end
            in
              fromCoeffs (f, Vector.fromList (collect (idx, [])))
            end
          fun searchPrime (k : IntInf.int) : elt =
            let val g = ofInt (f, k)
            in if isPrim g then g else searchPrime (IntInf.+ (k, oneI)) end
          fun searchExt (idx : IntInf.int) : elt =
            let
              val g = decodeIndex idx
            in
              if Vector.length g > 1 andalso isPrim g then g
              else searchExt (IntInf.+ (idx, oneI))
            end
          val g =
            if n = 1 then
              if p = twoI then oneV else searchPrime twoI
            else
              searchExt p
        in
          {gen = g, groupOrderFactors = factors}
        end
    end

  fun elemOrderWithFactors (f : field, x : elt, orderOpt : (IntInf.int * int) list option)
      : IntInf.int * (IntInf.int * int) list =
    if isZero x then
      MathError.raiseError (MathError.Domain, "FiniteField.elemOrder", "zero has no multiplicative order")
    else
      let
        val factors =
          case orderOpt of
            SOME fs =>
              let
                fun expand [] = []
                  | expand ((qi, ei) :: rest) =
                      if IntInf.< (qi, twoI) orelse ei < 0 then
                        MathError.raiseError (MathError.Domain, "FiniteField.elemOrder", "invalid order factorization")
                      else if ei = 0 then expand rest
                      else if isPrime qi then (qi, ei) :: expand rest
                      else
                        let val sub = List.map (fn (r, re) => (r, re * ei)) (factorInt qi)
                        in sub @ expand rest end
                val merged =
                  List.foldl (fn (pe, acc) => mergeFactors (acc, [pe])) [] (expand fs)
                val ord0 = List.foldl (fn ((qi, ei), acc) => IntInf.* (acc, powInt (qi, ei))) oneI merged
              in
                if pow (f, x, ord0) <> oneV then
                  MathError.raiseError (MathError.Domain, "FiniteField.elemOrder", "supplied order does not annihilate element")
                else merged
              end
          | NONE => factorPnm1 (#p f, #n f)
        val ordInit = List.foldl (fn ((qi, ei), acc) => IntInf.* (acc, powInt (qi, ei))) oneI factors
        fun reducePrime ((qi, ei), (curOrd, facAcc)) =
          let
            val stripped = IntInf.quot (curOrd, powInt (qi, ei))
            fun step (curElem, ordAcc, k) =
              if curElem = oneV then (ordAcc, if k > 0 then (qi, k) :: facAcc else facAcc)
              else step (pow (f, curElem, qi), IntInf.* (ordAcc, qi), k + 1)
          in
            step (pow (f, x, stripped), stripped, 0)
          end
        val (ord, revFacs) = List.foldl reducePrime (ordInit, []) factors
      in
        (ord, List.rev revFacs)
      end

  fun elemOrder (f : field, x : elt, orderOpt : (IntInf.int * int) list option) : IntInf.int =
    #1 (elemOrderWithFactors (f, x, orderOpt))

  fun dlog (f : field, x : elt, base : elt, baseOrderOpt : (IntInf.int * int) list option)
      : IntInf.int option =
    if isZero x then
      if isZero base then SOME oneI else NONE
    else if isZero base then
      if x = oneV then SOME zeroI else NONE
    else
      let
        val (ord, ordFactors) = elemOrderWithFactors (f, base, baseOrderOpt)
      in
        if pow (f, x, ord) <> oneV then NONE
        else if ord = oneI then SOME zeroI
        else
          let
            val bsgsLimit = powInt (IntInf.fromInt 10, 9) (* qi <= 10^9 -> m <= 31623 *)

            fun solvePrimeOrderBSGS (gi : elt, hk : elt, qi : IntInf.int) : IntInf.int =
              let
                fun isqrt ceilBase =
                  let
                    val bits = bitLen ceilBase
                    val init = IntInf.<< (oneI, Word.fromInt ((bits + 1) div 2))
                    fun newton z =
                      let val z' = IntInf.quot (IntInf.+ (z, IntInf.quot (ceilBase, z)), twoI)
                      in if IntInf.>= (z', z) then z else newton z' end
                    val s = newton init
                  in
                    if IntInf.< (IntInf.* (s, s), ceilBase) then IntInf.toInt (IntInf.+ (s, oneI))
                    else IntInf.toInt s
                  end
                val m = isqrt qi
                val arr = Array.array (m, (oneV, 0))
                fun buildBaby (j, cur) =
                  if j >= m then ()
                  else
                    (Array.update (arr, j, (cur, j));
                     buildBaby (j + 1, mul (f, cur, gi)))
                val () = buildBaby (0, oneV)
                (* Insertion / merge sort of array by compareElt *)
                fun sortArr () =
                  let
                    val tmp = Array.array (m, (oneV, 0))
                    fun merge (lo, mid, hi) =
                      let
                        fun copy i =
                          if i >= hi then ()
                          else (Array.update (tmp, i, Array.sub (arr, i)); copy (i + 1))
                        val () = copy lo
                        fun mergeLoop (i, j, k) =
                          if i < mid andalso j < hi then
                            let
                              val a = Array.sub (tmp, i)
                              val b = Array.sub (tmp, j)
                            in
                              if compareElt (#1 a, #1 b) <> GREATER then
                                (Array.update (arr, k, a); mergeLoop (i + 1, j, k + 1))
                              else
                                (Array.update (arr, k, b); mergeLoop (i, j + 1, k + 1))
                            end
                          else if i < mid then
                            (Array.update (arr, k, Array.sub (tmp, i)); mergeLoop (i + 1, j, k + 1))
                          else if j < hi then
                            (Array.update (arr, k, Array.sub (tmp, j)); mergeLoop (i, j + 1, k + 1))
                          else ()
                      in
                        mergeLoop (lo, mid, lo)
                      end
                    fun msort (lo, hi) =
                      if hi - lo <= 1 then ()
                      else
                        let val mid = lo + (hi - lo) div 2
                        in msort (lo, mid); msort (mid, hi); merge (lo, mid, hi) end
                  in
                    msort (0, m)
                  end
                val () = sortArr ()
                fun bsearch (target : elt, lo : int, hi : int) : int option =
                  if lo > hi then NONE
                  else
                    let
                      val mid = lo + (hi - lo) div 2
                      val (v, j) = Array.sub (arr, mid)
                    in
                      case compareElt (target, v) of
                        EQUAL => SOME j
                      | LESS => bsearch (target, lo, mid - 1)
                      | GREATER => bsearch (target, mid + 1, hi)
                    end
                val giantFactor = inv (f, pow (f, gi, IntInf.fromInt m))
                fun giantStep (i : int, cur : elt) : IntInf.int =
                  if i > m then
                    MathError.raiseError (MathError.Domain, "FiniteField.dlog", "discrete logarithm not found in subgroup")
                  else
                    case bsearch (cur, 0, m - 1) of
                      SOME j => IntInf.+ (IntInf.* (IntInf.fromInt i, IntInf.fromInt m), IntInf.fromInt j)
                    | NONE => giantStep (i + 1, mul (f, cur, giantFactor))
              in
                giantStep (0, hk)
              end

            fun solvePrimeOrderRho (gi : elt, hk : elt, qi : IntInf.int) : IntInf.int =
              let
                fun hashMod3 (v : elt) : int =
                  let
                    val len = Vector.length v
                    fun go (i, acc) =
                      if i >= len then acc mod 3
                      else go (i + 1, (acc * 131 + IntInf.toInt (IntInf.mod (Vector.sub (v, i), IntInf.fromInt 1009))) mod 1000003)
                  in
                    go (0, len)
                  end
                fun step (z, a, b) =
                  case hashMod3 z of
                    0 => (mul (f, z, hk), a, IntInf.mod (IntInf.+ (b, oneI), qi))
                  | 1 => (mul (f, z, z), IntInf.mod (IntInf.* (twoI, a), qi), IntInf.mod (IntInf.* (twoI, b), qi))
                  | _ => (mul (f, z, gi), IntInf.mod (IntInf.+ (a, oneI), qi), b)
                fun trySeed seed =
                  let
                    val a0 = IntInf.mod (IntInf.fromInt seed, qi)
                    val b0 = IntInf.mod (IntInf.fromInt (seed * 7 + 1), qi)
                    val z0 = mul (f, pow (f, gi, a0), pow (f, hk, b0))
                    fun floyd (s1, s2) =
                      let
                        val s1' = step s1
                        val s2' = step (step s2)
                      in
                        if #1 s1' = #1 s2' then
                          let
                            val db = IntInf.mod (IntInf.- (#3 s1', #3 s2'), qi)
                          in
                            if db = zeroI then trySeed (seed + 1)
                            else
                              let
                                val da = IntInf.mod (IntInf.- (#2 s2', #2 s1'), qi)
                                val invDb = invModP (db, qi)
                              in
                                IntInf.mod (IntInf.* (da, invDb), qi)
                              end
                          end
                        else
                          floyd (s1', s2')
                      end
                  in
                    floyd ((z0, a0, b0), (z0, a0, b0))
                  end
              in
                trySeed 1
              end

            fun solvePrimeOrder (gi : elt, hk : elt, qi : IntInf.int) : IntInf.int =
              if hk = oneV then zeroI
              else if IntInf.<= (qi, bsgsLimit) then solvePrimeOrderBSGS (gi, hk, qi)
              else solvePrimeOrderRho (gi, hk, qi)

            val invBase = inv (f, base)
            fun solvePrimePower (qi : IntInf.int, ei : int) : Zn.ring * Zn.elem =
              let
                val gi = pow (f, base, IntInf.quot (ord, qi))
                fun loop (k, qPow, curX, eAcc) =
                  if k >= ei then
                    let val r = Zn.make qPow
                    in (r, Zn.ofInt (r, eAcc)) end
                  else
                    let
                      val qPowNext = IntInf.* (qPow, qi)
                      val hk = pow (f, curX, IntInf.quot (ord, qPowNext))
                      val dk = solvePrimeOrder (gi, hk, qi)
                      val term = IntInf.* (dk, qPow)
                      val curX' =
                        if dk = zeroI then curX
                        else mul (f, curX, pow (f, invBase, term))
                    in
                      loop (k + 1, qPowNext, curX', IntInf.+ (eAcc, term))
                    end
              in
                loop (0, oneI, x, zeroI)
              end

            val congs = List.map solvePrimePower ordFactors
          in
            case Zn.chineseList congs of
              NONE => NONE
            | SOME (_, eElem) =>
                let val e = Zn.lift eElem
                in if pow (f, base, e) = x then SOME e else NONE end
          end
      end

  fun sqrtOpt (f : field, x : elt) : elt option =
    if isZero x then SOME zeroV
    else
      let
        val p = #p f
        val q = #q f
      in
        if p = twoI then
          SOME (frobenius (f, x, #n f - 1))
        else
          let
            val qm1 = IntInf.- (q, oneI)
            val halfQm1 = IntInf.~>> (qm1, 0w1)
          in
            if pow (f, x, halfQm1) <> oneV then NONE
            else
              let
                fun splitTwos (v, s) =
                  if IntInf.andb (v, oneI) = zeroI then splitTwos (IntInf.~>> (v, 0w1), s + 1)
                  else (v, s)
                val (qOdd, s) = splitTwos (qm1, 0)
              in
                if s = 1 then
                  SOME (pow (f, x, IntInf.quot (IntInf.+ (q, oneI), fourI)))
                else
                  let
                    fun decodeIndex (idx : IntInf.int) : elt =
                      let
                        fun collect (v, acc) =
                          if v = zeroI then List.rev acc
                          else
                            let val (qv, rv) = IntInf.quotRem (v, p)
                            in collect (qv, rv :: acc) end
                      in
                        fromCoeffs (f, Vector.fromList (collect (idx, [])))
                      end
                    fun findNonRes idx =
                      let val cand = decodeIndex idx
                      in
                        if not (isZero cand) andalso pow (f, cand, halfQm1) <> oneV then cand
                        else findNonRes (IntInf.+ (idx, oneI))
                      end
                    (* For even degree n, every element of F_p is a square in F_{p^n}; start at t (idx = p). *)
                    val startIdx = if (#n f) mod 2 = 0 then p else twoI
                    val z = findNonRes startIdx
                    val c0 = pow (f, z, qOdd)
                    val r0 = pow (f, x, IntInf.quot (IntInf.+ (qOdd, oneI), twoI))
                    val t0 = pow (f, x, qOdd)
                    fun tsLoop (m, c, t, r) =
                      if t = oneV then SOME r
                      else
                        let
                          fun findI (i, tt) =
                            if tt = oneV then i
                            else findI (i + 1, mul (f, tt, tt))
                          val i = findI (1, mul (f, t, t))
                          fun sqTimes (k, v) = if k <= 0 then v else sqTimes (k - 1, mul (f, v, v))
                          val b = sqTimes (m - i - 1, c)
                          val b2 = mul (f, b, b)
                        in
                          tsLoop (i, b2, mul (f, t, b2), mul (f, r, b))
                        end
                  in
                    tsLoop (s, c0, t0, r0)
                  end
              end
          end
      end

  fun toString (f : field, varName : string, x : elt) : string =
    if isZero x then "0"
    else
      let
        val vName = if String.size varName = 0 then "x" else varName
        val len = Vector.length x
        fun fmtTerm (i, c) =
          let val cs = intInfToAscii c
          in
            if i = 0 then cs
            else if i = 1 then
              if c = oneI then vName else cs ^ "*" ^ vName
            else
              let val xp = vName ^ "^" ^ Int.toString i
              in if c = oneI then xp else cs ^ "*" ^ xp end
          end
        fun collect (i, acc) =
          if i >= len then acc
          else
            let val ci = Vector.sub (x, i)
            in
              if ci = zeroI then collect (i + 1, acc)
              else collect (i + 1, fmtTerm (i, ci) :: acc)
            end
      in
        String.concatWith " + " (collect (0, []))
      end

  (* ---- Field morphisms, canonical commuting embeddings, and extensions ---- *)

  datatype mor_core =
      Fwd of {
        src : field,
        dst : field,
        genImg : elt,
        fwdCols : elt vector
      }
    | Inv of {
        src : field, (* domain of inverse = dst of fwd *)
        dst : field, (* codomain of inverse = src of fwd *)
        fwd : mor_core,
        (* Precomputed n x n transformation matrix over F_p reducing fwdCols to [I_m ; 0] *)
        invTrans : IntInf.int array array
      }
    | Comp of morphism * morphism
  and morphism = Mor of mor_core

  fun domField (Mor m) : field =
    case m of
      Fwd r => #src r
    | Inv r => #src r
    | Comp (_, m2) => domField m2

  fun codField (Mor m) : field =
    case m of
      Fwd r => #dst r
    | Inv r => #dst r
    | Comp (m1, _) => codField m1

  fun sameField (a : field, b : field) : bool =
    #p a = #p b andalso #n a = #n b andalso #modPoly a = #modPoly b

  fun buildFwd (src : field, dst : field, genImg : elt) : morphism =
    let
      val m = #n src
      val cols = Array.array (m, zeroV)
      val () = Array.update (cols, 0, oneV)
      fun fill j =
        if j >= m then ()
        else
          (Array.update (cols, j, mul (dst, Array.sub (cols, j - 1), genImg));
           fill (j + 1))
      val () = fill 1
    in
      Mor (Fwd {src = src, dst = dst, genImg = genImg, fwdCols = Array.vector cols})
    end

  fun idMor (f : field) : morphism = buildFwd (f, f, gen f)

  fun applyFwd (src : field, dst : field, fwdCols : elt vector, x : elt) : elt =
    let
      val p = #p dst
      val m = #n src
      val n = #n dst
      val len = Vector.length x
    in
      if len > m then
        MathError.raiseError
          (MathError.RingMismatch, "FiniteField.applyMap",
           "element degree exceeds source field degree")
      else if len = 0 then zeroV
      else
        let
          val acc = Array.array (n, zeroI)
          fun addTerm j =
            if j >= len then ()
            else
              let
                val xj = Vector.sub (x, j)
                val col = Vector.sub (fwdCols, j)
                val clen = Vector.length col
                fun inner i =
                  if i >= clen then ()
                  else
                    (Array.update (acc, i, IntInf.+ (Array.sub (acc, i), IntInf.* (xj, Vector.sub (col, i))));
                     inner (i + 1))
              in
                if xj <> zeroI then inner 0 else ();
                addTerm (j + 1)
              end
          val () = addTerm 0
          fun modAll i =
            if i >= n then ()
            else (Array.update (acc, i, IntInf.mod (Array.sub (acc, i), p)); modAll (i + 1))
          val () = modAll 0
        in
          trimNorm (Array.vector acc)
        end
    end

  fun computeInvMatrix (p : IntInf.int, n : int, m : int, cols : elt vector) : IntInf.int array array =
    let
      val mat = Array.tabulate (n, fn i =>
        Array.tabulate (m, fn j =>
          let val col = Vector.sub (cols, j)
          in if i < Vector.length col then Vector.sub (col, i) else zeroI end))
      val trans = Array.tabulate (n, fn i =>
        Array.tabulate (n, fn k => if i = k then oneI else zeroI))

      fun swapRows (r1, r2) =
        if r1 = r2 then ()
        else
          let
            val m1 = Array.sub (mat, r1)
            val m2 = Array.sub (mat, r2)
            val t1 = Array.sub (trans, r1)
            val t2 = Array.sub (trans, r2)
          in
            Array.update (mat, r1, m2);
            Array.update (mat, r2, m1);
            Array.update (trans, r1, t2);
            Array.update (trans, r2, t1)
          end

      fun scaleRow (r, s) =
        let
          val mr = Array.sub (mat, r)
          val tr = Array.sub (trans, r)
          fun goM j = if j >= m then () else (Array.update (mr, j, IntInf.mod (IntInf.* (Array.sub (mr, j), s), p)); goM (j + 1))
          fun goT j = if j >= n then () else (Array.update (tr, j, IntInf.mod (IntInf.* (Array.sub (tr, j), s), p)); goT (j + 1))
        in
          goM 0; goT 0
        end

      fun subMulRow (dstR, srcR, f) =
        let
          val md = Array.sub (mat, dstR)
          val ms = Array.sub (mat, srcR)
          val td = Array.sub (trans, dstR)
          val ts = Array.sub (trans, srcR)
          fun goM j =
            if j >= m then ()
            else (Array.update (md, j, IntInf.mod (IntInf.- (Array.sub (md, j), IntInf.* (f, Array.sub (ms, j))), p));
                  goM (j + 1))
          fun goT j =
            if j >= n then ()
            else (Array.update (td, j, IntInf.mod (IntInf.- (Array.sub (td, j), IntInf.* (f, Array.sub (ts, j))), p));
                  goT (j + 1))
        in
          if f <> zeroI then (goM 0; goT 0) else ()
        end

      fun elimCol col =
        if col >= m then ()
        else
          let
            fun findPiv r =
              if r >= n then ~1
              else if Array.sub (Array.sub (mat, r), col) <> zeroI then r
              else findPiv (r + 1)
            val piv = findPiv col
          in
            if piv < 0 then
              MathError.raiseError (MathError.Singular, "FiniteField.invMap", "singular embedding matrix")
            else
              let
                val () = swapRows (col, piv)
                val pv = Array.sub (Array.sub (mat, col), col)
                val () = if pv <> oneI then scaleRow (col, invModP (pv, p)) else ()
                fun elimOther r =
                  if r >= n then ()
                  else
                    (if r <> col then
                       subMulRow (r, col, Array.sub (Array.sub (mat, r), col))
                     else ();
                     elimOther (r + 1))
              in
                elimOther 0;
                elimCol (col + 1)
              end
          end
      val () = elimCol 0
    in
      trans
    end

  fun applyInv (src : field, dst : field, invTrans : IntInf.int array array, y : elt) : elt =
    let
      val p = #p src
      val n = #n src
      val m = #n dst
    in
      if Vector.length y > n then
        MathError.raiseError
          (MathError.RingMismatch, "FiniteField.applyMap",
           "element degree exceeds source field degree")
      else
        let
          fun dotRow r =
            let
              val tr = Array.sub (invTrans, r)
              val len = Vector.length y
              fun go (k, acc) =
                if k >= len then IntInf.mod (acc, p)
                else go (k + 1, IntInf.+ (acc, IntInf.* (Array.sub (tr, k), Vector.sub (y, k))))
            in
              go (0, zeroI)
            end
          fun checkTail r =
            if r >= n then true
            else dotRow r = zeroI andalso checkTail (r + 1)
        in
          if not (checkTail m) then
            MathError.raiseError
              (MathError.Domain, "FiniteField.applyMap",
               "element does not lie in image of embedding")
          else
            trimNorm (Vector.tabulate (m, dotRow))
        end
    end

  fun applyMap (Mor core : morphism, x : elt) : elt =
    case core of
      Fwd {src, dst, fwdCols, ...} => applyFwd (src, dst, fwdCols, x)
    | Inv {src, dst, invTrans, ...} => applyInv (src, dst, invTrans, x)
    | Comp (m1, m2) => applyMap (m1, applyMap (m2, x))

  fun invMap (Mor core : morphism) : morphism =
    case core of
      Fwd r =>
        let
          val trans = computeInvMatrix (#p (#dst r), #n (#dst r), #n (#src r), #fwdCols r)
        in
          Mor (Inv {src = #dst r, dst = #src r, fwd = core, invTrans = trans})
        end
    | Inv r => Mor (#fwd r)
    | Comp (m1, m2) => Mor (Comp (invMap m2, invMap m1))

  fun compoMap (m1 : morphism, m2 : morphism) : morphism =
    let
      val c2 = codField m2
      val d1 = domField m1
    in
      if not (sameField (c2, d1)) then
        MathError.raiseError
          (MathError.RingMismatch, "FiniteField.compoMap",
           "codomain of second morphism differs from domain of first")
      else
        case (m1, m2) of
          (Mor (Fwd r1), Mor (Fwd r2)) =>
            buildFwd (#src r2, #dst r1, applyFwd (#src r1, #dst r1, #fwdCols r1, #genImg r2))
        | (Mor (Inv _), Mor (Inv _)) =>
            invMap (compoMap (invMap m2, invMap m1))
        | _ => Mor (Comp (m1, m2))
    end

  (* ---- Polynomials over F_q for Cantor-Zassenhaus root finding ---- *)

  fun trimQ (p : elt vector) : elt vector =
    let
      fun findTop i =
        if i < 0 then ~1
        else if not (isZero (Vector.sub (p, i))) then i
        else findTop (i - 1)
      val top = findTop (Vector.length p - 1)
    in
      if top < 0 then Vector.fromList []
      else if top = Vector.length p - 1 then p
      else Vector.tabulate (top + 1, fn i => Vector.sub (p, i))
    end

  fun coeffQ (v : elt vector, i : int) : elt =
    if i < Vector.length v then Vector.sub (v, i) else zeroV

  fun addQ (f : field, a : elt vector, b : elt vector) : elt vector =
    let val len = Int.max (Vector.length a, Vector.length b)
    in trimQ (Vector.tabulate (len, fn i => add (f, coeffQ (a, i), coeffQ (b, i)))) end

  fun subQ (f : field, a : elt vector, b : elt vector) : elt vector =
    let val len = Int.max (Vector.length a, Vector.length b)
    in trimQ (Vector.tabulate (len, fn i => sub (f, coeffQ (a, i), coeffQ (b, i)))) end

  fun scaleQ (f : field, c : elt, a : elt vector) : elt vector =
    if isZero c then Vector.fromList []
    else trimQ (Vector.map (fn ci => mul (f, c, ci)) a)

  fun mulQ (f : field, a : elt vector, b : elt vector) : elt vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (na + nb - 1, zeroV)
          fun outer i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= nb then ()
                  else
                    let val idx = i + j
                    in Array.update (arr, idx, add (f, Array.sub (arr, idx), mul (f, ai, Vector.sub (b, j))));
                       inner (j + 1) end
              in
                if not (isZero ai) then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
        in
          trimQ (Array.vector arr)
        end
    end

  fun divRemQ (f : field, a : elt vector, b : elt vector) : elt vector * elt vector =
    let
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "FiniteField", "polynomial division by zero over F_q")
      else if da < db then (Vector.fromList [], a)
      else
        let
          val invLc = inv (f, Vector.sub (b, db))
          val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
          val qArr = Array.array (da - db + 1, zeroV)
          fun step k =
            if k < db then ()
            else
              let val ck = Array.sub (rem, k)
              in
                if isZero ck then step (k - 1)
                else
                  let
                    val qCoeff = mul (f, ck, invLc)
                    val shift = k - db
                    val () = Array.update (qArr, shift, qCoeff)
                    fun subLoop j =
                      if j >= db then ()
                      else
                        let val idx = shift + j
                        in Array.update (rem, idx, sub (f, Array.sub (rem, idx), mul (f, qCoeff, Vector.sub (b, j))));
                           subLoop (j + 1) end
                  in
                    subLoop 0;
                    step (k - 1)
                  end
              end
          val () = step da
          val remVec = Vector.tabulate (db, fn i => Array.sub (rem, i))
        in
          (trimQ (Array.vector qArr), trimQ remVec)
        end
    end

  fun remQ (f : field, a : elt vector, b : elt vector) : elt vector =
    #2 (divRemQ (f, a, b))

  fun gcdQ (f : field, a0 : elt vector, b0 : elt vector) : elt vector =
    let
      fun go (a, b) = if Vector.length b = 0 then a else go (b, remQ (f, a, b))
      val g = go (a0, b0)
    in
      if Vector.length g = 0 then g
      else
        let val lc = Vector.sub (g, Vector.length g - 1)
        in if lc = oneV then g else scaleQ (f, inv (f, lc), g) end
    end

  fun powModQ (f : field, base : elt vector, exp : IntInf.int, modPoly : elt vector) : elt vector =
    let
      val oneQ = Vector.fromList [oneV]
    in
      if exp = zeroI then remQ (f, oneQ, modPoly)
      else
        let
          fun go (b, e, acc) =
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then remQ (f, mulQ (f, acc, b), modPoly) else acc
              val e' = IntInf.~>> (e, 0w1)
            in
              if e' = zeroI then acc'
              else go (remQ (f, mulQ (f, b, b), modPoly), e', acc')
            end
        in
          go (remQ (f, base, modPoly), exp, remQ (f, oneQ, modPoly))
        end
    end

  fun composeModQ (f : field, poly : elt vector, g : elt vector, modPoly : elt vector) : elt vector =
    let
      val len = Vector.length poly
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.sub (poly, i)
            val shifted = remQ (f, mulQ (f, acc, g), modPoly)
            val acc' = if isZero ci then shifted else addQ (f, shifted, Vector.fromList [ci])
          in
            horner (i - 1, acc')
          end
    in
      if len = 0 then Vector.fromList [] else horner (len - 1, Vector.fromList [])
    end

  fun findSmallestRoot (fPolyFp : IntInf.int vector, dst : field) : elt =
    let
      val p = #p dst
      val n = #n dst
      val fPolyQ = trimQ (Vector.map (fn c => ofInt (dst, c)) fPolyFp)

      fun splitOneRoot (poly : elt vector) : elt =
        let
          val d = Vector.length poly - 1
        in
          if d = 1 then
            neg (dst, Vector.sub (poly, 0))
          else if d = 2 andalso p <> twoI then
            let
              val c0 = Vector.sub (poly, 0)
              val c1 = Vector.sub (poly, 1)
              val disc = sub (dst, mul (dst, c1, c1), mul (dst, ofInt (dst, fourI), c0))
              val s =
                case sqrtOpt (dst, disc) of
                  SOME v => v
                | NONE =>
                    MathError.raiseError
                      (MathError.Domain, "FiniteField.findSmallestRoot",
                       "quadratic discriminant is not a square in destination field")
              val twoInv = inv (dst, ofInt (dst, twoI))
            in
              mul (dst, sub (dst, s, c1), twoInv)
            end
          else if p = twoI then
            let
              val tGen = gen dst
              fun tryBasis (k : int, uk : elt) : elt =
                if k >= n then
                  MathError.raiseError (MathError.Domain, "FiniteField.findSmallestRoot", "failed to split in char 2")
                else
                  let
                    (* Trace polynomial: sum_{j=0}^{n-1} (uk * X)^{2^j} mod poly *)
                    val ux = Vector.fromList [zeroV, uk]
                    fun traceLoop (j, cur, acc) =
                      if j >= n then acc
                      else
                        let val cur2 = remQ (dst, mulQ (dst, cur, cur), poly)
                        in traceLoop (j + 1, cur2, addQ (dst, acc, cur)) end
                    val tr = traceLoop (0, remQ (dst, ux, poly), Vector.fromList [])
                    val g = gcdQ (dst, poly, tr)
                    val dg = Vector.length g - 1
                  in
                    if dg > 0 andalso dg < d then
                      if dg <= d - dg then splitOneRoot g
                      else splitOneRoot (#1 (divRemQ (dst, poly, g)))
                    else
                      tryBasis (k + 1, mul (dst, uk, tGen))
                  end
            in
              tryBasis (0, oneV)
            end
          else
            let
              val halfQm1 = IntInf.~>> (IntInf.- (#q dst, oneI), 0w1)
              val oneQ = Vector.fromList [oneV]
              fun makeShift (seed : int) : elt =
                if seed = 0 then zeroV
                else if seed = 1 then oneV
                else
                  let
                    val lcgA = Option.valOf (IntInf.fromString "6364136223846793005")
                    val lcgC = Option.valOf (IntInf.fromString "1442695040888963407")
                    fun genCoeffs (i, state) =
                      if i >= n then []
                      else
                        let
                          val state' = IntInf.mod (IntInf.+ (IntInf.* (state, lcgA), lcgC), pow2_64)
                        in
                          IntInf.mod (state', p) :: genCoeffs (i + 1, state')
                        end
                  in
                    fromCoeffs (dst, Vector.fromList (genCoeffs (0, IntInf.* (IntInf.fromInt seed, IntInf.fromInt 26544357))))
                  end
              fun trySeed seed =
                let
                  val a = makeShift seed
                  val xa = Vector.fromList [a, oneV]
                  val h = subQ (dst, powModQ (dst, xa, halfQm1, poly), oneQ)
                  val g = gcdQ (dst, poly, h)
                  val dg = Vector.length g - 1
                in
                  if dg > 0 andalso dg < d then
                    if dg <= d - dg then splitOneRoot g
                    else splitOneRoot (#1 (divRemQ (dst, poly, g)))
                  else
                    trySeed (seed + 1)
                end
            in
              trySeed 0
            end
        end

      val r0 = splitOneRoot fPolyQ
      val degF = Vector.length fPolyFp - 1
      fun bestOrbit (k, cur, best) =
        if k >= degF then best
        else
          let
            val best' = if compareElt (cur, best) = LESS then cur else best
          in
            bestOrbit (k + 1, frob1 (dst, cur), best')
          end
    in
      bestOrbit (1, frob1 (dst, r0), r0)
    end

  (* ---- Linear solver over F_p for tensor-basis expansion ---- *)

  fun solveLinearFp (p : IntInf.int, m : int, cols : elt vector, rhs : elt) : IntInf.int vector =
    let
      val mat = Array.tabulate (m, fn i =>
        Array.tabulate (m + 1, fn j =>
          if j < m then
            let val c = Vector.sub (cols, j)
            in if i < Vector.length c then Vector.sub (c, i) else zeroI end
          else
            if i < Vector.length rhs then Vector.sub (rhs, i) else zeroI))

      fun swapRows (r1, r2) =
        if r1 = r2 then ()
        else
          let val t = Array.sub (mat, r1)
          in Array.update (mat, r1, Array.sub (mat, r2)); Array.update (mat, r2, t) end

      fun elim col =
        if col >= m then ()
        else
          let
            fun findPiv r =
              if r >= m then ~1
              else if Array.sub (Array.sub (mat, r), col) <> zeroI then r
              else findPiv (r + 1)
            val piv = findPiv col
          in
            if piv < 0 then
              MathError.raiseError (MathError.Singular, "FiniteField.solveLinearFp", "singular basis matrix")
            else
              let
                val () = swapRows (col, piv)
                val rPiv = Array.sub (mat, col)
                val invP = invModP (Array.sub (rPiv, col), p)
                fun scale j =
                  if j > m then ()
                  else (Array.update (rPiv, j, IntInf.mod (IntInf.* (Array.sub (rPiv, j), invP), p)); scale (j + 1))
                val () = scale col
                fun elimOther r =
                  if r >= m then ()
                  else
                    let
                      val rr = Array.sub (mat, r)
                      val f = Array.sub (rr, col)
                      fun subJ j =
                        if j > m then ()
                        else (Array.update (rr, j, IntInf.mod (IntInf.- (Array.sub (rr, j), IntInf.* (f, Array.sub (rPiv, j))), p));
                              subJ (j + 1))
                    in
                      if r <> col andalso f <> zeroI then subJ col else ();
                      elimOther (r + 1)
                    end
              in
                elimOther 0;
                elim (col + 1)
              end
          end
      val () = elim 0
    in
      Vector.tabulate (m, fn i => Array.sub (Array.sub (mat, i), m))
    end

  fun factorDegSmall (n : int) : (int * int) list =
    let
      fun go (x, d, acc) =
        if x <= 1 then List.rev acc
        else if d > x div d then List.rev ((x, 1) :: acc)
        else if x mod d = 0 then
          let
            fun cnt (m, e) = if m mod d = 0 then cnt (m div d, e + 1) else (e, m)
            val (e, x') = cnt (x, 0)
          in
            go (x', d + (if d = 2 then 1 else 2), (d, e) :: acc)
          end
        else
          go (x, d + (if d = 2 then 1 else 2), acc)
    in
      go (n, 2, [])
    end

  fun powSmall (b : int, e : int) : int =
    if e <= 0 then 1 else b * powSmall (b, e - 1)

  fun isoToRef (f : field) : morphism =
    let
      val refF = init (#p f, #n f)
    in
      if #modPoly f = #modPoly refF then idMor f
      else
        let val rMin = findSmallestRoot (#modPoly f, refF)
        in buildFwd (f, refF, rMin) end
    end

  fun refEmbed (p : IntInf.int, m : int, n : int) : morphism =
    let
      val rm = init (p, m)
      val rn = init (p, n)
    in
      if m = n then idMor rm
      else if #conway rm andalso #conway rn then
        let
          val exp = IntInf.quot (IntInf.- (#q rn, oneI), IntInf.- (#q rm, oneI))
        in
          buildFwd (rm, rn, pow (rn, gen rn, exp))
        end
      else if m = 1 then
        buildFwd (rm, rn, gen rm)
      else
        let
          val nFactors = factorDegSmall n
          fun vOf (q, x) =
            let fun go (z, e) = if z mod q = 0 then go (z div q, e + 1) else e
            in go (x, 0) end

          (* For each prime q_i dividing m, build (q_i^{f_i}, g^{(m)}_i in R_{p,m}, img_i in R_{p,n}) *)
          val activePrimes = List.filter (fn (qi, _) => m mod qi = 0) nFactors

          fun primeComponent (qi : int, ei : int) : int * elt * elt =
            let
              val fi = vOf (qi, m)
              val qfi = powSmall (qi, fi)
              val qei = powSmall (qi, ei)
              val kLow = init (p, qfi)
              val kHigh = init (p, qei)

              (* Chain phi_i : K_{q^fi} -> K_{q^ei} *)
              fun chain (k, mor) =
                if k >= ei then mor
                else
                  let
                    val curF = init (p, powSmall (qi, k))
                    val nxtF = init (p, powSmall (qi, k + 1))
                    val rMin = findSmallestRoot (#modPoly curF, nxtF)
                    val stepMor = buildFwd (curF, nxtF, rMin)
                  in
                    chain (k + 1, compoMap (stepMor, mor))
                  end
              val phi = chain (fi, idMor kLow)

              (* psi^{(m)}_i : K_{q^fi} -> R_{p, m} *)
              val psiM =
                if m = qfi then idMor kLow
                else buildFwd (kLow, rm, findSmallestRoot (#modPoly kLow, rm))

              (* psi^{(n)}_i : K_{q^ei} -> R_{p, n} *)
              val psiN =
                if n = qei then idMor kHigh
                else buildFwd (kHigh, rn, findSmallestRoot (#modPoly kHigh, rn))

              val genLow = gen kLow
              val gM = applyMap (psiM, genLow)
              val gN = applyMap (psiN, applyMap (phi, genLow))
            in
              (qfi, gM, gN)
            end

          val comps = List.map primeComponent activePrimes
        in
          case comps of
            [(_, _, gN)] =>
              (* m is a prime power so R_{p,m} = kLow and psiM = id *)
              buildFwd (rm, rn, gN)
          | _ =>
              (* Tensor-product monomials in R_{p,m} and their images in R_{p,n} *)
              let
                fun powTable (fld, elem, deg) =
                  let
                    val arr = Array.array (deg, oneV)
                    fun go j =
                      if j >= deg then ()
                      else (Array.update (arr, j, mul (fld, Array.sub (arr, j - 1), elem)); go (j + 1))
                  in
                    go 1;
                    Array.vector arr
                  end
                val mTables = List.map (fn (deg, gm, _) => powTable (rm, gm, deg)) comps
                val nTables = List.map (fn (deg, _, gn) => powTable (rn, gn, deg)) comps

                fun tensorProd (fld, []) = [oneV]
                  | tensorProd (fld, tbl :: rest) =
                      let
                        val sub = tensorProd (fld, rest)
                        val len = Vector.length tbl
                        fun collectA (a, accRev) =
                          if a >= len then List.rev accRev
                          else
                            let
                              val ta = Vector.sub (tbl, a)
                              fun addSub ([], acc) = acc
                                | addSub (s :: ss, acc) = addSub (ss, mul (fld, ta, s) :: acc)
                            in
                              collectA (a + 1, addSub (sub, accRev))
                            end
                      in
                        collectA (0, [])
                      end

                val monM = Vector.fromList (tensorProd (rm, mTables))
                val monN = Vector.fromList (tensorProd (rn, nTables))
                val coeffs = solveLinearFp (p, m, monM, gen rm)
                fun combine (i, acc) =
                  if i >= m then acc
                  else
                    let val ci = Vector.sub (coeffs, i)
                    in
                      if ci = zeroI then combine (i + 1, acc)
                      else
                        let val term = scaleP (p, ci, Vector.sub (monN, i))
                        in combine (i + 1, add (rn, acc, term)) end
                    end
                val genImg = combine (0, zeroV)
              in
                buildFwd (rm, rn, genImg)
              end
        end
    end

  fun embed (src : field, dst : field) : morphism =
    if #p src <> #p dst orelse (#n dst) mod (#n src) <> 0 then
      MathError.raiseError
        (MathError.Domain, "FiniteField.embed",
         "no field embedding exists between incompatible fields")
    else if sameField (src, dst) then
      idMor src
    else if #conway src andalso #conway dst then
      let
        val exp = IntInf.quot (IntInf.- (#q dst, oneI), IntInf.- (#q src, oneI))
      in
        buildFwd (src, dst, pow (dst, gen dst, exp))
      end
    else
      let
        val m1 = isoToRef src
        val m2 = refEmbed (#p src, #n src, #n dst)
        val m3 = invMap (isoToRef dst)
        val imgRef = applyMap (m2, applyMap (m1, gen src))
        val imgDst = applyMap (m3, imgRef)
      in
        buildFwd (src, dst, imgDst)
      end

  fun isIrredOverField (base : field, relPoly : elt vector) : bool * elt vector =
    let
      val trimmed = trimQ relPoly
      val d = Vector.length trimmed - 1
    in
      if d < 1 then (false, trimmed)
      else
        let
          val lc = Vector.sub (trimmed, d)
          val monic = if lc = oneV then trimmed else scaleQ (base, inv (base, lc), trimmed)
        in
          if d = 1 then (true, monic)
          else if isZero (Vector.sub (monic, 0)) then (false, monic)
          else
            let
              val xPoly = Vector.fromList [zeroV, oneV]
              val frob1 = powModQ (base, xPoly, #q base, monic)
              val primes = distinctPrimeDivisorsSmall d
              val exps = List.rev (List.map (fn q => d div q) primes)
              fun powFrob (cur, k, acc) =
                if k = 0 then acc
                else
                  let
                    val acc' = if k mod 2 = 1 then composeModQ (base, acc, cur, monic) else acc
                    val cur' = if k > 1 then composeModQ (base, cur, cur, monic) else cur
                  in
                    powFrob (cur', k div 2, acc')
                  end
              fun checkExps ([], _, _) = true
                | checkExps (e :: es, prevK, prevH) =
                    let
                      val h =
                        if e - prevK = 1 then composeModQ (base, prevH, frob1, monic)
                        else composeModQ (base, prevH, powFrob (frob1, e - prevK, xPoly), monic)
                      val g = gcdQ (base, monic, subQ (base, h, xPoly))
                    in
                      if Vector.length g > 1 then false
                      else checkExps (es, e, h)
                    end
            in
              if not (checkExps (exps, 0, xPoly)) then (false, monic)
              else
                let val hD = powFrob (frob1, d, xPoly)
                in (hD = xPoly, monic) end
            end
        end
    end

  fun extend (base : field, relPoly : elt vector) : field * morphism =
    let
      val (irred, monic) = isIrredOverField (base, relPoly)
    in
      if not irred then
        MathError.raiseError
          (MathError.NotIrreducible, "FiniteField.extend",
           "relative polynomial is not irreducible over base field")
      else
        let
          val d = Vector.length monic - 1
        in
          if d = 1 then (base, idMor base)
          else
            let
              val extField = init (#p base, (#n base) * d)
              val mor = embed (base, extField)
            in
              (extField, mor)
            end
        end
    end

  fun relativeMinPoly (src : field, dst : field, fwdMor : morphism) : elt vector =
    let
      val m = #n src
      val n = #n dst
      val d = n div m
      val u = gen dst
      fun collect (k, cur, acc) =
        if k >= d then List.rev acc
        else collect (k + 1, frobenius (dst, cur, m), cur :: acc)
      val roots = collect (0, u, [])
      fun mulLinear (r : elt, poly : elt list) : elt list =
        let
          val negR = neg (dst, r)
          fun go (prev, []) = [prev]
            | go (prev, c :: cs) = add (dst, prev, mul (dst, negR, c)) :: go (c, cs)
        in
          go (zeroV, poly)
        end
      val polyInDst = List.foldl mulLinear [oneV] roots
      val invM = invMap fwdMor
    in
      Vector.fromList (List.map (fn c => applyMap (invM, c)) polyInDst)
    end

  fun expressOverSubfield (src : field, dst : field, fwdCols : elt vector, y : elt) : elt vector =
    let
      val p = #p dst
      val m = #n src
      val n = #n dst
      val () =
        if Vector.length y > n then
          MathError.raiseError
            (MathError.RingMismatch, "FiniteField.mapRel",
             "element degree exceeds codomain field degree")
        else ()
      val d = n div m
      val u = gen dst
      (* Basis elements: fwdCols[j] * u^i for i = 0..d-1, j = 0..m-1 *)
      val basisArr = Array.array (n, zeroV)
      fun fillI (i, uPow) =
        if i >= d then ()
        else
          let
            fun fillJ j =
              if j >= m then ()
              else
                (Array.update (basisArr, i * m + j, mul (dst, Vector.sub (fwdCols, j), uPow));
                 fillJ (j + 1))
          in
            fillJ 0;
            fillI (i + 1, mul (dst, uPow, u))
          end
      val () = fillI (0, oneV)
      val coeffs = solveLinearFp (p, n, Array.vector basisArr, y)
      val relCoeffs =
        Vector.tabulate (d, fn i =>
          fromCoeffs (src, Vector.tabulate (m, fn j => Vector.sub (coeffs, i * m + j))))
    in
      trimQ relCoeffs
    end

  fun mapRel (m as Mor core : morphism, relPoly : elt vector) : elt vector =
    let
      val len = Vector.length relPoly
    in
      case core of
        Fwd {src, dst, ...} =>
          if len = 0 then relativeMinPoly (src, dst, m)
          else Vector.map (fn c => applyMap (m, c)) relPoly
      | Inv {src = dst, dst = src, fwd = fwdCore, ...} =>
          if len = 0 then relativeMinPoly (src, dst, Mor fwdCore)
          else if len = 1 then
            let
              val fwdCols =
                case fwdCore of
                  Fwd r => #fwdCols r
                | _ => Vector.tabulate (#n src, fn j => applyMap (Mor fwdCore, fromCoeffs (src, Vector.tabulate (j + 1, fn i => if i = j then oneI else zeroI))))
            in
              expressOverSubfield (src, dst, fwdCols, Vector.sub (relPoly, 0))
            end
          else
            Vector.map (fn c => applyMap (m, c)) relPoly
      | Comp _ =>
          if len = 0 then
            let
              val d = domField m
              val c = codField m
            in
              if (#n c) mod (#n d) = 0 then
                relativeMinPoly (d, c, m)
              else
                MathError.raiseError
                  (MathError.Domain, "FiniteField.mapRel",
                   "cannot compute relative polynomial for composite partial inverse")
            end
          else
            Vector.map (fn c => applyMap (m, c)) relPoly
    end

  fun fieldName (f : field) : string =
    "F_{" ^ intInfToAscii (#p f) ^ "^" ^ Int.toString (#n f) ^ "}"

  fun toMathHom (m : morphism) : (elt, elt) MathMap.hom =
    let
      val dom = domField m
      val cod = codField m
      val invM = invMap m
      fun appOpt x =
        (SOME (applyMap (m, x)))
        handle MathError.Error {kind = MathError.Domain, ...} => NONE
      fun preOpt y =
        (SOME (applyMap (invM, y)))
        handle MathError.Error {kind = MathError.Domain, ...} => NONE
      val isSurjOpt =
        case m of
          Mor (Fwd _) => SOME (#n dom = #n cod)
        | Mor (Inv _) => SOME true
        | Mor (Comp _) => if #n dom = #n cod then SOME true else NONE
      val imgGensOpt =
        case m of
          Mor (Fwd _) => SOME [applyMap (m, gen dom)]
        | Mor (Inv _) => SOME [gen cod]
        | Mor (Comp _) => NONE
    in
      MathMap.makeHom {
        kind = MathMap.FieldHom,
        map = MathMap.partialMap {
          domainName = fieldName dom,
          codomainName = fieldName cod,
          applyOpt = appOpt,
          preimageOpt = SOME preOpt
        },
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = isSurjOpt,
        kernelGensOpt = SOME [],
        imageGensOpt = imgGensOpt
      }
    end

  (* ---- Runtime algebraic contexts ---- *)

  fun fieldCtx (f : field) : elt RingCtx.field_ctx =
    let
      val p = #p f
      val rc : elt RingCtx.ring_ctx = {
        name = fieldName f,
        isCommutative = true,
        characteristic = p,
        zero = zero f,
        one = one f,
        isZero = isZero,
        equal = fn (a, b) => a = b,
        compare = compareElt,
        toString = fn a => toString (f, "t", a),
        add = fn (a, b) => add (f, a, b),
        sub = fn (a, b) => sub (f, a, b),
        neg = fn a => neg (f, a),
        mul = fn (a, b) => mul (f, a, b),
        fromInt = fn k => ofInt (f, k),
        invOpt = fn a => if isZero a then NONE else SOME (inv (f, a))
      }
      fun fromRat (r : Rational.t) : elt =
        let
          val d = IntInf.mod (Rational.den r, p)
        in
          if d = zeroI then
            MathError.raiseError (MathError.DivByZero, "FiniteField.fieldCtx.fromRational", "denominator vanishes modulo p")
          else
            ofInt (f, IntInf.* (Rational.num r, invModP (d, p)))
        end
    in
      {
        ring = rc,
        inv = fn a => inv (f, a),
        divF = fn (a, b) => divF (f, a, b),
        fromRational = fromRat
      }
    end

  fun finiteFieldCtx (f : field) : elt RingCtx.finite_field_ctx =
    let
      val fc = fieldCtx f
      val {gen = pr, ...} = primRoot f
    in
      {
        field = fc,
        prime = #p f,
        degree = #n f,
        order = #q f,
        primRoot = pr,
        frobenius = fn (a, k) => frobenius (f, a, k)
      }
    end
end
