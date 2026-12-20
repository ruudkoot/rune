(* M11 capped-heap bomb-resistance proof: verifies all four image decompression,
   dimension, and progressive-scan bomb classes are rejected cleanly with
   structured LimitExceeded errors inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216) without OOM:
     1. PNG 4.3-gigapixel IHDR bomb (65535x65535 Rgba16 = 34.4 GB uncompressed)
     2. PNG 64 MiB ZLIB IDAT decompression bomb inside a 64x64 Gray8 PNG
     3. JPEG 4.3-gigapixel SOF0 bomb (65535x65535 3-component 8-bit)
     4. JPEG 200-scan progressive SOF2 scan bomb (> defaultLimits.maxScans=64) *)
structure ImageBombBound =
struct
  (* Self-contained IEEE 802.3 CRC-32 so this runner depends only on
     icc, exif, image, png, jpeg. *)
  val crcTable : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, c) =
          if k >= 8 then c
          else if Word32.andb (c, 0w1) <> 0w0 then
            step (k + 1, Word32.xorb (0wxEDB88320, Word32.>> (c, 0w1)))
          else
            step (k + 1, Word32.>> (c, 0w1))
      in
        step (0, Word32.fromInt i)
      end)

  fun crc32Update (crc : Word32.word, v : Word8Vector.vector) : Word32.word =
    let
      val n = Word8Vector.length v
      fun loop (i, c) =
        if i >= n then c
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, b), 0wxFF))
            val c' = Word32.xorb (Vector.sub (crcTable, idx), Word32.>> (c, 0w8))
          in
            loop (i + 1, c')
          end
    in
      loop (0, crc)
    end

  fun crc32Two (a : Word8Vector.vector, b : Word8Vector.vector) : Word32.word =
    Word32.xorb (crc32Update (crc32Update (0wxFFFFFFFF, a), b), 0wxFFFFFFFF)

  fun be32w (w : Word32.word) : Word8Vector.vector =
    let
      fun byteAt sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [byteAt 0w24, byteAt 0w16, byteAt 0w8, byteAt 0w0]
    end

  fun be32 (n : int) : Word8Vector.vector = be32w (Word32.fromInt n)

  val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

  fun mkChunk (tag : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val tagB = Byte.stringToBytes tag
      val crc = crc32Two (tagB, payload)
    in
      Word8Vector.concat [be32 (Word8Vector.length payload), tagB, payload, be32w crc]
    end

  fun mkIhdr (w : int, h : int, bd : int, ct : int) : Word8Vector.vector =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w,
      be32 h,
      Word8Vector.fromList [Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0, 0w0]
    ])

  fun mkIend () : Word8Vector.vector =
    mkChunk ("IEND", Word8Vector.fromList [])

  (* Construct a valid RFC 1950 + RFC 1951 fixed-Huffman ZLIB stream that
     inflates to exactly `n` zero bytes (`n >= 1`) using O(n / 258 * 13 / 8)
     bytes (~413 KiB for 64 MiB of zeros) with zero intermediate list garbage.

     RFC 1951 section 3.2.6 fixed Huffman codes (packed MSB-first into the
     LSB-first bitstream):
       - block header: BFINAL=1 (1b), BTYPE=01 (2b) -> 0b011 (3 bits)
       - literal 0x00: 00110000 (8b) -> reversed 00001100 = 0x0C (8 bits)
       - length 258 (sym 285): 11000101 (8b) -> reversed 10100011 = 0xA3 (8 bits)
       - distance 1 (code 0): 00000 (5 bits)
       - EOB (sym 256): 0000000 (7 bits)
     Adler-32 of `n` zero bytes: s1 = 1, s2 = n mod 65521. *)
  fun mkZeroZlib (n : int) : Word8Vector.vector =
    let
      val copies = (n - 1) div 258
      val rem = (n - 1) mod 258
      val totalBits = 3 + 8 + copies * 13 + rem * 8 + 7
      val deflateBytes = (totalBits + 7) div 8
      val totalLen = 2 + deflateBytes + 4
      val arr = Word8Array.array (totalLen, 0w0)

      (* ZLIB header: CMF=0x78 (DEFLATE, 32 KiB window), FLG=0x01 (FCHECK: 30721 mod 31 = 0) *)
      val () = Word8Array.update (arr, 0, 0wx78)
      val () = Word8Array.update (arr, 1, 0wx01)

      val outPos = ref 2
      val bitBuf = ref (0w0 : Word32.word)
      val bitCount = ref 0

      fun flushBytes () =
        if !bitCount >= 8 then (
          Word8Array.update (arr, !outPos, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
          outPos := !outPos + 1;
          bitBuf := Word32.>> (!bitBuf, 0w8);
          bitCount := !bitCount - 8;
          flushBytes ()
        ) else ()

      fun putBits (v : Word32.word, nb : int) = (
        bitBuf := Word32.orb (!bitBuf, Word32.<< (v, Word.fromInt (!bitCount)));
        bitCount := !bitCount + nb;
        flushBytes ()
      )

      fun putCopies i =
        if i >= copies then ()
        else (
          putBits (0wxA3, 13); (* sym 285 (8 bits = 0xA3) followed by dist 0 (5 zero bits) *)
          putCopies (i + 1)
        )

      fun putRem i =
        if i >= rem then ()
        else (
          putBits (0wx0C, 8);
          putRem (i + 1)
        )

      val () = putBits (0w3, 3)     (* BFINAL=1, BTYPE=01 (Fixed Huffman) *)
      val () = putBits (0wx0C, 8)   (* literal 0x00 *)
      val () = putCopies 0
      val () = putRem 0
      val () = putBits (0w0, 7)     (* EOB sym 256 *)
      val () =
        if !bitCount > 0 then (
          Word8Array.update (arr, !outPos, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
          outPos := !outPos + 1
        ) else ()

      (* Adler-32 trailer (big-endian): s1 = 1, s2 = n mod 65521 *)
      val s2 = n mod 65521
      val p = !outPos
      val () = Word8Array.update (arr, p, Word8.fromInt (s2 div 256))
      val () = Word8Array.update (arr, p + 1, Word8.fromInt (s2 mod 256))
      val () = Word8Array.update (arr, p + 2, 0w0)
      val () = Word8Array.update (arr, p + 3, 0w1)
    in
      Word8Array.vector arr
    end

  (* JPEG marker segment helper *)
  fun jpegSeg (marker : int, payload : int list) : int list =
    let val len = List.length payload + 2
    in [0xFF, marker, len div 256, len mod 256] @ payload end

  fun toVec (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  fun testBomb1PngHugeIhdr () : bool =
    let
      (* 65535 x 65535 Rgba16 = 4.29 gigapixels = 34.4 GB uncompressed! *)
      val tinyZlib = mkZeroZlib 1
      val bomb = Word8Vector.concat [
        pngSig,
        mkIhdr (65535, 65535, 16, 6),
        mkChunk ("IDAT", tinyZlib),
        mkIend ()
      ]
      val hdr = Png.inspectHeader bomb
      val hdrOk =
        #width hdr = 65535 andalso #height hdr = 65535
        andalso #bitDepth hdr = 16 andalso #colorType hdr = 6
      val rejected =
        BombHarness.expectReject {
          name = "png-huge-ihdr",
          run = fn () => Png.decode bomb,
          isExpected = fn Png.PngError {code = Png.LimitExceeded, ...} => true | _ => false
        }
    in
      hdrOk andalso rejected
    end

  fun testBomb2Png64MiBZlib () : bool =
    let
      (* First prove mkZeroZlib emits a genuinely valid RFC 1950/1951 stream
         by decoding a 64x64 Gray8 PNG (exact 4160 unfiltered zero bytes). *)
      val validPng = Word8Vector.concat [
        pngSig,
        mkIhdr (64, 64, 8, 0),
        mkChunk ("IDAT", mkZeroZlib (64 * 65)),
        mkIend ()
      ]
      val validImg = Png.decode validPng
      val validOk = Image.width validImg = 64 andalso Image.height validImg = 64

      (* Now attack a 64x64 Gray8 PNG with a valid 64 MiB zero ZLIB stream! *)
      val bombZlib = mkZeroZlib (64 * 1024 * 1024)
      val bombPng = Word8Vector.concat [
        pngSig,
        mkIhdr (64, 64, 8, 0),
        mkChunk ("IDAT", bombZlib),
        mkIend ()
      ]
      val rejected =
        BombHarness.expectReject {
          name = "png-64mib-zlib",
          run = fn () => Png.decode bombPng,
          isExpected = fn Png.PngError {code = Png.LimitExceeded, ...} => true | _ => false
        }
    in
      validOk andalso rejected
    end

  fun testBomb3JpegHugeSof0 () : bool =
    let
      val q64 = List.tabulate (64, fn _ => 8)
      val bomb = toVec (
        [0xFF, 0xD8]
        @ jpegSeg (0xDB, 0x00 :: q64)
        @ jpegSeg (0xC0, [8, 0xFF, 0xFF, 0xFF, 0xFF, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      val info = Jpeg.inspectHeader bomb
      val hdrOk =
        #width info = 65535 andalso #height info = 65535
        andalso #components info = 3 andalso #precision info = 8
        andalso #mode info = Jpeg.Baseline
      val rejected =
        BombHarness.expectReject {
          name = "jpeg-huge-sof0",
          run = fn () => Jpeg.decode bomb,
          isExpected = fn Jpeg.JpegError {code = Jpeg.LimitExceeded, ...} => true | _ => false
        }
    in
      hdrOk andalso rejected
    end

  fun testBomb4Jpeg200ScanProgressive () : bool =
    let
      val q64 = List.tabulate (64, fn _ => 8)
      val dcBits1 = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val dcVals1 = [0]
      (* 16x16 1-component SOF2 has 2x2 = 4 blocks; each DC=0 uses 1-bit code 0,
         so 4 zero bits + 4 pad 1-bits = 0x0F per minimal SOS scan. *)
      val oneScan = jpegSeg (0xDA, [1, 1, 0x00, 0, 0, 0]) @ [0x0F]
      val prefix = toVec (
        [0xFF, 0xD8]
        @ jpegSeg (0xDB, 0x00 :: q64)
        @ jpegSeg (0xC2, [8, 0, 16, 0, 16, 1, 1, 0x11, 0])
        @ jpegSeg (0xC4, [0x00] @ dcBits1 @ dcVals1)
      )
      val scanVec = toVec oneScan
      val eoi = toVec [0xFF, 0xD9]
      val scans200 = List.tabulate (200, fn _ => scanVec)
      val bomb = Word8Vector.concat (prefix :: (scans200 @ [eoi]))

      val info = Jpeg.inspectHeader bomb
      val hdrOk =
        #width info = 16 andalso #height info = 16
        andalso #mode info = Jpeg.Progressive
      val rejected =
        BombHarness.expectReject {
          name = "jpeg-200-scan-progressive",
          run = fn () => Jpeg.decode bomb,
          isExpected = fn Jpeg.JpegError {code = Jpeg.LimitExceeded, ...} => true | _ => false
        }
    in
      hdrOk andalso rejected
    end

  fun testBomb5BoundedFileRead () : bool =
    let
      val tmpPath = OS.FileSys.tmpName ()
      val chunk64k = Word8Vector.tabulate (65536, fn _ => 0w0)
      fun write20M () =
        let
          val os = BinIO.openOut tmpPath
          fun lp 0 = () | lp k = (BinIO.output (os, chunk64k); lp (k - 1))
        in
          (lp 320; BinIO.closeOut os)
          handle ex => ((BinIO.closeOut os handle _ => ()); raise ex)
        end
      val pngLim : Png.limits = {
        maxWidth = 64, maxHeight = 64, maxPixels = 4096,
        maxMetadataBytes = 1024, maxFrames = 1
      }
      val jpegLim : Jpeg.limits = {
        maxWidth = 64, maxHeight = 64, maxPixels = 4096,
        maxMetadataBytes = 1024, maxScans = 16
      }
      val ok =
        (write20M ();
         BombHarness.expectReject {
           name = "png-20mib-bounded-file",
           run = fn () => Png.decodeFileWithLimits pngLim tmpPath,
           isExpected = fn Png.PngError {code = Png.LimitExceeded, ...} => true | _ => false
         }
         andalso BombHarness.expectReject {
           name = "jpeg-20mib-bounded-file",
           run = fn () => Jpeg.decodeFileWithLimits jpegLim tmpPath,
           isExpected = fn Jpeg.JpegError {code = Jpeg.LimitExceeded, ...} => true | _ => false
         })
        handle ex => ((OS.FileSys.remove tmpPath handle _ => ()); raise ex)
      val () = OS.FileSys.remove tmpPath handle _ => ()
    in
      ok
    end

  fun main () =
    BombHarness.runSuite {
      suite = "image-bomb-bound",
      checks = [
        ("png-ihdr", testBomb1PngHugeIhdr),
        ("png-zlib", testBomb2Png64MiBZlib),
        ("jpeg-sof0", testBomb3JpegHugeSof0),
        ("jpeg-200scan", testBomb4Jpeg200ScanProgressive),
        ("png-jpeg-bounded-file", testBomb5BoundedFileRead)
      ]
    }
end

val () = ImageBombBound.main ()
