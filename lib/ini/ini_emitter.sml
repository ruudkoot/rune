(* Dialect-aware INI formatting & value escaping helpers shared by IniStream,
   Ini, IniBuild, and IniDoc (docs/plans/lib/ini.md, M3/M5). *)
structure IniEmitter =
struct
  fun serErr (code, msg) =
    raise IniPos.IniError {
      category = IniPos.Serialization,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = NONE
    }

  (* Split text into physical lines on CRLF, LF, or bare CR. *)
  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun loop (i, start, acc) =
        if i >= n then List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then
              let
                val line = String.substring (s, start, i - start)
                val next = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in
                loop (next, next, line :: acc)
              end
            else if c = #"\n" then
              let val line = String.substring (s, start, i - start)
              in loop (i + 1, i + 1, line :: acc) end
            else loop (i + 1, start, acc)
          end
    in
      loop (0, 0, [])
    end

  fun hasControlBreak (s : string) : bool =
    CharVector.exists (fn c => c = #"\n" orelse c = #"\r" orelse c = #"\000") s

  fun validateKeyWith (dial : IniConfig.dialect, delims : char list, commentPfxs : char list,
                       key : string, arrayKey : IniLexer.array_key option) : unit =
    let
      val () = IniInput.validateUtf8 (NONE, key)
      val n = String.size key
      val () =
        if n = 0 then serErr ("SE05", "entry key cannot be empty")
        else if hasControlBreak key then serErr ("SE05", "entry key cannot contain newline or NUL")
        else if IniLexer.isHspace (String.sub (key, 0)) orelse IniLexer.isHspace (String.sub (key, n - 1)) then
          serErr ("SE05", "entry key cannot have leading or trailing whitespace: " ^ key)
        else if String.sub (key, 0) = #"[" orelse IniLexer.charIn (String.sub (key, 0), commentPfxs) then
          serErr ("SE05", "entry key cannot start with '[' or comment prefix: " ^ key)
        else if CharVector.exists (fn c => IniLexer.charIn (c, delims)) key then
          serErr ("SE05", "entry key cannot contain delimiter character: " ^ key)
        else ()
      val () =
        case dial of
          IniConfig.Freedesktop =>
            if IniLexer.validateFreedesktopKey key then ()
            else serErr ("SE05", "invalid Freedesktop key name: " ^ key)
        | IniConfig.Git =>
            if IniLexer.isGitKeyFirstChar (String.sub (key, 0)) andalso CharVector.all IniLexer.isGitKeyChar key then ()
            else serErr ("SE05", "invalid Git key name: " ^ key)
        | _ => ()
      val () =
        case arrayKey of
          SOME (IniLexer.ArrayAssoc sub) =>
            (IniInput.validateUtf8 (NONE, sub);
             if hasControlBreak sub orelse CharVector.exists (fn c => c = #"]" orelse IniLexer.charIn (c, delims)) sub then
               serErr ("SE05", "invalid array key subscript: " ^ sub)
             else ())
        | _ => ()
    in
      ()
    end

  fun validateKeyForConfig (cfg : IniConfig.config, key : string, arrayKey : IniLexer.array_key option) : unit =
    validateKeyWith (IniConfig.dialectOf cfg, IniConfig.delimitersOf cfg, IniConfig.commentPrefixesOf cfg, key, arrayKey)

  fun validateKey (opts : IniConfig.emit_config, key : string, arrayKey : IniLexer.array_key option) : unit =
    let
      val baseCfg = IniConfig.preset (#dialect opts)
      val delims =
        let val ds = IniConfig.delimitersOf baseCfg
        in if IniLexer.charIn (#delimiter opts, ds) then ds else #delimiter opts :: ds end
      val pfxs =
        let val ps = IniConfig.commentPrefixesOf baseCfg
        in if IniLexer.charIn (#commentPrefix opts, ps) then ps else #commentPrefix opts :: ps end
    in
      validateKeyWith (#dialect opts, delims, pfxs, key, arrayKey)
    end

  fun formatSectionHeader (opts : IniConfig.emit_config, name : string, subOpt : string option) : string =
    let
      val () = IniInput.validateUtf8 (NONE, name)
    in
      case subOpt of
        NONE =>
          (case #dialect opts of
             IniConfig.Freedesktop =>
               if String.size name = 0 orelse not (CharVector.all IniLexer.isFreedesktopGroupChar name) then
                 serErr ("SE01", "invalid Freedesktop group name: " ^ name)
               else "[" ^ name ^ "]"
           | IniConfig.Git =>
               if String.size name = 0
                  orelse not (CharVector.all IniLexer.isGitSectionChar name)
                  orelse String.sub (name, 0) = #"."
                  orelse String.sub (name, String.size name - 1) = #"." then
                 serErr ("SE02", "invalid Git section name: " ^ name)
               else "[" ^ name ^ "]"
           | IniConfig.EditorConfig =>
               if hasControlBreak name then
                 serErr ("SE02", "section name cannot contain newline or NUL")
               else "[" ^ name ^ "]"
           | IniConfig.Strict =>
               if String.size name = 0 orelse hasControlBreak name orelse CharVector.exists (fn c => c = #"]") name then
                 serErr ("SE02", "invalid strict section name: " ^ name)
               else "[" ^ name ^ "]"
           | IniConfig.Python =>
               if String.size name = 0 orelse hasControlBreak name orelse CharVector.exists (fn c => c = #"]") name then
                 serErr ("SE02", "invalid Python section name: " ^ name)
               else "[" ^ name ^ "]"
           | _ =>
               if hasControlBreak name orelse CharVector.exists (fn c => c = #"]") name then
                 serErr ("SE02", "section name cannot contain ']', newline, or NUL")
               else "[" ^ name ^ "]")
      | SOME sub =>
          let
            val () = IniInput.validateUtf8 (NONE, sub)
            val () =
              if String.size name = 0 orelse hasControlBreak name
                 orelse CharVector.exists (fn c => c = #"]" orelse c = #"\"" orelse c = #"." orelse IniLexer.isHspace c) name then
                serErr ("SE02", "invalid section name for subsection header: " ^ name)
              else if #dialect opts = IniConfig.Git andalso not (CharVector.all IniLexer.isGitSectionChar name) then
                serErr ("SE02", "invalid Git section name: " ^ name)
              else ()
            val buf = CharBuf.new 64
            val () = CharBuf.pushChar (buf, #"[")
            val () = CharBuf.pushString (buf, name)
            val () = CharBuf.pushString (buf, " \"")
            val n = String.size sub
            fun loop i =
              if i >= n then ()
              else
                let val c = String.sub (sub, i)
                in
                  if c = #"\n" orelse c = #"\r" orelse c = #"\000" then
                    serErr ("SE03", "subsection name cannot contain newline or NUL")
                  else if c = #"\"" then (CharBuf.pushString (buf, "\\\""); loop (i + 1))
                  else if c = #"\\" then (CharBuf.pushString (buf, "\\\\"); loop (i + 1))
                  else (CharBuf.pushChar (buf, c); loop (i + 1))
                end
            val () = loop 0
            val () = CharBuf.pushString (buf, "\"]")
          in
            CharBuf.toString buf
          end
    end

  fun escapeDoubleQuoted (s : string, isGit : bool) : string =
    let
      val buf = CharBuf.new 64
      val () = CharBuf.pushChar (buf, #"\"")
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (case c of
               #"\\" => CharBuf.pushString (buf, "\\\\")
             | #"\"" => CharBuf.pushString (buf, "\\\"")
             | #"\n" => CharBuf.pushString (buf, "\\n")
             | #"\t" => CharBuf.pushString (buf, "\\t")
             | #"\008" => if isGit then CharBuf.pushString (buf, "\\b") else CharBuf.pushChar (buf, c)
             | #"\r" => if isGit then serErr ("SE04", "CR byte not supported in Git value") else CharBuf.pushString (buf, "\\r")
             | #"\000" => if isGit then serErr ("SE04", "NUL byte not supported in Git value") else CharBuf.pushString (buf, "\\0")
             | _ => CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun escapeFreedesktop (s : string) : string =
    let
      val buf = CharBuf.new 64
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (if c = #"\000" then serErr ("SE04", "NUL byte not supported in Freedesktop value")
             else if i = 0 andalso c = #" " then CharBuf.pushString (buf, "\\s")
             else
               case c of
                 #"\\" => CharBuf.pushString (buf, "\\\\")
               | #"\n" => CharBuf.pushString (buf, "\\n")
               | #"\t" => CharBuf.pushString (buf, "\\t")
               | #"\r" => CharBuf.pushString (buf, "\\r")
               | _ => CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
      val () = loop 0
    in
      CharBuf.toString buf
    end

  fun needsGitQuote (s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else
        IniLexer.isHspace (String.sub (s, 0))
        orelse IniLexer.isHspace (String.sub (s, n - 1))
        orelse CharVector.exists (fn c => c = #"#" orelse c = #";" orelse c = #"\"" orelse c = #"\\"
                                          orelse c = #"\n" orelse c = #"\r" orelse c = #"\t"
                                          orelse c = #"\008" orelse c = #"\000") s
    end

  fun needsStandardQuote (s : string) : bool =
    let
      val n = String.size s
    in
      if n = 0 then false
      else
        IniLexer.isHspace (String.sub (s, 0))
        orelse IniLexer.isHspace (String.sub (s, n - 1))
        orelse String.sub (s, 0) = #"\""
        orelse String.sub (s, 0) = #"'"
        orelse CharVector.exists (fn c => c = #"\n" orelse c = #"\r" orelse c = #";" orelse c = #"\000") s
    end

  fun formatPythonValue (opts : IniConfig.emit_config, s : string) : string =
    let
      val () =
        if CharVector.exists (fn c => c = #"\r" orelse c = #"\000") s then
          serErr ("SE06", "Python INI value cannot contain bare CR or NUL")
        else ()
      val eol = #lineEnding opts
      val contIndent = #indent opts ^ "  "
      val lines = String.fields (fn c => c = #"\n") s
    in
      case lines of
        [] => ""
      | [one] => one
      | first :: rest =>
          String.concatWith (eol ^ contIndent) (first :: rest)
    end

  fun formatValue (opts : IniConfig.emit_config, v : string) : string =
    let
      val () = IniInput.validateUtf8 (NONE, v)
    in
      case #dialect opts of
        IniConfig.Freedesktop => escapeFreedesktop v
      | IniConfig.Git =>
          if #quoteValues opts orelse needsGitQuote v then escapeDoubleQuoted (v, true) else v
      | IniConfig.Python => formatPythonValue (opts, v)
      | IniConfig.Php =>
          if #quoteValues opts orelse needsStandardQuote v then escapeDoubleQuoted (v, false) else v
      | IniConfig.Strict =>
          if #quoteValues opts orelse needsStandardQuote v then escapeDoubleQuoted (v, false) else v
      | IniConfig.Windows =>
          if hasControlBreak v then
            serErr ("SE06", "Windows INI value cannot contain newline or NUL")
          else
            let
              val n = String.size v
              val hasOuterD = n >= 2 andalso String.sub (v, 0) = #"\"" andalso String.sub (v, n - 1) = #"\""
              val hasOuterS = n >= 2 andalso String.sub (v, 0) = #"'" andalso String.sub (v, n - 1) = #"'"
              val hasEdgeWs = n > 0 andalso (IniLexer.isHspace (String.sub (v, 0)) orelse IniLexer.isHspace (String.sub (v, n - 1)))
            in
              if hasOuterD then "'" ^ v ^ "'"
              else if #quoteValues opts orelse hasEdgeWs orelse hasOuterS then "\"" ^ v ^ "\""
              else v
            end
      | IniConfig.Systemd =>
          if CharVector.exists (fn c => c = #"\r" orelse c = #"\000") v then
            serErr ("SE06", "systemd INI value cannot contain bare CR or NUL")
          else
            let
              val lines = String.fields (fn c => c = #"\n") v
              val () =
                if List.exists IniLexer.hasTrailingContinuationBackslash lines then
                  serErr ("SE06", "systemd INI value line cannot end with unescaped trailing '\\'")
                else ()
            in
              String.concatWith (" \\" ^ #lineEnding opts ^ "  ") lines
            end
      | _ =>
          if #quoteValues opts then escapeDoubleQuoted (v, false)
          else if hasControlBreak v then
            serErr ("SE06", "raw INI value cannot contain newline or NUL")
          else v
    end

  fun formatKeyWithArray (key : string, arrayKey : IniLexer.array_key option) : string =
    case arrayKey of
      NONE => key
    | SOME IniLexer.ArrayPush => key ^ "[]"
    | SOME (IniLexer.ArrayAssoc sub) => key ^ "[" ^ sub ^ "]"

  fun formatEntryLine (opts : IniConfig.emit_config,
                       key : string,
                       arrayKey : IniLexer.array_key option,
                       delimOpt : char option,
                       valOpt : string option) : string =
    let
      val () = validateKey (opts, key, arrayKey)
      val kStr = formatKeyWithArray (key, arrayKey)
      val ind = #indent opts
    in
      case valOpt of
        NONE => ind ^ kStr
      | SOME v =>
          let
            val d = Option.getOpt (delimOpt, #delimiter opts)
            val sep =
              if #spaceAroundDelimiter opts then " " ^ String.str d ^ " "
              else String.str d
            val vStr = formatValue (opts, v)
          in
            if String.size vStr = 0 andalso #spaceAroundDelimiter opts then
              ind ^ kStr ^ " " ^ String.str d
            else
              ind ^ kStr ^ sep ^ vStr
          end
    end
end
