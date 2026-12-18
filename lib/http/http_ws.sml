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
    fragBuf : ByteBuf.t
  }

  val wsGuid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

  fun toLower s = String.map Char.toLower s

  fun computeAcceptKey (key : string) : string =
    let val sha = Sha1.digest (key ^ wsGuid)
    in Base64.encode (Byte.stringToBytes sha) end

  fun generateClientKey (rng : CryptoRandom.source) : string =
    Base64.encode (CryptoRandom.bytes rng 16)

  fun clientUpgradeHeaders {key, protocols} : HttpTypes.headers =
    let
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
      val upg = Option.map toLower (HttpTypes.getHeader (requestHeaders, "upgrade"))
      val ver = HttpTypes.getHeader (requestHeaders, "sec-websocket-version")
      val key = HttpTypes.getHeader (requestHeaders, "sec-websocket-key")
    in
      case (upg, ver, key) of
        (SOME "websocket", SOME "13", SOME k) =>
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
      | _ => NONE
    end

  fun verifyServerUpgrade {responseStatus, responseHeaders, expectedKey} : bool =
    responseStatus = HttpTypes.statusSwitchingProtocols
    andalso Option.map toLower (HttpTypes.getHeader (responseHeaders, "upgrade")) = SOME "websocket"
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

  fun encodeFrame ({fin, opcode, masked, maskKey, payload} : frame) : Word8Vector.vector =
    let
      val len = Word8Vector.length payload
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
          TextMsg s => (Text, Byte.stringToBytes s)
        | BinaryMsg b => (Binary, b)
        | PingMsg b => (Ping, b)
        | PongMsg b => (Pong, b)
        | CloseMsg {code, reason} =>
            (case code of
               NONE => (Close, Word8Vector.fromList [])
             | SOME c =>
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
    fragBuf = ByteBuf.new 1024
  }

  fun feed (d : decoder, sl : Word8VectorSlice.slice) : message list =
    let
      val () = if Word8VectorSlice.length sl > 0 then ByteBuf.pushSlice (#buf d, sl) else ()
      val msgsRev = ref ([] : message list)
      fun emit m = msgsRev := m :: !msgsRev
      fun step () =
        let
          val total = ByteBuf.length (#buf d)
          val off = !(#pos d)
          val avail = total - off
        in
          if avail < 2 then ()
          else
            let
              val v = ByteBuf.toVector (#buf d)
              val b0 = Word8.toInt (Word8Vector.sub (v, off))
              val b1 = Word8.toInt (Word8Vector.sub (v, off + 1))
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
                  else (SOME (IntInf.fromInt (Binary.getU16BE (v, off + 2))), off + 4)
                else
                  if avail < 10 then (NONE, off)
                  else
                    let val u64 = Binary.getU64BE (v, off + 2)
                    in
                      if IntInf.>= (u64, IntInf.<< (IntInf.fromInt 1, 0w63)) then
                        HttpError.fail (HttpError.WebSocketError, "WS-LEN-MSB", "64-bit WebSocket length MSB must be 0")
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
                        val rawPay = Word8VectorSlice.vector (Word8VectorSlice.slice (v, hdrAfterLen + maskLen, SOME payLen))
                        val pay =
                          if masked then
                            xorMask (rawPay, Word8VectorSlice.vector (Word8VectorSlice.slice (v, hdrAfterLen, SOME 4)))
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
                                  val rsn = Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (pay, 2, NONE)))
                                  val () =
                                    if Utf8.isValid rsn then ()
                                    else HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in WebSocket close reason")
                                in emit (CloseMsg {code = SOME code, reason = rsn}) end
                          | Continuation =>
                              (case !(#fragKind d) of
                                 NONE => HttpError.fail (HttpError.WebSocketError, "WS-CONT-UNEXP", "unexpected WebSocket continuation frame")
                               | SOME kind =>
                                   if ByteBuf.length (#fragBuf d) + payLen > #maxMessageBytes d then
                                     HttpError.fail (HttpError.LimitExceeded, "WS-MSG-LIMIT", "reassembled WebSocket message exceeds maxMessageBytes")
                                   else
                                     (ByteBuf.pushBytes (#fragBuf d, pay);
                                      if fin then
                                        let val full = ByteBuf.toVector (#fragBuf d)
                                        in
                                          ByteBuf.clear (#fragBuf d); #fragKind d := NONE;
                                          if kind = Text then
                                            let val txt = Byte.bytesToString full
                                            in
                                              if Utf8.isValid txt then emit (TextMsg txt)
                                              else HttpError.fail (HttpError.WebSocketError, "WS-UTF8", "invalid UTF-8 in WebSocket text frame")
                                            end
                                          else emit (BinaryMsg full)
                                        end
                                      else ()))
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
                                      #fragKind d := SOME op0))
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
          let val v = ByteBuf.toVector (#buf d)
          in ByteBuf.clear (#buf d); ByteBuf.pushSlice (#buf d, Word8VectorSlice.slice (v, off, NONE)); #pos d := 0 end
        else ()
    in List.rev (!msgsRev) end
end
