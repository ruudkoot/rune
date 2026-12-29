(* Internal MOLAP surrogate-encoded cuboid engine: DenseTile (flat stride-indexed
   unboxed RealVector / Int64.int / Rational.t tiles with packed presence bitmap),
   SparseCsr (lexicographically sorted coordinate columns + Fnv1a open-addressed
   hash index), Harinarayan-Rajaraman-Ullman (1996) greedy cuboid lattice advisor,
   and O(|delta|) RelIvm DBSP delta updates. *)
structure CubeMolap =
struct
  exception MolapError of string

  datatype cuboid_layout =
      DenseTile
    | SparseCsr

  type cuboid_id = (string * int) list

  (* ---- Constants & Utilities ---- *)

  val maxDenseCells : int = 2000000
  val maxLatticeExact : int = 512

  val lowerAscii = CubeUtil.lowerAscii

  fun compareIdPair ((d1 : string, l1 : int), (d2 : string, l2 : int)) : order =
    case String.compare (lowerAscii d1, lowerAscii d2) of
      EQUAL => Int.compare (l1, l2)
    | ord => ord

  fun compareId (a : cuboid_id, b : cuboid_id) : order =
    case (a, b) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | (x :: xs, y :: ys) =>
        (case compareIdPair (x, y) of
           EQUAL => compareId (xs, ys)
         | ord => ord)

  fun normalizeId (id : cuboid_id) : cuboid_id =
    let
      val sorted = ListSort.sort compareIdPair id
      fun checkDups [] = ()
        | checkDups [_] = ()
        | checkDups ((d1, _) :: (rest as (d2, _) :: _)) =
            if lowerAscii d1 = lowerAscii d2 then
              raise MolapError ("Duplicate dimension role '" ^ d1 ^ "' in cuboid_id")
            else checkDups rest
      val () = checkDups sorted
    in
      sorted
    end

  fun idToString (id : cuboid_id) : string =
    case normalizeId id of
      [] => "[All]"
    | norm =>
        "[" ^ String.concatWith ", "
          (List.map (fn (d, l) => d ^ "@L" ^ CubeUtil.intStr l) norm) ^ "]"

  (* u covers q iff for every (dq, lq) in q, u contains (du, lu) with du = dq (case-insensitive) and lu >= lq. *)
  fun coversSorted (u : cuboid_id, q : cuboid_id) : bool =
    case (u, q) of
      (_, []) => true
    | ([], _ :: _) => false
    | ((du, lu) :: us, (dq, lq) :: qs) =>
        (case String.compare (lowerAscii du, lowerAscii dq) of
           LESS => coversSorted (us, q)
         | GREATER => false
         | EQUAL => lu >= lq andalso coversSorted (us, qs))

  fun covers (u : cuboid_id, q : cuboid_id) : bool =
    coversSorted (normalizeId u, normalizeId q)

  fun realTotalLess (a : real, b : real) : bool =
    (#compare OrdHash.realTotal) (a, b) = LESS

  fun realTotalGreater (a : real, b : real) : bool =
    (#compare OrdHash.realTotal) (a, b) = GREATER

  fun realTotalMin (a : real, b : real) : real =
    if realTotalLess (a, b) then a else b

  fun realTotalMax (a : real, b : real) : real =
    if realTotalGreater (a, b) then a else b

  (* ---- Packed Bitmaps ---- *)

  fun bitmapByteLen (nBits : int) : int =
    if nBits <= 0 then 0 else (nBits + 7) div 8

  fun bitGet (bm : Word8Vector.vector, idx : int) : bool =
    let
      val bi = Word.toInt (Word.>> (Word.fromInt idx, 0w3))
      val mask = Word8.<< (0w1, Word.andb (Word.fromInt idx, 0w7))
    in
      Word8.andb (Word8Vector.sub (bm, bi), mask) <> 0w0
    end

  fun bitSetArr (arr : Word8Array.array, idx : int) : unit =
    let
      val bi = Word.toInt (Word.>> (Word.fromInt idx, 0w3))
      val mask = Word8.<< (0w1, Word.andb (Word.fromInt idx, 0w7))
    in
      Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask))
    end

  fun bitClearArr (arr : Word8Array.array, idx : int) : unit =
    let
      val bi = Word.toInt (Word.>> (Word.fromInt idx, 0w3))
      val mask = Word8.<< (0w1, Word.andb (Word.fromInt idx, 0w7))
    in
      Word8Array.update (arr, bi, Word8.andb (Word8Array.sub (arr, bi), Word8.notb mask))
    end

  fun bitGetArr (arr : Word8Array.array, idx : int) : bool =
    let
      val bi = Word.toInt (Word.>> (Word.fromInt idx, 0w3))
      val mask = Word8.<< (0w1, Word.andb (Word.fromInt idx, 0w7))
    in
      Word8.andb (Word8Array.sub (arr, bi), mask) <> 0w0
    end

  (* ---- Coordinate Compression Maps for DenseTile ---- *)

  datatype dim_coord_map =
      DirectCoord of {offset : int, maxId : int}
    | TableCoord of {minId : int, maxId : int, size : int, mapVec : int vector}
    | SortedCoord of int vector

  type dim_axis = {
    uniqIds : int vector,
    map : dim_coord_map
  }

  fun buildDimAxis (uniqIds : int vector) : dim_axis =
    let
      val n = Vector.length uniqIds
    in
      if n = 0 then
        {uniqIds = uniqIds, map = DirectCoord {offset = 0, maxId = ~1}}
      else
        let
          val lo = Vector.sub (uniqIds, 0)
          val hi = Vector.sub (uniqIds, n - 1)
          val span = IntInf.+ (IntInf.- (IntInf.fromInt hi, IntInf.fromInt lo), 1)
          val m =
            if span = IntInf.fromInt n then
              DirectCoord {offset = lo, maxId = hi}
            else if span <= IntInf.fromInt (Int.max (64, 4 * n))
                    andalso span <= IntInf.fromInt 262144 then
              let
                val sz = IntInf.toInt span
                val arr = Array.array (sz, ~1)
                fun fill i =
                  if i >= n then ()
                  else
                    (Array.update (arr, Vector.sub (uniqIds, i) - lo, i);
                     fill (i + 1))
                val () = fill 0
              in
                TableCoord {minId = lo, maxId = hi, size = n, mapVec = Array.vector arr}
              end
            else
              SortedCoord uniqIds
        in
          {uniqIds = uniqIds, map = m}
        end
    end

  fun lookupCoord (m : dim_coord_map, id : int) : int =
    case m of
      DirectCoord {offset, maxId} =>
        if id < offset orelse id > maxId then ~1
        else id - offset
    | TableCoord {minId, maxId, mapVec, ...} =>
        if id < minId orelse id > maxId then ~1
        else Vector.sub (mapVec, id - minId)
    | SortedCoord v =>
        (case BinarySearch.find Int.compare (v, id) of
           SOME idx => idx
         | NONE => ~1)

  fun coordMapBytes (m : dim_coord_map) : int =
    case m of
      DirectCoord _ => 32
    | TableCoord {mapVec, ...} => 48 + Vector.length mapVec * 8
    | SortedCoord v => 32 + Vector.length v * 8

  (* ---- Measure Payload Representations ---- *)

  datatype payload_vec =
      PVReal of RealVector.vector
    | PVInt64 of Int64.int vector
    | PVRational of Rational.t vector

  datatype measure_payload =
      PaySingle of {values : payload_vec, nonNulls : int vector}
    | PayAvg of {sum : payload_vec, count : Int64.int vector}

  type measure_col = {
    def : CubeSchema.measure_def,
    payload : measure_payload,
    validBm : Word8Vector.vector option
  }

  fun payloadBytes (pv : payload_vec) : int =
    case pv of
      PVReal v => 24 + RealVector.length v * 8
    | PVInt64 v => 24 + Vector.length v * 8
    | PVRational v => 24 + Vector.length v * 32

  fun measureColBytes (mc : measure_col) : int =
    let
      val pBytes =
        case #payload mc of
          PaySingle {values, nonNulls} => payloadBytes values + 24 + Vector.length nonNulls * 8
        | PayAvg {sum, count} => payloadBytes sum + 24 + Vector.length count * 8
      val bBytes =
        case #validBm mc of
          NONE => 0
        | SOME bm => 24 + Word8Vector.length bm
    in
      48 + pBytes + bBytes
    end

  fun readMeasureAt (mc : measure_col, idx : int) : CubeVal.cell_val =
    let
      val valid =
        case #validBm mc of
          NONE => true
        | SOME bm => bitGet (bm, idx)
    in
      if not valid then CubeVal.Empty
      else
        case #payload mc of
          PaySingle {values = PVReal v, ...} => CubeVal.VReal (RealVector.sub (v, idx))
        | PaySingle {values = PVInt64 v, ...} => CubeVal.VInt64 (Vector.sub (v, idx))
        | PaySingle {values = PVRational v, ...} => CubeVal.VRational (Vector.sub (v, idx))
        | PayAvg {sum, count} =>
            let
              val c = Vector.sub (count, idx)
            in
              if c <= (0 : Int64.int) then CubeVal.Empty
              else
                case sum of
                  PVReal sv =>
                    CubeVal.VReal (RealVector.sub (sv, idx) / Real.fromLargeInt (Int64.toLarge c))
                | PVInt64 sv =>
                    CubeVal.VRational (Rational.make (Int64.toLarge (Vector.sub (sv, idx)), Int64.toLarge c))
                | PVRational sv =>
                    CubeVal.VRational (Rational./ (Vector.sub (sv, idx), Rational.fromIntInf (Int64.toLarge c)))
            end
    end

  (* ---- Cuboid Storage Structures ---- *)

  type dense_body = {
    axes : dim_axis vector,
    strides : int vector,
    totalCells : int,
    occupied : int,
    present : Word8Vector.vector,
    cellCounts : int vector,
    measures : measure_col vector
  }

  type sparse_body = {
    dimCols : int vector vector,
    rowCount : int,
    hashMask : word,
    hashSlots : int vector,
    cellCounts : int vector,
    measures : measure_col vector
  }

  datatype storage_body =
      BodyDense of dense_body
    | BodySparse of sparse_body

  type cuboid = {
    id : cuboid_id,
    measureGroup : string,
    rowCount : int,
    memoryBytes : int,
    layout : cuboid_layout,
    hits : int ref,
    refreshes : int,
    measIndex : int StringMap.map,
    body : storage_body
  }

  fun computeDenseBytes (axes : dim_axis vector, totalCells : int,
                         present : Word8Vector.vector, measures : measure_col vector) : int =
    let
      val axBytes = Vector.foldl (fn (a, acc) =>
        acc + 32 + Vector.length (#uniqIds a) * 8 + coordMapBytes (#map a)) 0 axes
      val mBytes = Vector.foldl (fn (mc, acc) => acc + measureColBytes mc) 0 measures
    in
      128 + axBytes + Vector.length axes * 8 + Word8Vector.length present + totalCells * 8 + mBytes
    end

  fun computeSparseBytes (dimCols : int vector vector, rowCount : int,
                          hashSlots : int vector, measures : measure_col vector) : int =
    let
      val k = Vector.length dimCols
      val mBytes = Vector.foldl (fn (mc, acc) => acc + measureColBytes mc) 0 measures
    in
      128 + k * (24 + rowCount * 8) + 24 + Vector.length hashSlots * 8 + 24 + rowCount * 8 + mBytes
    end

  (* ---- Hash Helpers for SparseCsr & Grouping ---- *)

  fun fnvUpdateInt32 (h : Word32.word, x : int) : Word32.word =
    let
      val w = Word32.fromInt x
      val h1 = Fnv1a32.updateByte (h, Word8.fromLargeWord (Word32.toLargeWord w))
      val h2 = Fnv1a32.updateByte (h1, Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (w, 0w8))))
      val h3 = Fnv1a32.updateByte (h2, Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (w, 0w16))))
    in
      Fnv1a32.updateByte (h3, Word8.fromLargeWord (Word32.toLargeWord (Word32.>> (w, 0w24))))
    end

  fun hashIntVec (v : int vector) : Word32.word =
    let
      val k = Vector.length v
      fun loop (i, h) =
        if i >= k then h
        else loop (i + 1, fnvUpdateInt32 (h, Vector.sub (v, i)))
    in
      loop (0, Fnv1a32.init)
    end

  fun hashIntList (xs : int list) : Word32.word =
    let
      fun loop ([], h) = h
        | loop (x :: rest, h) = loop (rest, fnvUpdateInt32 (h, x))
    in
      loop (xs, Fnv1a32.init)
    end

  fun hashDimColsRow (dimCols : int vector vector, r : int) : Word32.word =
    let
      val k = Vector.length dimCols
      fun loop (i, h) =
        if i >= k then h
        else loop (i + 1, fnvUpdateInt32 (h, Vector.sub (Vector.sub (dimCols, i), r)))
    in
      loop (0, Fnv1a32.init)
    end

  fun nextPow2 (n : int) : int =
    let
      fun loop p =
        if p >= n then p
        else if p > 536870912 then
          raise MolapError "SparseCsr hash directory exceeds maximum supported size"
        else loop (p * 2)
    in
      loop 8
    end

  fun buildHashDirectory (dimCols : int vector vector, rowCount : int) : word * int vector =
    if rowCount <= 0 then
      (0w7, Vector.tabulate (8, fn _ => ~1))
    else
      let
        val cap = nextPow2 (Int.max (8, rowCount * 2))
        val mask = Word.fromInt (cap - 1)
        val arr = Array.array (cap, ~1)
        fun insertRow r =
          let
            val h = hashDimColsRow (dimCols, r)
            val start = Word.toInt (Word.andb (Word.fromLarge (Word32.toLarge h), mask))
            fun probe s =
              if Array.sub (arr, s) < 0 then Array.update (arr, s, r)
              else probe (Word.toInt (Word.andb (Word.fromInt (s + 1), mask)))
          in
            probe start
          end
        fun loop r =
          if r >= rowCount then ()
          else (insertRow r; loop (r + 1))
        val () = loop 0
      in
        (mask, Array.vector arr)
      end

  (* ---- Source Relation Column Readers ---- *)

  datatype num_reader =
      NRNull
    | NRInt of int RelCol.col * RelCol.col_data
    | NRInt64 of Int64.int RelCol.col * RelCol.col_data
    | NRReal of real RelCol.col * RelCol.col_data
    | NRRational of Rational.t RelCol.col * RelCol.col_data
    | NROpaque of RelCol.col_data

  datatype num_val =
      NVInt64 of Int64.int
    | NVReal of real
    | NVRational of Rational.t

  fun makeNumReader (src : Rel.t, m : CubeSchema.measure_def) : num_reader =
    let
      val colName = #sourceCol m
      fun openAny () =
        if not (Rel.hasCol (src, colName)) then
          raise MolapError ("Source relation missing column '" ^ colName ^ "' for measure '" ^ #name m ^ "'")
        else
          let val d = Rel.colData (src, colName)
          in
            case RelCol.dataKind d of
              RelCol.KInt => NRInt (RelCol.int colName, d)
            | RelCol.KInt64 => NRInt64 (RelCol.int64 colName, d)
            | RelCol.KReal => NRReal (RelCol.real colName, d)
            | RelCol.KRational => NRRational (RelCol.rational colName, d)
            | _ => NROpaque d
          end
    in
      case #aggKind m of
        CubeSchema.AggCount =>
          if colName = "" then NRNull else openAny ()
      | CubeSchema.AggDistinctCount =>
          if colName = "" then
            raise MolapError ("Measure '" ^ #name m ^ "' requires non-empty sourceCol")
          else
            openAny ()
      | _ =>
          if colName = "" then
            raise MolapError ("Measure '" ^ #name m ^ "' requires non-empty sourceCol")
          else if not (Rel.hasCol (src, colName)) then
            raise MolapError ("Source relation missing column '" ^ colName ^ "' for measure '" ^ #name m ^ "'")
          else
            let val d = Rel.colData (src, colName)
            in
              case RelCol.dataKind d of
                RelCol.KInt => NRInt (RelCol.int colName, d)
              | RelCol.KInt64 => NRInt64 (RelCol.int64 colName, d)
              | RelCol.KReal => NRReal (RelCol.real colName, d)
              | RelCol.KRational => NRRational (RelCol.rational colName, d)
              | k =>
                  raise MolapError ("Measure '" ^ #name m ^ "' column '" ^ colName
                                    ^ "' has non-numeric kind " ^ RelCol.kindToString k)
            end
    end

  fun realToRationalSafe (r : real) : Rational.t =
    if not (Real.isFinite r) then
      raise MolapError "Cannot convert non-finite real to PrecRational"
    else
      case Rational.fromRealExact r of
        SOME q => q
      | NONE => Rational.zero

  fun realToInt64Safe (r : real) : Int64.int =
    if not (Real.isFinite r) then
      raise MolapError "Cannot convert non-finite real to PrecInt64"
    else
      (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
       handle General.Overflow => raise MolapError "Real value overflows Int64"
            | General.Domain => raise MolapError "Cannot convert non-finite real to Int64")

  fun readValAs (rd : num_reader, row : int, prec : CubeSchema.precision_mode) : num_val option =
    case rd of
      NRNull => NONE
    | NRInt (c, d) =>
        (case RelCol.getOpt c (d, row) of
           NONE => NONE
         | SOME x =>
             SOME (case prec of
                     CubeSchema.PrecReal => NVReal (Real.fromInt x)
                   | CubeSchema.PrecInt64 => NVInt64 (Int64.fromInt x)
                   | CubeSchema.PrecRational => NVRational (Rational.fromInt x)))
    | NRInt64 (c, d) =>
        (case RelCol.getOpt c (d, row) of
           NONE => NONE
         | SOME x =>
             SOME (case prec of
                     CubeSchema.PrecReal => NVReal (Real.fromLargeInt (Int64.toLarge x))
                   | CubeSchema.PrecInt64 => NVInt64 x
                   | CubeSchema.PrecRational => NVRational (Rational.fromIntInf (Int64.toLarge x))))
    | NRReal (c, d) =>
        (case RelCol.getOpt c (d, row) of
           NONE => NONE
         | SOME x =>
             SOME (case prec of
                     CubeSchema.PrecReal => NVReal x
                   | CubeSchema.PrecInt64 => NVInt64 (realToInt64Safe x)
                   | CubeSchema.PrecRational => NVRational (realToRationalSafe x)))
    | NRRational (c, d) =>
        (case RelCol.getOpt c (d, row) of
           NONE => NONE
         | SOME q =>
             SOME (case prec of
                     CubeSchema.PrecReal => NVReal (Rational.toReal q)
                   | CubeSchema.PrecInt64 =>
                       NVInt64 (Int64.fromLarge (Rational.trunc q)
                                handle General.Overflow => raise MolapError "Rational value overflows Int64")
                   | CubeSchema.PrecRational => NVRational q))
    | NROpaque _ => NONE

  fun isNonNullAt (rd : num_reader, row : int) : bool =
    case rd of
      NRNull => true
    | NRInt (_, d) => not (RelCol.isNullAt (d, row))
    | NRInt64 (_, d) => not (RelCol.isNullAt (d, row))
    | NRReal (_, d) => not (RelCol.isNullAt (d, row))
    | NRRational (_, d) => not (RelCol.isNullAt (d, row))
    | NROpaque d => not (RelCol.isNullAt (d, row))

  fun readDistinctKey (rd : num_reader, row : int) : string option =
    case rd of
      NRNull => NONE
    | NRInt (_, d) => RelCol.showOptAt (d, row)
    | NRInt64 (_, d) => RelCol.showOptAt (d, row)
    | NRReal (_, d) => RelCol.showOptAt (d, row)
    | NRRational (_, d) => RelCol.showOptAt (d, row)
    | NROpaque d => RelCol.showOptAt (d, row)

  (* ---- Per-Group Measure Accumulators ---- *)

  datatype meas_acc =
      AccSumReal of real ref * int ref
    | AccSumInt64 of Int64.int ref * int ref
    | AccSumRat of Rational.t ref * int ref
    | AccCountReal of real ref
    | AccCountInt64 of Int64.int ref
    | AccCountRat of Rational.t ref
    | AccMinReal of real ref * bool ref
    | AccMinInt64 of Int64.int ref * bool ref
    | AccMinRat of Rational.t ref * bool ref
    | AccMaxReal of real ref * bool ref
    | AccMaxInt64 of Int64.int ref * bool ref
    | AccMaxRat of Rational.t ref * bool ref
    | AccAvgReal of real ref * Int64.int ref
    | AccAvgInt64 of Int64.int ref * Int64.int ref
    | AccAvgRat of Rational.t ref * Int64.int ref
    | AccDistinct of unit StringTable.table * CubeSchema.precision_mode

  fun newMeasAcc (m : CubeSchema.measure_def) : meas_acc =
    let val p = #precision m
    in
      case #aggKind m of
        CubeSchema.AggCount =>
          (case p of
             CubeSchema.PrecReal => AccCountReal (ref 0.0)
           | CubeSchema.PrecInt64 => AccCountInt64 (ref (0 : Int64.int))
           | CubeSchema.PrecRational => AccCountRat (ref Rational.zero))
      | CubeSchema.AggMin =>
          (case p of
             CubeSchema.PrecReal => AccMinReal (ref 0.0, ref false)
           | CubeSchema.PrecInt64 => AccMinInt64 (ref (0 : Int64.int), ref false)
           | CubeSchema.PrecRational => AccMinRat (ref Rational.zero, ref false))
      | CubeSchema.AggMax =>
          (case p of
             CubeSchema.PrecReal => AccMaxReal (ref 0.0, ref false)
           | CubeSchema.PrecInt64 => AccMaxInt64 (ref (0 : Int64.int), ref false)
           | CubeSchema.PrecRational => AccMaxRat (ref Rational.zero, ref false))
      | CubeSchema.AggAvg =>
          (case p of
             CubeSchema.PrecReal => AccAvgReal (ref 0.0, ref (0 : Int64.int))
           | CubeSchema.PrecInt64 => AccAvgInt64 (ref (0 : Int64.int), ref (0 : Int64.int))
           | CubeSchema.PrecRational => AccAvgRat (ref Rational.zero, ref (0 : Int64.int)))
      | CubeSchema.AggDistinctCount =>
          AccDistinct (StringTable.new 8, p)
      | _ =>
          (case p of
             CubeSchema.PrecReal => AccSumReal (ref 0.0, ref 0)
           | CubeSchema.PrecInt64 => AccSumInt64 (ref (0 : Int64.int), ref 0)
           | CubeSchema.PrecRational => AccSumRat (ref Rational.zero, ref 0))
    end

  fun stepMeasAcc (acc : meas_acc, rd : num_reader, row : int, prec : CubeSchema.precision_mode) : unit =
    case acc of
      AccCountReal r =>
        if isNonNullAt (rd, row) then r := !r + 1.0 else ()
    | AccCountInt64 r =>
        if isNonNullAt (rd, row) then r := Int64.+ (!r, 1 : Int64.int) else ()
    | AccCountRat r =>
        if isNonNullAt (rd, row) then r := Rational.+ (!r, Rational.one) else ()
    | AccDistinct (tbl, _) =>
        (case readDistinctKey (rd, row) of
           NONE => ()
         | SOME k => StringTable.insert (tbl, k, ()))
    | _ =>
        (case readValAs (rd, row, prec) of
           NONE => ()
         | SOME nv =>
             (case (acc, nv) of
                (AccSumReal (r, nn), NVReal x) =>
                  (r := !r + x; nn := !nn + 1)
              | (AccSumInt64 (r, nn), NVInt64 x) =>
                  (r := Int64.+ (!r, x); nn := !nn + 1)
              | (AccSumRat (r, nn), NVRational x) =>
                  (r := Rational.+ (!r, x); nn := !nn + 1)
              | (AccMinReal (r, seen), NVReal x) =>
                  if not (!seen) orelse realTotalLess (x, !r) then (r := x; seen := true) else ()
              | (AccMinInt64 (r, seen), NVInt64 x) =>
                  if not (!seen) orelse Int64.< (x, !r) then (r := x; seen := true) else ()
              | (AccMinRat (r, seen), NVRational x) =>
                  if not (!seen) orelse Rational.< (x, !r) then (r := x; seen := true) else ()
              | (AccMaxReal (r, seen), NVReal x) =>
                  if not (!seen) orelse realTotalGreater (x, !r) then (r := x; seen := true) else ()
              | (AccMaxInt64 (r, seen), NVInt64 x) =>
                  if not (!seen) orelse Int64.> (x, !r) then (r := x; seen := true) else ()
              | (AccMaxRat (r, seen), NVRational x) =>
                  if not (!seen) orelse Rational.> (x, !r) then (r := x; seen := true) else ()
              | (AccAvgReal (sr, cr), NVReal x) =>
                  (sr := !sr + x; cr := Int64.+ (!cr, 1 : Int64.int))
              | (AccAvgInt64 (sr, cr), NVInt64 x) =>
                  (sr := Int64.+ (!sr, x); cr := Int64.+ (!cr, 1 : Int64.int))
              | (AccAvgRat (sr, cr), NVRational x) =>
                  (sr := Rational.+ (!sr, x); cr := Int64.+ (!cr, 1 : Int64.int))
              | _ => ()))

  fun buildMeasureIndex (measures : CubeSchema.measure_def list) : int StringMap.map =
    let
      fun loop ([], _, mp) = mp
        | loop ((m : CubeSchema.measure_def) :: rest, i, mp) =
            let val key = lowerAscii (#name m)
            in
              if StringMap.member (mp, key) then
                raise MolapError ("Duplicate measure name '" ^ #name m ^ "'")
              else
                loop (rest, i + 1, StringMap.insert (mp, key, i))
            end
    in
      loop (measures, 0, StringMap.empty)
    end

  fun resolveDimCols (normId : cuboid_id, dimKeyCols : (string * int RelCol.col) list,
                      src : Rel.t) : (int RelCol.col * RelCol.col_data) list =
    let
      val seen = ref StringSet.empty
      val dimMap =
        List.foldl (fn ((rName, col), mp) =>
          let val rl = lowerAscii rName
          in
            if StringSet.member (!seen, rl) then
              raise MolapError ("Duplicate dimension role '" ^ rName ^ "' in dimKeyCols")
            else
              (seen := StringSet.add (!seen, rl);
               StringMap.insert (mp, rl, col))
          end) StringMap.empty dimKeyCols
    in
      List.map (fn (roleName, _) =>
        case StringMap.find (dimMap, lowerAscii roleName) of
          NONE => raise MolapError ("Missing dimKeyCol for dimension '" ^ roleName ^ "'")
        | SOME col =>
            let
              val cName = RelCol.name col
              val () =
                if not (Rel.hasCol (src, cName)) then
                  raise MolapError ("Source relation missing key column '" ^ cName ^ "' for '" ^ roleName ^ "'")
                else ()
              val d = Rel.colData (src, cName)
              val () =
                if RelCol.dataKind d <> RelCol.KInt then
                  raise MolapError ("Dimension key column '" ^ cName ^ "' must have KInt kind")
                else ()
            in
              (col, d)
            end) normId
    end

  (* ---- Materializing a Cuboid from Rel.t ---- *)

  fun materializeCuboidWithBudget (maxBytesOpt : int option) {
    measureGroup : string,
    id : cuboid_id,
    dimKeyCols : (string * int RelCol.col) list,
    measures : CubeSchema.measure_def list,
    source : Rel.t,
    denseThreshold : real
  } : cuboid =
    (let
      val normId = normalizeId id
      val measIndex = buildMeasureIndex measures
      val measVec = Vector.fromList measures
      val nMeas = Vector.length measVec
      val src = Rel.materialize source
      val nRows = Rel.nrows src
      val k = List.length normId
      val dimColPairs = resolveDimCols (normId, dimKeyCols, src)
      val numReaders = Vector.fromList (List.map (fn m => makeNumReader (src, m)) measures)

      val dimDataVec = Vector.fromList (List.map (fn (c, d) =>
        (c, d, RelCol.hasNulls d)) dimColPairs)

      fun readCoordsRow (r : int) : int vector option =
        let
          val arr = Array.array (k, 0)
          fun loop i =
            if i >= k then SOME (Array.vector arr)
            else
              let val (c, d, hasN) = Vector.sub (dimDataVec, i)
              in
                if hasN then
                  (case RelCol.getOpt c (d, r) of
                     NONE => NONE
                   | SOME v => (Array.update (arr, i, v); loop (i + 1)))
                else
                  (Array.update (arr, i, RelCol.get c (d, r)); loop (i + 1))
              end
        in
          loop 0
        end

      fun coordsEqual (a : int vector, b : int vector) : bool =
        let
          fun loop i =
            if i >= k then true
            else if Vector.sub (a, i) = Vector.sub (b, i) then loop (i + 1)
            else false
        in
          loop 0
        end

      type group_entry = {
        coords : int vector,
        count : int ref,
        accs : meas_acc vector
      }

      val groupsDyn : group_entry DynArray.t = DynArray.new (Int.min (Int.max (nRows div 4, 8), 4096), {
        coords = Vector.fromList [],
        count = ref 0,
        accs = Vector.fromList []
      })
      val bucketTbl : int list IntTable.table =
        IntTable.new (Int.min (Int.max (nRows, 16), 65536))

      fun findOrAddGroup (coords : int vector) : group_entry =
        let
          val h = Word32.toIntX (hashIntVec coords)
          val bucket = case IntTable.find (bucketTbl, h) of SOME b => b | NONE => []
          fun findIn [] = NONE
            | findIn (gid :: rest) =
                let val g = DynArray.sub (groupsDyn, gid)
                in if coordsEqual (#coords g, coords) then SOME g else findIn rest end
        in
          case findIn bucket of
            SOME g => g
          | NONE =>
              let
                val gid = DynArray.length groupsDyn
                val g : group_entry = {
                  coords = coords,
                  count = ref 0,
                  accs = Vector.tabulate (nMeas, fn j => newMeasAcc (Vector.sub (measVec, j)))
                }
              in
                DynArray.push (groupsDyn, g);
                IntTable.insert (bucketTbl, h, gid :: bucket);
                g
              end
        end

      fun scanRows r =
        if r >= nRows then ()
        else
          (case readCoordsRow r of
             NONE => ()
           | SOME coords =>
               let
                 val g = findOrAddGroup coords
                 val () = #count g := !(#count g) + 1
                 fun stepM j =
                   if j >= nMeas then ()
                   else
                     (stepMeasAcc (Vector.sub (#accs g, j),
                                   Vector.sub (numReaders, j),
                                   r,
                                   #precision (Vector.sub (measVec, j)));
                      stepM (j + 1))
               in
                 stepM 0
               end;
           scanRows (r + 1))
      val () = scanRows 0

      val nGroups = DynArray.length groupsDyn

      fun cmpCoords (a : int vector, b : int vector) : order =
        let
          fun loop i =
            if i >= k then EQUAL
            else
              case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                EQUAL => loop (i + 1)
              | ord => ord
        in
          loop 0
        end

      val sortedGroups : group_entry vector =
        let
          val arr = Array.tabulate (nGroups, fn i => DynArray.sub (groupsDyn, i))
          val () = ArraySort.sort (fn (g1, g2) => cmpCoords (#coords g1, #coords g2)) arr
        in
          Array.vector arr
        end

      (* Helper to extract final measure_col vectors over `slotCount` slots,
         given mapping from `groupIdx -> slotIdx`. *)
      fun buildMeasureCols (slotCount : int, groupSlots : int vector) : measure_col vector =
        Vector.tabulate (nMeas, fn j =>
          let
            val m = Vector.sub (measVec, j)
            val p = #precision m
            val needBm = ref false
            val bmArr = Word8Array.array (bitmapByteLen slotCount, 0w0)

            fun markValid slotIdx = bitSetArr (bmArr, slotIdx)
            fun markInvalid () = needBm := true

            fun setAllMissing () =
              let
                fun loop i =
                  if i >= nGroups then ()
                  else
                    let
                      val slot = Vector.sub (groupSlots, i)
                      val acc = Vector.sub (#accs (Vector.sub (sortedGroups, i)), j)
                      val valid =
                        case acc of
                          AccSumReal (_, nn) => !nn > 0
                        | AccSumInt64 (_, nn) => !nn > 0
                        | AccSumRat (_, nn) => !nn > 0
                        | AccMinReal (_, s) => !s
                        | AccMinInt64 (_, s) => !s
                        | AccMinRat (_, s) => !s
                        | AccMaxReal (_, s) => !s
                        | AccMaxInt64 (_, s) => !s
                        | AccMaxRat (_, s) => !s
                        | AccAvgReal (_, cr) => !cr > (0 : Int64.int)
                        | AccAvgInt64 (_, cr) => !cr > (0 : Int64.int)
                        | AccAvgRat (_, cr) => !cr > (0 : Int64.int)
                        | _ => true
                    in
                      if valid then markValid slot else markInvalid ();
                      loop (i + 1)
                    end
              in
                loop 0
              end

            val () = setAllMissing ()
            val validBmOpt = if !needBm then SOME (Word8Array.vector bmArr) else NONE

            fun buildReal () : RealVector.vector =
              let
                val arr = RealArray.array (slotCount, 0.0)
                fun loop i =
                  if i >= nGroups then ()
                  else
                    let
                      val slot = Vector.sub (groupSlots, i)
                      val v =
                        case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                          AccSumReal (r, _) => !r
                        | AccCountReal r => !r
                        | AccMinReal (r, _) => !r
                        | AccMaxReal (r, _) => !r
                        | AccDistinct (tbl, _) => Real.fromInt (StringTable.size tbl)
                        | _ => 0.0
                    in
                      RealArray.update (arr, slot, v);
                      loop (i + 1)
                    end
                val () = loop 0
              in
                RealArray.vector arr
              end

            fun buildInt64 () : Int64.int vector =
              let
                val arr = Array.array (slotCount, 0 : Int64.int)
                fun loop i =
                  if i >= nGroups then ()
                  else
                    let
                      val slot = Vector.sub (groupSlots, i)
                      val v =
                        case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                          AccSumInt64 (r, _) => !r
                        | AccCountInt64 r => !r
                        | AccMinInt64 (r, _) => !r
                        | AccMaxInt64 (r, _) => !r
                        | AccDistinct (tbl, _) => Int64.fromInt (StringTable.size tbl)
                        | _ => (0 : Int64.int)
                    in
                      Array.update (arr, slot, v);
                      loop (i + 1)
                    end
                val () = loop 0
              in
                Array.vector arr
              end

            fun buildRat () : Rational.t vector =
              let
                val arr = Array.array (slotCount, Rational.zero)
                fun loop i =
                  if i >= nGroups then ()
                  else
                    let
                      val slot = Vector.sub (groupSlots, i)
                      val v =
                        case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                          AccSumRat (r, _) => !r
                        | AccCountRat r => !r
                        | AccMinRat (r, _) => !r
                        | AccMaxRat (r, _) => !r
                        | AccDistinct (tbl, _) => Rational.fromInt (StringTable.size tbl)
                        | _ => Rational.zero
                    in
                      Array.update (arr, slot, v);
                      loop (i + 1)
                    end
                val () = loop 0
              in
                Array.vector arr
              end

            fun buildNonNulls () : int vector =
              let
                val arr = Array.array (slotCount, 0)
                fun loop i =
                  if i >= nGroups then ()
                  else
                    let
                      val slot = Vector.sub (groupSlots, i)
                      val nn =
                        case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                          AccSumReal (_, cnt) => !cnt
                        | AccSumInt64 (_, cnt) => !cnt
                        | AccSumRat (_, cnt) => !cnt
                        | AccMinReal (_, s) => if !s then 1 else 0
                        | AccMinInt64 (_, s) => if !s then 1 else 0
                        | AccMinRat (_, s) => if !s then 1 else 0
                        | AccMaxReal (_, s) => if !s then 1 else 0
                        | AccMaxInt64 (_, s) => if !s then 1 else 0
                        | AccMaxRat (_, s) => if !s then 1 else 0
                        | AccCountReal _ => 1
                        | AccCountInt64 _ => 1
                        | AccCountRat _ => 1
                        | AccDistinct _ => 1
                        | _ => 0
                    in
                      Array.update (arr, slot, nn);
                      loop (i + 1)
                    end
                val () = loop 0
              in
                Array.vector arr
              end

            val payload =
              case #aggKind m of
                CubeSchema.AggAvg =>
                  let
                    val cntArr = Array.array (slotCount, 0 : Int64.int)
                    val sumPv =
                      case p of
                        CubeSchema.PrecReal =>
                          let
                            val sArr = RealArray.array (slotCount, 0.0)
                            fun loop i =
                              if i >= nGroups then ()
                              else
                                let
                                  val slot = Vector.sub (groupSlots, i)
                                in
                                  case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                                    AccAvgReal (sr, cr) =>
                                      (RealArray.update (sArr, slot, !sr);
                                       Array.update (cntArr, slot, !cr))
                                  | _ => ();
                                  loop (i + 1)
                                end
                            val () = loop 0
                          in
                            PVReal (RealArray.vector sArr)
                          end
                      | CubeSchema.PrecInt64 =>
                          let
                            val sArr = Array.array (slotCount, 0 : Int64.int)
                            fun loop i =
                              if i >= nGroups then ()
                              else
                                let
                                  val slot = Vector.sub (groupSlots, i)
                                in
                                  case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                                    AccAvgInt64 (sr, cr) =>
                                      (Array.update (sArr, slot, !sr);
                                       Array.update (cntArr, slot, !cr))
                                  | _ => ();
                                  loop (i + 1)
                                end
                            val () = loop 0
                          in
                            PVInt64 (Array.vector sArr)
                          end
                      | CubeSchema.PrecRational =>
                          let
                            val sArr = Array.array (slotCount, Rational.zero)
                            fun loop i =
                              if i >= nGroups then ()
                              else
                                let
                                  val slot = Vector.sub (groupSlots, i)
                                in
                                  case Vector.sub (#accs (Vector.sub (sortedGroups, i)), j) of
                                    AccAvgRat (sr, cr) =>
                                      (Array.update (sArr, slot, !sr);
                                       Array.update (cntArr, slot, !cr))
                                  | _ => ();
                                  loop (i + 1)
                                end
                            val () = loop 0
                          in
                            PVRational (Array.vector sArr)
                          end
                  in
                    PayAvg {sum = sumPv, count = Array.vector cntArr}
                  end
              | _ =>
                  PaySingle {
                    values =
                      (case p of
                         CubeSchema.PrecReal => PVReal (buildReal ())
                       | CubeSchema.PrecInt64 => PVInt64 (buildInt64 ())
                       | CubeSchema.PrecRational => PVRational (buildRat ())),
                    nonNulls = buildNonNulls ()
                  }
          in
            {def = m, payload = payload, validBm = validBmOpt}
          end)

      (* Decide DenseTile vs SparseCsr *)
      val uniqPerDim : int vector vector =
        Vector.tabulate (k, fn d =>
          let
            val raw = Vector.tabulate (nGroups, fn g =>
              Vector.sub (#coords (Vector.sub (sortedGroups, g)), d))
          in
            VectorSort.sortUnique Int.compare raw
          end)

      val totalProdInf : IntInf.int =
        if nGroups = 0 then 0
        else
          Vector.foldl (fn (u, acc) =>
            IntInf.* (acc, IntInf.fromInt (Vector.length u))) 1 uniqPerDim

      val estMeasBytesPerSlot : IntInf.int =
        Vector.foldl (fn (m : CubeSchema.measure_def, acc) =>
          let
            val valSz =
              case #precision m of
                CubeSchema.PrecRational => 32
              | _ => 8
          in
            IntInf.+ (acc, IntInf.fromInt (valSz + 8))
          end) (IntInf.fromInt 8) measVec

      val denseWants : bool =
        nGroups > 0
        andalso totalProdInf > 0
        andalso totalProdInf <= IntInf.fromInt maxDenseCells
        andalso
          let
            val pReal = Real.fromLargeInt totalProdInf
            val rReal = Real.fromInt nGroups
          in
            rReal / pReal >= denseThreshold
          end

      (* Pre-allocation budget guard so oversized DenseTile or SparseCsr rejects before allocating *)
      val () =
        case maxBytesOpt of
          NONE => ()
        | SOME maxB =>
            let
              val estDenseInf = IntInf.+ (IntInf.fromInt 128, IntInf.* (totalProdInf, estMeasBytesPerSlot))
              val estSparseInf =
                IntInf.+ (IntInf.fromInt 128,
                          IntInf.* (IntInf.fromInt nGroups,
                                    IntInf.+ (IntInf.fromInt (k * 8 + 24), estMeasBytesPerSlot)))
              val maxBInf = IntInf.fromInt (Int.max (0, maxB))
            in
              if denseWants andalso IntInf.> (estDenseInf, maxBInf) andalso IntInf.> (estSparseInf, maxBInf) then
                raise MolapError ("materializeCuboid: adding cuboid " ^ idToString normId
                                  ^ " exceeds budgetBytes " ^ Int.toString maxB)
              else if not denseWants andalso IntInf.> (estSparseInf, maxBInf) then
                raise MolapError ("materializeCuboid: adding cuboid " ^ idToString normId
                                  ^ " exceeds budgetBytes " ^ Int.toString maxB)
              else ()
            end

      val useDense : bool =
        denseWants
        andalso
          (case maxBytesOpt of
             NONE => true
           | SOME maxB =>
               let val estDenseInf = IntInf.+ (IntInf.fromInt 128, IntInf.* (totalProdInf, estMeasBytesPerSlot))
               in IntInf.<= (estDenseInf, IntInf.fromInt (Int.max (0, maxB))) end)
    in
      if useDense then
        let
          val totalCells = IntInf.toInt totalProdInf
          val axes = Vector.map buildDimAxis uniqPerDim
          val stridesArr = Array.array (k, 1)
          val () =
            let
              fun loop (i, stride) =
                if i < 0 then ()
                else
                  (Array.update (stridesArr, i, stride);
                   loop (i - 1, stride * Vector.length (#uniqIds (Vector.sub (axes, i)))))
            in
              loop (k - 1, 1)
            end
          val strides = Array.vector stridesArr

          fun flatIdxOf (coords : int vector) : int =
            let
              fun loop (i, acc) =
                if i >= k then acc
                else
                  let
                    val dIdx = lookupCoord (#map (Vector.sub (axes, i)), Vector.sub (coords, i))
                  in
                    loop (i + 1, acc + dIdx * Vector.sub (strides, i))
                  end
            in
              loop (0, 0)
            end

          val groupSlots = Vector.tabulate (nGroups, fn i =>
            flatIdxOf (#coords (Vector.sub (sortedGroups, i))))
          val presentArr = Word8Array.array (bitmapByteLen totalCells, 0w0)
          val cellCountsArr = Array.array (totalCells, 0)
          val () =
            let
              fun loop i =
                if i >= nGroups then ()
                else
                  let
                    val slot = Vector.sub (groupSlots, i)
                  in
                    bitSetArr (presentArr, slot);
                    Array.update (cellCountsArr, slot, !(#count (Vector.sub (sortedGroups, i))));
                    loop (i + 1)
                  end
            in
              loop 0
            end
          val present = Word8Array.vector presentArr
          val cellCounts = Array.vector cellCountsArr
          val measCols = buildMeasureCols (totalCells, groupSlots)
          val memBytes = computeDenseBytes (axes, totalCells, present, measCols)
        in
          {
            id = normId,
            measureGroup = measureGroup,
            rowCount = nGroups,
            memoryBytes = memBytes,
            layout = DenseTile,
            hits = ref 0,
            refreshes = 0,
            measIndex = measIndex,
            body = BodyDense {
              axes = axes,
              strides = strides,
              totalCells = totalCells,
              occupied = nGroups,
              present = present,
              cellCounts = cellCounts,
              measures = measCols
            }
          }
        end
      else
        let
          val dimCols =
            Vector.tabulate (k, fn d =>
              Vector.tabulate (nGroups, fn i =>
                Vector.sub (#coords (Vector.sub (sortedGroups, i)), d)))
          val (hashMask, hashSlots) = buildHashDirectory (dimCols, nGroups)
          val cellCounts =
            Vector.tabulate (nGroups, fn i => !(#count (Vector.sub (sortedGroups, i))))
          val groupSlots = Vector.tabulate (nGroups, fn i => i)
          val measCols = buildMeasureCols (nGroups, groupSlots)
          val memBytes = computeSparseBytes (dimCols, nGroups, hashSlots, measCols)
        in
          {
            id = normId,
            measureGroup = measureGroup,
            rowCount = nGroups,
            memoryBytes = memBytes,
            layout = SparseCsr,
            hits = ref 0,
            refreshes = 0,
            measIndex = measIndex,
            body = BodySparse {
              dimCols = dimCols,
              rowCount = nGroups,
              hashMask = hashMask,
              hashSlots = hashSlots,
              cellCounts = cellCounts,
              measures = measCols
            }
          }
        end
    end)
    handle General.Overflow => raise MolapError "Numeric overflow while materializing cuboid"

  fun materializeCuboid spec : cuboid =
    materializeCuboidWithBudget NONE spec

  (* ---- Probing & Rollup ---- *)

  fun resolveMeasureIdx (c : cuboid, measureName : string) : int =
    case StringMap.find (#measIndex c, lowerAscii measureName) of
      SOME idx => idx
    | NONE => raise MolapError ("Measure '" ^ measureName ^ "' not found in cuboid " ^ idToString (#id c))

  fun probe (c : cuboid, coords : int list, measureName : string) : CubeVal.cell_val =
    let
      val k = List.length (#id c)
      val () =
        if List.length coords <> k then
          raise MolapError ("probe: expected " ^ Int.toString k ^ " coordinates for cuboid "
                            ^ idToString (#id c) ^ ", got " ^ Int.toString (List.length coords))
        else ()
      val mIdx = resolveMeasureIdx (c, measureName)
    in
      case #body c of
        BodyDense db =>
          let
            val axes = #axes db
            val strides = #strides db
            fun findFlat ([], _, acc) = acc
              | findFlat (x :: xs, i, acc) =
                  let
                    val dIdx = lookupCoord (#map (Vector.sub (axes, i)), x)
                  in
                    if dIdx < 0 then ~1
                    else findFlat (xs, i + 1, acc + dIdx * Vector.sub (strides, i))
                  end
            val slot = findFlat (coords, 0, 0)
          in
            if slot < 0 then CubeVal.Empty
            else if not (bitGet (#present db, slot)) then CubeVal.Empty
            else readMeasureAt (Vector.sub (#measures db, mIdx), slot)
          end
      | BodySparse sb =>
          if #rowCount sb = 0 then CubeVal.Empty
          else
            let
              val dimCols = #dimCols sb
              val hashSlots = #hashSlots sb
              val hashMask = #hashMask sb
              fun matches (r : int, xs : int list, i : int) : bool =
                case xs of
                  [] => true
                | x :: rest =>
                    Vector.sub (Vector.sub (dimCols, i), r) = x
                    andalso matches (r, rest, i + 1)
              val h = hashIntList coords
              val start = Word.toInt (Word.andb (Word.fromLarge (Word32.toLarge h), hashMask))
              fun probeLoop s =
                let val r = Vector.sub (hashSlots, s)
                in
                  if r < 0 then CubeVal.Empty
                  else if matches (r, coords, 0) then
                    readMeasureAt (Vector.sub (#measures sb, mIdx), r)
                  else
                    probeLoop (Word.toInt (Word.andb (Word.fromInt (s + 1), hashMask)))
                end
            in
              probeLoop start
            end
    end

  (* Aggregate accumulator for rollupFrom *)
  datatype roll_acc =
      RASumReal of real ref * bool ref
    | RASumInt64 of Int64.int ref * bool ref
    | RASumRat of Rational.t ref * bool ref
    | RAMinReal of real ref * bool ref
    | RAMinInt64 of Int64.int ref * bool ref
    | RAMinRat of Rational.t ref * bool ref
    | RAMaxReal of real ref * bool ref
    | RAMaxInt64 of Int64.int ref * bool ref
    | RAMaxRat of Rational.t ref * bool ref
    | RAAvgReal of real ref * Int64.int ref
    | RAAvgInt64 of Int64.int ref * Int64.int ref
    | RAAvgRat of Rational.t ref * Int64.int ref
    | RADistinct of CubeVal.cell_val option ref * int ref

  fun newRollAcc (m : CubeSchema.measure_def) : roll_acc =
    let val p = #precision m
    in
      case #aggKind m of
        CubeSchema.AggMin =>
          (case p of
             CubeSchema.PrecReal => RAMinReal (ref 0.0, ref false)
           | CubeSchema.PrecInt64 => RAMinInt64 (ref (0 : Int64.int), ref false)
           | CubeSchema.PrecRational => RAMinRat (ref Rational.zero, ref false))
      | CubeSchema.AggMax =>
          (case p of
             CubeSchema.PrecReal => RAMaxReal (ref 0.0, ref false)
           | CubeSchema.PrecInt64 => RAMaxInt64 (ref (0 : Int64.int), ref false)
           | CubeSchema.PrecRational => RAMaxRat (ref Rational.zero, ref false))
      | CubeSchema.AggAvg =>
          (case p of
             CubeSchema.PrecReal => RAAvgReal (ref 0.0, ref (0 : Int64.int))
           | CubeSchema.PrecInt64 => RAAvgInt64 (ref (0 : Int64.int), ref (0 : Int64.int))
           | CubeSchema.PrecRational => RAAvgRat (ref Rational.zero, ref (0 : Int64.int)))
      | CubeSchema.AggDistinctCount =>
          RADistinct (ref NONE, ref 0)
      | _ =>
          (case p of
             CubeSchema.PrecReal => RASumReal (ref 0.0, ref false)
           | CubeSchema.PrecInt64 => RASumInt64 (ref (0 : Int64.int), ref false)
           | CubeSchema.PrecRational => RASumRat (ref Rational.zero, ref false))
    end

  fun stepRollAcc (racc : roll_acc, mc : measure_col, slot : int) : unit =
    let
      val valid =
        case #validBm mc of
          NONE => true
        | SOME bm => bitGet (bm, slot)
    in
      if not valid then ()
      else
        case (racc, #payload mc) of
          (RASumReal (r, seen), PaySingle {values = PVReal v, ...}) =>
            (r := !r + RealVector.sub (v, slot); seen := true)
        | (RASumInt64 (r, seen), PaySingle {values = PVInt64 v, ...}) =>
            (r := Int64.+ (!r, Vector.sub (v, slot)); seen := true)
        | (RASumRat (r, seen), PaySingle {values = PVRational v, ...}) =>
            (r := Rational.+ (!r, Vector.sub (v, slot)); seen := true)
        | (RAMinReal (r, seen), PaySingle {values = PVReal v, ...}) =>
            let val x = RealVector.sub (v, slot)
            in if not (!seen) orelse realTotalLess (x, !r) then (r := x; seen := true) else () end
        | (RAMinInt64 (r, seen), PaySingle {values = PVInt64 v, ...}) =>
            let val x = Vector.sub (v, slot)
            in if not (!seen) orelse Int64.< (x, !r) then (r := x; seen := true) else () end
        | (RAMinRat (r, seen), PaySingle {values = PVRational v, ...}) =>
            let val x = Vector.sub (v, slot)
            in if not (!seen) orelse Rational.< (x, !r) then (r := x; seen := true) else () end
        | (RAMaxReal (r, seen), PaySingle {values = PVReal v, ...}) =>
            let val x = RealVector.sub (v, slot)
            in if not (!seen) orelse realTotalGreater (x, !r) then (r := x; seen := true) else () end
        | (RAMaxInt64 (r, seen), PaySingle {values = PVInt64 v, ...}) =>
            let val x = Vector.sub (v, slot)
            in if not (!seen) orelse Int64.> (x, !r) then (r := x; seen := true) else () end
        | (RAMaxRat (r, seen), PaySingle {values = PVRational v, ...}) =>
            let val x = Vector.sub (v, slot)
            in if not (!seen) orelse Rational.> (x, !r) then (r := x; seen := true) else () end
        | (RAAvgReal (sr, cr), PayAvg {sum = PVReal sv, count = cv}) =>
            let val c = Vector.sub (cv, slot)
            in if c > (0 : Int64.int) then (sr := !sr + RealVector.sub (sv, slot); cr := Int64.+ (!cr, c)) else () end
        | (RAAvgInt64 (sr, cr), PayAvg {sum = PVInt64 sv, count = cv}) =>
            let val c = Vector.sub (cv, slot)
            in if c > (0 : Int64.int) then (sr := Int64.+ (!sr, Vector.sub (sv, slot)); cr := Int64.+ (!cr, c)) else () end
        | (RAAvgRat (sr, cr), PayAvg {sum = PVRational sv, count = cv}) =>
            let val c = Vector.sub (cv, slot)
            in if c > (0 : Int64.int) then (sr := Rational.+ (!sr, Vector.sub (sv, slot)); cr := Int64.+ (!cr, c)) else () end
        | (RADistinct (vRef, cntRef), _) =>
            (cntRef := !cntRef + 1;
             if !cntRef = 1 then vRef := SOME (readMeasureAt (mc, slot))
             else raise MolapError "Cannot roll up non-additive AggDistinctCount across multiple cells")
        | _ => ()
    end

  fun finishRollAcc (racc : roll_acc) : CubeVal.cell_val =
    case racc of
      RASumReal (r, seen) => if !seen then CubeVal.VReal (!r) else CubeVal.Empty
    | RASumInt64 (r, seen) => if !seen then CubeVal.VInt64 (!r) else CubeVal.Empty
    | RASumRat (r, seen) => if !seen then CubeVal.VRational (!r) else CubeVal.Empty
    | RAMinReal (r, seen) => if !seen then CubeVal.VReal (!r) else CubeVal.Empty
    | RAMinInt64 (r, seen) => if !seen then CubeVal.VInt64 (!r) else CubeVal.Empty
    | RAMinRat (r, seen) => if !seen then CubeVal.VRational (!r) else CubeVal.Empty
    | RAMaxReal (r, seen) => if !seen then CubeVal.VReal (!r) else CubeVal.Empty
    | RAMaxInt64 (r, seen) => if !seen then CubeVal.VInt64 (!r) else CubeVal.Empty
    | RAMaxRat (r, seen) => if !seen then CubeVal.VRational (!r) else CubeVal.Empty
    | RAAvgReal (sr, cr) =>
        if !cr <= (0 : Int64.int) then CubeVal.Empty
        else CubeVal.VReal (!sr / Real.fromLargeInt (Int64.toLarge (!cr)))
    | RAAvgInt64 (sr, cr) =>
        if !cr <= (0 : Int64.int) then CubeVal.Empty
        else CubeVal.VRational (Rational.make (Int64.toLarge (!sr), Int64.toLarge (!cr)))
    | RAAvgRat (sr, cr) =>
        if !cr <= (0 : Int64.int) then CubeVal.Empty
        else CubeVal.VRational (Rational./ (!sr, Rational.fromIntInf (Int64.toLarge (!cr))))
    | RADistinct (vRef, cntRef) =>
        if !cntRef = 0 then CubeVal.Empty
        else Option.valOf (!vRef)

  fun intersectSortedVecs (a : int vector, b : int vector) : int vector =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val out = DynArray.new (Int.min (na, nb), 0)
      fun loop (i, j) =
        if i >= na orelse j >= nb then ()
        else
          let
            val xa = Vector.sub (a, i)
            val xb = Vector.sub (b, j)
          in
            if xa < xb then loop (i + 1, j)
            else if xa > xb then loop (i, j + 1)
            else (DynArray.push (out, xa); loop (i + 1, j + 1))
          end
      val () = loop (0, 0)
    in
      DynArray.toVector out
    end

  fun rollupFrom (c : cuboid, targetCoords : (int * int list) list, measureName : string) : CubeVal.cell_val =
    let
      val k = List.length (#id c)
      val mIdx = resolveMeasureIdx (c, measureName)
      val mc =
        case #body c of
          BodyDense db => Vector.sub (#measures db, mIdx)
        | BodySparse sb => Vector.sub (#measures sb, mIdx)
      val racc = newRollAcc (#def mc)

      val filterArr : int vector option array = Array.array (k, NONE)
      val () =
        List.app (fn (dimIdx, allowed) =>
          if dimIdx < 0 orelse dimIdx >= k then
            raise MolapError ("rollupFrom: dimIdx " ^ Int.toString dimIdx
                              ^ " out of range for cuboid " ^ idToString (#id c))
          else
            let
              val sorted = VectorSort.sortUnique Int.compare (Vector.fromList allowed)
            in
              case Array.sub (filterArr, dimIdx) of
                NONE => Array.update (filterArr, dimIdx, SOME sorted)
              | SOME prev => Array.update (filterArr, dimIdx, SOME (intersectSortedVecs (prev, sorted)))
            end) targetCoords

      fun hasEmptyFilter i =
        if i >= k then false
        else
          case Array.sub (filterArr, i) of
            SOME v => if Vector.length v = 0 then true else hasEmptyFilter (i + 1)
          | NONE => hasEmptyFilter (i + 1)
    in
      if hasEmptyFilter 0 then CubeVal.Empty
      else
        case #body c of
          BodyDense db =>
            let
              val axes = #axes db
              val strides = #strides db
              val present = #present db

              val denseAllowed : int vector option vector =
                Vector.tabulate (k, fn i =>
                  case Array.sub (filterArr, i) of
                    NONE => NONE
                  | SOME ids =>
                      let
                        val m = #map (Vector.sub (axes, i))
                        val dyn = DynArray.new (Vector.length ids, 0)
                        fun mapLoop j =
                          if j >= Vector.length ids then ()
                          else
                            let val dIdx = lookupCoord (m, Vector.sub (ids, j))
                            in
                              if dIdx >= 0 then DynArray.push (dyn, dIdx) else ();
                              mapLoop (j + 1)
                            end
                        val () = mapLoop 0
                      in
                        SOME (DynArray.toVector dyn)
                      end)

              val anyEmptyDense =
                Vector.exists (fn SOME v => Vector.length v = 0 | NONE => false) denseAllowed

              fun odom (d : int, flatAcc : int) : unit =
                if d >= k then
                  if bitGet (present, flatAcc) then stepRollAcc (racc, mc, flatAcc)
                  else ()
                else
                  let
                    val st = Vector.sub (strides, d)
                  in
                    case Vector.sub (denseAllowed, d) of
                      NONE =>
                        let
                          val cLen = Vector.length (#uniqIds (Vector.sub (axes, d)))
                          fun loop j =
                            if j >= cLen then ()
                            else (odom (d + 1, flatAcc + j * st); loop (j + 1))
                        in
                          loop 0
                        end
                    | SOME dIdxs =>
                        let
                          val nD = Vector.length dIdxs
                          fun loop j =
                            if j >= nD then ()
                            else (odom (d + 1, flatAcc + Vector.sub (dIdxs, j) * st); loop (j + 1))
                        in
                          loop 0
                        end
                  end
            in
              if anyEmptyDense then CubeVal.Empty
              else (odom (0, 0); finishRollAcc racc)
            end
        | BodySparse sb =>
            let
              val rowCount = #rowCount sb
              val dimCols = #dimCols sb
            in
              if rowCount = 0 then CubeVal.Empty
              else if k = 0 then
                (stepRollAcc (racc, mc, 0); finishRollAcc racc)
              else
                let
                  datatype pred =
                      PEq of int * int * int vector
                    | PVec of int * int vector * int vector

                  val preds : pred list =
                    let
                      fun collect i acc =
                        if i >= k then List.rev acc
                        else
                          case Array.sub (filterArr, i) of
                            NONE => collect (i + 1) acc
                          | SOME v =>
                              if i = 0 then collect (i + 1) acc
                              else if Vector.length v = 1 then
                                collect (i + 1) (PEq (Vector.sub (v, 0), i, Vector.sub (dimCols, i)) :: acc)
                              else
                                collect (i + 1) (PVec (i, v, Vector.sub (dimCols, i)) :: acc)
                    in
                      collect 0 []
                    end

                  fun rowMatches r =
                    let
                      fun check [] = true
                        | check (PEq (target, _, col) :: rest) =
                            Vector.sub (col, r) = target andalso check rest
                        | check (PVec (_, allowed, col) :: rest) =
                            Option.isSome (BinarySearch.find Int.compare (allowed, Vector.sub (col, r)))
                            andalso check rest
                    in
                      check preds
                    end

                  fun scanRange (lo, hi) =
                    if lo >= hi then ()
                    else
                      (if rowMatches lo then stepRollAcc (racc, mc, lo) else ();
                       scanRange (lo + 1, hi))
                in
                  case Array.sub (filterArr, 0) of
                    NONE => scanRange (0, rowCount)
                  | SOME allowed0 =>
                      let
                        val col0 = Vector.sub (dimCols, 0)
                        val nA = Vector.length allowed0
                        fun loop j =
                          if j >= nA then ()
                          else
                            let
                              val key = Vector.sub (allowed0, j)
                              val lo = BinarySearch.lowerBound Int.compare (col0, key)
                              val hi = BinarySearch.upperBound Int.compare (col0, key)
                            in
                              scanRange (lo, hi);
                              loop (j + 1)
                            end
                      in
                        loop 0
                      end;
                  finishRollAcc racc
                end
            end
    end

  (* ---- Harinarayan-Rajaraman-Ullman (1996) Greedy Lattice Advisor ---- *)

  type hru_plan = {
    selected : cuboid_id list,
    estimatedBytes : int,
    estimatedSpeedup : real,
    latticeNodes : int
  }

  val hugeCardRatioInf : IntInf.int = IntInf.pow (IntInf.fromInt 10, 12)

  (* Cardenas / Yao expected occupied cell count:
     min(N, P, ceil(P * (1 - (1 - 1/P)^N))) computed with IntInf product guard
     and numerically stable cancellation-free Taylor series near x = 0. *)
  fun estimateRows (baseFactRows : int, prodCardInf : IntInf.int) : int =
    if baseFactRows <= 0 orelse IntInf.<= (prodCardInf, IntInf.fromInt 0) then 0
    else if IntInf.<= (prodCardInf, IntInf.fromInt 1) then 1
    else
      let
        val nInf = IntInf.fromInt baseFactRows
        val hugeThresh = IntInf.* (nInf, hugeCardRatioInf)
      in
        if IntInf.>= (prodCardInf, hugeThresh) then baseFactRows
        else
          let
            val nReal = Real.fromInt baseFactRows
            val pCard = Real.fromLargeInt prodCardInf
            val p = 1.0 / pCard
            val log1mP =
              if p < 1.0e~4 then
                ~(p + p * p * 0.5 + p * p * p / 3.0 + p * p * p * p * 0.25)
              else
                Math.ln (1.0 - p)
            val x = ~(nReal * log1mP)
            val est =
              if x < 1.0e~5 then
                let
                  val px =
                    if p < 1.0e~4 then
                      nReal * (1.0 + p * 0.5 + p * p / 3.0 + p * p * p * 0.25)
                    else
                      pCard * x
                in
                  px * (1.0 - x * 0.5 + x * x / 6.0 - x * x * x / 24.0)
                end
              else if x > 700.0 then
                pCard
              else
                pCard * (1.0 - Math.exp (~x))
            val cap = IntInf.toInt (IntInf.min (nInf, prodCardInf))
          in
            if est >= Real.fromInt cap then cap
            else Int.max (1, Real.ceil est)
          end
      end

  structure IdOrd =
  struct
    type ord_key = cuboid_id
    val compare = compareId
  end
  structure IdSet = OrdSetFn (IdOrd)
  structure IdMap = OrdMapFn (IdOrd)

  fun adviseHru {
    dims : (string * int list) list,
    baseFactRows : int,
    bytesPerCell : int,
    budgetBytes : int,
    maxCuboids : int,
    workload : cuboid_id list option
  } : hru_plan =
    let
      val effBytesPerCell = Int.max (1, bytesPerCell)
      val normWorkload =
        Option.map (List.map normalizeId) workload
      val workloadUsesDepth0 =
        case normWorkload of
          NONE => false
        | SOME ws =>
            List.exists (fn cid =>
              List.exists (fn (_, l) => l = 0) cid) ws

      (* Sort dimensions case-insensitively by roleName *)
      val sortedDims =
        ListSort.sort (fn ((a, _), (b, _)) => String.compare (lowerAscii a, lowerAscii b)) dims

      fun mapiOffset (_, [], acc) = List.rev acc
        | mapiOffset (start, c :: cs, acc) = mapiOffset (start + 1, cs, (SOME start, Int.max (1, c)) :: acc)

      (* Build (levelDepthOpt, card) options per dim.
         Depth NONE = [All] (omitted from cuboid_id, card = 1). *)
      val dimOptions : (string * (int option * int) list) list =
        List.map (fn (dName, cards) =>
          let
            val opts =
              case cards of
                [] => [(NONE, 1)]
              | c0 :: rest =>
                  if c0 <= 1 then
                    (NONE, 1) :: mapiOffset (1, rest, [])
                  else if workloadUsesDepth0 then
                    (NONE, 1) :: mapiOffset (0, cards, [])
                  else
                    (NONE, 1) :: mapiOffset (1, cards, [])
          in
            (dName, opts)
          end) sortedDims

      val totalFullInf : IntInf.int =
        List.foldl (fn ((_, opts), acc) =>
          IntInf.* (acc, IntInf.fromInt (List.length opts))) (IntInf.fromInt 1) dimOptions

      fun cardOfCuboidInf (cid : cuboid_id) : IntInf.int =
        let
          fun findCard (d, l) =
            let val dl = lowerAscii d
            in
              case List.find (fn (dn, _) => lowerAscii dn = dl) dimOptions of
                NONE => IntInf.fromInt 1
              | SOME (_, opts) =>
                  case List.find (fn (SOME dlv, _) => dlv = l | (NONE, _) => false) opts of
                    SOME (_, c) => IntInf.fromInt c
                  | NONE =>
                      (* Fallback: last option *)
                      (case List.rev opts of
                         (_, c) :: _ => IntInf.fromInt c
                       | [] => IntInf.fromInt 1)
            end
        in
          List.foldl (fn (dl, acc) => IntInf.* (acc, findCard dl)) (IntInf.fromInt 1) cid
        end

      val candidates : cuboid_id list =
        if totalFullInf <= IntInf.fromInt maxLatticeExact then
          let
            fun gen [] = [[]]
              | gen ((dName, opts) :: rest) =
                  let val tails = gen rest
                  in
                    List.concat (List.map (fn (lOpt, _) =>
                      case lOpt of
                        NONE => tails
                      | SOME l => List.map (fn t => (dName, l) :: t) tails) opts)
                  end
            val all = gen dimOptions
          in
            IdSet.toList (IdSet.fromList all)
          end
        else
          let
            val setRef = ref IdSet.empty
            fun addCand cid =
              if IdSet.size (!setRef) >= maxLatticeExact then ()
              else setRef := IdSet.add (!setRef, normalizeId cid)
            val () = addCand []
            (* Finest cuboid *)
            val finest =
              List.mapPartial (fn (dName, opts) =>
                case List.rev opts of
                  (SOME l, _) :: _ => SOME (dName, l)
                | _ => NONE) dimOptions
            val () = addCand finest
            (* Workload nodes *)
            val () =
              case normWorkload of
                NONE => ()
              | SOME ws => List.app addCand ws
            (* Stratified uniform depth slices *)
            val maxDepths =
              List.foldl (fn ((_, opts), mx) => Int.max (mx, List.length opts - 1)) 0 dimOptions
            val () =
              let
                fun addSlice d =
                  if d > maxDepths then ()
                  else
                    let
                      val cid =
                        List.mapPartial (fn (dName, opts) =>
                          let
                            val nonAll = List.mapPartial (fn (SOME l, _) => SOME l | _ => NONE) opts
                          in
                            if List.null nonAll then NONE
                            else if d <= List.length nonAll then SOME (dName, List.nth (nonAll, d - 1))
                            else SOME (dName, List.last nonAll)
                          end) dimOptions
                    in
                      addCand cid;
                      addSlice (d + 1)
                    end
              in
                addSlice 1
              end
            (* 1-dim cuboids *)
            val () =
              List.app (fn (dName, opts) =>
                List.app (fn (lOpt, _) =>
                  case lOpt of
                    NONE => ()
                  | SOME l => addCand [(dName, l)]) opts) dimOptions
            (* 2-dim cuboids *)
            val optVec = Vector.fromList dimOptions
            val nDims = Vector.length optVec
            val () =
              let
                fun loopI i =
                  if i >= nDims orelse IdSet.size (!setRef) >= maxLatticeExact then ()
                  else
                    let
                      val (d1, opts1) = Vector.sub (optVec, i)
                      fun loopJ j =
                        if j >= nDims orelse IdSet.size (!setRef) >= maxLatticeExact then ()
                        else
                          let val (d2, opts2) = Vector.sub (optVec, j)
                          in
                            List.app (fn (l1Opt, _) =>
                              case l1Opt of
                                NONE => ()
                              | SOME l1 =>
                                  List.app (fn (l2Opt, _) =>
                                    case l2Opt of
                                      NONE => ()
                                    | SOME l2 => addCand [(d1, l1), (d2, l2)]) opts2) opts1;
                            loopJ (j + 1)
                          end
                    in
                      loopJ (i + 1);
                      loopI (i + 1)
                    end
              in
                loopI 0
              end
            (* 3-dim cuboids using finest/coarsest levels to fill up to budget *)
            val () =
              let
                fun pickReps opts =
                  let
                    val nonAll = List.mapPartial (fn (SOME l, _) => SOME l | _ => NONE) opts
                  in
                    case nonAll of
                      [] => []
                    | [x] => [x]
                    | x :: _ => [x, List.last nonAll]
                  end
                fun loopI i =
                  if i >= nDims orelse IdSet.size (!setRef) >= maxLatticeExact then ()
                  else
                    let
                      val (d1, opts1) = Vector.sub (optVec, i)
                      val r1 = pickReps opts1
                      fun loopJ j =
                        if j >= nDims orelse IdSet.size (!setRef) >= maxLatticeExact then ()
                        else
                          let
                            val (d2, opts2) = Vector.sub (optVec, j)
                            val r2 = pickReps opts2
                            fun loopK k =
                              if k >= nDims orelse IdSet.size (!setRef) >= maxLatticeExact then ()
                              else
                                let
                                  val (d3, opts3) = Vector.sub (optVec, k)
                                  val r3 = pickReps opts3
                                in
                                  List.app (fn l1 =>
                                    List.app (fn l2 =>
                                      List.app (fn l3 =>
                                        addCand [(d1, l1), (d2, l2), (d3, l3)]) r3) r2) r1;
                                  loopK (k + 1)
                                end
                          in
                            loopK (j + 1);
                            loopJ (j + 1)
                          end
                    in
                      loopJ (i + 1);
                      loopI (i + 1)
                    end
              in
                loopI 0
              end
          in
            IdSet.toList (!setRef)
          end

      val nCands = List.length candidates
      val candVec = Vector.fromList candidates
      val budgetInf = IntInf.fromInt (Int.max (0, budgetBytes))
      val effBpcInf = IntInf.fromInt effBytesPerCell
      val candRows : int vector =
        Vector.map (fn cid => estimateRows (baseFactRows, cardOfCuboidInf cid)) candVec
      val candBytes : IntInf.int vector =
        Vector.map (fn r => IntInf.* (IntInf.fromInt r, effBpcInf)) candRows

      (* Build weighted workload list over indices or normalized cuboids *)
      val workloadItems : (cuboid_id * int) list =
        case normWorkload of
          NONE => List.tabulate (nCands, fn i => (Vector.sub (candVec, i), 1))
        | SOME ws =>
            let
              val m = List.foldl (fn (cid, acc) =>
                IdMap.insertWith (op +) (acc, cid, 1)) IdMap.empty ws
            in
              IdMap.toList m
            end

      val wVec = Vector.fromList workloadItems
      val nW = Vector.length wVec
      val curCost : int array = Array.array (nW, Int.max (0, baseFactRows))
      val selectedArr : bool array = Array.array (nCands, false)

      val initTotalCost : real =
        Vector.foldl (fn ((_, w), acc) =>
          acc + Real.fromInt (Int.max (0, baseFactRows)) * Real.fromInt w) 0.0 wVec

      fun greedyLoop (selRev : cuboid_id list, usedBytes : IntInf.int, countSel : int) : cuboid_id list * IntInf.int =
        if countSel >= maxCuboids orelse IntInf.>= (usedBytes, budgetInf) orelse baseFactRows <= 0 then
          (List.rev selRev, usedBytes)
        else
          let
            val remBudget = IntInf.- (budgetInf, usedBytes)
            fun evalCand (i : int, bestOpt : (int * real) option) : (int * real) option =
              if i >= nCands then bestOpt
              else if Array.sub (selectedArr, i) then evalCand (i + 1, bestOpt)
              else
                let
                  val cBytes = Vector.sub (candBytes, i)
                in
                  if IntInf.> (cBytes, remBudget) then evalCand (i + 1, bestOpt)
                  else
                    let
                      val cid = Vector.sub (candVec, i)
                      val cRows = Vector.sub (candRows, i)
                      fun sumBenefit (j, benAcc) =
                        if j >= nW then benAcc
                        else
                          let
                            val (wId, weight) = Vector.sub (wVec, j)
                            val prev = Array.sub (curCost, j)
                          in
                            if prev > cRows andalso coversSorted (cid, wId) then
                              sumBenefit (j + 1, benAcc + Real.fromInt (prev - cRows) * Real.fromInt weight)
                            else
                              sumBenefit (j + 1, benAcc)
                          end
                      val ben = sumBenefit (0, 0.0)
                    in
                      if ben <= 0.0 then evalCand (i + 1, bestOpt)
                      else
                        let
                          val denom = Real.fromLargeInt (IntInf.max (IntInf.fromInt 1, cBytes))
                          val score = ben / denom
                          val better =
                            case bestOpt of
                              NONE => true
                            | SOME (bi, bScore) =>
                                score > bScore
                                orelse (Real.== (score, bScore) andalso
                                        compareId (cid, Vector.sub (candVec, bi)) = LESS)
                        in
                          evalCand (i + 1, if better then SOME (i, score) else bestOpt)
                        end
                    end
                end
          in
            case evalCand (0, NONE) of
              NONE => (List.rev selRev, usedBytes)
            | SOME (bestIdx, _) =>
                let
                  val bestCid = Vector.sub (candVec, bestIdx)
                  val bestRows = Vector.sub (candRows, bestIdx)
                  val bestBytes = Vector.sub (candBytes, bestIdx)
                  fun updateCosts j =
                    if j >= nW then ()
                    else
                      (if Array.sub (curCost, j) > bestRows
                          andalso coversSorted (bestCid, #1 (Vector.sub (wVec, j))) then
                         Array.update (curCost, j, bestRows)
                       else ();
                       updateCosts (j + 1))
                in
                  Array.update (selectedArr, bestIdx, true);
                  updateCosts 0;
                  greedyLoop (bestCid :: selRev, IntInf.+ (usedBytes, bestBytes), countSel + 1)
                end
          end

      val (selected, estBytesInf) = greedyLoop ([], IntInf.fromInt 0, 0)
      val estBytes = IntInf.toInt estBytesInf
      val finalTotalCost : real =
        let
          fun loop (j, acc) =
            if j >= nW then acc
            else
              let val (_, w) = Vector.sub (wVec, j)
              in loop (j + 1, acc + Real.fromInt (Array.sub (curCost, j)) * Real.fromInt w) end
        in
          loop (0, 0.0)
        end
      val speedup =
        if finalTotalCost <= 0.0 orelse initTotalCost <= 0.0 then 1.0
        else Real.max (1.0, initTotalCost / finalTotalCost)
    in
      {
        selected = selected,
        estimatedBytes = estBytes,
        estimatedSpeedup = speedup,
        latticeNodes = nCands
      }
    end

  (* ---- O(|delta|) RelIvm DBSP Incremental Refresh ---- *)

  datatype delta_meas_state =
      DMSumReal of real ref * Int64.int ref
    | DMSumInt64 of Int64.int ref * Int64.int ref
    | DMSumRat of Rational.t ref * Int64.int ref
    | DMCountReal of real ref
    | DMCountInt64 of Int64.int ref
    | DMCountRat of Rational.t ref
    | DMAvgReal of real ref * Int64.int ref
    | DMAvgInt64 of Int64.int ref * Int64.int ref
    | DMAvgRat of Rational.t ref * Int64.int ref
    | DMMinReal of real option ref * real option ref
    | DMMinInt64 of Int64.int option ref * Int64.int option ref
    | DMMinRat of Rational.t option ref * Rational.t option ref
    | DMMaxReal of real option ref * real option ref
    | DMMaxInt64 of Int64.int option ref * Int64.int option ref
    | DMMaxRat of Rational.t option ref * Rational.t option ref

  fun newDeltaMeasState (m : CubeSchema.measure_def) : delta_meas_state =
    let val p = #precision m
    in
      case #aggKind m of
        CubeSchema.AggCount =>
          (case p of
             CubeSchema.PrecReal => DMCountReal (ref 0.0)
           | CubeSchema.PrecInt64 => DMCountInt64 (ref (0 : Int64.int))
           | CubeSchema.PrecRational => DMCountRat (ref Rational.zero))
      | CubeSchema.AggAvg =>
          (case p of
             CubeSchema.PrecReal => DMAvgReal (ref 0.0, ref (0 : Int64.int))
           | CubeSchema.PrecInt64 => DMAvgInt64 (ref (0 : Int64.int), ref (0 : Int64.int))
           | CubeSchema.PrecRational => DMAvgRat (ref Rational.zero, ref (0 : Int64.int)))
      | CubeSchema.AggMin =>
          (case p of
             CubeSchema.PrecReal => DMMinReal (ref NONE, ref NONE)
           | CubeSchema.PrecInt64 => DMMinInt64 (ref NONE, ref NONE)
           | CubeSchema.PrecRational => DMMinRat (ref NONE, ref NONE))
      | CubeSchema.AggMax =>
          (case p of
             CubeSchema.PrecReal => DMMaxReal (ref NONE, ref NONE)
           | CubeSchema.PrecInt64 => DMMaxInt64 (ref NONE, ref NONE)
           | CubeSchema.PrecRational => DMMaxRat (ref NONE, ref NONE))
      | _ =>
          (case p of
             CubeSchema.PrecReal => DMSumReal (ref 0.0, ref (0 : Int64.int))
           | CubeSchema.PrecInt64 => DMSumInt64 (ref (0 : Int64.int), ref (0 : Int64.int))
           | CubeSchema.PrecRational => DMSumRat (ref Rational.zero, ref (0 : Int64.int)))
    end

  fun stepDeltaMeasState (st : delta_meas_state, rd : num_reader, row : int,
                          prec : CubeSchema.precision_mode, sign : RelIvm.ZSemiring.w) : unit =
    let
      val sInt64 = Int64.fromInt sign
      val sReal = Real.fromInt sign
      val sRat = Rational.fromInt sign
    in
      case st of
        DMCountReal r =>
          if isNonNullAt (rd, row) then r := !r + sReal else ()
      | DMCountInt64 r =>
          if isNonNullAt (rd, row) then r := Int64.+ (!r, sInt64) else ()
      | DMCountRat r =>
          if isNonNullAt (rd, row) then r := Rational.+ (!r, sRat) else ()
      | _ =>
          (case readValAs (rd, row, prec) of
             NONE => ()
           | SOME nv =>
               (case (st, nv) of
                  (DMSumReal (sr, cr), NVReal x) =>
                    (sr := !sr + sReal * x; cr := Int64.+ (!cr, sInt64))
                | (DMSumInt64 (sr, cr), NVInt64 x) =>
                    (sr := Int64.+ (!sr, Int64.* (sInt64, x)); cr := Int64.+ (!cr, sInt64))
                | (DMSumRat (sr, cr), NVRational x) =>
                    (sr := Rational.+ (!sr, Rational.* (sRat, x)); cr := Int64.+ (!cr, sInt64))
                | (DMAvgReal (sr, cr), NVReal x) =>
                    (sr := !sr + sReal * x; cr := Int64.+ (!cr, sInt64))
                | (DMAvgInt64 (sr, cr), NVInt64 x) =>
                    (sr := Int64.+ (!sr, Int64.* (sInt64, x)); cr := Int64.+ (!cr, sInt64))
                | (DMAvgRat (sr, cr), NVRational x) =>
                    (sr := Rational.+ (!sr, Rational.* (sRat, x)); cr := Int64.+ (!cr, sInt64))
                | (DMMinReal (insR, delR), NVReal x) =>
                    if sign > 0 then
                      (case !insR of
                         NONE => insR := SOME x
                       | SOME cur => if realTotalLess (x, cur) then insR := SOME x else ())
                    else
                      (case !delR of
                         NONE => delR := SOME x
                       | SOME cur => if realTotalLess (x, cur) then delR := SOME x else ())
                | (DMMinInt64 (insR, delR), NVInt64 x) =>
                    if sign > 0 then
                      (case !insR of
                         NONE => insR := SOME x
                       | SOME cur => if Int64.< (x, cur) then insR := SOME x else ())
                    else
                      (case !delR of
                         NONE => delR := SOME x
                       | SOME cur => if Int64.< (x, cur) then delR := SOME x else ())
                | (DMMinRat (insR, delR), NVRational x) =>
                    if sign > 0 then
                      (case !insR of
                         NONE => insR := SOME x
                       | SOME cur => if Rational.< (x, cur) then insR := SOME x else ())
                    else
                      (case !delR of
                         NONE => delR := SOME x
                       | SOME cur => if Rational.< (x, cur) then delR := SOME x else ())
                | (DMMaxReal (insR, delR), NVReal x) =>
                    if sign > 0 then
                      (case !insR of
                         NONE => insR := SOME x
                       | SOME cur => if realTotalGreater (x, cur) then insR := SOME x else ())
                    else
                      (case !delR of
                         NONE => delR := SOME x
                       | SOME cur => if realTotalGreater (x, cur) then delR := SOME x else ())
                | (DMMaxInt64 (insR, delR), NVInt64 x) =>
                    if sign > 0 then
                      (case !insR of
                         NONE => insR := SOME x
                       | SOME cur => if Int64.> (x, cur) then insR := SOME x else ())
                    else
                      (case !delR of
                         NONE => delR := SOME x
                       | SOME cur => if Int64.> (x, cur) then delR := SOME x else ())
                | (DMMaxRat (insR, delR), NVRational x) =>
                    if sign > 0 then
                      (case !insR of
                         NONE => insR := SOME x
                       | SOME cur => if Rational.> (x, cur) then insR := SOME x else ())
                    else
                      (case !delR of
                         NONE => delR := SOME x
                       | SOME cur => if Rational.> (x, cur) then delR := SOME x else ())
                | _ => ()))
    end

  fun cuboidHasDistinctCount (c : cuboid) : bool =
    let
      val ms =
        case #body c of
          BodyDense db => #measures db
        | BodySparse sb => #measures sb
    in
      Vector.exists (fn mc =>
        case #aggKind (#def mc) of
          CubeSchema.AggDistinctCount => true
        | _ => false) ms
    end

  fun cuboidHasMinMax (c : cuboid) : bool =
    let
      val ms =
        case #body c of
          BodyDense db => #measures db
        | BodySparse sb => #measures sb
    in
      Vector.exists (fn mc =>
        case #aggKind (#def mc) of
          CubeSchema.AggMin => true
        | CubeSchema.AggMax => true
        | _ => false) ms
    end

  (* Returns SOME updatedCuboid, or NONE if cuboid must be dropped (e.g. non-invertible
     AggDistinctCount or AggMin/AggMax invalidated by deletions). *)
  fun applyDeltaToCuboid {
    c : cuboid,
    dimKeyCols : (string * int RelCol.col) list,
    insertions : Rel.t,
    deletions : Rel.t
  } : cuboid option =
    let
      val ins = Rel.materialize insertions
      val del = Rel.materialize deletions
      val nIns = Rel.nrows ins
      val nDel = Rel.nrows del
    in
      if nIns = 0 andalso nDel = 0 then
        SOME c
      else if cuboidHasDistinctCount c then
        NONE
      else if nDel > 0 andalso cuboidHasMinMax c then
        NONE
      else
        let
          val normId = #id c
          val k = List.length normId
          val curMeasCols =
            case #body c of
              BodyDense db => #measures db
            | BodySparse sb => #measures sb
          val nMeas = Vector.length curMeasCols
          val measDefs = Vector.map #def curMeasCols

          val insDimPairs = resolveDimCols (normId, dimKeyCols, ins)
          val delDimPairs = resolveDimCols (normId, dimKeyCols, del)
          val insDimVec = Vector.fromList (List.map (fn (col, d) => (col, d, RelCol.hasNulls d)) insDimPairs)
          val delDimVec = Vector.fromList (List.map (fn (col, d) => (col, d, RelCol.hasNulls d)) delDimPairs)

          val insNumRds = Vector.tabulate (nMeas, fn j => makeNumReader (ins, Vector.sub (measDefs, j)))
          val delNumRds = Vector.tabulate (nMeas, fn j => makeNumReader (del, Vector.sub (measDefs, j)))

          fun readCoords (dimVec, r) : int vector option =
            let
              val arr = Array.array (k, 0)
              fun loop i =
                if i >= k then SOME (Array.vector arr)
                else
                  let val (col, d, hasN) = Vector.sub (dimVec, i)
                  in
                    if hasN then
                      (case RelCol.getOpt col (d, r) of
                         NONE => NONE
                       | SOME v => (Array.update (arr, i, v); loop (i + 1)))
                    else
                      (Array.update (arr, i, RelCol.get col (d, r)); loop (i + 1))
                  end
            in
              loop 0
            end

          fun coordsEqual (a : int vector, b : int vector) : bool =
            let
              fun loop i =
                if i >= k then true
                else if Vector.sub (a, i) = Vector.sub (b, i) then loop (i + 1)
                else false
            in
              loop 0
            end

          type delta_entry = {
            coords : int vector,
            weight : RelIvm.ZSemiring.w ref,
            states : delta_meas_state vector
          }

          val deltaDyn : delta_entry DynArray.t =
            DynArray.new (Int.min (Int.max (nIns + nDel, 4), 1024), {
              coords = Vector.fromList [],
              weight = ref RelIvm.ZSemiring.zero,
              states = Vector.fromList []
            })
          val deltaBucket : int list IntTable.table =
            IntTable.new (Int.min (Int.max (nIns + nDel, 8), 16384))

          fun findOrAddDelta (coords : int vector) : delta_entry =
            let
              val h = Word32.toIntX (hashIntVec coords)
              val bucket = case IntTable.find (deltaBucket, h) of SOME b => b | NONE => []
              fun findIn [] = NONE
                | findIn (idx :: rest) =
                    let val e = DynArray.sub (deltaDyn, idx)
                    in if coordsEqual (#coords e, coords) then SOME e else findIn rest end
            in
              case findIn bucket of
                SOME e => e
              | NONE =>
                  let
                    val idx = DynArray.length deltaDyn
                    val e : delta_entry = {
                      coords = coords,
                      weight = ref RelIvm.ZSemiring.zero,
                      states = Vector.tabulate (nMeas, fn j => newDeltaMeasState (Vector.sub (measDefs, j)))
                    }
                  in
                    DynArray.push (deltaDyn, e);
                    IntTable.insert (deltaBucket, h, idx :: bucket);
                    e
                  end
            end

          fun accumRel (dimVec, numRds, nR, sign : RelIvm.ZSemiring.w) =
            let
              fun loop r =
                if r >= nR then ()
                else
                  (case readCoords (dimVec, r) of
                     NONE => ()
                   | SOME coords =>
                       let
                         val e = findOrAddDelta coords
                         val () = #weight e := RelIvm.ZSemiring.add (!(#weight e), sign)
                         fun stepM j =
                           if j >= nMeas then ()
                           else
                             (stepDeltaMeasState (Vector.sub (#states e, j),
                                                  Vector.sub (numRds, j),
                                                  r,
                                                  #precision (Vector.sub (measDefs, j)),
                                                  sign);
                              stepM (j + 1))
                       in
                         stepM 0
                       end;
                   loop (r + 1))
            in
              loop 0
            end

          val () = accumRel (insDimVec, insNumRds, nIns, RelIvm.ZSemiring.one)
          val () = accumRel (delDimVec, delNumRds, nDel, ~1)

          val nDelta = DynArray.length deltaDyn

          fun cmpCoords (a : int vector, b : int vector) : order =
            let
              fun loop i =
                if i >= k then EQUAL
                else
                  case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                    EQUAL => loop (i + 1)
                  | ord => ord
            in
              loop 0
            end

          (* Check if DenseTile can be updated in-place on copied arrays *)
          fun canPatchDense (db : dense_body) : bool =
            let
              val axes = #axes db
              fun check i =
                if i >= nDelta then true
                else
                  let
                    val e = DynArray.sub (deltaDyn, i)
                    val w = !(#weight e)
                  in
                    if w <= 0 then check (i + 1)
                    else
                      let
                        fun allDims d =
                          if d >= k then true
                          else lookupCoord (#map (Vector.sub (axes, d)), Vector.sub (#coords e, d)) >= 0
                               andalso allDims (d + 1)
                      in
                        allDims 0 andalso check (i + 1)
                      end
                  end
            in
              check 0
            end

          fun patchDense (db : dense_body) : cuboid =
            let
              val totalCells = #totalCells db
              val axes = #axes db
              val strides = #strides db
              val presArr = Word8Array.array (Word8Vector.length (#present db), 0w0)
              val () = Word8Array.copyVec {src = #present db, dst = presArr, di = 0}
              val cntArr = Array.tabulate (totalCells, fn i => Vector.sub (#cellCounts db, i))
              val occRef = ref (#occupied db)

              datatype mut_payload =
                  MPReal of RealArray.array
                | MPInt64 of Int64.int array
                | MPRational of Rational.t array

              datatype mut_meas =
                  MMSingle of {values : mut_payload, nonNulls : int array}
                | MMAvg of {sum : mut_payload, count : Int64.int array}

              fun clonePv (pv : payload_vec) : mut_payload =
                case pv of
                  PVReal v =>
                    let val a = RealArray.array (totalCells, 0.0)
                    in RealArray.copyVec {src = v, dst = a, di = 0}; MPReal a end
                | PVInt64 v =>
                    MPInt64 (Array.tabulate (totalCells, fn i => Vector.sub (v, i)))
                | PVRational v =>
                    MPRational (Array.tabulate (totalCells, fn i => Vector.sub (v, i)))

              val mutMeasures =
                Vector.tabulate (nMeas, fn j =>
                  let
                    val mc = Vector.sub (#measures db, j)
                    val mp =
                      case #payload mc of
                        PaySingle {values, nonNulls} =>
                          MMSingle {values = clonePv values,
                                    nonNulls = Array.tabulate (totalCells, fn i => Vector.sub (nonNulls, i))}
                      | PayAvg {sum, count} =>
                          MMAvg {sum = clonePv sum,
                                 count = Array.tabulate (totalCells, fn i => Vector.sub (count, i))}
                    val bmOpt =
                      case #validBm mc of
                        NONE => NONE
                      | SOME bm =>
                          let val a = Word8Array.array (Word8Vector.length bm, 0w0)
                          in Word8Array.copyVec {src = bm, dst = a, di = 0}; SOME a end
                  in
                    (mc, mp, ref bmOpt)
                  end)

              fun ensureBm (j : int, slotToClear : int) : Word8Array.array =
                let val (_, _, bmRef) = Vector.sub (mutMeasures, j)
                in
                  case !bmRef of
                    SOME a => a
                  | NONE =>
                      let
                        val a = Word8Array.array (bitmapByteLen totalCells, 0w0)
                        fun copyPres i =
                          if i >= totalCells then ()
                          else
                            (if i <> slotToClear andalso bitGetArr (presArr, i) then
                               bitSetArr (a, i)
                             else ();
                             copyPres (i + 1))
                      in
                        copyPres 0;
                        bmRef := SOME a;
                        a
                      end
                end

              fun flatSlotOf (coords : int vector) : int =
                let
                  fun loop (d, acc) =
                    if d >= k then acc
                    else
                      let val dIdx = lookupCoord (#map (Vector.sub (axes, d)), Vector.sub (coords, d))
                      in
                        if dIdx < 0 then ~1
                        else loop (d + 1, acc + dIdx * Vector.sub (strides, d))
                      end
                in
                  loop (0, 0)
                end

              fun patchOne i =
                if i >= nDelta then ()
                else
                  let
                    val e = DynArray.sub (deltaDyn, i)
                    val slot = flatSlotOf (#coords e)
                  in
                    if slot < 0 then patchOne (i + 1)
                    else
                      let
                        val wasPresent = bitGetArr (presArr, slot)
                        val oldCnt = if wasPresent then Array.sub (cntArr, slot) else 0
                        val newCnt = RelIvm.ZSemiring.add (oldCnt, !(#weight e))
                      in
                        if newCnt <= 0 then
                          (if wasPresent then
                             (bitClearArr (presArr, slot);
                              Array.update (cntArr, slot, 0);
                              occRef := !occRef - 1)
                           else ();
                           patchOne (i + 1))
                        else
                          let
                            val () =
                              if not wasPresent then
                                (bitSetArr (presArr, slot);
                                 occRef := !occRef + 1)
                              else ()
                            val () = Array.update (cntArr, slot, newCnt)
                            fun patchM j =
                              if j >= nMeas then ()
                              else
                                let
                                  val (_, mp, bmRef) = Vector.sub (mutMeasures, j)
                                  val st = Vector.sub (#states e, j)
                                  val oldValid =
                                    if not wasPresent then false
                                    else
                                      case !bmRef of
                                        NONE => true
                                      | SOME bm => bitGetArr (bm, slot)
                                  fun setValid () =
                                    case !bmRef of
                                      NONE => ()
                                    | SOME bm => bitSetArr (bm, slot)
                                  fun setInvalid () =
                                    let val bm = ensureBm (j, slot)
                                    in bitClearArr (bm, slot) end
                                in
                                  (case (mp, st) of
                                     (MMSingle {values = MPReal arr, nonNulls = nnArr}, DMSumReal (sr, cr)) =>
                                       let
                                         val prev = if oldValid then RealArray.sub (arr, slot) else 0.0
                                         val prevNN = if oldValid then Array.sub (nnArr, slot) else 0
                                         val nextNN = prevNN + Int64.toInt (!cr)
                                       in
                                         if nextNN > 0 then
                                           (RealArray.update (arr, slot, prev + !sr);
                                            Array.update (nnArr, slot, nextNN);
                                            setValid ())
                                         else
                                           (RealArray.update (arr, slot, 0.0);
                                            Array.update (nnArr, slot, 0);
                                            setInvalid ())
                                       end
                                   | (MMSingle {values = MPInt64 arr, nonNulls = nnArr}, DMSumInt64 (sr, cr)) =>
                                       let
                                         val prev = if oldValid then Array.sub (arr, slot) else (0 : Int64.int)
                                         val prevNN = if oldValid then Array.sub (nnArr, slot) else 0
                                         val nextNN = prevNN + Int64.toInt (!cr)
                                       in
                                         if nextNN > 0 then
                                           (Array.update (arr, slot, Int64.+ (prev, !sr));
                                            Array.update (nnArr, slot, nextNN);
                                            setValid ())
                                         else
                                           (Array.update (arr, slot, 0 : Int64.int);
                                            Array.update (nnArr, slot, 0);
                                            setInvalid ())
                                       end
                                   | (MMSingle {values = MPRational arr, nonNulls = nnArr}, DMSumRat (sr, cr)) =>
                                       let
                                         val prev = if oldValid then Array.sub (arr, slot) else Rational.zero
                                         val prevNN = if oldValid then Array.sub (nnArr, slot) else 0
                                         val nextNN = prevNN + Int64.toInt (!cr)
                                       in
                                         if nextNN > 0 then
                                           (Array.update (arr, slot, Rational.+ (prev, !sr));
                                            Array.update (nnArr, slot, nextNN);
                                            setValid ())
                                         else
                                           (Array.update (arr, slot, Rational.zero);
                                            Array.update (nnArr, slot, 0);
                                            setInvalid ())
                                       end
                                   | (MMSingle {values = MPReal arr, nonNulls = nnArr}, DMCountReal dr) =>
                                       let val prev = if oldValid then RealArray.sub (arr, slot) else 0.0
                                       in RealArray.update (arr, slot, prev + !dr); Array.update (nnArr, slot, 1); setValid () end
                                   | (MMSingle {values = MPInt64 arr, nonNulls = nnArr}, DMCountInt64 dr) =>
                                       let val prev = if oldValid then Array.sub (arr, slot) else (0 : Int64.int)
                                       in Array.update (arr, slot, Int64.+ (prev, !dr)); Array.update (nnArr, slot, 1); setValid () end
                                   | (MMSingle {values = MPRational arr, nonNulls = nnArr}, DMCountRat dr) =>
                                       let val prev = if oldValid then Array.sub (arr, slot) else Rational.zero
                                       in Array.update (arr, slot, Rational.+ (prev, !dr)); Array.update (nnArr, slot, 1); setValid () end
                                   | (MMAvg {sum = MPReal sArr, count = cArr}, DMAvgReal (sr, cr)) =>
                                       let
                                         val ps = if oldValid then RealArray.sub (sArr, slot) else 0.0
                                         val pc = if oldValid then Array.sub (cArr, slot) else (0 : Int64.int)
                                         val nc = Int64.+ (pc, !cr)
                                       in
                                         if nc > (0 : Int64.int) then
                                           (RealArray.update (sArr, slot, ps + !sr);
                                            Array.update (cArr, slot, nc);
                                            setValid ())
                                         else
                                           (Array.update (cArr, slot, 0 : Int64.int); setInvalid ())
                                       end
                                   | (MMAvg {sum = MPInt64 sArr, count = cArr}, DMAvgInt64 (sr, cr)) =>
                                       let
                                         val ps = if oldValid then Array.sub (sArr, slot) else (0 : Int64.int)
                                         val pc = if oldValid then Array.sub (cArr, slot) else (0 : Int64.int)
                                         val nc = Int64.+ (pc, !cr)
                                       in
                                         if nc > (0 : Int64.int) then
                                           (Array.update (sArr, slot, Int64.+ (ps, !sr));
                                            Array.update (cArr, slot, nc);
                                            setValid ())
                                         else
                                           (Array.update (cArr, slot, 0 : Int64.int); setInvalid ())
                                       end
                                   | (MMAvg {sum = MPRational sArr, count = cArr}, DMAvgRat (sr, cr)) =>
                                       let
                                         val ps = if oldValid then Array.sub (sArr, slot) else Rational.zero
                                         val pc = if oldValid then Array.sub (cArr, slot) else (0 : Int64.int)
                                         val nc = Int64.+ (pc, !cr)
                                       in
                                         if nc > (0 : Int64.int) then
                                           (Array.update (sArr, slot, Rational.+ (ps, !sr));
                                            Array.update (cArr, slot, nc);
                                            setValid ())
                                         else
                                           (Array.update (cArr, slot, 0 : Int64.int); setInvalid ())
                                       end
                                   | (MMSingle {values = MPReal arr, nonNulls = nnArr}, DMMinReal (insR, _)) =>
                                       (case !insR of
                                          NONE => if not oldValid then setInvalid () else ()
                                        | SOME v =>
                                            if not oldValid orelse realTotalLess (v, RealArray.sub (arr, slot)) then
                                              (RealArray.update (arr, slot, v); Array.update (nnArr, slot, 1); setValid ())
                                            else ())
                                   | (MMSingle {values = MPInt64 arr, nonNulls = nnArr}, DMMinInt64 (insR, _)) =>
                                       (case !insR of
                                          NONE => if not oldValid then setInvalid () else ()
                                        | SOME v =>
                                            if not oldValid orelse Int64.< (v, Array.sub (arr, slot)) then
                                              (Array.update (arr, slot, v); Array.update (nnArr, slot, 1); setValid ())
                                            else ())
                                   | (MMSingle {values = MPRational arr, nonNulls = nnArr}, DMMinRat (insR, _)) =>
                                       (case !insR of
                                          NONE => if not oldValid then setInvalid () else ()
                                        | SOME v =>
                                            if not oldValid orelse Rational.< (v, Array.sub (arr, slot)) then
                                              (Array.update (arr, slot, v); Array.update (nnArr, slot, 1); setValid ())
                                            else ())
                                   | (MMSingle {values = MPReal arr, nonNulls = nnArr}, DMMaxReal (insR, _)) =>
                                       (case !insR of
                                          NONE => if not oldValid then setInvalid () else ()
                                        | SOME v =>
                                            if not oldValid orelse realTotalGreater (v, RealArray.sub (arr, slot)) then
                                              (RealArray.update (arr, slot, v); Array.update (nnArr, slot, 1); setValid ())
                                            else ())
                                   | (MMSingle {values = MPInt64 arr, nonNulls = nnArr}, DMMaxInt64 (insR, _)) =>
                                       (case !insR of
                                          NONE => if not oldValid then setInvalid () else ()
                                        | SOME v =>
                                            if not oldValid orelse Int64.> (v, Array.sub (arr, slot)) then
                                              (Array.update (arr, slot, v); Array.update (nnArr, slot, 1); setValid ())
                                            else ())
                                   | (MMSingle {values = MPRational arr, nonNulls = nnArr}, DMMaxRat (insR, _)) =>
                                       (case !insR of
                                          NONE => if not oldValid then setInvalid () else ()
                                        | SOME v =>
                                            if not oldValid orelse Rational.> (v, Array.sub (arr, slot)) then
                                              (Array.update (arr, slot, v); Array.update (nnArr, slot, 1); setValid ())
                                            else ())
                                   | _ => ());
                                  patchM (j + 1)
                                end
                          in
                            patchM 0;
                            patchOne (i + 1)
                          end
                      end
                  end
              val () = patchOne 0

              fun freezePv (mp : mut_payload) : payload_vec =
                case mp of
                  MPReal a => PVReal (RealArray.vector a)
                | MPInt64 a => PVInt64 (Array.vector a)
                | MPRational a => PVRational (Array.vector a)

              val newMeasCols =
                Vector.map (fn (mc, mp, bmRef) =>
                  let
                    val payload' =
                      case mp of
                        MMSingle {values, nonNulls} =>
                          PaySingle {values = freezePv values, nonNulls = Array.vector nonNulls}
                      | MMAvg {sum, count} => PayAvg {sum = freezePv sum, count = Array.vector count}
                    val validBm' = Option.map Word8Array.vector (!bmRef)
                  in
                    {def = #def mc, payload = payload', validBm = validBm'}
                  end) mutMeasures

              val present' = Word8Array.vector presArr
              val cellCounts' = Array.vector cntArr
              val memBytes' = computeDenseBytes (axes, totalCells, present', newMeasCols)
            in
              {
                id = normId,
                measureGroup = #measureGroup c,
                rowCount = !occRef,
                memoryBytes = memBytes',
                layout = DenseTile,
                hits = ref (!(#hits c)),
                refreshes = #refreshes c + 1,
                measIndex = #measIndex c,
                body = BodyDense {
                  axes = axes,
                  strides = strides,
                  totalCells = totalCells,
                  occupied = !occRef,
                  present = present',
                  cellCounts = cellCounts',
                  measures = newMeasCols
                }
              }
            end

          (* Merge sorted existing occupied rows with sorted delta entries into SparseCsr *)
          fun extractSparseFromDense (db : dense_body) : (int vector * int * int) list =
            let
              val axes = #axes db
              val strides = #strides db
              val present = #present db
              val cellCounts = #cellCounts db
              val acc = ref ([] : (int vector * int * int) list)
              val curCoords = Array.array (k, 0)
              fun walk (d, flatAcc) =
                if d >= k then
                  if bitGet (present, flatAcc) then
                    acc := (Array.vector curCoords, Vector.sub (cellCounts, flatAcc), flatAcc) :: (!acc)
                  else ()
                else
                  let
                    val st = Vector.sub (strides, d)
                    val uniq = #uniqIds (Vector.sub (axes, d))
                    val cLen = Vector.length uniq
                    fun loop j =
                      if j >= cLen then ()
                      else
                        (Array.update (curCoords, d, Vector.sub (uniq, j));
                         walk (d + 1, flatAcc + j * st);
                         loop (j + 1))
                  in
                    loop 0
                  end
              val () = walk (0, 0)
            in
              List.rev (!acc)
            end

          fun mergeToSparse () : cuboid =
            let
              val sortedDelta : delta_entry vector =
                let
                  val arr = Array.tabulate (nDelta, fn i => DynArray.sub (deltaDyn, i))
                  val () = ArraySort.sort (fn (a, b) => cmpCoords (#coords a, #coords b)) arr
                in
                  Array.vector arr
                end

              (* Unified representation of existing rows: (coords, count, oldSlotIdx) *)
              val (existingRows : (int vector * int * int) vector, oldMeas : measure_col vector) =
                case #body c of
                  BodyDense db =>
                    (Vector.fromList (extractSparseFromDense db), #measures db)
                | BodySparse sb =>
                    let
                      val rc = #rowCount sb
                      val dCols = #dimCols sb
                      val cc = #cellCounts sb
                      val rows = Vector.tabulate (rc, fn r =>
                        (Vector.tabulate (k, fn d => Vector.sub (Vector.sub (dCols, d), r)),
                         Vector.sub (cc, r),
                         r))
                    in
                      (rows, #measures sb)
                    end

              val nExist = Vector.length existingRows

              datatype merged_row =
                  KeepOld of int vector * int * int
                | Combine of int vector * int * int * delta_entry
                | InsertNew of int vector * int * delta_entry

              val mergedDyn : merged_row DynArray.t =
                DynArray.new (Int.max (8, nExist + nDelta), KeepOld (Vector.fromList [], 0, 0))

              fun mergeLoop (ei, di) =
                if ei >= nExist andalso di >= nDelta then ()
                else if ei >= nExist then
                  let
                    val de = Vector.sub (sortedDelta, di)
                    val w = !(#weight de)
                  in
                    if w > 0 then DynArray.push (mergedDyn, InsertNew (#coords de, w, de)) else ();
                    mergeLoop (ei, di + 1)
                  end
                else if di >= nDelta then
                  let val (ec, ecnt, eslot) = Vector.sub (existingRows, ei)
                  in
                    DynArray.push (mergedDyn, KeepOld (ec, ecnt, eslot));
                    mergeLoop (ei + 1, di)
                  end
                else
                  let
                    val (ec, ecnt, eslot) = Vector.sub (existingRows, ei)
                    val de = Vector.sub (sortedDelta, di)
                  in
                    case cmpCoords (ec, #coords de) of
                      LESS =>
                        (DynArray.push (mergedDyn, KeepOld (ec, ecnt, eslot));
                         mergeLoop (ei + 1, di))
                    | GREATER =>
                        let val w = !(#weight de)
                        in
                          if w > 0 then DynArray.push (mergedDyn, InsertNew (#coords de, w, de)) else ();
                          mergeLoop (ei, di + 1)
                        end
                    | EQUAL =>
                        let val nc = RelIvm.ZSemiring.add (ecnt, !(#weight de))
                        in
                          if nc > 0 then
                            DynArray.push (mergedDyn, Combine (ec, nc, eslot, de))
                          else ();
                          mergeLoop (ei + 1, di + 1)
                        end
                  end
              val () = mergeLoop (0, 0)

              val nOut = DynArray.length mergedDyn
              val mergedVec = DynArray.toVector mergedDyn

              val dimCols' =
                Vector.tabulate (k, fn d =>
                  Vector.tabulate (nOut, fn r =>
                    let
                      val coords =
                        case Vector.sub (mergedVec, r) of
                          KeepOld (c, _, _) => c
                        | Combine (c, _, _, _) => c
                        | InsertNew (c, _, _) => c
                    in
                      Vector.sub (coords, d)
                    end))

              val cellCounts' =
                Vector.tabulate (nOut, fn r =>
                  case Vector.sub (mergedVec, r) of
                    KeepOld (_, cnt, _) => cnt
                  | Combine (_, cnt, _, _) => cnt
                  | InsertNew (_, cnt, _) => cnt)

              val measCols' =
                Vector.tabulate (nMeas, fn j =>
                  let
                    val mc = Vector.sub (oldMeas, j)
                    val m = #def mc
                    val p = #precision m
                    val bmArr = Word8Array.array (bitmapByteLen nOut, 0w0)
                    val needBm = ref false

                    fun oldValid slot =
                      case #validBm mc of
                        NONE => true
                      | SOME bm => bitGet (bm, slot)

                    fun mark (r, ok) =
                      if ok then bitSetArr (bmArr, r)
                      else needBm := true

                    val payload' =
                      case (#aggKind m, p) of
                        (CubeSchema.AggAvg, CubeSchema.PrecReal) =>
                          let
                            val sArr = RealArray.array (nOut, 0.0)
                            val cArr = Array.array (nOut, 0 : Int64.int)
                            val (oldS, oldC) =
                              case #payload mc of
                                PayAvg {sum = PVReal sv, count = cv} => (sv, cv)
                              | _ => (RealVector.fromList [], Vector.fromList [])
                            fun fill r =
                              if r >= nOut then ()
                              else
                                (case Vector.sub (mergedVec, r) of
                                   KeepOld (_, _, es) =>
                                     if oldValid es then
                                       (RealArray.update (sArr, r, RealVector.sub (oldS, es));
                                        Array.update (cArr, r, Vector.sub (oldC, es));
                                        mark (r, true))
                                     else mark (r, false)
                                 | Combine (_, _, es, de) =>
                                     let
                                       val ov = oldValid es
                                       val ps = if ov then RealVector.sub (oldS, es) else 0.0
                                       val pc = if ov then Vector.sub (oldC, es) else (0 : Int64.int)
                                       val (ds, dc) =
                                         case Vector.sub (#states de, j) of
                                           DMAvgReal (sr, cr) => (!sr, !cr)
                                         | _ => (0.0, 0 : Int64.int)
                                       val nc = Int64.+ (pc, dc)
                                     in
                                       if nc > (0 : Int64.int) then
                                         (RealArray.update (sArr, r, ps + ds);
                                          Array.update (cArr, r, nc);
                                          mark (r, true))
                                       else mark (r, false)
                                     end
                                 | InsertNew (_, _, de) =>
                                     let
                                       val (ds, dc) =
                                         case Vector.sub (#states de, j) of
                                           DMAvgReal (sr, cr) => (!sr, !cr)
                                         | _ => (0.0, 0 : Int64.int)
                                     in
                                       if dc > (0 : Int64.int) then
                                         (RealArray.update (sArr, r, ds);
                                          Array.update (cArr, r, dc);
                                          mark (r, true))
                                       else mark (r, false)
                                     end;
                                 fill (r + 1))
                            val () = fill 0
                          in
                            PayAvg {sum = PVReal (RealArray.vector sArr), count = Array.vector cArr}
                          end
                      | (CubeSchema.AggAvg, CubeSchema.PrecInt64) =>
                          let
                            val sArr = Array.array (nOut, 0 : Int64.int)
                            val cArr = Array.array (nOut, 0 : Int64.int)
                            val (oldS, oldC) =
                              case #payload mc of
                                PayAvg {sum = PVInt64 sv, count = cv} => (sv, cv)
                              | _ => (Vector.fromList [], Vector.fromList [])
                            fun fill r =
                              if r >= nOut then ()
                              else
                                (case Vector.sub (mergedVec, r) of
                                   KeepOld (_, _, es) =>
                                     if oldValid es then
                                       (Array.update (sArr, r, Vector.sub (oldS, es));
                                        Array.update (cArr, r, Vector.sub (oldC, es));
                                        mark (r, true))
                                     else mark (r, false)
                                 | Combine (_, _, es, de) =>
                                     let
                                       val ov = oldValid es
                                       val ps = if ov then Vector.sub (oldS, es) else (0 : Int64.int)
                                       val pc = if ov then Vector.sub (oldC, es) else (0 : Int64.int)
                                       val (ds, dc) =
                                         case Vector.sub (#states de, j) of
                                           DMAvgInt64 (sr, cr) => (!sr, !cr)
                                         | _ => (0 : Int64.int, 0 : Int64.int)
                                       val nc = Int64.+ (pc, dc)
                                     in
                                       if nc > (0 : Int64.int) then
                                         (Array.update (sArr, r, Int64.+ (ps, ds));
                                          Array.update (cArr, r, nc);
                                          mark (r, true))
                                       else mark (r, false)
                                     end
                                 | InsertNew (_, _, de) =>
                                     let
                                       val (ds, dc) =
                                         case Vector.sub (#states de, j) of
                                           DMAvgInt64 (sr, cr) => (!sr, !cr)
                                         | _ => (0 : Int64.int, 0 : Int64.int)
                                     in
                                       if dc > (0 : Int64.int) then
                                         (Array.update (sArr, r, ds);
                                          Array.update (cArr, r, dc);
                                          mark (r, true))
                                       else mark (r, false)
                                     end;
                                 fill (r + 1))
                            val () = fill 0
                          in
                            PayAvg {sum = PVInt64 (Array.vector sArr), count = Array.vector cArr}
                          end
                      | (CubeSchema.AggAvg, CubeSchema.PrecRational) =>
                          let
                            val sArr = Array.array (nOut, Rational.zero)
                            val cArr = Array.array (nOut, 0 : Int64.int)
                            val (oldS, oldC) =
                              case #payload mc of
                                PayAvg {sum = PVRational sv, count = cv} => (sv, cv)
                              | _ => (Vector.fromList [], Vector.fromList [])
                            fun fill r =
                              if r >= nOut then ()
                              else
                                (case Vector.sub (mergedVec, r) of
                                   KeepOld (_, _, es) =>
                                     if oldValid es then
                                       (Array.update (sArr, r, Vector.sub (oldS, es));
                                        Array.update (cArr, r, Vector.sub (oldC, es));
                                        mark (r, true))
                                     else mark (r, false)
                                 | Combine (_, _, es, de) =>
                                     let
                                       val ov = oldValid es
                                       val ps = if ov then Vector.sub (oldS, es) else Rational.zero
                                       val pc = if ov then Vector.sub (oldC, es) else (0 : Int64.int)
                                       val (ds, dc) =
                                         case Vector.sub (#states de, j) of
                                           DMAvgRat (sr, cr) => (!sr, !cr)
                                         | _ => (Rational.zero, 0 : Int64.int)
                                       val nc = Int64.+ (pc, dc)
                                     in
                                       if nc > (0 : Int64.int) then
                                         (Array.update (sArr, r, Rational.+ (ps, ds));
                                          Array.update (cArr, r, nc);
                                          mark (r, true))
                                       else mark (r, false)
                                     end
                                 | InsertNew (_, _, de) =>
                                     let
                                       val (ds, dc) =
                                         case Vector.sub (#states de, j) of
                                           DMAvgRat (sr, cr) => (!sr, !cr)
                                         | _ => (Rational.zero, 0 : Int64.int)
                                     in
                                       if dc > (0 : Int64.int) then
                                         (Array.update (sArr, r, ds);
                                          Array.update (cArr, r, dc);
                                          mark (r, true))
                                       else mark (r, false)
                                     end;
                                 fill (r + 1))
                            val () = fill 0
                          in
                            PayAvg {sum = PVRational (Array.vector sArr), count = Array.vector cArr}
                          end
                      | (_, CubeSchema.PrecReal) =>
                          let
                            val arr = RealArray.array (nOut, 0.0)
                            val nnArr = Array.array (nOut, 0)
                            val (oldV, oldNN) =
                              case #payload mc of
                                PaySingle {values = PVReal v, nonNulls = nn} => (v, nn)
                              | _ => (RealVector.fromList [], Vector.fromList [])
                            fun fill r =
                              if r >= nOut then ()
                              else
                                (case Vector.sub (mergedVec, r) of
                                   KeepOld (_, _, es) =>
                                     if oldValid es then
                                       (RealArray.update (arr, r, RealVector.sub (oldV, es));
                                        Array.update (nnArr, r, Vector.sub (oldNN, es));
                                        mark (r, true))
                                     else mark (r, false)
                                 | Combine (_, _, es, de) =>
                                     let val ov = oldValid es
                                     in
                                       case Vector.sub (#states de, j) of
                                         DMSumReal (sr, cr) =>
                                           let
                                             val pv = if ov then RealVector.sub (oldV, es) else 0.0
                                             val pnn = if ov then Vector.sub (oldNN, es) else 0
                                             val nnn = pnn + Int64.toInt (!cr)
                                           in
                                             if nnn > 0 then
                                               (RealArray.update (arr, r, pv + !sr);
                                                Array.update (nnArr, r, nnn);
                                                mark (r, true))
                                             else mark (r, false)
                                           end
                                       | DMCountReal dr =>
                                           let val pv = if ov then RealVector.sub (oldV, es) else 0.0
                                           in RealArray.update (arr, r, pv + !dr); Array.update (nnArr, r, 1); mark (r, true) end
                                       | DMMinReal (insR, _) =>
                                           (case (ov, !insR) of
                                              (true, NONE) => (RealArray.update (arr, r, RealVector.sub (oldV, es)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (true, SOME v) => (RealArray.update (arr, r, realTotalMin (RealVector.sub (oldV, es), v)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, SOME v) => (RealArray.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, NONE) => mark (r, false))
                                       | DMMaxReal (insR, _) =>
                                           (case (ov, !insR) of
                                              (true, NONE) => (RealArray.update (arr, r, RealVector.sub (oldV, es)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (true, SOME v) => (RealArray.update (arr, r, realTotalMax (RealVector.sub (oldV, es), v)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, SOME v) => (RealArray.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, NONE) => mark (r, false))
                                       | _ => mark (r, false)
                                     end
                                 | InsertNew (_, _, de) =>
                                     (case Vector.sub (#states de, j) of
                                        DMSumReal (sr, cr) =>
                                          let val dnn = Int64.toInt (!cr)
                                          in
                                            if dnn > 0 then
                                              (RealArray.update (arr, r, !sr); Array.update (nnArr, r, dnn); mark (r, true))
                                            else mark (r, false)
                                          end
                                      | DMCountReal dr =>
                                          (RealArray.update (arr, r, !dr); Array.update (nnArr, r, 1); mark (r, true))
                                      | DMMinReal (insR, _) =>
                                          (case !insR of
                                             SOME v => (RealArray.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                           | NONE => mark (r, false))
                                      | DMMaxReal (insR, _) =>
                                          (case !insR of
                                             SOME v => (RealArray.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                           | NONE => mark (r, false))
                                      | _ => mark (r, false));
                                 fill (r + 1))
                            val () = fill 0
                          in
                            PaySingle {values = PVReal (RealArray.vector arr), nonNulls = Array.vector nnArr}
                          end
                      | (_, CubeSchema.PrecInt64) =>
                          let
                            val arr = Array.array (nOut, 0 : Int64.int)
                            val nnArr = Array.array (nOut, 0)
                            val (oldV, oldNN) =
                              case #payload mc of
                                PaySingle {values = PVInt64 v, nonNulls = nn} => (v, nn)
                              | _ => (Vector.fromList [], Vector.fromList [])
                            fun fill r =
                              if r >= nOut then ()
                              else
                                (case Vector.sub (mergedVec, r) of
                                   KeepOld (_, _, es) =>
                                     if oldValid es then
                                       (Array.update (arr, r, Vector.sub (oldV, es));
                                        Array.update (nnArr, r, Vector.sub (oldNN, es));
                                        mark (r, true))
                                     else mark (r, false)
                                 | Combine (_, _, es, de) =>
                                     let val ov = oldValid es
                                     in
                                       case Vector.sub (#states de, j) of
                                         DMSumInt64 (sr, cr) =>
                                           let
                                             val pv = if ov then Vector.sub (oldV, es) else (0 : Int64.int)
                                             val pnn = if ov then Vector.sub (oldNN, es) else 0
                                             val nnn = pnn + Int64.toInt (!cr)
                                           in
                                             if nnn > 0 then
                                               (Array.update (arr, r, Int64.+ (pv, !sr));
                                                Array.update (nnArr, r, nnn);
                                                mark (r, true))
                                             else mark (r, false)
                                           end
                                       | DMCountInt64 dr =>
                                           let val pv = if ov then Vector.sub (oldV, es) else (0 : Int64.int)
                                           in Array.update (arr, r, Int64.+ (pv, !dr)); Array.update (nnArr, r, 1); mark (r, true) end
                                       | DMMinInt64 (insR, _) =>
                                           (case (ov, !insR) of
                                              (true, NONE) => (Array.update (arr, r, Vector.sub (oldV, es)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (true, SOME v) =>
                                                let val pv = Vector.sub (oldV, es)
                                                in Array.update (arr, r, if Int64.< (v, pv) then v else pv); Array.update (nnArr, r, 1); mark (r, true) end
                                            | (false, SOME v) => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, NONE) => mark (r, false))
                                       | DMMaxInt64 (insR, _) =>
                                           (case (ov, !insR) of
                                              (true, NONE) => (Array.update (arr, r, Vector.sub (oldV, es)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (true, SOME v) =>
                                                let val pv = Vector.sub (oldV, es)
                                                in Array.update (arr, r, if Int64.> (v, pv) then v else pv); Array.update (nnArr, r, 1); mark (r, true) end
                                            | (false, SOME v) => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, NONE) => mark (r, false))
                                       | _ => mark (r, false)
                                     end
                                 | InsertNew (_, _, de) =>
                                     (case Vector.sub (#states de, j) of
                                        DMSumInt64 (sr, cr) =>
                                          let val dnn = Int64.toInt (!cr)
                                          in
                                            if dnn > 0 then
                                              (Array.update (arr, r, !sr); Array.update (nnArr, r, dnn); mark (r, true))
                                            else mark (r, false)
                                          end
                                      | DMCountInt64 dr =>
                                          (Array.update (arr, r, !dr); Array.update (nnArr, r, 1); mark (r, true))
                                      | DMMinInt64 (insR, _) =>
                                          (case !insR of
                                             SOME v => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                           | NONE => mark (r, false))
                                      | DMMaxInt64 (insR, _) =>
                                          (case !insR of
                                             SOME v => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                           | NONE => mark (r, false))
                                      | _ => mark (r, false));
                                 fill (r + 1))
                            val () = fill 0
                          in
                            PaySingle {values = PVInt64 (Array.vector arr), nonNulls = Array.vector nnArr}
                          end
                      | (_, CubeSchema.PrecRational) =>
                          let
                            val arr = Array.array (nOut, Rational.zero)
                            val nnArr = Array.array (nOut, 0)
                            val (oldV, oldNN) =
                              case #payload mc of
                                PaySingle {values = PVRational v, nonNulls = nn} => (v, nn)
                              | _ => (Vector.fromList [], Vector.fromList [])
                            fun fill r =
                              if r >= nOut then ()
                              else
                                (case Vector.sub (mergedVec, r) of
                                   KeepOld (_, _, es) =>
                                     if oldValid es then
                                       (Array.update (arr, r, Vector.sub (oldV, es));
                                        Array.update (nnArr, r, Vector.sub (oldNN, es));
                                        mark (r, true))
                                     else mark (r, false)
                                 | Combine (_, _, es, de) =>
                                     let val ov = oldValid es
                                     in
                                       case Vector.sub (#states de, j) of
                                         DMSumRat (sr, cr) =>
                                           let
                                             val pv = if ov then Vector.sub (oldV, es) else Rational.zero
                                             val pnn = if ov then Vector.sub (oldNN, es) else 0
                                             val nnn = pnn + Int64.toInt (!cr)
                                           in
                                             if nnn > 0 then
                                               (Array.update (arr, r, Rational.+ (pv, !sr));
                                                Array.update (nnArr, r, nnn);
                                                mark (r, true))
                                             else mark (r, false)
                                           end
                                       | DMCountRat dr =>
                                           let val pv = if ov then Vector.sub (oldV, es) else Rational.zero
                                           in Array.update (arr, r, Rational.+ (pv, !dr)); Array.update (nnArr, r, 1); mark (r, true) end
                                       | DMMinRat (insR, _) =>
                                           (case (ov, !insR) of
                                              (true, NONE) => (Array.update (arr, r, Vector.sub (oldV, es)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (true, SOME v) =>
                                                let val pv = Vector.sub (oldV, es)
                                                in Array.update (arr, r, Rational.min (pv, v)); Array.update (nnArr, r, 1); mark (r, true) end
                                            | (false, SOME v) => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, NONE) => mark (r, false))
                                       | DMMaxRat (insR, _) =>
                                           (case (ov, !insR) of
                                              (true, NONE) => (Array.update (arr, r, Vector.sub (oldV, es)); Array.update (nnArr, r, 1); mark (r, true))
                                            | (true, SOME v) =>
                                                let val pv = Vector.sub (oldV, es)
                                                in Array.update (arr, r, Rational.max (pv, v)); Array.update (nnArr, r, 1); mark (r, true) end
                                            | (false, SOME v) => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                            | (false, NONE) => mark (r, false))
                                       | _ => mark (r, false)
                                     end
                                 | InsertNew (_, _, de) =>
                                     (case Vector.sub (#states de, j) of
                                        DMSumRat (sr, cr) =>
                                          let val dnn = Int64.toInt (!cr)
                                          in
                                            if dnn > 0 then
                                              (Array.update (arr, r, !sr); Array.update (nnArr, r, dnn); mark (r, true))
                                            else mark (r, false)
                                          end
                                      | DMCountRat dr =>
                                          (Array.update (arr, r, !dr); Array.update (nnArr, r, 1); mark (r, true))
                                      | DMMinRat (insR, _) =>
                                          (case !insR of
                                             SOME v => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                           | NONE => mark (r, false))
                                      | DMMaxRat (insR, _) =>
                                          (case !insR of
                                             SOME v => (Array.update (arr, r, v); Array.update (nnArr, r, 1); mark (r, true))
                                           | NONE => mark (r, false))
                                      | _ => mark (r, false));
                                 fill (r + 1))
                            val () = fill 0
                          in
                            PaySingle {values = PVRational (Array.vector arr), nonNulls = Array.vector nnArr}
                          end
                  in
                    {
                      def = m,
                      payload = payload',
                      validBm = if !needBm then SOME (Word8Array.vector bmArr) else NONE
                    }
                  end)

              val (hashMask', hashSlots') = buildHashDirectory (dimCols', nOut)
              val memBytes' = computeSparseBytes (dimCols', nOut, hashSlots', measCols')
            in
              {
                id = normId,
                measureGroup = #measureGroup c,
                rowCount = nOut,
                memoryBytes = memBytes',
                layout = SparseCsr,
                hits = ref (!(#hits c)),
                refreshes = #refreshes c + 1,
                measIndex = #measIndex c,
                body = BodySparse {
                  dimCols = dimCols',
                  rowCount = nOut,
                  hashMask = hashMask',
                  hashSlots = hashSlots',
                  cellCounts = cellCounts',
                  measures = measCols'
                }
              }
            end
        in
          case #body c of
            BodyDense db =>
              if canPatchDense db then SOME (patchDense db)
              else SOME (mergeToSparse ())
          | BodySparse _ => SOME (mergeToSparse ())
        end
    end

  (* ---- Export Cuboid Columns for RelPlan.BackendSource ---- *)

  fun extractSlotsForRel (c : cuboid) : int vector * int vector vector =
    let
      val k = List.length (#id c)
    in
      case #body c of
        BodySparse sb =>
          let val slots = Vector.tabulate (#rowCount sb, fn i => i)
          in (slots, #dimCols sb) end
      | BodyDense db =>
          let
            val axes = #axes db
            val strides = #strides db
            val present = #present db
            val slotDyn = DynArray.new (Int.max (8, #occupied db), 0)
            val dimDyns = Vector.tabulate (k, fn _ => DynArray.new (Int.max (8, #occupied db), 0))
            val curCoords = Array.array (k, 0)
            fun walk (d, flatAcc) =
              if d >= k then
                if bitGet (present, flatAcc) then
                  (DynArray.push (slotDyn, flatAcc);
                   let
                     fun pushD i =
                       if i >= k then ()
                       else (DynArray.push (Vector.sub (dimDyns, i), Array.sub (curCoords, i));
                             pushD (i + 1))
                   in pushD 0 end)
                else ()
              else
                let
                  val st = Vector.sub (strides, d)
                  val uniq = #uniqIds (Vector.sub (axes, d))
                  val cLen = Vector.length uniq
                  fun loop j =
                    if j >= cLen then ()
                    else
                      (Array.update (curCoords, d, Vector.sub (uniq, j));
                       walk (d + 1, flatAcc + j * st);
                       loop (j + 1))
                in
                  loop 0
                end
            val () = walk (0, 0)
          in
            (DynArray.toVector slotDyn, Vector.map DynArray.toVector dimDyns)
          end
    end

  fun buildDimColData (col : RelCol.any_col, vals : int vector) : RelCol.col_data =
    let
      val nm = RelCol.anyName col
      val n = Vector.length vals
    in
      case RelCol.anyKind col of
        RelCol.KInt => RelCol.fromVector (RelCol.int nm) vals
      | RelCol.KInt64 =>
          RelCol.tabulate (RelCol.int64 nm) n (fn i => Int64.fromInt (Vector.sub (vals, i)))
      | RelCol.KReal =>
          RelCol.fromRealVector (RelCol.real nm)
            (RealVector.tabulate (n, fn i => Real.fromInt (Vector.sub (vals, i))))
      | RelCol.KString =>
          RelCol.tabulate (RelCol.string nm) n (fn i => CubeUtil.intStr (Vector.sub (vals, i)))
      | k =>
          raise MolapError ("Unsupported dimCol kind " ^ RelCol.kindToString k ^ " on '" ^ nm ^ "'")
    end

  fun buildMeasColData (col : RelCol.any_col, mc : measure_col, slots : int vector) : RelCol.col_data =
    let
      val nm = RelCol.anyName col
      val n = Vector.length slots
      val hasInvalid =
        case #validBm mc of
          NONE => false
        | SOME bm =>
            let
              fun loop i =
                if i >= n then false
                else if not (bitGet (bm, Vector.sub (slots, i))) then true
                else loop (i + 1)
            in
              loop 0
            end
    in
      case RelCol.anyKind col of
        RelCol.KReal =>
          if not hasInvalid then
            (case #payload mc of
               PaySingle {values = PVReal rv, ...} =>
                 RelCol.fromRealVector (RelCol.real nm)
                   (RealVector.tabulate (n, fn i => RealVector.sub (rv, Vector.sub (slots, i))))
             | _ =>
                 RelCol.tabulate (RelCol.real nm) n (fn i =>
                   case CubeVal.toRealOpt (readMeasureAt (mc, Vector.sub (slots, i))) of
                     SOME r => r
                   | NONE => 0.0))
          else
            RelCol.tabulateOpt (RelCol.real nm) n (fn i =>
              CubeVal.toRealOpt (readMeasureAt (mc, Vector.sub (slots, i))))
      | RelCol.KRational =>
          if not hasInvalid then
            RelCol.tabulate (RelCol.rational nm) n (fn i =>
              case CubeVal.toRationalOpt (readMeasureAt (mc, Vector.sub (slots, i))) of
                SOME q => q
              | NONE => Rational.zero)
          else
            RelCol.tabulateOpt (RelCol.rational nm) n (fn i =>
              CubeVal.toRationalOpt (readMeasureAt (mc, Vector.sub (slots, i))))
      | RelCol.KInt64 =>
          if not hasInvalid then
            RelCol.tabulate (RelCol.int64 nm) n (fn i =>
              case readMeasureAt (mc, Vector.sub (slots, i)) of
                CubeVal.VInt64 x => x
              | CubeVal.VRational q =>
                  (Int64.fromLarge (Rational.trunc q)
                   handle General.Overflow => raise MolapError "Rational value overflows Int64")
              | CubeVal.VReal r => realToInt64Safe r
              | _ => (0 : Int64.int))
          else
            RelCol.tabulateOpt (RelCol.int64 nm) n (fn i =>
              case readMeasureAt (mc, Vector.sub (slots, i)) of
                CubeVal.Empty => NONE
              | CubeVal.VInt64 x => SOME x
              | CubeVal.VRational q =>
                  (SOME (Int64.fromLarge (Rational.trunc q))
                   handle General.Overflow => raise MolapError "Rational value overflows Int64")
              | CubeVal.VReal r => SOME (realToInt64Safe r)
              | _ => NONE)
      | RelCol.KInt =>
          if not hasInvalid then
            RelCol.tabulate (RelCol.int nm) n (fn i =>
              case CubeVal.toIntOpt (readMeasureAt (mc, Vector.sub (slots, i))) of
                SOME x => x
              | NONE => 0)
          else
            RelCol.tabulateOpt (RelCol.int nm) n (fn i =>
              CubeVal.toIntOpt (readMeasureAt (mc, Vector.sub (slots, i))))
      | RelCol.KString =>
          if not hasInvalid then
            RelCol.tabulate (RelCol.string nm) n (fn i =>
              CubeVal.toString (readMeasureAt (mc, Vector.sub (slots, i))))
          else
            RelCol.tabulateOpt (RelCol.string nm) n (fn i =>
              case readMeasureAt (mc, Vector.sub (slots, i)) of
                CubeVal.Empty => NONE
              | v => SOME (CubeVal.toString v))
      | k =>
          raise MolapError ("Unsupported measureCol kind " ^ RelCol.kindToString k ^ " on '" ^ nm ^ "'")
    end
end
