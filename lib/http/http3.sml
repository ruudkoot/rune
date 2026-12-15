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
    headersSeen : bool ref,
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
    peerSettingsSeen : bool ref,
    streams : stream_buf list ref
  }

  val i0 = IntInf.fromInt 0
  val ftData        = IntInf.fromInt 0x00
  val ftHeaders     = IntInf.fromInt 0x01
  val ftCancelPush  = IntInf.fromInt 0x03
  val ftSettings    = IntInf.fromInt 0x04
  val ftPushPromise = IntInf.fromInt 0x05
  val ftGoAway      = IntInf.fromInt 0x07
  val ftMaxPushId   = IntInf.fromInt 0x0d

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
    peerSettingsSeen = ref false,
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
            uniKind = ref UniUnknown, headersSeen = ref false,
            finSeen = ref false, finEmitted = ref false,
            bodyBytes = ref i0, blockedBlock = ref NONE
          }
        in #streams sess := s :: !(#streams sess); s end

  fun isAllLower s = CharVector.all (fn c => c < #"A" orelse c > #"Z") s
  fun isForbiddenH3Header (k, v) =
    k = "connection" orelse k = "keep-alive" orelse k = "proxy-connection"
    orelse k = "transfer-encoding" orelse k = "upgrade"
    orelse (k = "te" andalso String.map Char.toLower v <> "trailers")

  fun dispatchDecodedHeaders (sess : session, sb : stream_buf, pairs : (string * string) list, endStream : bool,
                              emit : event -> unit) =
    let
      val isTrailer = !(#headersSeen sb)
      val pseudoDone = ref isTrailer
      val methodOpt = ref (NONE : string option)
      val schemeOpt = ref (NONE : string option)
      val authOpt = ref (NONE : string option)
      val pathOpt = ref (NONE : string option)
      val statusOpt = ref (NONE : string option)
      val regRev = ref ([] : (string * string) list)
      val () = List.app (fn (k, v) =>
        let
          val () =
            if String.size k = 0 orelse not (isAllLower k) orelse not (HttpTypes.isValidFieldValue v) then
              failConn (sess, errMessageError, "invalid HTTP/3 header field: " ^ k)
            else ()
        in
          if String.sub (k, 0) = #":" then
            if !pseudoDone then failConn (sess, errMessageError, "pseudo-header out of order in HTTP/3")
            else if k = ":method" andalso not (#isClient sess) then methodOpt := SOME v
            else if k = ":scheme" andalso not (#isClient sess) then schemeOpt := SOME v
            else if k = ":authority" andalso not (#isClient sess) then authOpt := SOME v
            else if k = ":path" andalso not (#isClient sess) then pathOpt := SOME v
            else if k = ":status" andalso #isClient sess then statusOpt := SOME v
            else failConn (sess, errMessageError, "invalid HTTP/3 pseudo-header: " ^ k)
          else
            (pseudoDone := true;
             if not (HttpTypes.isValidFieldName k) orelse isForbiddenH3Header (k, v) then
               failConn (sess, errMessageError, "forbidden HTTP/3 header: " ^ k)
             else regRev := (k, v) :: !regRev)
        end) pairs
      val hdrs = HttpTypes.headersFromList (List.rev (!regRev))
    in
      if isTrailer then
        emit (Trailers {streamId = #sid sb, headers = hdrs})
      else
        let val () = #headersSeen sb := true
        in
          if #isClient sess then
            case !statusOpt of
              SOME stS =>
                (case Int.fromString stS of
                   SOME st => emit (ResponseHead {streamId = #sid sb, status = st, headers = hdrs, endStream = endStream})
                 | NONE => failConn (sess, errMessageError, "invalid HTTP/3 :status"))
            | NONE => failConn (sess, errMessageError, "HTTP/3 response missing :status")
          else
            case (!methodOpt, !schemeOpt, !pathOpt) of
              (SOME ms, SOME sch, SOME path) =>
                let
                  val m = HttpTypes.methodFromString ms
                  val auth = Option.getOpt (!authOpt, Option.getOpt (HttpTypes.getHeader (hdrs, "host"), ""))
                in
                  emit (RequestHead {
                    streamId = #sid sb, method = m, scheme = sch, authority = auth,
                    target = path, headers = hdrs, endStream = endStream
                  })
                end
            | _ => failConn (sess, errMessageError, "HTTP/3 request missing required pseudo-headers")
        end
    end

  fun tryReadH3Frame (sb : stream_buf) : (IntInf.int * Word8Vector.vector) option =
    let
      val v = ByteBuf.toVector (#buf sb)
      val total = Word8Vector.length v
      val off = !(#pos sb)
    in
      if off >= total then NONE
      else
        (let
           val (ft, p1) = QuicTypes.decodeVarInt (v, off)
           val (flenInf, p2) = QuicTypes.decodeVarInt (v, p1)
         in
           if IntInf.> (flenInf, IntInf.fromInt (total - p2)) then NONE
           else
             let
               val flen = IntInf.toInt flenInf
               val pay = Word8VectorSlice.vector (Word8VectorSlice.slice (v, p2, SOME flen))
               val () = #pos sb := p2 + flen
             in SOME (ft, pay) end
         end handle QuicTypes.QuicError _ => NONE)
    end

  fun compactStreamBuf (sb : stream_buf) =
    let val off = !(#pos sb) val total = ByteBuf.length (#buf sb)
    in
      if off >= total then (ByteBuf.clear (#buf sb); #pos sb := 0)
      else if off >= 4096 then
        let val v = ByteBuf.toVector (#buf sb)
        in ByteBuf.clear (#buf sb); ByteBuf.pushSlice (#buf sb, Word8VectorSlice.slice (v, off, NONE)); #pos sb := 0 end
      else ()
    end

  fun processControlStream (sess : session, sb : stream_buf, emit : event -> unit) =
    let
      fun lp () =
        case tryReadH3Frame sb of
          NONE => ()
        | SOME (ft, pay) =>
            (if ft = ftSettings then
               if !(#peerSettingsSeen sess) then failConn (sess, errFrameUnexpected, "duplicate HTTP/3 SETTINGS")
               else
                 let
                   val () = #peerSettingsSeen sess := true
                   val total = Word8Vector.length pay
                   fun parseSet off =
                     if off >= total then ()
                     else
                       let
                         val (id, p1) = QuicTypes.decodeVarInt (pay, off)
                         val (valInf, p2) = QuicTypes.decodeVarInt (pay, p1)
                       in
                         (* RFC 9114 §7.2.4.1: HTTP/2-only setting IDs 0x02..0x05 are forbidden! *)
                         if id = IntInf.fromInt 0x02 orelse id = IntInf.fromInt 0x03
                            orelse id = IntInf.fromInt 0x04 orelse id = IntInf.fromInt 0x05 then
                           failConn (sess, errSettingsError, "forbidden HTTP/2 setting ID in HTTP/3 SETTINGS")
                         else if id = IntInf.fromInt 0x01 then
                           let val cap = Int.min (#maxQpackTableSize (#limits sess), IntInf.toInt (IntInf.min (valInf, IntInf.fromInt 65536)))
                           in if cap > 0 then HttpQpack.setEncoderCapacity (#qpackEnc sess, cap) else () end
                         else ();
                         parseSet p2
                       end
                   val () = parseSet 0
                 in () end
             else if not (!(#peerSettingsSeen sess)) then
               failConn (sess, errMissingSettings, "first frame on HTTP/3 control stream must be SETTINGS")
             else if ft = ftGoAway then
               let val (sid, _) = QuicTypes.decodeVarInt (pay, 0)
               in emit (GoAway {streamId = sid}) end
             else if ft = ftData orelse ft = ftHeaders orelse ft = ftPushPromise then
               failConn (sess, errFrameUnexpected, "illegal frame on HTTP/3 control stream")
             else
               (* Ignore unknown/GREASE frames per RFC 9114 §7.2.8 *)
               ();
             lp ())
      val () = lp ()
      val () = if !(#finSeen sb) then failConn (sess, errClosedCriticalStream, "peer closed HTTP/3 control stream") else ()
    in () end

  fun unblockStreams (sess : session, emit : event -> unit) =
    List.app (fn sb =>
      case !(#blockedBlock sb) of
        NONE => ()
      | SOME (blk, endS) =>
          (case HttpQpack.decodeFieldSection (#qpackDec sess, {streamId = #sid sb, block = blk}) of
             HttpQpack.Decoded pairs =>
               (#blockedBlock sb := NONE;
                dispatchDecodedHeaders (sess, sb, pairs, endS, emit))
           | HttpQpack.Blocked _ => ())) (!(#streams sess))

  fun processBidiStream (sess : session, sb : stream_buf, emit : event -> unit) =
    let
      fun lp () =
        case !(#blockedBlock sb) of
          SOME _ => ()
        | NONE =>
            (case tryReadH3Frame sb of
               NONE =>
                 if !(#finSeen sb) andalso not (!(#finEmitted sb)) andalso !(#headersSeen sb) then
                   (#finEmitted sb := true; emit (DataChunk {streamId = #sid sb, data = Word8Vector.fromList [], endStream = true}))
                 else ()
             | SOME (ft, pay) =>
                 let
                   val atEnd = !(#finSeen sb) andalso !(#pos sb) >= ByteBuf.length (#buf sb)
                 in
                   if ft = ftHeaders then
                     (case HttpQpack.decodeFieldSection (#qpackDec sess, {streamId = #sid sb, block = pay}) of
                        HttpQpack.Decoded pairs =>
                          (if atEnd then #finEmitted sb := true else ();
                           dispatchDecodedHeaders (sess, sb, pairs, atEnd, emit);
                           lp ())
                      | HttpQpack.Blocked _ =>
                          let
                            val nBlocked = length (List.filter (fn s => isSome (!(#blockedBlock s))) (!(#streams sess)))
                          in
                            if nBlocked >= #maxQpackBlockedStreams (#limits sess) then
                              failConn (sess, errQpackDecompressionFailed, "exceeded SETTINGS_QPACK_BLOCKED_STREAMS")
                            else #blockedBlock sb := SOME (pay, atEnd)
                          end)
                   else if ft = ftData then
                     let
                       val () =
                         if not (!(#headersSeen sb)) then failConn (sess, errFrameUnexpected, "HTTP/3 DATA before HEADERS")
                         else ()
                       val newB = IntInf.+ (!(#bodyBytes sb), IntInf.fromInt (Word8Vector.length pay))
                       val () =
                         if IntInf.> (newB, IntInf.fromInt (#maxBodyBytes (#limits sess))) then
                           failConn (sess, errExcessiveLoad, "HTTP/3 body exceeds maxBodyBytes")
                         else #bodyBytes sb := newB
                       val () = if atEnd then #finEmitted sb := true else ()
                     in
                       emit (DataChunk {streamId = #sid sb, data = pay, endStream = atEnd});
                       lp ()
                     end
                   else if ft = ftSettings orelse ft = ftGoAway orelse ft = ftCancelPush orelse ft = ftMaxPushId then
                     failConn (sess, errFrameUnexpected, "control frame on HTTP/3 request stream")
                   else
                     (* Ignore unknown/GREASE frames *)
                     lp ()
                 end)
    in lp () end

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
                let val v = ByteBuf.toVector (#buf sb) val off = !(#pos sb)
                in
                  if off < Word8Vector.length v then
                    (let val (stype, nxt) = QuicTypes.decodeVarInt (v, off)
                     in
                       #pos sb := nxt;
                       if stype = IntInf.fromInt 0x00 then #uniKind sb := UniControl
                       else if stype = IntInf.fromInt 0x02 then #uniKind sb := UniQpackEnc
                       else if stype = IntInf.fromInt 0x03 then #uniKind sb := UniQpackDec
                       else if stype = IntInf.fromInt 0x01 then #uniKind sb := UniPush
                       else #uniKind sb := UniIgnored
                     end handle QuicTypes.QuicError _ => ())
                  else ()
                end
            | _ => ()
        in
          case !(#uniKind sb) of
            UniControl => processControlStream (sess, sb, emit)
          | UniQpackEnc =>
              let
                val v = ByteBuf.toVector (#buf sb)
                val off = !(#pos sb)
                val rem = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, NONE))
              in
                #pos sb := Word8Vector.length v;
                if Word8Vector.length rem > 0 then
                  (HttpQpack.feedEncoderStream (#qpackDec sess, rem);
                   unblockStreams (sess, emit))
                else ();
                if !(#finSeen sb) then failConn (sess, errClosedCriticalStream, "peer closed QPACK encoder stream") else ()
              end
          | UniQpackDec =>
              let
                val v = ByteBuf.toVector (#buf sb)
                val off = !(#pos sb)
                val rem = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, NONE))
              in
                #pos sb := Word8Vector.length v;
                if Word8Vector.length rem > 0 then HttpQpack.feedDecoderStream (#qpackEnc sess, rem) else ();
                if !(#finSeen sb) then failConn (sess, errClosedCriticalStream, "peer closed QPACK decoder stream") else ()
              end
          | UniPush => failConn (sess, errIdError, "unexpected server push stream")
          | UniIgnored => (#pos sb := ByteBuf.length (#buf sb))
          | UniUnknown => ()
        end
      else
        processBidiStream (sess, sb, emit);
      compactStreamBuf sb;
      flushQpackStreams sess
    end

  fun onQuicEvent (sess : session, ev : QuicConn.event) : event list =
    let
      val evsRev = ref ([] : event list)
      fun emit e = evsRev := e :: !evsRev
      val () =
        case ev of
          QuicConn.HandshakeComplete _ => ensureControlStreams sess
        | QuicConn.StreamReadable sid => (ensureControlStreams sess; drainStream (sess, sid, emit))
        | QuicConn.StreamFinished sid => (ensureControlStreams sess; drainStream (sess, sid, emit))
        | QuicConn.StreamReset (sid, code) => emit (StreamReset {streamId = sid, errorCode = code})
        | _ => ()
    in List.rev (!evsRev) end

  fun toLowerFields (hdrs : HttpTypes.headers) : HttpHpack.header_field list =
    List.mapPartial (fn (k, v) =>
      let val lk = String.map Char.toLower k
      in
        if lk = "host" orelse isForbiddenH3Header (lk, v) then NONE
        else SOME {name = lk, value = v, sensitive = false}
      end) (HttpTypes.headersToList hdrs)

  fun openRequest (sess : session, req : HttpTypes.request, {endStream}) : QuicTypes.stream_id =
    let
      val () = ensureControlStreams sess
      val sid = QuicConn.openBidiStream (#qconn sess)
      val fields =
        [ {name = ":method", value = HttpTypes.methodToString (#method req), sensitive = false},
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
