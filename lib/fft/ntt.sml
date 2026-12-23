(* Exact modular Number-Theoretic Transforms (NTT) over prime fields and
   exact / arbitrary-modulus integer polynomial convolution via 3-prime CRT.

   Implements: NTT *)
structure Ntt :> NTT =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val sevenI : IntInf.int = IntInf.fromInt 7

  val mask31W : Word64.word = 0wx7FFFFFFF
  val mask62W : Word64.word = 0wx3FFFFFFFFFFFFFFF
  val two62I : IntInf.int = IntInf.<< (oneI, 0w62)
  val two64I : IntInf.int = IntInf.<< (oneI, 0w64)
  val maxSmallMulW : Word64.word = 0w3037000499

  datatype modulus = Modulus of {
    pInf : IntInf.int,
    rootInf : IntInf.int,
    p64 : Word64.word option,
    useDirect64 : bool,
    montNegInv : Word64.word,
    montR1 : Word64.word,
    montR2 : Word64.word,
    root64 : Word64.word
  }

  (* ---- IntInf Number-Theoretic Helpers ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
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

  fun invModInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val (g, u, _) = extGcdInf (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        FftError.fail (FftError.SingularModulus, "Ntt", "element is not invertible modulo p")
      else IntInf.mod (u, m)
    end

  fun powModInf (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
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
      if m = oneI then zeroI
      else go (IntInf.mod (base, m), exp, oneI)
    end

  fun tzCountInf (x : IntInf.int) : int * IntInf.int =
    let
      val mask30 = IntInf.- (IntInf.<< (oneI, 0w30), oneI)
      fun skip30 (y, acc) =
        if IntInf.andb (y, mask30) = zeroI then skip30 (IntInf.~>> (y, 0w30), acc + 30)
        else (y, acc)
      fun skip1 (y, acc) =
        if IntInf.andb (y, oneI) = zeroI then skip1 (IntInf.~>> (y, 0w1), acc + 1)
        else (acc, y)
    in
      if x = zeroI then (0, zeroI)
      else
        let
          val (y0, c0) = skip30 (x, 0)
        in
          skip1 (y0, c0)
        end
    end

  fun isSquareInf (n : IntInf.int) : bool =
    if IntInf.< (n, zeroI) then false
    else if n = zeroI orelse n = oneI then true
    else
      let
        val shift = Word.fromInt ((IntInf.log2 n) div 2 + 1)
        val x0 = IntInf.<< (oneI, shift)
        fun newton x =
          let
            val x1 = IntInf.div (IntInf.+ (x, IntInf.div (n, x)), twoI)
          in
            if IntInf.>= (x1, x) then x else newton x1
          end
        val r = newton x0
      in
        IntInf.* (r, r) = n
      end

  fun jacobiInf (a0 : IntInf.int, n0 : IntInf.int) : int =
    let
      fun go (a, n, s) =
        if a = zeroI then 0
        else if a = oneI then s
        else
          let
            val (e, a1) = tzCountInf a
            val s1 =
              if e mod 2 = 1 then
                let
                  val n8 = IntInf.toInt (IntInf.andb (n, sevenI))
                in
                  if n8 = 3 orelse n8 = 5 then ~s else s
                end
              else s
            val a4 = IntInf.toInt (IntInf.andb (a1, threeI))
            val n4 = IntInf.toInt (IntInf.andb (n, threeI))
            val s2 = if a4 = 3 andalso n4 = 3 then ~s1 else s1
          in
            if a1 = oneI then s2
            else go (IntInf.mod (n, a1), a1, s2)
          end
    in
      if n0 = oneI then 1
      else go (IntInf.mod (a0, n0), n0, 1)
    end

  fun bitTestInf (x : IntInf.int, idx : int) : bool =
    IntInf.andb (IntInf.~>> (x, Word.fromInt idx), oneI) <> zeroI

  fun millerRabinBase (n : IntInf.int, a0 : IntInf.int) : bool =
    let
      val a = IntInf.mod (a0, n)
    in
      if a = zeroI then true
      else
        let
          val nm1 = IntInf.- (n, oneI)
          val (s, d) = tzCountInf nm1
          val x0 = powModInf (a, d, n)
        in
          if x0 = oneI orelse x0 = nm1 then true
          else
            let
              fun step (r, x) =
                if r >= s then false
                else
                  let
                    val x' = IntInf.mod (IntInf.* (x, x), n)
                  in
                    if x' = nm1 then true
                    else if x' = oneI then false
                    else step (r + 1, x')
                  end
            in
              step (1, x0)
            end
        end
    end

  fun strongLucasInf (n : IntInf.int) : bool =
    if isSquareInf n then false
    else
      let
        fun findD (dAbs, sign) =
          let
            val d = if sign then dAbs else IntInf.~ dAbs
            val j = jacobiInf (d, n)
          in
            if j = ~1 then SOME d
            else if j = 0 then
              let
                val g = gcdInf (dAbs, n)
              in
                if IntInf.> (g, oneI) andalso IntInf.< (g, n) then NONE
                else findD (IntInf.+ (dAbs, twoI), not sign)
              end
            else findD (IntInf.+ (dAbs, twoI), not sign)
          end
      in
        case findD (fiveI, true) of
          NONE => false
        | SOME d =>
            let
              val inv2 = IntInf.~>> (IntInf.+ (n, oneI), 0w1)
              val q = IntInf.mod (IntInf.quot (IntInf.- (oneI, d), fourI), n)
              val (s, k) = tzCountInf (IntInf.+ (n, oneI))
              val bits = IntInf.log2 k + 1
              fun lucasStep (u, v, qk, bitIdx) =
                if bitIdx < 0 then (u, v, qk)
                else
                  let
                    val u2 = IntInf.mod (IntInf.* (u, v), n)
                    val v2 = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                    val q2 = IntInf.mod (IntInf.* (qk, qk), n)
                  in
                    if bitTestInf (k, bitIdx) then
                      let
                        val u' = IntInf.mod (IntInf.* (IntInf.+ (u2, v2), inv2), n)
                        val v' = IntInf.mod (IntInf.* (IntInf.+ (v2, IntInf.* (d, u2)), inv2), n)
                        val q' = IntInf.mod (IntInf.* (q2, q), n)
                      in
                        lucasStep (u', v', q', bitIdx - 1)
                      end
                    else
                      lucasStep (u2, v2, q2, bitIdx - 1)
                  end
              val (uK, vK, qK) = lucasStep (oneI, oneI, q, bits - 2)
            in
              if uK = zeroI orelse vK = zeroI then true
              else
                let
                  fun doubleV (r, v, qk) =
                    if r >= s then false
                    else
                      let
                        val v' = IntInf.mod (IntInf.- (IntInf.* (v, v), IntInf.* (twoI, qk)), n)
                        val qk' = IntInf.mod (IntInf.* (qk, qk), n)
                      in
                        if v' = zeroI then true
                        else doubleV (r + 1, v', qk')
                      end
                in
                  doubleV (1, vK, qK)
                end
            end
      end

  val smallPrimes : int list =
    [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53]

  val smallPrimesInf : IntInf.int list = List.map IntInf.fromInt smallPrimes

  val mr64Bases : IntInf.int list =
    List.map IntInf.fromInt [2, 325, 9375, 28178, 450775, 9780504, 1795265022]

  val mrLargeBases : IntInf.int list =
    List.map IntInf.fromInt [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]

  fun isPrimeInf (n : IntInf.int) : bool =
    if IntInf.< (n, twoI) then false
    else if List.exists (fn p => n = p) smallPrimesInf then true
    else if List.exists (fn p => IntInf.rem (n, p) = zeroI) smallPrimesInf then false
    else if IntInf.< (n, IntInf.fromInt (59 * 59)) then true
    else if IntInf.< (n, two64I) then
      List.all (fn a => millerRabinBase (n, a)) mr64Bases
    else
      List.all (fn a => millerRabinBase (n, a)) mrLargeBases
      andalso strongLucasInf n

  fun brentFactor (n : IntInf.int) : IntInf.int =
    if IntInf.andb (n, oneI) = zeroI then twoI
    else
      let
        fun tryC c =
          let
            fun f x = IntInf.mod (IntInf.+ (IntInf.* (x, x), c), n)
            fun loop (y, r, q, x, ys, g) =
              if g <> oneI then g
              else
                let
                  val x' = y
                  fun advanceY (i, yy) = if i >= r then yy else advanceY (i + 1, f yy)
                  val y0 = advanceY (0, y)
                  val m = 64
                  fun inner (k, yy, ysCur, qq, gg) =
                    if k >= r orelse gg <> oneI then (yy, ysCur, qq, gg)
                    else
                      let
                        val limit = Int.min (m, r - k)
                        fun stepBatch (i, yCur, qCur) =
                          if i >= limit then (yCur, qCur)
                          else
                            let
                              val yNext = f yCur
                              val diff = IntInf.abs (IntInf.- (x', yNext))
                              val qNext = IntInf.mod (IntInf.* (qCur, diff), n)
                            in
                              stepBatch (i + 1, yNext, qNext)
                            end
                        val (yAfter, qAfter) = stepBatch (0, yy, qq)
                        val gAfter = gcdInf (qAfter, n)
                      in
                        inner (k + m, yAfter, yy, qAfter, gAfter)
                      end
                  val (y1, ys1, q1, g1) = inner (0, y0, ys, q, oneI)
                in
                  if g1 = oneI then loop (y1, r * 2, q1, x', ys1, oneI)
                  else if g1 = n then
                    let
                      fun backtrack ysCur =
                        let
                          val ysNext = f ysCur
                          val gBack = gcdInf (IntInf.abs (IntInf.- (x', ysNext)), n)
                        in
                          if gBack > oneI then gBack else backtrack ysNext
                        end
                    in
                      backtrack ys1
                    end
                  else g1
                end
            val d = loop (twoI, 1, oneI, twoI, twoI, oneI)
          in
            if d < n then d else tryC (IntInf.+ (c, oneI))
          end
      in
        tryC oneI
      end

  fun insertSortedUnique (q : IntInf.int, xs : IntInf.int list) : IntInf.int list =
    case xs of
      [] => [q]
    | h :: t =>
        if q = h then xs
        else if IntInf.< (q, h) then q :: xs
        else h :: insertSortedUnique (q, t)

  fun factorDistinctInf (n0 : IntInf.int) : IntInf.int list =
    if IntInf.<= (n0, oneI) then []
    else
      let
        val (e2, r0) = tzCountInf n0
        val initAcc = if e2 > 0 then [twoI] else []
        fun trialDiv (rem, d, acc) =
          if rem = oneI then (rem, acc)
          else if IntInf.> (IntInf.* (d, d), rem) then (oneI, insertSortedUnique (rem, acc))
          else if IntInf.> (d, IntInf.fromInt 10000) then (rem, acc)
          else if IntInf.rem (rem, d) = zeroI then
            let
              fun stripAll x =
                if IntInf.rem (x, d) = zeroI then stripAll (IntInf.quot (x, d)) else x
            in
              trialDiv (stripAll (IntInf.quot (rem, d)), IntInf.+ (d, twoI), insertSortedUnique (d, acc))
            end
          else trialDiv (rem, IntInf.+ (d, twoI), acc)
        val (rem1, acc1) = trialDiv (r0, threeI, initAcc)
        fun splitRec (x, acc) =
          if x <= oneI then acc
          else if isPrimeInf x then insertSortedUnique (x, acc)
          else
            let
              val d = brentFactor x
            in
              splitRec (IntInf.quot (x, d), splitRec (d, acc))
            end
      in
        splitRec (rem1, acc1)
      end

  (* ---- Word64 Arithmetic & Montgomery R = 2^62 ---- *)

  fun montComputeNegInv (p : Word64.word) : Word64.word =
    let
      fun step (inv, i) =
        if i >= 6 then inv
        else step (Word64.* (inv, Word64.- (0w2, Word64.* (p, inv))), i + 1)
      val inv = Word64.andb (step (0w1, 0), mask62W)
    in
      Word64.andb (Word64.- (0w0, inv), mask62W)
    end

  fun montMul62 (p : Word64.word, negInv : Word64.word) (a : Word64.word, b : Word64.word) : Word64.word =
    let
      val a0 = Word64.andb (a, mask31W)
      val a1 = Word64.>> (a, 0w31)
      val b0 = Word64.andb (b, mask31W)
      val b1 = Word64.>> (b, 0w31)
      val p00 = Word64.* (a0, b0)
      val p01 = Word64.* (a0, b1)
      val p10 = Word64.* (a1, b0)
      val p11 = Word64.* (a1, b1)
      val mid =
        Word64.+ (Word64.>> (p00, 0w31),
          Word64.+ (Word64.andb (p01, mask31W), Word64.andb (p10, mask31W)))
      val lo =
        Word64.orb (Word64.andb (p00, mask31W),
          Word64.<< (Word64.andb (mid, mask31W), 0w31))
      val hi =
        Word64.+ (p11,
          Word64.+ (Word64.>> (p01, 0w31),
            Word64.+ (Word64.>> (p10, 0w31), Word64.>> (mid, 0w31))))
      val l0 = Word64.andb (lo, mask31W)
      val l1 = Word64.>> (lo, 0w31)
      val q0 = Word64.andb (negInv, mask31W)
      val q1 = Word64.>> (negInv, 0w31)
      val m00 = Word64.* (l0, q0)
      val mCross = Word64.andb (Word64.+ (Word64.* (l0, q1), Word64.* (l1, q0)), mask31W)
      val m = Word64.andb (Word64.+ (m00, Word64.<< (mCross, 0w31)), mask62W)
      val m0 = Word64.andb (m, mask31W)
      val m1 = Word64.>> (m, 0w31)
      val n0 = Word64.andb (p, mask31W)
      val n1 = Word64.>> (p, 0w31)
      val r00 = Word64.* (m0, n0)
      val r01 = Word64.* (m0, n1)
      val r10 = Word64.* (m1, n0)
      val r11 = Word64.* (m1, n1)
      val rMid =
        Word64.+ (Word64.>> (r00, 0w31),
          Word64.+ (Word64.andb (r01, mask31W), Word64.andb (r10, mask31W)))
      val mpHi =
        Word64.+ (r11,
          Word64.+ (Word64.>> (r01, 0w31),
            Word64.+ (Word64.>> (r10, 0w31), Word64.>> (rMid, 0w31))))
      val carry = if lo = 0w0 then 0w0 else 0w1
      val t = Word64.+ (hi, Word64.+ (mpHi, carry))
    in
      if Word64.>= (t, p) then Word64.- (t, p) else t
    end

  fun addMod64 (p : Word64.word) (a : Word64.word, b : Word64.word) : Word64.word =
    let
      val s = Word64.+ (a, b)
    in
      if Word64.>= (s, p) then Word64.- (s, p) else s
    end

  fun subMod64 (p : Word64.word) (a : Word64.word, b : Word64.word) : Word64.word =
    if Word64.>= (a, b) then Word64.- (a, b)
    else Word64.- (Word64.+ (a, p), b)

  fun powMod64Domain (mul : Word64.word * Word64.word -> Word64.word, oneD : Word64.word)
                     (baseD : Word64.word, exp : Word64.word) : Word64.word =
    let
      fun go (b, e, acc) =
        if e = 0w0 then acc
        else
          let
            val acc' = if Word64.andb (e, 0w1) <> 0w0 then mul (acc, b) else acc
          in
            go (mul (b, b), Word64.>> (e, 0w1), acc')
          end
    in
      go (baseD, exp, oneD)
    end

  fun buildModulusUnsafe (pInf : IntInf.int, rootInf : IntInf.int) : modulus =
    if IntInf.< (pInf, two62I) then
      let
        val pW = Word64.fromLargeInt pInf
        val useDirect = Word64.<= (pW, maxSmallMulW)
        val rootW = Word64.fromLargeInt rootInf
      in
        if useDirect then
          Modulus {
            pInf = pInf,
            rootInf = rootInf,
            p64 = SOME pW,
            useDirect64 = true,
            montNegInv = 0w0,
            montR1 = 0w1,
            montR2 = 0w1,
            root64 = rootW
          }
        else
          let
            val negInv = montComputeNegInv pW
            val r1Inf = IntInf.mod (two62I, pInf)
            val r2Inf = IntInf.mod (IntInf.<< (oneI, 0w124), pInf)
            val r1 = Word64.fromLargeInt r1Inf
            val r2 = Word64.fromLargeInt r2Inf
            val rootMont = montMul62 (pW, negInv) (rootW, r2)
          in
            Modulus {
              pInf = pInf,
              rootInf = rootInf,
              p64 = SOME pW,
              useDirect64 = false,
              montNegInv = negInv,
              montR1 = r1,
              montR2 = r2,
              root64 = rootMont
            }
          end
      end
    else
      Modulus {
        pInf = pInf,
        rootInf = rootInf,
        p64 = NONE,
        useDirect64 = false,
        montNegInv = 0w0,
        montR1 = 0w0,
        montR2 = 0w0,
        root64 = 0w0
      }

  val prime998244353 : modulus =
    buildModulusUnsafe (IntInf.fromInt 998244353, IntInf.fromInt 3)

  val prime2281701377 : modulus =
    buildModulusUnsafe (IntInf.fromLarge 2281701377, IntInf.fromInt 3)

  val prime2013265921 : modulus =
    buildModulusUnsafe (IntInf.fromInt 2013265921, IntInf.fromInt 31)

  val prime469762049 : modulus =
    buildModulusUnsafe (IntInf.fromInt 469762049, IntInf.fromInt 3)

  val prime60Bit : modulus =
    buildModulusUnsafe (IntInf.- (IntInf.<< (oneI, 0w60), IntInf.<< (oneI, 0w14)) + oneI, IntInf.fromInt 10)

  fun makeModulus {p : IntInf.int, root : IntInf.int option} : modulus =
    if IntInf.< (p, twoI) then
      FftError.fail (FftError.SingularModulus, "Ntt.makeModulus",
        "modulus must be a prime >= 2, got " ^ IntInf.toString p)
    else if not (isPrimeInf p) then
      FftError.fail (FftError.SingularModulus, "Ntt.makeModulus",
        "modulus " ^ IntInf.toString p ^ " is composite")
    else
      let
        val phi = IntInf.- (p, oneI)
        val qFactors = factorDistinctInf phi
        val exps = List.map (fn q => IntInf.quot (phi, q)) qFactors
        fun isPrimRoot g =
          List.all (fn e => powModInf (g, e, p) <> oneI) exps
        val gValid =
          case root of
            SOME g =>
              if IntInf.<= (g, zeroI) orelse IntInf.>= (g, p) then
                FftError.fail (FftError.SingularModulus, "Ntt.makeModulus",
                  "primitive root must lie in 1 .. p - 1")
              else if isPrimRoot g then g
              else
                FftError.fail (FftError.SingularModulus, "Ntt.makeModulus",
                  IntInf.toString g ^ " is not a primitive root modulo " ^ IntInf.toString p)
          | NONE =>
              if p = twoI then oneI
              else
                let
                  fun search g =
                    if IntInf.>= (g, p) then
                      FftError.fail (FftError.SingularModulus, "Ntt.makeModulus",
                        "failed to find primitive root modulo " ^ IntInf.toString p)
                    else if isPrimRoot g then g
                    else search (IntInf.+ (g, oneI))
                in
                  search twoI
                end
      in
        buildModulusUnsafe (p, gValid)
      end

  fun modulusPrime (Modulus m) : IntInf.int = #pInf m
  fun primitiveRoot (Modulus m) : IntInf.int = #rootInf m

  (* ---- Shared Validation & Length Helpers ---- *)

  fun checkLimitLen (ctx : string, n : int) : unit =
    let
      val lim = FftError.defaultLimits
    in
      if IntInf.> (IntInf.fromInt n, #maxElements lim) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "length " ^ Int.toString n ^ " exceeds maxElements ("
          ^ IntInf.toString (#maxElements lim) ^ ")")
      else ()
    end

  fun isPowerOfTwo (n : int) : bool =
    n >= 1 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun nextPow2 (n : int) : int =
    let
      fun lp k = if k >= n then k else lp (k * 2)
    in
      if n <= 1 then 1 else lp 1
    end

  fun factorNttRadices (n : int) : int list =
    let
      fun pull (rem, d, acc) =
        if rem mod d = 0 then pull (rem div d, d, d :: acc) else (rem, acc)
      val (r1, a1) = pull (n, 2, [])
      val (r2, a2) = pull (r1, 3, a1)
      val (r3, a3) = pull (r2, 5, a2)
      val (r4, a4) = pull (r3, 7, a3)
      fun trial (rem, d, acc) =
        if rem <= 1 then acc
        else if d > rem div d then rem :: acc
        else if rem mod d = 0 then trial (rem div d, d, d :: acc)
        else trial (rem, d + 2, acc)
    in
      List.rev (trial (r4, 11, a4))
    end

  (* ---- Word64 NTT Engine (Zero IntInf in Inner Butterfly) ---- *)

  fun getWord64Ops (Modulus m, ctx : string) =
    case #p64 m of
      NONE =>
        FftError.fail (FftError.InvalidDtype, ctx,
          "modulus " ^ IntInf.toString (#pInf m) ^ " >= 2^62 does not fit in Word64 NTT; use Ntt.ntt")
    | SOME pW =>
        if #useDirect64 m then
          let
            fun mul (a, b) = Word64.mod (Word64.* (a, b), pW)
            fun toDom x = Word64.mod (x, pW)
            fun fromDom x = x
          in
            (pW, mul, addMod64 pW, subMod64 pW, 0w1, toDom, fromDom, #root64 m)
          end
        else
          let
            val mm = montMul62 (pW, #montNegInv m)
            val r2 = #montR2 m
            fun toDom x = mm (Word64.mod (x, pW), r2)
            fun fromDom x = mm (x, 0w1)
          in
            (pW, mm, addMod64 pW, subMod64 pW, #montR1 m, toDom, fromDom, #root64 m)
          end

  fun bitRevPermuteArray (a : Word64.word Array.array, n : int) : unit =
    let
      fun nextRev (j, bit) =
        if Word.andb (Word.fromInt j, Word.fromInt bit) <> 0w0 then
          nextRev (Word.toInt (Word.xorb (Word.fromInt j, Word.fromInt bit)), bit div 2)
        else
          Word.toInt (Word.xorb (Word.fromInt j, Word.fromInt bit))
      fun loop (i, j) =
        if i >= n then ()
        else
          let
            val () =
              if i < j then
                let
                  val tmp = Array.sub (a, i)
                in
                  Array.update (a, i, Array.sub (a, j));
                  Array.update (a, j, tmp)
                end
              else ()
          in
            loop (i + 1, nextRev (j, n div 2))
          end
    in
      if n > 1 then loop (0, 0) else ()
    end

  fun nttPow2Array64 (pW, mul, addM, subM, oneD, rootD)
                     (a : Word64.word Array.array, n : int, inverse : bool) : unit =
    if n <= 1 then ()
    else
      let
        val () = bitRevPermuteArray (a, n)
        val pm1 = Word64.- (pW, 0w1)
        val pm2 = Word64.- (pW, 0w2)
        val nW = Word64.fromInt n
        val wN = powMod64Domain (mul, oneD) (rootD, Word64.div (pm1, nW))
        val wBase = if inverse then powMod64Domain (mul, oneD) (wN, pm2) else wN
        fun stageLoop len =
          if len > n then ()
          else
            let
              val half = len div 2
              val step = Word64.fromInt (n div len)
              val wLen = powMod64Domain (mul, oneD) (wBase, step)
              fun blockLoop i =
                if i >= n then ()
                else
                  let
                    fun bfly (j, w) =
                      if j >= half then ()
                      else
                        let
                          val idx0 = i + j
                          val idx1 = idx0 + half
                          val u = Array.sub (a, idx0)
                          val t = mul (w, Array.sub (a, idx1))
                        in
                          Array.update (a, idx0, addM (u, t));
                          Array.update (a, idx1, subM (u, t));
                          bfly (j + 1, mul (w, wLen))
                        end
                  in
                    bfly (0, oneD);
                    blockLoop (i + len)
                  end
            in
              blockLoop 0;
              stageLoop (len * 2)
            end
      in
        stageLoop 2
      end

  (* Forward-declared Bluestein helper for arbitrary prime factors > 64. *)
  fun bluesteinPrimeSlice (pInf : IntInf.int, zeta : IntInf.int, vals : IntInf.int vector) : IntInf.int vector =
    let
      val q = Vector.length vals
      val qInf = IntInf.fromInt q
      val halfQ = IntInf.quot (IntInf.+ (qInf, oneI), twoI)
      val eta = powModInf (zeta, halfQ, pInf)
      val etaInv = invModInf (eta, pInf)
      val chirpPos = Vector.tabulate (q, fn j =>
        let
          val jInf = IntInf.fromInt j
          val e = IntInf.rem (IntInf.* (jInf, jInf), qInf)
        in
          powModInf (eta, e, pInf)
        end)
      val aVec = Vector.tabulate (q, fn j =>
        IntInf.mod (IntInf.* (Vector.sub (vals, j), Vector.sub (chirpPos, j)), pInf))
      val bLen = 2 * q - 1
      val bVec = Vector.tabulate (bLen, fn t =>
        let
          val d = IntInf.fromInt (t - (q - 1))
          val e = IntInf.rem (IntInf.* (d, d), qInf)
        in
          powModInf (etaInv, e, pInf)
        end)
      val cVec = convolveArbitraryModInternal pInf (aVec, bVec)
    in
      Vector.tabulate (q, fn k =>
        IntInf.mod (IntInf.* (Vector.sub (cVec, k + q - 1), Vector.sub (chirpPos, k)), pInf))
    end

  and nttMixedRadixWord64 (Modulus m, ops as (pW, mul, addM, subM, oneD, toDom, fromDom, rootD))
                          (srcIn : Word64.word Array.array, n : int, inverse : bool) : Word64.word Array.array =
    let
      val factors = factorNttRadices n
      val pm1 = Word64.- (pW, 0w1)
      val pm2 = Word64.- (pW, 0w2)
      val wN = powMod64Domain (mul, oneD) (rootD, Word64.div (pm1, Word64.fromInt n))
      val wBase = if inverse then powMod64Domain (mul, oneD) (wN, pm2) else wN
      val bufB = Array.array (n, 0w0)
      fun runStages (fs, s, src, dst) =
        case fs of
          [] => src
        | r :: rest =>
            let
              val mVal = n div (r * s)
              val wRadix = powMod64Domain (mul, oneD) (wBase, Word64.fromInt (n div r))
              val () =
                if r = 2 then
                  let
                    val ms = mVal * s
                    val s2 = 2 * s
                    fun loopQ q =
                      if q >= mVal then ()
                      else
                        let
                          val inBase = q * s
                          val outBase = q * s2
                          fun loopC (c, wStep, wCur) =
                            if c >= s then ()
                            else
                              let
                                val i0 = inBase + c
                                val i1 = i0 + ms
                                val z0 = Array.sub (src, i0)
                                val z1 = mul (wCur, Array.sub (src, i1))
                                val o0 = outBase + c
                              in
                                Array.update (dst, o0, addM (z0, z1));
                                Array.update (dst, o0 + s, subM (z0, z1));
                                loopC (c + 1, wStep, mul (wCur, wStep))
                              end
                          val wStep = powMod64Domain (mul, oneD) (wBase, Word64.fromInt mVal)
                        in
                          loopC (0, wStep, oneD);
                          loopQ (q + 1)
                        end
                  in
                    loopQ 0
                  end
                else if r <= 64 then
                  let
                    val ms = mVal * s
                    val rs = r * s
                    val rPow = Array.array (r * r, oneD)
                    fun fillPows j =
                      if j >= r then ()
                      else
                        let
                          val wJ = powMod64Domain (mul, oneD) (wRadix, Word64.fromInt j)
                          fun fillI (i, cur) =
                            if i >= r then ()
                            else (Array.update (rPow, j * r + i, cur); fillI (i + 1, mul (cur, wJ)))
                        in
                          fillI (0, oneD);
                          fillPows (j + 1)
                        end
                    val () = fillPows 0
                    val zTmp = Array.array (r, 0w0)
                    val wCmBase = powMod64Domain (mul, oneD) (wBase, Word64.fromInt mVal)
                    fun loopQ q =
                      if q >= mVal then ()
                      else
                        let
                          val inBase = q * s
                          val outBase = q * rs
                          fun loopC (c, wC) =
                            if c >= s then ()
                            else
                              let
                                fun loadI (i, wPow) =
                                  if i >= r then ()
                                  else
                                    let
                                      val x = Array.sub (src, inBase + i * ms + c)
                                    in
                                      Array.update (zTmp, i, mul (x, wPow));
                                      loadI (i + 1, mul (wPow, wC))
                                    end
                                val () = loadI (0, oneD)
                                fun compJ j =
                                  if j >= r then ()
                                  else
                                    let
                                      val rowOff = j * r
                                      fun sumI (i, acc) =
                                        if i >= r then acc
                                        else
                                          sumI (i + 1, addM (acc, mul (Array.sub (zTmp, i), Array.sub (rPow, rowOff + i))))
                                    in
                                      Array.update (dst, outBase + j * s + c, sumI (0, 0w0));
                                      compJ (j + 1)
                                    end
                              in
                                compJ 0;
                                loopC (c + 1, mul (wC, wCmBase))
                              end
                        in
                          loopC (0, oneD);
                          loopQ (q + 1)
                        end
                  in
                    loopQ 0
                  end
                else
                  let
                    val pInf = #pInf m
                    val zetaInf = Word64.toLargeInt (fromDom wRadix)
                    val ms = mVal * s
                    val rs = r * s
                    val wCmBase = powMod64Domain (mul, oneD) (wBase, Word64.fromInt mVal)
                    fun loopQ q =
                      if q >= mVal then ()
                      else
                        let
                          val inBase = q * s
                          val outBase = q * rs
                          fun loopC (c, wC) =
                            if c >= s then ()
                            else
                              let
                                val wArr = Array.array (r, oneD)
                                fun buildW (i, wPow) =
                                  if i >= r then ()
                                  else (Array.update (wArr, i, wPow); buildW (i + 1, mul (wPow, wC)))
                                val () = buildW (0, oneD)
                                val sliceVec = Vector.tabulate (r, fn i =>
                                  Word64.toLargeInt (fromDom (mul (Array.sub (src, inBase + i * ms + c), Array.sub (wArr, i)))))
                                val outVec = bluesteinPrimeSlice (pInf, zetaInf, sliceVec)
                                fun writeJ j =
                                  if j >= r then ()
                                  else
                                    (Array.update (dst, outBase + j * s + c,
                                       toDom (Word64.fromLargeInt (Vector.sub (outVec, j))));
                                     writeJ (j + 1))
                              in
                                writeJ 0;
                                loopC (c + 1, mul (wC, wCmBase))
                              end
                        in
                          loopC (0, oneD);
                          loopQ (q + 1)
                        end
                  in
                    loopQ 0
                  end
            in
              runStages (rest, r * s, dst, src)
            end
    in
      runStages (factors, 1, srcIn, bufB)
    end

  and nttWord64Internal (modVal as Modulus m, v : Word64.word vector, inverse : bool, ctx : string) : Word64.word vector =
    let
      val n = Vector.length v
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "transform length must be positive")
        else ()
      val () = checkLimitLen (ctx, n)
      val ops as (pW, mul, addM, subM, oneD, toDom, fromDom, rootD) = getWord64Ops (modVal, ctx)
      val nW = Word64.fromInt n
      val pm1 = Word64.- (pW, 0w1)
      val () =
        if Word64.mod (pm1, nW) <> 0w0 then
          FftError.fail (FftError.SingularModulus, ctx,
            "transform length " ^ Int.toString n ^ " does not divide p - 1")
        else ()
    in
      if n = 1 then
        Vector.fromList [Word64.mod (Vector.sub (v, 0), pW)]
      else
        let
          val a = Array.tabulate (n, fn i => toDom (Vector.sub (v, i)))
          val outArr =
            if isPowerOfTwo n then
              (nttPow2Array64 (pW, mul, addM, subM, oneD, rootD) (a, n, inverse); a)
            else
              nttMixedRadixWord64 (modVal, ops) (a, n, inverse)
          val () =
            if inverse then
              let
                val pm2 = Word64.- (pW, 0w2)
                val invN = powMod64Domain (mul, oneD) (toDom nW, pm2)
                fun scale i =
                  if i >= n then ()
                  else (Array.update (outArr, i, fromDom (mul (Array.sub (outArr, i), invN))); scale (i + 1))
              in
                scale 0
              end
            else if not (#useDirect64 m) then
              let
                fun unmont i =
                  if i >= n then ()
                  else (Array.update (outArr, i, fromDom (Array.sub (outArr, i))); unmont (i + 1))
              in
                unmont 0
              end
            else ()
        in
          Array.vector outArr
        end
    end

  and nttIntInfInternal (Modulus m, v : IntInf.int vector, inverse : bool, ctx : string) : IntInf.int vector =
    let
      val n = Vector.length v
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "transform length must be positive")
        else ()
      val () = checkLimitLen (ctx, n)
      val pInf = #pInf m
      val nInf = IntInf.fromInt n
      val phi = IntInf.- (pInf, oneI)
      val () =
        if IntInf.rem (phi, nInf) <> zeroI then
          FftError.fail (FftError.SingularModulus, ctx,
            "transform length " ^ Int.toString n ^ " does not divide p - 1")
        else ()
    in
      if n = 1 then
        Vector.fromList [IntInf.mod (Vector.sub (v, 0), pInf)]
      else
        case #p64 m of
          SOME _ =>
            let
              val vW = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, pInf))) v
              val outW = nttWord64Internal (Modulus m, vW, inverse, ctx)
            in
              Vector.map Word64.toLargeInt outW
            end
        | NONE =>
            let
              val wN = powModInf (#rootInf m, IntInf.quot (phi, nInf), pInf)
              val wBase = if inverse then invModInf (wN, pInf) else wN
              val factors = factorNttRadices n
              val bufA = Array.tabulate (n, fn i => IntInf.mod (Vector.sub (v, i), pInf))
              val bufB = Array.array (n, zeroI)
              fun runStages (fs, s, src, dst) =
                case fs of
                  [] => src
                | r :: rest =>
                    let
                      val mVal = n div (r * s)
                      val wRadix = powModInf (wBase, IntInf.fromInt (n div r), pInf)
                      val () =
                        if r = 2 then
                          let
                            val ms = mVal * s
                            val s2 = 2 * s
                            val wStep = powModInf (wBase, IntInf.fromInt mVal, pInf)
                            fun loopQ q =
                              if q >= mVal then ()
                              else
                                let
                                  val inBase = q * s
                                  val outBase = q * s2
                                  fun loopC (c, wC) =
                                    if c >= s then ()
                                    else
                                      let
                                        val i0 = inBase + c
                                        val i1 = i0 + ms
                                        val z0 = Array.sub (src, i0)
                                        val z1 = IntInf.mod (IntInf.* (wC, Array.sub (src, i1)), pInf)
                                        val o0 = outBase + c
                                      in
                                        Array.update (dst, o0, IntInf.mod (IntInf.+ (z0, z1), pInf));
                                        Array.update (dst, o0 + s, IntInf.mod (IntInf.- (z0, z1), pInf));
                                        loopC (c + 1, IntInf.mod (IntInf.* (wC, wStep), pInf))
                                      end
                                in
                                  loopC (0, oneI);
                                  loopQ (q + 1)
                                end
                          in
                            loopQ 0
                          end
                        else if r <= 64 then
                          let
                            val ms = mVal * s
                            val rs = r * s
                            val rPow = Array.array (r * r, oneI)
                            fun fillPows j =
                              if j >= r then ()
                              else
                                let
                                  val wJ = powModInf (wRadix, IntInf.fromInt j, pInf)
                                  fun fillI (i, cur) =
                                    if i >= r then ()
                                    else (Array.update (rPow, j * r + i, cur);
                                          fillI (i + 1, IntInf.mod (IntInf.* (cur, wJ), pInf)))
                                in
                                  fillI (0, oneI);
                                  fillPows (j + 1)
                                end
                            val () = fillPows 0
                            val zTmp = Array.array (r, zeroI)
                            val wStep = powModInf (wBase, IntInf.fromInt mVal, pInf)
                            fun loopQ q =
                              if q >= mVal then ()
                              else
                                let
                                  val inBase = q * s
                                  val outBase = q * rs
                                  fun loopC (c, wC) =
                                    if c >= s then ()
                                    else
                                      let
                                        fun loadI (i, wPow) =
                                          if i >= r then ()
                                          else
                                            (Array.update (zTmp, i,
                                               IntInf.mod (IntInf.* (Array.sub (src, inBase + i * ms + c), wPow), pInf));
                                             loadI (i + 1, IntInf.mod (IntInf.* (wPow, wC), pInf)))
                                        val () = loadI (0, oneI)
                                        fun compJ j =
                                          if j >= r then ()
                                          else
                                            let
                                              val rowOff = j * r
                                              fun sumI (i, acc) =
                                                if i >= r then IntInf.mod (acc, pInf)
                                                else sumI (i + 1, IntInf.+ (acc, IntInf.* (Array.sub (zTmp, i), Array.sub (rPow, rowOff + i))))
                                            in
                                              Array.update (dst, outBase + j * s + c, sumI (0, zeroI));
                                              compJ (j + 1)
                                            end
                                      in
                                        compJ 0;
                                        loopC (c + 1, IntInf.mod (IntInf.* (wC, wStep), pInf))
                                      end
                                in
                                  loopC (0, oneI);
                                  loopQ (q + 1)
                                end
                          in
                            loopQ 0
                          end
                        else
                          let
                            val ms = mVal * s
                            val rs = r * s
                            val wStep = powModInf (wBase, IntInf.fromInt mVal, pInf)
                            fun loopQ q =
                              if q >= mVal then ()
                              else
                                let
                                  val inBase = q * s
                                  val outBase = q * rs
                                  fun loopC (c, wC) =
                                    if c >= s then ()
                                    else
                                      let
                                        val wArr = Array.array (r, oneI)
                                        fun buildW (i, wPow) =
                                          if i >= r then ()
                                          else (Array.update (wArr, i, wPow);
                                                buildW (i + 1, IntInf.mod (IntInf.* (wPow, wC), pInf)))
                                        val () = buildW (0, oneI)
                                        val sliceVec = Vector.tabulate (r, fn i =>
                                          IntInf.mod (IntInf.* (Array.sub (src, inBase + i * ms + c), Array.sub (wArr, i)), pInf))
                                        val outVec = bluesteinPrimeSlice (pInf, wRadix, sliceVec)
                                        fun writeJ j =
                                          if j >= r then ()
                                          else (Array.update (dst, outBase + j * s + c, Vector.sub (outVec, j));
                                                writeJ (j + 1))
                                      in
                                        writeJ 0;
                                        loopC (c + 1, IntInf.mod (IntInf.* (wC, wStep), pInf))
                                      end
                                in
                                  loopC (0, oneI);
                                  loopQ (q + 1)
                                end
                          in
                            loopQ 0
                          end
                    in
                      runStages (rest, r * s, dst, src)
                    end
              val outArr = runStages (factors, 1, bufA, bufB)
            in
              if inverse then
                let
                  val invN = invModInf (nInf, pInf)
                in
                  Vector.tabulate (n, fn i => IntInf.mod (IntInf.* (Array.sub (outArr, i), invN), pInf))
                end
              else
                Array.vector outArr
            end
    end

  (* ---- Convolution Length Selection & 3-Prime Garner CRT ---- *)

  and findConvNttLen (pInf : IntInf.int, outLen : int, ctx : string) : int =
    if outLen <= 1 then 1
    else
      let
        val phi = IntInf.- (pInf, oneI)
        val p2 = nextPow2 outLen
        val maxEl = #maxElements FftError.defaultLimits
      in
        if IntInf.> (IntInf.fromInt outLen, maxEl) then
          FftError.fail (FftError.LimitExceeded, ctx, "convolution output length exceeds maxElements")
        else if IntInf.<= (IntInf.fromInt p2, maxEl) andalso IntInf.rem (phi, IntInf.fromInt p2) = zeroI then
          p2
        else if IntInf.> (IntInf.fromInt outLen, phi) then
          FftError.fail (FftError.SingularModulus, ctx,
            "convolution length " ^ Int.toString outLen ^ " exceeds p - 1")
        else
          let
            val (e2, oddPhi) = tzCountInf phi
            val twoE = IntInf.<< (oneI, Word.fromInt (Int.min (e2, 30)))
            val cap =
              let
                val c1 = IntInf.fromInt (Int.max (64, outLen * 16))
                val c2 = if IntInf.< (c1, maxEl) then c1 else maxEl
              in
                if IntInf.< (c2, phi) then c2 else phi
              end
            val outInf = IntInf.fromInt outLen
            fun bestDivFromFactors (qs : IntInf.int list) : int option =
              let
                fun genOdd (remList, cur, acc) =
                  if IntInf.> (cur, cap) then acc
                  else
                    case remList of
                      [] =>
                        let
                          val minK = IntInf.div (IntInf.+ (outInf, IntInf.- (cur, oneI)), cur)
                          fun findTwoPow (tp, k) =
                            if k > e2 then NONE
                            else if IntInf.>= (tp, minK) then SOME (IntInf.* (cur, tp))
                            else findTwoPow (IntInf.* (tp, twoI), k + 1)
                        in
                          case findTwoPow (oneI, 0) of
                            NONE => acc
                          | SOME cand =>
                              if IntInf.> (cand, cap) then acc
                              else
                                case acc of
                                  NONE => SOME cand
                                | SOME best => SOME (if IntInf.< (cand, best) then cand else best)
                        end
                    | q :: rest =>
                        let
                          fun powLoop (pPow, accCur) =
                            let
                              val prod = IntInf.* (cur, pPow)
                            in
                              if IntInf.> (prod, cap) then accCur
                              else if IntInf.rem (oddPhi, IntInf.* (pPow, oneI)) = zeroI then
                                let
                                  val accNext = genOdd (rest, prod, accCur)
                                in
                                  powLoop (IntInf.* (pPow, q), accNext)
                                end
                              else accCur
                            end
                        in
                          powLoop (oneI, acc)
                        end
              in
                Option.map IntInf.toInt (genOdd (qs, oneI, NONE))
              end
            val qOdd = List.filter (fn q => q <> twoI) (factorDistinctInf phi)
          in
            case bestDivFromFactors qOdd of
              SOME mLen => mLen
            | NONE =>
                FftError.fail (FftError.SingularModulus, ctx,
                  "no NTT-friendly transform length >= " ^ Int.toString outLen
                  ^ " divides p - 1; use Ntt.convolveArbitraryMod")
          end
      end

  and convolveModWord64Internal (modVal as Modulus m, a : Word64.word vector, b : Word64.word vector) : Word64.word vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val ctx = "Ntt.convolveModWord64"
      val (pW, mul, addM, subM, oneD, toDom, fromDom, rootD) = getWord64Ops (modVal, ctx)
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val outLen = la + lb - 1
          val () = checkLimitLen (ctx, outLen)
          val mLen = findConvNttLen (#pInf m, outLen, ctx)
        in
          if outLen = 1 then
            Vector.fromList [fromDom (mul (toDom (Vector.sub (a, 0)), toDom (Vector.sub (b, 0))))]
          else if Int.min (la, lb) <= 8 then
            let
              val aDom = Vector.tabulate (la, fn i => toDom (Vector.sub (a, i)))
              val bDom = Vector.tabulate (lb, fn j => toDom (Vector.sub (b, j)))
              val out = Array.array (outLen, 0w0)
              fun loopI i =
                if i >= la then ()
                else
                  let
                    val ai = Vector.sub (aDom, i)
                    fun loopJ j =
                      if j >= lb then ()
                      else
                        let
                          val idx = i + j
                          val prod = mul (ai, Vector.sub (bDom, j))
                        in
                          Array.update (out, idx, addM (Array.sub (out, idx), prod));
                          loopJ (j + 1)
                        end
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              Vector.tabulate (outLen, fn i => fromDom (Array.sub (out, i)))
            end
          else if isPowerOfTwo mLen then
            let
              val () = checkLimitLen (ctx, mLen)
              val fa = Array.tabulate (mLen, fn i => if i < la then toDom (Vector.sub (a, i)) else 0w0)
              val fb = Array.tabulate (mLen, fn i => if i < lb then toDom (Vector.sub (b, i)) else 0w0)
              val () = nttPow2Array64 (pW, mul, addM, subM, oneD, rootD) (fa, mLen, false)
              val () = nttPow2Array64 (pW, mul, addM, subM, oneD, rootD) (fb, mLen, false)
              fun mulPointwise i =
                if i >= mLen then ()
                else (Array.update (fa, i, mul (Array.sub (fa, i), Array.sub (fb, i))); mulPointwise (i + 1))
              val () = mulPointwise 0
              val () = nttPow2Array64 (pW, mul, addM, subM, oneD, rootD) (fa, mLen, true)
              val pm2 = Word64.- (pW, 0w2)
              val invM = powMod64Domain (mul, oneD) (toDom (Word64.fromInt mLen), pm2)
            in
              Vector.tabulate (outLen, fn i => fromDom (mul (Array.sub (fa, i), invM)))
            end
          else
            let
              val aPad = Vector.tabulate (mLen, fn i => if i < la then Vector.sub (a, i) else 0w0)
              val bPad = Vector.tabulate (mLen, fn i => if i < lb then Vector.sub (b, i) else 0w0)
              val fa = nttWord64Internal (modVal, aPad, false, ctx)
              val fb = nttWord64Internal (modVal, bPad, false, ctx)
              val prodF = Vector.tabulate (mLen, fn i => fromDom (mul (toDom (Vector.sub (fa, i)), toDom (Vector.sub (fb, i)))))
              val inv = nttWord64Internal (modVal, prodF, true, ctx)
            in
              Vector.tabulate (outLen, fn i => Vector.sub (inv, i))
            end
        end
    end

  (* 3-prime CRT constants for (998244353, 2281701377, 2013265921) and backup (469762049, 2281701377, 2013265921) *)
  and makeCrtTriple (m1 : modulus, m2 : modulus, m3 : modulus) =
    let
      val p1 = modulusPrime m1
      val p2 = modulusPrime m2
      val p3 = modulusPrime m3
      val p12 = IntInf.* (p1, p2)
      val p123 = IntInf.* (p12, p3)
      val p123Half = IntInf.div (p123, twoI)
      val p1W = Word64.fromLargeInt p1
      val p2W = Word64.fromLargeInt p2
      val p3W = Word64.fromLargeInt p3
      val inv12W = Word64.fromLargeInt (invModInf (p1, p2))
      val inv12_3W = Word64.fromLargeInt (invModInf (p12, p3))
    in
      {
        m1 = m1, m2 = m2, m3 = m3,
        p1W = p1W, p2W = p2W, p3W = p3W,
        inv12W = inv12W, inv12_3W = inv12_3W,
        p12 = p12, p123 = p123, p123Half = p123Half
      }
    end

  and garnerSigned3 (crt, r1 : Word64.word, r2 : Word64.word, r3 : Word64.word) : IntInf.int =
    let
      val p1W = #p1W crt
      val p2W = #p2W crt
      val p3W = #p3W crt
      val x1 = r1
      val d2 = subMod64 p2W (r2, Word64.mod (x1, p2W))
      val x2 = Word64.mod (Word64.* (d2, #inv12W crt), p2W)
      val x12 = Word64.+ (x1, Word64.* (p1W, x2))
      val d3 = subMod64 p3W (r3, Word64.mod (x12, p3W))
      val x3 = Word64.mod (Word64.* (d3, #inv12_3W crt), p3W)
      val v = IntInf.+ (Word64.toLargeInt x12, IntInf.* (#p12 crt, Word64.toLargeInt x3))
    in
      if IntInf.> (v, #p123Half crt) then IntInf.- (v, #p123 crt) else v
    end

  and convolveExactDirect3 (crt, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val p1 = modulusPrime (#m1 crt)
      val p2 = modulusPrime (#m2 crt)
      val p3 = modulusPrime (#m3 crt)
      val a1 = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, p1))) a
      val b1 = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, p1))) b
      val a2 = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, p2))) a
      val b2 = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, p2))) b
      val a3 = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, p3))) a
      val b3 = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, p3))) b
      val r1 = convolveModWord64Internal (#m1 crt, a1, b1)
      val r2 = convolveModWord64Internal (#m2 crt, a2, b2)
      val r3 = convolveModWord64Internal (#m3 crt, a3, b3)
      val outLen = Vector.length r1
    in
      Vector.tabulate (outLen, fn i =>
        garnerSigned3 (crt, Vector.sub (r1, i), Vector.sub (r2, i), Vector.sub (r3, i)))
    end

  and convolveExactLimbed (crt, a : IntInf.int vector, b : IntInf.int vector,
                           modOpt : IntInf.int option, ctx : string) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val outLen = la + lb - 1
      val mLen = nextPow2 outLen
      val () = checkLimitLen (ctx, mLen)
      val limbShift = 0w24
      val limbMask = IntInf.- (IntInf.<< (oneI, limbShift), oneI)
      fun maxLimbsOf v =
        Vector.foldl (fn (x, acc) =>
          let
            val ax = IntInf.abs x
          in
            if ax = zeroI then acc
            else Int.max (acc, (IntInf.log2 ax) div 24 + 1)
          end) 1 v
      val dA = maxLimbsOf a
      val dB = maxLimbsOf b
      val workElems = IntInf.* (IntInf.fromInt (3 * (dA + dB + 1)), IntInf.fromInt mLen)
      val () =
        if IntInf.> (workElems, #maxElements FftError.defaultLimits) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "limb NTT working buffer size " ^ IntInf.toString workElems ^ " exceeds maxElements")
        else ()
      fun extractLimbs (v, n, dCount, pW) : Word64.word Array.array vector =
        let
          val arrs = Vector.tabulate (dCount, fn _ => Array.array (mLen, 0w0))
          fun fillIdx i =
            if i >= n then ()
            else
              let
                val x = Vector.sub (v, i)
                val neg = IntInf.< (x, zeroI)
                fun unpack (rem, u) =
                  if rem = zeroI orelse u >= dCount then ()
                  else
                    let
                      val digit = Word64.fromInt (IntInf.toInt (IntInf.andb (rem, limbMask)))
                      val signedD = if neg andalso digit <> 0w0 then Word64.- (pW, digit) else digit
                    in
                      Array.update (Vector.sub (arrs, u), i, signedD);
                      unpack (IntInf.~>> (rem, limbShift), u + 1)
                    end
              in
                unpack (IntInf.abs x, 0);
                fillIdx (i + 1)
              end
          val () = fillIdx 0
        in
          arrs
        end
      fun nttLimbVec (pW, rootW, arrs) =
        let
          fun mul (x, y) = Word64.mod (Word64.* (x, y), pW)
          val addM = addMod64 pW
          val subM = subMod64 pW
        in
          Vector.app (fn arr => nttPow2Array64 (pW, mul, addM, subM, 0w1, rootW) (arr, mLen, false)) arrs;
          arrs
        end
      val p1W = #p1W crt
      val p2W = #p2W crt
      val p3W = #p3W crt
      val r1W = Word64.fromLargeInt (primitiveRoot (#m1 crt))
      val r2W = Word64.fromLargeInt (primitiveRoot (#m2 crt))
      val r3W = Word64.fromLargeInt (primitiveRoot (#m3 crt))
      val fA1 = nttLimbVec (p1W, r1W, extractLimbs (a, la, dA, p1W))
      val fB1 = nttLimbVec (p1W, r1W, extractLimbs (b, lb, dB, p1W))
      val fA2 = nttLimbVec (p2W, r2W, extractLimbs (a, la, dA, p2W))
      val fB2 = nttLimbVec (p2W, r2W, extractLimbs (b, lb, dB, p2W))
      val fA3 = nttLimbVec (p3W, r3W, extractLimbs (a, la, dA, p3W))
      val fB3 = nttLimbVec (p3W, r3W, extractLimbs (b, lb, dB, p3W))
      val c1 = Array.array (mLen, 0w0)
      val c2 = Array.array (mLen, 0w0)
      val c3 = Array.array (mLen, 0w0)
      val invM1 = Word64.fromLargeInt (invModInf (IntInf.fromInt mLen, modulusPrime (#m1 crt)))
      val invM2 = Word64.fromLargeInt (invModInf (IntInf.fromInt mLen, modulusPrime (#m2 crt)))
      val invM3 = Word64.fromLargeInt (invModInf (IntInf.fromInt mLen, modulusPrime (#m3 crt)))
      fun mul1 (x, y) = Word64.mod (Word64.* (x, y), p1W)
      fun mul2 (x, y) = Word64.mod (Word64.* (x, y), p2W)
      fun mul3 (x, y) = Word64.mod (Word64.* (x, y), p3W)
      val accOut = Array.array (outLen, zeroI)
      val nDiags = dA + dB - 1
      val base24 = IntInf.<< (oneI, limbShift)
      fun accumDiag (s, powModCur) =
        if s >= nDiags then ()
        else
          let
            val uMin = Int.max (0, s - (dB - 1))
            val uMax = Int.min (dA - 1, s)
            fun zeroBufs k =
              if k >= mLen then ()
              else (Array.update (c1, k, 0w0); Array.update (c2, k, 0w0); Array.update (c3, k, 0w0); zeroBufs (k + 1))
            val () = zeroBufs 0
            fun sumPair u =
              if u > uMax then ()
              else
                let
                  val v = s - u
                  val au1 = Vector.sub (fA1, u)
                  val bv1 = Vector.sub (fB1, v)
                  val au2 = Vector.sub (fA2, u)
                  val bv2 = Vector.sub (fB2, v)
                  val au3 = Vector.sub (fA3, u)
                  val bv3 = Vector.sub (fB3, v)
                  fun pt k =
                    if k >= mLen then ()
                    else
                      (Array.update (c1, k, addMod64 p1W (Array.sub (c1, k), mul1 (Array.sub (au1, k), Array.sub (bv1, k))));
                       Array.update (c2, k, addMod64 p2W (Array.sub (c2, k), mul2 (Array.sub (au2, k), Array.sub (bv2, k))));
                       Array.update (c3, k, addMod64 p3W (Array.sub (c3, k), mul3 (Array.sub (au3, k), Array.sub (bv3, k))));
                       pt (k + 1))
                in
                  pt 0;
                  sumPair (u + 1)
                end
            val () = sumPair uMin
            val () = nttPow2Array64 (p1W, mul1, addMod64 p1W, subMod64 p1W, 0w1, r1W) (c1, mLen, true)
            val () = nttPow2Array64 (p2W, mul2, addMod64 p2W, subMod64 p2W, 0w1, r2W) (c2, mLen, true)
            val () = nttPow2Array64 (p3W, mul3, addMod64 p3W, subMod64 p3W, 0w1, r3W) (c3, mLen, true)
            val shiftW = Word.fromInt (24 * s)
            val nextPow =
              case modOpt of
                NONE => zeroI
              | SOME mVal => IntInf.mod (IntInf.* (powModCur, base24), mVal)
            fun writeOut r =
              if r >= outLen then ()
              else
                let
                  val v1 = mul1 (Array.sub (c1, r), invM1)
                  val v2 = mul2 (Array.sub (c2, r), invM2)
                  val v3 = mul3 (Array.sub (c3, r), invM3)
                  val coeff = garnerSigned3 (crt, v1, v2, v3)
                in
                  case modOpt of
                    NONE =>
                      if coeff <> zeroI then
                        Array.update (accOut, r, IntInf.+ (Array.sub (accOut, r), IntInf.<< (coeff, shiftW)))
                      else ()
                  | SOME mVal =>
                      if coeff <> zeroI then
                        let
                          val term = IntInf.* (coeff, powModCur)
                        in
                          Array.update (accOut, r, IntInf.mod (IntInf.+ (Array.sub (accOut, r), term), mVal))
                        end
                      else ();
                  writeOut (r + 1)
                end
          in
            writeOut 0;
            accumDiag (s + 1, nextPow)
          end
      val initPow = case modOpt of NONE => zeroI | SOME mVal => IntInf.mod (oneI, mVal)
      val () = accumDiag (0, initPow)
    in
      Array.vector accOut
    end

  and convolveExactWithModOpt (a : IntInf.int vector, b : IntInf.int vector,
                               modOpt : IntInf.int option, ctx : string) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val outLen = la + lb - 1
          val () = checkLimitLen (ctx, outLen)
          val mLen = nextPow2 outLen
          val () = checkLimitLen (ctx, mLen)
        in
          if mLen > 67108864 then
            FftError.fail (FftError.LimitExceeded, ctx,
              "NTT convolution size " ^ Int.toString mLen ^ " exceeds maximum supported power of 2 (2^26)")
          else if Int.min (la, lb) <= 16 then
            let
              val out = Array.array (outLen, zeroI)
              fun loopI i =
                if i >= la then ()
                else
                  let
                    val ai = Vector.sub (a, i)
                    fun loopJ j =
                      if j >= lb then ()
                      else
                        let
                          val idx = i + j
                        in
                          Array.update (out, idx, IntInf.+ (Array.sub (out, idx), IntInf.* (ai, Vector.sub (b, j))));
                          loopJ (j + 1)
                        end
                  in
                    loopJ 0;
                    loopI (i + 1)
                  end
              val () = loopI 0
            in
              case modOpt of
                NONE => Array.vector out
              | SOME mVal => Vector.tabulate (outLen, fn i => IntInf.mod (Array.sub (out, i), mVal))
            end
          else
            let
              val crt =
                if mLen <= 8388608 then makeCrtTriple (prime998244353, prime2281701377, prime2013265921)
                else makeCrtTriple (prime469762049, prime2281701377, prime2013265921)
              fun maxAbsOf v =
                Vector.foldl (fn (x, acc) =>
                  let val ax = IntInf.abs x in if IntInf.> (ax, acc) then ax else acc end) zeroI v
              val maxA = maxAbsOf a
              val maxB = maxAbsOf b
              val kMin = IntInf.fromInt (Int.min (la, lb))
              val bound = IntInf.* (twoI, IntInf.* (kMin, IntInf.* (maxA, maxB)))
              val raw =
                if IntInf.< (bound, #p123 crt) then convolveExactDirect3 (crt, a, b)
                else convolveExactLimbed (crt, a, b, modOpt, ctx)
            in
              case modOpt of
                NONE => raw
              | SOME mVal => Vector.map (fn x => IntInf.mod (x, mVal)) raw
            end
        end
    end

  and convolveArbitraryModInternal (modVal : IntInf.int) (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val ctx = "Ntt.convolveArbitraryMod"
    in
      if IntInf.<= (modVal, zeroI) then
        FftError.fail (FftError.SingularModulus, ctx,
          "modulus must be >= 1, got " ^ IntInf.toString modVal)
      else if Vector.length a = 0 orelse Vector.length b = 0 then
        Vector.fromList []
      else if modVal = oneI then
        let
          val outLen = Vector.length a + Vector.length b - 1
          val () = checkLimitLen (ctx, outLen)
        in
          Vector.tabulate (outLen, fn _ => zeroI)
        end
      else
        let
          val aRed = Vector.map (fn x => IntInf.mod (x, modVal)) a
          val bRed = Vector.map (fn x => IntInf.mod (x, modVal)) b
        in
          convolveExactWithModOpt (aRed, bRed, SOME modVal, ctx)
        end
    end

  (* ---- Public API ---- *)

  fun nttWord64 (m : modulus) (v : Word64.word vector) : Word64.word vector =
    nttWord64Internal (m, v, false, "Ntt.nttWord64")

  fun inttWord64 (m : modulus) (v : Word64.word vector) : Word64.word vector =
    nttWord64Internal (m, v, true, "Ntt.inttWord64")

  fun convolveModWord64 (m : modulus) (a : Word64.word vector, b : Word64.word vector) : Word64.word vector =
    convolveModWord64Internal (m, a, b)

  fun ntt (m : modulus) (v : IntInf.int vector) : IntInf.int vector =
    nttIntInfInternal (m, v, false, "Ntt.ntt")

  fun intt (m : modulus) (v : IntInf.int vector) : IntInf.int vector =
    nttIntInfInternal (m, v, true, "Ntt.intt")

  fun convolveMod (modVal as Modulus m) (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val ctx = "Ntt.convolveMod"
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val pInf = #pInf m
        in
          case #p64 m of
            SOME _ =>
              let
                val aW = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, pInf))) a
                val bW = Vector.map (fn x => Word64.fromLargeInt (IntInf.mod (x, pInf))) b
                val outW = convolveModWord64Internal (modVal, aW, bW)
              in
                Vector.map Word64.toLargeInt outW
              end
          | NONE =>
              let
                val outLen = la + lb - 1
                val () = checkLimitLen (ctx, outLen)
                val mLen = findConvNttLen (pInf, outLen, ctx)
              in
                if outLen = 1 then
                  Vector.fromList [IntInf.mod (IntInf.* (Vector.sub (a, 0), Vector.sub (b, 0)), pInf)]
                else if Int.min (la, lb) <= 8 then
                  let
                    val out = Array.array (outLen, zeroI)
                    fun loopI i =
                      if i >= la then ()
                      else
                        let
                          val ai = IntInf.mod (Vector.sub (a, i), pInf)
                          fun loopJ j =
                            if j >= lb then ()
                            else
                              let
                                val idx = i + j
                                val term = IntInf.* (ai, IntInf.mod (Vector.sub (b, j), pInf))
                              in
                                Array.update (out, idx, IntInf.mod (IntInf.+ (Array.sub (out, idx), term), pInf));
                                loopJ (j + 1)
                              end
                        in
                          loopJ 0;
                          loopI (i + 1)
                        end
                    val () = loopI 0
                  in
                    Array.vector out
                  end
                else
                  let
                    val aPad = Vector.tabulate (mLen, fn i => if i < la then IntInf.mod (Vector.sub (a, i), pInf) else zeroI)
                    val bPad = Vector.tabulate (mLen, fn i => if i < lb then IntInf.mod (Vector.sub (b, i), pInf) else zeroI)
                    val fa = nttIntInfInternal (modVal, aPad, false, ctx)
                    val fb = nttIntInfInternal (modVal, bPad, false, ctx)
                    val prodF = Vector.tabulate (mLen, fn i => IntInf.mod (IntInf.* (Vector.sub (fa, i), Vector.sub (fb, i)), pInf))
                    val inv = nttIntInfInternal (modVal, prodF, true, ctx)
                  in
                    Vector.tabulate (outLen, fn i => Vector.sub (inv, i))
                  end
              end
        end
    end

  fun convolveExact (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    convolveExactWithModOpt (a, b, NONE, "Ntt.convolveExact")

  fun convolveArbitraryMod (modVal : IntInf.int) (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    convolveArbitraryModInternal modVal (a, b)
end
