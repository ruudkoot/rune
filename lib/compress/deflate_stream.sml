(* Constant-memory streaming RFC 1951 DEFLATE compression and decompression,
   plus opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decode.

   Implements: DEFLATE_STREAM *)
structure DeflateStream :> DEFLATE_STREAM =
struct
  type inflater = DeflateCore.inflater
  type deflater = DeflateCore.deflater
  type stats = DeflateCore.stats
  type inflate_options = DeflateCore.inflate_options

  val defaultInflateOptions = DeflateCore.defaultInflateOptions
  val newInflater = DeflateCore.newInflater
  val inflateChunk = DeflateCore.inflateChunk
  val inflateInto = DeflateCore.inflateInto
  val finishInflate = DeflateCore.finishInflate
  val inflaterStats = DeflateCore.inflaterStats
  val decompressDeflate64Slice = DeflateCore.decompressDeflate64Slice

  fun toCoreLevel Deflate.Store = DeflateCore.Store
    | toCoreLevel Deflate.Fast = DeflateCore.Fast
    | toCoreLevel Deflate.Default = DeflateCore.Default
    | toCoreLevel Deflate.Best = DeflateCore.Best

  fun newDeflater level = DeflateCore.newDeflater (toCoreLevel level)
  val deflateChunk = DeflateCore.deflateChunk
  val flushDeflate = DeflateCore.flushDeflate
  val finishDeflate = DeflateCore.finishDeflate
  val deflaterStats = DeflateCore.deflaterStats
end
