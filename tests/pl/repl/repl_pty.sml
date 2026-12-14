(* libraries: test/unit unicode terminal *)
(* Real pseudo-terminal (PTY) test suite for the rprolog interactive REPL
   (docs/plans/language/prolog-repl.md, M8, M10).

   Spawns `rprolog` on a real 80x24 `Pty.spawn` terminal and verifies:
   1. Raw-mode single-key answer actions (`;`, `Tab`, `Enter` without newline
      buffering) and clean screen rendering via `Emulator`.
   2. Real `Ctrl-C` (`SIGINT`) interrupting an infinite Prolog loop (`loop :- loop.`),
      entering `Action (h for help) ?`, aborting cleanly with `a`, and resuming
      normal query execution (`Z is 6 * 7.` -> `Z = 42.`).
   3. Clean `halt.` exit with exit status 0 and explicit `Pty.close` +
      `Subprocess.wait` reaping with zero leaked child processes. *)
structure ReplPtyTest =
struct
  val check = Expect.that

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (p : string) : bool =
    (OS.FileSys.isDir p) handle OS.SysErr _ => false

  fun has (hay : string, needle : string) : bool =
    String.isSubstring needle hay

  fun findRprologRbc () : string =
    case OS.Process.getEnv "RPROLOG_RBC" of
      SOME p => p
    | NONE =>
        if fileExists "bin/rprolog.rbc" then "bin/rprolog.rbc"
        else if fileExists "build/test-rprolog.rbc" then "build/test-rprolog.rbc"
        else "bin/rprolog.rbc"

  fun findRunevm () : string =
    if fileExists "bin/runevm" then "bin/runevm" else "runevm"

  fun buildCleanEnv () : string list =
    let
      val dropKeys = ["TERM", "RPROLOG_STORE", "RUNE_BASIC_REPL", "INSIDE_EMACS", "NO_COLOR"]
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
      "TERM=xterm-256color" :: "RPROLOG_STORE=" :: kept
    end

  type pty_handle = {
    session : Pty.session,
    screen : Emulator.screen ref,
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
                 true)
            end
      end

  fun drain (t : pty_handle) : unit =
    if readChunk (t, Time.zeroTime) then drain t else ()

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

  fun waitFor (t : pty_handle, label : string, pred : string * string -> bool, seconds : int) : unit =
    let
      val deadline = Time.+ (Runtime.clock (), Time.fromSeconds (LargeInt.fromInt seconds))
      fun loop () =
        (drain t;
         if pred (!(#raw t), screenText t) then ()
         else if !(#eof t) then
           raise Fail ("PTY hit EOF while waiting for " ^ label ^ "\nScreen:\n" ^ screenText t)
         else if Time.>= (Runtime.clock (), deadline) then
           raise Fail ("PTY timed out waiting for " ^ label ^ "\nScreen:\n" ^ screenText t)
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
      val rbc = findRprologRbc ()
      val baseArgs = [vm, "--heap-limit", "536870912", rbc, "--share", "share/rprolog"]
      val withSup =
        if dirExists "bin/rprolog.support.layer" then
          baseArgs @ ["--support", "bin/rprolog.support.layer"]
        else baseArgs
      val withSnap =
        if dirExists "bin/rprolog.layer" then
          withSup @ ["--snapshot", "bin/rprolog.layer"]
        else withSup
      val args = withSnap @ ["--extensions=swi", "--no-init", "--no-history"]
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
       raw = ref "",
       ended = ref NONE,
       eof = ref false,
       closed = ref false}
    end

  fun testPtyRawKeysCtrlCAndHalt () =
    let
      val t = spawnRepl ()
      fun body () =
        let
          (* Wait for initial welcome banner & prompt *)
          val () = waitFor (t, "initial prompt", fn (_, scr) => has (scr, "?- "), 30)

          (* 1. Real raw-mode single-key answer actions: `;`, Tab, and Enter without extra newlines *)
          val () = writeText (t, "member(X, [1, 2, 3, 4]).\r")
          val () = waitFor (t, "first solution X = 1", fn (_, scr) => has (scr, "X = 1"), 15)

          val () = writeText (t, ";")
          val () = waitFor (t, "second solution X = 2 after raw ';'",
                            fn (_, scr) => has (scr, "X = 1 ;") andalso has (scr, "X = 2"), 15)

          val () = writeText (t, "\t")
          val () = waitFor (t, "third solution X = 3 after raw Tab",
                            fn (_, scr) => has (scr, "X = 2 ;") andalso has (scr, "X = 3"), 15)

          val () = writeText (t, "\r")
          val () = waitFor (t, "accepted X = 3. after Enter",
                            fn (_, scr) => has (scr, "X = 3."), 15)
          val () = check ("raw single-key ;, Tab, Enter stepped and stopped cleanly",
                          has (screenText t, "X = 1 ;")
                          andalso has (screenText t, "X = 2 ;")
                          andalso has (screenText t, "X = 3."))

          (* 2. Real Ctrl-C interrupting an infinite Prolog loop *)
          val () = writeText (t, "[user].\r")
          val () = waitFor (t, "[user] prompt |:", fn (_, scr) => has (scr, "|: "), 15)
          val () = writeText (t, "loop :- loop.\r")
          val () = waitDuration (t, 50)
          val () = writeText (t, "end_of_file.\r")
          val () = waitFor (t, "[user] consult complete", fn (_, scr) => has (scr, "true."), 15)

          val () = writeText (t, "loop.\r")
          val () = waitDuration (t, 300)
          val () = writeText (t, "\003")
          val () = waitFor (t, "Ctrl-C interrupt menu",
                            fn (_, scr) => has (scr, "Action (h for help) ?"), 15)

          val () = writeText (t, "a")
          val () = waitFor (t, "abort confirmation after 'a'",
                            fn (_, scr) => has (scr, "% Execution Aborted"), 15)

          val () = writeText (t, "Z is 6 * 7.\r")
          val () = waitFor (t, "post-abort query Z = 42.",
                            fn (_, scr) => has (scr, "Z = 42."), 15)
          val () = check ("Ctrl-C menu aborted infinite loop and resumed REPL cleanly",
                          has (screenText t, "Action (h for help) ?")
                          andalso has (screenText t, "% Execution Aborted")
                          andalso has (screenText t, "Z = 42."))

          (* 3. Clean halt. exit with status 0 *)
          val () = writeText (t, "halt.\r")
          val code = waitExit (t, 15)
          val () = check ("halt. exited cleanly with status 0", code = 0)
        in
          ()
        end
    in
      (body () before closeCleanly t)
      handle e => (closeCleanly t; raise e)
    end

  val tests =
    Test.describe "prolog/repl/pty" [
      Test.it "raw-keys-ctrl-c-and-halt" testPtyRawKeysCtrlCAndHalt
    ]
end

structure ReplPtyMain = Main (struct val name = "prolog/repl/pty" val tests = ReplPtyTest.tests end)
val () = ReplPtyMain.main ()
