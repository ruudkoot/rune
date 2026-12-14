(* V8Col: Open extensible unboxed column store with generative 'a col witnesses,
   Word8Vector validity bitmaps, dictionary-encoded strings, exn-backed custom
   SML '97 ADT columns, and type-specialized bulk kernels for equijoin, groupBy,
   sort, distinct, and ordered range search (Pure SML '97, zero _prim). *)
structure V8Col =
struct
  exception ColumnNotFound of string
  exception TypeMismatch of string
  exception NullValue of string
  exception LengthMismatch of string
  exception SchemaError of string

  datatype col_kind =
      KInt
    | KInt64
    | KReal
    | KBool
    | KString
    | KDate
    | KCustom of string

  fun kindToString (k : col_kind) : string =
    case k of
      KInt => "int"
    | KInt64 => "int64"
    | KReal => "real"
    | KBool => "bool"
    | KString => "string"
    | KDate => "date"
    | KCustom s => s

  val prismInt : int = ~1
  val prismInt64 : int = ~2
  val prismReal : int = ~3
  val prismBool : int = ~4
  val prismString : int = ~5
  val prismDate : int = ~6

  val nextIdRef : int ref = ref 1
  fun freshId () : int =
    let val id = !nextIdRef
    in nextIdRef := id + 1; id end

  (* ---- Bitmap helpers (Arrow convention: 1 = valid, 0 = null) ---- *)

  fun bitSet (arr : Word8Array.array, i : int) : unit =
    let
      val byteIdx = Int.quot (i, 8)
      val bitMask = Word8.<< (0w1, Word.fromInt (Int.mod (i, 8)))
      val cur = Word8Array.sub (arr, byteIdx)
    in
      Word8Array.update (arr, byteIdx, Word8.orb (cur, bitMask))
    end

  fun bitGet (vec : Word8Vector.vector, i : int) : bool =
    let
      val byteIdx = Int.quot (i, 8)
      val bitMask = Word8.<< (0w1, Word.fromInt (Int.mod (i, 8)))
    in
      Word8.andb (Word8Vector.sub (vec, byteIdx), bitMask) <> 0w0
    end

  fun makeAllNullBitmap (n : int) : Word8Vector.vector option =
    if n <= 0 then NONE
    else SOME (Word8Vector.tabulate (Int.quot (n + 7, 8), fn _ => 0w0))

  fun buildBitmap (n : int, isValid : int -> bool) : Word8Vector.vector option =
    if n <= 0 then NONE
    else
      let
        val nBytes = Int.quot (n + 7, 8)
        val arr = Word8Array.array (nBytes, 0w0)
        val hasNull = ref false
        fun go i =
          if i >= n then ()
          else (
            if isValid i then bitSet (arr, i) else hasNull := true;
            go (i + 1)
          )
      in
        go 0;
        if !hasNull then SOME (Word8Array.vector arr) else NONE
      end

  fun buildBoolBits (n : int, getBool : int -> bool) : Word8Vector.vector =
    if n <= 0 then Word8Vector.fromList []
    else
      let
        val nBytes = Int.quot (n + 7, 8)
        val arr = Word8Array.array (nBytes, 0w0)
        fun go i =
          if i >= n then ()
          else (if getBool i then bitSet (arr, i) else (); go (i + 1))
      in
        go 0;
        Word8Array.vector arr
      end

  fun sliceBitmap (bmOpt : Word8Vector.vector option, start : int, len : int)
                  : Word8Vector.vector option =
    case bmOpt of
      NONE => NONE
    | SOME bm => buildBitmap (len, fn i => bitGet (bm, start + i))

  fun takeBitmap (bmOpt : Word8Vector.vector option, idxs : int vector)
                 : Word8Vector.vector option =
    case bmOpt of
      NONE => NONE
    | SOME bm => buildBitmap (Vector.length idxs, fn i => bitGet (bm, Vector.sub (idxs, i)))

  fun takeOptBitmap (bmOpt : Word8Vector.vector option, idxs : int option vector)
                    : Word8Vector.vector option =
    let
      val n = Vector.length idxs
    in
      case bmOpt of
        NONE =>
          buildBitmap (n, fn i => Option.isSome (Vector.sub (idxs, i)))
      | SOME bm =>
          buildBitmap (n, fn i =>
            case Vector.sub (idxs, i) of
              NONE => false
            | SOME j => bitGet (bm, j))
    end

  fun takeOptRawBitmap (bmOpt : Word8Vector.vector option, idxs : int vector)
                       : Word8Vector.vector option =
    let
      val n = Vector.length idxs
    in
      case bmOpt of
        NONE =>
          buildBitmap (n, fn i => Vector.sub (idxs, i) >= 0)
      | SOME bm =>
          buildBitmap (n, fn i =>
            let val j = Vector.sub (idxs, i)
            in j >= 0 andalso bitGet (bm, j) end)
    end

  fun concatBitmaps (chunks : (int * Word8Vector.vector option) list)
                    : Word8Vector.vector option =
    let
      val anyNull = List.exists (fn (_, bm) => Option.isSome bm) chunks
    in
      if not anyNull then NONE
      else
        let
          val total = List.foldl (fn ((len, _), acc) => acc + len) 0 chunks
        in
          if total <= 0 then NONE
          else
            let
              val nBytes = Int.quot (total + 7, 8)
              val arr = Word8Array.array (nBytes, 0w0)
              val hasNull = ref false
              fun fillChunk (_, []) = ()
                | fillChunk (offset, (len, bmOpt) :: rest) =
                    let
                      fun go i =
                        if i >= len then ()
                        else
                          let
                            val ok =
                              case bmOpt of
                                NONE => true
                              | SOME bm => bitGet (bm, i)
                          in
                            if ok then bitSet (arr, offset + i)
                            else hasNull := true;
                            go (i + 1)
                          end
                    in
                      go 0;
                      fillChunk (offset + len, rest)
                    end
            in
              fillChunk (0, chunks);
              if !hasNull then SOME (Word8Array.vector arr) else NONE
            end
        end
    end

  fun countValidBits (len : int, bmOpt : Word8Vector.vector option) : int =
    case bmOpt of
      NONE => len
    | SOME bm =>
        let
          fun go (i, acc) =
            if i >= len then acc
            else go (i + 1, if bitGet (bm, i) then acc + 1 else acc)
        in
          go (0, 0)
        end

  (* ---- Storage & Dictionary-Encoded Strings ---- *)

  datatype col_store =
      SInt of int vector
    | SInt64 of Int64Vector.vector
    | SReal of RealVector.vector
    | SBool of {len : int, bits : Word8Vector.vector}
    | SStr of string vector
    | SDictStr of {codes : int vector, dict : string vector}
    | SDate of int vector
    | SCustom of {
        prismId : int,
        len : int,
        isAllNull : bool,
        vecExn : exn,
        getBox : int -> exn,
        cmpAt : int * int -> order,
        cmpWithBox : exn * int -> order,
        cmpExn : exn * exn -> order,
        hashExn : exn -> word,
        showExn : exn -> string,
        hashAt : int -> word,
        showAt : int -> string,
        takeStore : int vector -> col_store,
        takeOptStore : int option vector -> col_store,
        takeOptRawStore : int vector -> col_store,
        sliceStore : int * int -> col_store,
        makeNullStore : int -> col_store,
        packExnStore : int * (int -> exn option) -> col_store * Word8Vector.vector option,
        concatStores : col_store list -> col_store
      }

  type col_data = {
    name : string,
    kind : col_kind,
    prismId : int,
    len : int,
    validity : Word8Vector.vector option,
    store : col_store
  }

  fun encodeStrings (n : int, isValid : int -> bool, getStr : int -> string) : col_store =
    if n <= 0 then SStr (Vector.fromList [])
    else
      let
        val tbl = StringIntern.create (Int.min (n, 256))
        val codesArr = Array.array (n, 0)
        val rawArr = Array.array (n, "")
        val maxDict = Int.max (64, Int.quot (n, 2))
        val overflowed = ref false
        fun go i =
          if i >= n then ()
          else if not (isValid i) then (
            Array.update (rawArr, i, "");
            Array.update (codesArr, i, 0);
            go (i + 1)
          ) else
            let
              val s = getStr i
            in
              Array.update (rawArr, i, s);
              if !overflowed then go (i + 1)
              else
                let
                  val code = StringIntern.intern (tbl, s)
                in
                  if StringIntern.count tbl > maxDict then (
                    overflowed := true;
                    go (i + 1)
                  ) else (
                    Array.update (codesArr, i, code);
                    go (i + 1)
                  )
                end
            end
      in
        go 0;
        if not (!overflowed) andalso (n >= 16 orelse StringIntern.count tbl * 2 <= n) then
          SDictStr {codes = Array.vector codesArr, dict = StringIntern.toVector tbl}
        else
          SStr (Array.vector rawArr)
      end

  fun strAtStore (store : col_store, i : int) : string =
    case store of
      SStr v => Vector.sub (v, i)
    | SDictStr {codes, dict} => Vector.sub (dict, Vector.sub (codes, i))
    | _ => raise TypeMismatch "expected string store"

  (* ---- Typed witness ('a col) and type-erased any_col ---- *)

  type 'a col = {
    id : int,
    prismId : int,
    name : string,
    kind : col_kind,
    ordHash : 'a OrdHash.t,
    packTabulateOpt : string -> int -> (int -> 'a option) -> col_data,
    unpackAt : col_data * int -> 'a,
    boxExn : 'a -> exn,
    unboxExn : exn -> 'a,
    makeEmpty : string -> col_data
  }

  type any_col = {
    id : int,
    prismId : int,
    name : string,
    kind : col_kind,
    ordHashExn : exn OrdHash.t,
    packOptExn : string -> int -> (int -> exn option) -> col_data,
    makeEmpty : string -> col_data
  }

  fun any (c : 'a col) : any_col =
    let
      val oh = #ordHash c
      val unbox = #unboxExn c
      val packOpt = #packTabulateOpt c
      val exnOh : exn OrdHash.t = {
        compare = fn (a, b) => #compare oh (unbox a, unbox b),
        hash = fn a => #hash oh (unbox a),
        show = fn a => #show oh (unbox a)
      }
      fun packExn nm n f =
        packOpt nm n (fn i => Option.map unbox (f i))
    in
      {id = #id c, prismId = #prismId c, name = #name c, kind = #kind c,
       ordHashExn = exnOh, packOptExn = packExn, makeEmpty = #makeEmpty c}
    end

  fun name (c : 'a col) : string = #name c
  fun anyName (c : any_col) : string = #name c
  fun kind (c : 'a col) : col_kind = #kind c
  fun anyKind (c : any_col) : col_kind = #kind c
  fun ordHash (c : 'a col) : 'a OrdHash.t = #ordHash c
  fun anyOrdHashExn (c : any_col) : exn OrdHash.t = #ordHashExn c
  fun anyPackOptExn (c : any_col) : string -> int -> (int -> exn option) -> col_data = #packOptExn c
  fun id (c : 'a col) : int = #id c
  fun anyId (c : any_col) : int = #id c
  fun prismId (c : 'a col) : int = #prismId c
  fun anyPrismId (c : any_col) : int = #prismId c

  fun rename (c : 'a col, newName : string) : 'a col =
    {id = freshId (),
     prismId = #prismId c,
     name = newName,
     kind = #kind c,
     ordHash = #ordHash c,
     packTabulateOpt = #packTabulateOpt c,
     unpackAt = #unpackAt c,
     boxExn = #boxExn c,
     unboxExn = #unboxExn c,
     makeEmpty = #makeEmpty c}

  fun renameAny (c : any_col, newName : string) : any_col =
    {id = freshId (),
     prismId = #prismId c,
     name = newName,
     kind = #kind c,
     ordHashExn = #ordHashExn c,
     packOptExn = #packOptExn c,
     makeEmpty = #makeEmpty c}

  fun boxExn (c : 'a col) (x : 'a) : exn = #boxExn c x
  fun unboxExn (c : 'a col) (e : exn) : 'a = #unboxExn c e

  (* ---- Built-in fast-path witnesses ---- *)

  exception BoxInt of int
  exception BoxInt64 of Int64.int
  exception BoxReal of real
  exception BoxBool of bool
  exception BoxStr of string
  exception BoxDate of CivilDate.t

  fun int (colName : string) : int col =
    let
      fun pack nm n f =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val arr = Array.array (n, 0)
            val bm = buildBitmap (n, fn i =>
              case f i of
                NONE => false
              | SOME x => (Array.update (arr, i, x); true))
          in
            {name = nm, kind = KInt, prismId = prismInt, len = n,
             validity = bm, store = SInt (Array.vector arr)}
          end
      fun unpack (cd : col_data, i : int) : int =
        case #store cd of
          SInt v => Vector.sub (v, i)
        | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not int (got " ^ kindToString (#kind cd) ^ ")")
    in
      {id = freshId (), prismId = prismInt, name = colName, kind = KInt,
       ordHash = OrdHash.int, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = BoxInt,
       unboxExn = fn BoxInt x => x | _ => raise TypeMismatch "expected int box",
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun int64 (colName : string) : Int64.int col =
    let
      val z : Int64.int = Int64.fromInt 0
      fun pack nm n f =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val arr = Int64Array.array (n, z)
            val bm = buildBitmap (n, fn i =>
              case f i of
                NONE => false
              | SOME x => (Int64Array.update (arr, i, x); true))
          in
            {name = nm, kind = KInt64, prismId = prismInt64, len = n,
             validity = bm, store = SInt64 (Int64Array.vector arr)}
          end
      fun unpack (cd : col_data, i : int) : Int64.int =
        case #store cd of
          SInt64 v => Int64Vector.sub (v, i)
        | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not int64 (got " ^ kindToString (#kind cd) ^ ")")
    in
      {id = freshId (), prismId = prismInt64, name = colName, kind = KInt64,
       ordHash = OrdHash.int64, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = BoxInt64,
       unboxExn = fn BoxInt64 x => x | _ => raise TypeMismatch "expected int64 box",
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun real (colName : string) : real col =
    let
      fun pack nm n f =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val arr = RealArray.array (n, 0.0)
            val bm = buildBitmap (n, fn i =>
              case f i of
                NONE => false
              | SOME x => (RealArray.update (arr, i, x); true))
          in
            {name = nm, kind = KReal, prismId = prismReal, len = n,
             validity = bm, store = SReal (RealArray.vector arr)}
          end
      fun unpack (cd : col_data, i : int) : real =
        case #store cd of
          SReal v => RealVector.sub (v, i)
        | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not real (got " ^ kindToString (#kind cd) ^ ")")
    in
      {id = freshId (), prismId = prismReal, name = colName, kind = KReal,
       ordHash = OrdHash.realTotal, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = BoxReal,
       unboxExn = fn BoxReal x => x | _ => raise TypeMismatch "expected real box",
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun bool (colName : string) : bool col =
    let
      fun pack nm n f =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val valArr = Array.array (n, false)
            val bm = buildBitmap (n, fn i =>
              case f i of
                NONE => false
              | SOME b => (Array.update (valArr, i, b); true))
            val bits = buildBoolBits (n, fn i => Array.sub (valArr, i))
          in
            {name = nm, kind = KBool, prismId = prismBool, len = n,
             validity = bm, store = SBool {len = n, bits = bits}}
          end
      fun unpack (cd : col_data, i : int) : bool =
        case #store cd of
          SBool {bits, ...} => bitGet (bits, i)
        | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not bool (got " ^ kindToString (#kind cd) ^ ")")
    in
      {id = freshId (), prismId = prismBool, name = colName, kind = KBool,
       ordHash = OrdHash.bool, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = BoxBool,
       unboxExn = fn BoxBool x => x | _ => raise TypeMismatch "expected bool box",
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun string (colName : string) : string col =
    let
      fun pack nm n f =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val tmp = Array.array (n, NONE)
            val bm = buildBitmap (n, fn i =>
              let val opt = f i
              in Array.update (tmp, i, opt); Option.isSome opt end)
            val store = encodeStrings (n,
              fn i => Option.isSome (Array.sub (tmp, i)),
              fn i => Option.valOf (Array.sub (tmp, i)))
          in
            {name = nm, kind = KString, prismId = prismString, len = n,
             validity = bm, store = store}
          end
      fun unpack (cd : col_data, i : int) : string =
        case #store cd of
          SStr v => Vector.sub (v, i)
        | SDictStr {codes, dict} => Vector.sub (dict, Vector.sub (codes, i))
        | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not string (got " ^ kindToString (#kind cd) ^ ")")
    in
      {id = freshId (), prismId = prismString, name = colName, kind = KString,
       ordHash = OrdHash.string, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = BoxStr,
       unboxExn = fn BoxStr x => x | _ => raise TypeMismatch "expected string box",
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun date (colName : string) : CivilDate.t col =
    let
      val epochRd = CivilDate.toRataDie CivilDate.unixEpoch
      fun pack nm n f =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val arr = Array.array (n, epochRd)
            val bm = buildBitmap (n, fn i =>
              case f i of
                NONE => false
              | SOME d => (Array.update (arr, i, CivilDate.toRataDie d); true))
          in
            {name = nm, kind = KDate, prismId = prismDate, len = n,
             validity = bm, store = SDate (Array.vector arr)}
          end
      fun unpack (cd : col_data, i : int) : CivilDate.t =
        case #store cd of
          SDate v => CivilDate.fromRataDie (Vector.sub (v, i))
        | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not date (got " ^ kindToString (#kind cd) ^ ")")
    in
      {id = freshId (), prismId = prismDate, name = colName, kind = KDate,
       ordHash = OrdHash.civilDate, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = BoxDate,
       unboxExn = fn BoxDate x => x | _ => raise TypeMismatch "expected date box",
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  (* ---- Open extensible generative exn-backed custom column witness ---- *)

  fun customTyped {name = colName : string, typeName : string, ordHash = oh : 'a OrdHash.t} : 'a col =
    let
      val myPrismId = freshId ()
      val myKind = KCustom typeName
      exception VecExn of 'a vector
      exception ValExn of 'a
      exception EmptyVec

      fun makeStoreFromVec (v : 'a vector) : col_store =
        let
          val n = Vector.length v
          fun packExnStoreImpl (n2 : int, f2 : int -> exn option) : col_store * Word8Vector.vector option =
            let
              val opts = Vector.tabulate (n2, fn i =>
                case f2 i of
                  NONE => NONE
                | SOME (ValExn x) => SOME x
                | SOME _ => raise TypeMismatch ("custom value prism mismatch for " ^ colName))
              val firstValid =
                let
                  fun find i =
                    if i >= n2 then NONE
                    else case Vector.sub (opts, i) of SOME x => SOME x | NONE => find (i + 1)
                in
                  find 0
                end
              val bm = buildBitmap (n2, fn i => Option.isSome (Vector.sub (opts, i)))
              val st =
                case firstValid of
                  NONE => mkAllNull n2
                | SOME dmy =>
                    makeStoreFromVec (Vector.tabulate (n2, fn i =>
                      case Vector.sub (opts, i) of SOME x => x | NONE => dmy))
            in
              (st, bm)
            end
          and mkAllNull k =
            SCustom {
              prismId = myPrismId,
              len = k,
              isAllNull = true,
              vecExn = EmptyVec,
              getBox = fn _ => raise NullValue colName,
              cmpAt = fn _ => EQUAL,
              cmpWithBox = fn _ => EQUAL,
              cmpExn = fn (a, b) =>
                (case (a, b) of
                   (ValExn x, ValExn y) => #compare oh (x, y)
                 | _ => raise TypeMismatch "custom value prism mismatch"),
              hashExn = fn ValExn x => #hash oh x | _ => raise TypeMismatch "custom value prism mismatch",
              showExn = fn ValExn x => #show oh x | _ => raise TypeMismatch "custom value prism mismatch",
              hashAt = fn _ => 0w0,
              showAt = fn _ => "NULL",
              takeStore = fn idxs => mkAllNull (Vector.length idxs),
              takeOptStore = fn idxs => mkAllNull (Vector.length idxs),
              takeOptRawStore = fn idxs => mkAllNull (Vector.length idxs),
              sliceStore = fn (_, slen) => mkAllNull slen,
              makeNullStore = fn k2 => mkAllNull k2,
              packExnStore = packExnStoreImpl,
              concatStores = fn stores =>
                let
                  fun findDummy [] = NONE
                    | findDummy (SCustom r :: rest) =
                        if #prismId r <> myPrismId then raise TypeMismatch "custom prism mismatch in concat"
                        else if #isAllNull r then findDummy rest
                        else (case #vecExn r of VecExn vv => if Vector.length vv > 0 then SOME (Vector.sub (vv, 0)) else findDummy rest | _ => findDummy rest)
                    | findDummy _ = raise TypeMismatch "custom concat mismatch"
                in
                  case findDummy stores of
                    NONE =>
                      let val total = List.foldl (fn (SCustom r, a) => a + #len r | (_, a) => a) 0 stores
                      in mkAllNull total end
                  | SOME dummy =>
                      let
                        fun vecOf (SCustom r) =
                              if #isAllNull r then Vector.tabulate (#len r, fn _ => dummy)
                              else (case #vecExn r of VecExn vv => vv | _ => raise TypeMismatch "custom vec mismatch")
                          | vecOf _ = raise TypeMismatch "custom concat mismatch"
                      in
                        makeStoreFromVec (Vector.concat (List.map vecOf stores))
                      end
                end
            }
          fun unwrapVec (st : col_store) : 'a vector =
            case st of
              SCustom r =>
                if #prismId r <> myPrismId then raise TypeMismatch "custom prism mismatch"
                else if #isAllNull r then Vector.fromList []
                else (case #vecExn r of VecExn vv => vv | _ => raise TypeMismatch "custom vec mismatch")
            | _ => raise TypeMismatch "custom store expected"
        in
          if n = 0 then mkAllNull 0
          else
            let
              val dummy = Vector.sub (v, 0)
            in
              SCustom {
                prismId = myPrismId,
                len = n,
                isAllNull = false,
                vecExn = VecExn v,
                getBox = fn i => ValExn (Vector.sub (v, i)),
                cmpAt = fn (i, j) => #compare oh (Vector.sub (v, i), Vector.sub (v, j)),
                cmpWithBox = fn (b, j) =>
                  (case b of
                     ValExn x => #compare oh (x, Vector.sub (v, j))
                   | _ => raise TypeMismatch "custom value prism mismatch"),
                cmpExn = fn (a, b) =>
                  (case (a, b) of
                     (ValExn x, ValExn y) => #compare oh (x, y)
                   | _ => raise TypeMismatch "custom value prism mismatch"),
                hashExn = fn ValExn x => #hash oh x | _ => raise TypeMismatch "custom value prism mismatch",
                showExn = fn ValExn x => #show oh x | _ => raise TypeMismatch "custom value prism mismatch",
                hashAt = fn i => #hash oh (Vector.sub (v, i)),
                showAt = fn i => #show oh (Vector.sub (v, i)),
                takeStore = fn idxs =>
                  makeStoreFromVec (Vector.tabulate (Vector.length idxs, fn k => Vector.sub (v, Vector.sub (idxs, k)))),
                takeOptStore = fn idxs =>
                  makeStoreFromVec (Vector.tabulate (Vector.length idxs, fn k =>
                    case Vector.sub (idxs, k) of
                      NONE => dummy
                    | SOME j => Vector.sub (v, j))),
                takeOptRawStore = fn idxs =>
                  makeStoreFromVec (Vector.tabulate (Vector.length idxs, fn k =>
                    let val j = Vector.sub (idxs, k)
                    in if j < 0 then dummy else Vector.sub (v, j) end)),
                sliceStore = fn (start, slen) =>
                  makeStoreFromVec (Vector.tabulate (slen, fn k => Vector.sub (v, start + k))),
                makeNullStore = fn k => mkAllNull k,
                packExnStore = packExnStoreImpl,
                concatStores = fn stores =>
                  let
                    fun vecOf (SCustom r) =
                          if #prismId r <> myPrismId then raise TypeMismatch "custom prism mismatch in concat"
                          else if #isAllNull r then Vector.tabulate (#len r, fn _ => dummy)
                          else unwrapVec (SCustom r)
                      | vecOf _ = raise TypeMismatch "custom concat mismatch"
                  in
                    makeStoreFromVec (Vector.concat (List.map vecOf stores))
                  end
              }
            end
        end

      fun pack (nm : string) (n : int) (f : int -> 'a option) : col_data =
        if n < 0 then raise LengthMismatch "negative column length"
        else
          let
            val opts = Vector.tabulate (n, f)
            val firstValid =
              let
                fun find i =
                  if i >= n then NONE
                  else case Vector.sub (opts, i) of SOME x => SOME x | NONE => find (i + 1)
              in
                find 0
              end
            val bm = buildBitmap (n, fn i => Option.isSome (Vector.sub (opts, i)))
            val store =
              case firstValid of
                NONE =>
                  let
                    val base = makeStoreFromVec (Vector.fromList [])
                  in
                    case base of
                      SCustom r => (#makeNullStore r) n
                    | _ => base
                  end
              | SOME dummy =>
                  let
                    val vec = Vector.tabulate (n, fn i =>
                      case Vector.sub (opts, i) of
                        SOME x => x
                      | NONE => dummy)
                  in
                    makeStoreFromVec vec
                  end
          in
            {name = nm, kind = myKind, prismId = myPrismId, len = n,
             validity = bm, store = store}
          end

      fun unpack (cd : col_data, i : int) : 'a =
        if #prismId cd <> myPrismId then
          raise TypeMismatch ("column '" ^ #name cd ^ "' witness mismatch (expected " ^ typeName ^ ", got " ^ kindToString (#kind cd) ^ ")")
        else
          case #store cd of
            SCustom r =>
              (case #getBox r i of
                 ValExn x => x
               | _ => raise TypeMismatch "custom value prism mismatch")
          | _ => raise TypeMismatch ("column '" ^ #name cd ^ "' is not custom")
    in
      {id = freshId (), prismId = myPrismId, name = colName, kind = myKind,
       ordHash = oh, packTabulateOpt = pack, unpackAt = unpack,
       boxExn = ValExn,
       unboxExn = fn ValExn x => x | _ => raise TypeMismatch ("expected custom box for " ^ colName),
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun custom {name = nm : string, ordHash = oh : 'a OrdHash.t} : 'a col =
    customTyped {name = nm, typeName = "custom", ordHash = oh}

  fun rational (colName : string) : Rational.t col =
    customTyped {name = colName, typeName = "rational", ordHash = OrdHash.rational}

  fun instant (colName : string) : DateTime.instant col =
    customTyped {name = colName, typeName = "instant", ordHash = OrdHash.instant}

  fun listOf (colName : string, elem : 'a col) : 'a list col =
    customTyped {
      name = colName,
      typeName = "list<" ^ kindToString (#kind elem) ^ ">",
      ordHash = OrdHash.list (#ordHash elem)
    }

  (* ---- Column construction and extraction ---- *)

  fun tabulate (c : 'a col) (n : int) (f : int -> 'a) : col_data =
    #packTabulateOpt c (#name c) n (fn i => SOME (f i))

  fun tabulateOpt (c : 'a col) (n : int) (f : int -> 'a option) : col_data =
    #packTabulateOpt c (#name c) n f

  fun fromVector (c : 'a col) (v : 'a vector) : col_data =
    tabulate c (Vector.length v) (fn i => Vector.sub (v, i))

  fun fromOptVector (c : 'a col) (v : 'a option vector) : col_data =
    tabulateOpt c (Vector.length v) (fn i => Vector.sub (v, i))

  fun fromList (c : 'a col) (xs : 'a list) : col_data =
    fromVector c (Vector.fromList xs)

  fun fromOptList (c : 'a col) (xs : 'a option list) : col_data =
    fromOptVector c (Vector.fromList xs)

  fun ofIntVector (nm : string) (v : int vector) : col_data =
    {name = nm, kind = KInt, prismId = prismInt, len = Vector.length v,
     validity = NONE, store = SInt v}

  fun ofInt64Vector (nm : string) (v : Int64Vector.vector) : col_data =
    {name = nm, kind = KInt64, prismId = prismInt64, len = Int64Vector.length v,
     validity = NONE, store = SInt64 v}

  fun ofRealVector (nm : string) (v : RealVector.vector) : col_data =
    {name = nm, kind = KReal, prismId = prismReal, len = RealVector.length v,
     validity = NONE, store = SReal v}

  fun ofDateVector (nm : string) (v : CivilDate.t vector) : col_data =
    {name = nm, kind = KDate, prismId = prismDate, len = Vector.length v,
     validity = NONE, store = SDate (Vector.map CivilDate.toRataDie v)}

  fun ofDateRataDieVector (nm : string) (v : int vector) : col_data =
    {name = nm, kind = KDate, prismId = prismDate, len = Vector.length v,
     validity = NONE, store = SDate v}

  fun ofBoolBits (nm : string) (n : int) (bits : Word8Vector.vector) : col_data =
    {name = nm, kind = KBool, prismId = prismBool, len = n,
     validity = NONE, store = SBool {len = n, bits = bits}}

  fun ofBoolVector (nm : string) (v : bool vector) : col_data =
    let val n = Vector.length v
    in ofBoolBits nm n (buildBoolBits (n, fn i => Vector.sub (v, i))) end

  fun ofStrVector (nm : string) (v : string vector) : col_data =
    let
      val n = Vector.length v
      val store = encodeStrings (n, fn _ => true, fn i => Vector.sub (v, i))
    in
      {name = nm, kind = KString, prismId = prismString, len = n,
       validity = NONE, store = store}
    end

  fun ofRawStrVector (nm : string) (v : string vector) : col_data =
    {name = nm, kind = KString, prismId = prismString, len = Vector.length v,
     validity = NONE, store = SStr v}

  fun emptyData (c : any_col) : col_data =
    #makeEmpty c (#name c)

  fun emptyOfKind (nm : string, k : col_kind) : col_data =
    case k of
      KInt => ofIntVector nm (Vector.fromList [])
    | KInt64 => ofInt64Vector nm (Int64Vector.fromList [])
    | KReal => ofRealVector nm (RealVector.fromList [])
    | KBool => ofBoolBits nm 0 (Word8Vector.fromList [])
    | KString => ofRawStrVector nm (Vector.fromList [])
    | KDate => ofDateRataDieVector nm (Vector.fromList [])
    | KCustom _ => ofRawStrVector nm (Vector.fromList [])

  fun makeConst (c : 'a col, v : 'a, n : int) : col_data =
    tabulate c n (fn _ => v)

  fun isNullAt (cd : col_data, i : int) : bool =
    if i < 0 orelse i >= #len cd then raise Subscript
    else
      case #validity cd of
        NONE => false
      | SOME bm => not (bitGet (bm, i))

  fun hasNulls (cd : col_data) : bool = Option.isSome (#validity cd)

  fun nullCount (cd : col_data) : int =
    #len cd - countValidBits (#len cd, #validity cd)

  fun get (c : 'a col) (cd : col_data, i : int) : 'a =
    if i < 0 orelse i >= #len cd then raise Subscript
    else if isNullAt (cd, i) then raise NullValue (#name cd)
    else #unpackAt c (cd, i)

  fun getOpt (c : 'a col) (cd : col_data, i : int) : 'a option =
    if i < 0 orelse i >= #len cd then raise Subscript
    else if isNullAt (cd, i) then NONE
    else SOME (#unpackAt c (cd, i))

  fun toOptVector (c : 'a col) (cd : col_data) : 'a option vector =
    Vector.tabulate (#len cd, fn i => getOpt c (cd, i))

  fun toVector (c : 'a col) (cd : col_data) : 'a vector =
    Vector.tabulate (#len cd, fn i => get c (cd, i))

  fun toOptList (c : 'a col) (cd : col_data) : 'a option list =
    List.tabulate (#len cd, fn i => getOpt c (cd, i))

  fun toList (c : 'a col) (cd : col_data) : 'a list =
    List.tabulate (#len cd, fn i => get c (cd, i))

  fun getRealVector (cd : col_data) : RealVector.vector option =
    if Option.isSome (#validity cd) then NONE
    else
      case #store cd of
        SReal rv => SOME rv
      | _ => NONE

  fun getIntVector (cd : col_data) : int vector option =
    if Option.isSome (#validity cd) then NONE
    else
      case #store cd of
        SInt iv => SOME iv
      | _ => NONE

  fun dataName (cd : col_data) : string = #name cd
  fun dataKind (cd : col_data) : col_kind = #kind cd
  fun dataPrismId (cd : col_data) : int = #prismId cd
  fun dataLen (cd : col_data) : int = #len cd
  fun dataStore (cd : col_data) : col_store = #store cd
  fun dataValidity (cd : col_data) : Word8Vector.vector option = #validity cd

  fun renameData (cd : col_data, newName : string) : col_data =
    {name = newName, kind = #kind cd, prismId = #prismId cd,
     len = #len cd, validity = #validity cd, store = #store cd}

  fun makeRawData (nm : string, kd : col_kind, pid : int, len : int,
                   valOpt : Word8Vector.vector option, store : col_store) : col_data =
    {name = nm, kind = kd, prismId = pid, len = len, validity = valOpt, store = store}

  (* ---- Unboxed element accessors ---- *)

  fun getIntAt (cd : col_data, i : int) : int =
    case #store cd of
      SInt v => Vector.sub (v, i)
    | _ => raise TypeMismatch ("expected int column, got " ^ #name cd)

  fun getInt64At (cd : col_data, i : int) : Int64.int =
    case #store cd of
      SInt64 v => Int64Vector.sub (v, i)
    | _ => raise TypeMismatch ("expected int64 column, got " ^ #name cd)

  fun getRealAt (cd : col_data, i : int) : real =
    case #store cd of
      SReal v => RealVector.sub (v, i)
    | _ => raise TypeMismatch ("expected real column, got " ^ #name cd)

  fun getBoolAt (cd : col_data, i : int) : bool =
    case #store cd of
      SBool {bits, ...} => bitGet (bits, i)
    | _ => raise TypeMismatch ("expected bool column, got " ^ #name cd)

  fun getStrAt (cd : col_data, i : int) : string =
    strAtStore (#store cd, i)

  fun getDateAt (cd : col_data, i : int) : CivilDate.t =
    case #store cd of
      SDate v => CivilDate.fromRataDie (Vector.sub (v, i))
    | _ => raise TypeMismatch ("expected date column, got " ^ #name cd)

  fun getRataDieAt (cd : col_data, i : int) : int =
    case #store cd of
      SDate v => Vector.sub (v, i)
    | _ => raise TypeMismatch ("expected date column, got " ^ #name cd)

  fun toRealOptAt (cd : col_data, i : int) : real option =
    if isNullAt (cd, i) then NONE
    else
      case #store cd of
        SReal v => SOME (RealVector.sub (v, i))
      | SInt v => SOME (Real.fromInt (Vector.sub (v, i)))
      | SInt64 v => SOME (Real.fromLargeInt (Int64.toLarge (Int64Vector.sub (v, i))))
      | SBool {bits, ...} => SOME (if bitGet (bits, i) then 1.0 else 0.0)
      | _ => NONE

  fun checkNotNaNAt (cd : col_data, i : int) : unit =
    if isNullAt (cd, i) then ()
    else
      case #store cd of
        SReal v =>
          if Real.isNan (RealVector.sub (v, i)) then raise OrdHash.NaNKey
          else ()
      | _ => ()

  (* ---- Generic compare, hash, show, canonical cell ---- *)

  fun compareStoreAt (s1 : col_store, i1 : int, s2 : col_store, i2 : int) : order =
    case (s1, s2) of
      (SInt v1, SInt v2) => Int.compare (Vector.sub (v1, i1), Vector.sub (v2, i2))
    | (SInt64 v1, SInt64 v2) => Int64.compare (Int64Vector.sub (v1, i1), Int64Vector.sub (v2, i2))
    | (SReal v1, SReal v2) => #compare OrdHash.realTotal (RealVector.sub (v1, i1), RealVector.sub (v2, i2))
    | (SBool b1, SBool b2) => #compare OrdHash.bool (bitGet (#bits b1, i1), bitGet (#bits b2, i2))
    | (SStr v1, SStr v2) => String.compare (Vector.sub (v1, i1), Vector.sub (v2, i2))
    | (SStr v1, SDictStr d2) =>
        String.compare (Vector.sub (v1, i1), Vector.sub (#dict d2, Vector.sub (#codes d2, i2)))
    | (SDictStr d1, SStr v2) =>
        String.compare (Vector.sub (#dict d1, Vector.sub (#codes d1, i1)), Vector.sub (v2, i2))
    | (SDictStr d1, SDictStr d2) =>
        String.compare (Vector.sub (#dict d1, Vector.sub (#codes d1, i1)),
                        Vector.sub (#dict d2, Vector.sub (#codes d2, i2)))
    | (SDate v1, SDate v2) => Int.compare (Vector.sub (v1, i1), Vector.sub (v2, i2))
    | (SCustom r1, SCustom r2) =>
        if #prismId r1 <> #prismId r2 then
          raise TypeMismatch "cannot compare columns of different custom types"
        else
          #cmpWithBox r2 (#getBox r1 i1, i2)
    | _ => raise TypeMismatch "cannot compare columns of different types"

  fun compareCross (cd1 : col_data, i1 : int, cd2 : col_data, i2 : int) : order =
    case (isNullAt (cd1, i1), isNullAt (cd2, i2)) of
      (true, true) => EQUAL
    | (true, false) => LESS
    | (false, true) => GREATER
    | (false, false) =>
        if #prismId cd1 <> #prismId cd2 then
          raise TypeMismatch ("cannot compare column '" ^ #name cd1 ^ "' (" ^ kindToString (#kind cd1)
                              ^ ") with '" ^ #name cd2 ^ "' (" ^ kindToString (#kind cd2) ^ ")")
        else
          compareStoreAt (#store cd1, i1, #store cd2, i2)

  fun compareAt (cd : col_data, i : int, j : int) : order =
    case (isNullAt (cd, i), isNullAt (cd, j)) of
      (true, true) => EQUAL
    | (true, false) => LESS
    | (false, true) => GREATER
    | (false, false) =>
        if i = j then EQUAL
        else
          case #store cd of
            SInt v => Int.compare (Vector.sub (v, i), Vector.sub (v, j))
          | SInt64 v => Int64.compare (Int64Vector.sub (v, i), Int64Vector.sub (v, j))
          | SReal v => #compare OrdHash.realTotal (RealVector.sub (v, i), RealVector.sub (v, j))
          | SBool {bits, ...} => #compare OrdHash.bool (bitGet (bits, i), bitGet (bits, j))
          | SStr v => String.compare (Vector.sub (v, i), Vector.sub (v, j))
          | SDictStr {codes, dict} =>
              let
                val c1 = Vector.sub (codes, i)
                val c2 = Vector.sub (codes, j)
              in
                if c1 = c2 then EQUAL
                else String.compare (Vector.sub (dict, c1), Vector.sub (dict, c2))
              end
          | SDate v => Int.compare (Vector.sub (v, i), Vector.sub (v, j))
          | SCustom r => #cmpAt r (i, j)

  val nullHash : word = 0wx9e3779b9

  fun hashIntRaw (x : int) : word =
    let
      val w = Word.fromInt x
      val w1 = Word.xorb (w, Word.>> (w, 0w16))
      val w2 = Word.* (w1, 0wx85ebca6b)
      val w3 = Word.xorb (w2, Word.>> (w2, 0w13))
    in
      w3
    end

  fun hashAt (cd : col_data, i : int) : word =
    if isNullAt (cd, i) then nullHash
    else
      case #store cd of
        SInt v => hashIntRaw (Vector.sub (v, i))
      | SInt64 v => #hash OrdHash.int64 (Int64Vector.sub (v, i))
      | SReal v => #hash OrdHash.realTotal (RealVector.sub (v, i))
      | SBool {bits, ...} => #hash OrdHash.bool (bitGet (bits, i))
      | SStr v => #hash OrdHash.string (Vector.sub (v, i))
      | SDictStr {codes, dict} => #hash OrdHash.string (Vector.sub (dict, Vector.sub (codes, i)))
      | SDate v => hashIntRaw (Vector.sub (v, i))
      | SCustom r => #hashAt r i

  fun showAt (cd : col_data, i : int) : string =
    if isNullAt (cd, i) then "NULL"
    else
      case #store cd of
        SInt v => Int.toString (Vector.sub (v, i))
      | SInt64 v => Int64.toString (Int64Vector.sub (v, i))
      | SReal v => #show OrdHash.realTotal (RealVector.sub (v, i))
      | SBool {bits, ...} => Bool.toString (bitGet (bits, i))
      | SStr v => Vector.sub (v, i)
      | SDictStr {codes, dict} => Vector.sub (dict, Vector.sub (codes, i))
      | SDate v => CalendarFormat.toIsoDate (CivilDate.fromRataDie (Vector.sub (v, i)))
      | SCustom r => #showAt r i

  fun showOptAt (cd : col_data, i : int) : string option =
    if isNullAt (cd, i) then NONE else SOME (showAt (cd, i))

  fun getBoxAt (cd : col_data, i : int) : exn option =
    if isNullAt (cd, i) then NONE
    else
      SOME (case #store cd of
        SInt v => BoxInt (Vector.sub (v, i))
      | SInt64 v => BoxInt64 (Int64Vector.sub (v, i))
      | SReal v => BoxReal (RealVector.sub (v, i))
      | SBool {bits, ...} => BoxBool (bitGet (bits, i))
      | SStr v => BoxStr (Vector.sub (v, i))
      | SDictStr {codes, dict} => BoxStr (Vector.sub (dict, Vector.sub (codes, i)))
      | SDate v => BoxDate (CivilDate.fromRataDie (Vector.sub (v, i)))
      | SCustom r => #getBox r i)

  fun toCellAt (cd : col_data, i : int) : ParityHarness.cell =
    if isNullAt (cd, i) then ParityHarness.CNull
    else
      case #store cd of
        SInt v => ParityHarness.CInt (IntInf.fromInt (Vector.sub (v, i)))
      | SInt64 v => ParityHarness.CInt (Int64.toLarge (Int64Vector.sub (v, i)))
      | SReal v => ParityHarness.CReal (RealVector.sub (v, i))
      | SBool {bits, ...} => ParityHarness.CBool (bitGet (bits, i))
      | SStr v => ParityHarness.CStr (Vector.sub (v, i))
      | SDictStr {codes, dict} => ParityHarness.CStr (Vector.sub (dict, Vector.sub (codes, i)))
      | SDate v => ParityHarness.CDate (Vector.sub (v, i))
      | SCustom r => ParityHarness.CStr (#showAt r i)

  (* ---- Structural column operations (take, takeOpt, takeOptRaw, slice, makeNull, concat) ---- *)

  fun take (cd : col_data, idxs : int vector) : col_data =
    let
      val n = Vector.length idxs
      val bm = takeBitmap (#validity cd, idxs)
      val store' =
        case #store cd of
          SInt v => SInt (Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | SInt64 v =>
            let
              val arr = Int64Array.array (n, Int64.fromInt 0)
              fun go i =
                if i >= n then ()
                else (Int64Array.update (arr, i, Int64Vector.sub (v, Vector.sub (idxs, i))); go (i + 1))
            in
              go 0; SInt64 (Int64Array.vector arr)
            end
        | SReal v =>
            let
              val arr = RealArray.array (n, 0.0)
              fun go i =
                if i >= n then ()
                else (RealArray.update (arr, i, RealVector.sub (v, Vector.sub (idxs, i))); go (i + 1))
            in
              go 0; SReal (RealArray.vector arr)
            end
        | SBool {bits, ...} =>
            SBool {len = n, bits = buildBoolBits (n, fn i => bitGet (bits, Vector.sub (idxs, i)))}
        | SStr v =>
            encodeStrings (n,
              fn i => case bm of NONE => true | SOME b => bitGet (b, i),
              fn i => Vector.sub (v, Vector.sub (idxs, i)))
        | SDictStr {codes, dict} =>
            SDictStr {
              codes = Vector.tabulate (n, fn i => Vector.sub (codes, Vector.sub (idxs, i))),
              dict = dict
            }
        | SDate v => SDate (Vector.tabulate (n, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | SCustom r => #takeStore r idxs
    in
      {name = #name cd, kind = #kind cd, prismId = #prismId cd,
       len = n, validity = bm, store = store'}
    end

  fun takeOpt (cd : col_data, idxs : int option vector) : col_data =
    let
      val n = Vector.length idxs
      val bm = takeOptBitmap (#validity cd, idxs)
      val store' =
        case #store cd of
          SInt v => SInt (Vector.tabulate (n, fn i =>
            case Vector.sub (idxs, i) of NONE => 0 | SOME j => Vector.sub (v, j)))
        | SInt64 v =>
            let
              val z = Int64.fromInt 0
              val arr = Int64Array.array (n, z)
              fun go i =
                if i >= n then ()
                else (
                  case Vector.sub (idxs, i) of
                    NONE => ()
                  | SOME j => Int64Array.update (arr, i, Int64Vector.sub (v, j));
                  go (i + 1)
                )
            in
              go 0; SInt64 (Int64Array.vector arr)
            end
        | SReal v =>
            let
              val arr = RealArray.array (n, 0.0)
              fun go i =
                if i >= n then ()
                else (
                  case Vector.sub (idxs, i) of
                    NONE => ()
                  | SOME j => RealArray.update (arr, i, RealVector.sub (v, j));
                  go (i + 1)
                )
            in
              go 0; SReal (RealArray.vector arr)
            end
        | SBool {bits, ...} =>
            SBool {len = n, bits = buildBoolBits (n, fn i =>
              case Vector.sub (idxs, i) of NONE => false | SOME j => bitGet (bits, j))}
        | SStr v =>
            encodeStrings (n,
              fn i => case bm of NONE => true | SOME b => bitGet (b, i),
              fn i => case Vector.sub (idxs, i) of NONE => "" | SOME j => Vector.sub (v, j))
        | SDictStr {codes, dict} =>
            encodeStrings (n,
              fn i => case bm of NONE => true | SOME b => bitGet (b, i),
              fn i => case Vector.sub (idxs, i) of NONE => "" | SOME j => Vector.sub (dict, Vector.sub (codes, j)))
        | SDate v =>
            let
              val ep = CivilDate.toRataDie CivilDate.unixEpoch
            in
              SDate (Vector.tabulate (n, fn i =>
                case Vector.sub (idxs, i) of NONE => ep | SOME j => Vector.sub (v, j)))
            end
        | SCustom r => #takeOptStore r idxs
    in
      {name = #name cd, kind = #kind cd, prismId = #prismId cd,
       len = n, validity = bm, store = store'}
    end

  fun takeOptRaw (cd : col_data, idxs : int vector) : col_data =
    let
      val n = Vector.length idxs
      val bm = takeOptRawBitmap (#validity cd, idxs)
      val store' =
        case #store cd of
          SInt v => SInt (Vector.tabulate (n, fn i =>
            let val j = Vector.sub (idxs, i)
            in if j < 0 then 0 else Vector.sub (v, j) end))
        | SInt64 v =>
            let
              val z = Int64.fromInt 0
              val arr = Int64Array.array (n, z)
              fun go i =
                if i >= n then ()
                else
                  let val j = Vector.sub (idxs, i)
                  in if j >= 0 then Int64Array.update (arr, i, Int64Vector.sub (v, j)) else ();
                     go (i + 1)
                  end
            in
              go 0; SInt64 (Int64Array.vector arr)
            end
        | SReal v =>
            let
              val arr = RealArray.array (n, 0.0)
              fun go i =
                if i >= n then ()
                else
                  let val j = Vector.sub (idxs, i)
                  in if j >= 0 then RealArray.update (arr, i, RealVector.sub (v, j)) else ();
                     go (i + 1)
                  end
            in
              go 0; SReal (RealArray.vector arr)
            end
        | SBool {bits, ...} =>
            SBool {len = n, bits = buildBoolBits (n, fn i =>
              let val j = Vector.sub (idxs, i)
              in j >= 0 andalso bitGet (bits, j) end)}
        | SStr v =>
            encodeStrings (n,
              fn i => case bm of NONE => true | SOME b => bitGet (b, i),
              fn i => let val j = Vector.sub (idxs, i) in if j < 0 then "" else Vector.sub (v, j) end)
        | SDictStr {codes, dict} =>
            encodeStrings (n,
              fn i => case bm of NONE => true | SOME b => bitGet (b, i),
              fn i => let val j = Vector.sub (idxs, i)
                      in if j < 0 then "" else Vector.sub (dict, Vector.sub (codes, j)) end)
        | SDate v =>
            let val ep = CivilDate.toRataDie CivilDate.unixEpoch
            in
              SDate (Vector.tabulate (n, fn i =>
                let val j = Vector.sub (idxs, i)
                in if j < 0 then ep else Vector.sub (v, j) end))
            end
        | SCustom r => #takeOptRawStore r idxs
    in
      {name = #name cd, kind = #kind cd, prismId = #prismId cd,
       len = n, validity = bm, store = store'}
    end

  fun slice (cd : col_data, start : int, slen : int) : col_data =
    if start < 0 orelse slen < 0 orelse start + slen > #len cd then raise Subscript
    else
      let
        val bm = sliceBitmap (#validity cd, start, slen)
        val store' =
          case #store cd of
            SInt v => SInt (Vector.tabulate (slen, fn i => Vector.sub (v, start + i)))
          | SInt64 v =>
              let
                val arr = Int64Array.array (slen, Int64.fromInt 0)
                fun go i =
                  if i >= slen then ()
                  else (Int64Array.update (arr, i, Int64Vector.sub (v, start + i)); go (i + 1))
              in
                go 0; SInt64 (Int64Array.vector arr)
              end
          | SReal v =>
              let
                val arr = RealArray.array (slen, 0.0)
                fun go i =
                  if i >= slen then ()
                  else (RealArray.update (arr, i, RealVector.sub (v, start + i)); go (i + 1))
              in
                go 0; SReal (RealArray.vector arr)
              end
          | SBool {bits, ...} =>
              SBool {len = slen, bits = buildBoolBits (slen, fn i => bitGet (bits, start + i))}
          | SStr v =>
              SStr (Vector.tabulate (slen, fn i => Vector.sub (v, start + i)))
          | SDictStr {codes, dict} =>
              SDictStr {codes = Vector.tabulate (slen, fn i => Vector.sub (codes, start + i)), dict = dict}
          | SDate v => SDate (Vector.tabulate (slen, fn i => Vector.sub (v, start + i)))
          | SCustom r => #sliceStore r (start, slen)
      in
        {name = #name cd, kind = #kind cd, prismId = #prismId cd,
         len = slen, validity = bm, store = store'}
      end

  fun makeNull (cd : col_data, n : int) : col_data =
    if n < 0 then raise LengthMismatch "negative length"
    else
      let
        val bm = makeAllNullBitmap n
        val store' =
          case #store cd of
            SInt _ => SInt (Vector.tabulate (n, fn _ => 0))
          | SInt64 _ => SInt64 (Int64Vector.tabulate (n, fn _ => Int64.fromInt 0))
          | SReal _ => SReal (RealVector.tabulate (n, fn _ => 0.0))
          | SBool _ => SBool {len = n, bits = Word8Vector.tabulate (Int.quot (n + 7, 8), fn _ => 0w0)}
          | SStr _ => SStr (Vector.tabulate (n, fn _ => ""))
          | SDictStr _ => SStr (Vector.tabulate (n, fn _ => ""))
          | SDate _ =>
              let val ep = CivilDate.toRataDie CivilDate.unixEpoch
              in SDate (Vector.tabulate (n, fn _ => ep)) end
          | SCustom r => #makeNullStore r n
      in
        {name = #name cd, kind = #kind cd, prismId = #prismId cd,
         len = n, validity = bm, store = store'}
      end

  fun concat (cds : col_data list) : col_data =
    case cds of
      [] => raise SchemaError "V8Col.concat: empty column list"
    | [cd] => cd
    | first :: rest =>
        let
          val pid = #prismId first
          val nm = #name first
          val kd = #kind first
          val () = List.app (fn cd =>
            if #prismId cd <> pid then
              raise TypeMismatch ("V8Col.concat: incompatible types for column '" ^ nm ^ "'")
            else ()) rest
          val totalLen = List.foldl (fn (cd, acc) => acc + #len cd) 0 cds
          val bm = concatBitmaps (List.map (fn cd => (#len cd, #validity cd)) cds)
          val store' =
            case #store first of
              SInt _ => SInt (Vector.concat (List.map (fn cd =>
                case #store cd of SInt v => v | _ => raise TypeMismatch "concat int") cds))
            | SInt64 _ => SInt64 (Int64Vector.concat (List.map (fn cd =>
                case #store cd of SInt64 v => v | _ => raise TypeMismatch "concat int64") cds))
            | SReal _ => SReal (RealVector.concat (List.map (fn cd =>
                case #store cd of SReal v => v | _ => raise TypeMismatch "concat real") cds))
            | SBool _ =>
                let
                  val arr = Array.array (totalLen, false)
                  fun fill (_, []) = ()
                    | fill (off, cd :: cs) =
                        case #store cd of
                          SBool {len, bits} =>
                            let
                              fun go i =
                                if i >= len then ()
                                else (Array.update (arr, off + i, bitGet (bits, i)); go (i + 1))
                            in
                              go 0; fill (off + len, cs)
                            end
                        | _ => raise TypeMismatch "concat bool"
                in
                  fill (0, cds);
                  SBool {len = totalLen, bits = buildBoolBits (totalLen, fn i => Array.sub (arr, i))}
                end
            | SStr _ =>
                let
                  val arr = Array.array (totalLen, "")
                  fun fill (_, []) = ()
                    | fill (off, cd :: cs) =
                        let
                          val ln = #len cd
                          fun go i =
                            if i >= ln then ()
                            else (Array.update (arr, off + i, strAtStore (#store cd, i)); go (i + 1))
                        in
                          go 0; fill (off + ln, cs)
                        end
                in
                  fill (0, cds);
                  encodeStrings (totalLen,
                    fn i => case bm of NONE => true | SOME b => bitGet (b, i),
                    fn i => Array.sub (arr, i))
                end
            | SDictStr _ =>
                let
                  val arr = Array.array (totalLen, "")
                  fun fill (_, []) = ()
                    | fill (off, cd :: cs) =
                        let
                          val ln = #len cd
                          fun go i =
                            if i >= ln then ()
                            else (Array.update (arr, off + i, strAtStore (#store cd, i)); go (i + 1))
                        in
                          go 0; fill (off + ln, cs)
                        end
                in
                  fill (0, cds);
                  encodeStrings (totalLen,
                    fn i => case bm of NONE => true | SOME b => bitGet (b, i),
                    fn i => Array.sub (arr, i))
                end
            | SDate _ => SDate (Vector.concat (List.map (fn cd =>
                case #store cd of SDate v => v | _ => raise TypeMismatch "concat date") cds))
            | SCustom r => #concatStores r (List.map #store cds)
        in
          {name = nm, kind = kd, prismId = pid, len = totalLen, validity = bm, store = store'}
        end

  (* ================================================================ *)
  (* Type-Specialized Inner Kernels (eliminating V2's 9x bottleneck!) *)
  (* ================================================================ *)

  fun nextPow2 (n : int) : int =
    let
      fun go p = if p >= n then p else go (p * 2)
    in
      go 16
    end

  fun mixHash (h1 : word, h2 : word) : word =
    let
      val w1 = Word64.fromLarge (Word.toLarge h1)
      val w2 = Word64.fromLarge (Word.toLarge h2)
      val z = Word64.xorb (w1, Word64.+ (w2, Word64.+ (0wx9e3779b97f4a7c15,
                Word64.+ (Word64.<< (w1, 0w6), Word64.>> (w1, 0w2)))))
    in
      Word.fromLarge (Word64.toLarge z)
    end

  fun hashRowVec (cols : col_data vector, r : int) : word =
    let
      val m = Vector.length cols
    in
      if m = 1 then hashAt (Vector.sub (cols, 0), r)
      else
        let
          fun go (i, acc) =
            if i >= m then acc
            else go (i + 1, mixHash (acc, hashAt (Vector.sub (cols, i), r)))
        in
          go (0, 0wx517cc1b7)
        end
    end

  fun rowHasNullVec (cols : col_data vector, r : int) : bool =
    let
      val m = Vector.length cols
      fun go i =
        if i >= m then false
        else if isNullAt (Vector.sub (cols, i), r) then true
        else go (i + 1)
    in
      go 0
    end

  fun compareRowsVec (c1s : col_data vector, r1 : int, c2s : col_data vector, r2 : int) : order =
    let
      val m = Vector.length c1s
      fun go i =
        if i >= m then EQUAL
        else
          case compareCross (Vector.sub (c1s, i), r1, Vector.sub (c2s, i), r2) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun compareSameVec (cols : col_data vector, r1 : int, r2 : int) : order =
    let
      val m = Vector.length cols
      fun go i =
        if i >= m then EQUAL
        else
          case compareAt (Vector.sub (cols, i), r1, r2) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun checkColsNotNaN (cols : col_data vector, n : int) : unit =
    let
      val m = Vector.length cols
      fun goCol ci =
        if ci >= m then ()
        else
          let
            val cd = Vector.sub (cols, ci)
          in
            case #store cd of
              SReal rv =>
                (case #validity cd of
                   NONE =>
                     let fun go i = if i >= n then () else (if Real.isNan (RealVector.sub (rv, i)) then raise OrdHash.NaNKey else (); go (i + 1))
                     in go 0 end
                 | SOME bm =>
                     let fun go i = if i >= n then () else (if bitGet (bm, i) andalso Real.isNan (RealVector.sub (rv, i)) then raise OrdHash.NaNKey else (); go (i + 1))
                     in go 0 end)
            | _ => ();
            goCol (ci + 1)
          end
    in
      goCol 0
    end

  (* ---- Flat Linked Hash Index (head/next arrays: zero list allocation!) ---- *)

  datatype flat_hash = FlatHash of {
    cols : col_data vector,
    head : int array,
    next : int array,
    mask : word
  }

  fun buildFlatHash (rejectNaN : bool, skipNulls : bool)
                    (cols : col_data list, nrows : int) : flat_hash =
    let
      val colsVec = Vector.fromList cols
      val () = if rejectNaN then checkColsNotNaN (colsVec, nrows) else ()
      val cap = nextPow2 (Int.max (16, nrows * 2))
      val mask = Word.fromInt (cap - 1)
      val head = Array.array (cap, ~1)
      val next = Array.array (nrows, ~1)
      fun link (r : int, h : word) : unit =
        let
          val b = Word.toInt (Word.andb (h, mask))
        in
          Array.update (next, r, Array.sub (head, b));
          Array.update (head, b, r)
        end
    in
      if Vector.length colsVec = 1 then
        let
          val cd = Vector.sub (colsVec, 0)
          val bmOpt = #validity cd
          fun valid r = case bmOpt of NONE => true | SOME bm => bitGet (bm, r)
        in
          case #store cd of
            SInt v =>
              let
                fun go r =
                  if r < 0 then ()
                  else (if valid r then link (r, hashIntRaw (Vector.sub (v, r)))
                        else if not skipNulls then link (r, nullHash)
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
          | SDate v =>
              let
                fun go r =
                  if r < 0 then ()
                  else (if valid r then link (r, hashIntRaw (Vector.sub (v, r)))
                        else if not skipNulls then link (r, nullHash)
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
          | SInt64 v =>
              let
                val h64 = #hash OrdHash.int64
                fun go r =
                  if r < 0 then ()
                  else (if valid r then link (r, h64 (Int64Vector.sub (v, r)))
                        else if not skipNulls then link (r, nullHash)
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
          | SReal v =>
              let
                val hr = #hash OrdHash.realTotal
                fun go r =
                  if r < 0 then ()
                  else (if valid r then link (r, hr (RealVector.sub (v, r)))
                        else if not skipNulls then link (r, nullHash)
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
          | SStr v =>
              let
                val hs = #hash OrdHash.string
                fun go r =
                  if r < 0 then ()
                  else (if valid r then link (r, hs (Vector.sub (v, r)))
                        else if not skipNulls then link (r, nullHash)
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
          | SDictStr {codes, dict} =>
              let
                val hs = #hash OrdHash.string
                val dictHashes = Vector.map hs dict
                fun go r =
                  if r < 0 then ()
                  else (if valid r then link (r, Vector.sub (dictHashes, Vector.sub (codes, r)))
                        else if not skipNulls then link (r, nullHash)
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
          | _ =>
              let
                fun go r =
                  if r < 0 then ()
                  else (if not skipNulls orelse valid r then link (r, hashAt (cd, r))
                        else ();
                        go (r - 1))
              in
                go (nrows - 1)
              end
        end
      else
        let
          fun go r =
            if r < 0 then ()
            else (if not skipNulls orelse not (rowHasNullVec (colsVec, r)) then
                    link (r, hashRowVec (colsVec, r))
                  else ();
                  go (r - 1))
        in
          go (nrows - 1)
        end;
      FlatHash {cols = colsVec, head = head, next = next, mask = mask}
    end

  fun probeFlatHash (FlatHash {cols, head, next, mask}, skipNulls : bool,
                     probeCols : col_data list, probeRow : int) : int list =
    let
      val pVec = Vector.fromList probeCols
    in
      if skipNulls andalso rowHasNullVec (pVec, probeRow) then []
      else
        let
          val h = hashRowVec (pVec, probeRow)
          val b = Word.toInt (Word.andb (h, mask))
          fun collect (r, acc) =
            if r < 0 then List.rev acc
            else
              let
                val eq = compareRowsVec (cols, r, pVec, probeRow) = EQUAL
              in
                collect (Array.sub (next, r), if eq then r :: acc else acc)
              end
        in
          collect (Array.sub (head, b), [])
        end
    end

  (* ---- Specialized Equijoin Kernels ---- *)

  fun emitJoin1Int (va : int vector, bmA : Word8Vector.vector option, na : int,
                    vb : int vector, bmB : Word8Vector.vector option, nb : int,
                    skipNulls : bool, howKind : int)
                   : int vector * int vector =
    (* howKind: 0 = Inner, 1 = Left, 2 = Right, 3 = Full *)
    let
      val cap = nextPow2 (Int.max (16, nb * 2))
      val mask = Word.fromInt (cap - 1)
      val head = Array.array (cap, ~1)
      val next = Array.array (nb, ~1)
      fun validA i = case bmA of NONE => true | SOME bm => bitGet (bm, i)
      fun validB j = case bmB of NONE => true | SOME bm => bitGet (bm, j)
      fun build r =
        if r < 0 then ()
        else (
          if validB r then
            let
              val k = Vector.sub (vb, r)
              val b = Word.toInt (Word.andb (hashIntRaw k, mask))
            in
              Array.update (next, r, Array.sub (head, b));
              Array.update (head, b, r)
            end
          else if not skipNulls then
            let val b = Word.toInt (Word.andb (nullHash, mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else ();
          build (r - 1)
        )
      val () = build (nb - 1)
      val est = Int.max (16, na)
      val lOut = DynArray.new (est, 0)
      val rOut = DynArray.new (est, 0)
      val matchedB = if howKind = 2 orelse howKind = 3 then Array.array (nb, false) else Array.array (0, false)
      fun probe l =
        if l >= na then ()
        else
          let
            val lOk = validA l
          in
            if lOk then
              let
                val kl = Vector.sub (va, l)
                val b = Word.toInt (Word.andb (hashIntRaw kl, mask))
                fun walk (r, any) =
                  if r < 0 then any
                  else if validB r andalso Vector.sub (vb, r) = kl then (
                    DynArray.push (lOut, l);
                    DynArray.push (rOut, r);
                    if howKind = 2 orelse howKind = 3 then Array.update (matchedB, r, true) else ();
                    walk (Array.sub (next, r), true)
                  ) else walk (Array.sub (next, r), any)
                val matched = walk (Array.sub (head, b), false)
              in
                if not matched andalso (howKind = 1 orelse howKind = 3) then
                  (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
                else ()
              end
            else if not skipNulls then
              let
                val b = Word.toInt (Word.andb (nullHash, mask))
                fun walk (r, any) =
                  if r < 0 then any
                  else if not (validB r) then (
                    DynArray.push (lOut, l);
                    DynArray.push (rOut, r);
                    if howKind = 2 orelse howKind = 3 then Array.update (matchedB, r, true) else ();
                    walk (Array.sub (next, r), true)
                  ) else walk (Array.sub (next, r), any)
                val matched = walk (Array.sub (head, b), false)
              in
                if not matched andalso (howKind = 1 orelse howKind = 3) then
                  (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
                else ()
              end
            else if howKind = 1 orelse howKind = 3 then
              (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
            else ();
            probe (l + 1)
          end
      val () = probe 0
      val () =
        if howKind = 3 then
          let fun addUnm r =
                if r >= nb then ()
                else (if not (Array.sub (matchedB, r)) then
                        (DynArray.push (lOut, ~1); DynArray.push (rOut, r))
                      else ();
                      addUnm (r + 1))
          in addUnm 0 end
        else ()
    in
      (DynArray.toVector lOut, DynArray.toVector rOut)
    end

  fun emitJoin1Real (va : RealVector.vector, bmA : Word8Vector.vector option, na : int,
                     vb : RealVector.vector, bmB : Word8Vector.vector option, nb : int,
                     rejectNaN : bool, skipNulls : bool, howKind : int)
                    : int vector * int vector =
    let
      val () =
        if rejectNaN then
          let
            fun chkA i = if i >= na then () else (if (case bmA of NONE => true | SOME b => bitGet (b, i)) andalso Real.isNan (RealVector.sub (va, i)) then raise OrdHash.NaNKey else (); chkA (i + 1))
            fun chkB i = if i >= nb then () else (if (case bmB of NONE => true | SOME b => bitGet (b, i)) andalso Real.isNan (RealVector.sub (vb, i)) then raise OrdHash.NaNKey else (); chkB (i + 1))
          in chkA 0; chkB 0 end
        else ()
      val hr = #hash OrdHash.realTotal
      val cr = #compare OrdHash.realTotal
      val cap = nextPow2 (Int.max (16, nb * 2))
      val mask = Word.fromInt (cap - 1)
      val head = Array.array (cap, ~1)
      val next = Array.array (nb, ~1)
      fun validA i = case bmA of NONE => true | SOME bm => bitGet (bm, i)
      fun validB j = case bmB of NONE => true | SOME bm => bitGet (bm, j)
      fun build r =
        if r < 0 then ()
        else (
          if validB r then
            let val b = Word.toInt (Word.andb (hr (RealVector.sub (vb, r)), mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else if not skipNulls then
            let val b = Word.toInt (Word.andb (nullHash, mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else ();
          build (r - 1)
        )
      val () = build (nb - 1)
      val lOut = DynArray.new (Int.max (16, na), 0)
      val rOut = DynArray.new (Int.max (16, na), 0)
      val matchedB = if howKind = 3 then Array.array (nb, false) else Array.array (0, false)
      fun probe l =
        if l >= na then ()
        else (
          if validA l then
            let
              val kl = RealVector.sub (va, l)
              val b = Word.toInt (Word.andb (hr kl, mask))
              fun walk (r, any) =
                if r < 0 then any
                else if validB r andalso cr (kl, RealVector.sub (vb, r)) = EQUAL then (
                  DynArray.push (lOut, l);
                  DynArray.push (rOut, r);
                  if howKind = 3 then Array.update (matchedB, r, true) else ();
                  walk (Array.sub (next, r), true)
                ) else walk (Array.sub (next, r), any)
              val matched = walk (Array.sub (head, b), false)
            in
              if not matched andalso (howKind = 1 orelse howKind = 3) then
                (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
              else ()
            end
          else if not skipNulls then
            let
              val b = Word.toInt (Word.andb (nullHash, mask))
              fun walk (r, any) =
                if r < 0 then any
                else if not (validB r) then (
                  DynArray.push (lOut, l);
                  DynArray.push (rOut, r);
                  if howKind = 3 then Array.update (matchedB, r, true) else ();
                  walk (Array.sub (next, r), true)
                ) else walk (Array.sub (next, r), any)
              val matched = walk (Array.sub (head, b), false)
            in
              if not matched andalso (howKind = 1 orelse howKind = 3) then
                (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
              else ()
            end
          else if howKind = 1 orelse howKind = 3 then
            (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
          else ();
          probe (l + 1)
        )
      val () = probe 0
      val () =
        if howKind = 3 then
          let fun addUnm r =
                if r >= nb then ()
                else (if not (Array.sub (matchedB, r)) then
                        (DynArray.push (lOut, ~1); DynArray.push (rOut, r))
                      else ();
                      addUnm (r + 1))
          in addUnm 0 end
        else ()
    in
      (DynArray.toVector lOut, DynArray.toVector rOut)
    end

  fun emitJoin1Str (getA : int -> string, bmA : Word8Vector.vector option, na : int,
                    getB : int -> string, bmB : Word8Vector.vector option, nb : int,
                    hashB : int -> word, hashA : int -> word,
                    skipNulls : bool, howKind : int)
                   : int vector * int vector =
    let
      val cap = nextPow2 (Int.max (16, nb * 2))
      val mask = Word.fromInt (cap - 1)
      val head = Array.array (cap, ~1)
      val next = Array.array (nb, ~1)
      fun validA i = case bmA of NONE => true | SOME bm => bitGet (bm, i)
      fun validB j = case bmB of NONE => true | SOME bm => bitGet (bm, j)
      fun build r =
        if r < 0 then ()
        else (
          if validB r then
            let val b = Word.toInt (Word.andb (hashB r, mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else if not skipNulls then
            let val b = Word.toInt (Word.andb (nullHash, mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else ();
          build (r - 1)
        )
      val () = build (nb - 1)
      val lOut = DynArray.new (Int.max (16, na), 0)
      val rOut = DynArray.new (Int.max (16, na), 0)
      val matchedB = if howKind = 3 then Array.array (nb, false) else Array.array (0, false)
      fun probe l =
        if l >= na then ()
        else (
          if validA l then
            let
              val kl = getA l
              val b = Word.toInt (Word.andb (hashA l, mask))
              fun walk (r, any) =
                if r < 0 then any
                else if validB r andalso getB r = kl then (
                  DynArray.push (lOut, l);
                  DynArray.push (rOut, r);
                  if howKind = 3 then Array.update (matchedB, r, true) else ();
                  walk (Array.sub (next, r), true)
                ) else walk (Array.sub (next, r), any)
              val matched = walk (Array.sub (head, b), false)
            in
              if not matched andalso (howKind = 1 orelse howKind = 3) then
                (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
              else ()
            end
          else if not skipNulls then
            let
              val b = Word.toInt (Word.andb (nullHash, mask))
              fun walk (r, any) =
                if r < 0 then any
                else if not (validB r) then (
                  DynArray.push (lOut, l);
                  DynArray.push (rOut, r);
                  if howKind = 3 then Array.update (matchedB, r, true) else ();
                  walk (Array.sub (next, r), true)
                ) else walk (Array.sub (next, r), any)
              val matched = walk (Array.sub (head, b), false)
            in
              if not matched andalso (howKind = 1 orelse howKind = 3) then
                (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
              else ()
            end
          else if howKind = 1 orelse howKind = 3 then
            (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
          else ();
          probe (l + 1)
        )
      val () = probe 0
      val () =
        if howKind = 3 then
          let fun addUnm r =
                if r >= nb then ()
                else (if not (Array.sub (matchedB, r)) then
                        (DynArray.push (lOut, ~1); DynArray.push (rOut, r))
                      else ();
                      addUnm (r + 1))
          in addUnm 0 end
        else ()
    in
      (DynArray.toVector lOut, DynArray.toVector rOut)
    end

  fun emitJoin1Int64 (va : Int64Vector.vector, bmA : Word8Vector.vector option, na : int,
                      vb : Int64Vector.vector, bmB : Word8Vector.vector option, nb : int,
                      skipNulls : bool, howKind : int)
                     : int vector * int vector =
    let
      val h64 = #hash OrdHash.int64
      val cap = nextPow2 (Int.max (16, nb * 2))
      val mask = Word.fromInt (cap - 1)
      val head = Array.array (cap, ~1)
      val next = Array.array (nb, ~1)
      fun validA i = case bmA of NONE => true | SOME bm => bitGet (bm, i)
      fun validB j = case bmB of NONE => true | SOME bm => bitGet (bm, j)
      fun build r =
        if r < 0 then ()
        else (
          if validB r then
            let val b = Word.toInt (Word.andb (h64 (Int64Vector.sub (vb, r)), mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else if not skipNulls then
            let val b = Word.toInt (Word.andb (nullHash, mask))
            in Array.update (next, r, Array.sub (head, b)); Array.update (head, b, r) end
          else ();
          build (r - 1)
        )
      val () = build (nb - 1)
      val lOut = DynArray.new (Int.max (16, na), 0)
      val rOut = DynArray.new (Int.max (16, na), 0)
      val matchedB = if howKind = 3 then Array.array (nb, false) else Array.array (0, false)
      fun probe l =
        if l >= na then ()
        else (
          if validA l then
            let
              val kl = Int64Vector.sub (va, l)
              val b = Word.toInt (Word.andb (h64 kl, mask))
              fun walk (r, any) =
                if r < 0 then any
                else if validB r andalso Int64Vector.sub (vb, r) = kl then (
                  DynArray.push (lOut, l);
                  DynArray.push (rOut, r);
                  if howKind = 3 then Array.update (matchedB, r, true) else ();
                  walk (Array.sub (next, r), true)
                ) else walk (Array.sub (next, r), any)
              val matched = walk (Array.sub (head, b), false)
            in
              if not matched andalso (howKind = 1 orelse howKind = 3) then
                (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
              else ()
            end
          else if not skipNulls then
            let
              val b = Word.toInt (Word.andb (nullHash, mask))
              fun walk (r, any) =
                if r < 0 then any
                else if not (validB r) then (
                  DynArray.push (lOut, l);
                  DynArray.push (rOut, r);
                  if howKind = 3 then Array.update (matchedB, r, true) else ();
                  walk (Array.sub (next, r), true)
                ) else walk (Array.sub (next, r), any)
              val matched = walk (Array.sub (head, b), false)
            in
              if not matched andalso (howKind = 1 orelse howKind = 3) then
                (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
              else ()
            end
          else if howKind = 1 orelse howKind = 3 then
            (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
          else ();
          probe (l + 1)
        )
      val () = probe 0
      val () =
        if howKind = 3 then
          let fun addUnm r =
                if r >= nb then ()
                else (if not (Array.sub (matchedB, r)) then
                        (DynArray.push (lOut, ~1); DynArray.push (rOut, r))
                      else ();
                      addUnm (r + 1))
          in addUnm 0 end
        else ()
    in
      (DynArray.toVector lOut, DynArray.toVector rOut)
    end

  fun emitJoinGeneric (rejectNaN : bool, skipNulls : bool, howKind : int)
                      (lCols : col_data list, na : int, rCols : col_data list, nb : int)
                      : int vector * int vector =
    let
      val lVec = Vector.fromList lCols
      val rVec = Vector.fromList rCols
      val () = if rejectNaN then (checkColsNotNaN (lVec, na); checkColsNotNaN (rVec, nb)) else ()
      val FlatHash {head, next, mask, ...} = buildFlatHash (false, skipNulls) (rCols, nb)
      val lOut = DynArray.new (Int.max (16, na), 0)
      val rOut = DynArray.new (Int.max (16, na), 0)
      val matchedB = if howKind = 3 then Array.array (nb, false) else Array.array (0, false)
      fun probe l =
        if l >= na then ()
        else if skipNulls andalso rowHasNullVec (lVec, l) then (
          if howKind = 1 orelse howKind = 3 then (DynArray.push (lOut, l); DynArray.push (rOut, ~1)) else ();
          probe (l + 1)
        ) else
          let
            val h = hashRowVec (lVec, l)
            val b = Word.toInt (Word.andb (h, mask))
            fun walk (r, any) =
              if r < 0 then any
              else if compareRowsVec (lVec, l, rVec, r) = EQUAL then (
                DynArray.push (lOut, l);
                DynArray.push (rOut, r);
                if howKind = 3 then Array.update (matchedB, r, true) else ();
                walk (Array.sub (next, r), true)
              ) else walk (Array.sub (next, r), any)
            val matched = walk (Array.sub (head, b), false)
          in
            if not matched andalso (howKind = 1 orelse howKind = 3) then
              (DynArray.push (lOut, l); DynArray.push (rOut, ~1))
            else ();
            probe (l + 1)
          end
      val () = probe 0
      val () =
        if howKind = 3 then
          let fun addUnm r =
                if r >= nb then ()
                else (if not (Array.sub (matchedB, r)) then
                        (DynArray.push (lOut, ~1); DynArray.push (rOut, r))
                      else ();
                      addUnm (r + 1))
          in addUnm 0 end
        else ()
    in
      (DynArray.toVector lOut, DynArray.toVector rOut)
    end

  fun checkJoinKeyTypes (lCols : col_data list, rCols : col_data list) : unit =
    ListPair.appEq (fn (lc, rc) =>
      if #prismId lc <> #prismId rc then
        raise TypeMismatch ("join key type mismatch on ('" ^ #name lc ^ "', '" ^ #name rc ^ "')")
      else ()) (lCols, rCols)

  fun joinPairIdxs {rejectNaN : bool, skipNulls : bool, howKind : int}
                   (lCols : col_data list, na : int, rCols : col_data list, nb : int)
                   : int vector * int vector =
    let
      val () = checkJoinKeyTypes (lCols, rCols)
      val hs = #hash OrdHash.string
    in
      case (lCols, rCols) of
        ([lc], [rc]) =>
          (case (#store lc, #store rc) of
             (SInt va, SInt vb) =>
               emitJoin1Int (va, #validity lc, na, vb, #validity rc, nb, skipNulls, howKind)
           | (SDate va, SDate vb) =>
               emitJoin1Int (va, #validity lc, na, vb, #validity rc, nb, skipNulls, howKind)
           | (SInt64 va, SInt64 vb) =>
               emitJoin1Int64 (va, #validity lc, na, vb, #validity rc, nb, skipNulls, howKind)
           | (SReal va, SReal vb) =>
               emitJoin1Real (va, #validity lc, na, vb, #validity rc, nb, rejectNaN, skipNulls, howKind)
           | (SStr va, SStr vb) =>
               emitJoin1Str (
                 fn i => Vector.sub (va, i), #validity lc, na,
                 fn j => Vector.sub (vb, j), #validity rc, nb,
                 fn j => hs (Vector.sub (vb, j)),
                 fn i => hs (Vector.sub (va, i)),
                 skipNulls, howKind)
           | (SDictStr {codes = ca, dict = da}, SDictStr {codes = cb, dict = db}) =>
               let
                 val dha = Vector.map hs da
                 val dhb = Vector.map hs db
               in
                 emitJoin1Str (
                   fn i => Vector.sub (da, Vector.sub (ca, i)), #validity lc, na,
                   fn j => Vector.sub (db, Vector.sub (cb, j)), #validity rc, nb,
                   fn j => Vector.sub (dhb, Vector.sub (cb, j)),
                   fn i => Vector.sub (dha, Vector.sub (ca, i)),
                   skipNulls, howKind)
               end
           | (SDictStr {codes = ca, dict = da}, SStr vb) =>
               let val dha = Vector.map hs da
               in
                 emitJoin1Str (
                   fn i => Vector.sub (da, Vector.sub (ca, i)), #validity lc, na,
                   fn j => Vector.sub (vb, j), #validity rc, nb,
                   fn j => hs (Vector.sub (vb, j)),
                   fn i => Vector.sub (dha, Vector.sub (ca, i)),
                   skipNulls, howKind)
               end
           | (SStr va, SDictStr {codes = cb, dict = db}) =>
               let val dhb = Vector.map hs db
               in
                 emitJoin1Str (
                   fn i => Vector.sub (va, i), #validity lc, na,
                   fn j => Vector.sub (db, Vector.sub (cb, j)), #validity rc, nb,
                   fn j => Vector.sub (dhb, Vector.sub (cb, j)),
                   fn i => hs (Vector.sub (va, i)),
                   skipNulls, howKind)
               end
           | _ => emitJoinGeneric (rejectNaN, skipNulls, howKind) (lCols, na, rCols, nb))
      | _ => emitJoinGeneric (rejectNaN, skipNulls, howKind) (lCols, na, rCols, nb)
    end

  fun equijoinIdxs (cfg : {rejectNaN : bool, skipNulls : bool}) arg =
    joinPairIdxs {rejectNaN = #rejectNaN cfg, skipNulls = #skipNulls cfg, howKind = 0} arg
  fun leftJoinIdxs (cfg : {rejectNaN : bool, skipNulls : bool}) arg =
    joinPairIdxs {rejectNaN = #rejectNaN cfg, skipNulls = #skipNulls cfg, howKind = 1} arg
  fun fullJoinIdxs (cfg : {rejectNaN : bool, skipNulls : bool}) arg =
    joinPairIdxs {rejectNaN = #rejectNaN cfg, skipNulls = #skipNulls cfg, howKind = 3} arg

  fun semiOrAntiIdxs {rejectNaN : bool, skipNulls : bool, keepMatched : bool}
                     (lCols : col_data list, na : int, rCols : col_data list, nb : int)
                     : int vector =
    let
      val () = checkJoinKeyTypes (lCols, rCols)
    in
      if List.null lCols then
        if keepMatched then (if nb > 0 then Vector.tabulate (na, fn i => i) else Vector.fromList [])
        else (if nb = 0 then Vector.tabulate (na, fn i => i) else Vector.fromList [])
      else
        let
          val lVec = Vector.fromList lCols
          val rVec = Vector.fromList rCols
          val () = if rejectNaN then (checkColsNotNaN (lVec, na); checkColsNotNaN (rVec, nb)) else ()
          val FlatHash {head, next, mask, ...} = buildFlatHash (false, skipNulls) (rCols, nb)
          val out = DynArray.new (Int.max (8, na div 2), 0)
          fun hasMatch l =
            if skipNulls andalso rowHasNullVec (lVec, l) then false
            else
              let
                val h = hashRowVec (lVec, l)
                val b = Word.toInt (Word.andb (h, mask))
                fun walk r =
                  if r < 0 then false
                  else if compareRowsVec (lVec, l, rVec, r) = EQUAL then true
                  else walk (Array.sub (next, r))
              in
                walk (Array.sub (head, b))
              end
          fun go l =
            if l >= na then ()
            else (
              if hasMatch l = keepMatched then DynArray.push (out, l) else ();
              go (l + 1)
            )
        in
          go 0;
          DynArray.toVector out
        end
    end

  (* ---- Specialized GroupBy & Distinct Kernels ---- *)

  fun groupRowsSpecialized (rejectNaN : bool) (byCols : col_data list) (nrows : int)
                           : int vector * int array * int =
    (* Returns (repVec, rowToGid, nGroups) *)
    if nrows = 0 then
      if List.null byCols then (Vector.fromList [0], Array.array (0, 0), 0)
      else (Vector.fromList [], Array.array (0, 0), 0)
    else if List.null byCols then
      (Vector.fromList [0], Array.array (nrows, 0), 1)
    else
      let
        val byVec = Vector.fromList byCols
        val () = if rejectNaN then checkColsNotNaN (byVec, nrows) else ()
        val cap = nextPow2 (Int.max (16, nrows))
        val mask = Word.fromInt (cap - 1)
        val gHead = Array.array (cap, ~1)
        val gNext = DynArray.new (16, ~1)
        val gRep = DynArray.new (16, 0)
        val rowToGid = Array.array (nrows, 0)
        fun newGroup (r : int, b : int) : int =
          let val gid = DynArray.length gRep
          in
            DynArray.push (gRep, r);
            DynArray.push (gNext, Array.sub (gHead, b));
            Array.update (gHead, b, gid);
            gid
          end
      in
        if Vector.length byVec = 1 then
          let
            val cd = Vector.sub (byVec, 0)
            val bmOpt = #validity cd
            fun valid r = case bmOpt of NONE => true | SOME bm => bitGet (bm, r)
          in
            case #store cd of
              SInt v =>
                let
                  fun go r =
                    if r >= nrows then ()
                    else if not (valid r) then (
                      let
                        val b = Word.toInt (Word.andb (nullHash, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else if not (valid (DynArray.sub (gRep, gid))) then gid
                          else findG (DynArray.sub (gNext, gid))
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                    ) else
                      let
                        val k = Vector.sub (v, r)
                        val b = Word.toInt (Word.andb (hashIntRaw k, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else
                            let val rep = DynArray.sub (gRep, gid)
                            in if valid rep andalso Vector.sub (v, rep) = k then gid
                               else findG (DynArray.sub (gNext, gid))
                            end
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                in
                  go 0
                end
            | SDate v =>
                let
                  fun go r =
                    if r >= nrows then ()
                    else if not (valid r) then (
                      let
                        val b = Word.toInt (Word.andb (nullHash, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else if not (valid (DynArray.sub (gRep, gid))) then gid
                          else findG (DynArray.sub (gNext, gid))
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                    ) else
                      let
                        val k = Vector.sub (v, r)
                        val b = Word.toInt (Word.andb (hashIntRaw k, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else
                            let val rep = DynArray.sub (gRep, gid)
                            in if valid rep andalso Vector.sub (v, rep) = k then gid
                               else findG (DynArray.sub (gNext, gid))
                            end
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                in
                  go 0
                end
            | SReal v =>
                let
                  val hr = #hash OrdHash.realTotal
                  val cr = #compare OrdHash.realTotal
                  fun go r =
                    if r >= nrows then ()
                    else if not (valid r) then (
                      let
                        val b = Word.toInt (Word.andb (nullHash, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else if not (valid (DynArray.sub (gRep, gid))) then gid
                          else findG (DynArray.sub (gNext, gid))
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                    ) else
                      let
                        val k = RealVector.sub (v, r)
                        val b = Word.toInt (Word.andb (hr k, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else
                            let val rep = DynArray.sub (gRep, gid)
                            in if valid rep andalso cr (k, RealVector.sub (v, rep)) = EQUAL then gid
                               else findG (DynArray.sub (gNext, gid))
                            end
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                in
                  go 0
                end
            | SDictStr {codes, dict} =>
                let
                  val hs = #hash OrdHash.string
                  val dictHashes = Vector.map hs dict
                  fun go r =
                    if r >= nrows then ()
                    else if not (valid r) then (
                      let
                        val b = Word.toInt (Word.andb (nullHash, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else if not (valid (DynArray.sub (gRep, gid))) then gid
                          else findG (DynArray.sub (gNext, gid))
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                    ) else
                      let
                        val c = Vector.sub (codes, r)
                        val b = Word.toInt (Word.andb (Vector.sub (dictHashes, c), mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else
                            let val rep = DynArray.sub (gRep, gid)
                            in if valid rep andalso
                                  (Vector.sub (codes, rep) = c orelse
                                   Vector.sub (dict, Vector.sub (codes, rep)) = Vector.sub (dict, c))
                               then gid
                               else findG (DynArray.sub (gNext, gid))
                            end
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                in
                  go 0
                end
            | SStr v =>
                let
                  val hs = #hash OrdHash.string
                  fun go r =
                    if r >= nrows then ()
                    else if not (valid r) then (
                      let
                        val b = Word.toInt (Word.andb (nullHash, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else if not (valid (DynArray.sub (gRep, gid))) then gid
                          else findG (DynArray.sub (gNext, gid))
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                    ) else
                      let
                        val k = Vector.sub (v, r)
                        val b = Word.toInt (Word.andb (hs k, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else
                            let val rep = DynArray.sub (gRep, gid)
                            in if valid rep andalso Vector.sub (v, rep) = k then gid
                               else findG (DynArray.sub (gNext, gid))
                            end
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                in
                  go 0
                end
            | _ =>
                let
                  fun go r =
                    if r >= nrows then ()
                    else
                      let
                        val h = hashAt (cd, r)
                        val b = Word.toInt (Word.andb (h, mask))
                        fun findG gid =
                          if gid < 0 then newGroup (r, b)
                          else if compareAt (cd, DynArray.sub (gRep, gid), r) = EQUAL then gid
                          else findG (DynArray.sub (gNext, gid))
                      in
                        Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                        go (r + 1)
                      end
                in
                  go 0
                end
          end
        else
          let
            fun go r =
              if r >= nrows then ()
              else
                let
                  val h = hashRowVec (byVec, r)
                  val b = Word.toInt (Word.andb (h, mask))
                  fun findG gid =
                    if gid < 0 then newGroup (r, b)
                    else if compareSameVec (byVec, DynArray.sub (gRep, gid), r) = EQUAL then gid
                    else findG (DynArray.sub (gNext, gid))
                in
                  Array.update (rowToGid, r, findG (Array.sub (gHead, b)));
                  go (r + 1)
                end
          in
            go 0
          end;
        (DynArray.toVector gRep, rowToGid, DynArray.length gRep)
      end

  fun groupBuckets (rejectNaN : bool) (byCols : col_data list) (nrows : int)
                   : int vector * int vector list =
    if nrows = 0 then
      if List.null byCols then (Vector.fromList [0], [Vector.fromList []])
      else (Vector.fromList [], [])
    else
      let
        val (repVec, rowToGid, ng) = groupRowsSpecialized rejectNaN byCols nrows
        val counts = Array.array (ng, 0)
        val () =
          let fun cGo r =
                if r >= nrows then ()
                else (let val g = Array.sub (rowToGid, r)
                      in Array.update (counts, g, Array.sub (counts, g) + 1) end;
                      cGo (r + 1))
          in cGo 0 end
        val buckets = Array.tabulate (ng, fn g => Array.array (Array.sub (counts, g), 0))
        val cursors = Array.array (ng, 0)
        val () =
          let fun fGo r =
                if r >= nrows then ()
                else
                  let
                    val g = Array.sub (rowToGid, r)
                    val p = Array.sub (cursors, g)
                  in
                    Array.update (Array.sub (buckets, g), p, r);
                    Array.update (cursors, g, p + 1);
                    fGo (r + 1)
                  end
          in fGo 0 end
        val vecs = List.tabulate (ng, fn g => Array.vector (Array.sub (buckets, g)))
      in
        (repVec, vecs)
      end

  fun distinctIdxs (rejectNaN : bool) (cols : col_data list) (nrows : int) (keepFirst : bool) : int vector =
    if nrows <= 1 then Vector.tabulate (nrows, fn i => i)
    else if keepFirst then
      #1 (groupRowsSpecialized rejectNaN cols nrows)
    else
      let
        val colVec = Vector.fromList cols
        val () = if rejectNaN then checkColsNotNaN (colVec, nrows) else ()
        val cap = nextPow2 (Int.max (16, nrows * 2))
        val mask = Word.fromInt (cap - 1)
        val head = Array.array (cap, ~1)
        val next = Array.array (nrows, ~1)
        val kept = DynArray.new (Int.max (8, nrows), 0)
        fun step r =
          let
            val h = hashRowVec (colVec, r)
            val b = Word.toInt (Word.andb (h, mask))
            fun seen p =
              if p < 0 then false
              else if compareSameVec (colVec, p, r) = EQUAL then true
              else seen (Array.sub (next, p))
          in
            if seen (Array.sub (head, b)) then ()
            else (
              Array.update (next, r, Array.sub (head, b));
              Array.update (head, b, r);
              DynArray.push (kept, r)
            )
          end
        fun go r = if r < 0 then () else (step r; go (r - 1))
        val () = go (nrows - 1)
        val m = DynArray.length kept
      in
        Vector.tabulate (m, fn k => DynArray.sub (kept, m - 1 - k))
      end

  (* ---- Specialized Sort Kernel ---- *)

  fun mkColCmp (cd : col_data, desc : bool, nullsLast : bool) : int * int -> order =
    let
      val flip = if desc then (fn LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else (fn o0 => o0)
      fun cmpVal (i, j) =
        case #store cd of
          SInt v => flip (Int.compare (Vector.sub (v, i), Vector.sub (v, j)))
        | SDate v => flip (Int.compare (Vector.sub (v, i), Vector.sub (v, j)))
        | SInt64 v => flip (Int64.compare (Int64Vector.sub (v, i), Int64Vector.sub (v, j)))
        | SReal v =>
            let val cr = #compare OrdHash.realTotal
            in flip (cr (RealVector.sub (v, i), RealVector.sub (v, j))) end
        | SBool {bits, ...} =>
            let val cb = #compare OrdHash.bool
            in flip (cb (bitGet (bits, i), bitGet (bits, j))) end
        | SStr v => flip (String.compare (Vector.sub (v, i), Vector.sub (v, j)))
        | SDictStr {codes, dict} =>
            flip (let val c1 = Vector.sub (codes, i) val c2 = Vector.sub (codes, j)
                  in if c1 = c2 then EQUAL else String.compare (Vector.sub (dict, c1), Vector.sub (dict, c2)) end)
        | SCustom r => flip (#cmpAt r (i, j))
    in
      case #validity cd of
        NONE => cmpVal
      | SOME bm =>
          fn (i, j) =>
            case (bitGet (bm, i), bitGet (bm, j)) of
              (false, false) => EQUAL
            | (false, true) => if nullsLast then GREATER else LESS
            | (true, false) => if nullsLast then LESS else GREATER
            | (true, true) => cmpVal (i, j)
    end

  fun sortIdxs (rejectNaN : bool) (specs : (col_data * bool * bool) list) (nrows : int)
               (stableTie : bool) : int vector =
    if nrows <= 1 then Vector.tabulate (nrows, fn i => i)
    else
      let
        val () =
          if rejectNaN then
            checkColsNotNaN (Vector.fromList (List.map #1 specs), nrows)
          else ()
        val arr = Array.tabulate (nrows, fn i => i)
        val cmps = List.map mkColCmp specs
        val fullCmp =
          case cmps of
            [c1] =>
              if stableTie then
                (fn (i, j) => case c1 (i, j) of EQUAL => Int.compare (i, j) | ord => ord)
              else c1
          | _ =>
              let
                fun go ([], i, j) = if stableTie then Int.compare (i, j) else EQUAL
                  | go (c :: rest, i, j) =
                      case c (i, j) of
                        EQUAL => go (rest, i, j)
                      | ord => ord
              in
                fn (i, j) => go (cmps, i, j)
              end
      in
        ArraySort.sort fullCmp arr;
        Array.vector arr
      end

  (* ---- Specialized Ordered Index Range Search ---- *)

  fun bsearchLowerBound (cd : col_data, sorted : int vector, keyCd : col_data, inclusive : bool) : int =
    let
      val n = Vector.length sorted
      val isNull = isNullAt (keyCd, 0)
    in
      if isNull then
        if inclusive then 0
        else
          let
            fun skipNulls (l, r) =
              if l >= r then l
              else
                let val m = Int.quot (l + r, 2)
                in if isNullAt (cd, Vector.sub (sorted, m)) then skipNulls (m + 1, r)
                   else skipNulls (l, m)
                end
          in
            skipNulls (0, n)
          end
      else
        case (#validity cd, #store cd, #store keyCd) of
          (NONE, SInt v, SInt kv) =>
            let
              val k = Vector.sub (kv, 0)
              fun go (l, r) =
                if l >= r then l
                else
                  let
                    val m = Int.quot (l + r, 2)
                    val vm = Vector.sub (v, Vector.sub (sorted, m))
                    val goR = if inclusive then vm < k else vm <= k
                  in
                    if goR then go (m + 1, r) else go (l, m)
                  end
            in
              go (0, n)
            end
        | (NONE, SDate v, SDate kv) =>
            let
              val k = Vector.sub (kv, 0)
              fun go (l, r) =
                if l >= r then l
                else
                  let
                    val m = Int.quot (l + r, 2)
                    val vm = Vector.sub (v, Vector.sub (sorted, m))
                    val goR = if inclusive then vm < k else vm <= k
                  in
                    if goR then go (m + 1, r) else go (l, m)
                  end
            in
              go (0, n)
            end
        | (NONE, SReal v, SReal kv) =>
            let
              val k = RealVector.sub (kv, 0)
              val cr = #compare OrdHash.realTotal
              fun go (l, r) =
                if l >= r then l
                else
                  let
                    val m = Int.quot (l + r, 2)
                    val ord = cr (RealVector.sub (v, Vector.sub (sorted, m)), k)
                    val goR = if inclusive then ord = LESS else ord <> GREATER
                  in
                    if goR then go (m + 1, r) else go (l, m)
                  end
            in
              go (0, n)
            end
        | _ =>
            let
              fun go (l, r) =
                if l >= r then l
                else
                  let
                    val m = Int.quot (l + r, 2)
                    val ord = compareCross (cd, Vector.sub (sorted, m), keyCd, 0)
                    val goR = if inclusive then ord = LESS else ord <> GREATER
                  in
                    if goR then go (m + 1, r) else go (l, m)
                  end
            in
              go (0, n)
            end
    end

  fun bsearchUpperBound (cd : col_data, sorted : int vector, keyCd : col_data, inclusive : bool) : int =
    let
      val n = Vector.length sorted
    in
      case (#validity cd, #store cd, #store keyCd) of
        (NONE, SInt v, SInt kv) =>
          let
            val k = Vector.sub (kv, 0)
            fun go (l, r) =
              if l >= r then l
              else
                let
                  val m = Int.quot (l + r, 2)
                  val vm = Vector.sub (v, Vector.sub (sorted, m))
                  val goR = if inclusive then vm <= k else vm < k
                in
                  if goR then go (m + 1, r) else go (l, m)
                end
          in
            go (0, n)
          end
      | (NONE, SDate v, SDate kv) =>
          let
            val k = Vector.sub (kv, 0)
            fun go (l, r) =
              if l >= r then l
              else
                let
                  val m = Int.quot (l + r, 2)
                  val vm = Vector.sub (v, Vector.sub (sorted, m))
                  val goR = if inclusive then vm <= k else vm < k
                in
                  if goR then go (m + 1, r) else go (l, m)
                end
          in
            go (0, n)
          end
      | (NONE, SReal v, SReal kv) =>
          let
            val k = RealVector.sub (kv, 0)
            val cr = #compare OrdHash.realTotal
            fun go (l, r) =
              if l >= r then l
              else
                let
                  val m = Int.quot (l + r, 2)
                  val ord = cr (RealVector.sub (v, Vector.sub (sorted, m)), k)
                  val goR = if inclusive then ord <> GREATER else ord = LESS
                in
                  if goR then go (m + 1, r) else go (l, m)
                end
          in
            go (0, n)
          end
      | _ =>
          let
            fun go (l, r) =
              if l >= r then l
              else
                let
                  val m = Int.quot (l + r, 2)
                  val ord = compareCross (cd, Vector.sub (sorted, m), keyCd, 0)
                  val goR = if inclusive then ord <> GREATER else ord = LESS
                in
                  if goR then go (m + 1, r) else go (l, m)
                end
          in
            go (0, n)
          end
    end
end
