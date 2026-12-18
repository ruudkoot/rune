(* Explicit memory, header, framing, decompression, and DoS bounds enforced
   across HTTP/1.1, HTTP/2, HTTP/3, WebSocket, client, and server engines.

   Area: Networking and protocols

   See also: `HTTP_ERROR`, `HTTP_TYPES` *)
signature HTTP_LIMITS =
sig
  (* Comprehensive safety bounds record enforced by all HTTP engines. *)
  type limits = {
    maxRequestLineBytes : int,
    maxHeaderCount : int,
    maxHeaderBytes : int,
    maxBodyBytes : int,
    maxDecompressedBytes : int,
    maxChunkLineBytes : int,
    maxHpackTableSize : int,
    maxH2FrameSize : int,
    maxH2ConcurrentStreams : int,
    maxH2RapidResets : int,
    maxH2ControlFrames : int,
    maxQpackTableSize : int,
    maxQpackBlockedStreams : int,
    maxWsMessageBytes : int,
    maxRedirects : int
  }

  (* Production-safe defaults (128 headers, 64 KiB header bytes, 16 MiB body and decompression caps, 100 rapid resets, 10 redirects).

     Example: `#maxHeaderCount HttpLimits.defaults = 128` *)
  val defaults : limits

  (* Tight limits suitable for adversarial / untrusted public endpoints and 16 MiB bounded-heap tests.

     Example: `#maxBodyBytes HttpLimits.strict <= #maxBodyBytes HttpLimits.defaults` *)
  val strict : limits
end
