(* Unified JSON (RFC 8259 / JSONC / JSON5 / NDJSON / RFC 7464 / RFC 8785 JCS /
   Pretty / exact decimal equality / typed accessors) built cleanly over
   JsonStream and JsonUtil. *)

(* Implements: JSON *)
structure Json :> JSON =
struct
  datatype value =
      Null
    | Bool of bool
    | Number of string
    | String of string
    | Array of value list
    | Object of (string * value) list

  datatype role =
      KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | NullRole
    | CommentRole
    | PunctRole

  val maxDepth = 512

  (* ---- Stream-to-value builder (respects duplicate_key_policy in O(N log N)) ---- *)

  datatype build_frame =
      BArr of value list
    | BObj of (int * string * value) list * int JsonUtil.StrMap.t * int * string option * JsonPos.span

  fun insertMember (policy : JsonConfig.duplicate_key_policy, sp : JsonPos.span,
                    revAcc : (int * string * value) list, seen : int JsonUtil.StrMap.t,
                    seq : int, k : string, v : value) : (int * string * value) list * int JsonUtil.StrMap.t * int =
    case policy of
      JsonConfig.PreserveAll => ((seq, k, v) :: revAcc, seen, seq + 1)
    | JsonConfig.RejectDuplicate =>
        (case JsonUtil.StrMap.find (seen, k) of
           SOME _ =>
             raise JsonPos.JsonError {
               category = JsonPos.DuplicateKey,
               code = "E_DUPLICATE_KEY",
               message = "duplicate object key '" ^ k ^ "'",
               span = sp,
               context = NONE
             }
         | NONE => ((seq, k, v) :: revAcc, JsonUtil.StrMap.insert (seen, k, seq), seq + 1))
    | JsonConfig.KeepFirst =>
        (case JsonUtil.StrMap.find (seen, k) of
           SOME _ => (revAcc, seen, seq + 1)
         | NONE => ((seq, k, v) :: revAcc, JsonUtil.StrMap.insert (seen, k, seq), seq + 1))
    | JsonConfig.KeepLast =>
        ((seq, k, v) :: revAcc, JsonUtil.StrMap.insert (seen, k, seq), seq + 1)

  fun finishObject (policy : JsonConfig.duplicate_key_policy,
                    revAcc : (int * string * value) list,
                    seen : int JsonUtil.StrMap.t) : (string * value) list =
    case policy of
      JsonConfig.KeepLast =>
        List.foldl (fn ((s, k, v), acc) =>
          case JsonUtil.StrMap.find (seen, k) of
            SOME lastS => if lastS = s then (k, v) :: acc else acc
          | NONE => acc) [] revAcc
    | _ =>
        List.foldl (fn ((_, k, v), acc) => (k, v) :: acc) [] revAcc

  fun collectStream (cfg : JsonConfig.config, reader : JsonStream.reader) : value list =
    let
      val dupPolicy = JsonConfig.duplicateKeysOf cfg
      fun pushVal (v, [], roots) = ([], v :: roots)
        | pushVal (v, BArr xs :: rest, roots) = (BArr (v :: xs) :: rest, roots)
        | pushVal (v, BObj (ms, seen, seq, SOME k, ksp) :: rest, roots) =
            let val (ms', seen', seq') = insertMember (dupPolicy, ksp, ms, seen, seq, k, v)
            in (BObj (ms', seen', seq', NONE, ksp) :: rest, roots) end
        | pushVal (_, BObj (_, _, _, NONE, sp) :: _, _) =
            raise JsonPos.JsonError {
              category = JsonPos.Syntax,
              code = "E_INTERNAL",
              message = "value without preceding object key",
              span = sp,
              context = NONE
            }
      fun loop (stack, roots) =
        case JsonStream.next reader of
          NONE => List.rev roots
        | SOME (ev, sp) =>
            (case ev of
               JsonStream.Comment _ => loop (stack, roots)
             | JsonStream.NullVal => loop (pushVal (Null, stack, roots))
             | JsonStream.BoolVal b => loop (pushVal (Bool b, stack, roots))
             | JsonStream.NumberVal s => loop (pushVal (Number s, stack, roots))
             | JsonStream.StringVal s => loop (pushVal (String s, stack, roots))
             | JsonStream.ArrayStart => loop (BArr [] :: stack, roots)
             | JsonStream.ArrayEnd =>
                 (case stack of
                    BArr xs :: rest => loop (pushVal (Array (List.rev xs), rest, roots))
                  | _ => raise JsonPos.JsonError {
                           category = JsonPos.Syntax, code = "E_ARRAY_END",
                           message = "unmatched ArrayEnd", span = sp, context = NONE})
             | JsonStream.ObjectStart => loop (BObj ([], JsonUtil.StrMap.empty, 0, NONE, sp) :: stack, roots)
             | JsonStream.ObjectKey k =>
                 (case stack of
                    BObj (ms, seen, seq, NONE, _) :: rest => loop (BObj (ms, seen, seq, SOME k, sp) :: rest, roots)
                  | _ => raise JsonPos.JsonError {
                           category = JsonPos.Syntax, code = "E_OBJECT_KEY",
                           message = "unexpected ObjectKey", span = sp, context = NONE})
             | JsonStream.ObjectEnd =>
                 (case stack of
                    BObj (ms, seen, _, NONE, _) :: rest =>
                      loop (pushVal (Object (finishObject (dupPolicy, ms, seen)), rest, roots))
                  | _ => raise JsonPos.JsonError {
                           category = JsonPos.Syntax, code = "E_OBJECT_END",
                           message = "unmatched ObjectEnd", span = sp, context = NONE}))
    in
      loop ([], [])
    end

  fun parseWith (cfg : JsonConfig.config) (s : string) : value =
    case collectStream (cfg, JsonStream.fromString cfg s) of
      [v] => v
    | _ => raise JsonPos.JsonError {
             category = JsonPos.Syntax, code = "E_ROOT",
             message = "expected a single root JSON value",
             span = {source = JsonConfig.sourceNameOf cfg,
                     startPos = JsonPos.start, endPos = JsonPos.start},
             context = NONE}

  fun parse s = parseWith JsonConfig.rfc8259 s

  fun parseBytes (cfg : JsonConfig.config) (bytes : Word8Vector.vector) : value =
    case collectStream (cfg, JsonStream.fromBytes cfg bytes) of
      [v] => v
    | _ => raise JsonPos.JsonError {
             category = JsonPos.Syntax, code = "E_ROOT",
             message = "expected a single root JSON value",
             span = {source = JsonConfig.sourceNameOf cfg,
                     startPos = JsonPos.start, endPos = JsonPos.start},
             context = NONE}

  fun parseFile (cfg : JsonConfig.config) (path : string) : value =
    let
      val cfg' =
        case JsonConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => JsonConfig.withSourceName (SOME path) cfg
      val bytes = JsonUtil.readFileBytesBounded (#maxInputBytes (JsonConfig.limitsOf cfg'), path)
    in
      parseBytes cfg' bytes
    end

  fun parseLines (cfg : JsonConfig.config) (s : string) : value list =
    collectStream (cfg, JsonStream.fromStringMode JsonStream.Ndjson cfg s)

  fun parseSeq (cfg : JsonConfig.config) (s : string) : value list =
    collectStream (cfg, JsonStream.fromStringMode JsonStream.Rfc7464Seq cfg s)

  val decode = parse

  (* ---- Encoding, RFC 8785 JCS, NDJSON, RFC 7464 & Pretty ---- *)

  fun encodeInternal (opts : JsonConfig.emit_config, latin1Fallback : bool) (v : value) : string =
    let
      val buf = CharBuf.new 64
      val escOpts = {canonical = #canonical opts, asciiOnly = #asciiOnly opts, latin1Fallback = latin1Fallback}
      val eol = #lineEnding opts
      val colon = if Option.isSome (#indent opts) then ": " else ":"
      val useTrailing = #trailingComma opts andalso not (#canonical opts)

      fun addIndent depth =
        case #indent opts of
          NONE => ()
        | SOME rawStep =>
            let
              val step = Int.max (0, rawStep)
              val total = if depth <= 0 then 0 else step * depth
              fun spaces k = if k <= 0 then () else (CharBuf.pushChar (buf, #" "); spaces (k - 1))
            in
              CharBuf.pushString (buf, eol);
              spaces total
            end

      fun emitNum raw =
        if #canonical opts then
          (case JsonUtil.canonicalizeNumber raw of
             SOME s => CharBuf.pushString (buf, s)
           | NONE =>
               raise JsonPos.JsonError {
                 category = JsonPos.Canonical,
                 code = "E_CANONICAL_NUMBER",
                 message = "cannot canonicalize non-finite or malformed number '" ^ raw ^ "'",
                 span = JsonPos.emptySpan,
                 context = NONE
               })
        else if JsonUtil.isValidRfcNumber raw then
          CharBuf.pushString (buf, raw)
        else
          raise JsonPos.JsonError {
            category = JsonPos.Serialization,
            code = "E_INVALID_NUMBER",
            message = "invalid RFC 8259 number '" ^ raw ^ "'",
            span = JsonPos.emptySpan,
            context = NONE
          }

      fun emit (depth, node) =
        case node of
          Null => CharBuf.pushString (buf, "null")
        | Bool true => CharBuf.pushString (buf, "true")
        | Bool false => CharBuf.pushString (buf, "false")
        | Number s => emitNum s
        | String s => CharBuf.pushString (buf, JsonUtil.escapeString escOpts s)
        | Array [] => CharBuf.pushString (buf, "[]")
        | Array xs =>
            let
              val () = CharBuf.pushChar (buf, #"[")
              fun go [] = ()
                | go [x] =
                    (addIndent (depth + 1);
                     emit (depth + 1, x);
                     if useTrailing then CharBuf.pushChar (buf, #",") else ())
                | go (x :: rest) =
                    (addIndent (depth + 1);
                     emit (depth + 1, x);
                     CharBuf.pushChar (buf, #",");
                     go rest)
              val () = go xs
              val () = addIndent depth
              val () = CharBuf.pushChar (buf, #"]")
            in () end
        | Object [] => CharBuf.pushString (buf, "{}")
        | Object ms =>
            let
              val ordered =
                if #canonical opts then
                  ListSort.sort (fn ((k1, _), (k2, _)) => JsonUtil.compareUtf16 (k1, k2)) ms
                else if #sortKeys opts then
                  ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) ms
                else ms
              val () = CharBuf.pushChar (buf, #"{")
              fun go [] = ()
                | go [(k, x)] =
                    (addIndent (depth + 1);
                     CharBuf.pushString (buf, JsonUtil.escapeString escOpts k);
                     CharBuf.pushString (buf, colon);
                     emit (depth + 1, x);
                     if useTrailing then CharBuf.pushChar (buf, #",") else ())
                | go ((k, x) :: rest) =
                    (addIndent (depth + 1);
                     CharBuf.pushString (buf, JsonUtil.escapeString escOpts k);
                     CharBuf.pushString (buf, colon);
                     emit (depth + 1, x);
                     CharBuf.pushChar (buf, #",");
                     go rest)
              val () = go ordered
              val () = addIndent depth
              val () = CharBuf.pushChar (buf, #"}")
            in () end
      val () = emit (0, v)
    in
      CharBuf.toString buf
    end

  fun encode v = encodeInternal (JsonConfig.compactEmit, true) v

  fun encodeIndented step v =
    let
      val opts : JsonConfig.emit_config = {
        indent = SOME step,
        width = 80,
        sortKeys = false,
        asciiOnly = false,
        canonical = false,
        trailingComma = false,
        lineEnding = "\n"
      }
    in
      encodeInternal (opts, true) v
    end

  fun encodeWith opts v = encodeInternal (opts, false) v

  fun encodeCanonical v = encodeInternal (JsonConfig.canonicalEmit, false) v

  fun encodeLines vs =
    let
      val buf = CharBuf.new 64
      val () = List.app (fn v =>
        (CharBuf.pushString (buf, encodeWith JsonConfig.compactEmit v);
         CharBuf.pushChar (buf, #"\n"))) vs
    in
      CharBuf.toString buf
    end

  fun encodeSeq vs =
    let
      val buf = CharBuf.new 64
      val () = List.app (fn v =>
        (CharBuf.pushChar (buf, #"\030");
         CharBuf.pushString (buf, encodeWith JsonConfig.compactEmit v);
         CharBuf.pushChar (buf, #"\n"))) vs
    in
      CharBuf.toString buf
    end

  fun writeFile opts path v =
    let
      val content = encodeWith opts v
      val text =
        if Option.isSome (#indent opts) then content ^ (#lineEnding opts)
        else content
    in
      JsonUtil.writeFileAtomic (path, text)
    end

  (* ---- lib/pretty syntax-annotated rendering ---- *)

  fun toDoc (opts : JsonConfig.emit_config) (v : value) : role Pretty.doc =
    let
      val escOpts = {canonical = #canonical opts, asciiOnly = #asciiOnly opts, latin1Fallback = false}
      val step = case #indent opts of SOME n => Int.max (0, n) | NONE => 0
      val compact = not (Option.isSome (#indent opts))
      fun tok r s = Pretty.annotate (r, Pretty.text s)
      fun punct s = tok PunctRole s
      fun sepJoin sep ds =
        let
          fun go ([], acc) = List.rev acc
            | go ([d], acc) = List.rev (d :: acc)
            | go (d :: rest, acc) = go (rest, sep :: d :: acc)
        in
          go (ds, [])
        end

      fun renderNum raw =
        if #canonical opts then
          (case JsonUtil.canonicalizeNumber raw of
             SOME s => tok NumberRole s
           | NONE =>
               raise JsonPos.JsonError {
                 category = JsonPos.Canonical,
                 code = "E_CANONICAL_NUMBER",
                 message = "cannot canonicalize non-finite or malformed number '" ^ raw ^ "'",
                 span = JsonPos.emptySpan,
                 context = NONE
               })
        else if JsonUtil.isValidRfcNumber raw then
          tok NumberRole raw
        else
          raise JsonPos.JsonError {
            category = JsonPos.Serialization,
            code = "E_INVALID_NUMBER",
            message = "invalid RFC 8259 number '" ^ raw ^ "'",
            span = JsonPos.emptySpan,
            context = NONE
          }

      fun go node =
        case node of
          Null => tok NullRole "null"
        | Bool true => tok BoolRole "true"
        | Bool false => tok BoolRole "false"
        | Number s => renderNum s
        | String s => tok StringRole (JsonUtil.escapeString escOpts s)
        | Array [] => punct "[]"
        | Array xs =>
            let val items = List.map go xs
            in
              if compact then
                Pretty.concat (punct "[" :: sepJoin (punct ",") items @ [punct "]"])
              else
                Pretty.group (Pretty.concat [
                  punct "[",
                  Pretty.nest step (Pretty.concat (Pretty.cut :: sepJoin (Pretty.concat [punct ",", Pretty.line]) items)),
                  Pretty.cut,
                  punct "]"
                ])
            end
        | Object [] => punct "{}"
        | Object ms =>
            let
              val ordered =
                if #canonical opts then
                  ListSort.sort (fn ((k1, _), (k2, _)) => JsonUtil.compareUtf16 (k1, k2)) ms
                else if #sortKeys opts then
                  ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) ms
                else ms
              fun memberDoc (k, x) =
                Pretty.concat [
                  tok KeyRole (JsonUtil.escapeString escOpts k),
                  punct (if compact then ":" else ": "),
                  go x
                ]
              val items = List.map memberDoc ordered
            in
              if compact then
                Pretty.concat (punct "{" :: sepJoin (punct ",") items @ [punct "}"])
              else
                Pretty.group (Pretty.concat [
                  punct "{",
                  Pretty.nest step (Pretty.concat (Pretty.cut :: sepJoin (Pretty.concat [punct ",", Pretty.line]) items)),
                  Pretty.cut,
                  punct "}"
                ])
            end
    in
      go v
    end

  fun prettyWith (opts : JsonConfig.emit_config) (width : int) (v : value) : string =
    Pretty.render width (toDoc opts v)

  fun pretty (width : int) (v : value) : string =
    prettyWith JsonConfig.prettyEmit width v

  (* ---- Integer helpers (100% preserved) ---- *)

  fun int i = Number (if i < 0 then "-" ^ Int.toString (~ i) else Int.toString i)
    handle Overflow => Number ("-" ^ String.extract (Int.toString i, 1, NONE))

  fun intInf n = Number
    (if IntInf.< (n, 0) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n)

  fun toIntInf (Number s) =
        let val digits = if String.isPrefix "-" s then String.extract (s, 1, NONE) else s
        in if digits <> "" andalso CharVector.all Ascii.isDigit digits
              andalso (size digits = 1 orelse String.sub (digits, 0) <> #"0")
           then IntInf.fromString s else NONE end
    | toIntInf _ = NONE

  fun toInt v =
        (Option.map IntInf.toInt (toIntInf v) handle Overflow => NONE)

  (* ---- Exact decimal semantic equality, ordering & typed accessors ---- *)

  val equalNumber = JsonUtil.equalNumber
  val compareNumber = JsonUtil.compareNumber

  fun tagRank Null = 0
    | tagRank (Bool _) = 1
    | tagRank (Number _) = 2
    | tagRank (String _) = 3
    | tagRank (Array _) = 4
    | tagRank (Object _) = 5

  fun compare (a : value, b : value) : order =
    case (a, b) of
      (Null, Null) => EQUAL
    | (Bool x, Bool y) =>
        if x = y then EQUAL else if y then LESS else GREATER
    | (Number x, Number y) => compareNumber (x, y)
    | (String x, String y) => String.compare (x, y)
    | (Array xs, Array ys) => compareList (xs, ys)
    | (Object ms1, Object ms2) =>
        let
          fun cmpPair ((k1, v1), (k2, v2)) =
            case String.compare (k1, k2) of
              EQUAL => compare (v1, v2)
            | ord => ord
          val s1 = ListSort.sort cmpPair ms1
          val s2 = ListSort.sort cmpPair ms2
          fun go ([], []) = EQUAL
            | go ([], _) = LESS
            | go (_, []) = GREATER
            | go (p1 :: r1, p2 :: r2) =
                (case cmpPair (p1, p2) of
                   EQUAL => go (r1, r2)
                 | ord => ord)
        in
          go (s1, s2)
        end
    | _ => Int.compare (tagRank a, tagRank b)

  and compareList ([], []) = EQUAL
    | compareList ([], _) = LESS
    | compareList (_, []) = GREATER
    | compareList (x :: xs, y :: ys) =
        case compare (x, y) of
          EQUAL => compareList (xs, ys)
        | ord => ord

  fun equal (a : value, b : value) : bool =
    case (a, b) of
      (Null, Null) => true
    | (Bool x, Bool y) => x = y
    | (Number x, Number y) => equalNumber (x, y)
    | (String x, String y) => x = y
    | (Array xs, Array ys) => equalList (xs, ys)
    | (Object ms1, Object ms2) =>
        List.length ms1 = List.length ms2 andalso
        let
          fun cmpPair ((k1, v1), (k2, v2)) =
            case String.compare (k1, k2) of
              EQUAL => compare (v1, v2)
            | ord => ord
          val s1 = ListSort.sort cmpPair ms1
          val s2 = ListSort.sort cmpPair ms2
          fun go ([], []) = true
            | go ((k1, v1) :: r1, (k2, v2) :: r2) =
                k1 = k2 andalso equal (v1, v2) andalso go (r1, r2)
            | go _ = false
        in
          go (s1, s2)
        end
    | _ => false

  and equalList ([], []) = true
    | equalList (x :: xs, y :: ys) = equal (x, y) andalso equalList (xs, ys)
    | equalList _ = false

  fun member (name, Object ms) = Option.map #2 (List.find (fn (k, _) => k = name) ms)
    | member _ = NONE

  fun isNull Null = true
    | isNull _ = false

  fun toBool (Bool b) = SOME b
    | toBool _ = NONE

  fun toReal (Number s) = JsonUtil.parseJsonReal s
    | toReal _ = NONE

  fun toStringVal (String s) = SOME s
    | toStringVal _ = NONE

  fun toArray (Array xs) = SOME xs
    | toArray _ = NONE

  fun toObject (Object ms) = SOME ms
    | toObject _ = NONE

  val getField = member

  fun getIndex (i, Array xs) =
        if i < 0 then NONE
        else
          let
            fun go (_, []) = NONE
              | go (0, x :: _) = SOME x
              | go (n, _ :: rest) = go (n - 1, rest)
          in go (i, xs) end
    | getIndex _ = NONE

  fun getIn ([], v) = SOME v
    | getIn (k :: ks, v) =
        (case getField (k, v) of
           SOME v' => getIn (ks, v')
         | NONE => NONE)

  fun keys (Object ms) = List.map #1 ms
    | keys _ = []
end
