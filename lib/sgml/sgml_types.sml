(* Internal shared grove-ready document AST types for lib/sgml. *)
structure SgmlTypes =
struct
  type attribute = SgmlStream.attr_value

  type 'node element_data = {
    gi : string,
    attributes : attribute list,
    linkAttributes : (string * attribute list) list,
    children : 'node list,
    omittedStart : bool,
    omittedEnd : bool,
    included : bool
  }

  type entity_record = SgmlParser.entity_record

  datatype prolog_item =
      PrologComment of string
    | PrologPI of string

  datatype node =
      Element of node element_data
    | Text of string
    | Sdata of {entityName : string, text : string}
    | ExternalData of string
    | Subdoc of {entityName : string, doc : document_rec}
    | Comment of string
    | PI of string

  and document_rec = DocumentRec of {
    decl : SgmlDecl.decl,
    encoding : Encoding.scheme option,
    baseUri : string option,
    prolog : prolog_item list,
    doctypeName : string option,
    publicId : string option,
    systemId : string option,
    dtd : SgmlDtd.dtd,
    root : node element_data,
    concur : (string * node element_data) list,
    epilog : prolog_item list,
    entityInventory : entity_record list
  }

  type element = node element_data
  type document = document_rec

  fun coalesceNodes (ns : node list) : node list =
    let
      fun flush ([], acc) = acc
        | flush ([s], acc) = if s = "" then acc else Text s :: acc
        | flush (partsRev, acc) = Text (String.concat (List.rev partsRev)) :: acc
      fun loop ([], txtRev, acc) = List.rev (flush (txtRev, acc))
        | loop (Text "" :: rest, txtRev, acc) = loop (rest, txtRev, acc)
        | loop (Text s :: rest, txtRev, acc) = loop (rest, s :: txtRev, acc)
        | loop (n :: rest, txtRev, acc) = loop (rest, [], n :: flush (txtRev, acc))
    in loop (ns, [], [])
    end

  fun attrOf (e : element, name : string) : string option =
    case List.find (fn a => #name a = name orelse Ascii.eqIgnoreCase (#name a, name)) (#attributes e) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun textContent (e : element) : string =
    let
      val buf = CharBuf.new 64
      fun walkNode n =
        case n of
          Text s => CharBuf.pushString (buf, s)
        | Sdata {text, ...} => CharBuf.pushString (buf, text)
        | Element child => List.app walkNode (#children child)
        | _ => ()
      val () = List.app walkNode (#children e)
    in CharBuf.toString buf
    end
end
