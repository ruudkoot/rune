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
    let val l = Ascii.toLower (Ascii.trim h)
    in
      not (String.isPrefix "javascript:" l orelse String.isPrefix "vbscript:" l orelse String.isPrefix "data:" l)
    end

  fun checkSemantics (prof : T.profile, doc : T.document) : diagnostic list =
    let
      val diags = ref ([] : diagnostic list)
      fun addErr (code, path, msg) = diags := {severity = Error, code = code, path = path, message = msg} :: !diags
      fun addWarn (code, path, msg) = diags := {severity = Warning, code = code, path = path, message = msg} :: !diags

      (* Validate <share> targets and absence of cycles *)
      val () =
        (ignore (MathmlContent.expandShares MathmlLimits.defaults doc))
        handle MathmlError.Error {code, message, ...} => addErr (code, "/math", message)

      fun walk (path : string, n : T.node) =
        let
          val a = T.attrsOf n
          val () =
            case #href a of
              SOME h => if not (isSafeHref h) then addErr ("MML-UNSAFE-HREF", path, "unsafe href scheme: " ^ h) else ()
            | NONE => ()
          (* Validate MathML 4 intent expressions and $arg references *)
          val () =
            List.app (fn msg => addErr ("MML-INTENT", path, msg))
              (case #intent a of
                 SOME _ => MathmlIntent.validateNode MathmlLimits.defaults n
               | NONE => [])
        in
          case n of
            T.Mfenced {children, ...} =>
              (if prof = T.MathmlCore then
                 addErr ("MML-CORE-MFENCED", path ^ "/mfenced", "<mfenced> is not part of MathML Core (use <mrow> + <mo>)")
               else ();
               List.app (fn c => walk (path ^ "/mfenced", c)) children)
          | T.Menclose {children, ...} =>
              (if prof = T.MathmlCore then
                 addErr ("MML-CORE-MENCLOSE", path ^ "/menclose", "<menclose> is not part of MathML Core")
               else ();
               List.app (fn c => walk (path ^ "/menclose", c)) children)
          | T.Maction {children, ...} =>
              (if prof = T.MathmlCore then
                 addWarn ("MML-CORE-MACTION", path ^ "/maction", "<maction> is deprecated in MathML Core")
               else ();
               List.app (fn c => walk (path ^ "/maction", c)) children)
          | T.Mstack {children, ...} =>
              (if prof = T.MathmlCore then addErr ("MML-CORE-MSTACK", path ^ "/mstack", "<mstack> is not part of MathML Core") else ();
               List.app (fn c => walk (path ^ "/mstack", c)) children)
          | T.Mlongdiv {divisor, result, stackRows, ...} =>
              (if prof = T.MathmlCore then addErr ("MML-CORE-MLONGDIV", path ^ "/mlongdiv", "<mlongdiv> is not part of MathML Core") else ();
               walk (path ^ "/mlongdiv", divisor); walk (path ^ "/mlongdiv", result);
               List.app (fn c => walk (path ^ "/mlongdiv", c)) stackRows)
          | T.Cbuiltin {name, ...} =>
              if prof = T.MathmlCore orelse prof = T.Mathml3Presentation then
                addErr ("MML-CONTENT-IN-PRES", path ^ "/" ^ name, "Content MathML element <" ^ name ^ "/> disallowed in presentation profile")
              else if prof = T.Mathml3StrictContent then
                addErr ("MML-STRICT-PRAGMATIC", path ^ "/" ^ name, "Pragmatic Content element <" ^ name ^ "/> disallowed in Strict Content MathML")
              else ()
          | T.Ccontainer {kind, items, ...} =>
              (if prof = T.MathmlCore orelse prof = T.Mathml3Presentation then
                 addErr ("MML-CONTENT-IN-PRES", path ^ "/" ^ kind, "Content MathML container <" ^ kind ^ "> disallowed in presentation profile")
               else if prof = T.Mathml3StrictContent then
                 addErr ("MML-STRICT-PRAGMATIC", path ^ "/" ^ kind, "Pragmatic Content container <" ^ kind ^ "> disallowed in Strict Content MathML")
               else ();
               List.app (fn c => walk (path ^ "/" ^ kind, c)) items)
          | T.Cn _ =>
              if prof = T.MathmlCore orelse prof = T.Mathml3Presentation then
                addErr ("MML-CONTENT-IN-PRES", path ^ "/cn", "<cn> disallowed in presentation profile")
              else ()
          | T.Ci _ =>
              if prof = T.MathmlCore orelse prof = T.Mathml3Presentation then
                addErr ("MML-CONTENT-IN-PRES", path ^ "/ci", "<ci> disallowed in presentation profile")
              else ()
          | T.Capply {operator = f, args, ...} =>
              (if prof = T.MathmlCore orelse prof = T.Mathml3Presentation then
                 addErr ("MML-CONTENT-IN-PRES", path ^ "/apply", "<apply> disallowed in presentation profile")
               else ();
               walk (path ^ "/apply", f); List.app (fn c => walk (path ^ "/apply", c)) args)
          | T.Cbind {operator = f, body, ...} => (walk (path ^ "/bind", f); walk (path ^ "/bind", body))
          | T.Mrow {children, ...} => List.app (fn c => walk (path ^ "/mrow", c)) children
          | T.Mfrac {num, den, ...} => (walk (path ^ "/mfrac", num); walk (path ^ "/mfrac", den))
          | T.Msqrt {children, ...} => List.app (fn c => walk (path ^ "/msqrt", c)) children
          | T.Mroot {base, index, ...} => (walk (path ^ "/mroot", base); walk (path ^ "/mroot", index))
          | T.Mstyle {children, ...} => List.app (fn c => walk (path ^ "/mstyle", c)) children
          | T.Merror {children, ...} => List.app (fn c => walk (path ^ "/merror", c)) children
          | T.Mpadded {children, ...} => List.app (fn c => walk (path ^ "/mpadded", c)) children
          | T.Mphantom {children, ...} => List.app (fn c => walk (path ^ "/mphantom", c)) children
          | T.Msub {base, sub, ...} => (walk (path ^ "/msub", base); walk (path ^ "/msub", sub))
          | T.Msup {base, sup, ...} => (walk (path ^ "/msup", base); walk (path ^ "/msup", sup))
          | T.Msubsup {base, sub, sup, ...} => (walk (path ^ "/msubsup", base); walk (path ^ "/msubsup", sub); walk (path ^ "/msubsup", sup))
          | T.Munder {base, under, ...} => (walk (path ^ "/munder", base); walk (path ^ "/munder", under))
          | T.Mover {base, over, ...} => (walk (path ^ "/mover", base); walk (path ^ "/mover", over))
          | T.Munderover {base, under, over, ...} => (walk (path ^ "/munderover", base); walk (path ^ "/munderover", under); walk (path ^ "/munderover", over))
          | T.Semantics {body, ...} => walk (path ^ "/semantics", body)
          | T.RawElem el =>
              if #uri (#name el) = SOME T.nsMathml orelse #uri (#name el) = NONE then
                addErr ("MML-UNKNOWN-ELEM", path, "unknown MathML element <" ^ #localName (#name el) ^ ">")
              else ()
          | _ => ()
        end
      val () = List.app (fn c => walk ("/math", c)) (#body doc)
    in List.rev (!diags) end

  fun runRng (prof : T.profile, xdoc : Xml.document) : diagnostic list =
    let
      (* Ensure default MathML namespace is attached if parsed from bare HTML5 fragment *)
      val schema = MathmlSchemas.getSchema prof
      val res = RelaxNg.validateDocument schema xdoc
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
          SOME xd =>
            if #uri (#name (#root xd)) = SOME T.nsMathml then xd
            else MathmlXml.toXml {namespaceMode = MathmlXml.DefaultNamespace} doc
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
