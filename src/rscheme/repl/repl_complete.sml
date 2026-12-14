(* Context-aware Tab completion and faint inline hints for the rscheme REPL
   (docs/plans/language/scheme.md, D13 and M26).

   Completes `,commands` and their arguments, filesystem paths inside `,load`
   and string literals, library names (`(scheme ...)`, `(rnrs ...)`,
   `(srfi ...)`), and active Scheme bindings, macros, and `$n` results. *)
structure ReplComplete =
struct
  structure O = ScmOptions
  structure D = ScmDialect
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  val commandList : string list = [
    ",backtrace", ",break", ",bt", ",clear", ",color", ",core", ",debug",
    ",expand", ",expand1", ",ext", ",help", ",import", ",keys", ",language",
    ",load", ",q", ",quit", ",stats", ",time", ",trace", ",unbreak", ",untrace"
  ]

  val helpTopics : string list = [
    "backtrace", "break", "bt", "call/cc", "clear", "color", "commands",
    "core", "debug", "expand", "expand1", "ext", "help", "import", "keys",
    "language", "load", "quit", "stats", "time", "trace", "unbreak", "untrace"
  ]

  fun sortUnique (xs : string list) : string list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            case String.compare (x, y) of
              EQUAL => y :: ys
            | LESS => x :: y :: ys
            | GREATER => y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun filterPrefix (prefix : string, items : string list) : string list =
    sortUnique (List.filter (fn s => String.isPrefix prefix s) items)

  fun isIdentChar (c : char) : bool =
    not (Char.isSpace c)
    andalso c <> #"(" andalso c <> #")"
    andalso c <> #"[" andalso c <> #"]"
    andalso c <> #"\"" andalso c <> #";"
    andalso c <> #"'" andalso c <> #"`" andalso c <> #","

  fun skipSpacesFwd (text : string, i : int, n : int) : int =
    if i < n andalso Char.isSpace (String.sub (text, i)) then skipSpacesFwd (text, i + 1, n)
    else i

  fun skipSpacesBack (text : string, i : int) : int =
    if i > 0 andalso Char.isSpace (String.sub (text, i - 1)) then skipSpacesBack (text, i - 1)
    else i

  fun isSchemeFile (name : string) : bool =
    String.isSuffix ".scm" name
    orelse String.isSuffix ".sld" name
    orelse String.isSuffix ".sls" name
    orelse String.isSuffix ".ss" name

  fun listDirFiles (dirPath : string, onlyScheme : bool, filePrefix : string, dirPrefix : string) : string list =
    let
      val d = OS.FileSys.openDir (if dirPath = "" then "." else dirPath)
      fun read acc =
        case OS.FileSys.readDir d of
          NONE => acc
        | SOME name =>
            if name = "." orelse name = ".." then read acc
            else if String.isPrefix "." name andalso not (String.isPrefix "." filePrefix) then read acc
            else if not (String.isPrefix filePrefix name) then read acc
            else
              let
                val full = if dirPath = "" then name else OS.Path.joinDirFile {dir = dirPath, file = name}
                val isD = (OS.FileSys.isDir full) handle OS.SysErr _ => false
              in
                if isD then
                  let val shown = if dirPrefix = "" then name ^ "/" else OS.Path.joinDirFile {dir = dirPrefix, file = name} ^ "/" in
                    read (shown :: acc)
                  end
                else if not onlyScheme orelse isSchemeFile name then
                  let val shown = if dirPrefix = "" then name else OS.Path.joinDirFile {dir = dirPrefix, file = name} in
                    read (shown :: acc)
                  end
                else read acc
              end
    in
      sortUnique (read [] before OS.FileSys.closeDir d)
      handle OS.SysErr _ => (OS.FileSys.closeDir d handle OS.SysErr _ => (); [])
    end
    handle OS.SysErr _ => []

  fun completePath (typed : string, onlyScheme : bool) : string list =
    let
      val {dir, file} = OS.Path.splitDirFile typed
    in
      listDirFiles (dir, onlyScheme, file, dir)
    end

  fun scanLibDir (root : string, extSuffix : string) : string list list =
    let
      val acc : string list list ref = ref []
      fun walk (dir : string, revArcs : string list) : unit =
        let
          val d = OS.FileSys.openDir dir
          fun loop () =
            case OS.FileSys.readDir d of
              NONE => ()
            | SOME name =>
                if name = "." orelse name = ".." then loop ()
                else
                  let
                    val full = OS.Path.concat (dir, name)
                    val isD = (OS.FileSys.isDir full) handle OS.SysErr _ => false
                  in
                    if isD then walk (full, name :: revArcs)
                    else if String.isSuffix extSuffix name then
                      let val stem = String.substring (name, 0, String.size name - String.size extSuffix) in
                        acc := List.rev (stem :: revArcs) :: !acc
                      end
                    else ();
                    loop ()
                  end
        in
          (loop () before OS.FileSys.closeDir d)
          handle OS.SysErr _ => (OS.FileSys.closeDir d handle OS.SysErr _ => ())
        end
        handle OS.SysErr _ => ()
    in
      walk (root, []);
      !acc
    end

  fun availableLibNames (sess : ReplSession.session) : string list =
    let
      val opts = ReplSession.currentOpts sess
      val cfg = ReplSession.dialectConfig sess
      val share = #shareDir sess
      val std = #std cfg
      val srfis =
        if std = D.R7rsSmall orelse std = D.R6rs then
          List.map (fn n => ["srfi", Int.toString n]) (#srfi (#exts cfg))
        else []
      val diskLibs =
        case std of
          D.R7rsSmall =>
            scanLibDir (OS.Path.concat (share, "r7rs"), ".sld")
            @ List.concat (List.map (fn d => scanLibDir (d, ".sld")) (#libDirs opts))
            @ [
                ["rscheme", "file"], ["rscheme", "time"], ["rscheme", "process-context"],
                ["rscheme", "eval"], ["rscheme", "load"], ["rscheme", "repl"], ["rscheme", "r5rs-env"]
              ]
        | D.R6rs =>
            scanLibDir (OS.Path.concat (share, "r6rs"), ".sls")
            @ List.concat (List.map (fn d => scanLibDir (d, ".sls")) (#libDirs opts))
        | _ => []
      val allowed =
        List.filter (fn nm => Lib.isLibraryAllowed (cfg, nm)) (diskLibs @ srfis)
    in
      sortUnique (List.map Lib.libNameToString allowed)
    end

  fun isResultVar (nm : string) : bool =
    String.size nm >= 2
    andalso String.sub (nm, 0) = #"$"
    andalso CharVector.all Char.isDigit (String.extract (nm, 1, NONE))

  fun activeBindings (sess : ReplSession.session) : string list =
    let
      val envExps = Ex.exportBindings (!(#expEnv sess), [])
      val fromEnv =
        List.mapPartial (fn (b : Ex.exported_binding) =>
          let val nm = #name b in
            if #phase b <> 0 then NONE
            else if String.isPrefix "$" nm andalso not (isResultVar nm) then NONE
            else if String.isPrefix "\000" nm then NONE
            else SOME nm
          end) envExps
      val fromUser = !(#userBoundNames sess)
      val fromResults =
        List.map (fn (id, _) => "$" ^ Int.toString id) (!(#resultHistory sess))
    in
      sortUnique (fromEnv @ fromUser @ fromResults)
    end

  (* Return SOME (contentStartByte) if cursor is inside an unclosed `"..."`. *)
  fun openDoubleQuoteStart (text : string, cursor : int) : int option =
    let
      fun scan (i, inQ : int option) =
        if i >= cursor then inQ
        else
          let val c = String.sub (text, i) in
            case inQ of
              NONE =>
                if c = #"\"" then scan (i + 1, SOME (i + 1))
                else if c = #";" then
                  let
                    fun skipLn j =
                      if j >= cursor then cursor
                      else if String.sub (text, j) = #"\n" then j + 1
                      else skipLn (j + 1)
                  in
                    scan (skipLn (i + 1), NONE)
                  end
                else scan (i + 1, NONE)
            | SOME _ =>
                if c = #"\\" andalso i + 1 < cursor then scan (i + 2, inQ)
                else if c = #"\"" then scan (i + 1, NONE)
                else scan (i + 1, inQ)
          end
    in
      scan (0, NONE)
    end

  fun inImportLibContext (text : string, cur : int) : int option =
    let
      val prefixStr = String.substring (text, 0, cur)
      fun lastOpen i =
        if i < 0 then NONE
        else
          let val c = String.sub (prefixStr, i) in
            if c = #"(" then SOME i
            else if c = #")" then NONE
            else lastOpen (i - 1)
          end
    in
      case lastOpen (cur - 1) of
        NONE => NONE
      | SOME openIdx =>
          let
            val beforeOpen = skipSpacesBack (prefixStr, openIdx)
            fun findWord j =
              if j > 0 andalso isIdentChar (String.sub (prefixStr, j - 1)) then findWord (j - 1)
              else j
            val wStart = findWord beforeOpen
            val prevWord = String.substring (prefixStr, wStart, beforeOpen - wStart)
          in
            if prevWord = "import" orelse prevWord = ",import" orelse prevWord = "library"
               orelse prevWord = "only" orelse prevWord = "except"
               orelse prevWord = "prefix" orelse prevWord = "rename" orelse prevWord = "for"
            then SOME openIdx
            else NONE
          end
    end

  fun completeCommand (sess : ReplSession.session, text : string, cursor : int, first : int)
                      : {start : int, candidates : string list} =
    let
      fun findEnd i = if i < cursor andalso not (Char.isSpace (String.sub (text, i))) then findEnd (i + 1) else i
      val cmdEnd = findEnd first
    in
      if cmdEnd >= cursor then
        let val pfx = String.substring (text, first, cursor - first) in
          {start = first, candidates = filterPrefix (pfx, commandList)}
        end
      else
        let
          val cmd = String.substring (text, first, cmdEnd - first)
          val argStart =
            let
              fun back j = if j > cmdEnd andalso not (Char.isSpace (String.sub (text, j - 1))) then back (j - 1) else j
            in back cursor end
          val pfx = String.substring (text, argStart, cursor - argStart)
        in
          case cmd of
            ",load" =>
              let
                val (startPos, typed) =
                  if String.isPrefix "\"" pfx then
                    (argStart + 1, String.extract (pfx, 1, NONE))
                  else (argStart, pfx)
              in
                {start = startPos, candidates = completePath (typed, false)}
              end
          | ",language" =>
              {start = argStart, candidates = filterPrefix (pfx, ["ieee", "r4rs", "r5rs", "r6rs", "r7rs-small"])}
          | ",lang" =>
              {start = argStart, candidates = filterPrefix (pfx, ["ieee", "r4rs", "r5rs", "r6rs", "r7rs-small"])}
          | ",keys" =>
              {start = argStart, candidates = filterPrefix (pfx, ["emacs", "vi"])}
          | ",color" =>
              {start = argStart, candidates = filterPrefix (pfx, ["always", "auto", "never"])}
          | ",debug" =>
              {start = argStart, candidates = filterPrefix (pfx, ["off", "on"])}
          | ",ext" =>
              let
                val srfiNames = List.map (fn n => "srfi-" ^ Int.toString n) O.supportedSrfis
                val base = ["none", "r4rs-macros", "srfi"] @ srfiNames
                val pluses = List.map (fn s => "+" ^ s) ("r4rs-macros" :: "srfi" :: srfiNames)
                val minuses = List.map (fn s => "-" ^ s) ("r4rs-macros" :: "srfi" :: srfiNames)
              in
                {start = argStart, candidates = filterPrefix (pfx, base @ pluses @ minuses)}
              end
          | ",import" =>
              let
                val libs = availableLibNames sess
                val restStart = skipSpacesFwd (text, cmdEnd, cursor)
                val typed = String.substring (text, restStart, cursor - restStart)
              in
                if String.isPrefix "(" typed then
                  {start = restStart, candidates = filterPrefix (typed, libs)}
                else
                  {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
              end
          | ",help" =>
              {start = argStart, candidates = filterPrefix (pfx, helpTopics)}
          | ",expand" =>
              {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
          | ",expand1" =>
              {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
          | ",core" =>
              {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
          | ",time" =>
              {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
          | ",trace" =>
              {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
          | ",untrace" =>
              {start = argStart, candidates = filterPrefix (pfx, !(#tracedProcs sess))}
          | ",break" =>
              {start = argStart, candidates = filterPrefix (pfx, activeBindings sess)}
          | ",unbreak" =>
              {start = argStart, candidates = filterPrefix (pfx, !(#breakProcs sess))}
          | _ => {start = cursor, candidates = []}
        end
    end

  fun complete (sess : ReplSession.session) (text : string, cursor : int)
               : {start : int, candidates : string list} =
    let
      val n = String.size text
      val cur = Int.max (0, Int.min (n, cursor))
      val first = skipSpacesFwd (text, 0, cur)
    in
      if first < cur andalso String.sub (text, first) = #"," then
        completeCommand (sess, text, cur, first)
      else
        case openDoubleQuoteStart (text, cur) of
          SOME qStart =>
            let val typed = String.substring (text, qStart, cur - qStart) in
              {start = qStart, candidates = completePath (typed, false)}
            end
        | NONE =>
            case inImportLibContext (text, cur) of
              SOME openIdx =>
                let val typed = String.substring (text, openIdx, cur - openIdx) in
                  {start = openIdx, candidates = filterPrefix (typed, availableLibNames sess)}
                end
            | NONE =>
                let
                  fun wordStart i =
                    if i > 0 andalso isIdentChar (String.sub (text, i - 1)) then wordStart (i - 1)
                    else i
                  val wStart = wordStart cur
                  val prefix = String.substring (text, wStart, cur - wStart)
                in
                  if prefix = "" then {start = cur, candidates = []}
                  else {start = wStart, candidates = filterPrefix (prefix, activeBindings sess)}
                end
    end

  fun hint (sess : ReplSession.session) (text : string) : string option =
    let val n = String.size text in
      if n = 0 then NONE
      else
        let val last = String.sub (text, n - 1) in
          if Char.isSpace last orelse last = #")" orelse last = #"]" orelse last = #"\"" then NONE
          else
            let
              val {start, candidates} = complete sess (text, n)
              val typed = String.substring (text, start, n - start)
            in
              case candidates of
                [only] =>
                  if String.size only > String.size typed andalso String.isPrefix typed only then
                    SOME (String.extract (only, String.size typed, NONE))
                  else NONE
              | _ => NONE
            end
        end
    end
end
