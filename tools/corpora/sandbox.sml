(* CorporaSandbox: where a build runs. It is other people's code -- Lake,
   Lean's metaprograms, Rocq's plugins, dune's rules -- so it runs in
   bubblewrap (bwrap) and nowhere else: it sees the machine's /usr, what the
   table names and an empty directory of its own, never the home directory,
   and the network only in the step that says so. The directories have the
   same names on every machine:

     /work           the build's own, removed afterwards
     /sets/NAME      the set that is made (writable), and those it needs
     /sources        the archives and the git repositories of its sources
     /scripts        what is run

   The memory is capped by systemd, where the user has a manager. *)
structure CorporaSandbox =
struct
  structure P = CorporaProcess

  val install =
    "install bubblewrap (apt, dnf, pacman: bubblewrap; it needs Linux with unprivileged user namespaces)"

  fun succeeds command =
    P.run {command = command, directory = "/", output = "", errors = "", seconds = 30, environment = fn e => e} = 0

  (* a system directory as this machine has it: a link into /usr, or itself *)
  fun system dir =
    if (OS.FileSys.isLink dir handle OS.SysErr _ => false) then ["--symlink", OS.FileSys.readLink dir, dir]
    else if P.exists dir then ["--ro-bind", dir, dir]
    else []

  val base =
    ["bwrap", "--die-with-parent", "--new-session", "--unshare-all", "--unshare-user", "--uid", "1000", "--gid", "1000",
     "--hostname", "sandbox", "--ro-bind", "/usr", "/usr"]
    @ List.concat (List.map system ["/bin", "/lib", "/lib32", "/lib64", "/sbin"])
    @ ["--ro-bind-try", "/etc/alternatives", "/etc/alternatives", "--proc", "/proc", "--dev", "/dev"]

  (* what a program needs of /etc to find a host and to check its certificate *)
  val networkFiles =
    List.concat (List.map (fn f => ["--ro-bind-try", f, f])
      ["/etc/resolv.conf", "/mnt/wsl/resolv.conf", "/etc/hosts", "/etc/nsswitch.conf", "/etc/ssl", "/etc/ca-certificates",
       "/etc/pki"])

  (* Whether bwrap is there and may make a sandbox: a message where not. *)
  fun missing () =
    if not (succeeds ["sh", "-c", "command -v bwrap"]) then
      SOME ("bwrap is not on this machine, and a corpus is built in its sandbox or not at all: " ^ install)
    else if not (succeeds (base @ ["true"])) then
      SOME ("bwrap cannot make a sandbox on this machine (`bwrap --unshare-all --ro-bind / / true` says why), and a corpus is built "
            ^ "in one or not at all. Unprivileged user namespaces may be off: sysctl kernel.unprivileged_userns_clone=1; "
            ^ "Ubuntu 24.04: an AppArmor profile that lets bwrap make them")
    else NONE

  (* The words before a command that hold it to so much memory. Inside a
     slice the new scope stays in it. NONE where the user has no systemd. *)
  fun cap memory =
    let
      fun scope inherit = ["systemd-run", "--user", "--scope", "--quiet"] @ inherit
                          @ ["-p", "MemoryMax=" ^ memory, "-p", "MemorySwapMax=0", "--"]
    in
      if succeeds (scope ["--slice-inherit"] @ ["true"]) then SOME (scope ["--slice-inherit"])
      else if succeeds (scope [] @ ["true"]) then SOME (scope [])
      else NONE
    end

  type box = {work : string,                       (* the host's directory for /work and /tmp *)
              scripts : string, sources : (string * string) list,  (* of /sources: the name there and the host's file *)
              made : string * string,              (* the set that is made and the host's directory for it *)
              sets : (string * string) list,       (* those it needs *)
              jobs : int, cap : string list}

  (* The command line that runs /scripts/SCRIPT in the box. *)
  fun command ({work, scripts, sources, made = (name, dir), sets, jobs, cap} : box) {network, script} =
    let
      fun set (n, d) = ["--ro-bind", d, "/sets/" ^ n]
      val path = String.concatWith ":" (List.map (fn (n, _) => "/sets/" ^ n ^ "/bin") ((name, dir) :: sets) @ ["/usr/bin", "/bin"])
    in
      cap @ base
      @ (if network then "--share-net" :: networkFiles else [])
      @ ["--bind", work ^ "/tmp", "/tmp", "--bind", work ^ "/work", "/work"]
      @ List.concat (List.map set sets)
      @ ["--bind", dir, "/sets/" ^ name]
      @ List.concat (List.map (fn (n, f) => ["--ro-bind", f, "/sources/" ^ n]) sources)
      @ ["--ro-bind", scripts, "/scripts", "--chdir", "/work", "--clearenv",
         "--setenv", "HOME", "/work", "--setenv", "PATH", path, "--setenv", "LANG", "C.UTF-8", "--setenv", "TZ", "UTC",
         "--setenv", "OUT", "/sets/" ^ name, "--setenv", "JOBS", Int.toString jobs,
         "--setenv", "LEAN_NUM_THREADS", Int.toString jobs]
      @ ["sh", "/scripts/" ^ script]
    end
end
