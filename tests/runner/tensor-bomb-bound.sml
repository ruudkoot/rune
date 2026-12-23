(* Capped-heap bomb-resistance and bounded-memory streaming proof for
   `lib/tensor` and `lib/tensor/io` inside a strict 16 MiB VM heap cap
   (`--heap-size 16777216 --heap-limit 16777216`):
     1. npy-shape-overflow: (1000000000, 1000000000) <f8 -> LimitExceeded
     2. npy-excess-rank: rank 100 (> maxRank=32) -> LimitExceeded / InvalidFormat
     3. npy-negative-dim: shape (-5,) -> InvalidFormat
     4. npy-v2-huge-header: v2.0 header_len = 0x7FFFFFFF -> LimitExceeded
     5. npy-truncated: truncated header & truncated payload -> InvalidFormat
     6. npz-zip-bomb: high-ratio deflate & > maxBytes expansion -> LimitExceeded / InvalidFormat
     7. npz-excess-entries: > maxEntries archive rejected pre-allocation -> LimitExceeded
     8. safetensors-1gib-header: header_size = 1 GiB -> LimitExceeded
     9. safetensors-overlapping-offsets: overlapping data_offsets -> InvalidFormat
    10. safetensors-size-mismatch-and-oob: shape-vs-span mismatch & OOB -> InvalidFormat
    11. asStrided-overflow-and-oob: negative/overflow stride -> OutOfBounds / InvalidStride / LimitExceeded
    12. einsum-40op-and-huge-intermediate: 40 operands & huge output -> LimitExceeded
    13. streaming-inspect-64mib: TensorNpy.inspectSource & TensorSafetensors.inspectSource
        over a 64 MiB virtual ByteSource (4x larger than the 16 MiB heap) without reading payload *)
