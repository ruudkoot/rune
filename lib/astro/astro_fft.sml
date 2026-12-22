(* Private pure-SML 1D complex and real FFT (radix-2 Cooley-Tukey for powers
   of two and Bluestein chirp-z transform for arbitrary lengths), used internally
   by `Healpix` spherical harmonic transforms. Zero top-level side effects. *)
structure AstroFft =
struct
  type plan = {
    n : int,
    isPow2 : bool,
    m : int,
    bitRev : int vector,
    cosTab : real vector,
    sinTab : real vector,
    chirpRe : real vector,
    chirpIm : real vector,
    bFwdRe : real vector,
    bFwdIm : real vector
  }

  val twoPi = 2.0 * Math.pi

  fun fail (ctx, msg) =
    raise AstroError.AstroError {
      code = AstroError.InvalidArgument,
      context = ctx,
      message = msg
    }

  fun nextPow2 k =
    let
      fun loop p = if p >= k then p else loop (p * 2)
    in
      loop 1
    end

  fun isPowerOfTwo n =
    n >= 1 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun log2Pow2 n =
    let
      fun loop (p, k) = if p >= n then k else loop (p * 2, k + 1)
    in
      loop (1, 0)
    end

  fun buildBitRev m =
    let
      val bits = log2Pow2 m
      fun rev i =
        let
          fun loop (b, x, acc) =
            if b >= bits then acc
            else loop (b + 1, x div 2, acc * 2 + (x mod 2))
        in
          loop (0, i, 0)
        end
    in
      Vector.tabulate (m, rev)
    end

  fun buildTwiddles m =
    let
      val half = m div 2
      val dm = Real.fromInt m
      val c = Vector.tabulate (half, fn k => Math.cos (twoPi * Real.fromInt k / dm))
      val s = Vector.tabulate (half, fn k => Math.sin (twoPi * Real.fromInt k / dm))
    in
      (c, s)
    end

  (* In-place radix-2 DIT FFT on length m = 2^bits.
     If forward = true:  X[k] = sum_j x[j] * exp(-2*pi*i*j*k/m)
     If forward = false: X[k] = sum_j x[j] * exp(+2*pi*i*j*k/m) (unnormalized). *)
  fun radix2InPlace (m, bitRev : int vector, cosTab : real vector, sinTab : real vector,
                     forward : bool, re : real array, im : real array) =
    if m <= 1 then ()
    else
      let
        fun permute i =
          if i >= m then ()
          else
            let
              val j = Vector.sub (bitRev, i)
            in
              if i < j then
                let
                  val tr = Array.sub (re, i)
                  val ti = Array.sub (im, i)
                in
                  Array.update (re, i, Array.sub (re, j));
                  Array.update (im, i, Array.sub (im, j));
                  Array.update (re, j, tr);
                  Array.update (im, j, ti)
                end
              else ();
              permute (i + 1)
            end
        val () = permute 0
        val sign = if forward then ~1.0 else 1.0
        fun stage len =
          if len > m then ()
          else
            let
              val half = len div 2
              val step = m div len
              fun group start =
                if start >= m then ()
                else
                  let
                    fun butterfly j =
                      if j >= half then ()
                      else
                        let
                          val twIdx = j * step
                          val wr = Vector.sub (cosTab, twIdx)
                          val wi = sign * Vector.sub (sinTab, twIdx)
                          val i0 = start + j
                          val i1 = i0 + half
                          val xr = Array.sub (re, i1)
                          val xi = Array.sub (im, i1)
                          val tr = wr * xr - wi * xi
                          val ti = wr * xi + wi * xr
                          val ur = Array.sub (re, i0)
                          val ui = Array.sub (im, i0)
                        in
                          Array.update (re, i0, ur + tr);
                          Array.update (im, i0, ui + ti);
                          Array.update (re, i1, ur - tr);
                          Array.update (im, i1, ui - ti);
                          butterfly (j + 1)
                        end
                  in
                    butterfly 0;
                    group (start + len)
                  end
            in
              group 0;
              stage (len * 2)
            end
      in
        stage 2
      end

  fun makePlan (n : int) : plan =
    if n <= 0 then fail ("AstroFft.makePlan", "FFT length must be positive")
    else if isPowerOfTwo n then
      let
        val bitRev = buildBitRev n
        val (cosTab, sinTab) = buildTwiddles n
        val emptyVec = Vector.fromList []
      in
        {
          n = n,
          isPow2 = true,
          m = n,
          bitRev = bitRev,
          cosTab = cosTab,
          sinTab = sinTab,
          chirpRe = emptyVec,
          chirpIm = emptyVec,
          bFwdRe = emptyVec,
          bFwdIm = emptyVec
        }
      end
    else
      let
        val m = nextPow2 (2 * n - 1)
        val bitRev = buildBitRev m
        val (cosTab, sinTab) = buildTwiddles m
        val n2Inf = IntInf.fromInt (2 * n)
        val dn = Real.fromInt n
        (* chirp[k] = exp(-i * pi * k^2 / n) *)
        val chirpRe = Vector.tabulate (n, fn k =>
          let
            val kInf = IntInf.fromInt k
            val rem = IntInf.toInt (IntInf.mod (IntInf.* (kInf, kInf), n2Inf))
            val ang = Math.pi * Real.fromInt rem / dn
          in
            Math.cos ang
          end)
        val chirpIm = Vector.tabulate (n, fn k =>
          let
            val kInf = IntInf.fromInt k
            val rem = IntInf.toInt (IntInf.mod (IntInf.* (kInf, kInf), n2Inf))
            val ang = Math.pi * Real.fromInt rem / dn
          in
            ~(Math.sin ang)
          end)
        (* b[0] = 1; b[k] = b[m - k] = conj(chirp[k]) for 1 <= k < n *)
        val bArrRe = Array.array (m, 0.0)
        val bArrIm = Array.array (m, 0.0)
        val () = Array.update (bArrRe, 0, 1.0)
        fun fillB k =
          if k >= n then ()
          else
            let
              val cr = Vector.sub (chirpRe, k)
              val ci = ~(Vector.sub (chirpIm, k))
            in
              Array.update (bArrRe, k, cr);
              Array.update (bArrIm, k, ci);
              Array.update (bArrRe, m - k, cr);
              Array.update (bArrIm, m - k, ci);
              fillB (k + 1)
            end
        val () = fillB 1
        val () = radix2InPlace (m, bitRev, cosTab, sinTab, true, bArrRe, bArrIm)
      in
        {
          n = n,
          isPow2 = false,
          m = m,
          bitRev = bitRev,
          cosTab = cosTab,
          sinTab = sinTab,
          chirpRe = chirpRe,
          chirpIm = chirpIm,
          bFwdRe = Array.vector bArrRe,
          bFwdIm = Array.vector bArrIm
        }
      end

  (* Execute unnormalized FFT on re[0..n-1], im[0..n-1] in place.
     If forward = true:  out[k] = sum_j in[j] * exp(-2*pi*i*j*k/n)
     If forward = false: out[k] = sum_j in[j] * exp(+2*pi*i*j*k/n). *)
  fun execUnnormalized (pl : plan, forward : bool, re : real array, im : real array) =
    let
      val n = #n pl
    in
      if n <= 1 then ()
      else if #isPow2 pl then
        radix2InPlace (#m pl, #bitRev pl, #cosTab pl, #sinTab pl, forward, re, im)
      else
        let
          val m = #m pl
          val chirpRe = #chirpRe pl
          val chirpIm = #chirpIm pl
          val bRe = #bFwdRe pl
          val bIm = #bFwdIm pl
          val aRe = Array.array (m, 0.0)
          val aIm = Array.array (m, 0.0)
          fun loadA k =
            if k >= n then ()
            else
              let
                val xr = Array.sub (re, k)
                val xi = if forward then Array.sub (im, k) else ~(Array.sub (im, k))
                val wr = Vector.sub (chirpRe, k)
                val wi = Vector.sub (chirpIm, k)
              in
                Array.update (aRe, k, xr * wr - xi * wi);
                Array.update (aIm, k, xr * wi + xi * wr);
                loadA (k + 1)
              end
          val () = loadA 0
          val () = radix2InPlace (m, #bitRev pl, #cosTab pl, #sinTab pl, true, aRe, aIm)
          fun mulB j =
            if j >= m then ()
            else
              let
                val ar = Array.sub (aRe, j)
                val ai = Array.sub (aIm, j)
                val br = Vector.sub (bRe, j)
                val bi = Vector.sub (bIm, j)
              in
                Array.update (aRe, j, ar * br - ai * bi);
                Array.update (aIm, j, ar * bi + ai * br);
                mulB (j + 1)
              end
          val () = mulB 0
          val () = radix2InPlace (m, #bitRev pl, #cosTab pl, #sinTab pl, false, aRe, aIm)
          val invM = 1.0 / Real.fromInt m
          fun finish k =
            if k >= n then ()
            else
              let
                val cr = Array.sub (aRe, k) * invM
                val ci = Array.sub (aIm, k) * invM
                val wr = Vector.sub (chirpRe, k)
                val wi = Vector.sub (chirpIm, k)
                val yr = cr * wr - ci * wi
                val yi = cr * wi + ci * wr
              in
                Array.update (re, k, yr);
                Array.update (im, k, if forward then yi else ~yi);
                finish (k + 1)
              end
        in
          finish 0
        end
    end

  fun fftComplex (xs : Complex.t vector) : Complex.t vector =
    let
      val n = Vector.length xs
    in
      if n = 0 then xs
      else
        let
          val pl = makePlan n
          val re = Array.tabulate (n, fn i => #re (Vector.sub (xs, i)))
          val im = Array.tabulate (n, fn i => #im (Vector.sub (xs, i)))
          val () = execUnnormalized (pl, true, re, im)
        in
          Vector.tabulate (n, fn i => {re = Array.sub (re, i), im = Array.sub (im, i)})
        end
    end

  fun ifftComplex (xs : Complex.t vector) : Complex.t vector =
    let
      val n = Vector.length xs
    in
      if n = 0 then xs
      else
        let
          val pl = makePlan n
          val re = Array.tabulate (n, fn i => #re (Vector.sub (xs, i)))
          val im = Array.tabulate (n, fn i => #im (Vector.sub (xs, i)))
          val () = execUnnormalized (pl, false, re, im)
          val invN = 1.0 / Real.fromInt n
        in
          Vector.tabulate (n, fn i =>
            {re = Array.sub (re, i) * invN, im = Array.sub (im, i) * invN})
        end
    end

  fun rfft (xs : real vector) : Complex.t vector =
    let
      val n = Vector.length xs
    in
      if n = 0 then Vector.fromList []
      else
        let
          val pl = makePlan n
          val re = Array.tabulate (n, fn i => Vector.sub (xs, i))
          val im = Array.array (n, 0.0)
          val () = execUnnormalized (pl, true, re, im)
          val outLen = n div 2 + 1
        in
          Vector.tabulate (outLen, fn i => {re = Array.sub (re, i), im = Array.sub (im, i)})
        end
    end

  fun irfft (n : int, spec : Complex.t vector) : real vector =
    if n < 0 then fail ("AstroFft.irfft", "target length must be non-negative")
    else if n = 0 then Vector.fromList []
    else
      let
        val half = n div 2 + 1
        val () =
          if Vector.length spec <> half then
            fail ("AstroFft.irfft", "spectrum length mismatch")
          else ()
        val pl = makePlan n
        val re = Array.array (n, 0.0)
        val im = Array.array (n, 0.0)
        fun load k =
          if k >= half then ()
          else
            let
              val c = Vector.sub (spec, k)
            in
              Array.update (re, k, #re c);
              Array.update (im, k, #im c);
              if k > 0 andalso n - k > k then (
                Array.update (re, n - k, #re c);
                Array.update (im, n - k, ~(#im c))
              ) else ();
              load (k + 1)
            end
        val () = load 0
        val () = execUnnormalized (pl, false, re, im)
        val invN = 1.0 / Real.fromInt n
      in
        Vector.tabulate (n, fn i => Array.sub (re, i) * invN)
      end
end
