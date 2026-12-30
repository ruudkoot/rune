(* libraries: test/unit xml xdm xpath xslt uri encoding *)
(* Unit and differential tests for XSLT 3.0 templates, patterns, priorities,
   modes, tunnel params, sorting, TVTs/AVTs, static params, use-when, shadow
   attributes, keys, numbering, analyze-string, try/catch, strip-space,
   character maps, result-document, xsl:evaluate sandboxing, and transformStream
   (docs/plans/lib/xml-part2.md, M10). *)

structure XsltTemplatesTests =
struct
  val check = Expect.that

  fun qn loc : XmlName.qname = {uri = NONE, localName = loc, prefix = NONE}
  fun qnNs (u, loc) : XmlName.qname = {uri = SOME u, localName = loc, prefix = NONE}

  fun runStr (ccfg, rcfg, xslStr, xmlStrOpt) : string =
    let
      val ss = Xslt.compileStylesheet ccfg (Xml.parse xslStr)
      val docOpt = Option.map (fn s => Xdm.fromDocument (Xml.parse s)) xmlStrOpt
      val res = Xslt.transform rcfg ss docOpt
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun runSimple (xslStr, xmlStr) : string =
    runStr (Xslt.defaultCompile, Xslt.defaultRun, xslStr, SOME xmlStr)

  fun expectErrorCode (label : string, expectedCode : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ expectedCode ^ ")", got = SOME expectedCode)
    end

  fun testPatternsAndPriorities () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:p='urn:p'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>[<xsl:apply-templates select='root/node() | root/@*'/>]</xsl:template>" ^
        "  <xsl:template match='*'>wild;</xsl:template>" ^
        "  <xsl:template match='p:*'>pref;</xsl:template>" ^
        "  <xsl:template match='item'>item;</xsl:template>" ^
        "  <xsl:template match='root/item[@special=\"yes\"]'>spec;</xsl:template>" ^
        "  <xsl:template match='item[1]'>first-item;</xsl:template>" ^
        "  <xsl:template match='a | root/b'>ab(<xsl:value-of select='local-name()'/>);</xsl:template>" ^
        "  <xsl:template match='b'>b-plain;</xsl:template>" ^
        "  <xsl:template match='@id'>attr-id=<xsl:value-of select='.'/>;</xsl:template>" ^
        "  <xsl:template match='@*'>attr-wild;</xsl:template>" ^
        "  <xsl:template match='comment()'>cmt(<xsl:value-of select='.'/>);</xsl:template>" ^
        "  <xsl:template match='processing-instruction(go)'>pi(<xsl:value-of select='.'/>);</xsl:template>" ^
        "  <xsl:template match='* except (item | a | b | p:*)'>other(<xsl:value-of select='local-name()'/>);</xsl:template>" ^
        "</xsl:stylesheet>"
      val xml =
        "<root xmlns:p='urn:p' id='7' extra='x'>" ^
        "  <item/>" ^
        "  <item special='yes'/>" ^
        "  <item/>" ^
        "  <p:foo/>" ^
        "  <a/><b/>" ^
        "  <z/>" ^
        "  <!--hi--><?go now?>" ^
        "</root>"
      val out = runSimple (xsl, xml)
    in
      (* Note: in XSLT union 'a | root/b', 'root/b' gets priority 0.5 beating 'b' (0.0)!
         '* except (...)' gets priority 0.5 beating '*' (-0.5)!
         'item[1]' gets 0.5, 'root/item[@special]' gets 0.5 (both 0.5; first item isn't special so matches item[1]). *)
      check ("attr-id beats attr-wild", String.isSubstring "attr-id=7;" out andalso String.isSubstring "attr-wild;" out);
      check ("item[1] positional match", String.isSubstring "first-item;" out);
      check ("root/item[@special] beats item", String.isSubstring "spec;" out);
      check ("plain item matches 3rd item", String.isSubstring "item;" out);
      check ("prefix:* beats *", String.isSubstring "pref;" out);
      check ("union per-branch priority: root/b (0.5) beats b (0.0)", String.isSubstring "ab(a);ab(b);" out);
      check ("except pattern matches z", String.isSubstring "other(z);" out);
      check ("comment() and processing-instruction(go)", String.isSubstring "cmt(hi);pi(now);" out)
    end

  fun testModesAndBuiltInRules () =
    let
      val xml = "<r id='1'><a>hi</a><b><c>yo</c></b><!--cm--></r>"
      fun runMode (onNoMatch : string, extra : string) =
        runSimple (
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
          "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
          "  <xsl:mode on-no-match='" ^ onNoMatch ^ "'/>" ^ extra ^
          "</xsl:stylesheet>", xml)
      val shallowCopyWithDrop =
        runMode ("shallow-copy", "<xsl:template match='b'/>")
      val deepCopy = runMode ("deep-copy", "")
      val shallowSkipWithA =
        runSimple (
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
          "  <xsl:output method='text'/>" ^
          "  <xsl:mode on-no-match='shallow-skip'/>" ^
          "  <xsl:template match='c'>FOUND:<xsl:value-of select='.'/></xsl:template>" ^
          "</xsl:stylesheet>", xml)
      val deepSkip =
        runSimple (
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
          "  <xsl:output method='text'/>" ^
          "  <xsl:mode on-no-match='deep-skip'/>" ^
          "  <xsl:template match='c'>NEVER</xsl:template>" ^
          "</xsl:stylesheet>", xml)
      val namedMode =
        runStr (Xslt.defaultCompile, Xslt.withInitialMode (qn "m1") Xslt.defaultRun,
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
          "  <xsl:output method='text'/>" ^
          "  <xsl:template match='/' mode='m1'><xsl:apply-templates select='//a' mode='#current'/></xsl:template>" ^
          "  <xsl:template match='a' mode='m1'>M1:<xsl:value-of select='.'/></xsl:template>" ^
          "  <xsl:template match='a'>DEF:<xsl:value-of select='.'/></xsl:template>" ^
          "</xsl:stylesheet>", SOME xml)
    in
      check ("shallow-copy identity minus dropped <b>", shallowCopyWithDrop = "<r id=\"1\"><a>hi</a><!--cm--></r>");
      check ("deep-copy reproduces whole tree", deepCopy = "<r id=\"1\"><a>hi</a><b><c>yo</c></b><!--cm--></r>");
      check ("shallow-skip descends to match <c> skipping text", shallowSkipWithA = "FOUND:yo");
      check ("deep-skip stops at root", deepSkip = "");
      check ("withInitialMode + #current", namedMode = "M1:hi");
      expectErrorCode ("on-no-match='fail' raises XTDE0555", "XTDE0555", fn () =>
        runMode ("fail", ""));
      expectErrorCode ("on-multiple-match='fail' raises XTDE0540", "XTDE0540", fn () =>
        runSimple (
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
          "  <xsl:mode on-multiple-match='fail'/>" ^
          "  <xsl:template match='a'>1</xsl:template>" ^
          "  <xsl:template match='a'>2</xsl:template>" ^
          "</xsl:stylesheet>", xml))
    end

  fun testImportsIncludesNextMatchAndTunnels () =
    let
      val baseDoc = Xml.parse
        ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
         "  <xsl:template match='x'>BASE(<xsl:value-of select='.'/>)</xsl:template>" ^
         "</xsl:stylesheet>")
      val incDoc = Xml.parse
        ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
         "  <xsl:template name='helper'><xsl:param name='t' tunnel='yes'/>T=<xsl:value-of select='$t'/></xsl:template>" ^
         "</xsl:stylesheet>")
      fun resolver u =
        case Uri.toString u of
          "urn:test:base.xsl" => SOME baseDoc
        | "urn:test:inc.xsl" => SOME incDoc
        | "urn:test:cyc.xsl" => SOME (Xml.parse "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:import href='urn:test:cyc.xsl'/></xsl:stylesheet>")
        | _ => NONE
      val ccfg = Xslt.withImportResolver resolver Xslt.defaultCompile
      val mainXsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:import href='urn:test:base.xsl'/>" ^
        "  <xsl:include href='urn:test:inc.xsl'/>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:apply-templates select='r/wrap'>" ^
        "      <xsl:with-param name='t' select=\"'TUNNEL_OK'\" tunnel='yes'/>" ^
        "    </xsl:apply-templates>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='x' priority='2'>HI[<xsl:next-match/>]</xsl:template>" ^
        "  <xsl:template match='x' priority='1'>MID[<xsl:apply-imports/>|<xsl:call-template name='helper'/>]</xsl:template>" ^
        "</xsl:stylesheet>"
      val out = runStr (ccfg, Xslt.defaultRun, mainXsl, SOME "<r><wrap><x>42</x></wrap></r>")
    in
      check ("import precedence + next-match + apply-imports + include + tunnel across built-in",
        out = "HI[MID[BASE(42)|T=TUNNEL_OK]]");
      expectErrorCode ("circular xsl:import raises XTSE0210", "XTSE0210", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:import href='urn:test:cyc.xsl'/></xsl:stylesheet>"))
    end

  fun testTvtsStaticParamsUseWhenAndShadowAttrs () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' expand-text='yes'>" ^
        "  <xsl:param name='debug' static='yes' select='false()'/>" ^
        "  <xsl:param name='sortOrder' static='yes' select=\"'ascending'\"/>" ^
        "  <xsl:variable name='banner' static='yes' select=\"if ($debug) then 'DBG' else 'PRD'\"/>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes' _indent=\"{if ($debug) then 'yes' else 'no'}\"/>" ^
        "  <xsl:template match='/'>" ^
        "    <res mode='{$banner}' braces='{{lit}}'>" ^
        "      <tag use-when='$debug' xsl:use-when='$debug'>debug-only</tag>" ^
        "      <xsl:if use-when='$debug' test='true()'><dbg>ON</dbg></xsl:if>" ^
        "      <xsl:if use-when='not($debug)' test='true()'><prd>OFF</prd></xsl:if>" ^
        "      <items>" ^
        "        <xsl:for-each select='r/n'>" ^
        "          <xsl:sort select='.' data-type='number' _order='{$sortOrder}'/>" ^
        "          <i>{.}</i>" ^
        "        </xsl:for-each>" ^
        "      </items>" ^
        "      <esc>{{{count(r/n)}}}</esc>" ^
        "    </res>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val xml = "<r><n>3</n><n>1</n><n>2</n></r>"
      val outProd = runSimple (xsl, xml)
      val ccfgDbg =
        Xslt.withStaticParam (qn "sortOrder", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, "descending"))))
          (Xslt.withStaticParam (qn "debug", Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Boolean, "true")))) Xslt.defaultCompile)
      val outDbg = runStr (ccfgDbg, Xslt.defaultRun, xsl, SOME xml)
    in
      check ("prod mode TVT + use-when + shadow _order ascending + {{}} escaping",
        outProd = "<res mode=\"PRD\" braces=\"{lit}\"><prd>OFF</prd><items><i>1</i><i>2</i><i>3</i></items><esc>{3}</esc></res>");
      check ("debug mode static params + use-when + shadow _order descending",
        String.isSubstring "mode=\"DBG\"" outDbg andalso
        String.isSubstring "<dbg>ON</dbg>" outDbg andalso
        not (String.isSubstring "<prd>" outDbg) andalso
        String.isSubstring "<i>3</i>" outDbg andalso
        String.isSubstring "<esc>{3}</esc>" outDbg)
    end

  fun testKeysNumberAnalyzeTryWherePopulatedAndResultDoc () =
    let
      val xsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:err='http://www.w3.org/2005/xqt-errors'>" ^
        "  <xsl:strip-space elements='*'/>" ^
        "  <xsl:key name='byCat' match='item' use='@cat'/>" ^
        "  <xsl:character-map name='cm'>" ^
        "    <xsl:output-character character='&#xE001;' string='--'/>" ^
        "  </xsl:character-map>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes' use-character-maps='cm'/>" ^
        "  <xsl:template match='/'>" ^
        "    <out>" ^
        "      <keys><xsl:value-of select=\"string-join(key('byCat', 'b')/@name, ',')\"/></keys>" ^
        "      <nums><xsl:for-each select='//sec/p'><xsl:number level='multiple' count='sec|p' format='I.a'/>;</xsl:for-each></nums>" ^
        "      <re>" ^
        "        <xsl:analyze-string select=\"'a12b34'\" regex='([a-z])([0-9]+)'>" ^
        "          <xsl:matching-substring>[<xsl:value-of select='regex-group(1)'/>=<xsl:value-of select='regex-group(2)'/>]</xsl:matching-substring>" ^
        "          <xsl:non-matching-substring>(<xsl:value-of select='.'/>)</xsl:non-matching-substring>" ^
        "        </xsl:analyze-string>" ^
        "      </re>" ^
        "      <caught>" ^
        "        <xsl:try>" ^
        "          <xsl:result-document href='urn:sec:rollback.xml'><bad/></xsl:result-document>" ^
        "          <xsl:value-of select='1 idiv 0'/>" ^
        "          <xsl:catch errors='err:FOAR0001'><xsl:value-of select='local-name-from-QName($err:code)'/></xsl:catch>" ^
        "        </xsl:try>" ^
        "      </caught>" ^
        "      <xsl:where-populated><empty-wrap><xsl:value-of select='()'/></empty-wrap></xsl:where-populated>" ^
        "      <on-e><xsl:value-of select='()'/><xsl:on-empty>WAS_EMPTY</xsl:on-empty><xsl:on-non-empty>NO</xsl:on-non-empty></on-e>" ^
        "      <on-ne><xsl:text>X</xsl:text><xsl:on-empty>NO</xsl:on-empty><xsl:on-non-empty>!</xsl:on-non-empty></on-ne>" ^
        "      <cmap>A&#xE001;B</cmap>" ^
        "      <ws><xsl:value-of select='count(//keep/text())'/>:<xsl:value-of select='count(//strip/text())'/></ws>" ^
        "      <xsl:result-document href='urn:sec:extra.txt' method='text'>SEC_OK</xsl:result-document>" ^
        "    </out>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val xml =
        "<doc>" ^
        "  <item cat='a' name='one'/><item cat='b' name='two'/><item cat='b' name='three'/>" ^
        "  <sec><p/><p/></sec><sec><p/></sec>" ^
        "  <keep xml:space='preserve'>   </keep><strip>   </strip>" ^
        "</doc>"
      val ss = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xsl)
      val res = Xslt.transform Xslt.defaultRun ss (SOME (Xdm.fromDocument (Xml.parse xml)))
      val principalStr = XdmSerialize.serializeString (#principalFormat res) (#principal res)
    in
      check ("key lookup", String.isSubstring "<keys>two,three</keys>" principalStr);
      check ("xsl:number multiple Roman.alpha", String.isSubstring "<nums>I.a;I.b;II.a;</nums>" principalStr);
      check ("xsl:analyze-string regex-group", String.isSubstring "<re>[a=12][b=34]</re>" principalStr);
      check ("xsl:try/catch captures FOAR0001", String.isSubstring "<caught>FOAR0001</caught>" principalStr);
      check ("xsl:where-populated suppresses empty element", not (String.isSubstring "<empty-wrap" principalStr));
      check ("xsl:on-empty and xsl:on-non-empty",
        String.isSubstring "<on-e>WAS_EMPTY</on-e>" principalStr andalso
        String.isSubstring "<on-ne>X!</on-ne>" principalStr);
      check ("character-map applied", String.isSubstring "<cmap>A--B</cmap>" principalStr);
      check ("strip-space respects xml:space='preserve'", String.isSubstring "<ws>1:0</ws>" principalStr);
      check ("secondary result-document created & try rollback discarded aborted doc",
        List.length (#secondary res) = 1 andalso
        let val (u, s, p) = List.hd (#secondary res)
        in Uri.toString u = "urn:sec:extra.txt" andalso XdmSerialize.serializeString p s = "SEC_OK" end)
    end

  fun testEvaluateSandboxAndStream () =
    let
      val evalXsl =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:evaluate xpath='string(/r/expr)' context-item='/r'>" ^
        "      <xsl:with-param name='k' select='10'/>" ^
        "    </xsl:evaluate>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val xml = "<r><expr>number(v) + $k</expr><v>32</v></r>"
      val allowedOut =
        runStr (Xslt.withAllowEvaluate true Xslt.defaultCompile, Xslt.defaultRun, evalXsl, SOME xml)

      (* Test transformStream over XmlStream.reader -> XmlStream.writer *)
      val streamXsl =
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
           "  <xsl:template match='/'><ul><xsl:for-each select='//i'><li><xsl:value-of select='.'/></li></xsl:for-each></ul></xsl:template>" ^
           "</xsl:stylesheet>"))
      val chunks = ref ([] : string list)
      val reader = XmlStream.fromString XmlConfig.default "<r><i>A</i><i>B</i></r>"
      val writer = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => chunks := s :: !chunks)
      val () = Xslt.transformStream Xslt.defaultRun streamXsl (reader, writer)
      val streamed = String.concat (List.rev (!chunks))
    in
      expectErrorCode ("xsl:evaluate denied by default raises XTDE3160", "XTDE3160", fn () =>
        runSimple (evalXsl, xml));
      check ("xsl:evaluate enabled with withAllowEvaluate true", allowedOut = "42");
      check ("transformStream emits expected XML stream", streamed = "<ul><li>A</li><li>B</li></ul>")
    end

  fun testDifferentialXsltprocAndSaxon () =
    let
      fun writeFile (p, s) =
        let val outs = TextIO.openOut p in TextIO.output (outs, s); TextIO.closeOut outs end
      fun readFile p =
        let val ins = TextIO.openIn p val s = TextIO.inputAll ins in TextIO.closeIn ins; s end
      fun trimEnd s =
        let
          fun loop n =
            if n > 0 andalso (String.sub (s, n - 1) = #"\n" orelse String.sub (s, n - 1) = #"\r") then loop (n - 1)
            else String.substring (s, 0, n)
        in loop (size s) end

      val xml1 =
        "<catalog>" ^
        "  <book id='b1' cat='cs'><title>SML</title><price>40</price></book>" ^
        "  <book id='b2' cat='math'><title>Algebra</title><price>25</price></book>" ^
        "  <book id='b3' cat='cs'><title>Compilers</title><price>55</price></book>" ^
        "</catalog>"

      (* XSLT 1.0 compatible stylesheet for both xsltproc and Saxon-HE *)
      val xsl1 =
        "<xsl:stylesheet version='1.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:key name='byCat' match='book' use='@cat'/>" ^
        "  <xsl:template match='/'>" ^
        "    <report count='{count(//book)}'>" ^
        "      <xsl:for-each select='//book'>" ^
        "        <xsl:sort select='price' data-type='number' order='descending'/>" ^
        "        <entry num='{position()}' id='{@id}'><xsl:value-of select='title'/>:<xsl:value-of select='price'/></entry>" ^
        "      </xsl:for-each>" ^
        "      <cs><xsl:value-of select=\"count(key('byCat', 'cs'))\"/></cs>" ^
        "    </report>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      (* XSLT 3.0 stylesheet for Saxon-HE *)
      val xsl3 =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' expand-text='yes'>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:mode on-no-match='shallow-copy'/>" ^
        "  <xsl:template match='price'><price currency='USD'>{number(.) * 2}</price></xsl:template>" ^
        "  <xsl:template match='book[@cat=\"math\"]'/>" ^
        "</xsl:stylesheet>"

      val hasXsltproc = OS.FileSys.access ("/usr/bin/xsltproc", [OS.FileSys.A_EXEC])
      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val dir = "/tmp/rune-xslt-diff-tpl"
      val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
      val () = writeFile (dir ^ "/in.xml", xml1)
      val () = writeFile (dir ^ "/s1.xsl", xsl1)
      val () = writeFile (dir ^ "/s3.xsl", xsl3)

      val rune1 = runSimple (xsl1, xml1)
      val rune3 = runSimple (xsl3, xml1)

      val () =
        if hasXsltproc then
          let
            val st = OS.Process.system ("/usr/bin/xsltproc " ^ dir ^ "/s1.xsl " ^ dir ^ "/in.xml > " ^ dir ^ "/xp.out 2>/dev/null")
            val xpOut = if OS.Process.isSuccess st then trimEnd (readFile (dir ^ "/xp.out")) else ""
          in
            check ("differential agreement with xsltproc on XSLT 1.0 stylesheet",
              OS.Process.isSuccess st andalso xpOut = rune1)
          end
        else check ("xsltproc absent (skipped)", true)

      val () =
        if hasJava andalso hasSaxon then
          let
            val st1 = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/s1.xsl > " ^ dir ^ "/sx1.out 2>/dev/null")
            val sx1 = if OS.Process.isSuccess st1 then trimEnd (readFile (dir ^ "/sx1.out")) else ""
            val st3 = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/s3.xsl > " ^ dir ^ "/sx3.out 2>/dev/null")
            val sx3 = if OS.Process.isSuccess st3 then trimEnd (readFile (dir ^ "/sx3.out")) else ""
          in
            check ("differential agreement with Saxon-HE 9.9 on XSLT 1.0/key/sort",
              OS.Process.isSuccess st1 andalso sx1 = rune1);
            check ("differential agreement with Saxon-HE 9.9 on XSLT 3.0 TVT + shallow-copy",
              OS.Process.isSuccess st3 andalso sx3 = rune3)
          end
        else check ("Saxon-HE absent (skipped)", true)

      val _ = OS.Process.system ("rm -rf " ^ dir)
    in
      ()
    end

  fun testStandalonePatternApi () =
    let
      val resolveNs = fn "ex" => SOME "urn:ex" | _ => NONE
      val doc = Xdm.fromDocument (Xml.parse
        "<ex:r xmlns:ex='urn:ex'><ex:item id='1'/><ex:item id='2' skip='1'/><ex:other id='3'/></ex:r>")
      val p1 = Xslt.compilePattern (resolveNs, "ex:item[not(@skip)]")
      val p2 = Xslt.compilePattern (resolveNs, "(ex:item | ex:other)[@id = '2' or @id = '3']")
      val pRoot = Xslt.compilePattern (resolveNs, "/")
      val m1 = Xslt.selectMatchingNodes (XPath.defaultDynamic, p1, doc)
      val m2 = Xslt.selectMatchingNodes (XPath.defaultDynamic, p2, doc)
      fun idOf n =
        case List.find (fn a => case Xdm.nodeName a of SOME q => #localName q = "id" | NONE => false) (Xdm.attributes n) of
          SOME a => Xdm.stringValue a
        | NONE => ""
    in
      check ("Xslt.matchPattern matches document root",
        Xslt.matchPattern (XPath.defaultDynamic, pRoot, Xdm.Node doc));
      check ("Xslt.selectMatchingNodes with namespace prefix and predicate",
        List.map idOf m1 = ["1"]);
      check ("Xslt.selectMatchingNodes with parenthesized union and predicate",
        List.map idOf m2 = ["2", "3"])
    end

  fun testB45AndB54Regressions () =
    let
      (* B45: huge integer arity in fn:function-available must not raise Overflow *)
      val xslB45 =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:fn='http://www.w3.org/2005/xpath-functions' exclude-result-prefixes='fn'>" ^
        "  <xsl:output omit-xml-declaration='yes'/>" ^
        "  <xsl:template match='/'>" ^
        "    <res><xsl:value-of select=\"fn:function-available('fn:concat', 99999999999999999999)\"/>:" ^
        "<xsl:value-of select=\"fn:function-available('fn:concat', -5)\"/>:" ^
        "<xsl:value-of select=\"fn:function-available('fn:concat', 2)\"/></res>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val outB45 = runSimple (xslB45, "<r/>")

      (* B54: large stylesheet with hundreds of global vars and functions compiles cleanly in linear time *)
      val nDecls = 400
      val varsStr = String.concat (List.tabulate (nDecls, fn i =>
        "<xsl:variable name='v" ^ Int.toString i ^ "' select='" ^ Int.toString i ^ "'/>"))
      val fnsStr = String.concat (List.tabulate (nDecls, fn i =>
        "<xsl:function name='f:fn" ^ Int.toString i ^ "'><xsl:sequence select='" ^ Int.toString i ^ "'/></xsl:function>"))
      val xslB54 =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:f='urn:f' exclude-result-prefixes='f'>" ^
        "  <xsl:output omit-xml-declaration='yes'/>" ^
        varsStr ^ fnsStr ^
        "  <xsl:template match='/'><ok><xsl:value-of select='$v399 + f:fn399()'/></ok></xsl:template>" ^
        "</xsl:stylesheet>"
      val outB54 = runSimple (xslB54, "<r/>")
    in
      check ("B45 function-available handles >31-bit and negative arity without Overflow",
        outB45 = "<res>false:false:true</res>");
      check ("B54 compiles 400 variables and 400 functions cleanly",
        outB54 = "<ok>798</ok>")
    end

  fun testAuditHardeningAndConformance () =
    let
      val smallStepsRun =
        Xslt.withLimits {maxSteps = SOME 200, maxCallDepth = SOME 64, maxRegexSteps = NONE} Xslt.defaultRun
      val smallDepthRun =
        Xslt.withLimits {maxSteps = SOME 100000, maxCallDepth = SOME 10, maxRegexSteps = NONE} Xslt.defaultRun

      val xslLoop =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'><xsl:for-each select='1 to 10000'><xsl:value-of select='.'/></xsl:for-each></xsl:template>" ^
        "</xsl:stylesheet>"

      val xslCaughtDepth =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template name='typed'><xsl:param name='n' as='xs:integer'/>BAD</xsl:template>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:text>OK:</xsl:text>" ^
        "    <xsl:value-of select='count(for $i in 1 to 25 return $i)'/>" ^
        "    <xsl:for-each select='1 to 25'>" ^
        "      <xsl:try>" ^
        "        <xsl:call-template name='typed'><xsl:with-param name='n' select=\"'not-an-int'\"/></xsl:call-template>" ^
        "        <xsl:catch/>" ^
        "      </xsl:try>" ^
        "    </xsl:for-each>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val xslEvalHideGlobals =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:variable name='secret' select='99'/>" ^
        "  <xsl:template match='/'><xsl:evaluate xpath=\"'$secret'\"/></xsl:template>" ^
        "</xsl:stylesheet>"

      (* Cross-cycle import <-> include *)
      val cycImpDoc = Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:import href='urn:cyc:b.xsl'/></xsl:stylesheet>"
      val cycIncBackDoc = Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:include href='urn:cyc:a.xsl'/></xsl:stylesheet>"
      val cycIncDoc = Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:include href='urn:cyc:d.xsl'/></xsl:stylesheet>"
      val cycImpBackDoc = Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:import href='urn:cyc:c.xsl'/></xsl:stylesheet>"
      fun cycResolver u =
        case Uri.toString u of
          "urn:cyc:a.xsl" => SOME cycImpDoc
        | "urn:cyc:b.xsl" => SOME cycIncBackDoc
        | "urn:cyc:c.xsl" => SOME cycIncDoc
        | "urn:cyc:d.xsl" => SOME cycImpBackDoc
        | _ => NONE
      val cycCfg = Xslt.withImportResolver cycResolver Xslt.defaultCompile

      val xslAttrSetCyc =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:attribute-set name='s1' use-attribute-sets='s2'/>" ^
        "  <xsl:attribute-set name='s2' use-attribute-sets='s1'/>" ^
        "  <xsl:template match='/'><a/></xsl:template>" ^
        "</xsl:stylesheet>"

      val xslCharMapCyc =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:character-map name='c1' use-character-maps='c2'/>" ^
        "  <xsl:character-map name='c2' use-character-maps='c1'/>" ^
        "  <xsl:template match='/'><a/></xsl:template>" ^
        "</xsl:stylesheet>"

      fun wrapTpl body =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:template match='/'>" ^ body ^ "</xsl:template>" ^
        "</xsl:stylesheet>"

      val attrSynthXml =
        runSimple (wrapTpl "<out><xsl:attribute name='k' namespace='urn:b'>v</xsl:attribute></out>", "<r/>")
      val attrSynthParsed = Xml.parse attrSynthXml
      val attrSynthOk =
        case #attributes (#root attrSynthParsed) of
          [a] => #uri (#name a) = SOME "urn:b" andalso #localName (#name a) = "k" andalso #value a = "v"
        | _ => false

      val xslCatchUnprefixed =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:try><xsl:value-of select='1 idiv 0'/><xsl:catch errors='FOAR0001'>CAUGHT</xsl:catch></xsl:try>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      (* Patterns: ~Type union, parenthesized ~Type with predicate, descendant-or-self, depth limit *)
      val xsResolve = fn "xs" => SOME "http://www.w3.org/2001/XMLSchema" | _ => NONE
      val patUnionType = Xslt.compilePattern (xsResolve, "~xs:integer | ~xs:string")
      val patPredType = Xslt.compilePattern (xsResolve, "(~xs:integer)[. > 0]")
      val patDescSelf = Xslt.compilePattern (xsResolve, "a/descendant-or-self::a")
      val descDoc = Xdm.fromDocument (Xml.parse "<r><a id='1'><a id='2'/></a></r>")
      val intItemPos = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "5"))
      val intItemNeg = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "-1"))
      val strItem = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.String, "hi"))
      val boolItem = Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Boolean, "true"))
      val deepPat = String.concat (List.tabulate (150, fn _ => "(")) ^ "a" ^ String.concat (List.tabulate (150, fn _ => ")"))

      (* xsl:number strict descendant from= behavior *)
      val xslNumFrom =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:for-each select='//sec | //p'>[<xsl:value-of select='local-name()'/>:<xsl:number level='single' count='sec|p' from='sec'/>/<xsl:number level='any' count='sec|p' from='sec'/>]</xsl:for-each>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      (* xsl:call-template preserves next-match *)
      val xslCallPreservesNext =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template name='delegate'>D[<xsl:next-match/>]</xsl:template>" ^
        "  <xsl:template match='x' priority='2'>HI(<xsl:call-template name='delegate'/>)</xsl:template>" ^
        "  <xsl:template match='x' priority='1'>LO</xsl:template>" ^
        "</xsl:stylesheet>"

      (* 500-item key + non-positional predicate perf *)
      val bigItemsXml =
        "<r>" ^ String.concat (List.tabulate (500, fn i =>
          "<item k='k" ^ Int.toString i ^ "'>" ^ Int.toString i ^ "</item>")) ^ "</r>"
      val xslBigKey =
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:key name='byK' match='item' use='@k'/>" ^
        "  <xsl:template match='/'><xsl:value-of select=\"key('byK', 'k250')\"/><xsl:text>:</xsl:text><xsl:apply-templates select='r/item'/></xsl:template>" ^
        "  <xsl:template match=\"item[@k='k250']\"><xsl:value-of select='.'/></xsl:template>" ^
        "  <xsl:template match='item'/>" ^
        "</xsl:stylesheet>"
    in
      expectErrorCode ("maxSteps budget enforced in xsl:for-each", "FOER0000", fn () =>
        runStr (Xslt.defaultCompile, smallStepsRun, xslLoop, SOME "<r/>"));
      check ("callDepth does not leak when template param coercion fails inside xsl:try",
        runStr (Xslt.defaultCompile, smallDepthRun, xslCaughtDepth, SOME "<r/>") = "OK:25");
      expectErrorCode ("xsl:evaluate sandbox hides stylesheet globals", "XPST0008", fn () =>
        runStr (Xslt.withAllowEvaluate true Xslt.defaultCompile, Xslt.defaultRun, xslEvalHideGlobals, SOME "<r/>"));
      expectErrorCode ("import -> include cross-cycle raises XTSE0180", "XTSE0180", fn () =>
        Xslt.compileStylesheet cycCfg (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:import href='urn:cyc:a.xsl'/></xsl:stylesheet>"));
      expectErrorCode ("include -> import cross-cycle raises XTSE0210", "XTSE0210", fn () =>
        Xslt.compileStylesheet cycCfg (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:include href='urn:cyc:c.xsl'/></xsl:stylesheet>"));
      expectErrorCode ("cyclic xsl:attribute-set raises XTSE0720 at compile time", "XTSE0720", fn () =>
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslAttrSetCyc));
      expectErrorCode ("cyclic xsl:character-map raises XTSE1600 at compile time", "XTSE1600", fn () =>
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse xslCharMapCyc));
      expectErrorCode ("xsl:comment rejects '--' (XTDE0950)", "XTDE0950", fn () =>
        runSimple (wrapTpl "<xsl:comment>bad--cmt</xsl:comment>", "<r/>"));
      expectErrorCode ("xsl:comment rejects trailing '-' (XTDE0950)", "XTDE0950", fn () =>
        runSimple (wrapTpl "<xsl:comment>bad-</xsl:comment>", "<r/>"));
      expectErrorCode ("xsl:processing-instruction rejects '?>' (XTDE0960)", "XTDE0960", fn () =>
        runSimple (wrapTpl "<xsl:processing-instruction name='pi'>bad?&gt;end</xsl:processing-instruction>", "<r/>"));
      expectErrorCode ("xsl:namespace rejects prefix 'xmlns' (XTDE0920)", "XTDE0920", fn () =>
        runSimple (wrapTpl "<a ><xsl:namespace name='xmlns' select=\"'urn:a'\"/></a>", "<r/>"));
      expectErrorCode ("xsl:namespace rejects empty URI (XTDE0930)", "XTDE0930", fn () =>
        runSimple (wrapTpl "<a><xsl:namespace name='p' select=\"''\"/></a>", "<r/>"));
      expectErrorCode ("xsl:namespace rejects xmlns URI (XTDE0905)", "XTDE0905", fn () =>
        runSimple (wrapTpl "<a><xsl:namespace name='p' select=\"'http://www.w3.org/2000/xmlns/'\"/></a>", "<r/>"));
      expectErrorCode ("xsl:namespace rejects bad xml URI (XTDE0925)", "XTDE0925", fn () =>
        runSimple (wrapTpl "<a><xsl:namespace name='xml' select=\"'urn:bad'\"/></a>", "<r/>"));
      expectErrorCode ("xsl:element rejects xmlns prefix (XTDE0820)", "XTDE0820", fn () =>
        runSimple (wrapTpl "<xsl:element name='xmlns:a'/>", "<r/>"));
      expectErrorCode ("xsl:element rejects bad xml namespace (XTDE0835)", "XTDE0835", fn () =>
        runSimple (wrapTpl "<xsl:element name='xml:a' namespace='urn:bad'/>", "<r/>"));
      expectErrorCode ("xsl:attribute rejects name='xmlns' (XTDE0855)", "XTDE0855", fn () =>
        runSimple (wrapTpl "<a><xsl:attribute name='xmlns'>urn:a</xsl:attribute></a>", "<r/>"));
      expectErrorCode ("xsl:attribute rejects bad xml namespace (XTDE0865)", "XTDE0865", fn () =>
        runSimple (wrapTpl "<a><xsl:attribute name='xml:lang' namespace='urn:bad'>en</xsl:attribute></a>", "<r/>"));
      check ("unprefixed namespaced xsl:attribute synthesizes valid prefix declaration", attrSynthOk);
      check ("xsl:catch unprefixed errors='FOAR0001' resolves in err namespace",
        runSimple (xslCatchUnprefixed, "<r/>") = "CAUGHT");
      check ("~Type union pattern matches integer and string but not boolean",
        Xslt.matchPattern (XPath.defaultDynamic, patUnionType, intItemPos) andalso
        Xslt.matchPattern (XPath.defaultDynamic, patUnionType, strItem) andalso
        not (Xslt.matchPattern (XPath.defaultDynamic, patUnionType, boolItem)));
      check ("parenthesized (~xs:integer)[. > 0] pattern",
        Xslt.matchPattern (XPath.defaultDynamic, patPredType, intItemPos) andalso
        not (Xslt.matchPattern (XPath.defaultDynamic, patPredType, intItemNeg)));
      check ("a/descendant-or-self::a matches both outer and nested <a>",
        List.length (Xslt.selectMatchingNodes (XPath.defaultDynamic, patDescSelf, descDoc)) = 2);
      expectErrorCode ("deeply nested pattern rejected cleanly (XTSE0340)", "XTSE0340", fn () =>
        Xslt.compilePattern (xsResolve, deepPat));
      check ("xsl:number from='sec' counts only strict descendants of from",
        runSimple (xslNumFrom, "<doc><sec><p/><p/></sec></doc>") = "[sec:/][p:1/1][p:2/2]");
      expectErrorCode ("xsl:number value='NaN' raises XTDE0980", "XTDE0980", fn () =>
        runSimple (wrapTpl "<xsl:number value=\"number('abc')\"/>", "<r/>"));
      expectErrorCode ("xsl:number value='-1' raises XTDE0980", "XTDE0980", fn () =>
        runSimple (wrapTpl "<xsl:number value='-1'/>", "<r/>"));
      expectErrorCode ("xsl:number value='1.0e0 div 0.0e0' (INF) raises XTDE0980", "XTDE0980", fn () =>
        runSimple (wrapTpl "<xsl:number value='1.0e0 div 0.0e0'/>", "<r/>"));
      expectErrorCode ("invalid priority='NaN' raises XTSE0530", "XTSE0530", fn () =>
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:template match='a' priority='NaN'/></xsl:stylesheet>"));
      expectErrorCode ("scientific priority='1e5' raises XTSE0530", "XTSE0530", fn () =>
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:template match='a' priority='1e5'/></xsl:stylesheet>"));
      expectErrorCode ("duplicate xsl:param raises XTSE0580", "XTSE0580", fn () =>
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:template name='t'><xsl:param name='x'/><xsl:param name='x'/></xsl:template></xsl:stylesheet>"));
      expectErrorCode ("duplicate xsl:with-param raises XTSE0670", "XTSE0670", fn () =>
        Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:template match='/'><xsl:call-template name='t'><xsl:with-param name='x' select='1'/><xsl:with-param name='x' select='2'/></xsl:call-template></xsl:template><xsl:template name='t'><xsl:param name='x'/></xsl:template></xsl:stylesheet>"));
      check ("xsl:call-template preserves caller next-match state",
        runSimple (xslCallPreservesNext, "<x/>") = "HI(D[LO])");
      check ("500-item indexed key + fast non-positional predicate",
        runSimple (xslBigKey, bigItemsXml) = "250:250")
    end

  val tests =
    Test.describe "xslt/templates"
      [Test.it "patterns-and-priorities" testPatternsAndPriorities,
       Test.it "modes-and-built-in-rules" testModesAndBuiltInRules,
       Test.it "imports-includes-next-match-tunnels" testImportsIncludesNextMatchAndTunnels,
       Test.it "tvts-static-params-use-when-shadow-attrs" testTvtsStaticParamsUseWhenAndShadowAttrs,
       Test.it "keys-number-analyze-try-where-populated-result-doc" testKeysNumberAnalyzeTryWherePopulatedAndResultDoc,
       Test.it "evaluate-sandbox-and-stream" testEvaluateSandboxAndStream,
       Test.it "differential-xsltproc-and-saxon" testDifferentialXsltprocAndSaxon,
       Test.it "standalone-pattern-api" testStandalonePatternApi,
       Test.it "b45-b54-regressions" testB45AndB54Regressions,
       Test.it "audit-hardening-and-conformance" testAuditHardeningAndConformance]
end

structure XsltTemplatesTestsMain = Main (struct val name = "xslt/templates" val tests = XsltTemplatesTests.tests end)
val () = XsltTemplatesTestsMain.main ()
