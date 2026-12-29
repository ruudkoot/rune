(* HTML DOM types, constants, and pure inspection helper functions.
   Implements immutable DOM representation conforming to WHATWG HTML Living Standard. *)

structure HtmlDom =
struct
  (* XML namespace URI classification for HTML, SVG, and MathML elements. *)
  datatype namespace =
      HtmlNs
    | SvgNs
    | MathMlNs

  (* Namespace classification for element attributes. *)
  datatype attr_ns =
      NoNs
    | XmlNs
    | XmlnsNs
    | XlinkNs

  (* An attribute on an HTML, SVG, or MathML element. *)
  type attribute = {
    ns : attr_ns,
    prefix : string option,
    localName : string,
    value : string
  }

  (* Document quirks mode determined during doctype processing. *)
  datatype quirks_mode =
      NoQuirks
    | LimitedQuirks
    | Quirks

  (* Document type declaration information. *)
  type doctype = {
    name : string option,
    publicId : string option,
    systemId : string option
  }

  (* Generic element data parameterized over its child node type. *)
  type 'node element_data = {
    ns : namespace,
    tag : string,
    attributes : attribute list,
    children : 'node list,
    templateContent : 'node list option
  }

  (* A processing instruction, `<?target data?>`.

     The parser makes one of `<?` followed by a target of ASCII letters,
     digits, `-` and `_` (the first not a digit or `-`), other than `xml` and
     `xml-stylesheet` (WHATWG 13.2.5.72 to 13.2.5.76). *)
  type processing_instruction = {target : string, data : string}

  (* A node inside an HTML element's content or document fragment. *)
  datatype node =
      Element of node element_data
    | Text of string
    | Comment of string
    | ProcessingInstruction of processing_instruction

  (* An HTML element node. *)
  type element = node element_data

  (* A top-level node in an HTML document. *)
  datatype doc_node =
      DocDoctype of doctype
    | DocComment of string
    | DocProcessingInstruction of processing_instruction
    | DocElement of element

  (* A complete parsed HTML document. *)
  type document = {
    quirks : quirks_mode,
    encoding : Encoding.scheme,
    baseUri : string option,
    nodes : doc_node list
  }

  (* Result of parsing an HTML document, pairing the document with syntax errors. *)
  type parse_result = {
    document : document,
    errors : HtmlPos.error list
  }

  (* Result of parsing an HTML fragment, pairing child nodes with syntax errors. *)
  type fragment_result = {
    nodes : node list,
    errors : HtmlPos.error list
  }

  (* ---- Constants ---- *)

  val htmlNamespace = "http://www.w3.org/1999/xhtml"
  val svgNamespace = "http://www.w3.org/2000/svg"
  val mathMlNamespace = "http://www.w3.org/1998/Math/MathML"
  val xlinkNamespace = "http://www.w3.org/1999/xlink"

  fun namespaceUri HtmlNs = htmlNamespace
    | namespaceUri SvgNs = svgNamespace
    | namespaceUri MathMlNs = mathMlNamespace

  (* ---- Inspection Helpers ---- *)

  fun doctypeOf ({nodes, ...} : document) : doctype option =
    let
      fun find [] = NONE
        | find (DocDoctype dt :: _) = SOME dt
        | find (_ :: rest) = find rest
    in
      find nodes
    end

  fun rootElement ({nodes, ...} : document) : element option =
    let
      fun find [] = NONE
        | find (DocElement el :: _) = SOME el
        | find (_ :: rest) = find rest
    in
      find nodes
    end

  fun headElement (doc : document) : element option =
    case rootElement doc of
        NONE => NONE
      | SOME root =>
          let
            fun find [] = NONE
              | find (Element el :: rest) =
                  if #tag el = "head" andalso #ns el = HtmlNs then SOME el
                  else find rest
              | find (_ :: rest) = find rest
          in
            find (#children root)
          end

  fun bodyElement (doc : document) : element option =
    case rootElement doc of
        NONE => NONE
      | SOME root =>
          let
            fun find [] = NONE
              | find (Element el :: rest) =
                  if (#tag el = "body" orelse #tag el = "frameset") andalso #ns el = HtmlNs then SOME el
                  else find rest
              | find (_ :: rest) = find rest
          in
            find (#children root)
          end

  fun collectTextInto (buf : CharBuf.t, initStack : node list list) : unit =
    let
      fun loop [] = ()
        | loop ([] :: rest) = loop rest
        | loop ((Text s :: siblings) :: rest) =
            (CharBuf.pushString (buf, s); loop (siblings :: rest))
        | loop ((Comment _ :: siblings) :: rest) = loop (siblings :: rest)
        | loop ((ProcessingInstruction _ :: siblings) :: rest) = loop (siblings :: rest)
        | loop ((Element {children, ...} :: siblings) :: rest) =
            loop (children :: siblings :: rest)
    in
      loop initStack
    end

  fun textContent (Text s) = s
    | textContent (Comment _) = ""
    | textContent (ProcessingInstruction _) = ""
    | textContent (Element {children, ...}) =
        let
          val buf = CharBuf.new 64
        in
          collectTextInto (buf, [children]);
          CharBuf.toString buf
        end

  fun elementText ({children, ...} : element) : string =
    let
      val buf = CharBuf.new 64
    in
      collectTextInto (buf, [children]);
      CharBuf.toString buf
    end

  fun titleText (doc : document) : string option =
    case headElement doc of
        SOME head =>
          let
            fun find [] = NONE
              | find (Element el :: rest) =
                  if #tag el = "title" andalso #ns el = HtmlNs then SOME (elementText el)
                  else find rest
              | find (_ :: rest) = find rest
          in
            find (#children head)
          end
      | NONE =>
          (case rootElement doc of
               NONE => NONE
             | SOME root =>
                 let
                   fun loop [] = NONE
                     | loop ([] :: rest) = loop rest
                     | loop ((Element el :: sibs) :: rest) =
                         if #tag el = "title" andalso #ns el = HtmlNs then SOME (elementText el)
                         else loop (#children el :: sibs :: rest)
                     | loop ((_ :: sibs) :: rest) = loop (sibs :: rest)
                 in
                   loop [#children root]
                 end)

  fun getAttr ({ns, attributes, ...} : element, name : string) : string option =
    let
      val lowerName = if ns = HtmlNs then HtmlTables.lowerStr name else name
      fun matches (a : attribute) =
        let val attrName = if ns = HtmlNs then HtmlTables.lowerStr (#localName a) else #localName a
        in attrName = lowerName end
    in
      case List.find matches attributes of
          SOME a => SOME (#value a)
        | NONE => NONE
    end

  fun getAttrNs ({ns, attributes, ...} : element, targetNs : attr_ns, name : string) : string option =
    let
      val lowerName = if ns = HtmlNs then HtmlTables.lowerStr name else name
      fun matches (a : attribute) =
        #ns a = targetNs andalso
        (let val attrName = if ns = HtmlNs then HtmlTables.lowerStr (#localName a) else #localName a
         in attrName = lowerName end)
    in
      case List.find matches attributes of
          SOME a => SOME (#value a)
        | NONE => NONE
    end

  fun hasAttr (el : element, name : string) : bool =
    Option.isSome (getAttr (el, name))

  fun classes (el : element) : string list =
    case getAttr (el, "class") of
        NONE => []
      | SOME s =>
          String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012") s

  fun hasClass (el : element, cls : string) : bool =
    List.exists (fn c => c = cls) (classes el)
end
