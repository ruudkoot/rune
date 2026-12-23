(* Standalone Rune-only example:
   Learn a complex spectral transfer filter H(w) in C^{N/2+1} end-to-end by
   conjugate-Wirtinger gradient descent using `GradFft.rfft` / `GradFft.irfft`
   and `lib/autograd`, recovering a target causal impulse response from noisy
   input/output pairs and verifying exact 2nd-order `Autograd.hvp` curvature.
   Supports -h/--help and optional --out DIR (ignored). *)
structure AutogradFourierFilterExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure C = Complex

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("autograd_fourier_filter failed: " ^ msg)

  fun fmtFix (n : int, x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME n)) x)

  fun fmtSci (x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME 3)) x)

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

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: autograd_fourier_filter [-h|--help]\n"
    | Run =>
        let
          val n = 64
          val nBins = n div 2 + 1
          val nBatch = 16

          (* 1. Ground-truth damped resonant impulse response & its RFFT spectrum *)
          val hTrue = T.tabulate D.f64 ([n], fn [k] =>
            let
              val fk = Real.fromInt k
              val decay = Math.exp (~0.18 * fk)
              val osc = Math.cos (0.55 * fk) - 0.35 * Math.sin (0.95 * fk)
            in
              if k < 24 then decay * osc else 0.0
            end
            | _ => 0.0)
          val specTrue = Fft.rfft hTrue (* [33] c128 *)

          (* 2. Generate noisy input/output pairs: y_b = irfft(rfft(x_b) * specTrue) + noise *)
          val rng0 = Random.fromSeed 0w20261222
          val (xBatch, rng1) = T.randNormal {mean = 0.0, std = 1.0} [nBatch, n] rng0
          val (obsNoise, rng2) = T.randNormal {mean = 0.0, std = 0.015} [nBatch, n] rng1
          val xSpec = Fft.rfft xBatch
          val yClean = Fft.irfft (SOME n) (T.mul (xSpec, T.unsqueeze (specTrue, 0)))
          val yObs = T.add (yClean, obsNoise)

          (* 3. Differentiable spectral forward model & MSE loss over C128 *)
          fun lossFn (hParam : A.c128) : A.f64 =
            let
              val yPred = GradFft.irfft (SOME n) (A.mul (A.const xSpec, A.unsqueeze (hParam, 0)))
              val diff = A.sub (yPred, A.const yObs)
            in
              A.mean {axes = NONE, keepdims = false} (A.mul (diff, diff))
            end

          (* Conjugate-Wirtinger Adam optimization *)
          val h0 = T.ones D.c128 [nBins]
          val m0 = T.zeros D.c128 [nBins]
          val v0 = T.zeros D.f64 [nBins]
          val lr = 0.08
          val beta1 = 0.9
          val beta2 = 0.999
          val eps = 1.0e~8
          val (loss0T, _) = A.valueAndGrad lossFn h0
          val loss0 = T.item loss0T

          fun step (t : int, h : T.c128, m : T.c128, v : T.f64)
              : real * T.c128 =
            if t > 180 then
              let val (lT, _) = A.valueAndGrad lossFn h
              in (T.item lT, h) end
            else
              let
                val (_, g) = A.valueAndGrad lossFn h
                val b1C = T.scalar D.c128 {re = beta1, im = 0.0}
                val omB1C = T.scalar D.c128 {re = 1.0 - beta1, im = 0.0}
                val m' = T.add (T.mul (b1C, m), T.mul (omB1C, g))
                val gSq = T.mul (T.absC128 g, T.absC128 g)
                val v' = T.add (T.mul (T.scalar D.f64 beta2, v),
                                T.mul (T.scalar D.f64 (1.0 - beta2), gSq))
                val bc1 = 1.0 - Math.pow (beta1, Real.fromInt t)
                val bc2 = 1.0 - Math.pow (beta2, Real.fromInt t)
                val mHat = T.div (m', T.scalar D.c128 {re = bc1, im = 0.0})
                val vHat = T.div (v', T.scalar D.f64 bc2)
                val denom = T.add (T.sqrt vHat, T.scalar D.f64 eps)
                val upd = T.div (T.mul (T.scalar D.c128 {re = lr, im = 0.0}, mHat),
                                 T.cast D.c128 denom)
                val h' = T.sub (h, upd)
              in
                step (t + 1, h', m', v')
              end

          val (lossFinal, hLearnedSpec) = step (1, h0, m0, v0)
          val () = need (Real.isFinite lossFinal andalso lossFinal < 0.01 * loss0,
                         "Spectral filter failed to converge: loss0=" ^ fmtSci loss0
                         ^ " lossFinal=" ^ fmtSci lossFinal)

          val hLearned = Fft.irfft (SOME n) hLearnedSpec
          val irDiff = T.sub (hLearned, hTrue)
          val irRelErr =
            T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} irDiff)
            / T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} hTrue)
          val () = need (Real.isFinite irRelErr andalso irRelErr < 0.05,
                         "Recovered impulse response relative L2 error too high: " ^ fmtFix (4, irRelErr))

          (* 4. Verify 2nd-order complex Wirtinger HVP via GradFft.rfft/irfft *)
          fun rfftEnergyLoss (xVar : A.f64) : A.f64 =
            let
              val z = GradFft.rfft xVar
              val w = A.mul (z, A.const hLearnedSpec)
            in
              A.sum {axes = NONE, keepdims = false} (A.absSqC128 w)
            end
          val (xProbe, rng3) = T.randNormal {mean = 0.0, std = 1.0} [n] rng2
          val (vDir, _) = T.randNormal {mean = 0.0, std = 0.5} [n] rng3
          val hvExact = A.hvp rfftEnergyLoss (xProbe, vDir)
          val fdEps = 1.0e~5
          val gp = A.grad rfftEnergyLoss (T.add (xProbe, T.mul (T.scalar D.f64 fdEps, vDir)))
          val gm = A.grad rfftEnergyLoss (T.sub (xProbe, T.mul (T.scalar D.f64 fdEps, vDir)))
          val hvFd = T.mul (T.scalar D.f64 (0.5 / fdEps), T.sub (gp, gm))
          val hvpErr = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false}
                                 (T.sub (hvExact, hvFd)))
          val () = need (Real.isFinite hvpErr andalso hvpErr < 1.0e~5,
                         "2nd-order GradFft HVP mismatch: " ^ fmtSci hvpErr)
        in
          print ("autograd_fourier_filter PASS: N=" ^ Int.toString n
                 ^ " bins=" ^ Int.toString nBins
                 ^ " loss=" ^ fmtSci loss0 ^ "->" ^ fmtSci lossFinal
                 ^ " irRelL2Err=" ^ fmtFix (4, irRelErr)
                 ^ " hvpErr=" ^ fmtSci hvpErr ^ "\n")
        end
end

val () = AutogradFourierFilterExample.main ()
