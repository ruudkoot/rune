(* The databases of users, groups, protocols and services, whose source may be a
   server: a fiber asks them by a helper's thread (docs/runtime.md, What fibers
   wait for outside) and hears what the program hears by itself. That is asked
   first, before there is any fiber; the names and errors are printed, and of
   what differs from system to system only whether it is the same. *)
exception Cut
structure DB = Posix.SysDB
fun say s = print (s ^ "\n")
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "nothing" | Cut => "cut"
fun user w = DB.Passwd.name w ^ ":" ^ DB.Passwd.home w ^ ":" ^ DB.Passwd.shell w ^ ":" ^ SysWord.toString (Posix.ProcEnv.uidToWord (DB.Passwd.uid w))
fun group g = DB.Group.name g ^ ":" ^ String.concatWith "," (DB.Group.members g) ^ ":" ^ SysWord.toString (Posix.ProcEnv.gidToWord (DB.Group.gid g))
fun protocol NONE = "nothing" | protocol (SOME p) = String.concatWith "," (NetProtDB.name p :: NetProtDB.aliases p) ^ ":" ^ Int.toString (NetProtDB.protocol p)
fun service NONE = "nothing" | service (SOME s) = String.concatWith "," (NetServDB.name s :: NetServDB.aliases s) ^ ":" ^ Int.toString (NetServDB.port s) ^ "/" ^ NetServDB.protocol s
val asked =
  [("a user", fn () => user (DB.getpwnam "root")),
   ("a user's number", fn () => user (DB.getpwuid (Posix.ProcEnv.wordToUid 0w0))),
   ("no user", fn () => user (DB.getpwnam "nobody-of-this-name")),
   ("a group", fn () => group (DB.getgrnam "root")),
   ("a group's number", fn () => group (DB.getgrgid (Posix.ProcEnv.wordToGid 0w0))),
   ("no group", fn () => group (DB.getgrnam "none-of-this-name")),
   ("who is here", fn () => Posix.ProcEnv.getlogin ()),
   ("a protocol", fn () => protocol (NetProtDB.getByName "tcp")),
   ("a protocol's number", fn () => protocol (NetProtDB.getByNumber 17)),
   ("no protocol", fn () => protocol (NetProtDB.getByName "none-of-this-name")),
   ("a service", fn () => service (NetServDB.getByName ("domain", SOME "udp"))),
   ("a service's port", fn () => service (NetServDB.getByPort (53, NONE))),
   ("no service", fn () => service (NetServDB.getByName ("none-of-this-name", NONE)))]
val alone = List.map (fn (_, f) => why f) asked
fun begun f =
  let
    val said = Atomic.new NONE
    fun get () = case Atomic.get said of SOME s => s | NONE => (OS.Process.sleep (Time.fromMilliseconds 1); get ())
  in ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (fn () => Atomic.set (said, SOME (why f)), Fail "blocked"), get) end
val () = ignore (#2 (begun (fn () => "")) ())
val () = ListPair.app (fn ((what, f), s) => say (what ^ ": " ^ (case why f of t => if t = s then "the same" else "WRONG: " ^ t ^ " for " ^ s))) (asked, alone)
val () = say ("missing: " ^ String.concatWith ", " (List.map (fn i => List.nth (alone, i)) [2, 9, 12]))
(* several at once, and with an interrupt that was there first or comes meanwhile *)
val interrupt = _prim "fiber_interrupt" : unit ref * exn -> unit
val many = List.concat (List.tabulate (10, fn _ => ListPair.zip (List.map (fn (_, f) => begun f) asked, alone)))
val () = say ("at once: " ^ Int.toString (List.length (List.filter (fn ((_, get), s) => get () = s) many)))
val me = (_prim "fiber_self" : unit -> unit ref) ()
val () = say ("interrupted before: " ^ Int.toString (List.length (List.filter (fn (_, f) => why (fn () => (interrupt (me, Cut); f ())) = "cut") asked)))
val some = List.map (fn ((_, f), s) => (begun f, s)) (ListPair.zip (asked, alone))
val () = List.app (fn ((f, _), _) => interrupt (f, Cut)) some
val () = say ("interrupted: " ^ Int.toString (List.length (List.filter (fn ((_, get), s) => case get () of "cut" => true | t => t = s) some)))
