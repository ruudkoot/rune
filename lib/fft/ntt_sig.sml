(* Exact modular Number-Theoretic Transforms (NTT) over prime fields and
   exact / arbitrary-modulus integer polynomial convolution via 3-prime CRT.

   Provides native zero-`IntInf`-allocation `Word64` modular arithmetic for
   primes `< 2^62`, arbitrary-precision `IntInf` NTT for larger primes,
   mixed-radix support for any transform length dividing `p - 1`, and
   exact signed `IntInf` convolution via Garner CRT with automatic 24-bit
   limb chunking for huge coefficients.

   Equivalents: `sympy.ntt`, `sympy.intt`, FLINT `nmod_poly_mul_fft`, and
   PARI/GP `Flx_mul`.

   Area: Mathematics, time, and finance *)
signature NTT =
sig
  (* Opaque NTT prime modulus carrying validated prime, primitive root, and Word64 arithmetic metadata. *)
  type modulus

  (* Standard 30-bit NTT prime `998244353 = 119 * 2^23 + 1` with primitive root `3`. *)
  val prime998244353 : modulus

  (* Standard 32-bit NTT prime `2281701377 = 17 * 2^27 + 1` with primitive root `3`. *)
  val prime2281701377 : modulus

  (* Standard 31-bit NTT prime `2013265921 = 15 * 2^27 + 1` with primitive root `31`. *)
  val prime2013265921 : modulus

  (* Standard 29-bit NTT prime `469762049 = 7 * 2^26 + 1` with primitive root `3`. *)
  val prime469762049 : modulus

  (* Standard 60-bit NTT prime `1152921504606830593 = 2^60 - 2^14 + 1` with primitive root `10`. *)
  val prime60Bit : modulus

  (* `makeModulus {p, root}` validates that `p >= 2` is prime and returns a modulus with primitive root `g`.

     If `root = SOME g`, verifies `0 < g < p` and that `g` generates `(Z/pZ)*`; if `NONE`, finds the smallest primitive root.

     Raises: `FftError.FftError` (`FftError.SingularModulus`) if `p < 2`, `p` is composite, or `root` is not a primitive root.

     Example: `modulusPrime (makeModulus {p = IntInf.fromInt 17, root = NONE}) = IntInf.fromInt 17` *)
  val makeModulus : {p : IntInf.int, root : IntInf.int option} -> modulus

  (* `modulusPrime m` returns the prime `p` of modulus `m`.

     Example: `modulusPrime prime998244353 = IntInf.fromInt 998244353` *)
  val modulusPrime : modulus -> IntInf.int

  (* `primitiveRoot m` returns the validated primitive root modulo `p` of `m`.

     Example: `primitiveRoot prime998244353 = IntInf.fromInt 3` *)
  val primitiveRoot : modulus -> IntInf.int

  (* `nttWord64 m v` computes the forward NTT of `v` modulo `m` using zero-`IntInf`-allocation `Word64` arithmetic.

     Requires `p < 2^62`, `n = Vector.length v > 0`, and `n` dividing `p - 1`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.SingularModulus`, `FftError.InvalidDtype`, `FftError.LimitExceeded`). *)
  val nttWord64 : modulus -> Word64.word vector -> Word64.word vector

  (* `inttWord64 m v` computes the inverse NTT of `v` modulo `m` using zero-`IntInf`-allocation `Word64` arithmetic.

     Requires `p < 2^62`, `n = Vector.length v > 0`, and `n` dividing `p - 1`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.SingularModulus`, `FftError.InvalidDtype`, `FftError.LimitExceeded`). *)
  val inttWord64 : modulus -> Word64.word vector -> Word64.word vector

  (* `convolveModWord64 m (a, b)` computes the exact linear polynomial product of `a` and `b` modulo `m` in `Word64`.

     Returns an empty vector if either input is empty; otherwise returns length `|a| + |b| - 1`.

     Raises: `FftError.FftError` (`FftError.SingularModulus`, `FftError.InvalidDtype`, `FftError.LimitExceeded`). *)
  val convolveModWord64 : modulus -> Word64.word vector * Word64.word vector -> Word64.word vector

  (* `ntt m v` computes the forward NTT of arbitrary-precision vector `v` modulo `m`.

     Equivalents: `sympy.ntt`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.SingularModulus`, `FftError.LimitExceeded`). *)
  val ntt : modulus -> IntInf.int vector -> IntInf.int vector

  (* `intt m v` computes the inverse NTT of arbitrary-precision vector `v` modulo `m`.

     Equivalents: `sympy.intt`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.SingularModulus`, `FftError.LimitExceeded`). *)
  val intt : modulus -> IntInf.int vector -> IntInf.int vector

  (* `convolveMod m (a, b)` computes the exact linear polynomial product of `a` and `b` modulo `m`.

     Equivalents: FLINT `nmod_poly_mul_fft`, PARI/GP `Flx_mul`

     Raises: `FftError.FftError` (`FftError.SingularModulus`, `FftError.LimitExceeded`). *)
  val convolveMod : modulus -> IntInf.int vector * IntInf.int vector -> IntInf.int vector

  (* `convolveExact (a, b)` computes the exact signed `IntInf.int` polynomial product of `a` and `b`.

     Uses 3-prime Garner CRT over `[998244353, 2281701377, 2013265921]` and automatic 24-bit limb chunking for huge coefficients.

     Raises: `FftError.FftError` (`FftError.LimitExceeded`) if output or intermediate size exceeds `FftError.defaultLimits`.

     Example: `convolveExact (Vector.fromList [IntInf.fromInt 1, IntInf.fromInt ~2], Vector.fromList [IntInf.fromInt 3, IntInf.fromInt 4]) = Vector.fromList [IntInf.fromInt 3, IntInf.fromInt ~2, IntInf.fromInt ~8]` *)
  val convolveExact : IntInf.int vector * IntInf.int vector -> IntInf.int vector

  (* `convolveArbitraryMod modVal (a, b)` computes the linear polynomial product of `a` and `b` modulo `modVal` in `[0, modVal)`.

     Supports any integer `modVal >= 1` (prime or composite) via exact CRT convolution.

     Raises: `FftError.FftError` (`FftError.SingularModulus`, `FftError.LimitExceeded`). *)
  val convolveArbitraryMod : IntInf.int -> IntInf.int vector * IntInf.int vector -> IntInf.int vector
end
