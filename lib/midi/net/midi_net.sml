(* IETF RFC 6295 RTP-MIDI (with section 4 Recovery Journal), AppleMIDI Session
   Protocol, and MIDI 2.0 Network MIDI 2.0 UDP UMP framing over lib/net
   (docs/plans/lib/midi.md, M9).

   Implements: MIDI_NET *)
structure MidiNet :> MIDI_NET =
struct
  structure M = MidiMsg

  type channel_journal = {
    channel : int,
    program : {program : int, bankMsb : int option, bankLsb : int option} option,
    pitchWheel : int option,
    channelPressure : int option,
    controllers : (int * int) list,
    activeNotes : (int * int) list,
    offNotes : int list
  }

  type recovery_journal = {
    checkpointSeq : int,
    channels : channel_journal list
  }

  type rtp_packet = {
    seq : int,
    timestamp : Word32.word,
    ssrc : Word32.word,
    commands : (int * M.wire_msg) list,
    journal : recovery_journal option
  }

  val maxRtpCmdLen = 4095
  val maxRtpDelta = 268435455 (* 2^28 - 1: 4-byte VLQ maximum per RFC 6295 *)
  val maxAppleCtrlBytes = 4096
  val maxAppleNameBytes = 4000
  val maxUdpDatagramBytes = 65535
  val maxSenderHistory = 256
  val maxU32Inf = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)

  fun bAt (v, i) = Word8.toInt (Word8Vector.sub (v, i))

  fun seqDiff16 (a : int, b : int) : int = (a - b) mod 65536

  fun seqLeq16 (a : int, b : int) : bool = seqDiff16 (b, a) < 32768

  fun checkU32Range (code : string, field : string, n : int) : unit =
    if n < 0 orelse IntInf.> (IntInf.fromInt n, maxU32Inf) then
      MidiError.fail (MidiError.InvalidChunk, code, field ^ " out of unsigned 32-bit range")
    else ()

  fun encodeChannelJournal (buf : ByteBuf.t, cj : channel_journal) : unit =
    let
      val hasP = Option.isSome (#program cj)
      val hasC = not (null (#controllers cj))
      val hasW = Option.isSome (#pitchWheel cj)
      val hasN = not (null (#activeNotes cj)) orelse not (null (#offNotes cj))
      val hasA = Option.isSome (#channelPressure cj)
      val flags =
        (if hasP then 0x80 else 0)
        + (if hasC then 0x40 else 0)
        + (if hasW then 0x10 else 0)
        + (if hasN then 0x08 else 0)
        + (if hasA then 0x01 else 0)
      val hdrOff = ByteBuf.length buf
      val ch = #channel cj mod 16
      val () = (ByteBuf.pushIntByte (buf, ch); ByteBuf.pushIntByte (buf, 0); ByteBuf.pushIntByte (buf, flags))
      (* Chapter P: Program Change (3 bytes: program, bankMsb/valid, bankLsb/valid) *)
      val () =
        case #program cj of
          NONE => ()
        | SOME {program, bankMsb, bankLsb} =>
            (ByteBuf.pushIntByte (buf, program mod 128);
             ByteBuf.pushIntByte (buf, case bankMsb of SOME x => 0x80 + (x mod 128) | NONE => 0);
             ByteBuf.pushIntByte (buf, case bankLsb of SOME x => 0x80 + (x mod 128) | NONE => 0))
      (* Chapter C: Control Change logs (1-byte len-1 + (cc, val) pairs) *)
      val () =
        if not hasC then ()
        else
          let val cs = List.take (#controllers cj, Int.min (128, length (#controllers cj)))
          in
            ByteBuf.pushIntByte (buf, length cs - 1);
            List.app (fn (cc, vl) => (ByteBuf.pushIntByte (buf, cc mod 128); ByteBuf.pushIntByte (buf, vl mod 128))) cs
          end
      (* Chapter W: Pitch Wheel (2 bytes: lsb, msb) *)
      val () =
        case #pitchWheel cj of
          NONE => ()
        | SOME pb => let val {msb, lsb} = M.unpack14 pb in ByteBuf.pushIntByte (buf, lsb); ByteBuf.pushIntByte (buf, msb) end
      (* Chapter N: Note On & Note Off logs (1-byte len + 1-byte off-count + on-pairs + off-keys) *)
      val () =
        if not hasN then ()
        else
          let
            val ons = List.take (#activeNotes cj, Int.min (128, length (#activeNotes cj)))
            val offs = List.take (#offNotes cj, Int.min (128, length (#offNotes cj)))
          in
            ByteBuf.pushIntByte (buf, length ons);
            ByteBuf.pushIntByte (buf, length offs);
            List.app (fn (k, v) => (ByteBuf.pushIntByte (buf, k mod 128); ByteBuf.pushIntByte (buf, v mod 128))) ons;
            List.app (fn k => ByteBuf.pushIntByte (buf, k mod 128)) offs
          end
      (* Chapter A: Channel Aftertouch (1 byte) *)
      val () =
        case #channelPressure cj of
          NONE => ()
        | SOME p => ByteBuf.pushIntByte (buf, p mod 128)
      val bodyLen = ByteBuf.length buf - (hdrOff + 3)
      val () =
        if bodyLen > 1023 then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-RTP-JLEN", "channel journal body exceeds 1023-byte limit")
        else ()
      val () = ByteBuf.update (buf, hdrOff, Word8.fromInt (ch + ((bodyLen div 256) mod 4) * 16))
      val () = ByteBuf.update (buf, hdrOff + 1, Word8.fromInt (bodyLen mod 256))
    in () end

  fun decodeChannelJournals (v : Word8Vector.vector, start : int, limit : int, totChans : int) : channel_journal list =
    let
      fun lp (k, off, acc) =
        if k >= totChans then List.rev acc
        else if off + 3 > limit then
          MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-JCH-HDR", SOME off, NONE, "truncated RTP-MIDI channel journal header")
        else
          let
            val b0 = bAt (v, off)
            val b1 = bAt (v, off + 1)
            val flags = bAt (v, off + 2)
            val ch = b0 mod 16
            val bodyLen = ((b0 div 16) mod 4) * 256 + b1
            val nextOff = off + 3 + bodyLen
            val () =
              if nextOff > limit then
                MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-JCH-BODY", SOME off, NONE, "truncated RTP-MIDI channel journal body")
              else ()
            val cur = ref (off + 3)
            fun need (cnt : int, code : string, what : string) : unit =
              if !cur + cnt > nextOff then
                MidiError.failAt (MidiError.TruncatedInput, code, SOME (!cur), NONE, what)
              else ()
            fun rd () =
              let val x = bAt (v, !cur)
              in cur := !cur + 1; x end
            val progOpt =
              if (flags div 128) mod 2 = 1 then
                let
                  val () = need (3, "MIDI-RTP-JP", "truncated Chapter P program journal")
                  val p = rd ()
                  val bm = rd ()
                  val bl = rd ()
                in
                  SOME {program = p mod 128,
                        bankMsb = if bm >= 128 then SOME (bm mod 128) else NONE,
                        bankLsb = if bl >= 128 then SOME (bl mod 128) else NONE}
                end
              else NONE
            val ccs =
              if (flags div 64) mod 2 = 1 then
                let
                  val () = need (1, "MIDI-RTP-JC", "truncated Chapter C controller journal header")
                  val cnt = rd () + 1
                  val () =
                    if cnt > 128 then
                      MidiError.failAt (MidiError.LimitExceeded, "MIDI-RTP-JC-MAX", SOME (!cur), NONE, "Chapter C controller count exceeds 128")
                    else ()
                  val () = need (2 * cnt, "MIDI-RTP-JC-DATA", "truncated Chapter C controller entries")
                in
                  List.tabulate (cnt, fn _ => let val c = rd () val vl = rd () in (c mod 128, vl mod 128) end)
                end
              else []
            val pwOpt =
              if (flags div 16) mod 2 = 1 then
                let
                  val () = need (2, "MIDI-RTP-JW", "truncated Chapter W pitch wheel journal")
                  val lsb = rd ()
                  val msb = rd ()
                in SOME (M.pack14 {msb = msb mod 128, lsb = lsb mod 128}) end
              else NONE
            val (ons, offs) =
              if (flags div 8) mod 2 = 1 then
                let
                  val () = need (2, "MIDI-RTP-JN", "truncated Chapter N note journal header")
                  val onN = rd ()
                  val offN = rd ()
                  val () =
                    if onN > 128 orelse offN > 128 then
                      MidiError.failAt (MidiError.LimitExceeded, "MIDI-RTP-JN-MAX", SOME (!cur), NONE, "Chapter N note count exceeds 128")
                    else ()
                  val () = need (2 * onN + offN, "MIDI-RTP-JN-DATA", "truncated Chapter N note entries")
                  val onL = List.tabulate (onN, fn _ => let val key = rd () val vl = rd () in (key mod 128, vl mod 128) end)
                  val offL = List.tabulate (offN, fn _ => rd () mod 128)
                in (onL, offL) end
              else ([], [])
            val cpOpt =
              if flags mod 2 = 1 then
                let
                  val () = need (1, "MIDI-RTP-JA", "truncated Chapter A channel pressure journal")
                in SOME (rd () mod 128) end
              else NONE
            val cj : channel_journal = {
              channel = ch, program = progOpt, pitchWheel = pwOpt, channelPressure = cpOpt,
              controllers = ccs, activeNotes = ons, offNotes = offs
            }
          in lp (k + 1, nextOff, cj :: acc) end
    in lp (0, start, []) end

  fun encodeRtpPacket ({seq, timestamp, ssrc, commands, journal} : rtp_packet) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 128
      (* 12-byte RTP header: V=2, PT=97 (0x61 dynamic MIDI) *)
      val () = (
        ByteBuf.pushByte (buf, 0wx80);
        ByteBuf.pushByte (buf, 0wx61);
        ByteBuf.pushU16BE (buf, seq mod 65536);
        ByteBuf.pushU32BE (buf, timestamp);
        ByteBuf.pushU32BE (buf, ssrc)
      )
      (* Build MIDI command section *)
      val cmdBuf = ByteBuf.new 64
      val hasFirstDelta = case commands of (d, _) :: _ => d > 0 | [] => false
      fun emitCmds (isFirst, []) = ()
        | emitCmds (isFirst, (d, msg) :: rest) =
            let
              val () =
                if d < 0 orelse d > maxRtpDelta then
                  MidiError.fail (MidiError.InvalidVlq, "MIDI-RTP-DELTA", "RTP-MIDI delta time must be in 0..268435455")
                else ()
            in
              if not isFirst orelse hasFirstDelta then ByteBuf.pushVlqBE (cmdBuf, IntInf.fromInt d) else ();
              ByteBuf.pushBytes (cmdBuf, MidiWire.encodeMsg msg);
              emitCmds (false, rest)
            end
      val () = emitCmds (true, commands)
      val cmdBytes = ByteBuf.toVector cmdBuf
      val cmdLen = Word8Vector.length cmdBytes
      val () =
        if cmdLen > maxRtpCmdLen then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-RTP-CMDLEN", "RTP-MIDI command section exceeds 4095 bytes")
        else ()
      val big = cmdLen > 15
      val hasJ = Option.isSome journal
      val flagByte =
        (if big then 0x80 else 0)
        + (if hasJ then 0x40 else 0)
        + (if hasFirstDelta then 0x20 else 0)
      val () =
        if big then
          (ByteBuf.pushIntByte (buf, flagByte + ((cmdLen div 256) mod 16));
           ByteBuf.pushIntByte (buf, cmdLen mod 256))
        else ByteBuf.pushIntByte (buf, flagByte + cmdLen)
      val () = ByteBuf.pushBytes (buf, cmdBytes)

      (* Optional RFC 6295 section 4 Recovery Journal *)
      val () =
        case journal of
          NONE => ()
        | SOME {checkpointSeq, channels} =>
            let
              val nCh = length channels
              val () =
                if nCh > 16 then
                  MidiError.fail (MidiError.LimitExceeded, "MIDI-RTP-JCH-MAX", "RTP-MIDI recovery journal exceeds 16 channels")
                else ()
              val jHdr = if nCh = 0 then 0x40 else (nCh - 1) mod 16 (* empty-journal bit or totchan = nCh - 1 *)
            in
              ByteBuf.pushIntByte (buf, jHdr);
              ByteBuf.pushU16BE (buf, checkpointSeq mod 65536);
              List.app (fn cj => encodeChannelJournal (buf, cj)) channels
            end
    in ByteBuf.toVector buf end

  fun decodeVlqBounded (v : Word8Vector.vector, start : int, limit : int) : int * int =
    let
      fun lp (off, count, acc) =
        if off >= limit then
          MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-VLQ-TRUNC", SOME off, NONE, "truncated RTP-MIDI delta-time VLQ")
        else
          let
            val b = bAt (v, off)
            val acc' = acc * 128 + (b mod 128)
          in
            if b < 128 then (acc', off + 1)
            else if count >= 4 then
              MidiError.failAt (MidiError.InvalidVlq, "MIDI-RTP-VLQ", SOME off, NONE, "RTP-MIDI delta-time VLQ exceeds 4 octets")
            else lp (off + 1, count + 1, acc')
          end
    in lp (start, 1, 0) end

  fun decodeRtpPacket (lim : MidiLimits.limits) (v : Word8Vector.vector) : rtp_packet =
    let
      val n = Word8Vector.length v
      val () =
        if n > #maxFileBytes lim orelse n > #maxChunkBytes lim then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-RTP-SIZE", "RTP-MIDI packet exceeds configured size limit")
        else if n < 13 then
          MidiError.fail (MidiError.TruncatedInput, "MIDI-RTP-HDR", "RTP-MIDI packet shorter than 13 bytes")
        else ()
      val rtpB0 = bAt (v, 0)
      val rtpVer = rtpB0 div 64
      val hasPad = (rtpB0 div 32) mod 2 = 1
      val hasExt = (rtpB0 div 16) mod 2 = 1
      val csrcCount = rtpB0 mod 16
      val () =
        if rtpVer <> 2 then
          MidiError.failAt (MidiError.InvalidChunk, "MIDI-RTP-VER", SOME 0, NONE, "unsupported RTP version (expected 2)")
        else ()
      val seq = Binary.getU16BE (v, 2)
      val ts = Binary.getU32BE (v, 4)
      val ssrc = Binary.getU32BE (v, 8)
      val effLen =
        if hasPad then
          let val padLen = bAt (v, n - 1)
          in
            if padLen < 1 orelse padLen > n - 12 then
              MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-PAD", SOME (n - 1), NONE, "invalid RTP padding length")
            else n - padLen
          end
        else n
      val hdrBase = 12 + 4 * csrcCount
      val () =
        if hdrBase > effLen then
          MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-CSRC", SOME hdrBase, NONE, "truncated RTP CSRC header")
        else ()
      val payloadStart =
        if hasExt then
          if hdrBase + 4 > effLen then
            MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-EXT", SOME hdrBase, NONE, "truncated RTP header extension")
          else
            let
              val extWords = Binary.getU16BE (v, hdrBase + 2)
              val extEnd = hdrBase + 4 + 4 * extWords
            in
              if extEnd > effLen then
                MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-EXT", SOME hdrBase, NONE, "truncated RTP header extension body")
              else extEnd
            end
        else hdrBase
      val () =
        if payloadStart >= effLen then
          MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-HDR", SOME payloadStart, NONE, "missing RTP-MIDI command section header")
        else ()
      val h0 = bAt (v, payloadStart)
      val big = (h0 div 128) mod 2 = 1
      val hasJ = (h0 div 64) mod 2 = 1
      val hasZ = (h0 div 32) mod 2 = 1
      val (cmdLen, cmdOff) =
        if big then
          if payloadStart + 2 > effLen then
            MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-LEN", SOME payloadStart, NONE, "truncated 12-bit RTP-MIDI command length")
          else ((h0 mod 16) * 256 + bAt (v, payloadStart + 1), payloadStart + 2)
        else (h0 mod 16, payloadStart + 1)
      val cmdEnd = cmdOff + cmdLen
      val () =
        if cmdEnd > effLen then
          MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-CMD-TRUNC", SOME cmdOff, NONE, "RTP-MIDI command section truncated")
        else ()

      val maxEvents = Int.min (#maxEventsPerTrack lim, #maxTotalEvents lim)

      (* Parse (delta, wire_msg) list strictly within [cmdOff, cmdEnd) *)
      fun parseCmds (off, isFirst, hasRunning, wp, count, acc) =
        if off >= cmdEnd then List.rev acc
        else if count >= maxEvents then
          MidiError.failAt (MidiError.LimitExceeded, "MIDI-RTP-CMD-MAX", SOME off, NONE, "RTP-MIDI command count exceeds limit")
        else
          let
            val (d, off1) =
              if isFirst andalso not hasZ then (0, off)
              else decodeVlqBounded (v, off, cmdEnd)
            val () =
              if off1 >= cmdEnd then
                MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-CMD-EMPTY", SOME off1, NONE, "RTP-MIDI delta time missing MIDI command")
              else ()
            val firstByte = bAt (v, off1)
            val () =
              if firstByte < 0x80 andalso not hasRunning then
                MidiError.failAt (MidiError.InvalidStatus, "MIDI-RTP-STATUS", SOME off1, NONE, "RTP-MIDI data byte without running status")
              else if firstByte = 0xF4 orelse firstByte = 0xF5 orelse firstByte = 0xF7 orelse firstByte = 0xF9 orelse firstByte = 0xFD then
                MidiError.failAt (MidiError.InvalidStatus, "MIDI-RTP-STATUS", SOME off1, NONE, "undefined or unexpected MIDI status byte in RTP-MIDI command")
              else ()
            val nextRunning =
              if firstByte >= 0x80 andalso firstByte <= 0xEF then true
              else if firstByte >= 0xF0 andalso firstByte <= 0xF7 then false
              else hasRunning
            fun feedUntilMsg (curOff, p) =
              if curOff >= cmdEnd then
                MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-CMD-TRUNC", SOME off1, NONE, "truncated MIDI command in RTP-MIDI command section")
              else
                let val (p', ms) = MidiWire.feed (p, Word8VectorSlice.slice (v, curOff, SOME 1))
                in if null ms then feedUntilMsg (curOff + 1, p') else (curOff + 1, p', ms) end
            val (off2, wp', msgs) = feedUntilMsg (off1, wp)
            val added = length msgs
            val () =
              if count + added > maxEvents then
                MidiError.failAt (MidiError.LimitExceeded, "MIDI-RTP-CMD-MAX", SOME off1, NONE, "RTP-MIDI command count exceeds limit")
              else ()
            val acc' = List.foldl (fn (m, a) => (d, m) :: a) acc msgs
          in parseCmds (off2, false, nextRunning, wp', count + added, acc') end

      val cmds = parseCmds (cmdOff, true, false, MidiWire.newParser lim, 0, [])

      val jOpt =
        if hasJ then
          if cmdEnd + 3 > effLen then
            MidiError.failAt (MidiError.TruncatedInput, "MIDI-RTP-JHDR", SOME cmdEnd, NONE, "truncated RTP-MIDI recovery journal header")
          else
            let
              val jh = bAt (v, cmdEnd)
              val ckSeq = Binary.getU16BE (v, cmdEnd + 1)
              val emptyJ = (jh div 64) mod 2 = 1
              val chs = if emptyJ then [] else decodeChannelJournals (v, cmdEnd + 3, effLen, (jh mod 16) + 1)
            in SOME {checkpointSeq = ckSeq, channels = chs} end
        else NONE
    in {seq = seq, timestamp = ts, ssrc = ssrc, commands = cmds, journal = jOpt} end

  (* ---- Stateful Sender & Receiver with RFC 6295 Journal Recovery ---- *)

  type rtp_sender = {
    ssrc : Word32.word,
    nextSeq : int,
    checkpointSeq : int,
    archivedSeq : int option,
    archivedChannels : channel_journal list,
    historyRev : (int * M.wire_msg list) list,
    historyLen : int,
    channels : channel_journal list
  }

  fun newSender {ssrc, initialSeq} : rtp_sender =
    let val seq0 = initialSeq mod 65536
    in {
      ssrc = ssrc,
      nextSeq = seq0,
      checkpointSeq = seq0,
      archivedSeq = NONE,
      archivedChannels = [],
      historyRev = [],
      historyLen = 0,
      channels = []
    } end

  fun emptyChJournal ch : channel_journal = {
    channel = ch, program = NONE, pitchWheel = NONE, channelPressure = NONE,
    controllers = [], activeNotes = [], offNotes = []
  }

  fun updateJournalWithMsg (chs : channel_journal list, msg : M.wire_msg) : channel_journal list =
    case msg of
      M.ChannelMsg cm =>
        let
          val ch = M.channelOf cm mod 16
          val cur = Option.getOpt (List.find (fn c => #channel c = ch) chs, emptyChJournal ch)
          val rest = List.filter (fn c => #channel c <> ch) chs
          val cur' =
            case cm of
              M.ProgramChange {program, ...} =>
                let
                  val bm =
                    case List.find (fn (c, _) => c = 0) (#controllers cur) of
                      SOME (_, v) => SOME v
                    | NONE => (case #program cur of SOME r => #bankMsb r | NONE => NONE)
                  val bl =
                    case List.find (fn (c, _) => c = 32) (#controllers cur) of
                      SOME (_, v) => SOME v
                    | NONE => (case #program cur of SOME r => #bankLsb r | NONE => NONE)
                in {channel = ch, program = SOME {program = program mod 128, bankMsb = bm, bankLsb = bl}, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur, activeNotes = #activeNotes cur, offNotes = #offNotes cur} end
            | M.ControlChange {controller, value, ...} =>
                let
                  val cc = controller mod 128
                  val vl = value mod 128
                  val ccs' = (cc, vl) :: List.filter (fn (c, _) => c <> cc) (#controllers cur)
                in {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = ccs', activeNotes = #activeNotes cur, offNotes = #offNotes cur} end
            | M.PitchBend {value, ...} =>
                {channel = ch, program = #program cur, pitchWheel = SOME (Int.max (0, Int.min (16383, value))), channelPressure = #channelPressure cur, controllers = #controllers cur, activeNotes = #activeNotes cur, offNotes = #offNotes cur}
            | M.ChannelPressure {pressure, ...} =>
                {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = SOME (pressure mod 128), controllers = #controllers cur, activeNotes = #activeNotes cur, offNotes = #offNotes cur}
            | M.NoteOn {key, velocity, ...} =>
                let val k = key mod 128 val v = velocity mod 128
                in
                  if v > 0 then
                    {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur,
                     activeNotes = (k, v) :: List.filter (fn (ak, _) => ak <> k) (#activeNotes cur),
                     offNotes = List.filter (fn ok => ok <> k) (#offNotes cur)}
                  else
                    {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur,
                     activeNotes = List.filter (fn (ak, _) => ak <> k) (#activeNotes cur),
                     offNotes = k :: List.filter (fn ok => ok <> k) (#offNotes cur)}
                end
            | M.NoteOff {key, ...} =>
                let val k = key mod 128
                in
                  {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur,
                   activeNotes = List.filter (fn (ak, _) => ak <> k) (#activeNotes cur),
                   offNotes = k :: List.filter (fn ok => ok <> k) (#offNotes cur)}
                end
            | M.PolyPressure _ => cur
        in cur' :: rest end
    | _ => chs

  fun applyMsgs (base : channel_journal list, msgs : M.wire_msg list) : channel_journal list =
    List.foldl (fn (m, acc) => updateJournalWithMsg (acc, m)) base msgs

  fun compactSenderHistory (archSeq, archChs, histRev, histLen) =
    if histLen < maxSenderHistory then (archSeq, archChs, histRev, histLen)
    else
      let
        val oldestFirst = List.rev histRev
        val dropN = histLen div 2
        fun splitAt (0, xs, acc) = (List.rev acc, xs)
          | splitAt (_, [], acc) = (List.rev acc, [])
          | splitAt (k, x :: xs, acc) = splitAt (k - 1, xs, x :: acc)
        val (toArchive, toKeep) = splitAt (dropN, oldestFirst, [])
        val (archSeq', archChs') =
          List.foldl (fn ((sq, ms), (_, chs)) => (SOME sq, applyMsgs (chs, ms))) (archSeq, archChs) toArchive
      in (archSeq', archChs', List.rev toKeep, length toKeep) end

  fun sendPacket ({ssrc, nextSeq, checkpointSeq, archivedSeq, archivedChannels, historyRev, historyLen, channels} : rtp_sender, {timestamp, commands}) =
    let
      val jOpt = if null channels then NONE else SOME {checkpointSeq = checkpointSeq, channels = channels}
      val pkt : rtp_packet = {seq = nextSeq, timestamp = timestamp, ssrc = ssrc, commands = commands, journal = jOpt}
      val bytes = encodeRtpPacket pkt
      val msgs = List.map #2 commands
      val chs' = applyMsgs (channels, msgs)
      val (archSeq', archChs', histRev', histLen') =
        compactSenderHistory (archivedSeq, archivedChannels, (nextSeq, msgs) :: historyRev, historyLen + 1)
    in
      ({ssrc = ssrc,
        nextSeq = (nextSeq + 1) mod 65536,
        checkpointSeq = checkpointSeq,
        archivedSeq = archSeq',
        archivedChannels = archChs',
        historyRev = histRev',
        historyLen = histLen',
        channels = chs'},
       bytes)
    end

  fun ackCheckpoint (s as {ssrc, nextSeq, checkpointSeq, archivedSeq, archivedChannels, historyRev, ...} : rtp_sender, ckSeqRaw : int) : rtp_sender =
    let
      val ckSeq = ckSeqRaw mod 65536
    in
      if ckSeq <> checkpointSeq andalso seqLeq16 (ckSeq, checkpointSeq) then s
      else
        let
          val (archSeq', archChs') =
            case archivedSeq of
              NONE => (NONE, [])
            | SOME aSeq => if seqLeq16 (aSeq, ckSeq) then (NONE, []) else (SOME aSeq, archivedChannels)
          val keptRev = List.filter (fn (pSeq, _) => not (seqLeq16 (pSeq, ckSeq))) historyRev
          val channels' = List.foldl (fn ((_, ms), acc) => applyMsgs (acc, ms)) archChs' (List.rev keptRev)
        in
          {ssrc = ssrc,
           nextSeq = nextSeq,
           checkpointSeq = ckSeq,
           archivedSeq = archSeq',
           archivedChannels = archChs',
           historyRev = keptRev,
           historyLen = length keptRev,
           channels = channels'}
        end
    end

  type rtp_receiver = {
    lastSeq : int option,
    seenState : channel_journal list
  }

  fun newReceiver () : rtp_receiver = {lastSeq = NONE, seenState = []}

  fun synthesizeRecovery (seen : channel_journal list, jChs : channel_journal list) : M.wire_msg list =
    let
      fun recoverOne (cj : channel_journal) : M.wire_msg list =
        let
          val ch = #channel cj mod 16
          val prev = Option.getOpt (List.find (fn c => #channel c = ch) seen, emptyChJournal ch)
          val ccMsgs =
            List.mapPartial (fn (cc, vl) =>
              case List.find (fn (c, _) => c = cc) (#controllers prev) of
                SOME (_, oldV) => if oldV = vl then NONE else SOME (M.ChannelMsg (M.ControlChange {channel = ch, controller = cc, value = vl}))
              | NONE => SOME (M.ChannelMsg (M.ControlChange {channel = ch, controller = cc, value = vl}))) (#controllers cj)
          fun hasCcIn (targetCc : int, targetVal : int) =
            List.exists (fn M.ChannelMsg (M.ControlChange {controller, value, ...}) => controller = targetCc andalso value = targetVal | _ => false) ccMsgs
          val pMsgs =
            case #program cj of
              NONE => []
            | SOME p1 =>
                let
                  val (prevProg, prevMsb, prevLsb) =
                    case #program prev of
                      SOME p2 => (SOME (#program p2), #bankMsb p2, #bankLsb p2)
                    | NONE => (NONE, NONE, NONE)
                  val msbChanged =
                    case #bankMsb p1 of
                      SOME bm => prevMsb <> SOME bm
                    | NONE => false
                  val lsbChanged =
                    case #bankLsb p1 of
                      SOME bl => prevLsb <> SOME bl
                    | NONE => false
                  val msbMsg =
                    case #bankMsb p1 of
                      SOME bm =>
                        if msbChanged andalso not (hasCcIn (0, bm)) then
                          [M.ChannelMsg (M.ControlChange {channel = ch, controller = 0, value = bm})]
                        else []
                    | NONE => []
                  val lsbMsg =
                    case #bankLsb p1 of
                      SOME bl =>
                        if lsbChanged andalso not (hasCcIn (32, bl)) then
                          [M.ChannelMsg (M.ControlChange {channel = ch, controller = 32, value = bl})]
                        else []
                    | NONE => []
                  val needProg = prevProg <> SOME (#program p1) orelse msbChanged orelse lsbChanged
                  val progMsg =
                    if needProg then [M.ChannelMsg (M.ProgramChange {channel = ch, program = #program p1})]
                    else []
                in msbMsg @ lsbMsg @ progMsg end
          val pwMsgs =
            case (#pitchWheel cj, #pitchWheel prev) of
              (SOME w1, SOME w2) => if w1 = w2 then [] else [M.ChannelMsg (M.PitchBend {channel = ch, value = w1})]
            | (SOME w1, NONE) => [M.ChannelMsg (M.PitchBend {channel = ch, value = w1})]
            | _ => []
          val cpMsgs =
            case (#channelPressure cj, #channelPressure prev) of
              (SOME a1, SOME a2) => if a1 = a2 then [] else [M.ChannelMsg (M.ChannelPressure {channel = ch, pressure = a1})]
            | (SOME a1, NONE) => [M.ChannelMsg (M.ChannelPressure {channel = ch, pressure = a1})]
            | _ => []
          val offMsgs =
            List.mapPartial (fn k =>
              if List.exists (fn (ak, _) => ak = k) (#activeNotes prev) then
                SOME (M.ChannelMsg (M.NoteOff {channel = ch, key = k, velocity = 0}))
              else NONE) (#offNotes cj)
          val onMsgs =
            List.mapPartial (fn (k, vl) =>
              if List.exists (fn (ak, _) => ak = k) (#activeNotes prev) then NONE
              else SOME (M.ChannelMsg (M.NoteOn {channel = ch, key = k, velocity = vl}))) (#activeNotes cj)
        in ccMsgs @ pMsgs @ pwMsgs @ cpMsgs @ offMsgs @ onMsgs end
    in List.concat (List.map recoverOne jChs) end

  fun receivePacket ({lastSeq, seenState} : rtp_receiver, lim : MidiLimits.limits, bytes : Word8Vector.vector) =
    let
      val pkt = decodeRtpPacket lim bytes
      val (isForward, lost, nextLastSeq) =
        case lastSeq of
          NONE => (true, 0, SOME (#seq pkt))
        | SOME prev =>
            let val diff = seqDiff16 (#seq pkt, prev)
            in
              if diff = 0 orelse diff >= 32768 then (false, 0, SOME prev)
              else (true, diff - 1, SOME (#seq pkt))
            end
      val recovered =
        if isForward andalso lost > 0 then
          case #journal pkt of
            SOME {channels, ...} => synthesizeRecovery (seenState, channels)
          | NONE => []
        else []
      val nextSeenState =
        if isForward then
          let
            val state1 = List.foldl (fn (m, acc) => updateJournalWithMsg (acc, m)) seenState recovered
          in List.foldl (fn ((_, m), acc) => updateJournalWithMsg (acc, m)) state1 (#commands pkt) end
        else seenState
    in
      ({lastSeq = nextLastSeq, seenState = nextSeenState},
       {recovered = recovered, commands = #commands pkt, lostCount = lost})
    end

  (* ---- AppleMIDI Control Frames ---- *)

  datatype apple_ctrl =
      AppleInvite of {version : int, token : Word32.word, ssrc : Word32.word, name : string}
    | AppleAccept of {version : int, token : Word32.word, ssrc : Word32.word, name : string}
    | AppleReject of {version : int, token : Word32.word, ssrc : Word32.word}
    | AppleExit of {version : int, token : Word32.word, ssrc : Word32.word}
    | AppleSync of {ssrc : Word32.word, count : int, ts1 : IntInf.int, ts2 : IntInf.int, ts3 : IntInf.int}
    | AppleFeedback of {ssrc : Word32.word, journalSeq : int}

  fun validateAppleName (name : string) : unit =
    if String.size name > maxAppleNameBytes then
      MidiError.fail (MidiError.LimitExceeded, "MIDI-APPLE-NAME", "AppleMIDI session name exceeds maximum length")
    else if CharVector.exists (fn c => c = #"\000") name then
      MidiError.fail (MidiError.SyntaxError, "MIDI-APPLE-NAME", "AppleMIDI session name must not contain NUL bytes")
    else ()

  fun encodeAppleCtrl (f : apple_ctrl) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 40
      val () = (ByteBuf.pushByte (buf, 0wxFF); ByteBuf.pushByte (buf, 0wxFF))
    in
      case f of
        AppleInvite {version, token, ssrc, name} =>
          (checkU32Range ("MIDI-APPLE-VER", "AppleMIDI version", version);
           validateAppleName name;
           ByteBuf.pushString (buf, "IN"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc);
           ByteBuf.pushString (buf, name); ByteBuf.pushByte (buf, 0wx00); ByteBuf.toVector buf)
      | AppleAccept {version, token, ssrc, name} =>
          (checkU32Range ("MIDI-APPLE-VER", "AppleMIDI version", version);
           validateAppleName name;
           ByteBuf.pushString (buf, "OK"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc);
           ByteBuf.pushString (buf, name); ByteBuf.pushByte (buf, 0wx00); ByteBuf.toVector buf)
      | AppleReject {version, token, ssrc} =>
          (checkU32Range ("MIDI-APPLE-VER", "AppleMIDI version", version);
           ByteBuf.pushString (buf, "NO"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc); ByteBuf.toVector buf)
      | AppleExit {version, token, ssrc} =>
          (checkU32Range ("MIDI-APPLE-VER", "AppleMIDI version", version);
           ByteBuf.pushString (buf, "BY"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc); ByteBuf.toVector buf)
      | AppleSync {ssrc, count, ts1, ts2, ts3} =>
          (if count < 0 orelse count > 255 then
             MidiError.fail (MidiError.InvalidChunk, "MIDI-APPLE-CK", "AppleMIDI sync count must be in 0..255")
           else ();
           ByteBuf.pushString (buf, "CK"); ByteBuf.pushU32BE (buf, ssrc);
           ByteBuf.pushIntByte (buf, count); ByteBuf.pushZeros (buf, 3);
           ByteBuf.pushU64BE (buf, ts1); ByteBuf.pushU64BE (buf, ts2); ByteBuf.pushU64BE (buf, ts3); ByteBuf.toVector buf)
      | AppleFeedback {ssrc, journalSeq} =>
          (ByteBuf.pushString (buf, "RS"); ByteBuf.pushU32BE (buf, ssrc);
           ByteBuf.pushU16BE (buf, journalSeq mod 65536); ByteBuf.pushZeros (buf, 2); ByteBuf.toVector buf)
    end

  fun decodeAppleCtrl (v : Word8Vector.vector) : apple_ctrl =
    let
      val n = Word8Vector.length v
      val () =
        if n > maxAppleCtrlBytes then
          MidiError.fail (MidiError.LimitExceeded, "MIDI-APPLE-SIZE", "AppleMIDI control frame exceeds 4096 bytes")
        else if n < 4 then
          MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-HDR", "AppleMIDI control frame shorter than 4 bytes")
        else if bAt (v, 0) <> 0xFF orelse bAt (v, 1) <> 0xFF then
          MidiError.fail (MidiError.InvalidChunk, "MIDI-APPLE-HDR", "invalid AppleMIDI signature")
        else ()
      val cmd = String.implode [Char.chr (bAt (v, 2)), Char.chr (bAt (v, 3))]
      fun readVersion () =
        case Binary.u32ToInt (Binary.getU32BE (v, 4)) of
          SOME ver => ver
        | NONE => MidiError.failAt (MidiError.InvalidChunk, "MIDI-APPLE-VER", SOME 4, NONE, "AppleMIDI version out of range")
      fun readNullStr off =
        if off >= n then ""
        else
          let
            fun findZ i =
              if i >= n then
                MidiError.failAt (MidiError.TruncatedInput, "MIDI-APPLE-NAME", SOME off, NONE, "unterminated AppleMIDI session name")
              else if bAt (v, i) = 0 then i
              else findZ (i + 1)
            val e = findZ off
          in Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME (e - off)))) end
    in
      case cmd of
        "IN" =>
          if n >= 16 then
            AppleInvite {version = readVersion (),
                         token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12), name = readNullStr 16}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-IN", "truncated IN frame")
      | "OK" =>
          if n >= 16 then
            AppleAccept {version = readVersion (),
                         token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12), name = readNullStr 16}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-OK", "truncated OK frame")
      | "NO" =>
          if n >= 16 then
            AppleReject {version = readVersion (),
                         token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12)}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-NO", "truncated NO frame")
      | "BY" =>
          if n >= 16 then
            AppleExit {version = readVersion (),
                       token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12)}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-BY", "truncated BY frame")
      | "CK" =>
          if n >= 36 then
            AppleSync {ssrc = Binary.getU32BE (v, 4), count = bAt (v, 8),
                       ts1 = Binary.getU64BE (v, 12), ts2 = Binary.getU64BE (v, 20), ts3 = Binary.getU64BE (v, 28)}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-CK", "truncated CK frame")
      | "RS" =>
          if n >= 12 then
            AppleFeedback {ssrc = Binary.getU32BE (v, 4), journalSeq = Binary.getU16BE (v, 8)}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-RS", "truncated RS frame")
      | _ => MidiError.fail (MidiError.InvalidChunk, "MIDI-APPLE-CMD", "unknown AppleMIDI command " ^ cmd)
    end

  (* ---- MIDI 2.0 Network MIDI 2.0 UDP UMP Framing (MMA M2-124-UM) ---- *)

  fun encodeNetUmp {seq, packets} : Word8Vector.vector =
    let
      val umpBytes = Midi2.encodeUmpBytes packets
      val wordLen = Word8Vector.length umpBytes div 4
      val () =
        if wordLen > 255 then
          MidiError.fail (MidiError.LimitExceeded, "MIDI2-NET-LEN", "Network MIDI 2.0 UMP payload exceeds 255 32-bit words")
        else ()
      val buf = ByteBuf.new (8 + Word8Vector.length umpBytes)
      val () = (
        ByteBuf.pushString (buf, "MIDI");
        ByteBuf.pushByte (buf, 0wxFF); (* UMP Data command *)
        ByteBuf.pushIntByte (buf, wordLen);
        ByteBuf.pushU16BE (buf, seq mod 65536);
        ByteBuf.pushBytes (buf, umpBytes)
      )
    in ByteBuf.toVector buf end

  fun decodeNetUmp (lim : MidiLimits.limits) (v : Word8Vector.vector) : {seq : int, packets : Midi2.ump list} =
    let val n = Word8Vector.length v
    in
      if n > #maxFileBytes lim orelse n > #maxChunkBytes lim then
        MidiError.fail (MidiError.LimitExceeded, "MIDI2-NET-SIZE", "Network MIDI 2.0 packet exceeds size limit")
      else if n < 4 then
        MidiError.fail (MidiError.TruncatedInput, "MIDI2-NET-HDR", "Network MIDI 2.0 packet shorter than 4 bytes")
      else if Binary.fourcc (v, 0) <> "MIDI" then
        MidiError.fail (MidiError.InvalidChunk, "MIDI2-NET-HDR", "expected Network MIDI 2.0 'MIDI' signature")
      else if n < 8 then
        MidiError.fail (MidiError.TruncatedInput, "MIDI2-NET-HDR", "truncated Network MIDI 2.0 command header")
      else
        let
          val cmdCode = bAt (v, 4)
          val () =
            if cmdCode <> 0xFF then
              MidiError.failAt (MidiError.InvalidChunk, "MIDI2-NET-CMD", SOME 4, NONE, "expected Network MIDI 2.0 UMP Data command (0xFF)")
            else ()
          val wordLen = bAt (v, 5)
          val payloadBytes = wordLen * 4
          val () =
            if 8 + payloadBytes > n then
              MidiError.failAt (MidiError.TruncatedInput, "MIDI2-NET-TRUNC", SOME 8, NONE, "truncated Network MIDI 2.0 UMP payload")
            else ()
          val seq = Binary.getU16BE (v, 6)
          val payload = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 8, SOME payloadBytes))
        in {seq = seq, packets = Midi2.decodeUmpBytes lim payload} end
    end

  (* ---- Direct UDP Transport Helpers (lib/net & SimNet) ---- *)

  fun recvVec (sock : Udp.socket, maxBuf : int) : Word8Vector.vector * SockAddr.t =
    let
      val buf = Word8Array.array (maxBuf, 0w0)
      val (n, info) = Udp.recvMsg (sock, Word8ArraySlice.full buf)
      val () =
        if #truncated info then
          MidiError.fail (MidiError.TruncatedInput, "MIDI-UDP-TRUNC", "UDP datagram truncated")
        else ()
    in (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)), #source info) end

  fun sendRtpUdp (sock, peer, sender, msg) =
    let
      val (sender', bytes) = sendPacket (sender, msg)
      val () = Udp.sendTo (sock, peer, Word8VectorSlice.full bytes)
    in sender' end

  fun recvRtpUdp (sock, rx, lim) =
    let
      val (bytes, peer) = recvVec (sock, maxUdpDatagramBytes)
      val (rx', res) = receivePacket (rx, lim, bytes)
    in (rx', peer, res) end

  fun sendAppleCtrlUdp (sock, peer, frame) =
    Udp.sendTo (sock, peer, Word8VectorSlice.full (encodeAppleCtrl frame))

  fun recvAppleCtrlUdp sock =
    let val (bytes, peer) = recvVec (sock, maxAppleCtrlBytes)
    in (decodeAppleCtrl bytes, peer) end

  fun sendNetUmpUdp (sock, peer, frame) =
    Udp.sendTo (sock, peer, Word8VectorSlice.full (encodeNetUmp frame))

  fun recvNetUmpUdp (sock, lim) =
    let val (bytes, peer) = recvVec (sock, maxUdpDatagramBytes)
    in (decodeNetUmp lim bytes, peer) end
end
