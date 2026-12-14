(* Pure Standard ML Basis runtime backend for Rune's experimental relation extension (V6).
 *
 * Self-contained with zero dependencies on lib/collections, lib/pretty, or _prim,
 * so programs compiled with --experimental-relations only need this single file
 * (and REPL sessions preload it automatically).
 *)
structure RelRt =
struct
  exception KeyConflict of string
  exception NaNKey
  exception EmptyRelation

  type 'a dict = {
    compare : 'a * 'a -> order,
    hash : 'a -> word,
    show : 'a -> string
  }

  fun makeDict {compare : 'a * 'a -> order, hash : 'a -> word} : 'a dict =
    {compare = compare, hash = hash, show = fn _ => "<val>"}

  fun makeShowDict (d : 'a dict) : 'a dict = d

  fun contramapDict (f : 'b -> 'a) (d : 'a dict) : 'b dict = {
    compare = fn (x, y) => #compare d (f x, f y),
    hash = fn x => #hash d (f x),
    show = fn x => #show d (f x)
  }

  (* ---- SplitMix64 / FNV-1a portable 63-bit-safe hashing (matches OrdHash) ---- *)

  fun mix64 (w : Word64.word) : Word64.word =
    let
      val z1 = Word64.* (Word64.xorb (w, Word64.>> (w, 0w30)), 0wxbf58476d1ce4e5b9)
      val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), 0wx94d049bb133111eb)
    in
      Word64.xorb (z2, Word64.>> (z2, 0w31))
    end

  fun toWord (w : Word64.word) : word =
    Word.fromLarge (Word64.toLarge w)

  fun fromWord (w : word) : Word64.word =
    Word64.fromLarge (Word.toLarge w)

  fun combine64 (h1 : Word64.word, h2 : Word64.word) : Word64.word =
    let
      val spread = Word64.+ (Word64.<< (h1, 0w6), Word64.>> (h1, 0w2))
    in
      mix64 (Word64.xorb (h1, Word64.+ (Word64.+ (h2, 0wx9e3779b97f4a7c15), spread)))
    end

  fun hashCombine (h1 : word, h2 : word) : word =
    toWord (combine64 (fromWord h1, fromWord h2))

  fun hashTag (tag : int) : word =
    toWord (mix64 (Word64.fromInt tag))

  fun hashInt64Bits (w : Word64.word) : word =
    toWord (mix64 w)

  fun bytesToWord64BE (v : Word8Vector.vector) : Word64.word =
    let
      fun b i = Word64.fromLarge (Word8.toLarge (Word8Vector.sub (v, i)))
    in
      Word64.orb (Word64.<< (b 0, 0w56),
        Word64.orb (Word64.<< (b 1, 0w48),
          Word64.orb (Word64.<< (b 2, 0w40),
            Word64.orb (Word64.<< (b 3, 0w32),
              Word64.orb (Word64.<< (b 4, 0w24),
                Word64.orb (Word64.<< (b 5, 0w16),
                  Word64.orb (Word64.<< (b 6, 0w8), b 7)))))))
    end

  fun hashString64 (s : string) : Word64.word =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then mix64 h
        else
          let
            val c = Word64.fromInt (Char.ord (String.sub (s, i)))
            val h' = Word64.* (Word64.xorb (h, c), 0wx100000001b3)
          in
            go (i + 1, h')
          end
    in
      go (0, 0wxcbf29ce484222325)
    end

  (* ---- Built-in total order + hash dictionaries ---- *)

  val unitDict : unit dict = {
    compare = fn ((), ()) => EQUAL,
    hash = fn () => 0w1,
    show = fn () => "()"
  }

  val boolDict : bool dict = {
    compare = fn (false, false) => EQUAL
                 | (false, true) => LESS
                 | (true, false) => GREATER
                 | (true, true) => EQUAL,
    hash = fn b => if b then toWord (mix64 0w1231) else toWord (mix64 0w1237),
    show = Bool.toString
  }

  val intDict : int dict = {
    compare = Int.compare,
    hash = fn n => hashInt64Bits (Word64.fromLargeInt (Int.toLarge n)),
    show = Int.toString
  }

  val int64Dict : Int64.int dict = {
    compare = Int64.compare,
    hash = fn n => hashInt64Bits (Word64.fromLargeInt (Int64.toLarge n)),
    show = Int64.toString
  }

  val wordDict : word dict = {
    compare = Word.compare,
    hash = fn w => hashInt64Bits (fromWord w),
    show = fn w => "0wx" ^ Word.toString w
  }

  val word64Dict : Word64.word dict = {
    compare = Word64.compare,
    hash = hashInt64Bits,
    show = fn w => "0wx" ^ Word64.toString w
  }

  val intinfDict : IntInf.int dict = {
    compare = IntInf.compare,
    hash = fn n => toWord (hashString64 (IntInf.toString n)),
    show = IntInf.toString
  }

  val charDict : char dict = {
    compare = Char.compare,
    hash = fn c => hashInt64Bits (Word64.fromInt (Char.ord c)),
    show = fn c => "#\"" ^ Char.toString c ^ "\""
  }

  val stringDict : string dict = {
    compare = String.compare,
    hash = fn s => toWord (hashString64 s),
    show = fn s => "\"" ^ String.toString s ^ "\""
  }

  val orderDict : order dict = {
    compare = fn (LESS, LESS) => EQUAL
                 | (LESS, _) => LESS
                 | (EQUAL, LESS) => GREATER
                 | (EQUAL, EQUAL) => EQUAL
                 | (EQUAL, GREATER) => LESS
                 | (GREATER, GREATER) => EQUAL
                 | (GREATER, _) => GREATER,
    hash = fn LESS => hashTag 0 | EQUAL => hashTag 1 | GREATER => hashTag 2,
    show = fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER"
  }

  fun compareNonZeroNonNan (x : real, y : real) : order =
    let
      val bx = PackRealBig.toBytes x
      val by = PackRealBig.toBytes y
      val negX = Word8.>= (Word8Vector.sub (bx, 0), 0wx80)
      val negY = Word8.>= (Word8Vector.sub (by, 0), 0wx80)
      fun xformByte (b : Word8Vector.vector, neg : bool, i : int) : Word8.word =
        let
          val byte = Word8Vector.sub (b, i)
        in
          if neg then Word8.xorb (byte, 0wxFF)
          else if i = 0 then Word8.xorb (byte, 0wx80)
          else byte
        end
      fun cmpIdx i =
        if i >= 8 then EQUAL
        else
          case Word8.compare (xformByte (bx, negX, i), xformByte (by, negY, i)) of
            EQUAL => cmpIdx (i + 1)
          | ord => ord
    in
      cmpIdx 0
    end

  fun compareRealTotal (x : real, y : real) : order =
    if Real.isNan x then
      if Real.isNan y then EQUAL else GREATER
    else if Real.isNan y then
      LESS
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then
      EQUAL
    else
      compareNonZeroNonNan (x, y)

  val canonicalNanHash : word = toWord (mix64 0wx7ff8000000000001)
  val canonicalZeroHash : word = toWord (mix64 0w0)

  fun hashRealTotal (x : real) : word =
    if Real.isNan x then canonicalNanHash
    else if Real.== (x, 0.0) then canonicalZeroHash
    else hashInt64Bits (bytesToWord64BE (PackRealBig.toBytes x))

  val realDict : real dict = {
    compare = compareRealTotal,
    hash = hashRealTotal,
    show = Real.toString
  }

  val realDictStrict : real dict = {
    compare = fn (x, y) =>
      if Real.isNan x orelse Real.isNan y then raise NaNKey
      else compareRealTotal (x, y),
    hash = fn x =>
      if Real.isNan x then raise NaNKey
      else hashRealTotal x,
    show = fn x =>
      if Real.isNan x then raise NaNKey
      else Real.toString x
  }

  fun listDict (d : 'a dict) : 'a list dict = {
    compare = fn (xs, ys) =>
      let
        fun go ([], []) = EQUAL
          | go ([], _) = LESS
          | go (_, []) = GREATER
          | go (x :: xs', y :: ys') =
              case #compare d (x, y) of
                EQUAL => go (xs', ys')
              | ord => ord
      in
        go (xs, ys)
      end,
    hash = fn xs =>
      let
        fun go ([], acc) = toWord (mix64 acc)
          | go (x :: xs', acc) =
              go (xs', combine64 (acc, fromWord (#hash d x)))
      in
        go (xs, 0wxcbf29ce484222325)
      end,
    show = fn xs => "[" ^ String.concatWith ", " (List.map (#show d) xs) ^ "]"
  }

  fun optionDict (d : 'a dict) : 'a option dict = {
    compare = fn (NONE, NONE) => EQUAL
                 | (NONE, SOME _) => LESS
                 | (SOME _, NONE) => GREATER
                 | (SOME x, SOME y) => #compare d (x, y),
    hash = fn NONE => hashTag 0
              | SOME x => hashCombine (hashTag 1, #hash d x),
    show = fn NONE => "NONE"
              | SOME x => "SOME (" ^ #show d x ^ ")"
  }

  fun vectorDict (d : 'a dict) : 'a vector dict = {
    compare = fn (v1, v2) =>
      let
        val n1 = Vector.length v1
        val n2 = Vector.length v2
        val n = Int.min (n1, n2)
        fun go i =
          if i >= n then Int.compare (n1, n2)
          else
            case #compare d (Vector.sub (v1, i), Vector.sub (v2, i)) of
              EQUAL => go (i + 1)
            | ord => ord
      in
        go 0
      end,
    hash = fn v =>
      let
        val n = Vector.length v
        fun go (i, acc) =
          if i >= n then toWord (mix64 acc)
          else go (i + 1, combine64 (acc, fromWord (#hash d (Vector.sub (v, i)))))
      in
        go (0, 0wx9e3779b97f4a7c15)
      end,
    show = fn v =>
      let
        val items = List.tabulate (Vector.length v, fn i => #show d (Vector.sub (v, i)))
      in
        "#[" ^ String.concatWith ", " items ^ "]"
      end
  }

  fun pairDict (d1 : 'a dict, d2 : 'b dict) : ('a * 'b) dict = {
    compare = fn ((a1, b1), (a2, b2)) =>
      (case #compare d1 (a1, a2) of
         EQUAL => #compare d2 (b1, b2)
       | ord => ord),
    hash = fn (a, b) => hashCombine (#hash d1 a, #hash d2 b),
    show = fn (a, b) => "(" ^ #show d1 a ^ ", " ^ #show d2 b ^ ")"
  }

  (* ---- Internal pure-Basis sorting & open-addressing/bucket hash index ---- *)

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], a, b) = (a, b)
        | split (x :: rest, a, b) = split (rest, b, x :: a)
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (x, y) <> GREATER then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              val (a, b) = split (ys, [], [])
            in
              merge (sort a, sort b)
            end
    in
      sort xs
    end

  fun dedupSorted (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    case xs of
      [] => []
    | x :: rest =>
        let
          fun go (_, [], acc) = List.rev acc
            | go (prev, y :: ys, acc) =
                if cmp (prev, y) = EQUAL then go (prev, ys, acc)
                else go (y, ys, y :: acc)
        in
          go (x, rest, [x])
        end

  fun nextPow2 (n : int) : int =
    let
      fun go cap = if cap >= n then cap else go (cap * 2)
    in
      go 8
    end

  fun bucketIdx (h : word, mask : word) : int =
    Word.toInt (Word.andb (h, mask))

  fun buildHashBuckets (hashFn : 'a -> word) (items : 'a vector)
      : 'a list array * word =
    let
      val n = Vector.length items
      val cap = nextPow2 (Int.max (4, n * 2))
      val mask = Word.fromInt (cap - 1)
      val buckets = Array.array (cap, [] : 'a list)
      fun insert i =
        if i >= n then ()
        else
          let
            val x = Vector.sub (items, i)
            val idx = bucketIdx (hashFn x, mask)
          in
            Array.update (buckets, idx, x :: Array.sub (buckets, idx));
            insert (i + 1)
          end
    in
      insert 0;
      (buckets, mask)
    end

  (* ---- Relation representation & ordered tier ---- *)

  datatype 'r select_hint =
      ConstEq of string * ('r -> word) * word * ('r -> bool)
    | AttrEq of string * string * ('r -> bool)
    | FullScan

  type 'r spec = {
    rowDict : 'r dict,
    keyDict : 'r dict,
    schema : string list,
    keyNames : string list,
    fds : (string list * string list) list
  }

  datatype 'r t = Rel of {
    rows : 'r vector,
    rowDict : 'r dict,
    keyDict : 'r dict,
    schema : string list,
    keyNames : string list,
    fds : (string list * string list) list,
    colIndices : (string * ('r list array * word)) list ref
  }

  datatype 'r ordered = Ord of {
    rows : 'r vector,
    spec : 'r spec
  }

  fun specOf (Rel r) : 'r spec = {
    rowDict = #rowDict r,
    keyDict = #keyDict r,
    schema = #schema r,
    keyNames = #keyNames r,
    fds = #fds r
  }

  fun mkRel (spec : 'r spec) (rows : 'r vector) : 'r t =
    Rel {
      rows = rows,
      rowDict = #rowDict spec,
      keyDict = #keyDict spec,
      schema = #schema spec,
      keyNames = #keyNames spec,
      fds = #fds spec,
      colIndices = ref []
    }

  fun formatRowConflict (d : 'r dict) (keyNames : string list) (r : 'r) : string =
    let
      val cols = if List.null keyNames then "" else " on key (" ^ String.concatWith ", " keyNames ^ ")"
    in
      "duplicate key with conflicting payload" ^ cols ^ ": " ^ #show d r
    end

  (* Build canonical set-normalized vector of rows, checking functional key uniqueness. *)
  fun normalizeRows (spec : 'r spec) (rows : 'r list) : 'r vector =
    let
      val keyCmp = #compare (#keyDict spec)
      val rowCmp = #compare (#rowDict spec)
      fun cmpEntry (r1, r2) =
        case keyCmp (r1, r2) of
          EQUAL => rowCmp (r1, r2)
        | ord => ord
      val sorted = sortBy cmpEntry rows
      fun checkAndDedup ([], acc) = List.rev acc
        | checkAndDedup ([x], acc) = List.rev (x :: acc)
        | checkAndDedup (x :: (ys as y :: rest), acc) =
            if keyCmp (x, y) = EQUAL then
              if rowCmp (x, y) = EQUAL then
                checkAndDedup (x :: rest, acc)
              else
                raise KeyConflict (formatRowConflict (#rowDict spec) (#keyNames spec) y)
            else
              checkAndDedup (ys, x :: acc)
    in
      Vector.fromList (checkAndDedup (sorted, []))
    end

  fun fromRows (spec : 'r spec) (rows : 'r list) : 'r t =
    mkRel spec (normalizeRows spec rows)

  fun empty (spec : 'r spec) : 'r t =
    mkRel spec (Vector.fromList [])

  fun singleton (spec : 'r spec) (r : 'r) : 'r t =
    mkRel spec (Vector.fromList [r])

  fun toRows (Rel r) : 'r list =
    Vector.foldr op :: [] (#rows r)

  fun size (Rel r) : int =
    Vector.length (#rows r)

  fun isEmpty (Rel r) : bool =
    Vector.length (#rows r) = 0

  fun relDict (d : 'r dict) : 'r t dict =
    let
      val cmp = #compare d
      val hfn = #hash d
      fun sortedRows rel = sortBy cmp (toRows rel)
    in
      {
        compare = fn (r1, r2) =>
          let
            fun go ([], []) = EQUAL
              | go ([], _) = LESS
              | go (_, []) = GREATER
              | go (x :: xs, y :: ys) =
                  case cmp (x, y) of
                    EQUAL => go (xs, ys)
                  | ord => ord
          in
            go (sortedRows r1, sortedRows r2)
          end,
        hash = fn rel =>
          let
            val rows = sortedRows rel
            fun go ([], acc) = acc
              | go (x :: xs, acc) = go (xs, hashCombine (acc, hfn x))
          in
            go (rows, toWord (mix64 (Word64.fromInt (List.length rows))))
          end,
        show = fn rel => "<relation(" ^ Int.toString (size rel) ^ ")>"
      }
    end

  fun member (x : 'r) (Rel r) : bool =
    let
      val v = #rows r
      val cmp = #compare (#rowDict r)
      fun bsearch (lo, hi) =
        if lo > hi then false
        else
          let
            val mid = lo + (hi - lo) div 2
            val m = Vector.sub (v, mid)
          in
            case #compare (#keyDict r) (x, m) of
              LESS => bsearch (lo, mid - 1)
            | GREATER => bsearch (mid + 1, hi)
            | EQUAL =>
                if cmp (x, m) = EQUAL then true
                else
                  (* Duplicate keys shouldn't exist, check neighbors just in case. *)
                  false
          end
    in
      bsearch (0, Vector.length v - 1)
    end

  fun lookup (kDict : 'k dict) (proj : 'r -> 'k) (target : 'k) (Rel r) : 'r list =
    let
      val cmp = #compare kDict
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val row = Vector.sub (#rows r, i)
          in
            if cmp (proj row, target) = EQUAL then go (i - 1, row :: acc)
            else go (i - 1, acc)
          end
    in
      go (Vector.length (#rows r) - 1, [])
    end

  fun rangeLookup (kDict : 'k dict) (proj : 'r -> 'k) (loOpt : 'k option) (hiOpt : 'k option) (Rel r) : 'r list =
    let
      val cmp = #compare kDict
      fun inRange k =
        (case loOpt of NONE => true | SOME lo => cmp (k, lo) <> LESS)
        andalso
        (case hiOpt of NONE => true | SOME hi => cmp (k, hi) <> GREATER)
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val row = Vector.sub (#rows r, i)
          in
            if inRange (proj row) then go (i - 1, row :: acc)
            else go (i - 1, acc)
          end
    in
      go (Vector.length (#rows r) - 1, [])
    end

  fun insertWith (combine : 'r * 'r -> 'r) (row : 'r) (Rel r) : 'r t =
    let
      val keyCmp = #compare (#keyDict r)
      val rowCmp = #compare (#rowDict r)
      val xs = Vector.foldr op :: [] (#rows r)
      fun go ([], acc) = List.rev (row :: acc)
        | go (x :: rest, acc) =
            case keyCmp (row, x) of
              LESS => List.revAppend (acc, row :: x :: rest)
            | GREATER => go (rest, x :: acc)
            | EQUAL =>
                let
                  val merged = combine (x, row)
                in
                  if rowCmp (x, merged) = EQUAL andalso keyCmp (x, merged) = EQUAL then
                    List.revAppend (acc, x :: rest)
                  else
                    normalizeList (goClean merged rest acc)
                end
      and goClean merged rest acc = List.revAppend (acc, merged :: rest)
      and normalizeList zs = Vector.foldr op :: [] (normalizeRows (specOf (Rel r)) zs)
    in
      mkRel (specOf (Rel r)) (Vector.fromList (go (xs, [])))
    end

  fun upsert (row : 'r) (rel : 'r t) : 'r t =
    insertWith (fn (_, new) => new) row rel

  fun insert (row : 'r) (rel as Rel r : 'r t) : 'r t =
    insertWith (fn (old, new) =>
      if #compare (#rowDict r) (old, new) = EQUAL then old
      else raise KeyConflict (formatRowConflict (#rowDict r) (#keyNames r) new)) row rel

  fun delete (pred : 'r -> bool) (Rel r) : 'r t =
    let
      val kept = Vector.foldr (fn (x, acc) => if pred x then acc else x :: acc) [] (#rows r)
    in
      mkRel (specOf (Rel r)) (Vector.fromList kept)
    end

  fun selectImpl (pred : 'r -> bool) (Rel r) : 'r t =
    let
      val kept = Vector.foldr (fn (x, acc) => if pred x then x :: acc else acc) [] (#rows r)
    in
      mkRel (specOf (Rel r)) (Vector.fromList kept)
    end
  val select = selectImpl

  fun getOrBuildColIndex (Rel r) (col : string) (colHash : 'r -> word)
      : 'r list array * word =
    let
      fun find [] = NONE
        | find ((c, idx) :: rest) = if c = col then SOME idx else find rest
    in
      case find (!(#colIndices r)) of
        SOME idx => idx
      | NONE =>
          let
            val idx = buildHashBuckets colHash (#rows r)
          in
            #colIndices r := (col, idx) :: !(#colIndices r);
            idx
          end
    end

  fun selectIndexed (hints : 'r select_hint list) (pred : 'r -> bool) (rel as Rel r : 'r t) : 'r t =
    let
      fun findConst [] = NONE
        | findConst (ConstEq x :: _) = SOME x
        | findConst (_ :: rest) = findConst rest
    in
      case findConst hints of
        SOME (col, colHash, targetHash, _) =>
          if Vector.length (#rows r) < 8 then
            selectImpl pred rel
          else
            let
              val (buckets, mask) = getOrBuildColIndex rel col colHash
              val cand = Array.sub (buckets, bucketIdx (targetHash, mask))
              val matching = List.filter pred cand
            in
              (* Maintain canonical sorted order via normalizeRows (safe even when col isn't PK). *)
              fromRows (specOf rel) matching
            end
      | NONE => selectImpl pred rel
    end

  fun projectImpl (spec : 'r2 spec) (f : 'r1 -> 'r2) (Rel r) : 'r2 t =
    fromRows spec (Vector.foldr (fn (x, acc) => f x :: acc) [] (#rows r))
  val project = projectImpl

  fun extendImpl (spec : 'r2 spec) (f : 'r1 -> 'r2) (Rel r) : 'r2 t =
    fromRows spec (Vector.foldr (fn (x, acc) => f x :: acc) [] (#rows r))
  val extend = extendImpl

  fun renameImpl (spec : 'r2 spec) (f : 'r1 -> 'r2) (Rel r) : 'r2 t =
    fromRows spec (Vector.foldr (fn (x, acc) => f x :: acc) [] (#rows r))
  val rename = renameImpl

  fun unionImpl (Rel r1, Rel r2) : 'r t =
    let
      val keyCmp = #compare (#keyDict r1)
      val rowCmp = #compare (#rowDict r1)
      val v1 = #rows r1
      val v2 = #rows r2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun merge (i, j, acc) =
        if i >= n1 then
          if j >= n2 then List.rev acc
          else merge (i, j + 1, Vector.sub (v2, j) :: acc)
        else if j >= n2 then
          merge (i + 1, j, Vector.sub (v1, i) :: acc)
        else
          let
            val a = Vector.sub (v1, i)
            val b = Vector.sub (v2, j)
          in
            case keyCmp (a, b) of
              LESS => merge (i + 1, j, a :: acc)
            | GREATER => merge (i, j + 1, b :: acc)
            | EQUAL =>
                if rowCmp (a, b) = EQUAL then
                  merge (i + 1, j + 1, a :: acc)
                else
                  raise KeyConflict (formatRowConflict (#rowDict r1) (#keyNames r1) b)
          end
    in
      mkRel (specOf (Rel r1)) (Vector.fromList (merge (0, 0, [])))
    end

  val union = unionImpl

  fun differenceImpl (Rel r1, Rel r2) : 'r t =
    let
      val keyCmp = #compare (#keyDict r1)
      val rowCmp = #compare (#rowDict r1)
      val v1 = #rows r1
      val v2 = #rows r2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun diff (i, j, acc) =
        if i >= n1 then List.rev acc
        else if j >= n2 then diff (i + 1, j, Vector.sub (v1, i) :: acc)
        else
          let
            val a = Vector.sub (v1, i)
            val b = Vector.sub (v2, j)
          in
            case keyCmp (a, b) of
              LESS => diff (i + 1, j, a :: acc)
            | GREATER => diff (i, j + 1, acc)
            | EQUAL =>
                if rowCmp (a, b) = EQUAL then diff (i + 1, j + 1, acc)
                else diff (i + 1, j + 1, a :: acc)
          end
    in
      mkRel (specOf (Rel r1)) (Vector.fromList (diff (0, 0, [])))
    end

  val difference = differenceImpl

  fun intersectImpl (Rel r1, Rel r2) : 'r t =
    let
      val keyCmp = #compare (#keyDict r1)
      val rowCmp = #compare (#rowDict r1)
      val v1 = #rows r1
      val v2 = #rows r2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun inter (i, j, acc) =
        if i >= n1 orelse j >= n2 then List.rev acc
        else
          let
            val a = Vector.sub (v1, i)
            val b = Vector.sub (v2, j)
          in
            case keyCmp (a, b) of
              LESS => inter (i + 1, j, acc)
            | GREATER => inter (i, j + 1, acc)
            | EQUAL =>
                if rowCmp (a, b) = EQUAL then inter (i + 1, j + 1, a :: acc)
                else inter (i + 1, j + 1, acc)
          end
    in
      mkRel (specOf (Rel r1)) (Vector.fromList (inter (0, 0, [])))
    end

  val intersect = intersectImpl

  fun productImpl (spec : 'r3 spec) (comb : 'r1 * 'r2 -> 'r3) (Rel r1, Rel r2) : 'r3 t =
    let
      val v1 = #rows r1
      val v2 = #rows r2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun outer (i, acc) =
        if i >= n1 then acc
        else
          let
            val a = Vector.sub (v1, i)
            fun inner (j, acc') =
              if j >= n2 then acc'
              else inner (j + 1, comb (a, Vector.sub (v2, j)) :: acc')
          in
            outer (i + 1, inner (0, acc))
          end
    in
      fromRows spec (outer (0, []))
    end

  val product = productImpl

  fun buildJoinTable (kDict : 'k dict) (proj : 'r -> 'k) (rows : 'r vector)
      : ('k * 'r) list array * word =
    let
      val h = #hash kDict
      val pairs = Vector.map (fn r => (proj r, r)) rows
    in
      buildHashBuckets (fn (k, _) => h k) pairs
    end

  fun probeJoinTable (kDict : 'k dict) (buckets : ('k * 'r) list array) (mask : word) (k : 'k) : 'r list =
    let
      val cmp = #compare kDict
      val h = #hash kDict k
      val cand = Array.sub (buckets, bucketIdx (h, mask))
      fun go ([], acc) = List.rev acc
        | go ((k', r) :: rest, acc) =
            if cmp (k, k') = EQUAL then go (rest, r :: acc)
            else go (rest, acc)
    in
      go (cand, [])
    end

  fun equijoinImpl (kDict : 'k dict) (spec : 'r3 spec)
      (k1 : 'r1 -> 'k) (k2 : 'r2 -> 'k) (comb : 'r1 * 'r2 -> 'r3)
      (Rel r1, Rel r2) : 'r3 t =
    let
      val (buckets, mask) = buildJoinTable kDict k2 (#rows r2)
      val v1 = #rows r1
      val n1 = Vector.length v1
      fun go (i, acc) =
        if i >= n1 then acc
        else
          let
            val a = Vector.sub (v1, i)
            val matches = probeJoinTable kDict buckets mask (k1 a)
            val acc' = List.foldl (fn (b, s) => comb (a, b) :: s) acc matches
          in
            go (i + 1, acc')
          end
    in
      fromRows spec (go (0, []))
    end
  val equijoin = equijoinImpl

  fun naturalJoinImpl kDict spec k1 k2 comb pair =
    equijoinImpl kDict spec k1 k2 comb pair
  val naturalJoin = naturalJoinImpl

  fun thetaJoin (spec : 'r3 spec) (pred : 'r1 * 'r2 -> bool) (comb : 'r1 * 'r2 -> 'r3)
      (Rel r1, Rel r2) : 'r3 t =
    let
      val v1 = #rows r1
      val v2 = #rows r2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun outer (i, acc) =
        if i >= n1 then acc
        else
          let
            val a = Vector.sub (v1, i)
            fun inner (j, acc') =
              if j >= n2 then acc'
              else
                let
                  val b = Vector.sub (v2, j)
                in
                  if pred (a, b) then inner (j + 1, comb (a, b) :: acc')
                  else inner (j + 1, acc')
                end
          in
            outer (i + 1, inner (0, acc))
          end
    in
      fromRows spec (outer (0, []))
    end

  fun semijoin (kDict : 'k dict) (k1 : 'r1 -> 'k) (k2 : 'r2 -> 'k)
      (rel1 as Rel r1 : 'r1 t, Rel r2 : 'r2 t) : 'r1 t =
    let
      val (buckets, mask) = buildJoinTable kDict k2 (#rows r2)
      val v1 = #rows r1
      fun keep row = not (List.null (probeJoinTable kDict buckets mask (k1 row)))
      val kept = Vector.foldr (fn (x, acc) => if keep x then x :: acc else acc) [] v1
    in
      mkRel (specOf rel1) (Vector.fromList kept)
    end

  fun antijoin (kDict : 'k dict) (k1 : 'r1 -> 'k) (k2 : 'r2 -> 'k)
      (rel1 as Rel r1 : 'r1 t, Rel r2 : 'r2 t) : 'r1 t =
    let
      val (buckets, mask) = buildJoinTable kDict k2 (#rows r2)
      val v1 = #rows r1
      fun keep row = List.null (probeJoinTable kDict buckets mask (k1 row))
      val kept = Vector.foldr (fn (x, acc) => if keep x then x :: acc else acc) [] v1
    in
      mkRel (specOf rel1) (Vector.fromList kept)
    end

  fun leftJoin (kDict : 'k dict) (spec : 'r3 spec)
      (k1 : 'r1 -> 'k) (k2 : 'r2 -> 'k)
      (onMatch : 'r1 * 'r2 -> 'r3) (onLeft : 'r1 -> 'r3)
      (Rel r1, Rel r2) : 'r3 t =
    let
      val (buckets, mask) = buildJoinTable kDict k2 (#rows r2)
      val v1 = #rows r1
      val n1 = Vector.length v1
      fun go (i, acc) =
        if i >= n1 then acc
        else
          let
            val a = Vector.sub (v1, i)
            val matches = probeJoinTable kDict buckets mask (k1 a)
          in
            case matches of
              [] => go (i + 1, onLeft a :: acc)
            | _ => go (i + 1, List.foldl (fn (b, s) => onMatch (a, b) :: s) acc matches)
          end
    in
      fromRows spec (go (0, []))
    end

  fun rightJoin (kDict : 'k dict) (spec : 'r3 spec)
      (k1 : 'r1 -> 'k) (k2 : 'r2 -> 'k)
      (onMatch : 'r1 * 'r2 -> 'r3) (onRight : 'r2 -> 'r3)
      (Rel r1, Rel r2) : 'r3 t =
    let
      val (buckets, mask) = buildJoinTable kDict k1 (#rows r1)
      val v2 = #rows r2
      val n2 = Vector.length v2
      fun go (j, acc) =
        if j >= n2 then acc
        else
          let
            val b = Vector.sub (v2, j)
            val matches = probeJoinTable kDict buckets mask (k2 b)
          in
            case matches of
              [] => go (j + 1, onRight b :: acc)
            | _ => go (j + 1, List.foldl (fn (a, s) => onMatch (a, b) :: s) acc matches)
          end
    in
      fromRows spec (go (0, []))
    end

  fun fullJoin (kDict : 'k dict) (spec : 'r3 spec)
      (k1 : 'r1 -> 'k) (k2 : 'r2 -> 'k)
      (onMatch : 'r1 * 'r2 -> 'r3) (onLeft : 'r1 -> 'r3) (onRight : 'r2 -> 'r3)
      (Rel r1, Rel r2) : 'r3 t =
    let
      val (buckets2, mask2) = buildJoinTable kDict k2 (#rows r2)
      val (buckets1, mask1) = buildJoinTable kDict k1 (#rows r1)
      val v1 = #rows r1
      val v2 = #rows r2
      val n1 = Vector.length v1
      val n2 = Vector.length v2
      fun goLeft (i, acc) =
        if i >= n1 then acc
        else
          let
            val a = Vector.sub (v1, i)
            val matches = probeJoinTable kDict buckets2 mask2 (k1 a)
          in
            case matches of
              [] => goLeft (i + 1, onLeft a :: acc)
            | _ => goLeft (i + 1, List.foldl (fn (b, s) => onMatch (a, b) :: s) acc matches)
          end
      fun goRight (j, acc) =
        if j >= n2 then acc
        else
          let
            val b = Vector.sub (v2, j)
            val matches = probeJoinTable kDict buckets1 mask1 (k2 b)
          in
            case matches of
              [] => goRight (j + 1, onRight b :: acc)
            | _ => goRight (j + 1, acc)
          end
    in
      fromRows spec (goRight (0, goLeft (0, [])))
    end

  fun divide (kDict : 'k dict) (bDict : 'b dict) (spec : 'k spec)
      (projK : 'ab -> 'k) (projB1 : 'ab -> 'b) (projB2 : 'bc -> 'b)
      (Rel r1, Rel r2) : 'k t =
    let
      val reqBs = dedupSorted (#compare bDict)
                    (sortBy (#compare bDict)
                       (Vector.foldr (fn (r, acc) => projB2 r :: acc) [] (#rows r2)))
      val reqCount = List.length reqBs
      val (reqBuckets, reqMask) = buildHashBuckets (#hash bDict) (Vector.fromList reqBs)
      fun isRequired b =
        let
          val cand = Array.sub (reqBuckets, bucketIdx (#hash bDict b, reqMask))
        in
          List.exists (fn b' => #compare bDict (b, b') = EQUAL) cand
        end
      val kCmp = #compare kDict
      val sortedPairs = sortBy (fn ((k1, _), (k2, _)) => kCmp (k1, k2))
                          (Vector.foldr (fn (r, acc) => (projK r, projB1 r) :: acc) [] (#rows r1))
      fun checkGroup bs =
        let
          val matching = List.filter isRequired bs
          val distinctMatching = dedupSorted (#compare bDict) (sortBy (#compare bDict) matching)
        in
          List.length distinctMatching = reqCount
        end
      fun groupFold ([], acc) = acc
        | groupFold ((k, b) :: rest, acc) =
            let
              fun collect ([], bs, rem) = (bs, rem)
                | collect ((k', b') :: ys, bs, rem) =
                    if kCmp (k, k') = EQUAL then collect (ys, b' :: bs, rem)
                    else (bs, (k', b') :: ys)
              val (bs, rem) = collect (rest, [b], [])
              val acc' = if reqCount = 0 orelse checkGroup bs then k :: acc else acc
            in
              groupFold (rem, acc')
            end
    in
      fromRows spec (groupFold (sortedPairs, []))
    end

  (* ---- GroupBy and standard aggregates ---- *)

  fun groupBy (kDict : 'k dict) (spec : 'r2 spec)
      (projK : 'r1 -> 'k) (agg : 'k * 'r1 list -> 'r2) (Rel r) : 'r2 t =
    let
      val kCmp = #compare kDict
      val sorted = sortBy (fn (a, b) => kCmp (projK a, projK b))
                     (Vector.foldr op :: [] (#rows r))
      fun collect ([], _, acc) = List.rev acc
        | collect (x :: xs, _, acc) =
            let
              val k = projK x
              fun span ([], grp) = (List.rev grp, [])
                | span (y :: ys, grp) =
                    if kCmp (k, projK y) = EQUAL then span (ys, y :: grp)
                    else (List.rev grp, y :: ys)
              val (grp, rest) = span (xs, [x])
            in
              collect (rest, (), agg (k, grp) :: acc)
            end
    in
      fromRows spec (collect (sorted, (), []))
    end

  fun aggCount (xs : 'a list) : int = List.length xs

  fun aggCountDistinct (d : 'k dict) (f : 'a -> 'k) (xs : 'a list) : int =
    List.length (dedupSorted (#compare d) (sortBy (#compare d) (List.map f xs)))

  fun aggSumInt (f : 'a -> int) (xs : 'a list) : int =
    List.foldl (fn (x, s) => f x + s) 0 xs

  fun aggSumReal (f : 'a -> real) (xs : 'a list) : real =
    List.foldl (fn (x, s) => f x + s) 0.0 xs

  fun aggAvgInt (f : 'a -> int) (xs : 'a list) : real =
    case xs of
      [] => raise EmptyRelation
    | _ => Real.fromInt (aggSumInt f xs) / Real.fromInt (List.length xs)

  fun aggAvgReal (f : 'a -> real) (xs : 'a list) : real =
    case xs of
      [] => raise EmptyRelation
    | _ => aggSumReal f xs / Real.fromInt (List.length xs)

  fun aggMin (d : 'k dict) (f : 'a -> 'k) (xs : 'a list) : 'k =
    case xs of
      [] => raise EmptyRelation
    | x :: rest =>
        List.foldl (fn (y, best) =>
          let val ky = f y in if #compare d (ky, best) = LESS then ky else best end)
          (f x) rest

  fun aggMax (d : 'k dict) (f : 'a -> 'k) (xs : 'a list) : 'k =
    case xs of
      [] => raise EmptyRelation
    | x :: rest =>
        List.foldl (fn (y, best) =>
          let val ky = f y in if #compare d (ky, best) = GREATER then ky else best end)
          (f x) rest

  (* ---- Ordered relation tier (orderBy / head / tail / slice / window / rolling / asofJoin) ---- *)

  fun combineComparators (cmps : ('r * 'r -> order) list) (a : 'r, b : 'r) : order =
    let
      fun go [] = EQUAL
        | go (c :: rest) =
            case c (a, b) of
              EQUAL => go rest
            | ord => ord
    in
      go cmps
    end

  fun orderBy (cmps : ('r * 'r -> order) list) (rel as Rel r : 'r t) : 'r ordered =
    let
      val totalCmp = combineComparators (cmps @ [#compare (#rowDict r)])
      val sorted = sortBy totalCmp (Vector.foldr op :: [] (#rows r))
    in
      Ord {rows = Vector.fromList sorted, spec = specOf rel}
    end

  fun orderedToList (Ord orel) : 'r list =
    Vector.foldr op :: [] (#rows orel)

  fun orderedToRel (Ord orel) : 'r t =
    fromRows (#spec orel) (orderedToList (Ord orel))

  fun orderedSize (Ord orel) : int =
    Vector.length (#rows orel)

  fun head (Ord orel) : 'r option =
    if Vector.length (#rows orel) = 0 then NONE
    else SOME (Vector.sub (#rows orel, 0))

  fun take (n : int) (Ord orel) : 'r ordered =
    let
      val len = Vector.length (#rows orel)
      val k = Int.max (0, Int.min (n, len))
    in
      Ord {rows = Vector.tabulate (k, fn i => Vector.sub (#rows orel, i)), spec = #spec orel}
    end

  fun drop (n : int) (Ord orel) : 'r ordered =
    let
      val len = Vector.length (#rows orel)
      val start = Int.max (0, Int.min (n, len))
      val k = len - start
    in
      Ord {rows = Vector.tabulate (k, fn i => Vector.sub (#rows orel, start + i)), spec = #spec orel}
    end

  fun tail (orel : 'r ordered) : 'r ordered =
    drop 1 orel

  fun slice (start : int, count : int) (orel : 'r ordered) : 'r ordered =
    take count (drop start orel)

  fun window (beforeN : int, afterN : int) (f : 'r list * 'r * 'r list -> 'r2)
      (Ord orel : 'r ordered) : 'r2 list =
    let
      val v = #rows orel
      val n = Vector.length v
      val b = Int.max (0, beforeN)
      val a = Int.max (0, afterN)
      fun collectRange (lo, hi) =
        let
          fun go (i, acc) = if i > hi then List.rev acc else go (i + 1, Vector.sub (v, i) :: acc)
        in
          go (lo, [])
        end
    in
      List.tabulate (n, fn i =>
        let
          val prevs = collectRange (Int.max (0, i - b), i - 1)
          val cur = Vector.sub (v, i)
          val nexts = collectRange (i + 1, Int.min (n - 1, i + a))
        in
          f (prevs, cur, nexts)
        end)
    end

  fun rolling (width : int) (f : 'r list -> 'r2) (Ord orel : 'r ordered) : 'r2 list =
    let
      val v = #rows orel
      val n = Vector.length v
      val w = Int.max (1, width)
      fun collectRange (lo, hi) =
        let
          fun go (i, acc) = if i > hi then List.rev acc else go (i + 1, Vector.sub (v, i) :: acc)
        in
          go (lo, [])
        end
    in
      List.tabulate (n, fn i =>
        f (collectRange (Int.max (0, i - w + 1), i)))
    end

  fun asofJoin (byDict : 'k dict) (tsCmp : 't * 't -> order) (outSpec : 'r3 spec)
      (by1 : 'r1 -> 'k) (ts1 : 'r1 -> 't)
      (by2 : 'r2 -> 'k) (ts2 : 'r2 -> 't)
      (comb : 'r1 * 'r2 option -> 'r3)
      (Ord o1 : 'r1 ordered, Ord o2 : 'r2 ordered) : 'r3 ordered =
    let
      val (buckets, mask) = buildJoinTable byDict by2 (#rows o2)
      val v1 = #rows o1
      val n1 = Vector.length v1
      fun bestMatch (t, cands) =
        let
          fun go ([], best) = best
            | go (r2 :: rest, best) =
                let
                  val t2 = ts2 r2
                in
                  if tsCmp (t2, t) <> GREATER then
                    case best of
                      NONE => go (rest, SOME r2)
                    | SOME b =>
                        if tsCmp (t2, ts2 b) = GREATER then go (rest, SOME r2)
                        else go (rest, best)
                  else
                    go (rest, best)
                end
        in
          go (cands, NONE)
        end
      val res = Vector.tabulate (n1, fn i =>
        let
          val r1 = Vector.sub (v1, i)
          val cands = probeJoinTable byDict buckets mask (by1 r1)
        in
          comb (r1, bestMatch (ts1 r1, cands))
        end)
    in
      Ord {rows = res, spec = outSpec}
    end

  (* ---- ASCII Table Formatting (Basis-only, used by RelRt.formatTable & REPL) ---- *)

  fun stripBraces (s : string) : string =
    let
      val n = String.size s
    in
      if n >= 2 andalso String.sub (s, 0) = #"{" andalso String.sub (s, n - 1) = #"}" then
        String.substring (s, 1, n - 2)
      else s
    end

  fun padRight (w : int) (s : string) : string =
    let
      val d = w - String.size s
    in
      if d <= 0 then s
      else s ^ CharVector.tabulate (d, fn _ => #" ")
    end

  fun dashes (w : int) : string =
    CharVector.tabulate (w, fn _ => #"-")

  fun formatTable (Rel r : 'r t) : string =
    let
      val cols = #schema r
      val showFn = #show (#rowDict r)
      val rows = Vector.foldr op :: [] (#rows r)
    in
      case cols of
        [] =>
          let
            val n = List.length rows
          in
            "()\n(" ^ Int.toString n ^ (if n = 1 then " row)" else " rows)")
          end
      | _ =>
          let
            val rowStrs = List.map showFn rows
          in
            if List.null rowStrs then
              "| " ^ String.concatWith " | " cols ^ " |\n" ^
              "|-" ^ String.concatWith "-|-" (List.map (fn c => dashes (String.size c)) cols) ^ "-|\n" ^
              "(0 rows)"
            else
              let
                val header = "| " ^ String.concatWith " | " cols ^ " |"
                val body = String.concatWith "\n" (List.map (fn s => "  " ^ s) rowStrs)
                val n = List.length rowStrs
              in
                header ^ "\n" ^ body ^ "\n(" ^ Int.toString n ^ (if n = 1 then " row)" else " rows)")
              end
          end
    end

  fun formatOrdered (orel : 'r ordered) : string =
    formatTable (orderedToRel orel)
end
