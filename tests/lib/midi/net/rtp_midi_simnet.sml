(* libraries: test/unit binary net/addr net net/sim midi midi/net *)
(* Unit and real SimNet UDP packet-loss recovery tests for lib/midi/net:
   RFC 6295 RTP-MIDI + section 4 Recovery Journal, AppleMIDI, and Network
   MIDI 2.0 UDP UMP framing (docs/plans/lib/midi.md, M9-M10). *)
structure MidiNetSimNetTests =
struct
  val check = Expect.that

  fun ip s = Option.valOf (IpAddr.fromString s)
  fun ms n = Time.fromMilliseconds n
  fun at (w, h) f = NetDriver.using (SimNet.driver (w, h), f)

  fun testRtpMidiJournalRecovery () =
    let
      val s0 = MidiNet.newSender {ssrc = 0wx12345678, initialSeq = 100}
      val rx0 = MidiNet.newReceiver ()

      val (s1, p100) = MidiNet.sendPacket (s0, {
        timestamp = 0w0,
        commands = [
          (0, MidiMsg.ChannelMsg (MidiMsg.ProgramChange {channel = 0, program = 40})),
          (0, MidiMsg.ChannelMsg (MidiMsg.ControlChange {channel = 0, controller = 7, value = 100})),
          (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = 60, velocity = 90}))
        ]
      })
      val (rx1, r100) = MidiNet.receivePacket (rx0, MidiLimits.defaults, p100)

      val (s2, _) = MidiNet.sendPacket (s1, {
        timestamp = 0w480,
        commands = [
          (0, MidiMsg.ChannelMsg (MidiMsg.NoteOff {channel = 0, key = 60, velocity = 0})),
          (0, MidiMsg.ChannelMsg (MidiMsg.ProgramChange {channel = 0, program = 56})),
          (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = 67, velocity = 110}))
        ]
      })

      val (_, p102) = MidiNet.sendPacket (s2, {
        timestamp = 0w960,
        commands = [(0, MidiMsg.ChannelMsg (MidiMsg.ControlChange {channel = 0, controller = 64, value = 127}))]
      })
      val (_, r102) = MidiNet.receivePacket (rx1, MidiLimits.defaults, p102)

      val hasRecOff = List.exists (fn MidiMsg.ChannelMsg (MidiMsg.NoteOff {channel = 0, key = 60, ...}) => true | _ => false) (#recovered r102)
      val hasRecProg = List.exists (fn MidiMsg.ChannelMsg (MidiMsg.ProgramChange {channel = 0, program = 56}) => true | _ => false) (#recovered r102)
      val hasRecOn = List.exists (fn MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = 67, velocity = 110}) => true | _ => false) (#recovered r102)
    in
      check ("RFC 6295 RTP-MIDI Recovery Journal detects lost packet and recovers NoteOff, ProgramChange, and NoteOn",
             #lostCount r100 = 0
             andalso #lostCount r102 = 1
             andalso hasRecOff andalso hasRecProg andalso hasRecOn)
    end

  fun testSimNetUdp15PctLoss () =
    let
      val w = SimNet.world {seed = 0w5, latency = (ms 2, ms 5), loss = 0.15, reorder = 0.0, mtu = 1500}
      val hA = SimNet.host (w, {name = "synth-a", addresses = [ip "10.0.0.1"]})
      val hB = SimNet.host (w, {name = "synth-b", addresses = [ip "10.0.0.2"]})
      val dst = SockAddr.ip (ip "10.0.0.2", 5004)
      val ub = at (w, hB) (fn () => Udp.bind dst)
      val ua = at (w, hA) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.1", 0)))

      (* Send 24 RTP-MIDI datagrams over lossy SimNet UDP *)
      fun sendAll (i, s) =
        if i >= 24 then s
        else
          let
            val k = 60 + (i mod 12)
            val cmds = [
              (0, MidiMsg.ChannelMsg (MidiMsg.ControlChange {channel = 0, controller = 74, value = (i * 5) mod 128})),
              (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = k, velocity = 96}))
            ]
            val s' = at (w, hA) (fn () => MidiNet.sendRtpUdp (ua, dst, s, {timestamp = Word32.fromInt (i * 480), commands = cmds}))
            val () = SimNet.advance (w, ms 10)
          in sendAll (i + 1, s') end
      val _ = sendAll (0, MidiNet.newSender {ssrc = 0wxDEADBEEF, initialSeq = 1})

      (* Receive all delivered datagrams on host B *)
      fun recvAll (rx, pkts, totalLost, totalRecovered) =
        case (SOME (at (w, hB) (fn () =>
                (Udp.setReadDeadline (ub, NetDeadline.after (ms 100));
                 MidiNet.recvRtpUdp (ub, rx, MidiLimits.defaults))))
              handle NetError.Error {kind = NetError.TimedOut, ...} => NONE) of
          SOME (rx', _, {recovered, lostCount, ...}) =>
            recvAll (rx', pkts + 1, totalLost + lostCount, totalRecovered + length recovered)
        | NONE => (pkts, totalLost, totalRecovered)

      val (gotPkts, lostCnt, recMsgs) = recvAll (MidiNet.newReceiver (), 0, 0, 0)
      val () = (at (w, hA) (fn () => Udp.close ua); at (w, hB) (fn () => Udp.close ub))
    in
      check ("SimNet 15% UDP loss delivers packets, detects real gaps, and recovers lost MIDI state via Recovery Journal",
             gotPkts > 12 andalso gotPkts < 24 andalso lostCnt > 0 andalso recMsgs > 0)
    end

  fun testAppleMidiAndNetworkMidi2Udp () =
    let
      val w = SimNet.world {seed = 0w7, latency = (ms 1, ms 1), loss = 0.0, reorder = 0.0, mtu = 1500}
      val hA = SimNet.host (w, {name = "ctrl-a", addresses = [ip "10.0.1.1"]})
      val hB = SimNet.host (w, {name = "ctrl-b", addresses = [ip "10.0.1.2"]})
      val dst = SockAddr.ip (ip "10.0.1.2", 5006)
      val ub = at (w, hB) (fn () => Udp.bind dst)
      val ua = at (w, hA) (fn () => Udp.bind (SockAddr.ip (ip "10.0.1.1", 0)))

      val inv = MidiNet.AppleInvite {version = 2, token = 0wxCAFEBABE, ssrc = 0wx11223344, name = "RuneMIDI"}
      val umpPkts = [
        Midi2.UmpMidi2NoteOn {group = 0, channel = 0, key = 60, attrType = 0, velocity16 = 0xD000, attrData = 0},
        Midi2.UmpMidi2PitchBend {group = 0, channel = 0, data32 = 0wx88000000}
      ]
      val () = at (w, hA) (fn () => MidiNet.sendAppleCtrlUdp (ua, dst, inv))
      val () = SimNet.advance (w, ms 5)
      val (decInv, _) = at (w, hB) (fn () => MidiNet.recvAppleCtrlUdp ub)

      val () = at (w, hA) (fn () => MidiNet.sendNetUmpUdp (ua, dst, {seq = 7, packets = umpPkts}))
      val () = SimNet.advance (w, ms 5)
      val (decUmp, _) = at (w, hB) (fn () => MidiNet.recvNetUmpUdp (ub, MidiLimits.defaults))
      val () = (at (w, hA) (fn () => Udp.close ua); at (w, hB) (fn () => Udp.close ub))
    in
      check ("AppleMIDI and Network MIDI 2.0 UDP UMP roundtrip over SimNet UDP sockets",
             decInv = inv andalso #seq decUmp = 7 andalso #packets decUmp = umpPkts)
    end

  fun raisesMidiError (expectedKind : MidiError.kind, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle MidiError.Error {kind, ...} => kind = expectedKind
         | _ => false

  fun vecOf (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  fun testRtpSecurityAndBounds () =
    let
      val lim = MidiLimits.defaults
      (* Wrong RTP version (V=1 instead of 2) *)
      val badVer = vecOf [0x40, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x00]
      val rBadVer = raisesMidiError (MidiError.InvalidChunk, fn () => MidiNet.decodeRtpPacket lim badVer)
      (* Truncated command section: claims len=10, only 2 bytes follow *)
      val truncCmd = vecOf [0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x0A, 0x90, 0x3C]
      val rTruncCmd = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeRtpPacket lim truncCmd)
      (* Overlong 5-byte VLQ delta-time (Z=1, 5 continuation bytes) *)
      val badVlq = vecOf [0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x26, 0x81, 0x81, 0x81, 0x81, 0x00, 0xF8]
      val rBadVlq = raisesMidiError (MidiError.InvalidVlq, fn () => MidiNet.decodeRtpPacket lim badVlq)
      (* VLQ spanning past cmdEnd into journal bytes *)
      val vlqOver = vecOf [0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x61, 0x81, 0x40, 0x00, 0x01]
      val rVlqOver = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeRtpPacket lim vlqOver)
      (* Data byte without running status *)
      val noStatus = vecOf [0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x02, 0x3C, 0x40]
      val rNoStatus = raisesMidiError (MidiError.InvalidStatus, fn () => MidiNet.decodeRtpPacket lim noStatus)
      (* Truncated MIDI command inside cmd section *)
      val truncNote = vecOf [0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x02, 0x90, 0x3C]
      val rTruncNote = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeRtpPacket lim truncNote)
      (* J-bit set with missing journal header *)
      val missingJ = vecOf [0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1, 0x40]
      val rMissingJ = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeRtpPacket lim missingJ)
      (* Journal Chapter C bomb: claims cnt=256 (0xFF+1) with bodyLen=1 *)
      val bombC = vecOf [
        0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1,
        0x40, (* len=0, J=1 *)
        0x00, 0x00, 0x01, (* 1 channel, ckSeq=1 *)
        0x00, 0x01, 0x40, (* ch=0, bodyLen=1, flags=Chapter C *)
        0xFF (* cnt = 256 > 128 *)
      ]
      val rBombC = raisesMidiError (MidiError.LimitExceeded, fn () => MidiNet.decodeRtpPacket lim bombC)
      (* Journal Chapter N bomb: claims onN=100, offN=100 with bodyLen=2 *)
      val bombN = vecOf [
        0x80, 0x61, 0x00, 0x01, 0, 0, 0, 0, 0, 0, 0, 1,
        0x40,
        0x00, 0x00, 0x01,
        0x00, 0x02, 0x08, (* ch=0, bodyLen=2, flags=Chapter N *)
        100, 100
      ]
      val rBombN = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeRtpPacket lim bombN)
      (* Valid RTP packet with CSRC=1 and Padding=2 *)
      val withCsrcPad = vecOf [
        0xA1, 0x61, 0x00, 0x05, 0, 0, 0, 10, 0, 0, 0, 1,
        0x11, 0x22, 0x33, 0x44, (* 1 CSRC *)
        0x03, 0x90, 0x3C, 0x64, (* cmdLen=3, NoteOn 60 100 *)
        0x00, 0x02 (* 2 bytes RTP padding *)
      ]
      val decPad = MidiNet.decodeRtpPacket lim withCsrcPad
      (* Encode rejections: negative delta, >28-bit delta, >4095 cmdLen *)
      val rNegDelta = raisesMidiError (MidiError.InvalidVlq, fn () =>
        MidiNet.encodeRtpPacket {
          seq = 1, timestamp = 0w0, ssrc = 0w1,
          commands = [(~1, MidiMsg.SystemMsg MidiMsg.TimingClock)],
          journal = NONE
        })
      val rHugeDelta = raisesMidiError (MidiError.InvalidVlq, fn () =>
        MidiNet.encodeRtpPacket {
          seq = 1, timestamp = 0w0, ssrc = 0w1,
          commands = [(268435456, MidiMsg.SystemMsg MidiMsg.TimingClock)],
          journal = NONE
        })
      val hugeCmds = List.tabulate (1400, fn _ => (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = 60, velocity = 80})))
      val rHugeCmds = raisesMidiError (MidiError.LimitExceeded, fn () =>
        MidiNet.encodeRtpPacket {seq = 1, timestamp = 0w0, ssrc = 0w1, commands = hugeCmds, journal = NONE})
    in
      check ("RTP-MIDI decoder rejects malformed headers/VLQs/journals/bombs and supports CSRC+padding",
             rBadVer andalso rTruncCmd andalso rBadVlq andalso rVlqOver
             andalso rNoStatus andalso rTruncNote andalso rMissingJ
             andalso rBombC andalso rBombN
             andalso #seq decPad = 5 andalso length (#commands decPad) = 1
             andalso rNegDelta andalso rHugeDelta andalso rHugeCmds)
    end

  fun testSeqWrapReorderAckAndChapters () =
    let
      val s0 = MidiNet.newSender {ssrc = 0wx42, initialSeq = 65534}
      val rx0 = MidiNet.newReceiver ()

      (* seq 65534: bank select + program + channel pressure + note on *)
      val (s1, p65534) = MidiNet.sendPacket (s0, {
        timestamp = 0w0,
        commands = [
          (0, MidiMsg.ChannelMsg (MidiMsg.ControlChange {channel = 1, controller = 0, value = 3})),
          (0, MidiMsg.ChannelMsg (MidiMsg.ControlChange {channel = 1, controller = 32, value = 4})),
          (0, MidiMsg.ChannelMsg (MidiMsg.ProgramChange {channel = 1, program = 12})),
          (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 1, key = 60, velocity = 100}))
        ]
      })
      (* seq 65535 (lost!): channel pressure + note 64 *)
      val (s2, p65535) = MidiNet.sendPacket (s1, {
        timestamp = 0w100,
        commands = [
          (0, MidiMsg.ChannelMsg (MidiMsg.ChannelPressure {channel = 1, pressure = 77})),
          (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 1, key = 64, velocity = 95}))
        ]
      })
      (* seq 0 (wrapped!): note 67 *)
      val (s3, p0) = MidiNet.sendPacket (s2, {
        timestamp = 0w200,
        commands = [(0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 1, key = 67, velocity = 88}))]
      })
      (* seq 1 *)
      val (s4, p1) = MidiNet.sendPacket (s3, {
        timestamp = 0w300,
        commands = [(0, MidiMsg.ChannelMsg (MidiMsg.NoteOff {channel = 1, key = 60, velocity = 0}))]
      })

      val (rx1, r65534) = MidiNet.receivePacket (rx0, MidiLimits.defaults, p65534)
      (* Receive seq 0 skipping 65535 across 16-bit wraparound *)
      val (rx2, r0) = MidiNet.receivePacket (rx1, MidiLimits.defaults, p0)
      (* Late arrival of seq 65535 must NOT regress lastSeq or report loss *)
      val (rx3, rLate) = MidiNet.receivePacket (rx2, MidiLimits.defaults, p65535)
      (* Next in-order seq 1 after late packet must report lostCount = 0 *)
      val (_, r1) = MidiNet.receivePacket (rx3, MidiLimits.defaults, p1)

      val hasRecCp = List.exists (fn MidiMsg.ChannelMsg (MidiMsg.ChannelPressure {channel = 1, pressure = 77}) => true | _ => false) (#recovered r0)
      val hasRec64 = List.exists (fn MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 1, key = 64, velocity = 95}) => true | _ => false) (#recovered r0)

      (* Partial ACK: ack 65534 keeps history from 65535, 0, 1; stale ack 65533 is ignored *)
      val sAckPartial = MidiNet.ackCheckpoint (s4, 65534)
      val sAckStale = MidiNet.ackCheckpoint (sAckPartial, 65533)
      val (_, pAfterPartial) = MidiNet.sendPacket (sAckStale, {timestamp = 0w400, commands = []})
      val decPartial = MidiNet.decodeRtpPacket MidiLimits.defaults pAfterPartial
      val hasUnackedCh =
        case #journal decPartial of
          SOME {checkpointSeq = 65534, channels = cj :: _} => #channelPressure cj = SOME 77
        | _ => false

      (* Full ACK through seq 1 clears recovery journal *)
      val sAckFull = MidiNet.ackCheckpoint (sAckPartial, 1)
      val (_, pAfterFull) = MidiNet.sendPacket (sAckFull, {timestamp = 0w500, commands = []})
      val decFull = MidiNet.decodeRtpPacket MidiLimits.defaults pAfterFull
    in
      check ("16-bit wraparound, reorder immunity, Chapter A recovery, and partial/full ackCheckpoint",
             #lostCount r65534 = 0
             andalso #lostCount r0 = 1 andalso hasRecCp andalso hasRec64
             andalso #lostCount rLate = 0 andalso null (#recovered rLate)
             andalso #lostCount r1 = 0
             andalso hasUnackedCh
             andalso not (Option.isSome (#journal decFull)))
    end

  fun testAppleAndNetUmpValidation () =
    let
      (* All 6 AppleMIDI frame types roundtrip *)
      val frames = [
        MidiNet.AppleInvite {version = 2, token = 0w1, ssrc = 0w2, name = "A"},
        MidiNet.AppleAccept {version = 2, token = 0w1, ssrc = 0w3, name = ""},
        MidiNet.AppleReject {version = 2, token = 0w1, ssrc = 0w3},
        MidiNet.AppleExit {version = 2, token = 0w1, ssrc = 0w2},
        MidiNet.AppleSync {ssrc = 0w2, count = 1, ts1 = IntInf.fromInt 100, ts2 = IntInf.fromInt 200, ts3 = IntInf.fromInt 300},
        MidiNet.AppleFeedback {ssrc = 0w2, journalSeq = 42000}
      ]
      val rtOk = List.all (fn f => MidiNet.decodeAppleCtrl (MidiNet.encodeAppleCtrl f) = f) frames

      (* Unterminated name in IN frame must fail with TruncatedInput *)
      val untermIn = vecOf [0xFF, 0xFF, Char.ord #"I", Char.ord #"N", 0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 0, 2, Char.ord #"A", Char.ord #"B"]
      val rUnterm = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeAppleCtrl untermIn)
      (* Embedded NUL in name rejected on encode *)
      val rNulName = raisesMidiError (MidiError.SyntaxError, fn () =>
        MidiNet.encodeAppleCtrl (MidiNet.AppleInvite {version = 2, token = 0w1, ssrc = 0w2, name = "a\000b"}))
      (* Invalid sync count rejected on encode *)
      val rBadCount = raisesMidiError (MidiError.InvalidChunk, fn () =>
        MidiNet.encodeAppleCtrl (MidiNet.AppleSync {ssrc = 0w1, count = 300, ts1 = IntInf.fromInt 0, ts2 = IntInf.fromInt 0, ts3 = IntInf.fromInt 0}))
      (* Truncated CK frame *)
      val truncCk = vecOf [0xFF, 0xFF, Char.ord #"C", Char.ord #"K", 0, 0, 0, 1, 0, 0, 0, 0]
      val rTruncCk = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeAppleCtrl truncCk)

      (* Network MIDI 2.0: wrong command code <> 0xFF rejected *)
      val badUmpCmd = vecOf [Char.ord #"M", Char.ord #"I", Char.ord #"D", Char.ord #"I", 0x02, 0x00, 0x00, 0x01]
      val rBadUmpCmd = raisesMidiError (MidiError.InvalidChunk, fn () => MidiNet.decodeNetUmp MidiLimits.defaults badUmpCmd)
      (* Network MIDI 2.0: wordLen claims 4 words (16 bytes), only 4 bytes present *)
      val truncUmp = vecOf [Char.ord #"M", Char.ord #"I", Char.ord #"D", Char.ord #"I", 0xFF, 0x04, 0x00, 0x01, 0, 0, 0, 0]
      val rTruncUmp = raisesMidiError (MidiError.TruncatedInput, fn () => MidiNet.decodeNetUmp MidiLimits.defaults truncUmp)
      (* Network MIDI 2.0: > 255 32-bit words rejected on encode *)
      val tooManyUmps = List.tabulate (256, fn _ => Midi2.UmpNoop)
      val rTooManyUmps = raisesMidiError (MidiError.LimitExceeded, fn () =>
        MidiNet.encodeNetUmp {seq = 1, packets = tooManyUmps})
    in
      check ("AppleMIDI and Network MIDI 2.0 strict framing, NUL-termination, command code, and length validation",
             rtOk andalso rUnterm andalso rNulName andalso rBadCount andalso rTruncCk
             andalso rBadUmpCmd andalso rTruncUmp andalso rTooManyUmps)
    end

  val tests =
    Test.describe "midi/net/rtp_midi_simnet"
      [Test.it "rtp-midi-journal-recovery" testRtpMidiJournalRecovery,
       Test.it "simnet-udp-15pct-loss" testSimNetUdp15PctLoss,
       Test.it "applemidi-and-network-midi2-udp" testAppleMidiAndNetworkMidi2Udp,
       Test.it "rtp-security-and-bounds" testRtpSecurityAndBounds,
       Test.it "seq-wrap-reorder-ack-chapters" testSeqWrapReorderAckAndChapters,
       Test.it "apple-and-net-ump-validation" testAppleAndNetUmpValidation]
end

structure MidiNetSimNetMain = Main (struct val name = "midi/net/rtp_midi_simnet" val tests = MidiNetSimNetTests.tests end)
val () = MidiNetSimNetMain.main ()
