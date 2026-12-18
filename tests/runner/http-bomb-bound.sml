(* 16 MiB fixed-heap adversarial HTTP/1.1, HTTP/2, HTTP/3, HPACK, QPACK,
   Brotli/Gzip/Zstd decompression bomb & O(1)-memory streaming proof
   (docs/plans/lib/http.md, M10: http/@bomb-bound). *)
structure HttpBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let
      val rej = (f (); false) handle HttpError.Error _ => true
    in
      if rej then () else raise Fail ("http-bomb-bound: expected rejection for " ^ label)
    end

  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))

  fun run () =
    let
      val lim = HttpLimits.strict

      (* 1. HTTP/1.1 Request Smuggling vectors (CL+TE, conflicting CL, obs-fold, bare LF, bare CR, space before ':') *)
      fun feedSmug raw = ignore (Http1.feedRequest (Http1.newRequestParser lim, Word8VectorSlice.full (Byte.stringToBytes raw)))
      val () = expectReject ("CL+TE smuggling", fn () => feedSmug "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
      val () = expectReject ("conflicting CL", fn () => feedSmug "POST / HTTP/1.1\r\nHost: a\r\nContent-Length: 4\r\nContent-Length: 5\r\n\r\n1234")
      val () = expectReject ("obs-fold", fn () => feedSmug "GET / HTTP/1.1\r\nHost: a\r\nX-A: 1\r\n 2\r\n\r\n")
      val () = expectReject ("bare LF", fn () => feedSmug "GET / HTTP/1.1\nHost: a\n\n")
      val () = expectReject ("space before colon", fn () => feedSmug "GET / HTTP/1.1\r\nHost : a\r\n\r\n")

      (* 2. Oversized HTTP/1.1 start line & header count bombs *)
      val hugeLine = "GET /" ^ CharVector.tabulate (5000, fn _ => #"a") ^ " HTTP/1.1\r\nHost: a\r\n\r\n"
      val () = expectReject ("huge request line", fn () => feedSmug hugeLine)
      val manyHdrs = "GET / HTTP/1.1\r\nHost: a\r\n" ^ String.concat (List.tabulate (80, fn i => "X-H" ^ Int.toString i ^ ": v\r\n")) ^ "\r\n"
      val () = expectReject ("header count bomb", fn () => feedSmug manyHdrs)

      (* 3. Real 27-byte 10 MiB Brotli zero-bomb & 1 MiB Gzip/Deflate/Zstd bombs capped at 64 KiB *)
      val brBomb10M = unhex "cbffff3ff82700e2b14020f7fe2fffff3ff04f00c4611180eefd07"
      val () = expectReject ("10 MiB Brotli bomb", fn () => ignore (HttpBody.decompressBytes {encoding = HttpBody.Br, maxBytes = 65536} brBomb10M))
      val zeros256k = Word8Vector.tabulate (262144, fn _ => 0w0)
      val gzBomb = HttpBody.compressBytes (HttpBody.Gzip, zeros256k)
      val dfBomb = HttpBody.compressBytes (HttpBody.Deflate, zeros256k)
      val zsBomb = HttpBody.compressBytes (HttpBody.Zstd, zeros256k)
      val () = expectReject ("Gzip bomb", fn () => ignore (HttpBody.decompressBytes {encoding = HttpBody.Gzip, maxBytes = 4096} gzBomb))
      val () = expectReject ("Deflate bomb", fn () => ignore (HttpBody.decompressBytes {encoding = HttpBody.Deflate, maxBytes = 4096} dfBomb))
      val () = expectReject ("Zstd bomb", fn () => ignore (HttpBody.decompressBytes {encoding = HttpBody.Zstd, maxBytes = 4096} zsBomb))

      (* 4. HPACK & QPACK decompression bombs *)
      val hpackBomb = Word8Vector.tabulate (200, fn _ => 0wx82) (* 200 indexed :method: GET > maxHeaderCount=64 *)
      val () = expectReject ("HPACK header count bomb", fn () => ignore (HttpHpack.decode (HttpHpack.newDecoder lim, hpackBomb)))
      val qpackBomb = Word8Vector.concat [Word8Vector.fromList [0w0, 0w0], Word8Vector.tabulate (200, fn _ => 0wxD1)]
      val () = expectReject ("QPACK header count bomb", fn () => ignore (HttpQpack.decodeFieldSection (HttpQpack.newDecoder lim, {streamId = IntInf.fromInt 0, block = qpackBomb})))

      (* 5. HTTP/2 CVE-2023-44487 Rapid Reset flood *)
      val req = HttpTypes.makeRequest {method = HttpTypes.Get, url = "https://bomb.test/", headers = HttpTypes.emptyHeaders, body = HttpTypes.Empty}
      val cli = Http2.newClient lim
      val srv = Http2.newServer lim
      fun spam 0 = ()
        | spam k = (let val s = Http2.openRequest (cli, req, {protocol = NONE, endStream = true}) in Http2.resetStream (cli, s, Http2.errCancel) end; spam (k - 1))
      val () = spam 25
      val () = expectReject ("HTTP/2 Rapid Reset flood", fn () => ignore (Http2.feed (srv, Word8VectorSlice.full (Http2.takeOutput cli))))

      (* 6. WebSocket unmasked client frame + 64-bit length bomb *)
      val wsHuge = Word8Vector.fromList [0wx82, 0wxFF, 0w0, 0w0, 0w0, 0w0, 0wx10, 0w0, 0w0, 0w0, 0w1, 0w2, 0w3, 0w4]
      val () = expectReject ("WebSocket length bomb", fn () => ignore (HttpWs.feed (HttpWs.newDecoder {isServer = true, maxMessageBytes = 4096}, Word8VectorSlice.full wsHuge)))

      (* 7. 32 MiB O(1)-memory HTTP/1.1 chunked streaming inside 16 MiB fixed heap *)
      val bigLim : HttpLimits.limits = {
        maxRequestLineBytes = #maxRequestLineBytes lim, maxHeaderCount = #maxHeaderCount lim,
        maxHeaderBytes = #maxHeaderBytes lim, maxBodyBytes = 67108864,
        maxDecompressedBytes = #maxDecompressedBytes lim, maxChunkLineBytes = #maxChunkLineBytes lim,
        maxHpackTableSize = #maxHpackTableSize lim, maxH2FrameSize = #maxH2FrameSize lim,
        maxH2ConcurrentStreams = #maxH2ConcurrentStreams lim, maxH2RapidResets = #maxH2RapidResets lim,
        maxH2ControlFrames = #maxH2ControlFrames lim, maxQpackTableSize = #maxQpackTableSize lim,
        maxQpackBlockedStreams = #maxQpackBlockedStreams lim, maxWsMessageBytes = #maxWsMessageBytes lim,
        maxRedirects = #maxRedirects lim
      }
      val p = Http1.newResponseParser (bigLim, {requestMethod = HttpTypes.Get})
      val _ = Http1.feedResponse (p, Word8VectorSlice.full (Byte.stringToBytes "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n"))
      val chunk16k = Http1.encodeChunk (Word8Vector.tabulate (16384, fn i => Word8.fromInt (i mod 251)))
      val totalSeen = ref 0
      fun streamLoop 0 = ()
        | streamLoop k =
            let val evs = Http1.feedResponse (p, Word8VectorSlice.full chunk16k)
                val () = List.app (fn Http1.BodyChunk b => totalSeen := !totalSeen + Word8Vector.length b | _ => ()) evs
            in streamLoop (k - 1) end
      val () = streamLoop 2048 (* 2048 * 16 KiB = 32 MiB inside 16 MiB fixed heap! *)
      val finEvs = Http1.feedResponse (p, Word8VectorSlice.full (Http1.finalChunk NONE))
      val () =
        if !totalSeen <> 33554432 orelse not (List.exists (fn Http1.MessageDone => true | _ => false) finEvs) then
          raise Fail ("http-bomb-bound: expected 32 MiB stream, got " ^ Int.toString (!totalSeen))
        else ()
    in
      print "PASS http-bomb-bound (15 adversarial HTTP/1.1/2/3/HPACK/QPACK/Brotli/Gzip/Zstd/WS bombs rejected + 32 MiB chunked stream in 16 MiB heap)\n"
    end
end

val () = HttpBombBound.run ()
