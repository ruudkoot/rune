(* High-level TOML 1.1.0 / 1.0.0 data model, parser, emitter, lib/pretty layout,
   lib/json bridge, and official toml-test tagged-JSON codec (M4 & M5). *)

(* Implements: TOML *)
structure Toml :> TOML =
struct
  datatype value =
      Bool of bool
    | Int of IntInf.int
    | Float of real
    | String of string
    | OffsetDateTime of TomlDateTime.offset_datetime
    | LocalDateTime of TomlDateTime.local_datetime
    | LocalDate of TomlDateTime.local_date
    | LocalTime of TomlDateTime.local_time
    | Array of value list
    | Table of (string * value) list

  type table = (string * value) list

  datatype null_policy =
      RejectNull
    | OmitNullFields
    | NullAsEmptyString

  datatype role =
      TableHeaderRole
    | KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | DateTimeRole
    | CommentRole
    | PunctRole

  fun tomlErr (cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  (* ---- Atomic file I/O helpers ---- *)
  val tmpSeq = ref 0

  fun writeAllFd (fd : Posix.IO.file_desc, bytes : Word8Vector.vector) : unit =
    let
      val len = Word8Vector.length bytes
      fun loop off =
        if off >= len then ()
        else
          let
            val slice = Word8VectorSlice.slice (bytes, off, NONE)
            val wrote = Posix.IO.writeVec (fd, slice)
          in
            if wrote <= 0 then tomlErr (TomlPos.Io, "IO02", "short write to file")
            else loop (off + wrote)
          end
    in
      loop 0
    end

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val seq = !tmpSeq
      val () = tmpSeq := seq + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val tmpPath = path ^ ".toml.tmp." ^ Int.toString pid ^ "." ^ Int.toString seq
      val mode = Posix.FileSys.S.flags [
        Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
        Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth
      ]
      val fd =
        Posix.FileSys.createf (
          tmpPath,
          Posix.FileSys.O_WRONLY,
          Posix.FileSys.O.flags [Posix.FileSys.O.trunc, Posix.FileSys.O.excl],
          mode
        )
        handle OS.SysErr (msg, _) => tomlErr (TomlPos.Io, "IO03", "cannot create temp file " ^ tmpPath ^ ": " ^ msg)
      fun cleanup () =
        (Posix.IO.close fd handle _ => ();
         OS.FileSys.remove tmpPath handle _ => ())
      val () =
        (writeAllFd (fd, bytes);
         Posix.IO.fsync fd;
         Posix.IO.close fd;
         OS.FileSys.rename {old = tmpPath, new = path})
        handle TomlPos.TomlError e => (cleanup (); raise TomlPos.TomlError e)
             | OS.SysErr (msg, _) => (cleanup (); tomlErr (TomlPos.Io, "IO04", "atomic write failed for " ^ path ^ ": " ^ msg))
             | ex => (cleanup (); raise ex)
    in
      ()
    end

  fun readFileBytes (path : string) : Word8Vector.vector =
    let
      val ins =
        BinIO.openIn path
        handle IO.Io {name, ...} => tomlErr (TomlPos.Io, "IO01", "cannot open file: " ^ name)
      val bytes =
        (BinIO.inputAll ins before BinIO.closeIn ins)
        handle ex => (BinIO.closeIn ins handle _ => (); raise ex)
    in
      bytes
    end

  (* ---- Parsing via TomlStream + TomlTableState ---- *)
  fun parseFromReader (cfg : TomlConfig.config, r : TomlStream.reader) : value =
    let
      val b : value TomlTableState.builder = TomlTableState.create (TomlConfig.limitsOf cfg)

      fun nextNonComment () =
        case TomlStream.next r of
          NONE => NONE
        | SOME (TomlStream.Comment _, _) => nextNonComment ()
        | SOME pair => SOME pair

      fun readValue (ev, sp) : value TomlTableState.node =
        case ev of
          TomlStream.BoolVal x => TomlTableState.Scalar (Bool x)
        | TomlStream.IntVal {value, ...} => TomlTableState.Scalar (Int value)
        | TomlStream.FloatVal {raw} => TomlTableState.Scalar (Float (TomlLexer.rawFloatToReal raw))
        | TomlStream.StringVal {value, ...} => TomlTableState.Scalar (String value)
        | TomlStream.TemporalVal (TomlDateTime.OffsetDateTime dt) => TomlTableState.Scalar (OffsetDateTime dt)
        | TomlStream.TemporalVal (TomlDateTime.LocalDateTime dt) => TomlTableState.Scalar (LocalDateTime dt)
        | TomlStream.TemporalVal (TomlDateTime.LocalDate d) => TomlTableState.Scalar (LocalDate d)
        | TomlStream.TemporalVal (TomlDateTime.LocalTime t) => TomlTableState.Scalar (LocalTime t)
        | TomlStream.ArrayStart =>
            let
              fun arrLoop acc =
                case nextNonComment () of
                  NONE => tomlErr (TomlPos.Syntax, "A001", "unterminated array")
                | SOME (TomlStream.ArrayEnd, _) => TomlTableState.StaticArray (List.rev acc)
                | SOME pair => arrLoop (readValue pair :: acc)
            in
              arrLoop []
            end
        | TomlStream.InlineTableStart =>
            let
              val (tbl, sc) = TomlTableState.newInlineTable (b, sp)
              fun inlineLoop () =
                case nextNonComment () of
                  NONE => tomlErr (TomlPos.Syntax, "I001", "unterminated inline table")
                | SOME (TomlStream.InlineTableEnd, _) =>
                    (TomlTableState.freezeInline tbl; TomlTableState.TableNode tbl)
                | SOME (TomlStream.Key ks, ksp) =>
                    (case nextNonComment () of
                       NONE => tomlErr (TomlPos.Syntax, "V001", "expected value in inline table")
                     | SOME vpair =>
                         let
                           val vnd = readValue vpair
                         in
                           TomlTableState.bindInTable (b, ksp, tbl, sc, List.map #name ks, vnd);
                           inlineLoop ()
                         end)
                | SOME _ => tomlErr (TomlPos.Syntax, "I002", "expected key or '}' in inline table")
            in
              inlineLoop ()
            end
        | _ => tomlErr (TomlPos.Syntax, "V002", "unexpected event in value position")

      fun topLoop () =
        case nextNonComment () of
          NONE => TomlTableState.projectTable (Array, Table, fn v => v) (#root b)
        | SOME (TomlStream.DocumentStart, _) => topLoop ()
        | SOME (TomlStream.DocumentEnd, _) =>
            TomlTableState.projectTable (Array, Table, fn v => v) (#root b)
        | SOME (TomlStream.TableHeader ks, sp) =>
            (TomlTableState.openTableHeader (b, sp, List.map #name ks);
             topLoop ())
        | SOME (TomlStream.ArrayTableHeader ks, sp) =>
            (TomlTableState.openArrayTableHeader (b, sp, List.map #name ks);
             topLoop ())
        | SOME (TomlStream.Key ks, sp) =>
            (case nextNonComment () of
               NONE => tomlErr (TomlPos.Syntax, "V001", "expected value after '='")
             | SOME vpair =>
                 let
                   val vnd = readValue vpair
                 in
                   TomlTableState.bindCurrent (b, sp, List.map #name ks, vnd);
                   topLoop ()
                 end)
        | SOME _ => tomlErr (TomlPos.Syntax, "E004", "unexpected top-level event")
    in
      topLoop ()
    end

  fun parseWith cfg s =
    parseFromReader (cfg, TomlStream.fromString cfg s)

  fun parse s = parseWith TomlConfig.default s

  fun parseTable cfg s =
    case parseWith cfg s of
      Table kvs => kvs
    | _ => tomlErr (TomlPos.Syntax, "E005", "root TOML value must be a table")

  fun parseBytes cfg bytes =
    parseFromReader (cfg, TomlStream.fromBytes cfg bytes)

  fun parseFile cfg path =
    let
      val cfg' =
        case TomlConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => TomlConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (readFileBytes path)
    end

  (* ---- Encoding ---- *)
  fun isTable (Table _) = true
    | isTable _ = false

  fun isArrayOfTables (Array (Table _ :: rest)) = List.all isTable rest
    | isArrayOfTables _ = false

  fun checkNoDupKeys (kvs : table) : unit =
    let
      fun loop (seen, []) = ()
        | loop (seen, (k, _) :: rest) =
            let
              val () = TomlEmitter.validateUtf8 k
            in
              case StringMap.find (seen, k) of
                SOME () => tomlErr (TomlPos.DuplicateKey, "E102", "duplicate table key on encode: " ^ k)
              | NONE => loop (StringMap.insert (seen, k, ()), rest)
            end
    in
      loop (StringMap.empty, kvs)
    end

  fun maybeSort (opts : TomlConfig.emit_config) (kvs : table) : table =
    if #sortKeys opts then
      ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) kvs
    else kvs

  fun canPreferInline (opts : TomlConfig.emit_config) (kvs : table) : bool =
    #preferInlineTables opts
    andalso List.length kvs <= #inlineTableMaxKeys opts
    andalso List.all (fn (_, v) =>
      case v of
        Table _ => false
      | Array xs => List.all (fn x => not (isTable x)) xs
      | _ => true) kvs

  fun encodeInlineVal (opts : TomlConfig.emit_config) (v : value) : string =
    case v of
      Bool true => "true"
    | Bool false => "false"
    | Int n => TomlEmitter.formatInt n
    | Float x => TomlEmitter.formatFloat x
    | String s => TomlEmitter.formatAutoString opts s
    | OffsetDateTime dt => TomlDateTime.formatOffsetDateTime dt
    | LocalDateTime dt => TomlDateTime.formatLocalDateTime dt
    | LocalDate d => TomlDateTime.formatLocalDate d
    | LocalTime t => TomlDateTime.formatLocalTime t
    | Array xs =>
        let
          val items = List.map (encodeInlineVal opts) xs
        in
          "[" ^ String.concatWith ", " items ^ "]"
        end
    | Table kvs =>
        let
          val () = checkNoDupKeys kvs
          val sorted = maybeSort opts kvs
          val pairs =
            List.map (fn (k, vv) => TomlEmitter.formatKey k ^ " = " ^ encodeInlineVal opts vv) sorted
        in
          if List.null pairs then "{}"
          else "{ " ^ String.concatWith ", " pairs ^ " }"
        end

  fun encodeTable (opts : TomlConfig.emit_config) (rootKvs : table) : string =
    let
      val nl = #lineEnding opts
      val buf = CharBuf.new 256
      val wroteAny = ref false

      fun emitBlankIfNeeded () =
        if !wroteAny then CharBuf.pushString (buf, nl) else ()

      fun emitTable (path : string list, kvs : table, forceHeader : bool) : unit =
        let
          val () = checkNoDupKeys kvs
          val ordered = maybeSort opts kvs

          fun isDirect (_, v) =
            case v of
              Table sub => canPreferInline opts sub
            | Array _ => not (isArrayOfTables v)
            | _ => true

          val directs = List.filter isDirect ordered
          val sections = List.filter (not o isDirect) ordered

          val needHeader =
            not (List.null path)
            andalso (forceHeader orelse not (List.null directs) orelse List.null sections)

          val () =
            if needHeader then
              (emitBlankIfNeeded ();
               CharBuf.pushString (buf, "[" ^ TomlEmitter.formatDottedKey path ^ "]" ^ nl);
               wroteAny := true)
            else ()

          val () =
            List.app (fn (k, v) =>
              (CharBuf.pushString (buf, TomlEmitter.formatKey k ^ " = " ^ encodeInlineVal opts v ^ nl);
               wroteAny := true)) directs

          val () =
            List.app (fn (k, v) =>
              let
                val childPath = path @ [k]
              in
                case v of
                  Table sub => emitTable (childPath, sub, false)
                | Array elems =>
                    List.app (fn elem =>
                      case elem of
                        Table ekvs =>
                          let
                            val () = checkNoDupKeys ekvs
                            val eord = maybeSort opts ekvs
                            val edirects = List.filter isDirect eord
                            val esections = List.filter (not o isDirect) eord
                          in
                            emitBlankIfNeeded ();
                            CharBuf.pushString (buf, "[[" ^ TomlEmitter.formatDottedKey childPath ^ "]]" ^ nl);
                            wroteAny := true;
                            List.app (fn (ek, ev) =>
                              CharBuf.pushString (buf, TomlEmitter.formatKey ek ^ " = " ^ encodeInlineVal opts ev ^ nl))
                              edirects;
                            List.app (fn (ek, ev) =>
                              case ev of
                                Table sub2 => emitTable (childPath @ [ek], sub2, false)
                              | Array elems2 =>
                                  (* Nested array of tables *)
                                  List.app (fn subEl =>
                                    case subEl of
                                      Table skvs => emitTableAot (childPath @ [ek], skvs)
                                    | _ => ()) elems2
                              | _ => ()) esections
                          end
                      | _ => ()) elems
                | _ => ()
              end) sections
        in
          ()
        end

      and emitTableAot (path : string list, kvs : table) : unit =
        let
          val () = checkNoDupKeys kvs
          val ordered = maybeSort opts kvs
          fun isDirect (_, v) =
            case v of
              Table sub => canPreferInline opts sub
            | Array _ => not (isArrayOfTables v)
            | _ => true
          val directs = List.filter isDirect ordered
          val sections = List.filter (not o isDirect) ordered
        in
          emitBlankIfNeeded ();
          CharBuf.pushString (buf, "[[" ^ TomlEmitter.formatDottedKey path ^ "]]" ^ nl);
          wroteAny := true;
          List.app (fn (k, v) =>
            CharBuf.pushString (buf, TomlEmitter.formatKey k ^ " = " ^ encodeInlineVal opts v ^ nl))
            directs;
          List.app (fn (k, v) =>
            let val childPath = path @ [k] in
              case v of
                Table sub => emitTable (childPath, sub, false)
              | Array elems =>
                  List.app (fn el =>
                    case el of
                      Table skvs => emitTableAot (childPath, skvs)
                    | _ => ()) elems
              | _ => ()
            end) sections
        end

      val () = emitTable ([], rootKvs, false)
    in
      CharBuf.contents buf
    end

  fun encodeWith opts v =
    case v of
      Table kvs => encodeTable opts kvs
    | _ => tomlErr (TomlPos.Serialization, "E103", "TOML root value must be a Table")

  fun encode v = encodeWith TomlConfig.defaultEmit v

  fun writeFile opts path v =
    atomicWriteBytes (path, Byte.stringToBytes (encodeWith opts v))

  (* ---- lib/pretty syntax-annotated layout ---- *)
  fun toDoc (opts : TomlConfig.emit_config) (v : value) : role Pretty.doc =
    let
      fun ann (r, s) = Pretty.annotate (r, Pretty.text s)
      val eqDoc = Pretty.concat [Pretty.text " ", ann (PunctRole, "="), Pretty.text " "]

      fun docInline val' =
        case val' of
          Bool b => ann (BoolRole, if b then "true" else "false")
        | Int n => ann (NumberRole, TomlEmitter.formatInt n)
        | Float x => ann (NumberRole, TomlEmitter.formatFloat x)
        | String s => ann (StringRole, TomlEmitter.formatAutoString opts s)
        | OffsetDateTime dt => ann (DateTimeRole, TomlDateTime.formatOffsetDateTime dt)
        | LocalDateTime dt => ann (DateTimeRole, TomlDateTime.formatLocalDateTime dt)
        | LocalDate d => ann (DateTimeRole, TomlDateTime.formatLocalDate d)
        | LocalTime t => ann (DateTimeRole, TomlDateTime.formatLocalTime t)
        | Array xs =>
            Pretty.sequence {opening = "[", closing = "]", separator = ","}
              (List.map docInline xs)
        | Table kvs =>
            let
              val ordered = maybeSort opts kvs
              val items =
                List.map (fn (k, vv) =>
                  Pretty.concat [ann (KeyRole, TomlEmitter.formatKey k), eqDoc, docInline vv])
                  ordered
            in
              if List.null items then ann (PunctRole, "{}")
              else Pretty.sequence {opening = "{ ", closing = " }", separator = ","} items
            end

      fun docTable (path : string list, kvs : table, isAot : bool) : role Pretty.doc list =
        let
          val ordered = maybeSort opts kvs
          fun isDirect (_, vv) =
            case vv of
              Table sub => canPreferInline opts sub
            | Array _ => not (isArrayOfTables vv)
            | _ => true
          val directs = List.filter isDirect ordered
          val sections = List.filter (not o isDirect) ordered
          val headerDocs =
            if List.null path then []
            else if isAot then
              [ann (TableHeaderRole, "[[" ^ TomlEmitter.formatDottedKey path ^ "]]")]
            else if not (List.null directs) orelse List.null sections then
              [ann (TableHeaderRole, "[" ^ TomlEmitter.formatDottedKey path ^ "]")]
            else []
          val directDocs =
            List.map (fn (k, vv) =>
              Pretty.concat [ann (KeyRole, TomlEmitter.formatKey k), eqDoc, docInline vv])
              directs
          val block =
            if List.null headerDocs andalso List.null directDocs then []
            else
              [Pretty.concat (
                case headerDocs @ directDocs of
                  [] => []
                | d :: ds => d :: List.concat (List.map (fn x => [Pretty.hardline, x]) ds))]
          val childBlocks =
            List.concat (List.map (fn (k, vv) =>
              let val cp = path @ [k] in
                case vv of
                  Table sub => docTable (cp, sub, false)
                | Array elems =>
                    List.concat (List.map (fn el =>
                      case el of
                        Table skvs => docTable (cp, skvs, true)
                      | _ => []) elems)
                | _ => []
              end) sections)
        in
          block @ childBlocks
        end
    in
      case v of
        Table kvs =>
          (case docTable ([], kvs, false) of
             [] => Pretty.empty
           | b :: bs =>
               Pretty.concat (b :: List.concat (List.map (fn x => [Pretty.hardline, Pretty.hardline, x]) bs) @ [Pretty.hardline]))
      | _ => docInline v
    end

  fun prettyWith opts width v =
    Pretty.render width (toDoc opts v)

  fun pretty width v =
    prettyWith TomlConfig.defaultEmit width v

  (* ---- JSON (RFC 8259) & official toml-test tagged-JSON bridges ---- *)
  fun toJson (v : value) : Json.value =
    case v of
      Bool b => Json.Bool b
    | Int n => Json.intInf n
    | Float x =>
        if Real.isFinite x then Json.Number (TomlEmitter.formatFloat x)
        else Json.Null
    | String s => Json.String s
    | OffsetDateTime dt => Json.String (TomlDateTime.formatOffsetDateTime dt)
    | LocalDateTime dt => Json.String (TomlDateTime.formatLocalDateTime dt)
    | LocalDate d => Json.String (TomlDateTime.formatLocalDate d)
    | LocalTime t => Json.String (TomlDateTime.formatLocalTime t)
    | Array xs => Json.Array (List.map toJson xs)
    | Table kvs => Json.Object (List.map (fn (k, vv) => (k, toJson vv)) kvs)

  fun toJsonStrict (v : value) : Json.value =
    case v of
      Bool b => Json.Bool b
    | Int n => Json.intInf n
    | Float x =>
        if Real.isFinite x then Json.Number (TomlEmitter.formatFloat x)
        else tomlErr (TomlPos.Serialization, "J001", "non-finite float cannot be represented in strict JSON")
    | String s => Json.String s
    | OffsetDateTime _ => tomlErr (TomlPos.Serialization, "J002", "TOML OffsetDateTime has no native JSON type")
    | LocalDateTime _ => tomlErr (TomlPos.Serialization, "J002", "TOML LocalDateTime has no native JSON type")
    | LocalDate _ => tomlErr (TomlPos.Serialization, "J002", "TOML LocalDate has no native JSON type")
    | LocalTime _ => tomlErr (TomlPos.Serialization, "J002", "TOML LocalTime has no native JSON type")
    | Array xs => Json.Array (List.map toJsonStrict xs)
    | Table kvs => Json.Object (List.map (fn (k, vv) => (k, toJsonStrict vv)) kvs)

  fun jsonNumberToToml (s : string) : value =
    let
      val isFloat =
        CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s
    in
      if isFloat then
        Float (TomlLexer.rawFloatToReal s)
      else
        case Json.toIntInf (Json.Number s) of
          SOME n => Int n
        | NONE => Float (TomlLexer.rawFloatToReal s)
    end

  fun fromJson (policy : null_policy) (j : Json.value) : value =
    let
      fun conv v =
        case v of
          Json.Null =>
            (case policy of
               RejectNull => tomlErr (TomlPos.Serialization, "J003", "TOML has no null value")
             | OmitNullFields => tomlErr (TomlPos.Serialization, "J003", "TOML array cannot contain null")
             | NullAsEmptyString => String "")
        | Json.Bool b => Bool b
        | Json.Number s => jsonNumberToToml s
        | Json.String s => String s
        | Json.Array xs => Array (List.map conv xs)
        | Json.Object kvs =>
            let
              fun foldEntry ((k, vv), acc) =
                case (policy, vv) of
                  (OmitNullFields, Json.Null) => acc
                | _ => (k, conv vv) :: acc
            in
              Table (List.rev (List.foldl foldEntry [] kvs))
            end
    in
      conv j
    end

  fun fromJsonStrict (j : Json.value) : value =
    case j of
      Json.Object _ => fromJson RejectNull j
    | _ => tomlErr (TomlPos.Serialization, "J004", "TOML root document must be a JSON object")

  fun mkTagged (ty : string, v : string) : Json.value =
    Json.Object [("type", Json.String ty), ("value", Json.String v)]

  fun toTaggedJson (v : value) : Json.value =
    case v of
      String s => mkTagged ("string", s)
    | Int n => mkTagged ("integer", TomlEmitter.formatInt n)
    | Float x => mkTagged ("float", TomlEmitter.formatFloat x)
    | Bool b => mkTagged ("bool", if b then "true" else "false")
    | OffsetDateTime dt => mkTagged ("datetime", TomlDateTime.formatOffsetDateTime dt)
    | LocalDateTime dt => mkTagged ("datetime-local", TomlDateTime.formatLocalDateTime dt)
    | LocalDate d => mkTagged ("date-local", TomlDateTime.formatLocalDate d)
    | LocalTime t => mkTagged ("time-local", TomlDateTime.formatLocalTime t)
    | Array xs => Json.Array (List.map toTaggedJson xs)
    | Table kvs => Json.Object (List.map (fn (k, vv) => (k, toTaggedJson vv)) kvs)

  fun isLeafTag t =
    t = "string" orelse t = "integer" orelse t = "float" orelse t = "bool"
    orelse t = "datetime" orelse t = "datetime-local" orelse t = "date-local" orelse t = "time-local"

  fun decodeTaggedLeaf (ty : string, s : string) : value =
    case ty of
      "string" => String s
    | "bool" =>
        if s = "true" then Bool true
        else if s = "false" then Bool false
        else tomlErr (TomlPos.Syntax, "J005", "invalid tagged bool: " ^ s)
    | "integer" =>
        let
          val neg = String.size s > 0 andalso String.sub (s, 0) = #"-"
          val body =
            if neg orelse (String.size s > 0 andalso String.sub (s, 0) = #"+") then
              String.extract (s, 1, NONE)
            else s
        in
          case IntInf.fromString body of
            SOME mag => Int (if neg then ~mag else mag)
          | NONE => tomlErr (TomlPos.Syntax, "J006", "invalid tagged integer: " ^ s)
        end
    | "float" => Float (TomlLexer.rawFloatToReal s)
    | "datetime" => OffsetDateTime (TomlDateTime.parseOffsetDateTime TomlConfig.V1_1 s)
    | "datetime-local" => LocalDateTime (TomlDateTime.parseLocalDateTime TomlConfig.V1_1 s)
    | "date-local" => LocalDate (TomlDateTime.parseLocalDate s)
    | "time-local" => LocalTime (TomlDateTime.parseLocalTime TomlConfig.V1_1 s)
    | _ => tomlErr (TomlPos.Syntax, "J007", "unknown toml-test tag: " ^ ty)

  fun fromTaggedJson (j : Json.value) : value =
    case j of
      Json.Array xs => Array (List.map fromTaggedJson xs)
    | Json.Object kvs =>
        (case kvs of
           [("type", Json.String ty), ("value", Json.String v)] =>
             if isLeafTag ty then decodeTaggedLeaf (ty, v)
             else tomlErr (TomlPos.Syntax, "J007", "unknown toml-test tag: " ^ ty)
         | [("value", Json.String v), ("type", Json.String ty)] =>
             if isLeafTag ty then decodeTaggedLeaf (ty, v)
             else tomlErr (TomlPos.Syntax, "J007", "unknown toml-test tag: " ^ ty)
         | _ =>
             Table (List.map (fn (k, vv) => (k, fromTaggedJson vv)) kvs))
    | _ => tomlErr (TomlPos.Syntax, "J008", "unexpected bare primitive in tagged JSON")

  (* ---- Equality & total ordering ---- *)
  fun compareFloatStrict (a : real, b : real) : order =
    case (Real.isNan a, Real.isNan b) of
      (true, true) => EQUAL
    | (true, false) => GREATER
    | (false, true) => LESS
    | (false, false) =>
        if Real.== (a, 0.0) andalso Real.== (b, 0.0) then
          (case (Real.signBit a, Real.signBit b) of
             (true, false) => LESS
           | (false, true) => GREATER
           | _ => EQUAL)
        else Real.compare (a, b)

  fun equalFloatSemantic (a : real, b : real) : bool =
    if Real.isNan a andalso Real.isNan b then true
    else if Real.isNan a orelse Real.isNan b then false
    else Real.== (a, b)

  fun sortTable (kvs : table) : table =
    ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) kvs

  fun compareList cmp ([], []) = EQUAL
    | compareList _ ([], _ :: _) = LESS
    | compareList _ (_ :: _, []) = GREATER
    | compareList cmp (x :: xs, y :: ys) =
        (case cmp (x, y) of
           EQUAL => compareList cmp (xs, ys)
         | ord => ord)

  fun typeRank v =
    case v of
      Bool _ => 0
    | Int _ => 1
    | Float _ => 2
    | String _ => 3
    | OffsetDateTime _ => 4
    | LocalDateTime _ => 5
    | LocalDate _ => 6
    | LocalTime _ => 7
    | Array _ => 8
    | Table _ => 9

  fun compare (a : value, b : value) : order =
    case (a, b) of
      (Bool x, Bool y) =>
        if x = y then EQUAL else if y then LESS else GREATER
    | (Int x, Int y) => IntInf.compare (x, y)
    | (Float x, Float y) => compareFloatStrict (x, y)
    | (String x, String y) => String.compare (x, y)
    | (OffsetDateTime x, OffsetDateTime y) =>
        TomlDateTime.compareTemporal (TomlDateTime.OffsetDateTime x, TomlDateTime.OffsetDateTime y)
    | (LocalDateTime x, LocalDateTime y) => DateTime.comparePlain (x, y)
    | (LocalDate x, LocalDate y) => CivilDate.compare (x, y)
    | (LocalTime x, LocalTime y) => TimeOfDay.compare (x, y)
    | (Array xs, Array ys) => compareList compare (xs, ys)
    | (Table xs, Table ys) =>
        compareList (fn ((k1, v1), (k2, v2)) =>
          case String.compare (k1, k2) of
            EQUAL => compare (v1, v2)
          | ord => ord) (sortTable xs, sortTable ys)
    | _ => Int.compare (typeRank a, typeRank b)

  fun equal (a, b) = compare (a, b) = EQUAL

  fun equalSemantic (a : value, b : value) : bool =
    case (a, b) of
      (Bool x, Bool y) => x = y
    | (Int x, Int y) => x = y
    | (Float x, Float y) => equalFloatSemantic (x, y)
    | (String x, String y) => x = y
    | (OffsetDateTime x, OffsetDateTime y) => TomlDateTime.equalInstant (x, y)
    | (LocalDateTime x, LocalDateTime y) => DateTime.comparePlain (x, y) = EQUAL
    | (LocalDate x, LocalDate y) => CivilDate.compare (x, y) = EQUAL
    | (LocalTime x, LocalTime y) => TimeOfDay.compare (x, y) = EQUAL
    | (Array xs, Array ys) =>
        List.length xs = List.length ys
        andalso ListPair.all equalSemantic (xs, ys)
    | (Table xs, Table ys) =>
        let
          val sx = sortTable xs
          val sy = sortTable ys
        in
          List.length sx = List.length sy
          andalso ListPair.all (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso equalSemantic (v1, v2)) (sx, sy)
        end
    | _ => false

  (* ---- Typed accessors ---- *)
  fun toBool (Bool b) = SOME b | toBool _ = NONE
  fun toInt (Int i) = (SOME (IntInf.toInt i) handle Overflow => NONE) | toInt _ = NONE
  fun toIntInf (Int i) = SOME i | toIntInf _ = NONE
  fun toReal (Float r) = SOME r | toReal _ = NONE
  fun toStringVal (String s) = SOME s | toStringVal _ = NONE
  fun toOffsetDateTime (OffsetDateTime dt) = SOME dt | toOffsetDateTime _ = NONE
  fun toLocalDateTime (LocalDateTime dt) = SOME dt | toLocalDateTime _ = NONE
  fun toLocalDate (LocalDate d) = SOME d | toLocalDate _ = NONE
  fun toLocalTime (LocalTime t) = SOME t | toLocalTime _ = NONE
  fun toArray (Array xs) = SOME xs | toArray _ = NONE
  fun toTable (Table kvs) = SOME kvs | toTable _ = NONE

  fun getField (k, Table kvs) =
        Option.map #2 (List.find (fn (kk, _) => kk = k) kvs)
    | getField _ = NONE

  fun getIndex (i, Array xs) =
        if i < 0 then NONE
        else (SOME (List.nth (xs, i)) handle Subscript => NONE)
    | getIndex _ = NONE

  fun getIn ([], v) = SOME v
    | getIn (k :: ks, v) =
        (case getField (k, v) of
           SOME child => getIn (ks, child)
         | NONE => NONE)

  fun keys (Table kvs) = List.map #1 kvs
    | keys _ = []
end
