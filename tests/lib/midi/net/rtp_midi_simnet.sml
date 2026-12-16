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

  val tests =
    Test.describe "midi/net/rtp_midi_simnet"
      [Test.it "rtp-midi-journal-recovery" testRtpMidiJournalRecovery,
       Test.it "simnet-udp-15pct-loss" testSimNetUdp15PctLoss,
       Test.it "applemidi-and-network-midi2-udp" testAppleMidiAndNetworkMidi2Udp]
end

structure MidiNetSimNetMain = Main (struct val name = "midi/net/rtp_midi_simnet" val tests = MidiNetSimNetTests.tests end)
val () = MidiNetSimNetMain.main ()
