(* V8Oltp: Persistent O(log N) structural-sharing OLTP engine for V8.
   Combines a 16-way persistent HAMT (primary point-lookup/insert/upsert/delete)
   with a lazy-synced persistent AVL map (ordered rangeLookup) and both
   column-witnessed relational rows and typed ('k, 'r) maps (Pure SML '97). *)
structure V8Oltp =
struct
  exception KeyConflict of string
  exception SchemaError of string
  exception TypeMismatch of string
  exception NaNKey = OrdHash.NaNKey

  (* ---- 16-way Persistent HAMT ---- *)

  datatype ('k, 'v) hamt =
      HEmpty
    | HLeaf of word * ('k * 'v) list
    | HColl of ('k * 'v) list
    | HNode of word * ('k, 'v) hamt vector

  type ('k, 'v) hash_map = {
    size : int,
    root : ('k, 'v) hamt
  }

  val hamtMaxDepth = 7

  fun popcount (w : word) : int =
    let
      fun go (0w0, acc) = acc
        | go (x, acc) = go (Word.andb (x, x - 0w1), acc + 1)
    in
      go (w, 0)
    end

  fun hamtChunk (h : word, depth : int) : int =
    Word.toInt (Word.andb (Word.>> (h, Word.fromInt (depth * 4)), 0wxF))

  fun hamtBit (idx : int) : word =
    Word.<< (0w1, Word.fromInt idx)

  fun hamtSlot (bmp : word, bit : word) : int =
    popcount (Word.andb (bmp, bit - 0w1))

  fun vecReplace (v : 'a vector, idx : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn i => if i = idx then x else Vector.sub (v, i))

  fun vecInsert (v : 'a vector, idx : int, x : 'a) : 'a vector =
    let val n = Vector.length v
    in
      Vector.tabulate (n + 1, fn i =>
        if i < idx then Vector.sub (v, i)
        else if i = idx then x
        else Vector.sub (v, i - 1))
    end

  fun vecRemove (v : 'a vector, idx : int) : 'a vector =
    let val n = Vector.length v
    in
      Vector.tabulate (n - 1, fn i =>
        if i < idx then Vector.sub (v, i) else Vector.sub (v, i + 1))
    end

  val emptyHash : ('k, 'v) hash_map = {size = 0, root = HEmpty}

  fun hashFind (eq : 'k * 'k -> bool, hash : 'k -> word)
               (m : ('k, 'v) hash_map, k : 'k) : 'v option =
    let
      val h = hash k
      fun findBucket [] = NONE
        | findBucket ((k', v) :: rest) = if eq (k, k') then SOME v else findBucket rest
      fun go (depth, node) =
        case node of
          HEmpty => NONE
        | HLeaf (lh, bucket) => if lh = h then findBucket bucket else NONE
        | HColl bucket => findBucket bucket
        | HNode (bmp, children) =>
            let val bit = hamtBit (hamtChunk (h, depth))
            in
              if Word.andb (bmp, bit) = 0w0 then NONE
              else go (depth + 1, Vector.sub (children, hamtSlot (bmp, bit)))
            end
    in
      go (0, #root m)
    end

  fun hashInsertWith (eq : 'k * 'k -> bool, hash : 'k -> word)
                     (combine : 'v option * 'v -> 'v)
                     (m : ('k, 'v) hash_map, k : 'k, v : 'v) : ('k, 'v) hash_map =
    let
      val h = hash k
      fun insBucket [] = ([(k, combine (NONE, v))], true)
        | insBucket ((k', v') :: rest) =
            if eq (k, k') then ((k', combine (SOME v', v)) :: rest, false)
            else
              let val (rest', added) = insBucket rest
              in ((k', v') :: rest', added) end
      fun mergeTwo (depth, h1, b1, h2, k2, v2) =
        if depth >= hamtMaxDepth then HColl ((k2, combine (NONE, v2)) :: b1)
        else
          let
            val idx1 = hamtChunk (h1, depth)
            val idx2 = hamtChunk (h2, depth)
            val bit1 = hamtBit idx1
            val bit2 = hamtBit idx2
          in
            if idx1 = idx2 then
              HNode (bit1, Vector.fromList [mergeTwo (depth + 1, h1, b1, h2, k2, v2)])
            else
              let
                val leaf1 = HLeaf (h1, b1)
                val leaf2 = HLeaf (h2, [(k2, combine (NONE, v2))])
                val children =
                  if idx1 < idx2 then Vector.fromList [leaf1, leaf2]
                  else Vector.fromList [leaf2, leaf1]
              in
                HNode (Word.orb (bit1, bit2), children)
              end
          end
      fun go (depth, node) =
        case node of
          HEmpty => (HLeaf (h, [(k, combine (NONE, v))]), true)
        | HLeaf (lh, bucket) =>
            if lh = h then
              let val (b', added) = insBucket bucket
              in (HLeaf (lh, b'), added) end
            else (mergeTwo (depth, lh, bucket, h, k, v), true)
        | HColl bucket =>
            let val (b', added) = insBucket bucket
            in (HColl b', added) end
        | HNode (bmp, children) =>
            let
              val idx = hamtChunk (h, depth)
              val bit = hamtBit idx
              val slot = hamtSlot (bmp, bit)
            in
              if Word.andb (bmp, bit) = 0w0 then
                (HNode (Word.orb (bmp, bit), vecInsert (children, slot, HLeaf (h, [(k, combine (NONE, v))]))), true)
              else
                let val (child', added) = go (depth + 1, Vector.sub (children, slot))
                in (HNode (bmp, vecReplace (children, slot, child')), added) end
            end
      val (root', added) = go (0, #root m)
    in
      {size = if added then #size m + 1 else #size m, root = root'}
    end

  fun hashRemove (eq : 'k * 'k -> bool, hash : 'k -> word)
                 (m : ('k, 'v) hash_map, k : 'k) : ('k, 'v) hash_map =
    let
      val h = hash k
      fun remBucket [] = ([], false)
        | remBucket ((k', v') :: rest) =
            if eq (k, k') then (rest, true)
            else
              let val (rest', removed) = remBucket rest
              in ((k', v') :: rest', removed) end
      fun go (depth, node) =
        case node of
          HEmpty => (HEmpty, false)
        | HLeaf (lh, bucket) =>
            if lh <> h then (node, false)
            else
              let val (b', removed) = remBucket bucket
              in
                if not removed then (node, false)
                else if List.null b' then (HEmpty, true)
                else (HLeaf (lh, b'), true)
              end
        | HColl bucket =>
            let val (b', removed) = remBucket bucket
            in
              if not removed then (node, false)
              else if List.null b' then (HEmpty, true)
              else (HColl b', true)
            end
        | HNode (bmp, children) =>
            let
              val idx = hamtChunk (h, depth)
              val bit = hamtBit idx
            in
              if Word.andb (bmp, bit) = 0w0 then (node, false)
              else
                let
                  val slot = hamtSlot (bmp, bit)
                  val (child', removed) = go (depth + 1, Vector.sub (children, slot))
                in
                  if not removed then (node, false)
                  else
                    case child' of
                      HEmpty =>
                        let
                          val bmp' = Word.andb (bmp, Word.notb bit)
                          val children' = vecRemove (children, slot)
                        in
                          if Vector.length children' = 0 then (HEmpty, true)
                          else if Vector.length children' = 1 then
                            (case Vector.sub (children', 0) of
                               (single as HLeaf _) => (single, true)
                             | (single as HColl _) => (single, true)
                             | _ => (HNode (bmp', children'), true))
                          else (HNode (bmp', children'), true)
                        end
                    | _ => (HNode (bmp, vecReplace (children, slot, child')), true)
                end
            end
      val (root', removed) = go (0, #root m)
    in
      if not removed then m
      else {size = #size m - 1, root = root'}
    end

  fun hashFold (f : 'k * 'v * 'a -> 'a) (init : 'a) (m : ('k, 'v) hash_map) : 'a =
    let
      fun foldB ([], acc) = acc
        | foldB ((k, v) :: rest, acc) = foldB (rest, f (k, v, acc))
      fun go (node, acc) =
        case node of
          HEmpty => acc
        | HLeaf (_, b) => foldB (b, acc)
        | HColl b => foldB (b, acc)
        | HNode (_, ch) => Vector.foldl (fn (c, a) => go (c, a)) acc ch
    in
      go (#root m, init)
    end

  (* ---- Persistent AVL Map (for ordered rangeLookup) ---- *)

  datatype ('k, 'v) avl =
      AE
    | AN of int * int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight AE = 0
    | avlHeight (AN (h, _, _, _, _, _)) = h

  fun avlSize AE = 0
    | avlSize (AN (_, sz, _, _, _, _)) = sz

  fun avlMk (l, k, v, r) =
    AN (1 + Int.max (avlHeight l, avlHeight r), 1 + avlSize l + avlSize r, l, k, v, r)

  fun avlRotLeft (l, k, v, AN (_, _, rl, rk, rv, rr)) =
        avlMk (avlMk (l, k, v, rl), rk, rv, rr)
    | avlRotLeft (l, k, v, AE) = avlMk (l, k, v, AE)

  fun avlRotRight (AN (_, _, ll, lk, lv, lr), k, v, r) =
        avlMk (ll, lk, lv, avlMk (lr, k, v, r))
    | avlRotRight (AE, k, v, r) = avlMk (AE, k, v, r)

  fun avlBalance (l, k, v, r) =
    let val hl = avlHeight l val hr = avlHeight r
    in
      if hl > hr + 1 then
        case l of
          AN (_, _, ll, lk, lv, lr) =>
            if avlHeight ll >= avlHeight lr then avlRotRight (l, k, v, r)
            else avlRotRight (avlRotLeft (ll, lk, lv, lr), k, v, r)
        | AE => avlMk (l, k, v, r)
      else if hr > hl + 1 then
        case r of
          AN (_, _, rl, rk, rv, rr) =>
            if avlHeight rr >= avlHeight rl then avlRotLeft (l, k, v, r)
            else avlRotLeft (l, k, v, avlRotRight (rl, rk, rv, rr))
        | AE => avlMk (l, k, v, r)
      else avlMk (l, k, v, r)
    end

  fun avlInsert (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, k : 'k, v : 'v) : ('k, 'v) avl =
    case t of
      AE => avlMk (AE, k, v, AE)
    | AN (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => avlBalance (avlInsert cmp (l, k, v), tk, tv, r)
        | EQUAL => avlMk (l, k, v, r)
        | GREATER => avlBalance (l, tk, tv, avlInsert cmp (r, k, v))

  fun avlMinView AE = NONE
    | avlMinView (AN (_, _, AE, k, v, r)) = SOME ((k, v), r)
    | avlMinView (AN (_, _, l, k, v, r)) =
        case avlMinView l of
          NONE => SOME ((k, v), r)
        | SOME (kv, l') => SOME (kv, avlBalance (l', k, v, r))

  fun avlRemove (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, k : 'k) : ('k, 'v) avl =
    case t of
      AE => AE
    | AN (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => avlBalance (avlRemove cmp (l, k), tk, tv, r)
        | GREATER => avlBalance (l, tk, tv, avlRemove cmp (r, k))
        | EQUAL =>
            case avlMinView r of
              NONE => l
            | SOME ((rk, rv), r') => avlBalance (l, rk, rv, r')

  fun avlFind (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, k : 'k) : 'v option =
    case t of
      AE => NONE
    | AN (_, _, l, tk, tv, r) =>
        case cmp (k, tk) of
          LESS => avlFind cmp (l, k)
        | EQUAL => SOME tv
        | GREATER => avlFind cmp (r, k)

  fun avlFoldRange (loCmp : 'k -> order, hiCmp : 'k -> order)
                   (f : 'k * 'v * 'a -> 'a) (acc : 'a) (t : ('k, 'v) avl) : 'a =
    (* loCmp k = LESS iff k < lo; hiCmp k = GREATER iff k > hi *)
    case t of
      AE => acc
    | AN (_, _, l, k, v, r) =>
        case loCmp k of
          LESS => avlFoldRange (loCmp, hiCmp) f acc r
        | _ =>
            let val acc1 = avlFoldRange (loCmp, hiCmp) f acc l
            in
              case hiCmp k of
                GREATER => acc1
              | _ => avlFoldRange (loCmp, hiCmp) f (f (k, v, acc1)) r
            end

  (* ---- Typed Persistent KV Table (for high-speed B11 & typed OLTP) ---- *)

  structure Typed =
  struct
    type ('k, 'r) t = {
      ord : 'k OrdHash.t,
      eq : 'k * 'k -> bool,
      hash : 'k -> word,
      keyOf : 'r -> 'k,
      hamt : ('k, 'r) hash_map,
      avl : ('k, 'r) avl option ref
    }

    fun empty {keyOf : 'r -> 'k, ordHash : 'k OrdHash.t} : ('k, 'r) t =
      {ord = ordHash,
       eq = OrdHash.equal ordHash,
       hash = #hash ordHash,
       keyOf = keyOf,
       hamt = emptyHash,
       avl = ref NONE}

    fun size (tbl : ('k, 'r) t) : int = #size (#hamt tbl)
    fun isEmpty (tbl : ('k, 'r) t) : bool = #size (#hamt tbl) = 0

    fun lookup (k : 'k) (tbl : ('k, 'r) t) : 'r option =
      hashFind (#eq tbl, #hash tbl) (#hamt tbl, k)

    fun upsert (row : 'r) (tbl : ('k, 'r) t) : ('k, 'r) t =
      let
        val k = (#keyOf tbl) row
        val hamt' = hashInsertWith (#eq tbl, #hash tbl) (fn (_, nv) => nv) (#hamt tbl, k, row)
        val avl' =
          case !(#avl tbl) of
            NONE => NONE
          | SOME tr => SOME (avlInsert (#compare (#ord tbl)) (tr, k, row))
      in
        {ord = #ord tbl, eq = #eq tbl, hash = #hash tbl,
         keyOf = #keyOf tbl, hamt = hamt', avl = ref avl'}
      end

    fun insert (row : 'r) (tbl : ('k, 'r) t) : ('k, 'r) t =
      let
        val k = (#keyOf tbl) row
        val conflict = ref false
        val hamt' = hashInsertWith (#eq tbl, #hash tbl)
          (fn (NONE, nv) => nv
            | (SOME old, nv) => (conflict := true; old))
          (#hamt tbl, k, row)
      in
        if !conflict then
          raise KeyConflict ("V8Oltp.Typed.insert: duplicate key " ^ #show (#ord tbl) k)
        else
          let
            val avl' =
              case !(#avl tbl) of
                NONE => NONE
              | SOME tr => SOME (avlInsert (#compare (#ord tbl)) (tr, k, row))
          in
            {ord = #ord tbl, eq = #eq tbl, hash = #hash tbl,
             keyOf = #keyOf tbl, hamt = hamt', avl = ref avl'}
          end
      end

    fun delete (k : 'k) (tbl : ('k, 'r) t) : ('k, 'r) t =
      let
        val hamt' = hashRemove (#eq tbl, #hash tbl) (#hamt tbl, k)
      in
        if #size hamt' = #size (#hamt tbl) then tbl
        else
          let
            val avl' =
              case !(#avl tbl) of
                NONE => NONE
              | SOME tr => SOME (avlRemove (#compare (#ord tbl)) (tr, k))
          in
            {ord = #ord tbl, eq = #eq tbl, hash = #hash tbl,
             keyOf = #keyOf tbl, hamt = hamt', avl = ref avl'}
          end
      end

    fun fromList {keyOf : 'r -> 'k, ordHash : 'k OrdHash.t} (rows : 'r list) : ('k, 'r) t =
      List.foldl (fn (r, acc) => upsert r acc) (empty {keyOf = keyOf, ordHash = ordHash}) rows

    fun getAvl (tbl : ('k, 'r) t) : ('k, 'r) avl =
      case !(#avl tbl) of
        SOME tr => tr
      | NONE =>
          let
            val cmp = #compare (#ord tbl)
            val tr = hashFold (fn (k, r, acc) => avlInsert cmp (acc, k, r)) AE (#hamt tbl)
          in
            #avl tbl := SOME tr;
            tr
          end

    fun rangeLookup {lo : 'k option, hi : 'k option, inclusiveLo : bool, inclusiveHi : bool}
                    (tbl : ('k, 'r) t) : 'r list =
      let
        val cmp = #compare (#ord tbl)
        val tr = getAvl tbl
        fun loCmp k =
          case lo of
            NONE => GREATER
          | SOME l =>
              case cmp (k, l) of
                LESS => LESS
              | EQUAL => if inclusiveLo then EQUAL else LESS
              | GREATER => GREATER
        fun hiCmp k =
          case hi of
            NONE => LESS
          | SOME h =>
              case cmp (k, h) of
                GREATER => GREATER
              | EQUAL => if inclusiveHi then EQUAL else GREATER
              | LESS => LESS
      in
        List.rev (avlFoldRange (loCmp, hiCmp) (fn (_, r, acc) => r :: acc) [] tr)
      end

    fun toList (tbl : ('k, 'r) t) : 'r list =
      hashFold (fn (_, r, acc) => r :: acc) [] (#hamt tbl)
  end

  (* ---- Relational Column-Witnessed Persistent OLTP Table ---- *)

  type row = exn option vector

  type col_meta = {
    name : string,
    kind : V8Col.col_kind,
    prismId : int,
    ordHash : exn OrdHash.t,
    packOptExn : (string -> int -> (int -> exn option) -> V8Col.col_data) option
  }

  datatype key_store =
      IntKeyStore of (int, row) hash_map
    | GenKeyStore of (exn option vector, row) hash_map

  type t = {
    metas : col_meta vector,
    colIndex : int StringMap.map,
    keyNames : string list,
    keyIdxs : int vector,
    keyIsInt : bool,
    fds : FdSet.t,
    rejectNaN : bool,
    store : key_store,
    avl : (exn option vector, row) avl option ref
  }

  fun exnOrdForKind (kd : V8Col.col_kind, sampleCd : V8Col.col_data option) : exn OrdHash.t =
    case kd of
      V8Col.KInt =>
        {compare = fn (V8Col.BoxInt a, V8Col.BoxInt b) => Int.compare (a, b) | _ => EQUAL,
         hash = fn V8Col.BoxInt a => V8Col.hashIntRaw a | _ => 0w0,
         show = fn V8Col.BoxInt a => Int.toString a | _ => "?"}
    | V8Col.KInt64 =>
        {compare = fn (V8Col.BoxInt64 a, V8Col.BoxInt64 b) => Int64.compare (a, b) | _ => EQUAL,
         hash = fn V8Col.BoxInt64 a => #hash OrdHash.int64 a | _ => 0w0,
         show = fn V8Col.BoxInt64 a => Int64.toString a | _ => "?"}
    | V8Col.KReal =>
        {compare = fn (V8Col.BoxReal a, V8Col.BoxReal b) => #compare OrdHash.realTotal (a, b) | _ => EQUAL,
         hash = fn V8Col.BoxReal a => #hash OrdHash.realTotal a | _ => 0w0,
         show = fn V8Col.BoxReal a => #show OrdHash.realTotal a | _ => "?"}
    | V8Col.KBool =>
        {compare = fn (V8Col.BoxBool a, V8Col.BoxBool b) => #compare OrdHash.bool (a, b) | _ => EQUAL,
         hash = fn V8Col.BoxBool a => #hash OrdHash.bool a | _ => 0w0,
         show = fn V8Col.BoxBool a => Bool.toString a | _ => "?"}
    | V8Col.KString =>
        {compare = fn (V8Col.BoxStr a, V8Col.BoxStr b) => String.compare (a, b) | _ => EQUAL,
         hash = fn V8Col.BoxStr a => #hash OrdHash.string a | _ => 0w0,
         show = fn V8Col.BoxStr a => a | _ => "?"}
    | V8Col.KDate =>
        {compare = fn (V8Col.BoxDate a, V8Col.BoxDate b) => CivilDate.compare (a, b) | _ => EQUAL,
         hash = fn V8Col.BoxDate a => #hash OrdHash.civilDate a | _ => 0w0,
         show = fn V8Col.BoxDate a => CalendarFormat.toIsoDate a | _ => "?"}
    | V8Col.KCustom _ =>
        (case sampleCd of
           SOME cd =>
             (case V8Col.dataStore cd of
                V8Col.SCustom r =>
                  {compare = #cmpExn r,
                   hash = #hashExn r,
                   show = #showExn r}
              | _ => {compare = fn _ => EQUAL, hash = fn _ => 0w0, show = fn _ => "<custom>"})
         | NONE => {compare = fn _ => EQUAL, hash = fn _ => 0w0, show = fn _ => "<custom>"})

  fun cmpKeyVec (metas : col_meta vector, keyIdxs : int vector)
                (k1 : exn option vector, k2 : exn option vector) : order =
    let
      val m = Vector.length keyIdxs
      fun go i =
        if i >= m then EQUAL
        else
          let
            val oh = #ordHash (Vector.sub (metas, Vector.sub (keyIdxs, i)))
          in
            case (Vector.sub (k1, i), Vector.sub (k2, i)) of
              (NONE, NONE) => go (i + 1)
            | (NONE, SOME _) => LESS
            | (SOME _, NONE) => GREATER
            | (SOME a, SOME b) =>
                case #compare oh (a, b) of
                  EQUAL => go (i + 1)
                | ord => ord
          end
    in
      go 0
    end

  fun eqKeyVec (metas : col_meta vector, keyIdxs : int vector)
               (k1 : exn option vector, k2 : exn option vector) : bool =
    cmpKeyVec (metas, keyIdxs) (k1, k2) = EQUAL

  fun hashKeyVec (metas : col_meta vector, keyIdxs : int vector) (k : exn option vector) : word =
    let
      val m = Vector.length keyIdxs
      fun go (i, acc) =
        if i >= m then acc
        else
          let
            val oh = #ordHash (Vector.sub (metas, Vector.sub (keyIdxs, i)))
            val hw = case Vector.sub (k, i) of NONE => V8Col.nullHash | SOME v => #hash oh v
          in
            go (i + 1, V8Col.mixHash (acc, hw))
          end
    in
      go (0, 0wx517cc1b7)
    end

  fun rowsEqual (metas : col_meta vector) (r1 : row, r2 : row) : bool =
    let
      val m = Vector.length metas
      fun go i =
        if i >= m then true
        else
          let val oh = #ordHash (Vector.sub (metas, i))
          in
            case (Vector.sub (r1, i), Vector.sub (r2, i)) of
              (NONE, NONE) => go (i + 1)
            | (SOME a, SOME b) => if #compare oh (a, b) = EQUAL then go (i + 1) else false
            | _ => false
          end
    in
      go 0
    end

  fun size (tbl : t) : int =
    case #store tbl of
      IntKeyStore m => #size m
    | GenKeyStore m => #size m

  fun isEmpty (tbl : t) : bool = size tbl = 0

  fun schema (tbl : t) : (string * string) list =
    List.tabulate (Vector.length (#metas tbl), fn i =>
      let val m = Vector.sub (#metas tbl, i)
      in (#name m, V8Col.kindToString (#kind m)) end)

  fun emptyFromSpec {cols : V8Col.any_col list, keyCols : V8Col.any_col list, fds : FdSet.t, rejectNaN : bool} : t =
    let
      val metas = Vector.fromList (List.map (fn c =>
        {name = V8Col.anyName c,
         kind = V8Col.anyKind c,
         prismId = V8Col.anyPrismId c,
         ordHash = V8Col.anyOrdHashExn c,
         packOptExn = SOME (V8Col.anyPackOptExn c)}) cols)
      val colIndex =
        let
          fun go (_, [], m) = m
            | go (i, c :: rest, m) =
                let val nm = V8Col.anyName c
                in if StringMap.member (m, nm) then raise SchemaError ("duplicate col: " ^ nm)
                   else go (i + 1, rest, StringMap.insert (m, nm, i))
                end
        in
          go (0, cols, StringMap.empty)
        end
      val keyNames = List.map V8Col.anyName keyCols
      val keyIdxs = Vector.fromList (List.map (fn nm =>
        case StringMap.find (colIndex, nm) of
          SOME idx => idx
        | NONE => raise SchemaError ("key col not found: " ^ nm)) keyNames)
      val keyIsInt =
        Vector.length keyIdxs = 1 andalso
        #kind (Vector.sub (metas, Vector.sub (keyIdxs, 0))) = V8Col.KInt
      val store = if keyIsInt then IntKeyStore emptyHash else GenKeyStore emptyHash
    in
      {metas = metas, colIndex = colIndex, keyNames = keyNames,
       keyIdxs = keyIdxs, keyIsInt = keyIsInt, fds = fds,
       rejectNaN = rejectNaN, store = store, avl = ref NONE}
    end

  fun alignRowCells (tbl : t, cells : V8Col.col_data list) : row =
    let
      val m = Vector.length (#metas tbl)
      val cellMap = List.foldl (fn (cd, mp) => StringMap.insert (mp, V8Col.dataName cd, cd)) StringMap.empty cells
      val () =
        if StringMap.numItems cellMap <> m orelse List.length cells <> m then
          raise SchemaError "V8Oltp row arity mismatch"
        else ()
    in
      Vector.tabulate (m, fn i =>
        let
          val meta = Vector.sub (#metas tbl, i)
          val nm = #name meta
        in
          case StringMap.find (cellMap, nm) of
            NONE => raise SchemaError ("missing cell: " ^ nm)
          | SOME cd =>
              if V8Col.dataLen cd <> 1 then raise V8Col.LengthMismatch ("cell len <> 1: " ^ nm)
              else if V8Col.dataPrismId cd <> #prismId meta then raise TypeMismatch ("cell type mismatch: " ^ nm)
              else V8Col.getBoxAt (cd, 0)
        end)
    end

  fun extractKeyVec (keyIdxs : int vector, rw : row) : exn option vector =
    Vector.tabulate (Vector.length keyIdxs, fn i => Vector.sub (rw, Vector.sub (keyIdxs, i)))

  fun extractIntKey (keyIdxs : int vector, rw : row) : int =
    case Vector.sub (rw, Vector.sub (keyIdxs, 0)) of
      SOME (V8Col.BoxInt n) => n
    | _ => raise KeyConflict "V8Oltp: NULL or non-int primary key"

  fun lookupInt (k : int) (tbl : t) : row option =
    case #store tbl of
      IntKeyStore m => hashFind (op =, V8Col.hashIntRaw) (m, k)
    | GenKeyStore m =>
        let
          val kv = Vector.fromList [SOME (V8Col.BoxInt k)]
        in
          hashFind (eqKeyVec (#metas tbl, #keyIdxs tbl), hashKeyVec (#metas tbl, #keyIdxs tbl)) (m, kv)
        end

  fun checkRowNaN (rejectNaN : bool, rw : exn option vector) : unit =
    if not rejectNaN then ()
    else
      Vector.app (fn SOME (V8Col.BoxReal r) => if Real.isNan r then raise NaNKey else () | _ => ()) rw

  fun lookup (keyCells : V8Col.col_data list) (tbl : t) : row option =
    let
      val kNames = List.map V8Col.dataName keyCells
    in
      if kNames <> #keyNames tbl then
        raise SchemaError "V8Oltp.lookup requires exact primary key columns"
      else if #keyIsInt tbl then
        let val cd = List.hd keyCells
        in if V8Col.isNullAt (cd, 0) then NONE else lookupInt (V8Col.getIntAt (cd, 0)) tbl end
      else
        let
          val kv = Vector.fromList (List.map (fn cd => V8Col.getBoxAt (cd, 0)) keyCells)
          val () = checkRowNaN (#rejectNaN tbl, kv)
        in
          case #store tbl of
            GenKeyStore m =>
              hashFind (eqKeyVec (#metas tbl, #keyIdxs tbl), hashKeyVec (#metas tbl, #keyIdxs tbl)) (m, kv)
          | IntKeyStore _ => NONE
        end
    end

  fun upsertRowVec (rw : row) (tbl : t) : t =
    let
      val () = checkRowNaN (#rejectNaN tbl, rw)
      val kv = extractKeyVec (#keyIdxs tbl, rw)
      val store' =
        case #store tbl of
          IntKeyStore m =>
            let val ik = extractIntKey (#keyIdxs tbl, rw)
            in IntKeyStore (hashInsertWith (op =, V8Col.hashIntRaw) (fn (_, nv) => nv) (m, ik, rw)) end
        | GenKeyStore m =>
            GenKeyStore (hashInsertWith
              (eqKeyVec (#metas tbl, #keyIdxs tbl), hashKeyVec (#metas tbl, #keyIdxs tbl))
              (fn (_, nv) => nv) (m, kv, rw))
      val avl' =
        case !(#avl tbl) of
          NONE => NONE
        | SOME tr => SOME (avlInsert (cmpKeyVec (#metas tbl, #keyIdxs tbl)) (tr, kv, rw))
    in
      {metas = #metas tbl, colIndex = #colIndex tbl, keyNames = #keyNames tbl,
       keyIdxs = #keyIdxs tbl, keyIsInt = #keyIsInt tbl, fds = #fds tbl,
       rejectNaN = #rejectNaN tbl, store = store', avl = ref avl'}
    end

  fun upsert (cells : V8Col.col_data list) (tbl : t) : t =
    upsertRowVec (alignRowCells (tbl, cells)) tbl

  fun insertRowVec (rw : row) (tbl : t) : t =
    let
      val () = checkRowNaN (#rejectNaN tbl, rw)
      val kv = extractKeyVec (#keyIdxs tbl, rw)
      val conflict = ref false
      val same = ref false
      val store' =
        case #store tbl of
          IntKeyStore m =>
            let val ik = extractIntKey (#keyIdxs tbl, rw)
            in
              IntKeyStore (hashInsertWith (op =, V8Col.hashIntRaw)
                (fn (NONE, nv) => nv
                  | (SOME old, nv) =>
                      if rowsEqual (#metas tbl) (old, nv) then (same := true; old)
                      else (conflict := true; old))
                (m, ik, rw))
            end
        | GenKeyStore m =>
            GenKeyStore (hashInsertWith
              (eqKeyVec (#metas tbl, #keyIdxs tbl), hashKeyVec (#metas tbl, #keyIdxs tbl))
              (fn (NONE, nv) => nv
                | (SOME old, nv) =>
                    if rowsEqual (#metas tbl) (old, nv) then (same := true; old)
                    else (conflict := true; old))
              (m, kv, rw))
    in
      if !conflict then
        raise KeyConflict ("V8Oltp.insert conflict on key (" ^ String.concatWith ", " (#keyNames tbl) ^ ")")
      else if !same then tbl
      else
        let
          val avl' =
            case !(#avl tbl) of
              NONE => NONE
            | SOME tr => SOME (avlInsert (cmpKeyVec (#metas tbl, #keyIdxs tbl)) (tr, kv, rw))
        in
          {metas = #metas tbl, colIndex = #colIndex tbl, keyNames = #keyNames tbl,
           keyIdxs = #keyIdxs tbl, keyIsInt = #keyIsInt tbl, fds = #fds tbl,
           rejectNaN = #rejectNaN tbl, store = store', avl = ref avl'}
        end
    end

  fun insert (cells : V8Col.col_data list) (tbl : t) : t =
    insertRowVec (alignRowCells (tbl, cells)) tbl

  fun deleteInt (k : int) (tbl : t) : t =
    case #store tbl of
      IntKeyStore m =>
        let val m' = hashRemove (op =, V8Col.hashIntRaw) (m, k)
        in
          if #size m' = #size m then tbl
          else
            let
              val avl' =
                case !(#avl tbl) of
                  NONE => NONE
                | SOME tr =>
                    SOME (avlRemove (cmpKeyVec (#metas tbl, #keyIdxs tbl)) (tr, Vector.fromList [SOME (V8Col.BoxInt k)]))
            in
              {metas = #metas tbl, colIndex = #colIndex tbl, keyNames = #keyNames tbl,
               keyIdxs = #keyIdxs tbl, keyIsInt = #keyIsInt tbl, fds = #fds tbl,
               rejectNaN = #rejectNaN tbl, store = IntKeyStore m', avl = ref avl'}
            end
        end
    | GenKeyStore m =>
        let
          val kv = Vector.fromList [SOME (V8Col.BoxInt k)]
          val m' = hashRemove (eqKeyVec (#metas tbl, #keyIdxs tbl), hashKeyVec (#metas tbl, #keyIdxs tbl)) (m, kv)
        in
          if #size m' = #size m then tbl
          else
            let
              val avl' =
                case !(#avl tbl) of
                  NONE => NONE
                | SOME tr => SOME (avlRemove (cmpKeyVec (#metas tbl, #keyIdxs tbl)) (tr, kv))
            in
              {metas = #metas tbl, colIndex = #colIndex tbl, keyNames = #keyNames tbl,
               keyIdxs = #keyIdxs tbl, keyIsInt = #keyIsInt tbl, fds = #fds tbl,
               rejectNaN = #rejectNaN tbl, store = GenKeyStore m', avl = ref avl'}
            end
        end

  fun delete (keyCells : V8Col.col_data list) (tbl : t) : t =
    let val kNames = List.map V8Col.dataName keyCells
    in
      if kNames <> #keyNames tbl then
        raise SchemaError "V8Oltp.delete requires exact primary key columns"
      else if #keyIsInt tbl then
        let val cd = List.hd keyCells
        in if V8Col.isNullAt (cd, 0) then tbl else deleteInt (V8Col.getIntAt (cd, 0)) tbl end
      else
        let val kv = Vector.fromList (List.map (fn cd => V8Col.getBoxAt (cd, 0)) keyCells)
        in
          case #store tbl of
            GenKeyStore m =>
              let val m' = hashRemove (eqKeyVec (#metas tbl, #keyIdxs tbl), hashKeyVec (#metas tbl, #keyIdxs tbl)) (m, kv)
              in
                if #size m' = #size m then tbl
                else
                  let
                    val avl' =
                      case !(#avl tbl) of
                        NONE => NONE
                      | SOME tr => SOME (avlRemove (cmpKeyVec (#metas tbl, #keyIdxs tbl)) (tr, kv))
                  in
                    {metas = #metas tbl, colIndex = #colIndex tbl, keyNames = #keyNames tbl,
                     keyIdxs = #keyIdxs tbl, keyIsInt = #keyIsInt tbl, fds = #fds tbl,
                     rejectNaN = #rejectNaN tbl, store = GenKeyStore m', avl = ref avl'}
                  end
              end
          | IntKeyStore _ => tbl
        end
    end

  fun foldl (f : row * 'a -> 'a) (init : 'a) (tbl : t) : 'a =
    case #store tbl of
      IntKeyStore m => hashFold (fn (_, r, acc) => f (r, acc)) init m
    | GenKeyStore m => hashFold (fn (_, r, acc) => f (r, acc)) init m

  fun rows (tbl : t) : row list =
    List.rev (foldl (fn (r, acc) => r :: acc) [] tbl)

  fun getAvl (tbl : t) : (exn option vector, row) avl =
    case !(#avl tbl) of
      SOME tr => tr
    | NONE =>
        let
          val cmp = cmpKeyVec (#metas tbl, #keyIdxs tbl)
          val kIdxs = #keyIdxs tbl
          val tr = foldl (fn (rw, acc) => avlInsert cmp (acc, extractKeyVec (kIdxs, rw), rw)) AE tbl
        in
          #avl tbl := SOME tr;
          tr
        end

  fun rangeLookup {lo : V8Col.col_data option, hi : V8Col.col_data option,
                   inclusiveLo : bool, inclusiveHi : bool} (tbl : t) : row list =
    if Vector.length (#keyIdxs tbl) <> 1 then
      raise SchemaError "V8Oltp.rangeLookup requires single-column primary key"
    else
      let
        val tr = getAvl tbl
        val cmp = cmpKeyVec (#metas tbl, #keyIdxs tbl)
        val loKv = Option.map (fn cd => Vector.fromList [V8Col.getBoxAt (cd, 0)]) lo
        val hiKv = Option.map (fn cd => Vector.fromList [V8Col.getBoxAt (cd, 0)]) hi
        val () = Option.app (fn kv => checkRowNaN (#rejectNaN tbl, kv)) loKv
        val () = Option.app (fn kv => checkRowNaN (#rejectNaN tbl, kv)) hiKv
        fun loCmp k =
          case loKv of
            NONE => GREATER
          | SOME l =>
              case cmp (k, l) of
                LESS => LESS
              | EQUAL => if inclusiveLo then EQUAL else LESS
              | GREATER => GREATER
        fun hiCmp k =
          case hiKv of
            NONE => LESS
          | SOME h =>
              case cmp (k, h) of
                GREATER => GREATER
              | EQUAL => if inclusiveHi then EQUAL else GREATER
              | LESS => LESS
      in
        List.rev (avlFoldRange (loCmp, hiCmp) (fn (_, r, acc) => r :: acc) [] tr)
      end

  fun fromColumns {cols : V8Col.col_data list, nrows : int, keyCols : string list,
                   fds : FdSet.t, rejectNaN : bool} : t =
    let
      val colsVec = Vector.fromList cols
      val metas = Vector.map (fn cd =>
        let
          val packFn =
            case V8Col.dataStore cd of
              V8Col.SCustom r =>
                SOME (fn nm => fn n => fn f =>
                  let val (st, bm) = #packExnStore r (n, f)
                  in V8Col.makeRawData (nm, V8Col.dataKind cd, V8Col.dataPrismId cd, n, bm, st) end)
            | _ => NONE
        in
          {name = V8Col.dataName cd,
           kind = V8Col.dataKind cd,
           prismId = V8Col.dataPrismId cd,
           ordHash = exnOrdForKind (V8Col.dataKind cd, SOME cd),
           packOptExn = packFn}
        end) colsVec
      val colIndex =
        let
          fun go (i, m) =
            if i >= Vector.length colsVec then m
            else go (i + 1, StringMap.insert (m, V8Col.dataName (Vector.sub (colsVec, i)), i))
        in
          go (0, StringMap.empty)
        end
      val keyIdxs = Vector.fromList (List.map (fn nm =>
        case StringMap.find (colIndex, nm) of
          SOME idx => idx
        | NONE => raise SchemaError ("V8Oltp.fromColumns: key col not found: " ^ nm)) keyCols)
      val keyIsInt =
        Vector.length keyIdxs = 1 andalso
        #kind (Vector.sub (metas, Vector.sub (keyIdxs, 0))) = V8Col.KInt
      val nc = Vector.length colsVec
      val base : t = {
        metas = metas, colIndex = colIndex, keyNames = keyCols,
        keyIdxs = keyIdxs, keyIsInt = keyIsInt, fds = fds,
        rejectNaN = rejectNaN,
        store = if keyIsInt then IntKeyStore emptyHash else GenKeyStore emptyHash,
        avl = ref NONE
      }
      fun addRow (r, acc) =
        if r >= nrows then acc
        else
          let
            val rw = Vector.tabulate (nc, fn ci => V8Col.getBoxAt (Vector.sub (colsVec, ci), r))
          in
            addRow (r + 1, upsertRowVec rw acc)
          end
    in
      addRow (0, base)
    end

  fun toColumns (tbl : t) : V8Col.col_data list * int * FdSet.t * bool =
    let
      val rws = Vector.fromList (rows tbl)
      val nr = Vector.length rws
      val nc = Vector.length (#metas tbl)
      fun buildCol ci =
        let
          val meta = Vector.sub (#metas tbl, ci)
          val nm = #name meta
          val kd = #kind meta
        in
          case kd of
            V8Col.KInt =>
              V8Col.tabulateOpt (V8Col.int nm) nr (fn r =>
                case Vector.sub (Vector.sub (rws, r), ci) of
                  SOME (V8Col.BoxInt x) => SOME x
                | _ => NONE)
          | V8Col.KInt64 =>
              V8Col.tabulateOpt (V8Col.int64 nm) nr (fn r =>
                case Vector.sub (Vector.sub (rws, r), ci) of
                  SOME (V8Col.BoxInt64 x) => SOME x
                | _ => NONE)
          | V8Col.KReal =>
              V8Col.tabulateOpt (V8Col.real nm) nr (fn r =>
                case Vector.sub (Vector.sub (rws, r), ci) of
                  SOME (V8Col.BoxReal x) => SOME x
                | _ => NONE)
          | V8Col.KBool =>
              V8Col.tabulateOpt (V8Col.bool nm) nr (fn r =>
                case Vector.sub (Vector.sub (rws, r), ci) of
                  SOME (V8Col.BoxBool x) => SOME x
                | _ => NONE)
          | V8Col.KString =>
              V8Col.tabulateOpt (V8Col.string nm) nr (fn r =>
                case Vector.sub (Vector.sub (rws, r), ci) of
                  SOME (V8Col.BoxStr x) => SOME x
                | _ => NONE)
          | V8Col.KDate =>
              V8Col.tabulateOpt (V8Col.date nm) nr (fn r =>
                case Vector.sub (Vector.sub (rws, r), ci) of
                  SOME (V8Col.BoxDate x) => SOME x
                | _ => NONE)
          | V8Col.KCustom _ =>
              (case #packOptExn meta of
                 SOME pk => pk nm nr (fn r => Vector.sub (Vector.sub (rws, r), ci))
               | NONE =>
                   V8Col.tabulateOpt (V8Col.string nm) nr (fn r =>
                     case Vector.sub (Vector.sub (rws, r), ci) of
                       SOME _ => SOME "<custom>"
                     | NONE => NONE))
        end
    in
      (List.tabulate (nc, buildCol), nr, #fds tbl, #rejectNaN tbl)
    end
end
