(* Http3: Pure sans-I/O RFC 9114 HTTP/3 protocol engine over QuicConn
   (docs/plans/lib/http.md, M7).

   Implements: HTTP3 *)
structure Http3 :> HTTP3 =
struct
  val errNoError                  = IntInf.fromInt 0x100
  val errGeneralProtocolError     = IntInf.fromInt 0x101
  val errInternalError            = IntInf.fromInt 0x102
  val errStreamCreationError      = IntInf.fromInt 0x103
  val errClosedCriticalStream     = IntInf.fromInt 0x104
  val errFrameUnexpected          = IntInf.fromInt 0x105
  val errFrameError               = IntInf.fromInt 0x106
  val errExcessiveLoad            = IntInf.fromInt 0x107
  val errIdError                  = IntInf.fromInt 0x108
  val errSettingsError            = IntInf.fromInt 0x109
  val errMissingSettings          = IntInf.fromInt 0x10a
  val errRequestRejected          = IntInf.fromInt 0x10b
  val errRequestCancelled         = IntInf.fromInt 0x10c
  val errRequestIncomplete        = IntInf.fromInt 0x10d
  val errMessageError             = IntInf.fromInt 0x10e
  val errConnectError             = IntInf.fromInt 0x10f
  val errVersionFallback          = IntInf.fromInt 0x110
  val errQpackDecompressionFailed = IntInf.fromInt 0x200

  datatype event =
      RequestHead of {
        streamId : QuicTypes.stream_id,
        method : HttpTypes.method,
        scheme : string,
        authority : string,
        target : string,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | ResponseHead of {
        streamId : QuicTypes.stream_id,
        status : HttpTypes.status,
        headers : HttpTypes.headers,
        endStream : bool
      }
    | DataChunk of {streamId : QuicTypes.stream_id, data : Word8Vector.vector, endStream : bool}
    | Trailers of {streamId : QuicTypes.stream_id, headers : HttpTypes.headers}
    | StreamReset of {streamId : QuicTypes.stream_id, errorCode : IntInf.int}
    | GoAway of {streamId : QuicTypes.stream_id}

  datatype uni_kind = UniUnknown | UniControl | UniQpackEnc | UniQpackDec | UniPush | UniIgnored

  type stream_buf = {
    sid : QuicTypes.stream_id,
    buf : ByteBuf.t,
    pos : int ref,
    uniKind : uni_kind ref,
    isHead : bool ref,
    headersSeen : bool ref,
    trailersSeen : bool ref,
    expectedContentLen : IntInf.int option ref,
    finSeen : bool ref,
    finEmitted : bool ref,
    bodyBytes : IntInf.int ref,
    blockedBlock : (Word8Vector.vector * bool) option ref
  }

  type session = {
    isClient : bool,
    qconn : QuicConn.conn,
    limits : HttpLimits.limits,
    qpackEnc : HttpQpack.encoder,
    qpackDec : HttpQpack.decoder,
    ctrlOpened : bool ref,
    localCtrlSid : QuicTypes.stream_id option ref,
    localQpackEncSid : QuicTypes.stream_id option ref,
    localQpackDecSid : QuicTypes.stream_id option ref,
    peerCtrlSid : QuicTypes.stream_id option ref,
    peerQpackEncSid : QuicTypes.stream_id option ref,
    peerQpackDecSid : QuicTypes.stream_id option ref,
    peerSettingsSeen : bool ref,
    lastPeerGoAway : QuicTypes.stream_id option ref,
    streams : stream_buf list ref
  }

  val i0 = IntInf.fromInt 0
  val i256 = IntInf.fromInt 256
  val ftData        = IntInf.fromInt 0x00
  val ftHeaders     = IntInf.fromInt 0x01
  val ftCancelPush  = IntInf.fromInt 0x03
  val ftSettings    = IntInf.fromInt 0x04
  val ftPushPromise = IntInf.fromInt 0x05
  val ftGoAway      = IntInf.fromInt 0x07
  val ftMaxPushId   = IntInf.fromInt 0x0d

  (* RFC 9114 section 7.2.8: reserved HTTP/2 frame types MUST NOT be used in HTTP/3 *)
  fun isReservedH2FrameType (ft : IntInf.int) : bool =
    ft = IntInf.fromInt 0x02 orelse ft = IntInf.fromInt 0x06
    orelse ft = IntInf.fromInt 0x08 orelse ft = IntInf.fromInt 0x09

  fun bufSubVector (buf : ByteBuf.t, off : int, len : int) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn i => ByteBuf.sub (buf, off + i))

  fun tryReadVarIntBuf (buf : ByteBuf.t, off : int) : (IntInf.int * int) option =
    let val total = ByteBuf.length buf
    in
      if off >= total then NONE
      else
        let
          val b0 = Word8.toInt (ByteBuf.sub (buf, off))
          val tag = b0 div 64
          val len = if tag = 0 then 1 else if tag = 1 then 2 else if tag = 2 then 4 else 8
        in
          if off + len > total then NONE
          else
            let
              fun acc (i, v) =
                if i = len then v
                else acc (i + 1, IntInf.+ (IntInf.* (v, i256), IntInf.fromInt (Word8.toInt (ByteBuf.sub (buf, off + i)))))
            in SOME (acc (1, IntInf.fromInt (b0 mod 64)), off + len) end
        end
    end

  fun makeSession (isClient, qconn, limits : HttpLimits.limits) : session = {
    isClient = isClient,
    qconn = qconn,
    limits = limits,
    qpackEnc = HttpQpack.newEncoder {
      maxTableCapacity = 0,
      maxBlockedStreams = 0,
      useHuffman = true
    },
    qpackDec = HttpQpack.newDecoder limits,
    ctrlOpened = ref false,
    localCtrlSid = ref NONE,
    localQpackEncSid = ref NONE,
    localQpackDecSid = ref NONE,
    peerCtrlSid = ref NONE,
    peerQpackEncSid = ref NONE,
    peerQpackDecSid = ref NONE,
    peerSettingsSeen = ref false,
    lastPeerGoAway = ref NONE,
    streams = ref []
  }

  fun newClient (q, l) = makeSession (true, q, l)
  fun newServer (q, l) = makeSession (false, q, l)

  fun pushH3Frame (ftype : IntInf.int, payload : Word8Vector.vector) : Word8Vector.vector =
    let val b = ByteBuf.new (16 + Word8Vector.length payload)
    in
      QuicTypes.pushVarInt (b, ftype);
      QuicTypes.pushVarInt (b, IntInf.fromInt (Word8Vector.length payload));
      ByteBuf.pushBytes (b, payload);
      ByteBuf.toVector b
    end

  fun ensureControlStreams (sess : session) : unit =
    if !(#ctrlOpened sess) orelse not (QuicConn.isEstablished (#qconn sess)) then ()
    else
      let
        val () = #ctrlOpened sess := true
        val ctrlSid = QuicConn.openUniStream (#qconn sess)
        val encSid = QuicConn.openUniStream (#qconn sess)
        val decSid = QuicConn.openUniStream (#qconn sess)
        val () = #localCtrlSid sess := SOME ctrlSid
        val () = #localQpackEncSid sess := SOME encSid
        val () = #localQpackDecSid sess := SOME decSid
        (* Encode SETTINGS frame: QPACK_MAX_TABLE_CAPACITY (0x01), MAX_FIELD_SECTION_SIZE (0x06), QPACK_BLOCKED_STREAMS (0x07) *)
        val setPay = ByteBuf.new 32
        val () = QuicTypes.pushVarInt (setPay, IntInf.fromInt 0x01)
        val () = QuicTypes.pushVarInt (setPay, IntInf.fromInt (#maxQpackTableSize (#limits sess)))
        val () = QuicTypes.pushVarInt (setPay, IntInf.fromInt 0x06)
        val () = QuicTypes.pushVarInt (setPay, IntInf.fromInt (#maxHeaderBytes (#limits sess)))
        val () = QuicTypes.pushVarInt (setPay, IntInf.fromInt 0x07)
        val () = QuicTypes.pushVarInt (setPay, IntInf.fromInt (#maxQpackBlockedStreams (#limits sess)))
        val ctrlInit = Word8Vector.concat [
          QuicTypes.encodeVarInt (IntInf.fromInt 0x00), (* Control stream type *)
          pushH3Frame (ftSettings, ByteBuf.toVector setPay)
        ]
      in
        QuicConn.writeStream (#qconn sess, ctrlSid, ctrlInit, false);
        QuicConn.writeStream (#qconn sess, encSid, QuicTypes.encodeVarInt (IntInf.fromInt 0x02), false);
        QuicConn.writeStream (#qconn sess, decSid, QuicTypes.encodeVarInt (IntInf.fromInt 0x03), false)
      end

  fun flushQpackStreams (sess : session) =
    (case !(#localQpackEncSid sess) of
       SOME sid =>
         let val v = HttpQpack.takeEncoderStream (#qpackEnc sess)
         in if Word8Vector.length v > 0 then QuicConn.writeStream (#qconn sess, sid, v, false) else () end
     | NONE => ();
     case !(#localQpackDecSid sess) of
       SOME sid =>
         let val v = HttpQpack.takeDecoderStream (#qpackDec sess)
         in if Word8Vector.length v > 0 then QuicConn.writeStream (#qconn sess, sid, v, false) else () end
     | NONE => ())

  fun failConn (sess : session, code : IntInf.int, msg : string) =
    (QuicConn.close (#qconn sess, {isApp = true, errorCode = code, reason = msg});
     HttpError.fail (HttpError.ConnectionError code, "H3-ERR", msg))

  fun getOrCreateBuf (sess : session, sid : QuicTypes.stream_id) : stream_buf =
    case List.find (fn s => #sid s = sid) (!(#streams sess)) of
      SOME s => s
    | NONE =>
        let
          val s : stream_buf = {
            sid = sid, buf = ByteBuf.new 512, pos = ref 0,
            uniKind = ref UniUnknown, isHead = ref false,
            headersSeen = ref false, trailersSeen = ref false,
            expectedContentLen = ref NONE,
            finSeen = ref false, finEmitted = ref false,
            bodyBytes = ref i0, blockedBlock = ref NONE
          }
        in #streams sess := s :: !(#streams sess); s end

  fun removeStream (sess : session, sid : QuicTypes.stream_id) : unit =
    #streams sess := List.filter (fn s => #sid s <> sid) (!(#streams sess))

  fun dispatchDecodedHeaders (sess : session, sb : stream_buf, pairs : (string * string) list, endStream : bool,
                              emit : event -> unit) =
    let
      val isTrailer = !(#headersSeen sb)
      val {methodOpt, schemeOpt, authOpt, pathOpt, statusOpt, headers = hdrs, contentLen, ...} =
        HttpHeaders.decodeBlock {
          isClient = #isClient sess,
          isTrailer = isTrailer,
          pairs = pairs,
          allowProtocol = false,
          onError = fn (code, msg) => failConn (sess, errMessageError, code ^ ": " ^ msg)
        }
    in
      if isTrailer then
        let
          val () = #trailersSeen sb := true
          val () =
            case !(#expectedContentLen sb) of
              SOME exp =>
                if !(#bodyBytes sb) <> exp then
                  failConn (sess, errMessageError, "HTTP/3 body length disagrees with Content-Length before trailers")
                else ()
            | NONE => ()
        in emit (Trailers {streamId = #sid sb, headers = hdrs}) end
      else if #isClient sess then
        case statusOpt of
          SOME stS =>
            (case HttpHeaders.parseStrictStatus stS of
               NONE => failConn (sess, errMessageError, "invalid HTTP/3 :status")
             | SOME st =>
                 if st = 101 then
                   failConn (sess, errMessageError, "HTTP 101 Switching Protocols forbidden in HTTP/3")
                 else if st >= 100 andalso st < 200 then
                   if endStream then
                     failConn (sess, errMessageError, "1xx informational response cannot terminate HTTP/3 stream")
                   else
                     emit (ResponseHead {streamId = #sid sb, status = st, headers = hdrs, endStream = false})
                 else
                   let
                     val () = #headersSeen sb := true
                     val () = case contentLen of SOME n => #expectedContentLen sb := SOME n | NONE => ()
                     val () =
                       if endStream then
                         case contentLen of
                           SOME n =>
                             if n <> i0 andalso not (!(#isHead sb)) andalso st <> 204 andalso st <> 304 then
                               failConn (sess, errMessageError, "HTTP/3 response Content-Length non-zero with FIN")
                             else ()
                         | NONE => ()
                       else ()
                   in emit (ResponseHead {streamId = #sid sb, status = st, headers = hdrs, endStream = endStream}) end)
        | NONE => failConn (sess, errMessageError, "HTTP/3 response missing :status")
      else
        let
          val () = #headersSeen sb := true
          val () = case contentLen of SOME n => #expectedContentLen sb := SOME n | NONE => ()
          val () =
            if endStream then
              case contentLen of
                SOME n =>
                  if n <> i0 then failConn (sess, errMessageError, "HTTP/3 request Content-Length non-zero with FIN")
                  else ()
              | NONE => ()
            else ()
        in
          case (methodOpt, schemeOpt, pathOpt) of
            (SOME "CONNECT", NONE, NONE) =>
              let val auth = Option.getOpt (authOpt, "")
              in
                if auth = "" then failConn (sess, errMessageError, "HTTP/3 CONNECT missing :authority")
                else
                  emit (RequestHead {
                    streamId = #sid sb, method = HttpTypes.Connect, scheme = "", authority = auth,
                    target = auth, headers = hdrs, endStream = endStream
                  })
              end
          | (SOME ms, SOME sch, SOME path) =>
              if ms = "CONNECT" then
                failConn (sess, errMessageError, "HTTP/3 CONNECT must omit :scheme and :path")
              else if not (HttpTypes.isValidFieldName ms) then
                failConn (sess, errMessageError, "HTTP/3 invalid :method token")
              else if not (HttpHeaders.isValidScheme sch) then
                failConn (sess, errMessageError, "HTTP/3 invalid :scheme pseudo-header")
              else if not (HttpHeaders.isValidRequestPath (sch, ms, path)) then
                failConn (sess, errMessageError, "HTTP/3 invalid :path pseudo-header")
              else
                let
                  val m = HttpTypes.methodFromString ms
                  val auth = Option.getOpt (authOpt, Option.getOpt (HttpTypes.getHeader (hdrs, "host"), ""))
                  val lsch = Ascii.toLower sch
                  val () =
                    if (lsch = "http" orelse lsch = "https") andalso auth = "" then
                      failConn (sess, errMessageError, "HTTP/3 http(s) request missing :authority and Host")
                    else ()
                in
                  emit (RequestHead {
                    streamId = #sid sb, method = m, scheme = sch, authority = auth,
                    target = path, headers = hdrs, endStream = endStream
                  })
                end
          | _ => failConn (sess, errMessageError, "HTTP/3 request missing required pseudo-headers")
        end
    end

  fun tryReadH3Frame (sess : session, sb : stream_buf, isControl : bool) : (IntInf.int * Word8Vector.vector) option =
    let
      val total = ByteBuf.length (#buf sb)
      val off = !(#pos sb)
    in
      case tryReadVarIntBuf (#buf sb, off) of
        NONE => NONE
      | SOME (ft, p1) =>
          (case tryReadVarIntBuf (#buf sb, p1) of
             NONE => NONE
           | SOME (flenInf, p2) =>
               let
                 val lim = #limits sess
                 val () =
                   if isReservedH2FrameType ft then
                     failConn (sess, errFrameUnexpected, "reserved HTTP/2 frame type forbidden in HTTP/3")
                   else if isControl then
                     if ft = ftData orelse ft = ftHeaders orelse ft = ftPushPromise then
                       failConn (sess, errFrameUnexpected, "illegal frame on HTTP/3 control stream")
                     else if IntInf.> (flenInf, IntInf.fromInt (#maxHeaderBytes lim)) then
                       failConn (sess, errExcessiveLoad, "HTTP/3 control frame exceeds limit")
                     else ()
                   else
                     if ft = ftSettings orelse ft = ftGoAway orelse ft = ftCancelPush orelse ft = ftMaxPushId orelse ft = ftPushPromise then
                       failConn (sess, errFrameUnexpected, "control or push frame on HTTP/3 request stream")
                     else if ft = ftHeaders andalso IntInf.> (flenInf, IntInf.fromInt (#maxHeaderBytes lim)) then
                       failConn (sess, errExcessiveLoad, "HTTP/3 HEADERS frame exceeds maxHeaderBytes")
                     else if ft = ftData andalso IntInf.> (IntInf.+ (!(#bodyBytes sb), flenInf), IntInf.fromInt (#maxBodyBytes lim)) then
                       failConn (sess, errExcessiveLoad, "HTTP/3 DATA frame exceeds maxBodyBytes")
                     else if ft <> ftData andalso ft <> ftHeaders andalso IntInf.> (flenInf, IntInf.fromInt (#maxHeaderBytes lim)) then
                       failConn (sess, errExcessiveLoad, "HTTP/3 extension frame exceeds limit")
                     else ()
               in
                 if IntInf.> (flenInf, IntInf.fromInt (total - p2)) then NONE
                 else
                   let
                     val flen = IntInf.toInt flenInf
                     val pay = bufSubVector (#buf sb, p2, flen)
                     val () = #pos sb := p2 + flen
                   in SOME (ft, pay) end
               end)
    end

  fun compactStreamBuf (sb : stream_buf) =
    let val off = !(#pos sb) val total = ByteBuf.length (#buf sb)
    in
      if off >= total then (ByteBuf.clear (#buf sb); #pos sb := 0)
      else if off >= 4096 then
        let val rem = bufSubVector (#buf sb, off, total - off)
        in ByteBuf.clear (#buf sb); ByteBuf.pushBytes (#buf sb, rem); #pos sb := 0 end
      else ()
    end

  fun processControlStream (sess : session, sb : stream_buf, emit : event -> unit) =
    let
      fun lp () =
        case tryReadH3Frame (sess, sb, true) of
          NONE => ()
        | SOME (ft, pay) =>
            (if ft = ftSettings then
               if !(#peerSettingsSeen sess) then failConn (sess, errFrameUnexpected, "duplicate HTTP/3 SETTINGS")
               else
                 let
                   val () = #peerSettingsSeen sess := true
                   val total = Word8Vector.length pay
                   fun parseSet (off, seenIds : IntInf.int list) =
                     if off >= total then ()
                     else
                       let
                         val (id, p1) =
                           QuicTypes.decodeVarInt (pay, off)
                           handle QuicTypes.QuicError _ => failConn (sess, errFrameError, "malformed HTTP/3 SETTINGS identifier")
                         val (valInf, p2) =
                           QuicTypes.decodeVarInt (pay, p1)
                           handle QuicTypes.QuicError _ => failConn (sess, errFrameError, "malformed HTTP/3 SETTINGS value")
                         val () =
                           if List.exists (fn x => x = id) seenIds then
                             failConn (sess, errSettingsError, "duplicate HTTP/3 SETTINGS identifier")
                           else ()
                       in
                         (* RFC 9114 s.7.2.4.1: HTTP/2-only setting IDs 0x00, 0x02..0x05 are forbidden! *)
                         if id = i0 orelse id = IntInf.fromInt 0x02 orelse id = IntInf.fromInt 0x03
                            orelse id = IntInf.fromInt 0x04 orelse id = IntInf.fromInt 0x05 then
                           failConn (sess, errSettingsError, "forbidden HTTP/2 setting ID in HTTP/3 SETTINGS")
                         else if id = IntInf.fromInt 0x01 then
                           let val cap = Int.min (#maxQpackTableSize (#limits sess), IntInf.toInt (IntInf.min (valInf, IntInf.fromInt 65536)))
                           in if cap > 0 then HttpQpack.setEncoderCapacity (#qpackEnc sess, cap) else () end
                         else ();
                         parseSet (p2, id :: seenIds)
                       end
                   val () = parseSet (0, [])
                 in () end
             else if not (!(#peerSettingsSeen sess)) then
               failConn (sess, errMissingSettings, "first frame on HTTP/3 control stream must be SETTINGS")
             else if ft = ftGoAway then
               let
                 val (sid, nextOff) =
                   QuicTypes.decodeVarInt (pay, 0)
                   handle QuicTypes.QuicError _ => failConn (sess, errFrameError, "malformed HTTP/3 GOAWAY frame")
                 val () =
                   if nextOff <> Word8Vector.length pay then
                     failConn (sess, errFrameError, "trailing bytes in HTTP/3 GOAWAY frame")
                   else if #isClient sess andalso IntInf.mod (sid, IntInf.fromInt 4) <> i0 then
                     failConn (sess, errIdError, "HTTP/3 server GOAWAY ID is not a client bidi stream ID")
                   else
                     case !(#lastPeerGoAway sess) of
                       SOME prev =>
                         if IntInf.> (sid, prev) then
                           failConn (sess, errIdError, "HTTP/3 GOAWAY ID increased")
                         else ()
                     | NONE => ()
                 val () = #lastPeerGoAway sess := SOME sid
               in emit (GoAway {streamId = sid}) end
             else if ft = ftMaxPushId andalso #isClient sess then
               failConn (sess, errFrameUnexpected, "MAX_PUSH_ID received by HTTP/3 client")
             else
               (* Ignore unknown/GREASE frames and server-bound CANCEL_PUSH / MAX_PUSH_ID per RFC 9114 s.7.2.8 *)
               ();
             lp ())
      val () = lp ()
      val () = if !(#finSeen sb) then failConn (sess, errClosedCriticalStream, "peer closed HTTP/3 control stream") else ()
    in () end

  fun processBidiStream (sess : session, sb : stream_buf, emit : event -> unit) =
    let
      val () =
        if #isClient sess andalso QuicTypes.isServerInitiated (#sid sb) then
          failConn (sess, errStreamCreationError, "server must not initiate bidirectional HTTP/3 stream")
        else ()
      fun lp () =
        case !(#blockedBlock sb) of
          SOME _ => ()
        | NONE =>
            (case tryReadH3Frame (sess, sb, false) of
               NONE =>
                 if !(#finSeen sb) then
                   if !(#pos sb) < ByteBuf.length (#buf sb) then
                     failConn (sess, errFrameError, "truncated HTTP/3 frame at stream FIN")
                   else if not (!(#finEmitted sb)) andalso !(#headersSeen sb) then
                     let
                       val () =
                         case !(#expectedContentLen sb) of
                           SOME exp =>
                             if !(#bodyBytes sb) <> exp andalso not (!(#isHead sb)) then
                               failConn (sess, errMessageError, "HTTP/3 stream FIN before Content-Length satisfied")
                             else ()
                         | NONE => ()
                     in
                       #finEmitted sb := true;
                       emit (DataChunk {streamId = #sid sb, data = Word8Vector.fromList [], endStream = true});
                       removeStream (sess, #sid sb)
                     end
                   else removeStream (sess, #sid sb)
                 else ()
             | SOME (ft, pay) =>
                 let
                   val atEnd = !(#finSeen sb) andalso !(#pos sb) >= ByteBuf.length (#buf sb)
                 in
                   if ft = ftHeaders then
                     let
                       val () =
                         if !(#trailersSeen sb) then
                           failConn (sess, errFrameUnexpected, "HTTP/3 HEADERS frame after trailers")
                         else ()
                       val res =
                         HttpQpack.decodeFieldSection (#qpackDec sess, {streamId = #sid sb, block = pay})
                         handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
                           failConn (sess, errExcessiveLoad, message)
                         | HttpError.Error {message, ...} =>
                           failConn (sess, errQpackDecompressionFailed, message)
                     in
                       case res of
                         HttpQpack.Decoded pairs =>
                           (if atEnd then #finEmitted sb := true else ();
                            dispatchDecodedHeaders (sess, sb, pairs, atEnd, emit);
                            if atEnd then removeStream (sess, #sid sb) else lp ())
                       | HttpQpack.Blocked _ =>
                           let
                             val nBlocked = length (List.filter (fn s => isSome (!(#blockedBlock s))) (!(#streams sess)))
                           in
                             if nBlocked >= #maxQpackBlockedStreams (#limits sess) then
                               failConn (sess, errQpackDecompressionFailed, "exceeded SETTINGS_QPACK_BLOCKED_STREAMS")
                             else #blockedBlock sb := SOME (pay, atEnd)
                           end
                     end
                   else if ft = ftData then
                     let
                       val () =
                         if not (!(#headersSeen sb)) then failConn (sess, errFrameUnexpected, "HTTP/3 DATA before HEADERS")
                         else if !(#trailersSeen sb) then failConn (sess, errFrameUnexpected, "HTTP/3 DATA after trailers")
                         else ()
                       val newB = IntInf.+ (!(#bodyBytes sb), IntInf.fromInt (Word8Vector.length pay))
                       val () =
                         if IntInf.> (newB, IntInf.fromInt (#maxBodyBytes (#limits sess))) then
                           failConn (sess, errExcessiveLoad, "HTTP/3 body exceeds maxBodyBytes")
                         else #bodyBytes sb := newB
                       val () =
                         case !(#expectedContentLen sb) of
                           SOME exp =>
                             if IntInf.> (newB, exp) orelse (atEnd andalso newB <> exp) then
                               failConn (sess, errMessageError, "HTTP/3 DATA length disagrees with Content-Length")
                             else ()
                         | NONE => ()
                       val () = if atEnd then #finEmitted sb := true else ()
                     in
                       emit (DataChunk {streamId = #sid sb, data = pay, endStream = atEnd});
                       if atEnd then removeStream (sess, #sid sb) else lp ()
                     end
                   else
                     (* Ignore unknown/GREASE frames *)
                     lp ()
                 end)
    in lp () end

  fun unblockStreams (sess : session, emit : event -> unit) =
    List.app (fn sb =>
      case !(#blockedBlock sb) of
        NONE => ()
      | SOME (blk, endS) =>
          let
            val res =
              HttpQpack.decodeFieldSection (#qpackDec sess, {streamId = #sid sb, block = blk})
              handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
                failConn (sess, errExcessiveLoad, message)
              | HttpError.Error {message, ...} =>
                failConn (sess, errQpackDecompressionFailed, message)
          in
            case res of
              HttpQpack.Decoded pairs =>
                (#blockedBlock sb := NONE;
                 if endS then #finEmitted sb := true else ();
                 dispatchDecodedHeaders (sess, sb, pairs, endS, emit);
                 if endS then removeStream (sess, #sid sb) else processBidiStream (sess, sb, emit))
            | HttpQpack.Blocked _ => ()
          end) (!(#streams sess))

  fun drainStream (sess : session, sid : QuicTypes.stream_id, emit : event -> unit) =
    let
      val sb = getOrCreateBuf (sess, sid)
      fun readLoop () =
        let val (chunk, fin) = QuicConn.readStream (#qconn sess, sid, 32768)
        in
          if Word8Vector.length chunk > 0 then (ByteBuf.pushBytes (#buf sb, chunk); if fin then #finSeen sb := true else readLoop ())
          else if fin then #finSeen sb := true
          else ()
        end
      val () = readLoop ()
    in
      if QuicTypes.isUni sid then
        let
          val () =
            case !(#uniKind sb) of
              UniUnknown =>
                (case tryReadVarIntBuf (#buf sb, !(#pos sb)) of
                   NONE => ()
                 | SOME (stype, nxt) =>
                     (#pos sb := nxt;
                      if stype = IntInf.fromInt 0x00 then
                        (case !(#peerCtrlSid sess) of
                           SOME _ => failConn (sess, errStreamCreationError, "duplicate HTTP/3 peer control stream")
                         | NONE => (#peerCtrlSid sess := SOME sid; #uniKind sb := UniControl))
                      else if stype = IntInf.fromInt 0x02 then
                        (case !(#peerQpackEncSid sess) of
                           SOME _ => failConn (sess, errStreamCreationError, "duplicate HTTP/3 QPACK encoder stream")
                         | NONE => (#peerQpackEncSid sess := SOME sid; #uniKind sb := UniQpackEnc))
                      else if stype = IntInf.fromInt 0x03 then
                        (case !(#peerQpackDecSid sess) of
                           SOME _ => failConn (sess, errStreamCreationError, "duplicate HTTP/3 QPACK decoder stream")
                         | NONE => (#peerQpackDecSid sess := SOME sid; #uniKind sb := UniQpackDec))
                      else if stype = IntInf.fromInt 0x01 then #uniKind sb := UniPush
                      else #uniKind sb := UniIgnored))
            | _ => ()
        in
          case !(#uniKind sb) of
            UniControl => processControlStream (sess, sb, emit)
          | UniQpackEnc =>
              let
                val off = !(#pos sb)
                val total = ByteBuf.length (#buf sb)
                val rem = if off < total then bufSubVector (#buf sb, off, total - off) else Word8Vector.fromList []
              in
                #pos sb := total;
                if Word8Vector.length rem > 0 then
                  ((HttpQpack.feedEncoderStream (#qpackDec sess, rem)
                    handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
                      failConn (sess, errExcessiveLoad, message)
                    | HttpError.Error {message, ...} =>
                      failConn (sess, errQpackDecompressionFailed, message));
                   unblockStreams (sess, emit))
                else ();
                if !(#finSeen sb) then failConn (sess, errClosedCriticalStream, "peer closed QPACK encoder stream") else ()
              end
          | UniQpackDec =>
              let
                val off = !(#pos sb)
                val total = ByteBuf.length (#buf sb)
                val rem = if off < total then bufSubVector (#buf sb, off, total - off) else Word8Vector.fromList []
              in
                #pos sb := total;
                if Word8Vector.length rem > 0 then
                  (HttpQpack.feedDecoderStream (#qpackEnc sess, rem)
                   handle HttpError.Error {kind = HttpError.LimitExceeded, message, ...} =>
                     failConn (sess, errExcessiveLoad, message)
                   | HttpError.Error {message, ...} =>
                     failConn (sess, errQpackDecompressionFailed, message))
                else ();
                if !(#finSeen sb) then failConn (sess, errClosedCriticalStream, "peer closed QPACK decoder stream") else ()
              end
          | UniPush =>
              if #isClient sess then failConn (sess, errIdError, "unexpected server push stream")
              else failConn (sess, errStreamCreationError, "client must not open push stream")
          | UniIgnored => (#pos sb := ByteBuf.length (#buf sb))
          | UniUnknown => ()
        end
      else
        processBidiStream (sess, sb, emit);
      compactStreamBuf sb;
      flushQpackStreams sess
    end

  fun isPeerCriticalUni (sess : session, sid : QuicTypes.stream_id) : bool =
    !(#peerCtrlSid sess) = SOME sid
    orelse !(#peerQpackEncSid sess) = SOME sid
    orelse !(#peerQpackDecSid sess) = SOME sid

  fun onQuicEvent (sess : session, ev : QuicConn.event) : event list =
    let
      val evsRev = ref ([] : event list)
      fun emit e = evsRev := e :: !evsRev
      val () =
        case ev of
          QuicConn.HandshakeComplete _ => ensureControlStreams sess
        | QuicConn.StreamReadable sid => (ensureControlStreams sess; drainStream (sess, sid, emit))
        | QuicConn.StreamFinished sid => (ensureControlStreams sess; drainStream (sess, sid, emit))
        | QuicConn.StreamReset (sid, code) =>
            if isPeerCriticalUni (sess, sid) then
              failConn (sess, errClosedCriticalStream, "peer reset critical HTTP/3 unidirectional stream")
            else (removeStream (sess, sid); emit (StreamReset {streamId = sid, errorCode = code}))
        | _ => ()
    in List.rev (!evsRev) end

  val toLowerFields : HttpTypes.headers -> HttpHpack.header_field list =
    HttpHeaders.toLowerFields {forbid = HttpHeaders.isForbiddenHopByHop}

  fun openRequest (sess : session, req : HttpTypes.request, {endStream}) : QuicTypes.stream_id =
    let
      val mStr = HttpTypes.methodToString (#method req)
      val () =
        if not (HttpTypes.isValidFieldName mStr) then
          HttpError.fail (HttpError.InvalidHeader, "H3-METHOD", "invalid HTTP/3 method token")
        else if not (HttpHeaders.isValidH2FieldValue (#target req)) orelse not (HttpHeaders.isValidH2FieldValue (#authority req)) then
          HttpError.fail (HttpError.InvalidHeader, "H3-PSEUDO", "invalid HTTP/3 request pseudo-header")
        else ()
      val () = ensureControlStreams sess
      val sid = QuicConn.openBidiStream (#qconn sess)
      val () =
        if #method req = HttpTypes.Head then
          let val sb = getOrCreateBuf (sess, sid)
          in #isHead sb := true end
        else ()
      val fields =
        [ {name = ":method", value = mStr, sensitive = false},
          {name = ":scheme", value = #scheme req, sensitive = false},
          {name = ":authority", value = #authority req, sensitive = false},
          {name = ":path", value = #target req, sensitive = false} ]
        @ toLowerFields (#headers req)
      val block = HttpQpack.encodeFieldSection (#qpackEnc sess, {streamId = sid, fields = fields})
      val () = flushQpackStreams sess
      val () = QuicConn.writeStream (#qconn sess, sid, pushH3Frame (ftHeaders, block), endStream)
    in sid end

  fun sendResponseHead (sess : session, sid : QuicTypes.stream_id, resp : HttpTypes.response, {endStream}) =
    let
      val () = ensureControlStreams sess
      val fields = {name = ":status", value = Int.toString (#status resp), sensitive = false} :: toLowerFields (#headers resp)
      val block = HttpQpack.encodeFieldSection (#qpackEnc sess, {streamId = sid, fields = fields})
      val () = flushQpackStreams sess
    in QuicConn.writeStream (#qconn sess, sid, pushH3Frame (ftHeaders, block), endStream) end

  fun sendData (sess : session, sid : QuicTypes.stream_id, data : Word8Vector.vector, {endStream}) =
    if Word8Vector.length data = 0 then
      if endStream then QuicConn.writeStream (#qconn sess, sid, Word8Vector.fromList [], true) else ()
    else
      QuicConn.writeStream (#qconn sess, sid, pushH3Frame (ftData, data), endStream)

  fun sendTrailers (sess : session, sid : QuicTypes.stream_id, trailers : HttpTypes.headers) =
    let
      val block = HttpQpack.encodeFieldSection (#qpackEnc sess, {streamId = sid, fields = toLowerFields trailers})
      val () = flushQpackStreams sess
    in QuicConn.writeStream (#qconn sess, sid, pushH3Frame (ftHeaders, block), true) end

  fun sendGoAway (sess : session, lastSid : QuicTypes.stream_id) =
    (ensureControlStreams sess;
     case !(#localCtrlSid sess) of
       SOME ctrlSid => QuicConn.writeStream (#qconn sess, ctrlSid, pushH3Frame (ftGoAway, QuicTypes.encodeVarInt lastSid), false)
     | NONE => ())
end
