(* Streaming Gzip and Zstandard compressed Matrix Market (`.mtx.gz`/`.mtx.zst`),
   Harwell-Boeing (`.hb.gz`), and FROSTT (`.tns.gz`/`.tns.zst`) sparse matrix
   and tensor readers and writers with decompressed-byte bomb limits.

   Implements: SPARSE_COMPRESS_IO *)
structure SparseCompressIo :> SPARSE_COMPRESS_IO =
struct
  structure E = SparseError
  structure DS = DynSparse
  structure DT = DynTensor
  structure ST = SparseTensor

  fun mapCompressError (Deflate.CompressError {code, message, ...}) : exn =
        if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" then
          E.SparseError {code = E.LimitExceeded, message = "compressed stream limit exceeded: " ^ message}
        else
          E.SparseError {code = E.InvalidFormat, message = "compressed stream error (" ^ code ^ "): " ^ message}
    | mapCompressError ex = ex

  fun decompressGzipSource (lim : E.limits) (path : string) : ByteSource.source =
    let
      val src = ByteSource.fromFile path
      val totalIn = ByteSource.size src
      val cap = #maxFormatBytes lim
      val () =
        if IntInf.> (totalIn, cap) then
          (ByteSource.close src handle _ => ();
           E.fail E.LimitExceeded
             ("compressed input size " ^ IntInf.toString totalIn
              ^ " exceeds maxFormatBytes " ^ IntInf.toString cap))
        else ()
      val inf = Gzip.newInflater {maxOutput = SOME cap}
      val chunks = ref ([] : Word8Vector.vector list)
      val outBytes = ref (IntInf.fromInt 0)
      fun emit sl =
        let val n = Word8VectorSlice.length sl
        in
          if n > 0 then
            let val nextOut = IntInf.+ (!outBytes, IntInf.fromInt n)
            in
              if IntInf.> (nextOut, cap) then
                E.fail E.LimitExceeded
                  ("decompressed gzip stream exceeds maxFormatBytes " ^ IntInf.toString cap)
              else
                (outBytes := nextOut;
                 chunks := Word8VectorSlice.vector sl :: !chunks)
            end
          else ()
        end
      val chunkSz = 16384
      fun pump (off : IntInf.int) : unit =
        if IntInf.>= (off, totalIn) then
          (Gzip.finishInflate inf handle ex => raise mapCompressError ex)
        else
          let
            val rem = IntInf.- (totalIn, off)
            val take = if IntInf.< (rem, IntInf.fromInt chunkSz) then IntInf.toInt rem else chunkSz
            val v = ByteSource.readAt (src, off, take)
          in
            if Word8Vector.length v = 0 then
              (Gzip.finishInflate inf handle ex => raise mapCompressError ex)
            else
              let
                val _ =
                  Gzip.inflateInto (inf, Word8VectorSlice.full v, emit)
                  handle ex => raise mapCompressError ex
              in
                pump (IntInf.+ (off, IntInf.fromInt (Word8Vector.length v)))
              end
          end
      val () =
        (pump (IntInf.fromInt 0) before ByteSource.close src)
        handle ex => (ByteSource.close src handle _ => (); raise ex)
      val srcs = List.map ByteSource.fromBytes (List.rev (!chunks))
    in
      ByteSource.concatSources srcs
    end

  fun decompressZstdSource (lim : E.limits) (path : string) : ByteSource.source =
    let
      val src = ByteSource.fromFile path
      val totalIn = ByteSource.size src
      val cap = #maxFormatBytes lim
      val () =
        if IntInf.> (totalIn, cap) then
          (ByteSource.close src handle _ => ();
           E.fail E.LimitExceeded
             ("compressed input size " ^ IntInf.toString totalIn
              ^ " exceeds maxFormatBytes " ^ IntInf.toString cap))
        else ()
      val winCap = IntInf.min (Zstd.defaultMaxWindowBytes, IntInf.max (IntInf.fromInt 1048576, cap))
      val inf = Zstd.newInflater {
        maxOutput = SOME cap,
        maxWindowBytes = SOME winCap,
        multiFrame = true
      }
      val chunks = ref ([] : Word8Vector.vector list)
      val outBytes = ref (IntInf.fromInt 0)
      fun emit sl =
        let val n = Word8VectorSlice.length sl
        in
          if n > 0 then
            let val nextOut = IntInf.+ (!outBytes, IntInf.fromInt n)
            in
              if IntInf.> (nextOut, cap) then
                E.fail E.LimitExceeded
                  ("decompressed zstd stream exceeds maxFormatBytes " ^ IntInf.toString cap)
              else
                (outBytes := nextOut;
                 chunks := Word8VectorSlice.vector sl :: !chunks)
            end
          else ()
        end
      val chunkSz = 16384
      fun pump (off : IntInf.int) : unit =
        if IntInf.>= (off, totalIn) then
          (Zstd.finishInflate inf handle ex => raise mapCompressError ex)
        else
          let
            val rem = IntInf.- (totalIn, off)
            val take = if IntInf.< (rem, IntInf.fromInt chunkSz) then IntInf.toInt rem else chunkSz
            val v = ByteSource.readAt (src, off, take)
          in
            if Word8Vector.length v = 0 then
              (Zstd.finishInflate inf handle ex => raise mapCompressError ex)
            else
              let
                val _ =
                  Zstd.inflateInto (inf, Word8VectorSlice.full v, emit)
                  handle ex => raise mapCompressError ex
              in
                pump (IntInf.+ (off, IntInf.fromInt (Word8Vector.length v)))
              end
          end
      val () =
        (pump (IntInf.fromInt 0) before ByteSource.close src)
        handle ex => (ByteSource.close src handle _ => (); raise ex)
      val srcs = List.map ByteSource.fromBytes (List.rev (!chunks))
    in
      ByteSource.concatSources srcs
    end

  fun writeGzipAtomic (path : string) (emitPlain : ByteSink.sink -> unit) : unit =
    FileIo.withAtomicFile path (fn outSink =>
      let
        val def = Gzip.newDeflater Deflate.Default
        val plainSink = ByteSink.toWriter {
          write = fn sl =>
            if Word8VectorSlice.length sl > 0 then
              ByteSink.writeBytes (outSink, Gzip.deflateChunk (def, sl))
            else (),
          seekAndWrite = NONE,
          flush = fn () => ByteSink.flush outSink,
          close = fn () =>
            let val tail = Gzip.finishDeflate def
            in
              if Word8Vector.length tail > 0 then ByteSink.writeBytes (outSink, tail)
              else ();
              ByteSink.flush outSink
            end
        }
        val () = emitPlain plainSink
      in
        ByteSink.close plainSink
      end)

  fun writeZstdAtomic (path : string) (emitPlain : ByteSink.sink -> unit) : unit =
    FileIo.withAtomicFile path (fn outSink =>
      let
        val def = Zstd.newDeflater Zstd.defaultEncodeOptions
        val plainSink = ByteSink.toWriter {
          write = fn sl =>
            if Word8VectorSlice.length sl > 0 then
              ByteSink.writeBytes (outSink, Zstd.deflateChunk (def, sl))
            else (),
          seekAndWrite = NONE,
          flush = fn () => ByteSink.flush outSink,
          close = fn () =>
            let val tail = Zstd.finishDeflate def
            in
              if Word8Vector.length tail > 0 then ByteSink.writeBytes (outSink, tail)
              else ();
              ByteSink.flush outSink
            end
        }
        val () = emitPlain plainSink
      in
        ByteSink.close plainSink
      end)

  (* ---- Public Functions ---- *)

  fun readMtxGzip (lim : E.limits) (opts : {expandSymmetry : bool}) (path : string) : SparseMtx.header * DS.t =
    let
      val src = decompressGzipSource lim path
    in
      (SparseMtx.readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeMtxGzip (opts : {symmetry : SparseMtx.mtx_symmetry, comments : string list}) (path : string, dyn : DS.t) : unit =
    writeGzipAtomic path (fn sink => SparseMtx.writeSink opts (sink, dyn))

  fun readMtxZstd (lim : E.limits) (opts : {expandSymmetry : bool}) (path : string) : SparseMtx.header * DS.t =
    let
      val src = decompressZstdSource lim path
    in
      (SparseMtx.readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeMtxZstd (opts : {symmetry : SparseMtx.mtx_symmetry, comments : string list}) (path : string, dyn : DS.t) : unit =
    writeZstdAtomic path (fn sink => SparseMtx.writeSink opts (sink, dyn))

  fun readHbGzip (lim : E.limits) (opts : {expandSymmetry : bool}) (path : string)
      : {header : SparseHb.header, mat : DS.t, rhs : DT.t option} =
    let
      val src = decompressGzipSource lim path
    in
      (SparseHb.readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeHbGzip (opts : {title : string, key : string, symmetry : SparseHb.hb_symmetry})
                  (path : string, dyn : DS.t, rhsOpt : DT.t option) : unit =
    writeGzipAtomic path (fn sink => SparseHb.writeSink opts (sink, dyn, rhsOpt))

  fun readTnsGzip (lim : E.limits) (dt : 'a TensorDtype.dtype) (opts : {shape : int list option}) (path : string) : 'a ST.t =
    let
      val src = decompressGzipSource lim path
    in
      (SparseTns.readSource lim dt opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeTnsGzip (path : string, t : 'a ST.t) : unit =
    writeGzipAtomic path (fn sink => SparseTns.writeSink (sink, t))

  fun readTnsZstd (lim : E.limits) (dt : 'a TensorDtype.dtype) (opts : {shape : int list option}) (path : string) : 'a ST.t =
    let
      val src = decompressZstdSource lim path
    in
      (SparseTns.readSource lim dt opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeTnsZstd (path : string, t : 'a ST.t) : unit =
    writeZstdAtomic path (fn sink => SparseTns.writeSink (sink, t))

  fun readAuto (lim : E.limits) (opts : {expandSymmetry : bool}) (path : string) : DS.t =
    let
      val lower = String.map Char.toLower path
    in
      if String.isSuffix ".mtx.gz" lower then #2 (readMtxGzip lim opts path)
      else if String.isSuffix ".mtx.zst" lower then #2 (readMtxZstd lim opts path)
      else if String.isSuffix ".mtx" lower then #2 (SparseMtx.readFile lim opts path)
      else if String.isSuffix ".hb.gz" lower orelse String.isSuffix ".rb.gz" lower then #mat (readHbGzip lim opts path)
      else if String.isSuffix ".hb" lower orelse String.isSuffix ".rb" lower then #mat (SparseHb.readFile lim opts path)
      else if String.isSuffix ".npz" lower then SparseNpz.readFile lim path
      else E.fail E.UnsupportedOperation ("unsupported sparse file extension for readAuto: '" ^ path ^ "'")
    end
end
