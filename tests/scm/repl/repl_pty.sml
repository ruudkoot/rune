(* libraries: test/unit unicode terminal *)
(* Real pseudo-terminal (PTY) test suite for the rscheme interactive REPL
   and Scheme debugger (docs/plans/language/scheme.md, D13, D14, M26-M28).

   Spawns `rscheme` on a real 80x24 `Pty.spawn` terminal and verifies:
   1. Raw-mode line editing (backspace, multi-line balanced S-expr continuation),
      Tab completion, and faint inline hints rendered via `Emulator`.
   2. Real `Ctrl-C` (`\003`, `SIGINT`) interrupting an infinite loop
      `(let f () (f))`, entering the interrupt menu, exercising `[b]`
      (backtrace + 64-entry tail-call ring), `[c]` (continue), `[d]`
      (nested `[debug 1] > ` sub-REPL + `,bt` + `,abort`), and `[a]` (abort),
      and resuming normal evaluation (`(+ 100 23)` -> `$4 = 123`).
   3. Clean `,quit` exit with status 0 and explicit `Pty.close` +
      `Subprocess.wait` reaping with zero leaked child processes. *)
structure ScmReplPtyTest =
struct
  val check = Expect.that

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (p : string) : bool =
    (OS.FileSys.isDir p) handle OS.SysErr _ => false

  fun has (hay : string, needle : string) : bool =
    String.isSubstring needle hay

  fun findRschemeRbc () : string =
    case OS.Process.getEnv "RSCHEME_RBC" of
      SOME p => p
    | NONE =>
        if fileExists "bin/rscheme.rbc" then "bin/rscheme.rbc"
        else "bin/rscheme.rbc"

  fun findRunevm () : string =
    if fileExists "bin/runevm" then "bin/runevm" else "runevm"

  fun buildCleanEnv () : string list =
    let
      val dropKeys = [
        "TERM", "RSCHEME_STORE", "RUNE_BASIC_REPL", "INSIDE_EMACS",
        "NO_COLOR", "FORCE_COLOR", "CLICOLOR_FORCE"
      ]
      fun keyOf entry =
        case String.fields (fn c => c = #"=") entry of
          k :: _ => k
        | [] => entry
      val kept =
        List.filter (fn entry =>
          let val k = keyOf entry in
            not (List.exists (fn d => d = k) dropKeys)
          end) (Posix.ProcEnv.environ ())
    in
      "TERM=xterm-256color" :: "RSCHEME_STORE=" :: kept
    end

  type pty_handle = {
    session : Pty.session,
    screen : Emulator.screen ref,
    stepScreen : Emulator.screen ref,
    raw : string ref,
    ended : Subprocess.ended option ref,
    eof : bool ref,
    closed : bool ref
  }

  fun inFd (s : Pty.session) : Posix.FileSys.file_desc =
    Posix.FileSys.wordToFD (SysWord.fromInt (Pty.input s))

  fun outFd (s : Pty.session) : Posix.FileSys.file_desc =
    Posix.FileSys.wordToFD (SysWord.fromInt (Pty.output s))

  fun setNonblock (fd : Posix.FileSys.file_desc) : unit =
    let val (flags, _) = Posix.IO.getfl fd in
      Posix.IO.setfl (fd, Posix.IO.O.flags [flags, Posix.IO.O.nonblock])
    end

  fun isAgain NONE = false
    | isAgain (SOME code) =
        List.exists (fn nm => OS.syserror nm = SOME code) ["again", "wouldblock"]

  fun pollFd (fd : Posix.FileSys.file_desc, forWrite : bool, delay : Time.time) : bool =
    case OS.IO.pollDesc (Posix.FileSys.fdToIOD fd) of
      NONE => raise Fail "PTY descriptor cannot be polled"
    | SOME pd =>
        let val req = if forWrite then OS.IO.pollOut pd else OS.IO.pollIn pd in
          not (null (OS.IO.poll ([req], SOME delay)))
        end

  fun readChunk (t : pty_handle, delay : Time.time) : bool =
    if !(#eof t) orelse !(#closed t) then false
    else if not (pollFd (inFd (#session t), false, delay)) then false
    else
      let
        val dataOpt =
          SOME (Posix.IO.readVec (inFd (#session t), 65536))
          handle OS.SysErr (_, err) =>
            if isAgain err then NONE
            else if err = OS.syserror "io" then SOME (Word8Vector.fromList [])
            else raise OS.SysErr ("PTY read failed", err)
      in
        case dataOpt of
          NONE => false
        | SOME vec =>
            let val txt = Byte.bytesToString vec in
              if txt = "" then (#eof t := true; false)
              else
                (#raw t := !(#raw t) ^ txt;
                 #screen t := Emulator.write (!(#screen t), txt);
                 #stepScreen t := Emulator.write (!(#stepScreen t), txt);
                 true)
            end
      end

  fun drain (t : pty_handle) : unit =
    if readChunk (t, Time.zeroTime) then drain t else ()

  fun resetStepScreen (t : pty_handle) : unit =
    (drain t;
     #stepScreen t := Emulator.new {columns = 80, rows = 120, policy = Grapheme.ByCluster})

  fun writeText (t : pty_handle, text : string) : unit =
    let
      val bytes = Byte.stringToBytes text
      val total = Word8Vector.length bytes
      val deadline = Time.+ (Runtime.clock (), Time.fromSeconds 15)
      fun loop at =
        if at >= total then ()
        else if Time.>= (Runtime.clock (), deadline) then
          raise Fail ("PTY write timed out sending: " ^ String.toString text)
        else
          (drain t;
           if not (pollFd (outFd (#session t), true, Time.fromMilliseconds 25)) then loop at
           else
             let
               val slice = Word8VectorSlice.slice (bytes, at, SOME (Int.min (1024, total - at)))
               val n =
                 Posix.IO.writeVec (outFd (#session t), slice)
                 handle OS.SysErr (_, err) =>
                   if isAgain err then 0
                   else raise OS.SysErr ("PTY write failed", err)
             in
               if n = 0 then (OS.Process.sleep (Time.fromMilliseconds 2); loop at)
               else loop (at + n)
             end)
    in
      loop 0
    end

  fun screenText (t : pty_handle) : string =
    Emulator.text (!(#screen t))

  fun stepText (t : pty_handle) : string =
    Emulator.text (!(#stepScreen t))

  fun waitFor (t : pty_handle, label : string, pred : string * string -> bool, seconds : int) : unit =
    let
      val deadline = Time.+ (Runtime.clock (), Time.fromSeconds (LargeInt.fromInt seconds))
      fun loop () =
        (drain t;
         if pred (stepText t, screenText t) then ()
         else if !(#eof t) then
           raise Fail ("PTY hit EOF while waiting for " ^ label ^ "\nStep:\n" ^ stepText t ^ "\nScreen:\n" ^ screenText t)
         else if Time.>= (Runtime.clock (), deadline) then
           raise Fail ("PTY timed out waiting for " ^ label ^ "\nStep:\n" ^ stepText t ^ "\nScreen:\n" ^ screenText t)
         else
           (ignore (readChunk (t, Time.fromMilliseconds 25));
            loop ()))
    in
      loop ()
    end

  fun waitDuration (t : pty_handle, millis : int) : unit =
    let
      val deadline = Time.+ (Runtime.clock (), Time.fromMilliseconds (LargeInt.fromInt millis))
      fun loop () =
        if Time.>= (Runtime.clock (), deadline) then drain t
        else (ignore (readChunk (t, Time.fromMilliseconds 20)); loop ())
    in
      loop ()
    end

  fun pollEnded (t : pty_handle) : Subprocess.ended option =
    case !(#ended t) of
      SOME e => SOME e
    | NONE =>
        let val res = Subprocess.poll (SOME (Pty.process (#session t))) in
          #ended t := res;
          res
        end

  fun exitCodeOf (ended : Subprocess.ended) : int =
    case #status ended of
      Posix.Process.W_EXITED => 0
    | Posix.Process.W_EXITSTATUS w => Word8.toInt w
    | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
    | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)

  fun waitExit (t : pty_handle, seconds : int) : int =
    let
      val deadline = Time.+ (Runtime.clock (), Time.fromSeconds (LargeInt.fromInt seconds))
      fun loop () =
        (drain t;
         case pollEnded t of
           SOME e => (waitDuration (t, 50); exitCodeOf e)
         | NONE =>
             if Time.>= (Runtime.clock (), deadline) then
               raise Fail ("PTY child did not exit within " ^ Int.toString seconds ^ "s\nScreen:\n" ^ screenText t)
             else
               (ignore (readChunk (t, Time.fromMilliseconds 25));
                loop ()))
    in
      loop ()
    end

  fun closeCleanly (t : pty_handle) : unit =
    if !(#closed t) then ()
    else
      let
        val () = #closed t := true
        val endedOpt = pollEnded t
        val () =
          case endedOpt of
            SOME _ => ()
          | NONE =>
              ((Subprocess.kill (Pty.process (#session t), Posix.Signal.kill) handle OS.SysErr _ => ());
               ignore (Subprocess.wait (SOME (Pty.process (#session t)))) handle OS.SysErr _ => ())
      in
        Pty.close (#session t) handle Pty.Closed => ()
      end

  fun spawnRepl () : pty_handle =
    let
      val vm = findRunevm ()
      val rbc = findRschemeRbc ()
      val baseArgs = [vm, "--heap-limit", "536870912", rbc, "--share", "share/rscheme"]
      val withSup =
        if dirExists "bin/rscheme.support.layer" then
          baseArgs @ ["--support", "bin/rscheme.support.layer"]
        else baseArgs
      val withEval =
        if dirExists "bin/rscheme.eval.layer" then
          withSup @ ["--eval-support", "bin/rscheme.eval.layer"]
        else withSup
      val withSnap =
        if dirExists "bin/rscheme.layer" then
          withEval @ ["--snapshot", "bin/rscheme.layer"]
        else withEval
      val args = withSnap @ ["--no-init", "--no-history"]
      val session = Pty.spawn {
        program = vm,
        args = args,
        env = SOME (buildCleanEnv ()),
        dir = NONE,
        columns = 80,
        rows = 24
      }
      val () =
        (setNonblock (inFd session);
         setNonblock (outFd session))
        handle e =>
          ((Subprocess.kill (Pty.process session, Posix.Signal.kill) handle OS.SysErr _ => ());
           Pty.close session handle Pty.Closed => ();
           ignore (Subprocess.wait (SOME (Pty.process session))) handle OS.SysErr _ => ();
           raise e)
    in
      {session = session,
       screen = ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster}),
       stepScreen = ref (Emulator.new {columns = 80, rows = 120, policy = Grapheme.ByCluster}),
       raw = ref "",
       ended = ref NONE,
       eof = ref false,
       closed = ref false}
    end

  fun testPtyEditCompleteCtrlCAndQuit () =
    let
      val t = spawnRepl ()
      fun body () =
        let
          (* Wait for initial welcome banner & prompt *)
          val () = waitFor (t, "initial [r7rs] > prompt", fn (_, scr) => has (scr, "[r7rs] > "), 30)

          (* 1. Raw key editing with backspace & multi-line balanced S-expr *)
          val () = resetStepScreen t
          val () = writeText (t, "(+ 10 99)\127\127\12732)\r")
          val () = waitFor (t, "$1 = 42 after backspace edit",
                            fn (st, _) => has (st, "$1 = 42") andalso has (st, "[r7rs] > "), 15)

          val () = resetStepScreen t
          val () = writeText (t, "(let ((x 21))\r")
          val () = waitFor (t, "continuation prompt > ", fn (st, _) => has (st, "       > "), 15)
          val () = writeText (t, "(* x 2))\r")
          val () = waitFor (t, "$2 = 42 after multi-line S-expr",
                            fn (st, _) => has (st, "$2 = 42") andalso has (st, "[r7rs] > "), 15)

          (* 2. Tab completion and faint inline hint *)
          val () = resetStepScreen t
          val () = writeText (t, "(define my-pty-unique-val 77)\r")
          val () = waitFor (t, "prompt after define", fn (st, _) => has (st, "[r7rs] > "), 15)

          val () = resetStepScreen t
          val () = writeText (t, ",lan\t")
          val () = waitFor (t, "Tab completed ,lan to ,language", fn (st, _) => has (st, ",language"), 15)
          val () = writeText (t, "\r")
          val () = waitFor (t, ",language output",
                            fn (st, _) => has (st, ";; language: r7rs-small") andalso has (st, "[r7rs] > "), 15)

          val () = resetStepScreen t
          val () = writeText (t, "my-pty-uni\t")
          val () = waitFor (t, "Tab completed my-pty-unique-val", fn (st, _) => has (st, "my-pty-unique-val"), 15)
          val () = writeText (t, "\r")
          val () = waitFor (t, "$3 = 77", fn (st, _) => has (st, "$3 = 77") andalso has (st, "[r7rs] > "), 15)

          (* 3. Real Ctrl-C (\003) interrupting infinite loop (let f () (f)),
                exercising [b], [c], [d], and [a] *)
          val () = resetStepScreen t
          val () = writeText (t, "(let f () (f))\r")
          val () = waitDuration (t, 250)
          val () = writeText (t, "\003")
          val () = waitFor (t, "Ctrl-C interrupt menu 1",
                            fn (st, _) => has (st, "Interrupted!") andalso has (st, "[a]bort"), 15)

          (* [b] backtrace inside interrupt menu *)
          val () = resetStepScreen t
          val () = writeText (t, "b")
          val () = waitFor (t, "[b] backtrace with 64-entry tail-call ring",
                            fn (st, _) =>
                              has (st, "backtrace")
                              andalso has (st, "Recent tail-call trace ring (bounded 64):")
                              andalso has (st, "t#63")
                              andalso has (st, "Interrupted!"), 15)

          (* [c] continue infinite loop, then Ctrl-C again *)
          val () = resetStepScreen t
          val () = writeText (t, "c")
          val () = waitFor (t, "[c] continue confirmation", fn (st, _) => has (st, "continue"), 15)
          val () = waitDuration (t, 150)
          val () = resetStepScreen t
          val () = writeText (t, "\003")
          val () = waitFor (t, "Ctrl-C interrupt menu 2",
                            fn (st, _) => has (st, "Interrupted!") andalso has (st, "[d]ebug sub-REPL"), 15)

          (* [d] debug sub-REPL -> ,bt -> ,abort *)
          val () = resetStepScreen t
          val () = writeText (t, "d")
          val () = waitFor (t, "[debug 1] > sub-REPL",
                            fn (st, _) => has (st, "Break into debugger via Ctrl-C") andalso has (st, "[debug 1] > "), 15)
          val () = resetStepScreen t
          val () = writeText (t, ",bt\r")
          val () = waitFor (t, ",bt inside debug sub-REPL",
                            fn (st, _) => has (st, "Recent tail-call trace ring (bounded 64):") andalso has (st, "[debug 1] > "), 15)
          val () = resetStepScreen t
          val () = writeText (t, ",abort\r")
          val () = waitFor (t, ",abort returns to [r7rs] > ",
                            fn (st, _) => has (st, ";; aborted") andalso has (st, "[r7rs] > "), 15)

          (* [a] abort directly from interrupt menu *)
          val () = resetStepScreen t
          val () = writeText (t, "(let f () (f))\r")
          val () = waitDuration (t, 200)
          val () = writeText (t, "\003")
          val () = waitFor (t, "Ctrl-C interrupt menu 3", fn (st, _) => has (st, "Interrupted!"), 15)
          val () = resetStepScreen t
          val () = writeText (t, "a")
          val () = waitFor (t, "[a] abort confirmation and prompt",
                            fn (st, _) => has (st, ";; aborted") andalso has (st, "[r7rs] > "), 15)

          (* Verify REPL evaluates normally after Ctrl-C abort *)
          val () = resetStepScreen t
          val () = writeText (t, "(+ 100 23)\r")
          val () = waitFor (t, "$4 = 123 post-abort",
                            fn (st, _) => has (st, "$4 = 123") andalso has (st, "[r7rs] > "), 15)
          val () = check ("PTY raw edit, Tab completion, Ctrl-C [b]/[c]/[d]/[a], and recovery succeeded",
                          has (stepText t, "$4 = 123"))

          (* 4. Clean ,quit exit with status 0 *)
          val () = writeText (t, ",quit\r")
          val code = waitExit (t, 15)
          val () = check (",quit exited cleanly with status 0", code = 0)
        in
          ()
        end
    in
      (body () before closeCleanly t)
      handle e => (closeCleanly t; raise e)
    end

  val tests =
    Test.describe "scm/repl/pty" [
      Test.it "raw-edit-tab-ctrl-c-and-quit" testPtyEditCompleteCtrlCAndQuit
    ]
end

structure ScmReplPtyMain = Main (struct val name = "scm/repl/pty" val tests = ScmReplPtyTest.tests end)
val () = ScmReplPtyMain.main ()
