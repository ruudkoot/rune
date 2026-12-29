(* libraries: test/unit unicode *)
(* TerminalSession: partial-line markers (PROMPT_SP), quiet hold/release,
   shellLike exception safety, terminal width fallback, OSC 133 marks, and
   TextIO.stdIn wrapping over a scripted device. *)
functor MockSessionDevice (val avail : bool) =
struct
  datatype mode = Cooked | Raw | Quiet
  structure Device =
  struct
    val mode = ref Cooked
    val cols = ref 80
    val rows = ref 24
    val quiets = ref 0
    val leaves = ref 0
    val failQuiet = ref false
    val failLeave = ref false
    val written = ref ""
    fun available () = avail
    fun size () = {columns = !cols, rows = !rows}
    fun resizes () = 0
    fun enter _ = mode := Raw
    fun quiet () =
      if !failQuiet then raise OS.SysErr ("quiet", NONE)
      else (quiets := !quiets + 1; mode := Quiet)
    fun leave () =
      if !failLeave then raise OS.SysErr ("leave", NONE)
      else (leaves := !leaves + 1; mode := Cooked)
    fun read _ = NONE
    fun write s = written := !written ^ s
    fun clearScreen () = write "\027[2J\027[H"
    fun policy () = Grapheme.ByCluster
  end
  structure S = TerminalSessionFn (structure Device = Device)
end

