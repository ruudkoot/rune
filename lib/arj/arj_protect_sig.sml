(* Pure Standard ML ARJ-PROTECT (`"PSigx\0"` trailer and standalone `.xrj`)
   dual-parity error-correcting recovery records.

   Implements the exact prime-1031 horizontal XOR + cyclically-rotated diagonal
   XOR parity algorithm of open-source ARJ 3.10.22 (recovery module), capable of
   detecting and mathematically repairing up to two damaged 1024-byte sectors
   per recovery stripe.

   Area: Compression and archives *)
signature ARJ_PROTECT =
sig
  (* Resource limits guarding ARJ-PROTECT inspection and repair against crafted OOM headers. *)
  type limits = {
    maxProtectionBlocks : int,
    maxRecoverBytes : IntInf.int
  }

  (* Safe default limits: `maxProtectionBlocks = 4096`, `maxRecoverBytes = 256 MiB`. *)
  val defaultLimits : limits

  (* Parsed ARJ-PROTECT recovery header summary. *)
  type info = {
    signatureOffset : IntInf.int,
    dataOffset : IntInf.int,
    totalBlocks : int,
    sectorSize : int,
    protectedArchiveSize : IntInf.int,
    protectionBytes : IntInf.int
  }

  (* Verification status of an archive against its embedded or external `.xrj` recovery record. *)
  datatype verify_status =
      Intact
    | DamagedRecoverable of {damagedSectors : int}
    | DamagedUnrecoverable of string
    | NoProtectionRecord

  (* Outcome of `recoverBytes` / `recoverFile`. *)
  type recovery_report = {
    repaired : bool,
    sectorsRecovered : int,
    originalSize : IntInf.int
  }

  (* Raised on malformed recovery records, unrecoverable corruption, or resource-limit breaches. *)
  exception ProtectError of string

  (* `inspectBytes archiveBytes` locates and inspects any embedded `"PSigx\0"` ARJ-PROTECT trailer. *)
  val inspectBytes : Word8Vector.vector -> info option

  (* `inspectSource src` locates and inspects any embedded ARJ-PROTECT trailer in `src`. *)
  val inspectSource : ByteSource.source -> info option

  (* `createProtectionBytes {archiveBytes, factor}` builds standalone `.xrj` recovery bytes for `archiveBytes`.

     `factor` is in `1..10`, where `1` adds roughly 1% recovery parity overhead. *)
  val createProtectionBytes : {archiveBytes : Word8Vector.vector, factor : int} -> Word8Vector.vector

  (* `attachBytes {archiveBytes, factor}` appends a `"PSigx\0"` ARJ-PROTECT trailer and updates the Main Header `PROT_FLAG`, `protectionFactor`, and `headerCrc32`. *)
  val attachBytes : {archiveBytes : Word8Vector.vector, factor : int} -> Word8Vector.vector

  (* `stripBytes archiveBytes` removes any embedded ARJ-PROTECT trailer and clears `PROT_FLAG` in the Main Header. *)
  val stripBytes : Word8Vector.vector -> Word8Vector.vector

  (* `verifyBytes limits {archiveBytes, externalXrj}` checks sector integrity against an embedded trailer (when `externalXrj = NONE`) or standalone `.xrj` bytes. *)
  val verifyBytes : limits -> {
    archiveBytes : Word8Vector.vector,
    externalXrj : Word8Vector.vector option
  } -> verify_status

  (* `recoverBytes limits {archiveBytes, externalXrj}` repairs up to two damaged sectors per stripe.

     Returns the restored archive bytes together with a `recovery_report`. *)
  val recoverBytes : limits -> {
    archiveBytes : Word8Vector.vector,
    externalXrj : Word8Vector.vector option
  } -> Word8Vector.vector * recovery_report

  (* `recoverFile limits {archivePath, externalXrjPath, outPath}` repairs a damaged on-disk archive into `outPath`. *)
  val recoverFile : limits -> {
    archivePath : string,
    externalXrjPath : string option,
    outPath : string
  } -> recovery_report
end
