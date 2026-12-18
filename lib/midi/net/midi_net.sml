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

  fun bAt (v, i) = Word8.toInt (Word8Vector.sub (v, i))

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
      val () = (ByteBuf.pushIntByte (buf, #channel cj mod 16); ByteBuf.pushIntByte (buf, 0); ByteBuf.pushIntByte (buf, flags))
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
            val ons = List.take (#activeNotes cj, Int.min (127, length (#activeNotes cj)))
            val offs = List.take (#offNotes cj, Int.min (127, length (#offNotes cj)))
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
      val () = ByteBuf.update (buf, hdrOff, Word8.fromInt ((#channel cj mod 16) + ((bodyLen div 256) mod 4) * 16))
      val () = ByteBuf.update (buf, hdrOff + 1, Word8.fromInt (bodyLen mod 256))
    in () end

  fun decodeChannelJournals (v : Word8Vector.vector, start : int, totChans : int) : channel_journal list =
    let
      val n = Word8Vector.length v
      fun lp (k, off, acc) =
        if k >= totChans orelse off + 3 > n then List.rev acc
        else
          let
            val b0 = bAt (v, off)
            val b1 = bAt (v, off + 1)
            val flags = bAt (v, off + 2)
            val ch = b0 mod 16
            val bodyLen = ((b0 div 16) mod 4) * 256 + b1
            val nextOff = Int.min (n, off + 3 + bodyLen)
            val cur = ref (off + 3)
            fun rd () = if !cur < nextOff then let val x = bAt (v, !cur) in cur := !cur + 1; x end else 0
            val progOpt =
              if (flags div 128) mod 2 = 1 then
                let val p = rd () val bm = rd () val bl = rd ()
                in SOME {program = p mod 128,
                         bankMsb = if bm >= 128 then SOME (bm mod 128) else NONE,
                         bankLsb = if bl >= 128 then SOME (bl mod 128) else NONE} end
              else NONE
            val ccs =
              if (flags div 64) mod 2 = 1 andalso !cur < nextOff then
                let val cnt = rd () + 1
                in List.tabulate (cnt, fn _ => let val c = rd () val vl = rd () in (c mod 128, vl mod 128) end) end
              else []
            val pwOpt =
              if (flags div 16) mod 2 = 1 then
                let val lsb = rd () val msb = rd ()
                in SOME (M.pack14 {msb = msb mod 128, lsb = lsb mod 128}) end
              else NONE
            val (ons, offs) =
              if (flags div 8) mod 2 = 1 andalso !cur + 2 <= nextOff then
                let val onN = rd () val offN = rd ()
                    val onL = List.tabulate (onN, fn _ => let val k = rd () val vl = rd () in (k mod 128, vl mod 128) end)
                    val offL = List.tabulate (offN, fn _ => rd () mod 128)
                in (onL, offL) end
              else ([], [])
            val cpOpt = if flags mod 2 = 1 then SOME (rd () mod 128) else NONE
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
            (if not isFirst orelse hasFirstDelta then ByteBuf.pushVlqBE (cmdBuf, IntInf.fromInt (Int.max (0, d))) else ();
             ByteBuf.pushBytes (cmdBuf, MidiWire.encodeMsg msg);
             emitCmds (false, rest))
      val () = emitCmds (true, commands)
      val cmdBytes = ByteBuf.toVector cmdBuf
      val cmdLen = Word8Vector.length cmdBytes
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
              val nCh = Int.min (16, length channels)
              val jHdr = if nCh = 0 then 0x40 else (nCh - 1) mod 16 (* A-bit clear, totchan = nCh-1 *)
            in
              ByteBuf.pushIntByte (buf, jHdr);
              ByteBuf.pushU16BE (buf, checkpointSeq mod 65536);
              List.app (fn cj => encodeChannelJournal (buf, cj)) (List.take (channels, nCh))
            end
    in ByteBuf.toVector buf end

  fun decodeRtpPacket (lim : MidiLimits.limits) (v : Word8Vector.vector) : rtp_packet =
    let
      val n = Word8Vector.length v
      val () =
        if n < 13 then MidiError.fail (MidiError.TruncatedInput, "MIDI-RTP-HDR", "RTP-MIDI packet shorter than 13 bytes")
        else ()
      val seq = Binary.getU16BE (v, 2)
      val ts = Binary.getU32BE (v, 4)
      val ssrc = Binary.getU32BE (v, 8)
      val h0 = bAt (v, 12)
      val big = (h0 div 128) mod 2 = 1
      val hasJ = (h0 div 64) mod 2 = 1
      val hasZ = (h0 div 32) mod 2 = 1
      val (cmdLen, cmdOff) =
        if big then
          if n < 14 then MidiError.fail (MidiError.TruncatedInput, "MIDI-RTP-LEN", "truncated 12-bit RTP-MIDI command length")
          else ((h0 mod 16) * 256 + bAt (v, 13), 14)
        else (h0 mod 16, 13)
      val cmdEnd = Int.min (n, cmdOff + cmdLen)

      (* Parse (delta, wire_msg) list from command section *)
      fun parseCmds (off, isFirst, wp, acc) =
        if off >= cmdEnd then List.rev acc
        else
          let
            val (d, off1) =
              if isFirst andalso not hasZ then (0, off)
              else
                case Binary.getVlqBE {maxBytes = 4, allowNonMinimal = true} (v, off) of
                  SOME (dv, nxt) => (IntInf.toInt dv, nxt)
                | NONE => (0, cmdEnd)
            fun feedUntilMsg (curOff, p) =
              if curOff >= cmdEnd then (curOff, p, [])
              else
                let val (p', ms) = MidiWire.feed (p, Word8VectorSlice.slice (v, curOff, SOME 1))
                in if null ms then feedUntilMsg (curOff + 1, p') else (curOff + 1, p', ms) end
            val (off2, wp', msgs) = feedUntilMsg (off1, wp)
            val acc' = List.foldl (fn (m, a) => (d, m) :: a) acc msgs
          in parseCmds (off2, false, wp', acc') end

      val cmds = parseCmds (cmdOff, true, MidiWire.newParser lim, [])

      val jOpt =
        if hasJ andalso cmdEnd + 3 <= n then
          let
            val jh = bAt (v, cmdEnd)
            val ckSeq = Binary.getU16BE (v, cmdEnd + 1)
            val emptyJ = (jh div 64) mod 2 = 1
            val chs = if emptyJ then [] else decodeChannelJournals (v, cmdEnd + 3, (jh mod 16) + 1)
          in SOME {checkpointSeq = ckSeq, channels = chs} end
        else NONE
    in {seq = seq, timestamp = ts, ssrc = ssrc, commands = cmds, journal = jOpt} end

  (* ---- Stateful Sender & Receiver with RFC 6295 Journal Recovery ---- *)

  type rtp_sender = {
    ssrc : Word32.word,
    nextSeq : int,
    checkpointSeq : int,
    channels : channel_journal list
  }

  fun newSender {ssrc, initialSeq} : rtp_sender = {
    ssrc = ssrc, nextSeq = initialSeq mod 65536, checkpointSeq = initialSeq mod 65536, channels = []
  }

  fun emptyChJournal ch : channel_journal = {
    channel = ch, program = NONE, pitchWheel = NONE, channelPressure = NONE,
    controllers = [], activeNotes = [], offNotes = []
  }

  fun updateJournalWithMsg (chs : channel_journal list, msg : M.wire_msg) : channel_journal list =
    case msg of
      M.ChannelMsg cm =>
        let
          val ch = M.channelOf cm
          val cur = Option.getOpt (List.find (fn c => #channel c = ch) chs, emptyChJournal ch)
          val rest = List.filter (fn c => #channel c <> ch) chs
          val cur' =
            case cm of
              M.ProgramChange {program, ...} =>
                let val (bm, bl) = case #program cur of SOME r => (#bankMsb r, #bankLsb r) | NONE => (NONE, NONE)
                in {channel = ch, program = SOME {program = program, bankMsb = bm, bankLsb = bl}, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur, activeNotes = #activeNotes cur, offNotes = #offNotes cur} end
            | M.ControlChange {controller, value, ...} =>
                let val ccs' = (controller, value) :: List.filter (fn (c, _) => c <> controller) (#controllers cur)
                in {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = ccs', activeNotes = #activeNotes cur, offNotes = #offNotes cur} end
            | M.PitchBend {value, ...} =>
                {channel = ch, program = #program cur, pitchWheel = SOME value, channelPressure = #channelPressure cur, controllers = #controllers cur, activeNotes = #activeNotes cur, offNotes = #offNotes cur}
            | M.ChannelPressure {pressure, ...} =>
                {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = SOME pressure, controllers = #controllers cur, activeNotes = #activeNotes cur, offNotes = #offNotes cur}
            | M.NoteOn {key, velocity, ...} =>
                if velocity > 0 then
                  {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur,
                   activeNotes = (key, velocity) :: List.filter (fn (k, _) => k <> key) (#activeNotes cur),
                   offNotes = List.filter (fn k => k <> key) (#offNotes cur)}
                else
                  {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur,
                   activeNotes = List.filter (fn (k, _) => k <> key) (#activeNotes cur),
                   offNotes = key :: List.filter (fn k => k <> key) (#offNotes cur)}
            | M.NoteOff {key, ...} =>
                {channel = ch, program = #program cur, pitchWheel = #pitchWheel cur, channelPressure = #channelPressure cur, controllers = #controllers cur,
                 activeNotes = List.filter (fn (k, _) => k <> key) (#activeNotes cur),
                 offNotes = key :: List.filter (fn k => k <> key) (#offNotes cur)}
            | M.PolyPressure _ => cur
        in cur' :: rest end
    | _ => chs

  fun sendPacket ({ssrc, nextSeq, checkpointSeq, channels} : rtp_sender, {timestamp, commands}) =
    let
      val jOpt = if null channels then NONE else SOME {checkpointSeq = checkpointSeq, channels = channels}
      val pkt : rtp_packet = {seq = nextSeq, timestamp = timestamp, ssrc = ssrc, commands = commands, journal = jOpt}
      val bytes = encodeRtpPacket pkt
      val chs' = List.foldl (fn ((_, m), acc) => updateJournalWithMsg (acc, m)) channels commands
    in ({ssrc = ssrc, nextSeq = (nextSeq + 1) mod 65536, checkpointSeq = checkpointSeq, channels = chs'}, bytes) end

  fun ackCheckpoint ({ssrc, nextSeq, ...} : rtp_sender, ckSeq) : rtp_sender =
    {ssrc = ssrc, nextSeq = nextSeq, checkpointSeq = ckSeq mod 65536, channels = []}

  type rtp_receiver = {
    lastSeq : int option,
    seenState : channel_journal list
  }

  fun newReceiver () : rtp_receiver = {lastSeq = NONE, seenState = []}

  fun synthesizeRecovery (seen : channel_journal list, jChs : channel_journal list) : M.wire_msg list =
    let
      fun recoverOne (cj : channel_journal) : M.wire_msg list =
        let
          val ch = #channel cj
          val prev = Option.getOpt (List.find (fn c => #channel c = ch) seen, emptyChJournal ch)
          val pMsgs =
            case (#program cj, #program prev) of
              (SOME p1, SOME p2) => if #program p1 = #program p2 then [] else [M.ChannelMsg (M.ProgramChange {channel = ch, program = #program p1})]
            | (SOME p1, NONE) => [M.ChannelMsg (M.ProgramChange {channel = ch, program = #program p1})]
            | _ => []
          val ccMsgs =
            List.mapPartial (fn (cc, vl) =>
              case List.find (fn (c, _) => c = cc) (#controllers prev) of
                SOME (_, oldV) => if oldV = vl then NONE else SOME (M.ChannelMsg (M.ControlChange {channel = ch, controller = cc, value = vl}))
              | NONE => SOME (M.ChannelMsg (M.ControlChange {channel = ch, controller = cc, value = vl}))) (#controllers cj)
          val pwMsgs =
            case (#pitchWheel cj, #pitchWheel prev) of
              (SOME w1, SOME w2) => if w1 = w2 then [] else [M.ChannelMsg (M.PitchBend {channel = ch, value = w1})]
            | (SOME w1, NONE) => [M.ChannelMsg (M.PitchBend {channel = ch, value = w1})]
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
        in pMsgs @ ccMsgs @ pwMsgs @ offMsgs @ onMsgs end
    in List.concat (List.map recoverOne jChs) end

  fun receivePacket ({lastSeq, seenState} : rtp_receiver, lim : MidiLimits.limits, bytes : Word8Vector.vector) =
    let
      val pkt = decodeRtpPacket lim bytes
      val lost =
        case lastSeq of
          NONE => 0
        | SOME prev =>
            let val diff = (#seq pkt - prev + 65536) mod 65536
            in if diff > 1 andalso diff < 32768 then diff - 1 else 0 end
      val recovered =
        if lost > 0 then
          case #journal pkt of
            SOME {channels, ...} => synthesizeRecovery (seenState, channels)
          | NONE => []
        else []
      val state1 = List.foldl (fn (m, acc) => updateJournalWithMsg (acc, m)) seenState recovered
      val state2 = List.foldl (fn ((_, m), acc) => updateJournalWithMsg (acc, m)) state1 (#commands pkt)
    in
      ({lastSeq = SOME (#seq pkt), seenState = state2},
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

  fun encodeAppleCtrl (f : apple_ctrl) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 40
      val () = (ByteBuf.pushByte (buf, 0wxFF); ByteBuf.pushByte (buf, 0wxFF))
    in
      case f of
        AppleInvite {version, token, ssrc, name} =>
          (ByteBuf.pushString (buf, "IN"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc);
           ByteBuf.pushString (buf, name); ByteBuf.pushByte (buf, 0wx00); ByteBuf.toVector buf)
      | AppleAccept {version, token, ssrc, name} =>
          (ByteBuf.pushString (buf, "OK"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc);
           ByteBuf.pushString (buf, name); ByteBuf.pushByte (buf, 0wx00); ByteBuf.toVector buf)
      | AppleReject {version, token, ssrc} =>
          (ByteBuf.pushString (buf, "NO"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc); ByteBuf.toVector buf)
      | AppleExit {version, token, ssrc} =>
          (ByteBuf.pushString (buf, "BY"); ByteBuf.pushU32BE (buf, Word32.fromInt version);
           ByteBuf.pushU32BE (buf, token); ByteBuf.pushU32BE (buf, ssrc); ByteBuf.toVector buf)
      | AppleSync {ssrc, count, ts1, ts2, ts3} =>
          (ByteBuf.pushString (buf, "CK"); ByteBuf.pushU32BE (buf, ssrc);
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
        if n < 12 orelse bAt (v, 0) <> 0xFF orelse bAt (v, 1) <> 0xFF then
          MidiError.fail (MidiError.InvalidChunk, "MIDI-APPLE-HDR", "invalid AppleMIDI signature")
        else ()
      val cmd = String.implode [Char.chr (bAt (v, 2)), Char.chr (bAt (v, 3))]
      fun readNullStr off =
        let
          fun findZ i = if i >= n orelse bAt (v, i) = 0 then i else findZ (i + 1)
          val e = findZ off
        in Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME (e - off)))) end
    in
      case cmd of
        "IN" =>
          if n >= 16 then
            AppleInvite {version = Option.getOpt (Binary.u32ToInt (Binary.getU32BE (v, 4)), 2),
                         token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12), name = readNullStr 16}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-IN", "truncated IN frame")
      | "OK" =>
          if n >= 16 then
            AppleAccept {version = Option.getOpt (Binary.u32ToInt (Binary.getU32BE (v, 4)), 2),
                         token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12), name = readNullStr 16}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-OK", "truncated OK frame")
      | "NO" =>
          if n >= 16 then
            AppleReject {version = Option.getOpt (Binary.u32ToInt (Binary.getU32BE (v, 4)), 2),
                         token = Binary.getU32BE (v, 8), ssrc = Binary.getU32BE (v, 12)}
          else MidiError.fail (MidiError.TruncatedInput, "MIDI-APPLE-NO", "truncated NO frame")
      | "BY" =>
          if n >= 16 then
            AppleExit {version = Option.getOpt (Binary.u32ToInt (Binary.getU32BE (v, 4)), 2),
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
      val buf = ByteBuf.new (8 + Word8Vector.length umpBytes)
      val () = (
        ByteBuf.pushString (buf, "MIDI");
        ByteBuf.pushByte (buf, 0wxFF); (* UMP Data command *)
        ByteBuf.pushIntByte (buf, Int.min (255, wordLen));
        ByteBuf.pushU16BE (buf, seq mod 65536);
        ByteBuf.pushBytes (buf, umpBytes)
      )
    in ByteBuf.toVector buf end

  fun decodeNetUmp (lim : MidiLimits.limits) (v : Word8Vector.vector) : {seq : int, packets : Midi2.ump list} =
    let val n = Word8Vector.length v
    in
      if n < 8 orelse Binary.fourcc (v, 0) <> "MIDI" then
        MidiError.fail (MidiError.InvalidChunk, "MIDI2-NET-HDR", "expected Network MIDI 2.0 'MIDI' signature")
      else
        let
          val seq = Binary.getU16BE (v, 6)
          val payload = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 8, NONE))
        in {seq = seq, packets = Midi2.decodeUmpBytes lim payload} end
    end

  (* ---- Direct UDP Transport Helpers (lib/net & SimNet) ---- *)

  fun recvVec (sock : Udp.socket) : Word8Vector.vector * SockAddr.t =
    let
      val buf = Word8Array.array (4096, 0w0)
      val (n, peer) = Udp.recvFrom (sock, Word8ArraySlice.full buf)
    in (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)), peer) end

  fun sendRtpUdp (sock, peer, sender, msg) =
    let
      val (sender', bytes) = sendPacket (sender, msg)
      val () = Udp.sendTo (sock, peer, Word8VectorSlice.full bytes)
    in sender' end

  fun recvRtpUdp (sock, rx, lim) =
    let
      val (bytes, peer) = recvVec sock
      val (rx', res) = receivePacket (rx, lim, bytes)
    in (rx', peer, res) end

  fun sendAppleCtrlUdp (sock, peer, frame) =
    Udp.sendTo (sock, peer, Word8VectorSlice.full (encodeAppleCtrl frame))

  fun recvAppleCtrlUdp sock =
    let val (bytes, peer) = recvVec sock
    in (decodeAppleCtrl bytes, peer) end

  fun sendNetUmpUdp (sock, peer, frame) =
    Udp.sendTo (sock, peer, Word8VectorSlice.full (encodeNetUmp frame))

  fun recvNetUmpUdp (sock, lim) =
    let val (bytes, peer) = recvVec sock
    in (decodeNetUmp lim bytes, peer) end
end
