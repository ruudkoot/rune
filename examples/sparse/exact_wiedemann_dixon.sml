(* Standalone Rune-only example: Exact sparse linear algebra over GF(2),
   GF(p), and Q using SparseExact (blockWiedemannGf2Nullspace, markowitzLu,
   dixonSolve), plus Matrix Market (.mtx) and SciPy (.npz) export and round-trip
   into --out. Supports --out DIR and -h/--help. *)
structure ExactWiedemannDixonExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("exact_wiedemann_dixon failed: " ^ msg)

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

  fun runInDir (dir : string) : unit =
    let
      val _ = print "=== 1. GF(2) Block Wiedemann Nullspace (Factoring-Sieve Relation Matrix) ===\n"
      (* Construct a 12 x 16 sparse parity-check matrix over GF(2) *)
      val m2 = 12
      val n2 = 16
      val rng0 = Random.fromSeed 0w77
      val b2 = SparseBuild.CooBuilder.create SparseExact.gf2 (m2, n2)
      fun fillRows (r, g) =
        if r >= m2 then g
        else
          let
            val (c1, g1) = Random.int (0, n2 - 1) g
            val (c2, g2) = Random.int (0, n2 - 1) g1
            val (c3, g3) = Random.int (0, n2 - 1) g2
            val () = SparseBuild.CooBuilder.push (b2, r, r, true)
            val () = SparseBuild.CooBuilder.push (b2, r, (r + 3) mod n2, true)
            val () = if c1 <> r then SparseBuild.CooBuilder.push (b2, r, c1, true) else ()
            val () = if c2 <> c1 then SparseBuild.CooBuilder.push (b2, r, c2, true) else ()
            val () = if c3 <> c2 then SparseBuild.CooBuilder.push (b2, r, c3, true) else ()
          in
            fillRows (r + 1, g3)
          end
      val _ = fillRows (0, rng0)
      val aGf2 = SparseBuild.CooBuilder.toCsr SparseBuild.Sum b2
      val rk2 = SparseExact.rank aGf2
      val nullDim2 = n2 - rk2
      val ker2 = SparseExact.blockWiedemannGf2Nullspace {maxBasis = 6, seed = 0w1234} aGf2
      val () = print ("  GF(2) 12x16 rank = " ^ Int.toString rk2
        ^ ", nullity = " ^ Int.toString nullDim2
        ^ ", Block Wiedemann vectors = " ^ Int.toString (List.length ker2) ^ "\n")
      val () = need (List.length ker2 >= 1, "Block Wiedemann found GF(2) kernel vectors")
      val () = List.app (fn v =>
        let
          val vGf2 = Tensor.fromList SparseExact.gf2 ([n2], Tensor.toList v)
          val av = SparseMat.matVec (aGf2, vGf2)
          val okZero = List.all (fn x => not x) (Tensor.toList av)
          val hasOne = List.exists (fn x => x) (Tensor.toList v)
        in
          need (okZero andalso hasOne, "GF(2) nullspace vector satisfies A*v = 0 mod 2 and v <> 0")
        end) ker2

      val _ = print "=== 2. GF(p) Markowitz Sparse LU (p = 65521) ===\n"
      val p = IntInf.fromInt 65521
      val fp = SparseExact.primeField p
      fun z x = IntInf.fromInt x
      val nP = 8
      val bp = SparseBuild.CooBuilder.create fp (nP, nP)
      fun fillP i =
        if i >= nP then ()
        else
          (SparseBuild.CooBuilder.push (bp, i, i, z (i + 3));
           SparseBuild.CooBuilder.push (bp, i, (i + 1) mod nP, z (2 * i + 1));
           SparseBuild.CooBuilder.push (bp, i, (i + 3) mod nP, z 5);
           fillP (i + 1))
      val () = fillP 0
      val aFp = SparseBuild.CooBuilder.toCsr SparseBuild.Sum bp
      val luP = SparseExact.markowitzLu aFp
      val () = print ("  GF(65521) Markowitz LU rank = " ^ Int.toString (#rank luP)
        ^ ", nnz(L)=" ^ Int.toString (SparseMat.nnz (#l luP))
        ^ ", nnz(U)=" ^ Int.toString (SparseMat.nnz (#u luP)) ^ "\n")
      val () = need (#rank luP = nP, "GF(p) matrix is full rank")
      val paq = SparseMat.permute {rowPerm = SOME (#rowPerm luP), colPerm = SOME (#colPerm luP)} aFp
      val luProd = SparseMat.matMul (#l luP, #u luP)
      val diffLu = SparseMat.eliminateZeros (SparseMat.subMat (paq, luProd))
      val () = need (SparseMat.nnz diffLu = 0, "exact P * A * Q = L * U over GF(65521)")
      val rhsP = Tensor.tabulate fp ([nP], fn (i :: _) => z (10 * i + 7) | [] => z 0)
      val xP = SparseExact.solve (aFp, rhsP)
      val resP = Tensor.sub (SparseMat.matVec (aFp, xP), rhsP)
      val () = need (List.all (fn v => IntInf.mod (v, p) = z 0) (Tensor.toList resP),
                     "exact GF(p) solve residual = 0")

      val _ = print "=== 3. Exact Rational Dixon p-adic Lifting over Q ===\n"
      fun q (a, b) = Rational.make (IntInf.fromInt a, IntInf.fromInt b)
      val nQ = 6
      val bq = SparseBuild.CooBuilder.create TensorDtype.rational (nQ, nQ)
      fun fillQ i =
        if i >= nQ then ()
        else
          (SparseBuild.CooBuilder.push (bq, i, i, q (i + 5, i + 2));
           if i + 1 < nQ then
             (SparseBuild.CooBuilder.push (bq, i, i + 1, q (~1, i + 3));
              SparseBuild.CooBuilder.push (bq, i + 1, i, q (1, i + 4)))
           else ();
           if i + 2 < nQ then
             SparseBuild.CooBuilder.push (bq, i, i + 2, q (2, 7))
           else ();
           fillQ (i + 1))
      val () = fillQ 0
      val aQ = SparseBuild.CooBuilder.toCsr SparseBuild.Sum bq
      val rhsQ = Tensor.tabulate TensorDtype.rational ([nQ], fn (i :: _) => q (3 * i + 1, i + 2) | [] => q (0, 1))
      val xQ = SparseExact.dixonSolve (aQ, rhsQ)
      val axQ = SparseMat.matVec (aQ, xQ)
      val () = need (Tensor.toList axQ = Tensor.toList rhsQ, "Dixon p-adic solve is exact over Q")
      val () = print ("  Dixon Q x[0] = " ^ Rational.toString (Tensor.get (xQ, [0]))
        ^ ", x[5] = " ^ Rational.toString (Tensor.get (xQ, [5])) ^ "\n")

      val _ = print "=== 4. Matrix Market (.mtx) & SciPy (.npz) Export ===\n"
      val aF64 = SparseMat.cast TensorDtype.f64 aQ
      val dynA = DynSparse.pack aF64
      val mtxPath = OS.Path.concat (dir, "exact_rational_f64.mtx")
      val npzPath = OS.Path.concat (dir, "exact_rational_f64.npz")
      val () = SparseMtx.writeFile {
        symmetry = SparseMtx.General,
        comments = ["Exported by exact_wiedemann_dixon example"]
      } (mtxPath, dynA)
      val () = SparseNpz.writeFile {compress = true} (npzPath, dynA)

      val (_, dynMtxRt) = SparseMtx.readFile SparseError.defaultLimits {expandSymmetry = true} mtxPath
      val dynNpzRt = SparseNpz.readFile SparseError.defaultLimits npzPath
      val mMtx = DynSparse.unpackExn TensorDtype.f64 dynMtxRt
      val mNpz = DynSparse.unpackExn TensorDtype.f64 dynNpzRt
      val () = need (SparseMat.shape mMtx = (nQ, nQ) andalso SparseMat.nnz mMtx = SparseMat.nnz aF64,
                     "Matrix Market .mtx round-trip shape & nnz")
      val () = need (SparseMat.shape mNpz = (nQ, nQ) andalso SparseMat.nnz mNpz = SparseMat.nnz aF64,
                     "SciPy .npz round-trip shape & nnz")
      val () = need (SparseMat.normMax (SparseMat.subMat (mMtx, mNpz)) < 1.0e~14,
                     ".mtx and .npz decoded matrices agree")
      val () = print ("  Wrote exact_rational_f64.mtx & exact_rational_f64.npz to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: exact_wiedemann_dixon [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "exact_wiedemann_dixon OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "exact_wiedemann_dixon OK!\n")
end
