(* libraries: test/unit binary digest compress *)
(* Unit tests for RFC 7932 Brotli (static dictionary, all 121 transforms, encoder/decoder,
   streaming, bomb caps) and streaming Zlib (docs/plans/lib/http.md, M1). *)
structure BrotliAndZlibStreamTests =
struct
  val check = Expect.that
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))

  fun testBrotliRoundtripAndVectors () =
    let
      (* Empty RFC 7932 stream: WBITS=16 (0), ISLAST=1, ISLASTEMPTY=1 -> 0x06 *)
      val emptyDec = Brotli.decompress (unhex "06")
      val emptyRt = Brotli.decompress (Brotli.compress Deflate.Default (Word8Vector.fromList []))

      val html = Byte.stringToBytes (String.concat (List.tabulate (40, fn i =>
        "<html><head><title>Rune HTTP/3 &amp; Brotli Test " ^ Int.toString i
        ^ "</title></head><body><div class=\"content\">The quick brown fox jumps over the lazy dog. "
        ^ "application/json Content-Encoding: br gzip deflate zstd</div></body></html>\n")))
      val brStore = Brotli.compress Deflate.Store html
      val brFast  = Brotli.compress Deflate.Fast html
      val brDef   = Brotli.compress Deflate.Default html
      val decStore = Brotli.decompress brStore
      val decFast  = Brotli.decompress brFast
      val decDef   = Brotli.decompress brDef

      (* Streaming deflater + inflater *)
      val def = Brotli.newDeflater Deflate.Default
      val c1 = Brotli.deflateChunk (def, Word8VectorSlice.slice (html, 0, SOME 1000))
      val c2 = Brotli.deflateChunk (def, Word8VectorSlice.slice (html, 1000, NONE))
      val c3 = Brotli.finishDeflate def
      val inf = Brotli.newInflater Brotli.defaultDecodeOptions
      val _ = Brotli.inflateChunk (inf, Word8VectorSlice.full c1)
      val _ = Brotli.inflateChunk (inf, Word8VectorSlice.full c2)
      val _ = Brotli.inflateChunk (inf, Word8VectorSlice.full c3)
      val streamDec = Brotli.finishInflate inf

      (* Output cap bomb defense: real 27-byte brotli -q 11 10 MiB zero-bomb rejected immediately *)
      val brBomb10M = unhex "cbffff3ff82700e2b14020f7fe2fffff3ff04f00c4611180eefd07"
      val bombBlocked =
        (ignore (Brotli.decompressWithLimit (SOME 128) brDef); false)
        handle Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false
      val bomb10MBlocked =
        (ignore (Brotli.decompressWithLimit (SOME 65536) brBomb10M); false)
        handle Deflate.CompressError {code = "OUTPUT-LIMIT", ...} => true | _ => false

      (* Real brotli 1.1.0 -q 11 static dictionary + Appendix B transforms KAT (104 bytes -> 40 bytes) *)
      val dictKat = unhex "1b670030245da8d0c021074e5f5b6a15501e70355a89312f1ddfb5aa83210d139104094fa5568301"
      val dictExp = Byte.stringToBytes "The Government of the United States according to the information available between January and December."
      val dictDec = Brotli.decompress dictKat

      (* Window cap defense: WBITS=24 (16 MiB) stream header 0x3f rejected under 1 MiB cap *)
      val winBlocked =
        (ignore (Brotli.decompressWith {maxOutput = SOME (IntInf.fromInt 1024), maxWindowBytes = SOME 1048576} (unhex "3f")); false)
        handle Deflate.CompressError {code = "BROTLI-WINDOW-LIMIT", ...} => true | _ => false

      (* Single/few-symbol encoder inputs (exercises 1..4-symbol simple prefix codes) *)
      fun repStr (n, s) = Byte.stringToBytes (String.concat (List.tabulate (n, fn _ => s)))
      val s1 = repStr (200, "A")
      val s2 = repStr (100, "AB")
      val s3 = repStr (100, "ABC")
      val s4 = repStr (100, "ABCD")
      val fewSymOk =
        List.all (fn v =>
          Brotli.decompress (Brotli.compress Deflate.Default v) = v andalso
          Brotli.decompress (Brotli.compress Deflate.Fast v) = v) [s1, s2, s3, s4]

      (* 12-byte insLen bomb (mlen=1, insLen=16799809): must fail BROTLI-MLEN even under maxOutput=10 *)
      val insBombBlocked =
        (ignore (Brotli.decompressWithLimit (SOME 10) (unhex "020000004450e017c0ffff3f")); false)
        handle Deflate.CompressError {code = "BROTLI-MLEN", ...} => true | _ => false
      (* Non-canonical MNIBBLES (high nibble zero for >4 nibbles) *)
      val badMnibBlocked =
        (ignore (Brotli.decompress (unhex "040000014103")); false)
        handle Deflate.CompressError {code = "BROTLI-MLEN", ...} => true | _ => false
      (* 4-byte metadata skip bomb (16 MiB skip): must fail TRUNCATED without allocating 16 MiB *)
      val metaBombBlocked =
        (ignore (Brotli.decompress (unhex "ecffff7f")); false)
        handle Deflate.CompressError {code = "TRUNCATED", ...} => true | _ => false
      (* Trailing garbage after valid empty stream 0x06 *)
      val trailBlocked =
        (ignore (Brotli.decompress (unhex "0600")); false)
        handle Deflate.CompressError {code = "BROTLI-TRAILING", ...} => true | _ => false
      (* 1-byte WBITS=24 streams under default 16 MiB window cap:
         0x3f is a valid empty WBITS=24 stream (ISLAST=1, ISLASTEMPTY=1);
         0x0f is truncated mid-MLEN (ISLAST=0, MNIBBLES=0) and must fail TRUNCATED without 16 MiB pre-alloc *)
      val lazyRingEmpty = Word8Vector.length (Brotli.decompress (unhex "3f")) = 0
      val lazyRingTrunc =
        (ignore (Brotli.decompress (unhex "0f")); false)
        handle Deflate.CompressError {code = "TRUNCATED", ...} => true | _ => false
      (* Negative limits *)
      val negOutBlocked =
        (ignore (Brotli.decompressWith {maxOutput = SOME (IntInf.fromInt ~1), maxWindowBytes = NONE} (unhex "06")); false)
        handle Deflate.CompressError {code = "INVALID-LIMIT", ...} => true | _ => false
      val negWinBlocked =
        (ignore (Brotli.decompressWith {maxOutput = NONE, maxWindowBytes = SOME ~1} (unhex "06")); false)
        handle Deflate.CompressError {code = "INVALID-LIMIT", ...} => true | _ => false
      (* Streaming exact consumed with trailing bytes & error latching *)
      val brFramed = Word8Vector.concat [unhex "06", Byte.stringToBytes "EXTRA"]
      val stInf = Brotli.newInflater Brotli.defaultDecodeOptions
      val {consumed = stConsumed, finished = stFinished} =
        Brotli.inflateInto (stInf, Word8VectorSlice.full brFramed, fn _ => ())
      val () = ignore (Brotli.finishInflate stInf)
      val errInf = Brotli.newInflater Brotli.defaultDecodeOptions
      val e1 = (ignore (Brotli.inflateInto (errInf, Word8VectorSlice.full (unhex "040000014103"), fn _ => ())); false)
        handle Deflate.CompressError {code = "BROTLI-MLEN", ...} => true | _ => false
      val e2 = (ignore (Brotli.inflateChunk (errInf, Word8VectorSlice.full (unhex "06"))); false)
        handle Deflate.CompressError _ => true | _ => false
      val e3 = (ignore (Brotli.finishInflate errInf); false)
        handle Deflate.CompressError _ => true | _ => false
    in
      check ("RFC 7932 empty brotli stream 0x06 decodes to empty", Word8Vector.length emptyDec = 0 andalso Word8Vector.length emptyRt = 0);
      check ("Brotli Store/Fast/Default roundtrip and actually compresses HTML",
             decStore = html andalso decFast = html andalso decDef = html
             andalso Word8Vector.length brDef < Word8Vector.length html div 3);
      check ("Brotli 1/2/3/4-symbol simple prefix code roundtrip", fewSymOk);
      check ("Brotli 1.1.0 -q 11 Appendix A static dictionary + Appendix B transforms KAT", dictDec = dictExp);
      check ("Streaming Brotli deflater + inflater roundtrip", streamDec = html);
      check ("Brotli maxOutput bomb cap enforced (incl. 27-byte 10 MiB bomb)", bombBlocked andalso bomb10MBlocked);
      check ("Brotli maxWindowBytes cap enforced", winBlocked);
      check ("Brotli 12-byte insLen bomb rejected before literal read", insBombBlocked);
      check ("Brotli non-canonical MNIBBLES rejected", badMnibBlocked);
      check ("Brotli 16 MiB metadata skip bomb fails TRUNCATED without alloc", metaBombBlocked);
      check ("Brotli trailing garbage rejected", trailBlocked);
      check ("Brotli 1-byte WBITS=24 (0x3f empty, 0x0f TRUNCATED) without 16 MiB ring pre-alloc",
             lazyRingEmpty andalso lazyRingTrunc);
      check ("Brotli negative maxOutput/maxWindowBytes rejected", negOutBlocked andalso negWinBlocked);
      check ("Brotli inflateInto exact consumed with trailing bytes", stFinished andalso stConsumed = 1);
      check ("Brotli streaming error latching", e1 andalso e2 andalso e3)
    end

  fun testZlibStreaming () =
    let
      val payload = Byte.stringToBytes (String.concat (List.tabulate (100, fn i => "streaming-zlib-line-" ^ Int.toString i ^ "\n")))
      val d = Zlib.newDeflater Deflate.Default
      val p1 = Zlib.deflateChunk (d, Word8VectorSlice.slice (payload, 0, SOME 500))
      val p2 = Zlib.deflateChunk (d, Word8VectorSlice.slice (payload, 500, NONE))
      val p3 = Zlib.finishDeflate d
      val full = Word8Vector.concat [p1, p2, p3]
      val oneshotOk = (Zlib.decompress full = payload)
      (* 1-byte chunk invariance on Zlib.newInflater *)
      val inf = Zlib.newInflater {maxOutput = SOME (IntInf.fromInt 65536)}
      val outAcc = ref ([] : Word8Vector.vector list)
      val () = Word8Vector.appi (fn (i, _) =>
        let val {out, ...} = Zlib.inflateChunk (inf, Word8VectorSlice.slice (full, i, SOME 1))
        in if Word8Vector.length out > 0 then outAcc := out :: !outAcc else () end) full
      val () = Zlib.finishInflate inf
      val streamed = Word8Vector.concat (List.rev (!outAcc))
      (* Streaming Zlib error latching (must re-raise CompressError, never Subscript) *)
      val badInf = Zlib.newInflater {maxOutput = SOME (IntInf.fromInt 65536)}
      val z1 = (ignore (Zlib.inflateChunk (badInf, Word8VectorSlice.full (unhex "789d"))); false)
        handle Deflate.CompressError {code = "ZLIB-HEADER", ...} => true | _ => false
      val z2 = (ignore (Zlib.inflateChunk (badInf, Word8VectorSlice.full (unhex "789c030000000001"))); false)
        handle Deflate.CompressError _ => true | _ => false
      val z3 = (Zlib.finishInflate badInf; false)
        handle Deflate.CompressError _ => true | _ => false
      (* Bad checksum latching *)
      val n = Word8Vector.length full
      val badTrl = Word8Vector.tabulate (n, fn i =>
        if i = n - 1 then Word8.xorb (Word8Vector.sub (full, i), 0wxFF) else Word8Vector.sub (full, i))
      val chkInf = Zlib.newInflater {maxOutput = SOME (IntInf.fromInt 65536)}
      val c1 = (ignore (Zlib.inflateChunk (chkInf, Word8VectorSlice.full badTrl)); false)
        handle Deflate.CompressError {code = "ZLIB-CHECKSUM", ...} => true | _ => false
      val c2 = (ignore (Zlib.inflateChunk (chkInf, Word8VectorSlice.full (unhex "0102030405"))); false)
        handle Deflate.CompressError _ => true | _ => false
      val c3 = (Zlib.finishInflate chkInf; false)
        handle Deflate.CompressError _ => true | _ => false
    in
      check ("Streaming Zlib deflater matches one-shot Zlib.decompress", oneshotOk);
      check ("Streaming Zlib inflater 1-byte chunk invariance", streamed = payload);
      check ("Streaming Zlib header error latching", z1 andalso z2 andalso z3);
      check ("Streaming Zlib checksum error latching", c1 andalso c2 andalso c3)
    end

  val tests =
    Test.describe "compress/brotli-and-zlib-stream"
      [Test.it "brotli-roundtrip-and-caps" testBrotliRoundtripAndVectors,
       Test.it "zlib-streaming-1byte-invariance" testZlibStreaming]
end

structure BrotliAndZlibStreamMain = Main (struct val name = "compress/brotli-and-zlib-stream" val tests = BrotliAndZlibStreamTests.tests end)
val () = BrotliAndZlibStreamMain.main ()
