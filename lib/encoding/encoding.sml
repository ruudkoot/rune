(* Implements: ENCODING *)
structure Encoding :> ENCODING =
struct
  datatype scheme = datatype EncodingCore.scheme
  datatype error_mode = datatype EncodingCore.error_mode
  datatype encode_error_mode = datatype EncodingCore.encode_error_mode
  datatype bom = datatype EncodingCore.bom

  exception EncodingError of {
    offset : int,
    scheme : scheme,
    message : string
  }

  fun wrap f x =
    f x handle EncodingCore.CoreError {offset, scheme, message} =>
      raise EncodingError {offset = offset, scheme = scheme, message = message}

  val fromName = EncodingCore.fromName
  val fromWhatwgLabel = EncodingCore.fromWhatwgLabel
  val name = EncodingCore.name
  val isAsciiCompatible = EncodingCore.isAsciiCompatible
  val sniffBom = EncodingCore.sniffBom
  val bomBytes = EncodingCore.bomBytes

  type decoder = EncodingCore.decoder

  val decoder = EncodingCore.decoder
  val decoderWith = EncodingCore.decoderWith
  fun decodeChunk arg = wrap EncodingCore.decodeChunk arg
  fun finishDecode d = wrap EncodingCore.finishDecode d
  fun decodeBytes arg = wrap EncodingCore.decodeBytes arg
  fun decodeBytesWith arg = wrap EncodingCore.decodeBytesWith arg
  fun decodeWithBom arg = wrap EncodingCore.decodeWithBom arg
  fun encodeString (s, text) = wrap EncodingCore.encodeStringWith (s, EncodeFatal, text)
  fun encodeStringWith arg = wrap EncodingCore.encodeStringWith arg
end
