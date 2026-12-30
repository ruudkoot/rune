(* MathmlValidate: Multi-profile W3C MathML validator combining embedded
   RELAX NG schemas (lib/relaxng) with semantic arity, <share>, intent/$arg,
   and href checks (docs/plans/lib/mathml.md, M7).

   Implements: MATHML_VALIDATE *)
structure MathmlValidate :> MATHML_VALIDATE =
struct
  structure T = MathmlTypes

  datatype severity = Error | Warning
  type diagnostic = {severity : severity, code : string, path : string, message : string}

  fun isSafeHref (h : string) : bool =
    let
      (* Strip all C0 control characters and spaces per WHATWG URL scheme sanitization *)
      val cleaned =
        String.translate (fn c => if Char.ord c <= 0x20 then "" else String.str (Char.toLower c)) h
    in
      not (String.isPrefix "javascript:" cleaned
           orelse String.isPrefix "vbscript:" cleaned
           orelse String.isPrefix "data:" cleaned)
    end

  fun checkSemantics (prof : T.profile, doc : T.document) : diagnostic list =
    let
      val diags = ref ([] : diagnostic list)
      val maxD = #maxDepth MathmlLimits.defaults
      fun addErr (code, path, msg) = diags := {severity = Error, code = code, path = path, message = msg} :: !diags
      fun addWarn (code, path, msg) = diags := {severity = Warning, code = code, path = path, message = msg} :: !diags

      fun checkHrefAttr (path : string, a : T.common_attrs) =
        case #href a of
          SOME h => if not (isSafeHref h) then addErr ("MML-UNSAFE-HREF", path, "unsafe href scheme: " ^ h) else ()
        | NONE => ()

      val () = checkHrefAttr ("/math", #attrs doc)

      (* Validate <share> targets and absence of cycles *)
      val () =
        (ignore (MathmlContent.expandShares MathmlLimits.defaults doc))
        handle MathmlError.Error {code, message, ...} => addErr (code, "/math", message)

      fun checkIntentStr (path : string, s : string, decls : (string * T.node) list) =
        (let
           val expr = MathmlIntent.parseWith MathmlLimits.defaults s
           val refs = MathmlIntent.referencedArgs expr
         in
           List.app (fn r =>
             if List.exists (fn (nm, _) => nm = r) decls then ()
             else addErr ("MML-INTENT", path, "unresolved intent argument reference $" ^ r)) refs
         end handle MathmlError.Error {message, ...} => addErr ("MML-INTENT", path, message))

      fun checkBvar (d, path, T.Bvar {attrs, var, degree}) =
        (checkHrefAttr (path ^ "/bvar", attrs);
         walk (d + 1, path ^ "/bvar", var);
         case degree of SOME dg => walk (d + 1, path ^ "/bvar/degree", dg) | NONE => ())

      and checkQual (d, path, q) =
        case q of
          T.QualBvar bv => checkBvar (d, path, bv)
        | T.QualLowlimit x => walk (d + 1, path ^ "/lowlimit", x)
        | T.QualUplimit x => walk (d + 1, path ^ "/uplimit", x)
        | T.QualDegree x => walk (d + 1, path ^ "/degree", x)
        | T.QualLogbase x => walk (d + 1, path ^ "/logbase", x)
        | T.QualCondition x => walk (d + 1, path ^ "/condition", x)
        | T.QualDomainOfApp x => walk (d + 1, path ^ "/domainofapplication", x)
        | T.QualMomentAbout x => walk (d + 1, path ^ "/momentabout", x)
        | T.QualInterval (a, b) => (walk (d + 1, path ^ "/interval", a); walk (d + 1, path ^ "/interval", b))

      and checkCell (d, path, T.Mtd {attrs, children, ...}) =
        (checkHrefAttr (path ^ "/mtd", attrs);
         (case #intent attrs of
            SOME s =>
              let val decls = List.concat (List.map (fn c =>
                    let val ca = T.attrsOf c
                        val self = case #arg ca of SOME nm => [(nm, c)] | NONE => []
                        val sub = if Option.isSome (#intent ca) then [] else MathmlIntent.collectDeclaredArgs c
                    in self @ sub end) children)
              in checkIntentStr (path ^ "/mtd", s, decls) end
          | NONE => ());
         List.app (fn c => walk (d + 1, path ^ "/mtd", c)) children)

      and walk (d : int, path : string, n : T.node) =
        if d > maxD then
          addErr ("MML-DEPTH", path, "MathML nesting depth exceeds maxDepth")
        else
          let
            val a = T.attrsOf n
            val () = checkHrefAttr (path, a)
            (* Validate this node's own MathML 4 intent expression and $arg references once *)
            val () =
              case #intent a of
                SOME s => checkIntentStr (path, s, MathmlIntent.collectDeclaredArgs n)
              | NONE => ()
            val isPresOnly = (prof = T.MathmlCore orelse prof = T.Mathml3Presentation)
          in
            case n of
              T.Mfenced {children, ...} =>
                (if prof = T.MathmlCore then
                   addErr ("MML-CORE-MFENCED", path ^ "/mfenced", "<mfenced> is not part of MathML Core (use <mrow> + <mo>)")
                 else ();
                 List.app (fn c => walk (d + 1, path ^ "/mfenced", c)) children)
            | T.Menclose {children, ...} =>
                (if prof = T.MathmlCore then
                   addErr ("MML-CORE-MENCLOSE", path ^ "/menclose", "<menclose> is not part of MathML Core")
                 else ();
                 List.app (fn c => walk (d + 1, path ^ "/menclose", c)) children)
            | T.Maction {children, ...} =>
                (if prof = T.MathmlCore then
                   addWarn ("MML-CORE-MACTION", path ^ "/maction", "<maction> is deprecated in MathML Core")
                 else ();
                 List.app (fn c => walk (d + 1, path ^ "/maction", c)) children)
            | T.Mstack {children, ...} =>
                (if prof = T.MathmlCore then addErr ("MML-CORE-MSTACK", path ^ "/mstack", "<mstack> is not part of MathML Core") else ();
                 List.app (fn c => walk (d + 1, path ^ "/mstack", c)) children)
            | T.Mlongdiv {divisor, result, stackRows, ...} =>
                (if prof = T.MathmlCore then addErr ("MML-CORE-MLONGDIV", path ^ "/mlongdiv", "<mlongdiv> is not part of MathML Core") else ();
                 walk (d + 1, path ^ "/mlongdiv", divisor); walk (d + 1, path ^ "/mlongdiv", result);
                 List.app (fn c => walk (d + 1, path ^ "/mlongdiv", c)) stackRows)
            | T.Msgroup {children, ...} => List.app (fn c => walk (d + 1, path ^ "/msgroup", c)) children
            | T.Msrow {children, ...} => List.app (fn c => walk (d + 1, path ^ "/msrow", c)) children
            | T.Mscarries {children, ...} => List.app (fn c => walk (d + 1, path ^ "/mscarries", c)) children
            | T.Mscarry {children, ...} => List.app (fn c => walk (d + 1, path ^ "/mscarry", c)) children
            | T.Mmultiscripts {base, postScripts, preScripts, ...} =>
                let
                  fun walkPairs ps =
                    List.app (fn (sb, sp) =>
                      (case sb of SOME x => walk (d + 1, path ^ "/mmultiscripts", x) | NONE => ();
                       case sp of SOME y => walk (d + 1, path ^ "/mmultiscripts", y) | NONE => ())) ps
                in
                  walk (d + 1, path ^ "/mmultiscripts", base);
                  walkPairs postScripts;
                  walkPairs preScripts
                end
            | T.Mtable {rows, ...} =>
                List.app (fn r =>
                  case r of
                    T.Mtr {attrs = ra, cells} =>
                      (checkHrefAttr (path ^ "/mtable/mtr", ra);
                       List.app (fn c => checkCell (d + 1, path ^ "/mtable/mtr", c)) cells)
                  | T.Mlabeledtr {attrs = ra, label, cells} =>
                      (if prof = T.MathmlCore then
                         addErr ("MML-CORE-MLABELEDTR", path ^ "/mtable/mlabeledtr", "<mlabeledtr> is not part of MathML Core")
                       else ();
                       checkHrefAttr (path ^ "/mtable/mlabeledtr", ra);
                       checkCell (d + 1, path ^ "/mtable/mlabeledtr", label);
                       List.app (fn c => checkCell (d + 1, path ^ "/mtable/mlabeledtr", c)) cells)) rows
            | T.Cbuiltin {name, ...} =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/" ^ name, "Content MathML element <" ^ name ^ "/> disallowed in presentation profile")
                else if prof = T.Mathml3StrictContent then
                  addErr ("MML-STRICT-PRAGMATIC", path ^ "/" ^ name, "Pragmatic Content element <" ^ name ^ "/> disallowed in Strict Content MathML")
                else ()
            | T.Ccontainer {kind, qualifiers, items, ...} =>
                (if isPresOnly then
                   addErr ("MML-CONTENT-IN-PRES", path ^ "/" ^ kind, "Content MathML container <" ^ kind ^ "> disallowed in presentation profile")
                 else if prof = T.Mathml3StrictContent then
                   addErr ("MML-STRICT-PRAGMATIC", path ^ "/" ^ kind, "Pragmatic Content container <" ^ kind ^ "> disallowed in Strict Content MathML")
                 else ();
                 List.app (fn q => checkQual (d + 1, path ^ "/" ^ kind, q)) qualifiers;
                 List.app (fn c => walk (d + 1, path ^ "/" ^ kind, c)) items)
            | T.Cn {cnType, ...} =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/cn", "<cn> disallowed in presentation profile")
                else if prof = T.Mathml3StrictContent then
                  (case cnType of
                     T.CnInteger => () | T.CnReal => () | T.CnDouble => () | T.CnHexDouble => ()
                   | _ => addErr ("MML-STRICT-PRAGMATIC", path ^ "/cn", "Pragmatic <cn> type disallowed in Strict Content MathML"))
                else ()
            | T.Ci _ =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/ci", "<ci> disallowed in presentation profile")
                else ()
            | T.Cs _ =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/cs", "<cs> disallowed in presentation profile")
                else ()
            | T.Csymbol _ =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/csymbol", "<csymbol> disallowed in presentation profile")
                else ()
            | T.Cshare _ =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/share", "<share> disallowed in presentation profile")
                else ()
            | T.Cbytes _ =>
                if isPresOnly then
                  addErr ("MML-CONTENT-IN-PRES", path ^ "/cbytes", "<cbytes> disallowed in presentation profile")
                else ()
            | T.Cerror {operator = f, args, ...} =>
                (if isPresOnly then
                   addErr ("MML-CONTENT-IN-PRES", path ^ "/cerror", "<cerror> disallowed in presentation profile")
                 else ();
                 walk (d + 1, path ^ "/cerror", f);
                 List.app (fn c => walk (d + 1, path ^ "/cerror", c)) args)
            | T.Capply {operator = f, qualifiers, args, ...} =>
                (if isPresOnly then
                   addErr ("MML-CONTENT-IN-PRES", path ^ "/apply", "<apply> disallowed in presentation profile")
                 else if prof = T.Mathml3StrictContent andalso not (null qualifiers) then
                   addErr ("MML-STRICT-PRAGMATIC", path ^ "/apply", "Pragmatic qualifiers on <apply> disallowed in Strict Content MathML")
                 else ();
                 walk (d + 1, path ^ "/apply", f);
                 List.app (fn q => checkQual (d + 1, path ^ "/apply", q)) qualifiers;
                 List.app (fn c => walk (d + 1, path ^ "/apply", c)) args)
            | T.Cbind {operator = f, bvars, qualifiers, body, ...} =>
                (if isPresOnly then
                   addErr ("MML-CONTENT-IN-PRES", path ^ "/bind", "<bind> disallowed in presentation profile")
                 else if prof = T.Mathml3StrictContent andalso not (null qualifiers) then
                   addErr ("MML-STRICT-PRAGMATIC", path ^ "/bind", "Pragmatic qualifiers on <bind> disallowed in Strict Content MathML")
                 else ();
                 walk (d + 1, path ^ "/bind", f);
                 List.app (fn bv => checkBvar (d + 1, path ^ "/bind", bv)) bvars;
                 List.app (fn q => checkQual (d + 1, path ^ "/bind", q)) qualifiers;
                 walk (d + 1, path ^ "/bind", body))
            | T.Mrow {children, ...} => List.app (fn c => walk (d + 1, path ^ "/mrow", c)) children
            | T.Mfrac {num, den, ...} => (walk (d + 1, path ^ "/mfrac", num); walk (d + 1, path ^ "/mfrac", den))
            | T.Msqrt {children, ...} => List.app (fn c => walk (d + 1, path ^ "/msqrt", c)) children
            | T.Mroot {base, index, ...} => (walk (d + 1, path ^ "/mroot", base); walk (d + 1, path ^ "/mroot", index))
            | T.Mstyle {children, ...} => List.app (fn c => walk (d + 1, path ^ "/mstyle", c)) children
            | T.Merror {children, ...} => List.app (fn c => walk (d + 1, path ^ "/merror", c)) children
            | T.Mpadded {children, ...} => List.app (fn c => walk (d + 1, path ^ "/mpadded", c)) children
            | T.Mphantom {children, ...} => List.app (fn c => walk (d + 1, path ^ "/mphantom", c)) children
            | T.Msub {base, sub, ...} => (walk (d + 1, path ^ "/msub", base); walk (d + 1, path ^ "/msub", sub))
            | T.Msup {base, sup, ...} => (walk (d + 1, path ^ "/msup", base); walk (d + 1, path ^ "/msup", sup))
            | T.Msubsup {base, sub, sup, ...} => (walk (d + 1, path ^ "/msubsup", base); walk (d + 1, path ^ "/msubsup", sub); walk (d + 1, path ^ "/msubsup", sup))
            | T.Munder {base, under, ...} => (walk (d + 1, path ^ "/munder", base); walk (d + 1, path ^ "/munder", under))
            | T.Mover {base, over, ...} => (walk (d + 1, path ^ "/mover", base); walk (d + 1, path ^ "/mover", over))
            | T.Munderover {base, under, over, ...} => (walk (d + 1, path ^ "/munderover", base); walk (d + 1, path ^ "/munderover", under); walk (d + 1, path ^ "/munderover", over))
            | T.Semantics {body, ...} => walk (d + 1, path ^ "/semantics", body)
            | T.RawElem el =>
                if #uri (#name el) = SOME T.nsMathml orelse #uri (#name el) = NONE then
                  addErr ("MML-UNKNOWN-ELEM", path, "unknown MathML element <" ^ #localName (#name el) ^ ">")
                else ()
            | _ => ()
          end
      val () = List.app (fn c => walk (0, "/math", c)) (#body doc)
    in List.rev (!diags) end

  (* Attach default MathML namespace to bare HTML5/no-namespace <math> elements
     while preserving exact raw element arity and structure for RELAX NG validation. *)
  fun attachMathmlNs (xdoc : Xml.document) : Xml.document =
    let
      val root = #root xdoc
    in
      if #localName (#name root) = "math" andalso #uri (#name root) = NONE then
        let
          fun fixElem (el : Xml.element) : Xml.element =
            let
              val q = #name el
              val q' =
                if #uri q = NONE then {uri = SOME T.nsMathml, localName = #localName q, prefix = #prefix q}
                else q
              val children' =
                if #localName q = "annotation-xml" then #children el
                else List.map fixNode (#children el)
            in
              {name = q', namespaces = #namespaces el, attributes = #attributes el, children = children'}
            end
          and fixNode (nd : Xml.node) : Xml.node =
            case nd of
              Xml.Element e => Xml.Element (fixElem e)
            | other => other
        in
          {
            version = #version xdoc,
            encoding = #encoding xdoc,
            standalone = #standalone xdoc,
            baseUri = #baseUri xdoc,
            prolog = #prolog xdoc,
            doctype = #doctype xdoc,
            root = fixElem root,
            epilog = #epilog xdoc
          }
        end
      else xdoc
    end

  fun runRng (prof : T.profile, xdoc : Xml.document) : diagnostic list =
    let
      val schema = MathmlSchemas.getSchema prof
      val res = RelaxNg.validateDocument schema (attachMathmlNs xdoc)
    in
      List.map (fn e => {
        severity = Error,
        code = "MML-RNG-" ^ #code e,
        path = #path e,
        message = #message e
      }) (#errors res)
    end

  fun validate (prof : T.profile) (doc : T.document) : diagnostic list =
    let
      val xdoc =
        case #xmlDoc doc of
          SOME xd => xd
        | NONE => MathmlXml.toXml {namespaceMode = MathmlXml.DefaultNamespace} doc
    in runRng (prof, xdoc) @ checkSemantics (prof, doc) end

  fun validateXml (prof : T.profile) (xdoc : Xml.document) : diagnostic list =
    let
      val rngErrs = runRng (prof, xdoc)
      val semErrs =
        (checkSemantics (prof, MathmlXml.parseXml MathmlLimits.defaults xdoc))
        handle MathmlError.Error {code, message, ...} => [{severity = Error, code = code, path = "/math", message = message}]
    in rngErrs @ semErrs end

  fun isValid prof doc =
    not (List.exists (fn d => #severity d = Error) (validate prof doc))
end
