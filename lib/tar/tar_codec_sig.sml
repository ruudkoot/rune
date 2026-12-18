(* Outer compression auto-detection and streaming wrap/unwrap for `lib/tar`.

   Supports `Uncompressed`, `Gzip`, `Bzip2`, `Xz`, `Zstd`, `Lz4`, `Lzma`, and
   Unix `.Z` (`compress`) with unified bomb caps.

   Area: Compression and archives *)
signature TAR_CODEC =
sig
  (* Outer compression format wrapping a TAR byte stream. *)
  datatype compression =
      Uncompressed
    | Gzip of Deflate.level
    | Bzip2 of int
    | Xz of Xz.encode_options
    | Zstd of Zstd.encode_options
    | Lz4 of Lz4.encode_options
    | Lzma of Lzma.encode_options
    | UnixCompress

  (* Mutable streaming outer decoder state. *)
  type decoder

  (* Mutable streaming outer encoder state. *)
  type encoder

  (* Bounds enforced during outer stream decompression. *)
  type decode_limits = {
    maxStreamBytes : IntInf.int option,
    maxDictSize : int,
    maxLz4BlockSize : int
  }

  (* Default decode limits: `maxStreamBytes = SOME 1 GiB`, `maxDictSize = 64 MiB`, `maxLz4BlockSize = 4 MiB`. *)
  val defaultDecodeLimits : decode_limits

  (* `compressionName c` returns a short display name (`"none"`, `"gzip"`, `"bzip2"`, `"xz"`, `"zstd"`, `"lz4"`, `"lzma"`, `"compress"`). *)
  val compressionName : compression -> string

  (* `detectCompression headerBytes` sniffs outer compression from the leading magic bytes (first >= 6 bytes).

     Example: `compressionName (detectCompression (Gzip.compress Deflate.Default (Byte.stringToBytes "tar"))) = "gzip"` *)
  val detectCompression : Word8Vector.vector -> compression

  (* `compressionFromPath path` infers outer compression from common tarball suffixes.

     Recognizes `.tar.gz`, `.tgz`, `.tar.xz`, `.txz`, `.tar.bz2`, `.tar.zst`,
     `.tar.lz4`, `.tar.lzma`, `.tar.Z`, `.taz`, and `.tar`.

     Example: `compressionName (compressionFromPath "release.tar.xz") = "xz"` *)
  val compressionFromPath : string -> compression

  (* `compressBytes c data` wraps raw TAR bytes `data` in outer compression `c`. *)
  val compressBytes : compression -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressBytes {compression, limits} data` unwraps outer compression `compression` under `limits`. *)
  val decompressBytes : {compression : compression, limits : decode_limits} -> Word8Vector.vector -> Word8Vector.vector

  (* `newDecoder {compression, limits}` allocates a streaming outer decoder for `compression`. *)
  val newDecoder : {compression : compression, limits : decode_limits} -> decoder

  (* `decodeChunk (dec, sl)` feeds compressed bytes `sl` and returns decoded TAR bytes + completion flag. *)
  val decodeChunk : decoder * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `finishDecode dec` asserts clean stream termination and verified outer checksums. *)
  val finishDecode : decoder -> unit

  (* `newEncoder c` allocates a streaming outer encoder for `c`. *)
  val newEncoder : compression -> encoder

  (* `encodeChunk (enc, sl)` feeds raw TAR bytes `sl` and returns compressed output chunks. *)
  val encodeChunk : encoder * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishEncode enc` flushes the outer stream, writes its footer/checksum, and seals `enc`. *)
  val finishEncode : encoder -> Word8Vector.vector
end
