(* Primary ISO/IEC 19757-2 RELAX NG facade compiling XML (.rng) and Compact
   (.rnc) schemas and running hash-consed memoized Brzozowski derivative
   validation (docs/plans/lib/relaxng.md, M4).

   Implements: RELAX_NG *)
structure RelaxNg :> RELAX_NG =
struct
  structure A = RngAst
  structure S = RngSimplify
  structure DC = RngDtdCompat
  structure D = RngDeriv

  type schema = D.compiled_schema

  exception SchemaError = A.SchemaError

  type validation_error = D.validation_error
  type validation_result = D.validation_result

  fun compileAst (cfg : RngConfig.config) (doc : A.schema_doc) : schema =
    let
      val doc' =
        case (#baseUri doc, RngConfig.baseUriOf cfg) of
          (NONE, SOME bu) =>
            {defaultNs = #defaultNs doc, namespaces = #namespaces doc, datatypes = #datatypes doc,
             baseUri = SOME bu, pattern = #pattern doc}
        | _ => doc
      val sg = S.simplify (cfg, doc')
      val compat =
        if RngConfig.dtdCompatibilityOf cfg then
          (case DC.checkWithConfig cfg doc' of
             Xsd.Ok ci => ci
           | Xsd.Err msgs =>
               raise SchemaError {
                 code = "RNG-DTD-COMPAT",
                 message = String.concatWith "; " msgs,
                 span = NONE
               })
        else DC.empty
    in
      D.compile (cfg, sg, compat)
    end

  fun compileXmlDocument (cfg : RngConfig.config) (doc : Xml.document) : schema =
    compileAst cfg (RngXml.parseDocument doc)

  fun compileXmlString (cfg : RngConfig.config) (s : string) : schema =
    let
      val xc = XmlConfig.withBaseUri (RngConfig.baseUriOf cfg) (RngConfig.xmlConfigOf cfg)
      val r = XmlStream.fromString xc s
    in
      compileAst cfg (RngXml.parseStream {baseUri = RngConfig.baseUriOf cfg} r)
    end

  fun compileCompactString (cfg : RngConfig.config) (s : string) : schema =
    compileAst cfg (RngCompact.parseString {baseUri = RngConfig.baseUriOf cfg} s)

  fun compileFile (cfg : RngConfig.config) (path : string) : schema =
    let
      val absPath = (OS.FileSys.fullPath path) handle OS.SysErr _ => path
      val bu = SOME ("file://" ^ absPath)
      val cfg' =
        case RngConfig.baseUriOf cfg of
          SOME _ => cfg
        | NONE => RngConfig.withBaseUri bu cfg
      val isCompact = String.isSuffix ".rnc" path
      val ast =
        if isCompact then RngCompact.parseFile path
        else
          let
            val xc = XmlConfig.withBaseUri (RngConfig.baseUriOf cfg') (RngConfig.xmlConfigOf cfg')
            val () =
              case #maxInputBytes (XmlConfig.limitsOf xc) of
                NONE => ()
              | SOME lim =>
                  let val fszOpt = (SOME (OS.FileSys.fileSize path)) handle OS.SysErr _ => NONE
                  in
                    case fszOpt of
                      SOME sz =>
                        if Position.> (sz, Position.fromInt lim) then
                          raise SchemaError {code = "RNG-LIMIT-SIZE", message = "RELAX NG schema file exceeds maxInputBytes", span = NONE}
                        else ()
                    | NONE => ()
                  end
            val bv = FileIo.readBytes path
              handle IO.Io {name, ...} => raise SchemaError {code = "RNG-IO", message = "Cannot open RELAX NG file '" ^ name ^ "'", span = NONE}
                   | OS.SysErr (msg, _) => raise SchemaError {code = "RNG-IO", message = "Cannot open RELAX NG file '" ^ path ^ "': " ^ msg, span = NONE}
          in
            RngXml.parseStream {baseUri = RngConfig.baseUriOf cfg'} (XmlStream.fromBytes xc bv)
          end
    in
      compileAst cfg' ast
    end

  fun simplifiedXml (cs : schema) : Xml.document =
    S.toSimplifiedXml (#simpleGrammar cs)

  fun formatError (e : validation_error) : string =
    let
      val loc =
        case #span e of
          SOME sp => XmlPos.formatPos (#startPos sp) ^ ": "
        | NONE => ""
      val exp =
        if null (#expected e) then ""
        else " (expected: " ^ String.concatWith ", " (#expected e) ^ ")"
    in
      loc ^ "[" ^ #code e ^ "] " ^ #path e ^ ": " ^ #message e ^ exp
    end

  fun validateDocument (cs : schema) (doc : Xml.document) : validation_result =
    D.validateDocument (cs, doc)

  fun validateStream (cs : schema) (reader : XmlStream.reader) : validation_result =
    D.validateStream (cs, reader)

  fun validateString (cs : schema) (s : string) : validation_result =
    let
      val xc = RngConfig.xmlConfigOf (#config cs)
    in
      if RngConfig.applyDefaultValuesOf (#config cs) then
        let
          val doc = Xml.parseWith xc s
        in
          D.validateDocument (cs, doc)
        end
        handle XmlPos.XmlError e =>
          {valid = false,
           errors = [{code = #code e, message = XmlPos.formatError e, expected = [], span = SOME (#span e), path = "/"}],
           warnings = [],
           augmented = NONE}
      else
        D.validateStream (cs, XmlStream.fromString xc s)
    end

  fun validateBytes (cs : schema) (bv : Word8Vector.vector) : validation_result =
    let
      val xc = RngConfig.xmlConfigOf (#config cs)
    in
      if RngConfig.applyDefaultValuesOf (#config cs) then
        let
          val doc = Xml.parseBytes xc bv
        in
          D.validateDocument (cs, doc)
        end
        handle XmlPos.XmlError e =>
          {valid = false,
           errors = [{code = #code e, message = XmlPos.formatError e, expected = [], span = SOME (#span e), path = "/"}],
           warnings = [],
           augmented = NONE}
      else
        D.validateStream (cs, XmlStream.fromBytes xc bv)
    end

  fun validateFile (cs : schema) (path : string) : validation_result =
    let
      val xc = RngConfig.xmlConfigOf (#config cs)
      val ins = BinIO.openIn path
      val res =
        (D.validateStream (cs, XmlStream.fromBinStream xc ins)
         before BinIO.closeIn ins)
        handle e => (BinIO.closeIn ins handle _ => (); raise e)
    in
      res
    end
    handle IO.Io {name, ...} =>
      {valid = false,
       errors = [{code = "RNG-IO", message = "Cannot open XML file '" ^ name ^ "'", expected = [], span = NONE, path = "/"}],
       warnings = [],
       augmented = NONE}

  fun validateXdmNode (cs : schema) (node : Xdm.node) : validation_result =
    D.validateXdmNode (cs, node)
end
