(* Stream MIDI over IETF RFC 6295 RTP-MIDI through a real SimNet virtual UDP
   network with 15% packet loss and verify automatic note/controller recovery
   via the section 4 Recovery Journal. *)
structure RtpMidiSimNet =
struct
  fun ip s = Option.valOf (IpAddr.fromString s)
  fun ms n = Time.fromMilliseconds n
  fun at (w, h) f = NetDriver.using (SimNet.driver (w, h), f)

  fun main () =
    let
      val w = SimNet.world {seed = 0w5, latency = (ms 2, ms 5), loss = 0.15, reorder = 0.0, mtu = 1500}
      val hA = SimNet.host (w, {name = "tx", addresses = [ip "10.0.0.1"]})
      val hB = SimNet.host (w, {name = "rx", addresses = [ip "10.0.0.2"]})
      val dst = SockAddr.ip (ip "10.0.0.2", 5004)
      val ub = at (w, hB) (fn () => Udp.bind dst)
      val ua = at (w, hA) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.1", 0)))

      fun sendAll (i, s) =
        if i >= 24 then s
        else
          let
            val cmds = [
              (0, MidiMsg.ChannelMsg (MidiMsg.ControlChange {channel = 0, controller = 74, value = (i * 5) mod 128})),
              (0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = 60 + (i mod 12), velocity = 96}))
            ]
            val s' = at (w, hA) (fn () => MidiNet.sendRtpUdp (ua, dst, s, {timestamp = Word32.fromInt (i * 480), commands = cmds}))
            val () = SimNet.advance (w, ms 10)
          in sendAll (i + 1, s') end
      val _ = sendAll (0, MidiNet.newSender {ssrc = 0wxABCDEF01, initialSeq = 1})

      fun recvAll (rx, pkts, lost, recvd) =
        case (SOME (at (w, hB) (fn () =>
                (Udp.setReadDeadline (ub, NetDeadline.after (ms 100));
                 MidiNet.recvRtpUdp (ub, rx, MidiLimits.defaults))))
              handle NetError.Error {kind = NetError.TimedOut, ...} => NONE) of
          SOME (rx', _, {recovered, lostCount, ...}) =>
            recvAll (rx', pkts + 1, lost + lostCount, recvd + length recovered)
        | NONE => (pkts, lost, recvd)

      val (pkts, lost, recvd) = recvAll (MidiNet.newReceiver (), 0, 0, 0)
      val () = (at (w, hA) (fn () => Udp.close ua); at (w, hB) (fn () => Udp.close ub))
    in
      if lost <= 0 orelse recvd <= 0 then
        raise Fail "rtp_midi_simnet: expected SimNet packet loss and journal recovery"
      else
        print ("midi/rtp_midi_simnet: sent=24 received=" ^ Int.toString pkts
               ^ " lostPackets=" ^ Int.toString lost
               ^ " recoveredMsgs=" ^ Int.toString recvd ^ "\n")
    end
end

val () = RtpMidiSimNet.main ()
