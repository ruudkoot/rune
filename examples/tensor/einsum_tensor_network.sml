(* Standalone Rune-only example: Einsum contraction path optimization
   comparing Naive, Greedy, and Optimal bitmask DP planners on matrix-chain,
   multi-head attention, and 4-node MPS tensor network contractions. *)
structure EinsumTensorNetworkExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("einsum_tensor_network failed: " ^ msg)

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

  fun runExample () : unit =
    let
      val _ = print "=== 1. Matrix-Chain Contraction Path Comparison ===\n"
      val m1 = Tensor.full TensorDtype.f64 ([64, 8], 0.25)
      val m2 = Tensor.full TensorDtype.f64 ([8, 48], 0.5)
      val m3 = Tensor.full TensorDtype.f64 ([48, 6], 0.125)
      val m4 = Tensor.full TensorDtype.f64 ([6, 40], 1.0)
      val spChain = Einsum.parse "ij,jk,kl,lm->im"
      val shps = [[64, 8], [8, 48], [48, 6], [6, 40]]

      val pNaive = Einsum.plan {strategy = Einsum.Naive} (spChain, shps)
      val pGreedy = Einsum.plan {strategy = Einsum.Greedy} (spChain, shps)
      val pOpt = Einsum.plan {strategy = Einsum.Optimal} (spChain, shps)
      val () = print ("  Naive FLOPs:   " ^ IntInf.toString (#totalFlops pNaive) ^ "\n")
      val () = print ("  Greedy FLOPs:  " ^ IntInf.toString (#totalFlops pGreedy) ^ "\n")
      val () = print ("  Optimal FLOPs: " ^ IntInf.toString (#totalFlops pOpt) ^ "\n")
      val () = need (IntInf.< (#totalFlops pOpt, #totalFlops pNaive), "Optimal beats Naive on chain")

      val outN = Einsum.contract {strategy = Einsum.Naive} (spChain, [m1, m2, m3, m4])
      val outG = Einsum.contract {strategy = Einsum.Greedy} (spChain, [m1, m2, m3, m4])
      val outO = Einsum.contract {strategy = Einsum.Optimal} (spChain, [m1, m2, m3, m4])
      val () = need (Tensor.allClose {rtol = 1e~12, atol = 1e~12, equalNan = false} (outN, outO), "Naive == Optimal")
      val () = need (Tensor.allClose {rtol = 1e~12, atol = 1e~12, equalNan = false} (outG, outO), "Greedy == Optimal")

      val _ = print "=== 2. Multi-Head Attention + Projection ===\n"
      val q = Tensor.ones TensorDtype.f64 [2, 4, 8, 16]
      val k = Tensor.ones TensorDtype.f64 [2, 4, 12, 16]
      val v = Tensor.ones TensorDtype.f64 [2, 4, 12, 16]
      val w = Tensor.ones TensorDtype.f64 [4, 16, 32]
      val attn = Einsum.einsumWith {strategy = Einsum.Optimal} ("bhqd,bhkd,bhkv,hvo->bhqo", [q, k, v, w])
      val () = need (Tensor.shape attn = [2, 4, 8, 32], "attention shape")

      val _ = print "=== 3. 4-Node MPS Tensor Network ===\n"
      val a0 = Tensor.ones TensorDtype.f64 [2, 8]
      val a1 = Tensor.ones TensorDtype.f64 [8, 3, 12]
      val a2 = Tensor.ones TensorDtype.f64 [12, 3, 8]
      val a3 = Tensor.ones TensorDtype.f64 [8, 2]
      val mps = Einsum.einsumWith {strategy = Einsum.Optimal} ("ia,ajb,bkc,cd->ijkd", [a0, a1, a2, a3])
      val () = need (Tensor.shape mps = [2, 3, 3, 2], "MPS shape")

      val _ = print "=== 4. tensordot, kron, outer, inner ===\n"
      val td = Einsum.tensordot {axesA = [1, 2], axesB = [1, 0]} (a1, a2)
      val () = need (Tensor.shape td = [8, 8], "tensordot shape")
      val kr = Einsum.kron (Tensor.identity TensorDtype.f64 2, Tensor.full TensorDtype.f64 ([2, 2], 3.0))
      val () = need (Tensor.shape kr = [4, 4], "kron shape")
    in
      print "einsum_tensor_network OK!\n"
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: einsum_tensor_network [--out DIR] [-h|--help]\n"
    | Run _ => runExample ()
end
