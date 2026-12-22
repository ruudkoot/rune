(* M20 capped-heap bomb-resistance proof for lib/gis/raster inside a hard 16 MiB
   VM heap cap (--heap-size 16777216 --heap-limit 16777216):
     1. geotiff-huge-dims: 65535x65535 & 1,000,000x1,000,000 pixel-dimension headers
     2. geotiff-cyclic-ifds: IFD0 self-loop, 2-cycle IFD0->IFD1->IFD0, BigTIFF cycle
     3. geotiff-strip-tile-bombs: bogus 1e9 StripByteCounts/TileByteCounts & ZLIB bomb
     4. geotiff-geokey-bomb: malicious 60,000 GeoKey count & OOB param offset
     5. ascii-grid-and-hgt-bombs: oversized NCOLS/NROWS ASCII Grid & SRTM .hgt bombs *)
structure GisRasterBombBound =
struct
  structure E = GisError
  structure GR = GeoRaster
  structure GT = GeoTiff
  structure AG = AsciiGrid

  fun raisesGis (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.GisError {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  fun bytesOf (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  (* Build a minimal Classic Little-Endian TIFF with IFD0 having `entries` (12 bytes each).
     Data after the IFD starts at offset `8 + 2 + 12 * n + 4`. *)
  fun mkClassicTiff (entries : (int * int * int * int) list, trailing : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = List.length entries
      val buf = Word8Array.array (8 + 2 + 12 * n + 4, 0w0)
      val () = (
        Word8Array.update (buf, 0, 0wx49);
        Word8Array.update (buf, 1, 0wx49);
        Binary.setU16LE (buf, 2, 42);
        Binary.setU32LE (buf, 4, 0w8);
        Binary.setU16LE (buf, 8, n)
      )
      fun writeEntry (idx, (tag, ftype, cnt, valOrOff)) =
        let val base = 10 + idx * 12
        in
          Binary.setU16LE (buf, base, tag);
          Binary.setU16LE (buf, base + 2, ftype);
          Binary.setU32LE (buf, base + 4, Word32.fromInt cnt);
          Binary.setU32LE (buf, base + 8, Word32.fromInt valOrOff)
        end
      fun writeAll (_, []) = ()
        | writeAll (i, e :: es) = (writeEntry (i, e); writeAll (i + 1, es))
      val () = writeAll (0, entries)
    in
      Word8Vector.concat [Word8Array.vector buf, trailing]
    end

  (* Self-contained RFC 1950 + RFC 1951 fixed-Huffman zero ZLIB generator *)
  fun mkZeroZlib (n : int) : Word8Vector.vector =
    let
      val copies = (n - 1) div 258
      val rem = (n - 1) mod 258
      val totalBits = 3 + 8 + copies * 13 + rem * 8 + 7
      val deflateBytes = (totalBits + 7) div 8
      val totalLen = 2 + deflateBytes + 4
      val arr = Word8Array.array (totalLen, 0w0)
      val () = (Word8Array.update (arr, 0, 0wx78); Word8Array.update (arr, 1, 0wx01))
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
        else (putBits (0wxA3, 13); putCopies (i + 1))
      fun putRem i =
        if i >= rem then ()
        else (putBits (0wx0C, 8); putRem (i + 1))
      val () = (putBits (0w3, 3); putBits (0wx0C, 8); putCopies 0; putRem 0; putBits (0w0, 7))
      val () =
        if !bitCount > 0 then (
          Word8Array.update (arr, !outPos, Word8.fromInt (Word32.toInt (Word32.andb (!bitBuf, 0wxFF))));
          outPos := !outPos + 1
        ) else ()
      val s2 = n mod 65521
      val p = !outPos
      val () = (
        Word8Array.update (arr, p, Word8.fromInt (s2 div 256));
        Word8Array.update (arr, p + 1, Word8.fromInt (s2 mod 256));
        Word8Array.update (arr, p + 2, 0w0);
        Word8Array.update (arr, p + 3, 0w1)
      )
    in
      Word8Array.vector arr
    end

  fun testHugeDimensionHeaders () : bool =
    let
      val huge65k = mkClassicTiff ([
        (256, 3, 1, 65535), (* ImageWidth *)
        (257, 3, 1, 65535), (* ImageLength *)
        (258, 3, 1, 8),     (* BitsPerSample *)
        (259, 3, 1, 1),     (* Compression=1 *)
        (262, 3, 1, 1),     (* Photometric=1 *)
        (273, 4, 1, 90),    (* StripOffsets *)
        (277, 3, 1, 1),     (* SamplesPerPixel *)
        (279, 4, 1, 1)      (* StripByteCounts *)
      ], bytesOf [0])
      val huge1M = mkClassicTiff ([
        (256, 4, 1, 1000000),
        (257, 4, 1, 1000000),
        (258, 3, 1, 8),
        (259, 3, 1, 1),
        (262, 3, 1, 1),
        (273, 4, 1, 90),
        (277, 3, 1, 1),
        (279, 4, 1, 1)
      ], bytesOf [0])
      val tinyTileLim : GR.limits = {
        maxWidth = 128, maxHeight = 128, maxPixels = 16384,
        maxBands = 4, maxTotalSamples = 65536, maxInputBytes = 1048576
      }
    in
      raisesGis ("geotiff-65535x65535-read", [E.LimitExceeded, E.FormatError], fn () =>
        GT.read huge65k)
      andalso raisesGis ("geotiff-1Mx1M-read", [E.LimitExceeded, E.FormatError], fn () =>
        GT.read huge1M)
      andalso raisesGis ("geotiff-strict-dims", [E.LimitExceeded, E.FormatError], fn () =>
        GT.readWithLimits tinyTileLim huge65k)
    end

  fun testCyclicIfds () : bool =
    let
      val selfLoop = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        0, 0, 8, 0, 0, 0
      ]
      val twoCycle = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        0, 0, 14, 0, 0, 0,
        0, 0, 8, 0, 0, 0
      ]
      val bigTiffSelfLoop = bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        16, 0, 0, 0, 0, 0, 0, 0
      ]
    in
      raisesGis ("geotiff-ifd-self-loop-read", [E.FormatError], fn () => GT.read selfLoop)
      andalso raisesGis ("geotiff-ifd-self-loop-cog", [E.FormatError], fn () => GT.validateCog selfLoop)
      andalso raisesGis ("geotiff-ifd-2cycle-read", [E.FormatError], fn () => GT.read twoCycle)
      andalso raisesGis ("geotiff-bigtiff-loop-read", [E.FormatError], fn () => GT.read bigTiffSelfLoop)
    end

  fun testStripTileByteCountAndZlibBombs () : bool =
    let
      (* Bogus StripByteCounts = 500,000,000 on 1-byte payload *)
      val bogusStripCount = mkClassicTiff ([
        (256, 3, 1, 4),
        (257, 3, 1, 4),
        (258, 3, 1, 8),
        (259, 3, 1, 1),
        (262, 3, 1, 1),
        (273, 4, 1, 110),
        (277, 3, 1, 1),
        (279, 4, 1, 500000000)
      ], bytesOf [0])

      (* Bogus TileByteCounts = 500,000,000 on 1-byte payload *)
      val bogusTileCount = mkClassicTiff ([
        (256, 3, 1, 16),
        (257, 3, 1, 16),
        (258, 3, 1, 8),
        (259, 3, 1, 1),
        (262, 3, 1, 1),
        (277, 3, 1, 1),
        (322, 3, 1, 16),  (* TileWidth *)
        (323, 3, 1, 16),  (* TileLength *)
        (324, 4, 1, 134), (* TileOffsets *)
        (325, 4, 1, 500000000) (* TileByteCounts *)
      ], bytesOf [0])

      (* Deflate ZLIB decompression bomb: 2x2 Gray8 image (4 bytes) with 64 KiB zero stream *)
      val zlibBomb = mkZeroZlib 65536
      val stripOff = 8 + 2 + 8 * 12 + 4
      val deflateBombTiff = mkClassicTiff ([
        (256, 3, 1, 2),
        (257, 3, 1, 2),
        (258, 3, 1, 8),
        (259, 3, 1, 8),   (* Compression = Deflate *)
        (262, 3, 1, 1),
        (273, 4, 1, stripOff),
        (277, 3, 1, 1),
        (279, 4, 1, Word8Vector.length zlibBomb)
      ], zlibBomb)
    in
      raisesGis ("geotiff-bogus-strip-bytecount", [E.FormatError, E.LimitExceeded], fn () =>
        GT.read bogusStripCount)
      andalso raisesGis ("geotiff-bogus-tile-bytecount", [E.FormatError, E.LimitExceeded], fn () =>
        GT.read bogusTileCount)
      andalso raisesGis ("geotiff-deflate-zlib-bomb", [E.FormatError, E.LimitExceeded], fn () =>
        GT.read deflateBombTiff)
    end

  fun testMaliciousGeoKeyCount () : bool =
    let
      val bogusDir = Word8Array.array (8, 0w0)
      val () = (
        Binary.setU16LE (bogusDir, 0, 1);
        Binary.setU16LE (bogusDir, 2, 1);
        Binary.setU16LE (bogusDir, 4, 0);
        Binary.setU16LE (bogusDir, 6, 60000)
      )
      val bogusTag : Tiff.raw_tag = {
        tag = GT.tagGeoKeyDirectory, fieldType = 3, count = 4,
        bytes = Word8Array.vector bogusDir
      }
      (* Embed bogus GeoKeyDirectory in a minimal 1x1 Classic TIFF *)
      val dataOff = 8 + 2 + 9 * 12 + 4
      val gkOff = dataOff + 1
      val tiffWithBadGk = mkClassicTiff ([
        (256, 3, 1, 1),
        (257, 3, 1, 1),
        (258, 3, 1, 8),
        (259, 3, 1, 1),
        (262, 3, 1, 1),
        (273, 4, 1, dataOff),
        (277, 3, 1, 1),
        (279, 4, 1, 1),
        (GT.tagGeoKeyDirectory, 3, 4, gkOff)
      ], Word8Vector.concat [bytesOf [42], Word8Array.vector bogusDir])

      (* Out-of-bounds GeoAsciiParams offset inside GeoKey *)
      val oobGkDir = Word8Array.array (16, 0w0)
      val () = (
        Binary.setU16LE (oobGkDir, 0, 1);
        Binary.setU16LE (oobGkDir, 2, 1);
        Binary.setU16LE (oobGkDir, 4, 0);
        Binary.setU16LE (oobGkDir, 6, 1);
        Binary.setU16LE (oobGkDir, 8, 1026);
        Binary.setU16LE (oobGkDir, 10, GT.tagGeoAsciiParams);
        Binary.setU16LE (oobGkDir, 12, 100);
        Binary.setU16LE (oobGkDir, 14, 9999)
      )
      val oobGkTag : Tiff.raw_tag = {
        tag = GT.tagGeoKeyDirectory, fieldType = 3, count = 8,
        bytes = Word8Array.vector oobGkDir
      }
    in
      raisesGis ("geokey-60000-count-decode", [E.LimitExceeded, E.FormatError], fn () =>
        GT.decodeGeoKeys (Tiff.LittleEndian, [bogusTag]))
      andalso raisesGis ("geokey-60000-count-tiff-read", [E.LimitExceeded, E.FormatError], fn () =>
        GT.read tiffWithBadGk)
      andalso raisesGis ("geokey-oob-ascii-offset", [E.FormatError, E.LimitExceeded], fn () =>
        GT.decodeGeoKeys (Tiff.LittleEndian, [oobGkTag]))
    end

  fun testAsciiGridAndHgtBombs () : bool =
    let
      val hugeAsc =
        "NCOLS 1000000\nNROWS 1000000\nXLLCORNER 0.0\nYLLCORNER 0.0\nCELLSIZE 1.0\nNODATA_VALUE -9999\n1 2\n"
      val badAsc =
        "NCOLS 2\nNROWS 2\nXLLCORNER 0.0\nYLLCORNER 0.0\nCELLSIZE -5.0\n1 2\n3 4\n"
      val tinyHgt = Word8Vector.tabulate (50, fn _ => 0w0)
      val bogusHgtSize = Word8Vector.tabulate (1024, fn _ => 0w0)
    in
      raisesGis ("asc-1M-x-1M-header", [E.LimitExceeded], fn () =>
        AG.readAsc hugeAsc)
      andalso raisesGis ("asc-strict-limits", [E.LimitExceeded], fn () =>
        AG.readAscWithLimits GR.strictLimits "NCOLS 5000\nNROWS 5000\nXLLCORNER 0\nYLLCORNER 0\nCELLSIZE 1\n0\n")
      andalso raisesGis ("asc-negative-cellsize", [E.FormatError, E.InvalidGeometry], fn () =>
        AG.readAsc badAsc)
      andalso raisesGis ("hgt-bad-length", [E.FormatError], fn () =>
        AG.readHgt {bytes = tinyHgt, swLatDeg = 0.0, swLonDeg = 0.0})
      andalso raisesGis ("hgt-oversized-strict", [E.LimitExceeded], fn () =>
        AG.readHgtWith {
          limits = {
            maxWidth = 8, maxHeight = 8, maxPixels = 64,
            maxBands = 1, maxTotalSamples = 64, maxInputBytes = 128
          },
          swLatDeg = 0.0, swLonDeg = 0.0, size = SOME 16
        } bogusHgtSize)
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "gis-raster-bomb-bound",
      checks = [
        ("geotiff-huge-dims", testHugeDimensionHeaders),
        ("geotiff-cyclic-ifds", testCyclicIfds),
        ("geotiff-strip-tile-bombs", testStripTileByteCountAndZlibBombs),
        ("geotiff-geokey-bomb", testMaliciousGeoKeyCount),
        ("ascii-grid-and-hgt-bombs", testAsciiGridAndHgtBombs)
      ]
    }
end

val () = GisRasterBombBound.main ()
