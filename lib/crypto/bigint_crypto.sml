(* BigIntCrypto: modular arithmetic, OS2IP/I2OSP, Tonelli-Shanks modSqrt,
   and Miller-Rabin prime generation over GMP IntInf (docs/plans/lib/pki.md, M3).

   Implements: BIGINT_CRYPTO *)
structure BigIntCrypto :> BIGINT_CRYPTO =
struct
  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val i3 = IntInf.fromInt 3
  val i4 = IntInf.fromInt 4

  fun bitLength (n : IntInf.int) : int =
    if IntInf.<= (n, i0) then 0 else IntInf.log2 n + 1

  fun byteLength (n : IntInf.int) : int = (bitLength n + 7) div 8

  fun os2ip (bv : Word8Vector.vector) : IntInf.int =
    Word8Vector.foldl (fn (b, acc) => IntInf.+ (IntInf.<< (acc, 0w8), IntInf.fromInt (Word8.toInt b))) i0 bv

  fun i2osp (x : IntInf.int, len : int) : Word8Vector.vector =
    if len < 0 orelse IntInf.< (x, i0) then raise Overflow
    else if len = 0 then (if x = i0 then Word8Vector.fromList [] else raise Overflow)
    else if bitLength x > len * 8 then raise Overflow
    else
      let
        val arr = Word8Array.array (len, 0w0)
        fun lp (i, v) =
          if i < 0 then Word8Array.vector arr
          else
            (Word8Array.update (arr, i, Word8.fromInt (IntInf.toInt (IntInf.andb (v, IntInf.fromInt 255))));
             lp (i - 1, IntInf.~>> (v, 0w8)))
      in lp (len - 1, x) end

  fun os2ipLE (bv : Word8Vector.vector) : IntInf.int =
    let
      val n = Word8Vector.length bv
      fun lp (i, acc) =
        if i < 0 then acc
        else lp (i - 1, IntInf.+ (IntInf.<< (acc, 0w8), IntInf.fromInt (Word8.toInt (Word8Vector.sub (bv, i)))))
    in lp (n - 1, i0) end

  fun i2ospLE (x : IntInf.int, len : int) : Word8Vector.vector =
    if len < 0 orelse IntInf.< (x, i0) then raise Overflow
    else if bitLength x > len * 8 then raise Overflow
    else
      let
        val arr = Word8Array.array (len, 0w0)
        fun lp (i, v) =
          if i = len then Word8Array.vector arr
          else
            (Word8Array.update (arr, i, Word8.fromInt (IntInf.toInt (IntInf.andb (v, IntInf.fromInt 255))));
             lp (i + 1, IntInf.~>> (v, 0w8)))
      in lp (0, x) end

  fun gcd (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun lp (x, y) = if y = i0 then x else lp (y, IntInf.mod (x, y))
    in lp (IntInf.abs a, IntInf.abs b) end

  fun modPow (base : IntInf.int, exp : IntInf.int, modulus : IntInf.int) : IntInf.int =
    if IntInf.<= (modulus, i0) orelse IntInf.< (exp, i0) then raise Domain
    else if modulus = i1 then i0
    else
      let
        fun lp (b, e, acc) =
          if e = i0 then acc
          else
            let
              val acc' = if IntInf.andb (e, i1) <> i0 then IntInf.mod (IntInf.* (acc, b), modulus) else acc
              val b' = IntInf.mod (IntInf.* (b, b), modulus)
            in lp (b', IntInf.~>> (e, 0w1), acc') end
      in lp (IntInf.mod (base, modulus), exp, i1) end

  fun modInv (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    if IntInf.<= (m, i0) then NONE
    else
      let
        fun egcd (oldR, r, oldS, s) =
          if r = i0 then (oldR, oldS)
          else
            let val q = IntInf.div (oldR, r)
            in egcd (r, IntInf.- (oldR, IntInf.* (q, r)), s, IntInf.- (oldS, IntInf.* (q, s))) end
        val (g, x) = egcd (IntInf.mod (a, m), m, i1, i0)
      in if g = i1 then SOME (IntInf.mod (x, m)) else NONE end

  fun modSqrt (a0 : IntInf.int, p : IntInf.int) : IntInf.int option =
    if IntInf.<= (p, i0) then raise Domain
    else if p = i2 then SOME (IntInf.mod (a0, p))
    else if IntInf.andb (p, i1) = i0 then raise Domain
    else
      let
        val a = IntInf.mod (a0, p)
      in
        if a = i0 then SOME i0
        else if modPow (a, IntInf.~>> (IntInf.- (p, i1), 0w1), p) <> i1 then NONE
        else if IntInf.mod (p, i4) = i3 then
          (* Fast path for p = 3 (mod 4), including P-256, P-384, P-521, secp256k1, Curve448! *)
          let val r = modPow (a, IntInf.~>> (IntInf.+ (p, i1), 0w2), p)
          in if IntInf.mod (IntInf.* (r, r), p) = a then SOME r else NONE end
        else
          (* General Tonelli-Shanks (e.g. Curve25519 p = 5 (mod 8)) *)
          let
            fun factor2 (q, s) =
              if IntInf.andb (q, i1) = i0 then factor2 (IntInf.~>> (q, 0w1), s + 1)
              else (q, s)
            val (q, s0) = factor2 (IntInf.- (p, i1), 0)
            val expHalf = IntInf.~>> (IntInf.- (p, i1), 0w1)
            val pm1 = IntInf.- (p, i1)
            fun findNonRes z =
              if IntInf.>= (z, p) then NONE
              else if modPow (z, expHalf, p) = pm1 then SOME z
              else findNonRes (IntInf.+ (z, i1))
          in
            case findNonRes i2 of
              NONE => NONE
            | SOME z =>
                let
                  val c0 = modPow (z, q, p)
                  val r0 = modPow (a, IntInf.~>> (IntInf.+ (q, i1), 0w1), p)
                  val t0 = modPow (a, q, p)
                  fun lp (m, c, t, r) =
                    if t = i1 then
                      if IntInf.mod (IntInf.* (r, r), p) = a then SOME r else NONE
                    else
                      let
                        fun findI (i, cur) =
                          if i >= m then NONE
                          else if cur = i1 then SOME i
                          else findI (i + 1, IntInf.mod (IntInf.* (cur, cur), p))
                      in
                        case findI (1, IntInf.mod (IntInf.* (t, t), p)) of
                          NONE => NONE
                        | SOME i =>
                            let
                              val b = modPow (c, IntInf.<< (i1, Word.fromInt (m - i - 1)), p)
                              val b2 = IntInf.mod (IntInf.* (b, b), p)
                            in
                              lp (i, b2, IntInf.mod (IntInf.* (t, b2), p), IntInf.mod (IntInf.* (r, b), p))
                            end
                      end
                in lp (s0, c0, t0, r0) end
          end
      end

  val smallPrimes : IntInf.int list = List.map IntInf.fromInt [
    2,3,5,7,11,13,17,19,23,29,31,37,41,43,47,53,59,61,67,71,73,79,83,89,97,
    101,103,107,109,113,127,131,137,139,149,151,157,163,167,173,179,181,191,193,197,199,
    211,223,227,229,233,239,241,251,257,263,269,271,277,281,283,293,307,311,313,317,331,
    337,347,349,353,359,367,373,379,383,389,397,401,409,419,421,431,433,439,443,449,457,
    461,463,467,479,487,491,499,503,509,521,523,541]

  val detMrBases : IntInf.int list = List.map IntInf.fromInt [2, 3, 5, 7]

  fun mrWitness (n : IntInf.int, d : IntInf.int, s : int, a : IntInf.int) : bool =
    let
      val nm1 = IntInf.- (n, i1)
      val x0 = modPow (a, d, n)
    in
      if x0 = i1 orelse x0 = nm1 then true
      else
        let
          fun sq (r, x) =
            if r >= s then false
            else
              let val x' = IntInf.mod (IntInf.* (x, x), n)
              in if x' = nm1 then true else if x' = i1 then false else sq (r + 1, x') end
        in sq (1, x0) end
    end

  fun isProbablePrime (rng : CryptoRandom.source) {n : IntInf.int, rounds : int} : bool =
    if IntInf.< (n, i2) then false
    else if List.exists (fn p => n = p) smallPrimes then true
    else if List.exists (fn p => IntInf.mod (n, p) = i0) smallPrimes then false
    else
      let
        val nm1 = IntInf.- (n, i1)
        val nm2 = IntInf.- (n, i2)
        fun factor2 (d, s) =
          if IntInf.andb (d, i1) = i0 then factor2 (IntInf.~>> (d, 0w1), s + 1)
          else (d, s)
        val (d, s) = factor2 (nm1, 0)
        fun runRand k =
          if k <= 0 then true
          else
            let val a = CryptoRandom.intInfRange rng (i2, nm2)
            in if mrWitness (n, d, s, a) then runRand (k - 1) else false end
        fun runDet ([], rem) = runRand rem
          | runDet (_, 0) = true
          | runDet (b :: bs, rem) =
              if IntInf.>= (b, nm1) then runRand rem
              else if mrWitness (n, d, s, b) then runDet (bs, rem - 1)
              else false
      in runDet (detMrBases, Int.max (1, rounds)) end

  fun generatePrime (rng : CryptoRandom.source) (bits : int) : IntInf.int =
    if bits < 16 then raise Domain
    else
      let
        val nBytes = (bits + 7) div 8
        val excess = nBytes * 8 - bits
        val topMask = Word8.>> (0wxFF, Word.fromInt excess)
        val topBit = Word8.>> (0wx80, Word.fromInt excess)
        val secondBit =
          if excess < 7 then (0, Word8.>> (0wx40, Word.fromInt excess))
          else (1, 0wx80)
        fun tryOne () =
          let
            val raw = CryptoRandom.bytes rng nBytes
            val arr = Word8Array.tabulate (nBytes, fn i => Word8Vector.sub (raw, i))
            val b0 = Word8.orb (Word8.andb (Word8Array.sub (arr, 0), topMask), topBit)
            val () = Word8Array.update (arr, 0, b0)
            val (idx2, bit2) = secondBit
            val () = Word8Array.update (arr, idx2, Word8.orb (Word8Array.sub (arr, idx2), bit2))
            val () = Word8Array.update (arr, nBytes - 1, Word8.orb (Word8Array.sub (arr, nBytes - 1), 0w1))
            val cand = os2ip (Word8Array.vector arr)
          in
            if isProbablePrime rng {n = cand, rounds = 24} then cand
            else tryOne ()
          end
      in tryOne () end
end
