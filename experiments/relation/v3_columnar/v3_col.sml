(* Closed-universe unboxed columnar storage with Word8Vector validity
   bitmaps and dictionary-encoded strings for V3. *)
structure V3Col =
struct
  datatype col_type =
      TInt
    | TInt64
    | TReal
    | TBool
    | TStr
    | TDate
    | TList of col_type

  datatype col_data =
      IntVec of int vector
    | Int64Vec of Int64.int vector
    | RealVec of RealVector.vector
    | BoolBits of {len : int, bits : Word8Vector.vector}
    | StrVec of string vector
    | DictStr of {codes : int vector, dict : string vector}
    | DateVec of int vector
    | ListVec of col_data vector

  type column = {
    name : string,
    data : col_data,
    validity : Word8Vector.vector option
  }

  datatype scalar =
      SNull
    | SInt of int
    | SInt64 of Int64.int
    | SReal of real
    | SBool of bool
    | SStr of string
    | SDate of int
    | SList of col_data

  exception ColumnError of string

  fun typeName (ty : col_type) : string =
    case ty of
      TInt => "int"
    | TInt64 => "int64"
    | TReal => "real"
    | TBool => "bool"
    | TStr => "string"
    | TDate => "date"
    | TList elem => "list<" ^ typeName elem ^ ">"

  fun dataLength (d : col_data) : int =
    case d of
      IntVec v => Vector.length v
    | Int64Vec v => Vector.length v
    | RealVec v => RealVector.length v
    | BoolBits {len, ...} => len
    | StrVec v => Vector.length v
    | DictStr {codes, ...} => Vector.length codes
    | DateVec v => Vector.length v
    | ListVec v => Vector.length v

  fun length (c : column) : int =
    dataLength (#data c)

  fun inferListElemType (v : col_data vector) : col_type =
    if Vector.length v = 0 then TStr
    else dataType (Vector.sub (v, 0))

  and dataType (d : col_data) : col_type =
    case d of
      IntVec _ => TInt
    | Int64Vec _ => TInt64
    | RealVec _ => TReal
    | BoolBits _ => TBool
    | StrVec _ => TStr
    | DictStr _ => TStr
    | DateVec _ => TDate
    | ListVec v => TList (inferListElemType v)

  fun colType (c : column) : col_type =
    dataType (#data c)

  fun bitmapBytes (n : int) : int =
    (n + 7) div 8

  fun getBit (bits : Word8Vector.vector, i : int) : bool =
    let
      val byte = Word8Vector.sub (bits, i div 8)
      val mask = Word8.<< (0w1, Word.fromInt (i mod 8))
    in
      Word8.andb (byte, mask) <> 0w0
    end

  fun packBits (n : int, pred : int -> bool) : Word8Vector.vector =
    let
      val nb = bitmapBytes n
      fun mkByte bi =
        let
          val base = bi * 8
          fun loop (k, acc) =
            if k >= 8 then acc
            else
              let
                val idx = base + k
              in
                if idx < n andalso pred idx then
                  loop (k + 1, Word8.orb (acc, Word8.<< (0w1, Word.fromInt k)))
                else
                  loop (k + 1, acc)
              end
        in
          loop (0, 0w0)
        end
    in
      Word8Vector.tabulate (nb, mkByte)
    end

  fun packOptValidity (n : int, isOk : int -> bool) : Word8Vector.vector option =
    let
      fun checkAll i =
        if i >= n then true
        else if isOk i then checkAll (i + 1)
        else false
    in
      if n = 0 orelse checkAll 0 then NONE
      else SOME (packBits (n, isOk))
    end

  fun isValid (valOpt : Word8Vector.vector option, i : int) : bool =
    case valOpt of
      NONE => true
    | SOME bits => getBit (bits, i)

  fun nullCount (c : column) : int =
    case #validity c of
      NONE => 0
    | SOME bits =>
        let
          val n = length c
          fun go (i, acc) =
            if i >= n then acc
            else if getBit (bits, i) then go (i + 1, acc)
            else go (i + 1, acc + 1)
        in
          go (0, 0)
        end

  fun normalizeValidity (n : int, valOpt : Word8Vector.vector option)
                        : Word8Vector.vector option =
    case valOpt of
      NONE => NONE
    | SOME bits =>
        if Word8Vector.length bits < bitmapBytes n then
          raise ColumnError "validity bitmap shorter than column length"
        else
          let
            fun allSet i =
              if i >= n then true
              else if getBit (bits, i) then allSet (i + 1)
              else false
          in
            if n = 0 orelse allSet 0 then NONE else SOME bits
          end

  fun make (name : string, data : col_data, validity : Word8Vector.vector option) : column =
    let
      val n = dataLength data
    in
      {name = name, data = data, validity = normalizeValidity (n, validity)}
    end

  fun andValidity (n : int, v1 : Word8Vector.vector option, v2 : Word8Vector.vector option)
                  : Word8Vector.vector option =
    case (v1, v2) of
      (NONE, NONE) => NONE
    | (SOME b1, NONE) => normalizeValidity (n, SOME b1)
    | (NONE, SOME b2) => normalizeValidity (n, SOME b2)
    | (SOME b1, SOME b2) =>
        packOptValidity (n, fn i => getBit (b1, i) andalso getBit (b2, i))

  fun fromIntVec (name : string, v : int vector) : column =
    {name = name, data = IntVec v, validity = NONE}

  fun fromInt64Vec (name : string, v : Int64.int vector) : column =
    {name = name, data = Int64Vec v, validity = NONE}

  fun fromRealVec (name : string, v : RealVector.vector) : column =
    {name = name, data = RealVec v, validity = NONE}

  fun fromBoolVec (name : string, v : bool vector) : column =
    let
      val n = Vector.length v
      val bits = packBits (n, fn i => Vector.sub (v, i))
    in
      {name = name, data = BoolBits {len = n, bits = bits}, validity = NONE}
    end

  fun fromStrVec (name : string, v : string vector) : column =
    {name = name, data = StrVec v, validity = NONE}

  fun fromDateVec (name : string, v : int vector) : column =
    {name = name, data = DateVec v, validity = NONE}

  fun fromIntOpts (name : string, xs : int option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val data = IntVec (Vector.tabulate (n, fn i =>
        case Vector.sub (vec, i) of SOME x => x | NONE => 0))
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = data, validity = validity}
    end

  fun fromInt64Opts (name : string, xs : Int64.int option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val data = Int64Vec (Vector.tabulate (n, fn i =>
        case Vector.sub (vec, i) of SOME x => x | NONE => (0 : Int64.int)))
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = data, validity = validity}
    end

  fun fromRealOpts (name : string, xs : real option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val data = RealVec (RealVector.tabulate (n, fn i =>
        case Vector.sub (vec, i) of SOME x => x | NONE => 0.0))
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = data, validity = validity}
    end

  fun fromBoolOpts (name : string, xs : bool option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val bits = packBits (n, fn i =>
        case Vector.sub (vec, i) of SOME b => b | NONE => false)
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = BoolBits {len = n, bits = bits}, validity = validity}
    end

  fun fromStrOpts (name : string, xs : string option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val data = StrVec (Vector.tabulate (n, fn i =>
        case Vector.sub (vec, i) of SOME s => s | NONE => ""))
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = data, validity = validity}
    end

  fun fromDateOpts (name : string, xs : int option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val data = DateVec (Vector.tabulate (n, fn i =>
        case Vector.sub (vec, i) of SOME d => d | NONE => 0))
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = data, validity = validity}
    end

  fun fromListOpts (name : string, xs : col_data option list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val data = ListVec (Vector.tabulate (n, fn i =>
        case Vector.sub (vec, i) of SOME d => d | NONE => StrVec (Vector.fromList [])))
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SOME _ => true | NONE => false)
    in
      {name = name, data = data, validity = validity}
    end

  fun emptyOf (name : string, ty : col_type) : column =
    let
      val d =
        case ty of
          TInt => IntVec (Vector.fromList [])
        | TInt64 => Int64Vec (Vector.fromList [])
        | TReal => RealVec (RealVector.fromList [])
        | TBool => BoolBits {len = 0, bits = Word8Vector.fromList []}
        | TStr => StrVec (Vector.fromList [])
        | TDate => DateVec (Vector.fromList [])
        | TList _ => ListVec (Vector.fromList [])
    in
      {name = name, data = d, validity = NONE}
    end

  fun allNull (name : string, ty : col_type, n : int) : column =
    let
      val d =
        case ty of
          TInt => IntVec (Vector.tabulate (n, fn _ => 0))
        | TInt64 => Int64Vec (Vector.tabulate (n, fn _ => 0 : Int64.int))
        | TReal => RealVec (RealVector.tabulate (n, fn _ => 0.0))
        | TBool => BoolBits {len = n, bits = Word8Vector.tabulate (bitmapBytes n, fn _ => 0w0)}
        | TStr => StrVec (Vector.tabulate (n, fn _ => ""))
        | TDate => DateVec (Vector.tabulate (n, fn _ => 0))
        | TList _ => ListVec (Vector.tabulate (n, fn _ => StrVec (Vector.fromList [])))
      val validity = if n = 0 then NONE else SOME (Word8Vector.tabulate (bitmapBytes n, fn _ => 0w0))
    in
      {name = name, data = d, validity = validity}
    end

  fun encodeDict (c : column) : column =
    case #data c of
      DictStr _ => c
    | StrVec v =>
        let
          val n = Vector.length v
          val tab : int StringTable.table = StringTable.create (Int.max (16, n div 4))
          val dictArr : string DynArray.t = DynArray.new (16, "")
          val codes = Vector.tabulate (n, fn i =>
            if not (isValid (#validity c, i)) then 0
            else
              let
                val s = Vector.sub (v, i)
              in
                case StringTable.find (tab, s) of
                  SOME code => code
                | NONE =>
                    let
                      val code = DynArray.length dictArr
                    in
                      DynArray.push (dictArr, s);
                      StringTable.insert (tab, s, code);
                      code
                    end
              end)
          val dict = DynArray.toVector dictArr
        in
          {name = #name c, data = DictStr {codes = codes, dict = dict}, validity = #validity c}
        end
    | _ => c

  fun decodeStrVec (d : col_data) : string vector =
    case d of
      StrVec v => v
    | DictStr {codes, dict} =>
        Vector.tabulate (Vector.length codes, fn i =>
          let
            val code = Vector.sub (codes, i)
          in
            if code >= 0 andalso code < Vector.length dict then Vector.sub (dict, code)
            else ""
          end)
    | _ => raise ColumnError "decodeStrVec: expected string column"

  fun getStrAt (d : col_data, i : int) : string =
    case d of
      StrVec v => Vector.sub (v, i)
    | DictStr {codes, dict} =>
        let
          val code = Vector.sub (codes, i)
        in
          if code >= 0 andalso code < Vector.length dict then Vector.sub (dict, code)
          else ""
        end
    | _ => raise ColumnError "getStrAt: expected string column"

  fun getScalar (c : column, i : int) : scalar =
    if not (isValid (#validity c, i)) then SNull
    else
      case #data c of
        IntVec v => SInt (Vector.sub (v, i))
      | Int64Vec v => SInt64 (Vector.sub (v, i))
      | RealVec v => SReal (RealVector.sub (v, i))
      | BoolBits {bits, ...} => SBool (getBit (bits, i))
      | StrVec v => SStr (Vector.sub (v, i))
      | DictStr {codes, dict} =>
          let val code = Vector.sub (codes, i)
          in SStr (if code >= 0 andalso code < Vector.length dict then Vector.sub (dict, code) else "")
          end
      | DateVec v => SDate (Vector.sub (v, i))
      | ListVec v => SList (Vector.sub (v, i))

  fun fromScalars (name : string, ty : col_type, xs : scalar list) : column =
    let
      val vec = Vector.fromList xs
      val n = Vector.length vec
      val validity = packOptValidity (n, fn i =>
        case Vector.sub (vec, i) of SNull => false | _ => true)
      val data =
        case ty of
          TInt =>
            IntVec (Vector.tabulate (n, fn i =>
              case Vector.sub (vec, i) of
                SNull => 0
              | SInt x => x
              | SInt64 x => Int64.toInt x
              | SReal r => Real.trunc r
              | SBool b => if b then 1 else 0
              | SDate d => d
              | SStr s => (case Int.fromString s of SOME x => x | NONE => raise ColumnError ("cannot convert \"" ^ s ^ "\" to int"))
              | SList _ => raise ColumnError "cannot convert list to int"))
        | TInt64 =>
            Int64Vec (Vector.tabulate (n, fn i =>
              case Vector.sub (vec, i) of
                SNull => 0 : Int64.int
              | SInt64 x => x
              | SInt x => Int64.fromInt x
              | SReal r => Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
              | SBool b => if b then (1 : Int64.int) else (0 : Int64.int)
              | SDate d => Int64.fromInt d
              | SStr s => (case Int64.fromString s of SOME x => x | NONE => raise ColumnError ("cannot convert \"" ^ s ^ "\" to int64"))
              | SList _ => raise ColumnError "cannot convert list to int64"))
        | TReal =>
            RealVec (RealVector.tabulate (n, fn i =>
              case Vector.sub (vec, i) of
                SNull => 0.0
              | SReal r => r
              | SInt x => Real.fromInt x
              | SInt64 x => Real.fromLargeInt (Int64.toLarge x)
              | SBool b => if b then 1.0 else 0.0
              | SDate d => Real.fromInt d
              | SStr s => (case Real.fromString s of SOME r => r | NONE => raise ColumnError ("cannot convert \"" ^ s ^ "\" to real"))
              | SList _ => raise ColumnError "cannot convert list to real"))
        | TBool =>
            BoolBits {
              len = n,
              bits = packBits (n, fn i =>
                case Vector.sub (vec, i) of
                  SNull => false
                | SBool b => b
                | SInt x => x <> 0
                | SInt64 x => x <> (0 : Int64.int)
                | SReal r => Real.!= (r, 0.0)
                | SStr s => s = "true" orelse s = "1" orelse s = "TRUE"
                | _ => false)
            }
        | TDate =>
            DateVec (Vector.tabulate (n, fn i =>
              case Vector.sub (vec, i) of
                SNull => 0
              | SDate d => d
              | SInt d => d
              | SInt64 d => Int64.toInt d
              | SStr s => CivilDate.toRataDie (CalendarFormat.fromIsoDate s)
              | _ => raise ColumnError "cannot convert scalar to date"))
        | TStr =>
            StrVec (Vector.tabulate (n, fn i =>
              case Vector.sub (vec, i) of
                SNull => ""
              | SStr s => s
              | SInt x => Int.toString x
              | SInt64 x => Int64.toString x
              | SReal r => #show OrdHash.realTotal r
              | SBool b => Bool.toString b
              | SDate d => CalendarFormat.toIsoDate (CivilDate.fromRataDie d)
              | SList _ => "<list>"))
        | TList _ =>
            ListVec (Vector.tabulate (n, fn i =>
              case Vector.sub (vec, i) of
                SNull => StrVec (Vector.fromList [])
              | SList d => d
              | _ => raise ColumnError "expected list scalar"))
    in
      {name = name, data = data, validity = validity}
    end

  fun take (c : column, idxs : int vector) : column =
    let
      val m = Vector.length idxs
      val valOpt =
        case #validity c of
          NONE => NONE
        | SOME bits => packOptValidity (m, fn i => getBit (bits, Vector.sub (idxs, i)))
      val data' =
        case #data c of
          IntVec v => IntVec (Vector.tabulate (m, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | Int64Vec v => Int64Vec (Vector.tabulate (m, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | RealVec v => RealVec (RealVector.tabulate (m, fn i => RealVector.sub (v, Vector.sub (idxs, i))))
        | BoolBits {bits, ...} =>
            BoolBits {len = m, bits = packBits (m, fn i => getBit (bits, Vector.sub (idxs, i)))}
        | StrVec v => StrVec (Vector.tabulate (m, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | DictStr {codes, dict} =>
            DictStr {codes = Vector.tabulate (m, fn i => Vector.sub (codes, Vector.sub (idxs, i))),
                     dict = dict}
        | DateVec v => DateVec (Vector.tabulate (m, fn i => Vector.sub (v, Vector.sub (idxs, i))))
        | ListVec v => ListVec (Vector.tabulate (m, fn i => Vector.sub (v, Vector.sub (idxs, i))))
    in
      {name = #name c, data = data', validity = valOpt}
    end

  (* Take with optional indices: -1 produces SNull (used by Left/Right/Full joins). *)
  fun takeOpt (c : column, idxs : int vector) : column =
    let
      val m = Vector.length idxs
      val oldVal = #validity c
      val valOpt =
        packOptValidity (m, fn i =>
          let val k = Vector.sub (idxs, i)
          in k >= 0 andalso isValid (oldVal, k)
          end)
      val data' =
        case #data c of
          IntVec v => IntVec (Vector.tabulate (m, fn i =>
            let val k = Vector.sub (idxs, i) in if k < 0 then 0 else Vector.sub (v, k) end))
        | Int64Vec v => Int64Vec (Vector.tabulate (m, fn i =>
            let val k = Vector.sub (idxs, i) in if k < 0 then (0 : Int64.int) else Vector.sub (v, k) end))
        | RealVec v => RealVec (RealVector.tabulate (m, fn i =>
            let val k = Vector.sub (idxs, i) in if k < 0 then 0.0 else RealVector.sub (v, k) end))
        | BoolBits {bits, ...} =>
            BoolBits {len = m, bits = packBits (m, fn i =>
              let val k = Vector.sub (idxs, i) in k >= 0 andalso getBit (bits, k) end)}
        | StrVec v => StrVec (Vector.tabulate (m, fn i =>
            let val k = Vector.sub (idxs, i) in if k < 0 then "" else Vector.sub (v, k) end))
        | DictStr {codes, dict} =>
            DictStr {
              codes = Vector.tabulate (m, fn i =>
                let val k = Vector.sub (idxs, i) in if k < 0 then 0 else Vector.sub (codes, k) end),
              dict = dict
            }
        | DateVec v => DateVec (Vector.tabulate (m, fn i =>
            let val k = Vector.sub (idxs, i) in if k < 0 then 0 else Vector.sub (v, k) end))
        | ListVec v => ListVec (Vector.tabulate (m, fn i =>
            let val k = Vector.sub (idxs, i)
            in if k < 0 then StrVec (Vector.fromList []) else Vector.sub (v, k)
            end))
    in
      {name = #name c, data = data', validity = valOpt}
    end

  fun slice (c : column, offset : int, len : int) : column =
    let
      val n = length c
      val off = Int.max (0, Int.min (n, offset))
      val actual = Int.max (0, Int.min (len, n - off))
      val idxs = Vector.tabulate (actual, fn i => off + i)
    in
      take (c, idxs)
    end

  fun unifyDataType (t1 : col_type, t2 : col_type) : col_type =
    if t1 = t2 then t1
    else
      case (t1, t2) of
        (TInt, TInt64) => TInt64
      | (TInt64, TInt) => TInt64
      | (TInt, TReal) => TReal
      | (TReal, TInt) => TReal
      | (TInt64, TReal) => TReal
      | (TReal, TInt64) => TReal
      | (TStr, _) => TStr
      | (_, TStr) => TStr
      | _ => raise ColumnError ("incompatible column types: " ^ typeName t1 ^ " vs " ^ typeName t2)

  fun castCol (target : col_type) (c : column) : column =
    if colType c = target then c
    else
      let
        val n = length c
        val xs = List.tabulate (n, fn i => getScalar (c, i))
      in
        fromScalars (#name c, target, xs)
      end

  fun concat (cols : column list) : column =
    case cols of
      [] => raise ColumnError "concat: empty column list"
    | [c] => c
    | c0 :: rest =>
        let
          val name = #name c0
          val targetTy = List.foldl (fn (c, t) => unifyDataType (t, colType c)) (colType c0) rest
          val castCols = List.map (castCol targetTy) cols
          val total = List.foldl (fn (c, acc) => acc + length c) 0 castCols
          val anyInvalid = List.exists (fn c => Option.isSome (#validity c)) castCols
          val validity =
            if not anyInvalid then NONE
            else
              let
                val arr = Array.array (total, true)
                fun fillOff ([], _) = ()
                  | fillOff (c :: cs, off) =
                      let val m = length c
                          val v = #validity c
                          fun loop j =
                            if j >= m then ()
                            else (Array.update (arr, off + j, isValid (v, j)); loop (j + 1))
                      in loop 0; fillOff (cs, off + m)
                      end
              in
                fillOff (castCols, 0);
                packOptValidity (total, fn i => Array.sub (arr, i))
              end
          val data =
            case targetTy of
              TInt => IntVec (Vector.concat (List.map (fn c =>
                case #data c of IntVec v => v | _ => raise ColumnError "concat int") castCols))
            | TInt64 => Int64Vec (Vector.concat (List.map (fn c =>
                case #data c of Int64Vec v => v | _ => raise ColumnError "concat int64") castCols))
            | TReal => RealVec (RealVector.concat (List.map (fn c =>
                case #data c of RealVec v => v | _ => raise ColumnError "concat real") castCols))
            | TBool =>
                let
                  val arr = Array.array (total, false)
                  fun fillB ([], _) = ()
                    | fillB (c :: cs, off) =
                        case #data c of
                          BoolBits {len, bits} =>
                            let fun loop j = if j >= len then () else (Array.update (arr, off + j, getBit (bits, j)); loop (j + 1))
                            in loop 0; fillB (cs, off + len)
                            end
                        | _ => raise ColumnError "concat bool"
                in
                  fillB (castCols, 0);
                  BoolBits {len = total, bits = packBits (total, fn i => Array.sub (arr, i))}
                end
            | TStr => StrVec (Vector.concat (List.map (fn c => decodeStrVec (#data c)) castCols))
            | TDate => DateVec (Vector.concat (List.map (fn c =>
                case #data c of DateVec v => v | _ => raise ColumnError "concat date") castCols))
            | TList _ => ListVec (Vector.concat (List.map (fn c =>
                case #data c of ListVec v => v | _ => raise ColumnError "concat list") castCols))
        in
          {name = name, data = data, validity = validity}
        end

  fun compareDataAt (d1 : col_data, i : int, d2 : col_data, j : int, rejectNaN : bool) : order =
    let
      val realCmp = if rejectNaN then #compare OrdHash.realStrict else #compare OrdHash.realTotal
    in
      case (d1, d2) of
        (IntVec v1, IntVec v2) => Int.compare (Vector.sub (v1, i), Vector.sub (v2, j))
      | (Int64Vec v1, Int64Vec v2) => Int64.compare (Vector.sub (v1, i), Vector.sub (v2, j))
      | (IntVec v1, Int64Vec v2) => Int64.compare (Int64.fromInt (Vector.sub (v1, i)), Vector.sub (v2, j))
      | (Int64Vec v1, IntVec v2) => Int64.compare (Vector.sub (v1, i), Int64.fromInt (Vector.sub (v2, j)))
      | (RealVec v1, RealVec v2) => realCmp (RealVector.sub (v1, i), RealVector.sub (v2, j))
      | (IntVec v1, RealVec v2) => realCmp (Real.fromInt (Vector.sub (v1, i)), RealVector.sub (v2, j))
      | (RealVec v1, IntVec v2) => realCmp (RealVector.sub (v1, i), Real.fromInt (Vector.sub (v2, j)))
      | (BoolBits {bits = b1, ...}, BoolBits {bits = b2, ...}) =>
          #compare OrdHash.bool (getBit (b1, i), getBit (b2, j))
      | (StrVec v1, StrVec v2) => String.compare (Vector.sub (v1, i), Vector.sub (v2, j))
      | (DictStr _, DictStr _) => String.compare (getStrAt (d1, i), getStrAt (d2, j))
      | (DictStr _, StrVec _) => String.compare (getStrAt (d1, i), getStrAt (d2, j))
      | (StrVec _, DictStr _) => String.compare (getStrAt (d1, i), getStrAt (d2, j))
      | (DateVec v1, DateVec v2) => Int.compare (Vector.sub (v1, i), Vector.sub (v2, j))
      | (ListVec v1, ListVec v2) => compareColData (Vector.sub (v1, i), Vector.sub (v2, j), rejectNaN)
      | _ => raise ColumnError ("cannot compare columns of types "
                                ^ typeName (dataType d1) ^ " and " ^ typeName (dataType d2))
    end

  and compareColData (d1 : col_data, d2 : col_data, rejectNaN : bool) : order =
    let
      val n1 = dataLength d1
      val n2 = dataLength d2
      val n = Int.min (n1, n2)
      fun go k =
        if k >= n then Int.compare (n1, n2)
        else
          case compareDataAt (d1, k, d2, k, rejectNaN) of
            EQUAL => go (k + 1)
          | ord => ord
    in
      go 0
    end

  fun compareAt (rejectNaN : bool) (nullsLast : bool)
                (c1 : column, i : int, c2 : column, j : int) : order =
    case (isValid (#validity c1, i), isValid (#validity c2, j)) of
      (false, false) => EQUAL
    | (false, true) => if nullsLast then GREATER else LESS
    | (true, false) => if nullsLast then LESS else GREATER
    | (true, true) => compareDataAt (#data c1, i, #data c2, j, rejectNaN)

  fun mixWord (h1 : word, h2 : word) : word =
    let
      val w1 = Word64.fromLarge (Word.toLarge h1)
      val w2 = Word64.fromLarge (Word.toLarge h2)
      val spread = Word64.+ (Word64.<< (w1, 0w6), Word64.>> (w1, 0w2))
      val z0 = Word64.xorb (w1, Word64.+ (Word64.+ (w2, 0wx9e3779b97f4a7c15), spread))
      val z1 = Word64.* (Word64.xorb (z0, Word64.>> (z0, 0w30)), 0wxbf58476d1ce4e5b9)
      val z2 = Word64.* (Word64.xorb (z1, Word64.>> (z1, 0w27)), 0wx94d049bb133111eb)
    in
      Word.fromLarge (Word64.toLarge (Word64.xorb (z2, Word64.>> (z2, 0w31))))
    end

  val nullHash : word = #hash (OrdHash.option OrdHash.int) NONE

  fun hashDataAt (d : col_data, i : int, rejectNaN : bool) : word =
    case d of
      IntVec v => #hash OrdHash.int (Vector.sub (v, i))
    | Int64Vec v => #hash OrdHash.int64 (Vector.sub (v, i))
    | RealVec v =>
        let val h = if rejectNaN then #hash OrdHash.realStrict else #hash OrdHash.realTotal
        in h (RealVector.sub (v, i))
        end
    | BoolBits {bits, ...} => #hash OrdHash.bool (getBit (bits, i))
    | StrVec v => #hash OrdHash.string (Vector.sub (v, i))
    | DictStr _ => #hash OrdHash.string (getStrAt (d, i))
    | DateVec v => #hash OrdHash.int (Vector.sub (v, i))
    | ListVec v => hashColData (Vector.sub (v, i), rejectNaN)

  and hashColData (d : col_data, rejectNaN : bool) : word =
    let
      val n = dataLength d
      fun go (k, acc) =
        if k >= n then acc
        else go (k + 1, mixWord (acc, hashDataAt (d, k, rejectNaN)))
    in
      go (0, 0wx517cc1b727220a95)
    end

  fun hashAt (rejectNaN : bool) (c : column, i : int) : word =
    if not (isValid (#validity c, i)) then nullHash
    else hashDataAt (#data c, i, rejectNaN)

  fun formatDataAt (d : col_data, i : int) : string =
    case d of
      IntVec v => Int.toString (Vector.sub (v, i))
    | Int64Vec v => Int64.toString (Vector.sub (v, i))
    | RealVec v => #show OrdHash.realTotal (RealVector.sub (v, i))
    | BoolBits {bits, ...} => Bool.toString (getBit (bits, i))
    | StrVec v => Vector.sub (v, i)
    | DictStr _ => getStrAt (d, i)
    | DateVec v => CalendarFormat.toIsoDate (CivilDate.fromRataDie (Vector.sub (v, i)))
    | ListVec v =>
        let
          val inner = Vector.sub (v, i)
          val m = dataLength inner
          val items = List.tabulate (m, fn k => formatDataAt (inner, k))
        in
          "[" ^ String.concatWith ", " items ^ "]"
        end

  fun formatCell (c : column, i : int) : string option =
    if not (isValid (#validity c, i)) then NONE
    else SOME (formatDataAt (#data c, i))

  fun toParityCell (c : column, i : int) : ParityHarness.cell =
    if not (isValid (#validity c, i)) then ParityHarness.CNull
    else
      case #data c of
        IntVec v => ParityHarness.CInt (IntInf.fromInt (Vector.sub (v, i)))
      | Int64Vec v => ParityHarness.CInt (Int64.toLarge (Vector.sub (v, i)))
      | RealVec v => ParityHarness.CReal (RealVector.sub (v, i))
      | BoolBits {bits, ...} => ParityHarness.CBool (getBit (bits, i))
      | StrVec v => ParityHarness.CStr (Vector.sub (v, i))
      | DictStr _ => ParityHarness.CStr (getStrAt (#data c, i))
      | DateVec v => ParityHarness.CDate (Vector.sub (v, i))
      | ListVec _ => ParityHarness.CStr (formatDataAt (#data c, i))

  fun toSqliteValue (c : column, i : int) : SqliteValue.value =
    if not (isValid (#validity c, i)) then SqliteValue.Null
    else
      case #data c of
        IntVec v => SqliteValue.Int (Int64.fromInt (Vector.sub (v, i)))
      | Int64Vec v => SqliteValue.Int (Vector.sub (v, i))
      | RealVec v => SqliteValue.Real (RealVector.sub (v, i))
      | BoolBits {bits, ...} => SqliteValue.Int (if getBit (bits, i) then 1 else 0)
      | StrVec v => SqliteValue.Text (Vector.sub (v, i))
      | DictStr _ => SqliteValue.Text (getStrAt (#data c, i))
      | DateVec v => SqliteValue.Int (Int64.fromInt (Vector.sub (v, i)))
      | ListVec _ => SqliteValue.Text (formatDataAt (#data c, i))

  fun toJsonValue (c : column, i : int) : Json.value =
    if not (isValid (#validity c, i)) then Json.Null
    else
      case #data c of
        IntVec v => Json.int (Vector.sub (v, i))
      | Int64Vec v => Json.intInf (Int64.toLarge (Vector.sub (v, i)))
      | RealVec v =>
          let
            val r = RealVector.sub (v, i)
          in
            if Real.isFinite r then
              let
                val r0 = if Real.== (r, 0.0) then 0.0 else r
                val s = String.map (fn #"~" => #"-" | c => c) (Real.toString r0)
              in
                Json.Number s
              end
            else Json.String (#show OrdHash.realTotal r)
          end
      | BoolBits {bits, ...} => Json.Bool (getBit (bits, i))
      | StrVec v => Json.String (Vector.sub (v, i))
      | DictStr _ => Json.String (getStrAt (#data c, i))
      | DateVec v => Json.String (CalendarFormat.toIsoDate (CivilDate.fromRataDie (Vector.sub (v, i))))
      | ListVec v =>
          let
            val inner = Vector.sub (v, i)
            val tmpCol = {name = "", data = inner, validity = NONE}
          in
            Json.Array (List.tabulate (dataLength inner, fn k => toJsonValue (tmpCol, k)))
          end

  fun toReal (c : column, i : int) : real option =
    if not (isValid (#validity c, i)) then NONE
    else
      case #data c of
        RealVec v => SOME (RealVector.sub (v, i))
      | IntVec v => SOME (Real.fromInt (Vector.sub (v, i)))
      | Int64Vec v => SOME (Real.fromLargeInt (Int64.toLarge (Vector.sub (v, i))))
      | BoolBits {bits, ...} => SOME (if getBit (bits, i) then 1.0 else 0.0)
      | DateVec v => SOME (Real.fromInt (Vector.sub (v, i)))
      | _ => NONE
end
