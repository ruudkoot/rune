(* Standalone Rune-only example: Complex unitary time evolution
   |psi(t)> = exp(-i * t * H) |psi(0)> on a 2D sparse tight-binding Hamiltonian
   via SparseFunc.expmvGrid and SparseFunc.action, verifying L2 norm and
   energy conservation and cross-checking against dense Lapack.expm on a small
   grid. Supports --out DIR and -h/--help. *)
structure SchrodingerExpmvExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("schrodinger_expmv failed: " ^ msg)

  fun fmtE (x : real) : string = Real.fmt (StringCvt.SCI (SOME 3)) x

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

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
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  (* Build Hermitian 2D Hamiltonian H with harmonic trap + magnetic Peierls phase *)
  fun buildHamiltonian2D (g : int) : SparseMat.c128 * SparseMat.c128 =
    let
      val n = g * g
      fun c (re, im) : TensorDtype.complex128 = {re = re, im = im}
      val hb = SparseBuild.CooBuilder.create TensorDtype.c128 (n, n)
      val ab = SparseBuild.CooBuilder.create TensorDtype.c128 (n, n)
      val half = 0.5 * Real.fromInt (g - 1)
      fun pushBoth (r, col, z as {re, im}) =
        (SparseBuild.CooBuilder.push (hb, r, col, z);
         (* -i * (re + i im) = im - i re *)
         SparseBuild.CooBuilder.push (ab, r, col, c (im, ~re)))
      fun lpR r =
        if r >= g then ()
        else
          let
            fun lpC cIdx =
              if cIdx >= g then ()
              else
                let
                  val u = r * g + cIdx
                  val dx = Real.fromInt cIdx - half
                  val dy = Real.fromInt r - half
                  val pot = 2.0 + 0.15 * (dx * dx + dy * dy)
                  val () = pushBoth (u, u, c (pot, 0.0))
                  val () =
                    if cIdx + 1 < g then
                      let
                        val phase = 0.1 * dy
                        val hop = c (~0.5 * Math.cos phase, ~0.5 * Math.sin phase)
                        val hopConj = c (~0.5 * Math.cos phase, 0.5 * Math.sin phase)
                      in
                        pushBoth (u, u + 1, hop);
                        pushBoth (u + 1, u, hopConj)
                      end
                    else ()
                  val () =
                    if r + 1 < g then
                      (pushBoth (u, u + g, c (~0.5, 0.0));
                       pushBoth (u + g, u, c (~0.5, 0.0)))
                    else ()
                in
                  lpC (cIdx + 1)
                end
          in
            lpC 0; lpR (r + 1)
          end
    in
      lpR 0;
      (SparseBuild.CooBuilder.toCsr SparseBuild.Sum hb,
       SparseBuild.CooBuilder.toCsr SparseBuild.Sum ab)
    end

  fun cNorm2 (v : Tensor.c128) : real =
    Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} v)

  fun expectEnergy (hMat : SparseMat.c128, psi : Tensor.c128) : real =
    let
      val hPsi = SparseMat.matVec (hMat, psi)
      val n = Tensor.dim (psi, 0)
      fun acc i s =
        if i >= n then s
        else
          let
            val {re = ar, im = ai} = Tensor.get (psi, [i])
            val {re = br, im = bi} = Tensor.get (hPsi, [i])
          in
            acc (i + 1) (s + (ar * br + ai * bi))
          end
    in
      acc 0 0.0
    end

  fun runInDir (dir : string) : unit =
    let
      val _ = print "=== 1. Dense Lapack.expm Cross-Check on 3x3 Quantum Grid ===\n"
      val (hSmall, aSmall) = buildHamiltonian2D 3
      val psiSmall0Raw = Tensor.tabulate TensorDtype.c128 ([9], fn (i :: _) =>
        {re = Math.exp (~0.3 * Real.fromInt (i - 4) * Real.fromInt (i - 4)), im = 0.1 * Real.fromInt i}
        | [] => {re = 0.0, im = 0.0})
      val normSmall0 = cNorm2 psiSmall0Raw
      val psiSmall0 = Tensor.map TensorDtype.c128
        (fn {re, im} => {re = re / normSmall0, im = im / normSmall0}) psiSmall0Raw

      val tFinalSmall = 0.8
      val psiExpmv = SparseFunc.expmv SparseFunc.defaultExpmvOptions {
        a = aSmall, t = tFinalSmall, v = psiSmall0
      }
      val denseExpA = Lapack.expm (Tensor.map TensorDtype.c128
        (fn {re, im} => {re = tFinalSmall * re, im = tFinalSmall * im})
        (SparseMat.toTensor aSmall))
      val psiDense = Blas.mv (denseExpA, psiSmall0)
      val diffDense = cNorm2 (Tensor.sub (psiExpmv, psiDense))
      val () = print ("  3x3 ||expmv(-i t H) v - Lapack.expm(-i t H) v||_2 = " ^ fmtE diffDense ^ "\n")
      val () = need (diffDense < 1.0e~11, "expmv matches dense Lapack.expm")

      val _ = print "=== 2. 2D Schrodinger Time Evolution (7x7 Grid) via expmvGrid & action ===\n"
      val (hMat, aMat) = buildHamiltonian2D 7
      val n = SparseMat.rows hMat
      val psi0Raw = Tensor.tabulate TensorDtype.c128 ([n], fn (idx :: _) =>
        let
          val r = Real.fromInt (idx div 7) - 2.0
          val c = Real.fromInt (idx mod 7) - 2.0
          val amp = Math.exp (~0.5 * (r * r + c * c))
        in
          {re = amp * Math.cos (0.6 * c), im = amp * Math.sin (0.6 * c)}
        end
        | [] => {re = 0.0, im = 0.0})
      val n0 = cNorm2 psi0Raw
      val psi0 = Tensor.map TensorDtype.c128 (fn {re, im} => {re = re / n0, im = im / n0}) psi0Raw
      val e0 = expectEnergy (hMat, psi0)

      val nSteps = 11
      val states = SparseFunc.expmvGrid SparseFunc.defaultExpmvOptions {
        a = aMat, t0 = 0.0, t1 = 2.0, numSteps = nSteps, v = psi0
      }
      val () = need (List.length states = nSteps, "expmvGrid returned 11 snapshots")

      val logRef = ref ([] : string list)
      fun checkStates ([], _) = ()
        | checkStates (psi :: rest, step) =
            let
              val t = 2.0 * Real.fromInt step / Real.fromInt (nSteps - 1)
              val nm = cNorm2 psi
              val en = expectEnergy (hMat, psi)
              val normDrift = Real.abs (nm - 1.0)
              val eDrift = Real.abs (en - e0)
              val line = "  t=" ^ fmtE t ^ " ||psi||=" ^ fmtE nm ^ " |dE|=" ^ fmtE eDrift ^ "\n"
              val () = print line
              val () = logRef := line :: !logRef
              val () = need (normDrift < 1.0e~10, "unitary norm conserved")
              val () = need (eDrift < 1.0e~10, "Hamiltonian energy conserved")
            in
              checkStates (rest, step + 1)
            end
      val () = checkStates (states, 0)

      val actRes = SparseFunc.action SparseFunc.defaultActionOptions {
        a = LinearOp.fromSparse aMat, func = SparseFunc.Exp, t = 2.0, v = psi0
      }
      val psiLast = List.nth (states, nSteps - 1)
      val diffAct = cNorm2 (Tensor.sub (#result actRes, psiLast))
      val () = print ("  Krylov action vs expmvGrid diff at t=2.0: " ^ fmtE diffAct ^ "\n")
      val () = need (#converged actRes andalso diffAct < 1.0e~9, "SparseFunc.action agrees with expmvGrid")

      val () = writeText (OS.Path.concat (dir, "schrodinger_trajectory.txt"),
        String.concat (List.rev (!logRef)))
      val () = print ("  Wrote schrodinger_trajectory.txt to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: schrodinger_expmv [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "schrodinger_expmv OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "schrodinger_expmv OK!\n")
end
