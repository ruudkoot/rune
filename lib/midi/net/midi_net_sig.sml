(* IETF RFC 6295 RTP-MIDI (command section and section 4 Recovery Journal),
   AppleMIDI UDP session handshake and clock sync, and MIDI 2.0 Network MIDI
   2.0 UDP UMP transport over `lib/net` and `lib/midi`.

   Area: Networking and protocols

   See also: `MIDI_WIRE`, `MIDI2`, `UDP` *)
signature MIDI_NET =
sig
  (* ---- RFC 6295 RTP-MIDI Packet & Recovery Journal ---- *)

  (* RFC 6295 section 4 Channel Journal chapter state for one MIDI channel. *)
  type channel_journal = {
    channel : int,
    program : {program : int, bankMsb : int option, bankLsb : int option} option,
    pitchWheel : int option,
    channelPressure : int option,
    controllers : (int * int) list,     (* (cc, value) *)
    activeNotes : (int * int) list,     (* (key, velocity) *)
    offNotes : int list                 (* recently released keys *)
  }

  (* RFC 6295 section 4 Recovery Journal attached to an RTP-MIDI packet. *)
  type recovery_journal = {
    checkpointSeq : int, (* 16-bit RTP sequence number *)
    channels : channel_journal list
  }

  (* Complete RFC 6295 RTP-MIDI packet (12-byte RTP header + command section + optional journal). *)
  type rtp_packet = {
    seq : int,               (* 16-bit sequence number *)
    timestamp : Word32.word, (* 32-bit RTP timestamp *)
    ssrc : Word32.word,      (* 32-bit synchronization source *)
    commands : (int * MidiMsg.wire_msg) list, (* (deltaTicks, msg) *)
    journal : recovery_journal option
  }

  (* `encodeRtpPacket pkt` encodes an RFC 6295 RTP-MIDI packet to UDP datagram bytes. *)
  val encodeRtpPacket : rtp_packet -> Word8Vector.vector

  (* `decodeRtpPacket limits bytes` decodes an RFC 6295 RTP-MIDI UDP datagram. *)
  val decodeRtpPacket : MidiLimits.limits -> Word8Vector.vector -> rtp_packet

  (* Stateful RFC 6295 sender maintaining running channel state for the Recovery Journal. *)
  type rtp_sender

  (* Stateful RFC 6295 receiver detecting sequence gaps and synthesizing recovery messages from the Recovery Journal. *)
  type rtp_receiver

  (* `newSender {ssrc, initialSeq}` creates an RFC 6295 RTP-MIDI sender. *)
  val newSender : {ssrc : Word32.word, initialSeq : int} -> rtp_sender

  (* `sendPacket (sender, {timestamp, commands})` emits the next RFC 6295 RTP-MIDI datagram carrying an updated Recovery Journal. *)
  val sendPacket : rtp_sender * {timestamp : Word32.word, commands : (int * MidiMsg.wire_msg) list} -> rtp_sender * Word8Vector.vector

  (* `ackCheckpoint (sender, seq)` advances the sender's Recovery Journal checkpoint to `seq` (trimming acknowledged history). *)
  val ackCheckpoint : rtp_sender * int -> rtp_sender

  (* `newReceiver ()` creates an RFC 6295 RTP-MIDI receiver. *)
  val newReceiver : unit -> rtp_receiver

  (* `receivePacket (rx, limits, bytes)` processes one incoming RTP-MIDI datagram, returning `(rx', {recovered, commands, lostCount})`.

     When a sequence gap is detected (`lostCount > 0`), `recovered` holds the
     synthesized MIDI 1.0 channel state recovery messages (ProgramChange, CC,
     PitchBend, NoteOn/NoteOff) reconstructed from the RFC 6295 Recovery Journal. *)
  val receivePacket : rtp_receiver * MidiLimits.limits * Word8Vector.vector -> rtp_receiver * {
    recovered : MidiMsg.wire_msg list,
    commands : (int * MidiMsg.wire_msg) list,
    lostCount : int
  }

  (* ---- AppleMIDI Session Control Frames (IN / OK / NO / BY / CK / RS) ---- *)

  (* AppleMIDI control/session frame. *)
  datatype apple_ctrl =
      AppleInvite of {version : int, token : Word32.word, ssrc : Word32.word, name : string}
    | AppleAccept of {version : int, token : Word32.word, ssrc : Word32.word, name : string}
    | AppleReject of {version : int, token : Word32.word, ssrc : Word32.word}
    | AppleExit of {version : int, token : Word32.word, ssrc : Word32.word}
    | AppleSync of {ssrc : Word32.word, count : int, ts1 : IntInf.int, ts2 : IntInf.int, ts3 : IntInf.int}
    | AppleFeedback of {ssrc : Word32.word, journalSeq : int}

  (* `encodeAppleCtrl frame` encodes an AppleMIDI control frame (`0xFFFF` signature). *)
  val encodeAppleCtrl : apple_ctrl -> Word8Vector.vector

  (* `decodeAppleCtrl bytes` decodes an AppleMIDI control frame. *)
  val decodeAppleCtrl : Word8Vector.vector -> apple_ctrl

  (* ---- MIDI 2.0 Network MIDI 2.0 UDP UMP Framing (MMA M2-124-UM) ---- *)

  (* `encodeNetUmp {seq, packets}` encodes MIDI 2.0 UMP packets into a Network MIDI 2.0 (`"MIDI"` signature) UDP packet. *)
  val encodeNetUmp : {seq : int, packets : Midi2.ump list} -> Word8Vector.vector

  (* `decodeNetUmp limits bytes` decodes a Network MIDI 2.0 UDP packet into `{seq, packets}`. *)
  val decodeNetUmp : MidiLimits.limits -> Word8Vector.vector -> {seq : int, packets : Midi2.ump list}

  (* ---- Direct UDP Transport Helpers (`lib/net` & `SimNet`) ---- *)

  (* `sendRtpUdp (sock, peer, sender, msg)` emits and sends one RFC 6295 RTP-MIDI datagram over `Udp.socket`. *)
  val sendRtpUdp : Udp.socket * SockAddr.t * rtp_sender * {timestamp : Word32.word, commands : (int * MidiMsg.wire_msg) list} -> rtp_sender

  (* `recvRtpUdp (sock, rx, limits)` receives and decodes one RFC 6295 RTP-MIDI datagram from `Udp.socket`. *)
  val recvRtpUdp : Udp.socket * rtp_receiver * MidiLimits.limits -> rtp_receiver * SockAddr.t * {
    recovered : MidiMsg.wire_msg list,
    commands : (int * MidiMsg.wire_msg) list,
    lostCount : int
  }

  (* `sendAppleCtrlUdp (sock, peer, frame)` sends an AppleMIDI control frame over `Udp.socket`. *)
  val sendAppleCtrlUdp : Udp.socket * SockAddr.t * apple_ctrl -> unit

  (* `recvAppleCtrlUdp sock` receives and decodes an AppleMIDI control frame from `Udp.socket`. *)
  val recvAppleCtrlUdp : Udp.socket -> apple_ctrl * SockAddr.t

  (* `sendNetUmpUdp (sock, peer, frame)` sends a Network MIDI 2.0 UDP UMP packet over `Udp.socket`. *)
  val sendNetUmpUdp : Udp.socket * SockAddr.t * {seq : int, packets : Midi2.ump list} -> unit

  (* `recvNetUmpUdp (sock, limits)` receives and decodes a Network MIDI 2.0 UDP UMP packet from `Udp.socket`. *)
  val recvNetUmpUdp : Udp.socket * MidiLimits.limits -> {seq : int, packets : Midi2.ump list} * SockAddr.t
end
