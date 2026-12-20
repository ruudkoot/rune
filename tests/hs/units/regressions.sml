(* Regression tests for B41 (programSlot 31/32-bit int safety) and B47
   (arbitrary-precision infix precedence in --dump-names). *)
structure RhcRegressionTests =
struct
  fun need (ok, message) = Expect.that (message, ok)

  fun b41ProgramSlot () =
    let
      val lang = HsLanguage.ofEdition HsLanguage.Haskell2010
      val dummyAst = HsParser.parse (HsParser.defaults, "M.hs", HsLexer.tokens ({language = lang}, "M.hs", "module M where\n"))
      fun mkNode id =
        {id = id, name = id, file = id ^ ".hs", library = false,
         language = lang, ast = dummyAst, imports = []}
      val s1 = RhcNames.programSlot [mkNode "Main", mkNode "Helper.VeryLongModuleName"]
      val s2 = RhcNames.programSlot [mkNode "OtherModule"]
    in
      need (s1 >= 100000000 andalso s1 <= 1073741823,
            "B41: programSlot fits 31-bit and 32-bit signed int: " ^ Int.toString s1);
      need (s2 >= 100000000 andalso s2 <= 1073741823,
            "B41: second programSlot fits 31-bit and 32-bit signed int: " ^ Int.toString s2);
      need (s1 <> s2, "B41: distinct module groups get distinct slots")
    end

  fun b47HugeFixityPrec () =
    let
      val src = "module Main where { infix 5 +++ ; (+++) a b = a ; main = 1 }\n"
      val lang = HsLanguage.ofEdition HsLanguage.Haskell2010
      val HsAst.Module (modAnn, {name, exports, imports, decls}) =
        HsParser.parse (HsParser.defaults, "B47.hs", HsLexer.tokens ({language = lang}, "B47.hs", src))
      val huge = IntInf.pow (IntInf.fromInt 10, 30)
      fun patchDecl (HsAst.D (da, HsAst.DFixity (fx, SOME (HsAst.Lit (la, HsAst.LInt (_, _))), ops))) =
            HsAst.D (da, HsAst.DFixity (fx, SOME (HsAst.Lit (la, HsAst.LInt (huge, IntInf.toString huge))), ops))
        | patchDecl d = d
      val ast = HsAst.Module (modAnn, {name = name, exports = exports, imports = imports, decls = List.map patchDecl decls})
      val node : RhcGraph.node =
        {id = "Main", name = "Main", file = "B47.hs", library = false,
         language = lang, ast = ast, imports = []}
      val g : RhcGraph.graph = {groups = [[node]], roots = ["Main"], diags = []}
      val r : RhcNames.result =
        {modules = [(node, ast)], exports = StringMap.empty, diags = [], derived = [],
         evidence = HsEvidence.empty (), types = NONE}
      val ok = (RhcNames.dump (g, r); true) handle Overflow => false
    in
      need (ok, "B47: dump formats >64-bit infix precedence without Overflow")
    end
    handle HsSource.Error (_, msg) => need (false, "B47 HsSource.Error: " ^ msg)
end

structure RhcRegressionMain = Main (struct
  val name = "rhc-regressions"
  val tests = Test.describe "rhc-regressions"
                [Test.it "b41-program-slot" RhcRegressionTests.b41ProgramSlot,
                 Test.it "b47-huge-fixity" RhcRegressionTests.b47HugeFixityPrec]
end)
val () = RhcRegressionMain.main ()
