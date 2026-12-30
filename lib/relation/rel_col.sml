(* Open extensible generative typed-column witnesses and unboxed columnar
   vector stores with packed validity bitmaps.

   Implements: REL_COL *)

(* Internal columnar representations, unboxed extractors, and bulk kernels
   shared across `lib/relation` modules without leaking into `exports`. *)
structure RelColInternal :>
sig
  datatype col_kind =
      KInt
    | KInt64
    | KReal
    | KBool
    | KString
    | KDate
    | KInstant
    | KRational
    | KList of col_kind
    | KCustom of string

  type 'a col
  type any_col
  type col_data

  exception TypeMismatch of string
  exception NullValue of string

  val int : string -> int col
  val int64 : string -> Int64.int col
  val real : string -> real col
  val bool : string -> bool col
  val string : string -> string col
  val date : string -> CivilDate.t col
  val instant : string -> DateTime.instant col
  val rational : string -> Rational.t col
  val listOf : string * 'a col -> 'a list col
  val custom : {name : string, ordHash : 'a OrdHash.t} -> 'a col
  val customTyped : {name : string, typeName : string, ordHash : 'a OrdHash.t} -> 'a col

  val rename : 'a col * string -> 'a col
  val renameAny : any_col * string -> any_col
  val any : 'a col -> any_col
  val name : 'a col -> string
  val anyName : any_col -> string
  val kind : 'a col -> col_kind
  val anyKind : any_col -> col_kind
  val kindToString : col_kind -> string
  val ordHash : 'a col -> 'a OrdHash.t
  val prismId : 'a col -> int
  val anyPrismId : any_col -> int

  val tabulate : 'a col -> int -> (int -> 'a) -> col_data
  val tabulateOpt : 'a col -> int -> (int -> 'a option) -> col_data
  val fromVector : 'a col -> 'a vector -> col_data
  val fromOptVector : 'a col -> 'a option vector -> col_data
  val fromList : 'a col -> 'a list -> col_data
  val fromOptList : 'a col -> 'a option list -> col_data
  val fromRealVector : real col -> RealVector.vector -> col_data

  val dataName : col_data -> string
  val dataKind : col_data -> col_kind
  val dataLen : col_data -> int
  val isNullAt : col_data * int -> bool
  val hasNulls : col_data -> bool
  val nullCount : col_data -> int
  val get : 'a col -> col_data * int -> 'a
  val getOpt : 'a col -> col_data * int -> 'a option
  val toVector : 'a col -> col_data -> 'a vector
  val toRealVector : real col -> col_data -> RealVector.vector
  val toOptVector : 'a col -> col_data -> 'a option vector
  val toList : 'a col -> col_data -> 'a list
  val toOptList : 'a col -> col_data -> 'a option list
  val showAt : col_data * int -> string
  val showOptAt : col_data * int -> string option

  (* ---- Internal Extensions for lib/relation ---- *)

  datatype sql_lit =
      SLNull
    | SLInt of int
    | SLInt64 of Int64.int
    | SLReal of real
    | SLBool of bool
    | SLStr of string
    | SLDate of CivilDate.t

  datatype repr =
      RInt of int vector
    | RInt64 of Int64Vector.vector
    | RReal of RealVector.vector
    | RBool of Word8Vector.vector
    | RStrFlat of string vector
    | RStrDict of {dict : string vector, codes : int vector}
    | RDate of int vector
    | RInstant of DateTime.instant vector
    | RRational of Rational.t vector
    | RCustom of exn
    | RAllNull

  val inspect : col_data -> {
    name : string,
    kind : col_kind,
    prismId : int,
    len : int,
    nullCount : int,
    bitmap : Word8Vector.vector option,
    repr : repr
  }

  val dataPrismId : col_data -> int
  val renameData : col_data * string -> col_data
  val dataMatches : col_data * col_data -> bool
  val anyMatchesData : any_col * col_data -> bool
  val toSqlLitFn : 'a col -> ('a -> sql_lit) option
  val toSqlLitAt : col_data * int -> sql_lit

  val bitTest : Word8Vector.vector * int -> bool
  val buildBitmap : int * (int -> bool) -> Word8Vector.vector option * int
  val nullBitmap : col_data -> Word8Vector.vector option

  val makeAllNull : any_col * int -> col_data
  val makeAllNullLike : col_data * string * int -> col_data
  val makeEmptyLike : col_data * string -> col_data

  val fromIntVecOpt : string * int vector * Word8Vector.vector option * int -> col_data
  val fromInt64VecOpt : string * Int64Vector.vector * Word8Vector.vector option * int -> col_data
  val fromRealVecOpt : string * RealVector.vector * Word8Vector.vector option * int -> col_data
  val fromBoolBytesOpt : string * Word8Vector.vector * int * Word8Vector.vector option * int -> col_data
  val fromStringVecOpt : string * string vector * Word8Vector.vector option * int -> col_data
  val fromStringDictOpt : string * string vector * int vector * Word8Vector.vector option * int -> col_data
  val fromDateVecOpt : string * int vector * Word8Vector.vector option * int -> col_data
  val fromInstantVecOpt : string * DateTime.instant vector * Word8Vector.vector option * int -> col_data
  val fromRationalVecOpt : string * Rational.t vector * Word8Vector.vector option * int -> col_data

  val gather : col_data * int vector -> col_data
  val gatherList : col_data * int list -> col_data
  val slice : col_data * int * int -> col_data
  val concat : string * col_data list -> col_data
  val fillNullWithConst : 'a col * 'a * col_data -> col_data

  val cmpAt : col_data * int * int -> order
  val cmpAtStrict : col_data * int * int -> order
  val cmpCross : col_data * int * col_data * int -> order
  val cmpCrossStrict : col_data * int * col_data * int -> order
  val equalAt : col_data * int * col_data * int -> bool
  val equalAt2v : col_data * int * col_data * int -> bool
  val hashAt : col_data * int -> word
  val hashAtStrict : col_data * int -> word
  val isNanAt : col_data * int -> bool
  val hasNan : col_data -> bool

  val makeGroupCollector : 'a list col * 'a col -> (col_data * int vector vector -> col_data)
  val makeGroupFolder : {out : 'b col, src : 'a col, init : 'b, step : 'a * 'b -> 'b}
                        -> (col_data * int vector vector -> col_data)
  val makeGroupFolderOptMask : {out : 'b col, src : 'a col, init : 'b, step : 'a * 'b -> 'b}
                               -> (col_data * int vector vector * bool vector option -> col_data)
  val makeLagCol : {out : 'a col, src : 'a col, offset : int, default : 'a option, isLead : bool}
                   -> (col_data * (int * int) vector * int -> col_data)
  val makeExploder : 'a list col * 'a col -> (col_data * bool -> int vector * col_data)
  val makeRollingRangePred : 'k col * ('k * 'k -> bool) -> (col_data -> int * int -> bool)
  val fastGetOpt : 'a col -> col_data -> (int -> 'a option)
