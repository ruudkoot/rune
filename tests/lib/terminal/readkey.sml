(* libraries: test/unit unicode *)
(* Single-key unbuffered reads (LineEdit.readKey): single keys, escape
   sequences, Escape timeout flush, typeahead shared across readLine and
   readKey, Ctrl-C / Ctrl-D / EOF terminal restoration, keepRaw quiet mode,
   and basic-mode fallback. *)
functor KeyDevice (val avail : bool val answers : string list val failOnRead : bool) =
struct
  datatype mode = Cooked | Raw | Quiet
  structure Device =
  struct
    val mode = ref Cooked
    val enters = ref 0
    val quiets = ref 0
    val leaves = ref 0
    val waits : Time.time option list ref = ref []
    val reads = ref answers
    val written = ref ""
    val undone = ref ""
    fun available () = avail
    fun size () = {columns = 80, rows = 24}
    fun resizes () = 0
    fun enter {undo} = (enters := !enters + 1; mode := Raw; undone := undo)
    fun quiet () = (quiets := !quiets + 1; mode := Quiet; undone := "")
    fun leave () = (leaves := !leaves + 1; written := !written ^ !undone; undone := ""; mode := Cooked)
    fun read wait =
      (waits := !waits @ [wait];
       if failOnRead then raise Fail "read-error"
       else case !reads of [] => NONE | r :: rest => (reads := rest; SOME r))
    fun write s = written := !written ^ s
    fun clearScreen () = write "\027[2J\027[H"
    fun policy () = Grapheme.ByCluster
  end
  structure L = LineEditFn (structure Device = Device)
  val timeout = Time.fromMilliseconds 50
  fun key prompt = L.readKey {prompt = prompt, promptStyle = Style.plain, basic = false, escapeTimeout = timeout}
end

