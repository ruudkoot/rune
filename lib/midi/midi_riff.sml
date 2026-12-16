(* Microsoft RIFF-RMID (.rmi) container codec (docs/plans/lib/midi.md, M4).

   Implements: MIDI_RIFF *)
structure MidiRiff :> MIDI_RIFF =
struct
  type riff_info = {
    name : string option,
    artist : string option,
    copyright : string option,
    comment : string option,
    software : string option,
    created : string option,
    genre : string option,
    extraInfo : (string * string) list
  }

  type rmid = {
    smf : MidiSmf.smf,
    info : riff_info,
    extraChunks : MidiSmf.raw_chunk list
  }

  val emptyInfo : riff_info = {
    name = NONE, artist = NONE, copyright = NONE, comment = NONE,
    software = NONE, created = NONE, genre = NONE, extraInfo = []
  }

  fun isRmid (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 12
    andalso Binary.fourcc (v, 0) = "RIFF"
    andalso Binary.fourcc (v, 8) = "RMID"

  fun subVec (v, s, len) = Word8VectorSlice.vector (Word8VectorSlice.slice (v, s, SOME len))

  fun stripNulls (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
      fun trimEnd i = if i > 0 andalso Word8Vector.sub (v, i - 1) = 0wx00 then trimEnd (i - 1) else i
    in Byte.bytesToString (subVec (v, 0, trimEnd n)) end

  fun parseInfoList (v : Word8Vector.vector, start : int, stop : int, info0 : riff_info) : riff_info =
    let
      fun lp (off, info : riff_info) =
        if off + 8 > stop then info
        else
          let
            val tag = Binary.fourcc (v, off)
            val sz = Option.getOpt (Binary.u32ToInt (Binary.getU32LE (v, off + 4)), 0)
            val bodyOff = off + 8
            val avail = Int.min (sz, Int.max (0, stop - bodyOff))
            val txt = stripNulls (subVec (v, bodyOff, avail))
            val pad = if avail mod 2 = 1 then 1 else 0
            val info' =
              case tag of
                "INAM" => {name = SOME txt, artist = #artist info, copyright = #copyright info, comment = #comment info, software = #software info, created = #created info, genre = #genre info, extraInfo = #extraInfo info}
              | "IART" => {name = #name info, artist = SOME txt, copyright = #copyright info, comment = #comment info, software = #software info, created = #created info, genre = #genre info, extraInfo = #extraInfo info}
              | "ICOP" => {name = #name info, artist = #artist info, copyright = SOME txt, comment = #comment info, software = #software info, created = #created info, genre = #genre info, extraInfo = #extraInfo info}
              | "ICMT" => {name = #name info, artist = #artist info, copyright = #copyright info, comment = SOME txt, software = #software info, created = #created info, genre = #genre info, extraInfo = #extraInfo info}
              | "ISFT" => {name = #name info, artist = #artist info, copyright = #copyright info, comment = #comment info, software = SOME txt, created = #created info, genre = #genre info, extraInfo = #extraInfo info}
              | "ICRD" => {name = #name info, artist = #artist info, copyright = #copyright info, comment = #comment info, software = #software info, created = SOME txt, genre = #genre info, extraInfo = #extraInfo info}
              | "IGNR" => {name = #name info, artist = #artist info, copyright = #copyright info, comment = #comment info, software = #software info, created = #created info, genre = SOME txt, extraInfo = #extraInfo info}
              | _ => {name = #name info, artist = #artist info, copyright = #copyright info, comment = #comment info, software = #software info, created = #created info, genre = #genre info, extraInfo = (tag, txt) :: #extraInfo info}
          in lp (bodyOff + avail + pad, info') end
    in lp (start, info0) end

  fun parseRmid (opts : MidiSmf.parse_options) (v : Word8Vector.vector) : rmid =
    let
      val n = Word8Vector.length v
      val lim = #limits opts
      val () =
        if n > #maxFileBytes lim then MidiError.fail (MidiError.LimitExceeded, "MIDI-RIFF-SIZE", "RMID exceeds maxFileBytes")
        else if not (isRmid v) then MidiError.failAt (MidiError.InvalidChunk, "MIDI-RIFF-HDR", SOME 0, NONE, "expected RIFF RMID header")
        else ()
      val riffSize =
        case Binary.u32ToInt (Binary.getU32LE (v, 4)) of
          SOME k => k
        | NONE => MidiError.failAt (MidiError.LimitExceeded, "MIDI-RIFF-LEN", SOME 4, NONE, "RIFF length overflow")
      val stop = Int.min (n, 8 + riffSize)
      val smfOpt = ref (NONE : MidiSmf.smf option)
      val infoRef = ref emptyInfo
      val extrasRev = ref ([] : MidiSmf.raw_chunk list)

      fun walk (depth, off) =
        if depth > #maxRiffDepth lim then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-RIFF-DEPTH", "RIFF nesting depth exceeded")
        else if off + 8 > stop then ()
        else
          let
            val tag = Binary.fourcc (v, off)
            val sz =
              case Binary.u32ToInt (Binary.getU32LE (v, off + 4)) of
                SOME k => if k > #maxChunkBytes lim then MidiError.fail (MidiError.LimitExceeded, "MIDI-RIFF-CLEN", "RIFF chunk exceeds maxChunkBytes") else k
              | NONE => MidiError.fail (MidiError.LimitExceeded, "MIDI-RIFF-CLEN", "RIFF chunk length overflow")
            val bodyOff = off + 8
            val avail = Int.min (sz, Int.max (0, stop - bodyOff))
            val pad = if avail mod 2 = 1 then 1 else 0
            val () =
              if tag = "data" then
                smfOpt := SOME (MidiSmf.parseBytes opts (subVec (v, bodyOff, avail)))
              else if tag = "LIST" andalso avail >= 4 andalso Binary.fourcc (v, bodyOff) = "INFO" then
                infoRef := parseInfoList (v, bodyOff + 4, bodyOff + avail, !infoRef)
              else
                extrasRev := {fourcc = tag, data = subVec (v, bodyOff, avail)} :: !extrasRev
          in walk (depth, bodyOff + avail + pad) end
      val () = walk (0, 12)
    in
      case !smfOpt of
        SOME smf => {smf = smf, info = !infoRef, extraChunks = List.rev (!extrasRev)}
      | NONE => MidiError.fail (MidiError.InvalidChunk, "MIDI-RIFF-NODATA", "RIFF RMID missing 'data' SMF chunk")
    end

  fun pushChunkLE (buf : ByteBuf.t, fourcc : string, data : Word8Vector.vector) : unit =
    let val len = Word8Vector.length data
    in
      ByteBuf.pushString (buf, fourcc);
      ByteBuf.pushU32LE (buf, Word32.fromInt len);
      ByteBuf.pushBytes (buf, data);
      if len mod 2 = 1 then ByteBuf.pushByte (buf, 0wx00) else ()
    end

  fun encodeRmid (opts : MidiSmf.write_options) ({smf, info, extraChunks} : rmid) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 512
      val () = (ByteBuf.pushString (buf, "RIFF"); ByteBuf.pushU32LE (buf, 0w0); ByteBuf.pushString (buf, "RMID"))
      val smfBytes = MidiSmf.encodeBytes opts smf
      val () = pushChunkLE (buf, "data", smfBytes)

      val infoPairs =
        (case #name info of SOME s => [("INAM", s)] | NONE => [])
        @ (case #artist info of SOME s => [("IART", s)] | NONE => [])
        @ (case #copyright info of SOME s => [("ICOP", s)] | NONE => [])
        @ (case #comment info of SOME s => [("ICMT", s)] | NONE => [])
        @ (case #software info of SOME s => [("ISFT", s)] | NONE => [])
        @ (case #created info of SOME s => [("ICRD", s)] | NONE => [])
        @ (case #genre info of SOME s => [("IGNR", s)] | NONE => [])
        @ #extraInfo info
      val () =
        if null infoPairs then ()
        else
          let
            val lbuf = ByteBuf.new 128
            val () = ByteBuf.pushString (lbuf, "INFO")
            val () = List.app (fn (k, s) =>
              let val raw = Byte.stringToBytes (s ^ "\000")
              in pushChunkLE (lbuf, k, raw) end) infoPairs
          in pushChunkLE (buf, "LIST", ByteBuf.toVector lbuf) end

      val () = List.app (fn {fourcc, data} => pushChunkLE (buf, fourcc, data)) extraChunks
      val totalPayload = ByteBuf.length buf - 8
      val () = ByteBuf.setU32LE (buf, 4, Word32.fromInt totalPayload)
    in ByteBuf.toVector buf end

  fun parseAny opts bytes =
    if isRmid bytes then #smf (parseRmid opts bytes)
    else MidiSmf.parseBytes opts bytes
end
