(* PMTiles v3 single-file cloud-native Hilbert-indexed tile archive reader and
   writer (docs/plans/lib/gis.md, M11).

   Implements: PM_TILES *)
structure PmTiles :> PM_TILES =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom

  datatype compression =
      UnknownCompression
    | None
    | Gzip
    | Brotli
    | Zstd

  datatype tile_type =
      UnknownType
    | Mvt
    | Png
    | Jpeg
    | Webp
    | Avif

  type header = {
    specVersion : int,
    rootDirOffset : IntInf.int,
    rootDirBytes : IntInf.int,
    jsonMetadataOffset : IntInf.int,
    jsonMetadataBytes : IntInf.int,
    leafDirsOffset : IntInf.int,
    leafDirsBytes : IntInf.int,
    tileDataOffset : IntInf.int,
    tileDataBytes : IntInf.int,
    addressedTilesCount : IntInf.int,
    tileEntriesCount : IntInf.int,
    tileContentsCount : IntInf.int,
    clustered : bool,
    internalCompression : compression,
    tileCompression : compression,
    tileType : tile_type,
    minZoom : int,
    maxZoom : int,
    minLonDeg : real,
    minLatDeg : real,
    maxLonDeg : real,
    maxLatDeg : real,
    centerZoom : int,
    centerLonDeg : real,
    centerLatDeg : real
  }

  type dir_entry = {
    tileId : Word64.word,
    offset : IntInf.int,
    length : IntInf.int,
    runLength : IntInf.int
  }

  type read_options = {
    limits : L.limits
  }

  type write_options = {
    internalCompression : compression,
    tileCompression : compression,
    tileType : tile_type,
    metadataJson : string,
    clustered : bool,
    maxRootDirBytes : int,
    minZoom : int option,
    maxZoom : int option,
    bounds : G.bbox option,
    center : {zoom : int, lonDeg : real, latDeg : real} option
  }

  val defaultReadOptions : read_options = {
    limits = L.defaults
  }

  val defaultWriteOptions : write_options = {
    internalCompression = Gzip,
    tileCompression = Gzip,
    tileType = Mvt,
    metadataJson = "{}",
    clustered = true,
    maxRootDirBytes = 16384,
    minZoom = NONE,
    maxZoom = NONE,
    bounds = NONE,
    center = NONE
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)
  fun failCell msg = E.fail (E.InvalidGridCell, msg)

  fun mapCompressErr (Deflate.CompressError {code, message, ...}) =
    if code = "OUTPUT-LIMIT" orelse code = "ZSTD-WINDOW-LIMIT" orelse code = "BROTLI-WINDOW-LIMIT" then
      failLim message
    else failFmt message
    | mapCompressErr ex = raise ex

  (* ---- PMTiles v3 Hilbert TileID <-> ZXY ---- *)

  fun accOffset (z : int) : Word64.word =
    if z <= 0 then 0w0
    else
      let
        val p4 = Word64.<< (0w1, Word.fromInt (2 * z))
      in
        Word64.div (p4 - 0w1, 0w3)
      end

  fun zxyToTileId (t as {z, x, y} : TileGrid.tile) : Word64.word =
    let
      val _ = TileGrid.tileToBounds t  (* validates 0 <= z <= 29 and x,y in [0, 2^z - 1] *)
    in
      if z = 0 then 0w0
      else accOffset z + GeoIndex.hilbertEncode z (x, y)
    end

  val maxZoomLimit = 29
  val maxTileIdBound : Word64.word = accOffset 30

  fun tileIdToZxy (tid : Word64.word) : TileGrid.tile =
    if tid >= maxTileIdBound then
      failCell "PMTiles tileId exceeds zoom 29"
    else if tid = 0w0 then
      {z = 0, x = 0, y = 0}
    else
      let
        fun findZ z =
          if z >= maxZoomLimit then maxZoomLimit
          else if tid < accOffset (z + 1) then z
          else findZ (z + 1)
        val z = findZ 1
        val d = tid - accOffset z
        val (x, y) = GeoIndex.hilbertDecode z d
      in
        {z = z, x = x, y = y}
      end

  (* ---- Compression & Enum Helpers ---- *)

  fun compFromByte 0 = UnknownCompression
    | compFromByte 1 = None
    | compFromByte 2 = Gzip
    | compFromByte 3 = Brotli
    | compFromByte 4 = Zstd
    | compFromByte c = failFmt ("unknown PMTiles compression byte: " ^ Int.toString c)

  fun compToByte UnknownCompression = 0
    | compToByte None = 1
    | compToByte Gzip = 2
    | compToByte Brotli = 3
    | compToByte Zstd = 4

  fun tileTypeFromByte 0 = UnknownType
    | tileTypeFromByte 1 = Mvt
    | tileTypeFromByte 2 = Png
    | tileTypeFromByte 3 = Jpeg
    | tileTypeFromByte 4 = Webp
    | tileTypeFromByte 5 = Avif
    | tileTypeFromByte t = failFmt ("unknown PMTiles tile_type byte: " ^ Int.toString t)

  fun tileTypeToByte UnknownType = 0
    | tileTypeToByte Mvt = 1
    | tileTypeToByte Png = 2
    | tileTypeToByte Jpeg = 3
    | tileTypeToByte Webp = 4
    | tileTypeToByte Avif = 5

  fun compressBytes (comp : compression, data : Word8Vector.vector) : Word8Vector.vector =
    case comp of
      None => data
    | Gzip => Gzip.compress Deflate.Default data
    | Brotli => Brotli.compress Deflate.Default data
    | Zstd => Zstd.compress Deflate.Default data
    | UnknownCompression => failFmt "PMTiles cannot compress with UnknownCompression"

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun clampBytesInt (x : IntInf.int) : int =
    if IntInf.<= (x, IntInf.fromInt 0) then 0
    else if IntInf.> (x, maxPlatIntInf) then IntInf.toInt maxPlatIntInf
    else IntInf.toInt x

  fun decompressBytes (lim : L.limits, comp : compression, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val maxOut = #maxInputBytes lim
    in
      case comp of
        None =>
          (L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length data)); data)
      | Gzip =>
          (Gzip.decompressWith (SOME maxOut) data handle ex => mapCompressErr ex)
      | Brotli =>
          (Brotli.decompressWith {maxOutput = SOME maxOut, maxWindowBytes = SOME (clampBytesInt maxOut)} data
           handle ex => mapCompressErr ex)
      | Zstd =>
          (Zstd.decompressWith {maxOutput = SOME maxOut, maxWindowBytes = SOME maxOut, multiFrame = true} data
           handle ex => mapCompressErr ex)
      | UnknownCompression => failFmt "PMTiles UnknownCompression cannot be decompressed"
    end

  (* ---- 127-Byte Header Codec ---- *)

  val headerSize = 127

  fun decodeHeader (bytes : Word8Vector.vector) : header =
    if Word8Vector.length bytes < headerSize then
      failFmt "truncated PMTiles v3 header"
    else if Byte.unpackStringVec (Word8VectorSlice.slice (bytes, 0, SOME 7)) <> "PMTiles" then
      failFmt "invalid PMTiles magic signature"
    else
      let
        val ver = Binary.getU8 (bytes, 7)
        val _ = if ver <> 3 then failFmt ("unsupported PMTiles version: " ^ Int.toString ver) else ()
        fun u64 off = Binary.getU64LE (bytes, off)
        fun degE7 off = Real.fromLargeInt (Int32.toLarge (Binary.getI32LE (bytes, off))) / 1.0e7
      in
        {
          specVersion = ver,
          rootDirOffset = u64 8,
          rootDirBytes = u64 16,
          jsonMetadataOffset = u64 24,
          jsonMetadataBytes = u64 32,
          leafDirsOffset = u64 40,
          leafDirsBytes = u64 48,
          tileDataOffset = u64 56,
          tileDataBytes = u64 64,
          addressedTilesCount = u64 72,
          tileEntriesCount = u64 80,
          tileContentsCount = u64 88,
          clustered = Binary.getU8 (bytes, 96) <> 0,
          internalCompression = compFromByte (Binary.getU8 (bytes, 97)),
          tileCompression = compFromByte (Binary.getU8 (bytes, 98)),
          tileType = tileTypeFromByte (Binary.getU8 (bytes, 99)),
          minZoom = Binary.getU8 (bytes, 100),
          maxZoom = Binary.getU8 (bytes, 101),
          minLonDeg = degE7 102,
          minLatDeg = degE7 106,
          maxLonDeg = degE7 110,
          maxLatDeg = degE7 114,
          centerZoom = Binary.getU8 (bytes, 118),
          centerLonDeg = degE7 119,
          centerLatDeg = degE7 123
        }
      end

  fun encodeHeader (h : header) : Word8Vector.vector =
    let
      val arr = Word8Array.array (headerSize, 0w0)
      val magic = Byte.stringToBytes "PMTiles"
      val () = Word8Array.copyVec {src = magic, dst = arr, di = 0}
      fun toE7 deg =
        if not (Real.isFinite deg) orelse deg < ~214.0 orelse deg > 214.0 then
          failFmt "PMTiles header coordinate out of valid E7 range"
        else
          Int32.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST (deg * 1.0e7))
      val _ =
        if #minZoom h < 0 orelse #minZoom h > 29
           orelse #maxZoom h < 0 orelse #maxZoom h > 29
           orelse #centerZoom h < 0 orelse #centerZoom h > 29
           orelse #minZoom h > #maxZoom h
        then failFmt "PMTiles header zoom range invalid"
        else ()
    in
      Binary.setU8 (arr, 7, 3);
      Binary.setU64LE (arr, 8, #rootDirOffset h);
      Binary.setU64LE (arr, 16, #rootDirBytes h);
      Binary.setU64LE (arr, 24, #jsonMetadataOffset h);
      Binary.setU64LE (arr, 32, #jsonMetadataBytes h);
      Binary.setU64LE (arr, 40, #leafDirsOffset h);
      Binary.setU64LE (arr, 48, #leafDirsBytes h);
      Binary.setU64LE (arr, 56, #tileDataOffset h);
      Binary.setU64LE (arr, 64, #tileDataBytes h);
      Binary.setU64LE (arr, 72, #addressedTilesCount h);
      Binary.setU64LE (arr, 80, #tileEntriesCount h);
      Binary.setU64LE (arr, 88, #tileContentsCount h);
      Binary.setU8 (arr, 96, if #clustered h then 1 else 0);
      Binary.setU8 (arr, 97, compToByte (#internalCompression h));
      Binary.setU8 (arr, 98, compToByte (#tileCompression h));
      Binary.setU8 (arr, 99, tileTypeToByte (#tileType h));
      Binary.setU8 (arr, 100, #minZoom h);
      Binary.setU8 (arr, 101, #maxZoom h);
      Binary.setI32LE (arr, 102, toE7 (#minLonDeg h));
      Binary.setI32LE (arr, 106, toE7 (#minLatDeg h));
      Binary.setI32LE (arr, 110, toE7 (#maxLonDeg h));
      Binary.setI32LE (arr, 114, toE7 (#maxLatDeg h));
      Binary.setU8 (arr, 118, #centerZoom h);
      Binary.setI32LE (arr, 119, toE7 (#centerLonDeg h));
      Binary.setI32LE (arr, 123, toE7 (#centerLatDeg h));
      Word8Array.vector arr
    end

  (* ---- Directory Codec ---- *)

  fun decodeVarint (bytes : Word8Vector.vector, off : int) : IntInf.int * int =
    case Leb128.decodeUnsigned (bytes, off) of
      SOME (v, off') =>
        if off' - off > 10 then failFmt "PMTiles varint exceeds 10 bytes"
        else (v, off')
    | NONE => failFmt "truncated PMTiles varint"

  fun decodeDirectory (lim : L.limits, bytes : Word8Vector.vector) : dir_entry vector =
    let
      val len = Word8Vector.length bytes
      val (nInf, p0) = decodeVarint (bytes, 0)
      val n =
        IntInf.toInt nInf
        handle Overflow => failLim "PMTiles directory entry count overflow"
      val maxEnt = #maxParts lim
      val _ =
        if n < 0 orelse n > maxEnt then
          failLim ("PMTiles directory entry count exceeds limit: " ^ Int.toString n)
        else if IntInf.fromInt n * IntInf.fromInt 4 > IntInf.fromInt (len - p0) then
          failFmt "PMTiles directory payload smaller than minimum encoded entry size"
        else ()
      fun readDeltaIds (i, p, prev, acc) =
        if i >= n then (Vector.fromList (List.rev acc), p)
        else
          let
            val (d, p') = decodeVarint (bytes, p)
            val tid = prev + d
            val _ =
              if tid < IntInf.fromInt 0 orelse tid >= Word64.toLargeInt maxTileIdBound then
                failFmt "PMTiles directory tileId out of range"
              else ()
          in
            readDeltaIds (i + 1, p', tid, Word64.fromLargeInt tid :: acc)
          end
      fun readUIntList (i, p, acc) =
        if i >= n then (Vector.fromList (List.rev acc), p)
        else
          let val (v, p') = decodeVarint (bytes, p)
          in readUIntList (i + 1, p', v :: acc) end
      val (ids, p1) = readDeltaIds (0, p0, IntInf.fromInt 0, [])
      val (runs, p2) = readUIntList (0, p1, [])
      val (lens, p3) = readUIntList (0, p2, [])
      fun readOffsets (i, p, prevEnd, acc) =
        if i >= n then (Vector.fromList (List.rev acc), p)
        else
          let
            val (raw, p') = decodeVarint (bytes, p)
            val actual =
              if raw = IntInf.fromInt 0 then prevEnd
              else raw - IntInf.fromInt 1
            val l = Vector.sub (lens, i)
            val _ =
              if actual < IntInf.fromInt 0 orelse l < IntInf.fromInt 0 then
                failFmt "PMTiles directory entry negative offset or length"
              else ()
          in
            readOffsets (i + 1, p', actual + l, actual :: acc)
          end
      val (offs, _) = readOffsets (0, p3, IntInf.fromInt 0, [])
      val maxTidInf = Word64.toLargeInt maxTileIdBound
    in
      Vector.tabulate (n, fn i =>
        let
          val tid = Vector.sub (ids, i)
          val run = Vector.sub (runs, i)
          val _ =
            if run < IntInf.fromInt 0 then
              failFmt "PMTiles directory entry negative runLength"
            else if Word64.toLargeInt tid + run > maxTidInf then
              failFmt "PMTiles directory entry runLength exceeds max zoom 29 tileId bound"
            else ()
        in
          {tileId = tid,
           offset = Vector.sub (offs, i),
           length = Vector.sub (lens, i),
           runLength = run}
        end)
    end

  fun encodeDirectory (entries : dir_entry list) : Word8Vector.vector =
    let
      val n = length entries
      val buf = ByteBuf.new (n * 5 + 8)
      val () = Leb128.pushUnsigned (buf, IntInf.fromInt n)
      val _ = List.foldl (fn (e : dir_entry, prev : IntInf.int) =>
        let
          val tid = Word64.toLargeInt (#tileId e)
          val delta = tid - prev
          val _ = if delta < IntInf.fromInt 0 then failFmt "PMTiles directory entries must be sorted by tileId" else ()
        in
          Leb128.pushUnsigned (buf, delta);
          tid
        end) (IntInf.fromInt 0) entries
      val () = List.app (fn e => Leb128.pushUnsigned (buf, #runLength e)) entries
      val () = List.app (fn e => Leb128.pushUnsigned (buf, #length e)) entries
      val _ = List.foldl (fn (e : dir_entry, (i, prevEnd : IntInf.int)) =>
        let
          val off = #offset e
          val len = #length e
          val encoded =
            if i > 0 andalso off = prevEnd then IntInf.fromInt 0
            else off + IntInf.fromInt 1
        in
          Leb128.pushUnsigned (buf, encoded);
          (i + 1, off + len)
        end) (0, IntInf.fromInt 0) entries
    in
      ByteBuf.toVector buf
    end

  fun findDirEntry (entries : dir_entry vector, tid : Word64.word) : dir_entry option =
    let
      val n = Vector.length entries
      fun bsearch (lo, hi, best) =
        if lo > hi then best
        else
          let
            val mid = lo + (hi - lo) div 2
            val e = Vector.sub (entries, mid)
          in
            case Word64.compare (#tileId e, tid) of
              EQUAL => SOME e
            | LESS => bsearch (mid + 1, hi, SOME e)
            | GREATER => bsearch (lo, mid - 1, best)
          end
    in
      if n = 0 then NONE else bsearch (0, n - 1, NONE)
    end

  (* ---- Writer ---- *)

  fun buildDirs (intComp : compression, maxRootBytes : int, entries : dir_entry list) :
      Word8Vector.vector * Word8Vector.vector =
    let
      val rootCand = compressBytes (intComp, encodeDirectory entries)
      val n = length entries
    in
      if n = 0 orelse Word8Vector.length rootCand <= maxRootBytes then
        (rootCand, Word8Vector.fromList [])
      else
        let
          fun splitChunks (xs : 'a list, k : int) : 'a list list =
            let
              fun takeN (ys, 0, acc) = (List.rev acc, ys)
                | takeN ([], _, acc) = (List.rev acc, [])
                | takeN (y :: yr, m, acc) = takeN (yr, m - 1, y :: acc)
              fun loop ([], acc) = List.rev acc
                | loop (ys, acc) =
                    let val (chunk, rest) = takeN (ys, k, [])
                    in loop (rest, chunk :: acc) end
            in
              loop (xs, [])
            end
          fun tryLeafSize leafSz =
            let
              val chunks = splitChunks (entries, leafSz)
              val leafBuf = ByteBuf.new 256
              fun buildLeaf ([], rootRev) = List.rev rootRev
                | buildLeaf (chunk :: rest, rootRev) =
                    let
                      val firstId = #tileId (hd chunk)
                      val leafOff = IntInf.fromInt (ByteBuf.length leafBuf)
                      val compLeaf = compressBytes (intComp, encodeDirectory chunk)
                      val leafLen = IntInf.fromInt (Word8Vector.length compLeaf)
                      val () = ByteBuf.pushBytes (leafBuf, compLeaf)
                      val rootEnt : dir_entry = {
                        tileId = firstId,
                        offset = leafOff,
                        length = leafLen,
                        runLength = IntInf.fromInt 0
                      }
                    in
                      buildLeaf (rest, rootEnt :: rootRev)
                    end
              val rootEntries = buildLeaf (chunks, [])
              val compRoot = compressBytes (intComp, encodeDirectory rootEntries)
            in
              if Word8Vector.length compRoot <= maxRootBytes orelse leafSz >= n then
                (compRoot, ByteBuf.toVector leafBuf)
              else
                tryLeafSize (Int.min (n, (leafSz * 3) div 2 + 1))
            end
          val initLeafSz = Int.max (16, n div 32)
        in
          tryLeafSize initLeafSz
        end
    end

  fun writeToSink (opts : write_options) (sink : ByteSink.sink)
                  (tiles : (TileGrid.tile * Word8Vector.vector) list) : unit =
    let
      val intComp = #internalCompression opts
      val tileComp = #tileCompression opts
      val maxRoot = Int.max (64, #maxRootDirBytes opts)

      (* Map zxy -> tileId and sort ascending; last duplicate wins if any. *)
      val keyed =
        List.map (fn (xyz, raw) =>
          let val tid = zxyToTileId xyz
          in (tid, xyz, raw) end) tiles
      val sorted0 =
        ListSort.sort (fn ((a, _, _), (b, _, _)) => Word64.compare (a, b)) keyed
      fun dedupIds ([], acc) = List.rev acc
        | dedupIds ([x], acc) = List.rev (x :: acc)
        | dedupIds ((x as (t1, _, _)) :: (y as (t2, _, _)) :: rest, acc) =
            if t1 = t2 then dedupIds (y :: rest, acc)
            else dedupIds (y :: rest, x :: acc)
      val sorted = dedupIds (sorted0, [])

      (* Compress and deduplicate identical tile payloads. *)
      val hashMap : (Word8Vector.vector * IntInf.int * IntInf.int) list StringMap.map ref =
        ref StringMap.empty
      val tileDataBuf = ByteBuf.new 1024
      val contentsCount = ref 0

      fun internPayload (raw : Word8Vector.vector) : IntInf.int * IntInf.int =
        let
          val h = Word64.toString (Fnv1a64.compute raw)
          val bucket = Option.getOpt (StringMap.find (!hashMap, h), [])
          val matchOpt =
            List.find (fn (prevRaw, _, _) =>
              Word8Vector.collate Word8.compare (prevRaw, raw) = EQUAL) bucket
        in
          case matchOpt of
            SOME (_, off, len) => (off, len)
          | NONE =>
              let
                val comp = compressBytes (tileComp, raw)
                val off = IntInf.fromInt (ByteBuf.length tileDataBuf)
                val len = IntInf.fromInt (Word8Vector.length comp)
              in
                ByteBuf.pushBytes (tileDataBuf, comp);
                hashMap := StringMap.insert (!hashMap, h, (raw, off, len) :: bucket);
                contentsCount := !contentsCount + 1;
                (off, len)
              end
        end

      val tilePlacements =
        List.map (fn (tid, xyz, raw) =>
          let val (off, len) = internPayload raw
          in (tid, xyz, off, len) end) sorted

      (* Run-length merge contiguous tileIds sharing exact (offset, length). *)
      fun rleMerge ([], acc) = List.rev acc
        | rleMerge ((tid, _, off, len) :: rest, []) =
            rleMerge (rest, [{tileId = tid, offset = off, length = len, runLength = IntInf.fromInt 1}])
        | rleMerge ((tid, _, off, len) :: rest, (cur : dir_entry) :: acc) =
            if #offset cur = off andalso #length cur = len
               andalso tid = #tileId cur + Word64.fromLargeInt (#runLength cur)
            then
              rleMerge (rest, {tileId = #tileId cur, offset = off, length = len,
                               runLength = #runLength cur + IntInf.fromInt 1} :: acc)
            else
              rleMerge (rest, {tileId = tid, offset = off, length = len,
                               runLength = IntInf.fromInt 1} :: cur :: acc)

      val dirEntries = rleMerge (tilePlacements, [])
      val (rootBytes, leafBytes) = buildDirs (intComp, maxRoot, dirEntries)
      val metaBytes = compressBytes (intComp, Byte.stringToBytes (#metadataJson opts))

      val rootOff = IntInf.fromInt headerSize
      val rootLen = IntInf.fromInt (Word8Vector.length rootBytes)
      val metaOff = rootOff + rootLen
      val metaLen = IntInf.fromInt (Word8Vector.length metaBytes)
      val leafOff = metaOff + metaLen
      val leafLen = IntInf.fromInt (Word8Vector.length leafBytes)
      val tileOff = leafOff + leafLen
      val tileLen = IntInf.fromInt (ByteBuf.length tileDataBuf)

      val (minZ, maxZ, autoBbox) =
        case sorted of
          [] => (0, 0, {minX = ~180.0, minY = ~85.0511287, maxX = 180.0, maxY = 85.0511287})
        | (_, z0, _) :: _ =>
            let
              val b0 = TileGrid.tileToBounds z0
            in
              List.foldl (fn ((_, xyz, _), (mn, mx, bb)) =>
                (Int.min (mn, #z xyz), Int.max (mx, #z xyz),
                 G.bboxUnion (bb, TileGrid.tileToBounds xyz)))
                (#z z0, #z z0, b0) sorted
            end
      val finalMinZ = Option.getOpt (#minZoom opts, minZ)
      val finalMaxZ = Option.getOpt (#maxZoom opts, maxZ)
      val finalBbox = Option.getOpt (#bounds opts, autoBbox)
      val (cZoom, cLon, cLat) =
        case #center opts of
          SOME c => (#zoom c, #lonDeg c, #latDeg c)
        | NONE =>
            (finalMinZ,
             0.5 * (#minX finalBbox + #maxX finalBbox),
             0.5 * (#minY finalBbox + #maxY finalBbox))

      val hdr : header = {
        specVersion = 3,
        rootDirOffset = rootOff,
        rootDirBytes = rootLen,
        jsonMetadataOffset = metaOff,
        jsonMetadataBytes = metaLen,
        leafDirsOffset = leafOff,
        leafDirsBytes = leafLen,
        tileDataOffset = tileOff,
        tileDataBytes = tileLen,
        addressedTilesCount = IntInf.fromInt (length sorted),
        tileEntriesCount = IntInf.fromInt (length dirEntries),
        tileContentsCount = IntInf.fromInt (!contentsCount),
        clustered = #clustered opts,
        internalCompression = intComp,
        tileCompression = tileComp,
        tileType = #tileType opts,
        minZoom = finalMinZ,
        maxZoom = finalMaxZ,
        minLonDeg = #minX finalBbox,
        minLatDeg = #minY finalBbox,
        maxLonDeg = #maxX finalBbox,
        maxLatDeg = #maxY finalBbox,
        centerZoom = cZoom,
        centerLonDeg = cLon,
        centerLatDeg = cLat
      }
    in
      ByteSink.writeBytes (sink, encodeHeader hdr);
      ByteSink.writeBytes (sink, rootBytes);
      ByteSink.writeBytes (sink, metaBytes);
      ByteSink.writeBytes (sink, leafBytes);
      ByteSink.writeSlice (sink, ByteBuf.toSlice tileDataBuf)
    end

  fun encode opts tiles =
    let
      val (sink, finish) = ByteSink.toBytes ()
      val () = writeToSink opts sink tiles
    in
      finish ()
    end

  fun writeFile opts path tiles =
    FileIo.withAtomicFile path (fn sink => writeToSink opts sink tiles)

  (* ---- Random-Access Reader ---- *)

  datatype reader = Reader of {
    lim : L.limits,
    src : ByteSource.source,
    total : IntInf.int,
    hdr : header,
    rootEntries : dir_entry vector,
    ownsSource : bool,
    closed : bool ref
  }

  fun checkRange (lim : L.limits, total : IntInf.int, label : string, off : IntInf.int, len : IntInf.int) : int =
    if off < IntInf.fromInt 0 orelse len < IntInf.fromInt 0 then
      failFmt ("negative PMTiles range for " ^ label)
    else if len > #maxInputBytes lim then
      failLim ("PMTiles " ^ label ^ " length exceeds maxInputBytes")
    else if off + len > total then
      failFmt ("PMTiles " ^ label ^ " range extends past EOF")
    else
      IntInf.toInt len
      handle Overflow => failLim ("PMTiles " ^ label ^ " length overflow")

  fun openReaderInternal (ownsSource : bool) (opts : read_options) (src : ByteSource.source) : reader =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val total = ByteSource.size src
      val _ = if total < IntInf.fromInt headerSize then failFmt "truncated PMTiles file" else ()
      val hdrBytes = ByteSource.readExact (src, IntInf.fromInt 0, headerSize)
      val hdr = decodeHeader hdrBytes
      val _ =
        if #rootDirOffset hdr < IntInf.fromInt headerSize then
          failFmt "PMTiles rootDirOffset overlaps 127-byte header"
        else ()
      val rootLen = checkRange (lim, total, "root directory", #rootDirOffset hdr, #rootDirBytes hdr)
      val rootRaw = ByteSource.readExact (src, #rootDirOffset hdr, rootLen)
      val rootDec = decompressBytes (lim, #internalCompression hdr, rootRaw)
      val rootEntries = decodeDirectory (lim, rootDec)
    in
      Reader {
        lim = lim,
        src = src,
        total = total,
        hdr = hdr,
        rootEntries = rootEntries,
        ownsSource = ownsSource,
        closed = ref false
      }
    end

  fun openReader opts src = openReaderInternal false opts src

  fun openFile opts path =
    let
      val src = ByteSource.fromFile path
    in
      openReaderInternal true opts src
      handle ex => (ByteSource.close src; raise ex)
    end

  fun readerHeader (Reader {hdr, ...}) = hdr

  fun closeReader (Reader {src, ownsSource, closed, ...}) =
    if !closed then ()
    else (closed := true; if ownsSource then ByteSource.close src else ())

  fun readMetadata (Reader {lim, src, total, hdr, closed, ...}) : string =
    if !closed then failFmt "PMTiles reader is closed"
    else if #jsonMetadataBytes hdr = IntInf.fromInt 0 then ""
    else
      let
        val len = checkRange (lim, total, "json metadata", #jsonMetadataOffset hdr, #jsonMetadataBytes hdr)
        val raw = ByteSource.readExact (src, #jsonMetadataOffset hdr, len)
        val dec = decompressBytes (lim, #internalCompression hdr, raw)
      in
        Byte.bytesToString dec
      end

  fun readTilePayload (lim, src, total, hdr : header, entry : dir_entry) : Word8Vector.vector =
    let
      val _ =
        if #tileDataOffset hdr < IntInf.fromInt headerSize then
          failFmt "PMTiles tileDataOffset overlaps 127-byte header"
        else if #offset entry + #length entry > #tileDataBytes hdr then
          failFmt "PMTiles tile payload extends past tileDataBytes section"
        else ()
      val absOff = #tileDataOffset hdr + #offset entry
      val len = checkRange (lim, total, "tile payload", absOff, #length entry)
      val raw = ByteSource.readExact (src, absOff, len)
    in
      decompressBytes (lim, #tileCompression hdr, raw)
    end

  fun readLeafEntries (lim, src, total, hdr : header, entry : dir_entry) : dir_entry vector =
    let
      val _ =
        if #leafDirsOffset hdr < IntInf.fromInt headerSize then
          failFmt "PMTiles leafDirsOffset overlaps 127-byte header"
        else if #offset entry + #length entry > #leafDirsBytes hdr then
          failFmt "PMTiles leaf directory extends past leafDirsBytes section"
        else ()
      val absOff = #leafDirsOffset hdr + #offset entry
      val len = checkRange (lim, total, "leaf directory", absOff, #length entry)
      val raw = ByteSource.readExact (src, absOff, len)
      val dec = decompressBytes (lim, #internalCompression hdr, raw)
    in
      decodeDirectory (lim, dec)
    end

  val maxLeafDepth = 3

  fun getTile (Reader {lim, src, total, hdr, rootEntries, closed, ...}, xyz : TileGrid.tile) :
      Word8Vector.vector option =
    if !closed then failFmt "PMTiles reader is closed"
    else
      let
        val tid = zxyToTileId xyz
        fun matchRun (e : dir_entry) : Word8Vector.vector option =
          if #runLength e <= IntInf.fromInt 0 then NONE
          else
            let
              val endId = Word64.toLargeInt (#tileId e) + #runLength e
            in
              if Word64.toLargeInt tid < endId then
                SOME (readTilePayload (lim, src, total, hdr, e))
              else NONE
            end
        fun lookup (entries : dir_entry vector, depth : int, visitedOffs : IntInf.int list) :
            Word8Vector.vector option =
          case findDirEntry (entries, tid) of
            NONE => NONE
          | SOME e =>
              if #runLength e = IntInf.fromInt 0 then
                if depth >= maxLeafDepth then
                  failFmt "PMTiles leaf directory nesting exceeds maximum depth"
                else if List.exists (fn oPrev => oPrev = #offset e) visitedOffs then
                  failFmt "PMTiles leaf directory cycle detected"
                else
                  let val leafEntries = readLeafEntries (lim, src, total, hdr, e) in
                    lookup (leafEntries, depth + 1, #offset e :: visitedOffs)
                  end
              else matchRun e
      in
        lookup (rootEntries, 0, [])
      end

  fun getTileFromSource opts src xyz =
    let
      val r = openReader opts src
    in
      getTile (r, xyz)
    end

  fun foldTiles (Reader {lim, src, total, hdr, rootEntries, closed, ...}) f init =
    if !closed then failFmt "PMTiles reader is closed"
    else
      let
        val maxExpanded = IntInf.fromInt (#maxGridCells lim)
        val expanded = ref (IntInf.fromInt 0)
        fun foldEntry (depth : int, visitedOffs : IntInf.int list) (e : dir_entry, acc) =
          if #runLength e = IntInf.fromInt 0 then
            if depth >= maxLeafDepth then
              failFmt "PMTiles leaf directory nesting exceeds maximum depth"
            else if List.exists (fn oPrev => oPrev = #offset e) visitedOffs then
              failFmt "PMTiles leaf directory cycle detected"
            else
              let val leafEntries = readLeafEntries (lim, src, total, hdr, e) in
                Vector.foldl (foldEntry (depth + 1, #offset e :: visitedOffs)) acc leafEntries
              end
          else foldLeafEntry (e, acc)
        and foldLeafEntry (e : dir_entry, acc) =
          let
            val run = #runLength e
            val baseId = #tileId e
            val _ =
              if run < IntInf.fromInt 0
                 orelse Word64.toLargeInt baseId + run > Word64.toLargeInt maxTileIdBound
              then failFmt "PMTiles directory entry runLength out of bounds"
              else if !expanded + run > maxExpanded then
                failLim "PMTiles foldTiles expanded tile count exceeds maxGridCells"
              else expanded := !expanded + run
            val payload = readTilePayload (lim, src, total, hdr, e)
            fun loop (k, a) =
              if k >= run then a
              else
                let
                  val tid = baseId + Word64.fromLargeInt k
                  val zxy = tileIdToZxy tid
                in
                  loop (k + IntInf.fromInt 1, f ((zxy, payload), a))
                end
          in
            loop (IntInf.fromInt 0, acc)
          end
      in
        Vector.foldl (foldEntry (0, [])) init rootEntries
      end
end
