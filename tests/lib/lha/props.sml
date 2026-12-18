(* libraries: test/unit random collections compress encoding *)
(* Randomized property tests for Lzh, Lha, LhaStream, and LhaEditor. *)
structure LhaPropsTests =
struct
  val check = Expect.that

  fun drawBytes (g, maxLen) =
    let
      val (n, g) = Random.int (0, maxLen) g
      val (mode, g) = Random.int (0, 3) g
      fun mk (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | mk (k, g, acc) =
            let
              val (b, g) =
                if mode = 0 then Random.int (65, 70) g
                else if mode = 1 then Random.int (0, 255) g
                else if mode = 2 then (65 + (k mod 3), g)
                else (32, g)
            in mk (k - 1, g, Word8.fromInt b :: acc) end
    in mk (n, g, []) end

  val encMethods = Vector.fromList [
    Lzh.Lh1, Lzh.Lh4, Lzh.Lh5, Lzh.Lh6, Lzh.Lh7, Lzh.Lhx, Lzh.Lzs, Lzh.Lz5
  ]

  val levelsVec = Vector.fromList [LhaFormat.Level0, LhaFormat.Level1, LhaFormat.Level2, LhaFormat.Level3]

  fun inflate7 (m, v) =
    let
      val nInf = IntInf.fromInt (Word8Vector.length v)
      val comp = Lzh.compress m v
      val inf = Lzh.newInflater (Lzh.defaultDecodeOptions (m, nInf))
      val acc = ref ([] : Word8Vector.vector list)
      val cn = Word8Vector.length comp
      fun lp off =
        if off >= cn then ()
        else
          let val take = Int.min (7, cn - off)
              val {out, consumed, finished} = Lzh.inflateChunk (inf, Word8VectorSlice.slice (comp, off, SOME take))
          in
            if Word8Vector.length out > 0 then acc := out :: !acc else ();
            if finished then () else lp (off + consumed)
          end
      val () = lp 0
      val () = Lzh.finishInflate inf
    in Word8Vector.concat (List.rev (!acc)) = v end

  fun testLzhAllMethodsProp () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (mi, g) = Random.int (0, Vector.length encMethods - 1) g
              val (v, g) = drawBytes (g, 900)
            in
              inflate7 (Vector.sub (encMethods, mi), v) andalso trial (t - 1, g)
            end
    in
      check ("Lzh all 8 encodable methods 48 randomized 7-byte streaming trials",
             trial (48, Random.fromSeed 0w20261213))
    end

  fun testLhaStreamEquivalenceProp () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (li, g) = Random.int (0, 3) g
              val lvl = Vector.sub (levelsVec, li)
              val (cnt, g) = Random.int (0, 5) g
              fun mkSpecs (0, g, acc) = (List.rev acc, g)
                | mkSpecs (k, g, acc) =
                    let val (v, g) = drawBytes (g, 400)
                        val sp = {header = Lha.makeEntryHeader ("d" ^ Int.toString (k mod 2) ^ "/f" ^ Int.toString k ^ ".bin"), data = v}
                    in mkSpecs (k - 1, g, sp :: acc) end
              val (specs, g) = mkSpecs (cnt, g, [])
              val opts : Lha.write_options = {
                headerLevel = lvl, defaultMethod = LhaFormat.Lh5, fallbackToStore = true,
                hostOs = LhaFormat.Unix, encoding = Encoding.Utf8, emitCodepage = false,
                emitWindowsTimestamps = false, emit64BitSizes = false, prefix = Word8Vector.fromList [],
                reproducible = false, fixedTime = NONE, sortEntries = false, maxStreamBufferBytes = 1024 * 1024
              }
              val bytes = Lha.createBytes opts specs
              val a = Lha.openBytes bytes
              val fromRandom = List.map (fn e => (#name e, Lha.readEntry (a, e))) (Lha.entries a)
              val r = LhaStream.readFromBytes Lha.defaultReadOptions bytes
              fun drain acc =
                case LhaStream.nextEntry r of
                  NONE => List.rev acc
                | SOME se => drain ((#name (LhaStream.entryInfo se), LhaStream.readAll se) :: acc)
              val fromStream = drain []
              val _ = LhaStream.finishReader r
            in
              fromRandom = fromStream andalso trial (t - 1, g)
            end
    in
      check ("Lha <-> LhaStream pull equivalence across Levels 0-3 (32 trials)",
             trial (32, Random.fromSeed 0w19890501))
    end

  fun testEditorModelAndRawCopyProp () =
    let
      fun trial (0, _) = true
        | trial (t, g) =
            let
              val (li, g) = Random.int (0, 3) g
              val targetLvl = Vector.sub (levelsVec, li)
              val (vKeep, g) = drawBytes (g, 500)
              val (vRepl, g) = drawBytes (g, 400)
              val (vAdd, g) = drawBytes (g, 400)
              val a0Bytes = Lha.createBytes Lha.defaultWriteOptions [
                {header = Lha.makeEntryHeader "keep.bin", data = vKeep},
                {header = Lha.makeEntryHeader "drop.bin", data = Byte.stringToBytes "bye"},
                {header = Lha.makeEntryHeader "edit.bin", data = Byte.stringToBytes "old"}
              ]
              val a0 = Lha.openBytes a0Bytes
              val rawKeep0 = Lha.readRawCompressed (a0, Lha.entryAt (a0, 0))
              val ed = LhaEditor.openBytes a0Bytes
              val () = ignore (LhaEditor.remove ed "drop.bin")
              val () = LhaEditor.replaceBytes ed ("edit.bin", vRepl)
              val () = LhaEditor.addBytes ed (Lha.makeEntryHeader "new.bin", vAdd)
              val () = LhaEditor.convertHeaderLevel ed targetLvl
              val a1Bytes = LhaEditor.commitToBytes Lha.defaultWriteOptions ed
              val a1 = Lha.openBytes a1Bytes
              val eKeep = Option.valOf (Lha.find (a1, "keep.bin"))
              val eEdit = Option.valOf (Lha.find (a1, "edit.bin"))
              val eNew = Option.valOf (Lha.find (a1, "new.bin"))
              val ok =
                Lha.entryCount a1 = 3 andalso
                Lha.find (a1, "drop.bin") = NONE andalso
                #level eKeep = targetLvl andalso
                Lha.readRawCompressed (a1, eKeep) = rawKeep0 andalso
                Lha.readEntry (a1, eKeep) = vKeep andalso
                Lha.readEntry (a1, eEdit) = vRepl andalso
                Lha.readEntry (a1, eNew) = vAdd
            in ok andalso trial (t - 1, g) end
    in
      check ("LhaEditor reference model + raw compressed byte preservation (24 trials)",
             trial (24, Random.fromSeed 0w99887766))
    end

  val tests =
    Test.describe "lha/props" [
      Test.it "lzh-all-8-methods-roundtrip" testLzhAllMethodsProp,
      Test.it "lha-stream-equivalence-levels-0-3" testLhaStreamEquivalenceProp,
      Test.it "lha-editor-model-and-raw-preservation" testEditorModelAndRawCopyProp
    ]
end

structure LhaPropsMain = Main (struct val name = "lha/props" val tests = LhaPropsTests.tests end)
val () = LhaPropsMain.main ()
