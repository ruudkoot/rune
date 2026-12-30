(* Bidirectional relational DataFrame bridge between `lib/astro` catalogs
   (`FitsTable.t`, `AstroVo.votable_table`, `AstroPhot.source`) and
   `lib/relation` (`Rel.t`), plus spherical spatial catalog cross-match joins.

   Implements: ASTRO_REL *)
structure AstroRel :> ASTRO_REL =
struct
  (* ---- General Helpers ---- *)

  fun fail (code, ctx, msg) =
    raise AstroError.Error {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)

  fun isWs c =
    c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun trimAscii s =
    let
      val n = String.size s
      fun findStart i =
        if i >= n then n
        else if isWs (String.sub (s, i)) then findStart (i + 1)
        else i
      val st = findStart 0
      fun findEnd i =
        if i <= st then st
        else if isWs (String.sub (s, i - 1)) then findEnd (i - 1)
        else i
      val en = findEnd n
    in
      String.substring (s, st, en - st)
    end

  fun trimFitsString s =
    let
      val n = String.size s
      fun findNul i =
        if i >= n then n
        else if String.sub (s, i) = #"\000" then i
        else findNul (i + 1)
      val nulEnd = findNul 0
      fun findSpace i =
        if i <= 0 then 0
        else if String.sub (s, i - 1) = #" " then findSpace (i - 1)
        else i
      val e = findSpace nulEnd
    in
      if e = n then s else String.substring (s, 0, e)
    end

  fun lowerAscii s = String.map Char.toLower s

  fun padRightSpace (w : int, s : string) : string =
    let
      val n = String.size s
    in
      if n >= w then s
      else s ^ CharVector.tabulate (w - n, fn _ => #" ")
    end

  fun fmtReal x =
    if Real.isNan x then "NaN"
    else if not (Real.isFinite x) then (if x > 0.0 then "Inf" else "-Inf")
    else Real.fmt (StringCvt.GEN (SOME 12)) x

  fun fmtComplex {re, im} =
    fmtReal re ^ (if im < 0.0 then "" else "+") ^ fmtReal im ^ "i"

  fun fmtVector (len : int, subFn : int -> string) : string =
    if len = 0 then "[]"
    else if len = 1 then subFn 0
    else "[" ^ String.concatWith ", " (List.tabulate (len, subFn)) ^ "]"

  fun formatFallbackCell (c : FitsTable.cell) : string option =
    case c of
      FitsTable.NullCell => NONE
    | FitsTable.LogicalCell v =>
        SOME (fmtVector (Vector.length v, fn i => if Vector.sub (v, i) then "T" else "F"))
    | FitsTable.BitCell v =>
        SOME (CharVector.tabulate (Vector.length v, fn i => if Vector.sub (v, i) then #"1" else #"0"))
    | FitsTable.ByteCell v =>
        SOME (fmtVector (Word8Vector.length v, fn i => Int.toString (Word8.toInt (Word8Vector.sub (v, i)))))
    | FitsTable.Int16Cell v =>
        SOME (fmtVector (Vector.length v, fn i => Int.toString (Vector.sub (v, i))))
    | FitsTable.Int32Cell v =>
        SOME (fmtVector (Vector.length v, fn i => Int32.toString (Vector.sub (v, i))))
    | FitsTable.Int64Cell v =>
        SOME (fmtVector (Vector.length v, fn i => Int64.toString (Vector.sub (v, i))))
    | FitsTable.AsciiCell s => SOME (trimFitsString s)
    | FitsTable.Float32Cell v =>
        SOME (fmtVector (Vector.length v, fn i => fmtReal (Vector.sub (v, i))))
    | FitsTable.Float64Cell v =>
        SOME (fmtVector (Vector.length v, fn i => fmtReal (Vector.sub (v, i))))
    | FitsTable.Complex32Cell v =>
        SOME (fmtVector (Vector.length v, fn i => fmtComplex (Vector.sub (v, i))))
    | FitsTable.Complex64Cell v =>
        SOME (fmtVector (Vector.length v, fn i => fmtComplex (Vector.sub (v, i))))

  (* ---- Calendar / ISO-8601 Temporal Column Detection & Parsing ---- *)

  fun parseIsoDateOpt (s : string) : CivilDate.t option =
    let
      val t = trimAscii s
    in
      if t = "" then NONE
      else
        SOME (CalendarFormat.fromIsoDate t)
        handle CivilDate.CalendarError _ => NONE
    end

  fun parseIsoInstantOpt (s : string) : DateTime.instant option =
    let
      val t = trimAscii s
    in
      if t = "" then NONE
      else
        (SOME (CalendarFormat.fromRfc3339 {
           leapMode = DateTime.ValidateIersTable,
           leapTable = DateTime.defaultIersLeapTable
         } t)
         handle CivilDate.CalendarError _ =>
           (SOME (DateTime.instantFromUtcPlain
                    (CalendarFormat.fromIsoPlain DateTime.ValidateIersTable t))
            handle CivilDate.CalendarError _ =>
              (SOME (AstroTime.toCalendarInstant AstroTime.defaultContext (AstroTime.fromIsoUtc t))
               handle AstroError.Error _ => NONE
                    | CivilDate.CalendarError _ => NONE)))
    end

  fun hasInstantMetadata (sp : FitsTable.column_spec, voFieldOpt : AstroVo.votable_field option) : bool =
    let
      val voMatch =
        case voFieldOpt of
          NONE => false
        | SOME vf =>
            (case #xtype vf of
               NONE => false
             | SOME xt =>
                 let val lx = lowerAscii (trimAscii xt)
                 in lx = "timestamp" orelse lx = "iso8601" orelse lx = "datetime"
                    orelse lx = "dali:timestamp" orelse lx = "ivoa:timestamp"
                 end)
      val commentMatch =
        case #comment sp of
          NONE => false
        | SOME c =>
            let val lc = lowerAscii c
            in String.isSubstring "iso-8601 timestamp" lc orelse String.isSubstring "iso8601 timestamp" lc end
      val unitMatch =
        case #unit sp of
          NONE => false
        | SOME u =>
            let val lu = lowerAscii (trimAscii u)
            in lu = "iso-8601" orelse lu = "isot" orelse lu = "utc" end
    in
      voMatch orelse commentMatch orelse unitMatch
    end

  fun hasDateMetadata (sp : FitsTable.column_spec, voFieldOpt : AstroVo.votable_field option) : bool =
    let
      val voMatch =
        case voFieldOpt of
          NONE => false
        | SOME vf =>
            (case #xtype vf of
               NONE => false
             | SOME xt =>
                 let val lx = lowerAscii (trimAscii xt)
                 in lx = "date" orelse lx = "iso8601:date" end)
      val commentMatch =
        case #comment sp of
          NONE => false
        | SOME c =>
            let val lc = lowerAscii c
            in String.isSubstring "iso-8601 date" lc orelse String.isSubstring "iso8601 date" lc end
      val unitMatch =
        case #unit sp of
          NONE => false
        | SOME u =>
            let val lu = lowerAscii (trimAscii u)
            in lu = "iso-8601:date" orelse lu = "date" end
    in
      voMatch orelse commentMatch orelse unitMatch
    end

  fun tryConvertTemporalCol (name : string, cells : FitsTable.cell vector,
                             parseFn : string -> 'a option,
                             colCtor : string -> 'a RelCol.col) : RelCol.col_data option =
    let
      val n = Vector.length cells
      fun loop (i, acc) =
        if i >= n then SOME (Vector.fromList (List.rev acc))
        else
          case Vector.sub (cells, i) of
            FitsTable.NullCell => loop (i + 1, NONE :: acc)
          | FitsTable.AsciiCell raw =>
              let
                val s = trimFitsString raw
              in
                if s = "" then loop (i + 1, NONE :: acc)
                else
                  case parseFn s of
                    SOME v => loop (i + 1, SOME v :: acc)
                  | NONE => NONE
              end
          | _ => NONE
    in
      case loop (0, []) of
        NONE => NONE
      | SOME optVec => SOME (RelCol.fromOptVector (colCtor name) optVec)
    end

  (* ---- FitsTable / VOTable Column -> RelCol.col_data ---- *)

  fun hasNonTrivialScale (sp : FitsTable.column_spec) : bool =
    let
      val s = Option.getOpt (#tscale sp, 1.0)
      val z = Option.getOpt (#tzero sp, 0.0)
    in
      not (Real.== (s, 1.0)) orelse not (Real.== (z, 0.0))
    end

  fun fitsColToRelColData (tbl : FitsTable.t, sp : FitsTable.column_spec,
                           voFieldOpt : AstroVo.votable_field option) : RelCol.col_data =
    let
      val nm = #name sp
      val cells = FitsTable.getColumn (tbl, nm)
      val tnullOpt = #tnull sp
      fun checkIntTnull (raw64 : Int64.int, v : int) : int option =
        case tnullOpt of
          SOME tn => if tn = raw64 then NONE else SOME v
        | NONE => SOME v
      fun checkInt64Tnull (raw64 : Int64.int) : Int64.int option =
        case tnullOpt of
          SOME tn => if tn = raw64 then NONE else SOME raw64
        | NONE => SOME raw64
      fun fallbackStrings () =
        let
          val optVec = Vector.map formatFallbackCell cells
        in
          RelCol.fromOptVector (RelCol.string nm) optVec
        end
    in
      case (#colType sp, #repeat sp) of
        (FitsTable.ColLogical, FitsTable.Fixed 1) =>
          let
            val optVec = Vector.map (fn cell =>
              case cell of
                FitsTable.NullCell => NONE
              | FitsTable.LogicalCell v =>
                  if Vector.length v = 1 then SOME (Vector.sub (v, 0)) else NONE
              | _ => NONE) cells
          in
            RelCol.fromOptVector (RelCol.bool nm) optVec
          end
      | (FitsTable.ColByte, FitsTable.Fixed 1) =>
          if hasNonTrivialScale sp then
            RelCol.fromOptVector (RelCol.real nm) (FitsTable.getReals (tbl, nm))
          else
            let
              val optVec = Vector.map (fn cell =>
                case cell of
                  FitsTable.NullCell => NONE
                | FitsTable.ByteCell v =>
                    if Word8Vector.length v = 1 then
                      let val iv = Word8.toInt (Word8Vector.sub (v, 0))
                      in checkIntTnull (Int64.fromInt iv, iv) end
                    else NONE
                | _ => NONE) cells
            in
              RelCol.fromOptVector (RelCol.int nm) optVec
            end
      | (FitsTable.ColInt16, FitsTable.Fixed 1) =>
          if hasNonTrivialScale sp then
            RelCol.fromOptVector (RelCol.real nm) (FitsTable.getReals (tbl, nm))
          else
            let
              val optVec = Vector.map (fn cell =>
                case cell of
                  FitsTable.NullCell => NONE
                | FitsTable.Int16Cell v =>
                    if Vector.length v = 1 then
                      let val iv = Vector.sub (v, 0)
                      in checkIntTnull (Int64.fromInt iv, iv) end
                    else NONE
                | _ => NONE) cells
            in
              RelCol.fromOptVector (RelCol.int nm) optVec
            end
      | (FitsTable.ColInt32, FitsTable.Fixed 1) =>
          if hasNonTrivialScale sp then
            RelCol.fromOptVector (RelCol.real nm) (FitsTable.getReals (tbl, nm))
          else
            let
              val optVec = Vector.map (fn cell =>
                case cell of
                  FitsTable.NullCell => NONE
                | FitsTable.Int32Cell v =>
                    if Vector.length v = 1 then
                      checkInt64Tnull (Int64.fromLarge (Int32.toLarge (Vector.sub (v, 0))))
                    else NONE
                | _ => NONE) cells
            in
              RelCol.fromOptVector (RelCol.int64 nm) optVec
            end
      | (FitsTable.ColInt64, FitsTable.Fixed 1) =>
          if hasNonTrivialScale sp then
            RelCol.fromOptVector (RelCol.real nm) (FitsTable.getReals (tbl, nm))
          else
            let
              val optVec = Vector.map (fn cell =>
                case cell of
                  FitsTable.NullCell => NONE
                | FitsTable.Int64Cell v =>
                    if Vector.length v = 1 then checkInt64Tnull (Vector.sub (v, 0)) else NONE
                | _ => NONE) cells
            in
              RelCol.fromOptVector (RelCol.int64 nm) optVec
            end
      | (FitsTable.ColFloat32, FitsTable.Fixed 1) =>
          RelCol.fromOptVector (RelCol.real nm) (FitsTable.getReals (tbl, nm))
      | (FitsTable.ColFloat64, FitsTable.Fixed 1) =>
          RelCol.fromOptVector (RelCol.real nm) (FitsTable.getReals (tbl, nm))
      | (FitsTable.ColAscii, _) =>
          let
            val temporalOpt =
              if hasInstantMetadata (sp, voFieldOpt) then
                tryConvertTemporalCol (nm, cells, parseIsoInstantOpt, RelCol.instant)
              else if hasDateMetadata (sp, voFieldOpt) then
                tryConvertTemporalCol (nm, cells, parseIsoDateOpt, RelCol.date)
              else NONE
          in
            case temporalOpt of
              SOME cd => cd
            | NONE =>
                let
                  val optVec = Vector.map (fn cell =>
                    case cell of
                      FitsTable.NullCell => NONE
                    | FitsTable.AsciiCell s => SOME (trimFitsString s)
                    | _ => NONE) cells
                in
                  RelCol.fromOptVector (RelCol.string nm) optVec
                end
          end
      | _ => fallbackStrings ()
    end

  fun fitsTableToRel (tbl : FitsTable.t) : Rel.t =
    let
      val specs = FitsTable.schema tbl
    in
      if List.null specs then Rel.empty []
      else Rel.fromColumns (List.map (fn sp => fitsColToRelColData (tbl, sp, NONE)) specs)
    end

  (* ---- Rel.t -> FitsTable.t / VOTable ---- *)

  val minInt32AsInt : int =
    case Int32.minInt of
      SOME m => Int32.toInt m
    | NONE => ~2147483648

  val maxInt32AsInt : int =
    case Int32.maxInt of
      SOME m => Int32.toInt m
    | NONE => 2147483647

  fun fitsInInt32 (x : int) : bool =
    x >= minInt32AsInt andalso x <= maxInt32AsInt

  fun chooseUnusedInt32 (vOpt : int option vector) : Int32.int option =
    let
      val n = Vector.length vOpt
      fun used (cand : Int32.int) : bool =
        let val ci = Int32.toInt cand in
          Vector.exists (fn opt => case opt of SOME x => x = ci | NONE => false) vOpt
        end
      val presets = [
        Int32.fromInt minInt32AsInt,
        Int32.fromInt (minInt32AsInt + 1),
        Int32.fromInt ~999999,
        Int32.fromInt ~1,
        Int32.fromInt maxInt32AsInt
      ]
      fun tryList [] = NONE
        | tryList (c :: rest) = if not (used c) then SOME c else tryList rest
    in
      case tryList presets of
        SOME c => SOME c
      | NONE =>
          let
            val seen = Array.array (n + 1, false)
            val lo = ~(n + 2)
            val () = Vector.app (fn opt =>
              case opt of
                SOME x =>
                  if x <= ~2 andalso x >= lo then
                    Array.update (seen, ~(x + 2), true)
                  else ()
              | NONE => ()) vOpt
            fun findSlot k =
              if k > n then NONE
              else if not (Array.sub (seen, k)) then
                let val cand = ~(k + 2)
                in if fitsInInt32 cand then SOME (Int32.fromInt cand) else NONE end
              else findSlot (k + 1)
          in
            findSlot 0
          end
    end

  fun chooseUnusedInt64FromInts (vOpt : int option vector) : Int64.int =
    let
      val n = Vector.length vOpt
      fun used (cand : Int64.int) : bool =
        Vector.exists (fn opt =>
          case opt of SOME x => Int64.fromInt x = cand | NONE => false) vOpt
      val min64 = Option.getOpt (Int64.minInt, Int64.fromLarge (IntInf.~ (IntInf.<< (1, 0w63))))
      val presets = [
        min64,
        Int64.fromInt ~999999999,
        Int64.fromInt ~1
      ]
      fun tryList [] = NONE
        | tryList (c :: rest) = if not (used c) then SOME c else tryList rest
    in
      case tryList presets of
        SOME c => c
      | NONE =>
          let
            val seen = Array.array (n + 1, false)
            val lo = ~(n + 2)
            val () = Vector.app (fn opt =>
              case opt of
                SOME x =>
                  if x <= ~2 andalso x >= lo then
                    Array.update (seen, ~(x + 2), true)
                  else ()
              | NONE => ()) vOpt
            fun findSlot k =
              if k > n then Int64.~ (Int64.fromInt (n + 3))
              else if not (Array.sub (seen, k)) then Int64.~ (Int64.fromInt (k + 2))
              else findSlot (k + 1)
          in
            findSlot 0
          end
    end

  fun chooseUnusedInt64 (vOpt : Int64.int option vector) : Int64.int =
    let
      val n = Vector.length vOpt
      fun used (cand : Int64.int) : bool =
        Vector.exists (fn opt => case opt of SOME x => x = cand | NONE => false) vOpt
      val min64 = Option.getOpt (Int64.minInt, Int64.fromLarge (IntInf.~ (IntInf.<< (1, 0w63))))
      val presets = [
        min64,
        Int64.fromInt ~999999999,
        Int64.fromInt ~1
      ]
      fun tryList [] = NONE
        | tryList (c :: rest) = if not (used c) then SOME c else tryList rest
    in
      case tryList presets of
        SOME c => c
      | NONE =>
          let
            val seen = Array.array (n + 1, false)
            val hi64 = Int64.fromInt ~2
            val lo64 = Int64.~ (Int64.fromInt (n + 2))
            val () = Vector.app (fn opt =>
              case opt of
                SOME x =>
                  if x <= hi64 andalso x >= lo64 then
                    Array.update (seen, Int64.toInt (Int64.~ (Int64.+ (x, Int64.fromInt 2))), true)
                  else ()
              | NONE => ()) vOpt
            fun findSlot k =
              if k > n then Int64.~ (Int64.fromInt (n + 3))
              else if not (Array.sub (seen, k)) then Int64.~ (Int64.fromInt (k + 2))
              else findSlot (k + 1)
          in
            findSlot 0
          end
    end

  fun makeFitsSpec (name : string, ct : FitsTable.col_type, rep : FitsTable.repeat,
                    tnull : Int64.int option, tdisp : string option,
                    comment : string option) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = NONE,
    tscale = NONE,
    tzero = NONE,
    tnull = tnull,
    tdisp = tdisp,
    comment = comment
  }

  datatype rel_col_meta =
      MetaPlain
    | MetaDate
    | MetaInstant

  fun relColToFitsColumn (forVotable : bool) (colData : RelCol.col_data) : FitsTable.column * rel_col_meta =
    let
      val nm = RelCol.dataName colData
      val kind = RelCol.dataKind colData
      val hasN = RelCol.hasNulls colData
      val nr = RelCol.dataLen colData
      fun maxStrWidth (optVec : string option vector, minW : int) : int =
        Vector.foldl (fn (opt, mx) =>
          case opt of
            NONE => mx
          | SOME s => Int.max (mx, String.size s)) minW optVec
      fun makeAsciiCol (optVec : string option vector, minW : int, padToWidth : bool,
                        comment : string option, meta : rel_col_meta) =
        let
          val w = maxStrWidth (optVec, minW)
          val cells = Vector.map (fn opt =>
            case opt of
              NONE => FitsTable.NullCell
            | SOME s => FitsTable.AsciiCell (if padToWidth then padRightSpace (w, s) else s)) optVec
        in
          ({spec = makeFitsSpec (nm, FitsTable.ColAscii, FitsTable.Fixed w,
                                 NONE, SOME ("A" ^ Int.toString w), comment),
            cells = cells},
           meta)
        end
    in
      case kind of
        RelCol.KInt =>
          if not hasN then
            let
              val vec = RelCol.toVector (RelCol.int nm) colData
              val allI32 = not (Vector.exists (fn x => not (fitsInInt32 x)) vec)
            in
              if allI32 then
                ({spec = makeFitsSpec (nm, FitsTable.ColInt32, FitsTable.Fixed 1, NONE, NONE, NONE),
                  cells = Vector.map (fn x => FitsTable.Int32Cell (Vector.fromList [Int32.fromInt x])) vec},
                 MetaPlain)
              else
                ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, NONE, NONE, NONE),
                  cells = Vector.map (fn x => FitsTable.Int64Cell (Vector.fromList [Int64.fromInt x])) vec},
                 MetaPlain)
            end
          else
            let
              val optVec = RelCol.toOptVector (RelCol.int nm) colData
              val allI32 = not (Vector.exists (fn opt =>
                case opt of SOME x => not (fitsInInt32 x) | NONE => false) optVec)
            in
              if allI32 then
                if forVotable then
                  ({spec = makeFitsSpec (nm, FitsTable.ColInt32, FitsTable.Fixed 1, NONE, NONE, NONE),
                    cells = Vector.map (fn opt =>
                      case opt of
                        NONE => FitsTable.NullCell
                      | SOME x => FitsTable.Int32Cell (Vector.fromList [Int32.fromInt x])) optVec},
                   MetaPlain)
                else
                  case chooseUnusedInt32 optVec of
                    SOME tn32 =>
                      ({spec = makeFitsSpec (nm, FitsTable.ColInt32, FitsTable.Fixed 1,
                                             SOME (Int64.fromLarge (Int32.toLarge tn32)), NONE, NONE),
                        cells = Vector.map (fn opt =>
                          case opt of
                            NONE => FitsTable.Int32Cell (Vector.fromList [tn32])
                          | SOME x => FitsTable.Int32Cell (Vector.fromList [Int32.fromInt x])) optVec},
                       MetaPlain)
                  | NONE =>
                      let val tn64 = chooseUnusedInt64FromInts optVec in
                        ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, SOME tn64, NONE, NONE),
                          cells = Vector.map (fn opt =>
                            case opt of
                              NONE => FitsTable.Int64Cell (Vector.fromList [tn64])
                            | SOME x => FitsTable.Int64Cell (Vector.fromList [Int64.fromInt x])) optVec},
                         MetaPlain)
                      end
              else if forVotable then
                ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, NONE, NONE, NONE),
                  cells = Vector.map (fn opt =>
                    case opt of
                      NONE => FitsTable.NullCell
                    | SOME x => FitsTable.Int64Cell (Vector.fromList [Int64.fromInt x])) optVec},
                 MetaPlain)
              else
                let val tn64 = chooseUnusedInt64FromInts optVec in
                  ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, SOME tn64, NONE, NONE),
                    cells = Vector.map (fn opt =>
                      case opt of
                        NONE => FitsTable.Int64Cell (Vector.fromList [tn64])
                      | SOME x => FitsTable.Int64Cell (Vector.fromList [Int64.fromInt x])) optVec},
                   MetaPlain)
                end
            end
      | RelCol.KInt64 =>
          if not hasN then
            let val vec = RelCol.toVector (RelCol.int64 nm) colData in
              ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, NONE, NONE, NONE),
                cells = Vector.map (fn x => FitsTable.Int64Cell (Vector.fromList [x])) vec},
               MetaPlain)
            end
          else
            let val optVec = RelCol.toOptVector (RelCol.int64 nm) colData in
              if forVotable then
                ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, NONE, NONE, NONE),
                  cells = Vector.map (fn opt =>
                    case opt of
                      NONE => FitsTable.NullCell
                    | SOME x => FitsTable.Int64Cell (Vector.fromList [x])) optVec},
                 MetaPlain)
              else
                let val tn64 = chooseUnusedInt64 optVec in
                  ({spec = makeFitsSpec (nm, FitsTable.ColInt64, FitsTable.Fixed 1, SOME tn64, NONE, NONE),
                    cells = Vector.map (fn opt =>
                      case opt of
                        NONE => FitsTable.Int64Cell (Vector.fromList [tn64])
                      | SOME x => FitsTable.Int64Cell (Vector.fromList [x])) optVec},
                   MetaPlain)
                end
            end
      | RelCol.KReal =>
          if not hasN then
            let val rv = RelCol.toRealVector (RelCol.real nm) colData in
              ({spec = makeFitsSpec (nm, FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE),
                cells = Vector.tabulate (nr, fn i =>
                  FitsTable.Float64Cell (Vector.fromList [RealVector.sub (rv, i)]))},
               MetaPlain)
            end
          else
            let
              val optVec = RelCol.toOptVector (RelCol.real nm) colData
              val nanVal = 0.0 / 0.0
            in
              ({spec = makeFitsSpec (nm, FitsTable.ColFloat64, FitsTable.Fixed 1, NONE, NONE, NONE),
                cells = Vector.map (fn opt =>
                  case opt of
                    NONE =>
                      if forVotable then FitsTable.NullCell
                      else FitsTable.Float64Cell (Vector.fromList [nanVal])
                  | SOME x => FitsTable.Float64Cell (Vector.fromList [x])) optVec},
               MetaPlain)
            end
      | RelCol.KBool =>
          let
            val optVec = RelCol.toOptVector (RelCol.bool nm) colData
          in
            ({spec = makeFitsSpec (nm, FitsTable.ColLogical, FitsTable.Fixed 1, NONE, NONE, NONE),
              cells = Vector.map (fn opt =>
                case opt of
                  NONE => FitsTable.NullCell
                | SOME b => FitsTable.LogicalCell (Vector.fromList [b])) optVec},
             MetaPlain)
          end
      | RelCol.KString =>
          let
            val optVec = RelCol.toOptVector (RelCol.string nm) colData
          in
            makeAsciiCol (optVec, 1, not forVotable, NONE, MetaPlain)
          end
      | RelCol.KDate =>
          let
            val optVec =
              Vector.map (Option.map CalendarFormat.toIsoDate)
                (RelCol.toOptVector (RelCol.date nm) colData)
          in
            makeAsciiCol (optVec, 10, not forVotable, SOME "ISO-8601 date", MetaDate)
          end
      | RelCol.KInstant =>
          let
            val optVec =
              Vector.map (Option.map CalendarFormat.toRfc3339Utc)
                (RelCol.toOptVector (RelCol.instant nm) colData)
          in
            makeAsciiCol (optVec, 20, not forVotable, SOME "ISO-8601 timestamp", MetaInstant)
          end
      | _ =>
          let
            val optVec = Vector.tabulate (nr, fn i => RelCol.showOptAt (colData, i))
          in
            makeAsciiCol (optVec, 1, not forVotable, NONE, MetaPlain)
          end
    end

  fun relToFitsTable (r : Rel.t) : FitsTable.t =
    let
      val m = Rel.materialize r
      val cols = Rel.columns m
    in
      if List.null cols then FitsTable.empty []
      else
        let
          val fitsCols = List.map (fn cd => #1 (relColToFitsColumn false cd)) cols
        in
          FitsTable.fromColumns fitsCols
        end
    end

  fun votableToRel (vt : AstroVo.votable_table) : Rel.t =
    let
      val tbl = #data vt
      val specs = FitsTable.schema tbl
      val fields = #fields vt
      val fieldMap =
        List.foldl (fn (vf : AstroVo.votable_field, acc) =>
          StringMap.insertIfAbsent (acc, lowerAscii (trimFitsString (#name vf)), vf))
          StringMap.empty fields
      val usePos = List.length fields = List.length specs
      fun matchFields ([], _, acc) = List.rev acc
        | matchFields (sp :: spRest, vfList, acc) =
            let
              val vfOpt =
                case (usePos, vfList) of
                  (true, vf :: _) =>
                    if lowerAscii (trimFitsString (#name vf)) = lowerAscii (trimFitsString (#name sp)) then
                      SOME vf
                    else StringMap.find (fieldMap, lowerAscii (trimFitsString (#name sp)))
                | _ => StringMap.find (fieldMap, lowerAscii (trimFitsString (#name sp)))
              val vfTail = case vfList of _ :: rest => rest | [] => []
            in
              matchFields (spRest, vfTail, fitsColToRelColData (tbl, sp, vfOpt) :: acc)
            end
    in
      if List.null specs then Rel.empty []
      else Rel.fromColumns (matchFields (specs, fields, []))
    end

  fun relToVotable {name : string option, coosys : AstroVo.votable_coosys list, rel : Rel.t}
      : AstroVo.votable_table =
    let
      val m = Rel.materialize rel
      val cols = Rel.columns m
      val pairs = List.map (relColToFitsColumn true) cols
      val fitsCols = List.map #1 pairs
      val metas = List.map #2 pairs
      val tbl = if List.null fitsCols then FitsTable.empty [] else FitsTable.fromColumns fitsCols
      val vt0 = AstroVo.fromFitsTable {name = name, coosys = coosys, table = tbl}
      fun enrichField (vf : AstroVo.votable_field, meta : rel_col_meta) : AstroVo.votable_field =
        case meta of
          MetaPlain => vf
        | MetaDate => {
            id = #id vf, name = #name vf, datatypeName = #datatypeName vf,
            arraysize = #arraysize vf, unit = #unit vf, ucd = #ucd vf,
            utype = #utype vf, xtype = SOME "date", description = #description vf
          }
        | MetaInstant => {
            id = #id vf, name = #name vf, datatypeName = #datatypeName vf,
            arraysize = #arraysize vf, unit = #unit vf, ucd = #ucd vf,
            utype = #utype vf, xtype = SOME "timestamp", description = #description vf
          }
      val fields' = ListPair.map enrichField (#fields vt0, metas)
    in
      {
        id = #id vt0,
        name = #name vt0,
        description = #description vt0,
        fields = fields',
        coosys = #coosys vt0,
        data = #data vt0
      }
    end

  (* ---- Photometry Sources -> Rel.t ---- *)

  fun sourcesToRel (srcs : AstroPhot.source vector) : Rel.t =
    let
      val n = Vector.length srcs
      fun colInt (name, proj : AstroPhot.source -> int) =
        RelCol.tabulate (RelCol.int name) n (fn i => proj (Vector.sub (srcs, i)))
      fun colInt64 (name, proj : AstroPhot.source -> Int64.int) =
        RelCol.tabulate (RelCol.int64 name) n (fn i => proj (Vector.sub (srcs, i)))
      fun colReal (name, proj : AstroPhot.source -> real) =
        RelCol.tabulate (RelCol.real name) n (fn i => proj (Vector.sub (srcs, i)))
    in
      Rel.fromColumns [
        colInt ("id", #id),
        colReal ("x", #x),
        colReal ("y", #y),
        colReal ("flux", #flux),
        colReal ("peak", #peak),
        colReal ("fwhm", #fwhm),
        colReal ("a", #semiMajor),
        colReal ("b", #semiMinor),
        colReal ("theta", #thetaRad),
        colReal ("kron_r", #kronRadius),
        colReal ("sharpness", #sharpness),
        colReal ("roundness", #roundness),
        colInt ("npix", #npix),
        colInt64 ("flags", fn s => Int64.fromLarge (Word32.toLargeInt (#flags s)))
      ]
    end

  (* ---- Spherical Cross-Match Join ---- *)

  fun freshRenamedCol (allReserved : unit StringMap.map, base : string) : string * unit StringMap.map =
    let
      val cand1 = base ^ "_right"
    in
      if not (StringMap.member (allReserved, cand1)) then
        (cand1, StringMap.insert (allReserved, cand1, ()))
      else
        let
          fun loop k =
            let val cand = base ^ "_right_" ^ Int.toString k
            in
              if not (StringMap.member (allReserved, cand)) then
                (cand, StringMap.insert (allReserved, cand, ()))
              else loop (k + 1)
            end
        in
          loop 2
        end
    end

  fun freshTempName (used : unit StringMap.map, prefix : string) : string * unit StringMap.map =
    let
      fun loop k =
        let val cand = prefix ^ Int.toString k
        in
          if not (StringMap.member (used, cand)) then
            (cand, StringMap.insert (used, cand, ()))
          else loop (k + 1)
        end
    in
      loop 0
    end

  fun skyJoin {left : Rel.t,
               right : Rel.t,
               leftRa : real RelCol.col,
               leftDec : real RelCol.col,
               rightRa : real RelCol.col,
               rightDec : real RelCol.col,
               maxSep : AstroConst.angle,
               sepCol : real RelCol.col} : Rel.t =
    let
      val ctx = "AstroRel.skyJoin"
      val maxSepRad = AstroConst.toRad maxSep
      val () =
        if not (Real.isFinite maxSepRad) orelse maxSepRad < 0.0 then
          invalidArg (ctx, "maxSep must be finite and non-negative")
        else ()
      val lMat = Rel.materialize left
      val rMat = Rel.materialize right
      val lRaVec = Rel.getColOpt leftRa lMat
      val lDecVec = Rel.getColOpt leftDec lMat
      val rRaVec = Rel.getColOpt rightRa rMat
      val rDecVec = Rel.getColOpt rightDec rMat
      val nL = Rel.nrows lMat
      val nR = Rel.nrows rMat

      val lNames = Rel.colNames lMat
      val rNames = Rel.colNames rMat
      val sepName = RelCol.name sepCol

      val usedLeft = List.foldl (fn (nm, m) => StringMap.insert (m, nm, ())) StringMap.empty lNames
      val () =
        if StringMap.member (usedLeft, sepName) then
          invalidArg (ctx, "sepCol '" ^ sepName ^ "' collides with an existing left column")
        else ()
      val taken0 = StringMap.insert (usedLeft, sepName, ())
      (* Reserve all existing right column names when minting disambiguated names so
         we never clobber a non-colliding `col_right` already present in `right`. *)
      val allReserved0 = List.foldl (fn (nm, m) => StringMap.insert (m, nm, ())) taken0 rNames

      fun planRightRenames ([], taken, allRes, renPairsRev, outNamesRev) =
            (List.rev renPairsRev, List.rev outNamesRev, allRes)
        | planRightRenames (rn :: rest, taken, allRes, renPairsRev, outNamesRev) =
            if not (StringMap.member (taken, rn)) then
              planRightRenames (rest, StringMap.insert (taken, rn, ()), allRes, renPairsRev, rn :: outNamesRev)
            else
              let
                val (rn', allRes') = freshRenamedCol (allRes, rn)
              in
                planRightRenames (rest, StringMap.insert (taken, rn', ()), allRes',
                                  (rn, rn') :: renPairsRev, rn' :: outNamesRev)
              end

      val (rightRenames, rightOutNames, allReserved1) = planRightRenames (rNames, taken0, allReserved0, [], [])
      val (lTmpName, allReserved2) = freshTempName (allReserved1, "__sky_join_lidx_")
      val (rTmpName, _) = freshTempName (allReserved2, "__sky_join_ridx_")

      fun collectRight (j, acc) =
        if j >= nR then Vector.fromList (List.rev acc)
        else
          case (Vector.sub (rRaVec, j), Vector.sub (rDecVec, j)) of
            (SOME ra, SOME dec) =>
              if Real.isFinite ra andalso Real.isFinite dec then
                collectRight (j + 1, (AstroFrame.icrsDeg (ra, dec), j) :: acc)
              else collectRight (j + 1, acc)
          | _ => collectRight (j + 1, acc)

      val rightEntries = collectRight (0, [])
      val skyIdx = AstroVo.buildSkyIndex rightEntries

      fun matchLeft (i, lAcc, rAcc, sAcc) =
        if i >= nL then (Vector.fromList (List.rev lAcc),
                         Vector.fromList (List.rev rAcc),
                         Vector.fromList (List.rev sAcc))
        else
          case (Vector.sub (lRaVec, i), Vector.sub (lDecVec, i)) of
            (SOME ra, SOME dec) =>
              if Real.isFinite ra andalso Real.isFinite dec then
                let
                  val q = AstroFrame.icrsDeg (ra, dec)
                in
                  case AstroVo.nearestK skyIdx {center = q, k = 1} of
                    (_, sepRad, rIdx) :: _ =>
                      if sepRad <= maxSepRad then
                        let val sepArcsec = AstroConst.toArcsec (AstroConst.rad sepRad)
                        in matchLeft (i + 1, i :: lAcc, rIdx :: rAcc, sepArcsec :: sAcc) end
                      else matchLeft (i + 1, lAcc, rAcc, sAcc)
                  | [] => matchLeft (i + 1, lAcc, rAcc, sAcc)
                end
              else matchLeft (i + 1, lAcc, rAcc, sAcc)
          | _ => matchLeft (i + 1, lAcc, rAcc, sAcc)

      val (lMatchIdx, rMatchIdx, sepMatchVec) = matchLeft (0, [], [], [])

      (* Strip input FDs on temporary row-indexed relations so dropping synthetic
         row-index columns in `Rel.projectNames` never triggers a false SchemaError
         when `left` or `right` carries declared candidate keys. *)
      val lBase = Rel.fromColumns (Rel.columns lMat)
      val rBase = Rel.fromColumns (Rel.columns rMat)
      val lIdxCol = RelCol.tabulate (RelCol.int lTmpName) nL (fn i => i)
      val rIdxCol = RelCol.tabulate (RelCol.int rTmpName) nR (fn j => j)
      val lWithIdx = Rel.hstack [lBase, Rel.fromColumns [lIdxCol]]
      val rRenamed = if List.null rightRenames then rBase else Rel.renameCols rightRenames rBase
      val rWithIdx = Rel.hstack [rRenamed, Rel.fromColumns [rIdxCol]]

      val matchRel = Rel.fromColumns [
        RelCol.fromVector (RelCol.int lTmpName) lMatchIdx,
        RelCol.fromVector (RelCol.int rTmpName) rMatchIdx,
        RelCol.fromVector sepCol sepMatchVec
      ]

      val j1 = Rel.equijoinOn [(lTmpName, lTmpName)] (lWithIdx, matchRel)
      val j2 = Rel.equijoinOn [(rTmpName, rTmpName)] (j1, rWithIdx)
      val outOrder = lNames @ rightOutNames @ [sepName]
    in
      Rel.materialize (Rel.projectNames outOrder j2)
    end
end
