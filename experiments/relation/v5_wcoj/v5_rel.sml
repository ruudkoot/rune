(* V5 (WCOJ / Leapfrog Triejoin & Datalog) full D6 + D7 parity adapter. *)
structure V5 :> V5_REL =
struct
  datatype cell =
      CNull
    | CInt of IntInf.int
    | CReal of real
    | CBool of bool
    | CStr of string
    | CDate of int
    | CList of cell list
    | CCustom of {
        typeId : int,
        cmp : (exn * exn -> order) option,
        hash : (exn -> word) option,
        show : exn -> string,
        value : exn
      }

  type row = cell list

  type 'a custom_ty = {
    typeId : int,
    tyName : string,
    wrap : 'a -> cell,
    unwrap : cell -> 'a
  }

  type 'r codec = {
    columns : (string * string) list,
    encode : 'r -> cell list,
    decode : cell list -> 'r
  }

  datatype nan_policy = TotalOrder | RejectNaN

  type 'r rel = {
    codec : 'r codec,
    keys : string list list,
    nanPolicy : nan_policy,
    trie : cell TrieRel.t
  }

  type 'r ordered = {
    codec : 'r codec,
    keys : string list list,
    nanPolicy : nan_policy,
    rows : 'r vector
  }

  datatype repl_rel = ReplRel of row rel
  datatype repl_ordered = ReplOrdered of row ordered

  exception KeyConflict of string
  exception NaNKey = OrdHash.NaNKey
  exception SchemaError of string
  exception EmptyRelation

  datatype agg_spec =
      AggCount
    | AggSum of string
    | AggMean of string
    | AggMin of string
    | AggMax of string
    | AggStd of string
    | AggVar of string
    | AggMedian of string
    | AggQuantile of string * real
    | AggFirst of string
    | AggLast of string
    | AggCollect of string
    | AggThe of string
    | AggCustom of string * (row list -> cell)

  datatype win_op =
      WinRowNumber
    | WinRank of string
    | WinDenseRank of string
    | WinLag of {col : string, offset : int, default : cell}
    | WinLead of {col : string, offset : int, default : cell}
    | WinCumSum of string
    | WinCumProd of string
    | WinCumMin of string
    | WinCumMax of string
    | WinRollingCount of {col : string, window : int, stat : string}
    | WinRollingRange of {col : string, keyCol : string, span : real, stat : string}

  datatype asof_dir = AsofBackward | AsofForward | AsofNearest

  (* ---- Cell ordering, hashing, conversion ---- *)

  val nextCustomId = ref 1

  fun mkCustomTy (tyName : string) (oh : 'a OrdHash.t) : 'a custom_ty =
    let
      val tid = !nextCustomId
      val () = nextCustomId := tid + 1
      exception Box of 'a
      fun wrap (x : 'a) : cell =
        CCustom {
          typeId = tid,
          cmp = SOME (fn (Box a, Box b) => #compare oh (a, b)
                       | _ => raise SchemaError ("custom type mismatch: " ^ tyName)),
          hash = SOME (fn Box a => #hash oh a
                        | _ => raise SchemaError ("custom type mismatch: " ^ tyName)),
          show = fn Box a => #show oh a | _ => "<" ^ tyName ^ ">",
          value = Box x
        }
      fun unwrap (c : cell) : 'a =
        case c of
          CCustom {value = Box x, ...} => x
        | _ => raise SchemaError ("custom unwrap mismatch: expected " ^ tyName)
    in
      {typeId = tid, tyName = tyName, wrap = wrap, unwrap = unwrap}
    end

  fun mkOpaqueTy (tyName : string) (showFn : 'a -> string) : 'a custom_ty =
    let
      val tid = !nextCustomId
      val () = nextCustomId := tid + 1
      exception Box of 'a
      fun wrap (x : 'a) : cell =
        CCustom {
          typeId = tid,
          cmp = NONE,
          hash = NONE,
          show = fn Box a => showFn a | _ => "<" ^ tyName ^ ">",
          value = Box x
        }
      fun unwrap (c : cell) : 'a =
        case c of
          CCustom {value = Box x, ...} => x
        | _ => raise SchemaError ("opaque unwrap mismatch: expected " ^ tyName)
    in
      {typeId = tid, tyName = tyName, wrap = wrap, unwrap = unwrap}
    end

  fun cellTag (c : cell) : int =
    case c of
      CNull => 0
    | CBool _ => 1
    | CInt _ => 2
    | CReal _ => 3
    | CDate _ => 4
    | CStr _ => 5
    | CList _ => 6
    | CCustom _ => 7

  fun compareCell (pol : nan_policy) (a : cell, b : cell) : order =
    case Int.compare (cellTag a, cellTag b) of
      EQUAL =>
        (case (a, b) of
           (CNull, CNull) => EQUAL
         | (CBool x, CBool y) => #compare OrdHash.bool (x, y)
         | (CInt x, CInt y) => IntInf.compare (x, y)
         | (CReal x, CReal y) =>
             (case pol of
                TotalOrder => #compare OrdHash.realTotal (x, y)
              | RejectNaN => #compare OrdHash.realStrict (x, y))
         | (CDate x, CDate y) => Int.compare (x, y)
         | (CStr x, CStr y) => String.compare (x, y)
         | (CList xs, CList ys) => compareCellList pol (xs, ys)
         | (CCustom r1, CCustom r2) =>
             (case Int.compare (#typeId r1, #typeId r2) of
                EQUAL =>
                  (case #cmp r1 of
                     SOME f => f (#value r1, #value r2)
                   | NONE => EQUAL)
              | ord => ord)
         | _ => EQUAL)
    | ord => ord

  and compareCellList (pol : nan_policy) (xs : cell list, ys : cell list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xt, y :: yt) =>
        case compareCell pol (x, y) of
          EQUAL => compareCellList pol (xt, yt)
        | ord => ord

  fun mixWords (h1 : word, h2 : word) : word =
    let
      val w1 = Word64.fromLarge (Word.toLarge h1)
      val w2 = Word64.fromLarge (Word.toLarge h2)
      val spread = Word64.+ (Word64.<< (w1, 0w6), Word64.>> (w1, 0w2))
      val mixed = Word64.xorb (w1, Word64.+ (Word64.+ (w2, 0wx9e3779b97f4a7c15), spread))
    in
      Word.fromLarge (Word64.toLarge mixed)
    end

  fun hashCell (pol : nan_policy) (c : cell) : word =
    case c of
      CNull => 0w101
    | CBool b => mixWords (0w102, #hash OrdHash.bool b)
    | CInt n => mixWords (0w103, #hash OrdHash.string (IntInf.toString n))
    | CReal r =>
        mixWords (0w104,
          (case pol of
             TotalOrder => #hash OrdHash.realTotal r
           | RejectNaN => #hash OrdHash.realStrict r))
    | CDate d => mixWords (0w105, #hash OrdHash.int d)
    | CStr s => mixWords (0w106, #hash OrdHash.string s)
    | CList xs =>
        List.foldl (fn (x, acc) => mixWords (acc, hashCell pol x)) 0w107 xs
    | CCustom r =>
        (case #hash r of
           SOME h => mixWords (Word.fromInt (#typeId r), h (#value r))
         | NONE => Word.fromInt (#typeId r))

  fun showCell (c : cell) : string =
    case c of
      CNull => "NULL"
    | CBool b => Bool.toString b
    | CInt n => IntInf.toString n
    | CReal r => #show OrdHash.realTotal r
    | CDate rd => CalendarFormat.toIsoDate (CivilDate.fromRataDie rd)
    | CStr s => s
    | CList xs => "[" ^ String.concatWith ", " (List.map showCell xs) ^ "]"
    | CCustom r => (#show r) (#value r)

  fun cellOrdHash (pol : nan_policy) : cell OrdHash.t =
    {compare = compareCell pol,
     hash = hashCell pol,
     show = showCell}

  fun cellToParity (c : cell) : ParityHarness.cell =
    case c of
      CNull => ParityHarness.CNull
    | CInt n => ParityHarness.CInt n
    | CReal r => ParityHarness.CReal r
    | CBool b => ParityHarness.CBool b
    | CStr s => ParityHarness.CStr s
    | CDate d => ParityHarness.CDate d
    | CList _ => ParityHarness.CStr (showCell c)
    | CCustom r => ParityHarness.CStr ((#show r) (#value r))

  fun cellFromParity (c : ParityHarness.cell) : cell =
    case c of
      ParityHarness.CNull => CNull
    | ParityHarness.CInt n => CInt n
    | ParityHarness.CReal r => CReal r
    | ParityHarness.CBool b => CBool b
    | ParityHarness.CStr s => CStr s
    | ParityHarness.CDate d => CDate d

  fun rowCodec (cols : (string * string) list) : row codec =
    {columns = cols,
     encode = fn r => r,
     decode = fn r => r}

  (* ---- Schema, key, NaN, and D6 conflict helpers ---- *)

  fun checkNoDupColNames (cols : (string * string) list) : unit =
    let
      fun go (_, []) = ()
        | go (seen, (n, _) :: rest) =
            if List.exists (fn s => s = n) seen then
              raise SchemaError ("duplicate column name: " ^ n)
            else go (n :: seen, rest)
    in
      go ([], cols)
    end

  fun colIndexOf (cols : (string * string) list, name : string) : int =
    let
      fun go (_, []) = raise SchemaError ("unknown column: " ^ name)
        | go (i, (n, _) :: rest) = if n = name then i else go (i + 1, rest)
    in
      go (0, cols)
    end

  fun colIndicesOf (cols : (string * string) list, names : string list) : int list =
    List.map (fn n => colIndexOf (cols, n)) names

  fun validateKeys (cols : (string * string) list, keys : string list list) : unit =
    List.app (fn ks =>
      (if List.null ks then raise SchemaError "empty key specification" else ();
       ignore (colIndicesOf (cols, ks)))) keys

  fun checkCellNaN (c : cell) : unit =
    case c of
      CReal r => if Real.isNan r then raise NaNKey else ()
    | CList xs => List.app checkCellNaN xs
    | _ => ()

  fun checkRowNaN (pol : nan_policy) (keyIdxs : int list list) (rowVec : cell vector) : unit =
    case pol of
      TotalOrder => ()
    | RejectNaN =>
        if List.null keyIdxs then
          Vector.app checkCellNaN rowVec
        else
          List.app (fn idxs =>
            List.app (fn i => checkCellNaN (Vector.sub (rowVec, i))) idxs) keyIdxs

  fun cellHasOpaque (c : cell) : bool =
    case c of
      CCustom {cmp = NONE, ...} => true
    | CList xs => List.exists cellHasOpaque xs
    | _ => false

  fun cellsExactEqual (pol : nan_policy) (a : cell vector, b : cell vector) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then true
        else
          let
            val ca = Vector.sub (a, i)
            val cb = Vector.sub (b, i)
          in
            if cellHasOpaque ca orelse cellHasOpaque cb then false
            else
              case compareCell pol (ca, cb) of
                EQUAL => go (i + 1)
              | _ => false
          end
    in
      Vector.length b = n andalso go 0
    end

  fun schemaForTrie (cols : (string * string) list) (pol : nan_policy) : (string * cell OrdHash.t) list =
    let
      val oh = cellOrdHash pol
    in
      List.map (fn (n, _) => (n, oh)) cols
    end

  fun checkAndBuildTrie (cols : (string * string) list)
                        (keys : string list list)
                        (pol : nan_policy)
                        (rowVecs : cell vector list) : cell TrieRel.t =
    let
      val () = checkNoDupColNames cols
      val () = validateKeys (cols, keys)
      val ar = List.length cols
      val keyIdxLists = List.map (fn ks => colIndicesOf (cols, ks)) keys
      val () =
        List.app (fn rv =>
          (if Vector.length rv <> ar then
             raise SchemaError "row length does not match column count"
           else ();
           checkRowNaN pol keyIdxLists rv)) rowVecs
      val trieSchema = schemaForTrie cols pol
    in
      if List.null keyIdxLists then
        TrieRel.fromRows trieSchema rowVecs
      else
        let
          (* Insert into TrieRel checking D6 key conflicts per key list *)
          val oh = cellOrdHash pol
          val vecOh = OrdHash.vector oh
          (* Check collisions within rowVecs using sorted arrays per key *)
          val n = List.length rowVecs
          val rowArr = Array.fromList rowVecs
          fun checkKeyIdxs idxs =
            let
              fun keyOf r = Vector.fromList (List.map (fn i => Vector.sub (r, i)) idxs)
              val pairs = Array.tabulate (n, fn i =>
                let val r = Array.sub (rowArr, i)
                in (keyOf r, r) end)
              val () = ArraySort.sort (fn ((k1, _), (k2, _)) => #compare vecOh (k1, k2)) pairs
              fun scan i =
                if i + 1 >= n then ()
                else
                  let
                    val (k1, r1) = Array.sub (pairs, i)
                    val (k2, r2) = Array.sub (pairs, i + 1)
                  in
                    case #compare vecOh (k1, k2) of
                      EQUAL =>
                        if cellsExactEqual pol (r1, r2) then scan (i + 1)
                        else raise KeyConflict ("key collision with differing payload")
                    | _ => scan (i + 1)
                  end
            in
              scan 0
            end
          val () = if n > 1 then List.app checkKeyIdxs keyIdxLists else ()
        in
          TrieRel.fromRows trieSchema rowVecs
        end
    end

  fun empty {codec, keys, nanPolicy} : 'r rel =
    let
      val cols = #columns codec
      val () = checkNoDupColNames cols
      val () = validateKeys (cols, keys)
    in
      {codec = codec,
       keys = keys,
       nanPolicy = nanPolicy,
       trie = TrieRel.empty (schemaForTrie cols nanPolicy)}
    end

  fun fromList {codec, keys, nanPolicy} (rows : 'r list) : 'r rel =
    let
      val enc = #encode codec
      val rowVecs = List.map (fn r => Vector.fromList (enc r)) rows
      val tr = checkAndBuildTrie (#columns codec) keys nanPolicy rowVecs
    in
      {codec = codec, keys = keys, nanPolicy = nanPolicy, trie = tr}
    end

  fun singleton spec (r : 'r) : 'r rel =
    fromList spec [r]

  fun fromRows {columns, keys, nanPolicy} (rows : row list) : row rel =
    fromList {codec = rowCodec columns, keys = keys, nanPolicy = nanPolicy} rows

  fun toRows (rel : 'r rel) : row list =
    TrieRel.toList (#trie rel)

  fun toList (rel : 'r rel) : 'r list =
    let
      val dec = #decode (#codec rel)
    in
      List.map dec (toRows rel)
    end

  fun toTrie (rel : 'r rel) : cell TrieRel.t = #trie rel

  fun fromTrie {codec, keys, nanPolicy} (tr : cell TrieRel.t) : 'r rel =
    let
      val cols = #columns codec
    in
      if List.length cols <> TrieRel.relArity tr then
        raise SchemaError "fromTrie: codec arity does not match trie arity"
      else
        let
          val rowVecs = TrieRel.toVectors tr
          val checked = checkAndBuildTrie cols keys nanPolicy rowVecs
        in
          {codec = codec, keys = keys, nanPolicy = nanPolicy, trie = checked}
        end
    end

  fun size (rel : 'r rel) : int = TrieRel.size (#trie rel)
  fun isEmpty (rel : 'r rel) : bool = TrieRel.isEmpty (#trie rel)
  fun columns (rel : 'r rel) : (string * string) list = #columns (#codec rel)
  fun colNames (rel : 'r rel) : string list = List.map #1 (columns rel)
  fun keys (rel : 'r rel) : string list list = #keys rel
  fun nanPolicy (rel : 'r rel) : nan_policy = #nanPolicy rel

  fun member (r : 'r) (rel : 'r rel) : bool =
    let
      val rv = Vector.fromList ((#encode (#codec rel)) r)
      val keyIdxLists = List.map (fn ks => colIndicesOf (columns rel, ks)) (#keys rel)
      val () = checkRowNaN (#nanPolicy rel) keyIdxLists rv
    in
      TrieRel.member (#trie rel, rv)
    end

  fun lookup (cols : string list) (vals : cell list) (rel : 'r rel) : 'r list =
    let
      val idxs = colIndicesOf (columns rel, cols)
      val () =
        case #nanPolicy rel of
          RejectNaN => List.app checkCellNaN vals
        | TotalOrder => ()
      val matches = TrieRel.lookupPrefix (#trie rel, idxs, vals)
      val dec = #decode (#codec rel)
    in
      List.map (fn v => dec (Vector.foldr (op ::) [] v)) matches
    end

  fun lookupOne (cols : string list) (vals : cell list) (rel : 'r rel) : 'r option =
    case lookup cols vals rel of
      [] => NONE
    | x :: _ => SOME x

  fun rangeLookup (col : string) (lo : cell, hi : cell) (rel : 'r rel) : 'r list =
    let
      val idx = colIndexOf (columns rel, col)
      val () =
        case #nanPolicy rel of
          RejectNaN => (checkCellNaN lo; checkCellNaN hi)
        | TotalOrder => ()
      val matches = TrieRel.rangeLookup (#trie rel, idx, lo, hi)
      val dec = #decode (#codec rel)
    in
      List.map (fn v => dec (Vector.foldr (op ::) [] v)) matches
    end

  fun extractKeyCells (idxs : int list, rv : cell vector) : cell list =
    List.map (fn i => Vector.sub (rv, i)) idxs

  fun insert (r : 'r) (rel : 'r rel) : 'r rel =
    let
      val pol = #nanPolicy rel
      val cols = columns rel
      val rv = Vector.fromList ((#encode (#codec rel)) r)
      val () =
        if Vector.length rv <> List.length cols then
          raise SchemaError "insert: row length mismatch"
        else ()
      val keyIdxLists = List.map (fn ks => colIndicesOf (cols, ks)) (#keys rel)
      val () = checkRowNaN pol keyIdxLists rv
      val exactDup = ref false
      val () =
        List.app (fn idxs =>
          let
            val kVals = extractKeyCells (idxs, rv)
            val hits = TrieRel.lookupPrefix (#trie rel, idxs, kVals)
          in
            List.app (fn oldV =>
              if cellsExactEqual pol (oldV, rv) then exactDup := true
              else raise KeyConflict "insert: key collision with differing payload") hits
          end) keyIdxLists
    in
      if !exactDup then rel
      else
        let
          val single = TrieRel.fromRows (schemaForTrie cols pol) [rv]
        in
          {codec = #codec rel,
           keys = #keys rel,
           nanPolicy = pol,
           trie = TrieRel.union (#trie rel, single)}
        end
    end

  fun removeCollisions (pol : nan_policy, cols : (string * string) list,
                        keyIdxLists : int list list, rv : cell vector,
                        tr : cell TrieRel.t) : cell TrieRel.t =
    if List.null keyIdxLists then tr
    else
      let
        val victims =
          List.concat (List.map (fn idxs =>
            TrieRel.lookupPrefix (tr, idxs, extractKeyCells (idxs, rv))) keyIdxLists)
      in
        if List.null victims then tr
        else
          let
            val victimTrie = TrieRel.fromRows (schemaForTrie cols pol) victims
          in
            TrieRel.diff (tr, victimTrie)
          end
      end

  fun upsert (r : 'r) (rel : 'r rel) : 'r rel =
    let
      val pol = #nanPolicy rel
      val cols = columns rel
      val rv = Vector.fromList ((#encode (#codec rel)) r)
      val keyIdxLists = List.map (fn ks => colIndicesOf (cols, ks)) (#keys rel)
      val () = checkRowNaN pol keyIdxLists rv
      val cleaned = removeCollisions (pol, cols, keyIdxLists, rv, #trie rel)
      val single = TrieRel.fromRows (schemaForTrie cols pol) [rv]
    in
      {codec = #codec rel,
       keys = #keys rel,
       nanPolicy = pol,
       trie = TrieRel.union (cleaned, single)}
    end

  fun insertWith (merge : 'r * 'r -> 'r) (r : 'r) (rel : 'r rel) : 'r rel =
    let
      val pol = #nanPolicy rel
      val cols = columns rel
      val enc = #encode (#codec rel)
      val dec = #decode (#codec rel)
      val rv = Vector.fromList (enc r)
      val keyIdxLists = List.map (fn ks => colIndicesOf (cols, ks)) (#keys rel)
      val () = checkRowNaN pol keyIdxLists rv
      fun findFirstCollision [] = NONE
        | findFirstCollision (idxs :: rest) =
            case TrieRel.lookupPrefix (#trie rel, idxs, extractKeyCells (idxs, rv)) of
              [] => findFirstCollision rest
            | v :: _ => SOME v
    in
      case findFirstCollision keyIdxLists of
        NONE =>
          let
            val single = TrieRel.fromRows (schemaForTrie cols pol) [rv]
          in
            {codec = #codec rel,
             keys = #keys rel,
             nanPolicy = pol,
             trie = TrieRel.union (#trie rel, single)}
          end
      | SOME oldV =>
          let
            val oldR = dec (Vector.foldr (op ::) [] oldV)
            val mergedR = merge (oldR, r)
            val mergedV = Vector.fromList (enc mergedR)
            val () = checkRowNaN pol keyIdxLists mergedV
            val t1 = removeCollisions (pol, cols, keyIdxLists, rv, #trie rel)
            val t2 = removeCollisions (pol, cols, keyIdxLists, mergedV, t1)
            val single = TrieRel.fromRows (schemaForTrie cols pol) [mergedV]
          in
            {codec = #codec rel,
             keys = #keys rel,
             nanPolicy = pol,
             trie = TrieRel.union (t2, single)}
          end
    end

  fun delete (pred : 'r -> bool) (rel : 'r rel) : 'r rel =
    let
      val kept = List.filter (fn r => not (pred r)) (toList rel)
    in
      fromList {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel} kept
    end

  fun deleteByKey (cols : string list) (vals : cell list) (rel : 'r rel) : 'r rel =
    let
      val idxs = colIndicesOf (columns rel, cols)
      val hits = TrieRel.lookupPrefix (#trie rel, idxs, vals)
    in
      if List.null hits then rel
      else
        let
          val victimTrie = TrieRel.fromRows (schemaForTrie (columns rel) (#nanPolicy rel)) hits
        in
          {codec = #codec rel,
           keys = #keys rel,
           nanPolicy = #nanPolicy rel,
           trie = TrieRel.diff (#trie rel, victimTrie)}
        end
    end

  fun update (pred : 'r -> bool) (f : 'r -> 'r) (rel : 'r rel) : 'r rel =
    let
      val updated = List.map (fn r => if pred r then f r else r) (toList rel)
    in
      fromList {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel} updated
    end

  (* ---- Core Relational Algebra ---- *)

  fun select (pred : 'r -> bool) (rel : 'r rel) : 'r rel =
    let
      val kept = List.filter pred (toList rel)
    in
      fromList {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel} kept
    end

  fun project {cols, codec, mapRow, keys} (rel : 'r rel) : 'b rel =
    let
      val () = ignore (colIndicesOf (columns rel, cols))
      val outRows = List.map mapRow (toList rel)
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy rel} outRows
    end

  fun projectCols (cols : string list) (rel : 'r rel) : row rel =
    let
      val idxs = colIndicesOf (columns rel, cols)
      val outCols = List.map (fn i => List.nth (columns rel, i)) idxs
      val tr = TrieRel.projectPerm (#trie rel) idxs
      val keptKeys =
        List.filter (fn ks =>
          List.all (fn k => List.exists (fn c => c = k) cols) ks) (#keys rel)
    in
      {codec = rowCodec outCols,
       keys = keptKeys,
       nanPolicy = #nanPolicy rel,
       trie = tr}
    end

  fun rename (mapping : (string * string) list) (rel : 'r rel) : 'r rel =
    let
      fun ren s =
        case List.find (fn (oldN, _) => oldN = s) mapping of
          SOME (_, newN) => newN
        | NONE => s
      val oldCols = columns rel
      val () =
        List.app (fn (oldN, _) => ignore (colIndexOf (oldCols, oldN))) mapping
      val newCols = List.map (fn (n, t) => (ren n, t)) oldCols
      val () = checkNoDupColNames newCols
      val newKeys = List.map (List.map ren) (#keys rel)
      val newCodec = {
        columns = newCols,
        encode = #encode (#codec rel),
        decode = #decode (#codec rel)
      }
      val newTrie = TrieRel.fromTrie (schemaForTrie newCols (#nanPolicy rel)) (TrieRel.baseTrie (#trie rel))
    in
      {codec = newCodec,
       keys = newKeys,
       nanPolicy = #nanPolicy rel,
       trie = newTrie}
    end

  fun extend {newCols, codec, mapRow, keys} (rel : 'r rel) : 'b rel =
    let
      val () = ignore newCols
      val outRows = List.map mapRow (toList rel)
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy rel} outRows
    end

  fun extendCol ((colName : string, colTy : string), f : 'r -> cell) (rel : 'r rel) : row rel =
    let
      val oldCols = columns rel
      val () =
        if List.exists (fn (n, _) => n = colName) oldCols then
          raise SchemaError ("extendCol: duplicate column " ^ colName)
        else ()
      val outCols = oldCols @ [(colName, colTy)]
      val enc = #encode (#codec rel)
      val outRows = List.map (fn r => enc r @ [f r]) (toList rel)
    in
      fromRows {columns = outCols, keys = #keys rel, nanPolicy = #nanPolicy rel} outRows
    end

  fun checkCompatibleSchemas (opName : string, r1 : 'r rel, r2 : 'r rel) : unit =
    let
      val c1 = columns r1
      val c2 = columns r2
    in
      if List.map #1 c1 <> List.map #1 c2 then
        raise SchemaError (opName ^ ": incompatible column names")
      else ()
    end

  fun union (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val () = checkCompatibleSchemas ("union", r1, r2)
      val pol = #nanPolicy r1
      val cols = columns r1
      val ks = #keys r1
    in
      if List.null ks then
        {codec = #codec r1,
         keys = ks,
         nanPolicy = pol,
         trie = TrieRel.union (#trie r1, #trie r2)}
      else
        let
          val keyIdxLists = List.map (fn k => colIndicesOf (cols, k)) ks
          val r2Rows = TrieRel.toVectors (#trie r2)
          val () =
            List.app (fn rv =>
              (checkRowNaN pol keyIdxLists rv;
               List.app (fn idxs =>
                 let
                   val hits = TrieRel.lookupPrefix (#trie r1, idxs, extractKeyCells (idxs, rv))
                 in
                   List.app (fn oldV =>
                     if cellsExactEqual pol (oldV, rv) then ()
                     else raise KeyConflict "union: key collision with differing payload") hits
                 end) keyIdxLists)) r2Rows
        in
          {codec = #codec r1,
           keys = ks,
           nanPolicy = pol,
           trie = TrieRel.union (#trie r1, #trie r2)}
        end
    end

  fun unionWith (merge : 'r * 'r -> 'r) (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val () = checkCompatibleSchemas ("unionWith", r1, r2)
    in
      List.foldl (fn (row, acc) => insertWith merge row acc) r1 (toList r2)
    end

  fun difference (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val () = checkCompatibleSchemas ("difference", r1, r2)
    in
      {codec = #codec r1,
       keys = #keys r1,
       nanPolicy = #nanPolicy r1,
       trie = TrieRel.diff (#trie r1, #trie r2)}
    end

  fun intersect (r1 : 'r rel, r2 : 'r rel) : 'r rel =
    let
      val () = checkCompatibleSchemas ("intersect", r1, r2)
    in
      {codec = #codec r1,
       keys = #keys r1,
       nanPolicy = #nanPolicy r1,
       trie = TrieRel.inter (#trie r1, #trie r2)}
    end

  fun product {codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val l1 = toList r1
      val l2 = toList r2
      val out =
        List.concat (List.map (fn a => List.map (fn b => combine (a, b)) l2) l1)
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy r1} out
    end

  (* Helper: complete permutation putting prefixCols first *)
  fun permPuttingFirst (cols : (string * string) list, prefixCols : string list) : int list =
    let
      val prefixIdxs = colIndicesOf (cols, prefixCols)
      val ar = List.length cols
      fun go i =
        if i >= ar then []
        else if List.exists (fn x => x = i) prefixIdxs then go (i + 1)
        else i :: go (i + 1)
    in
      prefixIdxs @ go 0
    end

  fun unpermuteVec (perm : int list, pVec : cell vector) : cell list =
    let
      val ar = List.length perm
      val arr = Array.array (ar, CNull)
      fun fill (_, []) = ()
        | fill (i, colIdx :: rest) =
            (Array.update (arr, colIdx, Vector.sub (pVec, i)); fill (i + 1, rest))
    in
      fill (0, perm);
      Array.foldr (op ::) [] arr
    end

  (* Collect all full rows in the subtree below current cursor depth d0 *)
  fun collectCursorSuffixes (c : cell TrieRel.cursor, ar : int, d0 : int,
                             prefix : cell list) : cell vector list =
    if d0 >= ar then [Vector.fromList (List.rev prefix)]
    else
      let
        val buf = Array.array (ar, CNull)
        fun setPrefix (_, []) = ()
          | setPrefix (i, x :: xs) = (Array.update (buf, i, x); setPrefix (i - 1, xs))
        val () = setPrefix (d0 - 1, prefix)
        val acc = ref []
        fun dfs d =
          let
            val () = TrieRel.openLevel c
            fun loop () =
              if TrieRel.atEnd c then ()
              else
                (Array.update (buf, d, TrieRel.key c);
                 if d = ar - 1 then acc := Array.vector buf :: !acc
                 else dfs (d + 1);
                 TrieRel.next c;
                 loop ())
          in
            loop ();
            TrieRel.up c
          end
      in
        dfs d0;
        List.rev (!acc)
      end

  (* Leapfrog-based equijoin over TrieRel *)
  fun equijoin {leftCols, rightCols, codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val k = List.length leftCols
      val () =
        if k <> List.length rightCols then
          raise SchemaError "equijoin: leftCols and rightCols length mismatch"
        else ()
    in
      if k = 0 then product {codec = codec, combine = combine, keys = keys} (r1, r2)
      else if isEmpty r1 orelse isEmpty r2 then
        empty {codec = codec, keys = keys, nanPolicy = #nanPolicy r1}
      else
        let
          val perm1 = permPuttingFirst (columns r1, leftCols)
          val perm2 = permPuttingFirst (columns r2, rightCols)
          val tr1 = TrieRel.permutedTrie (#trie r1) perm1
          val tr2 = TrieRel.permutedTrie (#trie r2) perm2
          val ar1 = TrieRel.trieArity tr1
          val ar2 = TrieRel.trieArity tr2
          val c1 = TrieRel.newCursor tr1
          val c2 = TrieRel.newCursor tr2
          val dec1 = #decode (#codec r1)
          val dec2 = #decode (#codec r2)
          val cmp = compareCell (#nanPolicy r1)
          val pairArr = Array.fromList [c1, c2]
          val outAcc = ref []
          fun walk (d : int, revPrefix : cell list) : unit =
            if d = k then
              let
                val lRows = collectCursorSuffixes (c1, ar1, k, revPrefix)
                val rRows = collectCursorSuffixes (c2, ar2, k, revPrefix)
                val lDecoded = List.map (fn v => dec1 (unpermuteVec (perm1, v))) lRows
                val rDecoded = List.map (fn v => dec2 (unpermuteVec (perm2, v))) rRows
              in
                List.app (fn a =>
                  List.app (fn b =>
                    outAcc := combine (a, b) :: !outAcc) rDecoded) lDecoded
              end
            else
              (TrieRel.openLevel c1;
               TrieRel.openLevel c2;
               Lftj.leapfrogCursors cmp pairArr (fn v => walk (d + 1, v :: revPrefix));
               TrieRel.up c1;
               TrieRel.up c2)
        in
          walk (0, []);
          fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy r1} (List.rev (!outAcc))
        end
    end

  fun equijoinRows {leftCols, rightCols} (r1 : 'a rel, r2 : 'b rel) : row rel =
    let
      val c1 = columns r1
      val c2 = columns r2
      val () = ignore (colIndicesOf (c1, leftCols))
      val rightIdxs = colIndicesOf (c2, rightCols)
      val keepRightIdxs =
        let
          fun go (_, []) = []
            | go (i, (n, t) :: rest) =
                if List.exists (fn ri => ri = i) rightIdxs then go (i + 1, rest)
                else (i, n, t) :: go (i + 1, rest)
        in
          go (0, c2)
        end
      val outCols =
        c1 @ List.map (fn (_, n, t) =>
          let
            val n' = if List.exists (fn (ln, _) => ln = n) c1 then n ^ "_r" else n
          in
            (n', t)
          end) keepRightIdxs
      val enc1 = #encode (#codec r1)
      val enc2 = #encode (#codec r2)
      val keepIdxsVec = Vector.fromList (List.map #1 keepRightIdxs)
      fun combine (a, b) =
        let
          val rowA = enc1 a
          val rowB = Vector.fromList (enc2 b)
          val extraB = Vector.foldr (fn (idx, acc) => Vector.sub (rowB, idx) :: acc) [] keepIdxsVec
        in
          rowA @ extraB
        end
    in
      equijoin {leftCols = leftCols, rightCols = rightCols,
                codec = rowCodec outCols, combine = combine, keys = []} (r1, r2)
    end

  fun naturalJoin (r1 : 'a rel, r2 : 'b rel) : row rel =
    let
      val c1 = columns r1
      val c2 = columns r2
      val common =
        List.mapPartial (fn (n, _) =>
          if List.exists (fn (n2, _) => n2 = n) c2 then SOME n else NONE) c1
    in
      equijoinRows {leftCols = common, rightCols = common} (r1, r2)
    end

  fun naturalJoinWith {codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val c1 = columns r1
      val c2 = columns r2
      val common =
        List.mapPartial (fn (n, _) =>
          if List.exists (fn (n2, _) => n2 = n) c2 then SOME n else NONE) c1
    in
      equijoin {leftCols = common, rightCols = common,
                codec = codec, combine = combine, keys = keys} (r1, r2)
    end

  fun thetaJoin {pred, codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val l1 = toList r1
      val l2 = toList r2
      val out =
        List.concat (List.map (fn a =>
          List.mapPartial (fn b => if pred (a, b) then SOME (combine (a, b)) else NONE) l2) l1)
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy r1} out
    end

  fun semijoin {leftCols, rightCols} (r1 : 'a rel, r2 : 'b rel) : 'a rel =
    let
      val () =
        if List.length leftCols <> List.length rightCols then
          raise SchemaError "semijoin: leftCols and rightCols length mismatch"
        else ()
      val lIdxs = colIndicesOf (columns r1, leftCols)
      val rPerm = permPuttingFirst (columns r2, rightCols)
      val rTrie = TrieRel.permutedTrie (#trie r2) rPerm
      val rProj = TrieRel.projectPerm (#trie r2) (colIndicesOf (columns r2, rightCols))
      val enc1 = #encode (#codec r1)
      val kept =
        List.filter (fn row =>
          let
            val rv = Vector.fromList (enc1 row)
            val keyVec = Vector.fromList (extractKeyCells (lIdxs, rv))
          in
            TrieRel.member (rProj, keyVec)
          end) (toList r1)
      val _ = rTrie
    in
      fromList {codec = #codec r1, keys = #keys r1, nanPolicy = #nanPolicy r1} kept
    end

  fun antijoin {leftCols, rightCols} (r1 : 'a rel, r2 : 'b rel) : 'a rel =
    let
      val () =
        if List.length leftCols <> List.length rightCols then
          raise SchemaError "antijoin: leftCols and rightCols length mismatch"
        else ()
      val lIdxs = colIndicesOf (columns r1, leftCols)
      val rProj = TrieRel.projectPerm (#trie r2) (colIndicesOf (columns r2, rightCols))
      val enc1 = #encode (#codec r1)
      val kept =
        List.filter (fn row =>
          let
            val rv = Vector.fromList (enc1 row)
            val keyVec = Vector.fromList (extractKeyCells (lIdxs, rv))
          in
            not (TrieRel.member (rProj, keyVec))
          end) (toList r1)
    in
      fromList {codec = #codec r1, keys = #keys r1, nanPolicy = #nanPolicy r1} kept
    end

  fun leftJoin {leftCols, rightCols, codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val () =
        if List.length leftCols <> List.length rightCols then
          raise SchemaError "leftJoin: leftCols and rightCols length mismatch"
        else ()
      val lIdxs = colIndicesOf (columns r1, leftCols)
      val rIdxs = colIndicesOf (columns r2, rightCols)
      val enc1 = #encode (#codec r1)
      val dec2 = #decode (#codec r2)
      val out =
        List.concat (List.map (fn a =>
          let
            val keyCells = extractKeyCells (lIdxs, Vector.fromList (enc1 a))
            val matches = TrieRel.lookupPrefix (#trie r2, rIdxs, keyCells)
          in
            case matches of
              [] => [combine (a, NONE)]
            | _ => List.map (fn rv =>
                combine (a, SOME (dec2 (Vector.foldr (op ::) [] rv)))) matches
          end) (toList r1))
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy r1} out
    end

  fun rightJoin {leftCols, rightCols, codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val () =
        if List.length leftCols <> List.length rightCols then
          raise SchemaError "rightJoin: leftCols and rightCols length mismatch"
        else ()
      val lIdxs = colIndicesOf (columns r1, leftCols)
      val rIdxs = colIndicesOf (columns r2, rightCols)
      val enc2 = #encode (#codec r2)
      val dec1 = #decode (#codec r1)
      val out =
        List.concat (List.map (fn b =>
          let
            val keyCells = extractKeyCells (rIdxs, Vector.fromList (enc2 b))
            val matches = TrieRel.lookupPrefix (#trie r1, lIdxs, keyCells)
          in
            case matches of
              [] => [combine (NONE, b)]
            | _ => List.map (fn lv =>
                combine (SOME (dec1 (Vector.foldr (op ::) [] lv)), b)) matches
          end) (toList r2))
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy r1} out
    end

  fun fullJoin {leftCols, rightCols, codec, combine, keys} (r1 : 'a rel, r2 : 'b rel) : 'c rel =
    let
      val () =
        if List.length leftCols <> List.length rightCols then
          raise SchemaError "fullJoin: leftCols and rightCols length mismatch"
        else ()
      val lIdxs = colIndicesOf (columns r1, leftCols)
      val rIdxs = colIndicesOf (columns r2, rightCols)
      val enc1 = #encode (#codec r1)
      val enc2 = #encode (#codec r2)
      val dec1 = #decode (#codec r1)
      val dec2 = #decode (#codec r2)
      val leftPart =
        List.concat (List.map (fn a =>
          let
            val keyCells = extractKeyCells (lIdxs, Vector.fromList (enc1 a))
            val matches = TrieRel.lookupPrefix (#trie r2, rIdxs, keyCells)
          in
            case matches of
              [] => [combine (SOME a, NONE)]
            | _ => List.map (fn rv =>
                combine (SOME a, SOME (dec2 (Vector.foldr (op ::) [] rv)))) matches
          end) (toList r1))
      val unmatchedRight =
        List.mapPartial (fn b =>
          let
            val keyCells = extractKeyCells (rIdxs, Vector.fromList (enc2 b))
            val matches = TrieRel.lookupPrefix (#trie r1, lIdxs, keyCells)
          in
            case matches of
              [] => SOME (combine (NONE, SOME b))
            | _ => NONE
          end) (toList r2)
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy r1} (leftPart @ unmatchedRight)
    end

  fun divide (r : 'a rel, s : 'b rel) : row rel =
    let
      val rCols = columns r
      val sCols = columns s
      val sNames = List.map #1 sCols
      val () =
        List.app (fn sn =>
          if List.exists (fn (rn, _) => rn = sn) rCols then ()
          else raise SchemaError ("divide: divisor column " ^ sn ^ " missing from dividend")) sNames
      val aCols = List.filter (fn (rn, _) => not (List.exists (fn sn => sn = rn) sNames)) rCols
      val aNames = List.map #1 aCols
    in
      if isEmpty s then projectCols aNames r
      else if isEmpty r then
        fromRows {columns = aCols, keys = [], nanPolicy = #nanPolicy r} []
      else if List.null aCols then
        (* Check if all rows of s are in r *)
        let
          val rProj = TrieRel.projectPerm (#trie r) (colIndicesOf (rCols, sNames))
          val sVecs = TrieRel.toVectors (#trie s)
          val allPresent = List.all (fn sv => TrieRel.member (rProj, sv)) sVecs
        in
          fromRows {columns = [], keys = [], nanPolicy = #nanPolicy r}
            (if allPresent then [[]] else [])
        end
      else
        let
          val permR = colIndicesOf (rCols, aNames @ sNames)
          val trR = TrieRel.permutedTrie (#trie r) permR
          val aLen = List.length aNames
          val arR = TrieRel.trieArity trR
          val sVecs = TrieRel.trieToVectorArray (TrieRel.baseTrie (#trie s))
          val sLen = Vector.length sVecs
          val cmpRow = TrieRel.compareRowWith (Vector.tabulate (List.length sNames, fn _ => compareCell (#nanPolicy r)))
          fun isSubsetSorted (cand : cell vector list) : bool =
            let
              val cVec = Vector.fromList cand
              val cLen = Vector.length cVec
              fun go (i, j) =
                if j >= sLen then true
                else if i >= cLen then false
                else
                  case cmpRow (Vector.sub (cVec, i), Vector.sub (sVecs, j)) of
                    LESS => go (i + 1, j)
                  | EQUAL => go (i + 1, j + 1)
                  | GREATER => false
            in
              cLen >= sLen andalso go (0, 0)
            end
          val cur = TrieRel.newCursor trR
          val aBuf = Array.array (aLen, CNull)
          val outAcc = ref []
          fun collectSuffixOnly (d : int, accList : cell list) : cell vector list =
            if d >= arR then [Vector.fromList (List.rev accList)]
            else
              let
                val () = TrieRel.openLevel cur
                val res = ref []
                fun loop () =
                  if TrieRel.atEnd cur then ()
                  else
                    let
                      val sub = collectSuffixOnly (d + 1, TrieRel.key cur :: accList)
                    in
                      res := List.revAppend (sub, !res);
                      TrieRel.next cur;
                      loop ()
                    end
              in
                loop ();
                TrieRel.up cur;
                List.rev (!res)
              end
          fun walkA d =
            let
              val () = TrieRel.openLevel cur
              fun loop () =
                if TrieRel.atEnd cur then ()
                else
                  (Array.update (aBuf, d, TrieRel.key cur);
                   if d = aLen - 1 then
                     let
                       val suffixes = collectSuffixOnly (aLen, [])
                     in
                       if isSubsetSorted suffixes then
                         outAcc := Array.foldr (op ::) [] aBuf :: !outAcc
                       else ()
                     end
                   else walkA (d + 1);
                   TrieRel.next cur;
                   loop ())
            in
              loop ();
              TrieRel.up cur
            end
        in
          walkA 0;
          fromRows {columns = aCols, keys = [], nanPolicy = #nanPolicy r} (List.rev (!outAcc))
        end
    end

  (* ---- WCOJ bridges ---- *)

  fun wcoj {vars, atoms} : row rel =
    let
      val lftjAtoms = List.map (fn (r, vs) => Lftj.atom (toTrie r, vs)) atoms
      val resTrie = Lftj.wcoj {vars = vars, atoms = lftjAtoms}
      val cols = List.map (fn v => (v, "cell")) vars
      val pol =
        case atoms of
          (r, _) :: _ => #nanPolicy r
        | [] => TotalOrder
    in
      fromTrie {codec = rowCodec cols, keys = [], nanPolicy = pol} resTrie
    end

  fun wcojTyped {vars, atoms, codec, keys} : 'r rel =
    let
      val lftjAtoms = List.map (fn (tr, vs) => Lftj.atom (tr, vs)) atoms
      val resTrie = Lftj.wcoj {vars = vars, atoms = lftjAtoms}
    in
      fromTrie {codec = codec, keys = keys, nanPolicy = TotalOrder} resTrie
    end

  (* ---- Grouping & Aggregates ---- *)

  fun cellToRealOpt (c : cell) : real option =
    case c of
      CNull => NONE
    | CInt n => SOME (Real.fromLargeInt n)
    | CReal r => if Real.isNan r then NONE else SOME r
    | CDate d => SOME (Real.fromInt d)
    | _ => raise SchemaError ("expected numeric cell, got " ^ showCell c)

  fun evalAgg (pol : nan_policy) (cols : (string * string) list)
              (spec : agg_spec) (rows : row list) : string * cell =
    case spec of
      AggCount => ("int", CInt (IntInf.fromInt (List.length rows)))
    | AggSum col =>
        let
          val idx = colIndexOf (cols, col)
          val vals = List.mapPartial (fn r =>
            case List.nth (r, idx) of CNull => NONE | c => SOME c) rows
        in
          case vals of
            [] => ("real", CNull)
          | _ =>
              if List.all (fn CInt _ => true | _ => false) vals then
                ("int", CInt (List.foldl (fn (CInt n, s) => IntInf.+ (s, n) | (_, s) => s) (IntInf.fromInt 0) vals))
              else
                let
                  val nums = List.mapPartial cellToRealOpt vals
                in
                  case nums of
                    [] => ("real", CNull)
                  | _ => ("real", CReal (List.foldl (op +) 0.0 nums))
                end
        end
    | AggMean col =>
        let
          val idx = colIndexOf (cols, col)
          val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, idx))) rows
        in
          case nums of
            [] => ("real", CNull)
          | _ => ("real", CReal (#mean (Stats.summarize (Vector.fromList nums))))
        end
    | AggStd col =>
        let
          val idx = colIndexOf (cols, col)
          val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, idx))) rows
        in
          case nums of
            [] => ("real", CNull)
          | [_] => ("real", CReal 0.0)
          | _ => ("real", CReal (#sd (Stats.summarize (Vector.fromList nums))))
        end
    | AggVar col =>
        let
          val idx = colIndexOf (cols, col)
          val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, idx))) rows
        in
          case nums of
            [] => ("real", CNull)
          | [_] => ("real", CReal 0.0)
          | _ => ("real", CReal (#variance (Stats.summarize (Vector.fromList nums))))
        end
    | AggMedian col =>
        let
          val idx = colIndexOf (cols, col)
          val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, idx))) rows
        in
          case nums of
            [] => ("real", CNull)
          | _ => ("real", CReal (Stats.quantile Stats.R7 (Vector.fromList nums, 0.5)))
        end
    | AggQuantile (col, q) =>
        let
          val idx = colIndexOf (cols, col)
          val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, idx))) rows
        in
          case nums of
            [] => ("real", CNull)
          | _ => ("real", CReal (Stats.quantile Stats.R7 (Vector.fromList nums, q)))
        end
    | AggMin col =>
        let
          val idx = colIndexOf (cols, col)
          val ty = #2 (List.nth (cols, idx))
          val vals = List.mapPartial (fn r =>
            case List.nth (r, idx) of CNull => NONE | c => SOME c) rows
        in
          case vals of
            [] => (ty, CNull)
          | x :: xs =>
              (ty, List.foldl (fn (c, best) =>
                case compareCell pol (c, best) of LESS => c | _ => best) x xs)
        end
    | AggMax col =>
        let
          val idx = colIndexOf (cols, col)
          val ty = #2 (List.nth (cols, idx))
          val vals = List.mapPartial (fn r =>
            case List.nth (r, idx) of CNull => NONE | c => SOME c) rows
        in
          case vals of
            [] => (ty, CNull)
          | x :: xs =>
              (ty, List.foldl (fn (c, best) =>
                case compareCell pol (c, best) of GREATER => c | _ => best) x xs)
        end
    | AggFirst col =>
        let
          val idx = colIndexOf (cols, col)
          val ty = #2 (List.nth (cols, idx))
        in
          case rows of
            [] => (ty, CNull)
          | r :: _ => (ty, List.nth (r, idx))
        end
    | AggLast col =>
        let
          val idx = colIndexOf (cols, col)
          val ty = #2 (List.nth (cols, idx))
        in
          case List.rev rows of
            [] => (ty, CNull)
          | r :: _ => (ty, List.nth (r, idx))
        end
    | AggCollect col =>
        let
          val idx = colIndexOf (cols, col)
        in
          ("list", CList (List.map (fn r => List.nth (r, idx)) rows))
        end
    | AggThe col =>
        let
          val idx = colIndexOf (cols, col)
          val ty = #2 (List.nth (cols, idx))
          val vals = List.map (fn r => List.nth (r, idx)) rows
        in
          case vals of
            [] => raise EmptyRelation
          | x :: xs =>
              if List.all (fn y => compareCell pol (x, y) = EQUAL) xs then (ty, x)
              else raise SchemaError ("AggThe: non-unique values in group for column " ^ col)
        end
    | AggCustom (ty, f) => (ty, f rows)

  fun groupRows (pol : nan_policy) (cols : (string * string) list)
                (byCols : string list) (rows : 'a list) (cellsOf : 'a -> row)
                : (cell list * 'a list) list =
    let
      val byIdxs = colIndicesOf (cols, byCols)
      val listOh = OrdHash.list (cellOrdHash pol)
      val tagged =
        List.map (fn r =>
          let
            val cs = cellsOf r
            val k = List.map (fn i => List.nth (cs, i)) byIdxs
          in
            (k, r)
          end) rows
      val sorted =
        ListSort.sort (fn ((k1, _), (k2, _)) => #compare listOh (k1, k2)) tagged
      fun groupSorted [] = []
        | groupSorted ((k0, r0) :: rest) =
            let
              fun takeSame (acc, []) = (List.rev acc, [])
                | takeSame (acc, (k, r) :: xs) =
                    case #compare listOh (k0, k) of
                      EQUAL => takeSame (r :: acc, xs)
                    | _ => (List.rev acc, (k, r) :: xs)
              val (grp, rem) = takeSame ([r0], rest)
            in
              (k0, grp) :: groupSorted rem
            end
    in
      groupSorted sorted
    end

  fun groupBy {by, codec, agg, keys} (rel : 'r rel) : 'b rel =
    let
      val enc = #encode (#codec rel)
      val groups = groupRows (#nanPolicy rel) (columns rel) by (toList rel) enc
      val outRows = List.map agg groups
    in
      fromList {codec = codec, keys = keys, nanPolicy = #nanPolicy rel} outRows
    end

  fun groupByAggs (by : string list) (aggs : (string * agg_spec) list) (rel : 'r rel) : row rel =
    let
      val cols = columns rel
      val byIdxs = colIndicesOf (cols, by)
      val byMeta = List.map (fn i => List.nth (cols, i)) byIdxs
      val pol = #nanPolicy rel
      val groups = groupRows pol cols by (toRows rel) (fn r => r)
      fun inferAggTy (_, AggCount) = "int"
        | inferAggTy (_, AggSum col) = #2 (List.nth (cols, colIndexOf (cols, col)))
        | inferAggTy (_, AggMean _) = "real"
        | inferAggTy (_, AggStd _) = "real"
        | inferAggTy (_, AggVar _) = "real"
        | inferAggTy (_, AggMedian _) = "real"
        | inferAggTy (_, AggQuantile _) = "real"
        | inferAggTy (_, AggMin col) = #2 (List.nth (cols, colIndexOf (cols, col)))
        | inferAggTy (_, AggMax col) = #2 (List.nth (cols, colIndexOf (cols, col)))
        | inferAggTy (_, AggFirst col) = #2 (List.nth (cols, colIndexOf (cols, col)))
        | inferAggTy (_, AggLast col) = #2 (List.nth (cols, colIndexOf (cols, col)))
        | inferAggTy (_, AggCollect _) = "list"
        | inferAggTy (_, AggThe col) = #2 (List.nth (cols, colIndexOf (cols, col)))
        | inferAggTy (_, AggCustom (ty, _)) = ty
      val aggMeta = List.map (fn (n, sp) => (n, inferAggTy (n, sp))) aggs
      val outCols = byMeta @ aggMeta
      val outRows =
        List.map (fn (kCells, grpRows) =>
          let
            val aggCells = List.map (fn (_, sp) => #2 (evalAgg pol cols sp grpRows)) aggs
          in
            kCells @ aggCells
          end) groups
      val outKeys = if List.null by then [] else [by]
    in
      fromRows {columns = outCols, keys = outKeys, nanPolicy = pol} outRows
    end

  (* ---- Tier-2 Ordered Layer & Windows ---- *)

  fun orderBy (cmp : 'r * 'r -> order) (rel : 'r rel) : 'r ordered =
    {codec = #codec rel,
     keys = #keys rel,
     nanPolicy = #nanPolicy rel,
     rows = Vector.fromList (ListSort.sort cmp (toList rel))}

  fun orderByCols (specs : (string * bool) list) (rel : 'r rel) : row ordered =
    let
      val cols = columns rel
      val pol = #nanPolicy rel
      val indexed = List.map (fn (name, asc) => (colIndexOf (cols, name), asc)) specs
      fun cmpRows (r1 : row, r2 : row) : order =
        let
          fun go [] = EQUAL
            | go ((idx, asc) :: rest) =
                let
                  val ord = compareCell pol (List.nth (r1, idx), List.nth (r2, idx))
                in
                  case ord of
                    EQUAL => go rest
                  | LESS => if asc then LESS else GREATER
                  | GREATER => if asc then GREATER else LESS
                end
        in
          go indexed
        end
    in
      {codec = rowCodec cols,
       keys = #keys rel,
       nanPolicy = pol,
       rows = Vector.fromList (ListSort.sort cmpRows (toRows rel))}
    end

  fun orderedFromList {codec, keys, nanPolicy} (rows : 'r list) : 'r ordered =
    {codec = codec, keys = keys, nanPolicy = nanPolicy, rows = Vector.fromList rows}

  fun orderedToList (ord : 'r ordered) : 'r list =
    Vector.foldr (op ::) [] (#rows ord)

  fun orderedToRel (ord : 'r ordered) : 'r rel =
    fromList {codec = #codec ord, keys = #keys ord, nanPolicy = #nanPolicy ord} (orderedToList ord)

  fun orderedSize (ord : 'r ordered) : int = Vector.length (#rows ord)
  fun orderedColumns (ord : 'r ordered) : (string * string) list = #columns (#codec ord)

  fun sliceOrdered (startIdx : int, count : int, ord : 'r ordered) : 'r ordered =
    let
      val v = #rows ord
      val n = Vector.length v
      val lo = Int.max (0, Int.min (n, startIdx))
      val hi = Int.max (lo, Int.min (n, lo + Int.max (0, count)))
    in
      {codec = #codec ord,
       keys = #keys ord,
       nanPolicy = #nanPolicy ord,
       rows = Vector.tabulate (hi - lo, fn i => Vector.sub (v, lo + i))}
    end

  fun head (k : int) (ord : 'r ordered) : 'r ordered = sliceOrdered (0, k, ord)
  fun tail (k : int) (ord : 'r ordered) : 'r ordered =
    let val n = Vector.length (#rows ord)
    in sliceOrdered (Int.max (0, n - k), k, ord) end
  fun slice (lo : int, hi : int) (ord : 'r ordered) : 'r ordered =
    sliceOrdered (lo, hi - lo, ord)

  fun distinct (ord : 'r ordered) : 'r ordered =
    let
      val enc = #encode (#codec ord)
      val pol = #nanPolicy ord
      val listOh = OrdHash.list (cellOrdHash pol)
      val seen = ref []
      fun isSeen k = List.exists (fn s => #compare listOh (s, k) = EQUAL) (!seen)
      val kept =
        List.filter (fn r =>
          let val k = enc r
          in if isSeen k then false else (seen := k :: !seen; true) end)
          (orderedToList ord)
    in
      {codec = #codec ord, keys = #keys ord, nanPolicy = pol, rows = Vector.fromList kept}
    end

  fun dropDuplicates (cols : string list) (ord : 'r ordered) : 'r ordered =
    let
      val idxs = colIndicesOf (orderedColumns ord, cols)
      val enc = #encode (#codec ord)
      val pol = #nanPolicy ord
      val listOh = OrdHash.list (cellOrdHash pol)
      val seen = ref []
      fun isSeen k = List.exists (fn s => #compare listOh (s, k) = EQUAL) (!seen)
      val kept =
        List.filter (fn r =>
          let
            val cs = enc r
            val k = List.map (fn i => List.nth (cs, i)) idxs
          in
            if isSeen k then false else (seen := k :: !seen; true)
          end) (orderedToList ord)
    in
      {codec = #codec ord, keys = #keys ord, nanPolicy = pol, rows = Vector.fromList kept}
    end

  fun concatOrdered (ords : 'r ordered list) : 'r ordered =
    case ords of
      [] => raise SchemaError "concatOrdered: empty list"
    | first :: _ =>
        {codec = #codec first,
         keys = #keys first,
         nanPolicy = #nanPolicy first,
         rows = Vector.concat (List.map #rows ords)}

  fun vstack (rels : 'r rel list) : 'r rel =
    case rels of
      [] => raise SchemaError "vstack: empty list"
    | first :: rest => List.foldl (fn (r, acc) => union (acc, r)) first rest

  fun hstack (r1 : 'a rel, r2 : 'b rel) : row rel =
    let
      val c1 = columns r1
      val c2 = columns r2
      val outCols = c1 @ c2
      val () = checkNoDupColNames outCols
      val l1 = toRows r1
      val l2 = toRows r2
      val () =
        if List.length l1 <> List.length l2 then
          raise SchemaError "hstack: row count mismatch"
        else ()
      val outRows = ListPair.map (fn (a, b) => a @ b) (l1, l2)
    in
      fromRows {columns = outCols, keys = [], nanPolicy = #nanPolicy r1} outRows
    end

  fun hstackOrdered (o1 : 'a ordered, o2 : 'b ordered) : row ordered =
    let
      val c1 = orderedColumns o1
      val c2 = orderedColumns o2
      val outCols = c1 @ c2
      val () = checkNoDupColNames outCols
      val n1 = orderedSize o1
      val n2 = orderedSize o2
      val () = if n1 <> n2 then raise SchemaError "hstackOrdered: row count mismatch" else ()
      val enc1 = #encode (#codec o1)
      val enc2 = #encode (#codec o2)
      val outRows =
        Vector.tabulate (n1, fn i =>
          enc1 (Vector.sub (#rows o1, i)) @ enc2 (Vector.sub (#rows o2, i)))
    in
      {codec = rowCodec outCols, keys = [], nanPolicy = #nanPolicy o1, rows = outRows}
    end

  fun replaceColInRow (idx : int, newVal : cell, r : row) : row =
    let
      fun go (_, []) = []
        | go (i, x :: xs) =
            (if i = idx then newVal else x) :: go (i + 1, xs)
    in
      go (0, r)
    end

  fun isMissingCell (c : cell) : bool =
    case c of
      CNull => true
    | CReal r => Real.isNan r
    | _ => false

  fun fillMissingConst (col : string) (fillVal : cell) (ord : 'r ordered) : row ordered =
    let
      val cols = orderedColumns ord
      val idx = colIndexOf (cols, col)
      val enc = #encode (#codec ord)
      val outRows =
        Vector.map (fn r =>
          let
            val cs = enc r
            val cur = List.nth (cs, idx)
          in
            if isMissingCell cur then replaceColInRow (idx, fillVal, cs) else cs
          end) (#rows ord)
    in
      {codec = rowCodec cols, keys = #keys ord, nanPolicy = #nanPolicy ord, rows = outRows}
    end

  fun fillMissingForward (col : string) (ord : 'r ordered) : row ordered =
    let
      val cols = orderedColumns ord
      val idx = colIndexOf (cols, col)
      val enc = #encode (#codec ord)
      val lastValid = ref NONE
      val outRows =
        Vector.map (fn r =>
          let
            val cs = enc r
            val cur = List.nth (cs, idx)
          in
            if isMissingCell cur then
              case !lastValid of
                NONE => cs
              | SOME v => replaceColInRow (idx, v, cs)
            else (lastValid := SOME cur; cs)
          end) (#rows ord)
    in
      {codec = rowCodec cols, keys = #keys ord, nanPolicy = #nanPolicy ord, rows = outRows}
    end

  fun fillMissingBackward (col : string) (ord : 'r ordered) : row ordered =
    let
      val cols = orderedColumns ord
      val idx = colIndexOf (cols, col)
      val enc = #encode (#codec ord)
      val n = orderedSize ord
      val arr = Array.tabulate (n, fn i => enc (Vector.sub (#rows ord, i)))
      val nextValid = ref NONE
      fun loop i =
        if i < 0 then ()
        else
          let
            val cs = Array.sub (arr, i)
            val cur = List.nth (cs, idx)
          in
            if isMissingCell cur then
              case !nextValid of
                NONE => ()
              | SOME v => Array.update (arr, i, replaceColInRow (idx, v, cs))
            else nextValid := SOME cur;
            loop (i - 1)
          end
    in
      loop (n - 1);
      {codec = rowCodec cols, keys = #keys ord, nanPolicy = #nanPolicy ord, rows = Array.vector arr}
    end

  fun fillMissingGroupMean (by : string list) (col : string) (rel : 'r rel) : row rel =
    let
      val cols = columns rel
      val pol = #nanPolicy rel
      val targetIdx = colIndexOf (cols, col)
      val enc = #encode (#codec rel)
      val groups = groupRows pol cols by (toRows rel) (fn r => r)
      val outRows =
        List.concat (List.map (fn (_, grpRows) =>
          let
            val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, targetIdx))) grpRows
            val meanCell =
              case nums of
                [] => CNull
              | _ => CReal (#mean (Stats.summarize (Vector.fromList nums)))
          in
            List.map (fn r =>
              if isMissingCell (List.nth (r, targetIdx)) then
                replaceColInRow (targetIdx, meanCell, r)
              else r) grpRows
          end) groups)
      val _ = enc
    in
      fromRows {columns = cols, keys = #keys rel, nanPolicy = pol} outRows
    end

  fun dropMissing (colsOpt : string list option) (rel : 'r rel) : 'r rel =
    let
      val cols = columns rel
      val checkIdxs =
        case colsOpt of
          NONE => List.tabulate (List.length cols, fn i => i)
        | SOME ns => colIndicesOf (cols, ns)
      val enc = #encode (#codec rel)
      val kept =
        List.filter (fn r =>
          let val cs = enc r
          in not (List.exists (fn i => isMissingCell (List.nth (cs, i))) checkIdxs) end)
          (toList rel)
    in
      fromList {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel} kept
    end

  fun dropMissingOrdered (colsOpt : string list option) (ord : 'r ordered) : 'r ordered =
    let
      val cols = orderedColumns ord
      val checkIdxs =
        case colsOpt of
          NONE => List.tabulate (List.length cols, fn i => i)
        | SOME ns => colIndicesOf (cols, ns)
      val enc = #encode (#codec ord)
      val kept =
        List.filter (fn r =>
          let val cs = enc r
          in not (List.exists (fn i => isMissingCell (List.nth (cs, i))) checkIdxs) end)
          (orderedToList ord)
    in
      {codec = #codec ord, keys = #keys ord, nanPolicy = #nanPolicy ord, rows = Vector.fromList kept}
    end

  (* ---- Window Functions ---- *)

  fun computeStat (stat : string) (vals : real list) : cell =
    case vals of
      [] => CNull
    | _ =>
        let
          val v = Vector.fromList vals
        in
          case stat of
            "count" => CInt (IntInf.fromInt (List.length vals))
          | "sum" => CReal (List.foldl (op +) 0.0 vals)
          | "mean" => CReal (#mean (Stats.summarize v))
          | "std" => CReal (if List.length vals <= 1 then 0.0 else #sd (Stats.summarize v))
          | "var" => CReal (if List.length vals <= 1 then 0.0 else #variance (Stats.summarize v))
          | "min" => CReal (List.foldl Real.min (hd vals) (tl vals))
          | "max" => CReal (List.foldl Real.max (hd vals) (tl vals))
          | _ => raise SchemaError ("unknown rolling stat: " ^ stat)
        end

  fun evalWinOpOnPartition (pol : nan_policy) (cols : (string * string) list)
                           (part : row vector) (opSpec : win_op) : string * cell vector =
    let
      val n = Vector.length part
    in
      case opSpec of
        WinRowNumber =>
          ("int", Vector.tabulate (n, fn i => CInt (IntInf.fromInt (i + 1))))
      | WinRank col =>
          let
            val idx = colIndexOf (cols, col)
            val arr = Array.array (n, CNull)
            fun go (i, curRank) =
              if i >= n then ()
              else
                let
                  val r =
                    if i = 0 then 1
                    else
                      let
                        val prevC = List.nth (Vector.sub (part, i - 1), idx)
                        val curC = List.nth (Vector.sub (part, i), idx)
                      in
                        case compareCell pol (prevC, curC) of
                          EQUAL => curRank
                        | _ => i + 1
                      end
                in
                  Array.update (arr, i, CInt (IntInf.fromInt r));
                  go (i + 1, r)
                end
          in
            go (0, 1);
            ("int", Array.vector arr)
          end
      | WinDenseRank col =>
          let
            val idx = colIndexOf (cols, col)
            val arr = Array.array (n, CNull)
            fun go (i, curRank) =
              if i >= n then ()
              else
                let
                  val r =
                    if i = 0 then 1
                    else
                      let
                        val prevC = List.nth (Vector.sub (part, i - 1), idx)
                        val curC = List.nth (Vector.sub (part, i), idx)
                      in
                        case compareCell pol (prevC, curC) of
                          EQUAL => curRank
                        | _ => curRank + 1
                      end
                in
                  Array.update (arr, i, CInt (IntInf.fromInt r));
                  go (i + 1, r)
                end
          in
            go (0, 1);
            ("int", Array.vector arr)
          end
      | WinLag {col, offset, default} =>
          let
            val idx = colIndexOf (cols, col)
            val ty = #2 (List.nth (cols, idx))
          in
            (ty, Vector.tabulate (n, fn i =>
              let val j = i - offset
              in if j < 0 orelse j >= n then default else List.nth (Vector.sub (part, j), idx) end))
          end
      | WinLead {col, offset, default} =>
          let
            val idx = colIndexOf (cols, col)
            val ty = #2 (List.nth (cols, idx))
          in
            (ty, Vector.tabulate (n, fn i =>
              let val j = i + offset
              in if j < 0 orelse j >= n then default else List.nth (Vector.sub (part, j), idx) end))
          end
      | WinCumSum col =>
          let
            val idx = colIndexOf (cols, col)
            val acc = ref 0.0
          in
            ("real", Vector.tabulate (n, fn i =>
              case cellToRealOpt (List.nth (Vector.sub (part, i), idx)) of
                NONE => CReal (!acc)
              | SOME x => (acc := !acc + x; CReal (!acc))))
          end
      | WinCumProd col =>
          let
            val idx = colIndexOf (cols, col)
            val acc = ref 1.0
          in
            ("real", Vector.tabulate (n, fn i =>
              case cellToRealOpt (List.nth (Vector.sub (part, i), idx)) of
                NONE => CReal (!acc)
              | SOME x => (acc := !acc * x; CReal (!acc))))
          end
      | WinCumMin col =>
          let
            val idx = colIndexOf (cols, col)
            val ty = #2 (List.nth (cols, idx))
            val best = ref NONE
          in
            (ty, Vector.tabulate (n, fn i =>
              let val c = List.nth (Vector.sub (part, i), idx)
              in
                if isMissingCell c then
                  (case !best of SOME b => b | NONE => CNull)
                else
                  case !best of
                    NONE => (best := SOME c; c)
                  | SOME b =>
                      (case compareCell pol (c, b) of
                         LESS => (best := SOME c; c)
                       | _ => b)
              end))
          end
      | WinCumMax col =>
          let
            val idx = colIndexOf (cols, col)
            val ty = #2 (List.nth (cols, idx))
            val best = ref NONE
          in
            (ty, Vector.tabulate (n, fn i =>
              let val c = List.nth (Vector.sub (part, i), idx)
              in
                if isMissingCell c then
                  (case !best of SOME b => b | NONE => CNull)
                else
                  case !best of
                    NONE => (best := SOME c; c)
                  | SOME b =>
                      (case compareCell pol (c, b) of
                         GREATER => (best := SOME c; c)
                       | _ => b)
              end))
          end
      | WinRollingCount {col, window = w, stat} =>
          let
            val idx = colIndexOf (cols, col)
            val outTy = if stat = "count" then "int" else "real"
          in
            (outTy, Vector.tabulate (n, fn i =>
              let
                val lo = Int.max (0, i - w + 1)
                fun collect (j, acc) =
                  if j > i then List.rev acc
                  else
                    case cellToRealOpt (List.nth (Vector.sub (part, j), idx)) of
                      NONE => collect (j + 1, acc)
                    | SOME x => collect (j + 1, x :: acc)
              in
                computeStat stat (collect (lo, []))
              end))
          end
      | WinRollingRange {col, keyCol, span, stat} =>
          let
            val vIdx = colIndexOf (cols, col)
            val kIdx = colIndexOf (cols, keyCol)
            val outTy = if stat = "count" then "int" else "real"
          in
            (outTy, Vector.tabulate (n, fn i =>
              case cellToRealOpt (List.nth (Vector.sub (part, i), kIdx)) of
                NONE => CNull
              | SOME ki =>
                  let
                    val loKey = ki - span
                    fun collectBack (j, acc) =
                      if j < 0 then acc
                      else
                        case cellToRealOpt (List.nth (Vector.sub (part, j), kIdx)) of
                          NONE => collectBack (j - 1, acc)
                        | SOME kj =>
                            if kj < loKey then acc
                            else
                              case cellToRealOpt (List.nth (Vector.sub (part, j), vIdx)) of
                                NONE => collectBack (j - 1, acc)
                              | SOME x => collectBack (j - 1, x :: acc)
                  in
                    computeStat stat (collectBack (i, []))
                  end))
          end
    end

  fun window {partitionBy, orderBy = ordSpecs, specs} (ord : 'r ordered) : row ordered =
    let
      val cols = orderedColumns ord
      val pol = #nanPolicy ord
      val enc = #encode (#codec ord)
      val n = orderedSize ord
      val taggedRows = List.tabulate (n, fn i => (i, enc (Vector.sub (#rows ord, i))))
      val partIdxs = colIndicesOf (cols, partitionBy)
      val ordIdxs = List.map (fn (name, asc) => (colIndexOf (cols, name), asc)) ordSpecs
      val listOh = OrdHash.list (cellOrdHash pol)
      fun cmpRowBySpecs (r1, r2) =
        let
          fun go [] = EQUAL
            | go ((idx, asc) :: rest) =
                case compareCell pol (List.nth (r1, idx), List.nth (r2, idx)) of
                  EQUAL => go rest
                | LESS => if asc then LESS else GREATER
                | GREATER => if asc then GREATER else LESS
        in
          go ordIdxs
        end
      (* Group into partitions preserving first-seen partition order *)
      val partBuckets : (cell list * (int * row) list ref) list ref = ref []
      val () =
        List.app (fn (origIdx, r) =>
          let
            val pk = List.map (fn i => List.nth (r, i)) partIdxs
          in
            case List.find (fn (k, _) => #compare listOh (k, pk) = EQUAL) (!partBuckets) of
              SOME (_, bucketRef) => bucketRef := (origIdx, r) :: !bucketRef
            | NONE => partBuckets := (pk, ref [(origIdx, r)]) :: !partBuckets
          end) taggedRows
      val outArr = Array.array (n, ([] : row))
      val winColMeta = ref ([] : (string * string) list)
      val () =
        List.app (fn (_, bucketRef) =>
          let
            val items = List.rev (!bucketRef)
            val sortedItems =
              if List.null ordIdxs then items
              else ListSort.sort (fn ((_, r1), (_, r2)) => cmpRowBySpecs (r1, r2)) items
            val partVec = Vector.fromList (List.map #2 sortedItems)
            val winCols =
              List.map (fn (outName, opSpec) =>
                let val (ty, vec) = evalWinOpOnPartition pol cols partVec opSpec
                in ((outName, ty), vec) end) specs
            val () =
              if List.null (!winColMeta) then
                winColMeta := List.map #1 winCols
              else ()
            val m = Vector.length partVec
            fun writeRow j =
              if j >= m then ()
              else
                let
                  val origIdx = #1 (List.nth (sortedItems, j))
                  val baseRow = Vector.sub (partVec, j)
                  val extra = List.map (fn (_, vec) => Vector.sub (vec, j)) winCols
                in
                  Array.update (outArr, origIdx, baseRow @ extra);
                  writeRow (j + 1)
                end
          in
            writeRow 0
          end) (List.rev (!partBuckets))
      val finalMeta =
        if List.null (!winColMeta) then
          List.map (fn (n, _) => (n, "real")) specs
        else !winColMeta
      val outCols = cols @ finalMeta
      val () = checkNoDupColNames outCols
    in
      {codec = rowCodec outCols,
       keys = #keys ord,
       nanPolicy = pol,
       rows = Array.vector outArr}
    end

  fun windowMap {partitionBy, orderBy = cmp, apply, codec, keys} (ord : 'r ordered) : 'b ordered =
    let
      val pol = #nanPolicy ord
      val listOh = OrdHash.list (cellOrdHash pol)
      val items = orderedToList ord
      val buckets : (cell list * 'r list ref) list ref = ref []
      val () =
        List.app (fn r =>
          let val pk = partitionBy r
          in
            case List.find (fn (k, _) => #compare listOh (k, pk) = EQUAL) (!buckets) of
              SOME (_, bRef) => bRef := r :: !bRef
            | NONE => buckets := (pk, ref [r]) :: !buckets
          end) items
      val outRows =
        List.concat (List.map (fn (_, bRef) =>
          let
            val sorted = ListSort.sort cmp (List.rev (!bRef))
          in
            apply sorted
          end) (List.rev (!buckets)))
    in
      orderedFromList {codec = codec, keys = keys, nanPolicy = pol} outRows
    end

  (* ---- asofJoin ---- *)

  fun asofJoin {by = (byL, byR), key = (keyL, keyR), dir, tol, codec, combine, keys}
               (leftOrd : 'a ordered, rightOrd : 'b ordered) : 'c ordered =
    let
      val pol = #nanPolicy leftOrd
      val listOh = OrdHash.list (cellOrdHash pol)
      val rightItems = orderedToList rightOrd
      (* Bucket right rows by group key, sorted ascending by keyR *)
      val rBuckets : (cell list * (real * 'b) vector) list ref = ref []
      val tmpBuckets : (cell list * (real * 'b) list ref) list ref = ref []
      val () =
        List.app (fn rb =>
          let
            val gk = byR rb
            val item = (keyR rb, rb)
          in
            case List.find (fn (k, _) => #compare listOh (k, gk) = EQUAL) (!tmpBuckets) of
              SOME (_, rRef) => rRef := item :: !rRef
            | NONE => tmpBuckets := (gk, ref [item]) :: !tmpBuckets
          end) rightItems
      val () =
        rBuckets :=
          List.map (fn (k, rRef) =>
            let
              val sorted = ListSort.sort (fn ((k1, _), (k2, _)) => #compare OrdHash.realTotal (k1, k2)) (!rRef)
            in
              (k, Vector.fromList sorted)
            end) (!tmpBuckets)
      fun withinTol (kl : real, kr : real) : bool =
        case tol of
          NONE => true
        | SOME t => Real.abs (kl - kr) <= t
      fun matchInVec (kl : real, v : (real * 'b) vector) : 'b option =
        let
          val n = Vector.length v
        in
          if n = 0 then NONE
          else
            (* Binary search: first index i with key >= kl *)
            let
              fun lb (lo, hi) =
                if lo >= hi then lo
                else
                  let val mid = lo + (hi - lo) div 2
                  in if #1 (Vector.sub (v, mid)) < kl then lb (mid + 1, hi) else lb (lo, mid) end
              val idx = lb (0, n)
            in
              case dir of
                AsofBackward =>
                  (* Greatest index with key <= kl: if idx < n and key(idx) == kl, take last equal *)
                  let
                    fun lastEq j =
                      if j + 1 < n andalso Real.== (#1 (Vector.sub (v, j + 1)), kl) then lastEq (j + 1)
                      else j
                    val cand =
                      if idx < n andalso Real.== (#1 (Vector.sub (v, idx)), kl) then lastEq idx
                      else idx - 1
                  in
                    if cand >= 0 then
                      let val (kr, rb) = Vector.sub (v, cand)
                      in if withinTol (kl, kr) then SOME rb else NONE end
                    else NONE
                  end
              | AsofForward =>
                  if idx < n then
                    let val (kr, rb) = Vector.sub (v, idx)
                    in if withinTol (kl, kr) then SOME rb else NONE end
                  else NONE
              | AsofNearest =>
                  let
                    val cands =
                      (if idx > 0 then [Vector.sub (v, idx - 1)] else []) @
                      (if idx < n then [Vector.sub (v, idx)] else [])
                  in
                    case cands of
                      [] => NONE
                    | [(kr, rb)] => if withinTol (kl, kr) then SOME rb else NONE
                    | [(kr1, rb1), (kr2, rb2)] =>
                        let
                          val d1 = Real.abs (kl - kr1)
                          val d2 = Real.abs (kl - kr2)
                          val (bestK, bestB) = if d1 <= d2 then (kr1, rb1) else (kr2, rb2)
                        in
                          if withinTol (kl, bestK) then SOME bestB else NONE
                        end
                    | _ => NONE
                  end
            end
        end
      val outRows =
        List.map (fn la =>
          let
            val gk = byL la
            val kl = keyL la
            val matched =
              case List.find (fn (k, _) => #compare listOh (k, gk) = EQUAL) (!rBuckets) of
                NONE => NONE
              | SOME (_, vec) => matchInVec (kl, vec)
          in
            combine (la, matched)
          end) (orderedToList leftOrd)
    in
      orderedFromList {codec = codec, keys = keys, nanPolicy = pol} outRows
    end

  fun asofJoinCols {by, leftKey, rightKey, dir, tol}
                   (leftOrd : row ordered, rightOrd : row ordered) : row ordered =
    let
      val cL = orderedColumns leftOrd
      val cR = orderedColumns rightOrd
      val byLIdxs = colIndicesOf (cL, by)
      val byRIdxs = colIndicesOf (cR, by)
      val lkIdx = colIndexOf (cL, leftKey)
      val rkIdx = colIndexOf (cR, rightKey)
      val keepR =
        let
          fun go (_, []) = []
            | go (i, (n, t) :: rest) =
                if List.exists (fn bi => bi = i) byRIdxs then go (i + 1, rest)
                else
                  let val n' = if List.exists (fn (ln, _) => ln = n) cL then n ^ "_r" else n
                  in (i, n', t) :: go (i + 1, rest) end
        in
          go (0, cR)
        end
      val outCols = cL @ List.map (fn (_, n, t) => (n, t)) keepR
      val nullPadding = List.map (fn _ => CNull) keepR
      fun getKey idx row =
        case cellToRealOpt (List.nth (row, idx)) of
          SOME x => x
        | NONE => raise SchemaError "asofJoinCols: missing/non-numeric asof key"
      fun combine (la, rbOpt) =
        case rbOpt of
          NONE => la @ nullPadding
        | SOME rb =>
            la @ List.map (fn (i, _, _) => List.nth (rb, i)) keepR
    in
      asofJoin {
        by = (fn la => List.map (fn i => List.nth (la, i)) byLIdxs,
              fn rb => List.map (fn i => List.nth (rb, i)) byRIdxs),
        key = (getKey lkIdx, getKey rkIdx),
        dir = dir,
        tol = tol,
        codec = rowCodec outCols,
        combine = combine,
        keys = []
      } (leftOrd, rightOrd)
    end

  (* ---- Reshaping, Summary, Sampling ---- *)

  fun pivot {index, pivotCol, valueCol, pivotVals, agg, fill} (rel : 'r rel) : row rel =
    let
      val cols = columns rel
      val pol = #nanPolicy rel
      val oh = cellOrdHash pol
      val idxCols = colIndicesOf (cols, index)
      val pColIdx = colIndexOf (cols, pivotCol)
      val vColIdx = colIndexOf (cols, valueCol)
      val vTy = #2 (List.nth (cols, vColIdx))
      val allRows = toRows rel
      val pVals =
        case pivotVals of
          SOME vs => vs
        | NONE =>
            let
              val raw = List.map (fn r => List.nth (r, pColIdx)) allRows
              val sorted = ListSort.sort (#compare oh) raw
              fun dedup [] = []
                | dedup [x] = [x]
                | dedup (x :: y :: rest) =
                    case #compare oh (x, y) of
                      EQUAL => dedup (x :: rest)
                    | _ => x :: dedup (y :: rest)
            in
              dedup sorted
            end
      val indexMeta = List.map (fn i => List.nth (cols, i)) idxCols
      val pivMeta = List.map (fn pv => (showCell pv, vTy)) pVals
      val outCols = indexMeta @ pivMeta
      val () = checkNoDupColNames outCols
      val groups = groupRows pol cols index allRows (fn r => r)
      val outRows =
        List.map (fn (kCells, grpRows) =>
          let
            val pivCells =
              List.map (fn pv =>
                let
                  val matchingVals =
                    List.mapPartial (fn r =>
                      case #compare oh (List.nth (r, pColIdx), pv) of
                        EQUAL => SOME (List.nth (r, vColIdx))
                      | _ => NONE) grpRows
                in
                  case matchingVals of
                    [] => fill
                  | _ => agg matchingVals
                end) pVals
          in
            kCells @ pivCells
          end) groups
      val outKeys = if List.null index then [] else [index]
    in
      fromRows {columns = outCols, keys = outKeys, nanPolicy = pol} outRows
    end

  fun melt {idCols, valueCols, varName, valueName} (rel : 'r rel) : row rel =
    let
      val cols = columns rel
      val pol = #nanPolicy rel
      val idIdxs = colIndicesOf (cols, idCols)
      val valIdxs = colIndicesOf (cols, valueCols)
      val idMeta = List.map (fn i => List.nth (cols, i)) idIdxs
      val valTy =
        case valIdxs of
          [] => "string"
        | i :: _ => #2 (List.nth (cols, i))
      val outCols = idMeta @ [(varName, "string"), (valueName, valTy)]
      val () = checkNoDupColNames outCols
      val outRows =
        List.concat (List.map (fn r =>
          let
            val idCells = List.map (fn i => List.nth (r, i)) idIdxs
          in
            ListPair.map (fn (vName, vIdx) =>
              idCells @ [CStr vName, List.nth (r, vIdx)]) (valueCols, valIdxs)
          end) (toRows rel))
    in
      fromRows {columns = outCols, keys = [], nanPolicy = pol} outRows
    end

  fun explode (col : string) (rel : 'r rel) : row rel =
    let
      val cols = columns rel
      val idx = colIndexOf (cols, col)
      val outCols =
        List.tabulate (List.length cols, fn i =>
          let val (n, t) = List.nth (cols, i)
          in if i = idx then (n, if t = "list" then "cell" else t) else (n, t) end)
      val outRows =
        List.concat (List.map (fn r =>
          case List.nth (r, idx) of
            CList xs => List.map (fn x => replaceColInRow (idx, x, r)) xs
          | _ => [r]) (toRows rel))
    in
      fromRows {columns = outCols, keys = [], nanPolicy = #nanPolicy rel} outRows
    end

  fun describe (rel : 'r rel) : row rel =
    let
      val cols = columns rel
      val rows = toRows rel
      val outCols = [
        ("column", "string"),
        ("count", "int"),
        ("mean", "real"),
        ("std", "real"),
        ("min", "real"),
        ("q25", "real"),
        ("median", "real"),
        ("q75", "real"),
        ("max", "real")
      ]
      fun colSummary (ci, (name, _)) : row option =
        let
          val nums = List.mapPartial (fn r => cellToRealOpt (List.nth (r, ci))) rows
                     handle SchemaError _ => []
        in
          case nums of
            [] => NONE
          | _ =>
              let
                val vec = Vector.fromList nums
                val s = Stats.summarize vec
              in
                SOME [
                  CStr name,
                  CInt (IntInf.fromInt (#n s)),
                  CReal (#mean s),
                  CReal (#sd s),
                  CReal (#min s),
                  CReal (#q25 s),
                  CReal (#median s),
                  CReal (#q75 s),
                  CReal (#max s)
                ]
              end
        end
      val descRows =
        List.mapPartial colSummary (List.tabulate (List.length cols, fn i => (i, List.nth (cols, i))))
    in
      fromRows {columns = outCols, keys = [["column"]], nanPolicy = #nanPolicy rel} descRows
    end

  fun sample {n = k, seed, replace} (rel : 'r rel) : 'r rel =
    let
      val vec = Vector.fromList (toList rel)
      val len = Vector.length vec
    in
      if len = 0 orelse k <= 0 then
        empty {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel}
      else if replace then
        let
          fun draw (i, g, acc) =
            if i >= k then List.rev acc
            else
              let val (idx, g') = Random.int (0, len - 1) g
              in draw (i + 1, g', Vector.sub (vec, idx) :: acc) end
          val chosen = draw (0, Random.fromSeed seed, [])
        in
          fromList {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel} chosen
        end
      else
        let
          val take = Int.min (k, len)
          val arr = Array.tabulate (len, fn i => Vector.sub (vec, i))
          fun shuffle (i, g, acc) =
            if i >= take then List.rev acc
            else
              let
                val (j, g') = Random.int (i, len - 1) g
                val tmp = Array.sub (arr, i)
                val chosen = Array.sub (arr, j)
              in
                Array.update (arr, i, chosen);
                Array.update (arr, j, tmp);
                shuffle (i + 1, g', chosen :: acc)
              end
          val chosen = shuffle (0, Random.fromSeed seed, [])
        in
          fromList {codec = #codec rel, keys = #keys rel, nanPolicy = #nanPolicy rel} chosen
        end
    end

  (* ---- Shared I/O Bridges, TableFmt, REPL Printers, ParityHarness ---- *)

  fun isMissingToken (cfg : Csv.config) (s : string) : bool =
    List.exists (fn t => t = s) (#missingTokens cfg)

  fun parseCellByType (cfg : Csv.config) (ty : Csv.inferred_type) (raw : string) : cell =
    if isMissingToken cfg raw then CNull
    else
      case ty of
        Csv.TInt =>
          (case IntInf.fromString raw of
             SOME n => CInt n
           | NONE => CStr raw)
      | Csv.TReal =>
          (case Real.fromString raw of
             SOME r => CReal r
           | NONE => CStr raw)
      | Csv.TDate =>
          (CDate (CivilDate.toRataDie (CalendarFormat.fromIsoDate raw))
           handle _ => CStr raw)
      | Csv.TBool =>
          (case String.map Char.toLower raw of
             "true" => CBool true
           | "false" => CBool false
           | _ => CStr raw)
      | Csv.TString => CStr raw

  fun csvTableToRel (cfg : Csv.config) (tbl : Csv.table) : row rel =
    let
      val inferred = Csv.inferSchema cfg tbl
      val cols = List.map (fn s => (#name s, Csv.typeToString (#ty s))) inferred
      val tys = List.map #ty inferred
      val rows =
        List.map (fn r => ListPair.map (fn (ty, s) => parseCellByType cfg ty s) (tys, r))
          (#rows tbl)
    in
      fromRows {columns = cols, keys = [], nanPolicy = TotalOrder} rows
    end

  fun fromCsv (cfg : Csv.config) (path : string) : row rel =
    csvTableToRel cfg (Csv.parseFile cfg path)

  fun fromCsvString (cfg : Csv.config) (s : string) : row rel =
    csvTableToRel cfg (Csv.parseString cfg s)

  fun cellToCsvStr (c : cell) : string =
    case c of
      CNull => ""
    | _ => showCell c

  fun toCsvTable (rel : 'r rel) : Csv.table =
    {headers = colNames rel,
     rows = List.map (List.map cellToCsvStr) (toRows rel)}

  fun toCsvString (cfg : Csv.config) (rel : 'r rel) : string =
    Csv.writeString cfg (toCsvTable rel)

  fun toCsvFile (cfg : Csv.config) (path : string) (rel : 'r rel) : unit =
    Csv.writeFile cfg path (toCsvTable rel)

  fun cellFromJson (tyHint : string) (v : Json.value) : cell =
    cellFromParity (ParityHarness.cellFromJson tyHint v)

  fun cellToJson (c : cell) : Json.value =
    ParityHarness.cellToJson (cellToParity c)

  fun fromJsonTable (tab : JsonBridge.tabular) : row rel =
    let
      val cols = #columns tab
      val tys = List.map #2 cols
      val rows =
        List.map (fn r => ListPair.map (fn (ty, v) => cellFromJson ty v) (tys, r)) (#rows tab)
    in
      fromRows {columns = cols, keys = [], nanPolicy = TotalOrder} rows
    end

  fun toJsonTable (rel : 'r rel) : JsonBridge.tabular =
    {columns = columns rel,
     rows = List.map (List.map cellToJson) (toRows rel)}

  fun cellFromSqlite (tyHint : string) (v : SqliteValue.value) : cell =
    case v of
      SqliteValue.Null => CNull
    | SqliteValue.Int n =>
        let val ni = IntInf.fromLarge (Int64.toLarge n)
        in
          if tyHint = "bool" then CBool (ni <> IntInf.fromInt 0)
          else if tyHint = "date" then CDate (IntInf.toInt ni)
          else CInt ni
        end
    | SqliteValue.Real r => CReal r
    | SqliteValue.Text s => CStr s
    | SqliteValue.Blob b => CStr ("<blob:" ^ Int.toString (Word8Vector.length b) ^ ">")

  fun cellToSqlite (c : cell) : SqliteValue.value =
    case c of
      CNull => SqliteValue.Null
    | CInt n => SqliteValue.Int (Int64.fromLarge (IntInf.toLarge n))
    | CReal r => SqliteValue.Real r
    | CBool b => SqliteValue.Int (Int64.fromInt (if b then 1 else 0))
    | CDate d => SqliteValue.Int (Int64.fromInt d)
    | CStr s => SqliteValue.Text s
    | _ => SqliteValue.Text (showCell c)

  fun sqlTableToRel (t : SqliteBridge.sql_table) : row rel =
    let
      val cols = #columns t
      val tys = List.map #2 cols
      val rows =
        List.map (fn r => ListPair.map (fn (ty, v) => cellFromSqlite ty v) (tys, r)) (#rows t)
    in
      fromRows {columns = cols, keys = [], nanPolicy = TotalOrder} rows
    end

  fun fromSqliteTable (db : Sqlite.db) (tableName : string) : row rel =
    sqlTableToRel (SqliteBridge.loadTable db tableName)

  fun fromSqliteQuery (db : Sqlite.db, sql : string, params : SqliteValue.value list) : row rel =
    sqlTableToRel (SqliteBridge.queryTable (db, sql, params))

  fun fromSqliteQueryCounted (counter : SqliteBridge.step_counter)
                             (db : Sqlite.db, sql : string, params : SqliteValue.value list) : row rel =
    sqlTableToRel (SqliteBridge.queryTableCounted counter (db, sql, params))

  fun toSqliteTable (db : Sqlite.db) {table, dropIfExists} (rel : 'r rel) : unit =
    SqliteBridge.writeTable db {
      table = table,
      columns = columns rel,
      rows = List.map (List.map cellToSqlite) (toRows rel),
      dropIfExists = dropIfExists
    }

  fun toTableFmtInput (cols : (string * string) list)
                      (ks : string list list)
                      (rows : row list)
                      (title : string option) : TableFmt.input =
    let
      val keySum =
        case ks of
          [] => NONE
        | _ =>
            SOME (String.concatWith " | "
              (List.map (fn k => "{" ^ String.concatWith ", " k ^ "}") ks))
      fun cellOpt CNull = NONE
        | cellOpt c = SOME (showCell c)
    in
      {title = title,
       columns = List.map (fn (n, ty) =>
         {name = n, ty = ty, align = TableFmt.alignForType ty}) cols,
       fds = [],
       keySummary = keySum,
       nrows = SOME (List.length rows),
       rows = List.map (List.map cellOpt) rows}
    end

  fun formatDoc (cfg : TableFmt.config) (rel : 'r rel) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc cfg (toTableFmtInput (columns rel) (#keys rel) (toRows rel) (SOME "V5.rel"))

  fun formatString (cfg : TableFmt.config) (rel : 'r rel) : string =
    TableFmt.formatString cfg (toTableFmtInput (columns rel) (#keys rel) (toRows rel) (SOME "V5.rel"))

  fun formatOrderedString (cfg : TableFmt.config) (ord : 'r ordered) : string =
    let
      val enc = #encode (#codec ord)
      val rows = List.map enc (orderedToList ord)
    in
      TableFmt.formatString cfg (toTableFmtInput (orderedColumns ord) (#keys ord) rows (SOME "V5.ordered"))
    end

  fun prettyReplRel (_ : int) () (ReplRel rel) : Compiler.pretty =
    RelReplPrinter.formatTable TableFmt.defaultConfig
      (toTableFmtInput (columns rel) (#keys rel) (toRows rel) (SOME "V5.rel"))

  fun prettyReplOrdered (_ : int) () (ReplOrdered ord) : Compiler.pretty =
    let
      val enc = #encode (#codec ord)
      val rows = List.map enc (orderedToList ord)
    in
      RelReplPrinter.formatTable TableFmt.defaultConfig
        (toTableFmtInput (orderedColumns ord) (#keys ord) rows (SOME "V5.ordered"))
    end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyReplRel;
     Compiler.addPrettyPrinter prettyReplOrdered)

  fun toCanonical {workload} (rel : 'r rel) : ParityHarness.table =
    {variant = "V5",
     workload = workload,
     ordered = false,
     columns = columns rel,
     rows = List.map (List.map cellToParity) (toRows rel)}

  fun orderedToCanonical {workload} (ord : 'r ordered) : ParityHarness.table =
    let
      val enc = #encode (#codec ord)
      val rows = List.map (fn r => List.map cellToParity (enc r)) (orderedToList ord)
    in
      {variant = "V5",
       workload = workload,
       ordered = true,
       columns = orderedColumns ord,
       rows = rows}
    end
end
