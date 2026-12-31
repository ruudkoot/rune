(* Bounded plain and Gzip-compressed file I/O for CP-SAT Protobuf payloads.

   Implements: CPSAT_IO *)
structure CpSatIo :> CPSAT_IO =
struct
  structure E = CpSatError
  structure L = CpSatLimits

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

  fun readModelProto (lim : L.t) (path : string) : CpModel.t =
    CpSatProto.decodeModel lim (readBytesMaybeGzip lim path)

  fun writeModelProto (opts : {compress : bool}) (path : string, model : CpModel.t) : unit =
    writeBytesMaybeGzip opts (path, CpSatProto.encodeModel model)

  fun readResponseProto (lim : L.t) (path : string) : CpSolver.response =
    CpSatProto.decodeResponse lim (readBytesMaybeGzip lim path)

  fun writeResponseProto (opts : {compress : bool}) (path : string, resp : CpSolver.response) : unit =
    writeBytesMaybeGzip opts (path, CpSatProto.encodeResponse resp)

  fun readFlatZinc (lim : L.t) (path : string) : FlatZinc.model =
    FlatZinc.parse lim (Byte.bytesToString (readBytesMaybeGzip lim path))

  fun readBooleanProblem (lim : L.t) (path : string) : Bop.problem =
    CpSatProto.decodeBooleanProblem lim (readBytesMaybeGzip lim path)

  fun writeBooleanProblem (opts : {compress : bool}) (path : string, prob : Bop.problem) : unit =
    writeBytesMaybeGzip opts (path, CpSatProto.encodeBooleanProblem prob)
end
