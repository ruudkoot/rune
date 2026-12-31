(* Bounded plain and Gzip file readers and atomic writers for combinatorial OR.

   Implements: COMBOPT_IO *)
structure CombOptIo :> COMBOPT_IO =
struct
  structure E = CombOptError
  structure L = CombOptLimits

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
          E.fail (E.LimitExceeded, "file '" ^ path ^ "' exceeds maxBytes " ^ IntInf.toString limit)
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
                    E.fail (E.LimitExceeded, "decompressed gzip stream exceeds maxBytes " ^ IntInf.toString cap)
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
    let val payload = if compress then Gzip.compress Deflate.Default data else data
    in FileIo.writeBytesAtomic (path, payload) end

  fun readText lim path = Byte.bytesToString (readBytesMaybeGzip lim path)
  fun writeText opts (path, text) = writeBytesMaybeGzip opts (path, Byte.stringToBytes text)

  fun readSetCoverOrlib lim path = CombOptCodec.parseSetCoverOrlib lim (readText lim path)
  fun writeSetCoverOrlib opts (path, m) = writeText opts (path, CombOptCodec.formatSetCoverOrlib m)

  fun readSetCoverRail lim path = CombOptCodec.parseSetCoverRail lim (readText lim path)
  fun writeSetCoverRail opts (path, m) = writeText opts (path, CombOptCodec.formatSetCoverRail m)

  fun readSetCoverProto lim path = CombOptProto.decodeSetCoverProto lim (readBytesMaybeGzip lim path)
  fun writeSetCoverProto opts (path, m) = writeBytesMaybeGzip opts (path, CombOptProto.encodeSetCoverProto m)

  fun readSetCoverSolutionProto lim path = CombOptProto.decodeSetCoverSolution lim (readBytesMaybeGzip lim path)
  fun writeSetCoverSolutionProto opts (path, nm, sol) =
    writeBytesMaybeGzip opts (path, CombOptProto.encodeSetCoverSolution (nm, sol))

  fun readVbp lim path = CombOptCodec.parseVbp lim (readText lim path)
  fun writeVbp opts (path, p) = writeText opts (path, CombOptCodec.formatVbp p)

  fun readVbpProto lim path = CombOptProto.decodeVbpProblem lim (readBytesMaybeGzip lim path)
  fun writeVbpProto opts (path, p) = writeBytesMaybeGzip opts (path, CombOptProto.encodeVbpProblem p)

  fun readPack2d lim inst path = CombOptCodec.parsePack2d lim inst (readText lim path)
  fun writePack2d opts (path, p) = writeText opts (path, CombOptCodec.formatPack2d p)

  fun readPack2dProto lim path = CombOptProto.decodePack2dProblem lim (readBytesMaybeGzip lim path)
  fun writePack2dProto opts (path, p) = writeBytesMaybeGzip opts (path, CombOptProto.encodePack2dProblem p)

  fun readJssp lim path = CombOptCodec.parseJssp lim (readText lim path)
  fun writeJssp opts (path, p) = writeText opts (path, CombOptCodec.formatJssp p)

  fun readFjssp lim path = CombOptCodec.parseFjssp lim (readText lim path)
  fun writeFjssp opts (path, p) = writeText opts (path, CombOptCodec.formatFjssp p)

  fun readJsspProto lim path = CombOptProto.decodeJsspProblem lim (readBytesMaybeGzip lim path)
  fun writeJsspProto opts (path, p) = writeBytesMaybeGzip opts (path, CombOptProto.encodeJsspProblem p)

  fun readRcpspPsplib lim path = CombOptCodec.parseRcpspPsplib lim (readText lim path)
  fun readRcpspPatterson lim path = CombOptCodec.parseRcpspPatterson lim (readText lim path)
  fun readRcpspProgenMax lim path = CombOptCodec.parseRcpspProgenMax lim (readText lim path)
  fun writeRcpspPatterson opts (path, p) = writeText opts (path, CombOptCodec.formatRcpspPatterson p)

  fun readRcpspProto lim path = CombOptProto.decodeRcpspProblem lim (readBytesMaybeGzip lim path)
  fun writeRcpspProto opts (path, p) = writeBytesMaybeGzip opts (path, CombOptProto.encodeRcpspProblem p)

  fun readCourseProto lim path = CombOptProto.decodeCourseModel lim (readBytesMaybeGzip lim path)
  fun writeCourseProto opts (path, p) = writeBytesMaybeGzip opts (path, CombOptProto.encodeCourseModel p)

  fun readQap lim path = CombOptCodec.parseQap lim (readText lim path)
  fun writeQap opts (path, p) = writeText opts (path, CombOptCodec.formatQap p)
end
