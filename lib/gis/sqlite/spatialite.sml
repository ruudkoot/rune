(* SpatiaLite binary geometry BLOB codec and idx_* SqliteRtree spatial query
   interop built over lib/sqlite and lib/gis (docs/plans/lib/gis.md, M12).

   Implements: SPATIA_LITE *)
structure SpatiaLite :> SPATIA_LITE =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure BR = ByteReader
  structure BB = ByteBuf

  type decoded_blob = {
    srid : int,
    mbr : GeoGeom.bbox,
    compressed : bool,
    geom : GeoGeom.t
  }

  type geometry_column = {
    tableName : string,
    columnName : string,
    geometryType : int,
    coordDim : GeoGeom.dim,
    srid : int,
    spatialIndexEnabled : int
  }

  type row = {
    pkid : Int64.int,
    geometry : GeoGeom.t option,
    properties : (string * SqliteValue.value) list
  }

  type t = {
    conn : Sqlite.db,
    lim : GisLimits.limits,
    ownsConn : bool
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)
  fun failWkb msg = E.fail (E.InvalidWkb, msg)
  fun failWkbDet (msg, det) = E.failDetail (E.InvalidWkb, msg, det)

  fun checkIdent (what : string, s : string) : string =
    if s = "" then failFmt ("empty SQL identifier for " ^ what)
    else if CharVector.exists (fn c => c = #"\000") s then
      failFmt ("NUL byte in SQL identifier for " ^ what)
    else s

  fun quoteIdent (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      val () = CharVector.app (fn c =>
        if c = #"\"" then CharBuf.pushString (buf, "\"\"")
        else CharBuf.pushChar (buf, c)) s
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  (* ---- SpatiaLite Binary Geometry BLOB Codec ---- *)

  fun readOrder b =
    case b of
      0 => Binary.BigEndian
    | 1 => Binary.LittleEndian
    | _ => failWkbDet ("invalid SpatiaLite endianness byte", Int.toString b)

  fun readU32 ord r =
    case ord of
      Binary.BigEndian => BR.readU32BE r
    | Binary.LittleEndian => BR.readU32LE r

  fun readI32 ord r =
    let val (w, r1) = readU32 ord r
    in (Int32.toInt (Binary.word32ToInt32 w), r1) end

  fun readF64 ord r =
    case ord of
      Binary.BigEndian => BR.readF64BE r
    | Binary.LittleEndian => BR.readF64LE r

  fun isSpatiaLiteBlob (v : Word8Vector.vector) : bool =
    let val n = Word8Vector.length v
    in
      n >= 44
      andalso Word8Vector.sub (v, 0) = 0wx00
      andalso (Word8Vector.sub (v, 1) = 0wx00 orelse Word8Vector.sub (v, 1) = 0wx01)
      andalso Word8Vector.sub (v, 38) = 0wx7C
      andalso Word8Vector.sub (v, n - 1) = 0wxFE
    end

  fun isCompressedBlob (v : Word8Vector.vector) : bool =
    if not (isSpatiaLiteBlob v) then false
    else
      let
        val ord = if Word8Vector.sub (v, 1) = 0wx00 then Binary.BigEndian else Binary.LittleEndian
        val typeInt = Int32.toInt (Binary.getI32 ord (v, 39))
      in
        typeInt >= 1000000
      end

  type dec_state = {
    lim : GisLimits.limits,
    coords : int ref,
    rings : int ref,
    parts : int ref
  }

  fun mkDecState lim : dec_state = {
    lim = lim,
    coords = ref 0,
    rings = ref 0,
    parts = ref 0
  }

  fun bumpCoords (st : dec_state, n) =
    let val next = !(#coords st) + n
    in L.checkCoords (#lim st, next); #coords st := next end

  fun bumpRings (st : dec_state, n) =
    let val next = !(#rings st) + n
    in L.checkRings (#lim st, next); #rings st := next end

  fun bumpParts (st : dec_state, n) =
    let val next = !(#parts st) + n
    in L.checkParts (#lim st, next); #parts st := next end

  fun readCheckedCount (st : dec_state, ord, r, minBytesPerElem, cap, what) =
    let
      val (w, r1) = readU32 ord r
      val n =
        case Binary.u32ToInt w of
          SOME i => i
        | NONE => E.failDetail (E.LimitExceeded, what ^ " count exceeds integer range", Word32.toString w)
      val _ =
        if n < 0 orelse n > cap then
          E.failDetail (E.LimitExceeded, what ^ " count exceeds limit",
            Int.toString n ^ " > " ^ Int.toString cap)
        else ()
      val rem = BR.remaining r1 - 1 (* leave 1 byte for trailing 0xFE *)
      val maxFit = if rem < 0 then 0 else rem div minBytesPerElem
      val _ =
        if n > maxFit then
          failWkbDet ("truncated SpatiaLite BLOB in " ^ what,
            "count=" ^ Int.toString n ^ ", remaining=" ^ Int.toString rem)
        else ()
    in
      (n, r1)
    end

  fun readCoord (ord, d, r) : G.coord * BR.t =
    let
      val (x, r1) = readF64 ord r
      val (y, r2) = readF64 ord r1
      val (z, r3) =
        if G.hasZ d then
          let val (zv, rz) = readF64 ord r2 in (SOME zv, rz) end
        else (NONE, r2)
      val (m, r4) =
        if G.hasM d then
          let val (mv, rm) = readF64 ord r3 in (SOME mv, rm) end
        else (NONE, r3)
    in
      ({x = x, y = y, z = z, m = m}, r4)
    end

  fun readCoordArray (st : dec_state, ord, d, r, what) : G.coord vector * BR.t =
    let
      val elemBytes = G.dimComponents d * 8
      val cap = #maxCoords (#lim st) - !(#coords st)
      val (n, r1) = readCheckedCount (st, ord, r, elemBytes, cap, what)
      val _ = bumpCoords (st, n)
      fun loop (i, curR, acc) =
        if i >= n then (Vector.fromList (List.rev acc), curR)
        else
          let val (c, nextR) = readCoord (ord, d, curR)
          in loop (i + 1, nextR, c :: acc) end
    in
      loop (0, r1, [])
    end

  fun decodeTypeInt (typeInt : int) : int * G.dim =
    if typeInt >= 1000000 then
      failFmtDet ("compressed SpatiaLite geometry BLOBs are not supported", Int.toString typeInt)
    else if typeInt < 0 then
      failWkbDet ("invalid negative SpatiaLite geometry type", Int.toString typeInt)
    else
      let
        val baseType = typeInt mod 1000
        val dimCode = typeInt div 1000
        val d =
          case dimCode of
            0 => G.XY
          | 1 => G.XYZ
          | 2 => G.XYM
          | 3 => G.XYZM
          | _ => failWkbDet ("unsupported SpatiaLite dimension code", Int.toString typeInt)
      in
        (baseType, d)
      end

  fun joinDim (d1, d2) =
    case (G.hasZ d1 orelse G.hasZ d2, G.hasM d1 orelse G.hasM d2) of
      (false, false) => G.XY
    | (true, false) => G.XYZ
    | (false, true) => G.XYM
    | (true, true) => G.XYZM

  fun decodeEntity (st : dec_state, ord : Binary.order, depth : int, r : BR.t)
      : (G.geom * G.dim * int) * BR.t =
    let
      val _ = L.checkDepth (#lim st, depth)
      val (typeInt, r1) = readI32 ord r
      val (baseType, d) = decodeTypeInt typeInt

      fun readSubEntities (curR, expectedTypes : int list option, what : string) =
        let
          val cap = #maxParts (#lim st) - !(#parts st)
          val (n, rNext) = readCheckedCount (st, ord, curR, 5, cap, what)
          val _ = bumpParts (st, n)
          fun loop (i, cr, acc, dAcc) =
            if i >= n then (List.rev acc, dAcc, cr)
            else
              let
                val (marker, cr1) = BR.readU8 cr
                val _ =
                  if marker <> 0x69 then
                    failWkbDet ("expected SpatiaLite sub-entity marker 0x69", Int.toString marker)
                  else ()
                val ((subG, subD, subBase), cr2) = decodeEntity (st, ord, depth + 1, cr1)
                val _ =
                  case expectedTypes of
                    NONE => ()
                  | SOME allowed =>
                      if List.exists (fn t => t = subBase) allowed then ()
                      else failWkbDet ("unexpected child geometry type in " ^ what, Int.toString subBase)
              in
                loop (i + 1, cr2, subG :: acc, joinDim (dAcc, subD))
              end
        in
          loop (0, rNext, [], d)
        end

      fun readLinearRing (curR, what) =
        (bumpRings (st, 1); readCoordArray (st, ord, d, curR, what))

      fun readPolygonRings curR =
        let
          val cap = #maxRings (#lim st) - !(#rings st)
          val (numRings, rNext) = readCheckedCount (st, ord, curR, 4, cap, "polygon rings")
        in
          if numRings = 0 then (NONE, rNext)
          else
            let
              val (ext, rAfterExt) = readLinearRing (rNext, "exterior ring")
              fun loopHoles (i, cr, acc) =
                if i >= numRings - 1 then
                  (SOME {exterior = ext, holes = Vector.fromList (List.rev acc)}, cr)
                else
                  let val (h, nh) = readLinearRing (cr, "hole ring")
                  in loopHoles (i + 1, nh, h :: acc) end
            in
              loopHoles (0, rAfterExt, [])
            end
        end
    in
      case baseType of
        1 =>
          let
            val _ = bumpCoords (st, 1)
            val (c, r2) = readCoord (ord, d, r1)
            val g =
              if Real.isNan (#x c) andalso Real.isNan (#y c) then G.Point NONE
              else G.Point (SOME c)
          in
            ((g, d, baseType), r2)
          end
      | 2 =>
          let val (cs, r2) = readCoordArray (st, ord, d, r1, "LineString points")
          in ((G.LineString cs, d, baseType), r2) end
      | 3 =>
          let val (pOpt, r2) = readPolygonRings r1
          in ((G.Polygon pOpt, d, baseType), r2) end
      | 4 =>
          let
            val (subs, dOut, r2) = readSubEntities (r1, SOME [1], "MultiPoint")
            val pts =
              List.foldr (fn (sub, acc) =>
                case sub of
                  G.Point (SOME c) => c :: acc
                | G.Point NONE => acc
                | _ => failWkb "non-Point inside SpatiaLite MultiPoint") [] subs
          in
            ((G.MultiPoint (Vector.fromList pts), dOut, baseType), r2)
          end
      | 5 =>
          let
            val (subs, dOut, r2) = readSubEntities (r1, SOME [2], "MultiLineString")
            val lines =
              Vector.fromList (List.map (fn sub =>
                case sub of G.LineString cs => cs | _ => failWkb "non-LineString in MultiLineString") subs)
          in
            ((G.MultiLineString lines, dOut, baseType), r2)
          end
      | 6 =>
          let
            val (subs, dOut, r2) = readSubEntities (r1, SOME [3], "MultiPolygon")
            val polys =
              List.foldr (fn (sub, acc) =>
                case sub of
                  G.Polygon (SOME p) => p :: acc
                | G.Polygon NONE => acc
                | _ => failWkb "non-Polygon in MultiPolygon") [] subs
          in
            ((G.MultiPolygon (Vector.fromList polys), dOut, baseType), r2)
          end
      | 7 =>
          let
            val (subs, dOut, r2) = readSubEntities (r1, NONE, "GeometryCollection")
          in
            ((G.GeometryCollection (Vector.fromList subs), dOut, baseType), r2)
          end
      | _ => failWkbDet ("unsupported SpatiaLite geometry type", Int.toString baseType)
    end

  fun decodeBlobWith (lim : GisLimits.limits) (v : Word8Vector.vector) : decoded_blob =
    let
      val _ = L.validate lim
      val _ = L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length v))
      val r0 = BR.fromVector v
    in
      (let
         val (b0, r1) = BR.readU8 r0
         val _ = if b0 <> 0x00 then failWkbDet ("missing SpatiaLite 0x00 start marker", Int.toString b0) else ()
         val (ordByte, r2) = BR.readU8 r1
         val ord = readOrder ordByte
         val (srid, r3) = readI32 ord r2
         val (minX, r4) = readF64 ord r3
         val (minY, r5) = readF64 ord r4
         val (maxX, r6) = readF64 ord r5
         val (maxY, r7) = readF64 ord r6
         val (mbrEnd, r8) = BR.readU8 r7
         val _ = if mbrEnd <> 0x7C then failWkbDet ("missing SpatiaLite 0x7C MBR end marker", Int.toString mbrEnd) else ()
         val st = mkDecState lim
         val ((geom, dim, _), r9) = decodeEntity (st, ord, 1, r8)
         val (endByte, r10) = BR.readU8 r9
         val _ = if endByte <> 0xFE then failWkbDet ("missing SpatiaLite 0xFE end marker", Int.toString endByte) else ()
         val _ = if not (BR.isEmpty r10) then failWkb "unexpected trailing bytes after SpatiaLite 0xFE marker" else ()
         val sridOpt = if srid > 0 then SOME srid else NONE
       in
         {srid = srid,
          mbr = {minX = minX, minY = minY, maxX = maxX, maxY = maxY},
          compressed = false,
          geom = {srid = sridOpt, dim = dim, geom = geom}}
       end)
      handle BR.Truncated {offset, wanted, remaining} =>
        failWkbDet ("truncated SpatiaLite BLOB",
          "offset=" ^ Int.toString offset ^ ", wanted=" ^ Int.toString wanted ^ ", remaining=" ^ Int.toString remaining)
    end

  fun decodeBlob v = #geom (decodeBlobWith L.defaults v)

  val nanVal : real = Real.posInf - Real.posInf

  fun typeCode (baseType : int, d : G.dim) : Int32.int =
    let
      val off =
        case d of
          G.XY => 0
        | G.XYZ => 1000
        | G.XYM => 2000
        | G.XYZM => 3000
    in
      Int32.fromInt (baseType + off)
    end

  fun writeCoord (buf, ord, d, c : G.coord) =
    (BB.pushF64 ord (buf, #x c);
     BB.pushF64 ord (buf, #y c);
     if G.hasZ d then BB.pushF64 ord (buf, Option.getOpt (#z c, 0.0)) else ();
     if G.hasM d then BB.pushF64 ord (buf, Option.getOpt (#m c, 0.0)) else ())

  fun writeNanCoord (buf, ord, d) =
    (BB.pushF64 ord (buf, nanVal);
     BB.pushF64 ord (buf, nanVal);
     if G.hasZ d then BB.pushF64 ord (buf, nanVal) else ();
     if G.hasM d then BB.pushF64 ord (buf, nanVal) else ())

  fun writeCoordVec (buf, ord, d, cs : G.coord vector) =
    (BB.pushU32 ord (buf, Word32.fromInt (Vector.length cs));
     Vector.app (fn c => writeCoord (buf, ord, d, c)) cs)

  fun writePolyRings (buf, ord, d, pOpt) =
    case pOpt of
      NONE => BB.pushU32 ord (buf, 0w0)
    | SOME {exterior, holes} =>
        (BB.pushU32 ord (buf, Word32.fromInt (1 + Vector.length holes));
         writeCoordVec (buf, ord, d, exterior);
         Vector.app (fn h => writeCoordVec (buf, ord, d, h)) holes)

  fun writeEntity (buf, ord, d, g : G.geom) =
    case g of
      G.Point NONE =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (1, d)));
         writeNanCoord (buf, ord, d))
    | G.Point (SOME c) =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (1, d)));
         writeCoord (buf, ord, d, c))
    | G.LineString cs =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (2, d)));
         writeCoordVec (buf, ord, d, cs))
    | G.Polygon pOpt =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (3, d)));
         writePolyRings (buf, ord, d, pOpt))
    | G.MultiPoint cs =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (4, d)));
         BB.pushU32 ord (buf, Word32.fromInt (Vector.length cs));
         Vector.app (fn c =>
           (BB.pushByte (buf, 0wx69);
            writeEntity (buf, ord, d, G.Point (SOME c)))) cs)
    | G.MultiLineString ls =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (5, d)));
         BB.pushU32 ord (buf, Word32.fromInt (Vector.length ls));
         Vector.app (fn cs =>
           (BB.pushByte (buf, 0wx69);
            writeEntity (buf, ord, d, G.LineString cs))) ls)
    | G.MultiPolygon ps =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (6, d)));
         BB.pushU32 ord (buf, Word32.fromInt (Vector.length ps));
         Vector.app (fn p =>
           (BB.pushByte (buf, 0wx69);
            writeEntity (buf, ord, d, G.Polygon (SOME p)))) ps)
    | G.GeometryCollection gs =>
        (BB.pushU32 ord (buf, Binary.int32ToWord32 (typeCode (7, d)));
         BB.pushU32 ord (buf, Word32.fromInt (Vector.length gs));
         Vector.app (fn sub =>
           (BB.pushByte (buf, 0wx69);
            writeEntity (buf, ord, d, sub))) gs)

  fun encodeBlob (ord : Binary.order) (g : G.t) : Word8Vector.vector =
    let
      val buf = BB.new 80
      val sridInt = Option.getOpt (#srid g, ~1)
      val srid =
        Int32.fromInt sridInt
        handle Overflow =>
          E.failDetail (E.InvalidCrs, "SpatiaLite SRID exceeds signed 32-bit range", Int.toString sridInt)
      val mbr =
        case G.envelope g of
          SOME b => b
        | NONE => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
    in
      BB.pushByte (buf, 0wx00);
      BB.pushByte (buf, case ord of Binary.BigEndian => 0wx00 | Binary.LittleEndian => 0wx01);
      BB.pushU32 ord (buf, Binary.int32ToWord32 srid);
      BB.pushF64 ord (buf, #minX mbr);
      BB.pushF64 ord (buf, #minY mbr);
      BB.pushF64 ord (buf, #maxX mbr);
      BB.pushF64 ord (buf, #maxY mbr);
      BB.pushByte (buf, 0wx7C);
      writeEntity (buf, ord, #dim g, #geom g);
      BB.pushByte (buf, 0wxFE);
      BB.toVector buf
    end

  (* ---- Database Lifecycle & Metadata ---- *)

  val metadataSchemaSql : string =
    String.concatWith "\n" [
      "CREATE TABLE IF NOT EXISTS spatial_ref_sys (",
      "  srid INTEGER NOT NULL PRIMARY KEY,",
      "  auth_name TEXT NOT NULL,",
      "  auth_srid INTEGER NOT NULL,",
      "  ref_sys_name TEXT NOT NULL DEFAULT 'Unknown',",
      "  proj4text TEXT NOT NULL DEFAULT '',",
      "  srtext TEXT NOT NULL DEFAULT ''",
      ");",
      "CREATE TABLE IF NOT EXISTS geometry_columns (",
      "  f_table_name TEXT NOT NULL,",
      "  f_geometry_column TEXT NOT NULL,",
      "  geometry_type INTEGER NOT NULL,",
      "  coord_dimension INTEGER NOT NULL,",
      "  srid INTEGER NOT NULL,",
      "  spatial_index_enabled INTEGER NOT NULL DEFAULT 0,",
      "  PRIMARY KEY (f_table_name, f_geometry_column)",
      ");"
    ]

  fun seedSrs (conn : Sqlite.db) : unit =
    let
      fun addCrs (srid, crs) =
        Sqlite.execParams (conn,
          "INSERT OR IGNORE INTO spatial_ref_sys (srid, auth_name, auth_srid, ref_sys_name, proj4text, srtext) " ^
          "VALUES (?, 'EPSG', ?, ?, ?, ?)",
          [SqliteValue.Int (Int64.fromInt srid),
           SqliteValue.Int (Int64.fromInt srid),
           SqliteValue.Text (Crs.name crs),
           SqliteValue.Text (Crs.toProjString crs),
           SqliteValue.Text (Crs.toWkt1 crs)])
    in
      addCrs (4326, Crs.wgs84);
      addCrs (3857, Crs.webMercator)
    end

  fun initMetadata (sp : t) : unit =
    Sqlite.withTransaction (#conn sp) SqliteSql.TxImmediate (fn conn =>
      (Sqlite.exec (conn, metadataSchemaSql);
       seedSrs conn))

  fun openWithLimits (lim : GisLimits.limits) {path : string, readOnly : bool} : t =
    let
      val _ = L.validate lim
      val opts : Sqlite.open_options = {
        vfs = NONE,
        readOnly = readOnly,
        create = false,
        uri = false,
        cachePages = NONE,
        busyTimeoutMs = NONE
      }
      val conn = Sqlite.openWith (path, opts)
    in
      {conn = conn, lim = lim, ownsConn = true}
    end

  fun openFile path = openWithLimits L.defaults {path = path, readOnly = false}
  fun openFileReadOnly path = openWithLimits L.defaults {path = path, readOnly = true}

  fun openMemory () : t =
    let
      val conn = Sqlite.openMemory ()
      val sp = {conn = conn, lim = L.defaults, ownsConn = true}
    in
      (initMetadata sp; sp)
      handle ex => (Sqlite.close conn handle _ => (); raise ex)
    end

  fun fromDbWithLimits (lim : GisLimits.limits) (conn : Sqlite.db) : t =
    (L.validate lim;
     {conn = conn, lim = lim, ownsConn = false})

  fun fromDb conn = fromDbWithLimits L.defaults conn

  fun db (sp : t) = #conn sp
  fun limits (sp : t) = #lim sp
  fun close (sp : t) = if #ownsConn sp then Sqlite.close (#conn sp) else ()

  fun withFile path f =
    let
      val sp = openFile path
      val res = f sp handle ex => (close sp handle _ => (); raise ex)
      val () = close sp
    in
      res
    end

  fun tableExists (conn : Sqlite.db, name : string) : bool =
    let val cat = Sqlite.schema conn
    in
      Option.isSome (SqliteSchema.findTable (cat, name))
      orelse Option.isSome (SqliteSchema.findView (cat, name))
    end

  fun idxName (tbl, geomCol) = "idx_" ^ tbl ^ "_" ^ geomCol

  fun hasSpatialIndex (sp : t, tableName : string, geomColumn : string) : bool =
    tableExists (#conn sp, idxName (tableName, geomColumn))

  fun dimFromGeomTypeAndCoordDim (gtype : int, cdVal : SqliteValue.value) : G.dim =
    case cdVal of
      SqliteValue.Text s =>
        (case Ascii.toUpper (Ascii.trim s) of
           "XYZ" => G.XYZ
         | "XYM" => G.XYM
         | "XYZM" => G.XYZM
         | _ => G.XY)
    | SqliteValue.Int n =>
        let
          val d = Int64.toInt n
          val baseCode = gtype div 1000
        in
          if baseCode = 1 then G.XYZ
          else if baseCode = 2 then G.XYM
          else if baseCode = 3 orelse d >= 4 then G.XYZM
          else if d = 3 then G.XYZ
          else G.XY
        end
    | _ => G.XY

  fun parseGeomTypeVal (v : SqliteValue.value) : int =
    case v of
      SqliteValue.Int n => Int64.toInt n
    | SqliteValue.Text s =>
        (case Ascii.toUpper (Ascii.trim s) of
           "POINT" => 1
         | "LINESTRING" => 2
         | "POLYGON" => 3
         | "MULTIPOINT" => 4
         | "MULTILINESTRING" => 5
         | "MULTIPOLYGON" => 6
         | "GEOMETRYCOLLECTION" => 7
         | other => Option.getOpt (Int.fromString other, 0))
    | _ => 0

  fun listGeometryColumns (sp : t) : geometry_column list =
    if not (tableExists (#conn sp, "geometry_columns")) then []
    else
      let
        val cols = List.map (fn r => Ascii.toLower (Sqlite.colText (r, 1)))
          (Sqlite.query (#conn sp, "PRAGMA table_info(geometry_columns)", []))
        val hasGeomType = List.exists (fn c => c = "geometry_type") cols
        val hasType = List.exists (fn c => c = "type") cols
        val hasIdxCol = List.exists (fn c => c = "spatial_index_enabled") cols
        val typeExpr =
          if hasGeomType then "geometry_type"
          else if hasType then "type"
          else "0"
        val idxExpr = if hasIdxCol then "spatial_index_enabled" else "0"
        val sql =
          "SELECT f_table_name, f_geometry_column, " ^ typeExpr ^
          ", coord_dimension, srid, " ^ idxExpr ^
          " FROM geometry_columns ORDER BY f_table_name, f_geometry_column"
      in
        List.map (fn r =>
          let
            val gt = parseGeomTypeVal (Sqlite.colValue (r, 2))
            val cd = dimFromGeomTypeAndCoordDim (gt, Sqlite.colValue (r, 3))
          in
            {tableName = Sqlite.colText (r, 0),
             columnName = Sqlite.colText (r, 1),
             geometryType = gt,
             coordDim = cd,
             srid = Sqlite.colInt (r, 4),
             spatialIndexEnabled = Sqlite.colInt (r, 5)}
          end) (Sqlite.query (#conn sp, sql, []))
      end

  fun registerGeometryColumn (sp : t, {tableName, columnName, geometryType, coordDim, srid, createRtree}) : unit =
    let
      val tbl = checkIdent ("tableName", tableName)
      val col = checkIdent ("columnName", columnName)
      val cdInt = G.dimComponents coordDim
      val dimOff =
        case coordDim of
          G.XY => 0
        | G.XYZ => 1000
        | G.XYM => 2000
        | G.XYZM => 3000
      val storedGeomType =
        if geometryType >= 0 andalso geometryType < 1000 then geometryType + dimOff
        else geometryType
      val rName = idxName (tbl, col)
    in
      Sqlite.withTransaction (#conn sp) SqliteSql.TxImmediate (fn conn =>
        (if not (tableExists (conn, "geometry_columns")) then
           (Sqlite.exec (conn, metadataSchemaSql); seedSrs conn)
         else ();
         Sqlite.execParams (conn,
           "INSERT OR REPLACE INTO geometry_columns " ^
           "(f_table_name, f_geometry_column, geometry_type, coord_dimension, srid, spatial_index_enabled) " ^
           "VALUES (?, ?, ?, ?, ?, ?)",
           [SqliteValue.Text tbl, SqliteValue.Text col,
            SqliteValue.Int (Int64.fromInt storedGeomType),
            SqliteValue.Int (Int64.fromInt cdInt),
            SqliteValue.Int (Int64.fromInt srid),
            SqliteValue.Int (if createRtree then 1 else 0)]);
         if createRtree then
           Sqlite.exec (conn,
             "CREATE VIRTUAL TABLE IF NOT EXISTS " ^ quoteIdent rName ^
             " USING rtree(pkid, xmin, xmax, ymin, ymax);")
         else ()))
    end

  fun rebuildSpatialIndex (sp : t, {tableName, pkColumn, geomColumn}) : unit =
    let
      val tbl = checkIdent ("tableName", tableName)
      val pk = checkIdent ("pkColumn", pkColumn)
      val gc = checkIdent ("geomColumn", geomColumn)
      val rName = idxName (tbl, gc)
      val qr = quoteIdent rName
      val qt = quoteIdent tbl
      val qpk = quoteIdent pk
      val qg = quoteIdent gc
    in
      Sqlite.withTransaction (#conn sp) SqliteSql.TxImmediate (fn conn =>
        (Sqlite.exec (conn,
           "CREATE VIRTUAL TABLE IF NOT EXISTS " ^ qr ^
           " USING rtree(pkid, xmin, xmax, ymin, ymax);");
         Sqlite.exec (conn, "DELETE FROM " ^ qr ^ ";");
         let
           val (entriesRev, _) =
             Sqlite.withStmt (conn,
               "SELECT " ^ qpk ^ ", " ^ qg ^ " FROM " ^ qt ^ " WHERE " ^ qg ^ " NOTNULL")
               (fn st =>
                 Sqlite.fold (fn (r, (acc, cnt)) =>
                   let
                     val next = cnt + 1
                     val _ = L.checkParts (#lim sp, next)
                     val pkid = Sqlite.colInt64 (r, 0)
                     val blob =
                       case Sqlite.colValue (r, 1) of
                         SqliteValue.Blob b => b
                       | _ => failWkb "non-BLOB value in SpatiaLite geometry column"
                     val dec = decodeBlobWith (#lim sp) blob
                   in
                     case G.envelope (#geom dec) of
                       NONE => (acc, next)
                     | SOME {minX, minY, maxX, maxY} =>
                         if Real.isFinite minX andalso Real.isFinite minY
                            andalso Real.isFinite maxX andalso Real.isFinite maxY
                            andalso minX <= maxX andalso minY <= maxY then
                           ((pkid, minX, maxX, minY, maxY) :: acc, next)
                         else (acc, next)
                   end) ([], 0) st)
         in
           List.app (fn (pkid, minX, maxX, minY, maxY) =>
             Sqlite.execParams (conn,
               "INSERT INTO " ^ qr ^ " VALUES (?, ?, ?, ?, ?)",
               [SqliteValue.Int pkid,
                SqliteValue.Real minX, SqliteValue.Real maxX,
                SqliteValue.Real minY, SqliteValue.Real maxY])) (List.rev entriesRev)
         end;
         if tableExists (conn, "geometry_columns") then
           Sqlite.execParams (conn,
             "UPDATE geometry_columns SET spatial_index_enabled = 1 " ^
             "WHERE lower(f_table_name) = lower(?) AND lower(f_geometry_column) = lower(?)",
             [SqliteValue.Text tbl, SqliteValue.Text gc])
         else ()))
    end

  fun tableNonSpatialCols (conn : Sqlite.db, tbl : string, pkCol : string, geomCol : string) : string list =
    let
      val rows = Sqlite.query (conn, "PRAGMA table_info(" ^ quoteIdent tbl ^ ")", [])
    in
      List.mapPartial (fn r =>
        let val c = Sqlite.colText (r, 1)
        in
          if Ascii.eqIgnoreCase (c, pkCol) orelse Ascii.eqIgnoreCase (c, geomCol) then NONE
          else SOME c
        end) rows
    end

  fun rtreeIdColName (conn : Sqlite.db, rName : string) : string =
    case Sqlite.query (conn, "PRAGMA table_info(" ^ quoteIdent rName ^ ")", []) of
      r :: _ => Sqlite.colText (r, 1)
    | [] => "pkid"

  fun decodeTableRow (lim : GisLimits.limits, propCols : string list, r : Sqlite.row) : row =
    let
      val pkid = Sqlite.colInt64 (r, 0)
      val geomOpt =
        case Sqlite.colValue (r, 1) of
          SqliteValue.Null => NONE
        | SqliteValue.Blob b => SOME (#geom (decodeBlobWith lim b))
        | _ => failWkb "non-BLOB value in SpatiaLite geometry column"
      fun readProps (_, [], acc) = List.rev acc
        | readProps (i, c :: rest, acc) =
            let
              val v = Sqlite.colValue (r, i)
              val _ =
                case v of
                  SqliteValue.Blob b => L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length b))
                | _ => ()
            in
              readProps (i + 1, rest, (c, v) :: acc)
            end
    in
      {pkid = pkid, geometry = geomOpt, properties = readProps (2, propCols, [])}
    end

  fun queryAll (sp : t, {tableName, pkColumn, geomColumn}) : row list =
    let
      val tbl = checkIdent ("tableName", tableName)
      val pk = checkIdent ("pkColumn", pkColumn)
      val gc = checkIdent ("geomColumn", geomColumn)
      val propCols = tableNonSpatialCols (#conn sp, tbl, pk, gc)
      val selCols =
        String.concatWith ", " (List.map quoteIdent (pk :: gc :: propCols))
      val sql = "SELECT " ^ selCols ^ " FROM " ^ quoteIdent tbl ^ " ORDER BY " ^ quoteIdent pk
      val (rowsRev, _) =
        Sqlite.withStmt (#conn sp, sql) (fn st =>
          Sqlite.fold (fn (r, (acc, cnt)) =>
            let
              val next = cnt + 1
              val _ = L.checkParts (#lim sp, next)
            in
              (decodeTableRow (#lim sp, propCols, r) :: acc, next)
            end) ([], 0) st)
    in
      List.rev rowsRev
    end

  fun queryBbox (sp : t, {tableName, pkColumn, geomColumn, bbox}) : row list =
    let
      val _ =
        if not (Real.isFinite (#minX bbox) andalso Real.isFinite (#minY bbox)
                andalso Real.isFinite (#maxX bbox) andalso Real.isFinite (#maxY bbox))
        then E.fail (E.InvalidGeometry, "non-finite query bounding box")
        else if #minX bbox > #maxX bbox orelse #minY bbox > #maxY bbox then
          E.fail (E.InvalidGeometry, "inverted query bounding box")
        else ()
      val tbl = checkIdent ("tableName", tableName)
      val pk = checkIdent ("pkColumn", pkColumn)
      val gc = checkIdent ("geomColumn", geomColumn)
      val propCols = tableNonSpatialCols (#conn sp, tbl, pk, gc)
      val rName = idxName (tbl, gc)
      val useRtree = tableExists (#conn sp, rName)
      val (sql, params) =
        if useRtree then
          let
            val rIdCol = rtreeIdColName (#conn sp, rName)
            val selCols =
              String.concatWith ", " (List.map (fn c => "t." ^ quoteIdent c) (pk :: gc :: propCols))
          in
            ("SELECT " ^ selCols ^
             " FROM " ^ quoteIdent tbl ^ " AS t" ^
             " INNER JOIN " ^ quoteIdent rName ^ " AS r ON t." ^ quoteIdent pk ^ " = r." ^ quoteIdent rIdCol ^
             " WHERE r.xmax >= ? AND r.xmin <= ? AND r.ymax >= ? AND r.ymin <= ?" ^
             " ORDER BY t." ^ quoteIdent pk,
             [SqliteValue.Real (#minX bbox),
              SqliteValue.Real (#maxX bbox),
              SqliteValue.Real (#minY bbox),
              SqliteValue.Real (#maxY bbox)])
          end
        else
          let
            val selCols = String.concatWith ", " (List.map quoteIdent (pk :: gc :: propCols))
          in
            ("SELECT " ^ selCols ^ " FROM " ^ quoteIdent tbl ^ " ORDER BY " ^ quoteIdent pk, [])
          end
      val st = Sqlite.prepare (#conn sp, sql)
      val () = Sqlite.bindAll (st, params)
      val (rowsRev, _) =
        Sqlite.fold (fn (r, (acc, cnt)) =>
          let val rowVal = decodeTableRow (#lim sp, propCols, r)
          in
            case #geometry rowVal of
              NONE => (acc, cnt)
            | SOME g =>
                case G.envelope g of
                  NONE => (acc, cnt)
                | SOME env =>
                    if G.bboxIntersects (env, bbox) then
                      let val next = cnt + 1
                      in
                        L.checkParts (#lim sp, next);
                        (rowVal :: acc, next)
                      end
                    else (acc, cnt)
          end) ([], 0) st
        handle ex => (Sqlite.finalize st handle _ => (); raise ex)
      val () = Sqlite.finalize st
    in
      List.rev rowsRev
    end
end
