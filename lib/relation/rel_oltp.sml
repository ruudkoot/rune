(* Persistent 16-way HAMT and AVL snapshot-isolated OLTP table engine with
   typed zero-exn row views, O(log n) single-row mutations, and O(log n + k)
   ordered range scans (`B11`).

   Implements: REL_OLTP *)
structure RelOltp :> REL_OLTP =
struct
  (* ---- Internal Value & Row Representations ---- *)

  datatype dyn_val =
      DVNull
    | DVInt of int
    | DVInt64 of Int64.int
    | DVReal of real
    | DVBool of bool
    | DVString of string
    | DVDate of int                (* Rata Die *)
    | DVInstant of DateTime.instant
    | DVRational of Rational.t
    | DVCustom of RelCol.col_data  (* 1-element non-null col_data for KList/KCustom *)

  datatype cell = Cell of {
    name : string,
    prismId : int,
    kind : RelCol.col_kind,
    value : dyn_val
  }

  datatype key_kind =
      KeyInt of int                (* Single KInt primary key at column index *)
    | KeyGeneric

  type table_meta = {
    colNames : string vector,
    colKinds : RelCol.col_kind vector,
    colPrismIds : int vector,
    colAnys : RelCol.any_col option vector,
    colTemplates : RelCol.col_data option vector,
    colMap : int StringTable.table,
    ncols : int,
    keyIdxs : int vector,
    keyNames : string vector,
    keyPrismIds : int vector,
    keyKind : key_kind,
    fds : FdSet.t,
    rejectNaN : bool
  }

  datatype row =
      Row of table_meta * dyn_val vector
    | SliceRow of table_meta * RelCol.col_data vector * int

  type key = dyn_val vector

  (* ---- 16-Way HAMT & Popcount Primitives ---- *)

  val pop8 : int vector =
    Vector.tabulate (256, fn n =>
      let
        fun bits (x, acc) =
          if x = 0 then acc
          else bits (x div 2, acc + (x mod 2))
      in
        bits (n, 0)
      end)

  fun popcount16 (bm : word) : int =
    Vector.sub (pop8, Word.toInt (Word.andb (bm, 0wxFF)))
    + Vector.sub (pop8, Word.toInt (Word.>> (bm, 0w8)))

  val maxShift : word = Word.fromInt Word.wordSize

  fun hashInt (k : int) : word =
    let
      val w0 = Word.fromInt k
      val w1 = Word.xorb (w0, Word.>> (w0, 0w30))
      val w2 = Word.* (w1, 0wx27d4eb2d)
      val w3 = Word.xorb (w2, Word.>> (w2, 0w15))
      val w4 = Word.* (w3, 0wx165667b1)
    in
      Word.xorb (w4, Word.>> (w4, 0w16))
    end

  fun vecReplace (v : 'a vector, idx : int, x : 'a) : 'a vector =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then []
        else (if i = idx then x else Vector.sub (v, i)) :: go (i + 1)
    in
      Vector.fromList (go 0)
    end

  fun vecInsert (v : 'a vector, idx : int, x : 'a) : 'a vector =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then
          if i = idx then [x] else []
        else if i = idx then x :: Vector.sub (v, i) :: rest (i + 1)
        else Vector.sub (v, i) :: go (i + 1)
      and rest i =
        if i >= n then []
        else Vector.sub (v, i) :: rest (i + 1)
    in
      Vector.fromList (go 0)
    end

  fun vecDelete (v : 'a vector, idx : int) : 'a vector =
    let
      val n = Vector.length v
      fun go i =
        if i >= n then []
        else if i = idx then go (i + 1)
        else Vector.sub (v, i) :: go (i + 1)
    in
      Vector.fromList (go 0)
    end

  (* ---- Specialized Unboxed Int HAMT + Int AVL Base & Overlay ---- *)

  datatype int_hamt =
      IHEmpty
    | IHLeaf of word * int * row
    | IHCollision of word * (int * row) list
    | IHNode of word * int_hamt vector

  type int_avl = (int, row) RelAvl.tree
  type int_ov_avl = (int, row option) RelAvl.tree

  (* ---- Generic Key HAMT + Generic Key AVL Base & Overlay ---- *)

  datatype gen_hamt =
      GHEmpty
    | GHLeaf of word * key * row
    | GHCollision of word * (key * row) list
    | GHNode of word * gen_hamt vector

  type gen_avl = (key, row) RelAvl.tree
  type gen_ov_avl = (key, row option) RelAvl.tree

  datatype t = Table of {
    meta : table_meta,
    size : int,
    intHamt : int_hamt,
    intBase : int_avl,
    intOverlay : int_ov_avl,
    intOvCount : int,
    intNullRow : row option,
    genHamt : gen_hamt,
    genBase : gen_avl,
    genOverlay : gen_ov_avl,
    genOvCount : int
  }

  (* ---- Dynamic Value Extraction, Comparison, Hashing, NaN Check & Equality ---- *)

  val nullCellHash : word = Word.fromLarge (0wx6A09E667F3BCC908 : Word64.word)

  fun isNanDynVal (dv : dyn_val) : bool =
    case dv of
      DVReal r => Real.isNan r
    | _ => false

  fun cmpRealFast (x : real, y : real) : order =
    #compare OrdHash.realTotal (x, y)

  fun cmpDynVal (v1 : dyn_val, v2 : dyn_val) : order =
    case (v1, v2) of
      (DVNull, DVNull) => EQUAL
    | (DVNull, _) => LESS
    | (_, DVNull) => GREATER
    | (DVInt a, DVInt b) => Int.compare (a, b)
    | (DVInt64 a, DVInt64 b) => Int64.compare (a, b)
    | (DVReal a, DVReal b) => cmpRealFast (a, b)
    | (DVBool false, DVBool false) => EQUAL
    | (DVBool false, DVBool true) => LESS
    | (DVBool true, DVBool false) => GREATER
    | (DVBool true, DVBool true) => EQUAL
    | (DVString a, DVString b) => String.compare (a, b)
    | (DVDate a, DVDate b) => Int.compare (a, b)
    | (DVInstant a, DVInstant b) => DateTime.compareInstant (a, b)
    | (DVRational a, DVRational b) => Rational.compare (a, b)
    | (DVCustom d1, DVCustom d2) =>
        (RelColInternal.cmpCross (d1, 0, d2, 0)
         handle OrdHash.NaNKey s =>
           raise Rel.NaNKey (if s = "" then "NaNKey in custom column comparison" else s))
    | _ => raise RelCol.TypeMismatch "RelOltp: mismatched dynamic column value kinds"

  fun equalDynVal (v1 : dyn_val, v2 : dyn_val) : bool =
    case (v1, v2) of
      (DVNull, DVNull) => true
    | (DVNull, _) => false
    | (_, DVNull) => false
    | (DVInt a, DVInt b) => a = b
    | (DVInt64 a, DVInt64 b) => a = b
    | (DVReal a, DVReal b) => cmpRealFast (a, b) = EQUAL
    | (DVBool a, DVBool b) => a = b
    | (DVString a, DVString b) => a = b
    | (DVDate a, DVDate b) => a = b
    | (DVInstant a, DVInstant b) => DateTime.compareInstant (a, b) = EQUAL
    | (DVRational a, DVRational b) => Rational.compare (a, b) = EQUAL
    | (DVCustom d1, DVCustom d2) => RelColInternal.equalAt (d1, 0, d2, 0)
    | _ => false

  fun extractColAt (d : RelCol.col_data, i : int) : dyn_val =
    if RelCol.isNullAt (d, i) then DVNull
    else
      case #repr (RelColInternal.inspect d) of
        RelColInternal.RInt v => DVInt (Vector.sub (v, i))
      | RelColInternal.RInt64 v => DVInt64 (Int64Vector.sub (v, i))
      | RelColInternal.RReal v => DVReal (RealVector.sub (v, i))
      | RelColInternal.RBool v => DVBool (RelColInternal.bitTest (v, i))
      | RelColInternal.RStrFlat v => DVString (Vector.sub (v, i))
      | RelColInternal.RStrDict {dict, codes} => DVString (Vector.sub (dict, Vector.sub (codes, i)))
      | RelColInternal.RDate v => DVDate (Vector.sub (v, i))
      | RelColInternal.RInstant v => DVInstant (Vector.sub (v, i))
      | RelColInternal.RRational v => DVRational (Vector.sub (v, i))
      | RelColInternal.RCustom _ => DVCustom (RelColInternal.slice (d, i, 1))
      | RelColInternal.RAllNull => DVNull

  fun rowDynAt (r : row, j : int) : dyn_val =
    case r of
      Row (_, vals) => Vector.sub (vals, j)
    | SliceRow (_, colVec, i) => extractColAt (Vector.sub (colVec, j), i)

  fun hashDynVal (v : dyn_val) : word =
    case v of
      DVNull => nullCellHash
    | DVInt a => hashInt a
    | DVInt64 a => #hash OrdHash.int64 a
    | DVReal a => #hash OrdHash.realTotal a
    | DVBool a => #hash OrdHash.bool a
    | DVString a => #hash OrdHash.string a
    | DVDate a => hashInt a
    | DVInstant a => #hash OrdHash.instant a
    | DVRational a => #hash OrdHash.rational a
    | DVCustom d =>
        (RelColInternal.hashAt (d, 0)
         handle OrdHash.NaNKey s =>
           raise Rel.NaNKey (if s = "" then "NaNKey in custom column hash" else s))

  fun mixWord (h1 : word, h2 : word) : word =
    let
      val w = Word.+ (Word.xorb (h1, h2), 0wx27d4eb2d)
      val w1 = Word.xorb (w, Word.>> (w, 0w16))
      val w2 = Word.* (w1, 0wx165667b1)
    in
      Word.xorb (w2, Word.>> (w2, 0w15))
    end

  fun hashKey (k : key) : word =
    let
      val n = Vector.length k
    in
      if n = 1 then hashDynVal (Vector.sub (k, 0))
      else if n = 0 then 0wx13579BDF
      else
        let
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, mixWord (acc, hashDynVal (Vector.sub (k, i))))
        in
          loop (0, 0wx243F6A88)
        end
    end

  fun cmpKey (k1 : key, k2 : key) : order =
    let
      val n = Vector.length k1
      fun loop i =
        if i >= n then EQUAL
        else
          case cmpDynVal (Vector.sub (k1, i), Vector.sub (k2, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun equalKey (k1 : key, k2 : key) : bool =
    let
      val n = Vector.length k1
      fun loop i =
        if i >= n then true
        else if equalDynVal (Vector.sub (k1, i), Vector.sub (k2, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun rowsEqual (r1 : row, r2 : row) : bool =
    case (r1, r2) of
      (Row (_, v1), Row (_, v2)) =>
        let
          val n = Vector.length v1
          fun loop i =
            if i >= n then true
            else if equalDynVal (Vector.sub (v1, i), Vector.sub (v2, i)) then loop (i + 1)
            else false
        in
          loop 0
        end
    | (SliceRow (meta, cv1, i1), SliceRow (_, cv2, i2)) =>
        let
          val n = #ncols meta
          fun loop j =
            if j >= n then true
            else if RelColInternal.equalAt (Vector.sub (cv1, j), i1, Vector.sub (cv2, j), i2) then loop (j + 1)
            else false
        in
          loop 0
        end
    | (SliceRow (meta, cv1, i1), Row (_, v2)) =>
        let
          val n = #ncols meta
          fun loop j =
            if j >= n then true
            else if equalDynVal (extractColAt (Vector.sub (cv1, j), i1), Vector.sub (v2, j)) then loop (j + 1)
            else false
        in
          loop 0
        end
    | (Row (_, v1), SliceRow (meta, cv2, i2)) =>
        let
          val n = #ncols meta
          fun loop j =
            if j >= n then true
            else if equalDynVal (Vector.sub (v1, j), extractColAt (Vector.sub (cv2, j), i2)) then loop (j + 1)
            else false
        in
          loop 0
        end

  fun extractKeyFromRow (meta : table_meta, r : row) : key =
    let
      val kIdxs = #keyIdxs meta
      val nk = Vector.length kIdxs
    in
      Vector.tabulate (nk, fn i => rowDynAt (r, Vector.sub (kIdxs, i)))
    end

  fun rowsKeyEqual (meta : table_meta, r1 : row, r2 : row) : bool =
    let
      val kIdxs = #keyIdxs meta
      val nk = Vector.length kIdxs
      fun loop i =
        if i >= nk then true
        else
          let val idx = Vector.sub (kIdxs, i)
          in
            if equalDynVal (rowDynAt (r1, idx), rowDynAt (r2, idx)) then loop (i + 1)
            else false
          end
    in
      loop 0
    end

  (* ---- Column Index Lookup Helper ---- *)

  fun findColIdx (meta : table_meta, nm : string) : int =
    let val nc = #ncols meta
    in
      if nc <= 8 then
        let
          val names = #colNames meta
          fun scan i =
            if i >= nc then raise Rel.ColumnNotFound ("Column '" ^ nm ^ "' not found")
            else if Vector.sub (names, i) = nm then i
            else scan (i + 1)
        in
          scan 0
        end
      else
        case StringTable.find (#colMap meta, nm) of
          SOME idx => idx
        | NONE => raise Rel.ColumnNotFound ("Column '" ^ nm ^ "' not found")
    end

  (* ---- Cell & Row Construction / Extraction ---- *)

  fun valToDyn (c : 'a RelCol.col, v : 'a) : dyn_val =
    case RelColInternal.toSqlLitFn c of
      SOME toLit =>
        (case toLit v of
           RelColInternal.SLInt x => DVInt x
         | RelColInternal.SLInt64 x => DVInt64 x
         | RelColInternal.SLReal r => DVReal r
         | RelColInternal.SLBool b => DVBool b
         | RelColInternal.SLStr s => DVString s
         | RelColInternal.SLDate d => DVDate (CivilDate.toRataDie d)
         | RelColInternal.SLNull => DVNull)
    | NONE =>
        let
          val pid = RelCol.prismId c
          val d1 = RelCol.tabulate c 1 (fn _ => v)
        in
          case #repr (RelColInternal.inspect d1) of
            RelColInternal.RInstant iv =>
              if pid = ~7 then DVInstant (Vector.sub (iv, 0))
              else DVCustom d1
          | RelColInternal.RRational rv =>
              if pid = ~8 then DVRational (Vector.sub (rv, 0))
              else DVCustom d1
          | _ => DVCustom d1
        end

  fun cell (c : 'a RelCol.col, v : 'a) : cell =
    Cell {
      name = RelCol.name c,
      prismId = RelCol.prismId c,
      kind = RelCol.kind c,
      value = valToDyn (c, v)
    }

  fun cellOpt (c : 'a RelCol.col, vOpt : 'a option) : cell =
    case vOpt of
      NONE =>
        Cell {
          name = RelCol.name c,
          prismId = RelCol.prismId c,
          kind = RelCol.kind c,
          value = DVNull
        }
    | SOME v => cell (c, v)

  fun dynToTyped (c : 'a RelCol.col, nm : string, dv : dyn_val) : 'a =
    let
      val d1 =
        case dv of
          DVInt x => RelColInternal.fromIntVecOpt (nm, Vector.fromList [x], NONE, 0)
        | DVInt64 x => RelColInternal.fromInt64VecOpt (nm, Int64Vector.fromList [x], NONE, 0)
        | DVReal x => RelColInternal.fromRealVecOpt (nm, RealVector.fromList [x], NONE, 0)
        | DVBool b =>
            let val byte = if b then 0w1 : Word8.word else 0w0 : Word8.word
            in RelColInternal.fromBoolBytesOpt (nm, Word8Vector.fromList [byte], 1, NONE, 0) end
        | DVString s => RelColInternal.fromStringVecOpt (nm, Vector.fromList [s], NONE, 0)
        | DVDate rd => RelColInternal.fromDateVecOpt (nm, Vector.fromList [rd], NONE, 0)
        | DVInstant inst => RelColInternal.fromInstantVecOpt (nm, Vector.fromList [inst], NONE, 0)
        | DVRational q => RelColInternal.fromRationalVecOpt (nm, Vector.fromList [q], NONE, 0)
        | DVCustom d => d
        | DVNull => raise RelCol.NullValue nm
    in
      RelCol.get c (d1, 0)
    end

  fun get (c : 'a RelCol.col) (r : row) : 'a =
    case r of
      SliceRow (meta, colVec, rowIdx) =>
        let
          val nm = RelCol.name c
          val idx = findColIdx (meta, nm)
        in
          RelCol.get c (Vector.sub (colVec, idx), rowIdx)
        end
    | Row (meta, vals) =>
        let
          val nm = RelCol.name c
          val idx = findColIdx (meta, nm)
          val expectedPid = Vector.sub (#colPrismIds meta, idx)
          val () =
            if RelCol.prismId c <> expectedPid then
              raise RelCol.TypeMismatch
                ("TypeMismatch: expected column '" ^ nm ^ "' ("
                 ^ RelCol.kindToString (Vector.sub (#colKinds meta, idx))
                 ^ "), got (" ^ RelCol.kindToString (RelCol.kind c) ^ ")")
            else ()
          val dv = Vector.sub (vals, idx)
        in
          case dv of
            DVNull => raise RelCol.NullValue nm
          | _ => dynToTyped (c, nm, dv)
        end

  fun getOpt (c : 'a RelCol.col) (r : row) : 'a option =
    case r of
      SliceRow (meta, colVec, rowIdx) =>
        let
          val nm = RelCol.name c
          val idx = findColIdx (meta, nm)
        in
          RelCol.getOpt c (Vector.sub (colVec, idx), rowIdx)
        end
    | Row (meta, vals) =>
        let
          val nm = RelCol.name c
          val idx = findColIdx (meta, nm)
          val expectedPid = Vector.sub (#colPrismIds meta, idx)
          val () =
            if RelCol.prismId c <> expectedPid then
              raise RelCol.TypeMismatch
                ("TypeMismatch: expected column '" ^ nm ^ "' ("
                 ^ RelCol.kindToString (Vector.sub (#colKinds meta, idx))
                 ^ "), got (" ^ RelCol.kindToString (RelCol.kind c) ^ ")")
            else ()
          val dv = Vector.sub (vals, idx)
        in
          case dv of
            DVNull => NONE
          | _ => SOME (dynToTyped (c, nm, dv))
        end

  (* ---- Int HAMT Operations ---- *)

  datatype 'a mut_res =
      MUnchanged
    | MInserted of 'a
    | MReplaced of 'a * row

  datatype insert_op =
      OpInsert
    | OpUpsert
    | OpInsertWith of row * row -> row

  fun ihLookup (t : int_hamt, k : int, h : word, shift : word) : row option =
    case t of
      IHEmpty => NONE
    | IHLeaf (_, lk, row) => if lk = k then SOME row else NONE
    | IHCollision (ch, xs) =>
        if ch <> h then NONE
        else
          let
            fun find [] = NONE
              | find ((xk, r) :: rest) = if xk = k then SOME r else find rest
          in
            find xs
          end
    | IHNode (bm, children) =>
        let
          val idx4 = Word.andb (Word.>> (h, shift), 0wxF)
          val bit = Word.<< (0w1, idx4)
        in
          if Word.andb (bm, bit) = 0w0 then NONE
          else
            let val pos = popcount16 (Word.andb (bm, bit - 0w1))
            in ihLookup (Vector.sub (children, pos), k, h, shift + 0w4) end
        end

  fun ihSplitDistinct (shift : word, h1 : word, n1 : int_hamt,
                       h2 : word, n2 : int_hamt) : int_hamt =
    let
      val i1 = Word.andb (Word.>> (h1, shift), 0wxF)
      val i2 = Word.andb (Word.>> (h2, shift), 0wxF)
    in
      if i1 = i2 then
        let
          val bit = Word.<< (0w1, i1)
          val sub = ihSplitDistinct (shift + 0w4, h1, n1, h2, n2)
        in
          IHNode (bit, Vector.fromList [sub])
        end
      else
        let
          val b1 = Word.<< (0w1, i1)
          val b2 = Word.<< (0w1, i2)
          val bm = Word.orb (b1, b2)
          val children =
            if i1 < i2 then Vector.fromList [n1, n2]
            else Vector.fromList [n2, n1]
        in
          IHNode (bm, children)
        end
    end

  fun ihPushTwo (shift : word, h1 : word, k1 : int, r1 : row,
                 h2 : word, k2 : int, r2 : row) : int_hamt =
    if h1 = h2 orelse shift >= maxShift then
      IHCollision (h1, [(k2, r2), (k1, r1)])
    else
      ihSplitDistinct (shift, h1, IHLeaf (h1, k1, r1), h2, IHLeaf (h2, k2, r2))

  fun ihMutate (t : int_hamt, k : int, h : word, newRow : row,
                opKind : insert_op, shift : word) : int_hamt mut_res =
    case t of
      IHEmpty => MInserted (IHLeaf (h, k, newRow))
    | IHLeaf (lh, lk, lrow) =>
        if lk = k then
          (case opKind of
             OpInsert =>
               if rowsEqual (lrow, newRow) then MUnchanged
               else raise Rel.KeyConflict ("KeyConflict: duplicate int key " ^ Int.toString k)
           | OpUpsert => MReplaced (IHLeaf (lh, lk, newRow), newRow)
           | OpInsertWith mergeFn =>
               let val merged = mergeFn (lrow, newRow)
               in MReplaced (IHLeaf (lh, lk, merged), merged) end)
        else
          MInserted (ihPushTwo (shift, lh, lk, lrow, h, k, newRow))
    | IHCollision (ch, xs) =>
        if ch <> h then
          MInserted (ihSplitDistinct (shift, ch, t, h, IHLeaf (h, k, newRow)))
        else
          let
            fun updateList ([], _) = NONE
              | updateList ((xk, xr) :: rest, acc) =
                  if xk = k then
                    let
                      val replacement =
                        case opKind of
                          OpInsert =>
                            if rowsEqual (xr, newRow) then NONE
                            else raise Rel.KeyConflict ("KeyConflict: duplicate int key " ^ Int.toString k)
                        | OpUpsert => SOME newRow
                        | OpInsertWith mergeFn => SOME (mergeFn (xr, newRow))
                    in
                      case replacement of
                        NONE => SOME NONE
                      | SOME r' => SOME (SOME (r', List.revAppend (acc, (xk, r') :: rest)))
                    end
                  else updateList (rest, (xk, xr) :: acc)
          in
            case updateList (xs, []) of
              NONE => MInserted (IHCollision (ch, (k, newRow) :: xs))
            | SOME NONE => MUnchanged
            | SOME (SOME (r', xs')) => MReplaced (IHCollision (ch, xs'), r')
          end
    | IHNode (bm, children) =>
        let
          val idx4 = Word.andb (Word.>> (h, shift), 0wxF)
          val bit = Word.<< (0w1, idx4)
          val pos = popcount16 (Word.andb (bm, bit - 0w1))
        in
          if Word.andb (bm, bit) = 0w0 then
            MInserted (IHNode (Word.orb (bm, bit), vecInsert (children, pos, IHLeaf (h, k, newRow))))
          else
            case ihMutate (Vector.sub (children, pos), k, h, newRow, opKind, shift + 0w4) of
              MUnchanged => MUnchanged
            | MInserted c' => MInserted (IHNode (bm, vecReplace (children, pos, c')))
            | MReplaced (c', r') => MReplaced (IHNode (bm, vecReplace (children, pos, c')), r')
        end

  fun ihDelete (t : int_hamt, k : int, h : word, shift : word) : int_hamt option =
    case t of
      IHEmpty => NONE
    | IHLeaf (_, lk, _) => if lk = k then SOME IHEmpty else NONE
    | IHCollision (ch, xs) =>
        if ch <> h then NONE
        else
          let
            fun rem ([], _) = NONE
              | rem ((xk, xr) :: rest, acc) =
                  if xk = k then SOME (List.revAppend (acc, rest))
                  else rem (rest, (xk, xr) :: acc)
          in
            case rem (xs, []) of
              NONE => NONE
            | SOME [] => SOME IHEmpty
            | SOME [(xk, xr)] => SOME (IHLeaf (ch, xk, xr))
            | SOME xs' => SOME (IHCollision (ch, xs'))
          end
    | IHNode (bm, children) =>
        let
          val idx4 = Word.andb (Word.>> (h, shift), 0wxF)
          val bit = Word.<< (0w1, idx4)
        in
          if Word.andb (bm, bit) = 0w0 then NONE
          else
            let val pos = popcount16 (Word.andb (bm, bit - 0w1))
            in
              case ihDelete (Vector.sub (children, pos), k, h, shift + 0w4) of
                NONE => NONE
              | SOME IHEmpty =>
                  let val nc = Vector.length children
                  in
                    if nc = 1 then SOME IHEmpty
                    else if nc = 2 then
                      let val other = Vector.sub (children, if pos = 0 then 1 else 0)
                      in
                        case other of
                          IHLeaf _ => SOME other
                        | IHCollision _ => SOME other
                        | IHNode _ => SOME (IHNode (Word.xorb (bm, bit), Vector.fromList [other]))
                        | IHEmpty => SOME IHEmpty
                      end
                    else
                      SOME (IHNode (Word.xorb (bm, bit), vecDelete (children, pos)))
                  end
              | SOME child' =>
                  if Vector.length children = 1 then
                    (case child' of
                       IHLeaf _ => SOME child'
                     | IHCollision _ => SOME child'
                     | _ => SOME (IHNode (bm, vecReplace (children, pos, child'))))
                  else
                    SOME (IHNode (bm, vecReplace (children, pos, child')))
            end
        end

  (* ---- Int AVL Base & Overlay Operations (via RelAvl) ---- *)

  fun intRangeBounds (loOpt : int option, hiOpt : int option,
                      inclusiveLo : bool, inclusiveHi : bool) =
    let
      val emptyRange =
        case (loOpt, hiOpt) of
          (SOME l, SOME h) =>
            l > h orelse (l = h andalso not (inclusiveLo andalso inclusiveHi))
        | _ => false
      fun goRight k =
        case hiOpt of NONE => true | SOME h => k < h
      fun inRange k =
        (case loOpt of NONE => true | SOME l => if inclusiveLo then k >= l else k > l)
        andalso (case hiOpt of NONE => true | SOME h => if inclusiveHi then k <= h else k < h)
      fun goLeft k =
        case loOpt of NONE => true | SOME l => k > l
    in
      (emptyRange, (goRight, inRange, goLeft))
    end

  fun iaRangePairs (t : int_avl, loOpt : int option, hiOpt : int option,
                    inclusiveLo : bool, inclusiveHi : bool) : (int * row) list =
    let val (emptyRange, preds) = intRangeBounds (loOpt, hiOpt, inclusiveLo, inclusiveHi)
    in
      if emptyRange then []
      else RelAvl.foldrRange preds (fn (k, r, acc) => (k, r) :: acc) [] t
    end

  fun iaRangeRows (t : int_avl, loOpt : int option, hiOpt : int option,
                   inclusiveLo : bool, inclusiveHi : bool) : row list =
    let val (emptyRange, preds) = intRangeBounds (loOpt, hiOpt, inclusiveLo, inclusiveHi)
    in
      if emptyRange then []
      else RelAvl.foldrRange preds (fn (_, r, acc) => r :: acc) [] t
    end

  fun ioInsert (t : int_ov_avl, k : int, v : row option) : int_ov_avl * int =
    RelAvl.insertDelta Int.compare (t, k, v)

  fun ioDelete (t : int_ov_avl, k : int) : int_ov_avl =
    RelAvl.remove Int.compare (t, k)

  fun ioRangePairs (t : int_ov_avl, loOpt : int option, hiOpt : int option,
                    inclusiveLo : bool, inclusiveHi : bool) : (int * row option) list =
    let val (emptyRange, preds) = intRangeBounds (loOpt, hiOpt, inclusiveLo, inclusiveHi)
    in
      if emptyRange then []
      else RelAvl.foldrRange preds (fn (k, v, acc) => (k, v) :: acc) [] t
    end

  fun ioRangeRows (t : int_ov_avl, loOpt : int option, hiOpt : int option,
                   inclusiveLo : bool, inclusiveHi : bool) : row list =
    let val (emptyRange, preds) = intRangeBounds (loOpt, hiOpt, inclusiveLo, inclusiveHi)
    in
      if emptyRange then []
      else
        RelAvl.foldrRange preds
          (fn (_, SOME r, acc) => r :: acc | (_, NONE, acc) => acc) [] t
    end

  fun mergeIntRange (bs : (int * row) list, ovs : (int * row option) list) : row list =
    case (bs, ovs) of
      ([], _) =>
        List.foldr (fn ((_, SOME r), acc) => r :: acc | ((_, NONE), acc) => acc) [] ovs
    | (_, []) => List.map #2 bs
    | ((bk, br) :: bs', (ok, ov) :: ovs') =>
        if bk < ok then br :: mergeIntRange (bs', ovs)
        else if ok < bk then
          (case ov of
             SOME r => r :: mergeIntRange (bs, ovs')
           | NONE => mergeIntRange (bs, ovs'))
        else
          (case ov of
             SOME r => r :: mergeIntRange (bs', ovs')
           | NONE => mergeIntRange (bs', ovs'))

  fun compactIntAvls (base : int_avl, ov : int_ov_avl, outSize : int, dummy : row) : int_avl =
    if outSize = 0 then RelAvl.empty
    else
      let
        val arr = Array.array (outSize, (0, dummy))
        val bs = RelAvl.toAscList base
        val ovs = RelAvl.toAscList ov
        val idxRef = ref 0
        fun emit (k, r) =
          let val i = !idxRef
          in Array.update (arr, i, (k, r)); idxRef := i + 1 end
        fun loop (bList, oList) =
          case (bList, oList) of
            ([], _) =>
              List.app (fn (ok, SOME r) => emit (ok, r) | (_, NONE) => ()) oList
          | (_, []) =>
              List.app emit bList
          | ((bk, br) :: bs', (ok, ovOpt) :: ovs') =>
              if bk < ok then (emit (bk, br); loop (bs', oList))
              else if ok < bk then
                (case ovOpt of SOME r => emit (ok, r) | NONE => (); loop (bList, ovs'))
              else
                (case ovOpt of SOME r => emit (ok, r) | NONE => (); loop (bs', ovs'))
        val () = loop (bs, ovs)
      in
        RelAvl.fromSortedArray (arr, 0, !idxRef)
      end

  (* ---- Generic Key HAMT Operations ---- *)

  fun ghLookup (t : gen_hamt, k : key, h : word, shift : word) : row option =
    case t of
      GHEmpty => NONE
    | GHLeaf (_, lk, row) => if equalKey (lk, k) then SOME row else NONE
    | GHCollision (ch, xs) =>
        if ch <> h then NONE
        else
          let
            fun find [] = NONE
              | find ((xk, r) :: rest) = if equalKey (xk, k) then SOME r else find rest
          in
            find xs
          end
    | GHNode (bm, children) =>
        let
          val idx4 = Word.andb (Word.>> (h, shift), 0wxF)
          val bit = Word.<< (0w1, idx4)
        in
          if Word.andb (bm, bit) = 0w0 then NONE
          else
            let val pos = popcount16 (Word.andb (bm, bit - 0w1))
            in ghLookup (Vector.sub (children, pos), k, h, shift + 0w4) end
        end

  fun ghSplitDistinct (shift : word, h1 : word, n1 : gen_hamt,
                       h2 : word, n2 : gen_hamt) : gen_hamt =
    let
      val i1 = Word.andb (Word.>> (h1, shift), 0wxF)
      val i2 = Word.andb (Word.>> (h2, shift), 0wxF)
    in
      if i1 = i2 then
        let
          val bit = Word.<< (0w1, i1)
          val sub = ghSplitDistinct (shift + 0w4, h1, n1, h2, n2)
        in
          GHNode (bit, Vector.fromList [sub])
        end
      else
        let
          val b1 = Word.<< (0w1, i1)
          val b2 = Word.<< (0w1, i2)
          val bm = Word.orb (b1, b2)
          val children =
            if i1 < i2 then Vector.fromList [n1, n2]
            else Vector.fromList [n2, n1]
        in
          GHNode (bm, children)
        end
    end

  fun ghPushTwo (shift : word, h1 : word, k1 : key, r1 : row,
                 h2 : word, k2 : key, r2 : row) : gen_hamt =
    if h1 = h2 orelse shift >= maxShift then
      GHCollision (h1, [(k2, r2), (k1, r1)])
    else
      ghSplitDistinct (shift, h1, GHLeaf (h1, k1, r1), h2, GHLeaf (h2, k2, r2))

  fun ghMutate (t : gen_hamt, k : key, h : word, newRow : row,
                opKind : insert_op, shift : word) : gen_hamt mut_res =
    case t of
      GHEmpty => MInserted (GHLeaf (h, k, newRow))
    | GHLeaf (lh, lk, lrow) =>
        if equalKey (lk, k) then
          (case opKind of
             OpInsert =>
               if rowsEqual (lrow, newRow) then MUnchanged
               else raise Rel.KeyConflict "KeyConflict: duplicate primary key with different payload"
           | OpUpsert => MReplaced (GHLeaf (lh, lk, newRow), newRow)
           | OpInsertWith mergeFn =>
               let val merged = mergeFn (lrow, newRow)
               in MReplaced (GHLeaf (lh, lk, merged), merged) end)
        else
          MInserted (ghPushTwo (shift, lh, lk, lrow, h, k, newRow))
    | GHCollision (ch, xs) =>
        if ch <> h then
          MInserted (ghSplitDistinct (shift, ch, t, h, GHLeaf (h, k, newRow)))
        else
          let
            fun updateList ([], _) = NONE
              | updateList ((xk, xr) :: rest, acc) =
                  if equalKey (xk, k) then
                    let
                      val replacement =
                        case opKind of
                          OpInsert =>
                            if rowsEqual (xr, newRow) then NONE
                            else raise Rel.KeyConflict "KeyConflict: duplicate primary key with different payload"
                        | OpUpsert => SOME newRow
                        | OpInsertWith mergeFn => SOME (mergeFn (xr, newRow))
                    in
                      case replacement of
                        NONE => SOME NONE
                      | SOME r' => SOME (SOME (r', List.revAppend (acc, (xk, r') :: rest)))
                    end
                  else updateList (rest, (xk, xr) :: acc)
          in
            case updateList (xs, []) of
              NONE => MInserted (GHCollision (ch, (k, newRow) :: xs))
            | SOME NONE => MUnchanged
            | SOME (SOME (r', xs')) => MReplaced (GHCollision (ch, xs'), r')
          end
    | GHNode (bm, children) =>
        let
          val idx4 = Word.andb (Word.>> (h, shift), 0wxF)
          val bit = Word.<< (0w1, idx4)
          val pos = popcount16 (Word.andb (bm, bit - 0w1))
        in
          if Word.andb (bm, bit) = 0w0 then
            MInserted (GHNode (Word.orb (bm, bit), vecInsert (children, pos, GHLeaf (h, k, newRow))))
          else
            case ghMutate (Vector.sub (children, pos), k, h, newRow, opKind, shift + 0w4) of
              MUnchanged => MUnchanged
            | MInserted c' => MInserted (GHNode (bm, vecReplace (children, pos, c')))
            | MReplaced (c', r') => MReplaced (GHNode (bm, vecReplace (children, pos, c')), r')
        end

  fun ghDelete (t : gen_hamt, k : key, h : word, shift : word) : gen_hamt option =
    case t of
      GHEmpty => NONE
    | GHLeaf (_, lk, _) => if equalKey (lk, k) then SOME GHEmpty else NONE
    | GHCollision (ch, xs) =>
        if ch <> h then NONE
        else
          let
            fun rem ([], _) = NONE
              | rem ((xk, xr) :: rest, acc) =
                  if equalKey (xk, k) then SOME (List.revAppend (acc, rest))
                  else rem (rest, (xk, xr) :: acc)
          in
            case rem (xs, []) of
              NONE => NONE
            | SOME [] => SOME GHEmpty
            | SOME [(xk, xr)] => SOME (GHLeaf (ch, xk, xr))
            | SOME xs' => SOME (GHCollision (ch, xs'))
          end
    | GHNode (bm, children) =>
        let
          val idx4 = Word.andb (Word.>> (h, shift), 0wxF)
          val bit = Word.<< (0w1, idx4)
        in
          if Word.andb (bm, bit) = 0w0 then NONE
          else
            let val pos = popcount16 (Word.andb (bm, bit - 0w1))
            in
              case ghDelete (Vector.sub (children, pos), k, h, shift + 0w4) of
                NONE => NONE
              | SOME GHEmpty =>
                  let val nc = Vector.length children
                  in
                    if nc = 1 then SOME GHEmpty
                    else if nc = 2 then
                      let val other = Vector.sub (children, if pos = 0 then 1 else 0)
                      in
                        case other of
                          GHLeaf _ => SOME other
                        | GHCollision _ => SOME other
                        | GHNode _ => SOME (GHNode (Word.xorb (bm, bit), Vector.fromList [other]))
                        | GHEmpty => SOME GHEmpty
                      end
                    else
                      SOME (GHNode (Word.xorb (bm, bit), vecDelete (children, pos)))
                  end
              | SOME child' =>
                  if Vector.length children = 1 then
                    (case child' of
                       GHLeaf _ => SOME child'
                     | GHCollision _ => SOME child'
                     | _ => SOME (GHNode (bm, vecReplace (children, pos, child'))))
                  else
                    SOME (GHNode (bm, vecReplace (children, pos, child')))
            end
        end

  (* ---- Generic AVL Base & Overlay Operations (via RelAvl) ---- *)

  fun genRangeBounds (isSingleKey : bool, loOpt : dyn_val option, hiOpt : dyn_val option,
                      inclusiveLo : bool, inclusiveHi : bool) =
    let
      val emptyRange =
        case (loOpt, hiOpt) of
          (SOME l, SOME h) =>
            (case cmpDynVal (l, h) of
               GREATER => true
             | EQUAL => not (inclusiveLo andalso inclusiveHi)
             | LESS => false)
        | _ => false
      fun goRight k =
        case Vector.sub (k, 0) of
          DVNull => true
        | k0 =>
            (case hiOpt of
               NONE => true
             | SOME h =>
                 (case cmpDynVal (k0, h) of
                    LESS => true
                  | EQUAL => not isSingleKey andalso inclusiveHi
                  | GREATER => false))
      fun inRange k =
        case Vector.sub (k, 0) of
          DVNull => false
        | k0 =>
            (case loOpt of
               NONE => true
             | SOME l =>
                 (case cmpDynVal (k0, l) of
                    GREATER => true
                  | EQUAL => inclusiveLo
                  | LESS => false))
            andalso
            (case hiOpt of
               NONE => true
             | SOME h =>
                 (case cmpDynVal (k0, h) of
                    LESS => true
                  | EQUAL => inclusiveHi
                  | GREATER => false))
      fun goLeft k =
        case Vector.sub (k, 0) of
          DVNull => false
        | k0 =>
            (case loOpt of
               NONE => true
             | SOME l =>
                 (case cmpDynVal (k0, l) of
                    GREATER => true
                  | EQUAL => not isSingleKey andalso inclusiveLo
                  | LESS => false))
    in
      (emptyRange, (goRight, inRange, goLeft))
    end

  fun gaRangePairs (t : gen_avl, isSingleKey : bool,
                    loOpt : dyn_val option, hiOpt : dyn_val option,
                    inclusiveLo : bool, inclusiveHi : bool) : (key * row) list =
    let val (emptyRange, preds) = genRangeBounds (isSingleKey, loOpt, hiOpt, inclusiveLo, inclusiveHi)
    in
      if emptyRange then []
      else RelAvl.foldrRange preds (fn (k, r, acc) => (k, r) :: acc) [] t
    end

  fun goInsert (t : gen_ov_avl, k : key, v : row option) : gen_ov_avl * int =
    RelAvl.insertDelta cmpKey (t, k, v)

  fun goDelete (t : gen_ov_avl, k : key) : gen_ov_avl =
    RelAvl.remove cmpKey (t, k)

  fun goRangePairs (t : gen_ov_avl, isSingleKey : bool,
                    loOpt : dyn_val option, hiOpt : dyn_val option,
                    inclusiveLo : bool, inclusiveHi : bool) : (key * row option) list =
    let val (emptyRange, preds) = genRangeBounds (isSingleKey, loOpt, hiOpt, inclusiveLo, inclusiveHi)
    in
      if emptyRange then []
      else RelAvl.foldrRange preds (fn (k, v, acc) => (k, v) :: acc) [] t
    end

  fun mergeGenRange (bs : (key * row) list, ovs : (key * row option) list) : row list =
    case (bs, ovs) of
      ([], _) =>
        List.foldr (fn ((_, SOME r), acc) => r :: acc | ((_, NONE), acc) => acc) [] ovs
    | (_, []) => List.map #2 bs
    | ((bk, br) :: bs', (ok, ov) :: ovs') =>
        (case cmpKey (bk, ok) of
           LESS => br :: mergeGenRange (bs', ovs)
         | GREATER =>
             (case ov of
                SOME r => r :: mergeGenRange (bs, ovs')
              | NONE => mergeGenRange (bs, ovs'))
         | EQUAL =>
             (case ov of
                SOME r => r :: mergeGenRange (bs', ovs')
              | NONE => mergeGenRange (bs', ovs')))

  fun compactGenAvls (base : gen_avl, ov : gen_ov_avl, outSize : int, dummy : row) : gen_avl =
    if outSize = 0 then RelAvl.empty
    else
      let
        val dummyKey = Vector.fromList ([] : dyn_val list)
        val arr = Array.array (outSize, (dummyKey, dummy))
        val bs = RelAvl.toAscList base
        val ovs = RelAvl.toAscList ov
        val idxRef = ref 0
        fun emit (k, r) =
          let val i = !idxRef
          in Array.update (arr, i, (k, r)); idxRef := i + 1 end
        fun loop (bList, oList) =
          case (bList, oList) of
            ([], _) =>
              List.app (fn (ok, SOME r) => emit (ok, r) | (_, NONE) => ()) oList
          | (_, []) =>
              List.app emit bList
          | ((bk, br) :: bs', (ok, ovOpt) :: ovs') =>
              (case cmpKey (bk, ok) of
                 LESS => (emit (bk, br); loop (bs', oList))
               | GREATER => (case ovOpt of SOME r => emit (ok, r) | NONE => (); loop (bList, ovs'))
               | EQUAL => (case ovOpt of SOME r => emit (ok, r) | NONE => (); loop (bs', ovs')))
        val () = loop (bs, ovs)
      in
        RelAvl.fromSortedArray (arr, 0, !idxRef)
      end

  (* ---- Key & Row Validation Helpers ---- *)

  fun checkNanKeyVal (meta : table_meta, colNm : string, dv : dyn_val) : unit =
    if #rejectNaN meta andalso isNanDynVal dv then
      raise Rel.NaNKey ("NaN key encountered in column '" ^ colNm ^ "' with rejectNaN=true")
    else ()

  fun cellsToRowSlow (meta : table_meta, cells : cell list) : row =
    let
      val nc = #ncols meta
      val vals = Array.array (nc, DVNull)
      val seen = Array.array (nc, false)
      val pids = #colPrismIds meta
      val kinds = #colKinds meta
      fun fill [] = ()
        | fill (Cell {name, prismId, kind, value} :: rest) =
            let
              val idx = findColIdx (meta, name)
            in
              if prismId <> Vector.sub (pids, idx) then
                raise RelCol.TypeMismatch
                  ("TypeMismatch: column '" ^ name ^ "' expected ("
                   ^ RelCol.kindToString (Vector.sub (kinds, idx))
                   ^ "), got (" ^ RelCol.kindToString kind ^ ")")
              else if Array.sub (seen, idx) then
                raise Rel.SchemaError ("Duplicate column '" ^ name ^ "' in cell list")
              else
                (Array.update (seen, idx, true);
                 Array.update (vals, idx, value);
                 fill rest)
            end
      val () = fill cells
      val kIdxs = #keyIdxs meta
      val kNames = #keyNames meta
      val nk = Vector.length kIdxs
      fun checkKeys i =
        if i >= nk then ()
        else
          let val idx = Vector.sub (kIdxs, i)
          in
            if not (Array.sub (seen, idx)) then
              raise Rel.ColumnNotFound ("Missing primary key column '" ^ Vector.sub (kNames, i) ^ "'")
            else
              (checkNanKeyVal (meta, Vector.sub (kNames, i), Array.sub (vals, idx));
               checkKeys (i + 1))
          end
      val () = checkKeys 0
    in
      Row (meta, Array.vector vals)
    end

  fun cellsToRow (meta : table_meta, cells : cell list) : row =
    case (#ncols meta, cells) of
      (2, [Cell {name=n0, prismId=p0, value=v0, ...},
           Cell {name=n1, prismId=p1, value=v1, ...}]) =>
        let
          val names = #colNames meta
          val pids = #colPrismIds meta
          val cn0 = Vector.sub (names, 0)
          val cn1 = Vector.sub (names, 1)
        in
          if n0 = cn0 andalso n1 = cn1
             andalso p0 = Vector.sub (pids, 0) andalso p1 = Vector.sub (pids, 1) then
            let
              val () =
                if #rejectNaN meta then
                  let val kIdxs = #keyIdxs meta
                  in
                    case Vector.length kIdxs of
                      1 =>
                        let val ki = Vector.sub (kIdxs, 0)
                        in checkNanKeyVal (meta, Vector.sub (#keyNames meta, 0), if ki = 0 then v0 else v1) end
                    | 2 => (checkNanKeyVal (meta, cn0, v0); checkNanKeyVal (meta, cn1, v1))
                    | _ => ()
                  end
                else ()
            in
              Row (meta, Vector.fromList [v0, v1])
            end
          else
            cellsToRowSlow (meta, cells)
        end
    | (3, [Cell {name=n0, prismId=p0, value=v0, ...},
           Cell {name=n1, prismId=p1, value=v1, ...},
           Cell {name=n2, prismId=p2, value=v2, ...}]) =>
        let
          val names = #colNames meta
          val pids = #colPrismIds meta
        in
          if n0 = Vector.sub (names, 0) andalso n1 = Vector.sub (names, 1) andalso n2 = Vector.sub (names, 2)
             andalso p0 = Vector.sub (pids, 0) andalso p1 = Vector.sub (pids, 1) andalso p2 = Vector.sub (pids, 2) then
            let
              val () =
                if #rejectNaN meta then
                  let
                    val kIdxs = #keyIdxs meta
                    val kNames = #keyNames meta
                    val nk = Vector.length kIdxs
                    fun chk i =
                      if i >= nk then ()
                      else
                        let
                          val ki = Vector.sub (kIdxs, i)
                          val v = if ki = 0 then v0 else if ki = 1 then v1 else v2
                        in
                          checkNanKeyVal (meta, Vector.sub (kNames, i), v);
                          chk (i + 1)
                        end
                  in
                    chk 0
                  end
                else ()
            in
              Row (meta, Vector.fromList [v0, v1, v2])
            end
          else
            cellsToRowSlow (meta, cells)
        end
    | _ => cellsToRowSlow (meta, cells)

  fun cellsToKey (meta : table_meta, cells : cell list) : key =
    let
      val kIdxs = #keyIdxs meta
      val kNames = #keyNames meta
      val kPids = #keyPrismIds meta
      val nk = Vector.length kIdxs
      val vals = Array.array (nk, DVNull)
      val seen = Array.array (nk, false)
      fun findKeyPos (nm : string, i : int) : int =
        if i >= nk then
          let val _ = findColIdx (meta, nm)
          in raise Rel.SchemaError ("Column '" ^ nm ^ "' is not part of the primary key") end
        else if Vector.sub (kNames, i) = nm then i
        else findKeyPos (nm, i + 1)
      fun fill [] = ()
        | fill (Cell {name, prismId, kind, value} :: rest) =
            let
              val ki = findKeyPos (name, 0)
            in
              if prismId <> Vector.sub (kPids, ki) then
                raise RelCol.TypeMismatch
                  ("TypeMismatch: key column '" ^ name ^ "' expected ("
                   ^ RelCol.kindToString (Vector.sub (#colKinds meta, Vector.sub (kIdxs, ki)))
                   ^ "), got (" ^ RelCol.kindToString kind ^ ")")
              else if Array.sub (seen, ki) then
                raise Rel.SchemaError ("Duplicate key column '" ^ name ^ "' in cell list")
              else
                (checkNanKeyVal (meta, name, value);
                 Array.update (seen, ki, true);
                 Array.update (vals, ki, value);
                 fill rest)
            end
      val () = fill cells
      fun checkAll i =
        if i >= nk then ()
        else if not (Array.sub (seen, i)) then
          raise Rel.ColumnNotFound ("Missing primary key column '" ^ Vector.sub (kNames, i) ^ "'")
        else checkAll (i + 1)
      val () = checkAll 0
    in
      Array.vector vals
    end

  fun validateSingleKeyCol (meta : table_meta, c : 'k RelCol.col) : int =
    let
      val kIdxs = #keyIdxs meta
      val nk = Vector.length kIdxs
      val nm = RelCol.name c
    in
      if nk <> 1 then
        raise Rel.SchemaError "Single-column key probe requires a 1-column primary key"
      else
        let
          val idx = findColIdx (meta, nm)
          val kIdx = Vector.sub (kIdxs, 0)
        in
          if idx <> kIdx then
            raise Rel.SchemaError ("Column '" ^ nm ^ "' is not the primary key '" ^ Vector.sub (#keyNames meta, 0) ^ "'")
          else if RelCol.prismId c <> Vector.sub (#keyPrismIds meta, 0) then
            raise RelCol.TypeMismatch
              ("TypeMismatch: key column '" ^ nm ^ "' expected ("
               ^ RelCol.kindToString (Vector.sub (#colKinds meta, kIdx))
               ^ "), got (" ^ RelCol.kindToString (RelCol.kind c) ^ ")")
          else
            kIdx
        end
    end

  fun validateRangeKeyCol (meta : table_meta, c : 'k RelCol.col) : int =
    let
      val kIdxs = #keyIdxs meta
      val nk = Vector.length kIdxs
      val nm = RelCol.name c
    in
      if nk = 0 then
        raise Rel.SchemaError "rangeLookup: table has no primary key"
      else
        let
          val idx = findColIdx (meta, nm)
          val kIdx = Vector.sub (kIdxs, 0)
        in
          if idx <> kIdx then
            raise Rel.SchemaError ("rangeLookup: column '" ^ nm ^ "' is not the leading primary key '" ^ Vector.sub (#keyNames meta, 0) ^ "'")
          else if RelCol.prismId c <> Vector.sub (#keyPrismIds meta, 0) then
            raise RelCol.TypeMismatch
              ("TypeMismatch: key column '" ^ nm ^ "' expected ("
               ^ RelCol.kindToString (Vector.sub (#colKinds meta, kIdx))
               ^ "), got (" ^ RelCol.kindToString (RelCol.kind c) ^ ")")
          else
            kIdx
        end
    end

  (* ---- Core Table Mutation Helpers ---- *)

  fun insertRowWithOp (tbl as Table t : t, newRow : row, opKind : insert_op) : t =
    let
      val meta = #meta t
    in
      case #keyKind meta of
        KeyInt kIdx =>
          (case rowDynAt (newRow, kIdx) of
             DVInt k =>
               let val h = hashInt k
               in
                 case ihMutate (#intHamt t, k, h, newRow, opKind, 0w0) of
                   MUnchanged => tbl
                 | MInserted hamt' =>
                     let
                       val newSize = #size t + 1
                       val (ov', d) = ioInsert (#intOverlay t, k, SOME newRow)
                       val ovCount' = #intOvCount t + d
                       val (base', finalOv, finalOvCount) =
                         if RelAvl.isEmpty (#intBase t) then (RelAvl.empty, ov', ovCount')
                         else
                           let val base = #intBase t
                           in
                             if ovCount' > 4096 andalso ovCount' * 2 > newSize then
                               (compactIntAvls (base, ov', newSize, newRow), RelAvl.empty, 0)
                             else
                               (base, ov', ovCount')
                           end
                     in
                       Table {
                         meta = meta,
                         size = newSize,
                         intHamt = hamt',
                         intBase = base',
                         intOverlay = finalOv,
                         intOvCount = finalOvCount,
                         intNullRow = #intNullRow t,
                         genHamt = #genHamt t,
                         genBase = #genBase t,
                         genOverlay = #genOverlay t,
                         genOvCount = #genOvCount t
                       }
                     end
                 | MReplaced (hamt', storedRow) =>
                     let
                       val newSize = #size t
                       val (ov', d) = ioInsert (#intOverlay t, k, SOME storedRow)
                       val ovCount' = #intOvCount t + d
                       val (base', finalOv, finalOvCount) =
                         if RelAvl.isEmpty (#intBase t) then (RelAvl.empty, ov', ovCount')
                         else
                           let val base = #intBase t
                           in
                             if ovCount' > 4096 andalso ovCount' * 2 > newSize then
                               (compactIntAvls (base, ov', newSize, storedRow), RelAvl.empty, 0)
                             else
                               (base, ov', ovCount')
                           end
                     in
                       Table {
                         meta = meta,
                         size = newSize,
                         intHamt = hamt',
                         intBase = base',
                         intOverlay = finalOv,
                         intOvCount = finalOvCount,
                         intNullRow = #intNullRow t,
                         genHamt = #genHamt t,
                         genBase = #genBase t,
                         genOverlay = #genOverlay t,
                         genOvCount = #genOvCount t
                       }
                     end
               end
           | DVNull =>
               (case #intNullRow t of
                  NONE =>
                    Table {
                      meta = meta,
                      size = #size t + 1,
                      intHamt = #intHamt t,
                      intBase = #intBase t,
                      intOverlay = #intOverlay t,
                      intOvCount = #intOvCount t,
                      intNullRow = SOME newRow,
                      genHamt = #genHamt t,
                      genBase = #genBase t,
                      genOverlay = #genOverlay t,
                      genOvCount = #genOvCount t
                    }
                | SOME oldR =>
                    (case opKind of
                       OpInsert =>
                         if rowsEqual (oldR, newRow) then tbl
                         else raise Rel.KeyConflict "KeyConflict: duplicate NULL primary key with different payload"
                     | OpUpsert =>
                         Table {
                           meta = meta,
                           size = #size t,
                           intHamt = #intHamt t,
                           intBase = #intBase t,
                           intOverlay = #intOverlay t,
                           intOvCount = #intOvCount t,
                           intNullRow = SOME newRow,
                           genHamt = #genHamt t,
                           genBase = #genBase t,
                           genOverlay = #genOverlay t,
                           genOvCount = #genOvCount t
                         }
                     | OpInsertWith mergeFn =>
                         let val merged = mergeFn (oldR, newRow)
                         in
                           Table {
                             meta = meta,
                             size = #size t,
                             intHamt = #intHamt t,
                             intBase = #intBase t,
                             intOverlay = #intOverlay t,
                             intOvCount = #intOvCount t,
                             intNullRow = SOME merged,
                             genHamt = #genHamt t,
                             genBase = #genBase t,
                             genOverlay = #genOverlay t,
                             genOvCount = #genOvCount t
                           }
                         end))
           | _ => raise RelCol.TypeMismatch "insert: expected int key")
      | KeyGeneric =>
          let
            val k = extractKeyFromRow (meta, newRow)
            val h = hashKey k
          in
            case ghMutate (#genHamt t, k, h, newRow, opKind, 0w0) of
              MUnchanged => tbl
            | MInserted hamt' =>
                let
                  val newSize = #size t + 1
                  val (ov', d) = goInsert (#genOverlay t, k, SOME newRow)
                  val ovCount' = #genOvCount t + d
                  val (base', finalOv, finalOvCount) =
                    if RelAvl.isEmpty (#genBase t) then (RelAvl.empty, ov', ovCount')
                    else
                      let val base = #genBase t
                      in
                        if ovCount' > 4096 andalso ovCount' * 2 > newSize then
                          (compactGenAvls (base, ov', newSize, newRow), RelAvl.empty, 0)
                        else
                          (base, ov', ovCount')
                      end
                in
                  Table {
                    meta = meta,
                    size = newSize,
                    intHamt = #intHamt t,
                    intBase = #intBase t,
                    intOverlay = #intOverlay t,
                    intOvCount = #intOvCount t,
                    intNullRow = #intNullRow t,
                    genHamt = hamt',
                    genBase = base',
                    genOverlay = finalOv,
                    genOvCount = finalOvCount
                  }
                end
            | MReplaced (hamt', storedRow) =>
                let
                  val newSize = #size t
                  val (ov', d) = goInsert (#genOverlay t, k, SOME storedRow)
                  val ovCount' = #genOvCount t + d
                  val (base', finalOv, finalOvCount) =
                    if RelAvl.isEmpty (#genBase t) then (RelAvl.empty, ov', ovCount')
                    else
                      let val base = #genBase t
                      in
                        if ovCount' > 4096 andalso ovCount' * 2 > newSize then
                          (compactGenAvls (base, ov', newSize, storedRow), RelAvl.empty, 0)
                        else
                          (base, ov', ovCount')
                      end
                in
                  Table {
                    meta = meta,
                    size = newSize,
                    intHamt = #intHamt t,
                    intBase = #intBase t,
                    intOverlay = #intOverlay t,
                    intOvCount = #intOvCount t,
                    intNullRow = #intNullRow t,
                    genHamt = hamt',
                    genBase = base',
                    genOverlay = finalOv,
                    genOvCount = finalOvCount
                  }
                end
          end
    end

  (* ---- Public Table Construction & Conversion ---- *)

  fun makeMeta {colNames, colKinds, colPrismIds, colAnys, colTemplates,
                keyCols : RelCol.any_col list, fds : FdSet.t, rejectNaN : bool} : table_meta =
    let
      val nc = Vector.length colNames
      val colMap = StringTable.new (nc * 2 + 4)
      val () =
        Vector.appi (fn (i, nm) =>
          if StringTable.member (colMap, nm) then
            raise Rel.SchemaError ("RelOltp: duplicate column name '" ^ nm ^ "'")
          else StringTable.insert (colMap, nm, i)) colNames
      val keySeen = StringTable.new (List.length keyCols * 2 + 4)
      val keyPairs =
        List.map (fn kc =>
          let
            val nm = RelCol.anyName kc
            val () =
              if StringTable.member (keySeen, nm) then
                raise Rel.SchemaError ("RelOltp: duplicate key column '" ^ nm ^ "'")
              else StringTable.insert (keySeen, nm, ())
            val idx =
              case StringTable.find (colMap, nm) of
                SOME i => i
              | NONE => raise Rel.ColumnNotFound ("RelOltp: key column '" ^ nm ^ "' not found")
            val pid = Vector.sub (colPrismIds, idx)
          in
            if RelCol.anyPrismId kc <> pid then
              raise RelCol.TypeMismatch
                ("RelOltp: key column '" ^ nm ^ "' type mismatch")
            else
              (idx, nm, pid)
          end) keyCols
      val keyIdxs = Vector.fromList (List.map #1 keyPairs)
      val keyNames = Vector.fromList (List.map #2 keyPairs)
      val keyPrismIds = Vector.fromList (List.map #3 keyPairs)
      val keyKind =
        case keyPairs of
          [(idx, _, ~1)] => KeyInt idx
        | _ => KeyGeneric
      val universe = FdSet.setFromList (Vector.foldr (op ::) [] colNames)
      val combinedFds =
        if List.null keyCols then fds
        else
          let
            val keySet = FdSet.setFromList (List.map RelCol.anyName keyCols)
            val keyFds = FdSet.fromKeys {universe = universe, keys = [keySet]}
          in
            FdSet.fromList (FdSet.toList fds @ FdSet.toList keyFds)
          end
    in
      {
        colNames = colNames,
        colKinds = colKinds,
        colPrismIds = colPrismIds,
        colAnys = colAnys,
        colTemplates = colTemplates,
        colMap = colMap,
        ncols = nc,
        keyIdxs = keyIdxs,
        keyNames = keyNames,
        keyPrismIds = keyPrismIds,
        keyKind = keyKind,
        fds = combinedFds,
        rejectNaN = rejectNaN
      }
    end

  fun empty {cols : RelCol.any_col list, keyCols : RelCol.any_col list,
             fds : FdSet.t, rejectNaN : bool} : t =
    let
      val meta = makeMeta {
        colNames = Vector.fromList (List.map RelCol.anyName cols),
        colKinds = Vector.fromList (List.map RelCol.anyKind cols),
        colPrismIds = Vector.fromList (List.map RelCol.anyPrismId cols),
        colAnys = Vector.fromList (List.map SOME cols),
        colTemplates = Vector.tabulate (List.length cols, fn _ => NONE),
        keyCols = keyCols,
        fds = fds,
        rejectNaN = rejectNaN
      }
    in
      Table {
        meta = meta,
        size = 0,
        intHamt = IHEmpty,
        intBase = RelAvl.empty,
        intOverlay = RelAvl.empty,
        intOvCount = 0,
        intNullRow = NONE,
        genHamt = GHEmpty,
        genBase = RelAvl.empty,
        genOverlay = RelAvl.empty,
        genOvCount = 0
      }
    end

  fun builtinAnyCol (nm : string, k : RelCol.col_kind) : RelCol.any_col option =
    case k of
      RelCol.KInt => SOME (RelCol.any (RelCol.int nm))
    | RelCol.KInt64 => SOME (RelCol.any (RelCol.int64 nm))
    | RelCol.KReal => SOME (RelCol.any (RelCol.real nm))
    | RelCol.KBool => SOME (RelCol.any (RelCol.bool nm))
    | RelCol.KString => SOME (RelCol.any (RelCol.string nm))
    | RelCol.KDate => SOME (RelCol.any (RelCol.date nm))
    | RelCol.KInstant => SOME (RelCol.any (RelCol.instant nm))
    | RelCol.KRational => SOME (RelCol.any (RelCol.rational nm))
    | _ => NONE

  fun fromRel (keyCols : RelCol.any_col list) (r : Rel.t) : t =
    let
      val cols = RelInternal.columnsOf r
      val nr = Rel.nrows r
      val rej = RelInternal.rejectNaNOf r
      val rFds = RelInternal.fdsOf r
      val meta = makeMeta {
        colNames = Vector.fromList (List.map RelCol.dataName cols),
        colKinds = Vector.fromList (List.map RelCol.dataKind cols),
        colPrismIds = Vector.fromList (List.map RelColInternal.dataPrismId cols),
        colAnys = Vector.fromList (List.map (fn d => builtinAnyCol (RelCol.dataName d, RelCol.dataKind d)) cols),
        colTemplates = Vector.fromList (List.map (fn d => SOME (RelColInternal.makeAllNullLike (d, RelCol.dataName d, 0))) cols),
        keyCols = keyCols,
        fds = rFds,
        rejectNaN = rej
      }
      val colVec = Vector.fromList cols
      val () =
        if rej then
          Vector.appi (fn (ki, idx) =>
            let val d = Vector.sub (colVec, idx)
            in
              if RelColInternal.hasNan d then
                raise Rel.NaNKey ("NaN key encountered in column '" ^ Vector.sub (#keyNames meta, ki) ^ "' with rejectNaN=true")
              else ()
            end) (#keyIdxs meta)
        else ()
      val initTbl = Table {
        meta = meta,
        size = 0,
        intHamt = IHEmpty,
        intBase = RelAvl.empty,
        intOverlay = RelAvl.empty,
        intOvCount = 0,
        intNullRow = NONE,
        genHamt = GHEmpty,
        genBase = RelAvl.empty,
        genOverlay = RelAvl.empty,
        genOvCount = 0
      }
    in
      if nr = 0 then initTbl
      else
        case #keyKind meta of
          KeyInt kIdx =>
            let
              val kCol = Vector.sub (colVec, kIdx)
              val dummyRow = SliceRow (meta, colVec, 0)
              val pairs = Array.array (nr, (0, dummyRow))
              val mRef = ref 0
              val nullRowRef = ref (NONE : row option)
              val keyHasNull = RelCol.nullCount kCol > 0
              val intVecOpt =
                case #repr (RelColInternal.inspect kCol) of
                  RelColInternal.RInt v => SOME v
                | _ => NONE
              fun loop (i, hamt) =
                if i >= nr then hamt
                else
                  let val row = SliceRow (meta, colVec, i)
                  in
                    if keyHasNull andalso RelCol.isNullAt (kCol, i) then
                      (case !nullRowRef of
                         NONE => (nullRowRef := SOME row; loop (i + 1, hamt))
                       | SOME oldR =>
                           if rowsEqual (oldR, row) then loop (i + 1, hamt)
                           else raise Rel.KeyConflict "KeyConflict: duplicate NULL primary key with different payload")
                    else
                      let
                        val k =
                          case intVecOpt of
                            SOME v => Vector.sub (v, i)
                          | NONE =>
                              (case extractColAt (kCol, i) of
                                 DVInt x => x
                               | _ => raise RelCol.TypeMismatch "fromRel: expected int key")
                      in
                        case ihMutate (hamt, k, hashInt k, row, OpInsert, 0w0) of
                          MUnchanged => loop (i + 1, hamt)
                        | MInserted hamt' =>
                            let val m = !mRef
                            in Array.update (pairs, m, (k, row)); mRef := m + 1; loop (i + 1, hamt') end
                        | MReplaced _ => loop (i + 1, hamt)
                      end
                  end
              val hamt = loop (0, IHEmpty)
              val m = !mRef
              fun isSorted i =
                if i >= m then true
                else if #1 (Array.sub (pairs, i - 1)) <= #1 (Array.sub (pairs, i)) then isSorted (i + 1)
                else false
              val () =
                if m > 1 andalso not (isSorted 1) then
                  ArraySort.sortSlice (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) (pairs, 0, m)
                else ()
              val avl = RelAvl.fromSortedArray (pairs, 0, m)
              val totalSize = m + (case !nullRowRef of SOME _ => 1 | NONE => 0)
            in
              Table {
                meta = meta,
                size = totalSize,
                intHamt = hamt,
                intBase = avl,
                intOverlay = RelAvl.empty,
                intOvCount = 0,
                intNullRow = !nullRowRef,
                genHamt = GHEmpty,
                genBase = RelAvl.empty,
                genOverlay = RelAvl.empty,
                genOvCount = 0
              }
            end
        | KeyGeneric =>
            let
              val dummyRow = SliceRow (meta, colVec, 0)
              val dummyKey = Vector.fromList ([] : dyn_val list)
              val pairs = Array.array (nr, (dummyKey, dummyRow))
              val mRef = ref 0
              fun loop (i, hamt) =
                if i >= nr then hamt
                else
                  let
                    val row = SliceRow (meta, colVec, i)
                    val k = extractKeyFromRow (meta, row)
                  in
                    case ghMutate (hamt, k, hashKey k, row, OpInsert, 0w0) of
                      MUnchanged => loop (i + 1, hamt)
                    | MInserted hamt' =>
                        let val m = !mRef
                        in Array.update (pairs, m, (k, row)); mRef := m + 1; loop (i + 1, hamt') end
                    | MReplaced _ => loop (i + 1, hamt)
                  end
              val hamt = loop (0, GHEmpty)
              val m = !mRef
              fun isSorted i =
                if i >= m then true
                else if cmpKey (#1 (Array.sub (pairs, i - 1)), #1 (Array.sub (pairs, i))) <> GREATER then isSorted (i + 1)
                else false
              val () =
                if m > 1 andalso not (isSorted 1) then
                  ArraySort.sortSlice (fn ((k1, _), (k2, _)) => cmpKey (k1, k2)) (pairs, 0, m)
                else ()
              val avl = RelAvl.fromSortedArray (pairs, 0, m)
            in
              Table {
                meta = meta,
                size = m,
                intHamt = IHEmpty,
                intBase = RelAvl.empty,
                intOverlay = RelAvl.empty,
                intOvCount = 0,
                intNullRow = NONE,
                genHamt = hamt,
                genBase = avl,
                genOverlay = RelAvl.empty,
                genOvCount = 0
              }
            end
    end

  fun makeEmptyColData (meta : table_meta, j : int, n : int) : RelCol.col_data =
    case Vector.sub (#colAnys meta, j) of
      SOME ac => RelColInternal.makeAllNull (ac, n)
    | NONE =>
        case Vector.sub (#colTemplates meta, j) of
          SOME tmpl => RelColInternal.makeAllNullLike (tmpl, Vector.sub (#colNames meta, j), n)
        | NONE => raise Rel.SchemaError ("RelOltp.toRel: missing template for column '" ^ Vector.sub (#colNames meta, j) ^ "'")

  fun toRel (Table t : t) : Rel.t =
    let
      val meta = #meta t
      val n = #size t
      val nc = #ncols meta
    in
      if n = 0 then
        RelInternal.fromMaterialized {
          cols = List.tabulate (nc, fn j => makeEmptyColData (meta, j, 0)),
          fds = #fds meta,
          rejectNaN = #rejectNaN meta,
          telemetry = RelPlanInternal.emptyTelemetry
        }
      else
        let
          val dummy = Row (meta, Vector.fromList [])
          val rowArr = Array.array (n, dummy)
          val pos = ref 0
          fun emitRow r =
            let val i = !pos
            in Array.update (rowArr, i, r); pos := i + 1 end
          val () =
            case #keyKind meta of
              KeyInt _ =>
                ((case #intNullRow t of SOME nr => emitRow nr | NONE => ());
                 if RelAvl.isEmpty (#intOverlay t) then
                   RelAvl.appInOrder (fn (_, r) => emitRow r) (#intBase t)
                 else if RelAvl.isEmpty (#intBase t) then
                   RelAvl.appInOrder (fn (_, SOME r) => emitRow r | (_, NONE) => ()) (#intOverlay t)
                 else
                   List.app emitRow
                     (mergeIntRange (RelAvl.toAscList (#intBase t),
                                     RelAvl.toAscList (#intOverlay t))))
            | KeyGeneric =>
                if RelAvl.isEmpty (#genOverlay t) then
                  RelAvl.appInOrder (fn (_, r) => emitRow r) (#genBase t)
                else if RelAvl.isEmpty (#genBase t) then
                  RelAvl.appInOrder (fn (_, SOME r) => emitRow r | (_, NONE) => ()) (#genOverlay t)
                else
                  List.app emitRow
                    (mergeGenRange (RelAvl.toAscList (#genBase t),
                                    RelAvl.toAscList (#genOverlay t)))

          val nBytes = (n + 7) div 8
          fun buildCol (j : int) : RelCol.col_data =
            let
              val nm = Vector.sub (#colNames meta, j)
              val kind = Vector.sub (#colKinds meta, j)
              fun valAt i = rowDynAt (Array.sub (rowArr, i), j)
              fun makeBmAndNullCount () =
                let
                  val bmArr = Word8Array.array (nBytes, 0w0)
                  val nulls = ref 0
                  fun go i =
                    if i >= n then ()
                    else
                      (case valAt i of
                         DVNull => nulls := !nulls + 1
                       | _ =>
                           let
                             val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                             val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                           in
                             Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                           end;
                       go (i + 1))
                  val () = go 0
                  val ncNull = !nulls
                in
                  if ncNull = 0 then (NONE, 0)
                  else (SOME (Word8Array.vector bmArr), ncNull)
                end
            in
              case kind of
                RelCol.KInt =>
                  let
                    val dataArr = Array.array (n, 0)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVInt x =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Array.update (dataArr, i, x);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromIntVecOpt (nm, Array.vector dataArr, bmOpt, nNull)
                  end
              | RelCol.KInt64 =>
                  let
                    val dataArr = Int64Array.array (n, 0 : Int64.int)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVInt64 x =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Int64Array.update (dataArr, i, x);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromInt64VecOpt (nm, Int64Array.vector dataArr, bmOpt, nNull)
                  end
              | RelCol.KReal =>
                  let
                    val dataArr = RealArray.array (n, 0.0)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVReal x =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               RealArray.update (dataArr, i, x);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromRealVecOpt (nm, RealArray.vector dataArr, bmOpt, nNull)
                  end
              | RelCol.KBool =>
                  let
                    val valArr = Word8Array.array (nBytes, 0w0)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVBool b =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask));
                               if b then Word8Array.update (valArr, bi, Word8.orb (Word8Array.sub (valArr, bi), mask))
                               else ()
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromBoolBytesOpt (nm, Word8Array.vector valArr, n, bmOpt, nNull)
                  end
              | RelCol.KString =>
                  let
                    val dataArr = Array.array (n, "")
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVString s =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Array.update (dataArr, i, s);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromStringVecOpt (nm, Array.vector dataArr, bmOpt, nNull)
                  end
              | RelCol.KDate =>
                  let
                    val dataArr = Array.array (n, 0)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVDate rd =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Array.update (dataArr, i, rd);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromDateVecOpt (nm, Array.vector dataArr, bmOpt, nNull)
                  end
              | RelCol.KInstant =>
                  let
                    val dataArr = Array.array (n, DateTime.unixEpochInstant)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVInstant inst =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Array.update (dataArr, i, inst);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromInstantVecOpt (nm, Array.vector dataArr, bmOpt, nNull)
                  end
              | RelCol.KRational =>
                  let
                    val dataArr = Array.array (n, Rational.zero)
                    val bmArr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun go i =
                      if i >= n then ()
                      else
                        (case valAt i of
                           DVRational q =>
                             let
                               val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                               val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                             in
                               Array.update (dataArr, i, q);
                               Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                             end
                         | _ => nulls := !nulls + 1;
                         go (i + 1))
                    val () = go 0
                    val nNull = !nulls
                    val bmOpt = if nNull = 0 then NONE else SOME (Word8Array.vector bmArr)
                  in
                    RelColInternal.fromRationalVecOpt (nm, Array.vector dataArr, bmOpt, nNull)
                  end
              | _ =>
                  let
                    val (_, nNull) = makeBmAndNullCount ()
                  in
                    if nNull = n then
                      makeEmptyColData (meta, j, n)
                    else
                      let
                        val null1 = makeEmptyColData (meta, j, 1)
                        fun gatherChunks (i, acc) =
                          if i < 0 then acc
                          else
                            let
                              val c1 =
                                case Array.sub (rowArr, i) of
                                  Row (_, vals) =>
                                    (case Vector.sub (vals, j) of DVCustom d1 => d1 | _ => null1)
                                | SliceRow (_, cv, rIdx) =>
                                    let val srcCol = Vector.sub (cv, j)
                                    in
                                      if RelCol.isNullAt (srcCol, rIdx) then null1
                                      else RelColInternal.slice (srcCol, rIdx, 1)
                                    end
                            in
                              gatherChunks (i - 1, c1 :: acc)
                            end
                      in
                        RelColInternal.concat (nm, gatherChunks (n - 1, []))
                      end
                  end
            end
        in
          RelInternal.fromMaterialized {
            cols = List.tabulate (nc, buildCol),
            fds = #fds meta,
            rejectNaN = #rejectNaN meta,
            telemetry = RelPlanInternal.emptyTelemetry
          }
        end
    end

  fun size (Table t : t) : int = #size t

  fun isEmpty (Table t : t) : bool = #size t = 0

  fun schema (Table t : t) : (string * RelCol.col_kind) list =
    let val meta = #meta t
    in
      List.tabulate (#ncols meta, fn i =>
        (Vector.sub (#colNames meta, i), Vector.sub (#colKinds meta, i)))
    end

  (* ---- Persistent O(log n) Point & Range Operations ---- *)

  fun lookupInt (k : int) (Table t : t) : row option =
    case #keyKind (#meta t) of
      KeyInt _ => ihLookup (#intHamt t, k, hashInt k, 0w0)
    | KeyGeneric =>
        let val kIdxs = #keyIdxs (#meta t)
        in
          if Vector.length kIdxs <> 1 then
            raise Rel.SchemaError "lookupInt: table does not have a single int primary key"
          else
            raise RelCol.TypeMismatch "lookupInt: primary key is not int"
        end

  fun lookup (c : 'k RelCol.col, k : 'k) (Table t : t) : row option =
    let
      val meta = #meta t
      val _ = validateSingleKeyCol (meta, c)
      val dv = valToDyn (c, k)
      val () = checkNanKeyVal (meta, RelCol.name c, dv)
    in
      case #keyKind meta of
        KeyInt _ =>
          (case dv of
             DVInt ki => ihLookup (#intHamt t, ki, hashInt ki, 0w0)
           | _ => NONE)
      | KeyGeneric =>
          let val key = Vector.fromList [dv]
          in ghLookup (#genHamt t, key, hashKey key, 0w0) end
    end

  fun lookupKey (cells : cell list) (Table t : t) : row option =
    let
      val meta = #meta t
      val k = cellsToKey (meta, cells)
    in
      case #keyKind meta of
        KeyInt _ =>
          (case Vector.sub (k, 0) of
             DVInt ki => ihLookup (#intHamt t, ki, hashInt ki, 0w0)
           | DVNull => #intNullRow t
           | _ => NONE)
      | KeyGeneric => ghLookup (#genHamt t, k, hashKey k, 0w0)
    end

  fun insert (cells : cell list) (tbl as Table t : t) : t =
    let val r = cellsToRow (#meta t, cells)
    in insertRowWithOp (tbl, r, OpInsert) end

  fun upsert (cells : cell list) (tbl as Table t : t) : t =
    let val r = cellsToRow (#meta t, cells)
    in insertRowWithOp (tbl, r, OpUpsert) end

  fun insertWith (merge : row * row -> cell list) (cells : cell list) (tbl as Table t : t) : t =
    let
      val meta = #meta t
      val r = cellsToRow (meta, cells)
      fun mergeRow (oldR, newR) =
        let val mergedR = cellsToRow (meta, merge (oldR, newR))
        in
          if rowsKeyEqual (meta, oldR, mergedR) then mergedR
          else raise Rel.KeyConflict "insertWith: merge function changed primary key"
        end
    in
      insertRowWithOp (tbl, r, OpInsertWith mergeRow)
    end

  fun deleteInt (k : int) (tbl as Table t : t) : t =
    let val meta = #meta t
    in
      case #keyKind meta of
        KeyInt _ =>
          (case ihDelete (#intHamt t, k, hashInt k, 0w0) of
             NONE => tbl
           | SOME hamt' =>
               let
                 val newSize = #size t - 1
                 val (base', ov', ovCount') =
                   if RelAvl.isEmpty (#intBase t) then
                     (RelAvl.empty, ioDelete (#intOverlay t, k), Int.max (0, #intOvCount t - 1))
                   else
                     let
                       val base = #intBase t
                       val (o1, d) = ioInsert (#intOverlay t, k, NONE)
                       val c1 = #intOvCount t + d
                     in
                       if c1 > 4096 andalso c1 * 2 > newSize then
                         let val dummy = Row (meta, Vector.fromList [])
                         in (compactIntAvls (base, o1, newSize, dummy), RelAvl.empty, 0) end
                       else
                         (base, o1, c1)
                     end
               in
                 Table {
                   meta = meta,
                   size = newSize,
                   intHamt = hamt',
                   intBase = base',
                   intOverlay = ov',
                   intOvCount = ovCount',
                   intNullRow = #intNullRow t,
                   genHamt = #genHamt t,
                   genBase = #genBase t,
                   genOverlay = #genOverlay t,
                   genOvCount = #genOvCount t
                 }
               end)
      | KeyGeneric =>
          if Vector.length (#keyIdxs meta) <> 1 then
            raise Rel.SchemaError "deleteInt: table does not have a single int primary key"
          else
            raise RelCol.TypeMismatch "deleteInt: primary key is not int"
    end

  fun deleteByKey (tbl as Table t : t, k : key) : t =
    let val meta = #meta t
    in
      case #keyKind meta of
        KeyInt _ =>
          (case Vector.sub (k, 0) of
             DVInt ki => deleteInt ki tbl
           | DVNull =>
               (case #intNullRow t of
                  NONE => tbl
                | SOME _ =>
                    Table {
                      meta = meta,
                      size = #size t - 1,
                      intHamt = #intHamt t,
                      intBase = #intBase t,
                      intOverlay = #intOverlay t,
                      intOvCount = #intOvCount t,
                      intNullRow = NONE,
                      genHamt = #genHamt t,
                      genBase = #genBase t,
                      genOverlay = #genOverlay t,
                      genOvCount = #genOvCount t
                    })
           | _ => tbl)
      | KeyGeneric =>
          (case ghDelete (#genHamt t, k, hashKey k, 0w0) of
             NONE => tbl
           | SOME hamt' =>
               let
                 val newSize = #size t - 1
                 val (base', ov', ovCount') =
                   if RelAvl.isEmpty (#genBase t) then
                     (RelAvl.empty, goDelete (#genOverlay t, k), Int.max (0, #genOvCount t - 1))
                   else
                     let
                       val base = #genBase t
                       val (o1, d) = goInsert (#genOverlay t, k, NONE)
                       val c1 = #genOvCount t + d
                     in
                       if c1 > 4096 andalso c1 * 2 > newSize then
                         let val dummy = Row (meta, Vector.fromList [])
                         in (compactGenAvls (base, o1, newSize, dummy), RelAvl.empty, 0) end
                       else
                         (base, o1, c1)
                     end
               in
                 Table {
                   meta = meta,
                   size = newSize,
                   intHamt = #intHamt t,
                   intBase = #intBase t,
                   intOverlay = #intOverlay t,
                   intOvCount = #intOvCount t,
                   intNullRow = #intNullRow t,
                   genHamt = hamt',
                   genBase = base',
                   genOverlay = ov',
                   genOvCount = ovCount'
                 }
               end)
    end

  fun delete (c : 'k RelCol.col, k : 'k) (tbl as Table t : t) : t =
    let
      val meta = #meta t
      val _ = validateSingleKeyCol (meta, c)
      val dv = valToDyn (c, k)
      val () = checkNanKeyVal (meta, RelCol.name c, dv)
    in
      case #keyKind meta of
        KeyInt _ =>
          (case dv of
             DVInt ki => deleteInt ki tbl
           | _ => tbl)
      | KeyGeneric => deleteByKey (tbl, Vector.fromList [dv])
    end

  fun deleteKey (cells : cell list) (tbl as Table t : t) : t =
    let val k = cellsToKey (#meta t, cells)
    in deleteByKey (tbl, k) end

  fun rangeLookup {col : 'k RelCol.col, lo : 'k option, hi : 'k option,
                   inclusiveLo : bool, inclusiveHi : bool} (Table t : t) : row list =
    let
      val meta = #meta t
      val _ = validateRangeKeyCol (meta, col)
      val nm = RelCol.name col
      val loDv = Option.map (fn v => let val dv = valToDyn (col, v) in checkNanKeyVal (meta, nm, dv); dv end) lo
      val hiDv = Option.map (fn v => let val dv = valToDyn (col, v) in checkNanKeyVal (meta, nm, dv); dv end) hi
    in
      case #keyKind meta of
        KeyInt _ =>
          let
            val loInt =
              case loDv of
                NONE => NONE
              | SOME (DVInt x) => SOME x
              | _ => NONE
            val hiInt =
              case hiDv of
                NONE => NONE
              | SOME (DVInt x) => SOME x
              | _ => NONE
          in
            if RelAvl.isEmpty (#intOverlay t) then
              iaRangeRows (#intBase t, loInt, hiInt, inclusiveLo, inclusiveHi)
            else if RelAvl.isEmpty (#intBase t) then
              ioRangeRows (#intOverlay t, loInt, hiInt, inclusiveLo, inclusiveHi)
            else
              mergeIntRange
                (iaRangePairs (#intBase t, loInt, hiInt, inclusiveLo, inclusiveHi),
                 ioRangePairs (#intOverlay t, loInt, hiInt, inclusiveLo, inclusiveHi))
          end
      | KeyGeneric =>
          let val isSingle = Vector.length (#keyIdxs meta) = 1
          in
            if RelAvl.isEmpty (#genOverlay t) then
              List.map #2 (gaRangePairs (#genBase t, isSingle, loDv, hiDv, inclusiveLo, inclusiveHi))
            else if RelAvl.isEmpty (#genBase t) then
              List.foldr (fn ((_, SOME r), acc) => r :: acc | ((_, NONE), acc) => acc) []
                (goRangePairs (#genOverlay t, isSingle, loDv, hiDv, inclusiveLo, inclusiveHi))
            else
              mergeGenRange
                (gaRangePairs (#genBase t, isSingle, loDv, hiDv, inclusiveLo, inclusiveHi),
                 goRangePairs (#genOverlay t, isSingle, loDv, hiDv, inclusiveLo, inclusiveHi))
          end
    end
end
