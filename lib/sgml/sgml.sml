(* Grove-ready ISO 8879 SGML tree builder, inspection, emission, ESIS, RAST,
   Pretty, and XML bridges. *)
structure Sgml : SGML =
struct
  type attribute = SgmlTypes.attribute
  type 'node element_data = 'node SgmlTypes.element_data
  type entity_record = SgmlTypes.entity_record
  datatype prolog_item = datatype SgmlTypes.prolog_item
  datatype node = datatype SgmlTypes.node
  datatype document_rec = datatype SgmlTypes.document_rec
  type element = SgmlTypes.element
  type document = SgmlTypes.document

  datatype tag_style = datatype SgmlEmit.tag_style
  type write_config = SgmlEmit.write_config
  val defaultWriteConfig = SgmlEmit.defaultWriteConfig
  val toString = SgmlEmit.toString
  val write = SgmlEmit.write
  val toBytes = SgmlEmit.toBytes
  val writeFile = SgmlEmit.writeFile

  datatype role = datatype SgmlEmit.role
  type pretty_config = SgmlEmit.pretty_config
  val defaultPrettyConfig = SgmlEmit.defaultPrettyConfig
  val toDoc = SgmlEmit.toDoc
  val pretty = SgmlEmit.pretty
  val prettyWith = SgmlEmit.prettyWith

  val toEsis = SgmlEsis.toEsis
  val parseEsis = SgmlEsis.parseEsis
  val toRast = SgmlRast.toRast

  type xml_bridge_config = SgmlXml.xml_bridge_config
  val defaultXmlBridgeConfig = SgmlXml.defaultXmlBridgeConfig
  val toXml = SgmlXml.toXml
  val fromXml = SgmlXml.fromXml

  (* Build a complete grove-ready `Sgml.document` from an `SgmlParser.reader`. *)
  fun buildFromReader (r : SgmlParser.reader) : document =
    let
      type frame = {
        gi : string,
        attributes : attribute list,
        linkAttributes : (string * attribute list) list,
        omittedStart : bool,
        included : bool,
        childrenRev : node list
      }
      type doc_acc = {
        decl : SgmlDecl.decl ref,
        doctypeName : string option ref,
        publicId : string option ref,
        systemId : string option ref,
        dtd : SgmlDtd.dtd ref,
        prologRev : prolog_item list ref,
        epilogRev : prolog_item list ref,
        stack : frame list ref,
        rootOpt : element option ref,
        concurStacks : frame list StringMap.map ref,
        concurRoots : (string * element) list ref
      }
      fun newAcc () : doc_acc = {
        decl = ref (!(#decl r)),
        doctypeName = ref NONE,
        publicId = ref NONE,
        systemId = ref NONE,
        dtd = ref SgmlDtd.empty,
        prologRev = ref [],
        epilogRev = ref [],
        stack = ref [],
        rootOpt = ref NONE,
        concurStacks = ref StringMap.empty,
        concurRoots = ref []
      }
      val docStack = ref [("", newAcc ())]
      fun curAcc () = #2 (hd (!docStack))

      fun pushChild (acc : doc_acc, nd : node) =
        case !(#stack acc) of
          f :: rest =>
            #stack acc := {
              gi = #gi f, attributes = #attributes f, linkAttributes = #linkAttributes f,
              omittedStart = #omittedStart f, included = #included f,
              childrenRev = nd :: #childrenRev f
            } :: rest
        | [] => ()

      fun pushConcurChild (acc : doc_acc, nd : node) =
        #concurStacks acc := StringMap.map (fn stk =>
          case stk of
            f :: rest => {
              gi = #gi f, attributes = #attributes f, linkAttributes = #linkAttributes f,
              omittedStart = #omittedStart f, included = #included f,
              childrenRev = nd :: #childrenRev f
            } :: rest
          | [] => []) (!(#concurStacks acc))

      fun finishAcc (acc : doc_acc) : document =
        let
          val root =
            case !(#rootOpt acc) of
              SOME e => e
            | NONE =>
                raise SgmlInput.mkError (SgmlPos.Validity, "NO-ROOT", "document has no root element",
                                         SgmlConfig.sourceNameOf (#cfg r), SgmlPos.start, [])
        in
          DocumentRec {
            decl = !(#decl acc),
            encoding = !(#detectedEncoding r),
            baseUri = SgmlConfig.baseUriOf (#cfg r),
            prolog = List.rev (!(#prologRev acc)),
            doctypeName = !(#doctypeName acc),
            publicId = !(#publicId acc),
            systemId = !(#systemId acc),
            dtd = !(#dtd acc),
            root = root,
            concur = List.rev (!(#concurRoots acc)),
            epilog = List.rev (!(#epilogRev acc)),
            entityInventory = List.rev (!(#entityInventory r))
          }
        end

      fun onEvent (ev, _) =
        let val acc = curAcc ()
        in
          case ev of
            SgmlParser.SgmlDeclEvent d => #decl acc := d
          | SgmlParser.Doctype {name, publicId, systemId, dtd} =>
              if not (isSome (!(#doctypeName acc))) then
                (#doctypeName acc := SOME name;
                 #publicId acc := publicId;
                 #systemId acc := systemId;
                 #dtd acc := dtd)
              else ()
          | SgmlParser.Linktype _ => ()
          | SgmlParser.StartElement {gi, concurDoctype = NONE, attributes, linkAttributes, omitted, included, ...} =>
              let val f : frame = {
                gi = gi, attributes = attributes, linkAttributes = linkAttributes,
                omittedStart = omitted, included = included, childrenRev = []
              }
              in #stack acc := f :: !(#stack acc)
              end
          | SgmlParser.StartElement {gi, concurDoctype = SOME cd, attributes, linkAttributes, omitted, included, ...} =>
              let
                val f : frame = {
                  gi = gi, attributes = attributes, linkAttributes = linkAttributes,
                  omittedStart = omitted, included = included, childrenRev = []
                }
                val stk = Option.getOpt (StringMap.find (!(#concurStacks acc), cd), [])
              in #concurStacks acc := StringMap.insert (!(#concurStacks acc), cd, f :: stk)
              end
          | SgmlParser.EndElement {concurDoctype = NONE, omitted, ...} =>
              (case !(#stack acc) of
                 f :: rest =>
                   let
                     val elem : element = {
                       gi = #gi f, attributes = #attributes f,
                       linkAttributes = #linkAttributes f,
                       children = SgmlTypes.coalesceNodes (List.rev (#childrenRev f)),
                       omittedStart = #omittedStart f,
                       omittedEnd = omitted,
                       included = #included f
                     }
                   in
                     #stack acc := rest;
                     if null rest then #rootOpt acc := SOME elem
                     else pushChild (acc, Element elem)
                   end
               | [] => ())
          | SgmlParser.EndElement {concurDoctype = SOME cd, omitted, ...} =>
              (case Option.getOpt (StringMap.find (!(#concurStacks acc), cd), []) of
                 f :: rest =>
                   let
                     val elem : element = {
                       gi = #gi f, attributes = #attributes f,
                       linkAttributes = #linkAttributes f,
                       children = SgmlTypes.coalesceNodes (List.rev (#childrenRev f)),
                       omittedStart = #omittedStart f,
                       omittedEnd = omitted,
                       included = #included f
                     }
                   in
                     #concurStacks acc := StringMap.insert (!(#concurStacks acc), cd, rest);
                     if null rest then
                       #concurRoots acc := (cd, elem) :: !(#concurRoots acc)
                     else
                       (case rest of
                          pf :: prest =>
                            #concurStacks acc := StringMap.insert (!(#concurStacks acc), cd, {
                              gi = #gi pf, attributes = #attributes pf,
                              linkAttributes = #linkAttributes pf,
                              omittedStart = #omittedStart pf, included = #included pf,
                              childrenRev = Element elem :: #childrenRev pf
                            } :: prest)
                        | [] => ())
                   end
               | [] => ())
          | SgmlParser.Characters {text, ignorable} =>
              if ignorable then ()
              else (pushChild (acc, Text text); pushConcurChild (acc, Text text))
          | SgmlParser.Sdata sd =>
              (pushChild (acc, Sdata sd); pushConcurChild (acc, Sdata sd))
          | SgmlParser.ExternalDataEntity nm => pushChild (acc, ExternalData nm)
          | SgmlParser.SubdocStart nm => docStack := (nm, newAcc ()) :: !docStack
          | SgmlParser.SubdocEnd _ =>
              (case !docStack of
                 (nm, subAcc) :: parentStack =>
                   let val subDoc = finishAcc subAcc
                   in
                     docStack := parentStack;
                     pushChild (curAcc (), Subdoc {entityName = nm, doc = subDoc})
                   end
               | [] => ())
          | SgmlParser.Comment c =>
              if null (!(#stack acc)) then
                if isSome (!(#rootOpt acc)) then #epilogRev acc := PrologComment c :: !(#epilogRev acc)
                else #prologRev acc := PrologComment c :: !(#prologRev acc)
              else pushChild (acc, Comment c)
          | SgmlParser.PI p =>
              if null (!(#stack acc)) then
                if isSome (!(#rootOpt acc)) then #epilogRev acc := PrologPI p :: !(#epilogRev acc)
                else #prologRev acc := PrologPI p :: !(#prologRev acc)
              else pushChild (acc, PI p)
          | _ => ()
        end

      val () = SgmlParser.app onEvent r
      (* Sync final decl & governing DTD (e.g. if DTDDECL or inline decl updated it). *)
      val topAcc = curAcc ()
      val () = #decl topAcc := !(#decl r)
      val () =
        case !(#governing r) of
          SOME g => #dtd topAcc := SgmlDtdRep.wrap (#dtd g)
        | NONE => ()
    in
      finishAcc topAcc
    end

  fun parseWith cfg s = buildFromReader (SgmlParser.fromString cfg s)
  fun parse s = parseWith SgmlConfig.default s
  fun parseBytes cfg bv = buildFromReader (SgmlParser.fromBytes cfg bv)
  fun parseBinStream cfg ins = buildFromReader (SgmlParser.fromBinStream cfg ins)

  fun parseFile cfg path =
    let
      val cfg' = SgmlConfig.withSourceName (SOME path)
                   (case SgmlConfig.baseUriOf cfg of
                      SOME _ => cfg
                    | NONE => SgmlConfig.withBaseUri (SOME path) cfg)
      val bytes =
        (case #maxInputBytes (SgmlConfig.limitsOf cfg') of
           SOME lim => FileIo.readBytesBounded (IntInf.fromInt lim, path)
         | NONE => FileIo.readBytes path)
        handle FileIo.FileTooLarge {path = p, limit} =>
          raise SgmlInput.mkError (SgmlPos.Limit, "LIMIT-INPUT-BYTES",
            "SGML file '" ^ p ^ "' exceeded maxInputBytes limit of " ^ IntInf.toString limit ^ " bytes",
            SOME p, {byteOffset = limit, bitOffset = 0, line = 0, column = 0}, [])
    in
      parseBytes cfg' bytes
    end

  fun declOf (DocumentRec d) = #decl d
  fun dtdOf (DocumentRec d) = #dtd d
  fun rootOf (DocumentRec d) = #root d
  fun concurOf (DocumentRec d) = #concur d
  fun entityInventoryOf (DocumentRec d) = #entityInventory d
  val attrOf = SgmlTypes.attrOf
  val textContent = SgmlTypes.textContent

  fun equal (d1, d2) = toEsis d1 = toEsis d2
end
