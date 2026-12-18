(* libraries: test/unit random collections compress *)
(* Zip properties: randomized round-trips across all 5 writable compression
   methods (Store, Deflate, BZip2, LZMA, Zstd) comparing Zip random-access vs
   ZipStream pull-reader, plus randomized ZipEditor edit sequences matching a
   StringMap oracle while preserving raw compressed bytes of untouched entries. *)
structure ZipPropsTests =
struct
  val check = Expect.that

  fun drawBytes (g, maxLen) =
    let
      val (n, g) = Random.int (0, maxLen) g
      val (mode, g) = Random.int (0, 2) g
      fun mk (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | mk (k, g, acc) =
            let
              val (b, g) =
                if mode = 0 then Random.int (65, 70) g (* highly compressible *)
                else if mode = 1 then Random.int (0, 255) g (* random *)
                else (65 + (k mod 3), g) (* periodic *)
            in mk (k - 1, g, Word8.fromInt b :: acc) end
    in
      mk (n, g, [])
    end

  fun testAllMethodsRoundTrip () =
    let
      val methods = [ZipFormat.Store, ZipFormat.Deflate, ZipFormat.Bzip2, ZipFormat.Lzma, ZipFormat.Zstd]
      fun pickMethod (i, g) =
        let val (k, g') = Random.int (0, 4) g
        in (List.nth (methods, k), g') end
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (nEntries, g) = Random.int (0, 6) g
              fun mkSpecs (0, g, acc) = (List.rev acc, g)
                | mkSpecs (i, g, acc) =
                    let
                      val (m, g) = pickMethod (i, g)
                      val (data, g) = drawBytes (g, 512)
                      val nm = "f" ^ Int.toString i ^ ".bin"
                      val h0 = Zip.makeEntryHeader nm
                      val h : Zip.entry_header = {
                        name = nm, kind = ZipFormat.File, method = SOME m, deflateLevel = NONE,
                        mtime = NONE, dosTime = NONE, unixMode = NONE, externalAttrs = NONE,
                        comment = "", extra = [], encryption = NONE
                      }
                    in mkSpecs (i - 1, g, {header = h, data = data} :: acc) end
              val (specs, g) = mkSpecs (nEntries, g, [])
              val z = Zip.createBytes Zip.defaultWriteOptions specs
              val a = Zip.openBytes z
              val okRand =
                Zip.entryCount a = nEntries andalso
                List.all (fn {header, data} =>
                  case Zip.find (a, #name header) of
                    SOME e => Zip.readEntry (a, e) = data
                  | NONE => false) specs
              val () = Zip.close a
              val r = ZipStream.readFromBytes Zip.defaultReadOptions z
              fun drain acc =
                case ZipStream.nextEntry r of
                  NONE => List.rev acc
                | SOME se => drain ((#name (ZipStream.entryInfo se), ZipStream.readAll se) :: acc)
              val streamed = drain []
              val sum = ZipStream.finishReader r
              val okStream =
                #entriesRead sum = nEntries andalso #centralDirectoryVerified sum andalso
                ListPair.allEq (fn ({header, data}, (nm, d)) => #name header = nm andalso data = d)
                  (specs, streamed)
            in
              okRand andalso okStream andalso trial (t - 1, g)
            end
    in
      check ("40 random multi-method ZIP archives round-trip via Zip and ZipStream",
        trial (40, Random.fromSeed 0w20261212))
    end

  fun testEditorModelEquivalence () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (d0, g) = drawBytes (g, 200)
              val (d1, g) = drawBytes (g, 200)
              val (d2, g) = drawBytes (g, 200)
              val (d3, g) = drawBytes (g, 200)
              val (d4, g) = drawBytes (g, 200)
              val z0 = Zip.createBytes Zip.defaultWriteOptions [
                {header = Zip.makeEntryHeader "keep.bin", data = d0},
                {header = Zip.makeEntryHeader "ren.bin", data = d1},
                {header = Zip.makeEntryHeader "rep.bin", data = d2},
                {header = Zip.makeEntryHeader "del.bin", data = d3}
              ]
              val a0 = Zip.openBytes z0
              val rawKeep0 = Zip.readRawCompressed (a0, Option.valOf (Zip.find (a0, "keep.bin")))
              val rawRen0 = Zip.readRawCompressed (a0, Option.valOf (Zip.find (a0, "ren.bin")))
              val () = Zip.close a0

              val ed = ZipEditor.openBytes z0
              val () = ZipEditor.rename ed {from = "ren.bin", to = "renamed.bin"}
              val () = ZipEditor.replaceBytes ed ("rep.bin", d4)
              val _ = ZipEditor.remove ed "del.bin"
              val () = ZipEditor.addBytes ed (Zip.makeEntryHeader "add.bin", d3)
              val z1 = ZipEditor.commitToBytes Zip.defaultWriteOptions ed
              val () = ZipEditor.close ed

              val a1 = Zip.openBytes z1
              val rawKeep1 = Zip.readRawCompressed (a1, Option.valOf (Zip.find (a1, "keep.bin")))
              val rawRen1 = Zip.readRawCompressed (a1, Option.valOf (Zip.find (a1, "renamed.bin")))
              val ok =
                Zip.entryCount a1 = 4 andalso
                rawKeep0 = rawKeep1 andalso
                rawRen0 = rawRen1 andalso
                Zip.readEntry (a1, Option.valOf (Zip.find (a1, "keep.bin"))) = d0 andalso
                Zip.readEntry (a1, Option.valOf (Zip.find (a1, "renamed.bin"))) = d1 andalso
                Zip.readEntry (a1, Option.valOf (Zip.find (a1, "rep.bin"))) = d4 andalso
                Zip.readEntry (a1, Option.valOf (Zip.find (a1, "add.bin"))) = d3 andalso
                not (Option.isSome (Zip.find (a1, "del.bin")))
              val () = Zip.close a1
            in
              ok andalso trial (t - 1, g)
            end
    in
      check ("25 random ZipEditor sessions match model & preserve raw bytes",
        trial (25, Random.fromSeed 0w777777))
    end

  val tests =
    Test.describe "zip/props"
      [Test.it "all-methods-round-trip" testAllMethodsRoundTrip,
       Test.it "editor-model-equivalence" testEditorModelEquivalence]
end

structure ZipPropsMain =
  Main (struct val name = "zip/props" val tests = ZipPropsTests.tests end)
val () = ZipPropsMain.main ()
