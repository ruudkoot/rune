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

  val suite =
    Test.describe "sgml/decl_dtd" [
      Test.it "builtin_decls_and_custom_syntax" testBuiltinDeclsRoundTrip,
      Test.it "catalog_tr9401_and_fpi" testCatalogAndFpi,
      Test.it "content_models_and_attributes" testContentModelsAndAttributes
    ]
end

structure SgmlDeclDtdMain = Main (struct val name = "sgml/decl_dtd" val tests = SgmlDeclDtdSuite.suite end)
val () = SgmlDeclDtdMain.main ()
