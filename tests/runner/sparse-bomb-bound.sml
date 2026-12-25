(* Capped-heap bomb-resistance and bounded-memory streaming proof for
   `lib/sparse` and `lib/sparse/io` inside a strict 16 MiB VM heap cap
   (`--heap-size 16777216 --heap-limit 16777216`):
     1. mtx-bombs: maxDim, maxNnz, array-size overflow, upper-triangle symmetry violation
     2. hb-bombs: non-monotonic colPtr, Fortran width bomb, OOB rowIdx, dim/nnz overflow
     3. tns-bombs: maxTensorRank, maxDim, maxNnz
     4. npz-bombs: high-ratio deflate ZIP bomb, inner .npy overflow, corrupted indptr
     5. compress-io-bombs: .mtx.gz and .mtx.zst decompression bombs past maxFormatBytes
     6. fill-limit-exceeded: arrowhead Natural fill-in past maxFactorNnz across Chol/Ldlt/Lu/Qr/Order
     7. non-finite-fast-fail: NaN/Inf rejected pre-loop across Chol/Ldlt/Lu/Qr/Krylov/Eigen/Func
     8. streaming-inspect-over-16mib: O(1) streaming inspectSource on 64 MiB .mtx / .hb
        and >20 MiB .tns inside 16 MiB heap *)
