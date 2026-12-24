(* Standalone Rune-only example: Modified Nodal Analysis (MNA) electrical
   circuit simulation featuring Dulmage-Mendelsohn BTF decomposition
   (SparseOrder.dmperm), MC64 equilibration (SparseOrder.equilibrateMc64),
   and KLU-style BTF-LU (SparseLu) with symbolic pattern reuse (refactor)
   across complex C128 AC frequency sweeps. Supports --out DIR and -h/--help. *)
structure CircuitKluBtfLuExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("circuit_klu_btf_lu failed: " ^ msg)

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

  (* Build a 12-unknown MNA matrix Y(omega) = G + i * omega * C combining:
     - Block 0 (indices 0..3): Voltage source + 3-node resistive-capacitive ladder
     - Block 1 (indices 4..7): Active op-amp gain stage (one-way coupled from Block 0)
     - Block 2 (indices 8..11): RLC resonant tank + current branch (one-way coupled from Block 1)
     Because coupling is feed-forward, Dulmage-Mendelsohn BTF discovers 3+ blocks. *)
  fun buildMnaComplex (omega : real) : SparseMat.c128 =
    let
      fun c (re, im) : TensorDtype.complex128 = {re = re, im = im}
      val b = SparseBuild.CooBuilder.create TensorDtype.c128 (12, 12)
      fun stampG (r, col, g) = SparseBuild.CooBuilder.push (b, r, col, c (g, 0.0))
      fun stampC (r, col, cap) = SparseBuild.CooBuilder.push (b, r, col, c (0.0, omega * cap))
      fun stampRes (u, v, g) =
        (stampG (u, u, g); stampG (v, v, g); stampG (u, v, ~g); stampG (v, u, ~g))
      fun stampCap (u, v, cap) =
        (stampC (u, u, cap); stampC (v, v, cap); stampC (u, v, ~cap); stampC (v, u, ~cap))

      (* Stage 0: nodes 0, 1, 2 + V-source branch 3 *)
      val () = stampRes (0, 1, 0.01)
      val () = stampRes (1, 2, 0.02)
      val () = stampG (2, 2, 0.005)
      val () = stampCap (1, 2, 1.0e~6)
      val () = stampG (0, 3, 1.0)
      val () = stampG (3, 0, 1.0)

      (* Stage 1: nodes 4, 5, 6 + buffer branch 7 driven by V(2) *)
      val () = stampG (4, 4, 0.04)
      val () = stampG (4, 2, ~0.04) (* feed-forward transconductance from stage 0 *)
      val () = stampRes (4, 5, 0.01)
      val () = stampRes (5, 6, 0.015)
      val () = stampG (6, 6, 0.002)
      val () = stampCap (5, 6, 2.2e~6)
      val () = stampG (4, 7, 1.0)
      val () = stampG (7, 4, 1.0)

      (* Stage 2: RLC tank nodes 8, 9, 10 + inductor branch 11 driven by V(6) *)
      val () = stampG (8, 8, 0.05)
      val () = stampG (8, 6, ~0.05) (* feed-forward coupling from stage 1 *)
      val () = stampRes (8, 9, 0.005)
      val () = stampG (9, 10, 0.01)
      val () = stampG (10, 9, 0.01)
      val () = stampG (10, 10, 0.02)
      val () = stampCap (9, 10, 4.7e~6)
      val () = stampG (9, 11, 1.0)
      val () = stampG (11, 9, ~1.0)
      val () = SparseBuild.CooBuilder.push (b, 11, 11, c (0.001, omega * 1.0e~3))
    in
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum b
    end

  fun buildIllScaledRealMna () : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {
      rows = 6,
      cols = 6,
      entries = [
        (0, 0, 1.0e~6), (0, 2, 1.0e4), (0, 5, 1.0),
        (1, 1, 1.0e~5), (1, 3, 5.0e3),
        (2, 0, 1.0e4),  (2, 2, 2.0e~4), (2, 4, 2.0e2),
        (3, 1, 5.0e3),  (3, 3, 1.0e~3),
        (4, 2, 2.0e2),  (4, 4, 1.0e5),
        (5, 0, 1.0),    (5, 5, 1.0e~6)
      ]
    }

  fun cNorm2 (t : Tensor.c128) : real =
    Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} t)

  fun runInDir (dir : string) : unit =
    let
      val _ = print "=== 1. Dulmage-Mendelsohn BTF & MC64 Equilibration on MNA Circuit ===\n"
      val y0 = buildMnaComplex 1000.0
      val dm = SparseOrder.dmperm y0
      val nBlocks = Vector.length (#rowBlocks dm) - 1
      val () = print ("  MNA size = 12x12, nnz = " ^ Int.toString (SparseMat.nnz y0)
        ^ ", structuralRank = " ^ Int.toString (#structuralRank dm)
        ^ ", dmperm blocks = " ^ Int.toString nBlocks ^ "\n")
      val () = need (#structuralRank dm = 12, "MNA matrix has full structural rank")
      val () = need (nBlocks >= 3, "feed-forward MNA decomposes into >= 3 BTF blocks")

      val ill = buildIllScaledRealMna ()
      val mc64 = SparseOrder.equilibrateMc64 ill
      val () = need (#matched mc64 = 6, "MC64 full matching on MNA system")
      val () = print ("  MC64 matched = " ^ Int.toString (#matched mc64)
        ^ ", scaled max entry = " ^ fmtE (SparseMat.normMax (#scaled mc64)) ^ "\n")

      val _ = print "=== 2. Complex C128 AC Frequency Sweep via KLU BTF-LU + refactor ===\n"
      val luOpts : SparseLu.options = {
        ordering = SparseOrder.Colamd,
        btf = true,
        equilibrate = true,
        pivTol = 0.1,
        refineSteps = 2,
        limits = SparseError.defaultLimits
      }
      val sym = SparseLu.analyze luOpts y0
      val fac0 = SparseLu.factorize (sym, y0)
      val btfCnt = SparseLu.btfBlocks fac0
      val {l = nnzL, u = nnzU} = SparseLu.nnzFactor fac0
      val () = print ("  KLU BTF blocks = " ^ Int.toString btfCnt
        ^ ", nnz(L) = " ^ Int.toString nnzL
        ^ ", nnz(U) = " ^ Int.toString nnzU ^ "\n")
      val () = need (btfCnt >= 3, "SparseLu detects >= 3 BTF blocks")

      (* AC excitation: 5V source at branch 3 *)
      val rhs = Tensor.tabulate TensorDtype.c128 ([12], fn (i :: _) =>
        if i = 3 then {re = 5.0, im = 0.0}
        else if i = 7 then {re = 0.1, im = 0.0}
        else {re = 0.0, im = 0.0}
        | [] => {re = 0.0, im = 0.0})

      val omegas = [10.0, 100.0, 1000.0, 10000.0, 100000.0]
      val linesRef = ref ([] : string list)
      fun sweep [] = ()
        | sweep (w :: ws) =
            let
              val yw = buildMnaComplex w
              val fac = SparseLu.refactor (fac0, yw)
              val x = SparseLu.solveVec (fac, rhs)
              val res = cNorm2 (Tensor.sub (SparseMat.matVec (yw, x), rhs))
              val relRes = res / (SparseMat.normFro yw * cNorm2 x + cNorm2 rhs)
              val kappa = SparseLu.condest (fac, yw)
              val vOut = Tensor.get (x, [10])
              val magOut = Math.sqrt (#re vOut * #re vOut + #im vOut * #im vOut)
              val line = "  omega=" ^ fmtE w ^ " |V_out|=" ^ fmtE magOut
                ^ " relRes=" ^ fmtE relRes ^ " condest=" ^ fmtE kappa ^ "\n"
              val () = print line
              val () = linesRef := line :: !linesRef
              val () = need (relRes < 1.0e~12, "AC sweep backward error < 1e-12")
            in
              sweep ws
            end
      val () = sweep omegas

      (* Verify transpose / adjoint solve consistency at omega=1000 *)
      val xAdj = SparseLu.solveH (fac0, rhs)
      val adjRes = cNorm2 (Tensor.sub (SparseMat.matVecH (y0, xAdj), rhs)) / cNorm2 rhs
      val () = need (adjRes < 1.0e~12, "adjoint solveH residual < 1e-12")

      val sweepPath = OS.Path.concat (dir, "ac_sweep.txt")
      val () = writeText (sweepPath, String.concat (List.rev (!linesRef)))
      val () = print ("  Wrote ac_sweep.txt to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: circuit_klu_btf_lu [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "circuit_klu_btf_lu OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "circuit_klu_btf_lu OK!\n")
end
