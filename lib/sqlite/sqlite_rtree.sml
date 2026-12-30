(* file: lib/sqlite/sqlite_rtree.sml *)
(* SQLite R*Tree spatial index virtual table modules (`rtree` float32 and
   `rtree_i32` int32) with binary-compatible shadow tables (`%_node`,
   `%_rowid`, `%_parent`), 1D to 5D bounding boxes, Beckman-Kriegel-Schneider-
   Seeger (1990) R*-tree split/reinsert, and custom `MATCH` geometry queries.

   Implements: SQLITE_RTREE *)
structure SqliteRtree :> SQLITE_RTREE =
struct
  type bbox = (real * real) list

  datatype geom_test =
      FullyWithin
    | PartlyWithin
    | NotWithin

  type geom_callback = SqliteValue.value list * bbox -> geom_test

  (* ---- Identifier & arg parsing helpers ---- *)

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

  fun trimQuotes (s : string) : string =
    let
      val t = Ascii.trim s
      val n = String.size t
    in
      if n >= 2 then
        let
          val c0 = String.sub (t, 0)
          val c1 = String.sub (t, n - 1)
        in
          if (c0 = #"'" andalso c1 = #"'")
             orelse (c0 = #"\"" andalso c1 = #"\"")
             orelse (c0 = #"`" andalso c1 = #"`")
             orelse (c0 = #"[" andalso c1 = #"]") then
            String.substring (t, 1, n - 2)
          else t
        end
      else t
    end

  fun firstWord (s : string) : string =
    let
      val t = Ascii.trim s
      val n = String.size t
      fun scan i =
        if i >= n then i
        else if Ascii.isSpace (String.sub (t, i)) then i
        else scan (i + 1)
    in
      if n = 0 then ""
      else
        let val c = String.sub (t, 0)
        in
          if c = #"\"" orelse c = #"'" orelse c = #"`" orelse c = #"[" then
            let
              val endC = if c = #"[" then #"]" else c
              fun scanQ i =
                if i >= n then n
                else if String.sub (t, i) = endC then i + 1
                else scanQ (i + 1)
            in
              trimQuotes (String.substring (t, 0, scanQ 1))
            end
          else String.substring (t, 0, scan 0)
        end
    end

  type rtree_schema =
    {idCol : string,
     coordCols : string list,
     auxCols : string list,
     dims : int}

  fun parseRtreeArgs (args : string list) : rtree_schema =
    case args of
      [] => raise Fail "rtree: missing id and coordinate columns"
    | idRaw :: rest =>
        let
          val idCol = firstWord idRaw
          fun splitCoords ([], coordsRev, auxRev) =
                (List.rev coordsRev, List.rev auxRev)
            | splitCoords (a :: xs, coordsRev, auxRev) =
                let val t = Ascii.trim a
                in
                  if String.size t > 0 andalso String.sub (t, 0) = #"+" then
                    let val colName = firstWord (String.extract (t, 1, NONE))
                    in splitCoords (xs, coordsRev, colName :: auxRev)
                    end
                  else if null auxRev then
                    splitCoords (xs, firstWord t :: coordsRev, auxRev)
                  else
                    splitCoords (xs, coordsRev, firstWord t :: auxRev)
                end
          val (coords, auxs) = splitCoords (rest, [], [])
          val nCoords = List.length coords
          val dims = nCoords div 2
        in
          if nCoords = 0 orelse nCoords mod 2 <> 0 orelse dims < 1 orelse dims > 5 then
            raise Fail "rtree: requires 1 to 5 coordinate pairs (2 to 10 coordinate columns)"
          else
            {idCol = idCol, coordCols = coords, auxCols = auxs, dims = dims}
        end

  (* ---- Float32 Outward Rounding & Int32 Coordinate Codecs ---- *)

  fun encodeCoordF32 (isMax : bool, x : real) : Word8Vector.vector =
    let
      val v = BinaryFloat.encodeF32 (Binary.BigEndian, x)
      val f = BinaryFloat.getF32BE (v, 0)
    in
      if not (Real.isFinite x) then v
      else if (not isMax andalso Real.> (f, x)) orelse (isMax andalso Real.< (f, x)) then
        let
          val w = Binary.getU32BE (v, 0)
          val isNeg = Word32.andb (w, 0wx80000000) <> 0w0
          val isZero = w = 0w0 orelse w = 0wx80000000
          val w' =
            if not isMax then
              (* round down toward -inf *)
              if isZero then 0wx80000001
              else if isNeg then Word32.+ (w, 0w1)
              else Word32.- (w, 0w1)
            else
              (* round up toward +inf *)
              if isZero then 0wx00000001
              else if isNeg then Word32.- (w, 0w1)
              else Word32.+ (w, 0w1)
          val arr = Word8Array.array (4, 0w0)
          val () = Binary.setU32BE (arr, 0, w')
        in
          Word8Array.vector arr
        end
      else v
    end

  val minI32Inf : IntInf.int = ~2147483648
  val maxI32Inf : IntInf.int = 2147483647

  fun valueToI32 (v : SqliteValue.value) : Int32.int =
    let
      val big : IntInf.int =
        case v of
          SqliteValue.Int i => Int64.toLarge i
        | SqliteValue.Real r =>
            if not (Real.isFinite r) then 0
            else if r >= 2147483647.0 then maxI32Inf
            else if r <= ~2147483648.0 then minI32Inf
            else Real.toLargeInt IEEEReal.TO_ZERO r
        | _ => Int64.toLarge (SqliteValue.toInt64 v)
      val clamped =
        if big < minI32Inf then minI32Inf
        else if big > maxI32Inf then maxI32Inf
        else big
    in
      Int32.fromLarge clamped
    end

  fun realToI32 (x : real) : Int32.int =
    if not (Real.isFinite x) then Int32.fromInt 0
    else if x >= 2147483647.0 then Int32.fromLarge maxI32Inf
    else if x <= ~2147483648.0 then Int32.fromLarge minI32Inf
    else Int32.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO x)

  fun decodeCoord (isI32 : bool, blk : Word8Vector.vector, off : int) : real =
    if isI32 then
      Real.fromLargeInt (Int32.toLarge (Binary.getI32BE (blk, off)))
    else
      BinaryFloat.getF32BE (blk, off)

  fun writeCoord (isI32 : bool, isMax : bool, arr : Word8Array.array, off : int, x : real) : unit =
    if isI32 then
      Binary.setU32BE (arr, off, Binary.int32ToWord32 (realToI32 x))
    else
      let val v = encodeCoordF32 (isMax, x)
      in
        Word8Array.update (arr, off, Word8Vector.sub (v, 0));
        Word8Array.update (arr, off + 1, Word8Vector.sub (v, 1));
        Word8Array.update (arr, off + 2, Word8Vector.sub (v, 2));
        Word8Array.update (arr, off + 3, Word8Vector.sub (v, 3))
      end

  fun quantizeCoord (isI32 : bool, isMax : bool, v : SqliteValue.value) : real =
    if isI32 then
      Real.fromLargeInt (Int32.toLarge (valueToI32 v))
    else
      let
        val r0 = SqliteValue.toReal v
        val r = if Real.isNan r0 then 0.0 else r0
        val enc = encodeCoordF32 (isMax, r)
      in
        BinaryFloat.getF32BE (enc, 0)
      end

  (* ---- BBox Geometry Operations (NaN/Inf safe) ---- *)

  fun safeRealCmp (a : real, b : real) : order =
    if Real.isNan a then
      if Real.isNan b then EQUAL else GREATER
    else if Real.isNan b then LESS
    else Real.compare (a, b)

  fun safeSub (a : real, b : real) : real =
    if Real.isNan a orelse Real.isNan b then 0.0
    else if Real.== (a, b) then 0.0
    else a - b

  fun safeMul (a : real, b : real) : real =
    if Real.isNan a orelse Real.isNan b then 0.0
    else if Real.== (a, 0.0) orelse Real.== (b, 0.0) then 0.0
    else a * b

  fun clampFinite (x : real) : real =
    if Real.isNan x then 0.0
    else if x > 1e38 then 1e38
    else if x < ~1e38 then ~1e38
    else x

  fun bboxSpan (lo : real, hi : real) : real =
    if Real.isNan lo orelse Real.isNan hi orelse Real.<= (hi, lo) then 0.0
    else safeSub (hi, lo)

  fun bboxUnion (a : bbox, b : bbox) : bbox =
    ListPair.map (fn ((l1, h1), (l2, h2)) => (Real.min (l1, l2), Real.max (h1, h2))) (a, b)

  fun bboxUnionAll (cells : {id : Int64.int, box : bbox} list) : bbox =
    case cells of
      [] => []
    | c :: rest => List.foldl (fn (x, acc) => bboxUnion (acc, #box x)) (#box c) rest

  fun bboxArea (b : bbox) : real =
    List.foldl (fn ((lo, hi), a) => safeMul (a, bboxSpan (lo, hi))) 1.0 b

  fun bboxMargin (b : bbox) : real =
    List.foldl (fn ((lo, hi), m) => m + bboxSpan (lo, hi)) 0.0 b

  fun bboxOverlap (a : bbox, b : bbox) : real =
    ListPair.foldl (fn ((l1, h1), (l2, h2), prod) =>
      let val ov = bboxSpan (Real.max (l1, l2), Real.min (h1, h2))
      in if ov <= 0.0 then 0.0 else safeMul (prod, ov)
      end) 1.0 (a, b)

  fun bboxCenterDistSq (a : bbox, b : bbox) : real =
    ListPair.foldl (fn ((l1, h1), (l2, h2), acc) =>
      let
        val c1 = 0.5 * (clampFinite l1 + clampFinite h1)
        val c2 = 0.5 * (clampFinite l2 + clampFinite h2)
        val d = c1 - c2
      in
        acc + d * d
      end) 0.0 (a, b)

  (* ---- Node Serialization ---- *)

  type cell =
    {id : Int64.int,
     box : bbox}

  type node =
    {nodeno : Int64.int,
     depth : int,
     cells : cell list}

  fun decodeNode (isI32 : bool, dims : int, nodeno : Int64.int, blk : Word8Vector.vector) : node =
    if Word8Vector.length blk < 4 then
      {nodeno = nodeno, depth = 0, cells = []}
    else
      let
        val depth = Binary.getU16BE (blk, 0)
        val ncell = Binary.getU16BE (blk, 2)
        val cellSz = 8 + 8 * dims
        val maxFit = (Word8Vector.length blk - 4) div cellSz
        val count = Int.min (ncell, maxFit)
        fun readBox (baseOff, d, acc) =
          if d >= dims then List.rev acc
          else
            let
              val lo = decodeCoord (isI32, blk, baseOff + 8 + 8 * d)
              val hi = decodeCoord (isI32, blk, baseOff + 8 + 8 * d + 4)
            in
              readBox (baseOff, d + 1, (lo, hi) :: acc)
            end
        fun readCells (i, acc) =
          if i >= count then List.rev acc
          else
            let
              val off = 4 + i * cellSz
              val rid = Int64.fromLarge (Binary.getI64BE (blk, off))
              val box = readBox (off, 0, [])
            in
              readCells (i + 1, {id = rid, box = box} :: acc)
            end
      in
        {nodeno = nodeno, depth = depth, cells = readCells (0, [])}
      end

  fun encodeNode (isI32 : bool, dims : int, nodeBytes : int, n : node) : Word8Vector.vector =
    let
      val arr = Word8Array.array (nodeBytes, 0w0)
      val cellSz = 8 + 8 * dims
      val () = Binary.setU16BE (arr, 0, if #nodeno n = (1 : Int64.int) then #depth n else 0)
      val () = Binary.setU16BE (arr, 2, List.length (#cells n))
      fun writeBox (_, _, []) = ()
        | writeBox (baseOff, d, (lo, hi) :: rest) =
            (writeCoord (isI32, false, arr, baseOff + 8 + 8 * d, lo);
             writeCoord (isI32, true, arr, baseOff + 8 + 8 * d + 4, hi);
             writeBox (baseOff, d + 1, rest))
      fun writeCells (_, []) = ()
        | writeCells (i, c :: rest) =
            let val off = 4 + i * cellSz
            in
              Binary.setU64BE (arr, off, Int64.toLarge (#id c));
              writeBox (off, 0, #box c);
              writeCells (i + 1, rest)
            end
    in
      writeCells (0, #cells n);
      Word8Array.vector arr
    end

  (* ---- R*-Tree Beckman-Kriegel-Schneider-Seeger (1990) Algorithms ---- *)

  fun chooseLeafOrLevel (readNode : Int64.int -> node, rootDepth : int, targetLevel : int, box : bbox)
      : (Int64.int * int) list =
    (* Returns path from chosen node up to root: [(chosenNodeno, targetLevel), ..., (1, rootDepth)] *)
    let
      fun pickChild (curLevel : int, cells : cell list) : cell =
        if curLevel = 1 andalso targetLevel = 0 then
          (* Minimum overlap enlargement on leaf-parents (top-32 by area enlargement) *)
          let
            val withAreaEnl = List.map (fn c =>
              let
                val a0 = bboxArea (#box c)
                val a1 = bboxArea (bboxUnion (#box c, box))
              in
                (c, safeSub (a1, a0), a0)
              end) cells
            val sortedArea = ListSort.sort (fn ((_, e1, a1), (_, e2, a2)) =>
              case safeRealCmp (e1, e2) of
                EQUAL => safeRealCmp (a1, a2)
              | ord => ord) withAreaEnl
            val cands =
              if List.length sortedArea > 32 then List.take (sortedArea, 32)
              else sortedArea
            fun overlapEnl (c : cell, e : real, a : real) =
              let
                val enlarged = bboxUnion (#box c, box)
                val deltaOv = List.foldl (fn (sib, acc) =>
                  if #id sib = #id c then acc
                  else
                    acc + safeSub (bboxOverlap (enlarged, #box sib), bboxOverlap (#box c, #box sib))) 0.0 cells
              in
                (c, deltaOv, e, a)
              end
            val scored = List.map overlapEnl cands
            val best = List.foldl (fn (cur as (_, ov1, e1, a1), bestSoFar as (_, ov2, e2, a2)) =>
              case safeRealCmp (ov1, ov2) of
                LESS => cur
              | GREATER => bestSoFar
              | EQUAL =>
                  case safeRealCmp (e1, e2) of
                    LESS => cur
                  | GREATER => bestSoFar
                  | EQUAL => if safeRealCmp (a1, a2) = LESS then cur else bestSoFar) (hd scored) (tl scored)
          in
            #1 best
          end
        else
          (* Minimum area enlargement, tie-break by minimum area *)
          let
            fun score (c : cell) =
              let
                val a0 = bboxArea (#box c)
                val a1 = bboxArea (bboxUnion (#box c, box))
              in
                (c, safeSub (a1, a0), a0)
              end
            val scored = List.map score cells
            val best = List.foldl (fn (cur as (_, e1, a1), bestSoFar as (_, e2, a2)) =>
              case safeRealCmp (e1, e2) of
                LESS => cur
              | GREATER => bestSoFar
              | EQUAL => if safeRealCmp (a1, a2) = LESS then cur else bestSoFar) (hd scored) (tl scored)
          in
            #1 best
          end

      fun descend (nid : Int64.int, lvl : int, path : (Int64.int * int) list) =
        let val path' = (nid, lvl) :: path
        in
          if lvl <= targetLevel then path'
          else
            let
              val nd = readNode nid
            in
              if null (#cells nd) then path'
              else
                let val chosen = pickChild (lvl, #cells nd)
                in descend (#id chosen, lvl - 1, path')
                end
            end
        end
    in
      descend (1 : Int64.int, rootDepth, [])
    end

  fun rstarSplit (dims : int, minFill : int, cells : cell list) : cell list * cell list =
    let
      val n = List.length cells
      val maxK = n - minFill
      fun coordAt (isMax : bool, d : int, b : bbox) : real =
        let val (lo, hi) = Option.valOf (SqliteUtil.listNthOpt (b, d))
        in if isMax then hi else lo
        end
      fun sortByAxis (isMax : bool, d : int) : cell list =
        ListSort.sort (fn (a, b) =>
          case safeRealCmp (coordAt (isMax, d, #box a), coordAt (isMax, d, #box b)) of
            EQUAL => safeRealCmp (coordAt (not isMax, d, #box a), coordAt (not isMax, d, #box b))
          | ord => ord) cells

      fun evalSplits (sorted : cell list) : (real * real * real * cell list * cell list) list =
        let
          val vec = Vector.fromList sorted
          val prefixBoxes =
            let
              fun loop (i, curBox, acc) =
                if i >= n then Vector.fromList (List.rev acc)
                else
                  let
                    val b = #box (Vector.sub (vec, i))
                    val nb = if i = 0 then b else bboxUnion (curBox, b)
                  in
                    loop (i + 1, nb, nb :: acc)
                  end
            in
              loop (0, [], [])
            end
          val suffixBoxes =
            let
              fun loop (i, curBox, acc) =
                if i < 0 then Vector.fromList acc
                else
                  let
                    val b = #box (Vector.sub (vec, i))
                    val nb = if i = n - 1 then b else bboxUnion (curBox, b)
                  in
                    loop (i - 1, nb, nb :: acc)
                  end
            in
              loop (n - 1, [], [])
            end
          fun collect (k, acc) =
            if k > maxK then List.rev acc
            else
              let
                val bA = Vector.sub (prefixBoxes, k - 1)
                val bB = Vector.sub (suffixBoxes, k)
                val margin = bboxMargin bA + bboxMargin bB
                val ov = bboxOverlap (bA, bB)
                val area = bboxArea bA + bboxArea bB
                val left = List.tabulate (k, fn i => Vector.sub (vec, i))
                val right = List.tabulate (n - k, fn i => Vector.sub (vec, k + i))
              in
                collect (k + 1, (margin, ov, area, left, right) :: acc)
              end
        in
          collect (minFill, [])
        end

      fun bestAxis (d : int, bestMargin : real, bestPair : (real * real * cell list * cell list) option) =
        if d >= dims then
          case bestPair of
            SOME (_, _, l, r) => (l, r)
          | NONE => (List.take (cells, minFill), List.drop (cells, minFill))
        else
          let
            val spMin = evalSplits (sortByAxis (false, d))
            val spMax = evalSplits (sortByAxis (true, d))
            val allSp = spMin @ spMax
            val axisMargin = List.foldl (fn ((m, _, _, _, _), s) => s + m) 0.0 allSp
            val axisBest = List.foldl (fn ((_, ov1, a1, l1, r1), acc) =>
              case acc of
                NONE => SOME (ov1, a1, l1, r1)
              | SOME (ov2, a2, _, _) =>
                  case safeRealCmp (ov1, ov2) of
                    LESS => SOME (ov1, a1, l1, r1)
                  | GREATER => acc
                  | EQUAL => if safeRealCmp (a1, a2) = LESS then SOME (ov1, a1, l1, r1) else acc) NONE allSp
          in
            if safeRealCmp (axisMargin, bestMargin) = LESS orelse not (Option.isSome bestPair) then
              bestAxis (d + 1, axisMargin, axisBest)
            else
              bestAxis (d + 1, bestMargin, bestPair)
          end
    in
      bestAxis (0, Real.posInf, NONE)
    end

  (* ---- MATCH Geometry String Parser ---- *)

  fun parseMatchSpec (v : SqliteValue.value) : string * SqliteValue.value list =
    let
      val s = Ascii.trim (SqliteValue.toText v)
      val n = String.size s
      fun findChar (ch, i) =
        if i >= n then NONE
        else if String.sub (s, i) = ch then SOME i
        else findChar (ch, i + 1)

      fun parseVal (tok : string) : SqliteValue.value =
        let
          val t = Ascii.trim tok
          val m = String.size t
        in
          if m = 0 then SqliteValue.Null
          else if Ascii.eqIgnoreCase (t, "null") then SqliteValue.Null
          else if m >= 2 andalso String.sub (t, 0) = #"'" andalso String.sub (t, m - 1) = #"'" then
            SqliteValue.Text (String.substring (t, 1, m - 2))
          else
            let
              val smlNum = String.map (fn c => if c = #"-" then #"~" else c) t
            in
              if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") t then
                (case Real.fromString smlNum of
                   SOME r => SqliteValue.Real r
                 | NONE => SqliteValue.Text t)
              else
                (case Int64.fromString smlNum of
                   SOME i => SqliteValue.Int i
                 | NONE =>
                     case Real.fromString smlNum of
                       SOME r => SqliteValue.Real r
                     | NONE => SqliteValue.Text t)
            end
        end

      fun splitArgs (inner : string) : SqliteValue.value list =
        let
          val m = String.size inner
          fun loop (i, start, inQ, acc) =
            if i >= m then
              let val part = Ascii.trim (String.substring (inner, start, m - start))
              in List.rev (if part = "" andalso null acc then acc else parseVal part :: acc)
              end
            else
              let val c = String.sub (inner, i)
              in
                if c = #"'" then loop (i + 1, start, not inQ, acc)
                else if not inQ andalso c = #"," then
                  let val part = String.substring (inner, start, i - start)
                  in loop (i + 1, i + 1, false, parseVal part :: acc)
                  end
                else loop (i + 1, start, inQ, acc)
              end
        in
          if Ascii.trim inner = "" then [] else loop (0, 0, false, [])
        end
    in
      case findChar (#"(", 0) of
        NONE => (s, [])
      | SOME lp =>
          let
            val name = Ascii.trim (String.substring (s, 0, lp))
            val rp = case findChar (#")", lp + 1) of SOME idx => idx | NONE => n
            val inner = String.substring (s, lp + 1, rp - lp - 1)
          in
            (name, splitArgs inner)
          end
    end

  (* ---- R*Tree Virtual Table Instance Builder ---- *)

  fun makeRtreeVtab (isI32 : bool,
                     callbacks : (string * geom_callback) list,
                     execSql : SqliteVtab.exec_sql,
                     dbName : string,
                     tblName : string,
                     args : string list,
                     isCreate : bool) : SqliteVtab.vtab =
    let
      val _ = dbName
      val schema = parseRtreeArgs args
      val dims = #dims schema
      val nAux = List.length (#auxCols schema)
      val qNode = quoteIdent (tblName ^ "_node")
      val qRowid = quoteIdent (tblName ^ "_rowid")
      val qParent = quoteIdent (tblName ^ "_parent")
      val cellSz = 8 + 8 * dims

      val coordTypeSql = if isI32 then "INT" else "REAL"
      val schemaSql =
        let
          val idDecl = quoteIdent (#idCol schema) ^ " INT"
          val cDecls = List.map (fn c => quoteIdent c ^ " " ^ coordTypeSql) (#coordCols schema)
          val aDecls = List.map quoteIdent (#auxCols schema)
        in
          "CREATE TABLE x(" ^ String.concatWith ", " (idDecl :: cDecls @ aDecls) ^ ")"
        end

      fun queryPageSize () : int =
        case execSql ("PRAGMA page_size", []) of
          [[v]] =>
            let val p = Int64.toInt (SqliteValue.toInt64 v)
            in if p >= 512 then p else 4096
            end
        | _ => 4096

      fun computeLayout () : int * int =
        let
          val pgsz = queryPageSize ()
          val usable = pgsz - 64
          val maxFit = (usable - 4) div cellSz
          val maxCells = Int.min (51, Int.max (4, maxFit))
          val nodeBytes = 4 + maxCells * cellSz
        in
          (maxCells, nodeBytes)
        end

      val (defaultMaxCells, defaultNodeBytes) = computeLayout ()

      fun getNodeLayout () : int * int =
        case execSql ("SELECT data FROM " ^ qNode ^ " WHERE nodeno = 1", []) of
          [[SqliteValue.Blob blk]] =>
            let
              val len = Word8Vector.length blk
              val maxCells = Int.max (4, (len - 4) div cellSz)
            in
              (maxCells, if len >= 4 + maxCells * cellSz then len else defaultNodeBytes)
            end
        | _ => (defaultMaxCells, defaultNodeBytes)

      fun readNode (nodeno : Int64.int) : node =
        case execSql ("SELECT data FROM " ^ qNode ^ " WHERE nodeno = ?", [SqliteValue.Int nodeno]) of
          [[SqliteValue.Blob blk]] => decodeNode (isI32, dims, nodeno, blk)
        | _ => {nodeno = nodeno, depth = 0, cells = []}

      fun writeNode (nodeBytes : int, n : node) : unit =
        let val blob = encodeNode (isI32, dims, nodeBytes, n)
        in
          ignore (execSql ("INSERT OR REPLACE INTO " ^ qNode ^ "(nodeno, data) VALUES (?, ?)",
                           [SqliteValue.Int (#nodeno n), SqliteValue.Blob blob]))
        end

      fun setParent (nodeno : Int64.int, parentno : Int64.int) : unit =
        if nodeno = (1 : Int64.int) then ()
        else
          ignore (execSql ("INSERT OR REPLACE INTO " ^ qParent ^ "(nodeno, parentnode) VALUES (?, ?)",
                           [SqliteValue.Int nodeno, SqliteValue.Int parentno]))

      fun getParent (nodeno : Int64.int) : Int64.int option =
        if nodeno = (1 : Int64.int) then NONE
        else
          case execSql ("SELECT parentnode FROM " ^ qParent ^ " WHERE nodeno = ?", [SqliteValue.Int nodeno]) of
            [[SqliteValue.Int p]] => SOME p
          | _ => NONE

      fun deleteNodeFromTables (nodeno : Int64.int) : unit =
        (ignore (execSql ("DELETE FROM " ^ qNode ^ " WHERE nodeno = ?", [SqliteValue.Int nodeno]));
         ignore (execSql ("DELETE FROM " ^ qParent ^ " WHERE nodeno = ?", [SqliteValue.Int nodeno])))

      fun updateRowidNode (rowid : Int64.int, nodeno : Int64.int) : unit =
        ignore (execSql ("UPDATE " ^ qRowid ^ " SET nodeno = ? WHERE rowid = ?",
                         [SqliteValue.Int nodeno, SqliteValue.Int rowid]))

      fun nextNodeno () : Int64.int =
        case execSql ("SELECT COALESCE(MAX(nodeno), 1) + 1 FROM " ^ qNode, []) of
          [[SqliteValue.Int r]] => r
        | _ => 2 : Int64.int

      fun nextRowid () : Int64.int =
        case execSql ("SELECT COALESCE(MAX(rowid), 0) + 1 FROM " ^ qRowid, []) of
          [[SqliteValue.Int r]] => r
        | _ => 1 : Int64.int

      fun createShadowTables () : unit =
        let
          val () = ignore (execSql ("CREATE TABLE " ^ qNode ^ "(nodeno INTEGER PRIMARY KEY, data)", []))
          val auxDecls =
            if nAux = 0 then ""
            else ", " ^ String.concatWith ", " (List.tabulate (nAux, fn i => "a" ^ Int.toString i))
          val () = ignore (execSql ("CREATE TABLE " ^ qRowid ^ "(rowid INTEGER PRIMARY KEY, nodeno" ^ auxDecls ^ ")", []))
          val () = ignore (execSql ("CREATE TABLE " ^ qParent ^ "(nodeno INTEGER PRIMARY KEY, parentnode)", []))
          val () = writeNode (defaultNodeBytes, {nodeno = 1 : Int64.int, depth = 0, cells = []})
        in
          ()
        end

      val () = if isCreate then createShadowTables () else ()

      (* Update a single cell's bounding box in parent node and propagate upward *)
      fun propagateBoxUp (nodeBytes : int, childId : Int64.int, childBox : bbox) : unit =
        case getParent childId of
          NONE => ()
        | SOME parentId =>
            let
              val pNode = readNode parentId
              val newCells = List.map (fn c =>
                if #id c = childId then {id = childId, box = childBox} else c) (#cells pNode)
              val () = writeNode (nodeBytes, {nodeno = parentId, depth = #depth pNode, cells = newCells})
            in
              if null newCells then ()
              else propagateBoxUp (nodeBytes, parentId, bboxUnionAll newCells)
            end

      fun insertAtLevel (maxCells : int, nodeBytes : int, targetLevel : int,
                         cellToInsert : cell, reinsertUsed : bool Array.array) : unit =
        let
          val root = readNode (1 : Int64.int)
          val rootDepth = #depth root
          val minFill = Int.max (2, (maxCells * 40) div 100)

          fun doInsert (lvl : int, c : cell) : unit =
            let
              val curRoot = readNode (1 : Int64.int)
              val curDepth = #depth curRoot
              val path = chooseLeafOrLevel (readNode, curDepth, lvl, #box c)
              val (targetNid, _) = hd path
              val nd = readNode targetNid
              val newCells = #cells nd @ [c]

              fun reassignChildren (ownerNid : Int64.int, movedCells : cell list) : unit =
                if lvl = 0 then
                  List.app (fn mc => updateRowidNode (#id mc, ownerNid)) movedCells
                else
                  List.app (fn mc => setParent (#id mc, ownerNid)) movedCells
            in
              if List.length newCells <= maxCells then
                let
                  val () = writeNode (nodeBytes, {nodeno = targetNid, depth = #depth nd, cells = newCells})
                  val () = if lvl = 0 then updateRowidNode (#id c, targetNid) else setParent (#id c, targetNid)
                in
                  propagateBoxUp (nodeBytes, targetNid, bboxUnionAll newCells)
                end
              else if targetNid <> (1 : Int64.int) andalso not (Array.sub (reinsertUsed, lvl)) then
                let
                  (* 30% Forced Reinsert *)
                  val () = Array.update (reinsertUsed, lvl, true)
                  val pCount = Int.max (1, (maxCells * 30) div 100)
                  val nodeBox = bboxUnionAll newCells
                  val sorted = ListSort.sort (fn (a, b) =>
                    safeRealCmp (bboxCenterDistSq (#box b, nodeBox), bboxCenterDistSq (#box a, nodeBox))) newCells
                  val toReinsert = List.take (sorted, pCount)
                  val kept = List.drop (sorted, pCount)
                  val () = writeNode (nodeBytes, {nodeno = targetNid, depth = #depth nd, cells = kept})
                  val () = reassignChildren (targetNid, kept)
                  val () = propagateBoxUp (nodeBytes, targetNid, bboxUnionAll kept)
                in
                  List.app (fn rc => doInsert (lvl, rc)) (List.rev toReinsert)
                end
              else
                let
                  val (leftCells, rightCells) = rstarSplit (dims, minFill, newCells)
                in
                  if targetNid = (1 : Int64.int) then
                    let
                      val c1 = nextNodeno ()
                      val c2 = Int64.+ (c1, 1 : Int64.int)
                      val () = writeNode (nodeBytes, {nodeno = c1, depth = 0, cells = leftCells})
                      val () = writeNode (nodeBytes, {nodeno = c2, depth = 0, cells = rightCells})
                      val () = setParent (c1, 1 : Int64.int)
                      val () = setParent (c2, 1 : Int64.int)
                      val () = reassignChildren (c1, leftCells)
                      val () = reassignChildren (c2, rightCells)
                      val rootCells = [{id = c1, box = bboxUnionAll leftCells},
                                       {id = c2, box = bboxUnionAll rightCells}]
                    in
                      writeNode (nodeBytes, {nodeno = 1 : Int64.int, depth = curDepth + 1, cells = rootCells})
                    end
                  else
                    let
                      val newSibling = nextNodeno ()
                      val parentNid = Option.getOpt (getParent targetNid, 1 : Int64.int)
                      val () = writeNode (nodeBytes, {nodeno = targetNid, depth = 0, cells = leftCells})
                      val () = writeNode (nodeBytes, {nodeno = newSibling, depth = 0, cells = rightCells})
                      val () = setParent (newSibling, parentNid)
                      val () = reassignChildren (targetNid, leftCells)
                      val () = reassignChildren (newSibling, rightCells)
                      val () = propagateBoxUp (nodeBytes, targetNid, bboxUnionAll leftCells)
                    in
                      (* Insert newSibling into parent at level lvl + 1 *)
                      let
                        val pNode = readNode parentNid
                        val pCells = #cells pNode @ [{id = newSibling, box = bboxUnionAll rightCells}]
                      in
                        if List.length pCells <= maxCells then
                          (writeNode (nodeBytes, {nodeno = parentNid, depth = #depth pNode, cells = pCells});
                           propagateBoxUp (nodeBytes, parentNid, bboxUnionAll pCells))
                        else
                          (* Recursively split/handle parent overflow *)
                          let
                            (* Remove temporarily then call doInsert(lvl + 1, ...) *)
                            val () = writeNode (nodeBytes, {nodeno = parentNid, depth = #depth pNode, cells = #cells pNode})
                          in
                            doInsert (lvl + 1, {id = newSibling, box = bboxUnionAll rightCells})
                          end
                      end
                    end
                end
            end
          val _ = rootDepth
        in
          doInsert (targetLevel, cellToInsert)
        end

      fun deleteEntry (rowid : Int64.int) : unit =
        case execSql ("SELECT nodeno FROM " ^ qRowid ^ " WHERE rowid = ?", [SqliteValue.Int rowid]) of
          [[SqliteValue.Int leafNid]] =>
            let
              val (maxCells, nodeBytes) = getNodeLayout ()
              val minFill = Int.max (2, (maxCells * 40) div 100)
              val leafNd = readNode leafNid
              val remCells = List.filter (fn c => #id c <> rowid) (#cells leafNd)
              val () = ignore (execSql ("DELETE FROM " ^ qRowid ^ " WHERE rowid = ?", [SqliteValue.Int rowid]))
              val orphaned : (int * cell) list ref = ref []

              fun condense (nid : Int64.int, lvl : int, newCells : cell list) : unit =
                if nid = (1 : Int64.int) then
                  writeNode (nodeBytes, {nodeno = 1 : Int64.int, depth = #depth (readNode (1 : Int64.int)), cells = newCells})
                else if List.length newCells < minFill then
                  let
                    val parentNid = Option.getOpt (getParent nid, 1 : Int64.int)
                    val () = List.app (fn c => orphaned := (lvl, c) :: (!orphaned)) newCells
                    val () = deleteNodeFromTables nid
                    val pNd = readNode parentNid
                    val pCells' = List.filter (fn c => #id c <> nid) (#cells pNd)
                  in
                    condense (parentNid, lvl + 1, pCells')
                  end
                else
                  (writeNode (nodeBytes, {nodeno = nid, depth = 0, cells = newCells});
                   propagateBoxUp (nodeBytes, nid, bboxUnionAll newCells))

              val () = condense (leafNid, 0, remCells)

              (* Reinsert orphaned entries *)
              val rootDepthNow = #depth (readNode (1 : Int64.int))
              val reinsertUsed = Array.array (rootDepthNow + 4, false)
              val () = List.app (fn (lvl, c) =>
                insertAtLevel (maxCells, nodeBytes, lvl, c, reinsertUsed)) (!orphaned)

              (* Collapse root if depth > 0 and only 1 child *)
              fun maybeCollapseRoot () : unit =
                let val r = readNode (1 : Int64.int)
                in
                  if #depth r > 0 andalso List.length (#cells r) = 1 then
                    let
                      val onlyChildId = #id (hd (#cells r))
                      val childNd = readNode onlyChildId
                      val newDepth = #depth r - 1
                      val () = writeNode (nodeBytes, {nodeno = 1 : Int64.int, depth = newDepth, cells = #cells childNd})
                      val () = deleteNodeFromTables onlyChildId
                      val () =
                        if newDepth = 0 then
                          List.app (fn c => updateRowidNode (#id c, 1 : Int64.int)) (#cells childNd)
                        else
                          List.app (fn c => setParent (#id c, 1 : Int64.int)) (#cells childNd)
                    in
                      maybeCollapseRoot ()
                    end
                  else ()
                end
            in
              maybeCollapseRoot ()
            end
        | _ => ()

      fun insertEntry (rowidOpt : Int64.int option, values : SqliteValue.value list) : Int64.int =
        let
          val rid =
            case rowidOpt of
              SOME r => r
            | NONE =>
                (case values of
                   (SqliteValue.Int r :: _) => r
                 | _ => nextRowid ())
          val (maxCells, nodeBytes) = getNodeLayout ()
          val valVec = Vector.fromList values
          val nVals = Vector.length valVec
          val coordVec =
            Vector.tabulate (2 * dims, fn i =>
              if i + 1 < nVals then Vector.sub (valVec, i + 1)
              else SqliteValue.Real 0.0)
          fun buildBox (d, acc) =
            if d >= dims then List.rev acc
            else
              let
                val lo = quantizeCoord (isI32, false, Vector.sub (coordVec, 2 * d))
                val hi = quantizeCoord (isI32, true, Vector.sub (coordVec, 2 * d + 1))
              in
                if Real.isNan lo orelse Real.isNan hi orelse Real.> (lo, hi) then
                  raise Fail "rtree constraint failed: min > max"
                else buildBox (d + 1, (lo, hi) :: acc)
              end
          val box = buildBox (0, [])
          val auxVals =
            List.tabulate (nAux, fn i =>
              let val idx = 1 + 2 * dims + i
              in if idx < nVals then Vector.sub (valVec, idx) else SqliteValue.Null
              end)
          val auxColsSql =
            if nAux = 0 then ""
            else ", " ^ String.concatWith ", " (List.tabulate (nAux, fn i => "a" ^ Int.toString i))
          val qs = String.concatWith ", " (List.tabulate (2 + nAux, fn _ => "?"))
          val () = ignore (execSql (
            "INSERT INTO " ^ qRowid ^ "(rowid, nodeno" ^ auxColsSql ^ ") VALUES (" ^ qs ^ ")",
            SqliteValue.Int rid :: SqliteValue.Int (1 : Int64.int) :: auxVals))
          val rootDepth = #depth (readNode (1 : Int64.int))
          val reinsertUsed = Array.array (rootDepth + 4, false)
          val () = insertAtLevel (maxCells, nodeBytes, 0, {id = rid, box = box}, reinsertUsed)
        in
          rid
        end

      fun doUpdate (opn : SqliteVtab.update_op) : Int64.int =
        case opn of
          SqliteVtab.VtabDelete rid => (deleteEntry rid; rid)
        | SqliteVtab.VtabInsert {rowid, values} =>
            let
              val ridOpt =
                case rowid of
                  SOME r => SOME r
                | NONE =>
                    case values of
                      (SqliteValue.Int r :: _) => SOME r
                    | (SqliteValue.Null :: _) => NONE
                    | (v :: _) => SOME (SqliteValue.toInt64 v)
                    | [] => NONE
            in
              insertEntry (ridOpt, values)
            end
        | SqliteVtab.VtabUpdate {oldRowid, newRowid, values} =>
            (deleteEntry oldRowid; insertEntry (SOME newRowid, values))

      (* ---- Query Planning & Spatial Search ---- *)

      fun findCallback (name : string) : geom_callback option =
        let val lc = Ascii.toLower name
        in
          case List.find (fn (k, _) => Ascii.toLower k = lc) callbacks of
            SOME (_, cb) => SOME cb
          | NONE => NONE
        end

      fun opTag (cOp : SqliteVtab.constraint_op) : string =
        case cOp of
          SqliteVtab.Eq => "e"
        | SqliteVtab.Lt => "<"
        | SqliteVtab.Le => "["
        | SqliteVtab.Gt => ">"
        | SqliteVtab.Ge => "]"
        | SqliteVtab.Match => "m"
        | _ => "?"

      fun bestIndex (info : SqliteVtab.index_info) : SqliteVtab.index_plan =
        let
          val constraints = #constraints info
          val nC = List.length constraints

          (* Check for rowid equality on col ~1 or col 0 *)
          fun findRowidEq (_, []) = NONE
            | findRowidEq (i, c :: rest) =
                if #usable c andalso (#col c = ~1 orelse #col c = 0) andalso #cOp c = SqliteVtab.Eq then SOME i
                else findRowidEq (i + 1, rest)
        in
          case findRowidEq (0, constraints) of
            SOME ri =>
              {usage = List.tabulate (nC, fn i =>
                 if i = ri then {argvIndex = SOME 1, omit = true}
                 else {argvIndex = NONE, omit = false}),
               idxNum = 1,
               idxStr = "rowid",
               orderByConsumed = false,
               estimatedCost = 1.0,
               estimatedRows = 1 : Int64.int,
               unique = true}
          | NONE =>
              let
                fun collect (i, [], argvIdx, usageAcc, tagsAcc) =
                      (List.rev usageAcc, String.concat (List.rev tagsAcc), argvIdx - 1)
                  | collect (i, c :: rest, argvIdx, usageAcc, tagsAcc) =
                      if not (#usable c) then
                        collect (i + 1, rest, argvIdx, {argvIndex = NONE, omit = false} :: usageAcc, tagsAcc)
                      else if #cOp c = SqliteVtab.Match then
                        collect (i + 1, rest, argvIdx + 1,
                          {argvIndex = SOME argvIdx, omit = true} :: usageAcc,
                          "m" :: tagsAcc)
                      else if #col c >= 1 andalso #col c <= 2 * dims andalso
                              (#cOp c = SqliteVtab.Eq orelse #cOp c = SqliteVtab.Lt
                               orelse #cOp c = SqliteVtab.Le orelse #cOp c = SqliteVtab.Gt
                               orelse #cOp c = SqliteVtab.Ge) then
                        let
                          val tag = opTag (#cOp c) ^ Int.toString (#col c) ^ ";"
                        in
                          collect (i + 1, rest, argvIdx + 1,
                            {argvIndex = SOME argvIdx, omit = true} :: usageAcc,
                            tag :: tagsAcc)
                        end
                      else
                        collect (i + 1, rest, argvIdx, {argvIndex = NONE, omit = false} :: usageAcc, tagsAcc)

                val (usage, idxStr, nUsed) = collect (0, constraints, 1, [], [])
                val (cost, rows) =
                  if nUsed > 0 then (20.0, 20 : Int64.int) else (1000.0, 1000 : Int64.int)
              in
                {usage = usage,
                 idxNum = if nUsed > 0 then 2 else 0,
                 idxStr = idxStr,
                 orderByConsumed = false,
                 estimatedCost = cost,
                 estimatedRows = rows,
                 unique = false}
              end
        end

      datatype pred =
          CoordPred of {coordCol : int, cOp : string, rhs : real}
        | MatchPred of {cb : geom_callback, args : SqliteValue.value list}
        | AlwaysFalse

      fun parseIdxStrPreds (idxStr : string, argv : SqliteValue.value list) : pred list =
        let
          val argVec = Vector.fromList argv
          val nArgs = Vector.length argVec
          val n = String.size idxStr
          val coordAff = if isI32 then SqliteValue.AffinityInteger else SqliteValue.AffinityReal
          fun loop (i, argIdx, acc) =
            if i >= n orelse argIdx >= nArgs then List.rev acc
            else
              let val ch = String.sub (idxStr, i)
              in
                if ch = #"m" then
                  let
                    val v = Vector.sub (argVec, argIdx)
                    val (cbName, cbArgs) = parseMatchSpec v
                    val cb =
                      case findCallback cbName of
                        SOME f => f
                      | NONE =>
                          (case callbacks of
                             [(_, f)] => if cbName = "" then f else raise Fail ("rtree: unknown geometry callback: " ^ cbName)
                           | _ => raise Fail ("rtree: unknown geometry callback: " ^ cbName))
                  in
                    loop (i + 1, argIdx + 1, MatchPred {cb = cb, args = cbArgs} :: acc)
                  end
                else
                  let
                    fun findSemi j =
                      if j >= n then n
                      else if String.sub (idxStr, j) = #";" then j
                      else findSemi (j + 1)
                    val semi = findSemi (i + 1)
                    val colNum = Option.getOpt (Int.fromString (String.substring (idxStr, i + 1, semi - i - 1)), 1)
                    val cOp = String.str ch
                    val rawArg = SqliteUtil.normVal (Vector.sub (argVec, argIdx))
                    val coerced = SqliteValue.applyAffinity (coordAff, rawArg)
                  in
                    case coerced of
                      SqliteValue.Null =>
                        loop (semi + 1, argIdx + 1, AlwaysFalse :: acc)
                    | SqliteValue.Int _ =>
                        loop (semi + 1, argIdx + 1,
                          CoordPred {coordCol = colNum - 1, cOp = cOp, rhs = SqliteValue.toReal coerced} :: acc)
                    | SqliteValue.Real r =>
                        if Real.isNan r then
                          loop (semi + 1, argIdx + 1, AlwaysFalse :: acc)
                        else
                          loop (semi + 1, argIdx + 1,
                            CoordPred {coordCol = colNum - 1, cOp = cOp, rhs = r} :: acc)
                    | SqliteValue.Text _ =>
                        (* Numeric coordinates are always strictly less than Text/Blob in SQLite *)
                        if cOp = "<" orelse cOp = "[" then
                          loop (semi + 1, argIdx + 1, acc)
                        else
                          loop (semi + 1, argIdx + 1, AlwaysFalse :: acc)
                    | SqliteValue.Blob _ =>
                        if cOp = "<" orelse cOp = "[" then
                          loop (semi + 1, argIdx + 1, acc)
                        else
                          loop (semi + 1, argIdx + 1, AlwaysFalse :: acc)
                  end
              end
        in
          loop (0, 0, [])
        end

      fun boxMaySatisfyInternal (preds : pred list, box : bbox) : bool * pred list =
        (* Returns (keepSubtree, remainingPredsToCheck) *)
        let
          fun check ([], rem) = (true, List.rev rem)
            | check (p :: rest, rem) =
                case p of
                  AlwaysFalse => (false, [])
                | CoordPred {coordCol, cOp, rhs} =>
                    let
                      val d = coordCol div 2
                      val isMax = (coordCol mod 2) = 1
                      val (lo, hi) = Option.valOf (SqliteUtil.listNthOpt (box, d))
                      val ok =
                        if not isMax then
                          (* min_d op rhs *)
                          if cOp = "e" then not (Real.> (lo, rhs)) andalso not (Real.< (hi, rhs))
                          else if cOp = "<" then Real.< (lo, rhs)
                          else if cOp = "[" then Real.<= (lo, rhs)
                          else if cOp = ">" then Real.> (hi, rhs)
                          else (* "]" Ge *) Real.>= (hi, rhs)
                        else
                          (* max_d op rhs *)
                          if cOp = "e" then not (Real.> (lo, rhs)) andalso not (Real.< (hi, rhs))
                          else if cOp = "<" then Real.< (lo, rhs)
                          else if cOp = "[" then Real.<= (lo, rhs)
                          else if cOp = ">" then Real.> (hi, rhs)
                          else (* "]" Ge *) Real.>= (hi, rhs)
                    in
                      if ok then check (rest, p :: rem) else (false, [])
                    end
                | MatchPred {cb, args} =>
                    (case cb (args, box) of
                       NotWithin => (false, [])
                     | FullyWithin => check (rest, rem)
                     | PartlyWithin => check (rest, p :: rem))
        in
          check (preds, [])
        end

      fun boxSatisfiesLeaf (preds : pred list, box : bbox) : bool =
        List.all (fn p =>
          case p of
            AlwaysFalse => false
          | CoordPred {coordCol, cOp, rhs} =>
              let
                val d = coordCol div 2
                val isMax = (coordCol mod 2) = 1
                val (lo, hi) = Option.valOf (SqliteUtil.listNthOpt (box, d))
                val v = if isMax then hi else lo
              in
                if cOp = "e" then Real.== (v, rhs)
                else if cOp = "<" then Real.< (v, rhs)
                else if cOp = "[" then Real.<= (v, rhs)
                else if cOp = ">" then Real.> (v, rhs)
                else Real.>= (v, rhs)
              end
          | MatchPred {cb, args} =>
              (case cb (args, box) of
                 NotWithin => false
               | PartlyWithin => true
               | FullyWithin => true)) preds

      fun openCursor () : SqliteVtab.cursor =
        let
          val resultsRef : (cell * SqliteValue.value list option) vector ref = ref (Vector.fromList [])
          val posRef = ref 0
          val cachedAuxRef : (Int64.int * SqliteValue.value list) option ref = ref NONE

          fun loadAux (rid : Int64.int) : SqliteValue.value list =
            if nAux = 0 then []
            else
              let val auxColsSql = String.concatWith ", " (List.tabulate (nAux, fn i => "a" ^ Int.toString i))
              in
                case execSql ("SELECT " ^ auxColsSql ^ " FROM " ^ qRowid ^ " WHERE rowid = ?",
                              [SqliteValue.Int rid]) of
                  [row] => row
                | _ => List.tabulate (nAux, fn _ => SqliteValue.Null)
              end

          fun getAuxCached (rid : Int64.int) : SqliteValue.value list =
            case !cachedAuxRef of
              SOME (crid, xs) =>
                if crid = rid then xs
                else
                  let val r = loadAux rid
                  in cachedAuxRef := SOME (rid, r); r
                  end
            | NONE =>
                let val r = loadAux rid
                in cachedAuxRef := SOME (rid, r); r
                end

          fun filter (idxNum : int, idxStr : string, argv : SqliteValue.value list) : unit =
            let
              val matches : cell list =
                if idxNum = 1 then
                  (case argv of
                     (v :: _) =>
                       (case SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteUtil.normVal v) of
                          SqliteValue.Int targetRid =>
                            (case execSql ("SELECT nodeno FROM " ^ qRowid ^ " WHERE rowid = ?", [SqliteValue.Int targetRid]) of
                               [[SqliteValue.Int nid]] =>
                                 let val nd = readNode nid
                                 in List.filter (fn c => #id c = targetRid) (#cells nd)
                                 end
                             | _ => [])
                        | _ => [])
                   | [] => [])
                else
                  let
                    val preds = if idxNum = 2 then parseIdxStrPreds (idxStr, argv) else []
                    val hasAlwaysFalse = List.exists (fn AlwaysFalse => true | _ => false) preds
                  in
                    if hasAlwaysFalse then []
                    else
                      let
                        val root = readNode (1 : Int64.int)
                        fun search (nid : Int64.int, lvl : int, activePreds : pred list, acc : cell list) : cell list =
                          let val nd = if nid = (1 : Int64.int) then root else readNode nid
                          in
                            if lvl = 0 then
                              List.foldl (fn (c, a) =>
                                if boxSatisfiesLeaf (activePreds, #box c) then c :: a else a) acc (#cells nd)
                            else
                              List.foldl (fn (c, a) =>
                                let val (keep, remPreds) = boxMaySatisfyInternal (activePreds, #box c)
                                in if keep then search (#id c, lvl - 1, remPreds, a) else a
                                end) acc (#cells nd)
                          end
                      in
                        List.rev (search (1 : Int64.int, #depth root, preds, []))
                      end
                  end
              val withAux = List.map (fn c => (c, NONE)) matches
            in
              resultsRef := Vector.fromList withAux;
              posRef := 0;
              cachedAuxRef := NONE
            end

          fun eof () = !posRef >= Vector.length (!resultsRef)
          fun next () = (posRef := !posRef + 1; cachedAuxRef := NONE)
          fun rowid () = #id (#1 (Vector.sub (!resultsRef, !posRef)))
          fun column col =
            let val (c, _) = Vector.sub (!resultsRef, !posRef)
            in
              if col = 0 then SqliteValue.Int (#id c)
              else if col >= 1 andalso col <= 2 * dims then
                let
                  val idx = col - 1
                  val d = idx div 2
                  val isMax = (idx mod 2) = 1
                  val (lo, hi) = Option.valOf (SqliteUtil.listNthOpt (#box c, d))
                  val v = if isMax then hi else lo
                in
                  if isI32 then SqliteValue.Int (Int64.fromLarge (Int32.toLarge (realToI32 v)))
                  else SqliteValue.Real v
                end
              else if col > 2 * dims andalso col <= 2 * dims + nAux then
                let val auxs = getAuxCached (#id c)
                in Option.valOf (SqliteUtil.listNthOpt (auxs, col - (2 * dims + 1)))
                end
              else SqliteValue.Null
            end
          fun close () = (resultsRef := Vector.fromList []; cachedAuxRef := NONE)
        in
          {filter = filter, next = next, eof = eof, column = column, rowid = rowid, close = close}
        end

      fun rename (newName : string) : unit =
        let
          val () = ignore (execSql ("ALTER TABLE " ^ qNode ^ " RENAME TO " ^ quoteIdent (newName ^ "_node"), []))
          val () = ignore (execSql ("ALTER TABLE " ^ qRowid ^ " RENAME TO " ^ quoteIdent (newName ^ "_rowid"), []))
          val () = ignore (execSql ("ALTER TABLE " ^ qParent ^ " RENAME TO " ^ quoteIdent (newName ^ "_parent"), []))
        in
          ()
        end

      fun destroy () : unit =
        (ignore (execSql ("DROP TABLE IF EXISTS " ^ qNode, []));
         ignore (execSql ("DROP TABLE IF EXISTS " ^ qRowid, []));
         ignore (execSql ("DROP TABLE IF EXISTS " ^ qParent, [])))
    in
      {schemaSql = schemaSql,
       bestIndex = bestIndex,
       openCursor = openCursor,
       update = SOME doUpdate,
       beginTx = NONE,
       syncTx = NONE,
       commitTx = NONE,
       rollbackTx = NONE,
       savepoint = NONE,
       release = NONE,
       rollbackTo = NONE,
       rename = SOME rename,
       disconnect = fn () => (),
       destroy = destroy}
    end

  fun rtreeModule (callbacks : (string * geom_callback) list) : SqliteVtab.module_impl =
    {create = SOME (fn (execSql, dbName, tblName, args) =>
        makeRtreeVtab (false, callbacks, execSql, dbName, tblName, args, true)),
     connect = fn (execSql, dbName, tblName, args) =>
        makeRtreeVtab (false, callbacks, execSql, dbName, tblName, args, false)}

  fun rtreeI32Module (callbacks : (string * geom_callback) list) : SqliteVtab.module_impl =
    {create = SOME (fn (execSql, dbName, tblName, args) =>
        makeRtreeVtab (true, callbacks, execSql, dbName, tblName, args, true)),
     connect = fn (execSql, dbName, tblName, args) =>
        makeRtreeVtab (true, callbacks, execSql, dbName, tblName, args, false)}
end
