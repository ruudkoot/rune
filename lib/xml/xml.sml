(* Pure Infoset/XDM XML tree, parsers, lossless serializers, Pretty layout and
   Canonical XML (docs/plans/lib/xml.md, M7/M8). *)

(* Implements: XML *)
structure Xml :> XML =
struct
  type attribute = {
    name : XmlName.qname,
    value : string,
    attrType : XmlDtd.attr_type,
    specified : bool
  }

  type 'node element_data = {
    name : XmlName.qname,
    namespaces : XmlStream.ns_decl list,
    attributes : attribute list,
    children : 'node list
  }

  datatype node =
      Element of node element_data
    | Text of string
    | Comment of string
    | PI of {target : string, data : string}
    | UnexpandedEntity of string

  type element = node element_data

  datatype prolog_item =
      PrologComment of string
    | PrologPI of {target : string, data : string}

  type doctype_decl = {
    name : string,
    publicId : string option,
    systemId : string option,
    notations : XmlDtd.notation_info list,
    unparsedEntities : XmlDtd.unparsed_entity_info list
  }

  type document = {
    version : XmlName.version,
    encoding : string option,
    standalone : bool option,
    baseUri : string option,
    prolog : prolog_item list,
    doctype : doctype_decl option,
    root : element,
    epilog : prolog_item list
  }

  (* ---- Tree construction over XmlStream (with XDM text coalescing) ---- *)

  (* Coalesce text runs in O(n) by batching consecutive text chunks in a separate
     string list per open element frame, avoiding O(n^2) concatenation on huge
     chunked text nodes! *)
  type build_frame = {
    name : XmlName.qname,
    namespaces : XmlStream.ns_decl list,
    attributes : attribute list,
    childrenRev : node list,
    textRev : string list
  }

  fun flushFrameText (f : build_frame) : build_frame =
    case #textRev f of
      [] => f
    | parts =>
        let val s = String.concat (List.rev parts)
        in
          {name = #name f, namespaces = #namespaces f, attributes = #attributes f,
           childrenRev = if size s = 0 then #childrenRev f else Text s :: #childrenRev f,
           textRev = []}
        end

  fun buildDocument (cfg : XmlConfig.config, r : XmlStream.reader) : document =
    let
      val versionRef = ref XmlName.V1_0
      val encodingRef = ref (NONE : string option)
      val standaloneRef = ref (NONE : bool option)
      val prologRev = ref ([] : prolog_item list)
      val epilogRev = ref ([] : prolog_item list)
      val doctypeRef = ref (NONE : doctype_decl option)
      val rootRef = ref (NONE : element option)
      val stackRef = ref ([] : build_frame list)

      fun pushChild (n : node) =
        case !stackRef of
          [] => ()
        | f :: rest =>
            let val f1 = flushFrameText f
            in
              stackRef := {
                name = #name f1, namespaces = #namespaces f1, attributes = #attributes f1,
                childrenRev = n :: #childrenRev f1, textRev = []
              } :: rest
            end

      fun onEvent (ev, _) =
        case ev of
          XmlStream.XmlDecl {version, encoding, standalone} =>
            (versionRef := version; encodingRef := encoding; standaloneRef := standalone)
        | XmlStream.Doctype {name, publicId, systemId, dtd} =>
            doctypeRef := SOME {
              name = name, publicId = publicId, systemId = systemId,
              notations = XmlDtd.notations dtd,
              unparsedEntities = XmlDtd.unparsedEntities dtd
            }
        | XmlStream.StartElement {name, namespaces, attributes, ...} =>
            let
              val () =
                case !stackRef of
                  [] => ()
                | f :: rest => stackRef := flushFrameText f :: rest
              val frame : build_frame = {
                name = name, namespaces = namespaces, attributes = attributes,
                childrenRev = [], textRev = []
              }
            in
              stackRef := frame :: !stackRef
            end
        | XmlStream.EndElement _ =>
            (case !stackRef of
               [] => ()
             | f :: rest =>
                 let
                   val f1 = flushFrameText f
                   val elem : element = {
                     name = #name f1,
                     namespaces = #namespaces f1,
                     attributes = #attributes f1,
                     children = List.rev (#childrenRev f1)
                   }
                 in
                   stackRef := rest;
                   case rest of
                     [] => rootRef := SOME elem
                   | _ => pushChild (Element elem)
                 end)
        | XmlStream.Characters {text, ...} =>
            (case !stackRef of
               [] => ()
             | f :: rest =>
                 if size text = 0 then ()
                 else
                   stackRef := {
                     name = #name f, namespaces = #namespaces f, attributes = #attributes f,
                     childrenRev = #childrenRev f, textRev = text :: #textRev f
                   } :: rest)
        | XmlStream.Comment body =>
            (case !stackRef of
               [] =>
                 if isSome (!rootRef) then epilogRev := PrologComment body :: !epilogRev
                 else prologRev := PrologComment body :: !prologRev
             | _ => pushChild (Comment body))
        | XmlStream.PI p =>
            (case !stackRef of
               [] =>
                 if isSome (!rootRef) then epilogRev := PrologPI p :: !epilogRev
                 else prologRev := PrologPI p :: !prologRev
             | _ => pushChild (PI p))
        | XmlStream.UnexpandedEntity nm =>
            pushChild (UnexpandedEntity nm)

      val () = XmlStream.app onEvent r
    in
      case !rootRef of
        SOME root =>
          {version = !versionRef,
           encoding = !encodingRef,
           standalone = !standaloneRef,
           baseUri = XmlConfig.baseUriOf cfg,
           prolog = List.rev (!prologRev),
           doctype = !doctypeRef,
           root = root,
           epilog = List.rev (!epilogRev)}
      | NONE =>
          raise XmlPos.XmlError {
            category = XmlPos.WellFormedness,
            code = "WFC-NO-ROOT",
            message = "XML document has no root element",
            span = XmlPos.spanAt (XmlConfig.sourceNameOf cfg, XmlPos.start),
            context = NONE
          }
    end

  fun parseWith cfg s = buildDocument (cfg, XmlStream.fromString cfg s)
  fun parse s = parseWith XmlConfig.default s
  fun parseBytes cfg bv = buildDocument (cfg, XmlStream.fromBytes cfg bv)
  fun parseBinStream cfg ins = buildDocument (cfg, XmlStream.fromBinStream cfg ins)
  fun parseChunks cfg refill = buildDocument (cfg, XmlStream.fromChunks cfg refill)

  fun parseFile cfg path =
    let
      val cfg' =
        case XmlConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => XmlConfig.withSourceName (SOME path) cfg
      val bytes =
        (case #maxInputBytes (XmlConfig.limitsOf cfg') of
           SOME lim => FileIo.readBytesBounded (IntInf.fromInt lim, path)
         | NONE => FileIo.readBytes path)
        handle FileIo.FileTooLarge {path = p, limit} =>
          raise XmlPos.XmlError {
            category = XmlPos.Limit,
            code = "LIMIT-INPUT-BYTES",
            message = "XML file '" ^ p ^ "' exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
            span = SourcePos.atByte (SOME p, limit),
            context = NONE
          }
    in
      parseBytes cfg' bytes
    end

  fun parseFragment cfg s =
    let
      val evs = XmlStreamCore.parseFragmentEvents cfg s
      val topNodesRev = ref ([] : node list)
      val topTextRev = ref ([] : string list)
      val stackRef = ref ([] : build_frame list)

      fun flushTopText () =
        case !topTextRev of
          [] => ()
        | parts =>
            let val txt = String.concat (List.rev parts)
            in
              topTextRev := [];
              if size txt > 0 then topNodesRev := Text txt :: !topNodesRev else ()
            end

      fun pushNode n =
        case !stackRef of
          [] => (flushTopText (); topNodesRev := n :: !topNodesRev)
        | f :: rest =>
            let val f1 = flushFrameText f
            in
              stackRef := {
                name = #name f1, namespaces = #namespaces f1, attributes = #attributes f1,
                childrenRev = n :: #childrenRev f1, textRev = []
              } :: rest
            end

      fun onEv (ev, _) =
        case ev of
          XmlStreamCore.StartElement {name, namespaces, attributes, ...} =>
            let
              val () =
                case !stackRef of
                  [] => flushTopText ()
                | f :: rest => stackRef := flushFrameText f :: rest
              val frame : build_frame = {
                name = name, namespaces = namespaces, attributes = attributes,
                childrenRev = [], textRev = []
              }
            in stackRef := frame :: !stackRef end
        | XmlStreamCore.EndElement _ =>
            (case !stackRef of
               [] => ()
             | f :: rest =>
                 let
                   val f1 = flushFrameText f
                   val elem : element = {
                     name = #name f1, namespaces = #namespaces f1,
                     attributes = #attributes f1, children = List.rev (#childrenRev f1)
                   }
                 in
                   stackRef := rest;
                   pushNode (Element elem)
                 end)
        | XmlStreamCore.Characters {text, ...} =>
            if size text = 0 then ()
            else
              (case !stackRef of
                 [] => topTextRev := text :: !topTextRev
               | f :: rest =>
                   stackRef := {
                     name = #name f, namespaces = #namespaces f, attributes = #attributes f,
                     childrenRev = #childrenRev f, textRev = text :: #textRev f
                   } :: rest)
        | XmlStreamCore.Comment body => pushNode (Comment body)
        | XmlStreamCore.PI p => pushNode (PI p)
        | XmlStreamCore.UnexpandedEntity nm => pushNode (UnexpandedEntity nm)
        | XmlStreamCore.XmlDecl _ => ()
        | XmlStreamCore.Doctype _ => ()

      val () = List.app onEv evs
      val () = flushTopText ()
    in
      List.rev (!topNodesRev)
    end

  (* ---- Lossless serialization ---- *)

  type write_config = {
    writeXmlDecl : bool,
    emptyElementSyntax : bool,
    escapeNonAscii : bool
  }

  val defaultWriteConfig : write_config = {
    writeXmlDecl = false,
    emptyElementSyntax = true,
    escapeNonAscii = false
  }

  fun writeNodesTo (wcfg : write_config, ver : XmlName.version, emit : string -> unit) (nodes : node list) : unit =
    let
      val trailingBrackets = ref 0
      fun writeOne n =
        case n of
          Text s =>
            if size s = 0 then ()
            else
              let val (esc, br) = XmlStreamCore.escapeTextWithState (ver, #escapeNonAscii wcfg, !trailingBrackets, s)
              in trailingBrackets := br; emit esc end
        | Comment body =>
            (trailingBrackets := 0;
             XmlStreamCore.validateComment (ver, body);
             emit ("<!--" ^ body ^ "-->"))
        | PI {target, data} =>
            (trailingBrackets := 0;
             XmlStreamCore.validatePI (ver, target, data);
             if size data = 0 then emit ("<?" ^ target ^ "?>")
             else emit ("<?" ^ target ^ " " ^ data ^ "?>"))
        | UnexpandedEntity name =>
            (trailingBrackets := 0;
             if XmlName.isName name then emit ("&" ^ name ^ ";")
             else raise XmlStreamCore.serError "SER-NAME" ("invalid entity name '" ^ name ^ "'"))
        | Element elem =>
            (trailingBrackets := 0;
             writeElemTo (wcfg, ver, emit) elem)
    in
      List.app writeOne nodes
    end

  and writeElemTo (wcfg : write_config, ver : XmlName.version, emit : string -> unit) (elem : element) : unit =
    let
      val qstr = XmlStreamCore.validateQName (#name elem)
      val () = emit ("<" ^ qstr)
      val seen = ref (XmlMap.empty : unit XmlMap.map)
      fun emitAttr (aname, aval) =
        case XmlMap.find (!seen, aname) of
          SOME _ => raise XmlStreamCore.serError "SER-DUP-ATTR" ("duplicate attribute '" ^ aname ^ "'")
        | NONE =>
            (seen := XmlMap.insert (!seen, aname, ());
             emit (" " ^ aname ^ "=\"" ^ XmlStreamCore.escapeAttr (ver, #escapeNonAscii wcfg, aval) ^ "\""))
      val () =
        List.app
          (fn {prefix, uri} =>
            case prefix of
              NONE => emitAttr ("xmlns", uri)
            | SOME p =>
                if XmlName.isNCName p andalso p <> "xmlns" then emitAttr ("xmlns:" ^ p, uri)
                else raise XmlStreamCore.serError "SER-NAME" ("invalid namespace prefix '" ^ p ^ "'"))
          (#namespaces elem)
      val () =
        List.app
          (fn {name = aq, value, ...} =>
            emitAttr (XmlStreamCore.validateQName aq, value))
          (#attributes elem)
    in
      case #children elem of
        [] =>
          if #emptyElementSyntax wcfg then emit "/>"
          else emit ("></" ^ qstr ^ ">")
      | cs =>
          (emit ">";
           writeNodesTo (wcfg, ver, emit) cs;
           emit ("</" ^ qstr ^ ">"))
    end

  fun writePrologItem (ver : XmlName.version, emit : string -> unit) item =
    case item of
      PrologComment body =>
        (XmlStreamCore.validateComment (ver, body);
         emit ("<!--" ^ body ^ "-->"))
    | PrologPI {target, data} =>
        (XmlStreamCore.validatePI (ver, target, data);
         if size data = 0 then emit ("<?" ^ target ^ "?>")
         else emit ("<?" ^ target ^ " " ^ data ^ "?>"))

  fun writeDocTo (wcfg : write_config, emit : string -> unit, doc : document) : unit =
    let
      val ver = #version doc
      val needDecl =
        #writeXmlDecl wcfg
        orelse ver = XmlName.V1_1
        orelse isSome (#standalone doc)
        orelse isSome (#encoding doc)
      val () =
        if needDecl then
          let
            val vstr = case ver of XmlName.V1_0 => "1.0" | XmlName.V1_1 => "1.1"
            val encStr =
              case #encoding doc of
                SOME e => (XmlStreamCore.validateEncName e; " encoding=\"" ^ e ^ "\"")
              | NONE => ""
            val sdStr =
              case #standalone doc of
                SOME true => " standalone=\"yes\""
              | SOME false => " standalone=\"no\""
              | NONE => ""
          in
            emit ("<?xml version=\"" ^ vstr ^ "\"" ^ encStr ^ sdStr ^ "?>")
          end
        else ()
      val () = List.app (writePrologItem (ver, emit)) (#prolog doc)
      val () =
        case #doctype doc of
          NONE => ()
        | SOME {name, publicId, systemId, ...} =>
            let
              val () =
                if not (XmlName.isName name) then
                  raise XmlStreamCore.serError "SER-NAME" ("invalid DOCTYPE name '" ^ name ^ "'")
                else ()
              val ext =
                case (publicId, systemId) of
                  (SOME p, SOME s) => " PUBLIC " ^ XmlStreamCore.quotePubid p ^ " " ^ XmlStreamCore.quoteLiteral (ver, s)
                | (NONE, SOME s) => " SYSTEM " ^ XmlStreamCore.quoteLiteral (ver, s)
                | _ => ""
            in
              emit ("<!DOCTYPE " ^ name ^ ext ^ ">")
            end
      val () = writeElemTo (wcfg, ver, emit) (#root doc)
      val () = List.app (writePrologItem (ver, emit)) (#epilog doc)
    in () end

  fun write wcfg doc =
    let
      val partsRev = ref ([] : string list)
      val () = writeDocTo (wcfg, fn s => partsRev := s :: !partsRev, doc)
    in
      String.concat (List.rev (!partsRev))
    end

  fun toString doc = write defaultWriteConfig doc

  fun writeFragment wcfg ver nodes =
    let
      val partsRev = ref ([] : string list)
      val () = writeNodesTo (wcfg, ver, fn s => partsRev := s :: !partsRev) nodes
    in
      String.concat (List.rev (!partsRev))
    end

  fun writeTo (wcfg, outs, doc) =
    writeDocTo (wcfg, fn s => TextIO.output (outs, s), doc)

  fun writeBytes (wcfg : write_config, enc : Encoding.scheme) (doc : document) : Word8Vector.vector =
    let
      val bom =
        case enc of
          Encoding.Utf16 => [Encoding.bomBytes Encoding.BomUtf16BE]
        | Encoding.Utf16BE => [Encoding.bomBytes Encoding.BomUtf16BE]
        | Encoding.Utf16LE => [Encoding.bomBytes Encoding.BomUtf16LE]
        | Encoding.Utf32 => [Encoding.bomBytes Encoding.BomUtf32BE]
        | Encoding.Utf32BE => [Encoding.bomBytes Encoding.BomUtf32BE]
        | Encoding.Utf32LE => [Encoding.bomBytes Encoding.BomUtf32LE]
        | _ => []
      val encForChunk =
        case enc of
          Encoding.Utf16 => Encoding.Utf16BE
        | Encoding.Utf32 => Encoding.Utf32BE
        | s => s
      val isSelfDetectUtf =
        case enc of
          Encoding.Utf8 => true
        | Encoding.Utf16 => true
        | Encoding.Utf16BE => true
        | Encoding.Utf16LE => true
        | Encoding.Utf32 => true
        | Encoding.Utf32BE => true
        | Encoding.Utf32LE => true
        | _ => false
      val wcfg' : write_config = {
        writeXmlDecl = #writeXmlDecl wcfg,
        emptyElementSyntax = #emptyElementSyntax wcfg,
        escapeNonAscii = #escapeNonAscii wcfg orelse enc = Encoding.Ascii
      }
      val needEncAttr =
        isSome (#encoding doc) orelse #writeXmlDecl wcfg orelse not isSelfDetectUtf
      val doc' =
        if needEncAttr then {
          version = #version doc, encoding = SOME (Encoding.name enc),
          standalone = #standalone doc, baseUri = #baseUri doc,
          prolog = #prolog doc, doctype = #doctype doc,
          root = #root doc, epilog = #epilog doc
        }
        else doc
      val s = write wcfg' doc'
      val body = Encoding.encodeString (encForChunk, s)
    in
      case bom of
        [] => body
      | bs => Word8Vector.concat (bs @ [body])
    end

  fun writeFile wcfg path doc =
    FileIo.writeTextAtomic (path, write wcfg doc)

  (* ---- Namespace-aware element query helpers ---- *)

  fun attrVal (elem : element, localName : string) : string option =
    let
      fun find [] = NONE
        | find ({name, value, ...} :: rest) =
            if #uri name = NONE andalso #localName name = localName then SOME value
            else find rest
    in
      find (#attributes elem)
    end

  fun attrValQ (elem : element, {uri, localName} : {uri : string option, localName : string}) : string option =
    let
      fun find [] = NONE
        | find ({name, value, ...} :: rest) =
            if #uri name = uri andalso #localName name = localName then SOME value
            else find rest
    in
      find (#attributes elem)
    end

  fun childElements (elem : element) : element list =
    let
      fun go ([], acc) = List.rev acc
        | go (Element e :: rest, acc) = go (rest, e :: acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (#children elem, [])
    end

  fun findChild (elem : element, {uri, localName} : {uri : string option, localName : string}) : element option =
    let
      fun find [] = NONE
        | find (Element e :: rest) =
            if #uri (#name e) = uri andalso #localName (#name e) = localName then SOME e
            else find rest
        | find (_ :: rest) = find rest
    in
      find (#children elem)
    end

  fun findChildren (elem : element, {uri, localName} : {uri : string option, localName : string}) : element list =
    let
      fun go ([], acc) = List.rev acc
        | go (Element e :: rest, acc) =
            if #uri (#name e) = uri andalso #localName (#name e) = localName then go (rest, e :: acc)
            else go (rest, acc)
        | go (_ :: rest, acc) = go (rest, acc)
    in
      go (#children elem, [])
    end

  fun textContent (elem : element) : string =
    let
      val partsRev = ref ([] : string list)
      fun visit (Text s) = if size s > 0 then partsRev := s :: !partsRev else ()
        | visit (Element e) = List.app visit (#children e)
        | visit _ = ()
      val () = List.app visit (#children elem)
    in
      String.concat (List.rev (!partsRev))
    end

  (* ---- Pretty printing over lib/pretty ---- *)

  datatype role =
      TagRole
    | AttrNameRole
    | AttrValueRole
    | CommentRole
    | PIRole
    | DeclRole
    | EntityRole

  type pretty_config = {
    indent : int,
    writeXmlDecl : bool,
    emptyElementSyntax : bool,
    trimIgnorableWhitespace : bool
  }

  val defaultPrettyConfig : pretty_config = {
    indent = 2,
    writeXmlDecl = false,
    emptyElementSyntax = true,
    trimIgnorableWhitespace = true
  }

  fun isAllSpace s =
    let
      val n = size s
      fun loop i =
        if i >= n then true
        else
          let val c = String.sub (s, i)
          in (c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") andalso loop (i + 1) end
    in
      loop 0
    end

  fun xmlSpaceAttr (attrs : attribute list) : bool option =
    let
      fun find [] = NONE
        | find ({name = {prefix, localName, uri}, value, ...} :: rest) =
            if uri = SOME XmlName.xmlNamespace andalso localName = "space" then
              if value = "preserve" then SOME true
              else if value = "default" then SOME false
              else find rest
            else if prefix = NONE andalso localName = "xml:space" then
              if value = "preserve" then SOME true
              else if value = "default" then SOME false
              else find rest
            else find rest
    in
      find attrs
    end

  fun toDoc (pcfg : pretty_config) (doc : document) : role Pretty.doc =
    let
      val ver = #version doc
      val indentN = Int.max (0, #indent pcfg)

      fun ann r s = Pretty.annotate (r, Pretty.text s)

      fun renderAttrs (elem : element) : role Pretty.doc list =
        let
          val seen = ref (XmlMap.empty : unit XmlMap.map)
          fun mkAttrDoc (aname, aval) =
            case XmlMap.find (!seen, aname) of
              SOME _ => raise XmlStreamCore.serError "SER-DUP-ATTR" ("duplicate attribute '" ^ aname ^ "'")
            | NONE =>
                let
                  val () = seen := XmlMap.insert (!seen, aname, ())
                  val esc = XmlStreamCore.escapeAttr (ver, false, aval)
                in
                  Pretty.concat [Pretty.line, ann AttrNameRole aname, Pretty.text "=", ann AttrValueRole ("\"" ^ esc ^ "\"")]
                end
          val nsDocs =
            List.map
              (fn {prefix, uri} =>
                let
                  val aname =
                    case prefix of
                      NONE => "xmlns"
                    | SOME p =>
                        if XmlName.isNCName p andalso p <> "xmlns" then "xmlns:" ^ p
                        else raise XmlStreamCore.serError "SER-NAME" ("invalid namespace prefix '" ^ p ^ "'")
                in
                  mkAttrDoc (aname, uri)
                end)
              (#namespaces elem)
          val attDocs =
            List.map
              (fn {name = aq, value, ...} =>
                mkAttrDoc (XmlStreamCore.validateQName aq, value))
              (#attributes elem)
        in
          nsDocs @ attDocs
        end

      fun nodeInlineDoc (brRef : int ref) (n : node) : role Pretty.doc =
        case n of
          Text s =>
            if size s = 0 then Pretty.empty
            else
              let val (esc, br) = XmlStreamCore.escapeTextWithState (ver, false, !brRef, s)
              in brRef := br; Pretty.text esc end
        | Comment body =>
            (brRef := 0;
             XmlStreamCore.validateComment (ver, body);
             ann CommentRole ("<!--" ^ body ^ "-->"))
        | PI {target, data} =>
            (brRef := 0;
             XmlStreamCore.validatePI (ver, target, data);
             ann PIRole (if size data = 0 then "<?" ^ target ^ "?>" else "<?" ^ target ^ " " ^ data ^ "?>"))
        | UnexpandedEntity nm =>
            (brRef := 0;
             if XmlName.isName nm then ann EntityRole ("&" ^ nm ^ ";")
             else raise XmlStreamCore.serError "SER-NAME" ("invalid entity name '" ^ nm ^ "'"))
        | Element e => (brRef := 0; elemDoc (true, e))

      and elemDoc (preserveIn : bool, elem : element) : role Pretty.doc =
        let
          val qstr = XmlStreamCore.validateQName (#name elem)
          val preserve =
            case xmlSpaceAttr (#attributes elem) of
              SOME b => b
            | NONE => preserveIn
          val attrs = renderAttrs elem
          val openTagHead =
            if null attrs then ann TagRole ("<" ^ qstr)
            else Pretty.group (Pretty.concat [ann TagRole ("<" ^ qstr), Pretty.nest indentN (Pretty.concat attrs)])

          val children = #children elem
          val hasNonWsText =
            List.exists
              (fn Text s => not (isAllSpace s)
                | UnexpandedEntity _ => true
                | _ => false)
              children
          val hasElementsOrNonText =
            List.exists
              (fn Element _ => true
                | Comment _ => true
                | PI _ => true
                | _ => false)
              children
        in
          if null children then
            if #emptyElementSyntax pcfg then
              Pretty.concat [openTagHead, ann TagRole "/>"]
            else
              Pretty.concat [openTagHead, ann TagRole ("></" ^ qstr ^ ">")]
          else if preserve orelse hasNonWsText orelse not hasElementsOrNonText then
            (* Mixed content, text-only leaf, or xml:space="preserve": emit children verbatim! *)
            let val brRef = ref 0
            in
              Pretty.concat [
                openTagHead, ann TagRole ">",
                Pretty.concat (List.map (nodeInlineDoc brRef) children),
                ann TagRole ("</" ^ qstr ^ ">")
              ]
            end
          else
            (* Element-only container outside xml:space="preserve": safe to indent! *)
            let
              val kept =
                if #trimIgnorableWhitespace pcfg then
                  List.filter (fn Text _ => false | _ => true) children
                else children
            in
              if null kept then
                if #emptyElementSyntax pcfg then
                  Pretty.concat [openTagHead, ann TagRole "/>"]
                else
                  Pretty.concat [openTagHead, ann TagRole ("></" ^ qstr ^ ">")]
              else
                let
                  val brRef = ref 0
                  fun childDoc n =
                    case n of
                      Element e => (brRef := 0; elemDoc (false, e))
                    | _ => nodeInlineDoc brRef n
                  val bodyDocs =
                    List.map (fn c => Pretty.concat [Pretty.hardline, childDoc c]) kept
                in
                  Pretty.concat [
                    openTagHead, ann TagRole ">",
                    Pretty.nest indentN (Pretty.concat bodyDocs),
                    Pretty.hardline,
                    ann TagRole ("</" ^ qstr ^ ">")
                  ]
                end
            end
        end

      fun prologDoc item =
        case item of
          PrologComment body =>
            (XmlStreamCore.validateComment (ver, body);
             ann CommentRole ("<!--" ^ body ^ "-->"))
        | PrologPI {target, data} =>
            (XmlStreamCore.validatePI (ver, target, data);
             ann PIRole (if size data = 0 then "<?" ^ target ^ "?>" else "<?" ^ target ^ " " ^ data ^ "?>"))

      val parts = ref ([] : role Pretty.doc list)
      fun push d = parts := d :: !parts

      val needDecl =
        #writeXmlDecl pcfg
        orelse ver = XmlName.V1_1
        orelse isSome (#standalone doc)
        orelse isSome (#encoding doc)
      val () =
        if needDecl then
          let
            val vstr = case ver of XmlName.V1_0 => "1.0" | XmlName.V1_1 => "1.1"
            val encStr =
              case #encoding doc of
                SOME e => (XmlStreamCore.validateEncName e; " encoding=\"" ^ e ^ "\"")
              | NONE => ""
            val sdStr = case #standalone doc of SOME true => " standalone=\"yes\"" | SOME false => " standalone=\"no\"" | NONE => ""
          in
            push (ann DeclRole ("<?xml version=\"" ^ vstr ^ "\"" ^ encStr ^ sdStr ^ "?>"))
          end
        else ()

      val () = List.app (fn item => push (prologDoc item)) (#prolog doc)

      val () =
        case #doctype doc of
          NONE => ()
        | SOME {name, publicId, systemId, ...} =>
            let
              val () =
                if not (XmlName.isName name) then
                  raise XmlStreamCore.serError "SER-NAME" ("invalid DOCTYPE name '" ^ name ^ "'")
                else ()
              val ext =
                case (publicId, systemId) of
                  (SOME p, SOME s) => " PUBLIC " ^ XmlStreamCore.quotePubid p ^ " " ^ XmlStreamCore.quoteLiteral (ver, s)
                | (NONE, SOME s) => " SYSTEM " ^ XmlStreamCore.quoteLiteral (ver, s)
                | _ => ""
            in
              push (ann DeclRole ("<!DOCTYPE " ^ name ^ ext ^ ">"))
            end

      val () = push (elemDoc (false, #root doc))
      val () = List.app (fn item => push (prologDoc item)) (#epilog doc)

      fun joinHardlines [] = Pretty.empty
        | joinHardlines [d] = d
        | joinHardlines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinHardlines ds]
    in
      joinHardlines (List.rev (!parts))
    end

  fun prettyWith pcfg width doc =
    Pretty.render width (toDoc pcfg doc)

  fun pretty width doc =
    prettyWith defaultPrettyConfig width doc

  (* ---- Canonical XML (James Clark + W3C C14N 1.0/1.1 + W3C Exc-C14N 1.0) ---- *)

  datatype canonical_form =
      JamesClarkXmlTest
    | W3cC14n1_0 of {withComments : bool}
    | W3cC14n1_1 of {withComments : bool}
    | W3cExcC14n1_0 of {withComments : bool, inclusivePrefixes : string list}

  (* James Clark's Canonical XML (Second Canonical Form used by W3C xmlconf):
     - No XMLDecl; no comments; optional <!DOCTYPE name [ <!NOTATION ...> ]> when notations exist
     - Always <tag ...>...</tag>
     - Attributes (including xmlns) sorted lexicographically by qualified UTF-8 name
     - PIs formatted as <?target data?> with a space even when data is empty
     - Escapes &, <, >, ", #x9 (&#9;), #xA (&#10;), #xD (&#13;) in both text and attributes *)
  fun canonicalJamesClarkCore (ver : XmlName.version, emitXml11Decl : bool,
                               prolog : prolog_item list, doctype : doctype_decl option,
                               nodes : node list, epilog : prolog_item list) : string =
    let
      val partsRev = ref ([] : string list)
      fun emit s = partsRev := s :: !partsRev
      val () =
        if emitXml11Decl andalso ver = XmlName.V1_1 then emit "<?xml version=\"1.1\"?>" else ()

      fun escJC s =
        let
          val n = size s
          fun loop (i, seg, acc) =
            if i >= n then
              let val acc' = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
              in String.concat (List.rev acc') end
            else
              let
                val b = Char.ord (String.sub (s, i))
              in
                if b < 0x80 then
                  let
                    val repl =
                      case String.sub (s, i) of
                        #"&" => SOME "&amp;"
                      | #"<" => SOME "&lt;"
                      | #">" => SOME "&gt;"
                      | #"\"" => SOME "&quot;"
                      | #"\t" => SOME "&#9;"
                      | #"\n" => SOME "&#10;"
                      | #"\r" => SOME "&#13;"
                      | _ =>
                          if ver = XmlName.V1_1 andalso XmlName.isRestrictedChar (XmlName.V1_1, b) then
                            SOME ("&#" ^ Int.toString b ^ ";")
                          else NONE
                  in
                    case repl of
                      NONE => loop (i + 1, seg, acc)
                    | SOME r =>
                        let val acc1 = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
                        in loop (i + 1, i + 1, r :: acc1) end
                  end
                else
                  case Utf8.decode (s, i) of
                    NONE => raise XmlStreamCore.serError "SER-UTF8" "invalid UTF-8 string in canonical XML"
                  | SOME (cp, len) =>
                      if ver = XmlName.V1_1 andalso XmlName.isRestrictedChar (XmlName.V1_1, cp) then
                        let val acc1 = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
                        in loop (i + len, i + len, ("&#" ^ Int.toString cp ^ ";") :: acc1) end
                      else loop (i + len, seg, acc)
              end
        in
          loop (0, 0, [])
        end

      fun quoteNotLit s =
        if not (CharVector.exists (fn c => c = #"'") s) then "'" ^ s ^ "'"
        else "\"" ^ s ^ "\""

      fun emitPI (target, data) =
        emit ("<?" ^ target ^ " " ^ data ^ "?>")

      val () =
        List.app
          (fn PrologPI {target, data} => emitPI (target, data)
            | PrologComment _ => ())
          prolog

      val () =
        case doctype of
          SOME {name, notations = ns as (_ :: _), ...} =>
            let
              val sorted = ListSort.sort (fn (a : XmlDtd.notation_info, b) => String.compare (#name a, #name b)) ns
            in
              emit ("<!DOCTYPE " ^ name ^ " [\n");
              List.app
                (fn {name = nname, publicId, systemId, ...} =>
                  case (publicId, systemId) of
                    (SOME p, SOME s) => emit ("<!NOTATION " ^ nname ^ " PUBLIC " ^ quoteNotLit p ^ " " ^ quoteNotLit s ^ ">\n")
                  | (SOME p, NONE) => emit ("<!NOTATION " ^ nname ^ " PUBLIC " ^ quoteNotLit p ^ ">\n")
                  | (NONE, SOME s) => emit ("<!NOTATION " ^ nname ^ " SYSTEM " ^ quoteNotLit s ^ ">\n")
                  | (NONE, NONE) => ())
                sorted;
              emit "]>\n"
            end
        | _ => ()

      fun emitNode n =
        case n of
          Text s => emit (escJC s)
        | Comment _ => ()
        | PI {target, data} => emitPI (target, data)
        | UnexpandedEntity nm => emit ("&" ^ nm ^ ";")
        | Element e => emitElem e

      and emitElem (e : element) =
        let
          val qstr = XmlName.qualifiedName (#name e)
          val nsPairs =
            List.map
              (fn {prefix = NONE, uri} => ("xmlns", uri)
                | {prefix = SOME p, uri} => ("xmlns:" ^ p, uri))
              (#namespaces e)
          val attPairs =
            List.map (fn {name, value, ...} => (XmlName.qualifiedName name, value)) (#attributes e)
          val allSorted =
            ListSort.sort (fn ((k1, _), (k2, _)) => String.compare (k1, k2)) (nsPairs @ attPairs)
        in
          emit ("<" ^ qstr);
          List.app (fn (k, v) => emit (" " ^ k ^ "=\"" ^ escJC v ^ "\"")) allSorted;
          emit ">";
          List.app emitNode (#children e);
          emit ("</" ^ qstr ^ ">")
        end

      val () = List.app emitNode nodes

      val () =
        List.app
          (fn PrologPI {target, data} => emitPI (target, data)
            | PrologComment _ => ())
          epilog
    in
      String.concat (List.rev (!partsRev))
    end

  fun canonicalJamesClark (doc : document) : string =
    canonicalJamesClarkCore (#version doc, true, #prolog doc, #doctype doc, [Element (#root doc)], #epilog doc)

  (* W3C Canonical XML 1.0 / 1.1 and Exclusive XML Canonicalization 1.0 (`xml-exc-c14n#`) *)
  fun canonicalW3cCore (withComments : bool, exclusive : bool, inclusivePrefixes : string list,
                        inheritedNs : (string option * string) list,
                        prolog : prolog_item list, nodes : node list, epilog : prolog_item list) : string =
    let
      val partsRev = ref ([] : string list)
      fun emit s = partsRev := s :: !partsRev

      fun escC14nText s =
        let
          val n = size s
          fun loop (i, seg, acc) =
            if i >= n then
              let val acc' = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
              in String.concat (List.rev acc') end
            else
              let
                val repl =
                  case String.sub (s, i) of
                    #"&" => SOME "&amp;"
                  | #"<" => SOME "&lt;"
                  | #">" => SOME "&gt;"
                  | #"\r" => SOME "&#xD;"
                  | _ => NONE
              in
                case repl of
                  NONE => loop (i + 1, seg, acc)
                | SOME r =>
                    let val acc1 = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
                    in loop (i + 1, i + 1, r :: acc1) end
              end
        in
          loop (0, 0, [])
        end

      fun escC14nAttr s =
        let
          val n = size s
          fun loop (i, seg, acc) =
            if i >= n then
              let val acc' = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
              in String.concat (List.rev acc') end
            else
              let
                val repl =
                  case String.sub (s, i) of
                    #"&" => SOME "&amp;"
                  | #"<" => SOME "&lt;"
                  | #"\"" => SOME "&quot;"
                  | #"\t" => SOME "&#x9;"
                  | #"\n" => SOME "&#xA;"
                  | #"\r" => SOME "&#xD;"
                  | _ => NONE
              in
                case repl of
                  NONE => loop (i + 1, seg, acc)
                | SOME r =>
                    let val acc1 = if i > seg then String.substring (s, seg, i - seg) :: acc else acc
                    in loop (i + 1, i + 1, r :: acc1) end
              end
        in
          loop (0, 0, [])
        end

      fun emitPI (target, data) =
        if size data = 0 then emit ("<?" ^ target ^ "?>")
        else emit ("<?" ^ target ^ " " ^ data ^ "?>")

      val () =
        List.app
          (fn PrologPI {target, data} => (emitPI (target, data); emit "\n")
            | PrologComment body =>
                if withComments then emit ("<!--" ^ body ^ "-->\n") else ())
          prolog

      fun cmpNsOpt (NONE, NONE) = EQUAL
        | cmpNsOpt (NONE, SOME _) = LESS
        | cmpNsOpt (SOME _, NONE) = GREATER
        | cmpNsOpt (SOME a, SOME b) = String.compare (a, b)

      fun cmpAttr (a : attribute, b : attribute) =
        case cmpNsOpt (#uri (#name a), #uri (#name b)) of
          EQUAL => String.compare (#localName (#name a), #localName (#name b))
        | ord => ord

      val (initDef, initPref) =
        List.foldl
          (fn ((NONE, uri), (_, pm)) => (uri, pm)
            | ((SOME p, uri), (d, pm)) =>
                if p = "xml" andalso uri = XmlName.xmlNamespace then (d, pm)
                else if size uri = 0 then (d, XmlMap.remove (pm, p))
                else (d, XmlMap.insert (pm, p, uri)))
          ("", XmlMap.empty)
          inheritedNs

      val incDefault = List.exists (fn p => p = "#default") inclusivePrefixes
      val incPrefMap =
        List.foldl
          (fn (p, m) => if p = "#default" orelse p = "xml" orelse size p = 0 then m else XmlMap.insert (m, p, ()))
          (XmlMap.empty : unit XmlMap.map)
          inclusivePrefixes

      fun emitElem (inDef : string, inPref : string XmlMap.map,
                    renDef : string, renPref : string XmlMap.map, e : element) =
        let
          val qstr = XmlName.qualifiedName (#name e)
          val curDefRef = ref inDef
          val curPrefRef = ref inPref
          val () =
            List.app
              (fn {prefix = NONE, uri} => curDefRef := uri
                | {prefix = SOME p, uri} =>
                    if p = "xml" andalso uri = XmlName.xmlNamespace then ()
                    else if size uri = 0 then curPrefRef := XmlMap.remove (!curPrefRef, p)
                    else curPrefRef := XmlMap.insert (!curPrefRef, p, uri))
              (#namespaces e)
          val curDef = !curDefRef
          val curPref = !curPrefRef

          val (emitDefOpt, newRenDef, emitPrefs, newRenPref) =
            if not exclusive then
              let
                val (edOpt, rd') =
                  if curDef <> renDef then (SOME curDef, curDef) else (NONE, renDef)
                val rpRef = ref renPref
                val outPrefsRev = ref ([] : (string * string) list)
                val () =
                  List.app
                    (fn (p, u) =>
                      let val prev = case XmlMap.find (!rpRef, p) of SOME v => v | NONE => ""
                      in
                        if u <> prev then
                          (rpRef := XmlMap.insert (!rpRef, p, u);
                           outPrefsRev := (p, u) :: !outPrefsRev)
                        else ()
                      end)
                    (XmlMap.toList curPref)
                (* Emit XML 1.1 prefix undeclarations (xmlns:p="") for previously rendered prefixes removed in curPref *)
                val () =
                  List.app
                    (fn (p, _) =>
                      case XmlMap.find (curPref, p) of
                        SOME _ => ()
                      | NONE =>
                          (rpRef := XmlMap.remove (!rpRef, p);
                           outPrefsRev := (p, "") :: !outPrefsRev))
                    (XmlMap.toList renPref)
              in
                (edOpt, rd', ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) (!outPrefsRev), !rpRef)
              end
            else
              let
                (* Visibly utilized prefixes per W3C Exclusive C14N 1.0 section 3 *)
                val utilDefRef = ref incDefault
                val utilPrefRef = ref incPrefMap
                val () =
                  case #prefix (#name e) of
                    NONE => utilDefRef := true
                  | SOME p => if p <> "xml" then utilPrefRef := XmlMap.insert (!utilPrefRef, p, ()) else ()
                val () =
                  List.app
                    (fn a =>
                      case #prefix (#name a) of
                        SOME p => if p <> "xml" then utilPrefRef := XmlMap.insert (!utilPrefRef, p, ()) else ()
                      | NONE => ())
                    (#attributes e)
                val (edOpt, rd') =
                  if !utilDefRef andalso curDef <> renDef then (SOME curDef, curDef)
                  else (NONE, renDef)
                val rpRef = ref renPref
                val outPrefsRev = ref ([] : (string * string) list)
                val () =
                  List.app
                    (fn (p, _) =>
                      case XmlMap.find (curPref, p) of
                        NONE =>
                          (case XmlMap.find (!rpRef, p) of
                             SOME _ =>
                               (rpRef := XmlMap.remove (!rpRef, p);
                                outPrefsRev := (p, "") :: !outPrefsRev)
                           | NONE => ())
                      | SOME u =>
                          if size u = 0 then ()
                          else
                            let val prev = case XmlMap.find (!rpRef, p) of SOME v => v | NONE => ""
                            in
                              if u <> prev then
                                (rpRef := XmlMap.insert (!rpRef, p, u);
                                 outPrefsRev := (p, u) :: !outPrefsRev)
                              else ()
                            end)
                    (XmlMap.toList (!utilPrefRef))
              in
                (edOpt, rd', ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) (!outPrefsRev), !rpRef)
              end

          val sortedAttrs = ListSort.sort cmpAttr (#attributes e)
        in
          emit ("<" ^ qstr);
          (case emitDefOpt of
             SOME u => emit (" xmlns=\"" ^ escC14nAttr u ^ "\"")
           | NONE => ());
          List.app (fn (p, u) => emit (" xmlns:" ^ p ^ "=\"" ^ escC14nAttr u ^ "\"")) emitPrefs;
          List.app
            (fn a => emit (" " ^ XmlName.qualifiedName (#name a) ^ "=\"" ^ escC14nAttr (#value a) ^ "\""))
            sortedAttrs;
          emit ">";
          List.app
            (fn Text s => emit (escC14nText s)
              | Comment body => if withComments then emit ("<!--" ^ body ^ "-->") else ()
              | PI {target, data} => emitPI (target, data)
              | UnexpandedEntity nm => emit ("&" ^ nm ^ ";")
              | Element child => emitElem (curDef, curPref, newRenDef, newRenPref, child))
            (#children e);
          emit ("</" ^ qstr ^ ">")
        end

      val () =
        List.app
          (fn Text s => emit (escC14nText s)
            | Comment body => if withComments then emit ("<!--" ^ body ^ "-->") else ()
            | PI {target, data} => emitPI (target, data)
            | UnexpandedEntity nm => emit ("&" ^ nm ^ ";")
            | Element el => emitElem (initDef, initPref, "", XmlMap.empty, el))
          nodes

      val () =
        List.app
          (fn PrologPI {target, data} => (emit "\n"; emitPI (target, data))
            | PrologComment body =>
                if withComments then emit ("\n<!--" ^ body ^ "-->") else ())
          epilog
    in
      String.concat (List.rev (!partsRev))
    end

  fun canonical form doc =
    case form of
      JamesClarkXmlTest => canonicalJamesClark doc
    | W3cC14n1_0 {withComments} =>
        canonicalW3cCore (withComments, false, [], [], #prolog doc, [Element (#root doc)], #epilog doc)
    | W3cC14n1_1 {withComments} =>
        canonicalW3cCore (withComments, false, [], [], #prolog doc, [Element (#root doc)], #epilog doc)
    | W3cExcC14n1_0 {withComments, inclusivePrefixes} =>
        canonicalW3cCore (withComments, true, inclusivePrefixes, [], #prolog doc, [Element (#root doc)], #epilog doc)

  fun canonicalElement (form, inheritedNs) elem =
    case form of
      JamesClarkXmlTest =>
        canonicalJamesClark {
          version = XmlName.V1_0, encoding = NONE, standalone = NONE,
          baseUri = NONE, prolog = [], doctype = NONE, root = elem, epilog = []
        }
    | W3cC14n1_0 {withComments} =>
        canonicalW3cCore (withComments, false, [], inheritedNs, [], [Element elem], [])
    | W3cC14n1_1 {withComments} =>
        canonicalW3cCore (withComments, false, [], inheritedNs, [], [Element elem], [])
    | W3cExcC14n1_0 {withComments, inclusivePrefixes} =>
        canonicalW3cCore (withComments, true, inclusivePrefixes, inheritedNs, [], [Element elem], [])

  fun canonicalNodes (form, inheritedNs) nodes =
    case form of
      JamesClarkXmlTest =>
        canonicalJamesClarkCore (XmlName.V1_0, false, [], NONE, nodes, [])
    | W3cC14n1_0 {withComments} =>
        canonicalW3cCore (withComments, false, [], inheritedNs, [], nodes, [])
    | W3cC14n1_1 {withComments} =>
        canonicalW3cCore (withComments, false, [], inheritedNs, [], nodes, [])
    | W3cExcC14n1_0 {withComments, inclusivePrefixes} =>
        canonicalW3cCore (withComments, true, inclusivePrefixes, inheritedNs, [], nodes, [])

  fun inScopeNamespaces (inheritedNs : (string option * string) list, elem : element) : (string option * string) list =
    let
      val defRef = ref (NONE : string option)
      val prefRef = ref (XmlMap.empty : string XmlMap.map)
      fun applyBind (NONE, uri) =
            defRef := (if size uri = 0 then NONE else SOME uri)
        | applyBind (SOME p, uri) =
            if size uri = 0 then prefRef := XmlMap.remove (!prefRef, p)
            else prefRef := XmlMap.insert (!prefRef, p, uri)
      val () = List.app applyBind inheritedNs
      val () = List.app (fn {prefix, uri} => applyBind (prefix, uri)) (#namespaces elem)
      val prefList = List.map (fn (p, u) => (SOME p, u)) (XmlMap.toList (!prefRef))
    in
      case !defRef of
        SOME u => (NONE, u) :: prefList
      | NONE => prefList
    end
end
