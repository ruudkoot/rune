(* Fast hexadecimal byte and digit codecs (moved from `lib/digest` into `lib/binary`).

   Area: Data structures and binary *)
signature HEX =
sig
  (* `fromBytes s` encodes raw byte string `s` as lower-case hexadecimal.

     Example: `Hex.fromBytes "\001\171" = "01ab"` *)
  val fromBytes : string -> string

  (* `fromBytesUpper s` encodes raw byte string `s` as upper-case hexadecimal.

     Example: `Hex.fromBytesUpper "\001\171" = "01AB"` *)
  val fromBytesUpper : string -> string

  (* `toBytes h` decodes even-length case-insensitive hexadecimal `h` to a byte string, or `NONE`.

     Law: `Hex.toBytes (Hex.fromBytes s) = SOME s`

     Example: `Hex.toBytes "01AB" = SOME "\001\171" andalso Hex.toBytes "1" = NONE` *)
  val toBytes : string -> string option

  (* `encodeBytes v` encodes `Word8Vector.vector` `v` as lower-case hexadecimal. *)
  val encodeBytes : Word8Vector.vector -> string

  (* `encodeBytesUpper v` encodes `Word8Vector.vector` `v` as upper-case hexadecimal. *)
  val encodeBytesUpper : Word8Vector.vector -> string

  (* `decodeBytes h` decodes even-length case-insensitive hexadecimal `h` into `Word8Vector.vector`, or `NONE`. *)
  val decodeBytes : string -> Word8Vector.vector option

  (* `digitVal c` returns `SOME n` (`0..15`) if `c` is an ASCII hex digit, or `NONE`.

     Example: `Hex.digitVal #"f" = SOME 15 andalso Hex.digitVal #"G" = NONE` *)
  val digitVal : char -> int option

  (* `isDigit c` is `true` iff `c` is an ASCII hexadecimal digit (`0-9`, `a-f`, `A-F`). *)
  val isDigit : char -> bool
end
