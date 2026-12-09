(* Context-aware Tab completion and faint inline hints for the rprolog REPL
   (docs/plans/language/prolog-repl.md, M6).

   Completes `:commands` and their arguments, `library(...)` modules,
   filesystem `.pl` paths inside single-quoted consult/file arguments,
   `Mod:` module-qualified predicates, Prolog flag names inside
   `set_prolog_flag`/`current_prolog_flag`, `$Var` top-level bindings,
   predicate indicators inside `spy`/`listing`/`edit`, and all visible
   predicates, built-ins, and operators in goal position. *)
structure ReplComplete =
struct
  val commandList : string list = [
    ":clear", ":color", ":ext", ":help", ":keys", ":q", ":quit", ":wam"
  ]

  val extraIsoGoalNames : string list = [
    "true", "false", "fail", "repeat", "call", "once", "catch", "throw",
    "findall", "bagof", "setof", "append", "member", "length", "reverse",
    "consult", "reconsult", "make", "listing", "portray_clause", "edit",
    "module", "pwd", "cd", "working_directory", "protocol", "noprotocol",
    "time", "statistics", "format", "portray", "print", "print_term",
    "trace", "notrace", "debug", "nodebug", "debugging",
    "spy", "nospy", "nospyall", "leash", "visible",
    "break", "abort", "help", "apropos", "halt"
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
    Char.isAlphaNum c orelse c = #"_"

  fun isPiChar (c : char) : bool =
    isIdentChar c orelse c = #"/" orelse c = #":"

  fun skipSpacesBack (text : string, i : int) : int =
    if i > 0 andalso Char.isSpace (String.sub (text, i - 1)) then skipSpacesBack (text, i - 1)
    else i

  fun skipSpacesFwd (text : string, i : int, n : int) : int =
    if i < n andalso Char.isSpace (String.sub (text, i)) then skipSpacesFwd (text, i + 1, n)
    else i

  fun endsWithIdent (text : string, stop : int, word : string) : bool =
    let val wlen = String.size word in
      stop >= wlen
      andalso String.substring (text, stop - wlen, wlen) = word
      andalso (stop = wlen orelse not (isIdentChar (String.sub (text, stop - wlen - 1))))
    end

  fun listDirFiles (dirPath : string, onlyPl : bool, filePrefix : string, dirPrefix : string) : string list =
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
                else if not onlyPl orelse String.isSuffix ".pl" name then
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

  fun listLibraries (sess : ReplSession.session) : string list =
    let
      val share = #shareDir sess
      fun scanSub sub =
        let
          val dir = OS.Path.concat (share, sub)
          val d = OS.FileSys.openDir dir
          fun read acc =
            case OS.FileSys.readDir d of
              NONE => acc
            | SOME name =>
                if String.isSuffix ".pl" name then
                  let val stem = String.substring (name, 0, String.size name - 3) in
                    if stem = "boot" orelse stem = "iso_modules" then read acc
                    else read (stem :: acc)
                  end
                else read acc
        in
          (read [] before OS.FileSys.closeDir d)
          handle OS.SysErr _ => (OS.FileSys.closeDir d handle OS.SysErr _ => (); [])
        end
        handle OS.SysErr _ => []
    in
      sortUnique (scanSub "ext" @ scanSub "iso")
    end

  fun visiblePis (sess : ReplSession.session) : Wam.pi list =
    let
      val staticPis = WamInterp.allProcedures (#vm sess)
      val dynPis = PlDb.currentPredicates (#db (#env sess))
    in
      staticPis @ dynPis
    end

  fun piDisplayNames (sess : ReplSession.session, includeArity : bool, modFilter : string option) : string list =
    let
      val curMod = !(#typeInMod sess)
      val pis = visiblePis sess
      fun fmtPi (pi : Wam.pi) : string option =
        let val nm = #name pi in
          if String.isPrefix "$" nm then NONE
          else
            case modFilter of
              SOME m =>
                if #module pi = m then
                  SOME (if includeArity then nm ^ "/" ^ Int.toString (#arity pi) else nm)
                else NONE
            | NONE =>
                if includeArity then
                  if #module pi = "user" orelse #module pi = curMod then
                    SOME (nm ^ "/" ^ Int.toString (#arity pi))
                  else
                    SOME (#module pi ^ ":" ^ nm ^ "/" ^ Int.toString (#arity pi))
                else
                  if #module pi = "user" orelse #module pi = curMod orelse #module pi = "toplevel" then
                    SOME nm
                  else NONE
        end
    in
      sortUnique (List.mapPartial fmtPi pis)
    end

  fun allModuleNames (sess : ReplSession.session) : string list =
    let
      val pis = visiblePis sess
      val mods = List.map #module pis
    in
      sortUnique (List.filter (fn m => m <> "" andalso m <> "system") mods)
    end

  (* Check if cursor is inside an unclosed single-quoted atom `'...` on the current line. *)
  fun openSingleQuoteStart (text : string, cursor : int) : int option =
    let
      fun scan (i, inQ : int option) =
        if i >= cursor then inQ
        else
          let val c = String.sub (text, i) in
            case inQ of
              NONE =>
                if c = #"'" then scan (i + 1, SOME (i + 1))
                else scan (i + 1, NONE)
            | SOME _ =>
                if c = #"\\" andalso i + 1 < cursor then scan (i + 2, inQ)
                else if c = #"'" then
                  if i + 1 < cursor andalso String.sub (text, i + 1) = #"'" then scan (i + 2, inQ)
                  else scan (i + 1, NONE)
                else scan (i + 1, inQ)
          end
    in
      scan (0, NONE)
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
            ":keys" => {start = argStart, candidates = filterPrefix (pfx, ["emacs", "vi"])}
          | ":color" => {start = argStart, candidates = filterPrefix (pfx, ["always", "auto", "never"])}
          | ":ext" =>
              let
                val active = ReplSession.activeExtensions sess
                val pluses = List.map (fn e => "+" ^ e) RprologOptions.validExtensions
                val minuses = List.map (fn e => "-" ^ e) active
                val opts = ["iso", "swi"] @ pluses @ minuses
              in
                {start = argStart, candidates = filterPrefix (pfx, opts)}
              end
          | ":wam" =>
              {start = argStart, candidates = filterPrefix (pfx, piDisplayNames (sess, true, NONE))}
          | ":help" =>
              let
                val topics = [
                  "breakpoints", "clp", "clpb", "clpfd", "clpq", "clpr", "chr",
                  "commands", "consult", "dcg", "debug", "debugger", "dicts",
                  "flags", "format", "iso", "listing", "make", "modules",
                  "operators", "portray", "protocol", "rationals", "repl",
                  "spy", "statistics", "strings", "swi", "tabling", "time", "trace"
                ]
              in
                {start = argStart, candidates = filterPrefix (pfx, topics)}
              end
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
      (* 1. Leading `:command` or its arguments *)
      if first < cur andalso String.sub (text, first) = #":" then
        completeCommand (sess, text, cur, first)
      else
        (* 2. Inside single-quoted path `'...` *)
        case openSingleQuoteStart (text, cur) of
          SOME qStart =>
            let
              val typed = String.substring (text, qStart, cur - qStart)
              val {dir, file} = OS.Path.splitDirFile typed
              val beforeQ = skipSpacesBack (text, qStart - 1)
              val isDirOrLog =
                beforeQ > 0 andalso String.sub (text, beforeQ - 1) = #"("
                andalso let val fnEnd = skipSpacesBack (text, beforeQ - 1) in
                  endsWithIdent (text, fnEnd, "cd")
                  orelse endsWithIdent (text, fnEnd, "protocol")
                  orelse endsWithIdent (text, fnEnd, "working_directory")
                  orelse endsWithIdent (text, fnEnd, "open")
                end
              val cands = listDirFiles (dir, not isDirOrLog, file, dir)
            in
              {start = qStart, candidates = cands}
            end
        | NONE =>
            let
              fun wordStart i =
                if i > 0 andalso isIdentChar (String.sub (text, i - 1)) then wordStart (i - 1)
                else i
              val wStart = wordStart cur
              val prefix = String.substring (text, wStart, cur - wStart)
              val beforeWord = skipSpacesBack (text, wStart)
            in
              (* 3. `$Var` top-level binding completion *)
              if wStart > 0 andalso String.sub (text, wStart - 1) = #"$" then
                let
                  val bNames = List.map (fn (b : ReplSession.binding_entry) => #name b) (!(#varBindings sess))
                in
                  {start = wStart, candidates = filterPrefix (prefix, bNames)}
                end
              (* 4. `Mod:pred` module-qualified completion *)
              else if wStart > 1 andalso String.sub (text, wStart - 1) = #":" then
                let
                  val modEnd = wStart - 1
                  val modStart = wordStart modEnd
                  val modName = String.substring (text, modStart, modEnd - modStart)
                in
                  if modName <> "" then
                    {start = wStart, candidates = filterPrefix (prefix, piDisplayNames (sess, false, SOME modName))}
                  else
                    {start = cur, candidates = []}
                end
              (* 5. Inside `library(...)`, `set_prolog_flag(...)`, `spy(...)`, `listing(...)`, `edit(...)` *)
              else if beforeWord > 0 andalso String.sub (text, beforeWord - 1) = #"(" then
                let
                  val callEnd = skipSpacesBack (text, beforeWord - 1)
                in
                  if endsWithIdent (text, callEnd, "library") then
                    {start = wStart, candidates = filterPrefix (prefix, listLibraries sess)}
                  else if endsWithIdent (text, callEnd, "set_prolog_flag")
                          orelse endsWithIdent (text, callEnd, "current_prolog_flag") then
                    let val flags = List.map #1 (PlBuiltins.allFlags (#env sess)) in
                      {start = wStart, candidates = filterPrefix (prefix, flags)}
                    end
                  else if endsWithIdent (text, callEnd, "spy")
                          orelse endsWithIdent (text, callEnd, "nospy")
                          orelse endsWithIdent (text, callEnd, "listing")
                          orelse endsWithIdent (text, callEnd, "edit") then
                    let
                      fun piStart i =
                        if i > 0 andalso isPiChar (String.sub (text, i - 1)) then piStart (i - 1)
                        else i
                      val pStart = piStart cur
                      val pPrefix = String.substring (text, pStart, cur - pStart)
                    in
                      {start = pStart, candidates = filterPrefix (pPrefix, piDisplayNames (sess, true, NONE))}
                    end
                  else
                    (* General identifier inside parens *)
                    if prefix = "" then {start = cur, candidates = []}
                    else
                      let
                        val builtins = List.filter (fn b => not (String.isPrefix "$" b)) PlBuiltins.allBuiltinNames
                        val ops = List.map #name (PlOp.all (!(#opTable sess)))
                        val all = piDisplayNames (sess, false, NONE) @ builtins @ ops @ extraIsoGoalNames @ allModuleNames sess
                      in
                        {start = wStart, candidates = filterPrefix (prefix, all)}
                      end
                end
              else if prefix = "" then
                {start = cur, candidates = []}
              else
                (* 6. General goal position *)
                let
                  val builtins = List.filter (fn b => not (String.isPrefix "$" b)) PlBuiltins.allBuiltinNames
                  val ops = List.map #name (PlOp.all (!(#opTable sess)))
                  val all = piDisplayNames (sess, false, NONE) @ builtins @ ops @ extraIsoGoalNames @ allModuleNames sess
                in
                  {start = wStart, candidates = filterPrefix (prefix, all)}
                end
            end
    end

  fun hint (sess : ReplSession.session) (text : string) : string option =
    let val n = String.size text in
      if n = 0 then NONE
      else
        let val last = String.sub (text, n - 1) in
          if Char.isSpace last orelse last = #"." orelse last = #")" orelse last = #"]" then NONE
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
