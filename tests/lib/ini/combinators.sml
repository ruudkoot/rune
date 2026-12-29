(* libraries: test/unit encoding json pretty ini *)
(* Combinators, Pretty.doc, Json bridge, IniPath, IniCursor, IniStream pull/push/
   writer, merge/diff, and IniPos diagnostics tests (docs/plans/lib/ini.md, M9). *)
structure IniCombinatorsSuite =
struct
  val check = Expect.that

  fun testBuildAndPretty () =
    let
      val blocks = [
        IniBuild.sectionComment "Rune service config",
        IniBuild.section ("server", [
          IniBuild.comment "bind settings",
          IniBuild.entry ("host", "127.0.0.1"),
          IniBuild.intEntry ("port", 8080),
          IniBuild.boolEntry ("tls", true),
          IniBuild.realEntry ("timeout", 2.5),
          IniBuild.listEntry #"," ("origins", ["localhost", "rune.dev"]),
          IniBuild.blank
        ])
      ]
      val d = IniBuild.build IniConfig.default blocks
      val srv = Ini.sec "server"
      val () = check ("IniBuild intEntry", Ini.getInt (d, srv, "port") = SOME 8080)
      val () = check ("IniBuild boolEntry", Ini.getBool (d, srv, "tls") = SOME true)
      val () = check ("IniBuild listEntry", Ini.getList #"," (d, srv, "origins") = SOME ["localhost", "rune.dev"])
      val rendered = IniBuild.render IniConfig.defaultEmit blocks
      val () = check ("IniBuild render preserves comments", String.isSubstring "# Rune service config" rendered)
      val prettyStr = Ini.pretty 80 d
      val () = check ("Ini.pretty round-trips", Ini.equal (Ini.parse prettyStr, d))

      (* Freedesktop builder with escaped ; list and localized entry *)
      val fdDoc = IniBuild.build IniConfig.freedesktop [
        IniBuild.section ("Desktop Entry", [
          IniBuild.entry ("Name", "Rune"),
          IniBuild.localizedEntry ("Name", "nl", "Rune NL"),
          IniBuild.listEntry #";" ("MimeType", ["text/plain", "a;b"])
        ])
      ]
      val () = check ("IniBuild freedesktop localized",
        Ini.getLocalized (fdDoc, Ini.sec "Desktop Entry", "Name", "nl_NL.UTF-8") = SOME "Rune NL")
      val () = check ("IniBuild freedesktop list escape",
        Ini.getList #";" (fdDoc, Ini.sec "Desktop Entry", "MimeType") = SOME ["text/plain", "a;b"])
    in
      ()
    end

  fun testJsonBridgeMergeDiff () =
    let
      val d = Ini.parse "[db]\nhost = 127.0.0.1\ntag = a\ntag = b\n"
      val jLast = Ini.toJson Ini.JsonLastValue d
      val jMulti = Ini.toJson Ini.JsonArrayOnMulti d
      val jAll = Ini.toJson Ini.JsonAlwaysArray d
      val () = check ("toJson JsonLastValue",
        case Json.member ("db", jLast) of
          SOME obj => Json.member ("tag", obj) = SOME (Json.String "b")
        | NONE => false)
      val () = check ("toJson JsonArrayOnMulti",
        case Json.member ("db", jMulti) of
          SOME obj =>
            Json.member ("host", obj) = SOME (Json.String "127.0.0.1")
            andalso Json.member ("tag", obj) = SOME (Json.Array [Json.String "a", Json.String "b"])
        | NONE => false)
      val () = check ("toJson JsonAlwaysArray",
        case Json.member ("db", jAll) of
          SOME obj => Json.member ("host", obj) = SOME (Json.Array [Json.String "127.0.0.1"])
        | NONE => false)
      val dBack = Ini.fromJson IniConfig.default jMulti
      val () = check ("fromJson round-trip", Ini.equal (dBack, d))

      (* Merge & diff *)
      val base = Ini.parse "[a]\nx = 1\ny = 2\n[old]\nk = v\n"
      val over = Ini.parse "[a]\ny = 99\nz = 3\n[new]\np = q\n"
      val merged = Ini.merge (Ini.parseWith (IniConfig.withKeyDupPolicy IniConfig.KeepLast IniConfig.default) "[a]\nx = 1\ny = 2\n", over)
      val () = check ("merge overwrites & adds",
        Ini.get (merged, Ini.sec "a", "y") = SOME "99"
        andalso Ini.get (merged, Ini.sec "a", "z") = SOME "3"
        andalso Ini.get (merged, Ini.sec "new", "p") = SOME "q")
      val diffs = Ini.diff (base, over)
      val () = check ("diff detects removed/added sections & changed key",
        List.exists (fn Ini.RemovedSection s => s = Ini.sec "old" | _ => false) diffs
        andalso List.exists (fn Ini.AddedSection s => s = Ini.sec "new" | _ => false) diffs
        andalso List.exists (fn Ini.ChangedKey (_, "y", ["2"], ["99"]) => true | _ => false) diffs)
    in
      ()
    end

  fun testPathAndCursor () =
    let
      val src =
        "[core]\n"
        ^ "\tbare = false\n"
        ^ "[remote \"origin\"]\n"
        ^ "\turl = https://a.test/r.git\n"
        ^ "\tfetch = r1\n"
        ^ "\tfetch = r2\n"
      val d = Ini.parseWith IniConfig.git src
      val p1 = IniPath.parse "remote.\"origin\".fetch[1]"
      val () = check ("IniPath parse/get index", IniPath.get (p1, d) = SOME "r2")
      val () = check ("IniPath negative index",
        IniPath.get (IniPath.parse "remote.\"origin\".fetch[-1]", d) = SOME "r2")
      val () = check ("IniPath toString round-trip", IniPath.equal (IniPath.parse (IniPath.toString p1), p1))
      val jp = IniPath.parseJsonPointer "/core/bare"
      val () = check ("JSON Pointer parse/get", IniPath.get (jp, d) = SOME "false")
      val () = check ("JSON Pointer round-trip", IniPath.toJsonPointer jp = "/core/bare")

      (* Cursor navigation & edits *)
      val doc = IniDoc.parseWith IniConfig.git src
      val c0 = IniCursor.fromDoc doc
      val () = check ("cursor root focus", IniCursor.currentFocus c0 = IniCursor.FocusDoc)
      val cSec = valOf (IniCursor.downSection (c0, Ini.subsec ("remote", "origin")))
      val cUrl = valOf (IniCursor.downKey (cSec, "url"))
      val cFetch0 = valOf (IniCursor.nextSibling cUrl)
      val cFetch1 = valOf (IniCursor.nextSibling cFetch0)
      val () = check ("cursor sibling value", IniCursor.currentValue cFetch1 = SOME "r2")
      val () = check ("cursor prevSibling", IniCursor.currentValue (valOf (IniCursor.prevSibling cFetch1)) = SOME "r1")
      val cEdited = IniCursor.replaceValue "r2-updated" cFetch1
      val doc1 = IniCursor.toDoc cEdited
      val () = check ("cursor replaceValue matches IniDoc.setAt",
        IniDoc.toString doc1 = IniDoc.toString (IniDoc.setAt (doc, IniCursor.path cFetch1, "r2-updated")))
      val cInserted = IniCursor.insertAfterEntry ("pushurl", "ssh://b.test/r.git") cUrl
      val () = check ("cursor insertAfterEntry",
        IniDoc.get (IniCursor.toDoc cInserted, IniPath.parse "remote.\"origin\".pushurl") = SOME "ssh://b.test/r.git")
    in
      ()
    end

  fun testStreamPushAndWriter () =
    let
      val src =
        "# banner\r\n"
        ^ "[sec]\r\n"
        ^ "a = hello\r\n"
        ^ "  world\r\n"
        ^ "b : 42\r\n"
      val cfg = IniConfig.withReportComments true IniConfig.python
      val whole = IniStream.toList (IniStream.fromString cfg src)

      (* Feed 1 byte at a time *)
      val bytes = Byte.stringToBytes src
      val n = Word8Vector.length bytes
      fun feedOne (i, dec, acc) =
        if i >= n then acc @ IniStream.finishPush dec
        else
          let
            val sl = Word8VectorSlice.slice (bytes, i, SOME 1)
            val (evs, dec1) = IniStream.feed (dec, sl)
          in
            feedOne (i + 1, dec1, acc @ evs)
          end
      val pushed = feedOne (0, IniStream.pushDecoder cfg, [])
      val () = check ("1-byte push matches whole pull (events & spans)", pushed = whole)

      (* 1-byte push invariance on UTF-16LE with BOM *)
      val u16Bytes = Word8Vector.concat [
        Word8Vector.fromList [0wxFF, 0wxFE],
        Encoding.encodeString (Encoding.Utf16LE, "[s]\r\nk=caf\195\169\r\n")
      ]
      val wholeU16 = IniStream.toList (IniStream.fromBytes IniConfig.windows u16Bytes)
      fun feedU16 (i, dec, acc) =
        if i >= Word8Vector.length u16Bytes then acc @ IniStream.finishPush dec
        else
          let
            val sl = Word8VectorSlice.slice (u16Bytes, i, SOME 1)
            val (evs, dec1) = IniStream.feed (dec, sl)
          in
            feedU16 (i + 1, dec1, acc @ evs)
          end
      val pushedU16 = feedU16 (0, IniStream.pushDecoder IniConfig.windows, [])
      val () = check ("1-byte push UTF-16LE BOM matches whole pull", pushedU16 = wholeU16)

      (* Streaming writer round-trip *)
      val outBuf = ref ([] : string list)
      val w = IniStream.writerToSink IniConfig.defaultEmit (fn s => outBuf := s :: !outBuf)
      val () = List.app (fn (ev, _) => IniStream.writeEvent (w, ev)) (IniStream.toList (IniStream.fromString IniConfig.default "[a]\nx = 1\n"))
      val () = IniStream.finishWriter w
      val emitted = String.concat (List.rev (!outBuf))
      val () = check ("streaming writer round-trip", Ini.get (Ini.parse emitted, Ini.sec "a", "x") = SOME "1")

      (* Caret source diagnostic *)
      val badSrc = "[unclosed\n"
      val diagOk =
        (ignore (Ini.parse badSrc); false)
        handle IniPos.IniError e =>
          let val formatted = IniPos.formatErrorWithSource (badSrc, e)
          in String.isSubstring "[unclosed" formatted andalso String.isSubstring "^" formatted end
      val () = check ("formatErrorWithSource renders caret", diagOk)
    in
      ()
    end

  fun testInjectionSecurityPathAndStreamFixes () =
    let
      fun raisesCat (cat : IniPos.error_category) (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle IniPos.IniError e => #category e = cat

      (* 1. Emitter key/section/value injection defenses *)
      val () = check ("rejects newline in key",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.default, Ini.sec "a", "k = 1\n[evil]\nadmin", "true"))))
      val () = check ("rejects '[' prefix in key",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.default, Ini.sec "a", "[evil]", "true"))))
      val () = check ("rejects '=' inside key",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.default, Ini.sec "a", "x=y", "1"))))
      val () = check ("rejects ']' inside section name",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.default, Ini.sec "a] evil", "k", "1"))))
      val () = check ("rejects raw newline value in Standard",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.default, Ini.sec "a", "k", "ok\n[evil]\nadmin=true"))))
      val () = check ("rejects raw CR value in Git",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.git, Ini.sec "core", "k", "ok\r[evil]\radmin=true"))))
      val () = check ("rejects raw CR value in Python",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.python, Ini.sec "s", "k", "ok\r[evil]\radmin=true"))))
      val () = check ("rejects trailing backslash value in Systemd",
        raisesCat IniPos.Serialization (fn () =>
          Ini.encode (Ini.set (Ini.empty IniConfig.systemd, Ini.sec "Service", "ExecStart", "/bin/foo\\"))))
      val () = check ("IniBuild multiline comment prefixes every line safely",
        let
          val txt = IniBuild.render IniConfig.defaultEmit [
            IniBuild.sectionComment "line1\n[evil]\r\nadmin=true",
            IniBuild.section ("ok", [IniBuild.entry ("a", "1")])
          ]
          val d = Ini.parse txt
        in
          Ini.sections d = [Ini.sec "ok"] andalso not (Ini.hasSection (d, Ini.sec "evil"))
        end)
      val () = check ("IniBuild rejects Freedesktop listEntry before first section",
        raisesCat IniPos.Serialization (fn () =>
          IniBuild.render (IniConfig.emitFor IniConfig.Freedesktop) [
            IniBuild.root [IniBuild.listEntry #";" ("MimeType", ["text/plain"])]
          ]))
      val () = check ("IniBuild.build honors custom delimiter and comment prefix",
        let
          val cfg = IniConfig.withDelimiters [#":"] (IniConfig.withCommentPrefixes [#";"] IniConfig.default)
          val d = IniBuild.build cfg [
            IniBuild.sectionComment "custom comment",
            IniBuild.section ("s", [IniBuild.entry ("k", "v")])
          ]
        in
          Ini.get (d, Ini.sec "s", "k") = SOME "v"
        end)

      (* 2. IniStream.writer keeps inline comments on the same line *)
      val icSrc = "[a] # sec note\nk = 1 # entry note\nm = 2\n"
      val icCfg = IniConfig.withReportComments true IniConfig.git
      val outRev = ref ([] : string list)
      val w = IniStream.writerToSink (IniConfig.emitFor IniConfig.Git) (fn s => outRev := s :: !outRev)
      val () = List.app (fn (ev, _) => IniStream.writeEvent (w, ev)) (IniStream.toList (IniStream.fromString icCfg icSrc))
      val () = IniStream.finishWriter w
      val icEmitted = String.concat (List.rev (!outRev))
      val dIc = Ini.parseWith IniConfig.git icEmitted
      val () = check ("IniStream writer inline comments round-trip cleanly",
        Ini.get (dIc, Ini.sec "a", "k") = SOME "1"
        andalso Ini.get (dIc, Ini.sec "a", "m") = SOME "2"
        andalso String.isSubstring "[a] # sec note\n" icEmitted
        andalso String.isSubstring "k = 1 # entry note\n" icEmitted)
      val () = check ("IniStream writer rejects newline inside inline comment",
        raisesCat IniPos.Serialization (fn () =>
          let
            val w2 = IniStream.writerToSink IniConfig.defaultEmit (fn _ => ())
          in
            IniStream.writeEvent (w2, IniStream.Comment {prefix = #"#", text = "bad\n[evil]", inline = true})
          end))

      (* 3. IniPath round-trip edge cases *)
      val pathsToRoundTrip = [
        IniPath.root,
        IniPath.section Ini.Root,
        IniPath.key (Ini.Root, "a.b"),
        IniPath.index (Ini.Root, "a.b", 0),
        IniPath.index (Ini.sec "s", "a.b", 1),
        IniPath.index (Ini.subsec ("remote", "origin"), "a.b", ~1),
        IniPath.key (Ini.sec "s", "k[0]"),
        IniPath.key (Ini.sec "Desktop Entry", "Name[fr]")
      ]
      val () = check ("IniPath parse(toString p) = p for tricky root/quoted/indexed paths",
        List.all (fn p => IniPath.equal (IniPath.parse (IniPath.toString p), p)) pathsToRoundTrip)

      (* 4. 1-byte push invariance on long line & multi-line PHP quoted string *)
      val longPhp =
        "[s]\n"
        ^ "big = \"" ^ String.concat (List.tabulate (80, fn i => "line-" ^ Int.toString i ^ "\n")) ^ "end\" ; tail\n"
      val phpBytes = Byte.stringToBytes longPhp
      val wholePhp = IniStream.toList (IniStream.fromBytes IniConfig.php phpBytes)
      fun pushAll (i, dec, accRev) =
        if i >= Word8Vector.length phpBytes then List.revAppend (accRev, IniStream.finishPush dec)
        else
          let
            val (evs, dec1) = IniStream.feed (dec, Word8VectorSlice.slice (phpBytes, i, SOME 1))
          in
            pushAll (i + 1, dec1, List.revAppend (evs, accRev))
          end
      val () = check ("1-byte push invariance on 80-line PHP quoted string",
        pushAll (0, IniStream.pushDecoder IniConfig.php, []) = wholePhp)
    in
      ()
    end

  val suite =
    Test.describe "ini/combinators" [
      Test.it "build_and_pretty" testBuildAndPretty,
      Test.it "json_bridge_merge_diff" testJsonBridgeMergeDiff,
      Test.it "path_and_cursor" testPathAndCursor,
      Test.it "stream_push_and_writer" testStreamPushAndWriter,
      Test.it "injection_security_path_stream_fixes" testInjectionSecurityPathAndStreamFixes
    ]
end

structure IniCombinatorsMain = Main (struct val name = "ini/combinators" val tests = IniCombinatorsSuite.suite end)
val () = IniCombinatorsMain.main ()
