(* Implements: SCM_SOURCE *)
structure ScmSource :> SCM_SOURCE =
struct
  type pos = {file : string, line : int, col : int, offset : int}
  type span = {start : pos, stop : pos}

  val noPos : pos = {file = "", line = 0, col = 0, offset = 0}
  val noSpan : span = {start = noPos, stop = noPos}

  fun isNoPos ({file, line, col, offset} : pos) : bool =
    file = "" andalso line = 0 andalso col = 0 andalso offset = 0

  fun isNoSpan ({start, stop} : span) : bool =
    isNoPos start andalso isNoPos stop

  fun makePos (p : pos) : pos = p
  fun makeSpan (start : pos, stop : pos) : span = {start = start, stop = stop}

  fun join (a : span, b : span) : span =
    if isNoSpan a then b
    else if isNoSpan b then a
    else
      let
        val start =
          if #offset (#start a) <= #offset (#start b) then #start a else #start b
        val stop =
          if #offset (#stop a) >= #offset (#stop b) then #stop a else #stop b
      in
        {start = start, stop = stop}
      end

  fun escapeName (s : string) : string =
    String.translate
      (fn c =>
        let val n = Char.ord c in
          if n < 32 orelse n = 127 then
            "\\x" ^ Int.fmt StringCvt.HEX n ^ ";"
          else String.str c
        end)
      s

  fun formatPos (p : pos) : string =
    if isNoPos p then "<unknown>"
    else if #file p = "" then
      Int.toString (#line p) ^ ":" ^ Int.toString (#col p)
    else
      escapeName (#file p) ^ ":" ^ Int.toString (#line p) ^ ":" ^ Int.toString (#col p)

  fun formatSpan (sp : span) : string =
    if isNoSpan sp then "<unknown>"
    else formatPos (#start sp)
end
