(* Standalone Rune-only example: Sparse CT/Radon tomographic reconstruction
   comparing direct Sparse Householder QR (SparseQr.solveLeastSquares) against
   matrix-free damped SparseKrylov.lsqr (lsqrWithStats) and SparseKrylov.lsmr
   with Tikhonov regularization. Supports --out DIR and -h/--help. *)
structure TomographyQrLsqrExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("tomography_qr_lsqr failed: " ^ msg)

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

  (* Build an m x (g*g) sparse Radon ray-tracing matrix over a g x g pixel grid *)
  fun buildRadonMatrix (g : int, nAngles : int, nOffsets : int) : SparseMat.f64 =
    let
      val nCols = g * g
      val m = nAngles * nOffsets
      val b = SparseBuild.CooBuilder.create TensorDtype.f64 (m, nCols)
      val half = 0.5 * Real.fromInt (g - 1)
      val pi = 3.141592653589793
      val nSamples = g * 3
      val ds = Real.fromInt g / Real.fromInt nSamples
      fun traceRay (rayIdx, theta, s) =
        let
          val ct = Math.cos theta
          val st = Math.sin theta
          fun step k =
            if k >= nSamples then ()
            else
              let
                val t = (Real.fromInt k + 0.5) * ds - half - 0.5
                val x = half + s * ct - t * st
                val y = half + s * st + t * ct
                val ix = Real.round x
                val iy = Real.round y
                val () =
                  if ix >= 0 andalso ix < g andalso iy >= 0 andalso iy < g then
                    SparseBuild.CooBuilder.push (b, rayIdx, iy * g + ix, ds)
                  else ()
              in
                step (k + 1)
              end
        in
          step 0
        end
      fun lpAngle a =
        if a >= nAngles then ()
        else
          let
            (* Limited-angle scan (0 .. 0.75 * pi) creates ill-conditioned modes *)
            val theta = Real.fromInt a * (0.75 * pi) / Real.fromInt nAngles
            fun lpOff j =
              if j >= nOffsets then ()
              else
                let
                  val s = (Real.fromInt j / Real.fromInt (nOffsets - 1) - 0.5) * Real.fromInt g * 1.15
                  val rayIdx = a * nOffsets + j
                in
                  traceRay (rayIdx, theta, s);
                  lpOff (j + 1)
                end
          in
            lpOff 0;
            lpAngle (a + 1)
          end
    in
      lpAngle 0;
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum b
    end

  fun vecNorm2 (t : Tensor.f64) : real =
    Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} t)

  fun runInDir (dir : string) : unit =
    let
      val g = 10
      val n = g * g
      val aMat = buildRadonMatrix (g, 14, 14) (* 196 limited-angle rays x 100 pixels *)
      val m = SparseMat.rows aMat
      val () = print ("=== 1. Sparse Radon Matrix (" ^ Int.toString m ^ " x " ^ Int.toString n
        ^ ", nnz = " ^ Int.toString (SparseMat.nnz aMat) ^ ") ===\n")

      (* Synthetic phantom with an elliptical core and off-center hot spot *)
      val xTrue = Tensor.tabulate TensorDtype.f64 ([n], fn (idx :: _) =>
        let
          val r = Real.fromInt (idx div g) - 4.5
          val c = Real.fromInt (idx mod g) - 4.5
          val inOuter = r * r + c * c <= 12.5
          val inHot = (r - 1.5) * (r - 1.5) + (c + 1.5) * (c + 1.5) <= 2.5
        in
          if inHot then 2.0 else if inOuter then 1.0 else 0.0
        end
        | [] => 0.0)

      (* Clean and noisy sinograms *)
      val bClean = SparseMat.matVec (aMat, xTrue)
      val gen0 = Random.fromSeed 0w1337
      fun mkNoise (0, _, acc) = List.rev acc
        | mkNoise (k, rng, acc) =
            let val (u, rng') = Random.real rng
            in mkNoise (k - 1, rng', 0.08 * (2.0 * u - 1.0) :: acc) end
      val noise = Tensor.fromList TensorDtype.f64 ([m], mkNoise (m, gen0, []))
      val bNoisy = Tensor.add (bClean, noise)

      val _ = print "=== 2. Direct Sparse Householder QR (SparseQr) ===\n"
      val qrSym = SparseQr.analyze SparseQr.defaultOptions aMat
      val qrFac = SparseQr.factorize (qrSym, aMat)
      val rk = SparseQr.rank qrFac
      val {v = nnzV, r = nnzR} = SparseQr.nnzFactor qrFac
      val xQr = SparseQr.solveLeastSquares SparseQr.defaultOptions (aMat, bNoisy)
      val resQr = vecNorm2 (Tensor.sub (SparseMat.matVec (aMat, xQr), bNoisy))
      val normalQr = vecNorm2 (SparseMat.matVecT (aMat, Tensor.sub (SparseMat.matVec (aMat, xQr), bNoisy)))
      val errQr = vecNorm2 (Tensor.sub (xQr, xTrue)) / vecNorm2 xTrue
      val () = print ("  QR rank=" ^ Int.toString rk ^ "/" ^ Int.toString n
        ^ ", nnz(V,R)=(" ^ Int.toString nnzV ^ "," ^ Int.toString nnzR ^ ")\n")
      val () = print ("  QR ||Ax-b||=" ^ fmtE resQr
        ^ ", ||A^T r||=" ^ fmtE normalQr
        ^ ", phantom relErr=" ^ fmtE errQr ^ "\n")
      val () = need (rk = n, "Radon matrix has full column rank")
      val () = need (normalQr < 1.0e~10, "QR satisfies normal equations A^T r = 0")

      val _ = print "=== 3. Matrix-Free LSQR & LSMR (Undamped vs Tikhonov Damped) ===\n"
      val opA = LinearOp.fromSparse aMat
      fun mkOpts dampVal : SparseKrylov.options = {
        rtol = 1.0e~11,
        atol = 1.0e~11,
        maxIter = 800,
        restart = #restart SparseKrylov.defaultOptions,
        outerK = #outerK SparseKrylov.defaultOptions,
        s = #s SparseKrylov.defaultOptions,
        ell = #ell SparseKrylov.defaultOptions,
        damp = dampVal,
        btol = 1.0e~11,
        conlim = 1.0e12,
        precondSide = SparseKrylov.Left,
        callback = NONE
      }

      val lsqr0 = SparseKrylov.lsqrWithStats (mkOpts 0.0) {a = opA, b = bNoisy, x0 = NONE, precond = NONE}
      val rLsqr0 = #result lsqr0
      val lsmr0 = SparseKrylov.lsmr (mkOpts 0.0) {a = opA, b = bNoisy, x0 = NONE, precond = NONE}
      val diffLsqrQr = vecNorm2 (Tensor.sub (#solution rLsqr0, xQr)) / vecNorm2 xQr
      val diffLsmrQr = vecNorm2 (Tensor.sub (#solution lsmr0, xQr)) / vecNorm2 xQr
      val () = print ("  LSQR (damp=0):    iters=" ^ Int.toString (#iterations rLsqr0)
        ^ " acond=" ^ fmtE (#acond lsqr0)
        ^ " diff_vs_QR=" ^ fmtE diffLsqrQr ^ "\n")
      val () = print ("  LSMR (damp=0):    iters=" ^ Int.toString (#iterations lsmr0)
        ^ " diff_vs_QR=" ^ fmtE diffLsmrQr ^ "\n")
      val () = need (diffLsqrQr < 1.0e~6 andalso diffLsmrQr < 1.0e~6,
                     "undamped LSQR and LSMR agree with SparseQr")

      val lam = 0.15
      val lsqrReg = SparseKrylov.lsqr (mkOpts lam) {a = opA, b = bNoisy, x0 = NONE, precond = NONE}
      val lsmrReg = SparseKrylov.lsmr (mkOpts lam) {a = opA, b = bNoisy, x0 = NONE, precond = NONE}
      val xReg = #solution lsqrReg
      val rReg = Tensor.sub (SparseMat.matVec (aMat, xReg), bNoisy)
      val tikhRes = vecNorm2 (Tensor.add (
        SparseMat.matVecT (aMat, rReg),
        Tensor.map TensorDtype.f64 (fn v => lam * lam * v) xReg))
      val errReg = vecNorm2 (Tensor.sub (xReg, xTrue)) / vecNorm2 xTrue
      val diffReg = vecNorm2 (Tensor.sub (#solution lsmrReg, xReg)) / vecNorm2 xReg
      val report =
        "  LSQR (damp=" ^ fmtE lam ^ "): iters=" ^ Int.toString (#iterations lsqrReg)
        ^ " phantom_relErr=" ^ fmtE errReg
        ^ " tikhonov_grad=" ^ fmtE tikhRes ^ "\n"
        ^ "  LSMR (damp=" ^ fmtE lam ^ "): iters=" ^ Int.toString (#iterations lsmrReg)
        ^ " diff_vs_LSQR=" ^ fmtE diffReg ^ "\n"
      val () = print report
      val () = need (tikhRes < 1.0e~7 andalso diffReg < 1.0e~6,
                     "Tikhonov LSQR/LSMR satisfy damped normal equations")
      val () = need (errReg < errQr andalso vecNorm2 xReg < vecNorm2 xQr,
                     "Tikhonov damping reduces noise amplification on limited-angle CT")

      val () = writeText (OS.Path.concat (dir, "tomography_report.txt"), report)
      val () = print ("  Wrote tomography_report.txt to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: tomography_qr_lsqr [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "tomography_qr_lsqr OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "tomography_qr_lsqr OK!\n")
end
