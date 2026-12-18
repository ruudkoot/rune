(* HttpLimits: Explicit DoS, framing, decompression, and protocol flood bounds
   (docs/plans/lib/http.md, M4).

   Implements: HTTP_LIMITS *)
structure HttpLimits :> HTTP_LIMITS =
struct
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

  val defaults : limits = {
    maxRequestLineBytes = 8192,
    maxHeaderCount = 128,
    maxHeaderBytes = 65536,
    maxBodyBytes = 16777216,
    maxDecompressedBytes = 16777216,
    maxChunkLineBytes = 4096,
    maxHpackTableSize = 4096,
    maxH2FrameSize = 16384,
    maxH2ConcurrentStreams = 100,
    maxH2RapidResets = 100,
    maxH2ControlFrames = 1000,
    maxQpackTableSize = 4096,
    maxQpackBlockedStreams = 16,
    maxWsMessageBytes = 4194304,
    maxRedirects = 10
  }

  val strict : limits = {
    maxRequestLineBytes = 4096,
    maxHeaderCount = 64,
    maxHeaderBytes = 16384,
    maxBodyBytes = 1048576,
    maxDecompressedBytes = 1048576,
    maxChunkLineBytes = 1024,
    maxHpackTableSize = 4096,
    maxH2FrameSize = 16384,
    maxH2ConcurrentStreams = 32,
    maxH2RapidResets = 20,
    maxH2ControlFrames = 200,
    maxQpackTableSize = 4096,
    maxQpackBlockedStreams = 8,
    maxWsMessageBytes = 1048576,
    maxRedirects = 5
  }
end
