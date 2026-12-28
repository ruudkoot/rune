(* QuicRecovery: RFC 9002 RTT estimation, packet/time-threshold loss detection,
   PTO scheduling, and NewReno congestion control (docs/plans/lib/http.md, M2).

   Implements: QUIC_RECOVERY *)
structure QuicRecovery :> QUIC_RECOVERY =
struct
  type sent_packet = {
    pn : IntInf.int,
    space : QuicFrame.pn_space,
    timeSent : Time.time,
    bytes : int,
    ackEliciting : bool,
    inFlight : bool,
    frames : QuicFrame.frame list
  }

  datatype timeout_action =
      LossDetected of sent_packet list
    | Pto of QuicFrame.pn_space
    | NoAction

  type space_state = {
    sent : sent_packet Queue.t ref,
    largestAcked : IntInf.int option ref,
    lossTime : Time.time option ref,
    lastAckEliciting : Time.time option ref,
    ackElicitingInFlight : int ref,
    discarded : bool ref
  }

  type state = {
    initial : space_state,
    handshake : space_state,
    app : space_state,
    maxDatagramSize : int,
    maxAckDelay : Time.time ref,
    handshakeConfirmed : bool ref,
    firstRttSample : Time.time option ref,
    minRtt : Time.time ref,
    smoothedRtt : Time.time ref,
    rttVar : Time.time ref,
    latestRtt : Time.time ref,
    ptoCount : int ref,
    bytesInFlight : int ref,
    cwnd : int ref,
    ssthresh : int ref,
    recoveryStart : Time.time option ref
  }

  val i0 = IntInf.fromInt 0
  val i1 = IntInf.fromInt 1
  val i2 = IntInf.fromInt 2
  val kPacketThreshold = IntInf.fromInt 3
  val kGranularityUs = IntInf.fromInt 1000 (* 1 ms *)

  fun timeToUs (t : Time.time) : IntInf.int = Time.toMicroseconds t
  fun usToTime (u : IntInf.int) : Time.time =
    Time.fromMicroseconds (if IntInf.< (u, i0) then i0 else u)

  fun timeMax (a, b) = if Time.> (a, b) then a else b
  fun timeMin (a, b) = if Time.< (a, b) then a else b

  fun newSpace () : space_state = {
    sent = ref Queue.empty,
    largestAcked = ref NONE,
    lossTime = ref NONE,
    lastAckEliciting = ref NONE,
    ackElicitingInFlight = ref 0,
    discarded = ref false
  }

  fun spaceOf (st : state, sp : QuicFrame.pn_space) : space_state =
    case sp of
      QuicFrame.InitialSpace => #initial st
    | QuicFrame.HandshakeSpace => #handshake st
    | QuicFrame.AppSpace => #app st

  fun new {initialRtt : Time.time, maxDatagramSize : int, maxAckDelay : Time.time} : state =
    let
      val mds = Int.max (1200, maxDatagramSize)
      val initWin = Int.min (10 * mds, Int.max (2 * mds, 14720))
      val halfRtt = usToTime (IntInf.div (timeToUs initialRtt, i2))
    in
      {
        initial = newSpace (),
        handshake = newSpace (),
        app = newSpace (),
        maxDatagramSize = mds,
        maxAckDelay = ref maxAckDelay,
        handshakeConfirmed = ref false,
        firstRttSample = ref NONE,
        minRtt = ref initialRtt,
        smoothedRtt = ref initialRtt,
        rttVar = ref halfRtt,
        latestRtt = ref initialRtt,
        ptoCount = ref 0,
        bytesInFlight = ref 0,
        cwnd = ref initWin,
        ssthresh = ref 1073741824,
        recoveryStart = ref NONE
      }
    end

  fun minWindow (st : state) : int = 2 * #maxDatagramSize st

  fun onPacketSent (st : state, pkt : sent_packet) : unit =
    let
      val sp = spaceOf (st, #space pkt)
    in
      if !(#discarded sp) then ()
      else
        (#sent sp := Queue.enqueue (!(#sent sp), pkt);
         if #inFlight pkt then
           (#bytesInFlight st := !(#bytesInFlight st) + #bytes pkt;
            if #ackEliciting pkt then
              (#lastAckEliciting sp := SOME (#timeSent pkt);
               #ackElicitingInFlight sp := !(#ackElicitingInFlight sp) + 1)
            else ())
         else ())
    end

  fun updateRtt (st : state, latest : Time.time, ackDelayUs : IntInf.int, now : Time.time) : unit =
    let
      val latestUs = timeToUs latest
      val () = #latestRtt st := latest
    in
      case !(#firstRttSample st) of
        NONE =>
          (#firstRttSample st := SOME now;
           #minRtt st := latest;
           #smoothedRtt st := latest;
           #rttVar st := usToTime (IntInf.div (latestUs, i2)))
      | SOME _ =>
          let
            val minR = timeMin (!(#minRtt st), latest)
            val () = #minRtt st := minR
            val safeDelUs = if IntInf.< (ackDelayUs, i0) then i0 else ackDelayUs
            val cappedDelUs =
              if !(#handshakeConfirmed st) then IntInf.min (safeDelUs, timeToUs (!(#maxAckDelay st)))
              else safeDelUs
            val adjUs =
              let
                val minUs = timeToUs minR
              in
                if IntInf.>= (latestUs, IntInf.+ (minUs, cappedDelUs)) then IntInf.- (latestUs, cappedDelUs)
                else latestUs
              end
            val srttUs = timeToUs (!(#smoothedRtt st))
            val rttvarUs = timeToUs (!(#rttVar st))
            val diffUs = IntInf.abs (IntInf.- (srttUs, adjUs))
            val newVarUs = IntInf.div (IntInf.+ (IntInf.* (IntInf.fromInt 3, rttvarUs), diffUs), IntInf.fromInt 4)
            val newSrttUs = IntInf.div (IntInf.+ (IntInf.* (IntInf.fromInt 7, srttUs), adjUs), IntInf.fromInt 8)
          in
            #rttVar st := usToTime newVarUs;
            #smoothedRtt st := usToTime newSrttUs
          end
    end

  fun onCongestionEvent (st : state, sentTime : Time.time, now : Time.time) : unit =
    let
      val inRec =
        case !(#recoveryStart st) of
          NONE => false
        | SOME rs => Time.<= (sentTime, rs)
    in
      if inRec then ()
      else
        let
          val newSs = Int.max (!(#cwnd st) div 2, minWindow st)
        in
          #recoveryStart st := SOME now;
          #ssthresh st := newSs;
          #cwnd st := newSs
        end
    end

  fun onPacketsAckedCC (st : state, acked : sent_packet list) : unit =
    List.app (fn pkt =>
      if not (#inFlight pkt) then ()
      else
        let
          val inRec =
            case !(#recoveryStart st) of
              NONE => false
            | SOME rs => Time.<= (#timeSent pkt, rs)
        in
          if inRec then ()
          else if !(#cwnd st) < !(#ssthresh st) then
            (* Slow Start *)
            #cwnd st := Int.min (16777216, !(#cwnd st) + #bytes pkt)
          else
            (* Congestion Avoidance *)
            let
              val curCwnd = Int.max (1, !(#cwnd st))
              val num = IntInf.* (IntInf.fromInt (#maxDatagramSize st), IntInf.fromInt (#bytes pkt))
              val incInf = IntInf.div (num, IntInf.fromInt curCwnd)
              val inc = Int.max (1, if IntInf.> (incInf, IntInf.fromInt 16777216) then 16777216 else IntInf.toInt incInf)
            in #cwnd st := Int.min (16777216, !(#cwnd st) + inc) end
        end) acked

  (* Expand RFC 9000 ACK ranges into descending inclusive [lo, hi] intervals *)
  fun ackIntervals (largest : IntInf.int, firstRange : IntInf.int, ranges : QuicFrame.ack_range list)
      : (IntInf.int * IntInf.int) list =
    let
      val lo0 = IntInf.- (largest, firstRange)
      fun lp (_, [], acc) = List.rev acc
        | lp (prevLo, QuicFrame.AckRange {gap, length = len} :: rest, acc) =
            let
              val hi = IntInf.- (IntInf.- (prevLo, gap), i2)
              val lo = IntInf.- (hi, len)
            in lp (lo, rest, (lo, hi) :: acc) end
    in lp (lo0, ranges, [(lo0, largest)]) end

  fun pnInIntervals (pn : IntInf.int, ivs : (IntInf.int * IntInf.int) list) : bool =
    List.exists (fn (lo, hi) => IntInf.>= (pn, lo) andalso IntInf.<= (pn, hi)) ivs

  fun detectLostPackets (st : state, space : QuicFrame.pn_space, now : Time.time) : sent_packet list =
    let
      val sp = spaceOf (st, space)
    in
      case !(#largestAcked sp) of
        NONE => []
      | SOME la =>
          let
            val () = #lossTime sp := NONE
            val maxRttUs = IntInf.max (timeToUs (!(#latestRtt st)), timeToUs (!(#smoothedRtt st)))
            val lossDelayUs = IntInf.max (IntInf.div (IntInf.* (IntInf.fromInt 9, maxRttUs), IntInf.fromInt 8), kGranularityUs)
            val nowUs = timeToUs now
            val lostSendTimeUs = IntInf.- (nowUs, lossDelayUs)
            val lostRev = ref ([] : sent_packet list)
            val keepRev = ref ([] : sent_packet list)
            val earliestLoss = ref (NONE : Time.time option)
            val () = List.app (fn pkt =>
              if IntInf.> (#pn pkt, la) then
                keepRev := pkt :: !keepRev
              else
                let val tsUs = timeToUs (#timeSent pkt)
                in
                  if IntInf.<= (tsUs, lostSendTimeUs) orelse IntInf.>= (IntInf.- (la, #pn pkt), kPacketThreshold) then
                    (lostRev := pkt :: !lostRev;
                     if #inFlight pkt then
                       (#bytesInFlight st := Int.max (0, !(#bytesInFlight st) - #bytes pkt);
                        if #ackEliciting pkt then
                          #ackElicitingInFlight sp := Int.max (0, !(#ackElicitingInFlight sp) - 1)
                        else ())
                     else ())
                  else
                    let
                      val lt = usToTime (IntInf.+ (tsUs, lossDelayUs))
                      val () =
                        case !earliestLoss of
                          NONE => earliestLoss := SOME lt
                        | SOME cur => if Time.< (lt, cur) then earliestLoss := SOME lt else ()
                    in keepRev := pkt :: !keepRev end
                end) (Queue.toList (!(#sent sp)))
            val () = #sent sp := Queue.fromList (List.rev (!keepRev))
            val () = #lossTime sp := !earliestLoss
            val lost = List.rev (!lostRev)
            val () =
              case List.filter #inFlight lost of
                [] => ()
              | inFl =>
                  let val lastLostTime = List.foldl (fn (p, t) => timeMax (#timeSent p, t)) (#timeSent (hd inFl)) (tl inFl)
                  in onCongestionEvent (st, lastLostTime, now) end
          in lost end
    end

  fun onAckReceived (st : state, {space, largest, delay, firstRange, ranges, now, ackDelayExponent}) =
    let
      val sp = spaceOf (st, space)
      val prevLa = !(#largestAcked sp)
      val () =
        case prevLa of
          NONE => #largestAcked sp := SOME largest
        | SOME p => if IntInf.> (largest, p) then #largestAcked sp := SOME largest else ()
      val ivs = ackIntervals (largest, firstRange, ranges)
      val ackedRev = ref ([] : sent_packet list)
      val keepRev = ref ([] : sent_packet list)
      val () = List.app (fn pkt =>
        if pnInIntervals (#pn pkt, ivs) then
          (ackedRev := pkt :: !ackedRev;
           if #inFlight pkt then
             (#bytesInFlight st := Int.max (0, !(#bytesInFlight st) - #bytes pkt);
              if #ackEliciting pkt then
                #ackElicitingInFlight sp := Int.max (0, !(#ackElicitingInFlight sp) - 1)
              else ())
           else ())
        else keepRev := pkt :: !keepRev) (Queue.toList (!(#sent sp)))
      val () = #sent sp := Queue.fromList (List.rev (!keepRev))
      val newlyAcked = List.rev (!ackedRev)
    in
      if null newlyAcked then {newlyAcked = [], lost = []}
      else
        let
          (* Update RTT if largest newly acknowledged packet is `largest` and at least one ack-eliciting packet was newly acked *)
          val hasAckEliciting = List.exists #ackEliciting newlyAcked
          val largestNewly = List.find (fn p => #pn p = largest) newlyAcked
          val () =
            case (largestNewly, hasAckEliciting) of
              (SOME pkt, true) =>
                let
                  val latest = if Time.>= (now, #timeSent pkt) then Time.- (now, #timeSent pkt) else Time.zeroTime
                  val safeExp = Int.max (0, Int.min (20, ackDelayExponent))
                  val delayUs =
                    case space of
                      QuicFrame.AppSpace => IntInf.<< (delay, Word.fromInt safeExp)
                    | _ => i0
                in updateRtt (st, latest, delayUs, now) end
            | _ => ()
          val lost = detectLostPackets (st, space, now)
          val () = onPacketsAckedCC (st, newlyAcked)
          val () = #ptoCount st := 0
        in {newlyAcked = newlyAcked, lost = lost} end
    end

  fun discardSpace (st : state, space : QuicFrame.pn_space) : unit =
    let val sp = spaceOf (st, space)
    in
      if !(#discarded sp) then ()
      else
        (List.app (fn pkt =>
           if #inFlight pkt then #bytesInFlight st := Int.max (0, !(#bytesInFlight st) - #bytes pkt)
           else ()) (Queue.toList (!(#sent sp)));
         #sent sp := Queue.empty;
         #lossTime sp := NONE;
         #lastAckEliciting sp := NONE;
         #ackElicitingInFlight sp := 0;
         #discarded sp := true;
         #ptoCount st := 0)
    end

  fun onHandshakeConfirmed (st : state) = #handshakeConfirmed st := true
  fun setMaxAckDelay (st : state, d : Time.time) = #maxAckDelay st := d

  fun ptoDuration (st : state, includeMaxAckDelay : bool) : Time.time =
    let
      val srttUs = timeToUs (!(#smoothedRtt st))
      val var4Us = IntInf.max (IntInf.* (IntInf.fromInt 4, timeToUs (!(#rttVar st))), kGranularityUs)
      val madUs = if includeMaxAckDelay then timeToUs (!(#maxAckDelay st)) else i0
    in usToTime (IntInf.+ (IntInf.+ (srttUs, var4Us), madUs)) end

  fun earliestLossTime (st : state) : (Time.time * QuicFrame.pn_space) option =
    let
      val cands = [
        (!(#lossTime (#initial st)), QuicFrame.InitialSpace),
        (!(#lossTime (#handshake st)), QuicFrame.HandshakeSpace),
        (!(#lossTime (#app st)), QuicFrame.AppSpace)
      ]
      fun pick ([], best) = best
        | pick ((NONE, _) :: rest, best) = pick (rest, best)
        | pick ((SOME t, sp) :: rest, NONE) = pick (rest, SOME (t, sp))
        | pick ((SOME t, sp) :: rest, SOME (bt, bsp)) =
            pick (rest, if Time.< (t, bt) then SOME (t, sp) else SOME (bt, bsp))
    in pick (cands, NONE) end

  fun ptoTimerAndSpace (st : state, peerCompletedAddrValidation : bool) : (Time.time * QuicFrame.pn_space) option =
    let
      val shift = Word.fromInt (Int.min (6, !(#ptoCount st)))
      val baseUs = timeToUs (ptoDuration (st, false))
      val madUs = timeToUs (!(#maxAckDelay st))
      val hasAnyInFlight =
        !(#ackElicitingInFlight (#initial st)) > 0
        orelse !(#ackElicitingInFlight (#handshake st)) > 0
        orelse !(#ackElicitingInFlight (#app st)) > 0
    in
      if not hasAnyInFlight then
        if peerCompletedAddrValidation then NONE
        else
          (* RFC 9002 s6.2.2.1: client arms PTO on Initial/Handshake when server address validation is incomplete *)
          let
            fun noInFlightCand (spEnum, sp : space_state) =
              if !(#discarded sp) then NONE
              else
                case !(#lastAckEliciting sp) of
                  NONE => NONE
                | SOME t =>
                    let val durUs = IntInf.<< (baseUs, shift)
                    in SOME (usToTime (IntInf.+ (timeToUs t, durUs)), spEnum) end
          in
            case noInFlightCand (QuicFrame.HandshakeSpace, #handshake st) of
              SOME x => SOME x
            | NONE => noInFlightCand (QuicFrame.InitialSpace, #initial st)
          end
      else
        let
          fun spaceCand (spEnum, sp : space_state) =
            if !(#discarded sp) orelse !(#ackElicitingInFlight sp) <= 0 then NONE
            else
              case spEnum of
                QuicFrame.AppSpace =>
                  if not (!(#handshakeConfirmed st)) then NONE
                  else
                    (case !(#lastAckEliciting sp) of
                       NONE => NONE
                     | SOME t =>
                         let val durUs = IntInf.<< (IntInf.+ (baseUs, madUs), shift)
                         in SOME (usToTime (IntInf.+ (timeToUs t, durUs)), spEnum) end)
              | _ =>
                  (case !(#lastAckEliciting sp) of
                     NONE => NONE
                   | SOME t =>
                       let val durUs = IntInf.<< (baseUs, shift)
                       in SOME (usToTime (IntInf.+ (timeToUs t, durUs)), spEnum) end)
          val cands = [
            spaceCand (QuicFrame.InitialSpace, #initial st),
            spaceCand (QuicFrame.HandshakeSpace, #handshake st),
            spaceCand (QuicFrame.AppSpace, #app st)
          ]
          fun pick ([], best) = best
            | pick (NONE :: rest, best) = pick (rest, best)
            | pick (SOME x :: rest, NONE) = pick (rest, SOME x)
            | pick (SOME (t, sp) :: rest, SOME (bt, bsp)) =
                pick (rest, if Time.< (t, bt) then SOME (t, sp) else SOME (bt, bsp))
        in pick (cands, NONE) end
    end

  fun lossDetectionTimer (st : state, {peerCompletedAddrValidation}) : Time.time option =
    case earliestLossTime st of
      SOME (t, _) => SOME t
    | NONE => Option.map #1 (ptoTimerAndSpace (st, peerCompletedAddrValidation))

  fun onLossDetectionTimeout (st : state, {now, peerCompletedAddrValidation}) : timeout_action =
    case earliestLossTime st of
      SOME (t, sp) =>
        if Time.<= (t, now) then LossDetected (detectLostPackets (st, sp, now))
        else NoAction
    | NONE =>
        (case ptoTimerAndSpace (st, peerCompletedAddrValidation) of
           SOME (t, sp) =>
             if Time.<= (t, now) then (#ptoCount st := Int.min (1000000, !(#ptoCount st) + 1); Pto sp)
             else NoAction
         | NONE => NoAction)

  fun largestAcked (st : state, space) = !(#largestAcked (spaceOf (st, space)))
  fun availableCwnd (st : state) = Int.max (0, !(#cwnd st) - !(#bytesInFlight st))
  fun canSend (st : state, bytes : int) = !(#bytesInFlight st) = 0 orelse !(#bytesInFlight st) + bytes <= !(#cwnd st)
  fun cwnd (st : state) = !(#cwnd st)
  fun bytesInFlight (st : state) = !(#bytesInFlight st)
  fun smoothedRtt (st : state) = !(#smoothedRtt st)
  fun minRtt (st : state) = !(#minRtt st)
  fun ptoCount (st : state) = !(#ptoCount st)

  fun inFlightFrames (st : state, space : QuicFrame.pn_space) : QuicFrame.frame list =
    let val sp = spaceOf (st, space)
    in List.concat (List.map #frames (Queue.toList (!(#sent sp)))) end
end
