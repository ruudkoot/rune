(* Generative typed-column witnesses ('a col) backed by unboxed primitive
   fast paths (int vector, Int64Vector, RealVector, packed Word8Vector bitsets,
   dict-encoded strings, Rata Die int dates) + validity bitmaps, and open
   extensible SML '97 ADT columns via generative exn prisms (zero _prim). *)
structure V2Col =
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

  (* Canonical built-in prism IDs (< 0); custom witnesses allocate >= 1. *)
  val prismInt : int = ~1
  val prismInt64 : int = ~2
  val prismReal : int = ~3
  val prismBool : int = ~4
  val prismString : int = ~5
  val prismDate : int = ~6

  val nextIdRef : int ref = ref 1
  fun freshId () : int =
    let
      val id = !nextIdRef
    in
      nextIdRef := id + 1;
      id
    end

  (* ---- Bitmap helpers (Arrow convention: bit = 1 valid, 0 null) ---- *)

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
              fun fillChunk (offset, []) = ()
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

  (* ---- Dictionary-encoded string compression ---- *)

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
        hashAt : int -> word,
        showAt : int -> string,
        takeStore : int vector -> col_store,
        takeOptStore : int option vector -> col_store,
        sliceStore : int * int -> col_store,
        makeNullStore : int -> col_store,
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
    makeEmpty : string -> col_data
  }

  type any_col = {
    id : int,
    prismId : int,
    name : string,
    kind : col_kind,
    makeEmpty : string -> col_data
  }

  fun any (c : 'a col) : any_col =
    {id = #id c, prismId = #prismId c, name = #name c, kind = #kind c, makeEmpty = #makeEmpty c}

  fun name (c : 'a col) : string = #name c
  fun anyName (c : any_col) : string = #name c
  fun kind (c : 'a col) : col_kind = #kind c
  fun anyKind (c : any_col) : col_kind = #kind c
  fun ordHash (c : 'a col) : 'a OrdHash.t = #ordHash c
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
     makeEmpty = #makeEmpty c}

  fun renameAny (c : any_col, newName : string) : any_col =
    {id = freshId (),
     prismId = #prismId c,
     name = newName,
     kind = #kind c,
     makeEmpty = #makeEmpty c}

  (* ---- Built-in fast-path witnesses ---- *)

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
          fun mkAllNull k =
            SCustom {
              prismId = myPrismId,
              len = k,
              isAllNull = true,
              vecExn = EmptyVec,
              getBox = fn _ => raise NullValue colName,
              cmpAt = fn _ => EQUAL,
              cmpWithBox = fn _ => EQUAL,
              hashAt = fn _ => 0w0,
              showAt = fn _ => "NULL",
              takeStore = fn idxs => mkAllNull (Vector.length idxs),
              takeOptStore = fn idxs => mkAllNull (Vector.length idxs),
              sliceStore = fn (_, slen) => mkAllNull slen,
              makeNullStore = fn k2 => mkAllNull k2,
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
                hashAt = fn i => #hash oh (Vector.sub (v, i)),
                showAt = fn i => #show oh (Vector.sub (v, i)),
                takeStore = fn idxs =>
                  makeStoreFromVec (Vector.tabulate (Vector.length idxs, fn k => Vector.sub (v, Vector.sub (idxs, k)))),
                takeOptStore = fn idxs =>
                  makeStoreFromVec (Vector.tabulate (Vector.length idxs, fn k =>
                    case Vector.sub (idxs, k) of
                      NONE => dummy
                    | SOME j => Vector.sub (v, j))),
                sliceStore = fn (start, slen) =>
                  makeStoreFromVec (Vector.tabulate (slen, fn k => Vector.sub (v, start + k))),
                makeNullStore = fn k => mkAllNull k,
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
       makeEmpty = fn nm => pack nm 0 (fn _ => NONE)}
    end

  fun custom {name = nm : string, ordHash = oh : 'a OrdHash.t} : 'a col =
    customTyped {name = nm, typeName = "custom", ordHash = oh}

  fun rational (colName : string) : Rational.t col =
    customTyped {name = colName, typeName = "rational", ordHash = OrdHash.rational}

  fun instant (colName : string) : DateTime.instant col =
    customTyped {name = colName, typeName = "instant", ordHash = OrdHash.instant}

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

  fun ofBoolBits (nm : string) (n : int) (bits : Word8Vector.vector) : col_data =
    {name = nm, kind = KBool, prismId = prismBool, len = n,
     validity = NONE, store = SBool {len = n, bits = bits}}

  fun emptyData (c : any_col) : col_data =
    #makeEmpty c (#name c)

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

  fun renameData (cd : col_data, newName : string) : col_data =
    {name = newName, kind = #kind cd, prismId = #prismId cd,
     len = #len cd, validity = #validity cd, store = #store cd}

  (* ---- Unboxed element accessors for expressions & engines ---- *)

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

  (* ---- NaN check for rejectNaN policy ---- *)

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
          case (#store cd1, #store cd2) of
            (SDictStr d1, SDictStr d2) =>
              if i1 = i2 andalso Vector.length (#codes d1) = Vector.length (#codes d2)
                 andalso Vector.length (#dict d1) = Vector.length (#dict d2)
                 andalso Vector.sub (#codes d1, i1) = Vector.sub (#codes d2, i2)
                 andalso Vector.sub (#dict d1, Vector.sub (#codes d1, i1)) =
                         Vector.sub (#dict d2, Vector.sub (#codes d2, i2))
              then EQUAL
              else compareStoreAt (#store cd1, i1, #store cd2, i2)
          | _ => compareStoreAt (#store cd1, i1, #store cd2, i2)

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

  fun hashAt (cd : col_data, i : int) : word =
    if isNullAt (cd, i) then nullHash
    else
      case #store cd of
        SInt v => #hash OrdHash.int (Vector.sub (v, i))
      | SInt64 v => #hash OrdHash.int64 (Int64Vector.sub (v, i))
      | SReal v => #hash OrdHash.realTotal (RealVector.sub (v, i))
      | SBool {bits, ...} => #hash OrdHash.bool (bitGet (bits, i))
      | SStr v => #hash OrdHash.string (Vector.sub (v, i))
      | SDictStr {codes, dict} => #hash OrdHash.string (Vector.sub (dict, Vector.sub (codes, i)))
      | SDate v => #hash OrdHash.int (Vector.sub (v, i))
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

  (* ---- Structural column operations (take, takeOpt, slice, makeNull, concat) ---- *)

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
      [] => raise SchemaError "V2Col.concat: empty column list"
    | [cd] => cd
    | first :: rest =>
        let
          val pid = #prismId first
          val nm = #name first
          val kd = #kind first
          val () = List.app (fn cd =>
            if #prismId cd <> pid then
              raise TypeMismatch ("V2Col.concat: incompatible types for column '" ^ nm ^ "'")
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
                  fun fill (off, []) = ()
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
                  fun fill (off, []) = ()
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
                  fun fill (off, []) = ()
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
end
