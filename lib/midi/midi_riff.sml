(* Microsoft RIFF-RMID (.rmi) container codec delegated onto lib/riff
   (docs/plans/lib/midi.md, M4; docs/plans/lib/audio.md, M1).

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

  fun fromRiffInfo (ri : Riff.info) : riff_info =
    let
      fun opt (k, NONE) = [] | opt (k, SOME s) = [(k, s)]
      val extra =
        opt ("IPRD", #product ri) @ opt ("IENG", #engineer ri) @ opt ("ITCH", #technician ri)
        @ opt ("ISRC", #source ri) @ opt ("ISBJ", #subject ri) @ opt ("IKEY", #keywords ri)
        @ opt ("IMED", #medium ri) @ opt ("ITRK", #track ri) @ opt ("ICMS", #commissioned ri)
        @ #extra ri
    in
      {name = #name ri, artist = #artist ri, copyright = #copyright ri,
       comment = #comment ri, software = #software ri, created = #created ri,
       genre = #genre ri, extraInfo = extra}
    end

  fun toRiffInfo (i : riff_info) : Riff.info = {
    name = #name i, artist = #artist i, product = NONE, created = #created i,
    comment = #comment i, genre = #genre i, software = #software i,
    copyright = #copyright i, engineer = NONE, technician = NONE,
    source = NONE, subject = NONE, keywords = NONE, medium = NONE,
    track = NONE, commissioned = NONE, extra = #extraInfo i
  }

  fun parseRmid (opts : MidiSmf.parse_options) (v : Word8Vector.vector) : rmid =
    let
      val lim = #limits opts
      val riffLim : Riff.limits = {
        mode = case #mode opts of MidiSmf.Strict => Riff.Strict | MidiSmf.Lenient => Riff.Lenient,
        maxFileBytes = #maxFileBytes lim,
        maxChunkBytes = #maxChunkBytes lim,
        maxChunks = 4096,
        maxDepth = #maxRiffDepth lim
      }
      val doc =
        Riff.parse riffLim v
        handle Riff.RiffError {code, offset, message} =>
          let
            val k =
              case code of
                Riff.LimitExceeded => MidiError.LimitExceeded
              | Riff.TruncatedData => MidiError.TruncatedInput
              | _ => MidiError.InvalidChunk
          in MidiError.failAt (k, "MIDI-RIFF", offset, NONE, message) end
      val () =
        if #formType doc <> "RMID" then
          MidiError.failAt (MidiError.InvalidChunk, "MIDI-RIFF-HDR", SOME 8, NONE, "expected RIFF RMID header")
        else ()
      val smfOpt = ref (NONE : MidiSmf.smf option)
      val infoRef = ref emptyInfo
      val extrasRev = ref ([] : MidiSmf.raw_chunk list)
      val () = List.app (fn {fourcc, data} =>
        if fourcc = "data" then
          smfOpt := SOME (MidiSmf.parseBytes opts data)
        else if fourcc = "LIST" andalso Word8Vector.length data >= 4 andalso Binary.fourcc (data, 0) = "INFO" then
          infoRef := fromRiffInfo (Riff.parseInfo data)
        else
          extrasRev := {fourcc = fourcc, data = data} :: !extrasRev) (#chunks doc)
    in
      case !smfOpt of
        SOME smf => {smf = smf, info = !infoRef, extraChunks = List.rev (!extrasRev)}
      | NONE => MidiError.fail (MidiError.InvalidChunk, "MIDI-RIFF-NODATA", "RIFF RMID missing 'data' SMF chunk")
    end

  fun encodeRmid (opts : MidiSmf.write_options) ({smf, info, extraChunks} : rmid) : Word8Vector.vector =
    let
      val smfChunk : Riff.raw_chunk = {fourcc = "data", data = MidiSmf.encodeBytes opts smf}
      val infoChunks = case Riff.encodeInfo (toRiffInfo info) of SOME c => [c] | NONE => []
      val doc : Riff.document = {
        kind = Riff.Riff32,
        formType = "RMID",
        ds64 = NONE,
        chunks = [smfChunk] @ infoChunks @ extraChunks
      }
    in Riff.encode doc end

  fun parseAny (opts : MidiSmf.parse_options) (v : Word8Vector.vector) : MidiSmf.smf =
    if isRmid v then #smf (parseRmid opts v)
    else MidiSmf.parseBytes opts v
end
