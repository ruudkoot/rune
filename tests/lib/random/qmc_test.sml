(* libraries: test/unit *)
(* Comprehensive unit tests for Qmc:
   - Exact Joe-Kuo (2010) Sobol parity with SciPy up to 1,000+ dimensions,
   - Exact Halton prime-base radical inverse & high-dimension prime sieve,
   - Exact Faure (0, m, d)-net equidistribution theorem,
   - Exact Niederreiter base-2 (t, m, d)-net equidistribution theorem,
   - fastForward === repeated next & skip consistency across all 4 sequences x 3 scramblings,
   - Low-discrepancy O((log N)^d / N) integration convergence vs pseudorandom MC,
   - DigitalShift & OwenScramble unbiasedness and net stratification preservation,
   - Latin Hypercube centered and jittered stratification invariants,
   - Domain validation errors. *)
structure QmcTest =
struct
  val pi : real = 3.14159265358979323846

  fun check (name, holds) = Test.it name (fn () => Expect.check (name, holds))

  fun raisesDomain f =
    (ignore (f ()); false) handle Domain => true | _ => false

  fun approx (a : real, b : real, tol : real) : bool =
    Real.abs (a - b) <= tol

  fun sameVec (a : RealVector.vector, b : RealVector.vector) : bool =
    let
      val n = RealVector.length a
      fun go i =
        if i >= n then true
        else Real.== (RealVector.sub (a, i), RealVector.sub (b, i)) andalso go (i + 1)
    in
      n = RealVector.length b andalso go 0
    end

  fun vecInUnitCube (v : RealVector.vector) : bool =
    RealVector.all (fn x => 0.0 <= x andalso x < 1.0) v

  (* Smooth 4D integrand with exact integral 1.0 over [0, 1)^4 *)
  fun integrandSin4 (pt : RealVector.vector) : real =
    let
      val halfPi = 0.5 * pi
      fun go (j, acc) =
        if j >= 4 then acc
        else go (j + 1, acc * halfPi * Math.sin (pi * RealVector.sub (pt, j)))
    in
      go (0, 1.0)
    end

  (* Smooth 3D polynomial integrand with exact integral 1.0 over [0, 1)^3 *)
  fun integrandPoly3 (pt : RealVector.vector) : real =
    let
      val x = RealVector.sub (pt, 0)
      val y = RealVector.sub (pt, 1)
      val z = RealVector.sub (pt, 2)
    in
      27.0 * x * x * y * y * z * z
    end

  fun integrateQmc (seq : Qmc.sequence, dim : int, n : int, sc : Qmc.scrambling, f : RealVector.vector -> real) : real =
    let
      val s0 = Qmc.init {sequence = seq, dim = dim, scrambling = sc, skip = 0}
      fun loop (0, _, acc) = acc / Real.fromInt n
        | loop (k, s, acc) =
            let val (pt, s') = Qmc.next s
            in loop (k - 1, s', acc + f pt) end
    in
      loop (n, s0, 0.0)
    end

  fun intPow (b : int, e : int) : int =
    if e <= 0 then 1 else b * intPow (b, e - 1)

  (* ---- 1. Exact KATs & Net Equidistribution ---- *)

  val katAndNetTests =
    Test.describe "kat-and-nets" [
      check ("sobol/d10-matches-SciPy-first-4-points", fn () =>
        let
          val s0 = Qmc.init {sequence = Qmc.Sobol, dim = 10, scrambling = Qmc.Unscrambled, skip = 0}
          val (pts, s1) = Qmc.take (4, s0)
          val p0 = Vector.sub (pts, 0)
          val p1 = Vector.sub (pts, 1)
          val p2 = Vector.sub (pts, 2)
          val p3 = Vector.sub (pts, 3)
          val exp2 = RealVector.fromList [0.75, 0.25, 0.25, 0.25, 0.75, 0.75, 0.25, 0.75, 0.75, 0.75]
          val exp3 = RealVector.fromList [0.25, 0.75, 0.75, 0.75, 0.25, 0.25, 0.75, 0.25, 0.25, 0.25]
        in
          Qmc.dim s0 = 10 andalso Qmc.index s0 = 0 andalso Qmc.index s1 = 4
          andalso RealVector.all (fn x => Real.== (x, 0.0)) p0
          andalso RealVector.all (fn x => Real.== (x, 0.5)) p1
          andalso sameVec (p2, exp2)
          andalso sameVec (p3, exp3)
        end),

      check ("sobol/d1000-and-d1111-deep-JoeKuo-SciPy-KAT", fn () =>
        let
          (* Point 100 in 1000D matches SciPy scipy.stats.qmc.Sobol bit-for-bit *)
          val s100 = Qmc.init {sequence = Qmc.Sobol, dim = 1000, scrambling = Qmc.Unscrambled, skip = 100}
          val (pt100, _) = Qmc.next s100
          val ok100 =
            Real.== (RealVector.sub (pt100, 0), 0.4140625)
            andalso Real.== (RealVector.sub (pt100, 1), 0.2578125)
            andalso Real.== (RealVector.sub (pt100, 15), 0.4921875)
            andalso Real.== (RealVector.sub (pt100, 99), 0.8828125)
            andalso Real.== (RealVector.sub (pt100, 500), 0.1796875)
            andalso Real.== (RealVector.sub (pt100, 999), 0.9140625)
          (* Point 100000 in 1000D tests deep recurrence beyond s=13 *)
          val s100k = Qmc.fastForward (100000, Qmc.init {sequence = Qmc.Sobol, dim = 1000, scrambling = Qmc.Unscrambled, skip = 0})
          val (pt100k, _) = Qmc.next s100k
          val ok100k =
            approx (RealVector.sub (pt100k, 0), 0.06107330322265625, 1e~15)
            andalso approx (RealVector.sub (pt100k, 15), 0.05928802490234375, 1e~15)
            andalso approx (RealVector.sub (pt100k, 99), 0.5127182006835938, 1e~15)
            andalso approx (RealVector.sub (pt100k, 500), 0.18686676025390625, 1e~15)
            andalso approx (RealVector.sub (pt100k, 999), 0.6184921264648438, 1e~15)
          (* Max built-in Joe-Kuo dim 1111 initializes and draws cleanly *)
          val sMax = Qmc.init {sequence = Qmc.Sobol, dim = 1111, scrambling = Qmc.Unscrambled, skip = 5}
          val (ptMax, _) = Qmc.next sMax
        in
          ok100 andalso ok100k
          andalso RealVector.length ptMax = 1111
          andalso vecInUnitCube ptMax
        end),

      check ("halton/d5-exact-radical-inverse-and-d100-sieve", fn () =>
        let
          val s0 = Qmc.init {sequence = Qmc.Halton, dim = 5, scrambling = Qmc.Unscrambled, skip = 0}
          val (pts, _) = Qmc.take (5, s0)
          val p0 = Vector.sub (pts, 0)
          val p1 = Vector.sub (pts, 1)
          val p2 = Vector.sub (pts, 2)
          val p3 = Vector.sub (pts, 3)
          val okSmall =
            RealVector.all (fn x => Real.== (x, 0.0)) p0
            andalso approx (RealVector.sub (p1, 0), 1.0 / 2.0, 1e~15)
            andalso approx (RealVector.sub (p1, 1), 1.0 / 3.0, 1e~15)
            andalso approx (RealVector.sub (p1, 2), 1.0 / 5.0, 1e~15)
            andalso approx (RealVector.sub (p1, 3), 1.0 / 7.0, 1e~15)
            andalso approx (RealVector.sub (p1, 4), 1.0 / 11.0, 1e~15)
            andalso approx (RealVector.sub (p2, 0), 1.0 / 4.0, 1e~15)
            andalso approx (RealVector.sub (p2, 1), 2.0 / 3.0, 1e~15)
            andalso approx (RealVector.sub (p3, 1), 1.0 / 9.0, 1e~15)
          (* 100th prime is 541; point 1 coordinate 99 must equal 1/541 *)
          val s100 = Qmc.init {sequence = Qmc.Halton, dim = 100, scrambling = Qmc.Unscrambled, skip = 1}
          val (pt100, _) = Qmc.next s100
        in
          okSmall andalso approx (RealVector.sub (pt100, 99), 1.0 / 541.0, 1e~15)
        end),

      check ("faure/d5-exact-(0,3,5)-net-equidistribution", fn () =>
        let
          (* Faure in dim 5 uses prime base p = 5; first 5^3 = 125 points form an exact (0, 3, 5)-net *)
          val s0 = Qmc.init {sequence = Qmc.Faure, dim = 5, scrambling = Qmc.Unscrambled, skip = 0}
          val (pts, _) = Qmc.take (125, s0)
          fun checkPartition (e0, e1, e2, e3, e4) =
            let
              val s0 = intPow (5, e0)
              val s1 = intPow (5, e1)
              val s2 = intPow (5, e2)
              val s3 = intPow (5, e3)
              val s4 = intPow (5, e4)
              val counts = Array.array (125, 0)
              fun countPts i =
                if i >= 125 then ()
                else
                  let
                    val pt = Vector.sub (pts, i)
                    val b0 = Real.floor (RealVector.sub (pt, 0) * Real.fromInt s0 + 1e~12)
                    val b1 = Real.floor (RealVector.sub (pt, 1) * Real.fromInt s1 + 1e~12)
                    val b2 = Real.floor (RealVector.sub (pt, 2) * Real.fromInt s2 + 1e~12)
                    val b3 = Real.floor (RealVector.sub (pt, 3) * Real.fromInt s3 + 1e~12)
                    val b4 = Real.floor (RealVector.sub (pt, 4) * Real.fromInt s4 + 1e~12)
                    val id = (((b0 * s1 + b1) * s2 + b2) * s3 + b3) * s4 + b4
                  in
                    Array.update (counts, id, Array.sub (counts, id) + 1);
                    countPts (i + 1)
                  end
              val () = countPts 0
            in
              Array.all (fn c => c = 1) counts
            end
          fun loopA0 a0 =
            if a0 > 3 then true
            else
              let
                fun loopA1 a1 =
                  if a1 > 3 - a0 then true
                  else
                    let
                      fun loopA2 a2 =
                        if a2 > 3 - a0 - a1 then true
                        else
                          let
                            fun loopA3 a3 =
                              if a3 > 3 - a0 - a1 - a2 then true
                              else
                                let val a4 = 3 - a0 - a1 - a2 - a3
                                in checkPartition (a0, a1, a2, a3, a4) andalso loopA3 (a3 + 1) end
                          in
                            loopA3 0 andalso loopA2 (a2 + 1)
                          end
                    in
                      loopA2 0 andalso loopA1 (a1 + 1)
                    end
              in
                loopA1 0 andalso loopA0 (a0 + 1)
              end
        in
          loopA0 0
        end),

      check ("niederreiter/d3-exact-(1,7,3)-net-equidistribution", fn () =>
        let
          (* Niederreiter base-2 in dim 3 has irreducibles of degrees 1,1,2 -> t = 0+0+1 = 1.
             Among first 2^7 = 128 points, every dyadic box of volume 2^{-6} has exactly 2 points. *)
          val s0 = Qmc.init {sequence = Qmc.Niederreiter, dim = 3, scrambling = Qmc.Unscrambled, skip = 0}
          val (pts, _) = Qmc.take (128, s0)
          fun checkPartition (e0, e1, e2) =
            let
              val s0 = intPow (2, e0)
              val s1 = intPow (2, e1)
              val s2 = intPow (2, e2)
              val counts = Array.array (64, 0)
              fun countPts i =
                if i >= 128 then ()
                else
                  let
                    val pt = Vector.sub (pts, i)
                    val b0 = Real.floor (RealVector.sub (pt, 0) * Real.fromInt s0)
                    val b1 = Real.floor (RealVector.sub (pt, 1) * Real.fromInt s1)
                    val b2 = Real.floor (RealVector.sub (pt, 2) * Real.fromInt s2)
                    val id = (b0 * s1 + b1) * s2 + b2
                  in
                    Array.update (counts, id, Array.sub (counts, id) + 1);
                    countPts (i + 1)
                  end
              val () = countPts 0
            in
              Array.all (fn c => c = 2) counts
            end
          fun loopA0 a0 =
            if a0 > 6 then true
            else
              let
                fun loopA1 a1 =
                  if a1 > 6 - a0 then true
                  else checkPartition (a0, a1, 6 - a0 - a1) andalso loopA1 (a1 + 1)
              in
                loopA1 0 andalso loopA0 (a0 + 1)
              end
        in
          loopA0 0
        end)
    ]

  (* ---- 2. fastForward === repeated next across all 4 sequences x 3 scramblings ---- *)

  val fastForwardTests =
    let
      val seqs = [("Sobol", Qmc.Sobol), ("Halton", Qmc.Halton), ("Faure", Qmc.Faure), ("Niederreiter", Qmc.Niederreiter)]
      fun scramblings () = [
        ("Unscrambled", Qmc.Unscrambled),
        ("DigitalShift", Qmc.DigitalShift (Random.fromSeed 0w101)),
        ("OwenScramble", Qmc.OwenScramble (Random.fromSeed 0w202))
      ]
    in
      Test.describe "fastForward" (
        List.map (fn (sName, seq) =>
          check (sName ^ "/matches-repeated-next-and-skip", fn () =>
            List.all (fn (_, sc) =>
              let
                val base = Qmc.init {sequence = seq, dim = 6, scrambling = sc, skip = 0}
                val (allPts, _) = Qmc.take (150, base)
                fun checkAt k =
                  let
                    val ff = Qmc.fastForward (k, base)
                    val (pFF, ff1) = Qmc.next ff
                    val direct = Qmc.init {sequence = seq, dim = 6, scrambling = sc, skip = k}
                    val (pDir, _) = Qmc.next direct
                    val expected = Vector.sub (allPts, k)
                  in
                    Qmc.index ff = k andalso Qmc.index ff1 = k + 1
                    andalso sameVec (pFF, expected)
                    andalso sameVec (pDir, expected)
                    andalso vecInUnitCube pFF
                  end
              in
                List.all checkAt [0, 1, 7, 31, 32, 63, 64, 137]
              end)
            (scramblings ())))
        seqs
      )
    end

  (* ---- 3. Low-discrepancy convergence vs Monte Carlo ---- *)

  val convergenceTests =
    Test.describe "convergence" [
      check ("all-4-sequences-converge-faster-than-MC-on-smooth-4D-integrand", fn () =>
        let
          (* Exact integral of prod_{j=0}^3 (pi/2) sin(pi x_j) is 1.0 *)
          val n = 4096
          val errSobol = Real.abs (integrateQmc (Qmc.Sobol, 4, n, Qmc.Unscrambled, integrandSin4) - 1.0)
          val errHalton = Real.abs (integrateQmc (Qmc.Halton, 4, n, Qmc.Unscrambled, integrandSin4) - 1.0)
          val errFaure = Real.abs (integrateQmc (Qmc.Faure, 4, n, Qmc.Unscrambled, integrandSin4) - 1.0)
          val errNied = Real.abs (integrateQmc (Qmc.Niederreiter, 4, n, Qmc.Unscrambled, integrandSin4) - 1.0)
          (* Also check Sobol error shrinks cleanly from N=256 to N=4096 *)
          val errSobol256 = Real.abs (integrateQmc (Qmc.Sobol, 4, 256, Qmc.Unscrambled, integrandSin4) - 1.0)
          (* Compute average pseudorandom MC error across 10 seeds at N=4096 *)
          fun mcErr seed =
            let
              fun go (0, _, acc) = Real.abs (acc / Real.fromInt n - 1.0)
                | go (k, g, acc) =
                    let
                      val (x0, g1) = Random.real g
                      val (x1, g2) = Random.real g1
                      val (x2, g3) = Random.real g2
                      val (x3, g4) = Random.real g3
                      val pt = RealVector.fromList [x0, x1, x2, x3]
                    in
                      go (k - 1, g4, acc + integrandSin4 pt)
                    end
            in
              go (n, Random.fromSeed seed, 0.0)
            end
          val avgMcErr =
            List.foldl (fn (s, acc) => acc + mcErr s) 0.0
              [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8, 0w9, 0w10] / 10.0
        in
          errSobol < 0.002
          andalso errNied < 0.005
          andalso errHalton < 0.005
          andalso errFaure < 0.005
          andalso errSobol < errSobol256
          andalso errSobol * 3.0 < avgMcErr
        end),

      check ("owen-sobol-superconverges-on-smooth-3D-polynomial", fn () =>
        let
          val est = integrateQmc (Qmc.Sobol, 3, 1024, Qmc.OwenScramble (Random.fromSeed 0w777), integrandPoly3)
        in
          Real.abs (est - 1.0) < 0.005
        end)
    ]

  (* ---- 4. Scrambling unbiasedness & net preservation ---- *)

  val scramblingTests =
    Test.describe "scrambling" [
      check ("digitalShift-and-owenScramble-unbiased-across-all-4-sequences", fn () =>
        let
          (* Use complete net sizes: 2^8 = 256 for base-2/Halton, 3^5 = 243 for base-3 Faure *)
          val cases = [(Qmc.Sobol, 256), (Qmc.Halton, 256), (Qmc.Faure, 243), (Qmc.Niederreiter, 256)]
          val nReps = 32
          fun checkSeq (seq, nPts) =
            let
              fun meanEst mkSc =
                let
                  fun loop (r, acc) =
                    if r >= nReps then acc / Real.fromInt nReps
                    else
                      let
                        val g = Random.fromSeed (Word64.fromInt (1000 + r * 37))
                        val est = integrateQmc (seq, 3, nPts, mkSc g, integrandPoly3)
                      in
                        loop (r + 1, acc + est)
                      end
                in
                  loop (0, 0.0)
                end
              val meanDS = meanEst Qmc.DigitalShift
              val meanOwen = meanEst Qmc.OwenScramble
            in
              approx (meanDS, 1.0, 0.02) andalso approx (meanOwen, 1.0, 0.02)
            end
        in
          List.all checkSeq cases
        end),

      check ("owen-preserves-exact-net-stratification-Sobol-Niederreiter-Faure", fn () =>
        let
          fun check1DStrat (seq, dim, n) =
            let
              val s0 = Qmc.init {sequence = seq, dim = dim, scrambling = Qmc.OwenScramble (Random.fromSeed 0w999), skip = 0}
              val (pts, _) = Qmc.take (n, s0)
              fun checkDim j =
                let
                  val counts = Array.array (n, 0)
                  fun loop i =
                    if i >= n then Array.all (fn c => c = 1) counts
                    else
                      let
                        val x = RealVector.sub (Vector.sub (pts, i), j)
                        val b = Real.floor (x * Real.fromInt n)
                      in
                        if x < 0.0 orelse x >= 1.0 orelse b < 0 orelse b >= n then false
                        else (Array.update (counts, b, Array.sub (counts, b) + 1); loop (i + 1))
                      end
                in
                  loop 0
                end
              fun allDims j = if j >= dim then true else checkDim j andalso allDims (j + 1)
            in
              allDims 0
            end
          (* Owen/LMS-scrambled Niederreiter d=3 preserves exact (1, 7, 3)-net *)
          val niedOwenOk =
            let
              val s0 = Qmc.init {sequence = Qmc.Niederreiter, dim = 3,
                                 scrambling = Qmc.OwenScramble (Random.fromSeed 0w999), skip = 0}
              val (pts, _) = Qmc.take (128, s0)
              fun checkBox (e0, e1, e2) =
                let
                  val k0 = intPow (2, e0)
                  val k1 = intPow (2, e1)
                  val k2 = intPow (2, e2)
                  val counts = Array.array (64, 0)
                  fun loop i =
                    if i >= 128 then Array.all (fn c => c = 2) counts
                    else
                      let
                        val pt = Vector.sub (pts, i)
                        val b0 = Real.floor (RealVector.sub (pt, 0) * Real.fromInt k0)
                        val b1 = Real.floor (RealVector.sub (pt, 1) * Real.fromInt k1)
                        val b2 = Real.floor (RealVector.sub (pt, 2) * Real.fromInt k2)
                        val id = (b0 * k1 + b1) * k2 + b2
                      in
                        Array.update (counts, id, Array.sub (counts, id) + 1);
                        loop (i + 1)
                      end
                in
                  loop 0
                end
              fun loopA0 a0 =
                if a0 > 6 then true
                else
                  let
                    fun loopA1 a1 =
                      if a1 > 6 - a0 then true
                      else checkBox (a0, a1, 6 - a0 - a1) andalso loopA1 (a1 + 1)
                  in
                    loopA1 0 andalso loopA0 (a0 + 1)
                  end
            in
              loopA0 0
            end
        in
          check1DStrat (Qmc.Sobol, 8, 64)
          andalso check1DStrat (Qmc.Faure, 5, 125)
          andalso niedOwenOk
        end)
    ]

  (* ---- 5. Latin Hypercube Sampling & Domain errors ---- *)

  val lhsAndErrorTests =
    Test.describe "lhs-and-errors" [
      check ("lhs/centered-exact-midpoints-and-stratification", fn () =>
        let
          val d = 5
          val n = 20
          val (pts, rng1) = Qmc.latinHypercube {dim = d, n = n, centered = true, rng = Random.fromSeed 0w42}
          val (pts2, _) = Qmc.latinHypercube {dim = d, n = n, centered = true, rng = rng1}
          fun checkDim j =
            let
              val seen = Array.array (n, 0)
              fun loop i =
                if i >= n then Array.all (fn c => c = 1) seen
                else
                  let
                    val x = RealVector.sub (Vector.sub (pts, i), j)
                    val scaled = x * Real.fromInt n
                    val stratum = Real.floor scaled
                    val expX = (Real.fromInt stratum + 0.5) / Real.fromInt n
                  in
                    if stratum < 0 orelse stratum >= n orelse not (approx (x, expX, 1e~14)) then false
                    else (Array.update (seen, stratum, Array.sub (seen, stratum) + 1); loop (i + 1))
                  end
            in
              loop 0
            end
          fun allDims j = if j >= d then true else checkDim j andalso allDims (j + 1)
          (* Subsequent draw with updated rng must differ *)
          val differs = not (sameVec (Vector.sub (pts, 0), Vector.sub (pts2, 0)))
        in
          Vector.length pts = n andalso allDims 0 andalso differs
        end),

      check ("lhs/jittered-stratification-and-unit-cube", fn () =>
        let
          val d = 7
          val n = 50
          val (pts, _) = Qmc.latinHypercube {dim = d, n = n, centered = false, rng = Random.fromSeed 0w123}
          fun checkDim j =
            let
              val seen = Array.array (n, 0)
              fun loop i =
                if i >= n then Array.all (fn c => c = 1) seen
                else
                  let
                    val x = RealVector.sub (Vector.sub (pts, i), j)
                    val stratum = Real.floor (x * Real.fromInt n)
                  in
                    if x < 0.0 orelse x >= 1.0 orelse stratum < 0 orelse stratum >= n then false
                    else (Array.update (seen, stratum, Array.sub (seen, stratum) + 1); loop (i + 1))
                  end
            in
              loop 0
            end
          fun allDims j = if j >= d then true else checkDim j andalso allDims (j + 1)
          (* Verify jitter actually moves points off midpoints *)
          val offCenter =
            Real.abs (RealVector.sub (Vector.sub (pts, 0), 0) * Real.fromInt n
                      - (Real.fromInt (Real.floor (RealVector.sub (Vector.sub (pts, 0), 0) * Real.fromInt n)) + 0.5)) > 1e~9
        in
          Vector.length pts = n andalso allDims 0 andalso offCenter
        end),

      check ("domain-errors", fn () =>
        let
          val s = Qmc.init {sequence = Qmc.Sobol, dim = 2, scrambling = Qmc.Unscrambled, skip = 0}
        in
          raisesDomain (fn () => Qmc.init {sequence = Qmc.Sobol, dim = 0, scrambling = Qmc.Unscrambled, skip = 0})
          andalso raisesDomain (fn () => Qmc.init {sequence = Qmc.Halton, dim = ~1, scrambling = Qmc.Unscrambled, skip = 0})
          andalso raisesDomain (fn () => Qmc.init {sequence = Qmc.Sobol, dim = 1112, scrambling = Qmc.Unscrambled, skip = 0})
          andalso raisesDomain (fn () => Qmc.init {sequence = Qmc.Faure, dim = 3, scrambling = Qmc.Unscrambled, skip = ~1})
          andalso raisesDomain (fn () => Qmc.fastForward (~1, s))
          andalso raisesDomain (fn () => Qmc.take (~1, s))
          andalso raisesDomain (fn () => Qmc.latinHypercube {dim = 0, n = 5, centered = false, rng = Random.fromSeed 0w1})
          andalso raisesDomain (fn () => Qmc.latinHypercube {dim = 3, n = 0, centered = false, rng = Random.fromSeed 0w1})
          andalso Vector.length (#1 (Qmc.take (0, s))) = 0
        end)
    ]

  val tests =
    Test.describe "random/qmc" [
      katAndNetTests,
      fastForwardTests,
      convergenceTests,
      scramblingTests,
      lhsAndErrorTests
    ]
end

structure QmcTestMain = Main (struct val name = "random/qmc" val tests = QmcTest.tests end)
val () = QmcTestMain.main ()
