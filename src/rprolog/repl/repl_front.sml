(* Terminal front end for the rprolog interactive REPL
   (docs/plans/language/prolog-repl.md, M3 and M6).

   Delegates terminal lifecycle, ANSI styling, line-editor invocation,
   interrupt masking, and XDG path resolution to shared `ReplFront`
   (`src/repl/common/`) while wiring `protocol/1` output mirroring. *)
structure ReplFront =
struct
  structure Common = ReplFront

  val termSession = Common.termSession
  val basicMode = Common.basicMode
  val colorChoice = Common.colorChoice
  val theme = Common.theme
  val styleCache = Common.styleCache
  val keysRef = Common.keysRef
  val historyRef = Common.historyRef
  val protocolEnv : PlBuiltins.runtime_env option ref = ref NONE

  fun defaultInitFile () : string option =
    Common.defaultInitFile "rprolog/init.pl"

  fun defaultHistoryFile () : string option =
    Common.defaultHistoryFile "rprolog/history"

  fun setProtocolEnv (envOpt : PlBuiltins.runtime_env option) : unit =
    (protocolEnv := envOpt;
     Common.setProtocolMirror
       (Option.map (fn env => fn s => PlBuiltins.protocolWrite (env, s)) envOpt))

  val setColorChoice = Common.setColorChoice
  val getColorChoice = Common.getColorChoice
  val colorName = Common.colorName
  val setKeys = Common.setKeys
  val getKeys = Common.getKeys
  val keysName = Common.keysName
  val session = Common.session
  val isBasic = Common.isBasic
  val paint = Common.paint
  val styleOf = Common.styleOf
  val out = Common.out
  val err = Common.err
  val freshLine = Common.freshLine
  val noteRunning = Common.noteRunning
  val shellLike = Common.shellLike
  fun width () : int = Common.width 80
  val markPromptEnd = Common.markPromptEnd
  val clearScreen = Common.clearScreen
  val masked = Common.masked
  val unmasked = Common.unmasked
  val defaultStyles = Common.defaultStyles
  val start = Common.start
  val readKey = Common.readKey
  val readLineSimple = Common.readLineSimple
  val readQuery = Common.readExpr
end
