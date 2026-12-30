(* libraries: test/unit encoding unicode entities sgml *)
(* Comprehensive SGML Declaration, OASIS TR 9401 Catalog, FPI, and DTD engine
   test suite covering ISO 8879:1986 + Amd 1 + TC1 Annex J + TC2 Annex K
   (docs/plans/lib/sgml.md, M11). *)
structure SgmlDeclDtdSuite =
struct
  val check = Expect.that

  fun raisesSgml (cats : SgmlPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle SgmlPos.SgmlError e => List.exists (fn c => #category e = c) cats

  fun testBuiltinDeclsRoundTrip () =
    let
      val presets = [
        ("reference", SgmlDecl.reference),
        ("basic", SgmlDecl.basic),
        ("openspImplied", SgmlDecl.openspImplied),
        ("html4", SgmlDecl.html4),
        ("docbook4", SgmlDecl.docbook4),
        ("iso15445", SgmlDecl.iso15445),
        ("webSgml", SgmlDecl.webSgml),
        ("xml10", SgmlDecl.xml10)
      ]
      val () = List.app (fn (name, d) =>
        let
          val s = SgmlDecl.toString d
          val d2 = SgmlDecl.parse s
        in
          check ("decl roundtrip " ^ name,
                 SgmlDecl.isoVersionOf d = SgmlDecl.isoVersionOf d2
                 andalso SgmlDecl.scopeOf d = SgmlDecl.scopeOf d2
                 andalso #omittag (SgmlDecl.featuresOf d) = #omittag (SgmlDecl.featuresOf d2))
        end) presets
      (* Custom concrete syntax delimiters + TC1 Annex J ranges *)
      val customDeclSrc =
        "<!SGML \"ISO 8879:1986 (WWW)\"\n" ^
        "CHARSET BASESET \"ISO 646:1983//CHARSET International Reference Version (IRV)//ESC 2/5 4/0\"\n" ^
        "  DESCSET 0 9 UNUSED 9 2 9 11 2 UNUSED 13 1 13 14 18 UNUSED 32 95 32 127 1 UNUSED\n" ^
        "CAPACITY NONE\n" ^
        "SCOPE INSTANCE\n" ^
        "SYNTAX SHUNCHAR NONE\n" ^
        "  BASESET \"ISO 646:1983//CHARSET International Reference Version (IRV)//ESC 2/5 4/0\"\n" ^
        "  DESCSET 0 128 0\n" ^
        "  FUNCTION RE 13 RS 10 SPACE 32 TAB SEPCHAR 9\n" ^
        "  NAMING LCNMSTRT \"\" UCNMSTRT \"\" NAMESTRT 58 95 192-214\n" ^
        "         LCNMCHAR \".-\" UCNMCHAR \".-\" NAMECHAR 45-46\n" ^
        "         NAMECASE GENERAL NO ENTITY NO\n" ^
        "  DELIM GENERAL SGMLREF STAGO \"{\" TAGC \"}\" ETAGO \"{/\" HCRO \"&#38;#x\" SHORTREF NONE\n" ^
        "  NAMES SGMLREF\n" ^
        "  QUANTITY NONE\n" ^
        "  ENTITIES \"amp\" 38 \"lt\" 60\n" ^
        "FEATURES\n" ^
        "  MINIMIZE DATATAG NO OMITTAG NO RANK NO\n" ^
        "           SHORTTAG STARTTAG EMPTY NO UNCLOSED NO NETENABL IMMEDNET\n" ^
        "                    ENDTAG EMPTY NO UNCLOSED NO\n" ^
        "                    ATTRIB DEFAULT YES OMITNAME NO VALUE NO\n" ^
        "           EMPTYNRM YES\n" ^
        "           IMPLYDEF ATTLIST YES DOCTYPE YES ELEMENT YES ENTITY NO NOTATION YES\n" ^
        "  LINK SIMPLE NO IMPLICIT NO EXPLICIT NO\n" ^
        "  OTHER CONCUR NO SUBDOC NO FORMAL NO URN YES KEEPRSRE YES VALIDITY NOASSERT\n" ^
        "        ENTITIES REF ANY INTEGRAL YES\n" ^
        "APPINFO \"HyTime\"\n" ^
        "SEEALSO \"ISO 8879//NOTATION Custom//EN\">\n"
      val cd = SgmlDecl.parse customDeclSrc
      val csyn = SgmlDecl.syntaxOf cd
      val () = check ("custom STAGO", SgmlDecl.delimOf (csyn, SgmlDecl.STAGO) = SOME "{")
      val () = check ("custom TAGC", SgmlDecl.delimOf (csyn, SgmlDecl.TAGC) = SOME "}")
      val () = check ("custom HCRO expanded", SgmlDecl.delimOf (csyn, SgmlDecl.HCRO) = SOME "&#x")
      val () = check ("Annex J NAMESTRT 192", SgmlDecl.isNameStart (csyn, 192))
      val () = check ("SCOPE INSTANCE", SgmlDecl.scopeOf cd = SgmlDecl.ScopeInstance)
      val () = check ("APPINFO preserved", SgmlDecl.appinfoOf cd = SOME "HyTime")
      val () = check ("SEEALSO preserved", SgmlDecl.seeAlsoOf cd = ["ISO 8879//NOTATION Custom//EN"])
    in ()
    end

  fun testCatalogAndFpi () =
    let
      val () = check ("valid ISO FPI",
        case SgmlCatalog.parseFpi "ISO 8879:1986//ENTITIES Added Latin 1//EN" of
          SOME f => #ownerKind f = SgmlCatalog.IsoOwner andalso #textClass f = "ENTITIES"
        | NONE => false)
      val () = check ("valid unregistered FPI",
        case SgmlCatalog.parseFpi "-//W3C//DTD HTML 4.01//EN" of
          SOME f => #ownerKind f = SgmlCatalog.UnregisteredOwner andalso #language f = "EN"
        | NONE => false)
      val () = check ("valid registered FPI",
        case SgmlCatalog.parseFpi "+//IDN example.org//DTD Spec V1//EN//XML" of
          SOME f => #ownerKind f = SgmlCatalog.RegisteredOwner andalso #displayVersion f = SOME "XML"
        | NONE => false)
      val () = check ("invalid FPI rejected",
        not (isSome (SgmlCatalog.parseFpi "not-a-valid-fpi")))
      val () = check ("offline ISO entity bridge",
        SgmlCatalog.resolveIsoEntities "ISO 8879:1986//ENTITIES Added Latin 1//EN" = SOME Entities.IsoLat1)

      val catText =
        "-- Test TR 9401 catalog --\n" ^
        "BASE \"/opt/sgml\"\n" ^
        "OVERRIDE YES\n" ^
        "PUBLIC \"-//Test//DTD  Demo//EN\" \"demo.dtd\"\n" ^
        "DTDDECL \"-//Test//DTD Demo//EN\" \"demo.dcl\"\n" ^
        "SYSTEM \"http://example.org/x.dtd\" \"local-x.dtd\"\n" ^
        "DOCTYPE report \"report.dtd\"\n" ^
        "SGMLDECL \"default.dcl\"\n"
      val cat = SgmlCatalog.parse {baseUri = NONE} catText
      val () = check ("resolve PUBLIC normalized",
        SgmlCatalog.resolve cat {
          publicId = SOME "-//Test//DTD Demo//EN", systemId = SOME "ignored.dtd",
          kind = SgmlCatalog.LookupPublic "-//Test//DTD Demo//EN"
        } = SOME "/opt/sgml/demo.dtd")
      val () = check ("resolve DTDDECL",
        SgmlCatalog.resolve cat {
          publicId = SOME "-//Test//DTD Demo//EN", systemId = NONE,
          kind = SgmlCatalog.LookupDtdDecl "-//Test//DTD Demo//EN"
        } = SOME "/opt/sgml/demo.dcl")
      val () = check ("resolve SYSTEM",
        SgmlCatalog.resolve cat {
          publicId = NONE, systemId = SOME "http://example.org/x.dtd",
          kind = SgmlCatalog.LookupSystem "http://example.org/x.dtd"
        } = SOME "/opt/sgml/local-x.dtd")
      val () = check ("resolve DOCTYPE",
        SgmlCatalog.resolve cat {
          publicId = NONE, systemId = NONE,
          kind = SgmlCatalog.LookupDoctype "REPORT"
        } = SOME "/opt/sgml/report.dtd")
      val () = check ("resolve SGMLDECL",
        SgmlCatalog.resolve cat {
          publicId = NONE, systemId = NONE,
          kind = SgmlCatalog.LookupSgmlDecl
        } = SOME "/opt/sgml/default.dcl")
    in ()
    end

  fun testContentModelsAndAttributes () =
    let
      (* AND connector (&) in any order + inclusions + exclusions *)
      val andDoc =
        "<!DOCTYPE rec [\n" ^
        "<!ELEMENT rec - - (a & b & c?) +(note) -(bad)>\n" ^
        "<!ELEMENT (a|b|c|note|bad) - - (#PCDATA)>\n" ^
        "]>\n" ^
        "<rec><note>n1</note><b>B</b><note>n2</note><a>A</a></rec>"
      val d = Sgml.parse andDoc
      val () = check ("AND model accepts b then a with inclusions",
        #gi (Sgml.rootOf d) = "REC" andalso length (#children (Sgml.rootOf d)) = 4)

      val badExcl =
        "<!DOCTYPE rec [\n" ^
        "<!ELEMENT rec - - (a) -(note)>\n" ^
        "<!ELEMENT a - - (note?)>\n" ^
        "<!ELEMENT note - - (#PCDATA)>\n" ^
        "]><rec><a><note>x</note></a></rec>"
      val () = check ("exclusion -(note) rejects descendant",
        raisesSgml [SgmlPos.Validity] (fn () => Sgml.parse badExcl))

      (* Clause 11.2.4.3 ambiguous content model rejection *)
      val ambigDtd = "<!ELEMENT bad - - ((a, b) | (a, c))>"
      val () = check ("ambiguous Glushkov model rejected",
        raisesSgml [SgmlPos.Dtd] (fn () => SgmlDtd.parseDtd SgmlConfig.default ambigDtd))

      val ambigAnd = "<!ELEMENT bad - - (a & a)>"
      val () = check ("ambiguous AND model rejected",
        raisesSgml [SgmlPos.Dtd] (fn () => SgmlDtd.parseDtd SgmlConfig.default ambigAnd))

      (* All 15 attribute types + #CURRENT + #CONREF + #FIXED + #NOTATION data attrs *)
      val attrDoc =
        "<!DOCTYPE root [\n" ^
        "<!NOTATION png SYSTEM \"image/png\">\n" ^
        "<!ATTLIST #NOTATION png dpi NUMBER \"72\">\n" ^
        "<!ENTITY img SYSTEM \"a.png\" NDATA png [dpi=300]>\n" ^
        "<!ELEMENT root - - (item+)>\n" ^
        "<!ELEMENT item - - (#PCDATA)>\n" ^
        "<!ATTLIST item\n" ^
        "  id ID #IMPLIED\n" ^
        "  ref IDREF #IMPLIED\n" ^
        "  num NUMBER \"10\"\n" ^
        "  nu NUTOKEN \"1a\"\n" ^
        "  grp (red|green|blue) #CURRENT\n" ^
        "  fix CDATA #FIXED \"const\"\n" ^
        "  cref IDREF #CONREF\n" ^
        "  ent ENTITY #IMPLIED\n" ^
        "  notn NOTATION (png) #IMPLIED>\n" ^
        "]>\n" ^
        "<root>" ^
        "<item id=i1 grp=red num=42 nu=9x ent=img notn=png>first</item>" ^
        "<item ref=i1>inherits current</item>" ^
        "<item cref=i1>" ^
        "</root>"
      val da = Sgml.parse attrDoc
      val items = SgmlPath.findElements (SgmlPath.parse "/root/item") da
      val () = check ("3 items parsed", length items = 3)
      val () = check ("#CURRENT inherited",
        Sgml.attrOf (List.nth (items, 1), "GRP") = SOME "RED")
      val () = check ("#FIXED defaulted",
        Sgml.attrOf (List.nth (items, 0), "FIX") = SOME "const")
      val () = check ("#CONREF item empty",
        null (#children (List.nth (items, 2))))
      val () = check ("notation dataAttrDecls attached",
        case SgmlDtd.notations (Sgml.dtdOf da) of
          [n] => length (#dataAttrDecls n) = 1
        | _ => false)

      (* Duplicate ID & unresolved IDREF rejected *)
      val dupIdDoc =
        "<!DOCTYPE r [<!ELEMENT r - - (a,a)><!ELEMENT a - - EMPTY><!ATTLIST a id ID #REQUIRED>]><r><a id=x><a id=x></r>"
      val () = check ("duplicate ID rejected",
        raisesSgml [SgmlPos.Validity] (fn () => Sgml.parse dupIdDoc))

      val badIdRef =
        "<!DOCTYPE r [<!ELEMENT r - - EMPTY><!ATTLIST r ref IDREF #REQUIRED>]><r ref=missing>"
      val () = check ("unresolved IDREF rejected",
        raisesSgml [SgmlPos.Validity] (fn () => Sgml.parse badIdRef))

      val badFixed =
        "<!DOCTYPE r [<!ELEMENT r - - EMPTY><!ATTLIST r f CDATA #FIXED \"ok\">]><r f=\"nope\">"
      val () = check ("#FIXED mismatch rejected",
        raisesSgml [SgmlPos.Validity] (fn () => Sgml.parse badFixed))
    in ()
    end

  fun testSecurityAndConformanceRegressions () =
    let
      val tightLim : SgmlConfig.limits = {
        maxInputBytes = SOME 32768,
        maxElementDepth = SOME 32,
        maxEntityDepth = SOME 16,
        maxEntityExpansions = SOME 200,
        maxExpandedBytes = SOME 2048,
        maxAttributes = SOME 32,
        maxTokenBytes = SOME 1024,
        maxDtdStates = SOME 256,
        maxSubdocDepth = SOME 10,
        maxConcurInstances = SOME 4,
        maxCatalogDepth = SOME 8
      }
      val tightCfg = SgmlConfig.withLimits tightLim SgmlConfig.default

      (* Overflow-safe integer parsing in SgmlDecl.parse *)
      val hugeIntDecl =
        "<!SGML \"ISO 8879:1986\" CHARSET BASESET \"x\" DESCSET 0 99999999999999999999999999 UNUSED CAPACITY NONE SCOPE DOCUMENT SYNTAX PUBLIC \"x\" FEATURES MINIMIZE DATATAG NO OMITTAG NO RANK NO SHORTTAG NO LINK SIMPLE NO IMPLICIT NO EXPLICIT NO OTHER CONCUR NO SUBDOC NO FORMAL NO APPINFO NONE>"
      val () = check ("SgmlDecl huge integer raises Declaration error not Overflow",
        raisesSgml [SgmlPos.Declaration] (fn () => SgmlDecl.parse hugeIntDecl))
      val trailingJunkDecl =
        "<!SGML \"ISO 8879:1986\" CHARSET BASESET \"x\" DESCSET 0 12abc UNUSED CAPACITY NONE SCOPE DOCUMENT SYNTAX PUBLIC \"x\" FEATURES MINIMIZE DATATAG NO OMITTAG NO RANK NO SHORTTAG NO LINK SIMPLE NO IMPLICIT NO EXPLICIT NO OTHER CONCUR NO SUBDOC NO FORMAL NO APPINFO NONE>"
      val () = check ("SgmlDecl non-digit int rejected",
        raisesSgml [SgmlPos.Declaration] (fn () => SgmlDecl.parse trailingJunkDecl))

      (* SgmlDecl quote escaping when APPINFO contains both double and single quotes *)
      val dualQuoteDecl = SgmlDecl.withAppinfo (SOME "a\"b'c") SgmlDecl.basic
      val dqRound = SgmlDecl.parse (SgmlDecl.toString dualQuoteDecl)
      val () = check ("SgmlDecl dual-quote APPINFO roundtrips",
        isSome (SgmlDecl.appinfoOf dqRound))

      (* FPI unavailable indicator round-trip (`+//Owner//DTD -//My DTD//EN//XML`) *)
      val unavailFpi = "+//IDN example.org//DTD -//Private Spec//EN//XML"
      val () = check ("FPI unavailable indicator parses and formats back",
        case SgmlCatalog.parseFpi unavailFpi of
          SOME f => #unavailable f andalso #description f = "Private Spec"
                    andalso SgmlCatalog.formatFpi f = unavailFpi
        | NONE => false)

      (* OASIS TR 9401 OVERRIDE NO on DELEGATE + diamond-DAG catalog memoization *)
      val () =
        let
          val catMain = OS.FileSys.tmpName ()
          val catDel = OS.FileSys.tmpName ()
          fun writeF (p, s) =
            let val o1 = TextIO.openOut p
            in (TextIO.output (o1, s); TextIO.closeOut o1) handle ex => (TextIO.closeOut o1; raise ex) end
          val () = writeF (catDel, "PUBLIC \"-//Test//DTD X//EN\" \"/del/x.dtd\"\n")
          val () = writeF (catMain,
            "OVERRIDE NO\nDELEGATE \"-//Test//\" \"" ^ catDel ^ "\"\n" ^
            "CATALOG \"" ^ catDel ^ "\"\nCATALOG \"" ^ catDel ^ "\"\n")
          val cat = SgmlCatalog.parseFile catMain
          val noSys = SgmlCatalog.resolve cat {
            publicId = SOME "-//Test//DTD X//EN", systemId = NONE,
            kind = SgmlCatalog.LookupPublic "-//Test//DTD X//EN"
          }
          val withSys = SgmlCatalog.resolve cat {
            publicId = SOME "-//Test//DTD X//EN", systemId = SOME "explicit.dtd",
            kind = SgmlCatalog.LookupPublic "-//Test//DTD X//EN"
          }
          val () = OS.FileSys.remove catMain handle _ => ()
          val () = OS.FileSys.remove catDel handle _ => ()
        in
          check ("DELEGATE resolves when no systemId", noSys = SOME "/del/x.dtd");
          check ("DELEGATE under OVERRIDE NO ignored when systemId present", withSys = NONE)
        end

      (* Deeply nested content model ((((...)))) rejected by depth cap, no stack overflow *)
      val deepModel =
        "<!ELEMENT deep - - " ^
        String.concat (List.tabulate (180, fn _ => "(")) ^ "a" ^
        String.concat (List.tabulate (180, fn _ => ")")) ^ ">"
      val () = check ("deeply nested content model rejected with Limit",
        raisesSgml [SgmlPos.Limit] (fn () => SgmlDtd.parseDtd SgmlConfig.default deepModel))

      (* Deeply nested DTD INCLUDE marked sections rejected with Limit *)
      val deepMsDtd =
        String.concat (List.tabulate (50, fn _ => "<![INCLUDE[")) ^
        "<!ELEMENT a - - EMPTY>" ^
        String.concat (List.tabulate (50, fn _ => "]]>"))
      val () = check ("deeply nested DTD marked sections rejected with Limit",
        raisesSgml [SgmlPos.Limit] (fn () => SgmlDtd.parseDtd tightCfg deepMsDtd))

      (* Invalid marked section status keyword rejected *)
      val () = check ("invalid DTD marked section status rejected",
        raisesSgml [SgmlPos.Dtd] (fn () => SgmlDtd.parseDtd SgmlConfig.default "<![BOGUS[<!ELEMENT a - - EMPTY>]]>"))
      val () = check ("invalid instance marked section status rejected",
        raisesSgml [SgmlPos.Syntax] (fn () => Sgml.parse "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)>]><d><![BOGUS[hi]]></d>"))

      (* Full Clause 11.2.4.3 1-unambiguity on AND-containing content models *)
      val () = check ("ambiguous ((a, b?) & b) rejected",
        raisesSgml [SgmlPos.Dtd] (fn () => SgmlDtd.parseDtd SgmlConfig.default "<!ELEMENT d - - ((a, b?) & b)>"))
      val () = check ("ambiguous ((a?, a) & c) rejected",
        raisesSgml [SgmlPos.Dtd] (fn () => SgmlDtd.parseDtd SgmlConfig.default "<!ELEMENT d - - ((a?, a) & c)>"))
      val () = check ("ambiguous (#PCDATA & #PCDATA) rejected",
        raisesSgml [SgmlPos.Dtd] (fn () => SgmlDtd.parseDtd SgmlConfig.default "<!ELEMENT d - - (#PCDATA & #PCDATA)>"))
      val () = check ("unambiguous ((a, b) & (c, b))* accepted",
        isSome (SgmlDtd.lookupElement (SgmlDtd.parseDtd SgmlConfig.default "<!ELEMENT d - - ((a, b) & (c, b))*>", "D")))

      (* ISO 8879 Clause 10.5.3: PE inside general entity literal + GE inside ATTLIST default *)
      val peInGeDoc =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY % pe \"hello\"><!ENTITY ge \"%pe; world\">]><d>&ge;</d>"
      val () = check ("PE expanded inside general entity literal",
        Sgml.textContent (Sgml.rootOf (Sgml.parse peInGeDoc)) = "hello world")

      val geInDefDoc =
        "<!DOCTYPE d [<!ELEMENT d - - EMPTY><!ENTITY ge \"world\"><!ATTLIST d a CDATA \"hi &ge;\">]><d>"
      val () = check ("GE expanded inside ATTLIST default value",
        Sgml.attrOf (Sgml.rootOf (Sgml.parse geInDefDoc), "A") = SOME "hi world")

      (* Security: DTD defaulted-attribute entity expansion bomb & quadratic default bomb *)
      val defAttrEntBomb =
        "<!DOCTYPE d [<!ELEMENT d - - EMPTY>" ^
        "<!ENTITY e0 \"AAAAAAAAAAAAAAAA\">" ^
        String.concat (List.tabulate (12, fn i =>
          "<!ENTITY e" ^ Int.toString (i + 1) ^ " \"&e" ^ Int.toString i ^ ";&e" ^ Int.toString i ^ ";\">")) ^
        "<!ATTLIST d a CDATA \"&e12;\">]><d>"
      val () = check ("defaulted attribute entity bomb caught by Limit",
        raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg defAttrEntBomb))

      val quadDefAttrBomb =
        "<!DOCTYPE d [<!ELEMENT d - - (e+)><!ELEMENT e - - EMPTY>" ^
        "<!ATTLIST e a CDATA \"" ^ String.concat (List.tabulate (256, fn _ => "X")) ^ "\">]>" ^
        "<d>" ^ String.concat (List.tabulate (20, fn _ => "<e>")) ^ "</d>"
      val () = check ("quadratic defaulted attribute byte bomb caught by Limit",
        raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg quadDefAttrBomb))

      (* Security: CDATA internal entity quadratic expansion bomb in content & attribute *)
      val bigCdata = String.concat (List.tabulate (256, fn _ => "A"))
      val cdataEntBomb =
        "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY c CDATA \"" ^ bigCdata ^ "\">]><d>" ^
        String.concat (List.tabulate (15, fn _ => "&c;")) ^ "</d>"
      val () = check ("CDATA entity expansion bomb in content caught by Limit",
        raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg cdataEntBomb))

      val cdataAttrBomb =
        "<!DOCTYPE d [<!ELEMENT d - - EMPTY><!ATTLIST d a CDATA #IMPLIED><!ENTITY c CDATA \"" ^ bigCdata ^ "\">]><d a=\"" ^
        String.concat (List.tabulate (10, fn _ => "&c;")) ^ "\">"
      val () = check ("CDATA entity expansion bomb in attribute caught by Limit",
        raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg cdataAttrBomb))

      (* Security: SUBDOC binary-tree exponential bomb caught by shared expansion budget *)
      val subTree =
        List.tabulate (8, fn i =>
          ("s" ^ Int.toString i ^ ".sgm",
           "<!DOCTYPE s [<!ELEMENT s - - (#PCDATA)><!ENTITY n SYSTEM \"s" ^
           Int.toString (i + 1) ^ ".sgm\" SUBDOC>]><s >&n;&n;</s>")) @
        [("s8.sgm", "<!DOCTYPE s [<!ELEMENT s - - (#PCDATA)>]><s>" ^ bigCdata ^ "</s>")]
      val subTreeCfg = SgmlConfig.withResolver (SgmlConfig.InMemory {
        byPublic = [], bySystem = subTree, byEntity = []
      }) tightCfg
      val () = check ("SUBDOC binary-tree exponential bomb caught by Limit",
        raisesSgml [SgmlPos.Limit] (fn () =>
          Sgml.parseWith subTreeCfg
            "<!DOCTYPE r [<!ELEMENT r - - (#PCDATA)><!ENTITY s0 SYSTEM \"s0.sgm\" SUBDOC>]><r>&s0;</r>"))

      (* Security: ENTITIES REF NONE enforced *)
      val bf = SgmlDecl.featuresOf SgmlDecl.basic
      val noEntFeat = {
        datatag = false, omittag = false, rank = false, shorttag = #shorttag bf,
        emptynrm = false, implydef = #implydef bf,
        linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
        concur = NONE, subdoc = NONE, formal = false, urn = false,
        keepRsRe = false, validity = SgmlDecl.ValidityType,
        entitiesRef = SgmlDecl.EntRefNone, entitiesIntegral = false
      }
      val noEntCfg = SgmlConfig.withDecl (SgmlDecl.withFeatures noEntFeat SgmlDecl.basic) SgmlConfig.default
      val () = check ("ENTITIES REF NONE forbids general entity ref",
        raisesSgml [SgmlPos.Entity] (fn () =>
          Sgml.parseWith noEntCfg "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ENTITY x \"hi\">]><d>&x;</d>"))

      (* Security: giant comment inside internal subset & <!SGML> caught by maxTokenBytes *)
      val bigSubsetCom =
        "<!DOCTYPE d [ -- " ^ String.concat (List.tabulate (1500, fn _ => "z")) ^ " -- <!ELEMENT d - - EMPTY>]><d>"
      val () = check ("giant comment in internal subset caught by maxTokenBytes",
        raisesSgml [SgmlPos.Limit] (fn () => Sgml.parseWith tightCfg bigSubsetCom))

      (* Security: SgmlDtd.parseDtd enforces maxInputBytes *)
      val () = check ("SgmlDtd.parseDtd enforces maxInputBytes",
        raisesSgml [SgmlPos.Limit] (fn () =>
          SgmlDtd.parseDtd (SgmlConfig.withLimits {
            maxInputBytes = SOME 64, maxElementDepth = SOME 32, maxEntityDepth = SOME 16,
            maxEntityExpansions = SOME 100, maxExpandedBytes = SOME 1024, maxAttributes = SOME 32,
            maxTokenBytes = SOME 512, maxDtdStates = SOME 128, maxSubdocDepth = SOME 4,
            maxConcurInstances = SOME 2, maxCatalogDepth = SOME 8
          } SgmlConfig.default)
          ("<!ELEMENT a - - EMPTY>" ^ String.concat (List.tabulate (100, fn _ => " ")))))

      (* Security: Catalog resolver blocks URI-scheme & NUL-byte SYSTEM fallback *)
      val uriCatCfg = SgmlConfig.withResolver (SgmlConfig.Catalog {
        catalog = SgmlCatalog.empty, allowFilesystem = true, offlineIsoEntities = false
      }) SgmlConfig.default
      val () = check ("Catalog blocks unmapped http:// SYSTEM fallback",
        raisesSgml [SgmlPos.Entity] (fn () => Sgml.parseWith uriCatCfg "<!DOCTYPE d SYSTEM \"http://127.0.0.1/evil.dtd\"><d>"))
      val () = check ("Catalog blocks NUL-byte SYSTEM path",
        raisesSgml [SgmlPos.Entity] (fn () => Sgml.parseWith uriCatCfg "<!DOCTYPE d SYSTEM \"foo\000bar.dtd\"><d>"))
    in ()
    end

  val suite =
    Test.describe "sgml/decl_dtd" [
      Test.it "builtin_decls_and_custom_syntax" testBuiltinDeclsRoundTrip,
      Test.it "catalog_tr9401_and_fpi" testCatalogAndFpi,
      Test.it "content_models_and_attributes" testContentModelsAndAttributes,
      Test.it "security_and_conformance_regressions" testSecurityAndConformanceRegressions
    ]
end

structure SgmlDeclDtdMain = Main (struct val name = "sgml/decl_dtd" val tests = SgmlDeclDtdSuite.suite end)
val () = SgmlDeclDtdMain.main ()
