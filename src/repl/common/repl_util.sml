(* Shared bottom-up REPL utilities reused across `rune-repl`, `rprolog`,
   `rscheme`, and `rlisp` (`D5`). *)
structure ReplUtil :> REPL_UTIL =
struct
  type span = int * int * string

  fun sortUnique (xs : string list) : string list =
    let
      val sorted = ListSort.sort String.compare xs
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup (x :: (rest as y :: _)) = if x = y then dedup rest else x :: dedup rest
    in
      dedup sorted
    end

  fun splitWords (s : string) : string list =
    let
      val n = String.size s
      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (s, i)) then skipWs (i + 1)
        else i
      fun readTok (i, inQ, acc) =
        if i >= n then (i, String.implode (List.rev acc))
        else
          let val c = String.sub (s, i) in
            if inQ then
              if c = #"\\" andalso i + 1 < n then
                readTok (i + 2, true, String.sub (s, i + 1) :: c :: acc)
              else if c = #"\"" then
                readTok (i + 1, false, c :: acc)
              else
                readTok (i + 1, true, c :: acc)
            else if Char.isSpace c then
              (i, String.implode (List.rev acc))
            else if c = #"\"" then
              readTok (i + 1, true, c :: acc)
            else
              readTok (i + 1, false, c :: acc)
          end
      fun go (i, acc) =
        let val start = skipWs i in
          if start >= n then List.rev acc
          else
            let val (next, tok) = readTok (start, false, []) in
              go (next, tok :: acc)
            end
        end
    in
      go (0, [])
    end

  fun stripQuotes (s : string) : string =
    let
      val t = Ascii.trim s
      val n = String.size t
    in
      if n >= 2 andalso String.sub (t, 0) = #"\"" andalso String.sub (t, n - 1) = #"\"" then
        String.substring (t, 1, n - 2)
      else
        t
    end

  fun fmtDurationMs (ms : IntInf.int) : string =
    let
      val zero = IntInf.fromInt 0
      val thousand = IntInf.fromInt 1000
      val ten = IntInf.fromInt 10
    in
      if IntInf.< (ms, zero) then IntInf.toString ms ^ " ms"
      else if IntInf.< (ms, thousand) then IntInf.toString ms ^ " ms"
      else
        let
          val secs = IntInf.div (ms, thousand)
          val centis = IntInf.div (IntInf.mod (ms, thousand), ten)
          val cStr = IntInf.toString centis
          val padded = if String.size cStr = 1 then "0" ^ cStr else cStr
        in
          IntInf.toString secs ^ "." ^ padded ^ " s"
        end
    end

  fun openDoubleQuoteStart (line : string, cursor : int) : int option =
    let
      val lim = Int.max (0, Int.min (String.size line, cursor))
      fun scan (i, inQ : int option) =
        if i >= lim then inQ
        else
          let val c = String.sub (line, i) in
            case inQ of
              NONE =>
                if c = #"\"" then scan (i + 1, SOME (i + 1))
                else if c = #";" then
                  let
                    fun skipLn j =
                      if j >= lim then lim
                      else if String.sub (line, j) = #"\n" then j + 1
                      else skipLn (j + 1)
                  in
                    scan (skipLn (i + 1), NONE)
                  end
                else scan (i + 1, NONE)
            | SOME _ =>
                if c = #"\\" andalso i + 1 < lim then scan (i + 2, inQ)
                else if c = #"\"" then scan (i + 1, NONE)
                else scan (i + 1, inQ)
          end
    in
      scan (0, NONE)
    end

  fun completePath {prefix : string, exts : string list} : string list =
    let
      val {dir, file} = OS.Path.splitDirFile prefix
      val dirPath = if dir = "" then "." else dir
      val d = OS.FileSys.openDir dirPath
      fun matchesExt name =
        List.null exts orelse List.exists (fn ext => String.isSuffix ext name) exts
      fun read acc =
        case OS.FileSys.readDir d of
          NONE => acc
        | SOME name =>
            if name = "." orelse name = ".." then read acc
            else if String.isPrefix "." name andalso not (String.isPrefix "." file) then read acc
            else if not (String.isPrefix file name) then read acc
            else
              let
                val full = if dir = "" then name else OS.Path.joinDirFile {dir = dir, file = name}
                val isD = (OS.FileSys.isDir full) handle OS.SysErr _ => false
              in
                if isD then read ((full ^ "/") :: acc)
                else if matchesExt name then read (full :: acc)
                else read acc
              end
    in
      sortUnique (read [] before OS.FileSys.closeDir d)
      handle OS.SysErr _ => (OS.FileSys.closeDir d handle OS.SysErr _ => (); [])
    end
    handle OS.SysErr _ => []
         | OS.Path.Path => []

  fun completeChoice (prefix : string, choices : string list) : string list =
    sortUnique (List.filter (fn s => String.isPrefix prefix s) choices)

  fun commonPrefix ([] : string list) : string = ""
    | commonPrefix (n :: ns) =
        List.foldl (fn (m, p) =>
                      let
                        val lp = String.size p
                        val lm = String.size m
                        fun same k =
                          if k < lp andalso k < lm andalso String.sub (p, k) = String.sub (m, k)
                          then same (k + 1)
                          else k
                      in
                        String.substring (p, 0, same 0)
                      end)
                   n ns

  fun ghostHint {prefix : string, candidates : string list} : string option =
    let
      val matched = List.filter (fn c => String.isPrefix prefix c) candidates
    in
      case matched of
        [] => NONE
      | [only] =>
          if String.size only > String.size prefix then
            SOME (String.extract (only, String.size prefix, NONE))
          else
            NONE
      | _ =>
          let val cp = commonPrefix matched in
            if String.size cp > String.size prefix andalso String.isPrefix prefix cp then
              SOME (String.extract (cp, String.size prefix, NONE))
            else
              NONE
          end
    end

  fun delimRole (depth : int) : string =
    if depth < 0 then "repl.bracket.bad"
    else
      case depth mod 4 of
        0 => "syn.punct"
      | 1 => "syn.type"
      | 2 => "syn.constructor"
      | _ => "syn.module"

  fun highlightCommandLine {line : string, prefix : char, validCmds : string list} : span list =
    let
      val n = String.size line
      fun skipWs i =
        if i < n andalso Char.isSpace (String.sub (line, i)) then skipWs (i + 1)
        else i
      fun skipNonWs i =
        if i < n andalso not (Char.isSpace (String.sub (line, i))) then skipNonWs (i + 1)
        else i
      fun skipQuoted i =
        if i >= n then n
        else
          let val c = String.sub (line, i) in
            if c = #"\\" andalso i + 1 < n then skipQuoted (i + 2)
            else if c = #"\"" then i + 1
            else skipQuoted (i + 1)
          end
      val cmdStart = skipWs 0
    in
      if cmdStart >= n orelse String.sub (line, cmdStart) <> prefix then []
      else
        let
          val cmdStop = skipNonWs cmdStart
          val cmd = Ascii.toLower (String.substring (line, cmdStart, cmdStop - cmdStart))
          val cmdValid =
            List.null validCmds
            orelse List.exists (fn c => String.isPrefix cmd (Ascii.toLower c)) validCmds
          val cmdRole = if cmdValid then "syn.keyword" else "syn.error"
          val acc0 = [(cmdStart, cmdStop, cmdRole)]
          fun scanArgs (i, acc) =
            let val s = skipWs i in
              if s >= n then List.rev acc
              else if String.sub (line, s) = #"\"" then
                let val e = skipQuoted (s + 1) in
                  scanArgs (e, (s, e, "syn.string") :: acc)
                end
              else
                let
                  val e = skipNonWs s
                  val w = String.substring (line, s, e - s)
                  val role =
                    if String.isPrefix "+" w orelse String.isPrefix "-" w then "syn.operator"
                    else if String.isPrefix "\"" w then "syn.string"
                    else if CharVector.all Char.isDigit w then "syn.number"
                    else "syn.type"
                in
                  scanArgs (e, (s, e, role) :: acc)
                end
            end
        in
          scanArgs (cmdStop, acc0)
        end
    end
end
