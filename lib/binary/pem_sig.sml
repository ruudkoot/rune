(* RFC 7468 Privacy-Enhanced Mail (PEM) textual encapsulation codec
   (relocated out of `lib/asn1` into zero-dependency `lib/binary`).

   Area: Data structures, binary, and I/O *)
signature PEM =
sig
  (* A single PEM block (`-----BEGIN <label>----- ... -----END <label>-----`). *)
  type block = {
    label : string,
    headers : (string * string) list,
    bytes : Word8Vector.vector
  }

  (* Formatting options for PEM emission. *)
  type encode_options = {
    lineWidth : int,
    crlf : bool
  }

  (* Raised on malformed PEM boundaries, label mismatch, or invalid Base64 payload. *)
  exception PemError of {offset : int, message : string}

  (* Standard RFC 7468 emission options (`lineWidth = 64`, `crlf = false`). *)
  val defaultOptions : encode_options

  (* `decode s` parses the first PEM block in `s`.

     Raises: `PemError` if no valid PEM block is present or the block is malformed. *)
  val decode : string -> block

  (* `decodeAll s` parses every PEM block in `s` in document order.

     Raises: `PemError` if any PEM block is malformed. *)
  val decodeAll : string -> block list

  (* `encode blk` encodes `blk` under `defaultOptions`.

     Raises: `PemError` if the label or any header name or value is invalid.

     Example: `#label (Pem.decode (Pem.encode {label = "TEST", headers = [], bytes = Byte.stringToBytes "ok"})) = "TEST"` *)
  val encode : block -> string

  (* `encodeWith opts blk` encodes `blk` under `opts`.

     Raises: `PemError` if the label or any header name or value is invalid. *)
  val encodeWith : encode_options -> block -> string

  (* `encodeAll blks` encodes a sequence of PEM blocks concatenated in document order.

     Raises: `PemError` if any block has an invalid label or header. *)
  val encodeAll : block list -> string
end