structure ReadKeyTest =
struct
  val check = Expect.that
  fun ch c = Key.Char (Char.ord c, Key.none)
  fun has (s, sub) = String.isSubstring sub s

  fun withStdIn (text : string, f : unit -> 'a) : 'a =
    let
      val saved = TextIO.getInstream TextIO.stdIn
      val () = TextIO.setInstream (TextIO.stdIn, TextIO.getInstream (TextIO.openString text))
    in
      (f () before TextIO.setInstream (TextIO.stdIn, saved))
      handle e => (TextIO.setInstream (TextIO.stdIn, saved); raise e)
    end

  structure Singles = KeyDevice (val avail = true
                                 val answers = [";", " ", "\r", "w", "\195\169", "\027[A", "\027[", "B"]
                                 val failOnRead = false)
  structure EscTimeout = KeyDevice (val avail = true val answers = ["\027", ""] val failOnRead = false)
  structure EscEof = KeyDevice (val avail = true val answers = ["\027"] val failOnRead = false)
  structure Prompts = KeyDevice (val avail = true val answers = ["a", "b", "c"] val failOnRead = false)
  structure AheadLineToKey = KeyDevice (val avail = true val answers = ["foo\r;w"] val failOnRead = false)
  structure AheadKeyToLine = KeyDevice (val avail = true val answers = [";bar\r"] val failOnRead = false)
  structure AheadCutEsc = KeyDevice (val avail = true val answers = ["foo\r\027[", "C"] val failOnRead = false)
  structure ProbeSkip = KeyDevice (val avail = true val answers = ["\027[1;3R\027[?0u;", "n"] val failOnRead = false)
  structure Controls = KeyDevice (val avail = true val answers = ["\003x", "\004"] val failOnRead = false)
  structure EmptyEof = KeyDevice (val avail = true val answers = [] val failOnRead = false)
  structure KeepRawDev = KeyDevice (val avail = true val answers = [";", "\003"] val failOnRead = false)
  structure FailDev = KeyDevice (val avail = true val answers = [] val failOnRead = true)
  structure BasicFlagDev = KeyDevice (val avail = true val answers = ["z"] val failOnRead = false)
  structure UnavailDev = KeyDevice (val avail = false val answers = ["z"] val failOnRead = false)

  fun singleKeys () =
    let
      val got = List.tabulate (8, fn _ => Singles.key "")
      val want = [
        Singles.L.KeyEvent (ch #";"),
        Singles.L.KeyEvent (ch #" "),
        Singles.L.KeyEvent (Key.Named (Key.Enter, Key.none)),
        Singles.L.KeyEvent (ch #"w"),
        Singles.L.KeyEvent (Key.Char (0xE9, Key.none)),
        Singles.L.KeyEvent (Key.Named (Key.Up, Key.none)),
        Singles.L.KeyEvent (Key.Named (Key.Down, Key.none)),
        Singles.L.KeyEnd]
    in
      check ("single keys and CSI sequences", got = want);
      check ("cooked after normal reads without keepRaw", !Singles.Device.mode = Singles.Cooked)
    end

  fun escapeTimeout () =
    let
      val r1 = EscTimeout.key ""
      val r2 = EscEof.key ""
      val r3 = EscEof.key ""
    in
      check ("escape flushed on timeout", r1 = EscTimeout.L.KeyEvent (Key.Named (Key.Escape, Key.none)));
      check ("timeout passed to second read", !EscTimeout.Device.waits = [NONE, SOME EscTimeout.timeout]);
      check ("escape flushed at EOF", r2 = EscEof.L.KeyEvent (Key.Named (Key.Escape, Key.none)));
      check ("EOF after flushed escape", r3 = EscEof.L.KeyEnd)
    end

  fun promptStyling () =
    let
      val st = Style.parameters "1;32"
      val r1 = Prompts.L.readKey {prompt = "", promptStyle = st, basic = false, escapeTimeout = Prompts.timeout}
      val w1 = !Prompts.Device.written
      val () = Prompts.Device.written := ""
      val r2 = Prompts.L.readKey {prompt = " ? ", promptStyle = Style.plain, basic = false, escapeTimeout = Prompts.timeout}
      val w2 = !Prompts.Device.written
      val () = Prompts.Device.written := ""
      val r3 = Prompts.L.readKey {prompt = " ? ", promptStyle = st, basic = false, escapeTimeout = Prompts.timeout}
      val w3 = !Prompts.Device.written
    in
      check ("keys returned", r1 = Prompts.L.KeyEvent (ch #"a")
                              andalso r2 = Prompts.L.KeyEvent (ch #"b")
                              andalso r3 = Prompts.L.KeyEvent (ch #"c"));
      check ("empty prompt writes nothing", w1 = "");
      check ("plain prompt writes no SGR", w2 = " ? ");
      check ("styled prompt wraps with SGR and reset", w3 = Style.sgr st ^ " ? " ^ Style.sgr Style.plain)
    end

  fun typeaheadSharing () =
    let
      val line1 = AheadLineToKey.L.readLine (AheadLineToKey.L.defaults, NONE)
      val k1 = AheadLineToKey.key ""
      val k2 = AheadLineToKey.key ""
      val k3 = AheadLineToKey.key ""
      val revKey = AheadKeyToLine.key ""
      val revLine = AheadKeyToLine.L.readLine (AheadKeyToLine.L.defaults, NONE)
      val cutLine = AheadCutEsc.L.readLine (AheadCutEsc.L.defaults, NONE)
      val cutKey = AheadCutEsc.key ""
    in
      check ("readLine gets foo", line1 = AheadLineToKey.L.Line "foo");
      check ("readKey gets queued semicolon", k1 = AheadLineToKey.L.KeyEvent (ch #";"));
      check ("readKey gets queued w", k2 = AheadLineToKey.L.KeyEvent (ch #"w"));
      check ("readKey gets EOF after burst", k3 = AheadLineToKey.L.KeyEnd);
      check ("readKey -> readLine key", revKey = AheadKeyToLine.L.KeyEvent (ch #";"));
      check ("readKey -> readLine line", revLine = AheadKeyToLine.L.Line "bar");
      check ("cut escape line", cutLine = AheadCutEsc.L.Line "foo");
      check ("cut escape arrow", cutKey = AheadCutEsc.L.KeyEvent (Key.Named (Key.Right, Key.none)))
    end

  fun probeRepliesAndKitty () =
    let
      val () = ProbeSkip.L.keepRaw := true
      val k1 = ProbeSkip.key ""
      val () = ProbeSkip.Device.written := ""
      val k2 = ProbeSkip.key ""
    in
      check ("probe replies skipped", k1 = ProbeSkip.L.KeyEvent (ch #";"));
      check ("probe updated kitty and policy",
             #kitty (ProbeSkip.L.terminal ()) andalso #policy (ProbeSkip.L.terminal ()) = SOME Grapheme.ByCluster);
      check ("next readKey gets n", k2 = ProbeSkip.L.KeyEvent (ch #"n"));
      check ("kitty enabled and disabled before quiet",
             has (!ProbeSkip.Device.written, "\027[>1u") andalso String.isSuffix "\027[<u" (!ProbeSkip.Device.written));
      check ("quiet mode kept with keepRaw", !ProbeSkip.Device.mode = ProbeSkip.Quiet)
    end

  fun controlAndCleanup () =
    let
      val () = Controls.L.keepRaw := true
      val r1 = Controls.key ""
      val m1 = !Controls.Device.mode
      val r2 = Controls.key ""
      val m2 = !Controls.Device.mode
      val r3 = Controls.key ""
      val m3 = !Controls.Device.mode
      val () = EmptyEof.L.keepRaw := true
      val rEof = EmptyEof.key ""
      val mEof = !EmptyEof.Device.mode
      val () = KeepRawDev.L.keepRaw := true
      val rk1 = KeepRawDev.key ""
      val mk1 = !KeepRawDev.Device.mode
      val rk2 = KeepRawDev.key ""
      val mk2 = !KeepRawDev.Device.mode
      val raised = (ignore (FailDev.key ""); false) handle Fail "read-error" => true
    in
      check ("Ctrl-C returns KeyInterrupted", r1 = Controls.L.KeyInterrupted andalso m1 = Controls.Cooked);
      check ("key after Ctrl-C kept in ahead", r2 = Controls.L.KeyEvent (ch #"x") andalso m2 = Controls.Quiet);
      check ("Ctrl-D returns KeyEnd and leaves", r3 = Controls.L.KeyEnd andalso m3 = Controls.Cooked);
      check ("EOF returns KeyEnd and leaves even with keepRaw", rEof = EmptyEof.L.KeyEnd andalso mEof = EmptyEof.Cooked);
      check ("keepRaw keeps quiet on normal key", rk1 = KeepRawDev.L.KeyEvent (ch #";") andalso mk1 = KeepRawDev.Quiet);
      check ("keepRaw leaves on Ctrl-C", rk2 = KeepRawDev.L.KeyInterrupted andalso mk2 = KeepRawDev.Cooked);
      check ("exception leaves terminal cooked", raised andalso !FailDev.Device.mode = FailDev.Cooked
                                                 andalso !FailDev.Device.leaves = 1)
    end

  fun basicFallback () =
    let
      val results =
        withStdIn (";rest\n\r\n\n\195\169\n", fn () =>
          List.tabulate (5, fn _ =>
            BasicFlagDev.L.readKey {prompt = "", promptStyle = Style.parameters "1",
                                    basic = true, escapeTimeout = BasicFlagDev.timeout}))
      val unavail =
        withStdIn ("a\n", fn () =>
          [UnavailDev.key "", UnavailDev.key ""])
    in
      check ("basic=true decodes char, CRLF, LF, UTF-8, EOF",
             results = [BasicFlagDev.L.KeyEvent (ch #";"),
                        BasicFlagDev.L.KeyEvent (Key.Named (Key.Enter, Key.none)),
                        BasicFlagDev.L.KeyEvent (Key.Named (Key.Enter, Key.none)),
                        BasicFlagDev.L.KeyEvent (Key.Char (0xE9, Key.none)),
                        BasicFlagDev.L.KeyEnd]);
      check ("basic=true never enters raw mode", !BasicFlagDev.Device.enters = 0);
      check ("unavailable device falls back to basic mode",
             unavail = [UnavailDev.L.KeyEvent (ch #"a"), UnavailDev.L.KeyEnd]
             andalso !UnavailDev.Device.enters = 0)
    end

  val interactive =
    Test.describe "interactive"
      [Test.it "single-keys" singleKeys,
       Test.it "escape-timeout" escapeTimeout,
       Test.it "prompt-styling" promptStyling,
       Test.it "typeahead-sharing" typeaheadSharing,
       Test.it "probe-replies-and-kitty" probeRepliesAndKitty,
       Test.it "control-and-cleanup" controlAndCleanup]

  val tests =
    Test.describe "terminal/readkey"
      (Test.it "basic-fallback" basicFallback
       :: (if Singles.L.basic Singles.L.defaults then
             [Test.pending "the basic mode (TERM)" interactive]
           else [interactive]))
end

structure ReadKeyMain = Main (struct val name = "terminal/readkey" val tests = ReadKeyTest.tests end)
val () = ReadKeyMain.main ()
