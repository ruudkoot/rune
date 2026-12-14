(* V2: Pure SML '97 Extensible Typed-Column Witness Relations.
   Two-tier architecture:
   - Tier 1 (type t): strict unordered set of rows, full Darwen FdSet
     propagation, D6 KeyConflict / NaNKey policy, lazy memoized multi-column
     hash and ordered indexes.
   - Tier 2 (type ordered): explicit total order via orderBy, supporting
     head/tail/slice, partitioned window/rolling functions, and asofJoin. *)
structure V2 :> V2_REL =
struct
  structure Col = V2Col
  structure Expr = V2Expr
  structure Agg = V2Expr.Agg

  exception KeyConflict of string

  (* ---- Lazy Memoized Multi-Column Index Cache ---- *)

  type hash_index = {
    colNames : string list,
    colIdxs : int vector,
    buckets : int list array,
    mask : word
  }

  type ord_index = {
    colName : string,
    colIdx : int,
    sortedRows : int vector
  }

  type index_cache = {
    hashIdxs : hash_index list,
    ordIdxs : ord_index list
  }

  fun emptyCache () : index_cache = {hashIdxs = [], ordIdxs = []}

  datatype t = Rel of {
    columns : Col.col_data vector,
    nrows : int,
    fds : FdSet.t,
    colIndex : int StringMap.map,
    indexes : index_cache ref,
    rejectNaN : bool
  }

  datatype ordered = Ordered of {
    columns : Col.col_data vector,
    nrows : int,
    fds : FdSet.t,
    colIndex : int StringMap.map,
    rejectNaN : bool
  }

  type row = {
    columns : Col.col_data vector,
    colIndex : int StringMap.map,
    rowIdx : int
  }

  type cell_val = Col.col_data

  type assign = {
    targetName : string,
    evalCol : (string -> Col.col_data) -> int -> Col.col_data
  }

  datatype fill_strategy =
      FillConst of cell_val
    | FillForward
    | FillBackward
    | FillGroupMean of Col.any_col list

  datatype 'k asof_dir =
      Backward
    | Forward
    | Nearest of ('k * 'k -> real)

  datatype pivot_agg =
      PivotFirst
    | PivotSum
    | PivotMean
    | PivotCount
    | PivotMin
    | PivotMax

  structure Order =
  struct
    type spec = {
      colName : string,
      desc : bool,
      nullsLast : bool
    }

    fun asc (c : Col.any_col) : spec =
      {colName = Col.anyName c, desc = false, nullsLast = false}

    fun desc (c : Col.any_col) : spec =
      {colName = Col.anyName c, desc = true, nullsLast = true}

    fun byNameAsc (nm : string) : spec =
      {colName = nm, desc = false, nullsLast = false}

    fun byNameDesc (nm : string) : spec =
      {colName = nm, desc = true, nullsLast = true}

    fun nullsFirst (s : spec) : spec =
      {colName = #colName s, desc = #desc s, nullsLast = false}

    fun nullsLast (s : spec) : spec =
      {colName = #colName s, desc = #desc s, nullsLast = true}
  end

  (* ---- Internal helpers ---- *)

  fun buildColIndex (cols : Col.col_data vector) : int StringMap.map =
    let
      val n = Vector.length cols
      fun go (i, m) =
        if i >= n then m
        else
          let
            val nm = Col.dataName (Vector.sub (cols, i))
          in
            if StringMap.member (m, nm) then
              raise Col.SchemaError ("duplicate column name: '" ^ nm ^ "'")
            else
              go (i + 1, StringMap.insert (m, nm, i))
          end
    in
      go (0, StringMap.empty)
    end

  fun findColIdx (m : int StringMap.map, nm : string) : int =
    case StringMap.find (m, nm) of
      SOME idx => idx
    | NONE => raise Col.ColumnNotFound ("column '" ^ nm ^ "' not found")

  fun lookupCol (cols : Col.col_data vector, m : int StringMap.map) (nm : string) : Col.col_data =
    Vector.sub (cols, findColIdx (m, nm))

  fun mixHash (h1 : word, h2 : word) : word =
    let
      val w1 = Word64.fromLarge (Word.toLarge h1)
      val w2 = Word64.fromLarge (Word.toLarge h2)
      val z = Word64.xorb (w1, Word64.+ (w2, Word64.+ (0wx9e3779b97f4a7c15,
                Word64.+ (Word64.<< (w1, 0w6), Word64.>> (w1, 0w2)))))
    in
      Word.fromLarge (Word64.toLarge z)
    end

  fun hashRowAt (cols : Col.col_data vector, idxs : int vector, r : int) : word =
    let
      val k = Vector.length idxs
      fun go (i, acc) =
        if i >= k then acc
        else
          let
            val cd = Vector.sub (cols, Vector.sub (idxs, i))
          in
            go (i + 1, mixHash (acc, Col.hashAt (cd, r)))
          end
    in
      go (0, 0wx517cc1b7)
    end

  fun compareRowsAt (cols1 : Col.col_data vector, idxs1 : int vector, r1 : int,
                     cols2 : Col.col_data vector, idxs2 : int vector, r2 : int) : order =
    let
      val k = Vector.length idxs1
      fun go i =
        if i >= k then EQUAL
        else
          let
            val c1 = Vector.sub (cols1, Vector.sub (idxs1, i))
            val c2 = Vector.sub (cols2, Vector.sub (idxs2, i))
          in
            case Col.compareCross (c1, r1, c2, r2) of
              EQUAL => go (i + 1)
            | ord => ord
          end
    in
      go 0
    end

  fun compareSameColsAt (cols : Col.col_data vector, idxs : int vector, r1 : int, r2 : int) : order =
    let
      val k = Vector.length idxs
      fun go i =
        if i >= k then EQUAL
        else
          let
            val c = Vector.sub (cols, Vector.sub (idxs, i))
          in
            case Col.compareAt (c, r1, r2) of
              EQUAL => go (i + 1)
            | ord => ord
          end
    in
      go 0
    end

  fun nextPow2 (n : int) : int =
    let
      fun go p = if p >= n then p else go (p * 2)
    in
      go 16
    end

  fun buildHashIndexRaw (cols : Col.col_data vector, nrows : int,
                         colIndex : int StringMap.map, colNames : string list) : hash_index =
    let
      val colIdxs = Vector.fromList (List.map (fn nm => findColIdx (colIndex, nm)) colNames)
      val cap = nextPow2 (Int.max (16, nrows * 2))
      val mask = Word.fromInt (cap - 1)
      val buckets = Array.array (cap, [])
      fun insertAll r =
        if r >= nrows then ()
        else
          let
            val h = hashRowAt (cols, colIdxs, r)
            val b = Word.toInt (Word.andb (h, mask))
          in
            Array.update (buckets, b, r :: Array.sub (buckets, b));
            insertAll (r + 1)
          end
      fun revBuckets b =
        if b >= cap then ()
        else (Array.update (buckets, b, List.rev (Array.sub (buckets, b))); revBuckets (b + 1))
    in
      insertAll 0;
      revBuckets 0;
      {colNames = colNames, colIdxs = colIdxs, buckets = buckets, mask = mask}
    end

  fun findCachedHashIndex (cache : index_cache, colNames : string list) : hash_index option =
    List.find (fn hi => #colNames hi = colNames) (#hashIdxs cache)

  fun getOrBuildHashIndex (Rel r : t, colNames : string list) : hash_index =
    case findCachedHashIndex (!(#indexes r), colNames) of
      SOME hi => hi
    | NONE =>
        let
          val hi = buildHashIndexRaw (#columns r, #nrows r, #colIndex r, colNames)
          val cur = !(#indexes r)
        in
          (#indexes r) := {hashIdxs = hi :: #hashIdxs cur, ordIdxs = #ordIdxs cur};
          hi
        end

  fun probeHashIndex (hi : hash_index, relCols : Col.col_data vector,
                      probeCols : Col.col_data vector, probeIdxs : int vector, probeRow : int) : int list =
    let
      val h = hashRowAt (probeCols, probeIdxs, probeRow)
      val b = Word.toInt (Word.andb (h, #mask hi))
      val cand = Array.sub (#buckets hi, b)
    in
      List.filter (fn r =>
        compareRowsAt (relCols, #colIdxs hi, r, probeCols, probeIdxs, probeRow) = EQUAL) cand
    end

  fun buildOrdIndexRaw (cols : Col.col_data vector, nrows : int,
                        colIndex : int StringMap.map, colName : string) : ord_index =
    let
      val colIdx = findColIdx (colIndex, colName)
      val cd = Vector.sub (cols, colIdx)
      val arr = Array.tabulate (nrows, fn i => i)
      val () = ArraySort.sort (fn (i, j) => Col.compareAt (cd, i, j)) arr
    in
      {colName = colName, colIdx = colIdx, sortedRows = Array.vector arr}
    end

  fun getOrBuildOrdIndex (Rel r : t, colName : string) : ord_index =
    case List.find (fn oi => #colName oi = colName) (#ordIdxs (!(#indexes r))) of
      SOME oi => oi
    | NONE =>
        let
          val oi = buildOrdIndexRaw (#columns r, #nrows r, #colIndex r, colName)
          val cur = !(#indexes r)
        in
          (#indexes r) := {hashIdxs = #hashIdxs cur, ordIdxs = oi :: #ordIdxs cur};
          oi
        end

  fun universeOfCols (cols : Col.col_data vector) : FdSet.attr_set =
    FdSet.setFromList (List.tabulate (Vector.length cols, fn i => Col.dataName (Vector.sub (cols, i))))

  fun allColNames (cols : Col.col_data vector) : string list =
    List.tabulate (Vector.length cols, fn i => Col.dataName (Vector.sub (cols, i)))

  fun checkRejectNaN (cols : Col.col_data vector, nrows : int,
                      colIndex : int StringMap.map, keyCols : string list) : unit =
    let
      val idxs = List.map (fn nm => findColIdx (colIndex, nm)) keyCols
      fun checkCol ci =
        let
          val cd = Vector.sub (cols, ci)
          fun go r =
            if r >= nrows then ()
            else (Col.checkNotNaNAt (cd, r); go (r + 1))
        in
          go 0
        end
    in
      List.app checkCol idxs
    end

  (* Deduplicate rows (set semantics) and enforce all FDs (D6 KeyConflict) + rejectNaN. *)
  fun normalizeSet (cols : Col.col_data vector, nrows : int, fds : FdSet.t,
                    colIndex : int StringMap.map, rejectNaNFlag : bool) : t =
    let
      val colNames = allColNames cols
      val universe = FdSet.setFromList colNames
      val fdList = FdSet.toList fds
      val () =
        if rejectNaNFlag then
          let
            val keyNames =
              if List.null fdList then colNames
              else
                let
                  val lhsUnion = List.foldl (fn ({lhs, ...}, acc) => FdSet.setUnion (lhs, acc))
                                            (FdSet.setFromList []) fdList
                in
                  FdSet.setToList lhsUnion
                end
          in
            checkRejectNaN (cols, nrows, colIndex, keyNames)
          end
        else ()
      val allIdxs = Vector.tabulate (Vector.length cols, fn i => i)
      (* Deduplicate full rows in first-seen order using hash table. *)
      val cap = nextPow2 (Int.max (16, nrows * 2))
      val mask = Word.fromInt (cap - 1)
      val buckets = Array.array (cap, [])
      val keepRev = ref []
      fun scanRows r =
        if r >= nrows then ()
        else
          let
            val h = hashRowAt (cols, allIdxs, r)
            val b = Word.toInt (Word.andb (h, mask))
            val cands = Array.sub (buckets, b)
            val dup = List.exists (fn r0 => compareSameColsAt (cols, allIdxs, r0, r) = EQUAL) cands
          in
            if dup then scanRows (r + 1)
            else (
              Array.update (buckets, b, r :: cands);
              keepRev := r :: !keepRev;
              scanRows (r + 1)
            )
          end
      val () = scanRows 0
      val keepVec = Vector.fromList (List.rev (!keepRev))
      val nKeep = Vector.length keepVec
      val cols' =
        if nKeep = nrows then cols
        else Vector.map (fn cd => Col.take (cd, keepVec)) cols
      (* Enforce every FD in fds on deduplicated rows. *)
      val () = List.app (fn {lhs, rhs} =>
        let
          val lhsList = FdSet.setToList lhs
          val rhsList = FdSet.setToList rhs
          val lhsIdxs = Vector.fromList (List.map (fn nm => findColIdx (colIndex, nm)) lhsList)
          val rhsIdxs = Vector.fromList (List.map (fn nm => findColIdx (colIndex, nm)) rhsList)
          val fCap = nextPow2 (Int.max (16, nKeep * 2))
          val fMask = Word.fromInt (fCap - 1)
          val fBuckets = Array.array (fCap, [])
          fun checkRow r =
            if r >= nKeep then ()
            else
              let
                val h = hashRowAt (cols', lhsIdxs, r)
                val b = Word.toInt (Word.andb (h, fMask))
                val cands = Array.sub (fBuckets, b)
                fun checkCands [] =
                      (Array.update (fBuckets, b, r :: cands); checkRow (r + 1))
                  | checkCands (r0 :: rest) =
                      if compareSameColsAt (cols', lhsIdxs, r0, r) = EQUAL then
                        if compareSameColsAt (cols', rhsIdxs, r0, r) = EQUAL then
                          checkCands rest
                        else
                          raise KeyConflict ("FD violation on {"
                                             ^ String.concatWith ", " lhsList ^ "} -> {"
                                             ^ String.concatWith ", " rhsList ^ "}")
                      else checkCands rest
              in
                checkCands cands
              end
        in
          if nKeep > 1 then checkRow 0 else ()
        end) fdList
      val _ = universe
    in
      Rel {
        columns = cols',
        nrows = nKeep,
        fds = fds,
        colIndex = colIndex,
        indexes = ref (emptyCache ()),
        rejectNaN = rejectNaNFlag
      }
    end

  fun takeRows (Rel r : t, keepIdxs : int vector, newFds : FdSet.t) : t =
    let
      val cols' = Vector.map (fn cd => Col.take (cd, keepIdxs)) (#columns r)
    in
      Rel {
        columns = cols',
        nrows = Vector.length keepIdxs,
        fds = newFds,
        colIndex = #colIndex r,
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN r
      }
    end

  (* ---- Construction & row/cell helpers ---- *)

  fun emptyWithFds (cols : Col.any_col list, fds : FdSet.t) : t =
    let
      val colDatas = Vector.fromList (List.map Col.emptyData cols)
      val colIdx = buildColIndex colDatas
      val u = universeOfCols colDatas
      val () = List.app (fn {lhs, rhs} =>
        if FdSet.setSubset (lhs, u) andalso FdSet.setSubset (rhs, u) then ()
        else raise Col.SchemaError "FD references column not in relation schema") (FdSet.toList fds)
    in
      Rel {
        columns = colDatas,
        nrows = 0,
        fds = FdSet.canonicalCover fds,
        colIndex = colIdx,
        indexes = ref (emptyCache ()),
        rejectNaN = false
      }
    end

  fun empty (cols : Col.any_col list) : t =
    emptyWithFds (cols, FdSet.empty)

  fun emptyWithKey (cols : Col.any_col list, keyCols : Col.any_col list) : t =
    let
      val u = FdSet.setFromList (List.map Col.anyName cols)
      val k = FdSet.setFromList (List.map Col.anyName keyCols)
    in
      emptyWithFds (cols, FdSet.fromKeys {universe = u, keys = [k]})
    end

  fun fromColumnsWithFds (cols : Col.col_data list, fds : FdSet.t) : t =
    let
      val vec = Vector.fromList cols
      val n = Vector.length vec
      val nrows =
        if n = 0 then 0
        else Col.dataLen (Vector.sub (vec, 0))
      val () = Vector.app (fn cd =>
        if Col.dataLen cd <> nrows then
          raise Col.LengthMismatch ("column '" ^ Col.dataName cd ^ "' has length "
                                    ^ Int.toString (Col.dataLen cd) ^ ", expected " ^ Int.toString nrows)
        else ()) vec
      val colIdx = buildColIndex vec
      val u = universeOfCols vec
      val () = List.app (fn {lhs, rhs} =>
        if FdSet.setSubset (lhs, u) andalso FdSet.setSubset (rhs, u) then ()
        else raise Col.SchemaError "FD references column not in relation schema") (FdSet.toList fds)
    in
      normalizeSet (vec, nrows, FdSet.canonicalCover fds, colIdx, false)
    end

  fun fromColumns (cols : Col.col_data list) : t =
    fromColumnsWithFds (cols, FdSet.empty)

  fun fromColumnsWithKey (cols : Col.col_data list, keyCols : Col.any_col list) : t =
    let
      val u = FdSet.setFromList (List.map Col.dataName cols)
      val k = FdSet.setFromList (List.map Col.anyName keyCols)
    in
      fromColumnsWithFds (cols, FdSet.fromKeys {universe = u, keys = [k]})
    end

  fun bind (c : 'a Col.col, v : 'a) : cell_val =
    Col.fromList c [v]

  fun bindOpt (c : 'a Col.col, v : 'a option) : cell_val =
    Col.fromOptList c [v]

  fun singleton (vals : cell_val list) : t =
    fromColumns vals

  fun assign (c : 'a Col.col, e : 'a Expr.expr) : assign =
    {targetName = Col.name c,
     evalCol = fn lookup => fn n =>
       let
         val ev = Expr.compile e lookup
       in
         Col.tabulateOpt c n ev
       end}

  fun get (c : 'a Col.col, r : row) : 'a =
    let
      val cd = lookupCol (#columns r, #colIndex r) (Col.name c)
    in
      Col.get c (cd, #rowIdx r)
    end

  fun getOpt (c : 'a Col.col, r : row) : 'a option =
    let
      val cd = lookupCol (#columns r, #colIndex r) (Col.name c)
    in
      Col.getOpt c (cd, #rowIdx r)
    end

  fun rows (Rel r : t) : row list =
    List.tabulate (#nrows r, fn i => {columns = #columns r, colIndex = #colIndex r, rowIdx = i})

  fun orderedRows (Ordered r : ordered) : row list =
    List.tabulate (#nrows r, fn i => {columns = #columns r, colIndex = #colIndex r, rowIdx = i})

  (* ---- Metadata & FD algebra ---- *)

  fun size (Rel r : t) : int = #nrows r
  fun nrows (Rel r : t) : int = #nrows r
  fun ncols (Rel r : t) : int = Vector.length (#columns r)
  fun isEmpty (Rel r : t) : bool = #nrows r = 0

  fun schemaOfCols (cols : Col.col_data vector) : (string * string) list =
    List.tabulate (Vector.length cols, fn i =>
      let val cd = Vector.sub (cols, i)
      in (Col.dataName cd, Col.kindToString (Col.dataKind cd)) end)

  fun schema (Rel r : t) : (string * string) list = schemaOfCols (#columns r)
  fun columnNames (Rel r : t) : string list = allColNames (#columns r)
  fun hasColumn (Rel r : t, nm : string) : bool = StringMap.member (#colIndex r, nm)
  fun colData (Rel r : t, nm : string) : Col.col_data = lookupCol (#columns r, #colIndex r) nm
  fun colDataOpt (Rel r : t, nm : string) : Col.col_data option =
    case StringMap.find (#colIndex r, nm) of
      NONE => NONE
    | SOME idx => SOME (Vector.sub (#columns r, idx))

  fun fds (Rel r : t) : FdSet.t = #fds r

  fun withFds (newFds : FdSet.t) (Rel r : t) : t =
    let
      val u = universeOfCols (#columns r)
      val () = List.app (fn {lhs, rhs} =>
        if FdSet.setSubset (lhs, u) andalso FdSet.setSubset (rhs, u) then ()
        else raise Col.SchemaError "FD references column not in relation schema") (FdSet.toList newFds)
    in
      normalizeSet (#columns r, #nrows r, FdSet.canonicalCover newFds, #colIndex r, #rejectNaN r)
    end

  fun withKey (keyCols : Col.any_col list) (Rel r : t) : t =
    let
      val u = universeOfCols (#columns r)
      val k = FdSet.setFromList (List.map Col.anyName keyCols)
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) (FdSet.setToList k)
      val newFds = FdSet.canonicalCover (FdSet.fromList (FdSet.toList (FdSet.fromKeys {universe = u, keys = [k]}) @ FdSet.toList (#fds r)))
    in
      normalizeSet (#columns r, #nrows r, newFds, #colIndex r, #rejectNaN r)
    end

  fun candidateKeys (Rel r : t) : FdSet.attr_set list =
    FdSet.candidateKeys {universe = universeOfCols (#columns r), fds = #fds r, maxKeys = 64}

  fun isBcnf (Rel r : t) : bool =
    FdSet.isBcnf {universe = universeOfCols (#columns r), fds = #fds r}

  fun is3nf (Rel r : t) : bool =
    FdSet.is3nf {universe = universeOfCols (#columns r), fds = #fds r}

  fun rejectNaN (flag : bool) (Rel r : t) : t =
    normalizeSet (#columns r, #nrows r, #fds r, #colIndex r, flag)

  fun isRejectNaN (Rel r : t) : bool = #rejectNaN r

  (* ---- Lazy memoized index control ---- *)

  fun buildIndex (rel : t, colNames : string list) : t =
    (ignore (getOrBuildHashIndex (rel, colNames)); rel)

  fun buildOrderedIndex (rel : t, colNames : string list) : t =
    (List.app (fn nm => ignore (getOrBuildOrdIndex (rel, nm))) colNames; rel)

  fun cachedIndexes (Rel r : t) : string list list =
    let
      val hs = List.map #colNames (#hashIdxs (!(#indexes r)))
      val os = List.map (fn oi => [#colName oi]) (#ordIdxs (!(#indexes r)))
    in
      hs @ os
    end

  (* ---- OLTP lookups & D6 conflict-aware mutations ---- *)

  fun alignCellsToCols (rel : t, cells : cell_val list) : Col.col_data vector =
    let
      val Rel r = rel
      val cellMap =
        List.foldl (fn (cd, m) => StringMap.insert (m, Col.dataName cd, cd))
          StringMap.empty cells
      val ncols = Vector.length (#columns r)
      val () =
        if StringMap.numItems cellMap <> ncols orelse List.length cells <> ncols then
          raise Col.SchemaError "row cells do not match relation schema arity"
        else ()
    in
      Vector.tabulate (ncols, fn i =>
        let
          val targetCd = Vector.sub (#columns r, i)
          val nm = Col.dataName targetCd
        in
          case StringMap.find (cellMap, nm) of
            NONE => raise Col.SchemaError ("missing cell for column '" ^ nm ^ "'")
          | SOME cd =>
              if Col.dataLen cd <> 1 then
                raise Col.LengthMismatch ("cell_val for '" ^ nm ^ "' must have length 1")
              else if Col.dataPrismId cd <> Col.dataPrismId targetCd then
                raise Col.TypeMismatch ("type mismatch for column '" ^ nm ^ "'")
              else cd
        end)
    end

  fun matchingRowIdxs (rel as Rel r : t, keyCells : cell_val list) : int list =
    let
      val keyNames = List.map Col.dataName keyCells
      val () = List.app (fn cd =>
        let
          val idx = findColIdx (#colIndex r, Col.dataName cd)
          val relCd = Vector.sub (#columns r, idx)
        in
          if Col.dataLen cd <> 1 then raise Col.LengthMismatch "key cell must have length 1"
          else if Col.dataPrismId cd <> Col.dataPrismId relCd then
            raise Col.TypeMismatch ("key type mismatch on '" ^ Col.dataName cd ^ "'")
          else if #rejectNaN r then Col.checkNotNaNAt (cd, 0)
          else ()
        end) keyCells
      val hi = getOrBuildHashIndex (rel, keyNames)
      val probeCols = Vector.fromList keyCells
      val probeIdxs = Vector.tabulate (Vector.length probeCols, fn i => i)
    in
      probeHashIndex (hi, #columns r, probeCols, probeIdxs, 0)
    end

  fun member (keyCells : cell_val list) (rel : t) : bool =
    not (List.null (matchingRowIdxs (rel, keyCells)))

  fun lookup (keyCells : cell_val list) (rel as Rel r : t) : t =
    let
      val matches = matchingRowIdxs (rel, keyCells)
    in
      takeRows (rel, Vector.fromList matches, #fds r)
    end

  fun lookupOne (keyCells : cell_val list) (rel as Rel r : t) : row option =
    case matchingRowIdxs (rel, keyCells) of
      [] => NONE
    | i :: _ => SOME {columns = #columns r, colIndex = #colIndex r, rowIdx = i}

  fun rangeLookup {col : Col.any_col, lo : cell_val option, hi : cell_val option,
                   inclusiveLo : bool, inclusiveHi : bool} (rel as Rel r : t) : t =
    let
      val nm = Col.anyName col
      val oi = getOrBuildOrdIndex (rel, nm)
      val cd = Vector.sub (#columns r, #colIdx oi)
      val sorted = #sortedRows oi
      val n = Vector.length sorted
      val () =
        case lo of
          SOME lcd =>
            if Col.dataPrismId lcd <> Col.dataPrismId cd then
              raise Col.TypeMismatch ("rangeLookup lo type mismatch on '" ^ nm ^ "'")
            else ()
        | NONE => ()
      val () =
        case hi of
          SOME hcd =>
            if Col.dataPrismId hcd <> Col.dataPrismId cd then
              raise Col.TypeMismatch ("rangeLookup hi type mismatch on '" ^ nm ^ "'")
            else ()
        | NONE => ()
      fun bsearchStart () =
        case lo of
          NONE =>
            (* skip leading nulls if lo not specified? Standard range excludes nulls unless requested *)
            let
              fun skipNulls (l, r) =
                if l >= r then l
                else
                  let val m = Int.quot (l + r, 2)
                  in if Col.isNullAt (cd, Vector.sub (sorted, m)) then skipNulls (m + 1, r)
                     else skipNulls (l, m)
                  end
            in
              skipNulls (0, n)
            end
        | SOME lcd =>
            let
              fun go (l, r) =
                if l >= r then l
                else
                  let
                    val m = Int.quot (l + r, 2)
                    val rowM = Vector.sub (sorted, m)
                    val ord = Col.compareCross (cd, rowM, lcd, 0)
                    val goRight =
                      if inclusiveLo then ord = LESS
                      else ord <> GREATER
                  in
                    if goRight then go (m + 1, r) else go (l, m)
                  end
            in
              go (0, n)
            end
      fun bsearchEnd () =
        case hi of
          NONE => n
        | SOME hcd =>
            let
              fun go (l, r) =
                if l >= r then l
                else
                  let
                    val m = Int.quot (l + r, 2)
                    val rowM = Vector.sub (sorted, m)
                    val ord = Col.compareCross (cd, rowM, hcd, 0)
                    val goRight =
                      if inclusiveHi then ord <> GREATER
                      else ord = LESS
                  in
                    if goRight then go (m + 1, r) else go (l, m)
                  end
            in
              go (0, n)
            end
      val startIdx = bsearchStart ()
      val endIdx = Int.max (startIdx, bsearchEnd ())
      val keep = Vector.tabulate (endIdx - startIdx, fn k => Vector.sub (sorted, startIdx + k))
    in
      takeRows (rel, keep, #fds r)
    end

  fun primaryKeyCols (Rel r : t) : string list =
    case FdSet.toList (#fds r) of
      [] => allColNames (#columns r)
    | _ =>
        case FdSet.candidateKeys {universe = universeOfCols (#columns r), fds = #fds r, maxKeys = 1} of
          k :: _ => FdSet.setToList k
        | [] => allColNames (#columns r)

  fun appendRowCols (cols : Col.col_data vector, rowCols : Col.col_data vector) : Col.col_data vector =
    Vector.tabulate (Vector.length cols, fn i =>
      Col.concat [Vector.sub (cols, i), Vector.sub (rowCols, i)])

  fun replaceRowCols (cols : Col.col_data vector, nrows : int, targetRow : int,
                      rowCols : Col.col_data vector) : Col.col_data vector =
    let
      val pre = Vector.tabulate (targetRow, fn i => i)
      val post = Vector.tabulate (nrows - targetRow - 1, fn i => targetRow + 1 + i)
    in
      Vector.tabulate (Vector.length cols, fn c =>
        let
          val cd = Vector.sub (cols, c)
          val rep = Vector.sub (rowCols, c)
          val parts =
            (if targetRow > 0 then [Col.take (cd, pre)] else [])
            @ [rep]
            @ (if targetRow + 1 < nrows then [Col.take (cd, post)] else [])
        in
          Col.concat parts
        end)
    end

  fun checkRowFdsAgainstRel (rel as Rel r : t, rowCols : Col.col_data vector, skipRowOpt : int option) : unit =
    let
      val allIdxs = Vector.tabulate (Vector.length (#columns r), fn i => i)
      val () =
        if #rejectNaN r then
          let
            val fdList = FdSet.toList (#fds r)
            val keyNames =
              if List.null fdList then allColNames (#columns r)
              else FdSet.setToList (List.foldl (fn ({lhs, ...}, acc) => FdSet.setUnion (lhs, acc))
                                               (FdSet.setFromList []) fdList)
          in
            List.app (fn nm =>
              Col.checkNotNaNAt (Vector.sub (rowCols, findColIdx (#colIndex r, nm)), 0)) keyNames
          end
        else ()
    in
      List.app (fn {lhs, rhs} =>
        let
          val lhsList = FdSet.setToList lhs
          val rhsList = FdSet.setToList rhs
          val lhsIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex r, nm)) lhsList)
          val rhsIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex r, nm)) rhsList)
          val hi = getOrBuildHashIndex (rel, lhsList)
          val cands = probeHashIndex (hi, #columns r, rowCols, lhsIdxs, 0)
        in
          List.app (fn cr =>
            case skipRowOpt of
              SOME sr => if sr = cr then () else
                if compareRowsAt (#columns r, rhsIdxs, cr, rowCols, rhsIdxs, 0) = EQUAL then ()
                else raise KeyConflict ("key/FD conflict on {" ^ String.concatWith ", " lhsList ^ "}")
            | NONE =>
                if compareRowsAt (#columns r, rhsIdxs, cr, rowCols, rhsIdxs, 0) = EQUAL then ()
                else raise KeyConflict ("key/FD conflict on {" ^ String.concatWith ", " lhsList ^ "}")) cands
        end) (FdSet.toList (#fds r))
    end

  fun insertRow (cells : cell_val list) (rel as Rel r : t) : t =
    let
      val rowCols = alignCellsToCols (rel, cells)
      val pkCols = primaryKeyCols rel
      val pkIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex r, nm)) pkCols)
      val hi = getOrBuildHashIndex (rel, pkCols)
      val () =
        if #rejectNaN r then
          List.app (fn nm => Col.checkNotNaNAt (Vector.sub (rowCols, findColIdx (#colIndex r, nm)), 0)) pkCols
        else ()
      val cands = probeHashIndex (hi, #columns r, rowCols, pkIdxs, 0)
      val allIdxs = Vector.tabulate (Vector.length (#columns r), fn i => i)
    in
      case cands of
        r0 :: _ =>
          if compareRowsAt (#columns r, allIdxs, r0, rowCols, allIdxs, 0) = EQUAL then
            rel
          else
            raise KeyConflict ("insertRow collision on key (" ^ String.concatWith ", " pkCols ^ ")")
      | [] =>
          let
            val () = checkRowFdsAgainstRel (rel, rowCols, NONE)
            val cols' = appendRowCols (#columns r, rowCols)
          in
            Rel {
              columns = cols',
              nrows = #nrows r + 1,
              fds = #fds r,
              colIndex = #colIndex r,
              indexes = ref (emptyCache ()),
              rejectNaN = #rejectNaN r
            }
          end
    end

  fun upsertRow (cells : cell_val list) (rel as Rel r : t) : t =
    let
      val rowCols = alignCellsToCols (rel, cells)
      val pkCols = primaryKeyCols rel
      val pkIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex r, nm)) pkCols)
      val hi = getOrBuildHashIndex (rel, pkCols)
      val () =
        if #rejectNaN r then
          List.app (fn nm => Col.checkNotNaNAt (Vector.sub (rowCols, findColIdx (#colIndex r, nm)), 0)) pkCols
        else ()
    in
      case probeHashIndex (hi, #columns r, rowCols, pkIdxs, 0) of
        r0 :: _ =>
          let
            val () = checkRowFdsAgainstRel (rel, rowCols, SOME r0)
            val cols' = replaceRowCols (#columns r, #nrows r, r0, rowCols)
          in
            Rel {
              columns = cols',
              nrows = #nrows r,
              fds = #fds r,
              colIndex = #colIndex r,
              indexes = ref (emptyCache ()),
              rejectNaN = #rejectNaN r
            }
          end
      | [] =>
          let
            val () = checkRowFdsAgainstRel (rel, rowCols, NONE)
            val cols' = appendRowCols (#columns r, rowCols)
          in
            Rel {
              columns = cols',
              nrows = #nrows r + 1,
              fds = #fds r,
              colIndex = #colIndex r,
              indexes = ref (emptyCache ()),
              rejectNaN = #rejectNaN r
            }
          end
    end

  fun insertWith (merge : row * row -> cell_val list) (cells : cell_val list) (rel as Rel r : t) : t =
    let
      val rowCols = alignCellsToCols (rel, cells)
      val pkCols = primaryKeyCols rel
      val pkIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex r, nm)) pkCols)
      val hi = getOrBuildHashIndex (rel, pkCols)
    in
      case probeHashIndex (hi, #columns r, rowCols, pkIdxs, 0) of
        r0 :: _ =>
          let
            val oldRow : row = {columns = #columns r, colIndex = #colIndex r, rowIdx = r0}
            val newRow : row = {columns = rowCols, colIndex = #colIndex r, rowIdx = 0}
            val merged = merge (oldRow, newRow)
            val mergedCols = alignCellsToCols (rel, merged)
            val () = checkRowFdsAgainstRel (rel, mergedCols, SOME r0)
            val cols' = replaceRowCols (#columns r, #nrows r, r0, mergedCols)
          in
            Rel {
              columns = cols',
              nrows = #nrows r,
              fds = #fds r,
              colIndex = #colIndex r,
              indexes = ref (emptyCache ()),
              rejectNaN = #rejectNaN r
            }
          end
      | [] =>
          let
            val () = checkRowFdsAgainstRel (rel, rowCols, NONE)
            val cols' = appendRowCols (#columns r, rowCols)
          in
            Rel {
              columns = cols',
              nrows = #nrows r + 1,
              fds = #fds r,
              colIndex = #colIndex r,
              indexes = ref (emptyCache ()),
              rejectNaN = #rejectNaN r
            }
          end
    end

  fun checkCompatibleSchemas (r1 : t, r2 : t) : Col.col_data vector =
    let
      val Rel a = r1
      val Rel b = r2
      val na = Vector.length (#columns a)
      val nb = Vector.length (#columns b)
      val () = if na <> nb then raise Col.SchemaError "schema arity mismatch" else ()
    in
      Vector.tabulate (na, fn i =>
        let
          val c1 = Vector.sub (#columns a, i)
          val nm = Col.dataName c1
          val c2 = lookupCol (#columns b, #colIndex b) nm
        in
          if Col.dataPrismId c1 <> Col.dataPrismId c2 then
            raise Col.TypeMismatch ("column '" ^ nm ^ "' type mismatch")
          else c2
        end)
    end

  fun insert (base as Rel a : t, extra as Rel b : t) : t =
    let
      val alignedB = checkCompatibleSchemas (base, extra)
      val combinedCols = Vector.tabulate (Vector.length (#columns a), fn i =>
        Col.concat [Vector.sub (#columns a, i), Vector.sub (alignedB, i)])
    in
      normalizeSet (combinedCols, #nrows a + #nrows b, #fds a, #colIndex a, #rejectNaN a)
    end

  fun upsert (base as Rel a : t, extra as Rel b : t) : t =
    let
      val alignedB = checkCompatibleSchemas (base, extra)
      val pkCols = primaryKeyCols base
      val pkIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) pkCols)
      val bRows = #nrows b
      (* Build hash table of keys in extra so base rows overwritten by extra are dropped. *)
      val hiB = buildHashIndexRaw (alignedB, bRows, #colIndex a, pkCols)
      val aKeep =
        let
          fun go (i, acc) =
            if i >= #nrows a then Vector.fromList (List.rev acc)
            else
              case probeHashIndex (hiB, alignedB, #columns a, pkIdxs, i) of
                [] => go (i + 1, i :: acc)
              | _ => go (i + 1, acc)
        in
          go (0, [])
        end
      val keptA = Vector.map (fn cd => Col.take (cd, aKeep)) (#columns a)
      val combined = Vector.tabulate (Vector.length keptA, fn i =>
        Col.concat [Vector.sub (keptA, i), Vector.sub (alignedB, i)])
    in
      normalizeSet (combined, Vector.length aKeep + bRows, #fds a, #colIndex a, #rejectNaN a)
    end

  fun delete (pred : bool Expr.expr) (rel as Rel r : t) : t =
    let
      val ev = Expr.compile pred (lookupCol (#columns r, #colIndex r))
      val n = #nrows r
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case ev i of
            SOME true => go (i + 1, acc)
          | _ => go (i + 1, i :: acc)
      val keep = go (0, [])
    in
      takeRows (rel, keep, #fds r)
    end

  fun deleteByKey (keyCells : cell_val list) (rel as Rel r : t) : t =
    let
      val matches = matchingRowIdxs (rel, keyCells)
    in
      if List.null matches then rel
      else
        let
          val matchArr = Array.array (#nrows r, false)
          val () = List.app (fn idx => Array.update (matchArr, idx, true)) matches
          fun go (i, acc) =
            if i >= #nrows r then Vector.fromList (List.rev acc)
            else if Array.sub (matchArr, i) then go (i + 1, acc)
            else go (i + 1, i :: acc)
        in
          takeRows (rel, go (0, []), #fds r)
        end
    end

  fun update (pred : bool Expr.expr, assigns : assign list) (rel as Rel r : t) : t =
    let
      val n = #nrows r
      val lookup = lookupCol (#columns r, #colIndex r)
      val ev = Expr.compile pred lookup
      val maskArr = Array.tabulate (n, fn i => case ev i of SOME true => true | _ => false)
      val newColsMap =
        List.foldl (fn (asgn, m) =>
          let
            val nm = #targetName asgn
            val oldCd = lookup nm
            val evald = #evalCol asgn lookup n
            val () =
              if Col.dataPrismId oldCd <> Col.dataPrismId evald then
                raise Col.TypeMismatch ("update target '" ^ nm ^ "' type mismatch")
              else ()
            val mergedIdxs =
              Vector.tabulate (n, fn i => if Array.sub (maskArr, i) then n + i else i)
            val combined = Col.concat [oldCd, evald]
            val finalCd = Col.take (combined, mergedIdxs)
          in
            StringMap.insert (m, nm, finalCd)
          end) StringMap.empty assigns
      val cols' = Vector.map (fn cd =>
        case StringMap.find (newColsMap, Col.dataName cd) of
          SOME cd' => cd'
        | NONE => cd) (#columns r)
    in
      normalizeSet (cols', n, #fds r, #colIndex r, #rejectNaN r)
    end

  (* ---- Core Relational Algebra ---- *)

  fun select (pred : bool Expr.expr) (rel as Rel r : t) : t =
    let
      val ev = Expr.compile pred (lookupCol (#columns r, #colIndex r))
      val n = #nrows r
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case ev i of
            SOME true => go (i + 1, i :: acc)
          | _ => go (i + 1, acc)
      val keep = go (0, [])
      val hints = Expr.selectHints pred
      val fds' = FdSet.propagateSelect (#fds r, hints)
    in
      takeRows (rel, keep, fds')
    end

  fun selectFn (pred : row -> bool) (rel as Rel r : t) : t =
    let
      val n = #nrows r
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val rw : row = {columns = #columns r, colIndex = #colIndex r, rowIdx = i}
          in if pred rw then go (i + 1, i :: acc) else go (i + 1, acc) end
    in
      takeRows (rel, go (0, []), #fds r)
    end

  fun projectNames (names : string list) (Rel r : t) : t =
    let
      val u = universeOfCols (#columns r)
      val keepSet = FdSet.setFromList names
      val fds' = FdSet.propagateProject {universe = u, keep = keepSet, fds = #fds r}
      val seen = ref StringMap.empty
      val projCols =
        List.map (fn nm =>
          if StringMap.member (!seen, nm) then
            raise Col.SchemaError ("duplicate column in project: '" ^ nm ^ "'")
          else (
            seen := StringMap.insert (!seen, nm, ());
            lookupCol (#columns r, #colIndex r) nm
          )) names
      val colsVec = Vector.fromList projCols
      val colIdx' = buildColIndex colsVec
    in
      normalizeSet (colsVec, #nrows r, fds', colIdx', #rejectNaN r)
    end

  fun project (cols : Col.any_col list) (rel : t) : t =
    projectNames (List.map Col.anyName cols) rel

  fun rename (mapping : (string * string) list) (Rel r : t) : t =
    let
      val () = List.app (fn (oldNm, _) => ignore (findColIdx (#colIndex r, oldNm))) mapping
      val mapTbl = List.foldl (fn ((oNm, nNm), m) => StringMap.insert (m, oNm, nNm))
                              StringMap.empty mapping
      val cols' = Vector.map (fn cd =>
        let val nm = Col.dataName cd
        in case StringMap.find (mapTbl, nm) of
             NONE => cd
           | SOME nm' => Col.renameData (cd, nm')
        end) (#columns r)
      val colIdx' = buildColIndex cols'
      val fds' = FdSet.propagateRename {fds = #fds r, mapping = mapping}
    in
      Rel {
        columns = cols',
        nrows = #nrows r,
        fds = fds',
        colIndex = colIdx',
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN r
      }
    end

  fun extend (c : 'a Col.col, e : 'a Expr.expr) (Rel r : t) : t =
    let
      val newNm = Col.name c
      val () =
        if StringMap.member (#colIndex r, newNm) then
          raise Col.SchemaError ("extend: column '" ^ newNm ^ "' already exists")
        else ()
      val lookup = lookupCol (#columns r, #colIndex r)
      val ev = Expr.compile e lookup
      val newCd = Col.tabulateOpt c (#nrows r) ev
      val cols' = Vector.concat [#columns r, Vector.fromList [newCd]]
      val colIdx' = StringMap.insert (#colIndex r, newNm, Vector.length (#columns r))
      val fds' = FdSet.propagateExtend {
        fds = #fds r,
        deps = FdSet.setFromList (Expr.deps e),
        newAttr = newNm
      }
    in
      Rel {
        columns = cols',
        nrows = #nrows r,
        fds = fds',
        colIndex = colIdx',
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN r
      }
    end

  fun extendMany (assigns : assign list) (rel : t) : t =
    List.foldl (fn (asgn, acc as Rel r) =>
      let
        val nm = #targetName asgn
        val () =
          if StringMap.member (#colIndex r, nm) then
            raise Col.SchemaError ("extendMany: column '" ^ nm ^ "' already exists")
          else ()
        val lookup = lookupCol (#columns r, #colIndex r)
        val newCd = #evalCol asgn lookup (#nrows r)
        val cols' = Vector.concat [#columns r, Vector.fromList [newCd]]
        val colIdx' = StringMap.insert (#colIndex r, nm, Vector.length (#columns r))
      in
        Rel {
          columns = cols',
          nrows = #nrows r,
          fds = #fds r,
          colIndex = colIdx',
          indexes = ref (emptyCache ()),
          rejectNaN = #rejectNaN r
        }
      end) rel assigns

  fun withColumn (c : 'a Col.col, e : 'a Expr.expr) (rel as Rel r : t) : t =
    let
      val nm = Col.name c
      val lookup = lookupCol (#columns r, #colIndex r)
      val ev = Expr.compile e lookup
      val newCd = Col.tabulateOpt c (#nrows r) ev
      val depsSet = FdSet.setFromList (Expr.deps e)
    in
      case StringMap.find (#colIndex r, nm) of
        NONE =>
          let
            val cols' = Vector.concat [#columns r, Vector.fromList [newCd]]
            val colIdx' = StringMap.insert (#colIndex r, nm, Vector.length (#columns r))
            val fds' = FdSet.propagateExtend {fds = #fds r, deps = depsSet, newAttr = nm}
          in
            Rel {
              columns = cols',
              nrows = #nrows r,
              fds = fds',
              colIndex = colIdx',
              indexes = ref (emptyCache ()),
              rejectNaN = #rejectNaN r
            }
          end
      | SOME idx =>
          let
            val u = universeOfCols (#columns r)
            val keepOld = FdSet.setDiff (u, FdSet.setFromList [nm])
            val cleanFds = FdSet.propagateProject {universe = u, keep = keepOld, fds = #fds r}
            val fds' = FdSet.propagateExtend {fds = cleanFds, deps = depsSet, newAttr = nm}
            val cols' = Vector.tabulate (Vector.length (#columns r), fn i =>
              if i = idx then newCd else Vector.sub (#columns r, i))
          in
            normalizeSet (cols', #nrows r, fds', #colIndex r, #rejectNaN r)
          end
    end

  fun dropColumns (drops : string list) (rel as Rel r : t) : t =
    let
      val dropSet = FdSet.setFromList drops
      val keepNames = List.filter (fn nm =>
        not (FdSet.setSubset (FdSet.setFromList [nm], dropSet))) (allColNames (#columns r))
    in
      projectNames keepNames rel
    end

  fun union (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val alignedB = checkCompatibleSchemas (r1, r2)
      val na = #nrows a
      val nb = #nrows b
      val combinedCols = Vector.tabulate (Vector.length (#columns a), fn i =>
        Col.concat [Vector.sub (#columns a, i), Vector.sub (alignedB, i)])
      val u = universeOfCols (#columns a)
      (* D6: if both relations share a non-trivial candidate key / FDs, verify no key conflict *)
      val checkFds =
        if not (List.null (FdSet.toList (#fds a))) andalso FdSet.equivalent (#fds a, #fds b) then
          #fds a
        else FdSet.empty
      val _ = normalizeSet (combinedCols, na + nb, checkFds, #colIndex a, #rejectNaN a orelse #rejectNaN b)
      val outFds = FdSet.propagateUnion {universe = u, left = #fds a, right = #fds b}
    in
      normalizeSet (combinedCols, na + nb, outFds, #colIndex a, #rejectNaN a orelse #rejectNaN b)
    end

  fun difference (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val alignedB = checkCompatibleSchemas (r1, r2)
      val colNames = allColNames (#columns a)
      val hiB = buildHashIndexRaw (alignedB, #nrows b, #colIndex a, colNames)
      val allIdxs = Vector.tabulate (Vector.length (#columns a), fn i => i)
      fun go (i, acc) =
        if i >= #nrows a then Vector.fromList (List.rev acc)
        else
          case probeHashIndex (hiB, alignedB, #columns a, allIdxs, i) of
            [] => go (i + 1, i :: acc)
          | _ => go (i + 1, acc)
    in
      takeRows (r1, go (0, []), #fds a)
    end

  fun intersect (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val alignedB = checkCompatibleSchemas (r1, r2)
      val colNames = allColNames (#columns a)
      val hiB = buildHashIndexRaw (alignedB, #nrows b, #colIndex a, colNames)
      val allIdxs = Vector.tabulate (Vector.length (#columns a), fn i => i)
      fun go (i, acc) =
        if i >= #nrows a then Vector.fromList (List.rev acc)
        else
          case probeHashIndex (hiB, alignedB, #columns a, allIdxs, i) of
            [] => go (i + 1, acc)
          | _ => go (i + 1, i :: acc)
      val outFds = FdSet.canonicalCover (FdSet.fromList (FdSet.toList (#fds a) @ FdSet.toList (#fds b)))
    in
      takeRows (r1, go (0, []), outFds)
    end

  fun product (Rel a : t, Rel b : t) : t =
    let
      val () = Vector.app (fn cd =>
        if StringMap.member (#colIndex a, Col.dataName cd) then
          raise Col.SchemaError ("product: overlapping column '" ^ Col.dataName cd ^ "'")
        else ()) (#columns b)
      val na = #nrows a
      val nb = #nrows b
      val total = na * nb
      val leftTake = Vector.tabulate (total, fn k => Int.quot (k, nb))
      val rightTake = Vector.tabulate (total, fn k => Int.mod (k, nb))
      val leftCols = Vector.map (fn cd => Col.take (cd, leftTake)) (#columns a)
      val rightCols = Vector.map (fn cd => Col.take (cd, rightTake)) (#columns b)
      val cols' = Vector.concat [leftCols, rightCols]
      val colIdx' = buildColIndex cols'
      val outFds = FdSet.canonicalCover (FdSet.fromList (FdSet.toList (#fds a) @ FdSet.toList (#fds b)))
    in
      Rel {
        columns = cols',
        nrows = total,
        fds = outFds,
        colIndex = colIdx',
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN a orelse #rejectNaN b
      }
    end

  fun equijoin (pairs : (string * string) list) (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val () = List.app (fn (lc, rc) =>
        let
          val lcd = lookupCol (#columns a, #colIndex a) lc
          val rcd = lookupCol (#columns b, #colIndex b) rc
        in
          if Col.dataPrismId lcd <> Col.dataPrismId rcd then
            raise Col.TypeMismatch ("equijoin key type mismatch on (" ^ lc ^ ", " ^ rc ^ ")")
          else ()
        end) pairs
      val leftJoinNames = List.map #1 pairs
      val rightJoinNames = List.map #2 pairs
      (* Drop right join columns that have identical name to left join column. *)
      val sameNameDrops =
        List.foldl (fn ((lc, rc), s) =>
          if lc = rc then StringMap.insert (s, rc, ()) else s) StringMap.empty pairs
      val keptRightColIdxs =
        let
          fun go (i, acc) =
            if i >= Vector.length (#columns b) then List.rev acc
            else
              let
                val nm = Col.dataName (Vector.sub (#columns b, i))
              in
                if StringMap.member (sameNameDrops, nm) then go (i + 1, acc)
                else if StringMap.member (#colIndex a, nm) then
                  raise Col.SchemaError ("equijoin: overlapping non-join column '" ^ nm ^ "'")
                else go (i + 1, i :: acc)
              end
        in
          go (0, [])
        end
      val hiB = getOrBuildHashIndex (r2, rightJoinNames)
      val leftKeyIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) leftJoinNames)
      val na = #nrows a
      fun collectMatches (i, lAcc, rAcc) =
        if i >= na then (Vector.fromList (List.rev lAcc), Vector.fromList (List.rev rAcc))
        else
          let
            val ms = probeHashIndex (hiB, #columns b, #columns a, leftKeyIdxs, i)
            fun addMs ([], la, ra) = (la, ra)
              | addMs (rj :: rest, la, ra) = addMs (rest, i :: la, rj :: ra)
            val (la', ra') = addMs (ms, lAcc, rAcc)
          in
            collectMatches (i + 1, la', ra')
          end
      val (lTake, rTake) = collectMatches (0, [], [])
      val leftCols = Vector.map (fn cd => Col.take (cd, lTake)) (#columns a)
      val rightCols = Vector.fromList (List.map (fn idx =>
        Col.take (Vector.sub (#columns b, idx), rTake)) keptRightColIdxs)
      val cols' = Vector.concat [leftCols, rightCols]
      val colIdx' = buildColIndex cols'
      val fds' = FdSet.propagateJoin {left = #fds a, right = #fds b, eqPairs = pairs}
    in
      normalizeSet (cols', Vector.length lTake, fds', colIdx', #rejectNaN a orelse #rejectNaN b)
    end

  fun naturalJoin (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val shared =
        List.filter (fn nm => StringMap.member (#colIndex b, nm)) (allColNames (#columns a))
      val pairs = List.map (fn nm => (nm, nm)) shared
    in
      if List.null pairs then product (r1, r2)
      else equijoin pairs (r1, r2)
    end

  fun thetaJoin (pred : row * row -> bool) (Rel a : t, Rel b : t) : t =
    let
      val () = Vector.app (fn cd =>
        if StringMap.member (#colIndex a, Col.dataName cd) then
          raise Col.SchemaError ("thetaJoin: overlapping column '" ^ Col.dataName cd ^ "'")
        else ()) (#columns b)
      val na = #nrows a
      val nb = #nrows b
      fun collect (i, j, lAcc, rAcc) =
        if i >= na then (Vector.fromList (List.rev lAcc), Vector.fromList (List.rev rAcc))
        else if j >= nb then collect (i + 1, 0, lAcc, rAcc)
        else
          let
            val ra : row = {columns = #columns a, colIndex = #colIndex a, rowIdx = i}
            val rb : row = {columns = #columns b, colIndex = #colIndex b, rowIdx = j}
          in
            if pred (ra, rb) then collect (i, j + 1, i :: lAcc, j :: rAcc)
            else collect (i, j + 1, lAcc, rAcc)
          end
      val (lTake, rTake) = collect (0, 0, [], [])
      val leftCols = Vector.map (fn cd => Col.take (cd, lTake)) (#columns a)
      val rightCols = Vector.map (fn cd => Col.take (cd, rTake)) (#columns b)
      val cols' = Vector.concat [leftCols, rightCols]
      val colIdx' = buildColIndex cols'
      val fds' = FdSet.propagateJoin {left = #fds a, right = #fds b, eqPairs = []}
    in
      normalizeSet (cols', Vector.length lTake, fds', colIdx', #rejectNaN a orelse #rejectNaN b)
    end

  fun semiOrAnti (keepMatched : bool) (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val shared =
        List.filter (fn nm => StringMap.member (#colIndex b, nm)) (allColNames (#columns a))
      val () = List.app (fn nm =>
        let
          val c1 = lookupCol (#columns a, #colIndex a) nm
          val c2 = lookupCol (#columns b, #colIndex b) nm
        in
          if Col.dataPrismId c1 <> Col.dataPrismId c2 then
            raise Col.TypeMismatch ("semijoin/antijoin column '" ^ nm ^ "' type mismatch")
          else ()
        end) shared
      val na = #nrows a
      val nb = #nrows b
    in
      if List.null shared then
        if keepMatched then
          (if nb > 0 then r1 else takeRows (r1, Vector.fromList [], #fds a))
        else
          (if nb = 0 then r1 else takeRows (r1, Vector.fromList [], #fds a))
      else
        let
          val hiB = getOrBuildHashIndex (r2, shared)
          val leftKeyIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) shared)
          fun go (i, acc) =
            if i >= na then Vector.fromList (List.rev acc)
            else
              let
                val matched = not (List.null (probeHashIndex (hiB, #columns b, #columns a, leftKeyIdxs, i)))
                val keep = if keepMatched then matched else not matched
              in
                go (i + 1, if keep then i :: acc else acc)
              end
        in
          takeRows (r1, go (0, []), #fds a)
        end
    end

  fun semijoin (r1 : t, r2 : t) : t = semiOrAnti true (r1, r2)
  fun antijoin (r1 : t, r2 : t) : t = semiOrAnti false (r1, r2)

  fun leftJoin (pairs : (string * string) list) (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val () = List.app (fn (lc, rc) =>
        let
          val lcd = lookupCol (#columns a, #colIndex a) lc
          val rcd = lookupCol (#columns b, #colIndex b) rc
        in
          if Col.dataPrismId lcd <> Col.dataPrismId rcd then
            raise Col.TypeMismatch ("leftJoin key type mismatch on (" ^ lc ^ ", " ^ rc ^ ")")
          else ()
        end) pairs
      val leftJoinNames = List.map #1 pairs
      val rightJoinNames = List.map #2 pairs
      val sameNameDrops =
        List.foldl (fn ((lc, rc), s) =>
          if lc = rc then StringMap.insert (s, rc, ()) else s) StringMap.empty pairs
      val keptRightColIdxs =
        let
          fun go (i, acc) =
            if i >= Vector.length (#columns b) then List.rev acc
            else
              let val nm = Col.dataName (Vector.sub (#columns b, i))
              in
                if StringMap.member (sameNameDrops, nm) then go (i + 1, acc)
                else if StringMap.member (#colIndex a, nm) then
                  raise Col.SchemaError ("leftJoin: overlapping non-join column '" ^ nm ^ "'")
                else go (i + 1, i :: acc)
              end
        in
          go (0, [])
        end
      val hiB = getOrBuildHashIndex (r2, rightJoinNames)
      val leftKeyIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) leftJoinNames)
      val na = #nrows a
      fun collect (i, lAcc, rAcc) =
        if i >= na then (Vector.fromList (List.rev lAcc), Vector.fromList (List.rev rAcc))
        else
          case probeHashIndex (hiB, #columns b, #columns a, leftKeyIdxs, i) of
            [] => collect (i + 1, i :: lAcc, NONE :: rAcc)
          | ms =>
              let
                fun addMs ([], la, ra) = (la, ra)
                  | addMs (rj :: rest, la, ra) = addMs (rest, i :: la, SOME rj :: ra)
                val (la', ra') = addMs (ms, lAcc, rAcc)
              in
                collect (i + 1, la', ra')
              end
      val (lTake, rTakeOpt) = collect (0, [], [])
      val leftCols = Vector.map (fn cd => Col.take (cd, lTake)) (#columns a)
      val rightCols = Vector.fromList (List.map (fn idx =>
        Col.takeOpt (Vector.sub (#columns b, idx), rTakeOpt)) keptRightColIdxs)
      val cols' = Vector.concat [leftCols, rightCols]
      val colIdx' = buildColIndex cols'
      val fds' = FdSet.propagateLeftJoin {left = #fds a, leftAttrs = universeOfCols (#columns a)}
    in
      normalizeSet (cols', Vector.length lTake, fds', colIdx', #rejectNaN a)
    end

  fun rightJoin (pairs : (string * string) list) (r1 : t, r2 : t) : t =
    let
      val swapped = List.map (fn (l, r) => (r, l)) pairs
    in
      leftJoin swapped (r2, r1)
    end

  fun fullJoin (pairs : (string * string) list) (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val () = List.app (fn (lc, rc) =>
        let
          val lcd = lookupCol (#columns a, #colIndex a) lc
          val rcd = lookupCol (#columns b, #colIndex b) rc
        in
          if Col.dataPrismId lcd <> Col.dataPrismId rcd then
            raise Col.TypeMismatch ("fullJoin key type mismatch on (" ^ lc ^ ", " ^ rc ^ ")")
          else ()
        end) pairs
      val leftJoinNames = List.map #1 pairs
      val rightJoinNames = List.map #2 pairs
      val sameNamePairs = List.filter (fn (lc, rc) => lc = rc) pairs
      val sameNameSet = List.foldl (fn ((lc, _), s) => StringMap.insert (s, lc, ()))
                                   StringMap.empty sameNamePairs
      val keptRightColIdxs =
        let
          fun go (i, acc) =
            if i >= Vector.length (#columns b) then List.rev acc
            else
              let val nm = Col.dataName (Vector.sub (#columns b, i))
              in
                if StringMap.member (sameNameSet, nm) then go (i + 1, acc)
                else if StringMap.member (#colIndex a, nm) then
                  raise Col.SchemaError ("fullJoin: overlapping non-join column '" ^ nm ^ "'")
                else go (i + 1, i :: acc)
              end
        in
          go (0, [])
        end
      val hiB = getOrBuildHashIndex (r2, rightJoinNames)
      val leftKeyIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) leftJoinNames)
      val na = #nrows a
      val nb = #nrows b
      val matchedB = Array.array (nb, false)
      fun collectA (i, lAcc, rAcc) =
        if i >= na then (lAcc, rAcc)
        else
          case probeHashIndex (hiB, #columns b, #columns a, leftKeyIdxs, i) of
            [] => collectA (i + 1, SOME i :: lAcc, NONE :: rAcc)
          | ms =>
              let
                fun addMs ([], la, ra) = (la, ra)
                  | addMs (rj :: rest, la, ra) =
                      (Array.update (matchedB, rj, true);
                       addMs (rest, SOME i :: la, SOME rj :: ra))
                val (la', ra') = addMs (ms, lAcc, rAcc)
              in
                collectA (i + 1, la', ra')
              end
      val (la0, ra0) = collectA (0, [], [])
      fun collectUnmatchedB (j, lAcc, rAcc) =
        if j >= nb then (Vector.fromList (List.rev lAcc), Vector.fromList (List.rev rAcc))
        else if Array.sub (matchedB, j) then collectUnmatchedB (j + 1, lAcc, rAcc)
        else collectUnmatchedB (j + 1, NONE :: lAcc, SOME j :: rAcc)
      val (lTakeOpt, rTakeOpt) = collectUnmatchedB (0, la0, ra0)
      val nOut = Vector.length lTakeOpt
      (* For same-named join columns, coalesce left row with right row when left is NONE. *)
      val leftCols = Vector.tabulate (Vector.length (#columns a), fn ci =>
        let
          val lcd = Vector.sub (#columns a, ci)
          val nm = Col.dataName lcd
        in
          if StringMap.member (sameNameSet, nm) then
            let
              val rcd = lookupCol (#columns b, #colIndex b) nm
              val combined = Col.concat [lcd, rcd]
              val idxs = Vector.tabulate (nOut, fn k =>
                case Vector.sub (lTakeOpt, k) of
                  SOME li => SOME li
                | NONE =>
                    case Vector.sub (rTakeOpt, k) of
                      SOME rj => SOME (na + rj)
                    | NONE => NONE)
            in
              Col.takeOpt (combined, idxs)
            end
          else
            Col.takeOpt (lcd, lTakeOpt)
        end)
      val rightCols = Vector.fromList (List.map (fn idx =>
        Col.takeOpt (Vector.sub (#columns b, idx), rTakeOpt)) keptRightColIdxs)
      val cols' = Vector.concat [leftCols, rightCols]
      val colIdx' = buildColIndex cols'
    in
      normalizeSet (cols', nOut, FdSet.empty, colIdx', false)
    end

  fun divide (r1 as Rel a : t, r2 as Rel b : t) : t =
    let
      val divNames = allColNames (#columns b)
      val () = if List.null divNames then raise Col.SchemaError "divide: divisor has no columns" else ()
      val () = List.app (fn nm =>
        let
          val c1 = lookupCol (#columns a, #colIndex a) nm
          val c2 = lookupCol (#columns b, #colIndex b) nm
        in
          if Col.dataPrismId c1 <> Col.dataPrismId c2 then
            raise Col.TypeMismatch ("divide column '" ^ nm ^ "' type mismatch")
          else ()
        end) divNames
      val divSet = FdSet.setFromList divNames
      val remNames = List.filter (fn nm =>
        not (FdSet.setSubset (FdSet.setFromList [nm], divSet))) (allColNames (#columns a))
      val () = if List.null remNames then raise Col.SchemaError "divide: dividend has no remaining columns" else ()
      val nb = #nrows b
      val na = #nrows a
      val u = universeOfCols (#columns a)
      val fds' = FdSet.propagateProject {universe = u, keep = FdSet.setFromList remNames, fds = #fds a}
    in
      if nb = 0 then
        projectNames remNames r1
      else
        let
          val hiB = getOrBuildHashIndex (r2, divNames)
          val rDivIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) divNames)
          (* Group rows of R by remaining attributes remNames. *)
          val hiRem = getOrBuildHashIndex (r1, remNames)
          val remIdxs = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) remNames)
          val visited = Array.array (na, false)
          val winRowsRev = ref []
          fun scanR i =
            if i >= na then ()
            else if Array.sub (visited, i) then scanR (i + 1)
            else
              let
                val grp = probeHashIndex (hiRem, #columns a, #columns a, remIdxs, i)
                val () = List.app (fn r => Array.update (visited, r, true)) grp
                (* Count distinct S-rows covered by grp. *)
                val seenS = Array.array (nb, false)
                val hits = ref 0
                val () = List.app (fn r =>
                  case probeHashIndex (hiB, #columns b, #columns a, rDivIdxs, r) of
                    sj :: _ =>
                      if Array.sub (seenS, sj) then ()
                      else (Array.update (seenS, sj, true); hits := !hits + 1)
                  | [] => ()) grp
              in
                if !hits = nb then winRowsRev := i :: !winRowsRev else ();
                scanR (i + 1)
              end
          val () = scanR 0
          val keepVec = Vector.fromList (List.rev (!winRowsRev))
          val outCols = Vector.fromList (List.map (fn nm =>
            Col.take (lookupCol (#columns a, #colIndex a) nm, keepVec)) remNames)
          val colIdx' = buildColIndex outCols
        in
          Rel {
            columns = outCols,
            nrows = Vector.length keepVec,
            fds = fds',
            colIndex = colIdx',
            indexes = ref (emptyCache ()),
            rejectNaN = #rejectNaN a
          }
        end
    end

  fun groupRowsIndices (cols : Col.col_data vector, nrows : int,
                        colIndex : int StringMap.map, byNames : string list) : (int * int vector) list =
    if nrows = 0 then
      if List.null byNames then [(0, Vector.fromList [])] else []
    else if List.null byNames then
      [(0, Vector.tabulate (nrows, fn i => i))]
    else
      let
        val byIdxs = Vector.fromList (List.map (fn nm => findColIdx (colIndex, nm)) byNames)
        val cap = nextPow2 (Int.max (16, nrows * 2))
        val mask = Word.fromInt (cap - 1)
        val buckets : (int * int list ref) list array = Array.array (cap, [])
        val groupsRev : (int * int list ref) list ref = ref []
        fun scan r =
          if r >= nrows then ()
          else
            let
              val h = hashRowAt (cols, byIdxs, r)
              val b = Word.toInt (Word.andb (h, mask))
              val cands = Array.sub (buckets, b)
              fun findGrp [] =
                    let
                      val lst = ref [r]
                      val entry = (r, lst)
                    in
                      Array.update (buckets, b, entry :: cands);
                      groupsRev := entry :: !groupsRev
                    end
                | findGrp ((rep, lst) :: rest) =
                    if compareSameColsAt (cols, byIdxs, rep, r) = EQUAL then
                      lst := r :: !lst
                    else
                      findGrp rest
            in
              findGrp cands;
              scan (r + 1)
            end
      in
        scan 0;
        List.map (fn (rep, lstRef) => (rep, Vector.fromList (List.rev (!lstRef)))) (List.rev (!groupsRev))
      end

  fun groupBy (byCols : Col.any_col list) (aggs : Agg.spec list) (Rel r : t) : t =
    let
      val byNames = List.map Col.anyName byCols
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) byNames
      val lookup = lookupCol (#columns r, #colIndex r)
      val groups = groupRowsIndices (#columns r, #nrows r, #colIndex r, byNames)
      val repVec = Vector.fromList (List.map #1 groups)
      val groupIdxs = List.map #2 groups
      val keyOutCols = List.map (fn nm => Col.take (lookup nm, repVec)) byNames
      val aggOutCols = List.map (fn spec =>
        let
          (* Extract compute from Agg.spec record *)
          val f = #compute spec
        in
          f lookup groupIdxs
        end) aggs
      val cols' = Vector.fromList (keyOutCols @ aggOutCols)
      val colIdx' = buildColIndex cols'
      val nGroups = List.length groups
      val u = universeOfCols (#columns r)
      val bySet = FdSet.setFromList byNames
      val aggSet = FdSet.setFromList (List.map (fn a => Col.anyName (Agg.outCol a)) aggs)
      val fds' = FdSet.propagateGroup {universe = u, by = bySet, aggs = aggSet, fds = #fds r}
    in
      Rel {
        columns = cols',
        nrows = nGroups,
        fds = fds',
        colIndex = colIdx',
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN r
      }
    end

  (* ---- Tier 2 Ordered & Windowed Layer ---- *)

  fun compareSpecs (cols : Col.col_data vector, colIndex : int StringMap.map,
                    specs : Order.spec list) (i : int, j : int) : order =
    let
      fun go [] = Int.compare (i, j)
        | go (sp :: rest) =
            let
              val cd = Vector.sub (cols, findColIdx (colIndex, #colName sp))
              val ni = Col.isNullAt (cd, i)
              val nj = Col.isNullAt (cd, j)
            in
              if ni andalso nj then go rest
              else if ni then (if #nullsLast sp then GREATER else LESS)
              else if nj then (if #nullsLast sp then LESS else GREATER)
              else
                case Col.compareAt (cd, i, j) of
                  EQUAL => go rest
                | LESS => if #desc sp then GREATER else LESS
                | GREATER => if #desc sp then LESS else GREATER
            end
    in
      go specs
    end

  fun compareSpecsNoRowTie (cols : Col.col_data vector, colIndex : int StringMap.map,
                            specs : Order.spec list) (i : int, j : int) : order =
    let
      fun go [] = EQUAL
        | go (sp :: rest) =
            let
              val cd = Vector.sub (cols, findColIdx (colIndex, #colName sp))
              val ni = Col.isNullAt (cd, i)
              val nj = Col.isNullAt (cd, j)
            in
              if ni andalso nj then go rest
              else if ni then (if #nullsLast sp then GREATER else LESS)
              else if nj then (if #nullsLast sp then LESS else GREATER)
              else
                case Col.compareAt (cd, i, j) of
                  EQUAL => go rest
                | LESS => if #desc sp then GREATER else LESS
                | GREATER => if #desc sp then LESS else GREATER
            end
    in
      go specs
    end

  fun orderBy (specs : Order.spec list) (Rel r : t) : ordered =
    let
      val () = List.app (fn sp => ignore (findColIdx (#colIndex r, #colName sp))) specs
      val n = #nrows r
      val arr = Array.tabulate (n, fn i => i)
      val cmp = compareSpecs (#columns r, #colIndex r, specs)
      val () = ArraySort.sort cmp arr
      val idxVec = Array.vector arr
      val cols' = Vector.map (fn cd => Col.take (cd, idxVec)) (#columns r)
    in
      Ordered {
        columns = cols',
        nrows = n,
        fds = #fds r,
        colIndex = #colIndex r,
        rejectNaN = #rejectNaN r
      }
    end

  fun toRel (Ordered r : ordered) : t =
    normalizeSet (#columns r, #nrows r, #fds r, #colIndex r, #rejectNaN r)

  fun orderedSize (Ordered r : ordered) : int = #nrows r
  fun orderedSchema (Ordered r : ordered) : (string * string) list = schemaOfCols (#columns r)
  fun orderedColData (Ordered r : ordered, nm : string) : Col.col_data =
    lookupCol (#columns r, #colIndex r) nm

  fun slice (start : int, len : int) (Ordered r : ordered) : ordered =
    let
      val n = #nrows r
      val s = Int.max (0, Int.min (n, start))
      val l = Int.max (0, Int.min (n - s, len))
      val cols' = Vector.map (fn cd => Col.slice (cd, s, l)) (#columns r)
    in
      Ordered {
        columns = cols',
        nrows = l,
        fds = #fds r,
        colIndex = #colIndex r,
        rejectNaN = #rejectNaN r
      }
    end

  fun head (k : int) (ord : ordered) : ordered = slice (0, k) ord
  fun tail (k : int) (ord as Ordered r : ordered) : ordered =
    let val k' = Int.max (0, Int.min (#nrows r, k))
    in slice (#nrows r - k', k') ord end

  structure Win =
  struct
    datatype rolling_op = RollMean | RollSum | RollMin | RollMax | RollStd

    type ctx = {
      lookup : string -> Col.col_data,
      nrows : int,
      partitions : int vector list,
      tied : int * int -> bool
    }

    type spec = {
      outName : string,
      eval : ctx -> Col.col_data
    }

    fun rowNumber (out : int Col.col) : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val arr = Array.array (#nrows ctx, 0)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go k =
                 if k >= m then ()
                 else (Array.update (arr, Vector.sub (part, k), k + 1); go (k + 1))
             in
               go 0
             end) (#partitions ctx)
         in
           Col.tabulate out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun rank (out : int Col.col) : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val arr = Array.array (#nrows ctx, 0)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, curRank) =
                 if k >= m then ()
                 else
                   let
                     val rowK = Vector.sub (part, k)
                     val rk =
                       if k = 0 then 1
                       else if (#tied ctx) (Vector.sub (part, k - 1), rowK) then curRank
                       else k + 1
                   in
                     Array.update (arr, rowK, rk);
                     go (k + 1, rk)
                   end
             in
               go (0, 1)
             end) (#partitions ctx)
         in
           Col.tabulate out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun denseRank (out : int Col.col) : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val arr = Array.array (#nrows ctx, 0)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, curRank) =
                 if k >= m then ()
                 else
                   let
                     val rowK = Vector.sub (part, k)
                     val rk =
                       if k = 0 then 1
                       else if (#tied ctx) (Vector.sub (part, k - 1), rowK) then curRank
                       else curRank + 1
                   in
                     Array.update (arr, rowK, rk);
                     go (k + 1, rk)
                   end
             in
               go (0, 1)
             end) (#partitions ctx)
         in
           Col.tabulate out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun lag {out : 'a Col.col, src : 'a Col.col, offset : int, default : 'a option} : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val cd = (#lookup ctx) (Col.name src)
           val arr = Array.array (#nrows ctx, NONE)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go k =
                 if k >= m then ()
                 else
                   let
                     val dstRow = Vector.sub (part, k)
                     val srcPos = k - offset
                     val vOpt =
                       if srcPos >= 0 andalso srcPos < m then
                         Col.getOpt src (cd, Vector.sub (part, srcPos))
                       else default
                   in
                     Array.update (arr, dstRow, vOpt);
                     go (k + 1)
                   end
             in
               go 0
             end) (#partitions ctx)
         in
           Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun lead {out : 'a Col.col, src : 'a Col.col, offset : int, default : 'a option} : spec =
      lag {out = out, src = src, offset = ~offset, default = default}

    fun cumsum (out : real Col.col, src : real Col.col) : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val cd = (#lookup ctx) (Col.name src)
           val arr = Array.array (#nrows ctx, NONE)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, hasAny, acc) =
                 if k >= m then ()
                 else
                   let val rk = Vector.sub (part, k)
                   in
                     case Col.getOpt src (cd, rk) of
                       NONE =>
                         (Array.update (arr, rk, if hasAny then SOME acc else NONE);
                          go (k + 1, hasAny, acc))
                     | SOME x =>
                         let val acc' = acc + x
                         in Array.update (arr, rk, SOME acc'); go (k + 1, true, acc') end
                   end
             in
               go (0, false, 0.0)
             end) (#partitions ctx)
         in
           Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun cumsumInt (out : int Col.col, src : int Col.col) : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val cd = (#lookup ctx) (Col.name src)
           val arr = Array.array (#nrows ctx, NONE)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, hasAny, acc) =
                 if k >= m then ()
                 else
                   let val rk = Vector.sub (part, k)
                   in
                     case Col.getOpt src (cd, rk) of
                       NONE =>
                         (Array.update (arr, rk, if hasAny then SOME acc else NONE);
                          go (k + 1, hasAny, acc))
                     | SOME x =>
                         let val acc' = acc + x
                         in Array.update (arr, rk, SOME acc'); go (k + 1, true, acc') end
                   end
             in
               go (0, false, 0)
             end) (#partitions ctx)
         in
           Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun cumprod (out : real Col.col, src : real Col.col) : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val cd = (#lookup ctx) (Col.name src)
           val arr = Array.array (#nrows ctx, NONE)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, hasAny, acc) =
                 if k >= m then ()
                 else
                   let val rk = Vector.sub (part, k)
                   in
                     case Col.getOpt src (cd, rk) of
                       NONE =>
                         (Array.update (arr, rk, if hasAny then SOME acc else NONE);
                          go (k + 1, hasAny, acc))
                     | SOME x =>
                         let val acc' = acc * x
                         in Array.update (arr, rk, SOME acc'); go (k + 1, true, acc') end
                   end
             in
               go (0, false, 1.0)
             end) (#partitions ctx)
         in
           Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun cumExtremum (wantMax : bool) (out : 'a Col.col, src : 'a Col.col) : spec =
      let
        val cmp = #compare (Col.ordHash src)
      in
        {outName = Col.name out,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) (Col.name src)
             val arr = Array.array (#nrows ctx, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go (k, bestOpt) =
                   if k >= m then ()
                   else
                     let val rk = Vector.sub (part, k)
                     in
                       case Col.getOpt src (cd, rk) of
                         NONE => (Array.update (arr, rk, bestOpt); go (k + 1, bestOpt))
                       | SOME x =>
                           let
                             val best' =
                               case bestOpt of
                                 NONE => SOME x
                               | SOME b =>
                                   let val ord = cmp (x, b)
                                   in if (if wantMax then ord = GREATER else ord = LESS) then SOME x else SOME b end
                           in
                             Array.update (arr, rk, best');
                             go (k + 1, best')
                           end
                     end
               in
                 go (0, NONE)
               end) (#partitions ctx)
           in
             Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
           end}
      end

    fun cummin (out : 'a Col.col, src : 'a Col.col) : spec = cumExtremum false (out, src)
    fun cummax (out : 'a Col.col, src : 'a Col.col) : spec = cumExtremum true (out, src)

    fun evalRollingSlice (opKind : rolling_op, vals : real option list) : real option =
      let
        val xs = List.mapPartial (fn x => x) vals
        val cnt = List.length xs
      in
        if cnt = 0 then NONE
        else
          case opKind of
            RollSum => SOME (List.foldl Real.+ 0.0 xs)
          | RollMean => SOME (List.foldl Real.+ 0.0 xs / Real.fromInt cnt)
          | RollMin => SOME (List.foldl (fn (x, m) => if #compare OrdHash.realTotal (x, m) = LESS then x else m) (List.hd xs) (List.tl xs))
          | RollMax => SOME (List.foldl (fn (x, m) => if #compare OrdHash.realTotal (x, m) = GREATER then x else m) (List.hd xs) (List.tl xs))
          | RollStd =>
              if cnt < 2 then NONE
              else
                let
                  val mean = List.foldl Real.+ 0.0 xs / Real.fromInt cnt
                  val ss = List.foldl (fn (x, s) => let val d = x - mean in s + d * d end) 0.0 xs
                in
                  SOME (Math.sqrt (ss / Real.fromInt (cnt - 1)))
                end
      end

    fun rolling {out : real Col.col, src : real Col.col, windowSize : int,
                 minPeriods : int, aggOp : rolling_op} : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val cd = (#lookup ctx) (Col.name src)
           val arr = Array.array (#nrows ctx, NONE)
           val mp = Int.max (1, minPeriods)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go k =
                 if k >= m then ()
                 else
                   let
                     val lo = Int.max (0, k - windowSize + 1)
                     val sliceVals = List.tabulate (k - lo + 1, fn j =>
                       Col.getOpt src (cd, Vector.sub (part, lo + j)))
                     val nonNulls = List.length (List.mapPartial (fn x => x) sliceVals)
                     val res = if nonNulls < mp then NONE else evalRollingSlice (aggOp, sliceVals)
                   in
                     Array.update (arr, Vector.sub (part, k), res);
                     go (k + 1)
                   end
             in
               go 0
             end) (#partitions ctx)
         in
           Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}

    fun rollingRange {out : real Col.col, src : real Col.col, by : 'k Col.col,
                      inWindow : 'k * 'k -> bool, aggOp : rolling_op} : spec =
      {outName = Col.name out,
       eval = fn ctx =>
         let
           val srcCd = (#lookup ctx) (Col.name src)
           val byCd = (#lookup ctx) (Col.name by)
           val arr = Array.array (#nrows ctx, NONE)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, lo) =
                 if k >= m then ()
                 else
                   let
                     val rk = Vector.sub (part, k)
                   in
                     case Col.getOpt by (byCd, rk) of
                       NONE => (Array.update (arr, rk, NONE); go (k + 1, lo))
                     | SOME curK =>
                         let
                           fun advanceLo j =
                             if j >= k then k
                             else
                               case Col.getOpt by (byCd, Vector.sub (part, j)) of
                                 NONE => advanceLo (j + 1)
                               | SOME prevK => if inWindow (prevK, curK) then j else advanceLo (j + 1)
                           val lo' = advanceLo lo
                           val sliceVals = List.tabulate (k - lo' + 1, fn j =>
                             Col.getOpt src (srcCd, Vector.sub (part, lo' + j)))
                         in
                           Array.update (arr, rk, evalRollingSlice (aggOp, sliceVals));
                           go (k + 1, lo')
                         end
                   end
             in
               go (0, 0)
             end) (#partitions ctx)
         in
           Col.tabulateOpt out (#nrows ctx) (fn i => Array.sub (arr, i))
         end}
  end

  fun window {partitionBy : Col.any_col list, orderBy : Order.spec list, funcs : Win.spec list}
             (Rel r : t) : ordered =
    let
      val partNames = List.map Col.anyName partitionBy
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) partNames
      val () = List.app (fn sp => ignore (findColIdx (#colIndex r, #colName sp))) orderBy
      val groups = groupRowsIndices (#columns r, #nrows r, #colIndex r, partNames)
      val orderCmp = compareSpecs (#columns r, #colIndex r, orderBy)
      val sortedGroups = List.map (fn (_, idxs) =>
        let
          val arr = Array.tabulate (Vector.length idxs, fn k => Vector.sub (idxs, k))
          val () = ArraySort.sort orderCmp arr
        in
          Array.vector arr
        end) groups
      val concatOrder = Vector.concat sortedGroups
      val baseCols = Vector.map (fn cd => Col.take (cd, concatOrder)) (#columns r)
      val n = Vector.length concatOrder
      (* Re-index partitions in 0..n-1 inside baseCols *)
      val (_, newPartitionsRev) =
        List.foldl (fn (g, (off, acc)) =>
          let val len = Vector.length g
          in (off + len, Vector.tabulate (len, fn k => off + k) :: acc) end)
          (0, []) sortedGroups
      val newPartitions = List.rev newPartitionsRev
      val tieCmp = compareSpecsNoRowTie (baseCols, #colIndex r, orderBy)
      val ctx : Win.ctx = {
        lookup = lookupCol (baseCols, #colIndex r),
        nrows = n,
        partitions = newPartitions,
        tied = fn (i, j) => tieCmp (i, j) = EQUAL
      }
      val winCols = Vector.fromList (List.map (fn sp => (#eval sp) ctx) funcs)
      val cols' = Vector.concat [baseCols, winCols]
      val colIdx' = buildColIndex cols'
    in
      Ordered {
        columns = cols',
        nrows = n,
        fds = #fds r,
        colIndex = colIdx',
        rejectNaN = #rejectNaN r
      }
    end

  fun windowOrdered {partitionBy : Col.any_col list, funcs : Win.spec list}
                    (Ordered r : ordered) : ordered =
    let
      val partNames = List.map Col.anyName partitionBy
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) partNames
      val groups = groupRowsIndices (#columns r, #nrows r, #colIndex r, partNames)
      val parts = List.map #2 groups
      val ctx : Win.ctx = {
        lookup = lookupCol (#columns r, #colIndex r),
        nrows = #nrows r,
        partitions = parts,
        tied = fn (i, j) => i = j
      }
      val winCols = Vector.fromList (List.map (fn sp => (#eval sp) ctx) funcs)
      val cols' = Vector.concat [#columns r, winCols]
      val colIdx' = buildColIndex cols'
    in
      Ordered {
        columns = cols',
        nrows = #nrows r,
        fds = #fds r,
        colIndex = colIdx',
        rejectNaN = #rejectNaN r
      }
    end

  fun asofJoin {by : Col.any_col list, leftOn : 'k Col.col, rightOn : 'k Col.col,
                direction : 'k asof_dir, tolerance : ('k * 'k -> bool) option}
               (Ordered a : ordered, Ordered b : ordered) : ordered =
    let
      val byNames = List.map Col.anyName by
      val lKeyName = Col.name leftOn
      val rKeyName = Col.name rightOn
      val lKeyCd = lookupCol (#columns a, #colIndex a) lKeyName
      val rKeyCd = lookupCol (#columns b, #colIndex b) rKeyName
      val () =
        if Col.dataPrismId lKeyCd <> Col.dataPrismId rKeyCd then
          raise Col.TypeMismatch "asofJoin key columns have incompatible types"
        else ()
      val cmpK = #compare (Col.ordHash leftOn)
      val byDropSet = List.foldl (fn (nm, s) => StringMap.insert (s, nm, ())) StringMap.empty byNames
      val dropSameKey = if lKeyName = rKeyName then StringMap.insert (byDropSet, rKeyName, ()) else byDropSet
      val keptRightIdxs =
        let
          fun go (i, acc) =
            if i >= Vector.length (#columns b) then List.rev acc
            else
              let val nm = Col.dataName (Vector.sub (#columns b, i))
              in
                if StringMap.member (dropSameKey, nm) then go (i + 1, acc)
                else if StringMap.member (#colIndex a, nm) then
                  raise Col.SchemaError ("asofJoin: overlapping column '" ^ nm ^ "'")
                else go (i + 1, i :: acc)
              end
        in
          go (0, [])
        end
      val na = #nrows a
      val nb = #nrows b
      val rightGroups = groupRowsIndices (#columns b, nb, #colIndex b, byNames)
      val byIdxsB = Vector.fromList (List.map (fn nm => findColIdx (#colIndex b, nm)) byNames)
      val byIdxsA = Vector.fromList (List.map (fn nm => findColIdx (#colIndex a, nm)) byNames)
      (* Hash table mapping by-key (via rep row in b) -> sorted rightOn row index vector *)
      val cap = nextPow2 (Int.max (16, List.length rightGroups * 2))
      val mask = Word.fromInt (cap - 1)
      val gBuckets : (int * int vector) list array = Array.array (cap, [])
      val () = List.app (fn (rep, rVec) =>
        let
          (* Sort each right partition by rightOn ascending, keeping nulls out *)
          val validRows = List.filter (fn r => not (Col.isNullAt (rKeyCd, r)))
                            (List.tabulate (Vector.length rVec, fn k => Vector.sub (rVec, k)))
          val arr = Array.fromList validRows
          val () = ArraySort.sort (fn (i, j) =>
            case cmpK (Col.get rightOn (rKeyCd, i), Col.get rightOn (rKeyCd, j)) of
              EQUAL => Int.compare (i, j)
            | ord => ord) arr
          val h = if List.null byNames then 0w1 else hashRowAt (#columns b, byIdxsB, rep)
          val bk = Word.toInt (Word.andb (h, mask))
        in
          Array.update (gBuckets, bk, (rep, Array.vector arr) :: Array.sub (gBuckets, bk))
        end) rightGroups

      fun findRightPart (rowA : int) : int vector option =
        let
          val h = if List.null byNames then 0w1 else hashRowAt (#columns a, byIdxsA, rowA)
          val bk = Word.toInt (Word.andb (h, mask))
          val cands = Array.sub (gBuckets, bk)
          fun go [] = NONE
            | go ((rep, vec) :: rest) =
                if List.null byNames orelse
                   compareRowsAt (#columns a, byIdxsA, rowA, #columns b, byIdxsB, rep) = EQUAL
                then SOME vec
                else go rest
        in
          go cands
        end

      fun matchRow (rowA : int) : int option =
        case Col.getOpt leftOn (lKeyCd, rowA) of
          NONE => NONE
        | SOME lk =>
            case findRightPart rowA of
              NONE => NONE
            | SOME rVec =>
                let
                  val m = Vector.length rVec
                  fun bsearchLastLe (lo, hi, best) =
                    if lo > hi then best
                    else
                      let
                        val mid = Int.quot (lo + hi, 2)
                        val rj = Vector.sub (rVec, mid)
                        val rk = Col.get rightOn (rKeyCd, rj)
                      in
                        case cmpK (rk, lk) of
                          GREATER => bsearchLastLe (lo, mid - 1, best)
                        | _ => bsearchLastLe (mid + 1, hi, SOME mid)
                      end
                  fun bsearchFirstGe (lo, hi, best) =
                    if lo > hi then best
                    else
                      let
                        val mid = Int.quot (lo + hi, 2)
                        val rj = Vector.sub (rVec, mid)
                        val rk = Col.get rightOn (rKeyCd, rj)
                      in
                        case cmpK (rk, lk) of
                          LESS => bsearchFirstGe (mid + 1, hi, best)
                        | _ => bsearchFirstGe (lo, mid - 1, SOME mid)
                      end
                  val chosenPosOpt =
                    if m = 0 then NONE
                    else
                      case direction of
                        Backward => bsearchLastLe (0, m - 1, NONE)
                      | Forward => bsearchFirstGe (0, m - 1, NONE)
                      | Nearest distFn =>
                          let
                            val bOpt = bsearchLastLe (0, m - 1, NONE)
                            val fOpt = bsearchFirstGe (0, m - 1, NONE)
                          in
                            case (bOpt, fOpt) of
                              (NONE, NONE) => NONE
                            | (SOME bi, NONE) => SOME bi
                            | (NONE, SOME fi) => SOME fi
                            | (SOME bi, SOME fi) =>
                                let
                                  val bk = Col.get rightOn (rKeyCd, Vector.sub (rVec, bi))
                                  val fk = Col.get rightOn (rKeyCd, Vector.sub (rVec, fi))
                                in
                                  if distFn (lk, bk) <= distFn (lk, fk) then SOME bi else SOME fi
                                end
                          end
                in
                  case chosenPosOpt of
                    NONE => NONE
                  | SOME pos =>
                      let
                        val rj = Vector.sub (rVec, pos)
                        val rk = Col.get rightOn (rKeyCd, rj)
                      in
                        case tolerance of
                          NONE => SOME rj
                        | SOME tolFn => if tolFn (lk, rk) then SOME rj else NONE
                      end
                end

      val rTakeOpt = Vector.tabulate (na, matchRow)
      val rightCols = Vector.fromList (List.map (fn idx =>
        Col.takeOpt (Vector.sub (#columns b, idx), rTakeOpt)) keptRightIdxs)
      val cols' = Vector.concat [#columns a, rightCols]
      val colIdx' = buildColIndex cols'
    in
      Ordered {
        columns = cols',
        nrows = na,
        fds = FdSet.propagateLeftJoin {left = #fds a, leftAttrs = universeOfCols (#columns a)},
        colIndex = colIdx',
        rejectNaN = #rejectNaN a
      }
    end

  (* ---- DataFrame wrangling & reshaping ---- *)

  fun distinct (rel : t) : t = rel

  fun dropDuplicates (cols : Col.any_col list) (Rel r : t) : t =
    let
      val names = List.map Col.anyName cols
      val () = if List.null names then raise Col.SchemaError "dropDuplicates: empty key list" else ()
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) names
      val groups = groupRowsIndices (#columns r, #nrows r, #colIndex r, names)
      val keepVec = Vector.fromList (List.map #1 groups)
      val cols' = Vector.map (fn cd => Col.take (cd, keepVec)) (#columns r)
      val u = universeOfCols (#columns r)
      val fds' = FdSet.canonicalCover (FdSet.fromList ({lhs = FdSet.setFromList names, rhs = u} :: FdSet.toList (#fds r)))
    in
      Rel {
        columns = cols',
        nrows = Vector.length keepVec,
        fds = fds',
        colIndex = #colIndex r,
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN r
      }
    end

  fun fillMissingColData (cols : Col.col_data vector, nrows : int,
                          colIndex : int StringMap.map, targetName : string,
                          strat : fill_strategy) : Col.col_data =
    let
      val cd = lookupCol (cols, colIndex) targetName
    in
      if not (Col.hasNulls cd) then cd
      else
        case strat of
          FillConst cell =>
            if Col.dataLen cell <> 1 then raise Col.LengthMismatch "FillConst cell must have length 1"
            else if Col.dataPrismId cell <> Col.dataPrismId cd then
              raise Col.TypeMismatch ("FillConst type mismatch for '" ^ targetName ^ "'")
            else
              let
                val combined = Col.concat [cd, cell]
                val idxs = Vector.tabulate (nrows, fn i =>
                  if Col.isNullAt (cd, i) then nrows else i)
              in
                Col.take (combined, idxs)
              end
        | FillForward =>
            let
              fun build (i, lastValid, acc) =
                if i >= nrows then Vector.fromList (List.rev acc)
                else if not (Col.isNullAt (cd, i)) then
                  build (i + 1, SOME i, SOME i :: acc)
                else
                  build (i + 1, lastValid, lastValid :: acc)
            in
              Col.takeOpt (cd, build (0, NONE, []))
            end
        | FillBackward =>
            let
              fun build (i, nextValid, acc) =
                if i < 0 then Vector.fromList acc
                else if not (Col.isNullAt (cd, i)) then
                  build (i - 1, SOME i, SOME i :: acc)
                else
                  build (i - 1, nextValid, nextValid :: acc)
            in
              Col.takeOpt (cd, build (nrows - 1, NONE, []))
            end
        | FillGroupMean groupCols =>
            let
              val gNames = List.map Col.anyName groupCols
              val groups = groupRowsIndices (cols, nrows, colIndex, gNames)
              fun valAsReal i =
                case Col.dataKind cd of
                  Col.KReal => Col.getRealAt (cd, i)
                | Col.KInt => Real.fromInt (Col.getIntAt (cd, i))
                | Col.KInt64 => Real.fromLargeInt (Int64.toLarge (Col.getInt64At (cd, i)))
                | _ => raise Col.TypeMismatch ("FillGroupMean requires numeric column '" ^ targetName ^ "'")
              val meanArr = Array.array (nrows, NONE)
              val () = List.app (fn (_, idxs) =>
                let
                  val m = Vector.length idxs
                  fun sumGo (k, cnt, acc) =
                    if k >= m then if cnt = 0 then NONE else SOME (acc / Real.fromInt cnt)
                    else
                      let val rk = Vector.sub (idxs, k)
                      in
                        if Col.isNullAt (cd, rk) then sumGo (k + 1, cnt, acc)
                        else sumGo (k + 1, cnt + 1, acc + valAsReal rk)
                      end
                  val muOpt = sumGo (0, 0, 0.0)
                  fun fillGo k =
                    if k >= m then ()
                    else
                      let val rk = Vector.sub (idxs, k)
                      in
                        if Col.isNullAt (cd, rk) then Array.update (meanArr, rk, muOpt)
                        else Array.update (meanArr, rk, SOME (valAsReal rk));
                        fillGo (k + 1)
                      end
                in
                  fillGo 0
                end) groups
            in
              case Col.dataKind cd of
                Col.KReal => Col.tabulateOpt (Col.real targetName) nrows (fn i => Array.sub (meanArr, i))
              | Col.KInt => Col.tabulateOpt (Col.int targetName) nrows (fn i =>
                  Option.map Real.round (Array.sub (meanArr, i)))
              | _ => raise Col.TypeMismatch ("FillGroupMean requires real or int column '" ^ targetName ^ "'")
            end
    end

  fun fillMissing (col : Col.any_col, strat : fill_strategy) (Rel r : t) : t =
    let
      val nm = Col.anyName col
      val idx = findColIdx (#colIndex r, nm)
      val cd' = fillMissingColData (#columns r, #nrows r, #colIndex r, nm, strat)
      val cols' = Vector.tabulate (Vector.length (#columns r), fn i =>
        if i = idx then cd' else Vector.sub (#columns r, i))
      val u = universeOfCols (#columns r)
      val keep = FdSet.setDiff (u, FdSet.setFromList [nm])
      val fds' = FdSet.propagateProject {universe = u, keep = keep, fds = #fds r}
    in
      normalizeSet (cols', #nrows r, fds', #colIndex r, #rejectNaN r)
    end

  fun fillMissingOrdered (col : Col.any_col, strat : fill_strategy) (Ordered r : ordered) : ordered =
    let
      val nm = Col.anyName col
      val idx = findColIdx (#colIndex r, nm)
      val cd' = fillMissingColData (#columns r, #nrows r, #colIndex r, nm, strat)
      val cols' = Vector.tabulate (Vector.length (#columns r), fn i =>
        if i = idx then cd' else Vector.sub (#columns r, i))
    in
      Ordered {
        columns = cols',
        nrows = #nrows r,
        fds = #fds r,
        colIndex = #colIndex r,
        rejectNaN = #rejectNaN r
      }
    end

  fun dropMissing (cols : Col.any_col list) (rel as Rel r : t) : t =
    let
      val checkIdxs =
        if List.null cols then List.tabulate (Vector.length (#columns r), fn i => i)
        else List.map (fn c => findColIdx (#colIndex r, Col.anyName c)) cols
      val n = #nrows r
      fun rowOk i =
        List.all (fn ci => not (Col.isNullAt (Vector.sub (#columns r, ci), i))) checkIdxs
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else if rowOk i then go (i + 1, i :: acc)
        else go (i + 1, acc)
    in
      takeRows (rel, go (0, []), #fds r)
    end

  fun pivot {index : Col.any_col list, columns : string, values : string, agg : pivot_agg}
            (Rel r : t) : t =
    let
      val idxNames = List.map Col.anyName index
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) idxNames
      val pivCd = lookupCol (#columns r, #colIndex r) columns
      val valCd = lookupCol (#columns r, #colIndex r) values
      val lookup = lookupCol (#columns r, #colIndex r)
      val n = #nrows r
      (* Collect distinct non-null pivot column names sorted canonically. *)
      val pivGroups = groupRowsIndices (#columns r, n, #colIndex r, [columns])
      val nonNullPivReps =
        List.filter (fn (rep, _) => not (Col.isNullAt (pivCd, rep))) pivGroups
      val sortedPivReps = ListSort.sort (fn ((r1, _), (r2, _)) =>
        Col.compareAt (pivCd, r1, r2)) nonNullPivReps
      val pivNames = List.map (fn (rep, _) => Col.showAt (pivCd, rep)) sortedPivReps
      val nPiv = List.length pivNames
      val pivNameTbl =
        let
          fun go (_, [], m) = m
            | go (k, nm :: rest, m) = go (k + 1, rest, StringMap.insert (m, nm, k))
        in
          go (0, pivNames, StringMap.empty)
        end
      val idxGroups = groupRowsIndices (#columns r, n, #colIndex r, idxNames)
      val nGroups = List.length idxGroups
      val repVec = Vector.fromList (List.map #1 idxGroups)
      val idxOutCols = List.map (fn nm => Col.take (lookup nm, repVec)) idxNames
      (* Bucket row indices per (groupIdx, pivIdx) *)
      val cellGrid : int list array = Array.array (nGroups * nPiv, [])
      val () =
        let
          fun fillGrp (_, []) = ()
            | fillGrp (gi, (_, rowVec) :: rest) =
                let
                  val m = Vector.length rowVec
                  fun go k =
                    if k >= m then ()
                    else
                      let val rk = Vector.sub (rowVec, k)
                      in
                        if Col.isNullAt (pivCd, rk) then ()
                        else
                          let
                            val pNm = Col.showAt (pivCd, rk)
                          in
                            case StringMap.find (pivNameTbl, pNm) of
                              NONE => ()
                            | SOME pi =>
                                let val slot = gi * nPiv + pi
                                in Array.update (cellGrid, slot, rk :: Array.sub (cellGrid, slot)) end
                          end;
                        go (k + 1)
                      end
                in
                  go 0;
                  fillGrp (gi + 1, rest)
                end
        in
          fillGrp (0, idxGroups)
        end
      fun buildPivCol (pi : int, pNm : string) : Col.col_data =
        case agg of
          PivotFirst =>
            let
              val rowOpts = Vector.tabulate (nGroups, fn gi =>
                let val rs = List.rev (Array.sub (cellGrid, gi * nPiv + pi))
                in List.find (fn rk => not (Col.isNullAt (valCd, rk))) rs end)
            in
              Col.renameData (Col.takeOpt (valCd, rowOpts), pNm)
            end
        | PivotMin =>
            let
              val rowOpts = Vector.tabulate (nGroups, fn gi =>
                let
                  val rs = List.filter (fn rk => not (Col.isNullAt (valCd, rk)))
                             (Array.sub (cellGrid, gi * nPiv + pi))
                in
                  case rs of
                    [] => NONE
                  | r0 :: rest =>
                      SOME (List.foldl (fn (rk, best) =>
                        if Col.compareAt (valCd, rk, best) = LESS then rk else best) r0 rest)
                end)
            in
              Col.renameData (Col.takeOpt (valCd, rowOpts), pNm)
            end
        | PivotMax =>
            let
              val rowOpts = Vector.tabulate (nGroups, fn gi =>
                let
                  val rs = List.filter (fn rk => not (Col.isNullAt (valCd, rk)))
                             (Array.sub (cellGrid, gi * nPiv + pi))
                in
                  case rs of
                    [] => NONE
                  | r0 :: rest =>
                      SOME (List.foldl (fn (rk, best) =>
                        if Col.compareAt (valCd, rk, best) = GREATER then rk else best) r0 rest)
                end)
            in
              Col.renameData (Col.takeOpt (valCd, rowOpts), pNm)
            end
        | PivotCount =>
            Col.tabulate (Col.int pNm) nGroups (fn gi =>
              List.length (List.filter (fn rk => not (Col.isNullAt (valCd, rk)))
                             (Array.sub (cellGrid, gi * nPiv + pi))))
        | PivotSum =>
            (case Col.dataKind valCd of
               Col.KInt =>
                 Col.tabulateOpt (Col.int pNm) nGroups (fn gi =>
                   let
                     val rs = List.filter (fn rk => not (Col.isNullAt (valCd, rk)))
                                (Array.sub (cellGrid, gi * nPiv + pi))
                   in
                     if List.null rs then NONE
                     else SOME (List.foldl (fn (rk, a) => a + Col.getIntAt (valCd, rk)) 0 rs)
                   end)
             | Col.KReal =>
                 Col.tabulateOpt (Col.real pNm) nGroups (fn gi =>
                   let
                     val rs = List.filter (fn rk => not (Col.isNullAt (valCd, rk)))
                                (Array.sub (cellGrid, gi * nPiv + pi))
                   in
                     if List.null rs then NONE
                     else SOME (List.foldl (fn (rk, a) => a + Col.getRealAt (valCd, rk)) 0.0 rs)
                   end)
             | _ => raise Col.TypeMismatch ("pivot PivotSum requires int or real column '" ^ values ^ "'"))
        | PivotMean =>
            let
              fun asReal rk =
                case Col.dataKind valCd of
                  Col.KReal => Col.getRealAt (valCd, rk)
                | Col.KInt => Real.fromInt (Col.getIntAt (valCd, rk))
                | Col.KInt64 => Real.fromLargeInt (Int64.toLarge (Col.getInt64At (valCd, rk)))
                | _ => raise Col.TypeMismatch ("pivot PivotMean requires numeric column '" ^ values ^ "'")
            in
              Col.tabulateOpt (Col.real pNm) nGroups (fn gi =>
                let
                  val rs = List.filter (fn rk => not (Col.isNullAt (valCd, rk)))
                             (Array.sub (cellGrid, gi * nPiv + pi))
                  val cnt = List.length rs
                in
                  if cnt = 0 then NONE
                  else SOME (List.foldl (fn (rk, a) => a + asReal rk) 0.0 rs / Real.fromInt cnt)
                end)
            end
      fun buildPivCols (_, [], acc) = List.rev acc
        | buildPivCols (pi, pNm :: rest, acc) =
            buildPivCols (pi + 1, rest, buildPivCol (pi, pNm) :: acc)
      val pivCols = buildPivCols (0, pivNames, [])
      val cols' = Vector.fromList (idxOutCols @ pivCols)
      val colIdx' = buildColIndex cols'
      val u = universeOfCols cols'
      val fds' = FdSet.fromKeys {universe = u, keys = [FdSet.setFromList idxNames]}
    in
      Rel {
        columns = cols',
        nrows = nGroups,
        fds = fds',
        colIndex = colIdx',
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN r
      }
    end

  fun melt {idVars : Col.any_col list, valueVars : string list,
            varName : string, valueName : string} (Rel r : t) : t =
    let
      val () = if List.null valueVars then raise Col.SchemaError "melt: valueVars cannot be empty" else ()
      val idNames = List.map Col.anyName idVars
      val () = List.app (fn nm => ignore (findColIdx (#colIndex r, nm))) idNames
      val valCds = List.map (lookupCol (#columns r, #colIndex r)) valueVars
      val n = #nrows r
      val k = List.length valueVars
      val total = n * k
      val idTake = Vector.tabulate (total, fn idx => Int.quot (idx, k))
      val idCols' = List.map (fn nm =>
        Col.take (lookupCol (#columns r, #colIndex r) nm, idTake)) idNames
      val varVec = Vector.fromList valueVars
      val varCol' = Col.tabulate (Col.string varName) total (fn idx =>
        Vector.sub (varVec, Int.mod (idx, k)))
      val firstPrism = Col.dataPrismId (List.hd valCds)
      val allSamePrism = List.all (fn cd => Col.dataPrismId cd = firstPrism) valCds
      val allNumeric = List.all (fn cd =>
        case Col.dataKind cd of Col.KInt => true | Col.KReal => true | _ => false) valCds
      val valCdsVec = Vector.fromList valCds
      val valCol' =
        if allSamePrism then
          let
            val combined = Col.concat (List.map (fn cd => Col.renameData (cd, valueName)) valCds)
            val gather = Vector.tabulate (total, fn idx =>
              let
                val rowI = Int.quot (idx, k)
                val colJ = Int.mod (idx, k)
              in
                colJ * n + rowI
              end)
          in
            Col.take (combined, gather)
          end
        else if allNumeric then
          Col.tabulateOpt (Col.real valueName) total (fn idx =>
            let
              val rowI = Int.quot (idx, k)
              val colJ = Int.mod (idx, k)
              val cd = Vector.sub (valCdsVec, colJ)
            in
              if Col.isNullAt (cd, rowI) then NONE
              else
                case Col.dataKind cd of
                  Col.KReal => SOME (Col.getRealAt (cd, rowI))
                | Col.KInt => SOME (Real.fromInt (Col.getIntAt (cd, rowI)))
                | _ => NONE
            end)
        else
          Col.tabulateOpt (Col.string valueName) total (fn idx =>
            let
              val rowI = Int.quot (idx, k)
              val colJ = Int.mod (idx, k)
              val cd = Vector.sub (valCdsVec, colJ)
            in
              Col.showOptAt (cd, rowI)
            end)
      val cols' = Vector.fromList (idCols' @ [varCol', valCol'])
      val colIdx' = buildColIndex cols'
    in
      normalizeSet (cols', total, FdSet.empty, colIdx', #rejectNaN r)
    end

  fun explodeImpl (keepEmptyAsNull : bool) (listCol : 'a list Col.col, outCol : 'a Col.col) (Rel r : t) : t =
    let
      val listNm = Col.name listCol
      val listIdx = findColIdx (#colIndex r, listNm)
      val listCd = Vector.sub (#columns r, listIdx)
      val outNm = Col.name outCol
      val n = #nrows r
      val keepIdxsRev = ref []
      val outValsRev = ref []
      fun scan i =
        if i >= n then ()
        else (
          case Col.getOpt listCol (listCd, i) of
            NONE =>
              if keepEmptyAsNull then (keepIdxsRev := i :: !keepIdxsRev; outValsRev := NONE :: !outValsRev)
              else ()
          | SOME [] =>
              if keepEmptyAsNull then (keepIdxsRev := i :: !keepIdxsRev; outValsRev := NONE :: !outValsRev)
              else ()
          | SOME xs =>
              List.app (fn x => (keepIdxsRev := i :: !keepIdxsRev; outValsRev := SOME x :: !outValsRev)) xs;
          scan (i + 1)
        )
      val () = scan 0
      val keepVec = Vector.fromList (List.rev (!keepIdxsRev))
      val outValsVec = Vector.fromList (List.rev (!outValsRev))
      val explodedCd = Col.fromOptVector outCol outValsVec
      val cols' = Vector.tabulate (Vector.length (#columns r), fn ci =>
        if ci = listIdx then explodedCd
        else Col.take (Vector.sub (#columns r, ci), keepVec))
      val colIdx' = buildColIndex cols'
    in
      normalizeSet (cols', Vector.length keepVec, FdSet.empty, colIdx', #rejectNaN r)
    end

  fun explode (listCol : 'a list Col.col, outCol : 'a Col.col) (rel : t) : t =
    explodeImpl false (listCol, outCol) rel

  fun explodeOuter (listCol : 'a list Col.col, outCol : 'a Col.col) (rel : t) : t =
    explodeImpl true (listCol, outCol) rel

  fun describe (Rel r : t) : t =
    let
      val m = Vector.length (#columns r)
      val n = #nrows r
      val colNames = List.tabulate (m, fn i => Col.dataName (Vector.sub (#columns r, i)))
      val colTypes = List.tabulate (m, fn i => Col.kindToString (Col.dataKind (Vector.sub (#columns r, i))))
      val counts = List.tabulate (m, fn i =>
        let val cd = Vector.sub (#columns r, i)
        in n - Col.nullCount cd end)
      val nulls = List.tabulate (m, fn i => Col.nullCount (Vector.sub (#columns r, i)))

      fun numStats (cd : Col.col_data) =
        let
          fun asRealOpt i =
            if Col.isNullAt (cd, i) then NONE
            else
              case Col.dataKind cd of
                Col.KReal => SOME (Col.getRealAt (cd, i))
              | Col.KInt => SOME (Real.fromInt (Col.getIntAt (cd, i)))
              | Col.KInt64 => SOME (Real.fromLargeInt (Int64.toLarge (Col.getInt64At (cd, i))))
              | _ => NONE
          fun collect (i, acc) =
            if i >= n then List.rev acc
            else case asRealOpt i of NONE => collect (i + 1, acc) | SOME x => collect (i + 1, x :: acc)
        in
          case Col.dataKind cd of
            Col.KReal =>
              let val xs = collect (0, [])
              in if List.null xs then NONE else SOME xs end
          | Col.KInt =>
              let val xs = collect (0, [])
              in if List.null xs then NONE else SOME xs end
          | Col.KInt64 =>
              let val xs = collect (0, [])
              in if List.null xs then NONE else SOME xs end
          | _ => NONE
        end

      fun minMaxShow (cd : Col.col_data) : string option * string option =
        let
          fun go (i, loOpt, hiOpt) =
            if i >= n then (Option.map (fn k => Col.showAt (cd, k)) loOpt,
                            Option.map (fn k => Col.showAt (cd, k)) hiOpt)
            else if Col.isNullAt (cd, i) then go (i + 1, loOpt, hiOpt)
            else
              let
                val lo' =
                  case loOpt of NONE => SOME i
                  | SOME l => if Col.compareAt (cd, i, l) = LESS then SOME i else SOME l
                val hi' =
                  case hiOpt of NONE => SOME i
                  | SOME h => if Col.compareAt (cd, i, h) = GREATER then SOME i else SOME h
              in
                go (i + 1, lo', hi')
              end
        in
          go (0, NONE, NONE)
        end

      val perCol = List.tabulate (m, fn i =>
        let
          val cd = Vector.sub (#columns r, i)
          val (mnStr, mxStr) = minMaxShow cd
        in
          case numStats cd of
            NONE => (NONE, NONE, mnStr, NONE, NONE, NONE, mxStr)
          | SOME xs =>
              let
                val cnt = List.length xs
                val mean = List.foldl Real.+ 0.0 xs / Real.fromInt cnt
                val stdOpt =
                  if cnt < 2 then NONE
                  else
                    let val ss = List.foldl (fn (x, s) => let val d = x - mean in s + d * d end) 0.0 xs
                    in SOME (Math.sqrt (ss / Real.fromInt (cnt - 1))) end
                fun quant p =
                  if List.all Real.isFinite xs then
                    SOME (Stats.quantile Stats.R7 (Vector.fromList xs, p))
                  else NONE
              in
                (SOME mean, stdOpt, mnStr, quant 0.25, quant 0.5, quant 0.75, mxStr)
              end
        end)

      val cCol = Col.string "column"
      val cType = Col.string "type"
      val cCnt = Col.int "count"
      val cNulls = Col.int "nulls"
      val cMean = Col.real "mean"
      val cStd = Col.real "std"
      val cMin = Col.string "min"
      val cQ25 = Col.real "q25"
      val cMed = Col.real "median"
      val cQ75 = Col.real "q75"
      val cMax = Col.string "max"
    in
      fromColumnsWithKey (
        [Col.fromList cCol colNames,
         Col.fromList cType colTypes,
         Col.fromList cCnt counts,
         Col.fromList cNulls nulls,
         Col.fromOptList cMean (List.map #1 perCol),
         Col.fromOptList cStd (List.map #2 perCol),
         Col.fromOptList cMin (List.map #3 perCol),
         Col.fromOptList cQ25 (List.map #4 perCol),
         Col.fromOptList cMed (List.map #5 perCol),
         Col.fromOptList cQ75 (List.map #6 perCol),
         Col.fromOptList cMax (List.map #7 perCol)],
        [Col.any cCol])
    end

  fun sample {n = k : int, seed : Word64.word, replace : bool} (rel as Rel r : t) : t =
    let
      val nr = #nrows r
    in
      if nr = 0 orelse k <= 0 then
        takeRows (rel, Vector.fromList [], #fds r)
      else if replace then
        let
          fun go (i, g, acc) =
            if i >= k then Vector.fromList (List.rev acc)
            else
              let val (idx, g') = Random.int (0, nr - 1) g
              in go (i + 1, g', idx :: acc) end
        in
          takeRows (rel, go (0, Random.fromSeed seed, []), #fds r)
        end
      else
        let
          val takeN = Int.min (k, nr)
          val arr = Array.tabulate (nr, fn i => i)
          fun shuffle (i, g) =
            if i >= takeN then ()
            else
              let
                val (j, g') = Random.int (i, nr - 1) g
                val tmp = Array.sub (arr, i)
              in
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, tmp);
                shuffle (i + 1, g')
              end
          val () = shuffle (0, Random.fromSeed seed)
          val keep = Vector.tabulate (takeN, fn i => Array.sub (arr, i))
        in
          takeRows (rel, keep, #fds r)
        end
    end

  fun concat (rels : t list) : t =
    case rels of
      [] => raise Col.SchemaError "V2.concat: empty relation list"
    | [r] => r
    | first :: rest => List.foldl (fn (r, acc) => union (acc, r)) first rest

  fun hstack (Rel a : t, Rel b : t) : t =
    let
      val () =
        if #nrows a <> #nrows b then
          raise Col.LengthMismatch "hstack: row counts differ"
        else ()
      val () = Vector.app (fn cd =>
        if StringMap.member (#colIndex a, Col.dataName cd) then
          raise Col.SchemaError ("hstack: overlapping column '" ^ Col.dataName cd ^ "'")
        else ()) (#columns b)
      val cols' = Vector.concat [#columns a, #columns b]
      val colIdx' = buildColIndex cols'
      val fds' = FdSet.canonicalCover (FdSet.fromList (FdSet.toList (#fds a) @ FdSet.toList (#fds b)))
    in
      Rel {
        columns = cols',
        nrows = #nrows a,
        fds = fds',
        colIndex = colIdx',
        indexes = ref (emptyCache ()),
        rejectNaN = #rejectNaN a orelse #rejectNaN b
      }
    end

  fun hstackOrdered (Ordered a : ordered, Ordered b : ordered) : ordered =
    let
      val () =
        if #nrows a <> #nrows b then
          raise Col.LengthMismatch "hstackOrdered: row counts differ"
        else ()
      val () = Vector.app (fn cd =>
        if StringMap.member (#colIndex a, Col.dataName cd) then
          raise Col.SchemaError ("hstackOrdered: overlapping column '" ^ Col.dataName cd ^ "'")
        else ()) (#columns b)
      val cols' = Vector.concat [#columns a, #columns b]
      val colIdx' = buildColIndex cols'
      val fds' = FdSet.canonicalCover (FdSet.fromList (FdSet.toList (#fds a) @ FdSet.toList (#fds b)))
    in
      Ordered {
        columns = cols',
        nrows = #nrows a,
        fds = fds',
        colIndex = colIdx',
        rejectNaN = #rejectNaN a orelse #rejectNaN b
      }
    end

  (* ---- Shared I/O Bridges, Pretty-Printing & Parity ---- *)

  fun parseBoolToken (s : string) : bool =
    case s of
      "true" => true
    | "TRUE" => true
    | "True" => true
    | _ => false

  fun fromCsvTable (cfg : Csv.config) (tbl : Csv.table) : t =
    let
      val sch = Csv.inferSchema cfg tbl
      val ncols = List.length sch
      val rows = #rows tbl
      fun isMissing s = List.exists (fn m => m = s) (#missingTokens cfg)
      fun cellAt (row : string list, ci : int) : string option =
        if ci >= List.length row then NONE
        else
          let val raw = List.nth (row, ci)
          in if isMissing raw then NONE else SOME raw end
      fun buildCol (ci : int, cs : Csv.col_schema) : Col.col_data =
        let
          val nm = #name cs
          val toks = List.map (fn r => cellAt (r, ci)) rows
        in
          case #ty cs of
            Csv.TInt =>
              Col.fromOptList (Col.int nm) (List.map (Option.mapPartial Int.fromString) toks)
          | Csv.TReal =>
              Col.fromOptList (Col.real nm) (List.map (Option.mapPartial Real.fromString) toks)
          | Csv.TDate =>
              Col.fromOptList (Col.date nm) (List.map (Option.map CalendarFormat.fromIsoDate) toks)
          | Csv.TBool =>
              Col.fromOptList (Col.bool nm) (List.map (Option.map parseBoolToken) toks)
          | Csv.TString =>
              Col.fromOptList (Col.string nm) toks
        end
      val _ = ncols
      fun buildAll (_, [], acc) = List.rev acc
        | buildAll (ci, cs :: rest, acc) = buildAll (ci + 1, rest, buildCol (ci, cs) :: acc)
    in
      fromColumns (buildAll (0, sch, []))
    end

  fun fromCsv (cfg : Csv.config) (path : string) : t =
    fromCsvTable cfg (Csv.parseFile cfg path)

  fun fromCsvString (cfg : Csv.config) (text : string) : t =
    fromCsvTable cfg (Csv.parseString cfg text)

  fun toCsvTable (Rel r : t) : Csv.table =
    let
      val headers = allColNames (#columns r)
      val m = Vector.length (#columns r)
      val rows = List.tabulate (#nrows r, fn ri =>
        List.tabulate (m, fn ci =>
          case Col.showOptAt (Vector.sub (#columns r, ci), ri) of
            NONE => ""
          | SOME s => s))
    in
      {headers = headers, rows = rows}
    end

  fun toCsvString (cfg : Csv.config) (rel : t) : string =
    Csv.writeString cfg (toCsvTable rel)

  fun toCsvFile (cfg : Csv.config) (path : string) (rel : t) : unit =
    Csv.writeFile cfg path (toCsvTable rel)

  fun fromJsonTable ({columns, rows} : JsonBridge.tabular) : t =
    let
      fun colAt (ci : int, (nm : string, ty : string)) : Col.col_data =
        let
          fun cellAt row =
            if ci >= List.length row then Json.Null else List.nth (row, ci)
          val vals = List.map cellAt rows
        in
          case ty of
            "int" =>
              Col.fromOptList (Col.int nm) (List.map (fn Json.Null => NONE
                | v => (case Json.toInt v of SOME n => SOME n | NONE => NONE)) vals)
          | "int64" =>
              Col.fromOptList (Col.int64 nm) (List.map (fn Json.Null => NONE
                | v => (case Json.toIntInf v of SOME n => SOME (Int64.fromLarge n) | NONE => NONE)) vals)
          | "real" =>
              Col.fromOptList (Col.real nm) (List.map (fn Json.Null => NONE
                | Json.Number s => Real.fromString s
                | v =>
                    (case Json.member ("special", v) of
                       SOME (Json.String "NaN") => SOME (0.0 / 0.0)
                     | SOME (Json.String "Inf") => SOME (1.0 / 0.0)
                     | SOME (Json.String "-Inf") => SOME (~1.0 / 0.0)
                     | _ => NONE)) vals)
          | "bool" =>
              Col.fromOptList (Col.bool nm) (List.map (fn Json.Null => NONE
                | Json.Bool b => SOME b
                | _ => NONE) vals)
          | "date" =>
              Col.fromOptList (Col.date nm) (List.map (fn Json.Null => NONE
                | Json.String s => SOME (CalendarFormat.fromIsoDate s)
                | v =>
                    (case Json.member ("date", v) of
                       SOME (Json.String s) => SOME (CalendarFormat.fromIsoDate s)
                     | _ => NONE)) vals)
          | _ =>
              Col.fromOptList (Col.string nm) (List.map (fn Json.Null => NONE
                | Json.String s => SOME s
                | v => SOME (Json.encode v)) vals)
        end
      fun buildAll (_, [], acc) = List.rev acc
        | buildAll (ci, c :: rest, acc) = buildAll (ci + 1, rest, colAt (ci, c) :: acc)
    in
      fromColumns (buildAll (0, columns, []))
    end

  fun fromJson (v : Json.value) : t =
    case v of
      Json.Array _ => fromJsonTable (JsonBridge.fromJsonObjects v)
    | _ => fromJsonTable (JsonBridge.fromJsonTable v)

  fun cellToJson (cd : Col.col_data, i : int) : Json.value =
    if Col.isNullAt (cd, i) then Json.Null
    else
      case Col.dataKind cd of
        Col.KInt => Json.int (Col.getIntAt (cd, i))
      | Col.KInt64 => Json.intInf (Int64.toLarge (Col.getInt64At (cd, i)))
      | Col.KReal =>
          let
            val x = Col.getRealAt (cd, i)
            val v = if Real.== (x, 0.0) then 0.0 else x
          in
            if Real.isNan x then Json.Object [("special", Json.String "NaN")]
            else if not (Real.isFinite x) then
              Json.Object [("special", Json.String (if x > 0.0 then "Inf" else "-Inf"))]
            else Json.Number (String.map (fn #"~" => #"-" | c => c) (Real.toString v))
          end
      | Col.KBool => Json.Bool (Col.getBoolAt (cd, i))
      | Col.KDate => Json.String (Col.showAt (cd, i))
      | _ => Json.String (Col.showAt (cd, i))

  fun toJsonTable (rel as Rel r : t) : JsonBridge.tabular =
    let
      val cols = schema rel
      val m = Vector.length (#columns r)
      val rows = List.tabulate (#nrows r, fn ri =>
        List.tabulate (m, fn ci => cellToJson (Vector.sub (#columns r, ci), ri)))
    in
      {columns = cols, rows = rows}
    end

  fun toJson (rel : t) : Json.value =
    JsonBridge.toJsonTable (toJsonTable rel)

  fun fromSqlTable ({columns, rows} : SqliteBridge.sql_table) : t =
    let
      fun colAt (ci : int, (nm : string, ty : string)) : Col.col_data =
        let
          val vals = List.map (fn r => List.nth (r, ci)) rows
        in
          case ty of
            "int" =>
              Col.fromOptList (Col.int nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Int n => SOME (Int64.toInt n)
                | SqliteValue.Real x => SOME (Real.floor x)
                | _ => NONE) vals)
          | "int64" =>
              Col.fromOptList (Col.int64 nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Int n => SOME n
                | _ => NONE) vals)
          | "real" =>
              Col.fromOptList (Col.real nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Real x => SOME x
                | SqliteValue.Int n => SOME (Real.fromLargeInt (Int64.toLarge n))
                | _ => NONE) vals)
          | "bool" =>
              Col.fromOptList (Col.bool nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Int n => SOME (n <> Int64.fromInt 0)
                | _ => NONE) vals)
          | "date" =>
              Col.fromOptList (Col.date nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Int n => SOME (CivilDate.fromRataDie (Int64.toInt n))
                | SqliteValue.Text s => SOME (CalendarFormat.fromIsoDate s)
                | _ => NONE) vals)
          | _ =>
              Col.fromOptList (Col.string nm) (List.map (fn SqliteValue.Null => NONE
                | SqliteValue.Text s => SOME s
                | SqliteValue.Int n => SOME (Int64.toString n)
                | SqliteValue.Real x => SOME (#show OrdHash.realTotal x)
                | SqliteValue.Blob _ => SOME "<blob>") vals)
        end
      fun buildAll (_, [], acc) = List.rev acc
        | buildAll (ci, c :: rest, acc) = buildAll (ci + 1, rest, colAt (ci, c) :: acc)
    in
      fromColumns (buildAll (0, columns, []))
    end

  fun fromSqlite (db : Sqlite.db, tableName : string) : t =
    fromSqlTable (SqliteBridge.loadTable db tableName)

  fun fromSqliteQuery (db : Sqlite.db, sql : string, params : SqliteValue.value list) : t =
    fromSqlTable (SqliteBridge.queryTable (db, sql, params))

  fun cellToSqlite (cd : Col.col_data, i : int) : SqliteValue.value =
    if Col.isNullAt (cd, i) then SqliteValue.Null
    else
      case Col.dataKind cd of
        Col.KInt => SqliteValue.Int (Int64.fromInt (Col.getIntAt (cd, i)))
      | Col.KInt64 => SqliteValue.Int (Col.getInt64At (cd, i))
      | Col.KReal => SqliteValue.Real (Col.getRealAt (cd, i))
      | Col.KBool => SqliteValue.Int (Int64.fromInt (if Col.getBoolAt (cd, i) then 1 else 0))
      | Col.KDate => SqliteValue.Int (Int64.fromInt (Col.getRataDieAt (cd, i)))
      | _ => SqliteValue.Text (Col.showAt (cd, i))

  fun toSqlite (db : Sqlite.db, tableName : string, dropIfExists : bool) (rel as Rel r : t) : unit =
    let
      val cols = schema rel
      val m = Vector.length (#columns r)
      val rows = List.tabulate (#nrows r, fn ri =>
        List.tabulate (m, fn ci => cellToSqlite (Vector.sub (#columns r, ci), ri)))
    in
      SqliteBridge.writeTable db {
        table = tableName,
        columns = cols,
        rows = rows,
        dropIfExists = dropIfExists
      }
    end

  (* ---- TableFmt & REPL Pretty-Printer ---- *)

  fun fmtInputsFrom (title : string option, cols : Col.col_data vector,
                     nrows : int, fdsVal : FdSet.t) : TableFmt.input =
    let
      val m = Vector.length cols
      val colMetas = List.tabulate (m, fn i =>
        let
          val cd = Vector.sub (cols, i)
          val tyStr = Col.kindToString (Col.dataKind cd)
        in
          {name = Col.dataName cd, ty = tyStr, align = TableFmt.alignForType tyStr}
        end)
      val fdStrs = List.map (fn {lhs, rhs} =>
        "{" ^ String.concatWith ", " (FdSet.setToList lhs) ^ "} -> {"
        ^ String.concatWith ", " (FdSet.setToList rhs) ^ "}") (FdSet.toList fdsVal)
      val u = universeOfCols cols
      val keys = FdSet.candidateKeys {universe = u, fds = fdsVal, maxKeys = 3}
      val keySum =
        if List.null (FdSet.toList fdsVal) then NONE
        else
          SOME (String.concatWith "; " (List.map (fn k =>
            "(" ^ String.concatWith ", " (FdSet.setToList k) ^ ")") keys))
      val rows = List.tabulate (nrows, fn ri =>
        List.tabulate (m, fn ci => Col.showOptAt (Vector.sub (cols, ci), ri)))
    in
      {title = title, columns = colMetas, fds = fdStrs, keySummary = keySum,
       nrows = SOME nrows, rows = rows}
    end

  fun toTableFmtInput (Rel r : t) : TableFmt.input =
    fmtInputsFrom (SOME "V2.t", #columns r, #nrows r, #fds r)

  fun toTableFmtInputOrdered (Ordered r : ordered) : TableFmt.input =
    fmtInputsFrom (SOME "V2.ordered", #columns r, #nrows r, #fds r)

  fun formatDoc (cfg : TableFmt.config) (rel : t) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc cfg (toTableFmtInput rel)

  fun formatString (cfg : TableFmt.config) (rel : t) : string =
    TableFmt.formatString cfg (toTableFmtInput rel)

  fun formatOrderedString (cfg : TableFmt.config) (ord : ordered) : string =
    TableFmt.formatString cfg (toTableFmtInputOrdered ord)

  fun prettyRel (_ : int) () (rel : t) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig (toTableFmtInput rel)

  fun prettyOrdered (_ : int) () (ord : ordered) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig (toTableFmtInputOrdered ord)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyRel;
     Compiler.addPrettyPrinter prettyOrdered)

  fun toCanonical (workload : string) (rel as Rel r : t) : ParityHarness.table =
    let
      val m = Vector.length (#columns r)
      val rows = List.tabulate (#nrows r, fn ri =>
        List.tabulate (m, fn ci => Col.toCellAt (Vector.sub (#columns r, ci), ri)))
    in
      {variant = "V2",
       workload = workload,
       ordered = false,
       columns = schema rel,
       rows = rows}
    end

  fun toCanonicalOrdered (workload : string) (ord as Ordered r : ordered) : ParityHarness.table =
    let
      val m = Vector.length (#columns r)
      val rows = List.tabulate (#nrows r, fn ri =>
        List.tabulate (m, fn ci => Col.toCellAt (Vector.sub (#columns r, ci), ri)))
    in
      {variant = "V2",
       workload = workload,
       ordered = true,
       columns = orderedSchema ord,
       rows = rows}
    end
end
