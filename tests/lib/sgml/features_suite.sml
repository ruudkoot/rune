(* libraries: test/unit encoding unicode sgml *)
(* Full ISO 8879 optional features test suite: Clause 7.6.1 RS/RE, OMITTAG,
   SHORTTAG, SHORTREF/USEMAP, RANK, DATATAG, SUBDOC, CONCUR, LINK (SIMPLE/
   IMPLICIT/EXPLICIT), CDATA/RCDATA, marked sections, and SCOPE INSTANCE
   (docs/plans/lib/sgml.md, M11). *)
structure SgmlFeaturesSuite =
struct
  val check = Expect.that

  fun testClause761RsRe () =
    let
      val src =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (p+)>\n" ^
        "<!ELEMENT p - - (#PCDATA | em)*>\n" ^
        "<!ELEMENT em - - (#PCDATA)>\n" ^
        "]>\n" ^
        "<doc>\n" ^
        "<p>\n" ^
        "line1\n" ^
        "line2\n" ^
        "</p>\n" ^
        "<p><!-- comment -->\n" ^
        "after-comment-re\n" ^
        "</p>\n" ^
        "<p>&#13;explicit</p>\n" ^
        "</doc>\n"
      val d = Sgml.parse src
      val ps = SgmlPath.findElements (SgmlPath.parse "/doc/p") d
      val () = check ("3 paragraphs", length ps = 3)
      val () = check ("first and last RE ignored",
        Sgml.textContent (List.nth (ps, 0)) = "line1\nline2")
      val () = check ("RE after comment at start of p ignored",
        Sgml.textContent (List.nth (ps, 1)) = "after-comment-re")
      val () = check ("numeric &#13; kept as data",
        Sgml.textContent (List.nth (ps, 2)) = "\nexplicit")
    in ()
    end

  fun testOmittagAndShorttag () =
    let
      val src =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc O O (head, body)>\n" ^
        "<!ELEMENT head O O (title)>\n" ^
        "<!ELEMENT title - - (#PCDATA)>\n" ^
        "<!ELEMENT body O O (p+)>\n" ^
        "<!ELEMENT p - O (#PCDATA | em)*>\n" ^
        "<!ELEMENT em - - (#PCDATA)>\n" ^
        "<!ATTLIST p align (left|right) #IMPLIED>\n" ^
        "]>\n" ^
        "<title/My Doc/\n" ^
        "<p right<em/Hi/ <>there</>\n" ^
        "<p>second</>"
      val d = Sgml.parse src
      val () = check ("omitted root DOC inferred", #gi (Sgml.rootOf d) = "DOC")
      val () = check ("omitted HEAD/TITLE inferred",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "/doc/head/title") d) = SOME "My Doc")
      val ps = SgmlPath.findElements (SgmlPath.parse "/doc/body/p") d
      val () = check ("2 paragraphs (incl. empty start-tag <> repeating EM and empty end-tag </>)", length ps = 2)
      val () = check ("omitted attribute name right => ALIGN=RIGHT",
        Sgml.attrOf (List.nth (ps, 0), "ALIGN") = SOME "RIGHT")
      val () = check ("NET em + empty start-tag <> + unclosed start-tag",
        Sgml.textContent (List.nth (ps, 0)) = "Hi there")
      val () = check ("second paragraph closed by empty end-tag </>",
        Sgml.textContent (List.nth (ps, 1)) = "second")
    in ()
    end

  fun testShortrefAndUsemap () =
    let
      val src =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (p+)>\n" ^
        "<!ELEMENT p - O (#PCDATA | q)*>\n" ^
        "<!ELEMENT q - - (#PCDATA)>\n" ^
        "<!ENTITY qs STARTTAG \"q\">\n" ^
        "<!ENTITY qe ENDTAG \"q\">\n" ^
        "<!SHORTREF pm '\"' qs>\n" ^
        "<!SHORTREF qm '\"' qe>\n" ^
        "<!USEMAP pm p>\n" ^
        "<!USEMAP qm q>\n" ^
        "]>\n" ^
        "<doc><p>Say \"hello\"<!USEMAP #EMPTY> and \"literal\"</doc>"
      val d = Sgml.parse src
      val p = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/p") d)
      val q = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/p/q") d)
      val () = check ("SHORTREF opened Q", Sgml.textContent q = "hello")
      val () = check ("USEMAP #EMPTY disabled quotes",
        String.isSubstring "\"literal\"" (Sgml.textContent p))
    in ()
    end

  fun testRankAndDatatag () =
    let
      (* RANK *)
      val rankSrc =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (h1 | h2)+>\n" ^
        "<!ELEMENT (h 1 | h 2) - - (#PCDATA)>\n" ^
        "]><doc><h2>Two</h><h>Also Two</h><h1>One</h1><h>Also One</h></doc>"
      val dr = Sgml.parse rankSrc
      val kids = List.mapPartial (fn Sgml.Element e => SOME (#gi e) | _ => NONE) (#children (Sgml.rootOf dr))
      val () = check ("RANK resolved stems", kids = ["H2", "H2", "H1", "H1"])

      (* DATATAG (ISO 8879 Clause 7.3.1.1 / 11.2.4.1) *)
      val baseFeat = SgmlDecl.featuresOf SgmlDecl.basic
      val dtFeat = {
        datatag = true, omittag = true, rank = false,
        shorttag = #shorttag baseFeat, emptynrm = false, implydef = #implydef baseFeat,
        linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
        concur = NONE, subdoc = NONE, formal = false, urn = false,
        keepRsRe = false, validity = SgmlDecl.ValidityType,
        entitiesRef = SgmlDecl.EntRefAny, entitiesIntegral = false
      }
      val dtCfg = SgmlConfig.withDecl (SgmlDecl.withFeatures dtFeat SgmlDecl.basic) SgmlConfig.default
      val dtSrc =
        "<!DOCTYPE entry [\n" ^
        "<!ELEMENT entry - - ([term, \":\"], def)>\n" ^
        "<!ELEMENT term O O (#PCDATA)>\n" ^
        "<!ELEMENT def O O (#PCDATA)>\n" ^
        "]><entry>SGML:Standard Generalized Markup Language</entry>"
      val ddt = Sgml.parseWith dtCfg dtSrc
      val term = valOf (SgmlPath.findFirst (SgmlPath.parse "/entry/term") ddt)
      val defn = valOf (SgmlPath.findFirst (SgmlPath.parse "/entry/def") ddt)
      val () = check ("DATATAG closed term at ':' keeping ':'", Sgml.textContent term = "SGML:")
      val () = check ("DATATAG inferred def after ':'", Sgml.textContent defn = "Standard Generalized Markup Language")
    in ()
    end

  fun testSubdocConcurLinkAndScopeInstance () =
    let
      (* SUBDOC via InMemory resolver *)
      val subCfg =
        SgmlConfig.withResolver (SgmlConfig.InMemory {
          byPublic = [],
          bySystem = [("sub.sgm", "<!DOCTYPE sub [<!ELEMENT sub - - (#PCDATA)><!ATTLIST sub id ID #IMPLIED>]><sub id=same>inside</sub>")],
          byEntity = []
        }) SgmlConfig.default
      val subSrc =
        "<!DOCTYPE main [\n" ^
        "<!ELEMENT main - - (#PCDATA)>\n" ^
        "<!ATTLIST main id ID #IMPLIED>\n" ^
        "<!ENTITY s1 SYSTEM \"sub.sgm\" SUBDOC>\n" ^
        "]><main id=same>before &s1; after</main>"
      val ds = Sgml.parseWith subCfg subSrc
      val hasSub = List.exists (fn Sgml.Subdoc {entityName = "s1", ...} => true | _ => false)
                     (#children (Sgml.rootOf ds))
      val () = check ("SUBDOC parsed with isolated ID space", hasSub)
      val () = check ("entityInventory recorded SUBDOC for future SDIF",
        List.exists (fn r => #kind r = SgmlConfig.SubdocEntity andalso #name r = "s1")
          (Sgml.entityInventoryOf ds))

      (* CONCUR *)
      val baseFeat = SgmlDecl.featuresOf SgmlDecl.basic
      val concurFeat = {
        datatag = false, omittag = false, rank = false,
        shorttag = #shorttag baseFeat, emptynrm = false, implydef = #implydef baseFeat,
        linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
        concur = SOME 2, subdoc = NONE, formal = false, urn = false,
        keepRsRe = false, validity = SgmlDecl.ValidityType,
        entitiesRef = SgmlDecl.EntRefAny, entitiesIntegral = false
      }
      val concurCfg = SgmlConfig.withDecl (SgmlDecl.withFeatures concurFeat SgmlDecl.basic) SgmlConfig.default
      val concurSrc =
        "<!DOCTYPE logical [<!ELEMENT logical - - (p+)><!ELEMENT p - - (#PCDATA)>]>\n" ^
        "<!DOCTYPE pages [<!ELEMENT pages - - (page+)><!ELEMENT page - - (#PCDATA)>]>\n" ^
        "<(logical)logical><(pages)pages><(pages)page><(logical)p>Shared text</(logical)p></(pages)page></(pages)pages></(logical)logical>"
      val dc = Sgml.parseWith concurCfg concurSrc
      val () = check ("CONCUR governing root", #gi (Sgml.rootOf dc) = "LOGICAL")
      val () = check ("CONCUR second instance captured",
        case Sgml.concurOf dc of
          [("PAGES", pe)] => #gi pe = "PAGES" andalso Sgml.textContent pe = "Shared text"
        | _ => false)
      val () = check ("SgmlPath ^(pages)/page finds concurrent element",
        Option.map Sgml.textContent (SgmlPath.findFirst (SgmlPath.parse "^(pages)/page") dc) = SOME "Shared text")

      (* LINK IMPLICIT *)
      val linkSrc =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (p+)>\n" ^
        "<!ELEMENT p - - (#PCDATA)>\n" ^
        "]>\n" ^
        "<!LINKTYPE fmt doc #IMPLIED [\n" ^
        "<!ATTLIST p font CDATA \"roman\">\n" ^
        "<!LINK #INITIAL p [font=\"italic\"]>\n" ^
        "]>\n" ^
        "<doc><p>styled</p></doc>"
      val dl = Sgml.parseWith (SgmlConfig.withActiveLinktypes ["fmt"] SgmlConfig.default) linkSrc
      val lp = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/p") dl)
      val () = check ("LINK IMPLICIT attached linkAttributes",
        case #linkAttributes lp of
          [("FMT", [a])] => #name a = "FONT" andalso #value a = "italic"
        | _ => false)
      val () = check ("ESIS includes link attr 'aFMT FONT CDATA italic'",
        String.isSubstring "aFMT FONT CDATA italic\n" (Sgml.toEsis dl))

      (* CDATA & RCDATA declared content *)
      val cdataSrc =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (script, title)>\n" ^
        "<!ELEMENT script - - CDATA>\n" ^
        "<!ELEMENT title - - RCDATA>\n" ^
        "<!ENTITY amp CDATA \"&\">\n" ^
        "]><doc><script>if (a < b && c > d) { /* <!-- literal --> */ }</script><title>A &amp; B <not-a-tag></title></doc>"
      val dcr = Sgml.parse cdataSrc
      val sc = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/script") dcr)
      val ti = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/title") dcr)
      val () = check ("CDATA preserves < & <!-- literally",
        String.isSubstring "a < b && c > d" (Sgml.textContent sc))
      val () = check ("RCDATA expands &amp; while keeping <not-a-tag>",
        Sgml.textContent ti = "A & B <not-a-tag>")

      (* SCOPE INSTANCE: Reference Concrete Syntax in prolog, custom `{` `}` in instance! *)
      val scopeInstSrc =
        "<!SGML \"ISO 8879:1986\"\n" ^
        "CHARSET BASESET \"ISO 646:1983//CHARSET International Reference Version (IRV)//ESC 2/5 4/0\"\n" ^
        "  DESCSET 0 9 UNUSED 9 2 9 11 2 UNUSED 13 1 13 14 18 UNUSED 32 95 32 127 1 UNUSED\n" ^
        "CAPACITY SGMLREF TOTALCAP 35000\n" ^
        "SCOPE INSTANCE\n" ^
        "SYNTAX SHUNCHAR NONE\n" ^
        "  BASESET \"ISO 646:1983//CHARSET International Reference Version (IRV)//ESC 2/5 4/0\"\n" ^
        "  DESCSET 0 128 0\n" ^
        "  FUNCTION RE 13 RS 10 SPACE 32 TAB SEPCHAR 9\n" ^
        "  NAMING LCNMSTRT \"\" UCNMSTRT \"\" LCNMCHAR \".-\" UCNMCHAR \".-\" NAMECASE GENERAL YES ENTITY NO\n" ^
        "  DELIM GENERAL SGMLREF STAGO \"{\" TAGC \"}\" ETAGO \"{/\" SHORTREF NONE\n" ^
        "  NAMES SGMLREF QUANTITY SGMLREF\n" ^
        "FEATURES MINIMIZE DATATAG NO OMITTAG NO RANK NO SHORTTAG YES\n" ^
        "  LINK SIMPLE NO IMPLICIT NO EXPLICIT NO\n" ^
        "  OTHER CONCUR NO SUBDOC NO FORMAL NO\n" ^
        "APPINFO NONE>\n" ^
        "<!DOCTYPE box [<!ELEMENT box - - (#PCDATA)>]>\n" ^
        "{box}Hello custom syntax!{/box}"
      val dsi = Sgml.parse scopeInstSrc
      val () = check ("SCOPE INSTANCE custom delimiters parsed",
        #gi (Sgml.rootOf dsi) = "BOX" andalso Sgml.textContent (Sgml.rootOf dsi) = "Hello custom syntax!")
    in ()
    end

  val suite =
    Test.describe "sgml/features" [
      Test.it "clause_761_rs_re" testClause761RsRe,
      Test.it "omittag_and_shorttag" testOmittagAndShorttag,
      Test.it "shortref_and_usemap" testShortrefAndUsemap,
      Test.it "rank_and_datatag" testRankAndDatatag,
      Test.it "subdoc_concur_link_cdata_scope_instance" testSubdocConcurLinkAndScopeInstance
    ]
end

structure SgmlFeaturesMain = Main (struct val name = "sgml/features" val tests = SgmlFeaturesSuite.suite end)
val () = SgmlFeaturesMain.main ()
