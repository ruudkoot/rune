(* libraries: test/unit compress *)
(* Unit tests for TarCodec: magic auto-detection, path suffix mapping, and streaming encode/decode across all 8 codecs. *)
structure TarCodecTests =
struct
  val check = Expect.that

  val allCodecs : (string * TarCodec.compression) list = [
    ("none", TarCodec.Uncompressed),
    ("gzip", TarCodec.Gzip Deflate.Default),
    ("bzip2", TarCodec.Bzip2 1),
    ("xz", TarCodec.Xz Xz.defaultEncodeOptions),
    ("zstd", TarCodec.Zstd Zstd.defaultEncodeOptions),
    ("lz4", TarCodec.Lz4 Lz4.defaultEncodeOptions),
    ("lzma", TarCodec.Lzma Lzma.defaultEncodeOptions),
    ("compress", TarCodec.UnixCompress)
  ]

  fun streamRoundTrip (c : TarCodec.compression, raw : Word8Vector.vector) : Word8Vector.vector =
    let
      val enc = TarCodec.newEncoder c
      val n = Word8Vector.length raw
      val encAcc = ref ([] : Word8Vector.vector list)
      fun feedEnc p =
        if p >= n then ()
        else
          let
            val tk = Int.min (257, n - p)
            val o1 = TarCodec.encodeChunk (enc, Word8VectorSlice.slice (raw, p, SOME tk))
            val () = if Word8Vector.length o1 > 0 then encAcc := o1 :: !encAcc else ()
          in feedEnc (p + tk) end
      val () = feedEnc 0
      val tail = TarCodec.finishEncode enc
      val comp = Word8Vector.concat (List.rev (tail :: !encAcc))
      val det = TarCodec.detectCompression comp
      val () = check ("detect " ^ TarCodec.compressionName c,
                      TarCodec.compressionName det = TarCodec.compressionName c)
      val dec = TarCodec.newDecoder {compression = det, limits = TarCodec.defaultDecodeLimits}
      val cn = Word8Vector.length comp
      val decAcc = ref ([] : Word8Vector.vector list)
      fun feedDec p =
        if p >= cn then
          let val {out, ...} = TarCodec.decodeChunk (dec, Word8VectorSlice.full (Word8Vector.fromList []))
          in if Word8Vector.length out > 0 then decAcc := out :: !decAcc else () end
        else
          let
            val tk = Int.min (131, cn - p)
            val {out, ...} = TarCodec.decodeChunk (dec, Word8VectorSlice.slice (comp, p, SOME tk))
            val () = if Word8Vector.length out > 0 then decAcc := out :: !decAcc else ()
          in feedDec (p + tk) end
      val () = feedDec 0
      val () = TarCodec.finishDecode dec
    in
      Word8Vector.concat (List.rev (!decAcc))
    end

  val tests =
    Test.describe "tar/codec" [
      Test.it "all-8-codecs-streaming-and-magic-detect" (fn () =>
        let
          val raw = Byte.stringToBytes (String.concat (List.tabulate (80, fn i =>
            "tar codec streaming record #" ^ Int.toString i ^ " abcdef0123456789\n")))
        in
          List.app (fn (nm, c) =>
            (check ("one-shot " ^ nm,
                    TarCodec.decompressBytes {compression = c, limits = TarCodec.defaultDecodeLimits}
                      (TarCodec.compressBytes c raw) = raw);
             check ("stream " ^ nm, streamRoundTrip (c, raw) = raw))) allCodecs
        end),

      Test.it "path-suffix-mapping" (fn () =>
        let
          val cases = [
            ("a.tar", "none"),
            ("a.tar.gz", "gzip"),
            ("a.tgz", "gzip"),
            ("a.tar.bz2", "bzip2"),
            ("a.tbz2", "bzip2"),
            ("a.tar.xz", "xz"),
            ("a.txz", "xz"),
            ("a.tar.zst", "zstd"),
            ("a.tzst", "zstd"),
            ("a.tar.lz4", "lz4"),
            ("a.tar.lzma", "lzma"),
            ("a.tar.Z", "compress"),
            ("a.taz", "compress")
          ]
        in
          List.app (fn (p, exp) =>
            check (p, TarCodec.compressionName (TarCodec.compressionFromPath p) = exp)) cases
        end)
    ]
end

structure TarCodecMain = Main (struct val name = "tar/codec" val tests = TarCodecTests.tests end)
val () = TarCodecMain.main ()