structure SessionTest =
struct
  val check = Expect.that

  structure FreshDev = MockSessionDevice (val avail = true)
  structure HoldDev = MockSessionDevice (val avail = true)
  structure ErrDev = MockSessionDevice (val avail = true)
  structure WidthDev = MockSessionDevice (val avail = true)
  structure MarkDev = MockSessionDevice (val avail = true)
  structure MarkUnavail = MockSessionDevice (val avail = false)
  structure WrapDev = MockSessionDevice (val avail = true)

  fun freshLineTests () =
    let
      val () = FreshDev.Device.cols := 10
      val s = FreshDev.S.create {editing = true}
      val () = FreshDev.S.freshLine (s, "%")
      val w0 = !FreshDev.Device.written
      val () = FreshDev.S.noteRunning s
      val () = FreshDev.S.freshLine (s, "%")
      val w1 = !FreshDev.Device.written
      val () = FreshDev.Device.written := ""
      val () = FreshDev.S.freshLine (s, "%")
      val w2 = !FreshDev.Device.written
      val () = FreshDev.Device.cols := 4
      val () = FreshDev.S.noteRunning s
      val () = FreshDev.S.freshLine (s, "\027[7m%\027[0m")
      val w3 = !FreshDev.Device.written
      val () = FreshDev.Device.written := ""
      val () = FreshDev.Device.cols := 0
      val () = FreshDev.S.noteRunning s
      val () = FreshDev.S.freshLine (s, "%")
      val w4 = !FreshDev.Device.written
      val sPlain = FreshDev.S.create {editing = false}
      val () = FreshDev.Device.written := ""
      val () = FreshDev.S.noteRunning sPlain
      val () = FreshDev.S.freshLine (sPlain, "%")
      val w5 = !FreshDev.Device.written
    in
      check ("fresh session writes nothing", w0 = "");
      check ("PROMPT_SP pads to columns - 1", w1 = "%         \r\027[K");
      check ("freshLine is idempotent until noteRunning", w2 = "");
      check ("styled marker uses updated columns", w3 = "\027[7m%\027[0m   \r\027[K");
      check ("zero columns clamps padding to zero", w4 = "%\r\027[K");
      check ("non-editing session writes nothing", w5 = "")
    end

  fun holdReleaseShellLike () =
    let
      val s = HoldDev.S.create {editing = true}
      val initHold = HoldDev.S.holding s
      val () = HoldDev.S.hold s
      val () = HoldDev.S.hold s
      val afterHold = (HoldDev.S.holding s, !HoldDev.Device.mode, !HoldDev.Device.quiets)
      val insideMode = ref HoldDev.Quiet
      val insideHold = ref true
      val v = HoldDev.S.shellLike (s, fn () => (insideMode := !HoldDev.Device.mode; insideHold := HoldDev.S.holding s; 42))
      val afterOk = (HoldDev.S.holding s, !HoldDev.Device.mode)
      val exnCaught =
        (HoldDev.S.shellLike (s, fn () => raise Fail "boom"); false)
        handle Fail "boom" => true
      val afterExn = (HoldDev.S.holding s, !HoldDev.Device.mode)
      val () = HoldDev.S.release s
      val () = HoldDev.S.release s
      val afterRelease = (HoldDev.S.holding s, !HoldDev.Device.mode, !HoldDev.Device.leaves)
      val quietsBefore = !HoldDev.Device.quiets
      val leavesBefore = !HoldDev.Device.leaves
      val v2 = HoldDev.S.shellLike (s, fn () => 7)
      val sPlain = HoldDev.S.create {editing = false}
      val () = HoldDev.S.hold sPlain
    in
      check ("initially not holding", not initHold);
      check ("hold enters quiet once", afterHold = (true, HoldDev.Quiet, 1));
      check ("shellLike releases during body", !insideMode = HoldDev.Cooked andalso not (!insideHold) andalso v = 42);
      check ("shellLike re-holds after return", afterOk = (true, HoldDev.Quiet));
      check ("shellLike re-holds after exception", exnCaught andalso afterExn = (true, HoldDev.Quiet));
      check ("release leaves once", afterRelease = (false, HoldDev.Cooked, 3));
      check ("shellLike when not holding is direct", v2 = 7 andalso !HoldDev.Device.quiets = quietsBefore
                                                     andalso !HoldDev.Device.leaves = leavesBefore);
      check ("hold on non-editing is no-op", not (HoldDev.S.holding sPlain))
    end

  fun noteHoldingAndSysErr () =
    let
      val s = ErrDev.S.create {editing = true}
      val () = ErrDev.S.noteHolding (s, true)
      val noted = (ErrDev.S.holding s, !ErrDev.Device.quiets)
      val () = ErrDev.Device.failLeave := true
      val () = ErrDev.S.release s
      val afterFailLeave = ErrDev.S.holding s
      val () = ErrDev.Device.failLeave := false
      val () = ErrDev.Device.failQuiet := true
      val () = ErrDev.S.hold s
      val afterFailQuiet = ErrDev.S.holding s
    in
      check ("noteHolding records state without calling quiet", noted = (true, 0));
      check ("release clears holding on SysErr", not afterFailLeave);
      check ("hold ignores SysErr and stays false", not afterFailQuiet)
    end

  fun widthTests () =
    let
      val sEdit = WidthDev.S.create {editing = true}
      val sBasic = WidthDev.S.create {editing = false}
      val () = WidthDev.Device.cols := 120
      val w120 = WidthDev.S.width (sEdit, 72)
      val () = WidthDev.Device.cols := 1
      val w1 = WidthDev.S.width (sEdit, 72)
      val () = WidthDev.Device.cols := 0
      val w0 = WidthDev.S.width (sEdit, 72)
    in
      check ("editing uses Device.size columns", w120 = 120);
      check ("editing width <= 1 falls back to 80", w1 = 80 andalso w0 = 80);
      check ("non-editing uses fallback clamped to >= 1",
             WidthDev.S.width (sBasic, 72) = 72
             andalso WidthDev.S.width (sBasic, 0) = 1
             andalso WidthDev.S.width (sBasic, ~5) = 1)
    end

  fun markTests () =
    let
      fun env name = case OS.Process.getEnv name of SOME v => v | NONE => ""
      val program = env "TERM_PROGRAM"
      val expectAuto =
        env "TERM" <> "dumb" andalso env "INSIDE_EMACS" = ""
        andalso (env "WT_SESSION" <> ""
                 orelse program = "vscode"
                 orelse program = "WezTerm"
                 orelse program = "iTerm.app"
                 orelse program = "ghostty"
                 orelse env "TERM" = "xterm-kitty")
      val sBasic = MarkDev.S.create {editing = false}
      val sUnavail = MarkUnavail.S.create {editing = true}
      val s = MarkDev.S.create {editing = true}
      val autoMarking = MarkDev.S.marking s
      val () = MarkDev.S.setMarking (s, true)
      val () = MarkDev.S.mark (s, "A")
      val () = MarkDev.S.mark (s, "C")
      val () = MarkDev.S.mark (s, "D;0")
      val wOn = !MarkDev.Device.written
      val () = MarkDev.Device.written := ""
      val () = MarkDev.S.setMarking (s, true)
      val () = MarkDev.S.mark (s, "A\027\\injected\007\156")
      val wSanitized = !MarkDev.Device.written
      val () = MarkDev.Device.written := ""
      val () = MarkDev.S.setMarking (s, false)
      val () = MarkDev.S.mark (s, "D;1")
      val wOff = !MarkDev.Device.written
    in
      check ("non-editing disables marking", not (MarkDev.S.editing sBasic) andalso not (MarkDev.S.marking sBasic));
      check ("unavailable device disables marking", not (MarkUnavail.S.marking sUnavail));
      check ("auto-detection matches terminal environment", autoMarking = expectAuto);
      check ("OSC 133 marks formatted accurately", wOn = "\027]133;A\027\\\027]133;C\027\\\027]133;D;0\027\\");
      check ("OSC 133 strips control bytes to block escape injection", wSanitized = "\027]133;A\\injected\027\\");
      check ("disabled marking writes nothing", not (MarkDev.S.marking s) andalso wOff = "")
    end

  fun wrapStdInTest () =
    let
      val s = WrapDev.S.create {editing = true}
      val saved = TextIO.getInstream TextIO.stdIn
      val chunks = ref ["hi\n"]
      val readModes : WrapDev.mode list ref = ref []
      val reader =
        TextPrimIO.RD {
          name = "mock-stdin", chunkSize = 64,
          readVec = SOME (fn _ =>
            (readModes := !readModes @ [!WrapDev.Device.mode];
             case !chunks of [] => "" | c :: rest => (chunks := rest; c))),
          readArr = NONE, readVecNB = NONE, readArrNB = NONE,
          block = NONE, canInput = NONE, avail = fn () => NONE,
          getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
          close = fn () => (), ioDesc = NONE}
      fun restore () = TextIO.setInstream (TextIO.stdIn, saved)
      val (line1, line2, modeAfter) =
        (TextIO.setInstream (TextIO.stdIn, TextIO.StreamIO.mkInstream (reader, "ahead\n"));
         WrapDev.S.hold s;
         WrapDev.S.wrapStdIn s;
         let
           val l1 = TextIO.inputLine TextIO.stdIn
           val l2 = TextIO.inputLine TextIO.stdIn
           val m = !WrapDev.Device.mode
         in
           restore ();
           (l1, l2, m)
         end)
        handle e => (restore (); raise e)
    in
      check ("buffered read-ahead preserved", line1 = SOME "ahead\n");
      check ("underlying reader called", line2 = SOME "hi\n");
      check ("reader ran in cooked mode", !readModes = [WrapDev.Cooked]);
      check ("terminal re-held quiet after read", modeAfter = WrapDev.Quiet andalso WrapDev.S.holding s)
    end

  val tests =
    Test.describe "terminal/session"
      [Test.it "fresh-line" freshLineTests,
       Test.it "hold-release-shell-like" holdReleaseShellLike,
       Test.it "note-holding-and-syserr" noteHoldingAndSysErr,
       Test.it "width" widthTests,
       Test.it "osc133-marks" markTests,
       Test.it "wrap-stdin" wrapStdInTest]
end

structure SessionMain = Main (struct val name = "terminal/session" val tests = SessionTest.tests end)
val () = SessionMain.main ()
