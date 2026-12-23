(* Standalone Rune-only example: Quantized F16/BF16/F32 MLP weights
   serialized via TensorSafetensors and TensorNpz, loaded and dequantized
   to F32 for batched Blas.gemm + ReLU + Tensor.softmax inference, with
   output predictions round-tripped through TensorNpy.
   Supports --out DIR (or --out=DIR) and -h/--help. *)
structure SafetensorsMlpInferenceExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("safetensors_mlp_inference failed: " ^ msg)

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) = loop (rest, SOME dir)
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then loop (rest, SOME (String.extract (arg, 6, NONE)))
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun runInDir (dir : string) : unit =
    let
      val lim = TensorError.defaultLimits

      (* Build mixed-precision MLP weights: F16 hidden layer, BF16 output layer, F32 biases *)
      val w1F16 = Tensor.cast TensorDtype.f16 (Tensor.fromList TensorDtype.f64 ([4, 6], [
        0.5, ~0.2, 0.1, 0.4, ~0.3, 0.2,
        ~0.3, 0.6, 0.2, ~0.1, 0.4, ~0.2,
        0.1, 0.3, 0.7, ~0.4, 0.2, 0.5,
        ~0.2, 0.1, ~0.3, 0.6, 0.5, ~0.1
      ]))
      val b1F32 = Tensor.cast TensorDtype.f32 (Tensor.fromList TensorDtype.f64 ([1, 6], [0.1, 0.0, ~0.1, 0.2, 0.0, 0.1]))
      val w2BF16 = Tensor.cast TensorDtype.bf16 (Tensor.fromList TensorDtype.f64 ([6, 3], [
        0.4, ~0.3, 0.1,
        ~0.2, 0.5, 0.2,
        0.3, 0.1, ~0.4,
        0.2, ~0.2, 0.6,
        ~0.1, 0.4, 0.3,
        0.5, 0.2, ~0.2
      ]))
      val b2F32 = Tensor.cast TensorDtype.f32 (Tensor.fromList TensorDtype.f64 ([1, 3], [0.0, 0.1, ~0.1]))

      val stPath = OS.Path.concat (dir, "mlp_weights.safetensors")
      val npzPath = OS.Path.concat (dir, "inputs.npz")
      val npyPath = OS.Path.concat (dir, "probs.npy")

      val () = TensorSafetensors.writeFile (stPath, {
        metadata = [("arch", "2-layer-mlp"), ("quant", "f16+bf16")],
        tensors = [
          ("w1", DynTensor.F16 w1F16),
          ("b1", DynTensor.F32 b1F32),
          ("w2", DynTensor.BF16 w2BF16),
          ("b2", DynTensor.F32 b2F32)
        ]
      })

      val batchX = Tensor.cast TensorDtype.f32 (Tensor.fromList TensorDtype.f64 ([3, 4], [
        1.0, 0.0, ~1.0, 0.5,
        ~0.5, 1.5, 0.2, ~0.3,
        0.2, 0.4, 0.8, 1.2
      ]))
      val () = TensorNpz.writeFile {compress = true} (npzPath, [("x", DynTensor.F32 batchX)])

      (* Load weights from .safetensors and inputs from .npz *)
      val loadedSt = TensorSafetensors.readFile lim stPath
      val loadedNpz = TensorNpz.readFile lim npzPath
      fun findDyn (nm, []) = raise Fail ("missing tensor " ^ nm)
        | findDyn (nm, (k, v) :: rest) = if k = nm then v else findDyn (nm, rest)

      val w1 = Tensor.cast TensorDtype.f32 (DynTensor.unpackExn TensorDtype.f16 (findDyn ("w1", #tensors loadedSt)))
      val b1 = DynTensor.unpackExn TensorDtype.f32 (findDyn ("b1", #tensors loadedSt))
      val w2 = Tensor.cast TensorDtype.f32 (DynTensor.unpackExn TensorDtype.bf16 (findDyn ("w2", #tensors loadedSt)))
      val b2 = DynTensor.unpackExn TensorDtype.f32 (findDyn ("b2", #tensors loadedSt))
      val x = DynTensor.unpackExn TensorDtype.f32 (findDyn ("x", loadedNpz))

      (* Forward pass: ReLU(x @ w1 + b1) @ w2 + b2 -> softmax *)
      val hPre = Tensor.add (Blas.matmul (x, w1), b1)
      val hAct = Tensor.maximum (hPre, Tensor.zerosLike hPre)
      val logits = Tensor.add (Blas.matmul (hAct, w2), b2)
      val probs = Tensor.softmax {axis = 1} logits
      val () = need (Tensor.shape probs = [3, 3], "probs shape [3, 3]")

      (* Verify every row of softmax sums to 1.0 *)
      val rowSums = Tensor.cast TensorDtype.f64 (Tensor.sum {axes = SOME [1], keepdims = false} probs)
      val () = need (Tensor.allClose {rtol = 1e~5, atol = 1e~5, equalNan = false}
                 (rowSums, Tensor.ones TensorDtype.f64 [3]), "softmax rows sum to 1")

      (* Save predictions as .npy and reload *)
      val () = TensorNpy.writeFile (npyPath, DynTensor.F32 probs)
      val reloaded = DynTensor.unpackExn TensorDtype.f32 (TensorNpy.readFile lim npyPath)
      val () = need (Tensor.allClose {rtol = 0.0, atol = 0.0, equalNan = false} (probs, reloaded), "npy prediction roundtrip")
    in
      print ("  safetensors + npz + npy MLP inference OK in " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: safetensors_mlp_inference [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "safetensors_mlp_inference OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "safetensors_mlp_inference OK!\n")
end
