(* IEEE 802.3 CRC-32 checksum (RFC 1952, reflected polynomial `0xEDB88320`)
   with O(log n) GF(2) stream combination for parallel and ZIP64 streams.

   Area: Data structures, binary, and I/O *)
signature CRC32 =
sig
  include CHECKSUM where type value = Word32.word

  (* `combine (crc1, crc2, len2)` computes the CRC-32 of `v1 ^ v2` from `crc1 = compute v1`, `crc2 = compute v2`, and `len2 = length v2`.

     Raises: `Domain` if `len2 < 0`.

     Example: `Crc32.combine (Crc32.computeString "1234", Crc32.computeString "56789", IntInf.fromInt 5) = Crc32.computeString "123456789"` *)
  val combine : Word32.word * Word32.word * IntInf.int -> Word32.word
end
