(* Pure Standard ML reversible pre-compression executable and signal filters.

   Covers 7z and XZ BCJ (x86, ARM, ARMThumb, ARM64, PowerPC, SPARC, IA64,
   RISC-V), Delta, Swap2/Swap4, and 4-stream BCJ2.

   Area: Compression and archives *)
signature BCJ =
sig
  (* Single-stream reversible pre-compression filter identifier. *)
  datatype filter =
      X86          (* 7z 03 03 01 03: x86 E8/E9 CALL/JMP filter *)
    | Arm          (* 7z 03 03 05 01: ARM 32-bit LE BL filter *)
    | ArmThumb     (* 7z 03 03 07 01: ARM Thumb-2 BL filter *)
    | Arm64        (* 7z 0A: AArch64 BL/ADRP filter *)
    | PowerPc      (* 7z 03 03 02 05: PowerPC BE branch filter *)
    | Sparc        (* 7z 03 03 08 05: SPARC BE CALL filter *)
    | Ia64         (* 7z 03 03 04 01: Itanium 16-byte bundle branch filter *)
    | RiscV        (* 7z 0B: RISC-V JAL/AUIPC filter *)
    | Delta of int (* 7z 03: byte delta filter, distance 1..256 *)
    | Swap2        (* 7z 02 03 02: 16-bit byte-order swap *)
    | Swap4        (* 7z 02 03 04: 32-bit byte-order swap *)

  (* Mutable streaming state for single-stream filters. *)
  type state

  (* Byte counters and completion status of a streaming BCJ filter. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* `encode (f, startOffset) data` applies forward filter `f` starting at virtual offset `startOffset`.

     Example: `decode (Delta 4, 0w0) (encode (Delta 4, 0w0) (Byte.stringToBytes "0123456789abcdef")) = Byte.stringToBytes "0123456789abcdef"` *)
  val encode : filter * Word32.word -> Word8Vector.vector -> Word8Vector.vector

  (* `decode (f, startOffset) data` applies inverse filter `f` starting at virtual offset `startOffset`.

     Example: `decode (Swap4, 0w0) (encode (Swap4, 0w0) (Byte.stringToBytes "ABCDEFGH12")) = Byte.stringToBytes "ABCDEFGH12"` *)
  val decode : filter * Word32.word -> Word8Vector.vector -> Word8Vector.vector

  (* `newEncoder (f, startOffset)` allocates a streaming forward filter state. *)
  val newEncoder : filter * Word32.word -> state

  (* `newDecoder (f, startOffset)` allocates a streaming inverse filter state. *)
  val newDecoder : filter * Word32.word -> state

  (* `processChunk (st, sl)` filters slice `sl`, holding any incomplete trailing instruction bytes in `st`. *)
  val processChunk : state * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finish st` flushes any trailing unaligned bytes buffered in `st`. *)
  val finish : state -> Word8Vector.vector

  (* `stateStats st` returns total input/output byte counts and completion status of `st`. *)
  val stateStats : state -> stats

  (* ---- 4-Stream BCJ2 (7z Method `03 03 01 1B`) ---- *)

  (* Four constituent streams of a BCJ2-encoded x86 binary. *)
  type bcj2_streams = {
    main : Word8Vector.vector,
    call : Word8Vector.vector,
    jump : Word8Vector.vector,
    range : Word8Vector.vector
  }

  (* `encodeBcj2 data` splits x86 binary `data` into 4 BCJ2 streams (`main`, `call`, `jump`, `range`).

     Example: `let val raw = Byte.stringToBytes "\232\016\000\000\000\144\233\032\000\000\000\195" in decodeBcj2 {streams = encodeBcj2 raw, outSize = IntInf.fromInt (Word8Vector.length raw), maxOutput = SOME (IntInf.fromInt 1024)} = raw end` *)
  val encodeBcj2 : Word8Vector.vector -> bcj2_streams

  (* `decodeBcj2 {streams, outSize, maxOutput}` reassembles a 4-stream BCJ2 payload to exact `outSize` bytes.

     Raises: `Deflate.CompressError` on `"OUTPUT-LIMIT"`, `"TRUNCATED"`, or malformed BCJ2 streams. *)
  val decodeBcj2 : {
    streams : bcj2_streams,
    outSize : IntInf.int,
    maxOutput : IntInf.int option
  } -> Word8Vector.vector
end
