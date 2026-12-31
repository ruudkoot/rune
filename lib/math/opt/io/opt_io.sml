(* Bounded plain and Gzip-compressed file readers and atomic writers for MPS,
   QPS, CPLEX `.lp`/`.sol`, SDPA, compact binary snapshots, and OR-Tools
   `MPModelProto` files.

   Implements: OPT_IO *)
structure OptIo :> OPT_IO =
struct
  structure E = OptError
  structure L = OptLimits

  fun mapCompressError (Deflate.CompressError {code, message, ...}) : exn =
        if code = "OUTPUT-LIMIT" then
          E.Error {code = E.LimitExceeded, message = "compressed stream exceeds maxBytes: " ^ message}
        else
          E.Error {code = E.CodecError, message = "gzip decode error (" ^ code ^ "): " ^ message}
    | mapCompressError ex = ex

  fun endsWithCI (s : string, suffix : string) : bool =
    let
      val n = String.size s
      val k = String.size suffix
    in
      if k > n then false
      else
        let val tail = String.map Char.toLower (String.substring (s, n - k, k))
        in tail = String.map Char.toLower suffix end
    end

  fun stripSuffixCI (s : string, suffix : string) : string =
    if endsWithCI (s, suffix) then
      String.substring (s, 0, String.size s - String.size suffix)
    else s

  (* Bounded read of plain or Gzip-compressed file strictly enforcing `#maxBytes lim`
     on BOTH compressed file length and decompressed output stream. *)
  fun readBytesMaybeGzip (lim : L.t) (path : string) : Word8Vector.vector =
    let
      val () = L.validate lim
      val cap = #maxBytes lim
      val raw =
        FileIo.readBytesBounded (cap, path)
        handle FileIo.FileTooLarge {limit, ...} =>
          E.fail (E.LimitExceeded,
            "file '" ^ path ^ "' exceeds maxBytes " ^ IntInf.toString limit)
    in
      if Gzip.isGzip raw orelse endsWithCI (path, ".gz") then
        let
          val inf =
            Gzip.newInflater {maxOutput = SOME cap}
            handle ex => raise mapCompressError ex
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
                      "decompressed gzip stream exceeds maxBytes " ^ IntInf.toString cap)
                  else
                    (outBytes := nextOut;
                     chunks := Word8VectorSlice.vector sl :: !chunks)
                end
              else ()
            end
          fun feedSlice sl =
            let val rem = Word8VectorSlice.length sl
            in
              if rem = 0 then ()
              else
                let
                  val {consumed, finished} =
                    Gzip.inflateInto (inf, sl, emit)
                    handle ex => raise mapCompressError ex
                in
                  if consumed <= 0 then
                    if finished then E.fail (E.CodecError, "trailing bytes after gzip stream")
                    else E.fail (E.CodecError, "stalled gzip decode")
                  else if consumed < rem then
                    feedSlice (Word8VectorSlice.subslice (sl, consumed, NONE))
                  else ()
                end
            end
          val () = feedSlice (Word8VectorSlice.full raw)
          val () = Gzip.finishInflate inf handle ex => raise mapCompressError ex
        in
          Word8Vector.concat (List.rev (!chunks))
        end
      else raw
    end

  fun writeBytesMaybeGzip ({compress} : {compress : bool}) (path : string, data : Word8Vector.vector) : unit =
    let
      val payload =
        if compress then Gzip.compress Deflate.Default data
        else data
    in
      FileIo.writeBytesAtomic (path, payload)
    end

  fun readMps (lim : L.t) (path : string) : OptModel.t =
    OptCodec.parseMps lim (Byte.bytesToString (readBytesMaybeGzip lim path))

  fun writeMps (opts : {compress : bool}) (path : string, model : OptModel.t) : unit =
    writeBytesMaybeGzip opts (path, Byte.stringToBytes (OptCodec.formatMps model))

  fun readQps (lim : L.t) (path : string) : OptModel.t =
    OptCodec.parseQps lim (Byte.bytesToString (readBytesMaybeGzip lim path))

  fun writeQps (opts : {compress : bool}) (path : string, model : OptModel.t) : unit =
    writeBytesMaybeGzip opts (path, Byte.stringToBytes (OptCodec.formatQps model))

  fun readLp (lim : L.t) (path : string) : OptModel.t =
    OptCodec.parseLp lim (Byte.bytesToString (readBytesMaybeGzip lim path))

  fun writeLp (opts : {compress : bool}) (path : string, model : OptModel.t) : unit =
    writeBytesMaybeGzip opts (path, Byte.stringToBytes (OptCodec.formatLp model))

  fun readSol (lim : L.t) (path : string) : {objVal : real option, values : (string * real) list} =
    OptCodec.parseSol lim (Byte.bytesToString (readBytesMaybeGzip lim path))

  fun writeSol (opts : {compress : bool})
               (path : string, sol : {objVal : real option, values : (string * real) list}) : unit =
    writeBytesMaybeGzip opts (path, Byte.stringToBytes (OptCodec.formatSol sol))

  fun readMpModelProto (lim : L.t) (path : string) : OptModel.t =
    OptProto.decodeMpModel lim (readBytesMaybeGzip lim path)

  fun writeMpModelProto (opts : {compress : bool}) (path : string, model : OptModel.t) : unit =
    writeBytesMaybeGzip opts (path, OptProto.encodeMpModel model)

  fun readMathOptModelProto (lim : L.t) (path : string) : OptModel.t =
    OptProto.decodeMathOptModel lim (readBytesMaybeGzip lim path)

  fun writeMathOptModelProto (opts : {compress : bool}) (path : string, model : OptModel.t) : unit =
    writeBytesMaybeGzip opts (path, OptProto.encodeMathOptModel model)

  fun readMathOptResultProto (lim : L.t) (path : string) : OptProto.mathopt_result =
    OptProto.decodeMathOptResult lim (readBytesMaybeGzip lim path)

  fun writeMathOptResultProto (opts : {compress : bool}) (path : string, res : OptProto.mathopt_result) : unit =
    writeBytesMaybeGzip opts (path, OptProto.encodeMathOptResult res)

  fun readSdpa (lim : L.t) (path : string) : OptSdp.problem =
    OptCodec.parseSdpa lim (Byte.bytesToString (readBytesMaybeGzip lim path))

  fun writeSdpa (opts : {compress : bool}) (path : string, prob : OptSdp.problem) : unit =
    writeBytesMaybeGzip opts (path, Byte.stringToBytes (OptCodec.formatSdpa prob))

  fun readBinary (lim : L.t) (path : string) : OptModel.t =
    OptCodec.decodeBinary lim (readBytesMaybeGzip lim path)

  fun writeBinary (opts : {compress : bool}) (path : string, model : OptModel.t) : unit =
    writeBytesMaybeGzip opts (path, OptCodec.encodeBinary model)

  fun readAuto (lim : L.t) (path : string) : OptModel.t =
    let
      val base = stripSuffixCI (path, ".gz")
    in
      if endsWithCI (base, ".mps") then readMps lim path
      else if endsWithCI (base, ".qps") then readQps lim path
      else if endsWithCI (base, ".lp") then readLp lim path
      else if endsWithCI (base, ".mathopt.pb") then readMathOptModelProto lim path
      else if endsWithCI (base, ".pb") then readMpModelProto lim path
      else if endsWithCI (base, ".dat-s") orelse endsWithCI (base, ".sdpa") then
        OptCodec.parseSdpaModel lim (Byte.bytesToString (readBytesMaybeGzip lim path))
      else if endsWithCI (base, ".ropt") orelse endsWithCI (base, ".bin") then
        readBinary lim path
      else
        E.fail (E.CodecError, "unsupported optimization file extension for '" ^ path ^ "'")
    end
end
