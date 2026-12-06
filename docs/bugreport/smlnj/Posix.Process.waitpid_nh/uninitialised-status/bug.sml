(* Hold the child in readVec until after the parent's nonblocking wait. *)
local
  structure P = Posix.Process
  structure IO = Posix.IO
in
  val () =
    let val {infd, outfd} = IO.pipe ()
    in
      case P.fork () of
        NONE => (IO.close outfd; ignore (IO.readVec (infd, 1)); P.exit 0w0)
      | SOME pid =>
          let
            val child = P.W_CHILD pid
            val () = IO.close infd
            val result =
              (case P.waitpid_nh (child, []) of
                 NONE => "waitpid_nh returned NONE"
               | SOME _ => "waitpid_nh returned a child status")
              handle OS.SysErr (message, _) => "waitpid_nh raised SysErr: " ^ message
            val () = IO.close outfd
            val _ = P.waitpid (child, [])
          in
            print (result ^ "\n")
          end
    end
end;

val () = OS.Process.exit OS.Process.success;