structure TensorBombBound =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure ES = Einsum
  structure Npy = TensorNpy
  structure Npz = TensorNpz
  structure ST = TensorSafetensors

  val lim = E.defaultLimits

  fun expectCode (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.TensorError {code, ...} => List.exists (fn c => c = code) codes
                    | _ => false
    }

  fun mkNpyRaw (maj : int, minV : int, hdrLenOverride : Word32.word option, dictStr : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val preLen = if maj = 1 then 10 else 12
      val rawLen = String.size dictStr + 1
      val rem = (preLen + rawLen) mod 64
      val pad = if rem = 0 then 0 else 64 - rem
      val hdrLen = rawLen + pad
      val hdrStr = dictStr ^ CharVector.tabulate (pad, fn _ => #" ") ^ "\n"
      val out = Word8Array.array (preLen + hdrLen + Word8Vector.length payload, 0w0)
      val magic = [0wx93, 0wx4E, 0wx55, 0wx4D, 0wx50, 0wx59]
      val () = ListPair.app (fn (i, b) => Word8Array.update (out, i, b)) ([0, 1, 2, 3, 4, 5], magic)
      val () = Word8Array.update (out, 6, Word8.fromInt maj)
      val () = Word8Array.update (out, 7, Word8.fromInt minV)
      val () =
        if maj = 1 then
          Binary.setU16LE (out, 8, case hdrLenOverride of SOME w => Word32.toInt w | NONE => hdrLen)
        else
          Binary.setU32LE (out, 8, case hdrLenOverride of SOME w => w | NONE => Word32.fromInt hdrLen)
      val hdrBytes = Byte.stringToBytes hdrStr
      val () = Word8Array.copyVec {src = hdrBytes, dst = out, di = preLen}
      val () = Word8Array.copyVec {src = payload, dst = out, di = preLen + hdrLen}
    in
      Word8Array.vector out
    end

  fun mkSafetensorsRaw (hdrLenOverride : Word64.word option, hdrJson : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdrBytes = Byte.stringToBytes hdrJson
      val hdrLen = Word8Vector.length hdrBytes
      val out = Word8Array.array (8 + hdrLen + Word8Vector.length payload, 0w0)
      val () = Binary.setU64LEW (out, 0, case hdrLenOverride of SOME w => w | NONE => Word64.fromInt hdrLen)
      val () = Word8Array.copyVec {src = hdrBytes, dst = out, di = 8}
      val () = Word8Array.copyVec {src = payload, dst = out, di = 8 + hdrLen}
    in
      Word8Array.vector out
    end

  (* 1. .npy shape overflow (1000000000, 1000000000) <f8 *)
  fun bomb1NpyShapeOverflow () : bool =
    let
      val raw = mkNpyRaw (1, 0, NONE, "{'descr': '<f8', 'fortran_order': False, 'shape': (1000000000, 1000000000), }", Word8Vector.fromList [])
    in
      expectCode ("npy-shape-overflow-inspect", [E.LimitExceeded], fn () => Npy.inspectHeader lim raw)
      andalso expectCode ("npy-shape-overflow-decode", [E.LimitExceeded], fn () => Npy.decode lim raw)
    end

  (* 2. .npy rank 100 (> maxRank = 32) *)
  fun bomb2NpyExcessRank () : bool =
    let
      val ones100 = String.concatWith ", " (List.tabulate (100, fn _ => "1"))
      val raw = mkNpyRaw (1, 0, NONE, "{'descr': '|u1', 'fortran_order': False, 'shape': (" ^ ones100 ^ "), }", Word8Vector.fromList [0w1])
    in
      expectCode ("npy-rank-100", [E.LimitExceeded, E.InvalidFormat], fn () => Npy.inspectHeader lim raw)
    end

  (* 3. .npy negative dim -5 *)
  fun bomb3NpyNegativeDim () : bool =
    let
      val raw = mkNpyRaw (1, 0, NONE, "{'descr': '<f8', 'fortran_order': False, 'shape': (-5,), }", Word8Vector.fromList [])
    in
      expectCode ("npy-negative-dim", [E.InvalidFormat], fn () => Npy.inspectHeader lim raw)
    end

  (* 4. .npy v2.0 header_len = 0x7FFFFFFF *)
  fun bomb4NpyV2HugeHeader () : bool =
    let
      val raw = mkNpyRaw (2, 0, SOME 0wx7FFFFFFF, "{'descr': '<f8', 'fortran_order': False, 'shape': (1,), }", Word8Vector.fromList [])
    in
      expectCode ("npy-v2-huge-header", [E.LimitExceeded], fn () => Npy.inspectHeader lim raw)
    end

  (* 5. .npy truncated header & truncated payload *)
  fun bomb5NpyTruncated () : bool =
    let
      val truncHdr = Byte.stringToBytes "\147NUMPY\001\000\100\000{'descr':"
      val truncPay = mkNpyRaw (1, 0, NONE, "{'descr': '<f8', 'fortran_order': False, 'shape': (10,), }", Word8Vector.fromList [0w1, 0w2, 0w3])
    in
      expectCode ("npy-truncated-header", [E.InvalidFormat], fn () => Npy.inspectHeader lim truncHdr)
      andalso expectCode ("npy-truncated-payload", [E.InvalidFormat], fn () => Npy.decode lim truncPay)
    end

  (* 6. .npz ZIP bomb (deflate expanding past maxBytes & huge claimed .npy inside .npz) *)
  fun bomb6NpzZipBomb () : bool =
    let
      val tightLim = {
        maxRank = #maxRank lim,
        maxElements = IntInf.fromInt 1000000,
        maxBytes = IntInf.fromInt 8192,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = #maxEntries lim,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val zeros64k = Npz.encode {compress = true} [("bomb", DT.pack (T.zeros D.u8 [65536]))]
      (* Also test defaultLimits against an entry whose inner .npy claims 10^18 elements *)
      val evilNpy = mkNpyRaw (1, 0, NONE, "{'descr': '<f8', 'fortran_order': False, 'shape': (1000000000, 1000000000), }", Word8Vector.fromList [])
      val evilNpz = Zip.createBytes Zip.defaultWriteOptions [{header = Zip.makeEntryHeader "evil.npy", data = evilNpy}]
    in
      expectCode ("npz-deflate-bomb-tight", [E.LimitExceeded, E.InvalidFormat], fn () => Npz.decode tightLim zeros64k)
      andalso expectCode ("npz-inner-npy-overflow", [E.LimitExceeded], fn () => Npz.decode lim evilNpz)
    end

  (* 7. .npz excessive entry count (> maxEntries) *)
  fun bomb7NpzExcessEntries () : bool =
    let
      val tinyNpy = Npy.encodeTyped (T.scalar D.u8 0w0)
      val tightLim = {
        maxRank = #maxRank lim,
        maxElements = #maxElements lim,
        maxBytes = #maxBytes lim,
        maxHeaderBytes = #maxHeaderBytes lim,
        maxEntries = 100,
        maxEinsumOperands = #maxEinsumOperands lim,
        maxLapackIter = #maxLapackIter lim
      }
      val entries150 = List.tabulate (150, fn i =>
        {header = Zip.makeEntryHeader ("a" ^ Int.toString i ^ ".npy"), data = tinyNpy})
      val npz150 = Zip.createBytes Zip.defaultWriteOptions entries150
    in
      expectCode ("npz-excess-entries-listNames", [E.LimitExceeded], fn () => Npz.listNames tightLim npz150)
      andalso expectCode ("npz-excess-entries-decode", [E.LimitExceeded], fn () => Npz.decode tightLim npz150)
    end

  (* 8. .safetensors 1 GiB header length *)
  fun bomb8Safetensors1GibHeader () : bool =
    let
      val raw = mkSafetensorsRaw (SOME 0wx40000000, "{}", Word8Vector.fromList [])
    in
      expectCode ("safetensors-1gib-header", [E.LimitExceeded], fn () => ST.inspectHeader lim raw)
    end

  (* 9. .safetensors overlapping data_offsets *)
  fun bomb9SafetensorsOverlapping () : bool =
    let
      val raw = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[0,4]},\"b\":{\"dtype\":\"U8\",\"shape\":[4],\"data_offsets\":[2,6]}}",
        Word8Vector.tabulate (6, fn _ => 0w0))
    in
      expectCode ("safetensors-overlapping-offsets", [E.InvalidFormat], fn () => ST.inspectHeader lim raw)
    end

  (* 10. .safetensors shape-vs-byte-length mismatch & out-of-bounds span *)
  fun bomb10SafetensorsMismatchAndOob () : bool =
    let
      val mismatch = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"F64\",\"shape\":[2,2],\"data_offsets\":[0,8]}}",
        Word8Vector.tabulate (8, fn _ => 0w0))
      val oob = mkSafetensorsRaw (NONE,
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[8],\"data_offsets\":[0,8]}}",
        Word8Vector.tabulate (4, fn _ => 0w0))
    in
      expectCode ("safetensors-size-mismatch", [E.InvalidFormat], fn () => ST.inspectHeader lim mismatch)
      andalso expectCode ("safetensors-oob-span", [E.InvalidFormat], fn () => ST.inspectHeader lim oob)
    end

  (* 11. Tensor.asStrided negative/overflow stride *)
  fun bomb11AsStrided () : bool =
    let
      val base = T.zeros D.f64 [8]
    in
      expectCode ("asStrided-negative-oob", [E.OutOfBounds],
        fn () => T.asStrided {shape = [4], strides = [~1], offset = 1} base)
      andalso expectCode ("asStrided-huge-stride-oob", [E.OutOfBounds],
        fn () => T.asStrided {shape = [2, 2], strides = [1000000000, 1], offset = 0} base)
      andalso expectCode ("asStrided-shape-limit", [E.LimitExceeded],
        fn () => T.asStrided {shape = [1000000000, 1000000000], strides = [1000000000, 1], offset = 0} base)
    end

  (* 12. Einsum 40-operand & huge-intermediate bomb *)
  fun bomb12Einsum () : bool =
    let
      val expr40 = String.concatWith "," (List.tabulate (40, fn _ => "i")) ^ "->i"
      val ops40 = List.tabulate (40, fn _ => T.ones D.f64 [2])
      val hugePlan = ES.parse "a,b,c,d->abcd"
    in
      expectCode ("einsum-40-operands", [E.LimitExceeded],
        fn () => ES.einsum (expr40, ops40))
      andalso expectCode ("einsum-huge-intermediate", [E.LimitExceeded],
        fn () => ES.plan {strategy = ES.Greedy} (hugePlan, [[10000], [10000], [10000], [10000]]))
    end

  (* 13. Bounded-memory streaming inspectSource over a 64 MiB virtual source (> 16 MiB heap) *)
  fun bomb13StreamingInspect64MiB () : bool =
    let
      val totalBytes = IntInf.fromInt (64 * 1024 * 1024)
      (* 64 MiB virtual .npy: 8,388,608 f64 elements -> 67,108,864 bytes; header is < 256 bytes *)
      val npyHdrOnly = mkNpyRaw (1, 0, NONE, "{'descr': '<f8', 'fortran_order': False, 'shape': (8388608,), }", Word8Vector.fromList [])
      val npyHdrLen = Word8Vector.length npyHdrOnly
      val npyTotalSize = IntInf.+ (IntInf.fromInt npyHdrLen, totalBytes)
      val npySrc = ByteSource.fromReader {
        size = npyTotalSize,
        readAt = fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
            raise Fail "inspectSource attempted to read payload beyond header!"
          else
            let
              val start = IntInf.toInt off
              val avail = Int.max (0, Int.min (len, npyHdrLen - start))
            in
              if avail <= 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (npyHdrOnly, start, SOME avail))
            end,
        close = fn () => ()
      }
      val npyHdr = Npy.inspectSource lim npySrc
      val () = ByteSource.close npySrc

      (* 64 MiB virtual .safetensors: 16,777,216 f32 elements -> 67,108,864 bytes *)
      val stHdrOnly = mkSafetensorsRaw (NONE,
        "{\"big\":{\"dtype\":\"F32\",\"shape\":[4096,4096],\"data_offsets\":[0,67108864]}}",
        Word8Vector.fromList [])
      val stHdrLen = Word8Vector.length stHdrOnly
      val stTotalSize = IntInf.+ (IntInf.fromInt stHdrLen, totalBytes)
      val stSrc = ByteSource.fromReader {
        size = stTotalSize,
        readAt = fn (off, len) =>
          if IntInf.> (IntInf.+ (off, IntInf.fromInt len), IntInf.fromInt 65536) then
            raise Fail "ST.inspectSource attempted to read payload beyond header!"
          else
            let
              val start = IntInf.toInt off
              val avail = Int.max (0, Int.min (len, stHdrLen - start))
            in
              if avail <= 0 then Word8Vector.fromList []
              else Word8VectorSlice.vector (Word8VectorSlice.slice (stHdrOnly, start, SOME avail))
            end,
        close = fn () => ()
      }
      val stHdr = ST.inspectSource lim stSrc
      val () = ByteSource.close stSrc
    in
      #shape npyHdr = [8388608] andalso #dtype npyHdr = D.F64
      andalso List.length (#entries stHdr) = 1
      andalso #shape (List.hd (#entries stHdr)) = [4096, 4096]
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "tensor-bomb-bound",
      checks = [
        ("npy-shape-overflow", bomb1NpyShapeOverflow),
        ("npy-excess-rank", bomb2NpyExcessRank),
        ("npy-negative-dim", bomb3NpyNegativeDim),
        ("npy-v2-huge-header", bomb4NpyV2HugeHeader),
        ("npy-truncated", bomb5NpyTruncated),
        ("npz-zip-bomb", bomb6NpzZipBomb),
        ("npz-excess-entries", bomb7NpzExcessEntries),
        ("safetensors-1gib-header", bomb8Safetensors1GibHeader),
        ("safetensors-overlapping-offsets", bomb9SafetensorsOverlapping),
        ("safetensors-mismatch-oob", bomb10SafetensorsMismatchAndOob),
        ("asStrided-overflow-oob", bomb11AsStrided),
        ("einsum-40op-huge-intermediate", bomb12Einsum),
        ("streaming-inspect-64mib", bomb13StreamingInspect64MiB)
      ]
    }
end

val () = TensorBombBound.main ()