end =
struct
  datatype col_kind =
      KInt
    | KInt64
    | KReal
    | KBool
    | KString
    | KDate
    | KInstant
    | KRational
    | KList of col_kind
    | KCustom of string

  exception TypeMismatch of string
  exception NullValue of string

  datatype sql_lit =
      SLNull
    | SLInt of int
    | SLInt64 of Int64.int
    | SLReal of real
    | SLBool of bool
    | SLStr of string
    | SLDate of CivilDate.t

  datatype payload =
      PInt of int vector
    | PInt64 of Int64Vector.vector
    | PReal of RealVector.vector
    | PBool of Word8Vector.vector
    | PStrFlat of string vector
    | PStrDict of {dict : string vector, codes : int vector}
    | PDate of int vector
    | PInstant of DateTime.instant vector
    | PRational of Rational.t vector
    | PCustom of {exnVec : exn, ops : custom_ops}
    | PAllNull

  and custom_ops = CustomOps of {
    cmpAt : exn * int * int -> order,
    cmpCross : exn * int * exn * int -> order,
    hashAt : exn * int -> word,
    showAt : exn * int -> string,
    gather : exn * int vector * int -> exn,
    slice : exn * int * int -> exn,
    concat : (payload * int) list -> exn option
  }

  datatype repr =
      RInt of int vector
    | RInt64 of Int64Vector.vector
    | RReal of RealVector.vector
    | RBool of Word8Vector.vector
    | RStrFlat of string vector
    | RStrDict of {dict : string vector, codes : int vector}
    | RDate of int vector
    | RInstant of DateTime.instant vector
    | RRational of Rational.t vector
    | RCustom of exn
    | RAllNull

  type col_data = {
    name : string,
    kind : col_kind,
    prismId : int,
    len : int,
    nullCount : int,
    bitmap : Word8Vector.vector option,
    payload : payload,
    allNullOps : custom_ops option
  }

  (* Canonical prism IDs for built-in representations *)
  val idInt : int = ~1
  val idInt64 : int = ~2
  val idReal : int = ~3
  val idBool : int = ~4
  val idString : int = ~5
  val idDate : int = ~6
  val idInstant : int = ~7
  val idRational : int = ~8

  local
    val nextCustomId = ref 1
  in
    fun allocPrismId () : int =
      let
        val id = !nextCustomId
      in
        nextCustomId := id + 1;
        id
      end
  end

  datatype 'a prism = Prism of {
    id : int,
    kind : col_kind,
    ordHash : 'a OrdHash.t,
    toSqlLit : ('a -> sql_lit) option,
    listPrismCache : 'a list prism option ref,
    buildDense : string * int * (int -> 'a) -> col_data,
    buildOpt : string * int * (int -> 'a option) -> col_data,
    getNonNull : col_data * int -> 'a,
    toVec : col_data -> 'a vector,
    allNullOps : custom_ops option
  }

  type 'a col = {
    name : string,
    prism : 'a prism
  }

  type any_col = {
    name : string,
    kind : col_kind,
    prismId : int,
    allNullOps : custom_ops option
  }

  (* ---- Bit-packing Helpers ---- *)

  fun bitTest (bm : Word8Vector.vector, i : int) : bool =
    let
      val byteIdx = Word.toInt (Word.>> (Word.fromInt i, 0w3))
      val bitMask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
    in
      Word8.andb (Word8Vector.sub (bm, byteIdx), bitMask) <> 0w0
    end

  fun buildBitmap (n : int, pred : int -> bool) : Word8Vector.vector option * int =
    if n <= 0 then (NONE, 0)
    else
      let
        val nBytes = (n + 7) div 8
        val arr = Word8Array.array (nBytes, 0w0)
        val nulls = ref 0
        fun loop i =
          if i >= n then ()
          else
            (if pred i then
               let
                 val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                 val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
               in
                 Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask))
               end
             else
               nulls := !nulls + 1;
             loop (i + 1))
        val () = loop 0
        val nc = !nulls
      in
        if nc = 0 then (NONE, 0)
        else (SOME (Word8Array.vector arr), nc)
      end

  fun packBoolFn (n : int, f : int -> bool) : Word8Vector.vector =
    if n <= 0 then Word8Vector.fromList []
    else
      let
        val nBytes = (n + 7) div 8
        val arr = Word8Array.array (nBytes, 0w0)
        fun loop i =
          if i >= n then ()
          else
            (if f i then
               let
                 val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                 val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
               in
                 Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask))
               end
             else ();
             loop (i + 1))
        val () = loop 0
      in
        Word8Array.vector arr
      end

  fun kindToString (k : col_kind) : string =
    case k of
      KInt => "int"
    | KInt64 => "int64"
    | KReal => "real"
    | KBool => "bool"
    | KString => "string"
    | KDate => "date"
    | KInstant => "instant"
    | KRational => "rational"
    | KList elemK => kindToString elemK ^ " list"
    | KCustom s => s

  fun checkLength (n : int) : unit =
    if n < 0 then raise Size else ()

  fun mismatchMsg (expectedName : string, expectedKind : col_kind, d : col_data) : string =
    "TypeMismatch: expected column '" ^ expectedName ^ "' (" ^ kindToString expectedKind
    ^ "), got '" ^ #name d ^ "' (" ^ kindToString (#kind d) ^ ")"

  (* ---- Built-in Builders & Accessors ---- *)

  (* 1. KInt *)
  fun buildIntDense (colName, n, f : int -> int) : col_data =
    let
      val _ = checkLength n
      val v = Vector.tabulate (n, f)
    in
      {name = colName, kind = KInt, prismId = idInt, len = n, nullCount = 0,
       bitmap = NONE, payload = PInt v, allNullOps = NONE}
    end

  fun buildIntOpt (colName, n, f : int -> int option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KInt, prismId = idInt, len = 0, nullCount = 0,
         bitmap = NONE, payload = PInt (Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val dataArr = Array.array (n, 0)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME x =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Array.update (dataArr, i, x);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KInt, prismId = idInt, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KInt, prismId = idInt, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PInt (Array.vector dataArr), allNullOps = NONE}
        end
    end

  fun getIntNonNull (d : col_data, i : int) : int =
    case #payload d of
      PInt v => Vector.sub (v, i)
    | _ => raise TypeMismatch ("internal: expected PInt for " ^ #name d)

  fun toIntVec (d : col_data) : int vector =
    case #payload d of
      PInt v => v
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PInt for " ^ #name d)

  (* 2. KInt64 *)
  fun buildInt64Dense (colName, n, f : int -> Int64.int) : col_data =
    let
      val _ = checkLength n
      val v = Int64Vector.tabulate (n, f)
    in
      {name = colName, kind = KInt64, prismId = idInt64, len = n, nullCount = 0,
       bitmap = NONE, payload = PInt64 v, allNullOps = NONE}
    end

  fun buildInt64Opt (colName, n, f : int -> Int64.int option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KInt64, prismId = idInt64, len = 0, nullCount = 0,
         bitmap = NONE, payload = PInt64 (Int64Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val dataArr = Int64Array.array (n, 0 : Int64.int)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME x =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Int64Array.update (dataArr, i, x);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KInt64, prismId = idInt64, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KInt64, prismId = idInt64, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PInt64 (Int64Array.vector dataArr), allNullOps = NONE}
        end
    end

  fun getInt64NonNull (d : col_data, i : int) : Int64.int =
    case #payload d of
      PInt64 v => Int64Vector.sub (v, i)
    | _ => raise TypeMismatch ("internal: expected PInt64 for " ^ #name d)

  fun toInt64Vec (d : col_data) : Int64.int vector =
    case #payload d of
      PInt64 v => Vector.tabulate (#len d, fn i => Int64Vector.sub (v, i))
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PInt64 for " ^ #name d)

  (* 3. KReal *)
  fun buildRealDense (colName, n, f : int -> real) : col_data =
    let
      val _ = checkLength n
      val v = RealVector.tabulate (n, f)
    in
      {name = colName, kind = KReal, prismId = idReal, len = n, nullCount = 0,
       bitmap = NONE, payload = PReal v, allNullOps = NONE}
    end

  fun buildRealOpt (colName, n, f : int -> real option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KReal, prismId = idReal, len = 0, nullCount = 0,
         bitmap = NONE, payload = PReal (RealVector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val dataArr = RealArray.array (n, 0.0)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME x =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     RealArray.update (dataArr, i, x);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KReal, prismId = idReal, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KReal, prismId = idReal, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PReal (RealArray.vector dataArr), allNullOps = NONE}
        end
    end

  fun getRealNonNull (d : col_data, i : int) : real =
    case #payload d of
      PReal v => RealVector.sub (v, i)
    | _ => raise TypeMismatch ("internal: expected PReal for " ^ #name d)

  fun toRealBoxedVec (d : col_data) : real vector =
    case #payload d of
      PReal v => Vector.tabulate (#len d, fn i => RealVector.sub (v, i))
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PReal for " ^ #name d)

  (* 4. KBool *)
  fun buildBoolDense (colName, n, f : int -> bool) : col_data =
    let
      val _ = checkLength n
      val v = packBoolFn (n, f)
    in
      {name = colName, kind = KBool, prismId = idBool, len = n, nullCount = 0,
       bitmap = NONE, payload = PBool v, allNullOps = NONE}
    end

  fun buildBoolOpt (colName, n, f : int -> bool option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KBool, prismId = idBool, len = 0, nullCount = 0,
         bitmap = NONE, payload = PBool (Word8Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val valArr = Word8Array.array (nBytes, 0w0)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME b =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask));
                     if b then
                       Word8Array.update (valArr, bi, Word8.orb (Word8Array.sub (valArr, bi), mask))
                     else ()
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KBool, prismId = idBool, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KBool, prismId = idBool, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PBool (Word8Array.vector valArr), allNullOps = NONE}
        end
    end

  fun getBoolNonNull (d : col_data, i : int) : bool =
    case #payload d of
      PBool v => bitTest (v, i)
    | _ => raise TypeMismatch ("internal: expected PBool for " ^ #name d)

  fun toBoolVec (d : col_data) : bool vector =
    case #payload d of
      PBool v => Vector.tabulate (#len d, fn i => bitTest (v, i))
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PBool for " ^ #name d)

  (* 5. KString (dictionary-encoded when low/medium cardinality, flat when unique) *)
  fun packStringPayload (n : int, rawVec : string vector) : payload =
    if n < 32 then
      PStrFlat rawVec
    else
      let
        val maxDict = Int.min (n div 2, 16384)
        val tbl = StringIntern.new (Int.min (maxDict, 256))
        val codes = Array.array (n, 0)
        fun loop i =
          if i >= n then true
          else
            let
              val s = Vector.sub (rawVec, i)
              val code = StringIntern.intern (tbl, s)
            in
              if StringIntern.size tbl > maxDict then false
              else (Array.update (codes, i, code); loop (i + 1))
            end
      in
        if loop 0 then
          PStrDict {dict = StringIntern.toVector tbl, codes = Array.vector codes}
        else
          PStrFlat rawVec
      end

  fun buildStringDense (colName, n, f : int -> string) : col_data =
    let
      val _ = checkLength n
      val rawVec = Vector.tabulate (n, f)
    in
      {name = colName, kind = KString, prismId = idString, len = n, nullCount = 0,
       bitmap = NONE, payload = packStringPayload (n, rawVec), allNullOps = NONE}
    end

  fun buildStringOpt (colName, n, f : int -> string option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KString, prismId = idString, len = 0, nullCount = 0,
         bitmap = NONE, payload = PStrFlat (Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val rawArr = Array.array (n, "")
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME s =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Array.update (rawArr, i, s);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KString, prismId = idString, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            let
              val rawVec = Array.vector rawArr
            in
              {name = colName, kind = KString, prismId = idString, len = n, nullCount = nc,
               bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
               payload = packStringPayload (n, rawVec), allNullOps = NONE}
            end
        end
    end

  fun getStringNonNull (d : col_data, i : int) : string =
    case #payload d of
      PStrFlat v => Vector.sub (v, i)
    | PStrDict {dict, codes} => Vector.sub (dict, Vector.sub (codes, i))
    | _ => raise TypeMismatch ("internal: expected PString for " ^ #name d)

  fun toStringVec (d : col_data) : string vector =
    case #payload d of
      PStrFlat v => v
    | PStrDict {dict, codes} => Vector.tabulate (#len d, fn i => Vector.sub (dict, Vector.sub (codes, i)))
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PString for " ^ #name d)

  (* 6. KDate (Rata Die unboxed int vector) *)
  fun buildDateDense (colName, n, f : int -> CivilDate.t) : col_data =
    let
      val _ = checkLength n
      val v = Vector.tabulate (n, fn i => CivilDate.toRataDie (f i))
    in
      {name = colName, kind = KDate, prismId = idDate, len = n, nullCount = 0,
       bitmap = NONE, payload = PDate v, allNullOps = NONE}
    end

  fun buildDateOpt (colName, n, f : int -> CivilDate.t option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KDate, prismId = idDate, len = 0, nullCount = 0,
         bitmap = NONE, payload = PDate (Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val dataArr = Array.array (n, 0)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME dt =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Array.update (dataArr, i, CivilDate.toRataDie dt);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KDate, prismId = idDate, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KDate, prismId = idDate, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PDate (Array.vector dataArr), allNullOps = NONE}
        end
    end

  fun getDateNonNull (d : col_data, i : int) : CivilDate.t =
    case #payload d of
      PDate v => CivilDate.fromRataDie (Vector.sub (v, i))
    | _ => raise TypeMismatch ("internal: expected PDate for " ^ #name d)

  fun toDateVec (d : col_data) : CivilDate.t vector =
    case #payload d of
      PDate v => Vector.map CivilDate.fromRataDie v
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PDate for " ^ #name d)

  (* 7. KInstant *)
  fun buildInstantDense (colName, n, f : int -> DateTime.instant) : col_data =
    let
      val _ = checkLength n
      val v = Vector.tabulate (n, f)
    in
      {name = colName, kind = KInstant, prismId = idInstant, len = n, nullCount = 0,
       bitmap = NONE, payload = PInstant v, allNullOps = NONE}
    end

  fun buildInstantOpt (colName, n, f : int -> DateTime.instant option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KInstant, prismId = idInstant, len = 0, nullCount = 0,
         bitmap = NONE, payload = PInstant (Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val dataArr = Array.array (n, DateTime.unixEpochInstant)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME inst =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Array.update (dataArr, i, inst);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KInstant, prismId = idInstant, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KInstant, prismId = idInstant, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PInstant (Array.vector dataArr), allNullOps = NONE}
        end
    end

  fun getInstantNonNull (d : col_data, i : int) : DateTime.instant =
    case #payload d of
      PInstant v => Vector.sub (v, i)
    | _ => raise TypeMismatch ("internal: expected PInstant for " ^ #name d)

  fun toInstantVec (d : col_data) : DateTime.instant vector =
    case #payload d of
      PInstant v => v
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PInstant for " ^ #name d)

  (* 8. KRational *)
  fun buildRationalDense (colName, n, f : int -> Rational.t) : col_data =
    let
      val _ = checkLength n
      val v = Vector.tabulate (n, f)
    in
      {name = colName, kind = KRational, prismId = idRational, len = n, nullCount = 0,
       bitmap = NONE, payload = PRational v, allNullOps = NONE}
    end

  fun buildRationalOpt (colName, n, f : int -> Rational.t option) : col_data =
    let
      val _ = checkLength n
    in
      if n = 0 then
        {name = colName, kind = KRational, prismId = idRational, len = 0, nullCount = 0,
         bitmap = NONE, payload = PRational (Vector.fromList []), allNullOps = NONE}
      else
        let
          val nBytes = (n + 7) div 8
          val bmArr = Word8Array.array (nBytes, 0w0)
          val dataArr = Array.array (n, Rational.zero)
          val nulls = ref 0
          fun loop i =
            if i >= n then ()
            else
              (case f i of
                 NONE => nulls := !nulls + 1
               | SOME q =>
                   let
                     val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                   in
                     Array.update (dataArr, i, q);
                     Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                   end;
               loop (i + 1))
          val () = loop 0
          val nc = !nulls
        in
          if nc = n then
            {name = colName, kind = KRational, prismId = idRational, len = n, nullCount = n,
             bitmap = NONE, payload = PAllNull, allNullOps = NONE}
          else
            {name = colName, kind = KRational, prismId = idRational, len = n, nullCount = nc,
             bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
             payload = PRational (Array.vector dataArr), allNullOps = NONE}
        end
    end

  fun getRationalNonNull (d : col_data, i : int) : Rational.t =
    case #payload d of
      PRational v => Vector.sub (v, i)
    | _ => raise TypeMismatch ("internal: expected PRational for " ^ #name d)

  fun toRationalVec (d : col_data) : Rational.t vector =
    case #payload d of
      PRational v => v
    | PAllNull =>
        if #len d = 0 then Vector.fromList []
        else raise NullValue (#name d)
    | _ => raise TypeMismatch ("internal: expected PRational for " ^ #name d)

  (* ---- Generative Custom & List Prisms (Whole-Vector VecExn + AllNull) ---- *)

  fun makeGenerativePrism (k : col_kind, oh : 'a OrdHash.t) : 'a prism =
    let
      val pid = allocPrismId ()
      exception VecExn of 'a vector

      fun unwrap (e : exn) : 'a vector =
        case e of
          VecExn v => v
        | _ => raise TypeMismatch "TypeMismatch: incompatible custom column prism"

      val ops : custom_ops = CustomOps {
        cmpAt = fn (e, i, j) =>
          let val v = unwrap e
          in #compare oh (Vector.sub (v, i), Vector.sub (v, j)) end,
        cmpCross = fn (e1, i, e2, j) =>
          let val v1 = unwrap e1 and v2 = unwrap e2
          in #compare oh (Vector.sub (v1, i), Vector.sub (v2, j)) end,
        hashAt = fn (e, i) =>
          let val v = unwrap e
          in #hash oh (Vector.sub (v, i)) end,
        showAt = fn (e, i) =>
          let val v = unwrap e
          in #show oh (Vector.sub (v, i)) end,
        gather = fn (e, idxs, outLen) =>
          let
            val v = unwrap e
            val dummy = Vector.sub (v, 0)
            val gathered =
              Vector.tabulate (outLen, fn k =>
                let val idx = Vector.sub (idxs, k)
                in if idx < 0 then dummy else Vector.sub (v, idx) end)
          in
            VecExn gathered
          end,
        slice = fn (e, start, len) =>
          let
            val v = unwrap e
            val sliced = Vector.tabulate (len, fn k => Vector.sub (v, start + k))
          in
            VecExn sliced
          end,
        concat = fn chunks =>
          let
            fun findDummy [] = NONE
              | findDummy ((PCustom {exnVec, ...}, chunkLen) :: rest) =
                  if chunkLen > 0 then SOME (Vector.sub (unwrap exnVec, 0))
                  else findDummy rest
              | findDummy ((PAllNull, _) :: rest) = findDummy rest
              | findDummy (_ :: rest) = findDummy rest
          in
            case findDummy chunks of
              NONE => NONE
            | SOME dummy =>
                let
                  val pieces =
                    List.map
                      (fn (PCustom {exnVec, ...}, _) => unwrap exnVec
                        | (PAllNull, chunkLen) => Vector.tabulate (chunkLen, fn _ => dummy)
                        | _ => raise TypeMismatch "TypeMismatch: invalid custom chunk in concat")
                      chunks
                  val merged = Vector.concat pieces
                in
                  SOME (VecExn merged)
                end
          end
      }

      fun buildDense (colName, n, f : int -> 'a) : col_data =
        let
          val _ = checkLength n
        in
          if n = 0 then
            {name = colName, kind = k, prismId = pid, len = 0, nullCount = 0,
             bitmap = NONE, payload = PAllNull, allNullOps = SOME ops}
          else
            let
              val v = Vector.tabulate (n, f)
            in
              {name = colName, kind = k, prismId = pid, len = n, nullCount = 0,
               bitmap = NONE, payload = PCustom {exnVec = VecExn v, ops = ops},
               allNullOps = SOME ops}
            end
        end

      fun buildOpt (colName, n, f : int -> 'a option) : col_data =
        let
          val _ = checkLength n
        in
          if n = 0 then
            {name = colName, kind = k, prismId = pid, len = 0, nullCount = 0,
             bitmap = NONE, payload = PAllNull, allNullOps = SOME ops}
          else
            let
              val nBytes = (n + 7) div 8
              val bmArr = Word8Array.array (nBytes, 0w0)
              val tmp = Array.array (n, NONE : 'a option)
              val firstValid : 'a option ref = ref NONE
              val nulls = ref 0
              fun loop1 i =
                if i >= n then ()
                else
                  (case f i of
                     NONE => nulls := !nulls + 1
                   | SOME x =>
                       let
                         val bi = Word.toInt (Word.>> (Word.fromInt i, 0w3))
                         val mask = Word8.<< (0w1, Word.andb (Word.fromInt i, 0w7))
                       in
                         Array.update (tmp, i, SOME x);
                         (case !firstValid of NONE => firstValid := SOME x | SOME _ => ());
                         Word8Array.update (bmArr, bi, Word8.orb (Word8Array.sub (bmArr, bi), mask))
                       end;
                   loop1 (i + 1))
              val () = loop1 0
              val nc = !nulls
            in
              case !firstValid of
                NONE =>
                  (* All elements are null: O(1) AllNull sentinel, no dummy 'a needed! *)
                  {name = colName, kind = k, prismId = pid, len = n, nullCount = n,
                   bitmap = NONE, payload = PAllNull, allNullOps = SOME ops}
              | SOME dummy =>
                  let
                    val v =
                      Vector.tabulate (n, fn i =>
                        case Array.sub (tmp, i) of
                          SOME x => x
                        | NONE => dummy)
                  in
                    {name = colName, kind = k, prismId = pid, len = n, nullCount = nc,
                     bitmap = if nc = 0 then NONE else SOME (Word8Array.vector bmArr),
                     payload = PCustom {exnVec = VecExn v, ops = ops},
                     allNullOps = SOME ops}
                  end
            end
        end

      fun getNonNull (d : col_data, i : int) : 'a =
        case #payload d of
          PCustom {exnVec, ...} => Vector.sub (unwrap exnVec, i)
        | _ => raise TypeMismatch ("TypeMismatch: missing custom payload in " ^ #name d)

      fun toVec (d : col_data) : 'a vector =
        case #payload d of
          PCustom {exnVec, ...} => unwrap exnVec
        | PAllNull =>
            if #len d = 0 then Vector.fromList []
            else raise NullValue (#name d)
        | _ => raise TypeMismatch ("TypeMismatch: missing custom payload in " ^ #name d)
    in
      Prism {
        id = pid,
        kind = k,
        ordHash = oh,
        toSqlLit = NONE,
        listPrismCache = ref NONE,
        buildDense = buildDense,
        buildOpt = buildOpt,
        getNonNull = getNonNull,
        toVec = toVec,
        allNullOps = SOME ops
      }
    end

  (* ---- Built-in Singleton Prisms ---- *)

  val intPrism : int prism = Prism {
    id = idInt,
    kind = KInt,
    ordHash = OrdHash.int,
    toSqlLit = SOME SLInt,
    listPrismCache = ref NONE,
    buildDense = buildIntDense,
    buildOpt = buildIntOpt,
    getNonNull = getIntNonNull,
    toVec = toIntVec,
    allNullOps = NONE
  }

  val int64Prism : Int64.int prism = Prism {
    id = idInt64,
    kind = KInt64,
    ordHash = OrdHash.int64,
    toSqlLit = SOME SLInt64,
    listPrismCache = ref NONE,
    buildDense = buildInt64Dense,
    buildOpt = buildInt64Opt,
    getNonNull = getInt64NonNull,
    toVec = toInt64Vec,
    allNullOps = NONE
  }

  val realPrism : real prism = Prism {
    id = idReal,
    kind = KReal,
    ordHash = OrdHash.realTotal,
    toSqlLit = SOME SLReal,
    listPrismCache = ref NONE,
    buildDense = buildRealDense,
    buildOpt = buildRealOpt,
    getNonNull = getRealNonNull,
    toVec = toRealBoxedVec,
    allNullOps = NONE
  }

  val boolPrism : bool prism = Prism {
    id = idBool,
    kind = KBool,
    ordHash = OrdHash.bool,
    toSqlLit = SOME SLBool,
    listPrismCache = ref NONE,
    buildDense = buildBoolDense,
    buildOpt = buildBoolOpt,
    getNonNull = getBoolNonNull,
    toVec = toBoolVec,
    allNullOps = NONE
  }

  val stringPrism : string prism = Prism {
    id = idString,
    kind = KString,
    ordHash = OrdHash.string,
    toSqlLit = SOME SLStr,
    listPrismCache = ref NONE,
    buildDense = buildStringDense,
    buildOpt = buildStringOpt,
    getNonNull = getStringNonNull,
    toVec = toStringVec,
    allNullOps = NONE
  }

  val datePrism : CivilDate.t prism = Prism {
    id = idDate,
    kind = KDate,
    ordHash = OrdHash.civilDate,
    toSqlLit = SOME SLDate,
    listPrismCache = ref NONE,
    buildDense = buildDateDense,
    buildOpt = buildDateOpt,
    getNonNull = getDateNonNull,
    toVec = toDateVec,
    allNullOps = NONE
  }

  val instantPrism : DateTime.instant prism = Prism {
    id = idInstant,
    kind = KInstant,
    ordHash = OrdHash.instant,
    toSqlLit = NONE,
    listPrismCache = ref NONE,
    buildDense = buildInstantDense,
    buildOpt = buildInstantOpt,
    getNonNull = getInstantNonNull,
    toVec = toInstantVec,
    allNullOps = NONE
  }

  val rationalPrism : Rational.t prism = Prism {
    id = idRational,
    kind = KRational,
    ordHash = OrdHash.rational,
    toSqlLit = NONE,
    listPrismCache = ref NONE,
    buildDense = buildRationalDense,
    buildOpt = buildRationalOpt,
    getNonNull = getRationalNonNull,
    toVec = toRationalVec,
    allNullOps = NONE
  }

  (* ---- Public Witness Constructors & Metadata ---- *)

  fun int s = {name = s, prism = intPrism}
  fun int64 s = {name = s, prism = int64Prism}
  fun real s = {name = s, prism = realPrism}
  fun bool s = {name = s, prism = boolPrism}
  fun string s = {name = s, prism = stringPrism}
  fun date s = {name = s, prism = datePrism}
  fun instant s = {name = s, prism = instantPrism}
  fun rational s = {name = s, prism = rationalPrism}

  fun listOf (colName : string, elemCol : 'a col) : 'a list col =
    let
      val Prism p = #prism elemCol
      val lp =
        case !(#listPrismCache p) of
          SOME cached => cached
        | NONE =>
            let
              val created = makeGenerativePrism (KList (#kind p), OrdHash.list (#ordHash p))
            in
              #listPrismCache p := SOME created;
              created
            end
    in
      {name = colName, prism = lp}
    end

  fun customTyped {name = colName : string, typeName : string, ordHash = oh : 'a OrdHash.t} : 'a col =
    {name = colName, prism = makeGenerativePrism (KCustom typeName, oh)}

  fun custom {name = colName : string, ordHash = oh : 'a OrdHash.t} : 'a col =
    customTyped {name = colName, typeName = "custom", ordHash = oh}

  fun rename (c : 'a col, newName : string) : 'a col =
    {name = newName, prism = #prism c}

  fun renameAny (c : any_col, newName : string) : any_col =
    {name = newName, kind = #kind c, prismId = #prismId c, allNullOps = #allNullOps c}

  fun any (c : 'a col) : any_col =
    let
      val Prism p = #prism c
    in
      {name = #name c, kind = #kind p, prismId = #id p, allNullOps = #allNullOps p}
    end

  fun name (c : 'a col) : string = #name c
  fun anyName (c : any_col) : string = #name c
  fun kind (c : 'a col) : col_kind = let val Prism p = #prism c in #kind p end
  fun anyKind (c : any_col) : col_kind = #kind c
  fun ordHash (c : 'a col) : 'a OrdHash.t = let val Prism p = #prism c in #ordHash p end
  fun prismId (c : 'a col) : int = let val Prism p = #prism c in #id p end
  fun anyPrismId (c : any_col) : int = #prismId c

  (* ---- Building & Reading Column Data ---- *)

  fun tabulate (c : 'a col) (n : int) (f : int -> 'a) : col_data =
    let val Prism p = #prism c
    in #buildDense p (#name c, n, f) end

  fun tabulateOpt (c : 'a col) (n : int) (f : int -> 'a option) : col_data =
    let val Prism p = #prism c
    in #buildOpt p (#name c, n, f) end

  fun fromVector (c : 'a col) (v : 'a vector) : col_data =
    tabulate c (Vector.length v) (fn i => Vector.sub (v, i))

  fun fromOptVector (c : 'a col) (v : 'a option vector) : col_data =
    tabulateOpt c (Vector.length v) (fn i => Vector.sub (v, i))

  fun fromList (c : 'a col) (xs : 'a list) : col_data =
    let
      val n = List.length xs
      val cur = ref xs
      fun next _ =
        case !cur of
          x :: rest => (cur := rest; x)
        | [] => raise Subscript
    in
      tabulate c n next
    end

  fun fromOptList (c : 'a col) (xs : 'a option list) : col_data =
    let
      val n = List.length xs
      val cur = ref xs
      fun next _ =
        case !cur of
          x :: rest => (cur := rest; x)
        | [] => raise Subscript
    in
      tabulateOpt c n next
    end

  fun fromRealVector (c : real col) (v : RealVector.vector) : col_data =
    let
      val Prism p = #prism c
    in
      if #id p = idReal then
        {name = #name c, kind = KReal, prismId = idReal,
         len = RealVector.length v, nullCount = 0, bitmap = NONE,
         payload = PReal v, allNullOps = NONE}
      else
        #buildDense p (#name c, RealVector.length v, fn i => RealVector.sub (v, i))
    end

  fun dataName (d : col_data) : string = #name d
  fun dataKind (d : col_data) : col_kind = #kind d
  fun dataLen (d : col_data) : int = #len d
  fun hasNulls (d : col_data) : bool = #nullCount d > 0
  fun nullCount (d : col_data) : int = #nullCount d

  fun isNullAt (d : col_data, i : int) : bool =
    if i < 0 orelse i >= #len d then raise Subscript
    else if #nullCount d = 0 then false
    else if #nullCount d = #len d then true
    else
      case #bitmap d of
        NONE => false
      | SOME bm => not (bitTest (bm, i))

  fun get (c : 'a col) (d : col_data, i : int) : 'a =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if i < 0 orelse i >= #len d then
        raise Subscript
      else if isNullAt (d, i) then
        raise NullValue (#name d)
      else
        #getNonNull p (d, i)
    end

  fun getOpt (c : 'a col) (d : col_data, i : int) : 'a option =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if i < 0 orelse i >= #len d then
        raise Subscript
      else if isNullAt (d, i) then
        NONE
      else
        SOME (#getNonNull p (d, i))
    end

  fun toVector (c : 'a col) (d : col_data) : 'a vector =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if #nullCount d > 0 then
        raise NullValue (#name d)
      else
        #toVec p d
    end

  fun toRealVector (c : real col) (d : col_data) : RealVector.vector =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if #nullCount d > 0 then
        raise NullValue (#name d)
      else
        case #payload d of
          PReal rv => rv
        | PAllNull =>
            if #len d = 0 then RealVector.fromList []
            else raise NullValue (#name d)
        | _ =>
            let val v = #toVec p d
            in RealVector.tabulate (Vector.length v, fn i => Vector.sub (v, i)) end
    end

  fun toOptVector (c : 'a col) (d : col_data) : 'a option vector =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if #nullCount d = 0 then
        let val v = #toVec p d
        in Vector.tabulate (#len d, fn i => SOME (Vector.sub (v, i))) end
      else if #nullCount d = #len d then
        Vector.tabulate (#len d, fn _ => NONE)
      else
        Vector.tabulate (#len d, fn i =>
          if isNullAt (d, i) then NONE else SOME (#getNonNull p (d, i)))
    end

  fun toList (c : 'a col) (d : col_data) : 'a list =
    let
      val v = toVector c d
    in
      Vector.foldr (op ::) [] v
    end

  fun toOptList (c : 'a col) (d : col_data) : 'a option list =
    let
      val v = toOptVector c d
    in
      Vector.foldr (op ::) [] v
    end

  fun showOptAt (d : col_data, i : int) : string option =
    if isNullAt (d, i) then NONE
    else
      SOME (case #payload d of
              PInt v => #show OrdHash.int (Vector.sub (v, i))
            | PInt64 v => #show OrdHash.int64 (Int64Vector.sub (v, i))
            | PReal v => #show OrdHash.realTotal (RealVector.sub (v, i))
            | PBool v => if bitTest (v, i) then "true" else "false"
            | PStrFlat v => Vector.sub (v, i)
            | PStrDict {dict, codes} => Vector.sub (dict, Vector.sub (codes, i))
            | PDate v => #show OrdHash.civilDate (CivilDate.fromRataDie (Vector.sub (v, i)))
            | PInstant v => #show OrdHash.instant (Vector.sub (v, i))
            | PRational v => #show OrdHash.rational (Vector.sub (v, i))
            | PCustom {exnVec, ops = CustomOps ops} => #showAt ops (exnVec, i)
            | PAllNull => "NULL")

  fun showAt (d : col_data, i : int) : string =
    case showOptAt (d, i) of
      NONE => "NULL"
    | SOME s => s

  (* ---- Internal Inspection & Direct Constructors ---- *)

  fun toRepr (p : payload) : repr =
    case p of
      PInt v => RInt v
    | PInt64 v => RInt64 v
    | PReal v => RReal v
    | PBool v => RBool v
    | PStrFlat v => RStrFlat v
    | PStrDict dc => RStrDict dc
    | PDate v => RDate v
    | PInstant v => RInstant v
    | PRational v => RRational v
    | PCustom {exnVec, ...} => RCustom exnVec
    | PAllNull => RAllNull

  fun inspect (d : col_data) = {
    name = #name d,
    kind = #kind d,
    prismId = #prismId d,
    len = #len d,
    nullCount = #nullCount d,
    bitmap = #bitmap d,
    repr = toRepr (#payload d)
  }

  fun dataPrismId (d : col_data) : int = #prismId d

  fun renameData (d : col_data, newName : string) : col_data =
    {name = newName, kind = #kind d, prismId = #prismId d, len = #len d,
     nullCount = #nullCount d, bitmap = #bitmap d, payload = #payload d,
     allNullOps = #allNullOps d}

  fun dataMatches (d1 : col_data, d2 : col_data) : bool =
    #prismId d1 = #prismId d2

  fun anyMatchesData (c : any_col, d : col_data) : bool =
    #prismId c = #prismId d

  fun toSqlLitFn (c : 'a col) : ('a -> sql_lit) option =
    let val Prism p = #prism c in #toSqlLit p end

  fun toSqlLitAt (d : col_data, i : int) : sql_lit =
    if isNullAt (d, i) then SLNull
    else
      case #payload d of
        PInt v => SLInt (Vector.sub (v, i))
      | PInt64 v => SLInt64 (Int64Vector.sub (v, i))
      | PReal v => SLReal (RealVector.sub (v, i))
      | PBool v => SLBool (bitTest (v, i))
      | PStrFlat v => SLStr (Vector.sub (v, i))
      | PStrDict {dict, codes} => SLStr (Vector.sub (dict, Vector.sub (codes, i)))
      | PDate v => SLDate (CivilDate.fromRataDie (Vector.sub (v, i)))
      | PAllNull => SLNull
      | _ => raise TypeMismatch ("Column '" ^ #name d ^ "' (" ^ kindToString (#kind d) ^ ") is not SQL-representable")

  fun nullBitmap (d : col_data) : Word8Vector.vector option =
    if #nullCount d = 0 then NONE
    else if #nullCount d = #len d then
      SOME (Word8Vector.tabulate ((#len d + 7) div 8, fn _ => 0w0))
    else
      #bitmap d

  fun makeAllNull (c : any_col, n : int) : col_data =
    let val _ = checkLength n
    in
      {name = #name c, kind = #kind c, prismId = #prismId c, len = n, nullCount = n,
       bitmap = NONE, payload = PAllNull, allNullOps = #allNullOps c}
    end

  fun makeAllNullLike (d : col_data, newName : string, n : int) : col_data =
    let val _ = checkLength n
    in
      {name = newName, kind = #kind d, prismId = #prismId d, len = n, nullCount = n,
       bitmap = NONE, payload = PAllNull, allNullOps = #allNullOps d}
    end

  fun makeEmptyLike (d : col_data, newName : string) : col_data =
    makeAllNullLike (d, newName, 0)

  fun fromIntVecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = Vector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KInt, prismId = idInt, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KInt, prismId = idInt, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PInt v, allNullOps = NONE}
    end

  fun fromInt64VecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = Int64Vector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KInt64, prismId = idInt64, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KInt64, prismId = idInt64, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PInt64 v, allNullOps = NONE}
    end

  fun fromRealVecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = RealVector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KReal, prismId = idReal, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KReal, prismId = idReal, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PReal v, allNullOps = NONE}
    end

  fun fromBoolBytesOpt (colName, bytes, n, bmOpt, nc) : col_data =
    if nc = n andalso n > 0 then
      {name = colName, kind = KBool, prismId = idBool, len = n, nullCount = n,
       bitmap = NONE, payload = PAllNull, allNullOps = NONE}
    else
      {name = colName, kind = KBool, prismId = idBool, len = n, nullCount = nc,
       bitmap = if nc = 0 then NONE else bmOpt, payload = PBool bytes, allNullOps = NONE}

  fun fromStringVecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = Vector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KString, prismId = idString, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KString, prismId = idString, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PStrFlat v, allNullOps = NONE}
    end

  fun fromStringDictOpt (colName, dict, codes, bmOpt, nc) : col_data =
    let val n = Vector.length codes
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KString, prismId = idString, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KString, prismId = idString, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt,
         payload = PStrDict {dict = dict, codes = codes}, allNullOps = NONE}
    end

  fun fromDateVecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = Vector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KDate, prismId = idDate, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KDate, prismId = idDate, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PDate v, allNullOps = NONE}
    end

  fun fromInstantVecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = Vector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KInstant, prismId = idInstant, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KInstant, prismId = idInstant, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PInstant v, allNullOps = NONE}
    end

  fun fromRationalVecOpt (colName, v, bmOpt, nc) : col_data =
    let val n = Vector.length v
    in
      if nc = n andalso n > 0 then
        {name = colName, kind = KRational, prismId = idRational, len = n, nullCount = n,
         bitmap = NONE, payload = PAllNull, allNullOps = NONE}
      else
        {name = colName, kind = KRational, prismId = idRational, len = n, nullCount = nc,
         bitmap = if nc = 0 then NONE else bmOpt, payload = PRational v, allNullOps = NONE}
    end

  (* ---- Bulk Gather, Slice, Concat ---- *)

  fun gather (d : col_data, idxs : int vector) : col_data =
    let
      val m = Vector.length idxs
      val n = #len d
    in
      if m = 0 then
        makeEmptyLike (d, #name d)
      else if #nullCount d = n then
        (Vector.app (fn idx => if idx >= n then raise Subscript else ()) idxs;
         makeAllNullLike (d, #name d, m))
      else
        let
          val (bmOpt, nc) =
            if #nullCount d = 0 then
              buildBitmap (m, fn k =>
                let val idx = Vector.sub (idxs, k)
                in if idx >= n then raise Subscript else idx >= 0 end)
            else
              buildBitmap (m, fn k =>
                let val idx = Vector.sub (idxs, k)
                in if idx < 0 then false
                   else if idx >= n then raise Subscript
                   else not (isNullAt (d, idx))
                end)
        in
          if nc = m then
            makeAllNullLike (d, #name d, m)
          else
            let
              val newPayload =
                case #payload d of
                  PInt v =>
                    PInt (Vector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then 0 else Vector.sub (v, idx) end))
                | PInt64 v =>
                    PInt64 (Int64Vector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then 0 : Int64.int else Int64Vector.sub (v, idx) end))
                | PReal v =>
                    PReal (RealVector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then 0.0 else RealVector.sub (v, idx) end))
                | PBool v =>
                    PBool (packBoolFn (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then false else bitTest (v, idx) end))
                | PStrFlat v =>
                    PStrFlat (Vector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then "" else Vector.sub (v, idx) end))
                | PStrDict {dict, codes} =>
                    PStrDict {
                      dict = dict,
                      codes = Vector.tabulate (m, fn k =>
                        let val idx = Vector.sub (idxs, k)
                        in if idx < 0 then 0 else Vector.sub (codes, idx) end)
                    }
                | PDate v =>
                    PDate (Vector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then 0 else Vector.sub (v, idx) end))
                | PInstant v =>
                    PInstant (Vector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then DateTime.unixEpochInstant else Vector.sub (v, idx) end))
                | PRational v =>
                    PRational (Vector.tabulate (m, fn k =>
                      let val idx = Vector.sub (idxs, k)
                      in if idx < 0 then Rational.zero else Vector.sub (v, idx) end))
                | PCustom {exnVec, ops = cOps as CustomOps ops} =>
                    PCustom {exnVec = #gather ops (exnVec, idxs, m), ops = cOps}
                | PAllNull => PAllNull
            in
              {name = #name d, kind = #kind d, prismId = #prismId d, len = m,
               nullCount = nc, bitmap = bmOpt, payload = newPayload,
               allNullOps = #allNullOps d}
            end
        end
    end

  fun gatherList (d : col_data, idxs : int list) : col_data =
    gather (d, Vector.fromList idxs)

  fun slice (d : col_data, start : int, len : int) : col_data =
    let
      val n = #len d
    in
      if start < 0 orelse len < 0 orelse start > n orelse len > n - start then
        raise Subscript
      else if len = 0 then
        makeEmptyLike (d, #name d)
      else if start = 0 andalso len = n then
        d
      else if #nullCount d = n then
        makeAllNullLike (d, #name d, len)
      else
        let
          val (bmOpt, nc) =
            if #nullCount d = 0 then (NONE, 0)
            else buildBitmap (len, fn k => not (isNullAt (d, start + k)))
        in
          if nc = len then
            makeAllNullLike (d, #name d, len)
          else
            let
              val newPayload =
                case #payload d of
                  PInt v => PInt (Vector.tabulate (len, fn k => Vector.sub (v, start + k)))
                | PInt64 v => PInt64 (Int64Vector.tabulate (len, fn k => Int64Vector.sub (v, start + k)))
                | PReal v => PReal (RealVector.tabulate (len, fn k => RealVector.sub (v, start + k)))
                | PBool v => PBool (packBoolFn (len, fn k => bitTest (v, start + k)))
                | PStrFlat v => PStrFlat (Vector.tabulate (len, fn k => Vector.sub (v, start + k)))
                | PStrDict {dict, codes} =>
                    PStrDict {dict = dict, codes = Vector.tabulate (len, fn k => Vector.sub (codes, start + k))}
                | PDate v => PDate (Vector.tabulate (len, fn k => Vector.sub (v, start + k)))
                | PInstant v => PInstant (Vector.tabulate (len, fn k => Vector.sub (v, start + k)))
                | PRational v => PRational (Vector.tabulate (len, fn k => Vector.sub (v, start + k)))
                | PCustom {exnVec, ops = cOps as CustomOps ops} =>
                    PCustom {exnVec = #slice ops (exnVec, start, len), ops = cOps}
                | PAllNull => PAllNull
            in
              {name = #name d, kind = #kind d, prismId = #prismId d, len = len,
               nullCount = nc, bitmap = bmOpt, payload = newPayload,
               allNullOps = #allNullOps d}
            end
        end
    end

  fun concat (outName : string, ds : col_data list) : col_data =
    case ds of
      [] => raise Fail "RelColInternal.concat: empty column list"
    | first :: rest =>
        let
          val pid = #prismId first
          val k = #kind first
          val _ =
            List.app (fn d =>
              if #prismId d <> pid then
                raise TypeMismatch (mismatchMsg (outName, k, d))
              else ()) rest
          val totalLen = List.foldl (fn (d, acc) => acc + #len d) 0 ds
          val totalNulls = List.foldl (fn (d, acc) => acc + #nullCount d) 0 ds
        in
          if totalLen = 0 then
            makeEmptyLike (first, outName)
          else if totalNulls = totalLen then
            makeAllNullLike (first, outName, totalLen)
          else
            let
              val (bmOpt, nc) =
                if totalNulls = 0 then (NONE, 0)
                else
                  let
                    val nBytes = (totalLen + 7) div 8
                    val arr = Word8Array.array (nBytes, 0w0)
                    val nulls = ref 0
                    fun fillChunk (_, []) = ()
                      | fillChunk (offset, d :: rem) =
                          let
                            val dn = #len d
                            fun go i =
                              if i >= dn then ()
                              else
                                (if isNullAt (d, i) then
                                   nulls := !nulls + 1
                                 else
                                   let
                                     val g = offset + i
                                     val bi = Word.toInt (Word.>> (Word.fromInt g, 0w3))
                                     val mask = Word8.<< (0w1, Word.andb (Word.fromInt g, 0w7))
                                   in
                                     Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask))
                                   end;
                                 go (i + 1))
                          in
                            go 0;
                            fillChunk (offset + dn, rem)
                          end
                    val () = fillChunk (0, ds)
                  in
                    (SOME (Word8Array.vector arr), !nulls)
                  end
              val mergedPayload =
                if pid = idInt then
                  PInt (Vector.concat (List.map (fn d =>
                    case #payload d of
                      PInt v => v
                    | PAllNull => Vector.tabulate (#len d, fn _ => 0)
                    | _ => raise TypeMismatch "concat PInt") ds))
                else if pid = idInt64 then
                  PInt64 (Int64Vector.concat (List.map (fn d =>
                    case #payload d of
                      PInt64 v => v
                    | PAllNull => Int64Vector.tabulate (#len d, fn _ => 0 : Int64.int)
                    | _ => raise TypeMismatch "concat PInt64") ds))
                else if pid = idReal then
                  PReal (RealVector.concat (List.map (fn d =>
                    case #payload d of
                      PReal v => v
                    | PAllNull => RealVector.tabulate (#len d, fn _ => 0.0)
                    | _ => raise TypeMismatch "concat PReal") ds))
                else if pid = idBool then
                  let
                    val nBytes = (totalLen + 7) div 8
                    val arr = Word8Array.array (nBytes, 0w0)
                    fun fillBool (_, []) = ()
                      | fillBool (offset, d :: rem) =
                          let
                            val dn = #len d
                            val () =
                              case #payload d of
                                PBool v =>
                                  let
                                    fun go i =
                                      if i >= dn then ()
                                      else
                                        (if bitTest (v, i) then
                                           let
                                             val g = offset + i
                                             val bi = Word.toInt (Word.>> (Word.fromInt g, 0w3))
                                             val mask = Word8.<< (0w1, Word.andb (Word.fromInt g, 0w7))
                                           in
                                             Word8Array.update (arr, bi, Word8.orb (Word8Array.sub (arr, bi), mask))
                                           end
                                         else ();
                                         go (i + 1))
                                  in
                                    go 0
                                  end
                              | PAllNull => ()
                              | _ => raise TypeMismatch "concat PBool"
                          in
                            fillBool (offset + dn, rem)
                          end
                    val () = fillBool (0, ds)
                  in
                    PBool (Word8Array.vector arr)
                  end
                else if pid = idString then
                  let
                    val flatChunks =
                      List.map (fn d =>
                        case #payload d of
                          PStrFlat v => v
                        | PStrDict {dict, codes} =>
                            Vector.tabulate (#len d, fn i => Vector.sub (dict, Vector.sub (codes, i)))
                        | PAllNull => Vector.tabulate (#len d, fn _ => "")
                        | _ => raise TypeMismatch "concat PString") ds
                    val merged = Vector.concat flatChunks
                  in
                    packStringPayload (totalLen, merged)
                  end
                else if pid = idDate then
                  PDate (Vector.concat (List.map (fn d =>
                    case #payload d of
                      PDate v => v
                    | PAllNull => Vector.tabulate (#len d, fn _ => 0)
                    | _ => raise TypeMismatch "concat PDate") ds))
                else if pid = idInstant then
                  PInstant (Vector.concat (List.map (fn d =>
                    case #payload d of
                      PInstant v => v
                    | PAllNull => Vector.tabulate (#len d, fn _ => DateTime.unixEpochInstant)
                    | _ => raise TypeMismatch "concat PInstant") ds))
                else if pid = idRational then
                  PRational (Vector.concat (List.map (fn d =>
                    case #payload d of
                      PRational v => v
                    | PAllNull => Vector.tabulate (#len d, fn _ => Rational.zero)
                    | _ => raise TypeMismatch "concat PRational") ds))
                else
                  let
                    fun findOps [] = NONE
                      | findOps (d :: rem) =
                          case #allNullOps d of
                            SOME ops => SOME ops
                          | NONE =>
                              case #payload d of
                                PCustom {ops, ...} => SOME ops
                              | _ => findOps rem
                  in
                    case findOps ds of
                      SOME (cOps as CustomOps ops) =>
                        (case #concat ops (List.map (fn d => (#payload d, #len d)) ds) of
                           NONE => PAllNull
                         | SOME exnVec => PCustom {exnVec = exnVec, ops = cOps})
                    | NONE => PAllNull
                  end
            in
              {name = outName, kind = k, prismId = pid, len = totalLen,
               nullCount = nc, bitmap = bmOpt, payload = mergedPayload,
               allNullOps = #allNullOps first}
            end
        end

  fun fillNullWithConst (c : 'a col, fillVal : 'a, d : col_data) : col_data =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if #nullCount d = 0 then
        d
      else
        #buildDense p (#name d, #len d, fn i =>
          if isNullAt (d, i) then fillVal else #getNonNull p (d, i))
    end

  (* ---- Ordering, Equality, Hashing, NaN Checks ---- *)

  fun cmpNonNullSame (d : col_data, i : int, j : int, strict : bool) : order =
    case #payload d of
      PInt v => Int.compare (Vector.sub (v, i), Vector.sub (v, j))
    | PInt64 v => Int64.compare (Int64Vector.sub (v, i), Int64Vector.sub (v, j))
    | PReal v =>
        let val x = RealVector.sub (v, i) and y = RealVector.sub (v, j)
        in
          if strict then #compare OrdHash.realStrict (x, y)
          else #compare OrdHash.realTotal (x, y)
        end
    | PBool v => #compare OrdHash.bool (bitTest (v, i), bitTest (v, j))
    | PStrFlat v => String.compare (Vector.sub (v, i), Vector.sub (v, j))
    | PStrDict {dict, codes} =>
        let val ci = Vector.sub (codes, i) and cj = Vector.sub (codes, j)
        in if ci = cj then EQUAL
           else String.compare (Vector.sub (dict, ci), Vector.sub (dict, cj))
        end
    | PDate v => Int.compare (Vector.sub (v, i), Vector.sub (v, j))
    | PInstant v => DateTime.compareInstant (Vector.sub (v, i), Vector.sub (v, j))
    | PRational v => Rational.compare (Vector.sub (v, i), Vector.sub (v, j))
    | PCustom {exnVec, ops = CustomOps ops} => #cmpAt ops (exnVec, i, j)
    | PAllNull => EQUAL

  fun cmpAtImpl (d : col_data, i : int, j : int, strict : bool) : order =
    case (isNullAt (d, i), isNullAt (d, j)) of
      (true, true) => EQUAL
    | (true, false) => LESS
    | (false, true) => GREATER
    | (false, false) => cmpNonNullSame (d, i, j, strict)

  fun cmpAt (d : col_data, i : int, j : int) : order = cmpAtImpl (d, i, j, false)
  fun cmpAtStrict (d : col_data, i : int, j : int) : order = cmpAtImpl (d, i, j, true)

  fun cmpCrossImpl (d1 : col_data, i : int, d2 : col_data, j : int, strict : bool) : order =
    if #prismId d1 <> #prismId d2 then
      raise TypeMismatch (mismatchMsg (#name d1, #kind d1, d2))
    else
      case (isNullAt (d1, i), isNullAt (d2, j)) of
        (true, true) => EQUAL
      | (true, false) => LESS
      | (false, true) => GREATER
      | (false, false) =>
          (case (#payload d1, #payload d2) of
             (PInt v1, PInt v2) => Int.compare (Vector.sub (v1, i), Vector.sub (v2, j))
           | (PInt64 v1, PInt64 v2) => Int64.compare (Int64Vector.sub (v1, i), Int64Vector.sub (v2, j))
           | (PReal v1, PReal v2) =>
               let val x = RealVector.sub (v1, i) and y = RealVector.sub (v2, j)
               in
                 if strict then #compare OrdHash.realStrict (x, y)
                 else #compare OrdHash.realTotal (x, y)
               end
           | (PBool v1, PBool v2) => #compare OrdHash.bool (bitTest (v1, i), bitTest (v2, j))
           | (PStrFlat v1, PStrFlat v2) => String.compare (Vector.sub (v1, i), Vector.sub (v2, j))
           | (PStrFlat v1, PStrDict {dict, codes}) =>
               String.compare (Vector.sub (v1, i), Vector.sub (dict, Vector.sub (codes, j)))
           | (PStrDict {dict, codes}, PStrFlat v2) =>
               String.compare (Vector.sub (dict, Vector.sub (codes, i)), Vector.sub (v2, j))
           | (PStrDict {dict = dA, codes = cA}, PStrDict {dict = dB, codes = cB}) =>
               String.compare (Vector.sub (dA, Vector.sub (cA, i)), Vector.sub (dB, Vector.sub (cB, j)))
           | (PDate v1, PDate v2) => Int.compare (Vector.sub (v1, i), Vector.sub (v2, j))
           | (PInstant v1, PInstant v2) => DateTime.compareInstant (Vector.sub (v1, i), Vector.sub (v2, j))
           | (PRational v1, PRational v2) => Rational.compare (Vector.sub (v1, i), Vector.sub (v2, j))
           | (PCustom {exnVec = e1, ops = CustomOps ops}, PCustom {exnVec = e2, ...}) =>
               #cmpCross ops (e1, i, e2, j)
           | _ => raise TypeMismatch (mismatchMsg (#name d1, #kind d1, d2)))

  fun cmpCross (d1, i, d2, j) = cmpCrossImpl (d1, i, d2, j, false)
  fun cmpCrossStrict (d1, i, d2, j) = cmpCrossImpl (d1, i, d2, j, true)

  fun equalAt (d1 : col_data, i : int, d2 : col_data, j : int) : bool =
    cmpCrossImpl (d1, i, d2, j, false) = EQUAL

  fun equalAt2v (d1 : col_data, i : int, d2 : col_data, j : int) : bool =
    if #prismId d1 <> #prismId d2 then
      raise TypeMismatch (mismatchMsg (#name d1, #kind d1, d2))
    else if isNullAt (d1, i) orelse isNullAt (d2, j) then
      false
    else
      cmpCrossImpl (d1, i, d2, j, false) = EQUAL

  val nullCellHash : word = Word.fromLarge (0wx6A09E667F3BCC908 : Word64.word)

  fun hashAtImpl (d : col_data, i : int, strict : bool) : word =
    if isNullAt (d, i) then nullCellHash
    else
      case #payload d of
        PInt v => #hash OrdHash.int (Vector.sub (v, i))
      | PInt64 v => #hash OrdHash.int64 (Int64Vector.sub (v, i))
      | PReal v =>
          let val x = RealVector.sub (v, i)
          in
            if strict then #hash OrdHash.realStrict x
            else #hash OrdHash.realTotal x
          end
      | PBool v => #hash OrdHash.bool (bitTest (v, i))
      | PStrFlat v => #hash OrdHash.string (Vector.sub (v, i))
      | PStrDict {dict, codes} => #hash OrdHash.string (Vector.sub (dict, Vector.sub (codes, i)))
      | PDate v => #hash OrdHash.int (Vector.sub (v, i))
      | PInstant v => #hash OrdHash.instant (Vector.sub (v, i))
      | PRational v => #hash OrdHash.rational (Vector.sub (v, i))
      | PCustom {exnVec, ops = CustomOps ops} => #hashAt ops (exnVec, i)
      | PAllNull => nullCellHash

  fun hashAt (d, i) = hashAtImpl (d, i, false)
  fun hashAtStrict (d, i) = hashAtImpl (d, i, true)

  fun isNanAt (d : col_data, i : int) : bool =
    if isNullAt (d, i) then false
    else
      case #payload d of
        PReal v => Real.isNan (RealVector.sub (v, i))
      | _ => false

  fun hasNan (d : col_data) : bool =
    case #payload d of
      PReal v =>
        let
          val n = RealVector.length v
          fun loop i =
            if i >= n then false
            else if not (isNullAt (d, i)) andalso Real.isNan (RealVector.sub (v, i)) then true
            else loop (i + 1)
        in
          loop 0
        end
    | _ => false

  (* ---- Typed Polymorphic Closures for Agg / Win / Explode ---- *)

  fun makeGroupCollector (outCol : 'a list col, srcCol : 'a col)
        : col_data * int vector vector -> col_data =
    fn (srcData, groups) =>
      let
        val Prism sp = #prism srcCol
        val _ =
          if #id sp <> #prismId srcData then
            raise TypeMismatch (mismatchMsg (#name srcCol, #kind sp, srcData))
          else ()
        val ng = Vector.length groups
      in
        tabulate outCol ng (fn gIdx =>
          let
            val idxs = Vector.sub (groups, gIdx)
            val m = Vector.length idxs
            fun build (k, acc) =
              if k < 0 then acc
              else
                let val rowIdx = Vector.sub (idxs, k)
                in
                  if isNullAt (srcData, rowIdx) then build (k - 1, acc)
                  else build (k - 1, #getNonNull sp (srcData, rowIdx) :: acc)
                end
          in
            build (m - 1, [])
          end)
      end

  fun makeGroupFolderOptMask {out : 'b col, src : 'a col, init : 'b, step : 'a * 'b -> 'b}
        : col_data * int vector vector * bool vector option -> col_data =
    fn (srcData, groups, maskOpt) =>
      let
        val Prism sp = #prism src
        val _ =
          if #id sp <> #prismId srcData then
            raise TypeMismatch (mismatchMsg (#name src, #kind sp, srcData))
          else ()
        val ng = Vector.length groups
      in
        tabulate out ng (fn gIdx =>
          let
            val idxs = Vector.sub (groups, gIdx)
            val m = Vector.length idxs
            fun go (k, acc) =
              if k >= m then acc
              else
                let
                  val rowIdx = Vector.sub (idxs, k)
                  val pass =
                    case maskOpt of
                      NONE => true
                    | SOME mask => Vector.sub (mask, rowIdx)
                in
                  if not pass orelse isNullAt (srcData, rowIdx) then
                    go (k + 1, acc)
                  else
                    go (k + 1, step (#getNonNull sp (srcData, rowIdx), acc))
                end
          in
            go (0, init)
          end)
      end

  fun makeGroupFolder spec =
    let val f = makeGroupFolderOptMask spec
    in fn (srcData, groups) => f (srcData, groups, NONE) end

  fun makeLagCol {out : 'a col, src : 'a col, offset : int, default : 'a option, isLead : bool}
        : col_data * (int * int) vector * int -> col_data =
    fn (srcData, partRanges, totalRows) =>
      let
        val Prism sp = #prism src
        val Prism outP = #prism out
        val _ =
          if #id sp <> #prismId srcData then
            raise TypeMismatch (mismatchMsg (#name src, #kind sp, srcData))
          else ()
        fun targetInRange (i : int, start : int, endIdx : int) : int option =
          if isLead then
            if offset >= start - i andalso offset < endIdx - i then SOME (i + offset)
            else NONE
          else
            if offset <= i - start andalso offset > i - endIdx then SOME (i - offset)
            else NONE
      in
        case (default, #id outP = #id sp) of
          (NONE, true) =>
            (* Pure unboxed gather with -1 sentinel for out-of-partition slots! *)
            let
              val idxs = Array.array (totalRows, ~1)
              val nParts = Vector.length partRanges
              fun fillPart p =
                if p >= nParts then ()
                else
                  let
                    val (start, len) = Vector.sub (partRanges, p)
                    val endIdx = start + len
                    fun fillRow i =
                      if i >= endIdx then ()
                      else
                        (case targetInRange (i, start, endIdx) of
                           SOME target => Array.update (idxs, i, target)
                         | NONE => ();
                         fillRow (i + 1))
                  in
                    fillRow start;
                    fillPart (p + 1)
                  end
              val () = fillPart 0
            in
              renameData (gather (srcData, Array.vector idxs), #name out)
            end
        | _ =>
            let
              val vals = Array.array (totalRows, NONE : 'a option)
              val nParts = Vector.length partRanges
              fun fillPart p =
                if p >= nParts then ()
                else
                  let
                    val (start, len) = Vector.sub (partRanges, p)
                    val endIdx = start + len
                    fun fillRow i =
                      if i >= endIdx then ()
                      else
                        let
                          val v =
                            case targetInRange (i, start, endIdx) of
                              SOME target =>
                                if isNullAt (srcData, target) then NONE
                                else SOME (#getNonNull sp (srcData, target))
                            | NONE => default
                        in
                          Array.update (vals, i, v);
                          fillRow (i + 1)
                        end
                  in
                    fillRow start;
                    fillPart (p + 1)
                  end
              val () = fillPart 0
            in
              tabulateOpt out totalRows (fn i => Array.sub (vals, i))
            end
      end

  fun makeExploder (listCol : 'a list col, outCol : 'a col)
        : col_data * bool -> int vector * col_data =
    fn (listData, outer) =>
      let
        val Prism lp = #prism listCol
        val _ =
          if #id lp <> #prismId listData then
            raise TypeMismatch (mismatchMsg (#name listCol, #kind lp, listData))
          else ()
        val n = #len listData
        val parentDyn = DynArray.new (n, 0)
        val elemDyn : 'a option DynArray.t = DynArray.new (n, NONE)
        fun loop i =
          if i >= n then ()
          else
            (if isNullAt (listData, i) then
               if outer then (DynArray.push (parentDyn, i); DynArray.push (elemDyn, NONE))
               else ()
             else
               let val xs = #getNonNull lp (listData, i)
               in
                 case xs of
                   [] =>
                     if outer then (DynArray.push (parentDyn, i); DynArray.push (elemDyn, NONE))
                     else ()
                 | _ =>
                     List.app (fn x => (DynArray.push (parentDyn, i); DynArray.push (elemDyn, SOME x))) xs
               end;
             loop (i + 1))
        val () = loop 0
        val outLen = DynArray.length parentDyn
        val outColData = tabulateOpt outCol outLen (fn k => DynArray.sub (elemDyn, k))
      in
        (DynArray.toVector parentDyn, outColData)
      end

  fun makeRollingRangePred (byCol : 'k col, inWindow : 'k * 'k -> bool)
        : col_data -> int * int -> bool =
    fn byData =>
      let
        val Prism kp = #prism byCol
        val _ =
          if #id kp <> #prismId byData then
            raise TypeMismatch (mismatchMsg (#name byCol, #kind kp, byData))
          else ()
      in
        fn (i, j) =>
          if isNullAt (byData, i) orelse isNullAt (byData, j) then false
          else inWindow (#getNonNull kp (byData, i), #getNonNull kp (byData, j))
      end

  fun fastGetOpt (c : 'a col) (d : col_data) : int -> 'a option =
    let
      val Prism p = #prism c
    in
      if #id p <> #prismId d then
        raise TypeMismatch (mismatchMsg (#name c, #kind p, d))
      else if #nullCount d = #len d then
        let val n = #len d
        in fn i => if i < 0 orelse i >= n then raise Subscript else NONE end
      else if #nullCount d = 0 then
        let
          val n = #len d
          val getter = #getNonNull p
        in
          fn i =>
            if i < 0 orelse i >= n then raise Subscript
            else SOME (getter (d, i))
        end
      else
        let
          val n = #len d
          val getter = #getNonNull p
          val bm = case #bitmap d of SOME b => b | NONE => Word8Vector.fromList []
        in
          fn i =>
            if i < 0 orelse i >= n then raise Subscript
            else if bitTest (bm, i) then SOME (getter (d, i))
            else NONE
        end
    end
end

(* Open extensible generative typed-column witnesses and unboxed columnar
   vector stores with packed validity bitmaps.

   Implements: REL_COL *)
structure RelCol : REL_COL =
struct
  datatype col_kind = datatype RelColInternal.col_kind
  type 'a col = 'a RelColInternal.col
  type any_col = RelColInternal.any_col
  type col_data = RelColInternal.col_data

  exception TypeMismatch = RelColInternal.TypeMismatch
  exception NullValue = RelColInternal.NullValue

  val int = RelColInternal.int
  val int64 = RelColInternal.int64
  val real = RelColInternal.real
  val bool = RelColInternal.bool
  val string = RelColInternal.string
  val date = RelColInternal.date
  val instant = RelColInternal.instant
  val rational = RelColInternal.rational
  val listOf = RelColInternal.listOf
  val custom = RelColInternal.custom
  val customTyped = RelColInternal.customTyped

  val rename = RelColInternal.rename
  val renameAny = RelColInternal.renameAny
  val any = RelColInternal.any
  val name = RelColInternal.name
  val anyName = RelColInternal.anyName
  val kind = RelColInternal.kind
  val anyKind = RelColInternal.anyKind
  val kindToString = RelColInternal.kindToString
  val ordHash = RelColInternal.ordHash
  val prismId = RelColInternal.prismId
  val anyPrismId = RelColInternal.anyPrismId

  val tabulate = RelColInternal.tabulate
  val tabulateOpt = RelColInternal.tabulateOpt
  val fromVector = RelColInternal.fromVector
  val fromOptVector = RelColInternal.fromOptVector
  val fromList = RelColInternal.fromList
  val fromOptList = RelColInternal.fromOptList
  val fromRealVector = RelColInternal.fromRealVector

  val dataName = RelColInternal.dataName
  val dataKind = RelColInternal.dataKind
  val dataLen = RelColInternal.dataLen
  val isNullAt = RelColInternal.isNullAt
  val hasNulls = RelColInternal.hasNulls
  val nullCount = RelColInternal.nullCount
  val get = RelColInternal.get
  val getOpt = RelColInternal.getOpt
  val toVector = RelColInternal.toVector
  val toRealVector = RelColInternal.toRealVector
  val toOptVector = RelColInternal.toOptVector
  val toList = RelColInternal.toList
  val toOptList = RelColInternal.toOptList
  val showAt = RelColInternal.showAt
  val showOptAt = RelColInternal.showOptAt
end
