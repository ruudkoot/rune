(* A terminal emulated in memory: what a screen shows after a program has
   written to it, for testing what a program draws without a terminal.

   It knows what a line editor writes: text, with grapheme clusters as wide
   as the width policy says and wide clusters wrapped whole; carriage return,
   newline (which scrolls within the scroll region), backspace and tab;
   ECMA-48 cursor movements (CUU, CUD, CUF, CUB, CNL, CPL, CHA, VPA, CUP,
   HVP, DECSC/DECRC), editing and scrolling (EL, ED, ICH, DCH, ECH, IL, DL,
   SU, SD, DECSTBM, IND, RI, NEL, RIS), SGR (including ITU T.416 colon
   forms), and xterm's pending wrap. Modes (bracketed paste 2004, hidden
   cursor 25, alternate screen 47/1047/1049) are supported; OSC/DCS/SOS/PM/APC
   control strings and 8-bit C1 controls are consumed through their
   terminators across writes without putting payload text on screen.

   Area: Text and terminals *)
signature EMULATOR =
sig
  (* A cell of the screen: the cluster it shows (" " when blank, "" for
     the right half of a wide cluster) and its style. *)
  type cell = {text : string, style : Style.style}

  (* A screen and its cursor. *)
  type screen

  (* `new {columns, rows, policy}` is a blank screen of that size with the
     cursor at its top left, measuring clusters by `policy`.

     Dimensions must be positive.

     Raises: `Size` when `columns < 1` or `rows < 1`.

     Example: `cursor (new {columns = 80, rows = 24, policy = Grapheme.ByCluster}) = (0, 0)` *)
  val new : {columns : int, rows : int, policy : Grapheme.policy} -> screen

  (* `resize (s, size)` preserves the top-left cells, styles and modes at the new dimensions.

     Cells past the new right/bottom edges are clipped; text does not reflow.
     The cursor is clamped and any wide cluster clipped by the right edge is
     erased. Dimensions must be positive.

     Raises: `Size` when `columns < 1` or `rows < 1`. *)
  val resize : screen * {columns : int, rows : int} -> screen

  (* `write (s, bytes)` is the screen after `bytes` were written to `s`.

     Bytes of a UTF-8 character or an escape split between two writes
     are joined, as a terminal joins them. *)
  val write : screen * string -> screen

  (* `cursor s` is the cursor's row and column, from 0. *)
  val cursor : screen -> int * int

  (* `row (s, i)` is the cells of row `i`, without the blank cells of
     default style at its end.

     Raises: `Subscript` when there is no row `i`. *)
  val row : screen * int -> cell list

  (* `text s` is the screen as text, a line a row, without the blanks at
     the ends of rows and the empty rows at the end.

     Example: `text (write (new {columns = 4, rows = 2, policy = Grapheme.ByCluster}, "abcde")) = "abcd\ne"` *)
  val text : screen -> string

  (* `scrolled s` is how many rows have scrolled off the top. *)
  val scrolled : screen -> int

  (* `modes s` is whether bracketed paste is on (mode 2004) and whether
     the cursor is shown (mode 25). *)
  val modes : screen -> {bracketedPaste : bool, cursorVisible : bool}
end
