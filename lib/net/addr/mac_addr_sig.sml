(* The 48-bit addresses of IEEE 802 networks (MAC-48, EUI-48): Ethernet's
   and Wi-Fi's hardware addresses, in their three common texts.

   Area: Networking and protocols *)
signature MAC_ADDR =
sig
  (* An address of six bytes. *)
  eqtype t

  (* `fromBytes v` is the address of the six bytes of `v`, the first sent
     first, and `NONE` when `v` has another length.

     Example: `isSome (fromBytes (Word8Vector.fromList [0w0, 0w26, 0w43, 0w60, 0w77, 0w94]))` *)
  val fromBytes : Word8Vector.vector -> t option

  (* `toBytes m` is the six bytes of `m`.

     Example: `Word8Vector.length (toBytes broadcast) = 6` *)
  val toBytes : t -> Word8Vector.vector

  (* `fromString s` is the address that the whole of `s` writes, and
     `NONE` when it writes none.

     The text is six bytes of two hexadecimal digits joined by colons or by
     hyphens (IEEE 802's own form), or three groups of four digits joined
     by dots, the digits in either case.

     Example: `fromString "00-1A-2B-3C-4D-5E" = fromString "001a.2b3c.4d5e"`

     Example: `fromString "0:1a:2b:3c:4d:5e" = NONE andalso fromString "00:1a-2b:3c:4d:5e" = NONE` *)
  val fromString : string -> t option

  (* `toString m` is the six bytes of `m` in lower-case hexadecimal joined
     by colons.

     Example: `Option.map toString (fromString "00-1A-2B-3C-4D-5E") = SOME "00:1a:2b:3c:4d:5e"` *)
  val toString : t -> string

  (* The broadcast address, `ff:ff:ff:ff:ff:ff`. *)
  val broadcast : t

  (* `isMulticast m` is whether `m` names a group of stations, the
     broadcast address among them.

     That is the individual/group bit of `m`, the least significant bit of
     its first byte.

     Example: `isMulticast broadcast andalso not (isMulticast (valOf (fromString "00:1a:2b:3c:4d:5e")))` *)
  val isMulticast : t -> bool

  (* `isLocal m` is whether `m` was given locally rather than by the maker
     under its OUI.

     That is the universal/local bit of `m`, the second least significant
     bit of its first byte.

     Example: `isLocal (valOf (fromString "02:00:00:00:00:01"))` *)
  val isLocal : t -> bool

  (* `compare (m, n)` orders addresses as the numbers their bytes write.

     Example: `compare (valOf (fromString "00:00:00:00:00:01"), broadcast) = LESS` *)
  val compare : t * t -> order
end
