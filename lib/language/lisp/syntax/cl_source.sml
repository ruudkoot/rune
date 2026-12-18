(* Common Lisp source spans and diagnostic formatting.

   Implements: CL_SOURCE *)
structure ClSource :> CL_SOURCE =
struct
  type pos = {file : string, line : int, col : int}
  type span = {file : string, line : int, col : int, endLine : int, endCol : int}

  val noSpan : span = {file = "", line = 0, col = 0, endLine = 0, endCol = 0}

  fun isNoSpan ({file, line, col, endLine, endCol} : span) : bool =
    file = "" andalso line = 0 andalso col = 0 andalso endLine = 0 andalso endCol = 0

  fun makeSpan (sp : span) : span = sp

  fun fromPositions (start : pos, stop : pos) : span =
    {
      file = if #file start <> "" then #file start else #file stop,
      line = #line start,
      col = #col start,
      endLine = #line stop,
      endCol = #col stop
    }

  fun cmpStart (a : span, b : span) : order =
    case Int.compare (#line a, #line b) of
      EQUAL => Int.compare (#col a, #col b)
    | ord => ord

  fun cmpEnd (a : span, b : span) : order =
    case Int.compare (#endLine a, #endLine b) of
      EQUAL => Int.compare (#endCol a, #endCol b)
    | ord => ord

  fun join (a : span, b : span) : span =
    if isNoSpan a then b
    else if isNoSpan b then a
    else
      let
        val (sLine, sCol) =
          case cmpStart (a, b) of
            GREATER => (#line b, #col b)
          | _ => (#line a, #col a)
        val (eLine, eCol) =
          case cmpEnd (a, b) of
            LESS => (#endLine b, #endCol b)
          | _ => (#endLine a, #endCol a)
        val f = if #file a <> "" then #file a else #file b
      in
        {file = f, line = sLine, col = sCol, endLine = eLine, endCol = eCol}
      end

  fun escapeFile (s : string) : string =
    String.translate
      (fn c =>
        let val n = Char.ord c in
          if n < 32 orelse n = 127 then
            "\\x" ^ Int.fmt StringCvt.HEX n ^ ";"
          else String.str c
        end)
      s

  fun formatSpan (sp : span) : string =
    if isNoSpan sp then "<unknown>"
    else if #file sp = "" then
      Int.toString (#line sp) ^ ":" ^ Int.toString (#col sp)
    else
      escapeFile (#file sp) ^ ":" ^ Int.toString (#line sp) ^ ":" ^ Int.toString (#col sp)

  fun formatRange (sp : span) : string =
    if isNoSpan sp then "<unknown>"
    else
      let
        val prefix = formatSpan sp
      in
        if #endLine sp = #line sp andalso #endCol sp = #col sp then prefix
        else if #endLine sp = #line sp then prefix ^ "-" ^ Int.toString (#endCol sp)
        else prefix ^ "-" ^ Int.toString (#endLine sp) ^ ":" ^ Int.toString (#endCol sp)
      end

  fun formatDiagnostic (sp : span, kind : string, msg : string) : string =
    formatSpan sp ^ ": " ^ kind ^ ": " ^ msg

  fun toCoreSpan (sp : span) : {file : string, line : int, col : int} =
    {file = #file sp, line = #line sp, col = #col sp}
end
