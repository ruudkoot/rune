(* libraries: test/unit random tensor autograd nn nn/onnx nn/llm *)
(* Pure-SML benchmark suite measuring Blas GEMM (F64/F32/F16/BF16), Conv2d,
   tiled Flash SDPA, GradLapack, OnnxRuntime, and GgufQuant Q4_K/Q8_0 matMul
   throughput. Wrapped in Test + Main so it prints deterministic timing lines
   AND a standard PASS summary line (bin/rune-test compatible, < 5s total). *)
structure NnBench =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure GL = GradLapack
  structure GQ = GgufQuant

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val r = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (r, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun fmtRate (ops : real, unitLabel : string) : string =
    if ops >= 1.0e9 then fmt 2 (ops / 1.0e9) ^ " G " ^ unitLabel ^ "/s"
    else if ops >= 1.0e6 then fmt 2 (ops / 1.0e6) ^ " M " ^ unitLabel ^ "/s"
    else if ops >= 1.0e3 then fmt 1 (ops / 1.0e3) ^ " k " ^ unitLabel ^ "/s"
    else fmt 1 ops ^ " " ^ unitLabel ^ "/s"

  fun reportBench (name : string, ms : real, amount : real, unitLabel : string, info : string) : unit =
    print ("BENCH " ^ name ^ " | " ^ fmt 2 ms ^ " ms | "
           ^ fmtRate (ratePerSec (amount, ms), unitLabel) ^ " | " ^ info ^ "\n")

  fun benchBlasGemm () =
    let
      val n = 64
      val dn = Real.fromInt n
      val flops = 2.0 * dn * dn * dn
      val (a64, g1) = T.randNormal {mean = 0.0, std = 1.0} [n, n] (Random.fromSeed 0w11)
      val (b64, _) = T.randNormal {mean = 0.0, std = 1.0} [n, n] g1

      val a32 = T.cast D.f32 a64
      val b32 = T.cast D.f32 b64
      val a16 = T.cast D.f16 a64
      val b16 = T.cast D.f16 b64
      val abf = T.cast D.bf16 a64
      val bbf = T.cast D.bf16 b64

      val (c64, ms64) = timeMs (fn () => Blas.matmul (a64, b64))
      val (c32, ms32) = timeMs (fn () => Blas.matmul (a32, b32))
      val (c16, ms16) = timeMs (fn () => Blas.matmul (a16, b16))
      val (cbf, msbf) = timeMs (fn () => Blas.matmul (abf, bbf))
    in
      reportBench ("blas_gemm_f64", ms64, flops, "FLOP", "64x64x64");
      reportBench ("blas_gemm_f32", ms32, flops, "FLOP", "64x64x64");
      reportBench ("blas_gemm_f16", ms16, flops, "FLOP", "64x64x64");
      reportBench ("blas_gemm_bf16", msbf, flops, "FLOP", "64x64x64");
      Expect.that ("gemm F64 shape", T.shape c64 = [n, n]);
      Expect.that ("gemm F32 shape", T.shape c32 = [n, n]);
      Expect.that ("gemm F16 shape", T.shape c16 = [n, n]);
      Expect.that ("gemm BF16 shape", T.shape cbf = [n, n])
    end

  fun benchConv2d () =
    let
      val (x, g1) = T.randNormal {mean = 0.0, std = 1.0} [2, 8, 16, 16] (Random.fromSeed 0w21)
      val (w, _) = T.randNormal {mean = 0.0, std = 0.2} [16, 8, 3, 3] g1
      val b = T.zeros D.f64 [16]
      (* 2 * N * Cout * H * W * Cin * kH * kW *)
      val flops = 2.0 * 2.0 * 16.0 * 16.0 * 16.0 * 8.0 * 9.0
      val ((y, gx), ms) = timeMs (fn () =>
        A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false}
            (NnConv.conv2dFn {stride = (1, 1), padding = (1, 1), dilation = (1, 1), groups = 1}
               {input = vx, weight = A.const w, bias = SOME (A.const b)})) x)
    in
      reportBench ("conv2d_fwd_bwd_f64", ms, flops * 3.0, "FLOP", "[2,8,16,16]->[2,16,16,16] k3x3");
      Expect.that ("conv2d finite", Real.isFinite (T.item y) andalso T.shape gx = [2, 8, 16, 16])
    end

  fun benchFlashSdpa () =
    let
      val (q, g1) = T.randNormal {mean = 0.0, std = 0.5} [2, 4, 32, 16] (Random.fromSeed 0w31)
      val (k, g2) = T.randNormal {mean = 0.0, std = 0.5} [2, 2, 32, 16] g1
      val (v, _) = T.randNormal {mean = 0.0, std = 0.5} [2, 2, 32, 16] g2
      val opts : NnAttention.sdpa_opts = {
        scale = NONE, causal = true, slidingWindow = NONE, dropoutP = 0.0,
        blockSizeQ = SOME 16, blockSizeKv = SOME 16
      }
      val flops = 4.0 * 2.0 * 4.0 * 32.0 * 32.0 * 16.0
      val ((y, gq), ms) = timeMs (fn () =>
        A.valueAndGrad (fn vq =>
          A.sum {axes = NONE, keepdims = false}
            (NnAttention.sdpa opts {q = vq, k = A.const k, v = A.const v, mask = NONE})) q)
    in
      reportBench ("flash_sdpa_tiled_gqa", ms, flops * 3.0, "FLOP", "B=2,Hq=4,Hkv=2,S=32,D=16");
      Expect.that ("sdpa finite", Real.isFinite (T.item y) andalso T.shape gq = [2, 4, 32, 16])
    end

  fun benchGradLapack () =
    let
      val n = 16
      val (raw, _) = T.randNormal {mean = 0.0, std = 0.5} [n, n] (Random.fromSeed 0w41)
      val spd = T.add (Blas.matmul (raw, T.transpose2d raw),
                       T.mul (T.scalar D.f64 4.0, T.identity D.f64 n))
      val rhs = T.ones D.f64 [n, 2]
      val ((y, gSpd), ms) = timeMs (fn () =>
        A.valueAndGrad (fn vk =>
          let
            val l = GL.cholesky {uplo = Lapack.Lower} vk
            val {logabsdet, ...} = GL.slogdet vk
            val sol = GL.solve (vk, A.const rhs)
          in
            A.add (logabsdet,
              A.add (A.sum {axes = NONE, keepdims = false} sol,
                     A.scale (1.0e~6, A.sum {axes = NONE, keepdims = false} l)))
          end) spd)
    in
      reportBench ("grad_lapack_chol_slogdet_solve", ms, 3.0, "op", "16x16 SPD fwd+bwd");
      Expect.that ("grad_lapack finite", Real.isFinite (T.item y) andalso T.shape gSpd = [n, n])
    end

  fun benchOnnxRuntime () =
    let
      val (x, g1) = T.randNormal {mean = 0.0, std = 1.0} [4, 32] (Random.fromSeed 0w51)
      val (w1, g2) = T.randNormal {mean = 0.0, std = 0.2} [64, 32] g1
      val b1 = T.zeros D.f32 [64]
      val (w2, _) = T.randNormal {mean = 0.0, std = 0.2} [16, 64] g2
      val b2 = T.zeros D.f32 [16]
      val params = ParamTree.fromList [
        ("0.weight", T.cast D.f32 w1), ("0.bias", b1),
        ("2.weight", T.cast D.f32 w2), ("2.bias", b2)
      ]
      val model = OnnxOpt.optimize OnnxOpt.O2
        (OnnxExport.exportSequential {
          opset = 17, modelName = "bench_mlp", inputName = "x",
          inputShape = [4, 32], dtype = Onnx.DT_FLOAT
        } [
          OnnxExport.SpecLinear {inFeatures = 32, outFeatures = 64, bias = true},
          OnnxExport.SpecRelu,
          OnnxExport.SpecLinear {inFeatures = 64, outFeatures = 16, bias = true}
        ] params)
      val sess = OnnxRuntime.createSession NnLimits.defaultLimits model
      val xDyn = DynTensor.F32 (T.cast D.f32 x)
      val flops = 2.0 * 4.0 * (32.0 * 64.0 + 64.0 * 16.0)
      val (outs, ms) = timeMs (fn () => OnnxRuntime.run sess [("x", xDyn)])
      val outT = case outs of [(_, d)] => DynTensor.unpackExn D.f32 d | _ => raise Fail "arity"
    in
      reportBench ("onnx_runtime_mlp_f32", ms, flops, "FLOP", "[4,32]->64->16");
      Expect.that ("onnx_runtime shape", T.shape outT = [4, 16])
    end

  fun benchGgufQuantMatMul () =
    let
      val (wRaw, g1) = T.randNormal {mean = 0.0, std = 0.2} [64, 256] (Random.fromSeed 0w61)
      val (xRaw, _) = T.randNormal {mean = 0.0, std = 1.0} [8, 256] g1
      val w32 = T.cast D.f32 wRaw
      val x32 = T.cast D.f32 xRaw
      val wQ8 = GQ.quantize GQ.Q8_0 w32
      val wQ4k = GQ.quantize GQ.Q4_K w32
      val flops = 2.0 * 8.0 * 64.0 * 256.0
      val (yQ8, msQ8) = timeMs (fn () => GQ.matMul (wQ8, x32))
      val (yQ4k, msQ4k) = timeMs (fn () => GQ.matMul (wQ4k, x32))
    in
      reportBench ("gguf_q8_0_matmul", msQ8, flops, "FLOP", "[8,256]x[64,256]^T");
      reportBench ("gguf_q4_k_matmul", msQ4k, flops, "FLOP", "[8,256]x[64,256]^T");
      Expect.that ("gguf q8_0 shape", T.shape yQ8 = [8, 64]);
      Expect.that ("gguf q4_k shape", T.shape yQ4k = [8, 64])
    end

  val tests =
    Test.describe "nn/bench"
      [Test.it "blas-gemm-f64-f32-f16-bf16" benchBlasGemm,
       Test.it "conv2d-fwd-bwd" benchConv2d,
       Test.it "flash-sdpa-tiled" benchFlashSdpa,
       Test.it "grad-lapack" benchGradLapack,
       Test.it "onnx-runtime" benchOnnxRuntime,
       Test.it "gguf-quant-q4k-q80-matmul" benchGgufQuantMatMul]
end

structure NnBenchMain =
  Main (struct val name = "nn/bench" val tests = NnBench.tests end)
val () = NnBenchMain.main ()
