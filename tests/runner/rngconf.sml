(* Pure-SML ISO/IEC 19757-2 RELAX NG Conformance & Multi-Engine Differential
   Runner (docs/plans/lib/relaxng.md, M9).
   Run via `bin/rune-external rngconf [OPTIONS]`:
     --no-oracle            Offline deterministic conformance checks only
     --require-oracles      Fail if live jing / xmllint oracles are missing
     --spectest PATH        James Clark's official spectest.xml (385 testCases)
     --compacttest PATH     James Clark's official compacttest.xml (87 testCases)
     --jing-bin PATH        Explicit path to jing binary (default: jing on PATH)
     --xmllint-bin PATH     Explicit path to xmllint binary (default: xmllint on PATH)
     --real-schemas-dir DIR Directory containing ODF 1.3 / relaxng / xhtml .rnc schemas
     --docbook-rng PATH     Explicit path to docbook.rng (15,580 lines)
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure RngConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false

  fun writeText (p : string, s : string) : unit =
    let val outs = TextIO.openOut p
        val () = (TextIO.output (outs, s); TextIO.closeOut outs) handle e => (TextIO.closeOut outs; raise e)
    in () end

  fun readText (p : string) : string =
    let val ins = TextIO.openIn p
        val s = TextIO.inputAll ins handle e => (TextIO.closeIn ins; raise e)
        val () = TextIO.closeIn ins
    in s end

  fun rmFile p = (OS.FileSys.remove p) handle OS.SysErr _ => ()

  fun mkTmp suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in "/tmp/opencode/rngconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix end

  fun whichBin (name : string) : string option =
    let
      val outF = mkTmp ".which"
      val st = OS.Process.system ("command -v " ^ shQuote name ^ " > " ^ shQuote outF ^ " 2>/dev/null")
      val res =
        if OS.Process.isSuccess st andalso exists outF then
          let
            val s = readText outF
            val n = size s
            fun strip i = if i > 0 andalso (String.sub (s, i - 1) = #"\n" orelse String.sub (s, i - 1) = #"\r") then strip (i - 1) else i
            val t = String.substring (s, 0, strip n)
          in if t = "" then NONE else SOME t end
        else NONE
      val () = rmFile outF
    in res end

  fun childElems (e : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element c => SOME c | _ => NONE) (#children e)

  fun firstChildElem (e : Xml.element) : Xml.element option =
    case childElems e of c :: _ => SOME c | [] => NONE

  fun attrOf (e : Xml.element, name : string) : string option =
    case List.find (fn a => #localName (#name a) = name) (#attributes e) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun textOf (e : Xml.element) : string =
    let
      fun collect (Xml.Text s, acc) = s :: acc
        | collect (Xml.Element c, acc) = List.foldl collect acc (#children c)
        | collect (_, acc) = acc
    in String.concat (List.rev (List.foldl collect [] (#children e))) end

  fun wrapElemAsDoc (baseUri : string option, e : Xml.element) : Xml.document =
    {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
     baseUri = baseUri, prolog = [], doctype = NONE, root = e, epilog = []}

  (* ---- Tier 1: Offline Golden & Self-Validation (runs in make check!) ---- *)

  val miniSelfRngRnc =
    "default namespace rng = \"http://relaxng.org/ns/structure/1.0\"\n" ^
    "datatypes xsd = \"http://www.w3.org/2001/XMLSchema-datatypes\"\n" ^
    "start = pat\n" ^
    "common = attribute ns { xsd:string }?, attribute datatypeLibrary { xsd:anyURI }?\n" ^
    "pat = element element { common, (attribute name { xsd:QName } | nc), pat+ }\n" ^
    "    | element attribute { common, (attribute name { xsd:QName } | nc), pat? }\n" ^
    "    | element group | interleave | choice | optional | zeroOrMore | oneOrMore | list | mixed { common, pat+ }\n" ^
    "    | element ref | parentRef { common, attribute name { xsd:NCName } }\n" ^
    "    | element empty | text | notAllowed { common }\n" ^
    "    | element value { common, attribute type { xsd:NCName }?, xsd:string }\n" ^
    "    | element data { common, attribute type { xsd:NCName }, element param { common, attribute name { xsd:NCName }, xsd:string }*, element except { common, pat+ }? }\n" ^
    "    | element grammar { common, (element start { common, attribute combine { \"choice\" | \"interleave\" }?, pat } | element define { common, attribute name { xsd:NCName }, attribute combine { \"choice\" | \"interleave\" }?, pat+ })* }\n" ^
    "nc = element name { common, xsd:QName }\n" ^
    "   | element anyName { common, element except { common, nc+ }? }\n" ^
    "   | element nsName { common, element except { common, nc+ }? }\n" ^
    "   | element choice { common, nc+ }\n"

  fun runOfflineGolden () : string * bool * string =
    let
      val fails = ref ([] : string list)
      val passed = ref 0
      fun assert (name, ok) =
        if ok then passed := !passed + 1 else fails := name :: !fails

      (* 1. Self-validation: mini RELAX NG schema validates its own converted .rng XML! *)
      val selfS = RelaxNg.compileCompactString RngConfig.default miniSelfRngRnc
      val selfRngDoc = RngCompact.compactToXml {baseUri = NONE} miniSelfRngRnc
      val () = assert ("self-validate relaxng schema", #valid (RelaxNg.validateDocument selfS selfRngDoc))

      (* 2. Section 4.4 untyped <value> uses token + "" even under XSD datatypeLibrary *)
      val s44 = RelaxNg.compileXmlString RngConfig.default
        "<element name='a' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><value>foo bar</value></element>"
      val () = assert ("sec 4.4 untyped value token ws", #valid (RelaxNg.validateString s44 "<a>  foo\tbar  </a>"))

      (* 3. Section 4.8 unprefixed <attribute name='x'/> defaults to ns='' *)
      val s48 = RelaxNg.compileXmlString RngConfig.default
        "<element name='a' ns='urn:ns' xmlns='http://relaxng.org/ns/structure/1.0'><attribute name='x'/><empty/></element>"
      val () = assert ("sec 4.8 attr no ns inherit",
        #valid (RelaxNg.validateString s48 "<a xmlns='urn:ns' x='1'/>")
        andalso not (#valid (RelaxNg.validateString s48 "<a xmlns='urn:ns' xmlns:p='urn:ns' p:x='1'/>")))

      (* 4. Section 4.9/6.2.8 QName <value> uses RELAX NG ns attr for default namespace *)
      val sQName = RelaxNg.compileXmlString RngConfig.default
        "<element name='e:a' xmlns:e='urn:e' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><value type='QName' ns='urn:q'>item</value></element>"
      val () = assert ("sec 6.2.8 QName value ns",
        #valid (RelaxNg.validateString sQName "<e:a xmlns:e='urn:e' xmlns:p='urn:q'>p:item</e:a>")
        andalso #valid (RelaxNg.validateString sQName "<e:a xmlns:e='urn:e' xmlns='urn:q'>item</e:a>")
        andalso not (#valid (RelaxNg.validateString sQName "<e:a xmlns:e='urn:e'>item</e:a>")))

      (* 5. Section 7.1-7.4 static restrictions *)
      fun rejRng rng =
        (ignore (RelaxNg.compileXmlString RngConfig.default rng); false)
        handle RelaxNg.SchemaError _ => true
      val rngNs = "xmlns='http://relaxng.org/ns/structure/1.0'"
      val xsdDt = "datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'"
      val () = assert ("sec 7.1 start//empty", rejRng ("<empty " ^ rngNs ^ "/>"))
      val () = assert ("sec 7.1 list//interleave", rejRng ("<element name='a' " ^ rngNs ^ "><list><interleave><value>x</value><value>y</value></interleave></list></element>"))
      val () = assert ("sec 7.1 oneOrMore//group//attr", rejRng ("<element name='a' " ^ rngNs ^ "><oneOrMore><group><attribute><anyName/></attribute><element name='b'><empty/></element></group></oneOrMore></element>"))
      val () = assert ("sec 7.2 Simple+Complex", rejRng ("<element name='a' " ^ rngNs ^ " " ^ xsdDt ^ "><data type='int'/><element name='b'><empty/></element></element>"))
      val () = assert ("sec 7.3 dup attr in group", rejRng ("<element name='a' " ^ rngNs ^ "><attribute name='k'/><attribute name='k'/></element>"))
      val () = assert ("sec 7.3 nsName attr outside oneOrMore", rejRng ("<element name='a' " ^ rngNs ^ "><attribute><nsName ns='urn:a'/></attribute></element>"))
      val () = assert ("sec 4.16 xmlns attr ban", rejRng ("<element name='a' " ^ rngNs ^ "><attribute name='xmlns'/></element>"))
      val () = assert ("sec 7.4 interleave elem overlap", rejRng ("<element name='a' " ^ rngNs ^ "><interleave><element name='b'><empty/></element><element name='b'><empty/></element></interleave></element>"))
      val () = assert ("sec 7.4 interleave double text", rejRng ("<element name='a' " ^ rngNs ^ "><interleave><text/><text/></interleave></element>"))

      (* 6. XSD ENTITY with DTD NDATA unparsed entity *)
      val sEnt = RelaxNg.compileXmlString RngConfig.default
        "<element name='img' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><attribute name='src'><data type='ENTITY'/></attribute></element>"
      val () = assert ("XSD ENTITY NDATA valid",
        #valid (RelaxNg.validateString sEnt "<!DOCTYPE img [<!NOTATION png SYSTEM 'png'><!ENTITY pic SYSTEM 'p.png' NDATA png>]><img src='pic'/>"))
      val () = assert ("XSD ENTITY undeclared rejected",
        not (#valid (RelaxNg.validateString sEnt "<img src='pic'/>")))

      (* 7. Compact Syntax \x{H+} + bidirectional .rng <-> .rnc *)
      val rncEsc = "\\x{65}lement box { attribute w { xsd:int { minInclusive = \"1\" } }, \"a\\x{A}b\" }"
      val sEsc = RelaxNg.compileCompactString RngConfig.default rncEsc
      val rncRt = RngCompact.xmlToCompact (RngCompact.compactToXml {baseUri = NONE} rncEsc)
      val sEscRt = RelaxNg.compileCompactString RngConfig.default rncRt
      val () = assert ("Compact \\x{H+} & round-trip",
        #valid (RelaxNg.validateString sEsc "<box w='3'>a\nb</box>")
        andalso #valid (RelaxNg.validateString sEscRt "<box w='3'>a\nb</box>")
        andalso not (#valid (RelaxNg.validateString sEscRt "<box w='0'>a\nb</box>")))

      (* 8. DTD Compatibility 1.0 a:defaultValue + ID/IDREF/IDREFS *)
      val dtdCfg = RngConfig.withDtdCompatibility true RngConfig.default
      val sDtd = RelaxNg.compileXmlString dtdCfg
        "<element name='g' xmlns='http://relaxng.org/ns/structure/1.0' xmlns:a='http://relaxng.org/ns/compatibility/annotations/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><optional><attribute name='v' a:defaultValue='2'/></optional><oneOrMore><element name='n'><attribute name='id'><data type='ID'/></attribute><optional><attribute name='to'><data type='IDREF'/></attribute></optional></element></oneOrMore></element>"
      val vrDtd = RelaxNg.validateDocument sDtd (Xml.parse "<g><n id='a' to='b'/><n id='b'/></g>")
      val augOk = case #augmented vrDtd of SOME d => String.isSubstring "v=\"2\"" (Xml.toString d) | NONE => false
      val () = assert ("DTD Compat defaultValue + ID/IDREF",
        #valid vrDtd andalso augOk
        andalso not (#valid (RelaxNg.validateString sDtd "<g><n id='a'/><n id='a'/></g>"))
        andalso not (#valid (RelaxNg.validateString sDtd "<g><n id='a' to='missing'/></g>")))

      (* 9. Comment/PI coalescing across integer & list content *)
      val sCoal = RelaxNg.compileCompactString RngConfig.default "element r { element n { xsd:int }, element xs { list { xsd:int+ } } }"
      val () = assert ("comment/PI coalescing",
        #valid (RelaxNg.validateString sCoal "<r><n>1<!-- a -->2<?pi x?>3</n><xs>10<!-- b --> 20 30</xs></r>"))
    in
      case List.rev (!fails) of
        [] => ("PASS", true, Int.toString (!passed) ^ "/" ^ Int.toString (!passed) ^ " offline golden RELAX NG checks")
      | fs => ("FAIL", false, "failed: " ^ String.concatWith ", " fs)
    end

  (* ---- Tier 2: James Clark's Official spectest.xml & compacttest.xml ---- *)

  fun collectResources (prefix : string, el : Xml.element, acc : (string * Xml.element) list ref) : unit =
    List.app (fn ch =>
      let val loc = #localName (#name ch)
      in
        if loc = "resource" then
          (case (attrOf (ch, "name"), firstChildElem ch) of
             (SOME nm, SOME body) =>
               let val path = if prefix = "" then nm else prefix ^ "/" ^ nm
               in acc := (path, body) :: !acc end
           | _ => ())
        else if loc = "dir" then
          (case attrOf (ch, "name") of
             SOME nm =>
               let val p' = if prefix = "" then nm else prefix ^ "/" ^ nm
               in collectResources (p', ch, acc) end
           | NONE => ())
        else ()
      end) (childElems el)

  fun runSpectest (specPathOpt : string option, compactPathOpt : string option) : string * bool * string =
    case (specPathOpt, compactPathOpt) of
      (NONE, NONE) => ("SKIP", true, "no --spectest / --compacttest path supplied")
    | _ =>
        let
          val pass = ref 0
          val fail = ref 0
          val failsRev = ref ([] : string list)
          fun recFail msg = (fail := !fail + 1; if length (!failsRev) < 10 then failsRev := msg :: !failsRev else ())
          fun recPass () = pass := !pass + 1

          val () =
            case specPathOpt of
              NONE => ()
            | SOME p =>
                if not (exists p) then recFail ("missing spectest file: " ^ p)
                else
                  let
                    val doc = Xml.parseFile XmlConfig.default p
                    val tcIdx = ref 0
                    fun visit (el : Xml.element) =
                      List.app (fn ch =>
                        let val loc = #localName (#name ch)
                        in
                          if loc = "testSuite" then visit ch
                          else if loc = "testCase" then
                            let
                              val idx = !tcIdx + 1
                              val () = tcIdx := idx
                              val resList = ref ([] : (string * Xml.element) list)
                              val () = collectResources ("", ch, resList)
                              val base = "http://spectest.local/"
                              fun resolver uri =
                                let val rel = if String.isPrefix base uri then String.extract (uri, size base, NONE) else uri
                                in
                                  case List.find (fn (k, _) => k = rel) (!resList) of
                                    SOME (_, re) => SOME (RngConfig.ResolvedXml (wrapElemAsDoc (SOME (base ^ rel), re)))
                                  | NONE => NONE
                                end
                              val cfg = RngConfig.withBaseUri (SOME (base ^ "test.rng"))
                                          (RngConfig.withSchemaResolver resolver RngConfig.default)
                              val kids = childElems ch
                            in
                              case List.find (fn c => #localName (#name c) = "incorrect") kids of
                                SOME incEl =>
                                  (case firstChildElem incEl of
                                     NONE => ()
                                   | SOME se =>
                                       let val ok = (ignore (RelaxNg.compileXmlDocument cfg (wrapElemAsDoc (SOME (base ^ "test.rng"), se))); false)
                                                    handle RelaxNg.SchemaError _ => true
                                       in if ok then recPass () else recFail ("spectest#" ^ Int.toString idx ^ " incorrect accepted") end)
                              | NONE =>
                                  (case List.find (fn c => #localName (#name c) = "correct") kids of
                                     NONE => ()
                                   | SOME corEl =>
                                       (case firstChildElem corEl of
                                          NONE => ()
                                        | SOME se =>
                                            let
                                              val sOpt =
                                                (SOME (RelaxNg.compileXmlDocument cfg (wrapElemAsDoc (SOME (base ^ "test.rng"), se))))
                                                handle RelaxNg.SchemaError {code, message, ...} =>
                                                  (recFail ("spectest#" ^ Int.toString idx ^ " correct rejected: [" ^ code ^ "] " ^ message); NONE)
                                            in
                                              case sOpt of
                                                NONE => ()
                                              | SOME s =>
                                                  (recPass ();
                                                   List.app (fn vEl =>
                                                     case firstChildElem vEl of
                                                       NONE => ()
                                                     | SOME ie =>
                                                         if #valid (RelaxNg.validateDocument s (wrapElemAsDoc (NONE, ie))) then recPass ()
                                                         else recFail ("spectest#" ^ Int.toString idx ^ " valid rejected"))
                                                     (List.filter (fn c => #localName (#name c) = "valid") kids);
                                                   List.app (fn ivEl =>
                                                     case firstChildElem ivEl of
                                                       NONE => ()
                                                     | SOME ie =>
                                                         if not (#valid (RelaxNg.validateDocument s (wrapElemAsDoc (NONE, ie)))) then recPass ()
                                                         else recFail ("spectest#" ^ Int.toString idx ^ " invalid accepted"))
                                                     (List.filter (fn c => #localName (#name c) = "invalid") kids))
                                            end))
                            end
                          else ()
                        end) (childElems el)
                  in visit (#root doc) end

          val () =
            case compactPathOpt of
              NONE => ()
            | SOME p =>
                if not (exists p) then recFail ("missing compacttest file: " ^ p)
                else
                  let
                    val doc = Xml.parseFile XmlConfig.default p
                    val tcIdx = ref 0
                    fun visit (el : Xml.element) =
                      List.app (fn ch =>
                        if #localName (#name ch) = "testSuite" then visit ch
                        else if #localName (#name ch) = "testCase" then
                          let
                            val idx = !tcIdx + 1
                            val () = tcIdx := idx
                          in
                            case List.find (fn c => #localName (#name c) = "compact") (childElems ch) of
                              NONE => ()
                            | SOME compEl =>
                                let
                                  val ck = childElems compEl
                                  val base = "http://compacttest.local/"
                                  val resMap =
                                    List.mapPartial (fn c =>
                                      if #localName (#name c) = "resource" then
                                        Option.map (fn nm => (nm, textOf c)) (attrOf (c, "name"))
                                      else NONE) ck
                                  fun resolver uri =
                                    let val rel = if String.isPrefix base uri then String.extract (uri, size base, NONE) else uri
                                    in
                                      case List.find (fn (k, _) => k = rel) resMap of
                                        SOME (_, src) => SOME (RngConfig.ResolvedCompact {source = src, baseUri = SOME (base ^ rel)})
                                      | NONE => NONE
                                    end
                                  val cfg = RngConfig.withBaseUri (SOME (base ^ "test.rnc"))
                                              (RngConfig.withSchemaResolver resolver RngConfig.default)
                                in
                                  case List.find (fn c => #localName (#name c) = "incorrect") ck of
                                    SOME incEl =>
                                      let val ok = (ignore (RelaxNg.compileCompactString cfg (textOf incEl)); false)
                                                   handle RelaxNg.SchemaError _ => true
                                      in if ok then recPass () else recFail ("compacttest#" ^ Int.toString idx ^ " incorrect accepted") end
                                  | NONE =>
                                      (case List.find (fn c => #localName (#name c) = "correct") ck of
                                         NONE => ()
                                       | SOME corEl =>
                                           (let
                                              val ast = RngCompact.parseString {baseUri = SOME (base ^ "test.rnc")} (textOf corEl)
                                              val _ = RngXml.parseDocument (RngXml.toXmlDocument ast)
                                            in recPass () end
                                            handle RelaxNg.SchemaError {code, message, ...} =>
                                              recFail ("compacttest#" ^ Int.toString idx ^ " correct rejected: [" ^ code ^ "] " ^ message)))
                                end
                          end
                        else ()) (childElems el)
                  in visit (#root doc) end
        in
          if !fail = 0 then
            ("PASS", true, Int.toString (!pass) ^ "/" ^ Int.toString (!pass) ^ " official spectest/compacttest checks")
          else
            ("FAIL", false, Int.toString (!pass) ^ " pass, " ^ Int.toString (!fail) ^ " fail: " ^ String.concatWith "; " (List.rev (!failsRev)))
        end

  (* ---- Tier 3: Live Jing & libxml2 (xmllint --relaxng) Differential Parity ---- *)

  fun runJingXmllint (jingOpt : string option, xmllintOpt : string option, reqOracles : bool)
      : string * bool * string =
    let
      val jingBin = case jingOpt of SOME p => if exists p then SOME p else NONE | NONE => whichBin "jing"
      val xmlBin = case xmllintOpt of SOME p => if exists p then SOME p else NONE | NONE => whichBin "xmllint"
    in
      case (jingBin, xmlBin) of
        (NONE, NONE) =>
          if reqOracles then ("FAIL", false, "neither jing nor xmllint available")
          else ("SKIP", true, "neither jing nor xmllint installed")
      | _ =>
          let
            val cases : (string * bool * string * string) list = [
              (* (label, isCompact, schema, instance) *)
              ("interleave-valid", false,
               "<element name='r' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><interleave><element name='a'><data type='int'/></element><element name='b'><text/></element></interleave></element>",
               "<r><b>hi</b><a>42</a></r>"),
              ("interleave-invalid", false,
               "<element name='r' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><interleave><element name='a'><data type='int'/></element><element name='b'><text/></element></interleave></element>",
               "<r><b>hi</b><a>notint</a></r>"),
              ("list-valid", false,
               "<element name='pts' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><list><oneOrMore><data type='double'/></oneOrMore></list></element>",
               "<pts>1.5 2.0 -3.25</pts>"),
              ("list-invalid", false,
               "<element name='pts' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><list><oneOrMore><data type='double'/></oneOrMore></list></element>",
               "<pts>1.5 nope</pts>"),
              ("data-except-valid", false,
               "<element name='n' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><data type='integer'><except><value type='integer'>0</value></except></data></element>",
               "<n>7</n>"),
              ("data-except-invalid", false,
               "<element name='n' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><data type='integer'><except><value type='integer'>0</value></except></data></element>",
               "<n>00</n>"),
              ("comment-coalesce", false,
               "<element name='n' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'><data type='integer'/></element>",
               "<n>12<!-- mid -->34</n>"),
              ("ns-wildcard-valid", false,
               "<element name='r' ns='urn:a' xmlns='http://relaxng.org/ns/structure/1.0'><zeroOrMore><element><anyName><except><nsName ns='urn:a'/></except></anyName><empty/></element></zeroOrMore></element>",
               "<r xmlns='urn:a'><x xmlns='urn:b'/></r>"),
              ("ns-wildcard-invalid", false,
               "<element name='r' ns='urn:a' xmlns='http://relaxng.org/ns/structure/1.0'><zeroOrMore><element><anyName><except><nsName ns='urn:a'/></except></anyName><empty/></element></zeroOrMore></element>",
               "<r xmlns='urn:a'><x/></r>"),
              ("compact-valid", true,
               "default namespace = \"urn:c\"\nelement doc { attribute v { xsd:int }, (element p { text } | element hr { empty })+ }",
               "<doc xmlns='urn:c' v='1'><p>hello</p><hr/></doc>"),
              ("compact-invalid", true,
               "default namespace = \"urn:c\"\nelement doc { attribute v { xsd:int }, (element p { text } | element hr { empty })+ }",
               "<doc xmlns='urn:c' v='1'/>"),
              ("recursive-valid", false,
               "<grammar xmlns='http://relaxng.org/ns/structure/1.0'><start><ref name='node'/></start><define name='node'><element name='n'><zeroOrMore><ref name='node'/></zeroOrMore></element></define></grammar>",
               "<n><n><n/></n><n/></n>")
            ]
            val diffs = ref ([] : string list)
            val checked = ref 0

            fun runOne (label, isCompact, schemaSrc, instXml) =
              let
                val s =
                  if isCompact then RelaxNg.compileCompactString RngConfig.default schemaSrc
                  else RelaxNg.compileXmlString RngConfig.default schemaSrc
                val runeOk = #valid (RelaxNg.validateString s instXml)
                val xFile = mkTmp ".xml"
                val () = writeText (xFile, instXml)

                val () =
                  case jingBin of
                    NONE => ()
                  | SOME jb =>
                      let
                        val sFile = mkTmp (if isCompact then ".rnc" else ".rng")
                        val () = writeText (sFile, schemaSrc)
                        val flag = if isCompact then " -c " else " "
                        val st = OS.Process.system (shQuote jb ^ flag ^ shQuote sFile ^ " " ^ shQuote xFile ^ " >/dev/null 2>&1")
                        val jingOk = OS.Process.isSuccess st
                        val () = rmFile sFile
                      in
                        checked := !checked + 1;
                        if runeOk = jingOk then ()
                        else diffs := (label ^ " (Rune=" ^ Bool.toString runeOk ^ ", Jing=" ^ Bool.toString jingOk ^ ")") :: !diffs
                      end

                val () =
                  case (xmlBin, isCompact) of
                    (SOME xb, false) =>
                      let
                        val sFile = mkTmp ".rng"
                        val () = writeText (sFile, schemaSrc)
                        val st = OS.Process.system (shQuote xb ^ " --noout --relaxng " ^ shQuote sFile ^ " " ^ shQuote xFile ^ " >/dev/null 2>&1")
                        val xmlOk = OS.Process.isSuccess st
                        val () = rmFile sFile
                      in
                        checked := !checked + 1;
                        if runeOk = xmlOk then ()
                        else diffs := (label ^ " (Rune=" ^ Bool.toString runeOk ^ ", xmllint=" ^ Bool.toString xmlOk ^ ")") :: !diffs
                      end
                  | _ => ()

                val () = rmFile xFile
              in () end

            val () = List.app runOne cases
          in
            case List.rev (!diffs) of
              [] => ("PASS", true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked) ^ " live Jing & xmllint differential checks match 100%")
            | ds => ("FAIL", false, "diverged: " ^ String.concatWith "; " ds)
          end
    end

  (* ---- Tier 4: Real-World Giant Schemas (ODF 1.3 6414-line .rnc, DocBook 5 15580-line .rng, XHTML, XSLT) ---- *)

  fun runRealSchemas (dirOpt : string option, dbOpt : string option, jingOpt : string option)
      : string * bool * string =
    let
      val sDir =
        case dirOpt of
          SOME d => if isDir d then SOME d else NONE
        | NONE => if isDir "/usr/share/emacs/29.3/etc/schema" then SOME "/usr/share/emacs/29.3/etc/schema" else NONE
      val dbPath =
        case dbOpt of
          SOME p => if exists p then SOME p else NONE
        | NONE =>
            let val p = "/usr/share/xml/docbook/stylesheet/docbook-xsl/slides/schema/relaxng/docbook.rng"
            in if exists p then SOME p else NONE end
      val jingBin = case jingOpt of SOME p => if exists p then SOME p else NONE | NONE => whichBin "jing"
    in
      case (sDir, dbPath) of
        (NONE, NONE) => ("SKIP", true, "no system ODF/DocBook schemas found (pass --real-schemas-dir / --docbook-rng)")
      | _ =>
          let
            val fails = ref ([] : string list)
            val checked = ref 0
            fun check (lbl, ok) = if ok then checked := !checked + 1 else fails := lbl :: !fails

            val () =
              case sDir of
                NONE => ()
              | SOME d =>
                  let
                    val cfg = RngConfig.withDirectoryResolver d RngConfig.default
                    (* 1. Self-validate official relaxng.rnc against its own .rng conversion *)
                    val rngPath = d ^ "/relaxng.rnc"
                    val () =
                      if exists rngPath then
                        let
                          val rs = RelaxNg.compileFile cfg rngPath
                          val selfXml = RngXml.toString (RngCompact.parseFile rngPath)
                        in
                          check ("relaxng.rnc self-validate", #valid (RelaxNg.validateString rs selfXml))
                        end
                      else ()

                    (* 2. Compile 30-file modular xhtml.rnc, xslt.rnc, rdfxml.rnc *)
                    val () =
                      List.app (fn nm =>
                        let val p = d ^ "/" ^ nm
                        in if exists p then (ignore (RelaxNg.compileFile cfg p); check (nm ^ " compile", true)) else () end)
                        ["xhtml.rnc", "xslt.rnc", "rdfxml.rnc", "od-manifest-schema-v1.2-os.rnc"]

                    (* 3. Compile & validate REAL OASIS ODF 1.3 OpenDocument-schema-v1.3.rnc (6,414 lines!) *)
                    val odfPath = d ^ "/OpenDocument-schema-v1.3.rnc"
                    val () =
                      if exists odfPath then
                        let
                          val odfS = RelaxNg.compileFile cfg odfPath
                          val sampleOdf =
                            "<office:document-content" ^
                            " xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'" ^
                            " xmlns:text='urn:oasis:names:tc:opendocument:xmlns:text:1.0'" ^
                            " office:version='1.3'>" ^
                            "  <office:body><office:text><text:p>Hello OASIS ODF 1.3 from Rune RELAX NG!</text:p></office:text></office:body>" ^
                            "</office:document-content>"
                          val badOdf =
                            "<office:document-content" ^
                            " xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'" ^
                            " office:version='1.3'>" ^
                            "  <office:body><office:bogus/></office:body>" ^
                            "</office:document-content>"
                          val rGood = #valid (RelaxNg.validateString odfS sampleOdf)
                          val rBad = not (#valid (RelaxNg.validateString odfS badOdf))
                          val () = check ("ODF 1.3 valid document-content", rGood)
                          val () = check ("ODF 1.3 invalid document-content rejected", rBad)
                          val () =
                            case jingBin of
                              NONE => ()
                            | SOME jb =>
                                let
                                  val xf = mkTmp ".xml"
                                  val () = writeText (xf, sampleOdf)
                                  val jOk = OS.Process.isSuccess (OS.Process.system (shQuote jb ^ " -i -c " ^ shQuote odfPath ^ " " ^ shQuote xf ^ " >/dev/null 2>&1"))
                                  val () = rmFile xf
                                in check ("ODF 1.3 parity with live Jing", rGood = jOk) end
                        in () end
                      else ()
                  in () end

            val () =
              case dbPath of
                NONE => ()
              | SOME p =>
                  let
                    val dbS = RelaxNg.compileFile RngConfig.default p
                    val sampleDb =
                      "<article xmlns='http://docbook.org/ns/docbook' version='5.0'>" ^
                      "  <title>Rune RELAX NG</title>" ^
                      "  <para>Validated against 15,580-line DocBook 5 RELAX NG schema.</para>" ^
                      "</article>"
                    val rDb = #valid (RelaxNg.validateString dbS sampleDb)
                    val () = check ("DocBook 5 (15580 lines) valid article", rDb)
                    val () =
                      case jingBin of
                        NONE => ()
                      | SOME jb =>
                          let
                            val xf = mkTmp ".xml"
                            val () = writeText (xf, sampleDb)
                            val jOk = OS.Process.isSuccess (OS.Process.system (shQuote jb ^ " " ^ shQuote p ^ " " ^ shQuote xf ^ " >/dev/null 2>&1"))
                            val () = rmFile xf
                          in check ("DocBook 5 parity with live Jing", rDb = jOk) end
                  in () end
          in
            case List.rev (!fails) of
              [] => ("PASS", true, Int.toString (!checked) ^ "/" ^ Int.toString (!checked) ^ " giant real-world schema checks (ODF 1.3, DocBook 5, XHTML, XSLT, relaxng.rnc)")
            | fs => ("FAIL", false, "failed: " ^ String.concatWith ", " fs)
          end
    end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val specPath = ref (NONE : string option)
      val compactPath = ref (NONE : string option)
      val jingBin = ref (NONE : string option)
      val xmlBin = ref (NONE : string option)
      val realDir = ref (NONE : string option)
      val dbPath = ref (NONE : string option)
      val onlyGroup = ref (NONE : string option)
      val listMode = ref false

      fun parse [] = ()
        | parse ("--no-oracle" :: r) = (noOracle := true; parse r)
        | parse ("--require-oracles" :: r) = (reqOracles := true; parse r)
        | parse ("--spectest" :: p :: r) = (specPath := SOME p; parse r)
        | parse ("--compacttest" :: p :: r) = (compactPath := SOME p; parse r)
        | parse ("--jing-bin" :: p :: r) = (jingBin := SOME p; parse r)
        | parse ("--xmllint-bin" :: p :: r) = (xmlBin := SOME p; parse r)
        | parse ("--real-schemas-dir" :: d :: r) = (realDir := SOME d; parse r)
        | parse ("--docbook-rng" :: p :: r) = (dbPath := SOME p; parse r)
        | parse ("--only" :: g :: r) = (onlyGroup := SOME g; parse r)
        | parse ("--list" :: r) = (listMode := true; parse r)
        | parse (other :: _) = raise Fail ("rngconf: unknown option " ^ other)

      val () = parse args
      val groups = ["offline-golden", "spectest", "oracle-jing-xmllint", "real-schemas"]
      fun want g = case !onlyGroup of NONE => true | SOME x => x = g
    in
      if !listMode then
        List.app (fn g => print (g ^ "\n")) groups
      else
        let
          val passCount = ref 0
          val failCount = ref 0
          val skipCount = ref 0
          fun report (grp, tag, ok, msg) =
            (print (tag ^ " rngconf/" ^ grp ^ ": " ^ msg ^ "\n");
             if tag = "SKIP" then skipCount := !skipCount + 1
             else if ok then passCount := !passCount + 1
             else failCount := !failCount + 1)

          val () =
            if want "offline-golden" then
              let val (t, ok, m) = runOfflineGolden () in report ("offline-golden", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "spectest" then
              let val (t, ok, m) = runSpectest (!specPath, !compactPath) in report ("spectest", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "oracle-jing-xmllint" then
              let val (t, ok, m) = runJingXmllint (!jingBin, !xmlBin, !reqOracles) in report ("oracle-jing-xmllint", t, ok, m) end
            else ()
          val () =
            if not (!noOracle) andalso want "real-schemas" then
              let val (t, ok, m) = runRealSchemas (!realDir, !dbPath, !jingBin) in report ("real-schemas", t, ok, m) end
            else ()

          val total = !passCount + !failCount
          val status = if !failCount = 0 then "PASS" else "FAIL"
        in
          print (status ^ " rngconf: " ^ Int.toString (!passCount) ^ "/" ^ Int.toString total ^
                 " pass, " ^ Int.toString (!failCount) ^ " fail, " ^ Int.toString (!skipCount) ^ " skip\n");
          TextIO.flushOut TextIO.stdOut;
          if !failCount > 0 then Posix.Process.exit 0w1 else ()
        end
    end
end
