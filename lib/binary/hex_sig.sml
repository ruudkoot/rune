(* Normalized hexadecimal codec (`lib/binary` `HEX`) aligned with `BASE64`:
   `Word8Vector.vector` primary (`encode`/`decode`), `string` suffixed
   (`encodeString`/`decodeString`).

   Area: Data structures, binary, and I/O *)
signature HEX =
sig
  (* `encode v` encodes `v` as lowercase hexadecimal text.

     Example: `Hex.encode (Word8Vector.fromList [0wxDE, 0wxAD]) = "dead"` *)
  val encode : Word8Vector.vector -> string

  (* `encodeUpper v` encodes `v` as uppercase hexadecimal text.

     Example: `Hex.encodeUpper (Word8Vector.fromList [0wxDE, 0wxAD]) = "DEAD"` *)
  val encodeUpper : Word8Vector.vector -> string

  (* `decode s` decodes even-length hexadecimal text `s` into bytes, or `NONE` if malformed. *)
  val decode : string -> Word8Vector.vector option

  (* `encodeString s` encodes raw bytes of `s` as lowercase hexadecimal text. *)
  val encodeString : string -> string

  (* `encodeStringUpper s` encodes raw bytes of `s` as uppercase hexadecimal text. *)
  val encodeStringUpper : string -> string

  (* `decodeString s` decodes hexadecimal text `s` into a raw byte string, or `NONE`. *)
  val decodeString : string -> string option

  (* `digitVal c` returns `SOME (0..15)` for an ASCII hex digit `c`, or `NONE`. *)
  val digitVal : char -> int option

  (* `isDigit c` is `true` iff `c` is an ASCII hexadecimal digit. *)
  val isDigit : char -> bool
end
