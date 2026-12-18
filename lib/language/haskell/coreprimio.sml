(* A family of Core's primitives (CORE_PRIM_FAMILY): what the IO library
   asks of handles and of the system's errors beyond CorePrim's own (the
   haskell98 roadmap's M18; L's asks of 2026-11-10): the position of a
   file, the error of the last failure of a file's and of the system's,
   the size of a file, whether input waits. The interpreter's are over
   CoreFiles, the VM's over Mid's primitives of the same work. *)
structure CorePrimIo =
struct
  structure F = CorePrimFamily

  fun int v = case v of F.Int i => i | _ => raise Fail "CorePrimIo: an Int is wanted"
  fun str v = case v of F.Str s => s | _ => raise Fail "CorePrimIo: a Str is wanted"

  (* the name the system gives an error's number, "ENOENT", as Mid's
     sys_error_name: OS.errorName's, which writes it in lower case with no
     E, written back *)
  fun errorName n =
    let val e = OS.errorName (Posix.Error.fromWord (SysWord.fromInt n))
    in
      if e = "toobig" then "E2BIG"
      else if String.isPrefix "error" e andalso CharVector.all Char.isDigit (String.extract (e, 5, NONE)) then ""
      else "E" ^ String.map Char.toUpper e
    end

  (* the system's descriptor of a handle, the interpreter's standard output
     and error among them (CoreFiles writes neither); and a failure of the
     system's, which sys_errno says, ~1 *)
  fun descriptor h =
    case h of
      1 => SOME Posix.FileSys.stdout
    | 2 => SOME Posix.FileSys.stderr
    | _ => CoreFiles.descriptorOf h
  fun sysFailed e = (CoreFiles.sysErrno := CoreFiles.errnoOf e; ~1)
  fun notOpen () = (CoreFiles.sysErrno := 9; ~1)    (* EBADF *)

  (* a file cut or extended to n bytes: 0, or ~1 *)
  fun setSize (h, n) =
    case descriptor h of
      SOME fd => ((Posix.FileSys.ftruncate (fd, Position.fromInt n); 0) handle e as OS.SysErr _ => sysFailed e)
    | NONE => notOpen ()

  fun isTerminal h = case descriptor h of SOME fd => Posix.ProcEnv.isatty fd | NONE => false

  (* whether a terminal echoes its input: 1, 0, or ~1 where the handle is
     not a terminal's; and echo set on or off: 0, or ~1 *)
  fun getEcho h =
    case descriptor h of
      SOME fd =>
        ((if Posix.TTY.L.anySet (Posix.TTY.getlflag (Posix.TTY.TC.getattr fd), Posix.TTY.L.echo) then 1 else 0)
         handle e as OS.SysErr _ => sysFailed e)
    | NONE => notOpen ()
  fun setEcho (h, on) =
    case descriptor h of
      SOME fd =>
        ((let
            val t = Posix.TTY.TC.getattr fd
            val {iflag, oflag, cflag, lflag, cc, ispeed, ospeed} = Posix.TTY.fieldsOf t
            val lflag = if on then Posix.TTY.L.flags [lflag, Posix.TTY.L.echo] else Posix.TTY.L.clear (Posix.TTY.L.echo, lflag)
          in
            Posix.TTY.TC.setattr (fd, Posix.TTY.TC.sanow,
                                  Posix.TTY.termios {iflag = iflag, oflag = oflag, cflag = cflag, lflag = lflag, cc = cc,
                                                     ispeed = ispeed, ospeed = ospeed});
            0
          end)
         handle e as OS.SysErr _ => sysFailed e)
    | NONE => notOpen ()

  val prims : F.prim list =
    [{name = "h_tell", ty = "(-> !Int World (utuple World !Int))",
      doc = "the position of a file in bytes, ~1 where it has none (a pipe, a terminal); h_errno says why",
      run = fn [h] => F.Int (CoreFiles.tell (int h)) | _ => raise Fail "h_tell", mid = "gioTell"},
     {name = "h_seek", ty = "(-> !Int !Int World (utuple World !Int))",
      doc = "moves a file to a position in bytes from its start: 0, or ~1, h_errno saying why",
      run = fn [h, p] => F.Int (CoreFiles.seek (int h, int p)) | _ => raise Fail "h_seek", mid = "gioSeek"},
     {name = "h_errno", ty = "(-> World (utuple World !Int))",
      doc = "the system's number of the error of the last h_open, h_write, h_tell, h_seek, h_flush_ok or h_close_ok that failed",
      run = fn _ => F.Int (!CoreFiles.lastErrno), mid = "gioErrno"},
     {name = "h_ready", ty = "(-> !Int !Int World (utuple World !Bool))",
      doc = "whether input waits on a handle, or comes within so many milliseconds (no limit below 0)",
      run = fn [h, ms] => F.Bool (CoreFiles.ready (int h, int ms)) | _ => raise Fail "h_ready", mid = "gioReady"},
     {name = "os_file_size", ty = "(-> !Str World (utuple World !Int))",
      doc = "the size of a file in bytes, ~1 where it has none, sys_errno saying why",
      run = fn [p] => (F.Int (Position.toInt (OS.FileSys.fileSize (str p)))
                       handle e as OS.SysErr _ => (CoreFiles.sysErrno := CoreFiles.errnoOf e; F.Int ~1))
             | _ => raise Fail "os_file_size",
      mid = "gioFileSize"},
     {name = "h_flush_ok", ty = "(-> !Int World (utuple World !Bool))",
      doc = "writes what a handle holds: False where the system's flush fails (a full device), h_errno saying why",
      run = fn [h] => F.Bool (CoreFiles.flush (int h)) | _ => raise Fail "h_flush_ok", mid = "gioFlush"},
     {name = "h_close_ok", ty = "(-> !Int World (utuple World !Bool))",
      doc = "closes a handle (nothing for 0 to 2): False where the system's close fails, h_errno saying why; closed either way",
      run = fn [h] => F.Bool (CoreFiles.closeOk (int h)) | _ => raise Fail "h_close_ok", mid = "gioClose"},
     {name = "sys_errno", ty = "(-> World (utuple World !Int))",
      doc = "the system's number of the error of the last call of the system's that failed (os_file_size's)",
      run = fn _ => F.Int (!CoreFiles.sysErrno), mid = "gioSysErrno"},
     {name = "sys_error_name", ty = "(-> !Int Str)", doc = "the name of an error's number, \"ENOENT\"; \"\" where it has none",
      run = fn [n] => F.Str (errorName (int n)) | _ => raise Fail "sys_error_name", mid = "gioErrorName"},
     {name = "sys_error_message", ty = "(-> !Int Str)", doc = "the system's text of an error's number",
      run = fn [n] => F.Str (OS.errorMsg (Posix.Error.fromWord (SysWord.fromInt (int n)))) | _ => raise Fail "sys_error_message",
      mid = "gioErrorMessage"},
     {name = "h_set_size", ty = "(-> !Int !Int World (utuple World !Int))",
      doc = "cuts or extends a handle's file to so many bytes: 0, or ~1, sys_errno saying why",
      run = fn [h, n] => F.Int (setSize (int h, int n)) | _ => raise Fail "h_set_size", mid = "gioSetSize"},
     {name = "h_is_terminal", ty = "(-> !Int World (utuple World !Bool))",
      doc = "whether a handle is open on a terminal",
      run = fn [h] => F.Bool (isTerminal (int h)) | _ => raise Fail "h_is_terminal", mid = "gioIsTerminal"},
     {name = "h_get_echo", ty = "(-> !Int World (utuple World !Int))",
      doc = "whether the terminal of a handle echoes its input: 1, 0, or ~1 where it is not a terminal's, sys_errno saying why",
      run = fn [h] => F.Int (getEcho (int h)) | _ => raise Fail "h_get_echo", mid = "gioGetEcho"},
     {name = "h_set_echo", ty = "(-> !Int !Bool World (utuple World !Int))",
      doc = "sets the echo of the terminal of a handle on or off: 0, or ~1, sys_errno saying why",
      run = fn [h, on] => F.Int (setEcho (int h, case on of F.Bool b => b | _ => raise Fail "h_set_echo"))
             | _ => raise Fail "h_set_echo",
      mid = "gioSetEcho"}]

  val midText = String.concatWith "\n"
    ["(funs",
     "  (fn gioTell ((vitH : int)) : int \"h_tell\" (return (prim file_tell vitH : int -> int)))",
     "  (fn gioSeek ((visH : int) (visP : int)) : int \"h_seek\" (return (prim file_seek visH visP : (int * int) -> int)))",
     "  (fn gioErrno ((vieU : unit)) : int \"h_errno\" (return (prim file_errno () : unit -> int)))",
     "  (fn gioReady ((vqH : int) (vqM : int)) : bool \"h_ready\"",
     "    (let (vqF : int) (prim file_descriptor vqH : int -> int)",
     "    (let (vqT : int) (prim int_mul vqM 1000 : (int * int) -> int)",
     "    (let (vqP : int * int list) (tuple vqF (con0 0 : int list))",
     "    (let (vqL : int list) (con 1 vqP : int list)",
     "    (let (vqE : int * int list) (tuple 1 (con0 0 : int list))",
     "    (let (vqK : int list) (con 1 vqE : int list)",
     "    (let (vqR : int list) (prim os_poll vqL vqK vqT : (int list * int list * int) -> int list)",
     "    (let (vqG : int) (tag vqR)",
     "    (let (vqN : bool) (prim poly_eq vqG 0 : (int * int) -> bool)",
     "    (if vqN (return (con0 0 : bool))",
     "      (let (vqC : int * int list) (decon 1 vqR : int list)",
     "      (let (vqV : int) (select 0 vqC)",
     "      (let (vqZ : bool) (prim poly_eq vqV 0 : (int * int) -> bool)",
     "      (if vqZ (return (con0 0 : bool)) (return (con0 1 : bool)))))))))))))))))",
     "  (fn gioFileSize ((vifP : string)) : int \"os_file_size\" (return (prim os_file_size vifP : string -> int)))",
     "  (fn gioFlush ((vlfH : int)) : bool \"h_flush_ok\" (return (prim file_flush vlfH : int -> bool)))",
     "  (fn gioClose ((vlcH : int)) : bool \"h_close_ok\" (return (prim file_close vlcH : int -> bool)))",
     "  (fn gioSysErrno ((viyU : unit)) : int \"sys_errno\" (return (prim sys_errno () : unit -> int)))",
     "  (fn gioErrorName ((vinN : int)) : string \"sys_error_name\" (return (prim sys_error_name vinN : int -> string)))",
     "  (fn gioErrorMessage ((vimN : int)) : string \"sys_error_message\" (return (prim sys_error_msg vimN : int -> string)))",
     "  (fn gioSetSize ((vzsH : int) (vzsN : int)) : int \"h_set_size\"",
     "    (let (vzsF : int) (prim file_descriptor vzsH : int -> int)",
     "    (return (prim posix_ftruncate vzsF vzsN : (int * int) -> int))))",
     "  (fn gioIsTerminal ((vztH : int)) : bool \"h_is_terminal\"",
     "    (let (vztF : int) (prim file_descriptor vztH : int -> int)",
     "    (let (vztR : int) (prim posix_isatty vztF : int -> int)",
     "    (return (prim poly_eq vztR 1 : (int * int) -> bool)))))",
     "  (fn gioGetEcho ((vzgH : int)) : int \"h_get_echo\"",
     "    (let (vzgF : int) (prim file_descriptor vzgH : int -> int)",
     "    (let (vzgL : int list) (prim posix_tcgetattr vzgF : int -> int list)",
     "    (let (vzgT : int) (tag vzgL)",
     "    (let (vzgN : bool) (prim poly_eq vzgT 0 : (int * int) -> bool)",
     "    (if vzgN (return ~1)",
     "      (let (vzgP : int) (app gioNthInt vzgL 3)",
     "      (let (vzgE : int) (prim posix_const \"ECHO\" : string -> int)",
     "      (let (vzgQ : int) (prim int_andb vzgP vzgE : (int * int) -> int)",
     "      (let (vzgZ : bool) (prim poly_eq vzgQ 0 : (int * int) -> bool)",
     "      (if vzgZ (return 0) (return 1))))))))))))",
     "  (fn gioSetEcho ((vzeH : int) (vzeO : bool)) : int \"h_set_echo\"",
     "    (let (vzeF : int) (prim file_descriptor vzeH : int -> int)",
     "    (let (vzeL : int list) (prim posix_tcgetattr vzeF : int -> int list)",
     "    (let (vzeT : int) (tag vzeL)",
     "    (let (vzeN : bool) (prim poly_eq vzeT 0 : (int * int) -> bool)",
     "    (if vzeN (return ~1)",
     "      (let (vzeP : int) (app gioNthInt vzeL 3)",
     "      (let (vzeE : int) (prim posix_const \"ECHO\" : string -> int)",
     "      (let (vzeS : int) (prim int_orb vzeP vzeE : (int * int) -> int)",
     "      (let (vzeU : int) (prim int_notb vzeE : int -> int)",
     "      (let (vzeC : int) (prim int_andb vzeP vzeU : (int * int) -> int)",
     "      (if vzeO (return (app gioSetLocal vzeF vzeL vzeS)) (return (app gioSetLocal vzeF vzeL vzeC))))))))))))))",
     (* termios as posix_tcgetattr gives it: iflag, oflag, cflag, lflag, the speeds, cc *)
     "  (fn gioSetLocal ((vzaF : int) (vzaL : int list) (vzaV : int)) : int \"set_local_flags\"",
     "    (let (vzaM : int list) (app gioWithNth vzaL 3 vzaV)",
     "    (let (vzaT : int) (prim posix_const \"TCSANOW\" : string -> int)",
     "    (return (prim posix_tcsetattr vzaF vzaT vzaM : (int * int * int list) -> int)))))",
     (* a list's element at an index from 0, or ~1 outside; and the list with it replaced *)
     "  (fn gioNthInt ((vznL : int list) (vznI : int)) : int \"nth\"",
     "    (let (vznT : int) (tag vznL)",
     "    (let (vznE : bool) (prim poly_eq vznT 0 : (int * int) -> bool)",
     "    (let (vznZ : bool) (prim int_lt vznI 0 : (int * int) -> bool)",
     "    (if vznE (return ~1)",
     "    (if vznZ (return ~1)",
     "      (let (vznC : int * int list) (decon 1 vznL : int list)",
     "      (let (vznH : bool) (prim poly_eq vznI 0 : (int * int) -> bool)",
     "      (if vznH (let (vznX : int) (select 0 vznC) (return vznX))",
     "        (let (vznR : int list) (select 1 vznC)",
     "        (let (vznJ : int) (prim int_sub vznI 1 : (int * int) -> int)",
     "        (return (app gioNthInt vznR vznJ)))))))))))))",
     "  (fn gioWithNth ((vzwL : int list) (vzwI : int) (vzwV : int)) : int list \"with_nth\"",
     "    (let (vzwT : int) (tag vzwL)",
     "    (let (vzwE : bool) (prim poly_eq vzwT 0 : (int * int) -> bool)",
     "    (if vzwE (return vzwL)",
     "      (let (vzwC : int * int list) (decon 1 vzwL : int list)",
     "      (let (vzwX : int) (select 0 vzwC)",
     "      (let (vzwR : int list) (select 1 vzwC)",
     "      (let (vzwH : bool) (prim poly_eq vzwI 0 : (int * int) -> bool)",
     "      (if vzwH",
     "        (let (vzwP : int * int list) (tuple vzwV vzwR)",
     "        (let (vzwQ : int list) (con 1 vzwP : int list)",
     "        (return vzwQ)))",
     "        (let (vzwJ : int) (prim int_sub vzwI 1 : (int * int) -> int)",
     "        (let (vzwS : int list) (app gioWithNth vzwR vzwJ vzwV)",
     "        (let (vzwK : int * int list) (tuple vzwX vzwS)",
     "        (let (vzwN : int list) (con 1 vzwK : int list)",
     "        (return vzwN)))))))))))))))\n"]

  val family : F.family = {name = "io", prims = prims, midText = midText}
end
