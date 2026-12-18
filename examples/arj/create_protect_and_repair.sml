(* Example: Stream-create an ARJ archive mixing Methods 0/1/4, attach an
   ARJ-PROTECT recovery record, corrupt 2 sectors in memory, and repair
   the archive bit-for-bit with ArjProtect.recoverBytes. *)
structure ArjCreateProtectAndRepair =
struct
  fun run () =
    let
      val opts : Arj.write_options = {
        archiveName = "protected.arj",
        comment = "Fault-tolerant Rune ARJ example",
        defaultMethod = ArjFormat.CompressedMost,
        fallbackToStore = true,
        hostOs = ArjFormat.Unix,
        encoding = Encoding.Cp437,
        ansiCodepage = false,
        emitR9Timestamps = false,
        prefix = Word8Vector.fromList [],
        reproducible = true,
        fixedTime = #fixedTime Arj.reproducibleWriteOptions,
        sortEntries = true,
        encryption = NONE,
        passwordModifier = SOME 0w0,
        protectionFactor = SOME 1,
        maxStreamBufferBytes = 1048576
      }
      val (w, finish) = ArjStream.writeToBytes opts
      val big = Byte.stringToBytes (String.concat (List.tabulate (250, fn i =>
        "record " ^ Int.toString i ^ ": fault-tolerant ARJ-PROTECT dual parity!\n")))
      val () = ArjStream.addEntry w ({name = "store.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.Store, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, big)
      val () = ArjStream.addEntry w ({name = "method1.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.CompressedMost, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, big)
      val () = ArjStream.addEntry w ({name = "method4.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.CompressedFastest, mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE}, big)
      val () = ArjStream.finishWriter w
      val protected = finish ()

      (* Flip bytes in TWO different 1024-byte sectors in the same stripe! *)
      val arr = Word8Array.tabulate (Word8Vector.length protected, fn i => Word8Vector.sub (protected, i))
      val () = Word8Array.update (arr, 120, Word8.xorb (Word8Array.sub (arr, 120), 0wxFF))
      val () = Word8Array.update (arr, 2200, Word8.xorb (Word8Array.sub (arr, 2200), 0wxAA))
      val damaged = Word8Array.vector arr

      val (repaired, rep) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = damaged, externalXrj = NONE}
      val a = Arj.openBytes repaired
      val issues = Arj.verifyAll a
      val () = Arj.close a
      val () = if not (#repaired rep) orelse not (null issues) then raise Fail "repair verification failed" else ()
    in
      print ("Repaired " ^ Int.toString (#sectorsRecovered rep) ^ " damaged sectors; verifyAll issues = 0\n")
    end
end

val () = ArjCreateProtectAndRepair.run ()
