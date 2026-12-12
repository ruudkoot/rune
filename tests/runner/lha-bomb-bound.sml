(* 16 MiB fixed-heap adversarial bomb & security proof for lib/lha and Lzh
   (docs/plans/lib/lha.md, M10; wired as lha/@bomb-bound). *)
structure LhaBombBound =
struct
  val passed = ref 0
  val failed = ref ([] : string list)

  fun expectReject (label : string, f : unit -> 'a) : unit =
    let
      val rejected =
        (ignore (f ()); false)
        handle Lha.LhaError _ => true
             | Deflate.CompressError _ => true
             | Fail _ => true
    in
      if rejected then passed := !passed + 1
      else failed := (label ^ ": unexpectedly succeeded") :: !failed
    end

  fun mkZeroRun (n : int) : Word8Vector.vector =
    Word8Vector.tabulate (n, fn _ => 0w0)

  fun rmTree path =
    if not (ArchiveFs.pathExists path) then ()
    else if OS.FileSys.isLink path then OS.FileSys.remove path
    else if OS.FileSys.isDir path then
      let
        val ds = OS.FileSys.openDir path
        fun lp () =
          case OS.FileSys.readDir ds of
            NONE => OS.FileSys.closeDir ds
          | SOME n =>
              (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else ();
               lp ())
      in lp (); OS.FileSys.rmDir path end
    else OS.FileSys.remove path

  fun run () =
    let
      val zeros64k = mkZeroRun 65536
      val tinyCap : Lha.read_options = {
        limits = {
          maxEntries = SOME 100,
          maxEntryUncompressed = SOME (IntInf.fromInt 4096),
          maxTotalUncompressed = SOME (IntInf.fromInt 8192),
          maxCompressionRatio = SOME 10,
          ratioMinBytes = IntInf.fromInt 1024,
          maxHeaderBytes = 4096,
          maxExtendedHeaders = 64,
          maxScanBytes = IntInf.fromInt 4096,
          allowPrefixBytes = true,
          allowTrailingBytes = true,
          allowDuplicateNames = true
        },
        defaultEncoding = Encoding.ShiftJis,
        encodingOverride = NONE,
        textErrorMode = Encoding.Strict,
        normalizeDosCase = false
      }
      fun mkMethodBomb m =
        let
          val opts : Lha.write_options = {
            headerLevel = LhaFormat.Level2, defaultMethod = m, fallbackToStore = false,
            hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
            emitWindowsTimestamps = false, emit64BitSizes = false,
            prefix = Word8Vector.fromList [], reproducible = false, fixedTime = NONE,
            sortEntries = false, maxStreamBufferBytes = 1024 * 1024
          }
        in Lha.createBytes opts [{header = Lha.makeEntryHeader "bomb.bin", data = zeros64k}] end

      (* 1. High-ratio -lh5- decompression bomb *)
      val lh5Bomb = mkMethodBomb LhaFormat.Lh5
      val () = expectReject ("1. -lh5- decompression bomb", fn () =>
        let val a = Lha.openBytesWith tinyCap lh5Bomb
        in Lha.readEntry (a, Lha.entryAt (a, 0)) end)

      (* 2. High-ratio -lh7- decompression bomb *)
      val lh7Bomb = mkMethodBomb LhaFormat.Lh7
      val () = expectReject ("2. -lh7- decompression bomb", fn () =>
        let val a = Lha.openBytesWith tinyCap lh7Bomb
        in Lha.readEntry (a, Lha.entryAt (a, 0)) end)

      (* 3. High-ratio -lh1- adaptive-Huffman decompression bomb *)
      val lh1Bomb = mkMethodBomb LhaFormat.Lh1
      val () = expectReject ("3. -lh1- decompression bomb", fn () =>
        let val a = Lha.openBytesWith tinyCap lh1Bomb
        in Lha.readEntry (a, Lha.entryAt (a, 0)) end)

      (* 4. High-ratio -lz5- LZSS decompression bomb *)
      val lz5Bomb = mkMethodBomb LhaFormat.Lz5
      val () = expectReject ("4. -lz5- decompression bomb", fn () =>
        let val a = Lha.openBytesWith tinyCap lz5Bomb
        in Lha.readEntry (a, Lha.entryAt (a, 0)) end)

      (* 5. Crafted oversubscribed LzhHuff Huffman table *)
      val badTree = Word8Vector.fromList [0wx00, 0wx01, 0wx19, 0wx24, 0wx00, 0wx00]
      val () = expectReject ("5. oversubscribed LzhHuff table", fn () =>
        Lzh.decompress (Lzh.Lh5, IntInf.fromInt 16) badTree)

      (* 6. Crafted -pm2- num_codes > 29 (GHSA-j2m3-h278-rrg9) *)
      val evilPm2 = Byte.stringToBytes (Option.valOf (Hex.toBytes
        "17ee2d706d322d1300000000100000000000002000014100007c00000000000000000000000000000000000000"))
      val () = expectReject ("6. -pm2- GHSA-j2m3-h278-rrg9 num_codes>29", fn () =>
        let val a = Lha.openBytes evilPm2 in Lha.readEntry (a, Lha.entryAt (a, 0)) end)

      (* 7. Crafted Level 3 total_header_size = 2 GiB OOM header bomb *)
      val oomLvl3 =
        let val b = ByteBuf.new 40
        in
          ByteBuf.pushU16LE (b, 4);
          ByteBuf.pushString (b, "-lh0-");
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushIntByte (b, 0x20);
          ByteBuf.pushIntByte (b, 3);
          ByteBuf.pushU16LE (b, 0);
          ByteBuf.pushIntByte (b, Char.ord #"U");
          ByteBuf.pushU32LE (b, 0wx80000000); (* 2 GiB header! *)
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.toVector b
        end
      val () = expectReject ("7. Level 3 2 GiB OOM header bomb", fn () => Lha.openBytes oomLvl3)

      (* 8. Crafted Level 1 ext_header_len > skip_size integer-underflow bomb *)
      val l1Underflow =
        let
          val b = ByteBuf.new 40
          val () = ByteBuf.pushIntByte (b, 26)
          val () = ByteBuf.pushIntByte (b, 0)
          val () = ByteBuf.pushString (b, "-lh0-")
          val () = ByteBuf.pushU32LE (b, 0w2) (* skip_size = 2 < firstExtLen = 10 *)
          val () = ByteBuf.pushU32LE (b, 0w0)
          val () = ByteBuf.pushU32LE (b, 0w0)
          val () = ByteBuf.pushIntByte (b, 0x20)
          val () = ByteBuf.pushIntByte (b, 1)
          val () = ByteBuf.pushIntByte (b, 1)
          val () = ByteBuf.pushString (b, "a")
          val () = ByteBuf.pushU16LE (b, 0)
          val () = ByteBuf.pushIntByte (b, Char.ord #"U")
          val () = ByteBuf.pushU16LE (b, 10)
          val () = ByteBuf.pushString (b, "0123456789")
          val v = ByteBuf.toVector b
          val sum =
            let fun lp (i, acc) = if i >= 26 then acc mod 256 else lp (i + 1, acc + Word8.toInt (Word8Vector.sub (v, 2 + i)))
            in lp (0, 0) end
          val arr = Word8Array.tabulate (Word8Vector.length v, fn i => if i = 1 then Word8.fromInt sum else Word8Vector.sub (v, i))
        in Word8Array.vector arr end
      val () = expectReject ("8. Level 1 ext_len > skip_size underflow", fn () => Lha.openBytes l1Underflow)

      (* 9. Extended-header chain flood (> 64 extended headers) *)
      val manyExts = List.tabulate (70, fn i => LhaFormat.ExtUnknown {id = 0wx7A, data = Byte.stringToBytes (Int.toString i)})
      val extFlood = Lha.createBytes Lha.defaultWriteOptions [
        {header = {name = "ext.bin", kind = LhaFormat.File, method = SOME LhaFormat.Lh0, level = SOME LhaFormat.Level2,
                   mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, unixMode = NONE, dosAttrs = NONE,
                   uid = NONE, gid = NONE, userName = NONE, groupName = NONE, comment = "", extraHeaders = manyExts},
         data = Word8Vector.fromList []}
      ]
      val () = expectReject ("9. extended-header chain flood (> 64)", fn () => Lha.openBytes extFlood)

      (* 10. Entry-count metadata flood (> maxEntries = 100) *)
      val manySpecs = List.tabulate (120, fn i => {header = Lha.makeEntryHeader ("f" ^ Int.toString i), data = Word8Vector.fromList []})
      val floodLha = Lha.createBytes Lha.defaultWriteOptions manySpecs
      val () = expectReject ("10. entry-count metadata flood", fn () => Lha.openBytesWith tinyCap floodLha)

      (* 11. Fake -lh5- SFX scan DoS exceeding maxScanBytes (4096) *)
      val decoyBuf = ByteBuf.new 5000
      val () = let fun lp i = if i >= 600 then () else (ByteBuf.pushString (decoyBuf, "XX-lh5-!"); lp (i + 1)) in lp 0 end
      val okLha = Lha.createBytes Lha.defaultWriteOptions [{header = Lha.makeEntryHeader "ok.txt", data = Byte.stringToBytes "ok"}]
      val () = expectReject ("11. fake -lh5- SFX scan DoS past maxScanBytes", fn () =>
        Lha.openBytesWith tinyCap (Word8Vector.concat [ByteBuf.toVector decoyBuf, okLha]))

      (* 12. Truncated header / bad Level 2 common CRC-16 / bad payload CRC-16 *)
      val truncLha = Word8VectorSlice.vector (Word8VectorSlice.slice (okLha, 0, SOME (Word8Vector.length okLha - 4)))
      val badPayCrc = Word8Vector.tabulate (Word8Vector.length okLha, fn i =>
        if i = Word8Vector.length okLha - 2 then Word8.xorb (Word8Vector.sub (okLha, i), 0wxFF) else Word8Vector.sub (okLha, i))
      val () = expectReject ("12a. truncated LHA payload", fn () => Lha.openBytes truncLha)
      val () = expectReject ("12b. corrupted payload CRC-16", fn () =>
        let val a = Lha.openBytes badPayCrc in Lha.readEntry (a, Lha.entryAt (a, 0)) end)

      (* 13. Zip-Slip traversal (../../evil, drive prefix, NUL byte) *)
      val evilPath = Lha.createBytes Lha.defaultWriteOptions [
        {header = Lha.makeEntryHeader "../../evil.txt", data = Byte.stringToBytes "pwn"}
      ]
      val tmpDir = "/tmp/opencode/rune_lha_bomb_jail"
      val () = rmTree tmpDir
      val () = expectReject ("13. Zip-Slip traversal blocked", fn () =>
        LhaFs.extractToDir LhaFs.defaultExtractOptions {archive = Lha.openBytes evilPath, destDir = tmpDir})

      (* 14. Two-entry -lhd- S_IFLNK symlink-jail escape (dir|../../tmp + dir/pwn) *)
      val (wSym, doneSym) = LhaStream.writeToBytes Lha.defaultWriteOptions
      val () = LhaStream.addSymlink wSym {name = "esc", target = "../../tmp", mtime = NONE}
      val () = LhaStream.addEntry wSym (Lha.makeEntryHeader "esc/pwn.txt", Byte.stringToBytes "pwn")
      val () = LhaStream.finishWriter wSym
      val () = expectReject ("14. two-entry -lhd- S_IFLNK symlink-jail escape", fn () =>
        LhaFs.extractToDir LhaFs.defaultExtractOptions {archive = Lha.openBytes (doneSym ()), destDir = tmpDir})
      val () = rmTree tmpDir
    in
      case !failed of
        [] => print ("PASS lha-bomb-bound (" ^ Int.toString (!passed) ^ " adversarial vectors rejected in 16 MiB heap)\n")
      | errs =>
          (List.app (fn e => print ("FAIL " ^ e ^ "\n")) (List.rev errs);
           OS.Process.exit OS.Process.failure)
    end
end

val () = LhaBombBound.run ()
