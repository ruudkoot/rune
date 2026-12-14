(* Scheme source positions and spans across UTF-8 source buffers
   (docs/plans/language/scheme.md, M4).

   Every token, spanned datum, and lexical/read error carries a `span`
   with 1-based line and column (counting Unicode code points) and
   0-based byte offsets.

   Area: Languages *)
signature SCM_SOURCE =
sig
  (* ---- Positions and spans ---- *)

  (* A source position with file name, 1-based `line` and `col`, and
     0-based byte `offset`. *)
  type pos = {file : string, line : int, col : int, offset : int}

  (* A source range from `start` (inclusive) to `stop` (exclusive). *)
  type span = {start : pos, stop : pos}

  (* Empty synthetic position. *)
  val noPos : pos

  (* Empty synthetic span used when no source location is available. *)
  val noSpan : span

  (* `isNoSpan sp` is `true` iff `sp` is the empty synthetic span. *)
  val isNoSpan : span -> bool

  (* `makePos {file, line, col, offset}` constructs a source position. *)
  val makePos : {file : string, line : int, col : int, offset : int} -> pos

  (* `makeSpan (start, stop)` constructs a span from `start` to `stop`. *)
  val makeSpan : pos * pos -> span

  (* `join (a, b)` is the minimal span covering both `a` and `b`.

     When either span is `noSpan`, the other is returned. *)
  val join : span * span -> span

  (* `formatPos p` formats `p` as `FILE:LINE:COL`, or `LINE:COL` when
     the file name is empty. *)
  val formatPos : pos -> string

  (* `formatSpan sp` formats `sp` as `FILE:LINE:COL`, or `"<unknown>"`
     for `noSpan`. *)
  val formatSpan : span -> string
end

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
