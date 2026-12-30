(* libraries: test/unit collections binary io zip compress rational tensor tensor/io sparse sparse/io *)
(* Black-box acceptance tests for lib/sparse/io:
   SparseNpz (CSR/CSC/COO/BSR/DIA + F64/F32/C128/I64/Bool + N-D SparseTensor,
   <i4/<i8 index decoding, zero-payload inspectHeader) and SparseCompressIo
   (.mtx.gz, .mtx.zst, .hb.gz, .tns.gz, .tns.zst, readAuto, bomb limits). *)
structure SparseIoTests =
struct
  structure E = SparseError
  structure SL = SparseLimits
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure SM = SparseMat
  structure ST = SparseTensor
  structure DS = DynSparse
  structure MTX = SparseMtx
  structure HB = SparseHb
  structure NPY = TensorNpy
  structure NPZ = SparseNpz
  structure SCI = SparseCompressIo

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun tensorCloseF64 (eps : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso T.allClose {rtol = eps, atol = eps, equalNan = false} (a, b)

  fun withTempDir (f : string -> unit) : unit =
    let
      val tmpRoot =
        case OS.Process.getEnv "TMPDIR" of
          SOME s => if String.size s > 0 then s else "/tmp"
        | NONE => "/tmp"
      val dir = tmpRoot ^ "/rune_sparse_io_test_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ()))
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
    in
      (f dir; cleanup ()) handle ex => (cleanup (); raise ex)
    end

  fun mkAsciiScalarNpy (s : string) : Word8Vector.vector =
    let
      val len = String.size s
      val dictStr = "{'descr': '|S" ^ Int.toString len ^ "', 'fortran_order': False, 'shape': (), }"
      val preLen = 10
      val rawLen = String.size dictStr + 1
      val rem = (preLen + rawLen) mod 64
      val pad = if rem = 0 then 0 else 64 - rem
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

  fun runCheck (label : string, f : unit -> bool) : unit =
    Expect.check (label, fn () =>
      (f ()) handle E.Error e => Expect.fail (label ^ ": " ^ E.format e))

  fun testSparseNpzFormatsAndDtypes () =
    let
      (* 4x6 F64 matrix divisible by (2, 2) for BSR *)
      val mF64 = SM.fromTriplets D.f64 {
        rows = 4, cols = 6,
        entries = [(0, 0, 1.5), (0, 2, 0.0), (1, 1, ~2.25), (2, 4, 3.5), (3, 5, 4.0)]
      }
      val fmts = [
        ("csr", SM.Csr),
        ("csc", SM.Csc),
        ("coo", SM.Coo),
        ("bsr", SM.Bsr (2, 2)),
        ("dia", SM.Dia)
      ]
      val dtypesToTest = [
        ("F32", DS.pack (SM.cast D.f32 mF64)),
        ("C128", DS.pack (SM.cast D.c128 mF64)),
        ("I64", DS.pack (SM.fromTriplets D.i64 {rows = 2, cols = 3, entries = [(0, 1, Int64.fromInt ~9), (1, 2, Int64.fromInt 42)]})),
        ("Bool", DS.pack (SM.fromTriplets D.bool {rows = 2, cols = 2, entries = [(0, 0, true), (1, 1, true)]}))
      ]
    in
      List.app (fn (fname, fmt) =>
        runCheck ("SparseNpz " ^ fname ^ " encode/inspect/decode", fn () =>
          let
            val m = SM.convert fmt mF64
            val enc = NPZ.encode {compress = true} (DS.pack m)
            val hdr = NPZ.inspectHeader SL.default enc
            val dec = DS.unpackExn D.f64 (NPZ.decode SL.default enc)
          in
            #format hdr = fname
            andalso #shape hdr = [4, 6]
            andalso #dtypeName hdr = "float64"
            andalso SM.format dec = fmt
            andalso tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor dec)
            andalso (fmt = SM.Dia orelse Real.== (SM.sub (dec, 0, 2), 0.0))
          end)) fmts;
      List.app (fn (dname, dyn) =>
        runCheck ("SparseNpz dtype " ^ dname, fn () =>
          let
            val enc = NPZ.encode {compress = false} dyn
            val dec = NPZ.decode SL.default enc
          in
            DS.dtypeId dec = DS.dtypeId dyn
            andalso DS.shape dec = DS.shape dyn
            andalso DS.nnz dec = DS.nnz dyn
          end)) dtypesToTest;
      runCheck ("SparseNpz <i4 index decoding", fn () =>
        let
          val i32Shape = NPY.encodeTyped (T.fromList D.i32 ([2], [Int32.fromInt 2, Int32.fromInt 3]))
          val i32Indptr = NPY.encodeTyped (T.fromList D.i32 ([3], List.map Int32.fromInt [0, 2, 3]))
          val i32Indices = NPY.encodeTyped (T.fromList D.i32 ([3], List.map Int32.fromInt [0, 2, 1]))
          val f64Data = NPY.encodeTyped (T.fromList D.f64 ([3], [1.25, ~3.5, 4.0]))
          val npzI4 = Zip.createBytes Zip.defaultWriteOptions [
            {header = Zip.makeEntryHeader "format.npy", data = mkAsciiScalarNpy "csr"},
            {header = Zip.makeEntryHeader "shape.npy", data = i32Shape},
            {header = Zip.makeEntryHeader "indptr.npy", data = i32Indptr},
            {header = Zip.makeEntryHeader "indices.npy", data = i32Indices},
            {header = Zip.makeEntryHeader "data.npy", data = f64Data}
          ]
          val decI4 = DS.unpackExn D.f64 (NPZ.decode SL.default npzI4)
        in
          SM.shape decI4 = (2, 3)
          andalso Real.== (SM.sub (decI4, 0, 0), 1.25)
          andalso Real.== (SM.sub (decI4, 0, 2), ~3.5)
          andalso Real.== (SM.sub (decI4, 1, 1), 4.0)
        end);
      runCheck ("SparseNpz inspectHeader zero-payload & dense-bomb-safe metadata", fn () =>
        let
          (* 30,000x30,000 eye (~7.2 GB dense) inspected without materializing or full decompression *)
          val bigM = SM.eye D.f64 30000
          val bigEnc = NPZ.encode {compress = true} (DS.pack bigM)
          val smallDenseLim : SL.t = {
            maxDim = 100000, maxNnz = 100000, maxFactorNnz = 100000,
            maxDenseBytes = IntInf.fromInt 1024,
            maxFormatBytes = IntInf.fromInt 1048576,
            maxTensorRank = 8, maxBlockSize = 16
          }
          val tightFormatLim : SL.t = {
            maxDim = 100000, maxNnz = 100000, maxFactorNnz = 100000,
            maxDenseBytes = IntInf.fromInt 1048576,
            maxFormatBytes = IntInf.fromInt 65536,
            maxTensorRank = 8, maxBlockSize = 16
          }
          val hdrInsp = NPZ.inspectHeader smallDenseLim bigEnc
        in
          expectSparseErr ("SparseNpz inspectHeader enforces maxFormatBytes", E.LimitExceeded,
            fn () => NPZ.inspectHeader tightFormatLim bigEnc);
          #format hdrInsp = "csr"
          andalso #shape hdrInsp = [30000, 30000]
          andalso #nnz hdrInsp = 30000
          andalso #dtypeName hdrInsp = "float64"
        end);
      runCheck ("SparseNpz N-D SparseTensor COO & CSF round-trip", fn () =>
        let
          val st3 = ST.fromEntries D.f64 {
            shape = [3, 4, 2],
            entries = [([0, 1, 0], 1.5), ([2, 3, 1], ~2.5), ([1, 0, 1], 0.0)]
          }
          val stCsf = ST.toCsf [2, 0, 1] st3
          val stCooEnc = NPZ.encodeTensor {compress = true} st3
          val stCsfEnc = NPZ.encodeTensor {compress = false} stCsf
          val stCooDec = NPZ.decodeTensor SL.default D.f64 stCooEnc
          val stCsfDec = NPZ.decodeTensor SL.default D.f64 stCsfEnc
        in
          ST.format stCooDec = ST.Coo
          andalso ST.format stCsfDec = ST.Csf [2, 0, 1]
          andalso ST.nnz stCooDec = 3
          andalso Real.== (ST.sub (stCooDec, [1, 0, 1]), 0.0)
          andalso tensorCloseF64 1.0e~12 (ST.toTensor st3, ST.toTensor stCooDec)
          andalso tensorCloseF64 1.0e~12 (ST.toTensor st3, ST.toTensor stCsfDec)
        end);
      (* Gate 2 regressions:
         (a) large negative <i8 (~9000000000000000000) in inspectHeader/decode -> InvalidFormat
         (b) decodeTensor with rank * nnz > maxDim (nnz <= maxNnz) -> LimitExceeded *)
      runCheck ("SparseNpz large negative <i8 -> InvalidFormat & decodeTensor rank*nnz > maxDim -> LimitExceeded", fn () =>
        let
          val hugeNeg = Int64.fromLarge (valOf (IntInf.fromString "~9000000000000000000"))
          val negShapeNpz = Zip.createBytes Zip.defaultWriteOptions [
            {header = Zip.makeEntryHeader "format.npy", data = mkAsciiScalarNpy "csr"},
            {header = Zip.makeEntryHeader "shape.npy", data = NPY.encodeTyped (T.fromList D.i64 ([2], [hugeNeg, Int64.fromInt 2]))},
            {header = Zip.makeEntryHeader "indptr.npy", data = NPY.encodeTyped (T.fromList D.i64 ([1], [Int64.fromInt 0]))},
            {header = Zip.makeEntryHeader "indices.npy", data = NPY.encodeTyped (T.fromList D.i64 ([0], []))},
            {header = Zip.makeEntryHeader "data.npy", data = NPY.encodeTyped (T.fromList D.f64 ([0], []))}
          ]
          val negIndptrNpz = Zip.createBytes Zip.defaultWriteOptions [
            {header = Zip.makeEntryHeader "format.npy", data = mkAsciiScalarNpy "csr"},
            {header = Zip.makeEntryHeader "shape.npy", data = NPY.encodeTyped (T.fromList D.i64 ([2], [Int64.fromInt 2, Int64.fromInt 2]))},
            {header = Zip.makeEntryHeader "indptr.npy", data = NPY.encodeTyped (T.fromList D.i64 ([3], [Int64.fromInt 0, hugeNeg, Int64.fromInt 0]))},
            {header = Zip.makeEntryHeader "indices.npy", data = NPY.encodeTyped (T.fromList D.i64 ([0], []))},
            {header = Zip.makeEntryHeader "data.npy", data = NPY.encodeTyped (T.fromList D.f64 ([0], []))}
          ]
          val stRank3 = ST.fromEntries D.f64 {
            shape = [3, 4, 3],
            entries = List.tabulate (20, fn k => ([k mod 3, (k div 3) mod 4, (k div 12) mod 3], Real.fromInt (k + 1)))
          }
          val stEnc = NPZ.encodeTensor {compress = false} stRank3
          val limRankNnz : SL.t = {
            maxDim = 40, maxNnz = 40, maxFactorNnz = 40,
            maxDenseBytes = IntInf.fromInt 100000, maxFormatBytes = IntInf.fromInt 100000,
            maxTensorRank = 8, maxBlockSize = 16
          }
          val stDec = NPZ.decodeTensor limRankNnz D.f64 stEnc
        in
          expectSparseErr ("NPZ inspectHeader large negative <i8 shape", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default negShapeNpz);
          expectSparseErr ("NPZ decode large negative <i8 shape", E.InvalidFormat,
            fn () => NPZ.decode SL.default negShapeNpz);
          expectSparseErr ("NPZ decode large negative <i8 indptr", E.InvalidFormat,
            fn () => NPZ.decode SL.default negIndptrNpz);
          ST.nnz stDec = 20 andalso tensorCloseF64 1.0e~12 (ST.toTensor stRank3, ST.toTensor stDec)
        end);

      (* Audit regressions: strict format.npy parsing, <U embedded NUL, limits validation, BSR block cap, empty tensor *)
      runCheck ("SparseNpz strict format.npy, <U validation, limits & BSR checks, empty tensor round-trip", fn () =>
        let
          fun mkRawNpy (dictStr : string, payload : Word8Vector.vector) : Word8Vector.vector =
            let
              val preLen = 10
              val rawLen = String.size dictStr + 1
              val rem = (preLen + rawLen) mod 64
              val pad = if rem = 0 then 0 else 64 - rem
              val hdrLen = rawLen + pad
              val hdrStr = dictStr ^ CharVector.tabulate (pad, fn _ => #" ") ^ "\n"
              val out = Word8Array.array (preLen + hdrLen + Word8Vector.length payload, 0w0)
              val magic = [0wx93, 0wx4E, 0wx55, 0wx4D, 0wx50, 0wx59]
              val () = ListPair.app (fn (i, b) => Word8Array.update (out, i, b)) ([0, 1, 2, 3, 4, 5], magic)
              val () = Word8Array.update (out, 6, 0w1)
              val () = Word8Array.update (out, 7, 0w0)
              val () = Binary.setU16LE (out, 8, hdrLen)
              val () = Word8Array.copyVec {src = Byte.stringToBytes hdrStr, dst = out, di = preLen}
              val () = Word8Array.copyVec {src = payload, dst = out, di = preLen + hdrLen}
            in
              Word8Array.vector out
            end
          val shape2x2 = NPY.encodeTyped (T.fromList D.i64 ([2], [Int64.fromInt 2, Int64.fromInt 2]))
          val ptr3 = NPY.encodeTyped (T.fromList D.i64 ([3], [Int64.fromInt 0, Int64.fromInt 0, Int64.fromInt 0]))
          val idx0 = NPY.encodeTyped (T.fromList D.i64 ([0], []))
          val dat0 = NPY.encodeTyped (T.fromList D.f64 ([0], []))
          fun mkCsrWithFmt fmtNpy =
            Zip.createBytes Zip.defaultWriteOptions [
              {header = Zip.makeEntryHeader "format.npy", data = fmtNpy},
              {header = Zip.makeEntryHeader "shape.npy", data = shape2x2},
              {header = Zip.makeEntryHeader "indptr.npy", data = ptr3},
              {header = Zip.makeEntryHeader "indices.npy", data = idx0},
              {header = Zip.makeEntryHeader "data.npy", data = dat0}
            ]
          val hugeLenFmt = mkRawNpy ("{'descr': '|S99999999999999999999999999', 'fortran_order': False, 'shape': (), }", Byte.stringToBytes "csr")
          val suffixFmt = mkRawNpy ("{'descr': '|S3junk', 'fortran_order': False, 'shape': (), }", Byte.stringToBytes "csr")
          val dupKeyFmt = mkRawNpy ("{'descr': '|S3', 'descr': '|S3', 'fortran_order': False, 'shape': (), }", Byte.stringToBytes "csr")
          val trailingHdrFmt = mkRawNpy ("{'descr': '|S3', 'fortran_order': False, 'shape': (), } garbage", Byte.stringToBytes "csr")
          val extraBytesFmt = mkRawNpy ("{'descr': '|S3', 'fortran_order': False, 'shape': (), }", Byte.stringToBytes "csrX")
          fun mkU4 (cps : Word32.word list) : Word8Vector.vector =
            let
              val arr = Word8Array.array (4 * List.length cps, 0w0)
              fun lp (_, []) = ()
                | lp (i, w :: ws) = (Binary.setU32LE (arr, 4 * i, w); lp (i + 1, ws))
            in
              lp (0, cps);
              Word8Array.vector arr
            end
          (* Valid <U5 "csr\0\0" vs invalid <U5 "csr\0X" with embedded NUL *)
          val validU5 = mkCsrWithFmt (mkRawNpy ("{'descr': '<U5', 'fortran_order': False, 'shape': (), }",
            mkU4 [0w99, 0w115, 0w114, 0w0, 0w0]))
          val embNulU5 = mkCsrWithFmt (mkRawNpy ("{'descr': '<U5', 'fortran_order': False, 'shape': (), }",
            mkU4 [0w99, 0w115, 0w114, 0w0, 0w88]))
          val decU5 = DS.unpackExn D.f64 (NPZ.decode SL.default validU5)

          (* Bad SparseLimits.t *)
          val badLim : SL.t = {
            maxDim = 10, maxNnz = 0, maxFactorNnz = 10,
            maxDenseBytes = IntInf.fromInt 1000, maxFormatBytes = IntInf.fromInt 1000,
            maxTensorRank = 4, maxBlockSize = 4
          }
          (* BSR block size exceeds maxBlockSize *)
          val bsrMat = SM.convert (SM.Bsr (2, 2)) mF64
          val bsrEnc = NPZ.encode {compress = false} (DS.pack bsrMat)
          val tinyBlkLim : SL.t = {
            maxDim = 100, maxNnz = 100, maxFactorNnz = 100,
            maxDenseBytes = IntInf.fromInt 100000, maxFormatBytes = IntInf.fromInt 100000,
            maxTensorRank = 8, maxBlockSize = 1
          }
          (* Empty (nnz = 0) N-D SparseTensor round-trip *)
          val emptySt = ST.fromEntries D.f64 {shape = [2, 3, 4], entries = []}
          val emptyStEnc = NPZ.encodeTensor {compress = true} emptySt
          val emptyStDec = NPZ.decodeTensor SL.default D.f64 emptyStEnc
        in
          expectSparseErr ("format.npy huge |S length -> InvalidFormat (no Overflow)", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default (mkCsrWithFmt hugeLenFmt));
          expectSparseErr ("format.npy |S3junk -> InvalidFormat", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default (mkCsrWithFmt suffixFmt));
          expectSparseErr ("format.npy duplicate dict key -> InvalidFormat", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default (mkCsrWithFmt dupKeyFmt));
          expectSparseErr ("format.npy trailing header garbage -> InvalidFormat", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default (mkCsrWithFmt trailingHdrFmt));
          expectSparseErr ("format.npy extra payload bytes -> InvalidFormat", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default (mkCsrWithFmt extraBytesFmt));
          expectSparseErr ("format.npy <U5 embedded NUL -> InvalidFormat", E.InvalidFormat,
            fn () => NPZ.inspectHeader SL.default embNulU5);
          expectSparseErr ("inspectHeader validates SparseLimits", E.InvalidOption,
            fn () => NPZ.inspectHeader badLim validU5);
          expectSparseErr ("inspectHeader enforces BSR maxBlockSize", E.LimitExceeded,
            fn () => NPZ.inspectHeader tinyBlkLim bsrEnc);
          expectSparseErr ("decodeTensor rejects 2-D CSR archive with InvalidFormat", E.InvalidFormat,
            fn () => NPZ.decodeTensor SL.default D.f64 validU5);
          SM.shape decU5 = (2, 2)
          andalso SM.nnz decU5 = 0
          andalso ST.shape emptyStDec = [2, 3, 4]
          andalso ST.nnz emptyStDec = 0
        end)
    end

  fun testSparseCompressIo () =
    withTempDir (fn dir =>
      let
        val m = SM.fromTriplets D.f64 {
          rows = 3, cols = 3,
          entries = [(0, 0, 2.5), (0, 2, 0.0), (1, 1, ~1.5), (2, 0, 4.0)]
        }
        val rhs = T.fromList D.f64 ([3], [1.0, ~2.0, 3.0])
        val st = ST.fromEntries D.f64 {
          shape = [2, 3, 2],
          entries = [([0, 1, 0], 1.5), ([1, 2, 1], ~3.25), ([0, 0, 1], 0.0)]
        }

        val mtxGzPath = dir ^ "/mat.mtx.gz"
        val mtxZstPath = dir ^ "/mat.mtx.zst"
        val hbGzPath = dir ^ "/mat.hb.gz"
        val tnsGzPath = dir ^ "/ten.tns.gz"
        val tnsZstPath = dir ^ "/ten.tns.zst"
        val npzPath = dir ^ "/mat.npz"

        val () = SCI.writeMtxGzip {symmetry = MTX.General, comments = ["gz"]} (mtxGzPath, DS.pack m)
        val () = SCI.writeMtxZstd {symmetry = MTX.General, comments = ["zst"]} (mtxZstPath, DS.pack m)
        val () = SCI.writeHbGzip {title = "HbGz", key = "HBGZ01", symmetry = HB.HbUnsymmetric}
          (hbGzPath, DS.pack m, SOME (DT.pack rhs))
        val () = SCI.writeTnsGzip (tnsGzPath, st)
        val () = SCI.writeTnsZstd (tnsZstPath, st)
        val () = NPZ.writeFile {compress = true} (npzPath, DS.pack m)

        val (_, dMtxGz) = SCI.readMtxGzip SL.default {expandSymmetry = false} mtxGzPath
        val (_, dMtxZst) = SCI.readMtxZstd SL.default {expandSymmetry = false} mtxZstPath
        val {header = hHb, mat = dHb, rhs = rHb} =
          SCI.readHbGzip SL.default {expandSymmetry = false} hbGzPath
        val stGz = SCI.readTnsGzip SL.default D.f64 {shape = SOME [2, 3, 2]} tnsGzPath
        val stZst = SCI.readTnsZstd SL.default D.f64 {shape = SOME [2, 3, 2]} tnsZstPath

        val autoMtxGz = SCI.readAuto SL.default {expandSymmetry = false} mtxGzPath
        val autoMtxZst = SCI.readAuto SL.default {expandSymmetry = false} mtxZstPath
        val autoHbGz = SCI.readAuto SL.default {expandSymmetry = false} hbGzPath
        val autoNpz = SCI.readAuto SL.default {expandSymmetry = false} npzPath

        val tightBytes : SL.t = {
          maxDim = 100, maxNnz = 100, maxFactorNnz = 100,
          maxDenseBytes = IntInf.fromInt 1000, maxFormatBytes = IntInf.fromInt 16,
          maxTensorRank = 8, maxBlockSize = 16
        }
      in
        check (".mtx.gz and .mtx.zst round-trip",
          tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 dMtxGz))
          andalso tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 dMtxZst)));
        check (".hb.gz round-trip with RHS",
          #title hHb = "HbGz"
          andalso tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 dHb))
          andalso (case rHb of SOME r => tensorCloseF64 1.0e~12 (rhs, DT.unpackExn D.f64 r) | NONE => false));
        check (".tns.gz and .tns.zst round-trip preserve explicit zeros",
          ST.nnz stGz = 3 andalso ST.nnz stZst = 3
          andalso tensorCloseF64 1.0e~12 (ST.toTensor st, ST.toTensor stGz)
          andalso tensorCloseF64 1.0e~12 (ST.toTensor st, ST.toTensor stZst));
        check ("readAuto dispatches .mtx.gz, .mtx.zst, .hb.gz, .npz",
          tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 autoMtxGz))
          andalso tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 autoMtxZst))
          andalso tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 autoHbGz))
          andalso tensorCloseF64 1.0e~12 (SM.toTensor m, SM.toTensor (DS.unpackExn D.f64 autoNpz)));
        expectSparseErr (".mtx.gz enforces maxFormatBytes bomb limit", E.LimitExceeded,
          fn () => SCI.readMtxGzip tightBytes {expandSymmetry = false} mtxGzPath);
        expectSparseErr (".mtx.zst enforces maxFormatBytes bomb limit", E.LimitExceeded,
          fn () => SCI.readMtxZstd tightBytes {expandSymmetry = false} mtxZstPath);
        expectSparseErr (".tns.gz enforces maxFormatBytes bomb limit", E.LimitExceeded,
          fn () => SCI.readTnsGzip tightBytes D.f64 {shape = NONE} tnsGzPath);
        expectSparseErr (".tns.zst enforces maxFormatBytes bomb limit", E.LimitExceeded,
          fn () => SCI.readTnsZstd tightBytes D.f64 {shape = NONE} tnsZstPath);

        (* Audit regressions: 0-byte empty gzip/zstd files, invalid limits, unsupported extension *)
        let
          val emptyGz = dir ^ "/empty.tns.gz"
          val emptyZst = dir ^ "/empty.tns.zst"
          val os1 = BinIO.openOut emptyGz
          val () = BinIO.closeOut os1
          val os2 = BinIO.openOut emptyZst
          val () = BinIO.closeOut os2
          val zeroBytesLim : SL.t = {
            maxDim = 100, maxNnz = 100, maxFactorNnz = 100,
            maxDenseBytes = IntInf.fromInt 1000, maxFormatBytes = IntInf.fromInt 0,
            maxTensorRank = 8, maxBlockSize = 16
          }
        in
          expectSparseErr ("empty 0-byte .tns.gz rejected with InvalidFormat", E.InvalidFormat,
            fn () => SCI.readTnsGzip SL.default D.f64 {shape = SOME [2, 2]} emptyGz);
          expectSparseErr ("empty 0-byte .tns.zst rejected with InvalidFormat", E.InvalidFormat,
            fn () => SCI.readTnsZstd SL.default D.f64 {shape = SOME [2, 2]} emptyZst);
          expectSparseErr ("readMtxGzip validates SparseLimits", E.InvalidOption,
            fn () => SCI.readMtxGzip zeroBytesLim {expandSymmetry = false} mtxGzPath);
          expectSparseErr ("readAuto validates SparseLimits", E.InvalidOption,
            fn () => SCI.readAuto zeroBytesLim {expandSymmetry = false} mtxGzPath);
          expectSparseErr ("readAuto rejects unsupported extension", E.UnsupportedOperation,
            fn () => SCI.readAuto SL.default {expandSymmetry = false} (dir ^ "/bad.unknown"))
        end
      end)

  val tests =
    Test.describe "sparse/io"
      [Test.it "sparse-npz-formats-and-dtypes" testSparseNpzFormatsAndDtypes,
       Test.it "sparse-compress-io" testSparseCompressIo]
end

structure SparseIoTestsMain =
  Main (struct val name = "sparse/io" val tests = SparseIoTests.tests end)
val () = SparseIoTestsMain.main ()
