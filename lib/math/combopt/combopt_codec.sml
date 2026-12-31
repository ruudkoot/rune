(* Pure string benchmark parsers and formatters for combinatorial OR formats.

   Implements: COMBOPT_CODEC *)
structure CombOptCodec :> COMBOPT_CODEC =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  val z0 : IntInf.int = IntInf.fromInt 0
  fun ii (n : int) : IntInf.int = IntInf.fromInt n

  fun checkBytes (lim : L.t, text : string) : unit =
    let val () = L.validate lim
    in
      if IntInf.> (ii (String.size text), #maxBytes lim) then
        E.fail (E.LimitExceeded, "input text length " ^ Int.toString (String.size text)
                ^ " exceeds maxBytes " ^ IntInf.toString (#maxBytes lim))
      else ()
    end

  fun asciiNeg (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun fmtInt (n : int) : string = asciiNeg (Int.toString n)
  fun fmtInf (n : IntInf.int) : string = asciiNeg (IntInf.toString n)
  fun fmtReal (x : real) : string = asciiNeg (Real.fmt (StringCvt.GEN (SOME 12)) x)

  fun trim (s : string) : string =
    Substring.string (Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s)))

  fun splitLines (text : string) : string list =
    String.fields (fn c => c = #"\n") text

  fun splitWords (s : string) : string list =
    String.tokens Char.isSpace s

  fun splitWordsChars (sep : char -> bool) (s : string) : string list =
    String.tokens sep s

  fun parseInt (ctx : string, tok : string) : int =
    case Int.fromString tok of
      SOME v => v
    | NONE => E.fail (E.CodecError, ctx ^ ": expected integer, got '" ^ tok ^ "'")

  fun parseInf (ctx : string, tok : string) : IntInf.int =
    case IntInf.fromString tok of
      SOME v => v
    | NONE => E.fail (E.CodecError, ctx ^ ": expected integer, got '" ^ tok ^ "'")

  fun parseReal (ctx : string, tok : string) : real =
    case Real.fromString tok of
      SOME v =>
        if Real.isFinite v then v
        else E.fail (E.CodecError, ctx ^ ": non-finite number '" ^ tok ^ "'")
    | NONE => E.fail (E.CodecError, ctx ^ ": expected real, got '" ^ tok ^ "'")

  (* Cursor over whitespace-separated tokens *)
  type tok_cursor = string vector * int ref

  fun makeTokCursor (text : string) : tok_cursor =
    (Vector.fromList (splitWords text), ref 0)

  fun nextTokOpt ((vec, pos) : tok_cursor) : string option =
    if !pos >= Vector.length vec then NONE
    else
      let val t = Vector.sub (vec, !pos)
      in pos := !pos + 1; SOME t end

  fun nextTok (ctx : string, cur : tok_cursor) : string =
    case nextTokOpt cur of
      SOME t => t
    | NONE => E.fail (E.CodecError, ctx ^ ": unexpected end of input")

  fun nextInt (ctx : string, cur : tok_cursor) : int = parseInt (ctx, nextTok (ctx, cur))
  fun nextInf (ctx : string, cur : tok_cursor) : IntInf.int = parseInf (ctx, nextTok (ctx, cur))
  fun nextReal (ctx : string, cur : tok_cursor) : real = parseReal (ctx, nextTok (ctx, cur))

  (* ================================================================ *)
  (* Set Cover: Beasley OR-Library & Italian Railway (Rail)           *)
  (* ================================================================ *)

  fun parseSetCoverOrlib (lim : L.t) (text : string) : SetCover.model =
    let
      val () = checkBytes (lim, text)
      val cur = makeTokCursor text
      val numRows = nextInt ("OR-Library SCP numRows", cur)
      val numCols = nextInt ("OR-Library SCP numCols", cur)
      val () =
        if numRows < 0 orelse numCols < 0 then
          E.fail (E.CodecError, "OR-Library SCP negative dimensions")
        else if numRows > #maxElements lim then
          E.fail (E.LimitExceeded, "OR-Library SCP elements " ^ Int.toString numRows ^ " exceeds maxElements")
        else if numCols > #maxSubsets lim then
          E.fail (E.LimitExceeded, "OR-Library SCP subsets " ^ Int.toString numCols ^ " exceeds maxSubsets")
        else ()
      val costs = Array.tabulate (numCols, fn _ => nextReal ("OR-Library SCP cost", cur))
      val cols = Array.array (numCols, [] : int list)
      fun readRow e =
        if e >= numRows then ()
        else
          let
            val rowSz = nextInt ("OR-Library SCP row size", cur)
            val () =
              if rowSz < 0 orelse rowSz > numCols then
                E.fail (E.CodecError, "OR-Library SCP invalid row size " ^ Int.toString rowSz)
              else ()
            fun readEntries 0 = ()
              | readEntries k =
                  let val raw = nextInt ("OR-Library SCP subset id", cur)
                  in
                    if raw < 1 orelse raw > numCols then
                      E.fail (E.CodecError, "OR-Library SCP 1-based subset " ^ Int.toString raw ^ " out of range")
                    else
                      (Array.update (cols, raw - 1, e :: Array.sub (cols, raw - 1));
                       readEntries (k - 1))
                  end
          in readEntries rowSz; readRow (e + 1) end
      val () = readRow 0
      val subList = List.tabulate (numCols, fn s => (Array.sub (costs, s), List.rev (Array.sub (cols, s))))
    in
      SetCover.fromSubsets lim {
        name = "orlib_scp",
        numElements = SOME numRows,
        subsets = subList,
        capacities = []
      }
    end

  fun formatSetCoverOrlib (m : SetCover.model) : string =
    let
      val v = SetCover.inspect m
      val cb = CharBuf.new 256
      val () = CharBuf.pushString (cb, fmtInt (#numElements v) ^ " " ^ fmtInt (#numSubsets v) ^ "\n")
      val () =
        Vector.appi (fn (s, c) =>
          (if s > 0 then CharBuf.pushChar (cb, #" ") else ();
           CharBuf.pushString (cb, fmtReal c))) (#subsetCosts v)
      val () = CharBuf.pushChar (cb, #"\n")
      val () =
        Vector.app (fn row =>
          (CharBuf.pushString (cb, fmtInt (Vector.length row) ^ "\n");
           Vector.appi (fn (i, s) =>
             (if i > 0 then CharBuf.pushChar (cb, #" ") else ();
              CharBuf.pushString (cb, fmtInt (s + 1)))) row;
           CharBuf.pushChar (cb, #"\n"))) (#elementRows v)
    in CharBuf.toString cb end

  fun parseSetCoverRail (lim : L.t) (text : string) : SetCover.model =
    let
      val () = checkBytes (lim, text)
      val cur = makeTokCursor text
      val numRows = nextInt ("Rail SCP numRows", cur)
      val numCols = nextInt ("Rail SCP numCols", cur)
      val () =
        if numRows < 0 orelse numCols < 0 then
          E.fail (E.CodecError, "Rail SCP negative dimensions")
        else if numRows > #maxElements lim then
          E.fail (E.LimitExceeded, "Rail SCP elements exceeds maxElements")
        else if numCols > #maxSubsets lim then
          E.fail (E.LimitExceeded, "Rail SCP subsets exceeds maxSubsets")
        else ()
      fun readSub (s, acc) =
        if s >= numCols then List.rev acc
        else
          let
            val cost = nextReal ("Rail SCP cost", cur)
            val colSz = nextInt ("Rail SCP col size", cur)
            val () =
              if colSz < 0 orelse colSz > numRows then
                E.fail (E.CodecError, "Rail SCP invalid column size " ^ Int.toString colSz)
              else ()
            fun readElems (0, eAcc) = List.rev eAcc
              | readElems (k, eAcc) =
                  let val raw = nextInt ("Rail SCP element id", cur)
                  in
                    if raw < 1 orelse raw > numRows then
                      E.fail (E.CodecError, "Rail SCP 1-based element " ^ Int.toString raw ^ " out of range")
                    else readElems (k - 1, (raw - 1) :: eAcc)
                  end
            val elems = readElems (colSz, [])
          in readSub (s + 1, (cost, elems) :: acc) end
      val subs = readSub (0, [])
    in
      SetCover.fromSubsets lim {
        name = "orlib_rail",
        numElements = SOME numRows,
        subsets = subs,
        capacities = []
      }
    end

  fun formatSetCoverRail (m : SetCover.model) : string =
    let
      val v = SetCover.inspect m
      val cb = CharBuf.new 256
      val () = CharBuf.pushString (cb, fmtInt (#numElements v) ^ " " ^ fmtInt (#numSubsets v) ^ "\n")
      val () =
        Vector.appi (fn (s, col) =>
          (CharBuf.pushString (cb, fmtReal (Vector.sub (#subsetCosts v, s)) ^ " " ^ fmtInt (Vector.length col));
           Vector.app (fn e => CharBuf.pushString (cb, " " ^ fmtInt (e + 1))) col;
           CharBuf.pushChar (cb, #"\n"))) (#subsets v)
    in CharBuf.toString cb end

  (* ================================================================ *)
  (* Vector Bin Packing (VBP) & 2D Bin Packing (2D-BP)                *)
  (* ================================================================ *)

  fun parseVbp (lim : L.t) (text : string) : BinPack.vbp_problem =
    let
      val () = checkBytes (lim, text)
      val nonEmpty =
        List.mapPartial (fn line =>
          let val ws = splitWordsChars (fn c => Char.isSpace c orelse c = #":") line
          in if List.null ws then NONE else SOME ws end) (splitLines text)
      fun failV msg = E.fail (E.CodecError, "VBP parse error: " ^ msg)
    in
      case nonEmpty of
        [wDim] :: capLine :: [wItems] :: itemLines =>
          let
            val d = parseInt ("VBP numResources", wDim)
            val () = if d <= 0 then failV "numResources must be positive" else ()
            val () = if List.length capLine <> d then failV "capacity count mismatch" else ()
            val caps = Vector.fromList (List.map (fn w => parseInf ("VBP capacity", w)) capLine)
            val nItems = parseInt ("VBP numItems", wItems)
            val () =
              if nItems < 0 then failV "negative item count"
              else if nItems > #maxItems lim then
                E.fail (E.LimitExceeded, "VBP item count exceeds maxItems")
              else if List.length itemLines <> nItems then
                failV ("expected " ^ Int.toString nItems ^ " items, got " ^ Int.toString (List.length itemLines))
              else ()
            val items =
              Vector.fromList (
                List.map (fn ws =>
                  if List.length ws <> d + 1 then failV "item line token count mismatch"
                  else
                    let
                      val usages = Vector.fromList (List.map (fn w => parseInf ("VBP usage", w)) (List.take (ws, d)))
                      val copies = parseInt ("VBP copies", List.nth (ws, d))
                    in
                      {name = "",
                       resourceUsage = usages,
                       numCopies = copies,
                       numOptionalCopies = 0,
                       maxCopiesPerBin = copies,
                       penaltyPerMissingCopy = 0.0}
                    end) itemLines)
            val prob : BinPack.vbp_problem = {
              name = "vbp",
              resourceCapacity = caps,
              resourceNames = Vector.fromList [],
              items = items,
              maxBins = 0,
              costPerBin = NONE
            }
            val () = BinPack.validateVbpProblem lim prob
          in prob end
      | _ => failV "malformed VBP header or body"
    end

  fun formatVbp (prob : BinPack.vbp_problem) : string =
    let
      val cb = CharBuf.new 256
      val d = Vector.length (#resourceCapacity prob)
      val () = CharBuf.pushString (cb, fmtInt d ^ "\n")
      val () =
        Vector.appi (fn (r, c) =>
          (if r > 0 then CharBuf.pushChar (cb, #" ") else ();
           CharBuf.pushString (cb, fmtInf c))) (#resourceCapacity prob)
      val () = CharBuf.pushString (cb, "\n" ^ fmtInt (Vector.length (#items prob)) ^ "\n")
      val () =
        Vector.app (fn it =>
          (Vector.app (fn u => CharBuf.pushString (cb, fmtInf u ^ " ")) (#resourceUsage it);
           CharBuf.pushString (cb, fmtInt (#numCopies it) ^ "\n"))) (#items prob)
    in CharBuf.toString cb end

  fun parsePack2d (lim : L.t) (instance : int) (text : string) : BinPack.pack2d_problem =
    let
      val () = checkBytes (lim, text)
      val () = if instance <= 0 then E.fail (E.InvalidConfig, "2D-BP instance index must be >= 1") else ()
      val lines = splitLines text
      val seen = ref 0
      val active = ref false
      val done = ref false
      val numItems = ref 0
      val binW = ref z0
      val binH = ref z0
      val hasBin = ref false
      val itemsRev = ref ([] : BinPack.rect_item list)

      val () = List.app (fn line =>
        if !done then ()
        else
          let val ws = splitWordsChars (fn c => Char.isSpace c orelse c = #":") line
          in
            case ws of
              [_, "PROBLEM", "CLASS"] =>
                (seen := !seen + 1;
                 if not (!active) andalso !seen = instance then active := true
                 else if !seen > instance then done := true
                 else ())
            | _ =>
                if not (!active) orelse List.null ws then ()
                else if List.length ws >= 2 andalso List.nth (ws, 1) = "N." then
                  let val n = parseInt ("2D-BP N", hd ws)
                  in
                    if n <= 0 then E.fail (E.CodecError, "2D-BP non-positive item count")
                    else if n > #maxItems lim then E.fail (E.LimitExceeded, "2D-BP item count exceeds maxItems")
                    else numItems := n
                  end
                else if List.length ws >= 3 andalso List.nth (ws, 2) = "HBIN,WBIN" then
                  (binH := parseInf ("2D-BP HBIN", List.nth (ws, 0));
                   binW := parseInf ("2D-BP WBIN", List.nth (ws, 1));
                   hasBin := true)
                else if List.length ws >= 3 andalso List.nth (ws, 2) = "RELATIVE" then ()
                else if List.length ws = 2
                        orelse (List.length ws >= 3 andalso List.nth (ws, 2) = "H(I),W(I),I=1,...,N") then
                  let
                    val h = parseInf ("2D-BP H(I)", List.nth (ws, 0))
                    val w = parseInf ("2D-BP W(I)", List.nth (ws, 1))
                  in
                    if List.length (!itemsRev) >= #maxItems lim then
                      E.fail (E.LimitExceeded, "2D-BP item count exceeds maxItems")
                    else
                      itemsRev := {
                        shapes = Vector.fromList [{width = w, height = h}],
                        value = ii 1,
                        demand = 1
                      } :: !itemsRev
                  end
                else ()
          end) lines
      val items = Vector.fromList (List.rev (!itemsRev))
    in
      if not (!hasBin) orelse !numItems <= 0 orelse Vector.length items <> !numItems then
        E.fail (E.CodecError, "2D-BP failed to parse instance " ^ Int.toString instance)
      else
        let
          val prob : BinPack.pack2d_problem = {
            name = "2bp_" ^ Int.toString instance,
            binWidth = !binW,
            binHeight = !binH,
            items = items,
            maxBins = NONE
          }
          val () = BinPack.validatePack2dProblem lim prob
        in prob end
    end

  fun formatPack2d (prob : BinPack.pack2d_problem) : string =
    let
      val cb = CharBuf.new 256
      val expanded =
        Vector.foldr (fn (it, acc) =>
          let
            val sh = Vector.sub (#shapes it, 0)
            fun rep 0 a = a | rep k a = rep (k - 1) ((#height sh, #width sh) :: a)
          in rep (#demand it) acc end) [] (#items prob)
      val n = List.length expanded
      val () = CharBuf.pushString (cb, "1 PROBLEM CLASS\n")
      val () = CharBuf.pushString (cb, fmtInt n ^ " N.\n")
      val () = CharBuf.pushString (cb, "1 RELATIVE INSTANCE\n")
      val () = CharBuf.pushString (cb, fmtInf (#binHeight prob) ^ " " ^ fmtInf (#binWidth prob) ^ " HBIN,WBIN\n")
      val _ =
        List.foldl (fn ((h, w), idx) =>
          (CharBuf.pushString (cb, fmtInf h ^ " " ^ fmtInf w
                               ^ (if idx = 0 then " H(I),W(I),I=1,...,N\n" else "\n"));
           idx + 1)) 0 expanded
    in CharBuf.toString cb end

  (* ================================================================ *)
  (* Scheduling: JSSP (OR-Library/Taillard/SDST/JET) & FJSSP (.fjs)   *)
  (* ================================================================ *)

  fun mkDefaultMachines (nm : int) : Schedule.jssp_machine vector =
    Vector.tabulate (nm, fn i => {name = "M" ^ Int.toString i, transitionTimes = NONE})

  fun parseJssp (lim : L.t) (text : string) : Schedule.jssp_problem =
    let
      val () = checkBytes (lim, text)
      val nonEmpty =
        List.mapPartial (fn l =>
          let val t = trim l
          in if String.size t = 0 then NONE else SOME (splitWords t) end) (splitLines text)
      fun failJ msg = E.fail (E.CodecError, "JSSP parse error: " ^ msg)

      fun checkDims (nj, nm) =
        if nj <= 0 orelse nm <= 0 then failJ "job and machine counts must be positive"
        else if nj > #maxJobs lim then E.fail (E.LimitExceeded, "JSSP jobs exceed maxJobs")
        else if nj * nm > #maxTasks lim then E.fail (E.LimitExceeded, "JSSP tasks exceed maxTasks")
        else ()

      fun parseOrlibRows (name : string, nj : int, nm : int, rows : string list list) : Schedule.jssp_problem =
        let
          val () = checkDims (nj, nm)
          val () =
            if List.length rows < nj then failJ "insufficient job lines" else ()
          val jobLines = List.take (rows, nj)
          val remLines = List.drop (rows, nj)
          val hasSdst =
            case remLines of
              ["SSD"] :: _ => true
            | _ => false
          val hasEarlyTardy = ref false
          val jobs =
            Vector.fromList (
              List.map (fn (ji, ws) =>
                let
                  val nW = List.length ws
                  val () =
                    if nW <> 2 * nm andalso nW <> 2 * nm + 3 then
                      failJ ("job " ^ Int.toString ji ^ " expected " ^ Int.toString (2 * nm) ^ " tokens")
                    else ()
                  val tasks =
                    Vector.tabulate (nm, fn ti =>
                      let
                        val m = parseInt ("JSSP machine", List.nth (ws, 2 * ti))
                        val d = parseInf ("JSSP duration", List.nth (ws, 2 * ti + 1))
                      in {alternatives = Vector.fromList [{machine = m, duration = d, cost = z0}]} end)
                  val (due, eCost, lCost) =
                    if nW = 2 * nm + 3 then
                      (hasEarlyTardy := true;
                       (parseInf ("JET due", List.nth (ws, 2 * nm)),
                        parseInf ("JET earlyCost", List.nth (ws, 2 * nm + 1)),
                        parseInf ("JET lateCost", List.nth (ws, 2 * nm + 2))))
                    else (z0, z0, z0)
                in
                  {name = "J" ^ Int.toString ji,
                   tasks = tasks,
                   earliestStart = NONE,
                   latestEnd = NONE,
                   earlyDueDate = due,
                   lateDueDate = due,
                   earlinessCostPerUnit = eCost,
                   latenessCostPerUnit = lCost}
                end) (List.tabulate (nj, fn i => (i, List.nth (jobLines, i)))))

          val machines =
            if not hasSdst then mkDefaultMachines nm
            else
              let
                fun parseMach (mi, rest, acc) =
                  if mi >= nm then Vector.fromList (List.rev acc)
                  else
                    case rest of
                      [_] :: matRest =>
                        if List.length matRest < nj then failJ "truncated SDST transition matrix"
                        else
                          let
                            val matRows = List.take (matRest, nj)
                            val flat =
                              List.concat (List.map (fn rws =>
                                if List.length rws <> nj then failJ "SDST matrix row length mismatch"
                                else List.map (fn w => parseInf ("SDST transition", w)) rws) matRows)
                          in
                            parseMach (mi + 1, List.drop (matRest, nj),
                              {name = "M" ^ Int.toString mi, transitionTimes = SOME (Vector.fromList flat)} :: acc)
                          end
                    | _ => failJ "missing SDST machine header"
              in parseMach (0, tl remLines, []) end

          val prob : Schedule.jssp_problem = {
            name = name,
            jobs = jobs,
            machines = machines,
            precedences = Vector.fromList [],
            makespanCostPerUnit = if !hasEarlyTardy then z0 else ii 1,
            scalingFactor = NONE,
            seed = 0
          }
          val () = Schedule.validateJobShop lim prob
        in prob end
    in
      case nonEmpty of
        ["instance", nmStr] :: [wJ, wM] :: rest =>
          parseOrlibRows (nmStr, parseInt ("JSSP nj", wJ), parseInt ("JSSP nm", wM), rest)
      | [wJ, wM] :: rest =>
          parseOrlibRows ("jssp", parseInt ("JSSP nj", wJ), parseInt ("JSSP nm", wM), rest)
      | [wJ] :: [wM] :: [wSeed] :: rest =>
          (* Taillard single-token-per-header format *)
          let
            val nj = parseInt ("Taillard nj", wJ)
            val nm = parseInt ("Taillard nm", wM)
            val seed = parseInt ("Taillard seed", wSeed)
            val () = checkDims (nj, nm)
            val jobArr = Array.array (nj, {
              name = "", tasks = Vector.fromList [], earliestStart = NONE, latestEnd = NONE,
              earlyDueDate = z0, lateDueDate = z0, earlinessCostPerUnit = z0, latenessCostPerUnit = z0
            })
            fun parseT (0, _) = ()
              | parseT (rem, [wId] :: [_] :: durWs :: rRest) =
                  let
                    val ji = parseInt ("Taillard jobId", wId)
                    val () =
                      if ji < 0 orelse ji >= nj then failJ "Taillard jobId out of range"
                      else if List.length durWs <> nm then failJ "Taillard duration count mismatch"
                      else ()
                    val tasks =
                      Vector.tabulate (nm, fn mi =>
                        {alternatives = Vector.fromList [{
                           machine = mi,
                           duration = parseInf ("Taillard dur", List.nth (durWs, mi)),
                           cost = z0
                         }]})
                  in
                    Array.update (jobArr, ji, {
                      name = "J" ^ Int.toString ji, tasks = tasks,
                      earliestStart = NONE, latestEnd = NONE,
                      earlyDueDate = z0, lateDueDate = z0,
                      earlinessCostPerUnit = z0, latenessCostPerUnit = z0
                    });
                    parseT (rem - 1, rRest)
                  end
              | parseT _ = failJ "truncated Taillard body"
            val () = parseT (nj, rest)
            val prob : Schedule.jssp_problem = {
              name = "taillard",
              jobs = Array.vector jobArr,
              machines = mkDefaultMachines nm,
              precedences = Vector.fromList [],
              makespanCostPerUnit = ii 1,
              scalingFactor = NONE,
              seed = seed
            }
            val () = Schedule.validateJobShop lim prob
          in prob end
      | _ => failJ "unrecognized JSSP header"
    end

  fun formatJssp (prob : Schedule.jssp_problem) : string =
    let
      val cb = CharBuf.new 256
      val nj = Vector.length (#jobs prob)
      val nm = Vector.length (#machines prob)
      val () = CharBuf.pushString (cb, "instance " ^ (if String.size (#name prob) = 0 then "jssp" else #name prob) ^ "\n")
      val () = CharBuf.pushString (cb, fmtInt nj ^ " " ^ fmtInt nm ^ "\n")
      val () =
        Vector.app (fn job =>
          (Vector.appi (fn (ti, tk) =>
             let val alt = Vector.sub (#alternatives tk, 0)
             in
               if ti > 0 then CharBuf.pushChar (cb, #" ") else ();
               CharBuf.pushString (cb, fmtInt (#machine alt) ^ " " ^ fmtInf (#duration alt))
             end) (#tasks job);
           CharBuf.pushChar (cb, #"\n"))) (#jobs prob)
    in CharBuf.toString cb end

  fun parseFjssp (lim : L.t) (text : string) : Schedule.jssp_problem =
    let
      val () = checkBytes (lim, text)
      val nonEmpty =
        List.mapPartial (fn l =>
          let val t = trim l
          in if String.size t = 0 then NONE else SOME (splitWords t) end) (splitLines text)
      fun failF msg = E.fail (E.CodecError, "FJSSP parse error: " ^ msg)
    in
      case nonEmpty of
        hdr :: jobLines =>
          if List.length hdr < 2 then failF "header requires at least 2 tokens"
          else
            let
              val nj = parseInt ("FJSSP nj", List.nth (hdr, 0))
              val nm = parseInt ("FJSSP nm", List.nth (hdr, 1))
              val () =
                if nj <= 0 orelse nm <= 0 then failF "non-positive job or machine count"
                else if nj > #maxJobs lim then E.fail (E.LimitExceeded, "FJSSP jobs exceed maxJobs")
                else if List.length jobLines < nj then failF "insufficient job lines"
                else ()
              val totalTasks = ref 0
              val jobs =
                Vector.tabulate (nj, fn ji =>
                  let
                    val ws = Vector.fromList (List.nth (jobLines, ji))
                    val len = Vector.length ws
                    val () = if len < 1 then failF "empty job line" else ()
                    val nOps = parseInt ("FJSSP nOps", Vector.sub (ws, 0))
                    val () =
                      if nOps < 0 then failF "negative nOps"
                      else (totalTasks := !totalTasks + nOps;
                            if !totalTasks > #maxTasks lim then
                              E.fail (E.LimitExceeded, "FJSSP tasks exceed maxTasks")
                            else ())
                    fun readOps (opIdx, pos, acc) =
                      if opIdx >= nOps then Vector.fromList (List.rev acc)
                      else if pos >= len then failF "truncated FJSSP operation"
                      else
                        let
                          val nAlts = parseInt ("FJSSP nAlts", Vector.sub (ws, pos))
                          val () = if nAlts <= 0 then failF "non-positive nAlts" else ()
                          fun readAlts (aIdx, p, aAcc) =
                            if aIdx >= nAlts then (Vector.fromList (List.rev aAcc), p)
                            else if p + 1 >= len then failF "truncated FJSSP alternative"
                            else
                              let
                                (* Brandimarte .fjs machines are 1-based *)
                                val mId = parseInt ("FJSSP machine", Vector.sub (ws, p)) - 1
                                val dur = parseInf ("FJSSP duration", Vector.sub (ws, p + 1))
                              in
                                readAlts (aIdx + 1, p + 2, {machine = mId, duration = dur, cost = z0} :: aAcc)
                              end
                          val (alts, nextP) = readAlts (0, pos + 1, [])
                        in readOps (opIdx + 1, nextP, {alternatives = alts} :: acc) end
                    val tasks = readOps (0, 1, [])
                  in
                    {name = "J" ^ Int.toString ji,
                     tasks = tasks,
                     earliestStart = NONE,
                     latestEnd = NONE,
                     earlyDueDate = z0,
                     lateDueDate = z0,
                     earlinessCostPerUnit = z0,
                     latenessCostPerUnit = z0}
                  end)
              val prob : Schedule.jssp_problem = {
                name = "fjssp",
                jobs = jobs,
                machines = mkDefaultMachines nm,
                precedences = Vector.fromList [],
                makespanCostPerUnit = ii 1,
                scalingFactor = NONE,
                seed = 0
              }
              val () = Schedule.validateJobShop lim prob
            in prob end
      | [] => failF "empty FJSSP input"
    end

  fun formatFjssp (prob : Schedule.jssp_problem) : string =
    let
      val cb = CharBuf.new 256
      val () = CharBuf.pushString (cb, fmtInt (Vector.length (#jobs prob)) ^ " "
                                   ^ fmtInt (Vector.length (#machines prob)) ^ "\n")
      val () =
        Vector.app (fn job =>
          (CharBuf.pushString (cb, fmtInt (Vector.length (#tasks job)));
           Vector.app (fn tk =>
             (CharBuf.pushString (cb, " " ^ fmtInt (Vector.length (#alternatives tk)));
              Vector.app (fn alt =>
                CharBuf.pushString (cb, " " ^ fmtInt (#machine alt + 1) ^ " " ^ fmtInf (#duration alt)))
                (#alternatives tk))) (#tasks job);
           CharBuf.pushChar (cb, #"\n"))) (#jobs prob)
    in CharBuf.toString cb end

  (* ================================================================ *)
  (* RCPSP: PSPLIB (.sm/.mm), Patterson (.rcp), ProGen/max (.sch)     *)
  (* ================================================================ *)

  fun isDivider (s : string) : bool =
    String.size s >= 3
    andalso (CharVector.all (fn c => c = #"*") s orelse CharVector.all (fn c => c = #"-") s)

  fun keyColon (line : string, key : string) : string option =
    let
      val kl = String.size key
    in
      if String.size line >= kl andalso String.substring (line, 0, kl) = key then
        let val rest = trim (String.extract (line, kl, NONE))
        in
          if String.size rest >= 1 andalso String.sub (rest, 0) = #":" then
            SOME (trim (String.extract (rest, 1, NONE)))
          else NONE
        end
      else NONE
    end

  fun parseRcpspPsplib (lim : L.t) (text : string) : Schedule.rcpsp_problem =
    let
      val () = checkBytes (lim, text)
      val lines =
        Vector.fromList (
          List.mapPartial (fn l =>
            let val t = trim l
            in if String.size t = 0 orelse isDivider t then NONE else SOME t end) (splitLines text))
      val nLines = Vector.length lines
      val pos = ref 0
      fun failP msg = E.fail (E.CodecError, "PSPLIB parse error: " ^ msg)
      fun peekLine () = if !pos >= nLines then NONE else SOME (Vector.sub (lines, !pos))
      fun nextLine ctx =
        case peekLine () of
          SOME l => (pos := !pos + 1; l)
        | NONE => failP ("unexpected EOF in " ^ ctx)
      fun tryKey k =
        case peekLine () of
          SOME l =>
            (case keyColon (l, k) of
               SOME v => (pos := !pos + 1; SOME v)
             | NONE => NONE)
        | NONE => NONE

      (* Optional generator header *)
      val basedata = Option.getOpt (tryKey "file with basedata", "")
      val seed =
        if String.size basedata > 0 then
          case tryKey "initial value random generator" of
            SOME sv => parseInf ("PSPLIB seed", sv)
          | NONE => z0
        else z0
      val _ = tryKey "projects"

      (* jobs (incl. supersource/sink ): N *)
      val jobsLine = nextLine "jobs header"
      val numJobs =
        let
          val parts = String.fields (fn c => c = #":") jobsLine
        in
          if List.length parts >= 2 then parseInt ("PSPLIB numJobs", trim (List.nth (parts, 1)))
          else failP ("expected jobs header, got: " ^ jobsLine)
        end
      val () =
        if numJobs < 2 then failP "PSPLIB requires at least 2 sentinel jobs"
        else if numJobs > #maxTasks lim then E.fail (E.LimitExceeded, "PSPLIB jobs exceed maxTasks")
        else ()

      val horizon =
        case tryKey "horizon" of
          SOME hv => parseInt ("PSPLIB horizon", hv)
        | NONE => ~1

      val resHdr = nextLine "RESOURCES"
      val () = if resHdr <> "RESOURCES" then failP ("expected RESOURCES, got: " ^ resHdr) else ()

      fun readResCount key =
        let
          val l = nextLine "RESOURCES count"
        in
          case keyColon (l, key) of
            SOME v =>
              (case splitWords v of
                 [cntStr, _] => parseInt ("PSPLIB " ^ key, cntStr)
               | _ => failP ("malformed resource line: " ^ l))
          | NONE => failP ("expected '" ^ key ^ "', got: " ^ l)
        end
      val nRen = readResCount "- renewable"
      val nNonRen = readResCount "- nonrenewable"
      val nDoubly = readResCount "- doubly constrained"
      val () =
        if nRen < 0 orelse nNonRen < 0 orelse nDoubly <> 0 then
          failP "invalid or unsupported doubly constrained resources"
        else ()
      val totalRes = nRen + nNonRen

      (* Optional PROJECT INFORMATION *)
      val (relDate, dueDate, tardCost, mpmTime) =
        case peekLine () of
          SOME "PROJECT INFORMATION:" =>
            let
              val _ = nextLine "PROJECT INFORMATION"
              val _ = nextLine "PROJECT INFORMATION cols"
              val vs = List.map (fn w => parseInt ("PROJECT INFO", w)) (splitWords (nextLine "PROJECT INFO values"))
            in
              if List.length vs <> 6 then failP "expected 6 ints in PROJECT INFORMATION"
              else (List.nth (vs, 2), List.nth (vs, 3), List.nth (vs, 4), List.nth (vs, 5))
            end
        | _ => (0, 0, 0, 0)

      (* PRECEDENCE RELATIONS *)
      val precHdr = nextLine "PRECEDENCE RELATIONS"
      val () = if precHdr <> "PRECEDENCE RELATIONS:" then failP ("expected PRECEDENCE RELATIONS:, got: " ^ precHdr) else ()
      val _ = nextLine "PRECEDENCE RELATIONS cols"

      val modeCounts = Array.array (numJobs, 1)
      val succArr = Array.array (numJobs, Vector.fromList [] : int vector)
      fun readPrecs j =
        if j >= numJobs then ()
        else
          let
            val vs = List.map (fn w => parseInt ("PSPLIB precedence", w)) (splitWords (nextLine "precedence row"))
            val () = if List.length vs < 3 then failP "short precedence row" else ()
            val nModes = List.nth (vs, 1)
            val nSucc = List.nth (vs, 2)
            val succs = List.drop (vs, 3)
            val () =
              if nModes < 1 orelse List.length succs <> nSucc then
                failP "precedence row mode/successor mismatch"
              else ()
            val succVec = Vector.fromList (List.map (fn s =>
              if s < 1 orelse s > numJobs then failP "successor out of 1..N range" else s - 1) succs)
          in
            Array.update (modeCounts, j, nModes);
            Array.update (succArr, j, succVec);
            readPrecs (j + 1)
          end
      val () = readPrecs 0

      (* REQUESTS/DURATIONS *)
      val reqHdr = nextLine "REQUESTS/DURATIONS"
      val () =
        if reqHdr <> "REQUESTS/DURATIONS:" andalso reqHdr <> "REQUESTS/DURATIONS" then
          failP ("expected REQUESTS/DURATIONS, got: " ^ reqHdr)
        else ()
      val _ = nextLine "REQUESTS/DURATIONS cols"

      fun buildRecipe (dur : int, demList : int list) : Schedule.rcpsp_recipe =
        let
          fun collect (_, [], dAcc, rAcc) =
                {duration = dur,
                 demands = Vector.fromList (List.rev dAcc),
                 resources = Vector.fromList (List.rev rAcc)}
            | collect (r, d :: rest, dAcc, rAcc) =
                if d <> 0 then collect (r + 1, rest, d :: dAcc, r :: rAcc)
                else collect (r + 1, rest, dAcc, rAcc)
        in collect (0, demList, [], []) end

      val recipesArr = Array.array (numJobs, Vector.fromList [] : Schedule.rcpsp_recipe vector)
      fun readReqs j =
        if j >= numJobs then ()
        else
          let
            val nModes = Array.sub (modeCounts, j)
            val firstVs = List.map (fn w => parseInt ("PSPLIB request", w)) (splitWords (nextLine "request row"))
            val () = if List.length firstVs <> totalRes + 3 then failP "first mode token count mismatch" else ()
            val r0 = buildRecipe (List.nth (firstVs, 2), List.drop (firstVs, 3))
            fun readMore (m, acc) =
              if m >= nModes then Vector.fromList (List.rev acc)
              else
                let
                  val vs = List.map (fn w => parseInt ("PSPLIB mode", w)) (splitWords (nextLine "mode row"))
                  val () = if List.length vs <> totalRes + 2 then failP "extra mode token count mismatch" else ()
                in readMore (m + 1, buildRecipe (List.nth (vs, 1), List.drop (vs, 2)) :: acc) end
          in
            Array.update (recipesArr, j, readMore (1, [r0]));
            readReqs (j + 1)
          end
      val () = readReqs 0

      (* RESOURCEAVAILABILITIES *)
      val avHdr = nextLine "RESOURCEAVAILABILITIES"
      val () =
        if avHdr <> "RESOURCEAVAILABILITIES:" andalso avHdr <> "RESOURCEAVAILABILITIES"
           andalso avHdr <> "RESOURCE AVAILABILITIES:" andalso avHdr <> "RESOURCE AVAILABILITIES" then
          failP ("expected RESOURCEAVAILABILITIES, got: " ^ avHdr)
        else ()
      val resources =
        if totalRes = 0 then Vector.fromList []
        else
          let
            val _ = nextLine "RESOURCEAVAILABILITIES cols"
            val caps = List.map (fn w => parseInt ("PSPLIB capacity", w)) (splitWords (nextLine "capacities"))
            val () = if List.length caps <> totalRes then failP "resource availability count mismatch" else ()
          in
            Vector.tabulate (totalRes, fn r => {
              maxCapacity = List.nth (caps, r),
              minCapacity = if r < nRen then 0 else ~1,
              renewable = (r < nRen),
              unitCost = 0
            })
          end

      val tasks =
        Vector.tabulate (numJobs, fn j => {
          successors = Array.sub (succArr, j),
          recipes = Array.sub (recipesArr, j),
          successorDelays = Vector.fromList []
        })

      val prob : Schedule.rcpsp_problem = {
        name = "psplib",
        resources = resources,
        tasks = tasks,
        isConsumerProducer = false,
        isResourceInvestment = false,
        isRcpspMax = false,
        deadline = ~1,
        horizon = horizon,
        releaseDate = relDate,
        dueDate = dueDate,
        tardinessCost = tardCost,
        mpmTime = mpmTime,
        seed = seed,
        basedata = basedata
      }
      val () = Schedule.validateRcpsp lim prob
    in prob end

  fun formatRcpspPsplib (prob : Schedule.rcpsp_problem) : string =
    let
      val cb = CharBuf.new 512
      val nt = Vector.length (#tasks prob)
      val nr = Vector.length (#resources prob)
      val nRen = Vector.foldl (fn (r, a) => if #renewable r then a + 1 else a) 0 (#resources prob)
      val nNonRen = nr - nRen
      val resColHdr =
        let
          val rs = List.tabulate (nRen, fn i => "R " ^ Int.toString (i + 1))
          val ns = List.tabulate (nNonRen, fn i => "N " ^ Int.toString (i + 1))
        in String.concatWith " " (rs @ ns) end
      val () = CharBuf.pushString (cb, "jobs (incl. supersource/sink ): " ^ fmtInt nt ^ "\n")
      val () =
        if #horizon prob > 0 then CharBuf.pushString (cb, "horizon                       : " ^ fmtInt (#horizon prob) ^ "\n")
        else ()
      val () = CharBuf.pushString (cb, "RESOURCES\n")
      val () = CharBuf.pushString (cb, "  - renewable                 : " ^ fmtInt nRen ^ " R\n")
      val () = CharBuf.pushString (cb, "  - nonrenewable              : " ^ fmtInt nNonRen ^ " N\n")
      val () = CharBuf.pushString (cb, "  - doubly constrained        : 0 D\n")
      val () = CharBuf.pushString (cb, "PRECEDENCE RELATIONS:\n")
      val () = CharBuf.pushString (cb, "jobnr. #modes #successors successors\n")
      val () =
        Vector.appi (fn (j, tk) =>
          (CharBuf.pushString (cb, fmtInt (j + 1) ^ " " ^ fmtInt (Vector.length (#recipes tk))
                               ^ " " ^ fmtInt (Vector.length (#successors tk)));
           Vector.app (fn s => CharBuf.pushString (cb, " " ^ fmtInt (s + 1))) (#successors tk);
           CharBuf.pushChar (cb, #"\n"))) (#tasks prob)
      val () = CharBuf.pushString (cb, "REQUESTS/DURATIONS:\n")
      val () = CharBuf.pushString (cb, "jobnr. mode duration " ^ resColHdr ^ "\n")
      fun denseDemands (recp : Schedule.rcpsp_recipe) : string =
        let
          val arr = Array.array (nr, 0)
          val () =
            Vector.appi (fn (k, rIdx) => Array.update (arr, rIdx, Vector.sub (#demands recp, k))) (#resources recp)
        in String.concatWith " " (List.tabulate (nr, fn r => fmtInt (Array.sub (arr, r)))) end
      val () =
        Vector.appi (fn (j, tk) =>
          Vector.appi (fn (mi, recp) =>
            let
              val prefix = if mi = 0 then fmtInt (j + 1) ^ " " else "  "
              val dStr = if nr = 0 then "" else " " ^ denseDemands recp
            in
              CharBuf.pushString (cb, prefix ^ fmtInt (mi + 1) ^ " " ^ fmtInt (#duration recp) ^ dStr ^ "\n")
            end) (#recipes tk)) (#tasks prob)
      val () = CharBuf.pushString (cb, "RESOURCEAVAILABILITIES:\n")
      val () =
        if nr > 0 then
          (CharBuf.pushString (cb, resColHdr ^ "\n");
           CharBuf.pushString (cb, String.concatWith " "
             (List.tabulate (nr, fn r => fmtInt (#maxCapacity (Vector.sub (#resources prob, r))))) ^ "\n"))
        else ()
    in CharBuf.toString cb end

  fun parseRcpspPatterson (lim : L.t) (text : string) : Schedule.rcpsp_problem =
    let
      val () = checkBytes (lim, text)
      val cur = makeTokCursor text
      val nt = nextInt ("Patterson numTasks", cur)
      val nr = nextInt ("Patterson numResources", cur)
      val () =
        if nt < 2 orelse nr < 0 then E.fail (E.CodecError, "Patterson invalid task/resource counts")
        else if nt > #maxTasks lim then E.fail (E.LimitExceeded, "Patterson tasks exceed maxTasks")
        else ()
      val resources =
        Vector.tabulate (nr, fn _ => {
          maxCapacity = nextInt ("Patterson capacity", cur),
          minCapacity = ~1,
          renewable = true,
          unitCost = 0
        })
      val tasks =
        Vector.tabulate (nt, fn _ =>
          let
            val dur = nextInt ("Patterson duration", cur)
            fun readDems (r, dAcc, rAcc) =
              if r >= nr then (Vector.fromList (List.rev dAcc), Vector.fromList (List.rev rAcc))
              else
                let val d = nextInt ("Patterson demand", cur)
                in
                  if d <> 0 then readDems (r + 1, d :: dAcc, r :: rAcc)
                  else readDems (r + 1, dAcc, rAcc)
                end
            val (dems, resIdxs) = readDems (0, [], [])
            val nSucc = nextInt ("Patterson numSuccessors", cur)
            val () = if nSucc < 0 then E.fail (E.CodecError, "Patterson negative successor count") else ()
            val succs =
              Vector.tabulate (nSucc, fn _ =>
                let val s = nextInt ("Patterson successor", cur)
                in
                  if s < 1 orelse s > nt then E.fail (E.CodecError, "Patterson successor out of range")
                  else s - 1
                end)
          in
            {successors = succs,
             recipes = Vector.fromList [{duration = dur, demands = dems, resources = resIdxs}],
             successorDelays = Vector.fromList []}
          end)
      val prob : Schedule.rcpsp_problem = {
        name = "patterson",
        resources = resources,
        tasks = tasks,
        isConsumerProducer = false,
        isResourceInvestment = false,
        isRcpspMax = false,
        deadline = ~1,
        horizon = ~1,
        releaseDate = 0,
        dueDate = 0,
        tardinessCost = 0,
        mpmTime = 0,
        seed = z0,
        basedata = ""
      }
      val () = Schedule.validateRcpsp lim prob
    in prob end

  fun formatRcpspPatterson (prob : Schedule.rcpsp_problem) : string =
    let
      val cb = CharBuf.new 256
      val nt = Vector.length (#tasks prob)
      val nr = Vector.length (#resources prob)
      val () = CharBuf.pushString (cb, fmtInt nt ^ " " ^ fmtInt nr ^ "\n")
      val () =
        if nr > 0 then
          CharBuf.pushString (cb, String.concatWith " "
            (List.tabulate (nr, fn r => fmtInt (#maxCapacity (Vector.sub (#resources prob, r))))) ^ "\n")
        else ()
      val () =
        Vector.app (fn tk =>
          let
            val recp = Vector.sub (#recipes tk, 0)
            val arr = Array.array (nr, 0)
            val () =
              Vector.appi (fn (k, rIdx) => Array.update (arr, rIdx, Vector.sub (#demands recp, k))) (#resources recp)
          in
            CharBuf.pushString (cb, fmtInt (#duration recp));
            let
              fun lp r =
                if r >= nr then ()
                else (CharBuf.pushString (cb, " " ^ fmtInt (Array.sub (arr, r))); lp (r + 1))
            in lp 0 end;
            CharBuf.pushString (cb, " " ^ fmtInt (Vector.length (#successors tk)));
            Vector.app (fn s => CharBuf.pushString (cb, " " ^ fmtInt (s + 1))) (#successors tk);
            CharBuf.pushChar (cb, #"\n")
          end) (#tasks prob)
    in CharBuf.toString cb end

  fun parseRcpspProgenMax (lim : L.t) (text : string) : Schedule.rcpsp_problem =
    let
      val () = checkBytes (lim, text)
      val lines =
        Vector.fromList (
          List.mapPartial (fn l =>
            let val t = trim l
            in if String.size t = 0 then NONE else SOME t end) (splitLines text))
      val nLines = Vector.length lines
      val pos = ref 0
      fun failM msg = E.fail (E.CodecError, "ProGenMax parse error: " ^ msg)
      fun nextLine ctx =
        if !pos >= nLines then failM ("unexpected EOF in " ^ ctx)
        else let val l = Vector.sub (lines, !pos) in pos := !pos + 1; l end
      fun parseIntList (ctx, l) = List.map (fn w => parseInt (ctx, w)) (splitWords l)

      val hdrVals = parseIntList ("ProGenMax header", nextLine "header")
      val (numReal, nRen, nNonRen, isCp, isRip, deadline) =
        case hdrVals of
          [nr0, kCum] => (nr0, 0, kCum, true, false, ~1)
        | [nr0, r, nr1, d] =>
            if d <> 0 then failM "doubly constrained resources unsupported"
            else (nr0, r, nr1, false, false, ~1)
        | [nr0, r, nr1, d, dl] =>
            if d <> 0 then failM "doubly constrained resources unsupported"
            else (nr0, r, nr1, false, true, dl)
        | _ => failM "header must have 2, 4, or 5 integers"
      val totalTasks = numReal + 2
      val totalRes = nRen + nNonRen
      val () =
        if numReal < 0 orelse nRen < 0 orelse nNonRen < 0 then failM "negative counts in header"
        else if totalTasks > #maxTasks lim then E.fail (E.LimitExceeded, "ProGenMax tasks exceed maxTasks")
        else ()

      (* Precedence section: <taskId> <numModes> <S> <succ_0> ... [<delays_0>] ... *)
      val modeCounts = Array.array (totalTasks, 1)
      val rawSuccs = Array.array (totalTasks, [] : (int * int list) list)
      fun readPrec t =
        if t >= totalTasks then ()
        else
          let
            val l = nextLine "precedence row"
            val parts = String.fields (fn c => c = #"[") l
            val prefix = parseIntList ("ProGenMax prec prefix", hd parts)
            val () = if List.length prefix < 3 then failM "short precedence line" else ()
            val nModes = List.nth (prefix, 1)
            val nSucc = List.nth (prefix, 2)
            val succIds = List.drop (prefix, 3)
            val brackets = tl parts
            val () =
              if nModes < 1 orelse List.length succIds <> nSucc orelse List.length brackets <> nSucc then
                failM "precedence successor/delay bracket mismatch"
              else ()
            val pairs =
              ListPair.map (fn (sId, grpRaw) =>
                let
                  val gTrim = trim grpRaw
                  val gLen = String.size gTrim
                  val () =
                    if gLen = 0 orelse String.sub (gTrim, gLen - 1) <> #"]" then
                      failM "malformed delay bracket"
                    else ()
                  val inner = String.substring (gTrim, 0, gLen - 1)
                  val delays = parseIntList ("ProGenMax delays", inner)
                in (sId, delays) end) (succIds, brackets)
          in
            Array.update (modeCounts, t, nModes);
            Array.update (rawSuccs, t, pairs);
            readPrec (t + 1)
          end
      val () = readPrec 0

      (* Requests section *)
      fun buildRecipe (dur : int, dems : int list) : Schedule.rcpsp_recipe =
        let
          fun collect (_, [], dA, rA) =
                {duration = dur, demands = Vector.fromList (List.rev dA), resources = Vector.fromList (List.rev rA)}
            | collect (r, d :: rest, dA, rA) =
                if d <> 0 then collect (r + 1, rest, d :: dA, r :: rA)
                else collect (r + 1, rest, dA, rA)
        in collect (0, dems, [], []) end

      val recipesArr = Array.array (totalTasks, Vector.fromList [] : Schedule.rcpsp_recipe vector)
      fun readReqs t =
        if t >= totalTasks then ()
        else
          let val nModes = Array.sub (modeCounts, t)
          in
            if isCp then
              let
                val vs = parseIntList ("ProGenMax CP request", nextLine "CP request")
                val () = if List.length vs <> totalRes + 2 then failM "CP request length mismatch" else ()
              in
                Array.update (recipesArr, t, Vector.fromList [buildRecipe (0, List.drop (vs, 2))]);
                readReqs (t + 1)
              end
            else
              let
                val vs0 = parseIntList ("ProGenMax request", nextLine "request")
                val () = if List.length vs0 <> totalRes + 3 then failM "request length mismatch" else ()
                val r0 = buildRecipe (List.nth (vs0, 2), List.drop (vs0, 3))
                fun readMore (m, acc) =
                  if m >= nModes then Vector.fromList (List.rev acc)
                  else
                    let
                      val vs = parseIntList ("ProGenMax mode", nextLine "mode")
                      val () = if List.length vs <> totalRes + 2 then failM "mode length mismatch" else ()
                    in readMore (m + 1, buildRecipe (List.nth (vs, 1), List.drop (vs, 2)) :: acc) end
              in
                Array.update (recipesArr, t, readMore (1, [r0]));
                readReqs (t + 1)
              end
          end
      val () = readReqs 0

      (* Footer: capacities or unit costs *)
      val resources =
        if totalRes = 0 then Vector.fromList []
        else if isCp then
          let
            val mins = parseIntList ("ProGenMax minCaps", nextLine "minCaps")
            val maxs = parseIntList ("ProGenMax maxCaps", nextLine "maxCaps")
            val () = if List.length mins <> totalRes orelse List.length maxs <> totalRes then failM "CP footer mismatch" else ()
          in
            Vector.tabulate (totalRes, fn r => {
              maxCapacity = List.nth (maxs, r),
              minCapacity = List.nth (mins, r),
              renewable = false,
              unitCost = 0
            })
          end
        else
          let
            val vals = parseIntList ("ProGenMax footer", nextLine "footer")
            val () = if List.length vals <> totalRes then failM "footer count mismatch" else ()
          in
            Vector.tabulate (totalRes, fn r =>
              let val v = List.nth (vals, r)
              in
                {maxCapacity = if isRip then ~1 else v,
                 minCapacity = if r < nRen then 0 else ~1,
                 renewable = (r < nRen),
                 unitCost = if isRip then v else 0}
              end)
          end

      (* Convert task successors and 3D successor_delays for real tasks 1..numReal *)
      val tasks =
        Vector.tabulate (totalTasks, fn t =>
          let
            val pairs = Array.sub (rawSuccs, t)
            val m1 = Array.sub (modeCounts, t)
            val succs = Vector.fromList (List.map #1 pairs)
            val emitDelays = t >= 1 andalso t <= numReal
            val succDelays =
              if not emitDelays then Vector.fromList []
              else
                Vector.fromList (List.map (fn (sId, dList) =>
                  let
                    val () = if sId < 0 orelse sId >= totalTasks then failM "successor out of range" else ()
                    val m2 = Array.sub (modeCounts, sId)
                    val () = if List.length dList <> m1 * m2 then failM "delay matrix size mismatch" else ()
                    val dVec = Vector.fromList dList
                  in
                    Vector.tabulate (m1, fn r1 =>
                      Vector.tabulate (m2, fn r2 => Vector.sub (dVec, r1 * m2 + r2)))
                  end) pairs)
          in
            {successors = succs,
             recipes = Array.sub (recipesArr, t),
             successorDelays = succDelays}
          end)

      val prob : Schedule.rcpsp_problem = {
        name = "progen_max",
        resources = resources,
        tasks = tasks,
        isConsumerProducer = isCp,
        isResourceInvestment = isRip,
        isRcpspMax = true,
        deadline = deadline,
        horizon = ~1,
        releaseDate = 0,
        dueDate = 0,
        tardinessCost = 0,
        mpmTime = 0,
        seed = z0,
        basedata = ""
      }
      val () = Schedule.validateRcpsp lim prob
    in prob end

  (* ================================================================ *)
  (* QAPLIB (.dat)                                                    *)
  (* ================================================================ *)

  fun parseQap (lim : L.t) (text : string) : Qap.problem =
    let
      val () = checkBytes (lim, text)
      val nonEmptyLines =
        List.mapPartial (fn l =>
          let val ws = splitWords l
          in if List.null ws then NONE else SOME ws end) (splitLines text)
      fun failQ msg = E.fail (E.CodecError, "QAPLIB parse error: " ^ msg)
    in
      case nonEmptyLines of
        [] => failQ "empty QAPLIB input"
      | hdr :: restLines =>
          let
            val (n, bestKnown) =
              case hdr of
                [wN] => (parseInt ("QAPLIB n", wN), NONE)
              | [wN, wBest] => (parseInt ("QAPLIB n", wN), SOME (parseInf ("QAPLIB bestKnown", wBest)))
              | _ => failQ "header line must have 1 or 2 tokens"
            val () =
              if n < 0 then failQ "negative n"
              else if n > #maxQapN lim then
                E.fail (E.LimitExceeded, "QAPLIB order " ^ Int.toString n ^ " exceeds maxQapN")
              else ()
            val allToks = Vector.fromList (List.concat restLines)
            val needed = 2 * n * n
            val () =
              if Vector.length allToks <> needed then
                failQ ("expected " ^ Int.toString needed ^ " matrix entries, got " ^ Int.toString (Vector.length allToks))
              else ()
            val weights =
              Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j => parseInf ("QAPLIB weight", Vector.sub (allToks, i * n + j))))
            val distances =
              Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j => parseInf ("QAPLIB distance", Vector.sub (allToks, n * n + i * n + j))))
            val prob : Qap.problem = {
              name = "qaplib",
              n = n,
              weights = weights,
              distances = distances,
              bestKnown = bestKnown
            }
            val () = Qap.validateProblem lim prob
          in prob end
    end

  fun formatQap (prob : Qap.problem) : string =
    let
      val cb = CharBuf.new 256
      val n = #n prob
      val () =
        case #bestKnown prob of
          NONE => CharBuf.pushString (cb, fmtInt n ^ "\n\n")
        | SOME b => CharBuf.pushString (cb, fmtInt n ^ " " ^ fmtInf b ^ "\n\n")
      fun writeMat mat =
        (Vector.app (fn row =>
           (Vector.appi (fn (j, v) =>
              (if j > 0 then CharBuf.pushChar (cb, #" ") else ();
               CharBuf.pushString (cb, fmtInf v))) row;
            CharBuf.pushChar (cb, #"\n"))) mat;
         CharBuf.pushChar (cb, #"\n"))
      val () = writeMat (#weights prob)
      val () = writeMat (#distances prob)
    in CharBuf.toString cb end
end
