(* RFC 1951 DEFLATE compression and bounded decompression backed by `DeflateCore`.

   Implements: DEFLATE *)
structure Deflate :> DEFLATE =
struct
  datatype level = datatype DeflateCore.level

  exception CompressError = DeflateCore.CompressError

  val defaultMaxOutput = DeflateCore.defaultMaxOutput
  val compress = DeflateCore.compress
  val decompress = DeflateCore.decompress
  val decompressWith = DeflateCore.decompressWith
  val decompressWithLimit = DeflateCore.decompressWithLimit
  val decompressSlice = DeflateCore.decompressSlice
  val decompressSliceWith = DeflateCore.decompressSliceWith
end
