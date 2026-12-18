(* libraries: test/unit random collections compress *)
(* Randomized property tests for ArjLz, ArjCrypto, ArjProtect, Arj/ArjStream,
   and ArjEditor reference-model equivalence. *)
structure ArjPropTests =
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
                if mode = 0 then Random.int (65, 70) g
                else if mode = 1 then Random.int (0, 255) g
                else (65 + (k mod 3), g)
            in mk (k - 1, g, Word8.fromInt b :: acc) end
    in mk (n, g, []) end

  fun testArjLzProp () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (p, g) = drawBytes (g, 1200)
              val nInf = IntInf.fromInt (Word8Vector.length p)
              fun okM m = ArjLz.decompress (m, nInf) (ArjLz.compress m p) = p
            in
              okM ArjLz.Method1 andalso okM ArjLz.Method2 andalso
              okM ArjLz.Method3 andalso okM ArjLz.Method4 andalso trial (t - 1, g)
            end
    in
      check ("ArjLz all 4 methods 30 randomized trials", trial (30, Random.fromSeed 0w20261212))
    end

  fun testArjCryptoProp () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (p, g) = drawBytes (g, 256)
              val (mb, g) = Random.int (0, 255) g
              val (ts, g) = Random.int (1, 1000000) g
              val pw = "pw" ^ Int.toString t
              val p1 = {mode = ArjFormat.StandardGarble, password = pw, passwordModifier = Word8.fromInt mb, rawMtime = Word32.fromInt ts}
              val p2 = {mode = ArjFormat.Gost40, password = pw, passwordModifier = Word8.fromInt mb, rawMtime = Word32.fromInt ts}
              val p3 = {mode = ArjFormat.Gost256, password = pw, passwordModifier = Word8.fromInt mb, rawMtime = Word32.fromInt ts}
            in
              ArjCrypto.decryptBytes p1 (ArjCrypto.encryptBytes p1 p) = p andalso
              ArjCrypto.decryptBytes p2 (ArjCrypto.encryptBytes p2 p) = p andalso
              ArjCrypto.decryptBytes p3 (ArjCrypto.encryptBytes p3 p) = p andalso
              trial (t - 1, g)
            end
    in
      check ("ArjCrypto Garble/GOST-40/GOST-256 20 trials", trial (20, Random.fromSeed 0w98765))
    end

  fun testArjStreamAndEditorModelProp () =
    let
      val methods = [ArjFormat.Store, ArjFormat.CompressedMost, ArjFormat.Compressed,
                     ArjFormat.CompressedFaster, ArjFormat.CompressedFastest]
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (pA, g) = drawBytes (g, 400)
              val (pB, g) = drawBytes (g, 350)
              val (pC, g) = drawBytes (g, 300)
              val (mIdx, g) = Random.int (0, 4) g
              val m = List.nth (methods, mIdx)
              fun mkH nm = {
                name = nm, fileType = ArjFormat.Binary, method = SOME m, mtime = NONE, atime = NONE,
                ctime = NONE, dosTime = NONE, fileMode = NONE, comment = "", extendedHeaders = [],
                firstChapter = 0, lastChapter = 0, encryption = NONE, passwordModifier = NONE
              }
              val base = Arj.createBytes Arj.defaultWriteOptions [
                {header = mkH "a.bin", data = pA},
                {header = mkH "b.bin", data = pB}
              ]
              (* Check ArjStream pull reader agrees with random-access Arj *)
              val r = ArjStream.readFromBytes Arj.defaultReadOptions base
              val sA = ArjStream.readAll (Option.valOf (ArjStream.nextEntry r))
              val sB = ArjStream.readAll (Option.valOf (ArjStream.nextEntry r))
              val _ = ArjStream.finishReader r

              (* Check ArjEditor preserves exact raw compressed bytes of untouched a.bin *)
              val a0 = Arj.openBytes base
              val rawA0 = Arj.readRawCompressed (a0, Arj.entryAt (a0, 0))
              val () = Arj.close a0
              val ed = ArjEditor.openBytes base
              val () = ArjEditor.replaceBytes ed ("b.bin", pC)
              val () = ArjEditor.addBytes ed (mkH "c.bin", pB)
              val updated = ArjEditor.commitToBytes Arj.defaultWriteOptions ed
              val () = ArjEditor.close ed

              val a1 = Arj.openBytes updated
              val rawA1 = Arj.readRawCompressed (a1, Option.valOf (Arj.find (a1, "a.bin")))
              val ok =
                sA = pA andalso sB = pB andalso
                Arj.entryCount a1 = 3 andalso
                rawA1 = rawA0 andalso
                Arj.readEntry (a1, Option.valOf (Arj.find (a1, "a.bin"))) = pA andalso
                Arj.readEntry (a1, Option.valOf (Arj.find (a1, "b.bin"))) = pC andalso
                Arj.readEntry (a1, Option.valOf (Arj.find (a1, "c.bin"))) = pB
              val () = Arj.close a1
            in
              ok andalso trial (t - 1, g)
            end
    in
      check ("Arj/ArjStream/ArjEditor model equivalence 25 trials", trial (25, Random.fromSeed 0w424242))
    end

  fun testArjProtectProp () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (p, g) = drawBytes (g, 4000)
              val base = Arj.createBytes Arj.defaultWriteOptions [
                {header = {name = "x.bin", fileType = ArjFormat.Binary, method = SOME ArjFormat.Store,
                           mtime = NONE, atime = NONE, ctime = NONE, dosTime = NONE, fileMode = NONE,
                           comment = "", extendedHeaders = [], firstChapter = 0, lastChapter = 0,
                           encryption = NONE, passwordModifier = NONE},
                 data = Word8Vector.concat [p, Word8Vector.tabulate (3500, fn i => Word8.fromInt ((i * 31) mod 256))]}
              ]
              val prot = ArjProtect.attachBytes {archiveBytes = base, factor = 1}
              val inf = Option.valOf (ArjProtect.inspectBytes prot)
              val baseLen = IntInf.toInt (#signatureOffset inf)
              val (o1, g) = Random.int (40, 950) g
              val (o2, g) = Random.int (40, 950) g
              val arr = Word8Array.tabulate (Word8Vector.length prot, fn i => Word8Vector.sub (prot, i))
              val () = Word8Array.update (arr, o1, Word8.xorb (Word8Array.sub (arr, o1), 0wxFF))
              val () = Word8Array.update (arr, 2048 + o2, Word8.xorb (Word8Array.sub (arr, 2048 + o2), 0wx55))
              val (rep, r) = ArjProtect.recoverBytes ArjProtect.defaultLimits {archiveBytes = Word8Array.vector arr, externalXrj = NONE}
              val ok =
                #repaired r andalso
                Word8VectorSlice.vector (Word8VectorSlice.slice (rep, 0, SOME baseLen)) =
                Word8VectorSlice.vector (Word8VectorSlice.slice (prot, 0, SOME baseLen))
            in
              ok andalso trial (t - 1, g)
            end
    in
      check ("ArjProtect 2-sector fault-injection recovery 15 trials", trial (15, Random.fromSeed 0w77777))
    end

  val tests =
    Test.describe "arj/props" [
      Test.it "arj-lz-prop" testArjLzProp,
      Test.it "arj-crypto-prop" testArjCryptoProp,
      Test.it "arj-stream-and-editor-model-prop" testArjStreamAndEditorModelProp,
      Test.it "arj-protect-2sector-prop" testArjProtectProp
    ]
end

structure ArjPropMain =
  Main (struct val name = "arj/props" val tests = ArjPropTests.tests end)
val () = ArjPropMain.main ()
