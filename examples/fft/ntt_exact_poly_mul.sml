(* Standalone Rune-only example:
   Exact multiplication of degree-16,384 integer polynomials via `Ntt.convolveMod`
   (modulo 998244353, cross-checked against zero-allocation `Word64`
   `Ntt.convolveModWord64`) and arbitrary-precision signed `Ntt.convolveExact`
   (3-prime Garner CRT + 24-bit limb chunking), verified against exact Horner
   evaluations C(x_k) = A(x_k) * B(x_k) and `Ntt.ntt`/`Ntt.intt` round-trip.
   Supports -h/--help and optional --out DIR (ignored). *)
structure NttExactPolyMulExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("ntt_exact_poly_mul failed: " ^ msg)

  datatype cli_mode = Help | Run

  fun parseArgs (args : string list) : cli_mode =
    case args of
      [] => Run
    | ["-h"] => Help
    | ["--help"] => Help
    | "--out" :: _ :: rest => parseArgs rest
    | arg :: rest =>
        if String.isPrefix "--out=" arg then parseArgs rest
        else raise Fail ("unknown argument: " ^ arg)

  (* Horner evaluation modulo p *)
  fun evalPolyMod (coeffs : IntInf.int vector, x : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val n = Vector.length coeffs
      fun lp (i, acc) =
        if i < 0 then acc
        else
          let val v = IntInf.mod (IntInf.+ (IntInf.* (acc, x), Vector.sub (coeffs, i)), p)
          in lp (i - 1, v) end
    in
      lp (n - 1, IntInf.fromInt 0)
    end

  (* Exact arbitrary-precision Horner evaluation *)
  fun evalPolyExact (coeffs : IntInf.int vector, x : IntInf.int) : IntInf.int =
    let
      val n = Vector.length coeffs
      fun lp (i, acc) =
        if i < 0 then acc
        else lp (i - 1, IntInf.+ (IntInf.* (acc, x), Vector.sub (coeffs, i)))
    in
      lp (n - 1, IntInf.fromInt 0)
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: ntt_exact_poly_mul [-h|--help]\n"
    | Run =>
        let
          val deg = 16384
          val len = deg + 1
          val expectedLen = 2 * deg + 1
          val p = Ntt.modulusPrime Ntt.prime998244353

          (* 1. Degree-16,384 polynomials modulo 998244353 *)
          val rng0 = Random.fromSeed 0w20261222
          fun genVecMod (n : int, rng : Random.gen) : IntInf.int vector * Word64.word vector * Random.gen =
            let
              val arrI = Array.array (n, IntInf.fromInt 0)
              val arrW = Array.array (n, 0w0 : Word64.word)
              fun lp (i, g) =
                if i >= n then g
                else
                  let
                    val (w, g') = Random.word64 g
                    val vW = Word64.mod (w, 0w998244353)
                    val vI = IntInf.fromLarge (Word64.toLargeInt vW)
                  in
                    Array.update (arrI, i, vI);
                    Array.update (arrW, i, vW);
                    lp (i + 1, g')
                  end
              val gFinal = lp (0, rng)
            in
              (Array.vector arrI, Array.vector arrW, gFinal)
            end

          val (aModI, aModW, rng1) = genVecMod (len, rng0)
          val (bModI, bModW, rng2) = genVecMod (len, rng1)

          val cModI = Ntt.convolveMod Ntt.prime998244353 (aModI, bModI)
          val cModW = Ntt.convolveModWord64 Ntt.prime998244353 (aModW, bModW)
          val () = need (Vector.length cModI = expectedLen andalso Vector.length cModW = expectedLen,
                         "convolveMod output length mismatch")
          val () =
            let
              fun chk i =
                if i >= expectedLen then ()
                else
                  let
                    val vi = Vector.sub (cModI, i)
                    val vw = IntInf.fromLarge (Word64.toLargeInt (Vector.sub (cModW, i)))
                  in
                    if vi = vw then chk (i + 1)
                    else raise Fail ("Word64 vs IntInf mismatch at index " ^ Int.toString i)
                  end
            in
              chk 0
            end

          (* Direct evaluation cross-checks modulo p *)
          val testPts = [1, ~1, 2, ~3, 7, 13]
          val () =
            List.app (fn pt =>
              let
                val x = IntInf.fromInt pt
                val lhs = evalPolyMod (cModI, x, p)
                val rhs = IntInf.mod (IntInf.* (evalPolyMod (aModI, x, p), evalPolyMod (bModI, x, p)), p)
              in
                need (lhs = rhs, "modular polynomial evaluation mismatch at x=" ^ Int.toString pt)
              end) testPts

          (* 2. NTT/INTT round-trip check on power-of-two block *)
          val nttLen = 4096
          val blockIn = Vector.tabulate (nttLen, fn i => Vector.sub (aModI, i))
          val blockFreq = Ntt.ntt Ntt.prime998244353 blockIn
          val blockBack = Ntt.intt Ntt.prime998244353 blockFreq
          val () = need (blockIn = blockBack, "NTT/INTT round-trip mismatch")

          (* 3. Degree-16,384 exact signed IntInf convolution (exceeds 64-bit integer range!) *)
          val scaleBig = IntInf.pow (IntInf.fromInt 2, 40) (* ~1.1e12 per coeff -> product coeffs ~1e28 *)
          fun genVecExact (n : int, rng : Random.gen) : IntInf.int vector * Random.gen =
            let
              val arr = Array.array (n, IntInf.fromInt 0)
              fun lp (i, g) =
                if i >= n then g
                else
                  let
                    val (w, g') = Random.word64 g
                    val mag = IntInf.fromLarge (Word64.toLargeInt (Word64.andb (w, 0wxFFFFFFFFFF)))
                    val sgn = if Word64.andb (w, 0wx10000000000) = 0w0 then mag else IntInf.~ mag
                    val v = IntInf.+ (sgn, if i mod 2 = 0 then scaleBig else IntInf.~ scaleBig)
                  in
                    Array.update (arr, i, v);
                    lp (i + 1, g')
                  end
              val gFinal = lp (0, rng)
            in
              (Array.vector arr, gFinal)
            end

          val (aExact, rng3) = genVecExact (len, rng2)
          val (bExact, _) = genVecExact (len, rng3)
          val cExact = Ntt.convolveExact (aExact, bExact)
          val () = need (Vector.length cExact = expectedLen, "convolveExact output length mismatch")

          (* Cross-check exact product against direct integer evaluations C(x) = A(x) * B(x) *)
          val () =
            List.app (fn pt =>
              let
                val x = IntInf.fromInt pt
                val lhs = evalPolyExact (cExact, x)
                val rhs = IntInf.* (evalPolyExact (aExact, x), evalPolyExact (bExact, x))
              in
                need (lhs = rhs, "exact polynomial evaluation mismatch at x=" ^ Int.toString pt)
              end) [1, ~1, 2, ~3]

          val cMid = Vector.sub (cExact, deg)
        in
          print ("ntt_exact_poly_mul PASS: deg=" ^ Int.toString deg
                 ^ " outLen=" ^ Int.toString expectedLen
                 ^ " mod=998244353"
                 ^ " ntt4096RoundTrip=OK"
                 ^ " exactCenterCoeffBits=" ^ Int.toString (IntInf.log2 (IntInf.abs cMid) + 1) ^ "\n")
        end
end

val () = NttExactPolyMulExample.main ()
