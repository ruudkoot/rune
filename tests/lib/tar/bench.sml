(* libraries: test/unit compress calendar *)
(* Deterministic -O2 --count benchmark for Xz, Lz4, streaming Gzip, Tar, TarStream, and TarEditor. *)
structure TarBenchTests =
struct
  val check = Expect.that

  val tests =
    Test.describe "tar/bench" [
      Test.it "deterministic-workload" (fn () =>
        let
          val bodyA = Byte.stringToBytes (String.concat (List.tabulate (40, fn i =>
            "TAR benchmark payload line " ^ Int.toString i ^ " 0123456789abcdef\n")))
          val specs = List.tabulate (25, fn i =>
            {header = Tar.makeEntryHeader ("pkg/file_" ^ Int.toString i ^ ".txt"), data = bodyA})

          val rawTar = Tar.createBytes Tar.reproducibleWriteOptions specs
          val gzTar = Tar.createBytes {
            format = TarFormat.FormatPax, compression = TarCodec.Gzip Deflate.Fast,
            reproducible = true, fixedTime = SOME DateTime.unixEpochInstant, sortEntries = true
          } specs
          val lz4Tar = Tar.createBytes {
            format = TarFormat.FormatPax, compression = TarCodec.Lz4 Lz4.defaultEncodeOptions,
            reproducible = true, fixedTime = SOME DateTime.unixEpochInstant, sortEntries = true
          } specs
          val xzTar = Tar.createBytes {
            format = TarFormat.FormatPax, compression = TarCodec.Xz Xz.defaultEncodeOptions,
            reproducible = true, fixedTime = SOME DateTime.unixEpochInstant, sortEntries = true
          } specs

          fun streamScan bytes =
            let
              val r = TarStream.readFromBytes Tar.defaultReadOptions bytes
              fun go acc =
                case TarStream.nextEntry r of
                  NONE => acc
                | SOME se => go (acc + Word8Vector.length (TarStream.readAll se))
              val tot = go 0
              val _ = TarStream.finishReader r
            in tot end

          val expTot = 25 * Word8Vector.length bodyA
          val () = check ("raw scan", streamScan rawTar = expTot)
          val () = check ("gz scan", streamScan gzTar = expTot)
          val () = check ("lz4 scan", streamScan lz4Tar = expTot)
          val () = check ("xz scan", streamScan xzTar = expTot)

          val ed = TarEditor.openBytes rawTar
          val () = TarEditor.replaceBytes ed ("pkg/file_0.txt", Byte.stringToBytes "updated")
          val () = TarEditor.rename ed {from = "pkg/file_1.txt", to = "pkg/renamed_1.txt"}
          val _ = TarEditor.remove ed "pkg/file_2.txt"
          val () = TarEditor.addBytes ed (Tar.makeEntryHeader "pkg/new.txt", Byte.stringToBytes "new")
          val out = TarEditor.commitToBytes Tar.defaultWriteOptions ed
          val () = TarEditor.close ed
          val a = Tar.openBytes out
          val () = check ("edited count 25", Tar.entryCount a = 25)
          val () = Tar.close a
        in () end)
    ]
end

structure TarBenchMain = Main (struct val name = "tar/bench" val tests = TarBenchTests.tests end)
val () = TarBenchMain.main ()
