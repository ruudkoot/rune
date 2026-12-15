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
    headersSeen : bool ref,
    expectedContentLen : IntInf.int option ref,
    recvBodyBytes : IntInf.int ref,
    remoteClosed : bool ref,
    localClosed : bool ref,
    sendWindow : int ref,
    recvWindow : int ref,
    pendingData : (Word8Vector.vector * bool) list ref
  }

  type cont_state = {
    streamId : int,
    endStream : bool,
    buf : ByteBuf.t
  }

  type conn = {
    isClient : bool,
    limits : HttpLimits.limits,
    prefaceDone : bool ref,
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

  val defaultInitWindow = 65535
  val localConnWindow = 1048576
  val localStreamWindow = 262144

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

  fun findStream (c : conn, sid : int) : stream_info option =
    List.find (fn s => #id s = sid) (!(#streams c))

  fun createStream (c : conn, sid : int) : stream_info =
    let
      val s : stream_info = {
        id = sid,
        headersSeen = ref false,
        expectedContentLen = ref NONE,
        recvBodyBytes = ref (IntInf.fromInt 0),
        remoteClosed = ref false,
        localClosed = ref false,
        sendWindow = ref (!(#peerInitStreamWin c)),
        recvWindow = ref localStreamWindow,
        pendingData = ref []
      }
    in #streams c := s :: !(#streams c); s end

  fun flushStreamData (c : conn, s : stream_info) : unit =
    let
      fun lp () =
        case !(#pendingData s) of
          [] => ()
        | (chunk, endS) :: rest =>
            let
              val cl = Word8Vector.length chunk
              val maxF = !(#peerMaxFrameSize c)
            in
              if cl = 0 then
                (#pendingData s := rest;
                 if endS then (pushFrame (#outBuf c, ftData, flEndStream, #id s, chunk); #localClosed s := true) else ();
                 lp ())
              else
                let val avail = Int.min (!(#connSendWindow c), !(#sendWindow s))
                in
                  if avail <= 0 then ()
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
                        (#pendingData s := rest; if finNow then #localClosed s := true else (); lp ())
                      else
                        (#pendingData s := (rem, endS) :: rest; lp ())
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

  (* ---- RFC 9113 Section 8.1.2 / 8.3 Header Block Validation ---- *)

  fun isAllLower (s : string) : bool =
    CharVector.all (fn ch => ch < #"A" orelse ch > #"Z") s

  fun isForbiddenH2Header (k : string, v : string) : bool =
    k = "connection" orelse k = "keep-alive" orelse k = "proxy-connection"
    orelse k = "transfer-encoding" orelse k = "upgrade"
    orelse (k = "te" andalso String.map Char.toLower v <> "trailers")

  fun validateAndDispatchHeaders (c : conn, sid : int, endStream : bool, rawPairs : (string * string) list,
                                  emit : event -> unit) : unit =
    let
      val s =
        case findStream (c, sid) of
          SOME st => st
        | NONE =>
            let
              val active = length (List.filter (fn st => not (!(#remoteClosed st) andalso !(#localClosed st))) (!(#streams c)))
            in
              if active >= #maxH2ConcurrentStreams (#limits c) then
                (pushFrame (#outBuf c, ftRstStream, 0, sid, let val b = ByteBuf.new 4 in ByteBuf.pushU32BE (b, Word32.fromLargeInt errRefusedStream); ByteBuf.toVector b end);
                 createStream (c, sid))
              else createStream (c, sid)
            end
      val isTrailer = !(#headersSeen s)
      val pseudoDone = ref isTrailer
      val methodOpt = ref (NONE : string option)
      val schemeOpt = ref (NONE : string option)
      val authOpt = ref (NONE : string option)
      val pathOpt = ref (NONE : string option)
      val protoOpt = ref (NONE : string option)
      val statusOpt = ref (NONE : string option)
      val regRev = ref ([] : (string * string) list)
      val () = List.app (fn (k, v) =>
        let
          val () =
            if String.size k = 0 orelse not (isAllLower k) then
              connError (c, errProtocolError, "H2-UPPER-HDR", "uppercase or empty HTTP/2 header name: " ^ k)
            else if not (HttpTypes.isValidFieldValue v) then
              connError (c, errProtocolError, "H2-BAD-VAL", "illegal HTTP/2 header value for " ^ k)
            else ()
        in
          if String.sub (k, 0) = #":" then
            if !pseudoDone then
              connError (c, errProtocolError, "H2-PSEUDO-ORDER", "pseudo-header after regular header or in trailers")
            else if k = ":method" andalso not (#isClient c) then
              (if isSome (!methodOpt) then connError (c, errProtocolError, "H2-DUP-PSEUDO", "duplicate :method") else methodOpt := SOME v)
            else if k = ":scheme" andalso not (#isClient c) then
              (if isSome (!schemeOpt) then connError (c, errProtocolError, "H2-DUP-PSEUDO", "duplicate :scheme") else schemeOpt := SOME v)
            else if k = ":authority" andalso not (#isClient c) then
              (if isSome (!authOpt) then connError (c, errProtocolError, "H2-DUP-PSEUDO", "duplicate :authority") else authOpt := SOME v)
            else if k = ":path" andalso not (#isClient c) then
              (if isSome (!pathOpt) then connError (c, errProtocolError, "H2-DUP-PSEUDO", "duplicate :path") else pathOpt := SOME v)
            else if k = ":protocol" andalso not (#isClient c) then
              (if isSome (!protoOpt) then connError (c, errProtocolError, "H2-DUP-PSEUDO", "duplicate :protocol") else protoOpt := SOME v)
            else if k = ":status" andalso #isClient c then
              (if isSome (!statusOpt) then connError (c, errProtocolError, "H2-DUP-PSEUDO", "duplicate :status") else statusOpt := SOME v)
            else
              connError (c, errProtocolError, "H2-UNKNOWN-PSEUDO", "invalid pseudo-header: " ^ k)
          else
            (pseudoDone := true;
             if not (HttpTypes.isValidFieldName k) orelse isForbiddenH2Header (k, v) then
               connError (c, errProtocolError, "H2-FORBIDDEN-HDR", "forbidden HTTP/2 header: " ^ k)
             else regRev := (k, v) :: !regRev)
        end) rawPairs
      val hdrs = HttpTypes.headersFromList (List.rev (!regRev))
      val () = if endStream then #remoteClosed s := true else ()
    in
      if isTrailer then
        (if not endStream then connError (c, errProtocolError, "H2-TRAILER-NO-ES", "HTTP/2 trailers must set END_STREAM")
         else emit (Trailers {streamId = sid, headers = hdrs}))
      else
        let
          val () = #headersSeen s := true
          (* Validate Content-Length if present *)
          val () =
            case HttpTypes.getAllHeaders (hdrs, "content-length") of
              [] => ()
            | cl :: rest =>
                (if not (List.all (fn x => x = cl) rest) then
                   connError (c, errProtocolError, "H2-DUP-CL", "conflicting Content-Length in HTTP/2")
                 else
                   case IntInf.fromString cl of
                     SOME n => if IntInf.< (n, IntInf.fromInt 0) then connError (c, errProtocolError, "H2-NEG-CL", "negative Content-Length")
                               else #expectedContentLen s := SOME n
                   | NONE => connError (c, errProtocolError, "H2-BAD-CL", "invalid Content-Length"))
        in
          if #isClient c then
            case !statusOpt of
              NONE => connError (c, errProtocolError, "H2-NO-STATUS", "HTTP/2 response missing :status")
            | SOME stStr =>
                (case Int.fromString stStr of
                   SOME st =>
                     if st >= 100 andalso st <= 599 then
                       emit (ResponseHead {streamId = sid, status = st, headers = hdrs, endStream = endStream})
                     else connError (c, errProtocolError, "H2-BAD-STATUS", "HTTP/2 :status out of range")
                 | NONE => connError (c, errProtocolError, "H2-BAD-STATUS", "non-numeric :status"))
          else
            case (!methodOpt, !schemeOpt, !pathOpt) of
              (SOME mStr, SOME sch, SOME path) =>
                if path = "" then connError (c, errProtocolError, "H2-EMPTY-PATH", "empty :path pseudo-header")
                else
                  let
                    val m = HttpTypes.methodFromString mStr
                    val auth = Option.getOpt (!authOpt, Option.getOpt (HttpTypes.getHeader (hdrs, "host"), ""))
                  in
                    emit (RequestHead {
                      streamId = sid, method = m, scheme = sch, authority = auth,
                      target = path, protocol = !protoOpt, headers = hdrs, endStream = endStream
                    })
                  end
            | (SOME "CONNECT", NONE, NONE) =>
                let val auth = Option.getOpt (!authOpt, "")
                in
                  if auth = "" then connError (c, errProtocolError, "H2-CONNECT-AUTH", "CONNECT missing :authority")
                  else
                    emit (RequestHead {
                      streamId = sid, method = HttpTypes.Connect, scheme = "", authority = auth,
                      target = auth, protocol = NONE, headers = hdrs, endStream = endStream
                    })
                end
            | _ => connError (c, errProtocolError, "H2-MISSING-PSEUDO", "HTTP/2 request missing required pseudo-headers")
        end
    end

  fun checkControlFlood (c : conn) =
    (#controlFrameCount c := !(#controlFrameCount c) + 1;
     if !(#controlFrameCount c) > #maxH2ControlFrames (#limits c) then
       connError (c, errEnhanceYourCalm, "H2-CTRL-FLOOD", "HTTP/2 control frame flood limit exceeded")
     else ())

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
          (* Replenish connection flow-control window *)
          val () =
            if plen > 0 then
              (#connRecvWindow c := !(#connRecvWindow c) - plen;
               if !(#connRecvWindow c) < localConnWindow div 2 then
                 let val inc = localConnWindow - !(#connRecvWindow c)
                 in #connRecvWindow c := localConnWindow; pushWindowUpdate (#outBuf c, 0, inc) end
               else ())
            else ()
        in
          case findStream (c, sid) of
            NONE => connError (c, errStreamClosed, "H2-DATA-NOSTREAM", "DATA frame on unknown stream")
          | SOME s =>
              let
                val () =
                  if !(#remoteClosed s) then connError (c, errStreamClosed, "H2-DATA-CLOSED", "DATA on half-closed remote stream")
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
                val () =
                  if plen > 0 andalso not endS then
                    (#recvWindow s := !(#recvWindow s) - plen;
                     if !(#recvWindow s) < localStreamWindow div 2 then
                       let val inc = localStreamWindow - !(#recvWindow s)
                       in #recvWindow s := localStreamWindow; pushWindowUpdate (#outBuf c, sid, inc) end
                     else ())
                  else ()
                val () = if endS then #remoteClosed s := true else ()
              in emit (DataChunk {streamId = sid, data = data, endStream = endS}) end
        end
      else if ftype = ftHeaders then
        let
          val () = if sid = 0 then connError (c, errProtocolError, "H2-HDR-SID0", "HEADERS on stream 0") else ()
          val () = if sid > !(#lastPeerStreamId c) andalso (if #isClient c then sid mod 2 = 0 else sid mod 2 = 1) then
                     #lastPeerStreamId c := sid else ()
          val unpad = stripPadding (c, flags, payload)
          val hasPrio = (flags div flPriority) mod 2 = 1
          val frag =
            if hasPrio then
              if Word8Vector.length unpad < 5 then connError (c, errFrameSizeError, "H2-HDR-PRIO", "truncated HEADERS priority")
              else Word8VectorSlice.vector (Word8VectorSlice.slice (unpad, 5, NONE))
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
              else (ByteBuf.pushBytes (b, frag); #cont c := SOME {streamId = sid, endStream = endS, buf = b})
            end
        end
      else if ftype = ftContinuation then
        (case !(#cont c) of
           NONE => ()
         | SOME cs =>
             let
               val () = checkControlFlood c
               val () =
                 if ByteBuf.length (#buf cs) + plen > #maxHeaderBytes (#limits c) then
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
        (if sid = 0 orelse plen <> 5 then connError (c, errFrameSizeError, "H2-PRIO", "invalid PRIORITY frame") else ();
         checkControlFlood c)
      else if ftype = ftRstStream then
        let
          val () = if sid = 0 orelse plen <> 4 then connError (c, errFrameSizeError, "H2-RST", "invalid RST_STREAM") else ()
          (* CVE-2023-44487 Rapid Reset Defense! *)
          val () = #rapidResetCount c := !(#rapidResetCount c) + 1
          val () =
            if !(#rapidResetCount c) > #maxH2RapidResets (#limits c) then
              connError (c, errEnhanceYourCalm, "H2-RAPID-RESET", "HTTP/2 Rapid Reset flood detected (CVE-2023-44487)")
            else ()
          val ec = Word32.toLargeInt (Binary.getU32BE (payload, 0))
          val () =
            case findStream (c, sid) of
              SOME s => (#remoteClosed s := true; #localClosed s := true; #pendingData s := [])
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
              fun parseSet off =
                if off >= plen then ()
                else
                  let
                    val id = Binary.getU16BE (payload, off)
                    val v = Binary.getU32BE (payload, off + 2)
                    val vi = Word32.toInt v
                  in
                    (case id of
                       0x1 => HttpHpack.setEncoderMaxTableSize (#hpackEnc c, Int.min (vi, #maxHpackTableSize (#limits c)))
                     | 0x2 => if v <> 0w0 andalso v <> 0w1 then connError (c, errProtocolError, "H2-SET-PUSH", "invalid ENABLE_PUSH") else ()
                     | 0x3 => #peerMaxConcStreams c := vi
                     | 0x4 =>
                         if Word32.> (v, 0wx7FFFFFFF) then connError (c, errFlowControlError, "H2-SET-WIN", "INITIAL_WINDOW_SIZE > 2^31-1")
                         else
                           let val delta = vi - !(#peerInitStreamWin c)
                           in
                             #peerInitStreamWin c := vi;
                             List.app (fn s => #sendWindow s := !(#sendWindow s) + delta) (!(#streams c))
                           end
                     | 0x5 =>
                         if vi < 16384 orelse vi > 16777215 then connError (c, errProtocolError, "H2-SET-MFS", "MAX_FRAME_SIZE out of range")
                         else #peerMaxFrameSize c := vi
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
          val () = if sid <> 0 orelse plen <> 8 then connError (c, errFrameSizeError, "H2-PING", "invalid PING frame") else ()
          val () = checkControlFlood c
        in
          if flags mod 2 = 1 then emit (PingAck payload)
          else pushFrame (#outBuf c, ftPing, flAck, 0, payload)
        end
      else if ftype = ftGoAway then
        let
          val () = if sid <> 0 orelse plen < 8 then connError (c, errFrameSizeError, "H2-GOAWAY", "invalid GOAWAY frame") else ()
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
        in
          if sid = 0 then
            let
              val nw = IntInf.+ (IntInf.fromInt (!(#connSendWindow c)), IntInf.fromInt inc)
            in
              if IntInf.> (nw, IntInf.fromInt 2147483647) then
                connError (c, errFlowControlError, "H2-WU-OVERFLOW", "connection flow control window overflow")
              else (#connSendWindow c := IntInf.toInt nw; flushAllStreams c)
            end
          else
            case findStream (c, sid) of
              NONE => ()
            | SOME s =>
                let val nw = IntInf.+ (IntInf.fromInt (!(#sendWindow s)), IntInf.fromInt inc)
                in
                  if IntInf.> (nw, IntInf.fromInt 2147483647) then
                    connError (c, errFlowControlError, "H2-WU-SOVERFLOW", "stream flow control window overflow")
                  else (#sendWindow s := IntInf.toInt nw; flushStreamData (c, s))
                end
        end
      else if ftype = ftPushPromise then
        connError (c, errProtocolError, "H2-PUSH-DISABLED", "PUSH_PROMISE received while SETTINGS_ENABLE_PUSH = 0")
      else
        (* RFC 9113 §4.1: ignore unknown extension frame types *)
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
        let val v = ByteBuf.toVector (#inBuf c)
        in ByteBuf.clear (#inBuf c); ByteBuf.pushSlice (#inBuf c, Word8VectorSlice.slice (v, off, NONE)); #inPos c := 0 end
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
              let
                val v = ByteBuf.toVector (#inBuf c)
                val got = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME 24))
              in
                if got <> clientPreface then
                  connError (c, errProtocolError, "H2-PREFACE", "invalid HTTP/2 client connection preface")
                else (#prefaceDone c := true; #inPos c := off + 24; step ())
              end
          else if avail < 9 then ()
          else
            let
              val v = ByteBuf.toVector (#inBuf c)
              val flen = Word8.toInt (Word8Vector.sub (v, off)) * 65536
                         + Word8.toInt (Word8Vector.sub (v, off + 1)) * 256
                         + Word8.toInt (Word8Vector.sub (v, off + 2))
            in
              if flen > #maxH2FrameSize (#limits c) then
                connError (c, errFrameSizeError, "H2-FRAME-TOO-BIG", "HTTP/2 frame exceeds SETTINGS_MAX_FRAME_SIZE")
              else if avail < 9 + flen then ()
              else
                let
                  val ftype = Word8.toInt (Word8Vector.sub (v, off + 3))
                  val flags = Word8.toInt (Word8Vector.sub (v, off + 4))
                  val sid = Word32.toInt (Word32.andb (Binary.getU32BE (v, off + 5), 0wx7FFFFFFF))
                  val pay = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off + 9, SOME flen))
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

  fun toLowerFields (hdrs : HttpTypes.headers) : HttpHpack.header_field list =
    List.mapPartial (fn (k, v) =>
      let val lk = String.map Char.toLower k
      in
        if lk = "host" orelse isForbiddenH2Header (lk, v) then NONE
        else SOME {name = lk, value = v, sensitive = false}
      end) (HttpTypes.headersToList hdrs)

  fun openRequest (c : conn, req : HttpTypes.request, {protocol, endStream}) : int =
    let
      val sid = !(#nextStreamId c)
      val () = #nextStreamId c := sid + 2
      val s = createStream (c, sid)
      val () = if endStream then #localClosed s := true else ()
      val pseudos =
        [ {name = ":method", value = HttpTypes.methodToString (#method req), sensitive = false},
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
      val s = case findStream (c, sid) of SOME st => st | NONE => createStream (c, sid)
      val () = if endStream then #localClosed s := true else ()
      val fields = {name = ":status", value = Int.toString (#status resp), sensitive = false} :: toLowerFields (#headers resp)
      val block = HttpHpack.encode (#hpackEnc c, fields)
    in pushHeaderBlock (c, sid, block, endStream) end

  fun sendData (c : conn, sid : int, data : Word8Vector.vector, {endStream}) =
    case findStream (c, sid) of
      NONE => ()
    | SOME s => (#pendingData s := !(#pendingData s) @ [(data, endStream)]; flushStreamData (c, s))

  fun sendTrailers (c : conn, sid : int, trailers : HttpTypes.headers) =
    let
      val block = HttpHpack.encode (#hpackEnc c, toLowerFields trailers)
    in
      pushHeaderBlock (c, sid, block, true);
      case findStream (c, sid) of SOME s => #localClosed s := true | NONE => ()
    end

  fun resetStream (c : conn, sid : int, errorCode : IntInf.int) =
    let val b = ByteBuf.new 4
    in
      ByteBuf.pushU32BE (b, Word32.fromLargeInt errorCode);
      pushFrame (#outBuf c, ftRstStream, 0, sid, ByteBuf.toVector b);
      case findStream (c, sid) of SOME s => (#localClosed s := true; #remoteClosed s := true; #pendingData s := []) | NONE => ()
    end

  fun sendPing (c : conn, opaque8 : Word8Vector.vector) =
    pushFrame (#outBuf c, ftPing, 0, 0, opaque8)

  fun peerSupportsExtendedConnect (c : conn) = !(#peerExtendedConnect c)
  fun isClosed (c : conn) = !(#closed c)
end
