(* PDF 1.7 and PDF 2.0 stream filter pipelines with bounded output and
   chain-depth protection against decompression bombs.

   Supports `FlateDecode` (`Fl`), `LZWDecode` (`LZW`), `ASCIIHexDecode` (`AHx`),
   `ASCII85Decode` (`A85`), `RunLengthDecode` (`RL`), `CCITTFaxDecode` (`CCF`),
   `DCTDecode` (`DCT`), identity `/Crypt`, and TIFF/PNG `/DecodeParms`
   predictors (ISO 32000-2 section 7.4).

   Area: Graphics *)
signature PDF_FILTER =
sig
  (* Resource limits guarding `decodeStream` against decompression and filter-chain bombs.

     `maxOutputBytes` caps the decoded byte length at every stage of the pipeline
     and `maxChainDepth` caps the number of chained filters in `/Filter`. *)
  type limits = {maxOutputBytes : int, maxChainDepth : int}

  (* Default stream decoding limits: 64 MiB output (`67108864` bytes) and chain depth `8`.

     Example: `#maxOutputBytes defaultLimits = 67108864 andalso #maxChainDepth defaultLimits = 8` *)
  val defaultLimits : limits

  (* `decodeStream lim (st, dict, raw)` decodes `raw` using `/Filter` and `/DecodeParms` from `dict`.

     Resolves indirect `/Filter` and `/DecodeParms` references through `st` and
     applies each filter in pipeline order under `lim`.

     Raises: `PdfCos.PdfError` with `PdfCos.LimitExceeded` if output exceeds
     `#maxOutputBytes lim` or filter count exceeds `#maxChainDepth lim`,
     `PdfCos.EncryptedDocument` on non-Identity `/Crypt`, or
     `PdfCos.InvalidStreamFilter` on unsupported filters or corrupt stream data. *)
  val decodeStream : limits -> PdfCos.store * (string * PdfCos.obj) list * Word8Vector.vector -> Word8Vector.vector

  (* `flateEncode {level, predictor} data` applies optional row prediction and ZLIB compresses `data`.

     Raises: `PdfCos.PdfError` with `PdfCos.InvalidStreamFilter` if `predictor` parameters
     are invalid or `data` is not aligned to the predictor row width.

     Example: `let val enc = flateEncode {level = Deflate.Default, predictor = NONE} (Byte.stringToBytes "PDF flate") in decodeStream defaultLimits (PdfCos.emptyStore, [("Filter", PdfCos.Name "FlateDecode")], enc) = Byte.stringToBytes "PDF flate" end` *)
  val flateEncode : {level : Deflate.level, predictor : Predictor.params option}
                    -> Word8Vector.vector -> Word8Vector.vector

  (* `asciiHexEncode data` encodes `data` as uppercase ASCII hexadecimal terminated by `>`.

     Example: `asciiHexDecode NONE (asciiHexEncode (Byte.stringToBytes "Hi!")) = Byte.stringToBytes "Hi!"` *)
  val asciiHexEncode : Word8Vector.vector -> Word8Vector.vector

  (* `asciiHexDecode maxOut data` decodes an `ASCIIHexDecode` stream up to `>` or EOF.

     Ignores PDF whitespace and pads a trailing odd nibble with `0`. Pass
     `SOME n` to cap decoded output at `n` bytes or `NONE` for no cap.

     Raises: `PdfCos.PdfError` with `PdfCos.LimitExceeded` if `maxOut` is exceeded
     or negative, or `PdfCos.InvalidStreamFilter` on invalid bytes. *)
  val asciiHexDecode : int option -> Word8Vector.vector -> Word8Vector.vector

  (* `ascii85Encode data` encodes `data` in Adobe ASCII85 format terminated by `~>`.

     Compresses aligned 4-byte zero blocks as `z` and pads trailing partial blocks
     without emitting `z`.

     Example: `ascii85Decode NONE (ascii85Encode (Byte.stringToBytes "Hello, PDF!")) = Byte.stringToBytes "Hello, PDF!"` *)
  val ascii85Encode : Word8Vector.vector -> Word8Vector.vector

  (* `ascii85Decode maxOut data` decodes an `ASCII85Decode` stream up to `~>` or EOF.

     Ignores PDF whitespace, expands `z` at tuple boundaries to four zero bytes,
     and pads a final 2-to-4-character group with `u`. Pass `SOME n` to cap
     decoded output at `n` bytes or `NONE` for no cap.

     Raises: `PdfCos.PdfError` with `PdfCos.LimitExceeded` if `maxOut` is exceeded
     or negative, or `PdfCos.InvalidStreamFilter` on malformed tuples or overflow. *)
  val ascii85Decode : int option -> Word8Vector.vector -> Word8Vector.vector
end
