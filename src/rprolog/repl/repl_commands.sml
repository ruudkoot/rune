(* Optional non-colliding `:commands` for the rprolog interactive REPL
   (docs/plans/language/prolog-repl.md, D6 and M6).

   Handles `:help [TOPIC]`, `:keys [emacs|vi]`, `:color [auto|always|never]`,
   `:ext [swi|iso|+NAME|-NAME]`, `:wam [M:]P/A`, `:clear`, and `:quit`/`:q`. *)
structure ReplCommands =
struct
  structure O = RprologOptions
  structure W = Wam
  structure WI = WamInterp

  datatype result =
      CmdOk
    | CmdError
    | CmdQuit

  fun trim (s : string) : string =
    let
      val sub = Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s))
    in
      Substring.string sub
    end

  fun splitWords (s : string) : string list =
    String.tokens Char.isSpace s

  fun keysName LineEdit.Emacs = "emacs"
    | keysName LineEdit.Vi = "vi"

  fun colorName Color.Always = "always"
    | colorName Color.Never = "never"
    | colorName Color.WhenTerminal = "auto"

  fun setFlagAtom (sess : ReplSession.session, flag : string, atomName : string) : unit =
    let
      val st = WI.state (#vm sess)
      val v = PlTerm.Atom (PlTerm.internAtom (PlTerm.atoms st, atomName))
    in
      PlBuiltins.setFlag (#env sess, flag, v) handle _ => ()
    end

  fun parsePiSpec (defaultMod : string, spec : string) : (string option * string * int option) option =
    let
      val s = trim spec
    in
      if s = "" then NONE
      else
        let
          val (modOpt, rest) =
            case String.fields (fn c => c = #":") s of
              [m, r] => if m <> "" andalso r <> "" then (SOME m, r) else (NONE, s)
            | _ => (NONE, s)
          val n = String.size rest
          fun findLastSlash i =
            if i < 0 then NONE
            else if String.sub (rest, i) = #"/" then SOME i
            else findLastSlash (i - 1)
        in
          case findLastSlash (n - 1) of
            SOME idx =>
              let
                val name = String.substring (rest, 0, idx)
                val arStr = String.extract (rest, idx + 1, NONE)
              in
                case Int.fromString arStr of
                  SOME ar =>
                    if name <> "" andalso ar >= 0 andalso CharVector.all Char.isDigit arStr then
                      SOME (modOpt, name, SOME ar)
                    else NONE
                | NONE => NONE
              end
          | NONE => SOME (modOpt, rest, NONE)
        end
    end

  fun runWam (sess : ReplSession.session, argStr : string) : result =
    let
      val vm = #vm sess
      val curMod = !(#typeInMod sess)
    in
      case parsePiSpec (curMod, argStr) of
        NONE =>
          (ReplFront.err (ReplFront.paint "error" "usage: :wam [Module:]Name/Arity" ^ "\n");
           CmdError)
      | SOME (modOpt, name, arOpt) =>
          let
            val allPis = WI.allProcedures vm
            val matches =
              case (modOpt, arOpt) of
                (SOME m, SOME ar) =>
                  let val pi = {module = m, name = name, arity = ar} in
                    if WI.hasProcedure (vm, pi) then [pi] else []
                  end
              | (NONE, SOME ar) =>
                  let
                    val cand1 = {module = curMod, name = name, arity = ar}
                    val cand2 = {module = "user", name = name, arity = ar}
                    val cand3 = {module = "toplevel", name = name, arity = ar}
                  in
                    if WI.hasProcedure (vm, cand1) then [cand1]
                    else if WI.hasProcedure (vm, cand2) then [cand2]
                    else if WI.hasProcedure (vm, cand3) then [cand3]
                    else List.filter (fn pi => #name pi = name andalso #arity pi = ar) allPis
                  end
              | (SOME m, NONE) =>
                  List.filter (fn pi => #module pi = m andalso #name pi = name) allPis
              | (NONE, NONE) =>
                  let
                    val localMs = List.filter (fn pi => (#module pi = curMod orelse #module pi = "user")
                                                        andalso #name pi = name) allPis
                  in
                    if not (null localMs) then localMs
                    else List.filter (fn pi => #name pi = name) allPis
                  end
          in
            case matches of
              [] =>
                (ReplFront.err (ReplFront.paint "error" ("% No loaded WAM procedure matching " ^ trim argStr) ^ "\n");
                 CmdError)
            | pis =>
                (List.app (fn pi =>
                   case WI.lookupProcedure (vm, pi) of
                     SOME proc =>
                       (ReplFront.out (ReplFront.paint "repl.ui" ("% " ^ W.piToString pi) ^ "\n");
                        ReplFront.out (WamText.showProc proc ^ "\n"))
                   | NONE => ()) pis;
                 CmdOk)
          end
    end

  fun showExtensions (sess : ReplSession.session) : unit =
    let
      val opts = ReplSession.currentOpts sess
      val modeStr = O.moduleModeString (#moduleMode opts)
      val stdStr = if #strictIso opts then "strict ISO 13211-1..4" else "extended"
      val exts = #extensions opts
      val extStr = if null exts then "(none)" else String.concatWith ", " exts
    in
      ReplFront.out
        (ReplFront.paint "repl.ui" "% Standard: " ^ stdStr
         ^ " (modules=" ^ modeStr ^ ")\n"
         ^ ReplFront.paint "repl.ui" "% Extensions: " ^ extStr ^ "\n")
    end

  fun runExt (sess : ReplSession.session, args : string list) : result =
    case args of
      [] => (showExtensions sess; CmdOk)
    | ["swi"] =>
        (ReplSession.setExtensions (sess, O.swiExtensions, PlModule.Quintus, false);
         showExtensions sess;
         CmdOk)
    | ["iso"] =>
        (ReplSession.setExtensions (sess, [], PlModule.Iso13211_2, true);
         showExtensions sess;
         CmdOk)
    | _ =>
        let
          val opts0 = ReplSession.currentOpts sess
          val curExts = ref (#extensions opts0)
          val curMode = ref (#moduleMode opts0)
          val curStrict = ref (#strictIso opts0)
          val ok = ref true
          fun expand name =
            if name = "clp" then SOME ["clpb", "clpfd", "clpq", "clpr"]
            else if List.exists (fn e => e = name) O.validExtensions then SOME [name]
            else NONE
          fun applyTok tok =
            if tok = "swi" then
              (curExts := O.swiExtensions; curMode := PlModule.Quintus; curStrict := false)
            else if tok = "iso" then
              (curExts := []; curMode := PlModule.Iso13211_2; curStrict := true)
            else if String.isPrefix "+" tok then
              let val nm = String.extract (tok, 1, NONE) in
                case expand nm of
                  SOME added =>
                    (curExts := O.sortUniqueStrings (!curExts @ added);
                     curStrict := false;
                     curMode := PlModule.Quintus)
                | NONE =>
                    (ReplFront.err
                       (ReplFront.paint "error" ("unknown extension: " ^ nm
                        ^ " (valid: " ^ String.concatWith ", " O.validExtensions ^ ")") ^ "\n");
                     ok := false)
              end
            else if String.isPrefix "-" tok then
              let val nm = String.extract (tok, 1, NONE) in
                case expand nm of
                  SOME removed =>
                    (curExts := List.filter (fn e => not (List.exists (fn r => r = e) removed)) (!curExts))
                | NONE =>
                    (ReplFront.err (ReplFront.paint "error" ("unknown extension: " ^ nm) ^ "\n");
                     ok := false)
              end
            else
              (ReplFront.err
                 (ReplFront.paint "error" ("usage: :ext [swi|iso|+NAME|-NAME], got: " ^ tok) ^ "\n");
               ok := false)
        in
          List.app applyTok args;
          if !ok then
            (ReplSession.setExtensions (sess, !curExts, !curMode, !curStrict);
             showExtensions sess;
             CmdOk)
          else CmdError
        end

  fun run (sess : ReplSession.session, line : string) : result =
    let
      val trimmed = trim line
      val words = splitWords trimmed
    in
      case words of
        [] => CmdOk
      | cmd :: args =>
          case cmd of
            ":quit" => CmdQuit
          | ":q" => CmdQuit
          | ":clear" =>
              (if ReplFront.isBasic () then ReplFront.out "\n"
               else Device.write "\027[2J\027[H";
               CmdOk)
          | ":help" =>
              (case args of
                 [] => (ReplHelp.showOverview (); CmdOk)
               | _ =>
                   let val topic = String.concatWith " " args in
                     if ReplHelp.showTopic topic then CmdOk
                     else
                       (ReplFront.out (ReplFront.paint "repl.ui" ("% No help available for '" ^ topic ^ "'") ^ "\n");
                        CmdOk)
                   end)
          | ":keys" =>
              (case args of
                 [] =>
                   (ReplFront.out (ReplFront.paint "repl.ui" ("% Keys: " ^ keysName (ReplFront.getKeys ())) ^ "\n");
                    CmdOk)
               | ["emacs"] =>
                   (ReplFront.setKeys LineEdit.Emacs;
                    setFlagAtom (sess, "rprolog_keys", "emacs");
                    ReplFront.out (ReplFront.paint "repl.ui" "% Keys set to emacs" ^ "\n");
                    CmdOk)
               | ["vi"] =>
                   (ReplFront.setKeys LineEdit.Vi;
                    setFlagAtom (sess, "rprolog_keys", "vi");
                    ReplFront.out (ReplFront.paint "repl.ui" "% Keys set to vi" ^ "\n");
                    CmdOk)
               | _ =>
                   (ReplFront.err (ReplFront.paint "error" "usage: :keys [emacs|vi]" ^ "\n");
                    CmdError))
          | ":color" =>
              (case args of
                 [] =>
                   (ReplFront.out (ReplFront.paint "repl.ui" ("% Color: " ^ colorName (ReplFront.getColorChoice ())) ^ "\n");
                    CmdOk)
               | [w] =>
                   (case Color.choiceNamed w of
                      SOME c =>
                        (ReplFront.setColorChoice c;
                         setFlagAtom (sess, "color_term", if c = Color.Never then "false" else "true");
                         ReplFront.out (ReplFront.paint "repl.ui" ("% Color set to " ^ colorName c) ^ "\n");
                         CmdOk)
                    | NONE =>
                        (ReplFront.err (ReplFront.paint "error" "usage: :color [auto|always|never]" ^ "\n");
                         CmdError))
               | _ =>
                   (ReplFront.err (ReplFront.paint "error" "usage: :color [auto|always|never]" ^ "\n");
                    CmdError))
          | ":ext" => runExt (sess, args)
          | ":wam" => runWam (sess, String.concatWith " " args)
          | _ =>
              (ReplFront.err (ReplFront.paint "error" ("unknown command: " ^ cmd ^ " (try :help)") ^ "\n");
               CmdError)
    end
end
