(* Lossless 0-based UTF-8 byte spans and O(log n) checkpointed offset mapping.

   Area: Machine learning, NLP, and vision

   See also: `NLP_DOC`, `NLP_ERROR` *)
signature NLP_SPAN =
sig
  (* Half-open `[startByte, endByte)` byte range into a UTF-8 string. *)
  type byte_span = {
    startByte : int,
    endByte : int
  }

  (* Half-open `[startChar, endChar)` Unicode scalar range. *)
  type char_span = {
    startChar : int,
    endChar : int
  }

  (* Checkpointed O(log n) index mapping UTF-8 bytes, Unicode scalars, UTF-16 code units, and lines. *)
  type offset_map

  (* `byteSpan (lo, hi)` constructs a validated `byte_span` with `0 <= lo <= hi`.

     Raises: `NlpError.Error` with `Format` if `lo < 0` or `hi < lo`.

     Example: `NlpSpan.byteSpan (2, 5) = {startByte = 2, endByte = 5}` *)
  val byteSpan : int * int -> byte_span

  (* `charSpan (lo, hi)` constructs a validated `char_span` with `0 <= lo <= hi`.

     Raises: `NlpError.Error` with `Format` if `lo < 0` or `hi < lo`.

     Example: `NlpSpan.charSpan (1, 4) = {startChar = 1, endChar = 4}` *)
  val charSpan : int * int -> char_span

  (* `buildOffsetMap s` indexes UTF-8 scalar, UTF-16, and line checkpoints across `s`.

     Example: `NlpSpan.charLength (NlpSpan.buildOffsetMap "a\240\159\152\128b") = 3` *)
  val buildOffsetMap : string -> offset_map

  (* `byteLength om` returns the total UTF-8 byte length of the indexed string.

     Example: `NlpSpan.byteLength (NlpSpan.buildOffsetMap "\240\159\152\128") = 4` *)
  val byteLength : offset_map -> int

  (* `charLength om` returns the total Unicode scalar count of the indexed string. *)
  val charLength : offset_map -> int

  (* `utf16Length om` returns the total UTF-16 code unit count, counting astral scalars as two.

     Example: `NlpSpan.utf16Length (NlpSpan.buildOffsetMap "\240\159\152\128") = 2` *)
  val utf16Length : offset_map -> int

  (* `slice (s, sp)` extracts the substring of `s` covered by `sp`.

     Raises: `Subscript` if `sp` is out of bounds for `s`.

     Example: `NlpSpan.slice ("hello world", {startByte = 6, endByte = 11}) = "world"` *)
  val slice : string * byte_span -> string

  (* `byteToChar (om, byteOff)` converts 0-based UTF-8 byte offset `byteOff` to a 0-based scalar index.

     Raises: `Subscript` if `byteOff < 0` or `byteOff > byteLength om`.

     Example: `NlpSpan.byteToChar (NlpSpan.buildOffsetMap "\240\159\152\128x", 4) = 1` *)
  val byteToChar : offset_map * int -> int

  (* `charToByte (om, charOff)` converts 0-based scalar index `charOff` to a 0-based UTF-8 byte offset.

     Raises: `Subscript` if `charOff < 0` or `charOff > charLength om`.

     Example: `NlpSpan.charToByte (NlpSpan.buildOffsetMap "\240\159\152\128x", 1) = 4` *)
  val charToByte : offset_map * int -> int

  (* `byteToUtf16 (om, byteOff)` converts 0-based UTF-8 byte offset `byteOff` to a 0-based UTF-16 offset.

     Raises: `Subscript` if `byteOff < 0` or `byteOff > byteLength om`.

     Example: `NlpSpan.byteToUtf16 (NlpSpan.buildOffsetMap "\240\159\152\128x", 4) = 2` *)
  val byteToUtf16 : offset_map * int -> int

  (* `utf16ToByte (om, utf16Off)` converts 0-based UTF-16 offset `utf16Off` to a 0-based UTF-8 byte offset.

     Raises: `Subscript` if `utf16Off < 0` or `utf16Off > utf16Length om`.

     Example: `NlpSpan.utf16ToByte (NlpSpan.buildOffsetMap "\240\159\152\128x", 2) = 4` *)
  val utf16ToByte : offset_map * int -> int

  (* `byteToLineCol (om, byteOff)` returns 1-based `{line, col}` counting scalar columns on the line.

     Raises: `Subscript` if `byteOff < 0` or `byteOff > byteLength om`.

     Example: `NlpSpan.byteToLineCol (NlpSpan.buildOffsetMap "ab\nc", 3) = {line = 2, col = 1}` *)
  val byteToLineCol : offset_map * int -> {line : int, col : int}

  (* `byteToSourcePos (om, byteOff)` builds a `SourcePos.pos` for byte offset `byteOff`.

     Raises: `Subscript` if `byteOff < 0` or `byteOff > byteLength om`.

     Example: `#line (NlpSpan.byteToSourcePos (NlpSpan.buildOffsetMap "ab\nc", 3)) = 2` *)
  val byteToSourcePos : offset_map * int -> SourcePos.pos

  (* `byteToSourceSpan (om, source, sp)` converts `sp` and optional `source` name into a `SourcePos.span`.

     Raises: `Subscript` if `sp` endpoints are out of bounds for `om`.

     Example: `#source (NlpSpan.byteToSourceSpan (NlpSpan.buildOffsetMap "ab\nc", SOME "foo.txt", {startByte = 0, endByte = 2})) = SOME "foo.txt"` *)
  val byteToSourceSpan : offset_map * string option * byte_span -> SourcePos.span

  (* `byteSpanToCharSpan (om, sp)` converts a `byte_span` to the corresponding `char_span`.

     Raises: `Subscript` if `sp` endpoints are out of bounds for `om`.

     Example: `NlpSpan.byteSpanToCharSpan (NlpSpan.buildOffsetMap "\240\159\152\128x", {startByte = 4, endByte = 5}) = {startChar = 1, endChar = 2}` *)
  val byteSpanToCharSpan : offset_map * byte_span -> char_span

  (* `charSpanToByteSpan (om, sp)` converts a `char_span` to the corresponding `byte_span`.

     Raises: `Subscript` if `sp` endpoints are out of bounds for `om`.

     Example: `NlpSpan.charSpanToByteSpan (NlpSpan.buildOffsetMap "\240\159\152\128x", {startChar = 1, endChar = 2}) = {startByte = 4, endByte = 5}` *)
  val charSpanToByteSpan : offset_map * char_span -> byte_span
end
