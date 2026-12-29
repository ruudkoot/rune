(* Http2: Pure sans-I/O RFC 9113 HTTP/2 connection and stream engine with
   HPACK, CONTINUATION assembly, connection/stream flow control, RFC 8441
   Extended CONNECT, and CVE-2023-44487 Rapid Reset defense
   (docs/plans/lib/http.md, M6).

   Implements: HTTP2 *)
structure Http2 :> HTTP2 =
struct
  val errNoError            = IntInf.fromInt 0x0
  val errProtocolError      = IntInf.fromInt 0x1
  val errInternalError      = IntInf.fromInt 0x2
  val errFlowControlError   = IntInf.fromInt 0x3
  val errSettingsTimeout    = IntInf.fromInt 0x4
  val errStreamClosed       = IntInf.fromInt 0x5
  val errFrameSizeError     = IntInf.fromInt 0x6
  val errRefusedStream      = IntInf.fromInt 0x7
  val errCancel             = IntInf.fromInt 0x8
  val errCompressionError   = IntInf.fromInt 0x9
  val errConnectError       = IntInf.fromInt 0xa
  val errEnhanceYourCalm    = IntInf.fromInt 0xb
  val errInadequateSecurity = IntInf.fromInt 0xc
  val errHttp11Required     = IntInf.fromInt 0xd

  val clientPreface = Byte.stringToBytes "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"

  datatype event =
      RequestHead of {
        streamId : int,
        method : HttpTypes.method,
        scheme : string,
        authority : string,
        target : string,
        protocol : string option,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | ResponseHead of {
        streamId : int,
        status : HttpTypes.status,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | DataChunk of {streamId : int, data : Word8Vector.vector, endStream : bool}
    | Trailers of {streamId : int, headers : HttpTypes.headers}
    | StreamReset of {streamId : int, errorCode : IntInf.int}
    | GoAway of {lastStreamId : int, errorCode : IntInf.int, debugData : Word8Vector.vector}
    | PingAck of Word8Vector.vector
    | SettingsAck

  type stream_info = {
    id : int,
    isHead : bool,
    headersSeen : bool ref,
    expectedContentLen : IntInf.int option ref,
    recvBodyBytes : IntInf.int ref,
    remoteClosed : bool ref,
    localClosed : bool ref,
    sendWindow : int ref,
    recvWindow : int ref,
    pendingHead : (Word8Vector.vector * bool) option ref,
    pendingData : (Word8Vector.vector * bool) Queue.t ref
  }

  type cont_state = {
    streamId : int,
    endStream : bool,
    contCount : int ref,
    buf : ByteBuf.t
  }

  type conn = {
    isClient : bool,
    limits : HttpLimits.limits,
    prefaceDone : bool ref,
    peerSettingsSeen : bool ref,
    inBuf : ByteBuf.t,
    inPos : int ref,
    outBuf : ByteBuf.t,
    hpackEnc : HttpHpack.encoder,
    hpackDec : HttpHpack.decoder,
    nextStreamId : int ref,
    lastPeerStreamId : int ref,
    streams : stream_info list ref,
    cont : cont_state option ref,
    connSendWindow : int ref,
    connRecvWindow : int ref,
    peerInitStreamWin : int ref,
    peerMaxFrameSize : int ref,
    peerMaxConcStreams : int ref,
    peerExtendedConnect : bool ref,
    rapidResetCount : int ref,
    controlFrameCount : int ref,
    closed : bool ref
  }

  val i0 = IntInf.fromInt 0
  val maxWindowInf = IntInf.fromInt 2147483647
  val defaultInitWindow = 65535
  val localConnWindow = 1048576
  val localStreamWindow = 262144
  val maxContFramesPerBlock = 32

  (* Frame types *)
  val ftData         = 0x0
  val ftHeaders      = 0x1
  val ftPriority     = 0x2
  val ftRstStream    = 0x3
  val ftSettings     = 0x4
  val ftPushPromise  = 0x5
  val ftPing         = 0x6
  val ftGoAway       = 0x7
  val ftWindowUpdate = 0x8
  val ftContinuation = 0x9

  (* Flags *)
  val flEndStream  = 0x01
  val flAck        = 0x01
  val flEndHeaders = 0x04
  val flPadded     = 0x08
  val flPriority   = 0x20

  fun bufSubVector (buf : ByteBuf.t, off : int, len : int) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn i => ByteBuf.sub (buf, off + i))

  fun pushFrame (out : ByteBuf.t, ftype : int, flags : int, sid : int, payload : Word8Vector.vector) =
    let val len = Word8Vector.length payload
    in
      ByteBuf.pushU24BE (out, len);
      ByteBuf.pushByte (out, Word8.fromInt ftype);
      ByteBuf.pushByte (out, Word8.fromInt flags);
      ByteBuf.pushU32BE (out, Word32.andb (Word32.fromInt sid, 0wx7FFFFFFF));
      ByteBuf.pushBytes (out, payload)
    end

  fun pushSettings (out : ByteBuf.t, kvs : (int * Word32.word) list) =
    let val p = ByteBuf.new (length kvs * 6)
    in
      List.app (fn (id, v) => (ByteBuf.pushU16BE (p, id); ByteBuf.pushU32BE (p, v))) kvs;
      pushFrame (out, ftSettings, 0, 0, ByteBuf.toVector p)
    end

  fun pushWindowUpdate (out : ByteBuf.t, sid : int, inc : int) =
    if inc <= 0 then ()
    else
      let val p = ByteBuf.new 4
      in ByteBuf.pushU32BE (p, Word32.andb (Word32.fromInt inc, 0wx7FFFFFFF)); pushFrame (out, ftWindowUpdate, 0, sid, ByteBuf.toVector p) end

  fun makeConn (isClient : bool, limits : HttpLimits.limits) : conn =
    let
      val out = ByteBuf.new 256
      val () = if isClient then ByteBuf.pushBytes (out, clientPreface) else ()
      val settings = [
        (0x1, Word32.fromInt (#maxHpackTableSize limits)),       (* SETTINGS_HEADER_TABLE_SIZE *)
        (0x2, 0w0),                                               (* SETTINGS_ENABLE_PUSH = 0 *)
        (0x3, Word32.fromInt (#maxH2ConcurrentStreams limits)),   (* SETTINGS_MAX_CONCURRENT_STREAMS *)
        (0x4, Word32.fromInt localStreamWindow),                  (* SETTINGS_INITIAL_WINDOW_SIZE *)
        (0x5, Word32.fromInt (#maxH2FrameSize limits)),           (* SETTINGS_MAX_FRAME_SIZE *)
        (0x6, Word32.fromInt (#maxHeaderBytes limits)),           (* SETTINGS_MAX_HEADER_LIST_SIZE *)
        (0x8, 0w1)                                                (* SETTINGS_ENABLE_CONNECT_PROTOCOL = 1, RFC 8441 *)
      ]
      val () = pushSettings (out, settings)
      val () = pushWindowUpdate (out, 0, localConnWindow - defaultInitWindow)
    in
      {
        isClient = isClient,
        limits = limits,
        prefaceDone = ref isClient,
        peerSettingsSeen = ref false,
        inBuf = ByteBuf.new 4096,
        inPos = ref 0,
        outBuf = out,
        hpackEnc = HttpHpack.newEncoder {maxTableSize = #maxHpackTableSize limits, useHuffman = true},
        hpackDec = HttpHpack.newDecoder limits,
        nextStreamId = ref (if isClient then 1 else 2),
        lastPeerStreamId = ref 0,
        streams = ref [],
        cont = ref NONE,
        connSendWindow = ref defaultInitWindow,
        connRecvWindow = ref localConnWindow,
        peerInitStreamWin = ref defaultInitWindow,
        peerMaxFrameSize = ref 16384,
        peerMaxConcStreams = ref 100,
        peerExtendedConnect = ref false,
        rapidResetCount = ref 0,
        controlFrameCount = ref 0,
        closed = ref false
      }
    end

  fun newClient limits = makeConn (true, limits)
  fun newServer limits = makeConn (false, limits)

  fun sendGoAway (c : conn, code : IntInf.int, msg : string) =
    if !(#closed c) then ()
    else
      let
        val () = #closed c := true
        val p = ByteBuf.new (8 + String.size msg)
        val () = ByteBuf.pushU32BE (p, Word32.andb (Word32.fromInt (!(#lastPeerStreamId c)), 0wx7FFFFFFF))
        val () = ByteBuf.pushU32BE (p, Word32.fromLargeInt code)
        val () = ByteBuf.pushString (p, msg)
      in pushFrame (#outBuf c, ftGoAway, 0, 0, ByteBuf.toVector p) end

  fun connError (c : conn, code : IntInf.int, codeStr : string, msg : string) =
    (sendGoAway (c, code, msg);
     HttpError.fail (HttpError.ConnectionError code, codeStr, msg))

  fun isPeerParity (c : conn, sid : int) : bool =
    if #isClient c then sid mod 2 = 0 else sid mod 2 = 1

  fun isIdleStream (c : conn, sid : int) : bool =
    if sid <= 0 then false
    else if isPeerParity (c, sid) then sid > !(#lastPeerStreamId c)
    else sid >= !(#nextStreamId c)

  fun findStream (c : conn, sid : int) : stream_info option =
    List.find (fn s => #id s = sid) (!(#streams c))

  fun pruneIfClosed (c : conn, s : stream_info) : unit =
    if !(#localClosed s) andalso !(#remoteClosed s)
       andalso not (isSome (!(#pendingHead s)))
       andalso Queue.isEmpty (!(#pendingData s)) then
      #streams c := List.filter (fn st => #id st <> #id s) (!(#streams c))
    else ()

  fun createStream (c : conn, sid : int, isHead : bool) : stream_info =
    let
      val s : stream_info = {
        id = sid,
        isHead = isHead,
        headersSeen = ref false,
        expectedContentLen = ref NONE,
        recvBodyBytes = ref i0,
        remoteClosed = ref false,
        localClosed = ref false,
        sendWindow = ref (!(#peerInitStreamWin c)),
        recvWindow = ref localStreamWindow,
        pendingHead = ref NONE,
        pendingData = ref Queue.empty
      }
    in #streams c := s :: !(#streams c); s end

  fun popPending (s : stream_info) =
    case !(#pendingHead s) of
      SOME item => (#pendingHead s := NONE; SOME item)
    | NONE =>
        case Queue.dequeue (!(#pendingData s)) of
          NONE => NONE
        | SOME (item, rest) => (#pendingData s := rest; SOME item)

  fun flushStreamData (c : conn, s : stream_info) : unit =
    let
      fun lp () =
        case popPending s of
          NONE => pruneIfClosed (c, s)
        | SOME (chunk, endS) =>
            let
              val cl = Word8Vector.length chunk
              val maxF = !(#peerMaxFrameSize c)
            in
              if cl = 0 then
                (if endS then (pushFrame (#outBuf c, ftData, flEndStream, #id s, chunk); #localClosed s := true) else ();
                 lp ())
              else
                let val avail = Int.min (!(#connSendWindow c), !(#sendWindow s))
                in
                  if avail <= 0 then #pendingHead s := SOME (chunk, endS)
                  else
                    let
                      val take = Int.min (cl, Int.min (avail, maxF))
                      val slice = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, 0, SOME take))
                      val rem = Word8VectorSlice.vector (Word8VectorSlice.slice (chunk, take, NONE))
                      val finNow = endS andalso take = cl
                      val flags = if finNow then flEndStream else 0
                    in
                      #connSendWindow c := !(#connSendWindow c) - take;
                      #sendWindow s := !(#sendWindow s) - take;
                      pushFrame (#outBuf c, ftData, flags, #id s, slice);
                      if take = cl then
                        (if finNow then #localClosed s := true else (); lp ())
                      else
                        (#pendingHead s := SOME (rem, endS); lp ())
                    end
                end
            end
    in lp () end

  fun flushAllStreams (c : conn) =
    List.app (fn s => flushStreamData (c, s)) (List.rev (!(#streams c)))

  fun pushHeaderBlock (c : conn, sid : int, block : Word8Vector.vector, endStream : bool) =
    let
      val total = Word8Vector.length block
      val maxF = !(#peerMaxFrameSize c)
      fun sendPart (off, isFirst) =
        let
          val take = Int.min (maxF, total - off)
          val isLast = (off + take >= total)
          val part = Word8VectorSlice.vector (Word8VectorSlice.slice (block, off, SOME take))
          val ftype = if isFirst then ftHeaders else ftContinuation
          val flags = (if isFirst andalso endStream then flEndStream else 0) + (if isLast then flEndHeaders else 0)
        in
          pushFrame (#outBuf c, ftype, flags, sid, part);
          if isLast then () else sendPart (off + take, false)
        end
    in sendPart (0, true) end

  fun checkControlFlood (c : conn) =
    (#controlFrameCount c := !(#controlFrameCount c) + 1;
     if !(#controlFrameCount c) > #maxH2ControlFrames (#limits c) then
       connError (c, errEnhanceYourCalm, "H2-CTRL-FLOOD", "HTTP/2 control frame flood limit exceeded")
     else ())

  (* ---- RFC 9113 Section 8.1.2 / 8.3 Header Block Validation ---- *)

  fun validateAndDispatchHeaders (c : conn, sid : int, endStream : bool, rawPairs : (string * string) list,
                                  emit : event -> unit) : unit =
    let
      val existingOpt = findStream (c, sid)
      val active = length (List.filter (fn st => not (!(#remoteClosed st) andalso !(#localClosed st))) (!(#streams c)))
    in
      case existingOpt of
        NONE =>
          if #isClient c then
            if isIdleStream (c, sid) then
              connError (c, errProtocolError, "H2-RESP-IDLE", "HEADERS received on idle stream")
            else
              connError (c, errStreamClosed, "H2-RESP-CLOSED", "HEADERS received on closed stream")
          else if not (isPeerParity (c, sid)) then
            connError (c, errProtocolError, "H2-SID-PARITY", "client initiated even stream ID")
          else if sid <= !(#lastPeerStreamId c) then
            connError (c, errStreamClosed, "H2-SID-ORDER", "non-monotonic or closed client stream ID")
          else if active >= #maxH2ConcurrentStreams (#limits c) then
            (#lastPeerStreamId c := sid;
             checkControlFlood c;
             pushFrame (#outBuf c, ftRstStream, 0, sid,
               let val b = ByteBuf.new 4 in ByteBuf.pushU32BE (b, Word32.fromLargeInt errRefusedStream); ByteBuf.toVector b end))
          else
            let
              val () = #lastPeerStreamId c := sid
              val s = createStream (c, sid, false)
              val {methodOpt, schemeOpt, authOpt, pathOpt, protoOpt, headers = hdrs, contentLen, ...} =
                HttpHeaders.decodeBlock {
                  isClient = false,
                  isTrailer = false,
                  pairs = rawPairs,
                  allowProtocol = true,
                  onError = fn (code, msg) => connError (c, errProtocolError, code, msg)
                }
              val () = #headersSeen s := true
              val () = case contentLen of SOME n => #expectedContentLen s := SOME n | NONE => ()
              val () = if endStream then #remoteClosed s := true else ()
              val () =
                if endStream then
                  case contentLen of
                    SOME n => if n <> i0 then connError (c, errProtocolError, "H2-CL-MISMATCH", "request Content-Length non-zero with END_STREAM") else ()
                  | NONE => ()
                else ()
            in
              case (methodOpt, schemeOpt, pathOpt, protoOpt) of
                (SOME "CONNECT", NONE, NONE, NONE) =>
                  let val auth = Option.getOpt (authOpt, "")
                  in
                    if auth = "" then connError (c, errProtocolError, "H2-CONNECT-AUTH", "CONNECT missing :authority")
                    else
                      (emit (RequestHead {
                         streamId = sid, method = HttpTypes.Connect, scheme = "", authority = auth,
                         target = auth, protocol = NONE, headers = hdrs, endStream = endStream
                       });
                       pruneIfClosed (c, s))
                  end
              | (SOME "CONNECT", SOME sch, SOME path, SOME proto) =>
                  if not (HttpHeaders.isValidScheme sch)
                     orelse not (HttpHeaders.isValidRequestPath (sch, "CONNECT", path))
                     orelse not (HttpTypes.isValidFieldName proto) then
                    connError (c, errProtocolError, "H2-EXTCONNECT", "invalid Extended CONNECT pseudo-headers")
                  else
                    let val auth = Option.getOpt (authOpt, Option.getOpt (HttpTypes.getHeader (hdrs, "host"), ""))
                    in
                      if auth = "" then connError (c, errProtocolError, "H2-CONNECT-AUTH", "Extended CONNECT missing :authority")
                      else
                        (emit (RequestHead {
                           streamId = sid, method = HttpTypes.Connect, scheme = sch, authority = auth,
                           target = path, protocol = SOME proto, headers = hdrs, endStream = endStream
                         });
                         pruneIfClosed (c, s))
                    end
              | (SOME mStr, SOME sch, SOME path, NONE) =>
                  if mStr = "CONNECT" then
                    connError (c, errProtocolError, "H2-CONNECT-PSEUDO", "CONNECT without :protocol must omit :scheme and :path")
                  else if not (HttpTypes.isValidFieldName mStr) then
                    connError (c, errProtocolError, "H2-BAD-METHOD", "invalid :method token")
                  else if not (HttpHeaders.isValidScheme sch) then
                    connError (c, errProtocolError, "H2-BAD-SCHEME", "invalid :scheme pseudo-header")
                  else if not (HttpHeaders.isValidRequestPath (sch, mStr, path)) then
                    connError (c, errProtocolError, "H2-BAD-PATH", "invalid :path pseudo-header")
                  else
                    let
                      val m = HttpTypes.methodFromString mStr
                      val auth = Option.getOpt (authOpt, Option.getOpt (HttpTypes.getHeader (hdrs, "host"), ""))
                      val lsch = Ascii.toLower sch
                      val () =
                        if (lsch = "http" orelse lsch = "https") andalso auth = "" then
                          connError (c, errProtocolError, "H2-NO-AUTH", "http(s) request missing :authority and Host")
                        else ()
                    in
                      emit (RequestHead {
                        streamId = sid, method = m, scheme = sch, authority = auth,
                        target = path, protocol = NONE, headers = hdrs, endStream = endStream
                      });
                      pruneIfClosed (c, s)
                    end
              | _ => connError (c, errProtocolError, "H2-MISSING-PSEUDO", "HTTP/2 request missing or invalid pseudo-headers")
            end
      | SOME s =>
          if !(#remoteClosed s) then
            connError (c, errStreamClosed, "H2-HDR-CLOSED", "HEADERS received on half-closed remote stream")
          else
            let
              val isTrailer = !(#headersSeen s)
              val {statusOpt, headers = hdrs, contentLen, ...} =
                HttpHeaders.decodeBlock {
                  isClient = #isClient c,
                  isTrailer = isTrailer,
                  pairs = rawPairs,
                  allowProtocol = true,
                  onError = fn (code, msg) => connError (c, errProtocolError, code, msg)
                }
            in
              if isTrailer then
                if not endStream then
                  connError (c, errProtocolError, "H2-TRAILER-NO-ES", "HTTP/2 trailers must set END_STREAM")
                else
                  let
                    val () = #remoteClosed s := true
                    val () =
                      case !(#expectedContentLen s) of
                        SOME exp =>
                          if !(#recvBodyBytes s) <> exp then
                            connError (c, errProtocolError, "H2-CL-MISMATCH", "HTTP/2 body length disagrees with Content-Length before trailers")
                          else ()
                      | NONE => ()
                  in
                    emit (Trailers {streamId = sid, headers = hdrs});
                    pruneIfClosed (c, s)
                  end
              else if not (#isClient c) then
                connError (c, errProtocolError, "H2-REQ-DUP-HDR", "unexpected second non-trailer HEADERS on server stream")
              else
                case statusOpt of
                  NONE => connError (c, errProtocolError, "H2-NO-STATUS", "HTTP/2 response missing :status")
                | SOME stStr =>
                    (case HttpHeaders.parseStrictStatus stStr of
                       NONE => connError (c, errProtocolError, "H2-BAD-STATUS", "invalid HTTP/2 :status")
                     | SOME st =>
                         if st = 101 then
                           connError (c, errProtocolError, "H2-101", "HTTP 101 Switching Protocols forbidden in HTTP/2")
                         else if st >= 100 andalso st < 200 then
                           if endStream then
                             connError (c, errProtocolError, "H2-1XX-ES", "1xx informational response must not set END_STREAM")
                           else
                             emit (ResponseHead {streamId = sid, status = st, headers = hdrs, endStream = false})
                         else
                           let
                             val () = #headersSeen s := true
                             val () = case contentLen of SOME n => #expectedContentLen s := SOME n | NONE => ()
                             val () = if endStream then #remoteClosed s := true else ()
                             val () =
                               if endStream then
                                 case contentLen of
                                   SOME n =>
                                     if n <> i0 andalso not (#isHead s) andalso st <> 204 andalso st <> 304 then
                                       connError (c, errProtocolError, "H2-CL-MISMATCH", "response Content-Length non-zero with END_STREAM")
                                     else ()
                                 | NONE => ()
                               else ()
                           in
                             emit (ResponseHead {streamId = sid, status = st, headers = hdrs, endStream = endStream});
                             pruneIfClosed (c, s)
                           end)
            end
    end

  fun stripPadding (c : conn, flags : int, payload : Word8Vector.vector) : Word8Vector.vector =
    if (flags div flPadded) mod 2 = 0 then payload
    else if Word8Vector.length payload < 1 then
      connError (c, errFrameSizeError, "H2-PAD-EMPTY", "padded frame with empty payload")
    else
      let val padLen = Word8.toInt (Word8Vector.sub (payload, 0))
      in
        if 1 + padLen > Word8Vector.length payload then
          connError (c, errProtocolError, "H2-PAD-LEN", "padding exceeds frame length")
        else Word8VectorSlice.vector (Word8VectorSlice.slice (payload, 1, SOME (Word8Vector.length payload - 1 - padLen)))
      end

  fun processFrame (c : conn, ftype : int, flags : int, sid : int, payload : Word8Vector.vector, emit : event -> unit) =
    let
      val plen = Word8Vector.length payload
      (* RFC 9113 s.3.5: first frame from peer must be non-ACK SETTINGS *)
      val () =
        if not (!(#peerSettingsSeen c)) then
          if ftype = ftSettings andalso sid = 0 andalso flags mod 2 = 0 then ()
          else connError (c, errProtocolError, "H2-NO-INIT-SETTINGS", "first HTTP/2 frame must be non-ACK SETTINGS")
        else ()
      (* Strict CONTINUATION ordering: while expecting CONTINUATION, NO other frame is allowed! *)
      val () =
        case !(#cont c) of
          SOME cs =>
            if ftype <> ftContinuation orelse sid <> #streamId cs then
              connError (c, errProtocolError, "H2-CONT-INTERLEAVE", "interleaved frame while awaiting CONTINUATION")
            else ()
        | NONE =>
            if ftype = ftContinuation then
              connError (c, errProtocolError, "H2-CONT-UNEXPECTED", "unexpected CONTINUATION frame")
            else ()
    in
      if ftype = ftData then
        let
          val () = if sid = 0 then connError (c, errProtocolError, "H2-DATA-SID0", "DATA frame on stream 0") else ()
          val data = stripPadding (c, flags, payload)
          val endS = flags mod 2 = 1
          val () = if Word8Vector.length data = 0 andalso not endS then checkControlFlood c else ()
          (* Enforce & replenish connection flow-control window (RFC 9113 s.6.9) *)
          val () =
            if plen > 0 then
              (#connRecvWindow c := !(#connRecvWindow c) - plen;
               if !(#connRecvWindow c) < 0 then
                 connError (c, errFlowControlError, "H2-CONN-FC", "peer exceeded connection receive flow-control window")
               else if !(#connRecvWindow c) < localConnWindow div 2 then
                 let val inc = localConnWindow - !(#connRecvWindow c)
                 in #connRecvWindow c := localConnWindow; pushWindowUpdate (#outBuf c, 0, inc) end
               else ())
            else ()
        in
          case findStream (c, sid) of
            NONE =>
              if isIdleStream (c, sid) then
                connError (c, errProtocolError, "H2-DATA-IDLE", "DATA frame on idle stream")
              else
                connError (c, errStreamClosed, "H2-DATA-NOSTREAM", "DATA frame on closed stream")
          | SOME s =>
              let
                val () =
                  if !(#remoteClosed s) then connError (c, errStreamClosed, "H2-DATA-CLOSED", "DATA on half-closed remote stream")
                  else if not (!(#headersSeen s)) then connError (c, errProtocolError, "H2-DATA-NOHDR", "DATA received before initial HEADERS")
                  else ()
                val () =
                  if plen > 0 then
                    (#recvWindow s := !(#recvWindow s) - plen;
                     if !(#recvWindow s) < 0 then
                       connError (c, errFlowControlError, "H2-STREAM-FC", "peer exceeded stream receive flow-control window")
                     else if not endS andalso !(#recvWindow s) < localStreamWindow div 2 then
                       let val inc = localStreamWindow - !(#recvWindow s)
                       in #recvWindow s := localStreamWindow; pushWindowUpdate (#outBuf c, sid, inc) end
                     else ())
                  else ()
                val newBody = IntInf.+ (!(#recvBodyBytes s), IntInf.fromInt (Word8Vector.length data))
                val () =
                  if IntInf.> (newBody, IntInf.fromInt (#maxBodyBytes (#limits c))) then
                    connError (c, errEnhanceYourCalm, "H2-BODY-LIMIT", "HTTP/2 stream body exceeds maxBodyBytes")
                  else #recvBodyBytes s := newBody
                val () =
                  case !(#expectedContentLen s) of
                    SOME exp =>
                      if IntInf.> (newBody, exp) orelse (endS andalso newBody <> exp) then
                        connError (c, errProtocolError, "H2-CL-MISMATCH", "HTTP/2 DATA length disagrees with Content-Length")
                      else ()
                  | NONE => ()
                val () = if endS then #remoteClosed s := true else ()
              in
                emit (DataChunk {streamId = sid, data = data, endStream = endS});
                pruneIfClosed (c, s)
              end
        end
      else if ftype = ftHeaders then
        let
          val () = if sid = 0 then connError (c, errProtocolError, "H2-HDR-SID0", "HEADERS on stream 0") else ()
          val unpad = stripPadding (c, flags, payload)
          val hasPrio = (flags div flPriority) mod 2 = 1
          val frag =
            if hasPrio then
              if Word8Vector.length unpad < 5 then connError (c, errFrameSizeError, "H2-HDR-PRIO", "truncated HEADERS priority")
              else
                let val depSid = Word32.toInt (Word32.andb (Binary.getU32BE (unpad, 0), 0wx7FFFFFFF))
                in
                  if depSid = sid then
                    connError (c, errProtocolError, "H2-PRIO-SELF", "HEADERS priority stream depends on itself")
                  else Word8VectorSlice.vector (Word8VectorSlice.slice (unpad, 5, NONE))
                end
            else unpad
          val endS = flags mod 2 = 1
          val endH = (flags div flEndHeaders) mod 2 = 1
        in
          if endH then
            let
              val pairs =
                HttpHpack.decode (#hpackDec c, frag)
                handle HttpError.Error {kind = HttpError.LimitExceeded, code, message} =>
                  (sendGoAway (c, errEnhanceYourCalm, message); HttpError.fail (HttpError.LimitExceeded, code, message))
                | HttpError.Error {message, ...} =>
                  connError (c, errCompressionError, "H2-HPACK", message)
            in validateAndDispatchHeaders (c, sid, endS, pairs, emit) end
          else
            let val b = ByteBuf.new (Word8Vector.length frag + 256)
            in
              if Word8Vector.length frag > #maxHeaderBytes (#limits c) then
                connError (c, errEnhanceYourCalm, "H2-HDR-BOMB", "HEADERS fragment exceeds maxHeaderBytes")
              else (ByteBuf.pushBytes (b, frag); #cont c := SOME {streamId = sid, endStream = endS, contCount = ref 0, buf = b})
            end
        end
      else if ftype = ftContinuation then
        (case !(#cont c) of
           NONE => ()
         | SOME cs =>
             let
               val () = checkControlFlood c
               val () = #contCount cs := !(#contCount cs) + 1
               val () =
                 if !(#contCount cs) > maxContFramesPerBlock then
                   connError (c, errEnhanceYourCalm, "H2-CONT-FLOOD", "excessive CONTINUATION frames in header block")
                 else if ByteBuf.length (#buf cs) + plen > #maxHeaderBytes (#limits c) then
                   connError (c, errEnhanceYourCalm, "H2-CONT-BOMB", "CONTINUATION header block exceeds maxHeaderBytes")
                 else ByteBuf.pushBytes (#buf cs, payload)
               val endH = (flags div flEndHeaders) mod 2 = 1
             in
               if endH then
                 let
                   val block = ByteBuf.toVector (#buf cs)
                   val () = #cont c := NONE
                   val pairs =
                     HttpHpack.decode (#hpackDec c, block)
                     handle HttpError.Error {kind = HttpError.LimitExceeded, code, message} =>
                       (sendGoAway (c, errEnhanceYourCalm, message); HttpError.fail (HttpError.LimitExceeded, code, message))
                     | HttpError.Error {message, ...} =>
                       connError (c, errCompressionError, "H2-HPACK", message)
                 in validateAndDispatchHeaders (c, #streamId cs, #endStream cs, pairs, emit) end
               else ()
             end)
      else if ftype = ftPriority then
        let
          val () =
            if sid = 0 then connError (c, errProtocolError, "H2-PRIO-SID0", "PRIORITY frame on stream 0")
            else if plen <> 5 then connError (c, errFrameSizeError, "H2-PRIO", "invalid PRIORITY frame length")
            else ()
          val depSid = Word32.toInt (Word32.andb (Binary.getU32BE (payload, 0), 0wx7FFFFFFF))
          val () =
            if depSid = sid then connError (c, errProtocolError, "H2-PRIO-SELF", "PRIORITY frame stream depends on itself")
            else ()
        in checkControlFlood c end
      else if ftype = ftRstStream then
        let
          val () =
            if sid = 0 then connError (c, errProtocolError, "H2-RST-SID0", "RST_STREAM on stream 0")
            else if plen <> 4 then connError (c, errFrameSizeError, "H2-RST", "invalid RST_STREAM length")
            else ()
          val streamOpt = findStream (c, sid)
          val () =
            if not (isSome streamOpt) andalso isIdleStream (c, sid) then
              connError (c, errProtocolError, "H2-RST-IDLE", "RST_STREAM received on idle stream")
            else ()
          (* CVE-2023-44487 Rapid Reset Defense! *)
          val () = #rapidResetCount c := !(#rapidResetCount c) + 1
          val () =
            if !(#rapidResetCount c) > #maxH2RapidResets (#limits c) then
              connError (c, errEnhanceYourCalm, "H2-RAPID-RESET", "HTTP/2 Rapid Reset flood detected (CVE-2023-44487)")
            else ()
          val ec = Word32.toLargeInt (Binary.getU32BE (payload, 0))
          val () =
            case streamOpt of
              SOME s =>
                (#remoteClosed s := true; #localClosed s := true;
                 #pendingHead s := NONE; #pendingData s := Queue.empty;
                 pruneIfClosed (c, s))
            | NONE => ()
        in emit (StreamReset {streamId = sid, errorCode = ec}) end
      else if ftype = ftSettings then
        let
          val () = if sid <> 0 then connError (c, errProtocolError, "H2-SET-SID", "SETTINGS on non-zero stream") else ()
          val isAck = flags mod 2 = 1
          val () = checkControlFlood c
        in
          if isAck then
            (if plen <> 0 then connError (c, errFrameSizeError, "H2-SET-ACK", "non-empty SETTINGS ACK") else ();
             emit SettingsAck)
          else if plen mod 6 <> 0 then
            connError (c, errFrameSizeError, "H2-SET-LEN", "SETTINGS length not multiple of 6")
          else
            let
              val () = #peerSettingsSeen c := true
              fun parseSet off =
                if off >= plen then ()
                else
                  let
                    val id = Binary.getU16BE (payload, off)
                    val v = Binary.getU32BE (payload, off + 2)
                    val vInf = Word32.toLargeInt v
                  in
                    (case id of
                       0x1 =>
                         let val cap = IntInf.toInt (IntInf.min (vInf, IntInf.fromInt (#maxHpackTableSize (#limits c))))
                         in HttpHpack.setEncoderMaxTableSize (#hpackEnc c, cap) end
                     | 0x2 =>
                         if v <> 0w0 andalso v <> 0w1 then
                           connError (c, errProtocolError, "H2-SET-PUSH", "invalid ENABLE_PUSH")
                         else if #isClient c andalso v = 0w1 then
                           connError (c, errProtocolError, "H2-SET-PUSH-SRV", "server must not send ENABLE_PUSH=1")
                         else ()
                     | 0x3 =>
                         #peerMaxConcStreams c := IntInf.toInt (IntInf.min (vInf, IntInf.fromInt 1000000))
                     | 0x4 =>
                         if Word32.> (v, 0wx7FFFFFFF) then
                           connError (c, errFlowControlError, "H2-SET-WIN", "INITIAL_WINDOW_SIZE > 2^31-1")
                         else
                           let
                             val newInit = IntInf.toInt vInf
                             val delta = IntInf.- (vInf, IntInf.fromInt (!(#peerInitStreamWin c)))
                             val () = List.app (fn s =>
                               let val nw = IntInf.+ (IntInf.fromInt (!(#sendWindow s)), delta)
                               in
                                 if IntInf.> (nw, maxWindowInf) then
                                   connError (c, errFlowControlError, "H2-SET-WIN-OVF", "SETTINGS_INITIAL_WINDOW_SIZE overflows stream window")
                                 else ()
                               end) (!(#streams c))
                           in
                             #peerInitStreamWin c := newInit;
                             List.app (fn s =>
                               #sendWindow s := IntInf.toInt (IntInf.+ (IntInf.fromInt (!(#sendWindow s)), delta))) (!(#streams c))
                           end
                     | 0x5 =>
                         if Word32.< (v, 0w16384) orelse Word32.> (v, 0w16777215) then
                           connError (c, errProtocolError, "H2-SET-MFS", "MAX_FRAME_SIZE out of range")
                         else #peerMaxFrameSize c := IntInf.toInt vInf
                     | 0x8 =>
                         if v = 0w1 then #peerExtendedConnect c := true
                         else if v = 0w0 then #peerExtendedConnect c := false
                         else connError (c, errProtocolError, "H2-SET-EXTCON", "invalid ENABLE_CONNECT_PROTOCOL")
                     | _ => ());
                    parseSet (off + 6)
                  end
              val () = parseSet 0
              val () = pushFrame (#outBuf c, ftSettings, flAck, 0, Word8Vector.fromList [])
              val () = flushAllStreams c
            in () end
        end
      else if ftype = ftPing then
        let
          val () =
            if sid <> 0 then connError (c, errProtocolError, "H2-PING-SID", "PING on non-zero stream")
            else if plen <> 8 then connError (c, errFrameSizeError, "H2-PING", "invalid PING frame length")
            else ()
          val () = checkControlFlood c
        in
          if flags mod 2 = 1 then emit (PingAck payload)
          else pushFrame (#outBuf c, ftPing, flAck, 0, payload)
        end
      else if ftype = ftGoAway then
        let
          val () =
            if sid <> 0 then connError (c, errProtocolError, "H2-GOAWAY-SID", "GOAWAY on non-zero stream")
            else if plen < 8 then connError (c, errFrameSizeError, "H2-GOAWAY", "invalid GOAWAY frame length")
            else ()
          val lastSid = Word32.toInt (Word32.andb (Binary.getU32BE (payload, 0), 0wx7FFFFFFF))
          val ec = Word32.toLargeInt (Binary.getU32BE (payload, 4))
          val dbg = Word8VectorSlice.vector (Word8VectorSlice.slice (payload, 8, NONE))
          val () = #closed c := true
        in emit (GoAway {lastStreamId = lastSid, errorCode = ec, debugData = dbg}) end
      else if ftype = ftWindowUpdate then
        let
          val () = if plen <> 4 then connError (c, errFrameSizeError, "H2-WU-LEN", "invalid WINDOW_UPDATE length") else ()
          val inc = Word32.toInt (Word32.andb (Binary.getU32BE (payload, 0), 0wx7FFFFFFF))
          val () = if inc = 0 then connError (c, errProtocolError, "H2-WU-ZERO", "zero WINDOW_UPDATE increment") else ()
          val () = if inc < 64 then checkControlFlood c else ()
        in
          if sid = 0 then
            let val nw = IntInf.+ (IntInf.fromInt (!(#connSendWindow c)), IntInf.fromInt inc)
            in
              if IntInf.> (nw, maxWindowInf) then
                connError (c, errFlowControlError, "H2-WU-OVERFLOW", "connection flow control window overflow")
              else (#connSendWindow c := IntInf.toInt nw; flushAllStreams c)
            end
          else
            case findStream (c, sid) of
              NONE =>
                if isIdleStream (c, sid) then
                  connError (c, errProtocolError, "H2-WU-IDLE", "WINDOW_UPDATE on idle stream")
                else ()
            | SOME s =>
                let val nw = IntInf.+ (IntInf.fromInt (!(#sendWindow s)), IntInf.fromInt inc)
                in
                  if IntInf.> (nw, maxWindowInf) then
                    connError (c, errFlowControlError, "H2-WU-SOVERFLOW", "stream flow control window overflow")
                  else (#sendWindow s := IntInf.toInt nw; flushStreamData (c, s))
                end
        end
      else if ftype = ftPushPromise then
        connError (c, errProtocolError, "H2-PUSH-DISABLED", "PUSH_PROMISE received while SETTINGS_ENABLE_PUSH = 0")
      else
        (* RFC 9113 s.4.1: ignore unknown extension frame types *)
        ()
    end

  fun compactInBuf (c : conn) =
    let
      val total = ByteBuf.length (#inBuf c)
      val off = !(#inPos c)
    in
      if off = 0 then ()
      else if off >= total then (ByteBuf.clear (#inBuf c); #inPos c := 0)
      else if off >= 4096 then
        let val rem = bufSubVector (#inBuf c, off, total - off)
        in ByteBuf.clear (#inBuf c); ByteBuf.pushBytes (#inBuf c, rem); #inPos c := 0 end
      else ()
    end

  fun feed (c : conn, sl : Word8VectorSlice.slice) : event list =
    let
      val () = if Word8VectorSlice.length sl > 0 then ByteBuf.pushSlice (#inBuf c, sl) else ()
      val evsRev = ref ([] : event list)
      fun emit e = evsRev := e :: !evsRev
      fun step () =
        let
          val total = ByteBuf.length (#inBuf c)
          val off = !(#inPos c)
          val avail = total - off
        in
          if not (!(#prefaceDone c)) then
            if avail < 24 then ()
            else
              let val got = bufSubVector (#inBuf c, off, 24)
              in
                if got <> clientPreface then
                  connError (c, errProtocolError, "H2-PREFACE", "invalid HTTP/2 client connection preface")
                else (#prefaceDone c := true; #inPos c := off + 24; step ())
              end
          else if avail < 9 then ()
          else
            let
              val b0 = Word8.toInt (ByteBuf.sub (#inBuf c, off))
              val b1 = Word8.toInt (ByteBuf.sub (#inBuf c, off + 1))
              val b2 = Word8.toInt (ByteBuf.sub (#inBuf c, off + 2))
              val flen = b0 * 65536 + b1 * 256 + b2
            in
              if flen > #maxH2FrameSize (#limits c) then
                connError (c, errFrameSizeError, "H2-FRAME-TOO-BIG", "HTTP/2 frame exceeds SETTINGS_MAX_FRAME_SIZE")
              else if avail < 9 + flen then ()
              else
                let
                  val ftype = Word8.toInt (ByteBuf.sub (#inBuf c, off + 3))
                  val flags = Word8.toInt (ByteBuf.sub (#inBuf c, off + 4))
                  val s0 = Word8.toInt (ByteBuf.sub (#inBuf c, off + 5)) mod 128
                  val s1 = Word8.toInt (ByteBuf.sub (#inBuf c, off + 6))
                  val s2 = Word8.toInt (ByteBuf.sub (#inBuf c, off + 7))
                  val s3 = Word8.toInt (ByteBuf.sub (#inBuf c, off + 8))
                  val sid = ((s0 * 256 + s1) * 256 + s2) * 256 + s3
                  val pay = bufSubVector (#inBuf c, off + 9, flen)
                  val () = #inPos c := off + 9 + flen
                  val () = processFrame (c, ftype, flags, sid, pay, emit)
                in step () end
            end
        end
      val () = step ()
      val () = compactInBuf c
    in List.rev (!evsRev) end

  fun takeOutput (c : conn) : Word8Vector.vector =
    let val v = ByteBuf.toVector (#outBuf c)
    in ByteBuf.clear (#outBuf c); v end

  val toLowerFields : HttpTypes.headers -> HttpHpack.header_field list =
    HttpHeaders.toLowerFields {forbid = HttpHeaders.isForbiddenHopByHop}

  fun openRequest (c : conn, req : HttpTypes.request, {protocol, endStream}) : int =
    let
      val () =
        if !(#closed c) then
          HttpError.fail (HttpError.Closed, "H2-CLOSED", "cannot open HTTP/2 stream on closed connection")
        else ()
      val mStr = HttpTypes.methodToString (#method req)
      val () =
        if not (HttpTypes.isValidFieldName mStr) then
          HttpError.fail (HttpError.InvalidHeader, "H2-METHOD", "invalid HTTP/2 method token")
        else if not (HttpHeaders.isValidH2FieldValue (#target req)) orelse not (HttpHeaders.isValidH2FieldValue (#authority req)) then
          HttpError.fail (HttpError.InvalidHeader, "H2-PSEUDO", "invalid HTTP/2 request pseudo-header")
        else ()
      val sid = !(#nextStreamId c)
      val () = #nextStreamId c := sid + 2
      val s = createStream (c, sid, #method req = HttpTypes.Head)
      val () = if endStream then #localClosed s := true else ()
      val pseudos =
        case (#method req, protocol) of
          (HttpTypes.Connect, NONE) =>
            [ {name = ":method", value = "CONNECT", sensitive = false},
              {name = ":authority", value = #authority req, sensitive = false} ]
        | _ =>
            [ {name = ":method", value = mStr, sensitive = false},
              {name = ":scheme", value = #scheme req, sensitive = false},
              {name = ":authority", value = #authority req, sensitive = false},
              {name = ":path", value = #target req, sensitive = false} ]
            @ (case protocol of SOME p => [{name = ":protocol", value = p, sensitive = false}] | NONE => [])
      val fields = pseudos @ toLowerFields (#headers req)
      val block = HttpHpack.encode (#hpackEnc c, fields)
      val () = pushHeaderBlock (c, sid, block, endStream)
    in sid end

  fun sendResponseHead (c : conn, sid : int, resp : HttpTypes.response, {endStream}) =
    let
      val s = case findStream (c, sid) of SOME st => st | NONE => createStream (c, sid, false)
      val () = if endStream then #localClosed s := true else ()
      val fields = {name = ":status", value = Int.toString (#status resp), sensitive = false} :: toLowerFields (#headers resp)
      val block = HttpHpack.encode (#hpackEnc c, fields)
      val () = pushHeaderBlock (c, sid, block, endStream)
    in pruneIfClosed (c, s) end

  fun sendData (c : conn, sid : int, data : Word8Vector.vector, {endStream}) =
    case findStream (c, sid) of
      NONE => ()
    | SOME s => (#pendingData s := Queue.enqueue (!(#pendingData s), (data, endStream)); flushStreamData (c, s))

  fun sendTrailers (c : conn, sid : int, trailers : HttpTypes.headers) =
    let
      val block = HttpHpack.encode (#hpackEnc c, toLowerFields trailers)
    in
      pushHeaderBlock (c, sid, block, true);
      case findStream (c, sid) of SOME s => (#localClosed s := true; pruneIfClosed (c, s)) | NONE => ()
    end

  fun resetStream (c : conn, sid : int, errorCode : IntInf.int) =
    let val b = ByteBuf.new 4
    in
      ByteBuf.pushU32BE (b, Word32.fromLargeInt errorCode);
      pushFrame (#outBuf c, ftRstStream, 0, sid, ByteBuf.toVector b);
      case findStream (c, sid) of
        SOME s => (#localClosed s := true; #remoteClosed s := true; #pendingHead s := NONE; #pendingData s := Queue.empty; pruneIfClosed (c, s))
      | NONE => ()
    end

  fun sendPing (c : conn, opaque8 : Word8Vector.vector) =
    if Word8Vector.length opaque8 <> 8 then
      HttpError.fail (HttpError.ProtocolError, "H2-PING-LEN", "HTTP/2 PING payload must be exactly 8 bytes")
    else pushFrame (#outBuf c, ftPing, 0, 0, opaque8)

  fun peerSupportsExtendedConnect (c : conn) = !(#peerExtendedConnect c)
  fun isClosed (c : conn) = !(#closed c)
end
