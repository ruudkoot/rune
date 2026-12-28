(* HttpWs: RFC 6455 & RFC 8441 WebSocket framing, masking, fragmentation, and
   handshake helpers (docs/plans/lib/http.md, M9).

   Implements: HTTP_WS *)
structure HttpWs :> HTTP_WS =
struct
  datatype opcode = Continuation | Text | Binary | Close | Ping | Pong

  type frame = {
    fin : bool,
    opcode : opcode,
    masked : bool,
    maskKey : Word8Vector.vector option,
    payload : Word8Vector.vector
  }

  datatype message =
      TextMsg of string
    | BinaryMsg of Word8Vector.vector
    | PingMsg of Word8Vector.vector
    | PongMsg of Word8Vector.vector
    | CloseMsg of {code : int option, reason : string}

  type decoder = {
    isServer : bool,
    maxMessageBytes : int,
    buf : ByteBuf.t,
    pos : int ref,
    fragKind : opcode option ref,
    fragCount : int ref,
    fragBuf : ByteBuf.t
  }

  val wsGuid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
  val maxFragmentsPerMessage = 4096

  val toLower = Ascii.toLower
  fun isOws (c : char) : bool = c = #" " orelse c = #"\t"
  val trimOws = Ascii.trimWith isOws

  fun isValidCloseCode (c : int) : bool =
    (c >= 1000 andalso c <= 1003)
    orelse (c >= 1007 andalso c <= 1014)
    orelse (c >= 3000 andalso c <= 4999)

  fun hasHeaderToken (hdrs : HttpTypes.headers, name : string, targetLower : string) : bool =
    List.exists (fn v =>
      List.exists (fn tok => toLower (trimOws tok) = targetLower)
        (String.fields (fn c => c = #",") v))
      (HttpTypes.getAllHeaders (hdrs, name))

  fun isValidWsKey (k : string) : bool =
    let val tk = trimOws k
    in
      String.size tk = 24
      andalso (case Base64.decode tk of
                 SOME raw => Word8Vector.length raw = 16
               | NONE => false)
    end

  fun computeAcceptKey (key : string) : string =
    let val sha = Sha1.digestString (key ^ wsGuid)
    in Base64.encode sha end

  fun generateClientKey (rng : CryptoRandom.source) : string =
    Base64.encode (CryptoRandom.bytes rng 16)

  fun clientUpgradeHeaders {key, protocols} : HttpTypes.headers =
    let
      val () = List.app (fn p =>
        if not (HttpTypes.isValidFieldName p) then
          HttpError.fail (HttpError.InvalidHeader, "WS-PROTO", "invalid Sec-WebSocket-Protocol token: " ^ p)
        else ()) protocols
      val h0 = HttpTypes.headersFromList [
        ("Upgrade", "websocket"),
        ("Connection", "Upgrade"),
        ("Sec-WebSocket-Key", key),
        ("Sec-WebSocket-Version", "13")
      ]
    in
      if null protocols then h0
      else HttpTypes.addHeader (h0, "Sec-WebSocket-Protocol", String.concatWith ", " protocols)
    end

  fun serverUpgradeResponse {requestHeaders, selectedProtocol} : HttpTypes.response option =
    let
      val upgOk = hasHeaderToken (requestHeaders, "upgrade", "websocket")
      val connOk = hasHeaderToken (requestHeaders, "connection", "upgrade")
      val verOk = Option.map trimOws (HttpTypes.getHeader (requestHeaders, "sec-websocket-version")) = SOME "13"
      val keyOpt = Option.map trimOws (HttpTypes.getHeader (requestHeaders, "sec-websocket-key"))
      val protoOk =
        case selectedProtocol of
          NONE => true
        | SOME p => HttpTypes.isValidFieldName p
    in
      if not (upgOk andalso connOk andalso verOk andalso protoOk) then NONE
      else
        case keyOpt of
          SOME k =>
            if not (isValidWsKey k) then NONE
            else
              let
                val h0 = HttpTypes.headersFromList [
                  ("Upgrade", "websocket"),
                  ("Connection", "Upgrade"),
                  ("Sec-WebSocket-Accept", computeAcceptKey k)
                ]
                val h1 =
                  case selectedProtocol of
                    SOME p => HttpTypes.addHeader (h0, "Sec-WebSocket-Protocol", p)
                  | NONE => h0
              in SOME (HttpTypes.makeResponse {status = HttpTypes.statusSwitchingProtocols, headers = h1, body = HttpTypes.Empty}) end
        | NONE => NONE
    end

  fun verifyServerUpgrade {responseStatus, responseHeaders, expectedKey} : bool =
    responseStatus = HttpTypes.statusSwitchingProtocols
    andalso hasHeaderToken (responseHeaders, "upgrade", "websocket")
    andalso hasHeaderToken (responseHeaders, "connection", "upgrade")
    andalso HttpTypes.getHeader (responseHeaders, "sec-websocket-accept") = SOME (computeAcceptKey expectedKey)

  fun opcodeToInt op0 =
    case op0 of
      Continuation => 0 | Text => 1 | Binary => 2 | Close => 8 | Ping => 9 | Pong => 10

  fun opcodeFromInt n =
    case n of
      0 => Continuation | 1 => Text | 2 => Binary | 8 => Close | 9 => Ping | 10 => Pong
    | _ => HttpError.fail (HttpError.WebSocketError, "WS-OPCODE", "unknown WebSocket opcode")

  fun isControl op0 =
    case op0 of Close => true | Ping => true | Pong => true | _ => false

  fun xorMask (data : Word8Vector.vector, key4 : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.tabulate (Word8Vector.length data, fn i =>
      Word8.xorb (Word8Vector.sub (data, i), Word8Vector.sub (key4, i mod 4)))

  fun bufSubVector (buf : ByteBuf.t, off : int, len : int) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn i => ByteBuf.sub (buf, off + i))

  fun encodeFrame ({fin, opcode, masked, maskKey, payload} : frame) : Word8Vector.vector =
    let
      val len = Word8Vector.length payload
      val () =
        if isControl opcode andalso (not fin orelse len > 125) then
          HttpError.fail (HttpError.WebSocketError, "WS-CTRL", "WebSocket control frame cannot be fragmented or > 125 bytes")
        else ()
      val buf = ByteBuf.new (14 + len)
      val b0 = (if fin then 0x80 else 0) + opcodeToInt opcode
      val mBit = if masked then 0x80 else 0
      val () = ByteBuf.pushByte (buf, Word8.fromInt b0)
      val () =
        if len < 126 then ByteBuf.pushByte (buf, Word8.fromInt (mBit + len))
        else if len <= 65535 then
          (ByteBuf.pushByte (buf, Word8.fromInt (mBit + 126)); ByteBuf.pushU16BE (buf, len))
        else
          (ByteBuf.pushByte (buf, Word8.fromInt (mBit + 127)); ByteBuf.pushU64BE (buf, IntInf.fromInt len))
      val () =
        if masked then
          let
            val k4 =
              case maskKey of
                SOME k => if Word8Vector.length k = 4 then k else CryptoRandom.osBytes 4
              | NONE => CryptoRandom.osBytes 4
          in
            ByteBuf.pushBytes (buf, k4);
            ByteBuf.pushBytes (buf, xorMask (payload, k4))
          end
        else ByteBuf.pushBytes (buf, payload)
    in ByteBuf.toVector buf end

  fun encodeMessage {asClient, rng} (msg : message) : Word8Vector.vector =
    let
      val (op0, pay) =
        case msg of
          TextMsg s =>
            if not (Utf8.isValid s) then
              HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in outbound WebSocket text message")
            else (Text, Byte.stringToBytes s)
        | BinaryMsg b => (Binary, b)
        | PingMsg b =>
            if Word8Vector.length b > 125 then
              HttpError.fail (HttpError.WebSocketError, "WS-CTRL", "WebSocket Ping payload exceeds 125 bytes")
            else (Ping, b)
        | PongMsg b =>
            if Word8Vector.length b > 125 then
              HttpError.fail (HttpError.WebSocketError, "WS-CTRL", "WebSocket Pong payload exceeds 125 bytes")
            else (Pong, b)
        | CloseMsg {code, reason} =>
            (case code of
               NONE =>
                 if reason <> "" then
                   HttpError.fail (HttpError.WebSocketError, "WS-CLOSE-CODE", "WebSocket close reason requires status code")
                 else (Close, Word8Vector.fromList [])
             | SOME c =>
                 if not (isValidCloseCode c) then
                   HttpError.fail (HttpError.WebSocketError, "WS-CLOSE-CODE", "invalid WebSocket close status code")
                 else if not (Utf8.isValid reason) then
                   HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in WebSocket close reason")
                 else if 2 + String.size reason > 125 then
                   HttpError.fail (HttpError.WebSocketError, "WS-CTRL", "WebSocket close payload exceeds 125 bytes")
                 else
                   let val b = ByteBuf.new (2 + String.size reason)
                   in ByteBuf.pushU16BE (b, c); ByteBuf.pushString (b, reason); (Close, ByteBuf.toVector b) end)
      val keyOpt = if asClient then SOME (CryptoRandom.bytes rng 4) else NONE
    in
      encodeFrame {fin = true, opcode = op0, masked = asClient, maskKey = keyOpt, payload = pay}
    end

  fun newDecoder {isServer, maxMessageBytes} : decoder = {
    isServer = isServer,
    maxMessageBytes = maxMessageBytes,
    buf = ByteBuf.new 1024,
    pos = ref 0,
    fragKind = ref NONE,
    fragCount = ref 0,
    fragBuf = ByteBuf.new 1024
  }

  fun readU16Buf (buf : ByteBuf.t, off : int) : int =
    Word8.toInt (ByteBuf.sub (buf, off)) * 256 + Word8.toInt (ByteBuf.sub (buf, off + 1))

  fun readU64Buf (buf : ByteBuf.t, off : int) : IntInf.int =
    let
      val i256 = IntInf.fromInt 256
      fun acc (i, v) =
        if i = 8 then v
        else acc (i + 1, IntInf.+ (IntInf.* (v, i256), IntInf.fromInt (Word8.toInt (ByteBuf.sub (buf, off + i)))))
    in acc (0, IntInf.fromInt 0) end

  fun feed (d : decoder, sl : Word8VectorSlice.slice) : message list =
    let
      val () =
        if #maxMessageBytes d < 0 then
          HttpError.fail (HttpError.LimitExceeded, "WS-SIZE-LIMIT", "negative maxMessageBytes")
        else ()
      val () = if Word8VectorSlice.length sl > 0 then ByteBuf.pushSlice (#buf d, sl) else ()
      val msgsRev = ref ([] : message list)
      fun emit m = msgsRev := m :: !msgsRev
      val msb63 = IntInf.<< (IntInf.fromInt 1, 0w63)
      val i65535 = IntInf.fromInt 65535
      fun step () =
        let
          val total = ByteBuf.length (#buf d)
          val off = !(#pos d)
          val avail = total - off
        in
          if avail < 2 then ()
          else
            let
              val b0 = Word8.toInt (ByteBuf.sub (#buf d, off))
              val b1 = Word8.toInt (ByteBuf.sub (#buf d, off + 1))
              val fin = b0 >= 128
              val rsv = (b0 div 16) mod 8
              val () = if rsv <> 0 then HttpError.fail (HttpError.WebSocketError, "WS-RSV", "non-zero WebSocket RSV bits") else ()
              val op0 = opcodeFromInt (b0 mod 16)
              val masked = b1 >= 128
              val () =
                if #isServer d andalso not masked then
                  HttpError.fail (HttpError.WebSocketError, "WS-UNMASKED", "client WebSocket frame must be masked (RFC 6455)")
                else if not (#isServer d) andalso masked then
                  HttpError.fail (HttpError.WebSocketError, "WS-SRV-MASKED", "server WebSocket frame must not be masked")
                else ()
              val len0 = b1 mod 128
              val (payLenOpt, hdrAfterLen) =
                if len0 < 126 then (SOME (IntInf.fromInt len0), off + 2)
                else if len0 = 126 then
                  if avail < 4 then (NONE, off)
                  else
                    let val u16 = readU16Buf (#buf d, off + 2)
                    in
                      if u16 < 126 then
                        HttpError.fail (HttpError.WebSocketError, "WS-LEN-NONMIN", "non-minimal 16-bit WebSocket payload length")
                      else (SOME (IntInf.fromInt u16), off + 4)
                    end
                else
                  if avail < 10 then (NONE, off)
                  else
                    let val u64 = readU64Buf (#buf d, off + 2)
                    in
                      if IntInf.>= (u64, msb63) then
                        HttpError.fail (HttpError.WebSocketError, "WS-LEN-MSB", "64-bit WebSocket length MSB must be 0")
                      else if IntInf.<= (u64, i65535) then
                        HttpError.fail (HttpError.WebSocketError, "WS-LEN-NONMIN", "non-minimal 64-bit WebSocket payload length")
                      else (SOME u64, off + 10)
                    end
            in
              case payLenOpt of
                NONE => ()
              | SOME payLenInf =>
                  let
                    val () =
                      if isControl op0 andalso (not fin orelse IntInf.> (payLenInf, IntInf.fromInt 125)) then
                        HttpError.fail (HttpError.WebSocketError, "WS-CTRL", "WebSocket control frame fragmented or > 125 bytes")
                      else ()
                    val () =
                      if IntInf.> (payLenInf, IntInf.fromInt (#maxMessageBytes d)) then
                        HttpError.fail (HttpError.LimitExceeded, "WS-SIZE-LIMIT", "WebSocket frame exceeds maxMessageBytes")
                      else ()
                    val payLen = IntInf.toInt payLenInf
                    val maskLen = if masked then 4 else 0
                    val frameEnd = hdrAfterLen + maskLen + payLen
                  in
                    if frameEnd > total then ()
                    else
                      let
                        val rawPay = bufSubVector (#buf d, hdrAfterLen + maskLen, payLen)
                        val pay =
                          if masked then
                            xorMask (rawPay, bufSubVector (#buf d, hdrAfterLen, 4))
                          else rawPay
                        val () = #pos d := frameEnd
                        val () =
                          case op0 of
                            Ping => emit (PingMsg pay)
                          | Pong => emit (PongMsg pay)
                          | Close =>
                              if payLen = 0 then emit (CloseMsg {code = NONE, reason = ""})
                              else if payLen = 1 then HttpError.fail (HttpError.WebSocketError, "WS-CLOSE-LEN", "1-byte close payload")
                              else
                                let
                                  val code = Binary.getU16BE (pay, 0)
                                  val () =
                                    if isValidCloseCode code then ()
                                    else HttpError.fail (HttpError.WebSocketError, "WS-CLOSE-CODE", "invalid WebSocket close status code")
                                  val rsn = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (pay, 2, NONE)))
                                  val () =
                                    if Utf8.isValid rsn then ()
                                    else HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in WebSocket close reason")
                                in emit (CloseMsg {code = SOME code, reason = rsn}) end
                          | Continuation =>
                              (case !(#fragKind d) of
                                 NONE => HttpError.fail (HttpError.WebSocketError, "WS-CONT-UNEXP", "unexpected WebSocket continuation frame")
                               | SOME kind =>
                                   let val nextFrags = !(#fragCount d) + 1
                                   in
                                     if nextFrags > maxFragmentsPerMessage then
                                       HttpError.fail (HttpError.LimitExceeded, "WS-FRAG-LIMIT", "WebSocket message fragment count exceeded")
                                     else if ByteBuf.length (#fragBuf d) + payLen > #maxMessageBytes d then
                                       HttpError.fail (HttpError.LimitExceeded, "WS-MSG-LIMIT", "reassembled WebSocket message exceeds maxMessageBytes")
                                     else
                                       (#fragCount d := nextFrags;
                                        ByteBuf.pushBytes (#fragBuf d, pay);
                                        if fin then
                                          let val full = ByteBuf.toVector (#fragBuf d)
                                          in
                                            ByteBuf.clear (#fragBuf d);
                                            #fragKind d := NONE;
                                            #fragCount d := 0;
                                            if kind = Text then
                                              let val txt = Byte.bytesToString full
                                              in
                                                if Utf8.isValid txt then emit (TextMsg txt)
                                                else HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in WebSocket text frame")
                                              end
                                            else emit (BinaryMsg full)
                                          end
                                        else ())
                                   end)
                          | _ =>
                              (case !(#fragKind d) of
                                 SOME _ => HttpError.fail (HttpError.WebSocketError, "WS-INTERLEAVE", "new data frame during unfinished fragmented message")
                               | NONE =>
                                   if fin then
                                     if op0 = Text then
                                       let val txt = Byte.bytesToString pay
                                       in
                                         if Utf8.isValid txt then emit (TextMsg txt)
                                         else HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in WebSocket text frame")
                                       end
                                     else emit (BinaryMsg pay)
                                   else
                                     (ByteBuf.clear (#fragBuf d);
                                      ByteBuf.pushBytes (#fragBuf d, pay);
                                      #fragKind d := SOME op0;
                                      #fragCount d := 1))
                      in step () end
                  end
            end
        end
      val () = step ()
      val total = ByteBuf.length (#buf d)
      val off = !(#pos d)
      val () =
        if off >= total then (ByteBuf.clear (#buf d); #pos d := 0)
        else if off >= 4096 then
          let val rem = bufSubVector (#buf d, off, total - off)
          in ByteBuf.clear (#buf d); ByteBuf.pushBytes (#buf d, rem); #pos d := 0 end
        else ()
    in List.rev (!msgsRev) end
end
