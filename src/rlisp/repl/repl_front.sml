(* Terminal front end for the rlisp interactive REPL
   (docs/plans/language/lisp.md, D13 and M29).

   Delegates terminal/palette/line-editor management to the shared
   `src/repl/common/repl_front.sml` (`Common`), adding rlisp's XDG
   `init.lisp` and history paths (`~/.config/rlisp/init.lisp`,
   `~/.local/state/rlisp/history`). *)
local
  structure Common = ReplFront
in
structure ReplFront =
struct
  val termSession = Common.termSession
  val basicMode = Common.basicMode
  val ttyInput = Common.ttyInput
  val colorChoice = Common.colorChoice
  val theme = Common.theme
  val styleCache = Common.styleCache
  val keysRef = Common.keysRef
  val historyRef = Common.historyRef

  fun defaultInitFile () : string option =
    Common.defaultInitFile "rlisp/init.lisp"

  fun defaultHistoryFile () : string option =
    Common.defaultHistoryFile "rlisp"

  val setColorChoice = Common.setColorChoice
  val getColorChoice = Common.getColorChoice
  val colorName = Common.colorName
  val setKeys = Common.setKeys
  val getKeys = Common.getKeys
  val keysName = Common.keysName
  val session = Common.session
  val history = Common.history
  val isBasic = Common.isBasic
  val isTty = Common.isTty
  val paint = Common.paint
  val styleOf = Common.styleOf
  val out = Common.out
  val err = Common.err
  val freshLine = Common.freshLine
  val noteRunning = Common.noteRunning
  val shellLike = Common.shellLike
  fun width () : int = Common.width 80
  val markPromptEnd = Common.markPromptEnd
  val defaultStyles = Common.defaultStyles
  val clearScreen = Common.clearScreen
  val masked = Common.masked
  val unmasked = Common.unmasked
  val handleKeys = Common.handleKeys
  val handleColor = Common.handleColor
  val start = Common.start
  val readKey = Common.readKey
  val readLineSimple = Common.readLineSimple
  val readExpr = Common.readExpr
end
end
