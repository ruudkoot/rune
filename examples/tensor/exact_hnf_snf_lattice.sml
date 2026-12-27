(* Standalone Rune-only example: Exact integer Diophantine linear systems
   and abelian group invariants Z^n / A Z^m via IntMat.hnfWithTransform,
   snfWithTransforms, kerInt, matrixQz, and charPoly. *)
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

  fun zMat (r, c, xs) : IntMat.t =
    IntMat.tabulate (r, c, fn (i, j) => IntInf.fromInt (List.nth (xs, i * c + j)))

  fun zVec (xs : int list) : IntMat.t =
    IntMat.fromCols (Vector.fromList [Vector.fromList (List.map IntInf.fromInt xs)])

  fun matToFlat (m : IntMat.t) : IntInf.int list =
    List.concat (List.map (fn r => Vector.foldr op:: [] r) (Vector.foldr op:: [] (IntMat.toRows m)))

  fun runExample () : unit =
    let
      val _ = print "=== 1. Column HNF & Diophantine System A x = b over Z ===\n"
      val a = zMat (2, 3, [2, 4, 6, 0, 3, 9])
      val {h, u} = IntMat.hnfWithTransform a
      val () = need (IntMat.rank a = 2, "rank = 2")
      val () = need (matToFlat (IntMat.mul (a, u)) = matToFlat h, "A * U = H")
      val () = need (IntInf.abs (IntMat.det u) = IntInf.fromInt 1, "|det U| = 1")

      (* Integer kernel of A: Z-basis of {x in Z^3 : A x = 0} *)
      val ker = IntMat.kerInt a
      val () = need (IntMat.cols ker = 1, "kernel rank = 1")
      val () = need (matToFlat (IntMat.mul (a, ker)) = [IntInf.fromInt 0, IntInf.fromInt 0], "A * k0 = 0")

      (* Solve Diophantine system A * x = b where b = [4, 6] lies in A Z^3:
         Since H = [0, 2, 0; 0, 0, 3], H * y = [4, 6] has particular solution y = [0, 2, 2],
         so x_p = U * y satisfies A * x_p = A * U * y = H * y = b! *)
      val y = zVec [0, 2, 2]
      val xp = IntMat.mul (u, y)
      val axp = IntMat.mul (a, xp)
      val () = need (matToFlat axp = [IntInf.fromInt 4, IntInf.fromInt 6], "A * xp = [4, 6]")

      val _ = print "=== 2. Smith Normal Form & Abelian Group Invariants ===\n"
      val relMat = zMat (3, 3, [2, 4, 4, ~6, 6, 12, 10, ~4, ~16])
      val {u = uS, v = vS, d = invariantFactors} = IntMat.snfWithTransforms relMat
      val s = IntMat.diagonal invariantFactors
      val () = need (Vector.foldr op:: [] invariantFactors = List.map IntInf.fromInt [12, 6, 2],
                     "Z^3 / M Z^3 ~= Z/12 + Z/6 + Z/2")
      val () = need (matToFlat (IntMat.mul (IntMat.mul (uS, relMat), vS)) = matToFlat s, "U * M * V = S")
      val () = need (IntInf.abs (IntMat.det uS) = IntInf.fromInt 1, "|det U_snf| = 1")
      val () = need (IntInf.abs (IntMat.det vS) = IntInf.fromInt 1, "|det V_snf| = 1")

      val _ = print "=== 3. Lattice Saturation (Q B) intersect Z^n ===\n"
      val subLat = zMat (2, 3, [2, 4, 6, 0, 3, 9])
      val satCols = IntMat.matrixQz (IntMat.transpose subLat, IntInf.fromInt 0)
      val sat = IntMat.transpose satCols
      val () = need (IntMat.size sat = (2, 3), "saturated lattice rank 2")
      (* Bottom-up column HNF of the saturated lattice has basis [1, 1, 0] and [~1, 0, 3] *)
      val () = need (matToFlat sat = List.map IntInf.fromInt [1, 1, 0, ~1, 0, 3], "canonical saturated basis")
      val () = need (Vector.foldr op:: [] (IntMat.snf sat) = [IntInf.fromInt 1, IntInf.fromInt 1], "saturated lattice has trivial invariant factors")

      val _ = print "=== 4. Characteristic Polynomial ===\n"
      val cp = IntMat.charPoly relMat
      val () = need (IntPoly.degree cp = 3 andalso IntPoly.lead cp = IntInf.fromInt 1, "monic degree 3")
    in
      print "exact_hnf_snf_lattice OK!\n"
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: exact_hnf_snf_lattice [--out DIR] [-h|--help]\n"
    | Run _ => runExample ()
end