structure SparseBombBound =
struct
  structure E = SparseError
  structure SLIM = SparseLimits
  structure D = TensorDtype
  structure T = Tensor
  structure SM = SparseMat
  structure DS = DynSparse
  structure LO = LinearOp
  structure SO = SparseOrder
  structure SC = SparseChol
  structure SL = SparseLdlt
  structure SLU = SparseLu
  structure SQR = SparseQr
  structure SK = SparseKrylov
  structure SE = SparseEigen
  structure SF = SparseFunc
  structure MTX = SparseMtx
  structure HB = SparseHb
  structure TNS = SparseTns
  structure NPY = TensorNpy
  structure NPZ = SparseNpz
  structure SCI = SparseCompressIo

  val lim = SLIM.default

  fun expectCode (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.SparseError {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun mkAsciiScalarNpy (s : string) : Word8Vector.vector =
    let
      val len = String.size s
      val dictStr = "{'descr': '|S" ^ Int.toString len ^ "', 'fortran_order': False, 'shape': (), }"
      val preLen = 10
      val rawLen = String.size dictStr + 1
      val pad = let val r = (preLen + rawLen) mod 64 in if r = 0 then 0 else 64 - r end
      val hdrLen = rawLen + pad
      val hdrStr = dictStr ^ CharVector.tabulate (pad, fn _ => #" ") ^ "\n"
      val out = Word8Array.array (preLen + hdrLen + len, 0w0)
      val magic = [0wx93, 0wx4E, 0wx55, 0wx4D, 0wx50, 0wx59]
      val () = ListPair.app (fn (i, b) => Word8Array.update (out, i, b)) ([0, 1, 2, 3, 4, 5], magic)
      val () = Word8Array.update (out, 6, 0w1)
      val () = Word8Array.update (out, 7, 0w0)
      val () = Binary.setU16LE (out, 8, hdrLen)
      val () = Word8Array.copyVec {src = Byte.stringToBytes hdrStr, dst = out, di = preLen}
      val () = Word8Array.copyVec {src = Byte.stringToBytes s, dst = out, di = preLen + hdrLen}
    in
      Word8Array.vector out
    end

  fun withTempDir (f : string -> bool) : bool =
    let
      val tmpRoot =
        case OS.Process.getEnv "TMPDIR" of
          SOME s => if String.size s > 0 then s else "/tmp"
        | NONE => "/tmp"
      val dir = tmpRoot ^ "/rune_sparse_bomb_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ()))
      val () = OS.FileSys.mkDir dir
      fun rmSafe p = (OS.FileSys.remove p) handle _ => ()
      fun cleanup () =
        let
          val ds = OS.FileSys.openDir dir
          fun lp () =
            case OS.FileSys.readDir ds of
              NONE => OS.FileSys.closeDir ds
            | SOME name => (rmSafe (dir ^ "/" ^ name); lp ())
        in
          lp ();
          (OS.FileSys.rmDir dir) handle _ => ()
        end
      val ok = (f dir) handle ex => (cleanup (); raise ex)
    in
      cleanup ();
      ok
    end

  (* 1. .mtx bombs *)
  fun bomb1Mtx () : bool =
    let
      val dimBomb = Byte.stringToBytes "%%MatrixMarket matrix coordinate real general\n1000000000 1000000000 1\n"
      val nnzBomb = Byte.stringToBytes "%%MatrixMarket matrix coordinate real general\n100 100 99999999\n"
      val arrBomb = Byte.stringToBytes "%%MatrixMarket matrix array real general\n10000 10000\n"
      val symUpper = Byte.stringToBytes "%%MatrixMarket matrix coordinate real symmetric\n2 2 1\n1 2 1.0\n"
    in
      expectCode ("mtx-dim-bomb", [E.LimitExceeded],
        fn () => MTX.inspectSource lim (ByteSource.fromBytes dimBomb))
      andalso expectCode ("mtx-nnz-bomb", [E.LimitExceeded],
        fn () => MTX.inspectSource lim (ByteSource.fromBytes nnzBomb))
      andalso expectCode ("mtx-array-bomb", [E.LimitExceeded],
        fn () => MTX.inspectSource lim (ByteSource.fromBytes arrBomb))
      andalso expectCode ("mtx-sym-upper", [E.InvalidFormat],
        fn () => MTX.readSource lim {expandSymmetry = false} (ByteSource.fromBytes symUpper))
    end

  (* 2. .hb bombs *)
  fun bomb2Hb () : bool =
    let
      val badPtr = Byte.stringToBytes (String.concat [
        "BadPtr                                                                  B1      \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I2)           (3I2)           (2E10.2)\n",
        " 1 3 2\n",
        " 1 2\n",
        "   1.0e+00   2.0e+00\n"
      ])
      val widthBomb = Byte.stringToBytes (String.concat [
        "Width                                                                   B2      \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I9999)        (3I2)           (2E10.2)\n"
      ])
      val oobRow = Byte.stringToBytes (String.concat [
        "OobRow                                                                  B3      \n",
        "             4             1             1             1             0\n",
        "RUA                        2             2             2             0\n",
        "(3I2)           (3I2)           (2E10.2)\n",
        " 1 2 3\n",
        " 1 99\n",
        "   1.0e+00   2.0e+00\n"
      ])
      val dimBomb = Byte.stringToBytes (String.concat [
        "DimBomb                                                                 B4      \n",
        "             4             1             1             1             0\n",
        "RUA               1000000000    1000000000             1             0\n",
        "(3I10)          (3I10)          (2E10.2)\n"
      ])
    in
      expectCode ("hb-bad-ptr", [E.InvalidFormat],
        fn () => HB.readSource lim {expandSymmetry = false} (ByteSource.fromBytes badPtr))
      andalso expectCode ("hb-width-bomb", [E.LimitExceeded, E.InvalidFormat],
        fn () => HB.inspectSource lim (ByteSource.fromBytes widthBomb))
      andalso expectCode ("hb-oob-row", [E.IndexOutOfBounds],
        fn () => HB.readSource lim {expandSymmetry = false} (ByteSource.fromBytes oobRow))
      andalso expectCode ("hb-dim-bomb", [E.LimitExceeded],
        fn () => HB.inspectSource lim (ByteSource.fromBytes dimBomb))
    end

  (* 3. .tns bombs *)
  fun bomb3Tns () : bool =
    let
      val rank20 = Byte.stringToBytes (String.concat (List.tabulate (20, fn _ => "1 ")) ^ "1.0\n")
      val bigDim = Byte.stringToBytes "200000000 1 1 1.0\n"
      val tightLim : SLIM.t = {
        maxDim = 1000, maxNnz = 2, maxFactorNnz = 100,
        maxDenseBytes = IntInf.fromInt 10000, maxFormatBytes = IntInf.fromInt 10000,
        maxTensorRank = 16, maxBlockSize = 16
      }
      val nnz3 = Byte.stringToBytes "1 1 1 1.0\n1 1 2 2.0\n1 1 3 3.0\n"
    in
      expectCode ("tns-rank-20", [E.LimitExceeded],
        fn () => TNS.inspectSource lim (ByteSource.fromBytes rank20))
      andalso expectCode ("tns-dim-bomb", [E.LimitExceeded],
        fn () => TNS.inspectSource lim (ByteSource.fromBytes bigDim))
      andalso expectCode ("tns-nnz-bomb", [E.LimitExceeded],
        fn () => TNS.inspectSource tightLim (ByteSource.fromBytes nnz3))
    end

  (* 4. .npz ZIP bomb & corrupted indptr .npy *)
  fun bomb4Npz () : bool =
    let
      val zipDeflateOpts : Zip.write_options = {
        defaultMethod = ZipFormat.Deflate,
        deflateLevel = #deflateLevel Zip.defaultWriteOptions,
        bzip2BlockSize = #bzip2BlockSize Zip.defaultWriteOptions,
        lzmaProps = #lzmaProps Zip.defaultWriteOptions,
        zstdOptions = #zstdOptions Zip.defaultWriteOptions,
        comment = #comment Zip.defaultWriteOptions,
        prefix = #prefix Zip.defaultWriteOptions,
        forceZip64 = #forceZip64 Zip.defaultWriteOptions,
        useDataDescriptor = #useDataDescriptor Zip.defaultWriteOptions,
        emitExtendedTimestamp = #emitExtendedTimestamp Zip.defaultWriteOptions,
        reproducible = #reproducible Zip.defaultWriteOptions,
        fixedTime = #fixedTime Zip.defaultWriteOptions,
        sortEntries = #sortEntries Zip.defaultWriteOptions,
        rngSeed = #rngSeed Zip.defaultWriteOptions,
        codecs = #codecs Zip.defaultWriteOptions
      }
      val bigZeros = NPY.encodeTyped (T.zeros D.f64 [131072])
      val bigIdx = NPY.encodeTyped (T.zeros D.i64 [131072])
      val bigIndptr = NPY.encodeTyped (T.fromList D.i64 ([3], [Int64.fromInt 0, Int64.fromInt 65536, Int64.fromInt 131072]))
      val npzZipBomb = Zip.createBytes zipDeflateOpts [
        {header = Zip.makeEntryHeader "format.npy", data = mkAsciiScalarNpy "csr"},
        {header = Zip.makeEntryHeader "shape.npy", data = NPY.encodeTyped (T.fromList D.i64 ([2], [Int64.fromInt 2, Int64.fromInt 10]))},
        {header = Zip.makeEntryHeader "indptr.npy", data = bigIndptr},
        {header = Zip.makeEntryHeader "indices.npy", data = bigIdx},
        {header = Zip.makeEntryHeader "data.npy", data = bigZeros}
      ]
      val tightLim : SLIM.t = {
        maxDim = 1000, maxNnz = 200000, maxFactorNnz = 100,
        maxDenseBytes = IntInf.fromInt 65536, maxFormatBytes = IntInf.fromInt 65536,
        maxTensorRank = 8, maxBlockSize = 16
      }

      (* Corrupted non-monotonic indptr *)
      val badIndptrNpz = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "format.npy", data = mkAsciiScalarNpy "csr"},
        {header = Zip.makeEntryHeader "shape.npy", data = NPY.encodeTyped (T.fromList D.i64 ([2], [Int64.fromInt 2, Int64.fromInt 2]))},
        {header = Zip.makeEntryHeader "indptr.npy", data = NPY.encodeTyped (T.fromList D.i64 ([3], [Int64.fromInt 0, Int64.fromInt 2, Int64.fromInt 1]))},
        {header = Zip.makeEntryHeader "indices.npy", data = NPY.encodeTyped (T.fromList D.i64 ([1], [Int64.fromInt 0]))},
        {header = Zip.makeEntryHeader "data.npy", data = NPY.encodeTyped (T.fromList D.f64 ([1], [1.0]))}
      ]
    in
      expectCode ("npz-zip-bomb", [E.LimitExceeded, E.InvalidFormat],
        fn () => NPZ.decode tightLim npzZipBomb)
      andalso expectCode ("npz-bad-indptr", [E.InvalidFormat],
        fn () => NPZ.decode lim badIndptrNpz)
    end

  (* 5. .mtx.gz and .mtx.zst decompression bombs *)
  fun bomb5CompressIo () : bool =
    withTempDir (fn dir =>
      let
        val m = SM.fromTriplets D.f64 {
          rows = 10, cols = 10,
          entries = List.tabulate (10, fn i => (i, i, 1.0))
        }
        val gzPath = dir ^ "/bomb.mtx.gz"
        val zstPath = dir ^ "/bomb.mtx.zst"
        val () = SCI.writeMtxGzip {symmetry = MTX.General, comments = []} (gzPath, DS.pack (SM.toCsr m))
        val () = SCI.writeMtxZstd {symmetry = MTX.General, comments = []} (zstPath, DynSparse.pack m)
        val tightLim : SLIM.t = {
          maxDim = 100, maxNnz = 100, maxFactorNnz = 100,
          maxDenseBytes = IntInf.fromInt 1000, maxFormatBytes = IntInf.fromInt 32,
          maxTensorRank = 8, maxBlockSize = 16
        }
      in
        expectCode ("mtx-gz-bomb", [E.LimitExceeded],
          fn () => SCI.readMtxGzip tightLim {expandSymmetry = false} gzPath)
        andalso expectCode ("mtx-zst-bomb", [E.LimitExceeded],
          fn () => SCI.readMtxZstd tightLim {expandSymmetry = false} zstPath)
      end)

  (* 6. Dense arrowhead fill-in exceeding maxFactorNnz *)
  fun bomb6FillLimit () : bool =
    let
      val n = 80
      val diag = List.tabulate (n, fn i => (i, i, Real.fromInt (n + 5)))
      val spokes = List.concat (List.tabulate (n - 1, fn k =>
        let val i = k + 1 in [(0, i, ~1.0), (i, 0, ~1.0)] end))
      val arrow = SM.fromTriplets D.f64 {rows = n, cols = n, entries = diag @ spokes}
      val tightFill : SLIM.t = {
        maxDim = 10000, maxNnz = 10000, maxFactorNnz = 500,
        maxDenseBytes = IntInf.fromInt 1000000, maxFormatBytes = IntInf.fromInt 1000000,
        maxTensorRank = 8, maxBlockSize = 16
      }
      val cholOpts = {ordering = SO.Natural, supernodal = false, relaxMerge = 4, refineSteps = 0, limits = tightFill}
      val ldltOpts = {mode = SL.LdltSimple, ordering = SO.Natural, pivTol = 0.0, refineSteps = 0, limits = tightFill}
      val luOpts = {ordering = SO.Natural, btf = false, equilibrate = false, pivTol = 0.1, refineSteps = 0, limits = tightFill}
      val qrOpts = {ordering = SO.Natural, rankTol = NONE, limits = tightFill}
    in
      expectCode ("chol-fill-limit", [E.FillLimitExceeded], fn () => SC.analyze cholOpts arrow)
      andalso expectCode ("ldlt-fill-limit", [E.FillLimitExceeded], fn () => SL.analyze ldltOpts arrow)
      andalso expectCode ("lu-fill-limit", [E.FillLimitExceeded],
        fn () => SLU.factorize (SLU.analyze luOpts arrow, arrow))
      andalso expectCode ("qr-fill-limit", [E.FillLimitExceeded], fn () => SQR.analyze qrOpts arrow)
    end

  (* 7. NonFiniteInput fast-fail across all solver modules *)
  fun bomb7NonFiniteFastFail () : bool =
    let
      val nan = 0.0 / 0.0
      val inf = 1.0 / 0.0
      val mNan = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, nan), (1, 1, 1.0)]}
      val mInf = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, inf)]}
      val vOk = T.ones D.f64 [2]
      val vNan = T.fromList D.f64 ([2], [1.0, nan])
    in
      expectCode ("chol-nan", [E.NonFiniteInput], fn () => SC.analyze SC.defaultOptions mNan)
      andalso expectCode ("ldlt-inf", [E.NonFiniteInput], fn () => SL.analyze SL.defaultOptions mInf)
      andalso expectCode ("lu-nan", [E.NonFiniteInput], fn () => SLU.analyze SLU.defaultOptions mNan)
      andalso expectCode ("qr-inf", [E.NonFiniteInput], fn () => SQR.analyze SQR.defaultOptions mInf)
      andalso expectCode ("krylov-cg-nan-rhs", [E.NonFiniteInput],
        fn () => SK.cg SK.defaultOptions {a = LO.fromSparse (SM.eye D.f64 2), b = vNan, x0 = NONE, precond = NONE})
      andalso expectCode ("krylov-gmres-nan-rhs", [E.NonFiniteInput],
        fn () => SK.gmres SK.defaultOptions {a = LO.fromSparse (SM.eye D.f64 2), b = vNan, x0 = NONE, precond = NONE})
      andalso (let val r = SK.gmres SK.defaultOptions {a = LO.fromSparse mInf, b = vOk, x0 = NONE, precond = NONE}
               in not (#converged r) andalso #reason r = SK.NonFinite end)
      andalso expectCode ("eigen-eigsh-nan", [E.NonFiniteInput],
        fn () => SE.eigsh {k = 1, which = SE.LargestMag, tol = 1.0e~6, maxIter = 10, ncv = NONE, mode = SE.ModeRegular, seed = 0w1}
          {a = mNan, b = NONE})
      andalso expectCode ("eigen-svds-inf", [E.NonFiniteInput],
        fn () => SE.svds {k = 1, which = SE.SvdLargest, tol = 1.0e~6, maxIter = 10, ncv = NONE, seed = 0w1} mInf)
      andalso expectCode ("func-expmv-nan", [E.NonFiniteInput],
        fn () => SF.expmv SF.defaultExpmvOptions {a = mNan, t = 1.0, v = vOk})
      andalso expectCode ("func-action-inf", [E.NonFiniteInput],
        fn () => SF.action SF.defaultActionOptions {a = LO.fromSparse mInf, func = SF.Exp, t = 1.0, v = vOk})
    end

  (* 8. Bounded-memory streaming inspectSource inside 16 MiB heap *)
  fun bomb8StreamingInspect () : bool =
    let
      val size64MiB = IntInf.fromInt (64 * 1024 * 1024)
      fun mkHdrSource (hdrStr : string) : ByteSource.source =
        let
          val hdrBytes = Byte.stringToBytes hdrStr
          val hdrLen = Word8Vector.length hdrBytes
        in
          ByteSource.fromReader {
            size = IntInf.+ (IntInf.fromInt hdrLen, size64MiB),
            readAt = fn (off, len) =>
              if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
                raise Fail "inspectSource read past 64 KiB header window!"
              else
                let
                  val start = IntInf.toInt off
                in
                  Word8Vector.tabulate (len, fn i =>
                    let val p = start + i
                    in if p < hdrLen then Word8Vector.sub (hdrBytes, p) else 0wx20 end)
                end,
            close = fn () => ()
          }
        end

      val mtxSrc = mkHdrSource "%%MatrixMarket matrix coordinate real general\n1000000 1000000 5000000\n"
      val mtxHdr = MTX.inspectSource lim mtxSrc
      val () = ByteSource.close mtxSrc

      val hbSrc = mkHdrSource (String.concat [
        "Stream64MiB                                                             STRM64  \n",
        "        1000000        200000        400000        400000             0\n",
        "RUA                  500000        500000       2000000             0\n",
        "(8I10)          (8I10)          (3E26.18)\n"
      ])
      val hbHdr = HB.inspectSource lim hbSrc
      val () = ByteSource.close hbSrc

      (* Streaming >20 MiB .tns line-by-line without materializing stream *)
      val lineStr = "1 2 3 1.0000000000000000000000000000000000000000000000000000000000000000000000\n"
      val lineBytes = Byte.stringToBytes lineStr (* 80 bytes *)
      val lineLen = Word8Vector.length lineBytes
      val numLines = 280000 (* 280,000 * 80 = 22.4 MiB > 16 MiB heap *)
      val tnsTotal = IntInf.* (IntInf.fromInt numLines, IntInf.fromInt lineLen)
      val tnsSrc = ByteSource.fromReader {
        size = tnsTotal,
        readAt = fn (off, len) =>
          if IntInf.>= (off, tnsTotal) then Word8Vector.fromList []
          else
            let
              val rem = IntInf.- (tnsTotal, off)
              val n = Int.min (len, IntInf.toInt (IntInf.min (rem, IntInf.fromInt 65536)))
            in
              Word8Vector.tabulate (n, fn i =>
                let
                  val pos = IntInf.toInt (IntInf.mod (IntInf.+ (off, IntInf.fromInt i), IntInf.fromInt lineLen))
                in
                  Word8Vector.sub (lineBytes, pos)
                end)
            end,
        close = fn () => ()
      }
      val tnsHdr = TNS.inspectSource lim tnsSrc
      val () = ByteSource.close tnsSrc
    in
      #rows mtxHdr = 1000000 andalso #nnz mtxHdr = 5000000
      andalso #rows hbHdr = 500000 andalso #nnz hbHdr = 2000000
      andalso #rank tnsHdr = 3 andalso #shape tnsHdr = [1, 2, 3] andalso #nnz tnsHdr = numLines
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "sparse-bomb-bound",
      checks = [
        ("mtx-bombs", bomb1Mtx),
        ("hb-bombs", bomb2Hb),
        ("tns-bombs", bomb3Tns),
        ("npz-bombs", bomb4Npz),
        ("compress-io-bombs", bomb5CompressIo),
        ("fill-limit-exceeded", bomb6FillLimit),
        ("non-finite-fast-fail", bomb7NonFiniteFastFail),
        ("streaming-inspect-over-16mib", bomb8StreamingInspect)
      ]
    }
end

val () = SparseBombBound.main ()
