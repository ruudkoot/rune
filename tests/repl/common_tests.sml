(* Unit tests for shared REPL helpers (`ReplUtil` and `ReplFront` in
   `src/repl/common/`). *)
structure ReplCommonTests =
struct
  val failures = ref 0

  fun check (label : string, ok : bool) : unit =
    if ok then ()
    else (failures := !failures + 1; print ("FAIL: " ^ label ^ "\n"))

  fun writeFile (path : string, text : string) : unit =
    let val out = TextIO.openOut path in
      TextIO.output (out, text);
      TextIO.closeOut out
    end

  fun rmTree (path : string) : unit =
    if (OS.FileSys.isDir path handle OS.SysErr _ => false) then
      let
        val d = OS.FileSys.openDir path
        fun loop () =
          case OS.FileSys.readDir d of
            NONE => ()
          | SOME f =>
              (if f = "." orelse f = ".." then ()
               else rmTree (OS.Path.joinDirFile {dir = path, file = f});
               loop ())
      in
        (loop () before OS.FileSys.closeDir d) handle e => (OS.FileSys.closeDir d; raise e);
        OS.FileSys.rmDir path handle OS.SysErr _ => ()
      end
    else
      OS.FileSys.remove path handle OS.SysErr _ => ()

  fun testReplUtil () : unit =
    let
      val () = check ("splitWords basic", ReplUtil.splitWords "  :color   always " = [":color", "always"])
      val () = check ("splitWords quotes",
                      ReplUtil.splitWords ",load \"my file.scm\"  bar" = [",load", "\"my file.scm\"", "bar"])
      val () = check ("splitWords escaped quotes",
                      ReplUtil.splitWords "\"a \\\"b\\\" c\" d" = ["\"a \\\"b\\\" c\"", "d"])
      val () = check ("splitWords empty", ReplUtil.splitWords "   \t\n  " = [])

      val () = check ("stripQuotes quoted", ReplUtil.stripQuotes "  \"foo bar\" " = "foo bar")
      val () = check ("stripQuotes unquoted", ReplUtil.stripQuotes "  foo  " = "foo")
      val () = check ("stripQuotes single quote", ReplUtil.stripQuotes "\"" = "\"")

      val () = check ("fmtDurationMs 0", ReplUtil.fmtDurationMs (IntInf.fromInt 0) = "0 ms")
      val () = check ("fmtDurationMs 42", ReplUtil.fmtDurationMs (IntInf.fromInt 42) = "42 ms")
      val () = check ("fmtDurationMs 1050", ReplUtil.fmtDurationMs (IntInf.fromInt 1050) = "1.05 s")
      val () = check ("fmtDurationMs 1500", ReplUtil.fmtDurationMs (IntInf.fromInt 1500) = "1.50 s")

      val () = check ("openDoubleQuoteStart open", ReplUtil.openDoubleQuoteStart ("(load \"foo", 10) = SOME 7)
      val () = check ("openDoubleQuoteStart closed", ReplUtil.openDoubleQuoteStart ("(load \"foo\")", 12) = NONE)
      val () = check ("openDoubleQuoteStart escaped", ReplUtil.openDoubleQuoteStart ("\"a\\\"b", 5) = SOME 1)
      val () = check ("openDoubleQuoteStart comment", ReplUtil.openDoubleQuoteStart ("; \"ignored\n(+ 1 2)", 19) = NONE)

      val () = check ("completeChoice",
                      ReplUtil.completeChoice (":c", [":quit", ":color", ":clear", ":color", ":help"]) = [":clear", ":color"])

      val () = check ("ghostHint unique",
                      ReplUtil.ghostHint {prefix = ":ke", candidates = [":keys", ":quit"]} = SOME "ys")
      val () = check ("ghostHint shared prefix",
                      ReplUtil.ghostHint {prefix = "fol", candidates = ["foldl", "foldr", "map"]} = SOME "d")
      val () = check ("ghostHint none when divergent",
                      ReplUtil.ghostHint {prefix = "a", candidates = ["always", "auto"]} = NONE)
      val () = check ("ghostHint exact",
                      ReplUtil.ghostHint {prefix = "vi", candidates = ["vi"]} = NONE)

      val () = check ("delimRole cycle",
                      [ReplUtil.delimRole 0, ReplUtil.delimRole 1, ReplUtil.delimRole 2, ReplUtil.delimRole 3, ReplUtil.delimRole 4]
                      = ["syn.punct", "syn.type", "syn.constructor", "syn.module", "syn.punct"])
      val () = check ("delimRole negative", ReplUtil.delimRole ~1 = "repl.bracket.bad")

      val spans1 = ReplUtil.highlightCommandLine {line = "  :ext +clpfd 123 \"hi\" foo",
                                                  prefix = #":",
                                                  validCmds = [":ext", ":help", ":keys"]}
      val () = check ("highlightCommandLine valid",
                      spans1 = [(2, 6, "syn.keyword"), (7, 13, "syn.operator"),
                                (14, 17, "syn.number"), (18, 22, "syn.string"), (23, 26, "syn.type")])
      val spans2 = ReplUtil.highlightCommandLine {line = ":bogus arg", prefix = #":", validCmds = [":ext", ":help"]}
      val () = check ("highlightCommandLine invalid",
                      spans2 = [(0, 6, "syn.error"), (7, 10, "syn.type")])
      val () = check ("highlightCommandLine non-cmd",
                      ReplUtil.highlightCommandLine {line = "1 + 2", prefix = #":", validCmds = [":ext"]} = [])

      val tmp = "tests/out/repl-common-path-test"
      val () = rmTree tmp
      val () = OS.FileSys.mkDir tmp
      val () = OS.FileSys.mkDir (tmp ^ "/sub")
      val () = writeFile (tmp ^ "/alpha.sml", "")
      val () = writeFile (tmp ^ "/beta.txt", "")
      val () = writeFile (tmp ^ "/.hidden.sml", "")
      val allCands = ReplUtil.completePath {prefix = tmp ^ "/", exts = []}
      val smlCands = ReplUtil.completePath {prefix = tmp ^ "/", exts = [".sml"]}
      val () = rmTree tmp
    in
      check ("completePath all",
             allCands = [tmp ^ "/alpha.sml", tmp ^ "/beta.txt", tmp ^ "/sub/"])
      before check ("completePath exts",
                    smlCands = [tmp ^ "/alpha.sml", tmp ^ "/sub/"])
    end

  fun testReplFront () : unit =
    let
      val () = ReplFront.start {quiet = true, color = Color.Always, basic = true,
                                keys = LineEdit.Emacs, historyFile = NONE}
      val () = check ("ReplFront basic", ReplFront.isBasic ())
      val () = check ("ReplFront colorChoice", ReplFront.getColorChoice () = Color.Always)
      val () = check ("ReplFront colorName", ReplFront.colorName Color.WhenTerminal = "auto")
      val () = check ("ReplFront keysName", ReplFront.keysName LineEdit.Vi = "vi")
      val () = check ("ReplFront styleOf non-plain", ReplFront.styleOf "syn.keyword" <> Style.plain)
      val () = check ("ReplFront paint non-empty",
                      String.size (ReplFront.paint "syn.keyword" "val") > String.size "val")
      val () = check ("ReplFront defaultHistoryFile",
                      isSome (ReplFront.defaultHistoryFile "rune")
                      orelse ReplFront.defaultHistoryFile "rune" = NONE)
      val () = check ("ReplFront handleKeys vi",
                      ReplFront.handleKeys {prefix = "% ", cmdName = ":keys", onChange = fn _ => (), args = ["vi"]}
                      andalso ReplFront.getKeys () = LineEdit.Vi)
      val () = check ("ReplFront handleColor never",
                      ReplFront.handleColor {prefix = "% ", cmdName = ":color", onChange = fn _ => (), args = ["never"]}
                      andalso ReplFront.getColorChoice () = Color.Never
                      andalso ReplFront.styleOf "syn.keyword" = Style.plain)
      val () = check ("ReplFront masked/unmasked",
                      ReplFront.masked (fn () => ReplFront.unmasked (fn () => 42)) = 42)
    in
      ()
    end

  val () =
    (testReplUtil ();
     testReplFront ();
     if !failures = 0 then print "repl_common_tests: OK\n"
     else OS.Process.exit OS.Process.failure)
end
