(* ITU-T T.4 (Group 3) and ITU-T T.6 (Group 4) bilevel facsimile codec.

   Supports Modified Huffman 1D (TIFF Tag 2, CCITTRLE), Group 3 1D and 2D
   (TIFF Tag 3; PDF K >= 0), and Group 4 MMR (TIFF Tag 4; PDF K < 0), with
   configurable bit polarity (`blackIs1`), `FillOrder = 2` bit reversal
   (`lsbFirst`), and bounded output against decompression bombs.

   Area: Compression and archives *)
signature CCITT =
sig
  (* CCITT bilevel facsimile compression mode. *)
  datatype mode =
      ModifiedHuffman1D  (* TIFF Tag 2 (CCITTRLE): byte-aligned 1D runs with no EOL codes. *)
    | Group3_1D          (* ITU-T T.4 1D (TIFF Tag 3; PDF K = 0). *)
    | Group3_2D of int   (* ITU-T T.4 mixed 1D/2D (TIFF Tag 3; PDF K > 0) with K-factor parameter. *)
    | Group4             (* ITU-T T.6 2D MMR (TIFF Tag 4; PDF K < 0). *)

  (* Codec parameters for CCITT bilevel bitmaps and streams.

     Uncompressed scanlines are packed 1-bit MSB-first rows of
     `(columns + 7) div 8` bytes, with trailing unused bits in the final byte
     of each row zeroed on decode. `blackIs1 = true` maps bit 1 to black and
     bit 0 to white (TIFF WhiteIsZero); `blackIs1 = false` maps bit 0 to black
     and bit 1 to white (PDF default `/BlackIs1 false` and TIFF BlackIsZero).
     When `rows = NONE`, `decode` runs until EOFB, RTC, or clean end of stream
     within `maxOutput`. `endOfLine` emits and expects EOL codes in Group 3;
     `encodedByteAlign` aligns encoded scanlines to byte boundaries;
     `endOfBlock` appends and accepts trailing RTC or EOFB markers; `lsbFirst`
     reverses bits within each compressed byte (TIFF `FillOrder = 2`). *)
  type params = {
    mode : mode,
    columns : int,
    rows : int option,
    blackIs1 : bool,
    endOfLine : bool,
    encodedByteAlign : bool,
    endOfBlock : bool,
    lsbFirst : bool,
    maxOutput : int option
  }

  (* `defaultGroup4 {columns, rows}` builds default Group 4 parameters with `blackIs1 = false`.

     Sets `mode = Group4`, `endOfLine = false`, `encodedByteAlign = false`,
     `endOfBlock = true`, `lsbFirst = false`, and `maxOutput = SOME Deflate.defaultMaxOutput`.

     Example: `#mode (defaultGroup4 {columns = 16, rows = SOME 2}) = Group4 andalso not (#blackIs1 (defaultGroup4 {columns = 16, rows = SOME 2}))` *)
  val defaultGroup4 : {columns : int, rows : int option} -> params

  (* `defaultGroup3 {columns, rows}` builds default Group 3 1D parameters with `blackIs1 = false`.

     Sets `mode = Group3_1D`, `endOfLine = true`, `encodedByteAlign = false`,
     `endOfBlock = true`, `lsbFirst = false`, and `maxOutput = SOME Deflate.defaultMaxOutput`.

     Example: `#mode (defaultGroup3 {columns = 16, rows = SOME 2}) = Group3_1D andalso #endOfLine (defaultGroup3 {columns = 16, rows = SOME 2})` *)
  val defaultGroup3 : {columns : int, rows : int option} -> params

  (* `decode p data` decompresses a CCITT stream `data` into packed 1-bit scanlines.

     Each decoded scanline occupies `(columns + 7) div 8` bytes with MSB as the
     leftmost pixel and any unused trailing bits zeroed.

     Raises: `Deflate.CompressError` on invalid parameters (`"CCITT-PARAM"`),
     negative `maxOutput` (`"INVALID-LIMIT"`), exceeded `maxOutput`
     (`"OUTPUT-LIMIT"`), truncated streams (`"TRUNCATED"`), or invalid codes.

     Example: `let val p = defaultGroup4 {columns = 16, rows = SOME 2} val img = Word8Vector.fromList [0wxFF, 0wx00, 0wxAA, 0wx55] in decode p (encode p img) = img end` *)
  val decode : params -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith maxOut p data` decompresses a CCITT stream bounded by `IntInf.int option` `maxOut`. *)
  val decompressWith : IntInf.int option -> params -> Word8Vector.vector -> Word8Vector.vector

  (* `encode p data` compresses packed 1-bit scanlines `data` according to `p`.

     The input byte length must be a multiple of `(columns + 7) div 8` and match
     `rows` when `SOME r` is given.

     Raises: `Deflate.CompressError` on invalid parameters or mismatched input
     length (`"CCITT-PARAM"`). *)
  val encode : params -> Word8Vector.vector -> Word8Vector.vector
end
