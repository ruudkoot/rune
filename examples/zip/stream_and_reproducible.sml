(* Example: build a deterministic multi-codec archive via ZipStream (mixing
   Store, Deflate, BZip2, LZMA, Zstd, and WinZip AES-256) and read it back via
   pull streaming. *)
structure StreamAndReproducibleExample =
struct
  fun mkHdr (nm, m, encOpt) : Zip.entry_header =
    let val h = Zip.makeEntryHeader nm
    in
      {name = nm, kind = ZipFormat.File, method = SOME m, deflateLevel = NONE,
       mtime = #mtime h, dosTime = NONE, unixMode = SOME 0wx01A4, externalAttrs = NONE,
       comment = "", extra = [], encryption = encOpt}
    end

  fun main () =
    let
      val (w, finish) = ZipStream.writeToBytes Zip.reproducibleWriteOptions
      val msg = Byte.stringToBytes "Deterministic multi-codec Rune ZIP stream payload! "
      val () = ZipStream.addEntry w (mkHdr ("01_store.txt", ZipFormat.Store, NONE), msg)
      val () = ZipStream.addEntry w (mkHdr ("02_deflate.txt", ZipFormat.Deflate, NONE), msg)
      val () = ZipStream.addEntry w (mkHdr ("03_bzip2.txt", ZipFormat.Bzip2, NONE), msg)
      val () = ZipStream.addEntry w (mkHdr ("04_lzma.txt", ZipFormat.Lzma, NONE), msg)
      val () = ZipStream.addEntry w (mkHdr ("05_zstd.txt", ZipFormat.Zstd, NONE), msg)
      val () = ZipStream.addEntry w (mkHdr ("06_aes256_zstd.bin", ZipFormat.Zstd,
                                            SOME (ZipFormat.WinZipAe2 ZipFormat.Aes256, "demo-secret")), msg)
      val () = ZipStream.finishWriter w
      val bytes = finish ()

      val r = ZipStream.readFromBytes Zip.defaultReadOptions bytes
      fun drain cnt =
        case ZipStream.nextEntry r of
          NONE => cnt
        | SOME se =>
            let
              val info = ZipStream.entryInfo se
              val () =
                if #encryption info <> ZipFormat.NoEncryption then
                  ZipStream.setPassword (se, "demo-secret")
                else ()
              val data = ZipStream.readAll se
            in
              if data <> msg then raise Fail ("mismatch on " ^ #name info)
              else drain (cnt + 1)
            end
      val count = drain 0
      val sum = ZipStream.finishReader r
    in
      if count = 6 andalso #centralDirectoryVerified sum then
        print ("streamed & verified " ^ Int.toString count ^ " multi-codec entries (" ^
               Int.toString (Word8Vector.length bytes) ^ " bytes)\n")
      else raise Fail "stream verification failed"
    end
end

val () = StreamAndReproducibleExample.main ()
