(* libraries: test/unit encoding unicode ini *)
(* Comprehensive multi-dialect INI test suite covering all 9 IniConfig presets
   (Standard, Strict, Python, Git, Freedesktop, Systemd, Php, Windows,
   EditorConfig), case folding, duplicate policies, typed getters, and edge
   cases (docs/plans/lib/ini.md, M9). *)
structure IniDialectsSuite =
struct
  val check = Expect.that

  fun raisesIni (cats : IniPos.error_category list) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle IniPos.IniError e => List.exists (fn c => #category e = c) cats

  fun testStandardAndStrict () =
    let
      val src =
        "# header\n"
        ^ "; legacy comment\n"
        ^ "root_key = top\n"
        ^ "[app]\n"
        ^ "name = rune\n"
        ^ "color = #ff8800\n"
        ^ "path = /usr/bin;/opt/bin\n"
        ^ "tag = alpha\n"
        ^ "tag = beta\n"
        ^ "[app]\n"
        ^ "extra = yes\n"
      val d = Ini.parse src
      val app = Ini.sec "app"
      val () = check ("root key", Ini.get (d, Ini.Root, "root_key") = SOME "top")
      val () = check ("color preserves #", Ini.get (d, app, "color") = SOME "#ff8800")
      val () = check ("path preserves ;", Ini.get (d, app, "path") = SOME "/usr/bin;/opt/bin")
      val () = check ("multi-value get=last", Ini.get (d, app, "tag") = SOME "beta")
      val () = check ("multi-value getAll", Ini.getAll (d, app, "tag") = ["alpha", "beta"])
      val () = check ("merged section", Ini.getBool (d, app, "extra") = SOME true)
      val () = check ("case sensitive default", Ini.get (d, app, "NAME") = NONE)

      (* Strict mode checks *)
      val () = check ("strict rejects dup section",
        raisesIni [IniPos.DuplicateSection] (fn () => Ini.parseWith IniConfig.strict "[a]\nx=1\n[a]\ny=2\n"))
      val () = check ("strict rejects dup key",
        raisesIni [IniPos.DuplicateKey] (fn () => Ini.parseWith IniConfig.strict "[a]\nx=1\nx=2\n"))
      val () = check ("strict rejects BOM",
        raisesIni [IniPos.Encoding] (fn () =>
          Ini.parseBytes IniConfig.strict (Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx61, 0wx3D, 0wx31])))
      val () = check ("strict rejects valueless",
        raisesIni [IniPos.Syntax] (fn () => Ini.parseWith IniConfig.strict "[a]\nflag\n"))
      val dStrict = Ini.parseWith IniConfig.strict "[a]\nq = \"hello\\nworld\"\nl = 'a\\nb'\n"
      val () = check ("strict double quote escape", Ini.get (dStrict, Ini.sec "a", "q") = SOME "hello\nworld")
      val () = check ("strict single quote literal", Ini.get (dStrict, Ini.sec "a", "l") = SOME "a\\nb")
    in
      ()
    end

  fun testPythonDialect () =
    let
      val src =
        "[DEFAULT]\n"
        ^ "base = /opt/rune\n"
        ^ "mode : release\n"
        ^ "\n"
        ^ "[Build]\n"
        ^ "BinDir = %(base)s/bin\n"
        ^ "notes = first line\n"
        ^ "  # indented comment ignored\n"
        ^ "  second line\n"
        ^ "\n"
        ^ "  fourth line\n"
        ^ "\n"
      val d = Ini.parseWith IniConfig.python src
      val bld = Ini.sec "Build"
      val () = check ("python basic interp + DEFAULT", Ini.get (d, bld, "bindir") = SOME "/opt/rune/bin")
      val () = check ("python colon delimiter + DEFAULT", Ini.get (d, bld, "MODE") = SOME "release")
      val () = check ("python multiline w/ empty line & comment",
        Ini.get (d, bld, "notes") = SOME "first line\nsecond line\n\nfourth line")
      val () = check ("python section case sensitive", Ini.hasSection (d, Ini.sec "build") = false)
      val () = check ("python forbids root keys",
        raisesIni [IniPos.MissingSectionHeader] (fn () => Ini.parseWith IniConfig.python "orphan = 1\n"))
      val cfgNoVal = IniConfig.withValuelessPolicy IniConfig.ValuelessAsNone IniConfig.python
      val dnv = Ini.parseWith cfgNoVal "[s]\nflag\nempty =\n"
      val () = check ("python allow_no_value flag", Ini.getRaw (dnv, Ini.sec "s", "flag") = SOME NONE)
      val () = check ("python allow_no_value empty", Ini.getRaw (dnv, Ini.sec "s", "empty") = SOME (SOME ""))
    in
      ()
    end

  fun testGitDialect () =
    let
      val src =
        "[Core]\n"
        ^ "\tbare = false\n"
        ^ "\tautocrlf\n"
        ^ "\tpackedGitLimit = 512m\n"
        ^ "\tlong = foo\\\n"
        ^ "bar\n"
        ^ "\tmixed = a\"b # not comment\"c # real comment\n"
        ^ "\tquoted = \"hello \\\n"
        ^ "world\"\n"
        ^ "[remote \"Origin\"]\n"
        ^ "\turl = https://example.com/a.git\n"
        ^ "\tfetch = +refs/heads/*:refs/remotes/origin/*\n"
        ^ "\tfetch = +refs/tags/*:refs/tags/*\n"
        ^ "[remote \"My\\\"Sub]Name\"]\n"
        ^ "\turl = ssh://git@example.com/b.git\n"
        ^ "[Branch.Main]\n"
        ^ "\tmerge = refs/heads/main\n"
      val d = Ini.parseWith IniConfig.git src
      val () = check ("git CI section & key", Ini.getBool (d, Ini.sec "core", "BARE") = SOME false)
      val () = check ("git bare flag = true", Ini.getBool (d, Ini.sec "core", "autocrlf") = SOME true)
      val () = check ("git 512m int suffix",
        Ini.getGitInt (d, Ini.sec "core", "packedgitlimit") = SOME (IntInf.fromInt (512 * 1024 * 1024)))
      val () = check ("git backslash continuation", Ini.get (d, Ini.sec "core", "long") = SOME "foobar")
      val () = check ("git partial quote & inline comment",
        Ini.get (d, Ini.sec "core", "mixed") = SOME "ab # not commentc")
      val () = check ("git quoted continuation", Ini.get (d, Ini.sec "core", "quoted") = SOME "hello world")
      val () = check ("git subsection case sensitive hit",
        Ini.get (d, Ini.subsec ("REMOTE", "Origin"), "url") = SOME "https://example.com/a.git")
      val () = check ("git subsection case sensitive miss",
        Ini.get (d, Ini.subsec ("remote", "origin"), "url") = NONE)
      val () = check ("git multi-value fetch",
        Ini.getAll (d, Ini.subsec ("remote", "Origin"), "fetch")
        = ["+refs/heads/*:refs/remotes/origin/*", "+refs/tags/*:refs/tags/*"])
      val () = check ("git escaped quote & bracket in subsection",
        Ini.get (d, Ini.subsec ("remote", "My\"Sub]Name"), "url") = SOME "ssh://git@example.com/b.git")
      val () = check ("git legacy dotted subsection lowercased",
        Ini.get (d, Ini.subsec ("branch", "main"), "merge") = SOME "refs/heads/main")
      val () = check ("git rejects unknown escape",
        raisesIni [IniPos.Lexical] (fn () => Ini.parseWith IniConfig.git "[core]\n\tx = \\q\n"))
      val () = check ("git rejects unquoted newline in quote",
        raisesIni [IniPos.Syntax] (fn () => Ini.parseWith IniConfig.git "[core]\n\tx = \"a\nb\"\n"))
    in
      ()
    end

  fun testFreedesktopDialect () =
    let
      val src =
        "# Desktop Entry\n"
        ^ "[Desktop Entry]\n"
        ^ "Type=Application\n"
        ^ "Name=Rune Editor\n"
        ^ "Name[sr]=Serbian\n"
        ^ "Name[sr@latin]=Serbian Latin\n"
        ^ "Name[sr_RS]=Serbian RS\n"
        ^ "Name[sr_RS@latin]=Serbian RS Latin\n"
        ^ "Comment=\\sLeading space\\nSecond line\\tTabbed\\\\End\n"
        ^ "MimeType=text/plain;text/x-sml\\;v2;application/x-rune;\n"
        ^ "Terminal=false\n"
      val d = Ini.parseWith IniConfig.freedesktop src
      val de = Ini.sec "Desktop Entry"
      val () = check ("freedesktop escapes",
        Ini.get (d, de, "Comment") = SOME " Leading space\nSecond line\tTabbed\\End")
      val () = check ("freedesktop ; list with escaped \\;",
        Ini.getList #";" (d, de, "MimeType") = SOME ["text/plain", "text/x-sml;v2", "application/x-rune"])
      val () = check ("freedesktop strict bool", Ini.getBool (d, de, "Terminal") = SOME false)
      val () = check ("freedesktop locale 1: lang_COUNTRY@MOD",
        Ini.getLocalized (d, de, "Name", "sr_RS.UTF-8@latin") = SOME "Serbian RS Latin")
      val () = check ("freedesktop locale 2: lang_COUNTRY",
        Ini.getLocalized (d, de, "Name", "sr_RS.UTF-8") = SOME "Serbian RS")
      val () = check ("freedesktop locale 3: lang@MOD",
        Ini.getLocalized (d, de, "Name", "sr_BA.UTF-8@latin") = SOME "Serbian Latin")
      val () = check ("freedesktop locale 4: lang",
        Ini.getLocalized (d, de, "Name", "sr_ME.UTF-8") = SOME "Serbian")
      val () = check ("freedesktop locale 5: unlocalized fallback",
        Ini.getLocalized (d, de, "Name", "ja_JP.UTF-8") = SOME "Rune Editor")
      val () = check ("freedesktop rejects ; comment",
        raisesIni [IniPos.MissingSectionHeader, IniPos.Syntax]
          (fn () => Ini.parseWith IniConfig.freedesktop "; not a comment\n[Desktop Entry]\nName=x\n"))
      val () = check ("freedesktop rejects non-strict bool",
        raisesIni [IniPos.TypeMismatch] (fn () =>
          Ini.getBool (Ini.parseWith IniConfig.freedesktop "[Desktop Entry]\nTerminal=yes\n", de, "Terminal")))
      val () = check ("freedesktop rejects duplicate group",
        raisesIni [IniPos.DuplicateSection] (fn () =>
          Ini.parseWith IniConfig.freedesktop "[Desktop Entry]\nName=a\n[Desktop Entry]\nType=b\n"))
    in
      ()
    end

  fun testSystemdDialect () =
    let
      val src =
        "[Unit]\n"
        ^ "Description=Rune Daemon \\\n"
        ^ "# interleaved comment inside continuation!\n"
        ^ "; another comment!\n"
        ^ "Service\n"
        ^ "[Service]\n"
        ^ "ExecStart=/usr/bin/old\n"
        ^ "ExecStart=\n"
        ^ "ExecStart=/usr/bin/rune --serve\n"
        ^ "ExecStart=/usr/bin/rune --post\n"
      val d = Ini.parseWith IniConfig.systemd src
      val () = check ("systemd comment-interleaved continuation",
        Ini.get (d, Ini.sec "Unit", "Description") = SOME "Rune Daemon Service")
      val () = check ("systemd empty-assignment list reset",
        Ini.getAll (d, Ini.sec "Service", "ExecStart")
        = ["/usr/bin/rune --serve", "/usr/bin/rune --post"])
    in
      ()
    end

  fun testPhpWindowsEditorConfig () =
    let
      (* PHP *)
      val phpSrc =
        "; php.ini\n"
        ^ "[php]\n"
        ^ "msg = \"line1\nline2\" ; inline comment\n"
        ^ "flag = Off\n"
        ^ "empty_bool = none\n"
        ^ "ext[] = pdo\n"
        ^ "ext[] = sqlite3\n"
        ^ "map[host] = 127.0.0.1\n"
      val dp = Ini.parseWith IniConfig.php phpSrc
      val phpS = Ini.sec "php"
      val () = check ("php multiline double-quoted + inline comment",
        Ini.get (dp, phpS, "msg") = SOME "line1\nline2")
      val () = check ("php Off=false", Ini.getBool (dp, phpS, "flag") = SOME false)
      val () = check ("php none=false", Ini.getBool (dp, phpS, "empty_bool") = SOME false)
      val () = check ("php array push entries",
        List.length (List.filter (fn e => #key e = "ext" andalso #arrayKey e = SOME IniStream.ArrayPush) (Ini.entries (dp, phpS))) = 2)
      val () = check ("php assoc array key",
        List.exists (fn e => #key e = "map" andalso #arrayKey e = SOME (IniStream.ArrayAssoc "host") andalso #value e = SOME "127.0.0.1") (Ini.entries (dp, phpS)))

      (* Windows: UTF-16LE with BOM + CRLF + outer quote strip + CI *)
      val winText = "; win32\r\n[Paths]\r\nDir=\"C:\\Program Files\\Rune\"\r\n"
      val winBytes = Word8Vector.concat [
        Word8Vector.fromList [0wxFF, 0wxFE],
        Encoding.encodeString (Encoding.Utf16LE, winText)
      ]
      val dw = Ini.parseBytes IniConfig.windows winBytes
      val () = check ("windows UTF-16LE BOM + CI + strip outer quotes",
        Ini.get (dw, Ini.sec "paths", "dir") = SOME "C:\\Program Files\\Rune")

      (* Windows-1252 explicit encoding *)
      val win1252Bytes = Encoding.encodeString (Encoding.Windows1252, "[s]\ncurrency=100\226\130\172\r\n")
      val dw2 = Ini.parseBytes (IniConfig.withEncoding (SOME Encoding.Windows1252) IniConfig.windows) win1252Bytes
      val () = check ("windows-1252 euro decode", Ini.get (dw2, Ini.sec "s", "currency") = SOME "100\226\130\172")

      (* EditorConfig: last ']' glob header + UTF-8 BOM *)
      val ecSrc =
        "\239\187\191# EditorConfig\n"
        ^ "root = true\n"
        ^ "[[a-z]*.{sml,mlb}]\n"
        ^ "indent_style = space\n"
        ^ "indent_size = 2\n"
      val dec = Ini.parseWith IniConfig.editorconfig ecSrc
      val () = check ("editorconfig root=true", Ini.getBool (dec, Ini.Root, "ROOT") = SOME true)
      val () = check ("editorconfig last-] glob header",
        Ini.getInt (dec, Ini.sec "[a-z]*.{sml,mlb}", "indent_size") = SOME 2)

      (* UnicodeCaseFold lookup *)
      val uCfg = IniConfig.withKeyCase IniConfig.UnicodeCaseFold IniConfig.default
      val du = Ini.parseWith uCfg "[s]\nStra\195\159e = Main\n"
      val () = check ("unicode case fold eszett", Ini.get (du, Ini.sec "s", "STRASSE") = SOME "Main")

      (* Typed numeric getters *)
      val dn = Ini.parse "[n]\nhex = 0x1F\noct = 0o755\nbin = 0b1010\nneg = -42\nflt = -3.25\nbig = 999999999999999999999999999\n"
      val ns = Ini.sec "n"
      val () = check ("getInt hex", Ini.getInt (dn, ns, "hex") = SOME 31)
      val () = check ("getInt oct", Ini.getInt (dn, ns, "oct") = SOME 493)
      val () = check ("getInt bin", Ini.getInt (dn, ns, "bin") = SOME 10)
      val () = check ("getInt neg", Ini.getInt (dn, ns, "neg") = SOME ~42)
      val () = check ("getReal neg",
        case Ini.getReal (dn, ns, "flt") of SOME x => Real.== (x, ~3.25) | NONE => false)
      val () = check ("getIntInf huge",
        Option.map IntInf.toString (Ini.getIntInf (dn, ns, "big")) = SOME "999999999999999999999999999")
    in
      ()
    end

  fun testAuditDialectRegressions () =
    let
      (* 1. Python indented sibling keys must NOT merge into first key (CPython parity) *)
      val indPySrc =
        "[s]\n"
        ^ "  k1 = v1\n"
        ^ "  k2 = v2\n"
        ^ "    cont\n"
        ^ "  k3 = v3\n"
      val dInd = Ini.parseWith IniConfig.python indPySrc
      val () = check ("python indented sibling keys k1", Ini.get (dInd, Ini.sec "s", "k1") = SOME "v1")
      val () = check ("python indented sibling keys k2+cont", Ini.get (dInd, Ini.sec "s", "k2") = SOME "v2\ncont")
      val () = check ("python indented sibling keys k3", Ini.get (dInd, Ini.sec "s", "k3") = SOME "v3")
      val cstInd = IniDoc.parseWith IniConfig.python indPySrc
      val () = check ("python indented sibling keys CST identity", IniDoc.toString cstInd = indPySrc)
      val () = check ("python indented sibling keys CST get k2",
        IniDoc.get (cstInd, IniPath.parse "s.k2") = SOME "v2\ncont")

      (* 2. Python [DEFAULT] must NOT leak into nonexistent sections, but DOES into existing empty ones *)
      val dDef = Ini.parseWith IniConfig.python "[DEFAULT]\nx = 1\n[empty]\n"
      val () = check ("python DEFAULT nonexistent section get=NONE",
        Ini.get (dDef, Ini.sec "nonexistent", "x") = NONE)
      val () = check ("python DEFAULT nonexistent section hasKey=false",
        not (Ini.hasKey (dDef, Ini.sec "nonexistent", "x")))
      val () = check ("python DEFAULT nonexistent section getAll=[]",
        Ini.getAll (dDef, Ini.sec "nonexistent", "x") = [])
      val () = check ("python DEFAULT existing empty section inherits",
        Ini.get (dDef, Ini.sec "empty", "x") = SOME "1")
      val () = check ("python rejects empty section []",
        raisesIni [IniPos.InvalidSectionName] (fn () => Ini.parseWith IniConfig.python "[]\na = 1\n"))

      (* 3. Git backslash continuation inside double quotes with #/; on continuation lines *)
      val gitQuoteCont =
        "[core]\n"
        ^ "\ta = \"hello \\\n"
        ^ "# still quoted \\\n"
        ^ "; also quoted \\\n"
        ^ "world\"\n"
      val dGqc = Ini.parseWith IniConfig.git gitQuoteCont
      val () = check ("git quoted backslash continuation preserves # and ;",
        Ini.get (dGqc, Ini.sec "core", "a") = SOME "hello # still quoted ; also quoted world")
      val () = check ("git quoted backslash continuation CST identity",
        IniDoc.toString (IniDoc.parseWith IniConfig.git gitQuoteCont) = gitQuoteCont)

      (* 4. Inline comment prefix before '=' on valueless line & InlineAfterSpace quote protection *)
      val cfgBareIc =
        IniConfig.withValuelessPolicy IniConfig.ValuelessAsNone
          (IniConfig.withInlineCommentPrefixes [#";"]
            (IniConfig.withInlineCommentMode IniConfig.InlineAfterSpace IniConfig.default))
      val dBareIc = Ini.parseWith cfgBareIc "[s]\nflag ; note: a = b\ntest;3 = 345\n"
      val () = check ("bare key stops before inline comment containing =",
        Ini.getRaw (dBareIc, Ini.sec "s", "flag") = SOME NONE)
      val () = check ("key with non-space semicolon still splits at =",
        Ini.get (dBareIc, Ini.sec "s", "test;3") = SOME "345")

      val cfgWinIc =
        IniConfig.withInlineCommentPrefixes [#";"]
          (IniConfig.withInlineCommentMode IniConfig.InlineAfterSpace IniConfig.windows)
      val dWinIc = Ini.parseWith cfgWinIc "[s]\nmsg = \"hello ; world\" ; real comment\n"
      val () = check ("InlineAfterSpace respects quotes in StripOuterQuotes",
        Ini.get (dWinIc, Ini.sec "s", "msg") = SOME "hello ; world")

      val cfgSqSpace =
        IniConfig.withInlineCommentPrefixes [#";"]
          (IniConfig.withInlineCommentMode IniConfig.InlineAfterSpace IniConfig.strict)
      val () = check ("StandardQuoted InlineAfterSpace rejects missing space before ;",
        raisesIni [IniPos.Syntax] (fn () => Ini.parseWith cfgSqSpace "[s]\na = \"foo\";bad\n"))
      val () = check ("StandardQuoted InlineAfterSpace accepts space before ;",
        Ini.get (Ini.parseWith cfgSqSpace "[s]\na = \"foo\" ; ok\n", Ini.sec "s", "a") = SOME "foo")

      (* 5. Numeric parsing edge cases & giant-digit DoS guard *)
      val giantDigits = String.concat (List.tabulate (500, fn _ => "99999999999999999999"))
      val dNum = Ini.parse ("[n]\ngiant = " ^ giantDigits ^ "\nsmlneg = ~1.5\n")
      val () = check ("getInt rejects giant digit string quickly with TypeMismatch",
        raisesIni [IniPos.TypeMismatch] (fn () => Ini.getInt (dNum, Ini.sec "n", "giant")))
      val () = check ("getReal rejects SML tilde ~1.5",
        raisesIni [IniPos.TypeMismatch] (fn () => Ini.getReal (dNum, Ini.sec "n", "smlneg")))
      val dPyFloat = Ini.parseWith IniConfig.python "[n]\nbad = \n  1.5\n"
      val () = check ("getReal rejects leading newline in multiline value",
        raisesIni [IniPos.TypeMismatch] (fn () => Ini.getReal (dPyFloat, Ini.sec "n", "bad")))

      (* 6. Freedesktop getLocalized with malformed trailing '_' or '@' *)
      val dLoc = Ini.parseWith IniConfig.freedesktop "[Desktop Entry]\nName=Base\nName[sr]=Serb\n"
      val () = check ("getLocalized handles trailing underscore gracefully",
        Ini.getLocalized (dLoc, Ini.sec "Desktop Entry", "Name", "sr_") = SOME "Serb")
      val () = check ("getLocalized handles trailing at-sign gracefully",
        Ini.getLocalized (dLoc, Ini.sec "Desktop Entry", "Name", "sr@") = SOME "Serb")

      (* 7. PHP arrayKey equality & merge preservation *)
      val dPhp1 = Ini.parseWith IniConfig.php "[s]\na[x] = 1\n"
      val dPhp2 = Ini.parseWith IniConfig.php "[s]\na[y] = 1\n"
      val () = check ("Ini.equal distinguishes PHP arrayKey subscripts", not (Ini.equal (dPhp1, dPhp2)))
      val dPhpM = Ini.merge (dPhp1, dPhp2)
      val () = check ("Ini.merge preserves PHP arrayKey",
        List.exists (fn e => #key e = "a" andalso #arrayKey e = SOME (IniStream.ArrayAssoc "y"))
          (Ini.entries (dPhpM, Ini.sec "s")))

      (* 8. Linear-time O(N) duplicate policies on larger sections *)
      val manyKeepLast =
        "[s]\n"
        ^ String.concat (List.tabulate (1000, fn i => "k" ^ Int.toString (i mod 50) ^ " = " ^ Int.toString i ^ "\n"))
      val dKl = Ini.parseWith (IniConfig.withKeyDupPolicy IniConfig.KeepLast IniConfig.default) manyKeepLast
      val () = check ("O(N) KeepLast count and latest value",
        List.length (Ini.entries (dKl, Ini.sec "s")) = 50
        andalso Ini.get (dKl, Ini.sec "s", "k0") = SOME "950"
        andalso Ini.get (dKl, Ini.sec "s", "k49") = SOME "999")
      val dKf = Ini.parseWith (IniConfig.withKeyDupPolicy IniConfig.KeepFirst IniConfig.default) manyKeepLast
      val () = check ("O(N) KeepFirst count and earliest value",
        List.length (Ini.entries (dKf, Ini.sec "s")) = 50
        andalso Ini.get (dKf, Ini.sec "s", "k0") = SOME "0")
    in
      ()
    end

  val suite =
    Test.describe "ini/dialects" [
      Test.it "standard_and_strict" testStandardAndStrict,
      Test.it "python_dialect" testPythonDialect,
      Test.it "git_dialect" testGitDialect,
      Test.it "freedesktop_dialect" testFreedesktopDialect,
      Test.it "systemd_dialect" testSystemdDialect,
      Test.it "php_windows_editorconfig" testPhpWindowsEditorConfig,
      Test.it "audit_dialect_regressions" testAuditDialectRegressions
    ]
end

structure IniDialectsMain = Main (struct val name = "ini/dialects" val tests = IniDialectsSuite.suite end)
val () = IniDialectsMain.main ()
