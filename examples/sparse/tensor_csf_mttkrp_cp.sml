(* Standalone Rune-only example: 3-way sparse tensor in CSF (SparseTensor),
   FROSTT .tns round-trip via SparseTns, and CP-ALS tensor decomposition
   driven by SparseTensor.mttkrp and verified against dense Einsum.
   Supports --out DIR and -h/--help. *)
structure TensorCsfMttkrpCpExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("tensor_csf_mttkrp_cp failed: " ^ msg)

  fun fmtE (x : real) : string = Real.fmt (StringCvt.SCI (SOME 3)) x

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

  fun normFroDense (t : Tensor.f64) : real =
    Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} t)

  fun randomMatrix (rows : int, cols : int, rng : Random.gen) : Tensor.f64 * Random.gen =
    let
      val n = rows * cols
      fun lp (0, g, acc) = (Tensor.fromList TensorDtype.f64 ([rows, cols], List.rev acc), g)
        | lp (k, g, acc) =
            let val (u, g') = Random.real g
            in lp (k - 1, g', (0.2 + u) :: acc) end
    in
      lp (n, rng, [])
    end

  fun runInDir (dir : string) : unit =
    let
      val _ = print "=== 1. 3-Way Sparse Tensor Construction & FROSTT .tns Round-Trip ===\n"
      (* Construct a sparse exact rank-2 tensor in shape [8, 9, 7]:
         T = a0 (x) b0 (x) c0 + a1 (x) b1 (x) c1 where the two sparse rank-1
         components have disjoint supports so T stays truly sparse! *)
      val shape = [8, 9, 7]
      val rankCp = 2
      val u0True = Tensor.fromList TensorDtype.f64 ([8, 2], [
        1.2, 0.0,
        0.0, 1.5,
        0.8, 0.0,
        0.0, 0.9,
        1.1, 0.0,
        0.0, 1.3,
        0.7, 0.0,
        0.0, 1.0
      ])
      val u1True = Tensor.fromList TensorDtype.f64 ([9, 2], [
        1.0, 0.0,
        0.0, 1.1,
        1.4, 0.0,
        0.0, 0.8,
        0.9, 0.0,
        0.0, 1.2,
        1.3, 0.0,
        0.0, 1.0,
        0.6, 0.0
      ])
      val u2True = Tensor.fromList TensorDtype.f64 ([7, 2], [
        1.0, 0.0,
        0.0, 1.4,
        1.2, 0.0,
        0.0, 0.9,
        0.8, 0.0,
        0.0, 1.1,
        1.5, 0.0
      ])
      val denseTrue = Einsum.einsum ("ir,jr,kr->ijk", [u0True, u1True, u2True])
      val tCoo = SparseTensor.fromTensor {tol = 1.0e~12} denseTrue
      val tCsf = SparseTensor.toCsf [0, 1, 2] tCoo
      val () = print ("  Tensor shape = [8, 9, 7], nnz = " ^ Int.toString (SparseTensor.nnz tCsf) ^ "\n")
      val () = need (SparseTensor.nnz tCsf < 8 * 9 * 7, "tensor is genuinely sparse")

      val tnsPath = OS.Path.concat (dir, "sparse_cp_tensor.tns")
      val () = SparseTns.writeFile (tnsPath, tCsf)
      val tRt = SparseTns.readFile SparseError.defaultLimits TensorDtype.f64 {shape = NONE} tnsPath
      val () = need (SparseTensor.rank tRt = 3 andalso SparseTensor.shape tRt = shape
                     andalso SparseTensor.nnz tRt = SparseTensor.nnz tCsf,
                     "FROSTT .tns inferred shape & nnz match")
      val () = need (Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
                       (SparseTensor.toTensor tRt, denseTrue),
                     "FROSTT .tns round-trip matches original tensor")

      val _ = print "=== 2. CP-ALS Decomposition via CSF SparseTensor.mttkrp ===\n"
      val tCsfRt = SparseTensor.toCsf [0, 1, 2] tRt
      val rng0 = Random.fromSeed 0w2026
      val (f0Init, rng1) = randomMatrix (8, rankCp, rng0)
      val (f1Init, rng2) = randomMatrix (9, rankCp, rng1)
      val (f2Init, _) = randomMatrix (7, rankCp, rng2)

      (* Verify CSF MTTKRP matches dense Einsum MTTKRP on initial factors *)
      val mttCsf = SparseTensor.mttkrp {mode = 0} (tCsfRt, [f0Init, f1Init, f2Init])
      val mttDense = Einsum.einsum ("ijk,jr,kr->ir", [denseTrue, f1Init, f2Init])
      val () = need (Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (mttCsf, mttDense),
                     "CSF MTTKRP matches dense Einsum")

      fun gram (m : Tensor.f64) : Tensor.f64 =
        Blas.matmul (Tensor.transpose2d m, m)

      fun alsStep (mode : int, f0 : Tensor.f64, f1 : Tensor.f64, f2 : Tensor.f64) : Tensor.f64 =
        let
          val mtt = SparseTensor.mttkrp {mode = mode} (tCsfRt, [f0, f1, f2])
          val (gA, gB) =
            case mode of
              0 => (gram f1, gram f2)
            | 1 => (gram f0, gram f2)
            | _ => (gram f0, gram f1)
          val had = Tensor.mul (gA, gB)
          val reg = Tensor.add (had, Tensor.map TensorDtype.f64 (fn v => 1.0e~10 * v) (Tensor.identity TensorDtype.f64 rankCp))
          (* Solve M * G = MTTKRP -> G * M^T = MTTKRP^T *)
          val solvedT = Lapack.solve (reg, Tensor.transpose2d mtt)
        in
          Tensor.transpose2d solvedT
        end

      fun runAls (0, f0, f1, f2) = (f0, f1, f2)
        | runAls (iter, f0, f1, f2) =
            let
              val f0' = alsStep (0, f0, f1, f2)
              val f1' = alsStep (1, f0', f1, f2)
              val f2' = alsStep (2, f0', f1', f2)
            in
              runAls (iter - 1, f0', f1', f2')
            end

      val (f0Fin, f1Fin, f2Fin) = runAls (30, f0Init, f1Init, f2Init)
      val recon = Einsum.einsum ("ir,jr,kr->ijk", [f0Fin, f1Fin, f2Fin])
      val relErr = normFroDense (Tensor.sub (recon, denseTrue)) / normFroDense denseTrue
      val () = print ("  CP-ALS (30 iters) relative Frobenius error = " ^ fmtE relErr ^ "\n")
      val () = need (relErr < 1.0e~5, "CP-ALS converged to < 1e-5 relative error")
      val () = print ("  Wrote sparse_cp_tensor.tns to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: tensor_csf_mttkrp_cp [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "tensor_csf_mttkrp_cp OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "tensor_csf_mttkrp_cp OK!\n")
end
