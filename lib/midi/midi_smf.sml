(* Standard MIDI File (SMF 1.0 Formats 0, 1, 2) binary reader, streaming track
   decoder, and writer (docs/plans/lib/midi.md, M4).

   Implements: MIDI_SMF *)
structure MidiSmf :> MIDI_SMF =
struct
  structure M = MidiMsg

  datatype smf_format = Format0 | Format1 | Format2

  datatype division =
      Ppqn of int
    | Smpte of {rate : M.smpte_rate, ticksPerFrame : int}

  type track_event = {
    delta : int,
    tick : IntInf.int,
    event : M.smf_event
  }

  type track = {
    events : track_event list,
    rawBytes : Word8Vector.vector option
  }

  type raw_chunk = {
    fourcc : string,
    data : Word8Vector.vector
  }

  type smf = {
    format : smf_format,
    division : division,
    tracks : track list,
    extraChunks : raw_chunk list
  }

  datatype parse_mode = Strict | Lenient

  type parse_options = {
    mode : parse_mode,
    textEncoding : Encoding.scheme option,
    limits : MidiLimits.limits
  }

  type write_options = {
    runningStatus : bool,
    ensureEndOfTrack : bool
  }

  val defaultParseOptions : parse_options = {
    mode = Lenient,
    textEncoding = NONE,
    limits = MidiLimits.defaults
  }

  val strictParseOptions : parse_options = {
    mode = Strict,
    textEncoding = SOME Encoding.Utf8,
    limits = MidiLimits.defaults
  }

  val defaultWriteOptions : write_options = {
    runningStatus = true,
    ensureEndOfTrack = true
  }

  fun bAt (v, i) = Word8.toInt (Word8Vector.sub (v, i))

  fun subVec (v, start, len) =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, start, SOME len))

  fun decodeTextBytes (encOpt : Encoding.scheme option, raw : Word8Vector.vector) : string =
    case encOpt of
      SOME sch =>
        (Encoding.decodeBytesWith (sch, Encoding.Replace, raw) handle _ => Byte.bytesToString raw)
    | NONE =>
        (Encoding.decodeBytes (Encoding.Utf8, raw)
         handle Encoding.EncodingError _ =>
           (Encoding.decodeBytes (Encoding.ShiftJis, raw)
            handle Encoding.EncodingError _ =>
              (Encoding.decodeBytesWith (Encoding.Windows1252, Encoding.Replace, raw)
               handle _ => Byte.bytesToString raw)))

  fun decodeDivision (rawWord : int) : division =
    if rawWord < 0x8000 then
      if rawWord = 0 then MidiError.fail (MidiError.InvalidChunk, "MIDI-SMF-DIV", "PPQN division cannot be 0")
      else Ppqn rawWord
    else
      let
        val hiSigned = (rawWord div 256) - 256
        val tpf = rawWord mod 256
        val () = if tpf = 0 then MidiError.fail (MidiError.InvalidChunk, "MIDI-SMF-DIV", "SMPTE ticksPerFrame cannot be 0") else ()
        val rate =
          case hiSigned of
            ~24 => M.Fps24
          | ~25 => M.Fps25
          | ~29 => M.Fps29_97Drop
          | ~30 => M.Fps30
          | _ => MidiError.fail (MidiError.InvalidChunk, "MIDI-SMF-SMPTE", "unsupported SMPTE rate " ^ Int.toString hiSigned)
      in Smpte {rate = rate, ticksPerFrame = tpf} end

  fun encodeDivision (d : division) : int =
    case d of
      Ppqn p => Int.max (1, Int.min (32767, p))
    | Smpte {rate, ticksPerFrame} =>
        let
          val hi = case rate of M.Fps24 => 256 - 24 | M.Fps25 => 256 - 25 | M.Fps29_97Drop => 256 - 29 | M.Fps30 => 256 - 30
        in hi * 256 + Int.max (1, Int.min (255, ticksPerFrame)) end

  val maxIntVal : int = Option.getOpt (Int.maxInt, 1073741823)
  val maxIntInf : IntInf.int = IntInf.fromInt maxIntVal

  fun validateLimits (lim : MidiLimits.limits) : unit =
    if #maxFileBytes lim < 0 orelse #maxTracks lim < 0 orelse #maxEventsPerTrack lim < 0
       orelse #maxTotalEvents lim < 0 orelse #maxSysExBytes lim < 0 orelse #maxMetaBytes lim < 0
       orelse #maxChunkBytes lim < 0 orelse #maxUnknownChunks lim < 0 orelse #maxUmpPackets lim < 0
       orelse #maxRiffDepth lim < 0 then
      MidiError.fail (MidiError.LimitExceeded, "MIDI-LIM", "MIDI limits must be non-negative")
    else ()

  fun decodeMeta (strict : bool, encOpt : Encoding.scheme option, trkIdx : int option, off : int, tag : int, data : Word8Vector.vector) : M.meta_event =
    let
      val n = Word8Vector.length data
      fun badMeta msg = MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-META", SOME off, trkIdx, msg)
    in
      case M.textKindFromTag tag of
        SOME tk => M.MetaText {kind = tk, raw = data, text = decodeTextBytes (encOpt, data)}
      | NONE =>
          case tag of
            0x00 =>
              if n = 2 then M.MetaSequenceNumber (SOME (Binary.getU16BE (data, 0)))
              else if n = 0 then M.MetaSequenceNumber NONE
              else if strict then badMeta "Sequence Number meta event must be 0 or 2 bytes"
              else M.MetaSequenceNumber NONE
          | 0x20 =>
              if strict andalso (n <> 1 orelse bAt (data, 0) > 15) then
                badMeta "Channel Prefix meta event must be 1 byte in 0..15"
              else M.MetaChannelPrefix (if n >= 1 then bAt (data, 0) mod 16 else 0)
          | 0x21 =>
              if strict andalso (n <> 1 orelse bAt (data, 0) > 127) then
                badMeta "MIDI Port meta event must be 1 byte in 0..127"
              else M.MetaPort (if n >= 1 then bAt (data, 0) mod 128 else 0)
          | 0x2F =>
              if strict andalso n <> 0 then badMeta "End of Track meta event must have length 0"
              else M.MetaEndOfTrack
          | 0x51 =>
              if strict andalso n <> 3 then badMeta "Set Tempo meta event must be 3 bytes"
              else if n >= 3 then
                let val us = Binary.getU24BE (data, 0)
                in
                  if strict andalso us = 0 then badMeta "Set Tempo microseconds cannot be 0"
                  else M.MetaTempo (Int.max (1, us))
                end
              else M.MetaTempo 500000
          | 0x54 =>
              if strict andalso n <> 5 then badMeta "SMPTE Offset meta event must be 5 bytes"
              else if n >= 5 then
                let
                  val hrB = bAt (data, 0)
                  val rate = case (hrB div 32) mod 4 of 0 => M.Fps24 | 1 => M.Fps25 | 2 => M.Fps29_97Drop | _ => M.Fps30
                in
                  M.MetaSmpteOffset {
                    rate = rate, hours = hrB mod 32, minutes = bAt (data, 1),
                    seconds = bAt (data, 2), frames = bAt (data, 3), subframes = bAt (data, 4)
                  }
                end
              else M.MetaUnknown {tag = tag, data = data}
          | 0x58 =>
              if strict andalso (n <> 4 orelse bAt (data, 0) = 0) then
                badMeta "Time Signature meta event must be 4 bytes with numerator >= 1"
              else if n >= 4 then
                M.MetaTimeSignature {
                  numerator = bAt (data, 0), denomExp = bAt (data, 1),
                  clocksPerClick = bAt (data, 2), thirtySecondsPerQuarter = bAt (data, 3)
                }
              else M.MetaUnknown {tag = tag, data = data}
          | 0x59 =>
              if strict andalso (n <> 2 orelse Binary.getI8 (data, 0) < ~7 orelse Binary.getI8 (data, 0) > 7 orelse bAt (data, 1) > 1) then
                badMeta "Key Signature meta event invalid"
              else if n >= 2 then
                let val sf = Binary.getI8 (data, 0)
                in M.MetaKeySignature {sharpsFlats = sf, isMinor = bAt (data, 1) <> 0} end
              else M.MetaUnknown {tag = tag, data = data}
          | 0x7F => M.MetaSequencerSpecific data
          | _ => M.MetaUnknown {tag = tag, data = data}
    end

  fun streamTrackCore (opts : parse_options, trkIdx : int option, payload : Word8Vector.vector, emit : track_event -> unit) : bool =
    let
      val () = validateLimits (#limits opts)
      val n = Word8Vector.length payload
      val strict = (#mode opts = Strict)
      val lim = #limits opts
      val maxEv = #maxEventsPerTrack lim
      val maxSysEx = #maxSysExBytes lim
      val maxMeta = #maxMetaBytes lim

      fun failT (k, code, off, msg) = MidiError.failAt (k, code, SOME off, trkIdx, msg)

      fun readVlq off =
        case Binary.getVlqBE {maxBytes = 4, allowNonMinimal = not strict} (payload, off) of
          NONE => failT (MidiError.InvalidVlq, "MIDI-SMF-VLQ", off, "invalid or oversized SMF VLQ")
        | SOME (v, nxt) => (IntInf.toInt v, nxt)

      fun checkDataByte (off, b) =
        if b < 128 then b
        else if strict then failT (MidiError.InvalidDataByte, "MIDI-SMF-DATA", off, "MIDI data byte >= 0x80")
        else b mod 128

      fun lp (off : int, curTick : IntInf.int, runSt : int option, evCount : int) : bool =
        if off >= n then
          if strict then
            failT (MidiError.TruncatedInput, "MIDI-SMF-EOT", off, "missing End of Track meta event (FF 2F 00)")
          else false
        else
          let
            val () =
              if evCount >= maxEv then
                failT (MidiError.LimitExceeded, "MIDI-SMF-MAXEV", off, "track event count exceeds maxEventsPerTrack")
              else ()
            val (delta, off1) = readVlq off
            val tick' = IntInf.+ (curTick, IntInf.fromInt delta)
          in
            if off1 >= n then
              if strict then failT (MidiError.TruncatedInput, "MIDI-SMF-EOF", off1, "truncated event after delta-time")
              else false
            else
              let val b0 = bAt (payload, off1)
              in
                if b0 = 0xFF then
                  (* Meta event: clears Running Status per SMF 1.0 *)
                  if off1 + 2 > n then
                    if strict then failT (MidiError.TruncatedInput, "MIDI-SMF-META", off1, "truncated meta event") else false
                  else
                    let
                      val tag = bAt (payload, off1 + 1)
                      val (mlen, off2) = readVlq (off1 + 2)
                      val () =
                        if mlen > maxMeta then failT (MidiError.LimitExceeded, "MIDI-SMF-METALEN", off2, "meta event exceeds maxMetaBytes") else ()
                      val avail = Int.min (mlen, Int.max (0, n - off2))
                      val () =
                        if strict andalso mlen > n - off2 then
                          failT (MidiError.TruncatedInput, "MIDI-SMF-METALEN", off2, "truncated meta event payload")
                        else ()
                      val mdata = subVec (payload, off2, avail)
                      val meta = decodeMeta (strict, #textEncoding opts, trkIdx, off1, tag, mdata)
                      val isEot = (tag = 0x2F)
                      val () = emit {delta = delta, tick = tick', event = M.SmfMeta meta}
                    in
                      if isEot then true
                      else lp (off2 + avail, tick', NONE, evCount + 1)
                    end
                else if b0 = 0xF0 orelse b0 = 0xF7 then
                  (* SysEx or Escape: clears Running Status per SMF 1.0 *)
                  let
                    val (slen, off2) = readVlq (off1 + 1)
                    val () =
                      if slen > maxSysEx then failT (MidiError.LimitExceeded, "MIDI-SMF-SYSEX", off2, "SysEx exceeds maxSysExBytes") else ()
                    val avail = Int.min (slen, Int.max (0, n - off2))
                    val () =
                      if strict andalso slen > n - off2 then
                        failT (MidiError.TruncatedInput, "MIDI-SMF-SYSEX", off2, "truncated SysEx payload")
                      else ()
                    val raw = subVec (payload, off2, avail)
                    val ev =
                      if b0 = 0xF0 then
                        (* Strip trailing 0xF7 if present in F0-framed SMF SysEx *)
                        let val rn = Word8Vector.length raw
                            val stripped = if rn > 0 andalso bAt (raw, rn - 1) = 0xF7 then subVec (raw, 0, rn - 1) else raw
                        in M.SmfSysEx stripped end
                      else M.SmfEscape raw
                    val () = emit {delta = delta, tick = tick', event = ev}
                  in lp (off2 + avail, tick', NONE, evCount + 1) end
                else
                  (* Channel Voice (explicit status or Running Status) *)
                  let
                    val (st, dataOff) =
                      if b0 >= 0x80 andalso b0 <= 0xEF then (b0, off1 + 1)
                      else if b0 < 0x80 then
                        (case runSt of
                           SOME rs => (rs, off1)
                         | NONE => failT (MidiError.InvalidStatus, "MIDI-SMF-RUN", off1, "data byte with no active Running Status"))
                      else failT (MidiError.InvalidStatus, "MIDI-SMF-ST", off1, "invalid SMF status byte " ^ Int.toString b0)
                    val kind = st div 16
                    val ch = st mod 16
                    val need = if kind = 0xC orelse kind = 0xD then 1 else 2
                  in
                    if need > n - dataOff then
                      if strict then failT (MidiError.TruncatedInput, "MIDI-SMF-DATA", dataOff, "truncated channel voice event") else false
                    else
                      let
                        val d1 = checkDataByte (dataOff, bAt (payload, dataOff))
                        val d2 = if need = 2 then checkDataByte (dataOff + 1, bAt (payload, dataOff + 1)) else 0
                        val cmsg =
                          case kind of
                            0x8 => M.NoteOff {channel = ch, key = d1, velocity = d2}
                          | 0x9 => M.NoteOn {channel = ch, key = d1, velocity = d2}
                          | 0xA => M.PolyPressure {channel = ch, key = d1, pressure = d2}
                          | 0xB => M.ControlChange {channel = ch, controller = d1, value = d2}
                          | 0xC => M.ProgramChange {channel = ch, program = d1}
                          | 0xD => M.ChannelPressure {channel = ch, pressure = d1}
                          | _   => M.PitchBend {channel = ch, value = M.pack14 {lsb = d1, msb = d2}}
                        val () = emit {delta = delta, tick = tick', event = M.SmfChannel cmsg}
                      in lp (dataOff + need, tick', SOME st, evCount + 1) end
                  end
              end
          end
    in lp (0, IntInf.fromInt 0, NONE, 0) end

  fun streamTrackEvents opts payload emit = ignore (streamTrackCore (opts, NONE, payload, emit))

  fun parseBytes (opts : parse_options) (bytes : Word8Vector.vector) : smf =
    let
      val lim = #limits opts
      val () = validateLimits lim
      val n = Word8Vector.length bytes
      val strict = (#mode opts = Strict)
      val () =
        if n > #maxFileBytes lim then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-SMF-SIZE", "SMF exceeds maxFileBytes")
        else if n < 14 then
          MidiError.fail (MidiError.TruncatedInput, "MIDI-SMF-HDR", "SMF shorter than 14-byte MThd header")
        else ()
      val () =
        if Binary.fourcc (bytes, 0) <> "MThd" then
          MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-MTHD", SOME 0, NONE, "expected MThd header chunk")
        else ()
      val hdrLen =
        case Binary.u32ToInt (Binary.getU32BE (bytes, 4)) of
          SOME k => k
        | NONE => MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-HDRLEN", SOME 4, NONE, "MThd length overflow")
      val () =
        if hdrLen < 6 orelse hdrLen > n - 8 then
          MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-HDRLEN", SOME 4, NONE, "invalid MThd header length")
        else ()
      val fmtRaw = Binary.getU16BE (bytes, 8)
      val fmt =
        case fmtRaw of
          0 => Format0
        | 1 => Format1
        | 2 => Format2
        | _ => MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-FMT", SOME 8, NONE, "unsupported SMF format " ^ Int.toString fmtRaw)
      val ntrks = Binary.getU16BE (bytes, 10)
      val () =
        if ntrks > #maxTracks lim then
          MidiError.failAt (MidiError.LimitExceeded, "MIDI-SMF-NTRKS", SOME 10, NONE, "SMF track count exceeds maxTracks")
        else if strict andalso fmt = Format0 andalso ntrks <> 1 then
          MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-FMT0", SOME 10, NONE, "Format 0 SMF must have exactly 1 track")
        else ()
      val divRaw = Binary.getU16BE (bytes, 12)
      val divVal = decodeDivision divRaw

      val totalEvRef = ref 0
      val maxTotal = #maxTotalEvents lim
      val maxChunk = #maxChunkBytes lim
      val maxUnk = #maxUnknownChunks lim

      fun readChunks (off : int, trksRev : track list, extrasRev : raw_chunk list, trkCount : int, unkCount : int) : smf =
        if off + 8 > n then
          if strict andalso trkCount < ntrks then
            MidiError.failAt (MidiError.TruncatedInput, "MIDI-SMF-TRKS", SOME off, NONE, "fewer MTrk chunks than MThd ntrks")
          else {format = fmt, division = divVal, tracks = List.rev trksRev, extraChunks = List.rev extrasRev}
        else
          let
            val tag = Binary.fourcc (bytes, off)
            val clen =
              case Binary.u32ToInt (Binary.getU32BE (bytes, off + 4)) of
                SOME k => k
              | NONE => MidiError.failAt (MidiError.LimitExceeded, "MIDI-SMF-CLEN", SOME (off + 4), NONE, "chunk length overflow")
            val () =
              if clen > maxChunk then
                MidiError.failAt (MidiError.LimitExceeded, "MIDI-SMF-CLEN", SOME (off + 4), NONE, "chunk length exceeds maxChunkBytes")
              else ()
            val bodyOff = off + 8
            val avail = Int.min (clen, Int.max (0, n - bodyOff))
            val () =
              if strict andalso clen > n - bodyOff then
                MidiError.failAt (MidiError.TruncatedInput, "MIDI-SMF-CEOF", SOME bodyOff, NONE, "truncated chunk " ^ tag)
              else ()
            val body = subVec (bytes, bodyOff, avail)
          in
            if tag = "MTrk" then
              if trkCount >= #maxTracks lim then
                MidiError.failAt (MidiError.LimitExceeded, "MIDI-SMF-MAXTRK", SOME off, NONE, "MTrk count exceeds maxTracks")
              else if strict andalso fmt = Format0 andalso trkCount >= 1 then
                MidiError.failAt (MidiError.InvalidChunk, "MIDI-SMF-FMT0", SOME off, NONE, "Format 0 SMF cannot contain multiple MTrk chunks")
              else
                let
                  val evsRev = ref ([] : track_event list)
                  val sawEot = streamTrackCore (opts, SOME trkCount, body, fn ev =>
                    let val tc = !totalEvRef + 1
                    in
                      totalEvRef := tc;
                      if tc > maxTotal then MidiError.fail (MidiError.LimitExceeded, "MIDI-SMF-TOTEV", "total event limit exceeded")
                      else evsRev := ev :: !evsRev
                    end)
                  val trk : track = {events = List.rev (!evsRev), rawBytes = if sawEot then SOME body else NONE}
                in readChunks (bodyOff + avail, trk :: trksRev, extrasRev, trkCount + 1, unkCount) end
            else
              if unkCount >= maxUnk then
                MidiError.failAt (MidiError.LimitExceeded, "MIDI-SMF-UNK", SOME off, NONE, "unknown chunk count exceeds maxUnknownChunks")
              else
                readChunks (bodyOff + avail, trksRev, {fourcc = tag, data = body} :: extrasRev, trkCount, unkCount + 1)
          end
    in readChunks (8 + hdrLen, [], [], 0, 0) end

  fun parseFile (opts : parse_options) (path : string) : smf =
    let
      val cap = IntInf.fromInt (Int.max (0, #maxFileBytes (#limits opts)))
      val v =
        FileIo.readBytesBounded (cap, path)
        handle FileIo.FileTooLarge _ =>
          MidiError.fail (MidiError.LimitExceeded, "MIDI-SMF-SIZE", "MIDI file exceeds maxFileBytes limit: " ^ path)
    in parseBytes opts v end

  (* ---- SMF Encoder ---- *)

  fun encodeMetaPayload (meta : M.meta_event) : int * Word8Vector.vector =
    let
      val b = ByteBuf.new 16
      fun p x = ByteBuf.pushIntByte (b, x)
    in
      case meta of
        M.MetaSequenceNumber NONE => (0x00, Word8Vector.fromList [])
      | M.MetaSequenceNumber (SOME sn) => (0x00, (ByteBuf.pushU16BE (b, sn); ByteBuf.toVector b))
      | M.MetaText {kind, raw, ...} => (M.textKindTag kind, raw)
      | M.MetaChannelPrefix ch => (0x20, (p ch; ByteBuf.toVector b))
      | M.MetaPort pt => (0x21, (p pt; ByteBuf.toVector b))
      | M.MetaEndOfTrack => (0x2F, Word8Vector.fromList [])
      | M.MetaTempo us => (0x51, (ByteBuf.pushU24BE (b, Int.max (1, Int.min (16777215, us))); ByteBuf.toVector b))
      | M.MetaSmpteOffset t =>
          let val rBits = case #rate t of M.Fps24 => 0 | M.Fps25 => 1 | M.Fps29_97Drop => 2 | M.Fps30 => 3
          in (0x54, (p (rBits * 32 + (#hours t mod 32)); p (#minutes t); p (#seconds t); p (#frames t); p (#subframes t); ByteBuf.toVector b)) end
      | M.MetaTimeSignature {numerator, denomExp, clocksPerClick, thirtySecondsPerQuarter} =>
          (0x58, (p numerator; p denomExp; p clocksPerClick; p thirtySecondsPerQuarter; ByteBuf.toVector b))
      | M.MetaKeySignature {sharpsFlats, isMinor} =>
          let val sfByte = if sharpsFlats < 0 then 256 + sharpsFlats else sharpsFlats
          in (0x59, (p sfByte; p (if isMinor then 1 else 0); ByteBuf.toVector b)) end
      | M.MetaSequencerSpecific data => (0x7F, data)
      | M.MetaUnknown {tag, data} => (tag, data)
    end

  fun encodeTrackBody (opts : write_options, trk : track) : Word8Vector.vector =
    case (#rawBytes trk, #runningStatus opts, #ensureEndOfTrack opts) of
      (SOME raw, true, true) => raw (* Lossless byte-for-byte preservation for untouched tracks! *)
    | _ =>
        let
          val buf = ByteBuf.new (Int.max (32, length (#events trk) * 4))
          val runRef = ref (NONE : Word8.word option)
          val sawEot = ref false

          fun pushData7 x = ByteBuf.pushIntByte (buf, Int.max (0, Int.min (127, x)))

          fun emitEv ({delta, event, ...} : track_event) =
            let
              val d = Int.max (0, delta)
              val () =
                if d > 0x0FFFFFFF then
                  MidiError.fail (MidiError.InvalidVlq, "MIDI-SMF-VLQ", "SMF delta-time exceeds 28-bit VLQ max 0x0FFFFFFF")
                else ()
            in
             ByteBuf.pushVlqBE (buf, IntInf.fromInt d);
             case event of
               M.SmfChannel cm =>
                 let val st = M.statusByte cm
                 in
                   if #runningStatus opts andalso !runRef = SOME st then ()
                   else (ByteBuf.pushByte (buf, st); runRef := SOME st);
                   case cm of
                     M.NoteOff {key, velocity, ...} => (pushData7 key; pushData7 velocity)
                   | M.NoteOn {key, velocity, ...} => (pushData7 key; pushData7 velocity)
                   | M.PolyPressure {key, pressure, ...} => (pushData7 key; pushData7 pressure)
                   | M.ControlChange {controller, value, ...} => (pushData7 controller; pushData7 value)
                   | M.ProgramChange {program, ...} => pushData7 program
                   | M.ChannelPressure {pressure, ...} => pushData7 pressure
                   | M.PitchBend {value, ...} =>
                       let val {msb, lsb} = M.unpack14 value
                       in pushData7 lsb; pushData7 msb end
                 end
             | M.SmfSysEx payload =>
                 (runRef := NONE;
                  ByteBuf.pushByte (buf, 0wxF0);
                  ByteBuf.pushVlqBE (buf, IntInf.fromInt (Word8Vector.length payload + 1));
                  ByteBuf.pushBytes (buf, payload);
                  ByteBuf.pushByte (buf, 0wxF7))
             | M.SmfEscape raw =>
                 (runRef := NONE;
                  ByteBuf.pushByte (buf, 0wxF7);
                  ByteBuf.pushVlqBE (buf, IntInf.fromInt (Word8Vector.length raw));
                  ByteBuf.pushBytes (buf, raw))
             | M.SmfMeta meta =>
                 let val (tag, data) = encodeMetaPayload meta
                 in
                   if tag = 0x2F then sawEot := true else ();
                   runRef := NONE;
                   ByteBuf.pushByte (buf, 0wxFF);
                   ByteBuf.pushIntByte (buf, tag);
                   ByteBuf.pushVlqBE (buf, IntInf.fromInt (Word8Vector.length data));
                   ByteBuf.pushBytes (buf, data)
                 end
            end
          val () = List.app emitEv (#events trk)
          val () =
            if #ensureEndOfTrack opts andalso not (!sawEot) then
              (ByteBuf.pushByte (buf, 0wx00); ByteBuf.pushByte (buf, 0wxFF); ByteBuf.pushByte (buf, 0wx2F); ByteBuf.pushByte (buf, 0wx00))
            else ()
        in ByteBuf.toVector buf end

  fun encodeBytes (opts : write_options) (doc : smf) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 256
      val fmtInt = case #format doc of Format0 => 0 | Format1 => 1 | Format2 => 2
      val nTrks = length (#tracks doc)
      val () =
        if nTrks > 65535 then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-SMF-NTRKS", "SMF track count exceeds 16-bit max 65535")
        else ()
      val () = (
        ByteBuf.pushString (buf, "MThd");
        ByteBuf.pushU32BE (buf, 0w6);
        ByteBuf.pushU16BE (buf, fmtInt);
        ByteBuf.pushU16BE (buf, nTrks);
        ByteBuf.pushU16BE (buf, encodeDivision (#division doc))
      )
      val () = List.app (fn trk =>
        let val body = encodeTrackBody (opts, trk)
        in
          ByteBuf.pushString (buf, "MTrk");
          ByteBuf.pushU32BE (buf, Word32.fromInt (Word8Vector.length body));
          ByteBuf.pushBytes (buf, body)
        end) (#tracks doc)
      val () = List.app (fn {fourcc, data} =>
        (if String.size fourcc <> 4 then
           MidiError.fail (MidiError.InvalidChunk, "MIDI-SMF-FOURCC", "SMF extra chunk FourCC must be 4 bytes")
         else ();
         ByteBuf.pushString (buf, fourcc);
         ByteBuf.pushU32BE (buf, Word32.fromInt (Word8Vector.length data));
         ByteBuf.pushBytes (buf, data))) (#extraChunks doc)
    in ByteBuf.toVector buf end

  fun writeFile opts path doc =
    FileIo.writeBytes (path, encodeBytes opts doc)

  fun makeTrack evs : track = {events = evs, rawBytes = NONE}

  fun recomputeDeltas (evs : track_event list) : track_event list =
    let
      fun addIdx (_, [], acc) = List.rev acc
        | addIdx (i, e :: es, acc) = addIdx (i + 1, es, (i, e) :: acc)
      val indexed = addIdx (0, evs, [])
      val sorted = ListSort.sort (fn ((i1, e1), (i2, e2)) =>
        case IntInf.compare (#tick e1, #tick e2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) indexed
      val zero = IntInf.fromInt 0
      fun lp (_, [], acc) = List.rev acc
        | lp (prevTick, (_, {tick, event, ...}) :: rest, acc) =
            let
              val tClamped = if IntInf.< (tick, prevTick) then prevTick else tick
              val dInf = IntInf.- (tClamped, prevTick)
              val d = IntInf.toInt (IntInf.min (maxIntInf, IntInf.max (zero, dInf)))
            in lp (tClamped, rest, {delta = d, tick = tClamped, event = event} :: acc) end
    in lp (zero, sorted, []) end

  fun recomputeTicks (evs : track_event list) : track_event list =
    let
      fun lp (_, [], acc) = List.rev acc
        | lp (cur, {delta, event, ...} :: rest, acc) =
            let val nxt = IntInf.+ (cur, IntInf.fromInt (Int.max (0, delta)))
            in lp (nxt, rest, {delta = delta, tick = nxt, event = event} :: acc) end
    in lp (IntInf.fromInt 0, evs, []) end
end
