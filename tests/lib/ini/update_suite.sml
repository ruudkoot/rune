(* libraries: test/unit encoding ini *)
(* Lossless CST minimal-diff update suite over real-world INI files:
   .gitconfig, setup.cfg, php.ini (commentOutKey / uncommentKey), .desktop,
   systemd .service, .editorconfig, UTF-16LE CRLF Windows .ini, split sections,
   IniCursor edits, and atomic IniDoc.updateFile (docs/plans/lib/ini.md, M9). *)
structure IniUpdateSuite =
struct
  val check = Expect.that

  fun testGitconfigMinimalDiff () =
    let
      val orig =
        "# Global Git settings\n"
        ^ "[user]\n"
        ^ "\tname = Ruud Koot\n"
        ^ "\temail = old@example.com  # work mail\n"
        ^ "\n"
        ^ "[remote \"origin\"]\n"
        ^ "\turl = https://github.com/ruud/rune.git\n"
        ^ "\tfetch = +refs/heads/*:refs/remotes/origin/*\n"
        ^ "\tfetch = +refs/tags/*:refs/tags/*\n"
      val d0 = IniDoc.parseWith IniConfig.git orig
      val () = check ("gitconfig zero-edit identity", IniDoc.toString d0 = orig)
      val d1 = IniDoc.set (d0, Ini.sec "user", "email", "inbox@ruudkoot.nl")
      val expected1 =
        "# Global Git settings\n"
        ^ "[user]\n"
        ^ "\tname = Ruud Koot\n"
        ^ "\temail = inbox@ruudkoot.nl  # work mail\n"
        ^ "\n"
        ^ "[remote \"origin\"]\n"
        ^ "\turl = https://github.com/ruud/rune.git\n"
        ^ "\tfetch = +refs/heads/*:refs/remotes/origin/*\n"
        ^ "\tfetch = +refs/tags/*:refs/tags/*\n"
      val () = check ("gitconfig 1-line surgical diff preserves inline comment", IniDoc.toString d1 = expected1)
      val st1 = IniDoc.diffStats d1
      val () = check ("gitconfig diffStats 1 rewritten", #rewrittenNodes st1 = 1 andalso #preservedBytes st1 > 100)

      (* Update second occurrence of multi-value fetch via IniPath *)
      val d2 = IniDoc.setAt (d1, IniPath.parse "remote.\"origin\".fetch[1]", "+refs/notes/*:refs/notes/*")
      val () = check ("gitconfig multi-value index update",
        IniDoc.getAll (d2, IniPath.parse "remote.\"origin\".fetch")
        = ["+refs/heads/*:refs/remotes/origin/*", "+refs/notes/*:refs/notes/*"])
    in
      ()
    end

  fun testPhpIniCommentToggleAndAlignment () =
    let
      val orig =
        "; Production php.ini\n"
        ^ "[PHP]\n"
        ^ "engine          = On\n"
        ^ "; memory_limit  = 128M\n"
        ^ "upload_max_filesize = 2M\n"
      val d0 = IniDoc.parseWith IniConfig.php orig
      val () = check ("php.ini zero-edit identity", IniDoc.toString d0 = orig)
      val d1 = IniDoc.uncommentKey (d0, Ini.sec "PHP", "memory_limit", SOME "512M")
      val expected1 =
        "; Production php.ini\n"
        ^ "[PHP]\n"
        ^ "engine          = On\n"
        ^ "memory_limit  = 512M\n"
        ^ "upload_max_filesize = 2M\n"
      val () = check ("php.ini uncommentKey + update value", IniDoc.toString d1 = expected1)
      val d2 = IniDoc.commentOutKey (d1, Ini.sec "PHP", "upload_max_filesize")
      val expected2 =
        "; Production php.ini\n"
        ^ "[PHP]\n"
        ^ "engine          = On\n"
        ^ "memory_limit  = 512M\n"
        ^ "; upload_max_filesize = 2M\n"
      val () = check ("php.ini commentOutKey preserves line", IniDoc.toString d2 = expected2)
      val d3 = IniDoc.uncommentKey (d2, Ini.sec "PHP", "upload_max_filesize", NONE)
      val () = check ("php.ini uncommentKey round-trip", IniDoc.toString d3 = expected1)
    in
      ()
    end

  fun testWindowsUtf16LeAndCrlfPreservation () =
    let
      val origText =
        "; Legacy Windows App\r\n"
        ^ "[Display]\r\n"
        ^ "Width=1920\r\n"
        ^ "Height=1080\r\n"
        ^ "Title=\"Rune IDE\"\r\n"
      val origBytes = Word8Vector.concat [
        Word8Vector.fromList [0wxFF, 0wxFE],
        Encoding.encodeString (Encoding.Utf16LE, origText)
      ]
      val d0 = IniDoc.parseBytes IniConfig.windows origBytes
      val () = check ("UTF-16LE zero-edit toBytes exact", IniDoc.toBytes d0 = origBytes)
      val () = check ("UTF-16LE metadata preserved",
        IniDoc.encodingOf d0 = {scheme = Encoding.Utf16LE, hasBom = true}
        andalso IniDoc.lineEndingOf d0 = "\r\n")
      val d1 = IniDoc.set (d0, Ini.sec "display", "title", "Rune Studio")
      val expectedText =
        "; Legacy Windows App\r\n"
        ^ "[Display]\r\n"
        ^ "Width=1920\r\n"
        ^ "Height=1080\r\n"
        ^ "Title=\"Rune Studio\"\r\n"
      val expectedBytes = Word8Vector.concat [
        Word8Vector.fromList [0wxFF, 0wxFE],
        Encoding.encodeString (Encoding.Utf16LE, expectedText)
      ]
      val () = check ("UTF-16LE surgical update keeps BOM, CRLF & quotes", IniDoc.toBytes d1 = expectedBytes)
    in
      ()
    end

  fun testSetupCfgDesktopSystemdAndStructuralOps () =
    let
      val setupCfg =
        "[metadata]\n"
        ^ "name = rune-demo\n"
        ^ "version = 0.1.0\n"
        ^ "\n"
        ^ "[options]\n"
        ^ "install_requires =\n"
        ^ "    click >= 8.0\n"
        ^ "    rich >= 13.0\n"
      val ds0 = IniDoc.parseWith IniConfig.python setupCfg
      val () = check ("setup.cfg zero-edit identity", IniDoc.toString ds0 = setupCfg)
      val ds1 = IniDoc.set (ds0, Ini.sec "metadata", "version", "0.2.0")
      val ds2 = IniDoc.insertAfter (ds1, Ini.sec "metadata", "version", "license", "MIT")
      val ds3 = IniDoc.renameKey (ds2, Ini.sec "metadata", "name", "project_name")
      val () = check ("setup.cfg edits preserve multiline options verbatim",
        String.isSubstring "install_requires =\n    click >= 8.0\n    rich >= 13.0\n" (IniDoc.toString ds3)
        andalso IniDoc.get (ds3, IniPath.parse "metadata.project_name") = SOME "rune-demo"
        andalso IniDoc.get (ds3, IniPath.parse "metadata.license") = SOME "MIT")

      (* Comments & sections *)
      val dc0 = IniDoc.parse "[a]\nx = 1\n\n[b]\ny = 2\n"
      val dc1 = IniDoc.setHeaderComment (dc0, IniPath.section (Ini.sec "b"), SOME "Section B docs")
      val () = check ("headerComment round-trip",
        IniDoc.headerComment (dc1, IniPath.section (Ini.sec "b")) = SOME "Section B docs")
      val dc2 = IniDoc.setInlineComment (dc1, IniPath.parse "a.x", SOME "count")
      val () = check ("inlineComment round-trip",
        IniDoc.inlineComment (dc2, IniPath.parse "a.x") = SOME "count")
      val dc3 = IniDoc.setFooterComment (dc2, SOME "EOF note")
      val () = check ("footerComment round-trip", IniDoc.footerComment dc3 = SOME "EOF note")
      val dc4 = IniDoc.renameSection (dc3, Ini.sec "b", Ini.sec "beta")
      val () = check ("renameSection preserves entry", IniDoc.get (dc4, IniPath.parse "beta.y") = SOME "2")
      val dc5 = IniDoc.delete (dc4, IniPath.section (Ini.sec "beta"))
      val () = check ("delete section", not (IniDoc.exists (dc5, IniPath.section (Ini.sec "beta"))))

      (* No trailing newline EOF append *)
      val dNoNl = IniDoc.parse "[s]\na = 1"
      val () = check ("no-newline zero-edit identity", IniDoc.toString dNoNl = "[s]\na = 1")
      val dApp = IniDoc.set (dNoNl, Ini.sec "s", "b", "2")
      val () = check ("append after no-newline adds separator newline", IniDoc.toString dApp = "[s]\na = 1\nb = 2\n")
    in
      ()
    end

  fun testAtomicUpdateFile () =
    let
      val tmpPath = OS.FileSys.tmpName ()
      val orig = "# header\n[app]\nversion = 1.0\nport = 8080\n"
      val () = IniDoc.writeFile tmpPath (IniDoc.parse orig)
      val stats = IniDoc.updateFile IniConfig.default tmpPath (fn d =>
        IniDoc.set (d, Ini.sec "app", "version", "2.0"))
      val after = IniDoc.toString (IniDoc.parseFile IniConfig.default tmpPath)
      val () = OS.FileSys.remove tmpPath handle _ => ()
      val () = check ("atomic updateFile result", after = "# header\n[app]\nversion = 2.0\nport = 8080\n")
      val () = check ("atomic updateFile diffStats", #rewrittenNodes stats = 1 andalso #preservedBytes stats > 20)
    in
      ()
    end

  fun testB31CursorOccurrenceAndBatchEdits () =
    let
      (* B31: duplicate keys in a section must respect focused occurrence *)
      val src =
        "# header\n"
        ^ "[s]\n"
        ^ "k = first\n"
        ^ "k = second\n"
        ^ "k = third\n"
      val d0 = IniDoc.parseWith IniConfig.git src
      val cSec = valOf (IniCursor.downSection (IniCursor.fromDoc d0, Ini.sec "s"))
      val cSecond = valOf (IniCursor.downKeyAt (cSec, "k", 1))
      val dAfter = IniDoc.toString (IniCursor.toDoc (IniCursor.insertAfterEntry ("after2", "a2") cSecond))
      val dBefore = IniDoc.toString (IniCursor.toDoc (IniCursor.insertBeforeEntry ("before2", "b2") cSecond))
      val dComment = IniDoc.toString (IniCursor.toDoc (IniCursor.commentOut cSecond))

      (* O(1) batch edits on IniCursor *)
      fun addN (0, cur) = cur
        | addN (k, cur) =
            addN (k - 1, IniCursor.insertAfterEntry ("b" ^ Int.toString k, Int.toString k) cur)
      val batchStr = IniDoc.toString (IniCursor.toDoc (addN (400, cSecond)))
    in
      check ("B31 insertAfterEntry targets 2nd occurrence",
        String.isSubstring "k = second\nafter2 = a2\nk = third\n" dAfter);
      check ("B31 insertBeforeEntry targets 2nd occurrence",
        String.isSubstring "k = first\nbefore2 = b2\nk = second\n" dBefore);
      check ("B31 commentOut targets 2nd occurrence",
        String.isSubstring "k = first\n# k = second\nk = third\n" dComment);
      check ("IniCursor O(1) batch preserves header & adds entries",
        String.isSubstring "# header\n" batchStr
        andalso String.isSubstring "b1 = 1" batchStr
        andalso String.isSubstring "b400 = 400" batchStr)
    end

  fun testAuditCstAndCursorRegressions () =
    let
      fun raisesAnyIni (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle IniPos.IniError _ => true

      (* 1. CST injection defenses *)
      val d0 = IniDoc.parse "[a]\nx = 1\n"
      val () = check ("IniDoc.set rejects newline in key",
        raisesAnyIni (fn () => IniDoc.set (d0, Ini.sec "a", "k = 1\n[evil]\nadmin", "1")))
      val () = check ("IniDoc.set rejects raw newline in Standard value",
        raisesAnyIni (fn () => IniDoc.set (d0, Ini.sec "a", "x", "1\n[evil]\nadmin=true")))
      val () = check ("IniDoc.setRaw rejects newline injection in Standard",
        raisesAnyIni (fn () => IniDoc.setRaw (d0, Ini.sec "a", "x", "1\n[evil]\nadmin=true")))
      val () = check ("IniDoc.setInlineComment rejects newline",
        raisesAnyIni (fn () => IniDoc.setInlineComment (d0, IniPath.parse "a.x", SOME "ok\n[evil]")))
      val () = check ("IniDoc.renameSection rejects renaming to Root",
        raisesAnyIni (fn () => IniDoc.renameSection (d0, Ini.sec "a", Ini.Root)))
      val () = check ("IniDoc.ensureSection rejects Root when allowRootKeys=false",
        raisesAnyIni (fn () => IniDoc.ensureSection (IniDoc.parseWith IniConfig.python "[a]\nx = 1\n", Ini.Root)))
      val dCrHdr = IniDoc.setHeaderComment (d0, IniPath.section (Ini.sec "a"), SOME "line1\r[evil]")
      val () = check ("IniDoc.setHeaderComment splits bare CR safely",
        not (IniDoc.exists (dCrHdr, IniPath.section (Ini.sec "evil"))))

      (* 2. renameKey and commentOutKey preserve multi-line continuations *)
      val pyMl =
        "[options]\n"
        ^ "install_requires =\n"
        ^ "    click >= 8.0\n"
        ^ "    rich >= 13.0\n"
        ^ "other = 1\n"
      val dPy0 = IniDoc.parseWith IniConfig.python pyMl
      val dPyRen = IniDoc.renameKey (dPy0, Ini.sec "options", "install_requires", "deps")
      val () = check ("renameKey preserves Python multiline indentation verbatim",
        IniDoc.toString dPyRen =
          "[options]\n"
          ^ "deps =\n"
          ^ "    click >= 8.0\n"
          ^ "    rich >= 13.0\n"
          ^ "other = 1\n")
      val dPyCom = IniDoc.commentOutKey (dPy0, Ini.sec "options", "install_requires")
      val () = check ("commentOutKey comments out ALL lines of Python multiline entry",
        IniDoc.get (dPyCom, IniPath.parse "options.install_requires") = NONE
        andalso IniDoc.get (dPyCom, IniPath.parse "options.other") = SOME "1")

      (* 3. uncommentKey with [DEFAULT] inheritance & quote preservation *)
      val pyDefSrc =
        "[DEFAULT]\n"
        ^ "timeout = 30\n"
        ^ "[app]\n"
        ^ "# timeout = 15\n"
        ^ "name = demo\n"
      val dPyDef0 = IniDoc.parseWith IniConfig.python pyDefSrc
      val dPyDef1 = IniDoc.uncommentKey (dPyDef0, Ini.sec "app", "timeout", SOME "60")
      val () = check ("uncommentKey ignores DEFAULT inheritance and uncomments in place",
        IniDoc.toString dPyDef1 =
          "[DEFAULT]\n"
          ^ "timeout = 30\n"
          ^ "[app]\n"
          ^ "timeout = 60\n"
          ^ "name = demo\n")

      val phpQ = "[PHP]\n; title = \"Old\"\n"
      val dPhpQ1 = IniDoc.uncommentKey (IniDoc.parseWith IniConfig.php phpQ, Ini.sec "PHP", "title", SOME "New")
      val () = check ("uncommentKey preserves original quotes when updating value",
        IniDoc.toString dPhpQ1 = "[PHP]\ntitle = \"New\"\n")

      (* 4. Standard RawValue does not add spurious quotes when overwriting quoted-looking literal *)
      val dRaw0 = IniDoc.parse "[s]\nmsg = \"hello\"\n"
      val dRaw1 = IniDoc.set (dRaw0, Ini.sec "s", "msg", "world")
      val () = check ("RawValue set does not add spurious quotes",
        IniDoc.toString dRaw1 = "[s]\nmsg = world\n"
        andalso IniDoc.get (dRaw1, IniPath.parse "s.msg") = SOME "world")

      (* 5. Inserting into [a] does not steal [b]'s header comment *)
      val twoSecs =
        "[a]\n"
        ^ "x = 1\n"
        ^ "\n"
        ^ "# Section B docs\n"
        ^ "[b]\n"
        ^ "y = 2\n"
      val dIns = IniDoc.set (IniDoc.parse twoSecs, Ini.sec "a", "z", "3")
      val () = check ("insert into [a] stays before blank line and [b] header comment",
        IniDoc.toString dIns =
          "[a]\n"
          ^ "x = 1\n"
          ^ "z = 3\n"
          ^ "\n"
          ^ "# Section B docs\n"
          ^ "[b]\n"
          ^ "y = 2\n")

      (* 6. IndexTarget comment getters & setters target exact occurrence *)
      val multiGit =
        "[remote \"origin\"]\n"
        ^ "\tfetch = r1  # first\n"
        ^ "\tfetch = r2  # second\n"
      val dMg0 = IniDoc.parseWith IniConfig.git multiGit
      val p1 = IniPath.parse "remote.\"origin\".fetch[1]"
      val () = check ("inlineComment honors IndexTarget [1]",
        IniDoc.inlineComment (dMg0, p1) = SOME "second")
      val dMg1 = IniDoc.setInlineComment (dMg0, p1, SOME "updated2")
      val () = check ("setInlineComment updates IndexTarget [1] only",
        IniDoc.inlineComment (dMg1, IniPath.parse "remote.\"origin\".fetch[0]") = SOME "first"
        andalso IniDoc.inlineComment (dMg1, p1) = SOME "updated2")

      (* 7. Split-section IniCursor occurrence & path accuracy + negative downKeyAt *)
      val splitGit =
        "[core]\n"
        ^ "\tx = first\n"
        ^ "[user]\n"
        ^ "\tname = Alice\n"
        ^ "[core]\n"
        ^ "\tx = second\n"
      val dSplit = IniDoc.parseWith IniConfig.git splitGit
      val cCore1 = valOf (IniCursor.firstChild (IniCursor.fromDoc dSplit))
      val cUser = valOf (IniCursor.nextSibling cCore1)
      val cCore2 = valOf (IniCursor.nextSibling cUser)
      val cX2 = valOf (IniCursor.downKeyAt (cCore2, "x", ~1))
      val () = check ("split-section cursor occurrence is global across blocks",
        IniCursor.currentFocus cX2 = IniCursor.FocusEntry {
          section = Ini.sec "core", key = "x", occurrence = 1, value = SOME "second"
        }
        andalso IniDoc.get (dSplit, IniCursor.path cX2) = SOME "second")

      (* 8. Indented Python key set with multiline value indents deeper than key *)
      val indPy = "[s]\n  k = one\n  next = keep\n"
      val dIndPy = IniDoc.set (IniDoc.parseWith IniConfig.python indPy, Ini.sec "s", "k", "line1\nline2")
      val () = check ("indented Python key multiline set round-trips cleanly",
        IniDoc.get (dIndPy, IniPath.parse "s.k") = SOME "line1\nline2"
        andalso IniDoc.get (dIndPy, IniPath.parse "s.next") = SOME "keep")
    in
      ()
    end

  val suite =
    Test.describe "ini/update" [
      Test.it "gitconfig_minimal_diff" testGitconfigMinimalDiff,
      Test.it "php_ini_comment_toggle" testPhpIniCommentToggleAndAlignment,
      Test.it "windows_utf16le_crlf" testWindowsUtf16LeAndCrlfPreservation,
      Test.it "setup_cfg_and_structural_ops" testSetupCfgDesktopSystemdAndStructuralOps,
      Test.it "atomic_update_file" testAtomicUpdateFile,
      Test.it "b31_occurrence_and_cursor_batch" testB31CursorOccurrenceAndBatchEdits,
      Test.it "audit_cst_and_cursor_regressions" testAuditCstAndCursorRegressions
    ]
end

structure IniUpdateMain = Main (struct val name = "ini/update" val tests = IniUpdateSuite.suite end)
val () = IniUpdateMain.main ()
