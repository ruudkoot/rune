(* libraries: test/unit compress *)
(* Deterministic seeded randomized property tests for Xz, Lz4, streaming Gzip, Unix .Z, Tar, TarStream, and TarEditor. *)
structure TarPropsTests =
struct
  val check = Expect.that

  val rngState = ref (0wxCAFEBABE : Word32.word)
  fun nextW32 () =
    let val s = Word32.+ (Word32.* (!rngState, 0wx19660D), 0wx3C6EF35F)
    in rngState := s; s end

  fun nextInt bound =
    if bound <= 0 then 0
    else Word32.toInt (Word32.mod (Word32.>> (nextW32 (), 0w4), Word32.fromInt bound))

  fun randPayload len =
    let val mode = nextInt 3
    in
      Word8Vector.tabulate (len, fn i =>
        if mode = 0 then Word8.fromInt (65 + (i mod 7))
        else if mode = 1 then Word8.fromInt (nextInt 256)
        else Word8.fromInt (if i mod 16 = 0 then 232 else nextInt 16))
    end

  val tests =
    Test.describe "tar/props" [
      Test.it "codec-7byte-chunk-invariance" (fn () =>
        let
          fun oneTrial k =
            if k >= 8 then ()
            else
              let
                val raw = randPayload (100 + nextInt 1200)
                val gz = Gzip.compress Deflate.Default raw
                val xz = Xz.compress Xz.defaultEncodeOptions raw
                val lz4 = Lz4.compress {
                  blockMaxSize = Lz4.Block64K,
                  blockIndependent = (k mod 2 = 0),
                  blockChecksum = true,
                  contentChecksum = true
                } raw
                val z = Lzw.compressUnix {maxBits = 12} raw
                fun checkStream (tag, decFn, enc) =
                  let
                    val dec = TarCodec.newDecoder {compression = decFn, limits = TarCodec.defaultDecodeLimits}
                    val n = Word8Vector.length enc
                    val acc = ref ([] : Word8Vector.vector list)
                    fun go p =
                      if p >= n then
                        let val {out, ...} = TarCodec.decodeChunk (dec, Word8VectorSlice.full (Word8Vector.fromList []))
                        in if Word8Vector.length out > 0 then acc := out :: !acc else () end
                      else
                        let val tk = Int.min (7, n - p)
                            val {out, ...} = TarCodec.decodeChunk (dec, Word8VectorSlice.slice (enc, p, SOME tk))
                            val () = if Word8Vector.length out > 0 then acc := out :: !acc else ()
                        in go (p + tk) end
                    val () = go 0
                    val () = TarCodec.finishDecode dec
                  in
                    check (tag ^ " #" ^ Int.toString k, Word8Vector.concat (List.rev (!acc)) = raw)
                  end
              in
                checkStream ("gz", TarCodec.Gzip Deflate.Default, gz);
                checkStream ("xz", TarCodec.Xz Xz.defaultEncodeOptions, xz);
                checkStream ("lz4", TarCodec.Lz4 Lz4.defaultEncodeOptions, lz4);
                check ("unixZ #" ^ Int.toString k, Lzw.decompressUnix {maxOutput = SOME (IntInf.fromInt 65536)} z = raw);
                oneTrial (k + 1)
              end
        in
          oneTrial 0
        end),

      Test.it "tar-and-tarstream-random-equivalence" (fn () =>
        let
          fun oneTrial k =
            if k >= 8 then ()
            else
              let
                val count = 1 + nextInt 8
                val specs = List.tabulate (count, fn i =>
                  {header = Tar.makeEntryHeader ("item_" ^ Int.toString k ^ "_" ^ Int.toString i ^ ".bin"),
                   data = randPayload (nextInt 900)})
                val comp =
                  case k mod 4 of
                    0 => TarCodec.Uncompressed
                  | 1 => TarCodec.Gzip Deflate.Fast
                  | 2 => TarCodec.Lz4 Lz4.defaultEncodeOptions
                  | _ => TarCodec.Xz Xz.defaultEncodeOptions
                val fmt = if k mod 2 = 0 then TarFormat.FormatPax else TarFormat.FormatGnu
                val opts : Tar.write_options = {
                  format = fmt, compression = comp,
                  reproducible = false, fixedTime = NONE, sortEntries = false
                }
                val bytes = Tar.createBytes opts specs
                val a = Tar.openBytes bytes
                val () = check ("count #" ^ Int.toString k, Tar.entryCount a = count)
                val pos = ref 0
                val n = Word8Vector.length bytes
                val r = TarStream.newReader Tar.defaultReadOptions (fn () =>
                  if !pos >= n then Word8Vector.fromList []
                  else
                    let val tk = Int.min (13, n - !pos)
                        val v = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, !pos, SOME tk))
                    in pos := !pos + tk; v end)
                fun cmpAll i =
                  if i >= count then ()
                  else
                    let
                      val e = Tar.entryAt (a, i)
                      val se = Option.valOf (TarStream.nextEntry r)
                    in
                      check ("name eq", #name e = #name (TarStream.entryInfo se));
                      check ("data eq", Tar.readEntry (a, e) = TarStream.readAll se);
                      cmpAll (i + 1)
                    end
                val () = cmpAll 0
                val _ = TarStream.finishReader r
                val () = Tar.close a
              in
                oneTrial (k + 1)
              end
        in
          oneTrial 0
        end),

      Test.it "editor-matches-pure-model" (fn () =>
        let
          val initModel = [
            ("k0.txt", Byte.stringToBytes "zero"),
            ("k1.txt", Byte.stringToBytes "one"),
            ("k2.txt", Byte.stringToBytes "two"),
            ("k3.txt", Byte.stringToBytes "three")
          ]
          val a0 = Tar.createBytes Tar.defaultWriteOptions
            (List.map (fn (n, d) => {header = Tar.makeEntryHeader n, data = d}) initModel)
          val ed = TarEditor.openBytes a0
          val () = TarEditor.replaceBytes ed ("k1.txt", Byte.stringToBytes "ONE_NEW")
          val () = ignore (TarEditor.remove ed "k2.txt")
          val () = TarEditor.rename ed {from = "k3.txt", to = "k3_moved.txt"}
          val () = TarEditor.addBytes ed (Tar.makeEntryHeader "k4.txt", Byte.stringToBytes "four")
          val expected = [
            ("k0.txt", Byte.stringToBytes "zero"),
            ("k1.txt", Byte.stringToBytes "ONE_NEW"),
            ("k3_moved.txt", Byte.stringToBytes "three"),
            ("k4.txt", Byte.stringToBytes "four")
          ]
          val a1Bytes = TarEditor.commitToBytes Tar.defaultWriteOptions ed
          val () = TarEditor.close ed
          val a1 = Tar.openBytes a1Bytes
          val actual = List.map (fn e => (#name e, Tar.readEntry (a1, e))) (Tar.entries a1)
          val () = Tar.close a1
        in
          check ("editor model eq", actual = expected)
        end)
    ]
end

structure TarPropsMain = Main (struct val name = "tar/props" val tests = TarPropsTests.tests end)
val () = TarPropsMain.main ()
