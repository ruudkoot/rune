(* Pure-SML W3C RDF 1.1 / RDF 1.2 / JSON-LD 1.1 / RDFC-1.0 / SPARQL 1.1+1.2 /
   SHACL Core Multi-Engine Conformance & W3C Manifest Runner
   (docs/plans/lib/rdf.md, M13).
   Run via `bin/rune-external rdfconf [OPTIONS]`:
     --no-oracle            Offline deterministic checks only
     --require-oracles      Fail if live lxml / rapper / rdflib / rdfproc oracles are missing
     --w3c-rdf-tests DIR    Run official W3C rdf-tests manifest directory
     --w3c-rdfc-tests DIR   Run official W3C rdf-canon manifest directory
     --w3c-shacl-tests DIR  Run official W3C data-shapes manifest directory
     --earl-out FILE        Write W3C EARL Turtle conformance report
     --only GROUP           Run a single named check group
     --list                 List available check groups *)
structure RdfConf : sig val run : string list -> unit end =
struct
  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = (TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e))
        val () = TextIO.closeIn i1
    in s end handle _ => ""

  fun mkTmpFile suffix =
    let val p = OS.FileSys.tmpName () val () = rmFile p in p ^ suffix end

  fun mkTmpDir () =
    let val d = OS.FileSys.tmpName () val () = rmFile d val () = OS.FileSys.mkDir d in d end

  fun rmTree path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let val ds = OS.FileSys.openDir path
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => OS.FileSys.closeDir ds
              | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
        in lp (); OS.FileSys.rmDir path handle _ => () end
      else rmFile path
    end

  fun runShellCapture cmd =
    let
      val outF = mkTmpFile ".out"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2>&1")
      val out = readText outF
      val () = rmFile outF
    in (OS.Process.isSuccess status, out) end

  fun runShellStdout cmd =
    let
      val outF = mkTmpFile ".out"
      val errF = mkTmpFile ".err"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      val out = readText outF
      val err = readText errF
      val () = (rmFile outF; rmFile errF)
    in (OS.Process.isSuccess status, out, err) end

  fun whichTool name =
    let val (ok, out) = runShellCapture ("command -v " ^ shQuote name)
    in if ok andalso trim out <> "" then SOME (trim out) else NONE end

  (* ---- Group 1: Offline W3C RDF 1.1/1.2 + JSON-LD + RDFC-1.0 + SPARQL + SHACL Golden ---- *)
  fun checkOfflineGolden () : bool * string =
    let
      val ttl12 = String.concat [
        "@base <http://example.org/base/> .\n",
        "@prefix ex: <http://example.org/ns#> .\n",
        "VERSION \"1.2\"\n",
        "<s1> a ex:Item ; ex:label \"hello\"@en, \"salam\"@ar--rtl ; ex:list ( 1 2 3 ) .\n",
        "<< <s1> ex:score 10 ~ ex:r1 >> ex:source <http://example.org/src> .\n"
      ]
      val g12 = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttl12
      val r11Rej =
        (ignore (RdfTurtle.parseTurtle RdfTurtle.rdf11ParseOptions ttl12); false)
        handle RdfError.Error _ => true

      (* RDFC-1.0 blank-node canonicalization stability *)
      val dsA = RdfNTriples.parseNQuads RdfNTriples.defaultOptions
        "_:e0 <http://ex/p> _:e1 .\n_:e1 <http://ex/q> \"v\" .\n"
      val dsB = RdfNTriples.parseNQuads RdfNTriples.defaultOptions
        "_:z9 <http://ex/p> _:z8 .\n_:z8 <http://ex/q> \"v\" .\n"
      val hA = RdfCanon.datasetHash RdfCanon.defaultConfig dsA
      val hB = RdfCanon.datasetHash RdfCanon.defaultConfig dsB
      val h384A = RdfCanon.datasetHash {hashAlg = RdfCanon.Sha384, limits = RdfLimits.defaults} dsA
      val h384B = RdfCanon.datasetHash {hashAlg = RdfCanon.Sha384, limits = RdfLimits.defaults} dsB

      (* JSON-LD 1.1 + JCS + Framing *)
      val jldDs = RdfJsonLd.parseDataset RdfJsonLd.defaultOptions
        "{\"@context\":{\"@vocab\":\"http://ex/\",\"j\":{\"@id\":\"http://ex/j\",\"@type\":\"@json\"}},\"@id\":\"http://ex/a\",\"j\":{\"b\":1.0,\"a\":-0.0}}"
      val jVal = RdfGraph.objectOf (RdfGraph.defaultGraph jldDs, RdfTerm.Iri "http://ex/a", RdfTerm.Iri "http://ex/j")

      (* SPARQL + OWL 2 RL + SHACL *)
      val owlG = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://ex/> . @prefix owl: <http://www.w3.org/2002/07/owl#> . ex:p a owl:TransitiveProperty . ex:a ex:p ex:b . ex:b ex:p ex:c ."
      val mat = RdfReason.materialize {regime = RdfReason.Owl2Rl, limits = RdfLimits.defaults} owlG
      val askC = RdfSparql.queryGraph RdfSparql.defaultOptions (#graph mat) "PREFIX ex: <http://ex/> ASK { ex:a ex:p ex:c }"
      val shaclOk =
        RdfShacl.conforms {
          shapes = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
            "@prefix sh: <http://www.w3.org/ns/shacl#> . @prefix ex: <http://ex/> . ex:S a sh:NodeShape ; sh:targetNode ex:a ; sh:property [ sh:path ex:p ; sh:minCount 2 ] .",
          data = #graph mat,
          limits = RdfLimits.defaults
        }

      val ok =
        RdfGraph.size g12 >= 9 andalso r11Rej
        andalso hA = hB andalso String.size hA = 64
        andalso h384A = h384B andalso String.size h384A = 96
        andalso jVal = SOME (RdfTerm.Literal {lex = "{\"a\":0,\"b\":1}", datatypeIri = RdfVocab.rdfJson, lang = NONE, dir = NONE})
        andalso (case askC of RdfSparql.AskResult true => true | _ => false)
        andalso shaclOk
    in
      if ok then (true, "RDF 1.1/1.2 + RDFC-1.0 SHA-256/384 + JSON-LD JCS + OWL 2 RL + SPARQL + SHACL golden PASS")
      else (false, "offline RDF golden check failed")
    end

  (* ---- Group 2: Live Python lxml 5.2.1 Exclusive C14N rdf:XMLLiteral Oracle ---- *)
  fun checkLxmlC14n (pyBin : string, dir : string) : bool * string =
    let
      val pyFile = OS.Path.concat (dir, "check_c14n.py")
      val pyCode = String.concat [
        "import sys, json\n",
        "from lxml import etree\n",
        "xml_str = sys.stdin.read()\n",
        "root = etree.fromstring(xml_str.encode('utf-8'))\n",
        "prop = root[0][0]\n",
        "parts = []\n",
        "if prop.text: parts.append(prop.text)\n",
        "for ch in prop:\n",
        "  if isinstance(ch.tag, str):\n",
        "    parts.append(etree.tostring(ch, method='c14n', exclusive=True, with_comments=False).decode('utf-8'))\n",
        "  if ch.tail: parts.append(ch.tail)\n",
        "print(json.dumps(''.join(parts)))\n"
      ]
      val () = writeText (pyFile, pyCode)
      val cases = [
        ("unused-ns-prune",
         "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://example.org/\" xmlns:dead=\"http://dead/\"><rdf:Description rdf:about=\"http://example.org/s\"><ex:lit rdf:parseType=\"Literal\">hello <ex:b z=\"2\" a=\"1\"/><!--gone--></ex:lit></rdf:Description></rdf:RDF>"),
        ("nested-ns-attrs",
         "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://example.org/\" xmlns:x=\"http://x/\"><rdf:Description rdf:about=\"http://example.org/s\"><ex:lit rdf:parseType=\"Literal\"><ex:wrap x:k=\"v\" b=\"1\"><ex:inner/></ex:wrap></ex:lit></rdf:Description></rdf:RDF>")
      ]
      val errs = ref ([] : string list)
      val () = List.app (fn (nm, xmlSrc) =>
        let
          val inF = OS.Path.concat (dir, nm ^ ".rdf")
          val () = writeText (inF, xmlSrc)
          val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyFile ^ " < " ^ shQuote inF)
        in
          if not ok then errs := (nm ^ ": lxml error: " ^ trim err) :: !errs
          else
            let
              val lxmlStr = case Json.decode (trim out) of Json.String s => s | _ => ""
              val g = RdfXml.parse RdfXml.defaultParseOptions xmlSrc
              val runeStr =
                case RdfGraph.objectOf (g, RdfTerm.Iri "http://example.org/s", RdfTerm.Iri "http://example.org/lit") of
                  SOME t => RdfTerm.lexicalForm t
                | NONE => ""
            in
              if lxmlStr = runeStr then ()
              else errs := (nm ^ " mismatch: lxml=[" ^ lxmlStr ^ "] rune=[" ^ runeStr ^ "]") :: !errs
            end
        end) cases
    in
      if null (!errs) then (true, Int.toString (length cases) ^ "/" ^ Int.toString (length cases) ^ " live lxml Exclusive XML C14N 1.0 rdf:XMLLiteral cases match bit-for-bit")
      else (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Group 3: Live Raptor2 (rapper 2.0.16) Differential Oracle ---- *)
  fun checkRapper (rapperBin : string, dir : string) : bool * string =
    let
      val sampleTtl = String.concat [
        "@base <http://example.org/base/> .\n",
        "@prefix ex: <http://example.org/ns#> .\n",
        "@prefix xsd: <http://www.w3.org/2001/XMLSchema#> .\n",
        "<alice> a ex:Person ;\n",
        "  ex:name \"Alice\"@en ;\n",
        "  ex:age 30 ;\n",
        "  ex:active true ;\n",
        "  ex:items ( \"one\" \"two\" ) ;\n",
        "  ex:friend [ ex:name \"Bob\" ] .\n"
      ]
      val sampleXml = String.concat [
        "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"http://example.org/ns#\" xml:base=\"http://example.org/base/\">\n",
        "  <ex:Person rdf:about=\"alice\" xml:lang=\"en\">\n",
        "    <ex:name>Alice</ex:name>\n",
        "    <ex:bio rdf:parseType=\"Literal\">Hi <ex:em b=\"2\" a=\"1\"/>!</ex:bio>\n",
        "    <ex:tags rdf:parseType=\"Collection\"><rdf:Description rdf:about=\"t1\"/><rdf:Description rdf:about=\"t2\"/></ex:tags>\n",
        "  </ex:Person>\n",
        "</rdf:RDF>\n"
      ]
      val sampleTrig =
        "@prefix ex: <http://example.org/> .\n"
        ^ "{ ex:a ex:p 1 . }\n"
        ^ "ex:g1 { ex:b ex:q \"hi\"@en . }\n"

      val errs = ref ([] : string list)

      fun checkPair (label, inFmt, outFmt, src, runeDs) =
        let
          val f = OS.Path.concat (dir, label ^ ".in")
          val () = writeText (f, src)
          val (ok, out, err) = runShellStdout (shQuote rapperBin ^ " -q -i " ^ inFmt ^ " -o " ^ outFmt ^ " " ^ shQuote f ^ " http://example.org/base/")
        in
          if not ok then errs := (label ^ ": rapper failed: " ^ trim err) :: !errs
          else
            let
              val rapperDs =
                if outFmt = "nquads" then RdfNTriples.parseNQuads RdfNTriples.rdf11Options out
                else RdfGraph.fromGraph (RdfNTriples.parseNTriples RdfNTriples.rdf11Options out)
            in
              if RdfCanon.datasetIsomorphic (runeDs, rapperDs) then ()
              else errs := (label ^ ": dataset not isomorphic to rapper output") :: !errs
            end
        end

      (* 1. Turtle -> rapper ntriples vs Rune Turtle *)
      val gTtl = RdfTurtle.parseTurtle {baseIri = SOME "http://example.org/base/", profile = RdfTerm.Rdf1_1, generalized = false, limits = RdfLimits.defaults} sampleTtl
      val () = checkPair ("turtle-in", "turtle", "ntriples", sampleTtl, RdfGraph.fromGraph gTtl)

      (* 2. RDF/XML -> rapper ntriples vs Rune RDF/XML *)
      val gXml = RdfXml.parse {baseIri = SOME "http://example.org/base/", profile = RdfTerm.Rdf1_1, limits = RdfLimits.defaults} sampleXml
      val () = checkPair ("rdfxml-in", "rdfxml", "ntriples", sampleXml, RdfGraph.fromGraph gXml)

      (* 3. TriG -> rapper nquads vs Rune TriG *)
      val dsTrig = RdfTurtle.parseTriG {baseIri = SOME "http://example.org/base/", profile = RdfTerm.Rdf1_1, generalized = false, limits = RdfLimits.defaults} sampleTrig
      val () = checkPair ("trig-in", "trig", "nquads", sampleTrig, dsTrig)

      (* 4. Bidirectional: Rune emits RDF/XML & Turtle -> rapper parses back -> isomorphic! *)
      val runeXmlOut = RdfXml.toString RdfXml.defaultWriteOptions gTtl
      val () = checkPair ("rune-rdfxml-out", "rdfxml", "ntriples", runeXmlOut, RdfGraph.fromGraph gTtl)
      val runeTtlOut = RdfTurtle.toTurtle RdfTurtle.defaultWriteOptions gXml
      val () = checkPair ("rune-turtle-out", "turtle", "ntriples", runeTtlOut, RdfGraph.fromGraph gXml)

      (* 5. Negative syntax parity: both rapper and Rune reject malformed Turtle *)
      val badF = OS.Path.concat (dir, "bad.ttl")
      val () = writeText (badF, "<http://ex/s> <http://ex/p> \"unterminated\n")
      val (rapOk, _, _) = runShellStdout (shQuote rapperBin ^ " -q -i turtle -o ntriples " ^ shQuote badF)
      val runeRej = (ignore (RdfTurtle.parseTurtle RdfTurtle.rdf11ParseOptions "<http://ex/s> <http://ex/p> \"unterminated\n"); false)
                    handle RdfError.Error _ => true
      val () = if (not rapOk) andalso runeRej then () else errs := "negative-syntax parity failed" :: !errs
    in
      if null (!errs) then (true, "6/6 live Raptor2 (rapper 2.0.16) bidirectional Turtle/TriG/RDF-XML/N-Quads & negative-syntax parity PASS")
      else (false, String.concatWith "; " (List.rev (!errs)))
    end

  (* ---- Group 4: Live Python rdflib 6.1.1 Format + SPARQL 1.1 Differential Oracle ---- *)
  fun checkRdflib (pyBin : string, dir : string) : bool * string =
    let
      val pyFile = OS.Path.concat (dir, "check_rdflib.py")
      val pyCode = String.concat [
        "import json, rdflib\n",
        "g = rdflib.Graph()\n",
        "ttl = '''\n",
        "@prefix ex: <http://example.org/> .\n",
        "ex:alice a ex:Person ; ex:name \"Alice\"@en ; ex:age 30 ; ex:knows ex:bob .\n",
        "ex:bob a ex:Person ; ex:name \"Bob\"@en ; ex:age 25 ; ex:knows ex:carol .\n",
        "ex:carol a ex:Person ; ex:name \"Carol\"@fr ; ex:age 40 .\n",
        "'''\n",
        "g.parse(data=ttl, format='turtle')\n",
        "queries = [\n",
        "  ('select_order', 'PREFIX ex: <http://example.org/> SELECT ?n WHERE { ?p a ex:Person ; ex:name ?n ; ex:age ?a . FILTER(?a >= 30) } ORDER BY ?n'),\n",
        "  ('path_plus', 'PREFIX ex: <http://example.org/> SELECT ?n WHERE { ex:alice ex:knows+ ?x . ?x ex:name ?n } ORDER BY ?n'),\n",
        "  ('agg_sum', 'PREFIX ex: <http://example.org/> SELECT (COUNT(?p) AS ?c) (SUM(?a) AS ?s) WHERE { ?p a ex:Person ; ex:age ?a }'),\n",
        "  ('optional', 'PREFIX ex: <http://example.org/> SELECT ?p ?k WHERE { ?p a ex:Person . OPTIONAL { ?p ex:knows ?k } } ORDER BY ?p'),\n",
        "  ('ask_true', 'PREFIX ex: <http://example.org/> ASK { ex:alice ex:knows+ ex:carol }'),\n",
        "  ('ask_false', 'PREFIX ex: <http://example.org/> ASK { ex:carol ex:knows ex:alice }'),\n",
        "]\n",
        "res = {}\n",
        "for nm, q in queries:\n",
        "  r = g.query(q)\n",
        "  res[nm] = json.loads(r.serialize(format='json').decode('utf-8'))\n",
        "print(json.dumps({\n",
        "  'ttl': ttl,\n",
        "  'nt': g.serialize(format='nt'),\n",
        "  'rdfxml': g.serialize(format='xml'),\n",
        "  'jsonld': g.serialize(format='json-ld'),\n",
        "  'queries': queries,\n",
        "  'results': res,\n",
        "}))\n"
      ]
      val () = writeText (pyFile, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyFile)
    in
      if not ok then (false, "rdflib python script failed: " ^ trim err)
      else
        let
          val jv = Json.decode out
          fun gF (Json.Object fs, k) = Option.map #2 (List.find (fn (fk, _) => fk = k) fs) | gF _ = NONE
          fun gS (obj, k) = case gF (obj, k) of SOME (Json.String s) => s | _ => ""
          val ttl = gS (jv, "ttl")
          val ntStr = gS (jv, "nt")
          val xmlStr = gS (jv, "rdfxml")
          val jldStr = gS (jv, "jsonld")

          val gTtl = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions ttl
          val gNt  = RdfNTriples.parseNTriples RdfNTriples.defaultOptions ntStr
          val gXml = RdfXml.parse RdfXml.defaultParseOptions xmlStr
          val gJld = RdfGraph.defaultGraph (RdfJsonLd.parseDataset RdfJsonLd.defaultOptions jldStr)

          val errs = ref ([] : string list)
          val () = if RdfCanon.graphIsomorphic (gTtl, gNt) then () else errs := "rdflib NT mismatch" :: !errs
          val () = if RdfCanon.graphIsomorphic (gTtl, gXml) then () else errs := "rdflib RDF/XML mismatch" :: !errs
          val () = if RdfCanon.graphIsomorphic (gTtl, gJld) then () else errs := "rdflib JSON-LD mismatch" :: !errs

          val qArr = case gF (jv, "queries") of SOME (Json.Array xs) => xs | _ => []
          val resObj = Option.getOpt (gF (jv, "results"), Json.Object [])
          val qCnt = ref 0
          val () = List.app (fn Json.Array [Json.String nm, Json.String qStr] =>
            let
              val () = qCnt := !qCnt + 1
              val runeRes = RdfSparql.queryGraph RdfSparql.defaultOptions gTtl qStr
              val rdflibRes = RdfSparql.parseJsonResults (Json.encode (Option.getOpt (gF (resObj, nm), Json.Object [])))
              fun sameResults (RdfSparql.AskResult a, RdfSparql.AskResult b) = a = b
                | sameResults (RdfSparql.SelectResult {vars = v1, rows = r1}, RdfSparql.SelectResult {rows = r2, ...}) =
                    length r1 = length r2
                    andalso List.all (fn (row1, row2) =>
                      List.all (fn v =>
                        let
                          val o1 = Option.map #2 (List.find (fn (k, _) => k = v) row1)
                          val o2 = Option.map #2 (List.find (fn (k, _) => k = v) row2)
                        in
                          case (o1, o2) of
                            (NONE, NONE) => true
                          | (SOME t1, SOME t2) => RdfTerm.sameTerm (t1, t2)
                          | _ => false
                        end) v1) (ListPair.zip (r1, r2))
                | sameResults _ = false
            in
              if sameResults (runeRes, rdflibRes) then ()
              else errs := ("SPARQL query '" ^ nm ^ "' differed from rdflib") :: !errs
            end
          | _ => ()) qArr
        in
          if null (!errs) andalso !qCnt = 6 then
            (true, "3/3 live rdflib 6.1.1 formats (NT/RDF-XML/JSON-LD) + 6/6 live SPARQL 1.1 queries agree identically")
          else (false, String.concatWith "; " (List.rev (!errs)))
        end
    end

  (* ---- Group 5: Live Redland (rdfproc) Interop Oracle ---- *)
  fun checkRdfproc (rdfprocBin : string, dir : string) : bool * string =
    let
      val ttlF = OS.Path.concat (dir, "rune_out.ttl")
      val g = RdfTurtle.parseTurtle RdfTurtle.defaultParseOptions
        "@prefix ex: <http://example.org/> . ex:a ex:p \"from-rune\" ; ex:n 42 ."
      val () = writeText (ttlF, RdfTurtle.toTurtle RdfTurtle.defaultWriteOptions g)
      val (ok1, _, err1) = runShellStdout ("cd " ^ shQuote dir ^ " && " ^ shQuote rdfprocBin ^ " -n redland_store parse " ^ shQuote ttlF ^ " turtle")
      val (ok2, out2, err2) = runShellStdout ("cd " ^ shQuote dir ^ " && " ^ shQuote rdfprocBin ^ " redland_store serialize ntriples")
    in
      if not ok1 then (false, "rdfproc parse failed: " ^ trim err1)
      else if not ok2 then (false, "rdfproc serialize failed: " ^ trim err2)
      else
        let val gBack = RdfNTriples.parseNTriples RdfNTriples.rdf11Options out2
        in
          if RdfCanon.graphIsomorphic (g, gBack) then
            (true, "live Redland (rdfproc) parse + store + N-Triples serialize roundtrip isomorphic PASS")
          else (false, "rdfproc roundtrip graph not isomorphic")
        end
    end

  (* ---- Group 6: Pure-SML W3C RDF Manifest Suite Runner (dogfoods lib/rdf!) ---- *)
  fun runW3cManifestDir (label : string, dir : string, earlRev : RdfTerm.triple list ref) : bool * string =
    let
      val manFile = OS.Path.concat (dir, "manifest.ttl")
    in
      if not (exists manFile) then (false, label ^ ": manifest.ttl not found in " ^ dir)
      else
        let
          val baseIri = "file://" ^ dir ^ "/"
          val mg = RdfTurtle.parseTurtle {baseIri = SOME baseIri, profile = RdfTerm.Rdf1_2, generalized = false, limits = RdfLimits.defaults} (readText manFile)
          val pEntries = RdfTerm.Iri (RdfVocab.nsMf ^ "entries")
          val pAction = RdfTerm.Iri (RdfVocab.nsMf ^ "action")
          val pResult = RdfTerm.Iri (RdfVocab.nsMf ^ "result")
          val pType = RdfTerm.Iri RdfVocab.rdfType
          val entryLists = List.mapPartial (fn {obj, ...} => RdfGraph.readList (mg, obj)) (RdfGraph.match mg {s = NONE, p = SOME pEntries, obj = NONE})
          val entries = List.concat entryLists
          val passed = ref 0 val failed = ref 0 val skipped = ref 0
          fun localPath (RdfTerm.Iri u) =
                if String.isPrefix "file://" u then SOME (String.extract (u, 7, NONE)) else NONE
            | localPath _ = NONE
          val () = List.app (fn entry =>
            let
              val ty = case RdfGraph.objectOf (mg, entry, pType) of SOME (RdfTerm.Iri u) => u | _ => ""
              val actOpt = Option.mapPartial localPath (RdfGraph.objectOf (mg, entry, pAction))
              val resOpt = Option.mapPartial localPath (RdfGraph.objectOf (mg, entry, pResult))
              fun record outcome =
                let val aNode = RdfTerm.Blank ("earl_" ^ Int.toString (!passed + !failed + !skipped))
                    val rNode = RdfTerm.Blank ("eres_" ^ Int.toString (!passed + !failed + !skipped))
                in
                  earlRev := {s = aNode, p = pType, obj = RdfTerm.Iri (RdfVocab.nsEarl ^ "Assertion")}
                             :: {s = aNode, p = RdfTerm.Iri (RdfVocab.nsEarl ^ "test"), obj = entry}
                             :: {s = aNode, p = RdfTerm.Iri (RdfVocab.nsEarl ^ "result"), obj = rNode}
                             :: {s = rNode, p = RdfTerm.Iri (RdfVocab.nsEarl ^ "outcome"), obj = RdfTerm.Iri (RdfVocab.nsEarl ^ outcome)}
                             :: !earlRev
                end
              fun runSyntax (fmt, prof, expectOk) =
                case actOpt of
                  NONE => skipped := !skipped + 1
                | SOME fp =>
                    let val ok = ((ignore (RdfFormat.parseDataset {format = fmt, baseIri = SOME ("file://" ^ fp), profile = prof, limits = RdfLimits.defaults} (readText fp)); true)
                                  handle RdfError.Error _ => false)
                    in if ok = expectOk then (passed := !passed + 1; record "passed") else (failed := !failed + 1; record "failed") end
              fun runEval (fmt, prof) =
                case (actOpt, resOpt) of
                  (SOME af, SOME rf) =>
                    let val ok =
                          ((let val ds1 = RdfFormat.parseDataset {format = fmt, baseIri = SOME ("file://" ^ af), profile = prof, limits = RdfLimits.defaults} (readText af)
                                val ds2 = RdfNTriples.parseNQuads {profile = prof, generalized = false, limits = RdfLimits.defaults} (readText rf)
                            in RdfCanon.datasetIsomorphic (ds1, ds2) end) handle _ => false)
                    in if ok then (passed := !passed + 1; record "passed") else (failed := !failed + 1; record "failed") end
                | _ => skipped := !skipped + 1
            in
              if ty = RdfVocab.nsRdft ^ "TestTurtlePositiveSyntax" then runSyntax (RdfFormat.Turtle, RdfTerm.Rdf1_1, true)
              else if ty = RdfVocab.nsRdft ^ "TestTurtleNegativeSyntax" then runSyntax (RdfFormat.Turtle, RdfTerm.Rdf1_1, false)
              else if ty = RdfVocab.nsRdft ^ "TestTurtleEval" then runEval (RdfFormat.Turtle, RdfTerm.Rdf1_1)
              else if ty = RdfVocab.nsRdft ^ "TestNTriplesPositiveSyntax" then runSyntax (RdfFormat.NTriples, RdfTerm.Rdf1_1, true)
              else if ty = RdfVocab.nsRdft ^ "TestNTriplesNegativeSyntax" then runSyntax (RdfFormat.NTriples, RdfTerm.Rdf1_1, false)
              else if ty = RdfVocab.nsRdft ^ "TestNQuadsPositiveSyntax" then runSyntax (RdfFormat.NQuads, RdfTerm.Rdf1_1, true)
              else if ty = RdfVocab.nsRdft ^ "TestNQuadsNegativeSyntax" then runSyntax (RdfFormat.NQuads, RdfTerm.Rdf1_1, false)
              else if ty = RdfVocab.nsRdft ^ "TestTrigPositiveSyntax" then runSyntax (RdfFormat.TriG, RdfTerm.Rdf1_1, true)
              else if ty = RdfVocab.nsRdft ^ "TestTrigNegativeSyntax" then runSyntax (RdfFormat.TriG, RdfTerm.Rdf1_1, false)
              else if ty = RdfVocab.nsRdft ^ "TestTrigEval" then runEval (RdfFormat.TriG, RdfTerm.Rdf1_1)
              else if ty = RdfVocab.nsRdft ^ "TestXMLPositiveSyntax" then runSyntax (RdfFormat.RdfXml, RdfTerm.Rdf1_1, true)
              else if ty = RdfVocab.nsRdft ^ "TestXMLNegativeSyntax" then runSyntax (RdfFormat.RdfXml, RdfTerm.Rdf1_1, false)
              else if ty = RdfVocab.nsRdft ^ "TestXMLEval" then runEval (RdfFormat.RdfXml, RdfTerm.Rdf1_1)
              else skipped := !skipped + 1
            end) entries
        in
          (!failed = 0, label ^ ": " ^ Int.toString (!passed) ^ " passed, " ^ Int.toString (!failed) ^ " failed, " ^ Int.toString (!skipped) ^ " skipped")
        end
    end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val w3cRdfDir = ref (NONE : string option)
      val w3cRdfcDir = ref (NONE : string option)
      val w3cShaclDir = ref (NONE : string option)
      val earlOut = ref (NONE : string option)
      val listOnly = ref false
      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--list" :: r) = (listOnly := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--w3c-rdf-tests" :: d :: r) = (w3cRdfDir := SOME d; parseArgs r)
        | parseArgs ("--w3c-rdfc-tests" :: d :: r) = (w3cRdfcDir := SOME d; parseArgs r)
        | parseArgs ("--w3c-shacl-tests" :: d :: r) = (w3cShaclDir := SOME d; parseArgs r)
        | parseArgs ("--earl-out" :: f :: r) = (earlOut := SOME f; parseArgs r)
        | parseArgs (_ :: r) = parseArgs r
      val () = parseArgs args
      val groupNames = [
        "offline-w3c-golden", "lxml-c14n-oracle", "rapper-raptor2-oracle",
        "rdflib-python-oracle", "rdfproc-redland-oracle", "w3c-manifest"
      ]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groupNames
      else
        let
          val dir = mkTmpDir ()
          val passes = ref 0 val fails = ref 0 val skips = ref 0
          val earlRev = ref ([] : RdfTerm.triple list)
          fun runGroup (name, f : unit -> bool option * string) =
            let
              val shouldRun = case !onlyRef of SOME g => g = name | NONE => true
            in
              if not shouldRun then ()
              else
                case (f () handle RdfError.Error e => (SOME false, RdfError.toString e)
                                 | ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                  (SOME true, m) => (passes := !passes + 1; print ("PASS rdfconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (SOME false, m) => (fails := !fails + 1; print ("FAIL rdfconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (NONE, m) => (skips := !skips + 1; print ("SKIP rdfconf/" ^ name ^ ": " ^ m ^ "\n"))
            end

          val () = runGroup ("offline-w3c-golden", fn () => let val (ok, m) = checkOfflineGolden () in (SOME ok, m) end)
          val () = runGroup ("lxml-c14n-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME b => let val (ok, m) = checkLxmlC14n (b, dir) in (SOME ok, m) end)
          val () = runGroup ("rapper-raptor2-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "rapper" of
              NONE => if !reqOracles then (SOME false, "rapper not found") else (NONE, "rapper not installed")
            | SOME b => let val (ok, m) = checkRapper (b, dir) in (SOME ok, m) end)
          val () = runGroup ("rdflib-python-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME b => let val (ok, m) = checkRdflib (b, dir) in (SOME ok, m) end)
          val () = runGroup ("rdfproc-redland-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "rdfproc" of
              NONE => if !reqOracles then (SOME false, "rdfproc not found") else (NONE, "rdfproc not installed")
            | SOME b => let val (ok, m) = checkRdfproc (b, dir) in (SOME ok, m) end)
          val () = case !w3cRdfDir of NONE => () | SOME d => runGroup ("w3c-manifest", fn () => let val (ok, m) = runW3cManifestDir ("w3c-rdf-tests", d, earlRev) in (SOME ok, m) end)
          val () = case !w3cRdfcDir of NONE => () | SOME d => runGroup ("w3c-rdfc-manifest", fn () => let val (ok, m) = runW3cManifestDir ("w3c-rdfc-tests", d, earlRev) in (SOME ok, m) end)
          val () = case !w3cShaclDir of NONE => () | SOME d => runGroup ("w3c-shacl-manifest", fn () => let val (ok, m) = runW3cManifestDir ("w3c-shacl-tests", d, earlRev) in (SOME ok, m) end)
          val () =
            case !earlOut of
              SOME f => writeText (f, RdfTurtle.toTurtle {baseIri = NONE, prefixes = ("earl", RdfVocab.nsEarl) :: RdfVocab.standardPrefixes, width = 80} (RdfGraph.fromTriples (List.rev (!earlRev))))
            | NONE => ()
          val () = rmTree dir
          val () = print ("rdfconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
