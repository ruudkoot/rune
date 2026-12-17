(* High-level YAML 1.2.2 / 1.1 data values, schema & merge resolution,
   encoding, Pretty layout, and JSON interop (docs/plans/lib/yaml.md, M4/M5). *)

(* Implements: YAML *)
structure Yaml :> YAML =
struct
  datatype timestamp =
      Date of CivilDate.t
    | PlainDateTime of DateTime.plain
    | ZonedDateTime of {instant : DateTime.instant, offsetSec : int}

  datatype value =
      Null
    | Bool of bool
    | Int of IntInf.int
    | Float of real
    | String of string
    | Bytes of Word8Vector.vector
    | Timestamp of timestamp
    | Seq of value list
    | Map of (value * value) list

  datatype role =
      KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | NullRole
    | TagRole
    | AnchorRole
    | AliasRole
    | CommentRole
    | PunctRole
    | DirectiveRole

  fun yamlError (sp, cat, code, msg) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  (* ---- Deterministic total ordering and equality ---- *)

  fun compareBytes (a : Word8Vector.vector, b : Word8Vector.vector) : order =
    let
      val na = Word8Vector.length a
      val nb = Word8Vector.length b
      val lim = Int.min (na, nb)
      fun loop i =
        if i >= lim then Int.compare (na, nb)
        else
          case Word8.compare (Word8Vector.sub (a, i), Word8Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun compareTimestamp (a : timestamp, b : timestamp) : order =
    case (a, b) of
      (Date d1, Date d2) => CivilDate.compare (d1, d2)
    | (Date _, _) => LESS
    | (_, Date _) => GREATER
    | (PlainDateTime p1, PlainDateTime p2) => DateTime.comparePlain (p1, p2)
    | (PlainDateTime _, _) => LESS
    | (_, PlainDateTime _) => GREATER
    | (ZonedDateTime z1, ZonedDateTime z2) =>
        (case DateTime.compareInstant (#instant z1, #instant z2) of
           EQUAL => Int.compare (#offsetSec z1, #offsetSec z2)
         | ord => ord)

  fun compareFloat (x : real, y : real) : order =
    case (Real.isNan x, Real.isNan y) of
      (true, true) => EQUAL
    | (true, false) => GREATER
    | (false, true) => LESS
    | (false, false) =>
        if Real.< (x, y) then LESS
        else if Real.> (x, y) then GREATER
        else EQUAL

  fun rank v =
    case v of
      Null => 0
    | Bool _ => 1
    | Int _ => 2
    | Float _ => 3
    | String _ => 4
    | Bytes _ => 5
    | Timestamp _ => 6
    | Seq _ => 7
    | Map _ => 8

  fun compare (a : value, b : value) : order =
    case (a, b) of
      (Null, Null) => EQUAL
    | (Bool x, Bool y) =>
        if x = y then EQUAL else if not x then LESS else GREATER
    | (Int x, Int y) => IntInf.compare (x, y)
    | (Float x, Float y) => compareFloat (x, y)
    | (String x, String y) => String.compare (x, y)
    | (Bytes x, Bytes y) => compareBytes (x, y)
    | (Timestamp x, Timestamp y) => compareTimestamp (x, y)
    | (Seq xs, Seq ys) => compareList (xs, ys)
    | (Map xs, Map ys) => comparePairs (xs, ys)
    | _ => Int.compare (rank a, rank b)

  and compareList ([], []) = EQUAL
    | compareList ([], _ :: _) = LESS
    | compareList (_ :: _, []) = GREATER
    | compareList (x :: xs, y :: ys) =
        case compare (x, y) of
          EQUAL => compareList (xs, ys)
        | ord => ord

  and comparePairs ([], []) = EQUAL
    | comparePairs ([], _ :: _) = LESS
    | comparePairs (_ :: _, []) = GREATER
    | comparePairs ((k1, v1) :: xs, (k2, v2) :: ys) =
        case compare (k1, k2) of
          EQUAL =>
            (case compare (v1, v2) of
               EQUAL => comparePairs (xs, ys)
             | ord => ord)
        | ord => ord

  fun equal (a : value, b : value) : bool = compare (a, b) = EQUAL

  (* ---- Bounded node-graph resolution into Yaml.value ---- *)

  fun fromNode (cfg : YamlConfig.config) (doc : YamlNode.document) : value =
    let
      val schema = YamlConfig.schemaOf cfg
      val dupPolicy = YamlConfig.duplicateKeysOf cfg
      val mergeKeys = YamlConfig.mergeKeysOf cfg
      val resolveAliases = YamlConfig.resolveAliasesOf cfg
      val lim = YamlConfig.limitsOf cfg
      val maxDepth = #maxDepth lim
      val maxAliases = #maxAliasExpansions lim
      val maxNodes = #maxExpandedNodes lim
      val maxBytes = #maxExpandedBytes lim

      val aliasCount = ref 0
      val nodeCount = ref 0
      val byteCount = ref 0
      val anchors : YamlNode.node StringTable.table = StringTable.create 16

      fun bumpNode (sp, bytes) =
        let
          val nc = !nodeCount + 1
          val bc = !byteCount + bytes
          val () = nodeCount := nc
          val () = byteCount := bc
          val () =
            case maxNodes of
              SOME cap =>
                if nc > cap then
                  yamlError (sp, YamlPos.Limit, "L007",
                             "expanded node count exceeds maxExpandedNodes (" ^ Int.toString cap ^ ")")
                else ()
            | NONE => ()
          val () =
            case maxBytes of
              SOME cap =>
                if bc > cap then
                  yamlError (sp, YamlPos.Limit, "L008",
                             "expanded bytes exceed maxExpandedBytes (" ^ Int.toString cap ^ ")")
                else ()
            | NONE => ()
        in
          ()
        end

      fun checkDepth (sp, depth) =
        case maxDepth of
          SOME cap =>
            if depth > cap then
              yamlError (sp, YamlPos.Limit, "L004",
                         "expansion depth exceeds maxDepth (" ^ Int.toString cap ^ ")")
            else ()
        | NONE => ()

      fun convertScalar (sc : YamlNode.scalar_data) : YamlSchema.tag_kind * value =
        let
          val (tk, rs) =
            YamlSchema.resolveScalar schema {
              tag = #tag sc,
              style = #style sc,
              value = #value sc
            }
            handle YamlPos.YamlError {category, code, message, context, ...} =>
              raise YamlPos.YamlError {
                category = category, code = code, message = message,
                span = #span sc, context = context
              }
        in
          case rs of
            YamlSchema.ResolvedNull => (bumpNode (#span sc, 0); (tk, Null))
          | YamlSchema.ResolvedBool b => (bumpNode (#span sc, 1); (tk, Bool b))
          | YamlSchema.ResolvedInt i => (bumpNode (#span sc, 8); (tk, Int i))
          | YamlSchema.ResolvedFloat f => (bumpNode (#span sc, 8); (tk, Float f))
          | YamlSchema.ResolvedStr s => (bumpNode (#span sc, String.size s); (tk, String s))
          | YamlSchema.ResolvedBytes b => (bumpNode (#span sc, Word8Vector.length b); (tk, Bytes b))
          | YamlSchema.ResolvedDate d => (bumpNode (#span sc, 16); (tk, Timestamp (Date d)))
          | YamlSchema.ResolvedPlainDateTime p => (bumpNode (#span sc, 16); (tk, Timestamp (PlainDateTime p)))
          | YamlSchema.ResolvedZonedDateTime z => (bumpNode (#span sc, 24); (tk, Timestamp (ZonedDateTime z)))
          | YamlSchema.ResolvedMerge => (bumpNode (#span sc, 2); (tk, String "<<"))
        end

      fun isMergeKeyNode (kNode : YamlNode.node) : bool =
        if not mergeKeys then false
        else
          case kNode of
            YamlNode.Scalar {tag = NONE, style = YamlSchema.Plain, value = "<<", ...} => true
          | YamlNode.Scalar {tag = SOME tg, value = "<<", ...} =>
              YamlSchema.classifyTag tg = YamlSchema.MergeTag
          | _ => false

      fun insertEntry (sp : YamlPos.span, k : value, v : value, acc : (value * value) list)
          : (value * value) list =
        let
          fun hasKey [] = false
            | hasKey ((ek, _) :: rest) = equal (ek, k) orelse hasKey rest
          fun replace [] = [(k, v)]
            | replace ((ek, ev) :: rest) =
                if equal (ek, k) then (k, v) :: rest
                else (ek, ev) :: replace rest
        in
          if hasKey acc then
            case dupPolicy of
              YamlConfig.RejectDuplicate =>
                yamlError (sp, YamlPos.DuplicateKey, "K001", "duplicate mapping key")
            | YamlConfig.KeepLast => replace acc
            | YamlConfig.KeepFirst => acc
            | YamlConfig.PreserveAll => acc @ [(k, v)]
          else
            acc @ [(k, v)]
        end

      fun insertMergedEntry (k : value, v : value, acc : (value * value) list)
          : (value * value) list =
        if List.exists (fn (ek, _) => equal (ek, k)) acc then acc
        else acc @ [(k, v)]

      fun eval (depth : int, active : string list, n : YamlNode.node) : value =
        let
          val sp = YamlNode.spanOf n
          val () = checkDepth (sp, depth)
          val () =
            case YamlNode.anchorOf n of
              SOME name => StringTable.insert (anchors, name, n)
            | NONE => ()
          val active' =
            case YamlNode.anchorOf n of
              SOME name => name :: active
            | NONE => active
        in
          case n of
            YamlNode.Alias {name, span} =>
              if not resolveAliases then
                (bumpNode (span, String.size name); String ("*" ^ name))
              else if List.exists (fn a => a = name) active then
                yamlError (span, YamlPos.CyclicAlias, "A003", "cyclic alias reference '*" ^ name ^ "'")
              else
                (case StringTable.find (anchors, name) of
                   NONE => yamlError (span, YamlPos.Alias, "A004", "undefined alias '*" ^ name ^ "'")
                 | SOME target =>
                     let
                       val ac = !aliasCount + 1
                       val () = aliasCount := ac
                       val () =
                         case maxAliases of
                           SOME cap =>
                             if ac > cap then
                               yamlError (span, YamlPos.Limit, "L009",
                                          "alias expansions exceed maxAliasExpansions (" ^ Int.toString cap ^ ")")
                             else ()
                         | NONE => ()
                     in
                       eval (depth + 1, name :: active, target)
                     end)

          | YamlNode.Scalar sc => #2 (convertScalar sc)

          | YamlNode.Seq {tag, items, span, ...} =>
              let
                val () = bumpNode (span, 0)
                val vals = List.map (fn item => eval (depth + 1, active', item)) items
                val () =
                  case tag of
                    SOME tg =>
                      (case YamlSchema.classifyTag tg of
                         YamlSchema.OmapTag =>
                           let
                             val seen = ref ([] : value list)
                             fun checkItem v =
                               case v of
                                 Map [(k, _)] =>
                                   if List.exists (fn sk => equal (sk, k)) (!seen) then
                                     yamlError (span, YamlPos.DuplicateKey, "S009", "duplicate key in !!omap")
                                   else seen := k :: !seen
                               | _ => yamlError (span, YamlPos.Schema, "S010", "!!omap entry must be a single-entry mapping")
                           in List.app checkItem vals end
                       | YamlSchema.PairsTag =>
                           List.app (fn v =>
                             case v of
                               Map [(_ , _)] => ()
                             | _ => yamlError (span, YamlPos.Schema, "S011", "!!pairs entry must be a single-entry mapping")) vals
                       | _ => ())
                  | NONE => ()
              in
                Seq vals
              end

          | YamlNode.Map {tag, entries, span, ...} =>
              let
                val () = bumpNode (span, 0)
                val explicitRef = ref ([] : (value * value) list)
                val mergedSourcesRev = ref ([] : (value * value) list list)

                fun processEntry ({key, value = vNode} : YamlNode.map_entry) =
                  if isMergeKeyNode key then
                    let val mv = eval (depth + 1, active', vNode) in
                      case mv of
                        Map kvs => mergedSourcesRev := kvs :: !mergedSourcesRev
                      | Seq maps =>
                          List.app (fn item =>
                            case item of
                              Map kvs => mergedSourcesRev := kvs :: !mergedSourcesRev
                            | _ => yamlError (YamlNode.spanOf vNode, YamlPos.Schema, "S012",
                                              "merge key '<<' sequence element must be a mapping")) maps
                      | _ => yamlError (YamlNode.spanOf vNode, YamlPos.Schema, "S012",
                                        "merge key '<<' value must be a mapping or sequence of mappings")
                    end
                  else
                    let
                      val kv = eval (depth + 1, active', key)
                      val vv = eval (depth + 1, active', vNode)
                    in
                      explicitRef := insertEntry (YamlNode.spanOf key, kv, vv, !explicitRef)
                    end

                val () = List.app processEntry entries
                val combined =
                  List.foldl
                    (fn (kvs, acc) =>
                      List.foldl (fn ((mk, mv), a) => insertMergedEntry (mk, mv, a)) acc kvs)
                    (!explicitRef)
                    (List.rev (!mergedSourcesRev))
                val () =
                  case tag of
                    SOME tg =>
                      if YamlSchema.classifyTag tg = YamlSchema.SetTag then
                        List.app (fn (_, v) =>
                          case v of
                            Null => ()
                          | _ => yamlError (span, YamlPos.Schema, "S013", "!!set values must be null")) combined
                      else ()
                  | NONE => ()
              in
                Map combined
              end
        end
    in
      eval (0, [], #root doc)
    end

  fun parseAllWith cfg s =
    List.map (fromNode cfg) (#documents (YamlNode.parseStreamWith cfg s))

  fun parseAll s = parseAllWith YamlConfig.default s

  fun parseWith cfg s = fromNode cfg (YamlNode.parseWith cfg s)
  fun parse s = parseWith YamlConfig.default s

  fun parseAllBytes cfg bytes =
    List.map (fromNode cfg) (#documents (YamlNode.parseBytes cfg bytes))

  fun parseBytes cfg bytes =
    case #documents (YamlNode.parseBytes cfg bytes) of
      [d] => fromNode cfg d
    | [] => Null
    | _ :: second :: _ =>
        yamlError (#span second, YamlPos.Syntax, "N006",
                   "expected a single YAML document, found multiple documents")

  fun parseAllFile cfg path =
    List.map (fromNode cfg) (#documents (YamlNode.parseFile cfg path))

  fun parseFile cfg path =
    case #documents (YamlNode.parseFile cfg path) of
      [d] => fromNode cfg d
    | [] => Null
    | _ :: second :: _ =>
        yamlError (#span second, YamlPos.Syntax, "N006",
                   "expected a single YAML document, found multiple documents")

  (* ---- Converting Yaml.value to styled YamlNode.node ---- *)

  fun scalarNode (tag : string option, value : string, style : YamlSchema.scalar_style,
                  plainImp : bool, quotedImp : bool) : YamlNode.node =
    YamlNode.Scalar {
      anchor = NONE, tag = tag, value = value, style = style,
      chomp = YamlSchema.Clip, plainImplicit = plainImp,
      quotedImplicit = quotedImp, span = YamlPos.emptySpan
    }

  fun toNodeWith (opts : YamlConfig.emit_config) (v : value) : YamlNode.node =
    let
      val safe11 = #safeForYaml11 opts
      fun conv v =
        case v of
          Null => scalarNode (NONE, "null", YamlSchema.Plain, true, false)
        | Bool b => scalarNode (NONE, if b then "true" else "false", YamlSchema.Plain, true, false)
        | Int i => scalarNode (NONE, YamlInternal.formatIntInf i, YamlSchema.Plain, true, false)
        | Float x => scalarNode (NONE, YamlInternal.formatFloat x, YamlSchema.Plain, true, false)
        | String s =>
            let
              val hasNl = CharVector.exists (fn c => c = #"\n") s
              val style =
                if not (YamlSchema.needsQuoting YamlSchema.core {inFlow = false, safeForYaml11 = safe11, value = s}) then
                  YamlSchema.Plain
                else if hasNl andalso YamlEmitter.canLiteralBlock s then
                  YamlSchema.Literal
                else if (not hasNl) andalso YamlEmitter.canSingleQuote s
                        andalso not (CharVector.exists (fn c => c = #"'") s) then
                  YamlSchema.SingleQuoted
                else
                  YamlSchema.DoubleQuoted
            in
              scalarNode (NONE, s, style, style = YamlSchema.Plain, style <> YamlSchema.Plain)
            end
        | Bytes b =>
            scalarNode (SOME YamlSchema.binaryTagUri, Base64.encode b, YamlSchema.Plain, false, false)
        | Timestamp ts =>
            let
              val rs =
                case ts of
                  Date d => YamlSchema.ResolvedDate d
                | PlainDateTime p => YamlSchema.ResolvedPlainDateTime p
                | ZonedDateTime z => YamlSchema.ResolvedZonedDateTime z
            in
              scalarNode (SOME YamlSchema.timestampTagUri, YamlSchema.formatTimestamp rs,
                          YamlSchema.Plain, false, false)
            end
        | Seq xs =>
            YamlNode.Seq {
              anchor = NONE, tag = NONE,
              style = if null xs then YamlSchema.Flow else YamlSchema.Block,
              items = List.map conv xs,
              span = YamlPos.emptySpan
            }
        | Map kvs =>
            let
              val ordered =
                if #sortKeys opts then
                  ListSort.sort (fn ((k1, _), (k2, _)) => compare (k1, k2)) kvs
                else kvs
            in
              YamlNode.Map {
                anchor = NONE, tag = NONE,
                style = if null ordered then YamlSchema.Flow else YamlSchema.Block,
                entries = List.map (fn (k, vv) => {key = conv k, value = conv vv}) ordered,
                span = YamlPos.emptySpan
              }
            end
    in
      conv v
    end

  fun toNode v = toNodeWith YamlConfig.defaultEmit v

  fun mkDoc (opts : YamlConfig.emit_config, v : value) : YamlNode.document = {
    version = NONE,
    tags = [],
    explicitStart = #explicitStart opts,
    explicitEnd = #explicitEnd opts,
    root = toNodeWith opts v,
    span = YamlPos.emptySpan
  }

  fun encodeWith opts v =
    YamlNode.encode opts {encoding = #encoding opts, documents = [mkDoc (opts, v)]}

  fun encode v = encodeWith YamlConfig.defaultEmit v

  fun encodeAllWith opts vs =
    YamlNode.encode opts {
      encoding = #encoding opts,
      documents = List.map (fn v => mkDoc (opts, v)) vs
    }

  fun encodeAll vs = encodeAllWith YamlConfig.defaultEmit vs

  fun writeFile opts path v =
    let
      val text = encodeWith opts v
      val bytes = Encoding.encodeString (#encoding opts, text)
    in
      YamlInternal.atomicWriteBytes (path, bytes)
    end

  fun writeAllFile opts path vs =
    let
      val text = encodeAllWith opts vs
      val bytes = Encoding.encodeString (#encoding opts, text)
    in
      YamlInternal.atomicWriteBytes (path, bytes)
    end

  (* ---- lib/pretty syntax-annotated layout ---- *)

  fun toDoc (opts : YamlConfig.emit_config) (v : value) : role Pretty.doc =
    let
      val ind = Int.max (1, #indent opts)
      val safe11 = #safeForYaml11 opts
      fun ann r s = Pretty.annotate (r, Pretty.text s)
      fun fmtStr (inFlow, s) =
        if not (YamlSchema.needsQuoting YamlSchema.core {inFlow = inFlow, safeForYaml11 = safe11, value = s}) then s
        else if (not (CharVector.exists (fn c => c = #"\n" orelse c = #"'") s))
                andalso YamlEmitter.canSingleQuote s then
          YamlEmitter.formatSingleQuoted s
        else
          YamlEmitter.formatDoubleQuoted s

      fun renderVal (inKey : bool) (val0 : value) : role Pretty.doc =
        case val0 of
          Null => ann NullRole "null"
        | Bool b => ann BoolRole (if b then "true" else "false")
        | Int i => ann NumberRole (YamlInternal.formatIntInf i)
        | Float x => ann NumberRole (YamlInternal.formatFloat x)
        | String s => ann (if inKey then KeyRole else StringRole) (fmtStr (false, s))
        | Bytes b =>
            Pretty.concat [ann TagRole "!!binary", Pretty.text " ", ann StringRole (Base64.encode b)]
        | Timestamp ts =>
            let
              val rs =
                case ts of
                  Date d => YamlSchema.ResolvedDate d
                | PlainDateTime p => YamlSchema.ResolvedPlainDateTime p
                | ZonedDateTime z => YamlSchema.ResolvedZonedDateTime z
            in
              Pretty.concat [ann TagRole "!!timestamp", Pretty.text " ", ann StringRole (YamlSchema.formatTimestamp rs)]
            end
        | Seq [] => ann PunctRole "[]"
        | Seq xs =>
            let
              fun renderItem x =
                case x of
                  Seq (_ :: _) =>
                    Pretty.concat [ann PunctRole "-", Pretty.nest ind (Pretty.concat [Pretty.hardline, renderVal false x])]
                | Map (_ :: _) =>
                    Pretty.concat [ann PunctRole "-", Pretty.nest ind (Pretty.concat [Pretty.hardline, renderVal false x])]
                | _ =>
                    Pretty.concat [ann PunctRole "-", Pretty.text " ", renderVal false x]
              fun join [] = []
                | join [d] = [d]
                | join (d :: ds) = d :: Pretty.hardline :: join ds
            in
              Pretty.concat (join (List.map renderItem xs))
            end
        | Map [] => ann PunctRole "{}"
        | Map kvs =>
            let
              val ordered =
                if #sortKeys opts then
                  ListSort.sort (fn ((k1, _), (k2, _)) => compare (k1, k2)) kvs
                else kvs
              fun isComplex k = case k of Seq _ => true | Map _ => true | _ => false
              fun renderEntry (k, vv) =
                let
                  val kDoc =
                    if isComplex k then
                      Pretty.concat [ann PunctRole "? ", renderVal true k, Pretty.hardline, ann PunctRole ":"]
                    else
                      Pretty.concat [renderVal true k, ann PunctRole ":"]
                in
                  case vv of
                    Seq (_ :: _) =>
                      Pretty.concat [kDoc, Pretty.nest ind (Pretty.concat [Pretty.hardline, renderVal false vv])]
                  | Map (_ :: _) =>
                      Pretty.concat [kDoc, Pretty.nest ind (Pretty.concat [Pretty.hardline, renderVal false vv])]
                  | _ =>
                      Pretty.concat [kDoc, Pretty.text " ", renderVal false vv]
                end
              fun join [] = []
                | join [d] = [d]
                | join (d :: ds) = d :: Pretty.hardline :: join ds
            in
              Pretty.concat (join (List.map renderEntry ordered))
            end
    in
      renderVal false v
    end

  fun prettyWith opts width v = Pretty.render width (toDoc opts v)
  fun pretty width v = prettyWith YamlConfig.defaultEmit width v

  (* ---- JSON (RFC 8259) interoperability ---- *)

  fun fromJson (j : Json.value) : value =
    case j of
      Json.Null => Null
    | Json.Bool b => Bool b
    | Json.String s => String s
    | Json.Array xs => Seq (List.map fromJson xs)
    | Json.Object kvs => Map (List.map (fn (k, v) => (String k, fromJson v)) kvs)
    | Json.Number s =>
        if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s then
          (case Real.fromString s of
             SOME x => Float x
           | NONE => yamlError (YamlPos.emptySpan, YamlPos.Schema, "J001", "invalid JSON float: " ^ s))
        else
          let
            val smlInt =
              if String.size s > 0 andalso String.sub (s, 0) = #"-" then
                "~" ^ String.extract (s, 1, NONE)
              else s
          in
            case IntInf.fromString smlInt of
              SOME i => Int i
            | NONE => yamlError (YamlPos.emptySpan, YamlPos.Schema, "J002", "invalid JSON int: " ^ s)
          end

  fun toJsonInternal (strict : bool) (v : value) : Json.value =
    let
      fun stringifyKey k =
        case k of
          String s => s
        | _ =>
            if strict then
              yamlError (YamlPos.emptySpan, YamlPos.Serialization, "J003",
                         "non-string mapping key has no strict JSON representation")
            else
              case k of
                Null => "null"
              | Bool b => if b then "true" else "false"
              | Int i => YamlInternal.formatIntInf i
              | Float x => YamlInternal.formatFloat x
              | _ => Ascii.trim (encode k)
      fun conv v =
        case v of
          Null => Json.Null
        | Bool b => Json.Bool b
        | Int i => Json.Number (YamlInternal.formatIntInf i)
        | Float x =>
            if Real.isFinite x then
              Json.Number (YamlInternal.formatFloat x)
            else if strict then
              yamlError (YamlPos.emptySpan, YamlPos.Serialization, "J004",
                         "non-finite float has no strict JSON representation")
            else Json.Null
        | String s => Json.String s
        | Bytes b =>
            if strict then
              yamlError (YamlPos.emptySpan, YamlPos.Serialization, "J005",
                         "!!binary value has no strict JSON representation")
            else Json.String (Base64.encode b)
        | Timestamp ts =>
            if strict then
              yamlError (YamlPos.emptySpan, YamlPos.Serialization, "J006",
                         "!!timestamp value has no strict JSON representation")
            else
              let
                val rs =
                  case ts of
                    Date d => YamlSchema.ResolvedDate d
                  | PlainDateTime p => YamlSchema.ResolvedPlainDateTime p
                  | ZonedDateTime z => YamlSchema.ResolvedZonedDateTime z
              in
                Json.String (YamlSchema.formatTimestamp rs)
              end
        | Seq xs => Json.Array (List.map conv xs)
        | Map kvs => Json.Object (List.map (fn (k, vv) => (stringifyKey k, conv vv)) kvs)
    in
      conv v
    end

  fun toJson v = toJsonInternal false v
  fun toJsonStrict v = toJsonInternal true v

  (* ---- Typed accessors ---- *)

  fun isNull Null = true
    | isNull _ = false

  fun toBool (Bool b) = SOME b
    | toBool _ = NONE

  fun toInt (Int i) = (SOME (IntInf.toInt i) handle Overflow => NONE)
    | toInt _ = NONE

  fun toIntInf (Int i) = SOME i
    | toIntInf _ = NONE

  fun toReal (Float x) = SOME x
    | toReal (Int i) = SOME (Real.fromLargeInt i)
    | toReal _ = NONE

  fun toStringVal (String s) = SOME s
    | toStringVal _ = NONE

  fun toBytes (Bytes b) = SOME b
    | toBytes _ = NONE

  fun toTimestamp (Timestamp t) = SOME t
    | toTimestamp _ = NONE

  fun toSeq (Seq xs) = SOME xs
    | toSeq _ = NONE

  fun toMap (Map kvs) = SOME kvs
    | toMap _ = NONE

  fun getKey (k, Map kvs) =
        (case List.find (fn (ek, _) => equal (ek, k)) kvs of
           SOME (_, v) => SOME v
         | NONE => NONE)
    | getKey _ = NONE

  fun getField (k, v) = getKey (String k, v)

  fun getIndex (i, Seq xs) =
        if i < 0 then NONE
        else
          let
            fun nth (0, y :: _) = SOME y
              | nth (k, _ :: ys) = nth (k - 1, ys)
              | nth (_, []) = NONE
          in nth (i, xs) end
    | getIndex _ = NONE

  fun getIn ([], v) = SOME v
    | getIn (k :: ks, v) =
        (case getField (k, v) of
           SOME next => getIn (ks, next)
         | NONE => NONE)

  fun keys (Map kvs) = List.map #1 kvs
    | keys _ = []
end
