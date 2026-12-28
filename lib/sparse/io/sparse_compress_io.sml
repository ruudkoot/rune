(* Streaming Gzip and Zstandard compressed Matrix Market (`.mtx.gz`/`.mtx.zst`),
   Harwell-Boeing (`.hb.gz`), and FROSTT (`.tns.gz`/`.tns.zst`) sparse matrix
   and tensor readers and writers with decompressed-byte bomb limits.

   Implements: SPARSE_COMPRESS_IO *)
structure SparseCompressIo :> SPARSE_COMPRESS_IO =
struct
  structure E = SparseError
  structure L = SparseLimits
  structure DS = DynSparse
  structure DT = DynTensor
  structure ST = SparseTensor

  fun mapCompressError (Deflate.CompressError {code, message, ...}) : exn =
        if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" then
          E.Error {code = E.LimitExceeded, message = "compressed stream limit exceeded: " ^ message}
        else
          E.Error {code = E.InvalidFormat, message = "compressed stream error (" ^ code ^ "): " ^ message}
    | mapCompressError ex = ex

  fun decompressGzipSource (lim : L.t) (path : string) : ByteSource.source =
    let
      val () = L.validate lim
      val src = ByteSource.fromFile path
      val totalIn = ByteSource.size src
      val cap = #maxFormatBytes lim
      val () =
        if totalIn = IntInf.fromInt 0 then
          (ByteSource.close src handle _ => ();
           E.fail (E.InvalidFormat, "compressed gzip input is empty"))
        else if IntInf.> (totalIn, cap) then
          (ByteSource.close src handle _ => ();
           E.fail (E.LimitExceeded,
             ("compressed input size " ^ IntInf.toString totalIn
              ^ " exceeds maxFormatBytes " ^ IntInf.toString cap)))
        else ()
      val inf =
        Gzip.newInflater {maxOutput = SOME cap}
        handle ex => (ByteSource.close src handle _ => (); raise mapCompressError ex)
      val chunks = ref ([] : Word8Vector.vector list)
      val outBytes = ref (IntInf.fromInt 0)
      fun emit sl =
        let val n = Word8VectorSlice.length sl
        in
          if n > 0 then
            let val nextOut = IntInf.+ (!outBytes, IntInf.fromInt n)
            in
              if IntInf.> (nextOut, cap) then
                E.fail (E.LimitExceeded,
                  ("decompressed gzip stream exceeds maxFormatBytes " ^ IntInf.toString cap))
              else
                (outBytes := nextOut;
                 chunks := Word8VectorSlice.vector sl :: !chunks)
            end
          else ()
        end
      val chunkSz = 16384
      fun feedSlice sl =
        let val remLen = Word8VectorSlice.length sl
        in
          if remLen = 0 then ()
          else
            let
              val {consumed, finished} =
                Gzip.inflateInto (inf, sl, emit)
                handle ex => raise mapCompressError ex
            in
              if consumed <= 0 then
                if finished then
                  E.fail (E.InvalidFormat, "trailing unexpected bytes after gzip stream")
                else
                  E.fail (E.InvalidFormat, "stalled gzip stream decoding")
              else if consumed < remLen then
                feedSlice (Word8VectorSlice.subslice (sl, consumed, NONE))
              else ()
            end
        end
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
              (feedSlice (Word8VectorSlice.full v);
               pump (IntInf.+ (off, IntInf.fromInt (Word8Vector.length v))))
          end
      val () =
        (pump (IntInf.fromInt 0) before ByteSource.close src)
        handle ex => (ByteSource.close src handle _ => (); raise ex)
      val srcs = List.map ByteSource.fromBytes (List.rev (!chunks))
    in
      ByteSource.concatSources srcs
    end

  fun decompressZstdSource (lim : L.t) (path : string) : ByteSource.source =
    let
      val () = L.validate lim
      val src = ByteSource.fromFile path
      val totalIn = ByteSource.size src
      val cap = #maxFormatBytes lim
      val () =
        if totalIn = IntInf.fromInt 0 then
          (ByteSource.close src handle _ => ();
           E.fail (E.InvalidFormat, "compressed zstd input is empty"))
        else if IntInf.> (totalIn, cap) then
          (ByteSource.close src handle _ => ();
           E.fail (E.LimitExceeded,
             ("compressed input size " ^ IntInf.toString totalIn
              ^ " exceeds maxFormatBytes " ^ IntInf.toString cap)))
        else ()
      val winCap = IntInf.min (Zstd.defaultMaxWindowBytes, IntInf.max (IntInf.fromInt 1048576, cap))
      val inf =
        Zstd.newInflater {
          maxOutput = SOME cap,
          maxWindowBytes = SOME winCap,
          multiFrame = true
        }
        handle ex => (ByteSource.close src handle _ => (); raise mapCompressError ex)
      val chunks = ref ([] : Word8Vector.vector list)
      val outBytes = ref (IntInf.fromInt 0)
      fun emit sl =
        let val n = Word8VectorSlice.length sl
        in
          if n > 0 then
            let val nextOut = IntInf.+ (!outBytes, IntInf.fromInt n)
            in
              if IntInf.> (nextOut, cap) then
                E.fail (E.LimitExceeded,
                  ("decompressed zstd stream exceeds maxFormatBytes " ^ IntInf.toString cap))
              else
                (outBytes := nextOut;
                 chunks := Word8VectorSlice.vector sl :: !chunks)
            end
          else ()
        end
      val chunkSz = 16384
      fun feedSlice sl =
        let val remLen = Word8VectorSlice.length sl
        in
          if remLen = 0 then ()
          else
            let
              val {consumed, finished} =
                Zstd.inflateInto (inf, sl, emit)
                handle ex => raise mapCompressError ex
            in
              if consumed <= 0 then
                if finished then
                  E.fail (E.InvalidFormat, "trailing unexpected bytes after zstd stream")
                else
                  E.fail (E.InvalidFormat, "stalled zstd stream decoding")
              else if consumed < remLen then
                feedSlice (Word8VectorSlice.subslice (sl, consumed, NONE))
              else ()
            end
        end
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
              (feedSlice (Word8VectorSlice.full v);
               pump (IntInf.+ (off, IntInf.fromInt (Word8Vector.length v))))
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
        val def = Gzip.newDeflater Deflate.Default handle ex => raise mapCompressError ex
        val closed = ref false
        val plainSink = ByteSink.toWriter {
          write = fn sl =>
            if Word8VectorSlice.length sl > 0 then
              let
                val out = Gzip.deflateChunk (def, sl) handle ex => raise mapCompressError ex
              in
                ByteSink.writeBytes (outSink, out)
              end
            else (),
          seekAndWrite = NONE,
          flush = fn () => ByteSink.flush outSink,
          close = fn () =>
            if !closed then ()
            else
              let
                val () = closed := true
                val tail = Gzip.finishDeflate def handle ex => raise mapCompressError ex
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
        val def = Zstd.newDeflater Zstd.defaultEncodeOptions handle ex => raise mapCompressError ex
        val closed = ref false
        val plainSink = ByteSink.toWriter {
          write = fn sl =>
            if Word8VectorSlice.length sl > 0 then
              let
                val out = Zstd.deflateChunk (def, sl) handle ex => raise mapCompressError ex
              in
                ByteSink.writeBytes (outSink, out)
              end
            else (),
          seekAndWrite = NONE,
          flush = fn () => ByteSink.flush outSink,
          close = fn () =>
            if !closed then ()
            else
              let
                val () = closed := true
                val tail = Zstd.finishDeflate def handle ex => raise mapCompressError ex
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

  fun readMtxGzip (lim : L.t) (opts : {expandSymmetry : bool}) (path : string) : SparseMtx.header * DS.t =
    let
      val src = decompressGzipSource lim path
    in
      (SparseMtx.readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeMtxGzip (opts : {symmetry : SparseMtx.mtx_symmetry, comments : string list}) (path : string, dyn : DS.t) : unit =
    writeGzipAtomic path (fn sink => SparseMtx.writeSink opts (sink, dyn))

  fun readMtxZstd (lim : L.t) (opts : {expandSymmetry : bool}) (path : string) : SparseMtx.header * DS.t =
    let
      val src = decompressZstdSource lim path
    in
      (SparseMtx.readSource lim opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeMtxZstd (opts : {symmetry : SparseMtx.mtx_symmetry, comments : string list}) (path : string, dyn : DS.t) : unit =
    writeZstdAtomic path (fn sink => SparseMtx.writeSink opts (sink, dyn))

  fun readHbGzip (lim : L.t) (opts : {expandSymmetry : bool}) (path : string)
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

  fun readTnsGzip (lim : L.t) (dt : 'a TensorDtype.dtype) (opts : {shape : int list option}) (path : string) : 'a ST.t =
    let
      val src = decompressGzipSource lim path
    in
      (SparseTns.readSource lim dt opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeTnsGzip (path : string, t : 'a ST.t) : unit =
    writeGzipAtomic path (fn sink => SparseTns.writeSink (sink, t))

  fun readTnsZstd (lim : L.t) (dt : 'a TensorDtype.dtype) (opts : {shape : int list option}) (path : string) : 'a ST.t =
    let
      val src = decompressZstdSource lim path
    in
      (SparseTns.readSource lim dt opts src before ByteSource.close src)
      handle ex => (ByteSource.close src handle _ => (); raise ex)
    end

  fun writeTnsZstd (path : string, t : 'a ST.t) : unit =
    writeZstdAtomic path (fn sink => SparseTns.writeSink (sink, t))

  fun readAuto (lim : L.t) (opts : {expandSymmetry : bool}) (path : string) : DS.t =
    let
      val () = L.validate lim
      val lower = String.map Char.toLower path
    in
      if String.isSuffix ".mtx.gz" lower then #2 (readMtxGzip lim opts path)
      else if String.isSuffix ".mtx.zst" lower then #2 (readMtxZstd lim opts path)
      else if String.isSuffix ".mtx" lower then #2 (SparseMtx.readFile lim opts path)
      else if String.isSuffix ".hb.gz" lower orelse String.isSuffix ".rb.gz" lower then #mat (readHbGzip lim opts path)
      else if String.isSuffix ".hb" lower orelse String.isSuffix ".rb" lower then #mat (SparseHb.readFile lim opts path)
      else if String.isSuffix ".npz" lower then SparseNpz.readFile lim path
      else E.fail (E.UnsupportedOperation, ("unsupported sparse file extension for readAuto: '" ^ path ^ "'"))
    end
end
