(* Standalone Rune-only example: Exact integer Diophantine linear systems
   and abelian group invariants Z^n / A Z^m via ExactLinAlg.hnfWithTransform,
   snfWithTransforms, intKernel, saturate, and charPoly. *)
structure ExactHnfSnfLatticeExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("exact_hnf_snf_lattice failed: " ^ msg)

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

  fun zMat (r, c, xs) = Tensor.fromList TensorDtype.intInf ([r, c], List.map IntInf.fromInt xs)

  fun runExample () : unit =
    let
      val _ = print "=== 1. Column HNF & Diophantine System A x = b over Z ===\n"
      val a = zMat (2, 3, [2, 4, 6, 0, 3, 9])
      val {h, u, rank} = ExactLinAlg.hnfWithTransform ExactLinAlg.ColHnf a
      val () = need (rank = 2, "rank = 2")
      val () = need (Tensor.toList (Blas.matmul (a, u)) = Tensor.toList h, "A * U = H")
      val () = need (IntInf.abs (ExactLinAlg.bareissDet u) = IntInf.fromInt 1, "|det U| = 1")

      (* Integer kernel of A: Z-basis of {x in Z^3 : A x = 0} *)
      val ker = ExactLinAlg.intKernel a
      val () = need (List.length ker = 1, "kernel rank = 1")
      val k0 = hd ker
      val () = need (Tensor.toList (Blas.mv (a, k0)) = [IntInf.fromInt 0, IntInf.fromInt 0], "A * k0 = 0")

      (* Solve Diophantine system A * x = b where b = [4, 6] lies in A Z^3:
         Since H = [0, 2, 0; 0, 0, 3], H * y = [4, 6] has particular solution y = [0, 2, 2],
         so x_p = U * y satisfies A * x_p = A * U * y = H * y = b! *)
      val y = Tensor.fromList TensorDtype.intInf ([3], List.map IntInf.fromInt [0, 2, 2])
      val xp = Blas.mv (u, y)
      val axp = Blas.mv (a, xp)
      val () = need (Tensor.toList axp = [IntInf.fromInt 4, IntInf.fromInt 6], "A * xp = [4, 6]")

      val _ = print "=== 2. Smith Normal Form & Abelian Group Invariants ===\n"
      val relMat = zMat (3, 3, [2, 4, 4, ~6, 6, 12, 10, ~4, ~16])
      val {s, u = uS, v = vS, invariantFactors} = ExactLinAlg.snfWithTransforms relMat
      val () = need (invariantFactors = List.map IntInf.fromInt [2, 6, 12], "Z^3 / M Z^3 ~= Z/2 + Z/6 + Z/12")
      val () = need (Tensor.toList (Blas.matmul (Blas.matmul (uS, relMat), vS)) = Tensor.toList s, "U * M * V = S")
      val () = need (IntInf.abs (ExactLinAlg.bareissDet uS) = IntInf.fromInt 1, "|det U_snf| = 1")
      val () = need (IntInf.abs (ExactLinAlg.bareissDet vS) = IntInf.fromInt 1, "|det V_snf| = 1")

      val _ = print "=== 3. Lattice Saturation (Q B) intersect Z^n ===\n"
      val subLat = zMat (2, 3, [2, 4, 6, 0, 3, 9])
      val sat = ExactLinAlg.saturate subLat
      val () = need (Tensor.shape sat = [2, 3], "saturated lattice rank 2")
      (* Row 1 [0, 3, 9] divides by 3 -> [0, 1, 3], row 0 [2, 4, 6] divides by 2 -> [1, 2, 3] - 2*[0,1,3] = [1, 0, -3] *)
      val () = need (Tensor.toList sat = List.map IntInf.fromInt [1, 0, ~3, 0, 1, 3], "canonical saturated basis")

      val _ = print "=== 4. Berkowitz Characteristic Polynomial ===\n"
      val cp = ExactLinAlg.charPoly relMat
      val () = need (Vector.length cp = 4 andalso Vector.sub (cp, 3) = IntInf.fromInt 1, "monic degree 3")
    in
      print "exact_hnf_snf_lattice OK!\n"
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: exact_hnf_snf_lattice [--out DIR] [-h|--help]\n"
    | Run _ => runExample ()
end
