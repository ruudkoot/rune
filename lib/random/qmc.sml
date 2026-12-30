(* Pure immutable quasi-Monte Carlo (QMC) low-discrepancy sequences (Sobol with
   Joe-Kuo 2010 direction numbers, Halton, Faure, Niederreiter base-2), digital
   shift and Owen/Matousek linear matrix scrambling, and Latin Hypercube
   sampling. Zero global mutable state, zero ref cells. *)

(* Implements: QMC *)
structure Qmc :> QMC =
struct
  datatype sequence =
      Sobol
    | Halton
    | Faure
    | Niederreiter

  datatype scrambling =
      Unscrambled
    | DigitalShift of Random.gen
    | OwenScramble of Random.gen

  datatype base2_kind = KindSobol | KindNiederreiter

  datatype prime_scramble =
      PUnscrambled
    | PDigitalShift of RealVector.vector
    | POwen of Word64.word vector

  datatype impl =
      Base2Net of {
        kind : base2_kind,
        dirs : Word64.word vector vector,
        shifts : Word64.word vector,
        curX : Word64.word vector
      }
    | HaltonSeq of {
        primes : int vector,
        maxDigits : int vector,
        scramble : prime_scramble
      }
    | FaureSeq of {
        base : int,
        maxDigits : int,
        pascal : int vector vector,
        scramble : prime_scramble
      }

  type state = {
    dim : int,
    idx : int,
    impl : impl
  }

  (* ---- Constants and bit utilities ---- *)

  val bits53 : int = 53
  val invTwo53 : real = 1.0 / 9007199254740992.0
  val maxSobolDim : int = 1111

  fun bits53ToReal (x : Word64.word) : real =
    let
      val high = Word64.toInt (Word64.>> (x, 0w26))
      val low = Word64.toInt (Word64.andb (x, 0wx3FFFFFF))
    in
      (Real.fromInt high * 67108864.0 + Real.fromInt low) * invTwo53
    end

  fun bitCount64 (w : Word64.word) : int =
    let
      val w = Word64.- (w, Word64.andb (Word64.>> (w, 0w1), 0wx5555555555555555))
      val w = Word64.+ (Word64.andb (w, 0wx3333333333333333),
                        Word64.andb (Word64.>> (w, 0w2), 0wx3333333333333333))
      val w = Word64.andb (Word64.+ (w, Word64.>> (w, 0w4)), 0wx0F0F0F0F0F0F0F0F)
    in
      Word64.toInt (Word64.>> (Word64.* (w, 0wx0101010101010101), 0w56))
    end

  fun parity64 (w : Word64.word) : bool =
    (bitCount64 w mod 2) = 1

  fun mul64hi (a : Word64.word, b : Word64.word) : Word64.word =
    let
      val mask = 0wxFFFFFFFF : Word64.word
      val (ah, al) = (Word64.>> (a, 0w32), Word64.andb (a, mask))
      val (bh, bl) = (Word64.>> (b, 0w32), Word64.andb (b, mask))
      val ll = Word64.* (al, bl)
      val lh = Word64.* (al, bh)
      val hl = Word64.* (ah, bl)
      val hh = Word64.* (ah, bh)
      val cross = Word64.+ (Word64.+ (Word64.>> (ll, 0w32), Word64.andb (lh, mask)), hl)
    in
      Word64.+ (Word64.+ (hh, Word64.>> (lh, 0w32)), Word64.>> (cross, 0w32))
    end

  fun grayCode (n : int) : Word64.word =
    let val w = Word64.fromInt n
    in Word64.xorb (w, Word64.>> (w, 0w1)) end

  fun ctzPositive (n : int) : int =
    let
      fun go (w, c) =
        if Word64.andb (w, 0w1) = 0w1 then c
        else go (Word64.>> (w, 0w1), c + 1)
    in
      go (Word64.fromInt n, 0)
    end

  (* ---- Prime generation (Sieve of Eratosthenes) ---- *)

  fun isPrimeSmall (n : int) : bool =
    if n < 2 then false
    else if n = 2 then true
    else if n mod 2 = 0 then false
    else
      let
        fun check d =
          if d * d > n then true
          else if n mod d = 0 then false
          else check (d + 2)
      in
        check 3
      end

  fun nextPrimeAtLeast (n : int) : int =
    let
      val start = if n <= 2 then 2 else if n mod 2 = 0 then n + 1 else n
      fun go k = if isPrimeSmall k then k else go (k + 2)
    in
      if start = 2 then 2 else go start
    end

  fun firstNPrimes (count : int) : int vector =
    if count <= 0 then Vector.fromList []
    else if count <= 6 then
      let val small = Vector.fromList [2, 3, 5, 7, 11, 13]
      in Vector.tabulate (count, fn i => Vector.sub (small, i)) end
    else
      let
        val dc = Real.fromInt count
        val lnD = Math.ln dc
        val bound = Real.ceil (dc * (lnD + Math.ln lnD)) + 16
        val limit = if bound < 32 then 32 else bound
        val isComp = Array.array (limit + 1, false)
        fun markFrom (step, j) =
          if j > limit then ()
          else (Array.update (isComp, j, true); markFrom (step, j + step))
        fun sieve p =
          if p * p > limit then ()
          else
            (if not (Array.sub (isComp, p)) then markFrom (p, p * p) else ();
             sieve (p + 1))
        val () = sieve 2
        val out = Array.array (count, 2)
        fun collect (p, k) =
          if k >= count then Array.vector out
          else if p > limit then
            (* Fallback extension if bound was somehow tight. *)
            let
              fun extend (cand, k') =
                if k' >= count then Array.vector out
                else if isPrimeSmall cand then (Array.update (out, k', cand); extend (cand + 2, k' + 1))
                else extend (cand + 2, k')
            in
              extend (if limit mod 2 = 0 then limit + 1 else limit + 2, k)
            end
          else if not (Array.sub (isComp, p)) then
            (Array.update (out, k, p); collect (p + 1, k + 1))
          else collect (p + 1, k)
      in
        collect (2, 0)
      end

  fun digitsForBase (p : int) : int =
    let
      val r = Real.ceil (64.0 / (Math.ln (Real.fromInt p) / Math.ln 2.0)) + 2
    in
      if r < 8 then 8 else r
    end

  (* ---- Joe-Kuo (2010) new-joe-kuo-6.21201 Sobol table (1,111 dimensions) ---- *)

  (* Compact base64 bit-stream for Sobol dimensions 2..1111 (verified bit-for-bit
     against SciPy scipy.stats.qmc.Sobol / Joe-Kuo new-joe-kuo-6.21201).
     Each row encodes: s (4 bits), a (s-1 bits), and for k = 2..s: (m_k - 1)/2 (k-1 bits). *)
  val sobolJoeKuoB64 : string =
    String.concat [
      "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",
      "MX"
    ]

  fun b64Val (c : char) : int =
    let val o0 = Char.ord c
    in
      if o0 >= 65 andalso o0 <= 90 then o0 - 65
      else if o0 >= 97 andalso o0 <= 122 then o0 - 97 + 26
      else if o0 >= 48 andalso o0 <= 57 then o0 - 48 + 52
      else if c = #"+" then 62
      else 63
    end

  fun readBitsB64 (bitPos : int, nBits : int) : Word64.word * int =
    let
      fun go (pos, rem, acc) =
        if rem = 0 then (acc, pos)
        else
          let
            val chIdx = pos div 6
            val inCh = 5 - (pos mod 6)
            val v = b64Val (String.sub (sobolJoeKuoB64, chIdx))
            val b = Word64.andb (Word64.>> (Word64.fromInt v, Word.fromInt inCh), 0w1)
          in
            go (pos + 1, rem - 1, Word64.orb (Word64.<< (acc, 0w1), b))
          end
    in
      go (bitPos, nBits, 0w0)
    end

  fun buildSobolDirs (d : int) : Word64.word vector vector =
    let
      val dir0 = Vector.tabulate (bits53, fn k => Word64.<< (0w1, Word.fromInt (bits53 - 1 - k)))
      val out = Array.array (d, dir0)
      fun buildDim (j, bitPos) =
        if j >= d then Array.vector out
        else
          let
            val (sW, pos1) = readBitsB64 (bitPos, 4)
            val s = Word64.toInt sW
            val (aW, pos2) = if s > 1 then readBitsB64 (pos1, s - 1) else (0w0, pos1)
            val mArr = Array.array (bits53, 0w0 : Word64.word)
            val () = Array.update (mArr, 0, 0w1)
            fun readInitM (k, pos) =
              if k >= s then pos
              else
                let
                  val (halfM, pos') = readBitsB64 (pos, k)
                  val mk = Word64.orb (Word64.<< (halfM, 0w1), 0w1)
                in
                  Array.update (mArr, k, mk);
                  readInitM (k + 1, pos')
                end
            val pos3 = readInitM (1, pos2)
            fun fillRec i =
              if i >= bits53 then ()
              else
                let
                  val mPrevS = Array.sub (mArr, i - s)
                  val v0 = Word64.xorb (mPrevS, Word64.<< (mPrevS, Word.fromInt s))
                  fun sumTerms (r, acc) =
                    if r >= s then acc
                    else
                      let
                        val aBit = Word64.andb (Word64.>> (aW, Word.fromInt (s - 1 - r)), 0w1)
                        val acc' =
                          if aBit = 0w1 then
                            Word64.xorb (acc, Word64.<< (Array.sub (mArr, i - r), Word.fromInt r))
                          else acc
                      in
                        sumTerms (r + 1, acc')
                      end
                in
                  Array.update (mArr, i, sumTerms (1, v0));
                  fillRec (i + 1)
                end
            val () = fillRec s
            val vVec = Vector.tabulate (bits53, fn i => Word64.<< (Array.sub (mArr, i), Word.fromInt (bits53 - 1 - i)))
            val () = Array.update (out, j, vVec)
          in
            buildDim (j + 1, pos3)
          end
    in
      buildDim (1, 0)
    end

  (* ---- Niederreiter base-2 over irreducible polynomials in GF(2)[x] ---- *)

  fun polyDeg64 (p : Word64.word) : int =
    let
      fun go (w, d) = if w <= 0w1 then d else go (Word64.>> (w, 0w1), d + 1)
    in
      if p = 0w0 then ~1 else go (p, 0)
    end

  fun polyMulGf2 (a : Word64.word, b : Word64.word) : Word64.word =
    let
      fun go (aa, bb, acc) =
        if bb = 0w0 then acc
        else
          let val acc' = if Word64.andb (bb, 0w1) = 0w1 then Word64.xorb (acc, aa) else acc
          in go (Word64.<< (aa, 0w1), Word64.>> (bb, 0w1), acc') end
    in
      go (a, b, 0w0)
    end

  fun polyModGf2 (a : Word64.word, b : Word64.word) : Word64.word =
    let
      val db = polyDeg64 b
      fun go cur =
        let val dc = polyDeg64 cur
        in
          if dc < db then cur
          else go (Word64.xorb (cur, Word64.<< (b, Word.fromInt (dc - db))))
        end
    in
      go a
    end

  fun polyGcdGf2 (a : Word64.word, b : Word64.word) : Word64.word =
    if b = 0w0 then a else polyGcdGf2 (b, polyModGf2 (a, b))

  fun distinctPrimeFactors (n : int) : int list =
    let
      fun go (rem, f, acc) =
        if f * f > rem then if rem > 1 then rem :: acc else acc
        else if rem mod f = 0 then
          let
            fun divOut x = if x mod f = 0 then divOut (x div f) else x
          in
            go (divOut rem, f + 1, f :: acc)
          end
        else go (rem, f + 1, acc)
    in
      go (n, 2, [])
    end

  fun isIrredGf2 (p : Word64.word) : bool =
    let
      val e = polyDeg64 p
    in
      if e = 1 then true
      else if Word64.andb (p, 0w1) = 0w0 then false
      else
        let
          fun xPow2kMod k =
            let
              fun sq (0, cur) = cur
                | sq (rem, cur) = sq (rem - 1, polyModGf2 (polyMulGf2 (cur, cur), p))
            in
              sq (k, 0w2)
            end
          val pfs = distinctPrimeFactors e
          fun checkFactors [] = xPow2kMod e = 0w2
            | checkFactors (q :: rest) =
                if polyGcdGf2 (Word64.xorb (xPow2kMod (e div q), 0w2), p) <> 0w1 then false
                else checkFactors rest
        in
          checkFactors pfs
        end
    end

  fun firstNIrredsGf2 (count : int) : Word64.word vector =
    let
      val out = Array.array (count, 0w2 : Word64.word)
      fun scanDeg (deg, k) =
        if k >= count then Array.vector out
        else
          let
            val lo = Word64.<< (0w1, Word.fromInt deg)
            val hi = Word64.<< (0w1, Word.fromInt (deg + 1))
            fun scanPoly (c, k') =
              if k' >= count orelse c >= hi then k'
              else if isIrredGf2 c then
                (Array.update (out, k', c); scanPoly (Word64.+ (c, 0w1), k' + 1))
              else scanPoly (Word64.+ (c, 0w1), k')
            val kNext = scanPoly (lo, k)
          in
            scanDeg (deg + 1, kNext)
          end
    in
      scanDeg (1, 0)
    end

  (* Multiply GF(2) polynomial (bool array of deg dB) by p(x) (Word64.word of deg e). *)
  fun mulBoolPolyByW64 (b : bool array, dB : int, p : Word64.word, e : int) : bool array =
    let
      val out = Array.array (dB + e + 1, false)
      fun outer i =
        if i > dB then out
        else
          (if Array.sub (b, i) then
             let
               fun inner j =
                 if j > e then ()
                 else
                   (if Word64.andb (Word64.>> (p, Word.fromInt j), 0w1) = 0w1 then
                      Array.update (out, i + j, not (Array.sub (out, i + j)))
                    else ();
                    inner (j + 1))
             in
               inner 0
             end
           else ();
           outer (i + 1))
    in
      outer 0
    end

  fun buildNiederreiterDirs (d : int) : Word64.word vector vector =
    let
      val irreds = firstNIrredsGf2 d
      fun buildOne j =
        let
          val p = Vector.sub (irreds, j)
          val e = polyDeg64 p
          val cols = Array.array (bits53, 0w0 : Word64.word)
          val a = Array.array (bits53 + 1, false)
          fun clearA i = if i > bits53 then () else (Array.update (a, i, false); clearA (i + 1))
          fun rowLoop (r, curQ, bArr) =
            if r >= bits53 then Array.vector cols
            else
              let
                val q = (r div e) + 1
                val u = r mod e
                val (curQ', bArr') =
                  if q = curQ then (curQ, bArr)
                  else (q, mulBoolPolyByW64 (bArr, curQ * e, p, e))
                val degB = q * e
                val () = clearA 0
                val startK = degB - u
                val () =
                  if startK <= bits53 then
                    let
                      val () = Array.update (a, startK, true)
                      fun fillK k =
                        if k > bits53 then ()
                        else
                          let
                            val lim = if degB < k - 1 then degB else k - 1
                            fun sumT (t, acc) =
                              if t > lim then acc
                              else
                                let
                                  val acc' =
                                    if Array.sub (bArr', degB - t) andalso Array.sub (a, k - t) then
                                      not acc
                                    else acc
                                in
                                  sumT (t + 1, acc')
                                end
                          in
                            Array.update (a, k, sumT (1, false));
                            fillK (k + 1)
                          end
                    in
                      fillK (startK + 1)
                    end
                  else ()
                val bitVal = Word64.<< (0w1, Word.fromInt (bits53 - 1 - r))
                fun setCols col =
                  if col >= bits53 then ()
                  else
                    (if Array.sub (a, col + 1) then
                       Array.update (cols, col, Word64.orb (Array.sub (cols, col), bitVal))
                     else ();
                     setCols (col + 1))
                val () = setCols 0
              in
                rowLoop (r + 1, curQ', bArr')
              end
          val onePoly = Array.fromList [true]
        in
          rowLoop (0, 0, onePoly)
        end
    in
      Vector.tabulate (d, buildOne)
    end

  (* ---- Matousek Linear Matrix Scrambling (LMS) + Digital Shift for base-2 nets ---- *)

  fun lmsScrambleDim (dirCol : Word64.word vector, rng : Random.gen)
      : Word64.word vector * Word64.word * Random.gen =
    let
      val masks = Array.array (bits53, 0w0 : Word64.word)
      fun buildMasks (r, g) =
        if r >= bits53 then g
        else
          let
            val (w, g') = Random.word64 g
            val diagBit = Word64.<< (0w1, Word.fromInt (bits53 - 1 - r))
            val upperMask =
              if r = 0 then 0w0
              else Word64.<< (Word64.- (Word64.<< (0w1, Word.fromInt r), 0w1),
                              Word.fromInt (bits53 - r))
            val rowMask = Word64.orb (diagBit, Word64.andb (w, upperMask))
          in
            Array.update (masks, r, rowMask);
            buildMasks (r + 1, g')
          end
      val g1 = buildMasks (0, rng)
      val (shiftRaw, g2) = Random.word64 g1
      val shift = Word64.>> (shiftRaw, 0w11)
      fun scrambleCol v =
        let
          fun rowLoop (r, acc) =
            if r >= bits53 then acc
            else
              let
                val acc' =
                  if parity64 (Word64.andb (Array.sub (masks, r), v)) then
                    Word64.orb (acc, Word64.<< (0w1, Word.fromInt (bits53 - 1 - r)))
                  else acc
              in
                rowLoop (r + 1, acc')
              end
        in
          rowLoop (0, 0w0)
        end
      val dirCol' = Vector.tabulate (bits53, fn k => scrambleCol (Vector.sub (dirCol, k)))
    in
      (dirCol', shift, g2)
    end

  fun scrambleBase2 (dirs : Word64.word vector vector, sc : scrambling)
      : Word64.word vector vector * Word64.word vector =
    let
      val d = Vector.length dirs
    in
      case sc of
        Unscrambled => (dirs, Vector.tabulate (d, fn _ => 0w0 : Word64.word))
      | DigitalShift rng =>
          let
            val shArr = Array.array (d, 0w0 : Word64.word)
            fun loop (j, g) =
              if j >= d then (dirs, Array.vector shArr)
              else
                let val (w, g') = Random.word64 g
                in Array.update (shArr, j, Word64.>> (w, 0w11)); loop (j + 1, g') end
          in
            loop (0, rng)
          end
      | OwenScramble rng =>
          let
            val dirArr = Array.array (d, Vector.sub (dirs, 0))
            val shArr = Array.array (d, 0w0 : Word64.word)
            fun loop (j, g) =
              if j >= d then (Array.vector dirArr, Array.vector shArr)
              else
                let
                  val (dc', sh, g') = lmsScrambleDim (Vector.sub (dirs, j), g)
                in
                  Array.update (dirArr, j, dc');
                  Array.update (shArr, j, sh);
                  loop (j + 1, g')
                end
          in
            loop (0, rng)
          end
    end

  fun evalGrayPoint (dirs : Word64.word vector vector, g : Word64.word) : Word64.word vector =
    let
      val d = Vector.length dirs
      fun evalDim j =
        let
          val dj = Vector.sub (dirs, j)
          fun loop (k, rem, acc) =
            if rem = 0w0 orelse k >= bits53 then acc
            else
              let
                val acc' =
                  if Word64.andb (rem, 0w1) = 0w1 then Word64.xorb (acc, Vector.sub (dj, k))
                  else acc
              in
                loop (k + 1, Word64.>> (rem, 0w1), acc')
              end
        in
          loop (0, g, 0w0)
        end
    in
      Vector.tabulate (d, evalDim)
    end

  (* ---- Prime-base scrambling helpers (Halton & Faure) ---- *)

  fun initPrimeScramble (d : int, sc : scrambling) : prime_scramble =
    case sc of
      Unscrambled => PUnscrambled
    | DigitalShift rng =>
        let
          val arr = RealArray.array (d, 0.0)
          fun loop (j, g) =
            if j >= d then PDigitalShift (RealArray.vector arr)
            else
              let val (u, g') = Random.real g
              in RealArray.update (arr, j, u); loop (j + 1, g') end
        in
          loop (0, rng)
        end
    | OwenScramble rng =>
        let
          val arr = Array.array (d, 0w0 : Word64.word)
          fun loop (j, g) =
            if j >= d then POwen (Array.vector arr)
            else
              let val (w, g') = Random.word64 g
              in Array.update (arr, j, w); loop (j + 1, g') end
        in
          loop (0, rng)
        end

  fun cranleyPatterson (u : real, shift : real) : real =
    let
      val s = u + shift
      val v = if s >= 1.0 then s - 1.0 else s
    in
      if v >= 1.0 orelse v < 0.0 then 0.0 else v
    end

  (* Nested affine Owen scrambling over prime base p: pairwise independent
     permutation pi(d) = (a * d + b) mod p conditioned on the exact digit prefix. *)
  fun owenEvalDigits (p : int, seed : Word64.word, digits : int array, len : int) : real =
    let
      val pW = Word64.fromInt p
      val pm1W = Word64.fromInt (p - 1)
      val invP = 1.0 / Real.fromInt p
      fun go (k, prefHash, scale, acc) =
        if k >= len then
          if acc >= 1.0 then 1.0 - invTwo53 else acc
        else
          let
            val d = Array.sub (digits, k)
            val h1 = Random.hash (Word64.xorb (prefHash, Word64.* (Word64.fromInt (k + 1), 0wx9E3779B97F4A7C15)))
            val h2 = Random.hash (Word64.+ (h1, 0wxBF58476D1CE4E5B9))
            val a = 1 + Word64.toInt (mul64hi (h1, pm1W))
            val b = Word64.toInt (mul64hi (h2, pW))
            val dScr = (a * d + b) mod p
            val prefHash' = Random.hash (Word64.xorb (prefHash, Word64.* (Word64.fromInt (d + 1), 0wx94D049BB133111EB)))
          in
            go (k + 1, prefHash', scale * invP, acc + Real.fromInt dScr * scale)
          end
    in
      go (0, seed, invP, 0.0)
    end

  fun radicalInverse (n : int, p : int) : real =
    let
      val invP = 1.0 / Real.fromInt p
      fun go (rem, scale, acc) =
        if rem = 0 then if acc >= 1.0 then 1.0 - invTwo53 else acc
        else go (rem div p, scale * invP, acc + Real.fromInt (rem mod p) * scale)
    in
      go (n, invP, 0.0)
    end

  fun haltonPoint (idx : int, primes : int vector, maxDigits : int vector, sc : prime_scramble)
      : RealVector.vector =
    let
      val d = Vector.length primes
    in
      case sc of
        PUnscrambled =>
          RealVector.tabulate (d, fn j => radicalInverse (idx, Vector.sub (primes, j)))
      | PDigitalShift shifts =>
          RealVector.tabulate (d, fn j =>
            cranleyPatterson (radicalInverse (idx, Vector.sub (primes, j)), RealVector.sub (shifts, j)))
      | POwen seeds =>
          RealVector.tabulate (d, fn j =>
            let
              val p = Vector.sub (primes, j)
              val len = Vector.sub (maxDigits, j)
              val digs = Array.array (len, 0)
              fun fill (rem, k) =
                if rem = 0 orelse k >= len then ()
                else (Array.update (digs, k, rem mod p); fill (rem div p, k + 1))
              val () = fill (idx, 0)
            in
              owenEvalDigits (p, Vector.sub (seeds, j), digs, len)
            end)
    end

  fun buildPascalMod (p : int, m : int) : int vector vector =
    let
      val mat = Array.tabulate (m, fn _ => Array.array (m, 0))
      fun fillR r =
        if r >= m then ()
        else
          let
            val () = Array.update (Array.sub (mat, 0), r, 1)
            fun fillK k =
              if k > r then ()
              else
                let
                  val v = (Array.sub (Array.sub (mat, k - 1), r - 1)
                           + Array.sub (Array.sub (mat, k), r - 1)) mod p
                in
                  Array.update (Array.sub (mat, k), r, v);
                  fillK (k + 1)
                end
          in
            fillK 1;
            fillR (r + 1)
          end
      val () = fillR 0
    in
      Vector.tabulate (m, fn k => Array.vector (Array.sub (mat, k)))
    end

  fun faurePoint (d : int, idx : int, base : int, maxDigits : int,
                  pascal : int vector vector, sc : prime_scramble) : RealVector.vector =
    let
      val digs = Array.array (maxDigits, 0)
      val nextDigs = Array.array (maxDigits, 0)
      fun fillBase (rem, k) =
        if rem = 0 orelse k >= maxDigits then k
        else (Array.update (digs, k, rem mod base); fillBase (rem div base, k + 1))
      val activeLen = fillBase (idx, 0)
      val invP = 1.0 / Real.fromInt base
      fun evalUnscrambled len =
        let
          fun go (k, scale, acc) =
            if k >= len then if acc >= 1.0 then 1.0 - invTwo53 else acc
            else go (k + 1, scale * invP, acc + Real.fromInt (Array.sub (digs, k)) * scale)
        in
          go (0, invP, 0.0)
        end
      fun mulPascal () =
        let
          fun loopK k =
            if k >= activeLen then ()
            else
              let
                val row = Vector.sub (pascal, k)
                fun sumR (r, acc) =
                  if r >= activeLen then acc mod base
                  else sumR (r + 1, acc + Vector.sub (row, r) * Array.sub (digs, r))
              in
                Array.update (nextDigs, k, sumR (k, 0));
                loopK (k + 1)
              end
          fun copyBack k =
            if k >= activeLen then ()
            else (Array.update (digs, k, Array.sub (nextDigs, k)); copyBack (k + 1))
        in
          loopK 0;
          copyBack 0
        end
      val out = RealArray.array (d, 0.0)
      fun dimLoop j =
        if j >= d then RealArray.vector out
        else
          let
            val () = if j > 0 then mulPascal () else ()
            val coord =
              case sc of
                PUnscrambled => evalUnscrambled activeLen
              | PDigitalShift shifts =>
                  cranleyPatterson (evalUnscrambled activeLen, RealVector.sub (shifts, j))
              | POwen seeds =>
                  owenEvalDigits (base, Vector.sub (seeds, j), digs, maxDigits)
          in
            RealArray.update (out, j, coord);
            dimLoop (j + 1)
          end
    in
      dimLoop 0
    end

  (* ---- Public QMC lifecycle and point generation ---- *)

  fun init {sequence : sequence, dim : int, scrambling : scrambling, skip : int} : state =
    if dim < 1 orelse skip < 0 then raise Domain
    else
      case sequence of
        Sobol =>
          if dim > maxSobolDim then raise Domain
          else
            let
              val rawDirs = buildSobolDirs dim
              val (dirs, shifts) = scrambleBase2 (rawDirs, scrambling)
              val curX = evalGrayPoint (dirs, grayCode skip)
            in
              {dim = dim, idx = skip,
                impl = Base2Net {kind = KindSobol, dirs = dirs, shifts = shifts, curX = curX}}
            end
      | Niederreiter =>
          let
            val rawDirs = buildNiederreiterDirs dim
            val (dirs, shifts) = scrambleBase2 (rawDirs, scrambling)
            val curX = evalGrayPoint (dirs, grayCode skip)
          in
            {dim = dim, idx = skip,
              impl = Base2Net {kind = KindNiederreiter, dirs = dirs, shifts = shifts, curX = curX}}
          end
      | Halton =>
          let
            val primes = firstNPrimes dim
            val maxDigits = Vector.tabulate (dim, fn j => digitsForBase (Vector.sub (primes, j)))
            val sc = initPrimeScramble (dim, scrambling)
          in
            {dim = dim, idx = skip,
              impl = HaltonSeq {primes = primes, maxDigits = maxDigits, scramble = sc}}
          end
      | Faure =>
          let
            val base = nextPrimeAtLeast dim
            val maxD = digitsForBase base
            val pascal = buildPascalMod (base, maxD)
            val sc = initPrimeScramble (dim, scrambling)
          in
            {dim = dim, idx = skip,
              impl = FaureSeq {base = base, maxDigits = maxD, pascal = pascal, scramble = sc}}
          end

  fun dim ({dim = d, ...} : state) : int = d

  fun index ({idx, ...} : state) : int = idx

  fun fastForward (k : int, s as {dim = d, idx, impl} : state) : state =
    if k < 0 then raise Domain
    else if k = 0 then s
    else
      let
        val idx' = idx + k
      in
        case impl of
          Base2Net {kind, dirs, shifts, curX} =>
            let
              val diff = Word64.xorb (grayCode idx, grayCode idx')
              fun updateDim j =
                let
                  val dj = Vector.sub (dirs, j)
                  fun loop (bit, rem, acc) =
                    if rem = 0w0 orelse bit >= bits53 then acc
                    else
                      let
                        val acc' =
                          if Word64.andb (rem, 0w1) = 0w1 then Word64.xorb (acc, Vector.sub (dj, bit))
                          else acc
                      in
                        loop (bit + 1, Word64.>> (rem, 0w1), acc')
                      end
                in
                  loop (0, diff, Vector.sub (curX, j))
                end
              val curX' = Vector.tabulate (d, updateDim)
            in
              {dim = d, idx = idx',
                impl = Base2Net {kind = kind, dirs = dirs, shifts = shifts, curX = curX'}}
            end
        | HaltonSeq _ => {dim = d, idx = idx', impl = impl}
        | FaureSeq _ => {dim = d, idx = idx', impl = impl}
      end

  fun next ({dim = d, idx, impl} : state) : RealVector.vector * state =
    case impl of
      Base2Net {kind, dirs, shifts, curX} =>
        let
          val pt = RealVector.tabulate (d, fn j =>
            bits53ToReal (Word64.xorb (Vector.sub (curX, j), Vector.sub (shifts, j))))
          val idx' = idx + 1
          val c = ctzPositive idx'
          val curX' =
            if c < bits53 then
              Vector.tabulate (d, fn j =>
                Word64.xorb (Vector.sub (curX, j), Vector.sub (Vector.sub (dirs, j), c)))
            else curX
        in
          (pt, {dim = d, idx = idx',
                 impl = Base2Net {kind = kind, dirs = dirs, shifts = shifts, curX = curX'}})
        end
    | HaltonSeq {primes, maxDigits, scramble} =>
        let
          val pt = haltonPoint (idx, primes, maxDigits, scramble)
        in
          (pt, {dim = d, idx = idx + 1, impl = impl})
        end
    | FaureSeq {base, maxDigits, pascal, scramble} =>
        let
          val pt = faurePoint (d, idx, base, maxDigits, pascal, scramble)
        in
          (pt, {dim = d, idx = idx + 1, impl = impl})
        end

  fun take (n : int, s : state) : RealVector.vector vector * state =
    if n < 0 then raise Domain
    else if n = 0 then (Vector.fromList [], s)
    else
      let
        val emptyPt = RealVector.fromList []
        val arr = Array.array (n, emptyPt)
        fun loop (i, st) =
          if i >= n then (Array.vector arr, st)
          else
            let val (pt, st') = next st
            in Array.update (arr, i, pt); loop (i + 1, st') end
      in
        loop (0, s)
      end

  (* ---- Latin Hypercube Sampling ---- *)

  fun latinHypercube {dim : int, n : int, centered : bool, rng : Random.gen}
      : RealVector.vector vector * Random.gen =
    if dim < 1 orelse n < 1 then raise Domain
    else
      let
        val realN = Real.fromInt n
        val rows = Array.tabulate (n, fn _ => RealArray.array (dim, 0.0))
        val perm = Array.array (n, 0)
        fun resetPerm i =
          if i >= n then () else (Array.update (perm, i, i); resetPerm (i + 1))
        fun shuffle (i, g) =
          if i <= 0 then g
          else
            let
              val (k, g') = Random.int (0, i) g
              val tmp = Array.sub (perm, i)
            in
              Array.update (perm, i, Array.sub (perm, k));
              Array.update (perm, k, tmp);
              shuffle (i - 1, g')
            end
        fun fillDim (j, g) =
          if j >= dim then g
          else
            let
              val () = resetPerm 0
              val g1 = shuffle (n - 1, g)
              fun fillPoints (i, gCur) =
                if i >= n then gCur
                else
                  let
                    val stratum = Real.fromInt (Array.sub (perm, i))
                    val (coord, gNext) =
                      if centered then ((stratum + 0.5) / realN, gCur)
                      else
                        let
                          val (u, g') = Random.real gCur
                          val x = (stratum + u) / realN
                          val xClamped = if x >= 1.0 then 1.0 - invTwo53 else x
                        in
                          (xClamped, g')
                        end
                  in
                    RealArray.update (Array.sub (rows, i), j, coord);
                    fillPoints (i + 1, gNext)
                  end
            in
              fillDim (j + 1, fillPoints (0, g1))
            end
        val rngFinal = fillDim (0, rng)
        val pts = Vector.tabulate (n, fn i => RealArray.vector (Array.sub (rows, i)))
      in
        (pts, rngFinal)
      end
end
