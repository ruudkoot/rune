(* CorporaFetch: the sources, by checksum and by commit. What is fetched is
   kept in PREFIX/sources: an archive under its file's name, a repository as
   NAME.git with the one commit in it. An archive or a clone that the machine
   has already is used in place of the network where --archives names its
   directory: it is held to the same checksum, linked or copied, and left as
   it is. *)
structure CorporaFetch =
struct
  structure T = CorporaTable
  structure P = CorporaProcess

  type context = {store : string,             (* PREFIX/sources *)
                  scratch : string,           (* a private directory of this run *)
                  archives : string list,     (* directories to look in first *)
                  offline : bool}

  fun quietly directory environment command errors =
    P.run {command = command, directory = directory, output = "", errors = errors, seconds = 0, environment = environment} = 0

  fun offline ({archives, ...} : context) (s : T.source) =
    P.fail ("the source " ^ #name s ^ " is not here (looked in the store"
            ^ String.concat (List.map (fn a => ", " ^ a) archives) ^ ") and --offline forbids fetching " ^ #url s)

  (* ---- Archives ---- *)

  fun archive (c as {store, scratch, archives, offline = off, ...} : context) (s : T.source) {file, bytes, sha256} =
    let
      val target = store ^ "/" ^ file
      fun right f = P.exists f andalso not (OS.FileSys.isDir f) andalso P.size f = bytes andalso P.sha256 scratch f = sha256
      (* the file of that name first, then any of that size *)
      fun candidates dir =
        let
          val files = List.filter (fn f => not (OS.FileSys.isDir f) handle OS.SysErr _ => false)
                                  (List.map (fn n => dir ^ "/" ^ n) (Sh.sort (Sh.entries dir)))
          val (named, others) = List.partition (fn f => OS.Path.file f = file) files
        in named @ others end
      fun publish part = OS.FileSys.rename {old = part, new = target}
      val part = scratch ^ "/" ^ file
      fun take f =
        (P.say ("  " ^ #name s ^ ": " ^ f ^ " has its checksum\n");
         (Posix.FileSys.link {old = f, new = part}
          handle OS.SysErr _ => if quietly "/" (fn e => e) ["cp", "--", f, part] "" then () else P.fail ("cannot copy " ^ f));
         publish part)
      fun download () =
        let
          val log = scratch ^ "/curl.log"
          val () = P.say ("  " ^ #name s ^ ": fetching " ^ #url s ^ " (" ^ P.digits bytes ^ " bytes)\n")
          val protocols = if String.isPrefix "file:" (#url s) then "=file" else "=https"
          val ok = quietly "/" (fn e => e)
                     ["curl", "-q", "--fail", "--location", "--proto", protocols, "--proto-redir", "=https", "--silent", "--show-error",
                      "--connect-timeout", "30", "--speed-limit", "1000", "--speed-time", "120", "--retry", "3",
                      "--output", part, "--url", #url s] log
        in
          if not ok then P.fail ("curl could not fetch " ^ #url s ^ ":\n" ^ P.tail 5 log) else ();
          if right part then publish part
          else P.fail ("what " ^ #url s ^ " gives now is not what the table pins: " ^ P.digits (P.size part) ^ " bytes, SHA-256 "
                       ^ P.sha256 scratch part ^ ", for " ^ P.digits bytes ^ " bytes, SHA-256 " ^ sha256)
        end
    in
      if P.exists target then
        if right target then ()
        else P.fail (target ^ " does not have the checksum the table pins; remove it, and it is fetched again")
      else
        case List.find right (List.concat (List.map candidates archives)) of
          SOME f => take f
        | NONE => if off then offline c s else download ()
    end

  (* ---- Commits ---- *)

  (* git without this user's and this machine's settings, and never asking *)
  fun quietGit e =
    Sh.setEnv ("GIT_CONFIG_GLOBAL", "/dev/null") (Sh.setEnv ("GIT_CONFIG_NOSYSTEM", "1")
      (Sh.setEnv ("GIT_TERMINAL_PROMPT", "0") (Sh.setEnv ("GIT_ALLOW_PROTOCOL", "https:file")
        (Sh.unsetEnv ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
                      "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT"] e))))

  fun git directory arguments errors = quietly directory quietGit ("git" :: arguments) errors

  fun holds commit repository = git "/" ["-C", repository, "cat-file", "-e", commit ^ "^{commit}"] ""

  (* A commit is named by the hash of all it holds, which git computes from
     what it receives: the name is the checksum. *)
  fun commit (c as {store, scratch, archives, offline = off, ...} : context) (s : T.source) id =
    let
      val target = store ^ "/" ^ #name s ^ ".git"
      val part = scratch ^ "/" ^ #name s ^ ".git"
      val log = scratch ^ "/git.log"
      fun from place =
        (if P.exists part then ignore (quietly "/" (fn e => e) ["rm", "-rf", "--", part] "") else ();
         git "/" ["init", "--quiet", "--bare", part] log
         andalso git "/" ["-C", part, "fetch", "--quiet", "--depth", "1", "--no-tags", place, id ^ ":refs/heads/pin"] log
         andalso git "/" ["-C", part, "symbolic-ref", "HEAD", "refs/heads/pin"] log
         andalso holds id part)
      fun publish () = OS.FileSys.rename {old = part, new = target}
      fun repositories dir =
        List.filter (fn d => P.exists (d ^ "/.git") orelse P.exists (d ^ "/objects"))
                    (List.map (fn n => dir ^ "/" ^ n) (Sh.sort (Sh.entries dir)))
      fun local' [] = false
        | local' (r :: rest) =
            if holds id r andalso from ("file://" ^ r) then (P.say ("  " ^ #name s ^ ": " ^ r ^ " has its commit\n"); true) else local' rest
    in
      if P.exists target then
        if holds id target then () else P.fail (target ^ " does not hold the commit " ^ id ^ "; remove it, and it is fetched again")
      else if local' (List.concat (List.map repositories archives)) then publish ()
      else if off then offline c s
      else
        (P.say ("  " ^ #name s ^ ": fetching " ^ String.substring (id, 0, 12) ^ " of " ^ #url s ^ "\n");
         if from (#url s) then publish () else P.fail ("git could not fetch " ^ id ^ " of " ^ #url s ^ ":\n" ^ P.tail 5 log))
    end

  fun source c (s : T.source) =
    case #pin s of
      T.Archive a => archive c s a
    | T.Git {commit = id} => commit c s id

  (* a source as the sandbox sees it: its name in /sources and the host's path *)
  fun mount store (s : T.source) =
    case #pin s of
      T.Archive {file, ...} => (file, store ^ "/" ^ file)
    | T.Git _ => (#name s ^ ".git", store ^ "/" ^ #name s ^ ".git")

  (* The lines that check a commit out in /work/NAME, as a repository with an
     `origin`, which Lake asks for. *)
  fun checkout (s : T.source) =
    case #pin s of
      T.Archive _ => []
    | T.Git _ =>
        ["git init --quiet " ^ #name s,
         "git -C " ^ #name s ^ " fetch --quiet --depth 1 /sources/" ^ #name s ^ ".git pin",
         "git -C " ^ #name s ^ " -c advice.detachedHead=false checkout --quiet FETCH_HEAD",
         "git -C " ^ #name s ^ " remote add origin " ^ Sh.quote (#url s)]
end
