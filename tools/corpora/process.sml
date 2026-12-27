(* CorporaProcess: what the command asks of the machine's other programs --
   sha256sum, curl, git, cp -- and the files it writes while it does. *)
structure CorporaProcess =
struct
  exception Failed of string

  fun fail why = raise Failed why
  val say = Sh.say
  val exists = Sh.exists

  (* an absolute path, whatever directory the command was started in *)
  fun absolute p = OS.Path.mkAbsolute {path = p, relativeTo = OS.FileSys.getDir ()}

  fun size file = Position.toLarge (OS.FileSys.fileSize file)

  (* 1,234,567 *)
  fun digits n =
    let
      val s = IntInf.toString n
      fun go s = if String.size s <= 3 then s
                 else go (String.substring (s, 0, String.size s - 3)) ^ "," ^ String.extract (s, String.size s - 3, NONE)
    in go s end

  (* the last lines of a log, for a message *)
  fun tail n file =
    let val ls = Sh.lines (Sh.read file)
    in String.concat (List.map (fn l => "  | " ^ l ^ "\n") (List.drop (ls, Int.max (0, length ls - n)))) end

  (* Run a program with its output in LOG, for at most SECONDS (0: as long as
     it takes); its exit status as the shell gives it. A program that is not
     there is status 127. *)
  fun run {command, directory, output, errors, seconds, environment} =
    Sh.execEnv environment {cmd = command, dir = SOME directory, stdin = "", stdout = output, stderr = errors, timeout = seconds}
    handle OS.SysErr _ => 127

  (* A directory of the command's own under PARENT, for what it has not
     finished: .making-LABEL-PID, with this process's number. *)
  fun private (parent, label) =
    let val d = parent ^ "/.making-" ^ label ^ "-" ^ SysWord.fmt StringCvt.DEC (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
    in Sh.mkdirs parent; OS.FileSys.mkDir d; d end

  (* whether a process of that number is there, whoever's it is *)
  fun running pid =
    case StringCvt.scanString (SysWord.scan StringCvt.DEC) pid of
      NONE => true
    | SOME w =>
        ((Posix.Process.kill (Posix.Process.K_PROC (Posix.Process.wordToPid w), Posix.Signal.fromWord 0w0); true)
         handle OS.SysErr (_, e) => e <> SOME Posix.Error.srch)

  (* Remove what `private` made. A build may leave directories that it does
     not let its owner write. *)
  fun discard dir =
    if String.isPrefix ".making-" (OS.Path.file dir) andalso exists dir then
      let fun quiet command = ignore (run {command = command, directory = "/", output = "", errors = "", seconds = 0, environment = fn e => e})
      in quiet ["chmod", "-R", "u+rwX", "--", dir]; quiet ["rm", "-rf", "--one-file-system", "--", dir] end
    else ()

  (* What a program prints, or NONE where it fails. SCRATCH is a directory
     for its output. *)
  fun printed scratch command =
    let
      val out = scratch ^ "/printed"
      val status = run {command = command, directory = "/", output = out, errors = "", seconds = 0, environment = fn e => e}
      val text = Sh.read out
    in
      OS.FileSys.remove out handle OS.SysErr _ => ();
      if status = 0 then SOME text else NONE
    end

  (* ---- Checksums ---- *)

  (* The SHA-256 of each file, by sha256sum: Rune's own Sha256 reads 7 MB a
     second, and a toolchain is 685 MB. *)
  fun sha256s scratch files =
    let
      fun take ([], _, batch) = (List.rev batch, [])
        | take (rest, 0, batch) = (List.rev batch, rest)
        | take (f :: rest, n, batch) = take (rest, n - 1, f :: batch)
      fun one line = if String.size line > 66 andalso String.sub (line, 64) = #" " then String.substring (line, 0, 64)
                     else fail ("sha256sum printed: " ^ line)
      fun go [] = []
        | go files =
            let val (batch, rest) = take (files, 200, [])
            in
              case printed scratch ("sha256sum" :: "--" :: batch) of
                NONE => fail ("sha256sum could not read " ^ hd batch ^ (if null (tl batch) then "" else ", or one of the files after it"))
              | SOME text =>
                  let val sums = List.map one (Sh.lines text)
                  in if length sums = length batch then sums @ go rest else fail "sha256sum skipped a file" end
            end
    in go files end

  fun sha256 scratch file = hd (sha256s scratch [file])
end
