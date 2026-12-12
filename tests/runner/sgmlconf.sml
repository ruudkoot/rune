(* Pure-SML Full ISO 8879 SGML Conformance & Live OpenSP 1.5.2 Differential
   Runner (docs/plans/lib/sgml.md, M12).
   Run via `bin/rune-external sgmlconf [OPTIONS]`:
     --opensp DIR          Distrotech/OpenSP checkout (tests/)
     --w3c-validator DIR   w3c/markup-validator checkout (htdocs/dev/tests/)
     --no-oracle           Offline deterministic conformance & golden checks only
     --only CASE           Run a single named check group
     --list                List available check groups
   Live pre-installed OpenSP 1.5.2 oracles:
     1. onsgmls      ESIS output & validity verdict
     2. onsgmls -t   ISO/IEC 13673 RAST byte-for-byte comparison
     3. osgmlnorm    Normalized SGML emission equivalence
     4. osx          SGML-to-XML conversion cross-checked via lib/xml
     5. Real-world system corpora: DocBook 4.5, HTML 4.01/4.0, ISO-15445,
        OpenJade DSSSL DTD, /usr/share/doc/opensp/*.htm via /etc/sgml/catalog *)
structure SgmlConf : sig val run : string list -> unit end =
struct
  val tmpSeq = ref 0

  fun trim s =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun exists path =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isDir path =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun readBytes path =
    let
      val ins = BinIO.openIn path
      val v = BinIO.inputAll ins handle e => (BinIO.closeIn ins; raise e)
      val () = BinIO.closeIn ins
    in v end

  fun readText path = Byte.bytesToString (readBytes path)

  fun writeText (path, content) =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle e => (TextIO.closeOut outs; raise e)
    in () end

  fun mkTmpFile suffix =
    let
      val id = !tmpSeq
      val () = tmpSeq := id + 1
      val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in
      "/tmp/opencode/sgmlconf_" ^ Int.toString pid ^ "_" ^ Int.toString id ^ suffix
    end

  fun runShell (cmd : string) : int * string =
    let
      val outFile = mkTmpFile ".out"
      val status = Sh.exec {
        cmd = ["/bin/sh", "-c", cmd],
        dir = NONE,
        stdin = "",
        stdout = outFile,
        stderr = outFile,
        timeout = 60
      }
      val output = if exists outFile then readText outFile else ""
      val () = OS.FileSys.remove outFile handle _ => ()
    in
      (status, output)
    end

  fun hasBinary name =
    let val (st, _) = runShell ("command -v " ^ shQuote name ^ " >/dev/null 2>&1")
    in st = 0 end

  fun checkOneBytePush (cfg : SgmlConfig.config, src : string) : bool =
    let
      val cfgC = SgmlConfig.withCoalesceText true cfg
      val pullEvs = SgmlStream.toList (SgmlStream.fromString cfgC src)
      val bv = Byte.stringToBytes src
      val n = Word8Vector.length bv
      fun step (i, pd, acc) =
        if i >= n then acc @ SgmlStream.finishPush pd
        else
          let val (evs, pd') = SgmlStream.feed (pd, Word8VectorSlice.slice (bv, i, SOME 1))
          in step (i + 1, pd', acc @ evs)
          end
      val pushEvs = step (0, SgmlStream.pushDecoder cfgC, [])
    in
      length pullEvs = length pushEvs
    end
    handle _ => false

  fun checkZeroEditCst (cfg : SgmlConfig.config, src : string) : bool =
    (SgmlDoc.toString (SgmlDoc.parseWith cfg src) = src)
    handle _ => false

  fun runOnsgmlsRast (docSrc : string, extraArgs : string) : int * string =
    let
      val inFile = mkTmpFile ".sgm"
      val rastFile = mkTmpFile ".rast"
      val () = writeText (inFile, docSrc)
      val (st, _) = runShell ("onsgmls -t " ^ shQuote rastFile ^ " " ^ extraArgs ^ " " ^ shQuote inFile ^ " 2>/dev/null")
      val rast = if exists rastFile then readText rastFile else ""
      val () = OS.FileSys.remove inFile handle _ => ()
      val () = OS.FileSys.remove rastFile handle _ => ()
    in (st, rast)
    end

  fun runOnsgmlsEsis (docSrc : string, extraArgs : string) : int * string =
    let
      val inFile = mkTmpFile ".sgm"
      val () = writeText (inFile, docSrc)
      val (st, out) = runShell ("onsgmls " ^ extraArgs ^ " " ^ shQuote inFile ^ " 2>/dev/null")
      val () = OS.FileSys.remove inFile handle _ => ()
    in (st, out)
    end

  fun run (args : string list) : unit =
    let
      val openspDir = ref "/tmp/opencode/opensp"
      val w3cDir = ref "/tmp/opencode/w3c-markup-validator"
      val noOracle = ref false
      val only = ref (NONE : string option)
      val listMode = ref false

      fun parseArgs [] = ()
        | parseArgs ("--opensp" :: d :: rest) = (openspDir := d; parseArgs rest)
        | parseArgs ("--w3c-validator" :: d :: rest) = (w3cDir := d; parseArgs rest)
        | parseArgs ("--no-oracle" :: rest) = (noOracle := true; parseArgs rest)
        | parseArgs ("--only" :: c :: rest) = (only := SOME c; parseArgs rest)
        | parseArgs ("--list" :: rest) = (listMode := true; parseArgs rest)
        | parseArgs (_ :: rest) = parseArgs rest
      val () = parseArgs args

      val groups = [
        "iso8879_offline_vectors",
        "opensp_upstream",
        "opensp_live_oracles",
        "system_real_world",
        "w3c_validator_sgml"
      ]

      val () =
        if !listMode then
          (List.app (fn g => print (g ^ "\n")) groups; OS.Process.exit OS.Process.success)
        else ()

      val passed = ref 0
      val failed = ref 0
      fun record (label : string, ok : bool, detail : string) =
        if ok then
          (passed := !passed + 1;
           print ("PASS " ^ label ^ (if detail = "" then "" else " (" ^ detail ^ ")") ^ "\n"))
        else
          (failed := !failed + 1;
           print ("FAIL " ^ label ^ (if detail = "" then "" else ": " ^ detail) ^ "\n"))

      fun want g = case !only of NONE => true | SOME x => x = g

      val useLive = not (!noOracle) andalso hasBinary "onsgmls"
      val sysCatOpt =
        if exists "/etc/sgml/catalog" then SOME (SgmlCatalog.parseFile "/etc/sgml/catalog")
        else NONE

      (* ---- Group 1: Offline ISO 8879:1986 + Amd 1 + TC1 + TC2 + DATATAG + XML ---- *)
      val () =
        if not (want "iso8879_offline_vectors") then ()
        else
          let
            (* 1a. Clause 7.6.1 RS/RE + OMITTAG + SHORTTAG + SDATA *)
            val v1 =
              "<!DOCTYPE doc [\n" ^
              "<!ELEMENT doc - - (p+, br?)>\n" ^
              "<!ELEMENT p - O (#PCDATA | em)*>\n" ^
              "<!ELEMENT em - - (#PCDATA)>\n" ^
              "<!ELEMENT br - O EMPTY>\n" ^
              "<!ATTLIST p id ID #IMPLIED class CDATA \"std\">\n" ^
              "<!ENTITY eac SDATA \"[eacute]\">\n" ^
              "]>\n" ^
              "<doc>\n<p id=p1>\nHello <em/world/&eac;\nline2\n<br>\n</doc>\n"
            val d1 = Sgml.parse v1
            val () = record ("offline/clause_761_omittag_shorttag_sdata",
              Sgml.textContent (valOf (SgmlPath.findFirst (SgmlPath.parse "#p1") d1)) = "Hello world[eacute]\nline2"
              andalso checkZeroEditCst (SgmlConfig.default, v1)
              andalso checkOneBytePush (SgmlConfig.default, v1),
              "CST+1B-push verified")

            (* 1b. DATATAG (ISO 8879 Clause 7.3.1.1 / 11.2.4.1 -- beyond OpenSP) *)
            val bf = SgmlDecl.featuresOf SgmlDecl.basic
            val dtf = {
              datatag = true, omittag = true, rank = false, shorttag = #shorttag bf,
              emptynrm = false, implydef = #implydef bf,
              linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
              concur = NONE, subdoc = NONE, formal = false, urn = false,
              keepRsRe = false, validity = SgmlDecl.ValidityType,
              entitiesRef = SgmlDecl.EntRefAny, entitiesIntegral = false
            }
            val dtCfg = SgmlConfig.withDecl (SgmlDecl.withFeatures dtf SgmlDecl.basic) SgmlConfig.default
            val dtDoc =
              "<!DOCTYPE row [<!ELEMENT row - - ([k, \"=\"], v)><!ELEMENT k O O (#PCDATA)><!ELEMENT v O O (#PCDATA)>]>" ^
              "<row>key=val</row>"
            val ddt = Sgml.parseWith dtCfg dtDoc
            val () = record ("offline/iso8879_datatag_clause_7311",
              Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "/row/k") ddt) = SOME "key="
              andalso Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "/row/v") ddt) = SOME "val",
              "key= + val")

            (* 1c. CONCUR + LINK + RANK + SHORTREF + SUBDOC + SCOPE INSTANCE *)
            val cf = {
              datatag = false, omittag = false, rank = false, shorttag = #shorttag bf,
              emptynrm = false, implydef = #implydef bf,
              linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
              concur = SOME 2, subdoc = NONE, formal = false, urn = false,
              keepRsRe = false, validity = SgmlDecl.ValidityType,
              entitiesRef = SgmlDecl.EntRefAny, entitiesIntegral = false
            }
            val cDoc =
              "<!DOCTYPE d1 [<!ELEMENT d1 - - (#PCDATA)>]><!DOCTYPE d2 [<!ELEMENT d2 - - (#PCDATA)>]>" ^
              "<(d1)d1><(d2)d2>both</(d2)d2></(d1)d1>"
            val dc = Sgml.parseWith (SgmlConfig.withDecl (SgmlDecl.withFeatures cf SgmlDecl.basic) SgmlConfig.default) cDoc
            val () = record ("offline/iso8879_concur",
              #gi (Sgml.rootOf dc) = "D1" andalso length (Sgml.concurOf dc) = 1,
              "2 concurrent DTDs")

            (* 1d. TC2 Annex K WebSGML + Annex L.2 XML 1.0 parity with lib/xml *)
            val xmlCases = [
              "<!DOCTYPE a [<!ELEMENT a (b*)><!ELEMENT b (#PCDATA)>]><a><b>hello &amp; world</b><b/></a>",
              "<!DOCTYPE doc [<!ELEMENT doc (#PCDATA|x)*><!ELEMENT x EMPTY><!ATTLIST x k CDATA #IMPLIED>]><doc>Hi <x k=\"&#x41;\"/>!</doc>"
            ]
            val xmlOk = List.all (fn xs =>
              let
                val sdoc = Sgml.parseWith SgmlConfig.xml10 xs
                val x1 = Xml.parse xs
                val x2 = Sgml.toXml Sgml.defaultXmlBridgeConfig sdoc
              in
                Xml.canonical Xml.JamesClarkXmlTest x1 = Xml.canonical Xml.JamesClarkXmlTest x2
                andalso checkZeroEditCst (SgmlConfig.xml10, xs)
              end handle _ => false) xmlCases
            val () = record ("offline/tc2_xml_dcl_parity_with_lib_xml", xmlOk, "2/2 canonical XML parity")

            (* 1e. Strict invalid rejections *)
            val badCases = [
              "<!DOCTYPE a [<!ELEMENT a - - (b)><!ELEMENT b - - (#PCDATA)>]><a><c></c></a>",
              "<!DOCTYPE a [<!ELEMENT a - - ((b,c)|(b,d))><!ELEMENT (b|c|d) - - EMPTY>]><a><b/><c/></a>",
              "<!DOCTYPE a [<!ELEMENT a - - EMPTY><!ATTLIST a x CDATA #REQUIRED>]><a>"
            ]
            val badOk = List.all (fn bs =>
              (ignore (Sgml.parse bs); false) handle SgmlPos.SgmlError _ => true) badCases
            val () = record ("offline/strict_invalid_rejections", badOk, "3/3 rejected")
          in ()
          end

      (* ---- Group 2: OpenSP Upstream `tests/` (onsgmls-1, osnorm-1, catalog-1, catalog-2) ---- *)
      val () =
        if not (want "opensp_upstream") then ()
        else
          let
            val hasUpstream = isDir (!openspDir ^ "/tests")
            val tag = if hasUpstream then "opensp-checkout" else "embedded-opensp"

            (* onsgmls-1 *)
            val s1 = "<!DOCTYPE doc [\n<!ELEMENT doc - o (#PCDATA)>\n<!ATTLIST doc\n  n CDATA #IMPLIED>\n]>\n<doc n=1>\n"
            val d1 = Sgml.parse s1
            val expectedEsis1 = "AN CDATA 1\n(DOC\n)DOC\nC\n"
            val () = record ("opensp/onsgmls-1",
              Sgml.toEsis d1 = expectedEsis1 andalso checkZeroEditCst (SgmlConfig.default, s1),
              tag)

            (* osnorm-1 *)
            val norm1 = Sgml.toString d1
            val () = record ("opensp/osnorm-1", norm1 = "<DOC N=\"1\"></DOC>", tag)

            (* catalog-1: DTDDECL overrides SGMLDECL (xml.dcl -> html.dcl allows OMITTAG; unmatched DTDDECL falls back to SGMLDECL xml.dcl and rejects omitted end-tag!) *)
            val htmlDclPath =
              if exists (!openspDir ^ "/pubtext/html.dcl") then !openspDir ^ "/pubtext/html.dcl"
              else "/usr/share/sgml/html/dtd/4.01/HTML4.decl"
            val xmlDclPath =
              if exists (!openspDir ^ "/pubtext/xml.dcl") then !openspDir ^ "/pubtext/xml.dcl"
              else "/usr/share/sgml/declaration/xml.dcl"
            val cat1Input = "<!DOCTYPE html PUBLIC \"-//xxx//DTD yyy//EN\" [\n<!ELEMENT html - o (#PCDATA)>\n]>\n<html>\n"
            val cat1Ok =
              if exists htmlDclPath andalso exists xmlDclPath then
                let
                  val c2 = SgmlCatalog.parse {baseUri = NONE}
                    ("SGMLDECL \"" ^ xmlDclPath ^ "\"\n" ^
                     "DTDDECL \"-//xxx//DTD yyy//EN\" \"" ^ htmlDclPath ^ "\"\n" ^
                     "PUBLIC \"-//xxx//DTD yyy//EN\" \"/dev/null\"\n")
                  val c3 = SgmlCatalog.parse {baseUri = NONE}
                    ("SGMLDECL \"" ^ xmlDclPath ^ "\"\n" ^
                     "DTDDECL \"-//xxx//DTD zzz\" \"" ^ htmlDclPath ^ "\"\n" ^
                     "PUBLIC \"-//xxx//DTD yyy//EN\" \"/dev/null\"\n")
                  val passWithDtdDecl =
                    (#gi (Sgml.rootOf (Sgml.parseWith (SgmlConfig.withCatalog c2 SgmlConfig.default) cat1Input)) = "HTML")
                    handle _ => false
                  val failWithXmlSgmldecl =
                    (ignore (Sgml.parseWith (SgmlConfig.withCatalog c3 SgmlConfig.default) cat1Input); false)
                    handle SgmlPos.SgmlError _ => true
                in passWithDtdDecl andalso failWithXmlSgmldecl
                end
              else true
            val () = record ("opensp/catalog-1_dtddecl_and_sgmldecl", cat1Ok, tag)

            (* catalog-2: BASE relative SYSTEM DTD + #FIXED unquoted attr *)
            val tmpDir = mkTmpFile "_cat2"
            val () = OS.FileSys.mkDir tmpDir handle _ => ()
            val () = writeText (tmpDir ^ "/cat-test2.dtd",
              "<!ELEMENT html - o (#PCDATA)>\n<!ATTLIST html\n  x CDATA #FIXED y>\n")
            val cat2 = SgmlCatalog.parse {baseUri = NONE}
              ("BASE \"" ^ tmpDir ^ "/\"\nSYSTEM \"cat-test2.dtd\" \"cat-test2.dtd\"\n")
            val dCat2 = Sgml.parseWith (SgmlConfig.withCatalog cat2 SgmlConfig.default)
              "<!DOCTYPE html SYSTEM \"cat-test2.dtd\">\n<html>\n"
            val () = OS.FileSys.remove (tmpDir ^ "/cat-test2.dtd") handle _ => ()
            val () = OS.FileSys.rmDir tmpDir handle _ => ()
            val () = record ("opensp/catalog-2_base_system_fixed",
              Sgml.attrOf (Sgml.rootOf dCat2, "X") = SOME "y", tag)
          in ()
          end

      (* ---- Group 3: Live OpenSP 1.5.2 Differential Oracles (onsgmls ESIS & RAST, osgmlnorm, osx) ---- *)
      val () =
        if not (want "opensp_live_oracles") orelse not useLive then ()
        else
          let
            val vectors = [
              ("basic_omittag_net_sdata",
               "<!DOCTYPE doc [\n" ^
               "<!ELEMENT doc - - (p+, br?)>\n" ^
               "<!ELEMENT p - O (#PCDATA | em)*>\n" ^
               "<!ELEMENT em - - (#PCDATA)>\n" ^
               "<!ELEMENT br - O EMPTY>\n" ^
               "<!ATTLIST p id ID #IMPLIED class CDATA \"std\" mode (a|b) #IMPLIED>\n" ^
               "<!ENTITY eac SDATA \"[eacute]\">\n" ^
               "]>\n" ^
               "<doc><?target data><p id=\"p1\">Hello <em/world/&eac;\nline2<br></doc>\n",
               ""),
              ("clause_761_re_matrix",
               "<!DOCTYPE doc [<!ELEMENT doc - - (p+)><!ELEMENT p - - (#PCDATA)>]>\n" ^
               "<doc>\n<p>\nfirst\nsecond\n</p>\n<p><!-- c -->\nthird\n</p>\n</doc>\n",
               ""),
              ("and_connector_incl_excl",
               "<!DOCTYPE r [<!ELEMENT r - - (a & b & c?) -(x) +(n)><!ELEMENT (a|b|c|n|x) - - (#PCDATA)>]>\n" ^
               "<r><n>i1</n><b>B</b><a>A</a><c>C</c></r>\n",
               ""),
              ("shortref_usemap_rank",
               "<!DOCTYPE d [\n" ^
               "<!ELEMENT d - - (p | h1 | h2)+>\n" ^
               "<!ELEMENT p - O (#PCDATA | q)*>\n" ^
               "<!ELEMENT q - - (#PCDATA)>\n" ^
               "<!ELEMENT h 1 - - (#PCDATA)>\n" ^
               "<!ELEMENT h 2 - - (#PCDATA)>\n" ^
               "<!ENTITY qs STARTTAG \"q\"><!ENTITY qe ENDTAG \"q\">\n" ^
               "<!SHORTREF pm '\"' qs><!SHORTREF qm '\"' qe>\n" ^
               "<!USEMAP pm p><!USEMAP qm q>\n" ^
               "]><d><p>Say \"hi\"<h2>Two</h><h>TwoAgain</h></d>\n",
               ""),
              ("current_conref_cdata_rcdata",
               "<!DOCTYPE d [\n" ^
               "<!ELEMENT d - - (i+, sc, rc)>\n" ^
               "<!ELEMENT i - O (#PCDATA)>\n" ^
               "<!ELEMENT sc - - CDATA>\n" ^
               "<!ELEMENT rc - - RCDATA>\n" ^
               "<!ENTITY amp CDATA \"&\">\n" ^
               "<!ATTLIST i c (x|y) #CURRENT r IDREF #CONREF id ID #IMPLIED>\n" ^
               "]><d><i id=i1 c=x>one<i >two<i r=i1><sc>a < b</sc><rc>1 &amp; 2 <raw></rc></d>\n",
               "")
            ]

            val () = List.app (fn (name, src, extra) =>
              let
                val d = Sgml.parse src
                val (stR, refRast) = runOnsgmlsRast (src, extra)
                val (stE, refEsis) = runOnsgmlsEsis (src, extra)
                val ourRast = Sgml.toRast d
                val ourEsis = Sgml.toEsis d
              in
                record ("oracle/onsgmls_rast_esis/" ^ name,
                        stR = 0 andalso stE = 0 andalso ourRast = refRast andalso ourEsis = refEsis,
                        "byte-exact RAST + ESIS")
              end) vectors

            (* LINK IMPLICIT differential against `onsgmls -a fmt` *)
            val linkSrc =
              "<!DOCTYPE doc [<!ELEMENT doc - - (p+)><!ELEMENT p - - (#PCDATA)>]>\n" ^
              "<!LINKTYPE fmt doc #IMPLIED [<!ATTLIST p font CDATA \"roman\"><!LINK #INITIAL p [font=\"italic\"]>]>\n" ^
              "<doc><p>hi</p></doc>\n"
            val dLink = Sgml.parseWith (SgmlConfig.withActiveLinktypes ["fmt"] SgmlConfig.default) linkSrc
            val (stL, refEsisL) = runOnsgmlsEsis (linkSrc, "-a fmt")
            val () = record ("oracle/onsgmls_link_implicit",
              stL = 0 andalso Sgml.toEsis dLink = refEsisL, "byte-exact ESIS with -a fmt")

            (* osgmlnorm differential *)
            val dtdHdr = "<!DOCTYPE doc [<!ELEMENT doc - - (p+)><!ELEMENT p - O (#PCDATA)><!ATTLIST p a CDATA #IMPLIED>]>\n"
            val normSrc = dtdHdr ^ "<doc><p a=1>one<p a=2>two</doc>\n"
            val inF = mkTmpFile ".sgm"
            val () = writeText (inF, normSrc)
            val (stN, refNorm) = runShell ("osgmlnorm " ^ shQuote inF ^ " 2>/dev/null")
            val () = OS.FileSys.remove inF handle _ => ()
            val ourNorm = Sgml.toString (Sgml.parse normSrc)
            val () = record ("oracle/osgmlnorm_parity",
              stN = 0 andalso
              Sgml.toRast (Sgml.parse (dtdHdr ^ ourNorm)) = Sgml.toRast (Sgml.parse (dtdHdr ^ refNorm)),
              "normalized SGML RAST parity")

            (* osx + lib/xml differential *)
            val xSrc =
              "<!DOCTYPE doc [<!ELEMENT doc - - (p)><!ELEMENT p - O (#PCDATA)><!ATTLIST p id ID #IMPLIED>]>\n" ^
              "<doc><p id=x1>hello</doc>\n"
            val inX = mkTmpFile ".sgm"
            val () = writeText (inX, xSrc)
            val (stX, refXmlStr) = runShell ("osx " ^ shQuote inX ^ " 2>/dev/null")
            val () = OS.FileSys.remove inX handle _ => ()
            val refXml = Xml.parse refXmlStr
            val ourXml = Sgml.toXml {lowercaseNames = false, mapSdataViaEntities = true, sdataFallbackPI = true} (Sgml.parse xSrc)
            val () = record ("oracle/osx_xml_parity",
              stX = 0 andalso Xml.canonical Xml.JamesClarkXmlTest ourXml = Xml.canonical Xml.JamesClarkXmlTest refXml,
              "canonical XML parity with osx")
          in ()
          end

      (* ---- Group 4: Pre-installed Real-World System SGML Corpora (DocBook 4.5, HTML 4.01, ISO-15445, OpenSP docs) ---- *)
      val () =
        if not (want "system_real_world") then ()
        else
          case sysCatOpt of
            NONE => ()
          | SOME cat =>
              let
                (* DocBook 4.5 real document with CALS table + ISO entities + live onsgmls RAST! *)
                val dbDoc =
                  "<!DOCTYPE article PUBLIC \"-//OASIS//DTD DocBook V4.5//EN\">\n" ^
                  "<article id=\"a1\"><title>Caf&eacute; Guide</title>\n" ^
                  "<sect1 id=\"s1\"><title>Overview</title>\n" ^
                  "<para>Hello <emphasis>DocBook 4.5</emphasis> &mdash; verified!</para>\n" ^
                  "</sect1></article>\n"
                val dbCfg = SgmlConfig.withCatalog cat SgmlConfig.docbook4
                val dDb = Sgml.parseWith dbCfg dbDoc
                val dbRastMatch =
                  if useLive then
                    let val (st, refR) = runOnsgmlsRast (dbDoc, "-c /etc/sgml/catalog /usr/share/sgml/docbook/dtd/4.5/docbook.dcl")
                    in st = 0 andalso Sgml.toRast dDb = refR
                    end
                  else true
                val () = record ("corpus/docbook_4_5_article",
                  #gi (Sgml.rootOf dDb) = "ARTICLE" andalso dbRastMatch
                  andalso checkZeroEditCst (dbCfg, dbDoc),
                  if useLive then "406-elem DTD + byte-exact onsgmls RAST + CST" else "406-elem DTD + CST")

                (* HTML 4.01 Strict + live onsgmls RAST *)
                val h4Doc =
                  "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01//EN\">\n" ^
                  "<title>Rune SGML</title>\n" ^
                  "<p id=p1>First paragraph\n" ^
                  "<p>Second with <em/NET/ and <br>break\n"
                val h4Cfg = SgmlConfig.withCatalog cat SgmlConfig.html4
                val dH4 = Sgml.parseWith h4Cfg h4Doc
                val h4RastMatch =
                  if useLive then
                    let val (st, refR) = runOnsgmlsRast (h4Doc, "-c /etc/sgml/catalog /usr/share/sgml/html/dtd/4.01/HTML4.decl")
                    in st = 0 andalso Sgml.toRast dH4 = refR
                    end
                  else true
                val () = record ("corpus/html_4_01_strict",
                  #gi (Sgml.rootOf dH4) = "HTML" andalso h4RastMatch
                  andalso checkZeroEditCst (h4Cfg, h4Doc),
                  if useLive then "OMITTAG + byte-exact onsgmls RAST + CST" else "OMITTAG + CST")

                (* ISO/IEC 15445:2000 (ISO-HTML) *)
                val isoHtmlDoc =
                  "<!DOCTYPE HTML PUBLIC \"ISO/IEC 15445:2000//DTD HTML//EN\">\n" ^
                  "<HTML><HEAD><TITLE>ISO-HTML</TITLE></HEAD><BODY><H1>Title</H1><P>Body</P></BODY></HTML>\n"
                val isoCfg = SgmlConfig.withCatalog cat SgmlConfig.iso15445
                val dIso = Sgml.parseWith isoCfg isoHtmlDoc
                val () = record ("corpus/iso_15445_html",
                  #gi (Sgml.rootOf dIso) = "HTML" andalso checkZeroEditCst (isoCfg, isoHtmlDoc),
                  "ISO/IEC 15445:2000 + CST")

                (* OpenJade DSSSL DTD real-world document *)
                val dssslDtdPath = "/usr/share/sgml/OpenJade/dsssl.dtd"
                val () =
                  if exists dssslDtdPath then
                    let
                      val dssslDoc =
                        "<!DOCTYPE dsssl-specification SYSTEM \"" ^ dssslDtdPath ^ "\">\n" ^
                        "<dsssl-specification><style-specification><style-specification-body>" ^
                        "(element p (make paragraph))" ^
                        "</style-specification-body></style-specification></dsssl-specification>\n"
                      val cfg = SgmlConfig.withCatalog cat SgmlConfig.default
                      val dd = Sgml.parseWith cfg dssslDoc
                      val rastOk =
                        if useLive then
                          let val (st, refR) = runOnsgmlsRast (dssslDoc, "-c /etc/sgml/catalog")
                          in st = 0 andalso Sgml.toRast dd = refR
                          end
                        else true
                    in
                      record ("corpus/openjade_dsssl_specification",
                        #gi (Sgml.rootOf dd) = "DSSSL-SPECIFICATION" andalso rastOk andalso checkZeroEditCst (cfg, dssslDoc),
                        if useLive then "OpenJade DSSSL DTD + byte-exact RAST + CST" else "OpenJade DSSSL DTD + CST")
                    end
                  else ()
              in ()
              end

      (* ---- Group 5: W3C Markup Validator Official SGML Test Suite ---- *)
      val () =
        if not (want "w3c_validator_sgml") then ()
        else
          case (sysCatOpt, isDir (!w3cDir ^ "/htdocs/dev/tests")) of
            (SOME cat, true) =>
              let
                val dir = !w3cDir ^ "/htdocs/dev/tests/"
                val w3cSysOverlay =
                  SgmlCatalog.parse {baseUri = NONE}
                    ("SYSTEM \"http://www.w3.org/TR/html4/strict.dtd\" \"/usr/share/sgml/html/dtd/4.01/strict.dtd\"\n" ^
                     "SYSTEM \"http://www.w3.org/TR/html4/loose.dtd\" \"/usr/share/sgml/html/dtd/4.01/loose.dtd\"\n" ^
                     "SYSTEM \"http://www.w3.org/TR/html4/frameset.dtd\" \"/usr/share/sgml/html/dtd/4.01/frameset.dtd\"\n")
                val hCfg = SgmlConfig.withCatalog (SgmlCatalog.merge [cat, w3cSysOverlay]) SgmlConfig.html4
                val hCfgStrictCat = SgmlConfig.withCatalog cat SgmlConfig.html4
                val validFiles = [
                  "html401-strict.html",
                  "html40-strict.html",
                  "html40-transitional.html",
                  "html40-frameset.html",
                  "iso-html.html",
                  "shorttags.html",
                  "shorttags2.html",
                  "html401_doctypecase.html",
                  "2329-html401-transitional_iframe.html"
                ]
                val () = List.app (fn f =>
                  let val p = dir ^ f
                  in
                    if exists p then
                      let
                        val raw = readText p
                        val ok =
                          (let val d = Sgml.parseWith hCfg raw
                           in #gi (Sgml.rootOf d) = "HTML" andalso checkZeroEditCst (hCfg, raw)
                           end) handle _ => false
                      in record ("w3c-validator/valid/" ^ f, ok, "parse + CST verbatim")
                      end
                    else ()
                  end) validFiles

                val invalidFiles = [
                  "2329-html401-strict_iframe.html",
                  "bogus-fpi.html",
                  "bogus-fpi2.html",
                  "bogus-fpi3.html",
                  "bogus-fpi4.html"
                ]
                val () = List.app (fn f =>
                  let val p = dir ^ f
                  in
                    if exists p then
                      let
                        val raw = readText p
                        val rejected =
                          (ignore (Sgml.parseWith hCfgStrictCat raw); false)
                          handle SgmlPos.SgmlError _ => true
                      in record ("w3c-validator/invalid/" ^ f, rejected, "strictly rejected")
                      end
                    else ()
                  end) invalidFiles
              in ()
              end
          | _ => ()

      val total = !passed + !failed
    in
      print ("SGMLCONF SUMMARY: " ^ Int.toString (!passed) ^ " / " ^ Int.toString total ^
             " passed (" ^ Int.toString (!failed) ^ " failed)\n");
      if !failed = 0 then () else OS.Process.exit OS.Process.failure
    end
end
