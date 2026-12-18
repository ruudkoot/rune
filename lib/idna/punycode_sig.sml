(* RFC 3492 Punycode: Bootstring encoding of Unicode code points as ASCII
   strings for Internationalized Domain Names (IDNA).

   `Punycode` implements the exact Bootstring parameters and algorithms of
   RFC 3492 sections 5 and 6 (`base = 36`, `tmin = 1`, `tmax = 26`,
   `skew = 38`, `damp = 700`, `initial_bias = 72`, `initial_n = 128`,
   delimiter `"-"`), without adding or stripping the `"xn--"` ACE prefix.
   All internal accumulator arithmetic is checked against the 32-bit RFC 3492
   overflow ceiling (`0x7FFFFFFF`), producing identical overflow behavior on
   31-bit and 64-bit Standard ML implementations.

   This module loads no Unicode tables and has zero runtime cost beyond
   `Utf8` scalar validation.

   Area: XML and Web *)
signature PUNYCODE =
sig
  (* Why Punycode encoding or decoding failed. *)
  datatype error_kind =
      InvalidUtf8          (* input string is not well-formed UTF-8 *)
    | NonScalarCodePoint   (* code point outside 0..0x10FFFF or surrogate *)
    | InvalidDigit         (* byte outside ASCII A-Z, a-z, 0-9 in extended part *)
    | NonAsciiInput        (* byte >= 0x80 in Punycode input *)
    | TruncatedCodePoint   (* input ended mid variable-length integer *)
    | Overflow             (* arithmetic overflow per RFC 3492 section 6.4 *)
    | OutputLimitExceeded  (* decoded length exceeded configured cap *)

  (* Raised by raising variants when Punycode encoding or decoding fails. *)
  exception PunycodeError of error_kind * string

  (* Default maximum number of decoded code points permitted by `decode` and
     `decodeCodes` (`65536`), preventing quadratic amplification bombs. *)
  val defaultMaxOutput : int

  (* `errorToString k` formats `k` as a concise lowercase diagnostic phrase.

     Example: `Punycode.errorToString Punycode.Overflow = "punycode integer overflow"` *)
  val errorToString : error_kind -> string

  (* `encode s` encodes the UTF-8 Unicode label `s` into lowercase RFC 3492
     Punycode (without the `"xn--"` prefix).

     Raises: `PunycodeError` if `s` contains ill-formed UTF-8 or overflows.

     Example: `Punycode.encode "b\195\188cher" = "bcher-kva"`

     Example: `Punycode.encode "ma\195\177ana" = "maana-pta"` *)
  val encode : string -> string

  (* `decode s` decodes the ASCII RFC 3492 Punycode string `s` (without the
     `"xn--"` prefix, case-insensitively per RFC 3492 section 5) into UTF-8.

     Raises: `PunycodeError` if `s` is malformed, overflows, produces a
     non-scalar code point, or exceeds `defaultMaxOutput`.

     Law: `Punycode.decode (Punycode.encode s) = s` when `Utf8.isValid s`

     Example: `Punycode.decode "bcher-kva" = "b\195\188cher"`

     Example: `Punycode.decode "bcher-KVA" = "b\195\188cher"` *)
  val decode : string -> string

  (* `encodeOpt s` is `SOME (encode s)` or `NONE` on `PunycodeError`.

     Example: `Punycode.encodeOpt "\226\152\149" = SOME "53h"` *)
  val encodeOpt : string -> string option

  (* `decodeOpt s` is `SOME (decode s)` or `NONE` on `PunycodeError`.

     Example: `Punycode.decodeOpt "53h" = SOME "\226\152\149" andalso Punycode.decodeOpt "0" = NONE` *)
  val decodeOpt : string -> string option

  (* `decodeWithLimit maxCodes s` decodes `s` like `decode`, failing with
     `OutputLimitExceeded` if the decoded scalar sequence would exceed
     `maxCodes`.

     Raises: `PunycodeError` on malformed input, overflow, or limit exceeded. *)
  val decodeWithLimit : int -> string -> string

  (* `encodeCodes cs` encodes Unicode scalar values `cs` into lowercase
     RFC 3492 Punycode.

     Raises: `PunycodeError` if any element is not a scalar value or overflows.

     Example: `Punycode.encodeCodes [0x62, 0xFC, 0x63, 0x68, 0x65, 0x72] = "bcher-kva"` *)
  val encodeCodes : int list -> string

  (* `decodeCodes s` decodes Punycode `s` into a list of Unicode scalar values.

     Raises: `PunycodeError` on malformed input, overflow, or non-scalar output.

     Example: `Punycode.decodeCodes "bcher-kva" = [0x62, 0xFC, 0x63, 0x68, 0x65, 0x72]` *)
  val decodeCodes : string -> int list

  (* `decodeCodesWithLimit maxCodes s` decodes Punycode `s` into at most
     `maxCodes` Unicode scalar values.

     Raises: `PunycodeError` on malformed input, overflow, non-scalar output,
     or exceeding `maxCodes`. *)
  val decodeCodesWithLimit : int -> string -> int list
end
