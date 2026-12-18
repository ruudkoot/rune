(* Package-aware Tab completion and inline hints for the rlisp REPL
   (docs/plans/language/lisp.md, D13 and M29).

   Completes `,commands` and their arguments, filesystem paths inside
   `"..."`/`#P"..."` strings and `,load`/`,compile-file`/`,cd`, package
   names for `,in-package`, `:keywords`, package-qualified `pkg:ext` /
   `pkg::int` symbols, accessible symbols in `*package*`, and active frame
   locals when inspecting inside the debugger. *)
structure ReplComplete =
struct
  structure P = ClPackage

  val commandList : string list = [
    ",a", ",abort", ",apropos", ",backtrace", ",bt", ",c", ",cd", ",cf",
    ",clear", ",color", ",compile-file", ",continue", ",core", ",describe",
    ",disassemble", ",down", ",eval", ",exit", ",expand", ",expand1",
    ",ext", ",features", ",frame", ",h", ",help", ",in-package", ",inspect",
    ",keys", ",load", ",locals", ",macroexpand", ",macroexpand1", ",me",
    ",me1", ",package", ",pkg", ",pwd", ",q", ",quit", ",r", ",restart",
    ",restarts", ",source", ",stats", ",step", ",time", ",trace", ",untrace",
    ",up"
  ]

  val helpTopics : string list = [
    "abort", "apropos", "backtrace", "bt", "cd", "clear", "color",
    "commands", "compile-file", "continue", "core", "describe",
    "disassemble", "down", "eval", "expand", "ext", "features", "frame",
    "help", "in-package", "inspect", "keys", "load", "locals",
    "macroexpand", "macroexpand1", "pkg", "pwd", "quit", "restart",
    "restarts", "source", "stats", "step", "time", "trace", "untrace", "up"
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
    andalso c <> #"\"" andalso c <> #";"
    andalso c <> #"'" andalso c <> #"`" andalso c <> #","

  fun skipSpacesFwd (text : string, i : int, n : int) : int =
    if i < n andalso Char.isSpace (String.sub (text, i)) then skipSpacesFwd (text, i + 1, n)
    else i

  fun isLispFile (name : string) : bool =
    String.isSuffix ".lisp" name
    orelse String.isSuffix ".lsp" name
    orelse String.isSuffix ".cl" name
    orelse String.isSuffix ".asd" name

  fun listDirFiles (dirPath : string, onlyLisp : bool, onlyDirs : bool,
                    filePrefix : string, dirPrefix : string) : string list =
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
                else if not onlyDirs andalso (not onlyLisp orelse isLispFile name) then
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

  fun completePath (typed : string, onlyLisp : bool, onlyDirs : bool) : string list =
    let
      val {dir, file} = OS.Path.splitDirFile typed
    in
      listDirFiles (dir, onlyLisp, onlyDirs, file, dir)
    end

  fun matchCaseStyle (typed : string, symName : string) : string =
    let
      val hasLower = CharVector.exists Char.isLower typed
      val hasUpper = CharVector.exists Char.isUpper typed
    in
      if hasLower andalso not hasUpper then String.map Char.toLower symName
      else symName
    end

  fun packageNames (sess : ReplSession.session) : string list =
    let
      val reg = ReplSession.pkgRegistry sess
      val curPkg = ReplSession.currentPackage sess
      val pkgs = P.listAllPackages reg
      val globalNms =
        List.concat (List.map (fn p =>
          (case P.packageName p of SOME nm => [nm] | NONE => [])
          @ P.packageNicknames p) pkgs)
      val localNms =
        List.map #1 (P.packageLocalNicknames (reg, curPkg))
    in
      sortUnique (globalNms @ localNms)
    end

  fun accessibleSymbolsInPkg (pkg : P.package) : ClSym.sym list =
    let
      val pres = List.map #1 (P.presentSymbols pkg)
      val inh = P.inheritedSymbols pkg
    in
      pres @ inh
    end

  fun findDoubleColon (s : string) : int option =
    let
      val n = String.size s
      fun go i =
        if i + 1 >= n then NONE
        else if String.sub (s, i) = #":" andalso String.sub (s, i + 1) = #":" then SOME i
        else go (i + 1)
    in
      go 0
    end

  fun findSingleColon (s : string) : int option =
    let
      val n = String.size s
      fun go i =
        if i >= n then NONE
        else if String.sub (s, i) = #":" then SOME i
        else go (i + 1)
    in
      go 0
    end

  fun completeSymbol (sess : ReplSession.session, localNames : string list, prefix : string) : string list =
    let
      val reg = ReplSession.pkgRegistry sess
      val curPkg = ReplSession.currentPackage sess
      val upPrefix = String.map Char.toUpper prefix
    in
      if String.isPrefix ":" prefix then
        let
          val kwPkg = P.keywordPackage reg
          val typed = String.extract (prefix, 1, NONE)
          val upTyped = String.map Char.toUpper typed
          val syms = P.externalSymbols kwPkg
          val matched =
            List.mapPartial (fn s =>
              let val nm = ClSym.name s in
                if String.isPrefix upTyped (String.map Char.toUpper nm) then
                  SOME (":" ^ matchCaseStyle (typed, nm))
                else NONE
              end) syms
        in
          sortUnique matched
        end
      else
        case findDoubleColon prefix of
          SOME idx =>
            let
              val pkgPart = String.substring (prefix, 0, idx)
              val symPart = String.extract (prefix, idx + 2, NONE)
              val upPkg = String.map Char.toUpper pkgPart
              val upSym = String.map Char.toUpper symPart
            in
              case P.findPackageIn (reg, curPkg, upPkg) of
                NONE => []
              | SOME pkg =>
                  let
                    val syms = accessibleSymbolsInPkg pkg
                    val matched =
                      List.mapPartial (fn s =>
                        let val nm = ClSym.name s in
                          if String.isPrefix upSym (String.map Char.toUpper nm) then
                            SOME (pkgPart ^ "::" ^ matchCaseStyle (symPart, nm))
                          else NONE
                        end) syms
                  in
                    sortUnique matched
                  end
            end
        | NONE =>
            case findSingleColon prefix of
              SOME idx =>
                let
                  val pkgPart = String.substring (prefix, 0, idx)
                  val symPart = String.extract (prefix, idx + 1, NONE)
                  val upPkg = String.map Char.toUpper pkgPart
                  val upSym = String.map Char.toUpper symPart
                in
                  case P.findPackageIn (reg, curPkg, upPkg) of
                    NONE => []
                  | SOME pkg =>
                      let
                        val syms = P.externalSymbols pkg
                        val matched =
                          List.mapPartial (fn s =>
                            let val nm = ClSym.name s in
                              if String.isPrefix upSym (String.map Char.toUpper nm) then
                                SOME (pkgPart ^ ":" ^ matchCaseStyle (symPart, nm))
                              else NONE
                            end) syms
                      in
                        sortUnique matched
                      end
                end
            | NONE =>
                let
                  val syms = accessibleSymbolsInPkg curPkg
                  val fromPkg =
                    List.mapPartial (fn s =>
                      let val nm = ClSym.name s in
                        if String.isPrefix upPrefix (String.map Char.toUpper nm) then
                          SOME (matchCaseStyle (prefix, nm))
                        else NONE
                      end) syms
                  val fromUser =
                    List.mapPartial (fn nm =>
                      if String.isPrefix upPrefix (String.map Char.toUpper nm) then
                        SOME (matchCaseStyle (prefix, nm))
                      else NONE) (!(#userBoundNames sess) @ localNames)
                in
                  sortUnique (fromPkg @ fromUser)
                end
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

  fun completeCommand (sess : ReplSession.session, localNames : string list,
                       text : string, cursor : int, first : int)
                      : {start : int, candidates : string list} =
    let
      fun findEnd i =
        if i < cursor andalso not (Char.isSpace (String.sub (text, i))) then findEnd (i + 1)
        else i
      val cmdEnd = findEnd first
    in
      if cmdEnd >= cursor then
        let val pfx = String.substring (text, first, cursor - first) in
          {start = first, candidates = filterPrefix (pfx, commandList)}
        end
      else
        let
          val cmd = String.map Char.toLower (String.substring (text, first, cmdEnd - first))
          val argStart =
            let
              fun back j =
                if j > cmdEnd andalso not (Char.isSpace (String.sub (text, j - 1))) then back (j - 1)
                else j
            in back cursor end
          val pfx = String.substring (text, argStart, cursor - argStart)
        in
          if cmd = ",load" orelse cmd = ",compile-file" orelse cmd = ",cf" then
            let
              val (startPos, typed) =
                if String.isPrefix "\"" pfx then (argStart + 1, String.extract (pfx, 1, NONE))
                else (argStart, pfx)
            in
              {start = startPos, candidates = completePath (typed, true, false)}
            end
          else if cmd = ",cd" then
            let
              val (startPos, typed) =
                if String.isPrefix "\"" pfx then (argStart + 1, String.extract (pfx, 1, NONE))
                else (argStart, pfx)
            in
              {start = startPos, candidates = completePath (typed, false, true)}
            end
          else if cmd = ",in-package" orelse cmd = ",pkg" orelse cmd = ",package" then
            let
              val (startPos, typed) =
                if String.isPrefix "\"" pfx then (argStart + 1, String.extract (pfx, 1, NONE))
                else if String.isPrefix ":" pfx then (argStart + 1, String.extract (pfx, 1, NONE))
                else (argStart, pfx)
              val up = String.map Char.toUpper typed
              val matches =
                List.mapPartial (fn nm =>
                  if String.isPrefix up (String.map Char.toUpper nm) then
                    SOME (matchCaseStyle (typed, nm))
                  else NONE) (packageNames sess)
            in
              {start = startPos, candidates = sortUnique matches}
            end
          else if cmd = ",keys" then
            {start = argStart, candidates = filterPrefix (pfx, ["emacs", "vi"])}
          else if cmd = ",color" then
            {start = argStart, candidates = filterPrefix (pfx, ["always", "auto", "never"])}
          else if cmd = ",help" orelse cmd = ",h" then
            {start = argStart, candidates = filterPrefix (pfx, helpTopics)}
          else if cmd = ",ext" then
            {start = argStart, candidates = filterPrefix (pfx, ["mop", "gray-streams", "pln", "extensible-sequences", "os", "modern", "none"])}
          else if cmd = ",untrace" then
            let
              val traced = List.map ClCore.funNameToString (ClInterp.tracedFuns (ReplSession.currentVm sess))
              val up = String.map Char.toUpper pfx
            in
              {start = argStart,
               candidates = sortUnique (List.filter (fn s => String.isPrefix up (String.map Char.toUpper s)) traced)}
            end
          else if cmd = ",trace" orelse cmd = ",macroexpand" orelse cmd = ",macroexpand1"
                  orelse cmd = ",me" orelse cmd = ",me1" orelse cmd = ",expand"
                  orelse cmd = ",expand1" orelse cmd = ",core" orelse cmd = ",describe"
                  orelse cmd = ",inspect" orelse cmd = ",disassemble" orelse cmd = ",time"
                  orelse cmd = ",step" orelse cmd = ",eval"
          then
            let
              fun wordStart i =
                if i > cmdEnd andalso isIdentChar (String.sub (text, i - 1)) then wordStart (i - 1)
                else i
              val wStart = wordStart cursor
              val wPfx = String.substring (text, wStart, cursor - wStart)
            in
              if wPfx = "" then {start = cursor, candidates = []}
              else {start = wStart, candidates = completeSymbol (sess, localNames, wPfx)}
            end
          else
            {start = cursor, candidates = []}
        end
    end

  fun completeWithLocals (sess : ReplSession.session, localNames : string list)
                         (text : string, cursor : int)
                         : {start : int, candidates : string list} =
    let
      val n = String.size text
      val cur = Int.max (0, Int.min (n, cursor))
      val first = skipSpacesFwd (text, 0, cur)
    in
      if first < cur andalso String.sub (text, first) = #"," then
        completeCommand (sess, localNames, text, cur, first)
      else
        case openDoubleQuoteStart (text, cur) of
          SOME qStart =>
            let val typed = String.substring (text, qStart, cur - qStart) in
              {start = qStart, candidates = completePath (typed, false, false)}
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
              else {start = wStart, candidates = completeSymbol (sess, localNames, prefix)}
            end
    end

  fun complete (sess : ReplSession.session) (text : string, cursor : int)
               : {start : int, candidates : string list} =
    completeWithLocals (sess, []) (text, cursor)

  fun hint (sess : ReplSession.session) (text : string) : string option =
    let val n = String.size text in
      if n = 0 then NONE
      else
        let val last = String.sub (text, n - 1) in
          if Char.isSpace last orelse last = #")" orelse last = #"\"" then NONE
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
