(* RFC 9002 QUIC RTT estimation, packet- and time-threshold loss detection,
   Probe Timeout (PTO) scheduling, and NewReno congestion control.

   Area: Networking and protocols

   See also: `QUIC_FRAME`, `QUIC_CONN` *)
signature QUIC_RECOVERY =
sig
  (* Metadata recorded for each in-flight QUIC packet awaiting acknowledgement. *)
  type sent_packet = {
    pn : IntInf.int,
    space : QuicFrame.pn_space,
    timeSent : Time.time,
    bytes : int,
    ackEliciting : bool,
    inFlight : bool,
    frames : QuicFrame.frame list
  }

  (* Action produced when the RFC 9002 loss detection timer fires. *)
  datatype timeout_action =
      LossDetected of sent_packet list
    | Pto of QuicFrame.pn_space
    | NoAction

  (* Mutable RFC 9002 loss recovery and NewReno congestion control state. *)
  type state

  (* `new {initialRtt, maxDatagramSize, maxAckDelay}` initializes recovery state (RFC 9002 defaults: `333 ms`, `1200` bytes, `25 ms`). *)
  val new : {
    initialRtt : Time.time,
    maxDatagramSize : int,
    maxAckDelay : Time.time
  } -> state

  (* `onPacketSent (st, pkt)` records a transmitted packet in its packet number space and updates `bytesInFlight`. *)
  val onPacketSent : state * sent_packet -> unit

  (* `onAckReceived (st, {space, ack, now, ackDelayExponent})` processes an incoming `ACK` frame, updates RTT/NewReno cwnd, and returns `{newlyAcked, lost}`. *)
  val onAckReceived : state * {
    space : QuicFrame.pn_space,
    largest : IntInf.int,
    delay : IntInf.int,
    firstRange : IntInf.int,
    ranges : QuicFrame.ack_range list,
    now : Time.time,
    ackDelayExponent : int
  } -> {newlyAcked : sent_packet list, lost : sent_packet list}

  (* `detectLostPackets (st, space, now)` scans `space` for packets exceeding packet or time loss thresholds. *)
  val detectLostPackets : state * QuicFrame.pn_space * Time.time -> sent_packet list

  (* `discardSpace (st, space)` discards in-flight accounting for `space` when Initial or Handshake keys are dropped (RFC 9002 section 6.2.2). *)
  val discardSpace : state * QuicFrame.pn_space -> unit

  (* `onHandshakeConfirmed st` marks handshake confirmation for RFC 9002 PTO and ACK-delay accounting. *)
  val onHandshakeConfirmed : state -> unit

  (* `setMaxAckDelay (st, d)` updates the peer's advertised `max_ack_delay` once transport parameters arrive. *)
  val setMaxAckDelay : state * Time.time -> unit

  (* `lossDetectionTimer (st, {peerCompletedAddrValidation})` computes the next RFC 9002 loss or PTO timer deadline, if any. *)
  val lossDetectionTimer : state * {peerCompletedAddrValidation : bool} -> Time.time option

  (* `onLossDetectionTimeout (st, {now, peerCompletedAddrValidation})` executes the expired RFC 9002 timer and returns lost packets or the space requiring a PTO probe. *)
  val onLossDetectionTimeout : state * {now : Time.time, peerCompletedAddrValidation : bool} -> timeout_action

  (* `largestAcked (st, space)` returns the highest packet number acknowledged by the peer in `space`. *)
  val largestAcked : state * QuicFrame.pn_space -> IntInf.int option

  (* `canSend (st, bytes)` returns `true` iff `bytesInFlight + bytes <= cwnd` (or `bytesInFlight = 0`). *)
  val canSend : state * int -> bool

  (* `availableCwnd st` returns `max(0, cwnd - bytesInFlight)`. *)
  val availableCwnd : state -> int

  (* `cwnd st` returns the current NewReno congestion window in bytes. *)
  val cwnd : state -> int

  (* `bytesInFlight st` returns the total unacknowledged in-flight bytes across all active spaces. *)
  val bytesInFlight : state -> int

  (* `smoothedRtt st` returns the current smoothed RTT estimate. *)
  val smoothedRtt : state -> Time.time

  (* `minRtt st` returns the minimum observed RTT sample. *)
  val minRtt : state -> Time.time

  (* `ptoDuration (st, includeMaxAckDelay)` returns the current base Probe Timeout duration (`srtt + max(4 * rttvar, 1ms)` plus optional `maxAckDelay`). *)
  val ptoDuration : state * bool -> Time.time

  (* `ptoCount st` returns the consecutive PTO backoff exponent. *)
  val ptoCount : state -> int

  (* `inFlightFrames (st, space)` returns the frames of all currently unacknowledged packets in `space` (for PTO probing). *)
  val inFlightFrames : state * QuicFrame.pn_space -> QuicFrame.frame list
end
