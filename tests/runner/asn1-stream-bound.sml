(* M12 bounded-memory streaming proof: streams >= 32 MiB (or >= 256 MiB when
   passed `256` on CLI) of multi-record BER/DER/CER TLV streams (including
   CER 1000-octet chunked strings) through Asn1Stream.fromChunks +
   Asn1Stream.fold inside a capped 16 MiB VM heap
   (--heap-size 16777216 --heap-limit 16777216), verifying O(depth) constant
   live memory (docs/plans/lib/asn1.md, M12). *)
structure Asn1StreamBound =
struct
  val oneRecord =
    Asn1.encodeCer (Asn1.Sequence [
      Asn1Build.int 20261212,
      Asn1Build.oid [1, 2, 840, 113549, 1, 1, 11],
      Asn1.OctetString (Word8Vector.tabulate (1200, fn i => Word8.fromInt (i mod 251))),
      Asn1Build.utf8String "rune-asn1-streaming-record"
    ])

  val recsPerChunk = 12
  val chunkBytes = Word8Vector.concat (List.tabulate (recsPerChunk, fn _ => oneRecord))
  val chunkLen = Word8Vector.length chunkBytes

  val targetBytes =
    case CommandLine.arguments () of
        [s] => (case Int.fromString s of SOME mb => mb * 1024 * 1024 | NONE => 32 * 1024 * 1024)
      | _ => 32 * 1024 * 1024

  val targetChunks = (targetBytes + chunkLen - 1) div chunkLen

  fun main () =
    let
      val sentChunks = ref 0
      val totalBytes = ref 0
      fun refill () =
        if !sentChunks < targetChunks then
          (sentChunks := !sentChunks + 1;
           totalBytes := !totalBytes + chunkLen;
           SOME (Word8VectorSlice.full chunkBytes))
        else NONE

      val cfg = Asn1Config.withLimits Asn1Config.unlimited Asn1Config.cer
      val r = Asn1Stream.fromChunks cfg refill
      val (starts, prims, bytesSeen) =
        Asn1Stream.fold
          (fn (Asn1Stream.StartConstructed _, _, (s, p, b)) => (s + 1, p, b)
            | (Asn1Stream.Primitive {bytes, ...}, _, (s, p, b)) => (s, p + 1, b + Word8Vector.length bytes)
            | (Asn1Stream.PrimitiveChunk {bytes, ...}, _, (s, p, b)) => (s, p + 1, b + Word8Vector.length bytes)
            | (_, _, acc) => acc)
          (0, 0, 0) r
      val expectedRecords = targetChunks * recsPerChunk
      val ok =
        starts = expectedRecords * 2 (* outer SEQUENCE + constructed CER OCTET STRING *)
        andalso prims = expectedRecords * 5 (* int + oid + 2 CER chunks + utf8 *)
        andalso !totalBytes >= targetBytes
        andalso bytesSeen > 0
    in
      print ((if ok then "PASS" else "FAIL") ^ " asn1-stream-bound: bytes="
             ^ Int.toString (!totalBytes) ^ " records=" ^ Int.toString expectedRecords
             ^ " starts=" ^ Int.toString starts ^ " prims=" ^ Int.toString prims ^ "\n");
      if ok then () else OS.Process.exit OS.Process.failure
    end
end

val () = Asn1StreamBound.main ()
