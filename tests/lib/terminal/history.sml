(* libraries: test/unit binary io unicode *)
(* PromptHistory and DEVICE.clearScreen tests: defaultFileFor, escape/unescape
   roundtrips, multi-session append/refresh, atomic FileIo trim rewrites,
   and PosixDevice : DEVICE conformance. *)
structure TerminalHistoryTest =
struct
  val check = Expect.that

  fun envNonEmpty name =
    case OS.Process.getEnv name of
      SOME "" => NONE
    | v => v

  fun testDefaultFileFor () =
    let
      val r = PromptHistory.defaultFile ()
      val r2 = PromptHistory.defaultFileFor "rune"
      val rl = PromptHistory.defaultFileFor "rlisp"
      val empty = PromptHistory.defaultFileFor ""
      val hasBase =
        isSome (envNonEmpty "XDG_STATE_HOME")
        orelse isSome (envNonEmpty "LOCALAPPDATA")
        orelse isSome (envNonEmpty "HOME")
    in
      check ("defaultFile matches defaultFileFor \"rune\"", r = r2);
      check ("defaultFileFor \"\" is NONE", not (isSome empty));
      check ("defaultFileFor \"rlisp\" ends with rlisp/history when env is set",
             if hasBase then
               case rl of
                 SOME p => String.isSuffix "rlisp/history" p orelse String.isSuffix "rlisp\\history" p
               | NONE => false
             else not (isSome rl))
    end

  fun testEscapeRoundTrip () =
    let
      val samples = ["", "simple", "a\nb", "a\r\nb", "back\\slash\\n", "line1\nline2\\end\r"]
    in
      check ("unescape (escape s) = s",
             List.all (fn s => PromptHistory.unescape (PromptHistory.escape s) = s) samples);
      check ("escape produces single line",
             List.all (fn s =>
               not (CharVector.exists (fn c => c = #"\n" orelse c = #"\r") (PromptHistory.escape s)))
               samples)
    end

  fun testFilePersistenceAndAtomicTrim () =
    let
      val tmpBase =
        case envNonEmpty "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val pidStr = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val stamp = LargeInt.toString (Time.toMicroseconds (Time.now ()))
      val dir = OS.Path.joinDirFile {dir = tmpBase, file = "rune-hist-test-" ^ pidStr ^ "-" ^ stamp}
      val histPath = OS.Path.joinDirFile {dir = OS.Path.joinDirFile {dir = dir, file = "sub"}, file = "history"}
      val () = FileIo.removeTree dir
      val cleanup = fn () => (FileIo.removeTree dir handle _ => ())
    in
      (let
         val h1 = PromptHistory.load {file = SOME histPath, limit = 3}
         val h2 = PromptHistory.load {file = SOME histPath, limit = 3}
         val () = PromptHistory.add (h1, "one")
         val () = PromptHistory.add (h1, "one") (* consecutive duplicate skipped *)
         val () = PromptHistory.add (h1, "")    (* empty skipped *)
         val () = PromptHistory.add (h1, "two\nline2")
         val () = PromptHistory.refresh h2
         val () = PromptHistory.add (h2, "three")
         val () = PromptHistory.refresh h1
         val e1 = PromptHistory.entries h1
         (* Push past 2 * limit = 6 entries in file to trigger atomic trim on next load *)
         val () = List.app (fn s => PromptHistory.add (h1, s)) ["four", "five", "six", "seven", "eight"]
         val h3 = PromptHistory.load {file = SOME histPath, limit = 3}
         val e3 = PromptHistory.entries h3
         val rawLines =
           List.filter (fn l => l <> "")
             (String.fields (fn c => c = #"\n") (FileIo.readText histPath))
       in
         check ("multi-session add and refresh",
                Vector.foldr (op ::) [] e1 = ["one", "two\nline2", "three"]);
         check ("atomic trim keeps last limit entries on reload",
                Vector.foldr (op ::) [] e3 = ["six", "seven", "eight"]);
         check ("trimmed file on disk has exact limit lines",
                rawLines = ["six", "seven", "eight"])
       end before cleanup ())
      handle ex => (cleanup (); raise ex)
    end

  structure CheckPosixDevice : DEVICE = PosixDevice

  fun testClearScreenSignature () =
    let
      val _ = CheckPosixDevice.clearScreen : unit -> unit
    in
      check ("PosixDevice satisfies DEVICE including clearScreen", true)
    end

  fun testSafetyAndBounds () =
    let
      val hNeg = PromptHistory.load {file = NONE, limit = ~5}
      val () = PromptHistory.add (hNeg, "abc")
      val hZero = PromptHistory.load {file = NONE, limit = 0}
      val () = PromptHistory.add (hZero, "abc")
    in
      check ("defaultFileFor rejects path traversal and separators",
             not (isSome (PromptHistory.defaultFileFor ".."))
             andalso not (isSome (PromptHistory.defaultFileFor "."))
             andalso not (isSome (PromptHistory.defaultFileFor "../evil"))
             andalso not (isSome (PromptHistory.defaultFileFor "a/b"))
             andalso not (isSome (PromptHistory.defaultFileFor "a\\b")));
      check ("negative and zero limits do not raise Subscript",
             Vector.length (PromptHistory.entries hNeg) = 0
             andalso Vector.length (PromptHistory.entries hZero) = 0)
    end

  val tests =
    Test.describe "terminal/history"
      [Test.it "default-file-for" testDefaultFileFor,
       Test.it "escape-roundtrip" testEscapeRoundTrip,
       Test.it "file-persistence-and-atomic-trim" testFilePersistenceAndAtomicTrim,
       Test.it "clear-screen-signature" testClearScreenSignature,
       Test.it "safety-and-bounds" testSafetyAndBounds]
end

structure TerminalHistoryMain = Main (struct val name = "terminal/history" val tests = TerminalHistoryTest.tests end)
val () = TerminalHistoryMain.main ()
