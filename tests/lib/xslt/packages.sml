(* libraries: test/unit xml xdm xpath xslt uri *)
(* Unit and differential tests for XSLT 3.0 Packages: <xsl:package>,
   <xsl:use-package>, <xsl:accept>, <xsl:override>, component visibility
   (public, private, final, abstract, hidden), xsl:original, polymorphic
   dispatch, and XTSE3000-series static errors
   (docs/plans/lib/xml-part2.md, M10). *)

structure XsltPackagesTests =
struct
  val check = Expect.that

  fun runWithCfg (ccfg, xslStr, xmlStr) : string =
    let
      val ss = Xslt.compileStylesheet ccfg (Xml.parse xslStr)
      val doc = Xdm.fromDocument (Xml.parse xmlStr)
      val res = Xslt.transform Xslt.defaultRun ss (SOME doc)
    in
      XdmSerialize.serializeString (#principalFormat res) (#principal res)
    end

  fun expectCode (label : string, codeExpected : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (" ^ codeExpected ^ ")", got = SOME codeExpected)
    end

  val mathPkgXml =
    "<xsl:package name='urn:pkg:math' package-version='1.0' version='3.0'" ^
    "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
    "  xmlns:m='urn:pkg:math' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
    "  <xsl:variable name='m:scale' select='10' visibility='public'/>" ^
    "  <xsl:variable name='m:secret' select='7' visibility='private'/>" ^
    "  <xsl:function name='m:internal' visibility='private' as='xs:integer'>" ^
    "    <xsl:param name='x' as='xs:integer'/>" ^
    "    <xsl:sequence select='$x + $m:secret'/>" ^
    "  </xsl:function>" ^
    "  <xsl:function name='m:transform' visibility='public' as='xs:integer'>" ^
    "    <xsl:param name='x' as='xs:integer'/>" ^
    "    <xsl:sequence select='m:hook(m:internal($x))'/>" ^
    "  </xsl:function>" ^
    "  <xsl:function name='m:hook' visibility='abstract' as='xs:integer'>" ^
    "    <xsl:param name='x' as='xs:integer'/>" ^
    "  </xsl:function>" ^
    "  <xsl:function name='m:locked' visibility='final' as='xs:integer'>" ^
    "    <xsl:param name='x' as='xs:integer'/>" ^
    "    <xsl:sequence select='$x * 100'/>" ^
    "  </xsl:function>" ^
    "  <xsl:template name='m:banner' visibility='public'>" ^
    "    <xsl:text>[BASE:</xsl:text><xsl:value-of select='$m:scale'/><xsl:text>]</xsl:text>" ^
    "  </xsl:template>" ^
    "  <xsl:template name='m:sealed' visibility='final'>SEALED</xsl:template>" ^
    "</xsl:package>"

  fun testPackageEncapsulationOverrideAndOriginal () =
    let
      val pkg = Xslt.compilePackage Xslt.defaultCompile (Xml.parse mathPkgXml)
      val ccfg = Xslt.withPackage pkg Xslt.defaultCompile

      (* Using stylesheet overrides abstract m:hook, public m:banner (using xsl:original),
         public m:scale (using $xsl:original), AND defines its own unrelated m:internal
         without colliding with package's private m:internal! *)
      val mainXsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
        "  xmlns:m='urn:pkg:math' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:use-package name='urn:pkg:math' package-version='1.0'>" ^
        "    <xsl:override>" ^
        "      <xsl:variable name='m:scale' select='$xsl:original + 5'/>" ^
        "      <xsl:function name='m:hook' as='xs:integer'>" ^
        "        <xsl:param name='x' as='xs:integer'/>" ^
        "        <xsl:sequence select='$x * 2'/>" ^
        "      </xsl:function>" ^
        "      <xsl:template name='m:banner'>" ^
        "        <xsl:text>WRAP(</xsl:text><xsl:call-template name='xsl:original'/><xsl:text>)</xsl:text>" ^
        "      </xsl:template>" ^
        "    </xsl:override>" ^
        "  </xsl:use-package>" ^
        "  <xsl:function name='m:internal' as='xs:integer'>" ^
        "    <xsl:param name='x' as='xs:integer'/>" ^
        "    <xsl:sequence select='$x * 999'/>" ^
        "  </xsl:function>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:value-of select='m:transform(3)'/>|<xsl:value-of select='m:internal(2)'/>|<xsl:value-of select='m:locked(4)'/>|<xsl:call-template name='m:banner'/>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val out = runWithCfg (ccfg, mainXsl, "<r/>")
    in
      (* m:transform(3) -> m:hook(m:internal_private(3)) -> m:hook(3 + 7) -> 10 * 2 = 20!
         m:internal(2) in main -> 2 * 999 = 1998!
         m:locked(4) -> 400!
         m:banner -> WRAP([BASE:15]) because $m:scale was overridden to 10 + 5 = 15! *)
      check ("encapsulation + polymorphic abstract override + xsl:original template & var",
        out = "20|1998|400|WRAP([BASE:15])")
    end

  fun testPackageAcceptAndStaticErrors () =
    let
      val pkg = Xslt.compilePackage Xslt.defaultCompile (Xml.parse mathPkgXml)
      val ccfg = Xslt.withPackage pkg Xslt.defaultCompile

      (* 1. Missing package -> XTSE3000 *)
      val () = expectCode ("missing package raises XTSE3000", "XTSE3000", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:use-package name='urn:nope'/></xsl:stylesheet>"))

      (* 2. Explicitly accepting private component -> XTSE3030 *)
      val () = expectCode ("accepting private function raises XTSE3030", "XTSE3030", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'>" ^
           "    <xsl:accept component='function' names='m:internal#1' visibility='public'/>" ^
           "  </xsl:use-package>" ^
           "</xsl:stylesheet>")))

      (* 3. Accepting final component as public -> XTSE3040 *)
      val () = expectCode ("accepting final template as public raises XTSE3040", "XTSE3040", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'>" ^
           "    <xsl:accept component='template' names='m:sealed' visibility='public'/>" ^
           "  </xsl:use-package>" ^
           "</xsl:stylesheet>")))

      (* 4. Accepting abstract component as final without overriding -> XTSE3040 *)
      val () = expectCode ("accepting abstract function as final raises XTSE3040", "XTSE3040", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'>" ^
           "    <xsl:accept component='function' names='m:hook#1' visibility='final'/>" ^
           "  </xsl:use-package>" ^
           "</xsl:stylesheet>")))

      (* 5. Overriding final function -> XTSE3060 *)
      val () = expectCode ("overriding final function raises XTSE3060", "XTSE3060", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'>" ^
           "    <xsl:override>" ^
           "      <xsl:function name='m:locked'><xsl:param name='x'/><xsl:sequence select='$x'/></xsl:function>" ^
           "    </xsl:override>" ^
           "  </xsl:use-package>" ^
           "</xsl:stylesheet>")))

      (* 6. Overriding private function -> XTSE3058 *)
      val () = expectCode ("overriding private function raises XTSE3058", "XTSE3058", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'>" ^
           "    <xsl:override>" ^
           "      <xsl:function name='m:internal'><xsl:param name='x'/><xsl:sequence select='$x'/></xsl:function>" ^
           "    </xsl:override>" ^
           "  </xsl:use-package>" ^
           "</xsl:stylesheet>")))

      (* 7. Unimplemented abstract component in top-level stylesheet -> XTSE3080 *)
      val () = expectCode ("unimplemented abstract component in stylesheet raises XTSE3080", "XTSE3080", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'/>" ^
           "</xsl:stylesheet>")))

      (* 8. Conflicting local declaration with exposed component -> XTSE3050 *)
      val () = expectCode ("local conflict with exposed component raises XTSE3050", "XTSE3050", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          ("<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
           "  <xsl:use-package name='urn:pkg:math'>" ^
           "    <xsl:override><xsl:function name='m:hook'><xsl:param name='x'/><xsl:sequence select='$x'/></xsl:function></xsl:override>" ^
           "  </xsl:use-package>" ^
           "  <xsl:template name='m:banner'>CLASH</xsl:template>" ^
           "</xsl:stylesheet>")))

      (* 9. Hiding component with xsl:accept allows defining same-named local template without conflict! *)
      val hiddenOk =
        runWithCfg (ccfg,
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:m='urn:pkg:math'>" ^
          "  <xsl:output method='text'/>" ^
          "  <xsl:use-package name='urn:pkg:math'>" ^
          "    <xsl:accept component='template' names='m:banner' visibility='hidden'/>" ^
          "    <xsl:accept component='function' names='m:hook#1' visibility='hidden'/>" ^
          "  </xsl:use-package>" ^
          "  <xsl:template name='m:banner'>LOCAL_BANNER</xsl:template>" ^
          "  <xsl:template match='/'><xsl:call-template name='m:banner'/></xsl:template>" ^
          "</xsl:stylesheet>", "<r/>")
    in
      check ("hiding component via xsl:accept allows local same-named template", hiddenOk = "LOCAL_BANNER")
    end

  fun testFunctionOverrideWithOriginalAndDifferentialSaxon () =
    let
      val libPkgXml =
        "<xsl:package name='http://example.org/lib' package-version='1.0' version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:f='http://example.org/f' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:function name='f:greet' visibility='public' as='xs:string'>" ^
        "    <xsl:param name='who' as='xs:string'/>" ^
        "    <xsl:sequence select=\"'Hello, ' || $who\"/>" ^
        "  </xsl:function>" ^
        "  <xsl:function name='f:loud' visibility='public' as='xs:string'>" ^
        "    <xsl:param name='who' as='xs:string'/>" ^
        "    <xsl:sequence select='upper-case(f:greet($who))'/>" ^
        "  </xsl:function>" ^
        "</xsl:package>"

      val appXsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:f='http://example.org/f' xmlns:xs='http://www.w3.org/2001/XMLSchema'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:use-package name='http://example.org/lib' package-version='1.0'>" ^
        "    <xsl:override>" ^
        "      <xsl:function name='f:greet' visibility='public' as='xs:string'>" ^
        "        <xsl:param name='who' as='xs:string'/>" ^
        "        <xsl:sequence select=\"xsl:original($who) || '!'\"/>" ^
        "      </xsl:function>" ^
        "    </xsl:override>" ^
        "  </xsl:use-package>" ^
        "  <xsl:template match='/'><xsl:value-of select=\"f:greet('Rune') || ' / ' || f:loud('Rune')\"/></xsl:template>" ^
        "</xsl:stylesheet>"

      val libPkg = Xslt.compilePackage Xslt.defaultCompile (Xml.parse libPkgXml)
      val runeOut = runWithCfg (Xslt.withPackage libPkg Xslt.defaultCompile, appXsl, "<r/>")

      val hasJava = OS.FileSys.access ("/usr/bin/java", [OS.FileSys.A_EXEC])
      val hasSaxon = OS.FileSys.access ("/usr/share/java/Saxon-HE.jar", [OS.FileSys.A_READ])
      val () =
        if hasJava andalso hasSaxon then
          let
            val dir = "/tmp/rune-xslt-diff-pkg"
            val _ = OS.Process.system ("rm -rf " ^ dir ^ " && mkdir -p " ^ dir)
            fun wr (p, s) = let val o1 = TextIO.openOut p in TextIO.output (o1, s); TextIO.closeOut o1 end
            fun rd p = let val i1 = TextIO.openIn p val s = TextIO.inputAll i1 in TextIO.closeIn i1; s end
            val () = wr (dir ^ "/lib.xsl", libPkgXml)
            val () = wr (dir ^ "/app.xsl", appXsl)
            val () = wr (dir ^ "/in.xml", "<r/>")
            val st = OS.Process.system ("/usr/bin/java -cp /usr/share/java/Saxon-HE.jar net.sf.saxon.Transform -s:" ^ dir ^ "/in.xml -xsl:" ^ dir ^ "/app.xsl -lib:" ^ dir ^ "/lib.xsl > " ^ dir ^ "/sx.out 2>/dev/null")
            val sx = if OS.Process.isSuccess st then rd (dir ^ "/sx.out") else ""
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("differential agreement with Saxon-HE 9.9 on XSLT 3.0 packages + xsl:original",
              OS.Process.isSuccess st andalso sx = runeOut)
          end
        else check ("Saxon-HE absent (skipped)", true)
    in
      check ("function override with xsl:original + polymorphic call",
        runeOut = "Hello, Rune! / HELLO, RUNE!")
    end

  val tests =
    Test.describe "xslt/packages"
      [Test.it "encapsulation-override-and-original" testPackageEncapsulationOverrideAndOriginal,
       Test.it "accept-and-xtse3000-static-errors" testPackageAcceptAndStaticErrors,
       Test.it "function-override-original-and-saxon-diff" testFunctionOverrideWithOriginalAndDifferentialSaxon]
end

structure XsltPackagesTestsMain = Main (struct val name = "xslt/packages" val tests = XsltPackagesTests.tests end)
val () = XsltPackagesTestsMain.main ()
