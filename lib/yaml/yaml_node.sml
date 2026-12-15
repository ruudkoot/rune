(* Cycle-safe YAML 1.2.2 Representation Graph (docs/plans/lib/yaml.md, M4). *)

(* Implements: YAML_NODE *)
structure YamlNode :> YAML_NODE =
struct
  type scalar_data = {
    anchor : string option,
    tag : string option,
    value : string,
    style : YamlSchema.scalar_style,
    chomp : YamlSchema.chomp,
    plainImplicit : bool,
    quotedImplicit : bool,
    span : YamlPos.span
  }

  type 'node map_entry_data = {
    key : 'node,
    value : 'node
  }

  type 'node seq_data = {
    anchor : string option,
    tag : string option,
    style : YamlSchema.collection_style,
    items : 'node list,
    span : YamlPos.span
  }

  type 'node map_data = {
    anchor : string option,
    tag : string option,
    style : YamlSchema.collection_style,
    entries : 'node map_entry_data list,
    span : YamlPos.span
  }

  datatype node =
      Scalar of scalar_data
    | Seq of node seq_data
    | Map of node map_data
    | Alias of {name : string, span : YamlPos.span}

  type map_entry = node map_entry_data
  type seq_node = node seq_data
  type map_node = node map_data

  type document = {
    version : YamlStream.version option,
    tags : YamlStream.tag_directive list,
    explicitStart : bool,
    explicitEnd : bool,
    root : node,
    span : YamlPos.span
  }

  type stream = {
    encoding : Encoding.scheme,
    documents : document list
  }

  fun nodeError (sp : YamlPos.span, cat : YamlPos.error_category, code : string, msg : string) =
    raise YamlPos.YamlError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun fromEvents (rawEvs : (YamlStream.event * YamlPos.span) list) : stream =
    let
      val evs = List.filter (fn (YamlStream.Comment _, _) => false | _ => true) rawEvs

      fun composeNode (xs : (YamlStream.event * YamlPos.span) list) : node * (YamlStream.event * YamlPos.span) list =
        case xs of
          [] => nodeError (YamlPos.emptySpan, YamlPos.Syntax, "N001", "unexpected end of event stream inside node")
        | (YamlStream.Alias name, sp) :: rest =>
            (Alias {name = name, span = sp}, rest)
        | (YamlStream.Scalar {anchor, tag, value, style, chomp, plainImplicit, quotedImplicit}, sp) :: rest =>
            (Scalar {
               anchor = anchor, tag = tag, value = value, style = style,
               chomp = chomp, plainImplicit = plainImplicit,
               quotedImplicit = quotedImplicit, span = sp
             }, rest)
        | (YamlStream.SequenceStart {anchor, tag, style, ...}, startSp) :: rest =>
            let
              fun loop (ys, acc) =
                case ys of
                  (YamlStream.SequenceEnd, endSp) :: zs =>
                    (Seq {
                       anchor = anchor, tag = tag, style = style,
                       items = List.rev acc,
                       span = {source = #source startSp, startPos = #startPos startSp, endPos = #endPos endSp}
                     }, zs)
                | _ =>
                    let val (item, zs) = composeNode ys in
                      loop (zs, item :: acc)
                    end
            in
              loop (rest, [])
            end
        | (YamlStream.MappingStart {anchor, tag, style, ...}, startSp) :: rest =>
            let
              fun loop (ys, acc) =
                case ys of
                  (YamlStream.MappingEnd, endSp) :: zs =>
                    (Map {
                       anchor = anchor, tag = tag, style = style,
                       entries = List.rev acc,
                       span = {source = #source startSp, startPos = #startPos startSp, endPos = #endPos endSp}
                     }, zs)
                | _ =>
                    let
                      val (k, zs1) = composeNode ys
                      val (v, zs2) = composeNode zs1
                    in
                      loop (zs2, {key = k, value = v} :: acc)
                    end
            in
              loop (rest, [])
            end
        | (_, sp) :: _ =>
            nodeError (sp, YamlPos.Syntax, "N002", "unexpected event while composing YAML node")

      fun composeDocs (xs, acc) =
        case xs of
          [] => List.rev acc
        | (YamlStream.StreamEnd, _) :: _ => List.rev acc
        | (YamlStream.DocumentStart {version, tags, implicit}, startSp) :: rest =>
            let
              val (root, rest1) = composeNode rest
              val (explicitEnd, endSp, rest2) =
                case rest1 of
                  (YamlStream.DocumentEnd {implicit = endImp}, esp) :: zs => (not endImp, esp, zs)
                | _ => nodeError (startSp, YamlPos.Syntax, "N003", "missing DocumentEnd event")
              val doc : document = {
                version = version,
                tags = tags,
                explicitStart = not implicit,
                explicitEnd = explicitEnd,
                root = root,
                span = {source = #source startSp, startPos = #startPos startSp, endPos = #endPos endSp}
              }
            in
              composeDocs (rest2, doc :: acc)
            end
        | (_, sp) :: _ =>
            nodeError (sp, YamlPos.Syntax, "N004", "expected DocumentStart or StreamEnd")
    in
      case evs of
        (YamlStream.StreamStart {encoding}, _) :: rest =>
          {encoding = encoding, documents = composeDocs (rest, [])}
      | [] => {encoding = Encoding.Utf8, documents = []}
      | (_, sp) :: _ => nodeError (sp, YamlPos.Syntax, "N005", "expected StreamStart")
    end

  fun toEvents ({encoding, documents} : stream) : YamlStream.event list =
    let
      val acc = ref ([YamlStream.StreamStart {encoding = encoding}] : YamlStream.event list)
      fun emit ev = acc := ev :: !acc
      fun emitNode n =
        case n of
          Alias {name, ...} => emit (YamlStream.Alias name)
        | Scalar {anchor, tag, value, style, chomp, plainImplicit, quotedImplicit, ...} =>
            emit (YamlStream.Scalar {
              anchor = anchor, tag = tag, value = value, style = style,
              chomp = chomp, plainImplicit = plainImplicit, quotedImplicit = quotedImplicit
            })
        | Seq {anchor, tag, style, items, ...} =>
            let val imp = case tag of NONE => true | SOME "!" => true | _ => false in
              emit (YamlStream.SequenceStart {anchor = anchor, tag = tag, style = style, implicit = imp});
              List.app emitNode items;
              emit YamlStream.SequenceEnd
            end
        | Map {anchor, tag, style, entries, ...} =>
            let val imp = case tag of NONE => true | SOME "!" => true | _ => false in
              emit (YamlStream.MappingStart {anchor = anchor, tag = tag, style = style, implicit = imp});
              List.app (fn {key, value} => (emitNode key; emitNode value)) entries;
              emit YamlStream.MappingEnd
            end
      fun emitDoc ({version, tags, explicitStart, explicitEnd, root, ...} : document) =
        (emit (YamlStream.DocumentStart {version = version, tags = tags, implicit = not explicitStart});
         emitNode root;
         emit (YamlStream.DocumentEnd {implicit = not explicitEnd}))
      val () = List.app emitDoc documents
      val () = emit YamlStream.StreamEnd
    in
      List.rev (!acc)
    end

  fun parseStreamWith cfg s = fromEvents (YamlStream.toList (YamlStream.fromString cfg s))
  fun parseStream s = parseStreamWith YamlConfig.default s

  fun parseBytes cfg bytes = fromEvents (YamlStream.toList (YamlStream.fromBytes cfg bytes))

  fun parseFile cfg path =
    let
      val ins = BinIO.openIn path
        handle IO.Io {name, ...} =>
          nodeError (YamlPos.emptySpan, YamlPos.Io, "IO01", "cannot open file: " ^ name)
      val cfg' =
        case YamlConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => YamlConfig.withSourceName (SOME path) cfg
      val res =
        fromEvents (YamlStream.toList (YamlStream.fromBinStream cfg' ins))
        handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in
      res
    end

  fun singleDoc (strm : stream) : document =
    case #documents strm of
      [d] => d
    | [] =>
        {
          version = NONE,
          tags = [],
          explicitStart = false,
          explicitEnd = false,
          root = Scalar {
            anchor = NONE, tag = NONE, value = "", style = YamlSchema.Plain,
            chomp = YamlSchema.Clip, plainImplicit = true, quotedImplicit = false,
            span = YamlPos.emptySpan
          },
          span = YamlPos.emptySpan
        }
    | _ :: second :: _ =>
        nodeError (#span second, YamlPos.Syntax, "N006",
                   "expected a single YAML document, found multiple documents")

  fun parseWith cfg s = singleDoc (parseStreamWith cfg s)
  fun parse s = parseWith YamlConfig.default s

  fun encode opts strm =
    let
      val cb = CharBuf.new 128
      val w = YamlStream.writerToSink opts (fn chunk => CharBuf.pushString (cb, chunk))
      val () = List.app (fn ev => YamlStream.writeEvent (w, ev)) (toEvents strm)
      val () = YamlStream.finishWriter w
    in
      CharBuf.contents cb
    end

  fun encodeDoc opts doc =
    encode opts {encoding = #encoding opts, documents = [doc]}

  fun anchorOf n =
    case n of
      Scalar {anchor, ...} => anchor
    | Seq {anchor, ...} => anchor
    | Map {anchor, ...} => anchor
    | Alias _ => NONE

  fun tagOf n =
    case n of
      Scalar {tag, ...} => tag
    | Seq {tag, ...} => tag
    | Map {tag, ...} => tag
    | Alias _ => NONE

  fun spanOf n =
    case n of
      Scalar {span, ...} => span
    | Seq {span, ...} => span
    | Map {span, ...} => span
    | Alias {span, ...} => span

  fun anchorsOf (doc : document) : (string * node) list =
    let
      val acc = ref ([] : (string * node) list)
      fun walk n =
        (case anchorOf n of
           SOME name => acc := (name, n) :: !acc
         | NONE => ();
         case n of
           Scalar _ => ()
         | Alias _ => ()
         | Seq {items, ...} => List.app walk items
         | Map {entries, ...} => List.app (fn {key, value} => (walk key; walk value)) entries)
      val () = walk (#root doc)
    in
      List.rev (!acc)
    end

  (* Detect alias reference cycles cleanly via lib/collections Graph.topoSortInt.
     Each anchor occurrence gets a unique dense vertex ID so anchor redefinition
     (YAML 1.2.2 section 6.9.2: alias binds to most recent preceding anchor) is
     modeled accurately. *)
  fun hasCycles (doc : document) : bool =
    let
      val nextId = ref 0
      val edgesRev = ref ([] : (int * int) list)
      val curAnchorId : int StringTable.table = StringTable.create 16

      fun walk (owners : int list, n : node) : unit =
        let
          val owners' =
            case anchorOf n of
              SOME name =>
                let
                  val id = !nextId
                  val () = nextId := id + 1
                  val () = StringTable.insert (curAnchorId, name, id)
                in
                  id :: owners
                end
            | NONE => owners
        in
          case n of
            Scalar _ => ()
          | Alias {name, ...} =>
              (case StringTable.find (curAnchorId, name) of
                 SOME targetId =>
                   List.app (fn ownerId => edgesRev := (ownerId, targetId) :: !edgesRev) owners'
               | NONE => ())
          | Seq {items, ...} =>
              List.app (fn item => walk (owners', item)) items
          | Map {entries, ...} =>
              List.app (fn {key, value} => (walk (owners', key); walk (owners', value))) entries
        end

      val () = walk ([], #root doc)
      val nVerts = !nextId
    in
      if nVerts = 0 then false
      else
        let
          val adj = Array.array (nVerts, [] : int list)
          val () =
            List.app (fn (u, v) => Array.update (adj, u, v :: Array.sub (adj, u))) (!edgesRev)
        in
          case Graph.topoSortInt (nVerts, fn u => Array.sub (adj, u)) of
            Graph.TopoOrder _ => false
          | Graph.TopoCycle _ => true
        end
    end
end
